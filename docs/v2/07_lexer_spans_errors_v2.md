# 07 — Lexer Source Spans, Error Recovery, Trilingual Diagnostics (v2)

> **Status: SPECIFICATION ONLY — UNIMPLEMENTED.**
> At the time of writing the repository contains only the charter/README
> skeleton: no lexer, no span type, no diagnostic catalog, and no tests for
> this slice exist. Nothing in this document is a claim about running code.
> Every number below is a target or an acceptance gate to be measured later,
> never a measured result. Checkboxes stay unchecked until the corresponding
> test or benchmark actually exists and passes.

Charter constraints this slice must satisfy (from `CHARTER.md`):

1. Trilingual 1:1:1 — every diagnostic exists in English, Bangla script, and
   Banglish. No subset, no English-only fallback.
2. Fast as C — measured against `gcc -O2`, geomean reported, no claim
   without numbers.
3. Memory-safe as Rust — no out-of-bounds reads on hostile input, no null,
   bounds-checked, `unsafe` explicit.
4. Compile fast as Go — compile time measured at every step.

Dependencies owned by other slices (not defined here): the token set and
keyword spellings, string/comment syntax details, number literal grammar, and
the CLI flag parser. Where this slice needs them, it states the interface it
requires instead of inventing their contents.

---

## 1. Source spans

### 1.1 Definitions

A **span** identifies a contiguous range of the original source bytes of one
file. Spans are the single source of truth for position: tokens, AST nodes,
and diagnostics all carry spans, and line/column are always *derived* from a
span, never stored independently where they could disagree with it.

Three coordinate systems are defined, and they must never be conflated:

| Coordinate | Unit | Base | Meaning |
|---|---|---|---|
| Byte offset | UTF-8 bytes from file start | 0 | Storage, slicing, ordering |
| Line | Lines from file start | 1 | Human location |
| Column | **Unicode codepoints** from line start | 1 | Human location |

Column is deliberately **codepoint column**, not byte column, not grapheme
cluster column, and not terminal display width:

- `ক` is 3 UTF-8 bytes but **1** codepoint, so it advances the column by 1.
- `ক্ষ` is ক + ্ (virama) + ষ = **3** codepoints (9 bytes), advancing the
  column by 3, even though it renders as one conjunct glyph.
- A combining mark (e.g. া, ি, ং) is its own codepoint and advances the
  column by 1.
- ZWJ (U+200D) and ZWNJ (U+200C) each advance the column by 1.
- A tab advances the column by exactly **1**. Tab expansion is a rendering
  concern only (§4.3); it never changes the reported column.
- An astral character (e.g. an emoji, 4 bytes, 1 codepoint) advances the
  column by 1. There are no UTF-16 surrogate pairs anywhere in this design.

Rationale: codepoint column is deterministic, cheap to compute in a single
UTF-8 pass, identical on every terminal, and explainable to a beginner in all
three languages ("count the letters from the start of the line" — with the
conjunct caveat documented in the learning material). Display width is
terminal- and font-dependent and is therefore never normative.

Byte column (`byte_offset - line_start_byte + 1`) may be exposed in
machine-readable output for editors, but the human diagnostic header always
shows codepoint column.

### 1.2 Span representation

```text
Span {
    file:  u32   // index into the compilation's source-file table
    start: u32   // byte offset, inclusive
    end:   u32   // byte offset, exclusive; end >= start
}
```

- 12 bytes, no pointers, no allocation. Copying a span is copying 12 bytes.
- A source file larger than 4 GiB − 1 byte is rejected before lexing with
  diagnostic `E_SRC_001` (§3.2) rather than silently truncating offsets.
  This limit is documented, not hidden; lifting it is a future breaking
  change to this struct, not a runtime surprise.
- The empty span (`start == end`) is legal and means "at this position":
  EOF, a missing token, an insertion point.
- Line and column are **not** stored in the span. They are derived on demand
  from a per-file line index (§1.4). Storing them per token would triple
  token size and create a second source of truth.

### 1.3 Span invariants

Every span produced by the lexer must satisfy, and debug builds must assert:

1. `start <= end <= file_length`.
2. `start` and `end` lie on UTF-8 codepoint boundaries, **except** spans
   covering invalid UTF-8 bytes (§2.3), which cover whole invalid bytes.
3. Token spans are in non-decreasing `start` order and never overlap.
4. Whitespace and comments between tokens belong to no token span (unless a
   future trivia-preserving mode is specified separately); the gap between
   consecutive token spans is exactly the skipped trivia.
5. The EOF token carries the empty span `{len, len}`.
6. A span's derived line/column are a pure function of `(file bytes, start)`;
   the same span always renders the same location in all three languages.

### 1.4 Line index and line/column derivation

Per source file, built once, lazily on first diagnostic or eagerly during
lexing if measurements show it is free (decision by benchmark, §6):

```text
LineIndex {
    line_starts: [u32]  // byte offset of the first byte of each line;
                        // line_starts[0] == 0 always
}
```

- Line terminators: `\n`, `\r\n` (one terminator, not two), and a lone `\r`
  each end exactly one line. The terminator bytes belong to the line they
  end; the next line starts after them.
- A file ending in a terminator has a final empty line whose start is
  `file_length`; EOF after a trailing newline is column 1 of that line.
- An empty file is one empty line; EOF is line 1, column 1.
- U+2028 / U+2029 are **not** line terminators for source layout. They are
  ordinary (probably unexpected) characters to the lexer.
- A leading UTF-8 BOM (EF BB BF) is skipped by the lexer, belongs to no
  token, and does not advance the column: the first real character is
  line 1, column 1, byte offset 3. A BOM anywhere else is an unexpected
  character.
- Lookup: binary search `line_starts` for the greatest start `<= offset`
  (O(log lines)), then count codepoints from that line start to `offset`
  (O(line length), only when rendering a diagnostic — never per token).
- Memory cost: 4 bytes per line. No per-token line/column storage.

### 1.5 Worked examples (normative test vectors)

For source `a কx\n\tক্ষy` (bytes: `a`=1, space=1, `ক`=3, `x`=1, `\n`=1,
`\t`=1, `ক্ষ`=9, `y`=1):

| Token | Byte span | Line | Codepoint column |
|---|---|---|---|
| `a` | 0..1 | 1 | 1 |
| `ক` | 2..5 | 1 | 3 |
| `x` | 5..6 | 1 | 4 |
| `ক্ষ` (if one identifier) | 8..17 | 2 | 2 (after the tab) |
| `y` | 17..18 | 2 | 5 (tab + 3 codepoints) |
| EOF | 18..18 | 2 | 6 |

These exact vectors must appear as unit tests; if implementation and table
ever disagree, one of them is wrong and the disagreement is a bug, not a
judgment call.

---

## 2. Lexer error recovery

### 2.1 Principles

1. **The lexer never panics, aborts, or loops forever on any byte sequence.**
   Arbitrary bytes are a test input class, not an edge case (§5).
2. **Progress guarantee:** every lexer iteration either consumes at least one
   byte or emits EOF. This is the termination proof obligation; a recovery
   path that consumes nothing is a defect by construction.
3. **Collect, don't stop at the first error.** One run reports many
   independent lexer errors so the user fixes them in one pass.
4. **Recover to a known state.** After an error, lexing resumes at a defined
   resynchronization point and subsequent valid tokens are produced normally
   with correct spans.
5. **No cascade duplicates.** The same underlying mistake produces one
   diagnostic, not one per byte or per follow-on token (§2.4).
6. **Errors are data.** A lexer error is a structured value (code, span,
   typed arguments — §3.1), rendered to text only at output time, in the
   selected language. The lexer itself contains no message strings.

### 2.2 Error token and recovery table

On error the lexer emits an `Error` token carrying the offending span and the
diagnostic, then resumes as specified. The parser (other slice) must be able
to skip `Error` tokens; the lexer must not require parser help to continue.

