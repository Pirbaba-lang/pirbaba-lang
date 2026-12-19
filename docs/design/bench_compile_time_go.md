# 74 — Compile-Time Benchmark vs Go (v2)

Status: **spec / design / test plan only.** No compiler, harness, or corpus
exists yet in this repo, and **no benchmark has been run**. This document
contains no measured numbers. Every numeric value below is either
(a) a definition, (b) a proposed acceptance threshold to be ratified, or
(c) a `TBD — measure` placeholder. Nothing here may be quoted as a result.

Charter anchors (`CHARTER.md`): §4 "Compile fast as Go — measured compile
time every step"; §2 "Fast as C — measured vs gcc -O2 … no claim without
numbers"; §3 "Memory-safe as Rust"; §1 trilingual 1:1:1; §6 "Accurate over
volume."

---

## 1. Purpose and non-goals

### 1.1 Purpose

Define, before any implementation, how Pirbaba will prove or refute the
claim "compiles as fast as Go" — so that later numbers are comparable,
reproducible, and impossible to cherry-pick. Specifically, specify:

1. Cold, warm, no-op, and incremental compile-time scenarios.
2. Throughput in source lines/sec (and tokens/sec) under a fixed counting rule.
3. Build-cache behaviour: what is cached, keyed how, invalidated when, and
   how correctness (never a stale artifact) is proven.
4. Incremental rebuild behaviour: granularity, dependency tracking, and
   equivalence to a clean build.
5. Acceptance criteria against Go (primary), C/`gcc -O2` (secondary), and
   Rust/`rustc` (reference ceiling), per charter §§2–4.

### 1.2 Non-goals

- Runtime performance (charter §2; a separate slice). A fast compile that
  emits slow code is a failure there, not a pass here — see §9.4 for the
  joint-reporting rule that prevents trading one off against the other.
- Editor/LSP latency, except that incremental latency (§5) is its proxy.
- Cross-compilation, link-time optimisation, and profile-guided optimisation
  timings. Each may be added as a named scenario later; none is silently
  included in headline numbers.
- Absolute wall-clock targets in seconds. Hardware varies; criteria are
  **ratios against Go on the same machine, same run** (§9). Absolute numbers
  are reported for context, never gated on alone.

---

## 2. Definitions

All terms are operational: each maps to an exact harness procedure in §7.

| Term | Definition |
|---|---|
| **Cold build** | Build with (i) empty Pirbaba/Go build cache, (ii) no pre-existing output artifacts, (iii) OS page cache state declared (see §7.3 — dropped where permitted, otherwise declared warm-OS). Toolchain binaries themselves may be OS-cached; that state is recorded, not assumed. |
| **Warm build** | Identical build repeated immediately after a completed build, caches and artifacts intact, **no source change**. Measures cache-hit + no-op detection cost. Distinct from no-op below only in that warm is the generic repeat; see next row. |
| **No-op build** | Warm build where the harness additionally asserts the compiler performed no recompilation (via its own `--verbose`/stats output or artifact mtimes/hashes unchanged). A warm build that secretly recompiles everything is a no-op **failure**, however fast. |
| **Incremental build** | Build after a specified single change (§5.2 change classes) on top of a completed build, caches intact. |
| **Clean build** | Build from sources only, caches and artifacts deleted. Synonym of cold for cache purposes; "clean" is used in correctness equivalence (§5.4). |
| **Lines/sec** | `counted_source_lines / wall_seconds` for a cold build, counting rule in §6. Reported per corpus program, never as a single blended figure without the per-program table. |
| **Compile time** | Wall time of the compiler invocation(s) that turn source into the final executable, including lexing, parsing, type/borrow checking, code generation, assembling, and linking — i.e. what a user waits for. Sub-phase breakdown (§4.3) is diagnostic, not a substitute. |
| **Cache hit / miss** | Per compilation unit: artifact reused from cache without recompiling / unit recompiled. Hit rate = hits / (hits + misses). |
| **Unit** | Smallest independently cacheable/recompilable piece. Proposed: one source module (file) — to be confirmed against the module-system design; if the unit changes, this doc's scenarios still apply with the new unit substituted. |

