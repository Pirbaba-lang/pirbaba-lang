# Bootstrap Repository Layout

Status: **specification only — unimplemented.** Nothing in this document
exists yet except where §2 says so. No directory, script, checker, or test
described here may be reported as done until it is on disk and its check in
§9 has actually been run.

Scope: the professional layout of the Pirbaba repository starting from the
near-empty restart tree — what lives where, how things are named, how the
documentation is structured, and what is forbidden. This document decides
layout only. It does not decide language semantics, compiler architecture,
or the standard library surface; those get their own documents under the
structure defined here.

Governing constraints, from `CHARTER.md` at the repository root:

1. Trilingual 1:1:1 — English, Bangla script, and Banglish, no subset.
2. Fast as C, measured against `gcc -O2`, no claim without numbers.
3. Memory-safe as Rust — ownership/borrow, no null, bounds-checked,
   explicit `unsafe`.
4. Compile-time fast as Go, measured every step.
5. Assembly-written bootstrap seed; self-hosting endgame.
6. Accurate over volume. Bootstrap only.

Every layout decision below exists to make one of those six checkable.
A directory that serves none of them does not get created.

---

## 1. Principles

1. **A path is a claim.** A reader must be able to guess a file's contents
   from its path alone, without opening it and without knowing project
   history. If the name needs history to decode (`wave21`, `fix2`,
   `96_..._v2`), it is not a name, it is a diary entry.
2. **Create on first real file, never in advance.** No empty directories,
   no `.gitkeep`, no placeholder `README.md` announcing future work.
   Git does not track empty directories anyway; a layout drawn ahead of
   content becomes fiction the moment content disagrees. The tree in §3
   is the *target shape*; each directory is created by the commit that
   adds its first real file.
3. **One home per fact.** Each topic has exactly one canonical file.
   Other files link to it; they never restate it. Duplicated text drifts,
   and drifted text is how a trilingual project ends up with three
   different languages.
4. **Source, test, benchmark, and document are different kinds of thing**
   and never share a directory. A benchmark is not a test (it has no
   pass/fail), a test fixture is not an example (it is not written to be
   read), and a design note is not a specification (it is not normative).
5. **Generated output is never committed.** Build products, rendered
   frames/photos, benchmark raw output, and generated documentation go
   to ignored directories or are delivered outside git. What is in git
   is what a human wrote and reviewed.
6. **Small files, one responsibility.** Soft limit 1,000 lines per source
   or document file. Crossing it is not forbidden, but the commit that
   crosses it must say why splitting was wrong. Mega-files are where
   accuracy goes to die.
7. **The layout must survive self-hosting.** The assembly seed is
   temporary by design (charter §5); the Pirbaba-written compiler is
   permanent. The tree gives the seed a clearly fenced home so it can
   shrink and eventually be deleted without renaming everything else.

## 2. Current state (honest inventory)

At the time of writing the repository contains exactly:

```text
pirba/
├── CHARTER.md      # the six charter points
├── README.md       # five lines: name, .prr, charter summary
├── asm/            # empty directory (untracked by git)
├── bench/          # empty directory (untracked by git)
├── docs/
│   └── v2/         # restart design documents, numbered (see §5.3)
└── tests/          # empty directory (untracked by git)
```

There is no compiler, no standard library, no build system, no test, and
no benchmark. `asm/`, `bench/`, and `tests/` are intentions, not
structure; §10 says what happens to each. The numbered documents under
`docs/design/` — including this one — are restart working papers, not the
documentation structure. §5.3 and §10 define how they are retired.

## 3. Target layout

