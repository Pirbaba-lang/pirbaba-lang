# 53 — Runtime Allocator v2: Explicit Allocation, Ownership, OOM, No GC

> **Status: SPECIFICATION / DESIGN ONLY — UNIMPLEMENTED.**
> Nothing in this document exists in the Pirbaba compiler or runtime yet:
> no allocator interface, no `Arena`, no `Box`/`Vec`/`String` ownership
> types, no OOM policy, and no tests or benchmarks have been written or run.
> Every API sketch below is illustrative pseudocode, not frozen Pirbaba
> grammar. Every performance number is a *target to be measured*, not a
> result. Do not cite this file as evidence that any of it works.
>
> Scope of this slice (worker 53/100, v2): explicit allocator model,
> arena / `Box` / `Vec` / `String` ownership, out-of-memory handling,
> and the no-GC guarantee. Spec + design + test plan + acceptance gates,
> judged against C (speed), Rust (memory safety), and Go (compile time),
> per `CHARTER.md`.

---

## 1. Goals

1. **No garbage collector. Ever, in any mode.** No tracing, no reference
   counting by default, no stop-the-world pause, no finalizers, no
   background collector thread. Memory is freed deterministically when
   its owner goes out of scope or its arena is reset/destroyed.
2. **Every heap allocation is explicit and attributable.** Reading code
   (or its types) tells you *that* an allocation can happen, *which*
   allocator serves it, and *who* owns the result. There is no hidden
   allocation in arithmetic, literals, closures, iterators, formatting,
   or error paths unless the signature says so.
3. **Memory-safe as Rust** (charter §3): ownership + borrowing, no null,
   bounds-checked indexing, `unsafe` explicit and quarantined. Safe code
   must not be able to cause use-after-free, double-free, data races on
   allocator state, or out-of-bounds access through any allocator API.
4. **Fast as C** (charter §2): allocation fast paths comparable to
   `malloc`/`free` and to a hand-rolled C arena, measured against
   `gcc -O2`, geomean reported. No claim without numbers.
5. **Compile fast as Go** (charter §4): the allocator abstraction must
   not become a compile-time tax — no heavyweight generics machinery,
   no whole-program analysis requirement, measured compile time.
6. **OOM is a defined, testable behaviour**, not a crash lottery:
   fallible allocation returns an error; infallible allocation aborts
   by a stated policy; partial construction never leaks or corrupts.
7. **Trilingual 1:1:1** (charter §1): every keyword, type, builtin, and
   diagnostic introduced here exists in English, Bangla script, and
   Banglish with identical semantics. No subset, no English-only escape
   hatch. §11 lists the proposed names; they are proposals until the
   trilingual naming pass ratifies them.

## 2. Non-goals (this slice)

- No GC, no `Rc`/`Arc` in the core slice. Shared ownership, if ever
  added, is a separate opt-in library type with visible cost — never
  the default, never inserted by the compiler. (Open question §13.1.)
- No async runtime, no green threads, no scheduler. Allocators must be
  *usable* from threads (§8) but this slice designs no concurrency model.
- No FFI ownership transfer rules beyond the boundary contract in §9.4.
- No custom page allocator / `mmap` policy design beyond the interface
  seam; the global allocator's internals (size classes, bins) are a
  later slice. This slice fixes the *contract*, not the malloc clone.
- No claim about the assembly bootstrap seed's allocator. The seed may
  use a bump pointer internally; the language-level model below is what
  user programs see, and the seed must eventually be expressible in it
  (self-hosting endgame, charter §5).

## 3. Core principles

| # | Principle | Consequence |
|---|-----------|-------------|
| P1 | Allocation is an effect, visible in types/signatures | A function that allocates takes (or captures) an allocator; a function that doesn't, can't. |
| P2 | One owner per allocation | Exactly one value is responsible for freeing each block; ownership moves, it does not copy. |
| P3 | Allocator identity is part of ownership | A block is freed by the allocator instance that made it — enforced by types/lifetimes, not convention. |
| P4 | Failure is a value first, abort second | `try_*` APIs return `Result<_, AllocError>`; convenience APIs abort on OOM by policy (§7). No exceptions, no unwinding through allocator code. |
| P5 | Zero-cost when unused | Code that never allocates links no allocator, pays no runtime init, and carries no allocator parameter it doesn't use. |
| P6 | Deterministic destruction | `Drop` order is lexical and specified (§6.4). No finalizer queue, no resurrection. |
| P7 | `unsafe` is the only way to break the rules | Raw alloc/dealloc, unchecked layout math, and allocator implementation itself are `unsafe`; everything built on them is safe. |

