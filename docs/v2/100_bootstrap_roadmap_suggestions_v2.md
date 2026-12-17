# 100 — Bootstrap Roadmap & Post-Bootstrap Suggestions (v2)

> **Status: SPEC ONLY — UNIMPLEMENTED.** Nothing in this document exists yet:
> no lexer, parser, type checker, borrow checker, code generator, runtime,
> standard library, benchmark, or self-hosted compiler. Every number below is
> a *target to be measured*, not a result. No claim in the README/CHARTER
> ("fast as C, memory-safe as Rust, compile-time fast as Go") may be repeated
> as fact until the corresponding gate in §7 passes on recorded evidence.
>
> **Scope law (CHARTER §6):** roadmap ends at bootstrap. At bootstrap-done,
> work **stops** and the user is asked to choose from §10. §10 is a suggestion
> list only — it authorizes no design, code, or scheduling beyond bootstrap.

---

## 1. Goal and definition of "bootstrap done"

**Goal:** a single `pirbaba` binary that compiles Pirbaba (`.prr`) source to a
native x86-64 Linux executable, where the compiler itself is written in
Pirbaba and compiles itself to a fixed point.

Bootstrap is done **iff all** of the following hold simultaneously
(full checklist in §8):

1. **Seed:** a hand-written x86-64 assembly seed compiler (stage 0) compiles
   the bootstrap language subset (§3) to working native executables.
2. **Self-host:** the Pirbaba compiler, written in that subset (stage 1
   source), is compiled by the seed; the resulting compiler compiles its own
   source again (stage 2), and stage 2 and stage 3 outputs are
   **byte-identical** (deterministic fixed point).
3. **Trilingual 1:1:1** for everything in the subset: every keyword, type,
   builtin, and diagnostic exists in English, Bangla script, and Banglish,
   proven by equivalence tests (§6.3), not by inspection.
4. **Safety subset enforced:** ownership/move, borrow exclusivity, no null,
   bounds checks, defined overflow — rejected/accepted per §7.2 test corpus.
5. **Measured, not claimed:** C/Rust/Go comparison report (§7) published with
   raw numbers, machine, versions, and methodology — whatever the numbers say.
6. **Stop and ask:** a bootstrap report is delivered and §10 is put to the
   user. No post-bootstrap item starts without the user's explicit choice.

Anything not required for 1–6 is out of scope, however attractive.

## 2. Non-goals (explicitly deferred to §10, not silently dropped)

- No standard library beyond the bootstrap runtime (§3.4).
- No generics, traits/interfaces, macros, closures-as-values, async, threads,
  reflection, FFI, package manager, LSP, formatter, debugger, REPL.
- No targets other than x86-64 Linux; no cross-compilation; no Windows/macOS.
- No optimizer beyond what §7.1's bootstrap threshold requires (see §5.6).
- No incremental compilation, no separate compilation beyond whole-program
  (single translation unit plus `include`-style file concatenation if needed
  to write the compiler — decision at Gate G1, §4).
- No volume metrics: module/line/agent counts are never reported as progress.
  Progress = gates passed (§4), with evidence.

## 3. Bootstrap language subset (frozen at Gate G1)

The subset is the *smallest* language in which the compiler itself can be
written comfortably. It is frozen before implementation; additions during
bootstrap require showing the compiler cannot be written without them.

### 3.1 Types
- `i64`, `u64`, `bool`, `char` (Unicode scalar), byte `u8`.
- Fixed arrays `[T; N]`, slices `&[T]` / `&mut [T]`, string as `&[u8]`-backed
  UTF-8 slice type (owned `String`-equivalent only if compiler needs it).
- Structs (named fields), enums with payloads (needed for AST/tokens),
  `Option<T>`-equivalent for the subset's concrete instantiations if generics
  are excluded — decide at G1: monomorphic `OptionI64`-style vs. a minimal
  generic `Option<T>`/`Result<T,E>` special case. Record the decision; do not
  drift into general generics.
