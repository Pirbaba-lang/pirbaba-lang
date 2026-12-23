# Migration ledger: assembly Pirbaba → Rust Pirbaba

Status: **migration in progress, parity NOT reached.** Landed in
the main repository (`Pirbaba-lang/pirbaba-lang`, `rust/`) on
2026-12-22 under the owner's exact go-ahead; CI is
`.github/workflows/rust.yml` (fmt/clippy/tests, native
differential, corpus+fuzz vs checksum-verified v0.12.0 oracle,
suite-port measurement, three-bars bench). The standalone
pirbaba-ref repository is the pre-landing history. This document
is the honest ledger for the owner's ruling of 2026-12-22:
"Assembly code bad diye bootstrap rust diye rewrite koro", followed
by the explicit choice **"Rust compiler-i product, assembly bad"** —
the Rust compiler is the Pirbaba product; the assembly direction is
retired. Language, std, and CLI parity, differential testing, and CI
are preserved as the method and the bar.

This replaces the previous charter of this repository ("oracle and
verifier, not a replacement"). The oracle work was not wasted: the
differential harness, corpus, IR, and borrow-certificate verifier
built for it are now the migration's measuring instruments. What
changed is the destination, not the standard of proof.

## Architecture decision

```
.prr source (English = Bangla = Banglish, 1:1:1)
  → Rust frontend: lexer → parser → checker (src/lexer.rs,
    src/parser.rs, src/check.rs, src/stdmodel.rs, src/modules.rs)
  → typed reference IR (src/ir.rs)   [single semantics bottleneck]
  → own SSA backend (src/ssa.rs): mem2reg + own optimizer +
    linear-scan register allocation → x86-64 assembly →
    GNU as/ld (encode/link only, no optimization, no LLVM,
    no C compiler) for the unboxed scalar subset
  → transitional fallback outside that subset: C11 emission
    from IR (src/codegen_c.rs, emit_c) → system cc
```

Decisions and their reasons:

1. **Rust frontend + checker + IR is the product core.** It already
   exists, is memory-safe, and its behaviour is differentially
   measured against released Pirbaba. The tree-walking interpreter
   (`run`) and IR interpreter (`run-ir`) stay as executable
   semantics references; compiled output must match them.
2. **Own SSA backend first, transitional C11 fallback.** Owner
   ruling 2026-12-22 (later the same day): compiled Pirbaba must
   be faster than C with no LLVM optimization. `src/ssa.rs` is
   that backend for the scalar subset (see measurement section
   below); `build` defaults to `--backend auto` (SSA, falling
   back to C11 outside the subset). The C11 backend via `cc`
   remains the fallback: Emitting C11 from the IR
   (never from the AST) is the fastest honest route to native
   executables: one translation unit, libc only, checked-arithmetic
   traps and exit-101 trap semantics preserved, anything outside
   the supported subset is a diagnostic at emit time — never a
   silent stub or a miscompile. The cost is explicit: building a
   Pirbaba program currently requires a system C compiler, which
   the assembly compiler did not. That dependency is transitional
   and has its own exit gate (below); it must not be presented as
   the final shape.
3. **Native backend started, gate not passed.** The SSA backend
   removes `cc` (and libc) for scalar programs today; gate 13
   passes only when it covers the corpus/suite surface the C
   backend covers, with the same differential proof. Direct
   ELF emission (removing even as/ld) is a later slice.
4. **The assembly compiler is NOT deleted today.** Deleting it now
   would destroy the only complete implementation of the language
   before the Rust compiler reaches parity — std, CLI, registry,
   LSP, and targets below are mostly not yet present here. Until
   the parity gates pass, the assembly compiler is:
   - **frozen**: no new features, no new direction;
   - the **reference/oracle**: released v0.12.0 (checksum-verified
     in CI) is the differential baseline; 0.13.0 was interim-released 2026-12-22;
     CI differential baseline re-pin to v0.13.0 is a follow-up;
   - still the compiler users can actually install and build real
     programs with.
   Retirement of the assembly tree itself (archive vs delete, repo
   and naming cutover) is an owner decision at the cutover gate,
   after parity — not a step taken on the strength of this ruling
   alone.

## Parity gates

"Current state" is as of 2026-12-22. The C11 backend and
`build`/`version`/`help` CLI landed and are CI-verified
(run 50988960739: fmt/clippy/tests/release, native-build
differential 30/30 corpus cases compiled-vs-interpreter,
differential corpus + fuzz 300 vs released v0.12.0, cert
verify). That is a subset slice, not parity. A gate passes only on measured
evidence in CI or a recorded real-machine run — written code does
not count.

| # | Gate | Current state (honest) | Exit criterion (measurable) |
|---|---|---|---|
| 1 | Language corpus differential vs released Pirbaba | Corpus 65 programs vs v0.12.0: 56 agree, 7 diverge, 2 segfault-contrast (REF-1, REF-5/6, REF-7 in docs/FINDINGS.md); differential fuzz 300/300 agree; parser fuzz 5000, no panic | 0 unexplained divergences on the corpus and on a fuzz deep run (count ≥ 2000); every remaining divergence is a classified, owner-ruled spec decision with the spec updated, or a fixed bug. Reject cases agree on accept/reject, not just accept cases on stdout/exit |
| 2 | Full pirbaba-lang test suite ported | Suite-port measurement in CI (legacy tests/cases, build+run exit 42): 163/316 at merged-main CI 51027739614 (std/CLI + SSA branches merged, ac31f300), up from 96/316; remaining 153 failures classified per run by scripts/suite_port.sh (wrong-exit 33, parser-expected 33, unmodelled-std 25, other-build 18, ir-subset 8, checker classes 36). Full 1635-case suite not yet driven | All 1635 cases run against the Rust compiler in CI (ported or driven in place), each passing or individually classified as in gate 1; the count is reported per run, and no case is silently skipped |
| 3 | Std surface | Subset modelled in checker+interpreter from one shared model (docs/STD_FIDELITY.md): Vec/String/Map/Box/Cell depth, math, env, file IO, unicode basics, trilingual spellings — a mix of real / stub / diagnostic. net/TLS/SQLite/JSON/HTTP/regex/threads are explicit diagnostics. `use std;` resolves to the stub surface, not the product std tree | Every module in the assembly tree's `std/` is implemented for real in the compiled path (not only interpreted), with differential tests: `alloc`, `box`, `crypto`, `dl`, `ed25519`, `env`, `file`, `fs`, `http`, `io`, `json`, `map`, `math`, `net`, `prlib`, `process`, `regex`, `safety`, `sqlite`, `std`, `string`, `thread`, `tls`, `unicode`, `vec`, `websocket`, `x509` (27 modules). No stub/diagnostic entries remain in the shipped surface except exclusions the owner rules explicitly and the docs name |
| 4 | CLI parity | Present with CI integration tests (tests/cli.rs, 13 tests): bare `<file.prr> [output]`, build/run/test/check/fmt/completions (bash/zsh/fish + install) trilingual 1:1:1, pirbaba.toml manifest (name/version/entry/output/link), --debug/--no-cache/--link; --target/--obj/--borrow-cert diagnosed unsupported, not silent. Missing: lint/doc/header/miri/lsp/registry (gates 5-6), trilingual help text diff | The full product command surface works with trilingual spellings (EN = Banglish = Bangla) and matching exit codes/help: bare `pirbaba <input.prr> [output]`, `build`/`run`/`test`/`check`, `fmt`, `lint`, `doc`, `header`, `miri`, registry commands (gate 5), `version`/`-V`/`--version`, `help`/`-h`/`--help`, `lsp`, `completions` (bash/zsh/fish + install), `pirbaba.toml` manifest (name/version/entry/output/link), and build flags `--debug`, `--no-cache`, `--borrow-cert`, `--link`, `--obj`, `--prebuilt=auto\|always\|never`, `--target`, `--target-lib`. Each command has a CI test; help text in all three languages is diffed against the assembly compiler's |
| 5 | Package registry + prebuilt libraries | Absent. Only borrow-certificate *verification* exists; no registry client, no `.prlib`, no signing | `add`/`fetch`/`publish [--prebuilt]`/`update`/`yank`/`unyank`/`inspect`/`extract`/`keygen`/`search`/`info`/`owners` work against the hosted registry, including signed packages and prebuilt-library consumption (`build --prebuilt=... <name>@<version>`) where the consumer does not rebuild the library; proven by publishing and consuming a real package in CI, not only against a local fixture |
| 6 | LSP + editor support | Absent | `pirbaba lsp` serves initialize/diagnostics/hover-or-equivalent over stdio with protocol tests in CI, and the VS Code extension works against the Rust binary (recorded real-editor check) |
| 7 | Targets: arm64 / wasm / windows / macos | Host only (Linux x86_64 in CI), and only for the C-backend subset. Note honestly: the assembly compiler's non-native targets are subset and not run-verified on those platforms either | For each target: `build --target arm64\|wasm\|windows\|macos` produces an artifact that is **run-verified** (real hardware, emulator, or the target's runtime in CI), with stdout/exit matching the host build on the corpus subset. Emitting bytes that nobody ran does not pass this gate, for either compiler |
| 8 | Consumer re-pin proof | No consumer has been built with the Rust compiler. pirbaba-gui, pirbaba-clap, pirbaba-ripgrep, and pirbaba-calculator are all pinned to released assembly Pirbaba (0.12.0) | Each consumer builds and passes its own CI pinned to a Rust-compiler release, with its existing exactness bars intact where they exist (e.g. clap help/completions byte-identity, ripgrep differential vs `rg`). A consumer that needs source changes to build is a parity finding, recorded here, not silently patched around |
| 9 | Fresh-install gate | Absent. The only way to get this compiler is `cargo build` from a checkout | A release artifact installs into a clean HOME/machine with no repo checkout: `pirbaba -h`, shell completions, std discovery, and build+run of a hello program in English, Banglish, and Bangla all pass; checksums published. (This gate exists because the assembly compiler's own install test once caught what its releases had not.) |
| 10 | Speed of compiled programs | Measured 2026-12-22 (merged-main CI 51027739614): SSA bench vs gcc -O2 geomean ratio **0.836** (loop_mod 1.322, gcd_loop 1.093, xorshift 1.003, prime_count 0.994, tak 0.951, nested_loop 0.894, collatz 0.575, fib 0.340), up from 0.782 before if-conversion/select + general inlining; three-bars loop 110 ms vs C 142 ms vs assembly 109 ms. Faster than C on some benches, **not yet faster overall**; fib/collatz are the named crossings (gcc recursion/branch transforms we do not yet match). Pirbaba numbers include checked-overflow traps; C equivalents are unchecked | Published bench suite (same programs, same machine, repeated runs): geomean and per-bench ratios vs gcc -O2 and vs assembly-compiled Pirbaba, no single-run claims. Proposed bar for owner ratification: geomean within 1.10× of assembly-compiled Pirbaba with every per-bench crossing named; until the owner ratifies a number, the gate is "measured and reported", not "fast" |
| 11 | Compile time | Measured 2026-12-22 (merged-main CI 51027739614): SSA build 13 ms median (three-bars loop) / 8 ms (prime_count) vs gcc -O2 39 ms, Go 43 ms, assembly pirbaba 576 ms (--no-cache). Compile-fast-as-Go holds on these small programs; consumer-scale compile time unmeasured | Cold and warm build times for the corpus and one consumer (gate 8), reported beside the assembly compiler's on the same machine; proposed bar for owner ratification alongside gate 10. The historical "compile fast as Go" ambition is not claimed until measured |
| 12 | Borrow checker + certificate | Checker subset: move checking, shared-XOR-mut model at statement-granularity last-use liveness; no CFG joins, no lifetime solving, trait bounds unverified. Certificate *verifier* is complete against the de facto format (docs/CERT.md, REF-4); the Rust compiler does not yet *generate* certificates | Checker accepts/rejects agree with the assembly compiler on the ported suite (gate 2) including borrow cases; `--borrow-cert` generation produces sidecars the verifier accepts (exit 42) and tampering rejects (exit 1), differentially against the assembly checker's verdicts; certificate format published as a spec (closes REF-4) |
| 13 | Native backend (cc removal) | Started 2026-12-22, widened same day: own SSA backend (src/ssa.rs) compiles scalar + array/struct/enum/f64/tuple subset to x86-64 asm with no LLVM, no C compiler, no libc (GNU as/ld encode/link only), with if-conversion/select, multi-block and recursive inlining, pow2 div/mod; C backend remains fallback outside the subset (ir-subset suite failures: 8), so `cc` is still required there. Compiler source is zero-unsafe by hard rule: `#![forbid(unsafe_code)]` in src/lib.rs + src/main.rs and a CI grep gate (0 hits, CI 51027739614) | A backend with no system C compiler dependency passes the same native-build differential as the C backend (compiled stdout/exit = interpreter stdout/exit over the corpus, then the ported suite), and gates 7–11 are re-measured on it. Until then every release note states the `cc` requirement plainly |

## Sequencing

Phases are ordered so each one is measured before the next builds
on it; the owner gates each phase transition.

0. **Freeze + ledger** (this document). Assembly compiler frozen as
   oracle; released v0.12.0 stays the differential baseline.
1. **Native-build slice.** C11 emission from IR + `build` CLI;
   CI native-build differential on a named corpus subset (scalar,
   string, struct, enum, closure, defer, Bangla, Banglish cases):
   compiled stdout/exit must equal interpreter stdout/exit. Widen
   the subset only with differential coverage.
2. **Language completeness.** Port/drive the 1635-case suite
   (gate 2), close REF-1/5/6/7 by fix or owner spec ruling,
   complete the checker (gate 12), threads/raw-pointer/unsafe
   modelling or explicit permanent diagnostic by owner ruling.
3. **Std completeness.** Module by module from gate 3's list, in
   the compiled path, each with differential tests; stubs and
   diagnostics shrink to zero or to named owner exclusions.
4. **Product CLI + tooling.** Gate 4 commands, then registry/
   prebuilt (gate 5) and LSP/completions (gate 6).
5. **Targets + consumers + install.** Gates 7, 8, 9. Consumer
   re-pin is the proof that parity is real, not corpus-deep.
6. **Performance + native backend.** Gates 10, 11 measured first;
   gate 13 taken with those numbers in hand.
7. **Cutover.** Only when gates 1–12 pass (13 may be explicitly
   deferred by the owner with the `cc` requirement documented):
   first Rust-compiler release as *the* Pirbaba, naming/repo
   decision, assembly tree archived by owner ruling. Before this
   phase, no release of this repo may be presented as Pirbaba
   itself.

## Explicit non-claims

- **Not parity yet.** As of this ledger the Rust compiler covers a
  measured subset of the language, a stubbed subset of std, and a
  developer CLI. Anyone needing Pirbaba today should use released
  assembly Pirbaba v0.12.0.
- **The `cc` dependency is transitional and real** outside the
  SSA scalar subset. Scalar programs build with only GNU as/ld;
  everything else still needs a system C compiler until gate 13
  passes.
- **Faster than C is not yet true overall.** The SSA bench
  geomean vs gcc -O2 is 0.836 (merged-main CI 51027739614)
  with fib (0.340) and collatz (0.575) as named crossings; loop_mod and the three-bars loop
  are faster than C. No blanket speed claim is made.
- **Corpus agreement is not equivalence.** 56/65 agreeing and
  300/300 fuzz agreement measure those programs only. The 1635-case
  suite (gate 2) and consumer re-pins (gate 8) exist precisely
  because corpus numbers overstate completeness.
- **Divergences are findings, not automatically assembly bugs.**
  REF-1/5/6/7 remain classified in docs/FINDINGS.md; migration
  does not retroactively decide them. Where the Rust compiler
  becomes the product, the owner ruling on each divergence becomes
  the spec.
- **No Python** is introduced anywhere in this migration, per the
  standing rule for Pirbaba repos.

## Landing measurement (2026-12-22, CI run 50993348208, green)

Rust compiler landed in `rust/` (commits c11136a8, 5c13d916,
cea1efd2). CI: fmt/clippy/tests, native differential 30/30,
parser fuzz 5000, corpus vs v0.12.0 oracle 56 agree / 7 diverge /
2 contrast of 65, fuzz 300 report-only.

Suite-port gate, first measurement: **96/313** legacy
`tests/cases/*.prr` build+run exit 42 through the Rust compiler.
Top failure classes: unmodelled std functions (alloc, atomics,
runtime_cell), missing module splice for real std modules,
IR-builtin subset gaps (bitcnt trilingual names). This number is
the parity scoreboard; it must only go up.

Three bars, measured in CI (`rust/bench/three_bars.sh`, 200M
loop, median of 5, GitHub runner):

| bar | pirbaba-rust | reference |
|---|---|---|
| runtime | 7866 ms | C gcc -O2 136 ms; Go 121 ms; assembly pirbaba 104 ms |
| compile | 146 ms (incl. cc -O2) | Go 38 ms; gcc 36 ms; assembly pirbaba 556 ms (--no-cache, `use std;`) |
| safety | reject corpus 15/15; overflow trap exit 101; zero `unsafe {}` blocks in compiler src | — |

Honest verdict: **runtime is ~58x slower than C** — the tagged
`PrValue` cell runtime boxes every local; fast-as-C needs an
unboxed scalar codegen path (typed locals, direct i64 ops), which
is the next backend gate. Compile time is ~3.8x Go, dominated by
`cc`; removing cc is its own gate. Safety bar holds on measured
cases, not a proof. The bench also caught and fixed a real bug:
native code inherited the interpreters' 20M step limit and
trapped a legit long loop (cea1efd2).

## SSA backend measurement (2026-12-22, CI run 51016291106, green)

Owner ruling: compiled Pirbaba must be faster than C, with no
LLVM optimization. Landed `src/ssa.rs` (commit af9ce8ee): mem2reg
with Cytron phi placement over the reference IR, own optimizer
(constant folding/propagation, algebraic simplification, GVN,
DCE, branch folding, block merging, LICM, single-block inlining,
tail calls, magic-multiply div/mod strength reduction,
non-negativity sign-correction elision, loop rotation, phi
coalescing), linear-scan register allocation, frame-pointer
omission, x86-64 assembly emission, syscall runtime (no libc).
GNU `as`/`ld` only encode/link. `build` defaults to
`--backend auto`: SSA for the unboxed scalar subset, C backend
fallback outside it (`--backend ssa|c`, `--emit-asm`, and a
`pirbaba ssa` debug command also exist). Checked-overflow traps
(exit 101) are preserved; the C bench equivalents are unchecked,
and that asymmetry is part of the numbers below.

CI verdicts: fmt/clippy/tests green, native differential 30/30,
corpus vs v0.12.0 unchanged (56/7/2), suite-port **96/316**
(denominator grew by 3 new legacy cases; no SSA regressions vs
the C backend — a local cross-check found and fixed 3
inlining/coalescing bugs before push).

Three bars (200M loop, median of 5): runtime pirbaba-rust
**138 ms** vs C gcc -O2 198 ms, Go 194 ms, assembly pirbaba
122 ms — the tagged-cell 58x gap is closed on this bench;
compile **16 ms** vs gcc 47 ms, Go 63 ms, assembly 789 ms;
reject corpus 15/15, overflow trap exit 101.

SSA bench suite (`bench/ssa/`, 8 paired programs, median of 5,
ratio = c_ms/pirbaba_ms, >1 means Pirbaba faster):

| bench | pirbaba ms | gcc -O2 ms | ratio |
|---|---|---|---|
| loop_mod | 193 | 284 | 1.472 |
| fib | 465 | 137 | 0.295 |
| collatz | 314 | 143 | 0.455 |
| prime_count | 182 | 180 | 0.989 |
| xorshift | 441 | 442 | 1.002 |
| nested_loop | 375 | 332 | 0.885 |
| gcd_loop | 242 | 235 | 0.971 |
| tak | 160 | 133 | 0.831 |
| **geomean** | | | **0.782** |

Honest verdict: **not yet faster than C overall.** loop_mod is
1.47x faster and xorshift is at parity, but fib (gcc transforms
the tree recursion; we emit plain recursive calls) and collatz
(gcc branchless/select code; we emit branches with checked
arithmetic) are large crossings. Next backend work, in order of
measured loss: if-conversion/select for branchy scalar code,
recursion/call overhead, then widening the subset (arrays,
structs, enums, f64) so the C fallback shrinks. Compile time
already beats gcc and Go on these programs because as/ld do no
optimization work.

## Merged measurement (2026-12-22, CI run 51027739614, green)

`ssa-speed-widen` (32f8a11b) and `std-cli-parity` (6acbaba9),
both branched from 427444fe, merged into main (88550323,
ac31f300). Conflicts were only `rust/src/main.rs` (kept
`#![forbid(unsafe_code)]` above the new trilingual CLI doc) and
`rust/scripts/suite_port.sh` (std version: all failures +
failure-class summary, a superset). `BUILTINS`/`IR_BUILTINS`
verified identical order (322 entries each). No Python added.

CI verdicts on the merged tree, first run green: zero-unsafe
gate (grep 0 hits; forbid attrs present in lib.rs:1/main.rs:1),
fmt, clippy `-D warnings`, tests 89 + 13 CLI, native
differential 30/30, parser fuzz 5000 (0 panics), corpus vs
v0.12.0 unchanged 56 agree / 7 diverge / 2 contrast,
differential fuzz 300/300 agree, suite-port **163/316** (held
from the std branch; SSA widening did not regress it; failure
classes: wrong-exit 33, parser-expected 33, unmodelled-std 25,
other-build 18, ir-subset 8, checker classes 36).

Three bars (200M loop, median of 5): runtime pirbaba-rust
**110 ms** vs C gcc -O2 142 ms, Go 126 ms, assembly pirbaba
109 ms; compile **13 ms** vs gcc 39 ms, Go 43 ms, assembly
576 ms; reject corpus 15/15, overflow trap exit 101, unsafe
hits in compiler src 0.

SSA bench suite (median of 5, ratio = c_ms/pirbaba_ms):

| bench | pirbaba ms | gcc -O2 ms | ratio |
|---|---|---|---|
| loop_mod | 152 | 201 | 1.322 |
| fib | 285 | 97 | 0.340 |
| collatz | 273 | 157 | 0.575 |
| prime_count | 163 | 162 | 0.994 |
| xorshift | 389 | 390 | 1.003 |
| nested_loop | 330 | 295 | 0.894 |
| gcd_loop | 227 | 248 | 1.093 |
| tak | 102 | 97 | 0.951 |
| **geomean** | | | **0.836** |

Compile prime_count: pirbaba 8 ms vs cc -O2 39 ms.

Honest verdict: **still not faster than C overall** (geomean
0.836 < 1; fib and collatz remain the large crossings, though
both improved from 0.295/0.455). Suite-port 163/316 is parity
progress, not parity: 153 legacy cases still fail, the full
1635-case suite is not yet driven, corpus divergences
(REF-1/5/6/7) are unchanged, and `cc` is still required
outside the SSA subset. Next gates in measured-loss order:
fib recursion/call overhead, collatz branch/select + checked
arithmetic cost, parser-expected + wrong-exit suite classes
(33 each), unmodelled-std (25), then consumer re-pin (gate 8)
and fresh-install (gate 9) before any release claim.

## SSA speculated checked arithmetic (2026-12-22, CI 51044934948 green)

Checked `+ - *` / unary `-` arms now if-convert in two-arm
diamonds via `SpecChecked`: wrapping result via `lea` where
possible, overflow trap (exit 101) side-exit only when the arm
was taken; no materialized flag/select. Single-arm checked
updates stay branched (nested_loop measured slower speculated).
Zero unsafe, no LLVM; tests 90+13, differential 30/30, corpus
56/7/2 unchanged, suite-port **166/319**.

| bench | pirbaba ms | gcc -O2 ms | ratio |
|---|---|---|---|
| loop_mod | 215 | 323 | 1.502 |
| fib | 456 | 182 | 0.399 |
| collatz | 230 | 159 | 0.691 |
| prime_count | 209 | 205 | 0.981 |
| xorshift | 503 | 503 | 1.000 |
| nested_loop | 426 | 378 | 0.887 |
| gcd_loop | 269 | 270 | 1.004 |
| tak | 178 | 150 | 0.843 |
| **geomean** | | | **0.862** |

Compile prime_count: pirbaba 10 ms vs cc -O2 54 ms.
Geomean 0.836 -> 0.862, collatz 0.575 -> 0.691, fib
0.340 -> 0.399. Honest verdict unchanged: **still not faster
than C overall**; fib recursion is the largest remaining
crossing.

## Fib recursion + parser class (2026-12-22, branch rust-speed-fib, CI 51058011334 green)

Overflow elision: interval analysis (branch guards whose edge
dominates the use, non-negativity, defining ops) rewrites a
checked `+`/`-`/`*` to a proven-safe `s+`/`s-`/`s*` when the
result cannot leave i64 range. In fib the `n >= 2` guard makes
`n-1`/`n-2` single `lea` call arguments with no `jo`; the
additions keep their checks (fib(93) still traps, exit 101).
Shrink-wrapped leaf exit: a function whose entry is one
comparison branching to an immediate parameter/constant return
splits into a frameless wrapper (compare, return or tail-jump
to the body), so base-case calls push no callee-saved
registers; tail calls no longer force callee-saved allocation.
Function and loop-header alignment. Collatz shape: `x % 2^k
== 0` rewrites to a mask test, const div/mod is non-trapping
for DCE, and non-negativity accepts a phi base defined
strictly outside the loop, dropping the `x / 2` sign
correction. Bench script now interleaves Pirbaba/C runs
round by round (still median of 5).

Suite-port parser-expected class (33, tied largest) attacked:
empty closure `||` (lexed as logical-or), lowercase Banglish
struct literals with a struct-literal ban in if/while/match/
for headers (still allowing `if Point { x: 42 }.x == 42 {}`),
single-statement else, nested generics `>>` splitting,
`&[T; N]` ref-to-array and const-generic array sizes, GAT
associated types, `for<>` binders, macro-call statements,
const generic type arguments (`Buf<3>`), and Drop trilingual
names (`FeleDao`/`ফেলেদাও`, `fele_dao`/`ফেলে_দাও`).

Measured, same denominator (322 legacy cases): suite-port
**169/322 → 175/322** (baseline main CI 51054152297 vs branch
CI 51058011334); parser-expected **33 → 3**, checker-unknown-
trait 8 → 0, while wrong-exit 33 → 40 and other-build 18 → 29
as formerly unparseable cases reach later stages. Tests
94 + 13 CLI, native differential 30/30, corpus 56/7/2
unchanged, differential fuzz 300/300, parser fuzz 5000,
zero-unsafe gate green.

SSA bench (median of 5, interleaved): final branch run
geomean **0.838** (loop_mod 1.039, fib 0.328, collatz 1.275,
prime_count 0.990, xorshift 1.004, nested_loop 0.713,
gcd_loop 0.983, tak 0.800); compile prime_count 9 ms vs
cc -O2 48 ms. Honest verdict unchanged: **still not faster
than C overall**, and runner variance across the four branch
runs (geomean 0.730–0.838; baseline main same-day 0.865) is
large enough that no geomean improvement is claimed from
these runs. fib remains the largest crossing: gcc -O2
transforms the tree recursion into a loop with an accumulator
stack, which we do not match; our per-call overhead is now
compare/return for leaves and `lea` arguments plus the two
checked additions per internal node. Collatz crossed to
faster-than-C in the final run (1.275) after the mask +
non-negativity work, but that too needs a repeat run before
it is a claim.

IR/interp parity seat (branch rust-ir-parity, PR #10): suite-port
**178/328 → 220/328** (baseline main CI 51100409965 vs branch CI
51117337817, green); ir-subset **8 → 0**, wrong-exit **43 → 9**.
Closed, each with differential tests and interp/IR/C agreement
(SSA falls back to C where its scalar subset cannot model the
semantics): decl forward-definition, dyn dispatch, NaN unordered
comparisons (incl. SSA materialized + constant-fold), scalar
receiver methods, pin identity, C brk arena model, sized-integer
truncation, zero return, byte strings (`\xHH` raw byte end to
end), char hex escapes, method overload resolution by argument
type, Drop semantics (scope-exit LIFO, defer interleave, move /
overwrite / match-binding / parameter drops, container element
drop exactly once, Vec buffer-reuse model), panic unwind via a
dynamic cleanup stack (defer thunks + drops LIFO across frames),
and raw pointers (cell-identity model, field/element arithmetic,
int<->ptr cast recovery). Checked-overflow trap exit 101, zero
unsafe, and no-LLVM gates stayed green throughout.

Remaining wrong-exit 9 are exactly the async cases
(async_stackless / async_cancel_select / async_deep_cancel x3
languages): the executor is still depth-first at drive points,
not the oracle's stackless ready-queue round-robin with virtual
sleep deadlines, so yield interleaving, sleep-vs-fast ordering,
select winner choice, and deep-cancel timing diverge. Closing
them needs a cooperative scheduler (state-machine lowering or
token-passed task threads) in interp, IR exec, and the C
runtime together; that is the named next slice, not claimed
here. Other stated limits: SSA leaks std-owner drop buffers and
falls back to C for user Drop/defer cleanup, overloads, dyn,
sized integers, and raw pointers; interpreter assignment to a
sized variable does not truncate (IR/C do); checker-side
overload resolution (overload_en) is still blocked in the
checker. CI differential oracle is the pinned released Pirbaba
0.12.0, not 0.13.1.

Checker/std/parser seat (branch checker-std-parser, PR #13):
suite-port **220/328 → 250/331** (baseline PR #10 branch CI
51117337817 vs branch CI 51147179099, green; denominator grew
by the cl50 cases). Corpus oracle re-pinned 0.12.0 → **0.13.1**:
**62 agree / 1 diverge / 2 contrast** of 65 (was 56/7/2 against
0.12.0). Reject corpus 15/15, native differential 30/30, parser
fuzz 5000 (0 panics), differential fuzz agree=300. Tests
109 lib + 26 + 13 + 28 + 8.

Closed, each with accept+reject tests: if/match CFG joins
(may-move/may-borrow), loop-carried move/borrow second pass,
disjoint-field borrows, assign-while-shared-borrowed reject,
`&mut` reborrow through call args, nested-match scrutinee
checked once, closure return target, fn values copy, method/
assoc overload resolution by argument types (checker side of
CL12), `static mut` (unsafe-only, no shadow/borrow, i64/bool,
≤64), `#[cfg(...)]` item gating + `cfg!(...)` (trilingual
cfg/shorto/শর্ত and keys; unknown key/value is an error),
`len`/`doirgho`/`দৈর্ঘ্য` as ordinary name except field name,
`await(41)` contextual call, generics-bound/turbofish `>>`
split, chained tuple lanes `.0.1`, type-alias expansion to
declared struct/enum/scalar, fn-typed field calls
(checker/interp/IR/C), pin + `vec_data_ptr` trilingual std
aliases, generic-parameter method calls, user `Some`/`Ok`/`Err`
shadowing constructors.

CL36 verified: the Rust checker has no impl-method cap
(600-method test checks clean); the assembly cap was raised
512 → 4096 in 0.13 (docs/CL38_CL36_0_13.md), so syn's
475/~512 headroom report predates that raise.

Remaining 81 failures by CI class: unmodelled-std 27,
wrong-exit 23, checker-duplicate 13, other-build 12,
checker-no-method 3, unknown-function 2, checker-moved 1.
In detail: wrong-exit 23 (async executor
9; closure_capture 5, option_string 3 exit 101, cl_small 3
exit 139, polonius 3 timeout — runtime layers, not checker),
unmodelled-std 27 (net/http/json/regex/sqlite/tls/call_ptr/
http_request_new/ref_addr), unknown-function 2
(`dhar_thikana`/`ধারের_ঠিকানা` = ref_addr aliases), macro rule
shape 6, duplicate-struct 10 (direct std-module splice brings
trilingual twin definitions whose field names differ; the
reference duplicate rule is deliberately stricter than product
shadowing — merging twins is a policy decision, queued),
iterator-chain methods 3, GAT const-generic value 3, overload
codegen duplicate `get(&mut String)` 3 (String/nijlekha
canonicalise to one signature in C mangling), websocket
moved-value 1. Trilingual diagnostics remain a gap: no
diagnostic-language infrastructure exists yet, so new
diagnostics follow the existing English style. No parity claim.