## 4. The allocator interface

### 4.1 `Layout`

Every allocation request is a validated `Layout { size, align }`:

- `align` is a non-zero power of two; `size` is rounded up to `align`
  by the allocator, never by the caller guessing.
- Layout arithmetic (arrays, structs, growth) is **checked**: overflow
  of `size`, `size + align`, or `count * elem_size` is an
  `AllocError::LayoutOverflow`, detected *before* any allocator call.
  This is the classic `malloc(n * sizeof(T))` integer-overflow hole;
  safe Pirbaba must not have it.
- Zero-sized types (ZSTs) and zero-length requests have a defined
  answer: a non-null, correctly aligned dangling pointer that must
  never be dereferenced and whose deallocation is a no-op. Allocators
  are never called for size 0. (Mirrors Rust; avoids C's
  implementation-defined `malloc(0)`.)

### 4.2 Interface sketch (pseudocode, not grammar)

```
trait Allocator {                       // proposed; see §11 for trilingual names
    // Fallible core. Returns a block of at least layout.size bytes,
    // aligned to layout.align, or an error. On error: nothing allocated,
    // no side effects observable to the caller.
    fn allocate(&self, layout: Layout) -> Result<NonNull<u8>, AllocError>

    // UNSAFE: ptr/layout must be exactly a live block from this allocator
    // instance (or a ZST dangling pointer). Safe code never calls this
    // directly; owning types call it from Drop.
    unsafe fn deallocate(&self, ptr: NonNull<u8>, layout: Layout)

    // Grow/shrink. Default: allocate-new + copy min(old,new) + deallocate-old.
    // On failure the OLD block is untouched and still owned by the caller.
    fn grow(&self, ptr, old: Layout, new: Layout) -> Result<NonNull<u8>, AllocError>
    fn shrink(&self, ptr, old: Layout, new: Layout) -> Result<NonNull<u8>, AllocError>

    // Optional: allocate zeroed. Default: allocate + memset.
    fn allocate_zeroed(&self, layout: Layout) -> Result<NonNull<u8>, AllocError>
}

enum AllocError {
    OutOfMemory,        // allocator could not satisfy the request
    LayoutOverflow,     // size/align arithmetic overflowed (pre-check)
    UnsupportedAlign,   // align beyond this allocator's capability
}
```

Design decisions embedded above, each needing ratification:

- **Fallible core, infallible wrappers.** The trait is fallible; §7
  defines which convenience layers abort instead. This is the reverse
  of C (`malloc` returns null, everyone forgets to check) and matches
  Rust's `Allocator` API direction without copying it blindly.
- **`&self`, interior state.** Allocators are shared by reference;
  mutable state lives behind interior synchronization the allocator
  itself provides (§8). Callers never need `&mut Allocator`, which
  would make `Vec` growth borrow-hostile.
- **No `realloc`-in-place promise.** `grow` *may* extend in place
  (arena top-of-stack, global allocator bins) but callers must assume
  the pointer moves. Borrowed views into a growing `Vec` are therefore
  invalidated by the borrow checker, exactly as in Rust.
- **Deallocation takes the layout.** Sized free (like Rust, unlike C)
  enables size-class allocators without header words and makes
  mismatched free a type-level impossibility in safe code.

### 4.3 Allocator kinds shipped in this slice

| Allocator | Behaviour | Free | Thread-safe? | Use |
|-----------|-----------|------|--------------|-----|
| `Global` | Process default; wraps the platform allocator initially, Pirbaba-native later | Per-block | Yes | Default for `Box`/`Vec`/`String` when none specified |
| `Arena` | Bump-allocate from chunks; bulk release | `reset()` / drop only; per-block free is a no-op | No (single-thread) or `SyncArena` variant — §13.2 | Request/frame/phase-scoped data, compiler passes |
| `FixedBuffer` | Bump-allocate from a caller-owned byte slice | `reset()` only; OOM when slice exhausted | No | Embedded, stack buffers, tests, no-heap contexts |
| `Counting` | Wraps another allocator; tracks bytes/blocks live, peak, total | Forwards | As wrapped | Tests, leak checks, budgets (§10) |
| `Failing` | Wraps another; fails the Nth allocation (or all after a budget) | Forwards | As wrapped | OOM injection tests (§10.3) — test-only, not shipped in release stdlib surface |

