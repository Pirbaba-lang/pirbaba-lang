# 63 — Diagnostics: did-you-mean, fix-it suggestions, and typos across three languages (v2)

Status: **specification/design only — unimplemented.**
No compiler, lexer, parser, name resolver, diagnostic renderer, fix-it
applier, LSP server, test, or benchmark described here exists in this
restart repository yet. Nothing in this document is evidence that any
behaviour works, is fast, or is safe. Every example spelling below is
illustrative and pending the canonical trilingual lexicon slice; it must
not be read as a frozen keyword, type, or builtin name.

Charter constraints this slice must satisfy:

1. Trilingual 1:1:1 — every keyword, type, builtin, and diagnostic exists
   in English, Bangla script, and Banglish. No subset, no English-only
   fallback silently presented as parity.
2. Fast as C — measured against `gcc -O2`, geomean reported, no claim
   without numbers.
3. Memory-safe as Rust — ownership/borrowing, no null, bounds-checked,
   `unsafe` explicit.
4. Compile-fast as Go — compile time measured at every step.
5. Assembly-written bootstrap seed; self-hosting endgame.
6. Accurate over volume.

---

## 1. Problem and scope

When a programmer mistypes a name, the compiler should (a) say what is
wrong in the language the programmer is writing, (b) name the most
likely intended thing, and (c) where it is safe, offer a mechanical
edit that fixes it — without guessing so aggressively that it teaches
the wrong program, and without slowing down successful compilation.

### 1.1 In scope

- Did-you-mean suggestions for unresolved or misspelled:
  - keywords (in statement/expression position, not only name position);
  - primitive and user-defined type names;
  - builtins and standard-library names;
  - in-scope variables, parameters, functions, and constants;
  - record/struct fields, enum variants, methods;
  - module names and imported names;
  - labels (loop/block labels), if the language has them;
  - compiler CLI flags and diagnostic codes typed by the user
    (e.g. an unknown `--flag`), reusing the same engine.
- Fix-it suggestions: structured, span-based replacement/insertion/
  deletion edits attached to a diagnostic, renderable as text, as JSON,
  and as an editor code action, and applicable by an explicit
  `--fix`-style command.
- Typo handling in all three surface languages — English, Bangla
  script, Banglish — including cross-language typos (writing a
  near-miss of the Banglish form inside an English file, and so on).
- Ranking, confidence, suppression, and determinism rules.
- Performance and safety budgets for the error path.

### 1.2 Out of scope

- Grammar recovery / error-tolerant parsing itself (a dependency; this
  slice consumes its spans and candidate tokens).
- Semantic repairs that change program meaning beyond spelling:
  inserting a missing argument, changing a type, adding a borrow,
  moving code across an `unsafe` boundary, etc. Such hints may exist
  in other slices; they are never labelled machine-applicable here.
- Autocomplete / completion ranking (related, different latency and
  recall trade-offs; may share the candidate index later).
- Spell-checking comments, strings, and documentation prose.
- Renaming refactors. A fix-it fixes one diagnostic occurrence; it is
  not a rename tool and must not rewrite other occurrences silently.

---

## 2. The trilingual model

### 2.1 One concept, three surface forms

Every suggestable entity has a language-neutral canonical identity and
exactly three surface forms:

```
ConceptId            -- e.g. KW_RETURN, TY_I64, BUILTIN_PRINT, or a
                        user declaration's unique id
forms: {
  en:       "return",        -- illustrative only
  bn:       "ফেরত",           -- illustrative only
  banglish: "ferot"          -- illustrative only
}
kind: keyword | type | builtin | variable | function | field |
      variant | module | label | flag
scope / visibility / declaration span (for user names)
```

Rules:

- **1:1:1 is structural, not translational.** A concept missing any of
  the three forms is a lexicon bug and fails the parity gate (§10);
  the suggestion engine must never paper over it by suggesting the
  English form in a Bangla file as if that were parity.
- User-declared identifiers are the exception that proves the rule:
  a user names a variable in one script. The engine suggests that
  exact declared spelling; it does not invent translations of user
  names. (Whether declarations may declare all three aliases is a
  separate language-design question; if they can, each alias is a
  form of one `ConceptId` and this spec applies unchanged.)
