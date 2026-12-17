# 44 — Codegen Peephole Optimization (v2)

> **Status: SPEC ONLY — UNIMPLEMENTED.**
> No peephole pass, push/pop elimination, or compare-branch fusion exists in
> this repository today. There is no code, no test, and no measurement behind
> any claim in this document. Every rule below is a *requirement for a future
> implementation*, not a description of current behaviour. Nothing here may
> be cited as "Pirbaba does X" until the acceptance gates in §10 pass on a
> named commit with recorded numbers.
>
> Charter anchors (from `CHARTER.md`): trilingual 1:1:1; fast as C measured
> vs `gcc -O2`; memory-safe as Rust; compile-fast as Go; assembly bootstrap
> seed, self-hosting endgame; accurate over volume.

## 1. Purpose and scope

A naive stack-machine code generator is simple to write in assembly and easy
to prove correct, but it emits wasteful instruction sequences: values pushed
and immediately popped, comparisons materialised into a register only to be
tested and branched on, redundant moves, `add reg, 0`, and so on. Left alone,
that waste alone can put runtime several times behind `gcc -O2` on
expression-heavy code, which would break the charter's "fast as C" leg before
any higher-level optimization is even considered.

This document specifies a **peephole pass**: a late, local, windowed rewrite
pass over the emitted instruction stream (or over a pre-emission instruction
list with the same semantics) that removes or fuses short adjacent sequences
while preserving observable behaviour exactly.

In scope:

1. **Push/pop elimination** — removing matched stack traffic that only moves
   a value through memory (§5).
2. **Compare-branch fusion** — collapsing compare/test + materialise +
   test + conditional branch into a direct compare + conditional branch (§6).
3. **A small, closed catalogue** of other local rewrites: redundant moves,
   identity arithmetic, strength reduction of multiplication by a constant
   power of two, zeroing idiom, load/store forwarding within the window,
   jump-to-next-instruction removal, and branch inversion to remove an
   unconditional jump (§7).
4. **Correctness discipline**: per-rule proof obligations, a translation-
   validation strategy, and differential/property testing (§8, §9).
5. **Acceptance and C/Rust/Go criteria**: measurable gates, benchmark
   methodology, and explicit non-claims (§10, §11).

Out of scope (each belongs to its own slice; this pass must not grow into
them):

- Register allocation, instruction scheduling, loop optimization, inlining,
  constant propagation across basic blocks, dead-code elimination beyond the
  window, tail-call optimization, vectorization.
- Any rewrite that needs whole-function or whole-program analysis. If a rule
  needs information outside its window plus the declared side conditions in
  §4.3, it does not belong here.
- Changing language semantics to make a rewrite legal. Semantics win; the
  rewrite loses.

## 2. Position in the pipeline and assumptions

Assumed pipeline (to be confirmed against the codegen slice when it exists;
if reality differs, this document must be revised, not silently reinterpreted):

```
source (.prr) → lex/parse → type/borrow check → IR or AST lowering
              → naive x86-64 codegen (instruction list, symbolic labels)
              → PEEPHOLE PASS (this document)
              → assembly text / object emission → link
```

Assumptions the pass may rely on — and must assert, not presume:

- **A1. Target.** x86-64, System V AMD64 calling convention, 16-byte stack
  alignment at `call` sites, 128-byte red zone below `rsp` in leaf code
  only where the codegen contract explicitly guarantees it. If another
  target is added, every rule is re-derived for that target; rules do not
  port by analogy.
- **A2. Instruction list, not text.** The pass operates on a structured
  instruction list (opcode, operands, width, label attachments, source-span
  / debug info), never on assembly text via string matching. Text matching
  cannot see operand widths, implicit operands, or flag effects reliably.
- **A3. Explicit effects.** Every instruction in the list carries, or can
  derive from a table, its read set, write set, flag read/write set, memory
  read/write class, and whether it can trap, call, or branch. A rule may
  only fire when these sets prove its side conditions.
- **A4. Labels and barriers.** Labels, function entry/exit, call sites,
  trap/bounds-check sequences, inline-asm blocks (if the language ever has
  them), and any instruction with unknown effects are **barriers**: no
  rewrite may move, delete, or fuse across a barrier unless the rule
  explicitly states how the barrier is preserved.
- **A5. Defined integer semantics.** The language slice must state, per
  integer type, whether overflow wraps, traps, or is undefined. Until it
  does, the peephole pass must assume the strictest reading: overflow is
  observable (a trap or a checked panic), so no rewrite may change whether
  or where overflow is detected. This single assumption forbids several
  otherwise-tempting rewrites (see §7.4).
- **A6. Safety checks are observable.** Bounds checks, null/option checks,
  borrow/ownership runtime checks (if any), and panic paths are observable
  behaviour. Deleting, reordering, or fusing away a check is a correctness
  bug even if "it could never fail" by informal reasoning. Only a proof
  from the checker/IR (e.g. an explicit `check_elided_by_proof` marker from
  an earlier pass) may remove one, and that removal is that pass's doing,
  not the peephole pass's.

