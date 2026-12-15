# Ferrum roadmap

Adopted 2026-12-15 from the user's roadmap document (Muhammad Yaseen),
with the "where Ferrum stands" section updated to the verified state
on that date. This file is the long-range plan; `AGENTS.md` holds the
locked requirements and the current-state snapshot, and the Bangla
learning page (`learning/`) explains every landed slice.

## Vision and positioning

Ferrum's defensible claim is one language you can audit from the
first instruction to the last: memory-safe by default,
hardware-capable by explicit opt-in, and bootstrapped from a few
thousand lines of assembly.

"An all-rounder no one has built" cannot be tested, and chasing it
invites unbounded scope. A narrower claim can be tested. Rust is
safe and low-level, but its toolchain rests on LLVM. Zig is small
and explicit, but not memory-safe. Go and Swift trade control for a
runtime. Ada/SPARK is safe and verifiable, but heavy. Each piece of
the claim below exists somewhere; the combination, in a toolchain
small enough to read end to end, is the open lane.

**The four-part claim**

- **Safe by default.** Ownership, borrow checking, bounds checks,
  no `null`, no garbage collector.
- **Hardware control, explicitly.** Raw pointers, MMIO and inline
  assembly live only inside `unsafe`, with the type and borrow
  checkers still running.
- **A small trusted base.** No LLVM, no libc, no runtime. The
  compiler compiles itself from an assembly seed.
- **One source, every scale.** The same language runs on a no-heap
  microcontroller (`core` only) and on a server (`std`).

**What "all-rounder" means: domains in tiers**

| Domain | What it needs from Ferrum | Tier | First usable |
| --- | --- | --- | --- |
| Embedded and bare metal | `core` only, MMIO, inline asm, RISC-V and ARM backends | Tier 1 | Phase 5 |
| Kernels and drivers | Layout control, interrupts, linker scripts, safe wrappers over `unsafe` | Tier 1 | Phase 5 |
| Compilers and developer tools | Enums, `match`, strings, files, arenas | Tier 1 | Phase 2 |
| Command-line tools | `std` io and fs, argument parsing, good error messages | Tier 1 | Phase 6 |
| Network servers | Threads, atomics, sockets, `Send` and `Sync` | Tier 1 | Phase 6 |
| WebAssembly | A structured-control-flow backend, JS interop | Tier 2 | After Phase 5 |
| GPU and ML kernels | Accelerator backends, numeric types | Tier 2 | After 1.0 |
| Desktop and mobile apps | C FFI to platform toolkits | Tier 2 | After Phase 5 |
| Scripting and data science | REPL, dynamic typing, a GC | Non-goal | Never |

Tier 1 domains must work at 1.0. Tier 2 domains are reached through
extra backends and C interop after 1.0. Non-goals are refused on
purpose; that refusal is what keeps the rest achievable.

## Where Ferrum stands (verified 2026-12-15)

The assembly seed compiler `asm/ferroc.s` is ~6,537 lines, with 226
end-to-end tests and CI. Landed since the roadmap was drafted:
`unsafe` + raw pointers + volatile MMIO, and structs / enums /
exhaustive `match` (including the `Option { Some(i64), None }`
pattern).

| Area | Works today | Missing |
| --- | --- | --- |
| Toolchain | `ferroc` in hand-written asm, syscalls only; `as`/`ld` + `runtime.s`; 226 tests, CI, Bangla learning page updated every commit; errors carry line/column | Own assembler/linker |
| Types | `i64`, `[i64; N]`, `&i64`, `&mut i64`, `&[i64]`, `&mut [i64]`, `*i64`, `*mut i64`, structs (`i64` fields, by-reference params), enums (tag + `i64` payload, by value) | `u8`, `i32`, `bool`, `usize`, tuples, strings, generics, nested fields |
| Control flow | `if`, `while`, `loop`, `break`, `continue`, recursion, short-circuit `&&`/`\|\|`, exhaustive `match` | `for` |
| Functions | Up to 6 register arguments, forward calls, `i64` or raw-pointer return | Stack arguments, other return types, generics |
| Memory safety | Bounds-checked indexing, lexical borrow checker (many `&` xor one `&mut`, incl. `&Struct`), no dangling references because references cannot be returned | Heap, ownership and drop, reference returns, lifetimes, non-lexical borrows |
| Hardware control | `unsafe { }`, `&raw`/`&raw mut`, address casts + hex literals, pointer arithmetic, unchecked indexing, `volatile_read`/`volatile_write` MMIO — all compile errors outside `unsafe` | Inline assembly, `syscall` intrinsic |
| Hard limits | 32 frame slots, 32 live variables, 64 functions, 16 structs + 16 enums (8 fields/variants), 64 KiB source, 1 MiB output | Exact frame sizing, modules |

