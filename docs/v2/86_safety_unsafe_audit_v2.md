# 86 — Safety: Unsafe Audit Tooling, `SAFETY` Comments, Unsafe-Count Ratchet (v2)

Status: **SPEC / DESIGN ONLY — NOT IMPLEMENTED.**
Slice: 86/100 (v2 restart). Scope of this document: design, tests, and
acceptance criteria for unsafe-audit tooling. It changes no code.

> Honesty note (binding): at time of writing the repository contains only
> `CHARTER.md`, `README.md`, and empty `asm/`, `bench/`, `docs/`, `tests/`
> directories. There is no lexer, parser, AST, compiler, linter, audit tool,
> baseline file, or `.prr` source in this repo. Therefore:
>
> - Unsafe count in this repo is **N/A (unmeasured), not zero**. "Zero unsafe"
>   would be a fake claim: there is no code to count and no tool to count it.
> - Every command, flag, file format, diagnostic code, and keyword spelling
>   below is a **proposal to be implemented and then measured**, not a
>   description of existing behaviour.
> - No C / Rust / Go comparison number in §11 is a result. They are pass/fail
>   criteria for a future measurement. No claim of parity is made here.

Charter anchors: (1) trilingual 1:1:1 English = Bangla script = Banglish,
no subset; (3) memory-safe as Rust — ownership/borrow, no null,
bounds-checked, **unsafe explicit**; (2) fast as C and (4) compile-fast as
Go, both only ever claimed with measurements. This slice serves (3)
directly and must not undermine (1), (2), or (4).

---

## 1. Purpose

Pirbaba's safety story is only as credible as its unsafe boundary. If
`unsafe` can be sprinkled without justification, counted loosely, or grown
silently commit by commit, "memory-safe as Rust" is marketing, not a
property. This slice specifies three coupled mechanisms:

1. **Audit tooling** — a first-party tool that inventories every unsafe
   site in a codebase from the AST (never from text search), classifies it,
   and emits a stable, diffable report.
2. **`SAFETY` comments** — a mandatory, machine-checked, structured
   justification attached to every unsafe site, stating the invariant that
   makes it sound and who upholds it.
3. **Unsafe-count ratchet** — a checked-in baseline that may only stay flat
   or decrease. Any increase fails the gate unless it carries an explicit,
   expiring, reviewed waiver. Decreases must tighten the baseline in the
   same change, so headroom can never be silently re-spent.

Together: unsafe is **explicit** (charter), **justified** (SAFETY),
**visible** (audit), and **shrinking or flat** (ratchet).

### 1.1 Non-goals

- Proving unsafe code correct. The tool checks presence, structure, and
  freshness of justifications and counts sites; it cannot verify the
  reasoning inside a SAFETY comment. That remains human review.
- Replacing the borrow checker, bounds checks, or any soundness work in
  other slices. Audit is accounting, not enforcement of semantics.
- Auditing foreign code (C libraries behind FFI, the assembly bootstrap
  seed) as if it were `.prr`. Those get their own boundary accounting
  (§4.4), not a free pass and not a fake `.prr` count.
- A style linter. Formatting of SAFETY text beyond the required fields is
  out of scope.

---

## 2. Definitions

### 2.1 Unsafe site

An **unsafe site** is a single AST node of one of these kinds (kind names
are internal and language-surface-independent, §3.2):

| Kind | Meaning | Example surface (EN, illustrative) |
|---|---|---|
| `unsafe-block` | Block in which unsafe operations are permitted | `unsafe { *p }` |
| `unsafe-fn` | Function whose *callers* must uphold preconditions | `unsafe fn read(p: *u8) -> u8` |
| `unsafe-call` | Call to an `unsafe-fn` or foreign function | `unsafe { read(p) }` (counted separately, §4.2) |
| `unsafe-impl` | Implementation of an unsafe trait / contract | `unsafe impl Send for T` (if the language has one) |
| `unsafe-op` | Individual operation requiring unsafe: raw-pointer deref, unchecked index, transmute/bit-cast, mutable-static access, inline asm, FFI call, union field read | `*p`, `a.get_unchecked(i)`, `asm!(...)` |

Keyword spellings above are **illustrative English only**. The Bangla and
Banglish spellings are owned by the lexicon slice and are not decided here;
this spec deliberately binds to AST node kinds so the audit is invariant
under whichever spellings are frozen (§3.2).

### 2.2 Safe abstraction over unsafe

