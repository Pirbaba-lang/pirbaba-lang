# 21 — Primitive Types v2

> **Status: SPEC ONLY — UNIMPLEMENTED, UNVERIFIED.** The repo contains no
> compiler code for this slice (bootstrap not yet written). Nothing below is
> claimed working, measured, or tested. Every acceptance item in §9 and every
> verification row in §10 is **NOT RUN** until a compiler exists to run it
> against. This document is the contract that implementation must satisfy.

Slice scope: the 14 primitive types
`i8 i16 i32 i64 u8 u16 u32 u64 isize usize bool f32 f64 char` —
their trilingual names (charter rule 1), widths, representation, and
semantics. Out of scope, owned by other slices: operators' syntax,
literals' grammar (doc 03), ownership/borrow rules (docs 31–35), traits
(doc 25), strings/slices/arrays, FFI declarations, associated constants
(`MIN`/`MAX` naming must be trilingual when the std slice adds them).

**Cross-slice conflicts flagged for the integrator (not silently resolved):**
doc 01 §2.1 also reserves `i128`/`u128` (`পূর্ণ১২৮`/`ধন১২৮`,
`purno128`/`dhon128`), `str`, `void`, `never`. This slice defines **no**
128-bit semantics. Either a later slice adds them (with the software-arithmetic
cost on x86-64 stated) or doc 01 drops them; until then they are reserved
spellings with no type behind them, and using one must be a compile error,
never a silent alias for `i64`/`u64`.

---

## 1. Trilingual names — 1:1:1, one type, three spellings

Names follow the scheme already fixed in doc 01 §2.1 (this doc is the full
table that doc 01 points to). 14 types × 3 languages = **42 reserved
spellings**, no more, no fewer. Each row is *one* type: the three spellings
denote the identical `TypeId`, are interchangeable anywhere a type is
written, and may be mixed in one file.

| # | English | Bangla | Banglish | Gloss (teaching) |
|---|---|---|---|---|
| 1 | `i8` | `পূর্ণ৮` | `purno8` | পূর্ণ = whole number (short for পূর্ণসংখ্যা), signed |
| 2 | `i16` | `পূর্ণ১৬` | `purno16` | |
| 3 | `i32` | `পূর্ণ৩২` | `purno32` | |
| 4 | `i64` | `পূর্ণ৬৪` | `purno64` | |
| 5 | `u8` | `ধন৮` | `dhon8` | ধন = positive; here: **non-negative, zero included** |
| 6 | `u16` | `ধন১৬` | `dhon16` | |
| 7 | `u32` | `ধন৩২` | `dhon32` | |
| 8 | `u64` | `ধন৬৪` | `dhon64` | |
| 9 | `isize` | `পূর্ণমাপ` | `purnomap` | মাপ = measure/size; signed, pointer-width |
| 10 | `usize` | `ধনমাপ` | `dhonmap` | unsigned, pointer-width |
| 11 | `bool` | `বুলিয়ান` | `bulian` | transliteration of "boolean" |
| 12 | `f32` | `দশমিক৩২` | `doshomik32` | দশমিক = decimal-point number (but see §5: binary float) |
| 13 | `f64` | `দশমিক৬৪` | `doshomik64` | |
| 14 | `char` | `অক্ষর` | `okkhor` | অক্ষর = character (but see §6: one Unicode scalar) |

Bool literals are part of this slice's naming contract (doc 01 §2):
`true` = `সত্য` = `sottyo`; `false` = `মিথ্যা` = `mithya`. Six spellings,
two values.

### 1.1 Naming rules

1. **All 42 spellings are always reserved**, in every file, whatever language
   the file is mostly written in. None may be used as a variable, function,
   parameter, field, module, or user-type name, and none may be shadowed or
   redefined. (Cost accepted: `অক্ষর` cannot be an identifier. Same bargain
   as keywords.)
