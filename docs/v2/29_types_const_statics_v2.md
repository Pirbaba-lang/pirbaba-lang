# 29 — Const Evaluation, Statics, and Interior Mutability (v2)

Status: **SPEC / DESIGN ONLY — UNIMPLEMENTED.**
Worker slice: 29/100, Pirbaba restart v2.
Repo state at writing: bootstrap-empty (charter + README only; no lexer, parser,
type checker, const evaluator, code generator, standard library, or tests for
this slice exist). Nothing in this document is implemented, measured, or
verified. Every keyword below is a **proposal** requiring user ratification,
and every performance/safety statement is an acceptance target, not a result.

Governing charter (from `CHARTER.md`): trilingual 1:1:1 (English = Bangla
script = Banglish, no subset); fast as C (measured vs `gcc -O2`); memory-safe
as Rust (ownership/borrow, no null, bounds-checked, `unsafe` explicit);
compile-time fast as Go; assembly bootstrap seed, self-hosting endgame;
accurate over volume.

Scope of this slice:

1. `const` items and compile-time function evaluation (CTFE).
2. `static` items: storage, initialization, linkage, address identity.
3. Interior mutability: the one unsafe primitive and the safe wrappers built
   on it, and why they do not break the borrow checker.

Out of scope (owned by other slices, referenced only where they interact):
ownership/borrow rules in general, `Send`/`Sync` trait definitions, thread
spawning, FFI/`extern` statics in depth, thread-local storage (deferred, §7),
linker scripts, and the general diagnostic format. Where this document needs
a concept from another slice, it names the dependency rather than redefining it.

---

## 1. Proposed trilingual keywords and names

Charter rule: every keyword, type, builtin, and diagnostic exists in all three
forms with identical semantics; mixing forms in one file is legal (a keyword is
a keyword in any of its three spellings); there is no "English-only" subset.
All spellings below are **PROPOSED, not ratified**. Bangla forms prefer plain
words a beginner can read over transliterated English; Banglish is the Roman
spelling of the Bangla word, not of the English word, so the Bangla and
Banglish forms teach each other.

### 1.1 Core keywords (this slice)

| Concept | English | Bangla | Banglish | Notes |
|---|---|---|---|---|
| compile-time constant | `const` | `ধ্রুবক` | `dhrubok` | "fixed/constant" |
| program-lifetime storage | `static` | `স্থির` | `sthir` | "fixed/stationary" — deliberately distinct from `ধ্রুবক`: a static has a place, a const has only a value |
| mutable | `mut` | `বদলযোগ্য` | `bodoljoggo` | "changeable"; assumed shared with the binding slice — ratify once, globally |
| unsafe block/fn | `unsafe` | `অনিরাপদ` | `oniraapod` | assumed shared with the unsafe slice |
| function | `fn` | `কাজ` | `kaj` | assumed shared; placeholder in examples below |

`static` vs `const` naming is the main teaching risk in this slice: beginners
conflate them in C and Rust. The Bangla pair helps — `ধ্রুবক` (a value that
never changes and has no home) vs `স্থির` (a thing that lives in one fixed
place for the whole program). Documentation and diagnostics must always state
which of the two properties (value vs place) a rule is about.

### 1.2 Interior-mutability type names (standard library, proposed)

These are library types, not keywords, but charter 1:1:1 still applies: each
must have all three names as aliases of one type, usable interchangeably.

| Type | Bangla | Banglish | Meaning |
|---|---|---|---|
| `UnsafeCell` | `অনিরাপদকোষ` | `oniraapodkosh` | the one unsafe primitive (§6.1) |
| `Cell` | `কোষ` | `kosh` | single-thread copy-in/copy-out cell |
| `RefCell` | `ধারকোষ` | `dharkosh` | runtime-checked borrowing cell |
| `Mutex` | `তালা` | `tala` | "lock" |
| `RwLock` | `পঠনলেখনতালা` | `pothonlekhontala` | read-write lock |
| `Atomic` | `অবিভাজ্য` | `obibhajjo` | "indivisible" (generic: `Atomic<i64>` etc.) |
| `OnceLock` | `একবারতালা` | `ekbartala` | initialize-at-most-once cell |
| `LazyLock` | `অলসতালা` | `olostala` | initialize on first use |

### 1.3 Atomic ordering names (proposed)

| Ordering | Bangla | Banglish |
|---|---|---|
| `Relaxed` | `শিথিল` | `shithil` |
| `Acquire` | `গ্রহণ` | `grohon` |
| `Release` | `ছাড়` | `chhar` |
| `AcqRel` | `গ্রহণছাড়` | `grohonchhar` |
| `SeqCst` | `ক্রমিক` | `kromik` |

### 1.4 Lexical rules for the three spellings

- All three spellings of a keyword tokenize to the **same token kind**; the
  AST, type checker, and code generator never see which spelling was used.
  Pretty-printing may normalize to the file's dominant script (formatter
  slice decides); semantics never depend on spelling.
- Bangla identifiers/keywords are matched after Unicode NFC normalization;
  visually identical but differently-encoded spellings must not become
  distinct keywords or a way to shadow one. Zero-width joiner/non-joiner
  inside a keyword spelling is rejected with a diagnostic, not silently
  accepted (homograph/shadowing defence).
- A user identifier may not reuse any of the three spellings of any keyword.
  Shadowing rules are identical in all scripts.
