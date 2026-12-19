# 83 — Safety: No Null, Uninitialized-Use Rejection, `Option` Safety

**Status: SPEC / DESIGN / TEST PLAN ONLY — UNIMPLEMENTED.**

Nothing in this document is implemented, compiled, run, or measured.
The restart repository (`~/workspace/pirba`) contains only `CHARTER.md`,
`README.md`, and empty `asm/`, `bench/`, `docs/`, `tests/` trees at the
time of writing: there is no lexer, parser, checker, code generator, or
test harness to run any case below against. Every code sample is
illustrative Pirbaba pseudocode in the proposed surface syntax, every
diagnostic code is proposed, and every performance figure is a target
to be measured later — never a result. No claim of C-speed, Rust-safety,
or Go compile-speed is made or implied for this slice.

Governing charter lines for this slice:

- Trilingual 1:1:1 — every keyword/type/builtin/diagnostic in English,
  Bangla script, and Banglish, with no subset.
- Fast as C — measured vs `gcc -O2`, geomean reported, no claim
  without numbers.
- Memory-safe as Rust — ownership/borrow, **no null**, bounds-checked,
  `unsafe` explicit.
- Compile fast as Go — measured compile time.
- Accurate over volume. Bootstrap only, then ask the user.

---

## 1. Scope

In scope:

1. **No null.** No null/nil literal, no nullable bare type, no implicit
   null default, no null dereference reachable from safe code.
2. **Uninitialized-use rejection.** Reading a variable, field, or
   element before it is definitely assigned on every path to the read
   is a compile-time error. No zero-value masking, no undefined
   behaviour, no runtime "uninitialized" sentinel.
3. **`Option<T>` as the only representation of absence**, with
   exhaustive handling, checked elimination, and a test matrix proving
   1 and 2 through it.

Out of scope (owned by sibling slices; this slice depends on them but
does not design them): ownership/borrow checking in full, bounds
checking, integer-overflow policy, panic/`Result` error design beyond
the `Option` interaction in §5.6, concurrency/data-race rules, and the
final trilingual lexicon (see §3.4 — names here are proposals).

Non-goals:

- A garbage collector or runtime null check as the primary mechanism.
  Safety here is static: ill-formed programs do not compile.
- Compatibility with C `NULL`, Go `nil`, or Java-style nullable
  references. Interop converts at the boundary (§6); it does not leak
  nullability into safe Pirbaba types.

---

## 2. Design principles

1. **Absence is a type, not a value of every type.** `T` always holds a
   valid `T`. "Maybe a `T`" is spelled `Option<T>` and nothing else.
2. **Initialization is proven, not defaulted.** The compiler proves
   definite assignment; it never invents a value (no implicit `0`,
   `false`, `""`, empty, or null) to make a program compile.
3. **Elimination is explicit and exhaustive.** Getting a `T` out of an
   `Option<T>` requires handling `None`, or using a combinator whose
   `None` behaviour is in its name/signature (`unwrap_or`, `map`, `?`).
4. **No unchecked escape in safe code.** Any operation that could
   manufacture a null or read uninitialized memory lives behind
   explicit `unsafe`, is auditable by grep, and carries a proof
   obligation (§6.2).
5. **Diagnostics teach.** Every rejection names the variable, shows
   the declaration span and the use span, states the path on which
   assignment is missing when one is known, and suggests the fix —
   in all three languages (§3.4, §7).
6. **Zero-cost where provable.** `Option<T>` handling and definite-
   assignment analysis must not impose runtime cost beyond a
   discriminant test the equivalent C/Rust code also pays; this is a
   measurement gate (§10), not an assumption.

---

## 3. Language rules — no null

### 3.1 No null literal, in any language

There is no literal denoting absence for a bare type. The following
are all compile-time errors in safe and `unsafe` Pirbaba source alike
(FFI declarations are the sole exception, §6.1):

```pirbaba
let a: i32 = null;        // ERROR E8301: no null literal
let b: &i32 = nil;        // ERROR E8301
let c: String = NULL;     // ERROR E8301 (also: unknown name, but the
                          //   diagnostic must recognise the intent)
```

