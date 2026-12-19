# 55 — Runtime: Threads, Atomics, Mutex / Channel Safe Wrappers (v2)

Status: **SPEC / DESIGN ONLY — UNIMPLEMENTED.**
No thread, atomic, mutex, channel, scheduler, or futex code exists in this
repository at time of writing. Nothing in this document is a claim that any
of it compiles, runs, is fast, or is safe today. Every acceptance box below
is unchecked until measured evidence exists in-repo.

Scope of this slice: OS threads, atomic types + memory ordering, and the
safe wrappers `Mutex`, `RwLock`, `Condvar`, `Once`, and channels built on
top of them. Out of scope: async/await, green threads / goroutine-style
M:N scheduling, work-stealing executors, lock-free data structures beyond
the primitives needed to implement the wrappers, and distributed anything.
Those need their own slices and must not be smuggled in here.

Charter constraints that bind this slice (see `CHARTER.md`):

1. Trilingual 1:1:1 — every keyword, type, builtin, and diagnostic in
   English, Bangla script, and Banglish. No subset ships.
2. Fast as C — measured vs `gcc -O2`, geomean reported, no claim without
   numbers.
3. Memory-safe as Rust — ownership/borrow, no null, bounds-checked,
   `unsafe` explicit.
4. Compile fast as Go — compile time measured every step.
5. Assembly-written bootstrap seed; self-hosting endgame.
6. Accurate over volume.

---

## 1. Design principles

1. **Data races are impossible in safe code.** Not "undefined but
   unlikely" (C), not "detected at runtime" (Go race detector). A data
   race in safe Pirbaba must be a compile error, as in Rust. `unsafe`
   code that creates a race is UB and is the author's fault, but the
   safe surface must never require `unsafe` for ordinary concurrency.
2. **1:1 OS threads first.** One Pirbaba thread = one OS thread
   (Linux: `clone(2)` / pthread-equivalent over raw syscalls from the
   assembly bootstrap). Rationale: predictable stack, FFI, blocking
   syscalls, and per-thread performance parity with C/Rust. Go-style
   goroutines are a different product (cheap spawn, M:N, preemption,
   growable stacks); pretending to match Go spawn cost with OS threads
   would be dishonest. §11 measures both and reports the gap plainly.
3. **Atomics are the floor, wrappers are the ceiling.** User code should
   normally use `Mutex` / channels. Atomics exist for lock-free
   algorithms and for implementing the wrappers, with ordering explicit
   at every call site — no default ordering that silently picks
   `SeqCst` (C++ `std::atomic` default) or silently picks `Relaxed`.
4. **No null, no sentinel errors.** Join failure, channel disconnect,
   lock poisoning, and CAS failure are typed `Result` / `Option`
   values. A closed channel is not a null receive.
5. **RAII guards, not lock/unlock pairs.** There is no public
   `unlock()` a caller can forget, double-call, or call on someone
   else's lock. Dropping the guard releases. (Go's `defer mu.Unlock()`
   and C's `pthread_mutex_unlock` are the anti-patterns.)
6. **Small unsafe core, audited.** The only `unsafe` in the runtime is:
   the syscall/futex layer, the atomic lowering intrinsics, and the
   interior of `Mutex`/`Condvar`/channel where a raw pointer crosses a
   thread boundary. Each such site carries a written safety proof
   comment (invariant, who owns what, why no race). Safe API surface
   contains zero `unsafe` obligations for the caller.

## 2. Trilingual surface (provisional — parity gate, not yet met)

Every name below is **provisional English**. The slice is not done until
a 1:1:1 table exists and is reviewed: English = Bangla script = Banglish
for each keyword/type/method/diagnostic, with identical semantics and
identical test coverage in all three spellings. Draft Bangla/Banglish
spellings are deliberately **not** invented here — guessing spellings
and shipping them would violate "accurate over volume"; they are an
open item for user/native review (§13).

Names requiring parity entries before acceptance:

- Modules: `thread`, `atomic`, `sync` (mutex/condvar/once), `channel`
  (or `sync::channel` — decide once, in all three languages).
