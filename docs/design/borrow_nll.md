# 33 — Borrow Checking with Non-Lexical Lifetimes (NLL): Liveness, Last Use, MIR/CFG

Status: **DESIGN ONLY — UNIMPLEMENTED.**
No compiler code, MIR, CFG, borrow checker, or test in this repository
implements anything in this document. No test has been run for this slice.
Every performance or safety statement below is a *criterion to be measured
later*, not a result. This document must not be cited as evidence that
Pirbaba borrow checking exists or works.

Slice: 33/100 (v2 restart). Depends on, and does not replace, the ownership,
move, type, and drop-order slices. Where those slices have not yet fixed a
decision, this document states an explicit assumption and marks it
**OPEN** for the user / integrator; it does not silently invent a language.

Charter constraints honoured by this design:

1. Trilingual 1:1:1 — every diagnostic in English, Bangla script, and
   Banglish (§9). Borrow syntax itself is symbolic (`&`, `&mut` assumed,
   §2.1) and therefore language-neutral; if the keyword slice chooses
   keywords instead, each form needs all three spellings before acceptance.
2. Fast as C — NLL is a compile-time analysis; it must add **zero** runtime
   instructions, checks, or metadata (§11.1).
3. Memory-safe as Rust — the acceptance bar is rejection of the unsafe
   programs in §10, not merely acceptance of the safe ones (§11.2).
4. Compile fast as Go — the analysis is bounded, bitset-based, and budgeted
   (§8, §11.3).
5. Assembly-written bootstrap seed — every data structure below is a flat
   arena/table with fixed-size records, implementable in x86-64 assembly
   without a heap allocator, hash map, or recursion (§6–§8).
6. Accurate over volume — a small, provably terminating analysis over a
   small MIR, before any feature that complicates it (§3, §12).

---

## 1. Problem: lexical lifetimes reject correct programs

Under purely *lexical* lifetimes, a borrow lives until the end of its
enclosing scope, whether or not it is still used:

```text
let mut v = vec_new()
let r = &v          // shared borrow of v
print(len(r))       // last use of r
v.push(1)           // REJECTED lexically: r's scope has not ended
                    // ACCEPTED under NLL: r is dead after its last use
```

The borrow does not need to outlive its last use. NLL (as in Rust since
the 2018 edition) therefore defines a borrow's lifetime not as a scope,
but as the set of program points where the borrowed value may still be
used. This slice specifies that definition for Pirbaba, the intermediate
representation needed to compute it, and the algorithm an
assembly-written compiler can actually run.

Non-goal of this slice: inventing Pirbaba's ownership model. Moves,
`Copy` vs move types, drop order, and unsafe are owned by other slices.
This slice consumes their output: a typed program in which every place
has a known owner, moves are explicit, and drops are explicit.

---

## 2. Semantic specification

### 2.1 Assumed surface forms (OPEN)

Until the syntax slice rules otherwise, examples use Rust-like forms purely
as notation:

| Form | Meaning |
|---|---|
| `&place` | shared borrow (many readers, no writer) |
| `&mut place` | exclusive borrow (one writer/reader, nothing else) |
| `*r` | dereference of borrow `r` |
| `let r = &x` | a *loan* of `x` held by `r` |

**OPEN:** exact spellings in English/Bangla/Banglish, whether `mut` is a
keyword with three forms, and whether reborrowing is implicit or explicit
(§2.6). Nothing in the algorithm depends on the spellings.

### 2.2 Core definitions

- **Place**: a storage location the checker can name: a local variable,
  a field projection `x.f`, or a dereference `*r`. Indexing `x[i]` is a
  place only if the index is a compile-time constant; otherwise the whole
  `x` is the place (conservative, §2.7).
- **Loan**: one act of borrowing. `let r = &x` creates loan `L` on place
  `x`, of kind shared or exclusive, held by the value stored in `r`.
  Copying a shared borrow copies the holder, not the loan: all copies
  keep the same loan alive.
- **Program point**: a position between two MIR statements, identified by
  `(block, index)` (§5). All liveness is stated over program points,
  never over source lines or scopes.
- **Use**: any MIR statement that reads a value: copy, move, dereference,
  call argument, return, branch condition, and — critically — **drop**
  (§2.5). A use of a holder of loan `L` is a use of `L`.
