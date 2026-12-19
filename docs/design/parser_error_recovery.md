# 17 — Parser Error Recovery, Synchronization, and Multiple Diagnostics (v2)

> **Status: SPECIFICATION ONLY — UNIMPLEMENTED.**
> Nothing in this document is implemented, wired into a compiler, or verified
> in this repository at the time of writing. The repository contains no parser
> to recover with. Every behaviour, code, message, limit, and benchmark below
> is a requirement for a future implementation, not a claim about existing
> code. Do not cite this file as evidence that Pirbaba recovers from parse
> errors, reports multiple diagnostics, or is fast/safe in any measured sense.
>
> **Scope of this slice:** parser-level error recovery only — how parsing
> continues after a syntax error, where it resynchronizes, how several
> independent errors are reported in one run, how cascading (secondary,
> spurious) diagnostics are suppressed, and how all of it stays trilingual
> 1:1:1 (English = Bangla script = Banglish). Lexer diagnostics, name
> resolution, type checking, and code generation are out of scope except
> where they must consume the parser's recovered output without amplifying
> errors (§9).

---

## 1. Goals and non-goals

### 1.1 Goals

1. **One run, many real errors.** A file with several independent syntax
   errors reports each of them in a single compilation, so the user fixes
   them in one edit round instead of playing whack-a-mole.
2. **No cascade.** One mistake produces one primary diagnostic (plus, at
   most, clearly-labelled notes attached to it) — never a waterfall of
   follow-on errors caused by the parser's own confusion.
3. **Recovery is local.** After an error, parsing resynchronizes at a
   predictable boundary (next statement, next declaration, closing
   delimiter) and the rest of the file parses normally. A missing `}` in
   function A must not corrupt function B.
4. **Guaranteed progress and termination.** Recovery can never loop forever,
   consume unbounded memory, or crash, on any input — including adversarial
   or fuzzed input.
5. **Trilingual parity.** Every diagnostic exists in English, Bangla script,
   and Banglish with identical code, span, severity, and placeholders.
   Recovery behaviour is byte-for-byte identical regardless of which
   language the source or the messages are in.
6. **Useful spans and suggestions.** Each diagnostic points at the smallest
   honest span, names what was expected and what was found, and — only when
   confidence is high — suggests a concrete fix.

### 1.2 Non-goals

- Recovering a *semantically* meaningful program from broken syntax. The
  recovered tree exists to keep parsing and to suppress cascades; it is
  never compiled to an executable (§9.3).
- Guessing user intent beyond the narrow, high-confidence repairs in §6.4.
  A wrong guess that hides a real error is worse than a plain diagnostic.
- Error recovery inside string/character literals and comments (lexer
  slice), and recovery from semantic errors (later slices).
- IDE/live-editing incremental reparse. The design must not preclude it
  (error nodes are explicit, §5), but it is not required here.

---

## 2. Definitions

| Term | Meaning |
|---|---|
| **Primary diagnostic** | The diagnostic caused directly by a user mistake. |
| **Cascade / secondary diagnostic** | A diagnostic that exists only because an earlier error desynchronized the parser or poisoned a tree node. These must be suppressed (§8). |
| **Synchronization point** | A token position where the parser state is known-good again (e.g. start of a statement/declaration, a matched closing delimiter). |
| **Sync set** | The set of token kinds that can end a recovery skip for a given parse context (§7). |
| **Panic mode** | Discarding tokens until a sync-set token is found. |
| **Phrase-level repair** | A local fix — insert a missing token, delete a stray token, substitute a wrong token — after which parsing continues in place (§6.4). |
| **Error node** | An explicit AST node marking a region that failed to parse; carries the diagnostic id and span, and a *poisoned* type/value for later phases. |
| **Poisoned** | Marked "already diagnosed"; later phases must not emit further diagnostics about poisoned nodes (§9). |
| **Independent error** | An error whose cause is not an earlier error; it would still occur if all earlier errors were fixed. |
| **Recovery budget** | Bounded counters (diagnostics emitted, tokens skipped, repairs attempted) that guarantee termination and output sanity (§10). |

---

## 3. Principles

1. **The parser never stops at the first syntax error** unless a hard limit
   in §10 is reached. Stopping early is a bug, not a mode.
