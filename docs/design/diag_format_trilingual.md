# 61 — Diagnostic Format: English / Bangla / Banglish (v2)

Status: **SPEC / DESIGN ONLY — UNIMPLEMENTED, UNVERIFIED.**
Repo state at writing: `~/workspace/pirba` contains only `CHARTER.md`,
`README.md`, and empty `asm/ bench/ docs/design/ tests/`. There is no compiler,
lexer, parser, diagnostic type, message catalog, renderer, CLI, or test for
this slice. Nothing below is a claim that any of it exists or passes.
Source lines in examples are illustrative only; this document does not
settle Pirbaba syntax, keywords, or type names.

Charter hooks: §1 trilingual 1:1:1 (every diagnostic, no subset),
§2 fast as C, §3 memory-safe as Rust, §4 compile fast as Go,
§6 accurate over volume.

---

## 1. Goals / non-goals

Goals:

1. One language-neutral diagnostic, rendered identically in structure in
   English (`en`), Bangla script (`bn`), and Banglish / Roman Bangla
   (`banglish`). Same code, severity, span, arguments, notes, and help in
   all three; only human-language text changes.
2. A user who reads any one of the three can act on the error without
   knowing the other two, and a tool can parse code + location without
   parsing prose.
3. Rendering is safe on hostile source (control bytes, invalid UTF-8,
   huge lines/spans), deterministic, and cheap: diagnostics must not
   become the compile-time bottleneck (Charter §4).

Non-goals for this slice: defining the full error catalog, keyword/type
translations (owned by their slices; this doc only requires that
diagnostics consume them), IDE/LSP protocol, and auto-fix application.
A machine-readable form is sketched in §9 only so the human format does
not paint it into a corner; it is not required by this slice's acceptance.

## 2. Diagnostic model (language-neutral core)

Every diagnostic is a value, not a pre-formatted string. No stage
(lexer/parser/checker/codegen) may emit prose directly.

```
Diag {
  code:     Code            // stable, e.g. E0301; never reused/renumbered
  severity: error | warning | note | help | internal
  primary:  Span            // required except for whole-program diags
  labels:   [ { span, msg_key, args } ]   // secondary spans, may be empty
  args:     [ typed Arg ]   // for the primary message template
  notes:    [ { msg_key, args } ]
  help:     [ { msg_key, args } ]         // suggestions; see §4.4
}
Span {
  file_id, start_byte, end_byte   // byte offsets, end exclusive
}
Arg = Ident(text) | Keyword(concept_id) | Type(concept_id)
    | Int(i64) | Text(text) | Path(text)
```

Rules:

- **Codes.** `E`/`W` + 4 digits, grouped by stage (suggested:
  0xxx lex, 1xxx parse, 2xxx name, 3xxx type, 4xxx ownership/borrow,
  5xxx codegen/link, 9xxx internal). The code, not the message text, is
  the identity: tests, docs, and `--explain <code>` key on it. Retired
  codes stay retired.
- **Typed args, no format strings from callers.** Templates live only in
  the catalog (§3). Callers pass typed args; `Keyword`/`Type` args carry
  a concept id and are rendered in the selected locale, so a suggestion
  never shows an English keyword inside a Bangla sentence.
  `Ident`/`Path` args are rendered verbatim (never translated or
  transliterated) after sanitization (§6.3).
- **Spans are byte ranges**, never line/col pairs, so one representation
  serves all locales and tools. Line/col are derived at render time (§5).
- **`internal` severity** is for compiler bugs: it must say so in all
  three locales, include the code, and never be used for user errors.
- **Ordering/dedup.** Diagnostics print in deterministic order: by
  `(file, start_byte, code)`, ties by emission order. Exact duplicates
  (same code, span, args) are emitted once. A cap (proposed default:
  100 errors, `--max-errors=N`, `0` = unlimited) stops emission with one
  final note diagnostic stating how many were suppressed — in locale.
