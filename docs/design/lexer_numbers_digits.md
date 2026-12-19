# 03 — Lexer: Number Literals & Digits (v2)

> **Status: SPEC / DESIGN ONLY — UNIMPLEMENTED.**
> No lexer code, parser code, type checker, code generator, or test in the
> repository implements anything in this document at the time of writing.
> The repository `~/workspace/pirba` contains only `CHARTER.md`, `README.md`,
> and empty `asm/`, `bench/`, `docs/`, `tests/` directories. Every behaviour
> below is a requirement to be built and then proven, not a claim that it
> works. Acceptance tests in §9 are *specified*, not run. Verification
> criteria in §10 are *gates to pass*, not results. Do not cite this file as
> evidence of a working feature.

Slice: integer and float literals, Bangla digits `০-৯` mixed with ASCII
digits, radix prefixes, digit separators (underscores), and overflow /
malformed-literal errors. Out of scope: identifiers, keywords, strings,
chars, comments, operators, suffix type inference beyond §7, constant
folding, and runtime arithmetic overflow (a later semantic slice; only
*literal* overflow is specified here).

Governing charter (`CHARTER.md`): (1) trilingual 1:1:1 — every diagnostic in
English, Bangla script, and Banglish, no subset; (2) fast as C, measured
vs `gcc -O2`; (3) memory-safe as Rust; (4) compile fast as Go, measured;
(5) assembly-written bootstrap seed, self-hosting endgame; (6) accurate
over volume.

---

## 1. Design goals and non-goals

Goals:

1. A number written by a Bangla-speaking beginner, an English-speaking
   programmer, and a Banglish writer are the *same token* with the *same
   value* — digit script is presentation, never semantics.
2. No silent truncation, wrapping, or rounding of an integer literal. If it
   does not fit its type, it is a compile-time error, always.
3. Float literals round exactly once, correctly (round-to-nearest-even), to
   their target IEEE-754 type — or the implementation honestly reports that
   it cannot yet do so (see §6.4).
4. Every malformed literal produces one precise, trilingual diagnostic with
   a byte span, never a panic, hang, or mis-lexed follow-on token cascade.
5. Lexing is single-pass, allocation-free per literal (value computed in
   registers / a fixed scratch), and fast enough not to be the compile-time
   bottleneck (§10).

Non-goals (explicitly deferred, must not be half-implemented silently):
arbitrary-precision integers, decimal/rational literals, complex literals,
user-defined literal suffixes, locale decimal commas, and non-Bangla /
non-ASCII digit scripts (e.g. Devanagari `०-९`, Arabic-Indic `٠-٩`) — those
are errors today (§8, E-NUM-09), with a future extension point noted in §11.

---

## 2. Digit sets and normalisation

### 2.1 Recognised digits

| Value | ASCII | Bangla | Bangla code point |
|------:|:-----:|:------:|-------------------|
| 0 | `0` U+0030 | `০` | U+09E6 |
| 1 | `1` U+0031 | `১` | U+09E7 |
| 2 | `2` U+0032 | `২` | U+09E8 |
| 3 | `3` U+0033 | `৩` | U+09E9 |
| 4 | `4` U+0034 | `৪` | U+09EA |
| 5 | `5` U+0035 | `৫` | U+09EB |
| 6 | `6` U+0036 | `৬` | U+09EC |
| 7 | `7` U+0037 | `৭` | U+09ED |
| 8 | `8` U+0038 | `৮` | U+09EE |
| 9 | `9` U+0039 | `৯` | U+09EF |

In UTF-8, each Bangla digit is 3 bytes: `E0 A7 A6` … `E0 A7 AF`
(`0xE0, 0xA7, 0xA6 + value`). The lexer operates on bytes (assembly seed);
it must recognise this exact 3-byte sequence and must not require a general
UTF-8 decoder for the number path — but it must validate enough to reject
truncated/overlong sequences rather than misread them (§8, E-NUM-09/10).

### 2.2 Mixing rule (the core decision)

**ASCII and Bangla decimal digits may be freely mixed inside one literal,
in any position, with no restriction:**

