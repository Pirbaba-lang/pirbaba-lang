# 99 — Bootstrap Conformance Test Suite (v2)

> **Status: DESIGN ONLY — UNIMPLEMENTED.**
> At the time of writing the repository contains a charter, a README, and
> empty `asm/`, `bench/`, `docs/`, `tests/` directories. There is **no**
> compiler, **no** test runner, **no** corpus on disk, **no** keyword
> registry, and **no** measured C / Rust / Go numbers. Nothing in this
> document is evidence that any of it works. Every "must" below is a
> requirement on future work, not a description of present behaviour.
>
> Scope of this slice: the design of the conformance suite — accept/reject
> corpus, trilingual triples, oracle, runner, and the C-speed / Rust-safety /
> Go-compile-time acceptance gates. It does not define the grammar, the
> type system, or code generation; sibling slices own those. Where this
> document needs concrete syntax to make a test readable, it uses the
> *proposed* bootstrap surface in §4 and marks it as such. If a sibling
> slice freezes different spellings, the corpus changes spelling, not shape.

Charter anchors (from `CHARTER.md`, verbatim in intent):

1. Trilingual 1:1:1 — every keyword/type/builtin/diagnostic in English,
   Bangla script, Banglish. No subset.
2. Fast as C — measured vs `gcc -O2` every step, geomean reported, no
   claim without numbers.
3. Memory-safe as Rust — ownership/borrow, no null, bounds-checked,
   `unsafe` explicit.
4. Compile fast as Go — measured compile time every step.
5. Assembly-written bootstrap seed; self-hosting endgame.
6. Accurate over volume. Bootstrap only, then ask user for suggestion.

---

## 1. What "conformance" means here

A build of Pirbaba **conforms** at a given bootstrap stage iff, on a
recorded machine, with a recorded compiler binary hash:

- **Accept corpus:** every accept case compiles, runs, and produces exactly
  the specified stdout, stderr, and exit status (§6).
- **Reject corpus:** every reject case fails to compile (or, for the small
  runtime-trap class, traps at run time) with exactly the specified error
  code and span class (§7), and produces **no** executable and **no**
  partial output.
- **Trilingual triples:** every corpus case exists in English, Bangla
  script, and Banglish forms that are proven equivalent by the rules in
  §5 — not merely present as three files.
- **Safety gate:** the Rust-safety criteria in §10.2 pass.
- **Speed gates:** the C and Go criteria in §10.1 / §10.3 are *measured and
  reported* at every stage, and *met* at the stage thresholds stated there.
- **Determinism:** compiling the same input twice yields byte-identical
  output (§8.4); at self-hosting stages, stage *n+1* built by stage *n*
  passes the identical corpus (§11).

A single failing case = non-conforming. There is no percentage pass for
correctness. Percentages are for reporting progress only and must never be
stated as conformance.

### 1.1 Non-goals

- Conformance is not a tutorial, style guide, or benchmark marketing page.
- The suite does not test unspecified behaviour. If the spec is silent,
  the case does not enter the corpus until the spec speaks; the gap is
  logged as an open question (§13), not papered over with a guess.
- The suite does not bless implementation details (register allocation,
  exact assembly text) except where determinism/self-hosting requires it.

---

## 2. Design principles

1. **Corpus is data, runner is dumb.** Cases are plain files plus a
   manifest. The runner contains no per-case logic; adding a case never
   requires editing the runner. This keeps the suite usable by the
   assembly seed, the self-hosted compiler, and any future reimplementation
   without change.
2. **One behaviour per case.** A reject case contains exactly one defect.
   If fixing that defect would still leave it rejecting, the case is
   invalid — it cannot prove the intended check exists.
3. **The oracle is the manifest, not the compiler.** Expected stdout, exit
   status, and error code are written by hand from the spec *before* the
   compiler is run. Generating goldens from compiler output ("bless mode")
   is forbidden for accept/reject expectations; see §8.3.
4. **Trilingual is mechanical, not editorial.** Completeness of the 1:1:1
   mapping is checked by a program against a keyword registry (§5.2), not
   by a human reading three columns and nodding.
5. **Every bug leaves a guard.** Any defect found by hand, by fuzzing, or
   by a user becomes a corpus case in the same change that fixes it.
   Deleting or weakening a case to go green is prohibited; a case may only
   change when the *spec* changes, and the commit must cite the spec change.
6. **Honest staging.** Bootstrap thresholds are looser than final ones and
   are labelled as such. Meeting a bootstrap gate is never reported as
   meeting the charter (§10).
7. **Local, reproducible, offline.** The suite runs locally with no network,
   no package downloads, and no wall-clock or locale dependence in expected
   outputs. (Per standing project direction, Pirbaba verification is local;
   this design assumes no CI service.)

---

## 3. Corpus layout (proposed, not yet created)

