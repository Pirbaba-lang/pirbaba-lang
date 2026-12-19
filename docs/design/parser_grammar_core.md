# Pirbaba v2 — 11: Parser Grammar Core

**Status: SPEC / DESIGN ONLY — UNIMPLEMENTED.** No parser, lexer, or AST
code exists for this slice in the v2 restart. Nothing in this document
has been built, run, or verified. Every claim below is a requirement
for a future implementation, not a description of working software.
Acceptance criteria (§9) are gates to pass later, not results.

**Scope:** the core grammar only — compilation-unit items, function
definitions, and statements — in EBNF, with trilingual keywords
(English / Bangla script / Banglish roman) feeding the *same*
productions. Expressions, types, patterns, generics, macros, modules,
and attributes are referenced as non-terminals owned by sibling slices
and are not defined here beyond the minimum needed to close the
grammar. Where a sibling non-terminal is used, this document states
the contract it must satisfy (entry token, terminator) so the core
grammar is implementable without guessing.

**Standing user law honoured:** *“English bangla ebong banglish sob
same to same hote hobe”* — full parity across the three spellings, not
a keyword subset. §3 makes that parity structural: one production set,
three lexical spellings per keyword, one AST.

---

## 1. Design goals

1. **One grammar, three spellings.** There is exactly one set of
   productions. A keyword is a *token kind*; English, Bangla-script,
   and Banglish are three surface spellings of the same token kind,
   resolved in the lexer. The parser never sees which spelling was
   used. Parity is therefore guaranteed by construction, not by
   maintaining three grammars that can drift.
2. **Same AST, byte-for-byte modulo spans.** The same program written
   in any spelling (or mixed spellings, §3.4) must produce an AST
   that is identical except for source-span offsets. This is the
   headline acceptance test (§9.1).
3. **LL-friendly, no backtracking.** The core grammar is designed so
   a hand-written recursive-descent parser needs at most 2 tokens of
   lookahead (the one hard case is §6.4, expression-statement vs.
   struct-literal / block ambiguity, resolved by a stated rule, not
   by backtracking). No production requires unbounded lookahead.
4. **Semicolons: explicit, with one stated elision rule.** Statements
   end with `;` except block-like statements (§6.3). No automatic
   semicolon insertion based on newlines — newlines are whitespace.
   This keeps Bangla/Banglish formatting habits from changing meaning.
5. **Error recovery is part of the grammar.** Every production lists
   its synchronisation tokens (§8). A parser that aborts on the first
   error does not satisfy this spec.
6. **Spans on every node.** Every AST node carries a source span
   (byte range + file id). Diagnostics (§8) and the parity test
   (§9.1, which compares ASTs *ignoring* spans) both depend on this.

Non-goals for this slice: precedence/associativity tables (expression
slice), type grammar (type slice), pattern grammar (pattern slice),
visibility/attribute semantics, name resolution, type checking. The
parser produces a *syntactic* AST only; it must not resolve names,
infer types, or reject semantically-invalid-but-syntactically-valid
programs.

---

## 2. Notation

EBNF conventions used throughout:

| Notation | Meaning |
|---|---|
| `x ::= y` | production |
| `a b` | sequence |
| `a \| b` | alternation |
| `a?` | optional (0 or 1) |
| `a*` | zero or more |
| `a+` | one or more |
| `( … )` | grouping |
| `"fn"` | literal token spelling (canonical English shown) |
| `IDENT`, `INT_LIT`, … | lexical token kinds (lexer slice) |
| `(* … *)` | comment on the grammar, not source syntax |

Keyword literals are written once, in English, in the productions.
§3.2 gives the Bangla and Banglish spelling of every keyword literal
used here; each row is one token kind with three spellings. A literal
in a production means “the token kind whose English spelling is
this”, never “this exact text”.

