# The Pirba compiler in assembly (`pirbac`)

`pirbac.s` is a complete Pirba compiler **written by hand in x86-64
assembly** (GNU `as`, Intel syntax, no libc — plain Linux syscalls).
It reads a `.pir` file and writes x86-64 assembly (AT&T syntax, like
`runtime.s`). Assembling it needs only `as` and `ld`.

> Status: the working spine end-to-end — `.pir` → `pirbac` → `.s` →
> `as`/`ld` → running binary — now with control flow, mutation,
> lexical scopes, bounds-checked arrays, references, slices, a
> first lexical borrow checker, and an unsafe escape hatch with
> raw pointers and volatile MMIO, all in this assembly compiler.

## Build & use

```console
$ make            # as + ld pirbac.s -> ./pirbac
$ make test       # 238 end-to-end tests: compile, link, run, check exit code
$ ./pirbac ../examples/forty_two.pir out.s     # compiler: .pir -> .s
$ as out.s -o out.o && ld ../runtime.o out.o -o out && ./out; echo $?
42
```

Or one command (glue script: pirbac + as + ld):

```console
$ ./build.sh ../examples/forty_two.pir ./forty_two
$ ./forty_two; echo "exit=$?"; 42
```

## How it works

`pirbac.s` (~6,057 lines) is **single-pass** after a signature
pre-scan: there is no AST in memory. The parser emits assembly text
into an output buffer as it walks the source — far simpler in bare
asm than building tree nodes.

| Stage | Function(s) | Role |
|---|---|---|
| Signature scan | `scan_signatures()` | collects fn signatures so calls are typed (forward/recursive too); duplicate/missing-main checks |
| Lexer | `advance()` | chars → current token (`tok_kind`/`tok_val`/`tok_name`) |
| Parser | `parse_fn`, `parse_stmt`, `parse_expr`, … | recursive descent, one function per grammar rule |
| Checks | `lookup_var()`, borrow checker | undefined/immutable names, scopes, kinds/lengths, borrow conflicts, moves, frame budget |
| Codegen | `emit_*` helpers + `out_s`/`out_int` | appends asm text to `out_buf` |

Conventions that make hand-written asm survivable (also at the top
of `pirbac.s`):

- **All state in memory globals** (`tok_kind`, `depth`, …). After any
  `call`, reload from memory — helpers may clobber caller-saved regs.
- A value that must survive a recursive call is **pushed on the stack**
  before the call, popped after (operators, call arg-count).
- Nested call names go in a **nesting-slot array** indexed by
  `call_depth`, so `add(add(1,2), 3)` restores the right callee name.
- `depth` counts scratch pushes in the *emitted* program, so the
  compiler can emit the `sub $8, %rsp` alignment pad around calls.
- Control-flow labels are `.Lpirba_<n>` from one program-wide counter.
  Label ids that must survive parsing a nested block live on the
  compiler's own stack; the innermost loop's start/end labels live in
  `loop_starts`/`loop_ends` so `break`/`continue` can find them.
- Variables carry mutability/kind/length (`var_muts`/`var_kinds`/
  `var_lens`) plus borrow state (`var_shared_borrows`,
  `var_mut_borrowed`, `var_borrow_origin`, `var_borrow_mode`,
  `var_moved`). Lookup scans newest-first (shadowing); leaving a
  block releases borrows owned by its variables, then restores
  `var_count` and `frame_slots`, freeing slots for sibling blocks.
- Arrays: `[i64; N]` takes N of the frame's 256 i64 slots, element 0
  at the lowest address (`[rbp - var_off + i*8]`). Every index emits
  `cmp $N, %rax` / `jae _pirba_panic` — unsigned, so negative indexes
  panic too. Array literals reserve slots first and register the
  name only after the literal, so the initializer still sees any
  outer variable it shadows.
