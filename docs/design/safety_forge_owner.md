# 85 — Safety: Owner-Struct Forgeability, Private Fields, Sealed Constructors (v2)

## 0. Status — honest, unimplemented

| Item | State |
|---|---|
| This document | Spec / design / test plan only |
| Compiler, parser, type checker, move checker | **Not implemented** in this repo (bootstrap-empty: `CHARTER.md`, `README.md`, empty `asm/ bench/ docs/design/ tests/`) |
| Syntax shown below | **Provisional proposal**, not accepted grammar; must be ratified against the bootstrap grammar when it exists |
| Tests below | **Specified, not written, not run.** No pass/fail claim is made |
| Benchmarks vs C / Rust / Go | **Not measured.** Criteria and method only (§10); no number in this file is a result |
| Trilingual lexemes (§3.3) | Provisional, pending native-speaker review; parity is a requirement, the spellings are not yet frozen |

Nothing in this slice may be reported as working until §11 acceptance is met
on a real compiler build, with the evidence named there.

## 1. Problem

An *owner struct* is a value that owns a resource and whose existence is
itself proof of an invariant, e.g.:

- an open file / socket handle (valid descriptor, closed exactly once),
- an allocation owner (pointer + length + capacity mutually consistent),
- a lock guard (the lock is actually held),
- a capability / permission token (the check was actually performed),
- a validated wrapper (`NonZero`, checked index, normalized path).

If user code can *forge* such a value — build it without going through the
validating constructor, mutate its private state into inconsistency, or
duplicate it so the resource is released twice — then every downstream
safety argument built on the type is void, no matter how good the borrow
checker is. Forgeability is therefore a load-bearing part of
"memory-safe as Rust" (Charter §3), not a style feature.

### 1.1 Definition

> **Unforgeable (safe code):** every value of a sealed owner type reachable
> in a running program originates from (a) an authorized constructor in the
> defining module, (b) a move / reborrow of such a value, or (c) an
> explicitly marked `unsafe` / FFI boundary that has accepted the proof
> obligation. No other safe-code path creates, duplicates, or
> invariant-breaks the value.

Out of scope for the guarantee (must still be explicit, never silent):
`unsafe` blocks, FFI, inline assembly, memory corruption from outside the
language, and *leaking* an owner (forgetting it without drop). Leaking is
safe (resource not released) and, as in Rust, is not treated as unsoundness;
forging and double-release are.

## 2. Threat / forgery vectors

Each vector must be closed by construction or rejected at compile time.
This list is the checklist the test matrix (§9) is derived from.

| # | Vector | Example |
|---|---|---|
| F1 | Struct-literal construction outside defining module | `File { fd: 0 }` |
| F2 | Zero / default value | zero-initialized owner, `default()` derivation |
| F3 | Partial init + struct-update syntax | `File { fd: 3, ..other }`, `..Default::default()` |
| F4 | Direct private-field write / read-modify-write | `f.fd = -1`, `f.fd += 1` |
| F5 | Destructuring / pattern match extracting or replacing fields | `let File { fd } = f;` then rebuild |
| F6 | Copy / clone duplication of a unique owner | implicit copy, derived `Clone` → double close/free |
| F7 | Bitwise duplication | `memcpy`-style builtin, union read, transmute/cast from integer or byte array |
| F8 | Uninitialized memory | uninit slot read as owner, `MaybeUninit`-style assume-init in safe code |
| F9 | Serialization round-trip | derived deserialize constructing fields directly, skipping validation |
| F10 | Macro / codegen hygiene escape | macro expanded at call site gaining defining-module privileges, or vice versa |
| F11 | Visibility laundering | `pub use` re-export, type alias, generic instantiation, submodule, or trait impl widening construction rights |
| F12 | Interior mutability | shared reference mutating private fields through a cell/atomic field exposed by reference |
| F13 | Constructor bypass via trait | user implementing a public trait whose method is trusted to produce the owner |
| F14 | Panic / early-exit mid-construction | half-built owner observed or dropped twice during unwinding |
| F15 | FFI / layout assumption | C code writing the struct by layout; safe Pirbaba code then trusting it |
| F16 | Const / static construction | compile-time literal owner baked into a `static` |

## 3. Spec

### 3.1 Visibility of fields

