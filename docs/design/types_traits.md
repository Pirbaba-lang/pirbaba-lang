# Pirbaba v2 — 25. Types: Traits

> **Status: SPEC / DESIGN ONLY — UNIMPLEMENTED.**
> The repository at the time of writing contains no compiler, parser,
> type checker, or code generator for this slice. Nothing in this
> document is implemented, tested, or verified. Every syntax example
> below is a proposal for v2, not a claim about existing behaviour.
> No acceptance criterion in §11 is currently met.
>
> Slice: trait definition, `impl` and conformance, method resolution,
> `dyn` vs static dispatch, trilingual (English / Bangla / Banglish)
> trait names.

---

## 1. Goals and non-goals

### 1.1 Goals

1. **Explicit, nominal conformance.** A type satisfies a trait only
   because an `impl` block says so — never by accidental shape match.
   This is the Rust position, chosen deliberately over Go's implicit
   structural interfaces (see §10).
2. **Zero-cost static dispatch by default.** Generic code bounded by a
   trait monomorphises; no vtable, no boxing, no hidden allocation.
3. **Opt-in dynamic dispatch.** `dyn Trait` gives type erasure with an
   explicit vtable, only where the programmer writes `dyn`.
4. **Coherence.** For any `(Trait, Type)` pair there is at most one
   `impl` in the whole program, so method resolution is never
   ambiguous across crates/packages.
5. **Trilingual parity.** Every trait keyword and every standard-library
   trait name has an English, a Bangla-script, and a Banglish (Roman
   Bangla) spelling that denote *the same* entity — not three similar
   entities. See §8.
6. **Teachability.** A beginner reading a trait error can tell which
   method is missing, which `impl` was expected, and where to write it,
   in the language they wrote the code in.

### 1.2 Non-goals (v2)

- Higher-kinded types / generic associated types beyond the simple
  associated-type form in §3.4 (deferred; must not be half-implemented).
- Negative impls (`impl !Send for T`) as stable surface — reserved
  syntax only, rejected with a "not yet" diagnostic.
- Specialisation (overlapping impls where one is more specific).
- Trait objects with generic methods (object-unsafe, §7.3).
- Reflection over traits at runtime.

---

## 2. Terminology

| Term | Meaning |
|---|---|
| Trait | A named set of required/provided methods, associated types, and associated constants. |
| Impl | A block asserting that a type conforms to a trait, supplying the required items. |
| Conformance | The checked fact that an `impl` satisfies every requirement of its trait. |
| Inherent impl | `impl Type { ... }` — methods belonging to the type itself, no trait. |
| Bound | A constraint `T: Trait` on a generic parameter. |
| Object safety | Whether a trait can be used as `dyn Trait` (§7.3). |
| Coherence / orphan rule | The restriction on where an `impl` may be written (§5). |
| Vtable | Per-`(Type, Trait)` table of function pointers used by `dyn`. |

---

## 3. Trait definition

### 3.1 Basic form (proposed syntax)

```pirbaba
trait Drawable {
    fn draw(&self, canvas: &mut Canvas);
    fn area(&self) -> f64;

    // Provided (default) method: may be overridden, need not be.
    fn describe(&self) -> String {
        format!("area = {}", self.area())
    }
}
```

Rules:

- A trait body contains only: method signatures, provided methods,
  associated types, associated constants. No fields — a trait is
  behaviour, not data layout. (A trait needing data uses accessor
  methods or a supertrait, §3.3.)
- `self` receivers allowed: `self`, `&self`, `&mut self`,
  `self: Box<Self>` / `self: Rc<Self>` (smart-pointer receivers,
  static dispatch only unless object-safe, §7.3).
- A required method has no body and ends with `;`.
- A provided method has a body and may call other trait methods on
  `self`; dispatch of those calls follows the receiver's dispatch
  mode (static in generic code, vtable in `dyn` code).
- Visibility: trait items inherit the trait's visibility. A `pub trait`
  has all-`pub` items; per-item visibility inside a trait is an error.

### 3.2 Generic traits

```pirbaba
trait Convert<To> {
    fn convert(&self) -> To;
}
```

- A trait may take type parameters; `Convert<i32>` and `Convert<String>`
  are distinct conformance targets and may both be implemented for one
  type.
- Generic parameters on individual methods are allowed for static
  dispatch and make the trait object-unsafe (§7.3).

### 3.3 Supertraits

