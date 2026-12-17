# 47 — Codegen: Bounds-Check Elimination Proofs

Status: **SPEC / DESIGN ONLY — UNIMPLEMENTED.**
No compiler pass, IR, runtime, benchmark, or test described here exists in
this repository yet. Nothing in this document is a claim of current Pirbaba
behaviour, performance, or safety. All code fragments are illustrative
pseudocode, not committed Pirbaba syntax.

Slice goal: eliminate a bounds check **only when the compiler holds a
machine-checkable proof** that the access is in bounds, so safe code can
approach C speed without giving up Rust-grade memory safety. Where no proof
exists, the check stays. Speed is the reward for proof, never a substitute
for it.

---

## 1. Principles (non-negotiable)

1. **Safety invariant.** Every indexing operation in safe code is either
   (a) guarded by a runtime bounds check that traps/panics before any
   out-of-bounds access, or (b) covered by a valid proof term (§4) that the
   index is in bounds on every execution reaching it. There is no third state.
2. **Proof, not heuristic.** "Probably in bounds", profile data, programmer
   intent, comments, and naming are never grounds for elimination. Profile-
   guided or speculative elimination with a guard is a different feature and
   is out of scope here (§2).
3. **Semantics preserved.** Elimination must not change observable behaviour
   of any program that does not panic, and must not remove, reorder, or
   duplicate a panic that the checked program would produce — except that a
   proven-in-bounds access provably never panics, so removing its check is
   unobservable. Panic messages/locations for retained checks are unchanged.
4. **Fail closed.** Any analysis uncertainty, unsupported shape, overflow
   risk, aliasing doubt, or internal inconsistency ⇒ retain the check.
   A retained check is a performance miss; a wrongly elided check is a
   memory-safety hole. The pass must be biased accordingly at every decision.
5. **No unsafe leakage.** Elimination is internal to codegen. It must not
   expose unchecked indexing to safe user code, weaken `unsafe` auditing, or
   let a proof about one buffer be applied to another.
6. **Re-validatable.** Every elimination decision must be reproducible from
   recorded facts (proof term + the facts it cites) so an independent
   verifier (§7) can re-check it without trusting the analysis that made it.

## 2. Scope and non-goals

In scope:

- Indexing of arrays, slices, vectors/`Vec`-like growable buffers, and
  string byte indexing where the language defines it (char-boundary validity
  is a *separate* obligation, §5.6).
- Single- and multi-dimensional indexing (each dimension is its own proof
  obligation).
- Read and write accesses; the proof obligation is identical, but writes
  additionally require the aliasing conditions of §5.4.
- Hoisting/combining checks (one dominating check covering many accesses)
  as well as outright elimination.

Out of scope (explicit non-goals for this slice):

- Speculative/PGO elimination, deoptimization, or guard-and-retry schemes.
- Eliminating null checks, overflow checks, division-by-zero checks, or
  discriminant/tag checks (same proof machinery may later serve them; this
  slice does not specify them).
- A general theorem prover / SMT solver in the default compile path (§6.4
  bounds what solving is allowed).
- Changing panic semantics, panic payloads, or unwinding behaviour.
- Any user-facing `#[unchecked]`-style attribute in safe code. If such an
  escape hatch is ever wanted, it belongs inside `unsafe` and needs its own
  spec.

## 3. Definitions

- **Access**: an indexing operation `base[index]` (read or write) at a
  program point, with element type, base identity, and index expression.
- **Length fact**: a statement about `len(base)` at a program point, e.g.
  `len(base) == 16`, `len(base) >= n + 1`, valid only while `base` cannot
  have been resized/reallocated (§5.4).
- **Range fact**: a statement that an integer SSA value lies in an interval
  `[lo, hi]` (inclusive), possibly symbolic (`[0, len(base) - 1]`), with no
  overflow in the arithmetic that produced the bounds (§5.5).
- **Proof obligation**: for access `base[i]`, the proposition
  `0 <= i < len(base)` at that program point (for unsigned `i`, `0 <= i`
  is discharged by type; for signed `i` it is a real obligation).
