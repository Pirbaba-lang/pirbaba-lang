# 56 — Runtime Stack Guard, Stack Probing, and Recursion Limits (v2)

| Field | Value |
|---|---|
| Worker slice | 56 / 100 (Pirbaba RESTART, v2) |
| Status | **SPEC ONLY — UNIMPLEMENTED** |
| Scope of this document | Specification, design, test plan, and acceptance criteria |
| Code in this slice | None |
| Tests run for this slice | None — there is nothing to run yet |

> **Honest status.** Nothing described here exists in the repository today:
> no guard-page allocation, no compiler-inserted stack probe, no recursion
> counter, no signal handler, no configuration flag, and no test. Every
> mechanism, default value, flag name, exit code, and diagnostic string in
> this document is a **proposal to be ratified before implementation**, not
> a description of current behaviour. Any future claim that this slice is
> done must be backed by the acceptance evidence in §10, not by this file.

---

## 1. Problem

A Pirbaba program that recurses too deeply, allocates an oversized stack
frame, or jumps its stack pointer (SP) past the end of its stack must fail
**deterministically and diagnosably** — never by silently overwriting
adjacent memory, corrupting another thread's data, or crashing with an
unattributed fault that looks like a compiler bug.

Three distinct failure shapes must all be covered, because no single
mechanism covers all three:

1. **Deep recursion** — many individually small frames exhaust the stack
   gradually (direct, mutual, or indirect recursion; also recursion inside
   the compiler/parser itself on adversarial input).
2. **One huge frame** — a single frame (large local array, `alloca`-style
   dynamic allocation, variable-length aggregate) larger than the remaining
   stack, or larger than the whole stack.
3. **Stack clash** — SP is moved by more than one page in one step without
   touching the intervening pages, so execution lands *past* the guard page
   in some other mapping and writes there. A guard page alone does **not**
   stop this; probing is what stops it.

## 2. Goals and non-goals

### 2.1 Goals

- G1. Every execution stack the Pirbaba runtime creates has **known bounds**
  recorded by the runtime, and a **guard page** (inaccessible memory) at the
  overflow end.
- G2. Overflow is detected **before** any write lands outside the stack
  (soft detection by probe), with the guard page as a hard backstop.
- G3. Recursion is bounded by **both** a byte budget (remaining stack) and a
  **depth limit** (call count), whichever is hit first.
- G4. The failure is **attributable**: the diagnostic says "stack overflow"
  (or "recursion limit"), names the limit that was hit, and is
  distinguishable from a null dereference, a heap bug, or an OS kill.
- G5. One thread overflowing must not corrupt memory belonging to another
  thread or to the heap.
- G6. Overhead on ordinary call-heavy code stays within the budget in §10.4;
  small leaf functions should not pay for checks they do not need.

### 2.2 Non-goals

- N1. This is **not a sandbox**. A guard page stops accidental overflow; it
  does not contain deliberately malicious native code, FFI code, or inline
  assembly, which can write anywhere the process can.
- N2. No heap-overflow, use-after-free, or data-race protection. Those are
  separate slices.
- N3. No guarantee of *recovery* from a hard guard-page fault. Recovery is
  only promised on the soft (probe-detected) path, and only if §5.4 is
  ratified; see open decision D1 (§12).
- N4. No growable/copying stacks in v2 (the Go model, §9.3). Pirbaba stacks
  are fixed-size in this design; the capacity trade-off is stated openly in
  §9.4 rather than hidden.
- N5. Protecting stacks the runtime did not create and cannot bound (e.g. a
  foreign thread that calls into Pirbaba through FFI) beyond the
  best-effort rules in §5.7.

## 3. Terminology

- **Managed stack** — a stack whose bounds the runtime knows and recorded:
  the main thread stack (as reported by the OS) and every thread/fiber stack
  the runtime allocates.
- **Guard page** — one or more pages of inaccessible memory
  (`PROT_NONE` on POSIX, `PAGE_NOACCESS`/`PAGE_GUARD` on Windows) placed at
  the overflow end of a managed stack (the low-address end on all
  down-growing-stack targets in scope: x86_64, AArch64).
- **Hard limit** — the address where usable stack ends and the guard page
  begins. Touching it faults.
- **Soft limit** — a watermark *above* the hard limit by an **emergency
  reserve** (§6.3). Crossing the soft limit is detected by probing and
  reported while enough stack remains to run the error path.
- **Stack probe** — a compiler-inserted check (and, for large frames, a
  sequence of touches) in a function prologue that verifies the new frame
  fits above the soft limit before the frame is used.
- **Recursion depth** — the number of live Pirbaba call frames on one
  managed stack, counting direct, mutual, and indirect (function-pointer /
  virtual / closure) calls alike.
