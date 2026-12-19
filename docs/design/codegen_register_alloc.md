# 42 — Codegen: Register Allocation (v2)

Status: **SPEC / DESIGN ONLY — UNIMPLEMENTED.**
No allocator, IR, or code generator exists in this repo yet. Nothing below is
measured. Every number is a proposed gate to be measured, not a result.
No claim of C speed, Rust safety, or Go compile speed is made by this document.

Charter fit: fast as C (code quality), compile fast as Go (allocator cost),
memory-safe as Rust (allocator must never break ownership/borrow invariants
established earlier — it only chooses locations, it never changes semantics).
Trilingual 1:1:1 applies to any user-visible surface this slice eventually
adds (flags, dump headings, diagnostics); the allocator itself introduces no
keywords, types, or builtins.

---

## 1. Problem

Map an unbounded set of SSA virtual registers (vregs) onto a small set of
physical registers, inserting spill stores/loads and moves where needed,
such that:

1. **Code is C-fast**: few spills, few moves, hot values stay in registers
   across loops and (where profitable) calls.
2. **Compile is Go-fast**: allocation is near-linear, predictable, and a
   small fraction of total compile time — no exponential or high-constant
   algorithm on the default path.
3. **Correctness is absolute**: a misallocation is a silent miscompile.
   The allocator ships with a verifier (section 9) that runs in debug
   builds and in tests, and ideally as a cheap release-mode assertion pass
   during bootstrap.

These goals conflict: the allocator that produces the best code
(graph coloring with aggressive coalescing) is the slowest and most
complex; the fastest allocator (linear scan) leaves some code quality on
the table. Section 4 resolves the tradeoff; section 3 states both honestly.

## 2. Scope and non-scope

In scope:

- Allocation over SSA-based machine IR, per function.
- Register classes: general-purpose (GPR), vector/FP (XMM/YMM later),
  and (only if a target needs it) mask/predicate registers.
- Precolored/fixed registers, calling-convention constraints, two-address
  constraints, clobbers.
- Spilling, live-range splitting, rematerialization, move coalescing,
  phi elimination (parallel copies).
- Spill-slot assignment and frame-layout requests.
- Deterministic output: same input IR ⇒ byte-identical allocation.

Out of scope (separate slices):

- Instruction selection, scheduling (pre/post-RA scheduling interacts with
  pressure; this slice defines the interface, not the scheduler).
- Inlining, loop transforms, vectorization — they change pressure; the
  allocator only reacts to the IR it is given.
- GC stack maps / safepoints: no GC is specified yet. If one is added,
  live-across-safepoint values need stack maps; the interval model below
  can carry that metadata, but it is not designed here.
- Inline-asm constraint syntax (trilingual surface; separate slice). This
  slice only requires that asm operands arrive as precolored/clobber
  constraints.

Bootstrap target is x86-64 (assembly-written seed, per charter). The design
must not hard-code x86-64 into the algorithm: target facts live in a
`TargetRegInfo` table (section 6.2) so AArch64 can be added without
rewriting the allocator.

## 3. The two candidate algorithms

### 3.1 Linear scan (Poletto–Sarkar; Wimmer SSA variant)

Compute a live interval `[start, end)` per vreg over a linearised
instruction numbering, sort intervals by start, sweep once maintaining an
*active* set of intervals currently holding registers. When no register is
free, spill the interval (current or active) whose next use is farthest
away (Belady-style) or whose spill cost is lowest.

- Complexity: `O(n log n)` sort + near-`O(n)` sweep. Small constant.
- SSA form helps a lot: with SSA + a good block order (loop-aware linear
  order), intervals are mostly contiguous, phi operands are handled as
  parallel copies on edges, and quality approaches graph coloring on
  structured code. This is the family Go's compiler uses (SSA-based,
  linear-scan-like), which is direct evidence it can meet the
  compile-speed charter goal.
- Weaknesses: interval granularity is coarse — a value live across a
  high-pressure region but unused there still holds a register unless
  splitting is implemented; coalescing is heuristic; precolored and
  two-address constraints need care; worst-case code quality on irregular,
  high-pressure code (interpreters, parsers, crypto) trails good graph
  coloring by a few percent in spill traffic.

