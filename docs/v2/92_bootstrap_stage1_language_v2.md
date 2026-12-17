# 92 — Bootstrap Stage 1: The Pirbaba-Written Compiler (v2)

> **Status: SPEC / DESIGN ONLY — UNIMPLEMENTED.**
> Nothing in this document exists yet: no Stage 0 seed, no Stage 1
> compiler, no `.prr` source, no test, no benchmark number. Every
> "must" below is a requirement on future work, not a description of
> present behaviour. No claim in this file may be quoted as achieved
> until the acceptance gate in §9 passes on a named commit with its
> evidence attached.
>
> Scope of this slice: what language subset Stage 1 needs, how
> Stage 1 is written *in Pirbaba itself*, and the dogfooding rules
> that keep that honest. It does not design the full language, the
> standard library, or later stages beyond the fixed-point test that
> proves Stage 1 worked.

Charter anchors (from `CHARTER.md`, not re-decided here):

1. Trilingual 1:1:1 — English = Bangla script = Banglish, no subset.
2. Fast as C — measured vs `gcc -O2`, geomean reported.
3. Memory-safe as Rust — ownership/borrow, no null, bounds-checked,
   `unsafe` explicit.
4. Compile fast as Go — measured compile time.
5. Assembly-written bootstrap seed; self-hosting endgame.
6. Accurate over volume. Bootstrap only, then ask the user.

---

## 1. Definitions: the three stages

| Stage | Written in | Compiled / built by | Produces |
|---|---|---|---|
| **Stage 0 (seed)** | x86-64 assembly, by hand | assembler + linker only | `pirbaba0` binary |
| **Stage 1** | Pirbaba (`.prr`), the subset in §4 | `pirbaba0` | `pirbaba1` binary |
| **Stage 2** | Pirbaba (`.prr`), *same source as Stage 1* | `pirbaba1` | `pirbaba2` binary |

Rules of definition:

- **D1.** Stage 1 and Stage 2 are the *same source tree*. There is no
  separate "Stage 2 compiler" to write. Stage 2 exists only as the
  fixed-point proof (§9, gate A1).
- **D2.** Stage 0 is the only hand-written assembly. Its job is the
  minimum needed to compile the §4 subset — nothing more. Every
  feature added to Stage 0 must be justified by a Stage 1 source
  need, recorded in the commit that adds it.
- **D3.** "Self-hosting" means exactly: `pirbaba1` compiles the
  Stage 1 source and the result behaves identically to `pirbaba1`
  (§9 A1/A2). It does not mean the full language, a standard library,
  other targets, or other operating systems. Those are later,
  separately authorised work.
- **D4.** Target for bootstrap is one platform only: Linux x86-64,
  ELF, no libc dependency assumed for the seed (raw syscalls). Any
  wider target matrix is out of scope until the user directs it.
- **D5.** If Stage 0 cannot compile some §4 feature, the feature is
  cut or simplified — Stage 1 source is never rewritten in another
  language to work around it. The subset serves the bootstrap, not
  the reverse.

## 2. Why a subset, and the sizing principle

A compiler is a large program: lexer, parser, name/type checking,
code generation, file I/O, diagnostics, data structures (interned
strings, vectors, hash maps, arenas). Writing it needs a real
language; requiring the *whole* future language first means the
bootstrap never starts.

**Sizing principle:** the Stage 1 subset is the smallest feature set
in which a correct, readable compiler can be written without
contortions — and every feature in it must pay for itself twice:
once implemented in Stage 0 (assembly, expensive) and once used in
Stage 1 source. A feature used once, or replaceable by a simpler
feature already present, is cut.

Consequences:

- No feature enters §4 because the final language "should have it".
  It enters because compiler code needs it, with the use site named.
- No feature is kept in Stage 1 source in a form Stage 0 implements
  differently from how Stage 1 implements it for Stage 2. Semantics
  must be identical across stages, or the fixed point is meaningless.
- The subset is frozen before Stage 1 source writing begins (§8,
  rule G2). Unfreezing requires the change procedure in §8 G7.

## 3. What the Stage 1 compiler must do (functional spec)