- The same surface string may be a form of two concepts (homograph
  across languages, or a user name shadowing a builtin). Candidates
  are concepts, not strings; rendering disambiguates by kind and,
  for user names, declaration location.

### 2.2 Which language answers?

The diagnostic language is chosen in this order:

1. Explicit user choice (CLI flag / config / editor locale), if set.
2. The language of the file, as determined by the lexer's per-file
   language detection (dominant keyword language; ties broken by the
   first keyword).
3. The language of the mistyped token itself, when the file language
   is undetermined (e.g. a file containing only the typo).

The suggestion text, explanation, and the *replacement spelling* are
all in the diagnostic language, except:

- a user-declared name is always suggested in its declared spelling;
- if the typo is clearly a near-miss of a *different* language's form
  than the file language (cross-language typo, §2.3), the primary
  suggestion is the same concept's form in the file language, and the
  note may show the form the user almost wrote, so they learn the
  mapping instead of being silently redirected.

Example shape (illustrative spellings, English file, Banglish typo):

```
error[E0101]: unknown name `ferot`
  --> main.prr:4:5
   |
 4 |     ferot x
   |     ^^^^^
   = help: `ferot` is the Banglish form of the keyword `return`;
           in this English file, did you mean `return`?
   = fix: replace `ferot` with `return`
```

The identical diagnostic in a Bangla file must exist with the same
code, same span, same candidate concept, and Bangla message text —
only the human language and surface forms change. That equivalence is
tested mechanically (§9.4), not asserted.

### 2.3 Cross-language typo classes

Candidate generation (§4) runs over all three forms of every concept,
so these are all the same mechanism, but ranking and wording differ:

| Class | Example (illustrative) | Treatment |
|---|---|---|
| Same-language typo | `retrun` → `return` | Standard suggestion. |
| Exact form, wrong language | `ferot` in English file | Suggest file-language form of same concept; explain mapping. Confidence: certain. |
| Near-miss, wrong language | `ferott` in English file | Suggest file-language form; note the near-miss form. Confidence capped below exact-form case. |
| Mixed script in one token | Latin + Bengali letters in one identifier | Lexical diagnostic; suggest the nearest single-script form; never suggest a mixed-script replacement. |
| Wrong-script digits | `x১` vs `x1`, `১২` vs `12` | If digits are allowed in identifiers/literals per lexicon rules, suggest the file-language digit form; fix-it only where meaning is unambiguous. |
| Confusable characters | visually similar letters within/across scripts | Treated as a cheap substitution in distance (§4.2); replacement uses canonical codepoints. |

### 2.4 Script-specific facts the design must respect

**Bangla script.**

- Compare and measure distance over **grapheme clusters**, not bytes
  and not raw codepoints. A conjunct (e.g. ক্ষ, স্ত্র) or a consonant
  + vowel sign (কা, কি) is one user-perceived unit; deleting a vowel
  sign (কা → ক) is one edit, not a byte-level accident.
- Dependent vowel signs (া ি ী ু ূ ৃ ে ৈ ো ৌ), the virama (্),
  nukta (ড়, ঢ়, য়), candrabindu/anusvara/visarga (ঁ ং ঃ), and
  ZWJ/ZWNJ are first-class edit units with tuned costs (§4.2):
  omitting a vowel sign or confusing ি/ী, ু/ূ, শ/ষ/স, ন/ণ, জ/য is a
  common, cheap typo; replacing a whole conjunct is expensive.
- Input is normalised (NFC) before comparison, and the replacement
  text emitted is NFC. A token that differs from a keyword only by
  normalisation form or by a stray ZWJ/ZWNJ is an exact-form match
  after normalisation, not a "typo" — suggest the canonical spelling
  with certain confidence.
- Column numbers in diagnostics count grapheme clusters (with byte
  offset also available in JSON), so the caret lands where the
  reader's eye lands. Tab width and wide-cluster handling follow the
  shared diagnostic-rendering slice; this slice must not invent its
  own column arithmetic.

**Banglish (Romanised Bangla).**

