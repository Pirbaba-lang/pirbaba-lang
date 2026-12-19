# 89 — Safety: Trilingual Equivalence (EN / BN / Banglish) — v2

Status: **SPEC / DESIGN ONLY — UNIMPLEMENTED.**
No lexer, parser, alias table, checker, code generator, runtime, or test in
this repository implements anything in this document today. Nothing here is a
claim that Pirbaba currently accepts, rejects, or runs any program in any of
the three surface forms. Every name, syntax fragment, error code, and file
layout below is *proposed* unless explicitly marked otherwise, and every
acceptance item is an obligation for a future implementation, not a result.

Slice: trilingual equivalence as a **safety** property — the same program
written in English keywords (EN), Bengali script keywords (BN), or Roman
Bangla keywords (Banglish) must be accepted or rejected identically and, when
accepted and run, must produce identical observable output.

---

## 1. Why this is a safety property, not a localisation feature

Localisation normally means messages in another language. That is not this.

Here the *source language itself* has three surface forms. If they diverge,
the divergence is a safety hole, not a cosmetic bug:

1. **Review bypass.** A reviewer reads the EN form and approves it; the BN or
   Banglish form that actually ships does something else — or is accepted
   where the reviewed form would be rejected.
2. **Checker bypass.** A safety check (type, borrow/ownership, bounds,
   overflow, capability, `unsafe`-gate, FFI gate) fires for one spelling of a
   construct and not for its alias. The alias becomes the way to smuggle the
   forbidden construct past the checker.
3. **Diagnostic bypass.** The same defect is an error in one form and a
   warning (or silence) in another, so CI strictness depends on which
   language the author typed in.
4. **Audit non-reproducibility.** Two auditors transliterating the same file
   into their own language reach different verdicts about whether it is safe.
   The program then has no single meaning to audit.

Therefore equivalence is stated as a hard invariant over accept/reject,
semantics, and output — and any construct that cannot be made equivalent in
all three forms must not ship in any one of them (see §3.6, the parity gate).

---

## 2. Definitions

### 2.1 Surface forms

| Form | Keywords / built-in names | Script | Example keyword (proposed, illustrative) |
|---|---|---|---|
| EN | English | Latin (ASCII) | `let`, `fn`, `if`, `return` |
| BN | Bengali | Bengali block (U+0980–U+09FF) | Bengali-script spellings of the same keywords |
| Banglish | Roman Bangla | Latin (ASCII, possibly with documented digraphs) | Romanised spellings of the same keywords |

The example spellings above are placeholders for the design discussion. The
authoritative spellings do not exist yet; they must be fixed in one versioned
alias table (§5.2) before any implementation claim is made. Inventing them
ad hoc in code, docs, or tests is forbidden by this spec, because three
independently invented tables are exactly how divergence starts.

### 2.2 Transliteration

A *transliteration* `T(P, A → B)` of a program `P` from form `A` to form `B`
replaces every keyword and every built-in / standard-library name that has an
alias-table entry with its `B` spelling, and changes **nothing else**:

- user identifiers are unchanged (they are not keywords in any form);
- string, character, and byte literals are unchanged, byte for byte;
- numeric literal *values* are unchanged (digit-script rule in §4.4);
- comments are unchanged;
- operators, punctuation, and layout-significant whitespace are unchanged.

If a token has no entry in the alias table, transliteration must fail loudly
for that token, never silently copy it and hope. A silent copy is how a
keyword present in EN and missing in BN becomes "BN programs just can't say
that" — a parity break disguised as a translation gap.

### 2.3 Canonical form

Every accepted program has exactly one *canonical form*: the token stream
after each keyword/builtin token is replaced by its language-neutral token
kind, and after the normalisations of §4 (Unicode, digits, line endings).
Parsing, checking, and code generation operate **only** on the canonical
form. No later stage may know, or be able to ask, which surface form a token
came from, except the diagnostic renderer (§6.3) and the formatter (§5.5),
and neither of those may feed back into a verdict.

### 2.4 Observable output

For equivalence purposes, observable output is:

- process exit status (exact code, not just zero/non-zero);
- stdout bytes, exactly;
- stderr bytes, except for the human-language text of diagnostics, which is
  governed by §6.3 (same code, severity, and span; localised wording);