`pirbaba1` (and identically `pirbaba0`, for the subset) must:

- **F1.** Accept one or more `.prr` source files on the command line,
  in any of the three language surfaces (English / Bangla script /
  Banglish), including mixed-surface files if the trilingual spec
  permits mixing — that permission is decided in the trilingual
  spec, not here; whichever it decides, all stages obey it alike.
- **F2.** Lex, parse, resolve names, type-check (including ownership
  / borrow rules of §4.6), and emit a native x86-64 ELF executable.
  Whether emission is direct machine code or via an assembler is a
  codegen design decision for its own slice; this document requires
  only that the output runs and that §9's determinism gate can be
  applied to it.
- **F3.** Reject invalid programs with a diagnostic that carries
  file, line, column, and a message in the surface language of the
  source (all three surfaces, 1:1:1 — a diagnostic existing in only
  one surface is a charter violation, not a TODO).
- **F4.** Exit non-zero on any error, emit no output file on error
  (or delete a partial one), and never crash (segfault / trap /
  hang) on any input, valid or invalid. A crash on malformed input
  is a P0 defect at every stage.
- **F5.** Be deterministic: same input bytes + same flags ⇒
  byte-identical output bytes, on the same machine. No timestamps,
  absolute paths, hash-seed randomness, or address-dependent bytes
  in the output. (This is what makes the fixed-point test possible.)
- **F6.** Need no network, no environment variables, and no files
  other than its inputs and declared runtime/shim objects (§6) to
  build. A clean checkout plus the seed must suffice.

Explicit non-goals for Stage 1: optimisation beyond the baseline
needed for §10's C comparison, incremental compilation, package
management, REPL, language server, cross-compilation, Windows/macOS
targets, a general-purpose standard library. Each may be proposed
later; none may be smuggled into the bootstrap.

## 4. The Stage 1 feature set (the subset)

Each item lists: the feature, why compiler code needs it, and the
simplest acceptable form. "Simplest acceptable" is a ceiling, not a
floor — Stage 0 implements no more than this.

### 4.1 Lexical / surface

- UTF-8 source; identifiers may contain Bangla-script characters.
  *Why:* trilingual 1:1:1 is non-negotiable, including in the
  compiler's own source (§8 G4).
- Integer, boolean, and string literals; string escapes minimal
  (`\n`, `\t`, `\\`, `\"`, `\0` or equivalent). Char/byte literal.
- Line comments. Block comments only if trivial in Stage 0.
- Every keyword, builtin type name, and builtin function in the
  subset exists in all three surfaces with identical semantics.
  The keyword table is data, shared by spec and tests (§7 T1).

### 4.2 Types

- Fixed-width integers: at minimum `i64`, `u64`, `i32`, `u32`, `u8`,
  `usize`/`isize` (or exact trilingual equivalents). *Why:* compiler
  manipulates offsets, lengths, machine words, and bytes.
- `bool`. No implicit integer↔bool or integer↔integer conversion;
  explicit casts (`as`-equivalent) with defined truncation/extension.
- Structs with named fields; enums (tagged unions) with payloads.
  *Why:* AST nodes, tokens, types, and diagnostics are naturally
  enums-of-structs; encoding them as integer tags + parallel arrays
  would make Stage 1 source unreadable and error-prone — the exact
  failure dogfooding exists to expose.
- Arrays with compile-time length; slices (pointer+length view) over
  arrays and heap buffers; string as slice of bytes/`u8` with UTF-8
  validity checked where the surface requires it.
- References: shared `&T` and exclusive `&mut T` (surface spellings
  per trilingual spec), with the borrow rules of §4.6.
- Function types only if needed for a named use site (e.g. a sort
  comparator); otherwise deferred. Closures: **deferred** — compiler
  code can use named functions and explicit context structs.
- `Option`-equivalent and `Result`-equivalent as ordinary enums in
  the subset (not special compiler magic), plus a `?`-equivalent
  propagation operator if Stage 0 cost is small; otherwise explicit
  match. *Why:* no null (charter 3); every fallible operation in a
  compiler — allocation, file I/O, parse — needs a typed failure path.