- Banglish spelling is not standardised in the wild, so the canonical
  Banglish lexicon is the authority, and the distance function must
  price common Romanisation variation cheaply rather than demanding
  one true spelling from the typist:
  - `ph`/`f`, `bh`/`v`, `j`/`z`, `sh`/`s`, `ch`/`c`, `kh`/`k`-type
    digraph variation;
  - doubled vs single letters (`chhapao`/`chapao`, `bhalo`/`valo`
    style variation, illustrative);
  - vowel length (`i`/`ee`, `u`/`oo`), `o`/`a`/`ô`-type vowel drift,
    trailing silent `h`;
  - `ng`/`ngg`, `ny`/`n` nasal variation.
  These are *equivalence classes with small non-zero cost*, not
  silent aliases: the canonical spelling is what gets suggested and
  inserted, so code converges on one spelling per concept (1:1:1
  would be meaningless if Banglish had five accepted spellings per
  keyword while English had one). Whether any variant is ever
  accepted as valid input is a lexicon decision, not this slice's;
  the default here is: variants are typos with good suggestions.
- Keyboard-adjacency costs use QWERTY geometry for Latin script.

**English.**

- Standard costs: transposition cheap, case-only difference cheapest
  (but see §5.3: case is significant; `Return` is not `return`),
  underscore/camelCase variation (`my_var`/`myVar`/`myvar`) priced
  as a small fixed cost so identifier suggestions survive style
  slips, without making distinct names collapse into each other.

**All languages.**

- Identifiers are case-sensitive in every script that has case.
- A suggestion never changes script silently: the replacement is in
  the diagnostic language or is a declared user spelling (§2.2).

---

## 3. Diagnostic and suggestion data model

Suggestions are structured data first, text second. The text renderer,
JSON output, and editor protocol are three views of one value.

```
Diagnostic {
  code:        DiagnosticCode        -- stable, language-neutral, e.g. E0101
  severity:    error | warning
  span:        Span                  -- byte range + line + grapheme column
  message_key: MessageKey            -- into the trilingual catalog
  args:        [(name, value)]       -- interpolated, themselves localised
  suggestions: [Suggestion]          -- 0..=3, ranked, best first
  notes:       [Note]                -- explanations, declaration sites
}

Suggestion {
  concept:       ConceptId | None    -- None for pure-text fixes
  kind:          did_you_mean | wrong_language_form | case_fix |
                 missing_separator | extra_separator | ...
  edits:         [TextEdit]          -- usually one; see §6
  replacement:   String              -- the headline spelling, for display
  confidence:    certain | high | medium   -- never a raw float to users
  applicability: machine_applicable | maybe_incorrect | display_only
  explanation_key: MessageKey        -- why this is suggested
}

TextEdit {
  span: Span          -- may be empty (insertion) 
  new_text: String    -- NFC, in the diagnostic language / declared form
}
```

Invariants:

- `message_key` and `explanation_key` resolve in all three languages;
  a missing translation is a build-time failure of the catalog, not a
  runtime fallback to English.
- Spans are byte ranges into the original source, always on UTF-8 and
  grapheme boundaries, always in bounds. Constructing an invalid span
  is impossible by construction in the implementation language's type
  system, or checked at construction — never trusted.
- Confidence is an internal score mapped to three buckets for display
  and for `--fix` policy (§6.3). Raw scores may appear in JSON under
  a clearly-unstable field for tooling/debugging, never in human text
  ("73% sure" is false precision and untranslatable as a promise).
- Ordering is total and deterministic: equal scores break ties by
  (scope distance, kind priority, canonical form byte order), so the
  same input yields byte-identical diagnostics on every run, machine,
  and language. Hash-map iteration order must never leak into output.

---

## 4. Candidate generation and ranking

### 4.1 Candidate set

For an unresolved/misspelled token, candidates are drawn from, in
scope-priority order:

1. Names visible at the use site (locals → parameters → module →
   imports), each with its declared spelling;
2. Fields/variants/methods of the receiver type, when the typo is in
   member position and the receiver type is known;
3. Keywords valid in the syntactic position where the token appears
   (a typo'd `retrun` at statement start suggests `return`; the same
   string in expression position must not suggest a statement
   keyword it cannot become);
4. Types and builtins (all three forms each);
5. Module names, for import-position typos.

A candidate that cannot legally appear where the typo stands is
excluded before scoring, not merely down-ranked: suggesting code that
then fails to parse teaches distrust. Where the parser cannot yet
know legality (heavy error recovery), the candidate is kept but its
applicability is capped at `maybe_incorrect`.

