# 94 — Bootstrap Step Sequence and Triple Gates (v2)

Status: **SPECIFICATION ONLY — UNIMPLEMENTED.**
Date basis: repository state observed for this slice: `CHARTER.md`, `README.md`,
and empty `asm/`, `bench/`, `docs/design/`, `tests/` directories. There is no
compiler, no assembly seed, no benchmark harness, no test corpus, and no
measurement result in the repository. Nothing in this document is a claim
that Pirbaba is currently as fast as C, as memory-safe as Rust, or as fast
to compile as Go. Those are goals to be proven step by step, or reported
as not proven.

Governing charter (from `CHARTER.md`, paraphrased only for reference):
trilingual English = Bangla script = Banglish 1:1:1 with no subset;
fast as C measured against `gcc -O2`; memory-safe as Rust
(ownership/borrow, no null, bounds-checked, explicit `unsafe`);
compile as fast as Go, measured; assembly-written bootstrap seed;
self-hosting endgame; accurate over volume; bootstrap only, then ask
the user for direction.

---

## 1. The one rule

**No step starts until the previous step's gate is green, and no step is
"done" until its own gate is green.**

Every step gate has four legs, all mandatory:

| Leg | Question it answers | Failure meaning |
|---|---|---|
| **Correctness** | Does it do the right thing on the step's corpus? | Stop. Fix or shrink the step. |
| **C-speed** | Is generated code within this step's runtime budget vs `gcc -O2`? | Stop. No new features on a slow base. |
| **Rust-safety** | Are the step's safety invariants enforced and tested negatively as well as positively? | Stop. Safety debt is not carried forward. |
| **Go-compile** | Is compile time within this step's budget vs the Go baseline? | Stop. Compile-time regressions are bugs, not polish. |

Rules that make the rule real:

1. **No waivers by narrative.** A gate is green only with recorded numbers
   and recorded test output (Section 6). "Should be fast" is red.
2. **No partial credit across legs.** Fast but unsafe is red. Safe but
   3× slower than budget is red. Correct but compiles slowly is red.
3. **Regression = red, retroactively.** If a later step breaks an earlier
   gate, work returns to the earlier step until it is green again.
   Earlier corpora and benchmarks are re-run at every step, in full.
4. **Shrink, don't skip.** If a step cannot pass, the step is split into
   smaller steps, each with its own gate. The gate is never lowered
   silently; a threshold change requires an explicit recorded decision
   with the old and new numbers side by side.
5. **Feature freeze inside a step.** Only the named deliverable of the
   current step is built. Discoveries for later steps are written down,
   not implemented.
6. **Honest labelling.** Until the final gate (Step 12) is green, every
   report says "bootstrap in progress, step N of 12, gates: …" and never
   "fast as C / safe as Rust / compiles like Go" without the numbers
   for the exact corpus measured.

### 1.1 What the three comparisons can and cannot mean

These definitions are part of the spec; changing them changes the claim.

- **"Fast as C"** = on the shared benchmark corpus (Section 5.2), the
  geometric mean of Pirbaba runtime ÷ `gcc -O2` runtime for equivalent
  programs is ≤ 1.00 at the final gate, with per-benchmark ratios also
  reported (a good geomean must not hide a 5× outlier). It is a claim
  about that corpus on that machine, not about all possible programs.
- **"Memory-safe as Rust"** = the safe subset of Pirbaba enforces, by
  compile-time rejection or guaranteed runtime trap, the same classes
  of error Rust's safe subset prevents: use-after-move/free,
  double-free, aliased mutable borrows, dangling references, null
  dereference (there is no null), out-of-bounds access, uninitialised
  reads, and data races in any future concurrency feature. This is
  demonstrated by a negative corpus that must be rejected/trapped
  100%, a positive corpus that must be accepted 100%, and fuzzing that
  must find no memory error. It is **not** a formal proof, and reports
  must not call it one. `unsafe` exists, is explicit, is inventoried,
  and is excluded from the safety claim exactly as in Rust.
