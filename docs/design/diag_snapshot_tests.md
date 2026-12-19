# 67 — Diagnostic Snapshot / Golden Tests (Trilingual) — v2

> **Status: SPEC ONLY — UNIMPLEMENTED.**
> At the time of writing the repo has no compiler, no diagnostic registry,
> no message catalogs, no renderer, no snapshot runner, and no golden files
> (`docs/design/` and `tests/` are empty). Nothing in this document is a claim
> that any of it exists, passes, or has been measured. Diagnostic codes,
> flags, environment variables, file layouts, and thresholds below are
> **proposals to be ratified**, marked as such. Example diagnostics are
> illustrative shapes, not real Pirbaba output.

Charter anchors: (1) trilingual 1:1:1 — every diagnostic in English, Bangla
script, and Banglish, no subset; (2) fast as C, (3) memory-safe as Rust,
(4) compile fast as Go — each measured, no claim without numbers;
(6) accurate over volume.

---

## 1. Purpose

Diagnostics are a user-facing surface where the 1:1:1 rule is easiest to
break silently: a new error ships in English, Bangla lags, Banglish is
machine-transliterated, spans drift, and nobody notices until a user does.
Snapshot (golden) tests make every diagnostic's exact wording, span,
labels, notes, and help text a reviewed artifact in all three languages,
and make any change to them a visible, deliberate diff.

Non-goals: proving translations are *good* (goldens only prove they are
*unchanged* — see §9), proving runtime speed, or replacing unit tests of
the lexer/parser/type checker that produce the diagnostics.

## 2. Definitions

- **Case**: one semantic error/warning scenario, expressed as three
  token-for-token equivalent sources (`.en.prr`, `.bn.prr`, `.banglish.prr`)
  that must trigger the same diagnostic(s).
- **Golden**: the checked-in expected output for one case in one language.
- **Structured golden**: language-invariant facts plus localized strings,
  in a canonical machine-readable form (§5.2).
- **Rendered golden**: the exact human-readable text a user would see
  (§5.3).
- **Bless**: explicitly regenerating goldens from current output (§8).
  Never automatic, never in CI.
- **Registry**: the single source of truth enumerating every diagnostic
  code, severity, message keys, and placeholders (§4).

## 3. Spec

### 3.1 The 1:1:1 parity invariant

For a given case, the three language runs MUST agree on everything except
human-language prose:

| Field | Across en / bn / banglish |
|---|---|
| Diagnostic code(s), count, and order | identical |
| Severity | identical |
| Primary span (byte offset + length) | identical* |
| Label spans, label count, label order | identical* |
| Note/help count and order | identical |
| Placeholder names, count, and substituted values | identical |
| Exit code | identical |
| Stdout vs stderr routing | identical |
| Message, label, note, help prose | localized, never identical-by-fallback |

\* Spans are identical only if the three sources are laid out identically.
Because keywords differ in byte length across scripts, sources are aligned
by *token position*, and parity is asserted on token index + line, with
byte spans recorded per language. If a future source layout makes even
token alignment impossible, that is a spec change, not a test tweak.

A missing translation is a **build/test failure**, never a silent English
fallback. Charter rule 1 admits no subset; a fallback would hide exactly
the gap this suite exists to catch. (If a runtime fallback is ever wanted
for robustness, it must render an explicit "untranslated" marker and still
fail this suite — decision required before implementation, §11.)

### 3.2 Language identity checks

Goldens alone cannot catch a Bangla golden accidentally blessed from
English output. Each rendered golden therefore also passes script checks:

- **English**: prose contains no Bengali-script characters, except inside
  quoted source excerpts / identifiers.
- **Bangla**: prose contains Bengali script; Roman-script prose words are
  limited to an allowlist (identifiers, keywords quoted from source,
  diagnostic code, file paths, numbers).
- **Banglish**: prose is ASCII letters/digits/punctuation only, except
  quoted source/identifiers; spelling follows a checked-in glossary so
  the same term is always romanized the same way (no per-message drift).

### 3.3 Placeholder parity

Every message template declares placeholders (e.g. `{name}`, `{expected}`,
`{found}`). Across the three catalogs for one code: same placeholder set,
same count, same value types. Reordering for grammar is allowed only if
placeholders are named (never positional) — positional placeholders make
reordering a silent value-swap bug. Pluralization and numeral script
(Latin digits vs Bengali digits ০–৯ in prose; codes/spans/line numbers
stay ASCII) must be frozen by decision (§11) and then pinned by goldens,
not left to each translator.

### 3.4 Determinism

A golden run must be byte-identical on repeat, in parallel, and across
machines. The runner therefore pins or redacts:

- Color off, `TERM=dumb`, fixed terminal width (proposed: 80 columns) —
  wrapping must not depend on the developer's terminal.
- Locale, timezone, and language selection explicit per run (proposed:
  a `--diag-lang=en|bn|banglish` flag or env equivalent; exact spelling
  TBD with the CLI spec).
- Absolute paths redacted to the case-relative path; no temp-dir names,
  PIDs, timestamps, memory addresses, hostnames, or compiler version
  strings in goldens (version, if printed, is redacted to a placeholder).
- Line endings normalized to LF in goldens; trailing whitespace is a
  test failure, not normalized away (it is user-visible sloppiness).
- Diagnostic order is the compiler's emission order; the runner must NOT
  sort diagnostics, since order is part of the UX being pinned.
- Hash-map iteration must never reach output: any internal set that feeds
  diagnostics is sorted by a specified key before rendering.

### 3.5 Span and caret rendering under Unicode

This is where trilingual diagnostics break in practice, so it is specified
explicitly:

- Internal spans are **byte offsets** into the UTF-8 source; structured
  goldens record byte offset + byte length so correctness never depends
  on visual alignment.
- Rendered carets align by **terminal display width**: grapheme clusters,
  combining marks (e.g. Bangla vowel signs, virama conjuncts) and ZWJ
  sequences count as their rendered width, not their byte or code-point
  count. The width table/algorithm is named in the implementation and
  pinned by dedicated cases (§7).
- Tabs in source expand to a fixed tab stop (proposed: 4) in the excerpt
  and caret line alike.
- Long lines are elided by a specified rule (window around the span,
  ellipsis marker), identical across languages given identical layout.
- Invalid UTF-8 in source produces a diagnostic, not a crash or mojibake
  caret math (§10, Rust criterion).

### 3.6 Recovery and multiplicity

Cases cover single-diagnostic and multi-diagnostic runs. Spec: the
compiler caps emitted diagnostics at a specified limit with a final
"too many errors" diagnostic (itself trilingual and golden-tested), and
recovery must not cascade one root cause into many near-duplicate
diagnostics. The cap value is TBD (§11); whatever it is, a case pins it.

## 4. Design

Components (all to be built; none exist):

1. **Diagnostic registry** — one entry per code: code (proposed shape
   `E####`/`W####`, TBD), severity, message key, label/note/help keys,
   placeholder declarations. Adding a diagnostic without registry entry
   is impossible by construction (emission goes through the registry).
2. **Message catalogs** — three files keyed identically by message key.
   Completeness is checked mechanically against the registry: every key
   present in all three, no orphan keys, placeholder parity (§3.3).
3. **Renderer** — structured diagnostic → text, per §3.5. Pure function
   of (diagnostic, source, language, width); unit-testable without the
   full compiler.
4. **Snapshot runner** — discovers cases, runs the compiler per language
   under the pinned environment (§3.4), canonicalizes, diffs against
   goldens, reports per-case/per-language pass/fail with a readable diff.
5. **Bless tool** — the only writer of goldens (§8).

Proposed layout (TBD, but one case = one directory keeps the three
languages physically together so a reviewer sees all three in one diff):

```text
tests/diag/
  <case-id>/
    case.toml            # intent, expected codes, exit code, notes
    input.en.prr
    input.bn.prr
    input.banglish.prr
    golden.en.txt        # rendered
    golden.bn.txt
    golden.banglish.txt
    golden.en.json       # structured (or one shared + localized strings)
    golden.bn.json
    golden.banglish.json
```

Identifiers in the three inputs are identical ASCII by default, so the
only variable is diagnostic language. Cases with Bangla/Banglish
identifiers are separate, explicitly-tagged cases (§7), not the default.

## 5. Golden formats

### 5.1 Header

Every golden begins with a schema-version line (proposed:
`# pirbaba-diag-golden v1 case=<id> lang=<lang>`). A schema change bumps
the version and re-blesses everything in one reviewed commit; mixed
versions in tree fail the suite.

### 5.2 Structured golden (proposed fields)

```json
{
  "schema": 1,
  "case": "<case-id>",
  "lang": "bn",
  "exit_code": 1,
  "diagnostics": [
    {
      "code": "E0000",
      "severity": "error",
      "message": "<localized prose with values substituted>",
      "primary_span": {"file": "input.bn.prr", "byte_start": 0,
                       "byte_len": 0, "line": 1, "col_grapheme": 1},
      "labels": [{"span": {}, "text": "<localized>"}],
      "notes": ["<localized>"],
      "helps": ["<localized>"]
    }
  ]
}
```

Canonical JSON: sorted keys, fixed indentation, LF, UTF-8 unescaped
(Bangla must be reviewable in a diff, not `\uXXXX` soup).