- References `&T`, `&mut T`; raw pointers only inside `unsafe`.
- No floating point unless the compiler needs it (it should not): defer.

### 3.2 Expressions / statements
- `let` (immutable default), `let mut`, assignment, `if/else`, `while`,
  `for` over ranges and slices, `match` on enums/ints/bools, `return`,
  `break`/`continue`, function calls, method-free free functions.
- Integer arithmetic with **defined** overflow (trap in debug-equivalent
  mode; wrapping only via explicit builtin), comparisons, short-circuit
  `&&`/`||`, bitwise ops, shifts.
- Struct/enum construction, field access, indexing (bounds-checked),
  slicing, casts between integer types (explicit, checked or documented
  truncation — decide at G1).

### 3.3 Safety rules in subset
- Move semantics for non-`Copy` types (structs/enums containing owned data);
  `Copy` for scalars and all-`Copy` aggregates.
- Borrow rules: many `&` XOR one `&mut`; borrows cannot outlive owner
  (lexical lifetimes only in bootstrap — no lifetime parameters in source).
- No null: absence is `Option`. No uninitialized reads. No use-after-move.
- `unsafe` blocks: explicit, each with a written safety justification
  comment; inventory counted and reported (§7.2). Raw pointer deref, FFI-free
  syscall wrappers, and allocator internals are the expected inhabitants.
- Deterministic destruction: owned heap values freed at scope exit
  (RAII-style), no GC.

### 3.4 Bootstrap runtime (not a stdlib)
Only what compiler + tests need: process exit, argv, file read/write,
stdout/stderr write, heap alloc/free (one simple allocator), panic/abort
with message + source location, integer-to-string and string compare/search
helpers if not expressible in-language. Everything else is §10.

### 3.5 Trilingual surface
- One canonical token/keyword ID space; three lexeme tables
  (English / Bangla script / Banglish) mapping to identical IDs. The parser
  never sees which language a keyword came from.
- Mixed-language source is legal (a file may use Bangla `যদি` and English
  `if`); equivalence, not purity, is the rule.
- Diagnostics: every error code has three message templates with identical
  placeholders; `--lang=en|bn|banglish` selects output language; default
  follows source-majority or env — decide at G1, test all three.
- Identifiers: Unicode XID (Bangla identifiers legal); keywords reserved in
  all three languages simultaneously (a Banglish keyword cannot be an
  identifier in an English file — prevents 1:1:1 drift).
- Numerals: ASCII digits in bootstrap; Bangla digits are a §10 suggestion,
  decided by user, not smuggled in.
- Source encoding: UTF-8 only; invalid UTF-8 is a diagnostic, never UB.

## 4. Roadmap: phases and gates

Sequential. A phase starts only when the previous gate's evidence exists.
Each gate produces artifacts (test output, report) committed with the code.

