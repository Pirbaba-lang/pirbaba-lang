# 24 — Generics: Checking, Monomorphization, Arity/Bounds Errors, Compile-Time Cost Control (v2)

> **Status: SPEC / DESIGN ONLY — UNIMPLEMENTED.**
> No generics checker, inference engine, monomorphizer, code generator, test, or
> benchmark described in this document exists in this repository at the time of
> writing. Nothing here is verified, measured, or shipped. Every syntax example
> is **proposed**, not accepted language surface, until the user rules on it.
> No claim of C speed, Rust safety, or Go compile speed is made by this document;
> §10 defines how such claims would have to be earned.

Charter constraints this slice must satisfy (from `CHARTER.md`):

1. Trilingual 1:1:1 — every keyword/type/builtin/diagnostic in English, Bangla
   script, and Banglish. No subset.
2. Fast as C — measured vs `gcc -O2`, geomean reported, no claim without numbers.
3. Memory-safe as Rust — ownership/borrow, no null, bounds-checked, `unsafe` explicit.
4. Compile fast as Go — measured compile time.
5. Assembly-written bootstrap seed; self-hosting endgame.
6. Accurate over volume.

---

## 1. Scope

### 1.1 In scope

- Generic functions, generic structs/enums (nominal types), generic impl blocks,
  and generic type aliases (see §3.5 for the alias restriction).
- Type parameters, bounds (trait/interface constraints), associated types
  (minimal form, §3.4), and explicit + inferred type arguments.
- Checking: declaration checking, definition checking (once, parametrically),
  instantiation checking (per use site).
- Arity errors and bounds errors: catalogue, spans, notes, suggestions (§6).
- Monomorphization: instantiation discovery, deduplication, naming, recursion
  and blow-up control (§7).
- Compile-time cost control: budgets, caching, lazy instantiation, metrics,
  and user-facing limits (§8).
- Interaction with ownership/borrowing and lifetimes at the level generics
  need (bounds on lifetimes, no hidden copies/moves).
- Trilingual diagnostics for every error in this slice (§6.4).

### 1.2 Out of scope / explicitly deferred

Each item below is **not** in v2 generics unless the user rules otherwise.
Deferring is a decision, not an omission; each needs its own slice before use.

| Deferred feature | Reason for deferral |
|---|---|
| Higher-kinded types (`F<_>`) | Large inference/checking cost; no v2 need stated. |
| Specialization / overlapping impls | Breaks coherence reasoning; Rust still gates it. |
| Variadic generics | Arity model stays fixed and checkable (§5). |
| Const generics beyond fixed-size array length | Codegen + equality checking cost; array length may be handled by the array slice, not here. |
| Generic associated types (GATs) | Lifetime-in-associated-type checking is its own problem. |
| Type-level computation / dependent types | Unbounded compile-time cost, conflicts with §8. |
| Runtime type erasure / boxing as the default | Conflicts with C-speed goal; see §7.1. |
| Reflection over instantiations | No runtime type metadata is promised. |
| Macros generating generics | Macro slice owns expansion; generics only see expanded code. |

### 1.3 Non-goals

- Generics are not a preprocessor: no textual substitution semantics. A generic
  definition is checked once, on its own, against its declared bounds (§4.2).
  This is the Rust/Go model, deliberately not the C++ template / C macro model,
  because definition-time checking is what makes errors local and compile
  times predictable.
- No implicit conversions are introduced by generics. Instantiation never
  inserts a cast, box, clone, or copy that the source did not write.
- No silent fallback: if an instantiation cannot be checked or generated
  within budget, compilation fails with a diagnostic (§8.4), never with
  degraded code.

---

## 2. Terminology

| Term | Meaning in this document |
|---|---|
| Type parameter | A named placeholder declared on a definition, e.g. `T` in `fn id<T>(x: T) -> T`. |
| Type argument | A concrete (or itself generic) type supplied/inferred at a use site, e.g. `i32` in `id::<i32>(1)`. |
| Bound | A requirement on a type parameter, e.g. `T: Ord`. Satisfied only by an impl. |
| Impl | A declaration that a type satisfies a trait, e.g. `impl Ord for i32`. |
| Instantiation | A definition plus a full set of type arguments, e.g. `id::<i32>`. |
| Monomorphization | Generating one concrete copy of a generic definition per distinct instantiation actually used. |
| Parametric checking | Checking a generic definition once, treating each `T` as opaque except for its bounds. |
| Coherence | The rule set guaranteeing at most one impl can apply to any (trait, type) pair. |
| Arity | The number of type parameters declared vs. type arguments supplied. |

Proposed syntax used in examples (all **undecided**, §11): `fn name<T: Bound>(...)`,
explicit arguments `name::<T>(...)`, bounds with `+`, `where` clauses. Angle
brackets and `::<>` are symbols, not keywords, so they are identical in English,
Bangla, and Banglish source; any *keyword* introduced by generics (e.g. a
`where`-equivalent) must exist in all three languages before it ships (§6.4).

