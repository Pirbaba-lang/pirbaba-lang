# Pirbaba v2 — 20: Parser Fuzzing, Grammar Coverage & Performance Budget

Status: **SPEC ONLY — UNIMPLEMENTED.**
Worker slice: 20/100, suffix `_v2`. This document is the sole deliverable of
this slice. No parser, lexer, fuzzer, corpus, benchmark, or test described here
exists yet, and no number in this document is a measured result. Every figure
below is a **target / budget / gate to be measured later**, never a claim.

Grounding (read from the repo as found): `README.md` states Pirbaba (`.prr`) is
"English = Bangla = Banglish 1:1:1. Fast as C, memory-safe as Rust,
compile-time fast as Go. Written in x86-64 assembly. Bootstrap first. Every
step verified against all three." `CHARTER.md` repeats those as rules 1–6,
including "no claim without numbers" and "Accurate over volume. Bootstrap
only, then ask user for suggestion." This spec exists so that, when a parser
does exist, its robustness and speed claims can be checked against numbers
instead of asserted.

---

## 1. Scope

In scope — the design of, and acceptance gates for:

1. **Parser fuzzing**: lexer fuzz, parser fuzz, trilingual-equivalence fuzz,
   round-trip (parse → print → re-parse) fuzz, and diagnostic fuzz.
2. **Grammar coverage**: a production-by-production coverage matrix proving
   every grammar rule, and every keyword/type/builtin in all three surface
   languages (English, Bangla script, Banglish), is exercised by tests.
3. **Performance budget**: parser throughput/latency/memory budgets, and an
   end-to-end compile-time measurement protocol **versus Go**, with the
   C (runtime speed) and Rust (memory safety) criteria this slice must not
   undermine.

Out of scope (other slices / later decisions, not designed here):

- The grammar itself (productions, precedence, keyword lists). This spec
  consumes a grammar; it does not define one. Where a production is named
  below it is illustrative, marked *(example)*.
- Type checking, borrow checking, code generation, linking, stdlib.
- Incremental / cached / daemon compilation. If added later, it needs its own
  budget and must not be used to flatter the cold-compile numbers in §7.
- Editor/LSP latency (a derived budget may reuse §6, but is not gated here).

## 2. Honest current state

| Item | State |
|---|---|
| Lexer | Does not exist |
| Parser / AST | Does not exist |
| Grammar document to cover | Not in this repo slice; coverage matrix (§5) is a template awaiting it |
| Fuzz harness, corpus, seeds | Do not exist |
| Benchmarks, baseline numbers | Do not exist; **no Pirbaba-vs-Go compile time has ever been measured** |
| Reference parsers in C / Rust / Go | Do not exist |
| This document | Spec/design/test/acceptance only |

Any future report that cites this file must not describe any row above as done
until the corresponding gate in §9 passes with recorded evidence.

## 3. Parser invariants (what fuzzing must prove)

The parser is the first code to touch untrusted input, including in the
assembly bootstrap seed. For **any** byte sequence presented as a `.prr` file:

- **I1 — No crash.** No segfault, abort, trap, or undefined behaviour, in the
  assembly seed or the self-hosted parser. Exit is either success (valid AST)
  or a clean diagnostic exit.
- **I2 — No hang.** Parsing terminates. Worst-case time is bounded by the
  input-size budget in §6; pathological inputs (deep nesting, huge tokens,
  unterminated strings/comments) hit an explicit limit, not a loop.
- **I3 — No unbounded memory.** Peak parser memory is bounded by a stated
  multiple of input size (§6); allocation failure is a diagnostic, not a crash.
- **I4 — No stack exhaustion.** Recursion depth (nested parens/blocks/types)
  is capped by an explicit depth limit with a diagnostic naming the limit;
  the cap must be reached before the native stack is.
- **I5 — Deterministic.** Same input bytes + same flags ⇒ same AST, same
  diagnostics (codes, spans, order), same exit code, on every run and machine.
  No hash-order, address-order, locale, or environment dependence.
- **I6 — Trilingual equivalence.** The English, Bangla-script, and Banglish
  spellings of a program parse to the **identical AST** (modulo spans), and
  produce equivalent diagnostics (same code, same span, message in the
  selected language). A keyword accepted in one language and rejected in
  another is a bug, per Charter rule 1 (no subset).