| Phase | Work | Exit gate (evidence required) |
|---|---|---|
| **P0 Freeze** | This roadmap + subset spec (§3), grammar, diagnostic catalog skeleton, benchmark plan (§7) reviewed. | **G0:** user approves subset + thresholds in §7. No code before G0. |
| **P1 Seed skeleton** | Assembly seed: argv, file read, lexer emitting token dump; trilingual lexeme tables. | **G1:** lexer golden tests pass in all 3 languages; mixed-language file tokenizes identically to each pure version. Subset freeze decisions (§3) recorded. |
| **P2 Seed front-end** | Recursive-descent parser → AST; name resolution; type checker for §3.1–3.2. | **G2:** parse/type golden tests + negative tests (each diagnostic × 3 languages); fuzz: 10⁶ random/mutated inputs, zero crashes/hangs (clean diagnostic or success). |
| **P3 Seed back-end** | x86-64 codegen (System V), ELF emission or asm+`as`/`ld` — decide at G1 and record why; runtime §3.4; bounds/overflow traps. | **G3:** end-to-end corpus (≥50 programs: arithmetic, control flow, structs, enums, slices, file I/O) produces expected stdout/exit codes; each program in 3 language variants, identical behavior. |
| **P4 Safety** | Ownership/move + borrow checker (lexical), `unsafe` gating. | **G4:** §7.2 accept/reject corpus passes 100%; unsafe inventory listed; no safe program in corpus segfaults under fuzz-generated valid programs. |
| **P5 Compiler in Pirbaba** | Rewrite compiler (lexer→codegen) in the subset; seed compiles it (stage 1). Feature requests against subset only via §3 freeze rule. | **G5:** stage-1 compiler passes the same G2–G4 corpora as the seed. Seed/compiler behavioral diff = 0 on corpus. |
| **P6 Fixed point** | Stage 1 compiles compiler source → stage 2; stage 2 → stage 3. Determinism work (sorted maps, no timestamps/paths in output). | **G6:** `sha256(stage2) == sha256(stage3)`; stage 2 passes full corpus; self-compile time recorded (§7.3). |
| **P7 Measure & report** | C/Rust/Go benchmark + safety comparison (§7); bootstrap report; §10 presented to user. | **G7 = bootstrap done (§8). STOP. Ask user.** |

Dependency notes: P4 may overlap P3 only if borrow checking is designed
against the AST from P2 (it is); P5 is the long pole — the subset (§3) exists
to make P5 possible, and P5 pain is the signal the subset was wrong, to be
fixed by recorded amendment, not by quietly growing the language.

## 5. Design decisions to record at G0/G1 (not pre-decided here)

1. **Codegen route:** direct ELF emission vs. emitting assembly for GNU
   `as`/`ld`. ELF = single-binary purity, more seed code; asm route = faster
   to bootstrap, external tool dependency at compile time. Either is
   acceptable for bootstrap; the choice and its cost must be written down.
2. **Calling convention / ABI:** System V AMD64, documented register/stack
   layout for structs/enums/slices (fat pointers), so seed and self-hosted
   compiler agree byte-for-byte where it matters.
3. **Memory layout:** enum tag+payload, slice ptr+len, string repr, alignment.
4. **Allocator:** bump vs. free-list; must support compiler workloads without
   leak-by-design (leaks in a batch compiler are tolerable only if measured
   and declared).
5. **Error strategy:** first-error-stop vs. recovery with multiple
   diagnostics. Bootstrap default: first error, precise span, trilingual.
6. **Optimization level:** bootstrap codegen does register allocation +
   peephole only if §7.1 threshold needs it; SSA/optimizing IR is §10.
   Correctness and determinism outrank speed until G6.

## 6. Test plan (applies at every gate)

### 6.1 Kinds
- **Golden tests:** source → expected tokens/AST/diagnostic/stdout/exit code.
- **Negative tests:** every diagnostic code triggered deliberately; message
  asserted in all three languages (placeholders filled identically).
- **Differential tests:** where semantics overlap, same algorithm in C and
  Rust (and Go for compile-time only) must agree on outputs.
- **Fuzz:** lexer/parser mutation fuzzing (crash/hang = failure); generated
  valid-program fuzzing for codegen/safety (segfault in safe code = failure).
- **Determinism:** same input → byte-identical output across runs/machines
  of same target; enforced at G6, spot-checked from G3.
- **Regression:** every bug fixed leaves a test; tests are never weakened,
  skipped, or deleted to reach green.

### 6.2 Corpus minimums (bootstrap, not aspirational)
≥50 end-to-end programs, ≥100 negative cases, ≥30 safety accept/reject pairs
(§7.2), 3-language variants of every end-to-end program. The compiler's own
source is the largest test case from P5 onward.

