# 48 — Codegen: Own Assembler + ELF Writer (v2)

> **Status: SPEC ONLY — UNIMPLEMENTED.** No assembler, encoder, ELF writer,
> linker, or `pirbaba` binary exists for this slice yet. Nothing in this
> document is a claim of working code, measured performance, or safety.
> Every criterion below is a gate to be proven later, not a result.
>
> Charter anchors: single binary, no `as`/`ld` dependency, fast as C,
> memory-safe as Rust, compile-fast as Go, trilingual 1:1:1
> (English = Bangla script = Banglish), assembly-written bootstrap seed,
> self-hosting endgame.

## 1. Purpose

Remove the external toolchain from the Pirbaba build path. Today any
prototype that shells out to GNU `as`/`ld` (or `gcc`/`clang` as a driver)
is a scaffold, not the product. The endgame is:

```text
program.prr ──► pirbaba (ONE binary) ──► program   (ELF64 executable)
                     │
                     ├─ lexer / parser / checker   (other slices)
                     ├─ codegen → internal IR / machine-code objects
                     ├─ own assembler (encoder + fixups/relocations)
                     └─ own ELF writer (+ minimal static linker)
```

No subprocess, no temporary `.s`/`.o` files required, no host assembler,
linker, libc headers, or `crt*.o` on the critical path. If `as`/`ld` are
absent from `PATH`, compilation still succeeds. That absence is a test,
not an assumption (§9.4).

## 2. Goals / Non-goals

### Goals

1. **Single-binary path.** One `pirbaba` executable compiles `.prr` to a
   runnable ELF64 binary end-to-end, in-process.
2. **Own assembler.** Pirbaba encodes x86-64 machine code itself:
   instruction selection, register allocation output, encoding,
   label resolution, and relocation/fixup application.
3. **Own ELF writer.** Pirbaba lays out and serialises the ELF64 file
   itself: headers, program headers, sections, symbols, string tables.
4. **Reproducible output.** Same source + same compiler version + same
   flags ⇒ byte-identical output, on any machine, at any time, in any
   directory (§7).
5. **Fast compile.** Assembling + writing ELF must not be the bottleneck;
   budget measured against Go (§10.3).
6. **No quality loss vs. the scaffold.** Code emitted by the own path
   must run identically to the `as`/`ld` oracle path on the test corpus
   (§9.3), and eventually match its speed (§10.1).

### Non-goals (this slice)

- Other targets (ARM64, RISC-V, Windows PE, macOS Mach-O). Design must
  not *preclude* them (§5.6), but v2 ships x86-64 Linux ELF64 only.
- Dynamic linking, shared libraries, PLT/GOT, TLS, position-independent
  executables. Static, non-PIE, `ET_EXEC` first; PIE is a later decision.
- A general-purpose assembler for arbitrary user-written assembly text.
  The assembler consumes codegen's internal form (§5.1). A text `.s`
  front-end, if ever wanted, is a separate slice reusing the encoder.
- Optimising linker features: LTO, identical-code folding, garbage
  collection of sections beyond dead-function elimination done in codegen.
- Debug info (DWARF) in v1 of this slice — but section layout must leave
  room for `.debug_*` without a format break (§6.5).
- Incremental / separate compilation to `.o` as a user-facing feature.
  Internal object model exists (§5.3); exposing relocatable `.o` output
  (`-c`) is optional and must not compromise the single-binary path.

## 3. Design Principles

1. **Encode from structure, not text.** Codegen emits typed instruction
   records; the assembler encodes records to bytes. Never generate
   assembly text and re-parse it in the production path — that is slower,
   error-prone, and makes reproducibility depend on a text round-trip.
   (A `--emit-asm` debug dump may render records as text for humans;
   it is output-only and never fed back in.)
2. **Two passes, deterministic.** Pass 1 sizes and lays out; pass 2
   encodes and applies fixups. No hash-map iteration order may influence
   output bytes (§7).