```text
১২৩        == 123
1২3        == 123
১2৩        == 123
১_২_৩      == 123
0x১F       == 31        (Bangla digit in hex, value 1)
0b১০১      == 5
১.৫        == 1.5
1e১০       == 1e10      (Bangla digits in exponent)
```

Rationale: the charter's 1:1:1 parity is about *meaning*, and a child
copying `১০০` from a textbook next to `100` from a keyboard must not hit an
error wall. Rejecting mixes (as some languages reject mixed scripts in
identifiers) would punish exactly the users Pirbaba exists for. There is
therefore **no** "mixed digit scripts" diagnostic. Tooling (formatter)
*may* offer to normalise a file to one script; the lexer must not.

Consequences that must hold:

- Value, type, and overflow behaviour depend only on digit *values*.
- Spans and columns: a Bangla digit advances the byte offset by 3 and the
  display column by 1. Diagnostics must report both correctly (§8.3).
- The source text is preserved verbatim for diagnostics; normalisation is
  internal only. Error messages quote the literal as written.

### 2.3 What is *not* a digit

- Hex letters `a-f` / `A-F` are digits only in radix 16 (§4); elsewhere they
  terminate or invalidate the literal per §5.3. There are no Bangla hex
  letters; `ক`-`চ` etc. are never digits.
- Bangla number words (`এক`, `দুই`, `শূন্য`, …) and Banglish words (`ek`,
  `dui`, `shunno`) are **not** literals in this slice. If they ever become
  keywords/builtins they belong to the keyword slice, with full 1:1:1
  parity, not here.
- Signs `+` / `-` are operators, never part of a literal token. `-১২৮` is
  unary minus applied to `128`. This matters for the `i8` minimum (§7.3).
- `.` is the decimal point only in the float forms of §6; `১.` and `.৫`
  rules are fixed there, not left to taste.

---

## 3. Token model (lexer output contract)

The lexer emits one token per literal. Proposed record (names are design,
not existing code):

```text
NumberToken {
    kind:      Int | Float,
    radix:     2 | 8 | 10 | 16,          // Int only; Float is always 10 (see §6.3)
    int_value: u128 payload + overflow flag,   // see §7.1
    float_bits: u64 (f64 bits) + exactness flag, // see §6.4
    suffix:    None | i8|i16|i32|i64|i128 | u8|u16|u32|u64|u128
               | f32 | f64,               // §7.2; suffix spelling trilingual TBD
    span:      byte_start .. byte_end,    // end exclusive, in source bytes
    raw:       source slice (borrowed, no copy),
}
```

Invariants:

- Exactly one token per literal, even on error: a malformed literal yields
  one error token spanning the maximal malformed run (§8.2), so the parser
  never sees `১২x৩` as `12`, ident `x`, `3`.
- `raw` is a borrow of the source buffer; the lexer allocates nothing.
  This is the Rust-safety story for this slice: no owned strings, no
  null, spans are bounds-checked against the buffer length before slicing.
- The token carries the *unsuffixed magnitude* plus suffix; final type
  assignment (default `i64` / `f64`, context-driven narrowing) is the type
  checker's job, but overflow against an explicit suffix is checked in the
  lexer (§7.2) because only the lexer still knows the exact digits cheaply.
  Overflow against a *contextual* type is checked where context is known,
  reusing the same diagnostic codes.

---

## 4. Integer literals

### 4.1 Grammar

```ebnf
int_literal   = decimal_int | radix_int , [ suffix ] ;
decimal_int   = digit , { digit | "_" digit } ;
radix_int     = "0" , radix_prefix , radix_digits ;
radix_prefix  = "b" | "B"            (* binary,  base 2  *)
              | "o" | "O"            (* octal,   base 8  *)
              | "x" | "X" ;          (* hex,     base 16 *)
radix_digits  = radix_digit , { radix_digit | "_" radix_digit } ;
digit         = ascii_digit | bangla_digit ;       (* value 0-9 *)
radix_digit   = digit | "a".."f" | "A".."F" ;      (* constrained by base, §4.3 *)
```

Notes and rulings:

- The leading `0` of a radix prefix may itself be Bangla: `০x১F`, `০b১০১`,
  `০o১৭` are valid and equal `0x1F`, `0b101`, `0o17`. The prefix letters
  `b/o/x` are ASCII only (no Bangla/Banglish prefix letters in this slice;
  if added later they need full 1:1:1 spellings and a grammar revision).
