# Pirbaba v2 — 01: Lexer & Trilingual Keyword Table

> **Status: SPEC ONLY — UNIMPLEMENTED.** The repo (`pirbaba-lang`, `.prr`) is
> empty of code. No lexer exists, nothing here has been built, run, or
> measured. Every number below is a *target or a test threshold*, never a
> result. Word choices in Bangla/Banglish are proposals pending the user's
> (native speaker) approval; token IDs freeze only after that approval.

Charter mapping: this doc serves charter rule 1 (trilingual 1:1:1, no
subset) and defines how rules 2–4 (fast as C, safe as Rust, compile-fast as
Go) will be *verified* for the lexer slice. It does not by itself satisfy
rules 2–4; those need code plus measurements.

---

## 1. Core principle: one token, three spellings

Every keyword has exactly three spellings — English, Bangla script,
Banglish (Roman Bangla) — and all three lex to **the same token ID**.
The parser, type checker, and code generator never see which spelling was
used. Consequences, all mandatory:

1. **1:1:1, no subset.** A keyword exists in all three spellings or not at
   all. Adding a keyword means adding three rows' worth of spelling in one
   table row, in the same commit, plus tests (§7).
2. **No language mode.** There is no pragma, file extension variant, or
   `--lang` flag that changes lexing. A single file may mix spellings token
   by token (`fn যোগ(kaj: i32)` is legal, though style guides may frown).
   `--lang en|bn|banglish` selects *diagnostic message* language only.
3. **All spellings reserved everywhere.** `kaj`, `কাজ`, and `fn` are
   reserved in every file, whatever spelling the author mostly uses. So
   `gun` (Banglish for `trait`) and `map` (Banglish for `bench`) can never
   be identifiers, even in an all-English file. This is the price of
   mode-free mixing, and it is paid deliberately: it makes the
   identical-token-stream guarantee (§7.1) unconditional.
4. **Spelling-blind downstream.** AST nodes store token ID + source span,
   never the spelling. Formatters may *output* a chosen spelling
   (`pirbaba fmt --spelling bangla`) by mapping ID → spelling; that is a
   presentation choice, not a language difference.

## 2. The keyword table (complete core set, v2)

Token IDs are stable once frozen: never reused, never renumbered; new
keywords append. IDs 1–63 are keywords, 64+ are punctuation/operators and
literal/identifier classes (§4). `class` = where the keyword may appear:
**D** declaration, **S** statement, **E** expression, **T** type position,
**P** pattern, **M** modifier, **R** reserved-for-future (lexed, parser
rejects with a trilingual "not yet supported" diagnostic).