```pirbaba
trait Widget: Drawable + Send {
    fn on_click(&mut self);
}
```

- `T: Widget` implies `T: Drawable` and `T: Send`; callers may use
  supertrait methods without restating the bound.
- Implementing `Widget` for a type requires an existing (or same-module)
  `impl Drawable` and `impl Send` for that type; the compiler must
  name the missing supertrait impl in its diagnostic, not merely fail.
- Supertrait cycles (`trait A: B`, `trait B: A`) are a compile error
  naming the cycle path.

### 3.4 Associated types and constants

```pirbaba
trait Iterator {
    type Item;
    const MAX_BATCH: usize = 64;          // default allowed
    fn next(&mut self) -> Option<Self::Item>;
}
```

- An associated type is chosen once per `impl`; callers write
  `<T as Iterator>::Item` or, where unambiguous, `T::Item`.
- Associated types may carry bounds: `type Item: Clone;` — the impl's
  chosen type must satisfy them, checked at the impl site.
- Associated constants may have defaults; an impl may override.
  Constants are compile-time values, usable in const contexts.

### 3.5 Auto traits and marker traits

- Marker trait: no items, e.g. `trait Send {}`. Conformance is still
  explicit except for compiler-known auto traits.
- Auto traits (`Send`, `Sync` class): automatically implemented for a
  type iff all its fields are, unless a manual impl or a negative
  opt-out exists. The exact auto-trait list is a stdlib decision,
  recorded with the stdlib spec; this document only fixes the
  mechanism: auto-impl derivation must be explainable — a diagnostic
  for `T: !Send` must name the offending field and its type.

---

## 4. Impl and conformance

### 4.1 Basic form

```pirbaba
struct Circle { radius: f64 }

impl Drawable for Circle {
    fn draw(&self, canvas: &mut Canvas) { /* ... */ }
    fn area(&self) -> f64 { 3.14159 * self.radius * self.radius }
    // describe() inherited from the trait default
}
```

### 4.2 Conformance checking (all checked at the impl site)

An `impl Trait for Type` is accepted iff:

1. Every required method is present with an *exact* signature match:
   receiver kind, parameter types, return type, generic parameters,
   and lifetime/borrow annotations. A near-miss (e.g. `&mut self`
   where `&self` is required) is an error showing both signatures.
2. Every associated type is assigned exactly once, and the assigned
   type satisfies the associated type's bounds.
3. No item is supplied that the trait does not declare (typo guard:
   suggest the closest declared name).
4. No item is supplied twice.
5. Supertrait impls exist (§3.3).
6. Provided methods may be overridden or omitted, never required.
7. The impl does not violate coherence (§5).

Failure of any item rejects the whole impl; partial conformance does
not exist. There is no "mostly implements".

### 4.3 Generic and blanket impls

```pirbaba
impl<T: Drawable> Drawable for Box<T> {
    fn draw(&self, c: &mut Canvas) { (**self).draw(c) }
    fn area(&self) -> f64 { (**self).area() }
}

impl<T: Display> ToString for T { /* blanket impl */ }
```

- A blanket impl covers every `T` satisfying its bounds and therefore
  blocks any other impl of that trait for any type (coherence, §5).
  The diagnostic for a conflicting later impl must cite the blanket
  impl's location.
- Bounds on an impl (`impl<T: Clone> Clone for Wrapper<T>`) become
  part of conformance: `Wrapper<X>` is `Clone` only if `X` is.

### 4.4 Inherent impls

```pirbaba
impl Circle {
    fn new(radius: f64) -> Circle { Circle { radius } }
}
```

- Inherent methods belong to the type, are always in scope where the
  type is, and win method resolution over trait methods (§6).
- Multiple inherent impl blocks for one type in its defining module
  are allowed; inherent impls outside the defining module are not
  (same orphan logic as §5, with no trait to be local instead).

---

## 5. Coherence and the orphan rule

**Rule:** `impl Trait for Type` may be written only in the module/
package that defines `Trait` or the module/package that defines
`Type` (counting generic parameters: at least one of trait/type is
local, and any foreign type parameter must be covered by a local type
constructor — the standard Rust formulation).

**Uniqueness:** across the whole linked program, at most one impl per
`(Trait, Type, trait-generic-arguments)` triple. Overlapping impls —
including overlap only reachable through blanket impls or generic
instantiation — are compile errors naming both impl sites.