2. **Every token is consumed at most once as "skipped"**, and every recovery
   step either consumes ≥1 token or returns to a caller that will. This is
   the progress invariant (§6.6).
3. **One mistake, one primary diagnostic.** If two candidate diagnostics
   describe the same mistake, emit the more specific one and attach the
   other as a note, or drop it.
4. **Prefer the smallest repair that resynchronizes.** Phrase-level repair
   before panic mode; panic mode to the *nearest* enclosing sync point,
   not to end-of-file.
5. **Delimiters are sacred.** A closing delimiter that matches an enclosing
   construct is never consumed by an inner recovery skip (§7.3).
6. **Recovery decisions depend only on token kinds and parser context** —
   never on source language, message language, file name, or environment.
7. **Diagnostics are data, not strings.** The parser emits structured
   diagnostics (code + span + arguments); rendering in a language happens
   later (§11). This is what makes 1:1:1 parity enforceable.
8. **Honest uncertainty.** When the parser cannot tell what was meant, it
   says what it expected and what it found; it does not invent a fix.

---

## 4. Diagnostic model

### 4.1 Structure

Each diagnostic is a record with at least:

```text
Diagnostic {
    code:        stable id, e.g. P0103          // never reused, never renumbered
    severity:    error | warning | note         // parser recovery emits error/note
    primary_span: Span                          // smallest honest span (§4.2)
    labels:      [(Span, message_key, args)]    // secondary spans, e.g. opening brace
    message_key: catalog key                    // resolved per-language (§11)
    args:        typed arguments                 // token text, expected set, names…
    suggestion:  optional { span, replacement, confidence }
    caused_by:   optional diagnostic id         // set for notes, never for primaries
    recovery:    inserted | deleted | substituted | skipped_to_sync | none
}
```

- `code` is language-independent and is what tests, docs, and `--explain`
  style help key on. Codes are grouped: `P0xxx` parser structure,
  `P1xxx` delimiters, `P2xxx` expressions, `P3xxx` declarations,
  `P9xxx` limits/internal. (Exact allocation is fixed when the catalog is
  created; this document uses illustrative numbers.)
- The parser must not format human-language text. It supplies `message_key`
  plus arguments; the catalog supplies the three renderings.

### 4.2 Spans

- A span is `(file_id, byte_start, byte_end)` over the original source
  bytes, plus derived line/column for display.
- Columns are counted in **Unicode scalar values**, and the renderer must
  align carets correctly under Bangla combining marks and conjuncts
  (display width ≠ byte length ≠ scalar count). A caret under the wrong
  character in Bangla source is a defect of the same severity as a wrong
  span in English source. Tab width for caret alignment is fixed (4) and
  documented in the renderer, not guessed per file.
- "Expected X, found Y": the primary span is Y (the offending token). For
  a missing token at end of input, the span is the zero-width span at EOF,
  rendered after the last character — never a span past the buffer.
