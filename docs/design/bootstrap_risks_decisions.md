# 98 — Bootstrap Risks & Decisions Log (v2)

> **Status: SPEC / DESIGN ONLY — UNIMPLEMENTED.**
> This document records risks and the open rulings needed from the user
> after the bootstrap suggestion list. It implements nothing.
> No compiler, assembler seed, runtime, standard library, benchmark, or
> test described here exists yet unless a later, verified commit proves
> otherwise. No performance or safety number is claimed in this file,
> because none has been measured.
>
> **Governing source:** `CHARTER.md` (6 rules) and `README.md` at the
> time of writing. Where this log proposes an option or a threshold, it
> is a *proposal for ruling*, not a decision. Only the user can close an
> `OPEN` item below.

---

## 1. Purpose and scope

### 1.1 Purpose

1. Make every consequential bootstrap choice explicit *before* code
   hardens around an unexamined default.
2. Separate three things that must never be conflated:
   - **Decided** — stated in the charter (Section 3).
   - **Proposed** — a recommendation in this log, awaiting ruling.
   - **Proven** — measured by a reproducible test/benchmark (none yet).
3. Give the user a single, ordered list of rulings to make after seeing
   the bootstrap suggestion list, each with options, trade-offs, what it
   blocks, and what happens if it is deferred.
4. Define, in advance, the acceptance evidence required to claim the
   charter's three comparisons: **fast as C, memory-safe as Rust,
   compile-fast as Go** — so the claim can never be retro-fitted to
   whatever the implementation happens to achieve.

### 1.2 In scope

- Language-surface decisions that affect the bootstrap seed's shape.
- Memory model, `unsafe` boundary, and error-handling model.
- Backend, assembly seed, ABI, and self-hosting path.
- Trilingual (English / Bangla script / Banglish) parity mechanics.
- Benchmark and safety-test methodology and pass thresholds.
- Tooling, standard-library scope, versioning, and release gates.
- Risk register with mitigations that are themselves testable.

### 1.3 Out of scope (explicitly not decided here)

- Any feature beyond bootstrap. Per charter rule 6 — *"Bootstrap only,
  then ask user for suggestion"* — no post-bootstrap feature is
  authorised by this document.
- Editor/IDE, package registry hosting, website, branding, community
  process. These appear only as deferred rulings (Section 6.9) so they
  are not silently assumed.
- Any schedule or date commitment. Estimates require a ruled scope.

### 1.4 How to use this log

| Action | Rule |
|---|---|
| Closing a ruling | User states the choice; record date, exact wording, and superseded options in the row. Never close by inference from silence. |
| Changing a ruling | Add a new row superseding the old one; never edit history away. |
| Adding a risk | Give it an `R-` id, a testable mitigation, and an owner. |
| Claiming progress | Cite the acceptance evidence in Section 8, not lines/agents/modules written. Volume is not a gate. |
| Deferring a ruling | Record `DEFERRED` + the date to revisit + which work is therefore blocked. Blocked work does not proceed on an assumed default. |

---

## 2. Honest current state

| Item | State |
|---|---|
| Repository | Charter + README + empty `asm/`, `bench/`, `tests/`, `docs/design/` scaffolding |
| Assembly bootstrap seed | **Not written** |
| Lexer / parser / checker / codegen | **Not written** |
| Trilingual keyword/type/builtin/diagnostic tables | **Not written** |
| Benchmarks vs C / Go | **Not run — no numbers exist** |
| Memory-safety test corpus | **Not written** |
| Self-hosting | **Not started** (endgame only, charter rule 5) |

Any future claim that contradicts this table must point to a commit and
a reproduced measurement, and this table must be updated in that commit.

---

## 3. Already decided (charter — not open for re-litigation here)

