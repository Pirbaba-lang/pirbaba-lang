# Pirbaba v2 — SSA IR Design, Basic Blocks, Phi Nodes, and IR Verification

| Field | Value |
|---|---|
| Worker slice | 43/100, v2 |
| Status | **Design specification only — unimplemented** |
| Scope | SSA intermediate representation (IR), basic blocks, phi nodes, IR verification |
| Non-scope | Parser, type checker, borrow checker, optimizer implementation, register allocator, machine-code emission |
| Audience | Compiler implementers, reviewers, test authors |

> **Honesty note.** Nothing in this document claims that Pirbaba currently
> has an SSA IR, a builder, a verifier, or tests for any of them. Every
> "must" below is a requirement for a future implementation, and every
> acceptance criterion is a gate that implementation has yet to pass.
> Code fragments are illustrative textual IR, not output from a running
> compiler.

---

## 1. Purpose and position in the pipeline

The SSA IR is the single, typed, target-independent representation between
the typed AST / HIR and target code generation:

```text
source
  -> lex / parse
  -> resolve + type-check            (HIR, typed, desugared)
  -> lower to SSA IR                 (this document)
  -> verify IR                       (this document, §10)
  -> IR optimisation passes          (each pass re-verified in debug builds)
  -> lower to machine IR / object    (out of scope)
```

Design goals, in priority order:

1. **Verifiability.** Every invariant an optimisation relies on is stated
   here and machine-checked by the verifier. If it is not checked, passes
   must not assume it.
2. **Single assignment.** Every SSA value is defined exactly once, by one
   instruction or phi, in one block. Uses are dominated by definitions
   (with the phi-edge exception, §6.3).
3. **Explicit control flow.** No implicit fallthrough, no hidden branches,
   no exceptions-as-control-flow unless modelled as terminators (§5.4).
4. **Explicit memory.** Loads, stores, and calls are instructions with
   stated effects; nothing else reads or writes memory (§7.4).
5. **Determinism.** The same HIR lowers to byte-identical textual IR.
   Block order, value numbering in printed form, and iteration order over
   maps/sets must not depend on hash seeds or addresses.
6. **Small core.** A closed instruction set that a new contributor can
   enumerate. Extensions go through intrinsics with declared signatures,
   not new opcodes, unless the verifier must understand them.

Non-goals for v2:

- A stable public IR format or cross-version compatibility. Textual IR is
  a debugging and testing surface, not an ABI.
- SSA form for aggregates in memory (SROA-style scalarisation is an
  optimisation, not a lowering obligation).
- Continuations, coroutines, or async state machines. If added later they
  lower to ordinary blocks before or within this IR; they do not get
  special terminators in v2.
- Garbage-collector statepoints. If a GC is ever adopted, safepoints are a
  separate design that must amend §7.4 and §10.

---

## 2. Terminology

| Term | Meaning |
|---|---|
| Module | One compilation unit's IR: functions, globals, type table, string/data constants. |
| Function | A named or anonymous callable with a signature, entry block, and a set of blocks. Declaration (no body) vs definition (has blocks). |
| Basic block | A maximal straight-line sequence: zero or more phis, zero or more non-terminator instructions, exactly one terminator. |
| Value | The result of an instruction, phi, function parameter, or constant. Immutable, typed. |
| Phi | A block-head instruction selecting a value based on which predecessor edge control arrived on. |
| Dominator | Block A dominates B iff every path from entry to B passes through A. Strict dominance excludes A = B. Immediate dominator: closest strict dominator. |
| Dominance frontier | Blocks where a definition's dominance ends; where phis are required (Cytron et al.). |
| Critical edge | Edge A→B where A has >1 successors and B has >1 predecessors. Must be split before phi elimination / edge-local code motion. |
| Terminator | Final instruction of a block; transfers control (branch, return, unreachable, …). |
| Verifier | A pass that checks all invariants in §10 and reports structured diagnostics; it never mutates IR. |

---

## 3. Module structure

```text
Module
  name: String
  target: TargetTriple?        -- informational at this layer; see §3.1
  types: [TypeDef]             -- named structs/enums after monomorphisation
  globals: [Global]            -- name, type, linkage, initialiser?, mutability
  functions: [Function]        -- declarations and definitions, source order
  constants: interned pool     -- strings, byte blobs
```

Rules:

- **M1.** Names of globals and functions are unique within a module.
  Linkage is one of `internal`, `export`, `import`.
- **M2.** A declaration has a signature and no blocks. A definition has a
  signature and ≥1 block. A function may not be both.
- **M3.** Every referenced type, global, and callee must be declared in the
  module or be a declared intrinsic (§8). No dangling symbol references.
- **M4.** Generics do not exist at this layer. Input HIR is monomorphised;
  if generic lowering is ever moved into IR, this document must be revised
  first. (Open question Q1, §14.)

### 3.1 Target independence