3. **Fail loud, in three languages.** Every assembler/ELF diagnostic has
   English, Bangla-script, and Banglish forms with identical meaning and
   identical machine-readable code (§8). No English-only error may ship.
4. **Small trusted core.** The encoder and ELF writer are the most
   bug-prone parts of the compiler (a wrong byte is a crash, not a type
   error). Keep them table-driven, exhaustively tested per encoding
   (§9.1), and free of cleverness.
5. **Oracle in tests, never at runtime.** GNU `as`/`ld`/`readelf`/
   `objdump` may be used *by the test suite* as an independent oracle.
   The shipped binary must not invoke, link, or require them.

## 4. Pipeline Position

```text
source .prr
  → lex / parse / type-check / borrow-check     (front-end slices)
  → typed AST → IR (SSA or equivalent)          (codegen slice)
  → instruction selection + register allocation
  → Vec<FunctionObject> + data objects          ← input to this slice
  → own assembler: encode + fixups              (§5)
  → own linker: layout, symbol resolution       (§6.4)
  → own ELF writer: serialise                   (§6)
  → executable file (mode 0755), written atomically (§6.6)
```

Input contract (from codegen): a list of functions (name, instruction
records, stack-frame size, referenced symbols), read-only data blobs,
writable data blobs, BSS size, and the entry symbol. If codegen cannot
express something, that is a codegen gap — the assembler must not grow
ad-hoc escapes to paper over it.

## 5. Own Assembler Design

### 5.1 Internal instruction form

```text
Instr {
  op:      Opcode            // closed enum, e.g. Mov, Add, Cmp, Jcc, Call, Ret
  operands: [Operand; 0..=3] // Reg | Imm(i64) | Mem{base,index,scale,disp}
                             // | Label(id) | Symbol(name)
  size:    OpSize            // 8/16/32/64-bit where ambiguous
}
```

- Closed enums only; invalid operand combinations are unrepresentable
  or rejected at construction, not discovered mid-encoding.
- Labels are numeric IDs scoped to a function; symbols are interned
  strings resolved at link time.
- Every `Instr` carries a source span for diagnostics and future DWARF.

### 5.2 x86-64 encoder

Table-driven encoding covering exactly the instruction subset codegen
emits — no more. Initial subset (to be frozen with codegen before
implementation starts):

- Data movement: `mov` (reg/reg, reg/imm, reg/mem, mem/reg, mem/imm),
  `lea`, `push`, `pop`, sign/zero extension (`movsx`, `movzx`, `movsxd`).
- Arithmetic/logic: `add`, `sub`, `imul`, `idiv`/`div` (via `cqo`/`xor`),
  `and`, `or`, `xor`, `shl`, `shr`, `sar`, `neg`, `not`, `inc`/`dec`
  (only if codegen emits them), `cmp`, `test`.
- Control flow: `jmp`, `jcc` (all condition codes codegen uses),
  `call`, `ret`, `leave` (if used), `syscall`.
- Conversions / misc as codegen requires: `cdqe`, `cqo`, `setcc`,
  `cmovcc` — each addition needs golden-byte tests (§9.1) in the same
  change that adds it.

Encoding rules that must be handled correctly, each with tests:

- REX prefix emission (only when required; `REX.W` for 64-bit operands,
  REX.R/X/B for r8–r15), and the `spl/bpl/sil/dil` vs. `ah/bh/ch/dh`
  distinction.
- ModR/M and SIB construction for every addressing mode codegen emits,
  including `rsp`/`r12` (SIB required) and `rbp`/`r13` (disp8 = 0
  required) special cases.
- Displacement sizing: disp8 vs. disp32 chosen by value, deterministically.
- Immediate sizing: imm8 sign-extended forms (`83 /n`) vs. imm32
  (`81 /n`, `c7 /0`); `movabs` imm64 only when the value does not fit
  sign-extended imm32. Shortest correct encoding, always — encoding
  choice must be a pure function of the instruction, never of context.