```text
tests/conformance/
  manifest.toml            # single source of truth: every case, one entry
  registry.toml            # keyword/type/builtin/diagnostic triples (§5.2)
  accept/
    lex/  parse/  types/  ownership/  control/  arith/  strings/
    arrays/  structs/  functions/  modules/  unsafe/  runtime/
      A-<AREA>-<NNN>.en.prr
      A-<AREA>-<NNN>.bn.prr
      A-<AREA>-<NNN>.bl.prr
      A-<AREA>-<NNN>.stdout      # shared by the triple
      A-<AREA>-<NNN>.exit        # shared; default 0 if absent
      A-<AREA>-<NNN>.stdin       # optional
  reject/
    lex/  parse/  types/  ownership/  bounds/  null/  unsafe/  names/
      R-<AREA>-<NNN>.en.prr
      R-<AREA>-<NNN>.bn.prr
      R-<AREA>-<NNN>.bl.prr
      R-<AREA>-<NNN>.error       # error code + span class, shared
  trap/                      # compiles, must trap at runtime (§7.3)
      T-<AREA>-<NNN>.{en,bn,bl}.prr
      T-<AREA>-<NNN>.trap        # trap kind + exit status class
  bench/                     # §10 programs, with C/Rust/Go counterparts
      <name>.prr  <name>.c  <name>.rs  <name>.go  <name>.stdout
  runner/                    # the harness (§9); not part of the language
```

Rules:

- Case IDs are permanent. `A-OWN-003` never changes meaning; a retired case
  is marked `retired = true` with a reason in the manifest, never deleted
  and never reused.
- `.en` = English, `.bn` = Bangla script, `.bl` = Banglish (Roman Bangla).
  The extension `.prr` is the language extension from the README.
- Shared expectation files (`.stdout`, `.exit`, `.error`, `.trap`) are
  shared by all three language forms *by construction*: there is one file,
  so the three forms cannot drift apart in expectation.
- No case may depend on another case's output, on file ordering, or on
  state left by a previous case. Each case compiles in a fresh temp dir.
- Corpus files are UTF-8, LF line endings, no BOM, final newline. The
  runner rejects corpus files that violate this (a corpus bug, reported
  separately from a compiler failure).

### 3.1 Manifest schema

One entry per case; the runner validates the manifest before running
anything and fails fast on schema errors.

```toml
[[case]]
id        = "A-OWN-003"
kind      = "accept"          # accept | reject | trap | bench
area      = "ownership"
stage     = "B1"              # earliest bootstrap stage that must pass it
spec      = "docs/design/<slice>.md#<anchor>"   # normative source; required
stdout    = "accept/ownership/A-OWN-003.stdout"
exit      = 0
# reject cases instead carry:  error = "E0301", span = "token"
# trap cases instead carry:    trap  = "bounds", exit_class = "trap"
# optional: stdin = "...", args = ["..."], timeout_ms = 2000,
#           platforms = ["x86_64-linux"], retired = false, note = "..."
```

- `spec` is mandatory. A case without a normative citation is a guess and
  is refused by manifest validation. This is the mechanism that keeps the
  corpus from silently becoming the spec.
- `stage` lets the corpus be written ahead of the compiler without making
  every early run red: a stage-B0 run executes only `stage <= B0` cases and
  *reports* how many later-stage cases were skipped. Skipped is never
  reported as passed.

---

## 4. Proposed bootstrap surface used in examples

**Proposed, not frozen, not implemented.** The examples below need *some*
spelling. These triples are candidates for the registry; the conformance
*mechanism* (§5) is the deliverable, and it works unchanged whatever
spellings the language slices freeze. Banglish forms are phonetic Roman
spellings of the Bangla forms, which is the only definition of Banglish
that scales to diagnostics and identifiers.

| Concept      | English   | Bangla script | Banglish      |
|--------------|-----------|---------------|---------------|
| function     | `fn`      | `ফাংশন`       | `function`    |
| entry point  | `main`    | `প্রধান`       | `prodhan`     |
| binding      | `let`     | `হোক`         | `hok`         |
| mutable      | `mut`     | `পরিবর্তনীয়`  | `poribortoniyo` |
| return       | `return`  | `ফেরত`        | `ferot`       |
| if           | `if`      | `যদি`         | `jodi`        |
| else         | `else`    | `নাহলে`       | `nahole`      |
| while        | `while`   | `যতক্ষণ`      | `jotokkhon`   |
| for          | `for`     | `জন্য`        | `jonno`       |
| true / false | `true`/`false` | `সত্য`/`মিথ্যা` | `sotto`/`mittha` |
| print builtin| `print`   | `ছাপাও`       | `chhapao`     |
| signed 64    | `i64`     | `পূর্ণ৬৪`      | `purno64`     |
| boolean      | `bool`    | `বুল`         | `bul`         |
| unit         | `unit`    | `একক`         | `ekok`        |
| struct       | `struct`  | `কাঠামো`      | `kathamo`     |
| unsafe       | `unsafe`  | `অনিরাপদ`     | `onirapod`    |
| borrow/ref   | `ref`     | `ধার`         | `dhar`        |
| move         | `move`    | `সরাও`        | `sorao`       |

