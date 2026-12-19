# 36 — Borrow, Drop / RAII, Panic, and `defer` (v2)

> **Status: SPEC / DESIGN ONLY — UNIMPLEMENTED.**
> The Pirbaba v2 tree at the time of writing contains no compiler, parser,
> borrow checker, code generator, runtime, or standard library implementing
> anything in this document. Every code block below is *proposed* Pirbaba
> syntax illustrating a semantic rule; none of it compiles today, and no
> performance, safety, or correctness claim in this document has been
> measured. Acceptance criteria in §11 are gates to be met later, not results.
>
> **Open decision (§7):** panic = unwind vs. abort. This document recommends
> a staged answer but does not record a user ruling. Do not implement either
> profile as "the language semantics" until that ruling exists.
>
> **Trilingual blocker:** per `CHARTER.md`, every keyword, builtin, and
> diagnostic must exist 1:1:1 in English, Bangla script, and Banglish.
> This document uses the English spellings (`drop`, `defer`, `panic`) as
> placeholders. Their Bangla/Banglish equivalents, and translations of every
> diagnostic in §10, must be fixed in the parity table before any of this
> ships. Inventing them inside one slice would break the 1:1:1 rule.

---

## 1. Purpose and scope

Pirbaba's charter promises three things at once: fast as C, memory-safe as
Rust, compile-fast as Go. Deterministic destruction is where those three
promises collide:

- **C** has no destructors; cleanup is manual (`free`, `fclose`, `goto fail`),
  which is fast and predictable but leak- and double-free-prone.
- **Rust** has RAII via the `Drop` trait, statically scheduled by ownership
  analysis, with unwinding panics by default and `panic=abort` as a profile.
- **Go** has `defer` + `panic`/`recover` on a garbage-collected heap; cleanup
  is dynamic, ordered, and can observe/mutate named return values.

Pirbaba needs Rust's guarantee (every owned resource released exactly once,
on every exit path) without paying Go's dynamic cost on the hot path or C's
manual-error rate. This slice specifies:

1. The `Drop` contract and RAII rules (§3–§4).
2. Exact drop order for every construct (§5).
3. Partial moves and drop flags (§6).
4. The panic model: unwinding vs. abort, and the decision procedure (§7).
5. `defer` and its interaction with drops, returns, and panics (§8).
6. Borrow-checker interaction: drop check, lifetimes, `unsafe` (§9).
7. Diagnostics (§10), acceptance criteria (§11), tests (§12), and measured
   comparison criteria against C, Rust, and Go (§13).

Out of scope for this slice: async destructors, generators/coroutine frame
destruction, reference-counted cycle collection, custom allocators, and
exceptions as a control-flow mechanism. Each is noted where it constrains
the design, but none is specified here.

## 2. Definitions

- **Owned value:** a value whose storage and resources are the responsibility
  of exactly one binding/field/element at a time. Moving transfers that
  responsibility; it never duplicates it.
- **Borrow:** a reference (`&T` / `&mut T`, spelling TBD) that may observe or
  mutate an owned value but never destroys it. Dropping a borrow is a no-op.
- **Drop glue:** compiler-generated code that runs a type's `Drop` impl (if
  any), then recursively drops its fields/elements.
- **Trivially droppable:** a type with no `Drop` impl anywhere inside it
  (e.g. integers, `Copy` types, structs of trivial fields). Dropping it
  emits no code.
- **Cleanup stack (conceptual):** the ordered list of pending cleanups for a
  scope — local drops and `defer`s — executed in reverse registration order
  on any exit from that scope (§5, §8). This is a semantic model; the
  implementation is static scheduling plus, where needed, drop flags (§6).
- **Panic:** a non-recoverable-by-default failure (bounds check, explicit
  `panic(...)`, failed unwrap-style operation) that either unwinds the stack
  running cleanups, or aborts the process, per §7.

## 3. The `Drop` contract

### 3.1 Declaring a destructor

```text
// PROPOSED SYNTAX — does not compile today.
struct File {
    fd: i32,
}

impl Drop for File {
    fn drop(&mut self) {
        close(self.fd);   // release the resource
    }
}
```

Rules:

1. `Drop` is a compiler-known trait/interface. A type may have **at most
   one** `Drop` impl. There is no inheritance of destructors.