- **Live**: loan `L` is *live* at point `p` if some execution path from
  `p` reaches a use of `L` without first reassigning/killing every holder
  of `L`. Equivalently: `L ∈ LiveIn` of the next statement (§7).
- **Region** of `L`: the set of points where `L` is live. A region is a
  set of CFG points, **not** a contiguous span and **not** a scope. It may
  be disjoint (live in two branches, dead between them) — this is the
  whole point of NLL, and the reason a scope-based checker cannot express
  it.

### 2.3 The last-use rule (normative)

> A loan ends at its last use **along each execution path**. After the
> last use of a loan on a path, the borrowed place is free again on that
> path: it may be mutated, moved, or borrowed exclusively, even though
> the holder variable is still in lexical scope.

Consequences that must hold (each is a test in §10):

1. **Straight line.** §1's example is accepted.
2. **Branch.** If `r` is last used in one branch, `v` may be mutated in
   the other branch and after the join, provided `r` is not used after
   the join.
   ```text
   let r = &v
   if c { print(len(r)) } else { v.push(1) }   // accepted
   v.push(2)                                    // accepted: dead on both paths
   ```
3. **Loop back-edge.** A borrow used inside a loop is live across the
   back-edge if it is used again in a later iteration. Textual "last use
   in the source" is meaningless here:
   ```text
   let r = &v
   while c {
       print(len(r))   // use
       v.push(1)       // REJECTED: r is used again next iteration,
   }                   // so r is live at this point via the back-edge
   ```
   The same program with the borrow created *inside* the loop and last
   used before the mutation is accepted.
4. **Early exit.** `return`, `break`, and `continue` are CFG edges, not
   scope exits. A loan last used before a `break` does not block mutation
   after the loop; a loan used after the loop blocks mutation inside it.
5. **Dead code.** A use in unreachable code does not keep a loan alive
   (unreachable blocks are excluded from liveness, §7.4), but unreachable
   code is still type-checked by earlier passes. Whether it is
   borrow-checked is **OPEN**; the safe default is: yes, check it, but do
   not let it extend regions into reachable code.

### 2.4 Conflict rules (normative)

At any program point `p`, for every loan `L` live at `p` on place `x`:

| Action at `p` | `L` shared | `L` exclusive |
|---|---|---|
| Read `x` (copy/`&x` again) | allowed | **error** |
| Write / mutate `x` (`x = …`, `x.push(…)`, `&mut x`) | **error** | **error** |
| Move `x` (if move type) | **error** | **error** |
| Drop `x` | **error** | **error** |
| Read/write through `L` itself (`*r`, `r.push(…)`) | read only | allowed |
| Borrow a disjoint field `x.g` while `L` borrows `x.f` | allowed | allowed |

Notes:

- "Through `L` itself" is not a conflict with `L`; it is a use of `L`.
  It *is* a conflict with any other live loan on an overlapping place.
- Field disjointness requires the place analysis of §2.7; v1 of the
  checker may treat all of `x` as one place (conservative: rejects some
  valid programs, never accepts invalid ones) and add field precision
  later without changing the algorithm. **OPEN:** which is in bootstrap.
- A method call `x.push(1)` is sugar for an exclusive borrow of `x` for
  the duration of the call; it conflicts exactly like `&mut x`.

### 2.5 Drops are uses

If a holder type has a destructor (drop glue), the drop of the holder is
a use of every loan it holds, at the drop point. Therefore:

```text
let r = Guard(&v)   // r holds a loan of v and has a destructor
v.push(1)           // REJECTED if r's destructor may read through the
                    // loan; r is live until its drop at scope end
```

This is the main way NLL regions legitimately extend to scope end. The
MIR must therefore contain explicit `Drop(place)` statements (§5) placed
by the drop-order slice; NLL consumes them, it does not guess them.
**OPEN:** whether Pirbaba has destructors at all in bootstrap. If it does
not, this rule is vacuous but the MIR opcode is still reserved, because
adding it later must not change region semantics retroactively.

Similarly, dropping the *borrowed* place while a loan on it is live is an
error (table above), which is what prevents use-after-free through a
borrow.

### 2.6 Reborrows and two-phase borrows

- **Reborrow**: `let s = &*r` (or `&mut *r`) creates a new loan derived
  from `r`'s loan. The parent loan is live wherever the child is live
  (the child is a use of the parent for liveness purposes), and the
  parent may not be used directly while an exclusive child is live.
  Implementation: a `parent` field on the loan record (§6.3); liveness
  propagates child → parent (§7.3).