---

## 3. Language design (proposed)

### 3.1 Declarations

```text
fn max<T: Ord>(a: T, b: T) -> T { if a >= b { a } else { b } }

struct Pair<A, B> { first: A, second: B }

enum Option<T> { Some(T), None }

impl<T: Clone> Pair<T, T> { fn dup_first(self) -> Pair<T, T> { ... } }
```

Rules:

- Every type parameter must be *used* in the definition (in a field, variant,
  parameter, return type, or bound of another parameter), or declared phantom
  by an explicit marker. Unused parameters are an error (E2409), because an
  unused parameter makes inference at use sites underdetermined and inflates
  monomorphization with meaningless distinct instantiations.
- Type parameter names are scoped to the definition; shadowing an outer type
  parameter in a nested generic definition is an error (E2410), not a warning,
  to keep diagnostics unambiguous in all three languages.
- Bounds may be written inline (`T: Ord + Clone`) or in a `where` clause;
  both forms must lower to the identical internal representation, and mixing
  forms for the same parameter is allowed only if they do not repeat a bound
  (duplicate bound = E2411, with a note pointing at both occurrences).
- A bound must name a trait (or a lifetime, §3.6). Bounding by a concrete type
  (`T: i32`) is an error (E2412) with a suggestion to use the concrete type
  directly or name the trait intended.

### 3.2 Inference of type arguments

- Type arguments are inferred by unification from the types of value arguments
  and, where unambiguous, from the expected result type.
- Inference is **local**: no whole-program inference, no inference across
  function bodies, no defaulting of an unconstrained parameter to a concrete
  type (no integer-float-style fallback for generics). An underdetermined
  parameter is an error (E2405) asking for an explicit argument — never a guess.
- Explicit arguments (`max::<i32>(a, b)`) override inference for the parameters
  given; a partial explicit list is not allowed in v2 (all or none), which
  keeps arity checking (§5) a simple equality check. Partial application of
  type arguments, if ever wanted, is a separate proposal.
- Inference must not depend on argument evaluation order, hash iteration order,
  or module load order. The same program must infer the same arguments on
  every run and machine (determinism, §7.5).

### 3.3 Bounds and impls

- A bound `T: Ord` is satisfied only by a visible `impl Ord for <type>`.
  Structural/duck typing is not used: having the right methods without the
  impl does not satisfy the bound (error E2403 names the missing impl).
- **Coherence:** at most one impl of a trait for a given type may exist in the
  whole program. Overlapping impls are an error at the second impl (E2407),
  reporting both impl locations. There is no specialization escape hatch in v2.
- **Orphan rule (proposed):** an impl must be declared in the module that
  defines either the trait or the type. This is what makes coherence checkable
  without whole-program search and keeps incremental compilation (§8.3) sound.
  Whether Pirbaba adopts the orphan rule, a relaxed form, or none is an open
  user decision (§11); the checker design must not silently assume it.
- Blanket impls (`impl<T: Clone> Foo for T`) are allowed only if they cannot
  overlap any other impl under the coherence check; the checker must prove
  non-overlap or reject (E2407), never accept-and-hope.
- Auto traits (e.g. `Send`/`Sync`-equivalents), if the concurrency slice
  introduces them, are out of this slice; generics only require that bounds on
  them behave like any other bound.

### 3.4 Associated types (minimal)

- A trait may declare associated types (`type Item;`), and an impl fixes them.
  In bounds they are written `T: Iterator<Item = u8>` (proposed syntax).
- Associated types are *outputs* of the impl, not extra type parameters:
  they do not count toward arity (§5) and are never inferred independently.
- If the associated-type binding in a bound disagrees with the impl, that is a
  bounds error (E2404) naming expected vs. actual, not an arity error.
- Generic associated types are deferred (§1.2).

### 3.5 Type aliases

- `type IntPair = Pair<i32, i32>;` — aliases are transparent abbreviations,
  checked for arity and bounds at the alias definition, and expanded before
  monomorphization. An alias never creates its own instantiation.
- A generic alias `type PairOf<T> = Pair<T, T>;` is allowed; its parameters
  obey the same used-parameter and arity rules. Recursive aliases
  (`type A = Pair<A, i32>;`) are an error (E2413) unless recursion passes
  through a nominal type that the layout slice accepts.

### 3.6 Lifetimes and ownership interaction

- Type parameters may carry lifetime bounds (`T: 'a`, proposed syntax) meaning
  values of type `T` must live at least as long as `'a`. Lifetime parameters
  themselves belong to the borrow-checking slice; this slice only fixes that
  generics checking must not erase, invent, or extend lifetimes.
- Instantiation preserves ownership exactly: `fn take<T>(x: T)` moves `x`;
  `fn peek<T>(x: &T)` borrows. Monomorphization must not insert a copy/clone
  for a non-`Copy` instantiation, and must not turn a move into a borrow.
  A generic body that needs `T: Copy` or `T: Clone` must declare that bound;
  using copy/clone operations without the bound is a definition-time error
  (E2402), caught once, not per instantiation.
