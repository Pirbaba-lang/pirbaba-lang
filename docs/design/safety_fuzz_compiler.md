# 87 — Safety: Compiler Fuzz Gate, Crash/Hang/ICE Invariants, Corpus Minimization (v2)

> Status: **SPEC / DESIGN / TEST PLAN ONLY — UNIMPLEMENTED.**
> No fuzzer, harness, corpus, minimizer, CI/local gate, or compiler code exists
> for this slice in this repo as of writing. Nothing below is a claim that
> Pirbaba currently survives fuzzing, is memory-safe, or matches C/Rust/Go.
> Every threshold is a *target to be measured*, not a result.
> Charter context (`CHARTER.md`): trilingual 1:1:1 (English = Bangla script =
> Banglish), fast as C, memory-safe as Rust, compile-fast as Go,
> assembly-written bootstrap seed, self-hosting endgame, accurate over volume.

## 1. Purpose and non-goals

### 1.1 Purpose

Define the gate that must pass before any Pirbaba compiler build is called
"safe to run on untrusted / arbitrary `.prr` source":

1. The compiler never **crashes** (segfault, abort, stack overflow, OOM-kill
   caused by unbounded allocation) on any input bytes.
2. The compiler never **hangs** (non-termination, exponential blowup without a
   diagnostic) on any input bytes.
3. The compiler never emits an **ICE** (Internal Compiler Error — a panic /
   assertion / `unreachable` presented to the user, or a malformed diagnostic)
   instead of either (a) a correct program or (b) a clean, trilingual user
   diagnostic with a source span.
4. Every failure found by fuzzing is **minimized, deduplicated, classified,
   and permanently regressed** — not just fixed and forgotten.
5. The same invariants hold in all three surface languages: fuzzing English
   syntax must not find a crash that Bangla/Banglish spelling hides, and vice
   versa.

This is a *compiler robustness* gate. It is necessary for, but not sufficient
for, the charter's memory-safety claim: a compiler that does not crash can
still miscompile a safe program into unsafe code. Miscompilation / soundness
fuzzing (differential execution) is §10.4, explicitly a later slice.

### 1.2 Non-goals (this slice)

- Proving memory safety, type soundness, or borrow-checker correctness.
- Fuzzing the runtime / stdlib APIs with valid programs (separate slice).
- Performance fuzzing beyond hang/blowup detection (§5.2).
- Coverage-guided fuzzing infrastructure choice as a final decision (§4.3
  proposes, does not lock).
- Any claim about C/Rust/Go parity. §9 defines how parity would be *measured*.

## 2. Definitions

| Term | Definition for this gate |
|---|---|
| **Input** | Arbitrary byte sequence presented as a `.prr` file (not necessarily valid UTF-8, not necessarily NUL-free, any length up to the stated cap). |
| **Crash** | Process terminated by signal (SIGSEGV/SIGABRT/SIGBUS/SIGFPE/SIGILL), or exit code outside the allowed set (§3.1), or sanitizer report (ASan/UBSan/MSan/TSan) in an instrumented build. |
| **Hang** | No exit within the per-input wall-clock budget (§5.2) **or** memory exceeding the per-input cap, without a clean resource-limit diagnostic. |
| **ICE** | Any output containing an internal-error marker (panic message, backtrace, assertion text, `unreachable`, "internal compiler error", file:line of compiler source) **or** a diagnostic with no span / invalid span / untranslated placeholder, on any input. |
| **Clean reject** | Non-zero exit from the allowed set, ≥1 well-formed diagnostic (§3.3), no ICE marker, within budget. This is a *pass* for invalid input. |
| **Clean accept** | Exit 0, artifact (or `--check` success) produced, no ICE marker, within budget. Pass for valid input; for fuzzed input it additionally triggers §10.4 spot checks when enabled. |
| **Corpus** | The set of seed + discovered inputs retained because they increase coverage or represent a distinct failure class. |
| **Minimized case** | Smallest (or near-smallest, §7) input that still reproduces the *same* failure class + signature. |
| **Signature** | Dedup key: (failure class, top compiler frames / diagnostic code, phase). §7.3. |

## 3. Invariants (the gate)

