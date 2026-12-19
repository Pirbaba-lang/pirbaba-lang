# 80 — Benchmark Regression Detection (Local-First) v2

Status: **spec / design / test plan only.** No implementation, no measured
results, and no performance claim is made by this document.
Scope of this slice: performance-regression detection, noise handling,
history, and alert thresholds for Pirbaba (`.prr`), local-first.
Out of scope: writing the benchmark programs themselves, the compiler,
the runtime, and any hosted service.

Governing charter (repo `CHARTER.md`, read before writing this spec):

1. Trilingual 1:1:1 — English = Bangla script = Banglish, no subset.
2. Fast as C — measured vs `gcc -O2` every step, geomean reported,
   no claim without numbers.
3. Memory-safe as Rust — ownership/borrow, no null, bounds-checked,
   `unsafe` explicit.
4. Compile fast as Go — measured compile time every step.
5. Assembly-written bootstrap seed; self-hosting endgame.
6. Accurate over volume.

Standing Pirbaba proof order: **local builds/tests only, no CI as judge.**
Therefore "CI" in this slice's name means a repeatable local gate that
*could* be mirrored by CI later; it must never require a hosted runner,
a network, an account, or an upload to produce a verdict. If a hosted
runner is ever added, it is a mirror of the local gate, not a second,
divergent judge.

> **No fake numbers rule.** Every numeric value in this document is one
> of exactly three kinds, and is labelled as such where it appears:
> (a) a *policy default* — a proposed, tunable threshold, explicitly
> **provisional and uncalibrated** until the calibration study in §9
> runs on real hardware; (b) a *structural constant* of the design
> (e.g. an exit code, a schema version); or (c) a *synthetic test
> fixture* value, labelled synthetic, used only to test the detector's
> arithmetic. There are no benchmark results in this document because
> none have been run for this slice. Any future report that fills in
> results must carry the raw samples and environment fingerprint that
> produced them (§5, §7); a summary number without them is not evidence.

---

## 1. Goals and non-goals

### 1.1 Goals

- G1. Detect a real performance regression in (i) generated-code runtime,
  (ii) compile time, (iii) peak memory of compiler and of generated
  programs, and (iv) binary size — before it is accepted as the new
  baseline, using only the local machine.
- G2. Distinguish regression from noise with stated statistical method,
  not eyeballing a single run.
- G3. Keep an append-only, inspectable local history so any verdict can
  be re-derived from raw samples, and so slow drift (many small steps,
  each under threshold) is visible, not just single-step jumps.
- G4. Alert at thresholds that are explicit, versioned policy — never
  silently changed, never silently clamped.
- G5. Compare against C, Rust, and Go under the charter's terms (§11)
  on the same machine, same inputs, same correctness checks.
- G6. Fail closed: a benchmark that produces wrong output, crashes, or
  cannot be measured yields **no performance verdict at all** — it is a
  correctness failure, which outranks every performance number.

### 1.2 Non-goals

- N1. No hosted dashboard, telemetry upload, or account. History is
  local files under version control or a local data directory (§7).
- N2. No cross-machine ranking. Numbers from different machines are
  never compared as if they were one series (§6.4).
- N3. No micro-benchmark theatre: a suite of only trivial kernels that
  no real program resembles. Kernel and whole-program tiers both exist
  (§4), and neither alone can pass the gate.
- N4. No auto-accepting a new baseline. Baseline promotion is a human
  decision recorded in history (§7.3).
- N5. No tuning the detector to make a known regression pass. Threshold
  changes follow §8.4.

## 2. Definitions

- **Benchmark**: a named program + fixed input + expected-output check,
  with a declared tier (§4) and a declared primary metric.
- **Sample**: one timed execution (or one timed compilation) producing
  one value per metric, plus its validity flags.
- **Run**: the set of samples for one benchmark, one build, one
  environment fingerprint, in one session.
- **Session**: one invocation of the harness, covering one candidate
  build and, for comparison, one baseline build.
- **Baseline**: a previously accepted build whose stored raw samples are
  the reference for a comparison. Identified by commit + build hash,
  never by "latest".
- **Candidate**: the build under test.
- **Environment fingerprint**: the recorded machine/toolchain state
  (§5.2). Two runs are comparable only if their fingerprints match on
  the fields marked *comparability-critical*.
