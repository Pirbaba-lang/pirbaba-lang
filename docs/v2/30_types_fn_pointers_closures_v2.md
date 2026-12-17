# 30 — Function Types, Function Pointers, Closures, and Call Safety (v2)

## 0. Status — honest

**UNIMPLEMENTED.** This document is a specification/design/test plan only.

- The repository at the time of writing contains no compiler, parser,
  type checker, borrow checker, code generator, runtime, or test harness
  for anything specified here.
- No example in this document has been compiled or run. Examples are
  normative illustrations of the intended language, not evidence.
- No performance, safety, or compile-time claim in this document is a
  measured result. Every numeric threshold below is an acceptance target
  to be measured later, per `CHARTER.md` ("no claim without numbers").
- Nothing here is ratified syntax until the user rules on the open
  questions in §14. Where a spelling is proposed rather than settled, it
  is marked **PROPOSED**.

Scope of this slice:

| In scope | Out of scope (other slices) |
|---|---|
| `fn` item types and `fn` pointer types | Async functions / async closures |
| `unsafe fn`, `extern "C" fn`, variadic FFI fns | Generators / coroutines |
| Closure types, capture modes, `move` | Trait definition syntax in general |
| `Fn` / `FnMut` / `FnOnce`-style callable bounds | Macros |
| `dyn Fn…` trait objects for callables | Reflection over functions |
| Call-expression safety rules | Tail-call guarantee (explicitly not promised, §8.6) |
| C ABI callback interop | Other ABIs (`stdcall`, `fastcall`, …) until needed |

Charter constraints that bind this slice:

1. **Trilingual 1:1:1** — every keyword, type name, builtin, and
   diagnostic introduced here must exist in English, Bangla script, and
   Banglish with identical meaning (§3). No subset.
2. **Fast as C** — indirect calls and closure calls must not carry hidden
   per-call cost beyond what C pays for a function pointer (§12.1).
3. **Memory-safe as Rust** — no null function pointers, no calling
   through a forged/dangling pointer, no data race through captured
   state, in safe code (§§6–8).
4. **Compile fast as Go** — closure-heavy code must not make type
   inference or monomorphization super-linear in practice (§12.3).
5. **Assembly-written bootstrap seed; self-hosting endgame** — the design
   must be implementable in the bootstrap subset without a GC, a runtime
   allocator on the call path, or RTTI (§10).

---

## 1. Terminology

- **Function item** — a named function declaration. Each item has a
  unique, zero-sized type that coerces to a function pointer.
- **Function pointer** — a thin (one word) callable value: a code
  address plus a statically known signature. Written `fn(T…) -> R`.
- **Closure** — an anonymous callable value that may capture variables
  from its environment. Each closure expression has a unique,
  unnameable type.
- **Callable** — anything usable in call position: function item,
  function pointer, closure, or a value of a type implementing a
  callable trait.
- **Capture** — a closure's reference to, or ownership of, a variable
  from the enclosing scope.
- **Environment** — the closure's captured state, conceptually a struct
  whose fields are the captures.
- **Coercion site** — a position where the expected type is known
  (argument, return, assignment, array element, …) and an implicit
  conversion may apply.

## 2. Function types

### 2.1 Syntax (PROPOSED spellings)

```text
fn_type    := [ "unsafe" ] [ "extern" string_literal ] "fn"
              "(" [ param_list ] ")" [ "->" type ]
param_list := param { "," param } [ "," "..." ]   (* "..." : extern only *)
param      := type | ident ":" type               (* name is documentary *)
```

Examples:

```pirbaba
fn()                       // no args, returns unit ()
fn(i32) -> i32
fn(i32, i32) -> bool
unsafe fn(*mut u8) -> usize
extern "C" fn(i32) -> i32
extern "C" fn(*const u8, ...) -> i32   // variadic, FFI only
fn(&str) -> !                          // diverging: never returns
```

Rules:

1. A missing return type means `-> ()`.
2. Parameter names in a `fn` *type* are documentation only; they do not
   affect type identity, arity, or calling convention.
3. `...` (variadic) is legal **only** on `extern "C" fn` types, and such
   a value may only be *called* inside `unsafe` (§8.3). Pirbaba-defined
   variadic functions are not in this slice.
4. `!` (never) as a return type marks a diverging function. A call to it
   has type `!`, which coerces to any type.
5. `fn` pointer types are `Copy`, `Clone`, and comparable for equality
   (`==` on code addresses). They are **not** orderable, hashable by
   default, or convertible to/from integers or data pointers in safe
   code.
