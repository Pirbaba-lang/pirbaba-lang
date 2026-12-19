# Pirbaba v2 — 34. Borrow Lifetimes: Elision, Reference Returns, Struct Lifetimes, Dangling Prevention

> **Status: SPEC / DESIGN ONLY — UNIMPLEMENTED.**
> As of this document, Pirbaba v2 has no lifetime parser, no lifetime
> inference, no borrow checker, and no dangling-reference prevention.
> Every code sample below is *proposed* syntax illustrating the design,
> not code that compiles today. Nothing here may be cited as a working
> feature, a roadmap gate closed, or parity with any other language.
> Acceptance is defined in §9; until those tests run green in the wired
> compiler, this slice counts as zero.

---

## 1. Purpose and scope

A reference is only safe if the thing it points at outlives every use of
the reference. This slice specifies how Pirbaba v2 will prove that at
compile time, with as little annotation burden as possible:

1. **Lifetime elision** — when the programmer may omit lifetime names
   because the compiler can infer them unambiguously (§4).
2. **Reference returns** — which references a function may legally
   return, and which returns must be rejected (§5).
3. **Struct lifetimes** — how a struct that *stores* a reference declares
   and propagates the constraint (§6).
4. **Dangling prevention** — the complete list of dangling-reference
   shapes the checker must reject in safe code (§7).

Out of scope for this slice (separate documents): ownership/move
semantics and `Copy`, mutable-vs-shared aliasing rules beyond what
lifetimes need, drop order / drop check in full, raw pointers and
`unsafe`, FFI pointer lifetimes, async/future lifetimes, generators,
self-referential structs (§6.5 defers them), and higher-ranked trait
bounds beyond a stub (§8.4).

### 1.1 Design goals, in priority order

1. **Soundness in safe code.** No safe program may observe a dangling
   reference: no use-after-free, no use-after-scope, no reference to a
   moved-from or reallocated value. This outranks ergonomics.
2. **Elision first.** The common cases (borrow in, use, return derived
   borrow) require zero lifetime annotations. Explicit lifetimes are
   demanded only where inference is genuinely ambiguous or where a
   reference is *stored* in a type.
3. **Local reasoning.** A function's signature alone must tell callers
   how long returned references live. No whole-program inference across
   function boundaries.
4. **Teachable errors.** Every rejection names the borrow's origin, the
   conflicting use, and one concrete fix. Diagnostics ship with
   English / Bangla / Banglish parity (same content, three renderings),
   per the project's trilingual rule; a diagnostic that exists in only
   one language is a bug, not a partial feature.
5. **Zero runtime cost.** Lifetimes are erased after checking. No
   reference counting, no GC, no runtime region tracking is introduced
   by this slice.

### 1.2 Non-goals

- Beating Rust's expressiveness on day one (see §10 for the honest
  comparison). Matching its *safety* on the covered subset comes first.
- Inferring lifetimes through stored references without any annotation
  in the struct definition. That annotation is the documentation.
- Permitting "probably fine" dangling patterns behind a warning. In
  safe code they are errors.

---

## 2. Concepts and proposed notation

| Notation (proposed) | Meaning |
|---|---|
| `&T` | Shared reference to `T`; many may coexist; pointee is read-only through it. |
| `&mut T` | Exclusive reference to `T`; no other live reference to the same place may coexist. |
| `&'a T`, `&'a mut T` | Reference whose validity region is named `'a`. |
| `'a`, `'b`, … | Lifetime (region) parameters. Compile-time only. |
| `'static` | Region covering the whole program run (string literals, leaked/`static` data). |
| `'_` | Anonymous lifetime: "infer a fresh region here" (in types); in signatures it requests elision. |
| `fn f<'a>(...)` | Function generic over region `'a`. |
| `struct S<'a> { ... }` | Struct generic over region `'a` because it stores a borrow. |
| `'a: 'b` | Outlives bound: region `'a` lasts at least as long as `'b`. |
| `T: 'a` | Type bound: every reference inside `T` is valid for at least `'a`. |

