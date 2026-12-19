# 27 — Types: Arrays, Slices, and `str` (v2)

Status: **SPECIFICATION ONLY — UNIMPLEMENTED.**

Nothing in this document is implemented, compiled, tested, or measured yet.
There is no Pirbaba compiler code for arrays, slices, or `str` behind this
file, no test suite has been run against it, and no performance, safety, or
compile-time claim in it has been verified. Every "must" below is a
requirement on a future implementation, and every number is a proposed
acceptance threshold, not a result. This document must not be cited as
evidence that any of this works.

Scope of this slice: fixed-size arrays `[T; N]`, slices `[T]`, the string
slice type `str`, their fat-pointer representation, bounds checking, the
UTF-8 invariant of `str`, and indexing/slicing semantics.

Out of scope (separate slices, referenced only where they touch this one):
owned growable buffers (`Vec<T>`, `String`), iterators in full, pattern
matching in full, `char` in full, FFI string types (`CStr`), formatting,
and Unicode algorithms beyond UTF-8 validity (normalization, grapheme
clusters, case folding, collation). Where this spec needs those, it states
the interface it assumes and marks it as an assumption.

Charter constraints that bind this slice (from `CHARTER.md`):

1. Trilingual 1:1:1 — every keyword, type name, builtin, and diagnostic
   introduced here needs an English, Bangla-script, and Banglish spelling
   of equal standing. This document uses the English spellings only as
   placeholders. It does **not** invent the Bangla/Banglish spellings; those
   belong to the lexicon slice. Acceptance of this slice is blocked until
   the 1:1:1 spellings for everything named here exist and are tested
   (see §11). An English-only implementation of this spec is not done.
2. Fast as C, memory-safe as Rust, compile-time fast as Go — each is a
   measured gate (§12), not a slogan. No claim without numbers.
3. Accurate over volume — a small correct subset beats a large
   half-checked one. The bootstrap subset is defined in §10.

---

## 1. The three types at a glance

| Type        | Sized? | Length known | Owns storage? | Element / unit      |
|-------------|--------|--------------|---------------|---------------------|
| `[T; N]`    | yes    | compile time | yes (inline)  | `T`                 |
| `[T]`       | no     | run time     | no (view)     | `T`                 |
| `str`       | no     | run time     | no (view)     | UTF-8 bytes         |

- `[T; N]` is a value type. It lives wherever a value lives: stack slot,
  struct field, static, heap allocation owned by something else.
- `[T]` and `str` are **unsized** (dynamically sized) types. A bare `[T]`
  or bare `str` can never be a local variable, a struct field (except as
  the last field of a struct, deferred — see §9), a function argument, or
  a return value. They are only ever handled behind a pointer-like type:
  `&[T]`, `&mut [T]`, `&str`, `&mut str`, and later `Box<[T]>`,
  `Box<str>`, `Rc<[T]>`, etc. Those pointer-like values are **fat
  pointers** (§3).
- There is no null slice and no null `str`. Absence is `Option<&[T]>` /
  `Option<&str>`. An empty slice/`str` is a real, valid value (§3.3).
- There is no implicit array-to-pointer decay (unlike C). An array does
  not silently become a pointer to its first element. The only implicit
  conversion is the unsizing coercion `[T; N] → [T]` behind a reference
  (§4.3), which keeps the length.

## 2. Arrays `[T; N]`

### 2.1 Form

- `N` is a compile-time constant expression of type `usize`. `N` may be
  `0`. Negative or non-constant `N` is a compile error.
- `[T; 0]` is a zero-sized type with the alignment of `T`. Indexing it
  always fails the bounds check (§5); slicing it with `0..0` succeeds.
- Nested arrays are ordinary: `[[u8; 4]; 3]` is 3 rows of 4, laid out
  row-major, contiguous, no padding between elements beyond what `T`'s
  own size already includes.

### 2.2 Layout

