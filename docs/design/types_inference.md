# 22 — Type Inference, Integer Literals, and Annotations (v2)

> **Status: SPECIFICATION ONLY — UNIMPLEMENTED.**
> At the time of writing the repository contains a charter and a README and
> no compiler, type checker, test suite, or benchmark harness. Nothing in
> this document is implemented, measured, or verified. Every rule below is a
> requirement to be built and then proven; no rule may be cited as existing
> behaviour. Syntax shown is illustrative and provisional until the grammar
> slice ratifies it; the *typing* rules are the substance of this slice and
> must survive whatever surface syntax is chosen.
>
> Charter constraints that bind this slice (see `CHARTER.md`):
> trilingual 1:1:1 (English = Bangla script = Banglish, no subset);
> fast as C, measured against `gcc -O2`; memory-safe as Rust;
> compile-time fast as Go; assembly-written bootstrap seed; self-hosting
> endgame; accurate over volume.

---

## 1. The one law this slice exists to enforce

**No silent defaulting of an unknown type to `i64` — or to anything.**

Concretely, three distinct failures are forbidden, because all three have
the same shape: the compiler does not know a type, guesses `i64`, and emits
code whose meaning the programmer never wrote.

1. **Unresolved inference variable.** If, at the end of checking an item,
   a type variable created by inference is still unconstrained (or
   constrained only to "some integer" / "some float"), compilation fails
   with an ambiguity diagnostic. It does not default to `i64`/`f64`, it
   does not pick the "most common" type, and it does not emit code.
2. **Unknown name / unknown member / failed lookup.** An unresolved
   identifier, field, method, or type name is an error carrying a poison
   type (§9) used only to suppress cascading diagnostics. A poison type
   must never reach code generation and must never be materialised as
   `i64` (or a pointer, or a zero-sized placeholder) in any IR, assembly
   seed output, or object file.
3. **Missing annotation where one is required.** Function parameters,
   return types, struct fields, and the other positions listed in §6 are
   never inferred from call sites or usage. Absence is an error at the
   declaration, not an invitation to infer — and never `i64`.

This is deliberately stricter than all three reference languages:

| Language | Ambiguous integer literal | Unknown / unannotated |
|---|---|---|
| C | Literal gets a type from its spelling/value (`int`, `long`, …); undeclared identifier is an error (modern C), but implicit conversions silently change types everywhere. | Implicit `int` historically; now an error, but conversions remain silent. |
| Rust | Defaults to `i32` if unconstrained (integer fallback). | Function signatures must be annotated; unknown names are errors. |
| Go | Untyped constant adapts; if it must materialise, defaults to `int`. | `:=` infers from RHS; zero values silently fill absence. |
| **Pirbaba v2** | **No fallback. Unconstrained ⇒ compile error naming the literal and asking for an annotation or suffix.** | **Required annotations are required; unknown ⇒ error + poison, never `i64`.** |

Rationale: a defaulted `i64` is a silent semantic decision about width,
signedness, overflow behaviour, ABI, and memory layout. On a language whose
charter promises C speed and Rust safety, width and signedness are exactly
the decisions that must be visible in the source. The cost — an occasional
extra annotation — is the point.

Corollary: there is no `--default-int`, no per-file pragma, and no
"bootstrap mode" that re-enables defaulting. The assembly bootstrap seed
obeys the same rule; if the seed cannot yet check a program, it must reject
it, not guess. A bootstrap that guesses teaches the self-hosted compiler to
guess.

---

## 2. Scope

In scope:

- The inference model: what is inferred, from what, and where inference
  stops.
- Typing of integer (and, by extension, float/char/bool) literals.
- Annotation positions: required, optional, forbidden.
- Diagnostics for ambiguity, mismatch, and literal out of range.
- Implementation design constraints for the assembly seed and the future
  self-hosted checker.
- Tests and acceptance criteria, including C/Rust/Go comparison gates.

Out of scope (owned by other slices; this slice only fixes the interface):

- Ownership/borrow checking, lifetimes, `unsafe` (safety slice). Inference
  must not invent lifetimes or references (§5.7).
- Generics declaration syntax, trait/interface resolution, coherence
  (generics slice). This slice fixes how type arguments are *inferred*
  (§5.6), not how traits are declared.
- Numeric semantics: overflow behaviour of arithmetic, wrapping operators,
  float rounding (numeric slice). This slice fixes only which type an
  operation has and that literal range is checked at compile time.
- Grammar and keyword lexicon, including the Bangla/Banglish spellings of
  type names (§10). This slice requires the 1:1:1 property, it does not
  coin the words.
- Code generation and ABI. This slice requires that inference is fully
  erased before codegen and that no unresolved type reaches it.

---

## 3. Type universe assumed by this slice

The inference rules are stated over the following types. If another slice
adds or removes a type, the rules below apply to it unchanged unless that
slice explicitly amends this document.

- Signed integers: `i8 i16 i32 i64 i128 isize`
- Unsigned integers: `u8 u16 u32 u64 u128 usize`
- Floats: `f32 f64`
- `bool`, `char` (a Unicode scalar value), unit `()`, never `!`
- `str` (borrowed string slice) and owned string type (name TBD by std
  slice); byte slice `[u8]`-family types