- **I7 — Span sanity.** Every AST node and diagnostic span lies within the
  input, is non-inverted (`start ≤ end`), and points at the token it claims.
  Spans are byte offsets plus line/column derived from them, never the reverse.
- **I8 — Error recovery terminates and progresses.** After a diagnostic, the
  parser synchronises to a defined point and either continues or stops; it
  never re-reports the same position forever, and total diagnostics per file
  are capped (with a final "too many errors" diagnostic).
- **I9 — Invalid encoding is data, not UB.** Invalid UTF-8, stray BOM,
  NUL bytes, lone surrogates (if any escape syntax allows them), CRLF/CR/LF
  mixes, and unassigned/control code points produce diagnostics or defined
  tokenisation — never a crash or silent mis-lexing.
- **I10 — No silent acceptance.** Input the grammar rejects is never accepted
  by falling through a default case. Fuzzing checks this from the other side:
  mutations of valid programs that break a production must be rejected or
  explicitly recovered-with-diagnostic, never silently reinterpreted.

## 4. Fuzz design

### 4.1 Harnesses (proposed, none exist)

| # | Harness | Input | Oracle (failure = ) |
|---|---|---|---|
| F1 | Lexer fuzz | Arbitrary bytes | Crash/hang/OOM; token spans violating I7; non-termination of token stream (must end in EOF or one lexical diagnostic) |
| F2 | Parser fuzz | Arbitrary bytes; also token-stream mutations | Violates I1–I5, I7–I10 |
| F3 | Structure-aware parser fuzz | Grammar-generated valid programs, then mutated | Valid generated program rejected (generator/grammar disagreement), or mutant violating I1–I5 |
| F4 | Trilingual equivalence | One generated program rendered in English, Bangla, Banglish | ASTs differ beyond spans; diagnostic codes/spans differ (I6) |
| F5 | Round-trip | Generated valid program → parse → pretty-print (each language) → re-parse | Second AST ≠ first AST (modulo spans); printer output rejected by parser |
| F6 | Diagnostic fuzz | Mutants of valid programs, one-token deletions/insertions/swaps | Diagnostic with bad span, duplicate-position loop, missing cap (I7, I8), or message missing in any of the three languages |
| F7 | Resource fuzz | Generated adversarial shapes (§4.4) at increasing sizes | Time/memory/depth exceeding §6 budgets without the specified limit diagnostic |

Harness requirements:

- Each harness is a small, separately runnable entry point taking input from
  a file or stdin, with a hard per-input timeout and memory cap enforced by
  the runner (not trusted to the parser). A timeout/OOM-kill is a **finding**,
  recorded with the input, not a flaky test to retry away.
- Harnesses must run against **both** the assembly bootstrap parser (when it
  exists) and the self-hosted parser, with identical oracles. A bug fixed in
  one and present in the other is still open.
- Sanitiser/instrumentation builds are for fuzzing only and must be labelled
  as such; performance numbers (§6–§7) come only from release builds.
- Where the implementation language allows it (reference implementations,
  §8), address/undefined-behaviour sanitisers are on for F1–F7. For the
  assembly seed, the equivalent is guard-page / bounds instrumentation or
  running under a memory checker — the method must be recorded with results,
  and "no sanitiser available" must be stated, not silently skipped.

### 4.2 Corpus and seeds

- **Seed corpus** (to be created with the grammar, not before): one minimal
  valid program per grammar production (§5), each in all three languages;
  the bootstrap compiler's own sources once self-hosting begins; and a small
  set of hand-written invalid programs, one per diagnostic code.
- **Regression corpus**: every fuzz finding, minimised, is committed as a
  permanent regression input with its expected outcome (diagnostic code or
  clean parse). Findings are never only "fixed in the fuzzer run".
- Corpus inputs are plain files, deduplicated by content hash, each ≤ a stated
  size cap except the deliberate resource-fuzz shapes. No binary blobs whose
  origin cannot be explained in a one-line note beside them.
- Minimisation is required before a finding is filed as a bug, but the
  original input is kept until the minimised one reproduces the same failure.

### 4.3 Campaigns

