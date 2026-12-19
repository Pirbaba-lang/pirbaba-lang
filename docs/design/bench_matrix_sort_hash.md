# 73 — Benchmark Matrix / Sort / Hash / Primes (v2)

Status: **specification only.** No benchmark in this document has been run for
this slice, and no measured result is claimed anywhere in it. Every number
below is one of exactly three things, and is labelled as such:

1. a **workload parameter** (input size, seed, repetition rule),
2. a **mathematically known expected value** used as a correctness oracle
   (e.g. a prime count), or
3. a **proposed acceptance threshold** that a future run must meet — a target
   to be ratified, not a result.

Any future results document must report measured numbers separately, with the
environment record of §6 attached. A ratio quoted without that record is not
a result under this spec.

Charter hooks (from `CHARTER.md`): "Fast as C — measured vs gcc -O2 every
step, geomean reported, no claim without numbers"; "Compile fast as Go —
measured compile time every step"; "Memory-safe as Rust — ownership/borrow,
no null, bounds-checked, unsafe explicit"; "Trilingual 1:1:1".

---

## 1. Purpose and non-goals

### 1.1 Purpose

Define four small, auditable benchmark workloads — dense matrix multiply,
sorting, hashing (hash function + hash table), and prime sieve — each
implemented **equivalently** in Pirbaba, C, Rust, and Go, so that:

- runtime speed can be compared against C (gcc -O2) and Rust,
- compile time can be compared against Go (and reported for all four),
- correctness is proven by checksum equality *before* any timing is trusted,
- a reader can diff the four implementations line-by-line and confirm they
  do the same work.

### 1.2 Non-goals

- Not a general performance suite: no I/O, networking, GC-pressure, string,
  or concurrency workloads in this slice.
- Not a "best possible" contest: no SIMD intrinsics, no BLAS, no threads,
  no GPU in the baseline track (§3.4 defines separate, clearly-labelled
  tracks for stdlib/optimised variants; tracks are never mixed in one ratio).
- Not a microbenchmark of individual language features (dispatch, bounds
  checks in isolation, etc.). Those need their own specs.
- No claim about Pirbaba's current speed or compile time is made or implied.

---

## 2. The four workloads at a glance

| # | Workload | Core operation | Baseline algorithm (identical in all 4 languages) | Correctness oracle |
|---|----------|----------------|---------------------------------------------------|--------------------|
| B1 | Matrix | Dense `C = A · B`, f64 | Naive triple loop, `i,k,j` order, row-major | Checksum of `C` (§5.1) equal across languages within tolerance rule |
| B2 | Sort | Sort `i64` array ascending | Hand-written introsort-free quicksort, specified pivot/partition (§5.2) | Sortedness scan + permutation checksum |
| B3 | Hash | FNV-1a 64 over byte buffer; open-addressing table insert/lookup | Specified hash, specified probing (§5.3) | Hash value + lookup hit/miss counts equal exactly |
| B4 | Primes | Sieve of Eratosthenes, odd-only | Byte-array sieve, specified marking order (§5.4) | Prime count π(n) equals known value; sum-of-primes checksum equal |

Each workload is a standalone program with the same CLI and output contract
(§4). There is no shared library code between languages; equivalence is by
specification and audit, not by linking.

---

## 3. Equivalence rules (the fairness contract)

A comparison is valid under this spec only if all rules in this section hold.
Violating any rule invalidates the run; it does not get "adjusted for".

### 3.1 Same work

1. **Same algorithm, same loop order, same data layout.** Pseudocode in §5 is
   normative. Translating it into each language must preserve: iteration
   order, element types and widths, allocation points (one allocation per
   buffer, outside the timed region unless §5 says otherwise), and the set
   of arithmetic operations. No strength reduction by hand in one language
   only (e.g. pointer-walking in C while indexing in Pirbaba) in the
   baseline track.
2. **Same input, generated identically.** Inputs are generated inside each
   program by the specified PRNG (§4.3) from a seed passed on the command
   line, so no file I/O is timed and no language gets a "nicer" input.
   Generation is outside the timed region; its output is checksummed and
   reported so identical input is provable, not assumed.