Ambiguity rule: any report using "fast", "cold", or "incremental" without
naming the scenario ID (§5.1) and corpus ID (§3) is non-compliant.

---

## 3. Benchmark corpus

### 3.1 Principles

1. **Equivalent programs, not transliterations of convenience.** Each corpus
   program exists in Pirbaba (`.prr`), Go, C, and Rust versions implementing
   the same algorithm, same input/output behaviour, and — as far as each
   language allows — the same data structures. Differences forced by a
   language (e.g. mandatory bounds checks, ownership annotations) are
   documented per program; they are part of what is being measured, not
   edited away.
2. **Realistic shape.** Programs must exercise the expensive compiler paths:
   generics/templates if present, trait/interface resolution, borrow
   checking (Pirbaba/Rust), string handling, collections, error handling,
   and multi-module imports. A corpus of `hello world` variants measures
   process startup, not compilation.
3. **Frozen and versioned.** Corpus lives in-repo (proposed `bench/corpus/`),
   each program with a `CORPUS.md` stating purpose, line counts per language
   (§6), stdlib surface used, and equivalence notes. Changing a corpus
   program invalidates comparability with earlier runs; the change and its
   reason are recorded in the run report (§8).
4. **No generated-code padding.** Synthetic size-scaling programs (§3.3) are
   generated by a checked-in generator with a fixed seed, so size is a
   controlled variable — but they supplement, never replace, hand-written
   programs.

### 3.2 Hand-written programs (proposed set)

Sizes are targets for corpus construction, not measurements.

| ID | Program | Target size (per language) | Compiler paths stressed |
|---|---|---|---|
| C1 | `hello` + arg parsing + formatted output | ~50 lines | Startup, stdlib import floor, linking floor |
| C2 | JSON-ish parser (recursive descent) + tests-as-main | ~500 lines | Lex/parse, enums/match, error types, strings |
| C3 | HTTP-ish request router + in-memory store (no network I/O in build) | ~2,000 lines, ≥5 modules | Modules/imports, collections, generics, interfaces/traits |
| C4 | Interpreter for a small expression language (lexer, parser, evaluator, GC-free arena or ownership-managed AST) | ~5,000 lines, ≥10 modules | Deep module graph, recursion, borrow checking, codegen volume |
| C5 | Stdlib-heavy program: file I/O, sorting/searching, hashing, formatting, concurrency primitives if in language | ~1,000 lines | Stdlib surface area, instantiation cost |

### 3.3 Synthetic scaling programs

Generator emits N independent modules, each with M functions using a fixed
mix of arithmetic, branching, calls, and collection use, plus one `main`
importing all modules. Proposed grid: total counted lines ≈ 1k / 10k /
100k, module counts ≈ 1 / 10 / 100 at fixed total size (separates per-module
overhead from per-line cost). Same generator parameters for all four
languages; generated sources are checked in or regenerated deterministically
and hash-verified before timing.

### 3.4 Trilingual corpus requirement (charter §1)

Each Pirbaba corpus program is maintained in all three surface forms —
English, Bangla script, Banglish — mechanically derived where possible,
hand-checked where not. Compile time is measured for **each** form
separately (scenario T, §5.1). Rationale: lexer cost, identifier byte length,
and keyword-table lookup differ by script; a claim proven only in English
does not satisfy charter §1. Acceptance: §9.5.

### 3.5 Stdlib accounting

Importing a stdlib module must not be free in one language and charged in
another without disclosure. Rules:

- Record exactly which stdlib modules each version imports.
- If a toolchain pre-compiles its stdlib and Pirbaba does not (or vice
  versa), that is reported as a design fact alongside the numbers, and the
  cold scenario (§5.1 S1) is run both with caches empty (stdlib compile
  charged if the toolchain charges it) and, as a diagnostic only, with
  stdlib prebuilt. Headline comparison uses the as-shipped user experience:
  what a user with a fresh install waits for.