- **Red zone** — the ABI-reserved area below SP a leaf function may use
  without adjusting SP (128 bytes on x86_64 System V; none on Windows
  x64 and AArch64). Probing arithmetic must account for it per target.

## 4. Threat and failure model

| # | Scenario | Required outcome |
|---|---|---|
| T1 | Unbounded self-recursion `f() { f() }` | Deterministic stack-overflow / recursion-limit failure; no corruption; process exits or raises per D1 |
| T2 | Mutual / indirect recursion cycle | Same as T1 — counting must not depend on the call being direct or statically known |
| T3 | Single frame larger than remaining stack | Detected by probe before use; same diagnostic class as T1 |
| T4 | Single frame larger than the *entire* stack, or frame-size arithmetic that overflows the address type | Rejected at compile time if statically known; otherwise detected by probe with checked arithmetic, never wrapping to a small frame |
| T5 | SP moved > 1 page without touching pages (stack clash), e.g. huge dynamic allocation in a loop | Every page between old SP and new SP is probed in order, so the guard page is touched and faults instead of being skipped |
| T6 | Overflow on a spawned thread while siblings run | Sibling threads' memory untouched; failure is attributable to the overflowing thread |
| T7 | Overflow inside a signal handler / panic path / destructor during unwinding | Emergency reserve + alternate signal stack (§6.4) keep the diagnostic path itself from faulting recursively; a second fault in the handler terminates immediately, no loop |
| T8 | FFI/native callback re-enters Pirbaba on a foreign stack | Best-effort per §5.7; never silently assume bounds that were not established |
| T9 | Adversarial input drives recursion in the *compiler* (deeply nested expressions/types) | Compiler's own recursion is bounded by the same mechanism or an explicit parser depth limit, producing a diagnostic, not a segfault |
| T10 | Misconfiguration: absurd stack size / depth limit from flag, env, or config | Rejected with a clear error at startup; never silently clamped, never a panic, never a wrapped-around small stack |

## 5. Specification (normative)

The key words **MUST**, **MUST NOT**, **SHOULD**, and **MAY** below are
normative for the future implementation. Items marked *(proposed)* need
ratification (§12) before they become binding.

### 5.1 Stack bounds

- S1. The runtime MUST record, per managed stack, at minimum: base address,
  hard limit, soft limit, total size, current recursion depth, and depth
  limit. This record MUST be reachable from thread-local storage (TLS)
  without allocation or locking, since the probe path reads it on function
  entry.
- S2. Page size MUST be queried from the OS at runtime
  (`sysconf(_SC_PAGESIZE)` / `GetSystemInfo`). It MUST NOT be hardcoded to
  4096: 16 KiB pages (AArch64 macOS) and 64 KiB pages (some AArch64 Linux)
  are real configurations.
- S3. All bounds arithmetic (base + size, SP − frame size, reserve offsets)
  MUST be checked for overflow/wraparound. A wrapped bound is a security
  bug, not a rounding error.

### 5.2 Guard pages

- S4. Every thread/fiber stack allocated by the runtime MUST have at least
  one guard page of inaccessible memory at its overflow end, mapped before
  the thread starts executing Pirbaba code. *(Proposed: exactly one page
  minimum; more only if measurement shows one is insufficient for the
  largest single probe step — probing in §5.3 should make one sufficient.)*
- S5. Guard pages MUST be mapped with no read, write, or execute permission
  (`PROT_NONE`). They MUST NOT be `PROT_READ` "for debugging" in release
  builds, and no stack mapping may be both writable and executable.
- S6. The guard page MUST NOT be unmapped, re-protected, or reused as heap
  while its thread is alive. On thread exit, the whole mapping (stack +
  guard) is released together.
- S7. **Main thread honesty rule:** the runtime does not allocate the main
  stack and MUST NOT claim a guard page it did not install. For the main
  thread it MUST (a) obtain bounds from the OS where the platform allows
  (e.g. `pthread_getattr_np`/`pthread_attr_getstack` on Linux,
  `GetCurrentThreadStackLimits` on Windows), (b) set the soft limit from
  those bounds, and (c) rely on probing as the primary mechanism with
  whatever guard the OS itself provides as backstop. If bounds cannot be
  obtained on some platform, that platform's support statement MUST say so
  explicitly instead of implying protection.

### 5.3 Stack probing (compiler obligation)

- S8. Every function whose frame, plus the red zone where the ABI has one,
  could cross the soft limit MUST probe before using its frame. The check is
  conceptually `if (SP − frame_size < soft_limit) goto overflow_path;`
  using checked arithmetic (S3).
