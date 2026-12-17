# 58 — Runtime FFI: C Interoperability (`extern`, `repr(C)`, Unsafe Boundary, Linking) — v2

| Field | Value |
|---|---|
| Worker / slice | 58 / 100, v2 restart |
| Status | **SPECIFICATION ONLY — UNIMPLEMENTED** |
| Repository state at writing | `~/workspace/pirba` contains no compiler/runtime implementation for this slice |
| Scope of this document | Design, specification, test plan, and acceptance criteria for C FFI |
| Out of scope | Implementation, other FFI targets (C++, Objective-C, COM, JNI, WASM host imports), committing, pushing |

> **Honesty rule.** Nothing in this document is a claim that Pirbaba currently
> parses, type-checks, lowers, links, or runs any construct shown here. Every
> code block is *proposed syntax* for a future implementation. A feature in
> this slice may be called "implemented" only when the acceptance criteria in
> §14 pass on a named commit, on named platforms, with test output recorded.
> Until then the correct status word is **unimplemented**, however complete
> this design looks.

---

## 1. Purpose

Pirbaba must eventually call C libraries (libc, libm, OpenSSL, SQLite, SDL,
vendor SDKs) and be callable from C, without giving up its safety story
everywhere else. C FFI is where three hard problems meet:

1. **ABI exactness** — layout, alignment, calling convention, and symbol
   naming must match the C compiler's decisions byte-for-byte, or corruption
   is silent.
2. **Safety containment** — C pointers carry no length, lifetime, nullability,
   or aliasing information. The unsafety must be confined to a small,
   auditable boundary, with safe Pirbaba wrappers above it.
3. **Linking reality** — static archives, shared objects, DLL import
   libraries, search paths, transitive dependencies, and versioned symbols
   differ per platform and fail late (link time or load time) if unspecified.

This slice defines the contract for all three before any code is written, so
the compiler, runtime, standard library, and build tool agree on one model.

## 2. Goals and non-goals

### 2.1 Goals

- G1. Declare and call C functions from Pirbaba (`extern "C"` blocks).
- G2. Export Pirbaba functions callable from C (`extern "C" fn`), with
  unmangled, stable symbol names.
- G3. Define C-layout data types (`repr(C)` structs, unions, enums) with
  fully specified size, alignment, field offsets, and padding.
- G4. Pass and return scalars, pointers, `repr(C)` aggregates by value,
  function pointers (callbacks), and variadic arguments where the platform
  ABI permits.
- G5. Make every FFI call an explicit `unsafe` operation; make safe wrappers
  the normal way user code touches C.
- G6. Link against static and shared C libraries declaratively, with
  deterministic diagnostics when a library or symbol is missing.
- G7. Define behaviour at the boundary for null pointers, invalid UTF-8,
  C strings, ownership transfer, callbacks re-entering Pirbaba, threads
  created by C, and panics/errors crossing the boundary.
- G8. Be testable against the real C ABI: generated layout assertions and
  differential tests against a C compiler on each supported target.

### 2.2 Non-goals (v2)

- N1. C++ ABI (name mangling, exceptions, templates, RTTI, virtual dispatch).
  C++ libraries are consumed through an `extern "C"` shim, as in Rust and Go
  (cgo).
- N2. Automatic binding generation from C headers as a language feature.
  A future `pirbaba bindgen`-style tool may generate the declarations in §4;
  hand-written declarations must work first and remain the semantic ground
  truth the generator targets.
- N3. Bitfields, `_Complex`, `long double` (x87 80-bit / IEEE quad variance),
  vector types (`__m128` etc.), and `va_list` manipulation from Pirbaba in
  v2. These are diagnosed as unsupported, never silently miscompiled (§12).
- N4. A stable Pirbaba-native ABI. Only the C ABI is stable across Pirbaba
  versions; native layout may change between releases (as in Rust).
- N5. Sandboxing untrusted C code. Linked C code runs with full process
  privileges; FFI is not a security boundary against the library itself.

## 3. Terminology

| Term | Meaning |
|---|---|
| FFI boundary | Any call, callback, or data exchange between Pirbaba and C code |
| Foreign function | A function implemented in C (or assembly) with C ABI, declared in Pirbaba |
| Exported function | A Pirbaba function with C ABI, callable from C |
| `repr(C)` type | A Pirbaba type whose layout is defined to match the target C ABI |
| Opaque type | A type whose size/layout Pirbaba does not know; only pointers to it cross the boundary |
| Raw pointer | `*const T` / `*mut T`: no lifetime, length, or validity guarantee |
| Safe wrapper | Ordinary safe Pirbaba code that encapsulates `unsafe` FFI calls and upholds their preconditions |
| Link directive | A declaration telling the linker to link a named native library |
| ABI | Application Binary Interface: calling convention + layout + symbol rules for a target |

## 4. Proposed syntax

All syntax below is proposed. If another v2 slice defines conflicting surface
syntax (attributes, `unsafe`, modules), that slice wins for spelling; the
*semantics* in this document must be preserved under the final spelling.

### 4.1 Foreign function declarations

```pirbaba
// Proposed syntax — unimplemented.
extern "C" {
    fn abs(x: c_int) -> c_int;
    fn strlen(s: *const c_char) -> usize;
    fn malloc(size: usize) -> *mut c_void;
    fn free(ptr: *mut c_void);
    fn printf(fmt: *const c_char, ...) -> c_int;   // variadic, see §7.5
}
```

Rules:

- An `extern "C" { ... }` block contains declarations only, never bodies.
- Every function so declared is implicitly `unsafe` to call (§8). There is no
  way to declare a foreign function as safe; safety is asserted by writing a
  wrapper, not by annotating the declaration.