| ID | Decision | Source |
|---|---|---|
| C-1 | Trilingual 1:1:1 — every keyword/type/builtin/diagnostic in English, Bangla script, and Banglish. No subset. | Charter 1 |
| C-2 | Fast as C — measured vs `gcc -O2` every step, geomean reported, no claim without numbers. | Charter 2 |
| C-3 | Memory-safe as Rust — ownership/borrow, no null, bounds-checked, `unsafe` explicit. | Charter 3 |
| C-4 | Compile fast as Go — measured compile time every step. | Charter 4 |
| C-5 | Assembly-written bootstrap seed; self-hosting endgame. | Charter 5 |
| C-6 | Accurate over volume. Bootstrap only, then ask user for suggestion. | Charter 6 |
| C-7 | Language name Pirbaba, file extension `.prr`, written in x86-64 assembly (seed). | README |

Everything in Sections 5–6 is open *within* these constraints. If a
ruling would violate C-1…C-7, it is not a ruling this log can record —
it requires the user to amend the charter first, explicitly.

---

## 4. The three comparisons: proposed measurable criteria

> All thresholds below are **proposals awaiting ruling (D-30…D-33)**.
> Until ruled and measured, the only honest statement is "unverified".

### 4.1 Fast as C (charter 2)

| Aspect | Proposed criterion |
|---|---|
| Baseline | Same algorithm, idiomatic C, `gcc -O2`, same machine, same inputs, recorded gcc version + flags + CPU |
| Corpus | Fixed, versioned benchmark set (Section 7.2); no per-release cherry-picking; additions allowed, removals require a recorded reason |
| Statistic | Geomean of per-benchmark runtime ratios (Pirbaba ÷ C), plus every individual ratio published — geomean must not hide a catastrophic outlier |
| Proposed pass bar | Geomean ≤ 1.10× and no single benchmark > 2.0× without a recorded, user-accepted explanation |
| Method | Warm-up runs discarded, ≥ 10 timed runs, median reported, variance shown; results reproduced on a second run before any claim |
| Forbidden | Comparing against `-O0`, different algorithms, different I/O, or excluding startup/allocation costs that C pays |

### 4.2 Memory-safe as Rust (charter 3)

Safety is not a benchmark; it is a *rejection* property. Proposed
criterion: a versioned corpus of programs that must be **rejected at
compile time** (or safely trapped at runtime where the charter allows
bounds checks), covering at minimum:

- use-after-free, double-free, use-after-move;
- two mutable borrows, mutable+shared borrow overlap, dangling reference;
- null dereference (null must be unrepresentable in safe code);
- out-of-bounds read/write (compile-time where provable, checked trap
  otherwise — never silent corruption);
- data race via shared mutable state (if/when concurrency exists);
- uninitialised read, integer-overflow behaviour defined (wrap, trap, or
  reject — ruling D-12), invalid UTF-8 construction in safe code.

| Aspect | Proposed criterion |
|---|---|
| Pass bar | 100% of the must-reject corpus rejected with a correct trilingual diagnostic; 0 accepted. One accepted unsound program fails the gate, regardless of other scores |
| `unsafe` audit | Every `unsafe` block inventoried; each carries a written safety argument; safe-code soundness must not depend on undocumented `unsafe` invariants |
| Fuzzing | Lexer/parser/checker fuzzed for crashes and for *accepting* mutated must-reject programs; crashes are bugs, silent acceptance is a gate failure |
| Forbidden | "Safe because our tests didn't crash", safety by convention/documentation only, or excluding the standard library from the audit |

### 4.3 Compile fast as Go (charter 4)

| Aspect | Proposed criterion |
|---|---|
| Baseline | Equivalent-size Go program/module, `go build`, same machine, recorded Go version; cold and warm cache reported separately |
| Corpus | Fixed compile-time corpus at ≥ 3 sizes (small / medium / large), including a trilingual-source variant of each |
| Statistic | Wall-clock median of ≥ 5 runs per size; ratio Pirbaba ÷ Go per size, all published |
| Proposed pass bar | Ratio ≤ 1.5× at every size (Go is the bar; parity 1.0× is the stretch goal — user to rule, D-32) |
| Method | Clean output directory per cold run; no daemon/incremental cache unless Go side gets its equivalent and both are labelled |
| Forbidden | Timing only the front end, excluding linking, or comparing a hello-world against a full Go module |

