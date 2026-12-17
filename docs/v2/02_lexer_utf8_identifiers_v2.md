# 02 — Lexer: UTF-8 and Bangla identifiers (v2)

Status: **specification only. Nothing in this document is implemented or
measured.** No lexer, table, benchmark, or test described here exists in this
repository yet. Every number below is either a proposed limit/gate to be
ratified, or a fact about Unicode code points that a test can re-derive.
There are no performance claims in this document.

Scope: how the lexer recognises, validates, normalises, limits, interns, and
compares identifiers in UTF-8 source, with first-class Bangla (Bengali
script), English, and Banglish (Roman Bangla). Keyword/builtin alias tables,
string literals, comments, and whitespace rules belong to their own slices;
this slice only fixes the points where identifiers touch them.

Charter anchors: trilingual 1:1:1, fast as C, memory-safe as Rust,
compile-time fast as Go, assembly bootstrap seed, accuracy over volume.

---

## 1. Decisions at a glance

| # | Decision | Rationale in one line |
|---|----------|-----------------------|
| D1 | Source files are UTF-8 only. Invalid UTF-8 is a hard error, never lossy-replaced. | Lossy replacement silently merges distinct names and hides corruption. |
| D2 | Identifier grammar follows Unicode UAX #31 `XID_Start` / `XID_Continue`, plus `_`, plus context-restricted ZWJ/ZWNJ (§3). | Proven grammar; covers Bangla vowel signs, virama, nukta without hand-listing letters. |
| D3 | Identifier identity is the **NFC** normalisation of the spelling. Equality and hashing use NFC bytes only. | Canonically equivalent Bangla spellings (e.g. ড় two ways) must be one name, not two. |
| D4 | **No** NFKC, no case folding, no transliteration. `data`, `ডেটা`, `deta` are three different user identifiers. | 1:1:1 applies to keywords/builtins/types, not to user names; folding creates collisions nobody wrote. |
| D5 | Limits, on the NFC form: ≤ 128 code points **and** ≤ 512 bytes; raw spelling ≤ 2048 bytes. Exceeding any limit is an error; never truncate. | Bounds memory/DoS without a byte limit that punishes 3-byte Bangla (§6). |
| D6 | ASCII identifiers take a zero-copy fast path and skip normalisation (ASCII is already NFC). | Compile-time parity with Go is won or lost on the common case. |
| D7 | Mixed-script and confusable identifiers are legal but lint-warned; bidi/format controls are errors. | Bangla+Latin names are legitimate; Trojan-Source controls are not. |
| D8 | Spans store byte offsets; diagnostics report line + grapheme column to humans, byte/code-point positions to machines. | Bytes are what the machine slices; graphemes are what the reader counts. |
| D9 | Staged delivery: bootstrap implements ASCII + Bengali block + Latin combining marks exactly; full XID/NFC is the spec target. Unsupported-script is a distinct error, never a silent mis-lex. | An assembly seed cannot honestly ship full Unicode tables on day one (§10). |

Open questions for the user are collected in §12. Until ratified, D1–D9 are
the implementable defaults.

## 2. Source encoding

1. A source file is a byte sequence that must be well-formed UTF-8
   (RFC 3629): no overlong encodings, no UTF-16 surrogates
   (U+D800–U+DFFF), nothing above U+10FFFF, no truncated sequences.
2. One optional BOM (U+FEFF, bytes `EF BB BF`) at offset 0 is stripped.
   U+FEFF anywhere else is an error (`E_ID_FORMAT_CONTROL` inside an
   identifier; the whitespace slice decides its error elsewhere, but it is
   never silently skipped mid-file).
3. Invalid UTF-8 anywhere in the file — code, comment, or string — is
   `E_SRC_INVALID_UTF8` pointing at the first invalid byte. The lexer does
   not substitute U+FFFD and continue as if nothing happened; it may
   resynchronise at the next ASCII newline purely to report further errors,
   but the compilation fails.
4. No encoding declaration, no UTF-16/32 input, no locale dependence. The
   same bytes lex identically on every machine. (A future `pirbaba fmt`/import
   tool may transcode; the compiler does not.)

Why strict: identifier equality (§5) is defined on decoded code points.
Accepting two encodings, or repairing invalid bytes, makes equality depend
on the repair heuristic. Rust and Go both treat source as UTF-8; C leaves it
to the implementation, which is exactly the ambiguity Pirbaba must not copy.

