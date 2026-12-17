# 41 — Codegen: x86-64 System V ABI, Calling Convention, Stack Alignment, Red Zone, Assembly Emission (v2)

> **Status: SPEC / DESIGN ONLY — UNIMPLEMENTED.** Repo `~/workspace/pirba` is a
> restart skeleton (only `CHARTER.md`, `README.md`, empty `asm/ bench/ docs/ tests/`).
> No compiler, code generator, assembler driver, or test in this document exists
> or has been run. Every "must/shall" below is a requirement on future code;
> every number is a target/budget, not a measurement. Nothing here claims
> C speed, Rust safety, or Go compile speed is achieved — §11 defines how
> each would be *verified* once code exists.
>
> Scope of this slice (41/100): the x86-64 System V AMD64 ABI as Pirbaba's
> first native target — register/stack argument passing, return values,
> callee/caller-saved discipline, stack frame layout and 16-byte alignment,
> the 128-byte red zone, variadics, struct classification, and the textual
> assembly emission layer that lowers Pirbaba IR to GNU-assembler (GAS)
> syntax. Out of scope: instruction selection/optimization (sibling slice),
> register allocation algorithm (sibling slice; this doc fixes only the
> ABI-visible register contract it must respect), other targets (AArch64,
> Windows x64 — noted only where divergence forces a design seam), linking
> and object format beyond what emission must produce (§9.6), DWARF (§10.4
> stub), and the language surface itself.

Normative references (implementers must consult, not rely on memory):

- *System V Application Binary Interface, AMD64 Architecture Processor
  Supplement* (the "SysV AMD64 ABI"), §3.2 (function calling), §3.2.3
  (parameter passing), §3.2.4 (returning), §3.4 (process initialization /
  stack), Figure 3.9 (register usage), Table 3.5 (argument registers).
- Intel SDM Vol. 1 §6.5 (stack), AMD APM Vol. 2 — instruction encodings
  are the assembler's problem (§9.1), not ours.
- ELF gABI + x86-64 psABI for relocations, `STT_GNU_IFUNC`, TLS models —
  referenced only where emission touches them.

Where this document and the psABI disagree, the psABI wins and this
document is the bug.

---

## 1. Design goals and non-goals

### 1.1 Goals

1. **Full C interop by construction.** A Pirbaba `extern "C"` function must
   be indistinguishable from a C function to a C caller, and vice versa,
   for every type Pirbaba exposes across the boundary (§5, §6). This is
   the primary reason to adopt SysV wholesale rather than invent a
   private convention for exported functions.
2. **One convention internally, initially.** Internal (non-exported)
   Pirbaba-to-Pirbaba calls use the *same* SysV convention in v1 of
   codegen. A custom internal convention (extra argument registers,
   callee-saved everything, no red-zone restriction) is a measured
   optimization to consider later (§12.2), never a day-one divergence:
   one convention means one code path, one test matrix, and trivial
   correctness reasoning about tail calls, callbacks, and FFI thunks.
3. **Assembly text as the first backend output.** Emit human-readable GAS
   assembly, assemble+link with the system toolchain (`cc`/`as`/`ld`).
   Rationale in §9.1. Direct ELF object emission is a later slice.
4. **Deterministic, diffable output.** Same IR + same flags ⇒ byte-identical
   `.s`. No timestamps, no hash-map iteration order, no absolute paths in
   output (except optional `.file` under a debug flag). This makes golden
   tests (§10.2) and reproducible-build checks possible.
5. **Safety invariants preserved at the ABI seam.** Rust-safety goal: no
   Pirbaba safe code may be able to induce UB via an ABI mismatch
   (wrong struct classification, uninitialized padding leaking, stack
   misalignment crashing SSE, red-zone clobber by signal/interrupt
   assumptions). §8 enumerates the invariants; §10 tests them.

### 1.2 Non-goals

- Windows x64 ABI (different registers, shadow space, no red zone) —
  design seams noted (§12.3), not implemented.
- Vector ABI beyond psABI baseline: `__m256`/`__m512` argument passing
  (AVX/AVX-512 classes) is specified in §5.4 as *reserved*, not required
  for v1; baseline is SSE2 (`xmm`) only, matching x86-64 psABI baseline.
- `long double` x87 80-bit passing beyond correct classification (§5.3);
  Pirbaba may choose not to expose `f80` in the language at all — but if
  it crosses FFI it must be classified correctly or rejected (§6.4).
- Exception unwinding tables beyond `.cfi` directives needed for correct
  backtraces through Pirbaba frames (§10.4); Pirbaba panic/unwind semantics
  are another slice.

---

## 2. Register contract

### 2.1 Register roles (psABI Figure 3.9, restated)

| Register | Role | Saved by | Pirbaba codegen rule |
|---|---|---|---|
| `%rax` | return value (low), variadic vector count (`%al`), scratch | caller | never live across a call unless spilled |
| `%rbx` | callee-saved | callee | allocatable; prologue saves if used |
| `%rcx` | 4th integer argument, scratch | caller | argument setup only / scratch |
| `%rdx` | 3rd integer argument, return value (high), scratch | caller | as `%rcx` |
| `%rsi` | 2nd integer argument, scratch | caller | as `%rcx` |
| `%rdi` | 1st integer argument, scratch | caller | as `%rcx` |
| `%rbp` | callee-saved; frame pointer by convention | callee | see §7.3 (frame-pointer policy) |
| `%rsp` | stack pointer | — | only `push/pop/sub/add/leave`-style adjustments in prologue/epilogue and call sequences; never a general allocatable |
| `%r8`  | 5th integer argument, scratch | caller | argument setup only / scratch |
| `%r9`  | 6th integer argument, scratch | caller | as `%r8` |
| `%r10` | static chain pointer (nested functions), scratch | caller | scratch; Pirbaba has no nested-function static chain in v1 — reserved, must not hold a value a callee is expected to preserve |
| `%r11` | scratch (also PLT scratch) | caller | scratch; clobbered by PLT resolution — never live across a PLT call |
| `%r12`–`%r15` | callee-saved | callee | allocatable; prologue saves if used |
| `%xmm0`–`%xmm7` | FP/vector arguments 1–8, `%xmm0/%xmm1` return | caller | argument setup / scratch |
| `%xmm8`–`%xmm15` | scratch | caller | allocatable scratch; never live across call |
| `%mmx*`, x87 stack | legacy | — | not allocated; only touched if `f80` FFI is supported (§5.3) |
| `%ymm16+/%zmm*`, `%k0–%k7` | AVX-512 | caller (mostly) | not allocated in baseline (§5.4) |
| Direction flag `DF` | must be **clear** at function entry and return | callee (restore) | codegen never emits `std`; if inline asm (future) sets it, it must clear before return/call |
| x87 control word, MXCSR | callee must preserve control bits; status bits caller-saved | mixed | codegen does not modify rounding/precision modes in v1 |
| `%fs` base | TLS | — | only via TLS access sequences (§9.5) |