These are invariants, not aspirations. A single violation on any corpus or
fuzz input fails the gate. There is no "mostly crash-free".

### 3.1 Exit-code contract

```
0        clean accept
1        clean reject (user diagnostic emitted)
2        usage / CLI error (bad flags, unreadable file) — never for source content
124      reserved for the harness timeout wrapper; compiler itself must
         self-limit and emit a diagnostic before this is ever reached (§5.2)
other    FAIL (crash/ICE class), including 101-style panic codes,
         134 (abort), 139 (segv) if surfaced via shell
signal   FAIL, always
```

- Source *content* must never cause exit 2 or any code other than 0/1.
- The compiler must not call `abort`/`exit` from deep phases on user input;
  errors propagate to a single diagnostic sink. (Bootstrap asm seed: same
  contract — a trap/`ud2` on user input is a crash, not a diagnostic.)

### 3.2 Crash invariants

- **C1.** No signal termination on any input ≤ size cap (§5.1).
- **C2.** No sanitizer report in instrumented builds (ASan+UBSan minimum;
  MSan/TSan where the implementation language supports them). A sanitizer
  report is a crash even if the process exits 0/1.
- **C3.** No stack overflow from deeply nested input (parens, blocks, types,
  expressions, generics, macros if any). Parser/checker recursion must be
  either iterative, depth-limited with a clean diagnostic
  (`E_DEPTH_LIMIT`, trilingual), or run on an explicitly sized stack with a
  guard. "Increase the stack" alone is not a fix.
- **C4.** No unbounded allocation: every allocation driven by an input-derived
  count/length is checked against a cap before allocating; overflow of
  `count * size` arithmetic is checked, never wraps. Failure = clean
  `E_RESOURCE_LIMIT` diagnostic, not OOM.
- **C5.** Invalid UTF-8, embedded NUL, lone surrogates (in escapes), BOM in
  odd positions, CRLF/CR-only, and zero-length input are all clean rejects
  (or clean accepts where the spec says so) — never crashes. Bangla script
  input makes UTF-8 handling load-bearing, not an edge case: multi-byte
  sequences, combining marks, ZWJ/ZWNJ, and bidi controls must not split a
  codepoint in span arithmetic.
- **C6.** File-system hostility is out of scope for content fuzzing but in
  scope for the harness: unreadable file, directory as input, FIFO, and
  symlink loops produce exit 2, not a hang/crash.

### 3.3 ICE / diagnostic invariants

- **I1.** No ICE marker (§2) on any input, ever. If the compiler genuinely
  cannot proceed, it emits `E_INTERNAL` **as a bug report request** — and
  that still *fails this gate* and is filed as a bug. `E_INTERNAL` is a
  containment device, not a pass.
- **I2.** Every diagnostic has: stable code (`E####`/`W####`), severity,
  primary span (byte range within the input, on codepoint boundaries,
  start ≤ end ≤ len), and a message rendered in the selected language with
  **no unsubstituted placeholders** (`{}`, `%s`, `{name}` left literal).
- **I3.** Trilingual parity: the same input rendered in English, Bangla
  script, and Banglish yields the same code, same span, same exit code.
  A diagnostic existing in only one language is an ICE-class failure
  (charter 1:1:1, no subset). Fuzz harness runs each failure in all three.
- **I4.** Diagnostics are bounded: a pathological input must not emit
  unbounded output (cap: e.g. first 100 diagnostics + `E_TOO_MANY_ERRORS`
  summary; exact cap to be fixed in the diagnostics slice and referenced
  here, not invented twice). Unbounded stderr is a hang-adjacent DoS.
- **I5.** No diagnostic leaks host paths, environment, or uninitialized /
  out-of-bounds source text. Quoted source lines are clipped to the actual
  input bytes.
- **I6.** Warnings never change exit code from 0 unless `-Werror`-equivalent
  is explicitly passed; fuzz runs use default flags unless stated.

### 3.4 Hang / resource invariants

- **H1.** Per-input wall clock ≤ budget (§5.2) on the reference machine, or a
  clean `E_RESOURCE_LIMIT` / `E_COMPLEXITY_LIMIT` diagnostic before it.
