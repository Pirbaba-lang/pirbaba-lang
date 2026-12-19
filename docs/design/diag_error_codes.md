# 62 — Stable Error-Code Catalog, `explain`, Trilingual Explanations (v2)

Status: **specification only — UNIMPLEMENTED.** The repository is at bootstrap
restart: there is no compiler, no catalog file, no `explain` command, and no
test suite yet. Nothing in this document is a claim that any of it works.
Per `CHARTER.md`: trilingual 1:1:1 (English = Bangla script = Banglish, no
subset), fast as C, memory-safe as Rust, compile-fast as Go — each measured,
never asserted without numbers.

## 1. Purpose

Every diagnostic Pirbaba ever prints carries a **stable code** that a learner
can look up offline, in any of the three languages, and get the same full
explanation:

```text
$ pirbaba explain PB0401            # English
$ pirbaba বোঝাও PB0401              # Bangla script (alias, same command)
$ pirbaba bojhao PB0401             # Banglish (alias, same command)
$ pirbaba explain PB0401 --lang all # all three, fixed order en/bn/banglish
```

This serves the charter directly: a diagnostic is not translated as an
afterthought; the catalog entry *is* trilingual or it does not ship.

## 2. Code format and allocation ranges

Canonical form: `PB` + exactly four decimal digits, zero-padded (`PB0401`).
Input to `explain` is forgiving (case-insensitive, optional `PB-`/`PB`
prefix, unpadded digits accepted: `pb401`, `401`); output is always
canonical. Severity is a field of the entry, not encoded in the prefix, so a
code never changes spelling if its severity is ever revised.

| Range | Category |
|---|---|
| PB0001–PB0099 | Lexer: encoding, characters, literals, comments |
| PB0100–PB0199 | Parser: syntax |
| PB0200–PB0299 | Name resolution, modules, imports, visibility |
| PB0300–PB0399 | Types: checking, inference, generics, traits/interfaces |
| PB0400–PB0499 | Ownership, move, borrow, lifetimes |
| PB0500–PB0599 | Mutability, initialization, control flow, exhaustiveness |
| PB0600–PB0699 | Constants, compile-time evaluation, literal range |
| PB0700–PB0799 | `unsafe`, FFI, ABI |
| PB0800–PB0899 | Concurrency: data races, send/share rules |
| PB0900–PB0999 | Attributes, macros/metaprogramming, standard-library misuse |
| PB1000–PB1099 | Code generation, linking |
| PB1100–PB1199 | Toolchain: CLI usage, config, package/build files, I/O |
| PB9000–PB9099 | Internal compiler errors (ICE) — always a Pirbaba bug |

Ranges are allocation guides, not semantics: a code's meaning is its catalog
entry, never inferred from its number. If a range fills, allocate from a new
block (PB1200+) and record it here; never squeeze a code into a wrong range
just to keep numbers pretty, and never renumber to make room (§4).

## 3. Catalog entry: single source of truth

One human-edited source file (proposed: `diagnostics/catalog.toml`, created
when the compiler exists — not before) generates all compiler tables and
`explain` data. No diagnostic string may exist anywhere else: the compiler
refers to codes, never to ad-hoc message literals (§7, test T6).

Each entry has exactly these fields:

| Field | Rule |
|---|---|
| `code` | `PB####`, unique, immutable (§4) |
| `slug` | Stable kebab-case English identifier (e.g. `use-after-move`), unique, immutable; used in tests and URLs, never shown as a substitute for translation |
| `category` | One of the §2 ranges' categories |
| `severity` | `error` \| `warning` \| `note`; changing it is a breaking change (§4) |
| `status` | `active` \| `deprecated` \| `retired` (§4) |
| `since` | First release containing the code |
| `title` | `{en, bn, banglish}` — one short line each |
| `summary` | `{en, bn, banglish}` — 1–2 plain sentences: what happened |
| `explanation` | `{en, bn, banglish}` — why it is an error, in words a 10-year-old can follow; every technical term defined on first use or in the glossary (§6) |
| `example_bad` | Minimal `.prr` snippet that triggers exactly this code |
| `example_good` | The corrected snippet; must compile clean |
| `fix` | `{en, bn, banglish}` — concrete steps to fix it |
| `message_template` | `{en, bn, banglish}` — the one-line diagnostic as printed at the error site, with typed placeholders (e.g. `{name}`, `{expected}`, `{found}`) |
| `related` | List of other codes; every target must exist |
| `replaced_by` | Required iff `deprecated`/`retired` by supersession; must exist, acyclic |
| `history` | Append-only notes: wording clarifications, severity changes |