Argument register sequences (psABI Table 3.5):

- **INTEGER / pointer class:** `%rdi, %rsi, %rdx, %rcx, %r8, %r9`
  (in that order — note `%rcx` before `%r8`, a classic transposition bug).
- **SSE class:** `%xmm0 … %xmm7`.
- **Return:** INTEGER → `%rax`, then `%rdx`; SSE → `%xmm0`, then `%xmm1`;
  x87 → `%st(0)` (and `%st(1)` for `complex long double`).

### 2.2 Allocator-visible contract

The register allocator (sibling slice) must treat as hard constraints:

- Caller-saved set `C = {rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11,
  xmm0–xmm15}` is clobbered by every call (including PLT calls and
  indirect calls). No value live across a call may reside solely in `C`.
- Callee-saved set `S = {rbx, rbp, r12, r13, r14, r15}` must be restored
  to entry values on *every* return path, including panic/unwind paths
  if unwinding exists. The prologue saves exactly the subset used
  (§7.2) — saving unused registers is forbidden (code size + the
  golden tests pin this).
- Argument registers are pre-colored at call sites and function entry;
  moves to resolve parallel-copy cycles use `%r10/%r11` (integer) /
  a reserved `xmm` scratch (vector) as cycle breakers, never a stack
  slot that would disturb alignment accounting (§7.4).
- `%rsp` alignment invariant (§7.4) holds at every `call` instruction
  the emitter produces, with no exceptions for "leaf-ish" shortcuts.

---

## 3. Argument classification (psABI §3.2.3)

Each argument type is classified per eightbyte (8-byte chunk) into one of:
`INTEGER`, `SSE`, `SSEUP`, `X87`, `X87UP`, `COMPLEX_X87`, `NO_CLASS`,
`MEMORY`. Pirbaba codegen must implement the psABI algorithm exactly;
the summary below is the implementation checklist, not a substitute.

### 3.1 Classification algorithm (checklist form)

1. Types larger than 8 bytes, or with unaligned fields, or (for
   aggregates) more than two eightbytes after merging ⇒ `MEMORY`
   (passed on the stack), subject to the vector exceptions in §5.4.
   Precisely: aggregates of >2 eightbytes are `MEMORY` unless the first
   eightbyte is `SSE` and all others `SSEUP` (vector types).
2. Scalar mapping:
   - `_Bool`, `char`, `short`, `int`, `long`, `long long`, pointers,
     enums (as their integer type), `__int128` (two INTEGER eightbytes,
     low then high) ⇒ `INTEGER`.
   - `float`, `double` ⇒ `SSE` (low half of the `xmm`).
   - `long double` (80-bit x87) ⇒ `X87` + `X87UP`.
   - `_Complex float/double` ⇒ `SSE` (+ `SSE` second eightbyte for
     `double` complex: two SSE eightbytes, passed in two `xmm` regs —
     verify against psABI text at implementation time).
   - `_Complex long double` ⇒ `COMPLEX_X87`.
   - `__m64` ⇒ `INTEGER` (legacy MMX); `__m128` ⇒ `SSE` + `SSEUP`.
3. Aggregate (struct/union/array) merging, per eightbyte, psABI rules:
   - both `NO_CLASS` ⇒ `NO_CLASS`; one `NO_CLASS` ⇒ the other;
   - either `MEMORY` ⇒ `MEMORY`; either `INTEGER` ⇒ `INTEGER`;
   - either `X87/X87UP/COMPLEX_X87` ⇒ `MEMORY`;
   - otherwise `SSE`.
   - Post-merge fixups: if any eightbyte is `MEMORY`, whole arg is
     `MEMORY`; if `X87UP` not preceded by `X87`, whole is `MEMORY`;
     if size > 2 eightbytes and first is not `SSE` (or any later is not
     `SSEUP`), whole is `MEMORY`; if `SSEUP` not preceded by
     `SSE/SSEUP`, it becomes `SSE`.
4. Register assignment: walk arguments left-to-right; INTEGER eightbytes
   consume the integer sequence, SSE eightbytes the `xmm` sequence,
   `SSEUP` continues the previous `xmm`. **If an argument cannot be
   fully register-assigned, the *entire* argument goes to the stack**
   (no split register/stack for one argument) and the registers it
   tentatively consumed are released for later arguments. This
   all-or-nothing rule is the single most commonly mis-implemented
   part; §10.3 tests it explicitly.
5. Stack arguments are placed right-to-left conceptually but laid out
   in increasing address order starting at `0(%rsp)` at the `call`
   (i.e. `16(%rbp)` in a framed callee, §7.1), each slot rounded up to
   8 bytes, with the argument's natural alignment honored up to 16
   bytes for `__m128`-class / over-aligned aggregates (psABI: stack
   arguments of types with alignment > 8 are aligned accordingly;
   the caller must maintain it — interacts with §7.4).