Rules for all of them:

- An allocator value is itself owned; owning types either borrow it
  with a lifetime (`Box<T, &Arena>`, §5.2) or it is the zero-sized
  `Global`. There is no ambient "current allocator" thread-local magic
  in v2 — explicit means explicit. (If ergonomics later demand a
  scoped default, it must be a visible scope construct, §13.3.)
- Allocator *identity* matters, not just type: two distinct `Arena`
  instances are different allocators. The lifetime/brand mechanism in
  §5.2 is what stops freeing arena A's block into arena B.
- `reset()` on an arena invalidates everything allocated from it;
  the borrow checker must make it impossible to call `reset()` while
  any value borrowed from / owned via that arena is still live.
  This is the single hardest soundness obligation in the slice and
  gets dedicated tests (§10.2).

## 5. Owning types: `Box`, `Vec`, `String`

All three are library types over the allocator interface, not compiler
magic — with one exception: the compiler must know `Drop` and move
semantics to enforce P2/P6. If a type can be written in safe Pirbaba
on top of §4, it must be; `unsafe` is confined to their internals.

### 5.1 `Box<T, A = Global>`

- Owns exactly one heap `T`. `Box::new(v)` (infallible/abort) and
  `Box::try_new(v, alloc) -> Result<Box<T, A>, AllocError>` (fallible).
- Move transfers ownership; the source is statically unusable after
  the move (no null state, no runtime moved-from flag — charter §3
  "no null" applies to moved values too).
- Deref borrows; `Box` never implicitly copies `T`.
- `Drop`: drop `T` first, then deallocate with `Layout::of::<T>()`.
  If `T`'s drop panics/aborts, the block is still freed or the process
  is already aborting — never double-freed (§7.3).

### 5.2 Allocator parameter and lifetimes

```
Box<T>                    // A = Global, no lifetime
Box<T, &Arena>            // block lives in that arena; Box cannot outlive it
Vec<T, &Arena>            // same
String<&Arena>            // same
```

- When `A` borrows an allocator, the owning value carries that
  lifetime; it cannot be returned/stored beyond the allocator's scope.
  This is what makes arena allocation *safe* rather than
  "free everything and pray" (the C arena failure mode).
- When `A = Global` (zero-sized), there is no lifetime and no runtime
  allocator field — `Box<T>` is one pointer, `Vec<T>` is
  ptr+len+cap, `String` is ptr+len+cap. Same layout as Rust/C
  equivalents; no hidden word. Verified by layout tests (§10.1).
- Custom allocator *values* stored by value (e.g. `Vec<T, Counting<Global>>`)
  are allowed where the allocator is cheap/`Copy`-like or itself
  reference-counted by the user; the exact bound is §13.4.

### 5.3 `Vec<T, A = Global>`

- Contiguous, growable, owns its buffer; `len ≤ cap`; elements
  `0..len` initialized, `len..cap` uninitialized and never read/dropped.
- Growth: geometric (factor to be measured, starting hypothesis 2×
  like Rust/Go slices, vs 1.5× for fragmentation); `try_reserve`
  fallible, `push` infallible-abort with `try_push` fallible twin.
  Every infallible mutator has a fallible twin — no exceptions.
- `push` during a live borrow of an element is a compile error
  (borrow checker), not a runtime check and not a dangling pointer.
- Indexing bounds-checked in safe code (charter §3); unchecked access
  is `unsafe get_unchecked`. Bounds-check elision by the optimizer is
  a performance task (§12), not a semantics change.
- `Drop`: drop elements in index order `0..len`, then deallocate.
  If an element's drop aborts, remaining elements are still dropped
  or the process aborts — specified in §7.3, tested in §10.3.
- Slicing borrows (`&[T]`, `&mut [T]`); a slice never owns and never
  frees. No Go-style slice header that secretly retains a huge backing
  array — retention is visible because the owner is visible.

### 5.4 `String<A = Global>`

- Owned, growable, **always valid UTF-8** (invariant maintained by
  construction; unchecked construction is `unsafe`). Byte buffer is a
  `Vec<u8, A>` internally; the UTF-8 invariant is the only addition.