Rationale: without this, two libraries could each implement
`Display for i32` differently and method resolution would depend on
import order. Go avoids the problem by having no impls at all (and
paying with implicit conformance); C avoids it by having no traits
(and paying with hand-rolled vtables). Pirbaba pays with the orphan
rule, and the error message must teach the workaround: wrap the
foreign type in a local newtype and implement the trait for the
wrapper.

---

## 6. Method resolution

For a call `recv.method(args)` the compiler resolves in this order,
stopping at the first step that yields exactly one candidate:

1. **Inherent methods** of the receiver's type (after autoderef, §6.1).
2. **Trait methods** of traits *in scope* at the call site. A trait is
   in scope if imported, if it is a bound on the receiver's generic
   parameter, or if it is in the prelude. Trait methods of unimported
   traits are not candidates — but if exactly one unimported trait
   would match, the diagnostic must say "trait `X` provides `method`;
   import it" rather than "no method named `method`".
3. **Extension via autoderef/autoref** (§6.1) is interleaved with
   steps 1–2 by deref depth: shallower receiver adjustments are
   preferred over deeper ones, and at equal depth inherent beats trait.

### 6.1 Receiver adjustment

- Autoderef: `Box<Circle>` receiver may call `Circle` methods;
  chains deref through `Deref` impls until a match or exhaustion.
- Autoref: a `Circle` value may call `&self`/`&mut self` methods;
  `&Circle` may call `&self` methods but not `&mut self` unless the
  binding is `mut` and reborrow is legal.
- By-value `self` on a non-`Copy` receiver moves it; the compiler must
  not silently copy to make a call resolve.

### 6.2 Ambiguity and qualified syntax

If two in-scope traits provide the same method name for the receiver
type, the call is an error listing both traits — never a coin flip,
never import-order-dependent. The programmer disambiguates with
qualified syntax:

```pirbaba
<Circle as Drawable>::draw(&circle, &mut canvas);
Drawable::draw(&circle, &mut canvas);   // short form when type is inferable
```

### 6.3 Generic receivers

Inside `fn render<T: Drawable>(x: &T)`, only methods of `Drawable`,
its supertraits, and inherent methods of `T`'s bounds are callable.
Calling a method that exists on some concrete type but not on the
bound is an error at the generic definition, not at instantiation —
generics are checked once, against their bounds (no C++-style
instantiation-time surprises, no Go-style "works until it doesn't").

---

## 7. Static vs dynamic dispatch

### 7.1 Static dispatch (default)

```pirbaba
fn render<T: Drawable>(x: &T) { x.draw(&mut canvas); }   // generic
fn render2(x: &impl Drawable) { x.draw(&mut canvas); }    // sugar, same thing
```

- Monomorphised per concrete `T`: direct call, inlinable, zero
  runtime cost, code-size cost per instantiation.
- `impl Trait` in argument position is exactly sugar for a fresh
  generic parameter. `impl Trait` in return position means "one
  specific hidden type implementing the trait" — all return paths
  must yield the *same* concrete type.

### 7.2 Dynamic dispatch (`dyn`)

```pirbaba
let shapes: Vec<Box<dyn Drawable>> = vec![Box::new(circle), Box::new(square)];
for s in &shapes { s.draw(&mut canvas); }   // vtable call
```

- `dyn Trait` is an unsized type; it appears only behind a pointer:
  `&dyn Trait`, `&mut dyn Trait`, `Box<dyn Trait>`, `Rc<dyn Trait>`.
- A trait-object value is a fat pointer: `(data_ptr, vtable_ptr)`.
  The vtable is a per-`(Type, Trait)` static containing, in order:
  destructor, size, alignment, then one function pointer per
  dispatchable method (including supertrait methods, flattened).
  Vtable layout is an internal ABI detail but must be documented in
  the codegen spec before `dyn` ships, because FFI (§10, C row)
  depends on knowing it is *not* C-compatible by default.
- Coercion `Box<Circle>` → `Box<dyn Drawable>` is implicit only where
  the target type is known (let-binding annotation, argument, return,
  struct field); it never happens silently in a generic context.
- Upcasting: `dyn Widget` → `dyn Drawable` (supertrait) is allowed
  and adjusts only the vtable pointer, never the data pointer.