Rules that make 1:1:1 real rather than decorative:

- **No silent fallback.** A missing or empty `bn`/`banglish` field fails
  catalog validation and therefore the build. Falling back to English at
  runtime is forbidden; if it can happen, it is a bug with its own ICE code.
- **Same information, natural grammar.** Translations carry identical facts,
  examples, and fix steps; they are not word-for-word calques. Placeholder
  *sets* must match across the three templates; placeholder *order* may
  differ to fit each language's grammar.
- **Code is language-neutral.** `example_bad`/`example_good` are shown
  identically in all three languages; only their captions/comments translate.
  Identifiers, keywords in code position, and numbers are never translated
  inside a snippet (keyword aliases in the three languages are a language
  feature; the catalog shows the form the user wrote where feasible).
- **Examples are executable claims.** Once a compiler exists, CI compiles
  every `example_bad` (must produce exactly this code, no cascade) and every
  `example_good` (must succeed). An example that stops being true breaks CI,
  not the learner's trust. Until the grammar is frozen, example syntax in
  drafts is illustrative and must be marked as such.

## 4. Stability policy (the "stable" in the title)

1. A code, once released, **never changes meaning** and is **never reused**,
   even after the error becomes impossible to trigger.
2. Wording may be clarified; the *condition* that triggers the code may not
   materially narrow or widen. If a condition must split, the old code is
   deprecated, points via `replaced_by` to the new codes, and remains
   explainable forever.
3. Deprecated/retired codes stay in the catalog and in `explain` output,
   clearly marked, with their successor named. Deleting an entry is a
   validation failure (test T5 diffs against the last released catalog).
4. Severity changes (`warning` → `error`) only in a major release, recorded
   in `history`, announced in release notes in all three languages.
5. New codes take the next free number in their range at merge time. No
   reserving blocks for hypothetical errors; no code is allocated before the
   diagnostic that emits it is designed.
6. Allocation review checklist for every new/changed entry: trigger condition
   stated in one sentence; no overlap with an existing code (search slugs);
   all three languages complete and reviewed by a fluent reader of each;
   bad/good examples minimal; fix steps actually fix the bad example.

## 5. The `explain` command

```text
pirbaba explain <CODE> [--lang en|bn|banglish|all]
                       [--format text|markdown|json]
                       [--no-color]
pirbaba বোঝাও <CODE> [...]     # alias; default output language: bn
pirbaba bojhao <CODE> [...]    # alias; default output language: banglish
```

Behaviour contract:

- **Offline and embedded.** Explanations ship inside the compiler binary
  (generated static tables, §8). No network, no telemetry, no file writes,
  examples are printed, never executed.
- **Language selection precedence:** `--lang` flag > language implied by the
  alias used > `PIRBABA_LANG` environment variable > user config > system
  locale > English. The chosen language is never silently overridden; an
  unsupported `--lang` value is a usage error (PB1100-range), listing the
  three valid values.
- **Output (text):** code + slug, severity, title, summary, explanation,
  bad example, good example, fix steps, related codes, status/successor if
  deprecated. Colour is decoration only — severity is always also a word;
  `--no-color` and non-TTY output produce identical information. Bangla text
  is never truncated by bytes; wrapping respects Unicode grapheme clusters
  and combining marks.
