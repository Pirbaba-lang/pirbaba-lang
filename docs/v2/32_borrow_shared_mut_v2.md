# 32 — Borrow: Shared `&T` vs Mutable `&mut T` Aliasing Rules (v2)

| Field | Value |
|---|---|
| Slice | 32 / 100, v2 restart |
| Status | **SPEC ONLY — UNIMPLEMENTED** |
| Implementation | None. No parser, AST, type checker, borrow checker, MIR, codegen, runtime, or test in this repo implements, checks, or enforces anything in this document. |
| Verification | None. No test has been run for this slice; no CI / local build claim is made. |
| Scope of this change | This file only. No code, no other docs, no commit, no push. |

> Honesty rule for this slice: every rule below is a *requirement for a future
> implementation*, written in normative language ("must"). It must not be read,
> quoted, or counted as existing Pirbaba behaviour, roadmap-gate progress, or a
> working borrow checker until the acceptance criteria in §9 are met by wired
> compiler code with passing tests.

---

## 1. Purpose

Define Pirbaba v2's core aliasing discipline:

> **Many readers XOR one writer.**
> At any program point, for any place, there may be either
> (a) any number of live shared borrows `&T`, **or**
> (b) exactly one live mutable borrow `&mut T`,
> never both, and never two live `&mut T`.

This is the load-bearing rule that makes the rest of the safety story possible:
data-race freedom for safe code, no iterator / reference invalidation by aliasing
mutation, and compiler optimisation freedom (a live `&mut T` is known-unaliased;
a live `&T` is known not to change under the reader, except through explicitly
marked interior mutability, §5.6).

## 2. Goals and non-goals

### 2.1 Goals

1. Statically reject, in safe code, every program where a live `&mut T` aliases
   any other live reference (`&T` or `&mut T`) to an overlapping place.
2. Statically reject mutation through, or of, a place while a shared borrow of
   an overlapping place is live.
3. Permit the idiomatic patterns programmers expect: many simultaneous readers,
   sequential (non-overlapping) writers, reborrowing, disjoint field borrows,
   and borrows whose last use ends before a conflicting borrow begins
   (non-lexical lifetimes, §5.4).
4. Produce diagnostics that name the conflicting borrows, their spans, and the
   first conflicting use — a bare "borrow error" is a failed implementation.
5. Keep the rule identical across English, Bangla-script, and Banglish surface
   syntax/diagnostics (parity requirement; surface spellings are owned by the
   syntax/diagnostics slices, not invented here).

### 2.2 Non-goals (owned by other slices, referenced only)

- Ownership, move/copy semantics, drop order — prerequisite slices.
- Lifetime elision, higher-ranked lifetimes, variance — lifetime slice.
  This slice assumes lifetimes exist as regions; it defines aliasing *within*
  whatever regions the lifetime system assigns.
- `unsafe`, raw pointers (`*const T` / `*mut T`), FFI — unsafe slice.
  §5.7 states only the boundary this slice requires.
- Interior mutability types (`Cell`/`RefCell`/`Mutex`-equivalents), atomics —
  stdlib/concurrency slices. §5.6 states only the exception shape.
- Async / generators holding borrows across yield points — async slice;
  the same XOR rule must apply to the generated state machine.
- Self-referential structs, pinning — separate slice; not solved here.

## 3. Terminology

| Term | Meaning |
|---|---|
| **Place** | A storage location addressable by a path: a variable, `*p`, `x.field`, `x[i]`, a tuple/struct projection, etc. |
| **Borrow / loan** | Creation of `&place` or `&mut place`; a loan records kind, place, region, and origin span. |
| **Live** | A loan is live at a program point if its reference may still be used on some path from that point (last-use based, §5.4), not merely if it is in lexical scope. |
| **Overlap** | Two places overlap if one is a prefix/projection of the other, or they may denote the same storage (indexing, deref). Disjoint fields of one struct do not overlap (§5.5). |
| **Reborrow** | `&*r` / `&mut *r` derived from an existing reference `r`; the parent is suspended while the child is live (§5.3). |
| **Two-phase borrow** | A method-call autoref that begins as shared (reservation) and activates as mutable at the call (§5.8); optional, see open question Q2. |

## 4. Surface syntax (proposed, unimplemented)

