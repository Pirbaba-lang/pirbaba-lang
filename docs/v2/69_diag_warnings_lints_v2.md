# Pirbaba v2 — 69. Diagnostics: Warnings & Lints

| Field | Value |
|---|---|
| Slice | Warning/lint system: levels (`deny`/`warn`/`allow`), unused bindings, shadowing |
| Status | **SPEC ONLY — UNIMPLEMENTED** |
| Repo state at writing | Bootstrap skeleton only (`CHARTER.md`, `README.md`, empty dirs). No compiler, no lint pass, no diagnostic renderer, no tests exist for this slice. |
| Depends on | Core grammar (attribute syntax), name resolution, scopes, CFG/liveness, diagnostic renderer, CLI. None of these exist yet; every syntax form below is provisional. |
| Charter hooks | Trilingual 1:1:1 (every lint name, level, message, help text in English = Bangla script = Banglish, no subset); fast as C; memory-safe as Rust; compile-fast as Go |

> Honesty note: nothing in this document is measured, built, or tested. Bangla and
> Banglish terms below are *proposals* requiring native-speaker (user) ratification
> before they become canonical keywords. Performance figures are acceptance
> *targets*, not results. Comparisons with C/Rust/Go describe those languages'
> known behaviour and the bar Pirbaba must clear — not Pirbaba's current state,
> which is zero.

---

## 1. Goals

1. Catch the beginner's most common silent mistakes — a variable computed but
   never used, an import left behind after a refactor, an inner binding that
   accidentally hides ("shadows") an outer one — at compile time, with a
   message a 10-year-old can act on, in whichever of the three languages the
   programmer is writing.
2. Give experts exact control: every lint can be allowed, warned, denied, or
   forbidden, at the narrowest scope (one statement) up to the whole build
   (CLI), with deterministic precedence.
3. Zero runtime cost: lints are a compile-time analysis only. `allow` vs
   `warn` must produce byte-identical codegen output.
4. Small compile-time cost: one extra pass over already-resolved IR; no
   re-parsing, no quadratic scope walks (see §9 targets).
5. No false positives on idiomatic code. A lint that cries wolf gets globally
   allowed and then catches nothing. When analysis is unsure, stay silent.

