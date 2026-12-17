# 88 — Safety Sanitizers, Debug-Mode Checks, and a Miri-like Interpreter (v2)

## 0. Status — read this first

**UNIMPLEMENTED. Design/specification only.**

- No sanitizer, debug-check instrumentation, interpreter, runtime, IR, or
  compiler code exists in this repository at the time of writing. The repo
  contains a charter and a README; there is nothing to instrument yet.
- Every flag, command, diagnostic code, and file layout named below is a
  **proposal**, not an existing interface. Names may change when the
  bootstrap compiler and IR land.
- No performance, overhead, coverage, or detection-rate number in this
  document is a measurement. Targets are labelled *target*; anything else
  is a requirement to be measured later, per the charter rule "no claim
  without numbers."
- This document does not move any roadmap gate by itself. It defines what
  "done" would mean so a future implementation can be judged against it.

Dependencies that must exist before any of this can be built (all currently
absent): a defined IR/MIR, an ownership/borrow model with specified
`unsafe` semantics, an allocator/runtime, a threading model, and a
diagnostic infrastructure with trilingual (English = Bangla = Banglish
1:1:1) messages. Where this spec depends on an undecided question, it says
so under *Open questions* (§11) instead of silently assuming an answer.

## 1. Goals and non-goals

### Goals

1. **Catch, at run time, the memory and arithmetic errors that the static
   checker cannot rule out** — chiefly those reachable through `unsafe`
   blocks, FFI, inline assembly, and compiler bugs — and report them with
   a precise, trilingual diagnostic instead of silent corruption.
2. **Make debug builds strict by default**: bounds, overflow, and
   invariant checks on, so ordinary development finds bugs early, in the
   spirit of Rust debug builds and Go's always-on bounds checks.
3. **Provide a Miri-like interpreter** that executes the program on an
   abstract machine with full provenance and aliasing-model checking, for
   validating `unsafe` code far more deeply than native sanitizers can,
   at the cost of speed.
4. **Zero cost when off**: a release build without sanitizers must contain
   no sanitizer runtime, no shadow memory, and no instrumentation residue.
   Safety in release comes from the static checker, not from checks that
   were compiled out — that distinction must stay honest in all docs.

### Non-goals

- Sanitizers are **not** a substitute for the ownership/borrow checker.
  Safe code should be unable to express the errors in §3 at all; the
  sanitizer exists for the `unsafe`/FFI/compiler-bug residue.
- Not a security boundary: sanitizer builds are for testing, not for
  hardening a shipped binary against adversarial input.
- No attempt to sanitize inside foreign (C) libraries beyond the FFI
  boundary checks in §6.3, unless the foreign code is itself built with
  a compatible sanitizer.
- The interpreter is not a production execution engine and not a
  replacement for native tests; it is a checker that happens to execute.

## 2. Modes and proposed interface

Three independent axes, proposed spelling (to be confirmed against the
eventual CLI design):

| Axis | Proposed flag | Values | Default |
|---|---|---|---|
| Profile | `--profile` | `dev`, `release` | `dev` |
| Sanitizers | `--sanitize` | comma list of `address`, `undefined`, `leak`, `thread`, `memory` (uninitialized reads), or `all`, `none` | `none` |
| Interpreter | subcommand | `pirbaba miri run`, `pirbaba miri test` | — |

Rules:

- `--profile dev` enables the cheap debug checks of §4. `--profile
  release` disables them **only** where the static checker or a proof
  obligation covers the same property; §4.2 lists which checks may never
  be silently dropped.
- Sanitizers compose with either profile but are expected mainly with
  `dev`. `--sanitize` with `release` must warn that optimisation can
  move/merge the operations being checked and weaken reports.
- Unknown sanitizer names, contradictory combinations (e.g. `thread`
  before a threading model exists), and sanitizers on a target without
  support are **hard errors** (exit code 2, trilingual diagnostic), never
  silent no-ops. A user who asked for checking must never believe they
  got it when they did not.
