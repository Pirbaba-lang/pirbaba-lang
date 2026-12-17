# 90 — Safety and Soundness Scope (v2)

Status: **SPEC / DESIGN ONLY — NOT IMPLEMENTED.**
Repo state at writing: bootstrap-empty (charter + README + empty
`asm/ bench/ docs/ tests/`). There is no Pirbaba compiler, type checker,
borrow checker, runtime, standard library, or test suite in this repo.
Nothing in this document is a claim about running code. Every guarantee
below is a **target obligation** that becomes a claim only when the
acceptance gates in §11 pass on a named commit, with evidence linked.
Until then the honest statement is: *Pirbaba guarantees nothing yet.*

Charter anchors (from `CHARTER.md`): trilingual 1:1:1
(English = Bangla script = Banglish, no subset); fast as C, measured
vs `gcc -O2`; memory-safe as Rust (ownership/borrow, no null,
bounds-checked, unsafe explicit); compile fast as Go, measured;
assembly-written bootstrap seed, self-hosting endgame; accurate over
volume.

This document defines the **soundness contract**: exactly what safe
code is promised, exactly what it is not promised, and exactly what a
programmer who writes `unsafe` (in any of the three spellings) takes
on. It is the scope statement against which checker rules, stdlib
audits, diagnostics, and tests are judged. If a future feature cannot
state which side of this contract it lives on, it does not ship.

---

## 1. Definitions

- **Safe code**: code containing no `unsafe` block, no call to an
  `unsafe` function, no implementation of an `unsafe` trait/interface,
  no raw-pointer dereference, no FFI call, and no inline assembly —
  *and* depending only on libraries whose public API is safe (their
  internal `unsafe`, if any, is encapsulated per §7.4). Safety is a
  property of a whole program plus its dependencies, not of one file.
- **Unsafe code**: any of the above. `unsafe` is not "faster code" or
  "unchecked mode"; it is a transfer of proof obligation from the
  compiler to the programmer (§7).
- **Undefined behaviour (UB)**: behaviour the language places no
  requirements on, and which the compiler may assume never happens
  when optimising. UB is the thing soundness exists to prevent safe
  code from causing. UB is never an acceptable outcome of a safe
  program, including on adversarial input.
- **Defined failure**: a specified, observable outcome that is not UB:
  panic/abort with diagnostic, `Result`/`Option` error return,
  compile-time rejection, or documented process exit. Defined failure
  may be inconvenient; it is not unsound.
- **Validity invariant**: a property a value of a type must always
  satisfy for the compiler's reasoning to hold (e.g. a `bool` is 0 or
  1, a reference is non-null, aligned, and points to a live valid
  value, an enum discriminant names a real variant, a string is valid
  UTF-8 if the type says so).
- **Safety invariant**: a stronger property a type's *abstraction*
  relies on but the compiler does not (e.g. a vector's length ≤
  capacity, a sorted container is sorted). Breaking a safety invariant
  may cause logic errors; it must never, by itself, cause UB unless
  `unsafe` code inside the abstraction trusted it — in which case
  upholding it is that abstraction's obligation (§7.4).
- **Soundness**: the property that no safe program can cause UB.
  Equivalently: every UB in a running program is attributable to some
  `unsafe` code (in the program, its dependencies, the stdlib, the
  runtime, or the compiler itself) violating its obligations.
- **Trusted computing base (TCB)**: everything whose correctness
  soundness depends on (§8). Soundness is always *conditional* on the
  TCB; this document names it instead of hiding it.

## 2. The soundness statement (target)

> **If** a Pirbaba program (a) contains no `unsafe` outside audited
> stdlib/dependency encapsulations, (b) is compiled by a correct
> Pirbaba compiler targeting a conforming platform, and (c) runs
> within documented resource limits, **then** its execution exhibits
> no undefined behaviour: no memory unsafety, no type unsafety, and
> no data race (§3). It may still panic, return errors, deadlock,
> leak, run out of memory, or compute the wrong answer (§4).

Three deliberate choices in that statement:

1. **Conditional, not absolute.** Compiler bugs, stdlib `unsafe` bugs,
   hardware faults, and hostile OS/linker behaviour are outside the
   promise and inside the TCB (§8). Claiming more would be false for
   Pirbaba exactly as it would be for Rust or Go.
2. **UB-freedom, not correctness.** Soundness is a floor, not a proof
   the program does what its author intended.
3. **Whole-program scope.** One `unsafe` block in a dependency can
   void the guarantee for its callers if its encapsulation is wrong.
   Hence audit and lint obligations (§7.4, §10), not just syntax.

## 3. What safe code guarantees (target)

Each item is a requirement on the language + checker + stdlib, with
the mechanism that must enforce it. "Guaranteed" means: a safe program
cannot violate it, and attempting to is either a compile-time error or
a defined failure — never silent UB.

### 3.1 Memory safety
- No use-after-free, double-free, or use of uninitialised memory.
  *Mechanism:* ownership + move semantics; a value has exactly one
  owner; destruction is deterministic and exactly-once; partial moves
  and conditional initialisation are tracked by flow analysis.
- No dangling references. *Mechanism:* borrow checking with lifetimes;
  a reference cannot outlive its referent; returning a reference to a
  local is a compile error.
- No buffer over-read or over-write. *Mechanism:* bounds checks on
  every index/slice operation in safe code (elidable only where the
  compiler *proves* in-bounds — proof, not hope; see §9.3). Failure
  is a defined panic, not a clamp and not a wrap.
- No null dereference. *Mechanism:* no null value exists in safe code;
  absence is `Option<T>`; references are non-null by construction.
- No invalid free / allocator mismatch. *Mechanism:* allocation and
  deallocation are paired by the type system and runtime; safe code
  cannot name a raw allocator contract incorrectly.
- No stack overflow as UB. *Mechanism:* stack exhaustion is a defined
  abort (guard page / explicit check), never silent corruption of
  adjacent memory. (Whether it is catchable is a runtime decision;
  that it is not UB is not negotiable.)

### 3.2 Type safety
- No type confusion: a value is only ever read as its actual type.
  No implicit reinterpretation, no unchecked casts between unrelated
  types, no reading inactive union/variant fields in safe code.
- Validity invariants hold for every value safe code can observe:
  `bool`, `char` (valid scalar), enums, references, slices
  (ptr+len describing a live allocation), strings (encoding as typed),
  function pointers (point at a real function of the stated signature).
- Integer behaviour is defined: overflow is either checked (panic in
  debug *and* a specified rule in release — wrapping, saturating, or
  panic, chosen per operation and documented), never UB. Shifts,
  division by zero, and `INT_MIN / -1` have defined outcomes (panic or
  specified value). This is a deliberate break from C (§12).
- Floating point follows IEEE-754 semantics as specified; NaN payload
  propagation may be platform-defined but is never UB and never a
  validity violation.

### 3.3 Aliasing and borrow discipline
- At any time, a value has either any number of shared references or
  exactly one mutable reference, never both (the aliasing rule the
  optimiser relies on). Safe code cannot create aliasing mutable
  references, including through containers, closures, or re-entrancy.
- Interior mutability, if provided, exists only through audited
  stdlib types (`Cell`/`RefCell`/`Mutex`-class) whose runtime checks
  or synchronisation preserve the rule; violating a runtime borrow is
  a defined panic.
- `const`/immutable data is genuinely immutable through safe code;
  the compiler may place it in read-only memory.

### 3.4 Concurrency safety
- No data races in safe code: concurrent unsynchronised access with
  at least one write is impossible to express without `unsafe` or an
  audited synchronisation type. *Mechanism:* send/share marker traits
  (types that may move between threads vs. be shared between threads)
  checked at compile time, as in Rust.
- Synchronisation primitives in stdlib (mutex, channel, atomic) have
  specified memory-ordering semantics; using them per their safe API
  cannot cause UB, including under contention, poisoning, or a panicking
  holder (poisoning is a defined state, not corruption).
- Atomics have defined orderings; a safe atomic operation is never a
  torn or invented value.

