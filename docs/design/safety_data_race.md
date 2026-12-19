# 84 — Safety: Data-Race Prevention Tests, `Send`/`Sync` Negative Cases (v2)

> **Status: SPEC / DESIGN / TEST PLAN ONLY — UNIMPLEMENTED.**
> Nothing in this document exists in the compiler today. There is no
> `Send`/`Sync` checking, no thread-spawn API, no auto-trait inference, and
> no compile-fail test harness in this repo as of writing. Every keyword,
> trait name, diagnostic code, and code sample below is a **proposal** to be
> ratified before implementation, not a description of working behaviour.
> No claim of Rust-level safety may be made until the acceptance gates in
> §9 pass on a real build.
>
> Slice: worker 84/100, v2 restart. Scope is exactly one thing — proving
> (eventually) that *safe* Pirbaba code cannot contain a data race, with
> the emphasis on **negative cases**: programs that must be **rejected at
> compile time**. Positive controls are included only to catch
> over-rejection (false positives), which would make the language unusable.

---

## 1. Goal and non-goals

### 1.1 Goal

In safe Pirbaba code (no `unsafe`, no FFI), a data race is **impossible by
construction** and any program that would create one is a **compile-time
error with a precise diagnostic** — never a runtime check, never a
sanitizer-only finding, never undefined behaviour.

This is the Rust guarantee ("fearless concurrency"), adopted because the
charter requires "memory-safe as Rust". C does not provide it (races are
UB, found at best by ThreadSanitizer at runtime); Go does not provide it
either (races are possible in ordinary code; `-race` is a runtime
detector). Pirbaba's target is Rust parity on this axis — see §10.

### 1.2 Non-goals (separate slices, not this one)

- Atomic memory orderings (`SeqCst`/`Acquire`/`Release`/`Relaxed`) and
  the formal memory model — needed, but a different document. This slice
  only requires that atomics are `Send` + `Sync` and that *non-atomic*
  unsynchronized sharing is rejected.
- Deadlock freedom, lock ordering, priority inversion. `Mutex` prevents
  races; it does not prevent deadlocks, and this slice must not claim it does.
- Async/`Future: Send` bounds across `.await` points — noted as an open
  question (§11); the thread-based cases must land first.
- Race detection in `unsafe` or FFI code. There, the programmer takes the
  obligation; this slice only requires that the obligation be *explicit
  and auditable* (§5.4).
- Performance of locks/channels themselves (benchmark slice). This slice
  only requires zero runtime cost for the *checking* (§10.3).

---

## 2. Definitions

- **Data race:** two accesses to the same memory location from different
  threads, at least one a write, at least one non-atomic, with no
  happens-before edge ordering them. (Same definition as C11/Rust/Go;
  Pirbaba must not invent a weaker one.)
- **`Send`:** a value of the type may be **transferred** (moved) to another
  thread. Ownership moves; the sending thread no longer accesses it.
- **`Sync`:** a value of the type may be **shared** between threads, i.e.
  `&T` may be sent to another thread. Equivalently: `T: Sync` iff
  `&T: Send`.
- **Auto trait:** `Send`/`Sync` are implemented automatically for a type
  iff every field (and every generic parameter, per §5.2) is
  `Send`/`Sync` respectively, unless explicitly opted out or unsafely
  opted in.
- **Negative case:** a program that must fail to compile, for a specified
  reason, with a specified diagnostic. A negative test that fails to
  compile for the *wrong* reason (parse error, unrelated type error) is a
  **failing test**, not a pass.
- **Safe code:** code containing no `unsafe` block/impl/fn and no FFI
  declaration. The guarantee applies only there, and the boundary must be
  syntactically obvious and greppable.

---

## 3. Threat model — how races sneak in

The negative-case catalogue (§7) is organised by attack path. Each path
is a way a programmer — careless, not malicious — writes racy code that
looks innocent:

1. **Moving a thread-affine value** (e.g. a reference-counted handle with
   a non-atomic count, an OS handle bound to its creating thread) into a
   spawned thread.
2. **Sharing a non-`Sync` value by reference** across threads (interior
   mutability without synchronization: cell-like and refcell-like types).
3. **Capturing** either of the above in a closure sent to a thread —
   the capture, not the explicit argument, is the leak.
4. **Generic laundering:** hiding a non-`Send` type inside a generic
   container, tuple, array, enum variant, or user struct so a shallow
   checker misses it.
