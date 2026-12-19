# 15 — Parser: Modules, `mod` / `use`, Visibility (v2)

> **Status: SPEC ONLY — UNIMPLEMENTED.**
> At the time of writing the repository contains only `CHARTER.md`, `README.md`,
> and empty `asm/`, `bench/`, `docs/`, `tests/` directories. There is **no lexer,
> no parser, no resolver, no test, and no benchmark** for anything in this
> document. Every grammar rule, diagnostic, and number below is a *design target
> to be built and measured*, not a description of existing behaviour. No claim
> in this file may be quoted as a result.
>
> Charter constraints that bind this slice (from `CHARTER.md`):
> 1. Trilingual 1:1:1 — English = Bangla script = Banglish, no subset.
> 2. Fast as C — measured vs `gcc -O2`, geomean reported, no claim without numbers.
> 3. Memory-safe as Rust — ownership/borrow, no null, bounds-checked, `unsafe` explicit.
> 4. Compile fast as Go — measured compile time every step.
> 5. Assembly-written bootstrap seed; self-hosting endgame.
> 6. Accurate over volume. Bootstrap only, then ask the user for suggestion.

Scope of this slice: parsing and resolving `mod` declarations, `use` imports,
visibility, trilingual keyword aliases for the module system, include-once
semantics, filesystem path resolution, and import-cycle handling. Out of scope:
macros, generics, traits, conditional compilation, package-manager/dependency
fetching, and separate-compilation artifact format (each needs its own slice;
where this spec touches them it says so explicitly).

---

## 1. Design decisions (summary)

| # | Decision | Rationale |
|---|----------|-----------|
| D1 | Modules form a **tree** rooted at the crate root file. Each file has exactly one parent module. | One owner per file ⇒ include-once is structural, not a guard hack (contrast C `#include` guards). |
| D2 | `mod foo;` loads a file; `mod foo { … }` is inline. No textual inclusion anywhere. | Parsed once into an AST; imports never splice source text, so no macro/define leakage (contrast C headers). |
| D3 | File layout is Rust-2018 style: `foo.prr` may own children in `foo/bar.prr`. `foo/mod.prr` is **not** supported in v2. | One canonical location per module ⇒ no ambiguity, faster lookup, simpler diagnostics. |
| D4 | Default visibility is **private**; `pub` widens it. Restricted forms `pub(super)`, `pub(crate)` exist. `pub(in path)` is deferred. | Rust-like least-privilege; small surface for the bootstrap. |
| D5 | `use` cycles between modules are **rejected** in v2 (the module graph must be a DAG), even though the *parser* accepts them syntactically. | Go-like: enables one-pass, parallel, cacheable compilation. Trade-off recorded in §8. |
| D6 | All three languages' keywords are aliases for the **same token kinds**, active simultaneously in every file. Mixing languages in one file is legal. | True 1:1:1: translation between languages is a token substitution that cannot change the AST. |
| D7 | Path resolution never searches the current working directory and has no ambient include path. | Reproducible builds; no "works on my machine" header shadowing (contrast C `-I` order). |
| D8 | Glob imports (`::*`) are legal but second-class: explicit imports shadow them, and ambiguity is an error only at the use site. | Convenience without silent name capture. |

---

## 2. Trilingual keyword aliases

Banglish is defined as the deterministic Roman spelling of the Bangla keyword,
so Bangla ⇄ Banglish is a mechanical transliteration and English ⇄ Bangla is a
dictionary substitution. All three spellings lex to one `TokenKind`; the AST
stores no language tag per node (only spans), which is what makes the
AST-identity property test in §10 possible.

| TokenKind | English | Bangla script | Banglish | Meaning |
|-----------|---------|---------------|----------|---------|
| `KW_MOD` | `mod` | `অংশ` | `ongsho` | declare a module ("part") |
| `KW_USE` | `use` | `আনো` | `ano` | bring a name into scope ("bring") |
| `KW_PUB` | `pub` | `প্রকাশ্য` | `prokashyo` | public / visible outside |
| `KW_AS` | `as` | `হিসেবে` | `hishebe` | rename on import ("as / in the capacity of") |
| `KW_SELF` | `self` | `নিজ` | `nij` | the current module |
| `KW_SUPER` | `super` | `উপরের` | `uporer` | the parent module ("of the one above") |
| `KW_CRATE` | `crate` | `মূল` | `mul` | the crate root ("root") |
| `KW_PRIV` | `priv` | `গোপন` | `gopon` | explicit private (optional, = default) |

