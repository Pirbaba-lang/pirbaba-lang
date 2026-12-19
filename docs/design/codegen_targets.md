# 50 — Codegen Targets v2: Target Abstraction

> **Status: SPEC / DESIGN ONLY — UNIMPLEMENTED.**
> No target abstraction, code generator, assembler, object writer, or linker
> driver described in this document exists yet. Nothing here is a claim that
> Pirbaba compiles to x86-64, AArch64, RISC-V, or WebAssembly today.
> Every table row marked *planned*, *later*, or *rejected* must be read
> literally. This document defines the contract future code must satisfy
> and the tests that must pass before any of it may be called implemented.
>
> Charter anchors: trilingual 1:1:1 (English = Bangla script = Banglish,
> including diagnostics), fast as C (measured vs `gcc -O2`, geomean, no
> claim without numbers), memory-safe as Rust, compile-time fast as Go,
> x86-64 assembly bootstrap seed, self-hosting endgame, accurate over volume.

---

## 1. Purpose and non-goals

### 1.1 Purpose

Define one target abstraction through which all code generation flows, so that:

1. **x86-64 ships first** and is proven correct, fast, and ABI-compatible
   before any second target is attempted.
2. **AArch64, RISC-V, and WebAssembly are added later** by implementing the
   same abstraction — not by forking the frontend, IR, or semantics.
3. **No silent miscompilation, ever.** If a target cannot implement a
   construct with exactly the language's semantics, compilation stops with
   a precise diagnostic. It never approximates, truncates, ignores, emits a
   placeholder, or quietly produces code with different meaning.
4. Language semantics are **target-independent**. The same source program
   has the same meaning on every supported target, except where the spec
   explicitly exposes target facts (pointer width, endianness) through
   named, queryable constants — never through accidental backend leakage.

### 1.2 Non-goals (explicitly out of scope for this slice)

- Choosing the final backend technology (hand-written encoder vs. LLVM vs.
  Cranelift) — §11 defines the decision criteria and the boundary that
  keeps all options open; it does not pre-decide.
- Instruction scheduling, register-allocation algorithm, and optimization
  passes, except where they touch target correctness.
- GPU, DSP, 8/16-bit microcontrollers, and 32-bit x86/ARM. Adding any of
  these is a new spec, not a flag flip.
- JIT compilation. Ahead-of-time object/executable emission only.
- Binary compatibility promises for *unstable* Pirbaba-internal ABI.
  Only the C ABI boundary (§5.4) is a stability commitment.

---

## 2. The no-silent-miscompile law

This is the central rule of the slice. Everything else is mechanism.

> **Law:** For every (construct × target × feature-set) combination, the
> compiler either (a) emits code provably implementing the specified
> semantics, or (b) fails compilation with a diagnostic naming the
> construct, the target, and the reason. There is no third outcome.

### 2.1 Forbidden behaviours

Each of the following is a **bug of the highest severity**, on par with a
memory-safety hole, and must have a regression test once code exists:

| # | Forbidden behaviour | Example |
|---|---|---|
| F1 | Silent truncation / narrowing | `i128` arithmetic on a target without a lowering path quietly becomes `i64`. |
| F2 | Silent ignoring | An attribute, intrinsic, or `unsafe` asm block for another arch is dropped instead of rejected. |
| F3 | Semantic substitution | Division-by-zero traps on x86-64 but returns 0 on AArch64, leaking hardware behaviour instead of implementing language semantics (§6.3). |
| F4 | Placeholder emission | Emitting `nop`, `ud2`/`brk`/`unreachable`, a zero return, or an empty function body for an unimplemented construct and reporting success. |
| F5 | Approximation | Floating-point contraction, reassociation, or reduced-precision math enabled by a target default without a language-level opt-in. |
| F6 | Partial artifact on failure | Leaving a stale or half-written `.o`/executable that a build script could mistake for success (§7.4). |
| F7 | Host leakage | Codegen decisions (pointer width, endianness, alignment, `usize`) taken from the *host* when cross-compiling. |
| F8 | Fallback target | Unknown `--target` silently treated as host target. |
| F9 | Capability assumption | Emitting AVX-512 / SVE / RVV / Wasm-SIMD instructions because the *build* machine supports them, without the user selecting that feature level. |
| F10 | ABI drift | Struct layout, enum discriminant size, or calling convention differing between two compilations of the same target, or between Pirbaba and C at an `extern "C"` boundary, without a diagnostic. |

### 2.2 Three capability states — never conflated

Every target capability is in exactly one state, queryable in code and in
`pirbaba --print target-capabilities` (planned):

- **`supported`** — implemented, tested (§9), may be emitted.
- **`unsupported`** — the target *cannot* do this (e.g. raw pointers into
  host memory on Wasm, inline x86 asm on RISC-V). Diagnostic says so and
  suggests the portable alternative if one exists.
- **`unimplemented`** — the target *could* do this, Pirbaba just hasn't
  built it yet (e.g. SVE vectors, Wasm threads). Diagnostic says
  "not yet implemented for target X", never "unsupported", so users and
  the roadmap can tell physics from backlog.

