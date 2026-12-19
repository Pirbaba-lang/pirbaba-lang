# 04 — Lexer: String, Char, and Byte Literals (v2)

> **Status: SPEC / DESIGN ONLY — UNIMPLEMENTED.**
> As of this document, the Pirbaba v2 tree contains no lexer code, no
> parser, no tests for this slice, and no benchmark results. Nothing in
> this file is a claim that any behaviour below works today. Every
> "must" below is a requirement on a future implementation, and every
> acceptance item in §11 is currently **unchecked**.
>
> Scope of this slice: string literals, char literals, byte literals,
> byte-string literals, escape sequences, Bangla (and general Unicode)
> text inside literals, raw strings, and rejection of invalid UTF-8 in
> source files. Out of scope: identifiers/keywords (except where a
> literal prefix could be confused with one), numbers, comments'
> contents beyond UTF-8 validity, string interpolation, string
> concatenation operators, and all runtime `String`/`str` library APIs.

Governing charter constraints that shape this slice:

1. **Trilingual 1:1:1** — every diagnostic in English, Bangla script,
   and Banglish, with no subset. Literal syntax itself raises a parity
   question (§3.4) that is **open**, not silently decided here.
2. **Fast as C** — literal data must cost nothing at run time beyond
   what C pays for a string literal (§9.1).
3. **Memory-safe as Rust** — literals are length-prefixed, never
   NUL-terminated by implication, never truncated at an embedded NUL.
4. **Compile fast as Go** — lexing is single-pass, allocation-light,
   no backtracking (§8, §9.3).

---

## 1. Source encoding: UTF-8, strictly

### 1.1 The rule

- A Pirbaba source file (`.prr`) is a sequence of bytes that **must**
  be well-formed UTF-8 (RFC 3629 / Unicode Standard, Table 3-7:
  shortest-form only, scalar values U+0000–U+10FFFF excluding
  surrogates U+D800–U+DFFF).
- There is no encoding declaration, no Latin-1 fallback, no
  locale-dependent interpretation, and **no lossy conversion**:
  invalid input is never repaired with U+FFFD and never silently
  dropped. It is a hard error (§1.3).
- This applies to the **whole file**, including comments, raw
  strings, and byte-string literals. A byte string is a way to write
  arbitrary *values* via `\xNN` escapes (§5); it is not a licence to
  put arbitrary *bytes* in the source file. Rationale: one encoding
  for the file keeps spans, diagnostics, editors, and tooling sane —
  the same choice Rust and Go make. (C, by contrast, leaves source
  encoding largely implementation-defined; we deliberately do not
  copy that.)

### 1.2 Specific invalid forms that must be rejected

Each of these is a distinct test case (§10.3), not one generic case:

| # | Form | Example bytes |
|---|------|---------------|
| a | Lone continuation byte | `80`, `BF` |
| b | Truncated 2-byte sequence (EOF or non-continuation next) | `C3` at EOF, `C3 28` |
| c | Truncated 3-byte sequence | `E0 A4` at EOF, `E0 A4 28` |
| d | Truncated 4-byte sequence | `F0 9F 98` at EOF |
| e | Overlong encoding | `C0 80` (NUL), `C1 BF`, `E0 80 80`, `F0 80 80 80` |
| f | UTF-8-encoded surrogate (CESU-8) | `ED A0 80` (U+D800), `ED BF BF` (U+DFFF) |
| g | Code point above U+10FFFF | `F4 90 80 80` (U+110000), `F5 …` |
| h | Never-valid lead bytes | `F8`–`FF` |
| i | Invalid byte inside a string / char / raw string / comment | `"ক` + `FF` + `"` |
| j | Valid prefix, invalid byte later in file | error points at the invalid byte, not at file start |

### 1.3 Diagnostic and recovery

- Report the **first** invalid byte: byte offset in file, line, and
  column (column counted in Unicode scalar values from line start;
  byte offset is authoritative — see §8.3). State what was expected
  (e.g. "expected a continuation byte (0x80–0xBF)") where the decoder
  state makes that knowable.
- Never echo raw invalid bytes to the terminal. Show a hex dump of a
  bounded context window (e.g. up to 8 bytes either side) instead.
- Compilation of that file stops; no tokens are produced from a file
  with invalid UTF-8. There is no "continue and guess" mode.
  (Whether other files in the same compilation still lex is a driver
  question, outside this slice.)
