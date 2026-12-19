# 75 — Benchmarks: Binary Size, Compiler Memory/Space, Build-Cache Caps (v2)

Status: **spec / design / test plan only.** No compiler exists in this repo yet
(bootstrap stage), so this document contains **no measured Pirbaba numbers**.
Every threshold below is either (a) a ratio/formula to be evaluated once a
compiler exists, or (b) explicitly marked **PROPOSED** and awaiting user
ratification. Nothing here may be quoted as a result.

Charter anchors: "Fast as C — measured vs gcc -O2 every step, geomean
reported, no claim without numbers"; "Compile fast as Go"; "Memory-safe as
Rust"; trilingual 1:1:1 diagnostics. This slice extends "measured, no claim
without numbers" to three space axes the charter does not yet name:

1. **Binary size** — of the compiler itself and of programs it emits.
2. **Compiler memory/space management** — peak RAM and disk the compiler
   consumes while compiling, and how that scales with input size.
3. **Build-cache size caps** — a hard, enforced ceiling on cache growth,
   with defined eviction, accounting, and failure behaviour.

---

## 1. Definitions (normative)

Ambiguous size numbers are how benchmarks lie. These terms are fixed for
all future reports.

| Term | Definition |
|---|---|
| `size_file` | Bytes of the file on disk (`stat` st_size). |
| `size_alloc` | Bytes allocated on disk (st_blocks × 512). Report when it differs materially (sparse files, compression FS). |
| `size_stripped` | `size_file` after `strip --strip-all` on a copy; original untouched. |
| `size_sections` | Per-section bytes from `readelf -S` (ELF) / `size -A`: `.text`, `.rodata`, `.data`, `.bss` (memory-only, not file), debug sections listed separately. |
| `size_debug` | Sum of `.debug_*` + `.symtab`/`.strtab` bytes. Always reported separately, never silently included or excluded. |
| `size_compressed` | Bytes after a named compressor at a named level (e.g. `xz -9`, `zstd -19`, `gzip -9`) — only as a secondary metric, compressor+level always stated. |
| `peak_rss` | Maximum resident set size of the compiler process tree during one invocation (see §4.2 for measurement). |
| `peak_vsz` | Maximum virtual size; reported for diagnosis, never as the headline. |
| `alloc_total` | Sum of bytes ever allocated by the compiler during an invocation (churn), distinct from peak live bytes. |
| `live_peak` | Maximum simultaneously-live heap bytes, if instrumented. |
| `cache_bytes` | Sum of `size_alloc` of all files under the cache root, including index/metadata/temp files. |
| `input_bytes` | Total bytes of source + headers/modules actually read in the invocation. |
| `input_lines` | Logical lines of that input (counting rule stated in report). |

Rules:

- **R1.** Every size claim names which definition it uses. "Binary is small"
  is not a claim; "`size_stripped` = N bytes, target X, measured on commit C"
  is.
- **R2.** `.bss` never counts toward file size; it counts toward memory
  footprint and is reported in its own column.
- **R3.** Debug info is a separate axis. Comparisons are made
  debug-vs-debug and stripped-vs-stripped, never crossed.
- **R4.** Static vs dynamic linking is a separate axis, always stated.
  A dynamically linked binary's size excludes shared libraries; if a
  "total footprint" claim is made, the transitive shared-library bytes
  must be listed too.
- **R5.** Ratios are reported per benchmark and as a geometric mean across
  the suite (charter convention), plus min/max. A geomean alone hides
  outliers; outliers alone hide the typical case. Report both.

---

## 2. Benchmark corpus

One corpus serves all three axes. Programs must exist in Pirbaba (`.prr`),
C, Rust, and Go with **equivalent observable behaviour** (same stdout/exit
code on the test inputs, verified by running them — equivalence is tested,
not assumed).

### 2.1 Size/memory corpus tiers