### 3.2 Graph coloring (Chaitin–Briggs; iterated coalescing, George–Appel)

Build an interference graph (edge = simultaneously live), then
simplify/coalesce/freeze/spill/select. Spill choice uses a cost metric
(weighted uses ÷ degree). Iterated register coalescing merges move-related
vregs when provably safe.

- Quality: best-known spill and coalescing decisions; this is what
  LLVM's default (greedy, graph-coloring-derived) and GCC's IRA aim at.
- Complexity: coloring is NP-hard in general; practical cost is the
  interference graph itself — building it is `O(n²)` worst case in dense
  regions, memory-heavy, and compile time is hard to bound. (In pure SSA
  the interference graph is chordal and colorable in polynomial time, but
  precolored registers, two-address instructions, and register classes
  break pure chordality in practice.)
- Implementation size and bug surface are much larger: worklists,
  coalescing criteria (Briggs/George), spill-code insertion with
  re-coloring iterations.

### 3.3 Tradeoff summary

| Axis | Linear scan (SSA) | Graph coloring |
|---|---|---|
| Compile time | Near-linear, predictable | Superlinear, hard to bound |
| Memory | Intervals only, `O(n)` | Interference graph, up to `O(n²)` |
| Spill quality | Good; farthest-next-use | Best; global cost metric |
| Coalescing | Heuristic, post-pass | Principled (iterated) |
| Implementation risk | Low–medium | High |
| Determinism | Easy | Easy if worklists are ordered |
| Evidence at Go compile speed | Yes (Go itself) | No mainstream example |

## 4. Decision (proposed, to be validated by measurement)

**Default: SSA-based linear scan (Wimmer-style) with splitting,
rematerialization, and a coalescing pre-pass.** This is the only choice
consistent with "compile fast as Go" as a hard charter goal, and its code
quality deficit versus graph coloring is concentrated in cases that
splitting + good spill heuristics mostly recover.

**Optional `-O2` experiment, behind a flag, only if measurement justifies
it:** a graph-coloring (or PBQP-style) allocator for hot functions, promoted
to default at `-O2` only if, on the benchmark corpus (section 11):

- geomean runtime improves by ≥ 2% over linear scan at equal everything
  else, **and**
- total compile time at `-O2` stays within the budget in section 11.3, **and**
- the verifier + fuzz suite (section 10) pass on it.

If those gates are not met, the experiment is deleted, not kept as dead
weight. Accurate over volume (charter rule 6).

Phasing (each phase independently shippable and measurable):

- **Phase 0 — naive baseline:** every vreg gets a stack slot; each
  instruction loads operands into fixed scratch registers and stores the
  result. Slow code, trivially correct. Exists so codegen can be tested
  end-to-end before allocation exists, and as the correctness oracle for
  differential tests. Never a release default.
- **Phase 1 — linear scan, GPR only:** intervals, active set, spilling
  (farthest-next-use), phi parallel copies, callee-saved handling.
- **Phase 2 — quality:** live-range splitting (at calls and loop
  boundaries), rematerialization (constants, frame addresses), move
  coalescing, spill-slot reuse, XMM class, block-frequency-weighted
  spill costs.
- **Phase 3 — optional `-O2` graph coloring experiment** per the gates
  above.

## 5. Input / output contract

### 5.1 Input

Per function, from instruction selection:

- Machine IR in SSA form: basic blocks, instructions with vreg operands,
  each operand marked def/use, plus operand constraints:
  `any(class)`, `fixed(reg)`, `tied(operand_index)` (two-address),
  `early_clobber`, and instruction clobber sets.
- CFG with loop nesting depth per block and estimated block frequency
  (from profile data if available, else static heuristic: loop depth
  `10^depth`, branch probabilities if known). Frequencies are estimates;
  correctness must never depend on them.
- Calling-convention facts via `TargetRegInfo` (section 6.2).
- Per-vreg metadata: class, bit width, rematerializable expression if any,
  "must not spill" is **not** supported (it makes allocation infeasible
  under pressure; fixed-register constraints are the mechanism instead).

### 5.2 Output

- Assignment: each vreg (or split segment) → physical register or spill
  slot.
