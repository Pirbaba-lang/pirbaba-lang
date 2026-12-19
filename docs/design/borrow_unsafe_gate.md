# 37 — Borrow / Unsafe Gate v2: `unsafe` / `অনিরাপদ` / `onirapod`, Raw Pointers, SAFETY Comments, Auditability

> **Status: SPEC / DESIGN ONLY — UNIMPLEMENTED.**
> At the time of writing, `~/workspace/pirba` contains only `CHARTER.md`,
> `README.md`, and empty `asm/`, `bench/`, `docs/design/`, `tests/` directories.
> There is no lexer, parser, borrow checker, code generator, linter, audit
> tool, or test in this repository that implements anything in this document.
> Every syntax form, diagnostic code, CLI flag, and threshold below is a
> **proposal to be built and measured**, not a description of existing
> behaviour. No claim in this file may be quoted as "Pirbaba does X" until the
> acceptance gates in §11 pass on a real build with recorded evidence.
>
> Charter anchors (from `CHARTER.md`, the only normative source present):
> 1. Trilingual 1:1:1 — English = Bangla script = Banglish, no subset.
> 2. Fast as C — measured vs `gcc -O2`, no claim without numbers.
> 3. Memory-safe as Rust — ownership/borrow, no null, bounds-checked,
>    unsafe explicit.
> 4. Compile fast as Go — measured compile time every step.
> 5. Assembly-written bootstrap seed; self-hosting endgame.
> 6. Accurate over volume.

---

## 1. Purpose

Pirbaba's safety story is only credible if the escape hatch is narrow,
visible, and auditable. This slice specifies that escape hatch:

1. **The gate** — a single, explicit `unsafe` / `অনিরাপদ` / `onirapod`
   construct. Everything the borrow checker and type system cannot prove
   safe must pass through it; nothing else may bypass those proofs.
2. **Raw pointers** — the principal capability unlocked inside the gate,
   with precisely enumerated operations.
3. **The SAFETY-comment requirement** — every gated site must carry a
   machine-locatable, human-written justification, checked by the compiler
   for presence and form, reviewed by humans for truth.
4. **Auditability** — a reviewer (or CI) must be able to enumerate every
   unsafe site in a codebase, its justification, and its capabilities, in
   seconds, without reading the whole program — in any of the three
   languages.

Non-purpose: this document does not specify the borrow checker itself
(ownership, lifetimes, aliasing rules for safe references), the FFI ABI,
inline assembly syntax, or allocator design. It specifies only where those
systems' guarantees stop and what must happen at that boundary. Where it
names a neighbouring feature (e.g. `extern`, unions, `transmute`), it does
so only to classify it as gated or not; the feature's own spec owns its
semantics.

---

## 2. Definitions

| Term | Meaning in this spec |
|---|---|
| **Safe code** | Code outside any unsafe gate. The compiler must guarantee memory safety and data-race freedom for safe code assuming all unsafe code it calls upholds its documented contracts. |
| **Unsafe gate / block** | A lexically delimited region introduced by `unsafe` / `অনিরাপদ` / `onirapod` in which gated operations (§5) are permitted. |
| **Unsafe function** | A function whose *call* is a gated operation because the caller must uphold preconditions the compiler cannot check. Its body is **not** implicitly an unsafe block (see §4.3). |
| **Gated operation** | An operation listed in §5. Performing it outside a gate is a compile error, always — no warning level may downgrade this. |
| **Raw pointer** | A pointer type (§6) carrying no lifetime, no aliasing guarantee, no non-null guarantee, and no validity guarantee. Creating one is safe; *using* one is gated. |
| **SAFETY comment** | The mandatory justification comment defined in §7. |
| **Unsafe site** | One gate occurrence (block, function declaration, or other gated declaration) together with its SAFETY comment and the gated operations it directly contains. The unit of audit (§8). |
| **Soundness obligation** | The duty, on whoever writes an unsafe site, that no execution of safe code can thereby cause undefined behaviour (§5.3), provided documented preconditions of unsafe functions are met. |

**Soundness contract (the whole point).** If a program contains no unsafe
sites, it must be memory-safe and data-race-free, full stop. If it contains
unsafe sites, every possible unsoundness must be attributable to a specific
enumerated site whose SAFETY comment was wrong. There must never exist a
third category: "safe-looking code that was actually unsound because of a
compiler hole or an ungated feature." Any feature that cannot meet this bar
either becomes gated or does not ship.

---

## 3. Trilingual surface (1:1:1, no subset)

