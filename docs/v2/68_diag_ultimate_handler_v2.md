# 68 — Ultimate Error Handler Design v2: `Result` / `?`, Panic Catch Boundary, Error Context Chains

> Worker 68/100, Pirbaba RESTART v2. Slice: ultimate error handler design only.
> Status: **DESIGN / SPEC ONLY — HONESTLY UNIMPLEMENTED.** No compiler, runtime,
> stdlib, parser, codegen, or test code for this slice exists in this repo as of
> this document. Nothing below is wired, measured, or CI/local-verified.
> Do not count this document as a feature, a gate closure, or roadmap progress.

## 0. Scope and non-goals

In scope (design):

1. `Result<T, E>` and the `?` propagation operator — semantics, typing, lowering.
2. Panic model and a single, explicit *catch boundary* (unwinding vs. abort).
3. Error context chains (cause chains + contextual annotation) — data model,
   formatting, and cost.
4. How the three interact (e.g. `?` inside a catch boundary; panic payload
   carrying a `Result`-error; context added during propagation).
5. Trilingual surface parity (English / Bangla script / Roman Bangla) for every
   keyword, diagnostic, and std name introduced here.
6. Acceptance tests and C / Rust / Go comparison criteria.

Out of scope (explicit non-goals for this slice):

- Exceptions as a general control-flow mechanism (no `throw`/`try`/`catch` for
  ordinary errors). Panic-catch is a *boundary*, not a second error channel.
- Async error propagation, `async fn` cancellation, structured concurrency.
- Backtrace symbolization quality, DWARF/`.eh_frame` generation details beyond
  what the boundary requires.
- Any claim of implementation. See §11 for the honest gap list.

Design stance in one line: **errors are values (`Result` + `?`); panics are
bugs, caught only at declared boundaries; context is data attached while an
error travels, never a string formatted eagerly on the hot path.**

## 1. `Result<T, E>` and `?`

### 1.1 Type definition

```pirbaba
// Core, compiler-known. Not a user-redefinable alias.
enum Result<T, E> {
    Ok(T),
    Err(E),
}

enum Option<T> { Some(T), None }   // companion; ? also applies (see 1.4)
```

- `Result` is a plain sum type: layout is tag + payload union, niche-optimized
  where provably safe (e.g. `Result<NonNull<T>, E>`, `Result<T, NonZeroU32>`).
  Niche optimization is an optimization, never observable semantics.
- `#[must_use]` by default: discarding a `Result` is a compile-time warning,
  escalable to error per crate/package. Rationale: silent error loss is the
  single most common failure mode of C-style return codes and Go-style
  ignored `error` values.
- No implicit conversion `T -> Result<T, E>` or `E -> Result<T, E>` outside
  `?` desugaring and explicit `Ok(..)` / `Err(..)` construction.

### 1.2 The `?` operator — desugaring

For `expr?` where `expr : Result<T, E1>` inside a function returning
`Result<U, E2>`:

```pirbaba
match expr {
    Ok(v)  => v,
    Err(e) => return Err(From::from(e)),   // E1 -> E2, see 1.3
}
```

Rules:

| # | Rule |
|---|------|
| R1 | `?` is an expression; its type is `T`. It may appear anywhere a `T` may, subject to R4. |
| R2 | Early return runs destructors / `defer`-style cleanup for all live locals in reverse declaration order, exactly as a normal `return` does. No cleanup is skipped, none runs twice. |
| R3 | `?` does not catch panics. A panic inside `expr` propagates as a panic (§2), it is never silently converted to `Err`. |
| R4 | `?` is only legal where the enclosing return type is `Result<_, _>`, `Option<_>`, or a type implementing the (sealed, compiler-known) `Try` protocol. Otherwise: compile error naming the enclosing return type. |
| R5 | Evaluation order: `expr` evaluates exactly once. Temporaries in `expr` live until the end of the enclosing statement on the `Ok` path, and are dropped before the early return on the `Err` path. |
| R6 | `?` in `main` / entry point: allowed iff entry returns `Result<(), E: Termination>`; the runtime prints the error chain (§3.4) and exits non-zero. No silent `0` exit on `Err`. |

