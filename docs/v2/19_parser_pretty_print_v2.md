# 19 — Parser Pretty-Printer / Formatter Round-Trip (v2)

> **Status: SPEC / DESIGN / TEST PLAN ONLY — UNIMPLEMENTED.**
> This document describes work to be built. It does not claim that a
> pretty-printer, formatter, canonicaliser, or any test named here exists,
> passes, or has been measured. The repository this file lands in is a
> restart skeleton (`CHARTER.md`, `README.md`, empty `asm/ bench/ docs/
> tests/`); there is no parser in it to print from yet. Every threshold
> below is a *proposed acceptance gate*, not a result.
>
> Charter anchors (`CHARTER.md`): (1) trilingual 1:1:1 — English, Bangla
> script, Banglish, no subset; (2) fast as C, measured vs `gcc -O2`, no
> claim without numbers; (3) memory-safe as Rust; (4) compile fast as Go,
> measured; (5) assembly bootstrap seed, self-hosting endgame;
> (6) accurate over volume.

---

## 1. Purpose

One AST, three surface languages, zero drift.

Pirbaba source may be written with English keywords, Bangla-script
keywords, or Banglish (Roman Bangla) keywords — freely mixed in one file,
per the charter's 1:1:1 rule. That freedom is only safe if the three
surfaces are provably the *same language*. The pretty-printer is the
proof machine:

1. **Formatter** — turn any parsed program back into clean, idiomatic
   source in a chosen surface language (English / Bangla / Banglish).
2. **Canonical source form** — one fixed surface + fixed layout, so two
   programs can be diffed byte-for-byte.
3. **Canonical AST form** — a deterministic serialisation of the AST
   itself, so equivalence of two programs (in any mix of languages) is a
   hash comparison, usable as a test oracle everywhere else in the
   compiler (parser tests, desugaring tests, self-hosting checks).

If `parse → print → parse` ever changes meaning, the printer is a bug
factory: `fmt` would silently rewrite user programs. Round-trip
correctness is therefore the primary requirement; beauty is second;
speed is third but still measured (§11).

### 1.1 Non-goals

- No code generation, optimisation, or semantic analysis. The printer
  works on syntax only; it must not type-check, resolve names, fold
  constants, or desugar. (Canonical AST equality is *syntactic*
  equivalence, not semantic equivalence: `1 + 2` ≠ `3`, `a + b` ≠ `b + a`.)
- No reformatting of invalid programs. If it does not parse, `fmt`
  refuses and leaves the file untouched (§7).
- No style configuration zoo. One style, no options that change layout
  (a formatter with options cannot produce a canonical form). The only
  user-facing choice is output language.
- No comment *rewriting*: comments are preserved verbatim (§5.4), never
  translated between languages. Translating prose is out of scope and
  would destroy information.

---

## 2. Definitions

| Term | Meaning |
|---|---|
| **Surface language** | `en` (English keywords), `bn` (Bangla script), `banglish` (Roman Bangla). A property of *printing*, not of parsing: the parser accepts all three, mixed, always. |
| **AST** | The parser's abstract syntax tree. Node kinds are language-neutral: a node does not remember which keyword spelling produced it. |
| **Trivia** | Whitespace, blank lines, and comments. Not part of the AST; carried in a side table (§8.2) for the formatter, dropped for canonical forms except as specified. |
| **Pretty-print** | AST → source text in a chosen surface language, human layout (§5). |
| **Canonical source** | Pretty-print with surface fixed to `en`, digits fixed to ASCII, layout fixed (§6.1). Byte-deterministic. |
| **Canonical AST** | Deterministic S-expression serialisation of the AST (§6.2). The equivalence oracle. |
| **Round-trip** | `parse(print(parse(x))) ≡ parse(x)` under canonical-AST equality. |
| **Idempotent** | `print(parse(print(parse(x))))` is byte-identical to `print(parse(x))`. |

**Equivalence (`≡`)** means canonical-AST byte equality (§6.2). Spans,
trivia, keyword spellings, digit script, and redundant parentheses are
*not* part of equivalence. Everything else is: node kind, child order,
identifier spelling, literal *value* (see §6.3), operator identity.

---

## 3. Required properties (the contract)

These are the properties the implementation must satisfy and the tests
must check. `P` = program text that parses; `A` = AST; `print_L` =
pretty-print in language `L ∈ {en, bn, banglish}`.

- **R1 Round-trip (per language).** For all `P`, all `L`:
  `parse(print_L(parse(P))) ≡ parse(P)`.
