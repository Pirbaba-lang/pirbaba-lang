# 76 — Benchmarking Safety Overhead: Bounds and Overflow Checks vs Unchecked C (v2)

Status: specification and test plan only. No implementation is claimed here,
and **no measured result is reported in this document**. Every ratio, budget,
and threshold below is an acceptance gate to be measured later, not an
observed number. A result may be added only with the raw run record described
in §10 attached or linked.

Charter anchors: fast as C (measured against `gcc -O2`, geomean reported, no
claim without numbers), memory-safe as Rust (bounds-checked, `unsafe`
explicit), compile fast as Go (compile time measured every step), and
trilingual 1:1:1 for every keyword, type, builtin, and diagnostic.

## 1. Question this slice answers

What does Pirbaba's default safety cost at run time, where exactly is that
cost paid, and which checks must the compiler prove redundant and eliminate
so that safe Pirbaba code is competitive with unchecked C — without ever
removing a check whose safety has not been proven?

The slice covers exactly two check families:

1. **Bounds checks** — index/slice access against a length, including
   sub-slicing, string/byte indexing, and multi-dimensional or strided
   access once those exist.
2. **Overflow checks** — signed (and, where the language defines it,
   unsigned) integer arithmetic: add, subtract, multiply, negate, division
   and remainder edge cases (`INT_MIN / -1`, division by zero is a separate
   trap class and must be reported separately, not folded into overflow),
   shifts by an out-of-range amount, and narrowing conversions if they are
   checked.

Out of scope for this slice (measured elsewhere, not silently included):
allocation/GC cost, ownership/borrow checking (compile-time only by design;
if any borrow-related run-time check ever appears it is a defect to report,
not overhead to accept), null checks (the language has no null), I/O, and
general code-generation quality unrelated to checks. If a workload cannot
separate check cost from these, it does not belong in the headline set.

## 2. Semantics must be fixed before any number is meaningful

Benchmarking against unchecked C is only valid once the compared programs
mean the same thing. The following must be decided and recorded before the
first official run; this document recommends, but does not by itself enact,
these semantics:

- **Safe mode (default):** an out-of-bounds access or an arithmetic
  overflow traps deterministically (panic/abort with a diagnostic). It
  never reads or writes out of bounds, never wraps silently, and never
  becomes undefined behaviour.
- **Explicit alternatives only:** wrapping arithmetic, saturating
  arithmetic, and unchecked indexing exist, if at all, as visibly named
  operations or inside an explicit `unsafe` block — never as a global
  "release mode turns safety off" switch. A bench-only flag that disables
  checks for ablation (§5) must be impossible to enable in a shipped
  binary: not a documented user flag, rejected or absent in release builds,
  and its use must be stamped into any artifact it produces.
- **Trap diagnostics are trilingual 1:1:1:** the bounds-trap and
  overflow-trap messages, including any flag or builtin names introduced
  for wrapping/saturating/unchecked operations, exist in English, Bangla
  script, and Banglish with identical information content. A trap message
  that exists in only one language fails acceptance regardless of speed.
- **C baseline honesty:** in C, signed overflow is undefined behaviour and
  an out-of-bounds access is undefined behaviour, so "unchecked C" is not
  semantically equivalent to safe Pirbaba on trapping inputs. Therefore:
  - Performance workloads use inputs on which no check would trap in any
    language, so all programs compute the same result; the measured delta
    is then purely the cost of *proving or testing* safety, which is the
    quantity of interest.
  - Where the C baseline relies on signed-overflow-is-UB for optimisation
    (e.g. assuming `x + 1 > x`), that must be noted per workload, and an
    additional C variant written with unsigned arithmetic or explicit
    `__builtin_*_overflow` checks must be reported so the comparison does
    not credit C for an assumption Pirbaba is forbidden to make.
  - Trapping behaviour is verified by correctness tests (§8), never by
    timing a trap against C undefined behaviour.

## 3. Check taxonomy: what gets counted

Every check the compiler emits or eliminates is classified, because the
headline ratio alone cannot say what to fix next.