- No generics in the subset, except possibly a small fixed set of
  compiler-known containers (§4.7) if hand-writing monomorphised
  versions proves unworkable. Generics are the single most expensive
  feature to put in an assembly seed; the default answer is no, and
  §8 G7 governs any exception. *Cost accepted:* some duplicated
  container code in Stage 1 source. That duplication is evidence for
  the later generics design, and must be logged as such (§8 G6).

### 4.3 Control flow and functions

- `if`/`else` as statement and expression; `while`; `for` over ranges
  and slices; `match` on enums/integers/bools with exhaustiveness
  checking; `break`/`continue`; early `return`.
- Recursion (parser and tree walks are recursive). Stack usage must
  be bounded by input nesting depth, and deep nesting must produce a
  diagnostic, not a stack-overflow crash (F4).
- Multiple return values via struct/tuple return, or out-parameters
  via `&mut`. Tuples only if cheaper in Stage 0 than 2-field structs.
- No exceptions, no `goto`, no tail-call guarantee required.

### 4.4 Modules

- Multi-file programs: one module per file, explicit imports,
  visibility (public/private) at item level. *Why:* a compiler in one
  file is unmaintainable and proves nothing about the module system.
- No cyclic imports in the subset (diagnostic if attempted), unless
  the module spec decides otherwise for all stages alike.
- No macros, no conditional compilation in the subset. If Stage 1
  source seems to need a macro, that is a logged language-design
  finding (§8 G6), not a bootstrap feature.

### 4.5 Memory model surface

- Ownership: values have one owner; move semantics by default for
  non-copy types; small scalar types are copy.
- Borrowing: `&T` / `&mut T` with aliasing rules (§4.6), lifetimes
  inferred within a function; explicit lifetime parameters only if a
  named Stage 1 use site cannot be written without them.
- Heap allocation through an explicit allocator value or a small set
  of builtin allocation functions returning `Option`/`Result` —
  allocation failure is a handled error, never a null dereference.
- Arena allocation as a library pattern in Stage 1 source (compiler
  data lives for one compilation; arenas avoid most individual
  frees). The language must not *require* arenas; it must merely not
  prevent them.
- Deterministic destruction (RAII-equivalent) or explicit free —
  decided by the memory-model spec; whichever, Stage 0 and Stage 1
  implement the identical rule, and leaks in a short-lived compiler
  process are acceptable only where documented as arena-owned.

### 4.6 Safety rules the subset must enforce

These are checked by the compiler (both stages), not conventions:

- No null / null dereference; absence is `Option`.
- Bounds-checked indexing of arrays and slices; out-of-bounds is a
  defined panic/abort with diagnostic location, never memory access.
  Unchecked indexing exists only inside `unsafe` (§4.8).
- Integer overflow: defined behaviour (panic in checked builds;
  wrapping only via explicit wrapping operations). Silent undefined
  behaviour is prohibited. Which mode the shipped compiler uses is a
  build-flag decision, recorded with benchmark results (§10).
- Use-after-move, use-after-free, double-free, and data races are
  compile-time errors under the ownership/borrow rules. The borrow
  checker in the subset may be simpler than Rust's (e.g. stricter,
  rejecting some valid programs) — stricter is acceptable, unsound
  is not. Every known over-strictness is logged (§8 G6).
- Uninitialised reads are compile-time errors.
- `match` exhaustiveness; unreachable-code warnings permitted.

### 4.7 Minimal runtime / library surface

Only what compiler code calls, each item trilingual 1:1:1:

- File read (whole file), file write, argv access, exit with code,
  write to stdout/stderr.
- Byte/string operations: length, slice, compare, find, concat into
  a growable buffer.
- Growable vector and hash map (string-keyed at minimum) — as
  subset library code written in Pirbaba where possible, so Stage 0
  does not grow container logic in assembly. If a container must be
  a builtin, that fact and its reason are recorded.
- Integer↔string conversion, formatted output sufficient for
  diagnostics (no general printf clone).
- Process exit codes and panic/abort with message + location.

Anything beyond this list is standard-library work and out of scope.