6. `fn` pointer types are always sized and non-null (§6.1). The
   nullable form is spelled `Option<fn(…) -> …>` and must use the niche
   optimization (same size as the bare pointer).

### 2.2 Function items vs. function pointers

```pirbaba
fn add_one(x: i32) -> i32 { x + 1 }

let item = add_one;                 // type: fn-item type of add_one (unique, ZST)
let ptr: fn(i32) -> i32 = add_one;  // coercion: item -> pointer
let also = add_one as fn(i32) -> i32;
```

- A function item type is zero-sized and unnameable in source; it exists
  so generic code can monomorphize on a specific function with no
  indirect call and no storage.
- Item → pointer coercion happens at coercion sites and via `as`.
  There is no pointer → item conversion.
- A generic parameter `F: Fn(i32) -> i32` accepts items, pointers, and
  closures uniformly; the compiler monomorphizes per concrete `F`.

### 2.3 Higher-ranked signatures

A function pointer may quantify over lifetimes:

```pirbaba
fn apply<F>(f: F, s: &str) -> usize
where F: for<'a> Fn(&'a str) -> usize
{ f(s) }
```

- `for<'a> fn(&'a T) -> &'a U` is a distinct type from any single-lifetime
  instantiation; a value of the former coerces to the latter, never the
  reverse.
- Lifetime elision in `fn` types follows the same rules as in function
  declarations (each input lifetime distinct; output tied to the single
  input lifetime or `&self`-equivalent position). Ambiguous elision is a
  compile error with a diagnostic naming the candidate lifetimes, not a
  silent guess.
- Higher-ranked *type* quantification (`for<T> fn(T) -> T`) is **not** in
  this slice; generic functions are items, not first-class polymorphic
  values. Passing a generic function where a pointer is expected requires
  explicit instantiation (turbofish) at the coercion site.

### 2.4 Safety and ABI qualifiers are part of the type

| Type | Callable from safe code? | Coerces to |
|---|---|---|
| `fn(…) -> R` | yes | `unsafe fn(…) -> R` |
| `unsafe fn(…) -> R` | **no** — requires `unsafe` block | — (never to safe `fn`) |
| `extern "C" fn(…) -> R` | yes, if declared safe | `unsafe extern "C" fn…` |
| `unsafe extern "C" fn(…) -> R` | **no** | — |

- Dropping `unsafe` is never an implicit conversion. This is the core
  rule that keeps "safe fn pointer" a meaningful guarantee: **calling a
  safe `fn` pointer can never, by itself, cause undefined behaviour.**
- `extern "C"` fixes the calling convention to the platform C ABI and
  makes the type usable across the FFI boundary (§9). The default
  Pirbaba ABI is unspecified and may change between compiler versions;
  it must never be relied on across separately compiled artifacts that
  were not built by the same compiler version.
- A Pirbaba function may be *declared* `extern "C"` to be callable from
  C; its type is then `extern "C" fn…` and it coerces only within the
  `extern "C"` family.

## 3. Trilingual surface (PROPOSED — needs user ruling)

Per charter rule 1, every keyword below needs three equal spellings.
Transliteration is proposed for technical terms (as with existing
Bangla programming vocabulary) so the three forms cannot drift apart
semantically; native-word alternatives are the user's call (§14).

| Concept | English | Bangla script (PROPOSED) | Banglish (PROPOSED) |
|---|---|---|---|
| function | `fn` | `ফাংশন` | `fangshan` |
| closure | `closure` (if a keyword is used at all, §5.1) | `ক্লোজার` | `klojar` |
| move capture | `move` | `মুভ` | `muv` |
| unsafe | `unsafe` | `আনসেফ` | `ansef` |
| extern | `extern` | `এক্সটার্ন` | `ekstarn` |
| callable (shared) | `Fn` | `কলযোগ্য` | `koljoggo` |
| callable (mutable) | `FnMut` | `কলযোগ্যমিউট` | `koljoggomiut` |
| callable (once) | `FnOnce` | `কলযোগ্যএকবার` | `koljoggoekbar` |
| dynamic dispatch | `dyn` | `ডাইন` | `dain` |

Requirements regardless of final spellings:

- The three forms are aliases at the lexer level: identical AST,
  identical diagnostics modulo language, freely mixable in one file.
- Diagnostics in this slice (§11) must be emitted in the language the
  user selected, with the same error code in all three.
- A test must exist that compiles the same program written in each of
  the three forms and in a mixed form, and checks identical behaviour
  (§12.4). Until that test passes, trilingual parity for this slice is
  **not** claimed.

## 4. Callable traits: `Fn`, `FnMut`, `FnOnce`