```text
pirba/
├── README.md               # what Pirbaba is, build/run in <10 lines, links
├── CHARTER.md              # the six points; changes only by user ruling
├── LICENSE                 # decided before first public release, not after
├── CONTRIBUTING.md         # build, test, naming, and review rules (short)
├── CHANGELOG.md            # user-visible changes per release, newest first
├── Makefile                # the one entry point: build / test / bench / check
├── .gitignore              # build/, dist/, editor and OS junk
├── .editorconfig           # charset, line endings, final newline
│
├── bootstrap/              # the assembly seed (charter §5); fenced, temporary
│   ├── README.md           # what the seed can/cannot compile; deletion criteria
│   └── asm/                # x86-64 assembly sources, one module per file
│
├── compiler/               # the Pirbaba-written compiler (.prr), self-hosting
│   └── pirbaba/            # package root; modules mirror pipeline stages
│       ├── lexer.prr
│       ├── parser.prr
│       ├── checker.prr     # types, ownership/borrow, safety (charter §3)
│       ├── codegen.prr
│       └── main.prr        # the single `pirbaba` binary entry point
│
├── std/                    # standard library, written in Pirbaba
│   └── <module>.prr        # one module per file; see §4.3 for naming
│
├── runtime/                # runtime support linked into produced programs
│                              (only when a real runtime exists; may start
│                               inside bootstrap/ and move out — see §10)
│
├── examples/               # complete, runnable, readable programs
│   └── <name>/             # one directory per example, with its own README
│       ├── main.prr
│       └── README.md       # what it shows, expected output
│
├── tests/                  # correctness only; every file here can fail
│   ├── unit/               # per-module tests, mirroring compiler/ and std/
│   ├── integration/        # whole-program compile-and-run cases
│   ├── conformance/        # trilingual equivalence (charter §1), §8.2
│   ├── diagnostics/        # golden files: exact error text, all 3 languages
│   └── safety/             # programs that must be rejected (charter §3)
│
├── benchmarks/             # performance only; nothing here passes/fails
│   ├── runtime/            # Pirbaba vs gcc -O2 (charter §2), §8.1
│   ├── compile-time/       # pirbaba build vs go build (charter §4), §8.3
│   └── results/            # committed summaries only; raw output ignored
│
├── tools/                  # developer scripts; never shipped, never imported
│   ├── check-layout        # enforces §4–§5 mechanically (§9)
│   ├── check-trilingual    # 1:1:1 parity across keywords/docs/diagnostics
│   └── run-benchmarks      # one command, reproducible, prints environment
│
└── docs/                   # see §6 for the full structure
    ├── index.md
    ├── language/           # normative language specification
    ├── stdlib/             # standard library reference
    ├── compiler/           # compiler internals (informative, not normative)
    ├── learning/           # tutorials; en/ bn/ banglish/ mirrored 1:1:1
    ├── rfcs/               # proposals; the one numbered exception (§5.2)
    ├── decisions/          # architecture decision records, dated, immutable
    └── releases/           # per-release notes, one file per version
```

Decisions embedded in this tree, with reasons:

- **`bootstrap/` and `compiler/` are separate top-level trees**, not
  `src/asm` and `src/prr`. The seed and the self-hosted compiler have
  different languages, different lifetimes, and different trust levels.
  When self-hosting lands, `bootstrap/` is deleted in one commit and
  nothing else moves. Merging them under `src/` would make that deletion
  a rename storm.