- **H2.** Per-input peak RSS ≤ cap (§5.2) or the same clean diagnostic.
- **H3.** No phase is exponential in input size without a guard: name
  resolution, trait/overload search, type inference, borrow checking, and
  constant evaluation each need a stated complexity bound or an iteration
  fuel. Fuel exhaustion = diagnostic naming the phase, not a hang.
- **H4.** Constant evaluation / comptime (if/when it exists) is fuel- and
  memory-limited and cannot perform I/O or non-terminating loops during
  compilation. A `while true {}` at comptime is a clean reject.
- **H5.** The compiler does not wait on stdin, network, or a lock held by a
  previous run when compiling a file. (Harness runs with stdin closed and
  no network to prove it.)

### 3.5 Determinism invariants

- **D1.** Same input + same flags ⇒ same exit code, same diagnostic codes
  and spans, byte-identical artifact (modulo explicitly documented
  nondeterminism such as embedded timestamps, which should not exist).
  Hash-map iteration order must not leak into diagnostics or codegen.
- **D2.** Failure reproduction is deterministic: a minimized case fails
  10/10 runs. Flaky = treat as hang/race class, investigate, do not
  quarantine silently.

## 4. Fuzzing design

### 4.1 Targets (in priority order)

Each target is a separate harness entry point so a lexer crash is not masked
by a parser reject, etc. Until the compiler is modular enough, target 1 alone
is the gate; the rest are added as phases land. Honest state: **none exist**.

1. **Whole-compiler CLI** — bytes → `pirbaba check` (and later `build`).
   Black-box, language-agnostic, catches everything including CLI handling.
2. **Lexer** — bytes → token stream or diagnostic. Property: tokens +
   trivia reconstruct input bytes exactly (round-trip), spans monotonic.
3. **Parser** — token stream / bytes → AST or diagnostic. Property: pretty-
   printed AST re-parses to an equal AST (for accepted inputs).
4. **Checker** (types + borrow) — AST → typed AST or diagnostic. Needs
   structure-aware generation (§4.4), random bytes rarely pass the parser.
5. **Codegen** — typed AST → object/asm. Property: emitted code assembles /
   links; never emits invalid encoding for accepted input.
6. **Formatter / diagnostic renderer** — arbitrary spans + codes → text in
   3 languages. Property: I2/I3, no panic on out-of-range span (renderer
   must clamp, since it is the last line of defence).

### 4.2 Input classes

Fuzzing only random bytes finds lexer bugs and stops. The corpus must mix:

- **Raw bytes** — invalid UTF-8, NULs, control chars, huge tokens.
- **Valid-UTF-8 soup** — random codepoints incl. Bangla block, combining
  marks, ZWJ/ZWNJ, RTL marks, emoji, unassigned planes.
- **Mutated seeds** — valid `.prr` programs (all 3 languages) with byte /
  token / AST mutations: truncation at every prefix length, duplicated
  blocks, swapped keywords across languages, digit/operator perturbation.
- **Structure-aware generated programs** — grammar-based generation of
  near-valid programs to reach checker/codegen (types, ownership moves,
  borrows, generics, pattern matching).
- **Adversarial shapes** — deep nesting (10^2…10^6), very long lines, very
  many declarations, huge integer/float literals, deeply chained operators,
  cyclic imports/modules, self-referential types, exponential trait/impl
  search bait, comptime loops.
- **Trilingual equivalence triples** — same program in English / Bangla /
  Banglish; all three must agree on accept/reject + diagnostic code (§3.3 I3).
  A mutation applied to one member is applied to all three.

### 4.3 Engine choice (proposed, not decided)

Criteria, in order: works with an assembly bootstrap and a future
self-hosted compiler; coverage feedback if obtainable; deterministic replay
from a seed; corpus minimization built in or scriptable; runs locally
(Pirbaba builds/tests locally per standing order — no CI assumption here).

Candidates to evaluate when implementation starts: libFuzzer / AFL++ (if a
C-ABI harness shim exists), `cargo-fuzz` (only if a Rust prototype phase
exists — not assumed), Honggfuzz, or a small custom mutational harness in
the bootstrap language. **Decision is deferred**; this spec fixes the
invariants and corpus format so the engine can be swapped. Whatever is
chosen, the harness must support: seed replay, per-input timeout + RSS cap,
sanitizer builds, and corpus export in the §6 format.