### 5.3 Rendered golden

Exact stderr text under the pinned environment, after path redaction
only. No other canonicalization: if wrapping, spacing, or caret placement
changes, the golden diff shows it and a human approves it. An optional
separate ANSI/color golden may pin color codes; stripping ANSI from it
must reproduce the plain golden byte-for-byte.

### 5.4 Why both layers

Rendered-only goldens conflate wording with span correctness and make
parity checks (§3.1) textual guesswork. Structured-only goldens miss
caret misalignment — the most visible trilingual bug. Both layers, same
run, is the design.

## 6. Runner behavior

- Missing golden, orphan golden (no case), orphan case (no goldens),
  duplicate case id, or schema-version mismatch: **fail**, naming the
  path. Never auto-create.
- Compiler crash/panic/timeout on a case: fail with the captured stderr;
  a crash is never blessable into a golden.
- Per-case timeout (proposed: 5 s) and whole-suite budget (§10, Go
  criterion); a hang is a failure, not a skip.
- Diff output shows unified diff per language, plus the parity table
  (§3.1) violations separately, so "wording changed" and "span moved"
  are distinguishable at a glance.
- Exit code of the suite is non-zero on any failure; summary counts
  cases × languages, not just cases, so a missing language cannot hide
  inside a passing case count.

## 7. Coverage matrix (minimum case set)

Every registry code needs ≥1 case in all three languages (enforced, §9).
Beyond that floor, the seed corpus must include at least one case each:

- Lexer: invalid character, unterminated string/comment, invalid UTF-8,
  bad numeric literal.
- Parser: unexpected token, missing delimiter, EOF mid-construct,
  recovery producing exactly the pinned diagnostic set (no cascade).
- Name resolution: undefined name, duplicate definition, use-before-def
  (if applicable), with a "did you mean" suggestion in each language.
- Types: mismatch with expected/found placeholders, arity mismatch,
  non-exhaustive match (if applicable).
- Ownership/borrow (charter rule 3): use-after-move, conflicting borrows,
  borrow outliving owner — multi-label diagnostics with two+ spans.
- Safety: index/bounds, null-equivalent misuse (language has no null;
  pin the diagnostic for whatever replaces it), `unsafe` misuse.
- Warnings: unused variable/import, unreachable code — severity and
  exit-code behavior pinned (warning ≠ failure unless configured).
- Rendering: tab-indented source, CRLF source, very long line (elision),
  Bangla identifier under caret, combining-mark/ZWJ cluster under caret,
  span at EOF, span covering multiple lines, empty file.
- Multiplicity: diagnostic cap (§3.6) reached; ordering of diagnostics
  from different phases.
- CLI-level: unknown flag, missing input file (paths redacted in golden).

## 8. Bless workflow

- Bless is an explicit, named operation (proposed flag/env, TBD), scoped
  to named cases; a bare "bless all" requires an additional explicit
  confirmation flag. Bless refuses to run when a CI environment is
  detected.
- Bless writes all three languages of a case together. Blessing one
  language of a case while the others are stale is refused — that is
  exactly how 1:1:1 drift enters.
- Bless never overwrites a golden for a run that crashed, timed out, or
  violated parity/script checks (§3.1–3.2); those must be fixed, not
  blessed.
- After blessing, the human reviews `git diff` — all three languages —
  before commit. A commit that changes diagnostic semantics or wording
  must include the corresponding golden changes in the same commit;
  wording-only changes in one language must state why the other two did
  not change.
- Golden files are never hand-edited to make a test pass; if the golden
  is wrong, fix the compiler/catalog and re-bless.

## 9. Test plan for the harness itself

The suite is only trustworthy if it is proven to catch what it claims:

- **Mutation checks** (each must turn the suite red): change one word in
  one language's catalog; delete one translation; swap two placeholder
  values; shift a span by one byte; drop a label; reorder two
  diagnostics; bless English output into the Bangla golden (script check
  fires); introduce trailing whitespace; change exit code.
- **Completeness gate**: enumerate the registry; fail if any code lacks
  a case, any case lacks a language, any catalog key is missing/orphan,
  or placeholder parity (§3.3) is violated.
- **Determinism check**: run the full suite twice (and once with cases
  shuffled/parallel) — identical results and no golden churn.
- **Renderer unit tests**: width/grapheme cases (§3.5) as table tests,
  independent of full-compiler cases.
- **Translation quality** is *not* established by goldens: new/changed
  Bangla and Banglish strings require review by a fluent reader against
  the glossary before bless is accepted. The suite enforces presence and
  stability; humans enforce correctness.

## 10. C / Rust / Go criteria for this slice