- **No C-style leading-zero octal.** `০১৭` / `017` is decimal seventeen,
  not octal fifteen. Octal requires `0o`. This is a deliberate break from C
  to remove a classic beginner trap; §10 requires documenting the divergence
  in the C comparison, not silently matching C.
- Leading zeros are otherwise allowed and meaningless: `০০৭` == `7`,
  `000` == `0`. No error, no warning in this slice.
- A decimal literal immediately followed by `.` or `e/E` may become a float
  (§6); followed by an identifier-start character it is an error (§5.3).

### 4.2 Underscore separators

- `_` may appear **only between two digits** of the literal (including
  between an ASCII and a Bangla digit, and between hex digits).
- Forbidden: leading `_` (that starts an identifier, not a number),
  trailing `_` (`১২_`), doubled `__` (`1__2`), `_` adjacent to the radix
  prefix (`0x_FF`, `0_xFF`), `_` adjacent to `.` or `e/E` or a sign in the
  exponent (`1_.5`, `1._5`, `1e_5`, `1e+_5`), `_` before a suffix
  (`1_i32` is an error, not `1` + suffix).
- Underscores carry no value and no grouping requirement: `১_০০_০০০`
  (lakh grouping) and `1_000_000` are both fine. The lexer must not enforce
  Western or South-Asian grouping; a formatter may suggest, never require.

### 4.3 Radix digit validity

| Radix | Allowed digit values | Example valid | Example invalid |
|-------|----------------------|---------------|-----------------|
| `0b` | 0–1 | `0b১০১` = 5 | `0b102`, `0b১২` (২ = 2) |
| `0o` | 0–7 | `০o১৭` = 15 | `0o18`, `0o১৮` (৮ = 8) |
| `0x` | 0–9, a–f, A–F | `0x১F`, `০xdead_BEEF` | `0x1G`, `0x১ক` |

An out-of-radix digit is **one** error spanning the whole literal
(E-NUM-03), not "literal ends, then junk". `0b` with no digits at all
(`0b`, `0x_`, `০b `) is E-NUM-02.

---

## 5. Lexical boundaries

### 5.1 Start of a number

A number token starts when the lexer sees an ASCII digit or a Bangla digit
byte sequence at a token boundary. A Bangla digit *inside* an identifier
(e.g. `x১`) is the identifier slice's business; this slice only guarantees
that a digit at token start begins a number and is never an identifier.

### 5.2 End of a number

The literal consumes the maximal run consistent with §§4/6, then stops
before whitespace, operators, delimiters (`()[]{},;:`, etc.), or EOF.

### 5.3 Invalid trailing characters (no silent split)

If the character immediately after the maximal valid run is an identifier
start (ASCII letter, `_`, or a Bangla letter) or a digit of another script,
the whole run including that trailing identifier-ish run is one error token
(E-NUM-04), except for a recognised suffix (§7.2) and the float `e/E`
handled in §6. Examples that must error, not split:

```text
123abc     ১২৩ক     0x1Fp     1__2 (E-NUM-05)     12_ (E-NUM-05)
```

Exception: `1..2` (range-like) and `x.৫` (field access) must not be eaten
as floats — see §6.2. When in doubt, the rule is: a `.` joins the literal
only under §6.2; otherwise the integer ends before `.`.

---

## 6. Float literals

### 6.1 Grammar

```ebnf
float_literal = decimal_digits , "." , decimal_digits , [ exponent ] , [ suffix ]
              | decimal_digits , exponent , [ suffix ]
              | decimal_digits , "." , exponent , [ suffix ] ;  (* see §6.2 ruling *)
decimal_digits = digit , { digit | "_" digit } ;
exponent       = ("e" | "E") , [ "+" | "-" ] , decimal_digits ;
```

- Digits on **both** sides of `.` are required: `১.৫` and `1.5` valid;
  `১.` and `.৫` are **not** float literals. `.৫` lexes as `.` then `৫`
  (parser will error in context); `১.` lexes as `১` then `.` — *unless*
  followed by exponent per the third production, which is **rejected**:
  `1.e5` is an error (E-NUM-06), keeping one simple rule a 10-year-old can
  state: "a dot needs digits on both sides." (Divergence from C/Rust/Go,
  which accept `1.`; documented in §10, not accidental.)