- Diagnostics for this slice must be emitted in the script of the offending
  token (or the user's configured diagnostic language), with the same error
  code in all three. Error codes proposed here (`E29xx`) are placeholders
  until the diagnostics slice assigns the global numbering.

### 1.5 The same program three ways (illustrative, not compilable today)

```text
const MAX: i64 = 100;
static COUNTER: Atomic<i64> = Atomic::new(0);
```

```text
ধ্রুবক MAX: i64 = 100;
স্থির COUNTER: অবিভাজ্য<i64> = অবিভাজ্য::new(0);
```

```text
dhrubok MAX: i64 = 100;
sthir COUNTER: obibhajjo<i64> = obibhajjo::new(0);
```

(Constructor/method names such as `new` also need 1:1:1 forms; that table
belongs to the standard-library naming slice. Examples in the rest of this
document use English spellings for brevity; every example is required to work
identically in the other two spellings, and §9 tests that.)

---

## 2. `const`: a value, not a place

### 2.1 Definition

A `const` item binds a name to a value computed entirely at compile time:

```text
const NAME: Type = const_expr;
```

- It has **no storage and no address identity**. Each use is conceptually a
  fresh copy of the value (in practice: inlined as an immediate, folded into
  the using expression, or materialized in read-only data by the code
  generator — an implementation detail the program cannot observe).
- Taking a reference to a `const` (`&NAME`) yields a reference to a temporary
  copy with the lifetime rules of an ordinary rvalue, **not** a `'static`
  reference to a unique location. Two `&NAME` expressions are not guaranteed
  to be pointer-equal. (This is the Rust rule; the C rule, where `const`
  means "read-only variable with an address", is explicitly rejected — see §8.)
- A `const` may be declared at module level or inside a function body; both
  are the same construct. Inner `const`s shadow outer ones by the normal
  scoping rules.
- The type annotation is mandatory at module level (no inference across item
  boundaries — needed for fast, parallel, Go-like compilation and for clear
  diagnostics). Inside a function, annotation is also required in v1 for
  uniformity; relaxing it is an open question (§11).

### 2.2 Where a `const` value may be used

Anywhere a compile-time value is required, and anywhere an ordinary value is:

- array lengths: `[u8; MAX]`, repeat expressions `[0; MAX]`;
- pattern matching: `match x { MAX => ..., _ => ... }` (by value equality);
- generic const arguments, if/when const generics land (other slice);
- initializers of other `const`s and of `static`s;
- discriminant values of enums (other slice);
- ordinary expressions, where it behaves as the literal it evaluates to.

### 2.3 Eligible types

A `const` type must be a type whose values can be fully materialized at
compile time and copied into each use site without observable identity:

- Allowed: integers, `bool`, `char`, floats (restricted, §4.6), tuples,
  arrays, structs/enums composed of allowed types, string slices pointing
  into read-only data, and references to other `const`/`static` data with
  `'static` lifetime where the pointee is itself const-eligible.
- **Forbidden: any type containing interior mutability** (`Cell`, `RefCell`,
  `Mutex`, `Atomic`, `UnsafeCell`, …). Rationale: because each use of a
  `const` is a fresh copy, `const C: Cell<i64> = Cell::new(0);` would give
  every use site its own independent cell — mutations would silently vanish
  between uses. Rust permits this with a lint; Pirbaba forbids it outright
  (error `E2901`) and the diagnostic must suggest `static` instead. This is a
  deliberate "safer/clearer than Rust" decision, to be ratified by the user.
- Forbidden: raw pointers (except null-like sentinels if the language even has
  them — it should not in safe code), function pointers to non-`const` code
  paths that capture state (plain `fn` pointers to named functions are
  allowed: they are just addresses of code), types with destructors/`Drop`
  (a copied value would run drop logic per copy — surprising and possibly
  unsound for resource types), and any type whose construction requires
  runtime allocation that escapes (see §4.5 for transient allocation).

### 2.4 Evaluation timing and errors

- A module-level `const` is evaluated when first needed by compilation
  (another const, a static initializer, a type, code generation), and the
  result is cached (§10.3). An unused `const` with an erroneous initializer
  (e.g. division by zero) is still an error if it is public/exported;
  a private unused one may be diagnosed as dead code instead — but never
  silently accepted if it is reachable. (Exact dead-code policy: diagnostics
  slice; the safety requirement is only that no erroneous const value can
  reach code generation.)
- Const evaluation failure is a **compile-time error with a span**, never a
  runtime panic and never a silently wrapped value (§4.4).

---

## 3. `static`: a place, for the whole program

### 3.1 Definition

A `static` item declares exactly one storage location, alive from program
start to program exit, with a stable address:

```text
static NAME: Type = const_expr;
```

- `&NAME` is a `'static` reference to the unique location; pointer equality
  between two `&NAME` expressions holds.
- The initializer must be a const expression (§4). There is **no dynamic
  initialization**: no code runs at program startup to initialize statics, in
  any order, ever. This eliminates the C++ static-initialization-order fiasco
  and Go's package-init ordering rules by construction. Anything that needs
  runtime initialization uses `OnceLock`/`LazyLock` explicitly (§6.5), where
  the synchronization cost and the failure mode are visible in the type.
- Visibility is orthogonal: whether a static is exported is decided by the
  visibility keyword of the module slice, **not** by `static`. (C overloads
  `static` to also mean internal linkage; Pirbaba rejects that overload —
  one keyword, one meaning, in all three languages.)
- A private, never-referenced static may be eliminated by the compiler;
  an exported or address-taken one may not. Elimination must not change
  observable behaviour (it cannot, if unreferenced — but see §3.5 on `Drop`).

### 3.2 Immutability and `static mut`

- A plain `static` is immutable through shared references, exactly like any
  `&T`: `NAME = ...` and `&mut NAME` are compile errors in safe code.
- Mutation of a static is possible only through interior mutability (§6):
  `static COUNTER: Atomic<i64>`, `static TABLE: Mutex<...>`, etc. The
  synchronization discipline is then part of the type, checked by the type
  system, instead of a comment.
- **`static mut` is proposed to be forbidden entirely**, not merely
  unsafe-to-access. Rust allows `static mut` with every access inside
  `unsafe`; in practice it is a recurring source of data races and aliasing
  UB, and everything legitimate it does is expressible with `Atomic`,
  `Mutex`, `OnceLock`, or (in genuinely unsafe low-level code) an
  `UnsafeCell` static whose accesses are individually `unsafe`. Removing it
  shrinks the unsafe surface and the teaching burden. This is a proposal for
  user ratification (§11); if rejected, the fallback is the Rust rule:
  declaration allowed, every read/write/reference requires `unsafe`, and
  forming a reference to a `static mut` is itself an unsafe operation with a
  documented aliasing obligation.
- Even under the fallback, safe code must never be able to race through a
  static: the `Sync` requirement (§3.3) plus the `static mut` rule together
  are the whole proof obligation for "no data races via globals in safe code".

### 3.3 The `Sync` requirement

- `static NAME: T` requires `T: Sync` (safe to share `&T` between threads),
  because any thread may obtain `&NAME`. `Cell`/`RefCell` statics are
  therefore compile errors (`E2902`), with a diagnostic suggesting `Mutex`,
  `Atomic`, or thread-local storage (when it exists).
- `T: Send` is not required merely for declaration (the value never moves),
  but constructors used in the initializer must be const (§4) and any
  `OnceLock<T>`-style runtime-filled static additionally requires `T: Send`
  at the point a value is stored from one thread and read from another;
  the wrapper types encode this in their own bounds (§6).
- The check is performed by the type checker on the declared type, including
  through user-defined structs: a struct containing a `Cell` is not `Sync`
  and cannot be a static unless the author writes an `unsafe impl Sync`
  (unsafe slice owns that mechanism; this slice requires that such an impl
  be the *only* way to override the automatic derivation).

### 3.4 Placement and code generation

- Immutable static with no interior mutability → read-only data section
  (`.rodata`); the hardware enforces immutability and pages can be shared.
- Static containing interior mutability/atomics → writable data (`.data`),
  or zero-initialized data (`.bss`) when the initializer is all zero bytes,
  so it costs no file space.
- Alignment of the static is at least the alignment of its type; atomics get
  their required lock-free alignment or the type is rejected on that target
  (§6.4) — never silently misaligned.
- No initializer code is emitted; the bytes are in the binary image. Startup
  cost of statics is therefore zero beyond page mapping — a C-parity
  requirement (§8).

### 3.5 Destruction

- Statics are **never dropped**. Their destructors do not run at program
  exit (the OS reclaims memory; buffered/file resources must be flushed by
  explicit program logic, not by a global destructor). This matches Rust and
  avoids exit-order hazards.
- Because never-dropped can surprise, a static whose type has a non-trivial
  `Drop` produces a warning (`W2901`, proposed) explaining that the
  destructor will not run, unless the type is one of the sanctioned wrappers
  (`Mutex`, `OnceLock`, …) whose drop is known to be a no-op for statics.
  Whether this is a warning or an error is an open question (§11).

### 3.6 Cycles and self-reference

- A static initializer may reference `const`s and may take the address of
  other statics (including, pathologically, itself — allowed only if the
  reference is never dereferenced during const evaluation; the address is a
  link-time relocation, not a compile-time value).
- A static initializer may **not** read the *value* of any static (its own or
  another's): values are not known until link/load time, and reading them at
  compile time would reintroduce initialization-order semantics. `E2903`.
- Const cycles (`const A: i64 = B + 1; const B: i64 = A + 1;`) are detected
  during evaluation and reported as a cycle with the full dependency chain,
  in the user's script — not as a stack overflow of the compiler.

---

## 4. Const evaluation (CTFE)

### 4.1 What is a const expression

A const expression is built only from:

- literals and references to `const` items;
- arithmetic, comparison, bitwise, and logical operators on eligible types;
- tuple/struct/enum construction and field access; array construction,
  indexing (bounds-checked), slicing of const arrays/strings;
- `if`/`match`, blocks, local `let` bindings (immutable or locally mutable —
  mutation of locals during evaluation is fine, it is not observable);
- loops (`while`, `for` over const ranges/arrays) — phase 2, §4.7;
- calls to `const fn` functions (§5);
- casts between numeric types and `char`/integer conversions, with the
  checked semantics of §4.4;
- references to const data and dereferencing them during evaluation, where
  the pointee was created within the same evaluation or is a `const`/`static`
  address used opaquely (never read through, §3.6).

Everything else — I/O, allocation that escapes, FFI calls, reading clocks or
randomness, thread operations, environment access, mutable-global reads,
interior-mutability operations, pointer arithmetic on addresses, `unsafe`
operations other than those explicitly whitelisted for `const fn` (§5.3) —
is a compile error (`E2904`) naming the non-const operation and its span.

### 4.2 Determinism

Const evaluation is a pure function of the source and the target description:

- Same source + same target ⇒ same value, on any host, at any time. No host
  endianness, host pointer width, host float quirks, timestamps, or
  filesystem state may leak in. Target-dependent quantities (pointer width,
  alignment, endianness) come from the target descriptor and are exposed to
  const code only through explicit builtins (e.g. `size_of::<T>()`), so
  cross-compilation is exact.
- Evaluation order of sub-expressions with no observable effect is
  unspecified, but the *result and the first reported error* must be
  deterministic; the evaluator defines a canonical order for error reporting.

### 4.3 Termination and resource limits

Const evaluation must never hang the compiler (charter: compile fast as Go;
a hung compiler is the worst failure mode):

- The evaluator runs with a **fuel** budget (abstract steps) and caps on
  recursion depth and on total materialized bytes. Defaults are generous
  (far above any legitimate table-generation use) but finite.
- Exhausting fuel is a compile error (`E2905`) that reports the budget, the
  const item being evaluated, and the call chain — not a compiler crash,
  hang, or OOM. Raising the budget is an explicit compiler flag, so a build
  that needs it says so in its build files.
- Fuel accounting must be cheap: a counter decrement per evaluator step, not
  per source construct, so normal consts cost effectively nothing (§10).

### 4.4 Checked semantics — errors, not wraps, not panics

Inside const evaluation, every operation that could fail at runtime is a
compile-time error instead:

- integer overflow (including in debug/release alike — const semantics do
  not depend on build profile), division/remainder by zero, shift by ≥ bit
  width or by a negative amount, out-of-bounds indexing, invalid enum
  discriminant construction, `char` construction from an invalid scalar,
  negation of the minimum integer, and casts that lose information where
  the cast is defined as checked (cast policy: numeric slice; this slice
  requires only that const casts follow the same rule as runtime checked
  casts and fail at compile time when they would fail at runtime).
- There is no "wrapping in const context" escape hatch in v1. Code that
  wants modular arithmetic in a const uses explicit wrapping operations
  (e.g. `wrapping_add`) if the numeric slice provides them as `const fn`s —
  making the intent visible at the call site.

### 4.5 Allocation during evaluation

- Phase 1: no heap allocation in const evaluation at all. Values are
  immediates, tuples, arrays, and structs thereof; strings are slices into
  read-only data.
- Later phase (only if a real need is demonstrated): transient allocation
  inside the evaluator (build a table with a growable buffer, then freeze it
  into an array) may be allowed provided no allocated address escapes into
  the resulting value. Escaping allocation (a `const` that is, or contains,
  a heap pointer) is permanently forbidden: it would need a runtime owner,
  a drop story, and an address identity — all three contradict §2.1.

### 4.6 Floating point in const context

- Float literals and basic arithmetic in consts are allowed only with
  strict IEEE-754 semantics for the target format, round-to-nearest-even,
  no fast-math, no fused multiply-add contraction unless written explicitly,
  and canonical NaN handling defined by the numeric slice.
- If the bootstrap evaluator cannot guarantee bit-exact float results on
  every host (a real risk for an assembly-written seed), float const
  *arithmetic* is deferred and only float literals / negation are allowed
  until it can. Shipping non-deterministic float consts is not acceptable;
  deferring them is. Open question (§11).

### 4.7 Phasing

| Phase | Capability | Gate |
|---|---|---|
| CTFE-0 | literals, arithmetic, comparisons, references to other consts | bootstrap |
| CTFE-1 | `const fn` calls, control flow (`if`/`match`), struct/tuple/array construction and indexing, checked casts | first self-hosting steps |
| CTFE-2 | loops, locally mutable bindings, slice operations | after CTFE-1 is proven |
| CTFE-3 | trait-method calls in const context, const generics interaction | only with the traits/generics slices; not promised |

Each phase is additive: a program valid in an earlier phase keeps its exact
meaning. No phase may weaken §4.2–§4.4.

---

## 5. `const fn`

### 5.1 Definition

```text
const fn name(args) -> Type { body }
```

A `const fn` may be called both at compile time (in const expressions) and at
runtime (as an ordinary function). One definition, one semantics: the runtime
behaviour is the specification, and the const evaluator must agree with it
bit-for-bit on every input where both are defined. This is tested directly
(§9.3) — divergence between const-evaluated and runtime-evaluated results is
a compiler bug of the highest severity, because it silently changes program
meaning depending on where a call happens to be evaluated.

### 5.2 Restrictions on the body

A `const fn` body may use only const-eligible operations (§4.1). In
particular it may not: perform I/O or FFI; read or write statics (mutable or
not — reading even an immutable static would make the result depend on
link-time placement); use interior mutability; spawn or synchronize threads;
read time/randomness/environment; or call a non-`const fn`. Violations are
errors at the definition site (`E2906`), not at each call site, so a library
author learns immediately that a function is not const-callable.

- Parameters and return type must be const-eligible types (§2.3), except that
  a `const fn` may additionally accept references to const data with an
  explicit lifetime where the reference does not escape into the result
  beyond that lifetime (exact lifetime rules: borrow slice).
- Recursion is allowed, bounded by the evaluator's fuel/depth caps at compile
  time and by the ordinary stack at runtime.

### 5.3 `unsafe` inside `const fn`

- `const unsafe fn` (keyword order to be ratified) declares that calling it
  requires `unsafe` in both contexts. Inside, only a whitelist of unsafe
  operations is permitted during const evaluation (initially: none beyond
  what safe const code can do; candidates such as raw-pointer reads of const
  data are added one at a time, each with evaluator checks that turn UB into
  a compile error — e.g. reading through a dangling or misaligned pointer in
  const evaluation is `E2907`, never actual UB in the compiler process).
- The evaluator must be memory-safe against hostile const code: no const
  program, however malicious, may crash the compiler, read host memory, or
  produce a value that violates the type system. The evaluator is part of
  the trusted computing base and is fuzzed as such (§9.4).

### 5.4 What `const fn` is not

- Not a macro: arguments are values, evaluated once, typed.
- Not guaranteed inlining or runtime constant-folding: at runtime it is an
  ordinary function; the optimizer may fold it when arguments are known, but
  programs may not rely on that for correctness (only const contexts
  guarantee compile-time evaluation).
- Not a back door for compile-time code generation with side effects: no
  file output, no build-script behaviour. Build-time generation, if ever
  wanted, is a separate explicit mechanism.

---

## 6. Interior mutability

### 6.1 The problem and the one primitive

The borrow rules say `&T` means "shared, immutable" and `&mut T` means
"exclusive, mutable". Real programs need shared-and-mutable: counters,
caches, graphs, locks. Interior mutability is the controlled exception.

Design: exactly **one** primitive, `UnsafeCell<T>`, is known to the compiler.
`&UnsafeCell<T>` may be used to obtain a raw pointer to the contents and
mutate through it; the compiler must therefore not assume that data behind a
shared reference is immutable *if* it is inside an `UnsafeCell`, and may
assume immutability (and optimize aggressively: hoisting loads, `noalias`-
style reasoning, read-only placement) everywhere else. Every safe wrapper
below is an ordinary library type built on `UnsafeCell` plus a discipline
(runtime check, atomic hardware operation, or lock) that restores safety.
Direct use of `UnsafeCell` requires `unsafe` and a written invariant
(§6.6). If the compiler's aliasing model has a second exception anywhere,
this design is void — the model slice must state `UnsafeCell` as the sole
exception.

### 6.2 `Cell<T>` — single-thread, copy in/out

- `Cell<T>` where `T: Copy`: `get` copies the value out, `set` copies a new
  value in, `replace`/`take` (for `Default`) swap. No reference into the
  cell is ever handed out, so aliasing is impossible by construction.
- For non-`Copy` `T`, only whole-value `replace`/`take`-style operations
  (which never expose a reference to the interior) are available.
- `Cell<T>` is not `Sync`: it cannot be a `static` (§3.3) and cannot be
  shared between threads. It is `Send` if `T: Send`.
- Cost: zero. `Cell<i64>` is an `i64`; `get`/`set` are a load/store. This is
  a C-parity requirement — no hidden flag, no atomic, no check.

### 6.3 `RefCell<T>` — single-thread, runtime-checked borrowing

- `borrow()` returns a shared guard, `borrow_mut()` an exclusive guard;
  guards dereference to `T` and release on drop. The borrow state is a
  runtime counter/flag inside the cell.
- Violating the rules (mutable borrow while any borrow is live, or shared
  borrow while a mutable borrow is live) is a **panic** (or, in a
  no-panic profile, a defined abort) — never UB, never a data race. The
  panic message names the `RefCell` creation/borrow sites in the user's
  script.
- `try_borrow` / `try_borrow_mut` return a result instead of panicking, for
  code that expects contention (re-entrant callbacks, graph walks).
- `RefCell<T>` is not `Sync`; it is `Send` if `T: Send`. Guards must not be
  `Send` across threads in a way that would let the borrow state be mutated
  concurrently — guard `Send`/`Sync` bounds are part of the type definition
  and are tested negatively (§9.2).
- Cost: one counter increment/decrement and a predictable branch per borrow.
  No allocation.

### 6.4 `Atomic<T>` — lock-free shared mutation

- `Atomic<T>` for integer, `bool`, and pointer-sized types the target
  supports lock-free; construction in a `static` initializer is a const
  operation (`Atomic::new(v)` is a `const fn`), so atomic statics need no
  runtime initialization.
- Operations: `load`, `store`, `swap`, `compare_exchange` (with separate
  success/failure orderings), `fetch_add`/`fetch_sub`/bitwise fetch-ops for
  integers. Each takes an explicit ordering argument (§1.3); there is no
  default ordering that hides the choice, though convenience wrappers in
  user code may fix one.
- Orderings have their standard meanings (the C11/Rust memory model):
  `Relaxed` = atomicity only; `Acquire`/`Release` = one-way fences for
  publication patterns; `AcqRel` = both; `SeqCst` = single total order.
  The memory-model slice owns the formal statement; this slice requires
  that the compiler lower each ordering to correct target instructions
  (on x86-64: plain loads/stores for acquire/release, `lock`-prefixed RMW
  for fetch-ops, `mfence`/`xchg` only where `SeqCst` store requires it)
  and never strengthen/weaken silently.
- Invalid ordering combinations (e.g. `Release` load, `Acquire` store,
  failure ordering stronger than success or `Release`/`AcqRel` failure
  ordering in `compare_exchange`) are compile errors where statically
  known (`E2908`), not runtime UB. (C and Rust leave some of these as UB or
  panics; Pirbaba checks statically because orderings are normally literals.)
- If the target lacks a lock-free instruction for a requested atomic type,
  that `Atomic<T>` is unavailable on the target (compile error naming the
  target limitation) rather than silently falling back to a hidden lock —
  a hidden lock in a signal handler or a `static` initializer context is a
  deadlock trap. A separately-named locked fallback type may exist in the
  library for those who ask for it explicitly.
- `Atomic<T>` is `Sync` (and `Send` if `T: Send`): the canonical mutable
  static.

### 6.5 `Mutex<T>`, `RwLock<T>`, `OnceLock<T>`, `LazyLock<T>`

- `Mutex<T>`: `lock()` returns an exclusive guard (derefs to `T`, unlocks on
  drop). Const-constructible (`Mutex::new(v)` is a `const fn`), so a mutex
  static needs no runtime init. `Mutex<T>: Sync` iff `T: Send`.
- **Poisoning:** proposed *no poisoning* — if a thread panics while holding
  the lock, the lock is released and the next acquirer gets the data as-is.
  Rationale: poisoning (Rust) is widely worked around with `unwrap()` and
  rarely acted on; but silently handing out possibly-inconsistent data is
  also a real hazard. This is an explicit open question for the user (§11);
  whichever way it is decided, the behaviour on panic-while-locked must be
  specified, documented in all three languages, and tested — "unspecified"
  is not an option.
- `RwLock<T>`: shared read guards, exclusive write guard; writer-starvation
  policy of the underlying OS primitive must be documented, not promised
  beyond what the platform gives. Const-constructible like `Mutex`.
- `OnceLock<T>`: starts empty; `get_or_init(f)` runs `f` at most once across
  all threads, concurrent callers block until initialization completes, and
  all callers then observe the same value. If `f` panics, the cell remains
  empty and a later call may retry (specified, tested). `set(v)` fails
  (returning `v`) if already initialized. This is the sanctioned replacement
  for dynamically-initialized globals.
- `LazyLock<T>`: `OnceLock` plus a stored initializer function, dereferenced
  like a value; initialization on first access. Provided because it is the
  ergonomic form users reach for, but it is library sugar over `OnceLock`,
  not a language feature, and its cost (an atomic check per access, usually
  one acquire load) is documented.
- Guards (`MutexGuard`, `RwLockReadGuard`, …) are not `Sync` in ways that
  would permit data races through `&guard`; their `Send` bounds follow the
  underlying data. All such bounds are part of this spec's test matrix.

### 6.6 Safety contract for `UnsafeCell` users

Code that uses `UnsafeCell` directly (i.e. authors of new interior-mutability
wrappers) must uphold, and document at the definition site:

1. No data race: concurrent accesses are synchronized by atomics, locks, or
   a proof that only one thread can access.
2. No aliasing violation: while a `&mut` derived from the cell is live, no
   other reference (shared or mutable) to the same data is used; while a
   `&` is live, the data is not mutated except through another `UnsafeCell`
   discipline that the `&` holder cannot observe inconsistently (the exact
   rule is the aliasing-model slice's to state; wrappers must cite it).
3. Validity: the contents always hold a valid `T` whenever any safe code
   could observe them, including across panics (panic-safety: a wrapper
   whose invariant is temporarily broken must not let user code — including
   `Drop` impls and panic handlers — observe the broken state).
4. The wrapper's `Send`/`Sync` impls are justified in writing next to the
   `unsafe impl`.

The standard wrappers in §6.2–§6.5 are the reference examples and must pass
the same audit. "It works in tests" is not a substitute for the written
invariant.

### 6.7 What interior mutability does not permit

- It does not make `&T` mutable in general: only the `UnsafeCell` interior is
  exempt from immutability assumptions, and only through the wrapper's API.
- It does not permit unsynchronized sharing: `Cell`/`RefCell` remain
  `!Sync` no matter how they are wrapped in safe code.
- It does not permit a `const` to smuggle in shared mutable state (§2.3).
- It does not permit bypassing initialization discipline: a `Mutex` static
  still starts with a const initializer; runtime-filled state goes through
  `OnceLock`/`LazyLock` explicitly.

---

## 7. Deferred: thread-local storage

Thread-locals (`thread_local`, proposed Bangla `সুতোস্থানীয়`, Banglish
`sutosthaniyo`) are **not** in v1 of this slice. They interact with the
threading slice, TLS code generation, and destructor-on-thread-exit
semantics, and none of that exists yet. Until then: per-thread state is
passed explicitly or stored in a `Mutex`/`RwLock` map keyed by thread id.
When designed, a thread-local must state: const vs lazy initialization,
whether destructors run at thread exit, access cost model, and interaction
with `Sync` (a thread-local `Cell` is sound precisely because it is not
shared). Recording the deferral here so the absence is a decision, not an
oversight.

---

## 8. Criteria vs C, Rust, and Go

### 8.1 vs C

| Aspect | C | Pirbaba requirement |
|---|---|---|
| `const` | read-only variable; not a compile-time constant (array sizes, case labels reject it); has an address | true compile-time value; usable in types/patterns; no address identity (§2) |
| `static` | three meanings: internal linkage, static storage duration, array-parameter hint | one meaning: program-lifetime storage; visibility is separate (§3.1) |
| static init | constant initializers only (C), zero-init otherwise | same discipline, plus `OnceLock` for explicit runtime init (§6.5) |
| mutable globals | unrestricted; races are UB, undiagnosed | only via `Atomic`/`Mutex`/…; races in safe code are compile errors (§3.2–3.3) |
| atomics | `<stdatomic.h>`, ordering enum, some invalid uses are UB | explicit orderings, invalid combos are compile errors (§6.4) |
| performance | `.rodata`/`.bss` placement, no init code, lock-free atomics | parity required: same placement, zero init code, same instruction selection; measured (§10) |

Acceptance vs C: a program using consts/statics/atomics in Pirbaba must
compile to code with no runtime initialization sequence, no hidden locks or
flags beyond the wrapper types the programmer wrote, and section placement
matching the equivalent C program. Verified by inspecting generated assembly
and section headers in tests (§9.3), and by benchmark (§10.1) — once a
compiler exists. Not verified today.

### 8.2 vs Rust

Adopted from Rust: const-as-value, static-as-place, const-only static
initializers, `Sync` bound on statics, `UnsafeCell` as sole interior-
mutability primitive, `Cell`/`RefCell`/`Mutex`/`RwLock`/atomics/`OnceLock`
wrapper family, statics never dropped, checked const arithmetic.

Deliberate divergences (each needs user ratification):

1. Interior-mutable types forbidden in `const` (Rust: allowed + lint) — §2.3.
2. `static mut` proposed forbidden entirely (Rust: allowed, unsafe access)
   — §3.2.
3. Invalid atomic orderings are compile errors where statically known
   (Rust: panic/UB depending on operation) — §6.4.
4. Mutex poisoning: proposed absent (Rust: present) — §6.5, open question.
5. Trilingual keywords/types/diagnostics 1:1:1 (Rust: English only) — §1.

Acceptance vs Rust: every safe-Rust program pattern in this slice (const
tables, atomic counters, mutex-protected global state, lazy statics,
`RefCell` graphs) must be expressible in safe Pirbaba with the same or
stronger guarantees and no extra runtime cost; every unsafe-Rust pattern
must require at least as explicit an `unsafe` justification. Checked by
porting a fixed set of pattern programs (§9.3) once the language can run them.

### 8.3 vs Go

| Aspect | Go | Pirbaba requirement |
|---|---|---|
| `const` | typed/untyped compile-time constants, `iota` | typed consts + `const fn` (more expressive); `iota`-style enumeration is the enum slice's business, not a const hack |
| package vars | dynamic initialization, dependency-ordered, runs at startup | no dynamic init; `OnceLock`/`LazyLock` make runtime init explicit and local (§3.1, §6.5) |
| shared mutation | mutexes/atomics by convention; races detected at runtime by `-race`, not prevented | prevented at compile time by `Sync` + interior-mutability types; race detector still welcome as a testing tool, not as the safety story |
| compile speed | fast; const evaluation trivial because consts are simple | CTFE must not destroy compile speed: caching, fuel, no re-evaluation per use site (§10.3) |

Acceptance vs Go: compile time on the benchmark corpus (§10.2) must stay in
Go's league *including* const-heavy files; a const system that makes builds
slow fails the charter even if it is expressive.

---

## 9. Test plan (to be written when implementation starts)

No tests exist yet. The following matrix is the specification of what must
pass before this slice may be called implemented. Compile-fail tests assert
the error code **and** that the diagnostic exists in all three scripts.

### 9.1 Const evaluation

- Positive: literal/arithmetic consts; const referencing const; const in
  array length, repeat expression, match pattern, static initializer;
  `const fn` called in const and at runtime with identical results;
  struct/tuple/array consts; locally-mutable `let` and loops (CTFE-2).
- Negative (each a compile error, correct span, trilingual diagnostic):
  division by zero; overflow (add, mul, neg of min); overshift; out-of-bounds
  index; const cycle (chain reported); non-const operation in const context
  (I/O, static read, FFI); interior-mutable type in `const` (`E2901`);
  `Drop` type in `const`; fuel exhaustion (error, not hang — test with a
  timeout and assert the compiler exits with `E2905`).
- Determinism: same const evaluated on repeated runs and (when cross-
  compilation exists) for a different target width/endianness yields the
  specified value; float consts bit-exact or deferred per §4.6.

### 9.2 Statics and interior mutability

- Positive: immutable static read from multiple threads; atomic counter
  static incremented concurrently to an exact total; mutex static protecting
  a map under contention; `OnceLock` initialized exactly once under a
  thundering herd; `LazyLock` first-access initialization; `Cell`/`RefCell`
  used locally; `RefCell` `try_borrow` returning an error under contention
  instead of panicking.
- Negative: assignment to immutable static; `&mut` to static; `Cell`/
  `RefCell` static rejected (`E2902`); static initializer reading another
  static's value (`E2903`); `static mut` rejected (if §3.2 proposal stands);
  invalid atomic ordering (`E2908`); sending a `RefCell` guard across threads
  where forbidden; `const` with interior mutability (`E2901`).
- Runtime behaviour: `RefCell` double mutable borrow panics with the
  specified message and does not corrupt state; panic while holding a
  `Mutex` behaves as specified in §6.5 (whichever way ratified);
  `OnceLock` initializer panic leaves the cell empty and retry succeeds;
  statics' destructors do not run at exit (observable via a test type that
  would write a file if dropped — file must not appear).
- Address identity: `&STATIC` pointer-equal across calls and threads;
  `&CONST` not guaranteed equal (test asserts only that the program does not
  *depend* on equality — i.e. the spec test is the documentation plus a
  compile-fail test for using `&CONST` where `'static` unique identity is
  required, if the type system can express that).

### 9.3 Code generation and cross-language pattern tests

- Section placement: immutable static in read-only section; zero-initialized
  atomic/mutex static in `.bss`; non-zero in `.data` (inspect with
  `readelf`/`objdump` equivalents in the test harness).
- No initializer code: disassembly of program startup contains no writes to
  static locations before `main`.
- Atomic lowering: `fetch_add` compiles to a `lock`-prefixed instruction on
  x86-64; acquire load / release store compile to plain load/store;
  `SeqCst` store uses the required fence/`xchg`. Asserted on generated
  assembly text.
- `Cell` operations compile to plain load/store with no flag or call.
- Pattern ports: the fixed Rust-pattern set of §8.2 and the equivalent C
  programs of §8.1, compiled and run, outputs equal.

### 9.4 Robustness of the evaluator

- Fuzz const expressions (generated programs) against the runtime evaluator:
  for every generated `const fn` + inputs, const-evaluated result equals
  runtime result, or both fail in the specified way (compile error vs
  runtime panic for the same operation, e.g. overflow in a checked profile).
- Adversarial consts: deeply recursive `const fn`, huge arrays, mutually
  recursive consts, self-referential static addresses — compiler must error
  cleanly within fuel/memory caps, never crash or hang. Fuzzing the
  evaluator's parser-facing surface is part of the compiler fuzz corpus.

### 9.5 Trilingual parity tests

- Every test program in §9.1–9.3 exists in English, Bangla, and Banglish
  spellings (mechanically translated via the keyword table) and produces
  identical results / identical error codes.
- A parity checker script enumerates the keyword/type/diagnostic tables and
  fails if any entry lacks one of its three forms. This checker is a CI gate
  for the whole language, not just this slice; this slice contributes its
  table (§1) to it.

---

## 10. Performance and compile-time criteria

All numbers below are **targets to be measured**, per charter ("no claim
without numbers"). No measurement exists today; the compiler does not exist.

### 10.1 Runtime speed vs C

- Benchmarks: atomic counter contention (1/2/4/8 threads), uncontended and
  contended `Mutex` lock/unlock, `RwLock` read-heavy mix, `Cell`/`RefCell`
  borrow loops, static-table lookup (const-generated table vs C static
  table), `OnceLock`/`LazyLock` steady-state access.
- Method: same algorithm in C (`gcc -O2`, pthreads/`stdatomic`) and Pirbaba;
  report geomean ratio and per-benchmark ratios, machine and versions
  recorded. Charter target: geomean within noise of C (ratio ≈ 1.0);
  any benchmark slower than C by more than a few percent requires either a
  fix or a written explanation of what safety was bought with the difference.
- Zero-cost checks that must hold exactly, not approximately: `Cell` =
  plain load/store; uncontended `Mutex` = one atomic operation (plus OS
  futex only on contention); immutable static access = direct load from
  read-only data; const use = immediate/folded, no load at all where the
  value fits an immediate.

### 10.2 Compile time vs Go

- Corpus includes const-heavy files (large generated tables via `const fn`,
  many statics) alongside ordinary files; measure clean and incremental
  compile time against Go compiling an equivalent program, same machine.
- Const evaluation cost must be reported separately in compiler timing
  output (a `--timings`-style breakdown) so regressions are attributable.

### 10.3 Evaluator efficiency requirements

- Each `const` item evaluated at most once per compilation; results cached
  and shared across use sites and, where the build system supports it,
  across incremental rebuilds keyed by a hash of the const's dependency
  closure.
- A `const fn` called with the same arguments in many const contexts may be
  memoized; memoization must not change semantics (§4.2) and must respect
  fuel accounting (a memoized result still counts as evaluated once).
- Pathological consts fail fast via fuel (§4.3) rather than consuming
  unbounded compile time; the fuel default is tuned so that legitimate
  table generation (thousands of entries) is nowhere near the limit.

---

## 11. Open questions for the user

1. Keyword ratification: `ধ্রুবক`/`dhrubok` for `const`, `স্থির`/`sthir` for
   `static`, and the wrapper-type names in §1.2 — accept, or prefer other
   Bangla words? (These must be decided once, globally, with the other
   slices' tables.)
2. `static mut`: forbidden entirely (proposed), or Rust-style
   allowed-but-unsafe-access?
3. Interior-mutable types in `const`: hard error (proposed) or Rust-style
   allowed-with-lint?
4. `Mutex` poisoning on panic-while-locked: absent (proposed) or
   Rust-style present?
5. Float arithmetic in const evaluation in the bootstrap, or literals-only
   until bit-exactness is guaranteed (§4.6)?
6. Static with non-trivial `Drop`: warning (proposed) or error (§3.5)?
7. Module-level `const` type annotation: always required (proposed), or
   inferred when the initializer's type is obvious?
8. `LazyLock` in the standard library from day one, or `OnceLock` only until
   demand is shown?

## 12. Implementation order (when authorized)

Nothing here is authorized to start by this document; it is the dependency
order for whoever implements the slice, after the bootstrap seed exists.

1. Lexer: three spellings → one token kind for `const`/`static` (+ NFC and
   joiner rules, §1.4); parity table entry.
2. Parser/AST: `const`/`static` items, `const fn`; item-level type
   annotations.
3. Type checker: const-eligible types (§2.3), `Sync` bound on statics
   (§3.3), non-const-operation rejection (§4.1, §5.2).
4. CTFE-0 evaluator with fuel, checked arithmetic, cycle detection, caching.
5. Code generation: section placement (§3.4), relocations for static
   addresses, no-init-code guarantee.
6. `UnsafeCell` in the aliasing model; `Cell`, then `RefCell` in the library.
7. Atomics: type, orderings, lowering, invalid-ordering checks.
8. `Mutex`/`RwLock`/`OnceLock`/`LazyLock` on OS primitives; panic semantics
   per ratified §6.5 decision.
9. CTFE-1, then CTFE-2; fuzz harness (§9.4); benchmark suite (§10) wired
   into the C/Go comparison reports the charter requires.

Each step lands with its §9 tests and its trilingual diagnostics; a step is
not "done" while any of its diagnostics exists in only one or two scripts.

---

## 13. Honest status

- Implemented: **nothing.** No lexer, parser, checker, evaluator, code
  generator, library type, test, or benchmark from this document exists in
  the repo at writing.
- Verified: **nothing.** No C/Rust/Go comparison has been run; §8 and §10 are
  criteria, not results.
- Decided: nothing final. §1 keywords and the §11 questions await the user;
  divergences from Rust (§8.2) are proposals with reasons, not rulings.
- This document's only claim is that it is a complete, internally consistent
  spec for its slice, ready to be ratified, amended, or rejected.
