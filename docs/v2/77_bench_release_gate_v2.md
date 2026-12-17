# 77 — Benchmark Release Gate v2 (per-step)

Status: **specification only.** This document defines thresholds and the
measurement protocol. It contains **no measured results** and makes **no
performance or safety claim** about any current build. Every number below
is a *required threshold to be met by future measurement*, not an observed
value. A claim may only be made from a gate report produced under §7 for a
named commit, on named hardware, with the raw data attached.

Scope: the three charter pillars that are gated at **every step** (every
bootstrap step and every release candidate, not only at 1.0):

1. Runtime speed vs C (`gcc -O2`).
2. Memory safety (ownership/borrow, no null, bounds-checked, explicit unsafe).
3. Compile speed vs Go.

Out of scope here: trilingual 1:1:1 parity, language design, and stdlib
breadth. Those have their own gates; passing this gate does not waive them,
and failing them blocks a release regardless of this gate.

Governing rule, stated once and applied everywhere below:

> **Fail = no claim.** If any gate in §3–§5 fails, is skipped, is
> inconclusive, or was not run on the exact commit being described, then
> the corresponding charter claim ("fast as C", "memory-safe as Rust",
> "compile fast as Go") **must not be stated** for that step — not in the
> README, release notes, commit messages, docs, or announcements. The only
> permitted statement is the measured result itself, with its method.

---

## 1. Definitions

- **Step**: a named, committed state of the tree that is proposed for
  merge, tagging, or public description. The gate runs on that exact
  commit hash; results never transfer to a different commit, even a
  "trivial" one.
- **Gate report**: the artifact defined in §7. No report, no claim.
- **Ratio (runtime)**: `pirbaba_time / c_time` for the same workload.
  `1.00` = parity with C. Below `1.00` = faster than the C reference.
- **Ratio (compile)**: `pirbaba_compile_time / go_compile_time` for the
  equivalent program. `1.00` = parity with Go.
- **Geomean**: geometric mean of per-workload ratios, computed over the
  full fixed suite (§2.2). Arithmetic mean of ratios is forbidden (it is
  dominated by outliers and is not comparable across suites).
- **Inconclusive**: a run whose noise (§2.4) makes the pass/fail decision
  unreliable. Inconclusive is treated exactly as fail for claim purposes.

## 2. Measurement protocol (common to runtime and compile gates)

### 2.1 Environment record

Every gate report records, verbatim from the machine that ran it:

- commit hash of Pirbaba under test, and whether the tree was clean;
- CPU model, core count, RAM, OS and kernel version;
- `gcc --version`, `go version`, and the Pirbaba compiler version/banner;
- exact compile commands for all three toolchains, including flags;
- date/time and whether the machine was otherwise idle.

A report missing any of these is invalid, and an invalid report supports
no claim.

### 2.2 Fixed suite, no cherry-picking

- The benchmark suite is a fixed, versioned list of workloads checked into
  the repo (`bench/`). Adding, removing, or modifying a workload is a
  suite-version bump, recorded in the report; results from different suite
  versions are not comparable and must not be plotted or quoted as a trend.
- Every workload in the suite runs at every step. A workload that crashes,
  times out, or fails to compile is recorded as a **failure of that
  workload**, not omitted from the geomean. Omitting a failing workload
  invalidates the whole report.
- Each workload exists in equivalent source for Pirbaba, C, and (for the
  compile gate) Go: same algorithm, same input, same output, verified by
  identical stdout/checksum before timing begins. A workload whose outputs
  differ is a correctness failure (§4), and its timing is void.
- Workloads must be representative of the charter claim, covering at
  minimum: integer loops, floating point, recursion/function calls,
  arrays/bounds-checked access, strings, allocation-heavy code, and I/O.
  Micro-benchmarks that a compiler can constant-fold away are forbidden;
  inputs come from argv or a data file so the work cannot be elided, and
  results are printed or checksummed so dead-code elimination cannot
  remove the measured work.

### 2.3 Reference builds