- C1 exists precisely to expose this floor; it is reported, not hidden by
  averaging into larger programs.

---

## 4. Metrics

### 4.1 Primary metrics (gated, §9)

Per (corpus program × scenario × language):

1. **Wall time** of full build to executable (seconds, median of repetitions,
   §7.4).
2. **Ratio to Go**: `pirbaba_median / go_median` for the same program and
   scenario, same machine, same session.
3. **Lines/sec** (cold scenario only, §6).
4. **No-op wall time** and **incremental wall time** per change class (§5.2).
5. **Cache hit rate** and **cache size on disk** after cold build.

### 4.2 Secondary metrics (reported, not gated initially)

- Peak RSS of the compiler process tree.
- CPU time (user + sys) vs wall time — exposes parallelism differences.
- Output executable size.
- Compiler binary size and startup time (`--version` invocation), since the
  bootstrap seed is assembly-written (charter §5) and startup is part of C1.
- Cache lookup overhead: no-op time minus process-startup floor.

### 4.3 Phase breakdown (diagnostic)

Where the compiler can emit it (proposed `--time-passes` or equivalent):
lex, parse, resolve, type-check, borrow-check, codegen, assemble, link.
Purpose: locate regressions and prove no phase is being skipped to win
(e.g. borrow checking must appear and scale with program size; a phase at
~zero on C4 is a red flag, not a triumph). Phase times need not sum exactly
to wall time (parallelism, I/O); the discrepancy is reported.

### 4.4 Geomean

Following charter §2's geomean convention: headline ratio = geometric mean
of per-program Pirbaba/Go ratios within a scenario, always published with
the full per-program table and the worst-case (max) ratio. Geomean alone is
never sufficient for a pass (§9.1).

---

## 5. Scenarios

### 5.1 Scenario list

| ID | Scenario | Procedure |
|---|---|---|
| S1 | Cold | Delete caches + artifacts; build. (§7.3 for OS cache state.) |
| S2 | Warm / no-op | Build again, no change; assert no recompilation (§2). |
| S3 | Incremental — leaf edit | Apply change class L (§5.2); build; assert only affected units recompiled. |
| S4 | Incremental — interface edit | Apply change class I; build; assert dependents recompiled, non-dependents not. |
| S5 | Incremental — comment/whitespace only | Apply class W; build. Ideal: hash-based cache treats as no-op or single-unit; result recorded either way. |
| S6 | Touch, no content change | `touch` one source file; build. A content-hash cache must no-op; an mtime cache will recompile — either behaviour is measured and disclosed, correctness (§5.4) is gated. |
| S7 | Cache-cold, artifacts present / artifacts deleted, cache warm | Two sub-cases separating cache value from artifact reuse. |
| S8 | Parallel scaling | Cold build at job counts 1 / 2 / 4 / `nproc` (where toolchain supports it); report speedup and peak RSS per job count. |
| S9 | Error-path compile | Introduce a type error in a leaf module; time to diagnostic. Fast success with slow failure is a developer-experience defect; reported, gated later once diagnostics exist in all three languages (charter §1). |
| T | Trilingual cold | S1 repeated for Bangla-script and Banglish forms of each Pirbaba corpus program (§3.4). |

Go equivalents: `go build` with `GOCACHE` pointed at a fresh directory for
S1, reused for S2–S6; `-p` flag for S8; `go vet` **excluded** (not part of
`go build`; if Pirbaba's build includes lint-like checks by default, that is
disclosed and a like-for-like note added). C: `gcc -O2` (charter §2) with
per-file object caching only if a build system provides it — plain `gcc`
has no cache, so C participates in S1/S8-style comparisons and is marked
`n/a (no cache)` for S2–S7 rather than scored zero. Rust: `rustc` /
`cargo build` with fresh `CARGO_TARGET_DIR` for S1; incremental compilation
state (`CARGO_INCREMENTAL`) explicitly set and recorded per scenario, never
left at an unrecorded default.