3. **Same output obligation.** Every program must compute and print the
   checksum defined in §5. The checksum must depend on every element of the
   result, so dead-code elimination of the workload is impossible without
   changing the printed value. Printing happens after the timed region.
4. **No precomputation.** No lookup tables beyond what §5 specifies, no
   caching results across repetitions inside one process (§4.2: fresh input
   per repetition or explicit re-initialisation, specified per workload),
   no compile-time evaluation of the workload (seed is a runtime argument
   precisely to prevent this).

### 3.2 Same machine conditions

5. All four programs run on the same machine, same OS session, interleaved
   (§6.3), never "C in the morning, Pirbaba after lunch".
6. Single-threaded baseline: no language may spawn threads, and runtimes
   that default to parallelism must be constrained and the constraint
   recorded (e.g. `GOMAXPROCS=1` for Go baseline; the equivalent Pirbaba
   setting if/when one exists). GC settings for Go are recorded, not
   secretly tuned; a GC-tuned variant belongs to the optimised track.
7. CPU frequency behaviour is recorded, not assumed (§6.1). If the machine
   cannot pin frequency, that limitation is stated in the results, and
   interleaving (§6.3) is the mitigation.

### 3.3 Safety asymmetry — disclosed, not hidden

8. Pirbaba and Rust baselines keep bounds checks and use no `unsafe`
   (Pirbaba: no explicit-unsafe construct; Rust: `#![forbid(unsafe_code)]`
   in the bench crate). C and Go baselines are written in their ordinary
   safe-ish style (C: indexed access, no raw pointer arithmetic tricks in
   baseline; Go: ordinary slices).
9. This asymmetry is part of what is being measured — the charter claims
   "memory-safe as Rust" *and* "fast as C", so the baseline must price the
   safety in, not remove it. An additional **unsafe track** (Rust `unsafe`
   unchecked indexing, Pirbaba explicit-unsafe if it exists, C pointer
   loops) may be reported separately to show the cost of the checks, but
   unsafe-track numbers must never be substituted for baseline numbers in
   any headline ratio.

### 3.4 Tracks

| Track | Meaning | Compared against |
|-------|---------|------------------|
| `baseline` | §5 algorithm hand-written in each language, safety on | The headline C/Rust/Go criteria (§8) |
| `stdlib` | Each language's standard sort / hash map / etc., where one exists | Reported for context only; never ratioed against another language's `baseline` |
| `unsafe` | §3.3 item 9 variants | Reported for context only |

Matrix and primes have no meaningful stdlib track in this slice (no BLAS);
sort and hash do (§5.2.4, §5.3.4). If Pirbaba has no stdlib sort/hash map
yet, its stdlib cell is reported as `not-available`, never filled with the
baseline number.

### 3.5 Trilingual rule

10. The Pirbaba implementation exists in English, Bangla-script, and
    Banglish source forms, differing only in keywords/identifiers per the
    1:1:1 rule. Timing is measured on one canonical form (record which).
    The other two forms must compile and produce the identical checksum on
    the small tier (§7); they are correctness-checked, not separately
    timed, and any compile-time difference between forms is reported if
    observed, not assumed to be zero.

---

## 4. Harness contract

### 4.1 Program CLI and output

Every workload program, in every language, accepts:

```
<prog> --size <N> --seed <u64> --reps <R>
```

- `--size` selects the workload size parameter defined in §5 (matrix
  dimension, element count, byte count / entry count, sieve limit).
- `--seed` is required (no default) so a run can never silently use a
  compile-time-known input.
- `--reps` is the number of timed repetitions performed inside the process
  after warmup (§6.2); the harness may instead invoke the process per
  repetition — whichever mode is used is recorded, and the same mode is
  used for all four languages.

Each program prints exactly one machine-readable line to stdout:

```
bench=<b1|b2|b3|b4> lang=<pirbaba|c|rust|go> track=<baseline|stdlib|unsafe> size=<N> seed=<u64> input_checksum=<u64> result_checksum=<u64> reps=<R> times_ns=<comma-separated per-rep nanoseconds>
```

Rules:

- `times_ns` are measured inside the process with a monotonic clock around
  the workload region only (excluding input generation, allocation of input,
  and printing). The clock source per language is recorded in the results
  (e.g. `clock_gettime(CLOCK_MONOTONIC)`, `std::time::Instant`, Go
  `time.Since`, Pirbaba equivalent — to be named when it exists).
- Checksums are unsigned 64-bit, printed in decimal.
- Any diagnostic goes to stderr. A non-zero exit, a missing field, or a
  checksum mismatch (§7) fails the whole run; partial timings are discarded,
  not averaged in.
- Process startup time is **not** in `times_ns`. It is measured separately
  by the harness (wall time of `--size` minimal invocation) and reported as
  its own row, because Go/Rust/C/Pirbaba startup costs differ and hiding
  them inside or outside the workload silently would both be misleading.

### 4.2 Repetition hygiene

Per repetition, the workload must start from an equivalent state:

- B1: `C` is zeroed before each rep (zeroing outside the timed region);
  `A`, `B` unchanged.
- B2: the array is re-copied from the pristine generated array before each
  rep (copy outside the timed region); sorting an already-sorted array is a
  different workload and must never be timed by accident.
- B3: hash-function part re-reads the same buffer (read-only, no reset
  needed); table part builds a fresh table per rep — allocation and
  insertion are the workload, so they are inside the timed region (§5.3).
- B4: the sieve array is re-initialised before each rep (outside the timed
  region; the marking loop is the workload).

### 4.3 Input generation (normative PRNG)

All generated inputs derive from this exact generator, implemented
identically in each language (wrapping `u64` arithmetic):

```
state = seed  (seed must be non-zero; harness rejects 0)
next_u64():
    state ^= state >> 12
    state ^= state << 25
    state ^= state >> 27
    return state * 2685821657736338717   (wrapping)
```

(xorshift64*.) Derived values:

- `i64` element: `next_u64()` reinterpreted as signed.
- Bounded value in `[0, bound)`: `next_u64() % bound` (modulo bias is
  acceptable here because it is identical in all languages; it must not be
  "fixed" in one language only).
- `f64` element in `[-1, 1)`: take the top 53 bits,
  `((next_u64() >> 11) as f64) * (1.0 / 9007199254740992.0) * 2.0 - 1.0`,
  evaluated in exactly that order.
- Byte: low 8 bits of `next_u64()`.

Input checksum: FNV-1a 64 (§5.3.1 constants) over the generated input in
generation order (for f64/i64, over the little-endian bytes of each element).
This makes "same input" a checkable fact in the output line.

### 4.4 Proposed file layout (to be created by a future slice, not this one)

```
bench/
  README.md            -- how to run; points at this spec
  harness/             -- runner + results summariser (language of harness recorded)
  b1_matrix/{pirbaba,c,rust,go}/
  b2_sort/{pirbaba,c,rust,go}/
  b3_hash/{pirbaba,c,rust,go}/
  b4_primes/{pirbaba,c,rust,go}/
  results/             -- dated result files with environment records; never overwritten
```

This document creates none of these; it only fixes the contract they must
satisfy.

---

## 5. Workload specifications

Sizes below are **parameters**, chosen so each tier is expected to be
measurable (well above clock resolution) without being slow to iterate on.
If a tier turns out unmeasurable or impractically slow on the test machine,
the size is changed by amending this spec — for all languages at once —
never per language.

| Tier | B1 matrix dim | B2 sort count | B3 hash bytes / table entries | B4 sieve limit |
|------|--------------|---------------|-------------------------------|----------------|
| S (correctness + smoke) | 64 | 10,000 | 65,536 / 10,000 | 100,000 |
| M (headline) | 512 | 1,000,000 | 16,777,216 / 1,000,000 | 10,000,000 |
| L (stress, optional) | 1024 | 10,000,000 | 67,108,864 / 10,000,000 | 100,000,000 |