- Inserted instructions: spill stores/loads, register moves, parallel-copy
  sequences for phi elimination, callee-saved save/restore list.
- Frame requests: spill area size/alignment, callee-saved area; final
  frame layout is the frame-layout slice's job.
- Statistics (always computed, printed only under a dump flag):
  vregs, intervals, spills (static count and frequency-weighted),
  spill loads/stores, moves inserted, moves coalesced, max pressure per
  class, allocator wall time. Stats are how sections 11's gates get
  measured; they are part of the contract, not debug leftovers.

### 5.3 Determinism

All tie-breaking is by vreg id / interval start, never by hash-map
iteration order or addresses. Two runs on identical input produce
identical assignments and identical inserted code. This is a test
(section 10), not an aspiration: nondeterministic allocation makes
miscompiles irreproducible.

## 6. Design

### 6.1 Numbering and liveness

- Order blocks with a loop-aware linear order (reverse postorder with
  loop bodies contiguous), so intervals of loop-carried values are short
  and contiguous.
- Number instructions with gaps (e.g. step 2 or 4) so spill/move
  insertions have positions without renumbering.
- Liveness: standard backward dataflow over SSA; live-in/live-out per
  block. Interval construction walks blocks in reverse, adding ranges
  and use positions. Use positions carry block frequency for spill-cost
  weighting.
- Phi nodes: a phi def's interval starts at block start; phi uses are
  parallel copies on predecessor edges (critical edges split by an
  earlier pass — required precondition, asserted).

### 6.2 Target register model (`TargetRegInfo`)

Data, not code: register classes; allocatable set per class; caller- vs
callee-saved; argument/return registers; reserved registers; aliasing
(sub-registers, e.g. `al`/`ax`/`eax`/`rax`; XMM/YMM/ZMM overlap);
fixed-register instruction facts (x86-64: `div` uses `rax`/`rdx`, shifts
by `rcx`, `syscall` clobbers `rcx`/`r11`, varargs `al`).

x86-64 starting point (to confirm in the target slice):

- GPR allocatable: `rax rcx rdx rbx rsi rdi r8–r15` minus reserved.
  Reserve one scratch (proposed `r11`) for parallel-copy cycle breaking
  and spill reloads into fixed-register operands; `rsp` never allocated;
  `rbp` allocated only when frame pointer is omitted.
- Callee-saved: `rbx rbp r12–r15`. Caller-saved: the rest.
- XMM allocatable: `xmm0–xmm15`, all caller-saved under SysV. AVX-512
  (`xmm16–31`, mask regs) is a later target feature, not bootstrap.
- Stack alignment: 16 bytes at call sites (SysV); allocator's frame
  requests must preserve this (verified, section 9).

Register preference order matters for code size (e.g. `r8–r15` need REX
prefixes; some encodings favour `rax`). Preference: caller-saved before
callee-saved for short intervals (avoids save/restore), callee-saved for
intervals live across calls, low registers before REX registers at equal
cost. Preferences are hints; correctness never depends on them.

### 6.3 Linear scan core

- Intervals sorted by start position. Active list per class, kept sorted
  by end position; expire intervals ending before current start, returning
  their registers to the free pool.
- Free pool per class with preference ordering (6.2), respecting
  precolored intervals: a fixed-register interval occupies that register
  for its range; other intervals must not take it then. Implementation:
  precolored intervals are inserted into the active set first / treated as
  blockers checked at assignment.
- On pressure (no free register): choose victim among active intervals +
  current by spill cost (6.5); spill the loser. If the current interval
  loses, it is spilled whole or split (6.4).
- Complexity guard: active-set scans must not degrade to `O(n²)` on
  pathological functions (10k simultaneously live values). Use the
  standard structure (active sorted by end; spill candidate selection
  bounded / heap-assisted) and include a pathological-pressure test with
  a compile-time budget (section 10). A quadratic blowup here would
  silently break the Go-compile-speed goal on exactly the large
  functions where it matters.

### 6.4 Splitting and rematerialization

- **Split at calls:** a value live across a call either takes a
  callee-saved register or is spilled around the call. Splitting lets
  the segments before/after use caller-saved registers with one
  store/load pair, often cheaper than pinning a callee-saved register
  for the whole function.