- **Two-phase borrows** (Rust's `v.push(v.len())`): **out of scope for
  bootstrap.** The reservation phase complicates conflict checking
  (shared now, exclusive later) for a purely ergonomic gain. Programs
  needing it must bind a temporary. Recorded here so the rejection is a
  decision, not an accident. Revisit only after §12 stage E.

### 2.7 Place precision and conservatism

The checker must be *sound* (never accept a conflicting program) before
it is *complete* (accept every non-conflicting program). Every
approximation below errs toward rejection:

- Non-constant index `x[i]` → whole `x`.
- Call through a function pointer / unknown callee → all arguments are
  used, all loans passed in are live across the call, and nothing about
  the callee's internal borrows is assumed beyond its signature.
- A loan stored into a struct, array, or return value *escapes*: it is
  live at every point where the container is live. This requires the
  container's type to name the loan's region (lifetime parameters).
  **OPEN / likely deferred:** lifetime parameters in types are a large
  surface. Bootstrap restriction, if adopted: borrows may not be stored
  in structs or returned; they live only in locals and call arguments.
  That restriction makes regions purely local and this whole analysis
  intra-procedural. It must be a user-visible language decision, not a
  silent checker limitation.

### 2.8 What NLL does not solve

- It does not make self-referential structs expressible.
- It does not check borrows across threads/tasks (send/sync is another
  slice); a loan sent to another task is an escape (§2.7).
- It does not replace bounds checking, null-freedom, or `unsafe`
  auditing. It only ends loans at last use.
- Flow-sensitive but **not path-sensitive**: if `r` is used after a join
  on *any* path, it is live before the join on *all* paths. This
  rejects a few programs a path-sensitive checker would accept; that is
  the standard NLL trade-off and is accepted here.

---

## 3. Scope of this slice

In scope (design): region definition, MIR sufficient for borrow checking,
CFG construction rules, liveness dataflow, conflict checking, diagnostics,
test corpus, acceptance criteria.

Out of scope: parsing/type-checking borrows, lifetime parameters and
inference across function signatures beyond "loans in arguments are live
across the call", closures capturing borrows (**OPEN:** if closures exist
in bootstrap, a captured loan is live wherever the closure value is live;
same escape rule as §2.7), async, generators, two-phase borrows (§2.6),
polonius-style conditional loan validity. Polonius is explicitly deferred:
classic NLL (this document) is the bootstrap target because it is a
single backward dataflow pass, implementable in assembly (§8); Polonius
needs a Datalog-style solver, which contradicts charter points 4–5 for a
bootstrap seed.

---

## 4. Pipeline position

```text
source ──▶ parse ──▶ resolve ──▶ type-check ──▶ lower to MIR (§5)
                                                      │
                                    CFG is implicit in MIR terminators
                                                      ▼
                              liveness (§7) ──▶ conflict check (§7.5)
                                                      │
                                          ok ──▶ codegen (MIR or AST)
                                          err ─▶ trilingual diagnostic (§9)
```

Borrow checking runs per function, after type checking (it needs place
types, move/`Copy` classification, and drop placement) and before
codegen. It must not be interleaved with parsing: NLL needs the whole
function's CFG before any loan's region is known.

---

## 5. MIR design (minimal, assembly-friendly)

MIR here is not a general optimisation IR. It is the smallest
representation on which liveness and conflicts are well-defined. If a
later slice wants an optimising MIR, it extends this one; it does not get
a second, divergent CFG.

### 5.1 Form

- A function is a list of **basic blocks**. Each block is a list of
  statements followed by exactly one **terminator**.
- All control flow is in terminators. Statements never branch.
- Expressions are flattened: every operand is a place or a constant;
  every operation writes one destination place. `a = b + c * d` becomes
  two statements with a compiler temporary. This is what makes "use"
  unambiguous — there are no nested expressions hiding a use.
- Every statement and terminator carries a source span (for diagnostics).

### 5.2 Statements (v1 opcode set)