### 3.5 Control-flow and failure safety
- Panic/unwind (if unwinding exists) never leaves a value in an
  invalid state observable by safe code: destructors run or the
  process aborts; a half-destroyed value is never readable. If the
  runtime chooses abort-only panics, that is simpler and acceptable —
  but it must be chosen, documented, and tested, not emergent.
- Destructors (`Drop`-class) run exactly once per owned value on every
  path — normal, early return, panic — or the process aborts first.
  Safe code cannot double-drop or skip a drop in a way that frees
  memory twice. (Leaking by *forgetting* is allowed; §4.)
- Recursion depth, allocation failure, and arithmetic failure are
  defined failures, not UB. Allocation failure policy (abort vs.
  fallible API) must be specified per API.

### 3.6 Encapsulation safety
- Private fields are actually private: safe code outside a module
  cannot construct or mutate a value in a way that breaks that
  module's safety invariants. This is what makes audited `unsafe`
  encapsulation (§7.4) meaningful.
- Generics/traits are checked once, generically: a generic function
  that type-checks is sound for *every* instantiation satisfying its
  bounds, including adversarial user types with panicking destructors,
  panicking `Clone`/`Eq`/`Hash`, and re-entrant callbacks. Stdlib
  generic code must be written and tested against hostile impls (§10).

## 4. What safe code does NOT guarantee

Naming these is part of the contract. A user who needs one of these
needs tests, types, or tools beyond soundness — and Pirbaba marketing
must never imply otherwise.

- **Logic correctness.** Wrong answers, off-by-one errors that stay
  in bounds, inverted conditions, wrong units: all fully compatible
  with soundness.
- **Termination / liveness.** Infinite loops, deadlock (including
  self-deadlock on a mutex), livelock, starvation, and priority
  inversion are not prevented. Deadlock is a hang, not UB.
- **No leaks.** Memory, file descriptors, and other resources may be
  leaked by safe code (reference cycles, deliberate `forget`,
  unbounded caches). Leak-freedom is not promised; use-after-free is
  what is prevented, and the standard way to prevent it while leaking
  is to never free.
- **Resource bounds.** No guarantee against OOM, stack exhaustion
  abort, CPU exhaustion, or algorithmic-complexity attacks
  (hash-flooding, quadratic blowup) unless a specific API documents a
  bound. Soundness holds *up to* the defined failure.
- **Timing / side channels.** No constant-time guarantee; cache,
  branch-predictor, and speculative-execution channels are out of
  scope unless a dedicated crypto profile is later specified.
- **Information-flow / confidentiality.** Safe code can print secrets.
  Taint tracking is not part of this contract.
- **Determinism / portability of unspecified choices.** Hash seeds,
  iteration order of hash maps, thread scheduling, float rounding
  beyond spec, and panic message text may vary; programs depending on
  them are wrong, not victims of unsoundness.
- **FFI and foreign code.** Once control passes to C or another
  language, that code's behaviour is governed by its contract (§7.5).
  Safe Pirbaba code calling a safe-looking wrapper around a buggy C
  library gets no protection from the C bug.
- **Compiler/stdlib perfection.** A miscompilation or a stdlib
  `unsafe` bug can break soundness in practice. The guarantee is
  conditional (§2, §8); the mitigation is testing and audit (§10–11),
  not a stronger sentence in this document.
- **Hardware/OS honesty.** Bit flips, faulty RAM, a malicious or
  buggy kernel, debugger/ptrace tampering, and `LD_PRELOAD`-style
  interposition are out of scope.
- **Availability under panic.** A panic may abort the process. Safe
  code is promised *defined* failure, not *survivable* failure.

## 5. Scope boundaries — where the guarantee starts and stops

| Boundary | Inside guarantee | Outside / condition |
|---|---|---|
| Source language | Safe subset (§1) fully checked | `unsafe`, inline asm, FFI: programmer's obligation (§7) |
| Dependencies | Safe APIs of audited deps | Any dep's internal `unsafe` bug voids it; audit/lint required (§7.4) |
| Stdlib | Safe public API | Stdlib `unsafe` internals are TCB; each needs a safety argument (§10) |
| Compiler | Correct compilation of checked program | Miscompilation = TCB failure; mitigated by tests, not by contract |
| Runtime/allocator | Correct alloc/free pairing, defined OOM | Allocator bug = TCB failure |
| Platform | Conforming CPU/OS, documented ABI | Hardware faults, hostile OS, tampering: out of scope (§4) |
| Input | Arbitrary/adversarial input data | Input that is *code* (plugins, JIT, `eval`) is a new program; it must be checked as one |
| Build | Documented optimisation levels | Undocumented flags that disable checks (`-C unsafe-optimisations`-class) move the program outside the guarantee and must say so loudly |