- Environment overrides, if any, follow flags > env > config > defaults,
  and the effective mode is printed in every sanitizer/interpreter run
  header. (Proposed; consistent with the project's general config rule.)
- Sanitizer and interpreter runs exit non-zero on the first reported
  error by default; a `--keep-going`-style option may collect multiple
  reports but must still exit non-zero if any occurred.

## 3. Check taxonomy — what must be detected

Each check gets a stable diagnostic code (proposed prefix `SAN-`) and a
trilingual message. "Safe code" column states whether safe Pirbaba code
should be able to trigger it at all; if not, a trigger in safe code is a
compiler bug and the report must say so.

| # | Check | Proposed code | Triggerable from safe code? |
|---|---|---|---|
| 1 | Heap buffer overflow / underflow (read and write) | `SAN-ADDR-HEAP-OOB` | No |
| 2 | Stack buffer overflow / underflow | `SAN-ADDR-STACK-OOB` | No |
| 3 | Global/static buffer overflow | `SAN-ADDR-GLOBAL-OOB` | No |
| 4 | Use-after-free | `SAN-ADDR-UAF` | No |
| 5 | Use-after-scope / use-after-return (stack) | `SAN-ADDR-UAS` | No |
| 6 | Double free / free of non-heap or interior pointer | `SAN-ADDR-BADFREE` | No |
| 7 | Null / absent-value dereference (via `unsafe` or FFI only; the language has no null) | `SAN-ADDR-NULL` | No |
| 8 | Misaligned access | `SAN-UB-ALIGN` | No |
| 9 | Uninitialized read (memory sanitizer) | `SAN-MEM-UNINIT` | No |
| 10 | Signed integer overflow (debug/`undefined`) | `SAN-UB-IOVERFLOW` | Yes, as a defined panic in dev; see §4 |
| 11 | Division / remainder by zero; `INT_MIN / -1` | `SAN-UB-DIVZERO` | Yes, defined panic in all profiles |
| 12 | Oversized / negative shift | `SAN-UB-SHIFT` | Yes, defined panic in dev |
| 13 | Out-of-range float→int cast | `SAN-UB-FCAST` | To be decided (§11) |
| 14 | Invalid enum discriminant / invalid bool / invalid UTF-8 where the type requires it | `SAN-UB-INVALID-VALUE` | No |
| 15 | Data race (thread sanitizer; only once threads exist) | `SAN-THREAD-RACE` | No |
| 16 | Memory leak at exit (leak sanitizer; opt-in) | `SAN-LEAK` | Possible via reference cycles if the language grows them; otherwise no |
| 17 | Stack overflow (guard page + explicit check) | `SAN-STACK-OVERFLOW` | Yes; must be a clean diagnostic, never a segfault with no message |
| 18 | Borrow/aliasing-model violation at run time (`unsafe` raw-pointer use) | `SAN-ALIAS` | No; primarily an interpreter check (§7), best-effort natively |

Explicitly out of scope for v2 sanitizers: use-after-move and double
mutable borrow in safe code (static-checker errors, not run-time checks),
and logic errors (wrong answers) — sanitizers detect invalid operations,
not incorrect programs.

## 4. Debug-mode checks (no sanitizer required)

### 4.1 Checks on in `--profile dev`

- Array/slice index bounds, with index and length in the message.
- Signed and unsigned integer overflow, negation overflow, shift bounds.
- Division/remainder by zero (all profiles; listed here for completeness).
- `Option`/result unwrap of the absent/error case, with source location.
- Debug assertions (`debug_assert`-equivalent, trilingual keyword TBD):
  evaluated in dev, removed in release, and **must be side-effect-free by
  lint** — a debug assertion whose removal changes behaviour is a bug the
  tooling should flag.
- Contract/invariant checks if/when the language gains them (not assumed).

### 4.2 Release-mode honesty rules

- A dev check may be removed in release only if (a) the property is
  statically guaranteed, or (b) the language spec defines the release
  behaviour (e.g. wrapping arithmetic, if that is the chosen semantics —
  currently undecided, §11). "It was slow" is not a justification.
- Bounds checks: removable only per-access where the compiler proves the
  index in range; the proof, not the profile, does the removing. This is
  the Go/Rust model and the only one compatible with the charter's
  memory-safety claim.
- Every check that differs between dev and release must be listed in one
  authoritative table in the language reference, so users are never
  surprised. This document's table is the seed for that list, not a
  substitute for it.

## 5. Native sanitizer design (proposed architecture)

Instrumentation is an IR pass, run after borrow checking and before code
generation, so it sees typed operations with source spans and ownership
information that a binary rewriter would have to guess.

1. **Shadow memory** (address/memory sanitizers): 1 shadow byte per 8
   bytes of application memory encoding addressability (and, for the
   memory sanitizer, initialization). Loads/stores consult shadow before
   access; a poisoned shadow byte produces the report in §8.
2. **Redzones and quarantine**: heap allocations get poisoned redzones on
   both sides; freed blocks enter a quarantine queue and stay poisoned
   so use-after-free is caught deterministically rather than by luck.
   Stack variables and globals get redzones likewise; stack slots are
   poisoned on scope exit to catch use-after-scope.
3. **Allocation metadata**: size, allocation site, free site, and thread
   id recorded per block, so a report can show *where the memory was
   allocated and freed*, not only where it was misused.
4. **Allocator integration**: the runtime allocator must expose hooks for
   poisoning/quarantine. If Pirbaba ever links a foreign allocator, the
   sanitizer build must substitute its own or refuse `--sanitize=address`
   loudly. Silently missing heap checks is the failure mode to avoid.
5. **Undefined-behaviour checks**: arithmetic/alignment/invalid-value
   checks from §3 emitted inline at the operation, no shadow memory
   needed; these are the cheapest sanitizer and the first to implement.
6. **Thread sanitizer** (deferred until a threading model exists):
   happens-before tracking via vector clocks or equivalent; must
   understand the language's own synchronisation primitives, not only
   foreign ones.
7. **Leak sanitizer** (opt-in, at exit): reachability scan from roots;
   reports allocation site and size per leaked block. Off by default
   because intentional process-lifetime allocations are legitimate.
8. **No residue when off**: with `--sanitize=none` the pass does not run,
   the runtime is not linked, and object files must be byte-identical to
   a build where the feature was never mentioned (acceptance test A7).

Known limits to document for users, not hide: sanitizers catch errors on
paths actually executed; redzones have finite size, so a wild access far
from any allocation may hit unmapped memory and crash before reporting;
optimised code can make stack traces approximate.

## 6. Interaction with `unsafe`, FFI, and assembly

1. **`unsafe` blocks** are the primary sanitizer target. Entering
   `unsafe` must not disable instrumentation; the whole point is checking
   what the static checker was told to trust.
2. **Raw pointers** carry provenance (§7.2). Natively, provenance is
   best-effort (allocation-base tracking); in the interpreter it is exact.
   The docs must state which guarantee applies in which mode.
3. **FFI boundary**: pointers/lengths crossing into foreign code are
   validated on entry (non-null where required, length within the
   allocation, alignment) and foreign returns are validated before safe
   code touches them. Memory owned by foreign code is marked foreign in
   shadow/metadata so reports distinguish "our bug" from "their bug."
4. **Inline assembly** (and the assembly-written bootstrap itself) cannot
   be instrumented instruction-by-instruction in v2. Rule: assembly that
   touches memory must declare its accesses, or run under the
   interpreter's foreign-call shim (§7.4), or be excluded with an
   explicit, greppable annotation that appears in the run header. No
   silent uninstrumented memory access.

## 7. Miri-like interpreter plan

### 7.1 Purpose and shape

`pirbaba miri` (name proposed) executes the program's IR/MIR on an
abstract machine instead of native code, checking every operation against
the language's operational semantics. It exists to validate `unsafe` code
and the aliasing model — the things native sanitizers check only
approximately. It is expected to be orders of magnitude slower than
native execution; that is acceptable for a checker and must be stated
plainly so nobody benchmarks it as a runtime.

### 7.2 Abstract machine requirements

- **Provenance**: every pointer is (allocation id, offset, borrow tag),
  never a bare integer. Integer-to-pointer casts are errors unless the
  spec explicitly permits them in `unsafe` with a stated semantics.
- **Aliasing model**: enforce the language's chosen model (stacked
  borrows, tree borrows, or a Pirbaba-specific model — undecided, §11)
  on every access through a raw pointer or reference.