Terminals owned by the lexer slice and assumed here: `IDENT`
(including Bangla-script and Banglish identifiers), literals
(`INT_LIT`, `FLOAT_LIT`, `STRING_LIT`, `CHAR_LIT`, `BOOL_LIT`),
punctuation `( ) { } [ ] , ; : :: -> => = < > . .. ...` etc.,
`EOF`. The lexer must already have stripped comments and whitespace
(but retained spans) before the parser runs.

---

## 3. Trilingual keywords: same productions

### 3.1 Mechanism

The lexer maps each of the three spellings to one `TokenKind`. E.g.
`fn`, `কাজ`, and `kaj` all lex as `TokenKind::Fn`. The parser matches
on `TokenKind` only. Consequences that are **required**, not
incidental:

- The parser source contains no spelling strings.
- Adding a fourth spelling later is a lexer-table change only.
- A program may mix spellings freely (§3.4); there is no per-file
  “language mode” flag, pragma, or extension distinction. One file
  extension, one grammar.

### 3.2 Keyword table (this slice)

Every keyword literal appearing in §5–§6, with all three spellings.
Bangla spellings are ordinary Bangla words chosen for meaning, not
transliterations of English; Banglish is the roman spelling of the
Bangla word (so Bangla↔Banglish is learnable as one word, two
scripts), except where noted. Final spellings are subject to the
user's ruling; changing a spelling changes this table and the lexer
table, never a production.

| Token kind | English | Bangla | Banglish | Used in |
|---|---|---|---|---|
| `Fn` | `fn` | `কাজ` | `kaj` | function item |
| `Let` | `let` | `ধরো` | `dhoro` | let statement |
| `Mut` | `mut` | `বদলযোগ্য` | `bodoljoggo` | binding / param / self |
| `Const` | `const` | `ধ্রুব` | `dhrubo` | const item |
| `Static` | `static` | `স্থির` | `sthir` | static item |
| `Struct` | `struct` | `কাঠামো` | `kathamo` | struct item |
| `Enum` | `enum` | `বিকল্প` | `bikalpo` | enum item |
| `Trait` | `trait` | `গুণ` | `gun` | trait item |
| `Impl` | `impl` | `রূপায়ণ` | `rupayon` | impl item |
| `Type` | `type` | `ধরন` | `dhoron` | type alias item |
| `Mod` | `mod` | `অংশ` | `ongsho` | module item |
| `Use` | `use` | `আনো` | `ano` | use item |
| `Pub` | `pub` | `প্রকাশ্য` | `prokashyo` | visibility |
| `Return` | `return` | `ফেরত` | `ferot` | return statement |
| `If` | `if` | `যদি` | `jodi` | if expression-statement |
| `Else` | `else` | `নাহলে` | `nahole` | else branch |
| `Match` | `match` | `মেলাও` | `melao` | match |
| `While` | `while` | `যতক্ষণ` | `jotokkhon` | while loop |
| `For` | `for` | `প্রতিটি` | `protiti` | for loop |
| `In` | `in` | `মধ্যে` | `moddhe` | for-loop separator |
| `Loop` | `loop` | `ঘুরো` | `ghuro` | loop |
| `Break` | `break` | `থামো` | `thamo` | break statement |
| `Continue` | `continue` | `চলো` | `cholo` | continue statement |
| `SelfTy` | `Self` | `নিজে` | `nije` | self type (type slice) |
| `SelfVal` | `self` | `আমি` | `ami` | self parameter |
| `Super` | `super` | `উপর` | `upor` | path segment (path slice) |
| `Crate` | `crate` | `মূল` | `mul` | path segment / visibility |
| `As` | `as` | `হিসেবে` | `hishebe` | use renaming / cast |
| `Where` | `where` | `যেখানে` | `jekhane` | where clause |
| `Async` | `async` | `অপেক্ষাহীন` | `opekkhahin` | async fn/block |
| `Await` | `await` | `অপেক্ষা` | `opekkha` | await (expression slice) |
| `Move` | `move` | `সরাও` | `shorao` | closure capture (expr slice) |
| `Unsafe` | `unsafe` | `ঝুঁকিপূর্ণ` | `jhukipurno` | unsafe fn/block |
| `Extern` | `extern` | `বাইরের` | `bairer` | extern block/fn |
| `Ref` | `ref` | `ধার` | `dhar` | pattern binding (pattern slice) |
| `Dyn` | `dyn` | `চলমান` | `choloman` | dyn trait (type slice) |
| `True`/`False` | `true`/`false` | `সত্য`/`মিথ্যা` | `shotto`/`mittha` | bool literals |