- String literals are `&str` views into static data — **zero
  allocation**, never freed. `String::from(literal)` allocates,
  visibly. No implicit literal→`String` conversion anywhere.
- Concatenation/formatting allocate through an explicit allocator and
  have fallible forms (`try_push_str`, `try_format`-style API TBD by
  the formatting slice; this slice only reserves the OOM contract:
  on failure the destination string is unchanged).
- Bangla text is a first-class test citizen (§10.1): multi-byte UTF-8,
  combining marks, and grapheme-vs-byte-vs-`char` indexing must be
  specified by the string slice, but allocator tests must already use
  Bangla payloads so byte-length ≠ char-count bugs surface here first.
- `str` slicing is bounds- *and* char-boundary-checked in safe code.

### 5.5 What ownership forbids (compile errors, not runtime checks)

Use-after-free, double-free, freeing into the wrong allocator instance,
using a value after move, mutating a `Vec` while borrowed, holding
arena data past `reset()`/arena drop, returning a reference to a local
`Box`'s contents beyond its life, data race on `&mut` through aliasing.
Each gets a compile-fail test (§10.2) — a safety claim without a
rejected-program test is marketing.

## 6. Ownership & lifetime rules (summary contract)

1. **Move by default** for `Box`/`Vec`/`String`; copy only for plain
   data types that own nothing. No implicit deep copy, ever — cloning
   is `.clone()` (infallible) / `.try_clone()` (fallible), visible at
   the call site because it allocates.
2. **Borrow, don't share ownership.** `&T` shared, `&mut T` exclusive;
   the allocator interface itself is the one sanctioned interior-
   mutability exception, and each allocator documents its thread rules.
3. **Allocator outlives allocation.** Enforced by lifetime (§5.2) for
   borrowed allocators; trivially true for `Global`.
4. **Deterministic drop order:** locals in reverse declaration order;
   struct fields in declaration order; `Vec` elements in index order;
   `Box` contents before the block is freed. Specified now because
   arena/`Counting` tests and user RAII (files, locks) will depend on it.
5. **No null, no sentinel.** Absence is `Option<T>`; a moved-from value
   is statically dead, not null. Raw pointers exist only in `unsafe`.

## 7. OOM handling

### 7.1 Two tiers, no third

| Tier | API shape | On OOM | Intended for |
|------|-----------|--------|--------------|
| Fallible | `try_* -> Result<_, AllocError>` | Error value; **all pre-existing state unchanged** | Servers, parsers, anything that can degrade, arena/`FixedBuffer` users (OOM there is routine, not fatal) |
| Infallible | `Box::new`, `Vec::push`, `String::push_str`, `clone` | **Abort the process** via the OOM handler (§7.2) | Application code where OOM is unrecoverable — the Go/Rust-default posture, but chosen per call site, not imposed |

There is no exception/unwind tier and no null-return tier in safe code.
C's "check every malloc or else" and C++'s `bad_alloc` unwinding
through destructors are both explicitly rejected: the first is
forgotten, the second makes every `Drop` a partial-failure puzzle.

### 7.2 The abort path