- **R2 Cross-language round-trip (3×3).** For all `P`, all `L₁, L₂`:
  `parse(print_{L₂}(parse(print_{L₁}(parse(P))))) ≡ parse(P)`.
  I.e. translating a program English → Bangla → Banglish → English
  changes nothing. This is the 1:1:1 charter made testable: if some
  construct can be printed in one language but not parsed back, or has
  no spelling in another language, R2 fails and the lexicon has a hole.
- **R3 Idempotence.** `print_L(parse(print_L(parse(P))))` byte-equals
  `print_L(parse(P))`, for each `L`. Formatting formatted code is a
  no-op; CI `--check` mode depends on it.
- **R4 Canonical stability.** Canonical source and canonical AST of `P`
  depend only on `parse(P)`, never on input layout, input language mix,
  file name, locale, environment, or hash-map iteration order. Same AST
  in → same bytes out, on every machine, every run.
- **R5 Comment preservation.** Every comment in `P` appears exactly
  once, verbatim, in `print_L(parse(P))`, attached to the same node,
  in the same relative order (§5.4). No comment is dropped, duplicated,
  or moved across a node boundary. (Canonical forms drop comments by
  design; R5 applies to the human formatter only.)
- **R6 No silent repair.** Unparseable input ⇒ error, non-zero exit,
  input file byte-unchanged. The printer never guesses, never prints a
  partial AST as if it were the program.
- **R7 Totality over the grammar.** Every AST node kind the parser can
  produce has a printer case in all three languages. A missing case is
  a compile-time error in the printer (exhaustive match), never a
  runtime fallback like printing `<unknown>`.
- **R8 Deterministic failure.** Printer errors (should be unreachable
  for parser-produced ASTs) are reported with a stable diagnostic code,
  trilingually (§7), never a panic, abort, or truncated output file.

---

## 4. Surface languages and the lexicon

### 4.1 One concept, three spellings

The printer emits keywords/types/builtins from a single lexicon table:
one row per *concept*, three columns (`en`, `bn`, `banglish`), no empty
cells. The table is owned by the lexicon/keyword slice; this slice
consumes it and must not invent spellings. Known examples from the
pre-restart language (illustrative — the lexicon slice is authoritative
and may revise):

| Concept | en | bn | banglish |
|---|---|---|---|
| function | `fn` *(to confirm)* | `কাজ` | `kaj` |
| let/bind | *(to confirm)* | `ধরো` | `dhoro` |
| return | `return` *(to confirm)* | `ফেরত` | `ferot` |
| if | `if` | `যদি` | `jodi` |
| else | `else` | `নাহলে` | *(to confirm)* |
| main | `main` | `মূল` | `mul` |
| Self | `Self` | `নিজে` | `nije` |

Rules:

- **L1.** A concept with a missing spelling in any column blocks this
  slice: R2 cannot hold. The printer build must fail (table-completeness
  check), not fall back to English inside Bangla output. Mixed output
  produced by *fallback* would mask exactly the parity gap the charter
  forbids. (User-written mixed input is fine; printer output is pure:
  every keyword in the chosen language, identifiers untouched.)
- **L2.** Identifiers are never translated. A variable named `যোগফল`
  stays `যোগফল` in English output; `sum` stays `sum` in Bangla output.
  Only lexicon concepts change spelling.
- **L3.** Reserved-word safety: printing in language `L` must not turn
  an identifier into a keyword of `L`. If the user named a variable
  `kaj` in English source and formats to Banglish, the printer must
  either reject with a diagnostic naming the collision (preferred,
  §7) or use a defined escape — it must never emit text that parses
  back as a different AST. The same check applies to type names and
  builtin names. This is the sharpest cross-language edge case and
  needs dedicated tests (§10.3).
- **L4.** Diagnostics follow the same 1:1:1 rule: every printer
  diagnostic has all three texts, keyed by a stable code (§7).

### 4.2 Digits and literals

- Input may use ASCII digits (`0-9`), Bangla digits (`০-৯`), or — if the
  lexer slice allows it — mixes within one literal. The printer emits
  digits in the script of the output language: ASCII for `en` and
  `banglish`, Bangla digits for `bn`. Canonical forms always ASCII.
- Literal *value* is what round-trips, not literal spelling: `৪২`,
  `42`, `0x2A`, `0b101010`, `4_2` (if separators exist) are the same
  integer node and canonicalise identically (§6.3). Floats canonicalise
  by exact bit pattern via a shortest-round-trip decimal rendering;
  `NaN`/infinity spellings, if the language has them, come from the
  lexicon table like any concept.