### 4.4 Trilingual parity (charter 1) — the fourth gate

| Aspect | Proposed criterion |
|---|---|
| Parity matrix | Machine-checked table: every keyword/type/builtin/diagnostic code has exactly one English, one Bangla-script, and one Banglish form; CI/test fails on any missing or duplicate cell |
| Equivalence test | The same program written in all three forms (and mixed) compiles to behaviourally identical output on the test corpus |
| Diagnostic parity | Every diagnostic code renders in all three languages; a diagnostic existing in only one language is a parity failure, not a translation TODO |
| Pass bar | 100% matrix completeness + 100% equivalence corpus. "Mostly translated" fails C-1 by definition |

---

## 5. Risk register

Severity = impact on charter gates if it materialises. Likelihood is a
judgement to be revised as evidence arrives; neither column is measured
data. Every mitigation must be testable — "be careful" is not one.

| ID | Risk | Sev. | Mitigation (testable) | Blocked by |
|---|---|---|---|---|
| R-01 | **Volume masquerading as progress** — many modules/lines while no charter gate moves | High | Every work batch names the gate (C-2/C-3/C-4/C-1) it moves and the evidence; batches moving no gate are reported as such | D-35 |
| R-02 | **Trilingual parity explosion** — 3× surface for every feature makes each addition 3× the work; parity quietly becomes a subset | High | Parity matrix is generated/checked mechanically (4.4); no feature merges with a missing cell | D-01…D-05 |
| R-03 | **Bangla script encoding pitfalls** — Unicode normalisation (NFC/NFD), conjuncts, ZWJ/ZWNJ, digit forms (০-৯ vs 0-9) make identifiers/keywords compare unequal invisibly | High | Ruling on normalisation + digit policy; test corpus with canonically-equivalent spellings that must lex identically (or be rejected identically) | D-03, D-04 |
| R-04 | **Banglish ambiguity** — Roman transliteration has no single standard; multiple spellings for one keyword, or one spelling colliding with an English keyword/identifier | High | One canonical Banglish form per item in the parity matrix; aliases, if any, are an explicit ruled feature with collision tests | D-02, D-05 |
| R-05 | **Assembly seed unmaintainability** — hand-written x86-64 seed becomes unauditable; bugs hide where no type checker can help | High | Seed kept minimal by ruling (D-20); seed scope frozen; every seed routine has a test; self-hosting replaces seed surface incrementally | D-20, D-21 |
| R-06 | **Bootstrap trust** — a compromised or buggy seed silently taints every self-hosted stage (Thompson attack shape) | High | Reproducible builds; stage-N compiler rebuilt by stage-N−1 and by an independent path, outputs compared byte-for-byte where deterministic | D-22 |
| R-07 | **x86-64 lock-in** — seed and codegen assume one ISA/OS; portability later requires a rewrite | Med | Explicit target ruling now (D-23); isolate ISA/OS assumptions behind a named boundary even if only one target is implemented | D-23 |
| R-08 | **Ownership vs ergonomics** — Rust-grade borrow checking is the hardest part; a weak checker breaks C-3, a strict one may make the language unusable for beginners | High | Must-reject corpus (4.2) defined *before* checker; usability examples in all three languages reviewed by user before checker rules freeze | D-08…D-11 |
| R-09 | **Bounds checks vs C speed** — naive checks lose the C comparison; eliding them unsoundly loses the Rust comparison | High | Benchmark corpus includes bounds-heavy cases; check-elision only with a proof obligation recorded per optimisation | D-30 |
| R-10 | **Compile speed vs optimisation** — C-class optimisation passes destroy Go-class compile time | High | Compile-time corpus measured every step (C-4); optimisation levels ruled (D-19) with default favouring compile speed | D-19, D-32 |
| R-11 | **`unsafe` creep** — performance or FFI pressure expands `unsafe` until safe code's guarantee is hollow | High | `unsafe` inventory + per-block safety argument (4.2); new `unsafe` surface requires a ruling, not just a commit | D-11 |
| R-12 | **No-null vs FFI reality** — C interop returns nulls; wrapping every boundary is work that gets skipped | Med | FFI boundary policy ruled (D-16); null from FFI converted to an option/result type at the boundary, tested | D-16 |
| R-13 | **Error-handling fork** — exceptions vs result types vs error codes changes every API and the seed's shape; deciding late rewrites everything | High | Ruled before stdlib/API design (D-13); bootstrap suggestion list must present the fork explicitly | D-13 |
| R-14 | **Benchmark gaming / self-deception** — cherry-picked corpus, favourable flags, hidden variance | High | Corpus + method frozen in Section 7 before first numbers; raw runs published; removals need recorded reason | D-30…D-33 |
| R-15 | **Hardware variance** — numbers from one machine don't generalise; thermal throttling corrupts medians | Med | Machine spec recorded with every result; repeat-run reproduction required (4.1); no cross-machine ratio claims | D-33 |
| R-16 | **Standard-library scope creep** — "just one more module" consumes the bootstrap; breadth without a working core | High | Bootstrap stdlib whitelist ruled (D-25); anything off-list is post-bootstrap and needs the user's suggestion round | D-25 |
| R-17 | **Premature stability promises** — early users/code freeze a syntax that parity or safety work needs to change | Med | Versioning + breaking-change policy ruled before any public release (D-34); pre-1.0 instability stated plainly | D-34 |
| R-18 | **Diagnostic quality collapse** — errors technically trilingual but unhelpful in all three; beginners (a core audience for Bangla/Banglish) are blocked | Med | Diagnostic acceptance: each code has a minimal failing example + expected message in all three languages, reviewed for comprehensibility | D-06, D-07 |
| R-19 | **Single-binary expectation vs staged toolchain** — assembler/linker dependencies surprise users; "one `pirbaba` binary" assumed but not ruled | Med | Toolchain shape ruled (D-24); external tool dependencies listed in README, never implicit | D-24 |
| R-20 | **Licence / distribution surprise** — seed, runtime, or linked components carry obligations discovered at release time | Med | Licence ruled before first release (D-36); dependency inventory kept from day one, even if empty | D-36 |
| R-21 | **Concurrency decided by accident** — threads/async bolted on later break the ownership model or the safety gate | High | Concurrency explicitly deferred or ruled (D-17); no shared-mutable-state back door in bootstrap APIs | D-17 |
| R-22 | **Generics/metaprogramming scope** — templates/macros multiply checker + parity + compile-time cost | Med | Ruled in/out for bootstrap (D-15); if out, the extension path is sketched so "out" doesn't mean "impossible later" | D-15 |