### 1.3 Error conversion on `?` (`From`)

- Conversion is `From<E1> for E2`, resolved statically. Identity conversion
  (`E1 == E2`) needs no impl.
- No blanket `From<E> for Box<dyn Error>` magic unless the target type is
  explicitly that box type; the conversion must be visible in the signature.
- Ambiguous or missing `From` is a compile error that lists: source error
  type, target error type, and the nearest candidate impls. It must never
  fall back to stringifying the error.
- Context annotation composes with conversion: `.context(..)?` (§3.3) wraps
  first, then converts; ordering is specified so chains read outermost-first.

### 1.4 `Option` and cross-propagation

- `Option<T>?` inside `Option<U>`-returning fn: `None` early-returns `None`.
- `Option<T>?` inside `Result<U, E>`: **not** implicit. Requires explicit
  `.ok_or(err)?` / `.ok_or_else(|| err)?` so the error value is authored,
  not invented by the compiler.
- `Result<T, E>?` inside `Option<U>`: not implicit; explicit `.ok()?` with a
  lint suggesting handling the error instead of discarding it.

### 1.5 Exhaustiveness and ergonomics (not semantics)

- `match` on `Result` must be exhaustive; `_` wildcard on `Err(_)` triggers a
  lint (`ignored_error_detail`) in strict mode.
- Combinators (`map`, `map_err`, `and_then`, `unwrap_or`, …) are library
  functions, not language magic, and must not allocate on the `Ok` path.
- `unwrap()` / `expect(msg)` exist but panic (§2) on `Err`; `expect` message
  is mandatory context in the panic payload. A lint can ban them outside tests.

## 2. Panic model and the catch boundary

### 2.1 What a panic is

A panic is a **program bug or unrecoverable invariant violation**, not an
expected failure: index out of bounds, arithmetic overflow in checked mode,
`unwrap` on `Err`/`None`, explicit `panic!("...")`, failed `assert!`.
Expected failures (I/O, parse, not-found, permission) must be `Result`.

- Panic payload: `{ message: String (lazy where possible), location:
  (file, line, col), kind: PanicKind, cause: Option<Box<dyn Error>> }`.
  `expect`/`unwrap` attach the underlying error as `cause` so the chain (§3)
  survives into the panic report.
- Panic is not `Result`: it does not appear in signatures (except an optional
  `#[panics]` documentation/lint attribute), and callers cannot `?` it away.

### 2.2 Two strategies, chosen per build — never per call site

| Strategy | Behaviour | When |
|----------|-----------|------|
| `panic = "unwind"` (default for hosted) | Stack unwinding runs destructors; catchable at a boundary (§2.3). | Libraries, servers, test harness, FFI-adjacent code. |
| `panic = "abort"` | Process aborts immediately after printing the panic report; no destructors, no catch. | Freestanding, size-critical, or where unwinding tables are unaffordable. |

- Strategy is a build/profile setting, recorded in the binary metadata.
  Mixing strategies across linked units is a link-time error, not UB.
- Under `abort`, `catch_boundary` (§2.3) still compiles but is documented and
  linted as never-catching; it must not silently pretend to recover.

### 2.3 The catch boundary — the only place panics are caught

```pirbaba
// std::panic — design surface, not implemented
pub fn catch_boundary<F, T>(f: F) -> Result<T, PanicPayload>
where F: FnOnce() -> T;
```

Semantics:

1. Runs `f`. Normal return → `Ok(value)`. Panic inside `f` → unwinding stops
   at this boundary, destructors for frames inside `f` have run, and the
   boundary returns `Err(PanicPayload)`. Execution continues after the call.
