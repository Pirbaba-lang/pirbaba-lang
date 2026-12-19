# Pirbaba v2 — 14: Parser — Struct / Enum / Trait / Impl Grammar, Generics & Lifetimes Syntax

> Worker 14/100, suffix `_v2`. Restart slice.
> Status: **SPEC / DESIGN / TEST PLAN ONLY — UNIMPLEMENTED.**
> No parser, lexer, AST, type checker, borrow checker, monomorphiser, or codegen
> for anything in this document exists in this repo at time of writing, unless
> a later commit proves otherwise with tests. Nothing here may be reported as
> working, shipped, or counted toward a roadmap gate until the Acceptance
> criteria in §9 pass in the wired compiler.
> Scope of this file: syntax (grammar) and the AST it must produce. Semantics
> that syntax *implies* (trait resolution, orphan rules, lifetime elision,
> variance, drop check) are specified only to the depth needed to not paint
> the grammar into a corner; their full design belongs to the type-system /
> borrow-checker slices and must not be claimed from this document.

---

## 1. Goals and non-goals

### 1.1 Goals

1. One unambiguous grammar for `struct`, `enum`, `trait`, and `impl`
   declarations, covering named-field, tuple, and unit forms.
2. Generics syntax shared, identically, by all four declaration kinds and by
   functions: type parameters, const parameters, bounds, `where` clauses.
3. Lifetimes syntax shared, identically, everywhere a reference, a generic
   argument, or a bound can appear — declared once, spelled one way.
4. Trilingual parity at the *keyword* level: English, Bangla script, and
   Roman Bangla (Banglish) spellings of every keyword in this slice must parse
   to the **identical AST**. Parity is a grammar requirement, not a later
   alias pass. (Keyword table in §3; exact Bangla/Banglish spellings are
   **PROPOSED, UNRATIFIED** — see §3.2.)
5. Diagnostics as part of the spec: every rejection in §10 names the error
   code, span, and recovery behaviour. A grammar without specified errors is
   not done.
6. No lookahead hacks that a future self-hosted parser cannot reproduce:
   grammar must be LL-friendly with at most bounded lookahead, except the
   explicitly documented `<` disambiguation rule (§6.4).

### 1.2 Non-goals (explicitly out of this slice)

- Trait *resolution*, coherence/orphan checking, specialisation, auto traits,
  negative impls — semantics slices. Grammar reserves the spellings (§5.6)
  so adding them later is not a breaking change, but they must parse-error
  as "reserved, not yet implemented" until then, never silently accept.
- Lifetime *checking* (NLL, outlives inference, elision application, variance)
  — borrow-checker slice. This slice defines where lifetimes may be written
  and what AST nodes they become; it does not define when they are satisfied.
- Associated consts/types *evaluation*, const generics *evaluation*.
- Macros / derive expansion. `#[derive(...)]` attribute *syntax* is in scope
  (§4.1); what any derive generates is not.
- `union`, type aliases (`type X = ...`), `dyn` trait objects beyond the
  type-position spelling in §6.5, `impl Trait` in argument/return position
  beyond the spelling in §6.5. Each needs its own slice; spellings reserved
  here must not be half-implemented.
- ABI / layout guarantees (`repr`), beyond parsing the attribute.

---

## 2. Notation

Grammar is given in EBNF:

- `name` — non-terminal; `"kw"` — literal keyword/punctuation.
- `[ x ]` optional, `{ x }` zero or more, `x { "," x } [","]` comma list with
  optional trailing comma (trailing commas are **always** allowed in every
  list in this slice; forbidding them anywhere is a spec violation).
- `Ident` — identifier (Unicode XID, `_` allowed; `_` alone is not an Ident
  where a name is required). `TypeIdent` / `ValueIdent` are the same token;
  case conventions (UpperCamel for types/traits/variants, snake_case for
  fields/methods) are **lints, not grammar** — the parser must accept any
  Ident in any name position and let a later lint warn. Hard-coding case in
  the grammar is forbidden: it breaks Bangla identifiers, which have no case.
- `Lifetime` — `'ident` or `'static` or `'_` (anonymous). The leading `'`
  is part of the token; a lifetime is never a character literal. Lexer rule:
  `'` followed by Ident-start and *not* closed by a second `'` after a single
  char is a lifetime; `'a'` is a char. This must be specified in the lexer
  slice and tested there; this slice depends on it.
- `Path` — `Ident { "::" Ident }`, optionally with generic arguments on the
  final segment (§6.3). Leading `::` (absolute path) allowed.
- `Type` — defined in §6.5; used throughout before its definition.
- `Visibility` — `"pub" [ "(" "crate" ")" ]` or empty (private). `pub(super)`,
  `pub(in path)` are **reserved spellings**: parse, then error
  `E_VIS_RESERVED` until the module slice ratifies them. Do not silently
  treat them as `pub`.

Every declaration below may be preceded by outer attributes and visibility,
in that order: `#[...] pub struct ...`. Inner attributes (`#![...]`) are
module-level only and are an error inside this slice's declarations.

---

## 3. Keywords and trilingual parity

### 3.1 Keyword set for this slice

`struct  enum  trait  impl  for  where  pub  crate  self  Self  mut  ref
const  type  dyn  move  async  unsafe  static  in  super`

Contextual (not reserved; usable as field/method names): `union` is *not*
contextual — it is reserved. `async`, `dyn`, `move`, `unsafe` are reserved
even where this slice does not use them, so later slices are non-breaking.