| Opcode | Operands | Uses | Defines / kills |
|---|---|---|---|
| `Assign` | `dst = copy src` / `dst = move src` / `dst = const` | `src` | `dst` |
| `Borrow` | `dst = &place` / `dst = &mut place` | `place` (conflict-checked) | `dst`; creates loan |
| `Deref` | `dst = *src` (copy/move out) | `src` | `dst` |
| `Store` | `*dst = src` | `dst`, `src` | pointee of `dst` |
| `Call` | `dst = f(args…)` | all `args` | `dst` |
| `Drop` | `drop place` | `place` and loans it holds | `place` (dead after) |
| `Nop` | — | — | — (placeholder for lowering) |

Arithmetic is `Assign` with an operator field, or separate opcodes if the
codegen slice prefers; liveness only cares about the use/def columns.

### 5.3 Terminators

| Terminator | Successors | Uses |
|---|---|---|
| `Goto(block)` | 1 | — |
| `Branch(cond, then, else)` | 2 | `cond` |
| `Switch(val, targets…)` | n | `val` |
| `Return(val)` | 0 (exit) | `val` |
| `Unreachable` | 0 | — |

`break`/`continue`/`return` in source lower to `Goto`/`Return`; loops are
just blocks with a back-edge. There is no loop opcode — liveness must not
special-case loops, or §2.3 rule 3 will be wrong in some nest.

### 5.4 Lowering rules that matter for correctness

1. Temporaries are fresh places, never reused within a function in v1
   (reuse complicates kill sets for zero benefit at bootstrap scale).
2. Short-circuit `&&`/`||` and `if` expressions lower to `Branch`
   blocks, so a use on one side does not keep a loan live on the other.
3. A call's arguments are evaluated into temporaries first, left to
   right, so argument borrows have well-defined creation points and
   conflict with each other in source order.
4. `Drop` statements are emitted by the drop slice at scope exits,
   `return`, `break`, and `continue` edges — i.e. on the CFG edges where
   the value actually dies, which may require edge-splitting blocks.
   NLL assumes they are already correct.
5. Moves are explicit (`Assign move`), and a moved-from place is dead
   until reassigned; using it is an error from the move slice, and a
   loan on it conflicts per §2.4.

---

## 6. Data structures (flat arenas, fixed records)

All tables are bump-allocated arenas of fixed-size records, addressed by
32-bit indices. No pointers into the arena are stored (indices survive
arena growth by copying, and are trivially printable for debugging).
Record layouts below are *proposed byte layouts* for the assembly
implementation; field order may change, sizes and the no-pointer rule
may not without revisiting §8.

### 6.1 Block record (32 bytes)

```text
+0   u32  first_stmt      index into statement arena
+4   u32  stmt_count
+8   u32  term_kind       Goto/Branch/Switch/Return/Unreachable
+12  u32  succ0           block index or NONE (0xFFFFFFFF)
+16  u32  succ1           block index or NONE (Switch: index into succ arena)
+20  u32  succ_count
+24  u32  span            index into span arena
+28  u32  flags           reachable, loop-header (debug only)
```

### 6.2 Statement record (32 bytes)

```text
+0   u32  opcode          §5.2
+4   u32  dst_place       or NONE
+8   u32  src_place       or NONE
+12  u32  aux             loan index (Borrow), callee, const index, op
+16  u32  span
+20  u32  flags           move/copy, shared/exclusive
+24  u64  reserved        (alignment; future second operand)
```

### 6.3 Loan record (32 bytes)

```text
+0   u32  place           borrowed place (root local + projection, §6.4)
+4   u32  kind            shared / exclusive
+8   u32  holder          place first holding the borrow
+12  u32  parent          parent loan for reborrow, or NONE
+16  u32  borrow_span     span of the `&` expression
+20  u32  block, +24 u32 stmt   creation point
+28  u32  flags
```

### 6.4 Place record (16 bytes)

```text
+0   u32  local           local-variable index
+4   u32  proj_kind       none / field / deref / index-const
+8   u32  proj_value      field number or constant index
+12  u32  type            type index (from type checker)
```

Place overlap test (§2.4) is then integer compares: same `local`, and
projections equal or one a prefix of the other; unknown projection
(non-constant index, §2.7) overlaps everything under that local.

### 6.5 Liveness bitsets