2. **Boundary, not handler-per-error:** intended at thread entry, task entry,
   FFI entry, plugin/host boundary, request handler, test case. A lint
   (`catch_boundary_in_loop` / density heuristic) warns on fine-grained use
   that mimics exception handling.
3. `PanicPayload` is opaque-ish: `message()`, `location()`, `cause()` chain,
   `is::<T>()` / `downcast::<T>()` for typed payloads, `resume()` to re-panic
   with the same payload (for "log then propagate" boundaries).
4. Catching does not imply the program state is sane. Documentation and the
   type name must say so: after a caught panic, shared mutable state touched
   by `f` may be inconsistent (poisoning, §2.5). The boundary returns the
   payload; deciding whether to continue, restart a worker, or exit is the
   caller's explicit choice.
5. Panic during unwinding (destructor panics while already unwinding) →
   immediate abort with a distinct report. Double-panic never unwinds further.
6. Panic across an FFI boundary: unwinding into foreign frames is forbidden.
   The FFI shim must wrap in `catch_boundary` and translate to the foreign
   error convention (return code / null / errno-style), or abort if the ABI
   has no error channel. This is a compiler-generated shim obligation, not
   user discipline.

### 2.4 Unwinding safety (`UnwindSafe` analogue)

- Closures passed to `catch_boundary` must be `UnwindSafe`, or explicitly
  wrapped `AssertUnwindSafe(f)` — an auditable, greppable assertion that the
  captured state remains valid after a panic.
- `&mut T` captures are not automatically `UnwindSafe`. This is the main
  defence against "caught the panic, kept using half-updated state".

### 2.5 Poisoning

- Synchronization primitives (mutex etc.) that were held during a panic are
  poisoned: subsequent acquisition returns `Result<Guard, PoisonError>` and
  the caller must explicitly `into_inner()` to proceed. Poisoning is a
  `Result`, not a second panic, so recovery policy stays visible.

### 2.6 Panic report format

```
thread 'main' panicked at src/parse.prr:42:9:
index out of bounds: len is 3, index is 5
caused by: <error chain, §3.4, if a cause was attached>
note: run with PIRBABA_BACKTRACE=1 for a backtrace
```

- Location is always present. Message may be lazy-formatted only on panic.
- Backtrace capture is opt-in (env/profile), off the hot path, and its absence
  must not change semantics.

## 3. Error context chains

### 3.1 The `Error` protocol

```pirbaba
// std::error — design surface, not implemented
pub trait Error: Debug + Display {
    fn source(&self) -> Option<&(dyn Error + 'static)> { None }
    fn backtrace(&self) -> Option<&Backtrace> { None }
}
```

- Every error type implements `Display` (one-line, user-facing, no trailing
  period convention enforced by lint) and `Debug` (developer detail).
- `source()` forms the chain: outermost context → … → root cause. Chains are
  finite and acyclic by construction (each layer owns its source by value or
  `Box`); the formatter still caps depth (e.g. 64) defensively.

### 3.2 Context as a wrapper type, not string concatenation

```pirbaba
pub struct ContextError<C, E> { context: C, source: E }  // C: Display + Send + Sync
```

- Adding context wraps; it never formats the inner error into a new string.
  The inner error stays typed and downcastable through the chain.
- Context values are typically `&'static str` or a small struct carrying
  structured fields (path, id, attempt count). Structured fields are
  preferred over pre-formatted strings so reporters can render them.

### 3.3 Attaching context

```pirbaba
let cfg = read_file(path).context("reading config")?;
let cfg = read_file(path).with_context(|| format!("reading config {path}"))?;
```

- `.context(..)` / `.with_context(..)` are extension methods on
  `Result<T, E: Error>` (and on `Option<T>` via `.context(..)` producing
  `Result<T, ContextError<..>>`).
- `with_context` is lazy: the closure runs only on the `Err` path. Eager
  `format!` in `.context(...)` arguments is a lint (`eager_context_format`).
- Cost contract: `Ok` path = zero allocation, zero formatting. `Err` path may
  allocate one box per context layer; layers are the author's choice.