Type compatibility, when known, is a ranking signal, not a filter:
`coutn` where an integer is expected prefers the integer `count`
over a same-distance string variable, but the string variable is
still shown if it is the only near match.

### 4.2 Distance function

Weighted Damerau–Levenshtein over grapheme clusters, with
script-aware costs. Starting cost table (to be tuned only against the
typo corpus of §9.3, never by taste):

| Edit | Cost |
|---|---|
| Exact after NFC / ZWJ-ZWNJ removal | 0 (certain) |
| Case-only substitution (Latin) | 0.25 |
| Adjacent transposition | 0.5 |
| Bangla vowel-sign omission/substitution (ি/ী, ু/ূ, ে/ৈ…) | 0.5 |
| Bangla same-sound substitution (শ/ষ/স, ন/ণ, জ/য, ড়/র…) | 0.5 |
| Banglish equivalence-class substitution (§2.4) | 0.5 |
| QWERTY-adjacent substitution (Latin) | 0.75 |
| Underscore insertion/deletion, camelCase boundary slip | 0.5 |
| Doubled-letter insertion/deletion (Latin/Banglish) | 0.5 |
| Generic substitution / insertion / deletion | 1.0 |
| First-grapheme substitution | 1.5 (first letters are rarely wrong; penalise) |
| Script change per grapheme | 2.0 (cross-language handled by §2.3, not by brute distance) |

Plus structural bonuses (subtracted from cost, floored at 0):

- Common prefix of ≥ 3 graphemes: −0.5; candidate is a prefix/
  suffix extension of the typo by ≤ 2 graphemes: −0.5.
- Candidate declared in a nearer scope: −0.25 per scope level,
  capped at −0.75.
- Candidate already used elsewhere in the file (the programmer knows
  this name): −0.25.

### 4.3 Thresholds and suppression

A wrong suggestion is worse than none: it sends a learner — this
language explicitly targets Bangla-speaking beginners — down a false
path with the compiler's authority behind it. Therefore:

- Maximum cost to suggest at all, by typo length in graphemes:
  length 1–2: cost ≤ 0.5 and only `certain`/`high` classes (short
  names collide with everything; `x` does not "mean" `y`);
  length 3–4: cost ≤ 1.5; length 5–7: cost ≤ 2.5;
  length ≥ 8: cost ≤ 3.5. Additionally cost must be ≤ 40% of the
  longer of the two lengths, so long names cannot match distant
  long names by accumulated cheap edits.
- Show at most **3** suggestions; show a second/third only if its
  cost is within 1.0 of the best. One clear winner is shown alone.
- If the best two candidates are different concepts with costs within
  0.25 of each other, both are shown and neither is
  `machine_applicable` — ambiguity is the user's call.
- No suggestion when the token is a plausible intentional name:
  e.g. an unresolved name that is far from everything gets the plain
  "unknown name" diagnostic with a note on how to declare/import,
  not a forced guess.
- Suggestions are suppressed entirely with `--no-suggestions`
  (proposed flag name) and in machine-readable output modes that opt
  out; suppression never changes which programs are accepted.

### 4.4 Index and algorithm

- The lexicon (keywords/types/builtins × 3 forms) is small and fixed
  per compiler version; user names are per-file. Brute-force scoring
  of every candidate is acceptable at bootstrap scale and is the
  reference implementation. Any index (trie, BK-tree, deletion
  neighbourhood) is an optimisation that must return *identical*
  ranked results to brute force on the test corpus before it ships.
- Work is bounded: candidate count, token length, and diagnostics
  per file all have caps (§7.2). A pathological file (10⁵ unknown
  names, a 10⁴-grapheme identifier) degrades to fewer/no
  suggestions, never to quadratic blow-up or a hang.
- The success path pays ~nothing: no index is built, and no distance
  is computed, until the first diagnostic that needs a suggestion.

---

## 5. Fix-it rules

### 5.1 What a fix-it is

A fix-it is the `edits` list of a `Suggestion`: replacing the typo
span with the canonical spelling is the common case. Multi-edit
fix-its (e.g. replace name *and* add a missing separator) are allowed
only when every edit is part of the same spelling correction; each
edit's span is shown in the rendered diagnostic.

### 5.2 Applicability levels