- **Per-change smoke**: F1–F6 over the seed + regression corpora, plus a short
  time-boxed mutation run (budget to be set once a parser exists; proposed
  starting point: 60 s total). Must be cheap enough that nobody disables it.
- **Scheduled deep run**: hours-scale, structure-aware (F3–F5 weighted),
  coverage-guided if instrumentation exists (§5.3). Results recorded as:
  inputs executed, new coverage edges/productions, findings by invariant.
- **Release gate**: a deep run with zero open I1–I4 findings on the exact
  commit being released. "Zero findings in the last run" is reported with
  the run's duration and input count — never as "the parser is proven safe".

### 4.4 Adversarial shapes (F7 catalogue)

Each generated at several sizes (e.g. 10², 10³, 10⁴, 10⁵ repetitions) and
checked against §6 budgets and I2–I4:

- Deeply nested parentheses / blocks / type constructors *(example shapes)*.
- Very long single token (identifier, string, number, comment).
- Unterminated string/comment at EOF; comment/string nesting if the grammar
  allows nested block comments.
- Alternating valid/invalid tokens (recovery stress, diagnostic-cap stress).
- Whitespace-only, comment-only, empty, and single-byte files; file of only
  BOMs; only NULs; only invalid UTF-8 continuation bytes.
- Bangla-script combining-character sequences, ZWJ/ZWNJ, and mixed-direction
  text inside identifiers (if allowed), strings, and comments.
- Extremely many top-level declarations; extremely long expression chains
  (left- and right-associative) — the classic quadratic-parser trap.
- Numeric literals at/over range limits in every radix the grammar allows.

## 5. Grammar coverage

### 5.1 Coverage matrix (template)

One row per production, filled in when the grammar lands. A production is
"covered" only when all columns are satisfied; partial rows are reported as
partial, not rounded up.

| Production | Valid example (EN) | Valid (Bangla) | Valid (Banglish) | Invalid example + expected diagnostic | In seed corpus | Fuzz-generated (F3) |
|---|---|---|---|---|---|---|
| *(example)* function declaration | ☐ | ☐ | ☐ | ☐ | ☐ | ☐ |
| …one row per production… | | | | | | |

Rules:

- **Keyword/type/builtin parity**: a second matrix, one row per keyword, type
  name, and builtin, with its three spellings; each spelling must appear in a
  passing valid test, and each must be shown **rejected** in a position where
  the grammar forbids it (so "accepted everywhere" cannot fake parity).
- **Diagnostic parity**: one row per diagnostic code, with the message present
  in English, Bangla, and Banglish, and a triggering input for each.
- **Precedence/associativity**: for every operator pair whose relative
  precedence matters, a test whose AST shape distinguishes the orders;
  round-trip fuzz (F5) must include operator-heavy generated expressions.
- New production / keyword / diagnostic added without its matrix row and seed
  inputs in the same change = incomplete change, by definition.

### 5.2 Coverage targets (gates, not measurements)

- 100% of productions covered per §5.1 before any "grammar complete" claim.
- 100% of keywords/types/builtins with all three spellings covered (§5.1).
- 100% of diagnostic codes triggered by a committed input, in all three
  message languages.
- These are completeness gates on the **test suite**, achievable and checkable
  by inspection of the matrix. They say nothing about parser correctness
  beyond the tested examples — fuzzing (§4) covers the space between them.

### 5.3 Code coverage (secondary signal)

- Line/branch coverage of lexer+parser from the seed+regression corpora and
  from fuzz campaigns is recorded when instrumentation exists, and a drop
  versus the previous recorded run is investigated.
- No fixed percentage gate is set here: a percentage without the §5.1 matrix
  invites gaming (covering lines, not productions). If a gate is adopted
  later, it supplements §5.1, never replaces it.
- For the assembly seed, if coverage instrumentation is impractical, that is
  stated plainly and §5.1 + fuzz input counts carry the evidence instead.

## 6. Parser performance budget

Budgets are **ceilings a release must meet on the reference machine** (§7.2),
measured on release builds. They are proposed starting points, to be ratified
or revised — with reasons recorded — once a first parser exists to measure.
Revising a budget to match a slow parser without recording why is prohibited;
that is how budgets die.

