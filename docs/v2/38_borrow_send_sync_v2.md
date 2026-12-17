# Pirbaba v2 — 38: `Send` / `Sync`, Data-Race Freedom, Thread-Spawn Safety, Atomics & Mutex Typing

| Field | Value |
|---|---|
| Slice | 38 / 100 (RESTART v2) |
| Status | **SPEC / DESIGN ONLY — UNIMPLEMENTED** |
| Repo state at writing | `~/workspace/pirba` contains only `CHARTER.md`, `README.md`, empty `asm/ bench/ docs/ tests/` skeletons and `.git`. No compiler, stdlib, runtime, or test harness exists in this tree to implement or verify any claim in this document. |
| Scope of this file | Design, proposed surface syntax, typing rules, diagnostics, test plan, and acceptance criteria. Nothing here is shipped, wired, counted, or proven. |
| Depends on (also unimplemented unless separately proven) | Ownership/borrow checker, lifetimes, traits + auto-traits, generics, closures, `unsafe`, FFI boundary, stdlib threading/atomics, codegen with a defined memory model |
| Non-goals | Deadlock freedom, livelock/starvation freedom, scheduling fairness, async executor design, distributed consensus, lock-free algorithm verification |

> **Honesty rule for this slice:** every `MUST` below is a requirement on a future implementation, not a description of present behaviour. No test in §12 has been run, because there is nothing to run it against. Acceptance (§13) is therefore **NOT MET** until each gate is demonstrated on the exact commit claimed, by the proof method the project charter assigns to Pirbaba.

---

## 1. Purpose

Pirbaba should make **data races unrepresentable in safe code** — not merely detectable after the fact — while keeping ordinary concurrent programs (spawn a thread, share a counter, guard state with a mutex, pass messages over a channel) short enough that users do not reach for `unsafe` to get work done.

Three questions this slice answers, in the type system, at compile time:

1. **May this value move to another thread?** — `Send`
2. **May references to this value be shared between threads?** — `Sync`
3. **When shared mutable state is genuinely needed, which typed primitives make it sound?** — atomics, `Mutex<T>` / `RwLock<T>`, channels, and (narrowly) `unsafe` synchronization cells.

Everything else — performance, ergonomics, trilingual naming (§11) — is subordinate to not lying about (1)–(3).

---

## 2. Definitions

### 2.1 Data race (the thing being excluded)

A **data race** is two accesses to the same memory location, from different threads, where:

- at least one access is a write (including read-modify-write and non-atomic increment),
- at least one access is non-atomic, and
- the accesses are not ordered by a **happens-before** relation (§2.3).

A program containing a data race has **undefined behaviour (UB)** in Pirbaba's abstract machine: the compiler and hardware may reorder, tear, invent, or elide accesses. This is deliberately the C11/C++11/Rust definition, so that Pirbaba can lower to LLVM / C11 atomics / native instructions without inventing a weaker, incompatible model.

Explicitly **not** data races (may still be bugs):

- **Race conditions** in the colloquial sense: check-then-act, TOCTOU, lost updates via *atomic* operations, ordering surprises between correctly synchronized operations. Types do not solve logic.
- **Deadlock / livelock / starvation:** two mutexes taken in opposite orders is safe (no UB), merely stuck. §9.4 offers lint-level help only.
- Concurrent **reads** of immutable data, and concurrent atomic accesses with any ordering, are defined behaviour.

### 2.2 `Send` and `Sync`

```text
T: Send   ⟺  ownership of a T may be transferred to another thread.
T: Sync   ⟺  &T may be shared between threads
          ⟺  &T: Send        (definitional equivalence, as in Rust)
```

Consequences that must hold by construction, not convention:

- `T: Sync` does **not** imply `T: Send`, nor vice versa. Canonical counterexamples the checker must reproduce:
  - `MutexGuard<'a, T>`: `Send` iff `T: Send` is *not* sufficient on some platforms (unlocking from a different thread is UB with POSIX mutexes) → `MutexGuard: !Send`, `MutexGuard: Sync` iff `T: Sync` (proposed; see §9.2).
  - A reference-counted pointer with atomic counts (`Arc<T>`): `Send + Sync` iff `T: Send + Sync`.
  - A single-threaded refcount (`Rc<T>`): neither `Send` nor `Sync`, because cloning/dropping `&Rc<T>` mutates a non-atomic count.
  - `Cell<T>` / `RefCell<T>` (single-thread interior mutability): `Send` iff `T: Send`; **never** `Sync`, because `&Cell<T>` permits unsynchronized writes.
- `&mut T: Send` iff `T: Send`; `&mut T: Sync` iff `T: Sync` — exclusivity of `&mut` is what makes the first sound, and it must be the borrow checker, not `Send`, that guarantees no aliasing `&mut` exists concurrently.
- Raw pointers `*const T` / `*mut T`: **neither** `Send` nor `Sync` automatically (§7.3). Dereferencing them is `unsafe` regardless.

### 2.3 Happens-before

The implementation must define, and the docs must teach, exactly these synchronization edges (initial set; additions require a spec amendment, not a stdlib addition):

1. Program order within a thread.
2. Thread spawn: everything before `spawn(f)` happens-before `f` starts.
3. Thread join: everything the joined thread did happens-before `join()` returns.
4. Mutex unlock → subsequent successful lock of the *same* mutex.
5. Atomic release-store / release-RMW → acquire-load / acquire-RMW that reads from it (and the C11 release-sequence rules, adopted wholesale; see §8.1).
6. Channel send → corresponding receive; channel close → receive observing closure.
7. `Once` / `OnceLock` initialization completion → any thread observing the initialized value.
8. Scoped-thread scope exit (§6.2) joins all scoped threads, hence edge (3) for each.

No other edge may be assumed by safe code. In particular: `sleep`, timing, "the other thread is probably done", volatile-style accesses, and plain (non-atomic) flags create **no** happens-before edge and must not be presented in docs or examples as synchronization.