- Arrays `[T; N]`, slices `[T]`, tuples `(T, U, …)`, references `&T`,
  `&mut T`, raw pointers (only inside `unsafe`, safety slice)
- Named types: structs, enums, type aliases
- Function types `fn(T) -> U`
- Inference variables `?T` (internal only; never writable in source) and
  the poison type `␀` (internal only; §9)

There is **no** `int`, `long`, `uint`, or platform-default integer type in
the source language. `isize`/`usize` exist for indexing and pointer-sized
quantities and must be written explicitly when wanted. This removes the
C/Go ambiguity at the root: there is no "the integer type" to default to.

No implicit numeric conversions exist. `i32` is not a subtype of `i64`,
`u8` does not widen to `u32`, integer does not convert to float. The only
adaptation in the language is literal adaptation (§7) and the never type
(§5.5). Every other conversion is an explicit `as` cast or a named
conversion, whose checking rules belong to the numeric slice; inference
treats a cast target as an annotation (§6.3).

---

## 4. Inference model

### 4.1 Local, bidirectional, annotation-anchored

Inference is **local to a function body** (or constant/static initialiser)
and **bidirectional**:

- **Synthesis** (`⇒`): most expressions synthesise a type bottom-up from
  their parts: literals (as constrained variables, §7), names (from their
  declarations), calls (from the callee's annotated signature), operators
  (from operand types, §5.4).
- **Checking** (`⇐`): where an expected type is known — an annotation, a
  function argument position, a return position, an assignment target, a
  struct field initialiser, an array element position — the expression is
  checked against it, and that expectation propagates inward (into literal
  adaptation, branch joins, closure bodies, empty collections).

Unification variables are created for: unsuffixed numeric literals,
unannotated `let` bindings, generic type arguments not written explicitly,
closure parameter/return types when the closure is checked against a known
function type, and empty-collection element types. Every such variable must
be solved by unification with a concrete type before the item is finished,
or §1 applies.

Inference never crosses an item boundary. A function's signature is fully
annotated (§6.1); callers use it as ground truth and never feed constraints
back into the callee. This is the Rust/Go choice over the ML choice, taken
for three charter reasons: compile speed (no whole-program constraint
solving; items check independently and in parallel), diagnostic quality
(errors point at one body, not at a distant call site), and bootstrap
feasibility in assembly (a per-body solver fits in a seed; a global solver
does not).

### 4.2 Unification, not subtyping

Unification is structural equality over types, with exactly these
exceptions:

1. A literal variable (§7) unifies with any integer (resp. float) type,
   subject to range checking, and then *becomes* that type.
2. The never type `!` unifies with any type (§5.5).
3. A poison type unifies with anything, silently, to stop cascades (§9) —
   but poisons the item: no code is emitted for an item containing poison.
4. Reference reborrowing/coercion, if the safety slice adopts it, is a
   checking-mode rule, not unification, and must be specified there. Until
   then, `&T` unifies only with `&T`.

There is no numeric subtyping, no "best common type" widening, and no
join that invents a wider integer. `if c { x_i32 } else { y_i64 }` is a
type error, not an `i64`. The programmer writes the cast; the compiler
never widens silently — silent widening is silent defaulting wearing a
different hat.

### 4.3 Determinism and order independence

The result of inference for a body must not depend on the order in which
constraints happen to be visited. If two constraints conflict, the error is
reported at the constraint that a left-to-right, source-order traversal
encounters second — diagnostics are deterministic even though solving is
order-independent. Reordering independent statements must not change any
inferred type. (Test T-DET, §11.)

### 4.4 No inference from later mutation or later use across statements

A `let` binding's type is fixed by its initialiser and annotation at the
point of declaration. Later uses may *constrain* a still-open variable
created by that initialiser (e.g. an unsuffixed literal), because that is
the same variable; but a later assignment of a different type is an error,
never a re-typing of the binding. There is no flow-sensitive re-typing,
no "the variable becomes `i64` after the third assignment".

---

## 5. Inference rules by construct

Notation: `Γ ⊢ e ⇒ T` synthesis, `Γ ⊢ e ⇐ T` checking. `?n` is an integer
literal variable, `?f` a float literal variable, `?T` a general variable.

### 5.1 Bindings

- `let x = e;` — `x` gets the synthesised type of `e`. If `e` is an
  unsuffixed literal (or contains open variables), `x`'s type is that
  variable, to be solved by later constraints in the same body or rejected
  under §1.
- `let x: T = e;` — `e` is checked against `T`; `x : T` exactly, even if
  `e` could synthesise something "more precise". The annotation is the
  type; there is no narrower hidden type.
- `let mut x = e;` — same as `let`; mutability does not affect inference.
  In particular, `mut` never triggers defaulting (contrast Rust's
  fallback interacting with mutability in old editions — not reproduced).
- Destructuring patterns: each bound name gets the corresponding component
  type of the scrutinee. Pattern literals are checked against the
  scrutinee type (§7.5).
- Shadowing creates a new binding with its own type; the shadowed binding's
  type is irrelevant. Shadowing with a different type is legal and must not
  be warned into an error, but the two bindings are unrelated variables.

```text
let a = 1;            // ERROR: ?n unconstrained at end of body (§1)
let b: i64 = 1;       // ok: literal adapts to i64
let c = 1i64;         // ok: suffix fixes the type
let d = b + 1;        // ok: d : i64, literal adapts via operator rule
let e = f();          // ok iff f's annotated return type is concrete
```

### 5.2 Assignment and compound assignment

`x = e` requires `e ⇐ type(x)`; it never changes `type(x)`. Compound
assignment `x += e` is typed as the corresponding binary operation with
result checked against `type(x)`, so `let mut x: i32 = 0; x += 1;` adapts
the literal to `i32`, and `x += y_i64` is an error, not a widening.

### 5.3 Control flow joins

- `if c { a } else { b }` in expression position: `c ⇐ bool` (no truthy
  integers, no truthy pointers). Branch types must unify; a literal in one
  branch adapts to the other branch's type; literals in both branches
  create one shared `?n` still needing an outer constraint. A missing
  `else` makes the whole expression `()` and requires the branch to be
  `()` or `!`.
- `match`: arm types must unify pairwise under the same rule; the first
  arm does not get to dictate a default for the rest.
- Loops: `loop { … break v; }` — all `break` values unify; `while`/`for`
  loops are `()` unless the grammar slice gives them value semantics, in
  which case the same join rule applies. `for x in iter` binds `x` to the
  iterator's item type from its (annotated or inferred) type; inference
  does not guess an item type for an unknown iterator.
- Early `return e` checks `e` against the annotated return type. A bare
  `return` is legal only if the return type is `()`.

### 5.4 Operators

- Arithmetic `+ - * / %`: both operands must unify to the *same* numeric
  type; result is that type. `i32 + i64` is an error. `1 + x_i32` adapts
  the literal. `1 + 2` alone is `?n`, still needing a constraint.
- Bitwise/shift: operands same integer type; shift amount may be any
  unsigned integer type or an adapting literal — the shift-amount rule is
  the single sanctioned exception to "same type", because forcing
  `x_i64 << y_i64` is noise; the exception must be stated in the numeric
  slice and tested. Result is the left operand's type.
- Comparison `== != < <= > >=`: operands unify with each other; result
  `bool`. Comparing different integer widths is an error, not a widening.
  Comparing a literal against a typed value adapts the literal (with range
  check: `x_u8 == 256` is a compile error, §7.4).
- Logical `&& || !`: operands `bool` only.
- Unary `-`: operand numeric; on an unsuffixed literal it participates in
  the literal's range check (§7.3). Unary `-` on an unsigned typed value
  is an error. `!` on integers is bitwise-not if the numeric slice so
  defines; on `bool` it is logical-not; the operand type decides, and an
  unconstrained `!x` where `x` is a literal is ambiguous and rejected.
- Indexing `a[i]`: `i` must be `usize` or an adapting literal checked
  against `usize`. A typed `i64` index is an error requiring an explicit
  cast — indexing is where silent `i64` would do the most damage, so it
  gets no implicit conversion in either direction. Result is the element
  type; bounds behaviour belongs to the safety slice.

### 5.5 Never, unit, and divergence

`!` (from `panic`-family builtins, `return`, `break`/`continue` in
expression position, infinite `loop` without value-break) unifies with any
expected type. `()` unifies only with `()`. A block whose last expression
is absent is `()`; a block ending in `;` is `()` even if the expression
before the `;` had a type — and that discarded type is still fully checked
(discarding a `Result`-like value may warn under a future lint slice, but
inference itself is silent).

### 5.6 Calls, generics, methods

- A call's argument expressions are checked against the callee's annotated
  parameter types; the result is the annotated return type. Argument
  position is therefore a literal-adaptation site: `f(1)` where
  `f(x: i32)` adapts `1` to `i32`.
- Generic type arguments are inferred by unifying argument types against
  parameter types. If a type parameter is determined by no argument and
  not by the expected result type, it is ambiguous and rejected under §1 —
  generic parameters have no defaults in inference (declared defaults, if
  the generics slice allows them, are a declaration-site feature and must
  be written in the declaration, never invented by the checker).
- Explicit type arguments (turbofish or grammar-slice equivalent) act as
  annotations and are checked, not trusted: `f::<i32>(x_i64)` is an error.
- Method calls: receiver type determines the impl; inference does not
  search other types for a same-named method, and an unknown method is
  poison (§9), not a guess. Autoref/autoderef, if adopted, belongs to the
  safety slice and must not change the *value* type inferred.
- Closures: parameter and return types may be omitted **only** when the
  closure is checked against a known function type (argument position,
  annotated binding). A closure bound by bare `let f = |x| x + 1;` with no
  expected type is ambiguous — `x` is unconstrained — and rejected with a
  diagnostic asking for parameter annotations. Closure bodies are checked
  with the same rules as function bodies; captured variables keep their
  declared/inferred types.

### 5.7 References and places

Inference never inserts a reference, dereference, move, or copy that
changes a value's type. `let r = &x;` gives `r : &T` where `x : T` because
`&` is written. Passing `x` where `&T` is expected is an error (or a
safety-slice reborrow rule if `x` is already a reference), never an
automatic `&`. This keeps the memory model visible, per the Rust-safety
charter point, and keeps inference from hiding allocation or aliasing.

### 5.8 Collections and aggregates

- Array literal `[a, b, c]`: element types unify; length is the count.
  `[1, 2, 3]` is `[?n; 3]` until constrained. `[]` is `[?T; 0]` and is
  ambiguous without an expected type — `let xs = [];` is an error, not
  `[i64; 0]`.
- Repeat literal `[v; N]`: `N` is a compile-time `usize` constant
  (checked as such, §7.5); element type from `v`.
- Tuple literal: componentwise synthesis; `(1, true)` is `(?n, bool)`.
- Struct literal: field expressions checked against declared field types;
  missing/extra/duplicate fields are errors; field types are never
  inferred from the literal (declaration is annotated, §6.1).
- Enum variant construction: payload checked against declared payload
  types; a bare variant with no expected type is fine iff the enum type is
  determined by the variant's own declaration (qualified construction) —
  inference does not guess which enum an unqualified variant belongs to
  unless the grammar slice defines expected-type-driven variant lookup,
  in which case it requires an expected type and errors without one.

### 5.9 Constants and statics

`const`/`static` items require a type annotation (§6.1) and their
initialisers are checked against it, in a const-evaluation context.
Unsuffixed literals inside adapt to the annotation; a `const` whose value
expression contains an unconstrained variable is impossible by construction
because the annotation anchors it — which is exactly why the annotation is
mandatory there.

---

## 6. Annotations

### 6.1 Required annotation positions

The following must be annotated in source. Absence is a dedicated
diagnostic (`E-ANN-REQUIRED`, §8), reported at the declaration, in all
three languages (§10). Inference must not fill these in from usage, and
must not fill them with `i64`.

- Function parameters (every parameter, including `self`-adjacent typed
  parameters; receiver shorthand, if any, is grammar-slice territory).
- Function return type, except that omission may be defined by the grammar
  slice to mean `()` — if so, omission *means* `()`, it does not mean
  "infer from `return` statements". Returning a value from a
  return-type-omitted function is then an error.
- Struct fields, enum variant payloads, type alias right-hand sides
  (an alias is a name for a written type, never for an inferred one).
- `const` and `static` items.
- Trait/interface method signatures, and associated type declarations
  (generics slice owns the details; the annotation requirement is fixed
  here).
- Closure parameters when the closure has no expected function type (§5.6).
- Any `let` whose initialiser leaves a variable unconstrained — required
  *in effect*, enforced by the ambiguity diagnostic rather than by syntax:
  the programmer may instead suffix a literal or add a downstream
  constraint, but may not leave it open.

### 6.2 Optional annotation positions

- `let`/`let mut` bindings whose initialiser fully determines the type.
  An annotation here is checked for equality with the inferred type; a
  redundant-but-correct annotation is accepted silently (it is
  documentation), a wrong one is a mismatch error at the annotation.
- Closure parameters/return when an expected function type exists.
- Generic type arguments when inferable from arguments/result (§5.6).

### 6.3 Ascription and casts

- Type ascription on an expression, `(e : T)` if the grammar slice adopts
  it, checks `e ⇐ T` and synthesises `T`. It is the sanctioned way to
  anchor a literal mid-expression: `(1 : i32) + x` — though suffixes
  (§7.2) are preferred for literals.
- `as` casts: the target type is an annotation site for checking purposes
  but casts do **not** adapt literals through themselves in reverse:
  `1 as i32` is legal (literal adapts to cast target), while
  `(x_i64 + 1) as i32` types the addition as `i64` first — the cast does
  not reach inside and re-type the addition. Cast legality (which pairs
  are allowed) belongs to the numeric slice.

### 6.4 Forbidden annotations

- Annotating with an inference placeholder (`let x: _ = …`) is **not**
  part of v2 unless a later slice adds it deliberately. Rationale: `_`
  in a signature position would reopen the door §1 closes. If added
  later, `_` must mean "infer within this body, error if ambiguous",
  never "default", and must remain forbidden in §6.1 positions.
- Annotating a binding with a type and then relying on a *different*
  inferred type downstream (e.g. treating `let x: i32` as `i64` after a
  cast-free assignment) is a mismatch error, always.

---

## 7. Integer literal typing

### 7.1 Literal forms

Decimal, hexadecimal (`0x`), octal (`0o`), binary (`0b`), with `_`
separators between digits (not leading, trailing, or doubled — grammar
slice owns exact lexing; this slice owns typing). A literal with a `.` or
exponent is a float literal (§7.6); a literal in quotes is `char`/`str`
and never adapts to an integer type. There are no implicit
char-to-integer or bool-to-integer literals.

### 7.2 Suffixed literals

A suffix names the type exactly: `1i32`, `0xFFu8`, `42usize`, `7i128`.
A suffixed literal synthesises that type, is range-checked against it
(§7.4), and unifies only with itself: `1i32 + x_i64` is an error, and
`let x: i64 = 1i32;` is an error (the suffix already decided; the
annotation disagrees). Suffixes are part of the 1:1:1 lexicon (§10): the
set of suffixes is identical in English, Bangla, and Banglish source, and
if localised suffix spellings are ever introduced they must be introduced
for the complete set at once.

### 7.3 Unsuffixed literals: constrained variables, not defaults

An unsuffixed integer literal synthesises a fresh integer variable `?n`
carrying (a) the literal's mathematical value as an arbitrary-precision
integer, and (b) its source span. `?n` may unify with any integer type
(`i8…i128`, `isize`, `u8…u128`, `usize`) — and only an integer type:
unifying `?n` with `f64`, `bool`, `char`, or a named type is an error,
even if the value would fit. When `?n` is solved, the value is
range-checked against the solved type (§7.4). If `?n` is never solved by
the end of the item, §1 applies: ambiguity error, with a help message
offering the two fixes (annotate the binding / suffix the literal). The
help message must not present `i64` as *the* fix; it may show an example
annotation but must make clear the choice is the programmer's. (Showing
`i64` as the example in every diagnostic would recreate the default
socially even if the checker does not; examples should echo a type already
present in the surrounding code when one exists.)