- No null: `Option<T>` is the only "maybe absent" form, for every `T`,
  including reference types. Generics add no nullable instantiation.

### 3.7 Variance (proposed, minimal)

- Type parameters of user-defined nominal types are **invariant** in v2,
  except where the borrow slice defines variance for reference types
  themselves (`&'a T` covariant in `'a`). Invariance is the safe default:
  it cannot create a use-after-free through subtyping, at the cost of
  rejecting some programs Rust accepts.
- Declared variance annotations are deferred. If added later, they must be
  checked against field positions (a parameter used in a mutable field cannot
  be declared covariant), and that check is part of this slice's successor,
  not an unchecked annotation.

---

## 4. Checking design

### 4.1 Pipeline position

```text
parse → resolve names → declaration check → definition check (parametric)
      → instantiation discovery + instantiation check → monomorphization
      → borrow check (per instantiation or parametric — §4.4) → codegen
```

Generics checking owns the middle three stages. It consumes resolved names and
trait/impl tables; it produces a set of fully-checked instantiations with
concrete types for codegen. It must not depend on codegen details.

### 4.2 Definition checking (once, parametrically)

- Each generic definition is checked **exactly once**, with each type
  parameter treated as an opaque type known only through its bounds.
- Inside the body, only operations justified by the bounds are allowed:
  calling a method requires the corresponding trait bound (E2402 otherwise);
  comparing requires `Ord`/`Eq`-equivalent bound; arithmetic requires the
  relevant operator trait bound. There is no "it will work for the types
  people actually pass" path.
- Consequence, and the point of the design: if a definition checks, **every**
  instantiation whose arguments satisfy the bounds is well-typed. Instantiation
  checking (§4.3) therefore never re-checks the body; it only checks arity
  and bounds. This is what keeps both error locality and compile time sane,
  and it is the property the test suite must defend (§9.2).
- Bounds declared but never used in the body are a warning (W2401) with a
  suggestion to remove them, because an unused bound needlessly restricts
  callers and can block otherwise-valid instantiations.

### 4.3 Instantiation checking (per use site)

At each use of a generic definition, in this order (order matters for which
error is reported first; tests pin it, §9.3):

1. **Arity:** supplied/inferred argument count equals declared parameter count (§5).
2. **Well-formedness:** each argument is itself a well-formed type (its own
   nested generic arguments pass arity + bounds recursively).
3. **Bounds:** each argument satisfies every bound on its parameter, via a
   visible impl (§3.3), including associated-type bindings (§3.4) and
   lifetime bounds (§3.6).
4. **Inference completeness:** no parameter remains underdetermined (§3.2).

Failure at any step is a compile error at the use site; compilation of the
rest of the program continues far enough to report independent errors in the
same run (error recovery, §6.3), but no code is generated for a program with
any generics error.

### 4.4 Borrow checking interaction (open design point)

Two sound options; the choice belongs with the borrow slice, recorded here so
generics does not pre-empt it:

- **Parametric borrow check:** check the generic body once against its bounds
  (bounds must then express everything borrow checking needs, e.g. `T: 'a`).
  Cheaper, better errors, stricter bounds.
- **Per-instantiation borrow check:** re-check each monomorphized body.
  More permissive, cost multiplies with instantiation count (§8), errors can
  surface at use sites for definition bugs.

Proposed default: parametric, for compile-time and error-locality reasons.
Whichever is chosen, the acceptance tests (§9) must include a generic body
that is borrow-invalid for some valid instantiation, proving the chosen
design rejects it (at definition time under parametric checking).

### 4.5 Separate compilation / metadata

- A compiled module must export, for each generic definition: parameter list,
  bounds, and the checked body in a form the instantiating module can
  monomorphize (generics are not erased, so bodies must travel — as with
  Rust/Go-style monomorphization and unlike Java erasure).
- Metadata format, versioning, and cross-version compatibility are **not**
  designed here; they belong to the module/build slice. This slice only
  requires: instantiating a generic from another module produces identical
  checking results and identical generated code as instantiating a local one
  (§7.5 determinism), and stale metadata is detected, never silently used.

---

## 5. Arity errors

Arity is checked before bounds (§4.3), because a bounds message against a
misaligned argument list is noise.

| Case | Code | Behaviour |
|---|---|---|
| Too many type arguments | E2400 | Error at the argument list; span covers the excess arguments; note states declared count and lists parameter names. |
| Too few type arguments | E2401 | Error at the argument list; note names the parameters left without arguments. No defaulting fills them in (§3.2), unless a parameter declares an explicit default (below). |
| Argument given for a non-generic definition | E2400 | Same code; note says the definition takes no type parameters. |
| Generic definition used with no arguments and inference cannot determine them | E2405 | Underdetermined-parameter error (§3.2), not an arity error; suggestion shows the explicit form. |
| Associated type counted as an argument by the user | E2400/E2404 | If written positionally, arity error with a note that associated types are named bindings (§3.4); if the binding value is wrong, E2404. |