- S9. **Clash protection:** when a frame or dynamic allocation moves SP by
  more than one page, the generated code MUST touch (probe) each page in
  descending order between the old SP and the new SP, so the guard page
  cannot be jumped over (T5). This is the equivalent of
  `-fstack-clash-protection` and is REQUIRED, not optional, for any code
  path with dynamically sized frames.
- S10. Dynamic stack allocation (`alloca`-equivalent, variable-length
  aggregates), if the language offers it at all, MUST go through the same
  probing path with a runtime-checked size. Unchecked dynamic allocation
  MUST NOT be exposed. (Whether the language offers it is a language-design
  decision outside this slice; if it does not, S10 is vacuous and tests
  SG-07/SG-08 adapt to large static frames.)
- S11. **Elision:** the compiler MAY omit the probe for a leaf function with
  a statically known small frame *only if* it can prove every caller's probe
  already reserved space covering that frame (the standard "caller reserved
  slack" optimisation). Elision MUST be provably sound per target ABI
  including red-zone rules; when in doubt, probe. Correctness outranks the
  overhead budget.
- S12. Probes MUST NOT allocate, lock, or call into the runtime on the
  success path. The success path is a load of the soft limit (TLS), a
  compare, and a predictable not-taken branch.
- S13. A statically known frame larger than the maximum configurable stack
  size SHOULD be a compile-time error naming the function and frame size
  (T4), not a guaranteed runtime failure.

### 5.4 Soft-limit failure (probe-detected)

- S14. Crossing the soft limit MUST produce a failure that is
  distinguishable from every other failure class: a dedicated error kind
  (proposed name: `StackOverflow`) for the recoverable form, and a
  dedicated diagnostic + exit behaviour for the fatal form.
- S15. *(Proposed, decision D1)* The soft path raises a catchable
  `StackOverflow` error, unwinding normally, **provided** the emergency
  reserve (§6.3) is intact; if unwinding itself would cross the hard limit,
  the runtime falls back to the fatal path. The fatal path prints the
  diagnostic (§5.8) to stderr and terminates the process. Rationale for
  offering recovery at all: parsers, interpreters, and servers legitimately
  want to reject one deep input without dying. Rationale against: recovery
  semantics complicate destructors and FFI boundaries (S17, S18). This is
  the single biggest open decision in the slice.
- S16. Whichever form is chosen, the behaviour MUST be identical in kind
  across direct, mutual, and indirect recursion, and across main and
  spawned threads. Platform differences may change the mechanism, never the
  observable contract.

### 5.5 Recursion depth limit

- S17. Each managed stack MUST have a maximum recursion depth, counted in
  live Pirbaba frames, incremented on entry and decremented on every exit
  path including error unwinding. The depth limit and the byte (soft-limit)
  budget are independent: **whichever is hit first fails** (G3). The depth
  limit exists to catch logic-error recursion early with a clear message
  and to bound compiler/interpreter recursion (T9) even when frames are
  tiny; the byte budget exists because frame sizes vary.
- S18. *(Proposed defaults, decision D2)* Depth limit 10,000 frames;
  main-thread stack = OS default (commonly 8 MiB on Linux); spawned-thread
  stack 2 MiB. These numbers are starting points for measurement (§10.4,
  §11), not commitments. Whatever defaults ship MUST be documented with the
  measurement that justified them.
- S19. A call that is a **true tail call** (frame reused, per the language's
  tail-call rules if any) MUST NOT increase depth. If the language does not
  guarantee tail-call optimisation, documentation MUST NOT imply that
  tail recursion is depth-free.
- S20. Depth accounting MUST survive unwinding: after a caught
  `StackOverflow` (if D1 allows catching), depth returns to its pre-call
  value and the thread remains fully usable. A leaked increment that makes
  every later deep call fail is a bug (tested by SG-11).

### 5.6 Hard-limit failure (guard-page fault)

- S21. A fault whose address lies inside a known guard page MUST be
  reported as stack overflow, not as a generic segmentation fault. A fault
  anywhere else MUST NOT be misreported as stack overflow (tested by
  SG-13: a deliberate null dereference keeps its own diagnostic).
- S22. On POSIX this is implemented with a `SIGSEGV`/`SIGBUS` handler
  installed with `SA_ONSTACK | SA_SIGINFO` plus a per-thread alternate
  signal stack (§6.4); on Windows with a vectored/structured exception
  handler distinguishing `STATUS_STACK_OVERFLOW` and guard-page faults.
  The handler MUST be async-signal-safe on POSIX: no allocation, no locks,
  no stdio buffering — pre-formatted write to stderr, then terminate.
- S23. The hard path is **fatal and non-recoverable**: no destructors run,
  no unwinding is attempted, the process terminates after the diagnostic.
  *(Proposed: terminate via `abort()` so the exit status is
  distinguishable from a clean error exit; exact code/signal is decision
  D3 and must then be pinned by tests.)*
- S24. A fault inside the overflow handler itself MUST terminate
  immediately. Handler re-entry MUST NOT loop, recurse, or print repeated
  diagnostics (T7).

### 5.7 FFI and foreign stacks

- S25. Pirbaba code called from a foreign thread (no recorded bounds) MUST
  NOT probe against invented bounds. Options, in order of preference:
  (a) the FFI entry wrapper establishes bounds from OS thread-stack queries
  and registers the stack before running Pirbaba code; (b) if bounds cannot
  be established, only the depth limit applies and documentation states
  that byte-budget protection is absent on that path. Silently skipping
  both is forbidden.
- S26. Unwinding (including a caught `StackOverflow`) MUST NOT cross an FFI
  boundary into native frames that do not expect it. At an FFI boundary the
  error converts to the boundary's error convention or to the fatal path.
- S27. Native code called *from* Pirbaba consumes the same stack but is not
  probed by our compiler; the emergency reserve (§6.3) and guard page are
  the only protection there. Documentation MUST state this limit plainly —
  a native library recursing without bound will hit the hard path, and the
  diagnostic may be the only Pirbaba-side artefact.

### 5.8 Diagnostics

- S28. The overflow diagnostic MUST state, at minimum: that it is a stack
  overflow or recursion-limit failure (which one), the limit value that was
  hit, the thread identity (main vs spawned, plus a runtime thread id),
  and — where symbol information is available without allocating on an
  exhausted stack — the function that was being entered. A backtrace MAY be
  included on the soft path; it MUST NOT be promised on the hard path.
- S29. Diagnostics MUST be available with the same content in English,
  Bangla, and Banglish, per the project's trilingual parity rule; no
  language edition may carry a vaguer message than another.
- S30. The diagnostic goes to stderr and is flushed before termination. It
  MUST NOT be written only to a log file, and MUST NOT depend on heap
  allocation succeeding.

### 5.9 Configuration

- S31. Stack size (spawned threads), depth limit, and — if D1 offers both —
  recoverable-vs-fatal mode SHOULD be configurable. *(Proposed names,
  decision D4: `PIRBABA_STACK_SIZE`, `PIRBABA_MAX_RECURSION` environment
  variables plus equivalent CLI flags; precedence flag > env > config file
  > default.)* Names are proposals; no such variables exist today.
- S32. Every configured value MUST be validated at startup: minimum (at
  least guard page + emergency reserve + a usable minimum, proposed
  64 KiB), maximum (a sanity ceiling so a typo cannot request exabytes),
  and numeric format. Invalid values produce a startup error naming the
  variable and the rejected value; they are never silently clamped (T10).
- S33. The effective limits MUST be discoverable at runtime (proposed: a
  runtime query API and inclusion in the overflow diagnostic), so a user
  hitting the limit can see what limit they hit without guessing.

## 6. Design

### 6.1 Per-stack record (TLS)

```text
StackBounds {            // illustrative layout, not existing code
    base:        *mut u8,   // high address (initial SP side)
    hard_limit:  *mut u8,   // guard page begins below this
    soft_limit:  *mut u8,   // hard_limit + emergency_reserve
    depth:       u32,       // live Pirbaba frames
    depth_limit: u32,
    thread_id:   u64,
}
```

Stored in TLS so the probe path is a TLS load + compare (S12). Updated only
by runtime thread setup/teardown and by the depth increment/decrement in
prologues/epilogues.

### 6.2 Thread stack allocation (runtime-created stacks)

1. Query OS page size (S2).
2. Round requested stack size up to a page multiple; add guard page(s)
   below (S4) and space for the alternate signal stack (§6.4), which is a
   separate mapping, not carved from the usable stack.
3. Map the whole region inaccessible, then make only the usable portion
   read/write. This ordering guarantees there is never a moment where the
   guard page is accessible.
4. Record bounds in the new thread's TLS before any Pirbaba code runs on it
   (S1, S4).
5. On thread exit, unmap stack and guard together (S6). A still-running or
   detached thread's mapping is never reclaimed early.

Main thread: no allocation; bounds discovered per S7, soft limit derived,
alternate signal stack still installed so the hard path can report.

### 6.3 Emergency reserve sizing

The soft limit sits above the hard limit by a reserve that must cover:
the overflow error construction and unwinding machinery, the diagnostic
formatting on the soft path, and one round of destructors that run during
unwind — without touching the guard page. *(Proposed starting point:
64 KiB, to be validated by SG-10, which measures actual reserve consumption
with the deepest destructor chain the test suite can build; the shipped
value must exceed measured worst case with margin, and the measurement must
be recorded.)* Too small a reserve turns soft failures into hard faults;
too large wastes usable stack on every thread. This is a measured number,
not a guessed one, before release.

### 6.4 Alternate signal stack and handler flow (POSIX)

- Each managed thread gets an alternate signal stack (proposed: at least
  `SIGSTKSZ`, sized from the OS constant, not hardcoded) installed with
  `sigaltstack`, and the overflow handler is registered with
  `SA_ONSTACK | SA_SIGINFO` (S22). Without this, the handler would try to
  run on the exhausted stack and fault inside itself (T7).
- Handler flow: read fault address from `siginfo_t`; compare against every
  registered guard range (the faulting thread's first); if inside a guard
  range → write pre-formatted diagnostic with `write(2, …)`, then terminate
  (S23); if outside → restore default disposition and re-raise, so genuine
  bugs keep their original crash semantics and core dumps (S21).
- The handler touches no allocator, no locks, and no non-async-signal-safe
  library calls. Thread identity in the message comes from pre-registered,
  pre-formatted per-thread data where possible.
- Windows equivalent: vectored exception handler + `STATUS_STACK_OVERFLOW`
  handling, with the OS guard-page/`_resetstkoflw` semantics respected if
  recovery is ever attempted there; macOS: same POSIX shape, with 16 KiB
  page size handled by S2 and Mach exception behaviour verified on real
  hardware before claiming support.

### 6.5 Probe sequence (compiler codegen)

Conceptual prologue for a function with frame size `F` (down-growing stack):

```text
    load  soft_limit from TLS
    tmp = SP - F                ; checked, no wraparound (S3)
    if tmp < soft_limit: jump overflow_slow_path
    if F > page_size:           ; clash protection (S9)
        probe each page from SP-page_size down to tmp, in order
    SP = tmp
    depth += 1 ; if depth > depth_limit: jump recursion_limit_path
    ... body ...
    depth -= 1                  ; on every exit path, including unwind (S17)
```

Notes:

- The depth check and byte check may be fused or ordered either way, but
  the diagnostic must name the limit actually hit (S28); if both would trip,
  either message is acceptable only if tests pin the choice.
- The overflow slow path is out-of-line (cold section) so the success path
  stays a load, a compare, and a not-taken branch (S12, G6).
- Elision per S11 only with a proof obligation discharged in the compiler,
  with a test that would catch unsound elision (SG-06).
- Dynamic allocation lowers to the same sequence with a runtime `F`,
  including the per-page probe loop (S9, S10).

### 6.6 Alternatives considered

| Alternative | Why not (or not alone) |
|---|---|
| Guard page only, no probing | Fails T5 (clash jumps the guard) and gives only fatal, hard-to-attribute crashes; no recoverable path; main-thread guard not ours to install (S7) |
| Depth counter only | Frame sizes vary by orders of magnitude; one huge frame (T3/T4) overflows at depth 1; native recursion (S27) uncounted |
| Probing only, no guard page | A bug in probe generation, an unprobed native frame, or a wild SP write then corrupts memory silently instead of faulting; guard page is the independent backstop |
| Segmented stacks | Historically poor performance and complexity (Go abandoned them); hot-split pathologies; FFI friction |
| Growable copying stacks (Go model) | Best capacity story, but requires precise stack maps, pointer adjustment on copy, and deep runtime/compiler co-design; out of scope for v2 (N4), revisit as its own slice if deep-recursion workloads demand it |
| **Chosen: guard page + probing + depth limit (hybrid)** | Each mechanism covers the others' blind spots (§1); cost is prologue overhead (budgeted, §10.4) and fixed capacity (stated openly, §9.4) |

## 7. Platform matrix (proposed support order)

| Platform | Guard | Probe | Hard-fault report | Notes |
|---|---|---|---|---|
| Linux x86_64 | `mmap` + `PROT_NONE` | TLS compare + page touches | `SIGSEGV`/`SIGBUS` + `sigaltstack` | First target; main-thread bounds via `pthread_getattr_np` |
| Linux AArch64 | same | same | same | Verify 4 KiB / 16 KiB / 64 KiB page configurations (S2) |
| Windows x64 | `VirtualAlloc` + `PAGE_NOACCESS`/`PAGE_GUARD` | TLS compare; OS stack probing conventions respected | SEH / vectored handler, `STATUS_STACK_OVERFLOW` | No red zone; guard-page semantics differ — recovery needs `_resetstkoflw`-equivalent care |
| macOS AArch64/x86_64 | `mmap` + `PROT_NONE` | same as Linux | POSIX signals; verify Mach interaction | 16 KiB pages on AArch64; main-thread stack is fixed-size, bounds discovery differs |

A platform is "supported" for this slice only when its column has passing
tests on that platform (§10); a design row in this table is not support.

## 8. Interaction with other runtime concerns

- **Panic/unwind:** soft overflow participates in normal unwinding if D1
  chooses recovery; destructors run inside the emergency reserve (§6.3).
  Overflow *during* unwinding (destructor recurses) escalates to the fatal
  path rather than unwinding forever.
- **Async/fibers:** if the language grows fibers or async tasks with their
  own stacks, each such stack is a managed stack under this spec (own guard,
  own bounds, own depth). A fiber stack too small for the reserve + minimum
  frame is rejected at creation (S32 logic), not discovered by crashing.
- **Compiler self-protection:** the compiler and any interpreter loop are
  Pirbaba-adjacent code subject to T9; parser/type-checker recursion gets an
  explicit depth limit with a source-span diagnostic, independent of the
  runtime stack budget, because "stack overflow" is the wrong message for
  "your expression nests 100,000 deep".
- **Sanitizers/debuggers:** behaviour under AddressSanitizer and under a
  debugger (which may intercept `SIGSEGV` first) must be documented;
  sanitizer builds must not double-report or mask the overflow diagnostic.
- **Core dumps:** the fatal path should still produce a core dump where the
  OS is configured for one; suppressing it to look "clean" destroys
  debuggability.

## 9. Comparison criteria: C, Rust, Go

These are the bars this slice is measured against. Statements about other
languages describe their well-known mainstream implementations; Pirbaba's
column is the *requirement*, not a claim of achievement.

### 9.1 C (typical Linux/glibc + GCC/Clang)

- Guard: OS provides a guard page for the main stack and for
  `pthread` stacks; the language itself guarantees nothing.
- Probing: only with explicit flags (e.g. `-fstack-clash-protection`,
  distro-dependent); not a language contract.
- Recursion limit: none in the language.
- Overflow outcome: `SIGSEGV`, typically unattributed; formally undefined
  behaviour. Recovery: effectively none.
- **Pirbaba must beat C on:** attribution (S21, S28), probing as a default
  language guarantee rather than a flag (S8–S9), and a defined recursion
  limit (S17). Matching C's crash-and-guess outcome is failure for this
  slice.

### 9.2 Rust (mainstream rustc/LLVM, std threads)

- Guard: std allocates thread stacks with a guard page; main thread relies
  on OS stack plus a runtime-installed guard where the platform allows.
- Probing: LLVM stack probing / clash protection on supported targets.
- Recursion limit: none in the language; depth is bounded only by stack
  bytes.
- Overflow outcome: detected overflow aborts with a "thread has overflowed
  its stack" message and `SIGSEGV`/`SIGABRT`-class termination; not
  catchable as a normal error.
- **Pirbaba must at least match Rust on:** guard page on every spawned
  thread (S4), probing on large frames (S9), attributed fatal diagnostic
  (S28). **Pirbaba differentiates if** D1 chooses a catchable soft error
  and S17's explicit depth limit — both must then be proven not to weaken
  the hard-path guarantees (SG-10, SG-11).

### 9.3 Go (mainstream gc runtime)

- Guard: goroutine stacks are heap-allocated, growable, and copying; the
  prologue stack check (`morestack`) grows the stack instead of failing,
  up to a maximum (default `maxstacksize` 1 GiB on 64-bit) beyond which
  the runtime throws a fatal "goroutine stack exceeds … limit" error.
- Probing: effectively the prologue check against the stack guard value on
  every non-leaf function — the closest analogue to S8, but with growth
  instead of failure as the normal outcome.
- Recursion limit: no depth limit; byte limit only, and a very large one.
- Overflow outcome: fatal throw, not catchable, but only after enormous
  growth; ordinary deep recursion simply works.
- **Pirbaba cannot match Go on** deep-recursion capacity with fixed stacks
  (N4) and must not claim to. **Pirbaba must match Go on:** the check being
  in every relevant prologue by construction (not opt-in), and the fatal
  message naming the limit hit (S28).

### 9.4 Honest trade-off statement (to appear in user documentation)

Fixed stacks + probing + depth limit give deterministic, attributable,
optionally recoverable failure and C/Rust-class performance characteristics.
They do not give Go-class "recursion just grows" capacity: a program that
recurses 1,000,000 deep with small frames runs in Go and fails in Pirbaba
under default limits. Users who need that shape must raise limits (S31),
restructure to iteration/explicit worklists, or wait for a future
growable-stack slice. Documentation MUST say this in those terms.

## 10. Acceptance criteria

This slice is done only when **all** of the following hold, with evidence
recorded (test output, measurements) in the implementing change. Until then
its status remains UNIMPLEMENTED regardless of how much code exists.

### 10.1 Correctness

- A1. Every test in §11 passes on each platform claimed as supported (§7).
- A2. No test in §11, run repeatedly (proposed: 100 iterations of the
  overflow suite), ever produces silent corruption, a wrong diagnostic, a
  hang, or a crash without the overflow diagnostic. Flaky-once is failure.
- A3. Boundary exactness: recursion to exactly the depth limit succeeds;
  one frame beyond fails with the recursion-limit diagnostic (SG-03).
  Likewise a frame that exactly fits above the soft limit succeeds; one
  byte beyond takes the overflow path (SG-05). Off-by-one in either
  direction is failure.
- A4. Guard pages verified as actually inaccessible (SG-01), not merely
  intended: the mapping shows no permissions and a deliberate touch faults
  at an address inside the guard range.

### 10.2 Attribution and diagnostics

- A5. Overflow diagnostics satisfy S28–S30 in all three languages
  (English, Bangla, Banglish), checked by golden-output tests.
- A6. Non-overflow faults are never misreported as overflow (SG-13), and
  overflow is never reported as a generic segfault (SG-02, SG-09).

### 10.3 Isolation

- A7. A thread overflowing (soft and hard paths) leaves sibling threads and
  heap data verifiably intact (SG-09, SG-12): canary values in siblings and
  in heap allocations adjacent to the stack mapping are unchanged after the
  failure.

### 10.4 Performance and memory budgets *(proposed numbers, decision D5)*

- A8. Probe overhead: ≤ 3% median wall-clock regression on a call-heavy
  microbenchmark suite (deep-but-legal recursion, mutual recursion,
  small-function call chains) versus the same build with probing disabled
  by an internal, non-shipping switch. Measured on the target hardware,
  median of repeated runs, methodology recorded. If the budget cannot be
  met without unsound elision (S11), the budget is renegotiated openly —
  elision soundness is never traded for the number.
- A9. Memory overhead per spawned thread: guard page(s) + alternate signal
  stack + emergency reserve, itemised and documented; no hidden per-thread
  allocations in the probe path (S12).
- A10. Startup cost of installing handlers/bounds is negligible and
  measured once, so nobody later "optimises" by removing the guard.

### 10.5 Configuration and limits

- A11. Invalid configuration is rejected per S32 with tests for each invalid
  class (too small, too large, non-numeric, negative, overflow-format).
- A12. Effective limits are queryable and appear in diagnostics (S33),
  verified by test, not by reading the code.

### 10.6 Honesty gates

- A13. User documentation contains the §9.4 trade-off statement and the
  S7/S27 limitations (main-thread guard provenance, native-code recursion)
  verbatim in substance.
- A14. No platform, mechanism, or default is described as supported/shipped
  in any document until its §11 tests pass on that platform. This file's
  status line is updated only in the same change that lands the evidence.

## 11. Test plan

All tests are **to be written**; none exist. `<pirbaba>` denotes the future
binary/test harness entry point, to be pinned when one exists — inventing a
command line today would be fiction. Each overflow test runs in a child
process so a fatal path cannot take down the harness, and asserts on exit
status/signal **and** stderr content, not exit status alone.

| ID | Test | Pass condition |
|---|---|---|
| SG-01 | Guard page presence: spawn thread, inspect its mapping (e.g. `/proc/self/maps` on Linux), touch guard address in child | Mapping shows no permissions; touch faults with address inside guard range |
| SG-02 | Unbounded self-recursion, main thread (T1) | Overflow/recursion diagnostic on stderr; termination per D1/D3; no generic segfault message |
| SG-03 | Depth boundary: recurse to exactly limit, then limit+1 (A3) | Limit succeeds and returns normally; limit+1 fails with recursion-limit diagnostic naming the limit |
| SG-04 | Mutual and indirect (function-pointer/closure) recursion cycles (T2) | Same outcome class and diagnostic as SG-02 |
| SG-05 | Byte boundary: frame sized to exactly fit above soft limit; then one byte larger (A3) | Exact fit succeeds; larger takes overflow path |
| SG-06 | Elision soundness: chain of small leaf functions at maximum legal depth near soft limit (S11) | No corruption, no missed overflow; overflow still detected at the true boundary |
| SG-07 | Single huge static frame > remaining stack, and > whole stack (T3, T4) | Runtime overflow diagnostic, or compile-time error per S13; never corruption |
| SG-08 | Stack clash: dynamic allocation jumping > 2 pages over the guard in one step (T5) | Guard touched and fault/overflow reported; canary mapping beyond guard untouched |
| SG-09 | Spawned-thread overflow (soft and hard) with sibling threads running (T6) | Diagnostic names the thread; siblings complete; heap/sibling canaries intact (A7) |
| SG-10 | Reserve adequacy: soft overflow with deepest available destructor/unwind chain (§6.3) | Soft path completes (caught or clean fatal) without touching guard page; measured reserve use recorded |
| SG-11 | Recovery hygiene (only if D1 = catchable): catch `StackOverflow`, then recurse to near limit again (S20) | Second recursion behaves identically to a fresh thread; no leaked depth |
| SG-12 | Repeated overflow suite ×100 (A2) | 100/100 identical outcome class; zero hangs, zero silent corruption |
| SG-13 | Deliberate null dereference and deliberate heap fault (S21) | Reported as themselves, never as stack overflow; original crash semantics preserved |
| SG-14 | Overflow inside destructor during unwinding; overflow inside signal handler (T7) | Escalates to fatal path exactly once; no diagnostic loop, no hang (S24) |
| SG-15 | FFI: native callback re-enters Pirbaba and recurses; Pirbaba calls native code that recurses (S25–S27) | Documented behaviour per path; no invented bounds; no unwind across FFI |
| SG-16 | Compiler robustness: source with 100,000-deep nested expression/type (T9) | Source-span diagnostic about nesting depth; compiler does not segfault |
| SG-17 | Configuration: each invalid class in A11; valid min/max values (T10, S32) | Invalid rejected at startup naming variable and value; valid extremes run |
| SG-18 | Tail recursion (only if language guarantees TCO, S19) | Depth stays constant over ≥ 10× depth-limit iterations; if no TCO guarantee, test asserts documentation does not claim it |
| SG-19 | Page-size variance: run SG-01/02/08 under 16 KiB / 64 KiB page configurations where available (S2) | Identical outcomes; no hardcoded-4096 failures |
| SG-20 | Diagnostics golden tests in English, Bangla, Banglish (S29) | Same facts in all three; exact-match goldens updated only by reviewed change |
| SG-21 | Overhead benchmark suite (A8) and per-thread memory itemisation (A9) | Within budget, or budget renegotiated per A8 with data recorded |
| SG-22 | Sanitizer/debugger interaction (§8) | Documented behaviour observed; no double-report, no masked diagnostic |

## 12. Open decisions (need ratification before implementation)

- D1. **Recoverable or fatal soft overflow?** (S15) — catchable
  `StackOverflow` vs always-fatal like Rust. Biggest semantic fork; affects
  S20, S26, SG-11, and the reserve design.
- D2. **Default limits** (S18): depth 10,000, spawned stack 2 MiB, main =
  OS default — confirm or replace with measured values.
- D3. **Fatal termination contract** (S23): `abort()` vs dedicated exit
  code; pin the exact observable status tests assert on.
- D4. **Configuration surface** (S31): variable/flag names and precedence.
- D5. **Performance budget** (A8): 3% median proposed; confirm the number
  and the benchmark suite that defines it.
- D6. **Dynamic stack allocation in the language at all?** (S10) — if yes,
  its syntax and size limits; if no, SG-08 is re-scoped to compiler-internal
  dynamic frames only.
- D7. **Platform order** (§7): Linux x86_64 first assumed; confirm Windows
  and macOS ordering, since handler design differs materially.
- D8. **Fiber/async stacks in v2 scope?** (§8) — if yes, they inherit this
  spec in full; if no, the spec must say when it will be revisited.

## 13. Risks

- R1. **Unsound probe elision** (S11) silently reopens T3/T5. Mitigation:
  proof obligation in compiler, SG-06, elision off by default until proven.
- R2. **Reserve too small** (§6.3) converts soft failures into hard faults
  under real destructor chains. Mitigation: SG-10 measurement gate before
  release; reserve is a measured constant.
- R3. **Handler bugs** (non-async-signal-safe calls, wrong guard-range
  matching) cause hangs or misattribution precisely when the user is
  already crashing. Mitigation: S22 constraints, SG-13/SG-14, handler kept
  minimal and pre-formatted.
- R4. **Main-thread bounds unavailable** on some platform makes S7's
  honesty rule the only correct answer; pressure to overclaim must be
  resisted (A13/A14).
- R5. **Depth-limit false positives** in legitimate deep-recursion programs
  (parsers, tree walks) if D2 defaults are set without workload data.
  Mitigation: configurable (S31), diagnostic names the knob (S28/S33),
  defaults justified by measurement.
- R6. **Fixed-stack capacity disappointment** versus Go (§9.4) if
  documentation oversells. Mitigation: A13 honesty gate.

## 14. Summary

Pirbaba v2 should combine all three mechanisms — **guard page** as hard
backstop, **compiler probing with clash protection** as the primary,
attributable detection, and an explicit **recursion depth limit** alongside
the byte budget — because each covers failure shapes the others miss (§1,
§6.6). That combination matches Rust's floor, beats C's unattributed crash,
and honestly declines Go's growable-stack capacity until a future slice
takes it on (§9). None of it is implemented; §10–§11 define the evidence
required before anyone may say otherwise.
