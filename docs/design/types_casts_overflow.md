# 28 — Types: Casts, Overflow, Division by Zero, Shifts (v2)

Status: **SPEC / DESIGN ONLY — UNIMPLEMENTED.**
Nothing in this document exists in the compiler yet. No code, no tests, and
no benchmark numbers back any statement below. Every behaviour described is a
requirement to be built and then proven, not a claim about current Pirbaba.
Acceptance boxes are unchecked on purpose; a box is checked only when a test
or measurement named beside it has actually run and passed.

Scope of this slice, and nothing else:

1. Casts: `as` / `হিসাবে` / `hishabe`.
2. Integer overflow: trap by default, wrap only when written explicitly.
3. Division (and remainder) by zero, and the `MIN / -1` corner.
4. Shift rules: `<<`, `>>`, shift-amount validity, signed vs unsigned.

Out of scope (owned by other slices, referenced only where they touch this
one): the full type catalogue, ownership/borrowing, pointers and the spelling
of the `unsafe` keyword, panics/unwinding machinery, float arithmetic rules
beyond cast/divide edges, enums, generics, and the standard library surface
beyond the checked/wrapping/saturating operations named in §3.4.

Charter constraints this slice must satisfy (see `CHARTER.md`):

- Trilingual 1:1:1 — English, Bangla script, Banglish, no subset.
- Fast as C, memory-safe as Rust, compile-time fast as Go — each *measured*,
  never asserted (§7).

---

## 1. Design principles

1. **No undefined behaviour, ever.** Every operation in this slice either
   produces a defined value, is rejected at compile time, or traps at run
   time. There is no input for which the compiler may do anything it likes.
   This is the Rust/Go side of the charter winning over C, deliberately:
   C leaves signed overflow, out-of-range float→int casts, `MIN / -1`, and
   oversized shifts undefined, and that is exactly the bug class this slice
   exists to remove.
2. **Default is safe; danger is spelled out.** Overflow traps unless the
   programmer wrote a wrapping operation at that exact site. There is no
   global "wrap mode", no pragma, and no build-profile switch that changes
   arithmetic semantics (see §3.2). A reader can tell what an expression
   does from the expression alone.
3. **Lossy conversions are visible.** Any conversion that can lose
   information, change sign interpretation, or cross between integer and
   float requires a written cast. Only provably lossless widening is
   implicit (§2.2).
4. **Same program, three spellings.** `as`, `হিসাবে`, and `hishabe` are one
   token with three spellings. They parse identically, type-check
   identically, and generate identical code. The same holds for every
   diagnostic in §6.
5. **Checks the compiler can prove unnecessary are free.** Trapping
   semantics must not mean paying for a check on every operation forever:
   where range analysis proves an operation cannot overflow / divide by
   zero / overshift, the check is elided. Elision is an optimisation
   obligation to be measured (§7), never a licence to change semantics.

---

## 2. Casts: `as` / `হিসাবে` / `hishabe`

### 2.1 Syntax

```text
cast_expr := unary_expr ( cast_op type )*
cast_op   := "as" | "হিসাবে" | "hishabe"
```

- A cast binds tighter than every binary operator and looser than calls,
  indexing, and field access. `x as i64 + 1` is `(x as i64) + 1`.
- A cast applies to the whole preceding unary expression:
  `-x as i64` is `(-x) as i64`. (Write `-(x as i64)` if that is meant;
  the two differ when `x` is the minimum value of a signed type, because
  `-x` traps first — see §3.3.)
- Casts chain left-to-right: `x as i32 as i64` is `(x as i32) as i64`,
  and each step is checked by the rules of §2.3 independently. Chaining
  is never fused into a single direct conversion, because the intermediate
  step can trap or truncate where a direct conversion would not.
- The three spellings may be mixed in one file and even one expression;
  they are the same token. (Style linters may complain; semantics may not.)

The same program in the three spellings — these three lines must compile to
identical code:

```pirbaba
let a: i64 = x as i64;
let a: i64 = x হিসাবে i64;
let a: i64 = x hishabe i64;
```

### 2.2 Implicit conversions (no cast needed)

Only lossless widening is implicit, and only within one family:

| From | Implicitly to | Why it is safe |
|---|---|---|
| `i8` | `i16`, `i32`, `i64`, `isize` (if wider) | sign-extension, value preserved |
| `i16` | `i32`, `i64`, `isize` (if wider) | value preserved |
| `i32` | `i64`, `isize` (if wider) | value preserved |
| `u8` | `u16`, `u32`, `u64`, `usize`, and `i16`/`i32`/`i64` | zero-extension, value preserved |
| `u16` | `u32`, `u64`, `usize`, and `i32`/`i64` | value preserved |
| `u32` | `u64`, `usize`, and `i64` | value preserved |
| `f32` | `f64` | every `f32` is exactly an `f64` |

Everything else needs a written cast, including: narrowing (`i64` → `i32`),
same-width sign change (`i32` → `u32`), `u64` → `i64`, `i64` → `f64`
(precision can be lost), `f64` → `f32`, any int ↔ float, and any
bool ↔ int. There are no implicit conversions in binary operators either:
`i32_value + i64_value` is a compile error naming the mismatch, not a
silent promotion (contrast C's usual arithmetic conversions, which are a
classic source of sign bugs; Go and Rust both refuse here, and so does
Pirbaba).

### 2.3 Cast semantics

Integer → integer:

| Case | Result |
|---|---|
| Widening, same signedness | value preserved (sign- or zero-extended) |
| Widening, unsigned → larger signed | value preserved |
| Widening, signed → larger unsigned | value preserved if ≥ 0; **traps if negative** |
| Same width, sign change | bit pattern preserved, value reinterpreted — **never traps** (`-1i32 as u32 == 4294967295`) |
| Narrowing | **traps** if the value does not fit the target type; otherwise value preserved |

The narrowing rule is the sharpest deliberate difference from Rust and Go,
where `as` truncates silently, and from C, where the result is
implementation-defined. In Pirbaba, `300 as u8` traps; it does not quietly
become `44`. Truncation is available, but only when spelled as truncation
(§2.4), so a reader never has to guess whether bits were meant to be
dropped. Same-width sign change is exempt because no bits are dropped and
the operation is exactly "reinterpret these bits", which systems code
needs constantly; it is total and defined for every input.

Integer → float: rounds to nearest, ties to even (IEEE 754 default).
Precision may be lost (`i64` values above 2^53 in `f64`); that loss is why
the cast must be written. The result is always finite: no integer type is
wide enough to overflow even `f32`'s exponent range.

Float → integer: truncates toward zero (`3.9 as i32 == 3`,
`-3.9 as i32 == -3`). **Traps** if the value is NaN, infinite, or out of
the target type's range. (C: undefined behaviour. Rust `as`: saturates.
Go: implementation-defined. Pirbaba: trap, consistent with §3 — a value
that does not fit is an error the programmer hears about, and §2.4 gives
the saturating spelling for when clamping is intended.)

Float → float: `f32` → `f64` exact. `f64` → `f32` rounds to nearest, ties
to even, and **traps** if a finite input would overflow to infinity;
an infinite or NaN input passes through as infinity/NaN. (Float
*arithmetic* overflow producing infinity is a separate, IEEE-normal
matter owned by the float slice; a *cast* silently manufacturing an
infinity from a finite number is treated as a range error, like narrowing.)

Bool: `bool as u8` (and wider integer types) is allowed, yielding `0`/`1`.
Integer → `bool` by cast is a **compile error**; write `x != 0`. There is
no truthiness of numbers in Pirbaba.

Char / string / aggregate types: no `as` casts in this slice. Converting
between `char` and integer code points, if offered, is specified by the
text slice, not improvised here.

Pointers/references: no safe `as` casts between pointer types, and no
integer ↔ pointer casts in safe code at all. Those, if they exist, live
behind the explicit `unsafe` mechanism owned by the safety slice; this
slice only fixes the rule that safe code cannot spell them.

### 2.4 Explicit lossy alternatives

Where loss is intended, it is named:

| Operation | Meaning |
|---|---|
| `x.truncating_as::<u8>()` *(spelling TBD with generics slice)* | integer narrowing by dropping high bits, modulo 2^width; never traps |
| `x.saturating_as::<i32>()` | float→int or int→int clamped to target range; NaN → 0 |
| `x.checked_as::<u8>()` | returns an option: the value if it fits, none otherwise |

These names are placeholders for the *semantics*; their final surface
syntax (method vs builtin function) is decided with the generics/methods
slice and must then be given Bangla-script and Banglish spellings 1:1:1
before it ships. What is fixed here: all three behaviours exist, none of
them is what plain `as` does, and none is reachable by accident.

### 2.5 Constant casts