---

## 6. Open rulings needed from the user

Format per ruling: **question → options → provisional recommendation →
what it blocks**. Recommendations are the author's, clearly marked, and
carry no authority until the user rules. `P0` = blocks bootstrap seed
shape; `P1` = blocks a working bootstrap; `P2` = blocks release/
post-bootstrap. Nothing P0/P1 should be defaulted silently.

### 6.1 Trilingual surface

- **D-01 (P0) — Canonical forms authority.** Who/what defines the one
  canonical Bangla-script and Banglish form of each keyword/type/
  builtin? Options: (a) user approves the full table before seed work;
  (b) table drafted, user approves in batches; (c) derived by a stated
  transliteration rule. *Recommend (b)* — full-table-first stalls the
  seed; rule-derived forms risk unnatural Bangla. Blocks: lexer, parity
  matrix, all examples.
- **D-02 (P0) — Banglish spelling standard.** One fixed spelling per
  item, or accepted aliases (e.g. variant Romanisations)? Aliases ease
  typing but multiply collision risk (R-04). *Recommend: one canonical
  form for bootstrap; aliases only as a later, separately tested
  feature.* Blocks: lexer, D-05.
- **D-03 (P0) — Unicode normalisation.** Normalise source (e.g. NFC)
  before lexing, reject non-normalised input, or compare byte-exact?
  *Recommend: normalise to NFC at read time, with tests (R-03).*
  Blocks: lexer, identifier equality, hashing.
