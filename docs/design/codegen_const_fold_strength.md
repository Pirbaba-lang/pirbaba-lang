# Pirbaba v2 — 45: Codegen — Constant Folding, Strength Reduction,
# Division/Modulo by Constant, Overflow-Check Preservation

| Field | Value |
|---|---|
| Slice | 45 / 100 (v2 restart) |
| Status | **SPEC / DESIGN ONLY — UNIMPLEMENTED** |
| Repo state at writing | `~/workspace/pirba` effectively empty (CHARTER.md, README.md, empty `asm/ bench/ docs/ tests/`); no compiler, IR, codegen, or test harness exists to attach this to |
| Scope of this document | Constant folding, strength reduction, div/mod-by-constant lowering, and preservation of overflow checks through all three |
| Out of scope | General CSE/GVN, LICM, inlining, register allocation, instruction selection for non-constant operands, float reassociation/fast-math, vectorization, constant *propagation* through memory/SSA phi merging beyond §4.6 |

> Honesty note: nothing in this document is implemented, measured, or
> verified. Every "must" is a requirement on a future implementation;
> every code fragment is illustrative pseudocode, not Pirbaba source that
> compiles today. Acceptance (§11) is written so it cannot be claimed
> passed by this document alone.

---

## 1. Purpose and non-goals

Reduce the cost of arithmetic whose operands are partly or wholly known
at compile time, **without changing observable semantics** — in
particular without deleting, weakening, or inventing overflow behaviour,
traps, or division-by-zero behaviour that the source program specified.

Non-goals, explicitly:

1. No reassociation of floating point, no `-ffast-math`-style licences.
   FP folding is permitted only where §5.4 says so.
2. No speculative execution: a folded/reduced form must not introduce a
   trap, fault, or side effect on a path where the original would not
   have executed (and vice-versa: must not remove a trap the original
   would have taken, except where §6 proves the trap unreachable).
3. No change to evaluation order of side-effecting subexpressions.
   Folding applies to pure arithmetic subtrees only.
4. This pass is not an excuse to widen/narrow types silently (§3).

## 2. Definitions

- **Constant**: a value known at compile time, representable exactly in
  the operation's result type, including its signedness and width.
  Compile-time-known includes literals, `const` items after evaluation,
  and results of prior folding in this pass. It does *not* include
  `static`/mutable globals, FFI results, or target-dependent values
  (e.g. pointer width) unless the target is fixed for the compilation
  and the value is recorded as target-constant with provenance.
- **Checked operation**: arithmetic whose overflow/underflow (or
  div-by-zero, `INT_MIN / -1`) is a defined, observable event in
  Pirbaba semantics — panic/trap, `Option`/`Result` return, or
  carry-flag output, per the operation's declared mode (§3.2).
- **Wrapping operation**: arithmetic defined modulo 2^N; overflow is
  not an event.
- **Saturating operation**: clamps to `MIN`/`MAX`; overflow is defined
  behaviour, still observable in the result value.
- **Strength reduction**: replacing an operation with a cheaper
  equivalent sequence (multiply→shift/add, divide→multiply-high/shift,
  modulo→mask/subtract, power→multiply chain) under proof of
  equivalence for *all* inputs in the type, including edge values.
- **Folding**: evaluating an operation at compile time and replacing
  it with its constant result (or with a compile-time diagnostic /
  deferred trap, per §6).

## 3. Semantic preconditions (must be settled before implementation)

This pass cannot be implemented correctly until the language pins down
the following. The spec assumes the bracketed defaults; if Pirbaba
chooses otherwise, §5–§8 tables must be re-derived, not patched ad hoc.

### 3.1 Integer types
Fixed-width signed/unsigned (`i8..i128`, `u8..u128`, plus `isize/usize`
resolved per target), two's-complement representation. No
implementation-defined signed overflow: every arithmetic op carries
one of the modes in §3.2. [Assumed; matches Rust.]