- Exponent digits may be Bangla/mixed: `১e১০`, `1.5E-৩`, `১.৫e+২`.
  The `e/E` is ASCII only. `1e` / `1e+` with no exponent digits is
  E-NUM-06, one error token, never `1` + ident `e`.
- Underscores: between digits only, in mantissa and exponent alike (§4.2).
- No `inf` / `nan` literals in this slice. If added, they are keywords
  needing English/Bangla/Banglish forms (`inf` / `অসীম` / `oshim` is an
  *illustrative* future spelling, not adopted here).

### 6.2 The dot, ranges, and method calls

- `1..2` → `1`, `..`, `2` (the lexer must look ahead: `.` followed by `.`
  does not start a fraction).
- `১.৫` → one float. `x.৫` → ident, `.`, `৫` (number starts after dot).
- `1.5.6` → float `1.5`, `.`, `6`; the parser errors. The lexer must not
  consume a second dot into the literal.

### 6.3 No hexadecimal floats

`0x1.8p1` (C99/Rust/Go hex float) is **not** supported in this slice and
must error as E-NUM-07 with a message saying hex floats are not supported,
rather than lexing as `0x1` `.` `8p1`. Adding it later requires its own
spec revision; silently mis-lexing it is the only unacceptable outcome.

### 6.4 Rounding, overflow, underflow

- Target types: `f64` (default), `f32` (suffix). Conversion must be
  correctly rounded (round-to-nearest, ties-to-even) for all inputs —
  the standard is Rust/Go behaviour, not "close enough". Implementation
  strategy is an implementation-slice decision (exact big-integer
  Eisel–Lemire / Dragonbox-style algorithm, or a proven library routine in
  the bootstrap), but the *acceptance bar* is fixed here: bit-exact vs the
  reference in §10.3. Until that bar is met, the implementation must say
  so; approximate `strtod`-style accumulation in `f64` arithmetic is a
  known-wrong shortcut and must be flagged as such if used as a stopgap.
- Overflow: a finite literal whose correctly rounded value exceeds the
  target type's max (e.g. `1e999`, `১e৯৯৯`, `3.5e38f32`) is a compile-time
  error E-NUM-08 — never silently `inf`. (Rust errors here; C warns and
  yields `inf` with `ERANGE`; Pirbaba follows Rust.)
- Underflow to zero/subnormal: correctly rounded subnormal or zero result
  is accepted without error (`1e-320`, `১e-৪০০` → `0.0` with exactness flag
  clear). No diagnostic required; a future lint may warn.
- The token records whether the value is exact; constant folding and
  `==` on literals must not assume exactness they do not have.

---

## 7. Types, suffixes, and integer overflow

### 7.1 Unsuffixed integers

- The lexer accumulates the magnitude in `u128` with checked
  multiply-add per digit: `acc = acc * radix + digit`, erroring the moment
  it would exceed `u128::MAX` (E-NUM-01). No wrap, no saturation.
- An unsuffixed literal that fits `u128` but not the type its context
  demands is a type-checker error reusing E-NUM-01 with the target type
  named. Default type when unconstrained: `i64` (design decision; a
  literal like `১৮৪৪৬৭৪৪০৭৩৭০৯৫৫১৬১৫` = `u64::MAX` then needs a suffix or a
  `u64` context — it must not silently become a float, as in some
  scripting languages).

### 7.2 Suffixes

Proposed suffix set (spelling is a design proposal, **not implemented**,
and final spelling needs the trilingual keyword slice — e.g. whether
Bangla/Banglish suffix forms exist alongside ASCII must be decided there,
with 1:1:1 parity; until then ASCII suffixes are the placeholder):

```text
i8 i16 i32 i64 i128   u8 u16 u32 u64 u128   f32 f64
```

- Suffix attaches directly, no underscore/space: `১২৮i32`, `0xFFu8`,
  `১.৫f32`. An unrecognised suffix-like tail is E-NUM-04.