Per Charter rule 1, every keyword, type name, comment marker, diagnostic,
and audit-tool label in this slice exists in all three forms with identical
semantics. A program may mix languages file-by-file or block-by-block; the
compiler must treat the three spellings as the same token. Mixed-language
source is not a style error.

### 3.1 Keyword and type mapping (proposed spellings)

| Concept | English | Bangla script | Banglish |
|---|---|---|---|
| Gate keyword | `unsafe` | `অনিরাপদ` | `onirapod` |
| Raw pointer, read-only | `*const T` | `*ধ্রুব T` | `*dhrubo T` |
| Raw pointer, read/write | `*mut T` | `*পরিবর্তনযোগ্য T` | `*poribortonjoggo T` |
| Null raw pointer literal / constructor | `null_ptr` | `শূন্য_পয়েন্টার` | `shunno_pointer` |
| SAFETY comment marker | `SAFETY:` | `নিরাপত্তা:` | `nirapotta:` |
| Audit subcommand (proposed) | `audit unsafe` | `নিরীক্ষা অনিরাপদ` | `nirikkha onirapod` |

Notes and open spelling decisions (must be settled before implementation,
recorded here so they are not silently decided by whoever writes the lexer):

- The `*` sigil is language-neutral and retained in all three forms.
- Whether `const`/`mut` inside a raw-pointer type reuse the general
  mutability keywords or get dedicated spellings is **undecided**; the table
  proposes dedicated spellings. Whichever is chosen, all three languages get
  it in the same commit — shipping English first and "adding Bangla later"
  violates the charter and is a release blocker for this slice.
- Banglish spellings above are proposals (`onirapod` is fixed by the task
  brief; the rest need native-speaker review). Review outcome must update
  this table, not live only in code.
- Unicode: Bangla-script identifiers must be accepted in NFC and NFD input
  and normalised before keyword comparison, so an editor that decomposes
  e.g. `ড়` cannot make `অনিরাপদ` unrecognisable. A test for this is in §10.

### 3.2 Diagnostics

Every diagnostic introduced by this slice is emitted in the language of the
source file's dominant keyword language (or an explicit `--lang` /
`--ভাষা` / `--bhasha` flag, proposed), with a stable language-neutral code.
Proposed codes (all unimplemented):

| Code | Condition | English (template) | Bangla (template) | Banglish (template) |
|---|---|---|---|---|
| `E0371` | Gated operation outside a gate | "dereferencing a raw pointer requires an `unsafe` block" | "কাঁচা পয়েন্টার ডিরেফারেন্স করতে `অনিরাপদ` ব্লক প্রয়োজন" | "kacha pointer dereference korte `onirapod` block proyojon" |
| `E0372` | Gate without SAFETY comment | "unsafe block is missing a `// SAFETY:` comment" | "`অনিরাপদ` ব্লকে `// নিরাপত্তা:` মন্তব্য নেই" | "`onirapod` block-e `// nirapotta:` montobbo nei" |
| `E0373` | SAFETY comment empty/placeholder | "SAFETY comment must state the invariant being upheld" | "নিরাপত্তা মন্তব্যে কোন শর্ত রক্ষা করা হচ্ছে তা লিখতে হবে" | "nirapotta montobbe kon shorto rokkha kora hocche ta likhte hobe" |
| `E0374` | Calling unsafe fn outside a gate | "call to unsafe function requires an `unsafe` block" | "অনিরাপদ ফাংশন ডাকতে `অনিরাপদ` ব্লক প্রয়োজন" | "onirapod function dakte `onirapod` block proyojon" |
| `W0375` | Unused gate (no gated op inside) | "unsafe block contains no unsafe operation; remove it" | "অনিরাপদ ব্লকে কোনো অনিরাপদ কাজ নেই; সরিয়ে ফেলুন" | "onirapod block-e kono onirapod kaj nei; soriye felun" |
| `W0376` | Oversized gate (see §4.4) | "unsafe block spans N lines; consider narrowing it" | … | … |

Each diagnostic must point at the exact gated operation (not merely the
enclosing function), name the operation, and suggest the minimal fix
(wrap in gate + SAFETY comment, or use the safe alternative where one
exists, e.g. bounds-checked indexing). Placeholder translations marked `…`
must be completed before implementation; a diagnostic shipping in one
language only fails §11.

---

## 4. The gate: syntax and scoping rules

### 4.1 Block form

```text
// SAFETY: <invariant upheld, see §7>
unsafe {
    <statements; gated operations permitted here>
}
```

```text
// নিরাপত্তা: <রক্ষিত শর্ত>
অনিরাপদ {
    <বিবৃতি>
}
```