- Cost model, stated honestly to the programmer: one indirect call
  per method, no inlining across the boundary, possible cache miss on
  the vtable. This is the same cost as a C hand-rolled vtable or a
  Go interface call; the win over C is that the compiler builds and
  checks the table.

### 7.3 Object safety

A trait is usable as `dyn Trait` iff every method:

- has a `&self`, `&mut self`, or `self: Box<Self>` receiver
  (no by-value `self` on unsized `Self`, no `Self: Sized` methods —
  those are simply excluded from the vtable if marked `where Self: Sized`),
- takes no generic type parameters of its own,
- does not return `Self` by value,
- does not mention `Self` in argument position except through the receiver.

Associated types in a `dyn` trait must be pinned at the use site:
`dyn Iterator<Item = i32>`. Using a non-object-safe trait as `dyn`
is an error naming the offending method and which rule it breaks,
with a suggestion (bound it generically, or box the return, etc.).

### 7.4 Choosing

| Need | Use |
|---|---|
| One concrete type, known at compile time | generic / `impl Trait` |
| Heterogeneous collection, plugin boundary, recursive type | `dyn Trait` |
| Return "some drawable" from a function, single type | `impl Trait` |
| Return different drawables from different branches | `Box<dyn Drawable>` |

---

## 8. Trilingual trait names (English / Bangla / Banglish)

### 8.1 Principle

Parity is *same-to-same*: the three spellings are aliases for one
`TraitId`, resolved identically, producing identical programs. A trait
defined under one spelling may be implemented and used under another;
mixing languages in one file is legal (though style guides may frown).

### 8.2 Keywords of this slice

| English | Bangla | Banglish | Role |
|---|---|---|---|
| `trait` | `বৈশিষ্ট্য` | `boishishto` | trait definition |
| `impl` | `বাস্তবায়ন` | `bastobayon` | impl block |
| `for` | `জন্য` | `jonno` | `impl T for Type` |
| `dyn` | `গতিশীল` | `gotishil` | dynamic dispatch |
| `where` | `যেখানে` | `jekhane` | bound clauses |
| `type` (assoc.) | `ধরন` | `dhoron` | associated type |
| `self` | `নিজে` | `nije` | receiver |
| `Self` | `নিজেরধরন` | `nijerdhoron` | implementing type |

(Keyword spellings are proposals to be ratified against the master
keyword table; if that table differs, this table follows it — the
invariant is one entity, three spellings, not these exact strings.)

### 8.3 Standard-library trait names

Every stdlib trait ships all three names; user traits may declare
aliases with an attribute, and the compiler records all spellings in
the trait's metadata so diagnostics and docs can use any of them.

| English | Bangla | Banglish |
|---|---|---|
| `Display` | `প্রদর্শন` | `Prodorshon` |
| `Debug` | `ত্রুটি_খোঁজা` | `TrutiKhoja` |
| `Clone` | `অনুলিপি` | `Onulipi` |
| `Copy` | `নকল` | `Nokol` |
| `Drop` | `মুক্তি` | `Mukti` |
| `Iterator` | `পুনরাবৃত্তিকারী` | `Punorabrittikari` |
| `IntoIterator` | `পুনরাবৃত্তিতে` | `Punorabrittite` |
| `Add` / `Sub` / `Mul` / `Div` | `যোগ` / `বিয়োগ` / `গুণ` / `ভাগ` | `Jog` / `Biyog` / `Gun` / `Bhag` |
| `PartialEq` / `Eq` | `আংশিক_সমান` / `সমান` | `AngshikSoman` / `Soman` |
| `PartialOrd` / `Ord` | `আংশিক_ক্রম` / `ক্রম` | `AngshikKrom` / `Krom` |
| `Hash` | `হ্যাশ` | `Hash` (loanword, same in Banglish) |
| `Default` | `পূর্বনির্ধারিত` | `Purbanirdharito` |
| `Send` / `Sync` | `পাঠানো_যায়` / `ভাগ_করা_যায়` | `PathanoJay` / `BhagKoraJay` |
| `Sized` | `আকার_জানা` | `AkarJana` |
| `Fn` / `FnMut` / `FnOnce` | `কাজ` / `কাজ_বদলায়` / `কাজ_একবার` | `Kaj` / `KajBodlay` / `KajEkbar` |
| `Deref` / `DerefMut` | `নির্দেশ_খোলা` / `নির্দেশ_খোলা_বদলায়` | `NirdeshKhola` / `NirdeshKholaBodlay` |
| `From` / `Into` | `থেকে` / `ভেতরে` | `Theke` / `Bhetore` |
| `Read` / `Write` | `পড়া` / `লেখা` | `Pora` / `Lekha` |