Closures (and function items/pointers) implement up to three callable
traits, distinguished by how they use their environment:

| Trait | Receiver | Meaning | Implements |
|---|---|---|---|
| `Fn(Args) -> R` | `&self` | Callable through a shared reference; may be called many times, possibly concurrently if `Sync`. | — |
| `FnMut(Args) -> R` | `&mut self` | Callable many times, but needs exclusive access (mutates captures). | supertrait of `Fn` |
| `FnOnce(Args) -> R` | `self` | Callable at least once; may consume captures. | supertrait of `FnMut` |

Rules:

1. Every `Fn` is an `FnMut`; every `FnMut` is an `FnOnce`. A bound
   `F: FnOnce(…) -> R` accepts all three kinds; `F: Fn(…) -> R` accepts
   only shared-callable values.
2. Function items and function pointers implement all three.
3. A closure implements the *strongest* trait its body permits:
   - body only reads captures (or captures nothing) → `Fn`;
   - body mutates a capture → `FnMut` (not `Fn`);
   - body moves a non-`Copy` capture out of the environment → `FnOnce`
     only.
4. The trait is inferred from the body; the programmer cannot annotate a
   closure to claim a stronger trait than its body allows, and claiming
   a weaker one is done by coercion/bound, not annotation.
5. Sugar `Fn(i32) -> i32` in bound position desugars to the trait with an
   argument tuple; parenthesized sugar is the only stable spelling in
   this slice.
6. User types implementing these traits manually: **deferred**. In this
   slice only closures, items, and pointers are callable. (Rust still
   gates manual `Fn` impls; matching that conservatism costs nothing
   now and keeps the door open.)
7. `dyn Fn(…) -> R`, `dyn FnMut…`, `dyn FnOnce…` are the type-erased
   forms (§7). `dyn FnOnce` call consumes the box/owner; calling a
   `dyn FnOnce` through a shared reference is a compile error.

## 5. Closures

### 5.1 Syntax (PROPOSED)

```pirbaba
let add = |a, b| a + b;
let add_typed = |a: i32, b: i32| -> i32 { a + b };
let no_args = || 42;
let by_value = move |x| x + owned_value;
```

- Parameter and return types are inferred from context when possible;
  annotations are always allowed and, when present, are checked against
  the inferred/contextual types rather than overriding them silently.
- A closure with no contextual type and unannotated parameters that
  cannot be inferred is a compile error asking for annotation — the
  compiler must not default integers/floats through a closure boundary
  in a way that changes meaning.
- Alternative keyword form (`closure(x) { … }`) is an open question
  (§14); whichever form wins, the other is not also kept — one syntax,
  three languages.

### 5.2 Capture modes

For each variable from the enclosing scope that the closure body uses,
the compiler picks the least demanding capture that satisfies the body:

1. **By shared reference** (`&T`) — body only reads.
2. **By mutable reference** (`&mut T`) — body mutates, or needs `&mut`
   methods.
3. **By copy** — type is `Copy` and capture by value is required or
   cheaper-and-equivalent; copying must not change observable behaviour.
4. **By move** — body moves the value out, the variable is used after
   the closure escapes its scope, or `move` is written explicitly.

Precise rules:

- **Disjoint capture:** capturing `point.x` does not capture all of
  `point`. `let c = || point.x;` borrows only the `x` field, so
  `point.y` remains usable/mutable while `c` lives. Capture granularity
  is per-field-path, as in Rust 2021+.
- **`move` forces by-value capture of everything used**, including
  `Copy` types (copied) and references (the reference itself is moved;
  `move` does not clone the referent).
- Capturing a variable that was itself captured by an enclosing closure
  re-captures through the outer environment with the same mode rules;
  nested closures must not silently upgrade a shared capture to mutable.
- A closure that captures nothing is a zero-sized type and coerces to a
  plain `fn` pointer (§6.2). A closure that captures anything does not,
  ever, in safe or unsafe code — there is no environment to pass.
- `Copy`/`Clone` for closures: a closure is `Copy` iff all its captures
  are `Copy` and it is `Fn` (not merely `FnMut`/`FnOnce`); `Clone` iff
  all captures are `Clone`, cloning the environment field-wise. A
  `FnMut` closure is never `Copy` (two copies would alias mutable
  state).

### 5.3 Lifetimes of captures

- A closure capturing by reference has a lifetime bounded by the shortest
  captured borrow. It cannot escape that bound: returning it, storing it
  in a longer-lived structure, or sending it to a thread that may
  outlive the borrow are all compile errors.