Multiple unsuffixed literals unified together (e.g. `let xs = [1, 2, 3];`
later used as `[u8; 3]`) share one variable and are range-checked
individually against the solved type, each error pointing at its own
literal.

Negation: `-128` is unary minus applied to `128`, but for range purposes
the checker must treat a directly-negated literal as a signed value so
that `let x: i8 = -128;` and `let x: i64 = -9223372036854775808;` are
legal even though `128`/`9223372036854775808` alone overflow the positive
range. Parenthesised or computed negation (`-(128)`, `-x`) follows the
ordinary operator rule. Negating an unsuffixed literal keeps it a `?n`
with a negative value, which then cannot unify with any unsigned type
(range error, not silent wraparound).

### 7.4 Range checking

Every literal, suffixed or adapted, is checked at compile time against its
final type: `let x: u8 = 256;` and `let x: u8 = -1;` and `256u8` are
compile errors (`E-LIT-RANGE`), never truncation, never wraparound, in
debug and release alike. There is no build mode in which an out-of-range
literal compiles. The diagnostic states the literal, the target type, and
that type's range. This is a safety-charter rule: C's silent truncation of
constants is explicitly not inherited.

### 7.5 Literals in constant and pattern positions

- Array lengths, repeat counts, and other const-generic positions require
  a compile-time `usize` value; an unsuffixed literal there is checked
  against `usize` (that position *is* the annotation), a suffixed
  non-`usize` literal is an error, and a negative value is a range error.