### 5.2 Incremental change classes

Applied by scripted, checked-in patches so every run makes the identical edit:

| Class | Change | Expected recompilation |
|---|---|---|
| L (leaf body) | Change a function body in a leaf module; signature unchanged | That unit (+ relink) only |
| I (interface) | Change an exported signature in a widely-imported module | That unit + transitive dependents (+ relink) |
| W (whitespace/comment) | Comment-only edit | None, or that unit only — recorded |
| A (add module) | Add a new module + one import in `main` | New unit + `main` (+ relink) |
| D (delete/rename) | Remove an unused module and its import | `main` (+ relink); stale artifact must not be linked |
| F (flag change) | Change optimisation level / target flag, no source change | All units whose codegen depends on the flag; cache key must include flags (§10) |
| E (env/toolchain) | Compiler binary rebuilt/upgraded, sources unchanged | Cache entries from old compiler version must not be reused unless proven compatible (§10) |

### 5.3 What "only affected units" means

Asserted from compiler stats output (units compiled / units reused), not
inferred from timing. If the compiler cannot report this, adding that
reporting is a prerequisite task — timing alone cannot prove incrementality.

### 5.4 Correctness equivalence (hard gate, all scenarios)

After any warm/incremental/cached build, the produced executable must be
**behaviourally identical** to a clean build of the same sources: corpus
program's own test output (stdout + exit code on fixed inputs) must match.
Bit-identical artifacts are preferred and reported when achieved, but
behavioural identity is the gate (timestamps/paths may legitimately differ).
Any mismatch = benchmark run invalid + cache/incremental bug filed; speed
numbers from that run are discarded, not published.

---

## 6. Lines/sec counting rule

1. Counted lines = non-blank, non-comment-only source lines in the corpus
   program's own sources. Stdlib lines are **excluded** from the numerator
   and disclosed separately (§3.5) — otherwise importing a huge stdlib
   inflates throughput.
2. Generated synthetic sources count by the same rule, computed by the
   generator and verified by an independent counter in the harness.
3. The counter is a checked-in tool with its own tests (§11); its version is
   recorded in every report. Hand-counted numbers are not accepted.
4. Report lines/sec **and** tokens/sec (lexer token count / wall time) where
   available: lines are formatting-sensitive (a minified program would game
   lines/sec), tokens are not. Corpus formatting is fixed by `CORPUS.md`
   style rules to keep lines meaningful.
5. Trilingual forms: counted lines must be equal across English / Bangla /
   Banglish forms of the same program (1:1:1, charter §1); if they are not,
   that is a corpus bug to fix before timing, and tokens/sec becomes the
   primary throughput metric for scenario T until fixed.
6. Lines/sec is only quoted for cold builds (S1/T). Warm/incremental
   throughput is meaningless (denominator is cache lookup) and must not be
   marketed as compile throughput.

---

## 7. Harness design

### 7.1 Shape

A single checked-in harness (proposed `bench/compile_time/`) that:

- Verifies corpus hashes and toolchain versions before timing anything.
- Runs scenarios as data (program × scenario × language × repetitions),
  not as hand-typed shell commands, so runs are reproducible from the
  report alone.
- Emits one machine-readable result file (JSON) per run plus a human
  summary (§8). Raw per-repetition timings are kept, not just medians.
- Refuses to run (exit non-zero, no results file) if preconditions fail:
  dirty corpus, unknown compiler version, insufficient disk for caches,
  another benchmark process detected. A partial run is labelled partial.

### 7.2 Timing method

- Wall time via monotonic clock around the full process tree; CPU time and
  peak RSS via OS accounting (`/usr/bin/time -v` equivalent or `wait4`
  rusage), recorded per repetition.
- Harness overhead measured (timing a no-op command) and reported; if
  overhead is not negligible relative to C1, C1 results carry that caveat.