| Case | Diagnostic | Span | Recovery (resume point) |
|---|---|---|---|
| Unexpected character (valid UTF-8, not start of any token) | `E_LEX_001` | That codepoint | Skip it; continue at next codepoint |
| Invalid UTF-8 byte(s) | `E_LEX_002` | The maximal run of consecutive invalid bytes | Skip the run; continue at next valid codepoint start |
| NUL byte in source | `E_LEX_003` | The NUL byte | Skip it; continue after it |
| Unterminated string literal | `E_LEX_004` | From opening quote to end of line or EOF | Resume at the line terminator (not consumed as string content) or EOF |
| Invalid escape in string | `E_LEX_005` | The escape sequence | Treat as literal text, keep scanning the same string; one diagnostic per bad escape, capped per string (§2.4) |
| Unterminated block comment | `E_LEX_006` | From comment opener to EOF | EOF; nothing follows |
| Malformed number literal | `E_LEX_007` | The whole run of number-like characters | Skip the whole run so its tail is not re-lexed as identifiers/operators |
| Identifier containing a disallowed character class | `E_LEX_008` | The offending codepoint | End the identifier before it; re-lex from that codepoint normally |
| Source file too large (> 4 GiB − 1) | `E_SRC_001` | Empty span at byte 0 | No lexing of that file; other files unaffected |

Exact string/comment/number syntax comes from their owning slices; this
table fixes the *recovery contract* each of those constructs must honour:
bounded span, defined resume point, progress guaranteed.

### 2.3 Invalid UTF-8 handling

- Decoding is strict UTF-8: overlong encodings, surrogates (U+D800–U+DFFF),
  and values above U+10FFFF are invalid, not "characters".
- A truncated multi-byte sequence at EOF is invalid bytes, not a hang and
  not an out-of-bounds read. The decoder must bounds-check before reading
  each continuation byte.
- Consecutive invalid bytes coalesce into **one** `E_LEX_002` diagnostic
  whose span covers the run. Column computation counts each invalid byte as
  one column position, so locations after the run stay deterministic.
- Valid codepoints after the run lex normally; one bad byte must not poison
  the rest of the file.

### 2.4 Error budget and suppression

- Default cap: **50 lexer diagnostics per file**. On reaching the cap the
  lexer emits one final `E_LEX_009` ("too many errors, stopping") and stops
  lexing that file. The cap is a documented constant, overridable only if a
  future CLI slice specifies a flag; silent unbounded error output is a bug.
- Per-string cap: at most 5 `E_LEX_005` diagnostics inside one string
  literal; further bad escapes in the same string are skipped silently
  (the string is already known-bad).
- Diagnostics are emitted in source order (non-decreasing span start).
  Sorting, if ever needed by a later phase, happens at render time, not by
  reordering lexer output.
- Identical `(code, span)` pairs are never emitted twice.

### 2.5 What recovery must not do

- Must not guess a corrected token and pretend the source said it (no
  silent auto-fix). A suggestion may be attached to a diagnostic (§3.3),
  but the token stream reflects the actual source.
- Must not skip to end-of-file for a single bad character; that destroys
  every later diagnostic's usefulness.
- Must not let an error in one file abort lexing of other files in the
  same compilation.

---

## 3. Trilingual diagnostics

### 3.1 Diagnostic value and message catalog

```text
Diagnostic {
    code:     u16        // stable numeric id, e.g. 1001 for E_LEX_001
    severity: Error | Warning | Note
    span:     Span
    args:     small typed array   // e.g. Char(char), Text(span), Int(i64)
    help:     optional code       // a help/note catalog entry, same rules
}
```

- Messages live in a **catalog**: one entry per code, with exactly three
  templates — `en`, `bn` (Bangla script), `banglish` (Roman Bangla). The
  catalog is data, checked mechanically (§5): a missing or empty template in
  any language fails the build/test, per charter rule 1. There is no
  fallback to English at runtime; a missing translation is a build-time
  defect, never a user-visible English string in Bangla mode.
- Templates use named, typed placeholders (`{char}`, `{expected}`,
  `{count}`). Placeholder names and types must match across all three
  templates of an entry; the checker enforces this. Word order may differ
  per language — that is the point of templates over string concatenation.
  **Concatenating sentence fragments in code is forbidden.**