Collapsing `unimplemented` into `unsupported` (or worse, into silent
success) is forbidden. The distinction is also what keeps this document
honest: today, **every** capability of every target is `unimplemented`.

### 2.3 Diagnostics contract

Every target-related failure is a normal Pirbaba diagnostic, which under
the charter means **trilingual 1:1:1** — same code, same meaning, in
English, Bangla script, and Banglish; no language gets a vaguer message.

Required fields:

1. **Stable error code** from the reserved range `E0500`–`E0599`
   (table in §7.2). Codes are never reused for a different meaning.
2. **Source span** of the construct that cannot be lowered (or the CLI
   flag, for target-selection errors).
3. **Target triple** as resolved (§3), not as typed.
4. **Capability state** (§2.2) and the missing feature by name.
5. **Remedy** where one exists: a different target, a feature flag, a
   portable rewrite, or "wait / file an issue" for `unimplemented`.
6. **Exit status non-zero**, and no output artifact (§7.4).

Illustrative only (no such diagnostic exists yet):

```text
error[E0510]: inline assembly for `x86_64` cannot be compiled for target `aarch64-unknown-linux-gnu`
  --> src/fast.prr:14:5
   |
14 |     asm!("rdtsc", ...)
   |     ^^^^^^^^^^^^^^^^ this asm block is x86_64-specific
   = note: capability `inline-asm/x86_64` is unsupported on `aarch64-unknown-linux-gnu`
   = help: gate it with `#[cfg(target_arch = "x86_64")]` and provide an aarch64 path,
           or use the portable `std::time::counter()` intrinsic
```

The Bangla and Banglish renderings of `E0510` must carry the same code,
span, target, and help — translation is part of acceptance (§10), not a
later polish pass.

---

## 3. Target identity: triples, parsing, resolution

### 3.1 Triple grammar

A target is identified by a canonical triple:

```text
<arch>-<vendor>-<os>-<env>
```

- `arch`: `x86_64` | `aarch64` | `riscv64` | `wasm32` (later: `wasm64`)
- `vendor`: `unknown` unless a real vendor ABI difference exists
- `os`: `linux` | `windows` | `macos` | `none` | `wasi` (Wasm only)
- `env`: `gnu` | `musl` | `msvc` | `eabi` | *(empty where meaningless)*

Examples (planned names, none accepted by any binary today):

```text
x86_64-unknown-linux-gnu        <- first target, the bootstrap host
x86_64-unknown-linux-musl       <- later, same arch, different libc
aarch64-unknown-linux-gnu       <- later
riscv64-unknown-linux-gnu       <- later (RV64GC baseline, §4.3)
wasm32-unknown-unknown          <- later (no OS; host imports only)
wasm32-wasip1                  <- later (WASI preview 1; name to confirm)
```

### 3.2 Parsing rules

1. **Exact match against a registry.** The set of known triples is an
   explicit list in code, not a free-form parser that invents targets.
   `x86_64-unknown-linux-gnuu`, `arm64-...`, and `x64-...` are errors
   (`E0501`) with a "did you mean" suggestion — never aliases silently
   accepted, because aliases make build logs lie about what was built.
   (If an alias is ever wanted, it is added to the registry explicitly
   and `--print target` shows the canonical form.)
2. **No host default by stealth.** With no `--target`, the target is the
   host triple and the compiler prints it in verbose mode; the moment
   `--target` is given, *nothing* is inherited from the host (F7).
3. **Arch/OS/env are separate axes.** Code must never test
   `target == linux` when it means `arch == x86_64`, nor assume
   `aarch64` implies a particular OS. The abstraction exposes each axis
   separately (§5.1) and `cfg` (§8) mirrors that.
4. **Feature level is not part of the triple.** CPU features
   (`-C target-cpu=`, `-C target-feature=`) are orthogonal (§4.5), so
   `x86_64-unknown-linux-gnu` + `+avx2` is one target with a raised
   feature floor, not a new target. The effective feature set is printed
   in verbose mode and recorded in object metadata (§5.7).

### 3.3 Resolution pipeline

```text
--target string
  -> registry lookup            (E0501 unknown / E0502 malformed)
  -> TargetInfo construction    (arch, OS, env, data layout, ABI)
  -> feature-set resolution     (baseline ∪ requested − disabled; E0503
                                 on contradiction, e.g. -sse2 on x86_64
                                 where SSE2 is part of the baseline ABI)
  -> capability table           (§2.2 states for this exact combination)
  -> sysroot / linker discovery (E0504 if cross sysroot missing — never
                                 silently link against host libraries)