5. **Reference laundering:** `&T` where `T` is not `Sync`; `&mut T`
   shared at all; raw pointers dressed up as references.
6. **Global mutable state:** a `static mut`-equivalent accessed from
   multiple threads without synchronization.
7. **Channel/queue misuse:** sending a non-`Send` value through a channel
   (the channel is safe; the payload is not).
8. **Scoped-thread escape:** a borrowed value outliving the scope that
   was supposed to join the thread.
9. **FFI / raw-pointer escape:** `*mut T` is neither `Send` nor `Sync`
   by default; wrapping it in a struct must not silently make it so.
10. **Dishonest `unsafe impl Send/Sync`** — cannot be prevented, must be
    explicit, localized, and auditable (§5.4).
11. **Guard escape:** a lock guard (or other thread-affine RAII value)
    moved to another thread, or held across a suspension point in a way
    that breaks the lock's invariant. (Exact guard semantics: open
    question §11 — the negative test is specified either way.)

---

## 4. Proposed surface (names are proposals, not implemented)

Per charter rule 1 (trilingual 1:1:1), every name below needs an English,
Bangla-script, and Banglish form with identical semantics before it ships.
This document uses the English forms only and **does not invent the other
two**; they are a blocking decision for the language owner (§11). Shipping
English-only `Send`/`Sync` would violate the charter even if the checker
were perfect.

| Concept | Proposed English form | Notes |
|---|---|---|
| Transfer marker | `Send` | Auto trait; cannot be implemented safely by hand |
| Share marker | `Sync` | Auto trait; `T: Sync` ⟺ `&T: Send` |
| Thread spawn | `thread::spawn(f)` where `f: FnOnce() + Send` | Closure + captures must be `Send` |
| Scoped spawn | `thread::scope(\|s\| s.spawn(...))` | Borrows allowed; join guaranteed |
| Shared ownership | `Arc<T>` | `Send`+`Sync` iff `T: Send + Sync` |
| Single-thread RC | `Rc<T>` | **Never** `Send`, never `Sync` |
| Interior mutability, unsync | `Cell<T>`, `RefCell<T>` | `Send` if `T: Send`; **never `Sync`** |
| Interior mutability, sync | `Mutex<T>`, `RwLock<T>`, atomics | `Send`+`Sync` iff `T: Send` |
| Opt-out | negative impl / `!Send` field marker (syntax TBD) | For thread-affine user types |
| Unsafe opt-in | `unsafe impl Send for X {}` | Explicit, auditable, §5.4 |
| Raw pointers | `*const T`, `*mut T` | Neither `Send` nor `Sync` by default |

Whether Pirbaba spells these exactly as Rust does is a design decision
(familiarity vs. trilingual naming), but the *semantics* in §5 are not
negotiable if Rust parity is the claim.

---

## 5. Design rules the checker must implement

### 5.1 Auto-trait derivation

- A struct/enum/tuple/array is `Send` iff all fields/elements are `Send`;
  same for `Sync`. One bad field poisons the whole type. (Tested by
  DR-N10…N13.)
- Primitive scalars (`i64`, `f64`, `bool`, `char`, …) are `Send` + `Sync`.
- `&T` is `Send` iff `T: Sync`; `&T` is `Sync` iff `T: Sync`.
  `&mut T` is `Send` iff `T: Send`; `&mut T` is never `Sync` in a way
  that permits two live `&mut` (borrow checker already forbids aliasing;
  the `Sync` rule must not reintroduce it).
- Function pointers are `Send` + `Sync`; closures are `Send`/`Sync` iff
  every captured variable's captured type is.
- `Rc<T>`, `Cell<T>`, `RefCell<T>`, raw pointers, and thread-affine OS
  handles carry negative implementations: no derivation can override them.

### 5.2 Generics

- `Container<T>` is `Send` only if `T: Send` (likewise `Sync`), unless a
  field is phantom over `T`, in which case the phantom's variance rules
  decide — and that decision must be tested, not assumed (DR-N14, DR-P08).
- A generic function that moves a `T` to another thread must declare
  `T: Send` in its bounds; omitting the bound is an error **at the
  definition**, not only at call sites (DR-N15). This is what makes the
  guarantee compositional instead of whole-program.
- Trait objects (`dyn Trait`) are neither `Send` nor `Sync` unless
  declared `dyn Trait + Send` / `+ Sync` (DR-N16).

### 5.3 Where the check fires