- **Default type parameters** (`struct S<T = i32>`, proposed): allowed only on
  nominal types, only trailing, and a defaulted parameter may be omitted at a
  use site, in which case arity is satisfied by the default. Defaults are
  checked (bounds included) at the definition. Function type parameters have
  no defaults in v2 — a function default would interact with inference in ways
  this slice does not specify.
- Arity errors never cascade: after E2400/E2401 at a use site, bounds checking
  for that use site is suppressed, and the expression's type is treated as an
  error type so downstream errors are not duplicated (§6.3).

---

## 6. Bounds errors and diagnostics

### 6.1 Error catalogue (this slice)

Codes are proposed allocations in the `E24xx` block; final numbering belongs
to the diagnostics slice. Every code below needs a trilingual message (§6.4)
and at least one compile-fail test (§9.3) before it can ship.

| Code | Condition | Primary span | Required notes |
|---|---|---|---|
| E2400 | Too many type arguments | excess arguments | declared parameter list |
| E2401 | Too few type arguments | argument list | parameters left unfilled |
| E2402 | Operation in generic body not justified by bounds | operation in body | bound that would justify it; parameter declaration |
| E2403 | Bound not satisfied: no impl | type argument at use site | trait, type, where impls are searched; "impl exists but not in scope" variant if applicable |
| E2404 | Associated-type binding mismatch | binding in bound | expected (bound) vs. actual (impl) |
| E2405 | Type parameter underdetermined by inference | use site | explicit-argument form as suggestion |
| E2406 | Ambiguous impl / ambiguous inference (two equally valid choices) | use site | both candidates listed; never pick one silently |
| E2407 | Overlapping impls (coherence violation) | second impl | first impl location |
| E2408 | Recursive generic instantiation exceeds depth limit (§7.4) | use site that closes the cycle | instantiation chain, truncated with count |
| E2409 | Unused type parameter | parameter declaration | phantom-marker suggestion |
| E2410 | Type parameter shadows outer parameter | inner declaration | outer declaration |
| E2411 | Duplicate bound on same parameter | second bound | first bound |
| E2412 | Bound is not a trait/lifetime | bound | suggestion (concrete type or trait name) |
| E2413 | Recursive type alias | alias definition | cycle path |
| E2414 | Instantiation budget exceeded (§8.4) | use site / definition | budget, current count, largest contributors |
| W2401 | Declared bound never used in body | bound | removal suggestion |

### 6.2 Message quality rules

- Every bounds error names: the parameter, the bound, the actual type
  argument, and the use site — in that order — so the message is greppable
  and translatable as one template with four slots.
- If an impl exists for a *nearby* type (e.g. `Ord for &T` but argument is
  `T`, or impl in a module not imported), the diagnostic says so explicitly
  rather than a bare "not satisfied". Near-miss detection is best-effort and
  must never change whether the program is accepted.
- Suggestions are machine-applicable only when unambiguous (e.g. adding the
  missing bound to the definition for E2402 when the parameter is local).
  A suggestion must never propose weakening a bound on a public definition
  without flagging that it changes the API.
- No error message may contain an internal type representation (raw ids,
  mangled names). Types are rendered as the user wrote them, in the user's
  language where the type has trilingual names.

### 6.3 Error recovery

- One bad instantiation must not mask independent errors elsewhere: checking
  continues across definitions and use sites, collecting errors, up to a
  documented cap (proposed: 100 diagnostics, then a summary line). The cap
  and its message are part of the diagnostics slice; generics must not emit
  unbounded cascades from a single root cause (arity suppression, §5, is the
  main mechanism).
- Exit status is non-zero if any `E24xx` was emitted; warnings alone do not
  fail the build unless the user opted into warnings-as-errors.

### 6.4 Trilingual requirement

- Every `E24xx`/`W24xx` message, note, and suggestion exists in English,
  Bangla script, and Banglish before the error can ship — 1:1:1, no English
  fallback string presented as final. A missing translation is a build
  failure in the compiler's own test suite (§9.5), not a runtime fallback.
- Message templates use named slots (`{param}`, `{bound}`, `{actual}`,
  `{site}`), never positional concatenation, so word order can differ per
  language.
- Type/trait names inside messages use the name form of the language the user
  selected for diagnostics, independent of the language the source was
  written in. Source language and diagnostic language are separate settings;
  generics checking must not conflate them.
- This document is written in English; it does not itself satisfy the
  trilingual requirement for any user-facing string. The Bangla and Banglish
  strings are owed work, listed in §9.5 acceptance.

---

## 7. Monomorphization design

### 7.1 Strategy

- **Monomorphize by default:** one concrete copy per distinct instantiation
  actually reachable from the program entry points (and exported items).
  Unused generic definitions generate no code. Unused instantiations of a
  used definition generate no code.