Types carry sizes/alignment only through an explicit `DataLayout` supplied
to the verifier and to passes that need it (e.g. `sizeof` folding). The IR
itself does not bake in pointer width: `ptr` is an opaque pointer type
(§4). A module records the layout it was lowered for; verifying a module
against a different layout is an error, not a silent reinterpretation.

---

## 4. Type system of the IR

The IR type set is deliberately smaller than the source type system.
Source-level distinctions that do not affect code generation (e.g. distinct
newtypes with identical layout) are erased before lowering; distinctions
that do (signedness for division, float width, calling convention) are kept.

| Type | Meaning | Notes |
|---|---|---|
| `void` | No value | Only as function return type. |
| `bool` | 1-bit logical | Stored as i8 in memory; SSA values are 0/1 only (§10, V-T4). |
| `i8 i16 i32 i64 i128` | Signed integers | Two's complement, wrapping arithmetic unless `nsw`/`nuw` flags present (§7.2). |
| `u8 u16 u32 u64 u128` | Unsigned integers | Distinct from signed in IR so `div`/`rem`/comparisons need no extra flag. |
| `f32 f64` | IEEE-754 binary32/64 | No `f16`/`f128` in v2; no x87 80-bit. |
| `ptr` | Opaque pointer | Pointee type lives on load/store/GEP-like instructions, not on the pointer. Address spaces: v2 has exactly one (generic); see Q2. |
| `{T1, T2, …}` | Struct (by value) | Fields accessed by index via `extract`/`insert`. Layout = declaration order, C-like alignment per DataLayout. Packed structs need an explicit attribute, not a separate type. |
| `[N x T]` | Fixed array (by value) | `N` is a compile-time constant ≥ 0. |
| `fn(T…) -> T` | Function pointer | Signature includes calling convention (§8.2). |
| `!T` / never | Bottom type | Type of `unreachable`-terminated expressions; not storable, not a phi input from a reachable edge. |

Rules:

- **T1.** No implicit conversions. Every width/sign/float conversion is an
  explicit instruction (§7.3). A phi's inputs all have exactly the phi's type.
- **T2.** No `null` type and no untyped constants. Every constant literal in
  textual IR is typed (`i32 42`, `ptr null`, `bool true`).
- **T3.** Recursive types only through `ptr`. A struct may not contain
  itself by value, directly or transitively (verifier V-T2).
- **T4.** `bool` is not an integer type: arithmetic on `bool` is rejected;
  use `and`/`or`/`xor`/`not` logical ops or `zext` to an integer first.

---

## 5. Basic blocks and control flow

### 5.1 Block structure

```text
Block
  id: BlockId                  -- dense, stable within a function build
  label: String?               -- debug/textual only, unique per function
  phis: [Phi]                 -- possibly empty, always first
  instrs: [Instr]              -- non-terminators, in execution order
  terminator: Terminator       -- exactly one, always last
  preds / succs: derived       -- computed from terminators, never stored
                                  as independent truth (see B6)
```

Invariants:

- **B1.** The first block of a definition is the entry block. It has no
  predecessors and no phis.
- **B2.** Every block ends with exactly one terminator; no instruction
  follows a terminator; terminators appear nowhere else.
- **B3.** Phis precede all non-phi instructions. All phis in a block execute
  simultaneously on entry (§6.2).
- **B4.** Every successor named by a terminator is a block in the same
  function. Cross-function control transfer is only via `call`/`return`.
- **B5.** Unreachable blocks are permitted in freshly lowered IR (they make
  lowering simpler) but must be well-formed, and the verifier reports them
  as a warning, not an error. Optimisation passes may assume nothing about
  them except well-formedness. A dedicated `prune-unreachable` pass removes
  them; after it runs, reachability is total.
- **B6.** Predecessor lists are derived from terminators by one shared
  utility. Code must not maintain a second, hand-updated pred list; stale
  preds are the classic source of phi corruption.
- **B7.** Block order in the function is layout order for printing and
  eventual emission. It carries no semantics. Entry is first (B1); other
  blocks should be emitted in reverse postorder by lowering for readability,
  but passes must not depend on it.

### 5.2 Terminators

| Terminator | Form | Semantics |
|---|---|---|
| `br` | `br label %bb` | Unconditional jump. |
| `br_if` | `br_if %cond, label %then, label %else` | `%cond: bool`. Both targets may be the same block (degenerate; verifier warns, folder removes). |
| `switch` | `switch %v, label %default [i32 0 => label %a, …]` | Integer scrutinee; case values unique, typed as scrutinee. |
| `ret` | `ret` / `ret %v` | Type must match function return type; `void` functions use bare `ret`. |
| `unreachable` | `unreachable` | Control must never arrive. Reaching it is UB; codegen may trap or fall through, but must not silently continue into the next block's semantics. |
| `trap` | `trap "reason"?` | Defined abort (panic/bounds-check failure path). Distinct from `unreachable`: `trap` is reachable by design. |