Every API that crosses a thread boundary states its bound, and the
checker enforces it at the crossing:

- `thread::spawn` / scoped spawn: closure `Send` (+ `'static` for
  unscoped spawn; scoped spawn may borrow).
- Channel send: payload `Send`. Channel itself: `Sync` for multi-producer
  ends only if designed so.
- `Arc<T>` construction/sharing: no bound to *create*, but sending an
  `Arc<T>` to another thread requires `T: Send + Sync` via derivation.
- Globals: an immutable `static` requires its type to be `Sync`; a
  mutable global in safe code does not exist — mutable shared state goes
  through `Mutex`/atomics/`OnceLock`-equivalents (DR-N17).

### 5.4 The `unsafe` boundary

- `unsafe impl Send for X` / `unsafe impl Sync for X` is the **only** way
  to override derivation, it requires the `unsafe` keyword, and it is the
  programmer's proof obligation that no race results.
- Safe code must have **no** way to forge `Send`/`Sync`: no transmute
  equivalent, no unchecked cast, no FFI callback registration that smuggles
  a non-`Send` closure onto a foreign thread without an `unsafe` marker.
- Every `unsafe impl` must be listable by a tool/grep so an audit can
  enumerate the entire trusted base. Acceptance includes this listing
  working (§9).

### 5.5 Diagnostics (a rejection with a bad message is half a failure)

Each negative case must produce a diagnostic that:

1. Names the trait that failed (`Send` or `Sync`) and the concrete type.
2. Shows the **derivation chain**: e.g. `MyStruct` is not `Send` because
   field `handle: Rc<Config>` is not `Send` — pointing at the field
   declaration *and* at the thread-crossing use site (two spans minimum).
3. Suggests the standard fix where one exists (`Rc` → `Arc`,
   `RefCell` → `Mutex`, add a `T: Send` bound, use scoped spawn instead
   of `'static` spawn).
4. Carries a stable diagnostic code (proposed range `DR001`–`DR099`) so
   tests assert on code + span, not on fragile prose.
5. Exists in all three languages with the same code and spans (charter
   rule 1). A diagnostic that is only in English is an incomplete feature.

---

## 6. Test strategy

### 6.1 Harness (to be built; does not exist yet)

- **Compile-fail tests:** one file per negative case, each annotated with
  expected diagnostic code and expected primary span line. The harness
  fails the test if compilation succeeds, if it fails with a different
  code, or if the span moves without the annotation being updated.
- **Compile-pass controls:** one file per positive case (§8); must compile
  *and* run to completion. These guard against the lazy failure mode of
  rejecting everything.
- **Snapshot diagnostics:** full diagnostic text snapshotted per language;
  changes require explicit snapshot update in review, so message quality
  cannot silently rot.
- **Differential corpus vs. rustc:** the same scenarios written in Rust;
  Pirbaba's accept/reject verdict must match rustc's on every case where
  the semantics are claimed identical (§10.2). Divergence must be either
  fixed or documented as an intentional language difference with owner
  sign-off — never left silent.
- **Runtime stress (secondary):** the positive controls that share state
  (`Arc<Mutex<…>>`, channels, atomics) run under many threads/iterations
  and, where the platform allows, a ThreadSanitizer-instrumented build.
  This catches codegen/lowering bugs the type checker cannot. It is a
  backstop, **not** the mechanism of the guarantee.
- **Fuzzing (later gate):** generate random safe programs mixing the §4
  types and thread APIs; any generated program that compiles *and* races
  under TSan is a P0 compiler bug. Listed for completeness; not required
  for the first acceptance gate.

### 6.2 Rules for writing the cases

- Each negative file contains exactly **one** race, so the expected
  diagnostic is unambiguous.
- Each negative case is paired with the nearest positive control that
  differs by the minimal fix (e.g. `Rc` → `Arc`), proving the rejection
  is about thread-safety and not about the surrounding code.
- No test may use `unsafe` except the §5.4 audit tests, which are labelled
  as such.
- Tests are written in all three language forms at least for the
  diagnostic-snapshot subset (same program, three keyword sets, same
  verdict and code).

---

## 7. Negative-case catalogue (must NOT compile)

IDs are stable; acceptance (§9) is stated in terms of these IDs.
"Expected" gives the trait and the innermost offending type the
diagnostic must name.

### 7.1 Moving non-`Send` values across threads