Liveness is computed over **loans**, not locals (locals' liveness is the
codegen slice's problem; loans are what conflict). For `L` loans in a
function, each block stores `LiveIn` and `LiveOut` as bitsets of
`ceil(L/64)` 64-bit words. Also per block: `Use` (loans used before any
kill in the block) and `Kill` (loans whose holders are all reassigned /
dropped in the block) — the classic gen/kill pair that lets the dataflow
run block-wise instead of statement-wise (§7.2).

Memory bound, stated so it can be checked: per function,
`4 × blocks × ceil(loans/64) × 8` bytes for bitsets, plus the arenas.
A function with 1,000 blocks and 256 loans needs 128 KiB of bitsets —
acceptable; a pathological function must hit a documented limit and a
clean diagnostic, never an arena overflow (§8.3).

---

## 7. Algorithm

### 7.1 Overview

```text
1. Lower function to MIR blocks (§5).          [per function]
2. Mark reachable blocks from entry (iterative DFS, explicit stack).
3. Number loans; build loan table (§6.3).
4. Per block, compute Use/Kill over loans (§7.2).
5. Backward dataflow to fixpoint: LiveIn/LiveOut per block (§7.3).
6. Walk every statement with its live-loan set; check conflicts (§7.5).
7. On first error per loan (see §9.3), emit diagnostic; else accept.
```

### 7.2 Use/Kill per block

Scan the block's statements **backwards** maintaining a local live set,
starting empty:

- A statement that uses a holder of loan `L` (including `Drop` of a
  holder, `Call` argument, `Return` value, branch condition) adds `L`
  to the set. If `L` was not killed later in the block, it belongs to
  the block's `Use` (upward-exposed use).
- A statement that reassigns or drops the *last* holder of `L` kills
  `L`: remove it from the set and record it in `Kill` if it is not
  re-created later in the block. (Holder tracking: a loan may have
  several holders via copies of a shared borrow; it dies only when all
  are dead. V1 simplification, **OPEN**: forbid copying a borrow into a
  second named local in bootstrap — copies only into call-argument
  temporaries — so each loan has exactly one named holder. This is a
  real ergonomic restriction and needs user approval; the general
  multi-holder version needs a holder-count per loan and is not hard,
  merely more state.)
- `Borrow` creating `L` kills any previous loan held by `dst` and does
  **not** use `L` itself (the loan becomes live only if used later).
- Reborrow: using the child counts as using the parent (§2.6).

### 7.3 Dataflow equations

```text
LiveOut[b] = ⋃ LiveIn[s]        for s in successors(b)
LiveIn[b]  = Use[b] ∪ (LiveOut[b] − Kill[b])
```

Iterate blocks in reverse postorder with a worklist until no `LiveIn`
changes. Termination is guaranteed: bitsets only grow (monotone union),
bounded by `loans` bits per block. Reverse postorder makes acyclic code
converge in one pass; loops need iterations proportional to loop nesting
in practice, `blocks` in the worst case. Complexity:
`O(iterations × blocks × loans/64)` word operations — each inner step is
a 64-bit `or`/`andnot` in assembly, no per-loan branching.

Parent-loan propagation (§2.6): after the fixpoint, or folded into
Use/Kill by adding the parent wherever the child is used. Folding in is
cheaper and is the specified approach: a use of child `C` is recorded as
a use of both `C` and `parent(C)` (transitively at loan-creation time,
so the chain is flattened once, not walked per use).

### 7.4 Reachability

Unreachable blocks get empty LiveIn/LiveOut and are skipped by conflict
checking (§2.3 rule 5, pending the OPEN decision there). They must not
contribute successors' liveness into reachable code — since edges point
*into* them from reachable code only via branches the compiler proved
dead, and liveness flows backwards, an unreachable block that is a
successor of a reachable block would pollute `LiveOut`; therefore
reachability pruning happens **before** dataflow, and edges to
unreachable blocks are treated as absent.

### 7.5 Conflict checking

With block liveness known, replay each reachable block forwards,
maintaining the live set (start: `LiveIn[b]`, apply statements in order,
using per-statement use/kill to update). At each statement, before
applying its effects, check its action against every live loan using
the table in §2.4 and the overlap test in §6.4:

- `Borrow &place`: conflicts with any live exclusive loan overlapping
  `place`.
- `Borrow &mut place`, `Store` through a place, method-call exclusive
  borrow, assignment to `place`, move of `place`, `Drop(place)`:
  conflict with any live loan (shared or exclusive) overlapping `place`,
  except the loan through which the action itself is performed.
- Read of `place`: conflicts with any live exclusive loan overlapping it.

The first conflicting (statement, loan) pair is the error. The diagnostic
needs three spans: the borrow creation, a later use that keeps the loan
alive (the *witness* — found by scanning forward from the error point
along any path to the next use of the loan; if the witness search is
deferred, the borrow span alone is acceptable for bootstrap but the
witness is required for acceptance, §10.3), and the conflicting action.

### 7.6 Worked example

```text
let mut v = …        // B0: v = …
let r = &v           // B0: r = &v        loan L0 on v, holder r
if c {               // B0: branch c → B1, B2
    print(len(r))    // B1: use r         → Use[B1] = {L0}
} else {
    v.push(1)        // B2: &mut v        Use[B2] = {} 
}                    // B3: join
v.push(2)            // B3: &mut v
```

`LiveIn[B1]={L0}`, `LiveIn[B2]={}`, `LiveOut[B0]={L0}` (union),
`LiveIn[B3]={}`. In B2 the live set is empty, so `v.push(1)` is legal;
in B3 likewise. In B0 after the borrow, `L0` is live — a `v.push` there
would be rejected, correctly, because the `then` path still needs `r`.
Note the region of `L0` is `{end of B0, B1}`: disjoint from B2/B3, which
no lexical scope can express. This example is test T-07 (§10).

---

## 8. Assembly implementation notes

These are constraints on the future implementation, recorded now so the
design does not quietly assume a hosted language.

1. **No recursion.** CFG traversal, lowering of nested expressions, and
   witness search use explicit stacks in a scratch arena. Expression
   nesting depth is bounded by a documented limit with a diagnostic.
2. **No hash maps.** Locals, places, loans are dense indices (§6).
   Anything needing lookup by name is resolved by earlier passes.
3. **Bitsets are word arrays.** Union/difference are `or`/`andnot` loops
   over `ceil(loans/64)` words; change detection is a compare during the
   same loop. This is the hot loop for compile time (§11.3) and the one
   place where hand-written assembly should beat a naive hosted
   implementation — to be *measured*, not asserted.
4. **Arenas with hard caps.** Each arena has a capacity; exceeding it is
   a clean, trilingual "function too large" diagnostic with the limit
   named, never a buffer overrun. Caps are constants in one place so
   they can be raised deliberately.
5. **Determinism.** Iteration order is block index order / reverse
   postorder computed deterministically; diagnostics for a given input
   are byte-identical across runs (required for golden tests, §10.3).
6. **Debug dump.** A `--dump-mir` (name OPEN, trilingual flag spellings
   per charter) mode prints blocks, statements, loans, and LiveIn/LiveOut
   in a stable text format. This is not optional polish: in an assembly
   compiler it is the primary debugging tool, and §10 tests assert on it.

---

## 9. Diagnostics (trilingual 1:1:1)

### 9.1 Required content

Every borrow error states: (a) what action was attempted, (b) which place
is borrowed and how (shared/exclusive), (c) where the borrow was created,
(d) a later use that keeps it alive (witness, §7.5), (e) a concrete fix
hint ("move the mutation after the last use", "end the borrow earlier",
"clone the value" — only hints that are actually valid for that error).

### 9.2 Message templates (draft — wording OPEN, structure normative)

Placeholders: `{place}`, `{kind}`, spans rendered by the diagnostic
renderer with source excerpts; the three versions must carry identical
information (charter 1:1:1 — no version may omit the hint or the witness).

- **E-BORROW-001, mutation while borrowed:**
  - EN: `cannot mutate {place} because it is borrowed ({kind}) here; the borrow is still used later`
  - BN: `{place} পরিবর্তন করা যাবে না, কারণ এটি এখানে ধার করা হয়েছে ({kind}); ধারটি পরে আবার ব্যবহার করা হয়েছে`
  - Banglish: `{place} poriborton kora jabe na, karon eti ekhane dhar kora hoyeche ({kind}); dharti pore abar bebohar kora hoyeche`
- **E-BORROW-002, move/drop while borrowed:** same structure, verb
  replaced (`move`/`drop` and translations).
- **E-BORROW-003, second exclusive borrow while borrowed.**
- **E-BORROW-004, read while exclusively borrowed.**
- **E-BORROW-005, use of borrow after borrowed place moved/dropped**
  (the use-after-free shape; must never be a runtime crash).

`{kind}` values (`shared`/`exclusive` and translations) are part of the
trilingual keyword/builtin table, not ad-hoc strings. Final wording in
all three languages needs native-speaker review; the drafts above fix
the *information content*, not the prose.

### 9.3 Error recovery

Report at most one error per loan per function in v1 (subsequent
conflicts with the same loan are usually cascades), but continue checking
other loans and other functions. The compiler exits non-zero if any
borrow error was reported; it never emits code for a function that
failed borrow checking.

---

## 10. Test plan

No tests exist yet. The corpus below is the specification of the future
test suite; each test is a `.prr` file plus an expected verdict
(accept / reject with error code), run in all three language modes where
the surface syntax differs, with identical verdicts.

### 10.1 Accept cases (must compile)

| ID | Case |
|---|---|
| T-01 | §1 straight-line last use, then mutate |
| T-02 | Two shared borrows live simultaneously; mutate after both last uses |
| T-03 | Exclusive borrow, mutate through it, then mutate original after last use |
| T-04 | Borrow created and last used inside a loop body; mutate later in same iteration |
| T-05 | Borrow last used before `break`; mutate after loop |
| T-06 | Borrow last used before early `return` on one path; mutate on other path |
| T-07 | §7.6 branch example (disjoint region) |
| T-08 | Reborrow `&*r` last used, then use `r` again, then mutate original |
| T-09 | Disjoint fields borrowed exclusively at once (only if field precision is in bootstrap, §2.4) |
| T-10 | Borrow passed to a call, last use is the call, mutate after |
| T-11 | Short-circuit: use in right operand of `&&`, mutate after the condition |
| T-12 | Nested loops, borrow local to inner loop |
| T-13 | Holder reassigned to a new borrow; old loan dead at reassignment |
| T-14 | Use in dead branch does not block mutation (per §2.3 rule 5 ruling) |

### 10.2 Reject cases (must fail with named error)

| ID | Case | Error |
|---|---|---|
| R-01 | Mutate while shared borrow used later | E-BORROW-001 |
| R-02 | Mutate while exclusive borrow used later | E-BORROW-001 |
| R-03 | §2.3 rule 3 loop back-edge use | E-BORROW-001 |
| R-04 | Second `&mut` while first used later | E-BORROW-003 |
| R-05 | `&` while `&mut` used later | E-BORROW-003/004 |
| R-06 | Move borrowed place, borrow used later | E-BORROW-002 |
| R-07 | Drop borrowed place (scope end / explicit) while loan live | E-BORROW-002 |
| R-08 | Holder with destructor keeps loan live to scope end (§2.5) | E-BORROW-001 |
| R-09 | Borrow used after owner moved (use-after-free shape) | E-BORROW-005 |
| R-10 | Conditional last use: used after join, mutate in one branch | E-BORROW-001 |
| R-11 | Reborrow child live, mutate through parent | E-BORROW-001 |
| R-12 | Borrow stored/returned (escape) if bootstrap forbids it (§2.7) | dedicated error |
| R-13 | `v.push(v.len())` two-phase shape (§2.6) — rejected with hint to bind a temporary | E-BORROW-001 |

R-03, R-08, and R-10 are the cases a naive "textual last use"
implementation gets wrong; they are mandatory, not optional.

### 10.3 Test mechanics

- **Golden MIR dumps** (§8.6) for a fixed set of functions: blocks,
  loans, LiveIn/LiveOut asserted byte-for-byte. This tests the analysis
  directly, not only its verdicts.
- **Golden diagnostics** in all three languages for R-01…R-13, asserting
  error code, spans, and presence of witness + hint.
- **Differential sanity vs Rust:** the accept/reject corpus, transliterated
  to Rust where the subset overlaps, should agree with `rustc` except for
  documented divergences (two-phase R-13, escape R-12, field precision).
  Disagreements are bugs in this design or in the transliteration until
  proven otherwise. This is a test oracle, not a claim of Rust parity.
- **Fuzzing (later stage):** generate random small CFGs with random
  borrows/uses; assert the checker never crashes, always terminates, and
  never accepts a program where a brute-force path enumeration finds a
  conflict. Brute force is exponential and therefore test-only, on tiny
  inputs.
- **Limits:** functions at/over arena caps (§8.4) produce the clean
  diagnostic, tested explicitly.

---

## 11. Acceptance criteria vs C, Rust, Go

Per charter, no claim without numbers. The criteria below are the gates;
until they are measured on a real implementation, the honest status of
each is **UNVERIFIED**.

### 11.1 vs C — runtime cost

- NLL adds **zero** runtime instructions, branches, reference counts, or
  metadata. Verification: for the benchmark corpus, generated code with
  borrow checking enabled vs the same code with checking disabled
  (debug-only flag) must be instruction-identical. Any difference is a
  bug in codegen, not an acceptable cost of safety.
- End-to-end runtime is then whatever the codegen slice achieves vs
  `gcc -O2`; this slice's obligation is only to not make it worse, and
  to not force pessimisations (e.g. it must not require borrows to be
  materialised as fat pointers beyond what the type slice already does).

### 11.2 vs Rust — safety of the subset

- All §10.2 programs rejected; all §10.1 accepted (modulo OPEN rulings).
- No accepted program in the corpus or fuzz set exhibits a conflicting
  access on any enumerated path (§10.3).
- Explicit non-parity, stated to users: no two-phase borrows, possibly
  no borrow storage/return, possibly no field precision, no Polonius.
  "Memory-safe as Rust" is claimed only for the subset actually checked,
  and only once the tests above pass. Until then: **not memory-safe,
  because not implemented.**

### 11.3 vs Go — compile time

- Budget: borrow checking (lowering to MIR + liveness + conflicts) adds
  at most **10%** to total compile time on the benchmark corpus, and
  total compile time is reported against `go build` on equivalent
  programs by the benchmark slice. The 10% figure is a proposed gate,
  **OPEN** for user ruling; what is not open is that it is measured and
  reported every step (charter 4).
- Algorithmic bound (§7.3) must hold in practice: a synthetic function
  with 10,000 blocks and 1,000 loans (generated, §10.3) checks in a
  time consistent with the bitset bound, with no quadratic blow-up from
  holder tracking or witness search. Witness search is bounded to one
  forward scan per reported error, never per statement.
- Memory: bitset usage within the §6.5 formula, asserted in tests via
  the MIR dump / arena statistics.

### 11.4 Trilingual gate

Every diagnostic in §9 exists and is golden-tested in English, Bangla
script, and Banglish with identical information content. A missing
translation blocks acceptance exactly as a missing error code does.

---

## 12. Implementation stages (proposed order)

Each stage is independently testable and leaves the compiler honest
(earlier stages reject or do not yet accept borrow syntax rather than
accepting it unchecked):

- **A. MIR + CFG + dump.** Lowering (§5), block/statement arenas, `--dump-mir`.
  Gate: golden dumps for straight-line, branch, loop, early-return code.
- **B. Liveness.** Loans table, Use/Kill, dataflow (§7.2–7.4), dump shows
  LiveIn/LiveOut. Gate: golden liveness for §7.6 and R-03's loop.
- **C. Conflict check + diagnostics.** §7.5, §9, English first only as an
  internal milestone — not shippable until §11.4 passes.
  Gate: T-01…T-14 accept, R-01…R-13 reject.
- **D. Trilingual diagnostics + golden tests** (§9, §10.3). Gate: §11.4.
- **E. Hardening.** Fuzzing, arena-limit tests, compile-time budget
  measurement (§11.3), differential corpus vs `rustc`.
  Only after E: revisit two-phase borrows, field precision, escape rules.

**Safety invariant across stages:** at no stage may the compiler accept
and generate code for a borrow it has not checked. If borrow syntax is
parsed before stage C lands, it must produce a "not yet implemented"
diagnostic in all three languages.

---

## 13. Open questions for the user

1. Borrow syntax and the three spellings of every keyword in it (§2.1).
2. May borrows be stored in structs / returned (needs lifetime
   parameters), or locals-and-arguments only in bootstrap (§2.7)?
3. Field-disjoint borrows in bootstrap, or whole-value places first (§2.4)?
4. Destructors in bootstrap? (§2.5 — affects drop-as-use.)
5. Copying a borrow into a second named local allowed in bootstrap (§7.2)?
6. Closures capturing borrows in bootstrap (§3)?
7. Borrow-check unreachable code, or skip it (§2.3 rule 5)?
8. Compile-time budget figure (§11.3) and arena caps (§8.4).

## 14. Honest status

Design only. Nothing in §§5–8 exists in code; no test in §10 has been
written or run; no number in §11 has been measured. The next step is a
user ruling on §13 (at minimum questions 1–2), then stage A of §12.