- **Split at loop boundaries / high-pressure regions:** segment inside
  the loop in a register, outside spilled (or vice versa), so a cold
  long interval does not block hot short ones.
- Split segments are connected by moves/spill code at split points;
  the verifier checks every segment's value flow.
- **Rematerialization:** constants, frame-slot addresses, and other
  cheap pure expressions are recomputed at use sites instead of spilled.
  Only expressions proven side-effect-free and cheap (target cost table)
  qualify; remat never duplicates a load that could fault or a value
  whose recomputation could differ (no FP reassociation games — remat
  reproduces the identical bit pattern or does not happen).

### 6.5 Spill cost model

Victim selection minimises estimated dynamic cost:

```
cost(interval) = Σ over uses/defs (frequency(block) × access_cost)
                 ─────────────────────────────────────────────
                 max(1, interval_length_in_instructions)
```

with loop depth folded into `frequency` (static heuristic `10^depth`
until profile data exists), tie-broken by farthest next use, then vreg
id (determinism, 5.3). Values with no uses (dead) are spilled first /
eliminated earlier by DCE — allocator asserts it never sees a use-less
interval it must keep. Rematerializable values have near-zero spill cost
(they are rematerialized, not stored).

Known limit, stated plainly: static frequencies are guesses. A wrong
guess costs performance, never correctness. Profile-guided allocation is
future work and must reuse this same cost interface.

### 6.6 Coalescing and phi elimination

- Move coalescing pre-pass: merge move-related vregs (including phi
  operand/result pairs) when their intervals do not overlap and merging
  does not create a fixed-register conflict. Conservative criteria only;
  a failed coalesce costs one move, an unsafe one is a miscompile.
- Remaining phi/moves become parallel copies, sequentialised with the
  standard algorithm; cycles broken via the reserved scratch register
  (6.2) or a swap where the target has one and it is cheaper.
- Two-address instructions: tied operand handled by coalescing def with
  the tied use where possible, else an explicit move before the
  instruction. Early-clobber operands must not share a register with any
  input — expressed as a constraint, checked by the verifier.

### 6.7 Spill slots and frame

- Spill slots are themselves colored: intervals whose live ranges do not
  overlap may share a slot (stack-slot coloring, same interval machinery,
  unbounded "registers" = slots). This keeps frames small (cache/TLB
  pressure, stack-overflow risk in deep recursion).
- Slot size/alignment from vreg width/class; vector spills aligned to
  class width (16/32 bytes) — misaligned vector spill is a correctness
  bug on some targets, a performance bug on x86-64.
- Red zone (SysV, 128 bytes below `rsp`): usable only in leaf functions
  with no calls and no async-signal concerns; **not used in bootstrap** —
  revisit only with measurement. Simpler frame, fewer surprises.
- Callee-saved registers actually used are saved/restored on every exit
  path, including panic/unwind paths. The allocator emits the used set;
  prologue/epilogue generation (separate slice) must restore exactly
  that set. Mismatch here corrupts callers — verifier + tests cover it.

### 6.8 Interaction with safety

Allocation happens after ownership/borrow checking and must be
semantics-preserving for already-checked code: it may move values between
registers and stack slots but never extend a borrow's lifetime, never
keep a moved-from value alive as usable, and never reorder memory
operations. Spill stores/loads are compiler-private stack accesses —
bounds/overflow checks already emitted stay emitted; the allocator must
not "optimise away" a check's operands or hoist a load above its check.
If a future GC or stack-scanning feature needs pointer maps, spilled
pointer slots must be describable — noted as an open question (section
12), not silently assumed away.

## 7. Worked micro-example (illustrative, not a test result)

```
; 17 GPR values live across a loop body on x86-64 (16 GPRs, 1 reserved)
; => at least 2 values cannot be in registers inside the loop.
; Expected allocator behaviour:
;  - the two coldest values (lowest frequency-weighted use density,
;    e.g. used once after the loop) are spilled/split around the loop;
;  - no spill store/load is inserted inside the loop body for them;
;  - hot loop-carried values keep registers across the back edge
;    (phi coalesced, no move on the back edge).
; A result that spills a hot value, or inserts loop-body spill traffic
; for a cold value, fails the quality tests in section 10.
```