Rules that follow from the table:

1. **No silent escape hatches.** Any flag, attribute, or environment
   variable that disables a safety check (bounds, borrow, overflow)
   must be named as unsafe, off by default, and reported in build
   output. A release build is *not* such a flag: release may elide a
   check only with a proof (§9.3), never by policy.
2. **Trilingual parity applies to safety.** Every safety keyword,
   diagnostic, and lint (`unsafe`, borrow errors, bounds panic
   messages, safety-contract docs) exists in English, Bangla script,
   and Banglish 1:1:1 per charter. A safety concept expressible in one
   language and not the others is a charter violation and a soundness
   hazard (a programmer who cannot read the obligation cannot meet it).
3. **Bootstrap honesty.** The assembly seed and early compiler stages
   will not meet this contract. Each stage must state which subset it
   checks and which it does not; a stage that does not borrow-check
   must not be described as memory-safe. Self-hosting does not
   retroactively make earlier stages sound.

## 6. UB catalogue (what `unsafe` must never cause, safe code cannot)

The following are UB in Pirbaba (target list; each entry needs a
spec sentence and a test before it is claimed enforced):

1. Dereferencing a null, dangling, misaligned, or out-of-bounds pointer.
2. Reading/writing through a pointer outside its allocation's
   provenance, including one-past-the-end dereference and pointer
   arithmetic that leaves the allocation (except forming the
   one-past-the-end pointer itself, if the spec allows it).
3. Data race: concurrent unsynchronised accesses, ≥1 write, same
   location, no happens-before edge.
4. Creating an invalid value: invalid `bool`/`char`/enum discriminant,
   non-UTF-8 in a UTF-8 string type, null/misaligned/dangling
   reference, slice whose length exceeds its allocation.
5. Violating aliasing: mutable reference aliasing any other live
   reference to overlapping memory; writing through a shared reference
   outside audited interior-mutability types.
6. Use after move / double drop / drop of uninitialised value, where
   reachable only via `unsafe` (safe code: compile error).
7. Calling a function through a pointer of the wrong signature;
   calling an `unsafe` function without meeting its documented
   preconditions; returning from a function in a way that violates
   the ABI (e.g. wrong calling convention across FFI).
8. Breaking an `unsafe` trait's contract (e.g. claiming a type is
   thread-safe when it is not) — the *implementation* is the UB
   source even if the crash happens elsewhere.
9. Unwinding/panicking across an FFI boundary that does not permit it;
   resuming execution after a panic in a state the spec forbids.
10. Executing inline assembly that violates its declared clobbers,
    operands, or the aliasing/validity rules for values it touches.

Explicitly **not** UB (defined, however unpleasant): integer overflow
per §3.2 rule, bounds panic, borrow panic, deadlock, leak, OOM abort,
stack-overflow abort, hash-collision slowdown, wrong results.

## 7. `unsafe` — obligations of the programmer

`unsafe` does not mean "the compiler trusts me" in the abstract. Each
form carries specific, checkable obligations. Writing `unsafe` without
being able to state which catalogue entries (§6) you are taking
responsibility for, and why they cannot happen, is a defect even if
the program happens to run.

### 7.1 `unsafe` block
- The block is the smallest scope that needs it. Everything inside is
  the programmer's proof obligation; everything outside remains
  compiler-checked, and the block must not let invalid state escape
  into safe code (no invalid values stored where safe code can read
  them, even transiently across a callback or panic point).
- Each block carries a `// SAFETY:` comment (in any of the three
  languages; tooling must accept all three) stating: which §6 entries
  are in play, what invariant makes them impossible, and where that
  invariant is established. A block without one fails lint in
  stdlib and is warned in user code. (Target rule; not implemented.)