- Float suffix on an integer literal (`1f64`) and integer suffix on a
  float literal (`1.5i32`) are both E-NUM-04 unless a later slice
  explicitly adopts Rust-style `1f64`. Default ruling: reject both, one
  rule, no exceptions.
- Suffixed overflow is a lexer error: `256u8`, `২৫৬u8`, `0x100u8`,
  `-129i8` (magnitude 129 > 128, see §7.3) all E-NUM-01 naming the type
  and its range.

### 7.3 Negative minima

Because `-` is an operator (§2.3), `-128i8` is minus applied to `128i8`,
and `128` alone overflows `i8`. Required handling (as in Rust): the type
checker / constant folder must special-case unary minus on a literal so
`-১২৮i8`, `-32768i16`, `-9223372036854775808i64` are valid, while bare
`128i8` in a positive context errors. The lexer supports this by reporting
magnitude + suffix without pre-judging sign; the *pair* (lexer magnitude,
checker sign handling) is what acceptance tests (§9) verify. If the
checker half is not built, `-128i8` failing is a known gap to report, not
to paper over by making `-` part of the token (which would break `a-1`
spacing rules and `1 - -2`).

### 7.4 Ranges (for diagnostics and tests)

| Type | Min | Max |
|------|-----|-----|
| `i8` | -128 | 127 |
| `i16` | -32768 | 32767 |
| `i32` | -2147483648 | 2147483647 |
| `i64` | -9223372036854775808 | 9223372036854775807 |
| `i128` | -170141183460469231731687303715884105728 | 170141183460469231731687303715884105727 |
| `u8` | 0 | 255 |
| `u16` | 0 | 65535 |
| `u32` | 0 | 4294967295 |
| `u64` | 0 | 18446744073709551615 |
| `u128` | 0 | 340282366920938463463374607431768211455 |
| `f32` | ≈ ±3.4028235e38 max finite | |
| `f64` | ≈ ±1.7976931348623157e308 max finite | |

Bangla-digit spellings of every bound above must behave identically
(e.g. `২৫৫u8` valid, `২৫৬u8` E-NUM-01); tests generate them mechanically
from the ASCII forms (§9) rather than hand-typing 39-digit strings.

---

## 8. Errors and trilingual diagnostics

### 8.1 Error catalogue

Every code has three message forms — English, Bangla script, Banglish —
selected by the user's language setting, same code, same span, same
facts. The Bangla/Banglish texts below are **drafts for native-speaker
review**, not final copy; shipping only the English form would violate
charter rule 1. Placeholders: `{lit}` literal as written, `{type}`,
`{min}`, `{max}`, `{radix}`.

| Code | Condition | English (draft) |
|------|-----------|-----------------|
| E-NUM-01 | Integer literal overflow | `integer literal {lit} does not fit in {type} ({min}..={max})` |
| E-NUM-02 | Radix prefix with no digits | `expected digits after {prefix} in {lit}` |
| E-NUM-03 | Digit out of radix | `digit {d} is not valid in base {radix} literal {lit}` |
| E-NUM-04 | Invalid suffix / trailing junk | `invalid suffix or trailing characters in number {lit}` |
| E-NUM-05 | Misplaced underscore | `underscore must be between two digits in {lit}` |
| E-NUM-06 | Malformed float (missing fraction/exponent digits) | `malformed float literal {lit}: digits required on both sides of '.' and after 'e'` |
| E-NUM-07 | Hex float attempted | `hexadecimal float literals are not supported: {lit}` |
| E-NUM-08 | Float literal overflow | `float literal {lit} is too large for {type}` |
| E-NUM-09 | Unsupported digit script | `unsupported digit character in {lit}: only ASCII 0-9 and Bangla ০-৯ are allowed` |
| E-NUM-10 | Invalid/truncated UTF-8 in/after literal | `invalid UTF-8 byte sequence near number {lit}` |

Draft Bangla / Banglish for the two most common (pattern for the rest;
all ten need all three forms before this slice can be called done):

- E-NUM-01 BN: `পূর্ণসংখ্যা {lit} {type} ধরনে ধরে না ({min}..={max})`
  E-NUM-01 Banglish: `purnoshonkha {lit} {type} dhorone dhore na ({min}..={max})`