### 3.2 Overflow modes
Each arithmetic operation in IR carries an explicit mode, one of:
`checked` (trap/panic on overflow), `wrapping`, `saturating`, and —
only if the language admits it — `unchecked` (overflow is UB, optimizer
may assume it does not happen). **Default source-level mode must be
declared by the language spec** (Rust: checked in debug, wrapping in
release unless `overflow-checks` set; C: signed overflow UB, unsigned
wrapping; Go: always wrapping, except div-by-zero panics).

Requirement: the mode travels with the IR node through every transform
in this pass. A transform that cannot preserve the mode must not fire
(§8). Dropping a `checked` flag during folding/reduction is a
correctness bug, not an optimization.

### 3.3 Division semantics
Truncation toward zero for signed division; remainder takes the sign
of the dividend (`a == (a/b)*b + a%b`). [Assumed; matches C99+, Rust,
Go. Floor/Euclidean division, if offered, are distinct ops and need
their own lowering rows — do not reuse truncating sequences.]
Division by zero and `INT_MIN / -1` (signed) are checked events in
all modes except an explicit `unchecked`/UB mode.

### 3.4 Shifts
Shift amount ≥ bit-width, or negative, is a checked event (Rust/Go
differ: Rust checked-mode panics, Go defines it as 0/`-1` fill; C is
UB). Folding/reduction must follow the declared rule; strength
reduction must never *generate* an out-of-range shift (e.g. `x << 64`
for `u64` when reducing `x * 2^64` — that multiply is `0` wrapping /
overflow checked, and must be folded as such, not shifted).

### 3.5 Floating point
IEEE-754 binary32/binary64, round-to-nearest-even, no excess precision
(no x87-style double rounding). NaN payloads and signalling NaNs:
folding must not be required to preserve payloads unless the language
promises it; if it does, FP folding is restricted per §5.4.

## 4. Constant folding — design

### 4.1 Where it runs
Two sites, same evaluator, one implementation (duplicated evaluators
diverge; that is how C front ends acquired fold-vs-runtime mismatches):

1. **Front-end / const-eval**: `const` items, array lengths, case
   labels, generic const arguments. Errors here are compile-time
   diagnostics (§6.1).
2. **IR pass**: after lowering, before/within instruction selection,
   iterated to fixpoint with propagation of folded values into users.
   Errors here become deferred traps or diagnostics per §6.2 — never
   silent wraparound of a `checked` op.

The evaluator is a pure function
`eval(op, mode, ty, operands) -> FoldResult` where
`FoldResult = Value(c) | Overflow | DivByZero | InvalidShift | NotFoldable`.
It must be total: every (op, mode, ty, operand) combination returns
one of these; it must never panic the compiler, and never use host
arithmetic whose overflow behaviour leaks into the result (evaluate in
a wider type — `i128`/`u128` headroom or bignum — then range-check
against `ty`; for `i128`/`u128` operands use checked host ops or
explicit limb arithmetic).