| Class | Meaning | Expected fate |
|---|---|---|
| B1 | Bounds check provable from a constant index and known length | Eliminated at compile time; emitting it is a defect |
| B2 | Bounds check provable from loop induction / range analysis | Eliminated; a primary elimination target (§7) |
| B3 | Bounds check hoistable out of a loop (length invariant, index range bounded once) | Hoisted to one pre-loop check (which may still trap, before any iteration) |
| B4 | Bounds check on genuinely data-dependent index (hash probe, graph edge, parsed offset) | Retained; cost must be one compare-and-branch, fused where possible |
| B5 | Redundant re-check of an already-checked index/length pair with no intervening mutation or resize | Eliminated (common-subexpression of proofs) |
| O1 | Overflow check provable from operand ranges (constants, widened types, masked values) | Eliminated |
| O2 | Overflow check replaceable by a wider accumulator with one final range check | Transformed; one check per loop, not per iteration |
| O3 | Overflow check on genuinely unbounded operands | Retained; must lower to the cheapest correct sequence (e.g. flag-based branch after the operation where the target supports it, not a widening multiply plus compares when a flag suffices) |
| O4 | Checked operation in a context where the programmer explicitly chose wrapping/saturating | No check; counted separately so explicit opt-outs never inflate the elimination rate |

Counting rules:

- Counts come from compiler instrumentation or from disassembly audit of the
  benchmark binaries, not from source inspection. A check the source
  "obviously" does not need but the binary still executes is counted as
  emitted.
- The denominator for any elimination rate is all B1–B5 / O1–O3 sites in
  the benchmark corpus; O4 and explicit `unsafe` unchecked accesses are
  excluded from both numerator and denominator and reported as their own
  line, so opting out can never masquerade as compiler skill.
- Dynamic counts (checks actually executed) are reported alongside static
  site counts; a retained check in a hot loop matters more than ten in cold
  code, and the report must make that visible.

## 4. Workload set

Each workload exists in semantically identical form in Pirbaba, C, Rust, and
Go (§6), operates on inputs generated at run time from a seed (so nothing is
constant-folded away), and produces a checksum that is printed and verified
identical across all variants before any timing is accepted. Workloads are
chosen so that bounds cost and overflow cost can be attributed separately,
plus combined kernels that resemble real code.

Bounds-dominated:

1. Sequential array sum / map over a slice (B2/B3 target; the canonical
   "must be free" case).
2. Stencil / neighbour access `a[i-1] + a[i] + a[i+1]` (range proof with
   offsets; partial-range hoisting).
3. Binary search (data-dependent index, B4; branch behaviour matters).
4. Hash-table probe over an open-addressing table (B4, dependent loads).
5. Graph BFS/CSR traversal (B4, indices from another array — the case
   where elimination is generally impossible and honesty matters).
6. String/byte scan and substring search (bounds on bytes, early exit).
7. Ring buffer with masked index (masking should make the check provable,
   B2 via value range, not via length comparison).
8. Matrix multiply, naive triple loop (hoisting and inner-loop elimination;
   also a combined kernel with accumulation overflow, see below).
9. Parser-style cursor advance over a byte buffer with frequent
   end-of-input tests (checks that double as control flow; must not be
   duplicated by the compiler).

Overflow-dominated:

10. Dot product / polynomial evaluation with checked accumulation (O2
    widening target; report both per-iteration-checked and widened forms).
11. Checksum / hash mixing with explicitly wrapping arithmetic (O4 control:
    proves the wrapping path itself is free, isolating check cost from
    arithmetic cost).
12. Checked add/multiply chain on unbounded inputs from the input file
    (O3 retained-check cost, no elimination possible).
13. Money/ledger-style decimal accumulation with checked add and multiply
    by small constants (O1/O3 mix resembling application code).
14. Length/offset arithmetic: computing allocation sizes and slice offsets
    with checked multiply-add (the security-critical pattern; correctness
    weighted above speed here).

Combined / realistic:

15. Sorting network or quicksort partition over a slice (bounds plus index
    arithmetic).
16. Image-style per-pixel filter over a flat buffer with row stride
    (stride multiply overflow plus bounds).
17. A small interpreter loop dispatching over a bytecode array with a value
    stack (bounds on both arrays, arithmetic on values) — the closest
    proxy for a real program in this set.