- files written, network/syscall effects, and other side effects, insofar as
  the test harness can observe them (§7.4);
- termination behaviour: normal exit vs. panic/abort vs. non-termination
  within the harness budget. A form that hangs where another exits is a
  divergence, full stop.

Timestamps, PIDs, addresses, hash-map iteration order, and other
nondeterminism must be excluded or normalised by the harness — and if a
program's output depends on them, that is a language nondeterminism bug to
fix, not an excuse to weaken this spec.

---

## 3. The equivalence invariant (normative)

For every program `P` and every pair of forms `A, B ∈ {EN, BN, Banglish}`:

### 3.1 Accept/reject equivalence

`accept(P in A) ⟺ accept(P in B)`, where accept means: lexes, parses, and
passes all static checks (name resolution, types, ownership/borrow or
equivalent, effects/capabilities, safety gates) with no error-severity
diagnostic. Warnings do not change acceptance, but see §3.3.

### 3.2 Semantic and output equivalence

If `P` is accepted in both forms, running both with the same inputs,
arguments, environment, and resource limits produces identical observable
output (§2.4). This includes identical panic/abort behaviour on the same
input: a bounds check, overflow check, division-by-zero trap, or assertion
that fires in one form must fire in all, at the equivalent point, with the
equivalent diagnostic code.

### 3.3 Diagnostic equivalence

If `P` is rejected in both forms, the *set* of diagnostics is equivalent:
same diagnostic codes, same severities, same count, same spans modulo the
column/byte-offset shift caused by different keyword spellings (§6.3), and
same ordering. A defect reported once in EN and three times (cascade) in BN,
or as an error in EN and a warning in Banglish, violates this section even
if the final accept/reject verdict happens to match.

### 3.4 Safety-gate equivalence (the point of the slice)

Every safety gate must be alias-blind. In particular, for each of the
following, all three spellings must be gated identically — same permission
required, same audit marker in the output artefact, same rejection when the
permission is absent:

- unsafe / raw-pointer / unchecked operations, however spelled;
- foreign-function declarations and calls;
- capability acquisition (file, network, process, environment, clock,
  randomness, reflection, dynamic loading);
- unchecked casts, transmutes, and layout-punning;
- inline assembly or compiler intrinsics, if they ever exist;
- any `allow` / suppression attribute that silences a safety diagnostic.

An alias that reaches a gated operation without the gate is a critical
defect (severity: release-blocking), regardless of whether any test program
currently exploits it. This is the trilingual analogue of "the checker must
not have a back door"; the alias table is part of the trusted computing base
and must be reviewed as such (§5.2).

### 3.5 No language mode

There is no `--language`, file extension, pragma, or environment variable
that changes *semantics*. A form hint may exist for diagnostics/formatting
only, and §7 tests must prove that flipping it changes no verdict and no
output byte (except diagnostic wording). Locale (`LANG`, `LC_*`), timezone,
and host OS must likewise not change acceptance or output; a program that
only compiles on a machine configured for Bengali is a divergence.

### 3.6 Parity gate for new features

No keyword, builtin, standard-library name, attribute, or diagnostic may be
added in fewer than all three forms. A feature whose BN or Banglish spelling
is not yet decided is not "EN-first, translations later"; it is **not
merged**. Rationale: "later" is where parity goes to die, and every program
written against the EN-only feature becomes a program that cannot be
transliterated — a permanent equivalence debt. The single permitted
exception is a construct that is *itself* about surface form (e.g. a
formatter directive), and it must be listed in an explicit exception register
in the alias table with a written justification, reviewed like a safety gate.

---

## 4. Lexical rules that make or break equivalence

Most realistic divergence is lexical, not semantic. The following are
normative design decisions; each exists because the alternative silently
breaks §3.

### 4.1 One token-kind space

The lexer emits language-neutral token kinds (`KwLet`, `KwFn`, …). EN, BN,
and Banglish spellings are three keys mapping to the same kind in one table.
There must not be three lexers, three keyword lists maintained by hand in
three files, or a "translate BN source to EN source, then compile" pipeline
as the production path: a text-rewriting pre-pass corrupts string literals
and comments containing keyword-shaped text, shifts spans, and makes
diagnostics point into a program the user never wrote. (A transliterator is
required as a *tool and test oracle*, §5.5/§7 — not as the compiler's front
door.)