```pirbaba
let x: i32 = 41;
let r: &i32 = &x;          // shared borrow: read-only, Copy-able
let s: &i32 = &x;          // OK: many readers
print(*r + *s);

let mut y: i32 = 1;
let m: &mut i32 = &mut y;  // mutable borrow: exclusive, not Copy
*m += 1;                   // OK: write through the one writer
```

Rules of form:

- `&T` and `&mut T` are distinct types; `&mut T` is **not** a subtype of `&T`
  by assignment (coercion only via explicit reborrow `&*m`, §5.3).
- `&T` is `Copy` (duplicating a reader is still only readers);
  `&mut T` is move-only (duplicating a writer would break exclusivity).
- Borrowing a non-`mut` binding mutably (`&mut x` where `x` is not `mut`, and
  `x` is not itself reached through a `&mut`) is an error.
- References are never null and never dangling in safe code; that is enforced
  jointly with the lifetime slice, and assumed here.

## 5. Normative rules

### 5.1 The XOR rule (core)

For any overlapping places `P`, `Q`, at any program point:

| Live loans | Verdict |
|---|---|
| `&P`, `&Q` (any count) | ✅ allowed |
| `&mut P` alone | ✅ allowed |
| `&mut P`, `&mut Q` | ❌ error E-BORROW-001 |
| `&mut P`, `&Q` | ❌ error E-BORROW-002 |
| write to `P` while `&Q` live | ❌ error E-BORROW-003 |
| write to / move of `P` while `&mut Q` live (other than through that loan) | ❌ error E-BORROW-003 |
| read of `P` while `&mut Q` live (other than through that loan) | ❌ error E-BORROW-004 |

"Write" includes assignment, compound assignment, mutable method call
(autoref `&mut`), and moving out of the place. "Read" includes copy-out,
shared method call, and creating a further `&`.

```pirbaba
let mut v: Vec<i32> = [1, 2, 3];
let first: &i32 = &v[0];
v.push(4);            // ❌ E-BORROW-003: may reallocate; `first` is live below
print(*first);
```

```pirbaba
let mut n: i32 = 0;
let a: &mut i32 = &mut n;
let b: &mut i32 = &mut n;   // ❌ E-BORROW-001 while `a` is live
*a += 1; *b += 1;
```

### 5.2 What a borrow permits

- Through `&T`: read `*r`; create further `&` reborrows; call `&self` methods.
  Never write `*r`, never create `&mut *r` (that would manufacture a writer
  from a reader — the single most important forbidden derivation).
- Through `&mut T`: read and write `*m`; create `&*m` and `&mut *m` reborrows;
  call `&self` and `&mut self` methods.
- Auto-deref/autoref in method calls and field access must be modelled as the
  borrows they desugar to; sugar must not bypass this checker.

### 5.3 Reborrowing

- `&*m` (shared reborrow of a `&mut`) and `&mut *m` (mutable reborrow) create a
  child loan. While the child is live, the parent `m` is **suspended**: using
  `m` during the child's liveness is an error of the same class as §5.1.
- When the child's last use passes, the parent resumes. This is what makes
  passing `&mut` to a function and using it again afterwards legal:

```pirbaba
fn bump(m: &mut i32) { *m += 1; }
let mut n: i32 = 0;
let m: &mut i32 = &mut n;
bump(&mut *m);   // child loan; `m` suspended for the call only
bump(m);         // ✅ parent live again (moved here)
```

- Implicit reborrow at function-call argument position (as in Rust) is
  **proposed** for ergonomics; if adopted it must be specified in the call
  slice and tested as a reborrow, not as a move. Open question Q1.

### 5.4 Liveness is last-use, not lexical scope (NLL)

A loan ends at its last use on each path, not at end of block:

```pirbaba
let mut n: i32 = 0;
let r: &i32 = &n;
print(*r);              // last use of `r`
let m: &mut i32 = &mut n;   // ✅ no overlap in liveness
*m += 1;
```

Conversely, a loan captured by a closure, stored in a struct, returned, or
used in a loop back-edge is live across those points; liveness is a dataflow
property over the control-flow graph, including loops and `?`/early-return
edges. A checker that only tracks lexical scopes does not satisfy this spec.

### 5.5 Disjoint places