- Patterns: a literal pattern is checked against the scrutinee type with
  the same adaptation and range rules (`match x_u8 { 256 => … }` is a
  range error, not an unreachable arm). Suffixed patterns must match the
  scrutinee type exactly.
- `const` initialisers: §5.9. Const evaluation must not be used to smuggle
  an unconstrained type past §1; the annotation anchors it.

### 7.6 Float, char, bool literals

- Unsuffixed float literals (`1.0`, `1e10`) synthesise `?f`, unifying only
  with `f32`/`f64`, range/precision-checked per the numeric slice
  (overflow to infinity from a finite literal is an error unless the
  numeric slice explicitly rules otherwise). Unconstrained `?f` is an
  ambiguity error — no `f64` default, mirroring §1. Suffixed `1.0f32`
  behaves like suffixed integers. An integer literal never adapts to a
  float type (`let x: f64 = 1;` is an error; write `1.0`), and a float
  literal never adapts to an integer type.
- `true`/`false` are `bool`, full stop. `'a'` is `char`. Neither adapts.
- String literals synthesise the string-slice type defined by the std
  slice; byte-string literals, if adopted, synthesise the byte-slice type.
  Neither adapts to an integer or pointer type. There is no C-style
  "string literal decays to `char*`" and no null literal of any type
  (no-null is a charter safety point; absence is an `Option`-family type
  from the std slice, whose payload inference follows §5.6/§5.8).