- `move` closures that capture only owned/`'static` data are `'static`
  and may be sent across threads if their captures are `Send`.
- `Send`/`Sync` for closures are derived from captures exactly as for a
  struct with the same fields: `Fn` closure is `Sync` iff all captures
  are `Sync`; any closure is `Send` iff all captures are `Send`. There
  is no special-casing that makes a closure thread-safe when its
  environment is not.
- Escaping-closure inference: when a closure is returned as
  `impl Fn(…) -> R`, captured lifetimes are part of the opaque type;
  the signature must declare them (`impl Fn(…) -> R + 'a`) or the
  closure must be `'static`. Silent lifetime capture that surprises the
  caller is a diagnostic, not a feature.

### 5.4 Recursion and self-reference

- A closure cannot refer to itself by name (its binding is not in scope
  inside its own body). Recursive callables are written as named `fn`
  items, or via an explicit indirection (`Rc<dyn Fn…>` / arena index)
  in library code. The compiler diagnostic for self-reference must say
  this and suggest the named-`fn` form.
- Mutual recursion through closures stored in variables is likewise not
  directly expressible; named functions are the supported path.

## 6. Function-pointer safety

### 6.1 Non-null, always valid

- A value of type `fn(…) -> R` is **never null** and always points at a
  real function with exactly that signature and ABI. There is no null
  literal, no default value, and no safe way to fabricate one.
- The only ways to obtain a function pointer in safe code: coercion from
  a function item, coercion from a non-capturing closure, copying an
  existing pointer, or receiving one from safe code that did one of
  these.
- `Option<fn(…) -> R>` is the nullable form; `None` is represented by
  the null address (niche), and calling requires unwrapping, so the
  null check is explicit in source and free in codegen.

### 6.2 Non-capturing closure coercion

```pirbaba
let p: fn(i32) -> i32 = |x| x + 1;        // OK: captures nothing
let n = 1;
let q: fn(i32) -> i32 = |x| x + n;        // ERROR: captures n
```

The error must name the captured variable(s) and suggest `dyn Fn` or a
generic bound instead.

### 6.3 Forging pointers is `unsafe`, and still constrained

- Transmuting between function-pointer types, or between a function
  pointer and an integer/data pointer, is only possible inside `unsafe`
  (via the general transmute/intrinsic mechanism of the unsafe slice),
  and the *caller* then owns the proof that the target is a valid
  function of the claimed signature and ABI. Calling a forged pointer
  whose target does not match is undefined behaviour attributable to the
  `unsafe` block, exactly as in Rust.
- Even in `unsafe`, the language provides no operation that *creates* a
  callable from arbitrary bytes. JIT-generated code becomes callable
  only through a future, explicitly-designed API (out of scope); until
  then, "cast bytes to fn pointer and call" is UB, full stop.
- Function pointers into dynamically unloaded code: if a future
  `dlopen`-style API exists, it must tie pointer validity to the library
  handle's lifetime (or mark the pointers `unsafe fn` with documented
  validity obligations). A safe `fn` pointer must never dangle. This
  slice defines no dynamic-loading API; the constraint is recorded so
  that slice cannot violate it later.

### 6.4 Equality and identity

- `==` on function pointers compares code addresses. The compiler may
  merge identical functions (ICF) or duplicate a function across codegen
  units, so equality results are **unspecified** beyond: a pointer
  equals itself, and distinct *live* pointers obtained from the same
  item in the same program compare equal. Programs must not use fn
  pointer equality for correctness-critical dispatch. (Same stance as
  Rust; C leaves even more unspecified.)

## 7. Type-erased callables: `dyn Fn…`

```pirbaba
let callbacks: Vec<Box<dyn Fn(i32) -> i32>> = vec![
    Box::new(|x| x + 1),
    Box::new(move |x| x + n),
];
```

- `dyn Fn(…) -> R` is a fat pointer: (data pointer to environment,
  vtable pointer). The vtable contains the call shim, drop glue, size,
  and alignment of the environment.
- `dyn FnMut` requires `&mut` to call; `dyn FnOnce` call consumes the
  owning box. These are enforced by the receiver types, not by runtime
  checks.
- `Box<dyn Fn…>` allocation is explicit (`Box::new`). There is no
  implicit boxing of closures, and no GC. Stack-allocated `&dyn Fn…`
  borrows the environment in place.
- `dyn Fn… + Send`, `+ Sync`, `+ 'a` compose as usual for trait
  objects; the auto-traits are not implied by `dyn Fn` alone.
- Object safety: the callable traits are object-safe by construction in
  this slice (fixed argument tuple, fixed return). No other method may
  be added to them without re-checking object safety.