Headline ratios (§8) use tier M. Tier S exists for fast correctness and
trilingual checks. Tier L is run only when a claim specifically needs it
(e.g. cache behaviour), and is labelled as such.

### 5.1 B1 — Matrix multiply (f64)

**Algorithm (normative).** Row-major `A`, `B`, `C`, each `n × n` f64,
single flat allocation each. `A` and `B` filled from the PRNG (§4.3) in
row-major order, `A` first, then `B`. Timed region:

```
for i in 0..n:
    for k in 0..n:
        aik = A[i*n + k]
        for j in 0..n:
            C[i*n + j] += aik * B[k*n + j]
```

`i,k,j` order is specified (rather than `i,j,k`) so the baseline is
cache-reasonable in every language identically; an `i,j,k` variant may be
reported as an extra row but is not the headline. No fused multiply-add
intrinsics by hand; whether each compiler contracts `a*b+c` into FMA is a
compiler-flag matter recorded under §6.4 (C: `-ffp-contract` setting must be
stated explicitly, not left as a silent default; Rust/Go/Pirbaba: state the
equivalent behaviour if known, else state "unknown" — never guess).

**Checksum.** FNV-1a 64 over the little-endian bytes of `C` in row-major
order, plus, reported on stderr for diagnosis, the plain sum of all `C`
elements printed with enough digits to compare. Because floating-point
summation order is fixed by the loop order above, results should be
bit-identical across languages *if* FMA contraction and precision match;
if checksums differ, §7.2's tolerance procedure decides whether the run is
valid — timings from a run with unexplained checksum divergence are void.

**What it probes.** Floating-point throughput, inner-loop codegen,
bounds-check cost in a hot loop, auto-vectorisation (allowed — it is what a
real compiler does; whether it happened is reported from compiler remarks
where available, not asserted).

### 5.2 B2 — Sort (i64)

**5.2.1 Input.** `count` i64 values from the PRNG (§4.3), full range
(includes negatives; duplicates expected and allowed). One pristine copy;
each rep sorts a fresh copy (§4.2). Additional input shapes, same count,
reported as separate rows because quicksort behaviour depends on shape:
`random` (headline), `sorted`, `reversed`, `few-unique` (values in
`[0, 16)` via bounded generation). Shape is a `--shape` argument added to
the §4.1 CLI for this workload, and appears in the output line.

**5.2.2 Algorithm (normative baseline).** Hand-written quicksort:

- Pivot: median-of-three of first, middle, last element of the subarray.
- Partition: Lomuto scheme, pivot moved to the end, single scan, `<=`
  comparison (specified because `<` vs `<=` changes behaviour on
  duplicates, hence the `few-unique` shape).
- Recursion on both partitions; subarrays of length `< 16` finished with
  insertion sort (specified threshold, same everywhere).
- No tail-call or explicit-stack transformation in one language only;
  recursion depth is part of the workload. Worst-case shapes (`sorted`,
  `reversed`) are exactly why median-of-three is specified.

Any language whose baseline sort differs in pivot, partition, or threshold
is not running B2 baseline, whatever its speed.

**5.2.3 Checksum / oracle.** After sorting: (a) scan asserts
non-decreasing order — failure exits non-zero; (b) `result_checksum` is
FNV-1a 64 over the sorted array's little-endian bytes. Because the sorted
permutation of a multiset is unique, checksums must match **exactly**
across languages for the same seed/shape/size. Also report the pre-sort
permutation checksum (sum of elements wrapping, and xor of elements) so a
"sort" that drops or invents elements is caught even if order looks right.

**5.2.4 Stdlib track.** Each language's standard sort (C `qsort`, Rust
`sort_unstable`, Go `slices.Sort`, Pirbaba stdlib when it exists), same
inputs and oracles, labelled `track=stdlib`. `qsort`'s comparator-call
overhead is part of its result and is noted, not compensated for.

