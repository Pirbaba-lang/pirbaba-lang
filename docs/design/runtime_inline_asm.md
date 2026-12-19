# 59 — Runtime: Inline Assembly in `unsafe` (v2)

> **Status: SPEC / DESIGN ONLY — UNIMPLEMENTED.**
> Nothing in this document exists in the compiler yet. There is no lexer
> token, parser rule, checker rule, code generator, runtime support, or test
> for inline assembly in this repository. Every code block below is an
> illustrative proposal, not runnable Pirbaba, and no performance, safety, or
> parity claim is made or implied until the acceptance gates in §11 are run
> and their numbers recorded. This document must not be cited as evidence
> that Pirbaba has inline assembly.

Slice: inline assembly permitted only inside an explicit `unsafe` block,
with typed operand constraints and explicit clobbers, and with the keyword
(and every sub-keyword) present 1:1:1 in English, Bangla script, and
Banglish, per `CHARTER.md`.

---

## 1. Why this slice exists

Pirbaba's charter requires C-class speed, Rust-class memory safety, and
Go-class compile speed, from an assembly-written bootstrap seed toward
self-hosting. A systems language that cannot reach the machine eventually
forces its users into foreign-function calls for things that are one
instruction: `cpuid`, `rdtsc`, `popcnt`, `lzcnt`, CRC instructions, SIMD
shuffles the compiler does not know, fences with exact ordering, port I/O,
and the syscall instruction itself. Inline assembly is the controlled
escape hatch for exactly those cases — and, because it can violate every
invariant the safe language maintains, it is also the most dangerous
feature in the language. This slice therefore designs it as:

1. **Explicitly unsafe** — never reachable from safe code, never implicit.
2. **Typed at the boundary** — operands cross between Pirbaba values and
   registers/memory through declared constraints the checker verifies.
3. **Honest about side effects** — clobbers, memory effects, and flags are
   declared, and the optimizer must believe the declaration.
4. **Trilingual 1:1:1** — the same program, keyword for keyword, in
   English, Bangla script, or Banglish, compiling to identical code.
5. **Zero-overhead** — an `asm` block costs exactly the instructions the
   programmer wrote, plus only the moves the constraints require.

Non-goals for this slice (each needs its own later spec): top-level /
global assembly, assembly functions with a Pirbaba signature, naked
functions, labels that branch into or out of Pirbaba code (`asm goto`
style), translating instruction mnemonics or register names into Bangla
(see §3.3), non-x86-64 targets, and any standard-library wrapper
(`std::arch`-style intrinsics) built on top.

## 2. Prior art, in one paragraph each

- **C (GCC/Clang extended asm):** `asm volatile ("..." : outputs : inputs
  : clobbers : labels)`. Extremely expressive (memory operands, immediate
  constraints, `asm goto`), but the constraint language is a terse
  single-letter dialect that differs per target, operand types are barely
  checked, and a wrong clobber is silent undefined behaviour. The template
  is a string with `%0`-style substitution.
- **Rust (`core::arch::asm!`):** `asm!("...", in(reg) x, out(reg) y,
  options(pure, nomem, nostack))` inside `unsafe`. Named placeholders,
  typed operands, register classes (`reg`, `xmm_reg`, …), explicit
  registers by name, `clobber_abi`, and `options` for purity/memory/stack
  facts. No separate clobber list: a destroyed register is declared as an
  `out` operand bound to `_`. The compiler validates constraints and
  types; it does not parse the instructions.
- **Go:** deliberately has **no inline assembly**. Assembly lives in
  separate Plan 9-syntax `.s` files behind a Go function declaration,
  checked by `go vet`'s asmdecl pass for frame/argument agreement. This
  keeps the compiler simple and fast, at the cost of a file boundary, a
  second syntax, and no inlining of one-instruction sequences.

Pirbaba follows Rust's shape (typed operands, register classes, options)
because it is the only one of the three whose boundary the type checker
can fully verify, borrows C's explicit clobber list because "destroyed but
not returned" is clearer declared than faked as an output, and rejects
Go's separate-file model for this slice because the bootstrap compiler is
itself assembly and must eventually express syscalls inline when
self-hosting. §12 turns these into measurable comparison criteria.

