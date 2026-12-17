# 78 — Self-Compile Time Benchmark (Stage 1) & Bootstrap Timing Budget

Status: **SPEC ONLY — UNMEASURED.** No compiler exists in this repo yet, so
this document contains **no results and no claimed numbers**. Every quantity
below is either (a) a definition, (b) a formula, or (c) a *proposed target*
explicitly labelled `TARGET (proposed, unratified)`. A target is not a
measurement and must never be quoted as one. The first real numbers replace
the blank report template in §9; until then the honest verdict for every
criterion in §8 is `NOT YET MEASURED`.

Charter anchors: #4 "Compile fast as Go — measured compile time every step",
#2 "Fast as C — measured vs gcc -O2, geomean, no claim without numbers",
#3 "Memory-safe as Rust", #5 "Assembly-written bootstrap seed; self-hosting
endgame", #6 "Accurate over volume. Bootstrap only, then ask user."

## 1. Scope

In scope:

- Wall-clock time for the Pirbaba compiler to compile **its own source**
  (self-compile), starting from the first self-hosted stage.
- A per-phase timing budget for the bootstrap, so a slow phase is visible
  before it becomes the whole compile.
- The comparison protocol against Go (compile speed), C/gcc (runtime speed
  of the produced compiler), and Rust/rustc (compile-time cost of safety).

Out of scope: incremental/watch-mode latency, IDE latency, cross-compilation,
optimisation-level tuning beyond the fixed levels in §6, and any claim about
programs other than the compiler itself (covered by general benchmarks).

## 2. Stage definitions (bootstrap ladder)

| Stage | Built by | Input | Output must satisfy |
|---|---|---|---|
| S0 | Hand-written x86-64 assembly seed | Pirbaba compiler source (`.prr`) | Produces a working S1 binary |
| S1 | S0 | Same `.prr` source | Produces S2; passes full test suite |
| S2 | S1 | Same `.prr` source | **Fixed point:** S2 binary == S3 binary (see §5.3) |
| S3 | S2 | Same `.prr` source | Byte-identical to S2 (or diff fully explained, §5.3) |

Rules:

- The benchmarked event is **S1 → S2** (first true self-compile) and, once
  available, **S2 → S3** (steady-state self-compile). S0 → S1 is timed and
  reported separately; it measures the seed, not self-hosting, and must
  never be averaged into self-compile numbers.
- "Same source" means the identical tree, identified by commit hash and a
  hash of the concatenated source inputs (§7). If the source changes, it is
  a new benchmark row, not a continuation.
- The compiler source size is part of every result: file count, lines, and
  bytes of `.prr` input actually read. A time without an input size is
  meaningless and must not be reported.

## 3. What is timed — boundaries

Two numbers are always reported, never blended:

1. **End-to-end (primary):** process start of the compiler invocation to
   exit, including reading inputs, all compiler phases, assembling, and
   linking, producing the final executable. This is the number compared
   against Go (§8.1), because that is what a user waits for.
2. **Compiler-only (diagnostic):** the same minus external assembler/linker
   subprocess time, when those are separate processes. Reported so a slow
   linker cannot hide inside, or be blamed on, the compiler.

Explicitly excluded, and stated in every report: shell startup, benchmark
harness overhead, deleting previous outputs, and running the produced
binary (that is §8.2 runtime, a different benchmark).

Clean vs cached: the headline number is a **clean** build — no object cache,
no incremental state, output directory empty, compiler cache (if any ever
exists) disabled or emptied. A warm/incremental number may be reported in
addition, clearly labelled, and never substituted for the clean number.
OS page cache state (cold vs warm) is recorded; if cold-cache runs are
claimed, the method of dropping caches is stated, otherwise runs are
labelled warm-cache.

## 4. Bootstrap timing budget

The budget is a set of *shares* and *ratios*, not absolute seconds, because
absolute seconds are meaningless until the first measurement on known
hardware. Shares make regressions attributable: if total time doubles, the
budget says which phase ate it.

### 4.1 Per-phase shares of compiler-only time

`TARGET (proposed, unratified)` — to be re-based on the first real profile,
then frozen as a regression gate:

| Phase | Proposed max share | Notes |
|---|---|---|
| Lexing (incl. trilingual keyword resolution) | 15% | EN/BN/Banglish lookup must not dominate |
| Parsing | 20% | |
| Name/type checking + ownership/borrow checking | 30% | Safety is allowed to cost; it is not allowed to cost unboundedly (§8.3) |
| Code generation | 25% | |
| I/O, allocation, everything else | 10% | A large "other" means instrumentation is missing |

Rules: shares are computed from phase timers inside the compiler (§7.2),
cross-checked against end-to-end time; if phase timers sum to less than
90% of compiler-only time, the run is invalid for budget purposes (unaccounted
time) and the gap is reported, not silently distributed. Exceeding a share
is not automatically a failure of the whole benchmark, but it blocks any
"within budget" claim and must be named in the report.

### 4.2 Total-time budget

Expressed only as ratios to comparators measured in the same session (§8):

- `T_self` = median clean end-to-end S1→S2 (later S2→S3) time.
- Budget: `T_self ≤ R_go × T_go_equiv`, where `R_go` is ratified by the user
  after the first measurement. Proposed starting point for that discussion:
  `R_go = 2.0` at first self-host, tightening toward `1.0` ("as fast as Go")
  as the compiler matures. **Until ratified, report the ratio; do not grade
  it pass/fail.**
- Throughput form (for tracking across source growth):
  `lines_per_sec = source_lines / T_self`, reported alongside every time so
  a growing compiler is not mistaken for a slowing one.

### 4.3 Budget across bootstrap steps

Per Charter #4 ("measured compile time every step"), every bootstrap step
that produces a compiler records `T_self` (or S0→S1 before self-hosting),
source size, and the ratios of §8 in the report log (§9). A step that
regresses median `T_self` by more than the noise band (§5.2) must say so in
its own report; silent regressions are a process failure even if the
absolute number is still good.

## 5. Measurement protocol

### 5.1 Environment capture (mandatory, every session)

CPU model and core count, RAM, OS/kernel, storage type, compiler binary
hashes (S1/S2), source commit + input hash, comparator versions
(`gcc --version`, `rustc --version`, `go version`), relevant env vars,
power/thermal notes if known, and whether other load was present. Numbers
from different machines are never averaged or compared as if equal.

### 5.2 Repetitions and statistics

- Minimum 7 timed clean runs per configuration, after 1 untimed warm-up run
  (warm-up exists to stabilise caches; it is discarded, and saying so is
  mandatory).
- Report **median** (headline), min, max, and p95. Mean may be added but
  never replaces median. No run is deleted as an "outlier" without stating
  it and why; the full run list is kept in the raw log.
- Noise band: `(p95 − min) / median`. If it exceeds 20%, the session is
  labelled noisy, comparisons from it are provisional, and the cause
  (thermal, background load, storage) is investigated before grading.
- Single-threaded vs parallel: thread count used by each compiler is
  recorded. Headline comparison uses each compiler's default; a
  single-threaded row is added if defaults differ, so parallelism is not
  confused with compiler speed.

### 5.3 Correctness gate — timing only counts if the output is right

A timed run is valid only if all of these hold; otherwise the time is
recorded as `INVALID (reason)` and excluded from statistics:

1. Exit status 0 and the expected output artifact exists.
2. The produced compiler passes the full test suite (same suite, same
   version, as the builder stage passed).
3. Fixed point: S2 and S3 outputs are byte-identical. If a known
   nondeterminism (e.g. embedded timestamp/path) prevents byte equality,
   it must be removed or normalised and the normalisation documented;
   "mostly identical" is not a fixed point.
4. No phase was skipped, stubbed, or given a reduced input to gain speed.
   Optimisation level is the fixed level of §6 for every run.

This gate is the anti-cheat core: a fast wrong compiler scores zero, not
"fast".

### 5.4 Anti-gaming rules

- No prebuilt objects, cached ASTs, or daemon reuse in clean runs.
- Input is the real compiler source — not a reduced, minified, or
  comment-stripped variant. (A stripped variant may be an extra diagnostic
  row, labelled as such.)
- Comparator programs (§8) must implement the same workload; a comparator
  that does less work invalidates the ratio, and the difference must be
  disclosed if exact equivalence is impossible.

## 6. Fixed configuration