### 3.2 Parity table — PROPOSED, UNRATIFIED

> **Honest status:** the English column is the reference. The Bangla-script
> and Banglish columns below are **proposals by this worker, not ratified by
> the user**, and must not be presented as decided. The requirement that
> *some* ratified spelling exists for every keyword, and that all three
> parse to identical ASTs, is the spec; the specific spellings need user
> ruling. Until ratified, implementation must put spellings in one table
> (single source of truth) so ratification is a data change, not a parser
> change.

| English | Bangla (proposed) | Banglish (proposed) | Notes |
|---|---|---|---|
| `struct` | `কাঠামো` | `kathamo` | |
| `enum` | `গণনা` | `gonona` | alternative: `বিকল্প`/`bikolpo` |
| `trait` | `বৈশিষ্ট্য` | `boishishto` | long; alternative `গুণ`/`gun` |
| `impl` | `বাস্তবায়ন` | `bastobayon` | long; alternative `রূপায়ণ` |
| `for` | `জন্য` | `jonno` | also loop keyword — same token |
| `where` | `যেখানে` | `jekhane` | |
| `pub` | `প্রকাশ্য` | `prokashyo` | alternative `সবার` |
| `self` | `নিজ` | `nij` | |
| `Self` | `নিজধরন` | `nijdhoron` | must differ from `self` in all three |
| `mut` | `পরিবর্তনীয়` | `poribortoniyo` | long; alternative `বদল`/`bodol` |
| `const` | `ধ্রুবক` | `dhrubok` | |
| `type` | `ধরন` | `dhoron` | |
| `static` (lifetime) | `স্থায়ী` | `sthayi` | `'static` / `'স্থায়ী` / `'sthayi` |

Rules regardless of final spellings:

1. Mixing languages in one file, one declaration, even one signature is
   legal and must produce the same AST as the pure-English form.
2. `Self` vs `self` distinction must survive in Bangla/Banglish, where case
   cannot carry it — hence distinct words above, not case variants.
3. Diagnostics must quote the keyword **as written** in the source, and offer
   the equivalent in the other two spellings only as a help note, never as
   a correction ("you wrote it wrong") — all three are correct.
4. A keyword in any language is reserved in all files: a Banglish keyword
   may not be used as an identifier in an English file. (Otherwise parity
   tests become order-dependent.)

---

## 4. Common declaration prefix

```ebnf
Decl        = { OuterAttr } [ Visibility ] DeclKind ;
OuterAttr   = "#" "[" AttrPath [ AttrArgs ] "]" ;
AttrArgs    = "(" AttrArg { "," AttrArg } [","] ")"   (* token-tree, see below *)
            | "=" Literal ;
```

- Attribute arguments are parsed as a **balanced token tree**, not as
  grammar, except `derive(...)` whose argument is a comma list of Paths and
  `repr(...)` whose argument is a comma list of Idents. Unknown attributes
  are preserved in the AST verbatim (for later slices / lints), never
  dropped, never a parse error by themselves. Unknown `derive` names are a
  *resolution* error later, not a parse error.
- Duplicate identical attributes: parse OK, lint later. `#[derive]` with no
  parentheses: parse error `E_ATTR_FORM`.
- Doc comments (`///`, `//!`) desugar to `#[doc = "..."]` before parsing;
  the parser never sees them. (Lexer slice owns this; stated here so AST
  tests can rely on it.)

---

## 5. The four declaration kinds

### 5.1 `struct`

```ebnf
StructDecl  = "struct" Ident [ GenericParams ] [ WhereClause ] StructBody ;
StructBody  = "{" [ Field { "," Field } [","] ] "}"      (* named *)
            | "(" [ TupleField { "," TupleField } [","] ] ")" ";"  (* tuple *)
            | ";" ;                                        (* unit *)
Field       = { OuterAttr } [ Visibility ] Ident ":" Type ;
TupleField  = { OuterAttr } [ Visibility ] Type ;
```

Examples (all must parse; none is implemented):

```pirbaba
struct Point { x: f64, y: f64 }
pub struct Pair<T, U>(pub T, U);
struct Marker;
struct Empty {}
struct Node<'a, T> where T: Clone { value: T, next: Option<&'a Node<'a, T>> }
struct Buffer<const N: usize> { data: [u8; N] }
```

Rules:

- **S1.** Named and tuple and unit are three distinct AST kinds
  (`StructKind::Named | Tuple | Unit`); `struct Empty {}` is Named with zero
  fields, **not** Unit. Conflating them breaks pattern-matching exhaustiveness
  rules later.
- **S2.** Duplicate field names: parse OK, error `E_DUP_FIELD` in the
  name-resolution pass with both spans. (Parser stays syntax-only; but the
  error code and spans are specified here so tests can be written now.)
- **S3.** A field named with a keyword in any language: parse error.
  Raw-identifier escape (`r#type`) is **reserved**: lex/parse error
  `E_RAW_IDENT_RESERVED` until ratified — do not invent it in implementation.
- **S4.** Tuple-struct visibility is per-field, as written; the declaration's
  own visibility does not cascade. `pub struct Pair<T>(T);` has a private
  field. This must be a test, because it surprises everyone once.
- **S5.** No default field values (`x: i32 = 0`) in v2 grammar. `=` in field
  position is parse error `E_FIELD_DEFAULT` with a help note. Reserving the
  error now prevents accidental acceptance via generic-argument parsing.
