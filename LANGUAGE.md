# Pirbaba language specification (freeze draft)

Status: **DRAFT for freeze** (audited, 2026-12-18). This
document describes the language as implemented by both compilers
(stage0 assembly seed and stage1 self-hosted) at v0.13.1
(movq literal-to-slot store fix, R1-R22 ripgrep dogfood fixes incl. std env/process/unicode/dl, &&/||, 16384-fn cap; P9 large-frame miscompile fix; registry sparse index/search/info, install UX, macro hygiene, iterator chaining, std JSON+HTTP+WebSocket, speed slice), verified by `tests/run.sh`, the fuzz gate (`tests/fuzz.sh`) and
the conformance gate (`tests/conformance.sh`). 1.0 gate ledger:
`GATE_1_0.md` (verdict NOT_READY until owner ratification). It becomes normative
when the project owner ratifies it; until then, where this document and
the test suite disagree, the test suite is the evidence and this
document is the bug. Stability rules for changing it: `STABILITY.md`.

Design charter (non-negotiable): English = Bangla script = Banglish
**1:1:1** for every keyword, type, builtin, diagnostic and CLI command;
fast as C (measured, `BENCH.md`); memory-safe as Rust (ownership/borrow,
no null, bounds-checked, explicit `unsafe`); compile time fast as Go
(measured); assembly-written bootstrap seed, self-hosting endgame.

## 1. Source text

- Files use extension `.prr`, UTF-8. Identifiers may be ASCII or Bangla
 (any codepoint >= 128 is an identifier character; `A-Za-z0-9_` ASCII).
- Integer literals are decimal digits, ASCII (`42`), Bangla (`৪২`), or
 mixed (`4২`). Range: `0 ..= 9223372036854775807` (i64 max), extended
 to `18446744073709551615` (u64 max) in a `u64`/`usize`-typed position
 (let/assignment/argument/return/field/element with that expected
 type, e.g. `let n: u64 = 18446744073709551615;`). A literal outside
 the range for its position is a compile error in all three
 languages. Write i64 min as `0 - 9223372036854775807 - 1`.
- Radix literals (LC19): `0x`/`0X` hex, `0b`/`0B` binary,
 `0o`/`0O` octal, with `_` separators after the first digit
 (`0xDEAD_BEEF`); the Bangla zero prefix and Bangla digits
 work too (`০x২A` = 42). The value is taken modulo 2^64:
 `0x8000000000000000` is the i64::MIN bit pattern and
 `0xFFFFFFFFFFFFFFFF` in a `u64`/`usize` position is u64 max;
 more than 64 bits, or a digit outside the radix, is a
 compile error. Radix literals work in `const` values too.
 Decimal `_` separators are not supported.
- String literals `"..."` with escapes `\n \t \r \0 \\ \" \' \e`
 (ESC, byte 27), `\xHH` (one byte) and `\u{...}` (UTF-8 encoded scalar);
 unknown/invalid escapes are a compile error; type `&str`
 (fat pointer ptr+len, byte length via `.len()`).
- Comments: `//` line and `/* ... */` block.
- Every keyword has three spellings, freely mixable in one file:

| English | Banglish | Bangla | | English | Banglish | Bangla |
|---|---|---|---|---|---|---|
| fn | kaj | কাজ | | struct | kathamo | কাঠামো |
| let | dhoro | ধরো | | enum | talika | তালিকা |
| return | ferot | ফেরত | | match | milao | মেলাও |
| if | jodi | যদি | | trait | gun | গুণ |
| else | nahole | নাহলে | | impl | bastobayon | বাস্তবায়ন |
| while | jotokkhon | যতক্ষণ | | for | jonno | জন্য |
| true | sotto | সত্য | | self | ami | আমি |
| false | mittha | মিথ্যা | | Self | nije | নিজে |
| mut | bodlano | বদলানো | | unsafe | onirapod | অনিরাপদ |
| main | mul | মূল | | defer | sheshe_koro | শেষে_করো |
| i64 | songkhya | সংখ্যা | | mod | module | মডিউল |
| f64 | doshomik64 | দশমিক৬৪ | | | | |
| bool | bul | বুল | | use | byabohar | ব্যবহার |
| priv | gopon | গোপন | | type | prokar | প্রকার |
| priv_pkg | package_gopon | প্যাকেজ_গোপন | | | | |
| const | sthir | স্থির | | | | |
| str | lekha | লেখা | | inline | shorashori | সরাসরি |
| Option | bikolpo | বিকল্প | | dyn | choloman | চলমান |
| Some | kichu | কিছু | | decl | ghoshona | ঘোষণা |
| None | nei | নেই | | len | doirgho | দৈর্ঘ্য |
| Result | folafol | ফলাফল | | break | thamo | থামো |
| Ok | thik | ঠিক | | async | ekshathe | একসাথে |
| Err | bhul | ভুল | | await | opekkha | অপেক্ষা |
| Future | Bhabishyat | ভবিষ্যৎ | | Task | KajDol | কাজদল |
| block_on | chaliye_dao | চালিয়ে_দাও | | spawn_task | dol_chalu | দল_চালু |
| ready_task | prostut | প্রস্তুত | | sleep_task | ghumo | ঘুমো |
| yield_task | chharo | ছাড়ো | | continue | choluk | চলুক |
| cancel_task | kaj_batil | কাজ_বাতিল | | select2 | bachai2 | বাছাই২ |
| select3 | bachai3 | বাছাই৩ | | select4 | bachai4 | বাছাই৪ |
| pub | prokashyo | প্রকাশ্য | | macro | makro | ম্যাক্রো |
| macro_rules | makro_niom | ম্যাক্রো_নিয়ম | | derive | udbhuto | উদ্ভূত |
| Clone | Klon | ক্লোন | | PartialEq | AngshikSoman | আংশিকসমান |
| Debug | Dibag | ডিবাগ | | cfg | shorto | শর্ত |
| as | hisebe | হিসেবে | | allow | anumoti | অনুমতি |
| not | na | না | | all | shob | সব |
| any | jekono | যেকোনো | | target_os | lokkho_os | লক্ষ্য_ওএস |
| target_arch | lokkho_sthapotto | লক্ষ্য_স্থাপত্য | | target_family | lokkho_poribar | লক্ষ্য_পরিবার |
| debug_assertions | truti_jachai | ত্রুটি_যাচাই | | test | porikkha | পরীক্ষা |
| feature | baisishtya | বৈশিষ্ট্য | | | | |
| panic | panik | প্যানিক | | catch_unwind | panik_dhoro | প্যানিক_ধরো |
| move | sorano | সরানো | | | | |

### Reserved vs contextual words (R23)

Most keywords above are **hard-reserved**: using one as a variable,
parameter, field, function or type name is a located trilingual
compile error naming the word (`let let: i64 = 1;` never compiles).
Hard-reserved includes `let`/`dhoro`/`ধরো`, `return`/`ferot`/`ফেরত`,
`if`/`else`/`while`/`match`/`struct`/`impl`/`for`/`unsafe`/`const`/
`static`/`pub`/`priv`/`priv_pkg`/`async`/`break`/`continue`/`true`/`false`,
the scalar type names (`i64`/`bool`/`f64`/`f32`/`char` and spellings),
`Option`/`Result`/`Future`/`Task`, `Self`/`self`, `len`/`doirgho`/
`দৈর্ঘ্য` as a field name, and the async/panic builtins
(`block_on`, `spawn_task`, `panic`, `catch_unwind`, `select2/3/4`
and spellings).

These words are **contextual** — keyword meaning only where the
grammar expects it, ordinary identifiers everywhere else, in all
three spellings: `fn`/`kaj`/`কাজ`, `enum`/`talika`/`তালিকা`,
`trait`/`gun`/`গুণ`, `type`/`prokar`/`প্রকার`, `extern`/`bahir`/
`বাহির`, `inline`/`shorashori`/`সরাসরি`, `dyn`/`choloman`/`চলমান`,
`await`/`opekkha`/`অপেক্ষা`, `macro`/`makro`/`ম্যাক্রো`,
`str`/`lekha`/`লেখা`, and the constructors `Some`/`kichu`/`কিছু`,
`None`/`nei`/`নেই`, `Ok`/`thik`/`ঠিক`, `Err`/`bhul`/`ভুল`.
So `let talika: i64 = 42;`, `fn gun(x: i64) -> i64 { ... }`,
a field named `lekha`, and a parameter named `bhul` all compile.
Shadowing rules: a local or user function with a contextual name
wins in expression position (`let mut await: i64 = 40; await = await
+ 2;` is arithmetic, not an await; `Err(1)` calls your `Err` if you
defined one, else builds the `Result`). Patterns are unaffected:
`match r { Err(e) => ... }` and `let Some(v) = o else { ... }`
still match constructors; `let bhul: i64 = 42;` / `let bhul = 42;`
bind a variable because a constructor pattern needs `(`.
`let None = o else { ... }` is the None pattern, so a variable
named `None`/`nei`/`নেই` needs a type annotation
(`let nei: songkhya = 42;`). A macro definition is item position
only (`macro name { ... }` / `macro_rules! name { ... }` at brace
depth 0); `macro` as a function/variable name elsewhere is legal.
Builtin names are likewise shadowable: a local, user function or
generic template named `arg`/`jukti`/`যুক্তি`, `argc`/`jukti_gona`/
`যুক্তিগণনা`, `load64`, ... wins at call sites; with no such
definition the builtin is used. Identifiers merely *containing* a
keyword fragment (`st4pa_fn_code`, `kaj_code_x`) are always plain
identifiers (R24).

Migration note: v0.11.0 (R10) briefly made every keyword/builtin
name a binding-name error, breaking pre-0.11 code that used e.g.
`talika`, `gun`, `arg`, `kaj` as names. Those names work again;
no rename is needed. Code renamed for 0.11.0 keeps working too.

## 2. Types

- `i64`, `bool`, `f64`/`doshomik64`/`দশমিক৬৪` (distinct; no implicit
 conversion), `&str`. `f64` is IEEE-754 binary64: literals
 `digits.digits[exp]` / `digits exp` (ASCII/Bangla/mixed digits,
 compile-time bits, not correctly rounded beyond ~19 significant
 digits), `+ - * /` and unary `-` via SSE, never traps
 (`1.0/0.0 = +inf`, `0.0/0.0 = NaN`), NaN-unordered comparisons,
 `-0.0 == 0.0`, no `%`, no mixed i64/f64 arithmetic, no f64
 condition. `cast::<T>` converts i64/bool/f64 all directions
 (f64->i64 saturates, NaN->0; f64->bool is `!= 0`, NaN true);
 `f64_bits`/`doshomik64_bit`/`দশমিক৬৪_বিট` and
 `bits_f64`/`bit_doshomik64`/`বিট_দশমিক৬৪` are identity bitcasts.
 Locals/params are xmm8-xmm15 resident (up to 8 live; borrowed
 or method-receiver f64 vars and further live f64 vars use a
 stack slot), expressions are destination-directed and float
 compares fuse into NaN-exact branches; the internal ABI still
 passes f64 bits in GPRs, so f64 works as
 struct field, enum/Option/Result payload, generic argument,
 closure capture/param/return, async param/return and
 `&f64`/`&mut f64`. Deferred: `Map<f64, V>` keys, match on f64,
 target-subset float (rejected).
 Std: `print_f64`/`println_f64` (fixed 6 decimals, scientific
 outside 0.0001..1e12, NaN/inf; not shortest round-trip) and
 `parse_f64 -> Option<f64>`, trilingual mirrors in `std/io`.
- scalar/composite types, both compilers 1:1:1.
 Integer types `i8 i16 i32 u8 u16 u32 u64 usize isize`
 (Banglish `songkhya8/16/32`, `osongkhya8/16/32/64`,
 `akarsongkhya`, `chinhoakarsongkhya`; Bangla `সংখ্যা৮/১৬/৩২`,
 `অসংখ্যা৮/১৬/৩২/৬৪`, `আকারসংখ্যা`, `চিহ্নআকারসংখ্যা`) are
 distinct from `i64` and each other: arithmetic/comparison is
 same-kind only, mixed kinds reject. An integer literal that
 fits coerces at let/argument/return/field/element position
 (`let x: i8 = 42;`); an out-of-range literal or a non-literal
 `i64` expression rejects (use `cast::<i8>(v)`). Arithmetic
 traps on overflow/underflow (exit 101) for the narrow kinds
 (`i8`/`i16`/`i32`/`u8`/`u16`/`u32`) and `isize`; `u64`/`usize`
 `+`, `-`, `*` and unary `-` wrap modulo
 2^64 instead (R30 — SWAR/hash/checksum idioms need the borrow),
 while `u64`/`usize` division/modulo by zero still traps.
 `u64`/`usize` compare unsigned. Casts between integer kinds wrap/truncate
 to the target width (`cast::<i8>(300) == 44`,
 `cast::<u8>(-1) == 255`); widening sign-extends signed and
 zero-extends unsigned sources. `usize`/`isize` are 64-bit.
 `f32`/`doshomik32`/`দশমিক৩২` is IEEE-754 binary32, distinct
 from `f64`: `+ - * /`, unary `-`, comparisons via SSE single
 ops, never traps, no `%`, no mixed f32/f64 arithmetic; a
 float literal in f32 position rounds to binary32.
 `cast::<f32>`/`cast::<f64>` convert (round-to-nearest);
 int<->f32 casts follow the f64 rules (saturate, NaN->0).
 `f32_bits`/`doshomik32_bit`/`দশমিক৩২_বিট` and
 `bits_f32`/`bit_doshomik32`/`বিট_দশমিক৩২` are bitcasts.
 `char`/`akkhor`/`অক্ষর` is one Unicode scalar value.
 Literals `'a'`, `'অ'`, `'\n'`, `'\e'`, `'\u{1F600}'` (escapes
 `\n \t \r \0 \\ \' \" \e \xHH \u{...}`); multi-scalar, surrogate and
 out-of-range literals reject. Comparisons only, no char
 arithmetic. `char_code`/`akkhor_code`/`অক্ষর_কোড` gives the
 codepoint, `char_of`/`akkhor_hote`/`অক্ষর_হতে` traps on an
 invalid codepoint, `char_from_code`/`akkhor_code_hote`/
 `অক্ষর_কোড_হতে` returns `Option<char>`; cast to `char`
 validates the same way. Std String/`&str` UTF-8:
 `string_char_count`, `string_char_at -> Option<char>`
 (nth char, O(n) scan), `string_push_char` (UTF-8 encode),
 `str_char_count`, `str_char_at`, with Bangla/Banglish mirrors
 (`নিজলেখা_অক্ষর_গণনা`, `নিজলেখা_অক্ষর`, `অক্ষর_যোগ`,
 `লেখা_অক্ষর_গণনা`, `লেখা_অক্ষর`; `nijlekha_akkhor_gonona`,
 `nijlekha_akkhor`, `akkhor_jog`, `lekha_akkhor_gonona`,
 `lekha_akkhor`). Invalid UTF-8 bytes count as one U+FFFD
 char each, advancing one byte.
 Std `unicode` (in `use std;`): codepoint classification
 `unicode_is_alpha` (L*), `unicode_is_digit` (Nd),
 `unicode_is_alnum`, `unicode_is_space` (White_Space),
 `unicode_is_upper` (Lu), `unicode_is_lower` (Ll),
 `unicode_is_mark` (M*), `unicode_is_word`
 (alpha+digit+mark+`_`), simple 1:1 case mapping
 `unicode_to_lower`/`unicode_to_upper`, `unicode_utf8_len`,
 `unicode_version()` (`"15.0.0"`), and string conversion
 `string_lowercase`/`string_uppercase(src, dst)` /
 `str_lowercase`/`str_uppercase(t, dst)` (dst cleared first),
 with Bangla/Banglish mirrors (`ইউনিকোড_বর্ণ_কি`/`অঙ্ক_কি`/
 `বর্ণাঙ্ক_কি`/`ফাঁক_কি`/`বড়হাতের_কি`/`ছোটহাতের_কি`/
 `সংযোজক_চিহ্ন_কি`/`শব্দ_কি`/`ছোটহাতের_করো`/`বড়হাতের_করো`/
 `ইউটিএফ৮_দৈর্ঘ্য`/`সংস্করণ`, `নিজলেখা_ছোটহাতের_করো`/
 `বড়হাতের_করো`, `লেখা_ছোটহাতের_করো`/`বড়হাতের_করো`;
 `iunikod_borno_ki`/`onko_ki`/`bornanko_ki`/`fank_ki`/
 `borohater_ki`/`chhotohater_ki`/`shongjojak_chinho_ki`/
 `shobdo_ki`/`chhotohater_koro`/`borohater_koro`/
 `utf8_doirgho`/`shongskoron`, `nijlekha_chhotohater_koro`/
 `borohater_koro`, `lekha_chhotohater_koro`/`borohater_koro`).
 Tables cover the whole codespace (BMP + astral), generated
 from Python unicodedata (Unicode 15.0.0) and committed as
 packed Pirbaba source; Bangla letters are alpha, vowel
 signs/virama are marks, ০-৯ are digits. Limits: simple case
 mapping only (multi-char folds like ß->SS and İ->i̇ stay
 unchanged, Σ lower is σ never final ς), no titlecase,
 normalization, grapheme clusters, collation or locale
 tailoring; digit is Nd only, alpha excludes marks, is_word
 has no Pc/join-control; invalid codepoints classify false
 and case-map to themselves; string conversion replaces each
 invalid UTF-8 byte with U+FFFD. The regex engine stays
 byte-oriented with ASCII-only `\d\w\s\b` and `(?i)` fold;
 it does not use these tables yet.
 Tuples `(i64, bool)`, unit `()`, 1-tuple `(i64,)`; literals
 `(42, true)`, lane access `t.0`/`t.1` (Bangla digits too),
 destructuring `let (a, b) = t;` / `let mut (a, b) = ...`.
 Up to 8 elements; tuple values move like structs (not Copy),
 may be parameters, returns, fields and payloads.
 Slices `&[T]` / `&mut [T]` (`&bodlano [T]`, `&বদলানো [T]`)
 are ptr+len fat values: `&arr` / `&mut arr` from an array,
 `vec_slice(&v)` / `vec_slice_mut(&mut v)` from a `Vec<T>`
 (Banglish `vec_tukro`/`vec_tukro_bodlano`, Bangla
 `ভেক্টর_টুকরো`/`ভেক্টর_টুকরো_বদলানো`). Owned `String` coerces
 to a borrowed `&str` view with `string_slice(&s)` (Banglish
 `nijlekha_tukro`, Bangla `নিজলেখা_টুকরো`; std wrapper
 `string_as_str`/`nijlekha_lekha`/`নিজলেখা_লেখা`) — no copy,
 the slice borrows `s` and must not outlive it or span a
 mutation that may realloc; this is how a built path `String`
 is passed to `&str` APIs such as `path_is_dir`. `s.len()` /
 `s.doirgho()` / `s.দৈর্ঘ্য()`, bounds-checked `s[i]`
 (trap 101 out of bounds), `s[i] = v` through `&mut [T]`
 only, `&mut [T]` coerces to `&[T]`, slice parameters and
 returns with the usual borrow/dangling checks (returning a
 slice of a local rejects). Bare `[T]` without `&` rejects.
 Arrays may now have scalar element types (`[u8; 3]`,
 `[char; N]`, `[f32; N]`, `[bool; N]`, `[f64; N]`).
 SIMD `i64x4`/`songkhya64x4`/`সংখ্যা৬৪x৪` and
 `f64x2`/`doshomik64x2`/`দশমিক৬৪x২`: constructors
 `i64x4(a,b,c,d)` / `f64x2(x,y)`, lane access `.0`..`.3`,
 lane assignment, `+ - *` (`f64x2` also `/`). Codegen is
 real SSE: `paddq`/`psubq` for i64x4 add/sub, packed
 `addpd/subpd/mulpd/divpd` for f64x2, `movdqu` load/store;
 i64x4 multiply is scalar lane `imul` with overflow trap
 (SSE2 has no 64-bit lane multiply). No SIMD comparisons,
 shuffle or horizontal ops. Byte scan intrinsic (unsafe):
 `memchr_simd(ptr, len, byte, from)` / `simd_memchr(...)` /
 `সিমড_মেমচর(...)` -> first index >= max(from,0) equal to
 byte&255, or -1; SSE2 `pcmpeqb`/`pmovmskb`, 32 bytes per
 iteration, loads never cross len. std `memchr_*` uses it.
 Bit-count builtins (safe): `tzcnt(x)`/`pichoner_shunno(x)`/
 `পেছনের_শূন্য(x)` -> trailing zero bits (64 for 0);
 `popcnt(x)`/`bit_gonona(x)`/`বিট_গণনা(x)` -> set-bit count. Limits: no `&i8`/`&char`/`&f32`
 references yet (raw pointers to them work), no generic
 element type inside tuple/slice (`(T, bool)`, `&[T]` in a
 generic fn), no subslice syntax, tuple/slice/SIMD are
 non-Copy, closure/fn-value/async scalar sets unchanged,
 target-subset backends reject the new types.