| Level | Meaning | `--fix` may apply? |
|---|---|---|
| `machine_applicable` | Certain/high confidence, single concept, unambiguous, replacement parses in position, no semantic choice involved. Exact wrong-language form and case-only fixes live here. | Yes |
| `maybe_incorrect` | Plausible but a human should look: ambiguous candidates, medium confidence, legality not fully known, member-position guesses. | No — editor may offer, labelled |
| `display_only` | Explanation without an edit (e.g. "declare it first", cross-language teaching note with no single replacement). | No |

### 5.3 Hard rules

- A fix-it never introduces `unsafe`, never removes a bounds check,
  borrow, or type annotation, and never changes a literal's value
  (digit-script fixes only where the numeric value is provably
  identical).
- A fix-it never renames a declaration to match a use, or vice versa;
  it edits the diagnostic's own span only. (If the declaration is the
  typo, that is diagnosed at the declaration with its own fix-it.)
- Case fixes are real fixes: `Return` → `return` is suggested, never
  silently accepted. Accepting case variants would break 1:1:1
  (Bangla has no case to vary) and make two spellings of one keyword.
- Applying a fix-it must preserve everything outside its spans
  byte-for-byte: comments, formatting, line endings, BOM, final
  newline. The applier works on bytes with validated spans, not on a
  re-printed AST.
- Fix-its are idempotent: applying, then recompiling, must not
  produce the same diagnostic again; applying twice is a no-op or a
  clean refusal, never corruption.
- Overlapping or conflicting fix-its (two diagnostics editing the
  same span) are never both applied; the applier takes the first in
  source order, reports the skipped ones, and leaves the file
  compilable-or-unchanged, never half-merged.

### 5.4 Applying fixes (`--fix` behaviour, proposed)

- `--fix` applies only `machine_applicable` edits, then recompiles
  and reports remaining diagnostics. It prints every edit it made
  (file, line, before → after) in the diagnostic language.
- `--fix --dry-run` prints the same report and a unified diff,
  writes nothing.
- Files are written atomically (write-temp-then-rename) and only if
  their content has not changed since diagnosis; a changed file is
  skipped with a clear message, never force-overwritten.
- `--fix` exits non-zero if errors remain after fixing; it never
  claims success because it edited something.

---

## 6. Rendering

Human rendering (all three languages, same layout):

```
error[E0101]: unknown name `coutn`
  --> main.prr:7:13
   |
 7 |     total = coutn + 1
   |             ^^^^^
   = help: did you mean `count`?
   = note: `count` is declared at main.prr:3:9
```

Requirements:

- The mistyped token, the suggestion, and the declaration site are
  each shown; colour, when enabled, distinguishes typo span from
  suggestion, and `NO_COLOR`/non-TTY disables colour without changing
  text content.
- Bangla rendering uses Bangla message text with the same code
  (`E0101`), same spans, same suggestion concept. Diagnostic codes
  are never translated; they are the cross-language anchor a learner
  can search for in any language's documentation.
- Messages are written for a beginner: short sentences, no compiler
  jargon ("unresolved identifier" → "unknown name"), one idea per
  line. Each message is reviewed by a native speaker of its language
  before release; machine-translated diagnostics do not ship.
- JSON rendering carries the full §3 structure; editor rendering maps
  `machine_applicable`/`maybe_incorrect` to code actions with the
  applicability visible in the action title where the protocol
  allows.

---

## 7. Performance and safety budgets

These are **acceptance budgets to be measured**, not results. No
number below has been observed; the implementation does not exist.

### 7.1 Compile-time (Go criterion)

- Success path: suggestion machinery adds **0 measurable work** — no
  index construction, no allocation — when a file compiles clean.
  Verified by compiling the benchmark corpus with suggestions enabled
  vs disabled; geomean compile-time delta must be within noise
  (±1%) and reported either way.
- Error path: generating suggestions for one diagnostic must cost
  ≤ 1 ms at p95 on the reference machine for lexicon-sized candidate
  sets, and ≤ 10 ms p95 with 10⁴ in-scope user names; a file with
  100 suggestion-bearing diagnostics must add ≤ 100 ms total over
  the same file with `--no-suggestions`. Report p50/p95/max, machine,
  and corpus alongside any claim.
- `--fix` recompile counts as a second compile and is reported as
  such; it is never hidden inside "compile time".

### 7.2 Bounds (denial-of-service resistance)

- Token length cap for distance computation (e.g. 128 graphemes);
  longer tokens get no suggestion, not a long computation.