Notes and obligations:

- **Reserved everywhere.** All 24 spellings are reserved words in every file,
  regardless of the file's dominant language. Cost: identifiers such as `ano`,
  `nij`, or `mul` cannot be user names. This is accepted deliberately —
  context-dependent reservation would break D6 (mixed-language files) and make
  translation non-mechanical. The reserved list must be published in the
  language reference in all three languages.
- **`নামে`/`name` was rejected** as the spelling for `as`: `name` is too common
  an English identifier to reserve. `হিসেবে`/`hishebe` has no such collision.
- **Native-speaker review is an open gate.** The Bangla spellings above are
  proposed, not ratified. Before implementation freezes the keyword table, the
  user (native speaker) must confirm each word is natural and simple enough for
  a 10-year-old, per the project's learning-section rule. Changing a spelling
  later is a breaking change; changing it now is free.
- **Identifiers** may be written in any script (Unicode XID), including Bangla.
  Source is UTF-8; identifiers and paths are compared after NFC normalization.
  Zero-width joiner/non-joiner (U+200D/U+200C) inside an identifier are
  preserved for display but ignored for identity comparison — this must be
  tested, because Bangla conjuncts make invisible-character bugs likely.
- **Diagnostics** for this slice (§9) must exist as templates in all three
  languages with identical placeholders. A diagnostic that exists in only one
  language is a charter violation and fails acceptance, even if the code works.

Example — the same module header in the three languages; all three must parse
to a byte-identical AST (modulo spans):

```pirbaba
// English
pub mod net;
use crate::net::socket as sock;
use super::config::{load, save as store};
```

```pirbaba
// Bangla script
প্রকাশ্য অংশ net;
আনো মূল::net::socket হিসেবে sock;
আনো উপরের::config::{load, save হিসেবে store};
```

```pirbaba
// Banglish
prokashyo ongsho net;
ano mul::net::socket hishebe sock;
ano uporer::config::{load, save hishebe store};
```

(Identifiers such as `net`, `socket`, `load` are user names and are *not*
translated; only keywords are. Standard-library module names are a separate
slice and must themselves be trilingual when they exist.)

---

## 3. Grammar (EBNF)

```ebnf
module_item   = vis? "mod" ident ( ";" | "{" item* "}" ) ;
use_item      = vis? "use" use_tree ";" ;
use_tree      = path ( "::" ( "*" | "{" use_tree_list "}" ) )?
              | path "as" ident
              | "self" "as" ident ;
use_tree_list = use_tree ( "," use_tree )* ","? ;
path          = path_anchor? ident ( "::" ident )* ;
path_anchor   = "crate" "::" | "super" ( "::" "super" )* "::"
              | "self" "::" | "::" ;            (* leading :: = external/std root *)
vis           = "pub"
              | "pub" "(" "super" ")"
              | "pub" "(" "crate" ")"
              | "priv" ;                          (* explicit form of the default *)
ident         = XID_Start XID_Continue* ;         (* minus the 24 reserved spellings *)
```

Parser obligations:

- `mod` and `use` items are legal only at module top level in v2 (not inside
  function bodies). Block-scoped `use` is deferred; the parser must reject it
  with a targeted diagnostic, not a generic parse error.
- The parser is purely syntactic for paths: `use a::b::c;` parses even if `a`
  does not exist. Existence, visibility, and cycles are resolver concerns (§5–§8).
  This separation keeps the parser single-pass and lets error recovery continue.
- **Error recovery:** on a malformed `mod`/`use` item, synchronize to the next
  `;` or unmatched `}` and continue parsing the rest of the file, collecting
  multiple diagnostics per file. The parser must never panic/abort on arbitrary
  bytes (fuzz gate, §10).
- Every AST node carries a source span (file id, byte offset, length). Spans are
  required for the cycle and visibility diagnostics in §9; a node without a
  span is a bug.