- **Channel/exit.** Human diagnostics go to **stderr**; stdout stays
  clean for program output. Any `error` ⇒ non-zero exit; warnings alone
  ⇒ exit 0 unless a future `-Werror`-style flag says otherwise.

## 3. Message catalog: 1:1:1, enforced

- One catalog entry per `code` and per label/note/help `msg_key`, each
  with exactly three templates: `en`, `bn`, `banglish`.
- **Parity is a build/test gate, not a convention.** A catalog check
  fails if any entry lacks a locale, has an empty template, or if the
  placeholder sets differ across locales (same names, same types;
  word order may differ — placeholders are named, e.g. `{name}`,
  `{expected}`, `{found}`, never positional `%1`).
- **No silent fallback.** Because parity is gated, a missing template at
  runtime is an `internal` diagnostic, not quiet English. (Fallback
  would hide exactly the subset drift Charter §1 forbids.)
- Templates are plain text: no embedded ANSI, no embedded newlines in
  the headline, no trailing period inconsistency — pick one style
  (proposed: no final period on headline, periods in notes/help) and
  apply it in all three locales.
- Numbers, codes, paths, and identifiers render identically in all
  locales (ASCII digits; no locale digit shaping in v1 — revisit only
  with a user ruling, since it would break tool parsing of locations).
- Bangla templates are Bangla script (UTF-8); Banglish templates are
  Roman Bangla in ASCII. Banglish is a full locale, not a transliteration
  generated at runtime from `bn` — it is authored and reviewed as text.

## 4. Human format

### 4.1 Layout

```
<severity>[<code>]: <headline>
  --> <path>:<line>:<col>
   |
LL | <source line>
   | <spaces><carets> <primary label>
   |
   = <note label>: <note text>        (zero or more)
   = <help label>: <help text>        (zero or more)
```

- Severity word and `note`/`help` labels are localized; `[E0301]`,
  path, line, col are not.
- Gutter width adapts to the largest line number shown; the `-->`
  marker and `|` gutter are ASCII in all locales.
- Blank line between consecutive diagnostics; none before the first.

### 4.2 The same diagnostic in three locales

Illustrative only (syntax/keywords not settled here). Undefined name:

```text
error[E0201]: cannot find `total` in this scope
  --> main.prr:3:11
   |
 3 |     print(total)
   |           ^^^^^ not found in this scope
   |
   = help: check the spelling, or declare `total` before this line
```

```text
ত্রুটি[E0201]: এই স্কোপে `total` পাওয়া যাচ্ছে না
  --> main.prr:3:11
   |
 3 |     print(total)
   |           ^^^^^ এই স্কোপে পাওয়া যায়নি
   |
   = সাহায্য: বানান যাচাই করুন, অথবা এই লাইনের আগে `total` ঘোষণা করুন
```

```text
bhul[E0201]: ei scope-e `total` pawa jacche na
  --> main.prr:3:11
   |
 3 |     print(total)
   |           ^^^^^ ei scope-e pawa jayni
   |
   = shahajjo: banan jachai korun, othoba ei line-er age `total` ghoshona korun
```

Severity/label word table (proposed; needs native-speaker review before
freezing — that review is an acceptance item, §10):

| concept | en      | bn       | banglish |
|---------|---------|----------|----------|
| error   | error   | ত্রুটি   | bhul     |
| warning | warning | সতর্কতা  | sotorkota|
| note    | note    | নোট      | note     |
| help    | help    | সাহায্য  | shahajjo |
| internal| internal error | অভ্যন্তরীণ ত্রুটি | bhetorer bhul |

Open question for the user: whether Banglish severity should be `bhul`
or `error`, and whether Bangla `help` should be সাহায্য or পরামর্শ.
Record the ruling here; do not let three call sites drift.

### 4.3 Secondary labels

Secondary spans render with `-` underline (primary: `^`), each with its
own localized label, e.g. "first declared here" / "এখানে প্রথম ঘোষণা
করা হয়েছে" / "ekhane prothom ghoshona kora hoyeche". If primary and
secondary are on different lines/files, each gets its own snippet block
under one headline, primary first. A secondary span in another file
shows its own `--> path:line:col` header.