- Default handler: write a diagnostic (requested size/align, allocator
  kind — in the user's language, §11) to stderr, then abort
  (`SIGABRT` equivalent). No allocation inside the handler itself;
  no stdio buffering that allocates.
- The handler is replaceable once at program start (before `main`'s
  first allocation) for embedded/test contexts; it must not return.
  If it returns anyway, the runtime aborts. It is never invoked for
  fallible-tier failures.
- Abort is *not* a panic: no unwinding, no destructors run. Code that
  needs cleanup-on-OOM must use the fallible tier. This is stated
  bluntly in docs because it surprises people coming from C++/Rust-panic.

### 7.3 Partial construction & failure atomicity

- `try_*` operations are **strong-guarantee**: on error, every input
  value is exactly as before the call (a failed `try_push` leaves the
  `Vec` bit-identical; a failed `try_reserve` keeps the old buffer).
- Multi-allocation construction (e.g. building a `Vec<Box<T>>`,
  `String` formatting) either completes or frees everything it
  allocated along the way. Leaking on the error path is a bug with a
  `Counting`-allocator test (§10.3), not an acceptable simplification.
- `grow` failure leaves the old block valid (§4.2). `shrink` failure
  is allowed to be a no-op success-with-old-block only if documented
  per allocator; default is error + old block intact.
- `Drop` never allocates and never fails. A `Drop` impl that needs
  memory is a design error the docs call out; the compiler cannot
  enforce it in v2, so it is a lint candidate (§13.5).

### 7.4 Layout overflow is OOM's sibling

`LayoutOverflow` (§4.1) follows the same tiers: fallible APIs return
it; infallible APIs abort with a distinct diagnostic ("allocation size
overflow" ≠ "out of memory" — different bug, different message, all
three languages).

## 8. Threading contract

- `Global` is thread-safe. `Arena`/`FixedBuffer` are single-threaded
  by default and are **not** `Send`/`Sync` unless a synchronized
  variant is explicitly chosen — sending an arena to another thread
  while values borrow from it must not compile.
- `Box<T, A>` is `Send` iff `T: Send` and `A` permits cross-thread
  free; `Vec`/`String` likewise. Freeing on a different thread than
  allocation is legal for `Global` (as in C/Rust) and illegal-by-type
  for a non-`Sync` arena.
- No allocator in this slice spawns threads, registers `atexit`
  handlers, or touches TLS beyond what the platform allocator does.
  (Contrast Go: GC worker threads exist whether you allocate or not —
  P5 forbids that here.)

## 9. Interop & platform contract

1. **Alignment:** requests up to at least 16 bytes (x86-64 `max_align`)
   always supported by `Global`; larger alignments (SIMD, pages) either
   supported or `UnsupportedAlign` — never silently under-aligned.
2. **Zeroed memory:** `allocate_zeroed` really zeroes, including on
   `grow` of the new region where the API promises it. No info leak
   from recycled heap in safe APIs.
3. **No uninitialized reads** in safe code; `Vec` spare capacity and
   `Box` construction never expose uninit bytes as `T`.
4. **FFI boundary:** memory handed to C is allocated by `Global` (or a
   documented C-compatible allocator) and freed by the side the header
   contract names; Pirbaba `Box`/`Vec`/`String` layout is *not* a C ABI
   and must not be passed by value to C. Raw pointer + len + cap
   decomposition is `unsafe` and manual. Full FFI slice owns the details.
5. **Bootstrap honesty:** until the self-hosted runtime exists, `Global`
   is expected to wrap the platform `malloc`/`free` (or the seed's
   allocator). That is an implementation detail behind §4.2, not a
   semantic promise — programs must not depend on `malloc` behaviours
   (e.g. `malloc(0)`, usable-size, arena trimming).

## 10. Test plan

No tests exist yet. This is the plan they will be judged against;
"implemented" means these pass, not that code was written.

### 10.1 Unit / contract tests

- Layout: overflow cases (`usize::MAX` count, align rounding), ZST
  allocation/deallocation, size-0 `Vec`/`String` never call allocator
  (assert via `Counting` = 0 calls).
- Type layouts: `size_of(Box<T>) == size_of(ptr)`,
  `Vec<T>`/`String` = 3 words with `Global`; no hidden allocator word.
- `Arena`: alignment of every allocation (1..=64), chunk-boundary
  growth, `reset` reuses memory (same addresses), huge single request
  (> chunk) gets dedicated chunk, `FixedBuffer` exact-fit and one-byte-over.
- `Vec`: growth sequence, `try_reserve` exactness, shrink, insert/remove
  shifting, drop order of elements (instrumented `Drop` counters).
- `String`: UTF-8 invariant under push/insert/truncate; Bangla payloads
  (e.g. "বাংলা", combining sequences) round-trip byte-exact; slicing on
  non-char-boundary is rejected, not UB.
- Drop order: locals, fields, `Vec` elements, nested `Box<Vec<String>>`.

### 10.2 Compile-fail (safety) tests

Each must be rejected with a diagnostic in all three languages (§11):
use-after-move, use-after-free via arena `reset` with live borrow,
returning arena data past arena scope, freeing into wrong arena
instance, `Vec` mutation during element borrow, sending non-`Sync`
arena across threads, dereferencing `Option` without check (no-null),
unchecked indexing in safe code. A test harness that only checks
"it failed" is insufficient — it must check the *right* diagnostic,
else we cannot tell safety from a parser bug.

### 10.3 OOM / failure-injection tests

- `Failing` allocator fails allocation #k for k = 1..N over a workload
  (build `Vec<Box<String>>`, format a `String`, clone a tree): for
  every k, fallible APIs return `OutOfMemory`, prior state is intact
  (strong guarantee), and `Counting` shows **zero leaked bytes/blocks**
  after cleanup. This is the highest-value test suite in the slice.
- Infallible tier under `Failing`: process aborts with the OOM
  diagnostic (subprocess test), does not segfault, does not hang,
  does not print a half-written message.
- `grow` failure keeps old buffer readable and owned; `FixedBuffer`
  exhaustion is `OutOfMemory`, never overflow into adjacent memory
  (guard-page / canary test in the harness).

### 10.4 Property / fuzz / sanitizer tests

- Model-based property test: random alloc/free/grow sequences against
  each allocator vs a reference model; no overlap of live blocks,
  alignment always honoured, contents preserved across `grow`.
- Fuzz the safe API surface (`Vec`/`String` op sequences) — safe code
  must never crash; crashes are soundness bugs, severity-zero.
- CI runs the suite under AddressSanitizer + UBSan (and ThreadSanitizer
  for `Global` concurrency tests) on the C-ABI test harness, plus
  valgrind or equivalent leak check where available. Per workspace
  law, verification is CI's verdict on the exact commit — local runs
  are not proof.

### 10.5 Benchmarks (see §12 for criteria)

Allocation microbenchmarks + realistic workloads, always three-way:
Pirbaba vs C (`gcc -O2`) vs Rust (release), with Go where the
comparison is meaningful (GC pressure workloads), plus compile-time
measurement of the same programs.

## 11. Trilingual naming (proposed, unratified)

Charter §1: 1:1:1, no subset. Proposed names — semantics identical,
only the surface word changes; the naming pass may replace any of
these, but may not ship fewer than three.

| Concept | English | Bangla (বাংলা) | Banglish |
|---------|---------|----------------|----------|
| allocator (trait/type) | `Allocator` | `বরাদ্দকারী` | `Boraddokari` |
| arena | `Arena` | `ময়দান` | `Moydan` |
| box | `Box` | `বাক্স` | `Baksho` |
| vector | `Vec` | `তালিকা` | `Talika` |
| string | `String` | `লেখা` | `Lekha` |
| allocate | `allocate` | `বরাদ্দ_করো` | `boraddo_koro` |
| deallocate | `deallocate` | `মুক্ত_করো` | `mukto_koro` |
| out of memory | `OutOfMemory` | `স্মৃতি_শেষ` | `SmritiShesh` |
| layout overflow | `LayoutOverflow` | `আকার_উপচে_গেছে` | `AkarUpcheGeche` |
| try (fallible prefix) | `try_` | `চেষ্টা_` | `chesta_` |
| reset (arena) | `reset` | `আবার_শুরু` | `abar_shuru` |
| drop | `Drop` | `ফেলে_দাও` | `FeleDao` |

Diagnostics in scope: OOM abort message, layout-overflow abort
message, use-after-move, arena-lifetime escape, wrong-allocator free,
bounds-check failure. Each needs all three wordings before the slice
is "done" — an English-only diagnostic is a charter violation, not a
TODO. (Bangla/Banglish spellings above are drafts for native-speaker
review; correctness of the *words* is part of acceptance, §12.4.)

## 12. Acceptance criteria

The slice is accepted only when **all** of 12.1–12.4 hold on the same
commit, verified in CI. Until then its status remains UNIMPLEMENTED.

### 12.1 Correctness & safety (Rust bar)

- [ ] §10.1–10.4 suites green in CI, including ASan/UBSan/TSan legs.
- [ ] OOM injection (§10.3): zero leaks, strong guarantee, for every k.
- [ ] Compile-fail suite (§10.2) rejects every listed program with the
      specified diagnostic — no safe program in the suite can produce
      UAF/double-free/data-race/OOB. (This is the "memory-safe as Rust"
      claim, scoped honestly: it covers this slice's APIs, not the
      whole future language.)
- [ ] No GC: binary inspection + runtime audit shows no collector,
      no finalizer queue, no background threads (§8); allocation-free
      program links no allocator (P5) — checked by symbol/size test.

### 12.2 Runtime speed (C bar)

Methodology (fixed now, so numbers can't be gamed later): same machine,
same workloads, `gcc -O2` C baseline, Rust `--release` reference,
median of ≥ 9 runs, geomean across workloads reported with per-workload
table — never geomean alone.

Workloads: (a) alloc/free churn mixed sizes, (b) arena bump + reset
(compiler-pass-like), (c) `Vec` push-growth to 10⁶, (d) `String`
build-by-append (incl. Bangla text), (e) tree build/drop
(`Box` nodes), (f) long-lived + short-lived mix (fragmentation probe).

Targets (to ratify before implementation; missing them is reported,
not redefined away):

- [ ] Geomean runtime ≤ **1.10× C** equivalent (malloc/arena/`realloc`
      hand-written) across (a)–(f).
- [ ] Geomean runtime ≤ **1.05× Rust** equivalent (`Box`/`Vec`/`String`,
      default allocator) — parity expected, since the model is the same;
      a large gap means our codegen, not the design, is at fault.
- [ ] Arena allocation fast path within **1.10×** of a C bump-pointer
      arena (it is ~5 instructions; anything slower is a bug).
- [ ] Peak RSS ≤ C equivalent + 10% on (f); no Go-style heap-goal
      headroom (contrast: Go deliberately trades ~2× heap for GC CPU).
- [ ] Zero allocation in operations specified allocation-free
      (literal `&str`, slicing, iteration) — `Counting`-asserted in tests.

### 12.3 Compile time (Go bar)

- [ ] Clean-build compile time of the §12.2 workload programs ≤
      **2× Go** (`go build`) on the same machine for equivalent programs,
      trending to ≤ 1× as the compiler matures; absolute seconds and
      lines/sec reported every step (charter §4).
- [ ] Adding allocator-generic code (`Vec<T, &Arena>` vs `Vec<T>`) does
      not cause superlinear compile-time growth: measured with 1/4/16
      distinct allocator instantiations; monomorphization cost is
      reported, and if it breaks the Go bar, the fallback design
      (type-erased allocator vtable for cold paths) is §13.6.
- [ ] Incremental/no-op rebuild time measured and reported (Go sets
      the expectation users will compare against).

### 12.4 Trilingual & docs bar

- [ ] Every name/diagnostic in §11 exists in all three languages with
      identical semantics; a test compiles the same program in EN,
      Bangla, and Banglish and asserts identical behaviour/output.
- [ ] Bangla/Banglish wording reviewed for correctness (not
      machine-translated placeholders).
- [ ] User-facing docs state the OOM tiers (§7), drop order (§6.4),
      and no-GC guarantee plainly, in all three languages, with the
      abort-is-not-a-panic warning.

## 13. Open questions (need rulings before/during implementation)

1. Shared ownership (`Rc`/`Arc`): library-only later, or never?
   (This slice assumes: not core, not implicit, decision deferred.)
2. `SyncArena`: lock-based variant, or per-thread arenas only?
3. Scoped default allocator ergonomics vs always-explicit parameter —
   does explicitness survive contact with real programs, or does a
   visible `with_allocator` scope get added? (Never thread-local magic.)
4. Allocator-by-value bounds (§5.2): which allocator types may be
   stored in `Vec<T, A>` by value vs borrowed-only?
5. `Drop`-allocates lint: warning, error, or documented-only?
6. Monomorphization vs vtable erasure for allocator generics if the
   Go compile-time bar (§12.3) is missed.
7. `Vec` growth factor 2× vs 1.5× — decide from §12.2(f) fragmentation
   numbers, not taste.
8. Global allocator endgame: wrap platform `malloc` indefinitely, or
   Pirbaba-native size-class allocator once self-hosted? (Interface
   §4.2 must make this a non-breaking swap.)
9. Panic policy interaction: does Pirbaba have panics at all, and if
   so do they unwind through `Drop`? §7 assumes abort-only for OOM;
   the panic slice must not silently change §7.3 guarantees.

## 14. Honest status

- **Implemented: nothing.** No code, no tests, no benchmarks, no
  measurements. The repo at time of writing is a charter + empty
  directories; this file is design intent.
- **Not yet decided:** §13 in full; §11 names unratified; §12.2/12.3
  thresholds proposed, not agreed.
- **Next step when this slice is picked up:** ratify §13.1–13.4 and
  the §12 thresholds, then implement in order — `Layout` + `Global`
  → `Box` → `Vec` → `String` → `Arena`/`FixedBuffer` →
  `Counting`/`Failing` + §10.3 — each step CI-verified with the
  C/Rust/Go numbers reported, per charter. Bootstrap only, then ask
  the user for suggestion (charter §6).