Non-goals for this slice: style/formatting lints (formatter's job), naming
convention enforcement beyond a reserved registry slot, type-error diagnostics
(core typechecker slice), `unsafe`-auditing lints (safety slice; only the
registry slot is reserved here), automatic code rewriting beyond the simple,
provably-safe fixes in §7.4.

---

## 2. Lint levels — trilingual

Four levels, modelled on Rust (the reference design), each with a 1:1:1 name:

| Level | English | Bangla | Banglish | Meaning | Exit code effect |
|---|---|---|---|---|---|
| Allow | `allow` | `অনুমতি` | `onumoti` | Suppress the lint entirely in scope. | — |
| Warn | `warn` | `সতর্ক` | `sotorko` | Emit a warning diagnostic; compilation continues. | Still 0 |
| Deny | `deny` | `নিষেধ` | `nishedh` | Emit an error diagnostic; compilation fails after the pass. | Non-zero |
| Forbid | `forbid` | `কঠোর_নিষেধ` | `kothor_nishedh` | Like `deny`, and no inner scope may lower it back to `warn`/`allow`. Attempting to do so is itself an error. | Non-zero |

Notes on the proposed terms (ratification needed):

- `অনুমতি` (onumoti) = "permission" — reads naturally as "permit this".
- `সতর্ক` (sotorko) = "alert/cautious" — the noun `সতর্কতা` (sotorkota,
  "warning") is the alternative; the shorter adjective form is proposed for
  attribute brevity. User to rule.
- `নিষেধ` (nishedh) = "prohibition/forbidden". It is a stronger word than
  English "deny"; that is arguably good for beginners (it says plainly: not
  allowed here). `প্রত্যাখ্যান` (protyakkhan, "rejection") is the literal
  alternative if the user prefers deny ≠ forbid in strength.
- `কঠোর_নিষেধ` (kothor_nishedh) = "strict prohibition", keeping `forbid`
  visibly related to `deny` in Bangla/Banglish even though English uses an
  unrelated word. This is a deliberate 1:1:1 *semantic* mapping, not a
  word-for-word translation.

### 2.1 Where levels can be set

Provisional attribute syntax `#[...]` / `#![...]` is borrowed from Rust as a
placeholder only; the semantics below must survive whatever attribute syntax
the grammar slice ratifies. Code examples use schematic `let`/`fn` notation —
core keywords belong to the grammar slice and are **not** proposed here.

```text
#![deny(unused_variable)]            // file/module scope (inner attribute)

#[allow(unused_variable)]            // item scope: this function only
fn f() { let x = 1; }

let y = 2;  #[allow(unused_variable)]  // statement scope (if grammar permits)
```

The same three lines in the other two languages — identical semantics, and
mixing languages in one file must work (a Bangla attribute may govern English
code and vice versa; the level/lint identity is language-neutral internally):

```text
#![নিষেধ(অব্যবহৃত_চলক)]
#[অনুমতি(অব্যবহৃত_চলক)]
```

```text
#![nishedh(obyabohrito_cholok)]
#[onumoti(obyabohrito_cholok)]
```

CLI equivalents (all three spellings accepted, same meaning):

```text
pirbaba build --deny=unused_variable --warn=shadowing --allow=unused_import
pirbaba build --নিষেধ=অব্যবহৃত_চলক --সতর্ক=নাম_আড়াল --অনুমতি=অব্যবহৃত_আমদানি
pirbaba build --nishedh=obyabohrito_cholok --sotorko=nam_aral --onumoti=obyabohrito_amdani
pirbaba build --cap-lints=warn     // ceiling: no lint above warn (for dependencies / WIP)
pirbaba build --cap-lints=allow    // silence all lints (escape hatch, still prints a summary line)
```

`--cap-lints` trilingual forms: `--সীমা=সতর্ক` / `--shima=sotorko`
(সীমা/shima = "limit"). Proposed, ratification needed.

### 2.2 Precedence (deterministic, testable)

From strongest to weakest:

1. `--cap-lints` ceiling caps everything (but see rule 2).
2. `forbid` at any enclosing scope cannot be lowered by anything inside it,
   including a later CLI flag for that lint; `--cap-lints` *can* cap a
   `forbid` only when the cap is set by the build invoking compilation of a
   dependency (Rust's model), never silently for the crate being built.
   Exact interaction to be pinned by the precedence test table (§8.2) before
   implementation.
3. Innermost attribute wins over outer attribute (statement > item > module >
   file).
4. File/module inner attribute wins over CLI flags (source intent beats build
   invocation, except `forbid`/`--cap-lints` above).
5. CLI flags win over the lint's default level.
6. Within one attribute/flag list, later entries win over earlier ones, so
   `#[allow(unused), deny(unused_variable)]` denies the specific lint while
   allowing the rest of the group. Group expansion happens at the position
   where the group appears.
7. Unknown lint name in any language: hard error (not a warning), with a
   "did you mean …?" suggestion drawn from all three languages' name tables.
   A typo must never silently disable a safety-relevant lint.

### 2.3 Suppression must be explainable

`allow` accepts an optional reason, trilingual keyword
`reason` / `কারণ` / `karon`:

```text
#[allow(unused_variable, reason = "kept for the next step of the tutorial")]
#[অনুমতি(অব্যবহৃত_চলক, কারণ = "পরের ধাপের জন্য রাখা")]
```

A future strict-mode lint (`missing_allow_reason`, reserved) may require
reasons at module/file scope. Not in the first milestone.

---

## 3. Lint registry (initial catalog)

Every lint has: a stable code (`W####`, never reused or renumbered), a
language-neutral internal ID, three surface names, a default level, and
trilingual message/help/example text (§6). A lint missing any of the three
names or texts fails the registry completeness check (§8.1) — 1:1:1 is a
build gate, not a guideline.

| Code | English | Bangla | Banglish | Default | Group |
|---|---|---|---|---|---|
| W0001 | `unused_variable` | `অব্যবহৃত_চলক` | `obyabohrito_cholok` | warn | unused |
| W0002 | `unused_mutable` | `অব্যবহৃত_পরিবর্তনশীল` | `obyabohrito_poribortonshil` | warn | unused |
| W0003 | `unused_import` | `অব্যবহৃত_আমদানি` | `obyabohrito_amdani` | warn | unused |
| W0004 | `unused_function` | `অব্যবহৃত_ফাংশন` | `obyabohrito_function` | warn | unused |
| W0005 | `unused_parameter` | `অব্যবহৃত_প্যারামিটার` | `obyabohrito_parameter` | warn | unused |
| W0006 | `unused_result` | `অব্যবহৃত_ফলাফল` | `obyabohrito_pholaphol` | warn | unused |
| W0007 | `unused_assignment` | `অব্যবহৃত_মান_নির্ধারণ` | `obyabohrito_man_nirdharon` | warn | unused |
| W0008 | `unused_label` | `অব্যবহৃত_লেবেল` | `obyabohrito_label` | warn | unused |
| W0009 | `unused_field` | `অব্যবহৃত_ক্ষেত্র` | `obyabohrito_khettro` | warn | unused |
| W0010 | `unused_type` | `অব্যবহৃত_ধরন` | `obyabohrito_dhoron` | warn | unused |
| W0011 | `dead_code` | `মৃত_কোড` | `mrito_code` | warn | unused |
| W0012 | `unreachable_code` | `অপৌঁছনীয়_কোড` | `opouchhoniyo_code` | warn | unused |
| W0020 | `shadowing` (group) | `নাম_আড়াল` | `nam_aral` | — (group) | — |
| W0021 | `shadowed_variable` | `চলক_আড়াল` | `cholok_aral` | warn | shadowing |
| W0022 | `shadowed_parameter` | `প্যারামিটার_আড়াল` | `parameter_aral` | warn | shadowing |
| W0023 | `shadowed_import` | `আমদানি_আড়াল` | `amdani_aral` | warn | shadowing |
| W0024 | `shadowed_type` | `ধরন_আড়াল` | `dhoron_aral` | allow | shadowing |
| W0030 | `deprecated` | `অপ্রচলিত` | `oprocholito` | warn | — |
| W0040 | `missing_docs` | `নথি_নেই` | `nothi_nei` | allow | — |

Groups: `unused` / `অব্যবহৃত` / `obyabohrito`; `shadowing` / `নাম_আড়াল` /
`nam_aral`; `all` / `সব` / `shob` (every registered lint; `all` at `deny` is
the "strict mode" switch, equivalent in spirit to Rust's `-D warnings` plus
clippy-pedantic, but only over Pirbaba's own catalog).

Terminology proposals needing ratification: চলক (cholok) for "variable",
ধরন (dhoron) for "type", ক্ষেত্র (khettro) for "field", আড়াল (aral, "screen/
cover") for "shadowing", মৃত কোড (mrito code) as a calque of "dead code".
Loanwords already natural in Bangla programming speech (ফাংশন, প্যারামিটার,
লেবেল, কোড) keep their Bangla-script form, and their Banglish form is the
ordinary English spelling (`function`, `parameter`, `label`, `code`) because
that is how Banglish is actually typed — proposed rule, user to confirm or
override with strict transliteration (`phangshon` etc.).

Reserved codes W0050+ for later slices (unsafe audit, naming, complexity);
codes are allocated from this table only, in order, never reused.

---

## 4. Unused lints — precise rules

General principle: a binding is "used" if it is read, borrowed, moved,
captured by a closure, passed by reference, or its address escapes — anywhere
reachable, in any of the three source languages (identity is by resolved
definition, not by spelling). Pure writes do not count as use (see W0007).

### 4.1 `unused_variable` (W0001)

Warns when a local binding is never read before its scope ends.

Must warn:
- `let x = 1;` then scope ends.
- `let x = compute();` where `x` is never read (message must note the call
  still runs — suggest `let _x = …` or just `compute();`, §7.4).

Must **not** warn:
- Name starts with `_` (`_x`, `_temp`): the universal "intentionally unused"
  marker, same in all three languages (underscore is script-neutral).
- Bare `_` pattern.
- Binding is read in any branch, loop, closure capture, or `defer`-style
  block, even if that code is itself unreachable (that is W0012's job, one
  diagnostic per root cause — no pile-on).
- Binding's type has a destructor/drop effect that the programmer may be
  relying on for scope-exit behaviour (RAII guard): warn only under a future
  opt-in lint, never by default. This is the classic Rust false-positive trap.
- Generated/macro-expanded bindings whose span is synthetic (see §5.3).

### 4.2 `unused_mutable` (W0002)

Binding declared mutable but never mutated (no assignment, no `&mut`-style
borrow, no mutating method). Suggestion: remove the mutability marker.
Must not warn if mutability is required by a trait/interface signature, an
FFI boundary, or a pattern that binds by mutable reference from elsewhere.

### 4.3 `unused_import` (W0003)

Imported name never referenced. Must not warn for: re-exports (`pub use`
equivalent), imports kept for trait/interface methods in scope (the hard
case — requires resolution to record *why* a name was used, including
method-resolution-only uses), side-effect imports explicitly marked as such,
or imports used only in types/doc-links (doc-link use counts, matching Rust).

### 4.4 `unused_function` / `unused_type` / `unused_field` (W0004/W0010/W0009)

Private item never referenced. Must not warn for: public API surface,
entry point (`main` and its trilingual equivalents), trait/interface
implementations, FFI exports, test-only items when compiling tests,
reflection/serialization-reachable fields (if/when such a feature exists —
until then this exemption is inert), or items referenced only from another
language's spelling of the same module (identity, not spelling).

### 4.5 `unused_parameter` (W0005)

Parameter never read in the body. Exemptions: `_`-prefixed, signature imposed
by trait/interface/callback type, FFI. Suggestion: prefix with `_`.
Default `warn` — but note Go makes unused *variables/imports* hard errors
while ignoring parameters; Pirbaba deliberately warns rather than errors so
beginner code still runs (§10).

### 4.6 `unused_result` (W0006)

A value whose type is marked must-use (e.g. a `Result`-like type, an
iterator adapter that does nothing until consumed) is discarded as a
statement. Message must say what is being thrown away and offer the two
honest options: handle it, or explicitly discard with `_ = …`.

### 4.7 `unused_assignment` (W0007)

A value is assigned and then overwritten (or scope ends) before any read:
`let mut x = 1; x = 2; print(x)` — the first assignment is dead. Requires
CFG liveness, not just name counting; if liveness analysis is not yet built,
this lint stays unregistered rather than approximated badly. Must not warn
when the overwritten value's type has drop effects, or the assignment is
through a raw pointer / FFI-visible location.

### 4.8 `dead_code` (W0011) & `unreachable_code` (W0012)

W0012: statements after an unconditional exit (`return`, infinite loop,
panic-equivalent) in the same block. W0011: items provably unreferenced
from any root (entry, public API, exports) — the whole-program version of
W0004/W0010; report the *root* of a dead cluster once, not every member.
Conditional-compilation branches not taken are neither dead nor unreachable.

---

## 5. Shadowing lints — precise rules

Shadowing = a new binding with the same name as a still-live outer binding,
so the outer one becomes unreachable by that name. C has `-Wshadow`
(opt-in, notoriously noisy); Rust allows shadowing silently by default
(clippy's `shadow_*` lints are restriction-level); Go's `vet shadow`
analyzer is opt-in. Pirbaba's position: **warn by default, because the
target learner cannot yet tell intentional from accidental shadowing — but
carve out the idioms so the warning stays trustworthy.**

### 5.1 `shadowed_variable` (W0021)

Must warn:
- Inner block rebinds a live outer name: `let x = 1; { let x = 2; … }` where
  outer `x` is read again after the block (the dangerous case: later reads
  silently get the outer value back).
- Loop variable / match-arm binding / closure parameter reusing a live outer
  name that is read after the construct.

Must **not** warn (idiom carve-outs):
- **Transformation rebind in the same scope**: `let x = x + 1;` /
  `let x = parse(x);` — RHS reads the previous binding, new binding replaces
  it in the same scope. This is the Rust idiom and the single most common
  intentional shadow; warning on it would train users to allow the lint
  globally. (A future opt-in `shadow_rebind` lint may cover it for
  C-background teams; default allow, reserved code.)
- Previous binding is already dead (never read again) at the point of
  shadowing — nothing is being hidden that anyone could still use. This
  needs liveness; without it, fall back to warning only when the outer
  binding is read textually after the inner scope. The fallback's limits
  must be documented in the lint's help text, honestly.
- `_`-prefixed names on either side.
- Bindings in separate namespaces (a type and a variable with the same name
  do not shadow each other; see W0024 default-allow).

Diagnostic must show **both** spans: the new binding (primary) and the
shadowed outer binding (secondary label, "this `x` is hidden here"), plus
where the outer one is next read, if it is. A shadowing warning that doesn't
point at the victim is useless.

### 5.2 `shadowed_parameter` (W0022)

A local binding hides a parameter of the enclosing function. Warn by default
(parameters are the function's contract; hiding one is a classic bug). The
transformation carve-out applies: `let n = n.max(0);` (clamp-the-parameter
idiom) does not warn.

### 5.3 `shadowed_import` (W0023) & `shadowed_type` (W0024)

W0023: a local binding hides an imported name that is used elsewhere in the
file — warn (the reader will misread later uses). If the import is then
unused entirely, emit W0003 *or* W0023, not both. W0024: inner type alias
hides outer type — default allow (rare, usually intentional in generics);
available for strict mode.

### 5.4 Cross-language shadowing

Identity is by resolved name, and the three languages share one namespace:
a Bangla binding `চলক_ক` and an English binding are different names, but
`let count = …` inside a scope where `count` was bound via Banglish code is
ordinary shadowing and warns identically. The diagnostic renders in the
*selected diagnostic locale* (§6), quoting identifiers exactly as written —
identifiers are never translated.

---

## 6. Diagnostic rendering — trilingual

1. **Locale selection**: `--locale=en|bn|banglish`
   (`--ভাষা=বাংলা` / `--bhasha=bangla` proposed spellings), else environment
   (`PIRBABA_LOCALE`, then `LANG`), else the language of the file being
   compiled if detectable, else English. One locale per run — never a mixed
   message. (A future `--locale=all` teaching mode may print all three;
   explicitly out of scope for milestone 1.)
2. **Same code, same spans, same structure** in every locale. Only human
   text changes. Golden tests assert span/code identity across locales (§8).
3. **No English fallback.** If a lint's Bangla or Banglish message/help is
   missing, that is a compiler bug caught by the registry gate (§8.1), never
   a silent fallback at runtime. Charter: no subset.
4. Message shape (illustrative, English):

```text
warning[W0001]: unused variable: `total`
  --> shop.prr:4:9
   |
 4 |     let total = price * count;
   |         ^^^^^
   |
   = help: if you meant to keep it for later, rename it to `_total`;
           otherwise remove it
   = note: `#[allow(unused_variable)]` on this function would silence this
```

   Bangla rendering of the same diagnostic (proposed wording, ratification
   needed; span, code, and identifier unchanged):

```text
সতর্কতা[W0001]: অব্যবহৃত চলক: `total`
  --> shop.prr:4:9
   |
 4 |     let total = price * count;
   |         ^^^^^
   |
   = সাহায্য: পরে ব্যবহারের জন্য রাখতে চাইলে নাম বদলে `_total` করুন;
             নাহলে মুছে ফেলুন
```

   Banglish rendering (same diagnostic):

```text
sotorkota[W0001]: obyabohrito cholok: `total`
  --> shop.prr:4:9
   |
 4 |     let total = price * count;
   |         ^^^^^
   |
   = sahajjo: pore byaboharer jonno rakhte chaile nam bodle `_total` korun;
              nahole muche felun
```

5. Severity words are themselves trilingual and level-driven:
   `warning`/`সতর্কতা`/`sotorkota`, `error`/`ত্রুটি`/`truti`,
   `help`/`সাহায্য`/`sahajjo`, `note`/`নোট`/`note`.
6. Ordering: diagnostics sorted by (file, line, column, code) — deterministic
   across runs and locales, so CI diffs are stable.
7. Deduplication: identical (code, span) emitted once, even if two analysis
   paths find it. Cap: after N diagnostics (proposed 100, configurable),
   print a trilingual summary "…and K more" instead of flooding; `deny`
   failures still list at least one per distinct lint code.
8. Machine-readable form: `--diagnostics=json` emitting code, level, spans,
   locale, message, help, and structured suggestions, so editors can render
   in any of the three languages client-side. Schema versioned from day one.

---

## 7. Design (when implemented)

### 7.1 Pipeline position

```text
parse → resolve names → typecheck → [LINT PASS] → codegen
                                      │
              inputs: resolved HIR, def-use chains, scope tree,
                      CFG liveness (for W0007/W0012, §5.1), level table
              output: diagnostics only; never mutates IR
```

Lints run after resolution/typechecking (they need to know what a name
*refers to*, not what it spells) and never feed back into codegen — the
structural guarantee behind the zero-runtime-cost rule.

### 7.2 Registry as data

One table, one row per lint: code, internal ID, three names, default level,
group, three message templates, three help templates, example snippet,
analysis function pointer. In the assembly bootstrap this is a static table;
the completeness gate (§8.1) is a table scan. Adding a lint = adding a row
+ an analysis function + golden tests; no other file should need to know
lint names exist (CLI parsing and attribute parsing both read the table —
all three name columns).

### 7.3 Level resolution

Per-scope level table built during a single walk: entering a scope pushes
its attribute entries, leaving pops them. Lookup is innermost-first with
`forbid` entries marked sticky. Scope stack must be a hash map per scope or
a persistent map with structural sharing — never a linear scan up the scope
chain per lint per node (that is the quadratic trap; §9). Group entries
expand to member lints at push time, preserving left-to-right override
order (§2.2 rule 6).

### 7.4 Autofix suggestions

Machine-applicable fixes only where provably safe, each with trilingual
description, applied only on explicit `--fix` (never silently):

- W0001/W0005: rename to `_name` (safe; alternative "remove binding" offered
  only when the initializer is side-effect-free).
- W0002: remove mutability marker.
- W0003: remove the import (only if it is the sole name in its import
  statement or cleanly removable from a list).
- W0021/W0022: **no autofix** — renaming either binding is a human decision;
  offer the two rename targets as editor suggestions only.
- `--fix` must refuse to touch a file with any `deny`-level diagnostic
  unrelated to the fix, and must be idempotent (second run: no changes).

### 7.5 Bootstrap-assembly reality

The seed compiler is x86-64 assembly. The lint pass therefore starts minimal
(M1 below: unused variable/import via def-use counts the resolver already
maintains) and grows only as the IR grows. This spec is the target shape;
milestones (§11) keep each step shippable and honest about which lints are
actually live. A lint that is registered but whose analysis is not yet
implemented must report itself as such if explicitly enabled
(`lint W0007 is not yet implemented` — trilingual), never silently pass.

---

## 8. Test plan

### 8.1 Registry completeness gate

Automated check over the registry table: every lint has non-empty English,
Bangla, and Banglish name + message + help; names are unique within each
language; codes unique and never reused (checked against a checked-in
historical list); every group member exists. This gate runs in the normal
test suite and fails the build on any 1:1:1 gap.

### 8.2 Level precedence table tests

Exhaustive small matrix: {default, CLI, file attr, item attr, statement
attr} × {allow, warn, deny, forbid} × {group, specific} × orderings,
asserting effective level and exit code for each cell, including:
`forbid` + inner `allow` = error; `--cap-lints=warn` + `deny` attr =
warning, exit 0; later-beats-earlier within one attribute; unknown lint
name in each of the three languages = hard error with suggestion.

### 8.3 Golden diagnostic tests (the trilingual matrix)

Each lint gets at least: one triggering program, one near-miss program that
must **not** trigger (the carve-outs in §4–§5 are the test list), rendered
in all three locales. The same triggering program written in English,
Bangla, and Banglish source must produce the same code/span modulo the
source text itself: 3 source languages × 3 diagnostic locales = 9 golden
files per case, generated from one case definition to prevent drift.
Golden files are reviewed by the user for Bangla/Banglish quality before
being blessed — automated tests cannot judge whether the Bangla is *good*.

### 8.4 Negative / robustness tests

- Clean corpus (the project's own examples, tutorial code) compiles with
  zero warnings at default levels — the false-positive gate.
- Fuzzed/malformed attributes (`#[allow()]`, `#[allow(123)]`, unterminated)
  produce diagnostics, never crashes or hangs.
- Pathological nesting (10k-deep scopes, 10k bindings one scope) completes
  within the §9 budget — guards the quadratic trap.
- Determinism: same input twice → byte-identical diagnostic output.
- `allow` vs `warn` on the same program → byte-identical object output.

### 8.5 Seeded-defect corpus (precision/recall)

A corpus of programs each containing exactly one seeded unused/shadowing
defect, plus matched clean versions. Targets: 100% recall on seeded
defects for implemented lints, 0 false positives on clean versions. The
same corpus translated to C/Rust/Go feeds §10 comparisons.

---

## 9. Performance targets (to be measured, not claimed)

| Metric | Target | How measured |
|---|---|---|
| Lint pass share of total compile time | ≤ 5% on the benchmark corpus | Same corpus, lints on vs `--cap-lints=allow`, median of ≥ 7 runs |
| Compile time vs Go | Within 2× of `go build` on equivalent corpus (charter: "compile fast as Go") | Wall-clock, cold cache, same machine, reported with numbers |
| Runtime/codegen effect | Zero: identical object bytes `allow` vs `warn` | Hash comparison in test suite (§8.4) |
| Memory | O(bindings + scopes); no per-node scope-chain copies | Peak RSS on pathological corpus (§8.4) |

No number may be reported for Pirbaba until the pass exists and is measured;
this table is the acceptance bar, per charter rule "no claim without
numbers".

---

## 10. Comparison criteria — C / Rust / Go

Reference behaviour (established, not Pirbaba claims):

| Aspect | C (gcc/clang) | Rust (rustc + clippy) | Go (compiler + vet) | Pirbaba target |
|---|---|---|---|---|
| Unused variable | `-Wunused-variable` (in `-Wall`), warning | `unused_variables`, warn by default | **Compile error** for declared-and-not-used locals/imports | Warn by default (beginner code still runs); `deny` available for strict builds |
| Unused import | n/a (headers) | `unused_imports`, warn | **Compile error** | Warn; re-export/trait-use exemptions (§4.3) |
| Shadowing | `-Wshadow`, opt-in, noisy (warns on idioms) | Silent by default; clippy `shadow_*` restriction lints opt-in | `vet shadow` analyzer, opt-in, not in default vet | **Warn by default with idiom carve-outs** (§5) — stricter than Rust/Go defaults, quieter than `-Wshadow` |
| Levels | Warning vs `-Werror` (global or per-warning `-Werror=…`); `#pragma GCC diagnostic` for scoped control | `allow`/`warn`/`deny`/`forbid`, scoped attributes, CLI, `--cap-lints` — the reference design | No levels; errors are errors, vet is separate | Rust's model, trilingual (§2) |
| Scoped suppression | Pragma push/pop (compiler-specific) | Attributes at statement→crate scope | `//nolint`-style comments only via third-party linters | Attributes, statement→file scope + CLI (§2.1) |
| Message quality | Terse; fix-its in clang | Span labels, help, suggestions — the bar | Terse, single-line | Rust-grade spans/help, in three languages (§6) |
| Compile-time cost | Negligible | Small | vet is a separate pass | ≤ 5% (§9) |
| Runtime cost | Zero | Zero | Zero | Zero, test-enforced |

Acceptance comparison protocol (when implemented): run the §8.5 seeded
corpus and its C (`gcc -Wall -Wextra -Wshadow`), Rust (default + clippy
`shadow_*`), and Go (`go build` + `go vet` + shadow analyzer) translations;
report per-language recall, false positives on the clean corpus, and
compile-time overhead, in one table with raw numbers. Pirbaba "wins" this
slice only if: recall ≥ each reference on its own catalog, false positives
= 0 on clean corpus, shadowing warns by default where Rust/Go need opt-in,
and §9 targets hold. Until that table exists with real runs, parity is
unclaimed.

---

## 11. Milestones & acceptance criteria

| Milestone | Scope | Exit criteria |
|---|---|---|
| M0 | Registry table + completeness gate (§8.1); level parsing (attributes + CLI, all three languages); unknown-lint error | Gate green; precedence tests (§8.2) green for parsed-but-unimplemented lints reporting "not yet implemented" honestly |
| M1 | W0001 unused variable, W0003 unused import, W0005 unused parameter; `_` exemption; trilingual rendering (§6) | Golden matrix (§8.3) for these lints; clean corpus zero warnings; user blesses Bangla/Banglish wording |
| M2 | W0021/W0022 shadowing with idiom carve-outs and dual-span diagnostics | Carve-out near-miss tests green; seeded corpus recall 100% for M1+M2 lints |
| M3 | Remaining unused family (W0002, W0004, W0006, W0008–W0012), groups, `--cap-lints`, JSON diagnostics | Full §8 suite green; determinism + identical-codegen tests green |
| M4 | W0007 unused assignment + liveness-based §5.1 refinement; `--fix` (§7.4) | Fix idempotence tests; no-fix-on-deny test |
| M5 | C/Rust/Go comparison run (§10) + §9 measurements published | Table with raw numbers in repo; claims updated to match measurements only |

Slice-level acceptance (all must hold before this slice is called done):

1. Every registered lint: 1:1:1 names/messages/help, gate-enforced.
2. Level precedence exactly as §2.2, matrix-tested.
3. Unused/shadowing rules exactly as §4–§5, including every must-not-warn
   carve-out having a named test.
4. Zero false positives on clean corpus; 100% recall on seeded corpus.
5. Identical codegen `allow` vs `warn`; lint overhead within §9 target.
6. User has ratified the Bangla/Banglish terminology (§2, §3) and blessed
   golden diagnostic wording (§8.3).
7. §10 comparison table published with measured numbers — or the slice is
   reported as "implemented, comparison pending", not "at parity".

---

## 12. Open questions for the user

1. Level terms: `সতর্ক` vs `সতর্কতা` for `warn`; `নিষেধ` for `deny` vs
   reserving it for `forbid` and using `প্রত্যাখ্যান` for `deny`.
2. Banglish loanword rule: English spelling (`function`) vs strict
   transliteration (`phangshon`) — affects the whole language, decided once.
3. Shadowing default: warn-by-default with carve-outs (proposed) vs
   Rust-style silent-by-default. This is the slice's biggest product call.
4. Unused variable/import: warn (proposed) vs Go-style hard error.
5. Attribute syntax itself (grammar slice) — this spec's semantics must be
   re-expressed in whatever syntax is ratified.
6. `--locale` default when file language is ambiguous: English (proposed)
   vs Bangla-first for a Bangladesh-first audience.

---

*End of spec. Status reminder: design only — no code, no tests, no
measurements exist for this slice yet.*