- **`--format json`** emits a versioned schema (`"schema": 1`) containing
  the full entry for the requested language(s), for editors and tooling.
  Field names are stable under the same policy as codes (§4).
- **Unknown but well-formed code** (e.g. `PB7777`): exit 1, message in the
  selected language saying the code does not exist, nearest existing codes
  by numeric distance within the category, and how to list a category
  (`pirbaba explain --list PB04` — proposed; same trilingual rules).
  It must never guess an explanation.
- **Malformed argument** (e.g. `explain xyz`): exit 2, usage error with its
  own PB11xx code, itself explainable.
- **Exit codes:** `0` found and printed · `1` well-formed but unknown code ·
  `2` usage error. No other exit paths; no panics on any input (fuzzed, T4).
- Every compiler diagnostic footer names the lookup in the user's language,
  e.g. `help: run 'pirbaba bojhao PB0401' for a full explanation` (and its
  bn/en equivalents from the catalog, not hardcoded).

## 6. Terminology glossary (seed — needs native-speaker ratification)

One concept, one term per language, used by every entry; new terms are added
here before use in the catalog. Draft seed, **not yet ratified**:

| English | Bangla | Banglish |
|---|---|---|
| error | ভুল / ত্রুটি | bhul / truti |
| warning | সতর্কতা | sotorkota |
| type | ধরন | dhoron |
| value | মান | man |
| variable | চলক | cholok |
| ownership | মালিকানা | malikana |
| borrow | ধার | dhar |
| move | হস্তান্তর | hostantor |
| lifetime | আয়ু / জীবনকাল | ayu / jibonkal |
| function | ফাংশন | function |
| compiler | কম্পাইলার | compiler |

Open orthography questions for the user: `bojhao` vs `bujhau`-style spellings
for Banglish command/terms, and whether established loanwords (ফাংশন) or
coined terms are preferred per concept. Whatever is chosen applies uniformly;
mixed spellings in the catalog fail review (§4.6).

## 7. Seed catalog (proposed first entries — titles only)

Full entries (all §3 fields) are required before any of these activates.
Titles below show the intended trilingual shape; Bangla/Banglish wording is
draft pending §6 ratification. This list is a starting set for the bootstrap
compiler's first diagnostics, **not** a claim of completeness.