## 8. Call safety

### 8.1 Ordinary calls

A call expression `callee(args…)` is checked as follows:

1. `callee` must have a callable type (§4) with matching arity. Arity
   mismatch is a compile error showing expected vs. given counts.
2. Each argument is checked against the parameter type; coercions at
   argument position are the ordinary coercion-site coercions (item →
   pointer, non-capturing closure → pointer, unsizing to `dyn`, …).
   No implicit numeric conversions.
3. **Argument evaluation order is left-to-right, specified.** (C leaves
   it unspecified; Pirbaba does not.) Side effects in arguments happen
   in source order, and the callee expression is evaluated before all
   arguments.
4. Arguments are moved/copied per their types; a moved-from variable
   used in a later argument is a compile error (borrow/move checker,
   not a runtime trap).
5. The result type is the declared return type; `!`-returning calls
   diverge and the code after them is unreachable (warned, not error).

### 8.2 Calling through references and trait objects

- Calling an `Fn` through `&F`, an `FnMut` through `&mut F`, and an
  `FnOnce` by value are the primitive forms; auto-ref/auto-deref at the
  call site inserts the receiver adjustment and nothing else. It must
  never silently clone an environment or box a closure to make a call
  type-check.
- Calling a `FnMut` closure while a borrow of one of its captures is
  outstanding is a compile error (the closure holds `&mut` capture;
  the borrow checker already forbids the overlap). Re-entrancy through
  shared state (`RefCell`-style) is a runtime-checked library concern,
  not a language hole: it may panic, it may not cause UB.

### 8.3 `unsafe` calls

- Calling an `unsafe fn` (item or pointer) requires an enclosing
  `unsafe` block/function. The diagnostic names the callee and, when
  known, its documented safety obligations.
- Variadic `extern "C"` calls are always `unsafe`, and additionally:
  arguments undergo C default promotions at the boundary only where the
  C ABI requires them, and passing a non-FFI-safe type (e.g. a Pirbaba
  `String`, a closure, a `dyn` fat pointer) is a compile error even in
  `unsafe`.
- `unsafe` does not relax arity, argument types, or capture rules. It
  relaxes exactly: calling `unsafe fn`, dereferencing raw pointers, and
  the other operations enumerated by the unsafe slice.

### 8.4 Panics, unwinding, and the C boundary

- A Pirbaba function may panic (per the panic slice). Unwinding through
  Pirbaba frames runs destructors of live values, including closure
  environments, exactly once.
- Unwinding **across an `extern "C"` boundary is forbidden**: a panic
  reaching an `extern "C"` Pirbaba function that was called from C, or
  escaping into a C caller through a callback, aborts the process
  (after running Pirbaba-side cleanup that does not cross the boundary).
  It never unwinds into C frames. (Matches Rust's `extern "C"` abort
  behaviour; C has no unwinding to interoperate with.)
- `extern "C-unwind"`-style opt-in is **not** in this slice. If added
  later it must be a distinct ABI string with its own safety rules.

### 8.5 Stack and recursion

- Recursion depth is bounded by the stack; overflow is a controlled
  abort with a diagnostic message, not silent memory corruption. A
  guard page (or equivalent) is required on every supported target;
  targets without one must document the limitation before shipping.
- Closures do not get their own stack. A closure call is an ordinary
  call frame; deep recursion through `dyn Fn` is bounded the same way.

### 8.6 No tail-call guarantee

Tail calls may be optimized when the compiler can prove it safe, but
programs must not rely on unbounded tail recursion. This is stated
explicitly so nobody builds a trampoline-free interpreter on an
assumption the language does not make. (Same stance as Rust and C; Go
also does not guarantee it.)

## 9. C interop (callbacks)

The motivating FFI pattern — passing a Pirbaba callable to C — splits
into two cases:

```pirbaba
// Case 1: no captures — a plain extern "C" fn pointer.
extern "C" fn cmp(a: *const i32, b: *const i32) -> i32 { /* … */ }
unsafe { libc_qsort(base, n, size, cmp) }

// Case 2: captures — trampoline + context pointer, library pattern.
let ctx = &mut state;
unsafe { register_callback(trampoline::<typeof(ctx)>, ctx as *mut _) }
```

Rules:

1. Only `extern "C" fn` pointers (case 1) cross to C as bare code
   pointers. A capturing closure **never** coerces to a C function
   pointer; the compiler error must explain the trampoline pattern.