- **Initialization tracking**: per-byte initialized/uninitialized state;
  reading uninitialized memory, including through padding and
  partially-written structs, is an error.
- **Invalid values**: creating an invalid bool/enum discriminant/`char`/
  reference (null, dangling, misaligned) is an error at creation, not
  only at use.
- **Determinism**: a fixed seed by default; address layout, hash seeds,
  and scheduling choices derive from it, so a failing run reproduces
  byte-for-byte. A `--seed` option explores other schedules/layouts.
- **Undefined behaviour is a hard stop** with the §8 diagnostic; the
  interpreter never "does what the hardware would do."

### 7.3 What the interpreter must not do

- It must not be the definition of the language by accident: the spec
  defines semantics, the interpreter implements them, and divergences
  are bugs in one or the other, triaged explicitly.
- It must not silently skip code it cannot interpret (see §7.4).

### 7.4 Foreign calls, syscalls, assembly

- A small, explicit shim set (allocation, I/O to stdout/stderr, exit,
  time/randomness from the seed) is interpreted natively by the checker.
- Any other foreign call or inline assembly is an error by default,
  naming the call site. An opt-in "trusted foreign" annotation may stub
  a call with declared effects; every stub used is listed in the run
  header so a green run never overclaims what was checked.
- No real filesystem/network/process access from interpreted code in v2;
  the interpreter is a sandbox by construction.