- Context composes with `?` conversion (§1.3): wrap-then-convert, chain order
  outermost-first, root cause last.

### 3.4 Rendering a chain

```
Error: reading config
Caused by:
    0: opening /etc/app/config.toml
    1: Permission denied (os error 13)
```

- Default reporter (entry-point `Err`, panic cause, test failure) prints the
  full chain. `Display` of the outermost error alone prints one line; the
  alternate form `{:#}` prints the chain inline (`a: b: c`). Both specified
  so log lines and user messages don't invent their own formats.
- Reporters must not truncate the root cause. Redaction (secrets in paths /
  values) is the context author's duty; a `#[redact]` field attribute is
  reserved in the design, not specified further here.

### 3.5 Downcasting through the chain

- `chain.find::<T>()` / `chain.is::<T>()` walk `source()` links so handlers
  can match a root cause type (e.g. `io::ErrorKind::NotFound`) without
  string matching, even under several context layers.
- Type-erased transport type `Box<dyn Error + Send + Sync>` is allowed at
  application boundaries; library APIs should prefer concrete error enums so
  callers can match exhaustively. Lint guidance, not a hard rule.

### 3.6 Error enums for libraries

```pirbaba
enum ConfigError {
    #[from] Io(io::Error),
    Parse { line: u32, #[source] source: ParseError },
    MissingKey(&'static str),
}
```

- `#[from]` generates the `From` impl used by `?`; `#[source]` wires
  `source()`. Generated `Display` is derived from variant docs/attributes.
  (Derive macro surface is design intent; no macro exists yet.)

## 4. Interaction rules (the "ultimate handler" part)

| Situation | Specified behaviour |
|-----------|---------------------|
| `?` inside `catch_boundary` closure | Ordinary early return from the closure's inner fn / block; boundary sees `Ok(Err(..))` if the closure returns a `Result`. Panic-catch and `Result` stay orthogonal. |
| Panic while constructing an `Err` / context | Panic wins; no half-built error escapes. Destructors run per §2. |
| `unwrap`/`expect` on `Err(e)` | Panic with `e` as `cause`; chain preserved in report (§2.6). |
| Boundary catches panic, caller converts to `Result` error | Explicit: `catch_boundary(f).map_err(|p| AppError::Panicked(p))`. No implicit panic→error conversion anywhere. |
| Retry loops | Retry only on typed, matchable errors (or `find::<T>()`); retrying on a caught panic requires `AssertUnwindSafe` + fresh state, and is lint-discouraged. |
| Cleanup failure during `?` early return (e.g. flush on drop) | Drop cannot return `Result`; fallible cleanup must be explicit (`close()?`) before return. Drop-time failure may log, never panic-by-default. |
| Nested boundaries | Innermost boundary catches first. `resume()` re-panics to the next. Payload identity preserved across `resume()`. |

## 5. Trilingual parity (English / Bangla script / Roman Bangla)

Per the standing Pirbaba rule — English, Bangla, and Banglish same-to-same —
every surface introduced here needs all three, or an explicit recorded lag.
Design table (spellings are proposals for user ruling, **not** implemented):

| Concept | English | Bangla (proposed) | Roman Bangla (proposed) |
|---------|---------|-------------------|-------------------------|
| result type | `Result` | `ফলাফল` | `folafol` |
| success variant | `Ok` | `ঠিক` | `thik` |
| error variant | `Err` | `ভুল` | `bhul` |
| propagate op | `?` | `?` (symbol, shared) | `?` (symbol, shared) |
| panic | `panic!` | `আতঙ্ক!` | `atonko!` |
| catch boundary | `catch_boundary` | `সীমানা_ধরো` | `simana_dhoro` |
| context | `context` | `প্রসঙ্গ` | `prosongo` |
| caused by (report) | `Caused by:` | `কারণ:` | `karon:` |