**What it probes.** Branch-heavy integer code, recursion, bounds checks
under data-dependent access, comparison inlining.

### 5.3 B3 — Hash

Two parts, timed and reported separately; never blended into one number.

**5.3.1 B3a — Hash function.** FNV-1a 64 over a generated byte buffer:

```
h = 14695981039346656037            (offset basis)
for each byte b:  h = (h ^ b) * 1099511628211   (wrapping; FNV prime)
```

Timed region is the loop only. `result_checksum` is the final `h` itself,
which must match exactly across languages. This is deliberately a
byte-at-a-time, dependency-chained loop: it probes integer multiply/xor
latency and loop overhead, not memory bandwidth, and must be described
that way in any results summary (not as "hashing speed" in general).

**5.3.2 B3b — Hash table.** Hand-written open-addressing table, identical
in all languages:

- Keys: `entries` distinct u64 keys generated from the PRNG; duplicates
  during generation are skipped by regenerating (generation is untimed;
  the key list is fixed before timing, and its checksum is the input
  checksum). Values: the key's index as u64.
- Capacity: smallest power of two `>= 2 * entries` (load factor ≤ 0.5 by
  construction; no resizing during the workload, so resize policy is not
  silently part of the measurement).
- Slot index: `hash(key) & (capacity - 1)` where `hash` is the splitmix64
  finaliser, specified exactly:

  ```
  z = key + 0x9E3779B97F4A7C15
  z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9
  z = (z ^ (z >> 27)) * 0x94D049BB133111EB
  hash = z ^ (z >> 31)          (all wrapping u64)
  ```

- Probing: linear (`+1 mod capacity`). Empty slot marked by a separate
  occupancy byte array (so key `0` is a valid key; no sentinel-key trick
  in one language only).
- Timed region, two phases reported separately:
  1. **Insert** all keys.
  2. **Lookup**: every inserted key (must hit), then an equal number of
     generated non-inserted keys (must miss; generated untimed, verified
     absent against the key list untimed). Lookup order is generation
     order, identical everywhere.
- `result_checksum`: FNV-1a 64 over, in order, each lookup's returned
  value (or a specified miss marker `0xFFFFFFFFFFFFFFFF`) as little-endian
  bytes; hit and miss counts printed on stderr and required to equal
  `entries` each.

**5.3.3 What it probes.** Random-access memory behaviour, probing loops,
bounds checks on data-dependent indices, allocator behaviour for the
table allocation (one allocation per array; allocation inside the timed
insert phase, stated openly).

**5.3.4 Stdlib track.** Each language's standard hash map (Rust
`HashMap` with its default hasher — the hasher difference must be stated
in the results, since it is not the §5.3.2 hash; Go `map[uint64]uint64`;
C: no standard hash map — cell reported `not-available`, never substituted
with a third-party library without amending this spec; Pirbaba stdlib when
it exists). Same keys, same hit/miss obligations.

### 5.4 B4 — Primes (sieve)

**Algorithm (normative).** Odd-only byte-array sieve up to `limit`:

- Array `is_composite` of `limit/2` bytes (index `i` represents number
  `2i + 1`); zero-initialised before each rep, outside the timed region.
- Timed region:

  ```
  i = 3
  while i * i <= limit:
      if not is_composite[i/2]:
          step = i
          start = i * i
          for j = start; j <= limit; j += 2*step:
              is_composite[j/2] = 1
      i += 2
  ```

  (Integer division by 2 of odd numbers, exactly as written; no bit-packing
  in the baseline — a bit-packed variant is an extra row, not a silent
  substitution, because it changes the memory traffic being measured.)
- After the timed region: count primes (including 2) and compute
  `result_checksum` as FNV-1a 64 over each prime as little-endian u64 in
  increasing order. Counting/checksumming is untimed and identical
  everywhere.

**Oracle (known values, not measurements).** π(100,000) = 9,592;
π(10,000,000) = 664,579; π(100,000,000) = 5,761,455. A run whose count
differs is wrong regardless of speed, and its timings are void. Checksum
must additionally match exactly across languages.