## 3. Observable behaviour: the equivalence being preserved

A rewrite `S ⇒ S'` (instruction sequence `S` replaced by `S'`) is legal iff
for every machine state reachable at the start of `S` under the codegen
contract, executing `S'` instead of `S` preserves:

1. **Values** in all registers and memory locations that are live after `S`
   (dead locations may differ; liveness must be proven, not guessed — within
   a window, "not read again in the window and not live-out" requires the
   live-out set from §4.3).
2. **Flags** (`CF OF SF ZF PF AF` as relevant) if any flag is live after
   `S`. If flags are dead, `S'` may clobber them; deadness must be proven
   from the next flag-consuming instruction or a barrier that clobbers flags.
3. **Stack pointer and stack contents** at every point where they can be
   observed: calls, returns, traps/panics, signal/async boundaries if the
   runtime has them, and the end of the window. Intermediate `rsp` inside a
   straight-line window with no call/trap is unobservable *except* for
   stack-overflow faulting behaviour (§5.4).
4. **Control flow**: same successor block, same branch direction for every
   input, including edge values (zero, `INT_MIN`, `INT_MAX`, NaN if floats
   are ever in the window — see §6.5).
5. **Traps and panics**: same trap/panic, at the same program point, with
   the same diagnostic payload, for every input that traps in `S`. No new
   traps; no removed traps; no trap moved across an observable side effect.
6. **Memory side effects**: same writes to non-stack memory, same order
   relative to calls and volatile/atomic accesses. The pass never reorders
   memory operations.
7. **Termination**: `S'` introduces no loop and removes no loop; a finite
   window rewrite cannot affect termination except via traps, covered above.
8. **Debug/source mapping**: each surviving instruction keeps a source span;
   a fused instruction takes the span of the semantically primary original
   (e.g. the comparison). Deleted instructions' spans are dropped, which is
   acceptable only if the debugger story accepts stepping over fused code —
   to be confirmed with the debug-info slice; until then, `-g`-equivalent
   mode must be able to disable the pass (§10, gate G7).

Anything not on this list (exact cycle counts, exact code size, intermediate
dead-register values) is not preserved and is the point of optimizing.

## 4. Pass design

### 4.1 Algorithm shape

- Single forward scan over each function's instruction list with a sliding
  window of at most **W = 4** instructions (rules needing more must justify
  the increase in their entry; W is a compile-time budget control, §11.3).
- At each position, try rules in a fixed priority order (§4.4). On a match
  whose side conditions all hold, apply the rewrite, record it in the
  rewrite log (§4.5), and restart scanning at most `W` instructions before
  the rewrite point (rewrites can enable earlier-adjacent matches).
- Iterate to a fixpoint or to a hard iteration cap of, say, `4 × n`
  rewrites for `n` instructions, whichever comes first. Hitting the cap is
  a bug (non-termination or oscillation), must be reported as an internal
  error in debug builds, and must never silently ship half-optimized code
  that differs from a fixpoint run — determinism (§4.6) requires the same
  input to always produce the same output.

### 4.2 Termination argument (required, per rule set)

Every rule must strictly decrease a well-founded measure, or the rule set as
a whole must. Default measure: lexicographic
`(instruction count, total encoded byte estimate, number of push/pop pairs)`.
A rule that keeps instruction count equal (e.g. `mov reg, 0` → `xor reg, reg`)
must decrease the byte estimate and must not be reversible by another rule
(no rule may turn `xor reg, reg` back into `mov reg, 0`). Any future rule
that increases instruction count (e.g. splitting `imul` into `lea`+`add`)
must prove the composite measure still decreases or be placed in a separate,
single-shot phase that cannot re-trigger itself. The termination argument
is part of the rule's proof obligation (§8.1), not an afterthought.

### 4.3 Side information the pass is allowed to use

Only the following, each explicitly provided by earlier phases:

- Per-instruction effect sets (A3) and barrier flags (A4).
- Live-out register/flag sets at basic-block boundaries, if a liveness pass
  exists. If it does not exist yet, the pass must assume **everything is
  live at every label and block exit** and only use intra-window deadness.
  This conservative default is the bootstrap configuration.
- Stack-depth delta per instruction and the function's frame layout
  (which stack slots are spill slots vs. address-taken locals). A stack slot
  whose address has escaped is memory, not a spill slot, and is never
  treated as a private temporary.
- `check_elided_by_proof` markers (A6) — read-only for this pass.

The pass must not invent alias information, range information, or
"this pointer is non-null" facts. If a rule needs such a fact, the fact must
arrive as an explicit annotation from the phase that proved it.

### 4.4 Rule priority

Deterministic order, most-specific first:

1. Compare-branch fusion (§6) — largest win, removes materialisation.
2. Push/pop elimination (§5).
3. Load/store forwarding and redundant move removal (§7.1, §7.2).
4. Identity/strength-reduction arithmetic (§7.3, §7.4).
5. Jump cleanup: jump-to-next, branch inversion (§7.5).

Priority matters for determinism and for proof: each rule's proof may assume
higher-priority rules have already been applied at that position, but must
not assume lower-priority ones have.

### 4.5 Rewrite log and dump mode

- A flag (with trilingual aliases per charter §1 — e.g. English
  `--dump-peephole`, Bangla and Banglish equivalents to be named by the CLI
  slice; no English-only user-facing surface) dumps, per function: each
  rewrite as `rule-id, position, before-sequence, after-sequence`.
- The log is the primary debugging and test oracle (§9.2): tests assert on
  rule firings, not only on final code, so a rule that silently stops
  firing is caught.
- The pass must be disableable per compilation (`--no-peephole` and its
  trilingual aliases) for bisection and for the differential tests in §9.
  Disabling must produce exactly the naive codegen output, byte for byte.

### 4.6 Determinism and compile-time budget

- Same input instruction list ⇒ same output list and same rewrite log,
  regardless of hash-map iteration order, addresses, or environment. Rule
  matching is a pure function of the window and §4.3 side information.
- Complexity: `O(n × W × R)` for `n` instructions and `R` rules, with the
  restart rule in §4.1 bounded so worst case stays linear-ish in practice;
  the cap in §4.1 bounds the pathological case. The pass must not become
  the compile-time bottleneck (§11.3 measures this against Go).

## 5. Push/pop elimination

Naive stack codegen emits sequences like: evaluate left operand, `push rax`,
evaluate right operand into `rax`, `pop rcx`, operate. When the evaluation
between push and pop is trivial or absent, the stack round-trip is pure
waste: two memory accesses, two `rsp` updates, and a dependency chain.

### 5.1 Rules

Notation: `r1`, `r2` are general-purpose registers of the same width;
`imm` is an immediate encodable in the target instruction; `[...]` denotes
a window-internal sequence meeting the stated conditions.

- **PP1 — adjacent push/pop, same register.**
  `push r1; pop r1` ⇒ *(deleted)*.
  Conditions: no label/barrier between; flags unaffected by either (true on
  x86-64); stack slot written by the push is not address-taken (it cannot
  be: nothing between the pair can observe it). `rsp` ends unchanged.
- **PP2 — adjacent push/pop, different registers.**
  `push r1; pop r2` ⇒ `mov r2, r1` (deleted entirely if `r1 == r2`, i.e. PP1).
  Conditions: as PP1; width of the move equals push width (64-bit on
  x86-64; a 32-bit value in `r1` is moved as 64-bit, preserving the upper
  bits exactly as push/pop would — a 32-bit `mov` would zero-extend and is
  **forbidden** here unless the upper 32 bits are proven dead).
- **PP3 — push / simple producer / pop.**
  `push r1; <producer writing r2 only>; pop r1'` where the producer is a
  single instruction with no memory access, no call, no trap, no flag
  liveness conflict, and `r2` distinct from the pop target…
  General form is deliberately **not** specified as one rule: each producer
  shape (load immediate, move, unary op) gets its own rule entry with its
  own proof. The common pattern
  `push rax; mov rax, imm; pop rcx; op rax, rcx` ⇒
  `mov rcx, rax; mov rax, imm; op rax, rcx` is the canonical instance and
  must be covered; the general "move the push/pop around arbitrary code"
  rewrite is forbidden (§5.3).