2. The receiver is `&mut self`: exclusive access, because destruction must
   not race with any other access — the borrow checker guarantees no
   outstanding borrows of the value exist when drop runs (§9).
3. `drop` may read and mutate fields, and may move values *out of* fields
   only by replacing them (e.g. `take`), never by leaving a field
   uninitialized — after `drop` returns, field drop glue still runs (§5.3).
4. `drop` must not move `self`, store `self` or a borrow of `self` anywhere
   that outlives the call, or resurrect the value. These are enforced by the
   same move/borrow rules as any `&mut self` method, plus rule 3.
5. `drop` is **not callable directly** by user code. `file.drop()` is a
   compile error (diagnostic D36-01). Early destruction is spelled by moving
   the value into the builtin `drop(x)`, which takes ownership and destroys
   it at that point (§4.3).
6. `Drop` impls are ordinary functions for panic purposes: they may panic,
   with the consequences in §7.4. Style guidance (not a rule): destructors
   should not panic; fallible cleanup (flush, commit) belongs in an explicit
   `close(self) -> Result<...>`-style consuming method, with `Drop` as the
   best-effort backstop.
7. No `async fn drop` in v2. A type needing async cleanup must expose an
   explicit async close; its synchronous `Drop` may only do synchronous
   best-effort work. (Matches Rust; avoids Go-style hidden suspension in
   cleanup.)
8. A generic type's `Drop` impl may not assume anything about type
   parameters beyond their bounds, and drop check (§9.2) restricts what
   lifetimes may be involved.

### 3.2 Who gets drop glue

- Structs, enums, tuples, arrays/slices-owned buffers, and closures that
  capture owned values all receive compiler-generated drop glue composed
  from their parts, whether or not they have a manual `Drop` impl.
- `Copy` types never have a `Drop` impl and are trivially droppable.
  Declaring both is a compile error (D36-02). Rationale, as in Rust: a
  bitwise-duplicable value cannot own a unique resource.
- Trait objects (`dyn Trait`, spelling TBD) carry drop glue in their vtable;
  destroying a boxed trait object runs the concrete type's glue exactly once.
- Raw pointers and integers are trivially droppable. Owning through a raw
  pointer is an `unsafe` obligation (§9.3), invisible to drop scheduling.

### 3.3 RAII as the idiom

RAII is not a separate feature; it is the consequence of §3.1 + §5:
acquisition in a constructor, release in `Drop`, scope exit = release.
Standard-library types that must be RAII from day one (when a stdlib exists):
file handles, heap buffers (`Vec`-like, `Box`-like), mutex guards (unlock on
drop), and any FFI handle wrapper. Until those exist, RAII in Pirbaba is a
specification, not a usable pattern — stated plainly so nobody builds on it
prematurely.

## 4. Ownership interaction

### 4.1 Moves cancel drops

Moving a value out of a binding transfers drop responsibility to the
destination. The source binding is thereafter uninitialized and its drop is
cancelled — statically where the compiler can prove it, via a drop flag
where it cannot (§6). There is no runtime "moved-from" state visible to
safe code: using a moved-from binding is a compile error.

### 4.2 Borrows never drop

Ending a borrow's lifetime runs no code. The owner drops at its own scope
exit, and the borrow checker must prove every borrow ends before that
(§9.1). A container may not be dropped while an element is borrowed.

### 4.3 Explicit early drop

```text
drop(file);        // moves `file`; destructor runs here, exactly once
// `file` is unusable below this line — compile error to touch it.
```

`drop(x)` is a builtin taking ownership of any type. For trivially
droppable `x` it is a no-op move (still consumes the binding). This is the
only sanctioned way to destroy early, and it is also how a lock guard is
released before scope exit.

### 4.4 Leaking is allowed; double-drop is not

Safe code may leak: `forget(x)` (builtin, consumes without dropping) and
reference cycles both leak memory/resources without unsafety. This matches
Rust's stance that leak-freedom is not a safety property. The dual —
dropping twice, or using after drop — must be impossible in safe code.
`ManuallyDrop<T>`-style opt-out (suppress glue, destroy manually under
`unsafe`) is required for FFI and self-referential structures; its exact
spelling is TBD, but it must be unusable to cause a double drop from safe
code alone.

## 5. Drop order (normative)