- RIP-relative addressing for globals and read-only data (`mod=00,
  r/m=101` + disp32 fixup).
- Branch relaxation: short (`eb`/`7x`, rel8) vs. near (`e9`/`0f 8x`,
  rel32). v1 may always emit near branches for simplicity and
  determinism; short-branch relaxation is an optimisation that must
  prove it does not break reproducibility or fixup correctness before
  it is enabled. Record the decision; do not silently mix.

### 5.3 Object model and fixups

The assembler produces, per function/data blob, an internal object:

```text
Object {
  name:     SymbolId
  section:  Text | Rodata | Data | Bss
  bytes:    Vec<u8>            // encoded, fixup sites zeroed
  align:    u32                // power of two
  fixups:   Vec<Fixup>         // sorted by offset — deterministic
  symbols:  Vec<SymbolDef>     // defined here (global/local)
}
Fixup {
  offset: u32                  // byte offset of the field to patch
  kind:   Rel32 | Abs64 | Abs32 | RipRel32
  target: SymbolId | LabelId
  addend: i64
}
```

- This mirrors ELF relocation types (`R_X86_64_PC32`, `R_X86_64_64`,
  `R_X86_64_32`, `R_X86_64_PC32` for RIP-relative) so that optional
  `-c` relocatable output is a serialisation, not a redesign.
- Fixup application checks range: a `Rel32` that does not fit in i32 is
  a hard error with a trilingual diagnostic, never a silent truncation.
- Undefined symbol at link time = hard error naming the symbol and every
  referencing function. Duplicate global definition = hard error naming
  both definitions. No "first one wins".

### 5.4 Calling convention and runtime entry

- System V AMD64 ABI for all Pirbaba-to-Pirbaba calls (so future FFI and
  the assembly bootstrap seed interoperate): argument registers
  `rdi, rsi, rdx, rcx, r8, r9`, return `rax` (+`rdx`), callee-saved
  `rbx, rbp, r12–r15`, 16-byte stack alignment at `call`.
- Entry: own `_start` (emitted by the compiler, not `crt1.o`). It reads
  `argc`/`argv`/`envp` from the initial stack, calls Pirbaba `main`,
  and exits via `exit_group` syscall (231) with `main`'s return code.
  No libc initialisation, no `__libc_start_main`.
- Runtime services (I/O, allocation) go through raw Linux syscalls from
  Pirbaba runtime code — the ELF writer must not assume libc exists.
  Which syscalls the runtime uses is a runtime-slice decision; this
  slice only guarantees the binary needs no interpreter (§6.2).

### 5.5 What the assembler must never do

- Shell out to `as`, `ld`, `gcc`, `clang`, `nasm`, or any subprocess.
- Write intermediate `.s`/`.o` files in the default path.
- Embed timestamps, absolute paths, usernames, hostnames, or random
  padding in output bytes.
- Accept and silently mis-encode an instruction outside the frozen
  subset — unknown opcode/operand shape is a compile-time error in the
  compiler itself (exhaustive match), not a runtime fallback.

### 5.6 Target abstraction (minimal)

Encoder and ELF writer sit behind a `Target` interface
(`encode(instr)`, `write_image(objects)`) with exactly one implementation
(x86-64 ELF64) in v2. The interface exists so ARM64/PE later is an
addition, not a rewrite — but no speculative multi-target machinery
beyond that seam. YAGNI applies.

## 6. ELF Writer + Minimal Static Linker

### 6.1 Format

ELF64, little-endian, `ET_EXEC`, `EM_X86_64` (62), `EV_CURRENT`,
System V ABI (`EI_OSABI = 0`), no interpreter segment (`PT_INTERP`
absent — static, syscall-only runtime).

### 6.2 Layout

Deterministic layout, computed in one pass from object sizes:

```text
0x0000  ELF header (64 bytes)
        Program headers (PT_LOAD ×3, PT_GNU_STACK)
        .text     (RX)   ── functions, in deterministic order (§7)
        .rodata   (R)    ── string literals, constants
        .data     (RW)   ── initialised writable data
        .bss      (RW)   ── zero-initialised (NOBITS, no file bytes)
        .symtab / .strtab / .shstrtab   (not loaded; strippable)
        Section headers
```

- Base virtual address `0x400000`; page size `0x1000`. Each `PT_LOAD`
  segment page-aligned, `p_vaddr ≡ p_offset (mod 0x1000)`.
- W^X: no segment is both writable and executable. `.text` RX,
  `.rodata` R, `.data`/`.bss` RW. `PT_GNU_STACK` RW, non-executable.
- Section headers are emitted (tools and future DWARF need them) but
  the program must run correctly if they are stripped; `--strip` omits
  `.symtab`/`.strtab` and must produce a still-runnable binary.
- Alignment: functions 16-byte aligned; data objects aligned per their
  declared `align`; padding bytes are `0xCC` (`int3`) in `.text` and
  `0x00` elsewhere — fixed values, never uninitialised memory.

### 6.3 Symbol table

- `.symtab` contains defined globals and locals needed for debugging;
  order is deterministic (locals first per ELF rules, then globals,
  each group sorted by name). `STT_FUNC`/`STT_OBJECT`/`STT_NOTYPE`
  set correctly; `st_size` set for functions.
- No dynamic symbol table (`.dynsym`) in the static v2 design.

### 6.4 Linker responsibilities

1. Collect objects; resolve every fixup target to a definition or error.
2. Assign addresses: sections in fixed order, objects within a section
   in deterministic order (§7), respecting alignment.
3. Apply fixups with range checks (§5.3).
4. Set `e_entry` to `_start`.
5. Dead-code elimination is codegen's job (unreferenced functions never
   reach the linker); the linker does not second-guess it in v2. If
   `--gc-sections`-style elimination is added later, it needs its own
   spec amendment and determinism proof.

### 6.5 Extensibility reservations

- Section-name table and layout code must tolerate future `.debug_*`,
  `.eh_frame`, and `.note.*` sections without changing existing section
  indices' meaning for already-produced binaries (binaries are not an
  ABI, but gratuitous churn breaks golden tests).
- No build-id note in v2 (it would need a content-hash definition to
  stay reproducible; if added, it must be a hash of the output bytes
  with the note zeroed — specified before implementation, not after).

### 6.6 Output writing

- Write to a temporary file in the destination directory, `fsync` not
  required, set mode `0755`, then atomic `rename` over the target.
  A failed compile never leaves a truncated or half-written executable,
  and never clobbers a previously good one.
- Output path default: source basename without `.prr` (exact CLI rules
  belong to the CLI slice; this slice requires only `-o <path>` support
  and the atomicity guarantee above).

## 7. Reproducibility Rules

Byte-identical output for identical inputs is a hard requirement,
verified by test (§9.5), not a hope. Rules:

1. **No clocks.** No timestamp, date, or build time anywhere in output.
2. **No paths.** No absolute or relative source/output paths embedded
   (until DWARF exists, and then only with a `-ffile-prefix-map`-style
   remapping specified first).
3. **No randomness.** No hash seeds, no randomised padding, no UUIDs.
4. **No unordered iteration.** Anywhere output order could depend on a
   hash map/set, sort by a stable key (symbol name, then definition
   order) before emitting. Object order within a section: order of
   first definition in a deterministic traversal of the program
   (document the traversal; changing it is a deliberate, reviewed act
   that updates golden hashes).
5. **No environment dependence.** Output must not vary with `PATH`,
   locale, timezone, umask (except the executable bit, §6.6), hostname,
   or working directory. Locale must not affect sorting — byte-wise
   sort only.
6. **Version is an input.** Reproducibility is claimed per compiler
   version + flags. A version bump may change bytes; that is fine and
   expected. Same version must never change bytes run-to-run.