| Tier | Character | Why it exists |
|---|---|---|
| T0 `empty` | Minimal valid program, exits 0, no I/O. | Floor cost: runtime/startup baggage with zero user code. The single most revealing size number. |
| T1 `hello` | Print a fixed string, exit. | First stdlib/runtime pull-in. |
| T2 `small` | A few functions, strings, file or argv handling, error path. | Typical small tool. |
| T3 `medium` | Multi-module program: data structures, sorting/searching, formatting, allocation-heavy paths. | Where dead-code elimination, monomorphisation/generics, and inlining decisions show up in size. |
| T4 `large` | The largest program available (eventually: the Pirbaba compiler compiling itself — self-hosting endgame). | Scaling behaviour; the only tier that proves space management at real scale. |
| T5 `generated` | Machine-generated sources of parameterised size (N functions, N types, deep nesting, wide expressions, long string literals). | Controlled scaling curves: size/memory as a function of N, to find superlinear blow-ups. Generator is seeded and committed; parameters in the report. |

### 2.2 Corpus rules

- **C1.** Sources for all four languages are committed side by side; a
  reviewer can diff behaviour, not just trust the author.
- **C2.** No benchmark may use a language-specific trick that changes the
  workload (e.g. C version writes raw syscalls while Pirbaba version uses
  formatted I/O). Where idiomatic code genuinely differs (Go/Rust runtime,
  GC), that difference is the thing being measured and is named as such.
- **C3.** Generated-tier programs must compile under all four toolchains
  (or the exclusion is recorded with the reason — e.g. a toolchain's own
  limits — which is itself a finding).
- **C4.** Corpus changes bump a corpus version string recorded in every
  report; results across corpus versions are not comparable and must not
  be graphed as one series.

---

## 3. Axis 1 — Binary size

### 3.1 What is measured

For each corpus program × each toolchain × each configuration (§3.2):

- `size_file`, `size_stripped`, `size_sections`, `size_debug`,
  optionally `size_compressed`.
- For the Pirbaba compiler binary itself: same set, tracked over time as
  a first-class series (the bootstrap seed is assembly; its size budget
  is a design constraint, §3.4).

### 3.2 Configurations (never cherry-picked)

Each toolchain is measured in every configuration that applies; reports
show all of them. Selecting only the flattering one is a reporting bug.

| Config | Meaning | C (gcc) | Rust (rustc/cargo) | Go | Pirbaba |
|---|---|---|---|---|---|
| `release` | Default optimised build | `gcc -O2` | `cargo build --release` (opt-level 3) | `go build` | TBD flag, recorded |
| `release-strip` | release + strip | + `strip` | `strip = true` or external strip | `-ldflags="-s -w"` and/or external strip (record which) | TBD |
| `size-opt` | Optimise for size | `gcc -Os` (+ `-ffunction-sections -Wl,--gc-sections` variant recorded separately) | `opt-level = "z"`, `lto = true`, `codegen-units = 1`, `panic = "abort"` variant recorded separately | `-ldflags="-s -w"` (Go has no true size opt; that absence is reported, not papered over) | TBD |
| `debug` | Unoptimised + debug info | `gcc -O0 -g` | `cargo build` | `go build -gcflags=all=-N\ -l` | TBD |
| `static` | Fully static where supported | `-static` (musl vs glibc recorded) | `x86_64-unknown-linux-musl` target | `CGO_ENABLED=0` (default static-ish; record) | TBD |

Fairness notes (state in every report):

- Go and Rust binaries carry a runtime (GC/scheduler in Go; panic/
  unwinding machinery in Rust unless `panic=abort`). C carries almost
  none. Pirbaba's position on this spectrum is a **design decision to be
  made explicitly** (see §3.4), and T0/T1 exist to expose it.
- glibc dynamic vs musl static C numbers are different worlds; never mix.
- LTO on/off changes size materially in C/Rust; record it.

### 3.3 Method

1. Build in a clean directory from committed sources; record exact command
   lines and toolchain versions (`gcc --version`, `rustc --version`,
   `go version`, Pirbaba commit).
2. Verify behavioural equivalence: run each binary on the tier's test
   inputs, diff stdout/exit codes.
3. Measure with `stat`, `size -A` / `readelf -S`, `strip` on a copy.
4. Repeat builds to confirm determinism: two clean builds of the same
   source must produce byte-identical binaries, or the nondeterminism
   (timestamps, paths, hash seeds) is filed as a bug — size numbers from
   nondeterministic builds are still reportable, but flagged.