## 3. Trilingual keyword design

### 3.1 The keyword set

Every keyword introduced by this slice exists in all three forms, with
identical grammar position and semantics. No form is a subset, an alias
with reduced power, or a later addition.

| Concept | English | Bangla script | Banglish |
|---|---|---|---|
| inline assembly block | `asm` | `সমাবেশ` | `somabesh` |
| unsafe block (prerequisite) | `unsafe` | `অনিরাপদ` | `onirapod` |
| input operand | `in` | `প্রবেশ` | `probesh` |
| output operand | `out` | `বের` | `ber` |
| input-output operand | `inout` | `প্রবেশবের` | `probeshber` |
| destroyed registers/flags/memory | `clobber` | `নষ্ট` | `noshto` |
| options list | `options` | `বিকল্প` | `bikolpo` |
| option: no side effects | `pure` | `বিশুদ্ধ` | `bishuddho` |
| option: no memory access | `nomem` | `স্মৃতিহীন` | `smritihin` |
| option: read-only memory | `readonly` | `শুধুপড়া` | `shudhupora` |
| option: does not use stack | `nostack` | `স্তূপহীন` | `stuphin` |
| option: flags preserved | `preserves_flags` | `পতাকারক্ষা` | `potakarakkha` |
| option: never returns | `noreturn` | `ফেরতহীন` | `ferothin` |
| register class: general purpose | `reg` | `রেজিস্টার` | `register` |
| register class: byte register | `reg_byte` | `বাইটরেজিস্টার` | `byteregister` |
| register class: XMM vector | `xmm_reg` | `এক্সএমএমরেজিস্টার` | `xmmregister` |
| constraint: memory operand | `mem` | `স্মৃতি` | `smriti` |
| constraint: compile-time immediate | `imm` | `তাৎক্ষণিক` | `tatkhonik` |
| constraint: constant value | `const` | `ধ্রুবক` | `dhrubok` |

Notes on the choices, recorded so a future rename is a deliberate act:

- `সমাবেশ` / `somabesh` ("assembly") is a semantic translation, matching
  the established pattern (`কাজ`/`kaj` for function, `ধরো`/`dhoro` for
  binding). A phonetic `অ্যাসম` was rejected: it teaches nothing to a
  Bangla-first learner and collides in spirit with the `.s` file format.
- `নষ্ট` / `noshto` ("destroyed/ruined") for `clobber` says exactly what
  the declaration means: these registers' previous values are gone.
- Banglish forms are the romanisation of the Bangla word, not English
  respelled, so the three columns are one vocabulary in three scripts.
- All 21 concepts × 3 forms = 63 spellings are reserved words in **all**
  language modes. A Bangla program may not use `asm` as an identifier,
  and an English program may not use `সমাবেশ` as one; mixed-language
  source (keywords from different columns in one file) is legal and must
  compile identically, because the columns are spellings, not dialects.

### 3.2 Diagnostics are trilingual too

Every diagnostic this slice introduces (§8) has an English, Bangla-script,
and Banglish rendering of the same message, selected by the compiler's
diagnostic-language setting, with identical error code, span, and
suggested fix. Shipping the feature with English-only errors is a charter
violation and blocks acceptance (§11), however good the codegen is.

### 3.3 What is *not* translated, and why

Instruction mnemonics (`mov`, `cpuid`, `popcnt`), register names (`rax`,
`xmm0`), and condition codes inside the template string are **hardware
proper names**, identical in all three languages — like numerals and
proper nouns. Translating `rax` would make every datasheet, debugger, and
disassembler disagree with the source. The template string is therefore
byte-identical across the three forms of a program; only the Pirbaba
keywords around it change. This exception is narrow: it covers only the
contents of the template string and explicit register-name strings, never
Pirbaba syntax. If this ruling is ever revisited, it is a user decision,
not an implementer's.

## 4. Syntax (proposed)

### 4.1 Grammar sketch