- Diagnostics for R4 (misplaced `?`), missing `From`, ignored `Result`, and
  panic reports must render in the selected language with identical codes
  (e.g. `E0681`) across languages; codes are language-neutral.
- Honest status: parity is **not** achieved by this document; it records the
  obligation and proposed spellings. Keyword aliasing mechanics belong to the
  lexer/alias slice, not here.

## 6. Lowering / implementation sketch (for whoever builds it)

Not implemented; recorded so the design is falsifiable:

1. `?` lowers to branch on tag; `Err` path = convert (call `From`), run
   cleanup, return. No exception tables needed for `Result` paths.
2. Unwinding requires landing pads / personality routine and precise
   destructor scheduling; abort strategy must compile the same source with
   tables omitted. Both strategies from one frontend — no source fork.
3. Context wrapper is a generic struct; erasure to `Box<dyn Error>` only at
   explicit boundaries. Chain walk is pointer-chasing over `source()`.
4. `catch_boundary` lowers to the platform unwind runtime's catch intrinsic;
   payload is a heap box with a type tag for `downcast`.
5. Zero-cost claim to verify, not assume: `Ok`-path codegen for `f()?` vs.
   manual `match` must be identical or the difference explained (§8, T9).

## 7. Acceptance criteria

A future implementation of this slice is accepted only when **all** hold:

- [ ] A1. `Result`/`Option`/`?` typecheck per R1–R6, including rejection
      cases with stable diagnostic codes in all three languages.
- [ ] A2. Cleanup-on-early-return proven by tests (destructor order, exactly
      once) on both `Ok` and `Err` paths, including nested `?`.
- [ ] A3. `From` conversion via `?` works for concrete enums and is rejected
      (not stringified) when missing/ambiguous.
- [ ] A4. `catch_boundary` catches panics under `unwind`, returns payload
      with message/location/cause, `resume()` re-panics identically, and
      double-panic aborts with its distinct report.
- [ ] A5. Under `panic = "abort"`, the same test programs abort (verified by
      exit signal/status), and strategy mixing is a link error.
- [ ] A6. Panic never unwinds across FFI: shim test with a panicking callback
      returns the foreign error code; host process survives.
- [ ] A7. Context chains: wrap order, `{:#}` and multi-line rendering,
      `find::<T>()` through ≥3 layers, lazy `with_context` (closure not run
      on `Ok`), zero allocation on `Ok` path (allocation-counting test).
- [ ] A8. `must_use` on discarded `Result`; `unwrap`/`expect` panic reports
      include the cause chain.
- [ ] A9. Poisoning: mutex held during caught panic yields `PoisonError`
      `Result`, explicit recovery path works.
- [ ] A10. Trilingual surface (§5) accepted by user ruling and implemented
      with parity tests (same program, three spellings, same behaviour).
- [ ] A11. Benchmarks (§8) run and published with the change; no regression
      beyond the stated budgets without a recorded waiver.

## 8. Test plan (spec-level; none of these tests exist yet)

| ID | Test | Kind |
|----|------|------|
| T1 | `?` happy path + early return; value and side-effect order | unit |
| T2 | Destructor order/exactly-once on `?` early return, nested scopes | unit |
| T3 | Missing/ambiguous `From` → diagnostic snapshot (3 languages) | compile-fail |
| T4 | `?` in non-`Try` return type → diagnostic (R4) | compile-fail |
| T5 | Discarded `Result` → `must_use` warning/error | compile-fail/lint |
| T6 | `catch_boundary`: catch, payload fields, `resume`, nested boundaries | unit |
| T7 | Double-panic in destructor during unwind → abort, distinct report | subprocess |
| T8 | `panic=abort` build of T6 program → abort, no catch | subprocess |
| T9 | Codegen: `?` vs manual `match` `Ok`-path instruction diff = ∅ | codegen snapshot |
| T10 | Context chain rendering (multi-line + `{:#}`), depth cap, `find::<T>()` | unit/snapshot |
| T11 | Allocation counter: `Ok` path 0 allocs; `Err`+2 contexts ≤ 2 boxes | unit |
| T12 | FFI callback panic → error code, host survives | integration |
| T13 | Mutex poisoning + explicit recovery | unit |
| T14 | Entry-point `Err` → chain printed, non-zero exit; `Ok` → exit 0 | subprocess |
| T15 | Trilingual parity: same suite under EN/BN/Roman spellings | parity |
| T16 | Fuzz: random `Result` chains/context wrapping never panics in reporter | fuzz |