- No timing inside the compiler is used for headline numbers (self-reported
  times exclude startup/link and are gameable); §4.3 phases are diagnostic.

### 7.3 Environment capture and control

Recorded in every report: CPU model + core count, RAM, storage type,
OS/kernel, filesystem, toolchain versions (Pirbaba commit, `go version`,
`gcc --version`, `rustc --version`), relevant env vars (`GOCACHE`,
`GOFLAGS`, `CARGO_INCREMENTAL`, Pirbaba cache dir), job/parallelism settings,
and whether OS page cache was dropped for S1 (requires privileges; if not
dropped, S1 is labelled "cold-cache, warm-OS" — never just "cold").
Controlled: machine otherwise idle (load average recorded before/after),
same working directory filesystem for all languages, caches on same device,
no network access during builds (module downloads pre-fetched or vendored;
a build that hits the network invalidates the run).

### 7.4 Repetitions and statistics

- Minimum 5 repetitions per cell for S1–S6 (more for C1-scale programs
  where times are short; proposed ≥10), interleaved across languages
  (Pirbaba, Go, C, Rust round-robin) so thermal/load drift hits all equally.
- Report median, min, max, and interquartile range. Median is the gated
  statistic; min is reported because it approximates unloaded-machine time,
  but gating on min alone is prohibited (it rewards lucky runs).
- Outlier rule fixed in advance: repetitions are never silently dropped.
  A repetition may be excluded only for a recorded external cause (e.g.
  load spike in the environment log), and exclusions are listed in the
  report.
- Ratio confidence: if Pirbaba and Go IQRs overlap heavily at ratio ≈ 1,
  the verdict is "indistinguishable at this repetition count", not a win
  for either side; increase repetitions before claiming parity or victory.

### 7.5 Fairness rules

1. Same optimisation intent: Pirbaba's default release build vs Go default
   vs `gcc -O2` vs `rustc -O` (cargo `--release`). Debug/dev builds may be
   benchmarked as an additional named configuration, never mixed into
   release comparisons.
2. Same output kind: native executable for the host, statically/dynamically
   linked as each toolchain defaults, with linkage recorded. Forcing one
   toolchain into a non-default mode to match another requires a written
   justification in the report.
3. No benchmark-specific compiler flags. If a flag is needed for a fair
   comparison, it must be a flag a real user could set, and it is recorded.
4. Warm-up: the first-ever invocation of each toolchain in a session is a
   discarded warm-up (still logged), so one-time OS/toolchain setup does
   not pollute S1 — but S1's cache deletion still applies to timed reps.

---

## 8. Reporting format

One report per run, checked in or attached to the change that claims a
result. Template (all values `TBD — measure` until a real run exists):

```
Run ID / date / machine / OS / CPU / RAM / storage:
Toolchains: pirbaba <commit> | go <version> | gcc <version> | rustc <version>
Corpus version / hash:        Harness version:      Line-counter version:
OS page cache for S1: dropped | warm (declared)
Load average before/after:    Excluded repetitions (with cause): none | list

Scenario S1 (cold) — median wall s [IQR], ratio vs Go
Program | counted lines | Pirbaba | Go | gcc -O2 | rustc | P/Go | lines/s (P) | lines/s (Go)
C1..C5, synthetic…   (all TBD — measure)
Geomean P/Go: TBD   Worst-case P/Go: TBD

Scenario S2 (no-op) / S3–S6 (incremental, per change class): same shape,
plus units compiled / reused and cache hit rate.
Scenario T (trilingual S1): English | Bangla | Banglish medians + ratios.
Correctness equivalence (§5.4): pass/fail per scenario.
Cache size after S1: TBD   Peak RSS: TBD   Executable sizes: TBD
Verdict vs §9 criteria: pass/fail per criterion, with the numbers relied on.
```