- **S6.** `where` clause placement: after generic params, before body, for
  all four kinds, always. `struct S { ... } where ...` is an error.

### 5.2 `enum`

```ebnf
EnumDecl    = "enum" Ident [ GenericParams ] [ WhereClause ]
              "{" [ Variant { "," Variant } [","] ] "}" ;
Variant     = { OuterAttr } Ident [ VariantBody ] [ "=" ConstExpr ] ;
VariantBody = "{" [ Field { "," Field } [","] ] "}"
            | "(" [ Type { "," Type } [","] ] ")" ;
```

```pirbaba
enum Shape {
    Circle { radius: f64 },
    Rect(f64, f64),
    Unit,
}
enum Option<T> { None, Some(T) }
enum Code { Ok = 0, NotFound = 404, Teapot = 418 }
enum Message<'a> { Text(&'a str), Bytes(Vec<u8>), Quit }
```

Rules:

- **E1.** Empty enum `enum Never {}` is legal (uninhabited type). Parser must
  not require ≥1 variant.
- **E2.** Discriminant `= ConstExpr`: grammar accepts a constant expression
  (literal, unary minus, path to const, parenthesised arithmetic — full
  const-expr grammar belongs to the expression slice; this slice requires
  the parser to *delimit* it correctly at `,` / `}`). Discriminants on
  variants with bodies: parse OK, semantic error `E_DISCRIMINANT_BODY`
  later. Mixing explicit and implicit discriminants: semantic, not parse.