- Thread: `spawn`, `scoped`, `JoinHandle`, `join`, `current`,
  `ThreadId`, `sleep`, `yield_now`, `park`, `unpark`, `available_parallelism`.
- Atomics: `AtomicBool`, `AtomicI32/I64`, `AtomicU32/U64`, `AtomicUsize`,
  `AtomicPtr<T>`, `Ordering` (`Relaxed`, `Acquire`, `Release`, `AcqRel`,
  `SeqCst`), `fence`, `load`, `store`, `swap`, `fetch_add`, `fetch_sub`,
  `fetch_and`, `fetch_or`, `fetch_xor`, `compare_exchange`,
  `compare_exchange_weak`, `wait`, `notify_one`, `notify_all`.
- Sync: `Mutex`, `MutexGuard`, `RwLock`, `RwLockReadGuard`,
  `RwLockWriteGuard`, `Condvar`, `Once`, `OnceLock`, `LazyLock`,
  `lock`, `try_lock`, `read`, `write`, `wait`, `notify_one/all`,
  `call_once`, `get_or_init`.
- Channel: `channel`, `bounded`, `Sender`, `Receiver`, `send`, `recv`,
  `try_send`, `try_recv`, `SendError`, `RecvError`, `TrySendError`,
  `TryRecvError`.
- Traits/markers: `Send` (movable to another thread), `Sync` (shareable
  by reference between threads) — names provisional; the concepts are
  not optional (§4).
- Diagnostics: every error in §10, in all three languages, same code.

Acceptance for this section: a parity table file, three-spelling
compile tests for every row, and a diagnostic snapshot test per
language. Until then: **parity NOT achieved, do not claim it.**

## 3. Threads

### 3.1 Spawn and join

```text
// Illustrative only — syntax is not final and does not compile today.
let handle: JoinHandle<i64> = thread::spawn(move || compute());
let result: Result<i64, PanicPayload> = handle.join();
```

- `spawn(f)` where `f: FnOnce() -> T`, `f: Send`, `T: Send`,
  `f: 'static` (no borrowed stack data escapes into a detached thread).
- `JoinHandle<T>::join(self) -> Result<T, PanicPayload>`: consumes the
  handle, blocks until exit, returns the value or the panic payload.
  Joining twice is a compile error (move semantics), not a runtime one.
- Dropping a `JoinHandle` without joining **detaches** the thread
  (Rust semantics). Detach is explicit in docs, and detached threads
  are killed at process exit — no atexit join magic. A lint
  (`unjoined_thread`, warn by default) flags a dropped handle whose
  result type is non-unit, because silent detach losing errors is a
  common bug. The lint itself needs trilingual diagnostics.
- No public `detach()` that also returns a value; no thread
  cancellation API (see §3.4). No `pthread_cancel` equivalent, ever:
  async cancellation is incompatible with RAII/ownership invariants.

### 3.2 Scoped threads

```text
thread::scope(|s| {
    let a = s.spawn(|| read(&data));   // may borrow stack data
    let b = s.spawn(|| read(&data));
    a.join() + b.join()
}); // all scoped threads joined before scope returns, even on panic
```

- Scoped spawn relaxes `'static` to the scope lifetime; the scope
  guarantees join-before-return including on panic unwind. This is the
  preferred API for fork-join parallelism (Rust `std::thread::scope`,
  C++ `jthread`-adjacent) and should be what docs teach first.
- A scoped handle must not escape the scope (lifetime-checked).

### 3.3 Thread identity, naming, stack

- `ThreadId`: opaque, unique per process lifetime, never reused while
  a handle/id value is live, not a raw OS tid cast to an integer the
  user can forge. Equality + hash only.
- Optional name at spawn (`Builder::name`), truncated to OS limit
  (Linux 15 bytes + NUL for `comm`), truncation documented, never an
  error. Names appear in panic messages and debugger thread lists.