The lexer/parser must recognise the common foreign spellings
(`null`, `nil`, `NULL`, `nullptr`, `None` used as a bare-type value,
and their Bangla/Banglish counterparts once the lexicon is ruled on)
specifically to emit the teaching diagnostic E8301 with the fix
("use `Option<T>` and `None`"), rather than a bare "unknown name".

### 3.2 No nullable bare type, no implicit null default

- Every type `T` — integer, bool, string, array, struct, enum,
  reference `&T` / `&mut T`, owned heap type — is non-nullable. There
  is no `T?` sugar that means anything other than `Option<T>`; if `?`
  suffix sugar is ever adopted it must desugar to exactly `Option<T>`
  with identical diagnostics (open question Q4, §11).
- No declaration form defaults a variable to null: not `let x: &T;`,
  not a struct field omitted from a literal, not an array element, not
  a function return, not a global/static.
- No implicit conversion `T -> Option<T>` or `Option<T> -> T`, and no
  implicit conversion from any integer (including `0`) to a reference
  or pointer type. `Some(x)` is always written, or produced by a
  combinator whose signature says so.
- `Option<T>` is not truthy/falsy. `if opt { ... }` is an error
  (E8305); write `if let Some(x) = opt` or `match`.
- Equality with absence is written `opt == None` only where
  `T: PartialEq` (or via `opt.is_none()`); there is no `== null`.

### 3.3 References are always valid

A value of type `&T` or `&mut T` in safe code always points at a live,
initialized `T`. Creating a reference to an uninitialized place is
rejected by the same definite-assignment analysis as reading it (§4):
`let r = &x;` where `x` is not definitely assigned is E8310, not a
deferred error at `*r`. Raw pointers (`*const T` / `*mut T`, if the
final design has them) exist only inside `unsafe` and FFI signatures;
they are never a safe-code type and never implicitly convertible to
`&T` (§6).

### 3.4 Trilingual surface (proposed, pending user ruling)

Charter: 1:1:1, no subset. The following spellings are **proposals
only** — the lexicon is the user's to rule on, and until ruled, tests
must be written so the English, Bangla, and Banglish forms of every
case are generated from one table, not hand-duplicated (a missing
form is then a test failure, not a silent subset).

| Concept      | English  | Bangla (proposed) | Banglish (proposed) |
|--------------|----------|-------------------|---------------------|
| Option type  | `Option` | `বিকল্প`          | `bikalpo`           |
| Present      | `Some`   | `আছে`             | `ache`              |
| Absent       | `None`   | `নেই`             | `nei`               |
| Match        | `match`  | `মিলাও`           | `milao`             |
| If-let       | `if let` | `যদি ধরো`         | `jodi dhoro`        |

Rules regardless of final spellings:

- The three forms are aliases for one AST node. A program mixing
  languages (`let x: বিকল্প<i32> = Some(1);`) compiles identically to
  the single-language program; diagnostics answer in the language of
  the offending token, with the other two available.
- No form is a second-class subset: every combinator in §5.4, every
  diagnostic in §7, and every test in §8 exists in all three.
- Foreign null spellings in Bangla/Banglish (e.g. a transliterated
  `নাল` / `nal`) get the same E8301 teaching diagnostic as `null`.

---

## 4. Language rules — uninitialized use

### 4.1 Declaration forms

```pirbaba
let x: i32 = 1;        // initialized at declaration
let mut y: i32;        // declared, uninitialized: legal ONLY if
y = 2;                 //   definitely assigned before any use
let z;                 // ERROR: type cannot be inferred from nothing
                       //   (E8311) — annotation required when the
                       //   initializer is deferred
```

- `let x: T;` (deferred initialization) is permitted so branchy
  initialization stays expressible without dummy values:

  ```pirbaba
  let x: i32;
  if cond { x = 1; } else { x = 2; }
  print(x);            // OK: assigned on both paths
  ```

  Whether to keep deferred initialization at all, versus requiring
  expression-form `let x = if cond { 1 } else { 2 };` (Rust allows
  both; Go forces zero values; C allows the dangerous version), is
  open question Q1 (§11). This spec assumes it exists and is checked;
  removing it only deletes test group U2, it does not weaken any rule.