- For an unclosed delimiter, the primary span is the *opening* delimiter
  (where the fix belongs), with a label at the point where the parser gave
  up (usually EOF or the enclosing construct's end).
- Spans never point into a different file, never have `end < start`, and
  never exceed the file length. These are checked invariants (§12), not
  hopes.

### 4.3 Expected-set rendering

"Expected one of: …" lists are capped (≤ 6 entries, then "…"), sorted in a
stable, language-independent order (by token kind id), deduplicated, and
rendered with the keyword spelling of the *message* language (§11.4).
Listing 40 expected tokens is a cascade of noise and is forbidden.

---

## 5. Recovered tree (error nodes)

1. Every failed construct yields an explicit **error node** in the AST in
   place of the construct that failed, carrying: span of the consumed
   region, the primary diagnostic id, and whatever successfully-parsed
   children exist (e.g. a function whose body failed still has its name
   and parameters if they parsed).
2. Error nodes are **poisoned**: their type is the error type, their value
   is unknown, and later phases treat operations on them as already
   diagnosed (§9).
3. Error nodes are distinguishable in debug/tree dumps (e.g. `ErrorExpr`,
   `ErrorStmt`, `ErrorDecl`) so tests can assert recovery shape.
4. The recovered tree is **well-formed by construction**: every node has a
   valid span, children are never null, and tree walks terminate. Later
   phases must be able to walk a maximally-broken tree without defensive
   null checks — this is the Rust-like safety requirement applied to the
   compiler's own data structures (§14.2).
5. If any error-severity diagnostic was emitted, compilation stops before
   code generation (§9.3). The recovered tree is for further *diagnosis*,
   never for execution.

---

## 6. Recovery strategies

Strategies are tried in this order at each error site. The first that
applies wins; exactly one primary diagnostic is emitted per error site.

### 6.1 Missing-token insertion

If the next token can legally follow the missing token, pretend the missing
token was present and continue without consuming input.
*Example:* `f(a b)` — expected `,` or `)` after `a`, found `b`; since `b`
can start the next parameter/argument, report "expected `,`" and continue
as if the comma existed. Both `a` and `b` survive in the tree.

### 6.2 Stray-token deletion

If deleting the offending token makes the following token legal here,
delete it (consume and discard) and continue.
*Example:* a duplicated operator `a + + b` where unary `+` is not in the
language: report the second `+`, delete it, parse `a + b`. (If unary `+`
*is* legal, this is not an error at all — recovery must never "fix" legal
code.)

### 6.3 Token substitution

If the offending token is a plausible mistyping of exactly one expected
token, substitute and continue. Plausible means: same category (e.g. `;`
for `,`, `=` for `==` in a condition context, a keyword misspelling within
edit distance 1–2 of exactly one keyword — §11.5 for trilingual spelling).
Substitution always carries a suggestion; it never silently rewrites.

### 6.4 Confidence gate for repairs

Insertion/deletion/substitution (§6.1–6.3) are allowed only when the repair
is *locally unambiguous*: after the repair, the next ≤2 tokens must parse
cleanly in this context. If the lookahead does not confirm the repair,
fall back to panic mode (§6.5). This prevents a confident-looking repair
from desynchronizing everything after it. Repairs are capped per construct
(§10) so a pathological region cannot be "repaired" token by token forever.

### 6.5 Panic mode (skip to synchronization)

Discard tokens until a token in the current context's sync set (§7) is
found, then resume parsing at that boundary. Skipped tokens form the span
of the resulting error node. Panic mode is the fallback, not the default:
it loses the most user code, so §6.1–6.3 get first chance.

### 6.6 Progress invariant

Every recovery action must guarantee forward progress:

- Insertion: allowed only if the following token will be consumed by the
  resumed parse (checked via the §6.4 lookahead), and insertions are
  capped consecutively (no inserting the same token twice in a row at the
  same position).
- Deletion/substitution/panic skip: consume ≥1 token.
- If a construct's parse returns without consuming input *and* without
  reaching a sync point, the caller must force-consume one token (and the
  event is counted; in debug builds it is an assertion failure, because it
  means a sync set is wrong).

Termination follows: input is finite, each step consumes input or is a
capped insertion, so parsing always ends. This must be *tested*, not just
argued (§12.4).

---

## 7. Synchronization sets

### 7.1 Per-context sync sets

Each parse context defines the token kinds that end a panic skip. The sets
below are the design; exact membership follows the final grammar and must
be updated in the same change that changes the grammar.

| Context | Resume at (sync set) | Rationale |
|---|---|---|
| Top level / declaration | start of any declaration keyword (fn/type/const/import/… in any of the three spellings), EOF | A broken declaration never eats the next one. |
| Block / statement list | statement-start keywords, `}`, `;`, EOF | Next statement parses cleanly. |
| Statement (inside) | `;`, `}`, statement-start keywords | `;` ends the broken statement; `}` ends the block. |
| Parameter / argument list | `,`, `)`, `]`, `}` (matching closer), EOF | One bad parameter doesn't lose the rest. |
| Expression | `,`, `;`, `)`, `]`, `}`, binary-operator boundary at the enclosing precedence, EOF | Expression errors stay inside the expression. |
| Match/switch arms | arm-start pattern boundary, `}`, EOF | One bad arm doesn't lose the others. |
| Type annotation | `,`, `)`, `=`, `{`, `;`, EOF | A bad type doesn't eat the value/body. |
| Generic/parameter brackets | `,`, matching `>`, EOF | As parameter lists. |

### 7.2 Rules for sync sets

1. A sync set always includes EOF. Recovery at EOF ends parsing cleanly
   with whatever diagnostics were collected.
2. A sync set always includes the closing delimiter of every *enclosing*
   construct (see §7.3), not just the current one.
3. Sync sets are defined by token *kind*, so all three spellings of a
   keyword synchronize identically (§11.2).
4. When a new construct is added to the grammar, its sync sets and its
   error-node shape are added in the same change, with tests (§12). A
   construct without a recovery story does not merge.

### 7.3 Delimiter discipline

- The parser tracks a delimiter stack (`()`, `[]`, `{}` and any others the
  grammar defines). A panic skip stops *before* a closer that matches any
  enclosing opener; that closer is left for its owner to consume.
- A closer that matches nothing (stray `}` at top level) is diagnosed once
  ("unmatched `}`"), deleted, and parsing continues — it does not trigger
  a skip.
- A mismatched closer (`(a]`) is diagnosed once at the closer, with a label
  on the opener; the parser treats it as closing the opener (substitution,
  §6.3) if the following tokens confirm, else panic-skips to the enclosing
  sync set.
- Unclosed delimiters at EOF: **one** diagnostic per unclosed construct,
  reported at the opener, innermost first, capped (§10) — not one per
  token and not one per nesting level beyond the cap. If 50 braces are
  unclosed, the user gets the innermost few plus a summary note, because
  the fix (usually one missing `}` early, or a truncated file) is the same.

### 7.4 Nested errors

An error inside a nested construct recovers at the *innermost* applicable
sync point first. Only if that fails to make progress does recovery
escalate to the enclosing context. Escalation must not re-diagnose the
same region: the inner primary diagnostic stands, and the outer construct
gets an error node without a second primary diagnostic for the same cause.

---

## 8. Cascade suppression

Cascade suppression is a headline feature, tested as strictly as recovery
itself (§12.3). Mechanisms, all mandatory:

1. **Poisoned nodes (§5):** no later diagnostic may be caused by an error
   node or a value/type derived from one.
2. **One primary per error site:** while recovering from an error, further
   errors *within the skipped/repaired region* are suppressed. The parser
   re-arms error reporting only after it has consumed at least one token
   cleanly past a sync point (the "recovered" flag per context).
3. **Deduplication:** identical `(code, span)` pairs are emitted once.
   Near-duplicates (same code, overlapping spans, same construct) collapse
   to the first, with later ones dropped, not merged into a confusing
   multi-span message.
4. **No expected-set spam:** after a panic skip, the "expected X" that
   triggered the skip is not re-reported at the sync point.
5. **Delimiter cap (§7.3):** unclosed-delimiter diagnostics are capped
   with a summary note instead of one per level.
6. **Suppressed-count honesty:** if suppression or a §10 cap drops
   diagnostics, a final note says how many were suppressed and why
   ("…and 12 more errors suppressed; fix the first ones and recompile").
   Silently dropping errors is forbidden; flooding is also forbidden.
7. **Warnings don't cascade either:** a warning whose cause is a poisoned
   node is suppressed by the same rules.

**Cascade metric (acceptance, §13):** on the cascade test corpus, each
single-mistake file produces exactly 1 primary diagnostic (notes attached
to it don't count), and each *n*-independent-mistake file produces between
*n* and *n* + 1 primaries. Anything above that is a failing test, not a
judgement call.

---

## 9. Interaction with later phases

1. Name resolution and type checking **may** run on the recovered tree to
   find further *independent* errors (this is how a file can report a
   syntax error in function A and a type error in function B in one run),
   but they must skip poisoned nodes silently.
2. A name that failed to parse (error node where a declaration should be)
   is entered into scope as poisoned, so uses of it don't each produce
   "unknown name" cascades. One "unknown name" per *distinct* genuinely
   unknown name is still correct and required.
3. If any error-severity diagnostic exists after all phases, **no code is
   generated and no executable is produced**, and the exit status is
   non-zero. Partial output files from a failed compile must not be left
   looking successful (write-then-rename or delete-on-failure; exact
   mechanism belongs to the driver slice, the requirement is recorded
   here because recovery makes "it produced a binary anyway" a real risk).
4. Diagnostic ordering across phases: sorted by span position (file, then
   byte offset), stable for equal spans by emission order, regardless of
   which phase emitted them. Users read top-to-bottom.

---

## 10. Limits and budgets

All limits are defaults, overridable by a documented flag (name TBD by the
driver slice), and hitting one produces exactly one explanatory note:

| Limit | Default | On hitting it |
|---|---|---|
| Primary diagnostics per file | 100 | Stop emitting new primaries; finish parsing for span sanity or stop at next sync point; summary note with suppressed count. |
| Diagnostics per construct | 10 | Recover by skipping to the construct's end sync point. |
| Consecutive insertions at one position | 2 | Fall back to panic mode. |
| Repairs (insert/delete/substitute) per construct | 8 | Fall back to panic mode for the rest of the construct. |
| Unclosed-delimiter diagnostics | 5 + summary | Summary note counts the rest. |
| Tokens skipped in one panic skip | unbounded, but counted | No cap needed for termination (input is finite); counted for the §12 metrics. |
| Nesting depth (delimiters/expressions) | explicit cap, value TBD with grammar | One diagnostic ("nesting too deep"), skip to sync; never stack-overflow. The cap exists so adversarial input (`((((((…` × 1,000,000) is a diagnostic, not a crash. |
| Total diagnostics across files | 500 | Summary note; remaining files still parsed for counts if cheap, else skipped with a note. |

Limits are about output sanity and termination, never about hiding errors
to look better: the suppressed count is always reported (§8.6).

---

## 11. Trilingual requirements (1:1:1)

### 11.1 Catalog parity

- Every diagnostic code has exactly three message templates: English,
  Bangla script, Banglish. A code missing any template **fails the build/
  test suite** (§12.5); there is no fallback-to-English path, because a
  silent fallback is exactly how 1:1:1 rots into a subset.
- Templates for one code take identical placeholders (same names, same
  types). A template that drops `{expected}` in one language is a parity
  failure, caught mechanically by comparing placeholder sets.
- Notes, suggestions, summary/suppression messages, and limit messages are
  catalog entries too — parity applies to *all* user-facing diagnostic
  text, not just primaries.

### 11.2 Source language independence

- Keywords in all three spellings lex to the same token kind; sync sets,
  repairs, and error nodes therefore behave identically in English, Bangla,
  and Banglish source, and in mixed-language files. A test that passes in
  English source must pass, token-for-token, in its Bangla and Banglish
  translations (§12.2).
- The message language is chosen by user setting/flag, independent of
  source language. Bangla source with English messages and vice versa are
  both supported and tested.

### 11.3 Rendering in each language

- Expected/found token names render in the message language's spelling:
  e.g. an English message says `expected 'if'`, a Bangla message uses the
  Bangla spelling of that keyword, a Banglish message the Banglish
  spelling. (Concrete spellings come from the keyword table slice; this
  document deliberately does not freeze them.)
- Identifiers, literals, and user text inside messages are reproduced
  verbatim, never transliterated.
- Numbers (counts in summary notes, line/column) use ASCII digits in all
  three renderings unless a future i18n decision says otherwise; whichever
  is chosen, it is identical across languages and covered by golden tests.
- Caret/underline alignment under Bangla text follows §4.2 in all message
  languages (the *source* line is what's underlined).

### 11.4 Illustrative example (not frozen wording)

One mistake — missing comma — three renderings of the same diagnostic
record. Wording is illustrative; the requirement is structural parity
(same code, span, placeholders), not these exact sentences:

```text
error[P0301]: expected ',' between parameters
  --> example.prr:3:14
   |
 3 | fn add(a i32, b i32) -> i32 { … }
   |              ^ expected ',' here
```

The Bangla-script and Banglish renderings of `P0301` must carry the same
code, span, caret position, and `{expected}` argument, with the message
text in Bangla script and Banglish respectively. Golden files (§12.2)
pin all three.

### 11.5 Keyword-misspelling suggestions across scripts

- "Did you mean …?" for a misspelled keyword (§6.3) considers spellings in
  all three languages, but suggests in the language of the misspelling
  where determinable (script detection: Bangla block vs Latin; Banglish vs
  English by nearest match). A Bangla-script typo must not be "corrected"
  to an English keyword.
- Edit distance is computed over Unicode scalar values, not bytes, so a
  one-character Bangla typo is distance 1, not 3.
- Suggestion threshold is conservative (distance ≤ 2 and unique nearest);
  ambiguous near-misses get no suggestion, only the expected/found message.

---

## 12. Test specification

All tests below are **to be written with the implementation**; none exist
yet. Golden files pin exact output (code, span, order, all three
renderings) so recovery changes are reviewed as diffs, not discovered by
users.

### 12.1 Recovery unit tests (per construct)

For every grammar construct: at least one test each for missing token,
stray token, wrong token, unclosed delimiter, and error at EOF, asserting
(a) the primary diagnostic code/span, (b) the recovered tree shape
(error-node placement), and (c) that the following construct parses
cleanly (a sentinel valid declaration after the broken one, asserted
present and error-free in the tree).

### 12.2 Trilingual parity tests

- Every recovery test case exists in English, Bangla, and Banglish source
  variants producing identical diagnostic codes/spans (modulo byte offsets)
  and identical recovered trees.
- Every diagnostic code renders in all three message languages; golden
  files for all three; placeholder-set parity checked mechanically.
- Mixed-language file test (declarations in different languages, errors in
  each) and cross tests (Bangla source + English messages, etc.).

### 12.3 Cascade tests

- Single-mistake corpus: exactly 1 primary each (§8 metric). Corpus must
  include the classic cascade traps: missing `}` early in a file, missing
  `;`/` ,`, unclosed `(` in a call, stray `}`, keyword typo, truncated
  file mid-expression, error inside nested delimiters.
- Independent-mistake corpus: files with 2, 5, and 20 planted independent
  errors; assert all are reported (count within the §8 bound) and each
  span points at its planted site.
- Poison tests: type/name errors that would be caused by error nodes are
  absent; independent semantic errors elsewhere are present.

### 12.4 Robustness / fuzz tests

- Random byte soup, random token soup, and mutated valid files (delete/
  duplicate/swap random tokens) fed to the parser: must always terminate
  within a bounded time, never crash, never emit a diagnostic with an
  invalid span, never exceed §10 limits. Run as a fuzz target with a
  corpus seeded from the §12.1–12.3 cases.
- Pathological cases pinned as tests: 1,000,000 open parens; 1,000,000
  stray closers; alternating errors every other token; EOF inside every
  construct; empty file; file of only whitespace/comments; NUL bytes and
  invalid UTF-8 (lexer hands the parser a defined token stream or a
  defined failure — never undefined behaviour).
- Progress-invariant test: instrumented build counts forced-consumptions
  (§6.6); the count must be 0 across the whole corpus. A non-zero count
  means a sync set is wrong and blocks release until fixed.

### 12.5 Catalog completeness tests

- Mechanical check: every code in the catalog has 3 templates with equal
  placeholder sets; every code the parser can emit exists in the catalog;
  every catalog code is either emitted by some test or explicitly marked
  reserved. Dead codes and missing templates both fail.

### 12.6 Diagnostic quality tests

- Span accuracy: for each golden case, the caret span covers exactly the
  offending token (asserted in the golden file, reviewed by a human).
- Suggestion accuracy: repairs/suggestions in the corpus are correct
  fixes (applying the suggestion makes that site parse); a suggestion
  that doesn't fix the site is a bug.
- Ordering: multi-error output is span-sorted (§9.4) in all languages.

---

## 13. Acceptance criteria

This slice is done when **all** of the following are demonstrably true
(each with a test or measurement artifact, not an assertion):

1. **Multiple diagnostics:** a file with 20 planted independent syntax
   errors reports all 20 (within §8 bound) in one run, correctly spanned,
   span-sorted.
2. **No cascade:** every single-mistake corpus file yields exactly 1
   primary diagnostic; the §8 metric holds across the corpus.
3. **Local recovery:** an error in one declaration never prevents the
   next declaration from parsing and being checked; sentinel tests pass
   for every construct.
4. **Termination & safety:** fuzz corpus (§12.4) runs clean — no crash,
   no hang, no invalid span, limits respected — for a documented fuzz
   duration (≥ 1 CPU-hour per release candidate, corpus committed).
5. **Trilingual parity:** catalog completeness (§12.5) and parity tests
   (§12.2) pass; zero fallback-to-English paths exist.
6. **Honest limits:** hitting any §10 limit produces its summary note
   with the suppressed count, in all three languages.
7. **No output on error:** a compile with any error diagnostic produces
   no executable and a non-zero exit status.
8. **Performance criteria (§14) measured and reported** — pass or fail
   stated with numbers, per charter. Unmeasured = not done.

---

## 14. C / Rust / Go comparison criteria

Per the charter, every step is measured against all three. For *this*
slice the comparisons are about the cost and safety of recovery, since
recovery itself is a diagnostics feature (C compilers are the historical
counter-example: early C compilers' cascades are what §8 exists to avoid;
Rust's compiler is the quality bar for suggestions and spans; Go is the
bar for compile speed and for reporting many errors in one pass).

### 14.1 Fast as C (runtime cost: zero; parser throughput: measured)

- Recovery code is cold-path: it must not slow down parsing of *valid*
  files. Criterion: parse throughput (MB/s) on a valid-file corpus within
  5% of the same parser with recovery compiled out / disabled, and the
  absolute number reported next to a reference point (e.g. `gcc -fsyntax-only`
  / `clang -fsyntax-only` on equivalent C, and `rustc`/`go build` parse
  phase where measurable) on the same machine, same corpus size.
  Geomean reported; no claim without the numbers and machine spec.
- Error-path cost is bounded: a file that is 100% errors parses in time
  linear in input size (demonstrated by timing 1×/10×/100× error-dense
  inputs; superlinear blow-up fails acceptance). Diagnostic rendering is
  O(diagnostics × line length), capped by §10.

### 14.2 Memory-safe as Rust (the compiler must not crash on hostile input)

- The parser, including all recovery paths, is memory-safe on arbitrary
  input: no out-of-bounds reads/writes, no use-after-free, no null
  dereference, no stack overflow (explicit nesting cap, §10), no
  unbounded allocation (diagnostic and skip counts are budgeted, §10).
  In the assembly bootstrap this means bounds-checked spans and explicit
  stack-depth accounting; "unsafe" shortcuts in recovery paths are
  forbidden because recovery is exactly where hostile input lands.
- Evidence required: fuzz results (§12.4) plus, where the host allows,
  sanitizer/ASan or valgrind-clean runs over the error corpus. A crash on
  any fuzz input is a release-blocking defect of the same class as a
  miscompilation.
- Recovered-tree well-formedness (§5.4) is the internal analogue: later
  phases need no defensive checks because error nodes are explicit and
  spans are valid by construction.

### 14.3 Compile-fast as Go (error reporting must not wreck compile time)

- Whole-compile wall time on the valid corpus and on the 20-error corpus
  reported against `go build` on an equivalent-size Go program and
  `gcc -O2` / `rustc -O` on equivalent C/Rust, same machine. Criterion:
  error-file compile time ≤ 2× valid-file compile time for the same file
  size (recovery must not turn a fast compile into a slow one), and the
  absolute numbers published with the release notes, pass or fail.
- Multiple diagnostics must not require multiple passes over the source:
  one parse produces all parser diagnostics (later phases may add theirs,
  §9.1, in the same run).

### 14.4 Diagnostic-quality bar (Rust as reference)

- Span precision, expected/found wording, and suggestion quality are
  reviewed against rustc's output on equivalent mistakes (missing comma,
  unclosed delimiter, keyword typo) as a qualitative checklist in code
  review: smallest span, opener labelled for unclosed delimiters,
  suggestion only when confident. This is a review gate, not a metric;
  the metrics are §8/§13.

---

## 15. Open questions (for the user / later slices)

1. Statement terminators: does the grammar require `;`, infer it, or both?
   Sync sets in §7 assume `;` exists as a boundary; if terminators are
   inferred, statement sync needs a newline-based rule instead.
2. Exact keyword spellings in the three languages (keyword-table slice) —
   needed before golden files can be written; §11.4 examples are
   placeholders.
3. Diagnostic code allocation and whether codes are shown to users by
   default (Rust-style) or only with a flag.
4. Default diagnostic cap (100/file proposed) and flag name to raise it.
5. Whether later phases run after parser errors by default (§9.1 proposes
   yes, with poisoning) or only with a flag — affects how many independent
   semantic errors appear alongside syntax errors.
6. Nesting-depth cap value, tied to the bootstrap's stack budget.

---

## 16. Summary

Parse the whole file, report every independent mistake once, resynchronize
at the nearest honest boundary, poison what failed so nothing downstream
re-reports it, cap and confess whatever was suppressed, and say all of it
equally well in English, Bangla, and Banglish. None of this exists yet;
this document is the contract the implementation will be tested against.