Drop order is observable behavior (destructors can log, unlock, flush), so
it is specified exactly, not left implementation-defined. The governing
principle, shared by Rust and by the unified cleanup stack of §8:

> **Cleanups run in reverse order of registration. Later-created things
> die first.**

### 5.1 Local bindings

Locals drop in reverse declaration order at scope exit:

```text
let a = A;   // registered 1st
let b = B;   // registered 2nd
// scope exit: drop(b), then drop(a)
```

Rationale: `b` may borrow from or depend on `a`; reverse order guarantees
dependents die before their dependencies. (C++ does the same; Rust does the
same.)

### 5.2 Temporaries

- A temporary created in a statement drops at the end of that statement,
  after the statement's effects, in reverse creation order among temporaries
  of that statement — *unless* it is moved into a binding, returned, or its
  lifetime is extended by being borrowed by a binding, in which case it
  drops with that binding's scope (temporary lifetime extension, exact
  rules to be pinned with the borrow-checker slice; this slice requires
  only that extension never outlives the borrowing binding).
- Temporaries in a function's return expression drop after the return value
  is fully constructed, before the caller resumes.
- Function arguments: argument temporaries drop at the end of the enclosing
  statement (Rust rule), **not** at callee return. If a callee needs a
  resource alive longer, it must take ownership or the caller must bind it.

### 5.3 Struct fields and enum payloads