- C reference: `gcc -O2` (charter-fixed). No `-O3`, `-march=native`,
  LTO, or PGO for the reference unless the same class of optimization is
  available to and enabled in the Pirbaba build, in which case both flag
  sets are recorded and the comparison is labelled accordingly. The
  default, claim-bearing comparison is plain `gcc -O2`.
- Go reference: `go build` with default flags, module cache and build
  cache state recorded (cold vs warm, §5.2).
- Pirbaba build: the release/optimized mode intended for users, named in
  the report. Debug builds may be measured for information but can never
  support a claim.

### 2.4 Timing method and noise control

- Each workload runs at least **7 timed repetitions** after at least
  **1 warm-up** run; the reported per-workload time is the **median**.
  Minimum and maximum are also recorded.
- If `(max − min) / median > 0.10` for either side of a comparison, the
  workload is rerun once on an idle machine. If it is still above that
  spread, the workload is **inconclusive**, which makes its gate
  inconclusive (§1) — no claim, and the report says so plainly.
- Timing includes process start-to-exit for runtime workloads unless the
  workload is explicitly an in-process loop benchmark, in which case that
  is stated and applied identically to the C reference.
- No result is rounded in a way that crosses a threshold. Ratios are
  reported to at least three decimal places; pass/fail is decided on the
  unrounded value.

## 3. Gate A — Runtime vs C

### 3.1 Thresholds (all must hold)

| # | Criterion | Threshold |
|---|-----------|-----------|
| A1 | Geomean runtime ratio over the full suite | **≤ 1.10** |
| A2 | Worst single-workload ratio | **≤ 1.50** |
| A3 | Workloads slower than `1.25` | **none** beyond those already counted in A2's allowance — i.e. at most **one** workload in `(1.25, 1.50]`, all others `≤ 1.25` |
| A4 | Correctness of every workload output | **identical** to C reference (§2.2) |
| A5 | Crashes, timeouts, non-zero exits | **zero** |

Rationale for the shape, not just the headline: A1 alone would let one
pathological workload hide inside a good average; A2/A3 cap the tail.
`1.10` geomean is the operational meaning of "fast as C" for a claim —
parity within measurement-and-implementation tolerance. A stricter
threshold (e.g. `≤ 1.00`) may be adopted by amending this document; it
must never be loosened retroactively to make a failing step pass.

### 3.2 Claim language

- All of A1–A5 pass: may state "runtime within 10% of `gcc -O2` geomean
  on suite v⟨n⟩ at commit ⟨hash⟩", quoting the actual measured geomean.
- Any fail/inconclusive/not run: **no speed claim at all.** Permitted:
  "runtime geomean ratio vs `gcc -O2` measured ⟨value⟩ on suite v⟨n⟩ at
  commit ⟨hash⟩; gate threshold 1.10 not met." The phrases "fast as C",
  "C-speed", "near-C performance", and equivalents are forbidden until a
  passing report exists for that commit.

## 4. Gate B — Safety tests

Safety is a **binary** gate. There is no "mostly memory-safe" claim and
no percentage threshold: every category below must pass in full.

### 4.1 Required test categories (all must pass, zero failures)

| # | Category | Requirement |
|---|----------|-------------|
| B1 | Ownership/borrow violations | Every negative test (use-after-move, double-move, borrow-while-mutably-borrowed, mutable-borrow-while-borrowed, returning a reference to a local) is **rejected at compile time** with a diagnostic. Zero accepted. |
| B2 | Null safety | No null value can be constructed or dereferenced in safe code; every null-misuse negative test is rejected at compile time. Optional/absent values require explicit handling; unhandled-optional negative tests are rejected. |
| B3 | Bounds checking | Every out-of-bounds access test (index `== len`, index `> len`, negative index where expressible, empty-container access) **traps deterministically** (defined panic/abort with diagnostic) and never reads or writes out of bounds, never segfaults silently, never returns garbage. |
| B4 | Use-after-free / double-free | Unrepresentable in safe code: every attempt in the negative suite is rejected at compile time (via B1) or traps deterministically; zero cases execute with undefined behaviour. |
| B5 | Integer overflow | Behaviour is defined by the language spec (trap or wrap, per spec) and tests prove the implementation matches the spec in both debug and release modes. Silent undefined behaviour: zero. |
| B6 | Unsafe containment | `unsafe` (in all three languages, per charter parity) is explicit and greppable; the gate report lists every unsafe block in the compiler/runtime/std sources under test with its justification. Safe code cannot reach undefined behaviour without passing through a listed unsafe block. Any unlisted unsafe block fails the gate. |
| B7 | Fuzz / adversarial inputs | The compiler and runtime survive the checked-in fuzz corpus (malformed source, pathological nesting, huge literals, invalid UTF-8 where applicable) with a diagnostic or defined trap — never a segfault, hang beyond the recorded timeout, or memory corruption. Zero crashes. |
| B8 | Sanitizer cross-check | Where the implementation permits (e.g. running generated code or the compiler itself under AddressSanitizer/UBSan or valgrind), the full test + bench suites run clean: **zero** sanitizer reports. If no sanitizer route exists for a step, the report states that explicitly and B8 is recorded as *not run*, which blocks the safety claim (§4.2) until a route exists. |