Rules for the table:

- **Reserved in all three spellings.** None of the 3×N spellings may
  be used as an identifier, in any spelling. `kaj` is reserved even
  in an otherwise-English file. (Contextual keywords, §3.3, are the
  only exception.)
- **No spelling is a prefix-ambiguous trap:** the lexer matches whole
  identifier-shaped runs first, then looks up the keyword table, so
  `kajol` is an identifier, never `kaj` + `ol`. Same for Bangla:
  keyword match is on the whole grapheme-cluster run the lexer
  tokenises as one word (lexer slice owns segmentation; this slice
  requires only that lookup is whole-token).
- **Case:** English and Banglish spellings are lower-case and
  case-sensitive (`Fn`, `Kaj` are identifiers). Bangla has no case.
  `Self`/`নিজে`/`nije` is the one capitalised-English keyword.
- **Diagnostics speak the user's spelling.** An error message that
  names a keyword must render it in the spelling the user actually
  wrote at that span (the token retains its source text), e.g.
  “expected `;` after `ধরো` binding”, not the English canonical.
  Where no user spelling exists (expected-but-absent keyword), use
  the spelling family of the nearest preceding keyword token in the
  file, defaulting to English. This is a parser requirement, tested
  in §9.4.

### 3.3 Contextual keywords

A small set of words are keywords only in specific productions and
remain usable as identifiers elsewhere. Each still has three
spellings, recognised contextually by the parser comparing identifier
text against all three:

| Contextual | English | Bangla | Banglish | Context |
|---|---|---|---|---|
| `union` | `union` | `মিলন` | `milon` | item start, followed by IDENT |
| `macro_rules` | `macro_rules` | `নিয়ম_বানাও` | `niyom_banao` | item start, followed by `!` |
| `raw` | `raw` | `কাঁচা` | `kancha` | raw pointer type (type slice) |

The parser must implement these by lookahead (identifier text +
following token), never by reserving the words in the lexer.

### 3.4 Mixed-spelling programs

Mixing is legal everywhere, with no diagnostic, not even a warning:

```pirbaba
কাজ main() {
    ধরো x = 1;
    let y = x + 1;
    ferot;
}
```

This must parse to the same AST as the all-English and all-Bangla
versions (§9.1). Style lints about mixing, if ever wanted, belong to
a lint slice, not the parser.

### 3.5 What parity does *not* cover here

Identifiers, string contents, and comments are user text and are not
translated. Standard-library names (e.g. `println`) are library
surface, owned by the std slice; this grammar slice neither requires
nor forbids trilingual std aliases, but notes that grammar parity
without std parity would break the user's “same to same” law at the
program level — flagged as a cross-slice dependency for the
integrator, not silently assumed solved.

---

## 4. AST shape (syntactic)

Node kinds this slice produces (fields abbreviated; every node has
`span`):

```
Module      { items: Vec<Item> }
Item        = Fn(FnItem) | Const | Static | Struct | Enum | Trait
            | Impl | TypeAlias | Mod | Use | ExternBlock | MacroCall
FnItem      { vis, qualifiers, name, generics, params, ret_ty,
              where_clause, body: Option<Block> }
Param       = SelfParam | TypedParam { pat, ty }
Block       { stmts: Vec<Stmt>, tail: Option<Expr> }
Stmt        = Let | Item(Item) | ExprStmt { expr, semi: bool }
LetStmt     { pat, ty: Option<Type>, init: Option<Expr>,
              else_block: Option<Block> }
```