### 6.3 Trilingual equivalence proof
For each corpus program: English, Bangla, Banglish variants must produce
identical token-ID streams (modulo spans), identical diagnostics (modulo
language), identical stdout/exit, and — from G3 — identical generated code
modulo embedded source-path strings. A keyword/builtin/diagnostic present in
one language and missing in another fails CI-equivalent checks by
construction: tables are generated/validated from one canonical list.

## 7. C / Rust / Go criteria (measured every step, claimed only at gates)

Methodology for all three: same machine, recorded CPU/RAM/OS, tool versions
pinned in report, ≥7 runs, median reported, warmup discarded, raw data kept.
Comparisons are indicative, not identity: languages differ, so equivalent
algorithms and I/O are used and differences are stated, not hidden.

### 7.1 "Fast as C" — runtime performance
- **Suite:** fib (recursive+iterative), sieve, matrix multiply (i64),
  string search/count, hash-table insert/lookup, sort, file read+checksum,
  and compiler self-compile as the macro benchmark.
- **Reference:** `gcc -O2` (primary, per CHARTER) and `gcc -O3` (reported).
- **Bootstrap gate (G7):** geomean runtime ≤ **1.5×** gcc -O2, no single
  benchmark > 2.5×, correctness identical. This is a *bootstrap* bar.
- **Claim gate:** "fast as C" may be stated as fact only at geomean ≤ **1.10×**
  with no benchmark > 1.5×. Until then wording is "X× gcc -O2 on suite S",
  with X printed. Reaching the claim gate is §10 work (optimizer), user-chosen.

### 7.2 "Memory-safe as Rust" — safety
- **Accept/reject corpus:** paired programs — use-after-move, double-free
  attempt, `&mut` aliasing, borrow-outlives-owner, null deref (inexpressible:
  `Option` misuse instead), OOB index (compile-time where constant, trap
  otherwise), uninitialized read, integer overflow (defined trap/wrap),
  data-race attempt (inexpressible in bootstrap: no threads — stated, not
  claimed as proven).
- **Reference:** equivalent Rust programs; `rustc` accept/reject verdicts
  recorded beside Pirbaba's. Divergences listed with reasons (lexical
  lifetimes will reject some programs Rust accepts — expected, documented).
- **Bootstrap gate (G4/G7):** 100% corpus verdicts as specified; zero
  segfaults from safe code under fuzz; every `unsafe` block inventoried with
  justification; unsafe line count reported.
- **Honesty bound:** this proves safety *for the subset and corpus*, not a
  formal proof. "As safe as Rust" as an unqualified claim requires §10 work
  (formal spec/model) and user approval to pursue it.

### 7.3 "Compile fast as Go" — compile time
- **Measure:** cold compile of (a) each §7.1 benchmark, (b) the compiler
  itself (stage 2 self-compile, LOC recorded), vs. `go build` of equivalent-
  size Go programs and `gcc -O2`/`rustc -O` for context. Wall time + peak RSS.
- **Bootstrap gate (G7):** self-compile ≤ **2×** Go's time for comparable LOC,
  and absolute self-compile time printed (target: seconds, not minutes).
- **Claim gate:** "as fast as Go" only at ≤ **1.25×** geomean across suite.
  Incremental compilation is §10; bootstrap is whole-program and says so.

### 7.4 Reporting rule
Every gate report contains the three numbers (C ratio, safety corpus result,
Go ratio) or the explicit words "not yet measurable — phase Px". A missing
number is reported as missing, never replaced by an estimate or adjective.

## 8. Bootstrap acceptance checklist (all boxes, or not done)

- [ ] G0–G7 evidence committed; subset freeze + amendments recorded.
- [ ] Stage 2 == stage 3 byte-identical; stage 2 passes full corpus.
- [ ] Trilingual equivalence (§6.3) green over entire corpus.
- [ ] Safety corpus 100%; unsafe inventory published; fuzz clean.
- [ ] Benchmark report (§7) published with raw data and methodology.
- [ ] Single `pirbaba` binary; seed retained in-repo as bootstrap ancestor,
      clearly marked not-the-product.