1. Fields are **private by default**. No annotation = visible only inside
   the defining module (and its descendants, §3.4).
2. Explicit widening only, per field: `pub` (everywhere), `pub(module)`
   (defining module + descendants), `pub(crate)`-equivalent (whole
   compilation unit / package). Widening is opt-in and greppable.
3. A private field may not be named, read, written, pattern-matched, or
   taken by reference outside its visibility scope. Taking a reference to a
   private field is a write capability and is rejected the same way.
4. Public methods may expose *views* (`fd() -> i32` copy, `bytes() -> &[u8]`
   borrow) — views never hand out `&mut` to private state, and a view's
   lifetime is bound to the borrow of the owner.

### 3.2 Sealed owner types

A type declared `sealed owner` (provisional syntax, §4) gets all of:

1. **Sealed construction:** struct-literal construction is legal *only*
   inside the defining module, regardless of field visibility. Even if
   every field is `pub`, outside code must use a constructor function.
   (This is strictly stronger than private fields alone: it also blocks
   F3/F16 for all-`pub` layouts.)
2. **No zero value:** no `Default`, no zero-initialization, no
   `default()` derivation, no const/static literal outside the defining
   module. If a meaningful empty state exists, it is an explicit
   constructor (`File::null_sink()`), not a bit pattern.
3. **Move-only:** never implicitly copied; `Clone`/`Copy` derivation is a
   compile error on a sealed owner. Duplication, if semantically valid
   (e.g. `dup()` of a descriptor), is an explicit fallible method that
   creates a *new* resource, never a bitwise copy.
4. **Drop exactly once:** the owner is affine — moved-from bindings are
   unusable, drop glue runs at most once per constructed value, and
   F14 (panic during construction) must not drop a not-yet-constructed
   value nor leak a partially acquired resource. (Depends on the move /
   drop checker slice; this slice states the requirement, that slice
   proves it.)
5. **No safe transmute:** casts between an owner type and integers, byte
   arrays, other structs, or unions are rejected in safe code, in both
   directions, including through generic parameters and type aliases (F7,
   F11).
6. **No derived deserialization:** `derive(Deserialize)` (or equivalent)
   on a sealed owner is a compile error. Deserialization must be a
   hand-written constructor that re-validates every invariant (F9).
   Derived *serialization* (read-only) is allowed only over `pub` fields
   or an explicit view.
7. **Sealed trait surface:** a public trait may not have a method whose
   return type is a sealed owner unless the trait itself is sealed
   (implementable only in the defining module), otherwise F13 lets any
   user mint owners. Sealing a trait = private supertrait / private
   marker parameter, checked at `impl` time.
8. **Auto-trait honesty:** `Send`/`Sync`-equivalents are derived from
   private fields as usual, but a sealed owner may *opt out* explicitly;
   user code may not opt a foreign owner *in* (that is an `unsafe impl`
   in the defining module only).

### 3.3 Trilingual parity (Charter §1)

Every keyword, diagnostic, and builtin introduced here exists 1:1:1 in
English, Bangla script, and Banglish. Provisional lexemes (to be frozen
with native review before implementation; changing a spelling later must
change all three columns in the same commit):

| Concept | English | Bangla (provisional) | Banglish (provisional) |
|---|---|---|---|
| private field | `private` | `ব্যক্তিগত` | `byaktigoto` |
| public field | `pub` | `সর্বজনীন` | `sorbojonin` |
| sealed type | `sealed` | `সিলকরা` | `silkora` |
| owner type | `owner` | `মালিক` | `malik` |
| constructor (fn role) | `new` | `নতুন` | `notun` |

Rules: the three forms are the *same token* after lexing (one AST, one
semantics — no dialect subset); a program mixing forms across modules is
legal and must type-check identically; diagnostics render in the language
selected for the compilation, with identical error codes (§7) in all three.

### 3.4 Module scope rules