| ID | English | Bangla | Banglish | Class | Meaning |
|---:|---|---|---|---|---|
| 1 | `fn` | `কাজ` | `kaj` | D | function declaration |
| 2 | `let` | `ধরো` | `dhoro` | S | local binding |
| 3 | `mut` | `বদলযোগ্য` | `bodoljoggo` | M | mutable binding/reference |
| 4 | `const` | `ধ্রুবক` | `dhrubok` | D/M | compile-time constant |
| 5 | `static` | `স্থির` | `sthir` | D/M | static storage / `'static` lifetime |
| 6 | `struct` | `কাঠামো` | `kathamo` | D | product type |
| 7 | `enum` | `গণনা` | `gonona` | D | sum type |
| 8 | `union` | `মিলন` | `milon` | D/R | untagged union — `unsafe` only |
| 9 | `trait` | `গুণ` | `gun` | D | interface / typeclass |
| 10 | `impl` | `বাস্তবায়ন` | `bastobayon` | D | trait/type implementation block |
| 11 | `type` | `প্রকার` | `prokar` | D | type alias / associated type |
| 12 | `if` | `যদি` | `jodi` | S/E | conditional |
| 13 | `else` | `নাহলে` | `nahole` | S/E | else branch (`else if` = composition; no `elif`) |
| 14 | `match` | `মেলাও` | `melao` | S/E | pattern matching (exhaustive) |
| 15 | `for` | `জন্য` | `jonno` | S | iterator loop (`for x in xs`) |
| 16 | `while` | `যতক্ষণ` | `jotokkhon` | S | condition loop |
| 17 | `loop` | `চক্র` | `chokro` | S/E | unconditional loop (may `break` a value) |
| 18 | `break` | `থামো` | `thamo` | S/E | exit loop, optional value |
| 19 | `continue` | `এগোও` | `egoo` | S | next iteration |
| 20 | `return` | `ফেরত` | `ferot` | S/E | return from function |
| 21 | `yield` | `উৎপাদন` | `utpadon` | S/E | generator yield |
| 22 | `in` | `মধ্যে` | `moddhe` | S | `for … in …` separator |
| 23 | `where` | `যেখানে` | `jekhane` | D | generic bounds clause |
| 24 | `pub` | `প্রকাশ্য` | `prokashyo` | M | public visibility |
| 25 | `mod` | `অংশ` | `ongsho` | D | module declaration |
| 26 | `use` | `ব্যবহার` | `byabohar` | D | import |
| 27 | `as` | `হিসেবে` | `hisebe` | D/E | rename import / cast |
| 28 | `self` | `নিজে` | `nije` | E | receiver value |
| 29 | `Self` | `নিজপ্রকার` | `nijprokar` | T | receiver type |
| 30 | `super` | `ঊর্ধ্ব` | `urdhwo` | D/E | parent module path |
| 31 | `unsafe` | `অনিরাপদ` | `onirpod` | M/S/E | unsafe block/fn/impl — the only escape hatch |
| 32 | `async` | `অসমকালীন` | `osomokalin` | M | async fn/block |
| 33 | `await` | `অপেক্ষা` | `opekkha` | E | await future |
| 34 | `move` | `সরাও` | `sorao` | M/E | move-capture closure / explicit move |
| 35 | `ref` | `ধার` | `dhar` | P/M | bind by reference (borrow) |
| 36 | `true` | `সত্য` | `sottyo` | E/P | boolean literal |
| 37 | `false` | `মিথ্যা` | `mithya` | E/P | boolean literal |
| 38 | `none` | `নেই` | `nei` | E/P | `Option` empty (there is no null) |
| 39 | `some` | `আছে` | `ache` | E/P | `Option` present |
| 40 | `ok` | `ঠিক` | `thik` | E/P | `Result` success |
| 41 | `err` | `ভুল` | `bhul` | E/P | `Result` failure |
| 42 | `and` | `এবং` | `ebong` | E | logical and (alias of `&&`, same ID) |
| 43 | `or` | `অথবা` | `othoba` | E | logical or (alias of `\|\|`, same ID) |
| 44 | `not` | `নয়` | `noy` | E | logical not (alias of `!`, same ID) |
| 45 | `do` | `করো` | `koro` | S/R | reserved (do-block / do-while decision pending) |
| 46 | `defer` | `পরে` | `pore` | S | run at scope exit |
| 47 | `try` | `চেষ্টা` | `chesta` | E | `?`-style propagation block |
| 48 | `catch` | `সামলাও` | `samlao` | S/E | handle `err` from `try` |
| 49 | `finally` | `শেষে` | `sheshe` | S/R | reserved (with `defer`, may never activate) |
| 50 | `extern` | `বাইরের` | `bairer` | D/M | foreign function / block |
| 51 | `macro` | `বিস্তার` | `bistar` | D | declarative macro definition |
| 52 | `comptime` | `সংকলনকালীন` | `songkolonkalin` | M/R | compile-time evaluation (phase-gated) |
| 53 | `dyn` | `গতিশীল` | `gotishil` | T | dynamic dispatch trait object |
| 54 | `test` | `পরীক্ষা` | `porikkha` | D | test block |
| 55 | `bench` | `মাপ` | `map` | D | benchmark block |
| 56 | `goto` | `যাও` | `jao` | R | reserved permanently; never activates in safe code |
| 57 | `new` | `নতুন` | `notun` | R | reserved; allocation is via types (`Box`), not a keyword |
| 58 | `delete` | `মুছো` | `muchho` | R | reserved; ownership frees memory, no manual delete |
| 59 | `volatile` | `অস্থির` | `osthir` | M/R | reserved for MMIO inside `unsafe` |
| 60 | `inline` | `সরাসরি` | `sorasori` | M | inline hint |
| 61 | `sizeof` | `আকার` | `akar` | E | size-of expression |
| 62 | `typeof` | `প্রকারজানা` | `prokarjana` | E/T | type-of expression |
| 63 | `is` | `হয়` | `hoy` | E/P | pattern test (`x is some(v)`) |