```text
// nirapotta: <rokkhito shorto>
onirapod {
    <statement>
}
```

- The gate is an **expression** as well as a statement: `unsafe { *p }`
  yields the block's value, so the minimal gated region can be a single
  expression rather than a whole function body.
- The gate changes **permissions only**. It does not change evaluation
  order, drop order, panic behaviour, or code generation for the safe
  operations inside it. Safe code inside a gate is still fully checked:
  type checking, borrow checking of safe references, bounds checks on safe
  indexing, and null-safety of safe references all remain in force. The
  gate is not "turn the checker off"; it is "additionally permit the
  operations in §5, on the programmer's word."
- Gates nest. A gated operation is permitted if *any* enclosing gate is
  present, but each gate still needs its own SAFETY comment, and the audit
  tool attributes each gated operation to the innermost enclosing gate.
  Redundant nesting (gate directly inside gate with nothing between) is
  lint `W0375`-adjacent and should be flagged.
- A gate does not cross function boundaries, closure boundaries, or
  `async`/generator suspension points (if those features exist). A closure
  defined inside a gate but called outside it does **not** inherit gated
  permission; gated operations in its body need their own gate inside the
  closure. This prevents permission leaking through callbacks.

### 4.2 What the gate is not

- Not a comment or annotation: it is a checked syntactic construct. Deleting
  the keyword must make gated operations inside fail to compile (`E0371`).
- Not scoped to a file or module: there is no "this whole file is unsafe"
  mode. A file-level `#![allow(unsafe)]`-style blanket is explicitly
  rejected — it destroys auditability (§8). The only file/module-level
  controls are the *restrictive* ones in §8.3 (`forbid` / `deny`).
- Not inherited by `impl` blocks or traits by default (see §4.3).

### 4.3 Unsafe functions, traits, and implementations

- `unsafe fn` / `অনিরাপদ ফাংশন` / `onirapod function` (exact fn keyword per
  the functions spec) declares that **calling** it is a gated operation.
  The declaration site requires a SAFETY comment stating the **caller's
  obligations** (preconditions), not merely "this is unsafe". The body is
  checked as safe code plus whatever explicit gates it contains; authors
  must write an inner gate (with its own SAFETY comment) to perform gated
  operations. Rationale: it keeps the auditable region minimal and forces
  the distinction between "preconditions on callers" and "invariants I
  uphold here" — conflating them is a known source of unsoundness in
  Rust-style designs.
- Unsafe trait / unsafe impl (if traits exist): implementing such a trait
  is a gated declaration requiring a SAFETY comment stating the invariants
  the implementation upholds for all future safe callers. Merely *using* a
  type that implements it remains safe.
- Extern/FFI function declarations are implicitly unsafe to call (the
  compiler cannot verify foreign code), whether or not the author writes
  the keyword; writing it is permitted and encouraged for grep-ability.
  The declaration requires a SAFETY comment covering the foreign contract
  (ownership, nullability, threading, who frees what).

### 4.4 Gate size discipline

Large gates hide which line actually needed permission. Therefore:

- Lint `W0376` fires when a gate contains more than a threshold number of
  statements or lines with no gated operation in them (proposed starting
  threshold: > 10 non-gated statements; tune with real code, record the
  tuning). It is a warning by default, promotable to error per project.
- The compiler must be able to answer, for each gate, the exact set of
  gated operations it enables (needed by §8). If it cannot attribute an
  operation to a gate, that is a compiler bug, not a user error.

---

## 5. Gated operations

### 5.1 The list (exhaustive)

The following, and only the following, require a gate. Adding a new gated
operation is a spec change to this file, in all three languages, in the
same commit as the implementation.

1. Dereferencing a raw pointer (read or write), including field access
   through it and method calls that auto-deref it.
2. Raw-pointer arithmetic: offsetting, `add`/`sub`-style operations,
   pointer-to-integer and integer-to-pointer casts, pointer difference.
   (Creating a raw pointer from a reference, and comparing raw pointers
   for equality, are **safe** — see §6.3.)
3. Calling an unsafe function, including any extern/FFI function.
4. Accessing or mutating a mutable global/static (if the language has
   them), because aliasing and data-race freedom cannot be proven.
5. Reading a union field (if unions exist) or otherwise reinterpreting
   bits: `transmute`-style casts between types of the same size.
6. Inline assembly (if it exists), and calling compiler intrinsics that
   are documented as unsafe (volatile read/write, unchecked arithmetic
   intrinsics, `assume`-style optimiser hints).
