# AGENTS.md — Ferrum project rules & the user's requirements

Instructions for any AI agent (or human) working in this folder.
Read this before touching code.

## What the user wants (locked requirements — do not violate)

Ferrum is a programming language the user is designing. Its goals,
in the user's own words across this project's history:

1. **Memory safety like Rust.** Ownership + borrow checking,
   no `null` (use `Option<T>`), bounds-checked indexing by default,
   no use-after-free / dangling references / data races. Errors must
   be caught at compile time wherever possible.
2. **Memory & hardware control.** Ferrum must give the programmer
   direct, C-like control over memory and hardware: raw pointers
   (`*T` / `*mut T`), precise stack/memory layout, memory-mapped
   hardware addresses, and eventually inline assembly / register
   access. This control is **always explicit and gated behind
   `unsafe`** (an `unsafe { }` block): safe code stays safe by
   default, unsafe code is visibly marked, easy to audit, and the
   programmer's responsibility — never hidden inside the core
   language, runtime, or standard library. Control must stay
   deterministic: no GC, no runtime magic between the programmer
   and the hardware (see rule 3).
   **Safety and hardware control together (Rust model):** they are
   not a tradeoff. Safe code gets full compiler-proven memory
   safety; `unsafe` blocks switch off only the specific guarantees
   the programmer is taking over (bounds, aliasing, validity) while
   the type checker and borrow checker still run. The memory-safety
   guarantee covers safe code as long as every `unsafe` block
   upholds its invariants (valid, aligned, initialized pointers;
   no data races). Small, auditable `unsafe` blocks wrapped in
   safe types (e.g. a volatile MMIO accessor) are the preferred
   pattern — raw hardware access should not spread beyond them.
3. **NO garbage collector.** Never add a GC — not a tracing GC, not
   hidden runtime memory management of any kind. Memory is managed
   deterministically by ownership/borrows and scope exit (like Rust).
   The core language has no allocator and no runtime heap bookkeeping;
   any future allocator/`Rc`-style type must be an explicit, opt-in
   wrapper, never something the core language sneaks in.
4. **Performance & portability.**
   *Performance:* as fast as C — safety must be zero-cost where
   proven: direct assembly output, no LLVM, no C translation layer,
   no libc, no GC pauses, deterministic execution. Panics are
   abort-style (message + exit / trap), no unwinding.
   *Portability:* Ferrum programs are portable source — the same
   `.f` file compiles wherever a backend exists. Today the one
   target is x86-64 Linux (System V ABI, GNU `as`/`ld`, syscalls
   only), and that must stay true: no libc or runtime dependencies
   may creep into compiled programs. Future targets (other
   architectures / OS ABIs) are added by retargeting **only the
   codegen backend** (instruction selection + register/ABI layer in
   `ferroc`), never by forking parser/checker semantics. Truly
   target-specific code (MMIO addresses, inline asm) is explicit
   target-gated `unsafe` code per requirement 2, so portable
   programs remain portable.
5. **The compiler is fully written in assembly.** Hand-written x86-64
   asm (`asm/ferroc.s`), syscalls only. **No Python anywhere in this
   project** — the old Python prototype was deliberately deleted.
   Do not reintroduce Python (or other scripting glue) for the compiler,
   build, or tests. Build/test = `make -C asm` + shell tests.
6. **Eventual self-hosting.** The long-term milestone is the compiler
   rewritten in Ferrum itself, bootstrapped by the asm `ferroc`.
   Until then, `asm/ferroc.s` is the one true compiler source.
7. **Easy to understand.** The user is learning compilers. Keep code
   clear and commented (see the conventions header in `ferroc.s`),
   explain changes in simple language, and be honest about status:
   never claim a feature works before it is implemented *and* tested.

> Honest framing: "as safe as Rust and as fast as C" is a multi-year
> project (Rust took ~9 years to 1.0). Deliver small, tested slices.

## Design pillars the user wants

These are the user's specified design areas for Ferrum. They are
**goals and requirements, not current features** — "Current state"
below says what actually exists today. The locked requirements
above (especially 1–4) always win if anything here conflicts.

- **Memory Safety & Ownership** — every value has one owner;
  ownership moves (non-`Copy` types) or copies (small `Copy`
  types); `&T` / `&mut T` borrows checked with lifetimes/regions;
  deterministic drop at scope exit. No garbage collector, no
  `null`, no use-after-free/dangling references by construction.
- **Type System & Expressiveness** — strong static typing with
  clear, predictable rules: no implicit conversions, exhaustive
  checking (e.g. `match`), algebraic types (`enum`/`Option<T>`
  with niche optimization) so illegal states are unrepresentable.
  Inference only where it stays obvious; the type checker must
  never accept a program by guessing.