Borrows of provably disjoint projections may coexist, including two writers:

```pirbaba
struct Pair { left: i32, right: i32 }
let mut p: Pair = Pair { left: 1, right: 2 };
let l: &mut i32 = &mut p.left;
let r: &mut i32 = &mut p.right;   // ✅ disjoint fields
*l += 1; *r += 1;
```

- Disjointness is proven only for distinct named fields / constant tuple
  indices of the same base place. `v[i]` vs `v[j]` overlap unless the checker
  can prove `i != j` (it is not required to); the stdlib `split_at_mut`-style
  API is the sanctioned escape, implemented via `unsafe` internally.
- Borrowing `p.left` mutably conflicts with any live borrow of `p` as a whole,
  and vice versa (prefix overlap).

### 5.6 Interior mutability: the one sanctioned exception

- Mutation through `&T` is permitted **only** inside types explicitly marked
  as interior-mutable (an `UnsafeCell`-equivalent primitive in core, wrapped by
  safe stdlib types). The marker is part of the type, visible to the checker:
  `&T` where `T` contains the marker grants no uniqueness/no-change assumption
  for the marked region.
- Safe user code cannot declare the marker on its own types except by
  composing marked stdlib types. Inventing a new primitive requires `unsafe`.
- This slice does not define those types; it requires that the checker and the
  optimiser both treat "shared ⇒ immutable" as false exactly at marked places,
  and true everywhere else.

### 5.7 Boundary with `unsafe` and raw pointers

- Raw pointers may alias freely; dereferencing them is `unsafe` and outside
  this checker's guarantee.
- Creating `&T`/`&mut T` from a raw pointer (in `unsafe`) asserts the full
  XOR + validity + lifetime contract for that reference's whole region.
  Violating it is undefined behaviour attributable to the `unsafe` block, and
  the language reference must say so in those words.
- Safe code must have no path — casts, transmute-equivalents, FFI signatures,
  variadics — to forge a reference bypassing §5.1–§5.6.

### 5.8 Two-phase borrows (optional, decide before implementing)

Method calls like `v.push(v.len())` need the `&mut v` autoref to tolerate the
shared borrow in the argument. If adopted: the mutable loan is *reserved*
(shared-compatible) during argument evaluation and *activated* (exclusive) at
the call; any other use of the receiver, or a second mutable loan, during
reservation is still an error. If not adopted, such code requires a temporary
binding, and the diagnostic must suggest exactly that rewrite. Either decision
is acceptable; an undocumented half-implementation is not. Open question Q2.

### 5.9 Concurrency consequence (requirement, not a new rule)

`&T` may be sent/shared between threads only if `T` is share-safe (`Sync`-
equivalent); `&mut T` may be sent only if `T` is send-safe. Given §5.1, this
is sufficient for data-race freedom in safe code. The marker traits themselves
belong to the concurrency slice; this slice requires the borrow checker not to
admit a program that would make that claim false.

## 6. Diagnostics (required shape)

Every rejection must report, at minimum:

1. Error code (E-BORROW-001…004 above; codes are proposals until the
   diagnostics slice freezes the registry).
2. Span of the new/conflicting borrow or access.
3. Span of the pre-existing loan it conflicts with, and where that loan is
   later used (the use that keeps it live) — "borrowed here … still used here".
4. A one-line statement of the rule broken, in the user's selected language
   surface (English / Bangla / Banglish parity).
5. Where a mechanical fix exists (end the first borrow earlier, use a
   temporary, split disjoint fields, clone/copy the value), a suggested edit.
   Suggestions must never propose `unsafe` as the fix for safe-code errors.

Snapshot/golden tests pin the wording; changing a diagnostic is a reviewed
change, not a side effect.

## 7. Compiler design (proposed architecture, unimplemented)

Nothing in this section exists yet. It is the design a future implementation
is to be judged against, not a description of current code.

1. **Where it runs.** After type checking, on a lowered CFG form (MIR-
   equivalent): explicit places, loans issued/killed per statement, terminators
   for calls/branches/returns. Checking on surface AST is rejected: loops,
   `?`, closures, and autoref desugaring make AST-level liveness unsound or
   unusably conservative.