Open spelling questions are listed in §13; in particular whether type
names embed digits (`পূর্ণ৬৪` mixes Bangla digits — deliberate, to force the
lexer to decide and the corpus to pin it down), and whether `main`/
`প্রধান`/`prodhan` are keywords or merely recognised names. The corpus
must contain cases that pin whichever decision is taken.

---

## 5. Trilingual triples: the 1:1:1 mechanism

Charter rule 1 is the easiest to claim and the hardest to keep. The suite
therefore treats it as three separately checkable properties.

### 5.1 Equivalence of the three forms of a case

For every case, the `.en`, `.bn`, and `.bl` files must be the *same
program* modulo keyword/type/builtin spelling and identifier spelling.
The runner proves this in layers, strongest first, as stages allow:

1. **Behavioural (all stages):** all three compile (or reject/trap) with
   identical stdout, stderr class, and exit status against the one shared
   expectation file.
2. **Diagnostic (from first diagnostic support):** reject triples produce
   the same error code and the same span *class* (§7.2); the message text
   differs by language and is checked separately (§5.3).
3. **Structural (from first AST/IR dump support):** the compiler's
   canonical AST dump (identifiers replaced by de Bruijn-style indices,
   keywords by concept IDs) is byte-identical across the triple. This
   catches "same output by coincidence" — e.g. a Bangla keyword silently
   parsed as an identifier that happens not to be called.

Layer 1 alone is acceptable only at the earliest stage and must be
reported as such.

**Mixed-language files.** Decision proposed for the spec slices to ratify:
mixing forms within one file (English `fn`, Bangla `যদি`, Banglish
`ferot`) is *accepted* — each token is recognised in all three spellings
always — because forbidding it would require a per-file language mode that
the charter does not mention. A style lint may warn; conformance must not
reject. Corpus cases `A-TRI-*` pin this: fully mixed, mixed within one
function, mixed within one expression, and identifiers in Bangla script
bound in one form and used after a keyword of another form. If the spec
instead chooses a per-file mode, these become reject cases and a
mode-declaration case set replaces them — either way the decision is
pinned by tests, not by accident.

**Identifiers.** Bangla-script identifiers, Banglish identifiers, and
English identifiers are all ordinary identifiers; none is a keyword in
another language's spelling unless the registry says so. Reject cases pin
the collisions: a user identifier equal to a keyword in *any* of the three
spellings is rejected in *all* files (e.g. naming a variable `jodi` in an
English file). This is the price of always-on trilingual lexing and must be
a conscious spec decision, tested either way.

### 5.2 Registry completeness (no subset, mechanically)

`registry.toml` is the single list of every keyword, type name, builtin,
and diagnostic code, each with exactly three spellings/messages:

```toml
[[concept]]
id = "kw.if"
en = "if"
bn = "যদি"
bl = "jodi"

[[diagnostic]]
code = "E0301"
en = "use of moved value `{name}`"
bn = "সরানো মান `{name}` ব্যবহার করা হয়েছে"
bl = "sorano man `{name}` bebohar kora hoyeche"
```

The suite fails if:

- any concept lacks any of the three forms, or any form is empty;
- any spelling collides with another concept's spelling in any language
  (the lexer would be ambiguous);
- the compiler accepts a keyword spelling not in the registry, or rejects
  one that is (checked by generated probe cases: one minimal program per
  registry entry per language, generated by the runner from the registry —
  so adding a keyword without tests is impossible, and adding it without
  all three forms fails before any case runs);
- a diagnostic code is emitted that is not in the registry, or a registry
  diagnostic is unreachable by any reject case (coverage of the error
  catalogue, §8.2).

Generated probes supplement, never replace, hand-written cases: probes
prove *presence*, hand-written cases prove *meaning*.

### 5.3 Diagnostics in three languages

- The compiler selects diagnostic language by an explicit flag/env
  (`--lang=en|bn|bl`, exact spelling TBD by CLI slice), defaulting to
  English. It must **not** guess from source content — a Bangla source file
  with `--lang=en` produces English diagnostics; corpus cases pin this.
- For each reject case, the runner runs all three source forms × all three
  diagnostic languages (9 runs) once diagnostics exist: error code and span
  identical in all 9; message text equal to the registry template with
  placeholders substituted. Before message templates are frozen, the check
  is code + span + "message is non-empty and in the requested script"
  (script detection: presence of Bengali block U+0980–U+09FF for `bn`,
  absence for `en`/`bl`), reported as a weaker check.
- Placeholders (`{name}`, `{type}`, …) are substituted identically in all
  three languages; a template whose placeholder set differs across
  languages fails registry validation.

### 5.4 Unicode and span discipline

Bangla script forces decisions ASCII languages dodge; the corpus pins each:

- Source is UTF-8. Invalid UTF-8 → reject `E0001`-class, never a crash,
  never lossy replacement. Overlong encodings and surrogates likewise.
- Normalisation: source is **not** normalised before lexing (proposed).
  Canonically-equivalent spellings of a keyword (e.g. precomposed vs
  decomposed nukta forms) — either both accepted as the keyword or the
  non-registry form rejected; a case pins whichever the spec chooses.
  Silent "accepts one, treats other as identifier" is a conformance bug.