- **PP4 — push/pop around a commutative operation.**
  Where PP3's producer is the right operand of a commutative, non-trapping
  binary op (`add`, `mul` low half, `and`, `or`, `xor` — not `sub`, `div`,
  shifts, or comparisons), the operands may be swapped to avoid the stack
  round-trip. Conditions: commutativity proven for the exact width and
  overflow semantics (A5); flag results identical (true for the listed ops
  under two's-complement wrap; must be re-checked if overflow traps).
- **PP5 — redundant spill/reload of an unchanged register.**
  `mov [rsp+k], r1; …; mov r1, [rsp+k]` ⇒ second move deleted, if nothing
  in `…` writes `r1`, writes `[rsp+k]`, calls, traps, or branches, and
  `[rsp+k]` is a private spill slot (§4.3), and `rsp` is constant across
  the window. The symmetric store-after-load form is analogous.
- **PP6 — push immediate / pop.**
  `push imm; pop r1` ⇒ `mov r1, imm` with correct sign-extension: `push
  imm8/imm32` sign-extends to 64 bits, so the replacement must materialise
  the sign-extended value, not the zero-extended one. Getting this wrong is
  a classic silent-corruption bug; it gets a dedicated test (§9.3).

### 5.2 What push/pop elimination must preserve

- **Stack alignment at calls.** No rule may change `rsp` at any `call` or
  at function entry/exit. Since all rules above are net-zero on `rsp` and
  forbid intervening calls, this holds by construction — and must still be
  asserted by a post-pass verifier (§8.3) that recomputes `rsp` delta at
  every call site before and after the pass.
- **Callee-saved registers.** `push rbx … pop rbx` in a prologue/epilogue is
  not a PP1 pair: there is a whole function body between them, far outside
  the window, and barriers (labels, calls) intervene. The window bound plus
  barrier rule makes this structurally unreachable; a test must pin it
  anyway (§9.3), because "structurally unreachable" claims rot.
- **Red zone.** Rules must not introduce reliance on the red zone that the
  original code did not have (e.g. replacing `push r1; …; pop r1` with
  `mov [rsp-8], r1; …; mov r1, [rsp-8]` is only legal in a leaf function
  under an explicit codegen guarantee, and is **not** in the initial rule
  set).

### 5.3 Forbidden push/pop rewrites

- Moving a push or pop across a call, trap/check sequence, label, or any
  instruction that reads/writes stack memory or `rsp` (`add rsp, k`,
  `leave`, `ret`, another push/pop not part of the matched pair).
- Eliminating a push/pop pair whose slot is observed by a panic/unwind
  path, a debugger frame description (`.eh_frame`/CFI must stay truthful:
  if CFI describes the push, deleting the push requires updating CFI —
  until the CFI story is specified, prologue/epilogue pushes are barriers).
- Pairing a push with a non-matching pop when nesting is ambiguous. The
  pass matches syntactically adjacent patterns only; it does not do
  stack-depth dataflow matching across arbitrary code.

### 5.4 Stack-overflow observability

Deleting `push`/`pop` removes a potential stack-overflow fault at that
point. This is acceptable only under the stated contract: stack overflow is
a resource-exhaustion abort, not a defined, recoverable language event, and
the program's defined behaviour does not include "faults exactly here."
If the runtime ever offers recoverable stack-overflow handling or precise
stack-usage accounting, PP1–PP6 must be re-audited. This assumption must be
recorded in the runtime slice as well; it is flagged here so it cannot be
lost. (The same reasoning in reverse forbids *introducing* pushes.)

## 6. Compare-branch fusion

Naive codegen for `if a < b { … }` often materialises the boolean:
compare, `setl al`, zero-extend, test, conditional jump. That is 3–5
instructions and a flag→register→flag round-trip where `cmp` + `jl` suffices.

### 6.1 Rules

- **CB1 — materialised comparison feeding a branch.**
  `cmp r1, r2; setCC r3b; movzx r3, r3b; test r3, r3; jCC' L`
  ⇒ `cmp r1, r2; jCC'' L`, where `CC''` is derived from `CC` and whether
  `jCC'` tests zero/non-zero. Conditions: `r3` dead after the branch (not
  live into either successor — requires §4.3 liveness or the conservative
  default, under which this rule only fires intra-block with `r3` unused
  later in the window and not live-out); nothing between `cmp` and the jump
  writes flags or `r1`/`r2`/`r3` except the matched sequence; signedness of
  `CC` matches the operand type from IR annotation (signed `setl` vs
  unsigned `setb` confusion is a miscompile, not an optimization).
- **CB2 — test-and-branch on a register.**
  `cmp r1, 0; jCC L` ⇒ `test r1, r1; jCC L` where the flag semantics agree
  for the specific `CC` used (`ZF`, `SF` agree; `CF`/`OF` are cleared by
  both — `cmp r1,0` clears `CF`/`OF` too — but the rule entry must state
  the per-flag argument, and any `CC` reading `PF`/`AF` needs its own
  check). Shorter encoding, same branch.
- **CB3 — compare against zero from a producer.**
  If the instruction before `cmp r1, 0` / `test r1, r1` already sets `ZF`/`SF`
  from `r1`'s value (e.g. `add`, `sub`, `and`, `or`, `xor`, `inc`/`dec`
  with caveats) and `r1` is not modified between, the test is redundant:
  delete it and branch on the producer's flags. Conditions: producer's flag
  semantics for the exact width match the test's for every flag the branch
  reads; `inc`/`dec` do not write `CF`, so a branch reading `CF` after
  `inc; test` must not be fused; `mov`/`lea` write no flags and never
  qualify as producers.
- **CB4 — branch inversion over an unconditional jump.**
  `jCC L1; jmp L2; L1:` ⇒ `jNCC L2; L1:` (fall through to `L1`), where
  `NCC` is the exact logical negation of `CC`. Conditions: `L1` label
  immediately follows the `jmp`; no other predecessor falls through into
  the `jmp` (the `jmp` is only reachable via the not-taken path — true by
  construction if the `jCC` immediately precedes it and no label attaches
  to the `jmp`); flag state at `L1`/`L2` unchanged (branches don't write
  flags). This is also listed under jump cleanup (§7.5); it lives here
  because it completes fusion of `if/else` shapes.