### 3.2 Sign/zero extension

- The caller is **not** required to extend sub-64-bit integer arguments
  beyond their type width; upper bits of the register are unspecified.
  Pirbaba callees must therefore mask/sign-extend on entry (or use
  width-correct instructions) before relying on full-register values.
  Conversely Pirbaba callers *may* leave garbage above the width —
  but deterministic-output goal (§1.1.4) prefers emitting the extension
  when the value is already being materialized, since it is free in
  most sequences; it must never be *required* for correctness of a
  Pirbaba callee. FFI: same rule — do not assume C callers extended.
- `_Bool` / Pirbaba `bool`: only bit 0 is meaningful; callees must
  normalize (`testb`/`setne` semantics) before using as 0/1 in wider
  arithmetic. Returning `bool`: emit exactly 0 or 1 in `%al`.
- `float` in `xmm`: upper 96 bits unspecified on entry; `double`:
  upper 64 unspecified. Codegen must not use packed ops that read the
  garbage lanes as if meaningful.

### 3.3 Structs by value — worked examples (test fixtures, §10.3)

| Type (C spelling) | Eightbytes | Passing |
|---|---|---|
| `struct { long a, b; }` | INT, INT | `%rdi, %rsi` |
| `struct { double x, y; }` | SSE, SSE | `%xmm0, %xmm1` |
| `struct { long a; double d; }` | INT, SSE | `%rdi, %xmm0` |
| `struct { double d; long a; }` | SSE, INT | `%xmm0, %rdi` |
| `struct { float f, g; }` (8 B) | SSE (one eightbyte, two floats packed) | low 64 bits of `%xmm0` |
| `struct { char c[9]; }` | INT, INT | `%rdi, %rsi` |
| `struct { char c[17]; }` | >2 eightbytes | MEMORY (stack) |
| `struct { long a, b, c; }` | 3 eightbytes | MEMORY |
| `union { long l; double d; }` | INT (merge INT+SSE ⇒ INT) | `%rdi` |
| `__int128` | INT, INT | `%rdi` (low), `%rsi` (high); must not split — if only one int reg remains, whole arg to stack |
| `struct { __m128 v; }` | SSE, SSEUP | one `%xmm` |
| empty struct (GNU C) / Pirbaba unit | NO_CLASS | consumes nothing; Pirbaba `()`/unit is never materialized |

Return-value classification mirrors argument classification (§4) with
the MEMORY case handled by hidden pointer (§4.2).

---

## 4. Return values (psABI §3.2.4)

### 4.1 Register returns

- One INTEGER eightbyte ⇒ `%rax`; two ⇒ `%rax` (low/first), `%rdx`.
- One SSE eightbyte ⇒ `%xmm0`; two SSE ⇒ `%xmm0, %xmm1`;
  `SSE+SSEUP` (`__m128`) ⇒ single `%xmm0`.
- Mixed INT+SSE struct ⇒ `%rax` + `%xmm0` (order by eightbyte position
  within each class sequence).
- `float`/`double` ⇒ `%xmm0` low lane; `long double` ⇒ `%st(0)`,
  x87 stack must be otherwise empty at return.
- `void`/unit ⇒ nothing; `%rax` unspecified (callers must not read it).

### 4.2 MEMORY returns (sret)

If the return type classifies MEMORY: caller allocates space, passes a
hidden pointer as the **first** integer argument (shifting all explicit
integer arguments by one register / stack slot), callee writes the
result through it and returns **that same pointer in `%rax`**.
Pirbaba rules:

- The hidden pointer is part of the signature for classification
  purposes; the emitter must model it in IR as an explicit sret
  parameter with `noalias`-equivalent semantics internally, while
  keeping it invisible in source.
- Caller-side result storage must satisfy the type's alignment
  (up to 16 in baseline; more only with §5.4 types).
- Callee must not assume the storage is zeroed or distinct from
  argument storage beyond what aliasing rules guarantee — copy
  arguments that alias the sret slot before overwriting (the classic
  `x = f(x)` large-struct bug).
- Pirbaba-internal functions returning large aggregates use the same
  sret mechanism (goal §1.1.2); NRVO/copy-elision is an IR-level
  optimization that must lower to this, not bypass it.

### 4.3 Multiple / tuple returns

Pirbaba tuples lower to anonymous structs and follow §3.3/§4.1–4.2
exactly. There is no separate multi-return register scheme in v1.
A `(i64, i64)` returns in `%rax:%rdx`; `(i64, f64)` in `%rax + %xmm0`;
a 3-tuple of `i64` is MEMORY/sret. Language docs must state this so
users are not surprised that "tuple return" is not free beyond two
eightbytes.

---

## 5. Type-by-type lowering table

### 5.1 Scalars

| Pirbaba type (provisional names) | Size/align | Class | Notes |
|---|---|---|---|
| `bool` | 1/1 | INTEGER | normalize on entry (§3.2) |
| `i8/u8, i16/u16, i32/u32, i64/u64` | 1,2,4,8 / same | INTEGER | width rules §3.2 |
| `i128/u128` | 16/16 | INT, INT | alignment 16 (psABI `__int128`); stack slot 16-aligned |
| `isize/usize`, pointers, `fn` pointers, references | 8/8 | INTEGER | references are non-null by language invariant; ABI sees a pointer |
| `f32` | 4/4 | SSE | |
| `f64` | 8/8 | SSE | |
| `f80` (if exposed) | 16/16 storage, 80-bit value | X87+X87UP | §5.3; default: reject at FFI boundary unless implemented |
| `char` (Unicode scalar, if 4-byte) | 4/4 | INTEGER | internal only; FFI mapping is explicit, never implicit |

### 5.2 Aggregates, enums, slices, trait objects