- **D-04 (P1) — Digits and literals.** Are Bangla digits (০১২৩৪৫৬৭৮৯)
  valid in numeric literals? In identifiers? Mixed with ASCII digits?
  *Recommend: valid in literals, normalised internally; identifiers
  follow the ruled identifier rule (D-05).* Blocks: lexer, literal
  tests.
- **D-05 (P0) — Identifier rules.** Which scripts may identifiers use;
  may one identifier mix scripts; are keywords reserved in all three
  languages simultaneously (so an English keyword can't be a Bangla
  identifier)? *Recommend: keywords reserved across all three; mixing
  scripts in one identifier rejected for bootstrap.* Blocks: lexer,
  parser, parity matrix.
- **D-06 (P1) — Diagnostic language selection.** Flag, environment,
  source-language detection, or always all three? *Recommend: explicit
  flag/env with a ruled default; detection only as a fallback, never
  overriding an explicit choice.* Blocks: CLI, diagnostic tests.
- **D-07 (P1) — Documentation/learning parity.** Do docs/examples follow
  the same 1:1:1 rule as code, and at what reading level? *Recommend:
  yes for bootstrap docs, plain language, reviewed by user.* Blocks:
  docs scope, R-18 acceptance.

### 6.2 Memory model and safety

- **D-08 (P0) — Ownership model shape.** Rust-like move/borrow as the
  sole model, or ownership plus a ruled escape (e.g. reference counting
  in stdlib types)? *Recommend: Rust-like core; any refcounted type is
  a stdlib type with visible cost, not a language mode.* Blocks:
  checker, seed, every API.
- **D-09 (P0) — Borrow-checker strictness for bootstrap.** Full
  Rust-grade checking in bootstrap, or a sound subset first (rejecting
  more valid programs) with relaxation later? A subset is honest if
  documented; an unsound "mostly checks" is not. *Recommend: sound
  subset, must-reject corpus (4.2) fully enforced from day one.*
  Blocks: checker scope, R-08.
- **D-10 (P1) — Lifetimes surface.** Explicit lifetime annotations,
  elision-only, or inferred with annotations as fallback?
  *Recommend: elision/inference first; annotations only where the
  checker proves they are needed.* Blocks: syntax, diagnostics.
- **D-11 (P0) — `unsafe` boundary.** What operations require `unsafe`
  (raw pointers, FFI calls, unchecked indexing, inline asm)? Who may
  add new `unsafe` surface? *Recommend: enumerated list in the spec;
  additions need a user ruling (R-11).* Blocks: checker, stdlib, FFI.
- **D-12 (P1) — Integer overflow & division by zero.** Trap, wrap,
  saturate, or compile-time reject where provable — and does it differ
  in optimised builds? *Recommend: trap in all builds for bootstrap;
  wrapping only via explicitly named operations.* Blocks: codegen,
  safety corpus, C-speed comparison (R-09).
- **D-13 (P0) — Error handling.** Result/option types, exceptions,
  error codes, or a ruled mix? *Recommend: result/option types;
  panics reserved for bugs/contract violations, never control flow.*
  Blocks: stdlib, seed, every signature (R-13).
- **D-14 (P1) — Panic/abort behaviour.** Unwind, abort, or trap with a
  trilingual message; what may `unsafe`/FFI code assume? *Recommend:
  abort with diagnostic for bootstrap; revisit post-bootstrap.*
  Blocks: runtime, FFI.

### 6.3 Language scope for bootstrap

- **D-15 (P0) — Generics, traits/interfaces, macros.** Which, if any,
  are in bootstrap? Each multiplies checker/parity/compile-time cost
  (R-22). *Recommend: minimal generics if the stdlib whitelist (D-25)
  needs them; macros out of bootstrap.* Blocks: parser, checker, seed
  size.