- **"Compile fast as Go"** = wall-clock time to compile equivalent
  programs (same algorithm, idiomatic in each language) from source to
  runnable binary, cold and warm cache reported separately, geometric
  mean ratio Pirbaba ÷ Go ≤ 1.00 at the final gate. Comparing Pirbaba
  compiling a toy against Go compiling a large program, or vice versa,
  is invalid.

Interim steps use **budgets**, not the final claim: early codegen is
expected to be slower than C, so early budgets are looser but still
hard numbers (Section 4). The budget tightens monotonically; it never
loosens between steps.

---

## 2. Measurement discipline (applies to every step)

A number that cannot be reproduced is not a gate result.

### 2.1 Environment record

Every gate report records: CPU model and core count, RAM, OS and kernel,
`gcc --version`, `go version`, `rustc --version` (for safety-corpus
reference behaviour only), Pirbaba stage and commit, CPU governor /
power mode if known, and whether the machine was otherwise loaded.
Benchmarks run pinned to one core where the OS permits, on an otherwise
idle machine. If pinning or idleness cannot be achieved, that fact is
recorded and the numbers are marked provisional — provisional numbers
cannot turn a gate green.

### 2.2 Runtime measurement (C-speed leg)

- Equivalent programs in Pirbaba and C, same algorithm, same input,
  same output. **Checksum equality is checked before timing**; a
  benchmark whose outputs differ is invalid and counts as red, not as
  "excluded".
- C baseline: `gcc -O2`, no `-march=native`, no profile-guided
  optimisation, unless Pirbaba is given the equivalent advantage and
  both are recorded. (Final-gate tightening may revisit this by
  recorded decision.)
- At least 3 warmup runs and at least 15 timed runs per program;
  report median and p95. Ratio uses medians.
- Report per-benchmark ratio and the geometric mean of ratios.
  Arithmetic mean of ratios is not used (it lets one outlier dominate
  in the wrong direction and hides multiplicative behaviour).
- Benchmarks too short to time reliably (< ~50 ms) are run in an
  internal repetition loop with the repetition count recorded, or
  replaced. Timer resolution games are a red gate.

### 2.3 Compile-time measurement (Go-compile leg)

- Equivalent programs in Pirbaba and Go (Section 5.3), compiled from
  clean state (cold) and immediately repeated (warm); both reported,
  gate applies to cold unless a step says otherwise.
- At least 10 cold runs; report median and p95. Filesystem caches are
  not flushed between runs unless recorded; the same rule applies to
  both compilers.
- Compilation includes everything needed to produce a runnable binary
  (lexing through linking/ELF emission). Excluding a slow phase from
  Pirbaba's number that Go must pay for is invalid.
- Also report compile throughput (source lines/second) as a secondary,
  non-gating diagnostic.

### 2.4 Safety measurement (Rust-safety leg)

- **Negative corpus:** programs that must be rejected at compile time
  (or trap deterministically at runtime where the spec says runtime
  check, e.g. bounds). Required: 100% rejected/trapped, with the
  correct diagnostic class, in all three languages (Section 3, Step 2
  onward). One accepted negative = red.
- **Positive corpus:** programs that must compile and run correctly.
  Required: 100%. Safety bought by rejecting valid programs is a
  correctness failure, tracked here so it cannot be gamed.
- **Fuzzing:** lexer/parser fuzzing from Step 3; codegen fuzzing
  (random valid programs, output compared against a reference
  interpreter or the C equivalent) from Step 6. Any crash, hang,
  memory error, or miscompile found by fuzzing is red until fixed and
  the case is added to the permanent corpus.
- **`unsafe` inventory:** every `unsafe` block in compiler and stdlib
  source is listed with a written justification. Growth of the
  inventory in a step must be explained in that step's report.
  Undocumented `unsafe` = red.
- Sanitizer/valgrind-style checking of generated code, where available
  on the target, is used on the positive corpus from Step 7. If no
  such tool is available, that limitation is recorded rather than
  silently omitted.

### 2.5 Trilingual parity (cross-cutting, every step)

From the first step that introduces a keyword, type, builtin, or
diagnostic, it exists in English, Bangla script, and Banglish, or the
step is red. Parity is tested mechanically: the same program written
three ways must produce identical behaviour and diagnostics of the
same class in the selected language. A keyword that exists only in
English "for now" violates the charter and blocks the gate.