- **Structs/tuples/arrays:** §3.3. Field layout must match C layout for
  `repr(C)` types (natural alignment, tail padding to struct alignment).
  Default Pirbaba layout may reorder fields (Rust-style) **only** for
  types that never cross FFI and are never `repr(C)`; the classifier
  runs on the final layout either way. Layout algorithm is a sibling
  slice; this slice consumes its output (offsets, size, alignment).
- **Enums / tagged unions:** internal layout is sibling-slice territory;
  at the FFI boundary only C-like enums (single integer discriminant,
  no payload) may cross, classified as that integer. Payload enums
  crossing FFI are a compile error, not a silent lowering.
- **Slices / `str` / fat pointers:** `(ptr, len)` = two INTEGER
  eightbytes, passed `%rdi=ptr, %rsi=len` (order fixed: pointer first).
  Returning a slice ⇒ `%rax=ptr, %rdx=len`. This matches the de-facto
  Rust convention and keeps FFI to C `(ptr,len)` pairs unsurprising.
  FFI exposure requires an explicit `repr(C)` wrapper type; a bare
  slice in an `extern "C"` signature is rejected (C has no such type).
- **Trait objects / vtables:** `(data_ptr, vtable_ptr)`, same lowering
  as slices; internal only.
- **Zero-sized types (ZST):** NO_CLASS, consume no register/stack,
  no address materialization. A struct of only ZSTs is size 0 in
  Pirbaba layout but size 1 if forced into `repr(C)` (C has no ZST) —
  the conversion, if allowed at all, must be explicit.

### 5.3 x87 / `long double`

Baseline decision: **do not expose `f80` in v1 language surface.**
If FFI declarations mention C `long double`, codegen must either
(a) implement X87/X87UP/COMPLEX_X87 classification + `%st(0)` return +
x87 stack discipline, or (b) reject with a clear diagnostic. Silently
lowering it as `f64` is forbidden — it is an ABI break that corrupts
the x87 stack for the caller. The classifier must still *recognize*
the classes so option (b) is a deliberate error, not a crash.

### 5.4 Vector types (reserved)

`f32x4/f64x2/i32x4` etc. as `__m128`-class (SSE+SSEUP, 16/16) are the
only vector types in baseline. 256/512-bit vectors change classification
(`__m256` = SSE+SSEUP+SSEUP+SSEUP under AVX psABI extension, passed in
`%ymm`; also `vzeroupper` obligations on return/call to avoid AVX–SSE
transition penalties) and are **reserved**: type system may name them,
codegen must reject passing them by value until the AVX slice lands,
including the `vzeroupper`-before-`ret`/call rule and `%ymm` caller-saved
discipline. Rejecting is correct; mis-passing is not.

### 5.5 Variadics

- Caller: integer/SSE arguments classified as usual; **`%al` = number
  of vector registers used** (0–8) for the call; `float` arguments are
  promoted to `double` (C default argument promotions) — Pirbaba
  variadic FFI declarations must apply promotions at the call site or
  reject non-promotable types. MEMORY-class variadic arguments go on
  the stack; note stack layout for variadics still starts at `0(%rsp)`.
- Callee (Pirbaba-defined variadic, if supported): prologue must dump
  argument registers to the register save area when `va_list` is used:
  6×8 B integer area + 8×16 B SSE area (176 B total save area layout per
  psABI `va_list` struct: `gp_offset`, `fp_offset`, `overflow_arg_area`,
  `reg_save_area`). `va_start/va_arg/va_end` lowering is required only
  if the language exposes defining variadics; *calling* C variadics
  (`printf`) is required in v1 and needs only the caller rules above.
- `va_list` passed by value to another function: it is a struct
  (`{u32,u32,ptr,ptr}` = 24 B ⇒ MEMORY class) — classify, don't special-case.

---

## 6. FFI boundary rules

1. `extern "C"` import: declaration's types must all be FFI-safe per
   §5 (scalars, pointers, `repr(C)` aggregates, C-like enums, function
   pointers with `extern "C"` signature). Anything else ⇒ compile error
   naming the offending type. No implicit conversions at the boundary.
2. `extern "C"` export: same type restriction; symbol emitted with
   default visibility (§9.4), no name mangling. Internal Pirbaba
   symbols are mangled (scheme: sibling slice) and emitted
   `.hidden`/local where possible to enable direct (non-PLT) calls.
3. Callbacks: a Pirbaba function passed to C must be an `extern "C"`
   function (or a compiler-generated thunk with exactly that ABI).
   Closures crossing FFI require an explicit `(fn_ptr, ctx_ptr)` pair;
   a fat closure pointer must never be passed where C expects a code
   pointer.
4. Unwind across FFI: Pirbaba panic must not unwind through C frames
   (or vice versa) unless the unwind slice explicitly supports it;
   default is abort at the boundary. ABI consequence: `.cfi` info must
   still be correct so backtraces/abort handlers work (§10.4).
5. `errno`, TLS, signal handlers: signal-handler-safe functions get no
   special ABI, but codegen must not assume red-zone safety across
   asynchronous interruption beyond the psABI guarantee (§7.5).

---

## 7. Stack frame, alignment, red zone

### 7.1 Frame layout

At function entry (immediately after `call` pushed the return address):

```
        higher addresses
  ┌──────────────────────────────┐
  │  stack arguments (7th+ …)    │  16(%rbp), 24(%rbp), …
  ├──────────────────────────────┤
  │  return address              │  8(%rbp)
  ├──────────────────────────────┤
  │  saved %rbp (if framed)      │  0(%rbp)   ← %rbp
  ├──────────────────────────────┤
  │  saved callee-saved regs     │  -8(%rbp), …
  ├──────────────────────────────┤
  │  locals / spill slots        │
  ├──────────────────────────────┤
  │  outgoing stack-arg area     │  (sized to max call site, §7.4)
  └──────────────────────────────┘  ← %rsp (after prologue)
        lower addresses
        [ red zone: 128 B below %rsp — leaf functions only, §7.5 ]
```