## 8. Diagnostics (Trilingual 1:1:1)

Every error this slice can raise exists in English, Bangla script, and
Banglish with the same code and same interpolated values. Initial set:

| Code | Meaning |
|---|---|
| `E-ASM-001` | Instruction/operand combination not encodable (compiler bug — report it as such, with the instruction rendered) |
| `E-ASM-002` | Branch/relocation target out of range for its fixup kind |
| `E-LINK-001` | Undefined symbol (name + referencing functions) |
| `E-LINK-002` | Duplicate symbol definition (name + both locations) |
| `E-LINK-003` | Entry symbol / `main` missing |
| `E-ELF-001` | Output path not writable / rename failed |
| `E-ELF-002` | Image too large for the static layout (section/segment overflow) |

Wording in the three languages is owned by the diagnostics/i18n slice;
this slice owns the codes, the trigger conditions, and the rule that no
code ships with fewer than three wordings. Internal compiler errors
(encoder invariant violated) must say so honestly in all three
languages — never disguise a compiler bug as a user error.

## 9. Test Plan

All tests are specified here; none exist yet. "Pass" claims require the
tests to actually run (locally for Pirbaba, per standing user order —
no CI for this program) and their output to be reported.

### 9.1 Encoder golden-byte tests

- One test per (opcode, operand-shape, size) combination in the frozen
  subset: encode a known instruction, compare against known-good bytes
  derived from the Intel SDM and cross-checked with `as`/`objdump` as
  oracle *at test-authoring time*.
- Edge cases mandatory: r8–r15 operands, `rsp`/`r12` base, `rbp`/`r13`
  base with zero displacement, disp8/disp32 boundary (±127/±128),
  imm8/imm32 boundary, `movabs` threshold, RIP-relative, every `jcc`
  condition code codegen uses, `syscall`, `ret`.
- A coverage list is generated from the opcode enum: an opcode with no
  golden test fails the suite. New opcode ⇒ new tests, same change.

### 9.2 ELF structural tests

- Parse the produced file with an independent ELF reader (test-only
  dependency or `readelf` oracle) and assert: magic, class, endianness,
  `ET_EXEC`, `EM_X86_64`, entry point inside `.text`, segment/section
  consistency, W^X (no RWX segment), `PT_GNU_STACK` non-executable,
  no `PT_INTERP`, symbol table well-formed, alignments honoured.
- `file`/`readelf -h -l -S` output snapshotted for a hello-world program
  and reviewed by a human on first creation (snapshot updates require
  a stated reason, never blind acceptance).

### 9.3 Behavioural / differential tests

- Corpus of `.prr` programs (hello world, arithmetic, recursion,
  loops, arrays/bounds checks, string handling, file I/O via runtime)
  compiled through the own path and executed; stdout, stderr, and exit
  code compared against expected values.
- Same corpus compiled through the legacy `as`/`ld` scaffold path (while
  it exists) and outputs diffed — behaviour must match even though
  bytes will differ.
- Exit-code propagation: `main` returning N ⇒ process exit status N,
  including N = 0, 1, 42, 255.

### 9.4 No-toolchain test

- Compile the corpus with `PATH` set to an empty directory (plus the
  `pirbaba` binary invoked by absolute path) and with `as`/`ld`/`gcc`
  made unreachable. Compilation and execution must succeed. This is
  the test that proves "no `as`/`ld` dependency" — the claim is not
  made without it.
- Also assert the binary contains no reference to invoking external
  assemblers/linkers (string scan as a cheap tripwire; the PATH test
  is the real proof).

### 9.5 Reproducibility tests

- Compile each corpus program twice in different directories, at
  different times, with different `TZ`/`LANG`/umask; SHA-256 of outputs
  must be identical.