### 4.2 Unicode normalisation

- Source is UTF-8. Invalid UTF-8 is rejected identically regardless of form
  (there is no form in which invalid bytes are "probably Bengali").
- Identifiers and keywords are compared after NFC normalisation. Bengali
  text has canonically-equivalent spellings (e.g. precomposed vs. decomposed
  vowel signs / nukta forms); two spellings of the *same* BN keyword that
  differ only in normalisation must tokenise identically, and two user
  identifiers differing only in normalisation must be the *same* identifier
  (otherwise one form can shadow or split a name the other cannot).
- Zero-width joiner (U+200D) and non-joiner (U+200C) are significant in
  Bengali orthography and must be handled by an explicit, documented rule —
  proposed: preserved inside identifiers, and keyword matching defined over
  the exact code-point sequence in the alias table, with tests for both
  presence and absence. "Whatever the regex does" is not a rule.
- Bidirectional control characters (U+202A–U+202E, U+2066–U+2069) and other
  invisible/format characters in source are rejected in all forms (Trojan
  Source class). Bengali is left-to-right; no legitimate Pirbaba program
  needs bidi overrides, and allowing them in any form lets displayed code
  differ from compiled code — the exact review-bypass of §1.
- Homoglyph/confusable identifiers across scripts (Latin vs. Bengali vs.
  other scripts that render alike) must at minimum produce the same
  diagnostic in all forms; proposed stronger rule: an identifier mixing
  scripts is rejected unless it is a pure alias-table spelling, with an
  explicit allow-list mechanism reviewed per project. Whichever rule is
  chosen, it must be form-independent: a name legal in an EN file is legal
  in a BN file.

### 4.3 Keyword / identifier boundary

- A keyword spelling in any form is reserved in **all** forms. If `X` is the
  Banglish spelling of `let`, then `X` may not be used as a user identifier
  in an EN or BN file either. Otherwise transliteration of a program using
  `X` as a variable would produce a program that no longer parses — the
  transliteration function would not be total, and §3 would be unprovable.
- The reserved set is therefore the union of all three spellings of every
  keyword and builtin. This costs some identifier names; that cost is the
  price of total transliteration and is accepted explicitly.
- Raw/escaped identifiers (if the language ever grows them, cf. Rust `r#let`)
  must work identically for all three spellings and must not become a way to
  write a keyword that bypasses a safety gate (§3.4).

### 4.4 Digits and numeric literals

Bengali digits (০–৯, U+09E6–U+09EF) vs. ASCII digits (0–9) is a decision
that must be made once, in writing, with tests:

- Proposed: both digit sets are accepted in numeric literals in all forms,
  denote the same values, may not be mixed within one literal, and are
  canonicalised before parsing. Overflow, suffix, radix-prefix, separator,
  and float-literal rules apply to the canonical value, so `১২৮` and `128`
  overflow an `i8` identically.
- The rejected alternative — Bengali digits only in BN files — makes
  acceptance depend on file form and violates §3.5. If the project instead
  chooses ASCII-only digits everywhere, that is also compliant, provided BN
  programs are not thereby second-class in documentation and error messages
  explain the rule in Bengali. What is not compliant is an undocumented
  accident of the lexer.

### 4.5 Mixing forms in one file

Proposed: mixing is **permitted lexically** (each token independently
resolves through the alias table) and has no semantic effect. A style lint
may warn on mixing, but the lint must be suppressible, must not be
error-severity by default, and must never change acceptance — otherwise the
same program is accepted unmixed and rejected mixed, and transliteration
(which produces unmixed files) stops being verdict-preserving in reverse.
The stricter alternative (one declared form per file) is rejected in this
design because it needs a declaration mechanism that itself must be spelled
three ways, invites form-dependent parsing, and punishes the realistic
beginner pattern of copying an EN example into a BN file. If a future ruling
chooses strictness, §3 must be restated for mixed files explicitly; silence
is not compliance.

### 4.6 Strings, comments, and non-code text

Keyword-shaped text inside string literals and comments is never a keyword,
in any form, and transliteration never touches it (§2.2). Escape sequences,
interpolation syntax (if any), and comment syntax are identical across
forms; there is no BN-only comment marker. String *contents* are data: a
program printing a Bengali string prints the same bytes whether its keywords
are EN, BN, or Banglish.

