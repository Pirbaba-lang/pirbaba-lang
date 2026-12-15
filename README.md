# Ferrum — a start

A tiny compiler that turns `.f` source into a real x86-64 Linux binary,
emitting assembly directly (no LLVM, no C, no libc). **The compiler
itself is written in hand-written x86-64 assembly** (`asm/ferroc.s`) —
the whole toolchain is assembly + syscalls.

> Honest framing: **"as safe as Rust and as fast as C" is a multi-year
> project.** What exists today is the working spine — source → asm
> compiler → assembly → assembler/linker → running binary — plus the
> runtime panic handler the memory-safety work will build on. The
> borrow checker (the genuinely hard part of "safe as Rust") is the
> next major piece, designed directly into the assembly compiler.

## Run it

```console
$ make -C asm                 # as + ld ferroc.s -> asm/ferroc
$ make -C asm test            # 22 end-to-end tests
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
│   └── helpers.f        # a helper function called from main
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
| 3. Checks | `lookup_var()` etc. | undefined variables, arg counts (more below) |
| 4. Emit helpers | `out_s`/`out_int`/`emit_*` | instruction templates → output buffer |
| 5. Assemble+link | `as` + `ld` (via `build.sh`) | asm → binary with `runtime.s` |

Key ideas (full list in `asm/README-ASM.md`):

- **Precedence without tables:** `parse_expr → parse_comparison →
  parse_add → parse_mul → parse_unary → parse_atom`, so `2 + 3 * 4`
  groups correctly.
- **Locals in memory** at `-8(%rbp)`, `-16(%rbp)`, …; expression
  results always land in `%rax`. A call can clobber registers, never
  stack slots.
- **Calls:** args evaluated, pushed, popped into `%rdi %rsi %rdx %rcx
  %r8 %r9` (max 6). A `depth` counter tracks scratch pushes so `%rsp`
  stays 16-byte aligned across emitted calls.
- **All compiler state lives in memory globals.** After any `call`,
  reload from memory; values that must survive recursion are pushed
  on the stack. That discipline is what makes a 1,100-line asm
  program tractable.

### A program looks like:

```
// Ferrum — first program
fn main() -> i64 {
    let x: i64 = 10;
    let y: i64 = 32;
    return x + y;
}
```

## What's implemented (current slice)

- `i64` values, `let`, `return`, unary `-`
- `+ - * / < >` with correct precedence and parentheses
- Functions with up to 6 `i64` arguments, calls (incl. nesting/recursion)
- `//` comments; division by zero traps; `_ferro_panic` runtime
  handler (message + exit 1) ready for bounds checks to emit

## Roadmap — memory safety first

1. **Control flow + mutation** — `if/else`, `while`, assignment,
   `let mut`. Mutation must exist before it can be policed.
2. **Bounds-checked arrays** — `a[i]` emits compare + jump to
   `_ferro_panic`; unchecked access only under a future `unsafe`.
3. **Borrow checker (in `ferroc.s`)** — `&T`/`&mut T`, ownership and
   move semantics, dangling-reference rejection. The hard core of
   "safe as Rust".
4. **More types & aggregates** — `i32`/`u8`/`bool`, structs,
   enums/`Option<T>`, slices.
5. **Compiler completeness** — exact frame sizing (v1 reserves a
   fixed 256 bytes), stack arguments beyond 6, error positions.
6. **Self-hosting** — port `ferroc.s` to Ferrum source, compiled by
   `ferroc` itself bootstrapped from the asm version. The milestone.

## Adding a feature: the recipe

1. **Lexer** (`advance()`) — only if it needs new tokens.
2. **Parser** (`parse_*`) — a new case, or a new function per grammar rule.
3. **Checks** — slot/arg checks near `lookup_var()`; borrow rules
   will extend this into `ferroc.s`'s checker section.
4. **Codegen** — emit via the `emit_*` helpers / instruction templates.
5. **Test** — one case in `asm/tests/run_tests.sh` checking the exit code.