- Spans are reported as byte offset + line + column in Unicode code
  points (proposed). Columns in bytes or grapheme clusters would each be
  defensible; mixing them is not. Cases with combining marks before the
  error token pin the column arithmetic.
- Identifiers may contain Bangla letters and combining marks per a stated
  identifier grammar (spec slice owns it); ZWJ/ZWNJ handling is pinned by
  accept and reject cases, since both occur in real Bangla text.
- String literals: Bangla text round-trips byte-exactly to stdout; escape
  rules identical in all three source forms; no locale-dependent casing or
  collation anywhere in the compiler (a `LANG=bn_BD` vs `LANG=C` run must
  produce identical output — runner checks one case under both).

---

## 6. Accept corpus design

Each entry: ID, what it proves, minimal shape. The list is the *bootstrap
floor*, not the ceiling — areas grow with the language, and §8.2 sets
coverage rules for growth. Examples use the §4 proposed surface.

### 6.1 Lexical / syntactic (`A-LEX-*`, `A-PARSE-*`)

- Empty `main`; `main` returning unit; comments (line/block per spec) in
  all positions incl. inside expressions; whitespace extremes (tabs, CRLF
  input accepted or rejected — pinned, §5.4); integer literals: `0`, max
  `i64`, underscores if specced, Bangla-digit literals if specced;
  string escapes; nested blocks; shadowing in inner scope; expression
  statement vs tail expression per spec; operator precedence and
  associativity table — one case per precedence pair that could be
  confused, with stdout that differs under the wrong parse.

### 6.2 Arithmetic & control (`A-ARITH-*`, `A-CTRL-*`)

- `+ - * / %` on `i64` incl. negative operands (division truncation and
  remainder sign pinned by values that distinguish C-style from
  Euclidean); comparison operators; short-circuit `&&`/`||` proven by a
  side-effecting RHS that must not run; `if`/`else` chains; `while` with
  zero, one, many iterations; `for` over ranges if specced; early
  `return` from nested loops; recursion depth ≥ 10,000 frames or the
  specced limit, whichever the spec promises — pinned, not assumed.

### 6.3 Types (`A-TYPE-*`)

- Inference where specced; explicit annotations agreeing with inference;
  `bool` not usable as integer and vice versa is a *reject* (§7) — the
  accept side pins explicit conversion builtins if they exist; struct
  construction, field access, nested structs; arrays: literal, indexing,
  length builtin; string length/concat builtins — each builtin in the
  registry gets at least one accept case *per language form* via the
  triple, which is how builtin 1:1:1 is proven behaviourally.

### 6.4 Ownership / borrow (`A-OWN-*`) — the Rust-safety accept side

- Move then use of the *destination*; copy types used after "move";
  shared borrows coexisting; mutable borrow exclusive but released after
  last use (NLL-style) if specced; borrow of a field while another field
  is mutated, if specced; reborrow; passing by value/ref/mut-ref;
  returning a borrow tied to an input lifetime, if lifetimes are specced
  at bootstrap. Each accept case is paired with its reject twin (§7.1)
  differing by one line — the pair proves the checker draws the line where
  the spec says, not merely that it draws a line somewhere.

### 6.5 Functions / modules (`A-FN-*`, `A-MOD-*`)

- Multiple functions, mutual recursion, forward reference (order
  independence) or its rejection — pinned; arity and argument order;
  separate compilation / module import once specced, including a Bangla-
  named module imported from an English file and vice versa.

### 6.6 Unsafe (`A-UNSAFE-*`)

- `unsafe` block performing exactly the operations the spec reserves to it
  (raw pointer deref, FFI call, etc. — spec slice owns the list), with
  observable correct output. The accept side matters: `unsafe` must be a
  real, usable escape hatch, not a keyword that only appears in rejects.

### 6.7 Runtime / I/O (`A-RUN-*`)

- `print` of each printable type incl. Bangla strings byte-exact; stdin
  reading if specced; argv if specced; exit status propagation (return
  value → process exit code mapping pinned, incl. negative/large values);
  large output (≥ 1 MiB) without truncation; program that prints nothing.

### 6.8 Trilingual (`A-TRI-*`)

- The mixed-language and identifier cases of §5.1; every registry keyword
  exercised in a hand-written program in each form (probes of §5.2 cover
  presence; these cover meaning in combination); Bangla identifiers,
  Banglish identifiers with digits/underscores; a program whose *only*
  difference across the triple is spelling, with structural-dump equality
  (§5.1 layer 3) once available.

Illustrative triple (proposed surface, §4):