- **Expressive Constructs & Data Model** — a rich but
  ownership-friendly data model: structs, enums, arrays/slices,
  tuples, pattern matching, control flow (`if`/`while`/`loop`/
  `for`), closures only if they respect ownership. Value semantics
  by default; heap use is explicit (`Box`/owned allocations in
  the future std), never hidden behind a GC.
- **Concurrency Model** (incl. Concurrency & Metaprogramming) —
  data-race-free by construction: ownership + `Send`/`Sync`-style
  markers make sharing across threads a compile-time-checked
  decision, never a runtime/GC discipline. Threads/async are
  future explicit std types. Metaprogramming (macros, `const`
  evaluation, generics) must stay compile-time, hygienic, and
  auditable — no runtime reflection, no hidden code generation.
- **Ecosystem & Interoperability & Extensibility** — Ferrum must
  interoperate with the existing world: stable C ABI (`extern "C"`),
  linking C/asm object files, calling existing libraries without
  a GC/runtime shim. Extensible by design: module/package system
  for libraries, and compiler targets/passes added behind the
  codegen backend (requirement 4), not by forking the language.
- **Standard Library & Built-in Tooling** — an opt-in `std`
  (collections, I/O via syscalls, formatting, testing) that the
  core language never depends on: `#![no_std]`-style core remains
  usable with zero runtime. Built-in tooling (build, test,
  format, package management) ships with the toolchain and stays
  deterministic, dependency-light, and — like the compiler —
  assembly/shell based, never Python.

## Current state (update this section when it changes)

- Compiler: `asm/ferroc.s` (~2,275 lines, Intel-syntax asm, no libc),
  built by `asm/Makefile` (`make -C asm`), tested by
  `asm/tests/run_tests.sh` (91 tests) and GitHub Actions CI.
- Runtime: `runtime.s` — `_start`, `exit` syscall, `_ferro_panic`
  (prints `panic: array index out of bounds`, exits 1). Array bounds
  checks jump to it.
- Language subset today: `i64`, `[i64; N]` arrays (list/repeat
  literals, `.len()`, bounds-checked index reads/writes incl.
  negative indexes, element compound assignment, literal-length and
  whole-array/array-as-scalar compile errors; arrays are local only
  until references/slices exist), `fn` (≤6 args, `mut` params),
  `let`/`let mut`, assignment + compound assignment (immutable
  assignment is a compile error), `if`/`else if`/`else`, `while`,
  `loop`, `break`/`continue`, nested blocks with lexical scope and
  shadowing, `return`, unary `-`/`!`/`+`, `+ - * / %`,
  `< > <= >= == !=`, short-circuit `&&`/`||`, `true`/`false`,
  calls (nested/recursive/call statements), `//` and nested
  `/* */` comments. Frame budget: 32 i64 slots per function shared
  by scalars and array elements.
- **Full memory safety is NOT implemented yet.** Bounds-checked
  arrays, mutability and scope checking exist, but there is no
  borrow checker, no `&T`/`&mut T`, no slices, no heap/ownership,
  and no `unsafe`/raw-pointer/hardware access yet.
  Do not tell the user otherwise.

## Roadmap (memory safety first, in this order)

1. References, slices and the borrow checker in `ferroc.s`:
   `&T`/`&mut T`, `&[i64]`, deref, ownership/moves, conflict checks.
   Still NO garbage collector at any step.
2. Unsafe escape hatch & hardware control: `unsafe { }` blocks,
   raw pointers / `get_unchecked`, inline assembly, memory-mapped
   hardware access — explicit and auditable only (requirement 2).
3. More types & expressive constructs: `i32`/`u8`/`bool` as distinct
   types, structs, enums/`Option<T>`, `match`, `for`.
4. Completeness & ecosystem: exact frame sizing, stack args >6,
   error positions, function-signature checking, retargetable codegen
   backend, C-ABI FFI + module/package system, opt-in std + built-in
   tooling, and `Send`/`Sync` concurrency markers when threads arrive.
5. Self-hosting: port `ferroc.s` to Ferrum source.

## Working rules

- The compiler is `asm/ferroc.s`; programs compile `.f` → `.s` →
  (`as`/`ld` + `runtime.s`) → native binary. Emitted asm must stay
  AT&T syntax so plain `as file.s` accepts it (like `runtime.s`).
- Follow the conventions at the top of `ferroc.s`: state in memory
  globals, reload after calls, push values that must survive
  recursion, track emitted-program `depth` for call alignment.
- Every feature lands with a test in `asm/tests/run_tests.sh` and a
  green `make -C asm test` run — verify by executing, then report
  results honestly, including failures. The user ordered everything
  built locally for Ferrum (2026-12-15); CI runs the same suite.
- Update `README.md` / `asm/README-ASM.md` limits and this file's
  "Current state" whenever implemented features change.
- Keep artifacts clean: no `*.o`, generated binaries, or `__pycache__`
  left in the tree (`.gitignore` covers them; `asm/ferroc` is the
  one built binary that may stay).