Rules the table itself must satisfy (checked by a table-lint test, §7.3):

- **No collisions.** No spelling appears twice in its column, and no
  spelling in one column equals any spelling in another column (e.g. a
  Banglish word must not equal an English keyword). All 189 spellings are
  pairwise distinct.
- **No prefix traps in practice.** A spelling may be a prefix of an
  identifier (`kaj` ⊂ `kajal`, `কাজ` ⊂ `কাজল`) — maximal-munch identifier
  scanning handles this (§3); it may not be a prefix of another spelling
  in the same script unless the longer one is scanned first, which
  maximal munch guarantees anyway.
- **Case.** Spellings are case-sensitive and lowercase, except `Self`
  (ID 29) whose capital distinguishes type from value, mirroring Rust.
  `Fn`, `FN`, `Kaj` are ordinary identifiers, not keywords, and not
  errors. Bangla script has no case; Banglish `nijprokar` is lowercase
  because case carries no meaning there — the ID, not the casing, is the
  semantics.
- **Transliteration consistency.** Banglish is a mechanical romanisation
  of the Bangla word (ধরো→dhoro, বাস্তবায়ন→bastobayon), not a separate
  invention, so learning one column teaches the other. Exceptions must be
  listed here when approved; currently none.

### 2.1 Primitive type names (same scheme, separate ID range)

Charter rule 1 covers types too. Primitive types are reserved words with
IDs 200+ in their own table (full table belongs to the types doc; the
lexer treats them identically to keywords). Pattern for sized numerics —
the size digits are part of the spelling, in each script's own digits:

| Type | English | Bangla | Banglish |
|---|---|---|---|
| bool | `bool` | `বুলিয়ান` | `bulian` |
| char | `char` | `অক্ষর` | `okkhor` |
| str | `str` | `পাঠ্য` | `pathyo` |
| void/unit | `void` | `শূন্য` | `shunno` |
| never | `never` | `কখনোনয়` | `kokhononoy` |
| signed 8…128 | `i8 i16 i32 i64 i128` | `পূর্ণ৮ পূর্ণ১৬ পূর্ণ৩২ পূর্ণ৬৪ পূর্ণ১২৮` | `purno8 purno16 purno32 purno64 purno128` |
| unsigned 8…128 | `u8 u16 u32 u64 u128` | `ধন৮ ধন১৬ ধন৩২ ধন৬৪ ধন১২৮` | `dhon8 dhon16 dhon32 dhon64 dhon128` |
| float | `f32 f64` | `দশমিক৩২ দশমিক৬৪` | `doshomik32 doshomik64` |
| pointer-sized | `isize usize` | `পূর্ণমাপ ধনমাপ` | `purnomap dhonmap` |

Literal suffixes follow the same rule: `42i32` = `৪২পূর্ণ৩২` = `42purno32`
all lex to one integer-literal token with the same value and type tag.

## 3. Lexical grammar

Source is UTF-8. A leading BOM is stripped. Invalid UTF-8 is a hard lexer
error (L001) with byte offset — never lossy-replaced, because silently
changing bytes breaks span honesty.

```ebnf
program     = { token } EOF ;
token       = keyword | identifier | literal | punct | comment ;
keyword     = (* any spelling from §2 / §2.1, matched after NFC normalisation *) ;
identifier  = xid_start { xid_continue } ;        (* see rules below *)
xid_start   = "_" | (* Unicode XID_Start: Latin, Bangla letters, … *) ;
xid_continue= xid_start | digit | digit_bn | ZWJ | ZWNJ ;
digit       = "0".."9" ;  digit_bn = "০".."৯" ;
literal     = int_lit | float_lit | char_lit | string_lit | bool_lit ;
int_lit     = ( digit { digit | "_" } | digit_bn { digit_bn | "_" } )
              [ suffix ] ;
              (* also 0x / 0o / 0b prefixes, ASCII digits only after prefix *)
float_lit   = digits "." digits [ ("e"|"E") ["+"|"-"] digits ] [ suffix ] ;
char_lit    = "'" ( char - "'" - "\" | escape ) "'" ;
string_lit  = '"' { char - '"' - "\" | escape } '"' ;
escape      = "\" ( "n" | "t" | "r" | "0" | "\" | "'" | '"' | "u{" hex+ "}" ) ;
comment     = "//" { any - newline }
            | "/*" { comment | any } "*/" ;       (* block comments nest *)
```