### 4.4 Help / suggestions

- Help text comes from the catalog like everything else (1:1:1).
- "Did you mean" suggestions name candidates verbatim (identifiers) or
  by concept id (keywords/types, localized). Suggestion ranking is out
  of scope; rendering must cap the list (proposed: 3) deterministically.
- No help may promise an auto-fix that does not exist.

## 5. Spans, carets, columns

Definitions (must match what editors/tools expect):

- `line`: 1-based. Lines split on `\n`; a `\r\n` pair is one line
  ending and `\r` is not part of the displayed line or column count.
- `col`: 1-based, counted in **Unicode scalar values** from line start
  to `start_byte`. (Bytes would punish Bangla identifiers; grapheme
  clusters are editor-dependent. Scalar count is the documented,
  testable choice — state it in `--help`/docs so tool authors know.)
- Caret placement is a *display* problem separate from `col`: the
  underline row aligns to terminal cells. Compute display width per
  scalar with a fixed table: combining marks (incl. Bangla vowel signs
  and virama U+09CD) = 0, East-Asian wide/fullwidth = 2, tab = advance
  to next multiple of 4 (and the source line is rendered with tabs
  expanded the same way), control/other = rendered as `�` or `\xNN`
  escape (width = its escape length), everything else = 1.
  Zero-width joiner/non-joiner = 0. This table is part of the spec;
  changing it changes golden files deliberately.
- Underline length = display width of the spanned text on that line,
  minimum 1 caret (empty span, EOF span, span of only combining marks).
- **Multi-line span:** render first and last lines with `^` under the
  covered part and a `...` elision row between if more than 2 lines;
  never dump an unbounded span. Cap rendered snippet lines per
  diagnostic (proposed: 6) with a localized "… N more lines" note.
- **Long lines:** if the source line exceeds terminal width (or 120
  cells when not a TTY), window it around the span with `...` markers
  on the cut side(s), keeping the full span visible when it fits;
  `col` in the header still reports the true column.
- **EOF / empty file:** span at EOF renders the last line (or an empty
  line 1 for an empty file) with one caret past the end.
- **Invalid UTF-8 in source:** the lexer owns reporting it (an `E0xxx`
  diagnostic); the renderer must still not crash or read out of bounds
  when a span covers invalid bytes — display them escaped (§6.3).
  Span validation: `start <= end <= file_len`, both on scalar
  boundaries for valid-UTF-8 files; a violating span from compiler
  internals is clamped for display and reported as `internal` in debug
  builds (never a panic in release).

## 6. Color / no-color

### 6.1 Selection

`--color=auto|always|never` (proposed flag; name to confirm with CLI
slice). Precedence, highest first:

1. `--color` flag.
2. `NO_COLOR` env present (any value, incl. empty) ⇒ never.
   (`FORCE_COLOR` present and non-`0` ⇒ always, but loses to `--color`
   and to `NO_COLOR` if both set — document this order.)
3. `TERM=dumb` ⇒ never.
4. `auto`: color iff stderr is a TTY.

Invalid `--color` value is a CLI error (localized, §7) listing valid
values — never silently treated as `auto`.

### 6.2 Palette and rules

- Color is decoration only: severity word, code, carets, and labels
  carry all meaning without it. Primary underline `^` vs secondary `-`
  must remain distinguishable in monochrome and for color-blind users.
- Proposed ANSI (SGR): error = bold red `1;31`, warning = bold yellow
  `1;33`, note/help label = bold cyan `1;36`, gutter/line numbers =
  dim `2`, primary carets+label match severity, secondary = dim/blue
  `34`. Every styled run ends with reset `0`; no style bleeds across
  lines or into the next diagnostic.
- Source text itself is never recolored (no syntax highlighting in
  diagnostics v1) so the snippet matches the file byte-for-byte apart
  from tab expansion / escaping / windowing in §5.

### 6.3 Sanitization (color and no-color alike)