---

## 3. Step sequence

Steps are strictly ordered. "Entry" = previous gate green.
Each step lists: deliverable, then its gate. Budgets are defined in
Section 4; corpora in Section 5.

### Step 0 — Baselines and harness (no Pirbaba code yet)

Deliverable: benchmark corpus written in C and Go (and Rust reference
versions for safety behaviour), timing scripts, gate-report template,
environment record. The harness measures `gcc -O2` vs Go compile time
and C runtime baselines with no Pirbaba involved, proving the harness
itself is sound.

Gate:
- Correctness: all C/Go/Rust corpus programs agree on checksums.
- C-speed: baselines recorded; repeatability shown (two harness runs
  on the idle machine agree within 5% geomean).
- Rust-safety: safety corpus defined (classes in §1.1), each case
  labelled with expected Rust behaviour (reject / trap / accept).
- Go-compile: Go cold-compile baselines recorded with same
  repeatability requirement.

Rationale: without a trusted ruler, every later number is theatre.

### Step 1 — Assembly seed: process, I/O, memory

Deliverable: hand-written x86-64 assembly program (the seed) that
starts, reads a file, writes a file, allocates memory (arena over
`mmap`/`brk` syscalls), prints diagnostics, and exits with a status
code. No language yet. This is the trusted base everything else is
built with, so it is kept minimal and auditable.

Gate:
- Correctness: seed echoes files byte-identically (including empty,
  1-byte, and multi-MB inputs); allocation stress test passes;
  error paths (missing file, unwritable path) exit non-zero with a
  message, never crash.
- C-speed: file-copy and arena-allocation micro-benchmarks within
  Step 1 budget vs equivalent C.
- Rust-safety: seed is `unsafe` by nature; gate = complete manual
  audit checklist signed off in the report (every syscall checked,
  every buffer bound stated), plus fuzzed file inputs cause no crash.
  The audit list becomes the initial `unsafe` inventory.
- Go-compile: not applicable to hand assembly; gate = seed assembly
  time recorded as the baseline, and the step report explicitly says
  the Go comparison begins at Step 6. (Recording "N/A with reason" is
  honest; inventing a comparison is not.)

### Step 2 — Lexer, trilingual from birth

Deliverable: lexer in assembly (extending the seed) producing a token
stream for the bootstrap language subset, with keywords/types/builtins
recognised identically in English, Bangla script, and Banglish.
Diagnostics carry line/column and render in the selected language.

Gate:
- Correctness: token-stream golden tests; the same source in three
  languages yields identical token streams (modulo the keyword
  spellings themselves).
- C-speed: lexing throughput (MB/s) on a large corpus within budget
  vs a reference C lexer for the same token set.
- Rust-safety: fuzzed byte inputs (invalid UTF-8, truncated multibyte
  sequences, NUL bytes, megabyte-long tokens) never crash or read out
  of bounds; every malformed input yields a diagnostic.
- Go-compile: N/A as in Step 1, recorded as such; lexer build time
  tracked for trend.

### Step 3 — Parser and AST

Deliverable: recursive-descent (or explicitly justified alternative)
parser for the bootstrap subset: functions, `let`/assignment, `if`,
`while`/`for`, `return`, expressions with defined precedence, structs
if the subset needs them for self-hosting. AST is a concrete,
inspectable structure (dumpable for tests).

Gate:
- Correctness: AST golden tests; parse → dump → reparse stability;
  three-language sources produce identical ASTs.
- C-speed: parse throughput within budget vs reference C parser;
  pathological inputs (deeply nested expressions) hit a defined
  depth limit with a diagnostic, not a stack-overflow crash — and
  the time to reject them is bounded and measured.
- Rust-safety: parser fuzzing (mutated valid sources) — no crash, no
  hang (per-input timeout in harness), no memory error; all failures
  are diagnostics.
- Go-compile: N/A, recorded; build time tracked.

### Step 4 — Name resolution and type checking (scalar subset)