2. **Loan model.** Each borrow creates a loan `{kind: Shared|Mutable, place,
   region, origin_span}`. Regions are inference variables constrained by uses
   (outlives constraints from assignments, calls, returns, stores).
3. **Liveness.** Backward dataflow over the CFG computing, per program point,
   the set of live loans (from last uses), including loan uses inside
   closures/state machines as uses at capture points.
4. **Conflict check.** At each access (read/write/move/borrow) to place `P`,
   check live loans on overlapping places against the §5.1 matrix; parent
   loans suspended by a live reborrow are treated as conflicting if used
   directly (§5.3). Place overlap uses the projection-prefix rule of §5.5.
5. **Region inference.** Constraint solving in the style of NLL (region
   variables + liveness constraints). A Polonius-style datalog formulation is
   an acceptable alternative if it accepts a superset of NLL programs without
   accepting any §5.1 violation; whichever is chosen, the accepted-language
   difference must be documented with examples. Open question Q3.
6. **Optimiser contract.** Codegen may assume: a live `&mut T` is the unique
   access path to its place (noalias-equivalent); a live `&T` place does not
   change except at interior-mutability-marked sub-places (§5.6). These
   assumptions are only sound if §5.7's boundary holds; they must be gated
   behind the checker actually running — no "optimise first, check later".
7. **Incrementality/performance.** Per-function checking, no whole-program
   analysis; borrow checking must not require cross-crate bodies, only
   signatures. Pathological blow-up (loan-set size) needs a stated bound or
   bitset representation before stdlib-scale code is attempted.

## 8. Test plan (to be written with the implementation; none exist)

### 8.1 Positive (must compile)

- Many simultaneous `&T`; `&T` copied and both copies used interleaved.
- Sequential `&mut` after last use of `&`, and vice versa (NLL, §5.4),
  including across branches where only one path keeps the loan live.
- Reborrow chains: `&mut` → `&mut` → `&`, parent resumes after each child.
- Disjoint field `&mut` + `&mut`, `&mut` + `&` (§5.5); nested disjoint paths.
- Borrow in loop body released before next iteration's conflicting borrow.
- `&mut` passed to function, used again after return (reborrow, §5.3).
- Shared borrow of a place while an unrelated place is mutated.

### 8.2 Negative (must reject, with the §6 diagnostic shape)

- Two live `&mut`; `&mut` + live `&`; write/move under live `&`;
  read under live `&mut` (one test per §5.1 row, per error code).
- `&mut *r` derived from `&T` (§5.2); `&mut` of a non-`mut` binding (§4).
- Use of parent during live reborrow; use of loan after move of its place.
- Iterator-invalidation pattern (§5.1 example); borrow held across a call
  that mutates through another path; loan live across loop back-edge.
- Closure captures `&mut` and is called while another borrow is live;
  borrow stored in a struct outliving a conflicting borrow.
- Index borrows `&mut v[i]` + `&v[j]` rejected (overlap unprovable, §5.5).

### 8.3 Differential and adversarial

- Port a corpus of Rust borrow-checker accept/reject cases (renamed syntax)
  and record every divergence as either a spec bug or an implementation bug —
  never silently accept a divergence.
- Fuzz: generate random small programs with borrows; assert the checker never
  crashes, never accepts a program an instrumented aliasing runtime flags,
  and always terminates.
- Diagnostic snapshot tests for every error code (§6).
- Optimiser soundness spot-checks: programs relying on noalias/`&`-immutability
  assumptions produce correct results at every optimisation level.

## 9. Acceptance criteria

This slice is **done** only when all of the following are true, evidenced by
the project's then-current proof gate (not by this document):

1. Parser + type checker accept the §4 forms; `&T` is `Copy`, `&mut T` is not.
2. A borrow checker implementing §5.1–§5.7 runs on every safe function in the
   normal compile path (not behind an opt-in flag), on the §7 architecture or
   a documented equivalent.
3. All §8.1 cases compile; all §8.2 cases are rejected with §6-shaped
   diagnostics; §8.3 differential corpus divergences are zero or individually
   spec-amended.
4. No safe-code path forges a reference bypassing the checker (§5.7 audit:
   casts, FFI, intrinsics enumerated and checked).
5. The language reference states the XOR rule, reborrow suspension, NLL
   liveness, disjoint-field rule, interior-mutability exception, and the
   `unsafe` contract, with examples matching tested behaviour.