5. Record results in the report template (§7). No number enters a summary
   without its configuration row behind it.

### 3.4 Design requirements this axis imposes

- **D1. Dead-code elimination is mandatory.** Unused stdlib functions must
  not appear in output. Test: T1 `hello` must not contain symbols/strings
  from unused stdlib areas (checked via symbol table pre-strip and string
  scan post-strip). This is the difference between a runtime that scales
  with use and one that taxes every program.
- **D2. Runtime floor is a budgeted, owned number.** Whatever Pirbaba
  always emits (startup, allocator, panic/bounds-check machinery) gets an
  explicit byte budget, PROPOSED by the implementer, ratified by the user,
  and regression-tested at T0. Growth requires a deliberate budget change
  in the same commit, with justification — never silent drift.
- **D3. Bounds-check / safety machinery cost is measured, not hidden.**
  Charter demands Rust-like safety; its size cost (check code, panic
  paths, message strings) is isolated by comparing, where the compiler
  supports it, checked vs explicitly-`unsafe`/unchecked variants of T3.
  If no such switch exists, the cost is estimated from section/symbol
  attribution and labelled an estimate.
- **D4. Panic/error message strings are trilingual (charter 1:1:1) — and
  that has a size cost.** Measure `.rodata` attributable to diagnostics in
  1 vs 3 languages if a build-time language selection ever exists; if all
  three always ship, state the cost plainly at T0/T1. Charter wins over
  size, but the price is reported, not concealed.
- **D5. No embedded build paths/timestamps by default** (reproducibility,
  §3.3 step 4; also avoids leaking builder filesystem layout).
- **D6. Compiler binary itself:** the assembly bootstrap seed's size is
  tracked per commit; any self-hosted successor inherits a PROPOSED budget
  derived from its first measured size, ratified before it becomes a gate.

### 3.5 Acceptance criteria (binary size)

Evaluated only once a compiler emits binaries; until then these are
**unverified by construction** and must be reported as such.

- **A-S1 (floor):** Pirbaba T0 `size_stripped` (release-strip, dynamic if
  that is the default mode) ≤ the ratified D2 budget. Budget value: TBD
  after first measurement + user ratification. *No number is asserted now.*
- **A-S2 (vs C):** Geomean over T1–T4 of
  `pirbaba size_stripped / gcc -O2 size_stripped` (same link mode, same
  strip state) is reported every release. PROPOSED gate: ≤ 2.0× at first
  self-hosting milestone, tightening thereafter only by user ruling.
  Rationale for a ratio gate rather than parity: safety machinery +
  trilingual strings (D3/D4) are charter-mandated costs C does not pay;
  pretending parity is the target would incentivise quietly dropping
  them. The ratio makes the trade visible instead.
- **A-S3 (vs Rust):** Same geomean vs Rust `release-strip`
  (`panic=unwind` default; `panic=abort` shown alongside). PROPOSED gate:
  ≤ 1.0× — Pirbaba claims Rust-class safety, so Rust-class size is the
  honest bar.
- **A-S4 (vs Go):** Same geomean vs Go `release-strip`. PROPOSED gate:
  ≤ 1.0×, expected to be comfortably met if D1 holds (Go's runtime/GC
  floor is the known cost); if it is ever not met, that is a headline
  finding, not a footnote.
- **A-S5 (scaling):** On T5, output size grows at most linearly in input
  size beyond the T0 floor: fit `size ≈ floor + k·input_bytes` over ≥ 4
  values of N; report k and residuals. Superlinear growth (e.g. quadratic
  from naive symbol/string handling) fails regardless of absolute size.
- **A-S6 (regression):** Any commit changing T0–T3 `size_stripped` by more
  than a PROPOSED ±1% (or ±64 bytes at T0, whichever is larger) must name
  the cause in the commit message. CI/report flags it; silence fails
  review even if the change is an improvement.

---

## 4. Axis 2 — Compiler memory & space management

### 4.1 What is measured

Per corpus tier × toolchain, for a single clean compilation invocation
(cold cache; warm-cache numbers belong to Axis 3):

- `peak_rss` of the whole process tree (driver + subprocesses: assembler,
  linker, codegen workers).
