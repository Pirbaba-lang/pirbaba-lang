# Pirba — a start

A tiny compiler that turns `.pir` source into a real x86-64 Linux binary,
emitting assembly directly (no LLVM, no C, no libc). **The compiler
itself is written in hand-written x86-64 assembly** (`asm/pirbac.s`) —
the whole toolchain is assembly + syscalls.

> Honest framing: **"as safe as Rust and as fast as C" is a multi-year
> project.** What exists today is the working spine — source → asm
> compiler → assembly → assembler/linker → running binary — with
> control flow, mutation, lexical scopes, bounds-checked arrays,
> references, slices, a first lexical borrow checker, and an
> unsafe escape hatch with raw pointers and volatile MMIO access.
> Heap ownership and self-hosting are next.

## Run it

```console
$ make -C asm                 # as + ld pirbac.s -> asm/pirbac
$ make -C asm test            # 238 end-to-end tests
$ asm/build.sh examples/forty_two.pir ./forty_two
built ./forty_two
$ ./forty_two; echo "exit=$?"
exit=42
```

The program's answer is its **exit code** (the OS keeps the low 8 bits,
so answers are shown modulo 256). Or stop halfway and look at the
generated assembly: `asm/pirbac examples/forty_two.pir out.s`.

## Layout

```
pirba/
├── runtime.s            # hand-written runtime: _start, exit syscall,
│                        # _pirba_panic (prints message, exits 1)
├── examples/
│   ├── forty_two.pir      # let bindings + return
│   ├── helpers.pir        # a helper function called from main
│   ├── control_flow.pir   # loop, break/continue, let mut
│   ├── arrays.pir         # bounds-checked [i64; N] arrays
│   ├── references.pir     # references, slices, borrow checker
│   └── unsafe.pir         # unsafe, raw pointers, MMIO
├── learning/            # বাংলায় শেখার পাতা (HTML/CSS/JS, updated every commit)
└── asm/
    ├── pirbac.s         # THE COMPILER (pure x86-64 asm, syscalls only)
    ├── Makefile         # make / make test / make clean
    ├── build.sh         # pirbac + as + ld glue
    ├── tests/run_tests.sh
    └── README-ASM.md    # compiler internals, conventions, limits
```

## How the compiler works (read `asm/pirbac.s` top to bottom)

Single pass — no AST is built; the parser emits assembly as it parses,
which is much simpler in bare asm:

| Stage | Where | Input → Output |
|---|---|---|
| 1. Lexer | `advance()` | characters → one "current token" in globals |
| 2. Parser + codegen | `parse_*()` | tokens → asm text appended to `out_buf` |
| 3. Checks | signature scan, `lookup_var()`, borrow checker | typed calls, scopes, array/reference/slice types, borrow conflicts |
| 4. Emit helpers | `out_s`/`out_int`/`emit_*` | instruction templates → output buffer |
| 5. Assemble+link | `as` + `ld` (via `build.sh`) | asm → binary with `runtime.s` |

Key ideas (full list in `asm/README-ASM.md`):

- **Precedence without tables:** `parse_expr → parse_or → parse_and →
  parse_comparison → parse_add → parse_mul → parse_unary → parse_atom`,
  so `2 + 3 * 4` groups correctly and `&&`/`||` short-circuit.
- **Locals in memory** at `-8(%rbp)`, `-16(%rbp)`, …; expression
  results always land in `%rax`. A call can clobber registers, never
  stack slots. Arrays occupy consecutive slots with element 0 at the
  lowest address, and every `a[i]` emits an unsigned compare against
  the length plus `jae _pirba_panic` (so negative indexes panic too).
- **Calls:** a signature pre-scan types every argument (including
  forward calls). Args are evaluated, pushed, popped into
  `%rdi %rsi %rdx %rcx %r8 %r9` (first 6 in registers, the rest on the stack; a slice is a fat
  pointer and takes two). A `depth` counter tracks scratch pushes so
  `%rsp` stays 16-byte aligned across emitted calls.
- **Borrow checker:** each place tracks active shared borrows and
  whether a `&mut` borrow is active. Many `&` XOR one `&mut`; direct
  reads are rejected under `&mut`, direct writes under any borrow,
  `&` copies and `&mut` moves. Borrows end at scope exit, call
  return, statement end or condition end (lexical, like pre-NLL
  Rust — conservative, never unsound).
- **All compiler state lives in memory globals.** After any `call`,
  reload from memory; values that must survive recursion are pushed
  on the stack. That discipline is what makes a 6,057-line asm
  program tractable.

### A program looks like:

```
// Pirba — bounds-checked arrays. a[3] would panic, not read memory.
fn main() -> i64 {
    let mut a: [i64; 3] = [10, 20, 5];
    a[2] += 7;
    let mut total: i64 = 0;
    let mut i: i64 = 0;
    while i < a.len() {
        total += a[i];
        i += 1;
    }
    return total;   // 42
}
```

## What's implemented (current slice)

- `i64` values, `let` / `let mut`, `mut` parameters, assignment and
  compound assignment (`+= -= *= /= %=`); assigning to an immutable
  binding is a compile error
- `if` / `else if` / `else`, `while`, `loop`, `break`, `continue`,
  nested blocks with lexical scope and shadowing
- `+ - * / %`, `< > <= >= == !=`, short-circuit `&&` / `||`, unary
  `-` / `!` / `+`, `true` / `false`, correct precedence and parentheses
- Functions with up to 16 argument slots (6 registers + stack), calls (incl. nesting,
  recursion, forward references and call statements); signatures are
  checked, so unknown functions and wrong argument counts/types are
  compile errors. Functions return `i64` or a raw pointer
