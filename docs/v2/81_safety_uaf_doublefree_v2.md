# 81 — Safety: Use-After-Free and Double-Free (v2)

| Field | Value |
|---|---|
| Worker / slice | 81 / 100 |
| Status | **SPEC ONLY — UNIMPLEMENTED** |
| Repository state at writing | Restart skeleton: charter/README and empty `asm/`, `bench/`, `docs/`, `tests/` directories; no compiler, checker, runtime, allocator, or safety tests exist |
| Guarantee claimed today | **None.** Nothing in this document is evidence that Pirbaba currently rejects, panics on, or prevents anything |
| Charter anchors | Memory-safe as Rust; fast as C (measured vs `gcc -O2`); compile-fast as Go (measured); English = Bangla script = Banglish 1:1:1 |

> Code fragments below are **illustrative pseudocode**, not normative `.prr`
> syntax. No Pirbaba syntax, ownership model, or diagnostic wording is defined
> by the restart skeleton, so none is invented here as if it already existed.
> Diagnostic codes and test IDs in this document are proposals for the
> implementation to adopt or explicitly replace.

## 1. Purpose

Define the safety contract and the test evidence required before Pirbaba may
claim that **safe Pirbaba code cannot commit use-after-free (UAF) or
double-free**, and define how that claim is checked against the charter's
three reference points:

- **Rust** — the safety bar: safe code is memory-safe; UAF/double-free are
  prevented statically where possible and by checked runtime mechanisms
  (e.g. reference counting, borrow flags) where not.
- **Go** — the managed-safety / compile-speed bar: safe Go has no manual
  `free`, so UAF/double-free do not arise; invalid dynamic operations fail
  with a defined runtime panic, not memory corruption. Pirbaba compile time
  is measured against Go.
- **C** — the performance bar only: C permits UAF/double-free as undefined
  behaviour, so C is **never** the safety oracle. C (`gcc -O2`) is the
  runtime-performance baseline, and C examples below show the bug class,
  not an acceptable outcome.

## 2. The safe-code guarantee (target, not current fact)

### 2.1 Statement

For any program that:

1. contains no `unsafe` block, raw-pointer dereference, or unchecked
   foreign-function interface (FFI) call, and
2. links only libraries whose own unsafe internals uphold their documented
   invariants,

the implementation must guarantee all of the following:

- **G1 — No use-after-free.** No read, write, method call, field access,
  iteration, or destructor run ever touches storage whose owner has already
  been dropped/freed, moved-from in a way that ended its lifetime, or
  reallocated away.
- **G2 — No double-free.** Every allocation is released **at most once**,
  and every owning value's destructor runs **at most once**, on every path:
  normal scope exit, early return, error propagation, panic unwinding,
  cancellation, and container teardown.
- **G3 — Exactly-once cleanup.** An owning value that is still live when
  its scope ends (normally or via panic) is dropped **exactly once**,
  unless it was moved out or deliberately leaked through an explicit,
  documented leak operation. A leak is a resource bug, not a safety
  violation; a double drop is a safety violation.
- **G4 — Defined failure, never corruption.** Where a violation is
  statically provable, compilation is **rejected**. Where it is only
  dynamically detectable (stale generational handle, runtime borrow flag,
  debug-allocator detection), execution **panics deterministically** with a
  named diagnostic before any invalid memory access. Silent continuation,
  garbage results, heap corruption, and segmentation fault are all
  **failures of this specification**, including in tests that "expected a
  crash".
- **G5 — No false-positive escape hatch.** Valid programs in the positive
  control set (§6.3) must compile and run correctly. Rejecting everything,
  or rejecting all programs that use ownership, does not satisfy this spec.

### 2.2 Scope boundaries