### 4.7 Case, whitespace, and line endings

- Keyword matching is exact-case in EN and Banglish (no `LET`/`Let` aliases
  unless added to the table for all applicable forms and tested). Bengali
  has no case; that asymmetry must not leak into identifier rules — user
  identifiers are case-sensitive identically in all forms.
- Whitespace definition (which code points separate tokens) is one list for
  all forms. A no-break space or Bengali-specific space that separates
  tokens in BN but is an error in EN is a divergence.
- CRLF, LF, and CR line endings are accepted and canonicalised identically;
  a file's verdict must not depend on the editor or OS that saved it.

---

## 5. Design

### 5.1 Pipeline

```
source bytes
  → UTF-8 validation, bidi/format-char rejection        (§4.2)
  → normalisation (NFC, line endings, digit canonicalisation)
  → lexer: spelling ──alias table──▶ language-neutral token kind
  → parser / checker / codegen: canonical form only     (§2.3)
  → diagnostics: code + span + severity (neutral)
        └─ renderer: wording in the reader's chosen language (§6.3)
```

The load-bearing property is the narrow waist: everything downstream of the
lexer is form-blind. Equivalence then reduces to a lexer + alias-table
property plus the absence of form leaks, which is testable (§7) — instead of
a whole-compiler property, which is not.

### 5.2 The alias table as trusted code

- One table, one file (proposed: a single declarative data file from which
  lexer tables, documentation, formatter mappings, and test corpora are
  *generated*). Hand-maintained copies in docs or tests will drift; generated
  copies cannot.
- Each row: neutral token/builtin identity, EN spelling, BN spelling,
  Banglish spelling, since-version, safety-gate flag (§3.4), exception-register
  entry if any (§3.6).
- Table changes are reviewed like checker changes: adding a row can reserve
  a previously legal identifier (§4.3) — a breaking change — and can open a
  safety gate (§3.4). Both must be called out in the change description.
- The table is versioned with the language. A program's meaning must not
  change because a spelling was reassigned in a later version; reassigning a
  spelling to a different token kind is forbidden outright, and retiring a
  spelling requires a deprecation cycle in all three forms simultaneously.

### 5.3 Standard library surface

Equivalence covers the standard library, not just keywords: every public
stdlib name has three spellings resolving to one definition, or is in the
exception register. A stdlib function callable only by its EN name makes BN
and Banglish programs strictly weaker and breaks transliteration totality
just as surely as a missing keyword. Generated documentation must show all
three spellings from the same table (§5.2), so docs cannot promise a BN name
the compiler rejects.

### 5.4 What must not exist

- No form-conditional compilation (`#[cfg(language = …)]` or equivalent)
  that can change semantics. If conditional compilation exists at all, its
  conditions are target/feature based only.
- No macro / metaprogramming facility that can match on the *spelling* of a
  keyword rather than its token kind. Macros receive canonical tokens.
- No reflection API that reports the surface form of a construct to running
  code in a way that can branch on it. (Reporting it for diagnostics/logging
  is fine; branching on it makes output form-dependent by construction.)
- No per-form optimisation, inlining, or codegen path. One canonical IR,
  one backend. Performance may differ by machine; it must not differ by
  keyword language, and §7 includes a coarse check that generated code for
  the three forms is identical after stripping debug-info source text.

### 5.5 Transliteration and formatting tools

A supported tool converts a file between forms (the `T` of §2.2) and a
formatter renders canonical form in a chosen surface form. These are not
conveniences; they are part of the safety story — they are how a reviewer
reads a program in the form they audit best — and they are test oracles
(§7.2). Requirements: round-trip identity `T(T(P, A→B), B→A) = P` up to
documented whitespace normalisation; refusal (not silent copy) on unknown
tokens (§2.2); preservation of comments and string bytes exactly.

### 5.6 Diagnostics wording

Diagnostic *identity* (code, severity, span, related spans, suggested-fix
applicability) is neutral; *wording* is rendered in EN, BN, or Banglish from
a message catalogue keyed by code. A missing catalogue entry must fall back
visibly (e.g. EN text plus a marker), never to silence, and catalogue
completeness is an acceptance item (§8), because an untranslated safety
error is, for a BN-only reader, a suppressed safety error.