| Code | Slug | Title (en / bn / banglish) |
|---|---|---|
| PB0001 | invalid-character | Invalid character / অবৈধ অক্ষর / oboidho okkhor |
| PB0002 | unterminated-string | String never ends / লেখা (স্ট্রিং) শেষ হয়নি / lekha (string) shesh hoyni |
| PB0003 | invalid-escape | Invalid escape in string / স্ট্রিংয়ে অবৈধ এসকেপ / string-e oboidho escape |
| PB0004 | invalid-number-literal | Invalid number / অবৈধ সংখ্যা / oboidho songkhya |
| PB0101 | expected-expression | Expected a value here / এখানে একটি মান দরকার / ekhane ekti man dorkar |
| PB0102 | unexpected-token | Unexpected symbol / অপ্রত্যাশিত চিহ্ন / oprottashito chihno |
| PB0103 | unclosed-delimiter | Bracket never closed / বন্ধনী বন্ধ হয়নি / bondhoni bondho hoyni |
| PB0201 | unknown-name | Name not found / নামটি খুঁজে পাওয়া যায়নি / namti khuje pawa jayni |
| PB0202 | duplicate-definition | Defined twice / দুইবার সংজ্ঞা দেওয়া হয়েছে / duibar songya deya hoyeche |
| PB0203 | private-access | Not visible from here / এখান থেকে দেখা যায় না / ekhan theke dekha jay na |
| PB0301 | type-mismatch | Wrong type / ভুল ধরন / bhul dhoron |
| PB0302 | cannot-infer-type | Cannot work out the type / ধরন বোঝা যাচ্ছে না / dhoron bojha jacche na |
| PB0303 | wrong-argument-count | Wrong number of arguments / আর্গুমেন্টের সংখ্যা ভুল / argument-er songkhya bhul |
| PB0401 | use-after-move | Used after giving away ownership / মালিকানা দেওয়ার পর ব্যবহার / malikana deyar por bebohar |
| PB0402 | borrow-while-mutably-borrowed | Borrowed while already lent for change / বদলানোর জন্য ধার দেওয়ার সময় আবার ধার / bodlanor jonno dhar deyar somoy abar dhar |
| PB0403 | borrow-outlives-owner | Borrow lives longer than its owner / ধার মালিকের চেয়ে বেশি বাঁচে / dhar maliker cheye beshi banche |
| PB0501 | assign-to-immutable | Cannot change a fixed value / স্থির মান বদলানো যায় না / sthir man bodlano jay na |
| PB0502 | use-of-uninitialized | Used before giving a value / মান দেওয়ার আগেই ব্যবহার / man deyar agei bebohar |
| PB0503 | non-exhaustive-match | Some cases are not handled / কিছু ক্ষেত্র বাদ পড়েছে / kichu khettro bad poreche |
| PB0601 | literal-out-of-range | Number too big for its type / সংখ্যাটি ধরনের জন্য বেশি বড় / songkhyati dhoroner jonno beshi boro |
| PB0602 | constant-division-by-zero | Dividing by zero in a constant / ধ্রুবকে শূন্য দিয়ে ভাগ / dhruboke shunno diye bhag |
| PB0701 | unsafe-required | This needs an explicit `unsafe` block / এখানে স্পষ্ট `unsafe` ব্লক দরকার / ekhane sposhto `unsafe` block dorkar |
| PB1101 | unknown-explain-code | No such error code / এমন কোনো ভুলের কোড নেই / emon kono bhuler code nei |
| PB9001 | internal-compiler-error | Pirbaba itself has a bug / পীরবাবার নিজেরই ভুল / Pirbabar nijeri bhul |

Note PB0701: `unsafe` is shown as the English keyword; its Bangla/Banglish
keyword aliases are decided by the keyword slice, and the catalog entry must
name all three forms once they exist (1:1:1 applies to the entry too).

## 8. Implementation design (future, in dependency order)

1. **Catalog + validator first**, before any diagnostic exists: schema,
   uniqueness, range, placeholder-parity, related/replaced-by integrity,
   trilingual completeness (§3). Validator runs in CI and at compiler build
   time — never on a user's compile.
2. **Code generation:** catalog → sorted static tables (code → offsets into
   interned string data) embedded in the compiler binary. Normal compilation
   loads only the index (code, severity, template offsets); full explanation
   text is touched only by `explain` or `--format json`, so the catalog's
   size does not tax every compile (§9, Go criterion).
3. **Diagnostic type** in the compiler: `{code, span, labels, placeholder
   values}` — rendering looks up the template in the selected language.
   Constructing a diagnostic without a catalog code is impossible by type
   design, not by convention.
4. **`explain`** as a thin reader over the same tables: binary search by
   code, render per §5. No separate documentation copy to drift.
5. Bootstrap note: the assembly seed needs only the codes its own stage can
   emit, generated from the same catalog; the catalog does not wait for
   self-hosting, and self-hosting must not fork it.

## 9. Acceptance criteria and the C / Rust / Go gates

This slice is done when **all** of the following are measured true (none are
true today):

**Catalog & trilingual parity**
- [ ] 100% of diagnostics emitted anywhere in the compiler carry a catalog
      code (enforced by T6, not by grep-and-hope).
- [ ] 100% of `active` entries have every §3 field in all three languages;
      validator fails the build otherwise. Zero runtime English fallback.
- [ ] Every `example_bad` triggers exactly its code; every `example_good`
      compiles clean (T2), in CI, on every change.

**Stability**
- [ ] Released-catalog diff test (T5) proves no deletion, renumbering,
      reuse, or silent meaning change between releases.
- [ ] Deprecated codes remain explainable with successors named.