- Stack size: `Builder::stack_size(bytes)`, default documented
  (proposed 8 MiB virtual, lazily committed, guard page at the bottom;
  main thread uses OS stack). Overflow must hit the guard page and
  abort with a diagnostic — never silently corrupt. Minimum enforced;
  absurd values return `Result<_, SpawnError>`, not panic.
- `available_parallelism() -> Result<NonZeroUsize, _>`: respects CPU
  affinity mask / cgroup quota where the OS exposes it, not just
  online CPU count. Lying here oversubscribes containers.
- Thread-local storage: `thread_local!` equivalent with lazy init,
  destructor run at thread exit in reverse-init order, and a documented
  rule for access during destruction (panic, not UB). TLS in the
  assembly bootstrap is a known hard part; it is gated separately and
  must not block basic spawn/join.

### 3.4 Panic, cancellation, exit

- A panicking thread unwinds its own stack (destructors run), stores
  the payload, and `join` returns `Err(payload)`. It does not abort
  the process and does not poison unrelated state. Panic = unwind is
  assumed from the error-handling slice; if the language instead picks
  abort-on-panic, this section must be rewritten, not patched over.
- No forced cancellation. Cooperative cancellation only: an
  `AtomicBool` / channel the worker polls, documented as the pattern.
  (Go context cancellation is the model; `pthread_cancel` is not.)
- `process::exit` from any thread terminates all threads without
  running destructors — documented loudly, as in C/Rust/Go.

## 4. Send / Sync (the safety core)

Two auto traits, derived structurally, opt-out only via `unsafe impl`
with a proof comment:

- `Send`: value may be **moved** to another thread.
- `Sync`: `&T` may be **shared** between threads (equivalently `&T: Send`).

Rules (Rust-compatible, because this is the proven design):

- Primitives, owned collections of `Send` elements, `Mutex<T: Send>`
  (which is `Sync` even if `T` is not `Sync` — the lock provides the
  exclusion), atomics, `Sender`/`Receiver` ends per §8: `Send + Sync`
  as appropriate.
- `Rc<T>`, `Cell<T>`, `RefCell<T>`, raw pointers, and any type with
  unsynchronised interior mutability: `!Send` and/or `!Sync`
  accordingly. Capturing one in a `spawn` closure is a **compile
  error naming the offending type and field path**, in all three
  languages. A bare "type is not Send" without the path is a
  diagnostic-quality failure.
- `unsafe impl Send/Sync` requires a safety comment; the compiler
  cannot check it, so code review + the audit list (§9) is the gate.

Without this section the rest is decoration: atomics + mutexes in a
language where any closure can capture any reference is C with nicer
syntax, not Rust-grade safety. This depends on the ownership/borrow
checker slice; if that slice slips, this slice's safety claim slips
with it and must say so.

## 5. Atomics and memory ordering

### 5.1 Types

`AtomicBool`, `AtomicI8/I16/I32/I64`, `AtomicU8/U16/U32/U64`,
`AtomicUsize`, `AtomicIsize`, `AtomicPtr<T>`. (128-bit atomics:
deferred; x86-64 `lock cmpxchg16b` exists but the API and alignment
story deserve their own decision. Do not fake it with a lock and call
it atomic without saying so.)

- Natural alignment enforced by the type; an atomic is never split
  across cache lines by construction. `Atomic*` is `Send + Sync`.
- `is_lock_free()` is a compile-time-known constant per type/target,
  reported honestly. On x86-64 all listed types are lock-free; if a
  future target needs a lock fallback, the API must say so, and the
  fallback must still be correct under contention and in signal
  handlers only if documented (default: not async-signal-safe).
- No atomic floating point in v1 (bit-cast to `AtomicU32/U64` is the
  documented pattern). No atomic compound/struct types.
- Non-atomic access to an atomic's storage (type-punning) is UB in
  `unsafe`; there is no safe way to get `&mut` to the interior except
  `get_mut(&mut self)` where exclusivity is proven by ownership, and
  `into_inner(self)`.

### 5.2 Ordering