```ebnf
asm_expr      = "asm" "(" template { "," asm_item } ")" ;
template      = string_literal ;              (* target assembly text *)
asm_item      = operand | clobber_list | options_list ;
operand       = direction "(" constraint ")" [ name "=" ] operand_expr ;
direction     = "in" | "out" | "inout" ;
constraint    = reg_class | explicit_reg | "mem" | "imm" | "const" ;
reg_class     = "reg" | "reg_byte" | "xmm_reg" ;
explicit_reg  = string_literal ;              (* e.g. "rax", "ecx", "xmm0" *)
clobber_list  = "clobber" "(" clobber { "," clobber } ")" ;
clobber       = string_literal                (* "rcx", "xmm1" *)
              | "flags" | "memory" ;          (* see §6.3 for spellings *)
options_list  = "options" "(" option { "," option } ")" ;
option        = "pure" | "nomem" | "readonly" | "nostack"
              | "preserves_flags" | "noreturn" ;
```

(The grammar uses English spellings; substitute any column of §3.1
wholesale or per-keyword. `flags`/`memory` clobber words likewise need
their §3.1-style triples fixed before implementation — proposed
`flags`/`পতাকা`/`potaka` and `memory`/`স্মৃতি`/`smriti`, noting `স্মৃতি`
would then serve both `mem` and `memory`, which is acceptable only if the
parser positions never overlap; otherwise `memory` takes
`সম্পূর্ণস্মৃতি`/`sompurnosmriti`. This must be settled in the
implementation commit, not silently.)

### 4.2 Examples (illustrative, not runnable)

Reading the timestamp counter — outputs only, explicit registers:

```pirbaba
let t: u64 = unsafe {
    let lo: u32;
    let hi: u32;
    asm("rdtsc",
        out("eax") lo,
        out("edx") hi,
        options(nomem, nostack, preserves_flags));
    ((hi as u64) << 32) | (lo as u64)
};
```

Population count — one input, one output, named placeholders:

```pirbaba
fn popcount(x: u64) -> u64 {
    unsafe {
        let n: u64;
        asm("popcnt {n}, {x}",
            x = in(reg) x,
            n = out(reg) n,
            options(pure, nomem, nostack, preserves_flags));
        n
    }
}
```

`cpuid` — the canonical clobber case: four explicit output registers,
one explicit input, flags destroyed (the default, §6.2):

```pirbaba
unsafe {
    let eax: u32; let ebx: u32; let ecx: u32; let edx: u32;
    asm("cpuid",
        inout("eax") 0u32 => eax,
        out("ebx") ebx,
        out("ecx") ecx,
        out("edx") edx,
        options(nomem, nostack));
}
```

A syscall — memory clobber, because the kernel reads/writes user memory:

```pirbaba
unsafe {
    let ret: i64;
    asm("syscall",
        inout("rax") nr => ret,
        in("rdi") arg0,
        in("rsi") arg1,
        in("rdx") arg2,
        clobber("rcx", "r11", memory),
        options(nostack));
    ret
}
```

The same `popcount` in the other two columns — note the template string
and register names do not change (§3.3), everything else does:

```pirbaba
কাজ পপগণনা(x: u64) -> u64 {
    অনিরাপদ {
        ধরো n: u64;
        সমাবেশ("popcnt {n}, {x}",
            x = প্রবেশ(রেজিস্টার) x,
            n = বের(রেজিস্টার) n,
            বিকল্প(বিশুদ্ধ, স্মৃতিহীন, স্তূপহীন, পতাকারক্ষা));
        n
    }
}
```

```pirbaba
kaj popgonona(x: u64) -> u64 {
    onirapod {
        dhoro n: u64;
        somabesh("popcnt {n}, {x}",
            x = probesh(register) x,
            n = ber(register) n,
            bikolpo(bishuddho, smritihin, stuphin, potakarakkha));
        n
    }
}
```

(Type names such as `u64` are shown in their English spelling; their own
trilingual forms are governed by the type-system slice, not this one, and
must be used here once fixed.)

### 4.3 Template placeholders

- `{name}` refers to a named operand; `{0}`, `{1}`, … refer by position.
  Mixing named and positional references to the *same* operand is an
  error; using one style consistently per block is required.