2. **Exactly one spelling per language.** Case variants (`I32`, `Bool`,
   `Purno32`), digit-script swaps (`পূর্ণ32`, `purno৩২`, `i৩২`), and
   near-aliases from other languages (`int`, `long`, `short`, `byte`,
   `float`, `double`, `boolean`, `size_t`) are **not** aliases. Each is a
   compile error whose diagnostic names the canonical spelling in the
   user's diagnostic language (diagnostics are trilingual per charter
   rule 1; message text belongs to the diagnostics slice, the requirement
   is recorded here).
3. **Digits are part of the spelling, in each script's own digits**
   (doc 01 §2.1): Bangla names carry Bangla digits (`৮ ১৬ ৩২ ৬৪`), English
   and Banglish names carry ASCII digits. The lexer matches these as whole
   reserved tokens (longest match), never as identifier+number.
4. **Exact codepoint sequences, NFC.** Source is UTF-8, NFC-normalised
   before keyword matching (doc 01 §3). A spelling containing ZWJ/ZWNJ
   insertions or non-NFC sequences that normalisation does not repair is
   an identifier or an error, never silently the type. Canonical roots:
   পূর্ণ = U+09AA U+09C2 U+09B0 U+09CD U+09A3;
   ধন = U+09A7 U+09A8;
   মাপ = U+09AE U+09BE U+09AA;
   দশমিক = U+09A6 U+09B6 U+09AE U+09BF U+0995;
   বুলিয়ান = U+09AC U+09C1 U+09B2 U+09BF U+09AF U+09BC U+09BE U+09A8;
   অক্ষর = U+0985 U+0995 U+09CD U+09B7 U+09B0.
   The implementation's name table (§8) is tested byte-for-byte against
   this section, so a conjunct typo in assembly data cannot drift.
5. **Literal suffixes reuse these names** (doc 03): `42i32` = `৪২পূর্ণ৩২` =
   `42purno32` — same token, same value, same type tag. No separate suffix
   vocabulary may be invented.
6. Internal/debug rendering may use the English spelling as the canonical
   `TypeId` label; that is an implementation detail and confers no priority
   in source, docs, or diagnostics.

---

## 2. Widths, ranges, representation

Bootstrap target is x86-64 (charter rule 5); pointer width is a target
parameter `P ∈ {32, 64}`, of which only `P = 64` is in bootstrap scope.
A 32-bit target is a future decision, not a silent assumption.

| Type | Bits | Bytes | Align (x86-64) | Range / values |
|---|---|---|---|---|
| `i8` | 8 | 1 | 1 | −128 … 127 |
| `i16` | 16 | 2 | 2 | −32 768 … 32 767 |
| `i32` | 32 | 4 | 4 | −2 147 483 648 … 2 147 483 647 |
| `i64` | 64 | 8 | 8 | −9 223 372 036 854 775 808 … 9 223 372 036 854 775 807 |
| `u8` | 8 | 1 | 1 | 0 … 255 |
| `u16` | 16 | 2 | 2 | 0 … 65 535 |
| `u32` | 32 | 4 | 4 | 0 … 4 294 967 295 |
| `u64` | 64 | 8 | 8 | 0 … 18 446 744 073 709 551 615 |
| `isize` | P | P/8 | P/8 | −2^(P−1) … 2^(P−1)−1 |
| `usize` | P | P/8 | P/8 | 0 … 2^P−1 |
| `bool` | 8 stored | 1 | 1 | `false`, `true` only |
| `f32` | 32 | 4 | 4 | IEEE 754 binary32 (§5) |
| `f64` | 64 | 8 | 8 | IEEE 754 binary64 (§5) |
| `char` | 32 | 4 | 4 | Unicode scalar values (§6) |

Representation (observable through FFI, `unsafe`, and byte serialisation;
in safe code it is a guarantee, not a tool):

- Integers: two's complement, exactly the stated width, no padding bits.
  Little-endian byte order on x86-64 (target property, stated per target).