For a value with a manual `Drop` impl: the impl runs **first**, while all
fields are still intact; then fields drop in **declaration order**
(first field first). Declaration order (Rust's rule) is chosen over reverse
because field order is author-controlled and authors naturally list
dependencies before dependents for construction; the manual impl is the
place to impose any other order explicitly. This choice must be documented
prominently, because it differs from local-variable order and surprises
people.

Enum payloads: only the active variant's payload drops. The discriminant
itself is trivial.

### 5.4 Arrays, slices-owned buffers, collections

Elements drop in index order, 0 upward, each exactly once, before the
backing buffer is freed. Index order (not reverse) is chosen for cache
predictability and to match Rust's `Vec` behavior. If an element's
destructor panics during collection drop under unwinding, remaining
elements must still be dropped before the panic propagates (§7.4) — a
panicking element must not leak its siblings or the buffer.

### 5.5 Pattern bindings, match arms, closures

- Bindings introduced by a pattern register in left-to-right order and drop
  in reverse (consistent with §5.1).
- Match-arm bindings drop at arm exit, on every path out of the arm.
- Closure captures drop when the closure value drops, in capture
  declaration order (fields rule, §5.3). Calling a closure does not drop
  its captures unless it is a once-callable closure that moves them out.

### 5.6 Control-flow exits

Every exit path runs the same cleanups, exactly once:

| Exit | Cleanups run |
|---|---|
| Fall off scope end | All scope cleanups, reverse order |
| `return` | All enclosing scopes' cleanups, innermost first; return value constructed **before** locals drop (locals may be borrowed to build it only if copied/moved out) |
| `break` / `continue` | Cleanups of scopes being exited; loop-body locals drop per iteration |
| `?`-style early return (spelling TBD) | Identical to `return` |
| Panic (unwind profile) | Identical to `return`, frame by frame (§7) |
| Panic (abort profile) | **None** — process aborts (§7) |
| `drop(x)` / move-out | That value's drop at that point; removed from scope cleanups |

Loop iterations: a local declared in a loop body is created and dropped
once per iteration. Hoisting it out of the loop is an optimization the
compiler may perform only if unobservable (trivially droppable, or proven
no side effects) — never for types with `Drop` impls.

### 5.7 Function parameters

Owned parameters are locals of the callee and drop at callee scope exit in
reverse parameter order, interleaved with body locals by registration
(parameters register first, so they drop last). A parameter moved into the
return value or into a field does not drop.

## 6. Partial moves and drop flags

### 6.1 Partial moves

Moving one field out of a struct leaves the struct partially moved: the
remaining fields still drop at scope exit; the moved field does not; the
struct as a whole is unusable, and it may not be dropped as a whole if it
has a manual `Drop` impl (the impl expects intact fields — compile error,
D36-03, matching Rust).

### 6.2 Conditional initialization / moves

```text
let x;
if cond { x = make(); }        // x maybe-initialized
// scope exit: drop(x) only if initialized
```

Where static analysis cannot prove initialization/move state on all paths,
the compiler emits a **drop flag**: a boolean (or bitfield for aggregates)
set on initialization, cleared on move-out, tested by the cleanup code.
Requirements:

1. Flags are compiler-internal; no source-level visibility, no ABI exposure
   except where a type's layout is explicitly C-compatible, in which case
   flags live outside the value.
2. Static elaboration first: if move analysis proves the state on every
   path, no flag and no branch may be emitted. This is the common case and
   the zero-cost claim of §13 depends on it.
3. Flags must be correct under panic: a value initialized before a
   panicking call drops during unwind; a value whose constructor panicked
   mid-initialization drops only its already-initialized fields, never the
   whole. Constructor panic-safety is therefore a codegen obligation, not
   a user obligation.
4. Aggregate flags may be packed; per-field flags are required when fields
   move independently.

### 6.3 Cost model

Drop scheduling is compile-time. The only runtime costs permitted by design:
(a) the destructor bodies themselves, (b) drop-flag tests where §6.2
applies, (c) unwind landing pads under the unwind profile (§7). There is
no runtime registry of live objects, no reference counting unless the user
explicitly chooses a counted type, and no GC. A trivially droppable local
must cost exactly zero instructions to "drop".

## 7. Panic: unwinding vs. abort — the decision

### 7.1 The two profiles

- **`panic = unwind`:** a panic runs cleanups (§5.6) frame by frame up to a
  catch boundary (thread/task entry, or an explicit catch construct if one
  is ever added). RAII guarantees hold even on panic paths: files flush,
  locks unlock, buffers free.
- **`panic = abort`:** a panic prints a diagnostic and aborts the process
  immediately. No destructors, no `defer`s run. The OS reclaims memory and
  file descriptors; buffered data and external state (lock files, partial
  transactions) are *not* cleaned up.

Both are memory-safe — abort cannot double-free — but they differ in
*cleanup observability*, which is why this is a language-design decision,
not merely an implementation detail.

### 7.2 Trade-off analysis

| Criterion | Unwind | Abort |
|---|---|---|
| RAII guarantee on panic | Full | None (normal exits only) |
| Bootstrap complexity (asm seed) | High: landing pads, personality routine, `.eh_frame`/DWARF or equivalent, drop-flag correctness on every path | Low: panic = print + `abort` |
| Binary size | Larger (unwind tables, cold cleanup blocks) | Smaller |
| Hot-path speed | Zero if table-driven; cleanup code is cold | Zero |
| Compile speed | Slower codegen (cleanup blocks per scope) | Faster |
| FFI safety | Must never unwind across foreign frames; needs abort-at-boundary shims | Trivially safe |
| `defer` semantics | Defers run during panic (Go-like) | Defers skipped on panic (Go-unlike; surprising to Go users) |
| Failure blast radius | One thread/task can die, process survives | Whole process dies |

### 7.3 Recommendation (not yet a ruling)

1. **Language semantics: unwinding.** The spec (§5.6, §8) is written as if
   cleanups run on panic. This is the only choice under which "RAII" is a
   guarantee rather than a convention, and it matches both Rust's default
   and Go users' `defer` expectations.
2. **Bootstrap implementation: abort first.** The assembly seed and first
   self-hosted compiler ship `panic = abort` only, explicitly labelled a
   profile limitation. Unwinding is added when codegen can emit landing
   pads correctly, gated by the tests in §12.4.
3. **`panic = abort` remains a permanent opt-in profile** (embedded,
   size-critical, FFI-heavy builds), selected per-build, never per-function,
   and documented at every RAII-relevant stdlib type: "under abort, this
   cleanup does not run on panic."
4. **Source code must not depend on the difference for safety**, only for
   cleanup quality. Any program whose *correctness* (not just tidiness)
   requires a destructor to run during panic must say so via a build
   requirement, and the toolchain must refuse `panic = abort` for it
   rather than silently weakening it. (Mechanism TBD; at minimum a
   documented convention until then.)

What this recommendation rejects: Go-style `recover` as general control
flow. If a catch construct exists at all, it is a boundary mechanism
(thread/task entry, FFI shim, test harness), not a try/catch substitute.
Errors that are expected are values (`Result`-like), not panics.

### 7.4 Panic-during-cleanup rules (unwind profile)

1. A destructor or `defer` that panics **while already unwinding** causes
   immediate abort (double panic). There is no second unwind. Diagnostic
   must name both panic sites.
2. A destructor that panics during *normal* scope exit starts an unwind;
   remaining cleanups in that scope still run (each exactly once), then
   propagation continues.
3. Collection drop (§5.4): a panicking element does not prevent dropping
   remaining elements and freeing the buffer; the first panic wins,
   subsequent panics during that collection's drop abort per rule 1.
4. Panic payload: at minimum a message string and source location.
   Payload type design is out of scope; payload must be droppable exactly
   once at the catch boundary or process exit.
5. Unwinding across an FFI boundary (into or out of foreign code) aborts.
   Foreign callbacks into Pirbaba get a catch-and-abort shim by default.

### 7.5 Panic sources (for drop-scheduling purposes)

Bounds checks, arithmetic overflow in checked builds, explicit `panic(...)`,
failed unwrap/assert-style operations, and allocation failure policy
(abort vs. panic — separate decision; note that allocation failure during
unwind cleanup must not recurse). Every panicking operation is a point
where cleanup state must be consistent (§6.2 rule 3); codegen must treat
calls to possibly-panicking functions as cleanup-state barriers.

## 8. `defer` and its interaction with drop

### 8.1 Why `defer` exists alongside RAII

RAII ties cleanup to a *type*; `defer` ties cleanup to a *scope* without
inventing a wrapper type (unlock-and-log, restore a setting, delete a temp
path). Go proves the ergonomics; Zig proves it composes with manual memory.
Pirbaba adopts `defer` as a complement, never a replacement: owning a
resource still requires a `Drop` type or an explicit `defer` at the
acquisition site, and the compiler does not warn on either choice in v2.

### 8.2 Semantics (proposed)

```text
// PROPOSED SYNTAX — does not compile today.
fn process(path: &str) -> Result<...> {
    let f = File::open(path)?;
    defer f.close_log();      // runs at function-scope exit
    let buf = read_all(&f)?;
    defer delete_temp(path);  // runs before the earlier defer (LIFO)
    ...
}   // delete_temp(...), then f.close_log(), interleaved with drops per §8.3
```

1. **Registration:** `defer expr;` registers `expr` to run at exit of the
   enclosing *block scope* (not function scope — this differs from Go,
   deliberately: block scope composes with RAII scopes and loops; a
   function-scope defer is just a defer in the outermost block). This is a
   decision to confirm, flagged here because Go users will assume function
   scope.
2. **Argument evaluation:** arguments to a deferred call are evaluated
   **immediately** at the `defer` statement (Go rule), and the resulting
   values are owned by the deferred call until it runs — they drop after
   the call, in reverse argument order. A deferred closure/block form
   (spelling TBD) captures by borrow/move under normal closure rules and
   evaluates at exit; the two forms must be syntactically distinguishable
   so evaluation timing is never ambiguous.
3. **Order:** defers and drops share **one cleanup stack per scope**,
   executed in exact reverse registration order (§5 principle):

   ```text
   let a = A;        // register drop(a)
   defer d1();       // register d1
   let b = B;        // register drop(b)
   defer d2();       // register d2
   // exit: d2(), drop(b), d1(), drop(a)
   ```

   The alternative (all defers after all drops, or vice versa) is rejected:
   it breaks the dependency intuition that later-registered cleanup may
   rely on earlier-registered values still being alive. In the example,
   `d1` may use `a` (alive) but must not use `b` (already dropped) — and
   the borrow checker must enforce exactly that (§9.1).
4. **Return values:** a defer may **not** mutate the return value (rejecting
   Go's named-return mutation). The return value is constructed, then
   cleanups run, then the caller resumes. A defer that needs to influence
   the result must do so through an explicit `&mut` capture taken before
   the return expression — visible in the source, not magical.
5. **Panic:** under unwind, defers run during panic propagation in the same
   LIFO order (Go-like). Under abort, they do not run (§7.1). A defer that
   panics follows §7.4 exactly as a destructor does.
6. **`defer` in a loop:** registers per iteration in the loop-body scope and
   runs at iteration exit. It does not accumulate across iterations (a
   direct consequence of block scope, rule 1, and a deliberate fix for the
   classic Go footgun). Accumulation requires an explicit collection of
   closures.
7. **Early exit:** `return`/`break`/`continue`/`?` run defers of every
   scope being exited, innermost first, interleaved with drops per rule 3.
8. **No defer of a move that invalidates the scope:** deferring a call that
   moves a local is allowed; that local's own drop is cancelled (§4.1) and
   the value drops after the deferred call. Deferring use of a value after
   its drop point in the cleanup order is a compile error (D36-04).
9. **Cost:** a defer with statically known registration in a scope compiles
   to inline cleanup code on each exit path (or a shared cleanup block);
   no heap allocation, no runtime list — unlike Go, where defer cost is
   dynamic. Open-coded defer (Go 1.14+ style) is the floor, not the goal:
   Pirbaba knows the full cleanup list at compile time. The only dynamic
   case is a defer inside a conditional, handled by a drop-flag-like
   registration flag (§6.2 mechanics).

### 8.3 Worked interaction example

```text
fn example() {
    let lock = mutex.lock();      // 1: drop(lock) — unlocks
    defer log("done");            // 2: log
    let tmp = TempFile::new();    // 3: drop(tmp) — deletes file
    defer tmp.flush_log();        // 4: flush_log borrows tmp
    if early() { return; }        // exit: flush_log, drop(tmp), log, drop(lock)
}                                 // same order on fall-through and on panic (unwind)
```

Note `flush_log` (4) runs while `tmp` (3) is alive, and `log` (2) runs
while `lock` (1) is still held. Both are consequences of rule 3, and both
must be borrow-checked, not assumed.

## 9. Borrow-checker interaction

### 9.1 Drops are uses

A value's drop point is a use of the value for borrow purposes: no borrow
of it (or of anything inside it) may be live at or after its drop, and a
deferred call's captures are live until the defer runs. Conversely, a
destructor's `&mut self` requires exclusivity at the drop point. The
checker must reject programs where a borrow would observe a partially
dropped value — including via a defer registered before the borrow ends
but executed after the owner drops (D36-04).

### 9.2 Drop check (generics and lifetimes)

If a type `T<'a>` has a `Drop` impl (or contains a field that does), the
checker must assume `drop` may access data borrowed for `'a`. Therefore
`'a` must outlive the drop point of every `T<'a>` value. This is Rust's
drop-check rule; without it, a destructor could read through a dangling
borrow in safe code. Relaxations (proving a specific impl does not touch
the borrow) are out of scope for v2; the conservative rule ships first.

### 9.3 `unsafe` obligations

`unsafe` code that creates, moves, or destroys values manually (raw
pointers, `ManuallyDrop`, FFI handles) assumes the obligations the compiler
normally discharges: exactly-once destruction, no use after drop, no drop
of uninitialized memory, unwind safety across the unsafe boundary. The
compiler's part of the contract: safe abstractions built on `unsafe` must
be able to uphold §4.4 (leak allowed, double-drop impossible) even when
user destructors panic — i.e. stdlib containers must be panic-safe in
their drop glue (§5.4, §7.4 rule 3) before they are declared stable.

### 9.4 Self-referential and pinned values

A value that borrows from itself cannot be moved after the borrow is taken,
and its destructor must run before the borrowed-from part drops. V2 takes
the conservative position: such types are expressible only via `unsafe` +
an explicit pinning-like wrapper (design TBD), and drop order within them
is the author's obligation. No safe self-reference sugar in this slice.

## 10. Diagnostics (minimum set)

Each diagnostic needs English, Bangla, and Banglish text before shipping
(trilingual blocker, header). Codes are stable once assigned.

| Code | Condition |
|---|---|
| D36-01 | Direct call to `drop` method; suggest builtin `drop(x)` |
| D36-02 | Type is both `Copy` and has a `Drop` impl |
| D36-03 | Partial move out of a type with a `Drop` impl |
| D36-04 | Deferred call uses a value after its drop point in cleanup order |
| D36-05 | Use of a value after `drop(x)` / after move (shared with move checker) |
| D36-06 | Borrow live across owner's drop point (shared with borrow checker) |
| D36-07 | `Drop` impl moves out of a field without replacement |
| D36-08 | Second `Drop` impl for the same type |

Diagnostics must show the cleanup order involved (registration site, drop
site, conflicting use) — an order bug explained without the order is
useless. Snapshot tests for each code are part of acceptance (§11).

## 11. Acceptance criteria

This slice is "done" only when **all** of the following hold. Until then it
is a design document, and must be described as such.

**Spec gates**
- [ ] User ruling recorded on §7.3 (unwind semantics / abort-first bootstrap
      / abort as permanent profile) and §8.2 rule 1 (block-scope defer).
- [ ] Bangla + Banglish spellings for `drop`/`defer`/`panic`/`forget` and
      all §10 diagnostics in the parity table, 1:1:1, no subset.
- [ ] Temporary lifetime extension rules (§5.2) pinned jointly with the
      borrow-checker slice; no "TBD" left in §§5–6.

**Implementation gates**
- [ ] Parser + checker accept/reject per §§3–4, §9, with §10 diagnostics.
- [ ] Codegen: static drop scheduling, drop flags (§6.2), zero code for
      trivially droppable values (verified by disassembly inspection test).
- [ ] `defer` compiled to inline/shared cleanup blocks; no heap allocation
      for statically registered defers (verified, §13).
- [ ] Abort profile: panic prints location + message, aborts, runs no
      cleanups (verified by subprocess test).
- [ ] Unwind profile (when claimed): landing pads correct on every
      panicking operation; double-panic aborts with both sites named;
      FFI boundary aborts instead of unwinding through foreign frames.
- [ ] Stdlib RAII types (file, buffer, lock guard) pass panic-safety tests
      under the unwind profile before being called stable.

**Honesty gate**
- [ ] No README/charter claim of RAII, unwinding, or defer support until
      the corresponding boxes above are checked with linked test output.
      "Written" is never reported as "working".

## 12. Test plan

All tests are to be written against a trace harness: instrumented types
whose destructors append their name to a log; the test asserts the exact
log sequence. Order bugs are sequence bugs; assert sequences, not counts.

### 12.1 Drop order
- Locals reverse order; nested scopes innermost-first; parameters vs.
  body locals (§5.7).
- Struct: manual impl before fields; fields in declaration order (§5.3).
- Enum: only active variant drops. Array/collection: index order (§5.4).
- Temporaries: statement-end drop; argument temporaries at statement end;
  lifetime-extended temporary drops with its binding (§5.2).
- Pattern bindings reverse order; match-arm bindings at arm exit (§5.5).
- Every exit in the §5.6 table, including loop `break`/`continue` and
  per-iteration drops.

### 12.2 Moves, partial moves, flags
- Move cancels drop (exactly-once counter per value).
- Partial move: remaining fields drop, moved field does not; D36-03 on
  partial move from `Drop` type.
- Conditional init/move on both branches; flag correctness when the
  condition itself panics (unwind) and when a constructor panics
  mid-initialization (only initialized fields drop).
- `drop(x)` early destruction; use-after-`drop(x)` rejected (D36-05).
- `forget(x)` leaks without dropping; leak detector confirms no double
  drop at process exit.

### 12.3 `defer`
- LIFO order; interleaving with drops exactly as §8.2 rule 3 example.
- Argument evaluation timing (mutate argument after `defer`; deferred call
  sees the old value); deferred closure sees exit-time state.
- Block scope: defer in inner block runs at block exit, not function exit;
  defer in loop runs per iteration, no accumulation.
- Defer on `return`/`break`/`continue`/`?` paths; defer may not mutate
  return value (compile-fail test).
- D36-04: defer using a value dropped earlier in cleanup order rejected;
  §8.3 example accepted.

### 12.4 Panic
- Abort profile (subprocess): exit is abort, no cleanup log entries,
  diagnostic contains panic location.
- Unwind profile: panic at each depth of a nested call/scope tree runs
  cleanups in exact reverse order up to the boundary; values initialized
  before the panic drop, values after do not.
- Panic in destructor during normal exit: remaining cleanups still run.
- Panic in destructor/defer during unwind: abort, both sites named.
- Panicking element in collection drop: siblings + buffer still freed
  (leak/double-free checked under sanitizer or allocator instrumentation).
- Panic across FFI boundary aborts; foreign callback shim catches.
- Compile-fail suite for §10 codes D36-01…D36-08 with diagnostic snapshots
  in all three languages.

### 12.5 Fuzz / property tests
- Random scope/registration programs (generated ASTs with instrumented
  types): observed cleanup sequence always equals reverse registration
  order of exactly the initialized, unmoved values, on normal, early-exit,
  and panic paths. This property is the spec in one sentence; fuzz it.

## 13. Comparison criteria: C vs. Rust vs. Go

Charter rule: no claim without numbers, measured every step. The following
are the measurements this slice owes once an implementation exists, and
the thresholds that count as meeting the charter. **None has been run;
there is currently nothing to measure.**

### 13.1 Correctness parity (vs. Rust)
- Drop-order trace suite (§12.1) ported to Rust: identical sequences for
  the constructs both languages share. Documented divergences allowed
  only where this spec deliberately differs (defer interleaving has no
  Rust counterpart; field order matches Rust).
- Compile-fail parity: programs Rust rejects for drop-check / partial-move
  reasons are rejected by Pirbaba (modulo syntax), and vice versa for the
  §12.4 compile-fail suite.

### 13.2 Performance (vs. C and Rust)
Benchmarks, each in Pirbaba, C (`gcc -O2`, manual cleanup and
`__attribute__((cleanup))` variants), Rust (`rustc -O`, both panic
profiles), and Go (defer-based), same machine, geomean reported:

1. **Trivial scope churn:** create/drop trivially droppable locals in a hot
   loop. Criterion: Pirbaba within noise of C (zero-cost claim, §6.3);
   any measurable overhead is a bug, not a trade-off.
2. **RAII resource churn:** open/close (or lock/unlock) in a loop via
   `Drop` vs. C manual vs. Rust `Drop` vs. Go `defer`. Criterion:
   Pirbaba geomean ≤ 1.05× the faster of C/Rust; Go reported for context,
   expected slower due to dynamic defer, but measured, not assumed.
3. **Defer overhead:** function with 1/4/16 defers called in a hot loop,
   vs. Go open-coded defer and vs. hand-written cleanup in C. Criterion:
   Pirbaba ≤ C hand-written + noise (static scheduling, §8.2 rule 9).
4. **Drop-flag cost:** conditional-init pattern in a hot loop vs. Rust
   equivalent. Criterion: ≤ Rust; flag-free elaboration (§6.2 rule 2)
   verified by disassembly on the provable cases.
5. **Panic path (cold):** time to unwind N frames with M cleanups, Pirbaba
   vs. Rust unwind vs. Go panic/recover. No hot-path criterion; reported
   to size the cost, and to confirm abort profile pays none of it.
6. **Binary size:** hello-world + RAII-heavy program, both panic profiles,
   vs. C/Rust/Go equivalents. Criterion: abort profile within 1.2× C;
   unwind profile reported against Rust unwind.

### 13.3 Compile time (vs. Go)
- Clean build of the §12 test corpus and of a fixed RAII-heavy program:
  Pirbaba vs. `go build` vs. `rustc -O`. Criterion per charter: compile
  time in Go's class (same order of magnitude; target ≤ 2× Go on the
  corpus) while emitting Rust-class drop scheduling. Drop-flag elaboration
  and cleanup-block generation are the suspected costs; profile before
  optimizing, and report the profile.

### 13.4 Reporting rule
Every number above is reported with machine, compiler versions, flags,
and raw runs — or not reported at all. A missing measurement is stated as
missing. This slice, today, has only missing measurements.

---

## 14. Open questions for the user

1. §7.3: unwind as language semantics, abort-first bootstrap, abort as a
   permanent opt-in profile — approved, or abort-only / unwind-only?
2. §8.2 rule 1: block-scope `defer` (Zig-like) or function-scope (Go-like)?
3. §8.2 rule 4: confirm no return-value mutation by defer.
4. §5.3: fields drop in declaration order (Rust) — confirmed, given locals
   drop in reverse order?
5. Catch construct: boundary-only (recommended) or a general
   `catch_unwind`-style builtin in v2?
6. Allocation-failure policy (abort vs. panic) — needed before §7.5 can
   close, owned by the allocator slice but blocking unwind correctness.

*End of slice 36. Design only; nothing here is implemented, measured, or
merged beyond this document.*