### 4.4 Structure-aware generation

- Grammar-based generator seeded and deterministic; generates programs that
  are syntactically valid by construction, then optionally injects one
  semantic error (type mismatch, use-after-move, borrow conflict, …) to
  exercise diagnostic paths.
- Generator itself is tested: generated-valid programs must be accepted
  (or the generator/spec disagreement is filed — never silently dropped).
- Ownership/borrow-specific shapes: move-then-use, borrow across mutation,
  lifetimes escaping scope, aliased mutable borrows, drop-order bait.
  These target the Rust-parity claim directly (§9).

### 4.5 Campaign shape

| Tier | When | Budget (target) | Gate? |
|---|---|---|---|
| Smoke | Every local build/test run | Corpus replay only (§6), seconds | **Yes — must be green** |
| Short fuzz | Before any push | ≥ 5 min or ≥ 100k execs per target, whichever first | **Yes** |
| Long fuzz | Nightly / pre-release, on user's PC | ≥ 1 h per target, coverage recorded | Pre-release yes; nightly advisory-but-filed |
| Release soak | Before any tagged release | ≥ 24 h cumulative, all targets, sanitizer build | **Yes** |

Budgets are targets to calibrate once a compiler exists and exec/sec is
measured; a budget that is never actually run must be reported as not run,
not rounded up. Coverage (line/branch of compiler source, or edge coverage
from the engine) is recorded per campaign; a campaign with flat coverage
and no new corpus entries is evidence to improve the generator, not
evidence of safety.

## 5. Resource budgets

### 5.1 Input caps (compiler-enforced, clean diagnostic beyond)

Proposed starting caps — to be ratified against real programs, then fixed
in one place and referenced everywhere:

- Single file: 16 MiB. Single token / string literal: 1 MiB.
- Nesting depth (parser + type + expression): 512 (diagnostic beyond).
- Diagnostics per compilation: 100 + summary (I4).
- Total input across imports: 64 MiB; import depth: 64; import cycles:
  diagnostic, not recursion.

Caps must be *generous for real code and fatal only to pathology*. If a
legitimate program hits a cap, that is a spec bug to raise deliberately,
with a corpus entry proving the need — not a silent raise.

### 5.2 Per-input execution budgets (harness-enforced)

Reference machine: user's PC class (Ryzen 5 PRO 5650G, ~6.7 GiB usable RAM)
— budgets must be honest on that hardware, not a server.

- Wall clock: **2 s** per input ≤ 64 KiB; scaled cap for larger inputs
  stated in harness config, never unbounded. Timeout ⇒ hang class.
- Peak RSS: **512 MiB** per input (harness `ulimit`/cgroup equivalent).
  Exceed ⇒ hang/resource class, even if it would eventually finish.
- Output (stdout+stderr): **1 MiB** cap; exceed ⇒ I4 failure.
- Child processes / file writes during `check`: none expected; harness
  runs in a sandbox dir and fails on writes outside it.

The compiler's own internal limits (§5.1, H3 fuel) must trip *before*
harness budgets on pathological input, so users get a diagnostic instead
of a killed process. Harness budgets are the backstop that proves it.

## 6. Corpus management

### 6.1 Layout (proposed)

```
tests/fuzz/
  corpus/            # retained inputs, one file per entry, content-hash named
    <sha256>.prr
    <sha256>.meta    # origin, target, language, expected class, signature
  seeds/             # hand-written valid programs, all 3 languages
  regressions/       # minimized failures, NEVER deleted (see 6.3)
    <issue-or-date>-<slug>.prr
    <issue-or-date>-<slug>.expected   # exit class + diagnostic code
  generator/         # structure-aware generator + its seeds
  harness/           # runner, budgets, classification (no compiler code)
```

Honest state: this tree does not exist yet. Creating empty directories
does not count as implementing this slice.

### 6.2 Admission and pruning

- Admit an input to `corpus/` only if it increases coverage, reaches a new
  phase/diagnostic code, or is a distinct failure signature. Random
  duplicates are discarded.