- Candidate scoring cap per diagnostic with early termination by
  length bucket; diagnostics-per-file cap after which suggestions
  (not errors) stop.
- Memory: candidate index, if built, is O(total candidate graphemes)
  with a stated constant; peak RSS on the pathological corpus of
  §9.5 is measured and reported.

### 7.3 Runtime (C criterion)

- Diagnostics are compile-time only. A program compiled with
  suggestions enabled must produce **byte-identical generated code**
  to the same program compiled with `--no-suggestions`. This is
  checked mechanically on the benchmark corpus, which is what makes
  "zero runtime cost" a proof rather than a slogan; runtime speed
  itself is then exactly the C-comparison result of the codegen
  slices, geomean vs `gcc -O2` reported there, not re-claimed here.

### 7.4 Memory safety (Rust criterion)

- No `unsafe` in the suggestion engine, distance function, or fix-it
  applier. Any future exception requires the charter's explicit
  `unsafe` with a written safety proof and its own review.
- All span arithmetic is bounds- and boundary-checked; invalid UTF-8
  in source, spans splitting a grapheme cluster, and stale spans
  after file modification are handled as clean diagnostics/refusals,
  never panics. A panic in the suggestion engine is a release-blocking
  bug, including on fuzz input (§9.5).
- Suggestions never weaken safety: §5.3's hard rules are tested, and
  a fix-it that would make an unsafe or ill-typed program compile by
  changing meaning (rather than spelling) is a correctness bug.

---

## 8. Dependencies and sequencing

This slice cannot be built before, and must not be faked ahead of:

1. Canonical trilingual lexicon (concept ids + three forms each) —
   without it there is nothing 1:1:1 to suggest.
2. Lexer with byte spans + grapheme columns and NFC handling.
3. Parser with position-aware keyword expectations (§4.1 rule 3).
4. Name resolution exposing in-scope candidates with declaration
   spans.
5. Diagnostic infrastructure: codes, trilingual message catalog,
   text/JSON renderers.
6. Grapheme-cluster segmentation for Bengali + Latin (shared with
   the lexer; one implementation, not two).

Bootstrap order within the slice: (a) exact wrong-language-form and
case-only suggestions (no distance function needed, highest value);
(b) same-language distance suggestions over the lexicon; (c) user
names, fields, variants; (d) fix-it application and editor actions.
Each step lands with its tests (§9) before the next begins; accurate
over volume applies inside the slice too.

---

## 9. Test plan

No test below exists yet. "Pass" claims require the test to run in
the project's agreed verification path and the output to be shown.

### 9.1 Unit tests

- Distance function: every row of the §4.2 cost table, both
  directions (symmetry), identity = 0, triangle-inequality spot
  checks, grapheme-cluster cases (conjuncts, vowel signs, ZWJ/ZWNJ,
  nukta forms), Banglish equivalence classes, case/underscore rules.
- Thresholds: boundary lengths 1/2/3/5/8 graphemes at, just under,
  and just over each cost cap; 40%-of-length rule; ambiguity rule
  (two candidates within 0.25 → neither machine-applicable).
- Ranking determinism: shuffled candidate insertion order yields
  identical output; tie-breaking order as specified in §3.
- Span safety: edits at file start/end, empty insertion spans,
  multi-byte and multi-cluster replacements, overlapping edits,
  stale-file refusal, BOM/CRLF/no-final-newline preservation.

### 9.2 Golden diagnostic tests

For each typo class in §2.3 and each candidate kind in §4.1, a
minimal `.prr` file plus expected rendered diagnostic — in **all
three languages**, generated from the same source concept so parity
is visible in review. Golden files are reviewed by a native speaker
for the Bangla and Banglish text, not merely diffed.

### 9.3 Typo corpus (precision/recall)

- Build a corpus by mutation: take correct programs (lexicon
  examples, stdlib, test suite), inject one typo per run from a
  realistic mutation model (deletion, insertion, transposition,
  substitution, vowel-sign drop, Banglish equivalence swap,
  wrong-language form), and record whether the intended concept is
  suggested, and at what rank.
- Targets (acceptance thresholds, §10): top-1 accuracy ≥ 90% and
  top-3 ≥ 97% on same-language single-edit typos; wrong-language
  exact forms identified as such 100%; false-suggestion rate on
  deliberately-unrelated unknown names ≤ 2% (suppression works).