- Wall time alongside (charter: compile-fast-as-Go; memory bought with
  pathological slowness, or speed bought with unbounded RAM, must both be
  visible in the same row).
- `alloc_total` / `live_peak` where instrumentation exists (Pirbaba:
  required, §4.4; gcc/rustc/go: best-effort via external tools, labelled).
- Temporary disk usage: peak bytes of temp files during the invocation
  (object files, intermediates), and whether they are cleaned up on
  success, on error, and on signal (SIGINT/SIGTERM).
- Output bytes (Axis 1) so memory can be read against work produced.

Derived ratios (the actual criteria):

- `peak_rss / input_bytes` — memory amplification over source size.
- `peak_rss / input_lines` — bytes of RAM per line compiled.
- Scaling exponent from T5: fit `peak_rss ≈ a + b·N^p`; report p.

### 4.2 Measurement method

- **Primary:** run under a cgroup v2 memory controller and read
  `memory.peak`, or `/usr/bin/time -v` ("Maximum resident set size") for
  the process tree where cgroups are unavailable. State which. Note:
  `time -v` reports the largest child, not the sum of concurrent
  children — if the compiler runs parallel workers, cgroup peak (or
  sampled `/proc` tree RSS at a stated interval) is required, and the
  sampling interval is recorded.
- **Repetitions:** ≥ 5 runs per cell; report median and max. Max matters:
  OOM kills happen at the max, not the median.
- **Machine state:** record RAM total, swap, CPU count, whether other
  load was present. The user's PC (~6.7 GiB usable RAM per standing
  notes) is the reference machine class: a compiler that only fits on a
  big workstation fails the real test. Benchmarks run on bigger machines
  must still report absolute bytes so the small-machine verdict is
  computable.
- **Cold vs warm:** page-cache state stated. First-run-after-boot numbers
  and warm numbers are different measurements; do not average them.
- **Parallelism:** worker/job count recorded (`-j` equivalent). Memory is
  reported at default parallelism and at `-j1`; a compiler whose memory
  explodes with core count must show it.

### 4.3 Comparison set

| Toolchain | Invocation (record exact) | Notes |
|---|---|---|
| gcc | `gcc -O2 -c` per TU + link, and single-invocation form | gcc memory is per-TU; whole-program comparison must sum/peak across TUs honestly — state the model. |
| rustc | `cargo build --release` clean; also single-crate `rustc -O` | rustc is famously memory-hungry on large crates; codegen-units setting recorded (it trades memory for parallelism). |
| go | `go build` with clean `GOCACHE` (cold) | Go compiler is the charter's compile-speed reference; its memory is the natural companion reference. |
| Pirbaba | TBD | Cold cache, default jobs, and `-j1`. |

Fairness: whole-program (Go, Rust crate, Pirbaba module) vs per-TU (C)
compilation models differ. Reports present both "peak single process"
and "peak whole build" so neither model is flattered.

### 4.4 Design requirements (space management)

- **M1. Arena/region allocation for phase-scoped data.** AST/IR for a
  module lives in an arena freed wholesale at phase end; per-node
  malloc/free churn is prohibited in hot paths. (Also a compile-speed
  requirement; measured via `alloc_total` vs `live_peak` gap.)
- **M2. Interning.** Identifiers and string literals are interned once;
  symbol tables store IDs, not copies. Test on T5 with many repeated
  identifiers: memory must not grow per occurrence.
- **M3. Streaming where possible.** Lexing/parsing must not require
  holding the entire input plus a full token list plus AST simultaneously
  unless measured and justified. Source text may be memory-mapped or
  read once into an arena; copies are counted and owned.
- **M4. Bounded caches inside the compiler** (type cache, instantiation
  cache, etc.): every unbounded-by-default map keyed by user input is a
  potential memory DoS from a hostile/accidental source file. Each such
  structure is listed in the design doc with its growth bound or its
  eviction rule.
- **M5. Graceful OOM.** On allocation failure the compiler prints a
  trilingual diagnostic (charter) naming the phase and the limit hit,
  exits nonzero with a distinct code, and leaves no partial output file
  (write-to-temp-then-rename). It must never segfault, abort with a raw
  libc message only, or corrupt the build cache (Axis 3 interplay).
  Tested by running under a tight cgroup/`ulimit -v` at several limits.