- A deferred-initialized binding is assignable exactly once on each
  path before first use even if not declared `mut` (it is
  initialization, not mutation); a second assignment requires `mut`.
- There is no `let x: T = uninitialized;`, no `= undefined`, and no
  builtin that yields an uninitialized `T` in safe code. Explicit
  zeroing, if wanted, is written `let x: i32 = 0;` — a value the
  programmer chose, visible in the source.

### 4.2 Definite-assignment rule

A read of a place (variable, field, element, dereference target) is
legal only if the place is **definitely assigned**: assigned on every
control-flow path from its declaration to the read, and not moved-from
since. Anything else is error E8310 at compile time. Consequences,
each pinned by a test in §8:

- **Branches:** assignment in only one arm of `if`/`match`, with a read
  after the join, is rejected. Assignment in every arm is accepted.
- **Loops:** a variable assigned only inside a loop body is not
  assigned after the loop (zero iterations is a path), nor at the top
  of the body on the first iteration if the read precedes the
  assignment. `while true { ...; break; }` with assignment before
  every `break` is accepted only if the analysis proves no other exit
  (conservatively rejected if it cannot — soundness over cleverness).
- **Early exits:** `return`, `break`, `continue`, and panic paths are
  edges in the CFG. Assignment after a conditional `return` does not
  cover the returning path if the returned expression reads the place.
- **Moves:** after `let y = x;` moves a non-`Copy` `x`, `x` is in the
  moved-from state; reading it is E8312 (distinct code, same family).
  Reassignment (`x = ...;`) revives it if `x` is `mut`.
- **Partial initialization:** struct fields are tracked individually.
  `let mut p: Point; p.x = 1; print(p.y);` is E8310 on `p.y`;
  `print(p)` before both fields are set is E8310 naming the missing
  field(s). A struct literal missing a field is E8313 — there is no
  `..Default::default()`-style silent fill unless the programmer
  writes it explicitly and the type opts in (sibling-slice decision).
  Array elements are **not** tracked individually (index is dynamic);
  an array is assigned as a whole or built by a constructor/repeat
  expression. Element-wise deferred fill requires an explicit
  builder/`Option<T>` element type — stated plainly so nobody expects
  per-element proof the compiler does not do.
- **References and captures:** taking `&x`, passing `x` by value or by
  reference, capturing `x` in a closure, and matching on `x` are all
  reads. A closure that captures an uninitialized variable is
  rejected at the capture site, not when called.
- **Shadowing:** `let x = x + 1;` reads the outer `x`; if the outer
  `x` is uninitialized that is E8310. The new binding is uninitialized
  until its own initializer completes.
- **Globals/statics:** must have a constant initializer. There is no
  uninitialized global and no zero-initialized-by-default global.
- **Function parameters** are always initialized by the caller; there
  is no optional-parameter-by-null. Optional argument = `Option<T>`
  parameter, written at the call site.

### 4.3 What is *not* an error

- Declaring and never using a deferred variable (warning: unused,
  not an error — it was never read uninitialized).
- Assigning on a path and reading only on that same path.
- Dead code after `return`/`panic!` reading an uninitialized variable:
  unreachable code is warned about, but definite-assignment errors
  are not reported for provably unreachable reads (avoids false
  positives that teach users to add dummy values). Reachability must
  be proven by the compiler, not assumed.

---

## 5. `Option<T>` design

### 5.1 Definition

```pirbaba
enum Option<T> { Some(T), None }
```

A plain generic enum in the core library, not compiler magic — except
that the compiler may apply layout optimisation (§5.5) and the `?`
operator (§5.6) knows its shape. `Option<Option<T>>` is legal and
distinct: `Some(None) != None`, and flattening is explicit (`flatten()`
combinator), never implicit.

### 5.2 Construction and elimination