- **Unsafe code voids G1–G4 inside its boundary.** Raw pointer arithmetic,
  manual `dealloc`, transmute/reinterpret casts, and FFI are unsafe
  operations. The compiler must still (a) require them to be syntactically
  marked unsafe, (b) reject them in safe context, and (c) in debug builds,
  run the checked allocator (§5.5) so that a double-free or UAF committed
  through unsafe code is caught as a panic where detectable. Unsafe code
  that breaks its invariants may still corrupt memory; the spec requires
  that this be *attributable* to the unsafe block, never to safe code.
- **Leaks are out of scope for G2/G3** except where a test asserts
  exactly-once drop. Reference cycles, `forget`-style leaks, and
  process-lifetime allocations must not be reported as double-free.
- **Use-after-move is in scope** as the static form of UAF: a moved-from
  owner no longer owns the allocation, so using it is either rejected or,
  for dynamically tracked values, panics.
- **Data races are in scope only insofar as they can cause UAF/double-free**
  (e.g. two threads dropping one owner). Full data-race freedom is a
  separate slice; this slice requires that sharing a non-thread-safe owner
  across threads be rejected, because that is a direct double-drop path.
- **Allocator failure (out of memory)** must not become double-free: a
  failed allocation/reallocation leaves prior ownership unchanged or
  propagates an error/panic with prior values dropped exactly once.

## 3. Bug-class definitions

| Term | Definition for this slice |
|---|---|
| Use-after-free | Any access through a pointer, reference, slice, iterator, handle, or captured variable after the owning allocation was freed, dropped, or reallocated |
| Double-free | Releasing the same allocation, or running the same owner's destructor, more than once — including via two owners, shallow copy, container + element, or cleanup-path duplication |
| Dangling reference | A reference/borrow that outlives its owner (returning a reference to a local, storing a borrow past scope end, closure capturing a dropped owner) |
| Stale handle | A generational/index handle whose slot was freed and possibly reused; generation mismatch must be detected |
| Invalidated iterator/slice | A view into a container used after the container freed or reallocated its buffer (push/resize/clear/remove) |
| Drop flag | Compiler-generated state recording whether a conditionally moved/dropped value still needs dropping; the mechanism that makes G2/G3 hold on branching paths |

## 4. Outcome classification (normative)

Every test case, and every real program, falls into exactly one class:

| Class | Meaning | Required evidence |
|---|---|---|
| **REJECT** | Statically provable violation; compilation fails | Non-zero compiler exit, named diagnostic code (§5.6), source span at the offending use, no executable produced/run |
| **PANIC** | Dynamically detected violation; execution stops in a defined way | Named panic diagnostic, defined non-zero exit status distinct from a signal death, no output/side effects after the fault point, cleanup of live values exactly once |
| **OK** | Valid program | Compiles, runs, produces the specified output, allocator ledger balanced (§6.4) |
| **UNSAFE-ONLY** | Operation permitted only inside `unsafe` | Rejected in safe context; inside unsafe, debug allocator detects double-free/UAF as PANIC where detectable |

Rules that prevent cheating the oracle:

- A segmentation fault, bus error, heap-corruption abort from the C library,
  or sanitizer report is **never** an acceptable PANIC outcome. It is a
  spec failure recorded as such.
- A REJECT with the wrong diagnostic code, or a span pointing at an
  unrelated line, is a partial failure: safety held, diagnosability did not.
- A PANIC test must assert the panic happens **before** the invalid access:
  the guarded side effect after the fault point must not occur, and the
  drop counters of unrelated live values must show exactly-once cleanup.
- The same classification must hold at every optimisation level offered
  (at minimum unoptimised and `-O2`-equivalent). An optimiser must not
  delete a safety check, resurrect a freed value, or turn a PANIC into
  silent success.

## 5. Design requirements

These are requirements on a future implementation, ordered so each layer
can be built and tested independently. None exists today.

### 5.1 Ownership and move semantics (static layer)

- Every allocation has exactly one owner at a time. Assignment, argument
  passing, and return **move** ownership for non-copy types; the source is
  thereafter unusable (REJECT on use).
- Owning types are not implicitly copyable. A shallow/bitwise copy of an
  owner is REJECT unless the type is declared copyable and owns no resource.