A claim in a commit message, README, or release note must cite a run ID
whose report contains the supporting table. "Compiles as fast as Go"
without a run ID violates charter §2's no-claim-without-numbers rule,
applied to §4.

---

## 9. Acceptance criteria

Thresholds below are **proposed** and require ratification before they gate
anything; until ratified they are the design target. All ratios are
Pirbaba median / comparator median, same run (§7). "Pass" requires every
applicable criterion, not a majority.

### 9.1 Vs Go — primary (charter §4)

| # | Criterion | Proposed threshold |
|---|---|---|
| G1 | Cold build (S1), geomean ratio across C2–C5 + synthetic 10k | ≤ 1.0 (parity); ≤ 1.25 acceptable only as a labelled interim milestone with a dated plan to reach 1.0 |
| G2 | Cold build (S1), worst single program ratio | ≤ 1.5 (no pathological program hidden by geomean) |
| G3 | No-op build (S2) ratio, and absolute behaviour | ≤ 1.0 ratio **and** zero units recompiled (§5.3) |
| G4 | Incremental leaf edit (S3/L) ratio | ≤ 1.0, with only affected units recompiled |
| G5 | Incremental interface edit (S4/I) ratio | ≤ 1.25 (dependency fan-out may legitimately differ; recompiled set must still be exactly the dependents) |
| G6 | Lines/sec (S1), geomean vs Go | ≥ 1.0× Go (equivalent to G1 given equal counted lines; both reported as a cross-check on the counter) |
| G7 | Cache correctness | §5.4 equivalence passes in 100% of scenarios; any failure overrides all speed passes |
| G8 | Parallel scaling (S8) | Speedup at `nproc` jobs ≥ Go's speedup × 0.8, peak RSS reported (no silent memory blow-up to buy speed) |

C1 (startup floor) is reported but excluded from G1's geomean: at ~50 lines
the ratio measures process startup and stdlib floor (§3.5), and including it
would let startup tuning masquerade as compile throughput. It has its own
proposed bound: C1 cold ratio ≤ 2.0, tightening once the stdlib-prebuild
question (§3.5) is decided.

### 9.2 Vs C / `gcc -O2` — secondary (charter §2)