```pirbaba
let a: Option<i32> = Some(41);
let b: Option<i32> = None;

let v = match a { Some(n) => n + 1, None => 0 };   // exhaustive
if let Some(n) = a { print(n); }                    // partial, explicit
let w = b.unwrap_or(0);                             // named default
```

- `match` on `Option<T>` must cover both variants or a wildcard;
  a missing `None` arm is E8320 (non-exhaustive), never a fallthrough.
- There is **no unchecked extraction in safe code**: no `unwrap()`
  that can panic-or-worse silently, no `.value`, no implicit
  dereference. Whether a *checked, panicking* `unwrap()`/`expect(msg)`
  exists at all (Rust: yes; this spec's leaning: yes but lint-warned
  by default, panic message carries file/line and the `expect` text,
  never undefined behaviour) is open question Q2 (§11). Whichever way
  it is ruled, `unwrap` on `None` must never be UB, never return a
  fabricated `T`, and test group O4 pins the ruled behaviour.
- Pattern binding respects ownership: `match opt { Some(x) => ... }`
  moves `x` out of a non-`Copy` `Option<T>`; matching by reference
  (`match &opt`) borrows. Using `opt` after a moving match is E8312.

### 5.3 Type rules

- `None` alone has no type: `let x = None;` is E8321 (cannot infer
  `T`); annotate `let x: Option<i32> = None;`.
- `Some(x)` where `x: T` has type `Option<T>`; `Some(None)` needs
  annotation for the inner type, same rule.
- `Option<T>` is `Copy` iff `T` is `Copy`; equality/comparison iff
  `T` supports it; ordering, if provided, orders `None < Some(_)`.
- No coercion between `Option<T>` and `Option<U>` for `T != U`, and
  none between `Option<&T>` and `&T` in either direction.

### 5.4 Combinators (core library, all three languages)

Minimum set, each total (defined on `None`, never panics except where
the name says so): `is_some`, `is_none`, `map`, `and_then`, `or_else`,
`unwrap_or`, `unwrap_or_else`, `filter`, `flatten` (on
`Option<Option<T>>`), `zip`, `as_ref` / `as_mut` (borrow the payload
without moving), `take` (replace with `None`, return the old value —
the safe way to move out of a place), `replace`. Combinator names get
Bangla/Banglish aliases under the same 1:1:1 rule as §3.4; the alias
table is generated, not hand-maintained, so a combinator cannot exist
in one language only.

### 5.5 Layout

- Semantics first: an `Option<T>` value is a discriminant plus, when
  `Some`, a valid `T`. Reading the payload of a `None` is impossible
  in safe code because no API exposes it.
- The compiler *may* use niche optimisation (e.g. `Option<&T>` and
  `Option<Box<T>>`-style owned pointers represented as a single
  pointer with the null bit-pattern meaning `None`) **only** where it
  is unobservable in safe code. The null bit-pattern is then an
  internal encoding, never a value safe code can construct, compare
  against, or dereference. Layout/ABI of `Option<T>` is **not**
  guaranteed across versions unless a `#[repr(C)]`-style opt-in is
  designed by the FFI slice; tests must not assert sizes except
  through that opt-in.
- `Option<T>` where `T` is zero-sized is legal; `Some(()) != None`
  must hold observationally.

### 5.6 Interaction with `?` and errors

In a function returning `Option<U>`, `expr?` on `Option<T>` yields the
`T` or returns `None` from the function — early return, not panic.
`?` on `Option` inside a function returning `Result<_, E>` (or vice
versa) is an error unless an explicit conversion is written; absence
and failure are different facts and the type system keeps them so.
Final `Result` design belongs to the error-handling slice; this slice
pins only that `Option` never silently becomes an error or a panic.

---

## 6. `unsafe` and FFI boundary

### 6.1 C interop: null stops at the border

C functions that may return `NULL` are declared with an FFI pointer
type; the binding layer converts immediately:

```pirbaba
extern "C" fn c_lookup(key: *const u8) -> *mut Record;  // unsafe to call

fn lookup(key: &str) -> Option<&Record> {
    unsafe {
        let p = c_lookup(key.as_ptr());
        if p.is_null() { None } else { Some(&*p) }
    }
}
```