- **D-16 (P1) — C FFI in bootstrap.** In or out; if in, the null/
  ownership boundary policy (R-12). *Recommend: minimal FFI in, with
  mandatory boundary conversion to option/result types.* Blocks:
  codegen, `unsafe` list.
- **D-17 (P1) — Concurrency.** Explicitly out of bootstrap, threads, or
  async? *Recommend: out of bootstrap, stated in writing, with no
  shared-mutable back door (R-21).* Blocks: stdlib, safety corpus.
- **D-18 (P1) — Core type set.** Exact bootstrap primitives (int widths,
  float widths, bool, char, string/str, slice/array, tuple, struct,
  enum) and their trilingual names. *Recommend: smallest set that the
  benchmark + safety corpora exercise; additions post-bootstrap.*
  Blocks: parity matrix, codegen.

### 6.4 Backend, seed, and toolchain

- **D-19 (P1) — Optimisation levels.** How many, what is the default,
  and which level is used for the C comparison vs the Go compile-time
  comparison? *Recommend: two levels (fast-compile default, optimised
  opt-in); C comparison at optimised, Go comparison at default, both
  labelled.* Blocks: R-10, benchmark method.
- **D-20 (P0) — Assembly seed scope.** What exactly must the x86-64
  assembly seed do (lex/parse/codegen subset? full bootstrap compiler?)
  and what is explicitly *not* in the seed? *Recommend: smallest seed
  that can compile the first self-hosted stage; scope frozen in writing
  before seed code (R-05).* Blocks: all seed work.
- **D-21 (P1) — Self-hosting stages.** Stage definitions (seed → stage1
  → stage2) and the exit criterion for each (e.g. stage2 compiles
  itself and passes all gates). *Recommend: criterion = full gate suite
  green on the self-compiled compiler, not merely "it builds".*
  Blocks: roadmap honesty.
- **D-22 (P1) — Reproducibility.** Must builds be byte-reproducible;
  is the diverse-double-compiling check (R-06) required before 1.0?
  *Recommend: reproducible from bootstrap; double-compile check before
  any 1.0 claim.* Blocks: build system, release gate.
- **D-23 (P0) — Targets.** x86-64 Linux only for bootstrap, or also
  other OS/ISA? *Recommend: x86-64 Linux only, with ISA/OS assumptions
  isolated behind a named boundary (R-07).* Blocks: seed, codegen,
  syscall/runtime layer.
- **D-24 (P1) — Toolchain shape.** Single `pirbaba` binary vs driver +
  external assembler/linker; which external tools, if any, are
  permitted dependencies? *Recommend: single binary as the goal;
  any external dependency during bootstrap is listed in README with a
  removal plan (R-19).* Blocks: CLI, packaging.

### 6.5 Standard library and ecosystem

- **D-25 (P0) — Bootstrap stdlib whitelist.** The exact module list
  allowed in bootstrap (e.g. io, string, collections-minimal, math-
  minimal) — everything else is post-bootstrap. *Recommend: whitelist
  only what benchmark/safety/example corpora need (R-16).* Blocks:
  scope, seed size, parity workload.
- **D-26 (P2) — Package management.** None for bootstrap, vendoring, or
  a registry design? *Recommend: none for bootstrap; no registry
  promises.* Blocks: nothing in bootstrap if deferred explicitly.
- **D-27 (P2) — Formatting/linting tools.** Formatter in bootstrap or
  later; one canonical style across three languages? *Recommend:
  later; style guide only for bootstrap.* Blocks: tooling scope.

### 6.6 Measurement rulings

- **D-28 (P1) — Benchmark corpus membership.** Approve the corpus list
  in Section 7.2 (or amend it) *before* first numbers exist.
  Blocks: any C/Go claim (R-14).
- **D-29 (P1) — Safety corpus membership.** Approve the must-reject
  categories in 4.2 (or amend) before checker work. Blocks: any Rust-
  safety claim.
- **D-30 (P1) — C pass bar.** Ratify or amend the proposed geomean
  ≤ 1.10× / no-outlier-> 2.0× bar (4.1). Blocks: "fast as C" wording
  anywhere public.