`Item` inside a block is a first-class statement (§6.2): items may be
declared in function bodies, as in Rust, and are scoped to the block
(semantics owned by the resolver slice; the parser only nests them).

The AST must be **spelling-free**: no node stores which spelling a
keyword used. (Spans point into source, from which spelling can be
recovered for diagnostics, but the tree itself does not record it.)
This is what makes the §9.1 equality test meaningful.

---

## 5. Items

```ebnf
Module        ::= InnerAttr* Item* EOF

Item          ::= OuterAttr* Vis? ItemKind
Vis           ::= "pub" ( "(" ( "crate" | "super" | "in" Path ) ")" )?

ItemKind      ::= FnItem | ConstItem | StaticItem | StructItem
                | EnumItem | TraitItem | ImplItem | TypeAliasItem
                | ModItem | UseItem | ExternBlock | MacroItem

FnItem        ::= FnQualifiers "fn" IDENT GenericParams?
                  "(" Params? ")" ( "->" Type )? WhereClause?
                  ( Block | ";" )
FnQualifiers  ::= "const"? "async"? "unsafe"? ( "extern" STRING_LIT? )?

ConstItem     ::= "const" IDENT ":" Type "=" Expr ";"
StaticItem    ::= "static" "mut"? IDENT ":" Type "=" Expr ";"

StructItem    ::= "struct" IDENT GenericParams? WhereClause?
                  ( StructFields | TupleFields ";" | ";" )
StructFields  ::= "{" ( StructField ( "," StructField )* ","? )? "}"
StructField   ::= OuterAttr* Vis? IDENT ":" Type
TupleFields   ::= "(" ( Vis? Type ( "," Vis? Type )* ","? )? ")"

EnumItem      ::= "enum" IDENT GenericParams? WhereClause?
                  "{" ( Variant ( "," Variant )* ","? )? "}"
Variant       ::= OuterAttr* IDENT
                  ( StructFields | TupleFields )?
                  ( "=" Expr )?        (* discriminant, expr slice *)

TraitItem     ::= "unsafe"? "trait" IDENT GenericParams?
                  ( ":" TypeBounds )? WhereClause?
                  "{" AssocItem* "}"
AssocItem     ::= OuterAttr* ( FnItem | TypeAliasItem | ConstItem )
                  (* FnItem here may end in ";" = no default body *)

ImplItem      ::= "unsafe"? "impl" GenericParams?
                  ( "!"? Type "for" )? Type WhereClause?
                  "{" AssocItem* "}"
                  (* "for" is the For token reused; see note *)

TypeAliasItem ::= "type" IDENT GenericParams?
                  ( "=" Type )? WhereClause? ";"
                  (* "=" Type absent only inside TraitItem *)

ModItem       ::= "mod" IDENT ( ";" | "{" InnerAttr* Item* "}" )
UseItem       ::= "use" UseTree ";"
UseTree       ::= Path ( "::" ( "*" | "{" UseTreeList? "}" ) )?
                | Path "as" ( IDENT | "_" )
UseTreeList   ::= UseTree ( "," UseTree )* ","?

ExternBlock   ::= "extern" STRING_LIT? "{" ExternItem* "}"
ExternItem    ::= OuterAttr* Vis? ( FnItem | StaticItem | TypeAliasItem )
                  (* FnItem here must end in ";" *)

MacroItem     ::= Path "!" ( IDENT? MacroDelim )
MacroDelim    ::= "(" TokenTree* ")" | "[" TokenTree* "]"
                | "{" TokenTree* "}"
```

Notes and rulings:

- **`for` in `impl … for …`** reuses the `For` token kind
  (`for`/`প্রতিটি`/`protiti`). This is deliberate: one token, two
  productions, disambiguated by position. The Bangla reading
  “`রূপায়ণ … প্রতিটি …`” is awkward; if the user prefers a dedicated
  keyword (e.g. `জন্য`/`jonno`), that is a table change in §3.2 plus
  one token kind — flagged as an open ruling (§10), not decided here.
