# 35 — Reborrowing, Two-Phase Borrows, and Method-Call Autoref (v2)

| Field | Value |
|---|---|
| Status | **SPEC / DESIGN ONLY — UNIMPLEMENTED** |
| Repo state at writing | Bootstrap skeleton only (`CHARTER.md`, `README.md`, empty `asm/ bench/ docs/ tests/`); no lexer, parser, type checker, borrow checker, MIR, or code generator exists to implement or test this slice |
| Slice | Reborrowing, two-phase borrows, method-call autoref |
| Depends on (not yet existing) | Ownership/move checker, shared/mutable references, lifetimes/regions, NLL-style liveness, method resolution, autoderef (adjacent slice), diagnostics infrastructure |
| Verification | **None.** No code was written, no test was run, no benchmark was measured. Every program below is a *proposed* test case, not a passing test. |
| Syntax | Provisional. `.prr` surface syntax is not yet fixed by a lexical/grammar spec, so examples use a Rust-like notation (`&x`, `&mut x`, `x.method(args)`) as a *semantic* shorthand. Final English / Bangla-script / Banglish spellings must be assigned 1:1:1 per `CHARTER.md` §1 before implementation; this document must not be read as fixing those spellings. |

> Honesty rule for this slice: nothing here may be reported as "borrow checking works", "Rust-parity achieved", or "fast as C / compiles as fast as Go" until §9's gates pass on a real compiler with recorded numbers. Design completeness is not implementation progress toward a release gate.

---

## 1. Purpose

Three related mechanisms that decide whether idiomatic, safe programs are
accepted without weakening the aliasing guarantee:

1. **Reborrowing** — deriving a new reference from an existing reference
   (`&*r`, `&mut *r`) with a lifetime no longer than the original, so a
   `&mut` can be lent onward and recovered after the loan ends.
2. **Two-phase borrows** — a mutable borrow created for a method/function
   call is *reserved* while the call's other arguments are evaluated, and
   only *activated* when the call actually begins, so
   `v.push(v.len())` is accepted.
3. **Method-call autoref** — `x.method(...)` automatically takes `&x`,
   `&mut x`, or `x` (by value) according to the method's receiver type,
   including through one or more dereference steps, without the caller
   writing `&`/`&mut` explicitly.

Non-goals for this slice (each needs its own spec; do not smuggle them in):

- General lifetime inference / region solver design (assumed as a dependency;
  this slice only states the constraints it emits).
- Autoderef *method search* order beyond what autoref needs (§6.3).
- Interior mutability (`Cell`/`RefCell`-equivalents), raw pointers, `unsafe`.
- Async borrows across suspension points, generators, closures capturing
  borrows (closure capture interacts with two-phase borrows; see §10 open
  questions — not decided here).
- Borrow checking of fields/projections in general, except the disjoint-field
  case two-phase borrows must not break (§5.5).

## 2. Semantic model assumed

- A **place** is a variable, field, dereference, or index projection.
- A **loan** is one borrow creation: `{ id, kind: Shared | Mut, place,
  region, phase: Reserved | Active }`. Phase is only meaningful for
  two-phase loans (§5); ordinary loans are born `Active`.
- **Aliasing invariant (the thing being protected):** at any program point,
  for any place, either any number of active shared loans, or exactly one
  active mutable loan, or the owner has exclusive access — never a mix.
  Reserved (not-yet-activated) mutable loans are the single, narrow
  exception defined in §5.2.
- **Liveness (NLL):** a loan constrains only points where the reference it
  produced may still be used, not the whole lexical scope. Reborrowing and
  two-phase borrows are specified against NLL; a lexical-scope checker would
  reject several §8 "must accept" cases and does not satisfy this spec.
- References are non-null, always initialized, and never dangle: a reference
  value's region must be contained in the region for which its referent place
  is valid and appropriately borrowed.

## 3. Reborrowing

### 3.1 Forms