- **No `src/` wrapper.** `compiler/`, `std/`, and `runtime/` *are* the
  source. A `src/` layer adds a path component that carries no
  information in a single-language-project repository. (Rust and Go
  projects need it for their tooling; Pirbaba's tooling is ours.)
- **`benchmarks/`, not `bench/`.** Full words at the top level; the top
  level is the table of contents of the whole project and is read by
  strangers. Abbreviations are for inside files, where context exists.
- **`tests/` is split by kind of claim**, not by author or by date:
  unit (a module is right), integration (a program works), conformance
  (the three languages agree), diagnostics (errors say exactly this),
  safety (this program must not compile). Each kind has a different
  failure meaning, so each gets a directory.
- **`tools/` is quarantined.** Scripts there may be written in any
  language available on the developer machine, are never imported by
  `compiler/` or `std/`, and are never part of a release. This is the
  one place where "whatever works" is acceptable, and fencing it keeps
  that attitude from leaking into the compiler.
- **One binary, one entry point.** `compiler/pirbaba/main.prr` produces
  the single `pirbaba` executable. No second compiler, no helper
  binaries with their own names, unless a future decision record in
  `docs/decisions/` says otherwise.
- **`Makefile` is the single entry point** (`make build`, `make test`,
  `make bench`, `make check`) so that "how do I verify this?" has one
  answer regardless of what the bootstrap is currently made of. What
  the targets invoke internally may change; the interface may not.

Rejected alternatives:

- *Monorepo-style `packages/`* — Pirbaba is one language, not a product
  suite; package machinery would be volume without accuracy (charter §6).
- *Flat root with everything in `src/`* — hides the seed/self-hosted
  distinction that charter §5 makes central.
- *Per-wave or per-phase directories* (`phase4/`, `wave21/`) — encodes
  project history into paths; forbidden by §5.1. History belongs in git
  log and `CHANGELOG.md`, not in the tree.

## 4. Naming

### 4.1 Directories and files

| Kind | Convention | Examples |
|---|---|---|
| Top-level directories | full lowercase words, hyphen if compound | `compiler/`, `benchmarks/`, `compile-time/` |
| Documentation files | `kebab-case.md` | `ownership-model.md`, `getting-started.md` |
| Pirbaba sources | `snake_case.prr`, module = file | `string_builder.prr` |
| Assembly sources | `snake_case.s`, one module per file | `lexer_core.s` |
| Test cases | descriptive `snake_case`, named for the claim | `borrow_after_move_rejected.prr` |
| Golden files | same stem as their case, `.golden` suffix | `borrow_after_move_rejected.golden` |
| Benchmarks | named for the workload, language-neutral stem | `fibonacci`, `json_parse` |
| Scripts in `tools/` | `kebab-case`, verb-first, no extension if executable | `check-layout`, `run-benchmarks` |

Rules that apply everywhere:

- ASCII only in paths. Bangla script belongs *inside* files, never in
  file names — paths must survive every filesystem, shell, and zip tool.
- No spaces, no uppercase in paths (except the conventional root files:
  `README.md`, `CHARTER.md`, `LICENSE`, `CONTRIBUTING.md`,
  `CHANGELOG.md`, `Makefile`). Case-sensitive filesystems make
  `Lexer.prr` vs `lexer.prr` a portability bug, not a style choice.
- A file's name states its contents, not its status. `new_parser.prr`,
  `parser_final.prr`, `parser2.prr` are all forbidden; there is one
  parser and it is called `parser.prr`. Superseded work is deleted or
  lives in git history.
- Extensions are honest: `.prr` is Pirbaba, `.s` is assembly, `.md` is
  Markdown. No `.txt` documents, no extensionless source files.

### 4.2 Identifiers inside code

Specified here only where layout depends on it; full style rules belong
in `docs/language/` and `CONTRIBUTING.md`:

- Types: `PascalCase`. Functions and variables: `snake_case`.
  Constants: `SCREAMING_SNAKE_CASE`.
- Every public identifier has exactly three surface names — English,
  Bangla script, Banglish — bound to one canonical internal name.
  The canonical name is what appears in file names, module paths, and
  compiler internals; the three surface names are data (a keyword/alias
  table), never three copies of the code. This is the layout-level
  meaning of charter §1: **1:1:1 in the language, 1 copy in the tree.**
- A standard-library module file is named by its canonical name
  (`std/file_io.prr`), and its three surface names are declared inside
  it. There are never `std/en/`, `std/bn/`, `std/banglish/` copies.

### 4.3 Standard library modules

One module per file, named for the capability, not the implementation:
`std/math.prr`, `std/text.prr`, `std/file_io.prr`. A module that grows
past the §1.6 soft limit splits by sub-capability into a directory of
the same name (`std/text/builder.prr`) — the name a user imports does
not change when the file layout does.

## 5. Forbidden: numbered and historical junk

### 5.1 The rule

No path component may encode sequence, date, authorship, or process
history. Concretely forbidden anywhere in the tree (outside §5.2):

- Leading numbers: `01_intro.md`, `96_bootstrap_....md`, `3_parser.prr`
- Version suffixes: `lexer_v2.prr`, `design-final.md`, `spec-new.md`
- Wave/phase/agent/batch markers: `wave21/`, `phase4_notes.md`,
  `agent96_output/`
- Dates: `2026-12-18-fix.md` (release notes and decision records are
  the dated exceptions, §6.5, and they carry the date as metadata
  inside the file or as a version name, not as a sorting hack)
- Copy markers: `parser_copy.prr`, `parser (1).prr`, `old/`, `backup/`,
  `archive/`, `misc/`, `temp/`, `stuff/`
- Status markers: `todo_parser.prr`, `wip_lexer.prr`, `broken_test.prr`

Rationale: numbers and dates in names are a sorting crutch that rots.
`96_` means "the ninety-sixth thing someone wrote," which tells a reader
nothing about content, forces renumbering or gaps forever, and makes
every cross-reference fragile. Ordering that matters is expressed by an
index file (`docs/index.md`, a table of contents) that can be reordered
without renaming anything.

### 5.2 The two legitimate exceptions

Sequence numbers are allowed only where the number *is* the identity
and is assigned by a registry, never by an author picking the next
integer in a folder listing:

1. **RFCs**: `docs/rfcs/0001-trilingual-keywords.md`. The number is a
   permanent citation handle; the registry is the directory itself plus
   the index in `docs/rfcs/README.md`. RFCs are never renumbered or
   deleted; a superseded RFC says so in its header.
2. **Releases**: `docs/releases/v0.1.0.md`. The version is the identity.

Decision records (§6.5) are dated inside the file and named by topic
(`decisions/self-hosting-cutover.md`), not numbered — ADRs in many
projects are numbered, but here the topic name is the better handle and
one numbered series (RFCs) is enough.

### 5.3 Status of `docs/design/` and this file

The restart working papers under `docs/design/` violate §5.1 by
construction — numbered, version-suffixed, process-named. They are
tolerated exactly once, as the bootstrap design pass, under these terms:

- They are **working papers, not documentation**. Nothing in `docs/design/`
  is normative, and no file outside `docs/design/` may link into it.
- Each one is retired by migration, not by accumulation: when its topic
  is decided, the decision is written properly under §6 (specification,
  RFC, or decision record, with a §4 name) and the `docs/design/` file is
  deleted in the same commit.
- When the last file migrates, `docs/design/` is deleted. It is never
  renamed to `docs/v3/`. A second numbered pass would prove the rule
  was decorative.
- This file is not exempt from its own rule; it is merely scheduled
  last, since it defines the structure the others migrate into. Its
  permanent home is `docs/compiler/repository-layout.md` (informative)
  with the enforceable subset in `CONTRIBUTING.md`.

## 6. Documentation structure

### 6.1 Kinds of documentation, kept apart

| Directory | Kind | Normative? | Reader |
|---|---|---|---|
| `docs/language/` | language specification | **yes** — defines correct | implementers, conformance tests |
| `docs/stdlib/` | library reference | **yes** — defines correct | users of `std/` |
| `docs/learning/` | tutorials | no — teaches, may simplify | new users, incl. a 10-year-old |
| `docs/compiler/` | internals & layout | no — describes current code | contributors |
| `docs/rfcs/` | proposals | no — until accepted into spec | everyone, before a change |
| `docs/decisions/` | decision records | historical — why, immutably | future contributors |
| `docs/releases/` | release notes | historical | users upgrading |

The normative/informative split is load-bearing: when `docs/language/`
and the compiler disagree, one of them has a bug and the disagreement
is reportable. When a tutorial and the compiler disagree, the tutorial
is merely wrong. Conflating the two is how specifications quietly become
descriptions of whatever the code happens to do.

### 6.2 `docs/index.md` is the only table of contents

One index, linking every document exactly once, grouped by §6.1 kind.
Ordering lives here and only here (§5.1). A document not reachable from
the index does not exist as far as readers are concerned, and
`tools/check-layout` treats an unindexed document as an error (§9).

### 6.3 Trilingual documentation

Charter §1 applies to documentation, with the same "one copy in the
tree" discipline as §4.2, adapted per kind:

- **`docs/learning/` is mirrored 1:1:1**: `learning/en/`,
  `learning/bn/`, `learning/banglish/` contain the same files with the
  same stems (`getting-started.md` in all three). A tutorial page may
  not merge in one language only; `tools/check-trilingual` fails the
  check if the three trees' file sets differ. Content parity (same
  examples, same order, same exercises) is a review requirement;
  file-set parity is mechanical.