- Rationale: this is the only strategy that gives C-class runtime speed
  (no boxing, no dictionary passing, inlining and layout specialization
  available to codegen) and Rust-class safety (concrete types, concrete
  borrow checking). Its cost is compile time and binary size, which §8
  exists to control. Erasure/dictionary passing as an opt-in for cold,
  size-sensitive code is a possible later proposal; it is not v2 and must
  never be selected silently by the compiler.
- Layout: `Pair<i32, u8>` and `Pair<u8, i32>` are distinct instantiations
  with potentially distinct layouts; layout rules belong to the layout slice.
  Generics requires only that identical instantiations have identical layout
  everywhere (one definition of the type per program).

### 7.2 Instantiation discovery

- Worklist algorithm: start from reachable non-generic roots; scanning a body
  enqueues every generic use with its concrete arguments; repeat until the
  worklist empties. Each distinct (definition, arguments) pair is processed
  once (memoized in a hash set keyed by the canonical argument tuple).
- Canonicalization: arguments are compared after alias expansion (§3.5) and
  after normalizing bound-equivalent forms, so `PairOf<i32>` and
  `Pair<i32, i32>` are the *same* instantiation, generated once.
- Discovery order must not affect the final set or generated code (§7.5);
  the worklist is processed in a deterministic order (e.g. sorted by
  canonical key) at least for output and diagnostics.

### 7.3 Naming / mangling

- Generated symbol names are deterministic functions of (module path,
  definition name, canonical type arguments) — never of memory addresses,
  hash seeds, timestamps, or discovery order. Same input program ⇒ same
  symbol names, byte-for-byte, across runs and machines. This is required
  for incremental caching (§8.3), reproducible builds, and sane linker errors.
- Mangling scheme itself (escaping, length limits, hash suffix for very long
  names) belongs to the codegen/linker slice; this slice requires only
  determinism, uniqueness (distinct instantiations ⇒ distinct symbols), and
  that diagnostics never show mangled names (§6.2).

### 7.4 Recursion and blow-up

- A generic definition may instantiate itself with different arguments
  (`fn f<T>(x: T) { f::<Pair<T, T>>(...) }`). Unbounded growth of argument
  types is the classic monomorphization non-termination; it must be caught,
  not hung on.
- **Depth limit:** instantiation chain depth is capped (proposed default:
  64 nested instantiations of the same definition; exact number is a user/
  tuning decision, §11). Exceeding it is E2408 with the chain shown — a
  compile error, never a hang, stack overflow, or OOM in the compiler.
- **Size limit:** the canonical size of a type argument (node count) is
  likewise capped, since depth alone does not bound width
  (`Pair<Pair<...>, Pair<...>>` trees). Both limits are reported through
  E2408/E2414 with the offending chain, and both are raisable by an explicit
  user flag (§8.4) — raising them is the user's informed choice, with the
  compile-time cost stated in the flag's help text.
- Legitimate recursive data (`enum List<T> { Cons(T, Box<List<T>>) }`)
  instantiates `List<T>` once per `T` and terminates by deduplication
  (§7.2); the limits above must not reject it. A test pins this (§9.4).

### 7.5 Determinism

Same source + same compiler version + same flags ⇒ same instantiation set,
same symbol names, same diagnostics (including order), same generated code.
Any hash map in the checker/monomorphizer must use a fixed seed or sorted
iteration wherever iteration order can reach output. Non-determinism found
by the test suite (§9.4) is a release-blocking bug, not a flake to retry.

### 7.6 Deduplication and identical-code folding

- Identical instantiations are generated once (§7.2). Beyond that, folding
  distinct instantiations whose generated bodies happen to be identical
  (e.g. `id::<i32>` vs `id::<u32>`) is a codegen/linker optimization,
  allowed only if it cannot change observable behaviour (function-pointer
  identity is the known hazard: if the language promises distinct addresses
  for distinct functions, folding must respect it — that promise, or its
  absence, is a language decision for the user, §11, not a compiler detail).

---

## 8. Compile-time cost control

Monomorphization's known failure mode is compile-time and binary-size
explosion. Go's compile speed is a charter goal, so cost control is a
designed feature here, not an afterthought. **None of the mechanisms below
exist yet**; this section specifies what must be built and measured.

### 8.1 Cost model (what is being controlled)

Compile time attributable to generics ≈
(definition checking, once per definition)
+ (instantiation checking, once per use site)
+ (monomorphization + codegen, once per distinct instantiation).

The third term is the dangerous one: it scales with distinct instantiations,
which user code can grow combinatorially (`Pair<A,B>` over many `A`,`B`).
Every mechanism below attacks one of these three terms, and §8.5 metrics
must report them separately so regressions are attributable.

### 8.2 Structural controls (by design, not by flag)

- Definition bodies are checked once (§4.2) — never re-checked per
  instantiation. This is the single largest structural saving vs. a
  template model and is non-negotiable in this design.