- `{{` and `}}` escape literal braces.
- A placeholder expands to the allocated register (sized to the operand
  type: `al`/`ax`/`eax`/`rax` for a `reg` operand of 8/16/32/64 bits),
  a memory reference for `mem`, or the literal for `imm`/`const`.
- Referencing a nonexistent operand, or never referencing an operand the
  template plainly needs, is a compile error for the former and a lint
  for the latter (an unreferenced `out` is almost always a bug, but a
  clobber-only declaration is legitimate via `clobber(...)` instead).
- The template is one string literal in v1 of this slice. Concatenated
  templates and `concat!`-style construction are out of scope; a
  multi-instruction block uses `\n` inside one literal.

## 5. Where `asm` may appear

1. **Only inside an explicit `unsafe { … }` block.** An `asm` expression
   anywhere else is a compile error (E5901, §8) — including inside an
   `unsafe fn` body without an inner block. Rationale: the audit surface
   for "this function contains hand-written machine code" must be
   greppable at the exact site, and Rust's 2024-edition experience showed
   implicit unsafe bodies hide that. An `unsafe fn` declares that its
   *caller* has obligations; it does not silently license its own body.
2. **Statement or expression position.** As a statement it returns `()`;
   outputs are still written through their operands. There is no
   value-returning form separate from `out` operands — the block's value
   is always `()`, and results flow through named variables, so data flow
   stays visible to the borrow checker.
3. **Never in `const` context.** Compile-time evaluation cannot execute
   target instructions; `asm` in a constant, array length, or static
   initializer is E5902. (A future const-eval story would need its own
   spec and would still exclude side-effecting instructions.)
4. **Never implicitly.** No safe Pirbaba construct lowers to a user-visible
   `asm` block, and no `asm` block is generated by macros/stdlib without
   the `unsafe` being present at the expansion site the user wrote.
5. **Target-gated.** A block is compiled only for the target it was
   written for. Until a `cfg`-style mechanism exists, an `asm` block in a
   program compiled for a different architecture is a hard error, not a
   silent skip. The bootstrap target is x86-64; the syntax itself is
   target-neutral so AArch64/RISC-V slices can reuse it with their own
   register classes.

## 6. Constraints and clobbers

### 6.1 Operand directions and types

| Direction | Meaning | Operand must be | Checker treats as |
|---|---|---|---|
| `in(c) expr` | value flows in | any expression of allowed type | read of `expr` |
| `out(c) place` | value flows out | assignable place, or `_` | write / initialisation of `place` |
| `inout(c) expr => place` | in, then out (may differ) | expression and place | read, then write |
| `inout(c) place` | same place both ways | assignable place | mutable borrow for the block |

- Allowed operand types in v1: `i8`–`i64`, `u8`–`u64`, `isize`, `usize`,
  raw pointers (`*const T`, `*mut T`), `bool` (as a byte register only),
  and `f32`/`f64` via `xmm_reg`. References (`&T`, `&mut T`) are **not**
  operands: the programmer converts to a raw pointer inside the same
  `unsafe` block, so the moment a borrow becomes a bare address is
  written down. Owned types with destructors, structs, enums, slices,
  and strings are rejected (E5903) until a later slice defines their
  register/memory representation.
- Constraint/type agreement is checked: `reg_byte` requires an 8-bit
  type; `xmm_reg` requires `f32`/`f64` (vector types later); an explicit
  register's width must match the operand type (`out("eax")` with a
  `u64` place is E5904, not a truncation); `imm` requires a compile-time
  integer in the target's immediate range; `const` requires a
  compile-time value of integer/bool type; `mem` requires a place whose
  address can be taken.
- `out(c) _` declares "this register is written and discarded" — the
  Rust-style clobber spelling — and is equivalent to listing the register
  in `clobber(...)` when `c` is an explicit register. Both spellings are
  accepted; the docs teach `clobber(...)` for clarity.

### 6.2 Clobbers