**What it probes.** Strided byte writes, loop codegen for non-unit stride,
bounds checks, cache behaviour at tier L.

---

## 6. Measurement methodology

### 6.1 Environment record (mandatory with every result set)

- Machine: CPU model, core count, RAM; OS and kernel version.
- CPU frequency policy (governor / boost state) as observed; whether the
  process was pinned to a core, and to which.
- Compiler/interpreter versions exactly as reported by each tool
  (`gcc --version`, `rustc --version`, `go version`, Pirbaba version/commit).
- Full build commands (§6.4), binary sizes, and source commit/hash of the
  bench tree.
- Date, and anything else running on the machine that could not be stopped.
  "Quiet machine" is a claim that must be supportable, not a default.

### 6.2 Warmup and repetitions

- At least 3 warmup repetitions (untimed, same size/seed path) before timed
  reps, to absorb page faults, lazy allocation, and frequency ramping.
  Warmup count is recorded.
- Timed reps: enough that the total timed duration per program is at least
  ~1 second **or** at least 15 reps, whichever comes first, capped so a
  full four-language tier-M run stays practical; the actual rep count is in
  every output line. (These are methodology parameters, not results.)
- Report **median** as the headline statistic, plus min, max, and
  interquartile range. Mean alone is not acceptable (outliers from OS noise
  are expected and must be visible, not averaged away). No rep is discarded
  silently; if a filtering rule is ever used, it is stated in the results
  and applied identically to all languages.

### 6.3 Interleaving and order effects

- Languages are interleaved round-robin (e.g. C, Rust, Go, Pirbaba, C, Rust,
  …) across process invocations, with the starting language rotated between
  rounds, so thermal or background drift is spread across languages rather
  than loaded onto the last one run.
- The same seed set is used for every language. At least 3 distinct seeds
  per workload at tier M for headline claims, reported per-seed and pooled;
  a single seed is a smoke test, not a headline.

### 6.4 Build configuration (baseline track)

| Language | Baseline build | Must be recorded |
|----------|----------------|------------------|
| C | `gcc -O2 -std=c11 -Wall -Wextra` (charter: gcc -O2 is the reference) | `-march` setting (default vs `-march=native` — pick one per result set, state it, apply the equivalent intent to others where the concept exists); `-ffp-contract` setting |
| Rust | `rustc -O` (opt-level 2) or Cargo `--release` with opt-level stated; `panic` strategy stated | overflow-checks setting (baseline: off only if that is the stated release default; if on, say so — it changes what is being priced); `target-cpu` |
| Go | `go build` with default flags; `GOMAXPROCS=1` at run time for baseline | Go version; any `GOFLAGS`/`-gcflags` (baseline: none beyond defaults) |
| Pirbaba | The compiler's optimised/release mode, whatever it is called when it exists | Exact flags, optimisation level, bounds-check setting (baseline: checks **on**, per §3.3), target CPU setting |

Rules: no language gets `-march=native`-class tuning while another is left
at a generic baseline in the same result set. LTO, PGO, and similar are
optimised-track material unless enabled for all languages that support an
equivalent and stated in the headline. Debug/assert builds are never timed.

### 6.5 Compile-time measurement

- Measured separately from runtime, for each workload program and each
  language: wall time of a clean build (build directory removed / cache
  state stated — Go and Rust caches make "clean" ambiguous, so the exact
  procedure per language is written in the results).
- At least 5 clean builds per program/language; report median and range.
- Both **cold** (caches cleared where the toolchain allows) and **warm**
  (no-op / incremental rebuild) numbers are reported and labelled; they
  answer different questions and must not be merged.
- Compile time is reported per program and as the sum over the four
  workloads. Source line counts per implementation are reported alongside,
  so a compile-time difference caused by simply having less code is visible.
- Pirbaba compile time includes every stage the user waits for (parse,
  check, codegen, assemble/link steps it invokes); excluding a stage
  because it is "external" (e.g. invoking a system linker) is allowed only
  if the same exclusion is applied and stated for every language.