- **CB5 — setcc directly from compare (no branch).**
  `cmp r1, r2; setCC r3b; movzx r3, r3b` where the boolean value itself is
  needed: keep `setCC`, but `movzx` may become `xor r3, r3` *before* the
  `cmp`… only if `r3` is not `r1`/`r2` and flags from the `xor` are dead
  (the `cmp` overwrites them). Ordering is the whole rule; stated here so
  nobody "optimizes" it into clobbering the comparison flags.

### 6.2 Condition-code correctness

- The mapping table `CC ↔ NCC` and `setCC + test/jCC' → jCC''` is a single
  audited table in code, generated or checked against the Intel SDM
  definitions, with a unit test enumerating **all** condition codes ×
  {zero-test, nonzero-test} × {signed, unsigned} (§9.3). Hand-written
  per-rule conditionals are forbidden; they are where `jl`/`jb` swaps breed.
- Width matters: comparing 32-bit operands sets flags from the 32-bit
  result. Fusing must not widen or narrow the compare. If the IR value is
  32-bit and lives zero-extended in a 64-bit register, `cmp r1d, r2d` and
  `cmp r1, r2` agree only under the zero-extension invariant, which must
  arrive as an annotation (§4.3), not be assumed.

### 6.3 Interaction with bounds/option checks

A bounds check is typically `cmp idx, len; jae panic` (unsigned, catches
negative indices too). Compare-branch fusion may shorten its encoding
(CB2-style) but must never: change signedness, merge it with a neighbouring
user comparison, move it after the access it guards, or delete it because a
previous comparison "already checked that." Redundant-check elimination is
a proof-carrying decision from the checker/IR (A6), never a peephole
pattern match. A dedicated negative test pins this (§9.3).

### 6.4 Short-circuit boolean operators

`a && b` / `a || b` lowered with branches must keep short-circuit
evaluation: fusion must not turn a branchy sequence into `setcc` + bitwise
`and`/`or` (which would evaluate both sides, breaking side-effect and trap
semantics), nor the reverse. The peephole pass sees instructions, not
expressions; any rule whose effect is to change *whether* an instruction
executes is out of scope unless it is CB4 (which provably executes the same
successor).

### 6.5 Floating point

Float compares (`ucomisd` etc.) set flags with NaN semantics (`ZF=PF=CF=1`
on unordered) that do not follow integer condition-code intuition. **No
compare-branch fusion rule applies to floating-point compares in v2.**
If/when float codegen exists, it gets its own rule entries with NaN cases
in the proof and tests. Integer rules must check operand class and refuse
float instructions, not merely fail to match them by accident.

## 7. Other peephole rules (closed catalogue)

### 7.1 Redundant moves

- **MV1.** `mov r1, r1` ⇒ deleted (same register, same width; a 32-bit
  self-move `mov r1d, r1d` zero-extends and is *not* identity — forbidden
  to delete unless upper bits proven dead/zero).