### 4.8 `unsafe` and the syscall shim

- `unsafe` (trilingual spellings) is an explicit, greppable block;
  inside it, raw pointers, unchecked indexing, and foreign calls are
  permitted. Outside it, they are compile errors.
- The only foreign surface Stage 1 may touch is a small, enumerated
  syscall shim: open/read/write/close, mmap/munmap or brk-equivalent
  for allocation, exit, and argv/env access if not provided by the
  runtime. The shim is the one place assembly or foreign code may
  sit under Stage 1 (§6), and its full interface fits on one page.
- Every `unsafe` block in Stage 1 source carries a comment stating
  the invariant it upholds and why safe code cannot express it.
  Review rejects uncommented `unsafe`.

### 4.9 Explicitly deferred (not in the subset)

Generics (see §4.2), traits/interfaces, closures, async, threads,
floating point (unless a named use site appears — a compiler does
not need it; benchmarks needing float are separate programs, §10),
operator overloading, macros, reflection, FFI beyond §4.8, dynamic
linking of user libraries, separate compilation/incremental builds.
Deferred means: Stage 0 does not implement it, Stage 1 source does
not use it, and its absence is not a bootstrap defect.

## 5. Design of the Stage 1 source tree

Proposed layout (names indicative; the point is the boundaries):

```
stage1/
  main.prr        entry point, argv, driver pipeline
  lexer.prr       bytes -> tokens (all three surfaces)
  parser.prr      tokens -> AST
  ast.prr         AST / type / token definitions
  resolve.prr     name resolution, module graph
  check.prr       type checking + ownership/borrow checking
  codegen.prr     checked AST -> ELF executable bytes
  diag.prr        diagnostics, trilingual message table
  intern.prr      string interning
  containers.prr  vector / hash map / arena (subset library)
  runtime.prr     allocation, panic, I/O wrappers over the shim
  shim/           the §4.8 syscall shim (only non-.prr code)
```

Design rules:

- **S1.** Pipeline stages communicate through typed values (token
  stream, AST, checked AST), never through global mutable state,
  except a single explicitly-threaded compilation context struct.
- **S2.** The trilingual keyword/diagnostic tables are data tables in
  one place, generated or checked against the trilingual spec's
  table by test (§7 T1) — never scattered string literals.
- **S3.** No stage of the pipeline knows which surface language the
  input used, after lexing. Surface is a lexer + diagnostics concern
  only; semantics are surface-independent. (If this proves false,
  that is a P0 design finding: 1:1:1 has leaked.)
- **S4.** Errors are values (`Result`) up to the driver; panics are
  reserved for compiler bugs and bounds/overflow violations, and a
  panic message says which. User input must never reach a panic (F4).
- **S5.** Codegen output is a pure function of the checked AST and
  flags (F5): sorted iteration wherever a hash map is walked,
  no addresses or timestamps embedded.

## 6. The shim boundary (the only impurity)

- The shim provides exactly the §4.8 syscalls and process entry
  (`_start`-equivalent: stack/argv setup, then call Pirbaba `main`).
- The shim contains no language semantics: no allocation policy, no
  string logic, no error messages. If logic creeps into the shim,
  the bootstrap is lying about being written in Pirbaba.
- Shim size is reported at every milestone (lines + bytes). Growth
  of the shim after the §4 freeze requires §8 G7 procedure.
- Stage 0 may reuse the same shim; Stage 1 must not require a
  larger one than Stage 0 needed. If it does, the difference is
  named and justified, or removed.

## 7. Test plan

All tests are specified here; none exist yet. Tests run locally per
the project's standing rule for Pirbaba (local builds/tests, no CI
for this program), and results are reported with the exact command
and commit.

- **T1 — Trilingual parity.** For every keyword/builtin/diagnostic
  in the subset: the same program written in English, Bangla script,
  and Banglish compiles to byte-identical output, and the same
  invalid program produces the same diagnostic code/position in all
  three surfaces (message text differing only by language). Driven
  by the shared table (S2), not hand-written triples.