- Stack arguments are addressed from `%rbp` in framed functions, from
  `%rsp + frame_size + 8` in frameless ones; the emitter computes both
  from one frame-layout record so they cannot drift.
- Locals with alignment > 16 (only §5.4 types, reserved) would require
  dynamic realignment (`and $-32, %rsp` + saved original `%rsp`);
  baseline caps local alignment at 16 and asserts it.

### 7.2 Prologue / epilogue forms

Canonical framed prologue (only the lines that apply are emitted):

```asm
pushq %rbp
movq  %rsp, %rbp
pushq %rbx            # each used callee-saved, fixed order: rbx, r12–r15
pushq %r12
subq  $FRAME, %rsp    # locals + spills + outgoing args, §7.4 math
```

Epilogue is the exact inverse (`addq $FRAME, %rsp` or `leaq -N(%rbp),
%rsp`, pops in reverse order, `popq %rbp`, `ret`). Rules:

- **Leaf functions** (no calls): may omit frame pointer and use the red
  zone (§7.5), may omit `subq` entirely if locals fit the red zone.
- **Shrink-wrapping** (saving callee-saved regs only on paths that use
  them) is forbidden in v1 — one prologue, one epilogue shape per
  function, so `.cfi` (§10.4) and golden tests stay tractable.
- Multiple return points share one epilogue block (jump to it) unless
  the function is a leaf with a trivial epilogue; either way callee-saved
  restoration is identical on all paths (§2.2).
- Tail calls: `jmp` to callee after full epilogue teardown, only when
  argument setup does not clobber values still needed and stack-arg
  area sizes are compatible (callee stack args ≤ caller's incoming
  stack-arg area, or a memmove sequence is emitted). Sibling-call
  optimization to a *different* function must respect PLT/indirect
  forms. Tail-call *guarantee* (language-level) is not promised in v1;
  this is an optimization, and correctness must not depend on it.

### 7.3 Frame-pointer policy

Default: **keep `%rbp` frame pointer** in v1 (debuggability, simple
`.cfi`, simple stack-arg addressing). `-fomit-frame-pointer`-equivalent
flag may be added once tests cover frameless addressing; when omitted,
`%rbp` becomes an ordinary callee-saved allocatable. The policy is a
per-compilation flag, never per-function heuristic, in v1 — mixed
frames complicate unwind/backtrace testing for no measured gain yet.

### 7.4 Alignment invariant (the 16-byte rule)

psABI: **the stack is 16-byte aligned immediately before the `call`
instruction**; equivalently `%rsp % 16 == 8` at callee entry (after the
return address push), and `%rsp % 16 == 0` at the point of `call`.

Consequences the emitter must enforce mechanically:

- Frame size computation: let `pushes = 1 (rbp) + n_callee_saved`.
  At entry `%rsp ≡ 8 (mod 16)`; after `pushes` pushes,
  `%rsp ≡ 8 − 8·pushes`. The `subq $FRAME` must make final
  `%rsp ≡ 0 (mod 16)` whenever the function makes any call, i.e.
  `FRAME ≡ 8·pushes − 8 (mod 16)`, and `FRAME ≥ locals + spills +
  outgoing_arg_area`, rounded up to satisfy the congruence.
  Worked example: `rbp + rbx + r12` ⇒ pushes=3 ⇒ `FRAME ≡ 16 ≡ 0
  (mod 16)`; locals+outgoing = 40 ⇒ `FRAME = 48`.
- Outgoing stack arguments are written into the reserved outgoing area
  at `0(%rsp), 8(%rsp), …` *without* further `%rsp` adjustment at the
  call site (no `push` sequences for arguments — they break the
  congruence bookkeeping and are slower). Argument stores happen in an
  order that respects source values still live in registers/stack.
- Over-aligned stack arguments (alignment 16, e.g. `__m128` MEMORY
  spill or `i128` on stack): their offset within the outgoing area
  must preserve alignment given `%rsp ≡ 0`; the outgoing-area layout
  algorithm aligns each stack arg to `min(natural_align, 16)` and pads
  — padding bytes are uninitialized and must never be read by callee.
- Dynamic stack allocation (`alloca`/VLA equivalent), if the language
  ever exposes it, must re-align to 16 after allocation and restore
  in epilogue via saved `%rsp`; **not in v1** — reject, don't improvise.
- Misalignment is not a benign perf issue: `movaps` on a misaligned
  stack slot faults (`#GP`). Any SSE spill/reload of a 16-byte slot
  uses `movaps` only where alignment is proven by the frame layout,
  else `movups`. The frame layouter guarantees 16-alignment for
  `xmm` spill slots so `movaps` is the norm.

### 7.5 Red zone

psABI: the 128 bytes below `%rsp` (the red zone) are reserved for the
current function; signal/interrupt handlers must not clobber it, and
leaf functions may use it for locals without adjusting `%rsp`.

Pirbaba rules:

- **Leaf functions only.** Any function containing a `call` must not
  keep live data below `%rsp` across that call — the callee owns
  everything below its own `%rsp`, red zone included.
- Leaf use is capped at 128 bytes; locals beyond that require a real
  `subq`. The frame layouter decides; the emitter never guesses.
- Code that runs in contexts without the red-zone guarantee must
  disable it: kernel/interrupt code, `-mno-red-zone` equivalent flag.
  Pirbaba exposes this as a target flag (`red_zone: bool` in target
  spec); when off, leaf functions allocate normally. Default on for
  Linux userland SysV target.
- The red zone is **not** zeroed and not a security boundary; locals
  placed there follow the same initialization rules as any local
  (§8). Returning a pointer into one's own red zone is a dangling
  pointer bug the borrow/lifetime checker (sibling slice) must reject
  exactly as for any stack local.
- Interaction with §7.4: red-zone locals do not affect call alignment
  because leaf functions make no calls. A leaf function that later
  gains a call (inlining changes, new code) must be reclassified —
  leaf-ness is computed on final IR, after inlining decisions.