- A raw FFI pointer can never be stored in a safe-typed field/variable
  or returned from a safe function; the only exits from `unsafe` are
  `Option<&T>`, `Option<Box<T>>`-equivalents, or a checked error.
- Passing `None` to C as `NULL` is done by an explicit conversion
  (`opt.as_ptr_or_null()`-style, `unsafe` or FFI-only), written at the
  call site — never an implicit coercion of `Option<&T>` to pointer.
- Out-parameters from C (`**T`, `*mut T` written by the callee) are
  modelled as returning `Option<T>`/`Result` in the safe wrapper; the
  wrapper must not read the out-slot on the path where C did not
  write it — that is uninitialized use across the FFI border and the
  wrapper pattern above is the reviewed idiom for it.

### 6.2 `unsafe` obligations

`unsafe` may: dereference raw pointers, construct a reference from a
raw pointer, read/write uninitialized memory via explicit
`MaybeUninit<T>`-style type (name TBD by the unsafe slice), and call
FFI. Each `unsafe` block must carry a `// SAFETY:` comment stating
why no null is dereferenced and no uninitialized value is read; a
missing comment is a lint error in the project's own code. Safe code
must be unable to observe a violation: if safe code can trigger it,
it is a compiler/library bug, full stop — that is the Rust bar this
slice is measured against (§10).

`MaybeUninit<T>` (provisional) is the *only* type that may hold
uninitialized bytes, it is `unsafe` to read from, and it cannot be
converted to `T` without an `unsafe` assume-initialized operation.
It never appears in safe signatures.

---

## 7. Diagnostics