- Exit behaviour: non-zero exit, diagnostic on stderr, no panic, no
  crash, no partial output file. A lexer that crashes on `FF` fails
  this spec even if it "rejects" the input.

### 1.4 BOM and line endings

- A single leading UTF-8 BOM (`EF BB BF`) is accepted and skipped,
  contributing no token; spans of subsequent tokens still count from
  the true file start (so the first token's byte offset is 3). A BOM
  anywhere else is U+FEFF, an ordinary (zero-width) character: inside
  a string it is content; outside a literal it is an unexpected
  character error, not whitespace. *Open question Q1 (§12): reject
  BOM outright instead, as Go effectively discourages it?*
- `\n` and `\r\n` are both line terminators outside literals. Inside
  a raw string, bytes are preserved **exactly** — no CRLF→LF
  normalisation (§6.3). Inside a regular string, a literal newline of
  either form is an error (§4.3).

### 1.5 No Unicode normalisation

- The lexer never applies NFC/NFD/NFKC or any normalisation to
  literal contents or to the file. What the author wrote, byte for
  byte, is the value. Two strings that are canonically equivalent but
  byte-different are different values; equality is byte equality
  (equivalently, scalar-sequence equality). This matches Rust and Go
  and keeps lexing O(n) with no tables beyond UTF-8 validation.
- Consequence for Bangla: precomposed vs. decomposed spellings (e.g.
  য় as U+09DF vs. য U+09AF + ় U+09BC) are distinct strings. The
  standard library may offer normalisation later; the lexer must not.

---

## 2. Literal forms at a glance

| Form | Example | Type (provisional names) | Value |
|------|---------|--------------------------|-------|
| String | `"ঢাকা"` | `str` slice (borrowed, immutable) | UTF-8 bytes, length-prefixed |
| Raw string | `r#"a "quoted" word"#` | `str` slice | verbatim UTF-8 bytes |
| Char | `'ক'` | `char` (one Unicode scalar, 4 bytes) | U+0995 |
| Byte | `b'A'`, `b'\xFF'` | `u8` | 0–255 |
| Byte string | `b"GET \x00\xFF"` | `[u8]` slice (borrowed, immutable) | arbitrary bytes |
| Raw byte string | `br#"a "b" c"#` | `[u8]` slice | ASCII bytes, verbatim |

Provisional type names are placeholders for the types slice; this
document fixes only the *lexical* contract: token kind, decoded value,
span, and errors.

Non-goals for v2 (each must be a clean error, not a silent extension):

- **No string interpolation** (`"x = {y}"` is literal text; `{` and
  `}` need no escaping and mean nothing to the lexer).
- **No adjacent-literal concatenation** (`"a" "b"` is two tokens; if
  the grammar rejects juxtaposition, that is a parse error). C
  concatenates; Rust and Go do not. We follow Rust/Go.
- **No literal suffixes** (`"x"s`, `'a'c`): a suffix is lexed as a
  separate identifier token and will fail in the parser. The lexer
  must not swallow it.
- **No multi-line regular strings** (§4.3) and **no heredocs**.

---

## 3. Grammar

Notation: `␣` is a literal space; ranges are inclusive; `scalar` is
any Unicode scalar value except as restricted per-form.

```ebnf
string_lit      = '"' , { string_char | escape } , '"' ;
string_char     = scalar - '"' - '\' - newline - control ;   (* §4.2 *)

raw_string_lit  = 'r' , { '#' } , '"' , raw_body , '"' , same_count('#') ;
raw_body        = { scalar } ;   (* terminated only by '"' + the opening # count *)

char_lit        = "'" , ( char_char | escape ) , "'" ;
char_char       = scalar - "'" - '\' - newline - control ;

byte_lit        = 'b' , "'" , ( ascii_char | byte_escape ) , "'" ;
ascii_char      = %x20-7E - "'" - '\' ;        (* printable ASCII only, §5.2 *)

byte_string_lit = 'b' , '"' , { byte_string_char | byte_escape } , '"' ;
byte_string_char= %x20-7E - '"' - '\' ;        (* printable ASCII + tab? §5.3 *)

raw_byte_string = 'br' , { '#' } , '"' , raw_ascii_body , '"' , same_count('#') ;
```

### 3.1 Prefix recognition and identifier ambiguity

- `r`, `b`, and `br` begin a literal **only** when immediately
  followed (no whitespace) by the rest of the form: `r"`, `r#"`,
  `b'`, `b"`, `br"`, `br#"`. Otherwise they are ordinary identifiers:
  `r`, `b`, `br`, `result`, `byte_count` all lex as identifiers.
- Once the prefix-plus-quote pattern matches, the lexer is committed:
  `b"unterminated` is an unterminated-byte-string error, never a
  fallback to identifier `b` followed by a string.
- `r#` not followed by `"` (e.g. `r#x`, `r# `) is **not** a raw
  string start; it lexes as identifier `r` then `#`… unless a future
  raw-identifier syntax claims `r#`. *Open question Q2: raw
  identifiers (Rust-style `r#type`) — if adopted, this rule must be
  revisited so `r#"…"` stays a string and `r#ident` an identifier.*
- Prefixes are lowercase only. `R"…"`, `B'…'` are identifier + literal
  (and thus almost certainly a parse error), matching Rust. No
  case-insensitive prefixes.

### 3.2 Spans

Every literal token carries the byte span `[start, end)` covering the
**entire** literal including prefixes, quotes, and `#`s. Diagnostics
inside a literal (bad escape, etc.) carry the narrower span of the
offending sequence (§7.3).

### 3.3 Empty literals

- `""`, `r""`, `b""`, `br""` are valid, length 0.
- `''` and `b''` are errors (empty char/byte literal), with a
  dedicated diagnostic — not "unterminated".

### 3.4 Trilingual parity of prefixes — OPEN

Charter rule 1 demands 1:1:1 parity for keywords/types/builtins/
diagnostics. Literal prefixes (`r`, `b`, `br`) and escape letters
(`n`, `t`, `x`, `u`) are syntax, arguably in the same class. This
spec does **not** invent Bangla/Banglish prefix spellings, because a
wrong invention is worse than a flagged gap:

- Banglish naturally shares `r`/`b`/`br` and escape letters.
- Bangla-script equivalents (e.g. a Bangla letter prefix before the
  quote) are **undecided** — *open question Q3 (§12)*. Until ruled,
  an implementation must document this as a known parity gap, exactly
  as the charter's "no subset" rule requires it to be visible rather
  than papered over.
- Diagnostics, by contrast, are fully trilingual from day one (§7.4);
  that part is not optional or deferred.

---

## 4. String literals

### 4.1 Content

- Any Unicode scalar may appear literally except: `"` (ends the
  literal; write `\"`), `\` (starts an escape; write `\\`), newline
  (§4.3), and control characters (§4.2).
- Bangla text needs no escaping and no special mode: `"আমি বাংলায়
  গান গাই"`, mixed `"Dhaka ঢাকা ১২৩"`, combining marks
  (`"কি"` = U+0995 U+09BF), conjuncts (`"ক্ষ"`), ZWJ/ZWNJ
  (U+200D/U+200C — **allowed literally**, they are load-bearing in
  Bangla orthography), and Bangla digits are all ordinary content.
  The lexer counts bytes/scalars, never grapheme clusters; grapheme
  segmentation is a library concern.
- The decoded value is the exact UTF-8 byte sequence of the content
  after escape processing. Length is in **bytes**; a `str` value
  knows its byte length and is not NUL-terminated. `"\0"` is a
  1-byte string containing zero, and code that passes it to a C
  function must do so through an explicit FFI conversion, never by
  assuming termination.

### 4.2 Control and bidi characters

- Literal C0 controls (U+0000–U+001F) and DEL (U+007F) inside a
  string/char literal are errors, **except tab** (U+0009), which is
  allowed literally in strings (not in char literals — write `'\t'`).
  Use escapes (`\n`, `\0`, `\x1B`, `\u{7}`) for the rest. Rationale:
  invisible bytes in source are a review and security hazard; Rust
  is more permissive here, Go forbids literal newlines but allows
  other controls — we are deliberately stricter than both.
- Literal bidi controls (U+202A–U+202E, U+2066–U+2069) are errors
  anywhere in the file outside… nowhere: inside literals too. Write
  them as `\u{202E}` if genuinely needed. This is the Trojan-Source
  (CVE-2021-42574) mitigation; Rust rejects these in source as well.
  ZWJ/ZWNJ and other format characters (U+200C/U+200D, U+FEFF inside
  a string) remain allowed — they are orthographically meaningful.

### 4.3 Newlines and line continuation

- A literal newline (`\n` or `\r\n`) inside a regular string is an
  **unterminated-string error** pointing at the opening quote, with a
  hint to use `\n` or a raw string. (Go and Rust both forbid or
  discourage this; C forbids it.)
- Line continuation: a backslash immediately before a newline inside
  a string (`\` + `\n`, optionally `\` + `\r\n`) contributes nothing,
  and leading whitespace (spaces/tabs) on the next line is also
  skipped — the Rust rule. This is the one place a regular string
  may span lines. *Open question Q4: keep this, or force raw strings
  for all multi-line text? Spec currently says keep; it is cheap and
  well-understood.*

### 4.4 Escapes (string and char)

The complete set. Anything not listed is an error (§7.2) — there are
no "unknown escapes pass through as the character" semantics (a C-ism
we reject) and no octal escapes (`\101` is an error; write `\x41` or
`A`).

| Escape | Value | Notes |
|--------|-------|-------|
| `\n` | U+000A | |
| `\r` | U+000D | |
| `\t` | U+0009 | |
| `\\` | U+005C | |
| `\"` | U+0022 | valid in char literals too (`'"'`) |
| `\'` | U+0027 | valid in string literals too (`"\'"`) |
| `\0` | U+0000 | the only digit escape; `\1`–`\9` are errors |
| `\xNN` | U+0000–U+007F | exactly 2 hex digits; **ASCII range only** in string/char (§4.5) |
| `\u{…}` | any scalar | 1–6 hex digits, value ≤ U+10FFFF, not a surrogate; `_` separators allowed between digits (`\u{09_95}`) |

Explicitly **not** supported (each an error with a "did you mean"
hint where one exists): `\a` (→ `\x07`), `\b` (→ `\x08`; note `\b`
must never mean backspace *or* word-boundary — it means error),
`\f` (→ `\x0C`), `\v` (→ `\x0B`), `\e` (→ `\x1B`), `\s`, `\{`, `\}`,
`\uXXXX` without braces (→ `\u{XXXX}`), `\U…`, `\x{…}`.
*Open question Q5: add `\e`? It is increasingly common (C23, Rust
discussions). Spec currently says no — one way to write ESC.*

### 4.5 Why `\x` is ASCII-only in strings/chars

`"\xFF"` would not be valid UTF-8 as a standalone byte. In Rust,
`\xNN` in a string/char is restricted to `00`–`7F` for exactly this
reason; Go instead allows `\xFF` in a string and produces the raw
byte, making Go strings not-necessarily-UTF-8. Pirbaba's `str` is
**guaranteed UTF-8** (the Rust invariant), so `\x80`–`\xFF` in a
string or char literal is an error directing the author to
`\u{…}` for a character or `b"\xFF"` for a byte. This invariant is
what later lets `str` APIs skip validation — it must not be weakened
at the lexer.

### 4.6 `\u{…}` validation

Errors, each distinct: empty braces `\u{}`; more than 6 digits;
non-hex digit; missing closing `}`; value > U+10FFFF; surrogate
value U+D800–U+DFFF; leading/trailing/doubled `_`. `\u{0}` is valid
and equals `\0`. `\u{10FFFF}` is valid. Unassigned code points and
noncharacters (e.g. U+FFFF, U+FDD0) are **valid** — the lexer checks
scalar validity, not Unicode assignment.

---

## 5. Char and byte literals

### 5.1 Char literals: exactly one scalar

- `'ক'` (U+0995) is a char. `'A'`, `'\n'`, `'\u{1F600}'` are chars.
- A char is one **Unicode scalar value**, not one grapheme cluster
  and not one byte. Therefore these are **errors** ("char literal
  contains more than one character"), with a hint to use a string:
  - `'কি'` — ক U+0995 + ি U+09BF (2 scalars, 1 grapheme);
  - `'ক্ষ'` — ক + ্ + ষ (3 scalars);
  - `'য়'` written decomposed (য + ়, 2 scalars) — while precomposed
    `'য়'` (U+09DF, 1 scalar) is valid. The diagnostic must not
    "helpfully" normalise; it may *mention* the precomposed form.
  - `'🇧🇩'` (2 regional indicators), `'ab'`, `'\n\n'`.
- This matches Rust's `char`. The Bangla consequence — many everyday
  "letters" are not `char`s — is real and must be documented in the
  learning material, not hidden. Strings are the unit of Bangla
  text; `char` is a scalar value for iteration/comparison.
- A literal `'` inside must be escaped (`'\''`); `'"'` needs no
  escape. A lone `'` at EOF or before a newline is unterminated.
- Representation: 4-byte scalar value. No UTF-8 encoding is stored;
  encoding happens when a char is written into a string/buffer.

### 5.2 Byte literals

- `b'A'`, `b'\n'`, `b'\''`, `b'\x00'`, `b'\xFF'` — value 0–255.
- Literal content must be printable ASCII (0x20–0x7E) except `'` and
  `\`, which need escapes. `b'ক'` is an error (non-ASCII in byte
  literal; hint: use `'ক'` for a char or `b"\xE0\xA6\x95"` for its
  UTF-8 bytes). `b'\u{41}'` is an error (`\u` not allowed in byte
  literals; hint `\x41`). Tab must be `b'\t'`, not literal.
- Byte escapes: `\n \r \t \\ \' \" \0` and `\xNN` with the **full**
  range `00`–`FF` (contrast §4.5).

### 5.3 Byte-string literals

- `b"…"` content: printable ASCII plus literal tab; escapes as in
  §5.2, `\xNN` full range. Non-ASCII literal content (`b"ঢাকা"`) is
  an error with the same hint as §5.2 — byte strings are for
  protocols/FFI, and forcing `\xNN` keeps every byte visible.
- Value: byte sequence, length-prefixed, may contain zeros. No UTF-8
  guarantee, and the type system must never implicitly convert it to
  `str` (checked conversion only, in the library slice).

---

## 6. Raw strings

### 6.1 Form and termination

- `r"…"`, `r#"…"#`, `r##"…"##`, … — opening `#` count *n* ≥ 0; the
  literal ends at the first `"` followed by exactly *n* `#`s. A `"`
  followed by fewer `#`s is content. There is no maximum *n* in the
  grammar; an implementation may cap at, say, 255 with a diagnostic
  rather than overflowing a counter (test the cap boundary).
- No escape processing at all: `r"\n"` is two characters, backslash
  and `n`. Backslash is ordinary content.
- Raw strings may span multiple lines and contain `"` (with enough
  `#`s), `'`, Bangla text, tabs, and any scalar except the
  terminating sequence — but **not** literal C0 controls other than
  tab/newline/CR, and not literal bidi controls (§4.2 applies inside
  raw strings too; there is no escape hatch, so such content simply
  cannot be written raw — use a regular string).
- Unterminated raw string (EOF before terminator): error pointing at
  the opening `r`, stating the terminator being sought (`"#`, etc.).

### 6.2 Raw byte strings

- `br"…"`, `br#"…"#` — same termination rule, content restricted to
  printable ASCII + tab + newline + CR. Non-ASCII content is an
  error as in §5.3. (Rust has this; Go has no byte-string literal at
  all — raw strings in Go use backticks, which cannot contain a
  backtick. The `#`-count scheme has no such hole, which is why we
  take Rust's design over Go's here.)

### 6.3 Exactness

Raw content bytes are the value bytes, exactly: CRLF stays CRLF, a
trailing newline before the closing quote is content, leading
indentation is content (no dedent magic — dedent, if ever wanted, is
a library function, not lexer behaviour).

---

## 7. Diagnostics

### 7.1 Principles

- Every error in this slice: stable code, span, message in all three
  languages (§7.4), and a hint where a mechanical fix exists. No
  panics, no `unwrap`-style crashes, no error without a span.
- The lexer recovers after a literal error by synchronising to the
  literal's closing quote (or newline/EOF for unterminated forms) and
  emitting an error token, so one bad literal does not cascade into
  fifty phantom errors. Recovery must never loop forever or consume
  past EOF — fuzz-tested (§10.4).
- A cap on total diagnostics per file (driver-level) is assumed;
  the lexer itself must be able to report at least the first error
  in a literal precisely even if it suppresses later ones in the
  same literal.

### 7.2 Error catalogue (codes are provisional but must stabilise)

| Code | Condition |
|------|-----------|
| LEX-UTF8-001 | Invalid UTF-8 byte / sequence (§1.2) |
| LEX-STR-001 | Unterminated string (newline or EOF) |
| LEX-STR-002 | Unknown escape (`\q`, `\a`, `\1`, …) |
| LEX-STR-003 | `\x` not followed by 2 hex digits |
| LEX-STR-004 | `\xNN` above 0x7F in string/char |
| LEX-STR-005 | Malformed `\u{…}` (each sub-case §4.6 distinguishable in message) |
| LEX-STR-006 | Literal control / bidi character in literal |
| LEX-CHAR-001 | Empty char/byte literal (`''`, `b''`) |
| LEX-CHAR-002 | More than one scalar in char literal |
| LEX-CHAR-003 | Unterminated char literal |
| LEX-BYTE-001 | Non-ASCII literal content in byte / byte-string |
| LEX-BYTE-002 | `\u{…}` used in byte / byte-string |
| LEX-RAW-001 | Unterminated raw string / raw byte string |
| LEX-RAW-002 | `#` count above implementation cap (if capped) |

### 7.3 Span rules

Bad escape → span of the escape (`\q`, `\xG1`, `\u{D800}`).
Unterminated → span of the opening quote/prefix, with the secondary
span at EOF/newline where it gave up. Invalid UTF-8 → span of the
invalid byte(s). Multi-scalar char → span of the whole literal, with
the scalar count in the message.

### 7.4 Trilingual messages

Each catalogue entry ships three messages — English, Bangla script,
Banglish — same code, same span, same hint content. Example (shape
only; final wording is a docs/learning-slice deliverable, and the
Bangla/Banglish below must be reviewed by the user before shipping):

- EN: `error[LEX-STR-002]: unknown escape sequence '\q' — hint: valid escapes are \n \r \t \\ \" \' \0 \xNN \u{...}`
- BN: `ত্রুটি[LEX-STR-002]: অজানা escape sequence '\q' — ইঙ্গিত: বৈধ escape হলো \n \r \t \\ \" \' \0 \xNN \u{...}`
- Banglish: `truti[LEX-STR-002]: ojana escape sequence '\q' — ingit: boidho escape holo \n \r \t \\ \" \' \0 \xNN \u{...}`

A diagnostic missing any of the three is a charter violation and a
test failure (§10.5), not a TODO.

---

## 8. Implementation design (for the future lexer)

### 8.1 Shape

- Single left-to-right pass over the source bytes; no backtracking
  beyond the bounded prefix lookahead in §3.1 (≤ 3 bytes + `#` run).
  Literal scanning is a small state machine per form. Time O(n),
  extra memory O(longest literal) worst case, O(1) for the common
  case (§8.2).
- UTF-8 validation and decoding in the same pass (table-driven DFA
  over byte classes, Hoehrmann-style, is the recommended core: it
  rejects overlongs/surrogates/>U+10FFFF by construction and is
  branch-light). Do **not** validate the file in a separate first
  pass and then re-scan — that doubles memory traffic for no benefit.
  Equally, do not decode scalars where bytes suffice: inside a
  string, only `"`, `\`, newline, controls, and bidi lead bytes need
  attention; other bytes are copied/validated by the DFA without
  materialising scalar values. Char literals are the exception —
  they must count scalars, so they decode.
- The bootstrap seed is assembly-written (charter rule 5); this
  design must therefore avoid requiring Unicode tables beyond the
  UTF-8 DFA and the small control/bidi range checks. No
  grapheme/width/category tables in the lexer, ever.

### 8.2 Token value representation

- **Zero-copy fast path:** a string/raw-string/byte-string literal
  with no escapes (raw strings always) yields a token referencing
  the source slice `[content_start, content_end)` — no allocation,
  no copy. Only literals containing escapes allocate a decoded
  buffer (owned by the token arena / interned). This is both the
  Go-compile-speed story and the C-runtime story: most literals in
  real code have no escapes.
- Char token: scalar value inline (u32). Byte token: u8 inline.
- Interning/deduplication of identical literals is a codegen
  concern, not a lexer requirement; the lexer must not pay hashing
  costs per literal in the bootstrap. (If added later, measure it.)
- Decoded buffers and source text outlive the tokens that reference
  them (arena ownership); the lexer API must state this lifetime
  explicitly rather than leaving dangling-slice bugs to chance.

### 8.3 Positions

Tokens carry byte spans only. Line/column are derived on demand
(diagnostics, debug info) from a line-start index built during the
pass, so the hot path never maintains column counters. Column =
scalar count from line start + 1; byte offset always shown alongside
in UTF-8 errors, where scalar counting may be impossible.

### 8.4 Limits

No fixed maximum literal length in the grammar. Implementation
limits (e.g. raw `#` count, total file size) must fail with a
diagnostic, never truncate, wrap, or overflow a length field.
Length fields are at least 32-bit; a literal approaching 4 GiB is a
diagnostic, not a wrap.

---

## 9. C / Rust / Go comparison criteria

Comparisons are **criteria to be measured later**, not results.
No number in this section has been measured; claiming otherwise
would violate charter rule 2 ("no claim without numbers").

### 9.1 Runtime cost (vs. C, gcc -O2)

- Criterion: a string/byte-string literal in Pirbaba compiles to
  bytes in read-only data plus a (pointer, length) pair — the same
  data C emits for `"…"`, with length known at compile time instead
  of recovered by `strlen`. No runtime decoding, no allocation, no
  initialisation code for literals. Char/byte literals are immediates.
- Measurement (when a backend exists): equivalent programs in
  Pirbaba, C (`gcc -O2`), Rust (`rustc -O`), Go that (a) print a
  fixed Bangla string, (b) iterate its bytes and scalars summing
  values, (c) compare strings for equality, (d) look up chars in a
  table. Outputs must be byte-identical (hash-checked) before any
  timing counts. Report geomean across the set with machine, OS,
  compiler versions, and repetition count; a single best-run number
  is not a result.
- Pass bar (proposed, to be ratified): geomean within 1.10× of C on
  this literal-heavy set; any individual case >1.25× of C is a bug
  report, not a footnote.

### 9.2 Safety/semantics (vs. Rust)

- `str` is always valid UTF-8 (§4.5); `char` is always a scalar
  (§5.1); byte strings never implicitly become `str` (§5.3);
  embedded NULs are data (§4.1); invalid source is rejected, never
  lossy-repaired (§1). These are testable invariants (§10), checked
  by tests and fuzzing, not by assertion.
- Deliberate divergences from Rust, each documented above: literal
  controls/bidi stricter (§4.2); no `\u` in byte literals (same as
  Rust); raw-identifier interaction unresolved (§3.1, Q2).

### 9.3 Compile speed (vs. Go)

- Criterion: lexing throughput and end-to-end compile time on a
  literal-heavy corpus (generated files: many strings, Bangla text,
  escapes, raw strings; plus one large single literal, e.g. 10 MB)
  compared against `go build` / `gofmt`-class scanning of equivalent
  Go source and `rustc` on equivalent Rust source, same machine,
  warm cache, median of ≥ 10 runs.
- Pass bar (proposed, to be ratified): lexer throughput ≥ Go's
  scanner throughput on the equivalent corpus, and no super-linear
  blowup on adversarial inputs (long `#` runs, escape-dense strings,
  unterminated literals at EOF) — the last is a correctness-of-
  complexity test (§10.4), not just a benchmark.
- Honest caveat: Go/Rust lexers are not separately invocable, so
  end-to-end comparisons conflate parsing/codegen. Report both
  (a) Pirbaba lexer-only throughput (MB/s, tokens/s) and
  (b) whole-compiler wall time, and label which is which. Never
  present (a) as if it were (b).

### 9.4 Semantic comparison table (design reference)

| Aspect | C | Rust | Go | Pirbaba (this spec) |
|--------|---|------|----|---------------------|
| Source encoding | impl.-defined | UTF-8, strict | UTF-8, strict-ish | UTF-8, strict (§1) |
| String type | `char*`, NUL-term. | `&str`, UTF-8, len-prefixed | `string`, bytes, len-prefixed | `str`, UTF-8, len-prefixed |
| `\xFF` in string | byte 0xFF | error (>0x7F) | byte 0xFF | error (§4.5) |
| Char literal | `int`, multi-char impl.-def. | one scalar | one rune (scalar) | one scalar (§5.1) |
| Byte literal | — (char) | `b'A'` u8 | — (byte via rune/hex) | `b'A'` u8 (§5.2) |
| Raw string | `R"(…)"` (C++) | `r#"…"#` | backticks | `r#"…"#` (§6) |
| Adjacent concat | yes | no | no | no (§2) |
| Octal escapes | yes | no | yes | no (§4.4) |
| Unknown escape | impl.-defined | error | error | error (§4.4) |

---

## 10. Test plan (none of these tests exist yet)

### 10.1 Golden token tests

Table-driven: source snippet → expected token kind, decoded value
(bytes/scalar/u8), and span. Must include at minimum: empty string;
Bangla-only, mixed Bangla/English/digits; combining marks; ZWJ/ZWNJ;
every escape in §4.4/§5.2; `\u{0}`, `\u{10FFFF}`, `\u{09_95}`;
raw strings with 0/1/3 `#`s containing quotes; raw string containing
`"#` when opened with `##`; multi-line raw string with CRLF preserved;
byte string with `\x00\xFF`; char `'ক'`, precomposed `'য়'`;
line-continued string; tab literal in string; BOM-prefixed file.

### 10.2 Golden error tests

One case per catalogue row (§7.2) and per sub-case (§1.2, §4.6),
asserting code, span, and that all three language messages exist and
contain the same interpolated values. Includes: `''`, `'কি'`,
decomposed `'য়'`, `b'ক'`, `b"ঢাকা"`, `"\xFF"`, `"\q"`, `"\101"`,
`"\u{D800}"`, `"\u{110000}"`, `"\u{}"`, unterminated string/char/raw
at newline and at EOF, literal ESC and literal U+202E in a string,
`r#"` + EOF.

### 10.3 Invalid-UTF-8 corpus

Every row of §1.2, each placed (a) at file start, (b) mid-identifier
region, (c) inside string, (d) inside raw string, (e) inside
comment, (f) as the file's last byte. Assert: rejection, correct
first-invalid-byte offset, no crash, non-zero exit, no U+FFFD in any
output. Plus boundary-valid cases that must be **accepted**:
U+0080 (`C2 80`), U+07FF, U+0800, U+FFFF, U+10000, U+10FFFF
(`F4 8F BF BF`), Bangla block U+0980–U+09FF samples.

### 10.4 Fuzz / property tests

- Random byte soup and mutated valid literals: lexer never panics,
  never hangs, always terminates with tokens or diagnostics; spans
  always within file bounds and non-overlapping/increasing.
- Round-trip property: for arbitrary scalar sequences, encoding via
  escapes (`\u{…}` form) and lexing back yields the identical bytes.
- Differential check (test-only oracle): UTF-8 accept/reject agrees
  with a reference validator (e.g. Rust `std::str::from_utf8` in the
  test harness) on the fuzz corpus. The oracle is test scaffolding,
  not a runtime dependency.
- Adversarial complexity: 1 MB of `#` after `r`, 1 MB of `\` in a
  string, unterminated 10 MB raw string — each completes in linear
  time (assert with a generous wall-clock bound).

### 10.5 Trilingual diagnostic tests

For every error code: EN, BN, and Banglish messages all present,
non-empty, and carrying identical code/span/hint payload. A missing
translation fails the suite (charter rule 1 as an executable check).

### 10.6 Performance tests

The corpora and protocol of §9.1/§9.3, run only once a backend and
driver exist; until then this item stays explicitly unmeasured.
Lexer-only throughput (MB/s) on the literal-heavy corpus is reported
from the first lexer implementation onward, even before codegen, so
regressions are visible early.

---

## 11. Acceptance criteria (all currently UNCHECKED)

- [ ] Lexer implements §2–§6 exactly; §10.1 golden tests pass.
- [ ] Every §7.2 error produced with correct code/span; §10.2 passes.
- [ ] Invalid UTF-8 rejected per §1 with correct offsets; §10.3 passes.
- [ ] Bangla cases (§4.1, §5.1) behave as specified, incl. `'কি'`
      error and ZWJ/ZWNJ acceptance.
- [ ] Fuzz/property suite (§10.4) clean over a stated run count;
      no panics/hangs; differential UTF-8 agreement.
- [ ] All diagnostics trilingual; §10.5 passes. Prefix-parity gap
      (§3.4/Q3) either ruled on by the user or documented as open.
- [ ] Zero-copy fast path (§8.2) verified by test/inspection:
      escape-free literals allocate nothing in the lexer.
- [ ] Lexer throughput measured and reported (§9.3a); C/Rust/Go
      comparisons (§9.1, §9.3b) measured with protocol stated, or
      explicitly reported as not yet measurable — never estimated.
- [ ] Learning material (Bangla, simple enough for a 10-year-old,
      per standing project direction) explains strings vs. chars
      with Bangla examples, including why `'কি'` is not a char.

---

## 12. Open questions for the user

- **Q1** — BOM: accept-and-skip (§1.4) or reject?
- **Q2** — Raw identifiers `r#keyword`: adopt (affects §3.1) or not?
- **Q3** — Bangla-script literal prefixes for raw/byte (§3.4): what
  spellings, if any? This is the 1:1:1 parity decision for this slice.
- **Q4** — Line continuation in regular strings (§4.3): keep or drop?
- **Q5** — Add `\e` escape (§4.4) or keep one spelling for ESC?
- **Q6** — Pass bars in §9.1/§9.3 (1.10× C geomean; ≥ Go scanner
  throughput): ratify, tighten, or loosen?

Until these are ruled on, the defaults stated in the sections above
are the working spec — flagged here so no default hardens into a
silent decision.