Identifier & keyword-matching rules:

1. **Maximal munch.** Scan the longest identifier first, then look it up
   in the keyword table. `kajal`, `kaj1`, `কাজল`, `ধরো২` are identifiers;
   only an exact whole-word match is a keyword.
2. **NFC normalisation for matching only.** The scanned word is
   NFC-normalised before table lookup, so canonically-equivalent Bangla
   spellings (e.g. য় as য় vs য+়) match the same keyword. The original
   bytes and span are preserved untouched; normalisation never rewrites
   source. Identifiers are compared by NFC form for name resolution, so
   two visually identical names cannot be two different variables.
3. **ZWJ/ZWNJ** (U+200D/U+200C) are allowed *inside* identifiers (Bangla
   conjunct control) but not as the first character, and they are
   significant: `কাজ` with an inserted ZWNJ is an identifier, not the
   keyword — keyword spellings contain no joiner controls, and inserting
   one is the documented way to use a keyword-looking name if ever needed
   (discouraged; rename instead).
4. **Digits.** Bangla digits are full citizens: `৪২` is the integer 42,
   identifiers may continue with them (`x২`), but no identifier may
   *start* with a digit in either script. Mixing scripts inside one
   numeric literal (`৪2`) is error L002 — pick one script per literal.
5. **No raw-identifier escape.** There is no `r#fn` equivalent in v2 core.
   Reserved means reserved; rename the variable. (Revisit only with a
   trilingual escape design, not an English-only one.)

Punctuation/operator tokens (IDs 64+, spelling-neutral symbols — symbols
need no translation): `( ) [ ] { } , ; : :: . .. ..= -> => = == != < <= >
>= + - * / % & && | || ^ ! ~ << >> += -= *= /= %= &= |= ^= <<= >>= ? @ #
$ _` (wildcard). `and`/`or`/`not` (IDs 42–44) are keyword aliases emitting
the **same IDs as `&&`/`||`/`!`** respectively — wait, no: they emit IDs
42/43/44, and the parser treats 42≡`&&` etc. as synonyms at one grammar
position. (Decided this way so token dumps stay unambiguous about what the
author wrote, while semantics stay single-sourced in the parser. The
identical-stream test in §7.1 therefore compares keyword-for-keyword
translations, and a separate test asserts `and`-form and `&&`-form parse
to identical ASTs.)

Whitespace: space, tab, CR, LF, and Unicode space separators are skipped;
newlines are not significant (semicolons terminate statements; the parser
doc owns any semicolon-insertion decision — the lexer emits no implicit
tokens). Shebang `#!…` on line 1 only is skipped as a comment.

## 4. Token representation

```text
Token { id: u16,            // §2 / §3 tables; 0 = EOF, 1..=63 keywords
        span: (u32, u32),   // byte offset + byte length into source
        kind_data: u32 }    // literal payload index / interned ident id, else 0
```

- **Zero-copy.** Tokens borrow the source buffer; identifier text and
  string contents are slices, interned only when the parser asks.
- **Spans are byte offsets** (exact, script-independent). Line/column for
  diagnostics are derived: column counted in Unicode scalar values from
  line start (documented, so Bangla combining marks count individually —
  grapheme-cluster columns are a possible later refinement, not v2).
- **No null token.** EOF is ID 0, always emitted exactly once, always
  last. Lexer errors produce a diagnostic and a recovery token stream
  (skip to next plausible boundary), never a crash, never a null.
- Single pass, O(n), no backtracking, no regex engine. Keyword lookup is
  one hash-table probe over the 189+ spellings keyed by NFC bytes.

## 5. Reserved-word rules (summary)

1. All 189 keyword spellings + primitive-type spellings are hard-reserved
   in all files: they cannot name variables, functions, fields, variants,
   labels, modules, macros, or type parameters. No contextual keywords —
   a word is reserved or it is not; context-dependent reservation would
   make the three spellings drift apart in edge cases.