- String/char literals: printer re-escapes canonically (one escape
  style: `\"`, `\\`, `\n`, `\t`, `\r`, `\0`, `\u{...}` for other
  control/non-printable code points; printable Unicode, including
  Bangla text, emitted as raw UTF-8, never `\u`-escaped). The decoded
  string value is what must round-trip, byte-for-byte.

### 4.3 Unicode handling

- Source is UTF-8. Invalid UTF-8 is a lexer error, never lossy-decoded
  by the printer.
- Identifiers are compared and emitted as written; the printer does
  **not** normalise identifier code points (NFC/NFD) — silently
  rewriting a name could merge two distinct identifiers or break
  external references. *But* canonical-AST equality then treats NFC and
  NFD spellings as different names. Decision to confirm with the lexer
  slice: either the lexer rejects non-NFC identifiers, or equivalence
  is bytewise. One of the two must be written down; "whatever happens"
  is not acceptable. *(Open question Q1, §13.)*
- Width measurement for line-breaking counts **grapheme clusters** (or,
  at minimum, East-Asian-width-aware code points with zero width for
  combining marks — Bangla vowel signs and conjuncts must not inflate
  width). Counting bytes or raw code points would make Bangla output
  wrap far earlier than English output for the same AST, breaking the
  "same layout, three languages" expectation (§5.2).

---

## 5. Human formatter layout

One style. The rules below are the spec; golden files (§10.2) pin them.

### 5.1 Basics

- Indent: 4 spaces per level. No tabs, ever, in output.
- Line endings: LF (`\n`) only. File ends with exactly one newline.
- No trailing whitespace on any line. No line exceeds the width limit
  except a single unbreakable token (long string/identifier/comment),
  which is emitted whole rather than split.
- Width limit: **100 columns** (grapheme-cluster width, §4.3).
  *(Proposed; confirm once, then freeze — changing it reformats the
  world.)*
- Blank lines: at most one consecutive blank line; exactly one blank
  line between top-level declarations; none at start/end of a block.
  User blank lines inside a block are preserved up to the one-line cap
  (they carry grouping intent), then R3 keeps them stable.
- Braces: opening brace on the same line as its construct
  (`fn f() {`), closing brace on its own line at the construct's
  indent. Empty block: `{}` on one line.
- One statement per line. Semicolons (if the grammar uses them) are
  emitted exactly where the grammar requires — never added optionally,
  never omitted optionally — so output is a function of the AST alone.

### 5.2 Same layout in all three languages

Layout decisions (line breaks, indentation, grouping) are computed from
the AST and node widths *before* keyword substitution, or with widths
measured per-language but break *structure* identical. The testable
form: for any program, the three outputs have the same number of lines
and the same indentation profile line-by-line, modulo lines that exceed
the width limit in one language only due to keyword length. Any larger
divergence is a bug: a learner reading the Bangla and English versions
side by side must see the same shape. *(This is a design goal with a
test in §10.3; if keyword-length differences make it unattainable in
edge cases, the exception must be enumerated, not hand-waved.)*

### 5.3 Expressions: precedence and parentheses

- The printer knows the grammar's precedence/associativity table (single
  source of truth shared with the parser — one table, two readers; a
  copied table will drift).
- Parentheses are emitted **minimally but correctly**: a subexpression
  is parenthesised iff removing the parens would change the re-parsed
  AST. Redundant input parens are dropped. This includes the classic
  traps: right operand of a left-associative op at equal precedence,
  unary operand, `a - (b - c)`, `-(a + b)`, chained comparisons (if the
  grammar rejects them, the printer must never *produce* one — an AST
  that would print as a chained comparison gets parens), shift/add
  mixes, `as`-casts, range endpoints, closure bodies in argument
  position, struct literals in condition position (`if`/`while`/`for`
  heads) if the grammar restricts them there.
- Generic argument lists: `>>` closing two parameter lists prints as
  `>>` or `> >` exactly as the lexer requires to re-lex as two `>`
  tokens; whichever is chosen, R1 tests must cover nested generics.
- Long expressions break at the outermost operator first, continuation
  lines indented one extra level, operator at line start or end —
  pick one, freeze it in goldens. Function-call argument lists and
  collection literals break one-element-per-line with trailing comma
  when they do not fit; when they fit, they stay on one line without
  trailing comma. (Trailing comma iff broken: makes R3 checkable and
  diffs minimal.)