- [ ] README claims rewritten to match measured numbers exactly.
- [ ] **Work stops.** §10 presented; user chooses what, if anything, is next.

## 9. Risks and mitigations

| Risk | Mitigation |
|---|---|
| Subset too small → P5 compiler unwritable; too big → bootstrap never ends | Freeze at G1; amendment only with "compiler cannot be written without X" evidence; §10 absorbs everything else |
| Borrow checker complexity stalls P4 | Lexical lifetimes only; reject-more-than-Rust is acceptable and documented (§7.2) |
| Assembly seed becomes unmaintainable before P5 | Seed implements subset only, no cleverness; it is disposable by design once G5 passes |
| Trilingual drift (one language lags) | Single canonical ID list; equivalence tests (§6.3) fail the gate on any gap |
| Determinism failure at G6 (hash order, timestamps) | Deterministic-by-construction rules from P3: sorted iteration, no embedded time/paths |
| Perf/safety/compile-time targets missed | Report honestly (§7.4); user decides via §10 whether optimizer/safety work is next — targets are not quietly lowered |
| Volume mistaken for progress (past failure mode) | Only gates count (§2); reports lead with gate + evidence, never line/agent counts |

## 10. Suggestions for AFTER bootstrap — ASK THE USER (no work authorized)

Presented at G7 as a ballot. Each item: what / why / rough cost / risk.
**None starts, and none is designed in detail, before the user picks.**
Order below is grouping, not priority — priority is the user's ruling.

### A. Language growth
1. **Generics + traits** — removes monomorphic duplication; high design cost,
   interacts with borrow checker. *Decision: full generics vs. minimal.*
2. **Floating point, more int widths, `char`/Unicode string API** — needed
   for general programs; moderate cost.
3. **Closures, iterators, pattern-match guards, exhaustiveness polish.**
4. **Bangla digits & localized number formatting** — trilingual completeness
   question only the user can settle.
5. **Modules/packages + separate compilation** — prerequisite for large
   programs and compile-time scaling.

### B. Safety & correctness depth
6. **Non-lexical lifetimes / lifetime parameters** — accept more valid
   programs, closer to Rust; significant checker work.
7. **Formal semantics / safety model** — the only route to an unqualified
   "as safe as Rust" claim (§7.2 honesty bound).
8. **Threads + `Send`/`Sync`-equivalent** — data-race freedom becomes a real,
   testable claim instead of inexpressibility.

### C. Performance
9. **Optimizing IR (SSA) + register allocator upgrade** — route from the
   1.5× bootstrap bar to the 1.10× claim gate (§7.1).
10. **Incremental compilation + caching** — route to Go claim gate (§7.3).
11. **Profile-guided / cross-module optimization.**

### D. Ecosystem & tooling
12. **Standard library** (collections, I/O, OS, net) — scope must be
    user-bounded first; stdlib breadth without a gate is the known trap.
13. **Formatter, LSP, package manager, test runner, doc generator** —
    each trilingual from day one or not at all.
14. **C FFI** — interoperability; unsafe-boundary design needed.
15. **More targets:** ARM64, Windows, macOS, WASM — in user-chosen order.

### E. Learning & community
16. **Bangla/Banglish/English learning section** — simple enough for a
    10-year-old, parity across the three, updated per release (user's
    standing preference; confirm scope at ballot).
17. **Playground / examples gallery** in all three languages.

### Ballot questions for the user at G7
1. Which single item (or ordered pair) is next — and which are explicitly
   *not* wanted?
2. Is the next goal the C claim gate (optimizer), the Rust claim depth
   (lifetimes/formal), the Go claim gate (incremental), or usability
   (stdlib/tooling/learning)?
3. Any subset decisions from bootstrap to reverse before building on them?

---

*End of roadmap. Bootstrap only. Then ask.*