---

## 8. Diagnostics

Every diagnostic in this slice exists in English, Bangla script, and
Banglish with identical code, span, and severity (§10). Codes are stable
identifiers; message wording may improve, codes may not be reused.

| Code | Condition | Must include |
|---|---|---|
| `E-TYPE-AMBIG` | Inference variable (incl. `?n`/`?f`) unsolved at end of item | Span of the literal/binding that created it; what constraint is missing; the two fixes (annotate / suffix); **no** suggested default type presented as the answer |
| `E-TYPE-MISMATCH` | Two concrete types fail to unify | Both types, both spans (expected vs found), which construct forced the equality |
| `E-LIT-RANGE` | Literal value outside final type's range | Literal text, target type, type's min/max |
| `E-ANN-REQUIRED` | Missing annotation in a §6.1 position | The position, an example of the annotated form (with a placeholder type name, not a preselected `i64`) |
| `E-UNKNOWN-NAME` | Unresolved identifier/type/field/method | The name, nearest in-scope candidates if any; note that checking continued with poison and no code will be emitted |
| `E-LIT-TYPE` | Literal unified with a non-numeric (or wrong-family) type | Literal, attempted type, the family it can adapt to |

Rules for all diagnostics:

- One root-cause error per construct; poison (§9) suppresses cascades.
  A single missing annotation must not produce forty mismatch errors.
- Spans point at source the programmer wrote, never at a synthesised
  default. If the compiler cannot name the span, that is a compiler bug,
  not a reason to print a spanless error.