7. Unchecked variants of otherwise-checked operations where the language
   exposes them (unchecked indexing, unchecked UTF-8 construction,
   unchecked unwrap). Each such API is an unsafe function under §4.3.
8. Implementing an unsafe trait (§4.3).
9. Manually constructing a safe reference or owned value from raw parts
   (e.g. slice-from-raw-parts, string-from-raw-parts, box-from-raw).
   These are unsafe functions; their SAFETY comments must state length,
   alignment, validity, and ownership-transfer terms.

### 5.2 Explicitly safe (must never require a gate)

Creating raw pointers from references; storing, copying, comparing raw
pointers; null raw pointer construction (`null_ptr` and equivalents);
casting between raw pointer types (`*const T` → `*mut T` is a safe cast —
*using* the result is gated); calling safe functions that internally use
gates. If any of these ever requires a gate, safe abstractions over raw
pointers become impossible to write ergonomically and users will widen
gates — the opposite of the goal.

### 5.3 Undefined behaviour: what even a gate does not permit

A gate transfers the *proof obligation* to the programmer; it does not make
the following defined. Each is UB regardless of gates or SAFETY comments,
and the optimiser may assume none of them happen:

- Dereferencing a null, dangling, misaligned, or out-of-allocation raw
  pointer; reading uninitialised memory as a typed value.
- Creating a safe reference (shared or mutable) that is null, dangling,
  misaligned, or points to an invalid value of its type; violating the
  aliasing rules for safe references that exist at the same time.
- Data races: concurrent unsynchronised read/write or write/write to the
  same location, at least one being non-atomic.
- Producing an invalid value of a type with validity invariants (e.g.
  a boolean that is neither true nor false, an enum with an unknown
  discriminant, a non-UTF-8 string) and letting safe code observe it.
- Breaking a documented precondition of an unsafe function one calls, or
  an invariant of an unsafe trait one implements.
- Pointer arithmetic that leaves the allocation (or one-past-the-end)
  it started in, except via integer casts whose result is never
  dereferenced as if it were in-bounds. (Exact provenance model: open
  question, §13 — must be decided before codegen, not after.)

The SAFETY comment's job is to argue, in prose a reviewer can check, why
none of the above can happen at that site.

### 5.4 Interaction with the borrow checker

- Safe references inside a gate obey exactly the same borrow rules as
  outside. The gate adds raw-pointer capabilities; it does not suspend
  aliasing checks on references.
- Converting a reference to a raw pointer ends the borrow checker's
  tracking of that access path. Reconstituting a reference from a raw
  pointer (gated, §5.1.9) starts a fresh borrow whose validity the author
  asserts. The compiler must not assume a raw pointer derived from a
  reference still points to live data after the reference's lifetime ends.
- Lifetimes may not be forged in safe code. Any API that extends a
  lifetime is an unsafe function.

---

## 6. Raw pointers

### 6.1 Types

- `*const T` / `*ধ্রুব T` / `*dhrubo T` — read-intent raw pointer.
  Writing through it is UB even inside a gate (it may point to read-only
  memory); the type is a contract, and casting away constness to write
  is the author's explicit, auditable act.
- `*mut T` / `*পরিবর্তনযোগ্য T` / `*poribortonjoggo T` — read/write raw
  pointer.
- Raw pointers are copyable, have no destructor, no lifetime parameter,
  may be null, may dangle, may be misaligned. They are the same size as
  a machine pointer (fat raw pointers for slices/strings, if they exist,
  must be specified separately — not assumed here).
- There is no null safe reference and no null owned pointer (Charter:
  "no null"). Null exists **only** as a raw-pointer value, so every null
  check obligation is visible at a gated dereference site or in an unsafe
  function's documented preconditions.

### 6.2 Operations table

| Operation | Gated? | Notes |
|---|---|---|
| `&x as *const T`, `&mut x as *mut T` | No | Creation is safe (§5.2). |
| `null_ptr()` | No | Construction only. |
| Copy / store / pass / return raw pointer | No | No validity implied. |
| Equality comparison, ordering comparison | No | Comparing dangling pointers is defined; result is unspecified-but-consistent within a run. |
| Cast `*const T` ↔ `*mut T`, `*const T` → `*const U` | No | Use of result is gated. |
| `*p` read, `*p = v` write, `(*p).field` | **Yes** | §5.1.1. Author asserts non-null, aligned, live, initialised, aliasing-legal. |
| `p.offset(n)`, `p.add(n)`, `p.sub(n)` (names TBD) | **Yes** | §5.1.2; in-bounds-or-one-past rule (§5.3). |
| `p as usize`, `addr as *mut T` | **Yes** | Provenance loss is explicit and auditable. |
| Volatile read/write through `p` | **Yes** | Via unsafe intrinsics (§5.1.6). |
| `p.is_null()` | No | Pure comparison. |