```

Every step can fail; every failure is a diagnostic; no step guesses.

---

## 4. Target roster and ordering

### 4.1 Phase order (binding)

| Phase | Target | Why here | Exit gate |
|---|---|---|---|
| **T0** | `x86_64-unknown-linux-gnu` | Bootstrap host; assembly seed lives here; charter's C/Rust/Go measurements happen here. | §10.1 |
| T1 | `x86_64-unknown-linux-musl` | Same codegen, proves OS/libc axis is truly separate; static binaries. | §10.2 |
| T2 | `aarch64-unknown-linux-gnu` | First real second arch: different register file, calling convention, memory model. Proves abstraction. | §10.2 |
| T3 | `wasm32-unknown-unknown`, then WASI | No registers, structured control flow, linear memory — the stress test that the IR isn't secretly x86-shaped. | §10.2 |
| T4 | `riscv64-unknown-linux-gnu` | Clean RISC, compressed instructions, explicit atomics; embedded `none` variant possible after. | §10.2 |
| T5+ | Windows x64 (`x86_64-pc-windows-msvc`), macOS (x86_64 + aarch64) | Different ABI/object format/unwind per OS; deliberately *after* the arch abstraction is proven, so OS work doesn't masquerade as arch work. | §10.2 |

Ordering rationale: one new axis at a time. T1 changes libc only. T2
changes arch only (same OS family). T3 changes the execution model.
T5 changes OS ABI/object format. A failure in a phase therefore points
at exactly one axis — the same discipline as the no-silent-miscompile
law, applied to the roadmap. **No phase starts until the previous
phase's exit gate passes**; in particular, no AArch64 code is written
while x86-64 still miscompiles anything silently.

### 4.2 x86-64 first: baseline definition (T0)

- **ABI:** System V AMD64 (Linux). Windows x64 ABI is a different target
  (T5), never a flag on this one — different register roles, shadow
  space, unwind, and object format (COFF vs ELF).
- **Baseline ISA:** x86-64-v1 (SSE2 guaranteed). This is the default
  feature floor; code emitted without explicit feature flags must run on
  any x86-64 CPU. Raising the floor is opt-in (§4.5).
- **Data layout:** LP64 — `i8/i16/i32/i64` natural alignment, pointers
  64-bit, `usize`/`isize` 64-bit, little-endian, stack 16-byte aligned
  at call sites, 128-byte red zone respected (and *not* used across
  calls/signals in ways SysV forbids).
- **Code model:** small (32-bit signed displacements) by default;
  `medium`/`large` only via explicit flag, with `E0511` if a program
  outgrows the selected model — never silent relocation truncation.
- **PIC:** position-independent code for shared libraries and PIE
  executables by default; `-C relocation-model=static` is explicit.
  GOT/PLT generation is part of codegen correctness, tested in §9.
- **TLS:** initial-exec / local-dynamic / global-dynamic / local-exec
  models selected by linkage kind, matching C compiler behaviour at the
  `extern` boundary; wrong model = link or runtime failure, so the
  choice is specified here, not left to backend taste.
- **Unwind:** DWARF `.eh_frame` with correct CFI for every function,
  including leaf functions and functions with no frame pointer. Broken
  unwind is a miscompile (panics/backtraces through Pirbaba frames must
  work), not a debug-info nicety.
- **Atomics:** lock-prefixed / `xchg` lowerings with the memory ordering
  the language promises (§6.4); x86's strong model must not be used as
  an excuse to emit weaker code on other targets later.

### 4.3 Later targets: baseline definitions (design targets, unimplemented)

**AArch64 (T2).** AAPCS64, LP64, little-endian (big-endian `aarch64_be`
is a separate future target, not a flag). Baseline ARMv8-A + NEON/ASIMD
(mandatory in the profile). SVE/SVE2, PAC (pointer authentication), and
BTI are opt-in feature levels; emitting PAC instructions without the
flag, or ignoring a request for them, are both errors (F9/F2).
Weak memory model: acquire/release must emit real barriers/`ldar`/`stlr`
— this is where "works on x86" bugs go to die, and §9 tests for it.

**RISC-V (T4).** RV64GC baseline (IMAFDC + Zicsr/Zifencei), LP64D psABI
(double-precision FP in registers), little-endian. Compressed (C)
instructions on by default per baseline. Vector (RVV), bitmanip, and
crypto extensions are opt-in feature levels. No red zone; no condition
flags; division-by-zero and overflow return defined values in hardware
(§6.3 normalization applies). Bare-metal `riscv64-unknown-none-elf` is
a possible follow-on, gated on a `no_std` story existing at all.

**WebAssembly (T3).** `wasm32` first: 32-bit pointers, linear memory,
structured control flow only, no registers/stack machine exposed to the
IR, no raw host pointers, no inline asm (capability `unsupported`, §2.2),
no threads/atomics and no SIMD unless the corresponding Wasm proposal
is explicitly enabled *and* implemented — each proposal is its own
capability row, never bundled into "Wasm support". `wasm32-unknown-unknown`
(host imports only) before WASI, so the OS axis is proven separately
again. Function pointers are table indices; taking the address of a
function, `usize` width, and null representation follow Wasm rules and
are exposed via `cfg`/constants, not hidden. Exceptions proposal:
`unimplemented` until designed; panics lower to `unreachable` trap only
where the language spec says panic = abort for this target, stated in
user docs, never silently different from native unwind semantics.

### 4.4 What "support" for a target means

A target is **supported** only when all of these hold; anything less is
labelled `experimental` in `--print targets` and in docs:

1. Full language test suite passes *executed on that target* (§9.3),
   not merely cross-compiled.
2. C ABI differential tests pass (§9.4).
3. Unsupported/unimplemented diagnostics exist for every capability gap
   (§2) — a target with silent gaps is not experimental, it is broken.
4. Performance and compile-time numbers published per §10.3 (native
   targets) or size/startup numbers (Wasm).
5. Debug info (DWARF / Wasm name section + DWARF) sufficient for a
   debugger backtrace with Pirbaba frames.

### 4.5 CPU feature levels

- Named levels per arch (e.g. x86-64-v1…v4, ARMv8.0…8.5, RV64GC + named
  extensions) plus individual `+feature`/`-feature` toggles.
- Disabling a baseline-ABI feature (SSE2 on x86-64, NEON on AArch64,
  D on RV64GC-LP64D) is `E0503`, because the ABI itself depends on it.
- `target-cpu=native` is allowed **only** for host-target builds and is
  recorded in output metadata; using it while cross-compiling is `E0505`
  (it would bake the build machine into the artifact — F7/F9).
- Runtime feature detection (if/when multiversioning exists) is a
  separate spec; until then, one binary = one feature floor, stated
  plainly.

---

## 5. The abstraction

### 5.1 `TargetInfo` — the single source of target truth

Frontend, IR, and codegen read target facts **only** through `TargetInfo`.
No module may match on triple strings, read host `cfg`, or hardcode
"pointers are 64-bit". Sketch (design intent, not existing code):

```text
TargetInfo {
  triple:        canonical Triple { arch, vendor, os, env }
  pointer_bits:  64 | 32
  endian:        little | big
  data_layout:   sizes/alignments for every primitive + aggregates rule
  abi:           CallingConv descriptor (§5.4)
  features:      resolved feature set (§4.5)
  capabilities:  map Capability -> supported|unsupported|unimplemented
  object_format: ELF | COFF | Mach-O | Wasm
  linker:        flavour + default args + sysroot policy (§5.6)
  unwind:        DWARF | SEH | Wasm-trap | none-bare-metal
  tls_model:     per linkage kind (§4.2)
  code_model:    small | medium | large | (Wasm: n/a)
  relocation:    pic | pie | static
  stack:         alignment, red zone size, growth direction,
                 stack-probe policy, guard expectations
  atomics:       max lock-free width, ordering lowerings (§6.4)
  float:         IEEE-754 widths present, FMA presence, denormal policy,
                 rounding-mode control availability
}
```

Rules:

- `TargetInfo` is immutable after resolution (§3.3) and passed
  explicitly; no global "current target" mutable state. (This is what
  makes compiling for two targets in one process — e.g. build scripts
  vs. final artifact — safe by construction.)
- Every field is total: a target definition that omits a field does not
  compile. There are no defaults inherited from x86-64. A new target
  author must answer every question in §5.1 explicitly; "same as x86"
  must be written out, so it can be reviewed and be wrong visibly.
- Backend-internal types (LLVM `TargetMachine`, Cranelift `TargetIsa`,
  hand-written register enums) never leak above the codegen boundary
  (§11). Frontend and IR see only `TargetInfo` and capability queries.

### 5.2 Layers

```text
source (.prr)
  -> frontend            target-aware ONLY via cfg + TargetInfo constants
  -> typed IR            target-independent semantics (§6)
  -> legalization        per-target type/op lowering; E051x on gaps
  -> instruction select  per-arch; capability-checked intrinsics/asm
  -> encoding            per-arch encoder (or backend, §11)
  -> object emission     ELF/COFF/Mach-O/Wasm + relocations + debug/unwind
  -> link                driver invokes system linker / wasm-ld (§5.6)