Compile time vs C is context, not the charter claim (C's claim is runtime).
Criteria: report S1 ratio vs `gcc -O2` per program; proposed bound
geomean ≤ 1.0 is **not** required — instead, any program where Pirbaba cold
compile is slower than `gcc -O2` by > 2× must carry a written explanation
(e.g. borrow checking, generics instantiation) in the report. This prevents
quietly becoming a slow compiler while only watching Go.

### 9.3 Vs Rust / `rustc` — reference ceiling (charter §3)

Rust is the safety peer, not the speed target: Pirbaba claims Rust-class
safety (ownership/borrow) at Go-class compile speed, so Rust numbers exist
to show the cost of safety in an existing implementation and to catch
"we skipped the borrow checker" cheating. Criteria: report S1/S3 ratios vs
Rust; expected (not gated) Pirbaba < Rust on cold builds. If Pirbaba is
ever **slower** than Rust on a corpus program, that is a defect to explain
in the report regardless of the Go verdict. Conversely, a large Pirbaba
advantage over Rust triggers the §4.3 phase audit: borrow-check phase time
must be present and scaling.

### 9.4 Joint rule with runtime performance

Compile-time results are published alongside the runtime benchmark
(charter §2, `gcc -O2` geomean) for the same corpus programs. A change that
improves compile ratio by degrading runtime geomean (or vice versa) must
state both deltas; neither benchmark may be reported alone to claim a win.

### 9.5 Trilingual criterion (charter §1)

Scenario T: Bangla-script and Banglish cold medians each within ratio
≤ 1.10 of the English form of the same program (proposed). A larger gap is
a lexer/keyword-table defect to fix, not an accepted cost of trilingualism,
and blocks any "compile fast as Go" claim for the affected form.

### 9.6 Regression policy

- Once a baseline run is ratified, CI (or the local equivalent per project
  rules) runs a reduced suite (C2 + C3, S1/S2/S3) per change; a median
  regression > 10% on any gated cell, confirmed by a re-run, blocks merge
  until explained or fixed. The 10% figure is proposed and must be
  calibrated against measured run-to-run variance (§7.4) before enforcing —
  gating inside the noise floor trains people to ignore the gate.
- Baseline updates require a new full report (§8) and a stated reason;
  silently re-baselining to absorb a regression is prohibited.

---

## 10. Cache design requirements (spec, not implementation)

The benchmark assumes a build cache with these properties; if the compiler
design chooses otherwise, this section is revised first and scenarios
re-derived — numbers are never compared across different cache semantics
without disclosure.

1. **Key completeness.** Cache key includes: source content hash (not mtime
   alone), compiler version/build ID, target, optimisation level and all
   codegen-affecting flags, and hashes/versions of imported units'
   interfaces. Missing any of these is a correctness bug class (§5.2 F/E
   exist to catch it).
2. **Content-addressed.** Identical inputs → identical key → reuse across
   directories/checkouts on the same machine. Path-dependent keys must be
   disclosed (they degrade S7 and real-world hit rates).
3. **Bounded and inspectable.** Configurable size cap with eviction policy
   stated; a command to report cache size, hit/miss counts, and to clear
   it. Benchmark reports cache size after S1 (§4.1) so speed bought with
   unbounded disk is visible.
4. **Corruption-safe.** A truncated/corrupt cache entry is detected
   (checksum) and treated as a miss, never linked. Tested in §11.
5. **Concurrent-safe.** Parallel builds (S8) and two simultaneous compiler
   invocations must not corrupt the cache or each other's outputs; locking
   or atomic-rename strategy stated in the implementation doc.
6. **No network, no telemetry** in cache lookup. Lookup cost is part of S2;
   anything that phones home invalidates both timing and trust.

Incremental design requirements, likewise: dependency graph derived from
actual imports (not directory scans), interface hashes so body-only edits
(class L) do not cascade, and a `--verbose`-style report of units
compiled/reused with reasons (changed / dependent-changed / flag-changed /
cache-miss). Reason reporting is what makes §5.3 assertable.

---

## 11. Test plan

### 11.1 Harness self-tests (before trusting any number)

- Timing sanity: harness timing of a known sleep workload returns that
  duration within tolerance; overhead measurement (§7.2) is non-negative
  and small.
- Line counter: unit tests on fixtures covering blank lines, comment-only
  lines, block comments, strings containing comment markers, and all three
  scripts; counter agrees with generator counts on synthetic corpus (§6.2).
- Scenario mechanics: S1 actually empties caches (assert cache dir empty
  before, populated after); S2 asserts zero recompilation via stats, and
  the test fails if stats output is absent rather than passing vacuously.
- Report generation: a dry run with stub toolchains produces a complete
  §8 report with every field present (values may be stubbed, structure may
  not).

### 11.2 Cache / incremental correctness tests

Each maps to a §5.2 class and ends with §5.4 equivalence vs clean build:

- L, I, W, A, D, F, E change classes, each on C3 (multi-module) minimum.
- Touch-without-change (S6) and change-without-mtime-change (edit file,
  restore original mtime) — the second must still recompile; an mtime-only
  cache fails this by design and that failure must be a known, documented
  limitation if shipped.
- Corrupt one cache entry (truncate / flip bytes): build must detect,
  recompile that unit, and produce a correct executable.
- Kill compiler mid-build (`SIGKILL` during codegen): next build must
  succeed and be correct; no partial artifact may be treated as fresh.
- Two concurrent builds of the same program sharing one cache: both
  succeed, both executables correct.
- Cache eviction under a tiny size cap: builds remain correct, hit rate
  degrades gracefully, no crash.
- Rename/move project directory: correctness holds; hit-rate change (if
  keys are path-dependent, §10.2) is measured and disclosed.

### 11.3 Benchmark-validity tests

- Equivalence of corpus versions: each language version of C1–C5 produces
  identical stdout/exit code on the fixed input set (run once per corpus
  change, not per timing repetition).
- Determinism: two consecutive clean builds produce behaviourally identical
  executables (§5.4); bit-identity reported.
- Error-path scenario S9 produces a diagnostic (not a crash/hang) in all
  three Pirbaba surface forms before its timing is quoted.

### 11.4 Acceptance test (the gate itself)

A run is an acceptance run iff: corpus + harness versions pinned, §7.3
environment fully recorded, §7.4 repetitions met, §5.4 passes everywhere,
and the §8 report is complete. The verdict is then mechanical against §9:
list each criterion G1–G8, §9.2, §9.3, §9.5 with pass/fail and the exact
medians/ratios relied on. No criterion may be waived inside the report;
waivers are separate, dated decisions referencing the run ID.

---

## 12. Threats to validity

| Threat | Mitigation in this spec |
|---|---|
| Cherry-picked programs | Frozen corpus (§3.1.3), worst-case ratio gated (G2), corpus changes disclosed |
| Skipping safety checks to compile fast | Phase audit (§4.3), Rust comparison (§9.3), runtime joint rule (§9.4) |
| Cache hiding recompilation cost in "cold" numbers | S1 empties caches; S7 separates cache vs artifact value; cache size reported |
| Stdlib prebuild asymmetry | §3.5 disclosure + C1 floor + as-shipped headline rule |
| Lines/sec gaming via formatting | Fixed style, tokens/sec cross-check (§6.4), equal trilingual line counts (§6.5) |
| Machine noise / thermal drift | Interleaving, medians, IQR, load recording, no silent outlier drops (§7.4) |
| Parallelism buying wall time with memory | S8 reports RSS per job count; G8 bounds both speedup and disclosure |
| Comparing across cache semantics or flag sets | §10 revision rule, §7.5 fairness rules, full env capture (§7.3) |
| English-only proof | Scenario T + §9.5 gate |

---

## 13. Open questions (decide before implementation)

1. Compilation unit granularity: file/module, or finer (function-level
   incremental)? Affects §5.3 assertions and cache design (§10).
2. Is stdlib pre-compiled and shipped, compiled on first use, or compiled
   per program? Decides C1 expectations and §3.5 headline accounting.
3. Does the default build include lint/vet-style checks (cf. `go vet`
   exclusion, §5.1)? If yes, is there a `--no-lint` for like-for-like, and
   which configuration is headline?
4. Linker: system linker vs built-in? Link time can dominate incremental
   builds (S3); if system `ld` is used, its time is included (§2) and
   reported as a phase (§4.3).
5. Ratify or amend proposed thresholds: G1 interim 1.25, G2 1.5, G5 1.25,
   C1 2.0, §9.5 1.10, §9.6 10% regression bound.
6. Reference hardware for ratified baselines (user's PC vs CI runner):
   ratios travel, absolute times do not; pick one and record it (§7.3).
7. Assembly bootstrap seed (charter §5): does the seed compiler participate
   in this benchmark, or only the self-hosted compiler? Proposed: benchmark
   whichever compiler users run; during bootstrap, report seed numbers
   labelled as such and do not gate G1 on them.

---

## 14. Deliverables checklist for the implementing slice

- [ ] Corpus C1–C5 in Pirbaba (×3 surface forms), Go, C, Rust + `CORPUS.md` each
- [ ] Synthetic generator (fixed seed) + hash verification
- [ ] Line/token counter tool + unit tests (§11.1)
- [ ] Harness implementing S1–S9 + T, JSON + §8 report output
- [ ] Compiler stats output (units compiled/reused + reasons, §10) and
      phase timing (§4.3)
- [ ] Cache/incremental correctness suite (§11.2) green
- [ ] First full run report with §9 verdicts — numbers replace every
      `TBD — measure` in that report only; this spec stays number-free
