# 23 — Types: Struct & Enum Layout, Alignment, `repr`, Niche `Option`, Exhaustiveness (v2)

> **Status: SPEC / DESIGN ONLY — UNIMPLEMENTED.**
> The repository at time of writing contains no compiler, parser, type
> checker, layout engine, code generator, or test harness for this slice.
> Nothing in this document is implemented, measured, or verified. Every
> size, offset, and performance statement below is a *requirement to be
> proven later*, not a result. No claim of parity with C, Rust, or Go is
> made until the acceptance gates in §11 pass with recorded numbers.
>
> Governing charter (`CHARTER.md`): trilingual 1:1:1 (English = Bangla
> script = Banglish, no subset); fast as C (measured vs `gcc -O2`);
> memory-safe as Rust (ownership/borrow, no null, bounds-checked,
> `unsafe` explicit); compile as fast as Go (measured); assembly-written
> bootstrap seed; self-hosting endgame; accurate over volume.

---

## 1. Purpose and scope

Define, precisely enough to implement and test without further invention:

1. Struct types: declaration, field layout, size, alignment, padding.
2. Enum (algebraic data type / tagged union) types: variants, discriminant,
   payload layout, size, alignment.
3. Representation controls: `repr` — default, `C`, `packed`, `transparent`,
   `align(N)`, and explicit discriminant type for enums.
4. Niche optimization, in particular `Option<T>` where `T` has a niche
   (e.g. a non-null reference), so the tag costs zero bytes.
5. Pattern-match exhaustiveness and unreachable-arm checking for structs,
   enums, tuples, booleans, and integer/char ranges nested inside them.

### 1.1 Non-goals for this slice

- Generics/traits implementation (layout is specified *per monomorphized
  instantiation*; how generics are checked is another slice).
- Dynamically sized types (slices, `str`, trait objects) as struct fields
  beyond "at most one unsized field, in last position" (§4.6).
- Unions with overlapping fields accessible from safe code. The enum
  payload is an internal union; user-visible `union` is a separate,
  `unsafe`-gated slice.
- Bitfields. `repr(packed)` plus explicit shift/mask, or a later slice.
- Reflection / runtime type information. Layout is compile-time only.
- Serialization format. In-memory layout is not a wire format; deriving
  serialization must never `memcpy` a struct (padding, endianness).

### 1.2 Design principles

- **Safe code can never observe or create an invalid value**: no null
  reference, no out-of-range discriminant, no uninitialized field read,
  no misaligned reference. Invalid bit patterns are reachable only via
  `unsafe`, and creating one is undefined behaviour (UB) at creation,
  not merely at use.
- **Layout is unspecified by default, specified on demand.** Default
  layout may reorder fields to minimize padding (Rust-style). Anything
  crossing an FFI, hardware, or file boundary must say so with `repr`.
- **Zero-cost where C is zero-cost**: a struct is its fields plus padding;
  an enum is a tag plus the largest payload, minus niche savings; no
  heap allocation, no vtable, no runtime tag word beyond the discriminant.
- **Deterministic diagnostics**: every layout/exhaustiveness error is a
  compile error with a stable code, emitted identically (1:1:1) in
  English, Bangla script, and Banglish (§3, §10).

---

## 2. Terminology

| Term | Meaning |
|---|---|
| Size | Bytes occupied by a value, including tail padding. Always a multiple of alignment (except `packed`, §6.3). |
| Alignment | Address of a value must be a multiple of this power of two. |
| Padding | Bytes inside size that belong to no field. Contents unspecified. |
| Discriminant / tag | Integer identifying the active enum variant. |
| Payload | Fields carried by one enum variant. |
| Niche | A bit pattern of a type that is never a valid value (e.g. null for `&T`), reusable to encode another variant. |
| ZST | Zero-sized type: `size == 0`, alignment ≥ 1 (e.g. unit struct, `()`). |
| Uninhabited | Type with no valid values (empty enum). |
| Exhaustive | A `match` whose arms cover every valid value of the scrutinee. |
| Useful arm | An arm matching at least one value no earlier arm matches. |

---

## 3. Trilingual surface (1:1:1)

Every keyword, attribute name, builtin type name, and diagnostic in this
slice must exist in all three forms with identical semantics. The three
spellings are aliases at the lexer level: a program may mix them, and the
AST, type checker, and codegen must be unable to tell which was used.

Proposed spellings — **tentative, pending user/native-speaker review;
not yet approved, and not implemented**:

| English | Bangla script (proposed) | Banglish (proposed) | Role |
|---|---|---|---|
| `struct` | `কাঠামো` | `kathamo` | struct declaration |
| `enum` | `গণনা` | `gonona` | enum declaration |
| `match` | `মিল` | `mil` | pattern match |
| `repr` | `রূপ` | `rup` | representation attribute |
| `packed` | `ঘন` | `ghono` | `repr` modifier |
| `transparent` | `স্বচ্ছ` | `soccho` | `repr` modifier |
| `align` | `সারি` | `sari` | `repr` modifier |
| `Option` | `বিকল্প` | `bikolpo` | builtin enum |
| `Some` | `কিছু` | `kichu` | `Option` variant |
| `None` | `কিছুইনা` | `kichuina` | `Option` variant |
| `size_of` | `আকার` | `akar` | builtin query |
| `align_of` | `সারিমাপ` | `sarimap` | builtin query |

Rules:

- Identifiers (including Bangla script) are normalized to Unicode NFC
  before comparison; two spellings differing only in normalization are
  the same identifier. This must be tested (§10), not assumed.
- `C` in `repr(C)` is a proper name, identical in all three languages.
- Diagnostics: one message catalogue keyed by error code, three complete
  renderings. A missing translation is a build failure of the compiler,
  never a fallback to English at runtime.
- Acceptance: a test program written three times (EN / Bangla / Banglish)
  must produce byte-identical object code modulo debug-info names.

---

## 4. Structs

### 4.1 Forms (proposed syntax)

```pirbaba
struct Point { x: i32, y: i32 }        // named fields
struct Pair(i32, f64);                  // tuple struct, fields .0 .1
struct Marker;                          // unit struct, ZST
struct Empty {}                         // also a ZST
```

- Field names are part of the type for named structs; tuple structs are
  distinct types even if field types coincide (nominal typing).
- Fields are private to the defining module unless marked public
  (visibility syntax is another slice; layout must not depend on it).
- A struct may not contain itself by value, directly or transitively:
  `struct A { a: A }` and `A -> B -> A` are compile errors naming the
  cycle. Indirection (`Box<A>`, `&A`, `Option<Box<A>>`) breaks the cycle.
- Recursive *size* computation must terminate with that error, never with
  a stack overflow in the compiler.

### 4.2 Default layout — `repr(Pirbaba)` (implicit)