---

## 8. Safety invariants at the ABI seam

These are the Rust-safety analogues this slice owns. Each must have a
test in §10; an invariant without a test is a wish.

1. **No uninitialized padding leaks.** When a `repr(C)` struct with
   padding is passed/returned by value in registers, padding bits in
   the register are unspecified — but Pirbaba must not *read* padding
   as data, and must not let safe code observe padding bytes of a
   struct it constructed (e.g. via transmute-like casts, which safe
   code cannot perform anyway). Where a struct is copied to the stack
   for a MEMORY argument, copying padding bytes is permitted by the
   ABI but the source slot must be fully initialized memory (no
   reading uninitialized stack into the copy — initialize or copy
   field-wise).
2. **Callee-saved restoration on all paths** (§2.2), including early
   returns and panic paths that run destructors.
3. **Alignment never violated** (§7.4) — mechanically checked by an
   emitter assertion in debug builds and by runtime tests calling
   into SSE-using C code (§10.3).
4. **Classification totality:** every FFI-safe type classifies; every
   non-FFI-safe type is rejected with a diagnostic. No type falls
   through to a default class.
5. **No stack probing surprises:** frames larger than a page (4 KiB)
   require stack probing (`probe` sequence touching each page) if
   Pirbaba ever targets split-stack/guard-page environments where
   jumping over the guard page is a security issue; on Linux userland
   with grow-down stacks and guard pages, a single `subq` of > 4 KiB
   followed by a write at the bottom can skip the guard — v1 must
   either probe or cap frame size with a diagnostic. Decision required
   before first release; default to probing for `FRAME > 4096`
   (cheap, correct everywhere). Record the decision in the target spec.
6. **Return-address / control-flow integrity:** do not emit code that
   writes to the saved return address or saved `%rbp` slots; CET
   (`endbr64`) emission is a target flag, default on for Linux x86-64
   where the toolchain expects it — every function entry and every
   indirect-branch target gets `endbr64` when enabled, so IBT-enabled
   systems don't fault on indirect calls into Pirbaba code.

---

## 9. Assembly emission

### 9.1 Why text assembly first

- Correctness leverage: the system assembler encodes instructions,
  resolves relaxations, and generates relocations; Pirbaba v1 bugs
  then live in *what* we emit, not in encoding tables.
- Inspectability: golden tests diff readable text (§10.2); humans
  debug ABI issues from the `.s` file directly.
- Cost: compile-time (assembler+linker invocation) and no control over
  encoding choices. §11.3 budgets this against the Go-compile-speed
  goal and defines when direct object emission becomes necessary.
- The emitter is nevertheless structured as *instruction selection →
  abstract instruction list → text rendering*, so a binary encoder can
  replace the renderer without touching selection. No string-template
  codegen scattered through the compiler: one `emit` module owns all
  syntax.

### 9.2 Syntax and conventions

- GAS **AT&T syntax** (default), `pushq/movq/addq` suffixed forms,
  `%reg`, `$imm`, `disp(%base,%index,scale)` addressing. Intel syntax
  (`.intel_syntax noprefix`) is not used — AT&T is what `objdump -d`
  and psABI examples use, minimizing translation errors when checking
  against references.
- One instruction per line, tab-indented; labels at column 0;
  directives tab-indented. Comments (`#`) only for section banners in
  debug mode — release output carries no comments (determinism, size).
- Local labels: `.L` prefix (assembler-local, not in symbol table),
  numbered monotonically per function (`.L3`, `.L4`, …) from a
  deterministic counter. Function-local naming (`.Lfunc_1`) is
  forbidden if it risks collision across inlined copies — global
  monotonic counter per translation unit.
- Constants: decimal for small immediates, hex for bit masks;
  floating constants go in `.rodata` (§9.3), never as immediates.
- Every file begins with `.text` and ends with
  `.section .note.GNU-stack,"",@progbits` (non-executable stack —
  omitting it yields linker warnings and an executable stack, a
  security regression) and, when CET is on, the
  `.note.gnu.property` x86 feature note the toolchain expects.

### 9.3 Sections and data

| Content | Section | Directives |
|---|---|---|
| code | `.text` (or `.text.<fn>` with function-sections flag) | `.globl/.hidden`, `.type @function`, `.size` |
| read-only constants (FP literals, string bytes, jump tables) | `.rodata` (`.rodata.<name>` mergeable where applicable) | `.align`, `.quad/.long/.byte`, `.string` only for NUL-terminated data that truly is |
| mutable globals, zero-init | `.bss` | `.zero`, `.comm` only for tentative-definition semantics if language requires it (default: no) |
| mutable globals, initialized | `.data` | as `.rodata` |
| thread-local | `.tdata/.tbss` | §9.5 |

- Alignment directives (`.p2align`) precede every function (16-byte,
  `.p2align 4`) and every aggregate constant (its natural alignment).
  Loop-top alignment is an optimization-slice decision; the emitter
  provides the mechanism, policy lives elsewhere.
- Jump tables for `switch`/match: `.rodata`, entries as
  `.long .Lcase - .Ltable` (PC-relative, position-independent) when
  PIC (§9.4), absolute `.quad` only in non-PIC mode.
- String/byte constants are emitted as `.byte` sequences or escaped
  `.ascii` with deterministic escaping — never raw bytes that could
  break assembler parsing or determinism across locales.

### 9.4 PIC, PLT, visibility

- Default code model: **small PIC** (`-fPIC` equivalent) for shared
  libraries and PIE executables, the modern Linux default.
  - Calls to possibly-external functions: `call foo@PLT`.
  - Calls to known-local (hidden/internal) functions: direct
    `call foo`, enabling linker relaxation.
  - Global access: `movq foo@GOTPCREL(%rip), %rax` then dereference;
    local/hidden globals: `leaq foo(%rip), %rax` directly.
  - No absolute 32-bit relocations (`R_X86_64_32S` against externs) in
    PIC mode — the linker errors are the test (§10.3).