- Only reachable instantiations are generated (§7.1); dead generic code is free.
- Instantiation checking is O(bounds) table lookups against impl tables,
  with impl lookup memoized per (trait, type) pair within a compilation.
- Inference is local and unification-based with no backtracking search over
  impls: bounds are checked, not solved by search. (Trait solving by
  backtracking search is how compile times become unpredictable; v2 bounds
  are deliberately not a logic-programming system. Blanket impls are the one
  place needing care: applying one is a single step, and chains of blanket
  impls are depth-capped like §7.4.)

### 8.3 Caching and incrementality

- **Per-instantiation cache:** generated code for an instantiation is cached
  keyed by (definition body hash, canonical arguments, relevant flags,
  compiler version). A cache hit must be indistinguishable from regeneration
  (§7.5). Cache invalidation on any input change is mandatory; a stale-cache
  miscompilation is a correctness bug of the highest severity.
- **Incremental recompilation:** changing one module re-checks its definitions
  and re-generates only instantiations whose definition or arguments changed.
  Coherence/orphan rules (§3.3) exist partly to make this sound; if the user
  rejects the orphan rule, the incremental design must be revisited and the
  compile-time cost of the alternative measured before adoption.
- Cache location, size cap, and eviction belong to the build slice; this
  slice requires the key design above and a `--no-cache`-equivalent flag so
  benchmarks (§10) can measure cold and warm compile times separately.

### 8.4 Budgets and user-facing limits

- **Instantiation budget:** a configurable cap on distinct instantiations per
  compilation (proposed default to be set from benchmark data, §10 — not
  guessed here). Exceeding it is E2414, listing the definitions contributing
  the most instantiations, so the user can act (reduce type-parameter
  combinations, split the crate/module, or raise the budget knowingly).
- **Per-definition budget:** the same, per generic definition, catching the
  single-definition combinatorial case earlier and with a better message.
- Budgets are **errors, not silent truncation**: the compiler never drops,
  merges, or erases instantiations to fit a budget (§1.3).
- Flags to raise/lower budgets and the §7.4 depth/size limits are explicit,
  documented in all three languages, and echoed in the build log when
  non-default, so a slow build is explainable after the fact.

### 8.5 Metrics (required output, not optional tooling)

Every compilation can emit, on request (flag name undecided):

- counts: generic definitions checked, use sites checked, distinct
  instantiations generated, cache hits/misses;
- time split: definition checking / instantiation checking /
  monomorphization+codegen / rest of compilation;
- top-N definitions by instantiation count and by codegen time;
- binary-size contribution of monomorphized code, if the linker slice can
  attribute it; otherwise reported as "not yet attributable", never estimated
  silently.

These metrics are the raw material for the Go-compile-speed criterion (§10.3)
and for setting the §8.4 default budgets from data.

### 8.6 Parallelism

- Monomorphization/codegen of distinct instantiations is embarrassingly
  parallel once discovery (§7.2) completes; the design must keep
  instantiations independent (no shared mutable state) so the build slice can
  parallelize without changing results (§7.5 holds at any thread count).
- Parallelism must respect a job limit and memory cap: compile-time speed
  bought by OOM-ing the user's machine (note the charter context: modest
  RAM) is not speed. Default job count and memory behaviour are build-slice
  decisions, measured under §10.3 conditions.

---

## 9. Test plan

No tests exist yet. This section is the contract the implementation must
satisfy; a feature without its tests below is not done, however well it
appears to work by hand.

### 9.1 Test kinds

| Kind | What it proves |
|---|---|
| Compile-pass | Valid generic programs are accepted and run with expected output. |
| Compile-fail (golden diagnostics) | Invalid programs are rejected with the exact code, span, and message template (§6), in each language. |
| Property / fuzz | Random generic programs (valid and mutated-invalid) never crash, hang, or OOM the compiler; accepted programs never exhibit memory unsafety (§10.2). |
| Determinism | Same input compiled repeatedly (and at different job counts) yields identical symbols, diagnostics order, and output bytes (§7.5). |
| Cost | Instantiation counts and compile times on the §10 workloads stay within budget; blow-up programs fail with E2408/E2414 in bounded time. |

### 9.2 Definition-checking tests (the §4.2 property)

- A generic body using an operation without the justifying bound is rejected
  at the definition (E2402) **even if it is never instantiated**, and even if
  every actual instantiation would have satisfied the bound.
- A generic body that checks is accepted for every bound-satisfying
  instantiation in a generated matrix of argument types (property test):
  no instantiation of a checked definition may fail body checking.
- Unused-bound warning W2401 fires, and removing the bound then admits a
  previously-rejected instantiation.

### 9.3 Arity and bounds error tests

- One compile-fail test per catalogue row (§6.1), asserting code + primary
  span + note contents; golden files reviewed by a human, not auto-blessed
  without reading.
- Ordering test: a use site with both wrong arity and unsatisfied bounds
  reports arity only (§5), and no cascade errors follow (§6.3).