```text
# A-CTRL-001.en.prr                # A-CTRL-001.bn.prr              # A-CTRL-001.bl.prr
fn main() -> unit {                ফাংশন প্রধান() -> একক {            function prodhan() -> ekok {
  let mut i: i64 = 0;                হোক পরিবর্তনীয় i: পূর্ণ৬৪ = 0;      hok poribortoniyo i: purno64 = 0;
  while i < 3 {                      যতক্ষণ i < 3 {                    jotokkhon i < 3 {
    print(i);                          ছাপাও(i);                         chhapao(i);
    i = i + 1;                         i = i + 1;                        i = i + 1;
  }                                  }                                 }
}                                  }                                 }
# shared A-CTRL-001.stdout:  0\n1\n2\n      shared exit: 0
```

(Identifier `i` is deliberately identical in all three; other cases use
translated identifiers to prove identifiers are free, not keyword-bound.)

---

## 7. Reject corpus design

### 7.1 Categories

Every category below is a charter or spec promise that must be *seen* to
be enforced. One defect per case (§2.2); each reject case names the error
code it expects.

| Area | Must reject (examples) |
|------|------------------------|
| `R-LEX` | invalid UTF-8; unterminated string/comment; illegal character; integer literal out of range; keyword used as identifier (any of 3 spellings, §5.1) |
| `R-PARSE` | missing brace/semicolon per spec; dangling `else` ambiguity resolved wrongly is an accept-side pin, malformed forms reject; `return` outside function; duplicate `main`; no `main` (link-stage reject, still a reject case) |
| `R-NAME` | undefined name; use before declaration where specced; duplicate definition in same scope; unknown field; unknown module |
| `R-TYPE` | `i64` + `bool`; condition not `bool`; argument type/count mismatch; return type mismatch; assignment to immutable binding; assignment type mismatch; comparing incompatible types; indexing non-array; calling non-function |
| `R-OWN` | use after move; move out of borrowed content; two live mutable borrows; mutable + shared borrow overlap; borrow outlives owner; assigning through shared borrow; returning reference to local |
| `R-NULL` | any null/nil literal or null-producing construct the spec forbids — the case set proves "no null" is enforced, and the accept side proves the specced alternative (e.g. option type) works |
| `R-BOUNDS` | compile-time-known out-of-bounds index where the spec requires static rejection (runtime-known is a trap case, §7.3 — the split itself is pinned) |
| `R-UNSAFE` | each unsafe-only operation attempted outside `unsafe`; `unsafe` required but missing at FFI boundary; (and: redundant `unsafe` is accept-or-warn per spec — pinned, not assumed) |
| `R-TRI` | near-miss keyword spellings in each language (e.g. wrong conjunct form) must not be silently accepted as the keyword nor as a fresh identifier where that would mask a typo — exact behaviour per spec, pinned either way |

### 7.2 What a reject case asserts

- Compilation exits non-zero; **no executable is produced** (runner checks
  the output path does not exist afterwards — a compiler that emits a
  binary *and* an error fails conformance).
- Exactly the expected **error code** (first diagnostic; additional
  cascading diagnostics are permitted only if the spec allows recovery,
  and the first code must still match).
- **Span class:** `token` (span covers the offending token), `line`, or
  `file` — coarse enough to survive implementation changes, strict enough
  to catch "error reported at line 1 always". Exact byte spans are asserted
  only for a small `R-SPAN-*` set that pins §5.4 column arithmetic.
- Message language behaviour per §5.3.
- The compiler does not crash: exit status is the specced error status,
  not a signal, not a panic trace, not a hang (runner timeout, §9).

Error codes are stable API: once published in the registry, a code's
meaning never changes; new meanings get new codes. Renumbering breaks
every reject case and every user's scripts, so the suite treats it as a
spec change requiring manifest-wide review.

### 7.3 Trap corpus (compiles, must fail safely at runtime)

Memory safety is partly a runtime property. Trap cases must terminate
with the specced trap status, print nothing after the trap point, and
never exhibit undefined behaviour (checked under §10.2 tooling):

- `T-BOUNDS-*`: runtime index out of bounds (negative, == length, huge);
- `T-ARITH-*`: division by zero; `i64` overflow in debug/checked mode and
  its specced behaviour in release mode (wrap vs trap is a spec decision —
  both modes get cases pinning it; silently inheriting x86 behaviour is
  non-conforming);
- `T-STACK-*`: unbounded recursion → specced stack-overflow behaviour,
  not a segfault with arbitrary state;
- `T-ALLOC-*`: allocation failure behaviour if specced at bootstrap.

A trap that becomes a segfault, a hang, or wrong output is a safety-gate
failure (§10.2), not merely a corpus failure.

---

## 8. Corpus quality rules

### 8.1 Size targets per stage (floor, not goal)

| Stage | Accept | Reject | Trap | Notes |
|-------|--------|--------|------|-------|
| B0 (seed assembles, trivial program) | ≥ 10 | ≥ 5 | 0 | triples from day one — retrofitting trilingual is how subsets happen |
| B1 (core language: control, types, functions) | ≥ 80 | ≥ 60 | ≥ 5 | every registry entry probed (§5.2) |
| B2 (ownership/borrow enforced) | ≥ 150 | ≥ 150 | ≥ 15 | accept/reject ownership pairs (§6.4) complete |
| Self-hosting | all of the above | | | identical corpus at every stage (§11) |

