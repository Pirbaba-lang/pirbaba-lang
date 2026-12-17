# 64 — JSON diagnostics + LSP diagnostic mapping (UTF-16 vs byte columns)

Status: **SPEC / DESIGN ONLY — UNIMPLEMENTED.**
Repo at time of writing contains no compiler, no diagnostic type, no JSON
emitter, and no LSP server. Nothing in this document is measured, shipped,
or verified. Every threshold below is a *proposed gate to be measured later*,
not a result. No code, test, or benchmark is claimed to exist.

Slice scope: (a) the machine-readable JSON form of a Pirbaba diagnostic,
(b) its mapping to an LSP `Diagnostic` (`textDocument/publishDiagnostics`),
and (c) the column arithmetic that connects them — in particular why a byte
offset, a Unicode-scalar column, and an LSP UTF-16 `character` are three
different numbers for the same point, and why confusing them is the central
bug class of this slice. Out of scope: human/terminal rendering, diagnostic
wording for any specific error, code allocation in the error registry, hover/
completion, and the LSP transport/lifecycle beyond position encoding.

Charter constraints that bind this slice:

- **Trilingual 1:1:1** — every diagnostic message exists in English, Bangla
  script, and Banglish. No subset, no English-only fallback in the data model.
- **Fast as C / compile-fast as Go** — diagnostics must not tax the success
  path; conversion cost must be bounded and measured (see §9).
- **Memory-safe as Rust** — offsets are checked; invalid UTF-8 and hostile
  positions from a client must never cause out-of-bounds access or a panic
  (see §5.4, §6.5).

---

## 1. The one rule everything follows from

**The canonical position inside the compiler is a byte offset into the
source file** (0-based, half-open spans `[byte_start, byte_end)`). Line and
column in *any* unit are derived views, computed at emission time from a
line index. No pass stores a column as its primary position, and no column
is ever converted into another column directly — always column → byte
offset → other column, via the source text of that line.

Reason: Pirbaba source is trilingual, so non-ASCII is the normal case, not
an edge case. Bangla script is 3 bytes per scalar in UTF-8 but 1 UTF-16
code unit; astral characters (emoji in strings/comments) are 4 bytes, 1
scalar, 2 UTF-16 code units. Any design that stores "the column" without
naming its unit will silently underline the wrong text in editors for
exactly the users the language is built for.

### 1.1 The three columns, defined

For a point on a line, three column numbers exist. All three are legitimate;
none may be substituted for another.

| Column | Unit | Counts | Used by |
|---|---|---|---|
| byte column | UTF-8 bytes from line start | bytes | JSON (primary), internal |
| scalar column | Unicode scalar values from line start | code points (combining marks count separately) | JSON (secondary, for humans/tools) |
| UTF-16 column | UTF-16 code units from line start | BMP scalar = 1, astral scalar = 2 (surrogate pair) | LSP default `Position.character` |

Explicitly **not** a column unit anywhere in this spec: grapheme clusters
(a Bangla conjunct such as ক্ষ is 3 scalars — ক + ্ + ষ — and counts as 3
in both scalar and UTF-16 columns), terminal display width, and tab-expanded
visual columns (a tab is 1 byte, 1 scalar, 1 UTF-16 unit; expansion is a
renderer concern only).

### 1.2 Worked example (normative test vector V1)

Source line (single line, LF-terminated): `a ক😀 b`

| Char | Scalar | UTF-8 bytes | Byte offset | Scalar col (0-based) | UTF-16 col (0-based) |
|---|---|---|---|---|---|
| `a` | U+0061 | 1 | 0 | 0 | 0 |
| ` ` | U+0020 | 1 | 1 | 1 | 1 |
| `ক` | U+0995 | 3 | 2–4 | 2 | 2 |
| `😀` | U+1F600 | 4 | 5–8 | 3 | 3–4 (surrogate pair) |
| ` ` | U+0020 | 1 | 9 | 4 | 5 |
| `b` | U+0062 | 1 | 10 | 5 | 6 |