- E-NUM-03 BN: `{radix} ভিত্তির সংখ্যায় {d} অঙ্কটি চলবে না: {lit}`
  E-NUM-03 Banglish: `{radix} vittir shonkhay {d} ongkoti cholbe na: {lit}`

### 8.2 Recovery

One literal, one diagnostic, one error token spanning the malformed run;
lexing resumes at the next token boundary. No cascade: `0b12 + ১২৩` reports
E-NUM-03 once and still lexes `+ ১২৩` correctly. The compiler must never
panic, abort, or loop on any byte sequence (§9 fuzz criterion).

### 8.3 Span and column rules

- Span = byte range of the whole literal (including prefix, underscores,
  suffix) in the source file.
- Line/column reported 1-based; column counts Unicode scalar values
  (a Bangla digit = 1 column, 3 bytes), tabs count as 1 column.
- The caret underline length equals the scalar count, so `২৫৬u8` underlines
  5 columns, not 11 bytes. A test must pin this (§9, T-DIAG-03).

---

## 9. Acceptance tests (specified, not yet run)

All tests are lexer-level unless marked `[checker]` (needs the §7.3 sign
handling) or `[e2e]` (needs parser+codegen; blocked until those exist).
Test inputs are given as exact source text; expected = token kind, value,
suffix, span, or error code. The harness must run each numeric case in
three spellings — ASCII, all-Bangla, and alternating-mixed — generated
mechanically, and assert identical value/type/error. That triple-spelling
rule is the executable form of §2.2.

### 9.1 Valid integers

| ID | Input | Expected |
|----|-------|----------|
| T-INT-01 | `0`, `০`, `000`, `০০০` | Int 0 |
| T-INT-02 | `১২৩৪৫৬৭৮৯০` | Int 1234567890 |
| T-INT-03 | `1২3৪5` | Int 12345 |
| T-INT-04 | `1_000_000`, `১০_০০_০০০` | Int 1000000 |
| T-INT-05 | `0b1010`, `০b১০১০`, `0B11` | 10, 10, 3 |
| T-INT-06 | `0o17`, `০o১৭`, `017`, `০১৭` | 15, 15, 17, 17 (no legacy octal) |
| T-INT-07 | `0xFF`, `০x১F`, `0xdead_BEEF` | 255, 31, 3735928559 |
| T-INT-08 | `255u8`, `২৫৫u8`, `0xFFu8` | 255, suffix u8 |
| T-INT-09 | `18446744073709551615u64` (+Bangla/mixed) | u64::MAX |
| T-INT-10 | `340282366920938463463374607431768211455u128` (+mixed) | u128::MAX |
| T-INT-11 | `127i8`, `১২৭i8` | 127 |
| T-INT-12 `[checker]` | `-128i8`, `-১২৮i8`, `-9223372036854775808i64` | valid minima |

### 9.2 Valid floats

| ID | Input | Expected (bit-exact) |
|----|-------|----------------------|
| T-FLT-01 | `1.5`, `১.৫`, `1.৫` | f64 1.5 |
| T-FLT-02 | `0.1`, `০.১` | f64 bits `0x3FB999999999999A` |
| T-FLT-03 | `1e10`, `১e১০`, `1.5E-৩`, `১.৫e+২` | 1e10, 1e10, 0.0015, 150.0 |
| T-FLT-04 | `1_000.000_001` (+Bangla) | 1000.000001 correctly rounded |
| T-FLT-05 | `3.4028235e38f32` | f32::MAX bits `0x7F7FFFFF` |
| T-FLT-06 | `1e-320`, `১e-৪০০` | subnormal / 0.0, no error |
| T-FLT-07 | `5e-324` | smallest f64 subnormal, bits `0x1` |
| T-FLT-08 | `2.2250738585072011e-308` | famous hard case; bits vs reference (§10.3) |

### 9.3 Errors (each: exactly one diagnostic, correct code and span)

