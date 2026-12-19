# 46 — Codegen: Inlining, Tail Calls, Leaf Functions, Code Size vs Speed (v2)

> **Status: SPEC / DESIGN ONLY — UNIMPLEMENTED.**
> As of this document, `~/workspace/pirba` contains only the charter/readme
> and empty `asm/`, `bench/`, `docs/`, `tests/` trees. There is **no lexer,
> parser, IR, code generator, optimizer, runtime, or benchmark harness** in
> this repo, and therefore **nothing described here exists, runs, or has been
> measured**. Every threshold, cost weight, and example below is a *starting
> hypothesis to be calibrated against real measurements*, not a result.
> No performance, safety, or compile-time claim in this document is proven.
> Per `CHARTER.md` rule 6 ("Accurate over volume. Bootstrap only, then ask
> user for suggestion"), implementation of this slice must not begin ahead
> of the bootstrap seed, and any new keyword/attribute spelling proposed
> here requires explicit user approval before it becomes language surface.

## 1. Purpose and scope

This slice specifies how the (future) Pirbaba code generator decides:

1. **Inlining** — when a call site is replaced by the callee body.
2. **Tail calls** — when a call in tail position reuses the caller's frame
   (sibling-call optimization), and when the language *guarantees* it
   (proper tail calls).
3. **Leaf functions** — functions that call nothing, and the frame/register
   simplifications that status permits.
4. **Code size vs speed** — the explicit, measurable trade-off policy that
   governs 1–3 plus alignment, cold-code outlining, and identical-code
   folding, per optimization level.

### 1.1 Non-goals (explicitly out of this slice)

- Register allocation algorithm itself (only its *inputs* from leaf/inline
  decisions are specified here).
- Instruction selection, scheduling, vectorization, loop transforms
  (unrolling, LICM, etc.) — separate slices; interactions are noted only
  where they change an inline/tail decision.
- Link-time optimization (LTO) implementation — only the *contract* that
  cross-module inlining requires is specified (§4.7).
- Profile-guided optimization (PGO) implementation — only the data the
  policy must be able to consume later (§9).
- Garbage collection, exceptions/unwinding design, and the ownership/borrow
  checker — this slice states the constraints those systems impose, it does
  not design them.
- Any target other than the bootstrap target (x86-64, System V AMD64 ABI)
  in v1 of this policy. Portability rules are stated so the policy is not
  x86-64-shaped by accident (§11).

### 1.2 Charter constraints this slice must satisfy

From `CHARTER.md`, verbatim in substance:

| # | Charter rule | Consequence for this slice |
|---|--------------|----------------------------|
| 1 | Trilingual 1:1:1 — every keyword/type/builtin/diagnostic in English, Bangla script, Banglish. No subset. | Any `inline` / `tail` / `musttail`-style surface syntax and every diagnostic in §10 must ship in all three forms simultaneously, or not at all. A form that exists in only one language is a defect, not a partial feature. |
| 2 | Fast as C — measured vs `gcc -O2` every step, geomean reported, no claim without numbers. | Inlining/tail/leaf decisions are judged only by measured geomean runtime vs `gcc -O2` on the §12 benchmark set. Thresholds are tuned to numbers, never to intuition alone. |
| 3 | Memory-safe as Rust — ownership/borrow, no null, bounds-checked, `unsafe` explicit. | No transform in this slice may elide a bounds check, drop, or borrow obligation, or introduce UB, as a side effect. §5 is normative. |
| 4 | Compile fast as Go — measured compile time every step. | Inlining is the classic compile-time sink. The policy carries a hard compile-time budget (§8.4); exceeding it is a failing gate even if runtime improves. |
| 5 | Assembly-written bootstrap seed; self-hosting endgame. | The policy must be implementable in the bootstrap compiler without depending on a host-language optimizer library. Cost model must stay small and deterministic (§4.4). |
| 6 | Accurate over volume. Bootstrap only, then ask user. | This document is the deliverable for now. No code, no keyword finalization, no threshold presented as tuned. |

## 2. Definitions

- **Call site**: one static occurrence of a call in a function body.
- **Callee size**: estimated instruction count of the callee *after* the
  cheap early cleanups that precede inlining (constant folding of literals,
  dead-branch removal on literal conditions), counted in the compiler IR,
  not in source lines. Source-line counts are forbidden as a cost input:
  they punish formatting, not code.
- **Leaf function**: a function whose body, after inlining decisions for
  *its* callees, contains no call instruction — including no implicit calls
  (see §6.1 for what counts as a call).
- **Tail position**: the call's result is the enclosing function's result,
  with no operation, conversion, drop, or cleanup of live values after it.
- **Sibling call**: a tail call compiled as "tear down frame, jump" instead
  of "call, tear down frame, return". An optimization; may or may not happen.
- **Proper tail call (PTC)**: a language guarantee that a call in tail
  position (under stated conditions) runs in bounded stack space. A semantic
  property; if promised, failure to apply it is a compiler bug.
- **Hot / cold**: estimated or measured execution frequency of a call site
  relative to its function. Until PGO exists, "hot" is a static estimate
  only (§4.5) and must be labelled as such in dumps.
- **Growth**: net IR instruction increase from inlining one call site:
  `callee_size − call_overhead_saved`. Call overhead saved includes argument
  setup that becomes dead and the call/return sequence itself.
- **Outlining**: the inverse of inlining — extracting a cold region into its
  own function to shrink the hot body. Specified only as the size-policy
  counterpart (§7.4); implementation is a later slice.

## 3. Pipeline placement

Proposed order (all stages future work; names are placeholders):

```text
parse → resolve → typecheck → borrow/ownership check → IR lowering
      → early cleanup (literal folding, unreachable removal)
      → INLINE DECISION + EXPANSION  (iterative, §4.6)
      → tail-call marking            (§5.2, on post-inline IR)
      → leaf classification          (§6, on post-inline IR)
      → codegen (frame layout, regalloc, emission)
      → identical-code folding / dead-function elimination (link step, §7.5)
```

Normative ordering rules:

1. **Inlining runs on IR, after borrow checking.** Inlining must never be
   needed to make a program pass the borrow checker, and must never be
   able to make an invalid program valid or vice versa. If a future design
   inlines before borrow checking (e.g. for generics), that is a different
   slice and must re-prove this property.
2. **Tail marking and leaf classification run after inlining**, because
   inlining both creates tail calls (callee's tail call becomes caller's)
   and destroys leaf status (inlined body may contain calls) and creates
   it (inlining the only call in a function makes it a leaf).
3. **One iterative pass, bounded.** Inline → reclassify → inline newly
   exposed small callees, until fixpoint or the growth budget (§4.4) is
   exhausted, whichever comes first. Unbounded iteration is forbidden
   (compile-time rule, charter 4).
4. Every decision must be reproducible from the IR alone: same input,
   same flags ⇒ same inline/tail/leaf decisions, byte-identical output
   modulo explicitly documented nondeterminism (none permitted in v1).

## 4. Inlining policy

### 4.1 Hard exclusions — never inline, at any level, regardless of hints

A callee is not inlined if any of the following hold. A user hint
(`inline`-style attribute, §4.8) cannot override this list; attempting to
force it is a compile error (diagnostic §10), not a silent ignore.

1. **Recursive cycle**: callee is in the same strongly-connected component
   as the caller (direct or mutual recursion). One level of recursive
   *unfolding* is a possible future extension (§13) and is **not** in v1.
2. **Address taken / indirect target**: the callee's address escapes, or
   the call is indirect (function pointer, virtual/interface dispatch)
   without a proven single target. Devirtualization is a separate slice.
3. **FFI / foreign functions**: no body available in Pirbaba IR.
4. **Variadic functions** and functions using a calling convention the
   inliner cannot model exactly.
5. **Functions containing constructs the inliner cannot clone faithfully**:
   in v1 this must conservatively include inline assembly, `unsafe` blocks
   that reference frame layout, and any construct whose semantics depend on
   being a separate frame (e.g. return-address inspection, stack-walking
   builtins). The list is maintained as code, and the default for a new
   construct is *not inlinable* until proven otherwise.
6. **Separate-compilation boundary without IR**: callee defined in another
   module whose IR is not available (no LTO / no cross-module IR in v1,
   §4.7).
7. **Debug-info integrity**: if `-g`-equivalent output is requested and the
   inliner cannot emit correct inline-frame debug records, it must either
   not inline or the build must say so loudly. Silently wrong debug info
   is forbidden.

### 4.2 Always-inline candidates (subject to §4.1)

Inline at `-O1` and above (never at `-O0`, §8.1) when any holds:

1. **Single call site** in the whole program (or module, in v1) and callee
   size ≤ single-site threshold (§4.4): inlining cannot grow total code
   once the out-of-line copy is dead-code-eliminated, and it removes the
   call. The out-of-line copy **must** actually be eliminated when it
   becomes unreachable, or this rule is a size regression, not a win.
2. **Trivial wrapper**: callee body is a single call / single return of a
   field or argument (getter/setter shape), size ≤ wrapper threshold.
3. **Constant-argument specialization**: at least one argument is a
   compile-time constant at this site *and* folding it provably shrinks
   the callee (dead branch, known-length loop bound, known index into a
   fixed array where the bounds check then folds). The *shrunk* size is
   what the cost model charges.
4. **Leaf-making inline**: inlining this callee makes the caller a leaf
   (§6) and the callee itself is a leaf. Charged at a discount (§4.4)
   because it also removes the caller's frame machinery.

### 4.3 General cost model

For all other candidates, inline iff:

```text
benefit(site)  >  cost(site)

cost(site)     = growth(site) × size_weight(opt_level)
benefit(site)  = call_overhead_saved
               + hotness_bonus(site)          // §4.5, static estimate in v1
               + specialization_bonus(site)   // §4.2.3, measured as IR removed
               + leaf_bonus(site)             // §4.2.4
               − register_pressure_penalty    // live values across the site
               − icache_penalty(caller_size)  // §7.2
```

Requirements on the model itself:

- **Integer arithmetic only**, small constants, no floating point, no
  learned/ML model in v1 (bootstrap implementability, charter 5;
  determinism, §3.4).
- Every weight is a named, documented constant in one place, so a tuning
  change is a one-line diff with a benchmark report attached.
- The model must be *explainable per decision*: a `-Z`-style dump flag
  (spelling TBD) prints, for every call site, the inputs and the verdict.
  A decision that cannot be explained from the dump is a bug.
- Register-pressure penalty must consider values live across the call:
  inlining into a site with many live values can cost more in spills than
  the call it removes. Ignoring this is the classic way inliners make
  code slower while making it bigger.

### 4.4 Thresholds and budgets (hypotheses, to be calibrated)

These numbers are **starting points borrowed from common practice in
C/Rust/Go-class compilers, not measurements of Pirbaba** (which does not
exist yet). They must be replaced by tuned values with benchmark evidence
before any release claim.

| Parameter | `-O0` | `-Os` (size) | `-O2` (default) | `-O3` (speed) |
|---|---|---|---|---|
| Max callee size, multi-site | 0 (no inline) | ~15 IR instrs | ~40 IR instrs | ~80 IR instrs |
| Max callee size, single-site | 0 | ~60 | ~150 | ~300 |
| Max caller growth, total | 0 | +10% | +50% | +150% |
| Max inline depth (chain) | 0 | 3 | 6 | 10 |
| Hot-site size multiplier | — | ×1 | ×2 | ×3 |
| Cold-site size multiplier | — | ×0 (never) | ×¼ | ×½ |

Hard budgets, all levels above `-O0`:

- **Per-function growth cap** (table above): once a function's budget is
  spent, remaining sites are not inlined, however attractive. Sites are
  considered in benefit order, not source order, so the budget is spent
  on the best sites first.
- **Per-module compile-time budget** (§8.4): inlining stops module-wide
  when the budget is hit; this must be reported in the dump, not silent.
- **No exponential blowup**: a chain `f→g→h→…` where each inlines the next
  is bounded by both depth and the root function's growth cap. A test
  (§12, INL-07) must prove compile time stays near-linear on an
  adversarial chain/diamond call graph.

### 4.5 Hotness estimation (static, v1)

Until PGO exists, hotness is estimated structurally:

- Call site inside a loop: hot, weight × loop nesting depth (capped).
- Call site on a path guarded by an error/cold branch (e.g. the
  failure arm of a result check, panic path): cold.
- Everything else: neutral.

Static estimates must be labelled `estimated` in dumps and must never be
reported as measured frequencies. When PGO lands (§9), measured data
replaces the estimate at the same decision points; the cost model shape
does not change.

### 4.6 Iteration and newly exposed callees

After inlining a callee, call sites inside the inlined body become sites
in the caller and are reconsidered in the same pass, subject to depth and
growth budgets. Their hotness is the *product* of the outer site's hotness
and their original hotness (a hot call inside a cold-inlined body is
cold). Getting this wrong — treating exposed sites as fresh neutral sites
— is a named bug class with a dedicated test (INL-09).

### 4.7 Cross-module inlining

- **v1: same-module only.** A public function called from another module
  is not inlined; its out-of-line copy is the only copy. This keeps
  separate compilation and compile times Go-like (charter 4) and matches
  the bootstrap's likely simplicity.
- Consequence that must be documented to users: small public helpers
  across module boundaries will not inline in v1, so hot cross-module
  helpers are a known performance gap vs `gcc -O2` + LTO and vs Rust
  (which inlines cross-crate via serialized IR for `#[inline]`/generic
  functions). This gap must appear in benchmark reports as a named cause
  when it bites, not be hidden in the geomean.
- Future options, in order of preference to evaluate later: (a) serialized
  IR for small/`inline`-hinted functions only (Rust-like), (b) full LTO
  (C-like, compile-time-expensive), (c) generics/monomorphization always
  carry IR (likely mandatory if generics exist). Decision deferred until
  the module system exists; **not** decided by this document.

### 4.8 User hints (surface syntax — PROPOSED, not approved)

Illustrative only; spelling, and the Bangla/Banglish equivalents, require
user approval and trilingual 1:1:1 delivery (charter 1) before any of
this is language:

```text
@inline          -- hint: bias the cost model strongly toward inlining
@inline_always   -- require inlining; error if §4.1 forbids it
@inline_never    -- forbid inlining this function (e.g. cold error path,
                    deliberate code-size or compile-time control)
```

Semantics that must hold whatever the spelling:

- `@inline` is a hint, never a guarantee; the compiler may decline and
  must say why in the dump.
- `@inline_always` failing is a **compile error with a trilingual
  diagnostic** naming the §4.1 rule that fired — never a silent fallback.
- `@inline_never` is absolute, including single-site and wrapper rules.
- Hints on a function apply at its call sites; there is no call-site hint
  syntax in v1 (keep surface small).

## 5. Correctness constraints (normative)

These override every performance rule above. A transform that violates
one is wrong even if benchmarks improve.

### 5.1 Inlining must be semantics-preserving, exactly

1. **Drop/destructor order** of values owned by caller and callee is
   unchanged, including on panic/unwind paths. Inlining that moves a drop
   across an observable operation is forbidden.
2. **Bounds checks** (charter 3) survive inlining unless the check is
   *proven* redundant by the same proof that would be valid without
   inlining (e.g. constant index into known-length array). "The callee
   was small" is not a proof.
3. **Borrow obligations**: lifetimes in the inlined body are substituted,
   not extended. Inlining must not make a borrow live longer in a way
   observable to the borrow checker — it runs after checking (§3.1)
   precisely so this is a codegen concern only, and codegen must still
   not keep a borrowed value alive past its drop point for convenience.
4. **Panic behaviour**: a panic in inlined code reports the same source
   location (callee's, with inline chain) as out-of-line. Panic payloads
   and unwind tables must be correct for inlined frames.
5. **`unsafe` boundary**: inlining an `unsafe` callee into safe code does
   not make the caller's code `unsafe`, and diagnostics/lints that track
   `unsafe` regions must still attribute the inlined body correctly.
6. **No new UB**: the inliner operates on checked IR; it must not
   introduce uninitialized reads, aliasing violations, or integer-overflow
   assumptions that the source semantics do not grant. If Pirbaba defines
   signed overflow as panic/wrap (TBD elsewhere), inlining must preserve
   whichever it is.

### 5.2 Tail calls: guarantee vs optimization — decision required

Two different features are often conflated; Pirbaba must choose, and this
document does **not** choose for the user:

- **Option A — sibling-call optimization only** (C/Rust/Go status quo):
  the compiler *may* turn a tail call into a jump when profitable and
  legal (§5.3). No stack-space guarantee; deep tail recursion can still
  overflow. Simpler; matches all three reference languages.
- **Option B — proper tail calls** (Scheme/OCaml-style guarantee):
  tail calls under stated conditions *must* run in bounded stack.
  Enables recursive-descent/state-machine styles without loops, but
  constrains ABI (stack-passed arguments, §5.3.3), debug info, and
  destructor rules, and is a semantic promise that can never be
  withdrawn.
- **Option C — explicit guaranteed form**: ordinary tail calls are
  Option A; a distinct syntax (illustrative: `become f(args)` /
  `@musttail`, trilingual spellings TBD) requests the guarantee and is a
  compile error if it cannot be honoured. Rust's unstable
  `become`/`musttail` exploration is the reference point.

**Recommendation of this spec (for user ruling, not a decision):**
Option C. It gives the guarantee where a programmer asks for it and can
be told "no" at compile time, without making every tail call an ABI
constraint. Until the user rules, implementers must assume **Option A**
(the weakest promise) so no code comes to depend on an unmade guarantee.

### 5.3 Tail-call legality (when a sibling call may be emitted)

All must hold; if any fails, emit an ordinary call + return:

1. Call is in tail position (§2): result returned unchanged — no
   conversion, no wrapping, no drop of a live owned value after the call.
   If owned values must be dropped after the call, it is not a tail call,
   full stop. (Dropping them *before* the call is legal only if the drop
   order relative to argument evaluation is preserved.)
2. No live borrow or reference into the caller's frame is passed to, or
   reachable by, the callee. A tail call that hands the callee a pointer
   into the frame being torn down is a use-after-free generator.
3. **Argument placement**: arguments passed in registers are fine;
   arguments passed on the stack require the callee's stack-argument area
   to fit within / be movable from the caller's outgoing area without
   overwriting live data. If the ABI layout does not permit it, no
   sibling call (this is the classic reason guaranteed PTC constrains
   the ABI).
4. Caller and callee return types are ABI-identical (not merely
   source-compatible): same registers, same classification. Returning a
   struct by hidden pointer (`sret`) requires the hidden pointer to be
   forwarded unchanged.
5. No cleanup handlers, deferred calls, or unwind actions are pending in
   the caller that must run after the call.
6. Variadic callees, and callees with a different calling convention,
   are excluded in v1.
7. Self-recursion is not special-cased in the legality rules; a
   self tail call may additionally be turned into a loop by a separate
   transform, but that transform must obey the same drop/borrow rules
   and is out of scope here.

### 5.4 Interaction: inlining vs tail calls

- Inlining a callee whose body ends in a tail call can *create* a tail
  call in the caller; tail marking after inlining (§3.2) must catch it.
- Inlining must not *destroy* a user-requested guaranteed tail call
  (Option C): if the guaranteed call ends up inside an inlined body in
  non-tail position, that is a compile error or the inline is declined —
  never a silent loss of the guarantee.
- A function that is the target of a guaranteed tail call must not be
  inlined into that site (that would change the stack behaviour the
  programmer asked to bound).

## 6. Leaf functions

### 6.1 Classification

A function is a leaf iff its post-inline IR contains no call of any kind,
where "call" includes:

- direct and indirect calls;
- implicit calls the compiler itself inserts: panic/abort paths that call
  a panic handler, bounds-check failure paths, allocation, drop glue for
  owned values, `memcpy`/`memset` for large copies, floating-point
  helper calls on targets without the instruction;
- calls hidden in operators if the language desugars any operator to a
  call.

Classification is computed, never declared. A user assertion syntax
(`@leaf`-style) is **not** proposed: it would be a promise the compiler
must police for no user benefit. The dump (§4.3) reports leaf status and,
for near-leaf functions, which single call disqualifies them.

### 6.2 What leaf status permits (x86-64 SysV specifics, v1 target)

1. **No frame pointer, minimal/no prologue**: if the function needs no
   stack slots beyond the red zone and makes no calls, it may omit frame
   setup entirely. Red-zone use (128 bytes below `rsp` on SysV) is
   permitted **only** for leaf functions, and only where the target ABI
   guarantees it — this is precisely why leaf classification must be
   exact (§6.1): a misclassified leaf that makes a call will have its
   red-zone data clobbered by the callee.
2. **Caller-saved registers are truly free**: no call means no clobber,
   so values can live in caller-saved registers across the whole body
   without spill/reload around call sites. Register allocation must be
   told; this is often leaf status's biggest win.
3. **Shrink-wrapping**: if a leaf (or near-leaf) function needs callee-saved
   registers or a frame only on a cold path, prologue/epilogue may be
   moved onto that path so the hot path pays nothing. Specified here as
   permitted; implementation may lag basic leaf handling.
4. **Alignment**: leaf functions still obey stack-alignment rules at any
   point where they could be observed (e.g. if they contain inline asm
   or are reachable by unwind). "Leaf" is not a licence to misalign.

### 6.3 Leaf-related policy

- The inliner gets a bonus for *creating* leaves (§4.2.4) and a penalty
  for *destroying* leaf status: inlining a non-leaf callee into a leaf
  caller costs the caller its frame/red-zone/register advantages, and
  the cost model must charge for that, not just for growth.
- Cold-path calls (panic, allocation failure) should be outlined so the
  hot body stays leaf-shaped where possible; whether a panic path
  disqualifies leaf status depends on whether it is a call or a trap
  instruction — a runtime-design decision this slice flags but does not
  make. If panic = call, almost nothing is a leaf and §6.2 wins evaporate;
  that trade-off must be decided with numbers, not by accident.

## 7. Code size vs speed policy

### 7.1 Optimization levels

| Level | Intent | Inlining | Tail calls | Leaf/shrink-wrap | Alignment |
|---|---|---|---|---|---|
| `-O0` | Fastest compile, debuggable, predictable | None (§4.4) | None | Frame always; no red-zone tricks | Minimal |
| `-Os` | Smallest binary | §4.4 size column; cold sites never | Sibling calls when legal (they shrink code too) | Yes — leaves shrink code | Minimal; no padding for speed |
| `-O2` | Default; C-parity target | §4.4 default column | Sibling calls when legal | Yes | Function/loop alignment where measured to help |
| `-O3` | Max speed, size be damned within budget | §4.4 speed column | Sibling calls when legal | Yes | Aggressive, if measured |

Flag spellings (`-O0` etc.) are illustrative and follow C/Rust/Go
convention; final CLI surface is a separate decision. Whatever the
spelling, `-O0` semantics — *no inlining, no tail-call transform, frames
present* — are normative, because debugging and teaching (including the
Bangla learning material) depend on code shape matching source shape.

### 7.2 Why size is a speed issue (not just a disk issue)

- **Instruction cache**: inlining that grows hot code past icache capacity
  makes the program slower while looking "more optimized". The cost
  model's `icache_penalty` (§4.3) exists for this; its shape (penalty
  grows as caller size crosses cache-relevant thresholds) matters more
  than its exact constants, which are tuned by measurement.
- **Branch prediction / layout**: hot/cold splitting (cold blocks moved
  out of the hot path) is preferred over inlining cold code into hot
  functions at every level.
- Therefore `-O3` is not "inline everything": it is "spend more growth
  budget where hotness justifies it". A change that grows `.text`
  substantially must show a runtime win on §12 benchmarks or be reverted,
  at every level.

### 7.3 Size accounting

Every benchmark report (§12) must include, per program and level:
`.text` size, total binary size, and growth attributable to inlining
(from the dump). A runtime geomean without the size column is an
incomplete report and must not be used to claim charter-2 progress.

### 7.4 Outlining (cold-code extraction)

Specified as policy, implementation later: at `-Os` and `-O2`, a cold
region (error handling, panic construction, rare branch) larger than a
threshold (hypothesis: ~20 IR instructions) is a candidate for extraction
into a separate `@inline_never` function, provided extraction does not
force extra copies of owned values or change drop order (§5.1 applies
symmetrically). Outlining and inlining must not fight: an outlined region
is marked so the inliner does not immediately pull it back.

### 7.5 Identical-code folding and dead-function elimination

- Functions that become unreachable after inlining (notably single-site
  callees, §4.2.1) are eliminated. This is required for the size
  accounting of §4.2.1 to be honest.
- Byte-identical functions may be folded to one copy at `-Os`/`-O2`
  **only if** function-address identity is not observable in the language
  semantics, or folding is restricted to functions whose address is never
  taken/compared. If Pirbaba later guarantees distinct addresses for
  distinct functions (as C does), folding must respect it. Decision
  flagged, not made, here.

## 8. Compile-time budget (charter 4)

### 8.1 `-O0` is the compile-time floor

No inlining, no tail transform, no iterative passes. `-O0` compile time
is measured on every benchmark run; regressions here are treated as
seriously as runtime regressions.

### 8.2 Inlining cost controls

- Callee IR is cloned, not re-analysed from source; cloning cost is
  linear in callee size and charged against the module budget.
- No re-running of borrow checking or type checking on inlined bodies
  (§3.1 ordering exists partly for this).
- Decision pass is O(call sites × small constant); any design needing
  whole-program fixpoint iteration beyond §3.3's bounded loop must
  justify itself against the Go compile-time criterion (§12.3).

### 8.3 Determinism and incrementality

- Decisions depend only on the module being compiled (v1, §4.7), so
  unchanged modules need not be recompiled when a callee module changes —
  except that changing a function's *size* can change inline decisions
  in its own module, which is fine and expected.
- If cross-module inlining arrives later, its incremental-compilation
  cost must be measured and reported before adoption, not after.

### 8.4 Budget numbers (hypotheses)

- Inlining + tail + leaf passes together: ≤ 15% of total `-O2` compile
  time on the benchmark set.
- `-O2` total compile time: within the Go criterion of §12.3.
- Exceeding either is a failing acceptance gate (§12), however good the
  runtime numbers look.

## 9. Future: profile-guided optimization

Not in v1. The policy is shaped so PGO can slot in:

- Hotness input (§4.5) is a single value per call site with a provenance
  tag (`estimated` vs `measured`); PGO replaces the value, not the model.
- Profile data must be versioned and stale-profile use must warn
  trilingually, never silently mislead the inliner.
- No PGO claim may be made until the collect/merge/use loop exists and is
  measured end-to-end, including its compile-time cost.

## 10. Diagnostics (trilingual, charter 1)

Every diagnostic below must exist in English, Bangla script, and Banglish
with identical information content (same rule cited, same location, same
suggested fix) before the feature that emits it ships. Draft English texts
only are given here; Bangla/Banglish versions are **not** drafted in this
document because they must be written/approved as first-class text, not
machine-derived afterthoughts — and inventing them here without review
would violate the 1:1:1 rule in spirit. This is an open task, listed in
§13, not a completed item.

| ID | Situation | Draft (English) |
|----|-----------|-----------------|
| D-INL-1 | `@inline_always` on a §4.1-excluded callee | "cannot always-inline `f`: it is recursive / its address is taken / … (rule 4.1.n)" |
| D-INL-2 | `@inline` hint declined (dump/verbose only, not a warning by default) | "`f` not inlined at this site: cost X > benefit Y (size …, hotness estimated …)" |
| D-TAIL-1 | Guaranteed tail call (Option C) cannot be honoured | "this tail call cannot be guaranteed: owned value `v` is dropped after the call / argument passed on stack / …" |
| D-TAIL-2 | Guaranteed tail call destroyed by inlining (§5.4) | "guaranteed tail call would be lost by inlining `g`; inline declined / error" |
| D-SIZE-1 | Module inline budget exhausted (§4.4) | "inlining budget for module `m` exhausted; remaining call sites compiled out-of-line" |

Warnings policy: declined hints and budget exhaustion are **not** default
warnings (they would train users to ignore warnings); they are available
via the dump/verbose flag. Errors (D-INL-1, D-TAIL-1) are always errors.

## 11. Portability rules

- The cost model, legality rules, and budgets are target-independent.
  Target-specific facts (red-zone size, register counts, stack-argument
  rules, alignment) enter only through a small target-description table.
- A target without a red zone simply never gets §6.2.1; leaf status still
  pays via §6.2.2. No policy rule may assume the red zone exists.
- Tail-call legality (§5.3.3) is evaluated against the target ABI table,
  so a future AArch64/RISC-V port reuses the policy and replaces the table.

## 12. Tests and acceptance criteria

Nothing in this section can run today: there is no compiler. These are
the gates that must exist and pass before any part of this slice is
claimed done. Test IDs are stable references for future test files.

### 12.1 Correctness tests

| ID | Test | Pass condition |
|----|------|----------------|
| INL-01 | Single-site small callee at `-O2` | Inlined; out-of-line copy absent from binary; behaviour identical to `-O0` build on same inputs |
| INL-02 | Recursive / mutually recursive callee with `@inline_always` | Compile error D-INL-1, trilingual; no binary produced |
| INL-03 | Address-taken callee | Not inlined at any level; function-pointer call still reaches the real function |
| INL-04 | `@inline_never` callee, single site, tiny | Not inlined; dump cites the hint |
| INL-05 | Callee with owned value + drop, inlined into caller with owned values | Drop order trace identical to `-O0` (instrumented drops), including panic path |
| INL-06 | Bounds-checked indexing inside inlined callee, runtime index | Check still fires on out-of-range input; constant-index case folds only with proof |
| INL-07 | Adversarial diamond/chain call graph (depth ≥ 12, fan-out ≥ 4) | Compile time near-linear in program size; growth caps respected; dump shows budget stops |
| INL-08 | `-O0` build of every INL test | No inlining anywhere (dump empty); frames present; behaviour identical |
| INL-09 | Hot site inside cold-inlined body (§4.6) | Exposed site treated as cold; not inlined at `-Os` |
| INL-10 | Register-pressure site: many values live across call to medium callee | Decision matches cost model; if inlined, no spill regression vs out-of-line on benchmark variant |
| TAIL-01 | Simple self tail recursion, depth 1e6, Option A | Either runs (sibling call applied, dump confirms) or stack-overflows *cleanly* with a diagnostic — never silent corruption. Under Option C syntax: must run |
| TAIL-02 | Tail call with owned value dropped after call | Not a tail call; ordinary call emitted; drop order preserved |
| TAIL-03 | Tail call passing reference into caller frame | Sibling call refused; dump cites §5.3.2 |
| TAIL-04 | Tail call with stack-passed arguments exceeding caller outgoing area | Sibling call refused (or correctly relocated with proof); no argument corruption under stress inputs |
| TAIL-05 | Mutual tail recursion `f→g→f`, depth 1e6 | Same pass condition as TAIL-01 |
| TAIL-06 | Guaranteed tail call (Option C) that is illegal | Compile error D-TAIL-1, trilingual, naming the blocking rule |
| LEAF-01 | Pure arithmetic function | Classified leaf; no frame, no call in disassembly; correct results |
| LEAF-02 | Function whose only call is a panic path | Classification matches the §6.3 runtime decision; dump names the disqualifying call if non-leaf |
| LEAF-03 | Leaf caller + non-leaf callee inline candidate | Cost model charges leaf-destruction penalty; dump shows it |
| LEAF-04 | Misclassification guard: function with implicit `memcpy`/drop-glue call | Classified non-leaf; red zone not used for live data across the implicit call |
| SIZE-01 | `-Os` vs `-O2` vs `-O3` on benchmark set | `.text` ordering `-Os ≤ -O2 ≤ -O3` per program, or deviation explained in report |
| SIZE-02 | Cold error-path region in hot function | Outlined or cold-split at `-O2`; hot path contains no error-construction code |
| SIZE-03 | Identical functions, address taken and compared | Folding does not break address-identity semantics (§7.5 decision) |
| DET-01 | Same input compiled twice, all levels | Byte-identical binaries (or documented, justified exception) |
| DBG-01 | Inlined + tail-called code under debugger, `-g` equivalent | Backtrace shows inline chain; variables inspectable or explicitly marked optimized-out, never wrong-valued |

Differential testing requirement: every correctness test above runs the
same program at `-O0` and at the level under test and compares observable
behaviour (stdout, exit code, drop trace, panic message/location). `-O0`
is the semantic reference because it performs none of these transforms.

### 12.2 C criterion — "fast as C" (charter 2)

- Benchmark set: a fixed, versioned suite of small-to-medium programs
  (compute kernels, data-structure workloads, string processing, a
  recursive-descent parser shape, a state-machine shape for tail calls),
  each also written in idiomatic C, compiled `gcc -O2`. The suite itself
  does not exist yet and must be built before any number is quoted.
- Report per program and as geomean: Pirbaba `-O2` runtime ÷ `gcc -O2`
  runtime, plus `.text` sizes (§7.3), plus compile times (§12.3).
- **Acceptance gate (proposed, for user confirmation):** geomean ratio
  ≤ 1.10 on the suite, no single program > 1.50 without a named,
  understood cause (e.g. §4.7 cross-module gap) recorded in the report.
  Until the suite exists, the honest status is **unmeasured**, and no
  "fast as C" wording may be used about Pirbaba.
- Inlining-specific ablation: report `-O2` with inlining disabled vs
  enabled, so this slice's actual contribution (positive or negative) is
  visible rather than assumed.

### 12.3 Go criterion — "compile fast as Go" (charter 4)

- Measure clean-build wall time of the benchmark suite (and, later,
  self-hosting build) vs `go build` of equivalent Go programs, same
  machine, same cold/warm cache conditions stated in the report.
- **Acceptance gate (proposed):** Pirbaba `-O2` compile time ≤ 2× Go
  build time geomean on the suite; `-O0` ≤ 1×. Inlining passes within
  the §8.4 share. Numbers or it did not happen.

### 12.4 Rust criterion — "memory-safe as Rust" (charter 3)

- No test in §12.1 may pass by weakening a safety check: INL-05, INL-06,
  TAIL-02, TAIL-03, LEAF-04 are the named guards.
- Fuzz/property requirement before release: generate random small
  programs mixing ownership, drops, indexing, recursion, and tail calls;
  `-O0` vs `-O2`/`-O3` observable behaviour must match on every generated
  program, and sanitizer-instrumented builds (where available) must
  report no memory errors attributable to these transforms.
- `unsafe` audit: inlining/tail/leaf code in the compiler itself, and any
  `unsafe` it emits into generated code, is listed and justified; the
  transforms must not require new `unsafe` surface in user programs.

### 12.5 Acceptance checklist for this slice (all required)

- [ ] User has ruled on tail-call option A/B/C (§5.2) and on hint syntax
      + trilingual spellings (§4.8), or explicitly deferred them.
- [ ] Bootstrap compiler exists and can compile the §12.1 test programs
      at `-O0` (prerequisite; this slice does not jump the queue).
- [ ] Cost model implemented with named constants and per-decision dump.
- [ ] All §12.1 tests pass, including differential `-O0` comparison.
- [ ] §12.2 / §12.3 / §12.4 reports produced with real numbers, geomeans,
      size columns, and named causes for outliers.
- [ ] Diagnostics §10 delivered trilingually 1:1:1.
- [ ] Thresholds in §4.4 replaced by tuned values, each change backed by
      a benchmark report; or explicitly kept with evidence they are fine.
- [ ] No claim in README/docs exceeds what the reports show.

## 13. Open questions for the user

1. Tail calls: Option A (optimization only), B (guaranteed proper tail
   calls), or C (explicit guaranteed form)? Spec recommends C (§5.2).
2. Hint syntax and its Bangla/Banglish forms (§4.8) — and whether hints
   exist at all in v1, or the policy is hint-free until measured need.
3. Cross-module inlining (§4.7): accept the v1 same-module limit and its
   known gap vs Rust/C+LTO, or prioritize serialized IR earlier?
4. Panic mechanism (§6.3): call-based (kills leaf status widely) or
   trap-based (preserves it)? Needs runtime design + numbers.
5. Function-address identity (§7.5): does Pirbaba guarantee distinct
   addresses for distinct functions, constraining identical-code folding?
6. Acceptance numbers (§12.2/§12.3): are geomean ≤ 1.10 vs `gcc -O2` and
   ≤ 2× Go compile time the right gates, or should they be tighter/looser?
7. Bangla/Banglish diagnostic texts (§10): who writes/approves them, so
   they are first-class rather than translations of the English drafts?
8. Recursive unfolding (one level) and loop-ification of self tail calls:
   in scope for a later slice, or permanently out?

## 14. Risks and known traps

- **Inlining as compile-time and size blowup** — mitigated by budgets
  (§4.4, §8) and INL-07, but only measurement proves the mitigation.
- **Icache regressions disguised as optimization** (§7.2) — mitigated by
  mandatory size columns and ablation reports.
- **Leaf misclassification → red-zone corruption** (§6.2.1) — the single
  most dangerous bug in this slice; LEAF-04 and conservative §6.1
  defaults exist for it. When in doubt, non-leaf.
- **Tail call + drop/borrow interaction → use-after-free** (§5.3.1–2) —
  TAIL-02/03 are release-blocking tests.
- **Threshold cargo-culting**: copying GCC/Rust/Go numbers without
  Pirbaba measurements. §4.4 numbers are labelled hypotheses for exactly
  this reason; tuning without the §12 suite is forbidden by charter 2/4.
- **Guarantee creep**: users depending on sibling calls that were only
  ever an optimization (Option A). Documentation must state the
  non-guarantee plainly, in all three languages, from day one.

---

*End of slice 46. Status restated: design only, unimplemented,
unmeasured. Next step is user ruling on §13 — not code.*