- Match/switch arms, if/else chains (`else if` stays on one line),
  and similar constructs: one arm/branch per block, patterns printed
  with the same precedence rules as expressions.

### 5.4 Comments and trivia

- The parser must retain comments with attachment: leading (own line(s)
  before a node), trailing (same line after a node), or dangling
  (inside an otherwise empty block/list). The printer emits each in
  place: leading comments at the node's indent, trailing comments
  after two spaces, dangling comments inside the braces.
- Comment text is verbatim, including its markers. The printer may
  re-indent a leading comment to its node's level; it must not reflow,
  trim interior spacing, or translate.
- A comment that cannot be attached (parser limitation) is a parser
  bug to fix, not licence to drop it: R5 tests count comments in vs
  out on every corpus file.
- Blank-line preservation (§5.1) is trivia too and follows the same
  attachment path.

### 5.5 Declarations and ordering

- The printer never reorders declarations, imports, fields, arms, or
  statements. Order is meaning (or at least the author's). Canonical
  form also preserves order — equivalence is order-sensitive except
  where the language itself defines order-insensitivity, and even then
  the printer does not sort. (Sorting imports, if ever wanted, is a
  separate opt-in tool, not `fmt`.)

---

## 6. Canonical forms (the equivalence oracle)

### 6.1 Canonical source

`print_en` with: ASCII digits, no comments, no preserved blank lines
(fixed spacing only), minimal parens. Purpose: human-readable diffs
between two programs that should be the same. Two programs are
source-equivalent iff their canonical sources byte-match. This must
agree with canonical-AST equality on every test (§10.4) — if they ever
disagree, one of them is lying and the disagreement is a P0 bug.

### 6.2 Canonical AST serialisation

Deterministic S-expression, one node per form, fixed field order,
explicit node-kind tag, no spans, no trivia. Sketch (node set is the
parser slice's to define; format rules are this slice's):

```text
(program
  (fn name=main params=[] ret=unit
    (block
      (let name=x ty=i32 init=(int 42))
      (return (binop + (name x) (int 1))))))
```

Format rules:

- **C1.** Every node kind has a unique tag; every field is named or
  positionally fixed — no optional-field omission that could make two
  different ASTs serialise alike. Absent optional = explicit `none`.
- **C2.** Identifiers: emitted raw if they match `[A-Za-z_][A-Za-z0-9_]*`,
  else as a quoted, escaped UTF-8 string. Unambiguous either way.
- **C3.** Literals by value (§6.3): integers in decimal ASCII with
  type suffix if the node carries one; floats by exact bits
  (`f64:0x400921fb54442d18`) to avoid decimal-rendering disputes;
  strings/chars as escaped quoted text of the decoded value; bools as
  `true`/`false` concept names (canonical form is language-neutral,
  not English — tags are fixed ASCII identifiers defined here, not
  keywords).
- **C4.** Lists in source order, bracketed, comma- or space-separated
  consistently; empty list is `[]`, never omitted.
- **C5.** Version header: first line `pirbaba-canonical-ast v1`.
  Any change to node tags, field order, or literal rendering bumps the
  version. Golden hashes are only comparable within a version.
- **C6.** Hash: SHA-256 of the canonical bytes, printed as hex, for
  compact test expectations (`--ast-hash`). Hash collisions are not a
  correctness concern at test scale; byte comparison remains the
  definition of `≡`.
- **C7.** The serialiser is total and exhaustive over node kinds (R7)
  and allocation-failure-safe (§11.2): on OOM it errors cleanly, never
  emits a truncated form that could compare equal by accident.

### 6.3 Literal canonicalisation table

| Input spellings | Canonical |
|---|---|
| `42`, `৪২`, `0x2A`, `0b101010`, `0o52`, `4_2` | `(int 42)` (+ suffix if typed) |
| `-42` | `(unary - (int 42))` — sign is an operator node, unless the parser defines negative literals; whichever, one representation only |
| `1.0`, `1e0`, `১.০` | float bits form (C3) |
| `"a\nb"`, `"a\u{a}b"` | decoded value, canonical escapes |
| `'a'`, `'\u{61}'` | decoded code point |
| `true` / Bangla / Banglish spellings | `(bool true)` |

The parser slice owns which spellings exist; this slice owns that all
spellings of one value canonicalise to one form, and tests enumerate
the table.

---

## 7. CLI and diagnostics (proposed surface)

Subcommand of the eventual single `pirbaba` binary; until then, a
standalone tool with the same interface. **None of this exists yet.**

```text
pirbaba fmt [--lang en|bn|banglish] [--check] [--canonical] [--ast] [--ast-hash] [FILE...]
pirbaba fmt --lang bn -            # stdin → stdout
```

- Default `--lang`: preserve the file's dominant keyword language?
  **No** — guessing breaks R4-style determinism expectations for
  scripts. Default is `en`; `--lang` is explicit. *(Open question Q2:
  a per-file language directive/comment could override the default for
  interactive use, but `--check` in CI must never depend on guessing.
  Decide before implementation.)*
- In-place rewrite is atomic: write to temp file in the same
  directory, fsync, rename. On any error the original is untouched
  (R6). File permissions preserved.
- `--check`: no writes; exit `0` if every file already equals its
  formatted form, `1` if any differs (and print the file names),
  `2` on parse/IO error. Distinct codes so CI can tell "unformatted"
  from "broken".
- `--canonical` / `--ast` / `--ast-hash`: print to stdout, never
  rewrite files; mutually exclusive with `--check`.
- Diagnostics: stable code + trilingual text + span. Example shape
  (texts to be supplied by the lexicon slice, all three, no subset):

```text
error[E_FMT_RESERVED_COLLISION]: identifier `kaj` is a banglish keyword; cannot print as banglish
  --> file.prr:3:9
```

  Same code and span in all three languages; only the prose changes.
  `--lang` selects diagnostic language too; default `en`.
- Exit codes: `0` ok, `1` check-dirty, `2` usage/parse/IO error.
  Never a panic exit, never a partial write.

---

## 8. Design

### 8.1 Pipeline

```text
source bytes ──lex──▶ tokens + trivia ──parse──▶ AST + trivia table
                                                      │
                              ┌───────────────────────┼────────────────────┐
                              ▼                       ▼                    ▼
                        print_L (Doc IR)      canonical source     canonical AST
                              │                                            │
                        layout engine                               serialiser
                              ▼
                        source text (UTF-8, LF)
```

### 8.2 AST + trivia side table (not a full CST, initially)

- The parser produces a clean AST (what later phases consume) plus a
  trivia table keyed by node id: leading/trailing/dangling comments and
  blank-line counts. Node ids are stable within one parse.
- Rationale: a full concrete syntax tree (lossless, token-for-token)
  is more machinery than a bootstrap needs, and the formatter rewrites
  layout anyway — it needs comments and blank lines, not original
  spacing. If attachment bugs prove chronic, revisit with a CST;
  the properties in §3 do not change either way.
- Spans live on nodes for diagnostics but are excluded from canonical
  forms (C-rules) and ignored by the printer except for comment
  ordering.

### 8.3 Doc IR layout engine

- Printer builds a Wadler/Prettier-style `Doc` tree
  (`text`, `concat`, `indent`, `group`, `softline`, `hardline`,
  `if-break`) per node kind; a layout engine renders it within the
  width limit. Groups either fit on one line or break fully — no
  half-broken argument lists.
- Why not string concatenation with manual newline logic: precedence
  parens + width breaking + comment attachment interact; a Doc IR
  keeps each node's printing local and testable, and makes R3
  (idempotence) achievable by construction rather than by patching
  cases. This is the design used by `gofmt`-adjacent tools, Prettier,
  and rustfmt's rewrite machinery in spirit.
- The Doc engine must be iterative or depth-capped: adversarial nesting
  (10k-deep parentheses/expressions) must produce a clean diagnostic
  or correct output, never stack overflow (§11.2). Parser depth caps
  and printer depth caps must agree — the printer must handle every
  AST the parser can produce.

### 8.4 One precedence table, one lexicon table

Printer imports the parser's precedence/associativity table and the
lexicon table; it defines neither. A grammar change that adds an
operator or keyword automatically creates printer obligations, enforced
by exhaustive matching over node kinds and the lexicon-completeness
check (L1). This is the anti-drift mechanism for the whole slice.

### 8.5 Bootstrap / self-hosting path

1. **Stage 0 (assembly seed):** no formatter. The seed only needs to
   compile the stage-1 compiler; pretty-printing is not on the
   bootstrap critical path. Do not grow the seed for this.
2. **Stage 1 (Pirbaba-written compiler):** printer written in Pirbaba,
   using only language features stage 0 can compile. Canonical AST
   serialiser lands first (small, high test value), human formatter
   second, comment attachment third.
3. **Self-hosting check:** once stage 1 exists, `fmt` run on the
   compiler's own sources in all three languages, round-tripped and
   canonical-hash-compared, becomes a standing gate (§10.5). The
   compiler source is the largest real corpus available; if it
   round-trips trilingually, the slice is earning its keep.

---

## 9. Worked example (illustrative, not implemented)

Input (mixed languages, messy layout — parser accepts, formatter fixes):

```text
কাজ mul( ) { ধরো x=৪২; যদি x>0 { ফেরত x+1 } নাহলে { ফেরত 0 } }
```

`fmt --lang en` (keyword spellings per lexicon slice; `fn`/`let`
assumed here only for illustration):

```text
fn mul() {
    let x = 42;
    if x > 0 {
        return x + 1;
    } else {
        return 0;
    }
}
```

`fmt --lang bn` — same shape, Bangla keywords and digits, identifier
`x` untouched (L2):

```text
কাজ মূল() {
    ধরো x = ৪২;
    যদি x > ০ {
        ফেরত x + ১;
    } নাহলে {
        ফেরত ০;
    }
}
```

Note `mul` → `মূল`: `main` is a lexicon concept, so its name follows
the output language. An ordinary user function `helper` would stay
`helper` in all three. Canonical AST (identical for all three inputs
and outputs — that identity is the point):

```text
pirbaba-canonical-ast v1
(program (fn name=main params=[] ret=none (block
  (let name=x ty=none init=(int 42))
  (if cond=(binop > (name x) (int 0))
      then=(block (return (binop + (name x) (int 1))))
      else=(block (return (int 0)))))))
```

*(Exact node tags/fields are the parser slice's to freeze; the shape —
versioned, span-free, language-neutral — is this slice's requirement.)*

---

## 10. Test plan

No test below exists yet. Each maps to a property in §3; a property
without a test is a wish.

### 10.1 Property / fuzz tests (R1, R2, R3, R4)

- **Corpus round-trip:** every `.prr` file in the repo (tests,
  examples, compiler sources when they exist) × 3 output languages:
  parse → print → parse → canonical-AST compare (R1); print again →
  byte compare (R3).
- **3×3 matrix:** for each corpus file, all 9 (print-lang × reprint-lang)
  paths canonical-hash equal (R2).
- **Grammar fuzzer:** generate random well-formed programs from the
  grammar (seeded, reproducible; seeds logged on failure), round-trip
  in all three languages. Minimum bar before acceptance: 100k generated
  programs, zero failures, in the local test run. Generator must cover
  every node kind — coverage of node kinds by generated corpus is
  reported, and any uncovered kind fails the run (R7).
- **Mutation fuzz:** random byte mutations of corpus files fed to
  `fmt`: must never panic, hang, or write a partial file; exit code is
  always 0/1/2 per §7 (R6, R8).
- **Determinism:** same input formatted 100× and under varied
  `LANG`/locale/env → identical bytes (R4). Run on a second machine/
  architecture when available; canonical bytes must not depend on
  pointer size or endianness.

### 10.2 Golden files (layout §5)

- Triplets per case: `case.input.prr`, `case.en.prr`, `case.bn.prr`,
  `case.banglish.prr`, plus `case.ast` (canonical) and its hash.
  Goldens are reviewed by a human before acceptance — a golden that
  merely records current output proves nothing about taste; the
  reviewer checks it against §5.
- Cases must include: every construct in the grammar; precedence
  torture (`a - (b - c)`, `a / (b / c)`, `-(a + b)`, `!a == b`,
  shifts vs adds, casts, ranges); nested generics `>>`; dangling-else
  shapes; empty blocks/lists/parameter lists; one-element lists;
  exactly-at-width and one-over-width lines in each language;
  comments in every attachment position; blank-line collapsing;
  Bangla identifiers, Bangla digits, mixed digit scripts; string
  escapes; long unbreakable tokens.

### 10.3 Cross-language tests (R2, L1–L3, §5.2)

- **Lexicon completeness:** build fails if any concept lacks any of
  the three spellings (L1). Test by deliberately removing one spelling
  in a fixture table and expecting failure.
- **Reserved collision:** program with identifier `kaj` (legal in
  English mode) formatted `--lang banglish` → diagnostic
  `E_FMT_RESERVED_COLLISION`, file unchanged; same for Bangla and
  English keyword collisions, type names, builtin names (L3).
- **Layout parity:** for each golden triplet, line count and indent
  profile match across languages except enumerated width exceptions
  (§5.2); exceptions are listed in the test, not silently tolerated.
- **Identifier preservation:** Bangla identifiers survive English
  output byte-for-byte and vice versa (L2); `main`/`Self` concept
  names follow output language.

### 10.4 Canonical-form tests (§6)

- Literal table (§6.3): every spelling row canonicalises to the stated
  form; distinct values never collide (spot-check float bit patterns,
  `-0.0` vs `0.0` if both exist, integer suffixes).
- Canonical source ⇔ canonical AST agreement: for corpus + fuzz
  programs, source-equivalence and AST-equivalence verdicts match
  (§6.1).
- Version discipline: changing any tag/field/literal rule without
  bumping `v1` fails a hash-pinned fixture test (C5).

### 10.5 Self-hosting gate (when stage 1 exists)

- `fmt` the compiler's own sources in all three languages; each output
  re-parses, canonical-hashes equal to the original, and — once the
  compiler can build itself — compiles to a stage-2 binary that
  produces byte-identical canonical output on the same corpus.
- `--check` on the repo's own `.prr` sources is clean in CI/local gate
  (the project eats its own formatting).

### 10.6 Negative tests (R6, R8)

- Syntax error at start/middle/end of file; unterminated string/comment;
  invalid UTF-8; empty file; file with only comments (must round-trip:
  comments preserved, R5); file with only whitespace; BOM handling
  (accept-and-strip or reject — decide, test either way); CRLF input
  (accepted, output LF); no trailing newline in input.
- In every error case: exit `2`, diagnostic with code + span, input
  file byte-unchanged (hash before/after in the test).

---

## 11. C / Rust / Go criteria

Charter: fast as C, memory-safe as Rust, compile fast as Go — each
*measured*, no claim without numbers. For a formatter, the three axes
translate as follows. **All numbers below are proposed gates to be
measured when an implementation exists; nothing has been measured.**

### 11.1 Fast as C (runtime speed)

- The reference points are the formatters users already have: `gofmt`
  (Go), `rustfmt` (Rust), `clang-format` (C). Format equivalent-size
  corpora (same line count, similar construct density; Pirbaba corpus
  vs Go/Rust/C corpora of matched size) and report MB/s and wall time,
  median of ≥ 11 runs, machine and versions recorded.
- **Proposed gate:** Pirbaba `fmt` throughput ≥ `gofmt` throughput on
  the matched corpus, and within 2× of the fastest of the three.
  Rationale: formatting is lexer/parser-bound; a language claiming
  C-class speed has no excuse for a slow formatter, and `fmt` runs in
  editor save-hooks where latency is felt.
- Also measure: cold start (`fmt` on a 10-line file, process start to
  exit) — proposed gate ≤ 10 ms on the reference machine, since editor
  integration pays it per save. And canonical-AST serialisation
  throughput separately, since test harnesses will call it constantly.
- Where generated-code speed is concerned this slice produces no code;
  the C comparison here is tool speed only, and must be reported as
  such — never dressed up as language-runtime speed.

### 11.2 Memory-safe as Rust (safety)

- The printer is written in Pirbaba (stage 1) under the same rules as
  the rest of the compiler: ownership/borrow checking, no null,
  bounds-checked indexing, `unsafe` explicit and justified per use.
  **Proposed gate: zero `unsafe` in the printer and Doc engine.** A
  tree-to-text transform has no legitimate need for it; any exception
  requires written justification in the code and in the slice report.
- Adversarial input safety: mutation fuzz (§10.1) with address-space
  and time limits; deep nesting (parser max depth, and one past it),
  huge literals, megabyte-long identifiers/comments/strings, invalid
  UTF-8, embedded NULs. Outcomes allowed: correct output or clean
  diagnostic. Forbidden: crash, hang, unbounded memory growth
  (memory use must be O(input size) with a stated constant; test with
  a 10 MB source file and report peak RSS).
- No integer-overflow UB in width/indent arithmetic: checked or
  saturating arithmetic at width computations; fuzz cases include
  lines near width limits with multi-byte graphemes.
- Atomic-write discipline (§7) is part of safety: a crash mid-format
  must never leave a truncated user file.

### 11.3 Compile fast as Go (build speed)

- Two readings, both measured: (a) **building the formatter itself**
  (stage-1 compile of the printer modules) and (b) **the formatter's
  effect on edit-compile cycles** (it must never become the slow step:
  `fmt --check` over the whole repo corpus timed against a full
  compile of the same corpus).
- **Proposed gates:** (a) printer modules compile at ≥ the project's
  Go-comparison rate for the compiler as a whole (same LOC/s yardstick
  the compile-speed slice defines — reuse it, do not invent a second
  one); (b) `fmt --check` over the repo corpus ≤ 5% of full-corpus
  compile time. Report both numbers with machine, corpus size, and
  compiler version, every time the slice is touched.
- Incremental behaviour: formatting one file never requires parsing
  others. No daemon, no cache files, no network. `fmt` on a single
  file is O(that file).

### 11.4 Reporting rule

Every claim in a future implementation report must carry: corpus,
machine, tool versions, median and spread, and the exact command.
"Fast", "safe", "done" without those is a charter violation
(§6: accurate over volume), and the honest word until then is
**unverified**.

---

## 12. Acceptance criteria

This slice is done when **all** of the following are demonstrably true
(evidence linked in the implementation report; this document alone
satisfies none of them):

1. [ ] Lexicon table complete (no empty cells) and printer consumes it
       without fallback (L1); completeness check fails the build on a
       missing spelling.
2. [ ] R1–R8 each covered by automated tests (§10) running in the
       project's local gate; corpus round-trip 100% in all three
       languages; 3×3 matrix green; idempotence byte-exact.
3. [ ] Grammar fuzzer: ≥ 100k seeded programs round-tripped with zero
       failures and 100% node-kind coverage reported.
4. [ ] Golden triplets exist for every grammar construct and every
       §10.2 torture case, human-reviewed against §5.
5. [ ] Comment preservation verified by count-and-order check on every
       corpus file (R5), including comment-only files.
6. [ ] Reserved-word collision diagnostics (L3) in all three
       languages, file unchanged on error.
7. [ ] Canonical source and canonical AST agree on corpus + fuzz set;
       literal canonicalisation table (§6.3) fully tested; version
       header present.
8. [ ] Negative tests (§10.6) green: exit codes, spans, unchanged
       inputs, atomic writes.
9. [ ] Safety: zero `unsafe` in printer/Doc engine (or justified
       exceptions); mutation fuzz clean under time/memory limits;
       deep-nesting behaviour defined and tested; peak RSS on 10 MB
       input reported.
10. [ ] Speed measured and reported per §11.1/§11.3 (throughput vs
        `gofmt`/`rustfmt`/`clang-format`, cold start, `--check` cost),
        with corpus/machine/versions/commands. Gates met, or the gap
        reported plainly with numbers — not adjectives.
11. [ ] Self-hosting gate (§10.5) green once stage 1 exists; until
        then this item is explicitly **open**, and the slice is
        reported as partial.
12. [ ] Diagnostics trilingual 1:1:1 with stable codes (§7); a test
        asserts all three texts exist for every printer diagnostic.

---

## 13. Open questions (decide before / during implementation)

- **Q1.** Identifier normalisation: lexer rejects non-NFC, or
  equivalence is bytewise (§4.3)? Owner: lexer slice; this slice
  blocks on the answer for canonical-AST equality.
- **Q2.** Default `--lang` and possible per-file language directive
  (§7). Must not compromise `--check` determinism.
- **Q3.** Width limit (100 proposed) and break style (operator at line
  start vs end, §5.3). Freeze once, in goldens, before corpus grows.
- **Q4.** Which constructs exist in the grammar (match, closures,
  generics, traits, …) is the parser slice's call; §5.3/§10.2 list
  obligations *if* they exist. The printer's node-kind list must be
  generated from / checked against the parser's, not maintained by
  memory.
- **Q5.** Semicolons: required, optional, or absent in the grammar?
  §5.1 assumes the printer emits exactly the required set; the exact
  rule comes from the grammar slice.
- **Q6.** BOM and shebang (`#!`) handling for `.prr` files (§10.6):
  accept/strip/preserve/reject — one answer, tested.
- **Q7.** Does canonical AST need a binary form for speed, or is text
  + hash enough? Default: text only, until §11 measurements say
  otherwise. No premature format.

---

## 14. Summary

Build order: canonical AST serialiser → equivalence test harness →
human formatter (Doc IR) → comment attachment → trilingual output →
CLI → fuzz + goldens → measure vs C/Rust/Go reference tools →
self-hosting gate. At every step the honest status word is
**unimplemented** until the tests in §10 and the measurements in §11
exist and are reported with numbers.