- Periodic corpus minimization (§7.4): remove entries whose coverage is a
  strict subset of others. Pruning never touches `regressions/`.
- Corpus is versioned with the repo; entries are small (post-minimization)
  so the repo does not bloat. Large raw finds live only until minimized.
- Every corpus entry replays in the smoke tier (§4.5). A corpus that is
  not replayed on every build is an archive, not a gate.

### 6.3 Regression rule (non-negotiable)

Every crash/hang/ICE ever found — by fuzzing, by a user, by accident —
becomes a minimized `regressions/` entry **before or with** the fix, and
stays forever. Deleting or weakening a regression entry to go green is
forbidden (same law as not weakening tests). If behaviour legitimately
changes (e.g. formerly-rejected input now accepted), the `.expected` file
is updated in the same commit with the reason stated.

## 7. Minimization

### 7.1 Goal

Smallest input that reproduces the **same signature** (§7.3), ideally
< 20 lines and human-readable enough to paste into an issue. A 4 MiB blob
that crashes is a finding; a 6-line program that crashes is a fixable bug.

### 7.2 Algorithm (proposed pipeline)

1. **Verify** original reproduces 10/10 (D2). If not, classify flaky first.
2. **Byte/token delta debugging (ddmin-style):** try removing chunks
   (halving granularity), keep removal only if signature is preserved.
3. **Structure-aware reduction:** remove declarations, statements, simplify
   expressions/types to literals, shorten identifiers/strings/numbers,
   reduce nesting — each step signature-checked. Prefer AST-level passes
   when the input parses; fall back to token/byte passes when it does not.
4. **Language reduction:** if the failure reproduces in one surface
   language, also produce the other two spellings (§3.3 I3 check) — but the
   minimized entry keeps the original language; translations are siblings.
5. **Final polish:** strip comments/blank lines if signature preserved;
   confirm 10/10; record before/after sizes and exec count spent.
6. **Budget:** minimization itself is time-boxed (e.g. 10 min per case);
   on expiry, keep the best-so-far and say so. The minimizer runs the
   compiler under the same §5.2 budgets — a hang case must not hang the
   minimizer.

### 7.3 Signature and deduplication

```
signature = (class ∈ {crash, hang, ice, sanitizer, miscompile},
             phase ∈ {lex, parse, check, borrow, codegen, render, cli},
             key = top-3 compiler frames (symbolized) OR diagnostic code
                   OR sanitizer report type+location)
```

- Same signature ⇒ same bug until proven otherwise; file once, attach
  smallest reproducer, count duplicates as campaign statistics.
- Different signature after minimization ⇒ new bug, even from same blob.
- Symbolization for the asm bootstrap: address → nearest label/offset map
  from the build; if unavailable, signature falls back to (class, phase,
  exit/signal) and dedup is manual. Stated plainly, not papered over.

### 7.4 Corpus minimization (set-level)

Distinct from single-case minimization: periodically compute per-entry
coverage, greedily keep a subset covering the union, archive the rest.
Regressions and trilingual triples are exempt from removal (a triple is
kept or removed as a unit).

## 8. Classification and triage

| Class | Severity | Release-blocking? |
|---|---|---|
| Crash / sanitizer on any input | P0 | Yes |
| Hang / resource blowup without diagnostic | P0 | Yes |
| ICE (incl. untranslated / span-less diagnostic) | P1 | Yes for release; fix-or-file before push |
| Miscompile of accepted program (§10.4) | P0 | Yes |
| Diagnostic quality (wrong span, confusing message, valid code) | P2 | No, but filed with minimized case |
| Generator/spec disagreement (§4.4) | P2 | No, but filed; never silently dropped |

Triage SLA (target): P0 minimized + regression entry same day as found;
campaigns do not continue piling duplicates of an unfiled P0. A known-open
P0 means the gate is red and is reported red — "fuzzing found stuff" is
not a green state.

## 9. C / Rust / Go criteria

Parity claims are measured, never asserted. For this slice the comparison
is about *robustness methodology and compile-time cost of safety*, not
runtime speed (that is the benchmark slice; cross-reference, don't
duplicate).

### 9.1 Rust (safety bar)