- **Proof term**: a small, serialisable record naming the proof rule used
  and the fact IDs it depends on (§4.3). The verifier checks the rule's
  premises against the cited facts; it does not rerun the analysis.
- **Dominating guard**: a retained runtime check (or user-written
  conditional) that dominates the access and whose success branch is the
  only path reaching it, e.g. `if i < len(a) { … a[i] … }`.

## 4. Proof rules (the only ways a check may disappear)

A check may be elided **iff** one of these rules applies and its premises
are recorded in the proof term. Adding a rule requires amending this spec
and adding verifier + test coverage (§9) in the same change.

### 4.1 Constant index, constant length
`i` is a compile-time constant, `len(base)` is a compile-time constant
(fixed-size array), and `0 <= i < len`. Also covers constant `i` with a
length fact `len(base) > i` proven elsewhere.

### 4.2 Dominating guard / dominating check
A guard `i < len(base)` (resp. `i <= len(base) - 1` with overflow care,
§5.5) dominates the access, neither `i` nor `len(base)` is redefined or
invalidated between guard and access, and the access is on the guard's
success edge. Includes compiler-inserted checks: the first access to
`a[i]` keeps its check; later accesses to the same `a[i]` (same SSA index,
same base, no invalidation) reuse it. This is the workhorse rule and the
only one required for a first implementation (§10).

### 4.3 Loop induction
The index is a loop induction variable with a proven range per iteration:
- `for i in 0 .. len(a) { a[i] }` — range `[0, len(a)-1]` inside the body,
  provided `len(a)` is loop-invariant (no resize of `a` in the loop, §5.4)
  and the loop step cannot overflow past the bound (§5.5).
- `for i in 0 .. n` where a dominating fact gives `n <= len(a)`.
- Enumerated iteration (`for (i, x) in a.enumerate()`) — index in range by
  construction of the iterator; the iterator's own internal check, if any,
  is the one retained check.
- Strided/reverse variants only with an explicit range derivation recorded;
  reverse iteration `len(a)-1, …, 0` must handle `len(a) == 0` (no
  underflow of the start value).

### 4.4 Range refinement from arithmetic
Index derived from a value with a known range by operations whose effect on
the range is exact and overflow-free, e.g.:
- `i = j % len(a)` with `len(a) > 0` proven (modulo by zero is its own
  check and is not elided by this rule);
- `i = j & mask` where `mask < len(a)` and `len(a)` is a power of two
  greater than `mask` (ring-buffer pattern);
- `i = min(j, len(a) - 1)` with `len(a) > 0` proven;
- `i = j + k` where ranges sum within bounds with no overflow (§5.5);
- clamp/saturating forms only where semantics match the claimed range.

### 4.5 Slice splitting / sub-slicing
Access through a sub-slice whose length is proven `<=` the parent's, with
the index proven against the sub-slice length; or `split_at`-style pairs
where each half's length fact is derived from the split point proof.
The sub-slice creation itself keeps whatever check its own semantics
require; this rule only removes redundant checks *inside* the halves.

### 4.6 Length facts from construction
`len(base)` known from construction and not invalidated since: fixed-size
array literal, `vec![x; n]`-style repeat (length `n`), buffer created with
proven capacity **and** length (capacity alone is never sufficient —
indexing is bounded by length, not capacity), or a dominating
`assert!(len(a) >= k)` / early-return guard, which is rule 4.2 applied to
the length rather than the index.

### 4.7 What is *not* a rule
- "The same expression was checked in a caller" — interprocedural facts
  require the callee to receive the fact as a checked precondition (§6.5);
  without that mechanism, each function proves its own accesses.
- Type-level length generics, refinement types, dependent types — welcome
  future sources of facts, but no such type system is specified here, so
  no rule may assume one.
- `unsafe` blocks: accesses there follow `unsafe` rules, not this spec;
  the pass must not use facts from inside `unsafe` to elide checks outside
  it, or vice versa.

### 4.8 Proof term format (design sketch)