- `clobber("rcx", "xmm1", …)` declares registers whose values the block
  destroys without returning them. The allocator must not keep a live
  Pirbaba value in a clobbered register across the block, and must not
  allocate an operand to a clobbered register unless that operand is the
  clobber's own `out`.
- **Flags are clobbered by default.** Unless `preserves_flags` is given,
  the compiler assumes the block destroys the condition flags (x86-64:
  `CF PF AF ZF SF OF`; `DF` must be clear on exit regardless — see §7).
  This is the safe default: most instructions modify flags, and forgetting
  to declare it is the classic silent-miscompile.
- **Callee-saved registers** (`rbx`, `rbp`, `r12`–`r15` on x86-64 SysV)
  may appear as operands or clobbers only if the compiler saves/restores
  them around the block or allocates them as its own; the programmer
  never hand-saves a register the compiler also manages. If the bootstrap
  allocator cannot do this, naming a callee-saved register is E5905 until
  it can — a loud error beats a corrupted caller.
- The stack pointer and frame pointer (`rsp`, and `rbp` when used as
  frame pointer) may never be operands or clobbers (E5906). Code that
  needs to switch stacks is a naked-function feature, not this slice.
- Duplicate clobbers, a clobber that is also an `in` operand, and
  clobbering a register the target reserves (e.g. `r10`/`r11` if the
  backend reserves them for its own use) are errors or documented
  backend facts, never silent.

### 6.3 Memory effects

Exactly one of three memory facts holds per block, declared by option or
clobber, defaulting to the most conservative:

| Declaration | Meaning | Optimizer may |
|---|---|---|
| *(default)* / `clobber(memory)` | reads and writes unknown memory | move nothing across the block |
| `options(readonly)` | reads memory, writes none | hoist loads' *values* only as for a pure read; still no store motion across |
| `options(nomem)` | touches no memory | reorder freely w.r.t. memory operations |

`pure` additionally asserts: no side effects beyond its outputs, same
inputs ⇒ same outputs, safe to delete if outputs are unused and safe to
common-subexpression-eliminate. `pure` without `nomem`/`readonly` is
meaningful (a pure read of memory, e.g. a CRC over a buffer) and must not
be auto-upgraded. Lying in any of these declarations is undefined
behaviour attributable to the `unsafe` block's author — which is precisely
why the block is `unsafe` — but the compiler must never *require* a lie:
every true fact about a block must be expressible.

### 6.4 Options

- `nostack`: the block does not push/pop or use the red zone; the
  compiler need not reserve stack or align for it. Without it, the block
  may use the stack below `rsp` only within the ABI red zone (128 bytes
  SysV) and must restore `rsp` exactly; it may not rely on stack
  alignment beyond what the ABI guarantees at that point.
- `preserves_flags`: see §6.2.
- `noreturn`: the block never falls through (e.g. an exit syscall, a
  trap). Code after it is unreachable; the checker treats the block as
  diverging for definite-assignment and exhaustiveness. `out` operands
  with `noreturn` are an error (E5907) — nothing returns to receive them.
- Unknown options, duplicated options, and contradictory combinations
  (`pure` + `noreturn`, `nomem` + `readonly`, `nomem` + `clobber(memory)`)
  are compile errors (E5908), in all three diagnostic languages.

## 7. The contract (what the programmer promises, what the compiler promises)

Inside the block, the programmer promises — and `unsafe` means the
compiler does not check — that the instructions:

1. respect the declared constraints, clobbers, and options;
2. return control to the instruction after the block (unless `noreturn`),
   with `rsp` restored, `DF` clear, and callee-saved registers they were
   not given left intact;