Identifiers, paths, and source snippets are attacker-controlled text:
strip/escape C0/C1 controls and ESC so a crafted identifier or filename
cannot inject ANSI sequences, fake a diagnostic, or move the cursor.
Escaped form: `\xNN` for bytes, `\u{...}` for scalars, applied in
headlines, labels, notes, help, and snippet lines. Bidi controls
(U+202A–202E, U+2066–2069) are escaped too — they can visually reorder
a Bangla/English mixed line and misplace the apparent caret target.

## 7. Locale selection

Proposed flag `--lang=en|bn|banglish`. Precedence, highest first:

1. `--lang` flag.
2. `PIRBABA_LANG` env.
3. `LC_ALL`, then `LANG` env, mapped: `bn*` ⇒ `bn`; `en*`/`C`/`POSIX`
   ⇒ `en`; anything else ⇒ `en` (no guessing Banglish from OS locale —
   no standard locale names it).
4. Config file setting, if/when a config slice exists.
5. Default `en`.

Rules:

- Accepted values: `en`, `bn`, `banglish`, plus aliases `english`,
  `bangla`, and `bn-Latn` (→ `banglish`), case-insensitive, `_` treated
  as `-` (so `bn_BD.UTF-8` ⇒ `bn`, `en_US.UTF-8` ⇒ `en`). Encoding
  suffixes (`.UTF-8`) are ignored.
