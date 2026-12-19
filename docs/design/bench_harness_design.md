# 71 — Benchmark Harness Design v2

Status: DESIGN ONLY. No benchmark has been run under this document, and it
contains no measured Pirbaba, C, or Go performance numbers. Every ratio below
is a proposed gate or a definition, never a result. A result exists only when
a raw-data file produced by the harness exists and is cited by path and hash.

Charter anchors (from `CHARTER.md`): "Fast as C — measured vs gcc -O2 every
step, geomean reported, no claim without numbers"; "Compile fast as Go —
measured compile time every step"; "Memory-safe as Rust — ownership/borrow,
no null, bounds-checked, unsafe explicit"; "Accurate over volume."

## 1. Purpose and non-goals

### 1.1 Purpose

One harness that, on one machine in one session, answers three separate
questions without conflating them:

1. **Runtime speed vs C.** How long does the compiled Pirbaba program take,
   relative to the same algorithm compiled with `gcc -O2` (primary reference)
   and `gcc -O0` (sanity floor)?
2. **Compile speed vs Go.** How long does the Pirbaba compiler take to build
   a program, relative to `go build` building the equivalent Go program?
3. **Safety gate vs Rust's bar.** Do the benchmark programs pass the memory-
   safety checks (ownership/borrow, no null dereference, bounds checks,
   explicit `unsafe`) that must hold before any speed number is allowed to
   count? Safety is a pass/fail gate, not a speed ratio.

### 1.2 Non-goals

- No cross-machine comparison. Numbers from different machines, kernels, or
  compiler versions are never averaged or ranked together.
- No Go *runtime* ranking in the primary report. Go enters as the compile-
  time reference (Charter point 4). If a Go runtime column is ever added, it
  is a separate, clearly labelled table; it never enters the C geomean.
- No Rust *speed* ranking in the primary report. Rust enters as the safety
  bar (Charter point 3). An optional `rustc` compile-time context column may
  be recorded, labelled "context only, not a gate."
- No microbenchmark-only claims. A single loop kernel never licenses the
  sentence "as fast as C"; only the suite geomean plus per-benchmark table
  does, and only for the workloads actually measured.
- No marketing summary generation. The harness emits data and a factual
  summary; prose claims are written by a human citing that summary.

## 2. Honest-reporting rules (binding)

These rules override convenience. A report that breaks one is invalid and
must be withdrawn, not footnoted.

1. **No number without raw data.** Every published figure traces to a raw
   JSONL file (§7) whose SHA-256 is printed in the summary. Hand-typed
   numbers in a summary are forbidden; summaries are generated.
2. **All runs reported.** Warmups are labelled warmups and excluded by a
   rule declared before the run (§5.4). Measured runs are never deleted,
   including slow outliers. Outlier *flagging* is allowed; outlier
   *removal* is not.
3. **Median is the headline, minimum is secondary.** The minimum rewards
   luck (turbo state, cache state); the median is the claim. Minimum and
   spread are shown alongside so readers can judge noise.
4. **Ratios, then geomean.** Per-benchmark ratio first
   (`pirbaba_median / reference_median`), then the geometric mean of ratios
   as the suite figure. Arithmetic mean of times across benchmarks is
   forbidden: it lets one long benchmark dominate.
5. **Losses printed at the same size as wins.** The per-benchmark table is
   complete and sorted by benchmark name, not by favourability. Any
   benchmark where Pirbaba is slower appears in the same table, same font.
6. **Environment printed with every result.** CPU model, core count, kernel,
   compiler versions and exact flags, governor/turbo state if readable,
   date, and git commit of Pirbaba and of the bench suite. A number without
   this block is not publishable.
7. **Correctness before speed.** A timing run whose output checksum differs
   from the reference checksum is recorded as FAIL and excluded from ratios
   by that predeclared rule — and the FAIL itself is printed. Fast and
   wrong is reported as wrong, never as fast.
8. **No benchmark-specific optimisation.** Compiler changes must be general.
   If a change only helps a benchmark shape and not the general case, it is
   disclosed in the commit and the summary, or reverted.