```

Each layer may reject; no layer may "fix up" an earlier layer's output by
changing meaning. Legalization is where most `E051x` diagnostics
originate, and it must retain source spans from IR so diagnostics point
at user code, not at compiler internals.

### 5.3 Data layout and type legalization

- Primitive sizes/alignments come from `data_layout`; struct layout
  algorithm (field ordering = declaration order, padding rules, packed
  structs as explicit opt-in) is language-specified and identical across
  targets *given the same primitive alignments* — where alignments
  differ (e.g. `i64` on wasm32, `f128` anywhere), layout differs and is
  observable only through specified queries (`size_of`, `align_of`,
  `offset_of`), never through unspecified behaviour.
- `i128`/`u128`: supported on x86-64 via register pairs/libcalls with
  exact semantics; on targets without a lowering path it is
  `unimplemented` (`E0512`), never truncated (F1). Same rule for
  `f16`/`f128`, wide vectors, and oversized atomics.
- Vectors: fixed-width SIMD types legalize to the target's registers or
  to scalar sequences **with identical semantics** (including NaN and
  lane-order behaviour); if identical semantics cannot be guaranteed,
  `E0513`. Scalable vectors (SVE/RVV) are a separate type family, not a
  flag on fixed vectors.
- Enums: discriminant size/representation is specified per `repr`;
  default repr may differ by target only where the spec says so, and
  `extern "C"` enums follow the C ABI of the target exactly (§5.4).

### 5.4 Calling conventions and the C ABI boundary

- Internal Pirbaba calling convention: compiler's choice, may change
  between versions, may differ per target — but must be *one* convention
  per target, documented in the target definition, and identical across
  separately compiled Pirbaba objects of the same compiler version.
  Mismatched-version objects are rejected at link time via object
  metadata (§5.7), not mislinked.
- `extern "C"`: exactly the platform C ABI — SysV AMD64 (T0), AAPCS64
  (T2), RV64 LP64D psABI (T4), Wasm host-import conventions (T3),
  Windows x64 (T5). Classification of aggregates (register vs. stack,
  eightbyte rules on x86-64, HFA/HVA on AArch64, etc.), varargs
  (register save area on x86-64, stack-only on AArch64/RISC-V),
  `sret`/`byval`-equivalents, and return-value rules are implemented
  per ABI spec and proven by differential tests against C (§9.4) —
  not by eyeballing assembly.
- Varargs *definition* in Pirbaba (as opposed to calling C varargs) is
  its own capability row; if unimplemented on a target, `E0514`.
- Function pointers, closures, and trait-object vtables have specified
  representations per target; none may assume code and data pointers
  are interchangeable (Wasm, and Harvard-ish bare metal later).

### 5.5 Intrinsics and inline assembly

- Intrinsics are capability-gated by name: `std::arch::x86_64::*`
  intrinsics on AArch64 are `E0510`-class errors, not no-ops (F2).
  Portable intrinsics (atomics, `sqrt`, bit tricks) must exist on every
  supported target with identical semantics, or be absent from the
  portable namespace.
- Inline asm: per-arch syntax, register constraints named per arch,
  clobber/options model specified once, semantics per target. An asm
  block for the wrong arch is `unsupported`; asm on Wasm is
  `unsupported` with a pointer to host imports. Asm is `unsafe`, and
  the safety contract (what the compiler assumes about registers,
  flags, stack, memory) is written per target before asm ships there.
- Target-specific `#[cfg]`-gated code that is compiled *out* is not
  type-checked for the other target — but CI/test matrix (§9.5) must
  build every supported target so cfg'd code cannot rot silently.