- Raw pointers `*mut T` / `*const T` (`*bodlano T` /
 `*sthir T`, `*বদলানো T` / `*স্থির T`; bare `*T` is an error).
 Pointee: i64/bool/f64/struct/enum/Option/Result/type-param/
 projection/raw pointer (nested `*mut *mut i64` works; no
 array/`&str`/reference/dyn/fn/Future/Task/Self pointee).
 Raw pointers are Copy, one word, no borrow/move/dangling
 tracking, and may be stored in struct fields, enum/Option/
 Result payloads and generic arguments, passed and returned
 (including `fn f<T>(p: *mut T) -> *mut T`, turbofish or
 inference), and compared (`== != < <= > >=`, same type,
 unsigned) in safe code. `*mut T` coerces to `*const T`.
 Dereference read/write (`*p`, `*p = v`, `p.field`,
 `p.field = v`), pointer arithmetic (`p + n`, `p - n` scaled
 by pointee size, overflow traps; `p - q` is the element
 difference) and every cast involving a raw pointer
 (`cast::<*mut T>(addr)`, `cast::<i64>(p)`, ptr-to-ptr,
 `&T`→`*const T`, `&mut T`→`*mut T`/`*const T` with matching
 pointee) require an unsafe context; write through `*const`
 is a compile error. Null is `cast::<*mut T>(0)` in unsafe.
 Limits: deref is `*ident` only (`*(p + 1)` needs a temp),
 no method call or `&p` borrow on a raw pointer, no
 `impl Trait for *mut T`, mixed `*const`/`*mut` compare or
 subtract rejects, bool pointee is a full word, and
 `cast::<*mut T>(&mut x)` does not release `x`'s borrow flag
 (plain reads of `x` stay legal; reborrow conflicts).
 Null/dangling dereference segfaults (no check, Rust parity).
- References `&T`, `&mut T` (T = i64, bool, struct; `&str`
 param/return). `&bool`/`&mut bool` borrow locals and
 bool struct fields, deref to bool, assign through `&mut bool`
 only, and follow the same shared-XOR-mut/NLL/move rules. Reference returns with basic lifetime elision:
 one reference parameter tied to the reference return
 (`fn get(r: &i64) -> &i64`, explicit `<'a>` also accepted);
 returning a borrow of a local is a compile error.
- Arrays `[i64; N]`, `1 <= N <= 64`, bounds-checked: constant
 out-of-bounds is a compile error, runtime out-of-bounds traps
 (exit 101). Array literals `[a, b, c]` and repeat `[v; N]`
 (REF-3: `v` evaluated once, `N` a constant equal to the
 annotated length, mismatch is a compile error; both compilers).
 Element assignment `a[i] = v` is supported on a mutable array
 binding and through `&mut [T]` slice parameters.