A **lifetime** is a *region of program execution* during which a borrow
is valid, not a duration of the pointee's allocation per se. The
checker computes, for each borrow, the set of program points where the
reference may still be used (its *liveness*), and requires that the
pointee is alive, unmoved, and not exclusively borrowed elsewhere at
all those points.

**Non-lexical lifetimes (NLL) are required from the start.** A borrow
ends at its last use, not at the end of its enclosing block:

```pirbaba
// PROPOSED — does not compile today
let mut v = Vec::new();
let r = &v;
print(r.len());   // last use of r
v.push(1);        // OK under NLL; would be rejected by lexical scopes
```

Shipping lexical lifetimes first and "fixing later" is rejected: it
teaches users workarounds that become load-bearing.

---

## 3. Core validity rules

These are the invariants the checker must enforce; §§4–7 are surface
consequences of them.

- **R1 (pointee alive).** At every use of `&'a T`, the pointee place is
  initialized, not yet dropped/freed, and not moved-from.
- **R2 (no conflicting access).** While `&'a mut T` is live, no other
  reference (shared or mutable) to an overlapping place is live, and
  the owner does not access the place directly. While `&'a T` is live,
  no `&mut` to an overlapping place is live and the place is not
  mutated or freed through the owner.
- **R3 (region containment).** If a value of type `&'a T` is stored
  somewhere that lives for `'b`, then `'a: 'b` must hold.
- **R4 (return containment).** A returned reference's region must be
  justified by an input region or `'static` (§5). It may never be
  justified by a local.
- **R5 (no escape through types).** A reference may not be laundered
  into a longer region by hiding it inside a struct, enum, closure,
  trait object, or generic parameter. The container's type must carry
  the region (§6), and `T: 'a` bounds apply wherever `T` is used at
  region `'a`.
- **R6 (drop safety).** If a type's destructor may access borrowed data,
  the borrow must still be valid when the destructor runs (drop check).
  Full rules are a separate slice; this slice requires only that the
  region solver model "may be used at drop" as a use point.

---

## 4. Lifetime elision

Elision is a *signature-level* convenience: the compiler fills in
lifetime parameters the programmer omitted, by fixed deterministic
rules, before checking the body. Elision never guesses inside function
bodies; local borrows are always inferred by region inference (§8).

### 4.1 The rules

Applied in order to a function signature with omitted lifetimes:

- **E1 (fresh inputs).** Each elided lifetime in an input position gets
  its own fresh lifetime parameter.
  `fn f(x: &i32, y: &i32)` ≡ `fn f<'a, 'b>(x: &'a i32, y: &'b i32)`.
- **E2 (single input).** If there is exactly one input lifetime
  (counting `&self`/`&mut self` as an input), every elided output
  lifetime is that lifetime.
  `fn first(s: &[u8]) -> &u8` ≡ `fn first<'a>(s: &'a [u8]) -> &'a u8`.
- **E3 (method receiver).** If the function is a method with a borrowed
  receiver (`&self` or `&mut self`), every elided output lifetime is
  the receiver's lifetime, even if other inputs exist.
  `fn get(&self, k: &str) -> &Value` ties the result to `&self`, not
  to `k`. (If the result actually derives from `k`, the programmer
  must write the lifetimes explicitly; the checker will reject the
  elided version because the body cannot satisfy E3's promise — that
  rejection is correct behaviour, and the diagnostic must say so.)
- **E4 (ambiguous output = error).** If neither E2 nor E3 applies and
  an output position has an elided lifetime, it is a compile error
  demanding explicit lifetimes. The compiler must never pick one of
  several inputs arbitrarily.

```pirbaba
// PROPOSED
fn longest(a: &str, b: &str) -> &str;        // ERROR E4: which input?
fn longest<'a>(a: &'a str, b: &'a str) -> &'a str;  // OK: caller unifies
fn pick<'a, 'b>(a: &'a str, b: &'b str) -> &'a str; // OK: result from a
```