### 5.6 Linker driver and sysroot

- Pirbaba drives the system linker (`cc`/`ld.lld`/`wasm-ld` as
  appropriate per target); it does not ship its own linker in this
  slice. The exact linker command is printed in verbose mode — link
  failures must be reproducible by hand.
- Cross-compiling requires an explicit sysroot (`--sysroot` or target
  config); missing sysroot is `E0504`. Linking a cross artifact against
  host libraries by accident is F7 and must be structurally prevented
  (library search paths derive from sysroot + target, never host paths).
- Linking is part of correctness: undefined symbols, relocation
  overflow, and TLS-model mismatches surface as Pirbaba diagnostics
  wrapping the linker error with target context, exit non-zero, no
  artifact (F6).

### 5.7 Object metadata and determinism

Every object records: canonical triple, feature set, compiler version,
internal-ABI version, code/relocation model. The linker driver verifies
compatibility of Pirbaba objects before invoking the system linker;
mismatch is `E0515`, not a best-effort link.

**Determinism:** same source + same target + same flags ⇒ byte-identical
object, on any host. No timestamps, absolute paths, host names, or
hash-map iteration order in output. This is testable (§9.2) and is a
prerequisite for trustworthy caching and for the compile-speed claims
in §10.3.

---

## 6. Semantic normalization: where targets must NOT leak

The IR defines semantics; backends implement them. Known divergence
points, each requiring an explicit lowering decision and a test:

### 6.1 Integers
Overflow: language-defined (checked / wrapping / saturating per operator
and build mode) — identical on all targets; hardware flags (x86 `OF`,
AArch64 none, RISC-V none) are implementation detail. Shifts by ≥ width,
`INT_MIN / -1`, and negation of `INT_MIN` follow language spec, with
explicit checks where hardware would trap or differ.

### 6.2 Floating point
IEEE-754 binary32/binary64 semantics; NaN propagation, signed zero,
denormals, and rounding mode per language spec. FMA contraction only
where the language or an explicit flag allows it (F5) — a target with
FMA must not produce different results from one without, in default
mode. x87 excess precision is forbidden outright (SSE2 baseline, §4.2,
exists partly to make this moot). `f16`/`f128`: §5.3 rule.

### 6.3 Division and remainder
Language spec decides divide-by-zero and overflow behaviour (panic,
defined value, or UB-in-`unsafe` — to be fixed by the language spec,
not here). Whatever it decides, codegen emits the checks needed on
*every* target: x86 traps in hardware, AArch64/RISC-V return defined
values, Wasm traps. None of these is allowed to become the semantics
by default (F3).