- Near-miss tests: impl exists but not imported; impl for `&T` vs `T`;
  associated-type mismatch (E2404) vs missing impl (E2403) are distinguished.
- Ambiguity test: two applicable impls/inferences produce E2406 listing both;
  the compiler must not pick one (run repeatedly to catch order dependence).
- Coherence test: overlapping impls across two modules produce E2407 naming
  both locations, regardless of module load order.

### 9.4 Monomorphization tests

- Reachability: an unused generic definition and an unused instantiation
  produce no symbols in the output (checked against the symbol table).
- Deduplication: the same instantiation reached via aliases, re-exports, and
  multiple modules is generated exactly once.
- Recursive data type (`List<T>`) instantiates once per `T` and terminates.
- Blow-up: self-instantiating definitions with growing arguments fail with
  E2408 within a bounded time/memory envelope (test asserts wall-clock and
  that the compiler exits, not hangs); raising the limit flag then lets a
  deeper-but-finite case through.
- Ownership: instantiating `take<T>` with a non-`Copy` type moves (use after
  move is rejected by borrow checking); no copy/clone is inserted
  (verified by a type whose clone has an observable side effect / counter).
- Determinism: §9.1 determinism row, including symbol names (§7.3).

### 9.5 Trilingual tests

- For every `E24xx`/`W24xx`: the message renders in English, Bangla script,
  and Banglish with all slots filled; a missing or empty translation fails
  the compiler's own test suite (§6.4).
- The same invalid program, written in each source language and diagnosed in
  each diagnostic language (3×3 matrix), yields the same error code and span.
- Keyword parity: any generics keyword (§2) parses in all three languages and
  the three forms produce identical checked output.

### 9.6 Cost tests

- A synthetic combinatorial program (many `Pair<A, B>` combinations) triggers
  E2414 at the configured budget with correct top-contributor reporting,
  and compiles successfully with the budget raised — proving the budget is
  the only blocker.
- Cache correctness: modify a generic body, recompile, output reflects the
  change (no stale instantiation); modify an unrelated module, instantiations
  are cache hits (§8.5 metrics assert hit counts).
- Compile-time regression tests on the §10.3 workloads with recorded
  baselines; a regression beyond the agreed threshold (§10.4) fails CI/local
  verification, whichever the project mandates at that time. (Per current
  project rules this is local verification for Pirbaba; the mechanism, not
  the venue, is what this slice specifies.)

---

## 10. Acceptance criteria — C / Rust / Go

The charter's three bars, made measurable for this slice. **All thresholds
below are proposed targets for user approval, not results.** Until the
measurements exist, the honest status of every row is UNMEASURED.

### 10.1 Fast as C (runtime)

- Workloads: at least three generic-heavy programs with direct C equivalents
  (e.g. generic sort over several element types, generic hash map, generic
  numeric kernel), plus the same programs written non-generically in Pirbaba
  to isolate generics overhead from language overhead.
- Method: Pirbaba optimized build vs `gcc -O2` (record exact gcc version and
  flags), same machine, same inputs, multiple runs, median reported;
  geomean across workloads reported as the headline number, per charter.
- Proposed target: geomean runtime within 1.10× of `gcc -O2`, and generic vs
  non-generic Pirbaba within 1.02× (monomorphization should make generics
  ~free at runtime; a larger gap indicates boxing/dictionary leakage or
  missed inlining and must be explained, not averaged away).
- Binary size reported alongside (monomorphization trades size for speed);
  no size target is proposed until baseline data exists.

### 10.2 Memory-safe as Rust

- No program accepted by generics checking may exhibit, through generic code:
  use-after-free, double-free, data race via generic containers, null
  dereference, or out-of-bounds access — without an explicit `unsafe` block
  written by the user. Bounds-checked indexing and ownership rules apply
  inside generic bodies exactly as outside (§3.6).
- Evidence required, not assertion: the §9.1 property/fuzz suite (generated
  generic programs, including adversarial instantiation patterns) run under
  whatever sanitizer/ASan-equivalent the backend supports, with zero safety
  violations; plus targeted tests for the known hazard classes — variance
  (§3.7 invariance), coherence (§3.3), associated-type mismatch, lifetime
  bound erasure, and copy/clone insertion (§9.4).
- Comparison framing: "as safe as Rust" for this slice means the same
  *classes* of bug are compile-time errors in safe code, demonstrated by
  compile-fail tests for each class — not a claim of identical type systems.

### 10.3 Compile fast as Go

- Workloads: a clean build and an incremental (one-module change) build of a
  generic-heavy program of stated size (lines, definitions, distinct
  instantiations all reported via §8.5 metrics), with an equivalent Go
  program using Go generics, built with `go build` (record Go version).
- Method: cold cache and warm cache reported separately (§8.3); wall-clock
  median of repeated runs; machine specs recorded; job count recorded (§8.6).