3. do not read uninitialised memory, create invalid values of Pirbaba
   types in `out` places (a `bool` output must be 0 or 1; a raw pointer
   output is the programmer's responsibility thereafter), or violate
   aliasing rules for memory reachable from safe code, except as the
   memory declaration permits;
4. do not unwind, long-jump, or branch to a Pirbaba label outside the
   block; internal labels must be local (`1:` / `1b` / `1f` numeric or
   `.L`-prefixed) so two blocks in one function cannot collide;
5. contain no assembler directives that change section, symbol visibility,
   or alignment of surrounding code (`.globl`, `.section`, `.align`
   beyond a documented allowlist) — the template is instructions, not a
   back door into the object file. Violations the compiler can detect
   textually are E5909; the rest are assembler errors mapped back to the
   block's span (§8).

In exchange the compiler promises:

1. operands are in the promised registers/memory/immediates on entry, and
   `out` places hold the register contents on exit, with no other
   Pirbaba-visible state changed except as declared;
2. the block is emitted exactly once, in order, never duplicated,
   speculated, or moved across a sequence point its declarations forbid;
   a non-`pure` block is never deleted, and a `pure` block is deleted or
   merged only when its outputs are provably unused/identical;
3. register allocation around the block respects every clobber and the
   flags default; values live across the block survive it;
4. diagnostics for constraint, type, and placement errors are compile
   errors with spans — never a miscompile, never a runtime surprise.

## 8. Diagnostics

Each error has a stable code, a span (the offending operand/option/keyword,
not the whole block), and English / Bangla-script / Banglish texts. The
table gives the English text; the other two are required deliverables of
the implementation, reviewed for meaning, not machine-translated filler.

| Code | Condition | English message (template) |
|---|---|---|
| E5901 | `asm` outside `unsafe` | `` `asm` is only allowed inside an `unsafe` block `` |
| E5902 | `asm` in const context | `` `asm` cannot be evaluated at compile time `` |
| E5903 | operand type not allowed | `` type `{ty}` cannot be passed to `asm`; use an integer, raw pointer, or float `` |
| E5904 | constraint/type width mismatch | `` register `{reg}` is {w} bits but the operand is `{ty}` `` |
| E5905 | callee-saved register unsupported | `` `{reg}` is callee-saved and cannot be used here yet `` |
| E5906 | stack/frame pointer used | `` `{reg}` may not be an `asm` operand or clobber `` |
| E5907 | `out` with `noreturn` | `` an `asm` block that never returns cannot have outputs `` |
| E5908 | bad option combination | `` options `{a}` and `{b}` cannot be combined `` |
| E5909 | forbidden directive/label in template | `` `{text}` is not allowed inside an `asm` template `` |
| E5910 | placeholder has no operand | `` placeholder `{{{name}}}` does not match any operand `` |
| E5911 | unknown register/class for target | `` `{name}` is not a register or register class on {target} `` |
| E5912 | assembler rejected the template | `` assembler error in `asm` block: {assembler message} `` |

E5912 is the honesty valve: the compiler does not parse instructions, so
a misspelled mnemonic is caught by the assembler, and its message must be
surfaced with the block's source span — never swallowed, never shown as a
bare temporary-file path.

## 9. Implementation sketch (design, not code)

For the assembly-written bootstrap compiler, the smallest honest path:

1. **Lexer:** 63 reserved spellings (§3.1) mapping to ~21 token kinds;
   template is an ordinary string literal token. No template lexing.
2. **Parser:** `asm_expr` per §4.1 as a primary expression; operands keep
   direction, constraint, optional name, and expression/place AST.
3. **Checker:** placement rules (§5), type/constraint agreement (§6.1),
   option/clobber validation (§6.2–6.4), borrow treatment per §6.1 table
   (an `inout` place is mutably borrowed for the block; an `out` place is
   initialised by it, satisfying definite assignment exactly as an
   assignment would).
4. **Codegen (x86-64):** allocate operand registers honouring explicit
   registers and clobbers, emit moves in, emit the template with
   placeholders substituted (sized register names), emit moves out,
   treat flags/memory per declarations in whatever optimisation exists.
   Until a real allocator exists, a fixed-register strategy with
   spill-to-frame-slot for live values is acceptable **if** every
   constraint is still honoured and the limitation is documented; a
   strategy that silently ignores a clobber is not.
5. **Assembler interface:** templates reach the same assembler the
   bootstrap already targets; E5912 mapping is part of the slice, not a
   follow-up.

Explicitly deferred, and to be reported as missing rather than faked:
other architectures, vector register classes beyond `xmm_reg`, `mem`
operands with complex addressing, label operands / `asm goto`, global
asm, naked functions, and any intrinsic library.

## 10. Test plan

No test below exists yet. Each is written so it can fail.

### 10.1 Positive / execution tests

- `popcnt`, `lzcnt`, `bsf`/`bsr` wrappers agree with a software
  implementation over edge inputs (0, 1, `u64::MAX`, powers of two,
  alternating bits) — executed, exit-code or printed-value checked.
- `rdtsc` pair: second read ≥ first; `cpuid` leaf 0 vendor string is
  non-empty and stable across two calls.
- Swap via `xchg` with `inout` on one place; rotate via `rol` with an
  `imm` count and with a `reg_byte` count in `cl`.
- Byte/word/dword/qword sizing: the same template with `u8`/`u16`/`u32`/
  `u64` operands substitutes `al`/`ax`/`eax`/`rax` correctly.
- `mem` operand: `inc` a memory place through the block; value observed
  afterwards in safe code.
- `xmm_reg`: `addsd` on two `f64` inputs equals the safe `+` result,
  including NaN propagation behaviour being *documented*, not asserted
  equal where IEEE says otherwise.
- Syscall block performs a `write` of a known string; byte count checked.
- `noreturn` block (exit syscall) terminates with the chosen code, and
  code after it is accepted as unreachable without warnings-as-errors.

### 10.2 Clobber / optimizer-honesty tests

- A value live across a block that clobbers its register (forced by
  allocation pressure) survives: compute, `asm` clobbering several
  registers, then use — result exact. Repeat with every allocatable
  register clobbered at once.
- Flags: a comparison whose result is consumed after a default-flags
  block still branches correctly (compiler must not keep flags live
  across it); the same test with `preserves_flags` and a flag-preserving
  instruction also passes.
- Memory: store, `clobber(memory)` block, load — load sees the store;
  a `nomem` block between store and load does not change the result; a
  non-`pure` block with unused outputs is **not** deleted (side effect
  observed, e.g. an increment of a memory counter); a `pure, nomem`
  block with unused outputs *may* be deleted and the test asserts only
  the program result, not the deletion.
- Callee-saved: a caller value in a callee-saved register survives a
  callee that uses `asm`; and (until supported) naming `rbx` is E5905.

### 10.3 Negative tests (each: exact error code, span, all 3 languages)

One test per row of §8 (E5901–E5912), plus: duplicate operand names,
positional/named placeholder mixing, `in` operand that is also clobbered,
`bool` output via a 64-bit register, reference operand (`&x` directly),
struct operand, unknown option, `asm` in a `const`, `asm` in an
`unsafe fn` without inner block, template containing `.globl`, template
with a non-local label, two blocks using the same numeric label in one
function (must *pass*), and a template with a bogus mnemonic (E5912 with
span, not a temp path).

### 10.4 Trilingual equivalence tests

- The §4.2 examples and at least one program using **every** §3.1 concept
  are written in all three columns and in one mixed-column version; all
  four must produce **byte-identical** generated assembly (modulo source
  comments/line directives, which must themselves be shown to differ only
  there) and identical program output.
- Each negative test in §10.3 is run under all three diagnostic-language
  settings; code and span identical, message in the selected language.
- Reserved-word test: each of the 63 spellings used as an identifier is
  rejected in each language mode.

### 10.5 Robustness

- Fuzz the template/operand grammar (random operand lists, placeholder
  soup, unbalanced braces): compiler must error or assemble, never crash,
  hang, or emit code for a rejected block.
- Register-pressure stress: a function with many live values around a
  many-operand block compiles and runs correctly, or fails with a clear
  diagnostic — never silently wrong code.

## 11. Acceptance criteria

This slice is done only when **all** of the following are true and the
evidence is recorded in the repo (test output and numbers, not prose):

1. §10.1–10.5 tests exist, run in the project's normal test command, and
   pass; the count of new tests is reported.
2. Trilingual byte-identity (§10.4) is demonstrated, including
   diagnostics in all three languages for every §8 code.
3. No safe-code path can reach `asm` (E5901 test), and no `asm` block can
   be deleted, duplicated, or reordered contrary to its declarations
   (§10.2 tests).
4. Benchmarks in §12 are run and recorded with machine, compiler versions,
   and raw numbers; any claim of parity/superiority quotes them.
5. Documentation (language reference + Bangla learning material, per
   project rules) describes the feature as implemented, with the §7
   contract stated for learners in plain Bangla as well as English.
6. Deferred items (§9) are listed as unimplemented in the same docs —
   absence is stated, not implied away.

Until then, the honest status line for any report is:
**"Inline assembly: specified (doc 59), not implemented."**

## 12. Comparison criteria: C vs Rust vs Go

The charter's three yardsticks, applied to this slice. Each criterion is
a measurement or a checkable fact, not an adjective. Thresholds are
proposals for the implementation commit to confirm or renegotiate with
data; none has been measured yet.

### 12.1 Fast as C (runtime)

- **Zero-overhead check:** a `popcnt`/`lzcnt`/CRC32 loop written with
  Pirbaba `asm`, the same loop in C with GCC extended asm (`gcc -O2`),
  and the same loop in C with intrinsics, over identical input buffers.
  Criterion: Pirbaba geomean within noise of the better C version
  (proposed bound: ≤ 2% slower, with run-to-run variance reported; a
  result inside variance is "equal", not "faster").
- **Empty-block cost:** an `asm("")` / `asm("nop")` in a hot loop adds no
  instructions beyond the template — verified by disassembly diff, not
  timing alone.
- **Constraint cost honesty:** where Pirbaba emits more moves around a
  block than GCC does for the equivalent C, the difference is counted in
  instructions and reported; "as fast as C" is not claimed for shapes
  where it is false.

### 12.2 Memory-safe as Rust (boundary checking)

- Every §8 diagnostic that Rust's `asm!` also catches (outside `unsafe`,
  type/constraint mismatch, bad options, unknown register) is caught by
  Pirbaba with a span — checked by the §10.3 suite, itemised against
  Rust's behaviour in the implementation report.