---

## 3. Design principles

1. **Auto-traits, opt-out, not opt-in.** `Send`/`Sync` are derived structurally (§5). Requiring users to annotate every struct would guarantee they annotate wrongly or not at all. The burden of proof sits on the rare type that must *withhold* thread-safety, and on `unsafe impl` that *asserts* it.
2. **Safe code cannot race; `unsafe` code must say why it cannot.** Every `unsafe impl Send/Sync`, every `unsafe` cell, and every FFI thread-affinity claim carries a written safety argument (§10). The compiler cannot check the argument; review and tests must.
3. **No silent weakening.** There is no flag, attribute, or "beginner mode" that turns data-race checking off in safe code. A teaching mode may improve diagnostics; it may not change soundness.
4. **Match the hardware / LLVM memory model.** Pirbaba adopts the C11 atomics model (§8) rather than inventing orderings. Novelty here buys incompatibility with every backend, sanitizer, and FFI neighbour.
5. **Ergonomics are a soundness feature.** If sharing a counter needs five lines of ceremony, users will share a raw pointer instead. Scoped threads (§6.2), `Arc<Mutex<T>>` sugar-free but short names, and closure capture inference exist to keep the safe path the shortest path.
6. **Diagnostics teach.** A `Send` failure must name the offending field/capture and the chain of types that carried it (§10.2), in plain language first, jargon second — consistent with Pirbaba's learnability goal. "Type `X` is not `Send`" alone is a failed diagnostic.

---

## 4. Proposed surface syntax (illustrative, not implemented)

Syntax below is a **proposal to be reconciled with the core grammar slice**; names are placeholders where the grammar is undecided. Semantics in §5–§9 are normative even if spelling changes.

```pirbaba
// Ordinary struct: Send/Sync derived from fields. No annotation.
struct Counter { value: AtomicI64 }          // Send + Sync, automatically

// Withholding: a marker field that is neither Send nor Sync.
struct ThreadLocalCache {
    entries: HashMap<String, String>,
    _not_send: PhantomNotSend,               // proposed std marker, §5.4
}

// Asserting (unsafe, requires safety comment, §10.1):
// SAFETY: handle is an OS socket; the OS permits use from any thread,
// and all methods take &self with internal synchronization in the kernel.
unsafe impl Send for Socket {}
unsafe impl Sync for Socket {}

// Explicit negative impl (stable, safe): stronger than a marker field
// because it also blocks downstream unsafe-free re-derivation.
impl !Send for ThreadLocalCache {}
impl !Sync for ThreadLocalCache {}
```

Thread creation (proposed std API, §6):

```pirbaba
let handle = thread::spawn(move || compute(input));   // detached-capable, 'static
let answer = handle.join()?;                          // Result<T, PanicPayload>

thread::scope(|s| {
    let a = s.spawn(|| read(&shared));                // may borrow stack data
    let b = s.spawn(|| read(&shared));
    combine(a.join(), b.join())
});                                                   // all joined here, always
```

---

## 5. Derivation rules for `Send` / `Sync`

### 5.1 Structural derivation

For a user-defined `struct`/`enum`/`union` (safe unions only; untagged unions are `unsafe` territory):

```text
T: Send  iff  every field type F of T satisfies F: Send
T: Sync  iff  every field type F of T satisfies F: Sync
```

- Generic parameters: `struct Wrap<T> { inner: T }` is `Send` iff `T: Send`, `Sync` iff `T: Sync`. The derivation is conditional and must be computed per instantiation, never assumed from the declaration alone.
- Phantom fields count: `PhantomData<T>` is `Send`/`Sync` iff `T` is. This is the sanctioned way to make a raw-pointer wrapper inherit the right variance and thread-safety (§7.3).
- Function pointers `fn(...) -> ...`: always `Send + Sync` (they capture nothing). Closures: §5.3.
- Tuples, arrays `[T; N]`, slices `[T]`: component-wise, as structs.
- References: `&T: Send` iff `T: Sync`; `&T: Sync` iff `T: Sync`; `&mut T: Send` iff `T: Send`; `&mut T: Sync` iff `T: Sync`.
- Never type `!`, unit `()`, all primitive numeric/bool/char types: `Send + Sync`.
- Trait objects: `dyn Trait` is `Send`/`Sync` **only if declared** (`dyn Trait + Send`, `dyn Trait + Send + Sync`). Undeclared means neither — the vtable cannot prove what the concrete type was. This must be a common, well-diagnosed error, not a surprise.

### 5.2 Negative impls and coherence

- `impl !Send for T` / `impl !Sync for T` (explicit opt-out) must be permitted for types defined in the current crate/module, must conflict with any positive manual impl, and must be **final**: no downstream crate may override it, including via `unsafe impl` on a foreign type (orphan rules apply to auto-traits with full force).
- A type with a negative impl poisons containers structurally per §5.1 — that is the point.
- Overlapping/blanket manual impls of `Send`/`Sync` for generic types are forbidden except in std for std types, under the same coherence rules as other traits. `unsafe impl<T> Send for MyBox<T>` without a `T: Send` bound must be rejected or, if the language ever permits it, gated behind the §10.1 safety-comment lint and a dedicated review — default: **reject**.

### 5.3 Closures and captures

- A closure is `Send` iff every captured variable's type (as captured: by value, by `&`, or by `&mut`) is `Send`; `Sync` iff every capture is `Sync`. Capture precision matters: capturing `&rc` where `Rc<T>: !Sync` makes the closure `!Send` even if the closure body only reads a field — unless disjoint-capture analysis (capture only `rc.field`, if that field is `Sync`) is implemented. Disjoint capture is **proposed, not required for v2 acceptance**, and must not be half-implemented: either the analysis is sound and tested, or captures are whole-variable.
- `move` closures capture by value; non-`move` closures capture by the least mode the body needs. Spawn APIs (§6) will typically force `move` or scoped borrowing; the diagnostic when a non-`move` closure escapes must say so plainly.