2. The trampoline pattern (generic `extern "C"` shim taking a
   `*mut c_void` context, casting back to the closure type, calling it)
   must be expressible in safe-plus-minimal-`unsafe` library code; the
   standard library should provide it as a documented helper rather
   than every user hand-rolling the cast. The `unsafe` obligation is:
   context pointer valid and unaliased for the callback's lifetime, per
   the C API's contract.
3. A callback that C may invoke from another thread requires the closure
   to be `Send` (and `Sync` if concurrent invocation is possible); the
   helper's bounds must encode this so misuse is a compile error, not a
   data race.
4. Callback lifetime: unregistering / freeing the context while C may
   still call is the `unsafe` caller's obligation, documented on the
   helper. Safe wrappers around specific C APIs own this proof.

## 10. Implementation design (for the bootstrap, when built)

Recorded now so the spec is implementable in assembly-seed bootstrap
without a runtime:

- **Representation.** `fn` pointer: one word, code address.
  `Option<fn…>`: same word, null = `None`. Closure: struct of captures
  (layout unspecified, field order = capture discovery order is fine for
  the bootstrap). `dyn Fn…`: two words (data, vtable). No headers, no
  refcounts, no GC metadata on any callable value.
- **Calling.** Direct call for items; indirect call through the pointer
  for `fn` values; closure call = direct call to the closure's code with
  a hidden environment pointer argument (`&env` / `&mut env` / `env` by
  value for `FnOnce`, per trait). `dyn` call = load shim from vtable,
  indirect call with data pointer. The hidden environment argument uses
  the same register/stack slot discipline as an explicit first parameter
  of the corresponding reference type, so `extern "C"` trampolines and
  Pirbaba calls share codegen paths.
- **Monomorphization.** Generic `F: Fn…` instantiates per concrete
  closure/item type, enabling inlining of small closures into loops
  (the `sort_by(|a, b| …)` pattern must not pay an indirect call per
  comparison when the closure is statically known — §12.1 tests this).
  Code-size growth is the accepted cost, as in Rust/C++ templates; the
  bootstrap may cap instantiation depth with a clear diagnostic rather
  than exponential blowup.
- **Inference.** Closure parameter types are inferred from the expected
  callable signature at the coercion/bound site (bidirectional checking:
  expected type flows in, body is checked against it). Unconstrained
  closures fall back to annotation requirement (§5.1) instead of
  whole-program inference — this is the main compile-time guardrail
  (§12.3).
- **Borrow checking.** Captures are desugared to an anonymous struct
  literal + a function item taking it as receiver, early in compilation,
  so the ordinary borrow checker handles capture conflicts, disjoint
  field capture, and escaping with no closure-specific checker logic
  beyond capture-mode selection (§5.2).
- **Bootstrap subset.** The assembly seed needs only: function items,
  `fn` pointers, non-capturing closures (→ pointers), and `move`
  closures with by-value captures passed generically. `dyn Fn`, precise
  disjoint capture, and higher-ranked bounds may land after
  self-hosting begins, in that order, each behind its own acceptance
  tests. This ordering is a proposal for the roadmap, not a claim about
  what exists.

## 11. Diagnostics

Every error in this slice gets a stable code, identical across the three
languages, with the message localized. Minimum set:

| Code | Condition | Must include |
|---|---|---|
| `PB-FN-001` | Arity mismatch at call | expected count, given count, callee signature |
| `PB-FN-002` | Capturing closure coerced to `fn` pointer | captured variable names, `dyn Fn`/generic suggestion |
| `PB-FN-003` | `unsafe fn` called from safe code | callee name/signature, safety obligations if known |
| `PB-FN-004` | `unsafe fn` coerced to safe `fn` | explanation that `unsafe` cannot be dropped |
| `PB-FN-005` | Closure escapes captured borrow lifetime | capture name, borrow origin, escape site |
| `PB-FN-006` | `FnMut` called through shared reference | which capture mutation requires `&mut` |
| `PB-FN-007` | `FnOnce` called more than once / after move | first-call site |
| `PB-FN-008` | Closure self-reference | named-`fn` suggestion (§5.4) |
| `PB-FN-009` | Non-FFI-safe type in `extern "C"` signature/call | offending type, FFI-safe alternative if any |
| `PB-FN-010` | Uninferrable closure parameter types | which parameter, annotation example |
| `PB-FN-011` | Variadic marker on non-`extern` fn | rule citation (§2.1.3) |
| `PB-FN-012` | Capturing closure passed where C callback expected | trampoline-pattern explanation (§9) |

Diagnostic quality bar: each of these is snapshot-tested in all three
languages (§12.4); a diagnostic that only says "type mismatch" for any
row above fails acceptance.