## 9. Comparison criteria — C / Rust / Go

The design is judged against these, not by feature count:

| Criterion | C | Rust | Go | Pirbaba target (this design) |
|-----------|---|------|----|------------------------------|
| Error channel | Return codes + `errno`; easily ignored | `Result<T,E>` + `?`; `must_use` | Multiple returns + `error`; ignorable | Rust-like: `Result` + `?` + `must_use` (§1) |
| Propagation ergonomics | Manual checks every call | `?` one char | `if err != nil` boilerplate | `?`, with context at the same site (§3.3) |
| Context / wrapping | Ad-hoc strings, `strerror` | `source()` chains; anyhow/thiserror in ecosystem | `fmt.Errorf("...: %w")` wrapping, `errors.Is/As` | Built-in chain + `find::<T>()` (≈ `errors.As`), typed context (§3) |
| Root-cause matching | Integer codes | Downcast via `dyn Error` | `errors.Is/As` | `chain.find::<T>()` / `is::<T>()` (§3.5) |
| Bug channel | UB / `abort()` / signals | `panic!`, unwind or abort | `panic`/`recover` | Panic = bug only; catch only at boundary (§2) |
| Catch granularity | `setjmp/longjmp` (unsafe) | `catch_unwind` at boundaries | `recover` in deferred fn, often fine-grained | Boundary-only, lint against fine-grained use (§2.3) |
| Cleanup on error path | `goto fail` discipline | RAII + `?` | `defer` | RAII/`defer` guaranteed on `?` return (R2) |
| Cost on success path | Zero (codes) | Zero-cost `?` (branch) | Interface boxing may allocate | Zero alloc/format on `Ok` (A7/T11) — to be proven |
| FFI safety | Native | `catch_unwind` shim duty | cgo restrictions | Compiler-generated catch shim (§2.3.6) |
| State after caught bug | Undefined | `UnwindSafe` + poisoning | Recover leaves state to author | `UnwindSafe` + poisoning (§2.4–2.5) |

Pass bar: match Rust on safety/ergonomics, match Go on chain-matching
convenience (`Is/As` → `find/is`), beat C on ignored-error and cleanup
classes by construction — and prove the zero-cost row with T9/T11 rather
than asserting it. Any row where the implementation lands below the target
must be reported as a named gap, not redefined away.

## 10. Open questions for user ruling

1. Bangla/Roman spellings in §5 — accept, amend, or defer aliasing?
2. `panic = "unwind"` default vs. abort-default for the single-binary goal
   (size vs. recoverability)?
3. Is `#[panics]` documentation/lint in scope for v2, or later?
4. Context redaction attribute — needed before any logging integration?
5. Library error-enum derive (`#[from]`/`#[source]`) in core, or std-only?

## 11. Honest status

- **Implemented:** nothing in this slice. This file is the entire deliverable.
- **Not present:** `Result`/`Option` types, `?` parsing/typing/lowering,
  `From` resolution, panic runtime, unwinding tables, `catch_boundary`,
  `Error` trait, context types, reporters, lints, diagnostics, trilingual
  aliases, and every test in §8.
- **Not verified:** all cost claims (§3.3, §6.5, §9) are design targets.
- **Gate movement:** none. This document must not be counted toward any
  roadmap phase, std-module count, or release gate. It exists so a future
  implementation wave has a falsifiable spec and acceptance bar (A1–A11).