Counts are reported, never celebrated: charter rule 6 (accurate over
volume) applies to tests too. A case that proves nothing new is removed
by retiring it, with reason.

### 8.2 Coverage rules

- Every registry concept: ≥ 1 generated probe per language + ≥ 1
  hand-written case using it meaningfully.
- Every diagnostic code: ≥ 1 reject case producing it (registry
  reachability, §5.2).
- Every spec rule that says "must reject" / "must accept": ≥ 1 case citing
  that rule in its manifest `spec` field. The runner can list spec anchors
  with no citing case — that list is the suite's own TODO and is printed
  in every report.
- Branch coverage of the compiler itself is *reported* if tooling exists
  for the implementation language, but is not a gate at bootstrap; corpus
  coverage of the *spec* is the gate.

### 8.3 No bless mode

Expected outputs are authored from the spec. If compiler output and
expectation disagree, the default assumption is the compiler is wrong.
Changing an expectation requires citing the spec text that supports the
new expectation in the same commit. Tooling may *display* diffs; it must
not have a flag that rewrites expectations from actual output. (This rule
exists because bless-mode is how test suites quietly become snapshots of
bugs.)

### 8.4 Determinism cases

- Same input compiled twice → byte-identical binary (or object, per stage).
- Same program in three language forms → binaries need not be identical
  (debug info may embed source paths), but with debug info stripped /
  paths normalised per spec they *should* converge; the stage at which
  byte-identity across the triple becomes required is decided when debug
  info is specced, and a case pins it from then on.
- Compilation result independent of file mtime, directory, environment
  locale, and hash-seed-style randomness: runner recompiles one case under
  varied env and compares.

### 8.5 Fuzzing and property tests (complement, not substitute)

- **Lexer/parser fuzz:** random bytes and mutated corpus files must never
  crash, hang, or produce an executable from invalid input; any crash
  becomes a reject case (§2.5). Minimum budget per stage reported in the
  run summary (e.g. B1: 10⁵ inputs, seed recorded).
- **Round-trip property:** pretty-printing (if/when specced) then
  re-parsing yields identical canonical AST; and translating a program
  en→bn→bl→en via registry spellings yields identical canonical AST —
  this is §5.1 layer 3 generalised beyond hand-written triples.
- **Differential arithmetic:** generated integer expressions evaluated by
  Pirbaba vs a reference evaluator (the C counterpart, §10.1) must agree,
  including overflow/trap classification. Seeds recorded; failures
  minimised into corpus cases.

Fuzz/property failures block conformance exactly like corpus failures.

---

## 9. Runner design

**Unimplemented.** Design constraints for whoever builds it:

- **Language of the runner:** not Pirbaba (it must test the seed before
  self-hosting) and not a heavyweight framework. A single dependency-free
  script (POSIX shell + coreutils, or Python 3 stdlib if the project
  accepts that dependency explicitly) that any contributor can run.
  The decision and its rationale are recorded when made; the corpus format
  (§3) must not depend on it.
- **Interface:** `run [--stage B1] [--only <id-prefix>] [--lang en|bn|bl|all]
  [--jobs N] [--report <file>]`. Exit 0 iff conforming at the requested
  stage; exit 1 on any failure; exit 2 on harness/manifest error (never
  conflated with compiler failure).
- **Isolation:** fresh temp dir per case; per-case compile timeout and run
  timeout (default 2 s / 2 s, manifest-overridable); resource caps where
  the OS allows; no network; stdin from manifest file or `/dev/null`.
- **Comparison:** stdout byte-exact (no newline munging — Bangla text and
  trailing-newline bugs are exactly what byte-exactness catches); stderr
  checked by class/code, not byte-exact, except the `R-SPAN`/diagnostic
  set of §5.3; exit status exact for accept, class-exact for reject/trap.
- **Report:** machine-readable (JSON) plus a human summary: stage, compiler
  path + hash, machine description, counts by kind/area/language,
  pass/fail/skip with IDs, first-failure diffs, fuzz seeds and budgets,
  benchmark table (§10) when requested. A report that omits skipped counts
  or machine/compiler identity is invalid.
- **Parallelism:** cases are independent (§3) so `--jobs` is safe; report
  ordering is sorted by case ID regardless of completion order.
- **No silent retries.** A flaky case is a bug (in compiler, corpus, or
  runner) and is reported as failing until root-caused. Retrying to green
  is prohibited for the same reason as bless mode.

---

## 10. The three charter gates: C speed, Rust safety, Go compile time

Correctness conformance (§§6–8) is necessary but not sufficient: the
charter makes three comparative promises. Each gate below defines the
measurement, the comparison, and the staged threshold. **No numbers exist
yet; any claim made before this measurement runs is a charter violation
(rule 2: no claim without numbers).**

### 10.1 Fast as C (runtime)

