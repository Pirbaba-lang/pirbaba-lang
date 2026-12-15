# The Ferrum compiler in assembly (`ferroc`)

`ferroc.s` is a complete Ferrum compiler **written by hand in x86-64
assembly** (GNU `as`, Intel syntax, no libc — plain Linux syscalls).
It reads a `.f` file and writes x86-64 assembly (AT&T syntax, like
`runtime.s`). Assembling it needs only `as` and `ld`.

> Status: the working spine end-to-end — `.f` → `ferroc` → `.s` →
> `as`/`ld` → running binary — now with control flow, mutation,
> lexical scopes, short-circuit logic and bounds-checked arrays.
> References/slices and the borrow checker are the next work, done
> directly in this compiler.

## Build & use

```console
$ make            # as + ld ferroc.s -> ./ferroc
$ make test       # 91 end-to-end tests: compile, link, run, check exit code
$ ./ferroc ../examples/forty_two.f out.s     # compiler: .f -> .s
$ as out.s -o out.o && ld ../runtime.o out.o -o out && ./out; echo $?
42
```

Or one command (glue script: ferroc + as + ld):

```console
$ ./build.sh ../examples/forty_two.f ./forty_two
$ ./forty_two; echo "exit=$?"; 42
```

## How it works

`ferroc.s` (~2,275 lines) is **single-pass**: there is no AST in
memory. The parser emits assembly text into an output buffer as it
walks the source — far simpler in bare asm than building tree nodes.

| Stage | Function(s) | Role |
|---|---|---|
| Lexer | `advance()` | chars → current token (`tok_kind`/`tok_val`/`tok_name`) |
| Parser | `parse_fn`, `parse_stmt`, `parse_expr`, … | recursive descent, one function per grammar rule |
| Checks | `lookup_var()`, statement checks | undefined/immutable names, scopes, array kinds/lengths, loop context, >6 args, frame budget |
| Codegen | `emit_*` helpers + `out_s`/`out_int` | appends asm text to `out_buf` |

Conventions that make hand-written asm survivable (also at the top
of `ferroc.s`):

- **All state in memory globals** (`tok_kind`, `depth`, …). After any
  `call`, reload from memory — helpers may clobber caller-saved regs.
- A value that must survive a recursive call is **pushed on the stack**
  before the call, popped after (operators, call arg-count).
- Nested call names go in a **nesting-slot array** indexed by
  `call_depth`, so `add(add(1,2), 3)` restores the right callee name.
- `depth` counts scratch pushes in the *emitted* program, so the
  compiler can emit the `sub $8, %rsp` alignment pad around calls.
- Control-flow labels are `.Lferrum_<n>` from one program-wide counter.
  Label ids that must survive parsing a nested block live on the
  compiler's own stack; the innermost loop's start/end labels live in
  `loop_starts`/`loop_ends` so `break`/`continue` can find them.
- Variables carry mutability/kind/length (`var_muts`/`var_kinds`/
  `var_lens`). Lookup scans newest-first (shadowing); leaving a block
  restores `var_count` and `frame_slots`, ending inner scopes and
  freeing their slots for sibling blocks.
- Arrays: `[i64; N]` takes N of the frame's 32 i64 slots, element 0
  at the lowest address (`[rbp - var_off + i*8]`). Every index emits
  `cmp $N, %rax` / `jae _ferro_panic` — unsigned, so negative indexes
  panic too. Array literals reserve slots first and register the
  name only after the literal, so the initializer still sees any
  outer variable it shadows.
- No libc: file I/O and errors are raw `open`/`read`/`write`/`exit`
  syscalls. Syscalls clobber only `rcx`/`r11`.

## Language subset (current)

`i64` and `[i64; N]` arrays (list/repeat literals, `.len()`,
bounds-checked index reads/writes, element compound assignment);
`fn` with ≤6 params (`mut` params allowed); `let` / `let mut`;
assignment and compound assignment; `if`/`else if`/`else`, `while`,
`loop`, `break`, `continue`; nested blocks, lexical scope, shadowing;
`return`; unary `-`/`!`/`+`; `+ - * / %`, `< > <= >= == !=`,
short-circuit `&&`/`||`, `true`/`false`, with precedence and
parentheses; calls (nested/recursive, plus call statements);
`//` and nested `/* */` comments.

## Current limits (marked in `ferroc.s`)

- Fixed 256-byte frame per function: 32 i64 slots shared by scalars
  and array elements, max 32 live vars, max 32 nested loops.
- Max 6 args (stack args TODO), identifiers ≤63 chars, source ≤64 KiB,
  generated assembly ≤1 MiB.
- No types beyond `i64` / `[i64; N]` yet (`true`/`false` and
  comparisons are i64 1/0 until `bool` becomes a distinct type).
  Arrays are local only: no references/slices yet, so they cannot be
  passed to or returned from functions, copied whole, or borrowed —
  that is the borrow-checker slice. Bounds failures panic via
  `_ferro_panic` (message + exit 1).
- Function signatures are not yet checked across calls (an unknown
  callee fails at link time, not compile time).
- Errors are specific one-liners (undefined variable, immutable
  assignment, break outside a loop, …) but carry no source positions yet.

## Roadmap — memory safety first, in asm

1. References, slices and the borrow checker in `ferroc.s` —
   `&T`/`&mut T`, `&[i64]`, deref, move semantics, conflict checks at
   borrow/mutation points. The hard core of "safe as Rust", designed
   directly in assembly.
2. `unsafe { }`, raw pointers, MMIO, inline assembly — explicit only.
3. `i32`/`u8`/`bool` as distinct types, structs, enums/`Option<T>`,
   `match`, `for`.
4. Exact frame sizing; stack arguments beyond 6; error positions;
   function-signature checking.
5. Self-hosting: port `ferroc.s` to Ferrum source compiled by `ferroc`
   itself, bootstrapped by the current asm version.