A safe (non-`unsafe`) public API whose body contains unsafe sites. This is
the normal, desired pattern (as in Rust's std): unsoundness risk is
encapsulated, and the SAFETY comment must state the invariant the
abstraction maintains for all callers, not merely why one call site is OK.

### 2.3 Baseline, ratchet, waiver

- **Baseline**: checked-in file recording the audited counts per scope
  (§6.2) at a known commit.
- **Ratchet**: the rule that audited counts must never exceed baseline,
  and baseline must never exceed audited counts (no slack, §6.3).
- **Waiver**: a time-boxed, reviewed, recorded exception permitting a
  specific increase (§6.4). A waiver is debt with an expiry date, not a
  permanent raise.

---

## 3. Design principles

### 3.1 AST, never grep

Counting by text search is gameable and wrong: `unsafe` inside strings,
comments, identifiers (`unsafe_count`), dead/`cfg`-disabled code, and
macro-generated code all break it. The audit tool must consume the same
parsed AST (with spans and comment attachment) the compiler uses, after
macro expansion, with expansion provenance retained (§4.3). A text-scan
fallback is explicitly **not** an acceptable implementation, even as a
bootstrap shortcut, because its numbers would not be comparable to AST
numbers later — the ratchet would be built on sand. If the parser does not
exist yet, the honest state is "unmeasured" (as now), not a grep count.

### 3.2 Trilingual invariance (charter 1)

The same program written in English, Bangla script, or Banglish surface
must produce **byte-identical audit counts and identical site
classification**. Consequences:

- Counting keys on AST node kinds, never on keyword spellings.
- The SAFETY marker and its field labels (§5) must be recognised in all
  three surfaces with identical semantics. Canonical marker proposals,
  pending lexicon freeze:
  - EN: `// SAFETY:`
  - BN: `// নিরাপত্তা:` (to be confirmed by lexicon slice)
  - Banglish: `// nirapotta:` (to be confirmed by lexicon slice)
- Diagnostics (§7) ship in all three surfaces from day one; a diagnostic
  that exists only in English is a charter violation and a test failure.
- A trilingual-invariance test (§9.3) is a release gate, not a nicety.

### 3.3 Zero runtime cost, bounded compile cost

Auditing is a compile-time / CI activity. It must add **zero** instructions,
allocations, or metadata to the produced binary, and must not change
codegen for unsafe or safe code. Its own runtime budget is specified in
§11.4 so it cannot quietly destroy the Go-class compile-time goal.

### 3.4 Counts that resist gaming

Any single number will be gamed (Goodhart). The ratchet therefore tracks a
**vector** of counts (§4.2), not one scalar, and §4.5 lists the specific
evasions each component defeats. Shrinking one component by inflating
another must still trip the gate.

### 3.5 Fail closed

If the tool cannot parse a file, cannot attach comments, or encounters an
unsafe construct it does not classify, it must **error**, not skip. A
skipped file is an unaudited hole; a silently-zero count is worse than no
count. Unknown unsafe-op kinds are a hard error (`E8607`, §7) until the
classifier is extended — new unsafe powers may not enter the language
unaudited.

---

## 4. Audit tooling

### 4.1 Interface (proposed)

```text
pirbaba audit unsafe [--format text|json|sarif] [--scope <path|module>]
                     [--baseline <file>] [--check] [--update-baseline]
                     [--include-tests] [--include-generated] [--lang en|bn|banglish]
```

- Default: inventory report to stdout, exit 0.
- `--check`: compare against baseline; exit non-zero on any ratchet
  violation or missing/invalid SAFETY comment (§6, §5.4). This is the CI
  mode.
- `--update-baseline`: rewrite baseline from current counts. Permitted
  only when it tightens or holds every component, unless a valid waiver
  covers each increase (§6.4). The tool must refuse an unwaived loosening
  update rather than relying on reviewers to notice.
- `--lang` selects diagnostic/report language; counts are unaffected.
- Exit codes (proposed): `0` clean, `1` audit violations (missing SAFETY,
  ratchet increase), `2` tool/usage/parse error (fail closed, §3.5).
  Distinguishing 1 from 2 matters: CI must never read "tool broke" as
  "code is unsafe" or vice versa.

The subcommand name itself is a proposal; whatever name is frozen needs
EN/BN/Banglish forms per charter 1, owned by the CLI/lexicon slices.

### 4.2 What is counted

Per scope (§6.2), the report and baseline carry at least:

| Metric | Definition | Evasion it defeats |
|---|---|---|
| `unsafe_blocks` | `unsafe-block` nodes | — (headline count) |
| `unsafe_fns` | `unsafe-fn` declarations | Moving unsafety into callees to shrink blocks |
| `unsafe_calls` | Call sites of unsafe/foreign fns | Hiding many obligations behind one block |
| `unsafe_impls` | `unsafe-impl` nodes | Contract assertions escaping the count |
| `unsafe_ops_total` | All `unsafe-op` nodes | One giant block doing everything |
| `unsafe_ops_by_kind` | Ops split: `raw_deref`, `unchecked_index`, `transmute`, `ffi_call`, `inline_asm`, `mutable_static`, `union_read`, … (extensible, §3.5) | Substituting a scarier op for a milder one at equal count |
| `unsafe_lines` | Source lines spanned by unsafe blocks/fn bodies | Block-merging to fake a decrease |
| `max_block_ops` | Largest op count in any single block | Concentrating risk invisibly |
| `documented_sites` / `undocumented_sites` | Sites with / without a valid SAFETY comment (§5) | Justification-free unsafe |
| `safe_abstractions` | Safe public APIs encapsulating ≥1 site (§2.2) | — (healthy-pattern visibility) |
| `waivers_active` | Unexpired waivers covering current counts | Permanent exception creep |

Rules:

- **Nested unsafe** (`unsafe { unsafe { … } }`, if the grammar even allows
  it): each block counts, and a lint should flag redundant nesting. Nesting
  must never *reduce* any metric.
- **Unsafe fn body**: ops inside an `unsafe-fn` body count as ops; the fn
  declaration counts once as `unsafe_fns`; each call counts as
  `unsafe_calls`. Caller-side and callee-side obligations are distinct and
  both audited (§5.3).
- **Tests / benches / examples**: counted in separate scopes, never merged
  into production counts and never excluded from reporting. Excluding them
  silently would let production unsafe be laundered through a `tests/`
  helper that production code then imports — the scope of a site is where
  it is *defined*, and an import edge from production to test scope is
  itself a build error in any sane module system (dependency of that slice).
- **Generated code**: counted in a `generated` scope with provenance
  (generator + input). It is not exempt; if a generator emits unsafe, that
  is a fact the report must show, charged to the generator's scope.

### 4.3 Macros and expansion provenance

Sites arising from macro expansion are attributed to (a) the macro
definition if the unsafe token originates there, and (b) recorded with the
expansion call site in the report. A macro that stamps out unsafe at 100
call sites must show 100 sites (or 100 ops), not 1. Conversely a single
hand-written block must not be double-counted via re-expansion. The exact
attribution algorithm depends on the macro system slice; the acceptance
tests in §9 pin the required behaviour, not the mechanism.

### 4.4 Foreign and assembly boundaries

- **FFI**: every foreign declaration is an `unsafe-fn`-equivalent and every
  call an `unsafe-call` + `ffi_call` op, regardless of how "safe" the C
  function looks. There is no `safe extern` escape hatch in v2; if one is
  ever proposed, it needs its own slice and its own ratchet component.
- **Inline asm**: each asm block is an `inline_asm` op requiring SAFETY
  covering register/memory/clobber claims.
- **Assembly bootstrap seed**: not `.prr`, so not in `.prr` counts — but
  the report must list it as a named trusted boundary with its size
  (lines/bytes) so the trusted computing base is visible in one place.
  As self-hosting shrinks the seed, that number should ratchet down too
  (separate component, same mechanism). Until the seed exists: N/A.

### 4.5 Report format

- **Text**: human summary — per-scope vector, deltas vs baseline,
  undocumented sites with `file:line:col`, active waivers with expiry.
- **JSON**: stable schema, versioned (`"schema": 1`), sorted keys,
  deterministic ordering (same input ⇒ byte-identical output) so reports
  diff cleanly in review and in tests. Each site: kind, op-kind, span,
  scope, documented?, SAFETY fields present, provenance.
- **SARIF** (optional, later): for editor/CI annotation integration.
  Not a v2 acceptance requirement; listed so the JSON schema does not
  preclude it.

Determinism is a requirement, not polish: a flaky report makes the ratchet
unreviewable and will train developers to ignore it.

---

## 5. `SAFETY` comments

### 5.1 Requirement

Every unsafe site (§2.1) must carry exactly one attached SAFETY comment.
"Attached" means: immediately preceding the site (allowing only blank-line
free adjacency, or the trailing-comment form for single-line ops if the
grammar supports it), attached by the parser's comment-attachment rules —
not merely "somewhere in the file". Orphan SAFETY comments (attached to no
site) are an error: they are either stale justifications for deleted code
or misplaced ones, and both mislead reviewers.

One comment may cover one site. A block containing several ops needs one
comment whose fields address **each** op kind present; the tool checks
field presence and op-kind coverage keywords (§5.2), humans check truth.

### 5.2 Structured fields (proposed grammar)

```text
// SAFETY:
//   invariant: <what must hold for this to be sound>
//   upheld-by: <caller | this-code | type-invariant | external:NAME>
//   proof:     <why it holds here; bounds/alignment/lifetime/aliasing argument>
//   test:      <test name(s) exercising the boundary, or "none: <reason>">
```

- `invariant` and `upheld-by` and `proof` are **required**; `test` is
  required to be present but may be `none:` with a reason (which the
  report surfaces — a growing pile of `test: none` is a smell the audit
  makes visible).
- Free text follows each label; the tool parses labels, not prose.
- Field labels need BN/Banglish equivalents with identical semantics
  (§3.2); the set of labels is fixed by this spec, spellings by lexicon.
- Minimum substance check: empty or placeholder values (`TODO`, `xxx`,
  `safe because safe`, single word) are rejected by a denylist + minimum
  length heuristic. This is admittedly shallow — it stops the laziest
  gaming, and §9 tests it — but the spec does not pretend it verifies
  reasoning.

### 5.3 Caller vs callee obligations

- `unsafe-fn` declaration: SAFETY comment states the **caller
  preconditions** (the contract). This is the API documentation; it must
  be exported in generated docs.
- `unsafe-call` site: SAFETY comment states why **this caller** satisfies
  those preconditions. "See callee docs" alone is insufficient.
- `unsafe-impl`: SAFETY states why the type truly satisfies the contract
  for all values, including after future field additions (a known Rust
  footgun this spec calls out explicitly).
- Safe abstraction (§2.2): SAFETY states the invariant the abstraction
  maintains internally so callers need no obligations.

### 5.4 Freshness / staleness

A SAFETY comment that no longer matches its code is worse than none.
Mitigations, in increasing strength:

1. Orphan detection (§5.1) — comment without site, or site without comment.
2. Op-kind coverage (§5.1) — adding a new op kind to a block without
   updating the comment fails the check.
3. (Later, optional) Content-hash pinning: baseline records a hash of
   (site source + SAFETY text); any edit to either flags the site as
   "changed since last audit" in the diff report for reviewer attention.
   Not a hard failure — edits are legitimate — but never invisible.

### 5.5 What SAFETY is not

Not a substitute for making code safe. Review guidance (to be written
with the style guide, not this slice): if a SAFETY proof is long,
contorted, or relies on non-local reasoning, that is evidence the unsafe
should be shrunk, encapsulated, or removed — and the ratchet (§6) is the
pressure that makes that happen over time.

---

## 6. Unsafe-count ratchet

### 6.1 Rule

For every scope and every metric component in §4.2:

```text
audited_count  <=  baseline_count        (no growth)
baseline_count <=  audited_count        (no slack)
⇒ baseline_count == audited_count, unless a valid waiver covers the gap
```

Equality, not just "≤", is the point: if a change removes 3 unsafe blocks
but leaves the baseline untouched, the next change can re-add 3 without
tripping anything. Tightening in the same change (§4.1
`--update-baseline`) closes that hole. CI `--check` fails on slack with a
message telling the author to run the update — a one-command fix, so the
strictness costs nothing.

### 6.2 Scopes

Baseline is per-scope, minimum scopes: `std`, each first-party crate /
package, `tests`, `benches`, `examples`, `generated`, `bootstrap-asm`
(§4.4). Per-module breakdown is reported; ratcheting per-module is
**optional** in v2 (too brittle before module boundaries stabilise), but
the schema must support it so enabling it later is not a format break.
Moving unsafe between scopes to dodge a cap is defeated by also ratcheting
the **grand total** across all scopes: a move that keeps the total flat
but shifts scope still shows as +N in the destination scope and needs the
baseline diff reviewed as such.

### 6.3 Baseline file (proposed format)

Checked in, human-diffable, sorted, one scope per section. Illustrative
only — **these numbers are invented for format illustration and describe
no real code**:

```toml
# pirbaba unsafe baseline — schema 1 — regenerate: pirbaba audit unsafe --update-baseline
[std]
unsafe_blocks = 0        # ILLUSTRATIVE
unsafe_fns = 0
unsafe_calls = 0
unsafe_impls = 0
unsafe_ops_total = 0
unsafe_lines = 0
undocumented_sites = 0   # must be 0 always; see §6.5
[std.unsafe_ops_by_kind]
raw_deref = 0
ffi_call = 0
```

Format choice (TOML vs JSON) is an open question (§12); requirements are:
diffable in review, deterministic generation, schema-versioned, parseable
without executing code.

### 6.4 Waivers (the only way up)

An increase is permitted only with a waiver record, checked in alongside
the baseline, containing:

```text
scope, metric(s), amount, reason, issue/link, owner,
approved-by (a reviewer who is not the author), expiry date (≤ 90 days)
```

- Expired waiver ⇒ `--check` fails until the unsafe is removed or the
  waiver is re-approved with a new expiry and a written note on why the
  debt persists. Silent renewal by editing the date without re-approval
  is a process violation the tool cannot fully prevent; it can and must
  surface waiver age and renewal count in every report.
- Waivers never apply to `undocumented_sites` (§6.5).
- The report always prints active waivers. A ratchet nobody can see is a
  ratchet nobody trusts.

### 6.5 Non-negotiable floors

Regardless of baseline or waivers, `--check` always fails on:

- `undocumented_sites > 0` in any scope (100% SAFETY coverage, §5.1);
- orphan SAFETY comments;
- unclassified unsafe ops (§3.5);
- expired waivers;
- parse/attachment failures in any in-scope file.

These are correctness properties of the audit itself, not budget choices.

### 6.6 Bootstrap-period behaviour

Before std exists, counts will be small and churny. The ratchet still
applies from the **first** `.prr` file: baseline starts at the first
audited state, not at an aspirational zero. Starting later "once things
settle" is how unsafe debt becomes invisible. If early churn makes
waivers frequent, that frequency is itself useful signal, reported, not
suppressed.

---

## 7. Diagnostics (proposed codes)

All diagnostics: stable code, span, trilingual message (EN/BN/Banglish),
and a suggested fix. Draft EN wording; BN/Banglish below are drafts
requiring lexicon/native review before freeze — the requirement is that
all three exist and are tested, not that these exact strings ship.

| Code | Condition | EN (draft) | BN (draft) | Banglish (draft) |
|---|---|---|---|---|
| `E8601` | Unsafe site without SAFETY | "unsafe site has no SAFETY comment" | "অনিরাপদ সাইটে SAFETY মন্তব্য নেই" | "onirapod site-e SAFETY montobbo nei" |
| `E8602` | SAFETY missing required field | "SAFETY comment is missing field `{field}`" | "SAFETY মন্তব্যে `{field}` ক্ষেত্রটি নেই" | "SAFETY montobbe `{field}` field-ti nei" |
| `E8603` | Orphan SAFETY comment | "SAFETY comment is not attached to any unsafe site" | "SAFETY মন্তব্যটি কোনো অনিরাপদ সাইটের সঙ্গে যুক্ত নয়" | "SAFETY montobbo-ti kono onirapod site-er shonge jukto noy" |
| `E8604` | Ratchet increase, no waiver | "unsafe count increased in `{scope}`: {old} → {new}" | "`{scope}`-এ অনিরাপদ সংখ্যা বেড়েছে: {old} → {new}" | "`{scope}`-e onirapod songkhya bereche: {old} → {new}" |
| `E8605` | Baseline slack (not tightened) | "baseline is stale; run `pirbaba audit unsafe --update-baseline`" | "বেসলাইন পুরনো; `--update-baseline` চালান" | "baseline purono; `--update-baseline` chalan" |
| `E8606` | Waiver expired / invalid | "unsafe waiver for `{scope}` expired on {date}" | "`{scope}`-এর ছাড় {date}-এ শেষ হয়েছে" | "`{scope}`-er chhar {date}-e shesh hoyeche" |
| `E8607` | Unclassified unsafe op | "unclassified unsafe operation; extend the audit classifier" | "অশ্রেণিবদ্ধ অনিরাপদ অপারেশন" | "oshreniboddho onirapod operation" |
| `E8608` | Placeholder SAFETY text | "SAFETY field `{field}` looks like a placeholder" | "SAFETY-এর `{field}` ক্ষেত্রটি প্লেসহোল্ডার মনে হচ্ছে" | "SAFETY-er `{field}` field-ti placeholder mone hocche" |

Severity: all `E86xx` are errors in `--check` mode. A warning-only mode
may exist for local exploration but must never be the CI configuration;
warning-only SAFETY enforcement is how coverage quietly rots.

---

## 8. Dependencies and implementation order

This slice cannot be built first, and pretending otherwise would produce
the grep-counter §3.1 forbids. Required predecessors, in order:

1. Lexer/parser producing an AST with spans and comment attachment.
2. Frozen unsafe surface: block/fn/impl forms and the unsafe-op catalogue
   (what operations require unsafe). Every later addition to the catalogue
   extends §4.2 and the classifier (§3.5).
3. Macro system with expansion provenance (§4.3), or an explicit decision
   that v2 audit precedes macros and macro-generated unsafe is initially
   impossible (not merely uncounted).
4. Module/package system defining scopes (§6.2).
5. Trilingual lexicon entries: unsafe keyword, SAFETY marker, field
   labels, diagnostic strings (§3.2, §7).

Implementation steps once unblocked: (a) classifier + inventory report;
(b) SAFETY parser + `E8601–E8603, E8608`; (c) baseline + ratchet +
`E8604–E8606`; (d) waivers; (e) JSON schema freeze + determinism tests;
(f) CI wiring of `--check`. Each step lands with its §9 tests; the ratchet
is switched on in CI the same change the first baseline is committed.

---

## 9. Test plan

No test below exists yet; there is no code to test. This is the suite that
must exist before the slice is called done. Fixtures are small `.prr`
programs with hand-counted expected vectors — expected numbers derived by
reading the fixture, never by running the tool and pasting its output
(that would make the tests tautological).

### 9.1 Counting correctness

- One fixture per site kind (§2.1) and per op kind (§4.2); assert the full
  metric vector, not just the headline count.
- Nested unsafe; unsafe fn with ops in body + multiple call sites;
  safe abstraction wrapping unsafe; FFI declaration + calls; inline asm.
- `unsafe` appearing in strings, comments, and identifiers
  (`unsafe_count`) counts as **zero** sites.
- Commented-out unsafe code counts as zero; `cfg`-disabled unsafe is
  reported in a separate `disabled` tally (visible, not ratcheted, not
  hidden) — exact treatment to be pinned when `cfg` exists.
- Macro stamping N unsafe sites counts N (§4.3); macro defining one block
  expanded once counts one.

### 9.2 SAFETY enforcement

- Missing comment ⇒ `E8601`; each missing field ⇒ `E8602` naming the
  field; orphan ⇒ `E8603`; placeholder values (`TODO`, empty, one word)
  ⇒ `E8608`.
- Comment separated from site by a blank line / unrelated statement ⇒
  treated as missing + orphan (attachment rules, §5.1).
- Adding a new op kind to a documented block without updating the comment
  ⇒ failure (§5.4.2).
- Caller-side and callee-side comments both required (§5.3): documented
  callee + undocumented call site still fails.

### 9.3 Trilingual invariance

- The same fixture program in EN, BN, and Banglish surfaces ⇒ identical
  metric vectors, identical site classification, identical pass/fail.
- SAFETY markers and field labels recognised in all three surfaces;
  mixed-surface file (EN code, BN SAFETY) behaves per the language-mixing
  rules of the lexicon slice — and whichever way that is decided, a test
  pins it.
- Every `E86xx` diagnostic renders in all three languages; a missing
  translation fails the test suite (charter 1).

### 9.4 Ratchet behaviour

- Increase without waiver ⇒ `E8604`, exit 1, delta shown per component.
- Decrease without baseline update ⇒ `E8605` (slack); after
  `--update-baseline`, clean; re-adding the removed unsafe then fails.
- `--update-baseline` refuses an unwaived increase (tool-level, not just
  CI-level).
- Gaming fixtures: merging two blocks into one (blocks ↓, ops =, lines ≈)
  must not present as an improvement in the total vector; splitting one
  block into many; moving unsafe std → tests scope (grand total and
  destination scope both catch it, §6.2); hiding ops behind an unsafe fn
  (calls metric catches it).
- Waiver: valid waiver permits exactly the waived amount in the waived
  scope/metric and no more; expired waiver ⇒ `E8606`; waiver cannot cover
  `undocumented_sites`.

### 9.5 Robustness and determinism

- Unparseable file, unclassified op, missing baseline, malformed baseline
  ⇒ exit 2, no partial report presented as complete (§3.5).
- Same input run twice ⇒ byte-identical JSON; file-order permutation ⇒
  identical report (sorted output, §4.5).
- Fuzz the SAFETY-comment parser and baseline parser: no panics, only
  diagnostics. (Fuzzer choice depends on toolchain slice.)
- Large synthetic corpus (generated fixture, e.g. 100k lines with known
  unsafe density): counts exact, runtime within §11.4 budget.

### 9.6 Self-audit

The compiler/toolchain's own `.prr` code (once self-hosting begins) and
std are audited by the tool in CI with the ratchet on. A tool that exempts
its own codebase fails acceptance (§10).

---

## 10. Acceptance criteria

This slice is done only when **all** of the following are demonstrably
true, with evidence (CI run / report) attached to the claim:

1. `pirbaba audit unsafe` (final name TBD) inventories sites from the AST
   per §4.2–§4.4; no text-search counting anywhere in the implementation.
2. 100% SAFETY coverage enforced: `undocumented_sites = 0` is a hard CI
   gate in every scope, with structured fields per §5.2.
3. Ratchet live in CI: baseline checked in, equality rule (§6.1) enforced,
   waivers per §6.4, non-negotiable floors per §6.5.
4. Trilingual invariance tests (§9.3) pass; all `E86xx` diagnostics exist
   in EN, BN, and Banglish.
5. Full §9 suite passes, including gaming, determinism, and fail-closed
   cases; expected counts in fixtures are hand-derived.
6. JSON report schema v1 frozen, deterministic, documented.
7. Self-audit (§9.6): std + toolchain audited by the tool itself in CI;
   bootstrap-asm trusted boundary listed in the report (§4.4).
8. Performance budgets in §11.4 measured and met on a stated machine.
9. Documentation: user-facing page explaining unsafe, SAFETY format, and
   the waiver process, in all three languages (charter 1) — a gate
   developers cannot read about is a gate they will route around.

Until then the correct status line is the one at the top of this file:
spec only, unimplemented, counts N/A.

---

## 11. C / Rust / Go criteria

Comparisons are **criteria for future measurement**, per charter: no claim
without numbers, and numbers only from a stated machine, corpus, and tool
version. The three languages frame three different questions; conflating
them produces nonsense, so they are separated.

### 11.1 Vs C — "is the unsafe boundary demarcated at all?"

In C, essentially every line is implicitly unsafe: raw pointers, unchecked
indexing, and manual memory management need no marker, so there is nothing
to audit and no count to ratchet (tools like clang-tidy / static analysers
approximate this after the fact, heuristically). Pirbaba's criterion is
therefore not a speed or count race against C but a demarcation property C
cannot offer:

- **C1.** 100% of operations in the §4.2 op catalogue occur only inside
  audited unsafe sites; the compiler (not just the audit) rejects them
  elsewhere. Test: fixture suite attempting each op in safe code must fail
  to compile. (Enforcement lives in the compiler slice; this slice audits
  what that slice confines.)
- **C2.** The trusted/unsafe fraction of std (unsafe lines ÷ total lines,
  from the audit report) is published per release. No target number is
  set in v2 — inventing one before std exists would be fiction — but the
  metric must exist, be ratcheted, and trend flat-or-down.
- **C3 (runtime, charter 2).** Audit tooling adds zero runtime cost
  (§3.3): binary with vs without audit step is byte-identical in codegen.
  Unsafe itself remains the escape hatch that lets hot paths match
  `gcc -O2` where bounds checks would cost — but each such use pays for
  its speed with a SAFETY proof and a ratchet slot. Speed bought with
  undocumented unsafe is disallowed by §6.5, full stop.

### 11.2 Vs Rust — "is the audit at least as strict as Rust practice?"

Rust is the reference: `unsafe` blocks/fns/impls, the community `// SAFETY:`
convention, Clippy's `undocumented_unsafe_blocks` lint, and `cargo-geiger`
for dependency unsafe counting. Pirbaba must meet or beat that bar, since
"memory-safe as Rust" is the charter claim:

- **R1.** SAFETY coverage: Rust makes this a lint (opt-in, warn-by-default
  in Clippy pedantic/nursery usage varies); Pirbaba makes it a hard error
  with structured fields (§5.2) — stricter than Rust practice. Criterion:
  `undocumented_sites = 0` enforced in CI, not merely linted.
- **R2.** Counting breadth ≥ `cargo-geiger`-style categories: blocks, fns,
  impls, and per-op-kind breakdown (§4.2), including dependencies/scopes
  and generated code, from the AST rather than heuristics.
- **R3.** Ratchet: Rust has no built-in unsafe-count ratchet; Pirbaba
  shipping one (§6) is a deliberate exceed-Rust criterion. Criterion:
  increase-without-waiver demonstrably fails CI (§9.4).
- **R4.** Caller/callee/impl obligations all documented (§5.3), matching
  Rust's `# Safety` docs convention for unsafe fns and extending the same
  requirement to call sites and impls uniformly.
- **R5 (honesty bound).** None of R1–R4 proves soundness, in Rust or in
  Pirbaba. The claim permitted by this slice is "unsafe is fully
  inventoried, justified, and ratcheted", never "proven memory-safe".
  Soundness additionally depends on the borrow checker, type system, and
  std correctness slices.

### 11.3 Vs Go — "does auditing stay cheap, and is unsafe rarer than Go's?"

Go confines unsafety mainly to the `unsafe` package (`unsafe.Pointer`,
`Sizeof`, etc.) plus `//go:linkname`-style escapes; `go vet` includes
`unsafeptr` checks and the race/checkptr instrumentation catches some
misuse at runtime. Go's lesson is that a small, obvious unsafe surface
plus fast tooling keeps people honest.

- **G1.** Surface size: Pirbaba's unsafe-op catalogue (§4.2) is enumerated
  in one place and every entry is audited; adding an op requires extending
  the classifier or the build breaks (§3.5). Criterion: catalogue and
  classifier are tested for exact correspondence.
- **G2.** Audit speed (charter 4): see §11.4. Go-class compile times are
  worthless if the safety gate is the slow step developers skip.
- **G3.** No runtime-instrumentation dependence: unlike checkptr-style
  dynamic checks, Pirbaba's audit is static and always-on in CI; dynamic
  checks (bounds checks etc.) are a separate slice and must not be
  weakened to compensate for audit cost.

### 11.4 Performance budgets (to be measured, not yet met)

On a stated reference machine and corpus (to be fixed by the bench slice;
the user's Vega 7 PC profile in project memory is the eventual target,
but no number is claimed here):

- Audit of a 100k-line corpus: **< 1 s** wall, single-threaded baseline;
  incremental re-audit of one changed file in a warm cache: **< 100 ms**.
  (Budgets, not results. If measurement misses them, the budget or the
  implementation changes in the open — the gate is not quietly dropped.)
- Audit step overhead vs plain compile of the same corpus: **< 5%** of
  compile wall time, so `--check` can run on every CI build and locally
  without friction.
- Zero runtime overhead per C3: verified by identical codegen output.

### 11.5 Reporting rule

Any future comparison published from this slice must state: corpus,
machine, tool/compiler versions, exact commands, and raw counts — for
Pirbaba and for any C/Rust/Go baseline alike. A comparison missing those
is not evidence and must not be quoted as such.

---

## 12. Open questions (need owner decisions, not silent defaults)

1. Baseline format: TOML vs JSON (§6.3) — diffability vs schema tooling.
2. SAFETY field set: is `test:` required-present (§5.2) or optional in
   early bootstrap when test infrastructure is thin?
3. Per-module ratcheting (§6.2): enable in v2 or defer until modules
   stabilise?
4. Content-hash staleness flagging (§5.4.3): v2 or later?
5. Waiver maximum duration and approver rules (§6.4): 90 days proposed.
6. Exact BN/Banglish spellings: unsafe keyword, SAFETY marker, field
   labels, diagnostic strings (§3.2, §7) — lexicon slice + native review.
7. Treatment of `cfg`-disabled unsafe in counts (§9.1) once `cfg` exists.
8. Whether `unsafe trait` / `unsafe impl` exist in the language at all;
   if not, `unsafe_impls` is removed from the vector by spec amendment,
   not left as a permanently-zero vanity metric.

---

## 13. Summary

Unsafe is where Pirbaba's Rust-class safety claim either holds or leaks.
This spec makes every unsafe site AST-counted, SAFETY-justified in a
structured trilingual format, and subject to a no-growth ratchet with
expiring waivers — stricter than Rust's lint-based practice, demarcated in
a way C cannot offer, and budgeted to stay Go-cheap. None of it exists
yet: no parser, no tool, no baseline, counts honestly N/A. The next step
is the dependency chain in §8, not a grep counter.