**The structural ceiling.** A single pass with no syntax tree was
the right call for getting a spine running in assembly, but it
cannot carry the whole language: generics need monomorphization,
non-lexical borrow checking needs a control-flow graph, and a
second target needs an IR between parser and assembly. The asm
compiler's job is therefore to be the seed, not the final compiler:
grow it only as far as the subset a compiler written in Ferrum
needs, then freeze it. Requirement 5 is read accordingly: **stage 0
is assembly; stage 1 onward is Ferrum.**

## Design decisions (decision log)

| Decision | Recommendation | Decide by |
| --- | --- | --- |
| Reference model | Second-class references plus owned types first (enough to write the compiler); then reference returns with elided lifetimes; explicit lifetimes last, only for structs holding references | Design Phase 1, build Phase 3 |
| Borrow-checker engine | Non-lexical, on a typed control-flow graph (MIR) lowered from the AST; keep room for location-sensitive rules | Phase 2 (needs the AST) |
| Generics and metaprogramming | Monomorphized generics with a small trait system, plus compile-time `const` evaluation. No text or token macros | Phase 3 |
| Error handling | `Result<T, E>` with `?`. Panics abort with no unwinding | Phase 3 |
| Allocation | `core` has no allocator. `alloc` collections take an allocator parameter with a default. Nothing allocates unless the code says so | Phase 3 |
| Integer overflow in safe code | Trap by default. `wrapping_` and `checked_` operations are explicit. No undefined behavior reachable from safe code | Phase 1 (changes codegen) |
| Concurrency | Threads, atomics and channels, data-race freedom checked by the compiler. Async deferred until after 1.0 | Phase 6 |
| Portability layer | Linux: raw syscalls, no libc. Windows/macOS: link the system libraries (their syscall numbers/ABIs are not stable for applications). "No libc" is scoped to Linux | Phase 5 |
| Speed without LLVM | Own SSA optimizer, tuned against a benchmark suite compared with C. "As fast as C" is a measured target, not a promise. Keep the IR clean so another backend stays possible | Phase 4 |

**Principles that settle ties**

- Explicit beats implicit: no implicit conversions, no hidden
  allocation, no hidden control flow.
- The checker never accepts a program by guessing. Inference stays
  where the answer is obvious.
- Every feature must serve a Tier 1 domain and fit in the written
  spec; if it cannot be specified, it is not ready.
- `unsafe` stays small, auditable, and wrapped in safe types; the
  toolchain can list every `unsafe` block in a program.

## Architecture

One pipeline with a single seam, the SSA IR, so a new target means
a new back end and nothing else. The front end checks everything
the language promises; back ends only turn checked IR into machine
code (requirement 4: retarget only codegen).

**Bootstrap chain**

1. Stage 0: `ferroc`, the assembly compiler. Frozen once it can
   build stage 1.
2. Stage 1: the compiler rewritten in Ferrum, built by stage 0.
3. Stage 2: stage 1 compiles its own source.
4. Stage 3: stage 2 compiles the source again. Stages 2 and 3 must
   be byte-identical; that fixed point is the proof of self-hosting.

The front end is built as a library, not only a binary, so the
formatter, language server and doc tool reuse the same parser and
checker.

## Phased roadmap

Each phase ends in a gate that is a passing test, not a feeling. A
phase starts when the gate above it has passed. Phase 2 is the
pivot: after it, every new feature is written in Ferrum instead of
assembly. Effort is the roadmap author's estimate for one part-time
developer (roughly 3.5 to 7 years total; phases 4–7 can overlap
with contributors). Work proceeds slice after slice under the
user's don't-stop order (2026-12-15) until Ferrum is genuinely
number one; every slice lands with tests, a CI verdict, and a
Bangla learning update.