### 5.4 Marker types (proposed std)

| Marker | `Send` | `Sync` | Use |
|---|---|---|---|
| `PhantomData<T>` | iff `T` | iff `T` | variance + thread-safety inheritance |
| `PhantomNotSend` (name TBD) | ✗ | ✓ | thread-affine handle that may be shared by reference |
| `PhantomNotSync` (name TBD) | ✓ | ✗ | movable but not shareable (e.g. `Cell`-like) |
| `PhantomNotSendSync` (name TBD) | ✗ | ✗ | fully thread-bound (e.g. GUI handle, `Rc`-like) |

Markers are zero-sized, have no runtime cost, and exist so opting out never requires abusing a real field (e.g. embedding an `Rc<()>` just for its auto-trait effect — a known Rust wart Pirbaba should not copy).

### 5.5 What derivation must never do

- Never derive `Send`/`Sync` across an `unsafe` abstraction boundary automatically: a struct wrapping `*mut T` plus a length is **not** thereby `Send`; the author asserts it via `unsafe impl` with a safety argument, or adds `PhantomData<T>` and lets §5.1 decide. (Raw pointers themselves: §7.3.)
- Never special-case std types in the checker. `Mutex<T>`, `Arc<T>`, atomics etc. get their properties from the same rules + explicit impls in std, so user types can reach parity.
- Never let `#[derive(...)]`-style macros, FFI declarations, or generated code mint `Send`/`Sync` without going through §5.1/§10.1.

---

## 6. Thread-spawn safety

### 6.1 Detached spawn

```pirbaba
fn spawn<F, T>(f: F) -> JoinHandle<T>
where F: FnOnce() -> T + Send + 'static,
      T: Send + 'static;
```

- `'static` (no borrowed stack data) is required because the spawned thread may outlive the spawner. This is the single most common beginner error; the diagnostic must offer scoped threads (§6.2) as the fix when the closure borrows locals, not merely report a lifetime failure.
- `F: Send` is what makes capture-checking (§5.3) bite at the spawn site. There must be **no** spawn variant that accepts `!Send` closures in safe code, including "spawn on current thread", thread-pool submission, and async task spawning (future slice: a future is `Send` iff its captured state across `.await` points is `Send`; executor `spawn` requires it, `spawn_local` must be visibly named and thread-bound).
- `JoinHandle<T>`: `Send` iff `T: Send`; `Sync` iff `T: Sync` is *not* automatically sound if `join(&self)` exists — joining consumes (`join(self)`), so `&JoinHandle` offers only non-consuming queries. Proposed: `JoinHandle<T>: Send` iff `T: Send`; `Sync` unconditionally only if every `&self` method is internally synchronized; otherwise iff `T: Sync`. Decide in std design; test either way (§12).
- Dropping a `JoinHandle` detaches: the thread keeps running, its result is discarded, its panic is unobserved. This must be documented at the type, and a lint (`#[must_use]` on `JoinHandle`) should nudge toward joining. Detach-on-drop is *safe* (no UB) precisely because of the `'static + Send` bounds — state that reasoning in the docs.
- Panic in a spawned thread: caught at the thread boundary, delivered as `Err(PanicPayload)` from `join`. `PanicPayload` must be `Send` (it crosses threads by construction) — restrict payload types accordingly (`Box<dyn Any + Send>` equivalent). A panic must never unwind across an FFI frame or into another thread's stack.

### 6.2 Scoped threads (required, not optional)

```pirbaba
fn scope<'env, F, T>(f: F) -> T
where F: FnOnce(&Scope<'env>) -> T;
// Scope::spawn<F, T>(&self, f: F) -> ScopedJoinHandle<'env, T>
// where F: FnOnce() -> T + Send + 'env, T: Send + 'env
```