1. Privacy scope = defining module **and its descendant modules**.
   Ancestors and siblings get no special access. (Matches Rust; avoids
   Go's package-wide access being silently wider than authors expect.)
2. Re-export (`pub use`), type alias, and generic instantiation **never**
   widen construction or field access (F11). Access is checked against
   the *defining* module of the type, not the path used to name it.
3. Macros: hygiene is definition-site for identifiers the macro
   introduces. A macro defined in the owner module may construct the
   owner; a macro defined elsewhere may not, even when expanded inside
   the owner module, and vice versa (F10). `macro_rules`-style textual
   substitution without hygiene does not satisfy this slice.
4. `unsafe` construction is possible (someone must wrap the raw syscall)
   but only inside an explicit `unsafe` block, and the *only* sanctioned
   pattern is inside the defining module's constructors. `unsafe` blocks
   that construct a foreign sealed owner must be greppable/auditable
   (one token to search) and are outside the safe-code guarantee.

### 3.5 FFI boundary

1. A sealed owner crossing FFI is **opaque**: foreign code receives a
   handle/pointer, never a by-value layout it can fabricate (F15).
2. If a `repr(C)` layout is required, the C-visible struct is a separate
   plain-data type; conversion to/from the owner is a validating
   constructor / explicit export function in the defining module.
3. Receiving an owner *from* FFI is an `unsafe` operation: the caller
   asserts the foreign side upheld the invariant.

## 4. Provisional syntax (illustrative only)

```text
// module: fs
sealed owner struct File {
    private fd: i32,          // raw descriptor; invariant: fd >= 0, owned
    private path: String,     // invariant: normalized, non-empty
}

impl File {
    pub fn open(path: &str) -> Result<File, IoError> {
        let fd = unsafe { sys_open(path) }?;   // only unsafe site
        if fd < 0 { return Err(...); }
        Ok(File { fd, path: normalize(path) }) // literal OK: defining module
    }
    pub fn fd(&self) -> i32 { self.fd }        // view, not &mut
    pub fn try_clone(&self) -> Result<File, IoError> { /* dup(2), new owner */ }
}
// drop: closes fd exactly once (drop-checker slice)
```

```text
// module: app  — every line below must be a compile error (§7)
let a = File { fd: 0, path: "x" };   // E8501 sealed construction
let b: File = default();             // E8502 no zero/default owner
let c = a; let d = a;                // move error (move-checker slice)
a.fd = -1;                           // E8503 private field write
let File { fd, .. } = a;             // E8504 private destructure
let e: File = transmute(0i64);       // E8505 safe transmute of owner
```

## 5. Design notes

- **Zero runtime cost is a design constraint, not a hope.** Privacy and
  sealing are compile-time properties: no tag word, no vtable, no runtime
  "was constructed properly" flag in release builds. Layout of `File`
  above is exactly `{ i32, String }` as in C/Rust. A debug-only invariant
  assertion inside constructors is permitted and must compile out.
- **Where the check lives:** name resolution records each field's and
  type's defining module + visibility; the type checker checks (i) every
  struct-literal against sealed/field-visibility rules, (ii) every field
  projection and pattern against field visibility, (iii) derive requests
  against §3.2.3/§3.2.6, (iv) trait `impl`s against §3.2.7. No runtime
  component. This keeps the bootstrap implementation small: it is a
  scope-table check, not a new analysis.
- **Phantom-token alternative considered:** requiring a private
  zero-sized token field (the Rust idiom `PhantomData`/private unit field)
  achieves sealing with only private fields. Rejected as the *sole*
  mechanism because it is forgettable — omitting the token silently
  unseals the type. `sealed owner` makes the intent explicit and
  checkable; the token remains available as an implementation detail.
- **Errors must teach:** each diagnostic (§7) names the type, its defining
  module, the constructor(s) that *are* public, and the rule violated —
  in the selected language. A bare "private field" error fails §11.

## 6. Interaction with other slices (dependencies, not duplicated here)

| Slice | Dependency |
|---|---|
| Ownership / borrow / move checker | Affine use, moved-from rejection, drop-exactly-once (F6, F14) |
| `unsafe` discipline | Single greppable token; audit list of forge-capable sites |
| Macros / hygiene | Definition-site hygiene (F10) |
| Serialization derive | Derive rejection hooks (§3.2.6) |
| FFI / `repr(C)` | Opaque handle rule (§3.5) |
| Diagnostics i18n | Same codes, three renderings (§3.3, §7) |

If a dependency slice is unimplemented, the corresponding test in §9 is
reported as *blocked*, never as passing.

## 7. Diagnostics (proposed codes)

| Code | Condition |
|---|---|
| `E8501` | Struct-literal construction of sealed owner outside defining module |
| `E8502` | Zero/default/const construction of sealed owner |
| `E8503` | Private field read/write/reference outside visibility scope |
| `E8504` | Destructuring / pattern match over private fields |
| `E8505` | Safe transmute/cast to or from a sealed owner |
| `E8506` | `Copy`/`Clone`/`Deserialize` derivation on sealed owner |
| `E8507` | Implementing a sealed trait, or public trait minting a sealed owner |
| `E8508` | Struct-update syntax (`..base`) on sealed owner outside defining module |

Codes are stable across languages; message text is localized. Snapshot
tests pin all three renderings.

## 8. Worked invariant example (acceptance scenario)

`File` (§4): invariant `fd >= 0 ∧ fd owned by this value ∧ path normalized`.
Constructor validates; `try_clone` dups; drop closes once. The acceptance
demo is: an adversarial `app` module attempting F1–F16 against `File`
fails to compile (each attempt with its §7 code), while legitimate use —
open, read via view, move into a collection, `try_clone`, drop — compiles
and runs with exactly one `close` per successful `open`/`try_clone`,
verified by an instrumented syscall counter in the test harness.

## 9. Test plan (specified, not yet written or run)

Compile-fail tests assert *the specific error code*, not merely failure.
Compile-pass tests run and assert runtime behaviour. Every test is run in
all three language modes (§3.3) with identical accept/reject outcomes.

| ID | Kind | Covers | Assertion |
|---|---|---|---|
| T85-01 | compile-fail | F1 | Literal construction outside module → `E8501` |
| T85-02 | compile-pass | — | Literal construction inside defining module + descendant compiles |
| T85-03 | compile-fail | F1/F11 | Same via `pub use` re-export, alias, generic `Wrapper<File>` → `E8501` |
| T85-04 | compile-fail | F2/F16 | `default()`, zero-init, `static` literal → `E8502` |
| T85-05 | compile-fail | F3 | `..base` / `..default()` update outside module → `E8508` |
| T85-06 | compile-fail | F4 | Private field read, write, `+=`, `&mut` projection → `E8503` |
| T85-07 | compile-fail | F5 | Destructure / match binding private field → `E8504` |
| T85-08 | compile-pass | — | Public view methods + `pub` field access work; view cannot mutate |
| T85-09 | compile-fail | F6 | `derive(Copy)`, `derive(Clone)` on sealed owner → `E8506` |
| T85-10 | compile-fail + runtime | F6 | Use-after-move rejected; drop counter == 1 per owner under moves into/out of containers |
| T85-11 | compile-fail | F7/F8 | Transmute int/bytes/union → owner; assume-init uninit → owner: `E8505` (safe code) |
| T85-12 | compile-fail | F9 | `derive(Deserialize)` → `E8506`; hand-written validating deserialize accepts good input, rejects invariant-breaking input at runtime |
| T85-13 | compile-fail | F10 | Foreign macro constructing owner expanded in owner module → `E8501`; owner-module macro used abroad still constructs legally |
| T85-14 | compile-fail | F11 | Sibling/ancestor module access → `E8503`; descendant access passes |
| T85-15 | compile-fail | F12 | Mutating private state via exposed interior-mutability reference rejected / no such reference obtainable |
| T85-16 | compile-fail | F13 | Implementing sealed trait abroad → `E8507`; public trait returning owner without sealing is itself rejected at declaration |
| T85-17 | runtime | F14 | Panic inside constructor after resource acquisition: resource released once, no half-owner dropped (instrumented counter) |
| T85-18 | compile-fail + runtime | F15 | By-value FFI of sealed owner rejected; opaque-handle FFI round-trip works; forged handle from C is `unsafe`-only |
| T85-19 | runtime | §8 | Adversarial-module demo: all forgery attempts rejected; legit path: closes == opens + successful clones |
| T85-20 | snapshot | §3.3/§7 | Every `E85xx` diagnostic snapshot in English, Bangla, Banglish; same code, localized text naming type, module, public constructors |
| T85-21 | fuzz/mutation | F1–F16 | Mutational fuzzing of the adversarial module (rename paths, add aliases/wrappers/macros) never yields a compiling forgery; any compiling mutant is a P0 bug |
| T85-22 | sanitizer | F6/F14 | ASan/UBSan-equivalent run of runtime tests: no double-close/free, no use-after-move observable |

## 10. C / Rust / Go criteria

### 10.1 Guarantee comparison (the bar to meet)

| Property | C | Go | Rust | Pirbaba target |
|---|---|---|---|---|
| Private fields | No (struct fully visible; opaque pointer is convention) | Unexported fields, package scope | Yes, module scope | **≥ Rust:** module scope, private by default |
| Sealed construction | No (designated initializer, `memcpy`, cast) | No (zero value always forgeable: `var f File`) | Yes via private fields; sealed traits via private supertrait | **≥ Rust:** explicit `sealed owner`, incl. all-`pub` layouts and zero-value ban (stronger than Go, explicit where Rust is idiomatic) |
| Duplication of unique owner | Unrestricted copy | Unrestricted copy | Move-only types; no `Copy` if `Drop` | Move-only, derive of `Copy`/`Clone` rejected |
| Forgery in safe code | Trivial | Zero value + `unsafe` only for the rest | Impossible outside `unsafe` | Impossible outside `unsafe` (definition §1.1) |
| Runtime cost of privacy | — | None | None | **None** (compile-time only; layout = C layout) |
| Compile-time cost of check | — | Low | Low (scope check) | Scope-table check only; must not measurably slow compilation (gate §10.2) |

### 10.2 Measurable criteria (method; no results claimed)

1. **Runtime parity (vs C, Charter §2):** micro-benchmark — construct via
   constructor, access via view, move, drop, in a tight loop — compiled
   Pirbaba vs `gcc -O2` C struct equivalent vs Rust release equivalent.
   Gate: Pirbaba within noise (±2% geomean over ≥30 runs, same machine,
   reported with variance) of the C version; any tag/flag word in the
   layout is an automatic fail regardless of timing. *Not yet measured.*
2. **Compile-time parity (vs Go, Charter §4):** compile a corpus module
   with 1k sealed owner types + 10k construction/field-access sites;
   compare wall-clock vs Go compiling the equivalent package and vs
   Pirbaba with the §5 checks disabled (ablation). Gate: checks add
   <5% over ablation; absolute time reported next to Go's, not hidden.
   *Not yet measured.*
3. **Safety parity (vs Rust, Charter §3):** the §9 matrix is the
   criterion — every Rust-rejected forgery in F1–F16 is rejected by
   Pirbaba with a §7 code, plus the two strengthenings (zero-value ban,
   all-`pub` sealing). A single compiling forgery in safe code fails
   the slice, irrespective of benchmark results.

## 11. Acceptance criteria

This slice is **done** only when all of the following hold, with evidence
linked from the closing report (CI run / local run per the proof order in
force for Pirbaba at that time — not assumed here):

- [ ] Grammar ratified: §3.3 lexemes frozen in all three languages;
      §4 syntax either adopted or this file updated to the adopted form.
- [ ] T85-01 … T85-20 implemented and green; T85-21 fuzz run for a stated
      duration with zero compiling forgeries; T85-22 sanitizer-clean.
- [ ] Each compile-fail test fails with its exact §7 code (snapshot-
      verified in English, Bangla, and Banglish).
- [ ] §8 adversarial demo behaves as specified (instrumented counts shown).
- [ ] §10.2 benchmarks actually run and reported with method, machine,
      and variance — pass or fail stated plainly; no "fast as C/Go"
      wording used before the numbers exist.
- [ ] Dependency slices (§6) either implemented or their tests explicitly
      listed as blocked in the closing report — not silently skipped.
- [ ] `unsafe` forge sites in the standard library enumerated by grep
      audit; each has a written invariant justification.

Until then the correct status line is: **spec written, unimplemented,
unverified.**

## 12. Open questions for the user / bootstrap phase

1. Is `sealed` + `owner` one concept or two orthogonal modifiers
   (sealed non-owner value types, e.g. validated `NonZero`, argue for
   orthogonal)? This spec assumes `sealed` can stand alone; `owner` adds
   move-only + drop. Confirm before grammar freeze.
2. Descendant-module access (§3.4.1, Rust-style) vs package-wide access
   (Go-style) — spec picks Rust-style; confirm.
3. Should leaking an owner (explicit `forget`) be safe-code legal
   (Rust: yes) or require `unsafe`? Spec assumes legal-but-explicit.
4. Final Bangla/Banglish lexemes (§3.3) need native review.