- **MV2.** `mov r1, r2; mov r2, r1` ⇒ second deleted, if flags untouched
  (moves don't write flags) and nothing intervenes.
- **MV3.** `mov r1, imm; mov r2, r1` ⇒ `mov r2, imm; mov r1, imm` only if
  `r1` is live afterwards; if `r1` dead, `mov r2, imm` alone. (Mostly
  subsumed by better codegen; included because naive codegen emits it.)

### 7.2 Load/store forwarding (window-local)

- **LS1.** `mov [mem], r1; mov r2, [mem]` ⇒ `mov [mem], r1; mov r2, r1`,
  only if `[mem]` is a private spill slot or a proven non-escaping local
  (§4.3), addressing mode has no side effects, and widths match exactly.
  General memory (heap, globals, anything another thread or a signal
  handler could observe) is excluded: forwarding changes what a concurrent
  observer or a fault handler could see, and the pass has no alias proof.
- **LS2.** Dead store to a private spill slot overwritten before any read
  in the window ⇒ first store deleted, same restrictions as LS1.

### 7.3 Identity and zeroing

- **ID1.** `add r1, 0` / `sub r1, 0` / `or r1, 0` ⇒ deleted **only if flags
  are dead** after it (these instructions write flags; deleting one whose
  flags are consumed changes the branch). If flags are live and the intent
  was a test, the correct form is CB2/CB3 territory, not deletion.
- **ID2.** `mov r1, 0` ⇒ `xor r1d, r1d` (32-bit xor zero-extends to full
  64-bit zero; shorter, breaks dependency chain). Conditions: flags dead
  after, or flags rewritten before any read. `xor r1, r1` (64-bit) is also
  correct but longer; the rule specifies the 32-bit form.
- **ID3.** `and r1, -1` / `imul r1, 1` ⇒ deleted under the same flags-dead
  condition as ID1 (`imul` also has undefined `SF/ZF/PF/AF` — deleting it
  when flags are live is doubly wrong).

### 7.4 Strength reduction (heavily conditioned)

- **SR1.** `imul r1, 2^k` ⇒ `shl r1, k`, and `imul r1, r2` where `r2` is a
  proven constant power of two (annotation required) similarly.
  Conditions: overflow semantics (A5) permit it — under wrapping semantics
  `shl` and `imul` agree on the result value; under trapping semantics
  they do not agree on *when* overflow is detected, and the rule is
  forbidden. Flag differences (`imul` vs `shl` flag definitions differ)
  require flags dead. Signedness of the value is irrelevant to the low
  bits; the proof must say so explicitly.
- **SR2.** `lea`-based scaling (`lea r1, [r1 + r1*2]` for ×3, etc.) is
  **deferred**: it interacts with flag liveness (`lea` writes none, often a
  benefit) and addressing-mode legality in ways that deserve their own
  entry. Not in v2's initial set; listed so its absence is a decision, not
  an oversight.
- Division/modulo by a constant (magic-number sequences) is **not** a
  peephole rule. It is a codegen lowering with its own correctness proof,
  especially for signed division and `INT_MIN / -1`. Out of scope.

### 7.5 Jump cleanup

- **JC1.** `jmp L; L:` ⇒ deleted (jump to the immediately following
  instruction). The label stays if other predecessors reference it.
- **JC2.** Branch inversion: CB4 (§6.1).
- **JC3.** Jump threading (`jmp L1` where `L1: jmp L2` ⇒ `jmp L2`) is
  **deferred**: it needs label-target lookup beyond the window and interacts
  with debug info and branch-prediction layout. Not in v2's initial set.

### 7.6 Catalogue discipline

The catalogue is closed: adding a rule requires a new entry in this document
(or its successor) with pattern, conditions, proof sketch, and tests,
*before* the code lands. "The compiler emitted something ugly so I added a
pattern" without the entry is a process violation, because unreviewed
patterns are how miscompiles enter a young compiler.

## 8. Correctness proofs

### 8.1 Per-rule proof obligation (template)

Every rule entry in code must carry, in its comment or linked doc section:

1. **Pattern and replacement**, with widths and operand classes.
2. **Preconditions**: every side condition, stated checkably (which effect
   sets, which liveness facts, which annotations).
3. **Equivalence argument** over the §3 list: values, flags, stack, control
   flow, traps, memory, termination — explicitly addressing each item,
   including "unchanged because …" rather than omitting it.
4. **Edge cases**: zero, `INT_MIN`, `INT_MAX`, negative immediates,
   sign-extension, partial-register (8/16/32-bit) behaviour, flag
   undefinedness (`AF` after `imul`, etc.).
5. **Termination contribution** (§4.2): which measure component decreases.
6. **Counterexample check**: at least one nearby pattern that must *not*
   fire, which becomes a negative test (§9.3).

A proof sketch in prose is the bootstrap standard. It is not a machine-
checked proof, and this document does not claim otherwise.

### 8.2 Stronger validation, in order of adoption

1. **Translation validation (target for v2 maturity).** For each function,
   a validator checks the peephole output against the input: same block
   structure, same call sites with same `rsp` delta, same trap/check sites,
   same live-out values symbolically where feasible. A validator failure is
   a compiler internal error, never a warning.
2. **Exhaustive small-sequence checking.** For each rule, enumerate operand
   classes and edge values and simulate before/after sequences on a small
   x86-64 semantic model (or execute both on hardware in a test harness)
   comparing §3 observables. Feasible because windows are ≤4 instructions.
3. **Formal verification** (e.g. Alive-style refinement checking or a proof
   assistant model) is explicitly **not** promised for v2. If it is ever
   adopted, it gets its own slice; until then, honesty requires calling
   §8.1 what it is: reviewed argument plus testing.

### 8.3 Post-pass verifier (mandatory)

Independent of the rules, a verifier pass over the peephole output asserts:

- `rsp` delta at every `call` and at `ret` identical to pre-pass.
- Every label referenced is defined; no branch target was deleted.
- No instruction has an operand width/register combination the encoder
  cannot encode (catches PP2/CB1 width bugs at compile time).
- Barrier instructions (calls, checks, inline asm) appear in the same
  order and count as pre-pass, except where a rule explicitly accounts for
  a change (none in the initial set may remove a barrier).
- Stack-slot accesses stay within the frame.

The verifier runs in all builds, not only debug: its cost is linear and it
is the last line of defence for the memory-safety charter leg (§11.2).

## 9. Tests

No test described here exists yet. This section is the test *specification*;
each item becomes a real test before the corresponding rule may be enabled.

### 9.1 Test layers

1. **Rule unit tests**: hand-written instruction-list inputs, expected
   outputs, expected rewrite-log entries. One positive and at least one
   negative (must-not-fire) case per rule, per §8.1 item 6.
2. **Golden assembly tests**: small `.prr` programs compiled with the pass
   on, diffed against checked-in expected assembly. Goldens are reviewed
   by a human on change; blindly regenerating them defeats their purpose.
3. **Differential execution tests**: the same program compiled with
   `--no-peephole` and with the pass on; both executed; stdout, exit code,
   and panic behaviour must match exactly. This is the highest-value layer:
   it tests §3 equivalence end-to-end without trusting the rule proofs.
4. **Property/fuzz tests**: randomly generated expression/statement programs
   (seeded, reproducible) through the differential harness; plus randomly
   generated instruction windows through the §8.2 simulator where available.
   A fuzz failure is minimised and added as a regression test before fixing.
5. **Benchmark regression tests**: §11 methodology, run on demand and at
   release gates, not on every commit if runtime is prohibitive — but the
   numbers, when run, are recorded with commit hash and machine description.

### 9.2 Coverage requirements per rule

- Every rule fires in at least one unit test and one golden/differential
  test (a rule that never fires in tests is dead code with miscompile risk).
- Every side condition has a negative test that violates exactly that
  condition and asserts the rule does not fire. (Example: CB1 with `r3`
  live into a successor must not fire; PP2 with a following flag consumer
  is fine — pushes/pops don't write flags — but PP3 with an intervening
  call must not fire.)
- The rewrite log is asserted, so "output happened to match for the wrong
  reason" is detectable.

### 9.3 Mandatory specific cases (non-exhaustive checklist)

- PP6 sign-extension: `push -1; pop rax` ⇒ `rax == 0xFFFF…FFFF`, not 255
  or `0x0000…FFFF`.
- PP2 width: upper 32 bits of source preserved through the move.
- Prologue/epilogue callee-saved push/pop never eliminated (§5.2).
- CB1 all condition codes × signed/unsigned × zero/nonzero test (§6.2),
  with operand values at `INT_MIN`, `-1`, `0`, `1`, `INT_MAX`.
- CB3 with `inc` + branch-on-carry must not fire; CB3 with `mov` producer
  must not fire.
- Bounds check `cmp idx, len; jae panic` never deleted, merged, or
  sign-flipped by any rule (§6.3), including when a user comparison on the
  same registers immediately precedes it.
- ID1/ID2/ID3 with live flags must not fire.
- SR1 under trapping-overflow mode must not fire; under wrapping mode,
  `INT_MIN × 2`, `-1 × 2^k` value-equivalence checked.
- MV1 32-bit self-move must not be deleted when upper bits are live.
- Pass disabled ⇒ byte-identical naive output (§4.5).
- Determinism: same input compiled twice ⇒ identical output and log.
- Iteration cap (§4.1) never hit on the whole test corpus; a synthetic
  oscillating rule pair in a test build proves the cap reports an error
  instead of looping.

## 10. Acceptance gates

The peephole pass may be enabled by default only when **all** gates pass on
one named commit. Until then it is off by default or absent, and no
performance claim may cite it.

- **G1. Catalogue completeness.** Every enabled rule has a §8.1 entry in
  this document (or successor) and §9.2 test coverage. No undocumented rule
  is enabled.
- **G2. Differential correctness.** Differential suite (§9.1.3) green over
  the full corpus, including panic/trap cases, on the release candidate.
- **G3. Fuzz soak.** A recorded fuzz run (seed set and duration stated,
  minimum to be set by the testing slice; suggested floor: 10⁵ generated
  programs or 1 CPU-hour, whichever the project adopts) with zero
  differential mismatches. The number actually run is reported; it is not
  rounded up.
- **G4. Verifier.** §8.3 verifier active in release builds; a deliberately
  corrupted test input proves it rejects bad output.
- **G5. Measured benefit.** §11 benchmarks show the pass improves runtime
  geomean vs. `--no-peephole` on the benchmark suite, with no benchmark
  regressing beyond noise (methodology in §11.1). If it does not help, it
  does not ship — complexity without benefit violates "accurate over
  volume."
- **G6. Compile-time cost.** §11.3 budget met.
- **G7. Debug/disable story.** `--no-peephole` (trilingual) works;
  debug-info behaviour with the pass on is documented and accepted by the
  debug slice, or debug builds default the pass off.
- **G8. Honest reporting.** Release notes state which rules are enabled,
  the measured numbers, and known exclusions (float fusion, SR2, JC3,
  division lowering). No "as fast as C" claim is made from this pass alone.

## 11. C / Rust / Go criteria

The charter's three legs are measured, not asserted. This pass contributes
to them; it does not single-handedly satisfy any of them.

### 11.1 Fast as C (runtime)

- **Comparator**: equivalent C compiled with `gcc -O2` (record gcc version,
  flags, CPU, OS) on the same machine, same inputs.
- **Suite**: expression-heavy, branch-heavy, and call-heavy microbenchmarks
  plus at least one whole-program benchmark, defined by the benchmarking
  slice. Peephole-relevant expectations: push/pop elimination and
  compare-branch fusion should close most of the naive-codegen gap on
  expression/branch code; they will not close gaps due to missing register
  allocation or inlining, and the report must say which gap remains.
- **Method**: multiple runs, median reported, geomean across the suite,
  variance stated. Single-run numbers are not evidence.
- **Criterion for this pass**: geomean runtime improves vs. `--no-peephole`
  (G5) and the remaining gap to `gcc -O2` is quantified per benchmark.
  "Fast as C" as a language claim requires the whole optimizer pipeline,
  not this pass, and must not be claimed at peephole acceptance time.

### 11.2 Memory-safe as Rust (safety non-regression)

- The pass is a pure instruction-stream rewrite: it must introduce no new
  memory access, remove no safety check (A6, §6.3), change no bounds,
  lifetime, or ownership decision, and preserve trap behaviour (§3.5).
- **Criterion**: differential tests including panic cases (G2), bounds-check
  negative tests (§9.3), and the §8.3 verifier (G4) all green. Any rule
  found to weaken a check is removed first and investigated second.
- Unsafe code (explicit `unsafe` in the language) gets no special peephole
  treatment: the pass treats its instructions like any others, barriers
  included. The pass must never "optimize" across an unsafe boundary in a
  way that changes what the unsafe block can observe.

### 11.3 Compile fast as Go (compile time)

- **Comparator**: `go build` of an equivalent-size Go program (record Go
  version), and Pirbaba's own `--no-peephole` compile time, same machine.
- **Budget**: the peephole pass adds at most a small, stated percentage to
  total compile time (suggested ceiling: 5% on the benchmark corpus, to be
  ratified by the compile-time slice) and keeps total compile time in the
  same order as Go's for equivalent programs. The §4.6 complexity bound and
  §4.1 iteration cap exist to make this achievable; measurement decides.
- **Criterion**: measured pass time and total compile time reported at
  acceptance (G6). If the pass is the bottleneck, rules are cut or the
  window shrinks before the budget is raised.

### 11.4 Trilingual surface

The pass itself has no keywords, types, or diagnostics visible in normal
use. Its flags (`--no-peephole`, `--dump-peephole`) and any internal-error
diagnostic it can emit are user-facing surface and therefore fall under
charter §1: English, Bangla script, and Banglish forms, 1:1:1, named by the
CLI/diagnostics slices. An English-only flag is a charter violation even
for a compiler-internal pass.

## 12. Implementation plan (when authorised)

Bootstrap order, each step independently testable; no step claims the next:

1. Instruction-list representation with effect sets and barriers (A2–A4),
   plus `--no-peephole` identity path and rewrite-log plumbing.
2. §8.3 verifier, run against naive codegen output (must pass trivially).
3. PP1, PP2, PP6, JC1, MV1, ID2 — smallest rules, full §8.1 entries and
   §9 tests, differential harness stood up at this step, not later.
4. CB1, CB2, CB4 with the audited condition-code table (§6.2).
5. PP3/PP4 canonical instances, CB3, CB5, MV2/MV3, ID1/ID3.
6. PP5, LS1/LS2 (needs spill-slot/escape information from codegen).
7. SR1, only after overflow semantics (A5) are decided in the language
   slice.
8. Translation validation (§8.2.1) and fuzz soak (G3); then default-on
   decision against §10 gates.

Because the bootstrap compiler is assembly-written, the pass implementation
must be simple enough to write and audit in that medium: table-driven rule
matching over a fixed-size window, no allocation in the inner loop, no
recursion. If a rule cannot be implemented that simply, it waits for
self-hosting. This constraint is a feature: it keeps the bootstrap rule set
small and reviewable.

## 13. Risks and open questions

- **Overflow semantics undecided** (A5) blocks SR1 and conditions PP4.
  Owner: language semantics slice.
- **Liveness availability** (§4.3) determines whether CB1 can fire in the
  common case or only intra-block. Conservative default is safe but may
  leave the biggest win on the table; measure before building liveness
  solely for this pass.
- **CFI/debug info** (§5.3, §3.8): deleting instructions invalidates frame
  descriptions unless they are regenerated after the pass. The pass must run
  before CFI emission, or CFI must be recomputed; to be settled with the
  debug/unwind slice.
- **Stack-overflow contract** (§5.4) must be recorded in the runtime slice.
- **Float codegen** (§6.5) is excluded; when it arrives, NaN-aware fusion
  needs its own entries and tests.
- **Interaction with future register allocation**: a real allocator will
  make most push/pop traffic disappear at the source, shrinking this pass's
  value to compare-branch fusion and cleanup. That is success, not waste:
  rules that stop firing are removed per §9.2's dead-rule logic, with the
  removal recorded.

## 14. Non-claims

- This document does not claim any peephole optimization exists, works, or
  has been measured. It is a specification awaiting implementation.
- It does not claim Pirbaba is as fast as C, as safe as Rust, or compiles
  as fast as Go. Those are charter goals with measurement criteria in §11,
  to be evaluated on real builds.
- Prose proof sketches (§8.1) are not formal verification and must not be
  described as such.