- Scoped threads may borrow stack data (`'env`) because `scope` **guarantees** joining every spawned thread before returning — including on panic/unwind of the scope body (join remaining threads, then resume unwinding; a scoped thread's own panic propagates at its `join` or at scope exit if unjoined, never silently).
- This guarantee is a soundness load-bearing wall: if scope exit can return while a scoped thread still runs (early return path, panic path, `process::exit` aside), borrowed data dangles. Implementation must be structured so the join-all step is unskippable (destructor/`defer` discipline), and §12 includes a panic-path test.
- Scoped spawn is the **recommended default** in docs and examples; detached spawn is for genuinely independent work. This ordering matters for learnability: most beginner programs want "do these in parallel, then continue", which is exactly scope.

### 6.3 Thread identity, affinity, and naming

- `ThreadId`: opaque, `Send + Sync + Copy`, never reused within a process run (or reuse is documented and comparisons are only meaningful while the thread lives). No safe API may forge a `ThreadId`.
- Thread-affine resources (GUI handles, some OS objects, `Rc`, `RefCell` guards) are modelled by `!Send` (§5.4), not by runtime thread-id checks. Runtime checks are a fallback for FFI types whose affinity is dynamic; when used, they must panic/fail loudly on wrong-thread use, never proceed.
- Thread names: settable at spawn via a builder; names are diagnostics only, carry no semantics, and must not be load-bearing for correctness in any std API.

### 6.4 Stack size and spawn failure

- Builder API for stack size and name; spawn failure (OS refusal) is a recoverable `io::Error`-style result in the `try_spawn` variant, and a panic with a clear message in the infallible-looking `spawn`. Neither may silently run the closure on the current thread as a fallback — that would break `Send`-based reasoning invisibly (thread-local state, affinity) while looking like success.

---

## 7. Interior mutability and unsafe cells

### 7.1 The safe spectrum

| Type | `Send` | `Sync` | Mechanism |
|---|---|---|---|
| `Cell<T>` | iff `T: Send` | ✗ | copy-in/copy-out, single thread |
| `RefCell<T>` | iff `T: Send` | ✗ | runtime borrow flag, single thread; double-borrow panics |
| `Atomic*` (§8) | ✓ | ✓ | hardware atomicity |
| `Mutex<T>` / `RwLock<T>` (§9) | iff `T: Send` | iff `T: Send` | lock; note `T: Send` (not `Sync`) suffices — the lock manufactures exclusivity |
| `OnceLock<T>` / `LazyLock<T>` | iff `T: Send + Sync` (proposed) | iff `T: Send + Sync` | one-time init, then shared `&T` |
| Channel endpoints (§9.5) | per §9.5 | per §9.5 | message passing |

The `Mutex<T>: Sync iff T: Send` row is the conceptual heart of the design and must be taught explicitly: sharing `&Mutex<T>` lets another thread obtain `&mut T`, so `T` must be safe to *move* between threads, but need not itself be shareable.

### 7.2 `UnsafeCell<T>` — the one primitive

- `UnsafeCell<T>` is the **only** type through which `&T` may legally be mutated. It is `Send` iff `T: Send`, and **not** `Sync` automatically; synchronization primitives built on it assert `Sync` via `unsafe impl` with their safety argument (§10.1).
- Compiler optimizations must respect `UnsafeCell`: no caching/reordering assumptions across it that would invalidate §2.3 edges. This is a codegen requirement, listed in acceptance (§13), not a stdlib hope.
- User-facing "sync cell" types in std (if any beyond §7.1) must be built on `UnsafeCell` + a named synchronization mechanism. A bare `SyncUnsafeCell`-style escape hatch, if provided at all, is `unsafe` to construct/use and documented as "you are now writing the proof yourself".

### 7.3 Raw pointers and FFI

- `*const T` / `*mut T`: `!Send + !Sync` by default (stricter than Rust, deliberately: most raw pointers in beginner and FFI code are not proven thread-safe, and wrapping in a struct with an explicit `unsafe impl` forces the §10.1 argument to exist). **Open decision** (§14): confirm this stricter default against ergonomics in FFI-heavy code; whichever way it lands, it must be one rule, documented, and tested — not per-type improvisation.
- FFI: an `extern` function's thread-safety is the declarer's assertion. Calling a non-thread-safe C function concurrently from safe Pirbaba code must require the caller to have asserted `Sync`-ness somewhere `unsafe`. Callback registration (C calls back on its own thread) requires the callback closure to be `Send + Sync + 'static` at registration, checked then — not discovered when C fires it.
- C types imported via binding generation default to `!Send + !Sync` until a human asserts otherwise per type. Generated bindings must never blanket-assert.

---

## 8. Atomics typing

### 8.1 Memory model adoption

Pirbaba adopts the **C11 memory model** (as exposed by LLVM atomics) for atomic operations, including release sequences and the modification-order rules. Rationale: backend compatibility, FFI interop with C11/C++11/Rust atomics on shared memory, and existing sanitizer/model-checker support. Any future deviation requires a written model, a proof or model-checking story, and a migration note — it is not a stdlib tweak.

### 8.2 Types

Proposed initial set (all `Send + Sync` unconditionally; contents are plain data):

```text
AtomicBool
AtomicI8/I16/I32/I64/Isize, AtomicU8/U16/U32/U64/Usize
AtomicPtr<T>                      // T is a pointee marker; see §8.5
AtomicF32/AtomicF64               // only if backend guarantees lock-free or
                                  // std documents fallback; otherwise omit
                                  // rather than fake it (open decision, §14)
```

- No generic `Atomic<T>` for arbitrary `T` in v2. Arbitrary-`T` atomics invite torn/non-lock-free surprises and ABA bugs; the fixed-width set plus `Mutex<T>` covers honest needs. (A future `Atomic<T: bytemuck-like>` is out of scope here.)
- Every atomic type exposes `is_lock_free()` as a compile-time-known constant per target, and docs state the guarantee per type/target. If an atomic is not lock-free on a target, its fallback must still be data-race-free (internal lock) and must not be usable in signal-handler / lock-free-algorithm contexts under false pretences — document, don't hide.
- Atomics are **not** `Copy`/`Clone` implicitly (copying would be a non-atomic read in disguise); explicit `load` is the read. `Debug` formatting performs a load and says so.
- Alignment: atomic types carry the alignment their instructions require; placing them in packed structs must be rejected or handled without silently emitting non-atomic accesses.

### 8.3 Operations and orderings

```pirbaba
enum Ordering { Relaxed, Acquire, Release, AcqRel, SeqCst }  // names TBD
```

- Operations: `load`, `store`, `swap`, `compare_exchange`, `compare_exchange_weak`, `fetch_add/sub/and/or/xor/nand`, `fetch_max/min` (integers), `fetch_update` (closure-based CAS loop helper). Each takes an explicit `Ordering`; **no default ordering** — a default would be either a performance trap (`SeqCst` everywhere) or a soundness trap (`Relaxed` everywhere), and explicitness teaches the model.
- Ordering validity is checked: `load(Release)`, `store(Acquire)`, `compare_exchange` with failure ordering stronger than success or `Release`/`AcqRel` failure ordering, etc., are **compile-time errors where the ordering is a literal/const**, and panics (debug and release) otherwise. Silently "upgrading" an invalid ordering hides bugs; silently downgrading breaks proofs.
- `SeqCst` exists, is correct, and is documented as the choice when unsure — with its cost stated honestly. Docs must include the canonical examples: relaxed counter (correct), release/acquire flag publishing data (correct), relaxed flag publishing data (**data race, shown as a rejected-by-reasoning example**, since the compiler cannot reject it — atomics are where safe code can still write logic-level races, §2.1).
- Fences: `fence(ordering)` and `compiler_fence(ordering)` exposed for the rare algorithm that needs them, with documentation that reaching for a fence usually means the atomic operations should carry the ordering instead.
- **No volatile-as-atomic.** If a `volatile` facility exists for MMIO, it is a separate, `unsafe`, non-synchronizing mechanism and docs must state it creates no happens-before edge (§2.3). Conflating the two is a known C-era injury Pirbaba must not re-inflict.

### 8.4 What atomics do not guarantee

- Atomicity is per-operation, not per-algorithm: `fetch_add` is atomic; `load` then `store(load()+1)` is a lost-update bug the types will not catch. `fetch_update`/CAS examples must make this concrete.
- No fairness, no bounded waiting, no priority inheritance. Spin loops on atomics must use a documented `spin_loop_hint`/backoff and a warning about burning CPU / starving the lock-holder on single-core or oversubscribed systems.

### 8.5 `AtomicPtr<T>`

- Stores `*mut T`; `load`/`store`/CAS with orderings as above. Dereferencing the loaded pointer is `unsafe` and requires the caller to prove lifetime + aliasing + synchronization — the atomicity of the pointer does not make the pointee safe.
- ABA hazard documented with an example; hazard pointers / epoch reclamation are future std work, explicitly **not** promised by this slice.

---

## 9. Mutex / RwLock / channels typing

### 9.1 `Mutex<T>`

```pirbaba
struct Mutex<T> { /* UnsafeCell<T> + OS/futex lock state */ }
impl<T> Mutex<T> {
    fn new(value: T) -> Mutex<T>;
    fn lock(&self) -> LockResult<MutexGuard<'_, T>>;       // blocking
    fn try_lock(&self) -> TryLockResult<MutexGuard<'_, T>>; // non-blocking
    fn into_inner(self) -> LockResult<T>;                   // T: (no bound needed)
    fn get_mut(&mut self) -> LockResult<&mut T>;            // exclusive: no locking
}
```

- `Mutex<T>: Send` iff `T: Send`; `Mutex<T>: Sync` iff `T: Send` (§7.1 — the asymmetry is intentional and must be tested, §12).
- `lock(&self)` taking `&self` (not `&mut self`) is the whole design: shared reference in, exclusive guard out. The guard dereferences to `T` (`Deref`/`DerefMut`), and dropping the guard unlocks — RAII, no manual unlock call to forget, including on panic/unwind.
- Re-entrancy: `Mutex` is **not** re-entrant; locking twice on one thread deadlocks (documented, with `try_lock` and restructuring as the remedies). A separate `ReentrantMutex<T>` may exist only if its `Sync` story is sound (`T: Sync`-flavoured, since the same thread re-entering gets `&T` aliasing) — proposed as future work, not v2-required, precisely because its typing is subtle.

### 9.2 `MutexGuard<'a, T>`

- `!Send` (unlock must happen on the locking thread for POSIX-backed mutexes; even where the backend permits cross-thread unlock, `!Send` is the portable, conservative rule — revisit only with per-platform proof).
- `Sync` iff `T: Sync` (sharing `&MutexGuard` shares `&T`).
- Guard must not outlive the mutex (lifetime `'a`), must not be `Clone`/`Copy`, and forgetting it (`mem::forget`) must be safe-but-deadlocking, never UB. `mem::forget` on any synchronization guard in std is a documented footgun, not a soundness hole — verify per type.

### 9.3 Poisoning — decision required

Two coherent designs; this slice **recommends (A)** and requires the choice to be made explicitly, not inherited by accident:

- **(A) No poisoning (recommended):** if a thread panics while holding the lock, the guard drops during unwinding, the mutex unlocks, and the next locker proceeds. Rationale: poisoning's "the data may be inconsistent" signal is real but, in practice, most code `unwrap()`s it away, converting a recoverable inconsistency into a cascade of panics; languages that omit poisoning (Go, C++ `std::mutex`) accept the logic risk. Docs must then teach: invariants broken mid-panic are the program's problem; keep critical sections panic-free or restore invariants before unwinding.
- **(B) Poisoning (Rust-style):** `lock()` returns `Result<Guard, PoisonError<Guard>>`; caller decides. More honest about inconsistency, more ceremony on every lock.

Whichever is chosen: `into_inner`/`get_mut` semantics, `try_lock` error taxonomy (`WouldBlock` vs `Poisoned`), and panic-during-`Drop`-of-`T` behaviour must be specified and tested together. **Open decision** (§14) — acceptance (§13) requires the decision recorded, not a particular answer.

### 9.4 `RwLock<T>`, deadlock help, fairness

- `RwLock<T>: Send + Sync` iff `T: Send + Sync` (readers share `&T`, so `T: Sync` is additionally required — contrast §9.1).
- `RwLockReadGuard`: `Send` iff `T: Sync` is insufficient on all platforms → proposed `!Send` for portability, `Sync` iff `T: Sync`. `RwLockWriteGuard`: `!Send`, `Sync` iff `T: Sync`. (Same conservative pattern as §9.2; relax only with proof.)
- Writer starvation / reader preference: implementation-defined but **documented per platform**; no fairness guarantee is promised. Upgrading a read guard to write guard is not provided (deadlock-prone); downgrade (write → read) may be provided if atomic.
- Deadlock: not prevented by types (§2.1). Mitigations in scope: documentation of lock-ordering discipline, `try_lock` timeouts where the OS supports them, and a **debug-mode lock-order checker** (proposed lint/runtime aid: record acquisition order graph per thread, warn on inversion) that is explicitly best-effort and off the soundness path. It must never be marketed as deadlock freedom.

### 9.5 Channels

Message passing is the other half of the concurrency story and must be typed as strictly as shared memory:

```pirbaba
// Multi-producer, single-consumer (initial std offering)
fn channel<T>() -> (Sender<T>, Receiver<T>) where T: Send;
```

- `T: Send` bound on the channel: sending *is* transferring ownership to another thread. A channel of `Rc<T>` must fail to compile, with the §10.2 diagnostic.
- `Sender<T>: Send + Sync` iff `T: Send` (cloneable for multi-producer); `Receiver<T>: Send` iff `T: Send`, `!Sync` for MPSC (single consumer is a type-level fact, not a runtime check). If MPMC is added later, its receiver `Sync` story and fairness must be specified then.
- Bounded vs unbounded: bounded channel `send` blocks when full (backpressure is a feature; document it), `try_send` reports `Full`. Unbounded `send` never blocks but can exhaust memory — docs say so. Closure semantics: all senders dropped ⇒ receiver drains then observes closure; receiver dropped ⇒ `send` returns the value back in an error (never silently discards a `T` that may need dropping on a specific thread — note `T`'s `Drop` then runs on the sender's thread, which is sound iff `T: Send`, already required).
- Channels create happens-before edges (§2.3.6); a value sent after writing plain data, received before reading it, is race-free — this example belongs in the teaching docs as the friendly face of §2.3.

### 9.6 `Once` / `OnceLock<T>` / thread-locals

- `Once::call_once(f)`: `f` runs exactly once across threads; concurrent callers block; panic in `f` poisons the `Once` (documented; retry semantics explicitly chosen). Happens-before per §2.3.7.
- `OnceLock<T>`: `Send + Sync` iff `T: Send + Sync`; `get_or_init` closure may run on any calling thread, so it must be `FnOnce() -> T` with captures `Send` as required by the call site — no hidden thread creation.
- Thread-local storage: `thread_local!`-style API (name TBD). Values are per-thread, need not be `Send`/`Sync`, are destroyed at thread exit in reverse initialization order (or documented order), and accessing a destroyed TLS value during another TLS destructor is a defined panic/error, never UB. TLS is the sanctioned home for `!Send` state that each thread needs its own copy of.

---

## 10. `unsafe` obligations and diagnostics

### 10.1 The safety-comment rule

Every occurrence of the following must carry an adjacent `// SAFETY:` comment stating the invariant and why it holds, enforced by lint (missing comment = warning, escalating to error in std and in `--deny` builds):

- `unsafe impl Send` / `unsafe impl Sync`
- construction/use of `UnsafeCell`-based synchronization primitives
- `unsafe` FFI declarations asserting thread-safety, and callback registrations (§7.3)
- any `unsafe` block whose correctness depends on cross-thread reasoning

A comment that restates the code ("SAFETY: this is Send because it is safe") fails review. The comment must name: what threads can touch what, what synchronizes them, and what would break it. This is a social/engineering control, and the docs must say so — the compiler checks presence, humans check truth.

### 10.2 Diagnostic requirements

A `Send`/`Sync` rejection must include, at minimum:

1. The bound that failed and where it was required (spawn site, channel creation, `Arc::new`, etc.), with source spans for both.
2. The **chain**: `Closure captures Rc<Config> → Rc<Config>: !Send because its count is non-atomic → therefore closure: !Send → therefore spawn rejected`. Field-level: name the struct field path (`Outer.inner.cache: RefCell<…>`), not just the outermost type.
3. A suggested fix where one is mechanical: `Rc → Arc`, `RefCell → Mutex`, add `+ Send` to `dyn Trait`, use `thread::scope` for borrowed captures, wrap in `Mutex` for shared mutation. Suggestions are offered, never auto-applied silently where semantics change (`Rc → Arc` changes cost and drop timing; say so).
4. Plain-language first line; technical detail below. (Trilingual rendering of diagnostics is governed by the language-parity slice; this slice requires the *content* above to exist so it can be rendered.)

### 10.3 Lints (proposed)

- `send_sync_safety_comment` (§10.1).
- `mutex_guard_held_across_await` / across blocking call (future async slice; noted here so guard `!Send` reasoning is not undone later).
- `lock_order_inversion` (debug runtime aid, §9.4) — warning only.
- `atomic_ordering_too_weak` is **not** proposed: the compiler generally cannot know. No lint may pretend otherwise.

---

## 11. Naming and trilingual parity

Pirbaba's standing requirement is full parity across English, Bangla script, and Roman Bangla (Banglish) — same program, three spellings. For this slice that means, when implemented:

- `Send`, `Sync`, `Mutex`, `Atomic*`, `Ordering` variants, `spawn`, `scope`, `channel` and friends each need Bangla-script and Banglish aliases that are **the same items**, not parallel implementations with drifting semantics. Alias spellings are owned by the language-parity slice and are **not invented here**; this slice only records the obligation and the item list.
- Diagnostics (§10.2) must be renderable in all three; the chain-of-types content is language-independent, the prose is not.
- Until parity is implemented and tested, no claim of trilingual concurrency support may be made. English-only-first is a sequencing decision to record, not a silent default.

---

## 12. Test plan (none of this has been run)

Tests are grouped by what they prove. Compile-fail tests are first-class: a data-race-freedom claim lives or dies on what the compiler *rejects*.

### 12.1 Compile-pass (must be accepted)

- Struct of primitives / `AtomicI64` field: assert `Send + Sync` via a generic bound-check helper.
- `Arc<Mutex<Vec<T>>>` shared into scoped threads; `Mutex<T>` where `T: Send + !Sync` (e.g. `Mutex<Cell<i32>>`) is `Sync` — the §7.1 asymmetry, positively.
- Scoped threads borrowing stack `&Vec<T>` and `&AtomicI64`; detached spawn with `move` closure owning its data.
- Channel of `String` / user struct with `Send` fields; `Sender` cloned across threads.
- `dyn Trait + Send + Sync` moved/shared; closure capturing `Arc<_>` spawned.
- Negative-impl-free marker types (§5.4) in the combinations the table promises.

### 12.2 Compile-fail (must be rejected, with §10.2 diagnostics snapshot-tested)

- Spawn closure capturing `Rc<T>`, `RefCell<T>` by reference, `*mut T`, `Cell<T>` by reference, `MutexGuard` (guard sent to another thread), `dyn Trait` without `+ Send`.
- Share `&Cell<T>` / `&RefCell<T>` / `&Rc<T>` across scoped threads.
- `channel::<Rc<T>>()`; send `!Send` value through a channel; share `&Receiver<T>` (MPSC) across threads.
- Detached spawn borrowing a local (lifetime), with diagnostic suggesting `scope`.
- `unsafe impl<T> Send for MyBox<T>` without `T: Send` (§5.2); downstream `unsafe impl Send` for a foreign type with `!Send` (orphan/coherence).
- Invalid atomic orderings as literals: `load(Release)`, `store(Acquire)`, CAS failure ordering `Release` (§8.3).
- Struct containing a `!Send` field used where `Send` is required — diagnostic names the field path.

### 12.3 Runtime / stress (must behave, under the project's proof method)

- Atomic counter: N threads × M `fetch_add(Relaxed)` via scoped threads ⇒ exact total. (Relaxed suffices for a pure counter; the test comment must say why, teaching §8.3.)
- Release/acquire publication: writer fills plain buffer, release-stores flag; reader acquire-loads flag, reads buffer ⇒ always sees full data, over many iterations. Plus the relaxed-flag variant run under ThreadSanitizer (or equivalent) to demonstrate the race the types cannot reject — as a *documentation* test, expected to be flagged.
- Mutex counter under contention; `try_lock` contention returns `WouldBlock`; guard dropped during panic unwinds and unlocks (and poisoning behaviour per §9.3 decision).
- Scoped-thread panic paths: scope body panics ⇒ all scoped threads joined before unwind continues (observable via side-effect counter); scoped thread panics ⇒ propagated, siblings still joined.
- Channel: MPSC fan-in exact count, closure draining, send-after-receiver-drop returns value, bounded-channel backpressure blocks then unblocks.
- `Once`/`OnceLock`: initializer runs exactly once under contention; panic-in-initializer behaviour per §9.6.
- Spawn failure path (`try_spawn` with absurd stack size) returns error, does not run closure inline (§6.4).
- TLS: per-thread isolation, destructor order, access-during-destruction is a defined error.

### 12.4 Model checking / sanitizers / fuzzing

- Concurrency model checker (loom-style permutation exploration, or C11 model checker over lowered code) for std primitives: mutex, channel, `OnceLock`, atomic `fetch_update` — small state spaces, exhaustive interleavings, no assertion failure, no deadlock in the model.
- ThreadSanitizer (or backend equivalent) clean run of the full §12.3 suite; any suppression requires a written justification tied to a known false positive, reviewed like a `SAFETY:` comment.
- Fuzz/property test: randomly generated struct/closure shapes checked against a reference implementation of §5 derivation rules (the checker and the spec must agree on generated cases, not only hand-picked ones).

### 12.5 Negative-space tests

- `mem::forget(guard)` deadlocks but does not corrupt (timeout-guarded test).
- Dropping `JoinHandle` detaches; thread completes; no use-after-free under ASan/TSan.
- FFI callback registered with `!Send` closure is rejected at registration (§7.3) — compile-fail, listed here because it is easy to forget.

---

## 13. Acceptance criteria

This slice is **done** only when all of the following are demonstrated on the claimed commit. Until then its status remains §0: spec only, unimplemented, NOT MET.

| # | Gate | Evidence required |
|---|---|---|
| A1 | Derivation rules (§5) implemented in the checker, including generics, closures, trait objects, negative impls, markers | §12.1 + §12.2 suites green; §12.4 derivation fuzz clean |
| A2 | Detached + scoped spawn with §6 bounds; scope join-all incl. panic paths | §12.3 spawn/scope tests green; panic-path test specifically |
| A3 | Atomics (§8) on at least one real backend with C11 orderings; invalid orderings rejected | §12.2 ordering cases; §12.3 counter + publication tests; TSan clean |
| A4 | `Mutex`/`RwLock`/channel/`OnceLock`/TLS (§9) with stated `Send`/`Sync` properties | §12.1 asymmetry test (`Mutex<Cell<_>>: Sync`); §12.3 contention/closure tests |
| A5 | Poisoning decision (§9.3) and raw-pointer default (§7.3) recorded with rationale; behaviour matches decision | Decision note in repo; tests for the chosen semantics |
| A6 | Diagnostics (§10.2): chain, field path, suggested fix, plain-language first line | Snapshot tests for every §12.2 case, reviewed by a human for comprehensibility |
| A7 | `SAFETY:` lint (§10.1) active in std; every std `unsafe impl Send/Sync` carries a real argument | Lint output clean on std; human review of each argument |
| A8 | Model-checking / TSan (§12.4) over std primitives | Checker + TSan reports attached to the claiming commit |
| A9 | Teaching docs: §2 definitions, §7.1 table, relaxed-flag anti-example, scope-first guidance | Docs present; examples in docs compile and run (doc-tests) |
| A10 | Trilingual aliases + diagnostics (§11), or an explicit recorded deferral | Parity tests, or deferral note — silence is not acceptance |

Explicitly **not** acceptance evidence: line counts, module counts, agent counts, "written" status, green CI on unrelated code, or this document existing. Each gate names the behaviour that must be observed.

---

## 14. Open decisions

1. **Poisoning** (§9.3): recommend no-poisoning (A); needs a recorded ruling.
2. **Raw pointers `!Send + !Sync`** (§7.3): stricter than Rust; confirm against FFI ergonomics before locking.
3. **`AtomicF32/F64`** (§8.2): include only with honest lock-free/fallback story per target.
4. **Disjoint closure capture** (§5.3): sound-and-tested or not at all; schedule decision.
5. **`JoinHandle: Sync`** (§6.1) and **guard `Send` relaxations** (§9.2/§9.4): conservative defaults proposed; any relaxation needs per-platform proof.
6. **Reentrant mutex** (§9.1), **MPMC channel** (§9.5), **hazard pointers/epochs** (§8.5): future slices, not v2 blockers — listed so they are not smuggled in untyped.
7. **Async interaction**: future/`Send` across `.await`, guard-across-await lint (§10.3). Owned by the async slice; this slice's rules must not be weakened to accommodate it.
8. **Names**: `Ordering` variants, marker types (§5.4), TLS macro, and all Bangla/Banglish aliases (§11) await the grammar/parity slices.

---

## 15. Comparison criteria — C / Rust / Go

The bar is not "as good as" in the abstract; it is specific, checkable properties. Pirbaba's target position: **Rust-class compile-time guarantees, Go-class approachability for the common cases, C-class FFI honesty** — claimed only where §13 evidence exists.

| Criterion | C (C11/C17 + pthreads) | Rust | Go | Pirbaba target (this spec) |
|---|---|---|---|---|
| Data-race freedom in safe code | ✗ — races are UB, found by TSan/review if at all; `_Atomic` exists but nothing forces its use | ✓ — `Send`/`Sync` + borrow checker; races unrepresentable in safe code | ~ — memory model defines races as undefined-ish behaviour; race detector (`-race`) finds them at runtime, on executed paths only | ✓ Rust-class (§5–§7), via auto-traits + borrow checking; TSan/model-checking as verification, not as the safety net |
| Sharing discipline expressed in types | ✗ — `void*`, conventions, comments | ✓ — `Send`/`Sync`, `Arc`/`Rc` split, `Mutex<T>` guard typing | ~ — channels idiomatic, but any variable is shareable; `sync.Mutex` guards nothing in the type system (lock and data are separate) | ✓ Rust-class, incl. `Mutex<T>` owning its data and guard RAII (§9); channel typing (§9.5) for the Go-style path |
| Thread-spawn capture safety | ✗ — `pthread_create(void*)`, unchecked | ✓ — `F: Send + 'static`; scoped threads in std | ~ — goroutine closures capture anything; GC keeps it alive, races remain possible | ✓ Rust-class (§6), scoped threads as the taught default |
| Interior mutability spectrum | ✗ — everything is mutable through any pointer | ✓ — `Cell`/`RefCell` vs `Mutex`/atomics, typed `Sync`-ness | ✗ — no distinction; all shared state equally racy | ✓ Rust-class (§7.1 table) |
| Atomics + memory model | ✓ — C11 model, `_Atomic`, explicit orderings (the model Pirbaba adopts) | ✓ — same model, typed wrappers | ~ — `sync/atomic`, sequentially-consistent flavour only; simpler, less expressive, some algorithms inexpressible/inefficient | ✓ C11 model (§8.1) with Rust-style typed wrappers and compile-time ordering validation |
| Mutex poisoning | ✗ — no concept; inconsistent state is silent | ✓ — poisoning surfaces panic-in-critical-section | ✗ — no poisoning | Decision required (§9.3); recommend Go/C++-style no-poisoning with documented invariant duty |
| Deadlock prevention | ✗ | ✗ (lint/tooling only) | ✗ (runtime detects *all*-goroutine deadlock only) | ✗ — honestly not claimed (§2.1, §9.4); debug lock-order aid proposed, never marketed as prevention |
| Beginner approachability | ✗ — manual everything | ~ — correct but famously steep; diagnostics now good, concepts still many | ✓ — goroutines + channels in an afternoon | Target Go-class for common cases via scoped threads + channels + §10.2 teaching diagnostics, without surrendering compile-time guarantees; **unproven until user testing** |
| FFI thread-safety honesty | — (it *is* the other side) | ~ — `unsafe impl Send/Sync` on wrappers; bindings often assert too much | ~ — cgo restrictions, thread pinning (`LockOSThread`) | Stricter defaults proposed: raw pointers and generated bindings `!Send + !Sync` until asserted with a `SAFETY:` argument (§7.3, §10.1) |
| Verification tooling | TSan, helgrind, model checkers | loom, TSan, Miri (limited threading), shuttle | `-race` detector, excellent and built-in | TSan + loom-style model checking required by acceptance (§12.4, A8); a built-in race detector is **not** promised and must not be implied |

**Reading of the table:** Pirbaba does not beat Rust on guarantees by designing the same guarantees on paper. Differentiation, if it comes, comes from (a) diagnostics and teaching that lower the concept count for beginners, (b) scoped-threads-first ergonomics, (c) trilingual parity (§11), and (d) stricter FFI defaults — each of which needs its own evidence under §13 before it may be claimed. Against C, the win is compile-time exclusion of races; against Go, the win is that exclusion happening before runtime, on all paths, not only executed ones — paid for with a steeper type system, which §10.2 and §6.2 exist to mitigate.

---

## 16. Summary

- `Send` = may move to another thread; `Sync` = `&T` may be shared; both auto-derived structurally, withheld by negative impl/markers, asserted only via `unsafe impl` with a written safety argument.
- Spawn requires `Send + 'static`; scoped spawn requires `Send + 'env` and joins unconditionally, panic paths included — and is the taught default.
- Shared mutation goes through typed primitives only: atomics (C11 model, explicit orderings, invalid orderings rejected), `Mutex<T>`/`RwLock<T>` (guard RAII, `!Send` guards, poisoning decision recorded), channels (`T: Send`, MPSC receiver `!Sync`), `OnceLock`, TLS. `UnsafeCell` is the single primitive underneath, never `Sync` by itself.
- Diagnostics name the chain, the field, and the fix, in plain language first.
- **Status: design only. Nothing in this slice is implemented, tested, or accepted. §13 is the definition of done; until its evidence exists, every claim above is a requirement, not a result.**