- **T2 — Golden compile tests.** A corpus of small valid programs
  covering each §4 feature; each is compiled by `pirbaba0` and by
  `pirbaba1`; outputs must be byte-identical, and running them must
  produce the recorded stdout/exit code.
- **T3 — Negative tests.** A corpus of invalid programs: type
  errors, borrow violations, use-after-move, non-exhaustive match,
  out-of-bounds constant index, unknown name, cyclic import,
  malformed UTF-8, truncated file, absurd nesting depth. Each must
  be rejected with a diagnostic, non-zero exit, no output file, no
  crash, no hang (per-test timeout).
- **T4 — Safety tests.** Programs that would be UB in C (buffer
  overrun, use-after-free, double-free, null deref, signed overflow,
  uninitialised read) must each be either a compile error or a
  defined panic — verified by running under a memory checker where
  applicable and asserting no invalid access is reported.
- **T5 — Fuzzing.** Random byte mutations of valid corpus files fed
  to both compilers; invariant: never crash/hang, exit code is
  0-with-output or non-zero-with-diagnostic. Minimum run before any
  acceptance claim: a stated number of cases and wall-clock budget,
  recorded with results. Fuzz-found crashes are P0.
- **T6 — Self-compilation.** §9 A1/A2, automated as a single command
  from a clean checkout.
- **T7 — Determinism.** Compile the Stage 1 source twice with each
  stage; hash outputs; all hashes within a stage equal, and
  `pirbaba1`-produced vs `pirbaba2`-produced outputs equal (A1).
- **T8 — Shim audit.** Grep-level checks: `unsafe` occurs only in
  enumerated files; every `unsafe` has its invariant comment (§4.8);
  shim exports exactly the §6 list.

## 8. Dogfooding rules

These rules are the point of Stage 1. Breaking one invalidates the
bootstrap claim even if the binary works.

- **G1 — Pirbaba only.** Stage 1 compiler logic is written in `.prr`
  files using only the §4 subset. No Python/C/Rust/Go helper
  generates, patches, or post-processes Stage 1 source or output.
  Build scripts may invoke the compiler, assembler, and linker;
  they may not contain compiler logic.