---

## 6. Semantics of equivalence, precisely

### 6.1 The claim to be tested

For all programs `P` in the test corpora and generated-program space (§7):
verdicts equal (§3.1), diagnostic sets equivalent (§3.3), and, when accepted,
observable outputs equal (§3.2), across all three forms and across mixed-form
variants (§4.5). This is a universal claim over an infinite set; §7 is how
confidence is earned, and §8 states the bar. No finite test suite *proves*
§3 — the design (§5.1 narrow waist) is the proof sketch, and tests are the
evidence that the implementation actually has that shape.

### 6.2 Span equivalence

Keyword spellings differ in byte length and character count, so raw byte
offsets legitimately differ between forms. Spans are equivalent when they
cover the same token sequence in canonical form. Diagnostic tests compare
canonical token indices, not raw offsets — and, separately, tests verify
that rendered spans underline the right text in each form (a BN diagnostic
pointing three columns left of the defect is a real defect for the reader,
even if the code matches).

### 6.3 What may differ

Only: diagnostic wording language; formatter/transliterator output spelling;
debug-info source text; and the surface spelling inside a *quoted* source
snippet in a diagnostic. Everything else — codes, severities, exit status,
stdout, side effects, generated code modulo debug info — must not differ.
Anything else found to differ is a bug against this spec, not a judgement
call.

---

## 7. Test design

All of the following are **required future tests; none exist yet.** Naming a
test here does not create it.

### 7.1 Triplet corpus (golden)

A corpus of programs, each stored once in canonical/EN form plus its BN and
Banglish transliterations generated by the §5.5 tool and checked in. Each
triplet carries: expected verdict, expected diagnostic codes (for rejects),
stdin/argv/env fixture, expected stdout bytes, expected exit status. CI runs
all three forms and diffs verdicts, diagnostic code sets, stdout, and exit
status pairwise. The corpus must cover, at minimum:

- every keyword and every stdlib name (coverage measured against the alias
  table, §8 — a keyword with no triplet is a failing check, not a TODO);
- every safety gate of §3.4, both permitted and forbidden variants;
- every diagnostic code, triggered in all three forms;
- boundary numerics (overflow edges, division by zero, float specials) in
  both digit sets (§4.4);
- strings/comments containing keyword-shaped text in all three scripts;
- mixed-form files (§4.5) and their unmixed equivalents;
- Unicode edges: NFC/NFD variants of BN keywords and identifiers, ZWJ/ZWNJ
  presence/absence, bidi-control rejection, confusable-identifier rule,
  invalid UTF-8, CRLF/CR/LF, exotic whitespace.

### 7.2 Property and fuzz tests

- **Transliteration round-trip:** for generated and corpus programs,
  `A→B→A` is identity up to documented normalisation, for all ordered pairs.
- **Verdict invariance under transliteration:** randomly generated programs
  (valid and mutated-invalid) keep their verdict and diagnostic codes under
  every transliteration. Mutations include keyword swaps, alias substitution
  of gated operations, digit-script swaps, normalisation rewrites, and
  identifier renames to reserved spellings of another form (§4.3 — must
  reject in all forms).
- **Output invariance:** accepted generated programs run in all three forms
  under the harness; stdout/exit/side-effect traces diffed exactly.
- **Lexer fuzzing:** arbitrary byte/Unicode soup must never panic the
  compiler, never be accepted in one form and crash in another, and never
  produce a form-dependent verdict. Compiler crash = reject-with-internal-error
  is still a divergence if it happens for only one spelling.

### 7.3 Negative (reject) corpus