| # | Budget | Proposed ceiling | Notes |
|---|---|---|---|
| P1 | Lex+parse throughput, large valid file | ≥ 20 MB/s of source | Single-threaded; AST fully built, not lazily deferred |
| P2 | Lex+parse throughput vs Go reference (§8) | ≥ 0.5× the Go reference parser on identical input | Relative gate survives machine differences better than P1 alone; both reported |
| P3 | Peak parser memory | ≤ 16× input size, and ≤ a stated absolute cap | Includes AST + token storage; measured as peak RSS delta over empty-input run |
| P4 | Allocations | Bounded per token; no per-character allocation | Counted where instrumentation exists; otherwise inferred from P1/P3 and stated as inferred |
| P5 | Small-file latency | ≤ 5 ms lex+parse for a ≤ 1 KB file, excluding process start | Process start reported separately; it dominates tiny compiles and must not be hidden inside or outside the number |
| P6 | Worst-case shape scaling | Time for F7 shapes grows ~linearly; 10× input ⇒ ≤ 15× time | Catches quadratic recovery / rescanning; checked per shape, not in aggregate |
| P7 | Error-path cost | Invalid file of same size parses (to diagnostics) within 2× the valid-file time | Recovery must not be the slow path an attacker — or a typo — can trigger |
| P8 | Depth limit | Explicit, documented, ≥ 256 nesting levels accepted | Limit diagnostic beyond it (I4); the number is ratified with the grammar |
| P9 | Diagnostic cap | Explicit, documented (proposed: 100 per file) | Then one final cap diagnostic and stop (I8) |

Measurement rules for P1–P9:

- Report median and p95 over ≥ 15 runs after warm-up runs that are discarded
  and counted; report input sizes, machine, OS, compiler version/commit.
- Inputs: a large valid file (generated, committed generator + seed, so the
  input is reproducible), a realistic file (bootstrap sources when they
  exist), the F7 shapes, and invalid variants. Generated-input results are
  labelled generated; they do not stand in for real code.
- No benchmark-only fast path: the measured binary is the shipped binary,
  same flags a user gets. If a flag changes parser behaviour, both settings
  are measured or the flag is excluded from the claim.

## 7. Compile-time measurement vs Go (Charter rule 4)

### 7.1 What is compared

"Compile-time fast as Go" is only meaningful end-to-end and like-for-like:

- **Workloads**: a set of equivalent programs written idiomatically in
  Pirbaba and in Go — same algorithm, same input/output behaviour, verified
  by running both outputs on the same test inputs. Proposed set: hello-world
  (startup-dominated floor), a lexer/parser-shaped program (string- and
  struct-heavy), a numeric kernel, and a multi-file program (proposed:
  ≥ 10 files, ≥ 10k lines total) to expose per-file and whole-program costs.
  Until Pirbaba can compile these, the Go side alone is measured and recorded
  as the **baseline to beat**, clearly labelled as Go-only.
- **Cold compile** is the headline number: clean output directory, no build
  cache hits, fresh process. Warm/incremental numbers, if a cache ever
  exists, are reported separately and never averaged into cold.
- **Phase breakdown**: lex, parse, type/borrow check, codegen, assemble/link
  timed separately where the compiler can report them, plus wall-clock total.
  Phase sums that don't reconcile with wall clock are investigated, not
  footnoted. The parser's share is checked against §6 so a fast total cannot
  hide a slow parser compensated elsewhere (or vice versa).
- **Correctness gate**: a compile only counts if the produced program passes
  the workload's tests. A fast compile of a wrong program is a failure, not
  a data point.

### 7.2 Protocol

1. **Reference machine** recorded with every result: CPU model, core count,
   RAM, OS/kernel, storage type, Go version, Pirbaba commit, `gcc`/`rustc`
   versions for §8. Numbers from different machines are never mixed in one
   comparison.
2. **Same conditions**: both compilers run on the same machine, same session,
   interleaved (Pirbaba, Go, Pirbaba, Go…) to cancel thermal/background
   drift; machine otherwise idle; power/thermal state noted if it varies.
3. **Repetitions**: ≥ 15 timed runs per workload per compiler after ≥ 3
   discarded warm-ups; report median, p95, min, and spread. A single run is
   an anecdote and is labelled as such if ever quoted.