- **D-31 (P1) — Safety pass bar.** Ratify 100%-rejection / zero-
  acceptance (4.2), including whether runtime bounds traps count as
  safe (proposed: yes, silent corruption never). Blocks: "memory-safe
  as Rust" wording.
- **D-32 (P1) — Go compile-time pass bar.** Ratify or amend ≤ 1.5× at
  every corpus size (4.3); is 1.0× parity required or a stretch goal?
  Blocks: "compile fast as Go" wording.
- **D-33 (P2) — Measurement environment.** Which machine(s) count for
  official numbers, and how are results recorded/published?
  *Recommend: one named reference machine + raw runs committed with
  each claim (R-15).* Blocks: comparability of future numbers.

### 6.7 Governance and release

- **D-34 (P2) — Versioning & stability.** Pre-1.0 breaking-change
  policy; what does 1.0 promise (syntax, stdlib, parity, gates)?
  *Recommend: no stability promise pre-1.0, stated plainly (R-17).*
  Blocks: any public release.
- **D-35 (P1) — Progress reporting format.** Confirm: every report
  states gate movement + evidence, actual counts vs ordered counts,
  and what did *not* verify; volume alone is never reported as
  progress (R-01). Blocks: nothing technical; blocks honest reporting
  if left vague.
- **D-36 (P2) — Licence.** Licence for compiler, seed, runtime, and
  stdlib (may differ per component). *Recommend: decide before first
  public release; keep a dependency inventory from day one (R-20).*
  Blocks: distribution.
- **D-37 (P2) — Name/extension collisions.** `.prr` and "Pirbaba"
  checked for existing language/tool collisions before public release?
  *Recommend: check and record result; rename cost grows with time.*
  Blocks: public release only.

### 6.8 Suggested ruling order

1. **First (unblocks seed shape):** D-01, D-02, D-03, D-05, D-08,
   D-09, D-11, D-13, D-15, D-20, D-23, D-25.
2. **Second (unblocks a working, measurable bootstrap):** D-04, D-06,
   D-07, D-10, D-12, D-14, D-16, D-17, D-18, D-19, D-21, D-22, D-24,
   D-28, D-29, D-30, D-31, D-32, D-35.
3. **Before any public release:** D-26, D-27, D-33, D-34, D-36, D-37.

Deferring a P0 item is a valid ruling — but it blocks the work listed
under it, and that block must be reported, not worked around.

### 6.9 Explicitly deferred (no ruling needed for bootstrap)

Editor/IDE support, debugger, package registry, website/branding,
community governance, additional targets, async runtime, macro system
(if D-15 rules it out). Listing them here prevents scope creep by
assumption; each needs its own post-bootstrap suggestion round per C-6.

---

## 7. Test and benchmark design (specification only)

> Nothing in this section exists yet. It defines what must be built so
> that future claims are checkable, and in what order: corpora and
> harnesses *before* the claims they judge.

### 7.1 Test layers

| Layer | What it proves | Failure meaning |
|---|---|---|
| Parity matrix check | C-1 completeness (4.4) | Feature not mergeable |
| Lexer/parser unit tests | Trilingual tokenisation incl. normalisation/digit cases (R-03, R-04) | Front-end bug |
| Must-reject safety corpus | C-3 rejection property (4.2) | **Gate failure** — one acceptance fails all |
| Must-accept corpus | Checker is not trivially rejecting everything (R-08 balance) | Usability/scope bug |
| Equivalence corpus | Same program in EN/Bangla/Banglish/mixed → identical behaviour | Parity failure |
| Diagnostic golden tests | Every code, all three languages, minimal example (R-18) | Parity/quality failure |
| Fuzzing | No crashes; no mutated must-reject program accepted | Crash = bug; acceptance = gate failure |
| Runtime tests | Bounds traps, overflow traps, panic behaviour per D-12/D-14 | Safety/semantics bug |
| Self-hosting stage tests | Stage N compiles stage N+1; full suite green on self-compiled compiler (D-21) | Self-hosting not achieved |
| Reproducibility check | Same source + seed → byte-identical output (D-22) | Trust/reproducibility failure |