## 12. Test and acceptance plan

Nothing in this section has been run. It defines what "done" means for
this slice, against the charter's three reference points.

### 12.1 Performance vs. C (gcc -O2)

Benchmarks (each: Pirbaba vs. equivalent C, same machine, same inputs,
median of ≥ 30 runs, geomean reported, raw numbers published with the
result — no claim without numbers):

| # | Benchmark | What it proves | Target |
|---|---|---|---|
| C1 | Direct call in a tight loop (small leaf fn) | Inlining parity | within 5% of C |
| C2 | Indirect call through `fn` pointer array (interpreter dispatch) | Pointer call cost | within 5% of C |
| C3 | `sort` with statically-known closure comparator vs. C `qsort` + callback | Monomorphized closure beats/matches C callback | no slower than C; expected faster |
| C4 | `sort` with `dyn Fn` comparator vs. C `qsort` + callback | Type-erased call cost ≈ C callback cost | within 10% of C |
| C5 | Closure capturing 1/4/16 values, called in loop | Environment access cost | within 5% of equivalent C struct+fn-pointer |
| C6 | `Option<fn…>` dispatch with null check vs. C nullable pointer | Niche optimization is real | within 5% of C; size asserted = 1 word |
| C7 | Callback into C library and back (trampoline, §9) | FFI callback overhead | within 10% of C-to-C callback |

Failure of any target is reported as a failure with numbers, not
rounded into a pass. Geomean across C1–C7 must be ≤ 1.05× C for the
slice to be called "fast as C" in any release note.

### 12.2 Safety vs. Rust

Differential/negative test corpus: programs that Rust rejects (or that
are UB in C) must be rejected by Pirbaba in safe code. Minimum corpus,
each as a compile-fail test with expected diagnostic code (§11):

1. Null function pointer call (C: UB) — unrepresentable; `Option` must
   be unwrapped.
2. Calling `unsafe fn` pointer from safe code (`PB-FN-003`).
3. Coercing `unsafe fn` → `fn` (`PB-FN-004`).
4. Capturing closure → `fn` pointer (`PB-FN-002`).
5. Closure outliving a captured borrow (`PB-FN-005`), including the
   return-closure and store-in-struct variants.
6. Mutating a capture through an `Fn` (shared) closure; calling `FnMut`
   through `&` (`PB-FN-006`).
7. Calling an `FnOnce` closure twice; using a moved capture after the
   call (`PB-FN-007`).
8. Data race via closure: sending a non-`Send` capture to another
   thread; sharing an `FnMut` closure across threads.
9. Aliasing violation: `&mut` capture live while the original variable
   is read/written outside the closure.
10. Forged pointer via integer cast in safe code — no such operation
    exists; test asserts the cast is rejected.
11. Panic escaping through an `extern "C"` callback — runtime test:
    process aborts with the specified message, does not unwind into C,
    destructors on the Pirbaba side ran exactly once.
12. Stack overflow via unbounded recursion through a `dyn Fn` — runtime
    test: controlled abort, no segfault-as-UB, no corrupted state.

Positive corpus (must compile and run correctly): every example in this
document, plus disjoint-field capture (§5.2), nested closures,
higher-ranked `for<'a>` bounds, `move` closure sent to a thread,
trampoline callback into a real C library function (e.g. `qsort` with
captured context), and closure `Copy`/`Clone` derivation cases.

Where a Rust equivalent exists, the test file records the Rust verdict
(accept/reject) alongside Pirbaba's; any divergence must be either fixed
or documented as an intentional language difference with a reason.
Silent divergence fails acceptance.

### 12.3 Compile time vs. Go

- Corpus: a generated closure-heavy program (≥ 10k lines, closures in
  generic and `dyn` positions, nested closures depth ≥ 3) and the
  positive corpus of §12.2 scaled ×100.
- Measure wall-clock clean-build time, Pirbaba vs. `go build` on the
  equivalent Go program (Go closures ≈ `func` values) and vs. `rustc`
  on the equivalent Rust program, same machine, median of ≥ 10 runs.
- Target: Pirbaba clean build ≤ 1.5× Go on this corpus. (Monomorphization
  makes beating Go outright unlikely; the charter says "compile fast as
  Go", so the honest bar is: within the stated factor, measured, with
  the gap explained if missed.) Incremental/single-file rebuild target:
  ≤ 1.0× Go, since no whole-program inference is permitted by §10.
- Inference blowup guard: a pathological nested-closure test must
  either compile within 10× the linear extrapolation or fail with
  `PB-FN-010`-style guidance — never hang. Compile-time timeouts in CI
  enforce this.