- There is **no explicit `free` in safe code**. Release happens by scope
  exit or by an explicit consuming `drop(value)` that moves the value.
  Manual deallocation of raw memory is unsafe-only. This removes the
  classic C double-`free` shape from safe code by construction.
- Partial moves (moving one field out of a struct) mark that field moved;
  using the whole struct or the moved field afterwards is REJECT; dropping
  the remainder drops only the unmoved fields, exactly once.
- Self-assignment of an owner (`x = x`, container `push` of its own
  element) must be a no-op or a defined move, never free-then-use.

### 5.2 Borrows and lifetimes (static layer)

- A borrow (reference, slice, iterator) may not outlive its owner:
  returning a reference to a local, storing a borrow in a longer-lived
  structure, or capturing a borrow in a closure that outlives the owner is
  REJECT.
- While a mutable borrow is live, the owner may not be moved, dropped,
  resized, or mutably borrowed again; while any borrow is live, the owner
  may not be freed or reallocated. Container growth that reallocates must
  therefore either be REJECT while views exist or use a design where views
  are handles checked at runtime (§5.4).
- No null references in safe code; absence is an option/result type whose
  empty case must be handled, so "use after free via null check bypass"
  has no safe-code spelling.

### 5.3 Drop elaboration (static + codegen layer)

- The compiler emits drop flags for values that are conditionally moved,
  conditionally initialised, or moved in one branch of a conditional/loop.
  Every path — including early return, error propagation (`?`-style), and
  panic unwinding — drops each live owner exactly once.
- Loop bodies that move a value must reinitialise it before the next
  iteration or be REJECT; the second iteration must never observe the
  moved-from state.
- Panic unwinding runs destructors of live values exactly once. A panic
  inside a destructor during unwinding escalates to a defined abort with a
  named diagnostic; it must not re-run destructors or double-free.
- If an abort-on-panic mode is offered, it must be an explicit build
  option; tests state which mode they assert, and abort mode makes no
  exactly-once-cleanup claim beyond OS process teardown.

### 5.4 Shared ownership and handles (runtime layer)

- Reference-counted shared ownership (single-threaded and atomic variants
  as distinct types): the allocation is freed when the count reaches zero,
  exactly once, even under concurrent release of the atomic variant.
  Sharing the non-atomic variant across threads is REJECT.
- Weak references never keep the allocation alive and never dangle:
  upgrading a weak reference whose owner is gone yields the empty option
  (checked API) — not a panic, not a dangling pointer.
- Generational arena/handle APIs: a handle carries index + generation.
  Checked access to a stale handle returns empty/error; asserting access
  PANICs with `P-UAF-001`. Removing an already-removed handle returns
  empty/error (checked) or PANICs (asserting) and must never drop the
  element twice, even if the slot was reused by a new element.
- Runtime borrow flags (interior mutability): a second mutable borrow, or
  a borrow held across a freeing mutation, PANICs deterministically
  instead of aliasing freed memory.

### 5.5 Checked debug allocator (defence in depth)

- Debug builds route allocation through a checked allocator that records
  live allocations, poisons freed memory, quarantines freed blocks before
  reuse, and detects double-free and write-after-free, reporting them as
  PANIC with allocation/free site information.
- The checked allocator is a **test/debug net, not the guarantee**: safe
  code must be safe with it disabled (release build), because G1/G2 rest
  on §§5.1–5.4. Tests therefore run in both modes (§6.4); a case that only
  passes with the checked allocator enabled is a failure.
- Release builds may keep cheap checks (generation checks, borrow flags)
  that are part of the language semantics; their cost is measured under
  §7, not assumed away.

### 5.6 Diagnostics (trilingual, 1:1:1)

Proposed stable, language-independent codes. The code and span are
identical in all three languages; the message text must exist in English,
Bangla script, and Banglish before the diagnostic is considered shipped —
a diagnostic in only one language is an acceptance failure (charter rule 1).