## 8. Diagnostics and dumps

- A dump flag (name TBD; trilingual 1:1:1 when named) prints intervals,
  assignments, spill decisions with costs, and the stats of 5.2.
  This is the primary debugging tool for misallocation and for the
  section 11 measurements; it is specified now so it is built with the
  allocator, not bolted on.
- Allocation failure is an internal compiler error, never a user error:
  spilling always makes allocation feasible, so "out of registers" must
  be unreachable. If it is reached, that is a compiler bug and the
  diagnostic (trilingual) says so, with function name and pressure stats.
- No user-facing warnings about spills in bootstrap. (A future
  "performance hint" lint is possible but is a product decision, not
  this slice.)

## 9. Verifier (required, not optional)

A standalone checker, runnable on allocator output, asserting:

1. No two overlapping intervals share a physical register (per class,
   respecting aliasing/sub-registers).
2. Every use is dominated by its def (register or spill slot), and every
   spill reload reads a slot written by the corresponding store on all
   paths.
3. All fixed/tied/early-clobber/clobber constraints hold at every
   instruction; caller-saved registers hold no live value across a call
   unless spilled/split around it.
4. Parallel copies are correctly sequentialised (simulate the copy set).
5. Callee-saved used-set matches prologue/epilogue save/restore set on
   every exit, including unwind edges.
6. Stack alignment at call sites; spill-slot alignment per class;
   no slot overlaps another simultaneously-live slot or the
   callee-saved/return-address area.
7. Reserved registers (`rsp`, scratch) never allocated to a vreg.

The verifier runs in debug builds on every function and in the test
suite on every test case. A verifier failure is a release blocker.

## 10. Test plan

Unit tests:

- Interval construction: straight-line, diamond, loop-carried phi,
  nested loops, irreducible CFG, unreachable blocks, critical edges
  (assert precondition), empty function, single instruction.
- Pressure: exactly-at-limit live values (no spills), limit+1 (exactly
  one spill, the coldest), 10k simultaneously live (correct + within
  compile-time budget, 6.3), all-values-live-across-call.
- Constraints: `div`-style fixed pair, shift-by-`rcx`, syscall clobbers,
  two-address tied operands, early-clobber, varargs, XMM/GPR class
  separation, sub-register aliasing.
- Spilling: farthest-next-use choice, loop-weighted choice (cold value
  spilled, hot kept — section 7), remat instead of spill, slot reuse by
  non-overlapping intervals, vector spill alignment.
- Moves: coalescing success/failure cases, parallel-copy cycle
  (swap), phi web with back-edge move elimination.
- Determinism: allocate twice, byte-identical output; allocate with
  vregs renumbered consistently, equivalent output.

Integration / differential tests:

- Random SSA program generator (seeded, reproducible) → allocate →
  verifier (section 9) → execute vs Phase-0 naive allocation and vs an
  interpreter oracle; any divergence is a miscompile bug with a seed.
- Real programs from the corpus (section 11) compiled and run; outputs
  diffed against the same programs built with the reference toolchain.
- Panic/unwind through frames with callee-saved registers in use;
  deep recursion (frame size sanity); leaf vs non-leaf functions.

Quality tests (assert on stats, 5.2 — these catch silent regressions):

- Known kernels (loop sum, memcpy-like, parser-ish state machine,
  register-pressure stress) have spill/move budgets: e.g. zero spills
  in the loop body for kernels that fit in registers. Budgets are set
  from first measured implementation and only tightened with evidence.

## 11. Acceptance criteria — C / Rust / Go

All criteria are **gates to measure**, on a fixed corpus, reported with
geomeans and per-program numbers. No gate is "passed" by this document.

Corpus (minimum): small kernels (fib, matmul, sort, hash table, parser,
interpreter loop, string scan) + at least two whole programs (the
compiler itself once self-hosting begins is the ultimate corpus entry).
Same source semantics in Pirbaba, C, Rust, and Go where the comparison
requires it; same machine, pinned, multiple runs, median reported.

### 11.1 C criterion — code speed