| ID | Input | Expected |
|----|-------|----------|
| T-ERR-01 | `256u8`, `২৫৬u8`, `0x100u8`, `128i8` | E-NUM-01 |
| T-ERR-02 | `340282366920938463463374607431768211456` (u128::MAX+1, +Bangla) | E-NUM-01 |
| T-ERR-03 | `999999999999999999999999999999999999999999999` (45 digits) | E-NUM-01, no wrap/hang |
| T-ERR-04 | `0b`, `0x_`, `০b ` | E-NUM-02 |
| T-ERR-05 | `0b102`, `0b১২`, `0o18`, `0o১৮`, `0x1G` | E-NUM-03 |
| T-ERR-06 | `123abc`, `১২৩ক`, `1f64`, `1.5i32`, `12u7` | E-NUM-04 |
| T-ERR-07 | `1__2`, `12_`, `0x_FF`, `1_.5`, `1e_5`, `1_i32` | E-NUM-05 |
| T-ERR-08 | `1.e5`, `1e`, `1e+`, `১e+` | E-NUM-06 |
| T-ERR-09 | `0x1.8p1` | E-NUM-07 |
| T-ERR-10 | `1e999`, `১e৯৯৯`, `3.5e38f32`, `1.8e308` | E-NUM-08 |
| T-ERR-11 | `१२३` (Devanagari), `١٢٣` (Arabic-Indic) at token start | E-NUM-09 |
| T-ERR-12 | truncated Bangla digit bytes `E0 A7` at EOF; overlong encoding | E-NUM-10, no panic |
| T-ERR-13 | `0b12 + ১২৩` | one E-NUM-03, then `+`, Int 123 (recovery) |

### 9.4 Boundaries and diagnostics

| ID | Input | Expected |
|----|-------|----------|
| T-BND-01 | `1..2`, `১..২` | Int, `..`, Int |
| T-BND-02 | `১.` / `.৫` | Int+`.` / `.`+Int (not floats) |
| T-BND-03 | `a-১`, `1 - -2` | minus is operator; values 1, 2 |
| T-DIAG-01 | each E-NUM code × {en, bn, banglish} | same code/span, three messages present |
| T-DIAG-02 | error on line 3 after Bangla text | correct line/column (scalar columns) |
| T-DIAG-03 | `২৫৬u8` underline | 5 carets, span 11 bytes |
| T-FUZZ-01 | ≥1M random byte strings biased to digit/prefix/dot bytes | never panic/hang; always terminates; errors are E-NUM-* or other lexer errors |

### 9.5 Performance acceptance (numbers, not adjectives)

- Lexing throughput on a generated 10 MB source of mixed ASCII/Bangla
  literals: report MB/s; gate in §10.4.
- No allocation per literal: verified by allocator counter in the test
  harness (bootstrap assembly: by construction + review; self-hosted:
  by counter), not by assertion.

---

## 10. Verification criteria vs C, Rust, Go

Charter rule: fast as C, safe as Rust, compile-fast as Go — *measured*,
geomean reported, no claim without numbers. This slice contributes the
lexer rows; whole-compiler claims wait for whole-compiler benchmarks.

### 10.1 Semantic comparison (behaviour, not speed)

Build one shared corpus (the §9 cases plus generated boundary values:
every type min/max ±1, every radix, underscore placements, float hard
cases) and run equivalent literal programs through:

- **C:** `gcc -O2 -std=c17 -pedantic-errors` (also record `-std=c23` if
  binary literals `0b` are used — C17 lacks them; that divergence is
  C's, to be noted, not matched).
- **Rust:** `rustc -O` (edition pinned in the test script), literals with
  matching suffixes.
- **Go:** `go build` (version pinned), typed constants / variables —
  noting Go's untyped-constant arbitrary precision means some overflow
  cases only error on conversion; the corpus records *where* each
  language errors, Pirbaba must error at or before the latest of them
  for suffixed/typed cases and must never accept what all three reject.

Pass criteria:

1. Every value Pirbaba accepts equals the value all applicable reference
   languages compute (integers exact; floats bit-exact).
2. Every overflow/malformed case Pirbaba rejects is rejected by at least
   Rust (the safety reference), except documented Pirbaba-stricter cases:
   `1.` / `1.e5` (E-NUM-06), hex floats (E-NUM-07), float overflow to
   error instead of C's `inf`. Each stricter case needs a one-line
   rationale in the corpus file — stricter by decision, never by accident.
3. Documented divergences from C: no legacy octal (`017` = 17, §4.1),
   Bangla digits (C: invalid), mixed digits, `1.` rejected, float
   overflow is an error. From Go: no imaginary `i` suffix, no hex float.
   From Rust: `1.` and `1f64` rejected (Rust accepts both).
4. Bangla/mixed spellings have no C/Rust/Go counterpart; they verify
   against the ASCII spelling of the same literal (§9 triple-spelling),
   which in turn verifies against the references. That chain is the proof;
   do not claim direct reference parity for Bangla forms.

### 10.2 Safety criteria (Rust bar)

- No input byte sequence causes panic/abort/UB/hang (T-FUZZ-01, plus
  sanitizer build of any C/assembly-adjacent harness: ASan+UBSan clean).
- Checked arithmetic on every accumulate step; a test with
  `u128::MAX`, `u128::MAX+1`, and a 10,000-digit literal proves no wrap
  and bounded time/memory (early error exit is allowed only if the span
  still covers the whole literal — scan-then-report, §8.2).
- Spans always within buffer bounds; slicing `raw` cannot fail.

### 10.3 Float correctness criteria

- Bit-exact vs Rust `f64::from_str` / Go `strconv.ParseFloat` (both
  correctly rounded) on: §9.2 cases, all `k * 10^n` for small `k, n`
  grids, and ≥1M random decimal strings (seeded, reproducible).
  Any mismatch = slice not done, regardless of speed.
- f32 checked the same way against Rust `f32::from_str`.

### 10.4 Speed criteria (C / Go bars)

Method, fixed before measuring so results cannot be gamed afterwards:

- Same machine, same corpus, median of ≥7 runs, warm cache, report
  machine + compiler versions + exact commands alongside numbers.
- **Runtime (C bar):** programs whose hot loop is literal-heavy constant
  computation must run within 1.10× of `gcc -O2` geomean to claim
  "as fast as C" for this slice; otherwise report the actual ratio.
  (Lexer quality affects this only via correct constant values; the
  claim is mostly codegen's — do not borrow codegen credit here.)
- **Compile time (Go bar):** lexing the 10 MB corpus (§9.5) and, once a
  full compiler exists, end-to-end compile of the corpus program, each
  within 1.10× of the Go equivalent's wall time to claim parity;
  otherwise report the ratio. Bangla-digit input must not be more than
  1.25× slower to lex than the same file in ASCII — trilingual parity
  includes performance parity, measured, not assumed.
- No number, no claim: until these run, all speed statements about this
  slice are "unmeasured".

---

## 11. Open questions (need user / later-slice rulings)

1. Suffix spellings in Bangla/Banglish (e.g. `১২৮i৩২`? `128purno32`?) —
   1:1:1 demands forms exist or an explicit ruling that suffixes are
   language-neutral symbols like `0x`. Not decided here.
2. Default integer type `i64` vs inference-first (Rust-style) — §7.1
   proposes `i64`; needs confirmation before the type slice builds on it.
3. `i128`/`u128` in the bootstrap at all, given an assembly seed and
   x86-64 target (software multiword arithmetic) — keep in spec, maybe
   defer in bootstrap, but then overflow errors must say "not yet
   supported", not "overflow".
4. Future digit scripts (Devanagari, Arabic-Indic) and hex-float support:
   extension points only; each needs its own spec revision.
5. Bangla/Banglish diagnostic copy (§8.1) needs native-speaker review;
   drafts here are placeholders with correct structure, not final text.

---

## 12. Definition of done for this slice

- [ ] Lexer implements §§2–8; §9 tests exist in `tests/` and pass,
      including triple-spelling generation and T-FUZZ-01.
- [ ] §10.1 corpus run vs pinned gcc/rustc/go; divergences documented.
- [ ] §10.3 float bit-exactness run recorded with seed and count.
- [ ] §10.4 timings recorded with machine/versions/commands; ratios
      stated honestly whether or not they meet 1.10×.
- [ ] All ten E-NUM diagnostics present in English, Bangla, Banglish,
      reviewed (§11.5).
- [ ] Open questions §11.1–11.3 ruled on, or explicitly deferred with
      "not yet supported" errors where behaviour is absent.

Until every box is checked with evidence, the correct status line for
this slice is the one at the top of this file: **unimplemented**.