### 5.3 Loops

Loops are not a distinct IR construct. A loop is a header block with a
back-edge; the header's phis are the loop-carried values. Loop *analysis*
(natural loops, reducibility) is a pass-level concern. Lowering must
produce reducible flow for structured source constructs; irreducible flow
can only arise from source-level `goto`-like features if Pirbaba ever adds
them (Q3). The verifier does **not** require reducibility — passes that
need it must check or establish it themselves.

### 5.4 Calls, unwinding, and effects on control flow

- `call` is a non-terminator instruction. It returns normally to the next
  instruction. There is no `invoke`/landing-pad pair in v2.
- If Pirbaba adopts panic-unwinding (vs abort), unwinding must be modelled
  explicitly — either as a terminator with normal/unwind successors or as
  a returned status value — by amending this section. Silent unwinding
  through SSA blocks would invalidate dominance reasoning for cleanup code
  and is forbidden.
- `trap` (§5.2) is the v2 panic path: abort, no unwinding, no cleanup
  blocks. Destructors/`defer`-like cleanup, if any, are ordinary blocks on
  normal paths and are skipped on `trap` by definition. This must match
  the language-level panic specification; if it does not, the language
  spec wins and this section changes.

---

## 6. Phi nodes

### 6.1 Form

```llvm
%bb.loop:
  %i   = phi i64 [0, %bb.entry], [%i.next, %bb.loop]
  %sum = phi i64 [0, %bb.entry], [%sum.next, %bb.loop]
  %done = icmp.ge i64 %i, %n
  br_if %done, label %bb.exit, label %bb.body
```

A phi has: a result type, and one `(value, predecessor-block)` input per
predecessor edge. Inputs are keyed by predecessor block, not by position.

### 6.2 Semantics

All phis in a block execute **simultaneously**: on entry from predecessor
`P`, each phi takes its `P`-input value, where input values are read as
they were at the end of `P` (for a back-edge, the previous iteration's
values). The canonical bug this forbids is sequential assignment breaking
a swap:

```llvm
%bb.loop:
  %a = phi i32 [%a0, %bb.entry], [%b, %bb.loop]   ; swap a/b each iteration
  %b = phi i32 [%b0, %bb.entry], [%a, %bb.loop]
```

Sequential copy semantics would make both equal; simultaneous semantics
swaps. Phi elimination (§9.3) must insert parallel copies, not a naive
sequence.

### 6.3 Phi invariants

- **P1.** Exactly one input per predecessor block: no missing predecessor,
  no input for a non-predecessor, no duplicate predecessor. (If a
  terminator lists the same successor twice, e.g. degenerate `br_if`,
  that is still one predecessor edge for phi purposes.)
- **P2.** Every input value has the phi's type (T1).
- **P3.** Dominance, phi form: an input value for edge `P → B` must be
  defined in a block that dominates `P`, or be defined in `P` itself, or
  be a constant/parameter. Equivalently: the use is considered to occur
  at the end of `P`, not at the top of `B`. This is the one exception to
  "definition dominates use" and the verifier implements it as such.
- **P4.** A phi with a single predecessor is legal but degenerate; lowering
  should not produce it, and a cleanup pass removes it. The verifier warns.
- **P5.** A phi whose inputs are all the same value (or itself plus one
  other value) is legal; simplification is an optimisation's job, not the
  verifier's. The verifier must not reject it.
- **P6.** Entry block has no phis (B1, since it has no predecessors, P1
  would already force zero inputs; stated explicitly for diagnostics).

### 6.4 Construction during lowering

Two sanctioned construction strategies; lowering picks one per function
and does not mix them ad hoc:

1. **Direct SSA construction (Braun et al., "Simple and Efficient
   Construction of Static Single Assignment Form").** Lowering tracks the
   current definition of each source variable per block, creates phis on
   demand for incomplete blocks, and seals blocks when all predecessors
   are known. Preferred for structured control flow: no separate mem2reg
   pass needed for scalar locals.
2. **Alloca + mem2reg (Cytron et al.).** Lower every mutable local to a
   stack slot (`alloca` in entry block), emit loads/stores, then promote:
   compute iterated dominance frontiers, insert phis, rename. Simpler
   lowering, needs a correct dominance-frontier implementation.

Either way, the *result* must satisfy §6.3 and §10; the verifier is the
contract, not the algorithm. Whichever strategy is chosen, it needs its
own design note and tests (§11) before implementation; this document does
not pick a winner. Recommendation: Braun-style for the main lowering
path, because it avoids materialising slots for every local and handles
`break`/`continue` with values naturally; keep mem2reg as a later
optimisation for address-taken-then-escaped locals. This is a
recommendation, not a decision (Q4).

### 6.5 Critical edges

Phi elimination and any pass inserting code "on an edge" require the edge
to be split if it is critical (§2). Edge splitting inserts a new block
with a single `br`, rewrites the predecessor terminator, and rewrites the
successor's phi inputs to name the new block as predecessor. The utility
for this is shared, tested (§11.3), and is the only sanctioned way to do
it; open-coding it in passes is forbidden because P1 is easy to break.

---

## 7. Instructions and values

### 7.1 Value identity

- Every instruction that produces a value defines exactly one SSA value.
  Instructions with no result (`store`, `call` to `void`, terminators
  other than value-carrying forms) define none.
- Values are referenced by identity (id), never by name. Names/labels are
  debug metadata; renaming must not change semantics or verifier outcome.
- Function parameters are values defined "before" the entry block and
  dominate everything in the function.
- Constants are values with no defining block; they dominate all uses.

### 7.2 Arithmetic and logic

Integer: `add sub mul div rem and or xor shl shr.ushr?` — concretely:
`add`, `sub`, `mul`, `sdiv`, `udiv`, `srem`, `urem`, `and`, `or`, `xor`,
`shl`, `lshr`, `ashr`, `neg` (sugar for `sub 0, %x` is **not** used; `neg`
is a real opcode so flags attach cleanly), comparisons
`icmp.{eq,ne,lt,le,gt,ge}` with signedness from operand type.
Float: `fadd fsub fmul fdiv frem fneg`, `fcmp.{eq,ne,lt,le,gt,ge}` plus
explicit NaN handling: ordered comparisons are false if either operand is
NaN; there is no unordered variant in v2, and `fcmp.ne` with NaN is true
only via the ordered definition — the exact truth table must be pinned in
the implementation's instruction reference and tested (§11.2), because
this is where silent miscompiles breed.

Flags (each optional, each a verifier-checked promise):

- `nsw` / `nuw`: signed/unsigned overflow does not occur; if it does, the
  result is poison (see §7.5). Only on `add/sub/mul/neg/shl`.
- Exactness flags on division/shifts (`exact`) are **not** in v2. Add only
  with a demonstrated optimiser need.

Division/remainder by zero and `INT_MIN / -1`: **trap** semantics at IR
level (lowering emits an explicit check + `trap` block, or the instruction
is defined to trap and codegen emits the check). It is not UB and not
poison. Rationale: a young language should not hand optimisers a UB
licence around the most common arithmetic fault. Shifts by ≥ bit width:
defined as masking the shift amount modulo bit width? No — **also trap**
via lowering check, for the same reason, unless the language spec says
otherwise (Q5). Whatever is chosen, IR semantics and language semantics
must be stated in one place and cross-referenced.

### 7.3 Conversions and aggregates

`trunc`, `zext`, `sext`, `fptrunc`, `fpext`, `fptosi`, `fptoui`, `sitofp`,
`uitofp`, `bitcast` (same-size, between int/float/ptr-sized int only),
`inttoptr`, `ptrtoint` (both require an explicit provenance warning in
docs; optimiser must treat results conservatively, §7.4).
Aggregates: `extract %agg, idx`, `insert %agg, %val, idx`,
`extractelem`/`insertelem` for arrays with constant or value index —
value-index array access on by-value arrays is legal but expected to be
lowered to memory by codegen; bounds are the language layer's problem,
already checked before IR or via explicit `trap` blocks.

`select %cond, %a, %b` exists (branchless choice); it is not a phi and has
no predecessor structure. Both arms are always evaluated — lowering must
not use `select` to hide a trapping or effectful operation.

### 7.4 Memory and effects

- `alloca T, count?` — stack slot; only in entry block (verifier V-M1) so
  that frame layout is static and mem2reg reasoning is simple. Result is
  `ptr`. Alignment attribute optional, power of two.
- `load T, %ptr` / `store %val, %ptr` — typed, with optional alignment.
  Volatile/atomic variants are **not** in v2 core; atomics are intrinsics
  (§8) until concurrency design lands (Q6).
- `gep T, %ptr, idx…` (get-element-pointer): pure address arithmetic, no
  dereference, no bounds check. Indexing rules (first index steps over
  whole `T`s, subsequent indices descend into aggregates) must be
  specified with worked examples in the instruction reference; GEP is
  historically the most mis-implemented IR instruction in every compiler
  that has one.
- Every instruction is classified by effect: `pure` (arithmetic, phis,
  select, conversions, gep), `read-mem` (load, some calls), `write-mem`
  (store, some calls), `control` (terminators, trap). The classification
  table is part of the spec; passes consult it, never re-derive it.
- **Aliasing rule (v2, conservative):** any `store` or unknown `call` may
  alias any `load`. No TBAA, no `restrict`/`noalias` attributes, no
  provenance-based optimisation in v2. This costs performance and buys
  correctness while the language's aliasing story is young. Relaxing it
  requires a language-level aliasing specification first (Q7).
- Null dereference, use-after-free, data races: language-level UB or
  checked traps per the language spec; the IR neither checks nor licenses
  optimisation based on their absence in v2 (no `nonnull`/`dereferenceable`
  attributes yet).

### 7.5 Poison and undef

v2 has **no `undef`**. It has poison only as the result of violating an
`nsw`/`nuw` promise (§7.2). Poison propagates through pure instructions,
is not a trap, and materialising poison in a branch condition, address, or
stored value is UB. If the optimiser never emits `nsw`/`nuw`, poison never
arises; lowering from source must not emit the flags unless the language
semantics guarantee no overflow (e.g. checked arithmetic already trapped).
This minimal stance is deliberate: full poison/undef semantics (LLVM-style)
are a research project, not a v2 feature.

### 7.6 Debug and source mapping

Every instruction may carry a source span (file, line, col) and every
value an optional debug name. Spans are metadata: the verifier checks they
are well-formed if present, passes must preserve or deliberately drop
them, and no optimisation decision may depend on them. Variable-level
debug info (DWARF-style location lists) is out of scope for v2; span-level
mapping is the v2 obligation because diagnostics and profiling need it.

---

## 8. Calls and intrinsics

### 8.1 Calls

`%r = call @func(args…)` / `call @func(args…)` for `void`. Callee is a
function declaration/definition in the module or a `fn`-typed value
(indirect call). Argument count/types and return type must match the
signature exactly (verifier V-C1). No varargs in v2 core; C-variadic FFI,
if needed, is an intrinsic-mediated escape hatch (Q8).

### 8.2 Calling conventions

Signature carries a convention tag: `pirbaba` (default, internal),
`c` (platform C ABI). Only `c` functions may be `export`/`import` across
the FFI boundary. Struct-by-value across `c` follows the platform ABI
classification, which is a codegen concern; the IR records the intent and
codegen must either implement it or reject with a diagnostic — never
silently pass by pointer.

### 8.3 Intrinsics

Namespaced `@pirbaba.intrinsic.<name>`, declared signatures, effect class
declared per intrinsic. Initial set (design targets, not implemented):
`memcpy`, `memset`, `memcmp`, `trap`-with-message, atomic load/store/RMW
(pending Q6), `cttz`/`ctlz`/`popcount`, float `sqrt`/`fabs`/`floor`/
`ceil`/`round`. An intrinsic the codegen cannot lower is a compile error
at codegen, not a verifier error; the verifier checks signature/effects
only.

---

## 9. Lowering obligations and phi elimination

### 9.1 From HIR to IR

Lowering must guarantee, and the verifier then checks:

- Structured constructs (`if`, loops, `match`/`switch`, short-circuit
  `and`/`or`) become blocks + phis/`select` per §5–§6; short-circuit
  operators with effectful RHS must become branches, never `select`.
- Every source variable that is address-taken or captured by reference is
  an `alloca` + load/store; scalar locals not address-taken are SSA values
  (under Braun construction) or allocas awaiting mem2reg (under Cytron).
- `break`/`continue`/`return` with values thread values through phis at
  the join/exit block, including multi-level breaks if the language has
  labelled breaks.
- No block is left without a terminator at any observable point: builder
  API makes "current block unterminated, start new block" either
  impossible by construction or a builder-time assertion, not a verifier
  surprise.

### 9.2 Builder API (design requirement)

A builder object owns: current function, current block, insertion point.
It exposes `emit_*` per instruction, `branch_to`, `seal_block` (Braun),
and a `finish_function` that runs the verifier in debug builds. Direct
mutation of block instruction lists outside the builder and sanctioned
pass utilities (edge splitting, phi rewriting) is forbidden by convention
and, where the host language allows, by encapsulation.

### 9.3 Phi elimination (toward codegen)

Before register allocation, phis become parallel copies on predecessor
edges (after critical-edge splitting, §6.5), with cycle-breaking via a
scratch temporary (the swap example, §6.2). Lost-copy and swap problems
are the known failure modes; the implementation must cite its algorithm
(e.g. Sreedhar & Gao) and test both problems explicitly (§11.3). Phi
elimination output is machine-ish IR and is **not** re-verified by this
document's verifier; it needs its own checks in the codegen design.

---

## 10. IR verification

### 10.1 Principles

- The verifier is a pure function `verify(module, layout) -> [Diagnostic]`.
  It never mutates, never panics on malformed IR (malformed input is its
  whole job), and reports **all** errors it can find, not just the first,
  up to a sane cap (e.g. 100) with a truncation note.
- Diagnostics are structured: stable error code, function/block/instruction
  location, human message, and the offending values. Textual rendering is
  a separate layer (and localisable later; codes are the stable part).
- Verification runs: after lowering (always), after each optimisation
  pass in debug/CI builds, and on demand via a `--verify-ir` flag in
  release builds. A verifier failure is a compiler bug, reported as such
  ("internal error: invalid IR after pass X"), never as a user error.
- Complexity target: near-linear in module size. Dominator computation is
  the only super-linear risk; use Lengauer–Tarjan or iterative bitsets
  with a documented size threshold. Verification must not become the
  reason developers disable it.

### 10.2 Check catalogue

Structural:

- **V-S1** Module/function/block name and id uniqueness (M1, §5.1).
- **V-S2** Entry block exists, is first, has no preds, no phis (B1, P6).
- **V-S3** Exactly one terminator per block, in last position (B2);
  phis only at block head (B3).
- **V-S4** All branch/switch targets exist in the same function (B4);
  switch case values unique and correctly typed.
- **V-S5** Declaration/definition exclusivity (M2); all referenced
  symbols/types declared (M3); recursive-by-value types rejected (T3).

SSA and dominance:

- **V-D1** Every value defined exactly once; parameters and constants are
  the only non-instruction definitions (§7.1).
- **V-D2** Every non-phi use is dominated by its definition (same-block
  uses must come after the definition in instruction order).
- **V-D3** Phi inputs satisfy edge-dominance (P3).
- **V-D4** Phi arity/predecessor correspondence (P1); phi input types (P2).
- **V-D5** No use of a value in a block unreachable from entry unless the
  definition also is in that unreachable region or dominates it — i.e.
  unreachable code gets no free pass on V-D2/V-D3. (Decided: strict.
  Lenient unreachable handling hides real bugs; lowering can emit
  `unreachable` blocks that are still well-formed.)

Typing:

- **V-T1** Operand types match opcode requirements exactly (T1, T4);
  comparison operands agree with each other; result is `bool`.
- **V-T2** Aggregate indices in bounds for struct/array type; `extract`/
  `insert` value types match field types.
- **V-T3** `ret` type matches signature; `br_if` condition is `bool`;
  `switch` scrutinee is integer.
- **V-T4** `bool` constants are only `true`/`false`; no `bool` arithmetic.
- **V-T5** Conversion legality: `trunc` narrows, `zext`/`sext` widen,
  float conversions between float types, `bitcast` size-preserving per
  DataLayout. Same-type "conversion" is rejected (it is always a bug).
- **V-T6** `gep` index types are integers; descending indices are in
  bounds for struct fields; array indices may be any integer value.

Memory and calls:

- **V-M1** `alloca` only in entry block; count, if present, is a positive
  constant or a value defined in entry block; alignment is a power of two.
- **V-M2** `load`/`store` pointer operand is `ptr`; stored/loaded type
  matches instruction type; no load/store of `void`/never.
- **V-C1** Call arity/types/return match callee signature; indirect callee
  is `fn`-typed (§8.1).
- **V-C2** Intrinsic calls match declared intrinsic signatures and effect
  classes (§8.3); unknown intrinsic name is an error.
- **V-C3** Calling-convention/linkage combination legal (§8.2): `export`/
  `import` implies `c` convention.

Flags and metadata:

- **V-F1** `nsw`/`nuw` only on permitted opcodes (§7.2); no unknown flags.
- **V-F2** Source spans, if present, are well-formed (ordered, in-file).
- **V-F3** DataLayout of module matches the layout supplied to verify (§3.1).

Warnings (not errors): unreachable blocks (B5), single-predecessor phis
(P4), degenerate `br_if` with identical targets, unused instruction
results with `pure` effect. Warnings are counted and printable; CI may
promote specific warnings to errors per-pass.

### 10.3 What the verifier does not check

Semantic equivalence to source, optimisation correctness, termination,
stack-overflow freedom, ABI correctness beyond V-C3, and anything
requiring alias analysis. Stating this explicitly matters: "verified IR"
means *well-formed* IR, not *correct* compilation. Correctness evidence
comes from the test programme in §11.

---

## 11. Test programme (to be built with the implementation)

No tests exist yet. The following are requirements, organised so each
maps to spec clauses. Test names should cite clause ids (e.g.
`verify_rejects_phi_missing_pred_V_D4`).

### 11.1 Unit tests

- Builder: emitting into sealed/finished blocks fails; unterminated block
  at `finish_function` fails (§9.2).
- Textual printer/parser round-trip: `parse(print(ir)) == ir` for every
  instruction, terminator, phi form, flag, and type in §4–§8.
- Dominator computation on hand-drawn CFGs: diamond, nested loops,
  loop-with-break, irreducible graph, unreachable component.
- Edge splitting: critical, non-critical, self-loop, degenerate `br_if`
  edges; phi inputs rewritten correctly in each (§6.5).

### 11.2 Verifier negative tests

One minimal malformed module per check in §10.2, asserting the exact error
code. Plus: verifier never panics on fuzzed/mutated IR (§11.4), reports
multiple independent errors in one run, and accepts the legal-but-degenerate
forms (P4, P5, unreachable-but-well-formed blocks) with warnings only.

### 11.3 Construction and phi tests

- Lowering goldens (textual IR snapshots) for: `if`/`else` joins, while/
  for loops with loop-carried values, nested loops with `break`/`continue`
  carrying values, short-circuit operators, `switch` joins, early `return`
  from nested blocks.
- Phi semantics: the swap loop (§6.2) executes correctly through phi
  elimination; lost-copy scenario (phi input overwritten on the edge)
  covered explicitly.
- If mem2reg is built: promotion of allocas with multiple stores, partial
  promotion refusal (address escapes), iterated-dominance-frontier phi
  placement on a CFG needing iterated (not single-step) frontiers.

### 11.4 Property and fuzz tests

- Random well-formed CFG generator → verifier accepts; single-mutation
  variants (drop a phi input, retarget a branch, swap operand types) →
  verifier rejects with a code from §10.2, never panics, never hangs.
- Random straight-line arithmetic vs a reference interpreter for the IR:
  an IR interpreter is a required test oracle (and doubles as a const-
  evaluation engine later). Division-by-zero trap, shift trap, `fcmp`
  NaN table, and poison propagation each get directed cases (§7.2, §7.5).
- Determinism: lowering the same fixture twice (and in shuffled map-
  iteration environments where feasible) yields byte-identical text (§1).

### 11.5 End-to-end

- Golden programs compiled through IR to execution (once codegen exists):
  recursion, mutual recursion, loops with carried state, struct/array
  manipulation, FFI call to a C function. Until codegen exists, the IR
  interpreter (§11.4) is the execution oracle and e2e tests run against it.
- Pass-pipeline test: verifier runs after every pass in CI; a deliberately
  broken test pass is caught and reported with the pass name (§10.1).

---

## 12. Acceptance criteria

The SSA IR slice is done when **all** of the following hold, evidenced by
CI output and linked test names — not by assertion:

1. **Spec fidelity.** Instruction reference enumerates every opcode,
   terminator, flag, and intrinsic with typing rules matching §4–§8;
   every §10.2 check id maps to ≥1 negative test (§11.2).
2. **Construction.** Lowering covers the §11.3 golden set; verifier passes
   on 100% of lowered fixtures with zero warnings except documented ones.
3. **Phi correctness.** Swap and lost-copy tests pass through phi
   elimination; critical-edge splitting tests pass (§11.1, §11.3).
4. **Verifier robustness.** Fuzz/mutation suite runs in CI with no panic,
   no hang, no false accept on the mutation classes in §11.4; runtime of
   the suite is budgeted and reported.
5. **Determinism.** Byte-identical textual IR across repeated runs on the
   fixture corpus (§11.4).
6. **Performance sanity.** Verifier + lowering time on the largest fixture
   is measured and recorded; no quadratic blow-up on a synthetic
   10k-block function (dominator algorithm choice documented, §10.1).
7. **Diagnostics.** A verifier failure prints error code, function, block,
   instruction, and offending values; snapshot-tested for ≥5 check ids.
8. **No silent scope creep.** Anything in §1 non-goals or §14 open
   questions that got implemented anyway is either removed or this
   document is amended first, in the same change.

Explicitly **not** acceptance evidence: line counts, module counts,
"passes on my machine", or IR that merely looks right in a snapshot
without the verifier and interpreter agreeing.

---

## 13. Comparison criteria: C, Rust, Go

How the design above stacks up against the reference points, and the
criteria any future revision should re-score. (Descriptions are of the
well-known public designs: LLVM IR / GCC GIMPLE for C, Rust MIR, Go SSA.)

| Criterion | C (LLVM IR / GCC GIMPLE) | Rust (MIR) | Go (`cmd/compile` SSA) | Pirbaba v2 (this spec) |
|---|---|---|---|---|
| SSA form | LLVM: strict SSA + phis. GIMPLE: SSA for scalars, memory for aggregates. | Not SSA: places + assignments; SSA-like analyses built on top. | SSA with phis; values numbered, blocks explicit. | Strict SSA + phis (§6). Closest to LLVM/Go. |
| Phi representation | Explicit phi instructions, predecessor-keyed. | None (no phis; joins merge places). | Explicit phi values. | Explicit, predecessor-keyed (P1). |
| Verification | LLVM verifier is the gold standard: structural, dominance, typing; runs in debug pipelines. | MIR validation passes; borrow checking is the deep check, not IR well-formedness alone. | Internal consistency checks (`ssa.Check`-style) in compiler tests; less of a public contract. | Full catalogue §10.2, modelled on LLVM's role; must earn parity via §11.2. |
| Memory model | Rich: alias metadata, TBAA, `noalias`, atomics, volatile, poison/undef fully specified. | Stack places, references with lifetimes erased by codegen time; aliasing from borrow rules. | Conservative, GC-aware; write barriers explicit. | Deliberately conservative: no alias metadata, no atomics in core, minimal poison (§7.4–7.5). |
| Types in IR | First-class structs/arrays/vectors; opaque pointers (modern LLVM). | Rich place types, ADTs, closures; monomorphised. | Machine-ish types, tuples for multi-results. | Small closed set, opaque `ptr`, monomorphised input (§4). |
| Control flow | Terminators incl. `invoke` for unwinding, `switch`, indirect branches. | Terminators incl. unwind edges, `Drop`, `Call` with cleanup. | Terminators incl. panic paths; GC safepoints. | No unwinding in v2; `trap` only (§5.4). Biggest deliberate divergence. |
| Debug info | DWARF metadata, location tracking through opts. | Debuginfo via LLVM; MIR spans. | Line tables, inlining info. | Span metadata only (§7.6). |
| Extensibility | Intrinsics + metadata; huge surface. | Compiler-internal; unstable by design. | Compiler-internal; arch-specific lowering rules generated. | Intrinsics with declared effects (§8.3); internal and unstable, like Rust/Go. |
| Compile speed | LLVM opt pipeline can dominate build time. | MIR borrow check + LLVM codegen dominate. | Fast; SSA is lean, passes are few and cheap. | Target: Go-like leanness. Verifier near-linear (§10.1); no heavyweight pass required. |
| Maturity / risk | Decades of hardening; semantics (poison etc.) still subtle. | Proven at scale; complexity budget spent on borrow checking. | Proven at scale; simplicity is the feature. | **Unimplemented.** Every row above is a design intent until §12 passes. |

Reading of the table for Pirbaba:

- Borrow LLVM's *verifier discipline* and phi semantics; do not borrow its
  full poison/undef/aliasing semantics in v2 (§7.5).
- Borrow Go's *restraint*: few passes, fast verification, internal-only IR.
- Rust MIR is the counter-model: if Pirbaba later needs borrow-check-style
  analysis, that analysis belongs on a MIR-like layer *above* SSA, not
  retrofitted into SSA phis. Decide before adding reference/lifetime
  concepts to this IR (Q9).
- C itself has no standard IR; "C criteria" really means the LLVM/GCC
  ecosystems. Pirbaba should not promise LLVM-IR compatibility or C ABI
  beyond the `c` calling convention (§8.2).

Scoring rule for future changes: a proposal that moves any row toward
LLVM-level complexity must name the optimiser or language feature that
needs it and the verifier checks (§10.2) and tests (§11) that come with it.

---

## 14. Open questions

- **Q1.** Monomorphisation before IR (assumed, M4) vs generic IR. Affects
  compile-time sharing and separate compilation.
- **Q2.** Address spaces (GPU/embedded targets?) vs single generic space.
- **Q3.** Source-level `goto`/labels, and whether irreducible flow must be
  supported or rejected at lowering.
- **Q4.** Braun-style direct construction vs alloca+mem2reg as the primary
  path (§6.4 recommendation: Braun).
- **Q5.** Shift-overflow and division semantics must be locked with the
  language spec (§7.2 proposal: trap).
- **Q6.** Atomics and memory ordering: intrinsics vs core instructions,
  and which memory model (C11-style? weaker?) the language promises.
- **Q7.** Aliasing story: when, if ever, `noalias`-style attributes enter,
  and what language guarantee justifies them.
- **Q8.** Variadic FFI and struct-by-value C ABI coverage (§8.1–8.2).
- **Q9.** Whether a MIR-like layer above SSA is needed for ownership/
  borrow analysis (§13), which would change what lowering into SSA means.
- **Q10.** Panic model: abort (`trap`, assumed §5.4) vs unwinding, and the
  cleanup/destructor semantics that follow.

Each question, when decided, amends the cited section in the same change
that implements the decision (§12.8).

---

## 15. References

- Cytron, Ferrante, Rosen, Wegman, Zadeck — "Efficiently Computing Static
  Single Assignment Form and the Control Dependence Graph" (1991).
- Braun, Buchwald, Hack, Leißa, Mallon, Zwinkau — "Simple and Efficient
  Construction of Static Single Assignment Form" (2013).
- Sreedhar, Gao — "A Linear Time Algorithm for Placing φ-Nodes" and the
  phi-elimination / parallel-copy literature (lost-copy, swap problems).
- Lengauer, Tarjan — "A Fast Algorithm for Finding Dominators in a Flowgraph"
  (1979).
- LLVM Language Reference Manual — IR structure, phi semantics, verifier
  role (design reference, not a compatibility target).
- Rust Compiler Development Guide — MIR design (counter-model, §13).
- Go compiler SSA documentation (`cmd/compile/internal/ssa`) — lean SSA
  design reference.

---

*End of slice 43. Status reminder: specification only; no IR, builder,
verifier, or tests exist yet, and §12 defines the evidence required before
anyone claims otherwise.*