| ID | Scenario | Expected rejection |
|---|---|---|
| DR-N01 | Move `Rc<T>` into `thread::spawn` closure | `Rc<T>: !Send` |
| DR-N02 | Move a thread-affine OS handle (e.g. GUI/window handle type) into spawn | handle type `!Send` |
| DR-N03 | Send `Rc<T>` through a channel | payload `!Send` at `send` |
| DR-N04 | Move `*mut T` (raw pointer) into spawn without a wrapper | `*mut T: !Send` |
| DR-N05 | Closure captures `Rc<T>` by move; closure passed to spawn (no explicit argument) | capture makes closure `!Send`; span on capture |
| DR-N06 | Closure captures `&RefCell<T>`; passed to spawn | `&RefCell<T>: !Send` because `RefCell<T>: !Sync` |
| DR-N07 | Return a non-`Send` value from a spawned thread via join handle | return type `!Send` |
| DR-N08 | Store non-`Send` value in a thread-pool task / callback registry | task bound `Send` violated |
| DR-N09 | `Arc<Cell<T>>` sent to another thread | `Cell<T>: !Sync`, so `Arc<Cell<T>>: !Send`; diagnostic must explain the two-step chain |

### 7.2 Laundering through composition and generics

| ID | Scenario | Expected rejection |
|---|---|---|
| DR-N10 | User struct with one `Rc<T>` field among many `Send` fields, moved to spawn | struct `!Send`, field named |
| DR-N11 | Enum with one variant holding `RefCell<T>`, shared by `&` across threads | enum `!Sync`, variant named |
| DR-N12 | Tuple/array/`Vec<Rc<T>>` moved to spawn | container `!Send` via element |
| DR-N13 | Deeply nested: `Vec<Option<Box<Rc<T>>>>` to spawn | derivation walks full nesting |
| DR-N14 | `struct Wrap<T> { p: PhantomData<T> }` used to smuggle `Rc<T>` semantics | verdict per phantom rules; must match rustc |
| DR-N15 | Generic `fn ship<T>(v: T) { spawn(move \|\| use(v)) }` with no `T: Send` bound | error at definition of `ship` |
| DR-N16 | `Box<dyn Trait>` (no `+ Send`) moved to spawn; `Box<dyn Trait + Send>` shared by `&` | first `!Send`, second `!Sync` |
| DR-N17 | Immutable `static` of type `RefCell<T>` / `Cell<T>` accessed from threads | static requires `Sync` |
| DR-N18 | Mutable global (`static mut` equivalent) read/written in safe code | no such safe construct; error or requires `unsafe` |
| DR-N19 | `Arc<T>` where `T: Send` but `T: !Sync` (e.g. `Arc<RefCell<T>>`) cloned into spawn | `Arc<T>: !Send` because `T: !Sync` |
| DR-N20 | `MutexGuard` (or equivalent RAII guard) moved to another thread | guard `!Send` (per §11 decision) |

### 7.3 Sharing non-`Sync` values / aliasing

| ID | Scenario | Expected rejection |
|---|---|---|
| DR-N21 | `&Cell<T>` shared between two scoped threads, both mutate | `Cell<T>: !Sync` |
| DR-N22 | `&RefCell<T>` shared between scoped threads | `RefCell<T>: !Sync` |
| DR-N23 | Two `&mut T` to same value live in two threads (via any safe path) | borrow/aliasing error, race impossible |
| DR-N24 | `&T` where `T` contains interior unsync mutability nested in a struct field | struct `!Sync`, field named |
| DR-N25 | Scoped-thread borrow escapes the scope (stored in a global / returned) | lifetime error; join guarantee cannot be bypassed |
| DR-N26 | Unscoped `spawn` capturing a borrowed local by reference | `'static` bound violated; diagnostic suggests scoped spawn |
| DR-N27 | Channel receiver shared by `&` across threads when receiver is single-consumer by design | receiver `!Sync` |
| DR-N28 | Iterator/iterator-adapter holding `&RefCell<T>` sent to spawn | adapter `!Send` via captured reference |

### 7.4 Forgery and boundary violations

| ID | Scenario | Expected rejection |
|---|---|---|
| DR-N29 | Safe `impl Send for MyType {}` written by hand | auto traits cannot be safely implemented |
| DR-N30 | Struct wrapping `*mut T` with no `unsafe impl`, moved to spawn | wrapper `!Send` via raw-pointer field |
| DR-N31 | Transmute/cast-equivalent used to turn `Rc<T>` into `Arc<T>` in safe code | no such safe operation |
| DR-N32 | FFI callback registration passing a non-`Send` closure without `unsafe` | boundary requires `unsafe` |
| DR-N33 | Negative-impl opt-out removed/ignored via generic specialization trick | opt-out is absolute; no override path |
| DR-N34 | `unsafe impl Send` present but audit listing (§5.4) fails to report it | tooling test failure (not a compile error) |