Method/operator spellings are proposals; whatever spellings are chosen get
full trilingual forms in the same commit.

### 6.3 Design rationale (why creation is safe, use is gated)

This split is what makes safe abstractions possible: a safe collection
type can store `*mut T` fields, move them around in safe code, and confine
gates to the few lines that actually dereference. The alternative —
gating creation — forces whole data-structure implementations inside
gates and destroys auditability. Conversely, gating *use* means every
line that can actually cause UB is inside an enumerated, SAFETY-commented
site. That asymmetry is deliberate and load-bearing; do not "simplify" it.

### 6.4 No implicit raw-pointer dereference in safe code

Auto-deref, field access, indexing `p[i]`, and method resolution must not
silently dereference a raw pointer outside a gate. Inside a gate they may
be permitted syntactically, but the audit tool must still attribute the
dereference to the gate. Sugar must never hide a gated operation from
§8's enumeration.

---

## 7. SAFETY comment requirement

### 7.1 Form

Every unsafe site — gate block, unsafe function declaration, unsafe trait
implementation, extern declaration — must be immediately preceded (only
blank lines and other comments may intervene; proposed maximum gap: the
comment block ends on the line directly above the site) by a comment of
the form:

```text
// SAFETY: <prose stating the invariant upheld / preconditions required>
```

Trilingual markers `SAFETY:` / `নিরাপত্তা:` / `nirapotta:` are equivalent;
the prose may be in any of the three languages (or mixed), regardless of
the keyword language used. A Bangla SAFETY comment on an English `unsafe`
block is valid and must be accepted by the checker and shown by the audit
tool. Forcing comment language to match keyword language would punish
exactly the users the trilingual charter exists for.

### 7.2 What the compiler checks (form, not truth)

The compiler can check form; only humans can check truth. Form checks,
all hard errors unless noted:

1. **Presence** — missing marker → `E0372`.
2. **Non-triviality** — empty body, or body consisting solely of
   placeholders (`TODO`, `FIXME`, `...`, `safe`, `trust me`, and their
   Bangla/Banglish equivalents, list maintained in the checker) → `E0373`.
   Proposed minimum: at least 3 words / equivalent grapheme count, so a
   one-word shrug cannot pass. (Threshold is a proposal; tune and record.)