- **Verdict**: one of `PASS`, `WARN`, `FAIL`, `INCONCLUSIVE`,
  `INVALID` (§8.2). `INCONCLUSIVE` and `INVALID` are first-class
  outcomes, not failures of the harness to be hidden.
- **Regression**: a statistically supported worsening beyond the alert
  threshold (§8), not merely a larger sample mean.

## 3. Architecture (local-first)

Four components, each a local program with files in, files out. No
daemon, no server, no network in the verdict path.

```
 bench/                 benchmark sources + inputs + expected outputs
   manifest.toml        suite definition (checked in)
 tools/bench/           (future implementation; not this slice)
   harness              builds, runs, times, checks output, emits samples
   compare              statistics + verdict from stored samples
   history              append/query/promote-baseline over the store
 bench-history/         append-only store (see §7 for layout)
   sessions/<id>.jsonl  raw samples, one JSON object per line
   baselines.toml       accepted baselines, human-edited via tool only
   policy.toml          thresholds, versioned (§8.4)
```

Design constraints:

- A1. **Separation of measurement and judgement.** The harness only
  records samples; `compare` only reads samples and policy and emits a
  verdict. A verdict can therefore be recomputed later from stored raw
  data with a newer detector, and detector bugs do not require
  re-running benchmarks.
- A2. **Deterministic judgement.** Given the same samples and the same
  policy version, `compare` must produce byte-identical verdict output
  (any resampling method must use a recorded fixed seed; §6.3).
- A3. **No silent environment mutation.** The harness must not change
  CPU governor, disable turbo, kill other processes, or require root.
  It may *record* such state and warn. Requiring privileged tuning
  would make results unreproducible for the user on their own PC,
  which is the production measurement machine.