- Reference behaviour: `rustc` on arbitrary bytes produces diagnostics,
  not segfaults; ICEs are treated as bugs with minimized reproducers
  (rustc's own fuzzing/ICE-reduction culture is the model for §6–§7).
- Pirbaba criterion: **zero crash/hang/ICE across the release soak (§4.5)
  on the sanitizer build**, same standard. Anything less is reported as
  "not yet Rust-grade robustness", with counts.
- Borrow/ownership fuzz shapes (§4.4) must produce clean diagnostics for
  every injected violation class; an accepted use-after-move /
  aliased-mutable-borrow program found by generation is a P0 miscompile,
  not a fuzz curiosity.

### 9.2 Go (compile-speed bar)

- Reference behaviour: `go build` is fast and its compiler is fuzzed
  (`go-fuzz` heritage, `testing/fuzz`); pathological inputs error out.
- Pirbaba criterion: fuzz gate overhead must not make the *normal* build
  slow — smoke tier (corpus replay) target **< 30 s** total on the
  reference machine, and per-file `check` on seed programs reported
  alongside `go vet`/`go build` timings for comparable program sizes in
  the benchmark slice. Fuzz campaigns are opt-in tiers (§4.5), never a
  tax on every compile.
- Resource caps (§5) must not reject programs of a size Go accepts
  routinely; any such rejection found in seeds is a spec bug (§5.1).

### 9.3 C (speed bar, and cautionary tale)

- Reference behaviour: C compilers are heavily fuzzed (CSmith, AFL
  campaigns against GCC/Clang) precisely because C's unsafety makes
  miscompilation and compiler crashes historically common.
- Pirbaba criterion: adopt the C world's *methods* (differential testing,
  §10.4; sanitizer builds; corpus discipline) while holding the Rust
  world's *standard* (zero crash/ICE, memory-safe accepted programs).
  Runtime-speed parity vs `gcc -O2` is measured in the benchmark slice;
  this slice only guarantees the fuzz gate itself does not force
  safety checks that make generated code slow — bounds/ownership checks
  that survive to codegen are a codegen-slice decision, measured there.
- Explicit anti-goal: "as robust as a typical C compiler" is **not**
  sufficient if it means tolerating known ICEs. The bar is §9.1.

### 9.4 Reporting format (every campaign)

```
target, engine+version, seed range, execs, execs/sec, wall time,
coverage (before→after), corpus size (before→after),
findings by class+signature (new / duplicate / known-open),
minimized reproducers attached, gate verdict: PASS / FAIL / NOT RUN
```

"NOT RUN" is a valid and required verdict when a tier did not run.
Invented or extrapolated numbers are forbidden (charter: accurate over
volume; no claim without numbers).

## 10. Test plan

### 10.1 Harness self-tests (test the tester first)

- Harness correctly classifies synthetic fixtures: a fake compiler script
  that segfaults / hangs / prints ICE text / emits span-less diagnostic /
  spews unbounded output / exits 42 — each must be caught as its class.
- Timeout and RSS caps actually kill and classify (H1/H2), including a
  fork-bombing / child-spawning fixture.
- Seed replay: same seed ⇒ same input sequence ⇒ same verdict (D1).

### 10.2 Invariant tests (deterministic, in smoke tier)

- Prefix-truncation: every prefix of every seed program (all 3 languages)
  is a clean accept/reject — never crash/hang/ICE. (Cheap, brutal, catches
  most parser EOF bugs.)
- Byte-flip sweep: single-byte mutations at sampled positions of seeds.
- Nesting ladder: depth 10, 100, 511, 512, 513, 10^4, 10^6 for parens,
  blocks, types — diagnostic at the cap, no stack overflow (C3).
- Literal extremes: 0, -0, max/min ints ±1, huge digit strings (10^5
  digits), float specials, unterminated string/char/comment at EOF.
- Encoding suite: invalid UTF-8 at every position class, NULs, BOM
  variants, ZWJ/ZWNJ/combining-mark identifiers, bidi controls in strings
  and comments, CRLF/CR mixes (C5).
- Import hostility: cycles, self-import, diamond explosion, missing file,
  directory-as-module (C6, §5.1).