- The corpus and mutation model are checked in; cost-table tuning
  (§4.2) is justified by corpus deltas, reported with the change.

### 9.4 Trilingual parity tests

- Mechanical: every `ConceptId` has three non-empty forms; every
  message/explanation key resolves in three languages; every
  diagnostic code in the catalog has three renderings.
- Behavioural: the §9.2 golden set proves same code/span/concept
  across languages; a scripted sweep mutates each keyword's each
  form and asserts the suggestion names the same concept in the
  file's language.
- No-English-leak test: rendering the full diagnostic catalog in
  Bangla and Banglish and failing on untranslated fragments
  (allow-listing only code, identifiers, and file paths).

### 9.5 Fuzz and pathological tests

- Fuzz the lexer→diagnostic path with random bytes, random Bengali/
  Latin mixes, lone combining marks, unpaired ZWJ/ZWNJ, huge tokens,
  and 10⁵-unknown-name files: no panic, no hang (per-case time cap),
  no out-of-bounds span, output still deterministic.
- Fix-it fuzz: apply all machine-applicable fix-its to mutated
  programs; result must reparse, must not re-trigger the same
  diagnostic, and bytes outside edit spans must be unchanged.

### 9.6 Performance tests

- §7.1 budgets measured on a named reference machine with the
  benchmark corpus, suggestions on vs off, success and error paths,
  p50/p95/max reported.
- §7.3 byte-identical-codegen check on the same corpus.
- Pathological-corpus peak memory and wall time (§7.2).

---

## 10. Acceptance criteria

This slice is done only when **all** of the following are evidenced
by running code and shown output — not by this document:

**Trilingual 1:1:1**

- [ ] Every suggestable concept and every diagnostic message in this
      slice exists in English, Bangla script, and Banglish; parity
      tests (§9.4) pass; native-speaker review recorded for Bangla
      and Banglish texts.
- [ ] Cross-language typos (exact and near-miss, all six direction
      pairs) suggest the file-language form and explain the mapping.

**Correctness**

- [ ] §9.1–9.3, 9.5 tests pass; typo-corpus targets met
      (top-1 ≥ 90%, top-3 ≥ 97%, wrong-language exact = 100%,
      false suggestions ≤ 2%) with corpus and numbers published.
- [ ] Fix-it hard rules (§5.3) each have a failing-then-passing test;
      `--fix`/`--dry-run` behave as §5.4 including atomic write,
      stale-file refusal, overlap handling, and honest exit codes.
- [ ] Determinism: repeated runs and shuffled candidate order give
      byte-identical diagnostics in all three languages.

**Fast as C**

- [ ] Generated code byte-identical with suggestions on/off (§7.3),
      so runtime performance is exactly the codegen slices'
      measured geomean vs `gcc -O2` — reported there, not assumed
      here. Any deviation is a bug in this slice.

**Memory-safe as Rust**

- [ ] Zero `unsafe` in this slice (or each instance explicitly
      justified per charter); fuzz suite (§9.5) shows no panic, no
      invalid span, no hang; no fix-it can introduce `unsafe` or
      remove a safety check.

**Compile-fast as Go**

- [ ] Success-path compile-time delta within ±1% geomean (on vs
      off); error-path p95 budgets of §7.1 met; all numbers
      published with machine, corpus, and method. If a budget is
      missed, the miss is reported with the numbers, not waived
      silently.

**Honesty**

- [ ] Until every box above is checked with evidence, this slice is
      reported as **unimplemented/partial**, naming exactly which
      stage (§8) exists. Suggestion counts, line counts, or document
      counts are never reported as progress toward these criteria.

---

## 11. Open questions for the user

1. Canonical spellings: the lexicon slice must fix the three forms of
   every keyword/type/builtin before examples here can become real;
   in particular, which Banglish Romanisation conventions are
   canonical (e.g. `ph` vs `f`, doubled letters)?
2. May a user declaration provide all three alias forms of one name,
   or is a user name single-script forever (§2.1)?
3. Should `--fix` be part of the bootstrap, or editor-only until the
   language stabilises (§8 stage d)?
4. Diagnostic language default when a file mixes languages heavily:
   dominant-language rule (§2.2), or always ask/configure?