### 4.2 Claim language

- B1–B8 all pass on the exact commit: may state "memory-safe" for that
  step, citing the gate report.
- Any category fails, is skipped, or is not run: **no safety claim.**
  Permitted: an exact statement of what passed and what did not, e.g.
  "bounds-check tests pass; borrow-check negative suite not yet complete;
  no memory-safety claim is made." The phrases "memory-safe as Rust",
  "Rust-like safety", "safe by construction", and equivalents are
  forbidden until a fully passing report exists for that commit.
- A single accepted negative test (B1/B2/B4) or a single silent
  out-of-bounds access (B3) fails the whole gate regardless of how many
  tests pass. Test counts are reported as `passed/total` per category;
  a shrinking total between steps must be explained in the report
  (deleting a failing test to pass the gate is falsification).

## 5. Gate C — Compile time vs Go

### 5.1 Thresholds (all must hold)

| # | Criterion | Threshold |
|---|-----------|-----------|
| C1 | Geomean compile-time ratio over the suite (warm, §5.2) | **≤ 1.50** |
| C2 | Worst single-program compile ratio (warm) | **≤ 2.50** |
| C3 | Cold compile (§5.2) | measured and reported for both; no threshold claim, but a cold ratio `> 3.00` must be called out in the report as a known gap |
| C4 | Compile failures on valid suite programs | **zero** |
| C5 | Incremental/no-op rebuild | measured and reported; if the toolchain has no incremental mode, the report says so instead of implying one |

The `1.50` geomean is the operational meaning of "compile fast as Go" for
a claim: same order of magnitude, no multi-second stalls on suite-sized
programs. As with Gate A, thresholds may be tightened by amendment, never
loosened retroactively for a failing step.

### 5.2 Cold vs warm

- **Warm**: caches in their normal state after one prior build of the
  same program (Go build cache populated; Pirbaba caches, if any,
  populated). Warm is the claim-bearing number because it matches the
  edit-compile loop.
- **Cold**: caches cleared by the documented method for each toolchain
  (e.g. `go clean -cache` for Go; the equivalent, or "no cache exists",
  for Pirbaba). Cold numbers are reported for honesty and regression
  tracking; they do not carry the claim.
- Both sides compile equivalent programs (§2.2) producing a runnable
  binary; compile time is wall-clock start-to-exit of the compiler
  invocation, median of ≥ 7 repetitions after 1 warm-up, same noise rule
  as §2.4. Linking is included if the toolchain performs it in that
  invocation; what is included is stated in the report and matched as
  closely as the toolchains allow.

### 5.3 Claim language

- C1, C2, C4 pass (C3/C5 reported): may state "compile time within 1.5×
  of Go geomean (warm) on suite v⟨n⟩ at commit ⟨hash⟩", quoting the
  actual measured geomean.
- Any fail/inconclusive/not run: **no compile-speed claim.** Permitted:
  the measured ratios and the unmet threshold. "Compiles as fast as Go",
  "Go-fast compiles", and equivalents are forbidden until a passing
  report exists for that commit.

## 6. Per-step application