```
ProofTerm {
  access_id,          // stable ID of the indexing operation
  rule,               // one of §4.1–§4.6
  index_ssa,          // SSA value used as index
  base_id,            // identity of the buffer (not just its name)
  facts: [FactId],    // guard / range / length facts relied on
  invalidation_span,  // program region over which facts must stay valid
}
```

Facts are themselves recorded with their origin (guard location, loop
header, construction site) so `--explain-bce` (§8) can show a human the
chain. Proof terms are compiler-internal; no stability guarantee across
versions, but they must be dumpable for debugging and auditing.

## 5. Soundness conditions

### 5.1 Dominance and control flow
The cited guard/fact must dominate the access in the CFG, and every path
to the access must pass through the fact-establishing edge. Facts from one
branch never leak into a merge point unless re-established there
(meet-over-paths: a fact holds at a join only if it holds on *all*
incoming edges, in the weakened form common to all of them).

### 5.2 SSA identity
Index and base are identified by SSA value / allocation identity, not by
source name. Reassignment, shadowing, or a fresh buffer with the same name
creates a new identity needing its own proof. Value-numbering may equate
two SSA values only when it proves them equal on all paths (e.g. copy
propagation), and that equality becomes a cited fact.

### 5.3 No invalidation between fact and access
A fact is void from any point where its subject may change:
- index value: impossible for true SSA values (immutable by construction);
  for memory-loaded indices, any possibly-aliasing store voids the fact.
- `len(base)`: any call or operation that may resize, reallocate, truncate,
  clear, swap, or drop `base`, or take it by mutable reference / raw
  pointer, unless the analysis proves it cannot (§5.4). When in doubt,
  the call invalidates. This is deliberately conservative: a missed
  optimisation around calls is acceptable; a stale length fact is not.