### 6.4 Atomics and memory ordering
Language memory model (to be specified with the concurrency slice;
assumed Rust-like: relaxed/acquire/release/acq-rel/seq-cst) lowers per
target: x86 lock-prefixed + `mfence` where required, AArch64
`ldar`/`stlr`/barriers, RISC-V `lr/sc` or AMO + `fence`, Wasm atomics
only under the threads proposal capability. A target that cannot
provide a requested ordering/width emits `E0516` or a lock-based
fallback **only if** the fallback is semantically identical including
progress guarantees being documented — otherwise error. Volatile
accesses are never optimized, merged, or invented, on any target.

### 6.5 Stack, recursion, and probes
Stack overflow behaviour, guard pages, and stack-probe emission
(`-fstack-clash-protection`-equivalent) are per-target policies stated
in `TargetInfo`. Large stack frames without probes on a target that
needs them are a miscompile (silent guard-page skip), so probe policy
is part of acceptance, not hardening garnish. Red zone (x86-64 SysV)
vs. none (AArch64/RISC-V/Wasm/Windows) is respected by codegen and by
the inline-asm contract (§5.5).

### 6.6 Panics, unwind, and FFI boundaries
Panic strategy (`unwind` vs `abort`) is per-target-build configuration,
printed in verbose mode. Unwinding through `extern "C"` frames follows
platform rules; a Pirbaba panic crossing a C frame that cannot unwind
is `abort`, specified, never UB-by-accident. Wasm trap-as-panic (§4.3)
must be documented as observably different (no destructors run) wherever
Wasm is presented as supported.

### 6.7 Endianness, alignment, unaligned access
All planned targets are little-endian; the abstraction still carries
`endian` explicitly so a future big-endian target is an addition, not a
refactor, and so byte-order intrinsics have specified semantics now.
Unaligned loads/stores: language-level unaligned access only via
explicit API; codegen must not emit unaligned instructions the target
forbids (or that are catastrophically slow without the user asking),
and must not assume alignment the type doesn't guarantee.

---

## 7. Diagnostics catalogue and failure behaviour

### 7.1 Principles
§2.3 fields, trilingual, stable codes, span-accurate, remedy included.
Diagnostics are snapshot-tested (§9.2) in all three languages.

### 7.2 Reserved codes `E0500`–`E0599` (planned allocation)

| Code | Meaning |
|---|---|
| E0501 | Unknown target triple (with did-you-mean) |
| E0502 | Malformed target triple |
| E0503 | Feature contradiction (disabling baseline ABI feature; conflicting toggles) |
| E0504 | Cross sysroot / target libraries not found |
| E0505 | `target-cpu=native` (or host feature probing) while cross-compiling |
| E0510 | Arch-specific intrinsic / inline asm on wrong target (`unsupported`) |
| E0511 | Code-model / relocation range exceeded |
| E0512 | Type not legalizable on target (`i128`, `f128`, …) — state named |
| E0513 | Vector/SIMD operation not legalizable with identical semantics |
| E0514 | Varargs definition / ABI feature not available on target |
| E0515 | Object metadata mismatch (triple/features/ABI version) at link |
| E0516 | Atomic width/ordering not providable on target |
| E0517 | TLS / PIC / relocation model unsupported for this target+linkage |
| E0518 | Linker failure (wrapped, with command line and target context) |
| E0519 | Capability `unimplemented` on this target (generic; prefer specific) |
| E0520 | Security mitigation requested but not available (CET/PAC/BTI/stack-protector class) — never silently dropped (F2) |

New codes are appended, never recycled. `E0519` exists so that "we
haven't built it" always has an honest diagnostic ready *before* the
feature is attempted — the absence of a specific code must never become
an excuse for silent success.

### 7.3 Warnings vs. errors
Anything that changes program meaning is an error, full stop. Warnings
are reserved for meaning-preserving observations (e.g. feature level
above baseline reducing portability). There is no
`--allow-silent-miscompile`-style flag, and no warning may be the only
signal that semantics were approximated.

### 7.4 Artifact atomicity
Outputs are written to a temporary path and renamed into place only on
full success (compile + link). On any error: non-zero exit, temporary
removed, and a pre-existing output at the destination is **left
untouched but reported** ("previous artifact at X was not updated") so
build systems cannot mistake stale success for fresh success (F6).

---

## 8. Conditional compilation surface

`cfg` keys exposed to source (values from `TargetInfo`, §5.1):

```text
target_arch = "x86_64" | "aarch64" | "riscv64" | "wasm32"
target_os   = "linux" | "windows" | "macos" | "none" | "wasi"
target_env  = "gnu" | "musl" | "msvc" | ""
target_pointer_width = "64" | "32"
target_endian = "little" | "big"
target_feature = "avx2" | "neon" | ...   (resolved feature set, §4.5)
target_has_atomic = "8" | "16" | "32" | "64" | "128"  (lock-free widths)
```

Rules: unknown `cfg` key or value is an error (typos in cfg are silent
miscompiles waiting to happen — F2); `cfg` evaluation happens after
target resolution; constants like `usize::BITS` derive from
`TargetInfo`, never from host. Trilingual surface: `cfg` keys/values are
identifiers and follow the charter's 1:1:1 keyword/type/builtin rule —
the Bangla/Banglish spellings, if any, are defined by the language spec
slice, and this document requires only that whatever is defined maps
1:1:1 with no subset.