- A4. **Trilingual surface.** Every user-facing string of the harness
  (verdict names' explanations, diagnostics, help) exists in English,
  Bangla script, and Banglish at 1:1:1, per charter rule 1. Machine-
  readable fields (JSON keys, verdict enum values, exit codes) are
  language-neutral identifiers and are not translated; the human
  explanation accompanying them is. A missing translation is a build
  error in the harness, tested in §10.
- A5. **The harness obeys the safety bar it measures.** If written in
  Pirbaba once self-hosting permits, it uses no `unsafe` outside an
  explicitly audited timing/FFI boundary; if written in another
  language for bootstrap, that is recorded as bootstrap debt with the
  same explicit-boundary rule. It must never execute benchmark code
  with more privilege than the invoking user.

### 3.1 Command surface (specification, not implementation)

```
pirbaba-bench run      --suite <name> --build <path> [--baseline <id>]
pirbaba-bench compare  --candidate <session> --baseline <id> [--policy <file>]
pirbaba-bench history  list | show <session> | trend <benchmark>
pirbaba-bench baseline promote <session> --reason "<text>"
pirbaba-bench doctor                     # environment fingerprint + sanity
```

- Every command works offline, writes only under the history store or
  an explicitly given output path, and prints where it wrote.
- `run` never promotes a baseline and never edits policy.
- `baseline promote` is the only command that changes `baselines.toml`,
  and it requires a non-empty `--reason` (§7.3).

### 3.2 Exit codes (structural constants)

| Code | Meaning |
|---|---|
| 0 | Verdict `PASS` (or command succeeded with no verdict) |
| 1 | Verdict `FAIL` — regression beyond fail threshold, or correctness failure |
| 2 | Usage / configuration error (bad flags, invalid policy, missing file). Never a panic, never a silent clamp. |
| 3 | Verdict `WARN` |
| 4 | Verdict `INCONCLUSIVE` or `INVALID` — no trustworthy verdict; human must look |
| 5 | Harness internal error (bug); samples, if any, are preserved and marked |

Rationale: a script must be able to distinguish "regressed" (1) from
"could not tell" (4) from "you invoked it wrong" (2). Collapsing these
is how regressions get waved through.

## 4. Benchmark suite design

### 4.1 Tiers

| Tier | Contents | Purpose | Gate role |
|---|---|---|---|
| T0 smoke | Tiny programs: hello, arithmetic loop, string build | Harness sanity, startup cost visibility | Must run and be correct; timing informational only, never gates (too small to measure honestly) |
| T1 kernel | Single-feature kernels: loops, recursion, allocation, bounds-checked indexing, string/UTF-8 handling, hash map, sorting | Localise a regression to a feature | Gates per-benchmark (§8) |
| T2 program | Whole programs with realistic shape: text processing, JSON-ish parse, file I/O, a small interpreter or compiler pass | Catch interactions kernels miss | Gates per-benchmark and in geomean (§8.3) |
| T3 compile | Compiling fixed `.prr` corpora (small / medium / large, incl. trilingual sources) | Charter rule 4 (Go-fast compile) | Gates on compile time + compiler peak memory |

Rules:

- B1. Every benchmark declares: name, tier, source, input generator or
  fixed input, expected output (or output hash + the command that
  regenerates it), primary metric, and which of C/Rust/Go reference
  implementations exist (§11). A benchmark without an output check is
  rejected by the manifest validator.
- B2. Inputs are fixed or generated from a recorded seed. Input size is
  part of the benchmark's identity: changing it creates a new benchmark
  name/version, it does not silently rewrite history.
- B3. Trilingual parity benchmarks: the same T1/T2 program written in
  English, Bangla script, and Banglish forms must compile to
  behaviourally identical programs, and any systematic compile-time or
  runtime difference between the three forms is itself a reportable
  finding (charter rule 1 is 1:1:1, including performance parity in
  spirit; a form that is systematically slower to compile is a bug to
  investigate, with the same noise rules before claiming it).
- B4. Benchmarks must not contain `unsafe` unless the benchmark's
  declared subject is an `unsafe` boundary, in which case that is in
  its name and manifest entry. The safe path is what is measured by
  default (charter rule 3).
- B5. Suite membership changes are reviewed like code: adding,
  removing, or re-tiering a benchmark is a commit with a reason, and
  history keeps the old benchmark's series intact (§7).

### 4.2 Metrics per benchmark

Primary metric is declared per benchmark; the rest are always recorded
when measurable, and reported as `null` with a reason when not — never
as zero.

- `wall_ns` — wall-clock time of the measured region/process.
- `cpu_ns` — CPU time, where the OS provides it, to expose
  waiting-vs-working differences.
- `peak_rss_bytes` — peak resident memory of the child process.
- `binary_bytes` — size of the produced executable (compile tier and
  program tier).
- `compile_wall_ns`, `compile_peak_rss_bytes` — T3, and recorded for
  every tier's build step.
- `exit_status`, `output_ok` — correctness; gating before all timing.

## 5. Measurement protocol

### 5.1 Session procedure

1. **Doctor first.** Record the environment fingerprint (§5.2). If a
   comparability-critical field cannot be determined, mark the session
   `INVALID` for comparison purposes (samples may still be recorded
   for debugging, clearly labelled).
2. **Correctness before timing.** Build candidate (and baseline, if it
   must be rebuilt rather than taken from stored samples), run each
   benchmark once untimed, verify output. Any mismatch → verdict
   `FAIL` (correctness), timing for that benchmark is not reported as
   a performance result. No exceptions, no "faster but wrong" credit.
3. **Warmup.** A declared number of warmup executions per benchmark,
   discarded and recorded as discarded (count only). Warmup exists to
   stabilise caches/JIT-less native code paths and filesystem state;
   the count is policy (§8), not hard-coded folklore.
4. **Interleaved sampling.** Candidate and baseline samples alternate
   (ABAB… or randomised order with recorded seed) within the session,
   rather than all-baseline-then-all-candidate. This is the single
   most important noise defence: slow machine drift (thermal, background
   load) then affects both sides roughly equally instead of
   masquerading as a regression or an improvement.
   - When the baseline is taken from stored history instead of re-run,
     interleaving is impossible; the verdict must then be labelled
     `stored-baseline` and held to the stricter inconclusive rules
     (§6.4). Preferred mode is always re-running the baseline in-session.
5. **Sample count.** Policy-declared minimum per benchmark (§8), with
   an adaptive rule: if dispersion is above the policy bound, collect
   more samples up to a policy cap, then stop and let the statistics
   say `INCONCLUSIVE` if still too noisy. Never sample until the
   answer looks nice — the stopping rule is declared before the run
   and recorded in the session.
6. **Isolation hygiene, recorded not enforced.** One benchmark process
   at a time; no parallel benchmark execution in a gating session.
   Record system load average at session start/end. If load exceeds
   the policy bound, the session is flagged `noisy-environment` and
   its verdict is at best `INCONCLUSIVE` unless the effect size dwarfs
   the noise by the §6 criteria — the flag is never silently dropped.
7. **Timeouts.** Per-benchmark timeout from the manifest. A timeout is
   a correctness-class failure (`FAIL`), not a very large sample;
   including it as a number would corrupt every statistic.

### 5.2 Environment fingerprint

Recorded per session; fields marked † are comparability-critical.

- † CPU model, core count; † OS + kernel version; † architecture.
- † Compiler identity: Pirbaba version/commit, build hash, flags.
- † Reference toolchains when used: `gcc --version`, `rustc --version`,
  `go version`, with exact flags (e.g. `-O2`).
- † Benchmark suite version (manifest hash).
- Memory total; filesystem type for I/O benchmarks; CPU governor /
  power source if readable without privilege; load average;
  harness version; policy version; timestamp (local, with timezone);
  hostname replaced by a user-chosen machine label (no raw hostname
  leaves the machine — it never leaves anyway, but history may be
  committed, so it must not contain identifiers by default).

### 5.3 What the harness must not do

- Not pin CPUs, renice, or change governors without explicit user
  opt-in flag; if opted in, record it in the fingerprint (it becomes
  comparability-critical for that session).
- Not drop caches or sync filesystems silently; I/O benchmarks declare
  their cache expectations in the manifest.
- Not average away outliers silently (§6.2).

## 6. Noise handling and statistics

### 6.1 Summary statistics

Per benchmark, per build, from the raw samples:

- Median (primary location estimate — robust to the long tail that
  timing data always has), plus mean for reference.
- Dispersion: median absolute deviation (MAD) and interquartile range;
  coefficient of variation reported but never used alone.
- Min reported for information only. **Min is never the verdict
  statistic**: it rewards lucky scheduling and hides real slowdowns in
  the typical case. (This is a deliberate, stated choice; changing it
  requires a policy-version bump and a written reason, §8.4.)

### 6.2 Outliers

- Samples are never deleted from the stored raw data.
- For statistics, a declared robust method is used (median/MAD based),
  so outliers are down-weighted by construction rather than by an
  ad-hoc deletion rule.
- Samples with validity flags (e.g. interrupted, output mismatch,
  timeout) are excluded from statistics and listed in the report with
  their flags. Exclusion reasons are an enumerated set in the schema,
  not free text, so exclusion itself is auditable.
- If the excluded fraction exceeds the policy bound, verdict is
  `INCONCLUSIVE` — the session was not measuring what it claims.

### 6.3 Comparison test

A regression claim requires **both** statistical support **and**
practical significance. Either alone is insufficient:

1. **Effect size**: ratio of medians (candidate / baseline) and the
   absolute difference in the metric's unit. Both are reported; §8
   thresholds apply to both (a large ratio on a trivially small
   absolute time is not a regression worth blocking on, and a small
   ratio on a huge absolute time may be).
2. **Uncertainty**: a confidence interval for the ratio/difference of
   medians via bootstrap resampling with a recorded fixed seed and a
   policy-declared resample count, **or** a non-parametric rank test
   (Mann–Whitney U) as a cross-check. The implementation chooses one
   primary method, documents it, and tests it on synthetic fixtures
   (§10); it does not get to pick per-run whichever method gives the
   preferred answer.
3. **Decision shape**: 
   - CI entirely beyond the fail threshold → `FAIL`.
   - CI entirely beyond the warn threshold but not fail → `WARN`.
   - CI entirely within the no-effect band → `PASS` (this includes
     genuine improvements, which are reported as improvements, not
     silently absorbed — see §7.3 on why improvements also need human
     baseline promotion).
   - CI straddling a threshold → `INCONCLUSIVE`, with the prescribed
     remedy printed: re-run with more samples, or re-run in a quieter
     environment. `INCONCLUSIVE` is never auto-retried in a loop until
     it flips; a re-run is a new session, linked to the old one.

### 6.4 Comparability and drift

- Fingerprint mismatch on a † field → comparison is `INVALID`, with
  the differing fields listed. The tool must not "helpfully" compare
  anyway. The remedy is a new baseline for the new environment,
  promoted by a human (§7.3), with the old series retained.
- Stored-baseline comparisons (baseline not re-run in-session) are
  allowed for trend viewing but a gating verdict from them requires
  the fingerprint to match **and** is labelled as such; the preferred
  gate re-runs the baseline interleaved (§5.1 step 4).
- **Slow drift**: history trend view (§7) fits/reports change over a
  window of accepted baselines, so ten individually-passing small
  slowdowns still surface. The trend alert uses the same thresholds
  applied to the window endpoints, plus a stated monotonicity check;
  it produces `WARN` at most — drift is a human conversation, not an
  automatic block — unless a single step itself fails §8.

### 6.5 Multiple comparisons

With many benchmarks, some will cross a threshold by chance. Policy
therefore distinguishes:

- **Per-benchmark verdicts** (each benchmark vs its thresholds), and
- **Suite verdict**: `FAIL` if any T1/T2/T3 benchmark `FAIL`s on
  correctness, or if the count/weight of performance `FAIL`s meets the
  policy rule, or if the geomean rule (§8.3) fails. A single marginal
  performance `FAIL` among many benchmarks with everything else clean
  is reported prominently and still fails the suite by default —
  weakening that is a policy change (§8.4), made explicitly, because
  "probably chance" is exactly how real regressions ship. The report
  must state how many benchmarks were compared, so the reader can
  judge multiplicity for themselves.

## 7. History store

### 7.1 Layout and format

- Append-only JSON Lines, one file per session:
  `bench-history/sessions/<date>-<session-id>.jsonl`.
  First line: session header (fingerprint, policy version, suite hash,
  builds). Subsequent lines: one sample each. Last line: session
  footer (verdicts if computed, excluded counts, load readings).
- JSONL because it is diffable, greppable, append-safe, and readable
  without the tool — history must survive the tool. Schema version in
  every header; readers must reject unknown major versions with exit
  code 2, not guess.
- Raw samples are stored, not just summaries (§3, A1). Storage cost is
  accepted; if pruning is ever needed, it is a human-run command that
  archives (moves) whole sessions and records the archive in an index —
  never in-place editing of a session file.
- Whether `bench-history/` is committed to git is a user decision this
  spec does not make. Default recommendation: commit `baselines.toml`
  and `policy.toml` (small, reviewed); keep raw sessions local or in a
  separate archive, since they are bulky and machine-specific. The
  tool must work identically either way.

### 7.2 Integrity

- Each session file ends with a checksum line over the preceding
  content. `compare`/`history` verify it and refuse (exit 4,
  `INVALID`) on mismatch rather than computing on corrupt data.
- Session IDs are content-derived or UUIDs recorded in the header;
  filenames are never the source of truth.

### 7.3 Baselines

- `baselines.toml` maps (benchmark-suite version, machine label) →
  accepted session/build, with date, promoter, and reason.
- Promotion requires: correctness `PASS` for the whole suite, a
  verdict report attached or referenced, and a human-supplied reason.
  Improvements require promotion too — otherwise the baseline silently
  ratchets and a later return to the old, accepted speed looks like a
  regression. A large improvement is also a prompt to check for a
  benchmark bug or accidentally-skipped work (output check should
  catch it; suspicion is still healthy).
- Old baselines are never deleted from the file's history; superseding
  appends. `git log` on `baselines.toml` is the audit trail if
  committed; the file itself also carries the reason inline so it
  stands alone if not.

### 7.4 Queries the store must answer

- Trend of one benchmark across accepted baselines (median + CI per
  point, fingerprint changes marked as series breaks, never spliced).
- "What changed between these two sessions?" — per-benchmark table,
  suite geomean, environment diff, policy diff.
- Last gating verdict for a given commit/build hash, or an explicit
  "none recorded" — never an inferred one.

## 8. Alert thresholds and policy

### 8.1 Policy file

All thresholds live in `bench-history/policy.toml`, versioned, with a
changelog comment block. Code contains no magic threshold numbers;
if the policy file is missing or invalid, the tool exits 2 and says
what is wrong. Invalid values are rejected, never clamped (same rule
as resource-governance config elsewhere in this project family).

### 8.2 Provisional defaults — UNCALIBRATED

The following are **starting policy proposals to be calibrated by the
§9 study**, not measurements and not claims about Pirbaba's current
performance. Until calibration, gating verdicts must be labelled
`provisional-policy` in every report.

| Parameter | Proposed default (policy, uncalibrated) | Applies to |
|---|---|---|
| Warn ratio (median) | candidate ≥ 1.03 × baseline | T1/T2 runtime, T3 compile time |
| Fail ratio (median) | candidate ≥ 1.07 × baseline | T1/T2 runtime, T3 compile time |
| Absolute floor | ratio thresholds apply only if absolute median difference also exceeds the per-benchmark floor declared in the manifest | all timed metrics |
| Memory warn / fail ratio | 1.05 × / 1.10 × peak RSS | compiler + program peak RSS |
| Binary-size warn / fail ratio | 1.02 × / 1.05 × | produced executables |
| Min samples per benchmark per build | policy integer, set at calibration; harness refuses to gate below it | all |
| Max excluded-sample fraction | policy fraction; above it → `INCONCLUSIVE` | all |
| Max dispersion for gating | policy bound on MAD/median; above it → collect more (§5.1) or `INCONCLUSIVE` | all |
| Geomean warn / fail (§8.3) | stricter than per-benchmark, set at calibration | T2 runtime, T3 compile |

Why ratios plus an absolute floor: ratios alone flag noise on tiny
benchmarks; absolute alone misses proportional harm on large ones.
Why memory/size ratios differ from time: they are far less noisy
measurements, so tighter bands are honest — subject to calibration
confirming that on the real machine.

### 8.3 Geomean rule

Suite-level runtime and compile-time health is the geometric mean of
per-benchmark median ratios (candidate/baseline) over gating tiers,
reported alongside the per-benchmark table — never instead of it.
Geomean can fail the suite even if no single benchmark crosses its
fail ratio (broad small slowdown), and a single benchmark `FAIL`
fails the suite even if the geomean is fine (localised harm). Both
directions are required; each catches what the other hides.
Benchmarks with `INVALID`/`INCONCLUSIVE` verdicts are excluded from
the geomean **and listed by name in the report**; silently dropping
them would let a broken benchmark improve the average.

### 8.4 Changing thresholds

- Threshold change = commit to `policy.toml` with reason + policy
  version bump. Reports cite the policy version used.
- Loosening a threshold in the same change that introduces a
  regression it would have caught is prohibited by process: land the
  policy change separately, with its justification, first — or accept
  the `FAIL` and promote a new baseline with eyes open (§7.3).
- Calibration (§9) is the legitimate source of threshold changes;
  "the gate was red" is not.

### 8.5 Alerting (local)

- The verdict report is the alert: human-readable summary (trilingual,
  §3 A4) + machine-readable JSON, printed and saved beside the session.
- `FAIL`/`INCONCLUSIVE` reports must name: benchmark, metric, baseline
  and candidate medians with CIs, ratio, absolute difference, sample
  counts, excluded counts, fingerprint diffs if any, and the exact
  re-run command. An alert that cannot be acted on is noise.
- No email/chat/webhook alerting in this slice. If ever added, it is
  opt-in, local-configured, and carries the same report — the local
  gate remains the source of truth.

## 9. Calibration study (required before thresholds bind)

Before any threshold in §8.2 is treated as binding rather than
provisional:

1. **Null study**: run candidate = baseline (same build both sides,
   interleaved) across the suite on the user's machine, repeatedly,
   at different times/loads. The detector's false-`FAIL`/`WARN` rate
   on identical builds is measured — this is the noise floor, and
   thresholds must sit comfortably above it.
2. **Injected-regression study**: introduce deliberate, known slowdowns
   of graded sizes in a scratch build (e.g. added busy work in one
   kernel; labelled synthetic, never committed as a benchmark) and
   confirm the detector catches those at/above the fail ratio and
   does not claim certainty below its resolution.
3. **Sample-count study**: from the null-study raw samples, determine
   the minimum sample count at which the CI width is small relative
   to the warn band; set the policy minimum from that, with the data
   kept in history.
4. Record all three in `bench-history/` with fingerprints; update
   `policy.toml` with a version bump citing them; remove the
   `provisional-policy` label only then.

No threshold is "proven" by this document. Calibration is an empirical
act on real hardware, and its absence must be visible in every report
until it happens.

## 10. Test plan for the detector itself

The detector is code; it gets tests like code. All fixtures below are
**synthetic** — constructed sample sets with known properties, labelled
as such in the test names — and prove arithmetic/decision logic only,
never real performance.

### 10.1 Unit tests (statistics & decision)

- Median/MAD/IQR on known synthetic arrays, incl. even/odd counts,
  duplicates, single sample (→ must yield `INCONCLUSIVE`, not a verdict).
- Ratio + absolute-floor interaction: large ratio below floor → not
  `FAIL`; small ratio above floor on a large benchmark → per policy.
- CI decision table (§6.3 step 3): synthetic sample sets engineered
  for each of `PASS` / `WARN` / `FAIL` / `INCONCLUSIVE`, incl.
  CI-straddling-threshold cases.
- Determinism: same input + same seed → byte-identical output, run
  twice, diffed.
- Geomean: known ratios incl. an excluded `INCONCLUSIVE` benchmark
  (must be listed, must not enter the mean).
- Exclusion accounting: flagged samples excluded and counted; fraction
  over bound → `INCONCLUSIVE`.

### 10.2 Integration tests (harness, local)

- Manifest validation rejects: missing output check, duplicate names,
  unknown tier, input-size change without version bump.
- Correctness gate: a benchmark variant emitting wrong output →
  suite `FAIL`, no timing verdict for it, exit code 1.
- Timeout benchmark → `FAIL` (correctness class), not a giant sample.
- Fingerprint mismatch (simulated by editing a stored header in a
  temp copy) → `INVALID`, differing fields named, exit code 4.
- Corrupt session file (checksum) → refused, exit code 4.
- Invalid policy (missing key, negative ratio, warn ≥ fail) → exit
  code 2 with a diagnostic in all three languages; no clamping.
- Interleaving order recorded in session and matches the declared
  scheme/seed.
- Trilingual completeness: every harness diagnostic key resolves in
  English, Bangla script, and Banglish; a deliberately removed
  translation in a test fixture fails the test.
- Stored-baseline vs in-session-baseline labelling (§5.1, §6.4).

### 10.3 Acceptance tests (end-to-end, on the user's machine)

- Null run (same build both sides) completes and reports honestly —
  whatever verdict the noise produces is recorded; if it `FAIL`s, that
  is a calibration finding (§9), not something to re-run away.
- Injected-regression scratch build is caught per §9 step 2.
- A full session's verdict is recomputed from stored raw samples by
  `compare` alone and matches the original report byte-for-byte.

## 11. C / Rust / Go comparison criteria

Charter rules 2–4 make three distinct comparisons. They are reported
separately; there is no single blended "score" that could hide losing
one of them.

### 11.1 vs C — runtime speed (charter rule 2)

- Reference: equivalent C program, `gcc -O2` (exact gcc version and
  full flag set in the fingerprint; adding flags like `-march=native`
  creates a separately-labelled comparison, never a silent change).
- Same algorithm, same input, same output check. Where idiomatic C and
  idiomatic Pirbaba differ structurally, the manifest notes the
  difference; a benchmark whose C version uses tricks unavailable to
  safe Pirbaba code is labelled as such rather than quietly unfair
  in either direction.
- Reported: per-benchmark median ratio Pirbaba/C with CI, and the
  T1+T2 geomean ratio. Claim language: "fast as C" may be asserted
  only when the geomean CI is consistent with parity-or-better under
  the policy band **and** no gating benchmark is a correctness or
  gross-outlier failure; otherwise the report states the measured
  ratio plainly. No numbers → no claim (charter rule 2 verbatim).

### 11.2 vs Rust — memory safety (charter rule 3)

- This is primarily a **correctness/safety** criterion, not a speed
  race: ownership/borrow checking, no null, bounds-checked indexing,
  explicit `unsafe`. Benchmarks support it by: (a) T1 kernels exercising
  bounds-checked access, borrowing-heavy patterns, and allocation,
  measuring the *cost* of safety honestly against C and against Rust
  equivalents; (b) negative tests (separate from timing) that unsafe
  programs are rejected or require explicit `unsafe`.
- Rust reference builds: `rustc -O` (release profile equivalent),
  version + flags in fingerprint, safe Rust only unless labelled.
- Reported: Pirbaba/Rust median ratios with CIs (informational for
  speed; the binding criterion is that safety is not bought by
  silently dropping checks — any check-elision optimisation must keep
  the negative tests green and is named in the report).

### 11.3 vs Go — compile speed (charter rule 4)

- Reference: `go build` of an equivalent Go program / corpus,
  Go version in fingerprint; cold vs warm build cache declared and
  never mixed in one comparison (Go's cache makes this distinction
  decisive; Pirbaba's cache state, if any, is declared the same way).
- Measured: T3 compile wall time + compiler peak RSS, per corpus size,
  incl. trilingual-source corpora (§4.1 B3).
- Reported: per-corpus median ratio Pirbaba/Go with CI and geomean.
  "Compile fast as Go" follows the same claim discipline as §11.1.

### 11.4 Fairness rules (all three)

- Same machine, same session conditions, interleaved where the
  comparison is run live; stored reference results follow §6.4 rules.
- Equivalent work: output checks identical; no side may skip work the
  other does. Suspiciously large wins trigger the §7.3 suspicion
  check before any celebration.
- Reference implementations are checked in beside the benchmarks and
  reviewed; a deliberately weak reference is a charter violation,
  not a marketing win.

## 12. Report format

Human summary (trilingual) followed by JSON with the same content:

```
Suite <name> v<suite-hash>   Policy v<n> [provisional-policy if uncalibrated]
Candidate <build>   Baseline <build/session>   Machine <label>
Fingerprint: match | DIFFERS: <fields>
Benchmark        Tier  Metric      Base med   Cand med   Ratio [CI]      Verdict
...one row per benchmark, INCONCLUSIVE/INVALID rows included, never omitted...
Geomean (T2 runtime)  ratio [CI]  verdict     Geomean (T3 compile)  ratio [CI]  verdict
C ratio geomean [CI] · Rust ratio geomean [CI] · Go compile ratio geomean [CI]
Suite verdict: PASS|WARN|FAIL|INCONCLUSIVE|INVALID   (exit code per §3.2)
Excluded samples: n (reasons)   Load: start/end   Re-run: <exact command>
```

Every number in the report must be traceable to stored raw samples in
the named session. A report generated without a stored session is a
bug.

## 13. Implementation phases (future work, ordered)

1. **P1 — Store + compare on synthetic fixtures.** Schema, policy
   parsing/validation, statistics, verdict logic, §10.1 tests. No
   timing code yet: prove the judge before the stopwatch.
2. **P2 — Harness.** Manifest validation, build/run/time/check,
   interleaving, fingerprint, §10.2 tests, T0+T1 suite with C
   references.
3. **P3 — History + baselines + trend.** §7 queries, promotion flow,
   drift view.
4. **P4 — T2/T3 + Rust/Go references.** Whole-program and compile
   tiers, §11 reporting.
5. **P5 — Calibration (§9) on the user's machine.** Thresholds become
   binding only here; `provisional-policy` label removed by policy
   version bump citing the calibration sessions.
6. **P6 — Optional CI mirror.** Only if the user asks; runs the same
   local commands; its results are labelled with its own machine
   label and never merged into the local series (§6.4).

Each phase is verified locally (Pirbaba proof order) and reported with
its test evidence; no phase claims performance results it did not
measure.

## 14. Acceptance criteria for this slice

This document is accepted when all of the following hold:

- [ ] It is the only file added/changed by this slice; no code, no
      other docs, no commit/push performed by this worker.
- [ ] It specifies regression detection (§5–§6), noise handling
      (§5.1, §6), history (§7), and alert thresholds (§8), local-first
      (§3), with no hosted dependency in the verdict path.
- [ ] It contains spec + design + test plan (§3–§10) and explicit
      acceptance criteria (this section).
- [ ] C, Rust, and Go criteria are separately stated with claim
      discipline (§11), per charter rules 2–4.
- [ ] It contains no fabricated benchmark results; every number is a
      labelled policy default (uncalibrated), structural constant, or
      synthetic-fixture reference (intro rule, §8.2, §10).
- [ ] Trilingual 1:1:1 is addressed for the harness surface and for
      benchmark parity (§3 A4, §4.1 B3).
- [ ] Failure modes are first-class: correctness outranks timing
      (§1 G6), `INCONCLUSIVE`/`INVALID` exist with exit codes (§3.2),
      and no silent clamping, deletion, or baseline ratcheting is
      permitted (§6.2, §7.3, §8.1).

Implementation acceptance (future, per phase in §13) additionally
requires the §10 tests green locally and, before thresholds bind,
the §9 calibration sessions recorded in history.

## 15. Open questions for the user

1. Should `bench-history/` raw sessions be committed to git, kept
   local-only, or archived elsewhere? (§7.1 recommendation: commit
   policy + baselines, keep raw sessions local.)
2. Machine label to use for the user's PC in fingerprints/history?
3. Which T2 whole-program benchmarks matter most first — compiler-like
   workloads, text processing, or something from the user's real
   programs?
4. Are the §8.2 provisional warn/fail bands the right starting shape,
   pending calibration, or should the gate be stricter/looser in
   spirit?