## 3. Identifier grammar

```ebnf
identifier       = ident_start , { ident_continue } ;
ident_start      = xid_start | "_" ;
ident_continue   = xid_continue | "_" | joiner ;
joiner           = (* U+200C ZWNJ or U+200D ZWJ, only under §3.2 *) ;
xid_start        = (* Unicode property XID_Start, pinned version §9 *) ;
xid_continue     = (* Unicode property XID_Continue, pinned version §9 *) ;
```

### 3.1 What this admits and rejects

- **Bangla letters and signs.** Bengali letters are `Lo` (XID_Start);
  vowel signs (া ি ী ু ূ ৃ ে ৈ ো ৌ, category `Mc`), virama ্ (U+09CD, `Mn`),
  nukta ় (U+09BC, `Mn`), candrabindu ঁ (U+0981), anusvara ং (U+0982),
  visarga ঃ (U+0983) are XID_Continue. So `সংখ্যা১`
  (U+09B8 U+0982 U+0996 U+09CD U+09AF U+09BE U+09E7), `ক্ষ`
  (U+0995 U+09CD U+09B7), `ডেটা` (U+09A1 U+09C7 U+099F U+09BE) are single
  identifiers. The lexer is not a spellchecker: orthographically odd but
  grammatically valid sequences (e.g. trailing virama `ক্`, U+0995 U+09CD)
  lex fine; a style lint may flag them later.
- **Digits continue, never start.** ASCII `0-9` and Bengali `০-৯`
  (U+09E6–U+09EF, `Nd`) are XID_Continue only. `x১` and `সংখ্যা১` are
  identifiers; `১x` begins with a digit and is lexed as a number followed
  by junk, producing a number/identifier-adjacency error from the number
  slice — it must never be silently accepted as an identifier.
- **Underscore** `_` (U+005F) may start and continue. A lone `_` is an
  identifier at the lexer level; whether the language treats it as a
  wildcard/discard is a grammar-slice decision, not a lexer one.
- **Combining marks cannot start.** `াক` (U+09BE …) or a leading virama
  (U+09CD …) is `E_ID_INVALID_START`, with a hint that a vowel sign/virama
  needs a preceding letter. This is the single most likely Bangla typing
  error and deserves a specific message, not "unexpected character".
- **Emoji, symbols, punctuation, private-use, unassigned** code points are
  not XID and cannot appear in identifiers in v2. (Some languages allow
  emoji identifiers; Pirbaba trades that novelty for small tables and
  unambiguous diagnostics. Revisit only by explicit user ruling.)
- **Other format controls** (`Cf` except §3.2), including bidi embeddings/
  overrides/isolates U+202A–U+202E and U+2066–U+2069, are
  `E_ID_FORMAT_CONTROL` — a hard error, following the Trojan Source
  lesson. This applies inside identifiers; the same controls in comments
  and strings are for those slices, but the default recommendation is
  error there too.
- **Non-ASCII whitespace** (NBSP U+00A0, etc.) is neither whitespace nor
  identifier start in the bootstrap: it is an error with a hint, never a
  silent separator. ASCII space/tab/CR/LF handling belongs to the
  whitespace slice; this slice only forbids the ambiguous middle ground.

### 3.2 ZWJ / ZWNJ (U+200D / U+200C)

Bangla conjunct control sometimes needs these: e.g. র্‌য written
U+09B0 U+09CD U+200C U+09AF uses ZWNJ to prevent the র্য conjunct.
UAX #31 permits ZWJ/ZWNJ in identifiers only in specific contexts. Pirbaba
rule, deliberately narrower and checkable in one pass:

- ZWNJ/ZWJ may appear only **immediately after a virama-like linker**
  (bootstrap: U+09CD; full Unicode: general category `Mn` with
  Indic_Syllabic_Category = Virama) **and** must be followed by an
  XID_Start code point.
- It may not start or end an identifier, and two joiners may not be
  adjacent.
- A joiner is part of identity: `র্য` (U+09B0 U+09CD U+09AF) and
  র্‌য (with U+200C inserted) are **different** identifiers (§5), because
  they render differently and stripping joiners changes names in other
  scripts. A confusable lint (§7) may warn when both exist in one scope.

### 3.3 Keywords are not identifiers