- Proposed target: clean-build wall time within 2.0× of `go build` on the
  equivalent program for v2, tightening only on measured data and user
  ruling. (Go's compiler is exceptionally fast partly because Go generics
  use a dictionary/stenciling hybrid; matching it exactly with full
  monomorphization is not assumed — the gap, whatever it is, gets reported
  with the §8.5 time split showing where it goes.)
- Blow-up behaviour is part of compile speed: pathological programs must
  fail fast with E2408/E2414 (§9.4, §9.6), never hang. A compiler that is
  fast on good programs and hangs on bad ones does not meet this criterion.

### 10.4 Reporting rules (all three bars)

- Every number ships with: workload, compiler versions and flags, machine,
  run count, and median/geomean as applicable. A number without its method
  is not a result.
- Regressions: once baselines exist, a >5% geomean regression on any bar
  (proposed threshold) blocks acceptance of the change that caused it until
  explained and explicitly accepted by the user.
- No bar is claimed met from a single workload, a single run, or a
  micro-benchmark alone.

### 10.5 Acceptance checklist for this slice

The slice is done only when **all** of the following are true and evidenced:

- [ ] User has ruled on the open decisions in §11 (syntax, orphan rule,
      variance, limits, thresholds) — or explicitly delegated them.
- [ ] Declaration, definition, and instantiation checking implemented per §4,
      with the §4.2 property demonstrated by §9.2 tests.
- [ ] Every catalogue error (§6.1) implemented with correct span/notes and
      passing golden tests in all three languages (§9.3, §9.5).
- [ ] Monomorphization per §7: reachable-only, deduplicated, deterministic,
      recursion/blow-up bounded with E2408 (§9.4).
- [ ] Cost controls per §8: budgets with E2414, per-instantiation cache with
      correct invalidation, §8.5 metrics emitted on request (§9.6).
- [ ] Trilingual parity: keywords, diagnostics, and flag help in English,
      Bangla, Banglish, enforced by tests, no English fallback (§6.4, §9.5).
- [ ] C bar measured per §10.1 and reported with method; target met or gap
      explicitly accepted by the user.
- [ ] Rust bar evidenced per §10.2 (fuzz/property + hazard-class tests).
- [ ] Go bar measured per §10.3 (cold/warm, clean/incremental) and reported
      with method; target met or gap explicitly accepted by the user.
- [ ] Documentation updated in the trilingual learning section in the same
      change that lands the implementation, simple enough for a beginner,
      per standing project rules.

Until every box is checked with evidence, the status line at the top of this
document remains: **UNIMPLEMENTED / UNMEASURED**.

---

## 11. Open decisions for the user

Nothing below is decided by this document; implementation must not silently
choose.

1. **Syntax:** `fn name<T: Bound>` + `name::<T>` explicit form, or another
   surface? What are the Bangla/Banglish forms of any generics keywords
   (e.g. `where`, trait/impl keywords owned by their slices)?
2. **Orphan rule:** adopt Rust-style, relax it, or none — knowing it trades
   impl freedom against coherence checking and incremental compile speed (§3.3, §8.3)?
3. **Variance:** invariant-only for v2 (§3.7), or declared variance from the start?
4. **Associated types in v2 at all,** or bounds-only first with associated
   types as a fast follow (§3.4)?
5. **Default type parameters** on nominal types (§5): in or out?
6. **Limits:** instantiation depth/size caps (§7.4) and budget defaults (§8.4)
   — set now by fiat, or after first benchmark data (recommended: after data,
   with interim conservative values clearly marked interim)?
7. **Function-pointer identity** vs identical-code folding (§7.6): is
   `id::<i32> != id::<u32>` as addresses a language guarantee?
8. **Acceptance thresholds:** §10.1 (1.10× C geomean), §10.3 (2.0× Go build),
   §10.4 (5% regression gate) — accept, tighten, or loosen?
9. **Borrow-check placement:** parametric vs per-instantiation (§4.4),
   jointly with the borrow slice.

---

## 12. Risks

| Risk | Mitigation in this design |
|---|---|
| Monomorphization blow-up makes compile times un-Go-like on real programs | Budgets + metrics (§8.4–8.5), reachable-only generation, caching, parallelism (§8.6); honest §10.3 measurement before any claim. |
| Bounds system too weak, users route around it with `unsafe` | Definition checking with expressive bounds from the start (§3.3–3.4); track `unsafe` usage in generic code as a design signal. |
| Coherence/orphan rules rejected late, invalidating incremental design | Decision surfaced now (§11.2) before implementation, not after. |
| Diagnostics translated late or partially, breaking 1:1:1 | Trilingual tests gate shipping each error (§6.4, §9.5); no English fallback. |
| Determinism bugs from hash-order dependence | §7.5 rule + determinism tests at multiple job counts (§9.1). |
| Scope creep (HKTs, specialization, const generics) before basics are proven | Explicit deferral table (§1.2); each addition needs its own slice and acceptance evidence. |