- Structs: named fields of i64/bool/composite type, literals
 `P { x: 42 }` (missing/duplicate/unknown field = compile error),
 field access/assignment, nested composites (`o.inner.x`).
 At most 32 fields per struct and 32 variants per enum (CL26);
 beyond that is a trilingual compile error naming the cap.
 Nested field borrows `&o.inner.name` / `&mut o.inner.name`
 (CL23) borrow the leaf field, locally and through a
 `&mut Outer` parameter. Bare assignment to a scalar mutable
 reference parameter writes through (CL27): `fn f(out: &mut i64)
 { out = 42; }` (also bool/f64; `*out = 42` unchanged);
 rebinding the reference itself still needs a mutable binding,
 and compound `out += 1` is not supported.
 A field marked `priv`/`gopon`/`গোপন` may be accessed (literal,
 read, write, borrow) only from the file that defines the struct;
 other files get a trilingual compile error. A field marked
 `priv_pkg`/`package_gopon`/`প্যাকেজ_গোপন` (CL53) may be accessed
 from any file in the defining **package**, and from no other
 package; a consumer access is a trilingual compile error
 ("package-private field: only the defining package may access
 it"). This is the `pub(crate)`-style form for multi-module
 libraries whose own modules must read a handle field that
 consumers must not forge. Package identity follows the module
 splice resolution that brought each file in: the entry file and
 every file reached from it by local (sibling/nested) resolution
 are one package; every file reached through a std search path is
 the std package; every `vendor/<name>/` dependency is that named
 package, and files spliced locally from inside a package inherit
 it (including a prebuilt `vendor/<name>/prebuilt/iface.prr`).
 So a library imported through `vendor/` keeps its
 `priv_pkg` fields sealed from the consumer while its own modules
 share them, and std `priv_pkg` fields are sealed from user code.
 Inline/generic/closure/trait-default bodies keep their defining
 file's origin (hence its package), so library/std inline
 accessors work from consumer code. `priv_pkg` is a field form
 only: `priv_pkg fn/struct/...` and `pub priv_pkg` are visibility
 errors, as is a `priv_pkg` enum variant. Limits: identity is
 splice-resolution based, not manifest based — files spliced by
 local path count as the importer's package even if they live in
 another project's tree, two vendor copies with the same package
 name share one identity, and the entry file is always its own
 package root. The stage1 target-subset backend does not check
 field privacy (neither `priv` nor `priv_pkg`).
 Struct return by value (any size, sret pointer in `%r10`, unified
 both compilers; `main` may not return a struct; fallthrough
 zero-fills; internal ABI, not C ABI); composite parameters are
 `&Struct`/`&mut Struct` (no struct by-value parameters yet).
 Tagged returns wider than 2 words (`Option<String>`,
 `Result<String, i64>`, enum with a composite payload, nested
 `Option<Option<String>>`) use the same sret pointer for the
 payload words only, tag in `%rdx`, `%rax` = payload pointer on
 return; `None`/`Err(small)`/small variants zero-pad, fallthrough
 is `None`/`Err(0)`/variant 0. Works through direct, method,
 associated, generic-instance and `&dyn` calls, `match` directly
 on a call, forwarding and `?`. Tuple returns are struct returns.
- Enums: variants with optional single payload (at most 32,
 CL26); `match` is exhaustive
 (duplicate/unknown/wrong variant = compile error), wildcard `_`.
 Match as a value expression (REF-7, both compilers):
 `let x: i64 = match a { Colour::Green => 40, _ => 1 };` —
 expression arms (comma optional), all arms the same scalar
 type (i64/bool/f64); block arms remain statement-match only.
 Enum/Option/Result by-value parameters are NOT yet supported
 (CL5 by-value composite design gate; pass `&Colour` or match
 in the caller) — a reference accepting them over-accepts.
 `&Option<T>`/`&Result<T, E>` parameters are likewise not yet
 supported. Both are rejected with a trilingual diagnostic
 naming the CL5 limit at the parameter, in both compilers.
 `&str == &str` / `!=` compare contents (REF-6, both
 compilers); ordering comparisons on `&str` are not supported.
- `Option<T>` / `Result<T, E>` built in, `?` early-return with
 return-type checking.
- Generics: `fn id<T>(x: T) -> T`, generic struct/enum
 (`Pair<T, U>`, `Maybe<T>`), monomorphized; inference from arguments,
 struct literals, and the expected type in return position (the
 `let` annotation or enclosing return type, e.g.
 `let mut s: HashSet<i64> = hashset_new();` and
 `let mut s: Bag<i64> = Bag::new();`, including an associated call
 on a generic type inside a generic fn), turbofish `id::<i64>(42)`
 in all spellings. When neither arguments nor the expected type
 determine the type arguments, the diagnostic names the turbofish
 remedy. Inline/generic bodies keep their defining file's origin,
 so `priv` fields are accessible there through generic
 instantiation from another file.
 Generic parameter in practice i64/bool or composite via reference.
- Traits: `trait` with required + default methods, `impl Trait for T`
 and inherent `impl T`, `&self`/`&mut self`/by-value `self`
 (primitive), associated functions `Type::assoc()`, generic bounds
 `fn f<T: Shape>(s: &T)` (up to 2 bounds). Conformance is checked:
 missing/extra/duplicate method, signature mismatch, duplicate impl,
 unknown trait/method, unsatisfied bound are compile errors.
 adds, in both compilers 1:1:1: generic methods
 (`fn pick<T>(&self, x: T) -> T`, bounds on method params,
 required + default, inference and turbofish `s.pick::<bool>(true)`,
 monomorphized); associated types (`type`/`prokar`/`প্রকার`:
 trait `type Item;`, impl `type Item = i64;`, `Self::Item` in
 signatures, concrete projection `Square::Item`, generic
 projection `S::Item`, bound equality `S: Shape<Item = i64>`;
 missing/extra/mismatched assoc type, unknown projection and
 binding mismatch are compile errors); supertraits
 (`trait Shape: Named`, multiple with `+`; subtrait impl requires
 the supertrait impl, supertrait methods resolve on subtrait
 receivers and through `T: Shape` bounds and `&dyn` vtables);
 enum impls (inherent + trait, `&self`/`&mut self` with
 `match self`, associated functions returning the enum) and
 generic impls (`impl<T> Maybe<T>`, `impl<T> Named for Maybe<T>`,
 `impl<T> Pair<T>`). Limits: no by-value `self` for struct/enum,
 no GATs, impl+method generic params <= 2 combined, <= 4
 supertraits and <= 4 associated types per trait, supertrait must
 be declared before the subtrait, receiver must be a bare
 variable. Inherent methods may overload by parameter types
 (CL12): several `impl T` methods share a name when their
 parameter type lists differ (receiver kind included), e.g.
 `get(&self, out: &mut String)` beside
 `get(&self, out: &mut nijlekha)` / `&mut নিজলেখা`, so the three
 owned-string spellings call one name. Resolution is at the call
 site by argument types: exact type match wins, `&mut T` also
 matches a `&T` parameter and an integer literal matches a
 sized-scalar parameter, each weaker than an exact match.
 Ambiguous calls, calls with no matching overload and exact
 duplicate signatures are located trilingual compile errors;
 the compiler never picks the first candidate silently. Trait
 implementation methods stay single (the trait declares one),
 generic methods cannot join an overload set, and free
 functions do not overload (method-only). Overload arguments
 are typed without an expected-type hint, so struct literals,
 `Option`/`Result` constructors and closure literals that need
 a hint may not resolve inside an overloaded call.
- `&dyn Trait` / `&mut dyn Trait`: fat pointer (data + vtable),
 coercion from `&T`/`&mut T` at let/assignment/argument/return with
 conformance check. Object-safety rules enforced (no associated or
 by-value-`self` methods, and no generic methods or associated
 types in the trait or any supertrait, through dyn). No bare `dyn`, no dyn fields/
 payloads/`Option<dyn>`/generic argument yet.
- Function values `fn(P..) -> R` (0-3 scalar-or-reference params,
 scalar-or-reference return; CL13: `&str` / `&lekha` / `&লেখা`
 and `&Struct` parameters included, e.g. `fn(&str) -> bool`,
 `kaj(&lekha) -> bul`, `কাজ(&লেখা) -> বুল`, stored in struct
 fields, passed as method parameters and called `f("ok")` /
 `self.f("ok")`; a named function or a capturing closure with
 an `&str` parameter coerces to the same type), closure literals
 `|x: i64| -> i64 { ... }` and move closures
 `move |...| -> T { ... }` / `sorano |...| -> T { ... }` /
 `সরানো |...| -> T { ... }` capturing enclosing locals by copy,
 shared borrow, `&mut` borrow or move (§8a), named functions as
 values. `Future<T>` / `Task<T>` (T scalar) from `async fn` (§8a).
 Fn/Future/Task are non-Copy fat values; no payloads/fields/generic
 arguments/references to them yet.

## 3. Expressions and statements

- Arithmetic `+ - * / %`, comparisons `== != < <= > >=`, unary
 `!` (bool), short-circuit logic `&&` `||` (bool operands only,
 non-bool operand is a located trilingual compile error; RHS
 evaluates only when the LHS does not decide; symbols are the
 same in all three languages, no keyword spellings; usable in
 `if`/`while`/`let`/assignment/`return`/match guard/arguments),
 bitwise `& | ^` and shifts `<< >>` (both compilers,
 const expressions, Miri subset and target subset; Rust-like
 precedence `||` < `&&` < comparison < `|` < `^` < `&` < shift
 < add < mul;
 integer result type is the LHS type, RHS same type or a literal
 fitting it; shift amount negative or >= width traps exit 101,
 left-shift overflow bits are discarded, signed `>>` arithmetic,
 unsigned `>>` logical, narrow results truncate; bool `& | ^`
 non-short-circuit; float/char/pointer/SIMD bitwise rejected),
 unary `- ! * & &mut`, calls (<= 12 argument words on
 x86-64, CL14: words 1-6 in rdi/rsi/rdx/rcx/r8/r9, words 7-12
 on the stack SysV-style with `rsp` 16-byte aligned at the
 call; `&str`/slice/`dyn`/fn values take 2 words and may
 straddle the register/stack boundary; direct, recursive,
 method, associated, generic-instance, trait, `dyn` and
 fn-value calls all use this ABI in both compilers; a
 declaration over the limit is a located trilingual compile
 error naming the limit — pack extras into a struct or array;
 async functions keep <= 6 scalar params, extern imports
 <= 8 argument words and extern exports <= 6, const-fn and
 subset-target calls keep their narrower limits in §11),
 recursion, method calls on simple-variable
 receivers, field/index access, `?`, cast builtin `cast::<T>(x)`
 (i64<->bool), `type_words::<T>()`.
- Statements: `let [mut] x: T = expr;`, assignment (plain `=`
 only: compound assignment `x += 1` / `*p += 1` is NOT supported
 in either compiler, REF-2 — write `x = x + 1;`; the miri
 interpreter subset accepting compound assignment does not make
 it language syntax), `if/else` (including `else if` chains and else + single
 statement, all spellings, both compilers),
 `while`, `break`/`continue` (all spellings; innermost loop;
 outside a loop is a compile error), `return expr;`, `match`,
 `defer call;`
 (block-scope LIFO, runs on fallthrough, `return`, `?`, `break`
 and `continue` paths, and on explicit `panic` unwinding, §8c;
 not on arithmetic/bounds trap), expression statements,
 `unsafe { }`.
- Panic (§8c): `panic(value)` / `panic!(value)` (all
 spellings; payload i64, `panic()` payload 0) is an i64-typed
 diverging expression. `catch_unwind(f)` (all spellings) takes a
 `fn() -> i64` value (named fn, closure, fn variable) and returns
 `Result<i64, i64>`: `Ok(value)` or `Err(panic_value)`.
- Type aliases (CL1): top-level `type Name = Target;` /
 `prokar Name = Target;` / `প্রকার Name = Target;`, optionally
 `pub`/`prokashyo`/`প্রকাশ্য`. The target is any type text (struct,
 enum, primitive, `Option<X>`, `Vec<i64>`, `&T`, `[T; N]`, tuple)
 and may itself use aliases (chains). An alias is usable wherever
 the target type is: type position, struct literal `Adesh { .. }`,
 `impl Adesh`, `Adesh::assoc()`, generic argument `Option<Adesh>`,
 enum constructor `Dhoron::A(..)`. A plain alias is scoped to its
 own file (module segment); a `pub` alias is visible in every file
 spliced after it, and its target resolves in the defining file.
 An alias may be used before its alias item in the same segment.
 Duplicate aliases, an alias shadowing a struct/enum/trait/fn/
 const/macro/static/extern/decl name in the same segment, a
 self/cyclic alias, and a generic alias `type Pair<T> = ..` are
 rejected with a located trilingual diagnostic (generic aliases
 are not supported yet). Trait/impl associated types
 (`type Out;` / `type Out = i64;` inside braces) are unchanged.
 Known limit: an alias shadowing a fn defined in an earlier
 segment may not be detected.
- Forward references (CL4): within one file segment, top-level
 items may be used before their definition: functions (including
 mutual recursion, `unsafe`/`async`/`inline`/`priv` and
 lifetime-generic fns, and trait default methods calling a later
 fn), and struct/enum/trait types (including a struct field of a
 later type and `impl` before the trait/struct it names). Order
 inside a segment is otherwise preserved for macro/const/static
 registration and for `impl` vs method callers: an `impl` must
 still precede a caller of its methods. Limits: a generic
 (type/const-parameter) fn is still define-before-use (`decl`
 cannot spell it); items generated by a macro invocation are not
 pre-scanned, so a macro-generated fn/struct/alias registers at
 its expansion point; a trait default body calling a fn whose
 signature mentions a segment type may still need ordering.
 `decl` forward declarations keep working and are never
 duplicated by the generated ones. Shadowing is allowed, newest
 binding wins.
- `main`/`mul`/`মূল` returns i64; its value is the process exit code
 (x86-64/ARM64) or the exported `main` result (Wasm).

## 4. Safety model (safe code)

Checked in **both** compilers, diagnostics trilingual with
`error at path:line:col` (original module file, not the spliced
source) + source snippet and caret + `EN:`/`BN:`/`Banglish:`
lines. Generated-code positions with no segment fall back to
expanded `line:col`; macro-expansion positions point at the
preprocessed text. Reserved words (keywords/types/builtins in all
three spellings, e.g. `arg`/`jukti`/`যুক্তি`, `thik`/`Ok`) used as
a binding/parameter/field name are rejected with a diagnostic
naming the identifier; `len`/`doirgho`/`দৈর্ঘ্য` and
`self`/`ami`/`আমি` are field-only reserved, and soft words
(`na`, `out`, `decl`, `priv`, sized type names) remain usable as
bindings where they already worked:

- Type checking: let/return/argument/condition/arithmetic/field/
 variant/payload/generic instantiation.
- `mut` enforcement: assignment to immutable binding/field, `&mut`
 of immutable, `&mut self` method on immutable receiver are errors.
- Borrow checking: shared XOR mutable; call-argument borrows release
 after the call; last-use (NLL-style) release — mutation after the
 borrow's last use compiles, live-borrow conflicts reject. Since
 borrow/move state is CFG-joined in both compilers:
 `if`/`else` and `match` arms snapshot/restore/join (moved/mut/
 field-mask OR, shared max, holder targets union up to 4);
 `while` joins entry/body/`break` states and rejects a loop-carried
 move that is not revived by body/`continue` end. Block-scoped
 holders release at block exit. A borrow of a block-local assigned
 to an outer holder is a compile error (scope-depth check, field
 and call-return borrows included). Earlier bare holder call
 arguments are pinned: a later `&mut` argument cannot release them.
- Borrow certificates: `--borrow-cert` (Banglish
 `--dhar-shakkhor`, Bangla `--ধার-স্বাক্ষর`) anywhere in argv makes
 either compiler write `<output>.borrow-cert` after a successful
 compile: extracted loan/contains/outlives/invalidate/live/join
 facts with counts and a digest. Format `pirbaba-borrow-cert 1`
 (REF-4, line grammar; integers decimal, holder/target are name
 hashes, seqs unique+contiguous 0- or 1-based per category):
 `pirbaba-borrow-cert 1`, `compiler stage0|stage1`,
 `loan <seq> holder <h> target <t> kind <0=shared|1=mut> field
 <-1=whole|n>`, `contains <holder> <loan-seq>`,
 `outlives <holder> <target>`,
 `invalidate <seq> target <t> action <0=write|1=borrow-shared|
 2=borrow-mut> field <-1|n>`, `live <loan-seq> <inv-seq> <0|1>`,
 `join <seq> a <moved> <shared> <mut> <mask> b <moved> <shared>
 <mut> <mask> r <moved> <shared> <mut> <mask>`, optional
 `truncated 1`, and final `end loans <n> invalidations <n>
 joins <n> digest <d>` where `d` folds every byte before the
 end line: `d=5381; d=(d*31+byte)%2147483647`. Unknown or
 truncated lines are invalid. `tools/borrow_cert_check.prr`
 (compiled by either compiler, exit 42 = valid) independently
 re-checks the Polonius model rules (error rule, conflict matrix,
 join LUB, outlives closure) over those facts; see SOUNDNESS.md
 §8. Flag absent: no sidecar, output unchanged.
- Move semantics: struct/enum/Option/Result/`&mut` are non-Copy
 (bare-variable let/assign/return, match scrutinee, struct-literal
 field init and constructor payload move );
 use-after-move is an error, reassignment revives. i64/bool/`&T`/
 `&str` are Copy. Partial moves: moving a non-Copy field
 out (`let g = w.inner;`, assign/return/struct-literal/ctor/match
 scrutinee positions) marks that top-level field moved — reusing
 it or the whole owner is an error, other fields stay usable,
 field assignment revives it; droppable-field partial move stays
 rejected. Call arguments: bare (or parenthesised) Future/fn/Task
 arguments move; a bare `&mut` holder passed to a `&mut`-returning
 function transfers (holder moved, result borrows the same target),
 to other functions it is a reborrow and stays usable after.
- Drop: compiler-known trait `Drop`/`FeleDao`/`ফেলেদাও`,
 method `drop`/`fele_dao`/`ফেলে_দাও`, signature exactly
 `fn drop(&mut self) -> i64`, safe only, no trait declaration
 (redeclaring is an error). `impl Drop for T` for a struct
 (concrete, generic instantiation, or generic template name with
 no args = all instantiations share one drop fn; std Vec/Map use
 the template form). Droppable struct locals (own Drop impl or any
 transitively droppable field) drop at scope exit — fallthrough,
 `return`, `?`, `break`, `continue` — LIFO interleaved with
 `defer` by registration order; own drop first, then fields in
 declaration order. Overwrite assignment drops the old value
 (whole variable and droppable field). Moved-from locals do not
 drop; match payload bindings drop at arm end. Explicit
 `x.drop()` is a compile error; `forget(x)`/`bhule_jao(x)`/
 `ভুলে_যাও(x)` suppresses drop (leak on purpose, use-after-forget
 is use-after-move). Partial move out of a droppable field
 (`let g = w.inner;`) is rejected. Limits: no drop for
 temporaries, array/enum/Option/Result locals containing
 droppable values (match binding still drops), closure captures,
 Future/Task; conditional move drops exactly once via a runtime
 drop flag (SOUNDNESS.md §3; parameters/temporaries keep
 compile-time moved behaviour and can still leak); arithmetic/
 bounds traps do not unwind drops, explicit `panic` does (§8c);
 Vec/Map drop drops remaining droppable struct
 elements/values exactly once (compiler-emitted, recursing into
 nested containers), then frees the buffer (CL25); the std ref
 API is move semantics: `vec_push_ref`/`map_put_ref` take
 `&mut T` and zero the source, `vec_get_ref`/`vec_pop_ref`
 move out (zeroing the slot, dropping the destination's old
 value), `map_get_ref` consumes/removes the entry, and
 clear/free/remove/set/overwrite drop owned elements once.
 Scalar push/get/at/set/pop stay scalar-only. The unsafe
 intrinsic `drop_in_place::<T>(ptr)` /
 `jaygay_fele_dao` / `জায়গায়_ফেলে_দাও` drops a struct value
 at a raw pointer (no-op for non-droppable/scalar; enum
 payloads not covered). Thread drop detaches, Channel drop closes but
 does not free the buffer.
- Lifetimes, variance, auto traits, Pin, drop check:
 references may be stored in struct fields, enum/Option/Result
 payloads and generic arguments (`struct Ref<'a> { r: &'a i64 }`,
 `enum E<'a>`, `struct W<'a, T>`; use `Ref<'a>`, elided `Ref`, or
 `W<i64>`). Functions take up to two lifetimes with inline bounds
 (`fn pick<'a: 'b, 'b>(...)`) or a trailing where clause
 (`where 'a: 'b, T: Send`, যেখানে/jekhane); mixed
 `fn f<'a, T>` / `fn f<T, 'a>` and `&'a self` / `&'a mut self`
 receivers work. Elision: a `&self`/`&mut self` receiver plus other
 reference parameters and an elided reference return ties the
 return to `self`; otherwise an elided return needs exactly one
 reference parameter. Outlives bounds are solved transitively
 (origin subset/outlives, Polonius-style, not full Polonius;
 the abstract rules are exhaustively finite-model-checked by
 `tests/cases/polonius_{en,bn,banglish}.prr`, SOUNDNESS.md
 §8, but neither compiler implementation is machine-checked):
 the actual returned origin must outlive
 the declared return lifetime. Variance is checked on let/assign
 of a bare holder into a lifetime-annotated destination:
 `&T`/`PhantomData<T>` covariant, `&mut T`/`Cell<T>` invariant,
 `PhantomFn<T>` contravariant, composed through generic fields.
 `Send`/`Sync`/`Unpin` (পাঠানো/মিলিয়ে/পিন_খোলা,
 pathano/miliye/pin_khola) are compiler-derived auto traits
 (redeclaring them is an error), usable as generic bounds
 `T: Send` etc., derived recursively from fields: raw pointers
 are neither Send nor Sync, `Cell<T>` is Send but never Sync,
 `&T` is Send/Sync iff `T: Sync`, `&mut T` iff `T: Send`,
 Atomic/Mutex/Channel are Send+Sync. `std/safety.prr` adds
 `Pin<P>`/`pin`/`পিন`, `PhantomData`/`chhaya_data`/`ছায়াডেটা`,
 `PhantomFn`/`chhaya_kaj`/`ছায়াকাজ`,
 `PhantomPinned`/`chhaya_pin`/`ছায়াপিন` (makes its owner
 !Unpin) and `Cell<T>`/`ghor`/`ঘর` (one-word T), all 1:1:1.
 Moving out of a Pin (`*pin_var`) is an error; `pin_get_mut`
 (পিন_বদলানো/pin_bodlano, explicit turbofish) requires
 `T: Unpin`; `Pin<Box>` pins the i64 Box (no `Pin<Box<T>>` for
 arbitrary T yet). Drop check: storing a borrow of a deeper-scope
 local into an outer owner, or of a later-declared local into a
 droppable owner, is an error. Generic `fn id<T>(r: &mut T) ->
 &mut T` returns work. Limits: at most two lifetimes per
 fn/decl, one tracked lifetime per variable, call-site and
 return-statement lifetime variance unchecked, drop check does
 not apply inside inline/generic bodies, mutating a referent
 while a `Pin<&mut T>` of it is live is not tracked, generic
 template lifetime scope (names + outlives edges) is saved per
 template and restored at instantiation. Interaction limits
 (merge): tuple elements cannot be references
 (`(i64, &i64)` rejects in both compilers), an `&[T; N]` field
 does not infer from `&arr` in a struct literal, generic type
 inference still excludes the scalars/tuple/slice
 (the auto traits classify them Send/Sync/Unpin, but
 `fn id<T>(x: T)` will not instantiate at `u8`/tuple/slice),
 `thread_spawn` workers still take only i64/bool/f64 or `&T`
 with `T: Sync` (u8/tuple workers reject), and
 `Pin<&mut (tuple)>` rejects; `&[T]` is covariant and
 `&mut [T]` invariant in its lifetime, as are `&[T; N]` /
 `&mut [T; N]`.
- Bounds: array indexing checked (§2); `vec_at` traps out of bounds.
- Arithmetic traps, never wraps silently — with one deliberate
 exception: `u64`/`usize` `+ - *` and unary
 `-` wrap modulo 2^64 (R30; the SWAR has-zero-byte idiom
 `(x - 0x0101…) & ~x & 0x8080…` borrows through zero bytes, and
 hash/checksum accumulation is defined modulo 2^64). Signed
 (`i64`/`isize`/`i8`/`i16`/`i32`) and narrow unsigned
 (`u8`/`u16`/`u32`, whose values are canonical zero-extended
 words where a silent wrap would hide truncation bugs) still
 trap: `+ - *` overflow, negation of i64 min, division/modulo
 by zero and `INT_MIN / -1` all exit 101 at runtime (constant
 cases may trap identically). Unary `-` on narrow unsigned
 remains a type error. Provably-safe
 checks may be elided by interval analysis; semantics unchanged.
 Guard warning: a guard that computes the overflowing value first
 (`if a + delta > limit`) traps before the guard can run. Pre-check
 with std `checked_add`/`checked_sub`/`checked_mul` (Banglish
 `jachai_jog`/`jachai_biyog`/`jachai_gun`, Bangla
 `যাচাই_যোগ`/`যাচাই_বিয়োগ`/`যাচাই_গুণ`), which return
 `Option<i64>` — `None` on overflow, `Some(result)` otherwise.
 When wrapping is the intent, the safe compiler builtins
 `wrapping_add`/`wrapping_sub`/`wrapping_mul(a, b)`,
 `wrapping_neg(a)` and `wrapping_shl`/`wrapping_shr(a, n)`
 (Banglish `morano_jog`/`morano_biyog`/
 `morano_gun`/`morano_rinattok`/`morano_bame`/`morano_dane`,
 Bangla `মোড়ানো_যোগ`/
 `মোড়ানো_বিয়োগ`/`মোড়ানো_গুণ`/`মোড়ানো_ঋণাত্মক`/
 `মোড়ানো_বামে`/`মোড়ানো_ডানে`) compute on i64
 bit patterns with two's-complement wrap and never trap
 (`wrapping_add(9223372036854775807, 1)` is i64 min; shift
 counts are masked to 6 bits, `wrapping_shr` is arithmetic).
 The exit-101 trap itself prints a trilingual diagnostic
 naming arithmetic overflow / division by zero / bounds
 failure before exiting. For
 `u64`/`usize` no builtin is needed: the operators themselves
 wrap (above).
- No null; absence is `Option`. No garbage collector.

Honest limits of the safety proof today (SOUNDNESS.md): state
joins are CFG-shaped, loan liveness is a structured CFG
may-analysis (conditional-borrow and dead-before-loop
cases accept, use-after-branch and loop back-edge still reject),
and disjoint top-level field borrows (`&p.x` + `&mut p.y`) accept
. adds origin subset/outlives solving over the
holder-target origin sets (transitive outlives closure, actual
returned origin validated) and loop-borrow pre-demotion (the
demotion gate and its stale-sync miscompile are gone;
loop-declared holders release normally). adds an
executable exhaustive finite model checker for the abstract
origin/outlives/loan-liveness rules (`polonius` trilingual
cases, wired into `tests/conformance.sh`; SOUNDNESS.md §8) —
a machine-checked finite model, not a compiler proof. It is
still not full Polonius: conservative textual fallback
for structural surprise / later same-name shadows / inline
expansion / defer re-parse, nested-field granularity is top-level
only, and holder targets cap at 4 (overflow leaks borrow counts
conservatively). Loop-carried check is literal: move-then-`break`
without revive rejects even if the break is unconditional.
Partial-move mask is top-level-field only (parenthesised/call-arg/
array-element field moves unmarked; through `&Struct` owner only
the droppable check applies). Dangling/drop check covers
let/assign/field-assign/struct-literal/ctor/return storing
, but not inside inline/generic bodies. Pinning covers
earlier holder args only (`f(&mut x, r)` order slips).
Std owner
fields are `priv`, so safe code cannot forge
Vec/Map/Box/String/Thread/Mutex/Channel/Tcp*/UdpSocket/TlsClient by writing fields;
remaining forge bridge: `thread_wrap(ctl)` wraps a raw thread
handle (spawn cannot be wrapped generically in std yet), and
unsafe code can still forge anything by design.
"Memory-safe as Rust" is the measured target, not yet a proof.

## 5. Unsafe

`unsafe fn` and `unsafe { }` (all spellings) gate the raw builtins;
calling an unsafe function or builtin from safe context is a compile
error. Builtins (all trilingual): `syscall`, `syscall6`, `load8`,
`store8`, `load64`, `store64`, `load64_byte`, `store64_byte`,
`arg`, `argc`, `str_ptr`, `memcpy`,
`trap`, `atomic_load/store/add/cas/swap`, `fn_addr`, `call_ptr`,
`call_ptr2`/`thikana_dako2`/`ঠিকানা_ডাকো২` (fat-fn code+env+arg),
`call_ptr3`/`thikana_dako3`/`ঠিকানা_ডাকো৩` (code+env+2 args),
`fn_code`/`kaj_code`/`কাজ_কোড` and `fn_env`/`kaj_poribesh`/
`কাজ_পরিবেশ` (the two words of a fat fn value), `cpu_pause`,
`fence`, `runtime_cell`, `clone_thread`, `ref_addr`,
`symbol_addr`/`chinho_thikana`/`চিহ্ন_ঠিকানা` (LC9: address of
an extern C symbol, GOT-relative; the name is written bare,
`symbol_addr(stdout)`). `ref_addr`/`dhar_thikana`/
`ধারের_ঠিকানা` releases its borrow when it returns (LC11):
taking an address never blocks later borrows of the same
variable. Safe layout builtins (no unsafe needed):
`size_of::<T>()`/`prokar_akar`/`প্রকার_আকার` and
`offset_of::<T>(field)`/`field_sorano`/`ফিল্ড_সরানো` (LC4)
report the **Pirbaba** layout in bytes: every struct field
and array element is one 8-byte word (narrow fields
included, so `Pair { a: i64, b: i32, c: bool }` is 24 bytes
with offsets 0/8/16, and `[u8; 4]` is 32 bytes), except a
bare narrow scalar (`bool`/`i8`/`u8` = 1, `i16`/`u16` = 2,
`i32`/`u32`/`char`/`f32` = 4, unit = 0). This is not C
layout: there is no `repr(C)` narrow-field packing yet, so
C structs with packed narrow fields (pollfd, sockaddr_in,
stat) still need byte-buffer accessors; `size_of` proves
the Pirbaba side only.
`host_thread_syms`/`host_suta_chinno`/`হোস্ট_সুতা_চিহ্ন`
(address of the runtime weak pthread symbol table, R35).
**Index semantics (R25, read this before touching raw memory):**
`load64(base, i)` / `poro64` / `পড়ো৬৪` and `store64(base, i, v)` /
`lekho64` / `লেখো৬৪` take a **word index**, not a byte offset:
the address touched is `base + i * 8`. Passing a byte offset
(`store64(buf, i * 8, v)`) silently writes 8x past the intended
slot — heap corruption. `load8`/`store8` (`poro8`/`lekho8`) take a
byte index. When you mean bytes with 64-bit values, use the
byte-offset variants `load64_byte(base, byte_off)` /
`poro64_byte` / `পড়ো৬৪_বাইট` and `store64_byte(base, byte_off, v)` /
`lekho64_byte` / `লেখো৬৪_বাইট`, which touch `base + byte_off`
exactly. **Unaligned guarantee (LC13):** `load64_byte` and
`store64_byte` are defined for every byte offset, aligned
or not (e.g. a packed `epoll_event.data` u64 at offset 4);
the x86-64 codegen is a plain unaligned-safe `mov`. The
word-index `load64`/`store64` are always 8-byte aligned by
construction. The atomic builtins (`atomic_load` etc.) also take word
indices. Unsafe code can violate every guarantee in §4; the compiler itself
is `unsafe fn` internally. Raw pointers (`*mut T`/`*const T`,
§2) are the typed address surface; deref/arithmetic/cast are
unsafe-only, and the i64-address builtins above remain.

## 6. Modules

`mod name;` / `use name;` / `use std::vec;` (all spellings): splice
imports, deduplicated, cycle-safe, nested imports resolve relative to
the importing file; search input dir, input/std, cwd/std, input/../std.
Spliced names are global. Missing module is a trilingual compile
error. Renaming: `use helper as h;` splices `helper` and
binds namespace alias `h` (`h::name`); `use helper::item as x;`
splices `helper` and renames `item` to `x`; `use item as x;` renames
an already-spliced name. `as` spellings: `hisebe` / `হিসেবে`.
Duplicate or keyword aliases are compile errors. Substitution is
textual with guards: not after `.`, not in field-name position
(`ident:`), and declaring a local/item with an alias name is an
error. A bare namespace alias (not `alias::name`) is an error.

## 7. Core std (`use std;`)

Written in Pirbaba, every public name 1:1:1 (see `std/README.md`):
alloc (free-list + chunk allocator over brk, ), io
(`print`/`println`/`print_i64`/…),
`Vec<T>`, `String` (bytes), `Map<K, V>` (open-addressing hash, scalar
keys; struct values via `_ref`/`_ধার`/`_dhar` API), `Box` (i64),
file IO returning `Result`, thread (§8). Owner fields are `priv`;
construct via `vec_new::<T>()`, `map_new::<K, V>()`, `string_new()`,
`box_new()`, `atomic_new()`, `mutex_new()`, `channel_new()`,
`thread_empty()`, `tcp_listener_new()`, `tcp_stream_new()`, `udp_socket_new()`, `ipv4_new(a,b,c,d)`, `tls_client_new()` (all
1:1:1; generic constructors infer their type arguments from the
`let` annotation, turbofish still accepted). Allocator:
16-byte header per block, `std_free` validates magic (double-free/
foreign pointer returns -1), exact-size free bins for common rounded
sizes (16..16384, cells 528..543, O(1) pop/push) plus free-list
reuse with zeroing for other sizes (best fit
within 2x+64, scan bounded at 32), small blocks bump inside a
256 KiB brk chunk, large blocks (>= 64 KiB) direct brk so
`std_extend` can grow in place, large top blocks (>= 256 KiB)
shrink brk on free; vec/string/map grow frees the old buffer.
Limits: no splitting/coalescing, header costs 16 B/block, chunk
retains up to 256 KiB, runtime cells 0-3 are allocator-owned.
Std owners implement Drop (Vec/Map/String/Box/Atomic/Mutex free,
Thread detaches, Channel closes, Tcp*/UdpSocket/TlsClient close fd), so explicit
`*_free` is optional. Net: blocking IPv4 in std, all names 1:1:1.
TCP (`TcpListener`/`TcpStream`, listen/accept/connect/send/
recv/close). UDP: `UdpSocket` bind/port/connect/
send_to/send_to_bytes/recv_from/send/send_bytes/recv/
set_timeout_ms/close with `&Ipv4Addr` + port (sendto EPERM
sandbox fallback: temporary connect+send+disconnect, re-bind).
DNS: A-record only over UDP — query builder,
compression-aware response parser, fake-server response
builder, resolver via /etc/resolv.conf first IPv4 nameserver
or explicit server (700 ms, 2 attempts); no AAAA/CNAME
chasing/TCP retry/search domains/cache/DNSSEC (AAAA + IPv6 in the TLS/net path). TLS
(wire helpers + native client + complete): verified TLS 1.3 + TLS 1.2 session, trilingual — `tls_connect` (system CA),
`tls_connect_ca` (explicit CA file, dotted-quad IP SAN),
`tls_connect_host`/`tls_connect_host_ca` (DNS A + hostname
verification), `tls_send`/`tls_send_bytes`/`tls_recv`
(appends plaintext)/`tls_error`/`tls_close`, plus `net` options client `tls_*` (session resumption,
client certificate, OCSP policy, negotiated
version/suite/group, trilingual); BN
`টিএলএস_যোগ*`/`টিএলএস_পাঠাও`/`টিএলএস_নাও`/`টিএলএস_বন্ধ`,
Banglish `tls_jog*`/`tls_pathao`/`tls_nao`/`tls_bondho`
(1:1:1). TLS 1.3 suites AES-128-GCM-SHA256,
AES-256-GCM-SHA384, ChaCha20-Poly1305-SHA256; groups
x25519/secp256r1/secp384r1/x448; HelloRetryRequest, PSK
resumption (early data never sent), client certificates,
OCSP stapling; TLS 1.2 six ECDHE AEAD suites with EMS
required, downgrade sentinel rejected; IPv6 + DNS AAAA.
X.509 chain/hostname/IP-SAN/validity verification (system
bundle or explicit CA; PEM or DER), RSA-PSS
(sha256/384/512) + ECDSA P-256/P-384 CertificateVerify.
No revocation fetching (stapled OCSP + CRL helpers only),
no CT/policy/Ed25519 certificates. Private-key paths use
source-level fixed-iteration/arithmetic-select hardening (not a
machine-checked side-channel proof; compiler/CPU division, cache,
power/EM and speculation remain residual risks). Unsupported
servers fail closed, never plaintext. `tls_probe` stays an unauthenticated
wire-format helper — never send secrets through it.

JSON (`std/json.prr`, in `use std;`): flat arena DOM —
`Json`/`জেসন`/`jeson`, `json_parse`/`জেসন_পড়ো`/`jeson_poro`
(+ `json_parse_string` for an owned `String` body), nodes by
i64 index (-1 invalid), kinds 0 null / 1 bool / 2 int /
3 float / 4 string / 5 array / 6 object, `json_get`/`json_at`/
`json_len`, `json_as_int` (strict int) / `json_as_float` /
`json_as_bool` / `json_as_string` (append copy-out),
`json_stringify` (compact, escaped). Integral numbers stay
i64 (min included), others f64; float parse is naive decimal
and stringify 15 significant digits, neither correctly
rounded/shortest — exact decimals belong in JSON strings.
Depth cap 128, node cap 1,000,000, malformed input returns
false with `json_error_pos`; `\uXXXX` incl. surrogate pairs
(lone surrogate -> U+FFFD); duplicate keys: first match; no
builder API. HTTP (`std/http.prr`): HTTP/1.1 client,
`HttpRequest`/`HttpResponse` (এইচটিটিপি_অনুরোধ/উত্তর,
http_onurodh/http_uttor) — request struct because argument
words cap at 6 (§11) and `&str` costs 2; setters for
path/headers/body/port/post/tls, `http_execute(req, host,
resp)`, `http_get`/`https_get` convenience; plain TCP
(dotted-quad or DNS A) or HTTPS over verified `TlsClient`
(system CA + hostname; host should be a DNS name). Custom
headers are `\n`-separated lines (the client emits CRLF) — auth goes there
(`X-MBX-APIKEY:`, `Authorization:`). Responses: status,
case-insensitive first-match header lookup, body;
Content-Length and chunked decoding, interim 1xx skipped,
`Connection: close`; HTTP error status is still success,
false = transport/parse failure. Limits: no redirects,
cookies, compression, auth helpers or timeouts (blocking),
no plain-HTTP IPv6, 16 MiB response / 64 KiB header caps.
`tcp_send_bytes`/`টিসিপি_বাইট_পাঠাও`/`tcp_bait_pathao` added
to net for binary-safe TCP send.

SQLite (`std/sqlite.prr`, in `use std;`): native database
engine in Pirbaba itself — no libsqlite3, no extern, `use std;`
stays static. Real SQLite file format: databases written here
open in real sqlite3 (`PRAGMA integrity_check` ok) and
sqlite3-created databases open/query/update here; proven both
directions by `tests/sqlite_interop.sh` when sqlite3 exists.
Types: `SqliteDb`/`এসকিউলাইট_ডিবি`/`sqlite_dibi`,
`SqliteRows`/`এসকিউলাইট_সারি`/`sqlite_sari`;
`sqlite_open`/`এসকিউলাইট_খোলো`/`sqlite_kholo` (+
`sqlite_open_string` for an owned `String` path, `":memory:"`
supported), `sqlite_exec`/`এসকিউলাইট_চালাও`/`sqlite_chalao`
(+ `sqlite_exec_string`; multiple statements, Ok = total
affected/selected rows), `sqlite_query`/`এসকিউলাইট_খোঁজো`/
`sqlite_khojo` (exactly one SELECT into `SqliteRows`),
`sqlite_close`, `sqlite_error_code`, `sqlite_error` (append),
`sqlite_last_insert_rowid`, `sqlite_changes`, row accessors
`sqlite_rows_count/cols/col_name/kind/is_null/int/float/text`
(kinds 0 NULL / 1 INTEGER / 2 REAL / 3 TEXT / 4 BLOB; text
appends). Errors are `Result<i64, i64>` with SQLite-style
codes (1 SQL, 8 readonly/unsupported schema, 10 I/O,
11 corrupt, 14 cannot open, 19 constraint, 20 datatype,
21 misuse); malformed SQL/files return errors, never trap.
SQL subset: CREATE TABLE [IF NOT EXISTS] (column types +
affinity, single-column INTEGER PRIMARY KEY [AUTOINCREMENT],
NOT NULL, DEFAULT literal), DROP TABLE [IF EXISTS],
INSERT [INTO] ... VALUES (...), (...) / DEFAULT VALUES,
SELECT *|cols|rowid [AS alias] FROM t [WHERE expr]
[ORDER BY col|ordinal|alias ASC|DESC NULLS FIRST|LAST]
[LIMIT n [OFFSET m] | LIMIT m, n], UPDATE ... SET col =
literal|DEFAULT [WHERE], DELETE FROM t [WHERE],
BEGIN/COMMIT/END/ROLLBACK. WHERE: comparisons (=, ==, !=, <>,
<, <=, >, >=), IS [NOT] NULL, IS [NOT], [NOT] BETWEEN,
[NOT] IN (literals), [NOT] LIKE (%/_ , ASCII case-fold),
NOT/AND/OR/parentheses, three-valued NULL logic, SQLite type
ordering and affinity coercion. Literals: decimal/0x
integers (overflow -> REAL), reals, 'text' ('' escape),
X'blob', NULL/TRUE/FALSE. Model: whole database in memory;
each autocommit mutation rewrites the whole file atomically
(temp + fsync + rename), BEGIN..COMMIT persists once — batch
writes in a transaction. No journal/WAL/locking: single
process only, WAL-mode files refused. NOT supported:
indexes/triggers/views/virtual tables (SELECT on plain tables
still works, all writes refused so nothing is silently
dropped), WITHOUT ROWID, STRICT, composite/non-INTEGER
PRIMARY KEY, UNIQUE, CHECK, foreign keys, generated columns,
non-BINARY collation, JOIN, GROUP BY, aggregates, subqueries,
DISTINCT, arithmetic/functions/CAST in expressions, ALTER,
PRAGMA, VACUUM, ATTACH, savepoints, UTF-16, auto-vacuum or
reserved-space writes. Caps: 256 MiB file, 1,000,000
rows/table, 2,000 columns, 10,000 tables, 16 MiB per
text/blob value, 1 MiB SQL. Float text is 15 significant
digits, may differ from sqlite3 in last digits.

Environment, terminal, processes (`std/env.prr`, `std/process.prr`,
in `use std;`, Linux x86-64 only, 1:1:1): `env_get`/`পরিবেশ_নাও`/
`poribesh_nao(name, &mut String) -> bool` (replaces out),
`env_set`/`পরিবেশ_বসাও`/`poribesh_bosao`,
`env_remove`/`পরিবেশ_মুছো`/`poribesh_muchho` (true = was present),
`env_has`/`পরিবেশ_আছে_কি`/`poribesh_achhe_ki`,
`env_get_ptr`/`পরিবেশ_নাও_ঠিকানা`/`poribesh_nao_thikana(name_ptr,
name_len, &mut String) -> bool` and `env_has_ptr`/
`পরিবেশ_আছে_কি_ঠিকানা`/`poribesh_achhe_ki_thikana(name_ptr,
name_len)` (same overlay-first lookup for a name held as raw
ptr/len bytes; the caller must pass a ptr readable for name_len
bytes — a null ptr or non-positive length is false),
`env_overlay_state`/`পরিবেশ_স্তর_অবস্থা`/`poribesh_stor_obostha(name)
-> i64` and its `_ptr`/`_ঠিকানা`/`_thikana` form (0 = base decides,
1 = set override, 2 = removed tombstone), and `env_generation`/
`পরিবেশ_প্রজন্ম`/`poribesh_projonmo() -> i64`, bumped on every
successful set/remove so a library can validate its own cached
`env_vars` snapshot without std internals (CL16/CL37),
`env_count`/`পরিবেশ_গণনা`/`poribesh_gona`,
`env_vars`/`পরিবেশ_সব`/`poribesh_sob(&mut Vec<String>)` (merged
`NAME=value` entries), `home_dir`/`বাড়ির_পথ`/`barir_poth` (HOME),
`temp_dir`/`অস্থায়ী_পথ`/`osthayi_poth` (TMPDIR else `/tmp`).
The base environment is read from `/proc/self/environ` per lookup
(the runtime exposes no envp); set/remove maintain a process-local
overlay consulted first and passed to children spawned through
`std/process` — they do not rewrite `/proc/self/environ`, the
parent, or raw fork/exec children. Names must be non-empty without
`=`/NUL; values are bytes without NUL. Terminal:
`is_terminal`/`টার্মিনাল_কি`/`terminal_ki(fd)` (ioctl TCGETS),
`stdin_is_terminal`/`ইন_টার্মিনাল_কি`/`in_terminal_ki`,
`stdout_is_terminal`/`আউট_টার্মিনাল_কি`/`aut_terminal_ki`,
`stderr_is_terminal`/`ভুল_টার্মিনাল_কি`/`bhul_terminal_ki`,
`terminal_width`/`টার্মিনাল_প্রস্থ`/`terminal_prostho(fd)` and
`terminal_height`/`টার্মিনাল_উচ্চতা`/`terminal_uchchota(fd)`
(TIOCGWINSZ, 0 = not a terminal/unknown). Processes (fork/execve/
wait4, never a shell): `process_run`/`প্রক্রিয়া_চালাও`/
`prokriya_chalao(prog, &Vec<String> args, &mut String out)`
captures stdout (appended; stdin is /dev/null),
`process_run_input`/`প্রক্রিয়া_ইনপুট_চালাও`/`prokriya_input_chalao`
feeds a `String` to stdin while capturing (poll loop, SIGPIPE
ignored-and-restored during the write side),
`process_status`/`প্রক্রিয়া_অবস্থা`/`prokriya_obostha` inherits
stdio, `process_spawn`/`প্রক্রিয়া_শুরু`/`prokriya_shuru` and
`process_spawn_capture`/`প্রক্রিয়া_ধরে_শুরু`/`prokriya_dhore_shuru`
fill a `Child`/`সন্তান`/`shontan` for `child_pid`/`সন্তান_পিড`/
`shontan_pid`, `child_read`/`সন্তান_পড়ো`/`shontan_poro`
(chunked append, Ok(0) = EOF), `child_kill`/`সন্তান_মারো`/
`shontan_maro`, `child_wait`/`সন্তান_অপেক্ষা`/`shontan_opekkha`,
`process_exit`/`প্রক্রিয়া_বের_হও`/`prokriya_ber_hao(code)` terminates
the whole process via exit_group (231) with the exact code a
parent/timeout observes, even with live worker threads; raw
`syscall(60, ...)` is thread-exit only and must not be used as a
process exit (CL42). Drops do not run on process_exit.
All return `Result<i64, i64>`: Ok is the exit code 0..255 or
128+signal; Err is -errno (exec failure reported via a
close-on-exec error pipe, child reaped). A prog without `/` is
searched in the merged PATH (default `/usr/local/bin:/usr/bin:/bin`
when unset; empty element = cwd); argv[0] is prog as given;
arguments are verbatim bytes (NUL rejected). Dropping an unwaited
Child closes its pipes and waits. No cwd/env-per-child override,
no stderr capture, no process groups/sessions, signal
dispositions inherited.

## 8. Threads

`thread_spawn(worker, arg)` is a compiler form with a derived
Send/Sync check: worker must be a safe fn defined before
use whose single parameter is a scalar (i64/bool/f64), `&T` where
`T: Sync` (so `&Atomic`, `&Mutex`, `&Channel`, `&i64` and
`&SyncStruct` accept; `&Cell<T>` and structs holding raw pointers
or Cells reject), returning i64. `&mut T` and raw-pointer
parameters reject (no scoped threads).
`thread_spawn_sized(worker, arg, stack_bytes)`/
`সুতা_চালু_আকার`/`suta_chalu_akar` is the same form with an
explicit stack size (clamped 64 KiB..64 MiB, page-rounded).
Every thread stack sits above a PROT_NONE guard page (default
1 MiB): overflow traps with SIGSEGV instead of corrupting the
control block or hanging (CL44; no diagnostic handler yet).
`thread_local_get`/`সুতা_স্থানীয়_নাও`/`suta_sthanio_nao(slot)` and
`thread_local_set`/`সুতা_স্থানীয়_বসাও`/`suta_sthanio_bosao(slot, v)
-> old` give 8 zero-initialized per-thread i64 slots (main thread
included; process-global fallback under a foreign libc start).
`std/thread.prr`: Thread join/detach/yield/sleep_ms (clone+futex
under the own `_start`, 1 MiB stack; under a foreign libc start
workers spawn as real pthreads via weak pthread symbols — R35:
clone+SETTLS pointed worker FS at the control block, so libc TLS
(malloc tcache/errno/canary) read garbage and concurrent
`dl_call` into libc/PCRE2 segfaulted; pthread workers get a
genuine libc TLS block and stack, sized by
`thread_spawn_sized`), Atomic (seq-cst intent on x86-64), futex Mutex,
bounded MPMC i64 Channel (blocks full/empty, close wakes both,
drains then `None`). Allocator is spinlock-guarded. Limits: detach
leaks, mutex owner-checked (non-owner unlock and owner relock
return false; fields still public/forgable), no scoped threads/
generic payload (closures:, §8a).

Sharing state with workers (proven patterns,
`tests/cases/thread_share_{en,bn,banglish}.prr`, both compilers):
the worker takes exactly one argument, so bundle everything
shared into one Sync struct and pass `&bundle` — read-only
config scalars plus `Atomic`/`Mutex`/`Channel` fields in any
order (e.g. parallel search: `struct Shared { limit: i64,
counter: Atomic, results: Channel }`, workers
`atomic_fetch_add(&s.counter, 1)` and `channel_send(&s.results,
n)`; a `Mutex`+`Atomic` bundle guards a read-modify-write
total). Direct `&Atomic`/`&Mutex`/`&Channel`/`&i64`/`&String`
(read-only bytes) workers also accept. Per-worker clone needs
no sharing at all: pass a scalar index and let each worker
build its own Vec/String/file handle locally, returning an i64
summary (or sending results over a shared Channel). `static
mut` (§8b) is reachable from a worker inside `unsafe`; that is
sound only with external synchronization — one writer plus
`thread_join` before the read, or an Atomic/Mutex ordering
every access — otherwise it is a data race exactly like Rust
`static mut`, and only i64/bool statics exist. Rejected with
the Send/Sync diagnostic: `&mut T` (including `&mut Bundle`),
`&Cell<T>`, structs holding raw pointers or Cells, unsafe
workers, closures/fn values, and struct/Vec/String by value
(`&Vec<T>` also rejects). Honest limits: no scoped threads, so
the `&T` argument is not lifetime-checked against join/detach —
the caller must join every worker before the shared value is
freed, moved or mutated, and detach with a live `&T` argument
is a use-after-free the compiler will not catch; channel
payload is i64 only (send indices/offsets, keep bulk data in
the bundle or per-worker); an i64 argument can still carry a
forged pointer by convention.

## 8a. Async/await (stackless )

`async fn name(scalar params) -> scalar { body }` (all spellings,
<= 6 scalar params): calling it is lazy, returns `Future<T>` with
arguments copied to a heap state env; the body does not run until
polled. `await expr` (async fns only) and `block_on(expr)` (sync)
consume a `Future<T>`/`Task<T>` and yield `T`.
`spawn_task(future) -> Task<T>` enqueues the future as a task on
the local executor (not a thread; use `thread_spawn` for threads);
it runs when the executor is driven by `block_on` or by an awaiting
task, and may never run if never driven. `ready_task(v)`,
`sleep_task(ms) -> Future<i64>` (timer, returns ms),
`yield_task() -> Future<i64>` (0, wakes itself and suspends once).

Cancellation/select (deep + N-way ):
`cancel_task(task) -> i64` (`kaj_batil`/`কাজ_বাতিল`) cancels a
spawned `Task<T>` without consuming it: returns 1 if newly
cancelled, 0 if already completed or cancelled. A cancelled task
is never polled again — ready-queue entries are skipped, sleep
timers are disarmed, and waiters are woken immediately — so its
remaining body (including after a sleep/yield suspension) never
runs. Cancellation is deep: it propagates to the spawned child
task the cancelled task was awaiting, through nested async
futures and through every arm of an awaited select, recursively;
a select loser future/task is likewise deep-cancelled (its own
awaited spawned child included), and an abandoned sleep arm's
timer is disarmed. `block_on`/`await` on a cancelled task yields
the sentinel `-1` (for `bool`/`f64` tasks the same all-ones word,
i.e. `true`/NaN bits; prefer checking the `cancel_task` return).
Cancelling a completed task is a no-op and its value stays
available. `select2(a, b)`, `select3(a, b, c)` and
`select4(a, b, c, d) -> Future<T>` (`bachai2/3/4`,
`বাছাই২/৩/৪`) consume 2/3/4 `Future<T>`/`Task<T>` of the same `T`
(mixing allowed): each poll polls the arms in order, the first
Ready wins (earliest arm wins ties) and every loser is
deep-cancelled before the winner's value returns. Use via
`await selectN(..)` inside async or `block_on(selectN(..))` in
sync code; works over ready/yield/sleep futures and spawned
tasks. If the winner is an already-cancelled task, select yields
`-1` and still cancels the losers. Dropping a `Future<T>`/
`Task<T>` let local cancels it deeply: scope exit, return,
break/continue, `?`, overwrite assignment and panic unwinding
all run the cancel if the value was not moved out (await/
block_on/spawn/select/return move it); `forget(task)` detaches
instead — the task keeps running. A conditional move therefore
cancels exactly on the path that did not consume it.

Closure capture: a closure literal captures each enclosing
local its body names (<= 32 captures, <= 4 borrow targets). The mode
is chosen from body use. Read-only Copy scalars snapshot by copy.
Read-only composite values (struct/enum/tuple/array/`String`/`Vec`/
`Option`/`Result`/...) are shared captures: the closure value holds a
shared borrow of the source, so several shared closures may coexist
and the source stays readable, but mutating or mutably borrowing the
source while such a closure is live is a borrow error. A capture the
body mutates — assignment or compound assignment to the capture or a
field/index chain, or an `&mut name` use such as
`vec_push(&mut v, x)` — is an `&mut` capture: the source must be
`mut`, the closure holds the exclusive borrow, and mutations are
written back on every exit, visible after the call and across calls.
Capturing a `&T`/`&dyn`/slice value copies the reference and holds a
shared borrow of its target; capturing a `&mut T`/`&mut dyn`/
`&mut [T]` moves the holder into the closure (later use of the holder
is use-after-move) and mutations through it are visible. A move
closure, spelled `move |...| -> T { ... }` in English,
`sorano |...| -> T { ... }` in Banglish and
`সরানো |...| -> T { ... }` in Bangla (`choluk`/`চলুক` is already
`continue`), takes ownership of every capture: composite sources are
moved (borrow-checked, drop suppressed at the source), the value
lives in the heap env, mutations persist across calls, and the
closure may escape by return. Fn/Future/Task values capture only in
move closures. Returning or assigning to an outer scope a closure
that captures a local by reference is a dangling-borrow error
(capturing a reference parameter's pointee may return). Moving a
droppable capture out of the closure body is rejected. Limits:
mutation through a method call (`v.push(x)` style) is not detected
as `&mut` capture — use the `&mut name` function form or a move
closure; passing a by-reference-capturing closure as a call argument
keeps its borrows registered for the rest of the function
(conservative, no lifetimes in fn types); the env is arena memory
(never freed) and a captured droppable value is not dropped when the
closure dies. Capture of type parameters, `Self`/projection
references and other unrenderable types is a trilingual closure
error.

Stackless model: every future is polled as
`poll(state, waker) -> Ready(value) | Pending`. An async fn body is
a heap state machine: at each `await` it stores the child future,
spills its frame/locals to the heap env and returns Pending; the
executor ready queue + timer list wake it (yield self-wake, sleep
deadline, task completion) and resume dispatch restores the frame
and re-polls the child. Tasks interleave deterministically on the
driving thread; sleep does not block other tasks. A live borrow
across `await` is a compile error (frame address changes between
polls). Limits: no user-visible poll/waker API; deep cancellation
follows only the currently-awaited child/select arms — a spawned
task held in a local but not currently awaited is not reached by
cancelling its parent (it is reached by dropping that local, if
the parent body itself runs to scope exit; a cancelled parent's
locals do not drop), temporaries/parameters/struct fields holding
a Future/Task do not drop-cancel, select is 2/3/4-way only (no
variadic form, no timeout combinator);
env/task memory is arena (never freed, 8512 bytes per async
future); a task that can never be woken traps 101 in `block_on`
instead of hanging; async fns scalar-only, not
generic/method/trait/unsafe/inline; fn/Future/Task cannot be
payloads/fields/array elements/generic arguments/references.

## 8b. Macros, attributes, cfg, visibility, const

Implemented as a checked textual preprocessor in both compilers,
running after module splice, segment by segment (file-origin ids
preserved, so `priv` field/item checks keep working). Definitions
from an imported file are usable after its `use`. All keywords and
diagnostics are trilingual 1:1:1 (§1 table).

- **Macros**: `macro name { ($a, $b) => { body }; ($a) => { body } }`
 or `macro_rules! name { ($x:expr) => { body } }` (fragment
 specifiers accepted and ignored). Invocation `name!(args)` selects
 an arm by argument count (<= 4 params/args), substitutes `$param`
 verbatim, and rescans the expansion (nesting depth <= 32).
 Hygiene: before substitution, macro-introduced locals are
 gensym-renamed (`__hyg<n>_<name>`, both compilers) — `let`/`mut`
 bindings including tuple/struct/variant patterns and let-else,
 match-arm pattern bindings (guard and arm included), and closure
 parameters. Renaming is scope-aware: a `let` binding activates
 after its terminating `;` (its RHS still reads the caller name),
 shadowing and sibling scopes get distinct gensyms, and nested
 macro expansions rename independently. Argument text is never
 renamed, so `$param` stays caller-scoped: a macro defining `tmp`
 cannot capture or clobber a caller `tmp`, and an argument naming
 `tmp` reads the caller's. Field names, path segments, macro
 invocation names, strings and comments are not renamed. Limits:
 item/fn names, fn parameters and generic parameters introduced by
 a macro are not renamed (no labels exist in the language);
 capitalized/Bangla bare pattern names are treated as unit
 variants; caps are 384 bindings and a 96KiB body per expansion
 (preprocessor-too-large error past that). Define before use;
 unknown macro, wrong arity, duplicate definition, or a definition
 inside a function is a compile error. Statement macros rely on
 the invocation site's `;`.
- **Attributes**: `#[...]` before a top-level item only (inside a
 function is an error); stacked attributes merge. Known:
 `derive(...)`, `cfg(...)`, `inline` (same as the `inline` prefix,
 fn only), `allow(ident, ...)` (validated, no-op). Unknown
 attributes are compile errors.
- **Derive**: `#[derive(Clone, PartialEq, Debug)]` on a non-generic
 struct generates a real inherent impl with all three method
 spellings (`clone`/`klon`/`ক্লোন`, `eq`/`soman`/`সমান`,
 `debug`/`dibag`/`ডিবাগ`). Clone is fieldwise copy (nested struct
 fields via their own `.clone()`, which must also derive Clone);
 PartialEq is fieldwise `!=` (`&str` bytewise, nested via `.eq()`);
 Debug prints `Name { field: value, ... }` to stdout and returns
 `i64` 0 (f64 prints 6 fractional digits). Derivable field types:
 i64/bool/f64/`&str`/raw pointer/registered struct (enum fields
 Clone only). Derive on an enum, a generic struct, or with an
 unknown name is a compile error.
- **cfg**: `#[cfg(cond)]` includes or excludes the whole following
 item; `cfg!(cond)` is a bool expression anywhere, including const
 context. Conditions: `key`, `key = "value"`, `not(...)`,
 `all(...)`, `any(...)`. Keys: `target_os`
 (linux/windows/macos), `target_arch` (x86_64/arm64/wasm32),
 `target_family` (unix/windows), `debug_assertions`, `test`,
 `feature = "..."` (the last three are always false in this
 slice). Unknown key/value is a compile error. cfg cannot gate
 `use`/`mod` (splice happens first). The stage1 target-subset
 backend (arm64/wasm/windows/macos) does not preprocess yet.
- **Visibility**: `pub` before fn/struct/enum/trait/impl/const/
 macro/inline/async/unsafe/decl and struct fields is an explicit
 public marker (default visibility is already public; `pub use` /
 `pub mod` are rejected, no re-export). `priv` before
 fn/struct/enum/const/macro (incl. `priv inline/async/unsafe fn`,
 `priv const fn`, derive structs) makes the item file-private:
 other files get unknown-name. `priv main`, `pub priv`, and
 misplaced `pub`/`priv` are compile errors. Field `priv` keeps
 its meaning; field `priv_pkg`/`package_gopon`/`প্যাকেজ_গোপন`
 is package-private (§4) and has no item form.
- **Const items**: `const NAME: i64|bool = expr;` (type optional)
 is evaluated at compile time and substituted as a literal after
 its definition. **Const fn**: `const fn f(params) -> i64|bool`
 with i64/bool params (<= 6); the body is interpreted at compile
 time (let/assign/compound-assign/return/if-else/while/break/
 continue) and also emitted as a plain runtime fn, so the body
 must be valid runtime code too. Const expressions: literals
 (ASCII/Bangla/mixed digits), `true`/`false`, earlier consts,
 const-fn calls (recursion depth <= 128), `cfg!(...)`, unary
 `-`/`!`/`+`, and `+ - * / % == != < <= > >= && || & | ^ << >>`
 with short-circuit `&&`/`||`. Non-const names/calls, type
 mismatch, overflow, division by zero, bad shifts, and duplicate
 const/const-fn names are compile errors. Const names are
 reserved after definition: shadowing one with a local is an
 error, and substitution is not block-scoped.
 **Mutable globals**: `static mut NAME: i64|bool = const-expr;`
 (`sthayi bodlano` / `স্থায়ী বদলানো`), top-level only, at most 64,
 const initializer only. Reads and `NAME = expr;` assignment
 statements desugar to generated unsafe accessors over a lazily
 mapped page, so access outside `unsafe` is a compile error and
 the name cannot be shadowed. No `&NAME`, field/method access or
 non-scalar statics; thread sharing is racy like Rust
 `static mut` unless the program synchronizes (std Atomics are
 the safe concurrent option). Not supported in the target subset,
 Miri subset or prebuilt packages.

## 8c. Panic unwind

`panic(value)` / `panic!(value)` (all spellings, payload i64,
`panic()` = payload 0) prints a trilingual message to stderr
(`EN: panic: N` / `BN: প্যানিক: N` / `Banglish: panik: N`, even
when caught), then unwinds: every live `defer` and Drop cleanup
on the current thread runs LIFO across frames, interleaved by
registration order, down to the nearest enclosing `catch_unwind`
on the same thread. `catch_unwind(f)` (all spellings) calls the
`fn() -> i64` value `f` and returns `Result<i64, i64>` —
`Ok(value)` on normal return, `Err(panic_value)` after unwinding.
Cleanup outside the catch (caller frames) stays live and runs on
its normal path. With no enclosing catch, all same-thread cleanup
runs and the process exits 101. A second panic during unwinding
with no newer inner catch aborts immediately with exit 101,
skipping remaining cleanup; a panic inside cleanup that is caught
by an inner `catch_unwind` inside the deferred/drop function is
allowed and the outer unwind then continues. Both compilers
implement this identically; programs that never name
panic/catch_unwind pay no cleanup-registration cost. When they do,
cleanup nodes live on a per-thread FS-TLS stack (main block in bss,
worker block in the thread control page; tid cached in TLS, no
gettid syscall, lock, or allocator traffic per registration);
under a foreign (libc) start, where FS is libc TLS, the runtime
falls back to the global locked cleanup list.
`panic!(...)` is the builtin, not a macro invocation (§8b
preprocessor passes it through; a macro body may expand to it);
`panic`/`catch_unwind` (all spellings) are reserved names —
macro/const definitions using them are rejected.

Limits: arithmetic/bounds traps and the `trap()` builtin remain
abort-style exit 101 — they do not unwind and are not catchable.
Panic is an i64-typed expression, not a never type (bool/struct
contexts reject it). Uncaught panic in a worker thread exits the
whole process 101 (no per-thread panic death). Panic across an
async suspension/task boundary is unsupported: defer/drop live
across `await` may unwind through a stale frame, and catching
around `block_on` may leave executor task state stale. A `defer`
referencing a name shadowed later in the same block reads the
shadow slot if panic fires before the shadow declaration executes
(existing cleanup re-parse behaviour). Defer arguments evaluate
at cleanup time with current frame values; moved/revived state is
checked at cleanup-generation point, not the panic point.

## 8d. FFI C interop

- Import: `extern "C" { fn name(p: T, ...) -> T; ... }` or the
 single form `extern "C" fn name(...) -> T;`. Banglish
 `bahir "C" { kaj ...; }`, Bangla `বাহির "C" { কাজ ...; }`.
 Only the `"C"` ABI string is accepted. Imported functions are
 unsafe to call: a call outside an unsafe context is the unsafe
 diagnostic (§5). An optional `unsafe`/`onirapod`/`অনিরাপদ`
 before `fn` is accepted and changes nothing.
- Export: `[pub] extern "C" fn name(...) -> T { body }`
 (`prokashyo bahir "C" kaj`, `প্রকাশ্য বাহির "C" কাজ`) defines
 a Pirbaba function also callable from C under its raw name
 (`.globl`, no mangling; the `#[no_mangle]` equivalent).
 `priv` extern is rejected.
- Names must be ASCII C identifiers `[A-Za-z_][A-Za-z0-9_]*`
 and not a Pirbaba keyword in any language. Importing a name
 twice, defining a Pirbaba body for an imported name, or
 exporting a generic/async function is an FFI diagnostic.
- Types (params and return): `i64`, `bool`, `f64`, narrow
 scalars `i8/i16/i32/u8/u16/u32/u64/usize/isize/char/f32`
 (all spellings), `c_char`/`c_akkhor`/`সি_অক্ষর` (LC7: an
 alias for `i8`, signed on x86-64 Linux like C `char` there;
 not a distinct type, and not the Unicode-scalar `char`),
 `*const T`, `*mut T`, `&T`/`&mut T` to a
 scalar or struct, `&str`, a function-pointer type
 `fn(P...) -> R` (LC5, below), and unit `()` as a return
 type only (LC2: C `void`; no return annotation still
 defaults to `i64`). Imports take at most 8 declared
 argument words (`&str` and `fn` values are 2 internal
 words; e.g. `glReadPixels` with 7 params); exports stay at
 6 argument words, while internal Pirbaba functions take up
 to 12 (CL14 stack args). Rejected with the FFI diagnostic:
 struct/enum/Option/Result/dyn/Future/array/tuple/slice by
 value (LC6/LC8 open: no struct-by-value, no union, no
 flexible array members), generic parameters, `Self`, any
 ABI other than `"C"`, and a `long double` type (LC17 open:
 no `doshomik80` spelling yet, the libm `*l` family stays
 unbindable).
- Varargs imports (LC1): a trailing `...` after at least one
 declared parameter, `fn c_vsum(n: i64, ...) -> i64;`
 (printf/scanf/ioctl/open shape). A call passes the declared
 arguments plus extras, at most 12 argument words in total.
 Extras must be one-word scalar/pointer/reference values;
 `f32` extras are promoted to `f64` (C default promotions),
 float extras go in xmm registers with AL set accordingly,
 integer extras past r9 go on the stack. `&str`, struct and
 fn-value extras are rejected. Varargs exports are rejected
 (a Pirbaba function cannot receive C varargs).
- Renaming (LC3): `#[link_name = "sym"]` (Banglish
 `#[linko_nam = "sym"]`, Bangla `#[লিংক_নাম = "sym"]`) before
 an import inside the block, before a single import, or
 after `extern "C"` before an export, binds the Pirbaba name
 to a different C symbol:
 `#[link_name = "memcpy"] fn c_memcpy(...)` reaches glibc
 `memcpy` while the Pirbaba `memcpy` builtin stays usable,
 and an export's `.globl` label is the link symbol. The
 symbol must be an ASCII C identifier. This is also the
 remedy when a C name collides with a builtin, a std global
 (LC10) or a Pirbaba struct of the same name (LC12): there
 is still one global namespace, so bind under another
 Pirbaba name; the FFI diagnostic says so.
- Function pointers (LC5): `fn(P...) -> R` as an extern
 param or return type is a C function pointer. The
 signature is at most 3 params, integer/pointer-word types
 only (no float params/return, return may be `()`).
 Outbound (import param, export return) a Pirbaba fn value
 — plain fn or capturing closure — is converted to a
 dynamically generated C-callable stub that supplies the
 captured environment; one 4 KiB page is mmap'd per
 conversion and leaked (never freed, so stored callbacks
 like pthread_create/qsort comparators stay valid for the
 process lifetime). Inbound (export param, import return)
 the C pointer becomes a fn value whose calls go through a
 static trampoline. `fn_addr`/`call_ptr*` remain the raw
 bridge: a plain Pirbaba fn's label takes integer/pointer
 arguments in rdi/rsi/rdx/rcx/r8/r9 (env first for
 `call_ptr2/3`) and returns in rax, preserves callee-saved
 registers, and must be entered with a C-conforming stack
 (rsp % 16 == 8 at entry, as after a C `call`); Pirbaba
 frames use unaligned-safe xmm spills, so no stronger
 alignment is required. Contracts that are defined by
 documentation, not enforced (LC15): the environment of a
 closure handed to C must outlive every C call of it (no
 scoped-thread or lifetime checking; a single global
 dispatch slot per pthread_once/key-destructor/signal
 handler is the caller's problem to serialize), a signal
 handler runs signal-masked (alternate stack under
 SA_ONSTACK) and Pirbaba code in a handler may only do
 async-signal-safe work — allocation, locks and panic
 inside a handler are undefined, and `pthread_cancel`
 forced unwind does not run Pirbaba `defer`/drop across
 Pirbaba frames.
- Extern statics (LC9): `static name: T;` inside an extern
 block, or `extern "C" static name: T;` (spellings
 `sthayi`/`স্থায়ী`, optional `mut`, optional `link_name`),
 binds a C global variable (`stdout`, `environ`, `optind`).
 Reads, writes, `&name` and `&mut name` work like
 `static mut` and are unsafe-only; the address is loaded
 GOT-relative, so the build routes through `cc`. Scalar
 types only (word/pointer, `bool`, `f64`, `f32`, narrow
 ints, `c_char`); narrow statics keep their declared type,
 so assign/compare with a cast (`c_flag = cast::<i32>(-7)`).
 Compound assignment (`x += 1`) does not rewrite, same as
 `static mut`. Thread-local C variables are not supported
 (no TLS spelling); `errno` stays via `__errno_location`.
- `f32` bitcast guarantee (LC21): `f32_bits`/`doshomik32_bit`/
 `দশমিক৩২_বিট` always returns the binary32 pattern,
 regardless of where the `f32` came from — an extern `f32`
 result (glibc `sinf` leaves the f64 pattern in the upper
 half of xmm0) bitcasts to the f32 bits, never the f64
 bits. The internal `f32` word is low-32-bits, upper zero,
 at every boundary.
- ABI: SysV AMD64 through a generated thunk per import/export.
 Integer/pointer/`bool`/narrow args use rdi/rsi/rdx/rcx/r8/r9
 with further integer words on the stack (SysV stack args),
 `f64`/`f32` use xmm0..xmm7 with independent counters (mixed
 signatures work), AL = number of xmm args (capped at 8). Narrow ints and `bool` are extended
 to 64 bits at the boundary (sign for signed, zero for
 unsigned/`bool`/`char`). `&str` crosses as ptr+len in two
 consecutive integer registers, i.e. C
 `struct pirbaba_str { const char *ptr; int64_t len; }` by
 value, for both params and return. String literals are
 NUL-terminated, so `cast::<*const u8>(str_ptr(s))` is a C
 string. C mapping for headers: `i64`->`int64_t`,
 `bool`->`_Bool`, `f64`->`double`, `f32`->`float`,
 `u8`->`unsigned char`, other narrow ints -> `stdint.h` types,
 `usize`->`size_t`, `isize`->`ptrdiff_t`, `char`->`uint32_t`,
 `c_char`->`char`, `()` return->`void`, varargs->`...`,
 fn-pointer param->`R (*name)(P...)`, extern static->
 `extern T sym;`, `link_name` renames the declared symbol,
 `*const T`/`&T`->`T const *`, `*mut T`/`&mut T`->`T *`.
- Linking (§9): stage0 asm links with `ld`/`cc`; single-binary
 FFI builds with `extern "C"`, manifest `link`, or non-`.o`
 `--link` inputs route through `cc`. `--obj`/`.o` output and
 `--link *.o` (incl. prebuilt objects) use the own ET_REL
 emitter + linker (no `cc`). Limits: no bindgen,
 header generation
 scans one file only (no module expansion), target-subset
 backends have no FFI, a trap/panic in an exported function
 exits the process (101) rather than unwinding into C. The
 import thunk and `call_ptr`/`call_ptr2`/`call_ptr3` align
 the stack to the SysV rule (rsp % 16 == 0 before `call`) in
 both compilers; internal frames alone do not guarantee it
 and libc `dlsym` segfaulted on aligned SSE before this.
- Dynamic loading (`std/dl.prr`, opt-in, NOT in `use std;`):
 `use dl;` + `pirbaba build app.prr app --link -lc` gives
 `dl_open`/`dl_open_flags`/`dl_open_self`/`dl_open_string`,
 `dl_sym`/`dl_sym_string`, `dl_close`, `dl_error_into(&mut
 String)` (Bangla `লাইব্রেরি_খোলো`/`লাইব্রেরি_চিহ্ন`/
 `লাইব্রেরি_বন্ধ`/`লাইব্রেরি_ভুল_লেখো`, Banglish `dl_kholo`/
 `dl_chinno`/`dl_bondho`/`dl_bhul_lekho`) over libc
 dlopen/dlsym/dlclose/dlerror, plus unsafe `dl_call0..8`
 (`লাইব্রেরি_ডাক০..৮`/`dl_dak0..8`) passing i64 words in
 rdi/rsi/rdx/rcx/r8/r9 with arguments 7-8 on the stack
 (SysV, rsp % 16 == 0 before `call`) and returning rax.
 `dl_call4..8` (and the raw `call_ptr4..8` /
 `ঠিকানা_ডাকো৪..৮` / `thikana_dako4..8`) are compiler
 builtins, not std wrappers: a wrapper would need 7-9
 parameters, over the 6-argument-word cap. This requires a dynamically
 linked binary: the extern declarations route the build
 through `cc` (PIE, PT_INTERP, libc at runtime). The default
 static build has no dynamic loader and cannot dlopen, which
 is why dl is a separate module — wiring it into `std.prr`
 would silently make every `use std;` program dynamic and
 cc-dependent; `use std;` alone stays static (regression-
 tested, no PT_INTERP). Handles/symbols are i64 words, 0 on
 failure with the message in `dl_error_into`; paths/names
 are copied NUL-terminated, so runtime String paths work.
 Limits: `dl_call*` is integer/pointer words only — no float
 args/returns (xmm untouched), no struct-by-value, at most 8
 arguments, narrow returns not extended, wrong signature is
 UB like a bad C cast, `dl_close` invalidates its symbols
 and is explicit (no Drop). Wide signatures up to 8 words
 (e.g. libpcre2-8 compile/match) work through `dl_call6..8`,
 including concurrently from `thread_spawn` workers (R35:
 foreign-start workers are real pthreads with genuine libc
 TLS; regression `tests/cases/dl_thread_{en,bn,banglish}.prr`);
 beyond that, declare `extern "C"` functions and link
 directly (`--link -lpcre2-8`). Do not
 redeclare `extern "C" dlopen` etc. alongside `use dl;`.

## 9. Targets and CLI

- x86-64 Linux (primary): single binary `pirbaba input.prr output`
 emits a static ELF directly (own assembler+ELF writer, no as/ld);
 output ending `.s` emits asm text. Stage0 seed emits asm only.
- ARM64 + WebAssembly (subset): `pirbaba build --target
 arm64|wasm` (trilingual `--lokkho`/`--লক্ষ্য`). Subset: fn/let/mut/
 return/if/else/while/break/continue, i64/bool, arithmetic/
 comparison/logic/bitwise/shift, calls/recursion <= 8 args,
 trilingual keywords/digits; overflow/div0 trap. ARM64 emits asm
 text; Wasm emits a module exporting `main` (i64). No
 struct/enum/string/std/unsafe/borrow checking in the subset yet.
- Windows + macOS (same subset, <= 6 args): `--target
 windows` (alias `win64`/`pe`) emits a PE32+ x86-64 console
 executable importing kernel32 `ExitProcess`; `--target macos`
 (alias `darwin`/`mach-o`) emits a Mach-O 64 x86_64 executable
 (LC_MAIN, dyld/libSystem load commands, exit syscall). Entry
 calls `main` and exits with its value; trap exits 101.
- Windows/macOS extern imports (compiler-unblock, subset only):
 `extern "<library>" { fn Name(a: i64, ...) -> i64; }`
 (`bahir`/`বাহির` spellings; library string names the DLL/dylib,
 `extern "C"` is rejected — the subset has no C runtime).
 i64/bool/pointer params only (<= 12; f64/struct/varargs
 rejected, ASCII symbol names, <= 512 externs / <= 16 libraries;
 exceeding a subset cap — externs, 512 fns, 256 variables
 (params+locals) per fn — is a trilingual diagnostic naming
 the limit, not a generic subset error).
 PE: multi-DLL import directory, Win64 calls (rcx/rdx/r8/r9 +
 32-byte shadow + stack args, 16-byte alignment). Mach-O:
 `__DATA,__got` slots bound by classic `LC_DYLD_INFO_ONLY`
 bind opcodes (two-level namespace, `_`-prefixed symbols),
 SysV calls. A bare fn name is a fn pointer (PE: Win64 thunk
 preserving rdi/rsi; Mach-O: internal SysV fn; ARM64: internal
 AAPCS fn). ARM64 externs emit `bl symbol` (AAPCS x0-x7 +
 stack args, library name ignored, linker resolves); Wasm
 externs are imports (module = library string).
- Subset strings/buffers/memory (all targets): string literal
 is a NUL-terminated UTF-8 rodata pointer; `wide("...")`
 (`chowra`/`চওড়া`) is UTF-16LE (compile-time conversion,
 surrogate pairs). `static NAME: [u8; N];`
 (`sthitishil`/`স্থিতিশীল`) is a zero-filled writable buffer,
 NAME evaluates to its address (PE `.data`, Mach-O `__DATA`,
 ARM64 `.bss`, Wasm memory at 1 MiB). Intrinsics
 `load8/16/32/64`, `load64_byte`, `store8/16/32/64`,
 `store64_byte` (trilingual spellings as the main compiler;
 16/32 are subset-only; `load64`/`store64` word-indexed).
 `&local` address on x86/ARM64 (Wasm locals not addressable).
 `call_ptr(p, args...)` (`thikana_dako`/`ঠিকানা_ডাকো`)
 calls through a fn pointer (Win64/SysV/AAPCS by target;
 Wasm rejected); a bare extern name loads its import slot.
 `call_ptr` argument order is pinned by weighted-argument
 regression tests (the fn-pointer word does not shift arg1;
 stack arguments included). Fn cap is 512 per subset program
 (was 64; Wasm per-fn code buffer 32 KiB, overflow is a clean
 reject). `mod`/`use` (all spellings) work in the subset: the
 native module splicer runs before the subset prescan, so
 sibling/nested/vendor files splice with dedup by dev+inode
 (cycles once, depth <= 16, expanded and preprocessed source
 <= 16,000,000 bytes, entry/per-file <= 8,000,000 bytes, each
 cap diagnosed by name with file, size and limit; `use x as y;`
 alias renames are not applied in
 subset targets). Examples: `tests/target_extern_{en,bn,banglish}.prr`,
 `tests/target_callptr_{en,bn,banglish}.prr`,
 `tests/target_plat_{en,bn,banglish,wasm}.prr`,
 `tests/target_window_en.prr` (user32 window sequence),
 `tests/target_window_macos.prr` (AppKit via objc_msgSend) —
 both host-stub executed in the suite, not real-OS runs.
 Verification (suite, `tests/target_verify.py`): PE/Mach-O
 structure parsed, and the generated x86-64 code bytes executed
 on the Linux host (PE entry with `ExitProcess` and every
 extern IAT slot stubbed by arity-shaped Win64 sum stubs that
 check entry alignment; Mach-O bind opcodes decoded, GOT
 slots stubbed simulating dyld, exit-syscall sequence patched
 in the mapped image; without imports, code copy with only
 that sequence patched to return). ARM64 asm is
 clang-assembled, ld.lld-linked and disassembled. None of
 this is a run on Windows, macOS or ARM hardware (no
 wine/qemu on the dev VM); real-OS/hardware runs, the real
 Windows loader/user32 and dyld/AppKit remain unverified.
- CLI (all commands trilingual): `build|run|test|check [file]`,
 `fmt [--check|--write] file`, `version`, `help`, legacy
 `pirbaba input.prr [output]`.
- Tooling (stage1 binary only; stage0 stays the seed):
 - Debug info: `build --debug|--dibag|--ডিবাগ [file] [output]`
 (also legacy `pirbaba file [output] --debug`). Level is
 **per-function DWARF5**: `.debug_abbrev`/`.debug_info`/
 `.debug_line` ELF sections (plus `.text`/`.rodata`/`.bss`/
 `.shstrtab` section headers) with one `DW_TAG_subprogram`
 per top-level entry-file function (name, `low_pc`,
 `high_pc` size, `decl_line`) and one line-program row per
 function. `.s` output carries the same sections as asm
 directives (label-valued `low_pc`, no `high_pc`) plus
 `# pirbaba debug: fn <name> line <n>` comments. No
 variables, types, scopes, inline frames, or per-statement
 rows; generic/`const`/`decl` functions and functions from
 spliced modules are not in the table; `--debug` with
 `--target` is an error. Verified with `readelf`/`objdump`
 in the suite.
 - Incremental cache: `build` (all spellings) is cached at
 **whole-program granularity** in `.pirbaba-cache/<sha256>.bin`
 in the working directory. The key hashes the compiler
 version, debug flag, output kind (ELF vs `.s`), entry path
 and bytes, every resolved `mod`/`use` dependency path and
 bytes recursively (same candidate search as module
 splicing; dep scan window 8,000,000 bytes per file), and
 `pirbaba.toml`/`pirbaba.lock` when present. A hit copies
 the stored output byte-identically (executable bit restored
 for ELF) and prints `cache: hit` (trilingual); a miss
 prints `cache: miss`, compiles, and stores the output.
 `--no-cache|--cache-chhara|--ক্যাশ-ছাড়া` opts out. No
 per-function/per-module reuse, no cache eviction or
 locking, no caching for `run`/`test`/`check`/legacy mode.
 - Lint: `lint|poramorsho|পরামর্শ
 [--deny-warnings|--sotorko-nishedh|--সতর্কতা-নিষেধ]
 file.prr`. Textual per-function checks, diagnostics in the
 command language with stable English lint codes:
 `unused-variable` (let/param never read in its function;
 `_`-prefixed exempt), `unused-function` (non-`pub`
 top-level fn never referenced in the file; `main` exempt),
 `unreachable-code` (statement after `return`/`break`/
 `continue` in the same block), `needless-mut` (`let mut`
 read but never assigned, `&mut`-borrowed, or
 member-accessed), `eq-bool` (`== true`/`!= false` style,
 all spellings). Exit 0 clean or warnings-only, 1 with
 `--deny-warnings` and any warning, 1 on usage/read error.
 Limits: name-based (shadowing can mask or merge uses), one
 file, no type/flow analysis, no autofix; caps 2048 items,
 2048 let/param variables, 8192 warnings per file.
 - Docs: `doc|noti|নথি file.prr [output]
 [--format|--akriti|--আকৃতি html|markdown]`. Extracts
 leading `//!` module docs and `///` blocks above top-level
 `fn`/`struct`/`enum`/`trait` items and trait/impl methods,
 with their signatures, to Markdown (default/stdout) or
 HTML (`.html` output or `--format html`); headings and
 item-kind labels in the command language. Limits: one
 file, signature is source text up to `{`/`;`, no
 cross-references, search, or themes.
- FFI linking: `build|run|test [file] [output]
 [--link <obj|archive|shared|cc-flag>]... [--obj] [-- args]`
 (Banglish `--linko`/`--bostu`, Bangla `--লিংক`/`--বস্তু`;
 manifest `link = "a.o b.a -lm"` space-separated tokens).
 Dependency manifests' `link` flags propagate to the
 consumer's final binary (LC18): path and vendored
 dependencies are walked transitively (depth <= 8), tokens
 deduplicated, own manifest first, all after the object
 files — a library with `link = "-lm"` no longer needs the
 consumer to repeat it.
 own ET_REL emitter + linker: `--obj`/`.o` output is a
 relocatable ELF object from the own assembler (no `_start`,
 `fn_*` globals exported; `build --obj in.s out.o` assembles
 compiler-generated asm text), and `--link *.o` inputs merge
 with the own linker (duplicate/unresolved/malformed objects
 are clean trilingual linker errors; reloc types 64/PC32/
 PLT32/32/32S/PC64). `cc` remains only for `extern "C"`
 executable links, manifest `link`, and non-`.o` `--link`
 inputs (archive/shared/cc flags), via `<output>.pir.s`.
 `.s` output stays asm text (no `_start` with `--obj`).
 `check` never links. Non-FFI and prebuilt builds need no cc. `pirbaba header|shironam|শিরোনাম
 file.prr [output.h]` writes the C header for the file's
 extern imports/exports (stdout without output).
- Miri-like UB interpreter: `pirbaba miri file.prr`
 (Bangla `pirbaba মিরি file.prr`; the Banglish spelling is also
 `miri`, the transliteration of মিরি). Interprets a documented
 subset — top-level `fn` (all spellings), `let`/assignment/
 compound assignment, `if`/`else`, `while`, `break`/`continue`,
 `return`, `unsafe` blocks, i64/bool arithmetic/comparison/logic
 with short-circuit, calls/recursion, arrays (literal, repeat,
 index), references and a raw-pointer subset (`&x`, `&mut a[i]`,
 `*p`, `p + n`, `p - q`, `p[i]`), scalar `const`, `cast::<T>(x)`,
 `panic` — over abstract allocations (pointer = allocation +
 offset, never a real address). Modelled builtins, no import
 needed: `print_i64`/`println_i64` and `println("...")`/`print`
 string literal (all spellings), `std_alloc(bytes)`/
 `std_free(p)` (all spellings), `miri_alloc(cells)`/
 `miri_free(p)`. UB is reported with a trilingual diagnostic
 (`error at line:col` + `EN:`/`BN:`/`Banglish:`) and exit 101:
 array index out of bounds, pointer out of bounds, division/
 modulo by zero, signed overflow (incl. negation and
 `INT_MIN / -1`), use-after-free, double/invalid free, dangling
 (scope-dead) allocation use, null dereference, uninitialized
 read, interpreted `panic`. Clean run exits 0 and prints main's
 return value in the command language. Syntax errors,
 unsupported constructs, unknown names, missing main/file, and
 step (10,000,000) / recursion (512) limits exit 1 with the same
 trilingual diagnostic shape. `use`/`mod` lines are skipped (no
 module splicing). Limits: subset interpreter, not full Miri —
 no struct/enum/match/closure/async/generic/dyn/f64/`defer`/
 `catch_unwind`/std execution, no `static mut`, heap cells are i64-sized, caps: 1M cells,
 65536 allocations, 8192 live variables, 256 functions. `pirbaba.toml` manifest
 (`[package]` name/version/entry/output) supplies defaults.
 `run` propagates exit code; `test` passes on exit 0 or 42;
 `check` compiles to /dev/null; `fmt` reindents by brace depth
 (2 spaces/level, string/comment-aware, idempotent; )
 plus trailing trim, blank collapse, final newline.
- Packages (network/signing/yank,
 https/auth/owners ):
 `[dependencies]` in `pirbaba.toml`, `name = "^1.2.0"` (caret
 default; `~`, `=`, `>=`, `>`, `<=`, `<`, `*`) or
 `name = { path = "../foo" }`. Commands `add|jog|যোগ`,
 `fetch|ano|আনো`, `publish|prokash|প্রকাশ`,
 `update|halnagad|হালনাগাদ`, `yank|batil|বাতিল`,
 `unyank|batil_tolo|বাতিল_তোলো`,
 `owners|malik|মালিক <name> [--add-owner|--malik_jog|
 --মালিক_যোগ <user>] [--remove-owner|--malik_bad|
 --মালিক_বাদ <user>]`, `search|khojo|খোঁজো <query>` and
 `info|tottho|তথ্য <name>` with
 `--registry|--bhandar|--ভাণ্ডার <path|url>` (else
 `[registry] path`, else `PIRBABA_REGISTRY`, else
 `.pirbaba-registry`), `--sign-key|--shakkhor_chabi|
 --স্বাক্ষর_চাবি <key>` (else `PIRBABA_SIGNING_KEY`),
 `--sign-seed|--shakkhor_bij|--স্বাক্ষর_বীজ <hex>` (else
 `PIRBABA_ED25519_SEED`), `--verify-pubkey|--jachai_chabi|
 --যাচাই_চাবি <hex>` (else `PIRBABA_ED25519_PUBKEY`),
 `keygen|chabi_banao|চাবি_বানাও` prints a fresh Ed25519
 seed (secret) + pubkey, `inspect|dekho|দেখো <file.prlib>`
 and `extract|ber_koro|বের_করো <file.prlib> [out]`,
 `--token|--gopon_chinho|--টোকেন <token>` (else
 `PIRBABA_REGISTRY_TOKEN`) and `--user|--byaboharkari|
 --ব্যবহারকারী <user>` (else `PIRBABA_REGISTRY_USER`).
 Registry is a local directory `<registry>/<name>/<version>/`,
 plain HTTP `http://<host>[:port][/prefix]`
 (raw TCP in the stage1 CLI), or HTTPS
 `https://<host>[:port][/prefix]` via the native TLS
 client (certificate + hostname verification
 always on, no redirects followed;
 `PIRBABA_REGISTRY_CA` overrides the system CA bundle for
 private CAs, still verified; verification failure is an
 honest error, never a plaintext fallback). Hosts resolve
 via `/etc/hosts`, then DNS AAAA/A over UDP with
 DNS-over-TCP fallback (UDP-blocked networks still work).
 `https_proxy`/`http_proxy` (else `all_proxy`,
 `http://[user:pass@]host[:port]`, Basic auth) are honoured:
 CONNECT tunnel for HTTPS (TLS stays end-to-end), absolute-form
 for HTTP; `no_proxy` suffix rules apply and
 localhost/127.0.0.0/8/::1 always bypass. https/socks proxy
 URLs are a named configuration error. Responses may use
 `Content-Length`, chunked transfer-encoding, or
 close-delimited bodies (32 MiB cap). Transport failures name
 the stage, registry URL and request path plus a remedy,
 trilingually (DNS, connect, proxy config/unreachable/refused,
 TLS handshake/alert, certificate, dropped/truncated,
 checksum, signature, local write) — never a generic
 "unreachable or checksum mismatch"; a real 404 still
 reports package-not-found. Requests are keep-alive (no
`Connection: close`, which some CDN/proxy paths answer by
dropping the body), and idempotent GETs retry a dropped or
truncated transport up to 3 attempts before reporting.
Endpoints under the prefix:
 `GET /index/<name>` sparse-index lines
 `version yanked checksum signature description...`,
 `GET /search/<query>` `name version yanked description...`
 lines (latest non-yanked version, name/description substring
 match),
 `GET|PUT /packages/<name>/<version>/meta` (checksum=/
 signature=/yanked=/owners=/description=/license= fields),
 `GET /packages/<name>/<version>/files`,
 `GET|PUT /packages/<name>/<version>/files/<rel>`,
 `PUT .../complete` publish commit marker,
 `PUT .../yank` body `1`/`0`,
 `GET|PUT /owners/<name>` owner usernames one per line;
 HTTP(S) packages stage into `.pirbaba-http-cache/`).
 Manifest `[package] description`/`license` are publish
 metadata (local `.pirbaba-description`/`.pirbaba-license`
 beside the tree, excluded from checksum/copy; HTTP(S) meta
 fields; description trails index/search lines). `search`
 matches name or description (case-insensitive substring) and
 prints `name latest-version description` (yanked latest is
 marked; an older non-yanked version is preferred). `info`
 prints name/description/license/owners and every version
 ascending with yanked mark, `sha256:` checksum and signed
 mark. A local registry also maintains a sparse index file
 `<registry>/.pirbaba-index/<name>` with the same lines as
 `GET /index/<name>`; it is rewritten from the version dirs
 (the source of truth) on publish/yank/unyank/info/search,
 so it self-heals and never drives resolution. No download
 counts, categories/keywords, features, workspaces or
 account system — still not crates.io.
 Auth: token + user are sent as
 `Authorization: Bearer` + `X-Pirbaba-User` on HTTP(S)
 requests; the token never appears in argv, URLs or
 output, and a plain-HTTP token warns
 (cleartext). 401/403 responses surface as authentication /
 not-authorized errors. Owners: a per-package owner
 list (local `<registry>/<name>/.pirbaba-owners`, HTTP(S)
 `/owners/<name>`, meta `owners=`, version-dir
 `.pirbaba-owners` snapshot); first publish with a user
 claims an unclaimed package, publish/yank/owners edits by
 a non-owner are refused client-side and servers must also
 refuse them (403); the last owner cannot be removed. No
 user + no owners recorded keeps the legacy unauthenticated
 behaviour. Local-directory owner enforcement is
 cooperative only — filesystem access is the real boundary
 there. Immutable versions,
 highest-satisfying resolution (transitive, one version per
 name), `pirbaba.lock` with sha256 tree checksums, fetch into
 `vendor/<name>/`, checksum-verified. Build/add/fetch detect a
 changed path dependency or a tampered/stale `vendor/` tree
 (actual tree checksum, not just the stamp; a nested `vendor/`
 inside a package is rejected as a recursive copy) and re-vendor
 automatically when the source is reachable; when it is not
 (e.g. build without `--registry`), the existing vendor copy is
 kept with a warning naming the refresh command — never silently
 deleted or silently trusted (CL41/CL43). Unreadable dependency
 trees fail with the reason and offending path. Signing: publish with an
 Ed25519 seed (preferred) or HMAC key writes signature
 metadata over name/version/tree-checksum
 (`.pirbaba-signature` locally, `signature=` in HTTP meta,
 recorded in the lock), in full form
 `ed25519:<pubkey-hex>:<sig-hex>` or legacy
 `hmac-sha256:<hex>` (bare HMAC hex is normalized on read).
 Fetch/add/build verify Ed25519 cryptographically; a
 configured trusted pubkey must match the embedded pubkey,
 so a wrong pubkey rejects. HMAC verifies when a key is
 present; tamper or wrong key rejects. Unsigned legacy
 packages still work and are reported as unsigned,
 HMAC-signed-without-key as unverified. The Ed25519
 implementation uses source-level fixed-iteration/
 arithmetic-select hardening, not a machine-checked side-channel
 proof. Yanked versions
 (`.pirbaba-yanked` locally, meta/index flag over HTTP) are
 excluded from new resolution but an existing lock still
 fetches them. `build|run|test|check` auto-fetch;
 `use <name>;` resolves `vendor/<name>/src/lib.prr` in both
 compilers. Publish requires library entry `src/lib.prr`.
 Binary reusable libraries:
 `publish --prebuilt` stores one `.prlib` per eligible
 target beside the source (META/IFACE/SYMS/OBJ, footer
 SHA-256): `prebuilt/x86_64-linux-elf-abi1.prlib` (native
 ET_REL, linked by the consumer with no library-source
 recompilation on exact target/ABI/compiler match),
 `prebuilt/aarch64-linux-abi1.prlib` (ARM64 asm text),
 `prebuilt/wasm32-abi1.prlib` (wasm module exporting every
 fn), `prebuilt/x86_64-windows-abi1.prlib` (PE32+ DLL) and
 `prebuilt/x86_64-macos-abi1.prlib` (Mach-O dylib).
 Non-native artifacts carry subset-backend library code
 (`build --target-lib|--lokkho-lib|--লক্ষ্য-লিব
 arm64|wasm|windows|macos` builds one directly); a library
 whose surface is subset-ineligible (e.g. `&str`/`f64`)
 publishes the native artifact only, with a per-target
 skip note, never a partial artifact. Mismatch falls back
 to source (`--prebuilt=auto|never|always`, trilingual;
 `never` also copies no non-native artifacts; native
 fallback still copies valid non-native artifacts to
 `vendor/<name>/prebuilt/`). `inspect` prints metadata +
 whole-file checksum + signature; `extract` writes the OBJ
 section (`.o`/`.s`/`.wasm`/`.dll`/`.dylib`) for direct
 reuse with the target toolchain. Partition:
 struct/enum/trait definitions and
 generic/inline/const/macro templates go verbatim into IFACE
 (monomorphized consumer-side); concrete `fn` bodies and
 concrete impl methods (inherent/trait/enum/Drop, associated
 fns) compile into OBJ behind internal-ABI `decl` wrappers,
 so composite signatures (struct/enum/Option/Result/tuple
 returns, `&Struct`, `&dyn Trait`) are prebuilt-capable.
 `extern` items are ineligible for the native target but
 kept verbatim in IFACE for subset targets, so a
 subset-only package (e.g. a Win32 backend) publishes its
 windows/macos artifacts and skips native with a note;
 publish fails only when no target is eligible. `decl`
 forward declarations are kept verbatim in IFACE (the
 generated wrapper definition follows them); private
 helpers referenced from templates stay ineligible. Registry fetches verify the published
 `.pirbaba-checksum` stamp against the fetched tree on
 first resolve (tampered unsigned content is rejected,
 not just lock-pinned re-fetch).
 Sibling imports (`use helper;`/`mod helper;` ->
 `src/helper.prr`, `use sub::helper;`, `use helper::item;`)
 are spliced into the partition source recursively (dedup by
 path, depth <= 16) so their items partition like entry items;
 an aliased sibling import (`use helper as h;`) is ineligible
 (the rename is not applied), and non-sibling `mod` stays
 ineligible. Partition caps: <= 2048 concrete fns/methods,
 names <= 480 bytes, signature text <= 1000 bytes, params
 text <= 500 bytes, <= 12 params / 12 argument words (internal
 ABI stack args); block comments and `//` inside strings are
 scanned correctly.
 Own ET_REL emitter + linker: publish and consume need no
 `cc`. Lockfile pins native `prebuilt_target/abi/checksum`
 (whole-file SHA-256)`/signature/compiler` plus per-target
 `prebuilt_<target>_target/abi/checksum/signature/compiler`
 when valid artifacts resolve; pin mismatch is reason 8
 (explicit fetch hard-errors, auto build falls back).
 Artifact signatures are external metadata (local
 `.prlib.signature` sidecar, HTTP `prlib.<target>.*` meta,
 lock pins; signed/unsigned artifact bytes identical),
 Ed25519 full form preferred, legacy HMAC accepted.
 Add-prebuilt-to-existing-version and sign-later work per
 target, locally and over HTTP (`prebuilt-meta`/
 `prebuilt-complete` endpoints): absent targets are added,
 unsigned targets can be signed later, signed targets and
 checksums are immutable. Stage0 always uses source.
 Non-native artifacts are not run-verified on real
 ARM/Windows/macOS hardware (parsers/linkers/disassembly,
 Node wasm execution, x86 code execution on Linux); the
 DLL/dylib are unsigned, with no code signature, no
 relocations and no unwind info; overflow traps exit 101
 in the host process (wasm traps; wasm overflow wraps).
 Limits: native TLS is TLS 1.3 + TLS 1.2 (above);
 plain HTTP has no DNS beyond localhost/dotted IPv4, auth
 is a single bearer token + declared user (no account
 system, token issuance/rotation, or per-user read ACLs in
 the client; servers decide), not crates.io-compatible,
 Ed25519 public-key signing (source-level constant-time
 hardening, no key distribution/revocation), no multi-version
 graph, no build scripts/features/workspaces.

## 10. Diagnostics

Compile errors exit 1 and print, in order: `error at line:col`
(codepoint column), then `EN:`, `BN:`, `Banglish:` messages.
Error classes: syntax, type, mut, borrow, unknown name, bounds,
unsafe, use-of-moved, trait/impl/method, thread Send/Sync,
nesting-too-deep, literal-out-of-range, macro, attribute/cfg,
const, visibility/use, derive, FFI, preprocessor-output-too-large
, lifetime, Send/Sync bound, Pin, drop-check . The compiler must never
crash, hang, or trap on any input: exit 0 or 1 only — enforced by
the fuzz gate (§11). Runtime traps exit 101.

## 11. Implementation limits (normative for the freeze draft)

Exceeding a limit is a clean compile error, never a crash:

- Parse nesting depth <= 256 (expressions, blocks, types combined).
- Integer literal <= i64 max (§1).
- Array length <= 64; functions <= 16384 in both compilers
 (counting generic instances, extern fns and synthesized
 closure/async fns; exceeding it is a located trilingual
 "program too large" error naming the limit).
- Expanded source (after module splice, including char-literal
 rewrite growth) <= 4 MiB; module depth <= 16; spliced segments
 <= 8192; distinct module files <= 256.
 Main input file <= 3 MiB; each spliced module file <= 1 MiB.
- Preprocessor: output <= 4 MiB; macros <= 256 (arms
 <= 1024, params/args <= 4, expansion depth <= 32); consts
 <= 4096 program-wide (LC14; was 512); const fns <= 256
 (params <= 6, call depth <= 128); renames <= 512;
 registered structs <= 512; statics (incl. extern statics)
 <= 512; derive fields <= 64. Exceeding a preprocessor cap
 is a trilingual diagnostic naming the table, the attempted
 count and the limit (e.g. `consts 4097 > 4096`), never a
 bare "output too large". `const` values are i64/bool only:
 a float constant cannot be a compile-time `const` yet
 (zero-arg const fns like `M_PI()` are the workaround, and
 their result is a runtime value, not a const).
- Argument words <= 12 for internal x86-64 functions/methods
 (CL14; words 7-12 on the stack) and for varargs import
 calls (declared + extras), <= 8 declared words for extern
 imports, <= 6 for extern exports, async functions (scalar
 params), const fns and ARM64/Wasm/Windows/macOS subset
 calls.

Conformance: `sh tests/conformance.sh` (full suite + deep fuzz +
release-surface consistency; ) and `sh tests/run.sh` (positive exit-42 cases in all three
languages, reject cases with trilingual diagnostics in both
compilers, runtime-trap cases, bootstrap stage2 == stage3
byte-identical for asm and ELF, CLI/target checks) plus
`sh tests/fuzz.sh` (deterministic adversarial inputs; oracle exit
0/1, accepted asm must assemble). A change that breaks conformance
is a breaking change under `STABILITY.md`.

## 12. Known freeze gaps (must close or explicitly defer before 1.0)

- Closure capture is the slice (§8a limits: method-call
 mutation is not detected as `&mut` capture, by-reference capture
 escape through call arguments is tracked conservatively), async
 cancellation/select is deep-cancel + select2/3/4 with no
 user poll API (§8a), package registry HTTPS is native
 TLS 1.3 one-suite (§9) with bearer-token
 auth/owners and Ed25519/HMAC signing,
 ARM64 assemble/link/disassemble-verified only (no qemu
 on the dev VM; never executed), Windows/macOS code bytes
 host-executed with import/exit stubbed but not run on those
 OSes (no wine/macOS),
 target subset lacks most of the language.
- Borrow/move checking is a basic slice (§4 limits), not a proof.
- FFI (§8d): no bindgen, no struct-by-value (only
 `&str` ptr+len; LC6), no union/flexible array members
 (LC8), no `long double` (LC17), no `repr(C)` narrow-field
 layout (LC4 partial: `size_of`/`offset_of` report Pirbaba
 layout), no extern TLS, one global namespace (LC10/LC12:
 `link_name` is the rename remedy), closure-env lifetime
 across C unchecked (LC15), no constant struct values
 (LC16: `PTHREAD_MUTEX_INITIALIZER` cannot be a value),
 header scan is one file, extern-C/archive/shared FFI links
 need `cc` (own ET_REL/linker covers `--obj` + `--link *.o`
 + prebuilt), no FFI in target subsets.
- Panic unwind (§8c): traps are not catchable, no
 per-thread panic death, panic across async suspension
 unsupported. Miri interpreter (§9) is a subset checker, not
 full Miri: no struct/enum/match/closure/async/generic/std
 execution.

## slice C

- Pattern guards and or-patterns: `Some(v) if v > 3 => ...`,
 `Alpha(v) | Beta(v) if v == 7 => ...` (guard keyword `if`/`jodi`/`যদি`).
 Alternatives must bind the same name with the same payload type;
 guarded arms do not count toward exhaustiveness.
- Let-else: `let Some(v) = o else { return 1; };` (also `Ok`, enum
 variants, or-patterns). The else block must diverge with a top-level
 `return`/`break`/`continue`; the binding is not in scope there.
- `?` payload type may differ from the function return payload type
 (Result error type must still match), including composite payloads
 and bare conditions: `if o? { ... }`.
- `main` may return `i64`, `Option<i64>` (`Some(v)` exits `v`, `None`
 exits 101), or `Result<i64, E>` (`Ok(v)` exits `v`, `Err(e)` exits
 `e` when `E` is `i64`, otherwise 101). Other main return types and
 main parameters are rejected.
- Const generics: `fn sum<const N: i64>(a: &[i64; N]) -> i64`,
 `struct Buf<const N: i64> { data: [i64; N] }`, turbofish
 `sum::<3>(&a)`, `Buf<3>`, inference from `&[T; len]` arguments and
 struct-literal array fields. Lengths are 1..256. Array element types
 are i64, bool, or a generic parameter (not f64); array fields are used by index
 (`b.data[i]`), not as whole values.
- GATs: `type Item<'a>;` / `type Out<T>;` in traits, matching impl
 bindings (`type Item<'a> = &'a i64;`, `type Out<T> = Option<T>;`),
 projections `Holder::Item<'a>`, `Boxer::Out<i64>`, trait methods
 with lifetime parameters and `&'a self` receivers. One GAT parameter
 (lifetime xor type), no bounds/defaults; impl methods spell the
 concrete return type rather than `Self::Item<'a>`.
- HRTB: `for<'a> fn(&'a i64) -> i64` parameter types and
 `T: for<'a> Trait` bounds (`jonno`/`জন্য`). Lifetimes are erased
 after declaration checking; at most two lifetimes in scope. Fn
 types take scalar/reference parameters and returns, max 3 params.
- Std iterator chain: `Iterator` trait with associated `Item`
 (generic, not only i64) and lazy adapters `MapIter<I, U>` /
 `FilterIter<I, T>` plus `RangeIter`, `VecIter` (i64) and generic
 `VecIterOf<T>`/`vec_iter_of`, with BN/Banglish mirrors
 (`পুনরাবৃত্তি`, `punorabritti`, ...). Method chaining works on
 variables and temporaries: `iter.map(f).filter(p).fold(init, g)`,
 `.count()`, `.collect()` (mirrors `রূপান্তর/ছাঁকনি/ভাঁজ/গণনা/সংগ্রহ`,
 `rupantor/chhakni/bhaj/gonona/songroho`). Map/filter are lazy:
 the closure is not called until `next`/a terminal runs, and they
 snapshot-copy the receiver, so the original iterator is unchanged;
 terminals (`fold`/`count`/`collect`) advance the receiver. Free
 `iter_map`/`iter_filter` stay eager (return `Vec`), and
 `iter_fold`/`iter_count`/`iter_collect` are generic over `Item`.
 Limits: lazy map/filter/fold and `collect` carry one-word scalar
 items/results/accumulators (i64/bool/char/sized ints; struct,
 enum, fn, reference and f64/f32 items are not supported there,
 and `Vec<f64>` bits are not preserved); after a map/filter
 adapter, a further `map` is same-type only and `fold` takes an
 i64 accumulator (two-generic-parameter limit — use the free
 functions for type-changing steps); `VecIter`/`VecIterOf`
 snapshot the Vec buffer pointer/length: do not mutate or free
 the Vec while iterating. Generic fn types `fn(T) -> U` and
 projection fn types `fn(I::Item) -> U` are supported in
 signatures with inference/turbofish; struct temporary receivers
 (`make().method()`) materialize a hidden copy — `&mut self`
 mutations hit the copy and are not written back to a field/place
 expression, and enum/scalar/reference temporary receivers are
 unsupported.