- **M6. Optional user memory cap.** A `--max-memory`-style limit (name
  TBD, trilingual aliases per charter) that the compiler enforces on
  itself (soft: refuse/gracefully fail before exceeding; hard guarantee
  only via cgroup is acceptable if documented). Default: unlimited or a
  PROPOSED fraction of physical RAM — user ruling required; silently
  capping builds on big machines is as bad as OOM on small ones.
- **M7. Temp-space discipline.** Intermediates go to a named temp dir,
  are bounded by a stated multiple of output size, and are removed on
  success/error/signal. Leaked temp files after a killed compile are a
  bug with a test (§6).
- **M8. No swap-dependent behaviour.** If peak RSS approaches physical
  RAM on the reference machine class for T4, that is reported as a
  failure risk even if the benchmark machine had swap to absorb it.

### 4.5 Acceptance criteria (memory/space)

- **A-M1 (vs Go):** Geomean `peak_rss` ratio Pirbaba/Go over T1–T4 (cold,
  default parallelism, whole-build peak) reported every release.
  PROPOSED gate: ≤ 1.5×. Go is the compile-speed reference; memory in
  the same class is the coherent claim.
- **A-M2 (vs Rust):** Same ratio vs rustc/cargo release. PROPOSED gate:
  ≤ 1.0× (Rust's appetite is the cautionary tale, not the target).
- **A-M3 (vs C):** Same ratio vs gcc whole-build peak, reported without a
  hard gate initially (per-TU model makes parity a different claim);
  PROPOSED review trigger: > 3× requires a written explanation in the
  report. Gate may be set by user ruling after first real numbers.
- **A-M4 (scaling):** T5 exponent p ≤ 1.2 (PROPOSED) for `peak_rss` vs
  input size, and `peak_rss / input_bytes` non-increasing across the
  largest three N values (fixed overheads amortise; amplification must
  not grow). A quadratic term anywhere fails this even if small-N
  numbers look fine.
- **A-M5 (reference machine):** T4 (self-compile, once it exists)
  `peak_rss` ≤ PROPOSED 50% of reference-machine usable RAM at default
  parallelism, leaving room for editor/OS/other work. Until T4 exists,
  evaluated on the largest available tier and labelled provisional.
- **A-M6 (OOM behaviour):** M5 tests pass at every tested limit; no
  crash, no partial output, no cache corruption, trilingual message.
- **A-M7 (regression):** > PROPOSED 5% median `peak_rss` growth on any
  tier in one commit requires named cause in the commit message
  (mirrors A-S6).

---

## 5. Axis 3 — Build-cache size caps

### 5.1 Purpose and threat model

An incremental build cache that grows without bound will eventually fill
a disk — on the reference machine class, sooner. Caps are therefore a
correctness-of-operations feature, not a nicety. Threats: many projects,
many branches/commits, generated-code churn, a runaway build loop, cache
corruption turning into unbounded re-creation, and multiple concurrent
compiler processes racing the same cache.

### 5.2 Design requirements

- **K1. Hard cap, always on.** The cache has a maximum size
  (`cache_bytes`, §1, counting *everything* under the cache root
  including index and temp files). There is no "unlimited" default;
  unlimited is an explicit user opt-in if offered at all.
- **K2. Cap resolution order:** command-line flag > environment variable >
  config file > built-in default (mirrors the resource-governance
  convention already established for TaleRender in standing memory:
  flags > env > config > defaults, effective limits printed, invalid
  values rejected with a standard error, never panic, never silent
  clamp). Flag/env/config names TBD; trilingual aliases per charter.
- **K3. Default cap formula (PROPOSED, needs user ratification):**
  `min(absolute_ceiling, fraction × free_disk_at_first_use)`, with both
  constants PROPOSED by implementer from measured T3/T4 cache footprints
  — i.e. the default is derived from data, then ratified, not guessed
  now. Until ratified, any shipped default is labelled provisional in
  `--help`/docs. A percentage-of-disk default must be computed once and
  stored, not recomputed per run (a shrinking disk must not silently
  shrink the cap and trigger mass eviction; conversely a growing disk
  must not silently raise it).
- **K4. Eviction policy:** least-recently-used by last *hit* time (not
  creation time), evicting whole entries (artifact + metadata together)
  until `cache_bytes ≤ cap − headroom`, where headroom accommodates the
  incoming entry. PROPOSED headroom: evict down to 90% of cap to avoid
  evicting on every insertion (hysteresis). Policy alternatives
  (size-weighted LRU, LFU) may be proposed with data; plain LRU is the
  baseline to beat.
- **K5. Enforcement points:** checked before inserting a new entry and at
  startup (a cap lowered between runs is enforced on next run, with a
  one-line notice). Enforcement must not run concurrently with itself:
  a lock file / OS file lock serialises eviction; other processes either
  wait (bounded) or skip caching for that invocation — never corrupt.
- **K6. Entry size limit:** a single entry larger than a PROPOSED
  fraction of the cap (e.g. > 25%) is not cached (or cached only by
  evicting everything else, if user opts in) — one giant artifact must
  not flush the entire cache. The decision is logged at verbose level.
- **K7. Accounting integrity:** the index's recorded sizes are verified
  against actual `size_alloc` on a sampled or full audit
  (`cache verify`-style command, name TBD); drift (crashes, manual
  deletion, partial writes) is repaired by trusting the filesystem, not
  the index. `cache_bytes` after any operation, including a killed
  process mid-insert, must be ≤ cap + one in-flight entry — and the next
  run's startup enforcement (K5) brings it back under cap.
- **K8. Atomic insertion:** entries are written to temp names and renamed
  into place; a crash leaves at worst an orphan temp file, which startup
  cleanup removes and accounting counts until removed. Readers never see
  a partial entry (a partial entry read as valid is a correctness bug,
  worse than any size bug).
- **K9. Key correctness (size-adjacent):** cache keys include compiler
  version/commit, flags affecting output, target, and input hashes.
  A stale hit is a wrong binary; caps work must never be "optimised" by
  weakening keys. Key format versioned; old-format entries are evictable
  first.
- **K10. User controls:** show cache size/entry count/hit rate; clear
  cache; set cap; disable cache for one invocation. All diagnostics
  trilingual. `pirbaba cache`-style subcommand naming TBD.
- **K11. Disk-full behaviour:** if the filesystem fills despite the cap
  (other consumers), insertion failure degrades to "build without
  caching" with a warning — never a failed build, never a corrupt entry.
  Tested with a small tmpfs/loop filesystem.
- **K12. No cache in surprising places:** cache root follows platform
  convention (e.g. `$XDG_CACHE_HOME/pirbaba` on Linux), is printed by a
  `where`-style query, and is never inside the source tree by default.

### 5.3 What is measured

- Cache footprint after cold build of each tier; after N incremental
  rebuilds with small edits; after branch-switch simulation (alternating
  two source states).
- Hit rate and wall-time saved warm vs cold (a cache that is capped but
  useless fails its purpose; size discipline and utility are reported
  together).
- Eviction behaviour under a deliberately tiny cap: correctness of
  builds (outputs byte-identical to no-cache builds) matters more than
  hit rate here.
- Enforcement overhead: time added to a no-op (fully cached) build by
  accounting/eviction checks.

### 5.4 Acceptance criteria (cache caps)

- **A-K1 (cap respected):** In all §6 cache tests, `cache_bytes` never
  exceeds cap + one in-flight entry, and is ≤ cap after any completed
  invocation. Measured externally (`du`/walk), not by trusting the
  compiler's own accounting — then the two are compared (K7).
- **A-K2 (correctness under pressure):** With cap set to a PROPOSED tiny
  value (e.g. smaller than one T3 entry), builds still succeed and
  outputs are byte-identical to cache-disabled builds.
- **A-K3 (concurrency):** ≥ 8 concurrent compiler processes sharing one
  cache, mixed hits/misses/evictions: no corruption, no deadlock
  (bounded wait), cap respected at quiescence, all outputs correct.
- **A-K4 (crash safety):** Kill -9 mid-insert and mid-eviction (fault
  injection or timed kills over many iterations): next run recovers,
  accounting repaired, no partial entry ever served.
- **A-K5 (utility):** Warm no-op rebuild and one-file-change rebuild
  times reported vs cold and vs Go (`go build` warm cache) and Rust
  (cargo incremental where applicable). PROPOSED gate: warm no-op ≤
  Go's warm no-op geomean ratio 1.5× over T2–T4 — the cache must earn
  its disk. (C has no standard build cache; ccache may be reported as
  an optional reference, labelled third-party.)
- **A-K6 (overhead):** Cap enforcement adds ≤ PROPOSED 2% to warm no-op
  wall time vs enforcement-disabled build of the same compiler.
- **A-K7 (config errors):** Invalid cap values (zero, negative,
  non-numeric, absurdly large) are rejected with a trilingual error and
  nonzero exit — never panic, never silent clamp (K2 convention).
  Zero is either an error or explicitly means "cache disabled"; pick
  one, document it, test it.

---

## 6. Test plan (concrete cases)

Each case names setup → action → assertion. Cases run locally (Pirbaba
standing order: local builds/tests, no CI) once a compiler exists; until
then they are the checklist the implementation is built against.

### 6.1 Binary size

1. **T0 floor:** build T0 all toolchains/configs → record §3.1 set;
   assert A-S1 once budget ratified.
2. **DCE probe:** T1 binary scanned for unused-stdlib symbols/strings →
   assert none (D1). Repeat with a stdlib area added but unused.
3. **Determinism:** two clean builds per tier → byte-identical (D5).
4. **Debug separation:** `size_debug` reported; stripped size unchanged
   whether or not debug was emitted then stripped.
5. **Scaling:** T5 at ≥ 4 N values → fit A-S5; assert no superlinear term.
6. **Trilingual cost:** D4 measurement recorded (informational, no gate —
   charter outranks size).

### 6.2 Memory/space

7. **Peak RSS matrix:** §4.1 set, ≥ 5 reps, median+max, cold cache,
   default jobs and `-j1` (A-M1…A-M3).
8. **Scaling:** T5 memory fit → A-M4.
9. **OOM ladder:** cgroup/`ulimit` at descending limits on T3 → M5
   behaviour at each rung; assert no crash/partial output/cache damage.
10. **Temp leakage:** kill compiler at randomised points (SIGINT,
    SIGTERM, SIGKILL) → temp dir empty or orphans cleaned next run (M7);
    SIGKILL orphans must be cleaned by next invocation's startup sweep.
11. **Interning probe:** T5 variant with one identifier repeated at
    scale → memory growth sublinear in repetitions (M2).
12. **Hostile input:** deeply nested expressions, huge literals, many
    modules (within stated language limits) → graceful diagnostic or
    success; never stack-overflow segfault without a diagnostic. Parser
    recursion limits, if any, are documented and trilingual.

### 6.3 Cache caps

13. **Cap enforcement:** fill cache past cap via repeated varied builds →
    A-K1 externally verified.
14. **Tiny cap:** A-K2 byte-identical outputs.
15. **Lowered cap:** build with large cap, rerun with small cap → startup
    enforcement + notice (K5).
16. **Concurrency:** A-K3.
17. **Crash injection:** A-K4.
18. **Disk full:** small tmpfs → K11 degradation, build succeeds.
19. **Config errors:** A-K7 matrix (flag/env/config each).
20. **Accounting audit:** manually delete/corrupt index entries and
    files → `verify` repairs; external `du` matches reported size (K7).
21. **Utility:** A-K5/A-K6 timings, cold vs warm vs no-cache.

### 6.4 Cross-axis

22. **Report completeness:** a release report missing any §7 field fails
    review mechanically — the template is the checklist.

---

## 7. Report template (per release / milestone)

```text
Pirbaba space report
  commit:            <hash>          corpus version: <v>
  machine:           <CPU, RAM, swap, OS, FS>
  toolchains:        gcc <v> | rustc <v> | go <v> | pirbaba <commit>
  commands:          <exact command lines per toolchain/config>

Binary size (size_stripped, bytes; release-strip; link mode: <...>)
  tier        pirbaba      gcc -O2      rustc        go
  T0          < >          < >          < >          < >
  T1..T4      < >          < >          < >          < >
  geomean ratio vs gcc / rustc / go (T1-T4):  < > / < > / < >
  T0 floor vs budget (D2):                    < > / <budget or TBD>
  section breakdown + size_debug:             <attached>
  scaling fit (A-S5):                         floor=< > k=< > residuals=< >

Compiler memory (peak_rss median/max, cold, default jobs; -j1 in notes)
  tier        pirbaba      gcc          rustc/cargo  go
  T1..T4      < >          < >          < >          < >
  geomean ratio vs gcc / rustc / go:          < > / < > / < >
  peak_rss/input_bytes, per tier:             < >
  scaling exponent p (A-M4):                  < >
  wall time alongside (charter compile-speed):<attached>

Build cache
  cap (effective, and source: flag/env/config/default): < >
  footprint after cold T3 / T4:               < > / < >
  warm no-op / one-file-change vs cold:       < > / < >
  hit rate:                                   < >
  cap tests A-K1..A-K7:                       pass/fail each, evidence link

Verdicts
  A-S1..A-S6, A-M1..A-M7, A-K1..A-K7: pass / fail / unverified (why)
  regressions vs previous report + named causes:
  open PROPOSED values awaiting user ruling:
```

"Unverified" is a first-class verdict. A blank or an estimate dressed as
a measurement is a defect in the report.

---

## 8. C / Rust / Go criteria summary

| Axis | vs C (gcc -O2) | vs Rust (release) | vs Go |
|---|---|---|---|
| Binary size (geomean T1–T4, stripped) | Report always; PROPOSED gate ≤ 2.0× (A-S2) — safety + trilingual costs named, not hidden | PROPOSED gate ≤ 1.0× (A-S3) — same safety class, same size class | PROPOSED gate ≤ 1.0× (A-S4) — DCE vs runtime/GC floor |
| Compiler peak RSS (geomean T1–T4, cold) | Report; review trigger > 3× (A-M3) — per-TU vs whole-program models both shown | PROPOSED gate ≤ 1.0× (A-M2) | PROPOSED gate ≤ 1.5× (A-M1) — Go is the compile-speed reference; memory stays in class |
| Scaling (T5) | Same exponent/amplification criteria for all; any toolchain's superlinear blow-up is reported as a finding about that toolchain, not used to excuse Pirbaba's | ← | ← |
| Build cache | No standard cache; ccache optional, labelled third-party | Cargo incremental/fingerprint behaviour as reference | `go build` cache is the utility reference (A-K5); Go cache trimming (`go clean -cache`, size-based trimming in newer Go) noted with version |
| Floor (T0) | C floor is the near-zero reference | Rust floor incl. panic machinery (unwind vs abort shown) | Go floor incl. runtime/GC — the cautionary tale D1/D2 exist to avoid |

All gates are PROPOSED until the user ratifies them against first real
numbers. Ratification, tightening, or loosening is recorded with date
and reason; gates never move silently to accommodate a regression.

---

## 9. Open questions for the user (rulings needed, not assumed)

1. **D2 runtime-floor budget** and A-S2's 2.0× — ratify after first T0/T1
   measurements, or set an absolute ambition now?
2. **Default link mode** (dynamic vs static) — drives every size number.
3. **M6 default memory cap** — unlimited, or a fraction of physical RAM?
4. **K3 default cache cap** constants — derive from measured footprints
   then ratify (recommended), or fix absolute values now?
5. **Panic strategy** (unwind vs abort-style) — size/memory cost either
   way; interacts with A-S3 comparison fairness.
6. **Cache location/name and subcommand naming** (K10/K12), trilingual
   forms included.

## 10. Non-goals

- No size/memory claims for platforms other than the measured one
  (x86-64 Linux first, per bootstrap); other targets get their own rows.
- No micro-optimisation of benchmark programs to flatter ratios (C2).
- Compressed size (UPX-style packers etc.) is out of scope as a headline
  metric; `size_compressed` is informational only.
- This slice does not set runtime speed criteria (charter's gcc -O2
  geomean governs) or compile-time criteria beyond reporting wall time
  alongside memory (§4.1) — but a space "win" bought by violating those
  is not a win and must be flagged where the numbers meet.