9. **Equivalent work.** Same algorithm, same input, same output, same
   asymptotic complexity, idiomatic-but-not-tuned code in each language
   (§3.2). Calling a C library that does the work from Pirbaba (or vice
   versa) invalidates the benchmark unless that library use is the declared
   subject of the benchmark.
10. **Uncertainty stated.** If spread is large (§6.3), the summary says
    "inconclusive at this repetition count" instead of picking a winner.
11. **Proposed gates labelled proposed.** Until the user ratifies §9, gate
    verdicts read "against proposed gate", never "passed the standard".
12. **No silent re-runs.** Re-running a suite produces a new raw file and a
    new summary; the old one is kept. Picking the better of two summaries
    without disclosing both is cherry-picking and forbidden.

## 3. Workload suite

### 3.1 Categories

The suite covers the shapes a systems language is actually judged on. Each
benchmark is small, self-contained, deterministic, and prints a checksum.

| Category | Example shapes | What it exposes |
|---|---|---|
| Integer / control | prime sieve, Collatz, Fibonacci (iterative), sorting (quicksort, mergesort) | branch prediction, loop codegen, recursion |
| Floating point | n-body step, matrix multiply (naive, fixed size), Mandelbrot | FP codegen, register allocation, no accidental libm calls |
| Memory / data structures | binary tree build+traverse, hash table insert+lookup, linked list, string scan/count | allocation cost, pointer chasing, bounds-check cost |
| Text / bytes | word count over generated buffer, JSON-ish token scan | byte handling, slice bounds checks |
| Compile-time corpus | the runtime sources themselves plus one larger multi-file program | front-end + codegen speed vs Go |

Rules for the suite itself:

- Inputs are generated deterministically inside the program from a fixed
  seed, or read from a checked-in fixture. No network, no wall-clock-seeded
  randomness, no `/dev/urandom` in a timed region.
- Input size is a parameter. A calibration step (§5.3) picks the size so
  each measured run lands in a target duration band; the chosen size is
  recorded in raw data. Sizes are identical across languages for a given
  benchmark in a given session.
- Every program prints exactly one checksum line to stdout (or writes it to
  a file the harness reads). The checksum depends on all computed results,
  so dead-code elimination of the real work changes the checksum and is
  caught as FAIL. Printing itself is outside the timed region where the
  language allows separating compute from output; where it does not, the
  single line is identical for all languages and its cost is part of the
  measurement, disclosed as such.
- No benchmark may sleep, wait on I/O, or spawn threads unless threading is
  its declared subject. Primary suite is single-threaded; multi-threaded
  benchmarks, if added later, form a separate suite with its own report.

### 3.2 Equivalence rules across languages

- Same algorithm and data layout intent. If Pirbaba lacks a feature the C
  version uses (e.g. a particular container), the Pirbaba version implements
  the same structure manually and that fact is noted in the benchmark's
  manifest entry — the note travels into the summary.
- C reference is compiled twice: `gcc -O2` (primary) and `gcc -O0` (floor).
  Baseline flags are generic: no `-march=native`, no `-ffast-math`, no
  `-flto` in the primary columns, because Pirbaba must first match plain
  `-O2`. Optional extra columns (`-O2 -march=native`, `-O3`) may be added
  later as separate, labelled columns; they never replace the primary
  columns and never mix into the primary geomean.
- Go compile reference uses `go build` with default optimisation. Go source
  implements the same algorithm; it exists for compile-time measurement
  (and optionally a labelled runtime context column).
- Pirbaba flags are whatever the current compiler exposes; the exact
  command line is recorded verbatim. If Pirbaba gains optimisation levels,
  each level is its own column, and the headline column is declared before
  the run, not chosen after seeing results.
- Library use is declared per benchmark in the manifest: allocator, math
  library, hash function, etc. Undeclared library work discovered later
  invalidates that benchmark's results retroactively and is disclosed.

### 3.3 Trilingual note

Benchmark sources are written once in English Pirbaba. Because the Charter
requires English = Bangla = Banglish 1:1:1, a compile-time check (not a
timed benchmark) verifies that the Bangla and Banglish spellings of each
benchmark source, where the compiler supports them, produce identical
checksums. A mismatch is a correctness FAIL for the compiler, reported
separately from speed. Timed runs use one spelling so spelling never
confounds timing.

## 4. Harness architecture