### 6.6 Memory and size (reported, not headline)

- Peak RSS per program at tier M (measured by the harness, method stated),
  and binary size on disk. These are context rows; §8 sets no threshold on
  them in this slice, but a large regression must be visible rather than
  discovered later.

---

## 7. Correctness gates (run before any timing is believed)

### 7.1 Gate list

1. **Small-tier oracle check.** Every program at tier S produces the §5
   oracle result: B4 count equals π(100,000) = 9,592; B2 sortedness scan
   passes and permutation checksum matches input; B3 hit/miss counts exact;
   B1 checksum recorded for cross-language comparison.
2. **Cross-language checksum equality.** For identical size/seed/shape,
   `input_checksum` is identical in all four languages (proves same input),
   and `result_checksum` is identical for B2, B3, B4 (exact integer
   workloads). B1 follows §7.2.
3. **Determinism.** Same program, same arguments, run twice: identical
   checksums (times will differ; checksums must not).
4. **Seed sensitivity.** Changing only `--seed` changes `input_checksum`
   (guards against a program ignoring the seed and timing a fixed input).
5. **Trilingual check (§3.5).** Bangla-script and Banglish Pirbaba forms
   compile and match the canonical form's checksums at tier S.
6. **Tamper / negative tests** (harness-level, run once per harness change):
   a deliberately corrupted checksum in a fake output line is rejected; a
   program exiting non-zero voids the run; a missing output field voids the
   run. The harness must be shown to fail loudly, not just to succeed.
7. **Equivalence audit.** A human (or reviewing agent) diffs the four
   implementations of each workload against §5 pseudocode and signs off in
   the results file: same algorithm, loop order, types, allocation points,
   no extra work, no missing work. Timing without this sign-off is
   unpublished draft data.

### 7.2 B1 floating-point divergence procedure

If B1 checksums differ across languages: first check the §6.4 FMA-contraction
records. If contraction settings explain it, either align the settings and
re-run, or publish both variants labelled. If unexplained, compare the
stderr element sums: a relative difference at the level of accumulated
rounding (to be quantified in the results, with the actual values shown)
may be accepted with a written justification; anything larger voids the
run. Under no circumstances is a checksum mismatch silently ignored because
the timings "looked fine".

---

## 8. Acceptance criteria vs C / Rust / Go

These are **proposed thresholds for a future measured run to meet**, stated
now so the goalposts cannot move after numbers exist. They require user
ratification before being treated as pass/fail gates; until then they are
the spec's recommendation. Ratios are `Pirbaba median / reference median`
per workload at tier M, baseline track, pooled over the §6.3 seed set;
geomean is over the four workloads (B3 counts once, using the mean of the
B3a and B3b ratios — stated here so it cannot be chosen post hoc).

### 8.1 Runtime vs C (gcc -O2) — "fast as C"

- Geomean ratio **≤ 1.10** proposed as the "fast as C" bar for this suite.
- No single workload ratio **> 1.25** (a good geomean must not hide one
  broken workload).
- Meeting the geomean while failing a single-workload cap is reported as
  "geomean met, cap failed on <workload>", never as an unqualified pass.

### 8.2 Runtime vs Rust — safety peer

- Geomean ratio **≤ 1.10** proposed, same per-workload cap **≤ 1.25**,
  with both baselines bounds-checked and `unsafe`-free (§3.3). This is the
  comparison that prices Pirbaba's safety model against the incumbent one.
- The unsafe-track numbers (§3.4) are reported alongside to show how much
  of any gap is bounds checks versus other codegen; they do not change
  pass/fail.

### 8.3 Compile time vs Go — "compile fast as Go"

- Median clean-build time (§6.5, cold procedure as recorded), summed over
  the four workload programs: Pirbaba **≤ 2.0×** Go proposed as the initial
  bar, tightening to **≤ 1.0×** as the stated endgame target. Both numbers
  are targets, not measurements; which bar applies is decided by the user
  before the run that is judged against it.