| Code | Class | Meaning |
|---|---|---|
| `E-UAF-001` | REJECT | Use of moved-from value |
| `E-UAF-002` | REJECT | Use after explicit `drop`/consuming release |
| `E-UAF-003` | REJECT | Borrow outlives owner / dangling reference |
| `E-UAF-004` | REJECT | View (slice/iterator) used after container mutation that may reallocate |
| `E-DF-001` | REJECT | Double drop / double consuming release of one owner |
| `E-DF-002` | REJECT | Implicit copy of a non-copy owning type |
| `E-DF-003` | REJECT | Sharing a non-thread-safe owner across threads (double-drop path) |
| `E-UNSAFE-001` | REJECT | Unsafe operation (raw deref, manual dealloc, FFI) outside `unsafe` |
| `P-UAF-001` | PANIC | Stale generational handle (asserting access) |
| `P-UAF-002` | PANIC | Runtime borrow-flag violation |
| `P-DF-001` | PANIC | Checked allocator detected double-free |
| `P-UAF-003` | PANIC | Checked allocator detected access to poisoned/freed block |

Each diagnostic must name the value, the site where ownership ended
(move/drop/free), and the site of the offending use. Message wording in
the three languages is **not** specified here and must not be machine-
invented at implementation time without review; codes above are the
contract tests assert on.

## 6. Test design

No tests exist today. This section specifies the corpus to build; creating
it is future work, not part of this document.

### 6.1 Corpus layout (proposed)

```text
tests/safety/
  uaf/            # REJECT and PANIC use-after-free cases
  double_free/    # REJECT and PANIC double-free cases
  positive/       # OK controls that must compile and run
  unsafe_boundary/# UNSAFE-ONLY cases
  harness/        # runner, allocator-ledger checks, expected-outcome files
```

Each case is a single self-contained program plus a machine-readable
expectation: test ID, class (REJECT/PANIC/OK/UNSAFE-ONLY), expected
diagnostic code, expected stdout, expected exit status, optimisation
levels to run, and whether the checked allocator is on. Expectations are
asserted exactly; "crashed somehow" is not an expectation.

### 6.2 Negative cases (minimum set)

Use-after-free — REJECT unless marked PANIC:

| ID | Scenario |
|---|---|
| UF-01 | Use owner after move into a function; use the new owner instead is POS-01 |
| UF-02 | Use value after explicit consuming `drop(value)` |
| UF-03 | Return reference to a local owner |
| UF-04 | Store borrow in a struct/collection that outlives the owner |
| UF-05 | Closure captures owner by reference, owner dropped, closure called |
| UF-06 | Slice/iterator into container, container grows (realloc), slice used |
| UF-07 | Element reference held across `clear`/`remove` of its container |
| UF-08 | Conditional drop in one branch, unconditional use after the branch |
| UF-09 | Move inside loop, use in next iteration without reinitialisation |
| UF-10 | Use after error-propagation path dropped the value |
| UF-11 | Partial move of a field, then use of the whole struct |
| UF-12 | Asserting access through stale generational handle — PANIC `P-UAF-001` |
| UF-13 | Mutable borrow held across a freeing mutation via interior mutability — PANIC `P-UAF-002` |
| UF-14 | Async/task captures owner, owner dropped before task resumes (when async exists; until then this case is listed as blocked, not skipped silently) |
| UF-15 | Destructor of one value accesses a sibling already dropped (drop-order case) |

Double-free — REJECT unless marked PANIC:

| ID | Scenario |
|---|---|
| DF-01 | `drop(x)` twice |
| DF-02 | Move `x` to `y`, then drop both `x` and `y` |
| DF-03 | Implicit copy of owning type, drop both copies (`E-DF-002`) |
| DF-04 | Container owns element; element also dropped separately |
| DF-05 | Early return inside a block plus scope-exit cleanup of same owner |
| DF-06 | Error path and success path both drop the same owner (drop-flag case) |
| DF-07 | Panic unwinding through nested owners; each destructor exactly once |
| DF-08 | Panic inside a destructor during unwinding; defined abort, no re-drop |
| DF-09 | Self-assignment `x = x`; container pushes its own element |
| DF-10 | Double remove from generational arena, slot reused between removes — checked API returns empty, asserting API PANICs, element dropped once |
| DF-11 | Reference-counted owner released concurrently from two threads (atomic variant): freed exactly once; non-atomic variant shared across threads REJECT `E-DF-003` |
| DF-12 | Reallocation failure path: old buffer neither leaked-into-double-free nor freed twice |
| DF-13 | Manual dealloc of same pointer twice inside `unsafe`, checked allocator on — PANIC `P-DF-001`; same code in safe context REJECT `E-UNSAFE-001` |
| DF-14 | Closure and its captured owner both dropped (capture ownership counted once) |
| DF-15 | Conditional move in one branch, scope-exit drop after branch (drop-flag case) |

### 6.3 Positive controls (must compile and run — anti-over-rejection)

| ID | Scenario |
|---|---|
| POS-01 | Move owner to new binding/function, use new owner, drop once |
| POS-02 | Borrow ends, then owner mutated/dropped |
| POS-03 | Conditional move in one branch with use only on the path where the value is live, or reinitialisation on the other path |
| POS-04 | Loop that moves and reinitialises each iteration |
| POS-05 | Container growth with no live views; views created after growth |
| POS-06 | Weak reference upgrade after owner death returns empty; program continues |
| POS-07 | Checked stale-handle access returns empty; program continues |
| POS-08 | Reference-counted sharing: many clones dropped, allocation freed once at last drop |
| POS-09 | Partial move, then use of remaining fields, remainder dropped once |
| POS-10 | Deliberate documented leak: no double-free reported, ledger shows the leak as intentional |
| POS-11 | Self-assignment and container self-push produce correct values |
| POS-12 | Error propagation where each owner is dropped exactly once and the error value is usable |

### 6.4 Harness and oracle requirements

- **Isolation:** each case compiles/runs in its own process with a timeout;
  a hang is a failure, not a pass.
- **Allocator ledger:** test programs use instrumented owners (drop
  counters) and/or the checked allocator so the harness asserts, per case:
  allocations = frees + intentional leaks, and each instrumented
  destructor ran the expected number of times (0 or 1, never 2).
- **Both build modes:** every case runs with the checked allocator on
  (debug) and off (release), and at unoptimised and `-O2`-equivalent
  levels. Classification must be identical in all four combinations,
  except DF-13/checked-allocator PANICs, which are debug-only by design
  and labelled as such.
- **Sanitizer cross-check:** where the backend permits (e.g. a C/LLVM
  backend), positive and PANIC cases also run under AddressSanitizer/
  UndefinedBehaviorSanitizer or Valgrind; any sanitizer report is a spec
  failure even if the program "worked". Sanitizer cleanliness is
  supporting evidence, never a substitute for the classification asserts.
- **Determinism:** PANIC cases assert the exact diagnostic code and that
  stdout contains the pre-fault marker and not the post-fault marker.
  Threaded case DF-11 runs a fixed, seeded schedule plus a bounded
  repetition count; flaky passes are failures.
- **Fuzz/mutation layer (later phase):** generated programs mixing
  move/drop/borrow/container operations, checked against the ledger
  invariant (no double drop, no poisoned access) rather than expected
  output. A fuzzer-found violation becomes a permanent named regression
  case before it is fixed.
- **No silent skips:** a case that cannot run yet (e.g. UF-14 before
  async exists) is reported as BLOCKED with the missing feature named.
  The suite summary reports pass / fail / blocked counts separately;
  blocked cases block any "guarantee met" claim for their area.

## 7. Verification against C / Rust / Go criteria

The charter requires every step to be verified against all three. For this
slice that means three different kinds of evidence; conflating them (e.g.
using C behaviour as a safety expectation) is an error.

### 7.1 Safety vs Rust (the bar)