---

## 9. Test plan

No target is "implemented" by writing code; it is implemented by passing
these. Tests are specified now so the abstraction is designed to be
testable, and so "done" cannot be redefined later to fit whatever got built.

### 9.1 Unit tests (per target definition)
- Triple registry: every registered triple resolves; near-miss strings
  produce `E0501` with correct suggestion; no alias resolves.
- `TargetInfo` totality: constructing each target fills every field
  (§5.1); capability table has an explicit state for every capability.
- Feature resolution: baseline, named levels, toggles, contradictions
  (`E0503`), native-while-cross (`E0505`).
- Data layout: size/align/offset tables for primitives and representative
  aggregates, checked against the platform C compiler's answers.

### 9.2 Golden and snapshot tests
- Assembly/object golden files for a fixed corpus of functions per
  target (reviewed diffs only; a golden change without explanation is a
  failed review, not a re-bless).
- Diagnostic snapshots for every `E05xx` code, in English, Bangla, and
  Banglish (§7.1).
- Determinism: build the corpus twice, on different hosts/directories,
  byte-compare objects (§5.7).
- Encoder round-trip fuzzing (where hand-written): random valid
  instructions encode → disassemble (system `objdump`/`llvm-objdump`)
  → same instruction; random bytes never crash the encoder/decoder.

### 9.3 Execution tests
- Full language + std test suite **run** on each supported target:
  native for x86-64; real hardware or faithful emulation (QEMU user-mode
  minimum, hardware before "supported" per §4.4) for AArch64/RISC-V;
  a spec-compliant Wasm runtime (e.g. Wasmtime) plus WASI host for Wasm.
- Semantic-normalization corpus (§6): division edge cases, overflow,
  FP NaN/denormal/FMA-contraction, atomics ordering litmus tests,
  unaligned access, stack-overflow behaviour — same expected results on
  every target, by construction of the test.
- Miscompile regression corpus: every F1–F10 incident ever found gets a
  permanent test asserting either correct output or the exact diagnostic.

### 9.4 ABI differential tests (vs. C)
For each native target: generate C and Pirbaba counterparts exercising
`extern "C"` calls in both directions — scalars, aggregates of every
classification class, varargs, callbacks, TLS variables, `long double`
equivalents where they exist — compile C with the platform compiler,
link together, run, compare. This is the proof for §5.4; assembly
eyeballing is not.

### 9.5 Matrix discipline
Every change builds/tests all *supported* targets plus
compile-only checks for *experimental* ones, so `cfg`-gated code (§5.5)
and the abstraction itself cannot rot. Cross-compiled artifacts are
never executed on the build host as a "test" (F7 in test form).

### 9.6 Performance tests
Per §10.3. Benchmarks run on the target, with the target's feature
floor stated; a benchmark that only passes with `native` features is
reported as such.

---

## 10. Acceptance criteria

### 10.1 T0 exit gate — x86-64 Linux (all required)

1. §9.1–9.5 pass for `x86_64-unknown-linux-gnu`.
2. Zero known silent miscompiles; F1–F10 each covered by at least one
   test asserting correct-code-or-diagnostic.
3. Every capability row is `supported` or has a working `E05xx`
   diagnostic in all three languages — no row is blank.
4. C ABI differential suite (§9.4) green against `gcc` and `clang`.
5. Determinism (§5.7) verified; artifact atomicity (§7.4) verified by
   failure-injection tests.
6. Performance + compile-time report published per §10.3.
7. Docs state plainly what is `unimplemented` (expected at T0: other
   targets, Windows/macOS, SVE/RVV/Wasm anything, multiversioning).

### 10.2 Later-target exit gate (each of T1–T5)

Same list, for that target, plus: semantic-normalization corpus (§9.3)
produces identical results to x86-64; execution on real hardware (or,
for Wasm, two independent runtimes) before the word "supported" is used
(§4.4); feature-floor and capability table published.

### 10.3 C / Rust / Go criteria (charter measurements)

Measured, never asserted. Methodology fixed here so numbers stay honest:

| Axis | Baseline | Criterion to claim parity | Notes |
|---|---|---|---|
| Runtime speed ("fast as C") | `gcc -O2` (and `clang -O2` reported alongside) | Geomean within **5%** of `gcc -O2` across the benchmark suite, no single benchmark >25% slower without a written explanation | Same algorithm, same feature floor, same machine; suite covers integer, FP, memory, branchy, and call-heavy code. Charter: geomean reported, no claim without numbers. |
| Memory safety ("safe as Rust") | Rust's guarantees as the reference bar | No target-specific escape: codegen must not weaken bounds checks, ownership, or `unsafe` boundaries on any target; F-class bugs (§2.1) count as safety bugs | A faster lowering that drops a check is a miscompile, not an optimization. |
| Compile speed ("fast as Go") | `go build` on comparable programs; `rustc -O` reported as the cautionary bound | Clean-build wall time within **2×** of Go on the suite at T0, trending to parity; incremental/rebuild numbers reported separately | Determinism (§5.7) and no-host-leakage rules must hold at that speed; caching may not skip capability checks. |
| Code size | `gcc -O2`, `rustc -O`, `go build` | Reported per benchmark; >2× C size requires explanation | Especially binding for Wasm (download size) and future bare-metal. |
| Cross-compilation | Go's `GOOS/GOARCH` ease as the bar; Rust's target tiers as the honesty model | One flag (`--target`), explicit sysroot only where unavoidable, `E0504` instead of host-library accidents; supported/experimental labelling as strict as Rust's tier definitions (§4.4) | Go proves users expect this to be boring; Rust proves labelling must be honest. Pirbaba must be both. |
| Diagnostics | Rust's diagnostic quality as the bar | Every `E05xx` meets §2.3 in three languages; snapshot-tested (§9.2) | C's "undefined behaviour, no diagnostic" is the anti-model this slice exists to reject. |

Failing a criterion does not block shipping a phase; **claiming** parity
without meeting it does. Reports publish the numbers either way.

---

## 11. Backend decision boundary (open decision, criteria fixed)

Options: (a) hand-written encoder/codegen per arch (fits the assembly
bootstrap ethos, full control, most work, highest miscompile risk),
(b) LLVM (all targets incl. Wasm, mature ABI/unwind/debug, heavy
dependency, compile-time cost vs. Go criterion), (c) Cranelift
(x86-64/AArch64/RISC-V, fast compile, Wasm via Wasmtime ecosystem,
smaller optimization ceiling vs. C criterion).

Binding constraints regardless of choice:

1. Frontend/IR depend only on `TargetInfo` + capability queries (§5.1);
   swapping backends must not change language semantics or diagnostics.
2. Capability states (§2.2) are Pirbaba's, not the backend's: a backend
   silently accepting a construct does not make it `supported`.
3. The decision is made with §10.3 numbers from a spike on x86-64
   (compile time, runtime geomean, binary size of the compiler itself),
   recorded in a decision doc — not by preference. Until then, this
   slice's design must not assume any option.
4. Self-hosting endgame (charter): whichever backend is chosen, the path
   to Pirbaba compiling itself on x86-64 — and the bootstrap seed's role
   in that — must be written down before T2 starts.

**No decision is taken in this document.** Recording one here without
spike numbers would violate the charter's "no claim without numbers".

---

## 12. Risks and open questions

| # | Risk / question | Mitigation / owner |
|---|---|---|
| R1 | Abstraction designed around x86-64 accidentally (registers/flags/red zone assumed in IR) — discovered only at T2/T3. | §5.1 totality rule; Wasm phase (T3) deliberately before RISC-V polish; IR review checklist: "does this assume flags/registers/stack?" |
| R2 | Hand-written backend miscompiles subtly (encoding, relocations, CFI). | §9.2 round-trip fuzz, §9.4 ABI differential, golden review discipline; §11 spike compares honestly. |
| R3 | Compile-time criterion (§10.3) vs. LLVM dependency. | §11 decision by measurement; Cranelift/hand-written remain live options. |
| R4 | Weak-memory targets expose races x86 hid. | §6.4 litmus tests from T0 (even though x86 passes trivially, tests exist before AArch64 arrives). |
| R5 | Trilingual diagnostics lag behind English, breaking 1:1:1. | §7.1 snapshot tests in all three languages are in the exit gate (§10.1.3), not follow-up work. |
| R6 | Feature-level sprawl (v1–v4, SVE, RVV, Wasm proposals) fragments testing. | One baseline per target (§4); every raised floor is opt-in, recorded (§5.7), and matrix-tested or labelled experimental. |
| Q1 | Panic strategy default per target; Wasm trap semantics sign-off. | Language/concurrency slices decide; §6.6 records the constraint. |
| Q2 | `f128`/`i128` library-call runtime: who writes/maintains it per target? | Decide before any target claims them `supported` (§5.3). |
| Q3 | macOS/Windows signing, notarization, import libraries (T5). | Out of scope until T5 spec; listed so T0–T4 don't paint it into a corner. |
| Q4 | Bare-metal (`none`) targets and `no_std` boundary. | Separate spec; §4.3 notes the hook only. |

---

## 13. Summary

- **x86-64 Linux first**, proven against C (speed, ABI), Rust (safety,
  diagnostics, honest target tiers), and Go (compile time,
  cross-compilation ease) with published numbers.
- **AArch64, Wasm, RISC-V, then Windows/macOS**, one new axis at a time,
  through one `TargetInfo` abstraction with total, explicit per-target
  definitions.
- **No silent miscompile is the law**: supported, unsupported, or
  unimplemented — named, diagnosed trilingually with stable codes,
  non-zero exit, no artifact. Anything else is a highest-severity bug.
- **Honest status: none of this is implemented.** This document is the
  contract and the test plan. The first line of codegen code written
  against it should be able to point at the section it implements and
  the test that will prove it.