### 4.2 Foldable operations
All pure integer ops: `+ - * / % << >> & | ^ ~`, unary `-`, comparisons,
`min/max/clamp` if primitive, casts between integer types (§4.5),
`select` with constant condition (only the taken arm's value is used;
the untaken arm must not be evaluated for traps — it may contain
`1/0` in dead code without diagnostic in IR context; in const-eval
context, follow the language's dead-branch rule and document it).
Boolean ops with short-circuit semantics fold only respecting
short-circuit: `false && (1/0 == 0)` folds to `false` with no trap.

### 4.3 Algebraic identities (one constant operand)
Permitted only with the mode conditions shown. `x` = non-constant.

| Identity | wrapping | saturating | checked |
|---|---|---|---|
| `x + 0`, `x - 0`, `x \| 0`, `x ^ 0`, `x << 0`, `x >> 0` → `x` | ✓ | ✓ | ✓ (no overflow possible) |
| `x * 1`, `x / 1` → `x` | ✓ | ✓ | ✓ |
| `x * 0` → `0` | ✓ | ✓ | ✓ (product never overflows) |
| `x & 0` → `0`; `x & -1`(all-ones) → `x`; `x \| -1` → `-1` | ✓ | ✓ | ✓ |
| `x % 1`, `x % -1` → `0` | ✓ | ✓ | ✓ **except** must not erase… `x % -1` never traps even for `INT_MIN` (remainder defined; only the quotient `INT_MIN / -1` overflows) — verify against §3.3 before relying on this |
| `0 - x` → `-x` | ✓ | ✓ | ✓ only if negation keeps `checked` mode (overflow at `INT_MIN` preserved) |
| `x - x` → `0` | ✓ | ✓ | ✓ (difference of equal values never overflows) — only if both operands are the *same SSA value* and pure |
| `x + x` → `x * 2` / `x << 1` | ✓ | ✗ saturating add ≠ wrapping shift at `MAX` | only if result keeps `checked` mode and check is equivalent (shift-based check must detect the same overflow set) |
| `x * -1` → `-x` | ✓ | ✗ (`sat(-1 * INT_MIN) = MAX`, `-INT_MIN` saturating = `MAX` — actually equal; re-derive per type before enabling) | only with `checked` negation |
| `x / -1` → `-x` | ✗ wrapping div still traps on `INT_MIN / -1` in most semantics (§3.3) | ✗ | only with `checked` negation **and** proof the trap sets coincide — they do (`INT_MIN` only), but this must be a tested row, not an assumption |
| `x < MIN`, `x > MAX` (unsigned `x < 0`) → `false`; duals → `true` | ✓ | ✓ | ✓ |
| `x == x` → `true` (integers) | ✓ | ✓ | ✓ — **never for floats** (NaN) |

Any identity not in this table (or its tested extension) does not
fire. In particular: no `x / x → 1` (traps at `x = 0`, and
`INT_MIN / INT_MIN = 1` is fine but `0/0` is not), no
`(x + c) - c → x` under `checked` (intermediate overflow is
observable), no `(x * c) / c → x` under any mode without range proof.

### 4.4 Reassociation with constants
`(x + c1) + c2 → x + (c1 + c2)` and `(x * c1) * c2 → x * (c1 * c2)`:
permitted for `wrapping` only. For `checked`, the intermediate
overflow set differs (e.g. `x = MAX, c1 = 1, c2 = -1`: original traps,
reassociated does not) — forbidden unless a range analysis proves the
intermediate cannot overflow, in which case the proof obligation and
its source must be recorded in the IR (debug metadata) for audit.
For `saturating`, forbidden (clamping is not associative).

### 4.5 Casts
Constant cast folds iff the value is representable in the target type,
or the cast's declared semantics define the result (truncating cast →
low bits; saturating cast → clamp; checked cast → `Overflow` result
per §6). Sign-extension vs zero-extension is determined by source
signedness, never by the constant's magnitude. `bool → int`, `char →
int` fold trivially. Int→float and float→int constant casts fold only
under §5.4 (rounding must match runtime conversion exactly; float→int
of NaN/inf/out-of-range follows the language's defined rule — Rust
saturates, C is UB, Go implementation-defined — Pirbaba must pick one
and the folder must implement *that* one).

### 4.6 Propagation boundary
Folding feeds propagation: a folded SSA value replaces uses, enabling
further folding, iterated to fixpoint. Propagation through phi nodes
only when all incoming values are the same constant. No propagation
through loads, calls, or across side-effecting instructions in this
slice. Iteration must terminate: each fold strictly reduces the count
of non-constant arithmetic nodes or is a no-op; cap iterations and
assert progress in debug builds (a fold that rewrites `x*2 → x+x →
x*2` forever is the classic failure — canonical form required: prefer
shift/multiply form, never rewrite back).

## 5. Strength reduction — design

### 5.1 Multiply by constant
- `x * 2^k` → `x << k` (wrapping; checked only with equivalent check,
  §8.2). `k` must be `< bitwidth`; `2^k` not representable ⇒ not this
  row (see §3.4).
- `x * (2^k ± 1)` → `(x << k) ± x`; general constant → shift/add/sub
  chain via canonical signed-digit decomposition, bounded length
  (suggested: ≤ 4 terms, else keep `mul` — modern multipliers are
  3-cycle; long chains lose). Cost model is target-dependent: the
  pass takes a target cost table; on targets with fast multiply,
  only power-of-two and `2^k ± 1` forms fire. **Checked mode:** a
  shift/add chain overflows at different intermediate points than the
  multiply; permitted only if the whole chain is evaluated in a wider
  type and range-checked once at the end, or if equivalence of trap
  sets is proven per constant. Default: do not strength-reduce
  `checked` multiplies except `* 2^k` with the §8.2 check.
- Negative constants: reduce on `|c|` and negate, subject to the same
  mode rules; `c = INT_MIN` has no positive counterpart — handle as
  unsigned magnitude, never negate in signed type.

### 5.2 Divide/modulo by constant — the core lowering
Division is the expensive op (20–90 cycles); replacing it with
multiply-high + shift is the single highest-value transform in this
slice. Algorithms: Granlund–Montgomery / Hacker's Delight
(`magic` number method), as used by GCC/Clang/Rust/Go. The compiler
computes, per (divisor, type), a magic multiplier `M` and shift `s`
at compile time; correctness proof obligation is on the *generator*,
verified by exhaustive test for narrow types and property test for
wide types (§10).

Cases, in dispatch order:

1. **Divisor 0** — not a lowering; §6 (diagnostic / deferred trap).
   Never emit a magic sequence for it.
2. **Divisor 1 / -1** — §4.3 identities.
3. **Power of two, unsigned**: `x / 2^k → x >> k` (logical);
   `x % 2^k → x & (2^k - 1)`.
4. **Power of two, signed**: arithmetic shift alone rounds toward
   −∞, but §3.3 requires truncation toward zero, so bias is required:
   `q = (x + ((x >> (N-1)) & (2^k - 1))) >> k` (arithmetic shifts).
   Remainder: `r = x - (q << k)`, or mask-and-correct-sign sequence.
   Omitting the bias is the textbook bug; §10 must include negative
   non-multiple dividends for every `k`.
5. **General unsigned divisor `d`**: magic multiply-high:
   `q = mulhi(M, x) >> s` (with the add-and-shift variant when `M`
   needs the extra bit — the `M ≥ 2^N` case, encoded as
   `q = ((x - mulhi(M', x)) >> 1) + mulhi(M', x)) >> (s-1)` style
   sequence; exact form per Hacker's Delight ch. 10, to be transcribed
   with citation in code, not reinvented).
6. **General signed divisor `d`**: signed magic with sign correction:
   `q = mulhi_signed(M, x)`, then `q += (x >> (N-1))`-style adjustment
   and shift by `s`; negate `q` if `d < 0` (careful: `d = INT_MIN`
   divisors — quotient is only ever `0`, `1` (for `x = INT_MIN`), or
   `-1`… derive and special-case; do not let magic generation overflow).
7. **Modulo by constant**: compute `q` as above, then
   `r = x - q * d`. The multiply-back cannot overflow: `|q*d| ≤ |x|`
   when `d ≠ 0` and not the `INT_MIN / -1` case (excluded by case 2
   handling) — this claim must be a tested invariant, and the
   multiply-back is emitted as `wrapping` internally regardless of
   source mode, with justification comment. For power-of-two signed
   modulo, the mask sequence of case 4 is preferred when cheaper.
8. **Narrow types** (`i8/u8/i16/u16`): either widen to 32-bit, apply
   the 32-bit sequence, and truncate (only if the language's promotion
   rules already widen, or equivalence is proven — sign handling
   differs), or generate native-width magic. Pick one, document it,
   test exhaustively (all 256/65536 dividends × representative
   divisors — feasible, therefore mandatory).
9. **`i128/u128`**: magic generation needs 256-bit intermediate
   arithmetic in the compiler. If the host lacks it, implement limb
   arithmetic in the generator or fall back to libcall division —
   a documented fallback, not a silent wrong answer. Runtime sequence
   may itself be a libcall for `mulhi` on 64-bit targets; cost model
   decides whether reduction still wins.

Preconditions for all magic sequences: divisor is a true constant
(§2), dividend type fixed, and the sequence's internal shifts are all
`< bitwidth` by construction. The generator must assert these and
fall back to a real divide instruction / libcall on any doubt —
**fallback is always legal; a wrong magic number never is.**

### 5.3 Other reductions
- `x % c` where `c` is power of two → §5.2 case 3/4.
- Exponentiation by small constant exponent `x^n` (if `pow` is
  primitive): multiply chain by binary exponentiation, `checked`
  mode only if each intermediate check matches the defined `pow`
  overflow semantics (which must be specified: trap iff final result
  overflows, or iff any intermediate does — these differ for
  `x = -1`-style cases and saturating).
- `x / c` with `|c| > |x|` statically known (range analysis): → `0`,
  `x % c → x`. Requires recorded range proof; not in initial scope
  unless range analysis already exists.
- Comparison against constant after masking etc.: out of scope.

### 5.4 Floating point
Fold FP constant expressions only if the compile-time evaluator is
bit-exact with the target runtime (same rounding, same subnormal
handling, no excess precision, no FMA contraction unless the source
op is FMA). If the compiler host's FP differs from target (cross-
compilation), use a soft-float evaluator (e.g. APFloat-style) or do
not fold. Strength reduction: `x * 2^k` → exponent adjustment is
**forbidden** as a naive rewrite (subnormals, overflow to inf, NaN);
`x / c → x * (1/c)` forbidden (rounding differs) unless `c` is a
power of two and the reciprocal is exact and the multiply's
overflow/underflow behaviour is proven identical — default: don't.
`x * 1.0 → x` and `x + 0.0 → x` are **not** identities under IEEE
(`-0.0 + 0.0 = +0.0`; NaN payloads; signalling NaNs) — fire only if
the language explicitly waives signed-zero/NaN-payload observability.

## 6. Traps, diagnostics, and deferred errors

### 6.1 Const-eval context
Folding a `checked` overflow, div-by-zero, or invalid shift in a
`const` item / array length / case label is a **compile-time error**
with span pointing at the operation, message naming the operation and
operand values. It is never silently wrapped, and never deferred to
runtime (the value is needed at compile time). This matches Rust
`const` evaluation and C constant-expression rules; Go likewise
rejects constant div-by-zero at compile time.

### 6.2 Runtime context
The same fold failure in ordinary code (`let y = 1/0;` with literals,
`checked` `MAX + 1` of literals) — language must choose, spec
recommends (a):
(a) **Deferred trap**: replace with an unconditional trap/panic node
    carrying the original span and reason; surrounding code still
    compiles; if the node is in dead code, it is eliminated with the
    dead code and no diagnostic is required (a warning is permitted).
    Matches Rust release behaviour for literal overflow being caught
    earlier by lint, and avoids rejecting programs with unreachable
    bad arithmetic.
(b) Compile-time error everywhere. Simpler, but rejects
    `if false { 1/0 }`-style code some users expect to compile.
Whichever is chosen, it must be uniform across overflow / div-zero /
invalid-shift, documented in the language reference, and tested.
Under no choice may the folder emit the wrapped value for a `checked`
op or emit `0`/garbage for div-by-zero.

### 6.3 Wrapping/saturating folds
Never error: wrapping folds to the modulo-2^N value, saturating to
the clamp. Div-by-zero still errors/traps in both modes (§3.3) —
wrapping arithmetic does not make `x/0` defined.

## 7. Interaction with overflow checks (the preservation contract)

1. **No check deletion without proof.** A `checked` op may become
   unchecked/wrapping only if (i) both operands constant and fold
   succeeds (check proven to pass — delete it), (ii) one operand
   constant and §4.3 row proves overflow impossible, or (iii) a
   recorded range proof covers it. "The constant is small" is not a
   proof (`x + 1` overflows at `MAX`).
2. **No check invention.** Strength reduction must not trap where the
   original would not: intermediate shifts/adds in a reduction chain
   are `wrapping` internally unless the chain is the checked form
   (§8.2); e.g. signed div-by-`2^k` bias addition `x + (2^k - 1)` for
   negative `x` cannot overflow (bias only applied via sign mask) —
   prove it or emit wrapping.
3. **Trap identity preserved.** If the original traps, the reduced
   form traps with the same panic kind/message/span attribution, at
   the same program point relative to side effects. A reduction that
   moves a trap across a side-effecting instruction is forbidden.
4. **Checked-result ops** (`checked_add -> Option`, `overflowing_add
   -> (value, bool)`): folding produces the constant pair
   (`None` / `(wrapped, true)`); reduction must compute the flag
   exactly, including for div/mod (`checked_div` by constant: flag set
   iff divisor 0 — impossible, it's constant nonzero after §6 — or
   `INT_MIN / -1`; the magic sequence plus an explicit `x == INT_MIN`
   test when `d == -1`).
5. **Debug/release parity of semantics**: if Pirbaba adopts
   Rust-style mode-by-profile, folding results must not differ between
   profiles except in trap-vs-wrap of `checked` ops; a value that
   folds to `5` in debug and `7` in release is a bug by definition.
   Test both profiles (§10).

## 8. Implementation plan (future work, ordered)

1. **Evaluator** (§4.1) as a standalone, exhaustively testable module
   with no IR dependency: `eval(op, mode, ty, a, b)`.
2. **IR annotations**: mode on every arithmetic node; span preserved
   through rewrites; optional proof-metadata slot.
3. **Folding pass**: worklist over SSA users, canonical forms (§4.6),
   §4.3 table as data (each row: pattern, mode mask, rewrite, test id).
4. **Magic-number generator** (§5.2) with internal verification:
   generated `(M, s)` is checked in debug builds by sampling edge
   dividends (`0, ±1, MIN, MAX, MIN+1, MAX-1, multiples of d ± 1`)
   before use; failure ⇒ fall back to divide, assert in debug.
5. **Strength-reduction pass** driven by target cost table; emits
   wrapping-internal sequences per §7.2; checked multiply/divide
   forms per §5.1/§7.4.
6. **Diagnostics/deferred-trap lowering** (§6) wired to spans.
7. **Cost-model tuning** against benchmarks (§11.3) — last, and only
   with measurements; default thresholds above are starting guesses.

### 8.2 Checked shift-for-multiply
`checked x * 2^k`: overflow iff `x` is outside
`[ceil(MIN / 2^k), floor(MAX / 2^k)]` (signed) / `x >> (N-k) != 0`
(unsigned, `k>0`). Emit compare-and-trap or use target overflow flag
from a real multiply if cheaper — cost model decides; correctness
table (§10) covers both.

## 9. Worked examples (illustrative, not compiled)

```
const A: i32 = 6 * 7;              // folds to 42, no code
const B: i32 = i32::MAX + 1;       // §6.1 compile error (checked const)
let y = x / 10;                    // i32: magic mulhi+shift, no idiv
let r = x % 10;                    // q via magic, r = x - q*10
let z = x / 8;                     // signed: bias + arithmetic shift
let w = u / 8;                     // unsigned: logical shift
let m = u % 8;                     // u & 7
let p = x * 9;                     // (x << 3) + x   [wrapping/fast-mul target: maybe keep mul]
let q = x + 0;                     // x, check deleted per §4.3
let s = x + 1;                     // check RETAINED (§7.1)
let t = 1 / 0;                     // §6.2 deferred trap w/ span (or error)
```

## 10. Test plan

### 10.1 Evaluator unit tests
For each op × mode × type: boundary operands
`{MIN, MIN+1, -2, -1, 0, 1, 2, MAX-1, MAX}` pairwise; assert against
an independent reference implementation (bignum-based, written
separately from the evaluator — same-author same-code reference is
not independent). Exhaustive for `i8/u8` (all 65 536 pairs per op).

### 10.2 Div/mod-by-constant correctness (highest priority)
- Exhaustive: `u8/i8/u16/i16` — every dividend × every divisor in a
  representative set including `±1, ±2, ±3, powers of two ±1, MIN,
  MAX, primes near MAX`. Compare quotient *and* remainder against
  hardware/reference division; assert `a == q*d + r`, `|r| < |d|`,
  sign-of-remainder rule.
- Property/fuzz: `i32/u32/i64/u64/i128/u128` — random + edge-biased
  dividends/divisors (≥ 10^6 cases per type in CI, more nightly),
  same assertions. Include divisor `INT_MIN`, dividend `INT_MIN`,
  negative non-multiples for every power-of-two `k`.
- Generator self-check (§8.4) must be exercised by deliberately
  corrupting a magic number in a test and asserting fallback/assert.

### 10.3 Overflow-preservation tests
For every §4.3 row and §5 reduction: inputs at the overflow boundary
assert trap/no-trap matches the unoptimized semantics, in both
debug (checked) and release (profile-default) modes. Specific
regressions: `(MAX + 1) - 1` traps checked / folds wrapping;
`x + 1` keeps its check (inspect IR: check node present);
`INT_MIN / -1` traps via every path (fold, identity, magic);
`x % -1 == 0` for `x = INT_MIN` does not trap;
shift-by-`≥N` constant follows §3.4 in fold and in generated code
(no out-of-range shift ever emitted — scan emitted IR/asm in test).

### 10.4 Diagnostics tests
Snapshot tests: const overflow, const div-by-zero, invalid const
shift — message, span, and error code stable. Deferred-trap tests:
runtime `1/0` compiles (if §6.2a), traps at runtime with correct
span/message, and is eliminated without diagnostic in dead code.

### 10.5 Differential / metamorphic tests
Random expression generator (pure integer exprs, mixed modes):
evaluate unoptimized (interpreter), folded, and strength-reduced
forms; all three agree on value or trap kind. This is the net that
catches table-row mistakes §10.1–10.3 didn't enumerate.

### 10.6 FP tests (if §5.4 enabled)
Bit-exact comparison vs target runtime for folded constants,
including subnormals, `±0`, `±inf`, NaN inputs; cross-compile host≠
target case must use soft-float or skip folding — test by forcing
the mismatch path.

## 11. Acceptance criteria

This slice is done only when **all** of the following hold, with
evidence linked (CI run / test output), not asserted:

1. Evaluator, folding pass, magic generator, and reduction pass exist
   in-tree; §10.1–10.5 suites pass in CI on at least one 64-bit and
   one 32-bit target (or documented emulation of the latter).
2. Exhaustive narrow-type div/mod (§10.2) and boundary overflow
   (§10.3) suites pass; zero known miscompiles; fallback path
   (§5.2) demonstrated by test.
3. No `checked` check is deleted except via §7.1 routes — verified by
   IR-inspection tests, not code reading.
4. §6 choice (a) or (b) is recorded in the language reference and
   matches implementation + snapshot tests.
5. Benchmarks: div/mod-by-constant and multiply-by-constant
   microbenchmarks show the reduction actually firing (asm inspection:
   no `div/idiv` for constant divisors in the benchmark) and not
   regressing vs. plain multiply on the primary target; numbers
   reported with machine/target named. A reduction that is correct
   but slower than `mul` on the primary target is disabled by cost
   model, and that decision is recorded.
6. Debug/release semantic parity (§7.5) tested.
7. Docs: language reference updated (overflow modes, §6 behaviour,
   division semantics); this file's status line changed from
   UNIMPLEMENTED only in the same commit that lands the code + tests.

## 12. Comparison criteria — C / Rust / Go

How this slice should be judged against the incumbents; Pirbaba need
not match all three where they disagree, but every divergence must be
a recorded decision, not an accident.

| Aspect | C (C17/C23) | Rust | Go | Pirbaba requirement |
|---|---|---|---|---|
| Signed overflow | UB; folder may assume none | Checked (debug) / wrapping (release), explicit `checked_/wrapping_/saturating_` ops | Always wrapping (two's complement defined) | Explicit per-op mode (§3.2); default profile behaviour recorded; never UB-by-accident |
| Unsigned overflow | Wrapping | As signed, per mode | Wrapping | As per mode |
| Const div-by-zero | Constraint/UB in constant exprs; typically diagnostic | Compile error in const; deferred panic / lint in runtime code | Compile error for constants | §6.1 error; §6.2 choice recorded |
| Runtime div-by-zero | UB (usually trap) | Panic, always checked | Panic, always | Trap/panic, always, all modes |
| `INT_MIN / -1` | UB | Panic (checked even in release) | Defined: result is `INT_MIN` itself (no panic) — **divergence to decide explicitly** | Pick Rust or Go behaviour; §10.3 tests whichever is picked; do not inherit by accident from magic sequence |
| Shift ≥ width | UB | Panic in checked mode; masked in wrapping ops | Defined (0 / sign-fill) | Pick one (§3.4); folder and codegen agree |
| Div/mod by constant lowering | Magic multiply (GCC/Clang), decades-proven | Same via LLVM | Same in gc compiler | Same algorithm family (§5.2); correctness bar = exhaustive narrow + fuzz wide, as LLVM/GCC test suites do |
| Multiply by constant | Shift/add chains per cost model | Via LLVM | Shift/add or `LEA` tricks | Cost-model gated (§5.1); asm-inspection benchmark (§11.5) |
| FP folding | Host-evaluated, excess-precision historically problematic; `FLT_EVAL_METHOD` | LLVM APFloat, bit-exact, no fast-math by default | Spec-defined, constant arithmetic is exact/arbitrary-precision then rounded | Bit-exact or don't fold (§5.4); Go-style exact const arithmetic is the aspirational bar for const context |
| Overflow-check preservation | N/A (UB licence instead) | Checks preserved unless proven dead; `overflow-checks` flag | N/A (wrapping) except div | §7 contract; IR-inspection tests (§11.3) — this is the Rust bar, and the one this slice exists to meet |

**Judgement rule:** on correctness of lowering (magic sequences,
bias for signed power-of-two, remainder sign) Pirbaba must match
all three — they agree, and disagreement means a bug. On overflow /
trap semantics they disagree with each other; Pirbaba must match
*its own recorded choice* consistently across folder, reducer, and
runtime, which is the property each incumbent actually guarantees.

## 13. Risks and open questions

1. **Mode default undecided** (§3.2) blocks §4.3/§5.1 checked rows.
   Owner: language design, before implementation starts.
2. **`INT_MIN / -1` and shift semantics** (§12) — same owner.
3. **i128 magic generation** needs 256-bit compiler arithmetic (§5.2
   case 9); scope decision: implement limbs vs libcall fallback.
4. **Cost model without target data** is guesswork; §11.5 benchmarks
   on the primary target are the only cure. Do not ship aggressive
   multiply chains unmeasured.
5. **Const-eval exactness** (Go-style arbitrary precision for
   untyped constants, if Pirbaba has untyped constants) interacts
   with §4.1 evaluator typing — if untyped constants exist, the
   evaluator needs an untyped mode; this spec assumes typed constants
   and must be revised if that changes.
6. Panic message/span fidelity through reduction (§7.3) depends on
   IR span plumbing existing; if spans are dropped earlier in the
   pipeline, that is a prerequisite slice, not something to fake here.

---

*End of spec. Status remains UNIMPLEMENTED until §11 is met with
evidence.*