Sizing rules: at least one input size per workload that fits in L1/L2 cache
(check cost visible, memory not the bottleneck) and one that exceeds last-
level cache (checks must not be blamed for memory latency, nor hidden by
it). Exact sizes are recorded in the run record; they are parameters of the
run, not results, and must be identical across languages.

Anti-cheating rules for every workload: inputs are opaque to the compiler
(read from file/argv/environment at run time), results are consumed by an
observable sink, dead-code elimination of the kernel is verified absent by
checksum change when the seed changes, and no workload may use `unsafe`,
unchecked indexing, or wrapping arithmetic except the explicitly labelled
O4 control and the ablation variants of §5.

## 5. Ablation matrix: attributing the cost

A single Pirbaba-vs-C ratio cannot distinguish "checks are expensive" from
"code generation is weak". Every official run therefore includes, per
workload, these Pirbaba variants (bench-only switches, per §2):

| Variant | Bounds checks | Overflow checks | Purpose |
|---|---|---|---|
| P-safe | on | on | The product being judged; the only variant users get by default |
| P-noBounds | off | on | Isolates bounds cost |
| P-noOverflow | on | off | Isolates overflow cost |
| P-unchecked | off | off | Pirbaba code-generation floor; gap to C here is *not* safety overhead and must be reported as a codegen gap, not excused as safety |

Attribution arithmetic (reported per workload, from measured medians):
bounds cost = P-safe − P-noBounds; overflow cost = P-safe − P-noOverflow;
interaction = P-safe − P-unchecked − bounds − overflow (non-zero interaction
is expected when checks share branches or block vectorisation, and must be
shown rather than assumed away). If P-unchecked is already slower than
unchecked C beyond the gate in §9, the finding is "codegen gap", and no
safety-overhead conclusion may be drawn for that workload until it is fixed.

A specific failure mode this matrix exists to catch: a retained check that
blocks auto-vectorisation or loop unrolling, making overhead multiplicative
rather than additive. Where the C or unchecked variant vectorises and
P-safe does not, that fact is reported explicitly per workload; "the check
is one compare" is not an acceptable explanation for a vectorisation loss.

## 6. Baselines: C, Rust, Go

- **C (speed reference):** `gcc -O2` as the charter specifies, unchecked
  idiomatic C, plus the semantically-honest variants required by §2
  (unsigned or `__builtin_*_overflow` where signed-UB assumptions matter).
  Compiler name, version, and full flag set are recorded; `-O3`/`-march`
  variants may be reported additionally but never replace the `-O2`
  headline. Sanitizer builds (`-fsanitize=bounds,undefined`) may be shown
  as a curiosity line only — they are not the safety-cost reference, since
  their instrumentation is not what Pirbaba ships.
- **Rust (safety reference):** safe Rust, `opt-level=3` (release), in two
  forms: default release (bounds checks on, overflow checks off — wrapping
  on overflow) and `overflow-checks=on` (the true semantic peer of P-safe).
  Reporting only the default would understate Rust's safety cost and
  flatter Pirbaba; reporting only overflow-checks-on would hide what Rust
  users actually ship. Both are required, labelled. An `unsafe`
  `get_unchecked` variant may be included as Rust's unchecked floor,
  mirroring P-unchecked.
- **Go (compile-time reference, and a second safety data point):** idiomatic
  Go with its bounds-check elimination as shipped; Go integer overflow
  wraps by definition, so Go is a bounds-cost peer but not an overflow-cost
  peer, and the report must say so rather than implying equivalence. Go's
  primary role in this slice is the compile-time comparison in §9: the same
  workloads, clean-build wall time, Pirbaba vs Go vs `gcc -O2` vs Rust.
- All baselines implement the same algorithm with the same data layout.
  A baseline may use its language's idiomatic safe constructs (iterators in
  Rust, range loops in Go) — that is precisely the elimination technology
  being compared — but may not use a different algorithm, a precomputed
  answer, or manual unrolling that the Pirbaba version is denied. Any
  idiom asymmetry is noted in the run record.

## 7. Elimination targets (compiler obligations)

In priority order. Each target names the proof the compiler must construct;
"the check is cheap" is never a substitute for a missing proof in the
must-eliminate tier.

Must eliminate (retained check in these cases is a defect, filed as such):