- Arguments are values, not pre-formatted strings, so numbers and quoted
  characters format identically in all three languages.
- Codes (`E_LEX_001`, …) are language-neutral and identical in every
  language, so a Bangla-mode user and an English-mode user can discuss the
  same error by code, and tests can assert on codes instead of prose.
- Severity, span, and code are identical regardless of selected language.
  Language changes only the rendered words.

### 3.2 Initial catalog (this slice)

Wording below is the proposed catalog content; final wording is subject to
the same review as all user-facing Bangla/Banglish text, but the 1:1:1
structure and placeholder parity are normative now.

| Code | English | Bangla | Banglish |
|---|---|---|---|
| `E_LEX_001` | unexpected character `{char}` | অপ্রত্যাশিত অক্ষর `{char}` | oprottashito okkhor `{char}` |
| `E_LEX_002` | invalid UTF-8 byte sequence | অবৈধ UTF-8 বাইট ক্রম | oboidho UTF-8 byte krom |
| `E_LEX_003` | NUL byte is not allowed in source | সোর্সে NUL বাইট চলবে না | source e NUL byte cholbe na |
| `E_LEX_004` | unterminated string literal | স্ট্রিং শেষ হয়নি | string shesh hoyni |
| `E_LEX_005` | invalid escape sequence `{char}` | অবৈধ এস্কেপ ক্রম `{char}` | oboidho escape krom `{char}` |
| `E_LEX_006` | unterminated block comment | ব্লক মন্তব্য শেষ হয়নি | block montobbo shesh hoyni |
| `E_LEX_007` | malformed number literal `{text}` | ভুল সংখ্যা লেখা `{text}` | bhul songkhya lekha `{text}` |
| `E_LEX_008` | character `{char}` is not allowed in an identifier | নামের ভিতরে `{char}` অক্ষর চলবে না | namer bhitore `{char}` okkhor cholbe na |
| `E_LEX_009` | too many errors; stopping after {count} | অনেক বেশি ভুল; {count}টির পর থামছি | onek beshi bhul; {count}tir por thamchhi |
| `E_SRC_001` | source file is too large | সোর্স ফাইল অনেক বড় | source file onek boro |

Severity words are catalog entries too, with the same 1:1:1 rule:
error = ভুল / bhul; warning = সতর্কতা / sotorkota; note = নোট / note.
(The exact choice of severity words is a wording decision for review; that
they exist in all three languages is not optional.)

### 3.3 Language selection

- Exactly one language is selected per invocation, by a mechanism owned by
  the CLI slice. This slice requires: the three values are `en`, `bn`,
  `banglish`; if the CLI accepts localized spellings of the flag or its
  values, those spellings obey the same 1:1:1 parity as everything else.
- Default language is a product decision for the user, **not** decided here.
  Whatever the default, all three must be selectable and fully translated.
- Help/suggestion text attached to a diagnostic follows the same catalog and
  parity rules as the main message. A help string that exists only in
  English is a charter violation, not a minor omission.

### 3.4 Rendering format

```text
<file>:<line>:<column>: <severity>[<code>]: <message>
    <source line text>
    <spaces><carets>
```

Example — source line `x = ক $ y`, `$` at byte 8, line 1, codepoint column 7:

```text
main.prr:1:7: error[E_LEX_001]: unexpected character `$`
    x = ক $ y
          ^
```

The same diagnostic in Bangla mode differs only in the message words; file,
line, column, code, snippet, and caret position are byte-identical.

Rendering rules:

1. The snippet is the full line containing the span start, without its line
   terminator. Very long lines may be windowed around the span; windowing
   must not change the reported line/column.
2. Caret count = number of codepoints in the span on that line, minimum 1
   (empty span, EOF, and single invalid byte all show one caret).
3. Tabs in the snippet are expanded to the next multiple of 4 for display,
   and the caret line uses the same expansion, so carets align with the
   displayed text. Reported column remains the codepoint column (§1.1).
4. A span crossing multiple lines (unterminated string/comment) renders the
   first line with carets to end of line, plus a note giving the end
   line:column — the note text is a catalog entry in all three languages.