4. **No cache flattery**: Go build cache cleared / `GOCACHE` pointed at a
   fresh directory per cold run (or the exact cache state recorded); Pirbaba
   held to the same standard for any cache it gains. Precompiled stdlib /
   precompiled headers, if either side uses them, are disclosed.
5. **Equivalent optimisation**: Pirbaba's default release settings vs Go's
   default build. If Pirbaba gains optimisation levels, each level is its
   own row; comparing Pirbaba `-O0`-equivalent against Go default (or the
   reverse) without labelling is prohibited.
6. **Aggregation**: per-workload ratio (Pirbaba median ÷ Go median) and the
   geometric mean of ratios, per Charter rule 2's "geomean reported" habit.
   The geomean never replaces the per-workload table.
7. **Regression tracking**: each recorded run is appended to a results log
   (date, commit, machine, table). A > 10% median regression on any workload
   versus the previous recorded run on the same machine is flagged in the
   change that caused it, with cause or an explicit "unexplained, under
   investigation".

### 7.3 Compile-time budget (gate)

- **G1**: Geomean cold-compile ratio vs Go ≤ 1.0 ("as fast as Go") before any
  public claim of Go-class compile speed; ≤ 1.5 may be reported, honestly
  labelled "within 1.5× of Go", during bootstrap.
- **G2**: No single workload ratio > 2.0 at the point G1 is claimed — a good
  geomean must not hide a pathological case (usually the multi-file one).
- **G3**: Hello-world floor: process start + compile of a minimal program
  reported in absolute ms for both compilers; ratio alone is meaningless at
  this scale and must not be quoted without the absolutes.
- Until G1 is measured, the only honest statement is "compile time vs Go:
  unmeasured". Charter rule 4 is a goal, not a result.

## 8. C / Rust / Go criteria for this slice

Per README/CHARTER, every step is verified against all three. For the parser
slice that means:

### 8.1 Go — compile speed (primary comparator here)

- Criteria G1–G3 (§7.3), protocol §7.2, parser-relative budget P2 (§6).
- A small **reference parser in Go** for the same grammar (recursive descent,
  same AST shape) is the P2 comparator. It is a measuring stick, not a
  product: kept minimal, never shipped, and its own correctness is checked
  against the §5.1 seed corpus so the comparison is parse-vs-parse, not
  parse-vs-something-easier.

### 8.2 C — runtime speed (guardrail here, primary elsewhere)

- This slice does not gate runtime speed (that belongs to codegen/runtime
  slices, measured vs `gcc -O2` per Charter rule 2). Its guardrail duty:
  parser/AST design choices made for fuzzability or speed must not force a
  runtime representation that cannot reach C-class speed (e.g. an AST that
  mandates boxed-everything values at runtime). Any such tension is recorded
  as an open design risk, not discovered at codegen time.
- Optionally, a **reference parser in C** (`gcc -O2`) on the same grammar
  gives an upper-bound throughput reference for P1/P2 context. If built, its
  numbers are context, not a gate: beating Go-class compile speed does not
  require beating a hand-tuned C parser, and claiming otherwise would move
  the goalposts.

### 8.3 Rust — memory safety (parser as first test case)

- The parser must satisfy I1–I4 under fuzzing (§4) — that is the empirical
  half of "memory-safe as Rust" for this slice. The other half (ownership/
  borrow rules for user programs, Charter rule 3) is another slice; this
  spec only requires that parser internals model it: AST ownership is a tree
  with one owner per node, no reference cycles, no dangling spans into a
  freed source buffer (source outlives AST, stated in the design).
- A **reference parser in safe Rust** (no `unsafe`) is the safety comparator:
  it defines what "no crash on any input" looks like when the language helps.
  Pirbaba's parser, especially the assembly seed, must match its fuzz
  behaviour (I1–I10) without that help; every place the seed needs manual
  bounds/depth discipline is listed, because those are exactly the places
  fuzzing must hammer.
- `unsafe` in any future Pirbaba parser code follows Charter rule 3: explicit,
  minimal, and each block carries its safety argument; fuzz harnesses F1–F7
  are the evidence, not the argument alone.

### 8.4 Trilingual parity as a cross-cutting criterion