- **Qualifier order is fixed** (`const async unsafe extern`, as
  Rust). Wrong order is a parse error with a diagnostic naming the
  expected order in the user's spelling family (§3.2). Free order
  was rejected: fixed order keeps lookahead at 1 and matches Rust,
  easing the §9.5 comparison.
- **`FnItem` ending in `;`** is legal only in `TraitItem` and
  `ExternBlock`. The parser accepts it syntactically everywhere the
  production appears and lets a later validation pass reject it
  elsewhere with a targeted diagnostic — or the parser tracks
  context and errors immediately. Either satisfies this spec; the
  diagnostic text and span are specified in §8, the mechanism is
  not.
- **Visibility on `ImplItem`/`TraitItem` members:** `Vis?` is in
  `Item`, so `pub impl` parses syntactically; semantic rejection is
  a later pass. Same principle as above: parser permissive,
  validator precise. The one exception: `Vis` before `ExternBlock`
  contents follows `ExternItem` as written.
- **Trailing commas** are allowed in every comma list in this
  grammar (fields, variants, params §6.1, use lists). No list in the
  core grammar forbids a trailing comma.
- **`GenericParams`, `WhereClause`, `Type`, `TypeBounds`, `Path`,
  `OuterAttr`, `InnerAttr`, `TokenTree`** are sibling-slice
  non-terminals. Contracts: `GenericParams` starts with `<` and is
  self-terminating; `WhereClause` starts with `Where` and ends
  before `{`, `;`, or `=` at the same nesting; `Type` must not
  consume a following `{` that opens a body (the struct-literal
  ambiguity, §6.4, applies to types in return position too and is
  resolved by the same rule).

---

## 6. Functions and statements

### 6.1 Parameters

```ebnf
Params        ::= Param ( "," Param )* ","?
Param         ::= SelfParam | TypedParam
SelfParam     ::= OuterAttr* ( "mut"? "self"
                | "&" Lifetime? "mut"? "self"
                | "self" ":" Type )
TypedParam    ::= OuterAttr* Pat ":" Type
                (* Pat may be a plain IDENT; "_" allowed *)
```

`self`/`আমি`/`ami` is the `SelfVal` token. A `SelfParam` is legal
only as the first parameter; a later `self` is a parse-level error
(diagnostic §8) because it can never be valid and early, precise
errors beat validator round-trips here. Variadic `...` is **not** in
the core grammar; if FFI needs it, the extern/FFI slice adds it to
`Params` in `ExternBlock` context only. Recorded so its absence is a
decision, not an oversight.

### 6.2 Blocks and statements

```ebnf
Block         ::= "{" InnerAttr* Stmt* TailExpr? "}"
Stmt          ::= ";"                       (* empty statement *)
                | LetStmt
                | Item                      (* nested item, §4 *)
                | ExprStmt
LetStmt       ::= "let" Pat ( ":" Type )?
                  ( "=" Expr ( "else" Block )? )? ";"
ExprStmt      ::= Expr ";"                  (* semi = true  *)
                | BlockLikeExpr             (* semi = false, §6.3 *)
TailExpr      ::= Expr                      (* no ";", block value *)
```

- The **tail expression** is an `Expr` not followed by `;`
  immediately before `}`. Distinguishing `ExprStmt` from `TailExpr`
  is 1-token lookahead after parsing the expression: `;` → statement,
  `}` → tail. Anything else is an error (§8).
- **`let … else`** requires the `else` block to diverge semantically
  (return/break/continue/panic); the parser only requires it to be a
  `Block`. Divergence checking is a later pass.
- **`let` without initialiser** (`let x: i32;`) is syntactically
  legal; definite-assignment checking is a later pass.
- **Empty statements** (`;;`) are legal and produce no AST node.
  (C allows them; Rust warns. Parser accepts, lint slice may warn.)