| Phase | Must deliver | Rough effort | Status |
| --- | --- | --- | --- |
| 0. Charter and spec | Charter with tiers/non-goals; memory model and grammar v0; decision log; accept-and-reject test format with expected error text; line/column in every error | 2–4 weeks | This file + `AGENTS.md`; error line/column landed 2026-12-15 |
| 1. Seed language | Distinct `u8`/`i32`/`u64`/`usize`/`bool` with `as` casts, bitwise ops and shifts; exact frame sizing and stack arguments; `unsafe`, raw pointers, `syscall` intrinsic, minimal inline asm; structs, enums, `match`, `for`; byte/string slices; constants and statics; simple modules; bump allocator. Stage 1 uses arenas + index handles, so no generics needed yet | 3–6 months | unsafe/MMIO, structs/enums/`match`, error positions, bitwise/shifts, distinct `bool`, overflow trap, `syscall` intrinsic, string literals/``syscall` intrinsic donestr` done |
| 2. Self-hosting | Lexer, parser to AST, checker and codegen in Ferrum; differential tests (stage 1 output = stage 0 output on the corpus); self-compile to the fixed point; asm frozen as seed; front end as a library | 4–8 months | Not started |
| 3. Types and ownership | Monomorphized generics + small traits; `Option`, `Result`, `?`; exhaustive `match`; moves and `Drop`; `Box`/`Vec`/`String` in `alloc`; MIR + non-lexical borrow checker; reference returns, lifetime elision, explicit lifetimes; `unsafe`-audit command | 8–14 months | Not started |
| 4. Backend and speed | SSA IR; inlining, constant folding, dead-code removal, bounds-check elimination; register allocation; own assembler and ELF writer; benchmark suite against C in CI; minimal debug info | 6–12 months | Not started |
| 5. Targets and FFI | AArch64 and RISC-V backends; freestanding target; WebAssembly; `extern "C"`, `repr(C)`, linking existing objects; Windows/macOS system layers | 6–10 months | Not started |
| 6. Concurrency and std | Threads on `clone` + futex; atomics with a defined memory model; `Send`/`Sync` checks; channels and mutexes; `HashMap`/`BTreeMap`; formatting, io, fs, net, time; `#[test]` framework | 6–12 months | Not started |
| 7. Tooling and ecosystem | `ferrum build/run/test/fmt/doc/check`; package manager with lockfile and content hashes; language server; reproducible builds; documentation book | 6–12 months | Not started |
| 8. Stabilize 1.0 | Spec freeze, editions policy, published compatibility suite, security review of `unsafe` in `std`, migration guides | 3–6 months | Not started |

**Parallel tracks** (optional for 1.0, none may delay a phase gate):
verification-lite (`requires`/`ensures` + range refinements),
capability-based std, bootstrappable/reproducible-by-construction
builds, and a written core calculus the borrow checker is tested
against.

## Tooling, standard library and ecosystem

One static toolchain binary plus a layered standard library, so
the same project targets a microcontroller or a server by changing
the target, not the code.

| Layer | Contains | Needs | Used by |
| --- | --- | --- | --- |
| `core` | Primitive types, `Option`, `Result`, slices, iterators, atomics, volatile access, intrinsics | Nothing: no heap, no OS | Embedded, kernels, every layer |
| `alloc` | `Box`, `Vec`, `String`, the allocator trait, arenas | An allocator | Any program with a heap |
| `std` | io, fs, net, threads, time, process, arguments, formatting | The `sys` layer | CLI tools, servers |
| `sys` | Syscall wrappers on Linux; system-library bindings on Windows/macOS | The target OS | `std` only |

**Toolchain rules:** one `ferrum` binary (`build`, `run`, `test`,
`fmt`, `doc`, `check`, `pkg`, plus an `unsafe` audit);
deterministic, byte-identical builds; packages with a manifest,
lockfile, content hashes and vendoring by default, no package code
running during a build; C interop without a shim (`extern "C"`,
`repr(C)`, linking `.o`/`.a`, generated headers); formatter and
language server reuse the front-end library; **no Python** —
tooling is Ferrum and shell.

## Risks and scope control

The biggest risk is scope: an "all-rounder" has no natural finish
line. The tier list and non-goals are binding; the asm compiler is
time-boxed to Phase 1 and frozen at the fixed point (never add
generics or non-lexical borrows to it); ownership soundness gets a
written core calculus and an accept-and-reject corpus that grows
with every bug; speed claims are measured against C in CI with the
gap published; "no libc" is scoped to Linux; every phase gate
leaves something usable; claims never outrun tested reality.

**Cut for good:** garbage collector, exceptions, inheritance,
implicit conversions, runtime reflection, text and token macros.

**Defer past 1.0:** async/await, closures (until they fit
ownership), GPU targets, a REPL, debugger integration beyond basic
debug info.

## Next steps (in order)

- [x] Adopt this roadmap; reword requirement 5 (stage 0 is
  assembly, the rest is Ferrum) in `AGENTS.md`.
- [x] Line and column positions in every `ferroc` error; tests
  assert on error text, not only exit codes. (2026-12-15)
- [ ] `u8`, `bool` and `usize` as real distinct types, with `as`
  casts, bitwise operators and shifts; overflow traps in safe code.
- [ ] Exact frame sizing, then stack arguments beyond six registers.
- [ ] `syscall` intrinsic; write `read`/`write`/`exit` wrappers in
  Ferrum itself.
- [ ] Byte/string slices (`&[u8]`, string literals) toward writing
  the stage 1 compiler.
- [ ] Memory-model page: what is checked, what traps, what is
  undefined, including the overflow rule.
- [ ] Choose the module mechanism stage 1 will use; start with
  include-style files.

**Open questions for the user**

- Which second target comes first: AArch64 or RISC-V?
- Are Windows and macOS needed for 1.0, or Tier 2?