---

## 8. Positive controls (must compile AND run correctly)

| ID | Scenario | Why it must pass |
|---|---|---|
| DR-P01 | Move owned `Vec<i64>`, `String`, plain struct of scalars into spawn | basic `Send` derivation |
| DR-P02 | `Arc<Mutex<T>>` cloned into many threads, counter increments exact | canonical shared-mutable pattern |
| DR-P03 | `Arc<RwLock<T>>` many readers, one writer | `Sync` via lock |
| DR-P04 | Atomics (`AtomicI64` etc.) shared by `&` across scoped threads | atomics are `Sync` |
| DR-P05 | Channel: send `Send` payloads, producer/consumer threads | payload bound satisfied |
| DR-P06 | Scoped threads borrowing `&[i64]` immutably, parallel sum | scoped borrow + `Sync` slice |
| DR-P07 | `Cell<T>`/`RefCell<T>`/`Rc<T>` used freely **within one thread** | single-thread types are not banned, only confined |
| DR-P08 | Generic container over `T: Send` moved to spawn; phantom-only generic per rules | bounds work, no over-rejection |
| DR-P09 | `Box<dyn Trait + Send>` moved to spawn; `+ Send + Sync` shared | trait-object bounds honoured |
| DR-P10 | Immutable `static` of `Sync` type; `OnceLock`-style lazy init | safe globals exist |
| DR-P11 | `Mutex<T>` where `T: Send` but `T: !Sync` (e.g. `Mutex<RefCell<T>>` is not needed; `Mutex<Rc<T>>` must still be rejected — pair with DR-N19) | lock makes `T` shareable iff `T: Send` |
| DR-P12 | Closure capturing only `Send` values / `Arc` clones | capture derivation, positive side |

Note DR-P11's pairing deliberately: `Mutex<T>: Sync` requires only
`T: Send`, so `Mutex<Cell<T>>` is fine, but `Mutex<Rc<T>>` is not,
because `Rc<T>` is not even `Send`. A checker that gets this pair wrong
in either direction fails acceptance.

---

## 9. Acceptance criteria

This slice is **done** only when all of the following are demonstrated on
a real build, with logs/artifacts, not asserted:

1. **All** DR-N01…DR-N34 compile-fail (or tooling-fail for DR-N34) with
   the expected diagnostic code, trait, innermost type, and primary span.
2. **All** DR-P01…DR-P12 compile and run with correct results, including
   exact counter values under contention (no lost updates) over repeated
   runs.
3. Diagnostic snapshots exist and pass in **all three languages** for at
   least the DR-N01, DR-N06, DR-N09, DR-N15, DR-N21 subset (the cases
   whose messages carry the derivation-chain burden).
4. Differential corpus vs. rustc: verdict parity on every §7/§8 scenario,
   or a written, owner-approved divergence note per mismatch.
5. The `unsafe impl Send/Sync` audit listing enumerates every such impl
   in a test program containing several, with file/line.
6. Runtime stress of DR-P02…P06 under a race detector (TSan or platform
   equivalent) reports **zero** races; any report is a compiler bug
   blocking acceptance, not a test tweak.
7. No safe-code path around the checker is known: DR-N29…DR-N33 pass, and
   a reviewer has specifically tried at least one novel laundering path
   not in the catalogue and recorded the attempt and outcome.
8. Compile-time cost of the checking is measured and reported (§10.3);
   runtime cost is zero by construction (marker traits, no emitted code)
   and confirmed by inspecting generated code for a DR-P02 binary —
   no `Send`/`Sync` runtime artefacts.

Until then the honest status line for any report is:
**"Data-race prevention: specified, not implemented, not verified."**

---

## 10. Criteria vs. C / Rust / Go (charter axes)

### 10.1 Safety axis — Rust is the bar, C and Go are not