- Diagnostics are deterministic (§4.3) and snapshot-tested in all three
  languages (§11).
- No diagnostic may say or imply "assuming `i64`". The phrase and the
  behaviour are both banned; a test greps diagnostic output for it
  (T-NODEFAULT, §11).

---

## 9. Poison type and error recovery

When checking cannot determine a type because of an error already reported
(unknown name, unknown field, malformed annotation, …), the expression
gets the poison type `␀`. Poison unifies with everything without further
diagnostics, propagates through operators/calls/joins, and marks the
containing item as failed. A failed item produces **no** code, **no** IR,
and **no** object output, and any item depending on its signature fails
with a single "depends on failed item" note rather than a cascade.

Poison is an internal checking device only. It has no size, no alignment,
no ABI, and no representation in any later phase. The specific historical
failure this prevents: a checker that represents "unknown" as `i64` in its
type table, so that recovery code, codegen, or a later pass silently
treats the unknown as a real 64-bit integer. In Pirbaba the type
representation must make poison unrepresentable as any concrete type
(§12.2), and a debug assertion / verifier pass must reject any item
reaching codegen containing poison or an unsolved variable. That verifier
is part of acceptance (§13), not an optional lint.

---

## 10. Trilingual 1:1:1 obligations

- Type names (`i64`, `bool`, `char`, …) and literal suffixes are either
  (a) identical tokens in English, Bangla-script, and Banglish source, or
  (b) localised for the **complete** set in all three. A partial set —
  some types localised, others not — violates the charter and blocks
  release of this slice. Which of (a)/(b) holds is decided by the lexicon
  slice; this slice forbids the partial middle. Until that decision,
  examples here use the neutral spellings and claim nothing about final
  Bangla/Banglish forms. **No Bangla or Banglish spelling is coined in
  this document**, because inventing one here without the lexicon slice
  would create exactly the subset drift the charter bans.
- Inference behaviour is identical regardless of source language: the same
  program in the three languages infers the same types, accepts/rejects
  identically, and emits identical code. A test compiles the §11 corpus in
  all three forms and diffs inferred-type dumps (T-TRI, §11).
- Every diagnostic in §8 ships in all three languages before the slice is
  accepted; an English-only diagnostic is an unfinished diagnostic.
- Inferred-type dumps / hover-style tooling output, when they exist, must
  be available in all three languages on the same terms.

---

## 11. Test plan

All tests are to be written with the implementation; none exist yet.
"Corpus" = a directory of small `.prr` programs each with an expected
verdict (accept + inferred-type dump, or reject + diagnostic code/span),
run by the test harness in all three source languages where applicable.

### 11.1 Positive (must accept, with exact inferred types)

- **T-POS-01** Annotated binding adapts literal: `let x: i32 = 1;` → `x:i32`.
- **T-POS-02** Suffixed literal: `let x = 1u8;` → `x:u8`.
- **T-POS-03** Operator propagation: `let y: i16 = 2; let x = y + 1;` → `x:i16`.
- **T-POS-04** Argument adaptation: `f(1)` with `f(i32)`; result type from signature.
- **T-POS-05** Branch join adaptation: `if c { 1 } else { x_i32 }` → `i32`.
- **T-POS-06** Array adaptation: `let xs: [u8; 3] = [1, 2, 3];`.
- **T-POS-07** Generic inference from arguments and from expected result.
- **T-POS-08** Closure with expected function type, parameters omitted.
- **T-POS-09** Edge literals: `i8 = -128`, `i64 = -9223372036854775808`,
  `u64 = 18446744073709551615`, `0xFFu8`, `0b1010u8`, `1_000_000i32`.
- **T-POS-10** Never joins: `let x: i32 = if c { 1 } else { panic() };`
  (builtin name per std slice).
- **T-POS-11** Redundant correct annotation accepted; shadowing with a
  different type accepted.
- **T-POS-12** Index with literal and with `usize` variable.

### 11.2 Negative (must reject, with exact diagnostic code)

- **T-NEG-01** `let x = 1;` unused → `E-TYPE-AMBIG`. **The headline test.**
- **T-NEG-02** `let x = 1.0;` → `E-TYPE-AMBIG` (no `f64` default).
- **T-NEG-03** `let xs = [];` → `E-TYPE-AMBIG` (no `[i64; 0]`).
- **T-NEG-04** `fn f(x) -> i32 { … }` → `E-ANN-REQUIRED` (no inferred/`i64` param).
- **T-NEG-05** Unknown identifier in arithmetic → `E-UNKNOWN-NAME`, single
  error, no cascade, no code emitted.
- **T-NEG-06** `let x: u8 = 256;`, `let x: u8 = -1;`, `256u8` → `E-LIT-RANGE`.
- **T-NEG-07** `x_i32 + y_i64` → `E-TYPE-MISMATCH` (no widening).
- **T-NEG-08** `let x: f64 = 1;` → `E-LIT-TYPE`; `let x: i32 = 1.0;` likewise.
- **T-NEG-09** Bare closure `let f = |x| x + 1;` → `E-TYPE-AMBIG`/`E-ANN-REQUIRED`.
- **T-NEG-10** Generic parameter determined by nothing → `E-TYPE-AMBIG`.
- **T-NEG-11** `a[i_i64]` → `E-TYPE-MISMATCH` (index must be `usize`/literal).
- **T-NEG-12** Suffixed/annotation disagreement: `let x: i64 = 1i32;`.
- **T-NEG-13** `if 1 { … }` → mismatch (`bool` required, no truthiness).
- **T-NEG-14** Return value from `()`-returning function; missing return
  value from value-returning function.