1. Constant index into known-length array/slice (B1); constant-folded
   arithmetic that cannot overflow (O1).
2. Loop over a slice by induction variable bounded by that slice's length,
   including iterator-style traversal once it exists (B2) — the sequential
   sum workload must contain zero in-loop bounds checks.
3. Masked index into a power-of-two-length buffer where the mask and length
   relationship is provable (B2).
4. Re-check of an index already checked against the same length with no
   intervening mutation, resize, or call that could alias (B5); likewise a
   length re-load that borrow rules prove invariant.
5. Overflow check where operand ranges are known from types, constants, or
   prior checks (e.g. values already proven within a narrower range, O1).
6. Checks in code the compiler itself generated for safe abstractions
   (iterator adapters, slice splitting) where the abstraction's contract
   already guarantees the invariant — safety must compose without paying
   twice.

Should eliminate or hoist (retained check needs a written justification in
the run report):

7. Stencil/offset accesses: one hoisted range check for the whole loop
   (B3) instead of per-access checks.
8. Inner-loop accesses in nested loops where the inner bound is
   loop-invariant: hoist length loads and checks to the outer loop.
9. Accumulation overflow via widened accumulator with a single final (or
   periodically batched) range check, where the widening is proven
   sufficient for the iteration count (O2); the proof obligation includes
   the maximum iteration count, not just the element type.
10. Sub-slice creation followed by indexing: the sub-slice check subsumes
    later checks against the sub-slice length where provable.
11. Length/offset arithmetic where a prior checked computation already
    bounds the result (no double-checking of derived sizes).

Must retain (removing these without a proof is a soundness bug, and the
benchmark must never reward it):

12. Data-dependent indices: hash probes, graph edges, parsed offsets,
    indices read from input (B4) — unless a dominating check on the same
    value against the same length is proven.
13. Arithmetic on unbounded operands (O3), allocation-size computation, and
    any check whose removal would depend on aliasing assumptions the
    borrow checker has not actually established.
14. Any check across a mutation point: if the buffer can be resized or the
    length can change between check and use (including via a callback or
    another thread where the type system permits it), the earlier proof is
    void. A test in §8 must attempt exactly this invalidation.

Lowering quality for retained checks: one compare against a register-held
length and a predictable not-taken branch for bounds; flag-based trap for
overflow where the target ISA provides it; trap path out of line (cold
section) so the hot path carries no diagnostic code; no function call on
the non-trapping path; no length reload from memory inside a loop whose
length is invariant. Deviations are reported as lowering defects with
disassembly evidence, not absorbed into "safety overhead".

## 8. Correctness tests (gate before any timing is believed)

No performance number from a build that fails any of these is reportable.

Trap behaviour:

- Index exactly `len`, index `len - 1` (must succeed), index into empty
  slice, negative index if the type permits one, sub-slice with
  `start > end`, sub-slice end past length.
- Overflow at each boundary: `MAX + 1`, `MIN - 1`, `MIN * -1`, negation of
  `MIN`, `MIN / -1`, shift by bit-width and by negative amount, narrowing
  conversion just past the target range (if checked).
- Each trap produces the specified diagnostic in all three languages
  (English, Bangla script, Banglish), exits with the specified status, and
  — critically — performs no partial write: a trapping store must leave
  memory untouched, verified by a sentinel value.
- Wrapping and saturating operations (if present) produce their defined
  results at the same boundaries and never trap; unchecked access inside
  `unsafe` is the programmer's responsibility and is tested only for
  compilation, not for defined behaviour.

Proof-soundness (elimination must not overreach):

- Differential fuzzing: random programs/inputs over the workload kernels,
  P-safe vs P-unchecked vs a reference model, requiring identical results
  on non-trapping inputs and identical trap/no-trap decisions against the
  reference model on all inputs. A case where P-safe fails to trap but the
  model traps is a soundness bug and blocks release, however fast it is.
- Mutation-invalidation tests: check an index, then resize/mutate through
  every aliasing path the language permits, then use the index; the
  compiler must re-check or the borrow rules must make the program
  ill-formed. Either outcome is acceptable; silently using the stale proof
  is not.