- **E3.** Variant fields have **no visibility** (they inherit the enum's).
  `pub` inside a variant body is parse error `E_VARIANT_VIS` — specified
  because Rust programmers will write it.
- **E4.** Duplicate variant names: `E_DUP_VARIANT`, both spans (as S2).
- **E5.** Trailing comma after last variant: allowed (see §2). Missing comma
  between variants: parse error pointing at the next variant name, with
  recovery that skips to the next `,` or `}` so one error does not cascade
  into twenty.

### 5.3 `trait`

```ebnf
TraitDecl   = [ "unsafe" ] "trait" Ident [ GenericParams ]
              [ ":" Bounds ] [ WhereClause ]
              "{" { TraitItem } "}" ;
TraitItem   = { OuterAttr } (
                TypeItem | ConstItem | FnItem ) ;
TypeItem    = "type" Ident [ GenericParams ] [ ":" Bounds ]
              [ "=" Type ] [ WhereClause ] ";" ;
ConstItem   = "const" Ident ":" Type [ "=" ConstExpr ] ";" ;
FnItem      = FnSig ( ";" | Block ) ;   (* Block = default body *)
```

`FnSig` is owned by the function slice; this slice fixes only what trait
context adds: receiver forms and `Self` (§5.5), and that a trait fn may end
in `;` (required) or a body (default). Both must produce the same AST node
with `body: Option<Block>`.

```pirbaba
trait Drawable {
    fn draw(&self);
    fn bounds(&self) -> Rect { Rect::ZERO }   // default body
}
trait Container {
    type Item;
    type Iter<'a>: Iterator<Item = Self::Item> where Self: 'a;
    const MAX: usize;
    fn get(&self, index: usize) -> Option<&Self::Item>;
}
trait Eq: PartialEq {}          // supertrait bound
unsafe trait Send {}            // spelling reserved; semantics later
```

Rules:

- **T1.** Supertrait bounds use the same `Bounds` grammar as generic bounds
  (§6.2), including lifetime bounds (`trait Foo: 'static`).
- **T2.** Associated type with generic params (GAT spelling
  `type Iter<'a>: ...`) must **parse** in v2 even if the type checker
  initially rejects it with `E_GAT_UNIMPLEMENTED`. Grammar-first: adding GAT
  syntax later would be a breaking change to every trait; rejecting it
  semantically is reversible. Same principle as §1.2 reservations.
- **T3.** Associated type default (`type Item = u8;`): parses; semantic
  gate `E_ASSOC_DEFAULT_UNIMPLEMENTED` until ratified.
- **T4.** `Self: Sized` and friends are ordinary `where` bounds; no special
  grammar. The parser must not special-case `Self` in bound position beyond
  it being a Type.
- **T5.** Trait items have no visibility. `pub fn` inside a trait:
  `E_TRAIT_VIS`. (Visibility is the trait's.)
- **T6.** `async fn` in a trait: spelling reserved, parse then
  `E_ASYNC_TRAIT_UNIMPLEMENTED`. Do not accept-and-ignore `async`.

### 5.4 `impl`

```ebnf
ImplDecl    = [ "unsafe" ] "impl" [ GenericParams ]
              ( TraitImpl | InherentImpl ) [ WhereClause ]
              "{" { ImplItem } "}" ;
TraitImpl   = [ "!" ] Path [ GenericArgs ] "for" Type ;
InherentImpl= Type ;
ImplItem    = { OuterAttr } [ Visibility ] (
                TypeItem | ConstItem | FnItem ) ;
```

```pirbaba
impl Point { fn new(x: f64, y: f64) -> Self { Self { x, y } } }
impl<T: Clone> Container for Vec<T> { type Item = T; }
impl<'a, T> Drawable for &'a T where T: Drawable { fn draw(&self) {} }
impl<T> From<T> for Wrapper<T> { }
```

Rules:

- **I1.** The inherent-vs-trait distinction is syntactic: `impl <Type>` vs
  `impl <Path> for <Type>`. Disambiguation: parse a Type/Path; if `for`
  follows, it was a trait path. The AST must record which form was written,
  and a trait path that is not a plain Path (e.g. `impl (A+B) for C`) is
  parse error `E_IMPL_TRAIT_PATH`. `impl for` with nothing before it: error
  at `for`.
- **I2.** Negative impl `impl !Send for Foo {}`: spelling reserved per
  §1.2 — parse, then `E_NEG_IMPL_UNIMPLEMENTED`. Never accept silently.
- **I3.** Inherent impl items may carry visibility; trait impl items must
  not (`pub` → `E_IMPL_VIS`, mirroring T5). This asymmetry is intentional
  and must be tested in both directions.
- **I4.** `impl` generic params come before the trait/type, `where` after
  the self type, always (§5.1 S6 applies). `impl<T> Foo<T> where ...` and
  `impl Trait for Foo where ...` are the only orders.
- **I5.** Orphan rule, overlapping impls, coherence: **not parser concerns,
  not claimed here.** Parser accepts `impl Foreign for Foreign {}`; a later
  pass rejects it. Tests in this slice must assert parse-success for such
  input to lock the boundary.
- **I6.** Empty impl block is legal. Impl with only associated items is
  legal. No item kind is required by grammar.

### 5.5 Receivers and `Self`

```ebnf
Receiver    = "&" [ Lifetime ] [ "mut" ] "self"
            | [ "mut" ] "self"
            | "self" ":" Type ;        (* explicit / arbitrary self type *)
```

- `&self`, `&mut self`, `&'a self`, `&'a mut self`, `self`, `mut self`,
  `self: Box<Self>`, `self: Rc<Self>` must all parse.
- `self: Self` is legal spelling (explicit by-value). `self: &Self` is legal
  spelling, equivalent AST to `&self` **except** a flag recording it was
  written explicitly (for formatter round-trip).
- Receiver is only legal as the first parameter, only in trait/impl fns.
  Elsewhere: `E_RECEIVER_POSITION`. A parameter named `self` in a free
  function is that same error, not a name.
- `Self` as a Type: legal in trait/impl context and in associated-item
  bounds/defaults; elsewhere parse OK, resolution error `E_SELF_TYPE_SCOPE`.
  `Self::Item` is a Path whose first segment is `Self`. `self::` (lowercase)
  is a module path segment, a different token — lexer/parser must never
  conflate them, in any of the three languages (§3.2 rule 2).

---

## 6. Generics and lifetimes syntax

### 6.1 Generic parameter lists (declaration site)

```ebnf
GenericParams = "<" GenericParam { "," GenericParam } [","] ">" ;
GenericParam  = { OuterAttr } (
                  LifetimeParam
                | TypeParam
                | ConstParam ) ;
LifetimeParam = Lifetime [ ":" LifetimeBounds ] ;
TypeParam     = Ident [ ":" Bounds ] [ "=" Type ] ;
ConstParam    = "const" Ident ":" Type [ "=" ConstExpr ] ;
LifetimeBounds= Lifetime { "+" Lifetime } ;
Bounds        = Bound { "+" Bound } ;
Bound         = [ "?" ] Path [ GenericArgs ]     (* trait bound; ?Sized *)
              | Lifetime                          (* lifetime bound *)
              | "for" "<" { LifetimeParam "," } ">" Bound ;  (* HRTB *)
```

```pirbaba
struct Pair<'a, T: Clone + Send, const N: usize> { a: &'a T, buf: [T; N] }
trait Fn2<'a, T> where T: for<'b> Fn(&'b u8) -> &'b u8 {}
struct Relaxed<T: ?Sized> { inner: T }
struct WithDefault<T = u8> { value: T }
```

Rules:

- **G1. Ordering:** lifetimes first, then type/const params may intermix?
  Decision: lifetimes **must** precede type and const params
  (`struct S<T, 'a>` → `E_PARAM_ORDER`, with a fix-it suggestion reordering).
  Type and const params may interleave (`<T, const N: usize, U>` legal).
  Rationale: matches Rust, keeps lifetime elision reasoning local, and the
  error is cheap. This is a grammar-level rule with a dedicated error, not
  a silent reorder.
- **G2.** Defaults (`T = u8`, `const N: usize = 4`): parse everywhere;
  semantic gate — defaults are honoured only where the type-system slice
  ratifies (expected: struct/enum/trait type params yes, fn params no,
  impl params never → `E_PARAM_DEFAULT_SCOPE`). Parser must not reject
  syntactically what semantics may later allow.
- **G3.** `?Sized` is the only `?`-bound spelling; `?Clone` parses, then
  `E_QUESTION_BOUND` semantically. `?` before a lifetime: parse error.
- **G4.** HRTB `for<'a> Fn(&'a u8)`: `for<...>` binds only lifetimes in v2
  grammar (type params in `for<>` → `E_HRTB_TYPE_PARAM`). Parenthesised
  sugar `Fn(...) -> ...` in bound position: **reserved spelling** — parse
  error `E_FN_SUGAR_RESERVED` with help suggesting the `Fn<...>` form,
  until the closure/trait-sugar slice ratifies it. (Accepting it half-way
  is how grammars rot.)
- **G5.** Empty `<>`: parse error `E_EMPTY_GENERICS` (write nothing).
  `struct S<> {}` and `Foo<>` both.
- **G6.** Duplicate parameter names (including a lifetime and a type param
  that would shadow): parse OK, `E_DUP_PARAM` later with both spans —
  same pattern as S2/E4. Shadowing an *outer* impl param inside a method:
  semantic, not parse.
- **G7.** Bounds on a const param (`const N: usize: Clone`): parse error.
  Const param type is a Type, full stop; which types are legal const-param
  types is semantic (`E_CONST_PARAM_TYPE`).

### 6.2 `where` clauses

```ebnf
WhereClause = "where" WherePred { "," WherePred } [","] ;
WherePred   = Type ":" Bounds
            | Lifetime ":" LifetimeBounds
            | Type "=" Type ;            (* equality — RESERVED, see W3 *)
```

- **W1.** `where` predicates and inline bounds are the same AST
  (`BoundPredicate`); `fn f<T: Clone>()` and `fn f<T>() where T: Clone`
  must produce ASTs differing only in a `written_inline: bool` flag
  (formatter fidelity), never in structure. Test asserts this.
- **W2.** Trailing comma before the body brace is legal:
  `struct S<T> where T: Clone, { ... }`.
- **W3.** Equality predicates `where T = u8`: reserved spelling, parse then
  `E_WHERE_EQ_UNIMPLEMENTED`. Associated-type bindings use `=` inside
  generic args instead (§6.3), which is the ratified spelling.
- **W4.** A `where` clause with zero predicates (`struct S where {}`):
  parse error `E_EMPTY_WHERE`.

### 6.3 Generic arguments (use site)

```ebnf
GenericArgs = "<" GenericArg { "," GenericArg } [","] ">"
            | "::" "<" GenericArg { "," GenericArg } [","] ">" ;  (* turbofish *)
GenericArg  = Lifetime
            | Type
            | ConstExpr
            | Ident "=" Type              (* associated-type binding *)
            | Ident ":" Bounds ;          (* associated-type bound — reserved *)
```

```pirbaba
let v: Vec<HashMap<String, Vec<u8>>> = ...;
let it: <Vec<T> as IntoIterator>::IntoIter = ...;   // qualified path, §6.5
foo::<u8>(x);
let a: [u8; 16] = ...;                              // const arg in array type
struct S<'a, T> { r: &'a T }  // use: S<'static, u8>, S<'_, u8>, S<u8> (elided)
```

- **A1.** Argument order mirrors parameter order (lifetimes, then
  type/const interleaved as declared). Mismatch is a type-check error,
  not parse — parser cannot know the declaration. Parser *does* enforce:
  associated bindings (`Item = T`) come after all positional args
  (`E_ASSOC_BIND_ORDER`), because that is purely syntactic.
- **A2.** `'_` anonymous lifetime is a legal argument and a legal reference
  lifetime (`&'_ u8`); it is **not** a legal parameter declaration
  (`struct S<'_>` → `E_ANON_LIFETIME_PARAM`).
- **A3.** Const generic arguments that are not literals/paths must be
  braced: `Buffer<{ N + 1 }>`; unbraced `Buffer<N + 1>` is parse error
  `E_CONST_ARG_BRACE` (the `+` would otherwise be ambiguous with bounds).
  Braced form parses a full ConstExpr inside `{ }`.
- **A4.** Elided lifetime arguments (`S<u8>` for `S<'a, u8>`) and elided
  type arguments are **not a parser concern**: parser records exactly the
  arguments written; elision/defaulting is semantic. AST tests must show
  `S<u8>` with one arg, not a fabricated `'_`.

### 6.4 The `<` problem (normative)

In expression position, `a < b > c` vs `foo::<T>()` vs `Vec::<u8>::new()`:
the parser must use the standard rule — `<` begins generic arguments only
after a Path segment in type position, or after `::` (turbofish) in
expression position; a bare `foo<T>(x)` in expression position parses as
comparisons, and the resulting type error's help text must suggest
`foo::<T>(x)`. This rule, plus its error message, is part of this spec
because every Rust-like language re-learns it the hard way. Shift operators
`>>` closing nested generics (`Vec<Vec<u8>>`): lexer must split `>>` into
two `>` in generic-argument context (context-sensitive lexing or parser-side
splitting — implementation choice, but `Vec<Vec<u8>>` with no spaces is a
required test, and `a >> b` in expression position must still lex as shift).

### 6.5 Types (the subset this slice fixes)

```ebnf
Type        = PathType | RefType | PtrType | SliceType | ArrayType
            | TupleType | FnPtrType | DynType | ImplTraitType
            | NeverType | InferType | ParenType ;
PathType    = [ "::" ] Path [ GenericArgs ]
            | "<" Type [ "as" Path [ GenericArgs ] ] ">" "::" Ident
              [ GenericArgs ] ;                        (* qualified path *)
RefType     = "&" [ Lifetime ] [ "mut" ] Type ;
PtrType     = "*" ( "const" | "mut" ) Type ;
SliceType   = "[" Type "]" ;
ArrayType   = "[" Type ";" ConstExpr "]" ;
TupleType   = "(" [ Type { "," Type } [","] ] ")" ;   (* () unit, (T,) 1-tuple *)
FnPtrType   = [ "unsafe" ] [ "extern" StringLit ] "fn"
              "(" [ Type { "," Type } [","] ] ")" [ "->" Type ] ;
DynType     = "dyn" Bounds [ "+" Lifetime ] ;
ImplTraitType = "impl" Bounds ;
NeverType   = "!" ;
InferType   = "_" ;
```

- `&T`, `&mut T`, `&'a T`, `&'a mut T`: `mut` after lifetime, never before
  (`&mut 'a T` → parse error with fix-it). Same order as receivers (§5.5).
- `dyn Trait + Send + 'a`: lifetime bound last is convention; parser accepts
  any order, formatter normalises. `dyn` with no bounds: parse error.
- `impl Trait` in type position parses anywhere a Type does; *where it is
  allowed* (argument/return vs field) is semantic
  (`E_IMPL_TRAIT_POSITION`), not parse. Field of type `impl Clone` must
  parse and then fail semantically — test locks this.
- `(T)` is ParenType (grouping), `(T,)` is 1-tuple, `()` is unit. All three
  distinct AST nodes / or Paren erased with span preserved — either, but
  formatter round-trip test decides and locks it.
- `extern "C" fn(...)`: string literal ABI name; bare `extern fn` means
  the default ABI spelling is reserved → `E_EXTERN_ABI` until ratified.

---

## 7. AST shape (normative outline)

Names are proposed; the *distinctions* are normative. If implementation
renames nodes, tests in §10 must still be able to assert every distinction.

```
Item        = Struct(StructDecl) | Enum(EnumDecl)
            | Trait(TraitDecl) | Impl(ImplDecl) | ... (other slices)
StructDecl  { attrs, vis, name: Ident, generics: Generics,
              kind: Named(Vec<Field>) | Tuple(Vec<TupleField>) | Unit,
              span }
EnumDecl    { attrs, vis, name, generics, variants: Vec<Variant>, span }
Variant     { attrs, name, kind: Unit | Tuple(Vec<Type>)
                              | Struct(Vec<Field>),
              discriminant: Option<ConstExpr>, span }
TraitDecl   { attrs, vis, is_unsafe, name, generics,
              supertraits: Vec<Bound>, items: Vec<TraitItem>, span }
ImplDecl    { attrs, is_unsafe, generics,
              trait_: Option<Path>, self_ty: Type,
              is_negative: bool, items: Vec<ImplItem>, span }
Generics    { params: Vec<GenericParam>, where_clause: Vec<WherePred> }
GenericParam= Lifetime { name, bounds: Vec<Lifetime> }
            | Type { name, bounds: Vec<Bound>, default: Option<Type> }
            | Const { name, ty: Type, default: Option<ConstExpr> }
Bound       = Trait { path: Path, args: GenericArgs, modifier: None|Maybe }
            | Lifetime(Lifetime)
            | ForLifetimes { params: Vec<LifetimeParam>, bound: Box<Bound> }
Lifetime    = Named(Ident) | Static | Anonymous   (* each with span *)
Type        = Path | Ref { lifetime: Option<Lifetime>, mutable, inner }
            | Ptr | Slice | Array | Tuple | FnPtr | Dyn | ImplTrait
            | Never | Infer | QualifiedPath
```

Invariants:

- Every node carries a source span (byte range). A node without a span is a
  bug; span-coverage test in §10.
- `written_inline` / explicitness flags (§5.5, W1) are the *only* place
  surface spelling survives into the AST. Everything else is canonical —
  this is what makes trilingual AST-identity (§3) testable by equality.
- Reserved/unimplemented constructs (§1.2) still produce AST nodes with the
  flag that triggers the semantic gate error. They must not be parse errors
  (except where this spec explicitly says parse error), and must not be
  silently dropped.

---

## 8. Design decisions and rationale

| # | Decision | Alternative rejected | Why |
|---|---|---|---|
| D1 | Rust-shaped grammar overall | Go-style (no lifetimes, structural interfaces) / C-style (no generics) | Pirbaba's stated endgame is a Rust-class systems language; borrowing a proven grammar avoids re-deriving 15 years of edge cases. §11 makes the comparison explicit. |
| D2 | Lifetimes explicit in syntax, elision semantic | Inferred-only lifetimes | Explicit spelling is what makes the borrow checker explainable to a learner and errors localisable. Elision rules belong to semantics so grammar stays stable if elision changes. |
| D3 | Grammar-first reservations (GATs, negative impls, `?Sized`, HRTB parse now, gate semantically) | Add syntax when implemented | Adding syntax later breaks formatters, highlighters, and every saved file. A semantic "not yet" error is reversible; a grammar change is not. |
| D4 | Case is lint, not grammar | Rust's UpperCamel convention enforced | Bangla has no case. Enforcing case would make Bangla identifiers second-class — a parity violation. |
| D5 | Trailing commas everywhere | Rust-like (mostly, with exceptions) | Removes a whole class of diff noise and parse errors; no ambiguity cost. |
| D6 | Duplicate names are semantic errors with both spans | Parse errors | Parser stays single-pass and syntax-only; better errors (both spans) come from the pass that has a symbol table. |
| D7 | `where` and inline bounds unify in AST | Separate node kinds | One bound-checking code path; formatter flag preserves spelling. |
| D8 | No default field values, no variant visibility, no trait-item visibility | Accept-and-ignore | Each is a spelling users will try; a named error with help beats silent misreading. |
| D9 | Turbofish required in expression position | Full backtracking parse of `foo<T>()` | Bounded lookahead (§1.1.6); backtracking parsers are where self-hosting goes to die. Error message carries the teaching burden. |
| D10 | Const generic args braced when non-trivial | Unbraced expressions | `+` ambiguity with bounds is real; braces make delimitation trivial and errors precise. |

Open questions for user ruling (blocking ratification, not implementation
of the parser skeleton):

1. Bangla/Banglish keyword spellings (§3.2) — especially long ones
   (`বাস্তবায়ন`, `পরিবর্তনীয়`): keep, shorten, or allow both long+short?
2. Raw identifiers (`r#type` equivalent) — needed at all if keywords are
   trilingual? If yes, what spelling in Bangla?
3. `pub(crate)` equivalents and whether `pub(super)`/`pub(in ...)` unreserve.
4. Fn-trait sugar `Fn(&u8) -> u8` (G4) and associated-type bounds
   (`Iterator<Item: Clone>`, §6.3) — ratify now or keep reserved?
5. Default associated types (T3) and GATs (T2): semantic timeline, since
   grammar already commits to the spellings.

---

## 9. Acceptance criteria

This slice is **done** only when all of the following hold in the wired
compiler, proven by the tests in §10 running in the project's chosen proof
gate. Until then its status is UNIMPLEMENTED regardless of how much code
exists.

1. Every example in §5–§6 parses to the AST shape §7 prescribes.
2. Every named error code in §10 is produced, with the specified span
   behaviour, for its specified input — and *only* that error (no cascade
   beyond the specified recovery).
3. Trilingual identity: for each test program, English / Bangla / Banglish /
   mixed spellings produce byte-identical canonical AST dumps (spans and
   explicitness flags excluded by the dump format, keywords included nowhere).
4. Round-trip: parse → format → parse yields an identical AST (explicitness
   flags may change only where the formatter's normalisation is specified).
5. Reserved constructs produce their `*_UNIMPLEMENTED` / `*_RESERVED`
   semantic errors, never parse success-and-ignore, never a panic.
6. Parser never panics, hangs, or recurses unboundedly on any input in the
   fuzz corpus (§10.4); deeply nested generics
   (`Vec<Vec<...>>` × 1000) either parse or fail with `E_NESTING_LIMIT`,
   never stack-overflow.
7. `Vec<Vec<u8>>` (no spaces) and `a >> b` both lex/parse correctly (§6.4).
8. No construct in this slice is counted toward any roadmap gate on the
   basis of this document or of parser-only tests. Gate movement requires
   the semantic slices (trait resolution, borrow checking) to consume this
   AST — stated here so volume is never mistaken for progress.

---

## 10. Test plan

Tests are specified now, written when implementation starts. Naming:
`parser14_<area>_<case>`. Each test asserts AST shape or error code+span,
never merely "does not crash" (except fuzz, §10.4).

### 10.1 Positive parse tests (one per grammar production, minimum)

- Struct: named / tuple / unit / empty-named / per-field visibility (S4) /
  generic / lifetime / const-generic / where-clause / attributes+derive.
- Enum: unit / tuple / struct variants / discriminants (incl. negative,
  expression) / empty enum / generic / lifetime variant payloads.
- Trait: required fn / default fn / associated type / GAT spelling (T2,
  parse-only) / associated const with+without default / supertraits incl.
  lifetime supertrait / `unsafe trait` spelling.
- Impl: inherent / trait / generic trait / impl for reference type /
  where-clause / empty block / associated items of each kind / negative
  spelling (parse-only, I2).
- Receivers: all seven forms in §5.5.
- Generics: lifetime bounds (`'a: 'b`), `?Sized`, defaults (type+const),
  HRTB, interleaved type/const params, trailing commas in every list.
- Types: every production in §6.5, qualified path, turbofish, braced const
  arg, `'_`, `'static`, nested generics without spaces.
- Trilingual: one program exercising every keyword in §3.1, in four
  spellings (EN / BN / Banglish / mixed), AST dumps identical.

### 10.2 Negative tests (error code + span + no-cascade)

| Input sketch | Expected |
|---|---|
| `struct S<T, 'a> {}` | `E_PARAM_ORDER` at `'a`, fix-it offered |
| `struct S<> {}` / `Foo<>` | `E_EMPTY_GENERICS` |
| `struct S where {}` | `E_EMPTY_WHERE` |
| `struct S { x: i32 = 0 }` | `E_FIELD_DEFAULT` |
| `enum E { A(pub u8) }` | `E_VARIANT_VIS` |
| `trait T { pub fn f(&self); }` | `E_TRAIT_VIS` |
| `impl T for S { pub fn f(&self) {} }` | `E_IMPL_VIS` |
| `impl (A + B) for S {}` | `E_IMPL_TRAIT_PATH` |
| `struct S<'_> {}` | `E_ANON_LIFETIME_PARAM` |
| `Buffer<N + 1>` | `E_CONST_ARG_BRACE` |
| `&mut 'a T` | parse error, fix-it `&'a mut T` |
| `fn f(self) {}` (free fn) | `E_RECEIVER_POSITION` |
| `struct S { type: u8 }` | parse error at `type` (keyword field) |
| missing comma between variants | one error, recovery at next variant |
| `where T = u8` | `E_WHERE_EQ_UNIMPLEMENTED` (semantic gate) |
| `impl !Send for S {}` | `E_NEG_IMPL_UNIMPLEMENTED` |
| `async fn` in trait | `E_ASYNC_TRAIT_UNIMPLEMENTED` |
| `T: Fn(&u8) -> u8` | `E_FN_SUGAR_RESERVED` + help |
| `pub(super) struct S;` | `E_VIS_RESERVED` |
| duplicate field / variant / param | `E_DUP_*`, both spans (semantic pass) |
| `impl Foreign for Foreign {}` | **parses** (I5 boundary lock) |
| field of type `impl Clone` | **parses**, then `E_IMPL_TRAIT_POSITION` |

### 10.3 Property / round-trip tests

- Parse→format→parse AST identity over the whole positive corpus.
- Inline-bounds vs where-clause AST identity modulo `written_inline` (W1).
- Span coverage: every AST node's span slices back to source text that
  re-lexes to the same tokens (catches span drift).

### 10.4 Fuzz / robustness

- Random token soup and mutated positive corpus: no panic, no hang
  (per-input timeout), errors are diagnostics, not stack traces.
- Nesting: generics, parens, `dyn A + B + ...` chains × 1000 →
  parse or `E_NESTING_LIMIT`, never crash (Acceptance 6).

### 10.5 What tests must NOT claim

Parser tests prove syntax only. A green §10 suite does **not** prove traits
resolve, lifetimes check, generics monomorphise, or anything runs. Reports
must say "parser slice green, semantics unimplemented" — never "traits work".

---

## 11. Comparison criteria: C / Rust / Go

The bar this grammar is judged against. "Match" = adopt the behaviour;
"beat" = specified improvement; "differ" = deliberate, documented divergence.

| Criterion | C | Rust | Go | Pirbaba v2 (this spec) |
|---|---|---|---|---|
| Struct declaration | `struct` + typedef dance; no methods | Named/tuple/unit, generics, lifetimes | Structs + methods, no generics on methods | **Match Rust** (§5.1); tuple/unit forms included |
| Sum types | None (union + manual tag) | `enum` with payloads, exhaustive match | None (interface + type switch) | **Match Rust** (§5.2); empty enum = never type |
| Abstraction | Function pointers, void* | Traits, associated types, coherence | Structural interfaces, implicit satisfaction | **Match Rust** nominal traits (§5.3); Go-style implicit satisfaction **rejected** — explicit `impl` is what makes errors and orphan rules tractable. Documented divergence from Go, on purpose. |
| Generics syntax | None (macros/_Generic) | `<T: Bound>`, const generics, turbofish | `[T Constraint]`, no const generics, no method type params | **Match Rust** incl. const generics (§6.1); Go's bracket syntax rejected (collides with array/index grammar) |
| Lifetimes in syntax | None (raw pointers) | `'a`, bounds, HRTB, elision | None (GC) | **Match Rust** (§6); the price of no-GC memory safety, paid explicitly |
| Receiver forms | n/a | `&self`/`&mut self`/`self`/arbitrary | Value/pointer receiver | **Match Rust + arbitrary self types** (§5.5), which Go lacks |
| Visibility | `static` file-scope hack | `pub`, `pub(crate)`, private default | Case-based export | **Match Rust**, private-by-default; Go case-export **rejected** (breaks Bangla parity, D4) — a place where Pirbaba must *differ* from Go to keep its own charter |
| Trailing commas | Initialiser lists only | Most lists | Required in multiline literals | **Beat both**: every list, always (D5) |
| Error quality bar | Notorious | Gold standard: codes, spans, fix-its | Terse, often span-poor | **Match Rust**: named codes + spans + fix-its are spec, §10.2. Below this bar = slice not done. |
| Grammar ambiguity | Typedef-name feedback into lexer ("lexer hack") | Turbofish rule, `>>` splitting | Semicolon insertion surprises | **Beat C** (no lexer hack: types are syntactic, §6.5); **match Rust** on turbofish/`>>` (§6.4) with the teaching error message specified |
| Keyword localisation | None | None (English only) | None | **Beat all three**: trilingual keywords, identical AST (§3) — Pirbaba's own criterion, judged by Acceptance 3 |
| Reserved-syntax discipline | `_Static_assert` retrofits | Editions mechanism | Go 1 compatibility promise | **Match Rust's lesson** via D3 reservations; editions mechanism itself is a later slice, not claimed here |

Judgement rule: where this spec matches Rust, a deviation in implementation
is a bug unless a user ruling records the divergence. Where it beats/differs
(trailing commas, trilingual, case-as-lint), the §10 tests are the proof —
without them the claim is marketing, not engineering.

---

## 12. Dependencies and sequencing

- **Depends on:** lexer slice (lifetime vs char token, `>>` handling,
  doc-comment desugar, trilingual keyword table as data), expression slice
  (ConstExpr delimitation, Block), function slice (`FnSig`), module slice
  (visibility semantics, Path resolution).
- **Blocks:** type checker, trait resolution, borrow checker (all consume
  §7 AST), formatter (round-trip), syntax highlighting (keyword table §3).
- **Sequencing honesty:** this document can be implemented as a parser
  before any semantics exist, and §10 can go green, while the language
  still cannot type-check a single trait impl. That is fine and expected —
  provided reporting keeps §10.5's line. The gate this slice moves is
  "grammar frozen enough to build semantics on", and no other.

---

## 13. Status ledger

| Item | Status |
|---|---|
| Grammar (§5–§6) | Specified here; **unimplemented** |
| AST (§7) | Specified here; **unimplemented** |
| Trilingual spellings (§3.2) | **Proposed, unratified** — user ruling needed |
| Error codes (§10.2) | Specified here; **unimplemented** |
| Tests (§10) | Specified here; **not written, not run** |
| Trait/lifetime semantics | Out of scope; **unimplemented**, other slices |
| Roadmap gate movement | **None claimed** |