**`explain`**
- [ ] All three command aliases work; language precedence (§5) tested (T3).
- [ ] Unknown/malformed inputs follow the exit-code contract; fuzzing the
      argument and catalog parsers finds no crash (T4).
- [ ] JSON output validates against the published schema v1.

**Fast as C (runtime)** — the catalog lives in the compiler, not the
program. Generated code for a program must be byte-identical whether or not
diagnostics/`explain` data exists in the toolchain; any runtime panic/abort
message carries at most a code integer and a static string, with no
allocation or formatting on the success path. Verified by object-code diff
plus the standing gcc `-O2` benchmark geomean; the catalog must not move it.
Compiler binary-size overhead of embedded explanations is reported per
release, not hidden.

**Memory-safe as Rust** — catalog parsing, validation, lookup, and rendering
need no `unsafe` and use none; all indexing bounds-checked; malformed
catalog/arguments/UTF-8 produce PB11xx/PB0001-class errors, never UB, OOB,
or panic. `explain` executes nothing, writes nothing, opens no network.
Fuzz targets (T4) run in CI. (Cataloguing ownership errors PB04xx documents
the safety model; it does not by itself prove it — that proof belongs to the
ownership slice.)

**Compile-fast as Go** — success-path compilation pays only for the index
(§8.2): proposed budget, to ratify against the bootstrap baseline once one
exists, is ≤2% median compile-time regression on the agreed corpus with the
full catalog embedded vs. a stub catalog, and `explain` answering from the
embedded tables with no measurable startup parsing of explanation text.
Numbers are reported per release alongside compile-time benchmarks; until a
baseline exists this budget is a target, not a result.

## 10. Test plan (to build with the implementation, in order)

| ID | Test | Proves |
|---|---|---|
| T1 | Catalog validator unit tests: duplicate code/slug, out-of-range code, missing translation, placeholder-set mismatch, dangling `related`/`replaced_by`, cycle in `replaced_by`, empty fields | §3 rules are mechanical, not editorial |
| T2 | Per-entry fixtures: compile `example_bad` → exactly that code, span on the intended token; compile `example_good` → success; snapshot stderr in en/bn/banglish (paths normalized) | Examples true; templates render in all three languages |
| T3 | `explain` golden tests: each alias, `--lang` precedence matrix, `--lang all` order, text/markdown/JSON, `--no-color`, narrow terminal, Bangla combining marks intact | §5 contract |
| T4 | Fuzz: `explain` argv, catalog file bytes, invalid UTF-8 in source and arguments | No panic/crash; Rust-safety gate |
| T5 | Stability diff vs. last released catalog snapshot: additions and deprecations allowed; deletions/renumber/reuse/severity change without major bump fail | §4 policy |
| T6 | No-orphan-diagnostic check: compiler diagnostic construction requires a code by type; plus a test that every `active` code is reachable from at least one fixture (T2) or explicitly marked not-yet-emitted with a reason | 100% coded; no dead catalog entries |
| T7 | Performance: compile-time corpus with full vs. stub catalog; `explain` latency; generated-object byte-diff; binary-size delta | C and Go gates in §9, with numbers |

## 11. Open questions for the user

1. Prefix `PB` (proposed) vs. Rust-style bare `E####`? `PB` avoids implying
   Rust's numbering, at the cost of two extra characters.
2. Banglish orthography standard (§6) and loanword-vs-coined-term policy.
3. Should warnings share the `PB` space (proposed: yes, severity is a field)
   or get their own prefix?
4. Is `--list` by category (§5) wanted in v1 of `explain`, or later?
5. Ratify or adjust the ≤2% compile-time budget once a baseline exists.

## 12. Honest state

Unimplemented. This file is the entire deliverable of this slice: no catalog,
no validator, no `explain`, no tests, no benchmarks exist, and the seed
titles in §7 are drafts awaiting terminology ratification and a frozen
grammar for their examples. Next step when the bootstrap compiler starts:
implement §8.1 (catalog + validator) with the first real diagnostics, then
§8.3–8.4, gating on T1–T7 as each piece lands.