- **T-NEG-15** Pattern literal out of range: `match x_u8 { 256 => … }`.

### 11.3 Property / meta tests

- **T-NODEFAULT** For every negative corpus program, assert: exit is
  failure, no object/IR output file is produced, and diagnostic output in
  all three languages contains no "assuming/defaulting to `i64`"-style
  recovery claim. Additionally, a source-level audit: the checker's type
  representation has no code path converting poison/unsolved → concrete
  (§12.2); the audit is a reviewed checklist item, not just a grep, because
  the conversion could hide behind a generic "default type" helper.
- **T-DET** Permuting independent statements / declarations in corpus
  programs does not change inferred-type dumps or verdicts.
- **T-ANNOT-ERASE** Adding a correct redundant annotation to any `let` in
  the positive corpus does not change any inferred type or emitted code.
  (Annotations constrain; they do not secretly re-type.)
- **T-TRI** Corpus in English/Bangla/Banglish: identical verdicts,
  identical inferred-type dumps, diagnostics equal modulo language.
- **T-FUZZ** Fuzz the checker with mutated corpus programs: it must never
  crash, never emit code for a rejected program, and never accept a
  program containing an unsolved variable (checked by the §9 verifier
  running in the fuzz harness).
- **T-VERIFY** The pre-codegen verifier (§9) rejects hand-crafted IR
  containing poison/unsolved variables, proving the gate works even if
  the checker regresses.

---

## 12. Implementation design (requirements, not existing code)

### 12.1 Algorithm

Per item: walk the body once, generating unification variables and
constraints in source order; solve with union-find + structural
unification; then a finalisation pass that (a) range-checks every literal
against its solved type, (b) rejects any unsolved variable with
`E-TYPE-AMBIG` at its creation span, (c) rejects poison-bearing items.
Occurs check is required (a variable must not unify with a type containing
itself — reachable via closures/generics) and its failure is
`E-TYPE-MISMATCH` with both spans. No backtracking search: if a future
feature (e.g. trait resolution) needs search, it lives in that slice and
must present this slice with solved types or ambiguity, never with a
guess.

Complexity budget: checking a body is near-linear in body size
(union-find with path compression; structural unification linear in type
size). Pathological nested-generic types must hit a documented depth/size
limit with a diagnostic, not exponential blowup or stack overflow — a
compile-time DoS in the checker breaks the Go-compile-speed charter point
just as surely as a slow algorithm.

### 12.2 Representation (assembly seed and self-hosted)

- Types are tagged nodes in an arena; the tag set includes `VAR` (unsolved),
  `POISON`, `INT_LIT`/`FLOAT_LIT` (value + span), and one tag per concrete
  type constructor. `VAR` and `POISON` must be distinct tags from every
  concrete tag, and no default/zero tag value may alias a concrete type —
  in particular, tag `0` must not mean `i64`. (In assembly this is a
  one-line decision with permanent consequences: a zeroed type slot must
  read as poison/unsolved, never as a valid integer. Zero-initialised
  memory is the most likely source of a silent `i64`, so the encoding
  must make the lazy bug fail loudly.)
- Literal values are stored arbitrary-precision (at minimum: sign +
  128-bit magnitude + an overflow flag beyond that) until range-checked;
  truncating a literal to 64 bits during lexing would silently change
  `18446744073709551616` into something that fits, which is §1's failure
  in lexer form.
- Every variable records its creation span and the construct that created
  it, so `E-TYPE-AMBIG` can point at the right place without heuristics.
- The checker emits a typed AST/IR only for fully solved, poison-free
  items; the §9 verifier re-checks that invariant independently before
  codegen. Defence in depth is deliberate: the law in §1 is important
  enough to enforce twice.

### 12.3 Bootstrap staging

The assembly seed implements the subset needed to compile the first
self-hosted checker, but the *rules* do not shrink with the subset: a
construct the seed cannot check is rejected with an "unsupported in
bootstrap" diagnostic, never approximated with `i64`. Each bootstrap stage
lists which §11 tests it passes; the slice is done only when the
self-hosted checker passes all of them (§13).

---

## 13. Acceptance criteria

This slice is accepted only when **all** of the following hold, with
evidence (test output, benchmark numbers) attached to the accepting
change. Until then its status remains UNIMPLEMENTED and no claim below may
be made in README, release notes, or conversation.

1. **Rules:** §11.1 and §11.2 corpora pass in full, in all three source
   languages, with inferred-type dumps and diagnostic snapshots reviewed
   by a human (not merely generated and committed).
2. **No-default law:** T-NODEFAULT, T-FUZZ, and T-VERIFY pass; the §12.2
   representation audit is signed off in review, specifically confirming
   tag-0/zeroed-memory cannot read as `i64` and no poison→concrete or
   unsolved→concrete conversion exists.