2. `R`-class words (`goto`, `delete`, `new`, `finally`, `do`, `comptime`,
   `volatile`, `union` outside `unsafe`) lex to their IDs and the parser
   rejects them with a specific trilingual diagnostic ("`goto`/`যাও`/`jao`
   is reserved and not part of Pirbaba — use `loop`/`চক্র`/`chokro`"),
   never a generic "unexpected token".
3. Future keywords may only be added by appending a full 1:1:1 row;
   taking over a previously-legal identifier spelling is a breaking
   change requiring a major version and a migration note in all three
   languages.

## 6. Grammar positions (parser-facing sketch)

The parser grammar references token IDs/names, never spellings — this is
what makes one parser serve three languages:

```ebnf
fn_decl   = [pub] [async] [unsafe] [extern] "fn" IDENT
            "(" [params] ")" [ "->" type ] [where_clause] block ;
binding   = "let" ["mut"] pattern [":" type] ["=" expr] ";" ;
if_expr   = "if" expr block [ "else" (if_expr | block) ] ;
for_stmt  = "for" pattern "in" expr block ;
match_expr= "match" expr "{" { pattern ["if" expr] "=>" expr "," } "}" ;
try_expr  = "try" block "catch" pattern block ;
```

(Full grammar lives in the parser doc; this sketch exists to pin which
IDs the lexer must distinguish.)

## 7. Acceptance tests (to write with the lexer; none exist yet)

### 7.1 Identical token stream — the headline test

The same program in three spellings (identifiers and literal *values*
held constant; only keywords translated) must produce identical token ID
sequences and identical literal values. Spans will differ (Bangla bytes
are longer) and are excluded from comparison; ID sequence + payload is
the contract.

```pirbaba
// English
fn jog(a: i32, b: i32) -> i32 {
    let mut total = 0;
    let mut i = 0;
    while i < b {
        total = total + a;
        i = i + 1;
    }
    if total > 100 { return 100; } else { return total; }
}
```
```pirbaba
// Bangla script — identifiers unchanged, keywords + types translated
কাজ jog(a: পূর্ণ৩২, b: পূর্ণ৩২) -> পূর্ণ৩২ {
    ধরো বদলযোগ্য total = ০;
    ধরো বদলযোগ্য i = ০;
    যতক্ষণ i < b {
        total = total + a;
        i = i + ১;
    }
    যদি total > ১০০ { ফেরত ১০০; } নাহলে { ফেরত total; }
}
```
```pirbaba
// Banglish
kaj jog(a: purno32, b: purno32) -> purno32 {
    dhoro bodoljoggo total = 0;
    dhoro bodoljoggo i = 0;
    jotokkhon i < b {
        total = total + a;
        i = i + 1;
    }
    jodi total > 100 { ferot 100; } nahole { ferot total; }
}
```

Expected: three token dumps, byte-identical after removing spans.
A fourth, deliberately mixed-spelling version must also match.

### 7.2 Per-keyword and edge tests

- Table-driven: for every row of §2/§2.1, lex each spelling alone →
  same ID; lex each spelling as a variable name (`let kaj = 1;`,
  `ধরো কাজ = ১;`, `let কাজ = 1;`) → reserved-word diagnostic in all
  three diagnostic languages.
- Prefix identifiers: `kajal`, `kaj1`, `কাজল`, `fnord`, `ধরো২` lex as
  identifiers. Case: `Kaj`, `FN` are identifiers; `Self` is ID 29,
  `self` is ID 28, `SELF` is an identifier.
- NFC: keyword written in NFD bytes still lexes to its ID; span covers
  the original bytes.
- ZWNJ: `কা‌জ` (with ZWNJ) is an identifier, not ID 1.
- Literals: `42`, `৪২`, `42i32`, `৪২পূর্ণ৩২`, `42purno32` → same value;
  `৪2` → L002; `0xFF`, `1_000_000`, `১_০০০` values checked.
- Keywords inside strings/comments (`"fn কাজ kaj"`, `// fn`) produce no
  keyword tokens. Nested block comments nest. Unterminated string/comment
  → diagnostic, recovery, no crash.
- Maximal munch operators: `a<<=2`, `x..=y`, `a::b`, `->`, `=>` tokenise
  as single tokens; `a < < b` does not.
- Invalid UTF-8, lone BOM mid-file, identifier starting with Bangla digit
  → diagnostics with correct byte offsets.
- Fuzz: random byte soup and mutated valid programs — lexer always
  terminates, always ends with exactly one EOF, spans always in-bounds
  and non-overlapping, no panic/OOB (see §8.2).

### 7.3 Table-lint test

A test parses §2's table (or its machine-readable twin, to be generated
from one source of truth) and asserts: 63 rows, 189 spellings, pairwise
distinct, every Banglish spelling ASCII-only, every Bangla spelling in
the Bengali block (plus digits where specified), IDs contiguous and
stable against a checked-in snapshot.