3. **Attachment** — a SAFETY comment not attached to any site is a warning
   (orphaned justification usually means the code moved and the reasoning
   didn't). A site with multiple SAFETY comments: allowed; audit tool
   shows all.
4. **For unsafe functions**, the comment must additionally be mirrored in
   the function's documentation as a "Safety" / "নিরাপত্তা" / "Nirapotta"
   section visible to callers. (Mechanism — doc comment vs. same comment —
   is an implementation decision; caller visibility is the requirement.)

The compiler must **not** attempt to judge whether the prose is correct,
and tooling must never present a passing form-check as "verified safe".
Wording in all output: "SAFETY comment present", never "safety verified".

### 7.3 What the author must write (content standard)

A compliant SAFETY comment answers, as applicable: What invariant makes
this sound? Where is it established (which allocation, which check, which
lock, which caller obligation)? Why can safe code not break it between
establishment and use? For raw-pointer dereference specifically: non-null,
aligned, live, initialised, and aliasing-legal — each either argued or
explicitly delegated to a named precondition. "Because `p` came from
`&mut self.buf[0]` and `len` was checked above" is compliant. "Pointer is
valid" is not — it restates the conclusion. Reviewers reject the latter;
the form-checker cannot, and §7.2 says so honestly.

### 7.4 No waiver mechanism

There is no `#[allow(missing_safety_comment)]`, no per-file opt-out, no
"generated code" exemption that user code can claim. If generated code
needs gates, the generator emits SAFETY comments stating the generating
invariant. An exemption mechanism would become the path of least
resistance and silently void §8.

---

## 8. Auditability

### 8.1 The audit command (proposed)

```text
pirbaba audit unsafe [path] [--format text|json] [--lang en|bn|banglish]
pirbaba নিরীক্ষা অনিরাপদ [path] …
pirbaba nirikkha onirapod [path] …
```

Output, per unsafe site: file, line/column span, site kind (block / fn /
impl / extern), keyword language used, the SAFETY comment verbatim, the
gated operations contained (from §5.1, with their own spans), and nesting
depth. Plus a summary: total sites, total gated operations, sites per
file, and percentage of lines inside gates. `--format json` emits the same
as a stable, versioned schema for CI tooling (schema version field
mandatory from day one).

This command does not exist. Its specification here is the requirement;
§11 gates it.

### 8.2 Grep-ability as a floor, not a ceiling

Even without the audit tool, `grep -rn 'unsafe\|অনিরাপদ\|onirapod'` plus
`grep -rn 'SAFETY:\|নিরাপত্তা:\|nirapotta:'` must find every site and every
justification. Therefore: the keyword and marker spellings must never be
constructible via macros/aliases that hide them from text search, and
macro-generated gates (if macros exist) must expand to a site attributed
to the macro definition, reported by the audit tool with the call site.
Text search is the floor because auditors, including the user, will use it
at 3 a.m.; the audit tool is the ceiling that adds attribution.

### 8.3 Restrictive controls (forbid / deny)

Projects that want zero unsafe must be able to enforce it:

- Module/file-level `forbid(unsafe)` / `নিষেধ(অনিরাপদ)` /
  `nishedh(onirapod)` (spelling TBD): any gate inside is a compile error,
  and the attribute itself cannot be overridden by inner modules.
- `deny(unsafe)`: error by default, overridable only by an explicit,
  equally greppable per-site allowance that the audit tool reports as its
  own category. (Whether `deny` is worth its complexity vs. `forbid`
  only: open question §13.)
- Dependencies: the audit summary must separate "sites in this package"
  from "sites in dependencies", so adopting a library cannot silently
  import unreviewed unsafe into a project's audit surface. Transitive
  counts are reported, not hidden.

### 8.4 CI integration requirement

A project must be able to fail CI when: a new unsafe site appears without
review (diff of audit JSON against a checked-in baseline), a SAFETY comment
is removed or shortened, or gate line-coverage exceeds a project-set
budget. The baseline-diff mechanism is specified here as a requirement on
the audit output format (stable ordering, stable IDs derived from
file+span+kind), not as a built feature.

---

## 9. Design / implementation plan (future work, in dependency order)

Nothing below exists. Order matters: each step's tests (§10) must pass
before the next step's claims are made.

1. **Lexer**: three keyword spellings → one token; Unicode normalisation
   for Bangla keywords (§3.1); SAFETY-marker recognition in comments with
   attachment spans preserved into the AST (comments are usually discarded
   — here they are load-bearing, so the AST must retain attached comments
   for gated sites specifically).
2. **Parser/AST**: gate as expression; unsafe fn/trait/impl/extern
   declarations; raw-pointer types. Every gate node carries span +
   attached SAFETY comment or a recorded absence.
3. **Checker pass — gate enforcement**: walk the AST with a gate-depth
   counter (reset at fn/closure boundaries, §4.1); classify each operation
   against §5.1/§5.2; emit `E0371`/`E0374` with operation-level spans;
   enforce SAFETY form rules (§7.2); emit `W0375`/`W0376`.
4. **Borrow checker integration**: raw pointers exempt from borrow
   tracking; reference reconstitution only via gated APIs (§5.4). The
   checker must prove the §2 contract for gate-free programs — this is
   the borrow checker's own spec's burden; this slice only fixes the
   boundary it must respect.
5. **Codegen**: gate is a no-op at codegen (permissions only, §4.1);
   raw pointers lower to machine pointers; no runtime checks added or
   removed by gate presence. Any codegen difference between gated and
   ungated safe code is a bug.
6. **Audit tool**: reuse the checker's site/operation attribution; text +
   JSON output; baseline diff (§8.4).
7. **Restrictive controls**: `forbid` first; `deny` only if §13 resolves
   in its favour.

Bootstrap note (Charter 5): the assembly bootstrap seed will itself need
raw memory access before any of this exists. That seed is outside this
spec's protection and must be treated as one large audited unsafe site by
hand — documented as such in its own README, never described as
"memory-safe because Pirbaba". Self-hosting is the point at which this
spec starts protecting the compiler's own code.

---

## 10. Test plan

All tests are to be written; none exist. Each test must exist in all three
languages where it involves keywords/diagnostics (parameterised by
language, not copy-pasted into drift). Test IDs are proposals for the
future `tests/` tree.

### 10.1 Positive tests (must compile)

| ID | Case |
|---|---|
| T37-P01 | Gate dereferencing a raw pointer derived from a live reference, with SAFETY comment — in each of the 3 languages. |
| T37-P02 | Mixed languages: Bangla gate + English SAFETY comment; English gate + Bangla SAFETY comment; Banglish gate + Bangla comment. |
| T37-P03 | Safe creation/storage/comparison/casting of raw pointers with **no** gate present anywhere in the file. |
| T37-P04 | Unsafe fn called inside a gate; its body contains an inner gate with its own SAFETY comment. |
| T37-P05 | Gate as expression yielding a value used in safe code. |
| T37-P06 | Nested gates, each with SAFETY comment; audit attributes ops to innermost. |
| T37-P07 | Bangla keyword supplied in NFD-decomposed form compiles identically to NFC. |
| T37-P08 | Safe abstraction: a collection type storing `*mut T`, gates confined to deref lines, public API entirely safe. |

### 10.2 Negative tests (must fail with the named diagnostic)

| ID | Case | Expected |
|---|---|---|
| T37-N01 | Raw deref outside any gate | `E0371`, span on the deref |
| T37-N02 | Gate with no SAFETY comment | `E0372` |
| T37-N03 | SAFETY comment empty / `TODO` / one word | `E0373` |
| T37-N04 | Unsafe fn called outside a gate | `E0374` |
| T37-N05 | Extern fn called outside a gate | `E0374` |
| T37-N06 | Closure defined inside gate, gated op in closure body, no inner gate | `E0371` |
| T37-N07 | Mutable static access outside gate | `E0371` |
| T37-N08 | Gate inside `forbid(unsafe)` module | compile error naming the forbid site |
| T37-N09 | Each §5.1 operation, one test each, outside a gate | `E0371` (guards against an operation silently becoming ungated) |
| T37-N10 | SAFETY comment detached by intervening code (not merely blank lines) | `E0372` |
| T37-N11 | Diagnostics requested in each language render fully in that language (no English fallback strings) | string-match per language |

### 10.3 Audit tests

| ID | Case |
|---|---|
| T37-A01 | Fixture package with known sites in all 3 languages: audit text+JSON counts, kinds, spans, comments match golden files. |
| T37-A02 | Adding one site changes audit JSON by exactly that site (baseline-diff stability, §8.4). |
| T37-A03 | Dependency sites reported separately from own-package sites (§8.3). |
| T37-A04 | `grep` floor: every audit-reported site is findable by the §8.2 text patterns. |

### 10.4 Soundness / fuzz tests (later, gated on a working compiler)

- Property: random gate-free programs (generated) never exhibit UB under
  whatever sanitiser/Miri-analogue the project adopts; a failure is a
  compiler soundness bug, highest severity.
- Differential: gated vs. ungated compilation of the same safe code
  produces identical behaviour (§9 step 5).

---

## 11. Acceptance criteria

This slice is **done** only when every box below is checked with evidence
(command output, test run, benchmark numbers) recorded in the repo — not
asserted in prose. Until then its status remains UNIMPLEMENTED.

- [ ] **A1.** Lexer accepts `unsafe` / `অনিরাপদ` / `onirapod` (NFC and NFD)
      as one token; raw-pointer types in all 3 languages.
- [ ] **A2.** Every §5.1 operation outside a gate fails with `E0371`/`E0374`
      (T37-N01, N04, N05, N07, N09 green); every §5.2 operation compiles
      gate-free (T37-P03 green).
- [ ] **A3.** SAFETY form rules enforced: T37-N02, N03, N10 green; no waiver
      mechanism exists (§7.4) — verified by searching the compiler source
      for an allow-path and finding none.
- [ ] **A4.** All diagnostics in §3.2 render completely in each language
      (T37-N11 green); no placeholder translations remain in this file.
- [ ] **A5.** Audit command produces text + versioned JSON matching golden
      fixtures (T37-A01–A04 green), including dependency separation.
- [ ] **A6.** `forbid(unsafe)` enforced and non-overridable (T37-N08 green).
- [ ] **A7.** Gate is codegen-neutral: §10.4 differential test green.
- [ ] **A8.** Benchmarks in §12 below recorded with numbers, on
      named hardware, vs. named compiler versions. No numbers → no claim.
- [ ] **A9.** This file updated: status banner replaced with the commit /
      version at which A1–A8 passed, and every "proposed/TBD" either
      resolved or explicitly carried as a known gap.

---

## 12. C / Rust / Go comparison criteria

Charter rules 2–4 require measurement against all three. For this slice
specifically, the comparisons are:

### 12.1 vs. C (speed; `gcc -O2`)

- **Criterion:** raw-pointer code inside a gate must generate code of the
  same quality as the equivalent C pointer code — the gate is compile-time
  only (§9 step 5), so any runtime overhead is an implementation bug, not
  a design cost. Measure: a pointer-chasing / manual-buffer benchmark
  written three ways (C pointers, Pirbaba gated raw pointers, Pirbaba safe
  references), `gcc -O2` vs. Pirbaba release build, geomean reported per
  Charter rule 2. **Pass bar (proposed):** gated-raw within noise (±2%) of
  C; safe-reference version reported honestly whatever it shows.
- **Safety delta to state plainly:** C has no gate — every pointer use is
  implicitly "unsafe" and unauditable by construction. Pirbaba's claim is
  not "faster than C" but "C-level pointer code, confined to enumerated
  sites". That claim is only as good as §8's enumeration being complete
  (A2/A5).

### 12.2 vs. Rust (safety model)

- **Criterion:** parity of the *model*, not of syntax: safe-by-default,
  explicit gate, raw pointers with safe creation / gated use, SAFETY
  comments as community-norm-turned-compiler-rule, `forbid(unsafe)`
  equivalent, audit enumeration comparable to `cargo-geiger`-style
  reporting but built-in and trilingual.
- **Deliberate divergences to defend or drop:** (a) SAFETY comment is a
  hard compiler error here, a lint/convention in Rust; (b) unsafe fn body
  is not implicitly gated here (§4.3), unlike Rust's historical default;
  (c) no file-level allow. Each divergence must survive contact with real
  Pirbaba code or be revised in this file with reasons.
- **Pass bar:** the §2 soundness contract stated and tested (§10.4);
  a reviewer familiar with Rust can audit a Pirbaba package's unsafe
  surface from §8 output alone, in any of the three languages.

### 12.3 vs. Go (compile speed; unsafe surface)

- **Criterion (compile time):** gate checking and SAFETY form-checking are
  linear AST walks; audit is a by-product of checking. They must not
  measurably slow compilation. Measure: compile a fixed corpus with the
  checker/audit enabled vs. disabled (internal flag, not user-facing), and
  against Go compiling an equivalent program, per Charter rule 4.
  **Pass bar (proposed):** checker overhead < 5% of total compile time;
  absolute compile time reported next to Go's, whatever it shows.
- **Criterion (unsafe surface):** Go confines unsafety to importing the
  `unsafe` package — visible, but coarse (import-level, not site-level)
  and without a justification-comment requirement. Pirbaba's site-level
  gate + SAFETY comment + audit is the finer-grained claim; it must be
  demonstrated on a real package (A5), not just asserted against Go.

### 12.4 Honesty rule for all three

Every number above is currently **unmeasured** — there is no compiler to
measure. This section defines what will be measured and what would count
as passing; it reports no results. Any future edit adding results must
name hardware, compiler versions, corpus, and date, or the numbers do not
go in.

---

## 13. Open questions (decide before implementing the affected part)

1. **Provenance model** for raw pointers (§5.3): strict provenance
   (integer casts lose dereference rights) vs. exposed provenance?
   Affects codegen and which C idioms are expressible.
2. **Spelling finals**: `*const`/`*mut` trilingual forms (§3.1), pointer
   arithmetic method names, `forbid`/`deny` syntax, audit subcommand
   names. Needs native-speaker review for Bangla/Banglish.
3. **`deny(unsafe)`**: worth it, or `forbid`-only (§8.3)?
4. **Fat raw pointers** (slice/string raw parts): in this slice or the
   collections spec? §5.1.9 assumes they exist eventually.
5. **Macros**: if/when macros exist, how are generated gates attributed
   (§8.2) and can a macro *require* a SAFETY comment at its call site?
6. **SAFETY-comment minimum** (§7.2): word-count threshold and placeholder
   list in all three languages — tune against real code, avoid a rule so
   annoying that users paste boilerplate (boilerplate is worse than short:
   it looks reviewed when it isn't).
7. **Unsafe in `const`/compile-time evaluation** (if it exists): gated the
   same way, or forbidden outright at compile time?

---

## 14. Summary

One gate, three spellings, no subsets: `unsafe` / `অনিরাপদ` / `onirapod`.
Raw pointers are safe to create and gated to use. Every site carries a
SAFETY / নিরাপত্তা / nirapotta justification whose form the compiler
enforces and whose truth humans review. Every site is enumerable by grep
and by a dedicated audit command, separable by package, and diffable in
CI. Safe code owes its safety to the compiler; unsafe code owes its safety
to a named, located, written-down argument. None of this is implemented
yet — §11 is the definition of "yet" ending.