### 6.3 Block-like expressions as statements

```ebnf
BlockLikeExpr ::= Block
                | IfExpr | MatchExpr | WhileExpr | ForExpr
                | LoopExpr | UnsafeBlock | AsyncBlock
                (* forms defined in the expression slice;
                   heads: "if" "match" "while" "for" "loop"
                   "unsafe" "{" / "async" "{" / "{" *)
```

A block-like expression used as a statement needs no `;`. If a `;`
follows it anyway, it is consumed as an empty statement — always
legal, never an error. Conversely, a non-block-like expression
statement **must** have `;` (unless it is the tail). This is the
Rust rule, adopted unchanged: it is the rule that makes
`if c { … } else { … }` followed by another statement unambiguous
without newline sensitivity.

`IfExpr` etc. are expression-slice productions; the contract this
slice imposes: each must be *self-terminating* — after parsing one,
the next token unambiguously starts a new statement, is `;`, `}`,
or `else` (only immediately after an if-block). In particular
`else` binds to the nearest unmatched `if` (standard dangling-else
rule), and the expression slice must not define an `else`-less form
that leaves a following `else` ambiguous.

### 6.4 The struct-literal / block ambiguity (stated rule)

In statement position and in the condition of `if`/`while`/`for`/
`match`, an expression of the form `Path { … }` is ambiguous:
struct literal, or path followed by a block? **Rule (Rust's,
adopted):** in these positions, struct literals are not parsed;
`{` begins a block. A struct literal there must be parenthesised.
The expression slice must expose a “no-struct-literal” parsing mode
for these positions; this slice requires the mode to exist and
lists the positions: `ExprStmt` head, `TailExpr` is *not* restricted
(tail position has no following block to confuse), conditions of
`if`/`while`, scrutinee of `match`, iterator of `for`, and the
`let … else` initialiser is *not* restricted (`else` disambiguates).
Getting this list wrong is the classic source of “expected `;`”
cascades, so §9.2 includes a test per position.

### 6.5 Control-flow statements

`return`/`break`/`continue` are expressions in the expression slice
(they can appear as `let x = return 1;`), so they reach statement
position through `ExprStmt` and take the usual `;`. Their forms, for
reference (owned by the expression slice):

```ebnf
ReturnExpr    ::= "return" Expr?
BreakExpr     ::= "break" Lifetime? Expr?   (* label = Lifetime token *)
ContinueExpr  ::= "continue" Lifetime?
```

Labels reuse the `Lifetime` token kind (`'a`); whether Bangla/Banglish
labels get a distinct spelling form is a lexer-slice question,
flagged in §10. `break` with a value is legal only in `loop`
(semantic check, later pass); the parser accepts it anywhere.

---

## 7. Worked example (all three spellings, one AST)

English:

```pirbaba
pub fn area(w: i32, h: i32) -> i32 {
    let a = w * h;
    if a > 100 { return 100; }
    a
}
```

Bangla:

```pirbaba
প্রকাশ্য কাজ area(w: i32, h: i32) -> i32 {
    ধরো a = w * h;
    যদি a > 100 { ফেরত 100; }
    a
}
```

Banglish:

```pirbaba
prokashyo kaj area(w: i32, h: i32) -> i32 {
    dhoro a = w * h;
    jodi a > 100 { ferot 100; }
    a
}
```

Required AST (identical for all three, spans aside):

```
Module
└─ Item::Fn  vis=pub name=area
   ├─ params: [w: i32, h: i32]   ret: i32
   └─ body: Block
      ├─ Stmt::Let  pat=a  init=(w * h)
      ├─ Stmt::Expr If(cond=(a > 100),
      │               then=Block[Stmt::Expr(Return(100), semi=true)],
      │               else=None)  semi=false
      └─ tail: Expr::Path(a)
```