- For each REJECT case, an equivalent Rust program (safe code) must also
  be rejected by `rustc`, or the difference must be documented as a
  deliberate Pirbaba divergence with a safety argument. For each PANIC
  case, the Rust analogue (e.g. `RefCell` borrow panic, stale index into
  a slab) must panic or return empty on the checked API.
- For each positive control, the Rust equivalent must compile and run,
  confirming Pirbaba is not over-rejecting relative to Rust.
- The claim allowed after acceptance (§8) is exactly: "safe Pirbaba code
  has the same UAF/double-free guarantee as safe Rust code, for the
  feature set covered by the corpus." Broader claims require broader
  corpus coverage.

### 7.2 Safety and compile time vs Go

- Safe Go has no manual free and a garbage collector, so the Go analogue
  of each negative case either cannot be written or fails with a defined
  panic (nil dereference, index out of range, concurrent map access).
  Pirbaba must match the *outcome class* (defined failure, no corruption)
  without being required to adopt a GC.
- Compile time: the safety checker (ownership/borrow/drop elaboration)
  must be measured as part of whole-program compile time on a fixed
  benchmark set, reported next to `go build` time for equivalent programs
  on the same machine. Checker complexity must be near-linear in program
  size; a super-linear blow-up on the corpus is a defect to report, not
  hide. **No numeric compile-time claim exists until these measurements
  are taken**; the acceptance gate is that they are taken, published with
  the results, and compared — a threshold ratio is to be ratified by the
  user once a baseline exists, not invented in this spec.

### 7.3 Performance vs C

- Runtime cost of the safety mechanisms that remain in release builds
  (reference counts, generation checks, borrow flags, drop flags) is
  measured on allocation/ownership-heavy benchmarks against equivalent C
  compiled with `gcc -O2`, same machine, geomean reported per charter.
  Benchmarks must include the positive-control patterns (moves, container
  growth, shared ownership) so the cost of safety is measured where it is
  actually paid.
- Static checks (§§5.1–5.3) should cost nothing at runtime; if a benchmark
  shows a static-check cost, that indicates a codegen defect (e.g. a drop
  flag that should have been optimised away) and is reported as such.
- As with compile time: **no "fast as C" claim for this slice until
  numbers exist.** The gate is measured-and-reported geomean vs `gcc -O2`
  with the benchmark set named; any parity threshold is ratified from
  real baselines, not asserted here.

### 7.4 Reference bug shapes (for test authors)

The C shapes the corpus must make impossible in safe Pirbaba:

```c
char *p = malloc(n); free(p); p[0] = 'x';        /* UAF        */
char *p = malloc(n); free(p); free(p);           /* double-free */
char *p = malloc(n); char *q = p; free(p); free(q); /* aliased owner */
```

The Rust shapes the corpus mirrors:

```rust
let v = vec![1, 2, 3];
let w = v;
// println!("{:?}", v);        // REJECT: use of moved value (UF-01)
let r = &w[0];
// drop(w); println!("{r}");   // REJECT: borrow outlives owner (UF-03/04)
```

These are illustrations of the bug class and the target behaviour in
other languages. They are not Pirbaba programs and prove nothing about
Pirbaba.

## 8. Acceptance criteria

This slice is **done** only when all of the following hold, with evidence
linked from the implementing change. Until then its status remains
UNIMPLEMENTED and no safety claim may be made for Pirbaba.

1. **Corpus exists and runs:** UF-01…UF-15, DF-01…DF-15, POS-01…POS-12
   implemented as executable cases with machine-readable expectations
   (§6.1), or a case is explicitly BLOCKED on a named missing feature.
2. **Classification exact:** every non-blocked case produces its specified
   class (REJECT/PANIC/OK/UNSAFE-ONLY) and diagnostic code, in debug and
   release modes, unoptimised and `-O2`-equivalent (§6.4). Zero cases end
   in a signal death or sanitizer report.
3. **Ledger invariant:** allocator/drop-counter ledger balances on every
   case; no destructor runs twice; PANIC cases show exactly-once cleanup
   of unrelated live values.