Deliverable: scopes, name resolution, type checking for integers,
booleans, and function signatures; no implicit conversions unless the
language spec explicitly defines them; diagnostics in three languages
with the same class and span.

Gate:
- Correctness: positive corpus compiles; type-error corpus rejected
  with correct diagnostic class in all three languages.
- C-speed: type-checking throughput within budget vs reference;
  end-to-end front-end time (lex+parse+check) reported.
- Rust-safety: undefined-name, use-before-declaration, arity and
  type mismatches are compile errors, never runtime surprises;
  fuzzed sources still cannot crash the front end.
- Go-compile: N/A, recorded; front-end time is now the number that
  must later fit inside the Go budget, so it is reported against the
  Step 0 Go baseline as an early-warning diagnostic (not yet a gate).

### Step 5 — Ownership and borrow checker (MVP)

Deliverable: move semantics, immutable/mutable borrows with lifetimes
scoped to the bootstrap subset, no null (option type instead),
definite-initialisation analysis. This is the heart of the Rust-safety
claim and is built before codegen so codegen never has to compensate
for an unsafe language.

Gate:
- Correctness: positive corpus (idiomatic ownership patterns the
  compiler's own source will need) accepted 100%.
- C-speed: checker throughput within budget; checking must not make
  front-end time superlinear on the large-corpus test (report scaling
  at 1k/10k/100k lines).
- Rust-safety: **the** gate of this step — negative corpus for
  use-after-move, double-move, aliased mutable borrow, borrow
  outliving owner, use of uninitialised value, and null-equivalent
  constructions rejected 100% with correct diagnostics in three
  languages. Any acceptance is red and blocks Step 6 absolutely.
- Go-compile: front-end total vs Go baseline now becomes a soft gate:
  within Step 5 budget or the step is red (compile speed is designed
  in here, not bolted on later).

### Step 6 — Code generation: x86-64 ELF, functions, control flow

Deliverable: assembly-stage compiler emits runnable x86-64 ELF
executables directly (no external assembler/linker dependency, or any
such dependency explicitly recorded and justified). Integer arithmetic,
comparisons, branches, loops, function calls with a defined calling
convention, stack frames. First point where "compile time" and
"runtime" both exist for Pirbaba programs.

Gate:
- Correctness: compiled positive corpus produces checksum-identical
  output to C equivalents; calling-convention stress (many args, deep
  recursion to a defined limit, mutual recursion) passes.
- C-speed: first real runtime ratios on the integer benchmark subset
  within Step 6 budget (loose, but a hard number — see Section 4).
- Rust-safety: generated code contains no unchecked path around the
  Step 5 checker; codegen fuzzing begins; integer overflow behaviour
  is defined in the spec (trap or wrap, per operation class) and
  tested — undefined overflow is red.
- Go-compile: **first hard Go gate** — cold compile of equivalent
  programs within Step 6 budget vs Go.

### Step 7 — Runtime: bounds checks, traps, allocator, strings/arrays

Deliverable: runtime support emitted/linked by the compiler: bounds
checking with deterministic trap + diagnostic, panic path, allocator
(arena and/or general-purpose, design recorded), strings and arrays/
slices with length-carrying representation.

Gate:
- Correctness: string/array corpus checksum-identical to C/Go
  equivalents; trap messages in three languages.
- C-speed: bounds-checked array/string benchmarks within budget vs C
  (this is where safety usually costs speed; the cost is measured,
  not assumed away). Bounds-check elision, where the checker can
  prove safety, is permitted only with the proof obligation recorded
  per elision class and negative tests still trapping.
- Rust-safety: out-of-bounds read/write corpus traps 100% (never
  silent corruption); use-after-free impossible by construction in
  safe code and tested via the negative corpus; allocator stress +
  fuzzing show no memory error; sanitizer run where available.
- Go-compile: within Step 7 budget, including runtime emission cost.

### Step 8 — Core library subset for self-hosting

Deliverable: the minimal standard library the compiler itself needs,
written in Pirbaba where possible (dogfooding begins): dynamic array,
hash map, string builder, file I/O, sorting. Each item exists in three
languages (names and diagnostics) per charter.

Gate:
- Correctness: library corpus vs C/Go equivalents, including edge
  cases (empty, growth boundaries, hash collisions, large inputs).
- C-speed: hash-map and sort benchmarks within budget vs C
  equivalents (not vs hand-tuned libraries — vs equivalent
  straightforward C, recorded as such).
- Rust-safety: library safe API cannot be misused into memory error
  from safe code (negative corpus extended with library misuse);
  internal `unsafe` inventoried and justified per block.
- Go-compile: compiling a program that uses the full subset within
  Step 8 budget vs Go equivalent.

### Step 9 — Stage 1: compiler rewritten in Pirbaba

Deliverable: the compiler (lexer through codegen) rewritten in
Pirbaba itself, compiled by the assembly-stage compiler (Stage 0).
Feature set identical to Stage 0's — this step is a translation, not
an expansion. Any language feature the rewrite needs that Stage 0
lacks sends work back to the relevant earlier step with its gate.

Gate:
- Correctness: Stage 1 compiler passes the entire accumulated corpus
  (all previous steps' positive/negative/fuzz-derived cases).
- C-speed: programs compiled by Stage 1 within budget (codegen quality
  must not regress in translation); Stage 1 compiler's own runtime on
  the large corpus reported.
- Rust-safety: Stage 1 source compiles under the Step 5 checker with
  `unsafe` inventory no larger than justified; negative corpus still
  100% rejected by Stage 1.
- Go-compile: Stage 1 compiling the corpus within budget vs Go;
  Stage 0 compiling Stage 1's source timed and reported (bootstrap
  cost is part of honesty).

### Step 10 — Stage 2: self-compilation fixed point

Deliverable: Stage 1 compiles its own source, producing Stage 2.
Deterministic output: same input → byte-identical binary (or every
non-deterministic byte identified, justified, and excluded by a
recorded rule — "mostly identical" is red).

Gate:
- Correctness: Stage 2 passes the full corpus; Stage 2 compiling the
  compiler source produces a binary byte-identical to Stage 2 itself
  (fixed point), under the determinism rule above.
- C-speed: Stage 2-compiled benchmarks within budget; self-compile
  time reported.
- Rust-safety: full negative corpus rejected by Stage 2; fuzzing
  campaign against Stage 2 with recorded duration and case count,
  zero memory errors.
- Go-compile: self-compile time vs Go compiling an equivalent-size
  program within Step 10 budget. This is the most honest compile-time
  comparison available and is reported prominently, win or lose.

### Step 11 — Optimisation to C parity

Deliverable: optimisation work only — register allocation quality,
inlining, instruction selection, bounds-check elision proofs,
constant folding, dead-code elimination — each optimisation landed
separately with before/after numbers. No new language features.

Gate (per optimisation, and for the step):
- Correctness: full corpus + codegen fuzzing green after each
  optimisation; a miscompile reverts that optimisation, not the test.
- C-speed: geomean ratio on the full benchmark corpus ≤ Step 11
  budget, trending to ≤ 1.00; no single benchmark worse than the
  per-benchmark ceiling (Section 4).
- Rust-safety: optimisations must not weaken any check; negative
  corpus and trap corpus re-run after each optimisation. An
  optimisation that requires trusting unchecked assumptions is
  `unsafe`-class and inventoried as such.
- Go-compile: optimisations must not blow the compile budget;
  compile time re-measured after each optimisation. Speed bought with
  Go-budget-breaking compile time is red — the three goals are
  simultaneous or the claim is false.

### Step 12 — Full parity audit and bootstrap close-out

Deliverable: trilingual parity audit over the complete keyword/type/
builtin/diagnostic surface; full-corpus, full-benchmark, full-safety
runs; documentation of exactly what was measured; removal or archival
of the assembly Stage 0 as a build dependency (kept as auditable
history). **Then stop and ask the user for direction**, per charter
("bootstrap only, then ask user for suggestion"). No post-bootstrap
features are started inside this sequence.

Gate (the only point where the headline claims may be made, and only
in their measured form):
- Correctness: 100% positive corpus, three-language equivalence.
- C-speed: geomean ≤ 1.00 vs `gcc -O2` on the full corpus, per-
  benchmark ratios published.
- Rust-safety: 100% negative corpus rejected/trapped, fuzz campaign
  clean, `unsafe` inventory complete and justified.
- Go-compile: geomean ≤ 1.00 vs Go cold compile on equivalent
  programs, self-compile comparison published.

If any leg misses at Step 12, the report says so plainly with the
numbers, and the decision — more optimisation, revised claim, revised
corpus — belongs to the user. The gate is not redefined to fit the
result.

---

## 4. Budgets (proposed; require ratification before Step 0 closes)

These numbers are **proposals in a spec**, not measurements and not
promises. They exist so each gate is a number, not an adjective.
Ratifying or amending them is a recorded decision before Step 1.

Runtime ratio = Pirbaba median ÷ `gcc -O2` median (lower is better).
Compile ratio = Pirbaba cold median ÷ Go cold median (lower is better).

| Step | Runtime geomean budget | Per-benchmark ceiling | Compile geomean budget | Notes |
|---|---|---|---|---|
| 1 | ≤ 1.50 (micro only) | ≤ 2.00 | N/A (assembly) | I/O + arena only |
| 2 | ≤ 1.50 (lexing) | ≤ 2.00 | N/A | Throughput ratio inverted consistently in report |
| 3 | ≤ 1.50 (parsing) | ≤ 2.00 | N/A | Incl. pathological-input bound |
| 4 | ≤ 1.50 (front end) | ≤ 2.00 | diagnostic only | vs Step 0 Go baseline |
| 5 | ≤ 1.50 (front end) | ≤ 2.00 | ≤ 2.00 (soft→hard) | Scaling test must pass |
| 6 | ≤ 2.00 | ≤ 3.00 | ≤ 2.00 | First naive codegen |
| 7 | ≤ 1.75 | ≤ 2.50 | ≤ 1.75 | Bounds checks included |
| 8 | ≤ 1.50 | ≤ 2.00 | ≤ 1.50 | Library benchmarks join corpus |
| 9 | ≤ 1.50 | ≤ 2.00 | ≤ 1.50 | No regression in translation |
| 10 | ≤ 1.25 | ≤ 1.75 | ≤ 1.25 | Fixed point required |
| 11 | ≤ 1.05 | ≤ 1.50 | ≤ 1.10 | Per-optimisation gates |
| 12 | **≤ 1.00** | ≤ 1.25 | **≤ 1.00** | Headline claim point |

Safety budget at every step: negative corpus 100% rejected/trapped,
positive corpus 100% accepted, zero fuzz-found memory errors open.
There is no "mostly safe" budget.

Budget rules: budgets tighten or hold, never loosen, except by the
recorded-decision process in §1 rule 4. A step that beats its budget
does not bank credit against a later step's budget.

---

## 5. Corpora

Corpus contents are specified here; the corpora themselves do not
exist yet and are built in Steps 0–8 as each step requires.

### 5.1 Correctness / safety corpus

- Positive: feature-by-feature programs, three-language variants,
  edge cases per feature, library usage, the compiler's own source
  (from Step 9, the ultimate positive test).
- Negative: one or more programs per error class in §1.1 plus
  type/name errors, each with expected diagnostic class and span,
  in three languages.
- Trap corpus: runtime-check cases (bounds, defined overflow,
  division by zero if specified as trap) with expected trap behaviour.
- Fuzz-derived: every fuzz failure ever found, minimised, permanent.

### 5.2 Runtime benchmark corpus (C comparison)

Integer/control: Fibonacci (iterative and recursive), sieve, sorting
(introsort-equivalent), matrix multiply (naive, same loop order),
hash-map insert/lookup, string processing (scan/replace), array
bounds-checked traversal, file I/O throughput, and — from Step 10 —
compiling the compiler itself. Each with fixed input, checksum, and
equivalent C, Go, and Rust versions. Adding/removing a benchmark after
Step 0 requires a recorded decision with rationale; removing a
benchmark Pirbaba is slow at, without that record, is red.

### 5.3 Compile-time corpus (Go comparison)

Small (single file, ~100 lines), medium (~2k lines, multiple files if
supported), large (the compiler source itself, from Step 9; before
that, a generated program of comparable size, labelled as generated).
Equivalent Go programs at each size. Cold and warm reported.

---

## 6. Gate report format (one per step, mandatory)

Each step produces a report containing, at minimum:

1. Step, date, commit, stage (0/1/2), environment record (§2.1).
2. Deliverable as built vs as specified; deviations named.
3. Correctness: corpus sizes, pass counts, failures verbatim.
4. C-speed: table of per-benchmark medians, p95, ratios, geomean,
   budget, verdict.
5. Rust-safety: negative/positive counts, fuzz duration and cases,
   `unsafe` inventory diff.
6. Go-compile: cold/warm medians, p95, ratios, geomean, budget,
   verdict (or N/A with reason, Steps 1–3 only).
7. Trilingual parity result.
8. Overall verdict: **GREEN** (next step may start) or **RED** (what
   blocks, what happens next). No third state.
9. Known limitations and anything measured provisionally.

Reports are kept with the code so any claim can be traced to its
numbers. A claim without a report behind it is withdrawn.

---

## 7. Acceptance criteria for this specification

This document (worker slice 94) is accepted when:

- [ ] The step sequence covers assembly seed → self-hosting fixed
      point → optimisation → parity audit, with no step depending on
      a later step's deliverable.
- [ ] Every step has all four gate legs (correctness, C-speed,
      Rust-safety, Go-compile), with N/A used only where a comparison
      genuinely does not exist yet and always with a stated reason.
- [ ] Budgets are numeric, monotonic, and end at the charter claims
      (≤ 1.00 vs `gcc -O2`, ≤ 1.00 vs Go compile, 100% safety corpus).
- [ ] Measurement discipline makes results reproducible and prevents
      the known games (checksum mismatch, cherry-picked benchmarks,
      excluded compile phases, geomean hiding outliers, safety by
      rejecting valid programs).
- [ ] Trilingual 1:1:1 parity is gated at every step that introduces
      surface area, not deferred to the end.
- [ ] The sequence ends by stopping and asking the user, per charter.
- [ ] The document states plainly that all of this is unimplemented
      and unmeasured. **(True at time of writing: no code, no
      harness, no numbers exist.)**

Open questions for ratification before Step 0 closes:

1. Budget numbers in Section 4 — accept, tighten, or loosen?
2. Overflow semantics (trap vs wrap, per operation class) — needed
   by Step 6, decide earlier.
3. Allocator design for Step 7 (arena-only for bootstrap, or general
   purpose from the start)?
4. Is direct ELF emission required at Step 6, or is an external
   assembler/linker acceptable during bootstrap if recorded?
5. Benchmark corpus membership (§5.2) — additions the user wants
   represented before baselines are frozen?

---

## 8. Test plan for the gates themselves

The harness is tested before it is trusted (Step 0), and re-tested
whenever it changes:

| ID | Test | Expected |
|---|---|---|
| B94-T01 | Run harness twice on idle machine, C vs C | Geomean ratio ≈ 1.00 within 5%; else harness is red |
| B94-T02 | Introduce deliberate checksum mismatch in a benchmark | Harness reports invalid/red, never a ratio |
| B94-T03 | Introduce deliberate 2× slowdown in a C baseline copy | Harness reports ratio ≈ 2.00 and gate logic marks RED vs a 1.50 budget |
| B94-T04 | Feed negative-corpus program that is accidentally valid | Safety leg reports the acceptance as failure, not pass |
| B94-T05 | Compile-time run with warm cache labelled cold | Report format forces cold/warm distinction; mislabel is detectable from run order log |
| B94-T06 | Remove a benchmark from corpus config | Report diff shows removal; gate cannot go green without recorded decision |
| B94-T07 | Three-language variant with one keyword missing in Banglish | Parity check fails the step |
| B94-T08 | Fuzz-found crash case added to corpus, bug reintroduced | Corpus run goes red (regression protection works) |

These tests are specified, not implemented. Implementing them is
Step 0 work.