Identifiers (`area`, `w`, `h`, `a`) and type names (`i32`) are the
same in all three because they are user/library names, not keywords
(§3.5). A fully-Bangla-identifier variant must also parse, but is a
different program text with different names, so it is not part of
the same-AST test.

---

## 8. Diagnostics and error recovery

Requirements on the future parser:

1. **Never panic, never loop.** Any token stream produces either an
   AST (possibly partial, with error nodes) plus diagnostics, or
   diagnostics alone. Fuzzing gate in §9.3.
2. **Synchronisation sets.** On error inside an item, skip to the
   next token that can start an item (`Fn`, `Struct`, …, `Pub`,
   outer-attr start, `}` at module depth, `EOF`) and resume.
   Inside a block, skip to `;` (consume it), `}`, or a statement-
   starting keyword (`Let`, item starters, block-like heads).
   One bad item must not swallow the rest of the file; §9.2 tests
   that items after an error still parse.
3. **Expected-set messages.** Every error states what was expected
   and what was found, with the found token rendered as written and
   expected keywords rendered per §3.2's spelling rule. Span points
   at the offending token; for a missing `;`/`}` at EOF, span is the
   last token, with a secondary span on the opener.
4. **No cascade duplicates.** Recovery must suppress follow-on
   errors caused by the same mistake (standard technique: don't
   report a second error at a token already consumed by recovery).
   Tested by error-count assertions in §9.2, not by eyeballing.