These are acceptance criteria to measure against once implemented —
**none are met or measured today**. This slice does not by itself prove
charter rules 2–4; it must not undermine them, and it borrows each
language's diagnostic standard.

### 10.1 C (gcc/clang) — quality bar + no runtime cost

- Diagnostic quality at least at clang's level for covered classes:
  precise caret span, labeled secondary spans, note/help lines, and
  fix-it suggestions where a mechanical fix exists. Compared
  qualitatively case-by-case against clang/gcc output for equivalent
  errors; gaps recorded, not hand-waved.
- Zero runtime cost: diagnostic machinery must not slow or bloat
  successfully-compiled programs. Criterion: programs compiled with the
  diagnostic system present meet the same gcc `-O2` geomean comparison
  as the rest of the compiler (measured per charter rule 2, reported
  with numbers, on named benchmarks — TBD with the bench spec).
- Error-path compile time: compiling the diag corpus (all-error inputs)
  is measured and reported; proposed budget: no case exceeds 2× the
  wall time of gcc diagnosing an equivalent C error on the same machine
  (median of ≥5 runs). Threshold is a proposal to ratify, not a result.

### 10.2 Rust (rustc) — safety + structured diagnostics

- No panics, crashes, or memory errors on any corpus input, including
  invalid UTF-8, adversarial Unicode, and truncated files; fuzz seeds
  over the lexer/parser/renderer are part of the suite once a compiler
  exists. A panic is a suite failure even if output "looks right".
- Structured diagnostics with stable codes and an `--explain`-equivalent
  (long-form explanation per code, trilingual, itself golden-tested) —
  rustc is the model; code stability means a code's meaning never
  changes silently, only via registry change + re-bless.
- Borrow/ownership diagnostics (§7) meet rustc's multi-label standard:
  both conflicting spans labeled, in all three languages, pinned by
  goldens.
- Renderer/catalog code itself obeys charter rule 3 (ownership/borrow,
  bounds-checked, `unsafe` explicit and justified) once self-hosted;
  in the assembly bootstrap, equivalent care is shown by the fuzz/no-
  crash criterion above. No claim until code exists.

### 10.3 Go (gc) — compile speed + restraint

- Fast failure: time-to-first-diagnostic and total time on the diag
  corpus measured against `go build` on equivalent erroneous Go programs,
  same machine, median of ≥5 runs, numbers reported. Proposed budget:
  within 2× of Go on this corpus, tightening as the compiler matures —
  proposal, not result.
- Restraint: diagnostic cap and anti-cascade behavior (§3.6) pinned by
  goldens, in the spirit of gc's limited, non-repetitive errors.
- Suite speed: the full snapshot suite (all cases × 3 languages) runs
  fast enough to run on every commit locally; proposed budget ≤ 60 s on
  the reference machine for the seed corpus, reported with the machine
  named. A suite people skip protects nothing.

## 11. Open decisions (block implementation, not this spec)

1. Diagnostic code scheme and numbering ownership.
2. Language-selection mechanism (flag vs env vs source-detected) and its
   exact spelling; behavior when unspecified.
3. Runtime missing-translation behavior (§3.1) — spec recommends
   build-time completeness + explicit marker, never silent English.
4. Numeral script in prose, pluralization rules, Banglish glossary
   ownership and canonical spellings.
5. Diagnostic cap value; warning-as-error policy; color policy.
6. Golden layout (§4) and structured schema (§5.2) final forms.
7. Reference machine and benchmark set for §10 measurements.
8. Who reviews Bangla/Banglish wording (§9) — named human, not the
   suite.

## 12. Acceptance checklist

All boxes unchecked: nothing here is implemented or verified.

- [ ] Registry exists; emission only through it; codes stable.
- [ ] Three catalogs complete vs registry; placeholder parity enforced.
- [ ] Renderer passes width/grapheme/tab/elision unit tests (§3.5).
- [ ] Runner enforces determinism, parity, script checks, missing/
      orphan detection, timeouts (§3, §6).
- [ ] Seed corpus covers §7; every code has a case in all 3 languages.
- [ ] Bless workflow per §8, incl. CI refusal and all-3-languages rule.
- [ ] Harness mutation checks (§9) each demonstrably turn the suite red.
- [ ] Determinism check (§9) passes twice + shuffled/parallel.
- [ ] C criteria (§10.1) measured and reported with numbers.
- [ ] Rust criteria (§10.2) measured: zero panic/crash incl. fuzz seeds.
- [ ] Go criteria (§10.3) measured and reported with numbers.
- [ ] Bangla/Banglish wording reviewed by a fluent human (§9).
- [ ] Open decisions (§11) ratified and recorded in this document.

Until every box is checked with evidence, the honest status of
diagnostic snapshot testing in Pirbaba is: **specified, not built**.