- An unrecognized `--lang`/`PIRBABA_LANG` value is an error, not a
  fallback: print (in English + Bangla + Banglish, since locale is
  exactly what's broken) the bad value and the valid list, exit
  non-zero, compile nothing. An unrecognized `LANG`/`LC_ALL` alone
  falls back to `en` silently (OS locales are not the user's Pirbaba
  choice).
- Locale affects diagnostics, `--help`, and `--explain` output only —
  never source parsing: all three keyword sets are always accepted in
  source regardless of `--lang` (Charter §1; parsing is locale-blind).
- `--explain <code>` prints the long explanation in the selected
  locale; explanations are catalog entries under the same 1:1:1 gate.
  Unknown code ⇒ localized error + non-zero exit.

## 8. Design sketch (bootstrap, assembly seed)

- Catalog as static data tables: per entry, three template pointers +
  placeholder descriptor (name/type list). Templates are length-prefixed
  UTF-8, not NUL-assumed. The parity gate (§3) runs over these tables
  in tests, and ideally at build time, so a missing locale cannot ship.
- Renderer is a pure function
  `render(diags, sources, locale, color_mode, term_width) -> bytes`:
  no globals, no locale reads inside; CLI/env resolution (§6.1, §7)
  happens once at startup and is passed in. This is what makes golden
  tests and the strip-ANSI property (§9) possible.
- Line index: built once per file (offsets of line starts), shared by
  all diagnostics in that file; rendering a diagnostic is
  O(snippet size), never O(file size) per diagnostic.
- No allocation proportional to span size or line length beyond the
  capped snippet (§5); output buffer grows geometrically with a hard
  sanity cap tied to `--max-errors`.
- In the assembly bootstrap this is table-walking + bounded copies;
  every copy length comes from the span/catalog, checked against the
  source length before use (§5 span validation). No `unsafe`-equivalent
  unchecked path in the renderer; if one is ever introduced it is
  marked and justified per Charter §3.

## 9. Tests (to write with the implementation; none exist yet)

Golden / unit:

1. **Triplet goldens:** each catalog code has one fixture source;
   expected stderr captured for `en`, `bn`, `banglish` × color on/off.
   The three locales must agree on code, path, line, col, caret row.
2. **Catalog parity:** script/test walks the catalog; fails on missing
   locale, empty template, placeholder name/type mismatch, duplicate
   or reused code.
3. **Strip-ANSI property:** for every golden, removing SGR sequences
   from the color version yields the no-color version byte-for-byte.
4. **Locale matrix:** flag > `PIRBABA_LANG` > `LC_ALL` > `LANG` >
   default; aliases; `bn_BD.UTF-8`; invalid flag/env ⇒ trilingual
   error + non-zero exit; invalid `LANG` ⇒ silent `en`.
5. **Color matrix:** flag > `NO_COLOR` > `FORCE_COLOR` > `TERM=dumb` >
   TTY detection (pty test); piped stderr ⇒ no ANSI in `auto`.
6. **Span edges:** empty file, EOF span, empty span, span of combining
   marks only, Bangla identifier before the span (col = scalars, caret
   = display cells), tab before/inside span, CRLF file, multi-line
   span (2 lines, 10 lines), 500-cell line windowing, secondary span
   in another file, span at file_len, invalid-UTF-8 bytes in span.
7. **Sanitization:** identifier/path/source containing ESC, `\r`,
   bidi controls, and `%`-style format bait render escaped, in all
   locales, color on and off.
8. **Ordering/dedup/cap:** shuffled emission ⇒ sorted output; duplicate
   suppressed; cap note counts suppressed correctly in each locale.
9. **Fuzz:** random bytes as source + random spans into the renderer:
   never crashes, never reads OOB, output always valid UTF-8, always
   terminates. (Memory-safety evidence, §11.)

## 10. Acceptance criteria

This slice is done only when all hold (none hold today):

- [ ] Catalog + renderer + `--lang`/`--color` implemented; every code
      in the then-current catalog renders in all three locales.
- [ ] Parity gate (§3) runs in the test suite and fails on a
      deliberately broken fixture (proven by a negative test).
- [ ] All §9 tests pass; goldens reviewed by a human for Bangla and
      Banglish quality (not just snapshot-accepted), severity-word
      table (§4.2) ruled on by the user.
- [ ] Strip-ANSI property holds for every golden.
- [ ] Locale/color precedence matrices (§6.1, §7) pass as table tests.
- [ ] No diagnostic path prints unlocalized prose: grep-able audit —
      every user-facing string comes from the catalog.
- [ ] Benchmarks in §11 run and reported with numbers, whatever they say.

## 11. Verification vs C / Rust / Go criteria

Charter claims are comparative; this slice must produce its slice of
the evidence, honestly, with no claim before numbers exist.

- **Fast as C (§2):** diagnostics are not the hot path of a successful
  compile, so the criterion is *overhead*, not beating gcc's renderer:
  (a) success-path compile time with diagnostics compiled in vs a
  stubbed-out renderer differs by < 1% (median of ≥ 30 runs, same
  inputs); (b) error-path throughput: a file producing 1,000 errors
  renders in time comparable to `gcc -O2` / `rustc` / `go build`
  reporting errors on an equivalent invalid file — report all four
  medians and the geomean ratio, even if Pirbaba loses. Equivalent
  invalid inputs must be shown, not asserted.
- **Memory-safe as Rust (§3):** fuzz test §9.9 clean over a stated
  run count; span validation (§5) unit-tested at boundaries; renderer
  contains no unchecked copy whose length derives from source/span
  without a bounds check — auditable by reading the (small) renderer.
  A crash on any fuzz input is a release blocker for this slice.
- **Compile fast as Go (§4):** the §11(a) overhead bound, plus catalog
  size reported (bytes per locale) so trilingual text cost is visible;
  locale selection must not load/parse the other two locales' text at
  startup beyond static table presence (no per-run catalog parsing).
- **Reporting:** numbers go in the commit/PR that implements this,
  with machine, inputs, and run counts. Until then: **unverified**.

## 12. Open questions (user rulings needed)

1. Severity words in Banglish/Bangla (§4.2 table) — `bhul` vs `error`?
2. Flag names: `--lang` / `--color` / `--max-errors` / `--explain`,
   and whether flags also get Bangla/Banglish spellings (Charter §1
   says every keyword/builtin; are CLI flags in that set?).
3. Default locale `en`, or should first-run default be `bn`?
4. Machine-readable diagnostics (`--error-format=json`): in v1 or later?
   If later, §2's model already carries everything it needs.
5. ASCII digits in all locales (§3) — confirm.