## 8. Verification criteria for the three charter pillars

No claim without numbers (charter rule 2). Until the measurements below
exist in a committed results table, the correct statement is
"unverified", for all three.

### 8.1 Fast as C (runtime) — lexer slice

The lexer does not run user programs, so its runtime criterion is
*throughput and allocation discipline*, with program-speed benchmarks
owned by the codegen docs:

- Lexer throughput measured on a fixed corpus (the §7.1 program scaled,
  plus a ≥1 MB generated source mixing all three spellings): report
  MB/s, median of ≥30 runs, machine + compiler + flags recorded.
  **Target:** within 2× of a reference hand-written C lexer for the same
  token set, measured the same way on the same machine — or the gap is
  reported, not hidden.
- Zero heap allocations per token in the hot loop (counted via allocator
  instrumentation in test builds); token buffer is one growable array.
- Program-level "fast as C" (fib, sieve, matmul, hashmap, string scan vs
  `gcc -O2`, geomean ratio, target ≤ 1.10) is defined in the codegen
  doc; this doc only guarantees the lexer adds no per-token overhead
  that could compromise it (fixed 12-byte token, no spelling strings in
  the AST).

### 8.2 Memory-safe as Rust — lexer slice

- Lexer written to the same rules it tokenises: no null (EOF is a value),
  every span bounds-checked against source length before slicing,
  `unsafe` (অনিরাপদ/onirpod) confined to audited spots with a written
  safety argument each — in the assembly bootstrap seed, the equivalent
  is explicit bounds checks before every source read, reviewed per
  routine.
- Fuzz gate (§7.2) must pass with zero crashes/OOB on ≥10⁶ mutated
  inputs before the lexer is called done; any crash is a release
  blocker, not a known issue.
- Ownership/borrow checking of user programs is the type-checker doc's
  burden; this doc's contribution is that `mut`/`ref`/`move`/`unsafe`
  are distinct IDs from day one, so safety syntax can never be confused
  across spellings.

### 8.3 Compile-fast as Go — lexer slice

- Lexing is single-pass O(n) with one hash probe per identifier; no
  backtracking, no per-file language detection pass.
- Measured end-to-end once a compiler exists: cold and warm compile of
  hello-world, a 10k-line and a 100k-line generated program, vs
  `go build` of equivalent Go programs, same machine, median of ≥10.
  **Target:** geomean compile-time ratio ≤ 1.5× Go. Lexer-only share of
  compile time reported separately so a slow later phase cannot hide
  behind a fast lexer, or vice versa.

## 9. Open questions for the user

1. Word choices: `ধরো` (dhoro) for `let` vs `ধরি` (dhori); `গুণ` (gun)
   for `trait` vs `বৈশিষ্ট্য` (boishishtyo, longer but clearer);
   `অংশ` (ongsho) for `mod`; `মেলাও` (melao) for `match`. Any of these
   can change freely *before* ID freeze; after freeze, spelling changes
   are breaking changes.
2. Should `and`/`or`/`not` exist at all, or symbols only (`&&`/`||`/`!`)?
   They are in the table because Bangla/Banglish readers may prefer words;
   dropping them is a 3-row deletion now, impossible later.
3. Column counting: Unicode scalars (specified) vs grapheme clusters
   (nicer for Bangla conjuncts, costlier). Diagnostics only.

## 10. Non-goals of this slice

Parser grammar beyond §6, type checking, ownership/borrow rules, codegen,
stdlib/builtin names (same 1:1:1 scheme, own doc), formatter spelling
output, and any implementation. This file is the contract those slices
build against.