- Elements are contiguous, in index order, stride exactly `size_of::<T>()`
  (which already includes `T`'s tail padding).
- `size_of::<[T; N]>() == N * size_of::<T>()`, checked for overflow at
  compile time: an array whose size would exceed `isize::MAX` bytes is a
  compile error, not a wrap.
- `align_of::<[T; N]>() == align_of::<T>()`.
- No length header, no vtable, no hidden fields. An array is exactly its
  elements, so it is layout-compatible with a C array of the same element
  type and count (relevant for FFI, §8.3).

### 2.3 Construction and semantics

- Literal: `[a, b, c]` with `N` inferred from the count; repeat form
  `[expr; N]` where `expr` is evaluated once and copied if `T: Copy`,
  otherwise `[expr; N]` requires `expr` to be a constant expression or
  is rejected (no silent per-element re-evaluation of a side-effecting
  expression, and no move-out-of-one-value-into-N-slots). The exact rule
  for non-`Copy` repeat is an open question (§13) but must never
  duplicate ownership.
- Arrays are values: assignment, argument passing, and return copy or
  move the whole array according to whether `T: Copy`. There is no
  reference semantics hiding inside an array.
- Equality (when `T: Eq`) is element-wise; ordering (when `T: Ord`) is
  lexicographic. Hashing (when `T: Hash`) hashes elements in order.
  These are derived, not built-in magic, and cost O(N).

## 3. Slices `[T]`, `str`, and fat pointers

### 3.1 Fat-pointer representation

A reference to a slice or `str` is a two-word fat pointer:

```
&[T]   = { ptr: *const T,  len: usize }   // len counts ELEMENTS
&mut [T] = { ptr: *mut T,  len: usize }
&str   = { ptr: *const u8, len: usize }   // len counts BYTES
&mut str = { ptr: *mut u8, len: usize }
```

- On the x86-64 bootstrap target each fat pointer is 16 bytes, alignment
  8. Field order is pointer first, length second. This order is part of
  the ABI (§8) and must be pinned by tests, not left to chance.
- `len` for `[T]` is a count of elements, never bytes. `len` for `str`
  is a count of UTF-8 bytes, never characters. The two must never be
  confused in the API: `str` length accessors are named to say "bytes"
  (§6.4).
- A fat pointer is `Copy` when shared (`&[T]`, `&str`); `&mut [T]` /
  `&mut str` are move-only, as with all exclusive references.
- Fat pointers are not C-compatible. There is no C type with this layout
  guaranteed; passing `&[T]`/`&str` across an `extern "C"` boundary is a
  compile error (§8.3).

### 3.2 Validity invariants of a fat pointer

In safe code, every `&[T]` / `&mut [T]` / `&str` / `&mut str` value must
satisfy all of the following at all times. Producing one that does not is
undefined behaviour, reachable only through `unsafe` (§7):

1. `ptr` is non-null and aligned to `align_of::<T>()` (for `str`,
   alignment 1) — **even when `len == 0`**.
2. `ptr` points to `len` consecutive, initialized, valid `T` values
   (for `str`: `len` bytes forming valid UTF-8, §6), or `len == 0` and
   `ptr` is a dangling-but-aligned pointer that is never dereferenced.
3. The total byte size `len * size_of::<T>()` does not exceed
   `isize::MAX`, and the byte range does not wrap the address space.
4. The pointed-to elements are not concurrently mutated through another
   pointer in violation of the borrowing rules: a live `&[T]` means no
   `&mut` alias to overlapping elements exists (except through
   interior-mutability types, owned by another slice); a live
   `&mut [T]` is exclusive over its whole range.
5. The referent outlives the reference (lifetime rules, owned by the
   borrow-checker slice; this slice assumes them and must not weaken
   them).

### 3.3 Empty slices and empty `str`

- `&[]` and `""` are valid values with `len == 0` and a non-null, aligned
  `ptr` (e.g. the address of a static zero-length allocation or an
  aligned dangling address such as `align_of::<T>()` itself as an
  address). They are not null, and comparing them against anything is
  ordinary value comparison.
- Slicing any slice/`str` down to empty at either end, including at
  `len`, is legal and yields such a value (§5.3).

## 4. Creating slices and `str` values

### 4.1 From arrays

- `&array` where `&[T]` is expected coerces: `ptr = &array[0]` (or an
  aligned dangling pointer if `N == 0`), `len = N`. Same for
  `&mut array → &mut [T]`.
- Explicit forms `array.as_slice()` / `array.as_mut_slice()` do the same
  without relying on coercion context.

### 4.2 From string literals

- A string literal `"..."` has type `&'static str`. Its bytes are
  validated as UTF-8 at compile time (the source encoding guarantees
  this for literal text; escape sequences such as `\xNN` that would break
  UTF-8 are a compile error in a `str` literal and belong in a byte-string
  literal `b"..."` of type `&'static [u8; N]`, if byte strings are
  adopted — open question, §13).
- Literal storage is read-only static data; `&mut str` can never point
  into it.

### 4.3 Coercions (complete list for this slice)

Only these implicit conversions exist. Anything not listed is an error,
not a coercion:

1. `&[T; N] → &[T]`, `&mut [T; N] → &mut [T]` (unsizing).
2. `&mut [T] → &[T]`, `&mut str → &str` (reborrow / weakening).
3. `&str → &[u8]` is **not** implicit; it is the explicit method
   `as_bytes()` (§6.4). Byte view of text is a deliberate act.
4. No coercion from `[T]`/`str` back to an array. Going from a slice to
   `[T; N]` is a checked conversion that fails (returns `Option`/`Result`
   or panics in the `try_into().unwrap()` style) when `len != N`.
5. No coercion between `&[T]` and `&[U]` for `T != U`, even if sizes
   match. Reinterpretation is `unsafe` territory (§7).

### 4.4 Checked construction from bytes

- `str::from_utf8(bytes: &[u8]) -> Result<&str, Utf8Error>` validates
  the whole input (§6.2) and is O(len). `Utf8Error` reports the byte
  offset of the first invalid sequence and, where determinable, the
  length of the invalid subsequence — matching Rust's `Utf8Error`
  semantics so behaviour is familiar and testable against it (§12.2).
- A lossy variant (replacement character U+FFFD) may exist in the
  standard library but is not part of the core type; if added, it must
  allocate and therefore belongs with `String`, not here.

## 5. Indexing and bounds checks

### 5.1 Index type

- The index of `a[i]` is `usize`. There is no signed indexing and no
  negative-index-from-the-end syntax. Indexing with a signed integer is
  a compile error; converting is the programmer's explicit, checked act
  (e.g. `usize::try_from(i)`), so a negative value becomes a handled
  error at the conversion site instead of a wild offset.
- Indexing with a non-integer is a compile error. There is no
  user-defined index type in the bootstrap; whether an `Index` trait is
  adopted later is an open question (§13). Built-in indexing is defined
  for: arrays by `usize`, slices by `usize`, and arrays/slices/`str` by
  range (§5.3). `str` by `usize` is **forbidden** (§6.3).

### 5.2 Single-element indexing `a[i]`

Semantics, for `a: [T; N]`, `a: &[T]`, `a: &mut [T]` (and place
expressions thereof):

1. Evaluate `a` (place) and `i` once each, in that order.
2. **Bounds check:** if `i >= len(a)`, the program panics (§5.4). The
   check is unsigned comparison against the length; there is no wrap,
   no clamp, no modulo, no reading of adjacent memory.
3. Otherwise `a[i]` denotes the place `*(ptr + i)`. As an rvalue it
   copies or moves out of that place under the usual rules (move-out of
   a slice element through `&mut [T]` is not allowed for non-`Copy` `T`
   without replacement, exactly as for any borrowed place). As an
   lvalue, `a[i] = v` requires `a` to be mutable / `&mut`, and the
   bounds check happens before any write: a failed check writes nothing.
4. `&a[i]` / `&mut a[i]` borrow that one element, with the same check.
   The resulting reference's lifetime is tied to the borrow of `a`.

Auto-dereferencing: indexing works through one level of reference
transparently (`v[i]` where `v: &[T]`), and through arrays by value.
It does not chain through arbitrary user types in the bootstrap.

### 5.3 Range indexing (slicing) `a[lo..hi]` and friends

Forms: `a[lo..hi]`, `a[lo..]`, `a[..hi]`, `a[..]`. Inclusive ranges
(`lo..=hi`) for slicing are **not** adopted: they cannot express an empty
slice at the end and invite off-by-one at `len`. (Open to revisiting,
§13, but the default is Rust's choice, for Rust's reasons.)

Semantics for slices/arrays, producing `&[T]` or `&mut [T]` matching the
mutability of the input borrow:

1. Missing bounds default: `lo = 0`, `hi = len(a)`.
2. **Checks, all of them, before producing anything:**
   `lo <= hi` and `hi <= len(a)`. (This implies `lo <= len(a)`.)
   Failure of either is a panic (§5.4) that reports which check failed.
3. Result: `{ ptr: a.ptr + lo, len: hi - lo }`. Pointer arithmetic is
   performed only after the checks, so `ptr + lo` is always within the
   allocation or one-past-the-end; `lo == len` with `hi == len` yields
   the empty slice at the end, which is legal.
4. The result borrows from `a`: `&a[lo..hi]` cannot outlive `a`, and
   `&mut a[lo..hi]` excludes other access to `a` for its lifetime.
   Splitting one `&mut [T]` into two disjoint `&mut [T]` is not done by
   two slicing expressions (the borrow checker rightly rejects the
   second); it is the library operation `split_at_mut(mid)`, which
   checks `mid <= len` once and returns both halves. Its soundness
   argument (disjointness by construction) must be written down with its
   implementation, since it internally uses `unsafe`.

For `str`, range indexing produces `&str` / `&mut str` and adds the
char-boundary checks of §6.3.

### 5.4 Bounds-check failure: defined panic, never UB

- A failed bounds check is a **panic**: a defined, diagnosable program
  failure. It is never undefined behaviour, never a silent wrong answer,
  and never optimized away on the assumption that it cannot happen
  (unless the compiler proves it cannot happen, §5.6).
- The panic message must contain: the operation (index / slice), the
  offending index or bounds, the length, and the source location
  (file, line, column). It must exist in all three languages per the
  charter (diagnostic parity, §11). Message format is pinned by tests so
  it cannot drift silently.
- Whether panic unwinds the stack (running destructors) or aborts the
  process is a language-wide decision owned by the panic slice, not this
  one. This slice requires only: (a) bootstrap may abort after printing
  the diagnostic; (b) whichever strategy is chosen, a bounds failure
  must not corrupt memory, leak a half-written element, or allow
  execution to continue past the failing access; (c) the choice must be
  documented and identical for array, slice, and `str` failures.
- Panic is for bugs. The non-panicking alternatives are first-class API
  and must exist from the start, not as an afterthought:
  - `a.get(i) -> Option<&T>`, `a.get_mut(i) -> Option<&mut T>`
  - `a.get(lo..hi) -> Option<&[T]>` (and `get_mut`), returning `None`
    on any failed check instead of panicking
  - `a.first()`, `a.last()`, `a.split_first()`, `a.split_last()` as
    `Option`-returning conveniences
  These compile to the same single comparison, branching to `None`
  instead of the panic path.

### 5.5 What bounds checks cost, and the honest expectation

A bounds check is one unsigned compare and a well-predicted branch.
In loops the compiler is expected to hoist or eliminate most checks
(§5.6); in random-access code one compare per access remains, as in Rust
and Go. This spec does not claim the cost is zero. It requires the cost
to be **measured** against C (§12.1) and the numbers published with any
release that claims C-class speed. If a workload is check-bound, the
sanctioned escapes are, in order: restructure so the check is provably
redundant (iteration instead of indexing), use `get` with a single
branch the programmer controls, or — last — `unsafe` unchecked access
with a written proof (§7).

### 5.6 Check elision: proof, not hope

The compiler may omit a bounds check **only** when it proves
`i < len` (or the range conditions) for every execution reaching that
point. Accepted proof sources include, non-exhaustively:

- constant index into an array of known `N` (`a[2]` where `N = 4`);
  a constant index `>= N` is a **compile error**, not a runtime panic;
- iteration over the slice itself (`for x in a { ... }` needs no check);
- index derived from a range already checked against the same length,
  with no intervening mutation of the length (slices have immutable
  length, which makes this tractable);
- masking (`a[i & 7]` where `len` is a known power of two `>= 8`, etc.);
- a dominating explicit check or `get` that the optimizer can see.

Elision must be **sound under the language semantics**, not under
assumptions about the programmer's intent. Every elision rule needs a
test that would fail if the rule over-fired (§10.2). When in doubt, keep
the check: a kept check is a small cost, a wrongly elided check is a
memory-safety hole, and safety outranks speed in the charter order of
this slice.

## 6. `str` and the UTF-8 invariant

### 6.1 The invariant

Every `str` value, at every moment observable by safe code, contains a
well-formed UTF-8 byte sequence as defined by RFC 3629 / Unicode
Standard Table 3-7:

- 1-byte: `00–7F`
- 2-byte: lead `C2–DF`, one continuation `80–BF` (leads `C0`, `C1` are
  overlong and invalid)
- 3-byte: lead `E0–EF` with the restricted second-byte ranges that
  exclude overlong forms and UTF-16 surrogates `U+D800–U+DFFF`
  (`E0`: second byte `A0–BF`; `ED`: second byte `80–9F`)
- 4-byte: lead `F0–F4` with restricted second-byte ranges that exclude
  overlong forms and code points above `U+10FFFF`
  (`F0`: second byte `90–BF`; `F4`: second byte `80–8F`)
- Continuation bytes never appear alone; a sequence never ends early;
  `F5–FF` never appear.

Consequences that safe code may rely on, and that the implementation
must preserve:

- Decoding never fails and never needs a fallback. `chars()` iteration
  yields exactly the encoded scalar values.
- Byte-wise equality is string equality. Byte-wise lexicographic order
  equals code-point lexicographic order. Hashing the bytes is a valid
  string hash. (No normalization is performed or implied: `"é"` as one
  code point and as `e` + combining acute are different `str` values.)
- The empty `str` is valid. ASCII is a subset: any all-ASCII byte
  sequence is valid UTF-8.

### 6.2 Where the invariant is established

The invariant is established at construction and preserved by every
operation; it is never re-checked on use. Construction points:

1. String literals — validated at compile time (§4.2).
2. `str::from_utf8(&[u8])` — validated at run time, `Result` (§4.4).
   The validator must be correct on every row of Table 3-7, including
   overlongs, surrogates, and truncated sequences at end of input, and
   must report the first error position (§4.4). A fast path for pure
   ASCII (e.g. word-at-a-time / SIMD) is allowed only if it is proven
   equivalent to the scalar validator by differential fuzzing (§10.2).
3. Slicing an existing `str` — preserves validity by the boundary rule
   (§6.3).
4. `unsafe` construction (`from_utf8_unchecked`, `from_raw_parts`) —
   the caller asserts validity; violating it is UB (§7).
5. Future owned `String` operations (`push`, `push_str`, `insert`, …) —
   must preserve validity by construction; specified in that slice,
   constrained by this one.

There is no safe operation that produces a `str` from arbitrary bytes
without validation, and no safe operation that mutates `str` bytes into
invalid UTF-8. In particular `&mut str` does **not** expose
`&mut [u8]`; the mutable byte view is available only through `unsafe`,
or through safe operations that cannot break validity (e.g.
`make_ascii_lowercase` / `make_ascii_uppercase`, which touch only ASCII
bytes and leave multi-byte sequences untouched — to be confirmed in the
library slice, but any such operation must carry that proof obligation).

### 6.3 Indexing `str`: boundaries, not bytes

- `s[i]` for integer `i` is a **compile error**. A byte offset is not a
  character index, and returning "the i-th byte" or "the i-th char"
  under the same syntax as slice indexing would lie about cost and
  meaning. The error diagnostic must teach the alternatives (in all
  three languages): `s.as_bytes()[i]` for a byte, `s.chars().nth(i)`
  for the i-th scalar value (explicitly O(i)), `&s[lo..hi]` for a
  substring.
- `&s[lo..hi]` (and the other range forms) is legal iff, in addition to
  the §5.3 checks, **both `lo` and `hi` lie on char boundaries**: a
  position is a boundary if it is `0`, it is `len`, or the byte at that
  position is not a continuation byte (`(b & 0xC0) != 0x80`). Given the
  invariant, that test is exact.
- Boundary failure is a panic (§5.4) whose message distinguishes it from
  a length failure and names the offending offset. `s.get(lo..hi)`
  returns `None` instead. `s.is_char_boundary(i)` is provided so
  programmers can check without panicking; it returns `false` for
  `i > len` rather than panicking.
- Because both endpoints are boundaries and the whole is valid UTF-8,
  the substring is valid UTF-8. This is the proof that slicing preserves
  the invariant; the implementation relies on it and must not
  re-validate (re-validation would be wasted work and would mask bugs
  in the boundary logic during testing — tests check it externally
  instead, §10.2).

### 6.4 `str` API surface required by this slice

Names are English placeholders pending the lexicon (§11). Minimum set:

- `len_bytes() -> usize` — byte length, O(1). Deliberately not `len()`,
  so nobody mistakes it for a character count. (If the lexicon slice
  prefers `len()` with documentation, that is a naming decision to make
  once, everywhere, in all three languages — but the byte/char ambiguity
  must be impossible to miss.)
- `is_empty() -> bool` — `len_bytes() == 0`.
- `as_bytes() -> &[u8]` — the byte view, O(1), same fat pointer.
- `chars()` — iterator of scalar values (`char`), O(1) amortized per
  step, decoding without failure (§6.1). `char_count()` if provided is
  O(len) and named/documented as such; there is no O(1) character count
  and the API must not pretend otherwise.
- `is_char_boundary(i)`, `get(range)`, slicing per §6.3.
- `starts_with` / `ends_with` / `contains` for `&str` patterns may live
  in the library slice; if present they operate on bytes and are correct
  because UTF-8 is self-synchronizing (a valid pattern cannot match
  across a boundary inside a multi-byte sequence). That argument must be
  recorded where they are implemented.

### 6.5 `char`

Assumed from the primitive-types slice: `char` is a 4-byte Unicode
scalar value (valid range `U+0000–U+10FFFF` excluding surrogates),
enforced on construction. `char::len_utf8()` is 1–4; encoding a `char`
into a `&mut [u8]` buffer of sufficient size always produces valid
UTF-8. If `char` ends up defined differently, §6.4's `chars()` must be
reconciled before either slice is accepted.

## 7. `unsafe` escape hatches

Safe code cannot break §§3.2, 5.2, or 6.1. The following are `unsafe`
and carry caller proof obligations, which must be documented at each
definition in all three languages:

- `get_unchecked(i)`, `get_unchecked_mut(i)`, and range forms — caller
  proves the index/bounds (and, for `str`, the boundaries) valid.
  Violating this is UB, not a panic.
- `slice::from_raw_parts(ptr, len)` / `from_raw_parts_mut` — caller
  proves every invariant in §3.2, including alignment, initialization,
  total size, aliasing, and lifetime.
- `str::from_utf8_unchecked(&[u8])` — caller proves UTF-8 validity in
  addition to the slice invariants.
- Raw pointer arithmetic and dereference generally (owned by the
  pointers slice; constrained here: arithmetic that leaves the
  allocation, other than one-past-the-end, is UB even if never
  dereferenced).

Rules for the implementation itself: every internal use of these (e.g.
inside `split_at_mut`, iterators, `chars()`) must carry a written
soundness argument at the use site. "It obviously works" is not an
argument. The count of such sites in the core library should be small
enough to audit by hand, and they are enumerated in the acceptance
checklist (§11).

## 8. ABI and layout commitments

### 8.1 Fat pointers in registers (x86-64 SysV, bootstrap target)

- Passing `&[T]` / `&str` by value: `ptr` in the first integer register
  of the argument slot, `len` in the second (e.g. `rdi`/`rsi` for the
  first argument). Returning one: `ptr` in `rax`, `len` in `rdx`.
- In memory (struct field, stack spill): `{ptr, len}` in that order,
  16 bytes, alignment 8, no padding.
- These are commitments, not implementation details: assembly-written
  bootstrap code and any future separate compilation depend on them.
  Changing them later is an ABI break requiring a version bump and a
  migration note.

### 8.2 Arrays by value

- Small arrays may be passed in registers under the same classification
  rules as a C struct of the same layout; arrays larger than 16 bytes
  are passed by invisible reference to a caller-made copy (semantics
  remain by-value copy/move; the copy is the callee's). The exact
  threshold and classification must be pinned against the SysV ABI
  document before the FFI slice is accepted, and tested with arrays of
  sizes straddling the boundary (15, 16, 17 bytes; also element sizes
  1, 2, 4, 8, 16).

### 8.3 FFI boundary

- `[T; N]` with FFI-safe `T` may cross an `extern "C"` boundary with C
  array layout. `&[T]` and `&str` may not: a C caller/callee sees
  `*const T` plus a separate length argument, converted explicitly at
  the boundary. Converting `&str` to a NUL-terminated C string is a
  checked, allocating operation (interior NUL is an error), owned by
  the FFI slice; this slice forbids pretending `&str` is already
  NUL-terminated — it is not, and `ptr` must never be handed to C code
  that expects a terminator.

## 9. Deferred and explicitly not in this slice

- Structs with a trailing unsized field (`struct S { n: u32, data: [u8] }`)
  and the fat pointers to them. Deferred; until then unsized types appear
  only directly behind references.
- Slice patterns (`[first, rest @ ..]`) and array patterns beyond plain
  destructuring. Deferred to the pattern-matching slice; nothing here
  may preclude them.
- `Vec<T>` / `String` growth, capacity, reallocation. Separate slice;
  constrained here only in that `&vec[..]` / `&string[..]` must produce
  exactly the fat pointers of §3.
- Iterators beyond the existence of `chars()` and slice iteration
  (`iter`, `iter_mut`, `IntoIterator` for arrays). Their invalidation
  safety follows from borrowing (§3.2.4); their full API is elsewhere.
- SIMD / memchr-class string search. Library concern; correctness
  argument required per §6.4 if adopted.

## 10. Bootstrap subset and test plan

### 10.1 Bootstrap subset (first implementation target)

The smallest honest subset, in dependency order:

1. `[T; N]` for primitive `T`, stack-allocated, literal construction,
   constant and variable indexing with bounds check and panic (§5.4,
   abort flavour acceptable at bootstrap if documented).
2. `&[T]` / `&mut [T]` fat pointers: creation from arrays, passing and
   returning per §8.1, `len`, indexing, range slicing, `get`.
3. `&str` literals, `len_bytes`, `as_bytes`, range slicing with boundary
   checks, `chars()` decoding.
4. `str::from_utf8` with a scalar validator and correct error offsets.
5. Check elision for constant indices and slice iteration only (§5.6);
   further elision only with tests.

Anything beyond this (owned buffers, patterns, DST structs) waits until
the subset passes §11. Per the charter: bootstrap only, then ask the
user for suggestion before expanding.

### 10.2 Tests required (none exist yet)

All of the following are **to be written**; none have been run, because
there is no implementation. Test files, once written, live under
`tests/` in the repo layout; this spec does not create them.

- **Layout tests:** size/alignment of `[T; N]` for several `T`, `N`
  (including `N = 0`); size/alignment/field order of `&[T]`, `&str`;
  register passing verified by an assembly-level test that reads the
  argument registers directly.
- **Indexing tests:** first/last element, single-element array/slice,
  empty array/slice indexing panics with the pinned message; write
  through `&mut` indexing; failed write leaves memory untouched.
- **Bounds tests:** `i == len`, `i == usize::MAX`, `lo > hi`,
  `hi == len + 1`, slicing empty at `len` succeeds, slicing empty
  slice `0..0` succeeds and `0..1` panics; `get` returns `None` for
  each failing case and `Some` for each passing one.
- **Compile-fail tests:** constant index out of range; signed index;
  `str` integer indexing; bare `[T]`/`str` as a local/argument/return;
  `&[T]` across `extern "C"`; non-constant `N`. Each compile-fail test
  pins the diagnostic (all three languages, §11).
- **UTF-8 tests:** every row of Table 3-7, valid and invalid:
  overlongs (`C0 80`, `E0 80 80`, `F0 80 80 80`), surrogates
  (`ED A0 80`), above-range (`F4 90 80 80`, `F5 …`), lone continuations,
  truncated sequences at each length, valid boundary code points
  (`U+007F`, `U+0080`, `U+07FF`, `U+0800`, `U+FFFF`, `U+10000`,
  `U+10FFFF`). Error offsets pinned per case.
- **Differential fuzzing:** `from_utf8` accept/reject and error offset
  compared against Rust's `core::str::from_utf8` over random and
  mutated inputs; slicing/boundary behaviour compared against Rust
  `str` slicing. Any divergence is a bug in Pirbaba until proven
  otherwise, since Rust semantics are the reference this spec adopts.
- **Property tests:** for random valid `str` and random boundary pairs,
  the slice is valid UTF-8 and `a[..k] + a[k..]` reconstructs `a`;
  for random slices and split points, `split_at_mut` halves are
  disjoint and together cover the original.
- **Elision soundness tests:** programs where a check must *not* be
  elided (index computed from input, length from a different slice,
  mutation between check and use) still panic correctly; assembly
  inspection tests confirming checks are absent only in the sanctioned
  cases (§5.6).
- **Aliasing tests (compile-fail):** holding `&a[..]` while mutating
  through `&mut a[..]`; two live `&mut` slices from ordinary slicing;
  using a slice after its array is moved/dropped. (These exercise the
  borrow checker, but the slice-specific shapes must be in the suite.)

## 11. Acceptance criteria for this slice

This slice is accepted only when **all** of the following hold, with
evidence linked from the implementing change. Until then its status
remains "specification only — unimplemented," and no summary may
describe arrays, slices, or `str` as working.

1. The bootstrap subset (§10.1) is implemented; anything beyond it is
   either implemented to this spec or explicitly listed as missing.
2. Every test in §10.2 exists and passes in CI (or the project's
   then-current verification gate), including differential fuzzing
   against Rust with a recorded run (seed, case count, duration).
3. Trilingual parity: every keyword, type name, builtin, method name,
   and diagnostic introduced by this slice exists in English, Bangla
   script, and Banglish with identical semantics, and at least one test
   program per language exercises indexing, slicing, `str` boundaries,
   and each panic message. English-only is a fail.
4. Panic messages match the pinned format, including operation, index/
   bounds, length, and source location, in all three languages.
5. Every internal `unsafe` use site (§7) is enumerated in one place with
   its soundness argument; the enumeration is complete (checked by
   searching the source, not by memory).
6. ABI tests (§10.2 layout, §8) pass, including register-level checks.
7. The measurements of §12 are recorded with machine, compiler versions,
   and raw numbers. A missing measurement is a fail, not a footnote.
8. Open questions (§13) are either resolved and folded into this
   document, or carried forward explicitly with an owner. Silent
   divergence between spec and implementation is a fail.

## 12. Comparison criteria: C, Rust, Go

Per the charter, each comparison is measured, on the same machine, in
the same session, with versions recorded. Thresholds below are proposed
gates for the implementing change to meet or explicitly renegotiate with
the user — they are not results, and meeting them once does not make
them permanently true; they are re-measured at each release that touches
this slice.

### 12.1 Fast as C

Reference: `gcc -O2` (record exact version and flags) on equivalent C
using raw arrays/pointers and explicit lengths — i.e. C written the way
a careful C programmer writes it, not C hobbled to look slow.

Benchmarks (minimum set):

- sum / dot-product over `&[i32]` and `&[f64]` (iteration; checks must
  be fully elided — verified in generated assembly, not assumed);
- random-access gather `a[idx[i]]` with in-bounds indices (checks
  present; this is the honest worst case);
- `memcpy`-equivalent slice copy (`copy_from_slice`) at several sizes;
- byte scan / `memchr`-equivalent over `&[u8]` and `&str`;
- UTF-8 validation (`from_utf8`) on ASCII, mixed, and dense multi-byte
  input, vs a reference C validator.

Gate: geomean of Pirbaba/C wall-time ratios across the set reported;
iteration and copy benchmarks within 5% of C (ratio ≤ 1.05) or the gap
explained by a named, filed cause; gather benchmark ratio reported
without a hard gate at bootstrap but tracked every release, since that
is where bounds checks actually cost. No "fast as C" claim may be made
from a subset of the set, and the raw numbers ship with the claim.

### 12.2 Memory-safe as Rust

Reference: Rust (`rustc`, record version) semantics for `[T; N]`, `[T]`,
`str`, which this spec deliberately mirrors.

Criteria:

- Behavioural parity on the §10.2 suite, including panic conditions
  (same programs panic / succeed), `Utf8Error` offsets, and boundary
  rules, verified by the differential tests and fuzzing — not by
  reading the two specs side by side and nodding.
- No safe program can produce an out-of-bounds access, an invalid
  `str`, a null/dangling fat pointer, or aliased `&mut` slices. This is
  argued from the invariants (§§3.2, 6.1) plus the borrow rules, and
  attacked by fuzzing (random safe programs / random inputs must panic
  cleanly or succeed, never corrupt memory — checked under AddressSanitizer
  or equivalent where the toolchain allows).
- Every divergence from Rust semantics is listed in this document with
  a reason (current deliberate divergences: `len_bytes` naming, §6.4;
  no inclusive-range slicing, §5.3 — which matches Rust; signed
  indexing rejected, §5.1 — matches Rust). An unlisted divergence found
  later is a bug.

### 12.3 Compile-time fast as Go

Reference: `go build` (record version) on a program of comparable size
exercising slices and strings, cold cache and warm cache reported
separately.

Criteria:

- Compile time of the §10.2 test programs and of a generated large
  module (e.g. 10k lines using arrays/slices/`str` heavily) measured
  end-to-end (source to executable) for Pirbaba and Go on the same
  machine.
- Gate: Pirbaba within 2× of Go's wall time on the large module at
  bootstrap, tightening only by explicit decision with numbers in hand.
  The point of the gate is to catch pathological compile-time blowups
  (e.g. re-validating literals, quadratic check-elision analysis)
  early, while the compiler is small enough to fix.
- Bounds-check elision analysis (§5.6) must be near-linear in program
  size; a benchmark that would expose quadratic behaviour is part of
  the suite.

### 12.4 What these criteria do not license

Passing §12.1–12.3 on these benchmarks licenses exactly one sentence:
"on these benchmarks, on this machine, with these versions, Pirbaba
measured X against C/Rust/Go." It does not license "as fast as C,"
"as safe as Rust," or "compiles as fast as Go" as general claims. Those
remain charter goals, re-earned per release.

## 13. Open questions

To be resolved with the user or the owning slice before acceptance
(§11.8). Defaults stated above hold until changed here.

1. Panic strategy: unwind vs abort (panic slice). Bootstrap abort is
   assumed acceptable; final answer affects destructors and FFI.
2. Repeat literal `[expr; N]` for non-`Copy`, non-constant `expr`:
   reject, or require a closure/generator form?
3. Byte-string literals `b"..."`: adopt now or defer?
4. `str` length accessor name: `len_bytes()` vs `len()` (§6.4), decided
   once across all three languages.
5. Inclusive-range slicing `a[lo..=hi]`: stay rejected (§5.3)?
6. User-defined indexing (`Index` trait): adopt later, or keep indexing
   built-in only?
7. Bangla-script and Banglish spellings for every name and diagnostic
   in this slice (lexicon slice) — blocking for acceptance (§11.3).
8. `char` definition confirmation from the primitive-types slice (§6.5).
9. Whether `Box<[T]>` / `Box<str>` (owned unsized) land with the owned-
   buffers slice or earlier; fat-pointer layout is already fixed by §3
   either way.

---

*End of spec. Reminder: unimplemented. No code, no tests, no numbers
exist behind this document yet.*