Proposed layout (to be created by a later, separately authorised slice;
this document creates none of it):

```text
bench/
  manifest.toml          # benchmark list, equivalence notes, declared libs
  src/<name>/            # <name>.prr, <name>.c, <name>.go (+ optional .rs)
  harness/               # runner + stats + report generator (one language,
                         # no third-party deps beyond the standard library)
  results/               # raw JSONL + generated summaries, append-only
```

Components:

1. **Builder.** Compiles every variant into a fresh temporary directory,
   records each compile command, exit status, wall and CPU time, output
   binary size, and compiler version string. A build failure is a recorded
   result (FAIL), not a harness crash; the suite continues and the summary
   shows the failure.
2. **Calibrator.** Chooses input size per benchmark (§5.3).
3. **Runner.** Executes the interleaved schedule (§5.2), one child process
   per measured run, capturing exit status, stdout checksum, CPU time, wall
   time, and peak RSS (§5.1).
4. **Stats.** Pure functions over raw records: median, quartiles, MAD,
   ratios, geomean, spread flags (§6). No I/O, fully unit-testable.
5. **Reporter.** Renders the summary (Markdown) from raw data only. It
   refuses to render a headline ratio for any benchmark with a checksum
   FAIL, a build FAIL, or fewer measured runs than the declared minimum;
   it prints the reason instead.

The harness itself must be boring: standard library only, deterministic
given a seed, no network, no daemon, exits non-zero if any correctness
check fails so it can gate a commit.

## 5. Timing methodology

### 5.1 CPU time is primary; wall time is recorded

- Primary metric: **child-process CPU time** = user + system time of the
  measured process, obtained from `wait4`/`getrusage(RUSAGE_CHILDREN)`
  deltas around each run (equivalently `times()` deltas). CPU time excludes
  time the process spent descheduled, which is the dominant noise source on
  a shared desktop.
- Wall time (`CLOCK_MONOTONIC` around spawn-to-exit) is recorded for every
  run and shown in raw data. If wall and CPU disagree wildly (ratio beyond
  a predeclared factor), the run is flagged `contended` in raw data — kept,
  flagged, and the summary notes the count. Flagging never deletes.
- Peak RSS (`ru_maxrss`) is recorded per run as a secondary metric. It is
  reported, not gated, until the user sets a memory gate.
- Process start-up cost is included (spawn to exit), identically for all
  languages, because users pay it. Calibration (§5.3) keeps runs long
  enough that start-up is a small, disclosed fraction; the summary states
  the target band so readers can judge.
- Compile-time measurement uses the same CPU-time method around the whole
  compiler invocation, including any subprocesses the compiler spawns
  (assembler/linker), via `RUSAGE_CHILDREN` delta. If Pirbaba's pipeline
  shells out to `as`/`ld`, that time is Pirbaba's compile time. Go's
  compile time likewise includes everything `go build` spawns.

### 5.2 Interleaving (the core anti-noise rule)

Runs of different variants are **interleaved in blocks**, never grouped:
not "all Pirbaba runs, then all gcc runs". Machine state (thermal, turbo,
background load, cache) drifts over minutes; grouping confounds variant
with time-of-measurement, interleaving spreads drift evenly.

- One **round** = one measured run of every variant of one benchmark.
- Within each round, variant order rotates (round-robin) or is shuffled
  with a recorded seed. Rotation is the default because it is deterministic
  and auditable; the starting offset advances each round so no variant is
  always first (warmest cache) or always last.
- ABBA pattern is the two-variant special case of rotation and is acceptable
  when only Pirbaba vs one reference is run.
- Rounds for different benchmarks may also interleave, but per-benchmark
  rounds are the minimum requirement.
- The exact schedule (order of every run) is written into the raw file, so
  any drift pattern is visible after the fact.
- Compile-time runs interleave the same way: Pirbaba compile, Go compile,
  gcc compile, repeat — never all Pirbaba compiles first.

### 5.3 Calibration

- Before measured rounds, each benchmark runs a short calibration: increase
  input size until a single run's CPU time enters a target band. Proposed
  band: roughly 0.2 s to 2 s per run — long enough that timer resolution
  and start-up are minor, short enough that the full suite finishes in
  minutes. The band is a design parameter to ratify, not a measurement.