- Per-program compile times are always published, so a sum that passes by
  hiding one slow program is visible.
- C and Rust compile times are reported in the same table for context
  (Rust in particular is the cautionary reference), with no threshold.

### 8.4 Correctness and honesty criteria (non-negotiable, not ratios)

- All §7 gates pass in the same run that produces headline timings.
- Pirbaba baseline sources contain no unsafe construct and no disabled
  bounds checks; if either appears, the run is reclassified to the unsafe
  track retroactively.
- Results publish: environment record (§6.1), build commands (§6.4), all
  medians with spread (§6.2), per-seed data or a link to the raw output
  lines, compile-time table (§6.5), RSS/binary-size rows (§6.6), and the
  equivalence-audit sign-off (§7.1 item 7). A headline ratio without these
  is not an accepted result under this spec.
- Regressions: once a result set is accepted, a later run whose geomean
  ratio vs C worsens beyond the run-to-run spread established in §6.2 is
  reported as a regression in the same place the improvement would have
  been reported. (The numeric spread is whatever the accepted runs
  measured; this spec invents none.)

### 8.5 What "acceptance" does not mean

Passing §8.1–8.3 on these four workloads supports the narrow claim
"Pirbaba is within the stated factor of C/Rust runtime and Go compile time
**on B1–B4 baseline, tier M, on the recorded machine**." It does not support
unqualified "fast as C" marketing claims, claims about other workloads
(I/O, strings, concurrency, large programs), or claims on other hardware.
Results summaries must carry the narrow wording.

---

## 9. Risks and known traps

- **Dead-code elimination / constant folding:** mitigated by runtime seed +
  checksum obligation (§3.1); audit (§7.1.7) confirms the checksum truly
  depends on the full result.
- **Auto-vectorisation asymmetry:** one compiler vectorising B1's inner loop
  while another does not is a legitimate compiler difference, but it must
  be *known and stated*, not discovered later as the whole explanation.
  Compiler optimisation remarks are captured where available.
- **Allocator differences (B3b, B2 copies):** allocation inside timed
  regions is stated per workload; if allocator behaviour dominates a
  result, that is reported as the finding, not tuned away per language.
- **Go GC / runtime background work:** baseline constrains `GOMAXPROCS=1`
  and records GC settings (§3.2); a GC pause inside a rep shows up in the
  spread (§6.2) and must not be trimmed silently.
- **Thermal drift on long tier-L runs:** interleaving (§6.3) plus
  environment record; tier L is optional precisely because it stresses
  this.
- **Benchmark-specific tuning:** optimising the compiler *for these four
  programs* (pattern-matching them) invalidates the suite's purpose. General
  optimisations that happen to help are the point; special-casing is
  cheating and, if found in audit, voids the result set.
- **Small-program compile time ≠ large-program compile time:** §8.3 judges
  only these programs. A separate spec is needed before claiming anything
  about compiling large Pirbaba programs vs Go.

---

## 10. Open questions for the user

1. Ratify or adjust the proposed thresholds in §8.1–8.3 (1.10 geomean,
   1.25 per-workload cap, 2.0× → 1.0× compile-time bars).
2. Baseline `-march` policy (§6.4): generic baseline for portability, or
   `-march=native`-equivalent for all languages to measure best codegen?
3. Which Pirbaba source form is the canonical timed form (§3.5)?
4. Is tier L in scope for the first measured run, or M-only until the
   harness is trusted?
5. Where do accepted results live long-term (repo `bench/results/` as
   proposed in §4.4, or elsewhere), and who signs the equivalence audit?

---

## 11. Summary

Four workloads, one algorithm each, four equivalent implementations, checksum
equality before timing, interleaved measurement with published spread,
compile time judged against Go, runtime judged against gcc -O2 C and
bounds-checked Rust, safety priced in rather than removed, and no number in
this document presented as a measurement. The next slice that implements
this spec must produce the §4.4 tree, pass every §7 gate, and only then
report ratios against the §8 criteria the user has ratified.