- Compile on a second machine (user's PC) and compare hashes with the
  first machine's outputs for the same compiler version.
- Golden hashes for the corpus are recorded per release; an unexpected
  hash change blocks the release until explained.

### 9.6 Robustness / fuzz tests

- Fuzz the encoder with random valid instruction records: encoding must
  never panic, and `objdump -d` disassembly of the result must decode
  to the same instruction stream (round-trip through an independent
  decoder).
- Fuzz the linker with random object graphs (missing symbols,
  duplicates, huge alignments, out-of-range fixups): always a clean
  trilingual error or a valid image, never a panic, never a truncated
  file left behind (§6.6).
- Truncated/corrupt inputs to any ELF-reading test helper are the
  helper's problem, not the writer's — the writer only writes.

### 9.7 Regression discipline

Every assembler/ELF bug found after first implementation leaves behind
a golden-byte or corpus test that fails without the fix. No fix without
a guard.

## 10. Acceptance Criteria — C / Rust / Go

The charter's three comparisons, made concrete for this slice. All
measurements: same machine, same corpus, release builds, median of
≥ 5 runs, numbers reported with the claim. No numbers ⇒ no claim.

### 10.1 Fast as C (runtime speed of produced code)

- Benchmark corpus (fib, sorting, matrix multiply, string processing,
  allocation-heavy workload — final list owned by the bench slice)
  compiled with Pirbaba-own-path vs. `gcc -O2` (and `clang -O2` as a
  secondary reference).
- **Gate:** geomean runtime within a factor agreed with the user before
  first measurement (proposed: ≤ 1.25× gcc -O2 at first release of this
  slice, tightening thereafter). The assembler/ELF slice's specific
  obligation: encoding choices (near vs. short branches, alignment,
  padding) must not be the reason a benchmark misses the gate —
  profile before blaming codegen.
- Binary size reported alongside (static, stripped and unstripped)
  vs. gcc static equivalent; no hard gate in v2, but regressions
  > 10% between releases must be explained.

### 10.2 Memory-safe as Rust (safety of produced code + compiler)

- This slice cannot by itself make Pirbaba memory-safe; it must not
  undermine the front-end's guarantees:
  - Bounds checks, overflow checks (where the language mandates them),
    and borrow/ownership invariants decided by the checker must survive
    encoding exactly — the assembler never drops, reorders across, or
    "optimises away" a check instruction. Any such optimisation belongs
    to codegen/IR with a proof, not to the encoder.
  - Stack protector / guard behaviour, if the language adopts it, is
    emitted by codegen and encoded faithfully; W^X and non-executable
    stack (§6.2) are this slice's direct safety contributions and are
    gated by §9.2 tests.
  - The compiler itself (assembler + ELF writer code) must be free of
    memory errors: if written in Pirbaba/assembly bootstrap, it obeys
    the language's own safety rules with `unsafe` explicit and audited;
    fuzzing (§9.6) finds no panics or corrupt outputs.
- **Gate:** safety corpus (out-of-bounds access, use-after-free attempt,
  null dereference attempt, integer overflow — as the language defines
  them) traps/aborts cleanly with a trilingual diagnostic at runtime,
  never segfaults silently or corrupts memory, when compiled through
  the own path. Compared against equivalent Rust programs' behaviour
  (panic/trap, not UB) as the reference standard.

### 10.3 Compile-fast as Go (compiler speed)

- Measure end-to-end compile time (source → executable) for the corpus
  and for the largest available Pirbaba program (eventually the
  compiler itself, self-hosting), vs. `go build` on equivalent Go
  programs.
- **Gate:** geomean compile time within a factor agreed with the user
  before first measurement (proposed: ≤ 2× Go at first release of this
  slice, tightening toward parity). Assembler + ELF writing must be
  ≤ 10% of total compile time on the corpus — measured by internal
  timing breakdown (`--time-passes` or equivalent), reported, not
  assumed. In-process encoding (§3.1) is the main lever; spawning
  `as`/`ld` is exactly the cost this slice removes.
- Cold start: `pirbaba --version` and hello-world compile latency
  reported in absolute milliseconds; no daemon, no cache directory
  required for correctness (a cache may exist later only if
  reproducibility §7 still holds with it cold and warm).

### 10.4 Slice-level acceptance checklist

This slice is "done" only when **all** hold, each with evidence:

- [ ] Corpus compiles and runs via own assembler + ELF writer only.
- [ ] No-toolchain test (§9.4) passes — `as`/`ld` absent, still works.
- [ ] Encoder golden tests (§9.1) cover 100% of the frozen opcode set.
- [ ] ELF structural tests (§9.2) pass, including W^X and no `PT_INTERP`.
- [ ] Differential tests vs. scaffold path (§9.3) match behaviourally.
- [ ] Reproducibility (§9.5): identical SHA-256 across dirs/times/env,
      and across two machines.
- [ ] Fuzz runs (§9.6) clean for an agreed duration/budget.
- [ ] C comparison (§10.1) measured and reported vs. `gcc -O2`.
- [ ] Rust comparison (§10.2) safety corpus traps cleanly, no silent UB.
- [ ] Go comparison (§10.3) compile time measured and reported.
- [ ] All diagnostics (§8) present in English, Bangla, and Banglish.
- [ ] Bangla learning section updated in the same commit as the
      implementation (standing Pirbaba rule), explaining in simple
      language what an assembler and an ELF file are.
- [ ] User has run the produced binary on their own PC and given a
      verdict — green tests alone do not close the slice.

## 11. Implementation Order (when authorised)

1. Freeze the instruction subset with codegen; write golden tests first
   (TDD) for the encoder.
2. Encoder + fixups for a single function; hello-world via raw syscalls.
3. ELF writer: headers, one `PT_LOAD`, `.text`, `_start`, exit code.
4. Linker: multiple functions, `.rodata`, RIP-relative globals,
   `.data`/`.bss`, symbol resolution errors.
5. Reproducibility hardening (§7) + §9.5 tests; strip support.
6. Remove the `as`/`ld` scaffold path entirely; §9.4 becomes the
   default reality, not a special test mode.
7. Benchmarks (§10) measured and reported; only then any speed claim.

Each step: smallest true change, tests before/with code, honest
"unverified" until the tests above actually run and pass.

## 12. Risks and Open Questions

- **Encoder bugs are silent corruption.** Mitigation: golden tests,
  decoder round-trip fuzzing, differential corpus (§9). Residual risk
  stays until self-hosting exercises the encoder on a large program.
- **Branch relaxation vs. determinism.** Deferred (§5.2); revisit only
  with measurements showing near branches cost real performance/size.
- **PIE / ASLR.** Static `ET_EXEC` at `0x400000` forgoes ASLR for the
  main executable. Acceptable for v2 bootstrap; a PIE decision (with
  `R_X86_64_RELATIVE` relocations and self-relocation in `_start`) is
  owed before any "production-ready" claim. **User ruling needed.**
- **Debug info.** No DWARF in v2 means poor debugger experience.
  Acceptable for bootstrap; schedule explicitly rather than letting it
  drift. **User ruling needed on priority.**
- **Separate compilation / libraries.** Single-binary whole-program
  compilation is the v2 model. If compile times on large programs
  demand incremental builds, the internal object model (§5.3) is the
  seam — but that is a new spec, not a quiet addition.
- **Bootstrap seed interaction.** The assembly-written seed must
  eventually assemble *itself* through this path (self-hosting). The
  encoder subset must therefore cover whatever the seed emits, or the
  seed must be written within the subset — decide when the seed's
  instruction usage is known, and record it here.

## 13. Honest Status

Unimplemented. This document is the design and the contract for proof.
No assembler, ELF writer, linker, benchmark, or binary exists for this
slice as of writing, and no C/Rust/Go comparison has been measured.
The next authorised step is §11.1 — and only on the user's word.