- Range-analysis edge cases: loop bounds at `len == 0`, `len == 1`,
  maximum representable length, induction variable near overflow, stencil
  at both array ends, widened-accumulator proof at the maximum iteration
  count it claims to cover and one past it.
- Regression corpus: every elimination bug ever found becomes a permanent
  test with the original program preserved; the corpus runs in CI on every
  change to range analysis, check elimination, or lowering.

## 9. Acceptance criteria

All criteria are gates on future measurements. None is claimed met by this
document. "Ratio" means Pirbaba median time divided by baseline median time
on identical inputs on the same machine in the same run (§10); geomean is
over the headline workload set, and per-workload ratios are always reported
alongside it — a good geomean hiding a catastrophic workload is a failure
of reporting, and any single headline workload beyond the per-workload cap
fails the gate even if the geomean passes.

Correctness (absolute, no trade-off against speed):

- C1. All §8 tests pass; zero known soundness bugs in check elimination;
  trap diagnostics present and equivalent in English, Bangla script, and
  Banglish.
- C2. Checksums identical across Pirbaba, C, Rust, and Go variants on every
  timed workload and seed.

Performance vs C (the charter's "fast as C"):

- P1. Geomean ratio of P-safe to unchecked `gcc -O2` C across headline
  workloads ≤ 1.05 at cache-resident sizes, with the semantically-honest C
  variant (§2) reported beside it; if the two C variants differ materially,
  both ratios are headline, neither is buried.
- P2. No single headline workload ratio above 1.15, and any workload above
  1.05 carries a named cause from the §5 ablation (bounds, overflow,
  interaction/vectorisation, or codegen) and a filed elimination or
  lowering task from §7.
- P3. P-unchecked vs unchecked C geomean ≤ 1.02 — the codegen floor must be
  near C before safety overhead is even discussed; otherwise the report's
  conclusion is a codegen gap, per §5.
- P4. Bounds-dominated workloads 1, 7, and 9 (must-eliminate cases) each
  within noise of P-noBounds (§10 defines noise): safety that is provably
  free must measure as free.

Performance vs Rust (the charter's "safe as Rust", priced honestly):

- R1. P-safe geomean within 1.05 of Rust with `overflow-checks=on` (the
  semantic peer), and the ratio against default-release Rust reported
  explicitly so the cost of Pirbaba's stronger default is visible rather
  than hidden.
- R2. Where Rust eliminates a check that Pirbaba retains on the same
  workload, the missing proof is named (which §7 target, or a new one) —
  "Rust is faster here" without a named proof gap is not an acceptable
  report conclusion.

Compile time vs Go (the charter's third leg, measured in this slice
because check elimination is compile-time work):

- G1. Clean-build wall time for the workload corpus: Pirbaba geomean ratio
  to Go ≤ 1.00 as the target, reported per workload with `gcc -O2` and
  Rust times beside it. If elimination analysis is what makes Pirbaba
  slower to compile, that trade-off is quantified (analysis time share)
  rather than asserted.
- G2. Incremental/single-file rebuild time reported separately from clean
  build; neither may be substituted for the other.
- G3. Compiler peak memory during the corpus build recorded; a compile-time
  win bought with unbounded memory is reported as such.

Elimination coverage:

- E1. Zero emitted checks in must-eliminate classes B1/B2/B5/O1 across the
  corpus (static count, §3); each violation is a filed defect.
- E2. Should-eliminate classes B3/O2: every retained instance justified in
  writing in the run report or converted into a filed task; the count of
  unjustified retained checks is itself a reported number, target zero.
- E3. Retained B4/O3 checks meet the §7 lowering standard on disassembly
  audit of the hot loops.

Reporting integrity:

- M1. No number without its run record (§10); no geomean without the
  per-workload table; no "fast as C" claim in any release note that does
  not cite a run meeting P1–P4 on the exact released build.
- M2. A failed gate is reported as failed with the same prominence as a
  passed one, per the workspace rule: claim only what is proven, say
  "unverified" until measured.

## 10. Measurement protocol

- **Machine record:** CPU model, core count, cache sizes, RAM, OS/kernel,
  CPU frequency governor and turbo state, whether cores were pinned and
  isolated, and background load. Pirbaba's reference development machine
  class (integrated-GPU desktop, modest RAM) must be represented in at
  least one official run; results from a large server alone do not
  establish the charter claim for the user's hardware.
- **Toolchain record:** exact Pirbaba commit, `gcc` version and flags,
  Rust version and profile/`RUSTFLAGS`, Go version and environment, and
  the ablation switches used. Bench-only switches present in a binary are
  listed in its record (§2).
- **Execution:** fixed seed set, warm-up runs discarded, variants
  interleaved in randomised order within each repetition block (never all
  runs of one variant then all of another, which confounds thermal and
  frequency drift), process-per-repetition or equivalent isolation, and
  enough repetitions that the reported confidence interval on each median
  ratio is narrower than the gate margin being judged — if it is not, the
  verdict is "unverified", not a pass. CPU pinning and frequency state are
  held constant across variants or the run is discarded.
- **Metrics per workload/variant:** wall time and, where the platform
  permits, cycles, instructions retired, branch mispredictions, and cache
  misses (hardware counters), plus binary/code size for the kernel and
  peak RSS. Instruction count is the primary evidence for check cost at
  cache-resident sizes; wall time alone cannot attribute cost.
- **Statistics:** median and interquartile range per variant, ratio of
  medians with a bootstrap or equivalent confidence interval, geomean of
  per-workload ratios for headline gates. Means may be shown additionally
  but never replace medians. Outlier handling is declared before the run,
  not chosen after seeing the data.
- **Noise definition for P4:** two variants are "within noise" when their
  median-ratio confidence interval includes 1.00 and its width is below
  the pre-declared margin recorded in the run plan.
- **Reproducibility:** the full corpus sources in all four languages, input
  generator, seeds, harness, and raw per-repetition data are committed or
  archived with the report, so any number can be re-derived. Rendered
  frames/images are not involved; nothing in this slice is pushed as
  binary evidence in place of data.

Report template (fields left blank until a real run fills them):

```text
Run id / date / machine / toolchains / Pirbaba commit:
Workload | size | P-safe | P-noBounds | P-noOverflow | P-unchecked |
         C -O2 | C honest | Rust rel | Rust ovf-on | Go |
         ratio vs C | ratio vs Rust-ovf | checks static B/O |
         checks dynamic | vectorised? | cause if > gate
Geomeans: vs C ___  vs Rust-ovf ___  P-unchecked vs C ___
Compile time (clean / incremental / peak RSS): Pirbaba ___ Go ___ gcc ___ Rust ___
Gates: C1 C2 P1 P2 P3 P4 R1 R2 G1 G2 G3 E1 E2 E3 — pass/fail/unverified each
Defects filed from this run:
```

## 11. Risks and open decisions

- **Overflow semantics vs ergonomics:** trapping by default is the safe
  choice and the one priced here; if a future decision makes release-mode
  wrapping the default (Rust's choice), P-safe must be redefined, R1's
  peer changes, and prior numbers must not be quoted against the new
  semantics.
- **Vectorisation interaction:** retained checks blocking SIMD is the most
  likely source of a large, non-additive overhead; §5 detects it, but the
  fix (proof strengthening, runtime length dispatch with a checked
  prologue, or masked operations) is compiler work this document only
  obliges, not designs in detail.
- **Analysis compile-time cost:** range analysis strong enough for §7 may
  threaten the Go compile-time leg; G1 forces the trade-off into the open
  early, while the analysis is still cheap to reshape.
- **Benchmark gaming:** tuning elimination to the corpus instead of to the
  proof classes in §7 would pass these gates while failing real code; the
  §8 differential fuzzer and a held-out workload set (not used during
  compiler development, rotated periodically) are the countermeasures.
- **Trap-path cost** (diagnostic formatting, unwinding vs abort) is
  deliberately not timed against C; it is bounded instead by the
  requirement that the non-trapping path pay nothing for it (§7) and that
  trap behaviour be correct and trilingual (§8). If unwinding is ever
  adopted, its code-size and hot-path costs enter this slice as a new
  check-adjacent class.
- **Open:** exact names/syntax for wrapping, saturating, and unchecked
  operations in all three languages; whether sub-slicing traps or returns
  an optional; shift-overflow semantics; and the held-out workload owner.
  Each must be settled before the first official run and recorded here or
  in the language spec it defers to.