- Reference: `gcc -O2` (and `clang -O2` reported alongside).
- Gate: geomean runtime ≤ 1.10× gcc `-O2` across the corpus at the
  default optimisation level, with no single program > 1.5× without a
  written explanation tied to a named missing optimisation (not
  "allocator will fix it later" hand-waving).
- Allocator-specific sub-metrics reported every run: frequency-weighted
  spill loads/stores per 1k instructions, moves per 1k instructions,
  compared against gcc's output on the same kernels (from disassembly
  counts). If runtime misses the gate but spill/move counts match gcc,
  the gap is elsewhere (selection/scheduling) and must be attributed
  honestly rather than blamed on or credited to allocation.

### 11.2 Rust criterion — safety preserved

- Reference: `rustc -O` for runtime context (reported, not gated
  separately from 11.1); safety is the gate, not speed.
- Gate: allocator introduces zero safety regressions — the differential
  + fuzz suite (section 10) passes, verifier (section 9) clean on the
  whole corpus, and no test that is rejected by ownership/borrow
  checking becomes accepted or vice versa due to allocation (allocation
  runs strictly after checking; a test asserts pipeline order).
- Unsafe code: explicit `unsafe` blocks keep their semantics; allocator
  constraints from inline asm are honoured exactly (tested, section 10).
  The allocator must never make safe code unsound — one counterexample
  blocks release regardless of speed numbers.

### 11.3 Go criterion — compile speed

- Reference: `go build` on equivalent Go programs; also absolute budgets
  (Go comparison alone can hide a slow absolute number).
- Gates (default optimisation level):
  - Allocator ≤ 15% of total Pirbaba compile time on the corpus
    (geomean), measured from the stats of 5.2.
  - Total compile time ≤ 2× `go build` geomean on equivalent programs
    (whole-compiler gate; allocator's share reported separately so this
    slice's contribution is visible).
  - Pathological function (10k live values, section 10) allocates
    within a fixed time budget set at first measurement and regression-
    tested thereafter — no quadratic blowups, ever.
- `-O2` graph-coloring experiment (if built) has its own, looser but
  still bounded compile budget, set before it is built, per section 4.

### 11.4 Reporting rule

Every acceptance run reports: corpus version, machine, compiler versions
(Pirbaba/gcc/clang/rustc/go), per-program and geomean numbers for
runtime and compile time, and allocator stats. A number without that
context does not count as evidence (charter rule 2: no claim without
numbers; this adds: no numbers without provenance).

## 12. Risks and open questions

- **Block frequency quality** drives spill choices; static heuristics
  mispredict on data-dependent branches. Mitigation: cost interface
  ready for profile data; quality tests pin the cases we understand.
- **Pre-RA scheduling interaction:** scheduling for ILP raises pressure;
  scheduling for pressure loses ILP. Interface defined here; joint
  policy is a later slice and a known C-speed risk.
- **Frame-pointer policy** (omit or keep) changes allocatable count and
  debuggability; needs a user-visible decision before Phase 1 freezes
  `TargetRegInfo`.
- **GC / stack maps / precise roots:** undecided for the language. If
  added, spilled pointers need maps and some values may be pinned to
  slots across safepoints. Design leaves room; does not pre-build it.
- **SIMD width and mask registers** (AVX2/AVX-512) multiply classes and
  aliasing rules; bootstrap is SSE2-baseline x86-64 only.
- **AArch64** has more registers (31 GPR) and different constraints;
  the `TargetRegInfo` split is the mitigation, unproven until a second
  target exists.
- **Self-hosting:** the allocator will eventually compile itself; its
  own compile time and code quality on that workload are the real exam.
  Phase 0 naive allocation must remain available as a bootstrap fallback
  until linear scan is proven on the compiler's own source.

## 13. Honest status

Unimplemented. No IR, liveness, intervals, allocator, verifier, corpus,
or measurements exist yet. This document fixes the algorithm choice
(linear scan default, graph coloring only as a gated `-O2` experiment),
the contracts, and the acceptance gates so that implementation — when
ordered — starts from decisions instead of rediscovering them. The next
step, when the user orders it, is Phase 0 + the verifier skeleton, since
every later phase is tested against them.