- Diagnostic suite: every diagnostic code rendered in 3 languages, spans
  validated programmatically (I2/I3); renderer fed out-of-range spans
  directly (target 6, §4.1).

### 10.3 Campaign tests

- Short-fuzz tier (§4.5) green before push once a compiler exists; until
  then this whole section is **not run** and reported as such.
- Coverage does not regress release-over-release without explanation.

### 10.4 Differential / miscompilation (later slice, stubbed here)

- Accepted generated programs are executed; output compared against a
  reference interpreter or a second backend when one exists. Divergence,
  or a sanitizer report in the *compiled program*, is a P0 miscompile.
- Until a reference exists, this is explicitly out of the gate and the
  safety claim is correspondingly weaker. Say so wherever safety is
  claimed.

## 11. Acceptance criteria

This slice is **done** only when all of the following are true and
evidenced; until then it is unimplemented, however good this document is:

1. [ ] Harness exists, self-tests (§10.1) pass, budgets (§5.2) enforced.
2. [ ] Whole-compiler target (§4.1.1) runs raw-byte + mutated-seed +
       trilingual-triple inputs; lexer/parser targets added as phases land.
3. [ ] Seed corpus: ≥ 30 valid programs covering core language features,
       each in English, Bangla script, and Banglish (1:1:1), plus the
       §10.2 deterministic suites.
4. [ ] Smoke tier (corpus + regressions replay) runs on every local
       build/test, < 30 s on reference machine, verdict reported.
5. [ ] Short-fuzz tier (§4.5) run before a push at least once with a
       §9.4 report; findings triaged per §8.
6. [ ] Minimizer (§7.2) demonstrated on at least one real or synthetic
       failure: signature preserved, size reduced, regression entry added.
7. [ ] Exit-code / diagnostic / ICE invariants (§3) checked mechanically
       by the harness, not by eyeballing output.
8. [ ] Sanitizer build (ASan+UBSan or implementation equivalent) fuzzed;
       zero reports, or reports filed as P0 with minimized cases.
9. [ ] Release soak (§4.5) completed before any tagged release claiming
       robustness; report published with the release notes.
10. [ ] No known-open P0/P1 (§8) at release; known-open list, if any,
        is printed in the release report, not omitted.

Partial completion is reported as the exact subset done (e.g. "harness +
smoke tier done; no sanitizer build; short fuzz NOT RUN"). Percentages
without the checklist are not acceptable reporting.

## 12. Risks and open questions

- **Bootstrap asm seed:** coverage feedback and sanitizers may be
  unavailable for hand-written assembly. Mitigation: black-box mutational
  fuzzing + prefix-truncation + nesting/encoding suites still apply;
  guard-page / `mprotect` tricks for the seed's own buffers if feasible.
  Open: what instrumentation, if any, the seed can carry without
  compromising its role as the trusted base.
- **Self-hosting transition:** when the compiler is written in Pirbaba,
  the fuzz target and the language under test coincide — a miscompile can
  hide a crash. Mitigation: keep fuzzing the previous-stage compiler;
  differential stage comparison (§10.4) becomes mandatory then.
- **Trilingual surface triples the keyword space:** mutations must cover
  mixed-language files (English keyword + Bangla identifier + Banglish
  type, etc.) — are mixed files legal? Spec must answer; fuzzer must test
  whichever answer, including the reject path. **Open question for user.**
- **Cap values (§5)** are proposals. Ratify against real seed programs
  before locking; changing a cap later needs a corpus entry justifying it.
- **Engine choice (§4.3)** deferred until compiler implementation
  language/ABI is fixed. Choosing now would be inventing constraints.
- **Exec/sec unknown:** campaign budgets (§4.5) may be unrealistic for an
  asm bootstrap invoking a process per input. In-process harness or
  batch mode may be needed; measure first, then set budgets honestly.

## 13. Honest status

- Implemented: **nothing.** No harness, corpus, seeds, generator,
  minimizer, sanitizer build, or compiler target exists for this slice.
- This document is the spec/design/test plan and acceptance gate only.
- Next step when this slice is scheduled: §10.1 harness self-tests against
  a synthetic fixture, then whole-compiler target against whatever
  bootstrap binary exists at that time — in that order, so the tester is
  trusted before its verdicts are.