- References `&i64` / `&mut i64` and slices `&[i64]` / `&mut [i64]`:
  borrow a scalar, an element (`&mut a[i]`), a whole array (`&a`) or
  a subslice (`&a[1..3]`, `&a[1..]`, `&a[..2]`); dereference with
  `*r`, assign through `&mut`, index and `.len()` slices with the
  same bounds checks as arrays, reborrow with `&*m` / `&mut *m`, and
  pass slices/references across function calls. The lexical borrow
  checker rejects conflicting borrows, mutation through shared
  references, borrowing an immutable value as `&mut`, and
  use-after-move of a `&mut`. References cannot escape a function
  yet (no reference return types), so dangling references are
  rejected by construction
- Fixed-size `[i64; N]` arrays: list literals `[10, 20, 12]`, repeat
  literals `[0; 4]`, `.len()`, element assignment/compound assignment
  on `let mut` arrays. **Every index is bounds-checked** — reads and
  writes outside `0..len` (including negative indexes) panic with a
  message and exit 1 instead of touching memory. Literal length must
  match the declared type; whole-array assignment and using an array
  as an `i64` are compile errors
- `unsafe { }` escape hatch: raw pointers `*i64` / `*mut i64`
  (`&raw x`, `&raw mut a[i]`), integer-to-pointer casts
  (`0x1000 as *mut i64`, hex literals included), pointer arithmetic
  (`p.add(n)`, `p += 1`), unchecked indexing (`p[i]`,
  `a.get_unchecked(i)`) and volatile MMIO access
  (`volatile_read(p)` / `volatile_write(p, v)`) — every one of
  these is a compile error outside `unsafe`, so dangerous code is
  small, visible and auditable. Creating a raw pointer is safe;
  dereferencing it is your responsibility
- Structs, enums and `match`: `struct Point { x: i64, y: i64 }` with
  named-field literals (every field required, any order), field
  reads/writes (`p.x`, `p.y += 1`), copying and whole-struct
  assignment, and `&Point` / `&mut Point` parameters under the same
  borrow checker. `enum Shape { Circle(i64), Empty }` values are a
  tag plus payload, pass by value, and `match` is **exhaustive** —
  forget a variant (and no `_`) and it does not compile. The
  `Option { Some(i64), None }` pattern works today; generics
  (`Option<T>`) come later. Fields/payloads are `i64` for now
- `u8` (0..=255) and `usize` (pointer-sized, unsigned) are
  distinct integer types: literals coerce with a range check
  (`let b: u8 = 256;` is a compile error), mixing kinds needs an
  explicit `as` cast, `u8` arithmetic overflow traps, unsigned
  comparisons for both
- `bool` is a distinct type: `true`/`false`, comparisons and
  `&&`/`||`/`!` produce it, `if`/`while` conditions require it
  (`if 1` is a compile error), functions take and return it, and
  converting is explicit — `(x > 0) as i64`, `n as bool`
- Bitwise operators `& | ^ ~` and shifts `<< >>` (Rust-like
  precedence; shift counts ≥ 64 or negative panic instead of
  masking), plus binary literals (`0b1010`, underscores allowed)
  alongside hex. Errors carry line/column positions
- Include-style modules: a `mod util;` line splices `util.pir`
  (beside the input file) into the program; modules may include
  modules. See `examples/modules/`
- String literals and `&str`: `"Hi Pirba!\n"` with escapes,
  `.len()`, bounds-checked byte indexing `s[0]`, pass-by-value fat
  pointers; bytes live in `.rodata`
- `syscall(num, a1, a2, a3)` intrinsic inside `unsafe` — direct
  kernel access with no libc; `examples/hello.pir` writes
  `Hi Pirba!` through a Pirba-written `write` wrapper
- Integer overflow traps: `+ - *`, unary `-` and `INT_MIN / -1`
  panic with a message instead of wrapping silently (wrapping
  operations will be explicit, per the roadmap decision log)
- `//` and nested `/* */` comments; division/remainder by zero trap

## শেখো বাংলায় — learn Pirba in Bangla

`learning/index.html` is a Bangla learning site (HTML/CSS/JS, works
offline) that explains every part of Pirba with stories a
10-year-old can follow: what each thing is, code, line-by-line
meaning, a try-it and a quiz. **It is updated in every commit** —
no feature ships without its lesson. Just open the file in a browser.

## Roadmap — memory safety first

The full phased roadmap lives in [ROADMAP.md](ROADMAP.md): the
four-part claim (safe by default, explicit hardware control, a
small trusted base, one source at every scale), domain tiers,
design decisions, and phases 0–8, each ending in a passing-test
gate. In short:

1. **Seed language (Phase 1)** — error positions, distinct
   `u8`/`bool`/`usize` + bitwise/shifts, exact frame sizing + stack
   arguments, `syscall` intrinsic, strings, modules. Still no GC,
   ever.
2. **Self-hosting (Phase 2, the pivot)** — Pirba written by Pirba
   itself: stage 0 asm seed → stage 1 → stage 2 → byte-identical
   fixed point.
3. **Types, ownership, backend (Phases 3–4)** — generics,
   `Option`/`Result`, drop, non-lexical borrow checker, SSA IR and
   measured speed against C.
4. **Targets, concurrency, tooling, 1.0 (Phases 5–8)** — AArch64/
   RISC-V, C FFI, threads with `Send`/`Sync`, `std`, package
   manager, spec freeze.

## Adding a feature: the recipe

1. **Lexer** (`advance()`) — only if it needs new tokens.
2. **Parser** (`parse_*`) — a new case, or a new function per grammar rule.
3. **Checks** — slot/arg checks near `lookup_var()` and the borrow
   checker section in `pirbac.s`.
4. **Codegen** — emit via the `emit_*` helpers / instruction templates.
5. **Test** — one case in `asm/tests/run_tests.sh` checking the exit code.