- Pirbaba: release optimisation level as defined by the language spec when
  it exists; until then, whatever S1 does by default, recorded verbatim
  (flags + env). Changing flags creates a new configuration row.
- C comparator: `gcc -O2` (Charter #2). Rust comparator: `rustc -O`
  (release profile equivalent), recorded verbatim. Go comparator:
  `go build` default, build cache emptied for clean runs (`go clean -cache`
  or fresh `GOCACHE`), recorded verbatim.
- All comparators build on the same machine, same session, interleaved or
  back-to-back, to share thermal/load conditions as far as practical.

## 7. Harness design

### 7.1 External harness

A small script (shell or Pirbaba once self-hosted) that: verifies clean
state, runs warm-up + N timed runs with a monotonic clock
(`clock_gettime(CLOCK_MONOTONIC)` equivalent; never wall-clock date),
captures exit status and artifact hash per run, runs the correctness gate,
and emits the §9 report plus a raw machine-readable log (one row per run:
timestamp, config, run index, seconds, valid/invalid, artifact hash).
Timing resolution and clock source are stated; sub-millisecond claims
require a clock that can support them.

### 7.2 Internal phase timers

The compiler accepts a flag/env (name TBD in CLI spec) that prints per-phase
times (lex / parse / check incl. borrow / codegen / assemble / link) to
stderr in a stable, parseable format. Phase timers must be off by default
and their own overhead measured once (timers on vs off) and reported; if
overhead exceeds 2% of `T_self`, phase shares are labelled approximate.
Report labels follow Charter #1: any user-facing benchmark output is
available in English, Bangla script, and Banglish 1:1:1 — no English-only
report format may become the de-facto standard.

### 7.3 Failure behaviour

Harness fails loudly (non-zero exit, named reason) on: dirty output dir,
missing comparator, correctness-gate failure, unaccounted phase time
(§4.1), or noisy session (§5.2) when grading was requested. It never
retries silently until a good number appears.

## 8. Comparison criteria — C / Rust / Go

Each criterion states what is compared, the formula, and what may be
claimed. All ratios use medians from the same session (§5).

### 8.1 Go — compile speed (Charter #4, primary)

- Workload equivalence problem, stated honestly: Go cannot compile Pirbaba
  source, and Pirbaba cannot compile Go source. Two complementary ratios
  are therefore reported, neither hidden:
  1. **Self-compile ratio:** `T_self(Pirbaba)` vs Go compiling the Go
     toolchain's own comparable package set, if/when such a set is defined
     and documented; until defined, this row reads `NOT YET DEFINED`.
  2. **Matched-workload ratio:** a set of equivalent programs (same
     algorithm, idiomatic in each language, similar source size) compiled
     clean by Pirbaba and by `go build`; ratio per program and **geomean**
     across the set. The program set is versioned; changing it restarts
     the series.
- Claim rule: "compiles as fast as Go" may be claimed only when the
  geomean matched-workload ratio `T_pirbaba / T_go ≤ 1.0` within the noise
  band, on a named machine, with the program set named. Before that, the
  only honest claim is the ratio itself.

### 8.2 C — runtime speed of the produced compiler (Charter #2)

- Self-compile time conflates compile speed with how fast the compiler
  binary itself runs. To separate them: the S2 compiler's runtime on a
  fixed input is compared with a C implementation of an equivalent
  workload compiled `gcc -O2`, per Charter #2, geomean reported.
- Until an equivalent C workload exists, this row is `NOT YET MEASURED`
  and no "fast as C" claim is made from compile times alone.
- Also reported: S1-built vs S2-built compiler runtime on the same input
  (does self-hosting make the compiler itself faster or slower?).

### 8.3 Rust — cost of safety (Charter #3)

- Pirbaba's checking phase (type + ownership/borrow) share (§4.1) is
  compared with rustc's corresponding share on an equivalent Rust program
  (`rustc -O`, phase timing via its documented unstable/stable facilities
  as available; if unavailable, only end-to-end ratio is reported and the
  missing phase data is stated, not estimated).
- Criterion: safety checking must fit its §4.1 share budget while the
  safety properties themselves (ownership/borrow, no null, bounds checks,
  explicit unsafe) are fully enforced — disabling or weakening a check to
  meet the budget is a correctness-gate failure (§5.3.4), not a
  optimisation.
- Claim rule: "memory-safe as Rust" is a language-semantics claim proven by
  the safety test suite, not by this benchmark; this benchmark only prices
  its compile-time cost. The two must never be conflated in a report.

### 8.4 Summary of claim discipline

| Claim | Evidence required | Until then |
|---|---|---|
| Compiles as fast as Go | §8.1 geomean ≤ 1.0, named machine + program set | Report ratio only |
| Fast as C | §8.2 geomean vs `gcc -O2`, equivalent workload | `NOT YET MEASURED` |
| Safety cost within budget | §4.1 shares from valid runs, checks fully on | Report shares only |
| Self-hosting fixed point | §5.3 byte-identical S2/S3 + tests green | `NOT YET ACHIEVED` |

## 9. Report template (blank — first real run fills it)

```
Date / machine / OS:
Source commit:            Input files/lines/bytes:
Builder stage & hash:     Output stage & hash:
Config (flags/env/threads):
Runs (s, clean, end-to-end): [ , , , , , , ]
Median / min / max / p95:     Noise band:
Compiler-only median:         Assembler+linker median:
Phase shares lex/parse/check/codegen/other:
Correctness gate: tests [ ]  fixed point [ ]  artifact hash:
Go matched-workload geomean ratio:
C runtime geomean ratio (gcc -O2):
Rust checking-share comparison:
Verdict vs budget (§4):  WITHIN / OVER (phase named) / NOT YET MEASURED
```

Every field is mandatory; an unavailable field reads `NOT YET MEASURED`
with the reason, never a guessed value.

## 10. Test plan for the harness itself

| # | Test | Expected |
|---|---|---|
| T1 | Run harness with a deliberately failing compiler (non-zero exit) | Runs marked INVALID, no statistics emitted |
| T2 | Run with output dir pre-populated | Harness refuses (dirty state), named reason |
| T3 | Compiler emits wrong output (test suite fails) | Correctness gate rejects all runs |
| T4 | S2 ≠ S3 byte diff injected | Fixed-point check fails, diff reported |
| T5 | Phase timers disabled/missing | Budget verdict = `NOT YET MEASURED`, end-to-end still reported |
| T6 | Artificial delay injected into one phase | That phase's share rises; budget breach names it |
| T7 | Cache left warm from previous build | Clean-run verification detects it or run labelled warm |
| T8 | Comparator binary missing | Harness fails loudly; no ratio fabricated |
| T9 | Repeated identical sessions | Medians agree within noise band, or session labelled noisy |
| T10 | Report generation | All §9 fields present; blanks read `NOT YET MEASURED` |

## 11. Acceptance criteria

This slice is accepted when **all** hold:

1. Harness implements §5–§7 and passes T1–T10.
2. First real S1→S2 measurement is recorded in the §9 format with full
   environment capture — whatever the number is. A slow honest number
   passes; an absent or invented number fails.
3. Fixed point (§5.3.3) demonstrated, or its absence reported as the
   blocking defect with the diff characterised.
4. Phase shares measured and compared with §4.1; breaches named by phase.
5. Go matched-workload set defined, versioned, and first geomean ratio
   reported (grading vs `R_go` only after user ratifies it, §4.2).
6. C and Rust rows either measured per §8.2/§8.3 or explicitly
   `NOT YET MEASURED` with the missing prerequisite named.
7. No claim from the §8.4 table is made without its listed evidence.
8. Report output available trilingually (EN / Bangla / Banglish) per §7.2,
   or the gap is recorded as open work against Charter #1.
9. Per Charter #6: after this bootstrap benchmark exists, stop and ask the
   user for direction before expanding scope (more workloads, tuning,
   parallelism) — accurate over volume.

## 12. Open questions for the user

1. Ratify or adjust `R_go` (§4.2) and the §4.1 phase shares after the first
   profile — or set them now as hard gates?
2. Which machine is the reference machine for headline numbers (this VM vs
   your PC)? Ratios travel; absolute seconds do not.
3. Go matched-workload program set: start minimal (e.g. hello, fib, a
   lexer-sized program) or wait until the compiler source itself can be
   the workload?