A cast of a compile-time constant is evaluated at compile time, and a
constant cast that would trap (out-of-range narrowing, negative →
wider-unsigned, out-of-range float→int) is a **compile error**, not a
run-time trap and never a silent truncation. `let x: u8 = 300 as u8;`
does not compile. The same applies to constant overflow, constant
division by zero, and constant overshift (§§3–5).

---

## 3. Integer overflow

### 3.1 Default: trap

For `+`, `-`, `*`, unary `-`, and the arithmetic corners of `/` and `%`
(§4), if the mathematical result is not representable in the result type,
the program **traps**: execution stops at that operation with a diagnostic
(§6). It does not wrap, does not saturate, does not continue with a
garbage value, and is never undefined behaviour the optimiser may exploit
(e.g. assuming `x + 1 > x` to delete a later check is forbidden unless
proven for the actual value range).

This applies identically in every build profile. There is no
"release mode wraps" (contrast Rust's default `overflow-checks = off` in
release, where overflow wraps silently unless configured otherwise, and
contrast C, where signed overflow is UB and unsigned overflow wraps).
Debug and release builds of the same Pirbaba program have the same
arithmetic semantics; they may differ only in speed and diagnostic detail.

### 3.2 Wrap only when written

Wrapping arithmetic is available per-operation, never per-file or
per-build:

| Spelling | Meaning |
|---|---|
| `a +% b`, `a -% b`, `a *% b` | wrapping add/subtract/multiply, modulo 2^width |
| `a.wrapping_add(b)` etc. | method form of the same, for all ops incl. `wrapping_neg`, `wrapping_div`, `wrapping_rem`, `wrapping_shl`, `wrapping_shr` |
| `a.checked_add(b)` etc. | option result: none on overflow (and on div-by-zero / overshift for div/rem/shift forms) |
| `a.saturating_add(b)` etc. | clamped to the type's min/max on overflow |
| `a.overflowing_add(b)` etc. | pair `(wrapped_value, did_overflow: bool)` |

Rules:

- `+%`/`-%`/`*%` exist because hashing, checksums, cryptography, and
  ring-buffer arithmetic wrap *by design* and should read cleanly; the
  `%` in the operator is the visible "modulo 2^width" marker. Their
  Bangla-script and Banglish forms are the same symbols (operators are
  language-neutral), but every diagnostic and doc mention of them is
  trilingual (§6).
- Method names above are English placeholders; each needs its
  Bangla-script and Banglish 1:1:1 spelling fixed before shipping, per
  the charter. Until those spellings exist, the feature does not ship —
  an English-only wrapping API would violate the charter even if the
  code worked.
- Wrapping forms never trap for overflow. `wrapping_div`/`wrapping_rem`
  still trap on a zero divisor (§4) — there is no wrapped value to
  return, exactly as in Rust.
- Mixing is explicit: `a +% b + c` wraps the first addition and traps on
  the second. Precedence of `+%` etc. matches `+` etc.

### 3.3 Unary minus and absolute value

`-x` traps when `x` is the minimum value of a signed type (`-i32::MIN`
has no representation). `x.abs()` likewise traps on `MIN`;
`x.wrapping_abs()` returns `MIN` itself, `x.checked_abs()` returns none,
`x.saturating_abs()` returns `MAX`. Unary minus on an unsigned value is a
compile error (write `0 -% x` or `x.wrapping_neg()` if modulo negation
is truly meant).

### 3.4 What "trap" means