- **Benchmark set** (`tests/conformance/bench/`): small, whole-program,
  stdout-verified programs covering distinct costs — integer loop /
  arithmetic, recursion (fib), array traversal + bounds checks, string
  building, struct-heavy traversal, sorting, hashing, allocation churn
  (once allocation exists). Each has hand-written, idiomatic counterparts
  in C, Rust, and Go implementing the *same algorithm*; outputs must match
  the shared `.stdout` before timing counts (a fast wrong program scores
  zero and fails the run).
- **Baselines:** `gcc -O2` (charter-specified) for C; `rustc -O` and
  `go build` recorded for context. Compiler versions recorded in the
  report; baselines rebuilt on the same machine in the same run, never
  copied from the internet or a previous machine.
- **Method:** ≥ 3 warmup + ≥ 10 timed runs per program (more for sub-10 ms
  programs, scaled by repetition inside the program where needed); report
  median and min; same input, same machine, CPU governor / load noted;
  Pirbaba measured in its release mode with bounds checks **on** unless
  the spec defines an unchecked mode — safety may not be traded for the
  benchmark (§10.2). If an unchecked mode exists, both numbers are
  reported and the checked number is the gate.
- **Metric:** per-program ratio `pirbaba_median / gcc_O2_median`, and the
  **geomean** of ratios across the set (charter-specified). Arithmetic
  mean of ratios is not reported; it is dominated by outliers.
- **Staged thresholds** (geomean ratio; lower is better):

  | Stage | Gate | Meaning |
  |-------|------|---------|
  | B0–B1 | report only | numbers published, no pass/fail; absence of numbers is the failure |
  | B2 | ≤ 2.00 | within 2× of C while ownership/bounds are enforced |
  | Pre-1.0 | ≤ 1.25 | approaching charter |
  | 1.0 (charter) | ≤ 1.10, and no single benchmark > 1.50 | "fast as C" as an honest, checkable statement |

  Thresholds may be tightened by spec change; loosening requires user
  ruling, recorded. Meeting B2's 2.00 must never be reported as "fast as
  C" — it is "within 2× of C at B2, charter gate not yet met".

### 10.2 Memory-safe as Rust

Safety is proven by rejection + absence of UB, not by benchmark:

- **Reject/trap completeness:** 100% of `R-OWN`, `R-NULL`, `R-BOUNDS`,
  `R-UNSAFE`, and trap cases behave as specified (§7). This is the
  primary evidence and it is binary.