Note the `longest<'a>` form: both inputs share one parameter, so at
each call site the region is the *intersection* (shorter) of the two
arguments' validity. That is sound and is the standard idiom; the
diagnostic for E4 should suggest it first.

### 4.2 Where elision applies and where it does not

| Position | Elision? | Rule |
|---|---|---|
| Function inputs | Yes | E1 |
| Function outputs | Conditional | E2 / E3, else E4 error |
| Method outputs | Yes | E3 |
| `impl` headers (`impl<'a> S<'a>`) | Yes, `'_` allowed | `impl S<'_>` infers the one region |
| Struct/enum field types | **No** | A stored reference must name its region (§6). `struct S { r: &i32 }` is an error suggesting `struct S<'a> { r: &'a i32 }`. |
| Trait definitions | Same as functions | E1–E4 per method; trait-level lifetime params must be declared. |
| Closure signatures | Inferred, not elided | Closure parameter/return regions are inferred from the expected type and captures; explicit closure lifetime params are deferred. |
| `let` bindings | Inferred | `let r: &i32 = &x;` — region inferred from uses (NLL). |
| Constants / statics | `'static` implied | `static NAME: &str = "...";` needs no annotation; any non-`'static` borrow in a `static` is an error. |
| Type aliases | No | `type Ref<'a> = &'a i32;` must declare and use `'a`. |

### 4.3 Anonymous `'_`

`'_` is permitted anywhere a lifetime is expected in a *use* position
and means "a fresh region to be inferred at this point"
(`let r: &'_ i32 = &x;`, `impl Foo<'_>`). It is not permitted in a
struct definition's field as a substitute for declaring the parameter,
because the region must be nameable in the struct's type.

### 4.4 Elision must be visible

Tooling requirement: the compiler must be able to print any signature
with elided lifetimes expanded (`pirbaba explain-lifetimes` or an IDE
hover equivalent). Elision that users cannot inspect becomes magic;
magic becomes distrust. This is an acceptance item (§9), not a nicety.

---

## 5. Reference returns

### 5.1 What may be returned

A function may return a reference only if its region is justified by:

- **(a)** one of its input references (the returned reference points
  into data the caller lent), or
- **(b)** `&self`/`&mut self` (a special case of (a) via E3), or
- **(c)** `'static` data (string literals, `static` items), or
- **(d)** a reference stored inside an input struct, where the struct's
  lifetime parameter flows to the output
  (`fn get<'a>(s: &Holder<'a>) -> &'a i32`).

### 5.2 What must be rejected

```pirbaba
// PROPOSED — every function below must FAIL to compile
fn dangling() -> &i32 {
    let x = 42;
    &x                 // ERROR: reference to local; x dies at return
}

fn dangling2(s: &str) -> &str {
    let owned = s.to_uppercase();
    &owned             // ERROR: reference to local temporary owner
}

fn dangling3(x: i32) -> &i32 {
    &x                 // ERROR: parameter taken by value is a local
}

fn dangling4() -> &str {
    let buf = format!("hi");
    &buf[..]           // ERROR: slice of local buffer
}
```

The rule is not "locals are special"; it follows from R4: the local's
region ends at the return, so no output region can be contained in it
except an empty one, and callers could still use the result. The
diagnostic must offer the standard fixes, in this order: return the
owned value (`-> i32` / `-> String`), take the data as an input
reference, or (rarely) return `'static`.

### 5.3 Reborrowing and shortening

Returning a reference with a *shorter* region than the input is always
allowed (regions may shrink, never grow):

```pirbaba
// PROPOSED
fn head<'a>(s: &'a [u8]) -> &'a [u8] { &s[..1] }   // OK
fn id<'a>(r: &'a i32) -> &'a i32 { r }              // OK
```

`&mut` returns reborrow: `fn f<'a>(r: &'a mut i32) -> &'a mut i32`
hands exclusivity back to the caller; while the returned `&mut` is
live, the caller's original `&mut` is frozen (R2). Implicit reborrow
of `&mut` in argument position (`g(r)` where `g` takes `&mut`, then
`r` used again after) must be supported; without it, ordinary code
needs manual `&mut *r` noise everywhere.