### 7.5 Relationship to native sanitizers

| Property | Native sanitizers | Interpreter |
|---|---|---|
| Speed | ~1.5–3× slowdown (target, §9) | 10–1000× slowdown (expected) |
| Aliasing model | Best-effort | Exact |
| Provenance | Best-effort | Exact |
| Uninitialized reads | Memory sanitizer only | Always |
| Foreign code | Boundary checks | Shim or error |
| Use in CI | Every test run | `unsafe`-heavy crates/tests, nightly |

## 8. Diagnostics

Every report, from any mode, contains:

1. Diagnostic code (§3) and a one-line summary.
2. The operation that failed and its source span (file, line, column),
   with the offending source line shown.
3. The facts: address/offset, allocation size, index vs. length, or
   operand values, as applicable.
4. History where relevant: allocation site, free site, borrow creation
   site — each with its own span.
5. A stack trace of Pirbaba frames (foreign frames marked as such).
6. **Trilingual rendering**: the full message in the user's selected
   language — English, Bangla script, or Banglish — with identical
   information content (1:1:1 per charter). Codes, numbers, and spans are
   language-independent. Example of the required parity (wording is a
   draft, to be reviewed by a Bangla speaker before shipping):

   - EN: `error[SAN-ADDR-UAF]: use of freed memory at main.prr:12:5`
   - BN: `ত্রুটি[SAN-ADDR-UAF]: মুক্ত করা মেমোরি ব্যবহার, main.prr:12:5`
   - Banglish: `bhul[SAN-ADDR-UAF]: mukto kora memory bebohar, main.prr:12:5`

7. Exit code: non-zero and distinct per category if the CLI design
   allows; at minimum, sanitizer/interpreter failure ≠ program's own
   non-zero exit ≠ compiler error, and the three are distinguishable.

A report that lacks the allocation/free history for a heap error, or that
appears in only one language, is a bug against this spec.

## 9. C / Rust / Go comparison criteria

The charter requires measuring against C (speed), Rust (safety), and Go
(compile time). For this slice, the comparison is about checking power
and overhead. **None of these comparisons has been run; all are criteria
for future acceptance, with the reference tools named so the comparison
is reproducible.**

| Criterion | C reference | Rust reference | Go reference | Pirbaba acceptance target |
|---|---|---|---|---|
| Heap OOB / UAF detection | ASan (`-fsanitize=address`) | Miri; ASan via `-Zsanitizer` | Race detector only; bounds checks always on | Detect every §3 case ASan detects on the shared corpus (§10), natively |
| UB detection (overflow, alignment, invalid value) | UBSan | Debug checks + Miri | Defined semantics (no UB class) | Match UBSan's classes that exist in Pirbaba's semantics |
| Data-race detection | TSan | Miri (limited), loom-style testing | `-race` detector | Match Go `-race` on the shared corpus once threads exist |
| Uninitialized reads | MSan | Miri | Impossible in safe Go | Interpreter always; native via `memory` sanitizer |
| Aliasing-model checking | None (no model) | Miri (stacked/tree borrows) | None (GC, no raw aliasing model) | Interpreter enforces Pirbaba's model exactly |
| Sanitizer run-time overhead | ASan ≈2× (published figure; re-measure locally) | Miri 10–1000× | `-race` ≈5–10× (published; re-measure) | Native address+undefined ≤3× geomean on the bench suite (*target*) |
| Sanitizer memory overhead | ASan ≈2–3× | Miri n/a | `-race` ≈5–10× | ≤3× resident memory (*target*) |
| Debug-check overhead | n/a | Rust dev vs release | Always-on bounds checks | Dev profile ≤2× release geomean (*target*); release bounds-check cost measured vs C and Go, reported, not hidden |
| Compile-time cost of instrumentation | gcc/clang `-fsanitize` build time | `cargo miri` setup cost | `go build -race` | Sanitizer build ≤1.5× plain dev build time (*target*, Go-compile-speed charter) |
| Release residue | None when off | None when off | n/a | Byte-identical objects, §5.8 |
| Diagnostic quality | ASan report (allocation/free stacks) | Miri report (borrow history) | Race report (both accesses) | §8 contents, trilingual — the axis where Pirbaba must beat all three, since none offers Bangla/Banglish |