- Panic safety inside the block: if any call inside can panic, the
  state observable during unwinding must already be valid.

### 7.2 `unsafe` function
- The function's documentation states its preconditions as a contract:
  pointer validity/alignment/provenance, lifetime, aliasing,
  thread-safety, initialisation, and any value invariants the caller
  must uphold. Undocumented precondition = the function's bug, not the
  caller's.
- The function may assume its preconditions; it must not assume more
  (e.g. it may not assume a pointer is non-null unless the contract
  says so).
- Calling it requires an `unsafe` block at the call site, so every
  obligation transfer is syntactically visible and greppable.

### 7.3 `unsafe` trait/interface implementation
- Implementing it asserts a property the compiler cannot check
  (thread-safety, validity, FFI layout, etc.). The implementor owes
  the proof for *all* uses, including generic code instantiated by
  others. This is the highest-blast-radius form of `unsafe`; stdlib
  additions need review by a second person (target process).

### 7.4 Encapsulated `unsafe` (safe API over unsafe internals)
This is how stdlib and good libraries work, and where most real
soundness bugs live. The author owes:
- **Abstraction soundness:** no sequence of calls to the safe API —
  including with hostile generic parameters, panicking callbacks,
  re-entrancy, and concurrent use where the types allow it — can
  cause UB. "Callers won't do that" is not an argument; if safe code
  *can* do it, the abstraction must survive it.
- Private fields guarding safety invariants (§3.6); no safe method
  may expose a way to break them (e.g. handing out `&mut` to internal
  length/capacity, or a raw pointer safe code can misuse — returning
  a raw pointer is safe only if dereferencing it still requires
  `unsafe` and its validity contract is documented).
- A written safety argument per `unsafe` block (§7.1), reviewed
  against §6, kept with the code.
- Tests with hostile impls (§10.3), not only friendly ones.

### 7.5 FFI obligations
- Foreign functions are `unsafe` to call, always, unless wrapped by an
  audited safe abstraction that validates everything crossing the
  boundary (null checks, length checks, UTF-8 validation, ownership
  transfer rules).
- The contract must state: who owns each allocation, who frees it and
  with which allocator, string encoding and NUL-termination, callback
  thread and re-entrancy rules, panic/unwind prohibition across the
  boundary, and error-code conventions. "It works with this C library
  version" is not a contract.
- Layout (`repr(C)`-class) is part of the contract: field order,
  padding, enum representation, and ABI must be specified, not
  observed from one build.

### 7.6 Raw pointers and inline assembly
- Forming a raw pointer is safe; dereferencing it is `unsafe` and
  owes validity, alignment, provenance, aliasing, and lifetime proof
  at the dereference point.
- Pointer-to-integer and integer-to-pointer casts are `unsafe`-adjacent:
  they destroy provenance information and must be linted; code using
  them owes an argument that the resulting pointer still satisfies §6.2.
- Inline assembly is `unsafe`, must declare all inputs/outputs/clobbers
  truthfully, and must not violate validity/aliasing for values it
  touches. The bootstrap seed being assembly does not exempt later
  inline asm from this rule.

### 7.7 What `unsafe` does not buy
- It does not disable type checking, borrow checking of safe
  references, or bounds checks elsewhere. It unlocks specific
  operations; it is not a mode.
- It does not make UB "defined if it works on my machine." Optimiser
  assumptions (§1) mean UB code may break under a different
  optimisation level, inlining decision, or compiler version — which
  is precisely why §12 requires C-comparison benchmarks to be UB-free
  on the C side too, else the comparison is meaningless.

## 8. Trusted computing base

Soundness is conditional on all of the following. Each entry needs an
owner and a test/audit strategy before any soundness claim is made:

1. Compiler front end: parser, name resolution, type checker, borrow
   checker, trait solver — a bug that accepts an invalid program is a
   soundness bug.
2. Compiler back end: optimiser and code generator (including the
   assembly bootstrap seed and, later, the self-hosted compiler);
   optimiser must respect the aliasing/validity model it assumes.