### 7.2 Proposed benchmark corpus (awaiting D-28)

Chosen to stress the charter tensions, not to flatter the compiler:
compute-bound (matrix multiply, sieve, sorting), allocation/borrow-
heavy (linked structure, string processing), bounds-heavy (array
scans, image-buffer style loops), and I/O-light CLI-shaped work.
Each entry: Pirbaba source (all three language forms), equivalent C
(`gcc -O2`), equivalent Go where compile-time is compared, fixed
inputs, expected output checksum (a fast wrong answer fails).

### 7.3 Harness rules

- Harness, corpus, and method are versioned together; a result cites
  the corpus version, compiler commit, baseline versions/flags, and
  machine (D-33).
- Raw timings are kept, not just summaries; medians and variance are
  derived, never hand-entered.
- A benchmark that fails its output checksum is reported as failed,
  not omitted.
- Compile-time and runtime harnesses are separate; neither may borrow
  the other's favourable configuration (D-19 labelling).

---

## 8. Acceptance criteria

### 8.1 For this document

- [ ] User has seen the bootstrap suggestion list and this log together.
- [ ] Every P0 ruling (6.8) is ruled, or explicitly deferred with its
      blocked work acknowledged.
- [ ] No `OPEN` item has been treated as decided in any code or claim.

### 8.2 Bootstrap exit gate (all must hold; none hold today)

- [ ] Seed builds from a clean checkout by a documented command.
- [ ] Parity matrix 100% complete and mechanically checked (4.4).
- [ ] Must-reject corpus: 100% rejected, 0 accepted (4.2, D-31).
- [ ] Must-accept + equivalence + diagnostic corpora green.
- [ ] C comparison measured and published per 4.1, pass bar per D-30 —
      or the shortfall published with the same prominence.
- [ ] Go compile-time comparison measured and published per 4.3, pass
      bar per D-32 — or the shortfall published likewise.
- [ ] `unsafe` inventory complete, each block with a safety argument.
- [ ] Fuzzing run recorded (duration, corpus, findings) with zero
      gate failures.
- [ ] README claims match measured evidence exactly; anything
      unmeasured is labelled unverified.
- [ ] **Stop point honoured:** bootstrap complete → report to user →
      await the user's suggestions before any post-bootstrap work (C-6).

### 8.3 Claim discipline

| Claim | Minimum evidence |
|---|---|
| "Fast as C" | 4.1 method + D-30 bar met + raw data published |
| "Memory-safe as Rust" | 4.2 corpus 100%/0 + `unsafe` audit + fuzz record |
| "Compile fast as Go" | 4.3 method + D-32 bar met + raw data published |
| "Trilingual 1:1:1" | 4.4 matrix + equivalence corpus, both 100% |
| "Self-hosting" | D-21 stage criterion met on the self-compiled compiler |
| Anything else | Labelled proposal, unverified, or not claimed |

---

## 9. Decision log (to be filled by rulings)

| ID | Ruling | Decided by | Date | Supersedes |
|---|---|---|---|---|
| _(none yet — all D-items in Section 6 are OPEN)_ | | | | |

When a ruling is made, copy its D-id here with the user's exact choice.
The D-item text in Section 6 stays as the record of options considered.

---

## 10. Summary for the user

Bootstrap is blocked on rulings, not on typing. Twelve P0 decisions
(6.8) fix the seed's shape: canonical trilingual forms, Banglish
standard, normalisation, identifier rules, ownership shape, checker
strictness, `unsafe` boundary, error handling, generics/macros scope,
seed scope, targets, and the stdlib whitelist. The measurement bars
for C, Rust-safety, and Go compile-time should be ratified *before*
the first numbers exist, so the bars judge the compiler rather than
the compiler choosing its bars. Until then, the honest status of every
charter comparison is one word: **unverified**.