- The string literal is the ABI name. v2 supports exactly `"C"`. Any other
  ABI string (`"C++"`, `"system"`, `"stdcall"`, …) is a compile-time error
  in v2, not a silent fallback to C. (`"system"` may be added later for
  Windows `stdcall`-era APIs; adding it must not change `"C"` semantics.)
- Declaration order is irrelevant; duplicate declarations of the same symbol
  with identical signatures are allowed (headers repeat), with conflicting
  signatures are an error naming both sites.
- A foreign declaration does not create a Pirbaba-visible definition; taking
  its address yields a C-ABI function pointer (§7.4).

### 4.2 Exported functions

```pirbaba
// Proposed syntax — unimplemented.
#[no_mangle]
pub extern "C" fn pirbaba_add(a: c_int, b: c_int) -> c_int {
    a + b
}
```

Rules:

- `extern "C" fn` defines a function with C calling convention.
- `#[no_mangle]` exports the symbol under exactly the function's name.
  Without it, the symbol is mangled by Pirbaba's native scheme and is *not*
  part of any C contract; C code must not declare it.
- Exported signatures may use only FFI-safe types (§5.3). A non-FFI-safe type
  in an exported or foreign signature is a compile-time error (lint-level
  `improper_ctypes` in Rust; here it is a hard error for `extern "C"`
  definitions, because the caller is outside Pirbaba's control).
- An exported function is safe to *define* in safe code, but its arguments
  arrive from C: pointer arguments are raw pointers and dereferencing them
  requires `unsafe` inside the body, exactly as for foreign calls.
- Panic/unwind across an exported function is forbidden (§9.4).

### 4.3 Link directives

```pirbaba
// Proposed syntax — unimplemented.
#[link(name = "sqlite3")]
extern "C" {
    fn sqlite3_open(filename: *const c_char, db: *mut *mut Sqlite3) -> c_int;
}

#[link(name = "m", kind = "static")]
extern "C" { fn sqrt(x: c_double) -> c_double; }
```

- `#[link(name = "...")]` on an `extern` block requests linking that native
  library whenever the containing module is part of the final binary/library.
- `kind` is `"dylib"` (default), `"static"`, or `"framework"` (macOS only;
  error elsewhere). Omitting `kind` lets the linker choose, preferring
  shared, matching C compiler defaults.
- Link directives are collected transitively from dependencies and emitted to
  the linker in dependency order (dependents before dependencies), because
  traditional Unix linkers resolve left-to-right. Duplicate directives are
  deduplicated keeping first occurrence, except that a static library may be
  repeated if the build system requests `--start-group` behaviour explicitly;
  the compiler must not guess.
- The compiler never searches the filesystem for libraries itself beyond
  passing `-L` paths supplied by the build tool / user (§10). It must not
  embed absolute paths from the build machine into distributed artifacts
  except as explicitly requested rpath entries (§10.4).

## 5. Type mapping

### 5.1 Scalar mapping (normative)

Pirbaba exposes C scalar types under `core::ffi` (name proposed). Their size
and alignment are those of the target C ABI, obtained from the target
description — never hardcoded per-host.

| C type | Pirbaba type | Notes |
|---|---|---|
| `void` | `c_void` | Only behind a pointer; never by value, never sized |
| `char` | `c_char` | Signedness is target-defined (signed x86-64, unsigned AArch64 Linux); code must not assume |
| `signed char` / `unsigned char` | `c_schar` / `c_uchar` | |
| `short` / `unsigned short` | `c_short` / `c_ushort` | |
| `int` / `unsigned int` | `c_int` / `c_uint` | |
| `long` / `unsigned long` | `c_long` / `c_ulong` | 64-bit on LP64 Unix, 32-bit on Windows LLP64 — the classic portability trap; tests must cover both models |
| `long long` / `unsigned long long` | `c_longlong` / `c_ulonglong` | |
| `float` / `double` | `c_float` / `c_double` | IEEE-754 binary32/binary64 on all v2 targets |
| `size_t` / `ssize_t` | `usize` / `isize` | Defined to match; still prefer the alias in declarations for readability |
| `ptrdiff_t` | `isize` | |
| `intptr_t` / `uintptr_t` | `isize` / `usize` | |
| `int8_t` … `int64_t`, `uint8_t` … `uint64_t` | `i8` … `i64`, `u8` … `u64` | Exact-width; identical layout |
| `bool` (`_Bool`) | `c_bool` | **Not** Pirbaba `bool` unless target guarantees 1-byte 0/1 representation; conversion is explicit. Any byte value other than 0/1 read as `c_bool` from C is UB in C already; Pirbaba must not manufacture such values |
| `wchar_t` | — | Unsupported in v2 (16-bit Windows vs 32-bit Unix); diagnosed, see N3 |
| `long double` | — | Unsupported in v2 (N3) |

Native Pirbaba types `i32`, `u64`, `f64`, `usize`, etc. may appear in FFI
signatures directly when the author means the exact width; `c_*` aliases are
preferred when mirroring a C header, so the declaration tracks the platform.

### 5.2 Pointer and reference types

- `*const T`, `*mut T` map to C `const T*`, `T*`. Constness is advisory
  across the boundary: C may cast it away; Pirbaba must not assume a
  `*const T` target is immutable if C code also holds a mutable alias.
- References (`&T`, `&mut T`) are **not** FFI-safe in v2 signatures. C has no
  non-null/no-alias guarantee to offer, and Pirbaba references carry both.
  Wrappers convert references to raw pointers at the call site. (Rust permits
  references in `extern "C"`; Pirbaba v2 deliberately does not, to keep the
  unsafe boundary honest. Revisiting this needs its own design note.)
- Function pointers: `extern "C" fn(A) -> B` (non-null) and
  `Option<extern "C" fn(A) -> B>` (nullable, null = `None`, same size as a
  pointer). Bare `fn` (Pirbaba ABI) is not FFI-safe.
- `Option<*mut T>` / `Option<*const T>` are pointer-sized with null = `None`
  (niche optimisation is *specified* for raw pointers, not an accident of
  layout). This is the idiomatic way to model nullable C pointers in safe
  wrappers.
- Slices, strings (`str`, `String`), vectors, trait objects, and any type
  with a destructor or non-`repr(C)` layout are **not** FFI-safe and are
  rejected in foreign/exported signatures. They cross as (pointer, length)
  pairs or C strings, converted by wrappers (§9.2).

### 5.3 FFI-safe types (closed list)

A type is FFI-safe iff it is one of: a scalar from §5.1; a raw pointer to an
FFI-safe or opaque type; `Option<raw pointer>`; a C-ABI function pointer or
`Option` thereof; a `repr(C)` struct/union/enum whose fields/variants are
FFI-safe; a fixed-size array `[T; N]` of FFI-safe `T`; an opaque type behind
a pointer. Everything else is rejected with a diagnostic naming the offending
type and suggesting the wrapper conversion. This list is closed: adding a
type requires amending this document and its tests.

## 6. `repr(C)` layout

### 6.1 Structs

```pirbaba
// Proposed syntax — unimplemented.
#[repr(C)]
struct Point { x: c_double, y: c_double }

#[repr(C)]
struct Mixed { a: u8, b: u32, c: u8 }
// offsets: a=0, b=4, c=8; size=12; align=4  (on a target where u32 align=4)
```

Rules (matching C struct layout for the target ABI):

- Fields are laid out in declaration order; the compiler must not reorder,
  pack, or niche-optimise a `repr(C)` struct.
- Each field's offset is the smallest offset ≥ end of previous field that is
  a multiple of the field's alignment. Padding bytes are unspecified in
  value; Pirbaba must not read them, and must not promise they are zeroed
  when passing by value (C does not either) — except that a struct created
  by value-initialisation in Pirbaba has zeroed padding, so `memcmp`-based
  C equality does not spuriously fail for Pirbaba-created values. This is a
  deliberate, documented strengthening over C.
- Struct alignment = max field alignment (or `#[repr(C, align(N))]` if larger;
  smaller-than-natural align is an error, as is `packed` combined with
  `repr(C)` in v2 — packed C structs are target/attribute-specific and are
  deferred rather than guessed).
- Struct size = end of last field rounded up to struct alignment.
- Zero-sized fields in `repr(C)` structs are an error (C has no portable ZST;
  GNU C empty structs are size 0 in C but size 1 in C++ — exactly the kind of
  trap v2 refuses).
- A `repr(C)` struct with a field that is not FFI-safe is an error.

### 6.2 Unions

```pirbaba
// Proposed syntax — unimplemented.
#[repr(C)]
union IntOrFloat { i: u32, f: c_float }
```

- Size = max field size rounded up to alignment (= max field alignment).
- Reading a union field is `unsafe` (the active variant is not tracked),
  writing is safe if the value written is valid for that field type —
  mirroring Rust. Copying a union by value copies all bytes including
  inactive-variant bytes.
- Union fields must be `Copy`-equivalent plain data in v2 (no destructors):
  a field type with drop glue in a union is an error, avoiding the
  "who drops the inactive variant" problem entirely for FFI types.

### 6.3 Enums

```pirbaba
// Proposed syntax — unimplemented.
#[repr(C)]
enum Colour { Red = 0, Green = 1, Blue = 2 }
```

- `repr(C)` enum = C enum: an integer type chosen as C chooses (typically
  `int`-sized; the target description decides, and layout tests pin it).
  `#[repr(C, u8)]`-style explicit discriminant width is allowed and means
  exactly that width, matching C23 fixed-underlying-type enums where the C
  side uses them; mixing the two conventions for the same C enum is the
  author's bug, and generated header checks (§13) exist to catch it.
- A value received from C that is not a declared variant is **not** instant
  UB at the boundary (C enums are open), but materialising it as a Pirbaba
  enum value is: wrappers must validate (`Colour::from_c_int(x) -> Option<…>`)
  or receive it as `c_int`. The compiler may assume a Pirbaba enum value is
  always a declared variant. This matches Rust's rule and is a frequent
  source of real FFI bugs; it is stated here so nobody "optimises" it away.

### 6.4 Opaque types

```pirbaba
// Proposed syntax — unimplemented.
#[repr(C)]
struct Sqlite3 { _private: [u8; 0] }  // illustrative only; final spelling TBD
```

- Opaque types have unknown size/alignment; they may appear only behind raw
  pointers. Creating, copying, or taking the size of an opaque type by value
  is a compile-time error.
- The final spelling (extern type declaration vs. zero-sized-field idiom) is
  left to the type-system slice; the semantic contract above is fixed here.

### 6.5 Arrays

`[T; N]` in `repr(C)` context has C array layout: contiguous, stride =
`size_of::<T>()`, alignment = `align_of::<T>()`. Arrays decay to pointers
only by explicit conversion in wrappers; Pirbaba never implicitly decays.

## 7. Calling convention

### 7.1 Baseline

`"C"` means the platform C ABI for the target triple: System V AMD64 on
x86-64 Linux/macOS, AAPCS64 on AArch64, Microsoft x64 on Windows x86-64,
AAPCS (with hard-float variant where applicable) on 32-bit ARM, etc. The
compiler's target description is the single source of truth; this document
does not restate register assignments, but §13 requires differential tests
that would catch a wrong table.

### 7.2 Aggregates by value

Passing/returning `repr(C)` structs/unions by value follows the target ABI's
classification rules (e.g. SysV eightbyte classification: INTEGER/SSE/MEMORY;
AAPCS64 homogeneous floating-point aggregates; MS x64: aggregates of
1/2/4/8 bytes in register, otherwise by invisible reference). This is the
single most bug-prone part of FFI. Requirements:

- The implementation must reuse a proven ABI lowering (e.g. the backend's
  existing C ABI support) rather than hand-rolling classification.
- Every aggregate shape in the test matrix (§13.3) must be differential-tested
  against C-compiled callees/callers, including >16-byte structs (memory
  class), mixed int/float structs, nested structs, and arrays inside structs.

### 7.3 Caller/callee obligations

- Stack alignment at call sites, red-zone rules, callee-saved registers, and
  shadow space (Windows) are the backend's responsibility and are covered by
  ABI tests, not by user code.
- Foreign functions may clobber anything the C ABI says they may; Pirbaba
  must not cache values in caller-saved registers across a foreign call, and
  must treat all memory reachable from passed pointers as potentially
  modified after the call (no `noalias` assumptions on raw pointers).

### 7.4 Callbacks

- A Pirbaba `extern "C" fn` may be passed where C expects a function pointer.
- Closures do **not** convert to C function pointers (no environment slot in
  C). The supported pattern is a trampoline `extern "C" fn` plus a
  `*mut c_void` user-data pointer, exactly as C APIs are designed:

```pirbaba
// Proposed pattern — unimplemented.
extern "C" fn trampoline(ctx: *mut c_void, value: c_int) {
    // SAFETY: ctx is the pointer registered with the C library; see wrapper.
    let state = unsafe { &mut *(ctx as *mut State) };
    state.on_value(value);
}
```

- If C may call the callback from a thread Pirbaba did not create, the
  wrapper must document and uphold thread-safety (`Send`/`Sync`-equivalent
  bounds on captured state), and the runtime must initialise any per-thread
  state (TLS, stack guards, panic runtime) lazily on first entry from a
  foreign thread (§9.5).

### 7.5 Variadic functions

- Foreign variadic declarations (`...`) are supported for calling C variadic
  functions (e.g. `printf`). Default argument promotions apply to the
  variadic arguments exactly as in C: `c_float` → `c_double`, integer types
  narrower than `c_int` → `c_int` (or `c_uint` where C rules say so). The
  compiler performs the promotion; passing a type with no C promotion rule
  (struct by value in variadic position, Pirbaba `bool`, …) is an error.
- Defining a variadic exported function in Pirbaba is **not** supported in
  v2 (no `va_list` surface, N3).
- Variadic calls are `unsafe` like all foreign calls, and additionally the
  format-string class of bugs is the wrapper author's responsibility; the
  standard library must not expose a safe variadic wrapper over `printf`.

## 8. The unsafe boundary

### 8.1 Core rule

> Calling a foreign function, dereferencing a raw pointer, reading a union
> field, and transmuting between FFI types are `unsafe` operations. They may
> appear only inside an `unsafe` block or `unsafe fn`, each of which must
> carry a `// SAFETY:` comment stating why the operation's preconditions hold.

This mirrors Rust's model deliberately: it is the proven design for exactly
this problem, and Pirbaba gains nothing by inventing a weaker one.

### 8.2 Preconditions the caller must uphold (checklist)

For every foreign call, the `SAFETY` comment must address, as applicable:

1. **Pointer validity** — every pointer argument is non-null (unless the C
   API documents null as accepted), aligned for its type, and points to live
   memory of at least the size the C function will access, for the whole call.
2. **Aliasing** — no Pirbaba reference (`&`/`&mut`) to the same memory is
   live across the call in a way C could violate; in particular a `&mut`
   must not be held across a call that may access the same object through a
   raw pointer.
3. **Initialisation** — memory C will read is initialised; memory C writes
   (out-parameters) is treated as uninitialised until the call returns
   success, and is not read as a Pirbaba value before validation.
4. **String contracts** — `*const c_char` arguments are NUL-terminated where
   C expects a C string, with no interior NULs; encoding (UTF-8 vs. locale vs.
   arbitrary bytes) matches the API's documentation.
5. **Ownership** — who frees what, with which allocator, is known and
   honoured (§9.3). Memory from C `malloc` is freed by C `free`, never by
   Pirbaba's allocator, and vice versa, unless a documented shared-allocator
   arrangement exists.
6. **Lifetime / escape** — if C retains a pointer beyond the call (registers
   a callback, stores a buffer), the pointee lives at least that long and is
   not moved (no reliance on a stack address or a reallocatable buffer).
7. **Thread safety** — the C API's threading contract is honoured; state
   reachable from callbacks is safe for the threads C may call from.
8. **Value validity** — enum/bool/char values passed are valid for the C
   type; values received are validated before becoming Pirbaba values (§6.3).
9. **No unwind across C** — the call does not rely on Pirbaba panic/unwind
   propagating through C frames (§9.4), and C `longjmp` does not jump over
   Pirbaba frames with live destructors. APIs that may `longjmp` (e.g.
   `setjmp`-based error handling) must be wrapped so the jump target is in C
   shim code, never across Pirbaba frames. This is a hard rule, not a style
   guideline.

### 8.3 Safe wrappers are the product

- The standard library and any `-sys`-style raw binding crate/module are
  *unsafe by design*; user-facing libraries wrap them in safe APIs whose
  types encode the preconditions (owning handle types with destructors,
  `&CStr`-equivalent borrowed string types, length-carrying slices converted
  at the boundary).
- A safe wrapper must be sound for **all** inputs safe code can produce,
  including panics in user callbacks, early returns, and concurrent use if
  the type is shareable. "Works if you use it correctly" is not a safe API.
- Review rule: every `unsafe` block in FFI code is reviewable in isolation
  from its `SAFETY` comment plus the C API's documentation. If the comment
  needs "trust me", the wrapper is wrong.

### 8.4 What the compiler enforces vs. what it cannot

Enforced mechanically: FFI-safe types only in signatures (§5.3), `unsafe`
required at call sites, layout of `repr(C)` types (§6), promotion rules
(§7.5), no unwind across `extern "C"` frames (§9.4), link directive syntax.
Not enforceable: everything in §8.2 about the C side's actual behaviour.
The design goal is to make the unenforceable part small, explicit, and
auditable — not to pretend it away. (Contrast Go/cgo, §15: the boundary is
checked by pointer-passing rules at runtime, but C-side misuse is equally
unchecked; and C itself, where there is no boundary at all.)

## 9. Boundary semantics

### 9.1 Null and invalid pointers

- Receiving a null pointer from C is normal control flow (allocation failure,
  "not found"), modelled as `Option<*mut T>` = `None` or checked before use.
  Dereferencing null is UB, as in C; debug builds should insert null/alignment
  checks before raw-pointer dereference where the cost is acceptable, turning
  UB into a clean abort with a diagnostic. (Check insertion is a quality-of-
  implementation requirement, tested in §13; it does not change semantics.)
- Dangling, misaligned, or out-of-bounds pointers from C are indistinguishable
  from valid ones. Wrappers must validate what can be validated (null,
  alignment, length sanity, error codes) and document what cannot.

### 9.2 Strings and byte buffers

- `CString`-equivalent (owned, NUL-terminated, no interior NUL) and
  `CStr`-equivalent (borrowed) types are required in the standard library
  before FFI is declared usable; constructing the owned form from a Pirbaba
  string fails (returns an error, does not panic) on interior NUL.
- C strings received from C are bytes, not necessarily UTF-8. Converting to
  Pirbaba `str` validates UTF-8 and fails explicitly; lossy conversion is a
  separate, explicitly named operation.
- Byte buffers cross as (pointer, length). A wrapper must never construct a
  Pirbaba slice from a C pointer without a trustworthy length from the API
  contract; "scan for NUL" is for C strings only.

### 9.3 Ownership and allocators

- Default rule: **whoever allocated, frees** — with the matching allocator.
  Every raw binding must document ownership per pointer parameter/return:
  borrowed-for-call, borrowed-until-event, transferred-to-caller,
  transferred-to-C.
- Pirbaba objects passed to C by pointer must be pinned in place for the
  duration C holds the pointer if Pirbaba might otherwise move them
  (reallocating buffers, moving values). Wrappers use heap allocation with a
  stable address for anything C retains.
- Finalisers/destructors that call into C must tolerate being run during
  unwinding and must not panic (§9.4).

### 9.4 Panics, errors, and unwinding

- A Pirbaba panic must never unwind through a C frame, and a C++ exception or
  `longjmp` must never unwind/jump through a Pirbaba frame. At an exported
  `extern "C" fn` boundary, a panic is caught by the runtime shim and turned
  into process abort with a diagnostic (v2 choice; returning an error code
  requires the API to have one, which the shim cannot invent). This matches
  Rust's `extern "C"` abort-on-panic behaviour.
- Error reporting across the boundary uses C conventions: return codes,
  out-parameters, `errno`. Wrappers translate to Pirbaba `Result`-equivalents
  immediately; `errno` must be read before any other foreign call (including
  in destructors) can clobber it, and the standard library provides a
  capture-immediately helper.
- `errno` itself is thread-local C state; accessing it goes through the
  platform's accessor (`__errno_location`, `_errno`, …) behind a wrapper,
  never as a plain extern variable, because the symbol differs per platform.

### 9.5 Threads and runtime entry

- C may call exported functions from threads it created. First entry on a
  foreign thread lazily initialises Pirbaba per-thread runtime state; exit of
  such a thread without Pirbaba's knowledge must not leak or corrupt state
  (use TLS destructors / `pthread_key` equivalents where available).
- Pirbaba threads calling into C must not assume C library thread-safety
  beyond its documentation; wrappers encode this with locks or `!Sync`-
  equivalent markers where required.
- Signal handlers: exported functions are not async-signal-safe unless
  explicitly designed and documented as such; the runtime must not claim
  otherwise. Calling foreign functions from a Pirbaba signal handler is
  restricted to the platform's async-signal-safe list — wrapper author's duty.

### 9.6 Global state and initialisation order

- C global variables may be declared `extern "C" { static NAME: Type; }`
  (proposed) and accessed only inside `unsafe` (C may mutate them; data races
  are the wrapper's problem to exclude). `static mut`-equivalent access rules
  apply.
- Library constructors (`.init_array`, `DllMain`, `__attribute__((constructor))`)
  run before Pirbaba `main` for linked libraries; Pirbaba code must not assume
  it runs first, and exported functions may be called during C library
  initialisation before Pirbaba runtime init — such entry must either work
  with lazily-initialised state (§9.5) or be documented as forbidden for that
  API. The runtime design must pick one and test it (§13).

## 10. Linking model

### 10.1 What the compiler emits

For each final artifact (executable, shared library, static library), the
compiler/build tool produces a link invocation containing: Pirbaba object
files, the Pirbaba runtime/staticlib if required, user-specified native
libraries from `#[link]` directives and build configuration, system libraries
the runtime itself needs (libc, libm, libpthread/libdl equivalents per
platform, or their modern merged forms), and user-supplied extra linker
arguments passed through verbatim (escape hatch, documented as such).

### 10.2 Static vs. shared

- `kind = "static"`: link the archive (`.a` / `.lib`); its symbols become
  part of the artifact; transitive dependencies of a static library are the
  author's responsibility to also declare (linkers do not read archives'
  dependency metadata, except via `pkg-config`/build-script conventions the
  build tool may layer on top — out of scope for the language slice, required
  of the build-tool slice).
- `kind = "dylib"` (default): link the shared object (`.so` / `.dylib` /
  DLL + import library on Windows); at load time the dynamic loader resolves
  it by soname/install-name/DLL name and the platform search rules.
- Mixing: a static Pirbaba library that depends on shared C libraries records
  that dependency in its metadata so the final link includes it; silently
  dropping a dependency at staticlib creation is a bug (§13 tests).

### 10.3 Search paths and discovery

- Library search paths come from, in order: build-tool configuration,
  environment (`LIBRARY_PATH`-equivalent handling is the linker's, not
  reimplemented), and linker defaults. The compiler adds `-L` entries only
  from explicit configuration.
- `pkg-config` (or platform equivalent) integration belongs to the build
  tool; the language provides the `#[link]` hook it feeds. This document
  requires only that the build tool *can* inject link directives equivalent
  to `#[link]` without editing source.

### 10.4 Runtime search (rpath) and deployment

- The compiler does not add rpath entries by default. Explicit configuration
  may add `$ORIGIN`-relative (Linux) / `@loader_path`-relative (macOS)
  entries for relocatable bundles; absolute build-machine paths in shipped
  artifacts are a defect.
- Windows DLL search order and delay-loading are documented for users in the
  eventual user guide; v2 requires only that linking an import library and
  shipping the DLL beside the executable works and is tested.

### 10.5 Symbol visibility and versioning

- Exported `#[no_mangle]` symbols are the artifact's public C surface; all
  other Pirbaba symbols are hidden/local by default in shared libraries
  (equivalent of `-fvisibility=hidden` + explicit exports), preventing
  accidental ABI surface and symbol interposition surprises.
- Symbol versioning (ELF version scripts, macOS compatibility versions) is a
  build-tool concern; the language must not prevent it.
- Weak symbols, symbol aliasing, and `#[link_name = "..."]` (declare under
  one Pirbaba name, link against another symbol name — needed for versioned
  or renamed C APIs) are required: `link_name` in v2, weak/alias deferred
  with diagnostics if used.

### 10.6 Failure diagnostics

Link failures must be reported as Pirbaba-level diagnostics, not raw linker
spew alone: missing library (name, kind, search paths tried), undefined symbol
(symbol, which Pirbaba declaration referenced it, which `#[link]` was expected
to provide it), duplicate symbol (both definition sites where known), and
architecture mismatch (object/library arch vs. target). The raw linker output
is attached for detail, not substituted for the diagnostic.

## 11. Header generation (export direction)

- A tool (or compiler flag) generates a C header from exported
  `#[no_mangle] extern "C"` functions and `repr(C)` types, so C consumers do
  not hand-copy declarations. Generated headers use only C99-compatible
  constructs, include guards / `#pragma once`, `extern "C"` guards for C++
  inclusion, and `_Static_assert`s on size/alignment/offset of every
  `repr(C)` type — turning layout drift into a C compile error.
- Hand-written headers remain supported; §13 differential tests compile
  against both generated and hand-written declarations and require identical
  behaviour, so the generator cannot drift from the language semantics.

## 12. Diagnostics catalogue (compile time)

Each must be an error with a span, a plain-language explanation, and where
possible a suggested fix. (Wording finalised with the diagnostics slice.)

| # | Condition |
|---|---|
| D1 | Non-FFI-safe type in foreign/exported signature (name the type, suggest conversion) |
| D2 | Unknown ABI string in `extern "..."` |
| D3 | Foreign call outside `unsafe` |
| D4 | `repr(C)` struct with ZST field, non-FFI-safe field, or `packed` combination |
| D5 | Opaque type used by value |
| D6 | Variadic argument with no C promotion rule |
| D7 | Conflicting duplicate foreign declarations |
| D8 | `#[link]` with unknown `kind`, or `framework` on non-macOS target |
| D9 | Unsupported C type requested (`long double`, `wchar_t`, bitfield, `_Complex`) — explicit "unsupported in v2", never silent substitution |
| D10 | Exported function with non-FFI-safe signature, or `#[no_mangle]` name colliding with another exported symbol |
| D11 | Reference type (`&T`/`&mut T`) in FFI signature (suggest raw pointer + wrapper) |
| D12 | Closure used where C function pointer expected (suggest trampoline + user-data) |

## 13. Test plan

No test below exists yet; this is the plan an implementation must satisfy.
Tests are organised so that a failure says *which* contract broke.

### 13.1 Layout tests

- For a corpus of `repr(C)` structs/unions/enums (nested, arrays, mixed
  alignment, tail padding, single-field, max-alignment field last/first):
  assert `size`, `align`, and every field offset against values produced by
  compiling the equivalent C declarations with the target C compiler and
  printing `sizeof`/`_Alignof`/`offsetof`. The C side is generated from the
  same corpus description, not hand-copied numbers, so the test cannot agree
  with a shared mistake.
- Scalar table (§5.1) verified per target, including `c_long` LP64 vs. LLP64
  and `c_char` signedness, by compiling the C probe on/for that target.

### 13.2 Declaration and diagnostic tests

- Each diagnostic D1–D12 has at least one positive (must error, snapshot of
  message) and one near-miss negative (must compile) test.
- Duplicate identical foreign declarations compile; conflicting ones error.

### 13.3 ABI differential tests

For each supported target, a C program and a Pirbaba program exchange calls
in both directions covering:

- Scalars: every §5.1 type, min/max/edge values, by value and via pointer.
- Aggregates by value: sizes 1, 2, 3, 4, 5, 8, 9, 12, 16, 17, 24, 32, 64
  bytes; int-only, float-only, mixed, nested, array-containing; as argument
  (1st, 2nd, and enough arguments to force stack passing) and as return.
- Callbacks: C calls Pirbaba function pointer with user-data; re-entrancy
  (callback calls back into C); callback from a C-created thread.
- Variadic: `printf`-family formatting of each promoted type, compared
  byte-for-byte with C-produced output.
- Strings/buffers: C string round-trip, interior-NUL rejection, invalid
  UTF-8 rejection, (pointer, length) buffer with embedded NULs.
- Errors: `errno` capture, null returns, error-code translation in wrapper.
- Panic at exported boundary aborts (subprocess test, exit status + stderr),
  never unwinds into C (C side uses a sentinel to prove it was not resumed).
- Ownership: malloc/free pairing across the boundary under AddressSanitizer /
  valgrind-equivalent; leak check on wrapper handle types (create/destroy
  cycles).

### 13.4 Linking tests

- Static library, shared library, and (macOS) framework linking; missing
  library and missing symbol diagnostics (§10.6) snapshot-tested.
- Transitive dependency through a Pirbaba staticlib (§10.2).
- `link_name` renaming; duplicate exported symbol error; hidden-by-default
  visibility verified by inspecting the shared library's dynamic symbol table
  (only `#[no_mangle]` exports present).
- rpath: bundled shared library found via `$ORIGIN`-relative entry after
  moving the install tree; no absolute build paths in the artifact.
- Real-world smoke tests: call libc (`abs`, `strlen`, `qsort` with Pirbaba
  comparator callback), libm (`sqrt`, `sin`), and one non-trivial library
  (SQLite or equivalent available in CI) through a safe wrapper.

### 13.5 Sanitizer and fuzz tests

- ABI test suite runs under ASan/UBSan-instrumented C counterparts where the
  platform allows; any sanitizer report is a failure, not a warning.
- Fuzz the wrapper layer (not raw bindings) with arbitrary byte strings for
  string/buffer conversions: no crash, no UB, errors are values.
- ThreadSanitizer run of the callback-from-foreign-thread tests where
  available.

### 13.6 Portability matrix

Minimum v2 targets for acceptance: x86-64 Linux (SysV, LP64), AArch64 Linux
(AAPCS64, LP64, unsigned `char`), x86-64 Windows (MS x64, LLP64), AArch64
macOS (AAPCS64 variant, Mach-O). A target may be dropped from v2 only by
amending this document, not by silently not testing it.

## 14. Acceptance criteria

This slice is **done** only when all of the following hold on a named commit.
Partial completion is reported as partial, with the failing items named.

- [ ] A1. `extern "C"` declarations, calls, and `extern "C" fn` definitions
      with `#[no_mangle]` work end-to-end (compile → link → run) on every
      §13.6 target.
- [ ] A2. `repr(C)` struct/union/enum layout matches the target C compiler on
      the full §13.1 corpus, on every §13.6 target.
- [ ] A3. Only FFI-safe types (§5.3) are accepted in FFI signatures; D1–D12
      diagnostics exist and are snapshot-tested.
- [ ] A4. Every foreign call requires `unsafe`; there is no safe-callable
      foreign declaration mechanism.
- [ ] A5. Aggregate by-value passing/returning passes §13.3 on every target,
      including stack-passed and memory-class aggregates.
- [ ] A6. Callbacks, including from C-created threads and re-entrant
      callbacks, pass §13.3; per-thread runtime init on foreign threads is
      demonstrated by test.
- [ ] A7. Variadic foreign calls with C promotions pass §13.3.
- [ ] A8. Panic at an exported boundary aborts cleanly; no unwind through C
      frames is demonstrated by test, not asserted by design.
- [ ] A9. Static, shared, and framework linking, `link_name`, visibility
      hiding, and §10.6 diagnostics pass §13.4.
- [ ] A10. Standard library provides `c_*` types, `CString`/`CStr`
      equivalents, `errno` capture, and null-checked pointer helpers;
      libc/libm/SQLite smoke tests pass through safe wrappers.
- [ ] A11. Generated C headers (§11) compile as C99 and as C++, and their
      `_Static_assert`s catch a deliberately perturbed layout in test.
- [ ] A12. Sanitizer runs (§13.5) are clean; fuzz targets run in CI.
- [ ] A13. User documentation exists: FFI guide with the §8.2 checklist,
      ownership conventions, and a worked safe-wrapper example. Docs state
      plainly that linked C code is fully privileged (N5).
- [ ] A14. No known soundness hole: a safe Pirbaba program using only safe
      wrappers from the standard library cannot trigger UB via FFI. Any
      discovered hole blocks "done" until fixed or the wrapper is marked
      unsafe.

Explicitly **not** acceptance: "it compiled once on the developer's machine",
"the common cases work", or layout numbers copied from another language's
documentation without the §13.1 differential test.

## 15. Comparison criteria: C, Rust, Go

How this design is to be judged against the reference points. The point is
not to copy any of them wholesale, but to be explicit about where Pirbaba
matches, exceeds, or knowingly trails each.

| Criterion | C | Rust | Go (cgo) | Pirbaba v2 (this spec) |
|---|---|---|---|---|
| Calling C | Native; no boundary | `extern "C"`, `unsafe` call | cgo preamble, generated glue | `extern "C"`, `unsafe` call — matches Rust |
| Being called from C | Native | `#[no_mangle] extern "C"` | `//export`, cgo archive modes | `#[no_mangle] extern "C" fn` — matches Rust |
| Layout control | Native (implementation-defined corners) | `#[repr(C)]`, unions, opaque via FFI types | C types via cgo; Go structs not layout-guaranteed | `repr(C)` struct/union/enum, opaque types — matches Rust |
| Safety boundary | None; everything is unchecked | `unsafe` + `SAFETY` convention, raw pointers | Pointer-passing rules checked at runtime (`cgocheck`); C misuse unchecked | `unsafe` + mandatory `SAFETY` comment (§8) — matches Rust, comment enforced by lint/review |
| References in FFI signatures | N/A (pointers only) | Allowed (`&T` in `extern "C"`) | N/A | **Forbidden in v2** (D11) — stricter than Rust, deliberately; revisit with evidence |
| Nullable function/pointer | Raw null | `Option<fn>`, `Option<*mut T>` niche | Raw null via `unsafe.Pointer` | `Option<…>` niche specified (§5.2) — matches Rust |
| Enum validity from C | Open (any int) | Invalid variant = UB; must validate | N/A (ints) | Must validate (§6.3) — matches Rust |
| Panic/exception across boundary | `longjmp` hazards | Abort at `extern "C"` boundary | Panic cannot cross into C; C cannot unwind into Go | Abort at boundary (§9.4) — matches Rust |
| Callbacks | Function pointers + user-data | `extern "C" fn` + user-data; closures don't convert | Handle-based (`runtime/cgo.Handle`) for Go values | Trampoline + user-data (§7.4) — matches Rust/C; a Handle equivalent may be added later |
| Variadic calls | Native | Supported (foreign only) | Not directly; needs C shim | Supported, foreign only (§7.5) — matches Rust, ahead of Go |
| Aggregate by value | Native ABI | Full ABI via LLVM | Via cgo, some shapes need shims | Full ABI required, differential-tested (§7.2) — must match Rust/C, ahead of Go |
| Linking control | Linker flags, full control | `#[link]`, build scripts, `links` metadata | cgo `LDFLAGS` directives | `#[link]` + build-tool injection (§10) — matches Rust model |
| Header generation | Hand-written / native | `cbindgen` (external tool) | `//export` generates header in archive modes | Required tool/flag with layout asserts (§11) — ahead of Rust's out-of-tree status, matches Go's built-in generation |
| Binding generation from headers | N/A | `bindgen` (external, mature) | `cgo` parses declarations in preamble | Deferred (N2) — **trails Rust/Go**; hand-written declarations first |
| Runtime cost of a call | Zero | Zero (direct call) | Non-trivial (thread/stack switching, ~50–100 ns class) | Zero — direct call, no trampoline except callbacks user writes; must be benchmarked before claiming (§13, A5) |
| GC / moving pointers | N/A | No GC; pinning is manual for retained pointers | GC pinning rules, `runtime.Pinner` | No GC assumed; stable-address rule for retained pointers (§9.3) — matches Rust; if Pirbaba gains a moving GC, this section must be rewritten |
| Bitfields, `long double`, `_Complex` | Native | Partial/absent (bindgen workarounds) | Via C shim | Unsupported, diagnosed (N3, D9) — trails C, comparable to Rust |

Judgement rule: Pirbaba v2 FFI is acceptable if it matches Rust on every row
marked "matches Rust", beats or matches Go on call cost and aggregate
support, and its known deficits (binding generation, exotic C types) are
documented with the C-shim workaround. Falling short of Rust on the safety
boundary rows (§8) is not acceptable at any performance or convenience gain.

## 16. Risks and open questions

- R1. **Backend ABI quality.** Aggregate classification (§7.2) is only as good
  as the backend's C ABI lowering. If the backend is custom, this slice's
  test matrix becomes a backend-conformance suite and the schedule must
  reflect that. *Open: which backend, and does it already lower C ABI
  aggregates correctly on all §13.6 targets?*
- R2. **Opaque type spelling** (§6.4) and **extern statics** (§9.6) syntax
  depend on the type-system/module slices. Semantics are fixed here; spelling
  is not.
- R3. **`c_bool` vs. native `bool`** (§5.1): if Pirbaba `bool` is guaranteed
  1-byte 0/1 on all targets, merging them is tempting. Do not merge without
  the guarantee in writing from the type-system slice.
- R4. **Allocator interop.** If Pirbaba's default allocator is not libc
  `malloc`, every ownership rule in §9.3 is load-bearing. If it *is* `malloc`,
  some rules relax — but only if that is guaranteed on all targets including
  Windows (where CRT instances multiply). *Open: allocator decision.*
- R5. **Panic strategy.** Abort-at-boundary (§9.4) assumes panics exist and
  unwind within Pirbaba. If Pirbaba v2 chooses abort-everywhere or
  error-values-only, §9.4 simplifies but the no-unwind-through-C rule stands.
- R6. **Bindgen absence** (N2) will be the first user complaint for large C
  APIs. The mitigation is that generated declarations are ordinary
  declarations (§4), so a generator can be built later without language
  changes.
- R7. **Windows specifics**: import libraries, DLL search, `__declspec`
  export lists, CRT choice (`/MD` vs `/MT`) for statically linked C code.
  §13.6 includes Windows precisely so these surface during implementation,
  not after release.

## 17. Summary

C FFI for Pirbaba v2 is: `extern "C"` declarations and definitions,
`repr(C)` layout with differential-tested exactness, a closed list of
FFI-safe types, every call inside `unsafe` with a written safety argument,
safe wrappers as the user-facing product, declarative `#[link]` linking with
real diagnostics, abort-on-panic at the boundary, and generated C headers
with layout assertions. It aims to match Rust's proven model, exceed Go/cgo
on call cost and aggregate support, and be honest about trailing both on
binding generation until a generator exists.

**Current state: none of this is implemented.** This document is the contract
an implementation will be measured against (§14), written before the code so
the code has something to be wrong against.