- AST representation for the assembly bootstrap: arena-allocated nodes,
  interned identifier strings (one copy per distinct name), `ModuleId` as a
  dense `u32` index. No per-node heap allocation; arena growth is bounds-checked
  (charter rule 3 applies to the compiler itself, not only to user programs).

---

## 4. Visibility semantics

An item's visibility is relative to the module that declares it:

| Declaration | Visible in declaring module | Visible in descendants | Visible in parent | Visible in siblings / elsewhere in crate | Visible outside crate |
|---|---|---|---|---|---|
| (default) / `priv` | yes | yes | no | no | no |
| `pub(super)` | yes | yes | yes | no | no |
| `pub(crate)` | yes | yes | yes | yes | no |
| `pub` | yes | yes | yes | yes | yes, if every ancestor module is also `pub` |

Rules:

1. **Private means "this module and below."** A child module can see its
   ancestors' private items (it is inside their scope); a parent cannot see a
   child's private items. This matches Rust and is the least surprising rule
   for encapsulation: a module's internals are hidden from the outside, not
   from its own children.
2. **Reachability is conjunctive.** A `pub` item inside a private module is
   effectively crate-internal at most: every module on the path from the crate
   root must be visible to the importer for the item to be nameable.
3. **Re-export cannot launder visibility.** `pub use a::secret;` is an error if
   `secret` is not itself visible at the re-export's visibility level. The
   alias created by `use … as …` has its own visibility, but it can never
   exceed the visibility of its target.
4. **Visibility is checked at the use site**, with the diagnostic pointing at
   both the import span and the declaration span (§9, E1504).
5. `pub` on a `use` makes the imported name part of the importing module's
   public surface (re-export); plain `use` is a private import usable only
   inside the importing module and its descendants.

Worked example (must become a golden test):

```pirbaba
mod outer {
    pub(crate) fn shared() {}
    fn hidden() {}
    pub mod inner {
        pub fn api() {}
        fn secret() {}
    }
}
use outer::inner::api;        // OK
use outer::shared;            // OK: pub(crate)
use outer::hidden;            // ERROR E1504: private to outer
use outer::inner::secret;     // ERROR E1504: private to inner
```

---

## 5. Path resolution

A path is resolved relative to the module containing the `use`/`mod` item:

- `crate::a::b` — from the crate root.
- `super::a`, `super::super::a` — from the parent / grandparent module.
  `super` past the root is an error (E1505), not a wrap-around.
- `self::a` — from the current module. A bare `a::b` is equivalent to
  `self::a::b` for items declared in or imported into the current module.
- `::a::b` — from the external root: the standard library and declared
  dependencies only. There is no other absolute namespace in v2.

Name-resolution order inside a module: (1) items declared in the module,
(2) explicit `use` imports, (3) glob imports. An explicit name shadows a glob
name silently; two glob imports providing the same name are ambiguous **only
if that name is actually used** (E1506 at the use site), so adding a glob
import cannot break a file that never touches the colliding name. Two explicit
imports of the same name (after aliasing) are an immediate error (E1503),
even if unused — explicit duplication is almost always a mistake.

Grouped imports `use a::{b, c as d};` are exactly equivalent to writing the
individual `use` items; the AST may keep the group for span fidelity, but
resolution semantics must not differ. A trailing comma is legal.

---

## 6. Filesystem mapping and include-once

### 6.1 Mapping `mod foo;` to a file

For a declaration `mod foo;` in file `dir/parent.prr`, the only candidate is
`dir/parent/foo.prr` — except in the crate root file `dir/main.prr`
(or `lib.prr`), where the candidate is `dir/foo.prr`. Children of `foo` live
in `dir/foo/…` (root case) or `dir/parent/foo/…` accordingly. There is exactly
one candidate path per declaration: no search list, no fallback, no
`foo/mod.prr` alternative (D3, D7). If the candidate does not exist, the error
(E1501) names the exact path that was expected, in the user's language.

Additional rules:

- Module names map to file names verbatim after NFC normalization; comparison
  is case-sensitive even on case-insensitive filesystems (a file `Foo.prr`
  does not satisfy `mod foo;` — this prevents "works on Windows, breaks on
  Linux" divergence).
- A module name may not be `.`/`..`, contain a path separator, or be a
  reserved spelling. `mod` names are identifiers, so this is mostly enforced
  by the grammar; the resolver still checks, because file names come from disk.
- The resolved canonical path must lie inside the crate root directory.
  Symlinks are followed for identity (§6.2) but a symlink escaping the crate
  root is an error (E1507) unless the target is a declared dependency root.
  This is a supply-chain/reproducibility guard, not decoration.
- Files not reachable from the root via `mod` declarations are not compiled,
  not parsed, and not errors. (Contrast Go, where every file in a directory is
  in the package; Pirbaba's explicit tree makes dead files inert.)

### 6.2 Include-once

- **Identity is by canonical file, not by spelling.** The same file reached
  via different relative spellings, symlinks, or hard links (same device+inode
  where the OS provides it) is the **same module**: parsed exactly once,
  assigned one `ModuleId`, one AST shared immutably by all importers.
- **Diamond imports are free.** If `a` and `b` both `use crate::c`, `c` is
  parsed and type-checked once. There is no include guard to write and no
  order dependence: import order never changes semantics (contrast C headers,
  where order and guards are load-bearing).
- **One file, one parent (D1).** Declaring the same file as a child of two
  different modules (`mod x;` in two parents resolving to the same canonical
  file) is an error (E1502) naming both declaration sites. Sharing is done
  with `use`, not by re-parenting. This keeps `super::` unambiguous.
- **Distinct files with identical contents are distinct modules.** Identity is
  never by content hash; two copies of a file are two modules with separate
  types, exactly as in Rust/Go.
- Inline modules (`mod foo { … }`) have no file and are identified by their
  declaration site; they participate in visibility and `super::` identically
  to file modules.

---

## 7. What the parser hands to the resolver

For each module the parser produces: `ModuleId`, parent `ModuleId` (or none
for the root), canonical file path (or inline marker), the list of child `mod`
declarations, the list of `use` items (path segments as interned ids, alias if
any, visibility, glob/group flags, span), and the declared items with their
visibilities. The resolver then: builds the module tree (loading files per
§6), checks include-once and single-parent rules, resolves every `use` path,
checks visibility, detects cycles (§8), and produces a resolved import graph
or a set of diagnostics. Neither stage may consult the network, the clock, or
environment variables; given the same files, output must be bit-identical
(reproducibility gate, §10).

---

## 8. Cycles

- **Module-tree cycles are impossible by construction**: a file has one parent
  (D1) and children live in subdirectories, so `mod` declarations cannot loop.
  The E1502 check is the enforcement point.
- **`use` cycles are rejected in v2 (D5).** If module A's imports (transitively)
  depend on module B and B's depend on A, resolution fails with E1508 printing
  the full cycle path (`a → b → c → a`) with a span for each edge, in the
  user's language. Self-import (`use crate::a;` inside `a`) is a cycle of
  length 1 and is reported the same way.
- **Why reject, when Rust allows it?** A DAG permits Go-style compilation:
  modules can be type-checked in topological order, in parallel, and cached
  independently — directly serving charter rule 4 (compile fast as Go) and
  keeping the assembly bootstrap tractable. The known cost: mutually recursive
  types/functions across modules must live in one module or be restructured
  (e.g. extract the shared types into a third module both sides import).
  This trade-off must be revisited with measurements before v3; if real
  programs hit it often, a two-phase declaration-resolution design (parse all
  headers first, then bodies) is the documented escape hatch, at known
  compile-time cost. It is **not** to be smuggled in silently.
- The *parser* must still parse cyclic programs without looping or crashing;
  cycle detection is the resolver's job and must terminate on adversarial
  graphs (iterative DFS / SCC with explicit stack — no unbounded recursion,
  since the bootstrap is assembly and stack depth is a real limit).

---

## 9. Diagnostics (this slice)

Codes are stable once shipped; message templates exist in English, Bangla, and
Banglish with identical placeholders (`{name}`, `{path}`, …). The language is
chosen by `--lang` flag, else the file's dominant keyword language, else
English. Every diagnostic carries: code, primary span, related spans where
listed, and a one-line suggested fix where one exists.

| Code | Condition | Related span |
|------|-----------|--------------|
| E1501 | `mod foo;` file not found; message names the exact expected path | — |
| E1502 | Same canonical file declared as child of two modules | first declaration |
| E1503 | Duplicate explicit import name in one module | first import |
| E1504 | Import of an item not visible from here (§4) | item declaration |
| E1505 | `super::` past the crate root | — |
| E1506 | Ambiguous name from two glob imports, at use site | both glob imports |
| E1507 | Module file resolves outside the crate root | — |
| E1508 | `use` cycle; message prints the full cycle path | each edge in cycle |
| E1509 | `mod`/`use` inside a function body (v2 restriction) | — |
| E1510 | Reserved spelling used as an identifier | — |

Example (English rendering; Bangla/Banglish renderings are acceptance items,
not optional extras):

```
error[E1508]: import cycle: net → config → net
  --> src/net.prr:3:5
   | use crate::config::load;
   |     ^^^^^^^^^^^^^^^^^^^
  --> src/config.prr:1:5
   | use crate::net::socket;
   |     ^^^^^^^^^^^^^^^^^
help: move the shared items into a third module that both can import
```

---

## 10. Test plan

All tests are to be written before/with the implementation; none exist yet.

**Parser unit tests**
- Every grammar production in §3, positive and negative; grouped imports,
  trailing commas, nested groups, `self as x`, glob, each visibility form.
- Error recovery: a file with three malformed `use` items yields three
  diagnostics and still parses the valid items after them.
- Reserved spellings rejected as identifiers in all three languages (E1510);
  Bangla identifiers accepted; NFC/NFD spellings of the same identifier are
  the same name; ZWJ/ZWNJ identity rule (§2) exercised explicitly.

**Trilingual property tests**
- For a corpus of module-header programs, mechanical translation
  English ⇄ Bangla ⇄ Banglish (keyword substitution only) yields identical
  ASTs modulo spans — checked by AST hash. Any divergence is a charter bug.
- Mixed-language files (e.g. `pub অংশ net; ano mul::net;`) parse and resolve
  identically to the single-language versions.
- Every diagnostic code E1501–E1510 rendered in all three languages from the
  same failing program; placeholder sets compared mechanically.

**Resolver integration tests**
- Visibility matrix of §4 exercised exhaustively (each row × each importer
  position: self, child, parent, sibling, cousin, external), including the
  conjunctive-reachability and no-laundering rules.
- Include-once: diamond import parses the shared file exactly once (assert via
  a parse counter in the test harness); same file via symlink and via `../`
  spelling is one `ModuleId`; two identical-content files are two modules;
  dual-parent declaration is E1502 with both spans.
- Path resolution: `crate::`, `super::` chains, `self::`, leading `::`,
  bare paths, aliasing, glob shadowing, glob ambiguity only at use site,
  duplicate explicit import, `super` past root.
- Cycles: self-loop, 2-cycle, long cycle, cycle through re-exports, cycle
  reachable only via glob; each must produce E1508 with the correct path and
  terminate quickly. A deep acyclic chain (≥10,000 modules) must resolve
  without stack overflow (iterative algorithms, §8).
- Filesystem: missing file (E1501 names expected path), case-mismatched file
  name rejected, symlink escaping crate root (E1507), unreachable `.prr` file
  ignored, inline vs file module equivalence.

**Robustness**
- Fuzz the parser with random bytes and with mutated valid programs: no crash,
  no hang, no unbounded memory; every input yields an AST or diagnostics.
- Determinism: same input tree compiled twice (and with files enumerated in
  different directory order) yields identical resolved graph and diagnostics.

---

## 11. Acceptance criteria

This slice is done only when **all** of the following hold, with evidence:

- [ ] Keyword table (§2) ratified by the user for Bangla naturalness; table
      published in the language reference in all three languages.
- [ ] Parser implements §3 grammar with spans and error recovery; unit tests
      in §10 pass.
- [ ] Resolver implements §4–§8 semantics; integration tests in §10 pass,
      including the exhaustive visibility matrix and include-once parse-count
      assertion.
- [ ] Diagnostics E1501–E1510 exist with templates in English, Bangla, and
      Banglish; trilingual property tests pass (AST-hash identity).
- [ ] Fuzz gate passes (no crash/hang on the fuzz corpus); determinism gate
      passes.
- [ ] Benchmarks in §12 have been **run and recorded** with machine, compiler
      versions, and raw numbers; no performance claim is made before that.
- [ ] A Bangla learning-section page explains modules/imports/visibility
      simply enough for a 10-year-old, with SVG-only diagrams and no emoji,
      updated in the same commit as the implementation (project rule).

Until every box is checked, the honest status of this slice remains
**unimplemented**, regardless of how much code exists.

---

## 12. C / Rust / Go comparison criteria

Modules are a compile-time concept: they must cost **zero** at runtime (no
module registry, no import-time initialization order, no per-call indirection
attributable to the module system). The comparisons therefore split into
compile-time behaviour (vs Go and Rust) and the C header model this design
replaces, plus a runtime sanity check that the zero-cost claim holds.

**Methodology (applies to every number):** same machine, recorded CPU/RAM/OS;
`gcc -O2` for C, `rustc -O` (release) for Rust, `go build` for Go, Pirbaba
bootstrap binary as built; each measurement is the median of ≥10 runs after
warm-up; report per-benchmark numbers and the geomean; publish the benchmark
sources alongside results. A single run, a different machine, or a missing
version string invalidates the comparison.

| Criterion | Benchmark / check | Target (to verify, not a result) |
|---|---|---|
| Compile time vs Go | Synthetic DAGs: wide (1 root importing 1,000 leaf modules), deep (chain of 1,000), diamond-heavy (shared leaves) — equivalent Pirbaba/Go/Rust programs | Pirbaba wall-clock compile ≤ Go's on the geomean; report Rust for reference (expected slower; the gap must be explained, not hidden) |
| Parse-once vs C headers | Diamond graph where a common "header" is included by 500 translation units in C vs imported by 500 modules in Pirbaba | Pirbaba parses the shared unit once (parse counter = 1); total front-end time reported against `gcc -O2` preprocessing+parse of the C version |
| Incremental rebuild | Touch one leaf module in the 1,000-module DAG; recompile | Only the leaf and its dependents re-resolve; wall time reported vs `go build` and `cargo build` equivalents |
| Memory during compile | Peak RSS on the wide/deep/diamond DAGs | Reported for all four compilers; Pirbaba arena design (§3) must not exceed Go's peak RSS on the geomean — if it does, that is reported as a failure, not tuned away silently |
| Runtime zero-cost | Program split across many modules vs the same program in one module, hot loop calling cross-module functions; compare vs single-file C (`gcc -O2`), Rust, Go equivalents | No statistically significant runtime difference attributable to module boundaries; cross-module calls inline/optimize as same-module calls do. Any gap vs C is reported with the geomean per charter rule 2 |
| Safety of the compiler itself | Parser/resolver run under the fuzz corpus (§10) with bounds checks enabled | No out-of-bounds access, no null dereference, no unbounded recursion — the Rust-like guarantee (charter rule 3) applied to the bootstrap's own module handling; any `unsafe` escape in this slice must be individually justified in writing |
| Diagnostic quality | The E1501–E1510 corpus rendered in three languages; cycle and visibility errors compared with `rustc`/`go` equivalents for information content | Each diagnostic names the offending span, the related span, and a fix; no diagnostic is a bare "error" without location |

**Explicit non-goals for v2** (so their absence is not later mistaken for a
bug): dynamic loading/plugins, cyclic imports (§8), `pub(in path)`,
block-scoped `use`, `foo/mod.prr` layout, textual inclusion of any kind, and
package fetching. Each requires its own spec slice and user approval before
implementation.

---

## 13. Open questions for the user

1. Bangla keyword spellings in §2 — natural and simple enough, or replace any?
2. Crate root file name: `main.prr` / `lib.prr` (Rust-like), or a Pirbaba name?
3. Is rejecting `use` cycles in v2 (D5, Go-like) acceptable, knowing mutually
   recursive cross-module types must be restructured until revisited?
4. Should glob imports exist at all in v2, or be deferred for explicitness?

No implementation of this slice should start until at least questions 1 and 3
are answered; the rest can be decided during the bootstrap.