5. Known limitation, stated honestly: for combining marks, conjuncts, and
   wide characters, caret *visual* alignment depends on the terminal/font.
   The normative location is the numeric line:codepoint-column; the caret
   line is a best-effort visual aid. This must be documented for users, not
   papered over.
6. Control characters in the snippet (other than tab) are rendered escaped
   (e.g. `\x00`), never emitted raw to the terminal.
7. Machine-readable output (if/when a later slice adds it) carries code,
   file, byte span, line, codepoint column, and byte column as separate
   fields; it does not parse the human format.

---

## 4. Design notes

### 4.1 Why spans store bytes, not line/column

Byte offsets are what slicing, ordering, and the lexer itself use; they are
O(1) to record (the lexer already knows where it is). Line/column are needed
only when a human looks at a diagnostic, which is rare relative to token
count. Deriving them lazily keeps the hot path (error-free lexing of valid
code) free of per-token line tracking beyond counting `\n` for the line
index — and even that can be deferred if benchmarks say so.

### 4.2 Hot-path obligations

- Error-free lexing allocates nothing per token and nothing per span.
- No message formatting, catalog lookup, or line/column derivation happens
  unless a diagnostic is actually rendered.
- The error path may be slower; it must still be linear. Recovery scanning
  (e.g. to end of string/line) is a single forward pass, never a rescan
  from the token start, so pathological input cannot cause quadratic
  behaviour. A file of nothing but unterminated strings must lex in O(n).

### 4.3 Assembly bootstrap implications

- `Span` is three `u32`s: trivially representable in the assembly seed, no
  struct-packing surprises. The catalog is static data (three string tables
  indexed by code), also seed-friendly.
- The UTF-8 decoder is a small, auditable routine: lead-byte classification,
  continuation checks, overlong/surrogate/range rejection, bounds check
  before every read. It is a prime candidate for exhaustive testing
  (§5) precisely because it will be hand-written assembly.

---

## 5. Test plan

All tests below are **to be written**; none exist yet.

### 5.1 Span and column unit tests

- [ ] §1.5 worked-example vectors, exact byte span / line / column.
- [ ] Empty file, file with only `\n`, file with trailing newline: EOF span
      and its line/column.
- [ ] `\r\n`, lone `\r`, mixed terminators: line starts and columns.
- [ ] Leading BOM: first token at byte 3, line 1, column 1; BOM mid-file is
      `E_LEX_001`.
- [ ] Tab before a token: column advances by 1; rendered caret aligns after
      tab expansion.
- [ ] Combining marks, virama conjuncts, ZWJ/ZWNJ, astral characters:
      column advances per codepoint.
- [ ] Multi-line span (block comment / unterminated string): start and end
      line/column both correct.

### 5.2 Recovery tests

- [ ] One bad character between valid tokens: one `E_LEX_001`, both
      neighbouring tokens present with correct spans.
- [ ] Several independent errors in one file: all reported, in source
      order, valid tokens between them still produced.
- [ ] Unterminated string: `E_LEX_004`, next line lexes normally.
- [ ] Malformed number: one `E_LEX_007` for the whole run; its tail does
      not reappear as identifier tokens.
- [ ] Invalid UTF-8: single byte, run of bytes (one coalesced diagnostic),
      truncated sequence at EOF, overlong encoding, surrogate encoding —
      each followed by valid tokens with correct spans and columns.
- [ ] NUL byte mid-file: `E_LEX_003`, lexing continues after it.
- [ ] Error cap: file with > 50 errors yields 50 diagnostics + `E_LEX_009`
      and terminates.
- [ ] Per-string escape cap: 5 diagnostics maximum inside one string.

### 5.3 Fuzz / property tests

- [ ] Arbitrary random bytes (including all-invalid-UTF-8 files): lexer
      terminates, never reads out of bounds, span invariants (§1.3) hold
      for every emitted token.
- [ ] Random mutations of valid source: same invariants; progress
      guarantee observed (token starts strictly advance or EOF).
- [ ] Exhaustive UTF-8 decoder test over all 1- and 2-byte sequences and
      sampled 3-/4-byte sequences against a reference decoder's
      accept/reject and codepoint value.
