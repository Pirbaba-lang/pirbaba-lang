# Ferrum — a start

A tiny compiler that turns `.f` source into a real x86-64 Linux binary,
emitting assembly directly (no LLVM, no C, no libc). **The compiler
itself is written in hand-written x86-64 assembly** (`asm/ferroc.s`) —
the whole toolchain is assembly + syscalls.

> Honest framing: **"as safe as Rust and as fast as C" is a multi-year
> project.** What exists today is the working spine — source → asm
> compiler → assembly → assembler/linker → running binary — with
> control flow, mutation, lexical scopes and short-circuit logic,
> plus the runtime panic handler the memory-safety work will build
> on. Bounds-checked arrays are next; the borrow checker (the
> genuinely hard part of "safe as Rust") follows in the assembly
> compiler itself.

## Run it

```console
$ make -C asm                 # as + ld ferroc.s -> asm/ferroc
$ make -C asm test            # 58 end-to-end tests
$ asm/build.sh examples/forty_two.f ./forty_two
built ./forty_two
$ ./forty_two; echo "exit=$?"
exit=42
```

The program's answer is its **exit code** (the OS keeps the low 8 bits,
so answers are shown modulo 256). Or stop halfway and look at the
generated assembly: `asm/ferroc examples/forty_two.f out.s`.

## Layout

```
ferrum/
├── runtime.s            # hand-written runtime: _start, exit syscall,
│                        # _ferro_panic (prints message, exits 1)
├── examples/
│   ├── forty_two.f      # let bindings + return
│   ├── helpers.f        # a helper function called from main
│   └── control_flow.f   # loop, break/continue, let mut
└── asm/
    ├── ferroc.s         # THE COMPILER (pure x86-64 asm, syscalls only)
    ├── Makefile         # make / make test / make clean
    ├── build.sh         # ferroc + as + ld glue
    ├── tests/run_tests.sh
    └── README-ASM.md    # compiler internals, conventions, limits
```

## How the compiler works (read `asm/ferroc.s` top to bottom)

Single pass — no AST is built; the parser emits assembly as it parses,
which is much simpler in bare asm:

| Stage | Where | Input → Output |
|---|---|---|
| 1. Lexer | `advance()` | characters → one "current token" in globals |
| 2. Parser + codegen | `parse_*()` | tokens → asm text appended to `out_buf` |
| 3. Checks | `lookup_var()` etc. | undefined/immutable variables, scopes, arg counts |
| 4. Emit helpers | `out_s`/`out_int`/`emit_*` | instruction templates → output buffer |
| 5. Assemble+link | `as` + `ld` (via `build.sh`) | asm → binary with `runtime.s` |

Key ideas (full list in `asm/README-ASM.md`):

- **Precedence without tables:** `parse_expr → parse_or → parse_and →
  parse_comparison → parse_add → parse_mul → parse_unary → parse_atom`,
  so `2 + 3 * 4` groups correctly and `&&`/`||` short-circuit.
- **Locals in memory** at `-8(%rbp)`, `-16(%rbp)`, …; expression
  results always land in `%rax`. A call can clobber registers, never
  stack slots.
- **Calls:** args evaluated, pushed, popped into `%rdi %rsi %rdx %rcx
  %r8 %r9` (max 6). A `depth` counter tracks scratch pushes so `%rsp`
  stays 16-byte aligned across emitted calls.
- **All compiler state lives in memory globals.** After any `call`,
  reload from memory; values that must survive recursion are pushed
  on the stack. That discipline is what makes an 1,850-line asm
  program tractable.

### A program looks like:

```
// Ferrum — sum 1..=10, then answer 42 if the sum is right.
fn main() -> i64 {
    let mut total: i64 = 0;
    let mut i: i64 = 1;
    while i <= 10 {
        total += i;
        i += 1;
    }
    if total == 55 && true {
        return 42;
    } else {
        return 0;
    }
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
- Functions with up to 6 `i64` arguments, calls (incl. nesting,
  recursion and call statements)
- `//` and nested `/* */` comments; division/remainder by zero trap;
  `_ferro_panic` runtime handler (message + exit 1) ready for bounds
  checks to emit

## Roadmap — memory safety first

1. **Bounds-checked arrays** — `a[i]` emits compare + jump to
   `_ferro_panic`; unchecked access only under a future `unsafe`.
2. **Borrow checker (in `ferroc.s`)** — `&T`/`&mut T`, ownership and
   move semantics, dangling-reference rejection. The hard core of
   "safe as Rust".
3. **Unsafe escape hatch** — `unsafe { }`, raw pointers, MMIO and
   inline assembly, explicit and auditable only.
4. **More types & aggregates** — `i32`/`u8`/`bool` as real distinct
   types, structs, enums/`Option<T>`, slices, `match`, `for`.
5. **Compiler completeness** — exact frame sizing (the current slice
   reserves a fixed 256 bytes), stack arguments beyond 6, error
   positions, function-signature checking.
6. **Self-hosting** — port `ferroc.s` to Ferrum source, compiled by
   `ferroc` itself bootstrapped from the asm version. The milestone.

## Adding a feature: the recipe

1. **Lexer** (`advance()`) — only if it needs new tokens.
2. **Parser** (`parse_*`) — a new case, or a new function per grammar rule.
3. **Checks** — slot/arg checks near `lookup_var()`; borrow rules
   will extend this into `ferroc.s`'s checker section.
4. **Codegen** — emit via the `emit_*` helpers / instruction templates.
5. **Test** — one case in `asm/tests/run_tests.sh` checking the exit code.