3. Standard library `unsafe` internals (§7.4) and runtime
   (allocator interface, panic/unwind machinery, thread spawn/join,
   stack-overflow handling).
4. Linker, loader, and ABI conformance of the target platform.
5. Hardware executing the documented instruction semantics.

Explicitly not in the TCB: user `unsafe` code (its author's problem),
foreign libraries (their contract, §7.5), and input data (must be
handled safely however hostile).

## 9. Design requirements (how the checker must behave)

1. **Reject, don't guess.** If the checker cannot prove a safe program
   sound, it rejects it (with a trilingual diagnostic naming the rule
   and the fix). False rejections are a usability bug; false
   acceptances are soundness bugs. When in doubt, reject.
2. **Diagnostics are part of safety.** Every rejection explains, in
   the programmer's chosen language (EN/BN/Banglish 1:1:1): what rule,
   where, and what change would satisfy it. A borrow error a Bangla
   speaker cannot read is a charter failure, not a translation TODO.
3. **Check elision only by proof.** Bounds/overflow/borrow runtime
   checks may be removed only when the compiler proves the check
   cannot fail (range analysis, dominating check, type invariant).
   Elision decisions must be testable: a test that would panic with
   checks must panic identically at every optimisation level, or be
   proven unreachable. Performance work (§12) may not weaken this.
4. **No implicit unsafe.** No operation with §6 potential is reachable
   from safe code through coercion, overload resolution, macro
   expansion, or default trait methods. Macros expand to checked code;
   a macro cannot smuggle `unsafe` past the call site's visibility —
   `unsafe` inside a macro definition is attributed and linted there.
5. **Lint surface (target):** `unsafe` without `SAFETY:` comment;
   undocumented `unsafe` fn/trait; pointer-int casts; FFI without
   contract comment; `unsafe` block larger than one operation cluster;
   disabling a safety check by flag/attribute. Lints warn by default,
   deny in stdlib.
6. **Deterministic checking.** Same program, same verdict, independent
   of optimisation level, target word size (within spec), or language
   spelling chosen. A program safe in English spelling is safe in
   Bangla and Banglish spelling — the three are one language, and a
   checker divergence between spellings is a soundness bug.

## 10. Test plan (required before any claim)

No test below exists yet. This is the plan they will be judged by.

### 10.1 Checker tests
- Compile-fail suite: one minimal program per §3 rule violation
  (use-after-move, dangling reference, double mutable borrow, null
  construction attempt, inactive variant read, send/share violation,
  private-field construction, …), each asserting rejection *and* the
  diagnostic code, in all three languages.
- Compile-pass suite: the nearest legal neighbour of each fail case,
  asserting acceptance (guards against reject-everything cheating).
- Trilingual equivalence: every test program mechanically respelled
  EN→BN→Banglish; verdicts and diagnostic codes must be identical.

### 10.2 Runtime / defined-failure tests
- Bounds, overflow (per §3.2 rule), division by zero, borrow-panic,
  stack-overflow abort, OOM policy: each observed as the specified
  defined failure at every optimisation level (§9.3), never as a
  crash-with-corruption or silent wrong value.
- Destructor exactly-once on normal/early-return/panic paths;
  panic-during-destructor policy as specified.

### 10.3 Soundness / adversarial tests
- Hostile generic impls against stdlib abstractions (§3.6, §7.4):
  panicking `Drop`/`Clone`/`Eq`/`Hash`, re-entrant callbacks,
  types that lie about size hints, iterators that change length
  mid-iteration.
- Fuzzing: parser, type checker, and stdlib parsers/decoders fed
  adversarial input; oracle is "defined failure or valid result,
  never UB" — run under sanitizers (ASan/UBSan-class) and, when it
  exists, a Pirbaba UB-checking interpreter (Miri-class) for the
  `unsafe` subset.
- Concurrency stress: data-race detector (TSan-class) over stdlib
  synchronisation tests; loom-class exhaustive interleaving for core
  primitives if/when feasible.
- Optimiser differential tests: same program at all optimisation
  levels and vs. the reference interpreter; divergent observable
  behaviour (beyond §4 unspecified choices) is a bug in one of them.
- Soundness regression suite: every soundness bug ever found gets a
  permanent minimal test, named by issue, never deleted. A fix
  without a regression test is not a fix.

### 10.4 Audit
- Every `unsafe` block in stdlib: `SAFETY:` argument (§7.1) reviewed
  by someone other than its author; audit list generated mechanically
  (grep/tooling) so "all of them" is checkable, not asserted.
- Dependency policy: a dependency with `unsafe` is TCB-adjacent;
  vendoring or auditing is required before stdlib may depend on it.

## 11. Acceptance gates

Soundness may be *claimed* (in README, docs, or release notes) only
when all of the following hold on a named commit. Partial completion
is reported as partial, with the missing gates named — per charter,
accurate over volume.

- [ ] G1. Safe subset specified: grammar + typing/borrow rules written
      down sufficiently that §3 items each cite a rule. (This document
      is the scope; the rulebook is separate work.)
- [ ] G2. Checker implements those rules; §10.1 suites pass, including
      trilingual equivalence.
- [ ] G3. Runtime defined-failure behaviour (§10.2) passes at all
      optimisation levels.
- [ ] G4. Stdlib `unsafe` audit complete (§10.4): mechanical list,
      every entry with reviewed `SAFETY:` argument.
- [ ] G5. Adversarial suite (§10.3) green: hostile impls, fuzzing
      under sanitizers with a stated run budget, race detection on
      concurrency tests.
- [ ] G6. Soundness regression suite exists and is run in CI on every
      change to checker/optimiser/stdlib.
- [ ] G7. Diagnostics for every §3 rejection exist in EN, BN, and
      Banglish, tested by §10.1.
- [ ] G8. No silent escape hatch: §5 rule 1 verified by test (flag
      that disables checks is named unsafe, off by default, reported).
- [ ] G9. Claim wording reviewed against §2/§4: conditional statement,
      non-guarantees not contradicted by marketing text.

Until G1–G9: permitted wording is "designed to be memory-safe as
Rust; not yet implemented/verified." Forbidden wording: "memory-safe",
"sound", "cannot segfault", or any comparison implying achieved parity.

## 12. C / Rust / Go criteria

The charter's three comparisons are measurement obligations, not
slogans. Safety interacts with each differently.

### 12.1 vs C — "fast as C" without C's UB
- C's speed partly comes from the optimiser assuming no UB across a
  huge UB surface (signed overflow, aliasing, null, bounds, lifetime).
  Pirbaba must reach comparable speed *while checking* (§9.3 proof-based
  elision, zero-cost abstractions, monomorphisation-class generics),
  not by importing C's UB surface into safe code.
- Criterion: benchmark suite vs `gcc -O2` (charter), geomean reported,
  same algorithms, C versions UB-free (checked with sanitizers — a
  UB-fast C baseline proves nothing), Pirbaba versions in safe code
  unless the benchmark's point is an `unsafe` kernel, in which case
  both sides and the `SAFETY:` argument are shown.
- Safety criterion vs C: every §6 entry that is UB in C and reachable
  in safe C code must be impossible or defined-failure in safe
  Pirbaba. The table C-UB → Pirbaba-defined is a deliverable; entries
  where Pirbaba matches C's UB in safe code are defects by definition.
- FFI with C is expected and supported under §7.5; it does not dilute
  the safe-code guarantee for code that does not cross that boundary.

### 12.2 vs Rust — "memory-safe as Rust" means the same contract shape
- Parity target is Rust's *soundness contract*, not its syntax:
  ownership/borrow, no null, bounds-checked, data-race freedom,
  `unsafe` as explicit obligation transfer, encapsulated stdlib
  `unsafe`. §§2–7 are deliberately Rust-shaped because that contract
  is proven at scale; deviating needs a written argument that the
  deviation preserves §2.
- Criterion: for each §3 guarantee, name the Rust counterpart and any
  Pirbaba difference. Known deliberate-difference candidates to decide
  explicitly (not by drift): integer-overflow rule, panic=abort vs.
  unwind, interior-mutability surface, async (if any) and its
  pinning/cancellation safety, trait-object and generics model.
  Undecided ≠ decided-by-accident; each gets a decision record.
- Non-goal: bug-for-bug or API compatibility with Rust. A Pirbaba
  program is not a Rust program; the *contract* is the parity claim,
  and only after §11 gates.
- Where Rust itself has known soundness holes or undecided models
  (aliasing model evolution, `unsafe` ergonomics), Pirbaba adopts the
  conservative side and documents it, rather than inheriting an open
  question silently.

### 12.3 vs Go — "compile fast as Go", safety at least Go's floor
- Go's contract: memory-safe and type-safe in safe code, data races
  *possible* in safe code (detector provided, freedom not
  guaranteed), `unsafe` package as the escape hatch, GC-managed
  memory, defined integer wraparound, bounds panics.
- Pirbaba's floor is therefore: everything Go guarantees, plus
  data-race freedom (§3.4) and deterministic destruction (§3.5),
  which Go does not promise. Claiming "as safe as Go" would be
  *under*-claiming the design; claiming Rust parity before §11 would
  be over-claiming the implementation. Both errors are forbidden.
- Compile-speed criterion: measured compile time (charter) on a
  stated corpus vs. Go toolchain on the same machine, reported with
  the safety checking *on*. Disabling borrow/bounds checking to hit a
  compile-time number, then reporting the number, is exactly the
  silent-escape-hatch violation of §5 rule 1.
- GC difference is a design decision to record: ownership without GC
  (Rust-shaped) vs. GC (Go-shaped) changes §3.1/§3.5 mechanisms,
  pause behaviour, and FFI rules. This document assumes the charter's
  "ownership/borrow" wording — i.e. no required GC — until the user
  rules otherwise. If that changes, §§3, 6, 7 must be revised, not
  reinterpreted.

### 12.4 Summary table (target contracts, not current state)

| Property | C | Rust | Go | Pirbaba (target) |
|---|---|---|---|---|
| Memory safety in safe code | No safe subset | Guaranteed (cond.) | Guaranteed (cond.) | Guaranteed (cond., §2) |
| Data-race freedom | No | Guaranteed | Not guaranteed | Guaranteed (§3.4) |
| Null deref in safe code | Possible (UB) | Impossible | Panic (defined) | Impossible (§3.1) |
| Bounds violation | UB | Panic | Panic | Panic (§3.1) |
| Signed overflow | UB | Defined (panic/wrap per mode) | Wraps (defined) | Defined, rule TBD (§3.2) |
| Escape hatch | Whole language | `unsafe` + obligations | `unsafe` package | `unsafe` + obligations (§7) |
| Destruction | Manual | Deterministic, exactly-once | GC, non-deterministic | Deterministic (§3.5) |
| Current Pirbaba status | — | — | — | **Not implemented** |

## 13. Open decisions (need user/design ruling, not drift)

1. Panic model: unwind vs. abort-only (§3.5). Affects FFI, destructor
   rules, code size, compile time.
2. Integer overflow release rule: panic vs. wrap vs. saturate (§3.2),
   per operation or global. Affects C-speed comparison (§12.1).
3. Interior mutability and async surface, if any (§3.3, §12.2).
4. Allocator failure policy per API class (§3.5).
5. Whether a Miri-class UB interpreter is in scope for v1 or later
   (§10.3) — strongly recommended, honestly expensive.
6. Exact `unsafe` spellings in Bangla script and Banglish, and
   `SAFETY:` comment markers in all three languages (§5 rule 2, §7.1).
   Trilingual parity means these are designed together, not translated
   after.

## 14. Honest status

- Implemented: **nothing.** No compiler, checker, runtime, stdlib, or
  tests exist in this repo at writing. No guarantee in §3 is enforced
  by any running code; no test in §10 has been run; no gate in §11 is
  met; no benchmark in §12 has been measured.
- This document's value is as a contract to build against and to be
  judged by — including the forbidden-claims rule in §11, which
  applies from now, especially while there is nothing to claim.
- Next step per charter ("bootstrap only, then ask user for
  suggestion"): assembly bootstrap seed, with each stage stating
  which §3 subset it checks (§5 rule 3), then user direction.