- The compiler **may reorder fields** to minimize padding. Programmers
  must not rely on field order, offsets, or exact size. The only
  guarantees: every field is correctly aligned for its type; size is a
  multiple of alignment; size ≥ sum of field sizes; a ZST field may
  occupy zero bytes (but a ZST with alignment > 1 still raises the
  struct's alignment).
- Reordering must be *deterministic for a given compiler version and
  target* (same input → same layout), even though it is not a stable
  ABI across versions. Nondeterministic layout breaks incremental
  compilation and reproducible builds.
- Suggested algorithm (implementation choice, not semantics): sort by
  decreasing alignment, then decreasing size, stable for ties; place
  each field at the next offset satisfying its alignment. This is the
  classic greedy packing and is optimal for power-of-two alignments
  when field sizes are multiples of their alignments.
- Struct alignment = max field alignment (or 1 if no fields).
  Size = offset after last field, rounded up to alignment.

### 4.3 Worked examples (to become layout tests, §10)

Target assumption for examples: 64-bit, `i8:1/1, i16:2/2, i32:4/4,
i64:8/8, f64:8/8, ptr:8/8` (size/alignment). All examples must be
re-derived per target; 32-bit targets are a separate test matrix row.

| Type | Default size/align | `repr(C)` size/align | Notes |
|---|---|---|---|
| `struct { a: i8, b: i32, c: i8 }` | 8 / 4 (reordered) | 12 / 4 | C: offsets 0,4,8, tail pad to 12 |
| `struct { a: i8, b: i64 }` | 16 / 8 | 16 / 8 | offsets 0,8 either way |
| `struct Marker;` | 0 / 1 | 0 / 1 | ZST; distinct values still distinct types |
| `struct { a: [i8; 3], b: i16 }` | 6 / 2 | 6 / 2 | array align = elem align, size = 3 |
| `struct { a: i8 }` | 1 / 1 | 1 / 1 | no tail padding needed |

### 4.4 Padding rules

- Padding bytes have **unspecified contents**. Safe code cannot read
  them: no field access, no byte-view of a struct in safe code.
- Derived equality/hash must compare field-by-field, never `memcmp`
  (padding may differ between equal values; `memcmp` equality is a bug
  this spec explicitly forbids in generated code).
- Moving/copying a struct may copy padding or not; neither is observable
  in safe code. Codegen may use the cheaper option per target.
- `repr(C)` structs passed to C: padding contents unspecified, matching
  C's own rule. Zeroing padding before FFI is the caller's choice via an
  explicit `unsafe` helper, not a default cost.

### 4.5 Alignment

- Natural alignment per primitive type is target-defined and must match
  the platform C ABI for the corresponding C type (`i32`≡`int32_t`, etc.).
- `repr(align(N))`: `N` a power of two, `1 ≤ N ≤ 2^29` (proposed cap,
  matching common object-format limits; exceeding it is an error, not a
  clamp). Raises struct alignment to at least `N` and size to a multiple
  of `N`. Field offsets unchanged (for `repr(C, align(N))`) — only the
  outer alignment/size grow. Over-aligned values on the stack require
  codegen to realign the stack frame; this is a codegen obligation,
  tested by address-modulo assertions at runtime.
- Alignment of a reference `&T` / `&mut T` is pointer alignment; the
  *pointee* alignment is a validity requirement: creating a misaligned
  reference is UB even if never dereferenced. Raw pointers may be
  misaligned; dereferencing them misaligned is UB (or must use an
  explicit unaligned-read builtin).
- `repr(packed)` lowers alignment to 1 (§6.3); taking a reference to a
  packed field is forbidden in safe code (it could be misaligned);
  reading the field by value (copy out) is allowed.

### 4.6 Unsized last field

A struct may have at most one unsized field (slice, `str`, trait object),
and it must be last. Such a struct is itself unsized: it can exist only
behind a pointer/reference, its size is dynamic, and `size_of` on it is
a compile error. `repr(C)` with an unsized field is an error (C has no
equivalent). This slice specifies the layout rule only; DST coercion
mechanics belong to the pointer/slice slice.

### 4.7 Drop and move order (layout-adjacent, specified here)

- Fields drop in declaration order (not layout order), so reordering for
  packing never changes observable drop behaviour.
- Partial moves out of a struct are tracked per field by the borrow
  checker; layout must expose field offsets to codegen for drop flags
  only where a field is conditionally moved — no drop flag for
  always-initialized fields (zero-cost requirement).

---

## 5. Enums

### 5.1 Forms (proposed syntax)

```pirbaba
enum Shape {
    Circle(f64),                 // tuple variant
    Rect { w: f64, h: f64 },     // struct variant
    Unit,                        // unit variant, no payload
}

enum Colour { Red, Green, Blue } // C-like, no payloads anywhere
enum Never {}                    // empty: uninhabited
```

- Variants are constructors; `Shape::Circle(1.0)` is a value of `Shape`.
- Variant names live in the enum's namespace; importing them unqualified
  is a separate (module) slice decision.
- An enum may not contain itself by value without indirection (same
  cycle rule as structs, §4.1): `enum List { Cons(i32, List), Nil }`
  is an error; `Cons(i32, Box<List>)` is the intended form.

### 5.2 Default layout

Conceptually: discriminant + payload area sized for the largest variant.

- Payload area size/alignment = max over variants of that variant's
  payload laid out as a struct (§4.2 rules within the variant).
- Discriminant type chosen by the compiler as the smallest unsigned
  integer holding all variant indices (1 byte for ≤256 variants, etc.),
  *unless* niche optimization (§7) eliminates it entirely.
- The discriminant may be placed in padding of the payload area if that
  shrinks total size (e.g. tag in the tail padding of the largest
  variant). Placement is unspecified in default `repr`.
- Guarantees (default `repr`): size is a multiple of alignment;
  alignment = max(discriminant alignment, payload alignment);
  size ≤ align_up(discriminant size + largest payload, alignment);
  unit-only enums are no larger than their discriminant.
- `enum Never {}`: size 0, alignment 1 (proposed, matching Rust's `!`
  in practice). No value can be constructed in safe code; a `match` on
  it needs zero arms and is exhaustive (§8.4). Any function returning
  `Never` never returns normally.

Worked examples (64-bit assumptions of §4.3; default `repr`, before
niche optimization):

| Type | Size/align | Reasoning |
|---|---|---|
| `enum Colour { Red, Green, Blue }` | 1 / 1 | 1-byte discriminant, no payload |
| `enum E { A(i32), B }` | 8 / 4 | tag 1 + pad 3 + payload 4; or tag in tail pad → still 8 |
| `enum E { A(i64), B(i8) }` | 16 / 8 | tag + pad to 8, payload 8 |
| `enum E { A, B }` (≈ `bool`-sized) | 1 / 1 | discriminant only |
| `Option<i32>` | 8 / 4 | no niche in `i32`; tag + payload |
| `Option<&i32>` | 8 / 8 | niche: null encodes `None` (§7) |

These numbers are *upper-bound requirements*: an implementation may do
better (e.g. `E { A(i32), B }` in 8 is required; 4 would need a niche
`i32` does not have, so 8 is also the floor). Tests assert exact size
only where this spec guarantees it (§7.3, §6); elsewhere they assert
the bound and alignment, so a better layout never breaks the suite.

### 5.3 Explicit discriminants

```pirbaba
enum Status { Ok = 200, NotFound = 404 }
```

- Allowed only when no variant carries a payload (C-like enums), or
  with `repr(<int type>)` (§6.4) where payload enums get a fixed tag
  type but values still auto-assign unless… — **open question §12.1**:
  whether explicit values + payloads are ever allowed. Default proposal:
  no (matches Rust); revisit only with a concrete FFI need.
- Duplicate discriminant values are a compile error. Values must fit
  the discriminant type; overflow is an error, never wraparound.
- Casting a C-like enum to its integer type is allowed (`as`); casting
  an integer to an enum is **not** allowed in safe code (the value may
  not name a variant) — use a checked conversion returning `Option`,
  or `unsafe` transmute with the UB-on-invalid rule of §1.2.

### 5.4 Validity

The discriminant must always hold a value naming a real variant, and
the payload bytes must be a valid value of that variant's fields.
Safe construction guarantees this; `unsafe` code that breaks it has UB
immediately, and the compiler may assume validity for optimization
(e.g. branch elimination in `match`, niche reasoning in §7).

---

## 6. `repr` — representation control

Syntax (proposed): attribute on the declaration,
`#[repr(C)]`, `#[repr(packed)]`, `#[repr(align(16))]`,
`#[repr(C, align(16))]`, `#[repr(transparent)]`, `#[repr(i32)]` (enums).
Unknown or contradictory combinations are compile errors listing the
conflict; silently ignoring a `repr` is forbidden.

### 6.1 `repr(C)` — C ABI layout

- Struct: fields in declaration order, each at the smallest offset ≥
  previous end satisfying its alignment; struct alignment = max field
  alignment; size rounded up to alignment. Bit-for-bit the layout a C
  compiler produces for the equivalent C struct on the same target
  (System V AMD64 / AAPCS64 / MSVC x64 as applicable). This is verified
  by differential test against `gcc`/`clang`, not by assertion (§10).
- Enum with payloads: layout equivalent to C
  `struct { tag; union { payloads } }` with tag type from §6.4
  (default `i32` under `repr(C)` if unspecified — C's `enum` is
  implementation-defined, so the spec must pick; `i32` proposed).
  Niche optimization is **disabled** under `repr(C)`: the tag is always
  physically present, so C code can read it.
- Unit-only `repr(C)` enum ≡ C `enum` with the chosen integer type.
- Passing/returning `repr(C)` aggregates by value follows the target C
  ABI classification (register vs memory) — codegen obligation, tested
  by calling C functions that take/return such structs (§10).

### 6.2 `repr(transparent)`

- Struct with exactly one non-ZST field (any number of ZST fields):
  layout, size, alignment, and ABI identical to that field. Used for
  newtypes with zero cost, including across FFI.
- Enum with one variant, or… proposal: transparent enums are an error
  in v2 (Rust restricts this too); revisit with a use case.
- More than one non-ZST field under `transparent` is a compile error
  naming the extra fields.

### 6.3 `repr(packed)` and `repr(packed(N))`

- Struct alignment becomes 1 (or `min(N, natural)` for `packed(N)`,
  `N` a power of two); field offsets are declaration order with each
  field's alignment capped at `N` (1 if bare `packed`). No padding
  beyond what capped alignment forces. Size need not be a multiple of
  natural alignment.
- Purpose: wire formats, hardware registers, file headers. It is a
  layout tool, not an optimization: packed field access may compile to
  unaligned loads or byte copies and can be *slower*; docs must say so.
- References to packed fields are forbidden in safe code (§4.5);
  the compiler error must suggest copying the field out first.
- `repr(C, packed)` = C `__attribute__((packed))` equivalent layout,
  for FFI with packed C structs. `repr(packed, align(N))` with
  `N > 1` is contradictory and an error.

### 6.4 `repr(<integer type>)` — enum discriminant type

`#[repr(u8)]`, `#[repr(i32)]`, etc. fix the tag type and hence its
size/alignment. Variant count/values must fit; overflow is an error.
Combinable with `repr(C)`. Without `C`, tag placement remains
unspecified and niche optimization may still apply only if the chosen
tag type leaves a usable niche — proposal: specifying a tag type
**disables** niche elimination of the tag (the programmer asked for a
physical tag of that type); §12.2 records this as an open question.

### 6.5 What `repr` never does

- It never changes semantics: field access, matching, equality, drop
  order are identical under every `repr`. Only layout/ABI change.
- It never makes an invalid value valid, and never licenses reading
  padding or inactive-variant payload in safe code.

---

## 7. Niche optimization and `Option`

### 7.1 The mechanism

If a payload type has bit patterns that are never valid values
(niches), the enum discriminant can be encoded in those patterns
instead of a separate tag word.

Niche-bearing types (proposed set; each entry is a validity invariant
the compiler may rely on):

| Type | Niche | Count of niche values |
|---|---|---|
| `&T`, `&mut T` | null pointer | 1 |
| `Box<T>`, `NonNull<T>` (if/when they exist) | null pointer | 1 |
| `fn(...) -> ...` function pointer | null pointer | 1 |
| `NonZero<i32>` etc. (proposed builtin family) | zero | 1 |
| `bool` | any byte ∉ {0, 1} | 254 |
| `char` | values > U+10FFFF and surrogates | many |
| C-like enum with k variants in a wider tag type | unused tag values | tag range − k |
| struct/enum containing a niche field (recursively) | that field's niches | inherited |

A struct inherits a niche from a field only if that field is always
present and its niche patterns cannot arise from any valid struct
value. An enum inherits niches from a variant payload only under the
same always-present reasoning the layout engine must prove, not guess.

### 7.2 `Option<T>` specifically

`Option<T>` is an ordinary builtin enum (`None | Some(T)`) — no
language magic beyond the niche layout rule and the trilingual names
of §3. Consequences that must hold:

- `Option<&T>`: `None` is the null pointer; size = alignment = pointer.
  This is what makes "no null" (§1.2) free at FFI boundaries: a
  `repr(C)`-compatible nullable pointer is spelled `Option<&T>` /
  `Option<NonNull<T>>`, and safe code still cannot dereference `None`.
- Nested: `Option<Option<&T>>` needs a second niche value; `&T` has
  only one, so size grows (tag byte + pointer, 16/8 on 64-bit).
  `Option<Option<NonZero<u8>>>` can stay 1 byte (two niches: 0 and…
  proposal: second level uses another invalid pattern only if the
  inner type offers ≥2 niches; `NonZero<u8>` offers 1, so it grows).
  The layout engine must compute niche *counts*, not just presence.
- `Option<bool>`: 1 byte (0 = `Some(false)`, 1 = `Some(true)`,
  2 = `None`, say). Exact encoding unspecified; size guaranteed.
- `Option<ZST>`: 1 byte (tag only; payload is free). `Option<Never>`:
  proposed 0 bytes — only `None` is constructible, so no tag needed.
  Flagged §12.3; either answer must be specified and tested.

### 7.3 Guaranteed vs best-effort

To keep layout promises honest, two tiers:

- **Guaranteed** (tests assert exact size; breaking change if violated):
  `Option<&T>`, `Option<&mut T>`, `Option<Box<T>>`, `Option<fn…>`,
  `Option<NonZero<…>>`, `Option<bool>`, `repr(transparent)` newtypes,
  all `repr(C)` layouts. These are the FFI- and performance-critical
  ones programmers will build on.
- **Best-effort** (tests assert only the §5.2 bound): general enum
  niche use beyond one level, tag-in-padding placement, field
  reordering quality. The compiler should do well; the spec does not
  freeze it, so layout can improve without breaking programs.

### 7.4 Safety interaction

Niche optimization is sound *because* safe code cannot forge the niche
pattern (§5.4). Any `unsafe` feature that can (transmute, raw pointer
casts, uninitialized memory) must document that producing e.g. a null
`&T` or a `bool` byte of `2` is UB even if the value is never read —
otherwise the optimizer's niche reasoning becomes a miscompilation.
This is the single most important soundness paragraph in this slice.

---

## 8. Exhaustiveness and unreachable-arm checking

### 8.1 Requirement

Every `match` must be **exhaustive**: for every valid value of the
scrutinee type, at least one arm matches. Non-exhaustive `match` is a
compile error that must include a **witness**: a concrete pattern not
covered (e.g. `Shape::Rect { .. }` or `Some(0..=9)`), rendered in all
three languages. "Non-exhaustive" without a witness is a failed
diagnostic (§11).

Arms that can never match (fully covered by earlier arms) produce an
**unreachable-arm warning** (error under a deny-warnings flag), also
with the covering arm identified where feasible.

### 8.2 Pattern language in scope

- Wildcard `_`, bindings `x`, `ref`/`mut` bindings (borrow slice owns
  the binding-mode rules; this slice owns coverage).
- Enum variant patterns, struct patterns (named + `..` rest), tuple
  patterns, nested combinations to arbitrary depth.
- Literals: integers, `char`, `bool` (`true`/`false`), string literals
  (coverage: a string literal covers only itself; `&str` matches need a
  wildcard arm — the checker must not pretend otherwise).
- Ranges `a..=b`, `a..b` over integers and `char`; empty ranges are an
  error; range coverage arithmetic must handle type extremes
  (`i64::MIN..=i64::MAX` is exhaustive for `i64`) without overflow in
  the compiler.
- Or-patterns `p1 | p2` at any nesting level; all alternatives must
  bind the same names with the same types (type-checker rule, noted
  here because it constrains the matrix algorithm).
- Guards `pattern if cond`: a guarded arm covers **nothing** for
  exhaustiveness purposes (the guard may fail) and does not make later
  arms unreachable. This is the conservative, Rust-matching rule.

### 8.3 Algorithm (design)

Standard pattern-matrix usefulness algorithm (Maranget-style), as used
by Rust/OCaml:

1. Compile arms to a matrix of pattern vectors (one column per
   scrutinee component; struct/tuple patterns expand into columns).
2. `useful(matrix, row)` decides both checks: the match is exhaustive
   iff a wildcard row is *not* useful w.r.t. the arm matrix; arm *i*
   is reachable iff its row is useful w.r.t. arms before it.
3. Specialization per constructor (enum variant, `true`/`false`,
   integer ranges as interval sets) with a default matrix for
   wildcard/binding rows.
4. Witness generation: when the wildcard row is useful, reconstruct a
   concrete uncovered pattern from the specialization path, expanding
   wildcards inside constructors to `..`/named-field form for display.
5. Integer/char columns use interval-set splitting, not enumeration:
   matching on `i64` must be as fast as matching on `i8`. Pathological
   matrices (exponential blow-up) must degrade to a bounded search
   with a "could not prove exhaustiveness, add a wildcard" error
   rather than hanging the compiler — compile-time budget, §11.3.
   The bound and its diagnostic are part of the spec, not an accident.

Correctness of this algorithm is safety-adjacent: a wrongly-accepted
non-exhaustive match would need a runtime fallback. There is none:
codegen may assume exhaustiveness and emit an unreachable trap on the
impossible path. A checker bug is therefore a soundness bug, and the
test plan (§10) treats it that way (brute-force differential testing
on small types).

### 8.4 Special cases

- **Empty enum**: `match never {}` (zero arms) is exhaustive; any arm
  is unreachable. This is how uninhabitedness is *used*, e.g. proving
  a branch impossible without `unsafe`.
- **`#[non_exhaustive]` enums/structs** (proposed attribute, name
  trilingual per §3): outside the defining crate/module, matches must
  include a wildcard arm even if all current variants are listed, so
  adding a variant is not a breaking change. Inside the defining
  crate, full checking applies. Struct form: outside code cannot
  construct it with a literal nor match without `..`.
- **Private variants/fields**: a variant not visible to the matching
  module counts as uncovered unless a wildcard arm exists; the witness
  diagnostic must not leak the private variant's name/shape — it says
  "a variant not visible here" (×3 languages). (Whether v2 has
  crate-private variants at all is §12.4.)
- **Boolean**: `true`/`false` arms are exhaustive; `true`/`_` makes a
  later `false` arm unreachable.
- **`Option`**: `Some(_)` + `None` exhaustive; `Some(_)` alone errors
  with witness `None`.
- Float patterns: literal float patterns are **forbidden** (proposal;
  NaN/equality pitfalls) — match floats with guards. If allowed later,
  they cover only themselves, like strings.

### 8.5 `if let` / `while let` / `let … else`

Sugar over `match` (syntax owned by the control-flow slice). Rules
inherited here: the pattern need not be exhaustive where an `else`
exists; `let … else` requires the `else` block to diverge, and the
checker must verify divergence, not assume it. Refutable patterns in
plain `let` are an error suggesting `let … else` / `match`.

---

## 9. Implementation design (when built — not yet built)

Pipeline placement: parse → resolve names → type-check declarations →
**layout** → borrow-check → exhaustiveness (needs resolved types;
runs with/after type checking, before codegen) → codegen.

- **Layout engine**: pure function `layout(type, target) -> Layout
  { size, align, field_offsets / variant_layouts, niche: Option<Niche> }`,
  memoized per monomorphized type. Cycle detection via an in-progress
  set (§4.1). All arithmetic checked: size overflow beyond `isize::MAX`
  (proposed cap, Rust-matching) is a compile error naming the type,
  never a wraparound. Layout must be computable for the bootstrap
  seed in assembly — keep the algorithm simple, allocation-light, and
  free of hash-map iteration order dependence (determinism, §4.2).
- **Target description**: primitive size/align table per target is
  data, not code; adding a target adds a table row plus ABI tests.
- **Exhaustiveness checker**: matrix algorithm of §8.3 over resolved,
  typed patterns; interval sets for integer columns; witness
  reconstruction; hard work bound with graceful diagnostic.
- **Codegen obligations**: discriminant writes/reads at the layout's
  tag offset/encoding; niche encoding/decoding at construction and
  match; packed field access via unaligned ops; over-aligned stack
  slots; `repr(C)` aggregate ABI classification; unreachable trap on
  the exhaustiveness-proven-impossible path (never a fallthrough).
- **No runtime component**: layout and exhaustiveness are entirely
  compile-time. Any runtime cost attributed to them is a bug.

Bootstrap note: the assembly seed needs only the subset required to
compile the self-hosted compiler; which subset that is must be listed
explicitly when the bootstrap slice is written, and the full spec here
remains the target. Subset ≠ changed semantics: seed-compiled and
self-hosted compilers must agree on layout for every type both accept.

---

## 10. Test plan (to be written with the implementation)

No test below exists yet. Each maps to an acceptance gate in §11.

### 10.1 Layout unit tests
- Static assertions (`const _: () = assert!(size_of::<T>() == N)`)
  for every row of §4.3, §5.2, §7.2, plus align/offset assertions for
  `repr(C)` types. Exact-size asserts only for §7.3-guaranteed and
  `repr(C)` types; bound asserts elsewhere.
- Property tests: random struct/enum shapes → size multiple of align,
  fields within size, field offsets aligned, size ≥ largest field,
  `repr(C)` size ≥ default size, packed size ≤ C size.
- Cycle types, oversized types, bad `align(N)`, contradictory `repr`:
  compile-fail tests with snapshot diagnostics ×3 languages.

### 10.2 ABI differential tests vs C
- Generate C structs/enums equivalent to `repr(C)` Pirbaba types;
  compile with `gcc` and `clang`; compare `sizeof`/`_Alignof`/
  `offsetof` for every field. Any mismatch is a release blocker.
- Call C functions taking/returning `repr(C)` structs by value
  (small, large, float-containing, over-aligned) and vice versa;
  verify field values round-trip. This catches ABI classification
  bugs that offset tests cannot.

### 10.3 Niche tests
- Exact sizes for the §7.3 guaranteed list, incl. nested `Option`.
- Runtime: `Option<&T>` round-trips through an FFI nullable pointer;
  `None` arrives as null in C, non-null arrives as `Some`.
- Negative: `repr(C)` enum with reference payload still has a
  physical tag (size proves niche disabled).

### 10.4 Exhaustiveness tests
- Golden cases: every §8.4 special case; nested enum-in-struct-in-
  tuple; or-patterns; ranges at type extremes; guards covering
  nothing; witness text snapshot ×3 languages.
- **Brute-force differential**: generate small types (bool, 3-variant
  enums, `Option<bool>`, pairs thereof — total value count ≤ a few
  hundred) and random arm sets; enumerate all values, compute true
  coverage by evaluation, compare with checker verdict and with
  unreachable-arm verdicts. Thousands of generated cases, seeded and
  reproducible. Any disagreement is a soundness bug (§8.3).
- Compile-time stress: wide enums (256+ variants), deep nesting,
  many-arm integer matches; checker must finish within the §11.3
  budget or emit the bounded-search diagnostic — never hang.

### 10.5 Trilingual tests
- Same program in EN / Bangla / Banglish → identical layout assertions
  pass and object code matches (§3). NFC-normalization equivalence
  test. Missing-translation build failure test (remove a catalogue
  entry in a scratch build; compiler build must fail).

### 10.6 Runtime behaviour tests
- Packed struct field read/write at unaligned addresses; reference-to-
  packed-field rejected at compile time.
- Over-aligned struct: every allocation (stack, heap, static, array
  element) address ≡ 0 mod N, asserted at runtime.
- Drop order = declaration order under field reordering (§4.7),
  observed via drop side-effects in a test harness.
- Derived equality ignores padding: construct equal structs with
  deliberately different padding (via `unsafe` byte writes in the
  test only), assert equality and equal hashes.

---

## 11. Acceptance criteria — C / Rust / Go

All criteria are **gates to pass with recorded numbers**, per charter.
Until then the honest status of every row is NOT MEASURED.

### 11.1 vs C (speed and ABI)
- Layout: `repr(C)` ≡ C layout on every supported target, proven by
  §10.2 differential tests against `gcc` (and `clang` where available).
- Size: default-`repr` struct/enum size ≤ equivalent hand-written C
  struct/tagged-union size on a fixed benchmark corpus of type shapes;
  strictly smaller where niche/reordering applies, and the corpus
  must include such cases so the win is demonstrated, not asserted.
- Speed: field access, enum construction, and `match` dispatch compile
  to code with no overhead vs the C equivalent (struct field load,
  `switch` on tag). Measured: microbenchmarks (dispatch loop, struct
  array traversal) compiled Pirbaba vs `gcc -O2`, same machine, median
  of N runs, geomean reported. Gate proposal: geomean within 5% of C
  on this slice's benchmarks; any regression >5% is investigated and
  reported, not averaged away. Numbers, machine, and compiler versions
  recorded with the result.

### 11.2 vs Rust (safety and expressiveness)
- Same guarantees: no null, no invalid discriminant, no misaligned
  reference, no uninitialized read — in safe code, by construction.
  Demonstrated by §10.4 differential tests + compile-fail suite, and
  by the absence of any safe-code path around §5.4/§7.4.
- Niche parity: every §7.3 guaranteed size matches Rust's size for the
  analogous type on the same target (checked against a reference
  Rust program printing `size_of`/`align_of`).
- Exhaustiveness parity: for a corpus of matches ported from Rust,
  accept/reject/witness quality comparable; specifically, no match
  Rust rejects for non-exhaustiveness may be accepted here.
- Where Pirbaba deliberately differs from Rust (e.g. §12 open
  questions), the difference is documented with rationale — silent
  divergence is a defect.

### 11.3 vs Go (compile speed)
- Layout + exhaustiveness checking add no superlinear blow-up on
  realistic code: compile-time benchmark on a fixed corpus (generated
  modules with many struct/enum declarations and matches), Pirbaba
  wall-clock vs `go build` on an equivalent-shape Go corpus and vs
  `rustc` for reference. Gate proposal: within 2× of Go on this
  corpus at first implementation, tightening as the compiler matures;
  the §8.3 work bound guarantees the pathological case degrades to a
  diagnostic, not a hang.
- Incremental: changing a struct field invalidates dependents only;
  layout of unchanged types is not recomputed (memoization, §9) —
  verified by timing, not by reading the code.

### 11.4 Slice-level done definition
This slice is done when: implementation exists; §10 tests pass in CI;
§11.1–11.3 numbers are recorded in the repo with machine/compiler
versions; trilingual surface (§3) is complete with user-approved
spellings; and open questions (§12) are either resolved or explicitly
deferred by the user. Spec alone — this document — completes none of it.

---

## 12. Open questions for the user

1. Explicit discriminant values on payload-carrying enums (§5.3):
   forbid (proposed) or allow with `repr(int)`?
2. Does `repr(u8)` etc. disable niche tag elimination (§6.4)?
3. `Option<Never>` size 0 or 1 (§7.2)? `Never` size/alignment final?
4. Private enum variants and `#[non_exhaustive]` in v2, or defer (§8.4)?
5. Bangla/Banglish spellings in §3 — approve, correct, or replace?
   (Native-speaker judgement required; proposals are placeholders.)
6. Float literal patterns: forbid (proposed, §8.4) or allow?
7. Maximum alignment cap and maximum type size (§4.5, §9) — confirm
   the proposed `2^29` / `isize::MAX` values.
8. Tuple structs and unit structs in v2, or named-only for bootstrap?

---

## 13. Honest status

- Implemented: **nothing**. No lexer, parser, checker, layout engine,
  codegen, or tests for this slice exist in the repo.
- Measured: **nothing**. No C/Rust/Go comparison has been run.
- This document is a design contract for future work, written so the
  implementation can be checked against it line by line. Where it
  proposes (syntax, spellings, caps, gates), it says so; proposals
  need user approval before they harden into language.
