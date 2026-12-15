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
5. **Stage 0 is assembly; stage 1 onward is Ferrum** (roadmap,
   adopted 2026-12-15). The bootstrap seed is hand-written x86-64
   asm (`asm/ferroc.s`), syscalls only, grown only as far as the
   subset the Ferrum-written compiler needs, then frozen.
   **No Python anywhere in this
   project** — the old Python prototype was deliberately deleted.
   Do not reintroduce Python (or other scripting glue) for the compiler,
   build, or tests. Build/test = `make -C asm` + shell tests.
6. **Self-hosting is the endgame (user, 2026-12-15: "in future
   ferrum will be written by ferrum itself").** The compiler will be
   rewritten in Ferrum itself: the asm `ferroc` is stage 0 (the
   bootstrap seed), it compiles the Ferrum-written compiler
   (stage 1), and that compiler then compiles itself (stage 2)
   until asm is only the seed. Until then, `asm/ferroc.s` is the one
   true compiler source. Feature priority serves self-hosting:
   slices/strings, structs/enums/`match`, file/syscall std, modules
   and dynamic collections are what writing the compiler in Ferrum
   needs, so they outrank cosmetic features.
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

- Compiler: `asm/ferroc.s` (~6,537 lines, Intel-syntax asm, no libc),
  built by `asm/Makefile` (`make -C asm`), tested by
  `asm/tests/run_tests.sh` (217 tests) and GitHub Actions CI.
- Runtime: `runtime.s` — `_start`, `exit` syscall, `_ferro_panic`
  (prints `panic: array index out of bounds`, exits 1). Array and
  slice bounds checks jump to it.
- Language subset today: `i64`, distinct `bool` (conditions require it, explicit `as` casts), `[i64; N]` arrays (list/repeat
  literals, `.len()`, bounds-checked index reads/writes incl.
  negative indexes, element compound assignment, literal-length and
  whole-array/array-as-scalar compile errors), `&i64`/`&mut i64`
  references and `&[i64]`/`&mut [i64]` slices (whole-array, element
  and range borrows `&a[1..3]`, deref, reborrows, `&` copies /
  `&mut` moves, lexical borrow checker: many `&` XOR one `&mut`, no
  direct read under `&mut`, no direct write under any borrow, no
  mutation through shared references, no use-after-move),
  structs (`struct Point { x: i64, y: i64 }`, named-field literals,
  field read/write, copy/whole-assign, `&Point`/`&mut Point` params
  under the borrow checker; fields are `i64` for now, structs pass
  by reference only), enums (`enum Shape { Circle(i64), Empty }`,
  tag+payload, pass by value) with exhaustive `match` (missing
  variant without `_` is a compile error; `Option { Some(i64),
  None }` pattern works, generics later),
  `unsafe { }` escape hatch with `*i64`/`*mut i64` raw pointers
  (`&raw`/`&raw mut` places, `addr as *mut i64` casts incl. hex
  literals, `p.add(n)`/`p += n` arithmetic, unchecked `p[i]` and
  `get_unchecked`, `volatile_read`/`volatile_write` MMIO — all
  compile errors outside `unsafe`), `fn` (≤6 argument registers, a
  slice takes two; `mut` params; signatures pre-scanned and checked
  incl. forward calls; return type `i64` or a raw pointer),
  `let`/`let mut`, assignment + compound assignment (immutable
  assignment is a compile error), `if`/`else if`/`else`, `while`,
  `loop`, `break`/`continue`, nested blocks with lexical scope and
  shadowing, `return`, unary `-`/`!`/`+`/`*`/`~`, `+ - * / %`,
  bitwise `& | ^` and shifts `<< >>` (shift count ≥64/negative
  panics), binary `0b` literals, error line/column positions,
  `< > <= >= == !=`, short-circuit `&&`/`||`, `true`/`false`,
  calls (nested/recursive/call statements), `//` and nested
  `/* */` comments. Frame budget: 256 i64 slots (exact-sized per function) per function shared
  by scalars, array elements, references and slice fat pointers.
- **Full memory safety is NOT implemented yet.** Bounds checking,
  mutability, scope checking, a lexical (pre-NLL) borrow checker and
  an `unsafe` escape hatch exist, but there is no
  heap/ownership/drop, no reference return types or lifetimes, and
  no inline assembly yet. Do not tell the user otherwise.
- Learning: `learning/` Bangla HTML/CSS/JS site (24 lessons),
  updated in every commit per the working rule below.

## Roadmap

The full phased roadmap (vision, domain tiers, decision log,
phases 0–8 with gates, risks, next steps) lives in `ROADMAP.md`,
adopted from the user's roadmap document on 2026-12-15. In short:
Phase 0 charter/spec → Phase 1 seed language (distinct
`u8`/`bool`/`usize`, bitwise/shifts, error positions, exact frames
+ stack args, `syscall` intrinsic, strings, modules) → Phase 2
self-hosting (the pivot) → Phase 3 generics/ownership/NLL →
Phase 4 SSA backend + speed → Phase 5 targets/FFI → Phase 6
concurrency/std → Phase 7 tooling/ecosystem → Phase 8 stabilize
1.0. Still NO garbage collector at any step. Update `ROADMAP.md`'s
status column as slices land.

## Working rules

- **Don't-stop order (user, 2026-12-15): work continues slice after
  slice until Ferrum is genuinely number one** — "kaj cholte thakbe
  jotokkhon na eita ekdom 1 number moto hocche". Each verified slice
  merges to main and the next roadmap slice starts without waiting
  for a fresh order; report every slice's local tests and CI verdict
  as it lands. Only a user stop order pauses this.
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
- **Bangla learning section, updated in EVERY commit (user order,
  2026-12-15).** `learning/` is an HTML/CSS/JS site that teaches
  Ferrum in simple Bangla a 10-year-old can understand (story →
  detailed what-is-what → code → line-by-line meaning → remember →
  try it → quiz). Every commit that adds or changes a feature must,
  in the same commit: add/fix the matching lesson in
  `learning/app.js` (`lessons`) and prepend a plain-Bangla entry to
  `updates` saying what arrived, why it matters, and which lesson
  teaches it. No commit ships a feature the learning page does not
  explain. See `learning/README.md`.
  **Design rule (user, 2026-12-15): no emoji anywhere in
  `learning/` — SVG icons only — and keep the design premium**
  (dark iron/forge theme, copper accent, refined type and spacing;
  still simple enough for a 10-year-old to read).
- Keep artifacts clean: no `*.o`, generated binaries, or `__pycache__`
  left in the tree (`.gitignore` covers them; `asm/ferroc` is the
  one built binary that may stay).