`Ordering::{Relaxed, Acquire, Release, AcqRel, SeqCst}` — the C11 /
C++11 / Rust model, adopted wholesale rather than inventing a new one.
The language memory model is therefore: **data-race-free programs have
sequentially consistent semantics for non-atomic accesses** (the
DRF-SC guarantee), and atomic orderings define happens-before edges
exactly as in C11/Rust. Inventing a novel model would make every
existing litmus test, proof, and intuition wrong; that is not a place
to be creative.

- Every operation takes an explicit `Ordering`. No default.
- Invalid orderings are compile-time errors where statically known,
  else panic in debug / documented trap in release — never silently
  upgraded or downgraded: `load(AcqRel|Release)`, `store(Acquire|AcqRel)`
  are invalid. `compare_exchange` failure ordering must not be
  `Release`/`AcqRel` and must not be stronger than success ordering.
- `fence(Ordering)` and `compiler_fence(Ordering)` (compiler-only,
  no hardware instruction) both exist; confusing them is a documented
  footgun with examples.
- Documentation per ordering with a runnable example each:
  Relaxed = atomicity only (counters/statistics); Acquire/Release =
  message passing (flag + payload); AcqRel = read-modify-write
  synchronisation; SeqCst = single total order (store-buffer litmus),
  and its cost on each target.

### 5.3 Operations

`load`, `store`, `swap`, `fetch_add/sub/and/or/xor/nand`, `fetch_max/min`
(integers), `compare_exchange` (strong: failure means the value really
differed), `compare_exchange_weak` (may fail spuriously; loop required;
cheaper on LL/SC targets), all returning the previous value for RMWs.
`AtomicBool` gets `fetch_and/or/xor` and not arithmetic. `AtomicPtr`
gets `fetch_add/sub` in element units with the same overflow rules as
pointer arithmetic in `unsafe` — and is documented as an `unsafe`-adjacent
tool: the atomicity is safe, dereferencing the pointer is not.