4. **No over-rejection:** all POS cases compile and produce specified
   output; Rust equivalents of POS cases also compile (§7.1).
5. **Rust parity check recorded:** REJECT/PANIC cases cross-checked
   against `rustc` behaviour; divergences documented with safety argument.
6. **Go comparison recorded:** outcome-class comparison for negative cases
   and compile-time measurements vs `go build` published (§7.2).
7. **C performance comparison recorded:** release-mode safety overhead
   measured vs `gcc -O2`, geomean reported, benchmark set named (§7.3).
8. **Trilingual diagnostics:** every diagnostic code in §5.6 that the
   implementation emits has reviewed English, Bangla-script, and Banglish
   messages; tests assert the code in all three language modes.
9. **Unsafe boundary enforced:** safe-context raw deref/manual dealloc/FFI
   is REJECT `E-UNSAFE-001`; debug checked allocator catches DF-13.
10. **Honest status update:** the implementing change updates this
    document's status table with what is actually covered (feature set,
    blocked cases, measured numbers) and removes no caveat that the
    evidence does not support.

Partial completion is reported as partial: e.g. "static layer (§§5.1–5.3)
done, UF-12/DF-10 blocked on generational handles" — never as the
guarantee being met.

## 9. Implementation order (proposed)

1. Diagnostic code registry + trilingual message table skeleton (§5.6).
2. Ownership/move checker and consuming `drop` (§5.1) → UF-01, UF-02,
   UF-11, DF-01…DF-03, POS-01, POS-09.
3. Borrow/lifetime checker (§5.2) → UF-03…UF-07, POS-02, POS-05.
4. Drop elaboration with drop flags and panic unwinding (§5.3) →
   UF-08…UF-10, UF-15, DF-04…DF-09, DF-14, DF-15, POS-03, POS-04,
   POS-11, POS-12.
5. Shared ownership, weak refs, generational handles, borrow flags
   (§5.4) → UF-12, UF-13, DF-10, DF-11, POS-06…POS-08, POS-10.
6. Checked debug allocator + unsafe boundary (§5.5) → DF-12, DF-13.
7. Harness hardening: sanitizer cross-check, fuzz layer, C/Rust/Go
   comparison reports (§§6.4, 7).

Each step lands with its cases green in all four build-mode combinations
before the next step claims progress; counts of cases are reported as
pass/fail/blocked, never as a bare total.

## 10. Open questions for the user

These need a ruling before or during implementation; this spec does not
decide them:

1. Panic default: unwind (destructors run) or abort? §5.3 assumes unwind
   as the default with abort as an explicit option.
2. Is there any explicit `free`-like operation in safe code, or is release
   purely scope/`drop`-based as §5.1 proposes?
3. Which shared-ownership forms ship first: reference counting,
   generational arenas, garbage collection, or a subset? This decides
   which of UF-12/DF-10/DF-11 are blocked and for how long.
4. Numeric thresholds for "fast as C" and "compile-fast as Go" once
   baselines exist (§§7.2–7.3) — to be ratified from measurements.
5. Bangla-script and Banglish wording for the §5.6 diagnostics — needs
   human review, not generation.

## 11. Risks and failure modes of this slice

- **Reject-everything cheat:** mitigated by POS controls and Rust
  cross-checks (§§6.3, 7.1).
- **Crash-counts-as-panic cheat:** mitigated by the signal-death rule
  (§4) and exact diagnostic asserts (§6.4).
- **Debug-only safety:** mitigated by release-mode runs; the guarantee
  rests on static/runtime semantics, not the checked allocator (§5.5).
- **Optimiser removes checks:** mitigated by `-O2`-equivalent runs of the
  full corpus (§6.4).
- **Volume over accuracy:** thirty negative cases that all test the same
  path are worth less than the fifteen distinct paths in §6.2. New cases
  should add a distinct ownership path (branch, loop, panic, thread,
  container, closure, async), not a renamed duplicate — per charter rule
  6, accurate over volume.