5. **Specific diagnostics** (minimum set, exact wording is the
   implementer's, content is not):
   - missing `;` after let/expression statement;
   - `self` not in first parameter position;
   - function body `;` outside trait/extern context;
   - qualifier out of order (§5);
   - unclosed `{`/`(`/`[` (span: opener + EOF);
   - keyword used as identifier — message must name all three
     spellings as reserved, since the user may not know the word
     they used is a keyword in another spelling family. E.g. using
     `kaj` as a variable name in an English file: “`kaj` is a
     keyword (fn / কাজ / kaj) and cannot be used as a name.”

---

## 9. Test plan and acceptance criteria

All tests below are **to be written with the implementation**; none
exist yet. “Acceptance” means every item in §9.1–§9.4 passes and
§9.5's comparison is documented. Partial passage is reported as
partial, with counts — never rounded up to “done”.

### 9.1 Trilingual parity (headline gate)

- A corpus of ≥ 50 programs covering every production in §5–§6 at
  least once, each written in all three spellings (150 files,
  generated from one template per program by keyword substitution
  so the three versions cannot drift by hand).
- For each triple: parse all three, serialise ASTs with spans
  stripped, assert byte-identical serialisations.
- Plus ≥ 10 mixed-spelling variants (§3.4) asserting the same.
- Plus a negative corpus: each keyword spelling used as an
  identifier (3 × N cases) must be rejected with the §8.5
  diagnostic; contextual keywords (§3.3) used as identifiers must
  be accepted.

### 9.2 Grammar coverage

- One positive test per production and per optional/alternative
  branch (qualifier combinations, all `Vis` forms, tuple/unit/
  struct structs, enum variant shapes, `let`-else, tail vs. `;`,
  block-like statement with and without `;`, nested items in
  blocks, empty statements, trailing commas everywhere).
- §6.4 ambiguity: one test per listed position, both the
  restricted form (block reading) and the parenthesised struct
  literal.
- Recovery: files with a deliberate error in item 1 of 3; assert
  items 2–3 parse and total diagnostic count is exactly the
  expected number (no cascades, §8.4).
- Dangling else: nested `if` without braces around the inner `if`
  is impossible in this grammar (branches are blocks), so the test
  asserts `else` binds to the inner `if` in the braced form and
  that `else` after a non-if block-like statement is an error.

### 9.3 Robustness

- Fuzz: random token streams and mutated corpus files (≥ 100k
  cases in CI, seeded/reproducible) — parser must terminate, not
  panic, not exceed a stated time bound per input.
- Deep nesting: 10k nested blocks/parens must produce a diagnostic
  (recursion limit) rather than a stack overflow. The limit and
  its diagnostic are part of the implementation deliverable.
- Empty file, comment-only file, BOM, CRLF, and a file that is one
  unterminated string (lexer error must not crash the parser).

### 9.4 Diagnostics quality

- Snapshot tests for every §8.5 diagnostic in each spelling family
  (message renders keywords in the user's spelling).
- Span accuracy: asserted byte ranges, including multi-byte Bangla
  text before the error point (span arithmetic must be in bytes
  internally and convert correctly for display — a classic
  off-by-codepoint bug source with Bangla combining marks).

### 9.5 Comparison criteria vs. C / Rust / Go

The implementation is judged against these reference points; the
deliverable includes a short written comparison, not just code:

| Criterion | C | Rust | Go | Pirbaba requirement |
|---|---|---|---|---|
| Grammar ambiguity | typedef-name hack; parser needs symbol table | struct-literal restriction (§6.4) | semicolon insertion by newline | No symbol-table feedback into parsing; no newline sensitivity; ambiguity resolved by §6.4 rule only |
| Lookahead | unbounded in practice | ~1–2 tokens | 1 token | ≤ 2 tokens, stated per production if 2 |
| Statement terminators | `;` always | `;` except block-like | inserted `;` | Rust rule (§6.3), explicit in grammar |
| Items in function bodies | no (nested functions are an extension) | yes | no (closures only) | Yes (§6.2) |
| Error recovery | implementation-defined, often poor | synchronising, multi-error | multi-error, capped | §8 synchronisation sets; multi-error with cascade suppression |
| Keyword reservation | all reserved | reserved + contextual | all reserved | Reserved ×3 spellings + contextual ×3 (§3.2–3.3) |
| Multilingual keywords | none | none | none | Three spellings, one token kind, same-AST gate (§9.1) — the differentiator; must not cost lookahead or recovery quality vs. the Rust column |

Pass bar: match or beat the Rust column on every row except where
this spec explicitly diverges, and demonstrate the last row by the
§9.1 corpus. “As good as C” is not a pass.

### 9.6 Performance floor

Parsing is not the bottleneck this slice optimises, but a floor
prevents pathological implementations: ≥ 1 MB/s of source on the
user's PC class (Ryzen 5 PRO 5650G) for the §9.1 corpus, measured,
reported with the number — not estimated. (Floor only; no
optimisation work is authorised by this slice beyond meeting it.)

---

## 10. Open rulings for the user

1. **Keyword spellings** in §3.2 are proposals. Especially:
   `বদলযোগ্য`/`bodoljoggo` for `mut` (long; alternatives?), and
   `অপেক্ষাহীন`/`opekkhahin` for `async`.
2. **`impl … for …`**: reuse `প্রতিটি`/`protiti`, or dedicated
   `জন্য`/`jonno` (§5 note)?
3. **Labels** (`'a`): same form in all spellings, or a Bangla/
   Banglish label form (§6.5)?
4. **Trilingual std names** (§3.5): grammar parity is specified
   here; program-level “same to same” needs the std slice to match.
   Confirm that is required, so the integrator can schedule it.

Until ruled, implementers use §3.2 as written; a ruling changes the
table, not the productions — which is the point of the design.

---

## 11. Honest state

- Implemented: **nothing.** No lexer table, no parser, no AST types,
  no tests. This file is the entire deliverable of this slice.
- Verified: **nothing.** The EBNF has not been machine-checked for
  LL(2)-ness or ambiguity; §1 goal 3 is a design intent the
  implementation must prove (e.g. by construction in recursive
  descent plus the §9.2 tests), not a proven property.
- Dependencies: lexer slice (token kinds, Bangla segmentation,
  spans), expression/type/pattern/path/attribute slices
  (non-terminals in §5–§6), diagnostics infrastructure (§8),
  std slice (§3.5). This grammar cannot be implemented standalone
  beyond items/functions/statements with stubbed sub-parsers.