### 5.4 Aliasing and mutation
- While a length fact is live, no mutable alias of `base` may be usable to
  resize it. The borrow/ownership rules (whatever Pirbaba's final form is)
  are the first line of defence; BCE may rely on them only to the extent
  they are actually specified and enforced — until then, assume any
  mutable borrow or raw-pointer escape invalidates length facts.
- Interior mutability (cells, atomics, `UnsafeCell`-equivalents) voids
  facts about anything reachable through it.
- Concurrent mutation: a length fact about shared mutable state is invalid
  unless synchronisation proves stability; in practice, shared-mutable
  bases keep their checks.
- Writes through the access itself (`a[i] = v`) do not change `len(a)`,
  but a write through a *different* alias might; the analysis must not
  assume otherwise without an alias proof.

### 5.5 Integer overflow and signedness
- All range arithmetic is done in a mathematical-integer domain with
  explicit overflow side-conditions. `i + 1 < len` style reasoning must
  prove `i + 1` does not wrap (or use the equivalent `i < len - 1` form
  with `len > 0` proven). A proof that silently assumes no wrap is invalid.
- Signed indices carry the `0 <= i` obligation; conversion between signed
  and unsigned types is a range-relevant operation, never a no-op.
- `len(base) - 1` when `len(base) == 0` is underflow, not `-1` or
  `usize::MAX`; rules using it require a `len(base) > 0` fact.
- Target pointer width matters: proofs must hold at the target's `usize`
  width, not the host's. Cross-compilation tests (§9) must cover 32-bit.

### 5.6 Adjacent obligations not discharged by BCE
Proving `i < len(s)` for a string does not prove `i` is a char boundary.
Proving an index into a 2-D structure's outer dimension says nothing about
the inner. Each obligation needs its own proof or its own retained check;
the pass must never let one proof silently cover another obligation.

### 5.7 FFI and foreign buffers
Buffers arriving from FFI have unknown length unless the FFI contract
supplies a length that the wrapper validates once at the boundary. After
such validation, the validated length is a fact like any other; before it,
checks stay. Raw pointer + length pairs from outside are trusted only
inside `unsafe`, never by this pass.

## 6. Design

### 6.1 Pipeline placement
BCE runs on the mid-level IR (MIR-equivalent: explicit CFG, SSA values,
explicit indexing operations), after type checking and borrow/ownership
checking (so it can consume their facts), and before codegen. It must run
**after** any optimisation that can move, duplicate, or speculate accesses
(inlining, loop unrolling, LICM, vectorisation), or those optimisations
must preserve and re-validate proof terms. Simplest sound order for v1:
optimise → BCE → verify proofs → codegen, with codegen forbidden from
moving an unchecked access above its cited guard.

### 6.2 Analyses feeding BCE
- **Range analysis**: interval lattice over SSA integers, symbolic bounds
  allowed (`[0, len(a)-1]`), widening at loop heads to guarantee
  termination, meet at joins per §5.1.
- **Length-fact analysis**: per-base length facts with invalidation per
  §5.3/§5.4; effectively a must-analysis (fact holds only if it holds on
  all paths and no invalidation intervenes).
- **Guard/dominance facts**: from branch conditions, early returns, and
  previously retained checks (rule 4.2).
These are inputs; the *decision* to elide is made only by matching a §4
rule and emitting a proof term. Analyses may be imprecise; rules may not
be unsound.

### 6.3 Check hoisting and combining (when elimination fails)
Where full proof fails, the pass may still:
- hoist a loop-invariant check out of a loop (one check before the loop
  instead of per-iteration), if the panic-before-first-iteration vs
  panic-at-iteration-k distinction is unobservable or the loop is known
  to execute at least once / has no side effects before the access;
  otherwise keep it in place — hoisting must not make a program panic
  that would not have, nor skip side effects that precede the panic.
- combine adjacent checks (`a[i]`, `a[i+1]` → one check `i+1 < len(a)`
  with overflow care) under the same observability constraint.
- lay out retained checks so the success path is fall-through and the
  panic path is cold/out-of-line, keeping the hot path branch-predictable.
Hoisting/combining are performance features with their own correctness
conditions; they are not proof rules and must be separately testable and
separately disable-able.

### 6.4 Solver budget
v1 uses only the interval/guard reasoning above — decidable, fast,
predictable compile times. A general SMT-backed prover is explicitly
deferred: if ever added, it must be opt-in per function/module, time-boxed,
and its results still expressed as §4 proof terms the verifier can check
without the solver. Compile-time regressions from BCE must be measurable
(§9, §11) and bounded by a pass budget that, when exceeded, retains checks
rather than failing compilation.

### 6.5 Interprocedural facts (deferred design)
Not in v1. Future shape: a function may declare/derive a precondition
(e.g. `i < len(a)`) that callers must discharge (by proof or by a retained
check at the call site), after which the callee may use it as a fact.
Inlining naturally provides this within one body and is the v1 substitute.
No cross-function fact may be assumed from whole-program visibility alone
(separate compilation, dynamic linking, and `unsafe` callers all break it).

### 6.6 Codegen contract
Codegen receives each access marked `Checked` or `Unchecked(proof_id)`.
For `Unchecked`, it emits the bare load/store. It must not speculate an
unchecked access onto a path where its proof facts do not hold (e.g.
hoisting above the guard, or into a branch where the guard failed), and
vectorised forms must keep every lane within the proven range (tail
handling keeps its own checks unless separately proven).

## 7. Independent verifier

A separate, deliberately simple verifier re-checks every proof term against
the IR and cited facts before codegen. It shares no code with the analyses
beyond IR/fact definitions. If verification fails for any access, that
access reverts to `Checked` and the failure is reported as a compiler bug
(internal error in debug builds of the compiler; silent revert + diagnostic
in release builds is **not** acceptable during development — decide and
document before shipping). The verifier is the seatbelt: analysis bugs
should cost performance, not safety.

## 8. Diagnostics and auditability

- `--explain-bce` (name illustrative): per access, report `elided (rule,
  facts)` or `retained (reason: no proof / invalidated by call at … /
  range too wide …)`. Reasons must be specific enough to act on.
- A machine-readable dump (JSON or equivalent) of proof terms for audits
  and for the differential tests of §9.
- No source-level annotation is required from users for v1; if hints are
  ever added, they must be *checked* assertions (compiler verifies or
  errors), never trusted directives in safe code.

## 9. Test plan

All tests are future work; none exist yet. Required before the pass may be
enabled by default:

1. **Rule unit tests**: for each §4 rule, positive cases (check elided,
   proof term emitted, verifier accepts) and negative cases (near-miss
   variants where the check must be retained: guard on wrong branch,
   resize between guard and access, off-by-one bound, signed index without
   lower-bound proof, `len == 0` underflow shape, capacity-vs-length
   confusion).
2. **Invalidation tests**: mutation through alias, mutable borrow, call
   that may resize, interior mutability, FFI escape — each must void the
   fact and retain the check.
3. **Overflow edge tests**: indices near `usize::MAX` / `i64::MAX`,
   `i + 1` wrap shapes, 32-bit target widths, empty buffers, single-element
   buffers.
4. **Differential/property tests**: random programs (or random index/length
   scenarios) executed with BCE on vs. forced-checked; observable results
   and panic behaviour must be identical. Any divergence is a P0 bug.
5. **Fuzzing**: structure-aware fuzzing of the analysis+verifier with the
   invariant "verifier-accepted proof ⇒ access truly in bounds" checked
   against a reference interpreter; mutated/invalid proof terms must be
   rejected by the verifier.
6. **Panic-preservation tests**: programs that panic on the k-th access
   still panic at the same point with the same message when earlier checks
   are elided/hoisted/combined (§6.3 observability).
7. **Codegen tests**: unchecked access never speculated above its guard;
   vectorised loops keep tails checked or proven; cold panic layout does
   not change semantics.
8. **Compile-time tests**: BCE pass time on a large corpus stays within
   the §6.4 budget; pathological CFGs degrade to retained checks, not
   timeouts or crashes.

## 10. Rollout phases

- **Phase 0 (this document)**: spec only. No code.
- **Phase 1**: rule 4.2 (dominating guard/check reuse) + 4.1 (constants) +
  verifier + `--explain-bce`, behind a flag, off by default.
- **Phase 2**: loop induction (4.3) and length-from-construction (4.6);
  hoisting/combining (§6.3) behind separate flags.
- **Phase 3**: range refinement (4.4), slice splitting (4.5); enable by
  default only after §11 gates pass.
- **Later, separately specced**: interprocedural preconditions (§6.5),
  opt-in solver (§6.4), type-level length facts.

Each phase lands with its §9 tests; a phase that cannot meet its tests
does not ship partially enabled.

## 11. Acceptance criteria

The pass may be enabled by default only when **all** hold, measured on the
real implementation (none are met today — there is no implementation):

- **Correctness**: §9 suites green in CI; differential + fuzz runs with
  zero divergences over a recorded, substantial corpus (corpus size and
  runtime recorded in the enabling change, not asserted here).
- **Verifier coverage**: 100% of elided checks carry proof terms accepted
  by the independent verifier; disabling the verifier in a test build is
  detected by tests.
- **No silent unsoundness**: every elision traces to a §4 rule; audit dump
  (§8) reviewed for the benchmark corpus.
- **Performance**: on the §12 benchmark suite, BCE-on vs BCE-off shows a
  measured improvement on index-heavy kernels and no regression beyond
  noise elsewhere; retained-check count and elided-check count reported
  per benchmark.
- **Compile time**: BCE adds no more than an agreed, recorded percentage
  to clean-build time on the corpus (percentage set when the corpus
  exists; inventing one now would be fiction).
- **Kill switch**: a flag disables BCE entirely (all checks retained) and
  is tested; this is the escape hatch if a soundness bug is ever found.

## 12. C / Rust / Go comparison criteria

Purpose: judge "Rust safety at C speed" honestly, against the languages
that define the bar. This section defines *how* comparison will be done;
it reports no results, because there is nothing to measure yet.

### 12.1 What each language represents
- **C** (`-O2`/`-O3`, raw arrays/pointers): the speed ceiling and the
  safety floor — no bounds checks at all; any Pirbaba overhead vs C on
  index-heavy code is the cost BCE exists to remove.
- **Rust** (`-O`, safe indexing; plus a `get_unchecked`-in-`unsafe`
  variant as reference): the safety bar and the realistic target — Pirbaba
  should match safe Rust where Rust's LLVM-based BCE succeeds, and beat
  it only where Pirbaba proves more, never by checking less without proof.
- **Go** (`gc`, default bounds checks; `-gcflags=-B` unchecked variant as
  reference only): proof that a checked language can be fast in practice,
  and a model for check-hoisting/combining quality in loops.

### 12.2 Fair-comparison rules
- Same algorithm, same data sizes, same memory layout, idiomatic code in
  each language (no hand-crippled baselines, no `unsafe`/unchecked tricks
  in the "safe" entries).
- Record compiler versions, flags, CPU, OS, and data sizes with every
  result; results without this metadata are not publishable claims.
- Benchmarks must include cases where checks *cannot* be elided (random
  indices into runtime-sized buffers) — Pirbaba must be honest there too:
  retained checks should cost no more than Rust's/Go's retained checks.
- Report distributions (median + spread over repeated runs), not single
  best runs; report code size and compile time alongside runtime.

### 12.3 Benchmark suite (to build)
Index-heavy kernels: sequential scan/reduction, stencil (neighbour
accesses `a[i-1], a[i], a[i+1]`), matrix multiply (2-D indexing),
binary search (data-dependent indices — mostly unprovable, tests retained-
check cost), ring buffer (mask rule 4.4), histogram/scatter (random
indices), string/byte scanning, and a loop with a resize call inside
(tests invalidation honesty — checks must remain and performance must be
reported as-is).

### 12.4 Success criteria (targets to ratify when measurable)
- On provable-index kernels (scan, stencil, matmul, ring buffer):
  Pirbaba-safe within a small, pre-agreed margin of C and of
  Rust-`get_unchecked` reference, and no slower than safe Rust beyond
  noise. The margin is set before measuring, not after.
- On unprovable-index kernels (binary search, scatter): Pirbaba-safe no
  slower than safe Rust / Go beyond noise; the gap to C is reported
  plainly as the price of safety, not hidden.
- Elision rate reported per kernel (elided / total accesses) so speed
  claims are tied to proof coverage, and any kernel where Pirbaba elides
  *more* than Rust gets a manual soundness review of its proof terms.
- Safety is not a benchmark variable: a faster result obtained by an
  unsound elision is a bug, and the comparison is void until fixed.

## 13. Risks and open questions

- **Miscompilation = memory safety.** This is the highest-severity bug
  class in the compiler. Mitigations: fail-closed rules, independent
  verifier (§7), differential/fuzz gates (§9), kill switch (§11).
- **Dependence on unspecified language semantics.** Aliasing/borrow rules,
  panic semantics, integer-overflow semantics (wrap vs trap vs UB — must
  never be UB in safe code), and iterator contracts all feed §5. BCE
  cannot be finalised before those are; this spec assumes the conservative
  reading wherever they are open.
- **Optimiser interaction.** Inlining/unrolling/vectorisation moving
  accesses across guards (§6.1, §6.6) is the most likely source of subtle
  unsoundness; the pipeline order must be enforced mechanically, not by
  convention.
- **Compile-time cost** of range analysis on huge functions; budget and
  degradation path (§6.4) need real numbers.
- **Proof-term stability** for auditing across versions; internal-only for
  now (§4.8).
- Open: exact panic behaviour on retained-check failure (message, location
  granularity); whether `assert!`-style user guards are recognised as
  facts (rule 4.6 assumes yes); signed-index ergonomics; multidimensional
  layout (row-major stride proofs interact with overflow, §5.5).

## 14. Honest status

Unimplemented. This file is a design specification for a future pass:
no analysis, verifier, IR, flag, test, or benchmark described above exists
in the repository at the time of writing, and no performance or safety
claim about Pirbaba should be derived from it. The next step, when this
slice is scheduled, is Phase 1 (§10) with its tests — not a claim that
bounds checks are already eliminated anywhere.