- **`docs/language/` and `docs/stdlib/` are single-source**: the
  specification text is written once, and every keyword, type, builtin,
  and diagnostic it mentions is presented in all three surface forms at
  the point of definition (a three-column table or equivalent). Three
  translated copies of a normative spec would drift into three specs.
  If full translation is later wanted, it is generated or checked
  against the single source — never hand-maintained in parallel.
- **`docs/compiler/`, `docs/rfcs/`, `docs/decisions/`,
  `docs/releases/`** are contributor-facing and written in one language
  (author's choice), but any language surface they quote — keywords,
  diagnostics, example code — must show all three forms or link to the
  spec section that does.
- Example code in any document must compile. Where an example is a
  complete program it lives in `examples/` or `tests/` and the document
  includes or links it, rather than pasting a copy that can rot.

### 6.4 Writing rules

- Every document starts with a one-paragraph summary a reader can stop
  after. Status lines ("specification only — unimplemented") are
  mandatory on anything describing unbuilt work; honesty about state is
  a layout concern because readers navigate by it.
- No document claims a performance, safety, or compile-time property
  without linking the benchmark or test that measures it (§8). "Fast"
  without a number is marketing, and marketing has no directory here.
- Cross-references are relative links to canonical files (§1.3), never
  "see the other document" prose and never links into `docs/design/`.
- SVG only for diagrams, no emoji in documentation or learning material,
  no screenshots of text. Diagrams are source files under
  `docs/<section>/assets/` beside the document that uses them.

### 6.5 Decision records and releases

A decision record is a short immutable file: context, decision,
consequences, date, and what would have to change to revisit it. It is
never edited after acceptance except to add a "superseded by" line.
Release notes are one file per version, written for users, summarising
`CHANGELOG.md` entries — the changelog is the running log, the release
file is the frozen story.

## 7. Tests, examples, benchmarks: layout rules

- **Mirror rule**: `tests/unit/` mirrors the tree it tests —
  `compiler/pirbaba/lexer.prr` is tested by
  `tests/unit/compiler/lexer/` (or `lexer_test.prr` beside the mirror
  path). A contributor must find the test for a module by transforming
  its path, not by searching.
- **One claim per case file**, named for the claim (§4.1). A failing
  file name must already tell the reader what broke.
- **Golden files are reviewed like code.** A change to a `.golden`
  file is a change to specified behaviour (especially diagnostics,
  §8.2) and is never bulk-regenerated without reading the diff.
- **Examples must run.** Every `examples/<name>/` builds and produces
  its documented output under `make test`; an example that stops
  working is a bug, not a doc issue.
- **Benchmarks are workloads, not programs with opinions.** Each
  benchmark directory contains the same algorithm in each compared
  language with the same input, plus a `README.md` stating what is
  measured and what is deliberately excluded (startup, I/O, warmup).
  Unfair comparisons are worse than none (charter §2, §6).
- **No test or benchmark depends on network, wall-clock luck, or
  machine-specific paths.** Timing results record the machine and
  toolchain versions in the summary (§8.1) instead of pretending to be
  universal.

## 8. Charter criteria the layout must make measurable

The layout is not decoration; it is the scaffolding for the three
comparisons in the charter. Each criterion below names where its
evidence lives. Until that evidence exists and has been run, the
corresponding claim is **unproven** and must be stated that way.

### 8.1 Fast as C (charter §2)

- Evidence: `benchmarks/runtime/<workload>/` with Pirbaba and C sources
  side by side; C compiled with `gcc -O2` (flags recorded in the
  workload README; `-O3`/`-march=native` variants may be added as
  extra columns, never as a replacement for the `-O2` baseline).
- `tools/run-benchmarks` builds both, runs each workload multiple
  times, and writes a summary to `benchmarks/results/` containing:
  per-workload times, the geometric mean of Pirbaba/C ratios, machine,
  OS, `gcc --version`, and Pirbaba version/commit.
- Criterion: a speed claim may be made only as "geomean X.XX× vs
  gcc -O2 on <machine>, <date>, commit <hash>", citing the committed
  summary. "Fast as C" as an unqualified sentence is forbidden in
  README and docs until the geomean is at or below 1.00 and stays
  there across the full workload set.
- Layout requirement: runtime benchmarks never live in `tests/`, so a
  slow machine can never turn CI-style correctness checks red, and a
  fast result can never mask a wrong one. Correctness of benchmark
  output is asserted by the harness before timing begins.

### 8.2 Memory-safe as Rust (charter §3)

- Evidence: `tests/safety/` — programs that must be **rejected**:
  use-after-move, borrow conflicts, out-of-bounds access that is
  statically known, null construction, and `unsafe` operations outside
  an explicit `unsafe` block. Each case pairs the program with the
  exact expected diagnostic (§7 golden rule).
- Positive counterpart: `tests/integration/` contains the safe
  equivalents that must compile and run, so the checker cannot "pass"
  safety by rejecting everything.
- Trilingual surface: every diagnostic in `tests/diagnostics/` and
  `tests/safety/` is golden-tested in English, Bangla script, and
  Banglish. A diagnostic that exists in one language only is a charter
  §1 failure, caught by `tools/check-trilingual` plus the golden set.
- Criterion: "memory-safe as Rust" may be claimed only for the specific
  properties with rejecting tests in `tests/safety/`, listed by name.
  Properties without tests are listed as unproven in
  `docs/language/` — the spec states the aspiration, the test tree
  states the reality, and the gap between them is public.

### 8.3 Compile-time fast as Go (charter §4)

- Evidence: `benchmarks/compile-time/` — a fixed corpus (the compiler
  itself once self-hosting, plus a generated large program before
  that) compiled cold and incrementally by `pirbaba build` and by
  `go build` on an equivalent Go program, same machine, same summary
  format as §8.1.
- The corpus and methodology are fixed in the benchmark README before
  first measurement, so the comparison cannot be tuned after seeing
  numbers. Cold-cache and warm-cache results are reported separately;
  neither is hidden.
- Criterion: as §8.1 — claims cite the committed summary with machine
  and versions. Layout requirement: compile-time benchmarks are
  separate from runtime benchmarks because they optimise in opposite
  directions; one directory would invite conflating the two numbers.

### 8.4 Self-hosting (charter §5), as a layout property

- `bootstrap/README.md` states, at all times, exactly which language
  subset the assembly seed can compile and the criteria for deleting
  `bootstrap/` (the Pirbaba-written compiler compiles itself, passes
  `make test`, and its output passes the same suite).
- Criterion: self-hosting is claimed only when the seed is deleted or
  reduced to a documented, frozen stage-0 that the normal build does
  not use. Two compilers maintained in parallel indefinitely is a
  layout failure, whatever their individual quality.

## 9. Mechanical enforcement (design of the checks)

Rules that are only prose will be broken by the first busy week.
`tools/check-layout`, run by `make check`, enforces mechanically —
**designed here, not yet implemented**:

1. Every path matches §4.1 conventions (case, charset, extensions).
2. No path component matches the §5.1 forbidden patterns (leading
   digits, `_v<digit>`, `wave`/`phase`/`agent` markers, copy/status
   words), outside `docs/rfcs/` and `docs/releases/`.
3. No empty directories and no `.gitkeep` files are tracked.
4. Every document under `docs/` is linked from `docs/index.md`
   (§6.2), and every link target exists.
5. `docs/learning/{en,bn,banglish}/` file sets are identical (§6.3);
   delegated to `tools/check-trilingual`, which also verifies keyword
   and diagnostic tables have all three surface forms.
6. No tracked file is a build product (`.o`, binaries, `build/`,
   `dist/`, rendered images outside `docs/**/assets/`).
7. Files over the §1.6 soft line limit are reported as warnings with
   the file named, so growth is a conscious decision.

Test design for the checker itself: `tests/unit/tools/check-layout/`
contains fixture trees — one clean tree that must pass, and one tree
per rule that must fail with that rule named in the output. A checker
without failing fixtures is assumed to check nothing.

## 10. Migration from the current tree

Ordered, each step a single reviewable commit, none of them inventing
content to fill directories (§1.2):

1. Add `.gitignore` and `.editorconfig`; extend `README.md` to the §3
   standard (what, build/run placeholder stated honestly as
   unimplemented, links to `CHARTER.md` and `docs/index.md`).
2. Create `docs/index.md` and the §6.1 section directories **as their
   first real documents land**, starting with this document's permanent
   home at `docs/compiler/repository-layout.md`.
3. Retire `docs/design/` file by file per §5.3 as each topic is decided;
   delete the directory with the last migration.
4. Replace the empty `asm/` with `bootstrap/asm/` in the commit that
   adds the first real assembly source, together with
   `bootstrap/README.md` stating the seed's subset. Until then, `asm/`
   is deleted rather than kept as a promise.
5. Replace the empty `bench/` with `benchmarks/runtime/` and
   `benchmarks/compile-time/` when the first workload and harness
   exist (§8.1, §8.3); replace the empty `tests/` substructure as the
   first case of each kind is written.
6. Add `Makefile` with `build`/`test`/`bench`/`check` targets as soon
   as there is anything to build; before that, a Makefile with fake
   targets would be exactly the volume-over-accuracy failure charter
   §6 forbids.
7. Add `tools/check-layout` with its §9 fixtures in the same commit
   that first claims the layout is enforced — not before, and the
   claim is not made before.

## 11. Acceptance criteria

This specification is satisfied — and only then may the layout be
described as implemented — when all of the following are true and
verified by running the named check, not by inspecting intentions:

- [ ] The tracked tree matches §3 for every directory that exists, and
      no tracked directory is empty (§1.2, §9.3).
- [ ] `make check` runs `tools/check-layout` and
      `tools/check-trilingual` and passes on the real tree.
- [ ] The checker's fixture suite (§9) passes: clean tree accepted,
      one violating tree per rule rejected with the rule named.
- [ ] No tracked path matches a §5.1 forbidden pattern outside the
      §5.2 exceptions; `docs/design/` no longer exists.
- [ ] `docs/index.md` links every document under `docs/` exactly once,
      with no dangling links (§6.2, §9.4).
- [ ] `docs/learning/` file sets are identical across `en/`, `bn/`,
      and `banglish/` (§6.3, §9.5), or `docs/learning/` does not yet
      exist and no tutorial claim is made anywhere.
- [ ] Every example under `examples/` builds and matches its
      documented output under `make test` (§7), or `examples/` does
      not yet exist.
- [ ] Benchmark summaries, if any performance claim appears in
      `README.md` or `docs/`, exist under `benchmarks/results/` in the
      §8.1 format and support the exact wording of the claim.
- [ ] Safety claims, if any appear, name the `tests/safety/` cases
      that prove them (§8.2); unproven properties are listed as
      unproven in `docs/language/`.
- [ ] `bootstrap/README.md` accurately states the seed's compilable
      subset and deletion criteria (§8.4), or `bootstrap/` does not
      yet exist and no bootstrap claim is made.

Until every applicable box is checked by an actual run, the honest
status of this layout is: **designed, unimplemented.**