- Calibration runs are labelled `phase=calibration` in raw data and never
  enter statistics.
- The calibrated size is then fixed for all variants and all measured
  rounds of that benchmark in that session. Re-calibrating mid-suite is
  forbidden; if a variant is so slow it exceeds a predeclared per-run
  timeout, that run records `timeout` as its result (a FAIL for that
  variant, printed), it does not trigger a resize.

### 5.4 Warmups, repetitions, timeouts

- Warmup: at least one unmeasured run per variant per benchmark (page
  cache, dynamic linker, CPU frequency ramp), labelled `phase=warmup`,
  excluded from statistics by this predeclared rule. Warmup count is fixed
  before the run and printed in the summary.
- Repetitions: a predeclared minimum number of measured rounds per
  benchmark (proposed minimum: 9 rounds, odd so the median is an observed
  run; more if spread demands it, §6.3). The count is chosen before the
  run, printed in the summary, and identical for every variant.
- Adaptive extension is allowed only by a predeclared rule (e.g. "if IQR /
  median exceeds the spread threshold, add rounds up to a stated cap, for
  all variants equally"). Extending only the losing variant, or stopping
  early because the current median looks good, is forbidden.
- Per-run timeout and total-suite timeout are predeclared. A timeout is a
  recorded result, not a harness hang.

### 5.5 Machine-state controls (record, don't pretend)

- Pin to one CPU where permitted (`taskset`) for single-threaded runs, and
  record whether pinning succeeded. If pinning is unavailable, record that;
  do not silently run unpinned and claim pinned conditions.
- Record CPU governor and turbo/boost state if readable without root;
  record load average at suite start and end. The harness never requires
  root and never changes machine settings.
- Run on an otherwise idle machine as a matter of procedure; if load
  average shows contention, the summary carries that fact and the
  `contended` flags (§5.1) show its effect.
- Same filesystem and directory class for all variants' binaries and temp
  files; compile outputs never overwrite a running binary.

### 5.6 Compile-time specifics (vs Go)

Two distinct compile scenarios, always reported separately, never averaged:

1. **Cold build.** Fresh output directory; for Go, a fresh `GOCACHE`
   (empty cache directory) so standard-library compilation is included the
   way a first build on a new machine pays it; for Pirbaba and gcc, no
   pre-existing objects. This is the headline compile comparison because
   it cannot hide work in a cache.
2. **Warm/incremental build.** Rebuild after touching one source file, with
   caches as the tools normally keep them. Reported second, labelled with
   exactly what was cached. If Pirbaba has no incremental mode, its warm
   number is its cold number and the summary says so plainly.

Additional rules:

- `CGO_ENABLED`, `GOFLAGS`, `GOCACHE`, and any Pirbaba/gcc environment that
  affects compilation are set explicitly by the harness and recorded.
  Ambient environment must not change results between sessions.
- No network during builds (`GOFLAGS=-mod=mod` style fetching is out;
  module downloads, if any, happen in a separate untimed setup step and
  are disclosed). A build that reaches the network is invalid.
- Source size (lines and bytes) of each language's version is recorded, so
  compile time can be read against input size. Normalising to "time per
  line" is allowed as a secondary column, never as the headline: users
  wait for whole builds.
- The compile corpus includes at least one program large enough that
  compiler start-up does not dominate; if the whole corpus is tiny, the
  summary must say compile results are start-up-dominated and inconclusive
  for large programs.

## 6. Statistics

### 6.1 Per-variant summary

For each benchmark × variant, over measured runs only:

- `n` (count), median CPU time (headline), min, max, first and third
  quartiles, IQR, and MAD (median absolute deviation). Same for wall time
  in raw data; summary shows CPU headline with wall median alongside.
- Peak RSS: median across runs.

### 6.2 Ratios and geomean

- Per benchmark: `ratio_o2 = pirbaba_median / gcc_o2_median`;
  `ratio_o0 = pirbaba_median / gcc_o0_median`. Ratio < 1 means Pirbaba
  faster; > 1 means slower. The direction convention is printed in every
  summary so nobody has to guess.
- Suite figure: geometric mean of per-benchmark ratios,
  `exp(mean(ln(ratio_i)))`, computed separately for `-O2` and `-O0`.
  Benchmarks with FAIL/timeout/build-failure are excluded from the geomean
  by predeclared rule and listed by name next to it: "geomean over k of N
  benchmarks; excluded: …". A geomean over a silently reduced set is a
  false claim.
- Compile ratios analogously: `pirbaba_compile_median / go_compile_median`
  per corpus program, geomean across corpus, cold and warm separately.

### 6.3 Spread and inconclusive verdicts

- Spread metric: `IQR / median` per variant. Proposed threshold: if any
  variant in a benchmark exceeds 0.10 (10%) after the predeclared maximum
  rounds, that benchmark's verdict is **inconclusive** — medians still
  printed, no winner declared, ratio shown with an `~` and excluded from
  any "wins/losses" count. Threshold is a design parameter to ratify.
- Win/loss counting, if shown at all, counts only conclusive benchmarks
  and prints the inconclusive count beside it.

### 6.4 What is not computed

- No p-values or significance theatre on tiny samples. Median + IQR + n +
  raw data is the honest package at this scale.
- No trimmed means, no outlier-removed medians. The median already resists
  outliers; removing them anyway would be double-dipping.

## 7. Raw data and summary format

### 7.1 Raw records (JSONL, append-only)

One JSON object per run, fields at minimum:

```text
session_id, timestamp, git_commit_pirbaba, git_commit_bench,
benchmark, variant (pirbaba|gcc-o2|gcc-o0|go-build|...),
phase (calibration|warmup|measured|compile-cold|compile-warm),
round, position_in_round, input_size, command_line (verbatim),
exit_status, checksum, checksum_expected, verdict (ok|fail|timeout|build-fail),
cpu_user_s, cpu_sys_s, cpu_total_s, wall_s, peak_rss_kb,
flags (contended, pinned, ...)
```

Plus one session header record: machine, CPU, kernel, compiler versions,
governor/turbo if readable, load average, schedule seed, warmup count,
round count, target band, environment variables set by the harness.

Schema is versioned (`schema: 1`); the reporter rejects unknown schema
versions rather than guessing.

### 7.2 Summary (generated Markdown)

Sections, in order:

1. Header: date, session id, raw file path + SHA-256, git commits,
   environment block (§2 rule 6).
2. Correctness: checksum/build FAILs listed first, before any speed table.
   If there are none, it says "no correctness failures" explicitly.
3. Runtime table: per benchmark — Pirbaba median, gcc -O2 median, gcc -O0
   median, ratio_o2, ratio_o0, spread flags, n. Sorted by name.
4. Geomeans: vs -O2 and vs -O0, with included/excluded benchmark lists.
5. Compile table: per corpus program — Pirbaba cold, Go cold, ratio;
   Pirbaba warm, Go warm, ratio; source sizes. Geomeans per scenario.
6. Safety gate result (§8.3): pass/fail per check, before the verdict.
7. Verdict against proposed gates (§9), worded as proposed until ratified.
8. Notes: equivalence notes from the manifest, contention flags, anything
   inconclusive and why.

The reporter generates every number in sections 3–7 from raw data. A human
may append interpretation below a clearly marked line; interpretation may
not alter generated sections.

## 8. Criteria: C, Go, Rust

### 8.1 C criterion (runtime speed)

- Primary: suite geomean ratio vs `gcc -O2` (§6.2), with the full
  per-benchmark table. No single benchmark, however flattering, substitutes.
- Floor: suite geomean ratio vs `gcc -O0` must be < 1. Losing to
  unoptimised C means the optimiser/codegen is broken regardless of the
  -O2 figure; the summary must say so in those words.
- Per-benchmark guardrail (proposed): no individual conclusive benchmark
  slower than a stated multiple of gcc -O2 without a written explanation
  in the summary (known missing optimisation, declared library difference).
  The multiple is a gate parameter for the user to set (§9).

### 8.2 Go criterion (compile speed)

- Primary: cold-build geomean ratio vs `go build` (§5.6), full table.
- Secondary: warm/incremental ratio, labelled with cache state.
- A compile-time win obtained by doing less checking is invalid if the
  safety gate (§8.3) fails in the same session: speed bought by skipping
  borrow/bounds checks is reported as a safety failure, not a compile win.

### 8.3 Rust criterion (memory safety gate)

Pass/fail, evaluated every session, printed before any verdict:

1. All benchmark programs compile without `unsafe` unless the manifest
   declares it for that benchmark, with a written justification. Undeclared
   `unsafe` in a benchmark source = gate FAIL.
2. Safety test suite passes: use-after-free, double-free, out-of-bounds
   read/write, null dereference, data-race (when concurrency exists), and
   integer-overflow-into-index cases are each rejected at compile time or
   trapped at runtime, per the language spec — never silently executed.
   The exact case list lives with the safety suite; the harness runs it and
   records per-case results.
3. Bounds checks are present in the timed code paths (the data-structure
   and text benchmarks exercise them). A compiler flag that disables bounds
   checks produces a separate, labelled variant column; its numbers never
   enter the headline geomean.
4. No benchmark crashes, corrupts its checksum, or leaks in a way that
   grows across rounds (peak RSS trend across rounds is recorded; growth
   is flagged for investigation, not auto-failed, until a leak gate is
   ratified).

If the safety gate FAILs, runtime and compile numbers are still printed
(transparency) but the verdict line reads "INVALID — safety gate failed;
speed numbers do not count toward Charter claims."

## 9. Proposed gates (awaiting user ratification)

These are proposals for the user to accept, tighten, or reject. Until then
every verdict is "against proposed gate". They are targets, not results,
and no current Pirbaba performance is implied by them.

| Gate | Proposed threshold | Meaning |
|---|---|---|
| Runtime vs gcc -O2 | geomean ratio ≤ 1.10 to claim "near C"; ≤ 1.00 to claim "as fast as C" | Charter wording unlocks only at ≤ 1.00 |
| Runtime vs gcc -O0 | geomean ratio < 1.00, mandatory | Losing = broken codegen, stated plainly |
| Per-benchmark guardrail | no conclusive benchmark > 2.00× gcc -O2 unexplained | Forces explanation, not silence |
| Compile vs Go (cold) | geomean ratio ≤ 1.00 to claim "compiles as fast as Go"; ≤ 1.50 "near Go" | Same wording discipline as C |
| Compile vs Go (warm) | reported, no gate until incremental exists | Avoids gating on a missing feature |
| Safety gate | all §8.3 checks pass | Binary; no partial credit |
| Spread | IQR/median ≤ 0.10 per variant | Above = inconclusive, not a win/loss |

Gate changes apply prospectively only. Tightening or loosening a gate after
seeing results, then re-judging those same results, is forbidden; the new
gate judges the next session.

## 10. Harness self-tests (test the measurer)

The harness is code and can lie by bug. Before its first real session, and
in CI thereafter, these tests must pass. Fixture values in unit tests are
synthetic test inputs, clearly labelled, never presented as benchmark
results.

1. **Stats unit tests.** Median/quartile/MAD/geomean over small synthetic
   arrays with hand-computed expected values, including even/odd n, ties,
   and a single-element case. Geomean of ratios verified against manual
   calculation.
2. **Schedule test.** For a given seed and variant set, the generated
   schedule contains each variant exactly once per round, rotation offsets
   advance as specified, and no variant occupies the same position in every
   round (for ≥ 2 variants and ≥ 2 rounds).
3. **Checksum gate test.** A fixture program that prints a wrong checksum
   is recorded FAIL, excluded from ratios, and listed in the summary's
   correctness section; the harness exits non-zero.
4. **Timeout test.** A fixture program that sleeps past the per-run timeout
   is recorded `timeout`, the suite completes, and no process is left
   running.
5. **CPU-vs-wall test.** A fixture that sleeps (wall ≫ CPU) and a fixture
   that busy-loops (CPU ≈ wall) are distinguished correctly by the recorded
   fields, within generous tolerances — the test asserts ordering and
   rough magnitude, never exact durations.
6. **Build-failure test.** A fixture with a syntax error records
   `build-fail` for that variant, other variants still run, summary shows
   the failure, geomean lists the exclusion.
7. **Interleaving integration test.** A dry-run mode prints the schedule
   without executing; a test asserts variants alternate rather than group.
8. **Reporter integrity test.** Given a fixed synthetic raw file, the
   generated summary's numbers match hand-computed values, the raw-file
   hash in the header matches the file, and a tampered raw file (hash
   mismatch) is rejected.
9. **No-deletion test.** Raw file line count equals
   calibration + warmup + measured + compile records the schedule promised;
   flagged/contended runs are present, not dropped.
10. **Environment capture test.** Session header contains every §7.1 field
    or an explicit `unavailable` marker; missing fields fail the test
    rather than passing silently.

## 11. Acceptance criteria for this design's implementation

A later implementation slice is accepted only when all of these hold:

- [ ] Harness runs the full suite end-to-end on the target machine with no
      manual steps, no network, and no root.
- [ ] All §10 self-tests pass, and their output is shown, not summarised
      from memory.
- [ ] One real session produces: raw JSONL + generated summary, hash
      matching, environment block complete, correctness section present.
- [ ] Interleaving is visible in the raw schedule (variants alternate;
      positions rotate).
- [ ] Median, ratios, and geomeans in the summary reproduce exactly from
      the raw file by an independent recomputation (a second small script
      or manual spot-check of at least two benchmarks).
- [ ] A deliberately broken benchmark (wrong checksum) and a deliberately
      uncompilable variant are each shown to be reported as FAIL with the
      suite completing — demonstrated, then removed.
- [ ] Safety gate (§8.3) runs in the same session and its result prints
      before the verdict; a forced safety failure flips the verdict to
      INVALID in a demonstration run.
- [ ] Compile cold vs warm are separate tables; Go cache state and
      environment are recorded; Pirbaba subprocess (as/ld) time is included.
- [ ] No measured number appears anywhere (docs, commit messages, chat)
      that is not in a generated summary citing its raw file and hash.
- [ ] Proposed gates (§9) are either ratified by the user or summaries
      continue to say "against proposed gate".

## 12. Threats to validity and mitigations

| Threat | Mitigation in this design |
|---|---|
| Thermal/turbo drift over the session | Interleaved rounds (§5.2); CPU time primary (§5.1) |
| Background load | CPU time, contention flags, load recorded (§5.1, §5.5) |
| Dead-code elimination of the work | Checksum depends on all results (§3.1) |
| Unequal algorithms or library help | Equivalence rules + manifest declarations (§3.2) |
| Cache-warm compile hiding work | Cold build is headline; cache state recorded (§5.6) |
| Cherry-picked runs or sessions | All runs kept; re-runs append, never replace (§2) |
| Start-up cost dominating tiny runs | Calibration band; disclosed (§5.3) |
| Bounds checks quietly disabled for speed | Separate labelled variant; safety gate (§8.3) |
| Compiler recognising benchmark shapes | General-optimisation rule + disclosure (§2 rule 8) |
| Harness bug flattering Pirbaba | Self-tests incl. reporter integrity (§10); independent recomputation (§11) |
| Comparing across machines/sessions | Forbidden; environment block mandatory (§1.2, §2) |

## 13. Open questions for the user

1. Ratify or adjust the proposed gates in §9 (especially: "as fast as C"
   at geomean ≤ 1.00, "near C" at ≤ 1.10; compile wording thresholds).
2. Calibration band and minimum rounds (§5.3–5.4): accept the proposed
   band/count, or trade suite duration for tighter spread?
3. First suite membership: accept the §3.1 categories, and which concrete
   benchmarks first — smallest set that still covers integer, FP, memory,
   and text?
4. Should a labelled Go-runtime and/or rustc-compile context column exist
   from the start, or stay out until the three Charter comparisons are
   solid?
5. Where do raw results live long-term: committed under `bench/results/`,
   or kept out of git with only summaries committed? (Raw files are the
   evidence; summaries without them are claims.)

## 14. Summary of the contract

Measure Pirbaba against `gcc -O2` for runtime, `gcc -O0` as the floor,
and `go build` for compile time; gate everything on Rust-grade memory
safety. Interleave variants round by round, time CPU not just wall clock,
headline the median, combine ratios by geomean, print losses beside wins,
keep every run, and let no number exist without raw data behind it. Until
a session under this harness produces that data, Pirbaba's speed is
unmeasured — and this document claims nothing else.