### 5.4 Returning references from methods on owned data

`fn name(&self) -> &str` returning a field borrow is the canonical E3
case and must work with zero annotations. Returning a reference to
data owned by a *field that is itself a borrow* must propagate the
struct's parameter, not the receiver's:

```pirbaba
// PROPOSED
struct View<'a> { data: &'a str }
impl<'a> View<'a> {
    fn data(&self) -> &'a str { self.data }   // explicit: outlives &self borrow
    // fn data(&self) -> &str                  // elided = tied to &self: also
}                                              // sound, but strictly weaker;
                                               // both must be accepted
```

Both forms are sound; the explicit form is more useful. The checker
accepts either; lint may suggest the stronger form but must not error.

### 5.5 No return-region inference from the body

The declared (or elided) signature is the contract. If the body returns
a reference valid for longer than declared, that is fine (shortening).
If the body cannot meet the declared region, error at the return site
— never silently rewrite the signature. This is what makes separate
compilation and local reasoning (§1.1.3) possible.

---

## 6. Struct lifetimes

### 6.1 Declaring

Any struct (or enum, or union if added) that stores a reference must
declare the region(s) as parameters and use them in field types:

```pirbaba
// PROPOSED
struct Parser<'a> {
    input: &'a [u8],
    pos: usize,
}

struct Pair<'a, 'b> {
    left: &'a str,
    right: &'b str,
}

enum Maybe<'a> {
    Some(&'a i32),
    None,
}
```

Rules:

- **S1.** Every declared lifetime parameter must be used in some field
  (directly or via another parameterized type). Unused parameters are
  an error (they would make the type's region meaningless), with a
  suggestion to remove the parameter or add a phantom field if the
  intent is variance control (§6.4).
- **S2.** A field reference without a named region is an error (§4.2).
  No elision in stored positions.
- **S3.** Bounds may be declared: `struct S<'a, 'b: 'a> { ... }`
  requires `'b` to outlive `'a` wherever `S` is used. Callers must
  satisfy declared bounds; the checker verifies at construction and at
  every use that instantiates the type.
- **S4.** `T: 'a` where `T` is a generic type parameter means all
  references inside `T` outlive `'a`; required before storing `T` in a
  struct with region `'a` or returning it at region `'a`.

### 6.2 Using

At use sites, regions are inferred like other generics:

```pirbaba
// PROPOSED
let text = read_file("in.txt");       // owned String
let p = Parser { input: &text[..], pos: 0 };
parse(&p);                            // p borrows text
drop(text);                           // ERROR if p is used after this
print(p.pos);                         // use of p keeps the borrow live
```

The borrow of `text` lives as long as `p` may be used (NLL through the
struct). Moving `p` moves the borrow obligation with it; copying `p`
(if `Copy`) copies the obligation. Neither extends the region.

### 6.3 Methods and `impl` blocks

```pirbaba
// PROPOSED
impl<'a> Parser<'a> {
    fn rest(&self) -> &'a [u8] { &self.input[self.pos..] }  // §5.4
    fn advance(&mut self, n: usize) { self.pos += n; }
}

impl Parser<'_> {   // anonymous: methods not mentioning the region
    fn pos(&self) -> usize { self.pos }
}
```

### 6.4 Variance

Variance decides when `S<'long>` may be used where `S<'short>` is
expected. Required initial rules (inferred from fields, not annotated):

| Field shape | Variance in `'a` | Consequence |
|---|---|---|
| `&'a T` | Covariant | Longer borrow usable as shorter. Sound: read-only. |
| `&'a mut T` | Covariant in `'a`, invariant in `T` | Region may shrink; pointee type may not change. |
| `fn(&'a T) -> U` | Contravariant in `'a` | A function accepting short borrows accepts long ones. |
| `fn() -> &'a T` | Covariant in `'a` | Producing a long borrow satisfies short demand. |
| `Cell<&'a T>` / interior-mutable storage | Invariant in `'a` | Shrinking would allow writing a short borrow into a long-lived cell. Must be rejected. |
| `*const T` / raw pointers | Out of scope | `unsafe` slice; no variance promises here. |

Variance is inferred from field types; the programmer never writes it.
Getting `Cell`-style invariance wrong is a soundness hole, so it is an
explicit acceptance test (§9), not an implementation detail.

### 6.5 Self-referential structs: forbidden in v2 safe code

A struct may not contain both owned data and a reference into that same
data:

```pirbaba
// PROPOSED — must FAIL
struct Bad<'a> {
    buf: String,
    view: &'a str,   // cannot point into self.buf: moving Bad moves buf
}
```

There is no safe constructor for `Bad` (the borrow would have to start
before `Bad` exists, and moving `Bad` would invalidate it). The
checker must reject attempts naturally via R1/R3 — no special-case
error is required, but the diagnostic for the natural attempt should
recognize the pattern and suggest the standard alternatives: store
indices/ranges instead of references, split owner and view into two
structs, or use an owning-reference library type if one is later
provided under `unsafe` internally. Pinning/`Pin`-style machinery is
explicitly deferred; v2 does not promise it.

### 6.6 Trait objects and closures storing borrows

- `Box<dyn Trait + 'a>` / `&'a dyn Trait`: the region bounds how long
  the erased value's internal borrows live; default for `Box<dyn Trait>`
  is `'static`, for `&dyn Trait` it is the reference's own region.
  (If trait objects land in a different slice, this rule travels with
  them; it is recorded here so it is not lost.)
- A closure that captures by reference carries those regions in its
  (unnamed) type; storing such a closure in a struct requires the
  struct to declare the region and the closure type to satisfy
  `F: 'a`. Escaping closures that capture locals by reference must be
  rejected exactly like returning `&local` (§5.2).

---

## 7. Dangling prevention: the rejection catalogue

Each shape below must be a compile error in safe code. This catalogue
is the test list for §9; "we reject dangling references" means *these*,
demonstrated, not a general claim.

1. **Return reference to local / by-value parameter / temporary**
   (§5.2).
2. **Use after scope end.** Borrow stored in an outer variable, pointee
   declared in an inner block:
   ```pirbaba
   // PROPOSED — must FAIL
   let r;
   { let x = 5; r = &x; }
   print(*r);
   ```
3. **Use after free/drop.** Owner dropped (explicitly or by scope exit)
   while a borrow is still live (R1), including through a struct field
   (§6.2) and through a container of references (`Vec<&i32>` outliving
   the pointees).
4. **Use after move.** Pointee moved (into a function, another
   variable, a struct) while borrowed; the borrow pointed at the old
   place. Moving the *reference* is fine; moving the *pointee* is not.
5. **Invalidation by mutation/reallocation.** Borrow into a growable
   buffer, then a mutating operation that may reallocate, then use of
   the borrow:
   ```pirbaba
   // PROPOSED — must FAIL
   let mut v = vec![1, 2, 3];
   let first = &v[0];
   v.push(4);          // may reallocate; also &mut vs live & (R2)
   print(*first);
   ```
   This is caught by R2 (mutation needs `&mut v`, conflicting with the
   live shared borrow), not by special-casing `Vec`. Any container API
   that mutates through `&self` (interior mutability) must not be able
   to invalidate outstanding references it handed out; that obligation
   is on the container's `unsafe` internals, recorded here as a
   library-design constraint.
6. **Iterator invalidation.** Same mechanism as (5): holding an element
   reference (or an iterator borrowing the container) across a
   structural mutation is rejected via R2.
7. **Storing a short borrow in a long-lived place.** Assigning `&'short`
   into a struct field, static, or container typed for `'long` where
   `'short` does not outlive `'long` (R3), including via variance
   tricks (§6.4 invariance) and via generic `T` without a `T: 'a`
   bound (R5).
8. **Escaping closure / callback.** Returning or storing a closure that
   captures a local by reference (§6.6).
9. **Borrow outliving its guard.** Reference derived from a lock guard,
   arena handle, or similar RAII token used after the guard is dropped.
   Falls out of R1 if the API ties the reference region to `&guard`;
   the stdlib API design must do so (constraint recorded for the
   stdlib slice).
10. **Two-phase / reborrow misuse.** Using the original `&mut` while a
    reborrow derived from it is still live (R2), and using a shared
    reborrow of a `&mut` after the `&mut` has been used to mutate.
11. **Drop-order dangling.** A struct whose fields borrow each other
    (or whose destructor reads borrowed data) dropped in an order that
    frees the pointee first (R6). Minimum v2 behaviour: reject if the
    checker cannot prove the borrow valid at drop; permissive drop
    check refinements may come later.
12. **`'static` forgery.** Any path by which a non-`'static` borrow is
    typed as `&'static` in safe code — via elision, inference,
    variance, generics, or trait objects — is a soundness bug of the
    highest severity. There is no legitimate safe-code route; `'static`
    arises only from literals, `static` items, and leaking APIs that
    are explicitly documented as such.

Explicitly **not** prevented by this slice (honest limits): leaks
(forgetting to free is safe, merely wasteful), deadlocks, logic errors
through interior mutability, and anything inside `unsafe` blocks or
across FFI — those are the programmer's proof obligation, and the
`unsafe` slice must state the contract a raw-pointer user takes on.

---

## 8. Implementation design (proposed, not built)

### 8.1 Pipeline placement

```
parse → resolve → type-check (with lifetime parameters as generics)
      → region inference + borrow check on MIR-like IR (NLL liveness)
      → erase lifetimes → codegen
```

Lifetime parameters are treated as generic parameters during type
checking (so `Parser<'a>` and `Parser<'b>` are different types), then
solved as regions during borrow checking. Codegen never sees them.

### 8.2 Region inference

- Each borrow expression and each elided/inferred region creates a
  region variable.
- Constraints are generated from assignments, calls (matching argument
  regions against signature regions), returns, field stores, and
  outlives bounds: all of the form `'a: 'b` ("`'a` outlives `'b`") plus
  "region `'a` must contain program point *p*" from liveness.
- Solve by constraint propagation over the control-flow graph
  (dataflow, fixpoint). A constraint that would require a region to
  contain a point where the pointee is dead/moved/conflictingly
  borrowed is an error, reported with the constraint's origin chain —
  that chain is what powers the §1.1.4 diagnostics, so origins must be
  recorded from day one, not retrofitted.
- Loops: regions must be valid around back-edges; a borrow created
  before a loop and used inside it constrains the whole loop, and a
  borrow created inside a loop may not be carried to the next iteration
  unless the pointee provably survives it.

### 8.3 Borrow checking

On the same IR: track live borrows per place, enforce R1/R2 at each
access, model moves and drops as accesses, model reborrows as derived
borrows that freeze their parent. Two-phase borrows (reserve `&mut`,
activate on use, e.g. `v.push(v.len())`) are **deferred**: v2 may
reject that pattern initially, but the rejection must be a clean
diagnostic, and the deferral must be listed as a known gap versus Rust
(§10), not discovered by users.

### 8.4 Deferred expressiveness

Higher-ranked bounds (`for<'a> fn(&'a i32)`), lifetime bounds on trait
impls beyond the basics, implied bounds from well-formedness, and
Polonius-style conditional borrow validity are all deferred. Each
deferral is a program Rust accepts that Pirbaba v2 will reject; §10
counts them honestly. None of them may be "solved" by unsoundly
accepting the program.

### 8.5 Diagnostics

Every lifetime error must contain: (1) where the borrow was created,
(2) where the conflicting event is (drop / move / mutation / return /
scope end), (3) where the reference is still needed, and (4) one
suggested fix. Rendered identically in English, Bangla, and Banglish.
An error that says only "lifetime mismatch" fails acceptance (§9)
even if the rejection itself is correct.

---

## 9. Tests and acceptance criteria

This slice is **done** only when all of the following hold in the wired
compiler, verified by the project's normal proof route for Pirbaba
(local build/test, per the user's standing order for this program).
Documenting, prototyping in isolation, or passing tests in a throwaway
harness does not count.

### 9.1 Positive tests (must compile and run correctly)

- [ ] E1/E2/E3 elision examples from §4.1, including method receiver
      priority over other inputs.
- [ ] NLL example from §2 (borrow ends at last use; mutation after).
- [ ] Reference returns §5.1 (a)–(d), shortening (§5.3), `&mut`
      reborrow in argument and return position.
- [ ] Struct lifetimes §6.1–6.3: single/multiple regions, bounds
      `<'b: 'a>`, `impl Parser<'_>`, stronger explicit return (§5.4).
- [ ] Variance: `&'long` used as `&'short`; `fn(&'short)` accepting
      `&'long` argument; covariant struct field shrinking.
- [ ] Closures capturing by reference, used within the borrow's region.
- [ ] Loops: borrow before loop used inside; fresh borrow per iteration.
- [ ] `'static`: string literal returned from a function with no inputs.

### 9.2 Negative tests (must fail to compile, with §8.5 diagnostics)

- [ ] Every example in §5.2 and every numbered shape in §7 (1–12),
      each as its own compile-fail test asserting the error *kind* and
      the three source spans (creation / conflict / use), not merely
      "compilation failed".
- [ ] E4 ambiguous elision; field reference without declared region
      (S2); unused lifetime parameter (S1); unsatisfied outlives bound
      (S3); missing `T: 'a` bound (S4).
- [ ] Invariance: writing a short borrow into a `Cell<&'long T>`
      (§6.4) rejected.
- [ ] Self-referential struct construction attempt (§6.5) rejected
      with the pattern-recognizing diagnostic.
- [ ] `'static` forgery attempts via each route in §7.12 rejected.

### 9.3 Diagnostic and tooling tests

- [ ] Each negative test's diagnostic renders in English, Bangla, and
      Banglish with identical spans and fix suggestion.
- [ ] Signature expansion (§4.4) prints elided lifetimes correctly for
      E1–E3 cases.
- [ ] No diagnostic contains a raw internal region variable name
      (`'r12`, `Region(3)`) in user-facing text.

### 9.4 Soundness stress

- [ ] A fuzz/property harness generating random small programs mixing
      borrows, moves, drops, structs-with-regions, and containers;
      any program the checker *accepts* must run under a
      sanitizer-instrumented build with no use-after-free /
      use-after-scope report. One accepted-but-dangling program fails
      the slice regardless of other tests.
- [ ] Regression suite: every soundness bug found later adds its
      minimized case to §9.2 permanently.

### 9.5 Explicit non-acceptance

The slice is not done if: elision works but struct lifetimes do not
(or vice versa); rejections happen but diagnostics lack spans/fixes;
tests pass only in a prototype not wired into the compiler; or any
§7 shape is accepted "temporarily". Partial states are reported as
partial, with the missing items named.

---

## 10. Comparison criteria: C, Rust, Go

Criteria are stated so the comparison can be *checked*, not as
marketing. "Target" is the design intent of this document; until §9
passes, Pirbaba's actual column is **unimplemented** in every row.

| Criterion | C | Rust | Go | Pirbaba v2 target |
|---|---|---|---|---|
| Dangling reference in safe/normal code | Possible; undefined behaviour. Compiler may warn in trivial cases (`-Wreturn-local-addr`) but proves nothing in general. | Prevented by borrow checker in safe code; `unsafe` opts out. | Prevented by garbage collection + escape analysis; references keep objects alive. | Prevented by borrow checker in safe code (§7 catalogue). **Unimplemented.** |
| Mechanism | Manual discipline; ownership conventions (comments, analyzers, sanitizers). | Ownership + lifetimes + borrow checking, zero runtime cost. | Tracing GC; compiler escape analysis decides heap vs stack. | Ownership + lifetimes + borrow checking, zero runtime cost. **Unimplemented.** |
| Annotation burden | None (and no checking). | Elision covers common cases; explicit lifetimes for stored/ambiguous references. | None; no lifetime syntax at all. | Same elision rules as Rust (§4) so the burden is no worse; explicit only where stored/ambiguous. **Unimplemented.** |
| Reference returns | Returning `&local` compiles (UB at runtime). | Only input/`'static`-justified returns (§5 shape). | Returning pointer to local is fine; it escapes to heap. | Rust-shaped rule (§5); returning owned value is the suggested fix. **Unimplemented.** |
| Structs storing references | Unrestricted; dangling is the programmer's problem. | Requires lifetime parameter on the struct. | Unrestricted; GC keeps pointees alive. | Requires lifetime parameter (§6). **Unimplemented.** |
| Runtime cost of safety | Zero (no safety). | Zero (compile-time). | GC CPU/memory overhead; pauses; heap escapes. | Zero (compile-time, lifetimes erased). **Unimplemented.** |
| Predictability of memory | Fully manual; deterministic frees, manual double-free risk. | Deterministic drop at scope end. | Non-deterministic collection; finalizers unreliable for resources. | Deterministic drop (ownership slice). **Unimplemented.** |
| Expressiveness gaps | N/A (everything allowed, nothing proven). | Reference point: NLL, two-phase borrows, HRTBs, Polonius in progress. | No way to express "borrowed, do not retain" in a signature; aliasing always possible. | Initially behind Rust: no two-phase borrows, no HRTBs, no Polonius (§8.4). Programs Rust accepts will be rejected; that is a known, counted gap, not a surprise. |
| Error quality when rejected | Sanitizer/ASan report at runtime, after the bug ships; or silent corruption. | Compile-time, span-rich, sometimes famously hard to act on. | N/A (no rejection); bugs surface as retention/leaks instead. | Compile-time, three-span + fix, trilingual (§8.5). **Unimplemented.** |
| Escape hatch | Everything is the escape hatch. | `unsafe` blocks, raw pointers, explicit contract. | `unsafe` package; cgo pointer rules. | `unsafe` slice must define the contract; safe code has no hatch (§7.12). **Unimplemented.** |
| Self-referential structs | Allowed; dangling on move is UB. | Forbidden in safe code; `Pin` + unsafe or index-based workarounds. | Allowed; GC makes it safe. | Forbidden in safe code (§6.5); index/range workaround suggested. **Unimplemented.** |

### 10.1 How to read this table honestly

- Against **C**, the claim to earn is: same zero runtime cost, but the
  §7 catalogue moves from "runtime UB / sanitizer lottery" to
  "compile error". That claim is earned only by §9.2 + §9.4 passing.
- Against **Rust**, Pirbaba v2 does not claim superiority in this
  slice. It adopts Rust's proven elision rules deliberately, accepts
  being strictly less expressive at first (§8.4), and differentiates
  only on diagnostics (trilingual, fix-first) and teaching surface.
  Any future claim beyond that needs its own evidence.
- Against **Go**, the trade is explicit: Go buys zero annotation
  burden and unrestricted reference storage with a GC and heap
  escapes. Pirbaba chooses compile-time proof and deterministic memory
  instead, and pays for it with lifetime annotations in exactly the
  places §4/§6 demand them. Neither is "better" in the abstract; the
  acceptance tests exist to prove Pirbaba actually delivers its side
  of the trade.

---

## 11. Open questions (need a ruling before implementation)

1. Syntax confirmation: Rust-shaped `'a` / `&'a mut T`, or a
   Bangla/Banglish-friendly alternative spelling with identical
   semantics? (Trilingual parity applies to keywords/diagnostics;
   whether lifetime *syntax* itself gets localized spellings is a
   language-design ruling, not an implementation choice.)
2. Are two-phase borrows (§8.3) in the first wired version or deferred
   with the diagnostic-only behaviour?
3. Does v2 ship trait objects in the same wave (making §6.6 live) or
   later?
4. Lint vs silence for the weaker elided return in §5.4?

Until these are ruled on and §9 passes, this document is a design
record only. **No part of borrow lifetimes exists in Pirbaba today.**