Rules:

1. Alias resolution happens in name resolution, before type checking;
   the type checker sees only `TraitId`s. Two spellings can therefore
   never diverge semantically.
2. A user may not define a trait whose name collides with *any*
   spelling of an existing in-scope trait; the error names the
   colliding spelling and its language.
3. Diagnostics render trait/keyword names in the language of the
   surrounding source where determinable, else the user's configured
   diagnostic language, else English. The underlying error code is
   language-independent.
4. Documentation generated for a trait lists all three names.
5. Identifiers are Unicode-normalised (NFC) before comparison, so
   visually identical Bangla spellings with different code-point
   sequences are the same name — and a confusable-name warning is
   issued for names differing only by normalisation or zero-width
   characters.

---

## 9. Diagnostics requirements

Each error below must carry: error code, primary span, the trait and
type involved (in the source's language), and a concrete fix hint.

| Situation | Must say |
|---|---|
| Missing required method | method name + signature to write, trait definition span |
| Signature mismatch | expected vs found, first differing component highlighted |
| Unknown item in impl | closest declared name ("did you mean …") |
| Overlapping impls | both impl spans, which rule (blanket/generic) causes overlap |
| Orphan impl | which of trait/type is foreign; newtype workaround sketch |
| Ambiguous method call | both candidate traits; qualified-syntax example filled in |
| Trait not in scope | the trait to import, exact import line |
| Non-object-safe `dyn` | offending method + rule + suggested restructuring |
| Missing supertrait impl | the supertrait and where its impl should go |
| Bound not satisfied `T: Trait` | the concrete type, the missing impl, and (for auto traits) the offending field |

---

## 10. Comparison criteria: C / Rust / Go

Pirbaba's trait design is judged against these reference points.
"Criterion" = a testable property, not a vibe.

| Dimension | C | Rust | Go | Pirbaba v2 target (criterion) |
|---|---|---|---|---|
| Abstraction mechanism | Function-pointer structs, hand-built vtables, `void*` | Traits, explicit impls | Interfaces, implicit satisfaction | Explicit nominal traits (§4); conformance never accidental — test: a type with matching methods but no impl does **not** satisfy the trait |
| Type safety of dispatch | None: wrong vtable = UB | Checked at impl + call site | Checked at assignment/call | Same as Rust: no program that type-checks may dispatch to a wrong-signature function — fuzz + negative-test evidence (§11) |
| Static dispatch cost | Manual inlining only | Monomorphisation, zero-cost | No generics-era equivalent cost model; interfaces always dynamic (generics separate) | Generic trait call compiles to direct call; measured: no vtable load in disassembly of the §7.1 example |
| Dynamic dispatch cost | One indirect call (manual) | One indirect call via vtable | One indirect call via itab | One indirect call; benchmark within noise of hand-written C vtable on same workload (§11) |
| Coherence | N/A (no impls) | Orphan rule, one impl per pair | N/A (no impls; satisfaction is structural) | Orphan rule (§5); overlapping impls rejected across packages, not just within a file |
| Adding a method to a trait/interface | Breaks every manual vtable silently | Breaking unless default provided | Breaking for implementors (compile error at use) | Provided-method addition is non-breaking; required-method addition errors at every impl site with §9 diagnostic |
| Heterogeneous collections | `void*` + convention | `Box<dyn Trait>` | `[]Interface` natively | `Vec<Box<dyn Trait>>` (§7.2) with checked coercion |
| Compile-time checking of generics | Macros, unchecked | Checked against bounds once | Checked against constraints | Checked against bounds once (§6.3); error at definition, not instantiation |
| FFI | Native | `dyn` not C-ABI; manual `repr(C)` vtable needed | Not C-ABI | Same honesty as Rust: `dyn` is not C-compatible; a `repr(C)` manual-vtable escape hatch is documented, not implied |
| Learnability of errors | Linker/segfault | Good, sometimes verbose | Simple, sometimes silent (accidental satisfaction) | §9 table is the bar; each row has a golden-file diagnostic test |

Explicitly rejected imports:

- **From Go:** implicit structural satisfaction. Convenient, but it
  makes "does this type implement X?" unanswerable by reading the
  type, and lets a refactor silently change conformance.
- **From C:** unchecked `void*` polymorphism as the primary mechanism.
  It remains available only through explicit unsafe/FFI surface,
  outside this slice.
- **From Rust:** nothing rejected wholesale, but lifetime-heavy trait
  signatures must not be required for the common case; if Pirbaba's
  borrow model differs, trait syntax follows Pirbaba's model, not
  Rust's spelling.

---

## 11. Test plan and acceptance criteria

**Current state: none of this exists. All boxes unchecked.**

### 11.1 Test layers (to be built with the implementation)

1. **Parser tests** — trait/impl/dyn syntax in all three languages;
   round-trip parse → pretty-print → parse is identity on the corpus.
2. **Name-resolution tests** — alias equivalence: same program written
   in English, Bangla, Banglish, and mixed forms resolves to identical
   `TraitId` graphs; collision and confusable-name cases (§8.3).
3. **Conformance tests (positive)** — required/provided methods,
   associated types/constants, supertraits, generic traits, blanket
   impls, inherent + trait impls coexisting.
4. **Conformance tests (negative)** — one test per row of §4.2 and §9,
   asserting error code and span, golden-file diagnostic text in all
   three languages.
5. **Coherence tests** — overlapping impls within a package, across
   packages, and via blanket impls; orphan-rule accept/reject matrix
   (local trait, local type, both foreign, generic-covered).
6. **Method-resolution tests** — inherent-beats-trait, autoderef
   chains, autoref, ambiguity error, qualified syntax, unimported-
   trait hint, generic-bound-only visibility (§6.3).
7. **Dispatch tests** — static: monomorphised call is direct
   (disassembly/IR assertion); dynamic: heterogeneous `Vec<Box<dyn …>>`
   calls the right impl per element; supertrait upcast; object-safety
   rejections per §7.3 rule.
8. **Differential tests** — equivalent programs in Rust (traits) and
   Go (interfaces) for the shared subset behave identically on
   stdout/exit code; C hand-vtable version matches `dyn` output.
9. **Benchmarks** — static vs `dyn` vs C-manual-vtable vs Go-interface
   call overhead on a fixed workload; results published with the
   release, whatever they show.
10. **Fuzzing** — parser and resolver fuzzed; no crash, no hang, no
    accepted program that later mis-dispatches.

### 11.2 Acceptance criteria

This slice is done only when **all** hold, evidenced by CI output
(not by assertion):

- [ ] Trait definition, supertraits, associated types/constants parse
      and type-check per §3.
- [ ] Conformance checking enforces every rule in §4.2, with §9
      diagnostics golden-tested in English, Bangla, and Banglish.
- [ ] Orphan rule and overlap rejection work across package
      boundaries (§5), not only within one file.
- [ ] Method resolution follows §6 order; ambiguity is an error,
      qualified syntax resolves it.
- [ ] Static dispatch is monomorphised with no vtable in the
      generated code for the §7.1 example (inspected IR/disassembly).
- [ ] `dyn` dispatch works for heterogeneous collections, upcasting,
      and pinned associated types; object-safety violations are
      rejected per §7.3 with named-rule diagnostics.
- [ ] Trilingual parity: the §8 corpus (same program × 3 languages ×
      mixed) compiles to behaviourally identical binaries; stdlib
      trait aliases all resolve (§8.3 table complete, not sampled).
- [ ] C/Rust/Go criteria table (§10): each Pirbaba cell backed by a
      named test or benchmark in §11.1.
- [ ] No known mis-dispatch: fuzz run of agreed duration with zero
      crashes and zero accepted-but-wrong programs.
- [ ] Docs/learning material updated in all three languages with a
      worked trait example a beginner can follow.

Until then, the honest status of traits in Pirbaba v2 is:
**designed on paper in this file, implemented nowhere.**

---

## 12. Open questions (need owner ruling before implementation)

1. Exact Bangla/Banglish keyword spellings (§8.2) vs the master
   keyword table — ratify or replace.
2. Auto-trait list and opt-out syntax (§3.5).
3. Whether `impl Trait` in return position may name multiple traits
   with associated-type bindings in v2, or is single-trait only.
4. Vtable layout freeze and its interaction with the FFI/`repr(C)`
   escape hatch (§7.2, §10).
5. Generic associated types: deferred (§1.2) — confirm deferral so no
   partial implementation creeps in.