3. **Diagnostics:** every §8 code has a snapshot in English, Bangla
   script, and Banglish; no diagnostic suggests a default type.
4. **Determinism/erasability:** T-DET and T-ANNOT-ERASE pass.
5. **Trilingual parity:** T-TRI passes; the type-name/suffix set is
   complete 1:1:1 under whichever option §10's lexicon decision took.
6. **Performance gates (§14):** measured and reported, pass or fail,
   against C, Rust, and Go on the same machine in the same run.
7. **Honesty gate:** any criterion not yet met is reported as not met.
   Partial completion is reported as partial, with the failing test names,
   never rounded up to "inference works".

---

## 14. C / Rust / Go comparison criteria

Inference itself must cost nothing at runtime — types are erased — so the
runtime comparison is about proving the *consequences* of inferred types
(widths, layouts) generate code as good as hand-annotated equivalents in
the reference languages. Compile-time comparison is where inference
actually spends its budget. All numbers measured on the same machine, same
session, reported with machine/toolchain versions; no number, no claim
(charter point 2). Thresholds below are targets to ratify before the first
benchmark run, not results.

### 14.1 Runtime (fast as C)

- Benchmark set: small numeric kernels (integer loop sum, array scan,
  matrix multiply inner loop, bit-twiddling/hash step) written idiomatically
  in Pirbaba (inferred locals, annotated signatures), C (`gcc -O2`), Rust
  (`rustc -O` / release), Go (`go build`). Same algorithm, same widths —
  widths written explicitly in C/Rust/Go to match what Pirbaba inference
  must produce, so the comparison tests inference correctness as well as
  codegen.
- Gate: Pirbaba geomean within **1.05×** of `gcc -O2` geomean across the
  set; no single kernel worse than **1.25×** without a written explanation
  accepted in review. Rust and Go numbers reported alongside for context,
  not as gates.
- Inference-specific check: for each kernel, the inferred-type dump is
  diffed against the hand-written widths; any divergence fails the run
  even if timings look good (fast wrong-width code is wrong code).

### 14.2 Safety (memory-safe as Rust)

- The §11.2 corpus is the safety evidence for this slice: out-of-range
  literals, width mismatches, truthiness, and unknown names are compile
  errors where C would compile (with warnings at best) and where Go would
  default. Each negative test notes the C/Rust/Go verdict on the
  equivalent program, so the comparison is explicit rather than asserted.
- Gate: zero §11.2 programs compile; zero accepted programs contain
  poison/unsolved types at codegen (T-VERIFY); fuzzing (T-FUZZ) finds no
  crash and no accept-with-unsolved in a documented run of at least
  100k mutated inputs (duration/count ratified with the harness).
- Inference must not weaken the safety slice: no inferred reference,
  lifetime, or `unsafe` capability (§5.7). A test asserts that removing
  annotations never makes a rejected program compile — inference only
  ever *determines* types the annotations already pinned down.

### 14.3 Compile time (fast as Go)

- Measure end-to-end compile of a fixed multi-file program (size ratified
  with the harness; suggested starting point ≈10k lines) plus a
  checker-only timing breakdown. Compare against Go compiling an
  equivalent program, and report Rust/C times for context.
- Gate: Pirbaba end-to-end within **2×** of Go on the same program, with
  the inference phase itself ≤ **15%** of Pirbaba's total compile time.
  A checker that needs whole-program solving to pass §11 has already
  failed this gate by design (§4.1) — the architecture is the first
  compile-time feature.
- Pathological-input check: deeply nested generics / long operator chains
  hit the §12.1 limits with a diagnostic in bounded time; compile time on
  the §11 corpus is reported per-test so regressions are visible.

### 14.4 Reporting

Every benchmark report states: machine, OS, compiler versions
(`gcc`, `rustc`, `go`, Pirbaba commit), exact commands, raw times, and
geomeans. A report missing any of these does not count toward §13.6.
Failing a gate is reported as failing, with the numbers; the response to a
failed gate is a fix or a charter-level decision by the user, never a
quietly lowered threshold.

---

## 15. Open questions (for user / sibling slices)

1. Type-name and suffix localisation: §10 option (a) identical tokens vs
   (b) fully localised sets. Blocks T-TRI finalisation.
2. Return-type omission meaning `()` (§6.1) vs always writing `-> ()`.
3. Type ascription `(e : T)` (§6.3): adopt, or rely on suffixes/annotations?
4. Shift-amount exception (§5.4): confirm, and which unsigned types allowed.
5. Float literal overflow-to-infinity (§7.6): error, or numeric-slice ruling?
6. Closure syntax and expected-type propagation through generic calls
   (§5.6): how far does checking-mode propagation reach?
7. Benchmark thresholds in §14 (1.05×/1.25×, 2× Go, 15% checker share):
   ratify or amend before the first measured run.

None of these questions blocks writing tests for §1; T-NEG-01 through
T-NEG-05 can be specified today and must be the first tests the
implementation passes.

---

## 16. Summary

Infer locally, annotate at boundaries, adapt literals to a type the
programmer actually wrote somewhere, and when the type is not determined,
stop and say so — in English, Bangla, and Banglish alike. Unknown is an
error with a span and a fix, never an `i64` with a shrug.