After NFC normalisation, if the spelling equals any keyword/builtin/type
alias in **any** of the three languages (English, Bangla script, Banglish),
the token is that keyword, and using it as a user name is
`E_ID_RESERVED`. The alias table itself is owned by the keyword slice; the
lexer contract is only: (a) lookup happens on the NFC form, so a decomposed
spelling of a Bangla keyword is still the keyword; (b) lookup is exact —
no case folding, so capitalising a Banglish keyword makes it an ordinary
identifier unless the keyword slice says otherwise; (c) all three aliases
produce the identical token kind, which is where 1:1:1 equality lives.

## 4. Normalisation: NFC, and why not the alternatives

Identity is NFC (canonical decomposition followed by canonical composition,
including canonical reordering of combining marks). The original spelling is
retained in the span for diagnostics and source-faithful tooling; it is not
part of identity.

Bangla cases that force this decision — each pair is the same visible name
typed two ways, and must be one identifier:

| Spelling A | Spelling B | NFC result |
|---|---|---|
| ড় as U+09DC | ড + ় as U+09A1 U+09BC | U+09A1 U+09BC (U+09DC is a composition exclusion; NFC decomposes it) |
| য় as U+09DF | য + ় as U+09AF U+09BC | U+09AF U+09BC (same exclusion) |
| কো as U+0995 U+09CB | ক + ে + া as U+0995 U+09C7 U+09BE | U+0995 U+09CB (composition applies) |
| কৌ as U+0995 U+09CC | U+0995 U+09C7 U+09D7 | U+0995 U+09CC |
| café as …U+00E9 | cafe + U+0301 | …U+00E9 |

Note the asymmetry: NFC sometimes composes (কো) and sometimes decomposes
(ড়). "Normalise" therefore cannot be implemented as "compose everything";
it needs real canonical decomposition/composition data for the supported
ranges, and tests must pin both directions (§11).

Alternatives considered and rejected:

- **No normalisation** (Go's model; fastest, smallest): ড় typed two ways
  becomes two variables that look identical in every editor. For a language
  whose headline feature is Bangla, this is a correctness bug wearing a
  performance costume. Rejected.
- **NFKC** (Python's identifier model): additionally folds compatibility
  characters — fullwidth `ｄａｔａ` (U+FF44 U+FF41 U+FF54 U+FF41) would
  become `data`, superscripts, ligatures, circled digits fold too. That
  creates collisions between spellings a reader sees as different, and
  surprises in security review. Pirbaba keeps `ｄａｔａ` and `data`
  distinct. Rejected.
- **Case folding / transliteration folding**: `Data` ≠ `data`;
  `data` ≠ `deta` ≠ `ডেটা`. Folding would also need a Banglish
  transliteration table that does not exist as a standard. Rejected (§5).
- **Reject non-NFC input instead of normalising**: pushes editor/keyboard
  differences onto the user as errors. Normalising silently, with an
  optional `--lint=non-nfc-spelling` note showing the canonical form, is
  friendlier and equally deterministic. Rejected as the default.

Performance shape (design, not measurement): pure-ASCII identifiers are
already NFC — no scan beyond classification, no copy. Non-ASCII identifiers
get an NFC quick-check during the classification pass; only a spelling that
is not already NFC allocates a normalisation buffer. The common Bangla
spelling from a normal keyboard is already NFC, so the expected path is
validate-and-intern, not rewrite.

## 5. Equality across scripts

**Definition.** Two identifier occurrences denote the same name iff their
NFC byte sequences are identical. Hashing is over the NFC bytes. Nothing
else — script, language, pronunciation, meaning, original spelling — enters
into it.

Consequences, all intentional and all testable:

| Pair | Equal? | Why |
|---|---|---|
| `data` / `ডেটা` / `deta` | No, three names | User identifiers are never translated or transliterated. Only keywords/builtins/types have 1:1:1 aliases (§3.3). A program may use all three at once; the mixed-script lint (§7) may comment, the compiler must not merge them. |
| `Data` / `data` | No | Case-sensitive; Bangla has no case, Latin/Banglish case is meaningful spelling. |
| `x1` (U+0078 U+0031) / `x১` (U+0078 U+09E7) | No | ASCII and Bengali digits are different code points. Confusable lint may warn if both are in scope. |
| `a_b` / `a` + ZWNJ + `b` | No | Joiners are identity (§3.2); also the latter fails §3.2 context anyway (no preceding virama). |
| Latin `a` (U+0061) / Cyrillic `а` (U+0430) | No | Homographs stay distinct; §7 lint is the defence, not merging. |
| Same Bengali-script name intended as Assamese vs Bangla | Yes | They share code points; the lexer cannot and must not guess the human language. |
| ড় U+09DC / U+09A1 U+09BC | Yes | NFC identity (§4). |

This is the load-bearing distinction of the whole trilingual design:
**the language's own vocabulary is trilingual; the user's vocabulary is
theirs.** Merging user names across scripts would make `data` and `ডেটা`
collide in a program that deliberately uses both, and would require a
transliteration oracle that cannot be made 1:1:1 honestly.

Symbol mangling (later slice) must be an injective encoding of the NFC
bytes into linker-safe ASCII, so distinct names above never collide in an
object file, and the same name always mangles identically regardless of
which equivalent spelling was typed. Hex-style expansion (up to 3× for
3-byte Bangla) interacts with the §6 byte limit; the mangling slice must
state its worst-case symbol length from the 512-byte cap, not discover it.

## 6. Limits: bytes vs code points

Three caps, each with a different job. All are hard errors
(`E_ID_TOO_LONG`), reported with the actual counts; the lexer never
truncates (truncation manufactures collisions between long names sharing a
prefix — the worst failure mode a limit can have).

| Cap | Value | Applies to | Job |
|---|---|---|---|
| Raw length | ≤ 2048 bytes | spelling as written | Bounds the normalisation buffer before any allocation; a single token cannot force unbounded work. Generous enough that any spelling whose NFC form fits the caps below also fits raw (worst canonical contraction is ~3×, e.g. jamo sequences; 2048 > 3 × 512). |
| Code points | ≤ 128 | NFC form | The human-facing limit: "a name is at most 128 characters", equal for every script. |
| Bytes | ≤ 512 | NFC form | The machine-facing limit: bounds interned storage, mangled symbols, debug info. 512 = 128 × 4, so it never bites before the code-point cap for valid UTF-8 — it exists as a checked invariant for the layers below, not as a second user-visible hurdle. |

Why not a single byte limit (the C tradition)? A 255-byte cap would allow
255 ASCII characters but only 85 three-byte Bangla letters — the headline
script would get one-third of the name space. Why not code points alone?
Because every downstream consumer (interner, mangler, object format, debug
info) budgets bytes; stating the byte invariant at the lexer lets those
layers check once instead of re-deriving it. Grapheme-cluster counting was
considered for the human limit (ক্ষ is 3 code points, 1 grapheme) and
rejected for v2: it needs UAX #29 segmentation tables in the bootstrap,
and a cluster can hide an unbounded combining-mark stack, so byte/code-point
caps would still be needed underneath. Known inequity, accepted and
documented: decomposed-by-NFC forms count their parts, so ড় counts as
2 code points (U+09A1 U+09BC) and 64 repetitions of ড় hit the cap where
128 repetitions of ড do not. 64 is still far beyond any real name; if the
user wants grapheme counting, §12 lists it as a ruling, not a silent change.

Boundary behaviour is exact: 128 NFC code points passes, 129 fails, in
every script; the error states both counts and both caps in all three
languages (§8). Limits apply to identifiers only — string literals and
comments have their own (much larger or no) limits in their slices.

## 7. Mixed script and confusables (lint, not law)

- An identifier containing letters from more than one specific Unicode
  script (Script property; `Common`/`Inherited` do not count, and by
  Pirbaba lint rule neither do underscore, combining marks, or digits of
  either set — so `সংখ্যা১` and `data১` do not warn) is legal and produces
  `W_ID_MIXED_SCRIPT` under the default lint level. `dataডেটা` compiles;
  the warning exists because mixed names are usually a paste accident.
  English and Banglish are both Latin script and never trigger this.
- Two distinct identifiers in the same scope that are confusable produce
  `W_ID_CONFUSABLE` naming both declarations. "Confusable" is defined as:
  equal UTS #39 skeletons, **or** equal after additionally folding decimal
  digits to their numeric value (so `x1` vs `x১` warns — UTS #39 alone
  does not fold digit sets) and removing ZWJ/ZWNJ (so র্য vs র্‌য warns).
  Latin/Cyrillic homographs are caught by the skeleton proper. This is a
  scope-level check, not a lexer check; the lexer only guarantees the
  NFC identity that makes the comparison well-defined.
- Both warnings are suppressible per-file/per-name by the lint mechanism
  (owned elsewhere). Neither ever changes equality, code generation, or
  whether compilation succeeds. Making them errors was rejected: legitimate
  Bangla+Latin names exist, and a language for Bangla speakers must not
  treat Bangla as suspicious.

## 8. Diagnostics (trilingual, 1:1:1)

Every error/warning in this slice ships in English, Bangla script, and
Banglish, selected by the same locale mechanism as all diagnostics, with
identical placeholders. Draft templates (wording to be reviewed by the
user; codes and placeholders are the contract):

| Code | English | Bangla | Banglish |
|---|---|---|---|
| `E_SRC_INVALID_UTF8` | invalid UTF-8 byte 0x{byte} at offset {offset} | অফসেট {offset}-এ অবৈধ UTF-8 বাইট 0x{byte} | offset {offset}-e oboidho UTF-8 byte 0x{byte} |
| `E_ID_INVALID_START` | identifier cannot start with {char} (U+{cp}); a vowel sign or virama needs a letter before it | শনাক্তকারী {char} (U+{cp}) দিয়ে শুরু হতে পারে না; স্বরচিহ্ন বা হসন্তের আগে অক্ষর লাগবে | shonaktokari {char} (U+{cp}) diye shuru hote pare na; shorochinho ba hoshonter age okkhor lagbe |
| `E_ID_INVALID_CONTINUE` | {char} (U+{cp}) cannot appear in an identifier | {char} (U+{cp}) শনাক্তকারীর মধ্যে থাকতে পারে না | {char} (U+{cp}) shonaktokarir moddhe thakte pare na |
| `E_ID_FORMAT_CONTROL` | invisible format/bidi control U+{cp} is not allowed in an identifier | শনাক্তকারীতে অদৃশ্য ফরম্যাট/বিডি নিয়ন্ত্রণ U+{cp} চলবে না | shonaktokarite odrissho format/bidi niyontron U+{cp} cholbe na |
| `E_ID_TOO_LONG` | identifier is {cps} code points / {bytes} bytes; limit is 128 code points / 512 bytes | শনাক্তকারী {cps} কোড পয়েন্ট / {bytes} বাইট; সীমা 128 কোড পয়েন্ট / 512 বাইট | shonaktokari {cps} code point / {bytes} byte; shima 128 code point / 512 byte |
| `E_ID_RESERVED` | {name} is a reserved word and cannot be used as a name | {name} একটি সংরক্ষিত শব্দ, নাম হিসেবে ব্যবহার করা যাবে না | {name} ekti shongrokkhito shobdo, nam hishebe bebohar kora jabe na |
| `E_ID_UNSUPPORTED_SCRIPT` | identifiers in this script are not supported yet by the bootstrap compiler (U+{cp}) | বুটস্ট্র্যাপ কম্পাইলারে এই লিপির শনাক্তকারী এখনো সমর্থিত নয় (U+{cp}) | bootstrap compiler-e ei lipir shonaktokari ekhono shomorthito noy (U+{cp}) |
| `W_ID_MIXED_SCRIPT` | identifier {name} mixes scripts | শনাক্তকারী {name}-এ একাধিক লিপি মিশে আছে | shonaktokari {name}-e ekadhik lipi mishe ache |
| `W_ID_CONFUSABLE` | {name} looks identical to {other} declared at {span} | {name} দেখতে {other}-এর মতো, যা {span}-এ ঘোষিত | {name} dekhte {other}-er moto, ja {span}-e ghoshito |

Span rendering: byte offset is the stored truth. Human diagnostics show
1-based line and 1-based **grapheme-cluster** column, and underline the
span by graphemes (combining marks and virama conjuncts underline as part
of their cluster; a terminal that cannot render the cluster still gets a
correct caret position). Machine-readable diagnostics (`--error-format=json`
or equivalent, owned elsewhere) additionally carry byte offset/length and
code-point column. The three column notions must never be conflated in
code or tests: for `ক্ষx`, `x` is at byte offset 9, code-point column 4,
grapheme column 2.

## 9. Lexer design

### 9.1 Pipeline

```text
bytes ──► classify/decode ──► validate grammar ──► NFC quick-check
      ──► (normalise only if needed) ──► keyword lookup ──► intern ──► token
```

Token carries: kind, interned-name id (for identifiers), byte span of the
original spelling. The interned entry stores the NFC bytes once; repeated
occurrences cost a hash lookup, not a copy.

### 9.2 Classification and decoding

- **ASCII fast path.** A 128-entry table classifies bytes < 0x80 as
  start/continue/other. Scanning an ASCII identifier is a table-driven
  loop (SWAR/SIMD widening is an optimisation to be measured, not assumed);
  no UTF-8 decoding, no normalisation, slice is already the NFC form.
- **Non-ASCII path.** On a byte ≥ 0x80, decode one code point with a
  table-driven UTF-8 validator (DFA-style, rejecting overlongs/surrogates/
  out-of-range in the same pass — validation and decoding are one step,
  never decode-then-trust). Then classify: bootstrap checks the Bengali
  block (U+0980–U+09FF) via a 128-entry table and Latin combining marks
  via a small range list; the full-Unicode stage uses generated two-stage
  tables or sorted range lists with binary search for XID_Start/XID_Continue.
  Which structure wins is a measurement (§10), not a guess.
- **Pinned Unicode version.** One version is chosen, recorded in
  `pirbaba --version` output and in the generated-table header with the
  source-data hash. Upgrading Unicode can change which code points are
  identifiers, so it is a spec change with regenerated test vectors,
  never a silent dependency bump.
- **Tables are generated, checked in, and reviewed as data.** A host-side
  generator (not part of the shipped compiler) produces them from the
  pinned Unicode data; the assembly bootstrap includes the generated
  tables. Hand-edited table entries are forbidden — a wrong bit in a
  hand-edited table is an unreviewable bug.

### 9.3 Interning and hashing

- Open-addressing hash table keyed by NFC bytes; hash is a fast
  non-cryptographic function over the bytes (exact algorithm chosen by
  measurement; it must be deterministic across runs so builds are
  reproducible, and no output ordering may depend on hash iteration order).
- Equality on probe is full byte comparison of NFC forms — hash equality
  alone never implies name equality.
- Length arithmetic (raw cap, NFC caps, span end = start + length) is
  checked; overflow is an error path, not wraparound. In the assembly
  bootstrap this means explicit carry/bounds checks at each addition that
  sizes a buffer or a slice.

### 9.4 Safety invariants (Rust-parity, stated for an asm implementation)

The identifier type (interned entry) may only be constructed by the lexer,
and construction proves: valid UTF-8, NFC, grammar-valid, within caps.
Downstream code trusts the invariant instead of re-validating. Every slice
the lexer produces lies on code-point boundaries; every table index is
bounds-checked or proven in-range by the decode step (e.g. Bengali-block
index = cp − 0x0980 after checking 0x0980 ≤ cp ≤ 0x09FF). Any future
`unsafe`-equivalent shortcut in the self-hosted compiler must carry a
written proof obligation at the site, per charter. Fuzzing (§11) is the
evidence, not the intention.

## 10. Verification against the three charter benchmarks

Nothing here is measured yet. This section defines what will be measured,
how, and what would count as passing, so that the first implementation
cannot grade its own homework. Proposed gates need user ratification (§12);
until then, results are reported as numbers without a pass/fail claim.

### 10.1 Fast as C (runtime)

Identifier lexing should be **runtime-neutral**: the same program written
with English, Bangla, and Banglish names must generate identical code
except for symbol names/debug info. Verification: compile three
name-only-differing variants of each benchmark program, diff the generated
assembly modulo symbols, and run the charter's gcc -O2 geomean comparison
on the English variant. Any runtime delta attributable to identifier
script is a bug in mangling/codegen, not an accepted cost. No separate
"Bangla runtime" number is meaningful, and none will be reported.

### 10.2 Compile fast as Go

- Corpora (generated deterministically, checked-in generator + seed):
  (a) ASCII-heavy, (b) Bangla-heavy, (c) mixed trilingual, (d) many
  distinct long identifiers (interner stress), (e) few identifiers repeated
  heavily (lookup stress), (f) adversarial: invalid UTF-8, near-cap
  lengths, decomposed spellings forcing normalisation.
- Metrics per corpus: lexer throughput (MB/s), whole-compile wall time
  (cold and warm), peak RSS, compiler binary size contribution of Unicode
  tables. Compared against Go compiling an equivalent program (same
  structure, Go-legal names) on the same machine, same session.
- Proposed gate (unratified): whole-compile geomean ≤ Go's on corpora
  (a)–(c) at the self-hosting milestone; bootstrap reports numbers only.
  Lexer-only microbenchmarks are diagnostic, never the headline claim,
  because Go exposes no directly comparable lexer entry point.
- The ASCII fast path (§9.2) is the main risk control: if (a) is slow,
  nothing else matters; if (b) is slow, profile decode vs classify vs
  intern before optimising any of them.

### 10.3 Memory-safe as Rust

- Property/fuzz suite (§11): arbitrary byte strings into the lexer must
  produce tokens or diagnostics, never a crash, hang, out-of-bounds read,
  or non-termination; every emitted span must lie on code-point boundaries
  and within the input.
- Differential testing against a reference Unicode implementation
  (test-only oracle, e.g. Python `unicodedata` at the pinned version):
  classification and NFC results must match on every code point in the
  supported ranges, exhaustively — the ranges are small enough that
  sampling is inexcusable in the bootstrap stage.
- No `unsafe` without a site-local proof (§9.4); the fuzz corpus is
  retained as regression tests.

### 10.4 Staging (bootstrap honesty)

Stage 1 (assembly seed): ASCII + Bengali block + Latin-1/combining marks,
with NFC exact for those ranges (verified exhaustively against the oracle,
§10.3). A valid identifier in another script yields
`E_ID_UNSUPPORTED_SCRIPT` — a clear "not yet", distinct from "invalid" —
so programs are never silently mis-lexed. Known stage-1 limitation: without
full XID tables the bootstrap cannot always distinguish "valid identifier
character in an unsupported script" from "never valid anywhere" (e.g.
emoji); both may report `E_ID_UNSUPPORTED_SCRIPT` in stage 1, and the
precise `E_ID_INVALID_*` distinction is a stage-2 requirement. A coarse
generated XID range list could close this in stage 1 if its measured size
is acceptable — a measurement decision, not an assumption. Stage 2 (self-hosting):
full XID + full NFC from generated tables. The invariant across stages:
**any identifier accepted in stage 1 keeps the identical NFC identity in
stage 2.** If a stage-1 shortcut would break that, the shortcut is wrong,
however convenient.

## 11. Acceptance tests

Test inputs involving normalisation or joiners must be constructed from
explicit code-point/byte escapes in the test source, never from literal
glyphs alone — editors and filesystems may normalise literals and silently
destroy the test. Each test asserts token kind, interned identity
(same/different), span bytes, and diagnostic code where applicable.

### Valid identifiers

- AT-01 `data`, `deta`, `ডেটা` (U+09A1 U+09C7 U+099F U+09BE),
  `সংখ্যা১` (§3.1), `ক্ষ`, `_x`, `x_y`, `_`, `x১`, `x1`, `ক্` each lex as
  one identifier token with the exact byte span.
- AT-02 র্‌য (U+09B0 U+09CD U+200C U+09AF) and the ZWJ variant
  (U+200D) lex as one identifier each.
- AT-03 Mixed `dataডেটা` lexes as one identifier and emits
  `W_ID_MIXED_SCRIPT`; compilation succeeds.

### Equality / distinctness (the §5 table, executable)

- AT-04 U+09DC and U+09A1 U+09BC intern to the **same** id; likewise
  U+09DF vs U+09AF U+09BC; U+0995 U+09CB vs U+0995 U+09C7 U+09BE;
  `café` composed vs decomposed.
- AT-05 `data` / `ডেটা` / `deta`, `Data` / `data`, `x1` / `x১`,
  `ｄａｔａ` / `data`, র্য / র্‌য, Latin-`a` name / Cyrillic-`а` name
  intern to **different** ids (stage-2 for the fullwidth and Cyrillic
  cases; stage 1 reports `E_ID_UNSUPPORTED_SCRIPT` for those spellings).
- AT-06 Hash/equality coherence: every AT-04 pair hashes equal; no AT-05
  pair is merged by hash collision handling (forced-collision test with a
  degenerate test hash).
- AT-07 A Bangla keyword spelled decomposed is still the keyword token;
  the same spelling used as a declaration name yields `E_ID_RESERVED`
  (keyword fixture supplied by the keyword slice).

### Invalid input

- AT-08 Leading vowel sign U+09BE and leading virama U+09CD:
  `E_ID_INVALID_START`, correct span, no identifier token. Leading
  Bengali digit U+09E7 followed by a letter: number token plus the
  number slice's adjacency error, never an identifier.
- AT-09 Emoji, NBSP, private-use U+E000, unassigned code point inside a
  name: `E_ID_INVALID_CONTINUE`/`E_ID_INVALID_START` as appropriate
  (stage 2; stage 1 may report `E_ID_UNSUPPORTED_SCRIPT`, §10.4).
- AT-10 Bidi override U+202E and isolate U+2066 inside a name:
  `E_ID_FORMAT_CONTROL`. ZWNJ at start, at end, doubled, or not after a
  virama: error. U+FEFF mid-file: error; at offset 0: stripped.
- AT-11 Invalid UTF-8 vectors: overlong `C0 AF`, surrogate `ED A0 80`,
  truncated `E0 A6`, lone continuation `A6`, `F5 …` out-of-range:
  `E_SRC_INVALID_UTF8` at the first bad byte; compilation fails; no
  U+FFFD name is interned.

### Limits (exact boundaries)

- AT-12 128 ASCII letters pass; 129 fail with `E_ID_TOO_LONG` stating
  129/129. 128 Bengali letters (384 bytes) pass; 129 fail.
- AT-13 64× ড় (NFC: 128 code points) passes; 65× fails — pinning the
  documented §6 inequity so it cannot drift unnoticed.
- AT-14 Raw spelling over 2048 bytes fails with `E_ID_TOO_LONG` before
  normalisation is attempted. Conversely, a spelling whose raw bytes
  exceed its NFC bytes but whose NFC form fits the caps passes: 64× কো
  written decomposed (U+0995 U+09C7 U+09BE each; 576 raw bytes) normalises
  to 128 code points / 384 bytes and is accepted — the caps judge the
  NFC form, not the typing. (A raw spelling near 2048 bytes cannot
  normalise within the caps — worst canonical contraction is ~3× — so
  the raw cap is a safety bound, never the binding constraint on a
  would-be-valid name.)
- AT-15 No truncation: two names differing only after code point 128 are
  both errors, never one merged name.

### Diagnostics and spans

- AT-16 For `ক্ষx`, the span/column triple for `x` is byte 9,
  code-point column 4, grapheme column 2 (§8), in both human and JSON
  diagnostics, in all three languages with identical numbers.
- AT-17 Every diagnostic code in §8 renders in English, Bangla, and
  Banglish with the same placeholders substituted; missing translation is
  a test failure, not a fallback to English.

### Properties and fuzz

- AT-18 NFC idempotence and identity stability: for every accepted test
  identifier, re-lexing its NFC form yields the same interned id.
- AT-19 Exhaustive oracle diff (§10.3) over U+0000–U+024F, U+0300–U+036F,
  U+0980–U+09FF, U+200C–U+200D: classification and NFC match the pinned
  reference exactly.
- AT-20 Fuzz: ≥ 1e6 arbitrary byte strings (seeded, corpus retained) —
  no crash/hang; spans in-bounds and on code-point boundaries; ASCII
  fast path and forced slow path agree token-for-token on ASCII inputs.
- AT-21 Stage invariance (§10.4): the stage-1 acceptance corpus re-run
  under stage 2 produces identical interned identities.

### Performance evidence (reported, not asserted)

- AT-22 Corpora §10.2 (a)–(f) generated from the checked-in seed; lexer
  MB/s, compile wall time vs Go, peak RSS, and table size recorded in the
  bench report with machine and versions. Absence of the report = the
  slice is not done, whatever the code looks like.
- AT-23 Runtime neutrality (§10.1): assembly diff modulo symbols across
  English/Bangla/Banglish name variants is empty; gcc -O2 geomean
  reported by the charter benchmark, unchanged by identifier script.

## 12. Open questions for the user

1. Ratify the caps (128 code points / 512 bytes / 2048 raw), or prefer
   grapheme-cluster counting despite the extra tables (§6)?
2. Ratify NFC identity (D3) knowing ড় counts as 2 code points after
   normalisation, or prefer rejecting non-NFC spellings?
3. Mixed-script/confusable warnings on by default (§7), or opt-in?
4. Emoji identifiers: permanently out (D2/§3.1), or a future ruling?
5. Proposed compile-time gate vs Go (§10.2): report-only for bootstrap,
   ≤ Go geomean at self-hosting — acceptable?
6. Bangla/Banglish diagnostic wording in §8 needs a native-speaker review
   pass before it ships; codes/placeholders are fixed regardless.

## 13. Non-goals

String/comment contents and escapes; number literal grammar (including
Bengali digits in numbers); keyword/builtin alias lists; name resolution,
scoping, and shadowing; mangling scheme details; formatter behaviour
(which spelling it prints — recommendation: NFC, but that is the
formatter's slice); identifier renaming/refactoring tools.