- **No-UB evidence:** accept corpus + bench set run clean under available
  dynamic checkers for the generated code (e.g. Valgrind / ASan-instrumented
  runtime if the backend permits; the exact tool is recorded, and "no tool
  available" is reported as a gap, not skipped silently). Fuzz inputs
  (§8.5) likewise never crash the *compiler* and never yield a binary that
  crashes on the fuzz-derived input.
- **Unsafe audit:** every `unsafe` block in Pirbaba-written code (std lib,
  self-hosted compiler) is enumerated in the report with a one-line safety
  justification; growth in count is visible per stage. Safe code must not
  be able to cause UB through safe APIs — each unsafe-backed API gets
  reject/trap cases attempting misuse from safe code.
- **Comparison honesty:** "as Rust" is claimed only in the scoped sense:
  ownership/borrow checking, no null, bounds checks, explicit `unsafe`
  (charter rule 3's own list). The suite does not claim Rust's full
  guarantee surface (e.g. thread safety) until/unless the spec adds it,
  at which point cases are added before the claim is made.

### 10.3 Compile fast as Go (compile time)

- **Measurement:** wall-clock compile time for (a) hello-world, (b) each
  bench program, (c) the largest corpus program, and (d) at self-hosting,
  the compiler's own source — the only number that ultimately matters.
  Cold (fresh temp dir, no caches) and warm reported separately; median of
  ≥ 10 runs; machine and compiler hash recorded as in §10.1.
- **Baseline:** `go build` of the Go counterpart programs on the same
  machine in the same run. `gcc -O2` and `rustc -O` compile times recorded
  for context (the charter's compile-time bar is Go, its runtime bar is C;
  confusing the two in reporting is a defect).
- **Metric:** ratio `pirbaba_median / go_median` per program + geomean,
  plus absolute seconds and lines/second for the self-host compile.
- **Staged thresholds** (geomean ratio):

  | Stage | Gate |
  |-------|------|
  | B0–B1 | report only |
  | B2 | ≤ 2.00 |
  | Pre-1.0 | ≤ 1.50 |
  | 1.0 (charter) | ≤ 1.25, and hello-world cold compile ≤ 1 s on the recorded reference machine |

  Incremental/rebuild compile time is out of scope until the spec promises
  it; if promised, it gets its own measurement before it gets a claim.

### 10.4 Reporting format for all three gates

Every conformance report (§9) contains one table, even at report-only
stages:

```text
stage B1 | pirbaba <hash> | gcc <ver> -O2 | rustc <ver> -O | go <ver>
machine: <cpu, ram, os, kernel>
bench        pirbaba_ms  gcc_ms  ratio   go_compile_ms  pirbaba_compile_ms  ratio
fib          ...         ...     ...     ...             ...                 ...
...
runtime geomean vs gcc -O2: X.XX   (gate B1: report only)
compile geomean vs go:      X.XX   (gate B1: report only)
safety: reject R-OWN n/n, R-NULL n/n, R-BOUNDS n/n, R-UNSAFE n/n, traps n/n,
        dynamic-checker findings: 0, unsafe blocks in tree: N
```

Blank cells are reported as `not measured — <reason>`, never omitted.

---

## 11. Bootstrap & self-hosting conformance

Charter rule 5: assembly seed first, self-hosting endgame. The corpus is
the fixed point that makes "self-hosting" checkable rather than rhetorical:

1. **Stage 0:** assembly-written seed compiles the B0/B1 accept corpus and
   rejects the corresponding reject corpus. (The seed need not compile
   itself; it is assembly.)
2. **Stage 1:** first Pirbaba-written compiler, built by the seed (or by
   whatever bootstrap path the bootstrap slices define), passes the
   identical corpus at its stage.
3. **Stage 2:** stage 1 compiles the compiler source → stage 2 binary.
   Stage 2 passes the identical corpus.
4. **Fixed point:** stage 2 compiles the compiler source → stage 3.
   Stage 2 and stage 3 binaries are byte-identical (given §8.4
   determinism), and both pass the full corpus including bench gates.
   Only then is "self-hosting" claimed, and the claim cites the hashes.
5. At every stage, the trilingual triples pass in all three forms: a
   self-hosted compiler that only accepts English source is non-conforming
   even if it compiles itself. Additionally, once the compiler source
   exists in Pirbaba, at least one full build of it from the Bangla-script
   form and one from the Banglish form (registry-translated, §8.5) must
   produce a corpus-passing compiler — the strongest possible 1:1:1 proof.
6. Regression rule across stages: a later stage passing fewer cases than
   an earlier stage is a release blocker, full stop.

---

## 12. Acceptance criteria for this slice's future implementation

This document is done when reviewed; the *suite* is done, per stage, when
all of the following are demonstrably true with a report (§9/§10.4) as
evidence — not asserted in prose:

- [ ] `tests/conformance/` exists with manifest + registry; manifest
      validation rejects entries without `spec` citations and registry
      entries missing any of the three forms (§§3.1, 5.2).
- [ ] Runner exists, honours the §9 interface/exit codes, isolates cases,
      enforces timeouts, and has no bless/retry mode (§§8.3, 9).
- [ ] Corpus meets the stage floor (§8.1) with every case present as an
      en/bn/bl triple sharing one expectation file (§§3, 5.1).
- [ ] Generated registry probes run and pass; diagnostic reachability
      check passes (§5.2).
- [ ] Accept, reject, and trap corpora pass 100% at the claimed stage;
      skipped later-stage cases are counted and reported (§§1, 3.1).
- [ ] Reject cases produce no executable; trap cases trap cleanly (§7).
- [ ] Fuzz/property budgets for the stage ran with recorded seeds and no
      unresolved crashes (§8.5).
- [ ] C/Rust/Go table (§10.4) is filled with same-machine, same-run
      numbers; stage thresholds met or explicitly reported unmet (§10).
- [ ] Determinism checks pass (§8.4); at self-hosting, the §11 fixed-point
      hashes are recorded.
- [ ] Report names compiler hash, machine, tool versions, and every
      `not measured` gap. No charter claim ("fast as C", "safe as Rust",
      "compiles as fast as Go", "self-hosting", "trilingual 1:1:1") is
      made in any user-facing text without the corresponding line of that
      report behind it.

Until the first box is ticked, the correct status of conformance is:
**designed, unimplemented, unverified.**

---

## 13. Open questions (for user / sibling slices)

1. Keyword spellings (§4): ratify or replace, especially Banglish forms —
   phonetic-of-Bangla (proposed) vs English-loanword spellings, and digits
   inside type names (`পূর্ণ৬৪` vs `পূর্ণ64` vs a word form).
2. Mixed-language files accepted (§5.1, proposed) or per-file language
   mode? This flips `A-TRI-*` between accept and reject.
3. Keyword-spelling identifiers rejected in all files (§5.1) — accept the
   collision cost of always-on trilingual lexing?
4. Overflow semantics: trap, wrap, or mode-dependent (§7.3)? Division/
   remainder sign convention (§6.2)?
5. Diagnostic language selection flag spelling and default (§5.3); span
   column unit (§5.4, code points proposed).
6. Runner implementation language (§9): shell-only vs Python 3 stdlib
   dependency.
7. Benchmark set membership and whether the 1.0 thresholds (§10) match the
   user's intent for "as C / as Go", or should be stricter (≤ 1.00).
8. Which bootstrap stage first requires structural (AST-dump) triple
   equality (§5.1 layer 3) and cross-triple binary identity (§8.4)?

Per charter rule 6 — bootstrap only, then ask user for suggestion — these
questions are the handoff. No corpus or runner code should be written
until at least questions 1–3 are answered, since they determine the shape
of every file in §3.