- **G2 — Freeze before writing.** The §4 subset and §6 shim list are
  frozen (versioned in this document's history) before Stage 1
  source writing begins in earnest. Writing Stage 1 against a moving
  subset produces a compiler for a language that never existed.
- **G3 — No private extensions.** Stage 1 source uses no feature,
  flag, or backdoor unavailable to an ordinary user program in the
  subset. If the compiler needs it, every user gets it, documented
  and trilingual — or the compiler does without.
- **G4 — Eat all three surfaces.** Stage 1 source is not written
  solely in English. At minimum, each module exists or is verified
  in all three surfaces via T1-style translation of the actual
  compiler source (keyword-surface translation must compile to
  identical output). The project's own compiler is the largest
  trilingual test case it will ever have; wasting it is prohibited.
  Which surface is the "authored" one is the user's choice; parity
  is not optional.
- **G5 — Pain is data.** Every place Stage 1 source is awkward,
  duplicated, or unsafe because the subset lacks something is logged
  in a dogfooding log (file, line, missing feature, workaround cost)
  at the time it is written — not reconstructed later. This log is
  the primary input to post-bootstrap language design. Workarounds
  that hide pain (code generation, copy-paste without a log entry)
  are prohibited.
- **G6 — No silent unsoundness.** If the borrow checker or any §4.6
  rule must be weakened to get Stage 1 to compile, work stops and
  the weakening is reported to the user with options. A bootstrap
  achieved by disabling the safety story proves the opposite of the
  charter.
- **G7 — Changing the subset.** Adding/removing a §4 feature after
  the freeze requires: the named Stage 1 use site, the Stage 0
  implementation cost, the trilingual surface cost, and a note in
  this document. Removals are preferred. Additions that exist only
  for benchmarks or demos are rejected.
- **G8 — Stage 0 honesty.** Stage 0 implements the subset as
  specified, not a superset that Stage 1 secretly depends on.
  T2's byte-identity check between `pirbaba0` and `pirbaba1`
  outputs is the enforcement mechanism; a divergence is a bug in
  one of them, investigated before proceeding, never papered over
  by adjusting the test.
- **G9 — No volume metrics.** Lines of `.prr`, number of modules,
  and number of agents/workers are not progress. Progress is gates
  in §9 turning green. Reports state gate status first.
- **G10 — Stop at bootstrap.** When §9 passes, work stops and the
  user is asked for direction (charter 6). Stage 1 success does not
  authorise a standard library, new targets, or the full language.

## 9. Acceptance gate (all must pass, on one named commit)

- **A1 — Fixed point.** `pirbaba0` compiles Stage 1 source →
  `pirbaba1`; `pirbaba1` compiles the same source → `pirbaba2`;
  `pirbaba1` and `pirbaba2` are byte-identical. (If a documented,
  unavoidable non-determinism exists, A1 fails until it is removed;
  "close enough" is not a fixed point.)
- **A2 — Behavioural identity.** `pirbaba1` and `pirbaba2` produce
  identical output (bytes, stdout, stderr modulo program name, exit
  code) on the full T2/T3 corpus.
- **A3 — Trilingual parity** (T1) passes, including on the Stage 1
  source itself (G4).
- **A4 — Safety**: T3, T4, T5 pass with zero crashes/hangs and zero
  invalid memory accesses.
- **A5 — Determinism** (T7) and **shim audit** (T8) pass; shim size
  and `unsafe` inventory are reported.
- **A6 — Clean-room rebuild.** From a clean checkout, one documented
  command sequence builds Stage 0 from assembly and reproduces A1,
  with no network and no prebuilt Pirbaba binary involved. The seed
  path is auditable end to end.
- **A7 — Dogfooding log** (G5) is complete and delivered with the
  gate report, including every workaround and over-strict borrow
  rejection encountered.
- **A8 — Benchmarks** (§10) are run and reported with methodology,
  whatever the numbers are. A8 requires honest numbers, not
  favourable ones; whether the numbers are *good enough* is the
  user's ruling, informed by §10 thresholds.

Failure of any gate = bootstrap not complete. Partial credit is
reported as exactly which gates pass, never rounded up.

## 10. C / Rust / Go comparison criteria

Comparisons are measurements with a stated method, or they are not
made. Machine, OS, compiler versions, flags, and source of every
benchmark are recorded with the results. Benchmarks run on the
user's machine class (Linux x86-64); numbers from other machines are
labelled as such and never mixed into the same geomean.

### 10.1 Fast as C (runtime performance)

- **Suite:** a fixed set of small, single-threaded, integer/pointer
  programs expressible in the §4 subset and in idiomatic C: e.g.
  lexer over a large input, hash-map insert/lookup, vector sort,
  recursive tree walk, string search, matrix multiply (integer),
  prime sieve, JSON-ish parser. The suite is frozen before first
  measurement; adding/removing benchmarks after seeing results
  requires disclosing that fact with the new numbers.
- **Baseline:** `gcc -O2` (version recorded), same algorithm, same
  input, output verified equal before timing. `-O3`/`-march=native`
  numbers may be reported additionally, never substituted silently.
- **Method:** warm-up runs discarded, ≥ 7 timed runs, median
  reported per benchmark; geomean of per-benchmark ratios
  (Pirbaba time / C time) is the headline number.
- **Threshold for the claim "fast as C":** geomean ratio ≤ 1.10 and
  no single benchmark > 1.50, on the frozen suite. Between 1.10 and
  1.50 geomean the honest wording is "within X× of C"; above that,
  no C-parity claim is made. Bounds-check/overflow-check mode used
  for Pirbaba numbers is stated; numbers with checks disabled are
  labelled unsafe-mode and never headline.
- **Compiler-as-benchmark:** time for `pirbaba1` to compile its own
  source is reported alongside (§10.3), but is not part of the C
  geomean (there is no same-source C equivalent).

### 10.2 Memory-safe as Rust (safety)

Safety is not a benchmark; it is a set of falsifiable properties:

- **Property list:** no null deref, no buffer overrun, no
  use-after-free/double-free, no uninitialised read, no data race
  (single-threaded subset: races are out of scope until threads
  exist, and that scoping is stated wherever the claim is made),
  defined overflow, exhaustive match — each enforced per §4.6
  outside `unsafe`.
- **Evidence:** T3/T4 corpus (each property has at least one
  must-reject or must-panic test), T5 fuzz run with memory checking,
  and the `unsafe` inventory (A5): count of `unsafe` blocks in
  Stage 1 source and in the runtime, each with its invariant.
  The claim is always scoped: "safe outside `unsafe`, for the §4
  subset, as evidenced by …" — never an unqualified "as safe as
  Rust" for a language that does not yet have Rust's surface.
- **Soundness bar:** one demonstrated safe-code memory-safety
  violation falsifies the claim until fixed and regression-tested.
  Known over-strictness (rejecting valid programs) does not falsify
  safety but is logged (G5/G6) as a usability debt vs Rust.
- **Comparison point:** where a T4 test has a direct Rust analogue,
  the Rust version's behaviour (compile error vs panic) is noted, so
  "as Rust" is checked against Rust's actual answers, not a slogan.

### 10.3 Compile fast as Go (compile time)

- **Measure:** wall-clock time to compile the Stage 1 source
  (lines/bytes recorded) from clean state to finished executable,
  median of ≥ 7 runs, for `pirbaba1`. Also compile-time on the T2
  corpus aggregated, to catch per-file overhead.
- **Baseline:** Go compiling a program of comparable size is not
  same-source comparable, so the honest comparisons are:
  (a) absolute throughput — Pirbaba source lines/second and
  bytes/second, reported plainly; (b) `go build` on a named,
  fixed Go program of similar line count, labelled as an
  order-of-magnitude reference, not a ratio claim; (c) `gcc -O2`
  and `rustc -O` on comparable-size C/Rust programs, same labelling.
- **Threshold for the claim "compile fast as Go":** self-compile
  throughput within 2× of the Go reference's lines/second on the
  same machine, and absolute self-compile time small enough for an
  edit-compile-run loop (target: single-digit seconds for the whole
  Stage 1 tree; the exact number is set when the tree size is known
  and recorded before measuring). Until both hold, wording is
  "compiles its own N-line source in T seconds", with no Go claim.
- **No cheating:** compile-time numbers include lexing through
  final executable bytes on disk. Excluding codegen/linking, caching
  across the timed runs, or timing a no-op incremental build is
  prohibited unless the number is labelled as exactly that.

### 10.4 Reporting format

Every benchmark report contains: commit hash, machine, OS/kernel,
`gcc`/`go`/`rustc` versions, flags, check-mode (§10.1), suite
version, per-benchmark medians, geomean, and the raw run data or a
path to it. A report missing any element is a draft, not evidence.

## 11. Risks and open questions (for the user's ruling, not assumed)

- **R1.** Borrow checker strictness vs Stage 1 writability: if the
  subset checker rejects too much real compiler code, options are a
  smarter checker (Stage 0 cost), more `unsafe` (safety-story cost),
  or restructuring Stage 1 source (time cost). G6 governs; the user
  rules.
- **R2.** Generics absence (§4.2) may make containers painful enough
  to distort Stage 1 design. The dogfooding log (G5) is the evidence;
  adding generics post-freeze follows G7.
- **R3.** Direct ELF emission vs emitting assembly for an external
  assembler: affects F5 determinism, §10.3 compile time, and shim
  size. Decided in the codegen slice; this document's gates apply
  either way.
- **R4.** Which surface authors Stage 1 source (G4), and whether
  mixed-surface files are legal (F1): user/trilingual-spec decisions.
- **R5.** Overflow/bounds check defaults in shipped builds trade
  §10.1 numbers against §10.2 strength. Default proposed: checks on;
  any change is a user ruling recorded with the benchmarks.

## 12. Honest state

As of this document: **none of §3–§10 is implemented.** There is no
Stage 0 seed, no Stage 1 source, no test corpus, and no benchmark
number. This file is the specification those artefacts will be
judged against. The next step after this spec is the user's
suggestion (charter 6), not automatic implementation.