1. The gate runs at **every step** proposed for merge/tag/description —
   including early bootstrap steps where failure is expected. An early
   step failing the gate is normal and is reported as such; it blocks
   only the *claim*, and blocks a *release* (tag/public release) unless
   the user explicitly waives the release block in writing for that step.
   A waiver never waives the no-claim rule.
2. Regression rule: if a step's geomean (runtime or compile) worsens by
   more than **5%** relative to the previous gated step on the same suite
   version and comparable hardware, the report flags it as a regression
   even if thresholds still pass, and the step's description must mention
   it. Safety has no regression allowance: any new B-category failure is
   a gate failure, full stop.
3. Hardware changes reset comparability: ratios (vs C / vs Go measured on
   the same machine in the same session) remain comparable; absolute
   times do not, and must not be trended across machines.
4. Threshold or suite changes require amending this document (or the
   suite version) in a commit that is **separate from** the step being
   gated, with the reason stated. Changing the bar and clearing it in the
   same step is forbidden.

## 7. Gate report (required artifact)

One report per gated step, checked in or attached to the release, named
with the commit hash, containing:

1. Environment record (§2.1) and suite version.
2. Per-workload table: Pirbaba median, reference median, ratio, min, max,
   repetitions — for runtime (vs C) and compile (vs Go, warm and cold).
3. Geomeans, worst ratios, and the A/C criterion-by-criterion verdict.
4. Safety results per category B1–B8 as `passed/total`, list of unsafe
   blocks (B6), and sanitizer status (B8).
5. Overall verdict per gate: **PASS / FAIL / INCONCLUSIVE / NOT RUN** —
   four distinct values; "not run" is never written as pass or omitted.
6. The exact claim sentences the report licenses (§3.2/§4.2/§5.3), or an
   explicit "no claim licensed" line per failed gate.
7. Raw timing data (or a path to it) sufficient to recompute every
   median and geomean in the report.

A report whose numbers cannot be recomputed from its raw data is invalid.

## 8. Tests for this gate itself

The gate machinery (harness, ratio/geomean computation, verdict logic) is
code and is tested like code:

- **T1 Geomean correctness**: unit tests with hand-computed expected
  values, including ratios below and above `1.00` and a single-workload
  suite. (Expected values in tests are arithmetic fixtures, not benchmark
  claims.)
- **T2 Threshold edges**: synthetic ratio sets exactly at `1.10` / `1.50`
  / `2.50` pass; sets epsilon above fail; worst-workload and tail rules
  (A2/A3, C2) each have a dedicated failing fixture.
- **T3 Failure propagation**: a crashing workload, an output mismatch, a
  missing repetition, and an inconclusive-noise workload each produce
  FAIL/INCONCLUSIVE, never a silently reduced suite.
- **T4 Safety verdict**: one accepted negative test in a fixture suite
  flips Gate B to FAIL; a `not run` category blocks the claim line.
- **T5 Report completeness**: a report missing any §7 field fails
  validation; claim sentences are generated from the verdict, not
  hand-written, so a FAIL cannot emit claim language.
- **T6 Determinism of verdict**: same raw data in → same verdict out,
  byte-identical report except timestamps.

## 9. Acceptance criteria for this document

This spec is accepted when:

1. Thresholds A1–A5, B1–B8, C1–C5 are each stated as a checkable
   criterion with an explicit numeric or binary bar — no "fast enough",
   no "mostly safe".
2. Every claim phrase in the charter ("fast as C", "memory-safe as Rust",
   "compile fast as Go") is bound to a passing gate report on the exact
   commit, and the fail = no claim rule covers README, release notes,
   commits, docs, and announcements.
3. The protocol (§2) makes cherry-picking, workload omission,
   constant-folding, cache-state games, and retroactive threshold
   loosening each explicitly invalidating.
4. No measured numbers appear anywhere in this document; all numbers are
   thresholds, repetition counts, or noise bounds, labelled as such.
5. A future implementer can build the harness and report generator from
   §2, §7, and §8 without inventing missing decisions, and can tell from
   §6 exactly when the gate runs and what a failure blocks.

Until a gate report exists for a step, the honest status of all three
charter claims for that step is: **unmeasured — no claim.**