- [ ] Property: for any span, derived `(line, column)` recomputed by an
      independent naive implementation matches the line-index result.

### 5.4 Trilingual golden tests

- [ ] Catalog completeness check: every code has non-empty `en`, `bn`, and
      `banglish` templates with identical placeholder name/type sets.
      Removing any one translation makes the check fail (tested by
      deliberately breaking a copy of the catalog).
- [ ] Golden rendering of every diagnostic in §3.2 in all three languages:
      same file/line/column/code/caret, only words differ.
- [ ] A multi-error file rendered in each language: identical diagnostic
      count, order, codes, and spans across languages.
- [ ] Severity words and the multi-line-span note exist and render in all
      three languages.

---

## 6. Acceptance criteria

This slice is accepted only when **all** of the following hold. Until then
its status is "specified, unimplemented", and no progress claim may cite
this document as evidence of working code.

### 6.1 Correctness

- [ ] All §5 tests exist and pass in CI (or the project's then-current
      verification gate).
- [ ] Span invariants (§1.3) asserted in debug builds and verified by fuzz
      tests in release builds.
- [ ] No input byte sequence causes a panic, abort, hang, or out-of-bounds
      access in the lexer.

### 6.2 Trilingual parity (charter rule 1)

- [ ] Catalog checker passes: 1:1:1 templates, placeholder parity, no empty
      strings, no runtime English fallback path exists in code.
- [ ] Golden tests (§5.4) pass for all three languages.

### 6.3 Performance — C criterion (charter rule 2)

Measured, not asserted. Benchmark corpus: (a) large valid ASCII source,
(b) Bangla-identifier-heavy valid source, (c) error-heavy source exercising
recovery, (d) pathological unterminated-string file (linearity check).

- [ ] Lexer throughput (MB/s) reported per corpus file against a reference
      C lexer compiled `gcc -O2` performing the same tokenization and span
      recording, on the same machine, same input.
- [ ] Geomean ratio (Pirbaba ÷ C reference) reported with the numbers.
      Acceptance target: geomean **≥ 0.8×** the C reference for this slice,
      with any corpus file below 0.5× individually explained. (Target, not
      a result; if measurement misses it, the miss is reported as-is.)
- [ ] Error-heavy corpus shows linear scaling: doubling input size at most
      ~doubles time (no quadratic recovery).

### 6.4 Safety — Rust criterion (charter rule 3)

- [ ] Fuzz/property suite (§5.3) runs in CI on every change to the lexer or
      decoder; a crash or invariant violation is a blocking failure.
- [ ] Every `unsafe`/raw-memory operation in span or decoder code is
      explicitly marked and justified in a comment, per charter.
- [ ] Bounds checks precede every continuation-byte read; truncated input
      at EOF is a diagnostic, never a read past the buffer.

### 6.5 Compile speed — Go criterion (charter rule 4)

- [ ] Lexing phase time reported separately in whole-compiler compile-time
      measurements, so this slice's contribution is visible as the compiler
      grows toward the Go comparison.
- [ ] Diagnostic rendering (catalog lookup, line/column derivation, snippet
      extraction) measured on the error-heavy corpus and shown not to
      dominate total compile time for realistic error counts (≤ cap).
- [ ] No per-token allocation in error-free lexing, verified by allocation
      counting or equivalent instrumentation, not by reading the code and
      hoping.

### 6.6 Honesty gate

- [ ] The status banner at the top of this file is updated only when the
      implementation and its tests actually exist, and cites the commit and
      the measured numbers. Until then it stays "SPECIFICATION ONLY —
      UNIMPLEMENTED".

---

## 7. Open questions for the user

1. Default diagnostic language when the user selects none: English, Bangla,
   or Banglish?
2. Severity word choices (§3.2) — especially error = ভুল / bhul — and final
   Bangla/Banglish wording of the catalog.
3. Error cap of 50 per file: acceptable, or should it differ?
4. Codepoint column (§1.1) vs grapheme-cluster column for conjuncts like
   ক্ষ: codepoint is proposed for determinism and speed; confirm this is
   the behaviour to teach beginners.