| | C | Go | Rust | Pirbaba target |
|---|---|---|---|---|
| Race in ordinary code | Possible; UB | Possible; undefined-ish results | Impossible in safe code | Impossible in safe code |
| When caught | Runtime, if TSan used and path executed | Runtime, if `-race` used and path executed | Compile time, all paths | Compile time, all paths |
| Escape hatch | n/a (no protection) | n/a | `unsafe` | `unsafe`, explicit + auditable |
| This slice's verdict rule | — | — | Reference semantics | Match rustc verdicts (§9.4) |

Beating C/Go here is automatic if the design is implemented; it is not
the achievement. **Matching Rust** is the achievement, and it is binary:
one safe program that races and the claim is false.

### 10.2 Correctness criterion

Accept/reject parity with rustc on the §7/§8 corpus (§6.1, §9.4). Any
intentional divergence (e.g. a different guard-`Send` decision, §11)
must be documented with rationale before acceptance, not discovered after.

### 10.3 Speed axes — "fast as C", "compile fast as Go"

- **Runtime:** `Send`/`Sync` are compile-time markers; they must emit no
  code, no branches, no refcount changes. The synchronization primitives
  themselves (`Mutex`, atomics, channels) are benchmarked in their own
  slice against C/pthreads and Rust equivalents; this slice only forbids
  the *checking* from costing anything at runtime (§9.8).
- **Compile time:** auto-trait derivation must be memoized per type, not
  re-walked per use site, so checking stays near-linear in program size.
  Acceptance requires a measured number: compile the §8 corpus plus a
  large generated program with many generic containers, report wall time
  with checking on vs. off (feature-flagged during development), and
  compare total compile time against Go on an equivalent program per the
  charter. No number, no claim.
- **No runtime detector tax:** unlike Go's `-race` (~5–10× slowdown,
  memory blow-up) or C+TSan, Pirbaba's guarantee must hold in the normal
  optimized build with zero instrumentation.

---

## 11. Open questions / decisions needed before implementation

1. **Trilingual names** for `Send`, `Sync`, `thread::spawn`, `Arc`, `Rc`,
   `Cell`, `RefCell`, `Mutex`, and every diagnostic — blocking, charter
   rule 1. Who decides, and are Rust's English spellings kept as the
   English forms?
2. **Guard semantics:** is `MutexGuard: !Send` (Rust's choice, due to
   some OS mutexes requiring same-thread unlock)? DR-N20 assumes yes;
   confirm or document divergence.
3. **Scoped threads** in v1 of the thread API, or `'static`-only spawn
   first? DR-N25/N26/P06 depend on the answer.
4. **Async:** does Pirbaba have `async` at all in this era? If yes,
   `Future: Send` negative cases (holding `Rc`/`RefCell` borrow across
   `.await`, guard across `.await`) become a follow-up catalogue DR-Axx.
5. **Negative-impl syntax** for user opt-out (`impl !Send for X` vs. a
   marker field type) and whether opt-out is stable/public or std-only.
6. **FFI thread callbacks:** exact `unsafe` surface for registering
   closures with foreign threads (DR-N32 needs a concrete API to test).
7. **Panic/unwind across threads:** a panicking thread holding a
   `Mutex` — poison semantics (Rust) or not? Affects DR-P02 expectations
   under panic tests; not a race, but adjacent and must not be improvised.
8. **Diagnostic code allocation:** confirm `DR001`–`DR099` range and the
   annotation format for compile-fail tests.

---

## 12. Implementation sketch (order of work, when authorized)

Not authorized by this document; recorded so the slice is buildable:

1. Marker traits + negative impls for std types (§4 table) in the type
   checker; derivation with memoization (§5.1, §10.3).
2. Bounds on thread/channel/`Arc`/static APIs (§5.3); generic-bound
   checking at definition sites (§5.2).
3. Compile-fail + compile-pass harness (§6.1) **before** the catalogue is
   declared passing — tests first, per workspace law.
4. Diagnostics with derivation chains and codes (§5.5); snapshots ×3
   languages.
5. Differential corpus vs. rustc; divergence log.
6. Stress + TSan runs; compile-time measurement; audit-listing tool.
7. Only then: update this file's status header with the evidence links.
   The header stays "UNIMPLEMENTED" until step 7 is real.

---

## 13. Honest status

- Implemented: **nothing** in this slice.
- Verified: **nothing**. No test above has been run, because there is no
  checker and no harness to run it with.
- This document's value is that the negative cases, diagnostics bar, and
  acceptance gates are pinned down *before* implementation, so a future
  implementation cannot quietly redefine "data-race prevention" to
  whatever it happened to build.