A trap is a deterministic, immediate stop of the current computation with
a trilingual diagnostic carrying: the operation, the source location, and
the operand values. It is not a catchable exception in this slice's
design, and it must never be implemented as a bare hardware fault with no
message (e.g. letting x86 `idiv` raise `#DE` and dying as an anonymous
SIGFPE is non-conforming; the compiler emits explicit checks, §8). Whether
traps unwind the stack, abort the process, or can be caught at a boundary
is owned by the error-handling slice; this slice fixes only that the
program does not continue past the faulting operation with a wrong value,
and that the exit is diagnosable. A suggested process exit code for an
uncaught trap is 101 (matching Rust's panic convention); final value is
set by the runtime slice, but it must be non-zero and documented.

---

## 4. Division and remainder

Integer `/` truncates toward zero; `%` takes the sign of the dividend, so
`a == (a / b) * b + a % b` holds whenever both are defined:

```text
 7 /  2 ==  3    7 %  2 ==  1
-7 /  2 == -3   -7 %  2 == -1
 7 / -2 == -3    7 % -2 ==  1
```

(This matches C99, Rust, and Go; floor-division, if offered, is a named
library operation, not `/`.)

Trapping cases — all of them, in all build profiles, with no wrapping
escape except where stated:

| Case | `/` | `%` | Explicit alternatives |
|---|---|---|---|
| Divisor is zero | **trap** | **trap** | `checked_div`/`checked_rem` → none. `wrapping_*` also traps. Saturating forms trap too: there is no sane clamp for `x / 0`. |
| `MIN / -1` (signed) | **trap** (result `MAX + 1` unrepresentable) | **trap** (same corner; the quotient overflows even though the remainder would be 0) | `wrapping_div` → `MIN`; `wrapping_rem` → `0`; `checked_*` → none; `saturating_div` → `MAX` |
| Constant `x / 0`, `x % 0`, `MIN / -1` | compile error | compile error | — |

Float division by zero does **not** trap: it follows IEEE 754
(`1.0 / 0.0 == +inf`, `-1.0 / 0.0 == -inf`, `0.0 / 0.0 == NaN`), as in C,
Rust, and Go. The integer/float asymmetry is intentional and must be
taught explicitly in the learning material: integers trap because there
is no integer infinity to return; floats have one.

---

## 5. Shifts

Operators `<<` (left) and `>>` (right). The left operand determines the
result type; the right operand (the shift amount) may be any integer type.

### 5.1 Shift amount validity

- The amount must satisfy `0 <= amount < bit_width(left_type)`.
  An amount outside that range **traps** at run time; a constant amount
  outside that range is a **compile error**. A negative amount traps
  (it is not "shift the other way").
- This rejects both C (undefined behaviour for overshift/negative) and
  the raw x86 behaviour (hardware masks the count modulo 64), which must
  never leak through: `1i64 << 64` traps, it does not quietly become
  `1i64 << 0`. The compiler emits an explicit amount check unless it can
  prove the amount in range (§8).
- `wrapping_shl`/`wrapping_shr` mask the amount modulo the bit width
  instead of trapping (Rust's semantics), for code that wants hardware
  behaviour spelled out. `checked_shl`/`checked_shr` return none for an
  out-of-range amount.

### 5.2 Left shift

`<<` is a **bit operation, not checked multiplication**: bits shifted out
of the top are discarded, and the result is the remaining bit pattern
reinterpreted in the left type. It never traps for value overflow — only
for an invalid amount (§5.1).

```text
0xFFu8 << 1   == 0xFEu8        (top bit discarded, defined)
1u8 << 7      == 128u8
1i8 << 7      == -128i8        (bit pattern 0x80, reinterpreted)
-1i8 << 1     == -2i8
```

Rationale: shifting is how programmers manipulate bit patterns (masks,
flags, hashing, encoding); making it trap on discarded bits would force
wrapping spellings through exactly the code that is already thinking in
bits, while buying little safety, because the discard is the visible
point of the operation. Programmers who mean arithmetic multiplication
by a power of two and want the trap write `x * (1 << n)` or
`x.checked_mul(...)`. This matches Rust and Go; it differs from C, where
left-shifting a negative value or into/past the sign bit is undefined
behaviour — in Pirbaba all of it is defined by the bit-pattern rule above.

### 5.3 Right shift

- Unsigned left operand: logical shift, zeros enter from the top.
- Signed left operand: arithmetic shift, the sign bit is replicated, so
  `-8i32 >> 2 == -2` and `-1i32 >> 31 == -1`. For negative odd numbers
  this rounds toward negative infinity (`-7 >> 1 == -4`), unlike `/`
  which truncates toward zero (`-7 / 2 == -3`); the difference must be
  documented wherever shifts are taught.

### 5.4 Precedence

`<<` and `>>` bind tighter than comparisons and looser than `+`/`-`
(the Rust/Go choice), so `1 << 2 + 1` is `1 << (2 + 1) == 8`, not C's
surprising `(1 << 2) + 1`. This is a deliberate break from C precedence
and must be called out in migration-facing docs.

---

## 6. Diagnostics (trilingual, 1:1:1)

Every compile error and trap in this slice has a stable code and three
message spellings of equal quality — a Bangla or Banglish message that is
a stub, a transliteration of the English error *code*, or missing is a
charter violation and blocks the slice. The compiler emits the spelling
matching the source file's language mode; the code is always shown so
messages can be searched across languages.

Draft table (wording to be reviewed by a native speaker before shipping;
codes are the stable part):

| Code | English | Bangla | Banglish |
|---|---|---|---|
| `E0281` | integer overflow: result does not fit in `{type}` | পূর্ণসংখ্যার ওভারফ্লো: ফলাফল `{type}`-এ ধরে না | purnosongkhar overflow: folafol `{type}`-e dhore na |
| `E0282` | division by zero | শূন্য দিয়ে ভাগ করা যায় না | shunno diye bhag kora jay na |
| `E0283` | remainder by zero | শূন্য দিয়ে ভাগশেষ বের করা যায় না | shunno diye bhagshesh ber kora jay na |
| `E0284` | shift amount `{n}` is out of range for `{type}` | শিফটের পরিমাণ `{n}` `{type}`-এর সীমার বাইরে | shifter poriman `{n}` `{type}`-er shimar baire |
| `E0285` | cast loses information: `{value}` does not fit in `{type}`; use a truncating/saturating/checked cast if intended | কাস্টে তথ্য হারায়: `{value}` `{type}`-এ ধরে না; ইচ্ছা করে হলে truncating/saturating/checked কাস্ট ব্যবহার করুন | caste tottho haray: `{value}` `{type}`-e dhore na; iccha kore hole truncating/saturating/checked cast bebohar korun |
| `E0286` | cannot cast `{from}` to `{to}` | `{from}` থেকে `{to}`-তে কাস্ট করা যায় না | `{from}` theke `{to}`-te cast kora jay na |
| `E0287` | mismatched integer types `{a}` and `{b}`: cast explicitly with `as` / `হিসাবে` / `hishabe` | পূর্ণসংখ্যার ধরন মেলে না `{a}` ও `{b}`: `as` / `হিসাবে` / `hishabe` দিয়ে স্পষ্ট করে কাস্ট করুন | purnosongkhar dhoron mele na `{a}` o `{b}`: `as` / `হিসাবে` / `hishabe` diye sposhto kore cast korun |

Each diagnostic also states the fix where one exists (wrapping operator,
checked form, wider type), in the same language as the message. A trap
message additionally prints the operand values and `file:line:column`.

---

## 7. Acceptance criteria — vs C, Rust, Go

No criterion below is met today. Each names how it will be measured;
"fast as C" style claims are forbidden in docs and release notes until
the corresponding numbers exist and are published with the method.

### 7.1 Correctness (must all pass before the slice is called done)

- [ ] Exhaustive small-type tests: every `i8`/`u8` value cast to/from
      every other integer type; every `i8`/`u8` pair for `+ - * / % << >>`
      in default, wrapping, checked, and saturating forms, checked
      against a reference model computed in arbitrary precision.
- [ ] Boundary tests for `i16/i32/i64/isize/u16/u32/u64/usize`: `MIN`,
      `MIN+1`, `-1`, `0`, `1`, `MAX-1`, `MAX` through every operation and
      cast in §§2–5, including `MIN / -1`, `-MIN`, `MIN.abs()`,
      shift amounts `0`, `width-1`, `width`, `-1`.
- [ ] Float-cast edges: `NaN`, `+inf`, `-inf`, largest in-range,
      smallest out-of-range, `-0.9`, `0.9`, for `f32`/`f64` → each
      integer type; `f64` → `f32` overflow-to-infinity trap.
- [ ] Constant evaluation parity: every trapping case above, written
      with constants, is a compile error with the §6 code — never a
      run-time trap, never a silent wrap/truncate.
- [ ] Profile parity: the full test suite passes identically in debug
      and release profiles (same values, same traps).
- [ ] Optimiser honesty: tests where a trap is in code the optimiser
      would love to delete or reorder (dead-looking overflow, overflow
      feeding a comparison) still trap. No check is elided without a
      range proof; elision bugs are correctness bugs.
- [ ] Trilingual equivalence: the test corpus compiled in English,
      Bangla-script, and Banglish spellings produces identical
      behaviour and identical diagnostic codes; diagnostics snapshot-
      tested in all three languages.

### 7.2 Performance vs C (gcc -O2)

Benchmarks (same algorithm, same input, results verified equal):
overflow-checked add/multiply loop over arrays; division/modulo-heavy
loop; shift-and-mask hashing loop; cast-heavy widening/narrowing loop;
explicit wrapping-arithmetic loop (the `+%` path).

- [ ] Wrapping path (`+%` etc.) within 5% of equivalent C unsigned
      arithmetic at `gcc -O2` (geomean of the suite) — this is the
      "no excuse" path: the programmer opted out of checks, so Pirbaba
      must not add cost C does not have.
- [ ] Default checked path within 15% of C `gcc -O2` geomean on the
      suite, *or* the gap is published with the specific checks that
      could not be elided and why. (C pays nothing because signed
      overflow is UB; the honest comparison also reports C compiled
      with `-ftrapv`/`-fsanitize=undefined` as the like-for-like
      "checked C" line.)
- [ ] Check-elision evidence: at least the loop-counter and
      bounded-index patterns in the suite compile to check-free inner
      loops, shown by disassembly or IR dump in the report — not merely
      inferred from timing.

### 7.3 Safety vs Rust

- [ ] Semantics table (§§2–5) reviewed line-by-line against Rust:
      every place Pirbaba traps where Rust wraps/truncates/saturates
      (narrowing `as`, float→int `as`, release-mode overflow) is a
      listed, intentional difference with a named explicit alternative;
      every place Rust traps (div-by-zero, `MIN / -1`, overshift in
      checked mode) Pirbaba traps too. No accidental gaps.
- [ ] Equivalent Rust programs (with `overflow-checks = on`) and
      Pirbaba programs agree on values/traps across the §7.1 corpus.
- [ ] Runtime within 10% of `rustc -O` with overflow checks on,
      geomean of the §7.2 suite; the checks-off Rust number is reported
      alongside for honesty, not used as the target.

### 7.4 Compile time vs Go

- [ ] Cold compile of the benchmark suite and of a fixed mid-size
      program (to be named when it exists) within 2× of `go build`
      wall time on the same machine, same run, reported with machine
      specs. Cast/overflow checking must be shown not to dominate:
      profile breakdown included if the 2× line is missed.
- [ ] Incremental/no-op rebuild time reported separately; no claim
      made from cold numbers alone.

### 7.5 Reporting rule

Every number above is published with: compiler versions and flags for
all four languages, machine, input sizes, repetitions, and geomean
method. A missing number is reported as missing. Until then, the only
honest sentence is: **casts, overflow, division-by-zero, and shift
semantics are specified here and not yet implemented or measured.**

---

## 8. Implementation notes (design, not code)

- **IR:** checked operations lower to explicit checked intrinsics
  (add/sub/mul with overflow flag, div/rem with pre-checks, shift with
  amount check, narrowing cast with range check) so later passes see the
  trap edge and cannot optimise across it unsoundly. Wrapping forms
  lower to plain two's-complement ops. Range analysis may replace a
  checked intrinsic with the plain op only with a proof recorded in
  debug output (so elision is auditable, §7.2).
- **x86-64 codegen:** `add`/`sub`/`imul` + `jo` to the trap stub;
  division pre-checks divisor ≠ 0 and not (`MIN`, `-1`) before `idiv`
  (never relying on `#DE`); shifts pre-check the amount before
  `shl`/`shr`/`sar` (never relying on hardware count masking);
  float→int checks NaN/range before `cvttsd2si`-family conversion
  (whose indefinite-value result must never leak as a silent value).
- **Trap stub:** one shared stub per diagnostic code, receiving source
  location and operands; keeps checked code small and compile fast.
- **Constant folding** uses arbitrary-precision or checked host
  arithmetic and reports §6 compile errors; the folder must never use
  the host language's wrapping arithmetic to decide a Pirbaba result.
- **Bootstrap honesty:** the assembly bootstrap seed needs only the
  subset of this spec its own source uses, but it must not implement a
  *different* semantics for that subset. Any bootstrap shortcut (e.g.
  checks omitted in seed-compiled code) is listed in the bootstrap
  notes as a known deviation with a removal condition, not silently
  normalised.

## 9. Open questions for the user

1. Narrowing `as` trapping (§2.3) vs Rust-style silent truncation — this
   spec chooses trap-plus-explicit-truncating-form. Confirm, or rule
   otherwise before implementation, because it affects every cast site.
2. `+%`/`-%`/`*%` operator spellings (§3.2) vs method-only wrapping.
3. Bangla/Banglish spellings for the checked/wrapping/saturating/
   truncating operation names, and native-speaker review of the §6
   diagnostic wording.
4. Trap behaviour at process level (abort vs unwind vs catchable) —
   owned by the error-handling slice, but this slice's tests need the
   answer to assert exit behaviour.
5. Whether `isize`/`usize` exist as distinct types or aliases — affects
   the §2.2 widening table's "(if wider)" rows on 64-bit targets.