6. Diagnostics and reference text exist at parity in English, Bangla script,
   and Banglish.
7. Open questions Q1–Q3 are decided and recorded in this file (decision +
   date), with tests reflecting the decisions.

Until then the correct status line, in any report, is:
**"Borrow aliasing rules: specified (doc 32), unimplemented, unverified."**
Line counts, doc counts, or agent counts for this slice are not progress
toward the gate; only criteria 1–7 are.

## 10. Comparison criteria: C vs Rust vs Go

How this slice is to be judged against the three reference languages.
Pirbaba's target is Rust's column; C and Go are the explicit "not this" poles.

| Criterion | C | Rust | Go | Pirbaba v2 requirement |
|---|---|---|---|---|
| Aliasing model | Pointers alias freely; `restrict` is an unchecked programmer promise | `&T` shared XOR `&mut T` exclusive, statically checked | Pointers alias freely; GC keeps them valid, not exclusive | Rust model: §5.1, checked, no unchecked promise in safe code |
| Who enforces | Nobody (UB on violation of `restrict`/strict-aliasing) | Borrow checker, compile time | Nobody for aliasing; race detector at runtime, opt-in, sampling of actual executions | Borrow checker, compile time, always on (§9.2) |
| Mutation through shared ref | Normal (`const` is shallow and castable away) | Forbidden except `UnsafeCell`-marked interior mutability | Normal; `const` does not apply to pointees | Forbidden except marked interior mutability (§5.6); no cast-away in safe code |
| Dangling reference | Possible, UB | Impossible in safe code (lifetimes) | Impossible (GC), at GC cost | Impossible in safe code (with lifetime slice); no GC required by this slice |
| Data races | Possible, UB | Impossible in safe code (`Send`/`Sync` + XOR) | Possible; detector finds some, after the fact | Impossible in safe code (§5.9) |
| Iterator invalidation | Runtime UB / crash | Compile error | Runtime panic or silent wrong result (slice append aliasing) | Compile error (§5.1) |
| Optimiser assumptions | `restrict`/TBAA, programmer-asserted | `&mut` noalias, `&` immutability, compiler-proven | Limited; aliasing assumed | Compiler-proven only (§7.6); never programmer-asserted in safe code |
| Cost / friction | Zero friction, zero guarantee | Learning curve; occasional fights, fixed by restructuring | Low friction; aliasing bugs are runtime bugs | Accept Rust-level friction; pay it down with §6 diagnostics and §5.4/§5.5 permissiveness, not by weakening §5.1 |
| Escape hatch | The whole language | `unsafe` + raw pointers, contract on the author | `unsafe` package, contract on the author | `unsafe` + raw pointers, contract stated in §5.7 |

Judgement rule: any future proposal to relax §5.1 "for ergonomics" must state
which row of this table it moves toward C/Go, what guarantee is surrendered,
and what replaces it — or be rejected as underspecified.

## 11. Open questions

- **Q1.** Implicit reborrow at call sites (§5.3): adopt (Rust-like ergonomics)
  or require explicit `&mut *m` (explicitness, simpler mental model)?
- **Q2.** Two-phase borrows (§5.8): adopt, or require temporaries with a
  diagnostic rewrite?
- **Q3.** Region inference: NLL-style constraint solving vs Polonius-style
  datalog (§7.5) — decide on accepted-program examples, not implementation
  fashion.
- **Q4.** Do disjoint-index borrows ever get proof support (constant indices
  into arrays/tuples), or is §5.5 field-only permanently?
- **Q5.** Surface spellings for `&` / `&mut` in Bangla-script and Banglish
  modes: owned by the syntax slice; this slice requires only that the three
  surfaces denote identical loans (§2.1.5).

## 12. References (design lineage, not dependencies)

- Rust Reference: references and borrowing; the Rustonomicon: aliasing,
  `UnsafeCell`, and the `&mut` uniqueness contract.
- NLL RFC 2094 (non-lexical lifetimes); Polonius borrow-checker formulation.
- C11 `restrict` and effective-type/strict-aliasing rules (the unchecked-promise
  pole, §10); Go memory model and race detector documentation (the
  runtime-detection pole, §10).