- `bool`: one byte, `0x00` = false, `0x01` = true. **Any other byte is an
  invalid representation.** Safe code cannot create one; `unsafe`/FFI code
  that does has undefined behaviour (caller's obligation, as in Rust).
- `char`: the scalar value as `u32`, little-endian. Surrogate values
  (U+D800…U+DFFF) and values above U+10FFFF are invalid representations,
  same rule as `bool`.
- `f32`/`f64`: IEEE 754 bit patterns, including NaN payloads, infinities,
  subnormals, and signed zero. No x87-style excess precision anywhere.
- Register passing (internal ABI, SysV-compatible): integer/`bool`/`char`
  values travel in general-purpose registers, **canonically extended** —
  signed types sign-extended, unsigned/`bool`/`char` zero-extended — so a
  callee may trust the full 64 bits. Floats travel in XMM registers,
  `f32` in the low 32 bits. C correspondence for FFI: `i8…i64` ↔
  `int8_t…int64_t`, `u8…u64` ↔ `uint8_t…uint64_t`, `usize` ↔ `size_t`,
  `isize` ↔ `ptrdiff_t`, `bool` ↔ `_Bool`, `f32` ↔ `float`,
  `f64` ↔ `double`. **`char` is not C `char`** (it is 4 bytes, like
  Rust's); FFI code must not confuse them.
- All 14 types are trivially copyable (Copy semantics, no drop, no
  ownership move — the ownership slice builds on this), have no null
  value, and have **no implicit default**: a variable of primitive type
  must be initialised before use; the type alone never supplies a zero.
  Reading uninitialised primitive storage is impossible in safe code.

---

## 3. Integer semantics

- **Overflow traps in all build modes.** `+`, `-`, `*`, unary `-`,
  `<<`/`>>` with shift ≥ width (or negative shift), division/remainder by
  zero, and `MIN / -1` (and `MIN % -1`) are defined traps (panic/abort per
  the runtime slice), in release builds too. This is deliberately stricter
  than Rust release wrapping and than C undefined behaviour, and it is the
  price of charter rule 3 ("memory-safe as Rust") without a debug/release
  semantics split. Wrapping and saturating arithmetic exist only as
  explicitly named operations (naming belongs to the std/operators slice
  and must be trilingual); there is no overflow-checks-off flag that
  changes program meaning.
  - Compile-time constant evaluation follows the same rule: an overflowing
    constant expression is a compile error, not a runtime trap.
  - Cost honesty: trap checks are branches the optimiser must usually prove
    away. §10 measures what remains against C; if a kernel cannot get close
    to C with checks on, that is reported, not hidden by weakening this
    section.
- Division truncates toward zero; remainder takes the dividend's sign
  (Rust/C behaviour). `a == (a / b) * b + a % b` for all `b ≠ 0` except
  the trapping `MIN / -1` case.
- Bitwise `& | ^ ! << >>` operate on the two's-complement pattern of the
  stated width. Right shift of signed types is arithmetic; of unsigned,
  logical. Shifts never mask the count (contrast Go/x86 hardware): an
  out-of-range shift traps, per above.
- Negating an unsigned value with unary `-` is a type error (write
  `0 - x` in a signed type, or the explicit wrapping operation).
- Comparisons are exact and total within one type. There are **no implicit
  conversions** (§7), so `i32 < i64` and `u8 == i8` are type errors, not
  promotions. This kills C's usual-arithmetic-conversion bug class and
  keeps every width change visible in source.

## 4. `bool` semantics

- Exactly two values. No truthiness: `if 1`, `if x` for integer `x`, and
  `bool + bool` are type errors. Conditions must be `bool`.
- `&&` / `||` short-circuit; `!` negates. `false < true` ordering is
  defined (total order), equality is exact.
- `bool` converts to integers only by explicit cast (§7: false→0, true→1).
  Integers never convert to `bool` by cast; write the comparison.

## 5. Float semantics (`f32`, `f64`)

- IEEE 754 binary32/binary64, round-to-nearest-ties-to-even for every
  operation and conversion. `f32` arithmetic is performed **in binary32**,
  never silently promoted to `f64` (C's promotion rule is rejected; a
  result's rounding must be predictable from the types written).
- Values: finite numbers, ±∞, NaN, ±0, subnormals (no flush-to-zero, no
  denormals-are-zero flag tricks; if a target mode would change this, the
  runtime must clear it or the target is unsupported).
  - `f32`: max ≈ 3.4028235×10^38, min positive normal ≈ 1.17549435×10^−38,
    min positive subnormal ≈ 1.4×10^−45, 24-bit significand (incl. implicit).
  - `f64`: max ≈ 1.7976931348623157×10^308, min positive normal
    ≈ 2.2250738585072014×10^−308, min positive subnormal ≈ 4.9×10^−324,
    53-bit significand.
- Teaching warning, recorded because the Bangla name invites the mistake:
  দশমিক does **not** mean base-10 arithmetic. `0.1` is not exact in either
  type; `0.1 + 0.2 != 0.3` in `f64`. The learning material must say so in
  all three languages.
- Equality: `NaN != NaN`, `-0.0 == 0.0`. Ordering is partial: any
  comparison with NaN is false except `!=`. No total-order operator is
  defined by this slice. Floats are therefore not usable where a total
  order or exact hash is required unless a wrapper type (std slice) opts in.
- `+ - * /` are the IEEE operations. `%` is the truncating remainder
  (sign of dividend, as in Rust), **not** IEEE remainder. Division by zero
  yields ±∞/NaN per IEEE — floats never trap.
- No fast-math: the compiler must not reassociate, contract into FMA, or
  approximate reciprocal/sqrt unless the source explicitly asks (explicit
  FMA operation naming is a std-slice decision). Same source + same target
  ⇒ bit-identical float results; cross-target bit-identity is guaranteed
  for `+ - * /`, sqrt, and conversions, and explicitly **not** promised
  for transcendentals (std slice).

## 6. `char` semantics

- One **Unicode scalar value**: U+0000…U+10FFFF excluding surrogates
  U+D800…U+DFFF. Four bytes, always valid; safe code cannot construct an
  invalid `char`. Checked construction from `u32` (fallible, returns an
  optional) is a std-slice API built on this invariant.
- `char` is not a byte (contrast C), not a grapheme cluster, and not a
  Bangla syllable. Example that the learning material must show:
  `ক্ষ` is **three** `char`s (ক U+0995, ্ U+09CD, ষ U+09B7), and `অক্ষর`
  is five. Counting user-perceived letters is a grapheme-segmentation
  library job, not `char`'s.
- Ordering and equality are by scalar value. No arithmetic on `char`
  (`c + 1` is a type error; convert to `u32`, compute, checked-convert
  back). No case folding or normalisation is implied by the type.

## 7. Conversions and literals

**No implicit numeric conversions anywhere** — not widening, not
int→float, not `u8`→`usize` for indexing. Every width or kind change is an
explicit cast (`as`-style; operator spelling/trilingual form belongs to
the operators slice). Cast semantics, for every ordered pair of the 14
types (the test suite enumerates the full 14×14 matrix, §9):

| From → To | Rule |
|---|---|
| int → int, wider | exact (sign-extend signed, zero-extend unsigned) |
| int → int, narrower/equal width | modulo 2^width (truncate low bits); never traps |
| int → float | round-to-nearest-even; may lose precision, never traps |
| float → int | truncate toward zero, **saturate** at target min/max; NaN → 0 |
| `f32` → `f64` | exact |
| `f64` → `f32` | round-to-nearest-even; overflow → ±∞, underflow → subnormal/±0 |
| `bool` → int | false→0, true→1 |
| `char` → int | scalar value, then int→int rules |
| int/float → `bool`, int/float → `char`, `bool`/`char` → float | **forbidden** (compile error; use comparison / checked conversion / via int) |
| same → same | allowed, identity (lint may flag as redundant) |

Literals (grammar in doc 03; type rules here):

- Unsuffixed integer literal: type is inferred from context; if nothing
  constrains it, it defaults to **`i64`** (doc 03 §6 — deliberately not
  Rust's `i32`, so a beginner's bare `5000000000` works). Unsuffixed float
  literal defaults to `f64`. A literal that does not fit its inferred or
  suffixed type is a compile error with the type's range in the message —
  never a silent wrap or float fallback.
- Suffixed literals (`42u8`, `৪২ধন৮`, `42dhon8`) have exactly that type.
- Negative literals are unary minus applied to a positive literal, with
  the standard special case: `-128i8`, `-32768i16`,
  `-9223372036854775808i64` (and Bangla/Banglish spellings) are valid
  even though the positive magnitude alone overflows the type.

## 8. Implementation design (proposed; none of it exists yet)

1. **Single source of truth.** One table, one row per type:
   `{ prim_id, en, bn, banglish, bits, signedness, align, kind }` where
   `kind ∈ {int, float, bool, char}`. Lexer name matching, parser type
   nodes, checker identity, codegen width/extension decisions, docs, and
   generated tests all derive from this table. Adding a type = adding a
   row in all three languages at once; the build fails if any column is
   empty, duplicated, or non-NFC. This is the mechanical enforcement of
   charter rule 1 for types — parity by construction, not by review.
2. **Identity is the enum, never the string.** The checker compares
   `prim_id`; `পূর্ণ৩২` and `i32` are the same node after lexing. No later
   phase may re-derive meaning from spelling.
3. **Bootstrap form.** In the assembly seed (charter rule 5), the table
   lives in `.rodata` as length-prefixed UTF-8 entries in doc-01 ID order
   (IDs 200+); lookup is a length-bucketed linear scan (42 short entries —
   a hash table is unjustified complexity at bootstrap; revisit only with
   lexer-profile numbers). Width/sign/align pack into one byte per row.
4. **Codegen obligations** the table must drive: load width + extension
   kind (§2), store width (truncation only where a cast or a narrower
   store type demands it), overflow-check emission for §3 traps with
   range-analysis elision, `f32` ops emitted as single-precision
   instructions (`addss` family, not `addsd`), shift-count checks.
5. **Diagnostics** carry `prim_id` + the user's language, so an error
   about `ধন৮` is reported about `ধন৮`, not silently re-rendered as `u8`.

## 9. Test plan and acceptance criteria

All items are **NOT RUN** (no compiler). Acceptance = every box checked
with the named evidence attached to the implementing change; a box may
not be checked on the basis of code inspection alone.

**Names / parity**
- [ ] A1. All 42 spellings parse as types; for each of the 14 types, a
      value declared with each spelling is assignable to variables declared
      with the other two, in all 6 directions, mixed in one file.
- [ ] A2. Negative tests: each of the 42 spellings used as an identifier
      (variable, function, type name) is rejected (42×3 cases generated
      from the §8 table, not hand-listed).
- [ ] A3. Negative tests: `I32`, `Bool`, `Purno32`, `পূর্ণ32`, `purno৩২`,
      `i৩২`, `int`, `long`, `byte`, `float`, `double` rejected, diagnostic
      suggests the canonical spelling, in each of the 3 diagnostic
      languages (same error code, localised text).
- [ ] A4. Name-table bytes match §1.1(4) codepoints exactly; a deliberately
      corrupted conjunct in the table fails the build.
- [ ] A5. Suffix parity: `42i32` = `৪২পূর্ণ৩২` = `42purno32` (value and
      type), likewise one case per sized numeric type.

**Widths / semantics**
- [ ] A6. Boundary literals: min and max of each integer type accepted;
      min−1 and max+1 rejected, including the §7 negative-literal special
      cases and their Bangla/Banglish spellings.
- [ ] A7. Overflow traps: for each integer type, `max + 1`, `min - 1`,
      `max * 2`, `-min` (signed), `x / 0`, `x % 0`, `min / -1`, shift by
      width, shift by −1 — each traps at runtime in a release build, and
      is a compile error in constant context. No case wraps silently.
- [ ] A8. Cast matrix: all 14×14 ordered pairs tested — allowed pairs
      against §7 values (incl. `300 as u8 == 44`, `-1i32 as u32 ==
      4294967295`, `1e30f64 as i32 == i32 max`, `NaN as i64 == 0`,
      `true as u8 == 1`, `'অ' as u32 == 0x985`), forbidden pairs rejected.
- [ ] A9. No-implicit-conversion tests: `i32 + i64`, `u8 == i8`,
      `let x: f64 = 1i32;`, indexing with `u32` where `usize` is required —
      all type errors.
- [ ] A10. Float: `0.1f64 + 0.2f64 != 0.3f64`; `f32` arithmetic rounds in
      binary32 (a case where binary32 and binary64-then-round differ);
      NaN comparisons; `-0.0 == 0.0` but `1.0 / -0.0 == -inf`; subnormal
      results not flushed to zero; `f64 → f32` overflow gives `inf`.
- [ ] A11. `bool`: `if 1` and `if some_int` rejected; short-circuit
      evaluation proven by side-effect counter; `false < true`.
- [ ] A12. `char`: surrogate and >U+10FFFF construction rejected by the
      checked constructor; `'ক্ষ'` as a single char literal rejected;
      scalar counts for `ক্ষ` (3) and `অক্ষর` (5) verified through the
      string/char iteration API when it exists.
- [ ] A13. Layout: size/align of all 14 types match §2 (via `size_of`-style
      query or FFI struct offsets against a C program using the §2
      correspondence types); `bool` stored byte is 0/1; `'অ'` bytes are
      `85 09 00 00` little-endian.
- [ ] A14. Fuzz/property: random cast round-trips (widening is lossless;
      narrowing equals modulo), random literal spellings in the three
      languages agree, lexer fuzz over mutated type-name bytes never
      panics and never accepts a non-canonical spelling as a type.

## 10. Verification vs the three charter pillars

Method only — **no numbers exist yet, and none are claimed.** Thresholds
marked *proposed* need the user's ruling before they become gates.

| Pillar | Method (when a compiler exists) | Proposed gate | Status |
|---|---|---|---|
| Fast as C (rule 2) | Primitive kernels compiled with Pirbaba release vs `gcc -O2` C using `<stdint.h>` types: `i32` sum loop, `u64` xorshift/hash, `f64` dot product, `f32` saxpy, `u8` byte scan, `usize` bounds-checked indexing, `bool`-branch filter, `char`/`u32` scan. Same inputs, checksum output to defeat dead-code elimination, ≥30 runs, median, per-kernel ratio + geomean, machine/compiler versions recorded. Overflow-checked kernel compared against C with `__builtin_add_overflow` (the semantic peer), reported separately from the unchecked-range kernels — the cost of §3 is shown, not averaged away. | *Proposed:* geomean ratio ≤ 1.10, no kernel > 1.25 without a written waiver | NOT RUN |
| Memory-safe as Rust (rule 3) | Checklist + tests, not a benchmark: §3 traps in release (A7), invalid `bool`/`char` unconstructible in safe code (A12 + unsafe-boundary audit), no implicit conversions (A9), no uninitialised reads, cast rules differential-tested against Rust for the shared subset (saturating float→int, truncating int→int). Any `unsafe` needed to implement primitives is enumerated and justified line by line. | All of A6–A14 green; unsafe inventory reviewed | NOT RUN |
| Compile fast as Go (rule 4) | Cold and warm compile of a generated program exercising all 14 types (same line count for Pirbaba and Go), median of ≥10 runs, caches cleared for cold, no network, binary size reported as secondary data. | *Proposed:* ≤ 2× `go build` at bootstrap, ≤ 1× as the self-hosting endgame target | NOT RUN |

## 11. Open decisions for the user

1. **Overflow traps in release** (§3) vs Rust-style release wrapping.
   Spec picks traps (safety first); the C-speed cost is measured per §10
   before this is revisited.
2. **`i128`/`u128`** reserved in doc 01 but undefined here — add a slice
   or drop the reservation.
3. **Name length/ergonomics**: `পূর্ণ৩২`/`purno32` vs a shorter coined form.
   Spec keeps doc 01's scheme (short, glossable); changing it means
   changing doc 01 too, in one commit.
4. **Default integer literal `i64`** (doc 03) vs Rust's `i32` — kept as
   doc 03 decided; flagged here because it is a types-visible choice.
5. Proposed §10 thresholds (1.10 geomean vs C; 2×/1× vs Go compile time).