- Non-PIC small model (`-fno-pic`, static executables) is a flag, same
  emitter, different relocation spellings; large code model is out of
  scope for v1 (reject with diagnostic if requested).
- Visibility: exported `extern "C"` and `pub` library symbols ⇒
  `.globl` + default visibility; internal symbols ⇒ `.hidden` or
  plain local labels; `#[no_mangle]`-equivalent ⇒ `.globl` with the
  exact source name. `.type` and `.size` on every function/global —
  missing `.size` breaks unwinders and profilers silently.

### 9.5 TLS (emission surface only)

Thread-local access models, emitted per target/link mode:
initial-exec `movq %fs:foo@gottpoff(%rip)`-style sequences,
local-exec `movq %fs:0, %rax; addq $foo@tpoff, %rax`,
global/local-dynamic via `__tls_get_addr@PLT` call (which is a call —
alignment and caller-saved rules apply). V1 requirement: local-exec
and initial-exec correct; dynamic models may initially route through
a runtime helper. The choice is recorded in the target spec, never
guessed per access.

### 9.6 Driver contract

`pirbaba build` (future) pipeline: IR → `.s` per module → system
`cc -c` (assembler) → link via `cc` driver (so crt files, libc, and
linker flags are the platform's problem). Requirements:

- Assembler/linker discovery and error surfacing: if `as`/`cc` rejects
  our output, that is a Pirbaba bug — report it as an internal error
  with the `.s` preserved (`--keep-asm` / temp dir path in message),
  never as a user error.
- `--emit asm` stops after `.s`; `--emit obj` after assembly.
  Both are required for the test strategy in §10.
- Parallelism: modules assemble in parallel (Go-compile-speed goal,
  §11.3); the driver must not serialize on a global lock.

---

## 10. Testing strategy

No test below exists yet. This section is the acceptance test plan;
implementation is done when these pass, not when code merely compiles.

### 10.1 Unit tests (classifier and frame layouter)

Pure functions, table-driven, no assembler needed:

- Classification table: every row of §3.3 and §5.1, plus psABI edge
  cases — union merging, nested structs, arrays of structs, bitfields
  (if FFI exposes them: C bitfield layout is implementation-defined
  beyond psABI basics; default reject bitfields in `repr(C)` until a
  dedicated spec), `struct {}`-equivalents, over-aligned aggregates.
- Register assignment: all-or-nothing rule (§3.1.4) — e.g. five `i64`
  args + one `i128` (i128 must go to stack, freeing nothing, and a
  following `i64` takes `%r9`); SSE exhaustion (9th `f64` to stack);
  interleaved INT/SSE exhaustion independence.
- Frame layout: alignment congruence (§7.4) for all
  `pushes ∈ 0..6 × locals ∈ {0,1,8,40,128,4096}`; red-zone cap
  (§7.5); outgoing-area layout with mixed-alignment stack args.

### 10.2 Golden assembly tests

- Fixed IR inputs ⇒ expected `.s` checked into `tests/golden/`;
  diff failure shows the exact emission change. Goldens are reviewed
  like code — blindly regenerating them defeats the purpose; the
  regeneration command must print a diff for human approval.
- Coverage floor: prologue/epilogue variants (leaf, framed, red-zone,
  callee-saved subsets), call sequences (register-only, stack args,
  sret, variadic with `%al`, PLT vs direct, indirect), returns
  (each §4.1 shape), PIC global access, TLS models, jump tables.

### 10.3 ABI conformance (the decisive tests)

Compile Pirbaba code, link against C code compiled by the system `cc`,
run, compare behavior both directions:

1. **C calls Pirbaba** and **Pirbaba calls C** for: every scalar type,
   structs of §3.3 (by value, both directions), sret returns,
   `i128`, slices via `repr(C)` wrapper, function pointers/callbacks,
   variadic `printf`-style calls (including `%al` correctness with
   0, 1, and 8 vector args — wrong `%al` crashes or garbles FP
   variadic args), 7th–12th stack arguments (alignment + order),
   mixed INT/SSE exhaustion cases from §10.1.
2. **Alignment probe:** C callee asserts `(%rsp % 16) == 8` at entry
   (inline asm) and executes `movaps` on a stack slot; Pirbaba caller
   with varied frame shapes must never trip it. Mirror test: Pirbaba
   callee asserting the same when called from C (validates our
   assumptions, not C's).
3. **Callee-saved probe:** C caller sets `rbx/r12–r15` to sentinels,
   calls Pirbaba functions exercising early returns and panic paths,
   verifies sentinels intact. Mirror with Pirbaba caller / C callee
   to validate our caller-side assumptions.
4. **Red-zone probe:** leaf Pirbaba function using red-zone locals,
   interrupted by a signal whose handler scribbles its own stack;
   locals must survive (validates we rely only on the psABI
   guarantee, and the OS honors it). Non-leaf function must show no
   live data below `%rsp` — verified by golden inspection + a
   callee that deliberately clobbers below its `%rsp`… within its
   own red zone rights.
5. **Differential fuzzing (later):** generate random FFI-safe
   signatures and values, generate matching C and Pirbaba sides,
   compare results. This is the highest-value test in the slice and
   the first to build once basic codegen exists.

### 10.4 Unwind / debug info

- `.cfi_startproc/.cfi_endproc`, `.cfi_def_cfa_offset`,
  `.cfi_offset` for saved `%rbp`/callee-saved, emitted in lockstep
  with prologue/epilogue — the emitter generates CFI from the same
  frame record, never hand-maintained per function.
- Test: `backtrace()`/gdb unwind through Pirbaba frames (including
  leaf/red-zone frames) shows correct call chain; `eu-readelf
  --debug-dump=frames` parses without error.
- DWARF line info (`.file/.loc`) behind a debug flag; variable
  location lists are out of scope for this slice.

### 10.5 What is explicitly not tested here

Optimizer correctness, register-allocation quality, language semantics
— sibling slices own those. This slice's tests must pass with the
optimizer at `-O0` equivalent; ABI correctness must not depend on
optimization level, and §10.3 runs at every opt level once they exist.

---

## 11. Verification of the three charter goals (for this slice)

The charter goals — C speed, Rust safety, Go compile speed — are
program-wide. This slice's contribution and its honest verification:

### 11.1 C speed

- **Claim this slice can support:** ABI overhead parity with C — same
  argument registers, same sret, same alignment, no thunk layers on
  FFI calls, leaf/red-zone and callee-saved discipline identical to
  what `cc -O2` emits. If Pirbaba is slower than C, the cause must be
  findable in instruction selection/allocation, not in the ABI.
- **Verification:** microbenchmarks vs equivalent C (`cc -O2`):
  function-call-heavy workloads (small functions, struct-by-value,
  callbacks through function pointers, FFI call round-trip). Budget:
  call overhead within noise (±2%) of C for identical bodies;
  emitted instruction count for prologue/epilogue/call sequences
  equal to C's for the same frame shape (golden-comparable).
  Benchmarks live in `bench/` (currently empty); results are reported
  with machine, `cc` version, and flags — never as bare numbers.
- **Not claimed:** whole-program C parity; that depends on optimizer
  slices not yet designed.

### 11.2 Rust safety

- **Claim:** safe Pirbaba code cannot trigger ABI-level UB (§8
  invariants); FFI is the explicit `unsafe` boundary, and even there
  classification/layout mismatches are compile errors where checkable.
- **Verification:** §10.1 totality tests (no silent default class),
  §10.3 conformance + fuzzing, alignment/callee-saved/red-zone probes,
  and a negative-test suite: each forbidden FFI type (§6.1) produces
  a diagnostic, not code. Sanitizer cross-check: link Pirbaba output
  with ASan-instrumented C and run §10.3 — catches stack-buffer
  errors at the seam (ASan will not instrument Pirbaba frames; that
  limitation is stated, not hidden).

### 11.3 Go compile speed

- **Claim:** text-assembly emission is simple and fast to generate;
  the risk is assembler+linker time dominating. Budget: Pirbaba
  front/middle/codegen ≤ 50% of wall time on a 10k-line module, with
  assembly parallelized per module (§9.6); end-to-end clean build of
  a hello-world-scale program < 1 s on a typical dev machine
  (target, not measurement).
- **Verification:** timed builds (`hyperfine`-style, cold and warm)
  at three scales (hello, 10k lines, 100k lines multi-module),
  reported with hardware. If `as`/`ld` dominate beyond budget, the
  recorded remedy is direct ELF object emission replacing the text
  renderer (§9.1 structure preserves this option) — a decision made
  on measurements, not preference.
- **Not claimed:** Go-level incremental builds; that is a build-system
  slice. This slice only must not foreclose it (per-module `.s`,
  deterministic output, no global state).

---

## 12. Open questions and future work

1. **Frame pointer default** (§7.3): keep in v1; revisit with
   benchmark data once frameless addressing is tested.
2. **Internal calling convention** (§1.1.2): a private convention
   (more argument registers, e.g. using `%r10/%r11` and extra `xmm`,
   callee-saved caller-saved swap à la GHC/OCaml) could cut call
   overhead for internal calls. Only after §11.1 benchmarks show
   call overhead is the bottleneck, and only behind whole-program
   visibility (no separate compilation surprises). Recorded here so
   the seam (convention as a per-function attribute in IR) is
   designed in from the start.
3. **Windows x64 / AArch64:** target-spec abstraction must carry
   argument registers, red-zone presence, shadow space, and
   classification as data, not hardcoded constants scattered through
   the emitter — even though only SysV x86-64 is implemented.
   AArch64 (AAPCS64) differs in struct passing (HFA/HVA), variadics
   (Darwin vs Linux), and red zone (none; but 16-byte SP alignment
   always). Windows x64: 4 argument registers, 32-byte shadow space,
   no red zone, structs > 8 B by hidden pointer. None of this is
   designed here; the requirement is only that SysV specifics live
   behind the target-spec boundary.
4. **Stack probing decision** (§8.5) and **CET default** (§8.6):
   confirm against the distros/toolchains Pirbaba targets first.
5. **Bitfields in `repr(C)`** (§10.1): reject until specified.
6. **`f80` / AVX-512 vectors** (§5.3–5.4): reject until their slices.

---

## 13. Acceptance criteria for this slice

Implementation of this slice is accepted when **all** hold:

- [ ] Classifier implements §3 exactly; §10.1 unit table passes,
      including all-or-nothing register assignment and union merging.
- [ ] Emitter produces §9-conformant GAS assembly; §10.2 goldens pass
      and are human-reviewed; output is byte-deterministic across runs.
- [ ] §10.3 conformance suite passes both directions (C↔Pirbaba) for
      scalars, §3.3 structs, sret, `i128`, callbacks, variadics
      (`%al` ∈ {0,1,8}), and stack arguments; alignment,
      callee-saved, and red-zone probes pass.
- [ ] Forbidden FFI types (§6.1, §5.3, §5.4) are compile errors with
      diagnostics; no silent lowering anywhere in §5.
- [ ] `.cfi` unwinds correctly through framed and leaf functions
      (§10.4); `.note.GNU-stack` present; no executable stack.
- [ ] §11 benchmarks/timings are measured and reported with machine
      and toolchain versions; budgets met or deviations explained with
      a recorded decision (e.g. direct object emission scheduled).
- [ ] Red-zone, CET, PIC, and frame-pointer policies are target-spec
      flags with the defaults stated here, each covered by at least
      one golden or conformance test.

Until then: **this document is a design, and Pirbaba has no x86-64
code generator.** Any status report must say so in those words.