Proposed codes (final numbering is the diagnostics slice's to assign;
the *set* is this slice's contract). Every diagnostic: code, primary
span, declaration span where relevant, one-line cause, one-line fix,
in English, Bangla, and Banglish from one message table.

| Code  | Condition                                             | Fix suggested |
|-------|-------------------------------------------------------|---------------|
| E8301 | null/nil/NULL literal (any language)                  | `Option<T>` + `None` |
| E8302 | bare type used where absence is meant / `T` vs `Option<T>` mismatch | wrap in `Some(..)` or change the type |
| E8305 | `Option<T>` used as a boolean                         | `if let Some(x) = ..` / `is_some()` |
| E8310 | read of possibly-uninitialized place                  | assign on all paths; show a path missing assignment when known |
| E8311 | deferred declaration without type annotation          | annotate `let x: T;` |
| E8312 | read of moved-from place                              | reassign, borrow, or clone |
| E8313 | struct literal missing field(s)                       | name the missing fields |
| E8320 | non-exhaustive `match` on `Option<T>`                 | add the `None` (or `Some`) arm |
| E8321 | `None` with uninferable payload type                  | annotate `Option<T>` |
| E8322 | unchecked extraction attempted in safe code           | `match` / `unwrap_or` / `?` |

Diagnostic quality bar: a beginner reading only the message (in any
of the three languages) can fix the program without searching. The
E8310 message must distinguish "never assigned" from "assigned on
some paths only" — they have different fixes.

---

## 8. Test plan

All tests are **specified, not written or run** — there is no harness
yet. When the bootstrap exists, each case becomes: a compile-pass
case (compiles, runs, asserts output), a compile-fail case (rejected
with exactly the stated code and span class), or a runtime case
(defined panic/behaviour). Every case runs in English, Bangla, and
Banglish surface forms generated from the §3.4 table; a case passing
in one language and missing in another is a failure.

### 8.1 Group N — no null

| ID | Case | Expect |
|----|------|--------|
| N1 | `let x: i32 = null;` and each foreign spelling (`nil`, `NULL`, `nullptr`, Bangla/Banglish forms) | compile-fail E8301, fix mentions `Option` |
| N2 | `let r: &i32 = null;` / `= 0;` | compile-fail E8301 / type error, no int-to-reference coercion |
| N3 | Function returning `&T` with `return None;` | compile-fail E8302 |
| N4 | `let x: Option<i32> = 1;` (implicit wrap) | compile-fail E8302 |
| N5 | `let x: i32 = Some(1);` (implicit unwrap) | compile-fail E8302 |
| N6 | `if opt { }` where `opt: Option<i32>` | compile-fail E8305 |
| N7 | Global `static X: &i32;` with no initializer | compile-fail (no uninitialized/zero global) |
| N8 | Struct field omitted from literal, field type `&T` and `Option<&T>` | compile-fail E8313 both — `Option` fields are not auto-`None` |
| N9 | `opt == null` | compile-fail E8301; `opt == None` compiles where `T: PartialEq` |
| N10 | Safe code naming a raw pointer type / calling `is_null` outside `unsafe`/FFI | compile-fail |

### 8.2 Group U — uninitialized use

| ID | Case | Expect |
|----|------|--------|
| U1 | `let x: i32; print(x);` | compile-fail E8310 "never assigned" |
| U2 | Assign in `if` arm only, read after join | compile-fail E8310 "some paths" |
| U3 | Assign in both arms / all `match` arms, read after | compile-pass, correct value per arm |
| U4 | Assign inside `while` body, read after loop | compile-fail E8310 (zero iterations) |
| U5 | Read at top of loop body, assign later in body | compile-fail E8310 (first iteration) |
| U6 | Assign before loop, reassign in body, read after | compile-pass |
| U7 | Conditional `return x;` before assignment on that path | compile-fail E8310 |
| U8 | `let r = &x;` with `x` uninitialized; closure capturing uninitialized `x` | compile-fail E8310 at capture/reference site |
| U9 | Struct partial init: set `p.x`, read `p.y`; read whole `p` | compile-fail E8310 naming `y` |
| U10 | Struct fields set in different branches, both covered, read whole | compile-pass |
| U11 | Move then read; move, reassign (`mut`), read | E8312; then compile-pass |
| U12 | `let x = x + 1;` shadowing uninitialized outer `x` | compile-fail E8310 |
| U13 | Deferred `let x;` without annotation | compile-fail E8311 |
| U14 | Deferred non-`mut` assigned twice on one path | compile-fail (second assignment needs `mut`) |
| U15 | Unreachable read after `return` | warning only, no E8310 |
| U16 | Nested loops with `break`/`continue` skipping assignment, read after | compile-fail E8310 |
| U17 | Assignment in `match` arm that diverges (`return`), other arms assign, read after | compile-pass |
| U18 | Array built by repeat/constructor read element-wise; deferred array read before whole-array assignment | compile-pass; compile-fail E8310 |

### 8.3 Group O — `Option` safety

| ID | Case | Expect |
|----|------|--------|
| O1 | `match` with only `Some` arm; only `None` arm | compile-fail E8320 both |
| O2 | Exhaustive `match`, `if let`, `if let … else` | compile-pass, correct branch taken for `Some` and `None` inputs |
| O3 | `let x = None;` unannotated; annotated | E8321; compile-pass |
| O4 | Ruled extraction behaviour (Q2): if panicking `unwrap` exists, `None.unwrap()` panics with location, never UB/fabricated value; if not, naming it is E8322 | per ruling, pinned either way |
| O5 | `unwrap_or`, `unwrap_or_else`, `map`, `and_then`, `or_else`, `filter`, `zip`, `flatten` on `Some` and on `None` | runtime: exact expected values, closure not called on `None` where the combinator promises laziness |
| O6 | `Option<Option<i32>>`: `Some(None)`, `None`, `Some(Some(1))` distinguished in `match` and equality | runtime: three distinct outcomes |
| O7 | `?` in `Option`-returning fn: `Some` continues, `None` returns `None` early, later code not executed | runtime |
| O8 | `?` on `Option` in `Result`-returning fn (and vice versa) | compile-fail, conversion suggested |
| O9 | Move out via `match`, then use the `Option` again; `take()` then use (now `None`); `as_ref()` borrow then use original | E8312; compile-pass with `None` observed; compile-pass |
| O10 | `Option<&T>` from a lookup that misses: no dereference path exists without handling `None` | compile-pass program returns `None`; variant that dereferences unconditionally is compile-fail |
| O11 | `Option<()>` `Some(())` vs `None`; `Option<bool>` `Some(false)` vs `None` | runtime: distinct, `Some(false)` is not absence |
| O12 | FFI mock: C stub returning `NULL` and non-`NULL` through the §6.1 wrapper | runtime: `None` / `Some` respectively, no crash, no null escapes into safe type |
| O13 | Same program in English / Bangla / Banglish / mixed surface | identical compile result and output in all four |
| O14 | `Option<T>` in struct field, array element, function parameter and return, nested in another enum | compile-pass; missing-field and non-exhaustive variants compile-fail as in N8/O1 |

### 8.4 Negative-space / adversarial cases

- A1: Definite-assignment through aliasing — assign via one reference,
  read the original: the analysis must be sound (reject if it cannot
  prove), never accept-and-read-garbage.
- A2: Assignment inside a closure called conditionally, read after:
  rejected (closure call is not an assignment edge the analysis
  trusts) unless a future effect system proves otherwise.
- A3: Very large branch/loop nest (generated, e.g. 10⁴ CFG blocks):
  analysis terminates quickly (§10 compile-time gate) and stays sound.
- A4: Fuzzed/generated programs mixing groups N/U/O: compiler never
  crashes, never emits an internal error, and every accepted program
  runs without null dereference or uninitialized read under the
  runtime checks/sanitizers available at that bootstrap stage.
- A5: `unsafe` misuse is out of the safe guarantee by definition, but
  a test pins that the *safe* surface offers no route around it:
  no safe transmute, no safe raw-pointer construction, no safe
  `MaybeUninit` read.

---

## 9. Implementation sketch (design only)

1. **Lexer/parser:** recognise foreign null spellings as a dedicated
   error token carrying E8301; parse deferred declarations
   (`let x: T;`); `Option`/`Some`/`None` are ordinary generic-enum
   names resolved through the trilingual alias table.
2. **Type checker:** no nullability flag on types at all — absence
   exists only as the `Option<T>` enum type, so there is no
   "nullable" bit to forget to check. Exhaustiveness checking covers
   `Option` as it covers every enum.
3. **Definite-assignment analysis:** flow-sensitive dataflow over the
   CFG. Per place (variable, and per struct field) a state lattice
   `Uninitialized ⊑ Initialized`, plus `Moved` for non-`Copy` places;
   join at merges is intersection of "definitely assigned" sets;
   loops iterate to fixpoint; `return`/`break`/`continue`/panic are
   edges; reads check membership and emit E8310/E8312 with the
   declaration span and, where the analysis can name one, an example
   path lacking assignment. The analysis is intra-procedural:
   parameters enter `Initialized`, calls are reads of arguments and
   never assign to caller locals (no out-parameters in safe code).
4. **Code generation:** `Option<T>` as discriminant + payload, niche
   optimisation only where unobservable (§5.5); definite assignment
   is fully static — zero runtime checks, zero runtime cost. Any
   runtime check appearing in generated code for this slice is a bug
   against the §10 budget, to be caught by inspecting output, not by
   hoping.
5. **Diagnostics:** one message table keyed by code, three language
   columns; a missing column fails the build (1:1:1 enforced
   mechanically, not by review).

Soundness rule for every step: when the analysis cannot prove
assignment or validity, it rejects. False rejections are bugs to fix;
false acceptances are safety holes and block release of the slice.

---

## 10. Acceptance criteria — vs C, Rust, Go

This slice is accepted only when **all** of the following hold, with
evidence attached (test output and measurements, per charter: no
claim without numbers). Until then its status remains UNIMPLEMENTED.

### 10.1 Correctness / safety bar (the Rust comparison)

- [ ] Every §8 case implemented as an automated test and passing:
      compile-pass cases run with asserted output, compile-fail cases
      rejected with the exact code, in all three language surfaces.
- [ ] No program in the test corpus — including the A4 generated
      corpus — dereferences null or reads uninitialized memory from
      safe code. This is the Rust guarantee ("safe code cannot cause
      UB") restricted to this slice; anything less is reported as
      less, not rounded up.
- [ ] `unsafe` surface audited: the only routes to null/uninitialized
      access are the §6.2 list, each requiring explicit `unsafe`.

Where Pirbaba deliberately differs from Rust: deferred initialization
and `unwrap` policy are open questions (Q1/Q2) rather than copied
defaults; whichever way they are ruled, the no-UB property above is
non-negotiable.

### 10.2 Runtime cost bar (the C comparison)

- [ ] Benchmarks exercising `Option` elimination in hot paths
      (lookup-hit, lookup-miss, `map`/`and_then` chains, `match` in a
      loop) compiled with Pirbaba and with equivalent C (`gcc -O2`,
      nullable pointer + explicit check) and Rust (`rustc -O`,
      `Option`), same algorithm, same input, same machine.
- [ ] Reported as geomean ratio vs `gcc -O2` per charter, with raw
      numbers shown. Proposed gate (user to confirm): geomean
      ≤ 1.05× C on this slice's benchmarks, no single benchmark
      > 1.20× without a written explanation. A miss is reported as a
      miss; the gate is not loosened to fit the result.
- [ ] Generated-code inspection confirms no runtime
      definite-assignment or null checks in safe code paths.

Note the honest asymmetry: C's nullable pointer is *faster to write*
and its uninitialized reads are UB the compiler may exploit
(`gcc -O2` warnings are heuristic, not a guarantee). Pirbaba matching
C's speed while rejecting those programs is the claim to prove —
speed alone, without the §10.1 rejections, proves nothing.

### 10.3 Compile-time bar (the Go comparison)

- [ ] Compile time measured on a fixed corpus (including the A3
      large-CFG case, which stresses definite-assignment analysis)
      vs `go build` and `rustc` on equivalent programs, same machine,
      cold and warm cache reported separately.
- [ ] Proposed gate (user to confirm): geomean compile time
      ≤ 2× Go on the corpus at bootstrap stage, trending to ≤ 1× as
      the compiler matures; definite-assignment analysis must be
      near-linear in CFG size (A3 exists to catch quadratic blow-ups).
      Go buys its speed partly with zero values and `nil` — Pirbaba
      must show the safety analysis is not what makes it slow.
- [ ] Diagnostics render in all three languages with no measurable
      compile-time penalty for the unused two.

### 10.4 What acceptance does *not* require

- Beating C/Rust/Go on every axis at bootstrap. Charter says measured
  and reported, accurate over volume. A slice that is safe (§10.1)
  with honestly reported speed gaps is a pass-with-gaps; a slice
  claiming parity without numbers is a fail regardless of speed.

---

## 11. Open questions for the user

Bootstrap only, then ask — these rulings are the user's, and tests
above are written to pin either answer:

- **Q1.** Deferred initialization (`let x: i32;` then assign) — keep
  (Rust-like, checked) or require initializer expressions only?
- **Q2.** Panicking `unwrap()`/`expect()` — exist with a default lint
  warning (Rust-like), exist silently, or not exist at all (safest,
  most verbose)?
- **Q3.** Final Bangla/Banglish spellings for `Option`/`Some`/`None`,
  combinators, and the E83xx diagnostics (§3.4 proposals are
  placeholders).
- **Q4.** `T?` sugar for `Option<T>` — adopt (shorter, risks hiding
  absence) or always spell `Option<T>`?
- **Q5.** Confirm or adjust the proposed §10.2/§10.3 numeric gates
  (1.05× C geomean; ≤2× Go compile time at bootstrap).

---

## 12. Honest status

- Implemented: **nothing.** No lexer, parser, checker, analysis,
  codegen, core-library `Option`, diagnostics, or tests exist for
  this slice.
- Verified: **nothing.** No test in §8 has been run; no benchmark in
  §10 has been measured; C/Rust/Go comparisons are criteria, not
  results.
- This document's only deliverable is the spec/design/test contract
  above, ready to implement against once the bootstrap compiler and
  the user's Q1–Q5 rulings exist.