None of C/Rust/Go has the 1:1:1 requirement; it is Pirbaba's own. It is
therefore gated separately and absolutely (§5.1, I6, F4): parity failures are
release-blocking regardless of speed numbers. A fast parser that accepts
English and rejects the Bangla spelling of the same program has failed the
charter, not traded off against it.

## 9. Acceptance criteria

This slice is **done as a spec** when this file is accepted. The
**implementation** it describes is done only when all of the following hold,
each with recorded evidence (command, commit, machine, output) — none hold
today:

- [ ] A1. Grammar document exists; §5.1 matrices filled: 100% productions,
      keywords/types/builtins (×3 spellings), diagnostic codes (×3 messages).
- [ ] A2. Seed + regression corpora committed; every matrix row traces to a
      corpus input; per-change smoke campaign (§4.3) runs and passes.
- [ ] A3. Harnesses F1–F7 exist, run against seed and self-hosted parsers,
      with timeout/memory enforcement; a deep campaign (§4.3) completed with
      zero open I1–I4 findings, duration and input count recorded.
- [ ] A4. Every fuzz finding to date is minimised, fixed, and present as a
      regression input; no finding closed as "could not reproduce" without
      the original input retained.
- [ ] A5. Parser budgets P1–P9 measured per §6 rules on the reference
      machine; results table recorded; any missed budget has a recorded
      cause and a fix-or-revise decision (revision needs the reason, §6).
- [ ] A6. Go baseline measured per §7.2 (Go-only until Pirbaba compiles the
      workloads, labelled as such); then Pirbaba-vs-Go table with per-workload
      ratios, geomean, phase breakdown, and correctness gate (§7.1) passing.
- [ ] A7. G1–G3 evaluated from A6 numbers; public wording matches the numbers
      exactly ("unmeasured" / "within 1.5×" / "as fast as Go" as earned).
- [ ] A8. C guardrail (§8.2) and Rust comparator (§8.3) addressed in writing:
      reference parsers built or explicitly deferred with reasons; manual
      bounds/depth sites in the assembly seed listed.
- [ ] A9. Trilingual parity (I6/F4/§5.1) passing in full — release-blocking
      per §8.4, independent of A5–A7.
- [ ] A10. Results log (§7.2 step 7) started; regression-flag rule in force.

## 10. Risks and open questions

- **Grammar not yet fixed**: budgets P8/P9 and the F7 catalogue depend on
  grammar features (nested comments? string interpolation? macros?) that may
  not exist. Revisit this spec when the grammar lands; do not silently
  inherit assumptions.
- **Assembly-seed instrumentation**: coverage/sanitiser equivalents may be
  weak (§4.1, §5.3). The mitigation is heavier black-box fuzzing of the seed
  plus the Rust reference parser as behavioural oracle — but that is a plan,
  not evidence.
- **Bangla text handling**: grapheme vs code-point vs byte columns in
  diagnostics; identifier rules for combining marks and ZWJ/ZWNJ; rendering
  width in error underlines. Fuzzing (F1, F6, F7) will find crashes, but the
  *correct* column semantics need a deliberate decision in the grammar/
  diagnostics spec.
- **Budget realism**: P1/P2/G1 are proposed without a parser to measure.
  They may prove trivial or impossible; either outcome is reported with
  numbers and the budget revised openly (§6), never quietly.
- **Benchmark equivalence**: "same program in Go" involves judgement
  (idiomatic vs transliterated). Workload sources for both languages are
  committed side by side so the judgement is auditable.

## 11. Proposed file layout (future, not created by this slice)

```text
docs/v2/20_parser_fuzz_perf_v2.md   <- this spec (only file in this slice)
tests/fuzz/seeds/                   <- seed corpus (§4.2), per production, x3 languages
tests/fuzz/regressions/             <- minimised findings, permanent (§4.2)
tests/fuzz/harness/                 <- F1-F7 entry points (§4.1)
bench/compile-vs-go/                <- workloads (Pirbaba + Go), runner, results log (§7)
bench/parser/                       <- throughput/latency inputs + generator (§6)
bench/reference-parsers/{go,rust,c}/<- measuring sticks (§8), never shipped
```

Layout is a proposal for the implementing slice to ratify; creating these
directories empty now would be volume without content (Charter rule 6).