A diagnostic whose span is exactly `b` therefore has:

- byte span `[10, 11)`, byte columns (1-based, §3.2) `11..12`
- scalar columns (1-based) `6..7`
- UTF-16 columns (1-based) `7..8`
- LSP range (0-based line, 0-based UTF-16 character, §6) `0:6–0:7`

An implementation that reports LSP character `10` (the byte offset) or `5`
(the scalar column) for this span is wrong, and §8 requires a test that
fails on both.

A second normative fact: a pure-Bangla identifier such as `নাম`
(ন U+09A8, া U+09BE, ম U+09AE) is 9 bytes, 3 scalars, 3 UTF-16 units.
Byte columns diverge from the other two even with no astral characters
present — "BMP-only, so columns agree" is false for Bangla.

---

## 2. Internal diagnostic model (what JSON and LSP both project from)

One internal value, two projections. Neither projection is derived from the
other; both are derived from this model plus the source text.

```
Diagnostic {
  code:        stable registry code, language-independent (e.g. allocated
               by the error-registry slice; this doc allocates none)
  severity:    error | warning | info | hint        // §6.3 for LSP numbers
  messages:    { en, bn, bn_latn }                   // all three REQUIRED
  primary:     Label { span, messages? }             // exactly one
  labels:      [ Label ]                             // secondary, may be
                                                     // in other files
  notes:       [ { en, bn, bn_latn } ]               // not standalone diags
  helps:       [ { en, bn, bn_latn } ]
  suggestions: [ Suggestion { span, replacement, applicability,
                              messages } ]           // machine-applicable
  tags:        [ unnecessary | deprecated ]          // optional
}
Span { file_id, byte_start: u64, byte_end: u64 }     // half-open, §5 rules
```

Rules:

- `messages.en`, `messages.bn`, `messages.bn_latn` are all mandatory at
  construction time. A diagnostic that cannot be constructed trilingually
  is a compile-time bug in the compiler, not a runtime fallback. (How the
  catalogue is authored/checked belongs to the registry slice; this slice
  requires the JSON schema and tests to reject a missing variant.)
- `bn_latn` is the field name for Banglish (romanised Bangla); the locale
  tag used on the wire for selection is `bn-Latn` (§6.4). Field names are
  ASCII snake_case in JSON regardless of message language.
- Severity `note`/`help` do not exist as standalone diagnostics. They are
  attachments (`notes`, `helps`), so they can never be published to LSP as
  separate squiggles (§6.3).