Method rules for when these are measured: same corpus, same machine,
median of ≥5 runs, geomean reported with the per-case table, raw numbers
published alongside any claim. A target missed is reported as missed,
with the number, not quietly re-targeted.

## 10. Test plan

1. **Trigger corpus**: one minimal program per §3 check that must be
   caught, in each applicable mode (dev checks, each sanitizer,
   interpreter). Each test asserts the diagnostic code and exit status,
   not just "it crashed."
2. **Clean corpus**: correct programs — including correct `unsafe` code,
   correct FFI, edge-case arithmetic (`INT_MIN`, empty slices, zero-size
   allocations) — that must run clean in every mode. False positives are
   release-blocking.
3. **Differential corpus**: the same bugs expressed in C (ASan/UBSan/
   TSan), Rust (Miri/debug), and Go (`-race`/bounds) to verify §9 parity
   claims case by case, with divergences explained, not averaged away.
4. **Fuzzing**: structure-aware fuzzing of the interpreter against native
   sanitizer builds — any input where one reports an error and the other
   runs clean (or they disagree on the code) is a bug to triage.
5. **Trilingual tests**: every `SAN-` code rendered in all three
   languages; a missing translation fails the build, per 1:1:1.
6. **Overhead benchmarks**: the project's bench suite under each mode,
   reported per §9 method rules, tracked over time so overhead
   regressions are visible.
7. **Bootstrap self-check**: once the compiler is self-hosted, the
   compiler's own test suite runs under sanitizers and, for its
   `unsafe` parts, under the interpreter.

## 11. Open questions (decisions needed before implementation)

1. Integer overflow semantics in release: wrap, saturate, panic, or
   undefined-but-checked? This decides whether §3 #10 is a sanitizer
   check or a language guarantee.
2. Float→int cast semantics (§3 #13): saturating (Rust), undefined (C),
   or panic?
3. The aliasing model (§7.2): stacked borrows, tree borrows, or a
   simpler Pirbaba model? The interpreter cannot be built before this
   is specified.
4. Threading model: threads, async, actors, or none in v2? Decides
   whether `thread` sanitizer exists at all.
5. Allocator ownership: does Pirbaba always own its allocator (needed
   for §5.4), including when embedded in a foreign process?
6. Keyword/flag spellings in Bangla and Banglish for `--sanitize`,
   profile names, and the interpreter subcommand (1:1:1 applies to the
   CLI too).
7. Reference cycles / leak semantics (§3 #16): can safe code leak by
   design, and is that an error or a documented possibility?

## 12. Acceptance criteria

This slice is done only when **all** of the following are demonstrated
with evidence (test output and measurements), not asserted:

- [ ] A1. Every §3 check has a trigger test caught with the correct
      diagnostic code in its applicable modes, and a clean-corpus
      counterpart with no false positive.
- [ ] A2. `--profile dev` catches §4.1 violations; the dev/release
      difference table exists in the language reference and matches
      observed behaviour.
- [ ] A3. Unknown/unsupported sanitizer requests fail loudly (exit 2,
      trilingual), never silently.
- [ ] A4. Interpreter enforces provenance, aliasing model, and
      initialization exactly; deterministic under a fixed seed;
      foreign calls error or are listed as trusted stubs.
- [ ] A5. Every diagnostic renders fully in English, Bangla, and
      Banglish with §8 contents; missing translation breaks the build.
- [ ] A6. §9 overhead targets measured by the stated method and
      reported with raw numbers, pass or fail.
- [ ] A7. `--sanitize=none` release objects byte-identical to a build
      with sanitizers never mentioned; no sanitizer runtime linked.
- [ ] A8. Differential corpus vs C/Rust/Go run and divergences
      explained in writing.
- [ ] A9. Fuzz campaign (interpreter vs native) run for a stated
      duration with disagreements triaged to zero open.
- [ ] A10. User-facing docs state the limits (§5, §7.1) honestly:
      executed-paths-only, interpreter speed, foreign-code boundary.

Until A1–A10 hold, the correct status line for this slice is the one at
the top of this document: **unimplemented**.

## 13. Proposed rollout order

1. Undefined-behaviour checks (§5.5) + dev-profile checks (§4) — cheapest,
   no shadow memory, immediate value.
2. Address sanitizer (§5.1–5.4) once the allocator is Pirbaba-owned.
3. Interpreter (§7) once the aliasing model is decided; start with
   provenance + initialization, add aliasing enforcement next.
4. Memory and leak sanitizers; thread sanitizer only with threads.
5. Differential corpus and overhead tracking (§9–§10) throughout, not
   as a final step — parity claims need the harness from day one.