Overflow of `fetch_add` wraps (two's complement), documented; it does
not panic and is not UB (unlike signed overflow in C).

### 5.4 Wait / notify (futex-backed)

`AtomicU32::wait(expected)` / `notify_one` / `notify_all` (and `AtomicU64`
where the OS supports it, else a documented emulation): park the thread
in the kernel only if the value still equals `expected`, wake waiters on
notify. This is the primitive `Mutex`/`Condvar`/channels are built on
(Linux `futex(2)`, `FUTEX_WAIT_PRIVATE`/`FUTEX_WAKE_PRIVATE`). Spurious
wakeups are allowed and documented; callers loop. Timeout variant
`wait_timeout` exists. This replaces any busy-spin-forever design.

### 5.5 Lowering (x86-64 first, per bootstrap)

| Operation | x86-64 lowering | Notes |
|---|---|---|
| Relaxed/Acquire load | plain `mov` | TSO: loads are acquire |
| Relaxed/Release store | plain `mov` | TSO: stores are release |
| SeqCst store | `xchg` or `mov` + `mfence` | the expensive one; benchmark it |
| RMW (`fetch_*`, `swap`) | `lock xadd` / `lock cmpxchg` loop / `xchg` | `xchg` is implicitly locked |
| CAS | `lock cmpxchg` | weak = strong on x86-64 |
| Acquire/Release/AcqRel fence | compiler fence only | no instruction under TSO |
| SeqCst fence | `mfence` | |

The compiler must not move non-atomic accesses across ordering
boundaries contrary to the model, must not invent writes to atomic
locations (no speculative stores), and must not merge/split atomic
accesses. These are codegen correctness requirements with litmus tests
(§10), not optimisation preferences. AArch64 lowering (LDAR/STLR,
LSE atomics) is future work; the ordering semantics must not change
when it lands — weaker hardware is exactly where Relaxed/Acquire bugs
that x86-64 hides will surface, so tests must run under a model
checker, not only on TSO hardware.

## 6. Mutex

```text
let m = Mutex::new(vec![]);          // Mutex<T>, T: Send
m.lock().push(1);                    // guard derefs to T, drop unlocks
let g = m.try_lock();                // Result<Guard, TryLockError>
```

- `Mutex<T>` owns `T`; the only access to `T` is through the guard.
  There is no way to touch the interior without holding the lock in
  safe code. This is the whole point vs C/Go mutexes that guard
  nothing in particular.
- Guard is `!Send` by default (unlocking from a different thread than
  the locker is not generally valid; Linux futex mutexes tolerate it,
  but the API must not promise what other targets may not). `Mutex`
  itself is `Sync` when `T: Send`.
- **Poisoning:** if a thread panics while holding the guard, the mutex
  is poisoned; subsequent `lock()` returns
  `Err(PoisonError<Guard>)` and the caller decides whether the data is
  still consistent (`into_inner()` to proceed anyway). This is Rust's
  design; Go/C silently hand you possibly-corrupt state. The cost is
  API friction (`.lock().unwrap()` everywhere); the benefit is not
  silently continuing on a broken invariant. Decision: adopt
  poisoning, but provide `lock_unpoisoned`-style convenience only if
  usage data shows the friction is real — do not preemptively add an
  escape hatch that becomes the default. Open question for the user
  (§13) since it shapes everyday code.
- Reentrancy: locking a mutex you already hold deadlocks. No recursive
  mutex in v1. Debug builds should detect same-thread relock (owner
  thread id recorded in debug) and panic with a clear message instead
  of hanging; release builds document the deadlock.
- Fairness: not guaranteed; document starvation possibility. No
  priority inheritance in v1 (Linux `PI` futex exists; real-time use
  is out of scope and must not be implied).
- Implementation sketch (to be proven, not assumed): 3-state futex
  mutex (unlocked / locked-no-waiters / locked-waiters, the classic
  Drepper / Rust `std` design) with brief adaptive spinning before
  parking. Uncontended lock/unlock must be a single atomic CAS/RMW in
  the common case — that is the C/Rust parity bar in §11.
- `RwLock<T>`: multiple readers xor one writer; writer-preference or
  reader-preference must be chosen and documented (writer starvation
  under reader-preference is the classic trap). Downgrade
  (write guard → read guard) supported; upgrade is not (deadlock
  factory) — drop and re-acquire. Poisoning as `Mutex`.

## 7. Condvar, Once, lazy statics

- `Condvar::wait(guard) -> Result<Guard, PoisonError>` atomically
  releases the mutex and parks; spurious wakeups documented, predicate
  loop required and shown in every example. `wait_timeout`,
  `notify_one`, `notify_all`. A condvar used with two different
  mutexes is a logic error; debug builds detect and panic.
- `Once::call_once(f)`: runs `f` exactly once across threads; other
  callers block until it completes; if `f` panics, the `Once` is
  poisoned and a later call retries or panics per documented rule
  (pick Rust semantics: poisoned, next call panics — or Go
  `sync.Once` semantics: considered done. Decide explicitly; silently
  differing from both is the worst option).
- `OnceLock<T>` / `LazyLock<T>`: safe one-time initialised statics
  without `unsafe` and without a global mutex on the fast path
  (acquire load after init). This replaces the C pattern of
  hand-rolled double-checked locking, which is exactly where ordering
  bugs breed; the docs must show the DCLP bug and why `OnceLock`
  removes it.

## 8. Channels

Message passing as the other safe-sharing idiom: "share memory by
communicating" where it fits, mutex where it doesn't; neither is
forced (unlike Go's cultural push to channels for everything).

- `channel<T>()` — unbounded MPSC: many `Sender`s (cloneable), one
  `Receiver`. `send` never blocks (allocation may); memory growth is
  the caller's responsibility, documented with the backpressure
  warning. `Receiver` is `Send` but not `Sync` (single consumer);
  `Sender: Send + Sync` when `T: Send`.
- `bounded<T>(capacity)` — bounded MPMC or MPSC (decide; MPMC costs
  complexity — Rust `std` is MPSC, crossbeam is MPMC, Go is MPMC):
  `send` blocks when full, `try_send` returns
  `Err(Full(value))` handing the value back (never dropping it
  silently), `send_timeout` exists. Capacity 0 = rendezvous channel
  (send blocks until a receiver takes it, Go-style) — support it or
  explicitly reject it at construction; do not let 0 mean unbounded.
- Closing: channel closes when all `Sender`s drop (receivers drain
  remaining messages, then `recv` returns `Err(Disconnected)`) or all
  `Receiver`s drop (`send` returns `Err(SendError(value))`, value
  handed back). No explicit `close()` that races with senders (Go's
  send-on-closed panic is the anti-pattern); dropping is closing.
- `recv() -> Result<T, RecvError>`, `try_recv() -> Result<T,
  TryRecvError::{Empty, Disconnected}>`, `recv_timeout`. Iteration
  over a receiver (`for msg in &rx`) ends on disconnect.
- Ordering: messages from a single sender are received in send order;
  no ordering guarantee across senders. A send happens-before the
  corresponding receive completes (the channel provides the
  Acquire/Release edge internally; users need no extra atomics).
- `select!` over multiple channels/timeouts: **deferred.** It is the
  hardest part to do safely and efficiently; v1 documents the
  workaround (dedicated thread per source forwarding into one channel)
  and its cost. Do not ship a busy-poll `select` and call it done.
- Implementation sketch: unbounded = lock-free MPSC queue or
  mutex+condvar+deque; bounded = ring buffer + futex waiters. The
  choice is a benchmark question (§11), not a taste question: a
  mutex-based channel that matches C/Rust throughput is acceptable,
  a lock-free one that is slower or subtly wrong is not.

## 9. Unsafe boundary and OS layer

- Raw layer (assembly bootstrap): `clone`/`futex`/`mmap` (stacks)/
  `munmap`/`exit` syscalls, TLS setup (`arch_prctl` on x86-64),
  atomic intrinsics. This is the trusted computing base for
  concurrency; it gets line-by-line review and the litmus/stress
  suite before anything is built on it.
- No dependence on libc/pthreads in the endgame (self-hosting,
  assembly seed); during bootstrap, if a hosted shim is used for
  bring-up, it is labelled a shim with a removal gate, not quietly
  kept forever.
- `fork` in a multithreaded process: only async-signal-safe operations
  in the child before `exec` — documented; the runtime does not
  promise mutex/channel state survives `fork`. Signal handlers may not
  lock, allocate, or touch channels; `Atomic*` + `write(2)` self-pipe
  is the documented pattern.
- Audit list: every `unsafe` block and `unsafe impl Send/Sync` in the
  runtime is enumerated in one place with its proof obligation.
  Acceptance requires the list to exist and be complete (grep-verifiable),
  not merely small.

## 10. Diagnostics and tests

### 10.1 Diagnostics (trilingual, coded)

Proposed code block `E0550`–`E0559` (final allocation by whoever owns
the diagnostic registry; codes must not collide with other slices):

- capture of `!Send` type in `spawn` (names type + field path);
- sharing `!Sync` type by reference across threads;
- invalid `Ordering` for operation (where statically detectable);
- scoped handle escaping its scope;
- guard sent to another thread.
Runtime panics with clear messages: poisoned lock `unwrap`, condvar
with mismatched mutex (debug), same-thread relock (debug), stack
overflow abort, spawn failure (resource exhaustion) as `Result`, not
panic, from `Builder::spawn`.

### 10.2 Test plan (none of this exists yet)

1. **Compile-fail tests:** `Rc` capture, `Cell` sharing, double join,
   guard across threads, invalid ordering, scoped-handle escape —
   each in all three languages, snapshot-matched diagnostics.
2. **Litmus tests** under a memory-model checker (herd7-style or an
   in-tree enumerator; running only on x86-64 hardware proves almost
   nothing about ordering): message passing, store buffering (SeqCst
   forbids both-read-old; Relaxed allows it), load buffering, IRIW,
   Dekker, release-sequence / RMW chains. Expected allowed/forbidden
   outcomes written down per test before running.
3. **Deterministic interleaving / model checking** of `Mutex`,
   `Condvar`, channel internals (loom-style permutation of atomic
   operations with a bounded state space) — the wrappers are where
   subtle bugs live, and stress tests alone find them late or never.
4. **Stress tests:** contended mutex counter (exact total, no lost
   updates), MPSC channel 8 producers × 1M messages (exact count,
   per-sender order), bounded channel backpressure (producer blocks,
   no drop, no duplicate), RwLock reader/writer exclusion invariant,
   `Once` exactly-once under racing first callers, panic-while-holding
   → poison observed, scoped threads join on panic.
5. **Deadlock/timeout discipline:** every concurrency test runs under
   a watchdog timeout and fails loudly on expiry; a hung test suite
   that someone kills and re-runs green is a failed gate.
6. **Race-detector equivalent:** if/when a TSan-style instrumented
   build exists, the full suite runs under it; until then, state
   plainly that safe-code race freedom rests on the `Send`/`Sync`
   checker + model checking, not on a dynamic detector.
7. **Resource tests:** spawn failure under thread limit returns error
   and leaks nothing; detached thread at exit; stack overflow aborts
   cleanly; channel disconnect wakes all blocked senders/receivers
   (no lost wakeup — the classic futex bug, tested explicitly).

## 11. Benchmarks and C / Rust / Go criteria

No numbers exist yet; this section defines what must be measured and
what "as fast as" means, so the claim can later be checked instead of
asserted. Methodology for all rows: same machine, pinned cores where
relevant, warmup + median of ≥ 10 runs, report machine/CPU/OS/compiler
versions, publish raw numbers in-repo. A single best-run number is
not evidence.

| Benchmark | C baseline | Rust baseline | Go baseline | Pirbaba gate (proposed) |
|---|---|---|---|---|
| Uncontended mutex lock/unlock | `pthread_mutex` | `std::sync::Mutex` | `sync.Mutex` | ≤ 1.2× Rust geomean; single-digit ns |
| Contended mutex (2/4/8 threads, counter) | pthread | std Mutex | sync.Mutex | ≤ 1.5× best baseline; no collapse at 8 |
| Atomic RMW, uncontended + contended (`fetch_add` AcqRel/Relaxed) | C11 `<stdatomic.h>` gcc -O2 | `AtomicU64` | `sync/atomic` | ≤ 1.2× C/Rust (same instruction; overhead = codegen quality) |
| SeqCst store / fence cost | C11 | Rust | n/a (Go has no ordering choice) | report absolute ns; no gate, honesty row |
| Channel ping-pong (bounded 0/1/1024, unbounded) | hand-rolled pthread condvar queue (labelled as such) | `std::sync::mpsc` | native `chan` | ≤ 1.5× Go on bounded; report unbounded separately |
| MPSC throughput (8 → 1) | as above | std mpsc | native chan | ≤ 1.5× best baseline |
| Spawn + join empty thread | `pthread_create/join` | `thread::spawn` | goroutine spawn (labelled: not OS thread) | ≤ 1.5× pthread/Rust; Go gap reported, not hidden |
| Scoped fork-join (parallel sum, 1M elems) | pthread | `thread::scope` | goroutines + WaitGroup | scaling curve reported 1→N cores |
| Compile time: program using threads+atomics+mutex+channel | gcc -O2 | rustc (opt) | `go build` | ≤ 2× Go cold, and reported vs Rust; incremental if supported |

Rules:

- **C criterion:** runtime overhead vs hand-written C11/pthread at
  `gcc -O2`. Losing to C on uncontended paths means the wrapper or
  codegen is wrong; that is a bug to fix, not a trade-off to accept.
- **Rust criterion:** feature and safety parity first (Send/Sync,
  poisoning, scoped threads, ordering set), performance parity second.
  Any safety feature Rust has that Pirbaba lacks is listed as a gap,
  not omitted.
- **Go criterion:** compile time and channel ergonomics/throughput are
  the honest comparisons; goroutine spawn cost and `select` are known
  Go wins under a 1:1 thread model and must be reported as such.
  Claiming Go parity on spawn with OS threads would be false.
- Geomean across the suite reported per charter, alongside per-row
  numbers (geomean alone hides a catastrophic row).

## 12. Acceptance criteria (all currently UNMET)

- [ ] Trilingual parity table complete and reviewed; three-spelling
      tests green for every name and diagnostic in §2/§10.
- [ ] `spawn`/`join`/scoped threads work on the assembly bootstrap
      without libc/pthread dependence (or shim explicitly gated).
- [ ] `Send`/`Sync` checking rejects the §10.2 compile-fail suite with
      path-naming diagnostics in all three languages.
- [ ] Atomics: full type/ordering matrix implemented; invalid
      orderings rejected; litmus suite passes under a model checker,
      not only on x86-64 hardware.
- [ ] `Mutex`/`RwLock`/`Condvar`/`Once`/`OnceLock` pass model checking
      + stress + poison + lost-wakeup tests under watchdog timeouts.
- [ ] Channels: unbounded MPSC and bounded (incl. capacity-0 decision)
      pass count/order/backpressure/disconnect tests; value handed
      back on send failure, never dropped.
- [ ] Unsafe audit list complete and grep-verifiable; every entry has
      a written proof obligation.
- [ ] Benchmark table §11 filled with measured numbers vs C
      (`gcc -O2`), Rust, and Go on named hardware; geomean reported;
      Go spawn/`select` gap stated plainly.
- [ ] Compile-time row measured; no regression vs the Go gate without
      a written explanation.
- [ ] Docs: per-ordering examples, DCLP anti-pattern, cooperative
      cancellation pattern, fork/signal rules — in all three languages.
- [ ] User has ruled on open questions §13 (poisoning, `Once` panic
      semantics, bounded-channel MPMC vs MPSC, capacity 0).

Until every box is checked with evidence in-repo, the correct public
statement is: **threads/atomics/sync are designed, not implemented.**

## 13. Open questions for the user

1. Mutex poisoning (Rust) vs silent continuation (Go/C) — shapes every
   `.lock()` call site in the language. Recommendation: poisoning.
2. `Once` panic semantics: poison-and-repanic (Rust) vs done-anyway
   (Go). Recommendation: Rust, for consistency with (1).
3. Bounded channel: MPMC (Go/crossbeam, more complex) or MPSC only
   (Rust std, simpler, clone-receiver workarounds)? Recommendation:
   MPSC v1, MPMC only if benchmarks/users demand it.
4. Capacity-0 rendezvous channel: support (Go parity) or reject?
5. `select!`: confirm deferred, or is it required for v1 ergonomics
   despite the cost?
6. Bangla/Banglish spellings for §2 — needs user/native review; not
   to be guessed by an agent.
7. Default thread stack size and detached-thread lint default
   (warn vs allow).

## 14. Risks and known traps

- **x86-64 TSO hides ordering bugs.** Code that passes every test on
  the bootstrap target can be wrong on AArch64. Mitigation: model
  checker in CI from the start (§10.2), Acquire/Release used correctly
  even where the hardware forgives Relaxed.
- **Lost wakeup** in futex wait/notify (check-then-park race) — the
  canonical mutex/condvar/channel bug. Mitigation: value-checked
  `wait(expected)` only, never park unconditionally; explicit test.
- **ABA** on `AtomicPtr` CAS loops (free + realloc same address).
  Mitigation: docs + hazard-pointer/epoch reclamation is a separate
  slice; v1 must not imply lock-free structures are easy or safe by
  default.
- **Priority inversion / starvation / convoying** under contention;
  adaptive spinning can make contended cases worse on oversubscribed
  machines. Benchmark contended rows before tuning spin counts.
- **Panic across FFI / thread boundary** and TLS destructor ordering
  during unwind — needs the error-handling slice's decisions first.
- **Scope creep** into async/executors before the primitives are
  proven. The primitives are the gate; everything else waits.