- Borrow/definite-assignment treatment (§6.1) matches Rust's: `out`
  initialises, `inout` mutably borrows, references are not operands.
  Divergences, if any survive implementation, are listed explicitly.
- Where Pirbaba is deliberately stricter than Rust (explicit clobber list
  available, `unsafe` block required even in `unsafe fn`, directives
  banned from templates), the strictness is documented as a design
  choice with its cost, not marketed as a safety proof: the template
  contents remain unchecked in both languages, and §7 says so.

### 12.3 Compile fast as Go (compile time)

- **Per-block cost:** compile a generated file with N `asm` blocks
  (N = 0, 100, 1000) in Pirbaba, the equivalent Go file using separate
  Plan 9 assembly + declarations, and for reference the Rust `asm!`
  equivalent; report wall time and marginal cost per block. Criterion:
  Pirbaba's marginal cost per block is in Go's class (proposed bound:
  total compile time ≤ 2× the Go equivalent at N = 1000, same machine,
  cold and warm cache reported separately) — inline asm must not become
  the reason Pirbaba compiles slowly.
- **No hidden passes:** template handling is string substitution plus
  assembler invocation already being paid for; if implementation adds a
  per-block subprocess or a template parser, its cost appears in the
  numbers above and is justified or removed.
- **Error-path speed:** a file full of E5901/E5904 errors fails fast with
  all diagnostics, in time comparable to Go's error path on the
  equivalent broken file — measured, not assumed.

### 12.4 What "better" would have to mean

Pirbaba does not need to beat all three at their own game in this slice.
It needs: C's reach (any instruction, explicit registers, memory
operands) without C's unchecked constraint dialect; Rust's checked
boundary without giving up the explicit clobber list; and Go's compile
speed without Go's separate-file ceremony — plus the one thing none of
them has: the whole surface, keywords and diagnostics alike, in English,
Bangla script, and Banglish at 1:1:1. Each clause of that sentence maps
to a test or measurement above; if a clause cannot be pointed at
evidence, it comes out of the sentence.

---

*Worker 59/100, v2 restart. Design document only; no code, tests, or
other files were changed for this slice.*