Rejects are half the invariant (§3.1) and the half most likely to be
under-tested. Each error class gets triplets, including: type errors,
ownership/borrow violations (or the language's equivalent), missing
capability, ungated unsafe/FFI, reserved-word-as-identifier in each form's
spelling used in the other forms' files, mixed-digit literals, bidi controls,
and each §3.4 gate attempted via each alias. A reject test passes only if
all three forms reject with equivalent diagnostics (§3.3) — "all reject
somehow" is insufficient.

### 7.4 Harness requirements

- Deterministic environment: fixed env vars, locale varied deliberately as a
  test dimension (§3.5 — verdicts must not move), seeded randomness, frozen
  clock where the language exposes one, temp-dir isolation, resource limits
  identical across forms, side-effect capture (files created/modified,
  exit status, stdout/stderr separated).
- Generated-code comparison: object/bytecode output for the three forms
  compared after stripping debug-info source text (§5.4). A diff here means
  a form leak into codegen even if today's outputs happen to match.
- Coverage gates wired into CI: alias-table row coverage, diagnostic-code
  coverage, and message-catalogue completeness (§5.6) fail the build when
  incomplete. Parity that depends on reviewer vigilance will regress;
  parity enforced by a red build might not.

### 7.5 What tests cannot do

Tests sample; they do not prove §3 for all programs. The residual risk is
carried by design (§5.1), by the parity gate (§3.6), and by treating every
found divergence as a release-blocking defect with a regression triplet
added before the fix ships. Any claim stronger than "tested to the bar in
§8" requires a mechanised argument about the lexer/table, which does not
exist and is not promised here.

---

## 8. Acceptance criteria

This slice is done — and only then may equivalence be claimed — when **all**
of the following hold, with evidence linked per item:

1. Alias table (§5.2) exists as the single generated-from source; lexer,
   docs, formatter, and corpora demonstrably derive from it; zero
   hand-maintained duplicate keyword lists found by audit.
2. 100% of alias-table rows exercised by triplet tests (§7.1); 100% of
   diagnostic codes triggered in all three forms; 100% message-catalogue
   coverage in EN, BN, and Banglish with no silent fallback in CI.
3. Triplet, property, fuzz, and negative suites (§7) green in CI on the
   exact commit claimed; fuzz run of a stated, non-trivial duration with
   zero form-dependent verdicts and zero compiler panics.
4. Every §3.4 safety gate demonstrated alias-blind by tests: each gated
   operation attempted under each spelling, permitted and forbidden.
5. Generated-code identity across forms (§7.4) verified on the corpus.
6. Locale/form-hint invariance (§3.5) verified by test, not by inspection.
7. Transliteration tool round-trip property (§5.5) green; unknown-token
   refusal demonstrated.
8. Exception register (§3.6) exists, is empty or every entry justified and
   reviewed; parity gate enforced in CI (a keyword added in one form only
   fails the build — demonstrated by a deliberately failing test commit or
   equivalent evidence).
9. Documentation for learners shows all three forms for every construct it
   teaches, generated from the table; no EN-only construct documented as
   available.
10. A written divergence-response rule is adopted: any §3 violation found
    after release is release-blocking, gets a regression triplet, and is
    disclosed in release notes in all three languages.

Until then, the honest status line for any release note, README, or pitch is:
"trilingual equivalence is specified (this document) and **not yet
implemented or verified**."

---

## 9. Comparison criteria: C, Rust, Go

Purpose: state how Pirbaba would be judged against incumbent languages on
*this slice*, and what may and may not be claimed. These are criteria, not
results; Pirbaba currently meets none of them by implementation.

### 9.1 Where the incumbents stand (design facts, not benchmarks)

- **C:** keywords are English only; identifiers are largely ASCII in
  practice (extended characters are implementation-defined territory);
  the preprocessor can macro-redefine almost anything, which makes any
  aliasing scheme unauditable — a "Bengali C" via `#define` gives three
  spellings with none of §3's guarantees, and macro expansion defeats span
  and diagnostic equivalence. C has no accept/reject safety gates of the
  §3.4 kind to keep alias-blind in the first place.
- **Rust:** keywords are English only (with raw identifiers `r#…` for
  keyword-named items); identifiers are Unicode (XID), so Bengali
  *identifiers* are legal, but control flow, types, and the `unsafe` gate
  exist only in English spelling. Rust's safety story is strong precisely
  where this slice needs it — a checker with real gates — but it is a
  single-surface language: a BN reader must audit English keywords.
- **Go:** keywords are English only; identifiers are Unicode letters, so
  Bengali identifiers are legal; the language is deliberately small and
  `gofmt`-canonical, which is the closest incumbent analogue to §5.5's
  formatter discipline — but again single-surface, and its safety gates
  (e.g. `unsafe` package) exist in one spelling only.

None of C, Rust, or Go attempts §3. That is not a criticism of them; it
means equivalence cannot be inherited, benchmarked against, or claimed by
analogy. It must be built and evidenced as in §7–§8.

### 9.2 Criteria for a fair comparison

Any future "Pirbaba vs. C/Rust/Go" claim on this slice must be scored on:

| # | Criterion | What counts as evidence |
|---|---|---|
| 1 | Surface parity | Same program expressible in EN/BN/Banglish with no construct missing in any form (alias-table coverage, §8.2). Incumbents score zero by design; Pirbaba scores only with the table + tests. |
| 2 | Verdict equivalence | Triplet/property/fuzz results (§7) with stated corpus size and fuzz duration. Anecdotes and demos score zero. |
| 3 | Safety-gate alias-blindness | §3.4 gate tests per spelling. Comparison point: Rust's single `unsafe` gate is auditable because there is one spelling; Pirbaba must show three spellings are one gate. |
| 4 | Diagnostic equivalence | Same codes/severities/spans (§3.3, §6.2) plus complete BN/Banglish message catalogue. Incumbents localise messages at best; none localises the language. |
| 5 | Auditability | A reviewer fluent in only one form can audit any program via transliteration (§5.5) with round-trip guarantees. C-macro aliasing fails this; Rust/Go require English keyword literacy. |
| 6 | No-regression cost | Reserved-union identifier cost (§4.3), table-review burden (§5.2), and corpus maintenance stated honestly, not hidden. A comparison that lists only wins is marketing. |
| 7 | Failure behaviour | What happens on divergence: release-blocking rule, regression triplet, trilingual disclosure (§8.10) vs. incumbents' n/a. |

### 9.3 Claims discipline

- Permitted now: "specified, unimplemented" (§8 status line).
- Permitted after §8: "tested to the stated bar on the stated commit",
  with corpus/fuzz numbers attached.
- Never permitted: "provably equivalent" without a mechanised proof;
  "safer than Rust" on the basis of this slice (equivalence preserves
  whatever safety the checker provides; it does not create safety — a
  weak checker equivalently weak in three languages is still weak);
  "same to same" as a slogan in place of the §8 evidence list.

---

## 10. Risks and open questions

1. **Banglish spelling standardisation.** Roman Bangla has no single
   orthography; variant spellings of the same word are common. Accepting
   variants multiplies the alias table and the reserved set; accepting one
   canonical spelling risks rejecting what beginners naturally type. This
   needs a ruling with native-speaker evidence, and whichever way it goes,
   §3 must hold for the accepted set. Open.
2. **BN keyword choice.** Bengali spellings must be real, learnable words a
   10-year-old can read, not transliterated English in Bengali script —
   but also unambiguous and short enough to type. Requires the same
   evidence-based ruling as (1); this document deliberately does not invent
   the spellings. Open.
3. **Input method reality.** Typing BN keywords depends on the user's
   keyboard/IME; equivalence of verdicts does not guarantee equivalence of
   typing effort. Editor support (completion in all three forms from the
   same table) is required for the slice to be usable, and is unimplemented.
4. **Reserved-union breakage.** Every future keyword reserves three names
   (§4.3). Long-term identifier-space cost and migration story need a
   versioning policy (§5.2) before 1.0, not after.
5. **Stdlib scale.** §5.3 triples the naming surface of the entire standard
   library. Generation from the table (§5.2) is the only sustainable path;
   hand-translated stdlib docs will drift and break §8.9.
6. **Checker strength is separate.** This slice guarantees the three forms
   share one verdict; it says nothing about whether that verdict is the
   safe one. Ownership, bounds, overflow, and capability design are other
   slices, and §3.4 only requires their gates to be alias-blind once they
   exist.

---

## 11. Summary

One canonical form, one alias table treated as trusted code, three spellings
that are keys into it and nothing more, no language mode, no feature without
all three forms, and a test programme — triplets, properties, fuzzing,
negative corpus, generated-code identity — sized to the claim. That is the
design. **None of it is implemented.** The next step is not code; it is the
two spelling rulings in §10 (BN keywords, Banglish orthography), because the
alias table cannot be written, and therefore nothing downstream can be
built or tested, until the words themselves are decided.