| Form | Source | Result | Notes |
|---|---|---|---|
| `&*r` where `r: &T` | shared | `&T` | Shared reborrow; also plain copy of `r` is allowed since `&T` is copyable (§3.4) |
| `&*r` where `r: &mut T` | mutable | `&T` | Shared reborrow of a mutable reference; `r` is frozen (shared-only) while the reborrow lives |
| `&mut *r` where `r: &mut T` | mutable | `&mut T` | Mutable reborrow; `r` is unusable (neither read nor written through) while the reborrow lives, then usable again |
| `&mut *r` where `r: &T` | shared | — | **Always an error.** A shared reference can never be upgraded to mutable. |
| Implicit reborrow | `&mut T` passed where `&mut T` expected, or method autoref on a `&mut` receiver place | `&mut T` with fresh shorter region | §3.3; this is the form most programs actually use |

### 3.2 Rules

R1. **Region containment.** A reborrow's region `'b` must satisfy
`'b ⊆ 'a` where `'a` is the source reference's region. A reborrow may never
outlive its source. (Constraint emitted to the region solver; not solved here.)

R2. **No move of `&mut`.** Reborrowing does not move the source reference.
After the reborrow's last use, the source `&mut` is fully usable again.
This is what distinguishes `&mut *r` from moving `r`.

R3. **Exclusivity during the loan.** While a mutable reborrow is live, the
source reference (and anything derived from it earlier) must not be used,
even for reads. While a shared reborrow of a `&mut` is live, the source may
be read through (shared) but not written through, and no mutable reborrow
may begin.

R4. **Stacking.** Reborrows nest: `&mut *(&mut *r)` is legal; each layer
freezes its parent. Unwinding must be in LIFO order of last use — using an
outer reborrow while an inner one derived from it is still live is an error,
using the inner after the outer's last use is fine (that is just R3).

R5. **Projection reborrows.** `&mut r.field`, `&r.field`, `&mut r[i]` where
`r: &mut T` are reborrows of a projection. Two mutable reborrows of
*provably disjoint* fields of the same `&mut` may coexist; two of the same
field, or of fields whose disjointness is not statically known (indices,
through a function call), may not. Index projections are treated as
overlapping the whole collection unless a future slice proves otherwise.