- Spans may be zero-length (`byte_start == byte_end`, e.g. "expected X
  here" at EOF). Spans may cross lines. `byte_end < byte_start` is
  unrepresentable / rejected at construction.
- Offsets are `u64` internally. A `u32` optimisation is permitted only
  behind a checked file-size limit with a clean diagnostic on overflow,
  never a wrap.

---

## 3. JSON diagnostics format

### 3.1 Envelope and stream discipline

Proposed CLI surface (flag name to be confirmed by the CLI slice):
`pirbaba check --diagnostic-format=json` (and the same flag on build).

- Output is **one JSON object** (the envelope below) written to **stdout**,
  and nothing else on stdout in that mode. Human rendering, progress, and
  logs go to stderr or are suppressed; ANSI colour is never emitted in
  JSON mode.
- Rationale vs NDJSON (rustc-style one-object-per-line): a batch compiler
  that finishes before reporting can offer a complete, schema-validatable
  document with a summary; consumers (CI, editors without LSP, test
  harnesses) parse once. Cost: no streaming of early diagnostics on huge
  builds. If streaming is later required, it is a new `version`, not a
  silent format change. This trade-off is recorded here so it is decided,
  not drifted into.
- Exit code is unchanged by format: non-zero iff at least one `error`
  diagnostic (or a fatal failure, §3.4). JSON mode must not turn a failure
  into exit 0 or vice versa.
- Output is deterministic: diagnostics sorted by
  `(file path, byte_start, byte_end, code)`, object keys in schema order,
  no timestamps, no absolute paths unless the input path was absolute,
  no hash-map iteration order anywhere. Same input ⇒ byte-identical output.
- Encoding: UTF-8, no BOM. Strings escaped per JSON; non-ASCII (Bangla,
  emoji) emitted as raw UTF-8, not `\uXXXX`, except control characters
  which must be escaped. A consumer must not need to know this; it is
  specified only so golden files are stable.

### 3.2 Schema (version 1, proposed)

```json
{
  "schema": "pirbaba.diagnostics",
  "version": 1,
  "diagnostics": [
    {
      "code": "PIR-E-EXAMPLE",
      "severity": "error",
      "messages": {
        "en": "unknown name `b`",
        "bn": "অজানা নাম `b`",
        "bn_latn": "ojana nam `b`"
      },
      "primary": {
        "span": {
          "file": "main.prr",
          "byte_start": 10,
          "byte_end": 11,
          "line_start": 1,
          "line_end": 1,
          "column_byte_start": 11,
          "column_byte_end": 12,
          "column_scalar_start": 6,
          "column_scalar_end": 7,
          "column_utf16_start": 7,
          "column_utf16_end": 8
        },
        "messages": null
      },
      "labels": [],
      "notes": [],
      "helps": [],
      "suggestions": [],
      "tags": []
    }
  ],
  "summary": { "errors": 1, "warnings": 0, "infos": 0, "hints": 0 }
}
```

(This is vector V1 from §1.2 dressed as a diagnostic. `PIR-E-EXAMPLE` is a
placeholder illustrating shape only — this document allocates no real code,
and the message wording is illustrative, not catalogue text.)

Field rules:

- `schema` + `version`: consumers must check both; unknown major version
  ⇒ refuse, don't guess. Additive optional fields within a version are
  allowed; removing/renaming/reinterpreting a field is a new version.
- Span columns in JSON are **1-based** (human convention, matching
  `file:line:col` in terminals), end column is **exclusive** (one past the
  last unit), mirroring the half-open byte span. All three column units
  are always present and always named (`column_byte_*`,
  `column_scalar_*`, `column_utf16_*`). There is deliberately **no bare
  `column` field** — an unnamed column is how unit confusion starts.
- `line_start`/`line_end` are 1-based. For a span ending exactly at a
  newline or at the start of the next line, `line_end`/`column_*_end`
  describe the end point as-is (exclusive), even if that point is column 1
  of the next line; consumers rendering a highlight must handle it. The
  conversion rules in §5 define every such boundary.
- `file`: path as given on the command line / as resolved by the module
  system, with `/` separators. Generated/builtin sources use a reserved
  non-path form (e.g. `<builtin>`) with byte offsets into the synthetic
  text; such spans must still carry consistent line/columns.
- `suggestions[]`: `{ span, replacement, applicability, messages }` where
  `applicability` ∈ `machine-applicable | maybe-incorrect | unspecified`
  (rustc's distinction, adopted because auto-fix safety depends on it).
  `replacement` is the exact text to substitute for the span.
- `labels[]` have the same shape as `primary`; their `messages` may be
  null only if the label needs no text (pure highlight) — primary label
  messages may also be null when the diagnostic message says it all.
- Unknown fields must be ignored by consumers (forward compatibility
  within a version); missing required fields are a producer bug and the
  schema test (§8) must catch them.

### 3.3 What JSON is not

- Not SARIF. SARIF is a fine interchange format for static-analysis
  results, but it is heavy, and its region model (charOffset vs byteOffset
  ambiguities across producers) reintroduces exactly the unit confusion
  this slice exists to kill. A SARIF *exporter* may be added later as a
  separate slice projecting from §2; it does not replace this format.
- Not a log format. Build progress, timings, and artifact events are not
  diagnostics and do not belong in this envelope.

### 3.4 Fatal failures

If compilation cannot produce diagnostics at all (unreadable input file,
invalid UTF-8 in a source that must be decoded — see §5.4 — internal
error), JSON mode still emits a valid envelope: the failure as a
diagnostic with a span if one exists, otherwise a span-less diagnostic
(`"primary": null`) plus non-zero exit. Emitting a stack trace or a bare
stderr message with empty stdout in JSON mode is a bug: a consumer must
always be able to parse stdout.

---

## 4. Line index

Per source file, built **lazily on first diagnostic** (zero cost on the
clean-compile success path — the Go-compile-speed gate in §9 depends on
this), then cached for the run:

- `line_starts: [u64]` — byte offset of the start of each line.
  Line terminators recognised: `\n`, `\r\n`, and lone `\r` (see §5.3).
  The terminator bytes belong to the line they end for offset purposes;
  the next line starts after them.
- Lookup byte offset → line: binary search over `line_starts`
  (O(log lines)). Column in any unit: scan the line prefix from line
  start to the offset, decoding UTF-8 scalars (§5.1) — O(line length).
- Many diagnostics on one very long line (minified/generated source) must
  not degrade to O(diagnostics × line length) with a huge constant:
  conversion of a batch of spans in one file processes them in byte order
  and reuses the scan (single pass per line, checkpoints at span
  boundaries). A per-line prefix table is an acceptable alternative if
  memory-bounded; the batch-single-pass is the specified default because
  it allocates nothing per line.
- The line index is derived from the exact bytes the compiler parsed. For
  LSP unsaved buffers (§6.2) it is derived from the buffer text and
  invalidated on every change; a stale index is a correctness bug, not a
  performance trade-off.

---

## 5. Column conversion rules (normative)

### 5.1 Byte offset → columns

Given a byte offset that lies on a scalar boundary within a line:

- byte column (0-based) = `offset − line_start_byte`.
- scalar column (0-based) = number of Unicode scalars in
  `line[line_start .. offset]`.
- UTF-16 column (0-based) = sum over those scalars of
  `1 if scalar ≤ U+FFFF else 2`.

JSON adds 1 to each; LSP uses the 0-based value in the negotiated encoding
(§6.1). Conversion must decode UTF-8 properly; counting continuation bytes
(`0x80..0xBF`) gives the scalar column but **not** the UTF-16 column
(astral scalars need the decoded value to know they count 2), so a
continuation-byte shortcut alone is incorrect.

### 5.2 Columns → byte offset (LSP requests, §6.5)

Given line + UTF-16 character: walk scalars of the line accumulating
UTF-16 units until the target is reached; the byte offset is that scalar's
start. Targets that fall *inside* a surrogate pair (i.e. between the two
units of an astral scalar), beyond end-of-line, or on a non-existent line
are errors (§6.5), never silently rounded to a nearby boundary — rounding
would make hover/code-action operate on text the user did not point at.

### 5.3 Line terminators, EOF, empty files, BOM

- `\r\n` is one terminator. A position at the `\r`, at the `\n`, or
  between them maps to end-of-line (character = line length in the
  relevant unit, terminator excluded). LSP positions never point inside a
  terminator; JSON byte offsets may, and their line/columns follow the
  same end-of-line rule so both projections agree.
- Lone `\r` and lone `\n` each terminate a line. Mixed terminators in one
  file are handled per-occurrence, not by detecting a file-wide style.
- A file ending with a terminator has a final empty line; EOF offset maps
  to that line, column 0 (JSON 1). A file without a trailing terminator:
  EOF maps to end of last line. Empty file: one empty line, EOF = line 1,
  column 1 (JSON) / `0:0` (LSP). Zero-length span at EOF is legal and
  must round-trip through both projections.
- A leading UTF-8 BOM (U+FEFF, 3 bytes) is part of the source bytes:
  it occupies byte columns 1–3 / scalar column 1 / UTF-16 column 1 on
  line 1. Whether the lexer skips it is the lexer's slice; this slice
  requires only that columns count it consistently in JSON and LSP, so
  the two never disagree. (Editors differ on BOM display; consistency
  between our own projections is the requirement here.)

### 5.4 Invalid UTF-8

Source files are required to be valid UTF-8; invalid sequences are a
diagnostic, not a crash. That diagnostic itself needs a span, so:

- JSON: byte span covers the invalid sequence exactly (per the Unicode
  substitution-of-maximal-subpart boundary rules, so the span matches
  what a conforming decoder would replace). Byte columns are exact;
  scalar/UTF-16 columns count each maximal invalid subsequence as one
  U+FFFD (1 scalar, 1 UTF-16 unit). This is documented as lossy: those
  two columns describe the replacement text, not the original bytes.
- LSP: text received from a client is already a Unicode string and cannot
  contain invalid UTF-8, so this case arises only for on-disk files the
  server reads itself. Same replacement counting applies, so JSON and
  LSP agree; the published range highlights the replacement character
  position. The server must never attempt to send the invalid bytes.
- Overlong encodings, UTF-8-encoded surrogates (CESU-8), and scalars
  above U+10FFFF are invalid sequences under the same rule. Fuzzing this
  path is required (§8): no panic, no OOB, no infinite loop on any byte
  string.

### 5.5 Tabs and combining marks

Tabs count as one unit in every column (§1.1). Combining marks (e.g. the
Bangla vowel sign া, virama ্) are separate scalars and count separately
in scalar and UTF-16 columns. This matches LSP/editor behaviour; visual
grapheme width is explicitly not modelled.

---

## 6. LSP diagnostic mapping

### 6.1 Position encoding negotiation (the UTF-16 trap)

LSP `Position.character` is **not** a byte offset and not a scalar count.
Historically it is UTF-16 code units; LSP 3.17 added negotiation:

- Client advertises `general.positionEncodings` in `initialize`
  (e.g. `["utf-8", "utf-16"]`). Server replies with the chosen
  `positionEncoding` in its capabilities. If the client advertises
  nothing, the encoding is **`utf-16`** — mandatory default, must always
  work.
- Proposed server preference: `utf-8` if offered (character = byte offset
  within the line; zero conversion, matches internal spans), else
  `utf-16`, else `utf-32` (character = scalar column) if that is all the
  client offers. Preference order is a server choice; correctness in
  *each* encoding is not optional, and tests must cover all three
  (§8) — in particular UTF-16 must be tested even though UTF-8 is
  preferred, because clients that offer only UTF-16 exist and are the
  default.
- The negotiated encoding applies to **every** position the server sends
  or receives for that connection: diagnostic ranges, related-information
  locations, code-action edit ranges, incoming hover/definition
  positions. Mixing encodings per-feature is a bug class; the encoding is
  a property of the connection, stored once, and all conversions route
  through §5 with that unit.
- Under `utf-8`, `character` is the byte column (0-based). Under
  `utf-16`/`utf-32` it is the UTF-16/scalar column (0-based). The JSON
  format is unaffected by LSP negotiation: it always carries all three
  named columns (§3.2).

### 6.2 publishDiagnostics

For each file with diagnostics, server sends
`textDocument/publishDiagnostics` with:

- `uri`: `file://` URI of the document, percent-encoded per URI rules
  (Bangla characters and spaces in paths must be encoded; the decoded
  path must round-trip to the file the compiler read). Non-file documents
  (`untitled:` etc.) keep the URI the client gave; diagnostics for them
  are computed from buffer text.
- `version`: the document version the diagnostics were computed from,
  when the document is open. Diagnostics computed from a stale version
  must not be published over a newer version; on `didChange`, recompute
  (or clear) — never republish ranges against text they were not computed
  from.
- `diagnostics`: array per §6.3, sorted as in §3.1 for determinism
  (editors may re-sort; stable output still matters for tests).
- Clearing: when a file becomes clean, publish an **empty array** for
  that URI (omitting the notification leaves stale squiggles). On
  `didClose`, publish empty array unless the server intentionally keeps
  on-disk diagnostics for closed files — that policy must be chosen,
  documented in the LSP slice, and tested; either is acceptable, drifting
  between them is not.

### 6.3 Field-by-field mapping

| Internal (§2) | LSP `Diagnostic` |
|---|---|
| primary span | `range` (converted per §5 + §6.1; 0-based line/character) |
| severity error/warning/info/hint | `severity` 1 / 2 / 3 / 4 |
| code | `code` (string form, verbatim) |
| — | `codeDescription.href`: docs URL for the code, if the registry provides one; omitted otherwise, never a guessed URL |
| — | `source`: `"pirbaba"` |
| messages (one selected, §6.4) | `message` |
| secondary labels | `relatedInformation[]`: `{ location: {uri, range}, message }` (label message, selected language; if label has no message, use the diagnostic message — LSP requires the field) |
| notes / helps | appended to `message` as separate lines, **or** `relatedInformation` on the primary span; choose one in the LSP slice and test it. Never separate diagnostics. |
| tags unnecessary/deprecated | `tags`: 1 / 2 |
| suggestions | **not** in publishDiagnostics. Exposed via `textDocument/codeAction` quick-fix; see §6.6. |
| code + span identity for round-trip | `data`: opaque payload (code, document version, byte span) so code actions can recover the exact diagnostic; clients must not be required to interpret it. |

Multi-line primary span ⇒ LSP range with different start/end lines;
zero-length span ⇒ start == end (legal in LSP; editors render a caret
squiggle). Span in a `<builtin>`/synthetic source with no URI ⇒ do not
publish for that file; attach as related information only if a real
location exists, otherwise fold into `message`. Publishing a fabricated
URI is forbidden.

### 6.4 Message language selection

LSP carries one `message` string; JSON carries all three. Selection:

1. `initializationOptions.locale` if the client provides it
   (`en`, `bn`, `bn-Latn` for Banglish — proposed tags, to be confirmed
   with the i18n slice; matching is case-insensitive, unknown tag ⇒
   fall through, not an error).
2. Else a server configuration setting, if the config slice defines one.
3. Else `en`.

Selection never affects `code`, ranges, or severity. Changing locale
requires republishing diagnostics (messages change; ranges don't).
Because all three messages always exist (§2), selection can never hit a
missing translation — if it does, that is the §2 construction bug, and it
must surface in tests, not as a silent English substitution in production.

### 6.5 Incoming positions

Every client-supplied `Position` (hover, definition, code action range)
is converted with §5.2 in the negotiated encoding, against the current
buffer version. Invalid positions (inside a surrogate pair under UTF-16,
past end-of-line, past last line) ⇒ JSON-RPC error response
(`InvalidParams`) for requests, ignore-with-log for notifications.
Clamping to a "close" position is forbidden: it makes features act on
the wrong token and hides client bugs. (Exception: none in this slice.
If a future feature wants clamping, it specifies and tests it itself.)

### 6.6 Suggestions → code actions

- Each suggestion on a published diagnostic becomes a `quickfix`
  `CodeAction` whose `edit` is a `WorkspaceEdit` with the suggestion span
  converted per §5/§6.1 and `replacement` as `newText`.
- `machine-applicable` suggestions may be offered as preferred
  (`isPreferred: true`, at most one per diagnostic);
  `maybe-incorrect`/`unspecified` must not be auto-applied by fix-all.
- Staleness: the action carries the document version it was computed
  from (`data`, §6.3, and versioned document edits where the client
  supports them). Applying an edit computed against an older version
  without revalidation is forbidden — ranges in Bangla/emoji text shift
  by more than the edited character count when columns are misconverted,
  and a stale edit corrupts source. Recompute on request against current
  text whenever possible.

---

## 7. Design decisions summary

1. Byte offsets canonical; columns derived, always unit-named. (§1)
2. One internal model; JSON and LSP are independent projections. (§2)
3. JSON: single versioned envelope on stdout, all three column units,
   1-based, deterministic, trilingual messages mandatory. (§3)
4. Line index lazy + cached; batch conversion single-pass per line. (§4)
5. LSP: negotiate `utf-8 > utf-16 > utf-32`, UTF-16 default always
   correct; encoding is per-connection and applies everywhere. (§6.1)
6. Notes/helps never become standalone LSP diagnostics; suggestions
   become code actions, never publishDiagnostics payload. (§6.3, §6.6)
7. Invalid positions rejected, not clamped; invalid UTF-8 diagnosed with
   documented lossy columns, never a crash. (§5.4, §6.5)

Open questions for sibling slices (not decided here): exact CLI flag name;
error-code allocation and docs URLs; locale tag final form for Banglish;
closed-file diagnostic policy; note/help presentation choice in §6.3;
whether a SARIF exporter is wanted.

---

## 8. Test plan (to be written with the implementation; none exist yet)

Unit — conversion vectors (table-driven, byte ↔ scalar ↔ UTF-16, both
directions, all §5 rules):

- V1 (§1.2) exactly; pure-Bangla line (`নাম` identifier, conjunct ক্ষ,
  ZWJ/ZWNJ sequences); astral at line start/middle/end; flag/regional-
  indicator pairs; combining-mark sequences; tab before/inside span.
- Boundaries: empty file, EOF with/without trailing newline, zero-length
  span at EOF, span = whole file, multi-line span, span ending at newline,
  CRLF / CR / LF / mixed terminators, BOM, last line without terminator.
- Invalid UTF-8: lone continuation byte, truncated sequence, overlong,
  CESU-8 surrogate, > U+10FFFF — span and replacement columns per §5.4.
- Reverse conversion errors: inside surrogate pair, past EOL, past last
  line (§6.5) — each must error, not clamp.
- Property test: for arbitrary valid UTF-8 text (generator weighted
  toward Bangla + astral), every scalar boundary round-trips
  byte → UTF-16 → byte and byte → scalar → byte identically; columns are
  monotonic non-decreasing in byte offset.

Golden / schema — JSON:

- Schema validation of emitted envelopes (required fields, types, enum
  values, all three message variants present and non-empty, no bare
  `column` field, summary counts match diagnostics).
- Golden files for: clean compile (empty diagnostics, exit 0), V1,
  multi-file multi-label diagnostic with suggestion, fatal unreadable
  file (§3.4), invalid-UTF-8 source. Byte-identical across two runs
  (determinism), stdout parses as JSON with nothing else on stdout,
  exit codes correct in both formats.

Golden / protocol — LSP (scripted client harness, no editor required):

- Negotiation matrix: client offers `[utf-8, utf-16]` ⇒ utf-8 chosen and
  ranges are byte columns; offers `[]`/nothing ⇒ utf-16 and V1 range is
  `0:6–0:7`; offers `[utf-32]` ⇒ scalar columns. Same source, three
  encodings, three different correct ranges — the core regression test
  of this slice.
- publishDiagnostics: severity/code/source/tags mapping, related
  information for secondary labels (incl. other-file label), empty-array
  clearing on fix and on close, version field matches buffer version,
  stale-version results never published, Bangla path URI percent-encoding
  round-trips.
- Locale selection: `bn` and `bn-Latn` messages published verbatim from
  the catalogue; unknown locale falls back per §6.4; ranges unchanged.
- Code action: suggestion edit range correct under UTF-16 with Bangla +
  emoji before the span; stale-version action not applied blindly.
- Incoming invalid positions (§6.5) return errors.

Fuzz / robustness:

- Random byte strings as source files: JSON mode always emits parseable
  envelope, exit code sane, no panic/hang (with timeout).
- Random LSP positions against a Bangla/emoji document: error or valid
  conversion, never panic/OOB.

---

## 9. C / Rust / Go criteria (proposed gates — unmeasured)

Per charter, comparisons are measured on the same machine, same corpus,
geomean reported, no claim without numbers. The relevant axes for *this*
slice are compiler-side cost and correctness, not generated-code speed
(that is other slices' gates). Reference points, for method only:
`gcc`/`clang -fdiagnostics-format=json`, `rustc --error-format=json`
(NDJSON; compare per-diagnostic cost, not stream shape), `go build -json`
/ `go vet` (Go's diagnostics are comparatively plain — the bar there is
compile speed, not diagnostic richness).

Proposed acceptance gates (numbers are targets to ratify before
implementation, then measure; none is a result):

1. **Success-path cost ≈ 0 (Go axis).** Clean compile with JSON/LSP
   support compiled in vs without: wall-time geomean overhead ≤ 1% on the
   standard corpus; line index not built when no diagnostic is emitted
   (assertable by instrumentation/counter in test, not just timing).
2. **Diagnostic-path cost bounded (C/Go axis).** Corpus engineered for
   many diagnostics (e.g. 10k errors across files, incl. Bangla and
   emoji lines, plus one pathological single line ≥ 1 MB with 1k spans):
   JSON emission wall time ≤ 1.25× human-format emission of the same
   diagnostics; batch span conversion demonstrably single-pass per line
   (scaling test: doubling spans on the long line less than doubles
   conversion time — no quadratic blow-up).
3. **LSP publish cost.** Converting + serialising 10k diagnostics under
   UTF-16 (worst case; UTF-8 is cheaper) completes within one editor
   frame budget target of 16 ms on the reference machine, or the measured
   number is reported and the gate renegotiated with data — not silently
   dropped.
4. **Memory safety (Rust axis).** Fuzz targets in §8 run clean under
   ASan/UBSan (if implemented in C/asm-adjacent code) or the language's
   equivalent; offset arithmetic checked (no wrap at u32/u64 boundaries —
   test with a sparse >4 GiB file or a mocked line index if a real file
   is impractical); no `unsafe`-equivalent block in conversion code
   without a written safety argument, per project rules.
5. **Correctness parity-or-better (Rust axis).** Where rustc/clang JSON
   and Pirbaba JSON describe the same class of error on equivalent input,
   span accuracy (exact token underlined, incl. in Bangla text) is at
   least as precise; any case where Pirbaba's span is coarser is listed
   as a known gap, not hidden. Trilingual completeness (§2) is a strict
   superset of all three references and is gated by schema tests, not
   sampling.

If a gate cannot be met, the report says so with the measured number and
the gap; gates are not edited retroactively to match results without a
recorded decision.

---

## 10. Acceptance checklist for this slice

Implementation of this slice is done only when all of the following hold
(currently **none** hold — unimplemented):

- [ ] Internal diagnostic model (§2) exists; trilingual messages enforced
      at construction; spans are byte offsets, half-open, checked.
- [ ] `--diagnostic-format=json` (or ratified flag) emits the §3 envelope
      on stdout only, deterministic, schema-valid, correct exit codes,
      fatal failures included (§3.4).
- [ ] All three column units present and correct on vectors V1 + §8 unit
      table, incl. Bangla, conjuncts, astral, CRLF, BOM, EOF, invalid
      UTF-8 (§5).
- [ ] LSP negotiation (§6.1) implemented; UTF-16 default correct with a
      client offering nothing; utf-8/utf-32 correct when negotiated;
      one encoding applied connection-wide.
- [ ] publishDiagnostics mapping (§6.2–6.4) incl. clearing, versions,
      related information, tags, locale selection; suggestions only via
      code actions with staleness protection (§6.6).
- [ ] Incoming invalid positions rejected, not clamped (§6.5); fuzz
      targets (§8) clean.
- [ ] §9 gates measured on the reference machine vs gcc/clang, rustc,
      and Go as specified; numbers reported with geomean and corpus
      description; unmet gates reported as unmet.
- [ ] Docs updated: format version, flag, locale tags, and closed-file
      policy recorded as decided (closing §7 open questions that belong
      to this slice).

Until then, the honest status of JSON diagnostics and LSP mapping in
Pirbaba is: **designed on paper in this document, not implemented, not
tested, not measured.**