### 12.4 Trilingual parity tests

- The full positive corpus compiled in English, Bangla script, Banglish,
  and one mixed-language file; identical program output required.
- Every diagnostic in §11 snapshot-tested in all three languages; same
  error code, same spans, localized message.
- Keyword alias test: each row of the §3 table used in each language in
  an otherwise identical program.

### 12.5 Acceptance checklist for this slice

The slice is done when **all** of the following are true and evidenced:

- [ ] Parser, type checker, borrow checker, and codegen implement
      §§2, 4–9 (bootstrap subset per §10 first, rest in stated order).
- [ ] Positive corpus (§12.2) compiles and passes on the CI matrix.
- [ ] Negative corpus (§12.2) rejected with the specified codes.
- [ ] Diagnostics (§11) snapshot-tested in three languages.
- [ ] C benchmarks (§12.1) run; numbers published; geomean ≤ 1.05× or
      the shortfall is reported as an open defect, not waived silently.
- [ ] Compile-time comparison (§12.3) run and published.
- [ ] Trilingual parity tests (§12.4) pass.
- [ ] `qsort`-with-context FFI test (§9) passes against the system libc.
- [ ] User has ruled on §14 open questions, or the defaults chosen are
      recorded as provisional in the release notes.

Until every box is checked, the correct status line for this slice is
the one at the top of this document: **UNIMPLEMENTED** (or, later,
"partially implemented: <exactly what>").

## 13. Worked examples (normative, uncompiled)

```pirbaba
// Higher-order function, generic over the callable kind.
fn map_in_place<F>(xs: &mut [i32], mut f: F)
where F: FnMut(i32) -> i32
{
    for x in xs { *x = f(*x); }
}

fn main() {
    let mut xs = [1, 2, 3];

    // FnMut: mutates its capture.
    let mut calls = 0;
    map_in_place(&mut xs, |x| { calls += 1; x * 10 });
    assert_eq!(calls, 3);

    // FnOnce: consumes its capture.
    let owned = String::from("done");
    let finish = move || owned.len();
    assert_eq!(finish(), 4);
    // finish();  // ERROR PB-FN-007: already consumed

    // Function pointer table (interpreter dispatch shape).
    type Op = fn(i32, i32) -> i32;
    let ops: [Op; 2] = [|a, b| a + b, |a, b| a - b];
    assert_eq!(ops[0](2, 3), 5);

    // Nullable callback: explicit, niche-optimized.
    let on_event: Option<fn(i32)> = None;
    if let Some(cb) = on_event { cb(1); }
}
```

```pirbaba
// Returning a closure: captures are owned, so it is 'static.
fn make_adder(n: i32) -> impl Fn(i32) -> i32 {
    move |x| x + n
}

// Returning a borrowing closure: lifetime is declared, not hidden.
fn first_of<'a>(xs: &'a [i32]) -> impl Fn() -> i32 + 'a {
    move || xs[0]
}
```

## 14. Open questions for the user

1. **Closure syntax:** `|x| expr` (Rust-style, proposed above) vs.
   keyword form `closure(x) { … }` vs. something Bangla-first. One
   syntax, three languages — which shape?
2. **Trilingual spellings:** transliteration (§3 table) vs. native
   Bangla words for `fn`/`move`/`unsafe`? The table is a proposal, not
   a decision.
3. **Callable trait names:** `Fn`/`FnMut`/`FnOnce` (Rust-familiar) vs.
   descriptive names (`Callable`/`CallableMut`/`CallableOnce`) with
   their own trilingual forms?
4. **`dyn` keyword:** keep `dyn Fn…`, or a different marker for
   type-erased callables?
5. **Bootstrap order:** is the §10 subset (items, pointers,
   non-capturing + `move` closures first; `dyn`/disjoint-capture/HRTB
   later) the right sequencing for the assembly seed?
6. **Panic policy interaction:** abort-on-panic-across-C (§8.4) assumes
   unwinding exists. If the panic slice chooses abort-everywhere for
   the bootstrap, §8.4 simplifies — confirm which panic model this
   slice should assume.

## 15. References (design lineage, not dependencies)

- Rust Reference: function pointer types, closure types, `Fn` traits,
  capture disjointness (2021 edition), `extern "C"` panic behaviour.
- C11 standard: function pointer conversion rules, unspecified argument
  evaluation order (explicitly *not* adopted, §8.1.3), variadic calls.
- Go spec: function values and closures (compile-time and ergonomics
  reference point; GC'd environment explicitly *not* adopted).