R6. **Return-position reborrow.** Returning `&mut *r` from a function whose
signature ties the output region to `r`'s region is legal; returning a
reborrow with a region not so tied is an error (it would dangle or alias the
caller's recovered `&mut`).

R7. **No reborrow through a copy of `&mut`.** `&mut T` is not copyable.
`let s = r;` moves `r`; afterwards `r` is dead. Only the reborrow forms
above lend without moving.

### 3.3 Implicit reborrowing

An implicit reborrow is inserted by the checker (not written by the user)
exactly in these positions, and nowhere else:

- I1. Argument position: passing a place of type `&mut T` (or `&T`) where the
  parameter type is `&mut T` (resp. `&T`) with a region that must be shorter
  than the place's region — i.e. essentially every call that takes `&mut`
  and is given an existing `&mut` variable. Without I1, the first such call
  would move the reference and the caller could never use it again.
- I2. Method-call autoref where the receiver place already has reference
  type (§6.2).
- I3. Return / assignment positions are **not** implicit-reborrow sites:
  `let s: &mut T = r;` moves `r`. (Matching Rust; a future deviation needs
  its own ruling, since it changes move semantics visibly.)

Each implicit reborrow is a real loan for checking and diagnostics: error
messages must be able to point at the call that created it (§7).

### 3.4 Shared references

`&T` is copyable; copying is not a reborrow and creates no new loan, but the
copy's region is the same `'a` (it cannot be shortened silently in a way
that extends anything — shortening is always safe and permitted by
subtyping/coercion rules owned by the lifetimes slice).

## 4. Worked reborrow examples (proposed tests, not run)

```text
// MUST ACCEPT: lend and recover
fn bump(r: &mut i32) { *r += 1; }
fn f() {
    let mut x = 0;
    let r = &mut x;
    bump(r);        // implicit reborrow (I1), not a move
    bump(r);        // r usable again
    assert(*r == 2);
}

// MUST ACCEPT: shared reborrow freezes writes only while live
fn g(r: &mut i32) -> i32 {
    let s = &*r;
    let v = *s;
    *r += 1;        // s dead by NLL here
    v
}

// MUST REJECT: use of source while mutable reborrow live
fn bad(r: &mut i32) {
    let s = &mut *r;
    *r += 1;        // ERROR: r frozen by live reborrow s
    *s += 1;
}

// MUST REJECT: upgrading shared to mutable
fn bad2(r: &i32) -> &mut i32 { &mut *r }   // ERROR always

// MUST REJECT: reborrow outlives source
fn bad3() -> &mut i32 {
    let mut x = 0;
    let r = &mut x;
    &mut *r         // ERROR: region escapes
}
```

## 5. Two-phase borrows

### 5.1 The problem

```text
v.push(v.len())
```

Evaluation needs `&mut v` for the receiver and `&v` (inside `len()`) for the
argument. Under a naive one-phase rule the mutable borrow is active while
the argument is evaluated, so the shared borrow conflicts and a clearly
safe program is rejected. Users then write temporaries everywhere — the
exact friction this slice exists to remove.

### 5.2 Model: reservation, then activation

A two-phase loan has two phases:

1. **Reservation** — created when the autoref/implicit borrow for a call is
   elaborated, before argument evaluation. During reservation:
   - Shared borrows of the same place **are permitted** (reads are fine: the
     mutable reference has not been handed out yet, so nothing can have
     mutated through it).
   - Mutable borrows of the same place, moves of the place, and writes
     through other paths **are not permitted** (they could invalidate or
     alias what the reserved loan will point at).
   - The reserved reference value itself must not be read, stored, returned,
     or otherwise observed. It does not exist as a usable value yet.
2. **Activation** — at the moment the call is actually invoked (after all
   arguments are evaluated). From activation onward it is an ordinary
   active mutable loan under §2's invariant, for the call's duration and
   for as long as any reference derived from the call's result lives.

If evaluation of an argument diverges/panics/unwinds before activation, the
reservation simply evaporates; no observable state may depend on it.

### 5.3 Where two-phase borrows are created (exhaustive list)

- T1. Method-call autoref producing `&mut self` receiver (§6), when the
  receiver place is not already a `&mut` being reborrowed. (If it is a
  reborrow, §5.4 applies.)
- T2. Function-call argument that is an *autoref-style* implicit `&mut`
  borrow of a place — **only if** Pirbaba adopts Rust's restriction that
  this applies to method calls and not arbitrary `f(&mut v, v.len())`.
  **Decision required (§10, Q1).** Default in this spec: follow Rust —
  two-phase applies to method-call autoref (T1) and to the reborrow case
  T3; a hand-written `&mut v` argument is one-phase and
  `f(&mut v, v.len())` is rejected. Rationale: the borrow the user wrote
  explicitly should mean what it says, and widening T2 makes evaluation
  order observable in more places.
- T3. Implicit reborrow of an existing `&mut` as a method receiver:
  `r.push(r.len())` where `r: &mut Vec<_>` — the reborrow is two-phase, so
  the shared reborrow for `len()` during reservation is permitted.

No other construct creates a two-phase loan. In particular: assignment,
return, struct construction, and indexing do not, unless a later spec adds
them with the same reservation/activation analysis.

### 5.4 Interaction with reborrowing

- A two-phase mutable reborrow freezes its source only from activation;
  during reservation the source may be shared-reborrowed (that is the whole
  point of T3) but not mutably reborrowed, moved, or written through.
- A shared reborrow created during reservation must end before activation.
  If it is stored somewhere that outlives the call, that is an error at the
  point of escape, diagnosed as conflicting with the (now active) mutable
  loan — the diagnostic must name both the reservation site and the escape
  site (§7).

### 5.5 What two-phase borrows must not permit

```text
// MUST REJECT: argument mutates the receiver place
v.push({ v.clear(); 1 })            // mutable borrow during reservation

// MUST REJECT: argument moves the receiver
v.push(consume(v))                  // move during reservation

// MUST REJECT: shared borrow escaping past activation
let p = &v[0];
v.push(*p);                         // p live across activation: ERROR
                                    // (also a plain aliasing error; the
                                    //  two-phase machinery must not
                                    //  accidentally accept it)

// MUST ACCEPT: disjoint fields, no two-phase needed but must not regress
pair.left.push(pair.right.len())    // disjoint projections (§3.2 R5)

// MUST ACCEPT: nested two-phase
v.push(w.pop().unwrap_or(v.len()))  // inner call activates/completes
                                    // before outer activation
```

Evaluation order is part of the spec: receiver place is determined,
reservation created, arguments evaluated left-to-right, then activation,
then call. If Pirbaba later specifies a different argument evaluation
order, this section must be revisited — two-phase borrows make order
*observable* through which programs type-check.

### 5.6 Lowering sketch (design, not code)

In MIR (or whatever the bootstrap IR is called), a two-phase borrow lowers
to two statements with an explicit marker, e.g.:

```text
_res = reserve_mut(place)      // loan created, phase = Reserved
_arg = <evaluate arguments>    // shared loans of `place` allowed here
activate(_res)                 // loan phase = Active
_result = call(method, _res, _arg)
```

The borrow checker tracks loan phase per program point; the
conflict check is: a new loan conflicts with an existing loan of an
overlapping place iff kinds conflict under §2 **and** not (existing loan is
`Reserved`-mut and new loan is shared). Code generation sees only the
activated reference; reservation emits no code. This keeps the runtime cost
at exactly zero (§9.1) — any implementation that emits runtime bookkeeping
for reservations fails the C-parity criterion by construction.

## 6. Method-call autoref

### 6.1 Receiver adjustment

For `place.method(args)`, after method resolution selects a candidate whose
receiver type is `&Self`, `&mut Self`, or `Self` (by value), the checker
inserts the corresponding adjustment:

| Receiver type | Adjustment inserted | Borrow kind | Two-phase? |
|---|---|---|---|
| `&Self` | `&place` (or shared reborrow if place is already a reference) | Shared | No (shared needs no reservation) |
| `&mut Self` | `&mut place` (or mutable reborrow, §3) | Mut | **Yes** (§5.3 T1/T3) |
| `Self` | move/copy of `place` | — | No; ordinary move rules apply |

Autoref is inserted only for method calls, never for field access, function
calls, or operators (operator autoref, if Pirbaba has operator traits, is a
separate slice).

### 6.2 Receiver place already a reference

- `r.method()` with `r: &mut T`, method takes `&mut self` → implicit
  two-phase mutable reborrow of `r` (T3). `r` is recovered after the call.
- `r.method()` with `r: &mut T`, method takes `&self` → shared reborrow;
  `r` remains writable after the call (and during it, only shared access
  exists).
- `r.method()` with `r: &T`, method takes `&mut self` → **error**, with a
  diagnostic saying a mutable method cannot be called through a shared
  reference; never silently copy the referent.
- `r.method()` with `r: &mut T`, method takes `self` by value where
  `T: Copy` → copies `*r`; where `T` is not `Copy` → error (cannot move out
  of borrowed content), unless the method is defined on `&mut T` itself.

### 6.3 Autoderef interaction (boundary only)

Method search may dereference the receiver place (`Box<T>`, `&T`, `&mut T`,
smart-pointer equivalents) some number of steps before autoref is applied
at the found step. This slice requires only:

- A1. The adjustment is applied at exactly one deref step — the one where
  the method was found — and the loans created are reborrows through each
  intervening deref, so exclusivity propagates back to the original place.
- A2. Autoref must not prefer a `&mut self` method found at a deeper deref
  step over a `&self` method found shallower (or vice versa) by borrow
  kind; resolution order is by deref step and inherent-vs-trait rules owned
  by the method-resolution slice. Borrow checking must never change which
  method is selected; it only accepts or rejects the selected one.
- A3. Temporary receivers: `make_vec().push(1)` autorefs a temporary; the
  temporary's lifetime extends to the end of the enclosing statement (exact
  temporary-scope rules belong to the lifetimes slice) and the mutable
  borrow of it is two-phase like any other, so
  `make_vec().push(make_vec().len())`-style argument borrows of *other*
  temporaries are unaffected.

### 6.4 Ambiguity and failure

- If no candidate method exists at any deref step, that is a
  method-resolution error, not a borrow error; diagnostics must not blame
  borrowing.
- If the selected method's autoref conflicts with a live loan
  (`let p = &v[0]; v.push(1); use(p)`), the error is a borrow error naming
  the autoref site (the method call) as the mutable-borrow creation point,
  even though the user wrote no `&mut` (§7).

## 7. Diagnostics

Every rejection from this slice must report, in the user's selected language
(English / Bangla script / Banglish, 1:1:1 per charter — templates below are
the English source; the other two are required deliverables of the
implementation, not optional translations):

- D1. Conflicting use while reborrow live: where the reborrow was created,
  where the conflicting use is, and that the source becomes usable again
  after the reborrow's last use (with that use's location).
- D2. Shared-to-mutable upgrade (§3.1): state plainly that a shared
  reference can never become mutable; suggest taking `&mut` at the original
  borrow site if the owner permits.
- D3. Two-phase conflicts: distinguish "during reservation" (mutable
  borrow/move/write in an argument) from "after activation" (shared borrow
  escaping past the call). The message must explain, in one sentence, that
  the receiver is reserved while arguments run and exclusively borrowed
  once the call starts — users cannot fix what the model hides.
- D4. Autoref conflicts (§6.4): name the method call as the borrow site and
  state the receiver kind (`&self`/`&mut self`) that caused it.
- D5. No diagnostic may suggest a fix that itself violates this spec
  (e.g. suggesting `&mut *shared_ref`), and suggested fixes that introduce a
  temporary (`let n = v.len(); v.push(n);`) must be offered only where they
  actually make the program check.

Example template (English source; Bangla/Banglish equivalents required):

```text
error[E####]: cannot borrow `v` as mutable because it is also borrowed as shared
  --> file.prr:L:C
   |  v.push(*p);
   |  ^^^^^^^^^ mutable borrow created here by method call `push` (&mut self)
   |       -- shared borrow of `v` created at file.prr:L:C is still used at file.prr:L:C
   = note: the receiver is reserved while arguments are evaluated and
           exclusively borrowed when the call begins
```

Error codes (`E####`) are placeholders until a diagnostics registry exists;
assigning real codes is part of implementation, and codes must be stable
once shipped.

## 8. Test plan (to be written when a compiler exists)

All tests are compile-accept / compile-reject pairs in `tests/`; reject
tests assert the diagnostic class (D1–D5), not exact message text, so
trilingual wording can evolve. None of these exist or have been run.

### 8.1 Reborrowing

- Accept: §4 accept cases; nested reborrows unwinding in LIFO order;
  disjoint-field mutable reborrows coexisting; implicit reborrow in argument
  position repeated on the same `&mut`; shared reborrow of `&mut` followed
  by write after last use.
- Reject: §4 reject cases; use of outer reborrow while inner live;
  same-field double mutable reborrow; index-based "disjoint" reborrows;
  returning a reborrow untied to the input region; using a moved `&mut`
  after `let s = r;`.

### 8.2 Two-phase borrows

- Accept: `v.push(v.len())`; `r.push(r.len())` through a `&mut` (T3);
  nested two-phase calls; argument reading a disjoint field; argument
  shared-borrowing the receiver and releasing before activation.
- Reject: argument mutating/moving/writing the receiver place; shared
  borrow of receiver stored past the call; hand-written
  `f(&mut v, v.len())` (per §5.3 default, pending Q1); two-phase borrow
  whose result reference aliases an argument shared borrow.

### 8.3 Method-call autoref

- Accept: `&self`/`&mut self`/by-value receivers on owned, `&`, and `&mut`
  places (§6.2 matrix, legal cells); autoref through one and two deref
  steps; temporary receiver; `&mut self` call recovering the receiver place
  for a subsequent call.
- Reject: `&mut self` through `&T`; by-value non-`Copy` through `&mut T`;
  autoref conflicting with a live shared loan, asserting diagnostic D4
  names the call site.

### 8.4 Regression / property tests

- A corpus of small programs each labelled accept/reject by hand from this
  spec, checked into `tests/` with the spec section cited per case; any
  future checker change that flips a label must update this document in the
  same commit.
- Differential corpus vs `rustc` (§9.2): the same programs transliterated to
  Rust, accept/reject compared automatically.

## 9. Acceptance criteria — C / Rust / Go

This slice is **done** only when all three columns pass with recorded
numbers in the commit/PR that claims it. Until then it is unimplemented,
however complete this document looks.

### 9.1 Fast as C (runtime)

- C1. Reborrows, reservations, activations, and autoref emit **zero**
  runtime instructions beyond the reference value itself (a pointer).
  Verified by inspecting generated assembly for the §8 accept corpus: no
  bookkeeping, no reference counting, no runtime borrow flags in
  non-`unsafe` code.
- C2. Benchmarks exercising this slice (e.g. a `Vec`-push loop relying on
  two-phase borrows; a call chain passing `&mut` by implicit reborrow)
  compiled with Pirbaba vs the equivalent C with `gcc -O2`, same machine,
  geomean reported per charter §2. Target: within noise of C (ratio
  ≈ 1.00; any regression > 5% geomean must be explained in the report, not
  rounded away). No numbers exist yet; claiming parity before measuring is
  prohibited.

### 9.2 Memory-safe as Rust (correctness)

- R1. Every §8 accept case compiles; every §8 reject case is rejected with
  the specified diagnostic class. 100%, no exceptions list.
- R2. Differential test vs `rustc` on the transliterated corpus: accept/
  reject agreement on all cases in this slice's scope. Any intentional
  divergence (e.g. if Q1 is decided against Rust) must be listed here with
  rationale before the implementation lands, not discovered after.
- R3. Soundness spot-check: no program accepted by the checker may exhibit
  aliased mutable access, use-after-free, or a dangling reference in the
  §8 corpus under AddressSanitizer/valgrind-equivalent runs of the compiled
  output. (Full soundness proof is out of scope; absence of a proof must be
  stated, not implied away.)
- R4. Diagnostics D1–D5 present in English, Bangla script, and Banglish
  with identical information content (charter §1). A missing language is a
  failing criterion, not a follow-up.

### 9.3 Compile fast as Go (compile time)

- G1. Borrow-checking time for this slice's machinery (loan-phase tracking,
  reborrow constraint emission) measured separately from lex/parse/codegen
  on the §8 corpus plus one large synthetic file (≥ 10k lines, dense method
  calls), reported in ms and as a share of total compile time.
- G2. Whole-compiler comparison on equivalent programs vs `go build`
  (charter §4): Pirbaba total wall-clock compile time reported alongside
  Go's, same machine, cold and warm cache. Go has no borrow checker, so
  exact parity is not required by this slice; what is required is that
  this slice's checking is not the bottleneck — target: borrow checking
  ≤ 20% of total compile time on the large-file benchmark, and no
  superlinear blow-up as method-call density doubles (measure at two
  densities, report both). Numbers or it didn't happen.

### 9.4 Process criteria

- P1. Implementation lands with the §8 tests in the same change; a checker
  without its reject-tests is not accepted.
- P2. Any deviation from §§3/5/6 discovered during implementation updates
  this document in the same commit, with the reason.
- P3. The claim made in any report is exactly as strong as the evidence:
  "spec written" now; "implemented, §8 green, C ratio X, Go ratio Y" only
  when §9.1–9.3 numbers exist.

## 10. Open questions (need a ruling before implementation)

- Q1. Two-phase borrows for hand-written `&mut` function arguments
  (§5.3 T2)? Default proposed: no, matching Rust.
- Q2. Do closures capture by two-phase-style reservation when called as
  `f(f.len())`-equivalents? (Rust: effectively no for most cases.)
  Undecided; closures are another slice.
- Q3. Explicit reborrow syntax: is `&mut *r` the user-facing spelling in all
  three languages, or is there a dedicated reborrow keyword? Depends on the
  lexical spec; semantics here are spelling-independent.
- Q4. Should disjoint-field reborrows (R5) extend through one level of
  method call (i.e. is `pair.left.push(pair.right.len())` checked by
  projection disjointness alone, as assumed in §5.5)? Proposed: yes.
- Q5. Temporary receiver scope (A3) exact extent — statement vs block —
  belongs to the lifetimes slice but blocks §8.3 tests; needs that slice's
  ruling first.

## 11. Summary

Reborrowing lends a reference onward without moving it, bounded by the
source region and freezing the source while live. Two-phase borrows reserve
a method receiver's mutable loan during argument evaluation — shared reads
allowed, mutation/moves not — and activate it at the call, making
`v.push(v.len())` legal at zero runtime cost. Method-call autoref inserts
`&`/`&mut`/move per the receiver type, through deref steps, with the call
site named in diagnostics. All of it is **specified here and implemented
nowhere**: the repo is a bootstrap skeleton, no tests exist or were run,
and §9's C/Rust/Go numbers are obligations for the future implementation,
not results.