- References are one pointer slot; slices are fat pointers (ptr slot
  at `var_off`, length slot at `var_off-8`, passed in two registers).
  The borrow checker is lexical: many `&` XOR one `&mut`, no direct
  read under `&mut`, no direct write under any borrow, `&` copies,
  `&mut` moves, reborrows freeze their source. Temporary borrows
  (call arguments, `*&x`) sit on a temp stack and release after the
  call / statement / condition.
- No libc: file I/O and errors are raw `open`/`read`/`write`/`exit`
  syscalls. Syscalls clobber only `rcx`/`r11`.

## Language subset (current)

`i64`, `[i64; N]` arrays (list/repeat literals, `.len()`,
bounds-checked index reads/writes, element compound assignment),
`&i64` / `&mut i64` references and `&[i64]` / `&mut [i64]` slices
(whole-array, element and range borrows, deref, reborrows, moves,
lexical borrow checking), `unsafe { }` with `*i64` / `*mut i64`
raw pointers (`&raw` places, `addr as *mut i64` casts, hex
literals, `p.add(n)`, unchecked indexing, `volatile_read` /
`volatile_write` MMIO — all gated behind `unsafe`); `fn` with ≤16 argument slots (`mut`
params allowed, signatures checked); `let` / `let mut`; assignment
and compound assignment; `if`/`else if`/`else`, `while`, `loop`,
`break`, `continue`; nested blocks, lexical scope, shadowing;
`return`; unary `-`/`!`/`+`/`*`/`~`; `+ - * / %`, bitwise
`& | ^`, shifts `<< >>` (count ≥64/negative panics via
`_pirba_panic_shift`), binary `0b` literals, `< > <= >= == !=`,
short-circuit `&&`/`||`, `true`/`false`, with precedence and
parentheses; calls (nested/recursive/forward, plus call statements);
`//` and nested `/* */` comments.

## Current limits (marked in `pirbac.s`)

- Exact frame sizing: each function's prologue reserves only the
  slots it uses (16-byte aligned, patched after the body is parsed);
  budget 256 i64 slots shared by scalars, array elements,
  references and fat pointers; max 128 live vars, max 32 nested
  loops, max 64 functions.
- Max 16 argument slots: 6 registers + stack args (a slice takes two),
  identifiers ≤63 chars, source ≤64 KiB, generated assembly ≤1 MiB.
- Types today: `i64`, distinct `bool` (kind 12; conditions require
  it, explicit `as` casts), `[i64; N]`, `&i64`, `&mut i64`, `&[i64]`,
  `&mut [i64]`, `*i64`, `*mut i64`, structs/enums. Functions return
  `i64`, `bool` or a raw pointer, so
  references still cannot escape a call; whole-reference assignment and
  reference-to-reference are not supported yet. The borrow checker
  is lexical (pre-NLL style): a borrow lives to the end of its
  scope even after its last use, so some safe programs are rejected
  until NLL-style regions arrive. Bounds failures panic via
  `_pirba_panic` (message + exit 1).
- Errors are specific one-liners (undefined variable, borrow
  conflict, use of moved mutable reference, …) and carry the
  current token's position: `error: undefined variable (line 3,
  column 13)`. File-level errors (cannot open input) have no
  position, since no token exists yet.

## Roadmap — memory safety first, in asm

1. `i32`/`u8`/`bool` as distinct types, generics (`Option<T>`),
   nested struct/enum fields, `for`, strings.
2. Explicit heap ownership (`Box`/`Vec`/`String` in opt-in std),
   deterministic drop, reference return types with lifetimes.
3. Exact frame sizing; stack arguments beyond 6 registers;
   modules; inline assembly. (Error line/column positions landed
   2026-12-15; see ROADMAP.md Phase 0.)
4. Self-hosting — the endgame: Pirba written by Pirba itself.
   Rewrite the compiler in Pirba, compile it with the asm `pirbac`
   (stage 0), then self-compile (stage 1 → stage 2) until asm is
   only the bootstrap seed.
