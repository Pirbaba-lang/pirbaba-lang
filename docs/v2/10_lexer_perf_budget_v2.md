# 10 — Lexer Performance Budget (v2)

> **Status: SPEC ONLY — UNIMPLEMENTED, UNMEASURED.**
> No Pirbaba lexer exists in this repo yet, and no Pirbaba lexer has ever
> been benchmarked. Every number in this document is a **target, a budget, or
> arithmetic derived from a target** — never a measurement, never a claim.
> Any sentence of the form "Pirbaba lexes at X MB/s" is forbidden until the
> measurement protocol in §6 has been run and its raw output recorded.
> This document exists so that, when the lexer is written, "fast" is a
> pre-agreed, checkable number instead of an adjective.

Charter hooks: rule 4 (compile fast as Go — measured compile time every
step), rule 2 (fast as C — no claim without numbers), rule 1 (trilingual
1:1:1 — the lexer is where that rule first costs bytes and branches),
rule 3 (memory-safe as Rust — the lexer must not buy speed with unchecked
reads), rule 6 (accurate over volume).

---

## 1. Scope

In scope: the budget for turning `.prr` source bytes into a token stream —
scanning, whitespace/comment skipping, identifier/keyword recognition in all
three languages (English, Bangla script, Banglish), number/string/char
literal scanning, and span recording. Out of scope: parsing, type checking,
code generation, and the runtime speed of compiled programs (that is the
C-comparison budget, a separate document). The lexer budget is a *share* of
the total compile-time budget (§3.3); it does not by itself prove
"compiles as fast as Go".

Non-goals: incremental/re-lexing for editors, parallel lexing of one file,
and SIMD scanning. All three are explicitly deferred (§5.5) — the bootstrap
lexer is a single-threaded, single-pass, byte-at-a-time scanner, and the
budget below is set so that design can meet it without heroics.

## 2. Definitions (so numbers are comparable)

Ambiguous units are how fake speed is manufactured. Fixed definitions:

- **Throughput** is reported in **MiB/s** (1 MiB = 1,048,576 bytes) as the
  primary unit, with MB/s (1 MB = 1,000,000 bytes) in parentheses if quoted
  at all. A bare "MB/s" with no definition is not acceptable in any report.
- **Input bytes** = every byte of the source file, including whitespace and
  comments. Throughput = input bytes ÷ wall time spent inside the lexer
  loop. File I/O, process start, and later compiler phases are excluded
  from lexer throughput and reported separately (§6.4).
- **Token throughput** (tokens/s) is reported alongside byte throughput,
  because two lexers can tie on bytes and differ wildly on tokens if one
  corpus is comment-heavy. Neither number alone is sufficient.
- **Equivalent work**: a comparison is only valid if both lexers produce
  the same information — token kind, start/end span, and literal value or
  a slice reference to it. A lexer that skips span recording is not faster;
  it is doing less. Any benchmark where the outputs differ in content is
  void (§6.3).
- **Corpus classes** (throughput is meaningless without one):
  - **A — ASCII code**: English/Banglish source, typical identifier and
    keyword density, comments ≤ 10% of bytes.
  - **B — Bangla-script code**: same programs written with Bangla-script
    keywords/identifiers (multi-byte UTF-8, typically 3 bytes per Bengali
    code point). Same token count as A, more bytes.
  - **C — Comment/whitespace-heavy**: ≥ 50% of bytes in comments and blank
    lines. Measures the skip path, not token production.
  - **D — Literal-heavy**: long strings, char literals, numeric literals
    with separators/suffixes. Measures literal scanning and validation.
  - **E — Pathological**: maximal-length identifiers, deeply nested block
    comments (if supported), unterminated constructs, invalid UTF-8.
    Correctness and error-path cost, not headline throughput.

## 3. The budget (targets, not claims)

### 3.1 Absolute throughput targets

These are **targets to be met by measurement**, chosen to be ambitious for a
hand-written scanner yet reachable without SIMD. They assert nothing about
what any existing lexer (Go's included) actually achieves — that is
measured, per §6, on the same machine and corpus, never quoted from memory
or from the internet.

| Tier | Corpus A (ASCII) | Corpus B (Bangla) | Corpus C (skip-heavy) | Meaning |
|---|---|---|---|---|
| Floor (must not ship below) | ≥ 50 MiB/s | ≥ 35 MiB/s | ≥ 100 MiB/s | Below this, the lexer is a compile-time problem by itself |
| Target (v1 acceptance) | ≥ 150 MiB/s | ≥ 100 MiB/s | ≥ 300 MiB/s | The number this budget commits to |
| Stretch (post-bootstrap) | ≥ 400 MiB/s | ≥ 250 MiB/s | ≥ 800 MiB/s | Only pursued if profiling shows lexing matters (§3.3) |

Derived per-unit budgets at the Target tier (pure arithmetic from the
targets above, **not measurements**): 150 MiB/s is ≈ 6.4 ns per byte; at a
typical ~5 bytes/token that is ≈ 32 ns per token, all-in — scanning,
keyword lookup, span recording, and token emission. If a design decision
costs more than a few ns per token (a hash-map probe with a poor hash, an
allocation, a branch mispredict per byte), it must be justified against
this arithmetic before it is written.

Corpus B's lower target is deliberate and honest: Bangla-script keywords
are multi-byte, so the same program is more bytes and the keyword table
entries are longer. The budget does **not** demand byte-for-byte parity
with ASCII; it demands that Bangla source not be a second-class citizen —
hence a floor, and the relative criterion in §3.2.

### 3.2 Relative target vs the Go compiler front-end

Go is the charter's compile-time reference, and its front-end scanner
(`go/scanner` in the standard library; a sibling scanner inside
`cmd/compile`) is a mature, hand-written, byte-oriented scanner. It is the
right yardstick for the lexer specifically, with two caveats that must be
stated in every comparison report:

1. `go/scanner` does work Pirbaba may or may not do (position tracking via
   `token.FileSet`, comment collection modes, semicolon insertion). The
   benchmark must either enable equivalent work on the Pirbaba side or
   disable it on the Go side, and say which (§6.3). Semicolon insertion in
   particular is real per-token work with no Pirbaba analogue unless the
   grammar adopts it.
2. Go source is ASCII-keyword source. Comparing Pirbaba-on-Bangla against
   Go-on-English conflates language encoding with lexer quality. Corpus A
   vs Go is the apples-to-apples race; Corpus B is judged against its own
   absolute target (§3.1) and against Pirbaba-on-A.

Relative targets, same machine, same corpus A content (transliterated
token-for-token where syntax differs), equivalent work:

| Tier | Pirbaba ÷ Go scanner throughput |
|---|---|
| Floor | ≥ 0.5× |
| Target (v1 acceptance) | ≥ 0.8× |
| Stretch | ≥ 1.0× |

0.8× as the v1 target is an explicit, honest concession: Go's scanner is
the product of many years of tuning, and Pirbaba's bootstrap is
assembly-written with a 3× keyword table (§5.3). Parity is the stretch
goal, not the launch claim. If measurement shows the floor is already
beaten easily, the target is raised by editing this document — with the
measurement attached — never by quietly redefining success.

### 3.3 Share-of-compile-time budget

Lexer throughput is a means; total compile time is the charter metric.
Targets:

- Lexing ≤ **15%** of end-to-end compile time on corpus A/B programs of
  ≥ 1,000 lines (measured once a full pipeline exists; until then this
  line is untestable and must be reported as such).
- If lexing is measured below 5% of compile time, further lexer
  optimisation is **forbidden** until the dominant phase is addressed —
  optimising a 5% phase to zero buys 5% (Amdahl), and the charter says
  accurate over volume.
- Latency sanity target, derived from §3.1: a 10,000-line file
  (~400 KiB at ~40 bytes/line) lexes in ≤ ~2.7 ms at Target tier. This is
  arithmetic, to be replaced by a measurement.

### 3.4 Memory and allocation budget

Speed bought with allocation is usually repaid with interest in later
phases. Targets:

- **Zero heap allocations per token.** Tokens are fixed-size records
  (kind + span + flags) written into a pre-sized array; identifier and
  literal text is referenced as (offset, length) slices into the source
  buffer, never copied during lexing.
- Token array capacity is estimated from input size (e.g. bytes ÷ 4) and
  grown geometrically; growth copies are counted and reported, not hidden.
- Peak lexer memory ≤ source size + token array + keyword table (static).
  No per-file hash table is built during lexing; identifier interning, if
  adopted, belongs to a later phase and a separate budget.
- The source buffer is read once, whole-file. Streaming/chunked lexing is
  out of scope for the bootstrap; files too large for memory are a
  documented limitation, not a silent failure.

## 4. Why these numbers are targets and not claims

No lexer exists; nothing has been timed; the Go reference has not been run
on the target hardware for this project. Quoting a Go scanner figure from
memory, a blog post, or another machine would violate charter rule 2
("no claim without numbers") in spirit even if the number were accurate
elsewhere — throughput is a property of (code × corpus × machine ×
equivalent-work), and three of those four are not yet fixed. The first
benchmark report that fills in §8 replaces this section's uncertainty with
data; until then, the only honest statement is: **budget set, performance
unknown.**

## 5. Design constraints the budget imposes

These are requirements on the future implementation, derived from §3.
They are design rules, not descriptions of existing code.

### 5.1 Single pass, no backtracking

One left-to-right pass over the byte buffer with a bounded lookahead
(≤ 4 bytes, for UTF-8 decoding and multi-char operators). No regex engine,
no backtracking, no re-scanning a token to classify it after scanning it.
Worst-case time is O(n) in input bytes with a small constant; corpus E
exists to prove the error paths keep that guarantee (an unterminated
string or comment must terminate at EOF, not loop or rescan).

### 5.2 ASCII fast path, UTF-8 slow path

Bytes < 0x80 are classified by a 256-entry table (class + flags) — one
load, one branch. Bytes ≥ 0x80 enter a UTF-8 decode path that validates
the sequence and classifies the code point (Bengali block U+0980–U+09FF
is the hot non-ASCII range; other scripts in identifiers/strings/comments
must still work or error cleanly, per the language spec). Invalid UTF-8
produces a diagnostic with a span — never a crash, never an out-of-bounds
read (charter rule 3 applies inside the lexer: every read is bounds-checked
against the buffer end, with the check structured so the hot loop pays
for it once per token, not once per byte, e.g. by sentinel padding past
EOF that is never emitted as a token).

### 5.3 Keyword recognition under trilingual 1:1:1

The keyword set exists three times (English, Bangla script, Banglish), so
the table is ~3× a monolingual language's, with mixed encodings. Budget
rules:

- Keyword lookup happens **once per identifier-shaped token**, after
  scanning its full extent — never per byte, never by trying each language
  in sequence with separate scans.
- Dispatch is by (length, first byte/code point) into a small candidate
  set, then exact byte comparison. A general-purpose hash map with
  per-lookup hashing of the whole identifier is acceptable only if
  measurement shows it inside budget; a perfect-hash or trie is a
  post-bootstrap optimisation, adopted on evidence, not on fashion.
- All three languages' keywords live in **one** table keyed the same way,
  so no language pays an extra probe. Bangla-script entries are stored as
  their UTF-8 bytes and compared as bytes — no decoding during lookup.
- Identifiers that merely start with a keyword (`letx`, and its Bangla /
  Banglish equivalents) must lex as one identifier; the length dispatch
  makes this structural, and tests pin it (§7).

### 5.4 Spans without per-byte bookkeeping

Tokens record byte offset and length. Line/column are **derived lazily**
from a line-start table built during the whitespace skip (one entry per
newline — cheap, and only paid on lines, not bytes), and resolved only
when a diagnostic or later phase asks. Per-token line/column updates in
the hot loop are prohibited by this budget unless measurement proves them
free. (This is one of the equivalent-work deltas vs `go/scanner` that
§6.3 forces into the open.)

### 5.5 Deferred optimisations (named, so they are not smuggled in)

SIMD whitespace/identifier scanning, parallel lexing, incremental
re-lexing, perfect hashing, and branchless classification tricks are all
**post-bootstrap**, each requiring: a profile showing the lexer above its
§3.3 share, a before/after measurement under §6, and a correctness suite
green before and after. The assembly bootstrap seed (charter rule 5) makes
premature cleverness doubly expensive: every trick must be written,
reviewed, and later re-expressed in self-hosted Pirbaba.

## 6. Measurement method

The protocol that turns §3 from targets into verdicts. A result not
produced this way does not count toward acceptance.

### 6.1 Corpus

- Corpora A–E (§2) are checked into the repo with a manifest: file list,
  byte counts, token counts (once a reference lexer exists), and how each
  file was produced. Synthetic corpora are generated by a checked-in
  generator with a fixed seed; hand-written files are labelled as such.
- Minimum size: each corpus ≥ 4 MiB total (repeated concatenation of
  smaller files is permitted if labelled, since cache behaviour differs
  from many distinct files — report which).
- The Go comparison corpus is the same programs transliterated to Go
  syntax with identical token structure as far as the grammars allow;
  every unavoidable divergence (semicolons, keywords with no analogue)
  is listed in the report.

### 6.2 Harness

- A dedicated benchmark binary (not the compiler CLI) that: reads the
  corpus once, then lexes it repeatedly in-process, so process start and
  file I/O are excluded from lexer throughput and reported separately.
- The token stream is consumed by a checksum sink (e.g. XOR/fold of kind +
  span) whose value is printed, so the work cannot be optimised away and
  two runs can be verified to have produced identical tokens.
- Warm-up runs (≥ 3) discarded; ≥ 15 timed runs; report **median** and
  p95, never best-of-N alone. Report machine (CPU model, core count, RAM),
  OS, compiler/assembler versions, and exact commands. Pin to one core
  where the OS allows; note CPU frequency scaling state if known, and
  never compare numbers across machines as if they were one machine.
- Timing uses a monotonic clock; per-run bytes and tokens are counted by
  the harness, not assumed from the manifest.

### 6.3 Equivalent-work checklist (must accompany every comparison)

For each lexer in the comparison, state yes/no: span recorded per token;
line/column maintained; comments collected vs skipped; semicolon (or
equivalent) insertion; literal values decoded vs sliced; error recovery
active; identifier interning. A comparison with unmatched rows is
published only with the mismatch stated in the headline, not a footnote.

### 6.4 Reporting

Every benchmark report records: date, commit hash, corpus manifest hash,
machine, commands, raw per-run times, median/p95 MiB/s and tokens/s per
corpus, the §6.3 checklist, and the verdict against each §3 tier
(floor/target/stretch: met / not met / not measured). "Not measured" is a
valid and expected entry until the lexer exists. Reports are appended to
§8 or a linked log — never edited retroactively to look better; a wrong
report is corrected by a new entry that references it.

### 6.5 Regression gate

Once a baseline measurement exists: a change that regresses median
throughput by > 5% on any corpus A–D, under §6.2 on the same machine,
blocks merge unless the change is a correctness fix, in which case the
regression and its cause are recorded and a follow-up is filed. Perf
gates run on demand / nightly, not as a flaky per-commit CI timing test;
correctness tests (§7) run always.

## 7. Correctness tests (perf is void without them)

A fast wrong lexer meets no budget. Minimum suite before any throughput
number is quoted:

1. **Golden token streams**: checked-in source → expected token list
   (kind + span + slice text) for each corpus class, including every
   keyword in all three languages.
2. **Trilingual equivalence**: the same program in English, Bangla script,
   and Banglish lexes to the same token-kind sequence (spans will differ;
   kinds and structure must not). This is charter rule 1 made testable.
3. **Boundary cases**: empty file; file with only whitespace/comments;
   token ending exactly at EOF; multi-byte character split by EOF;
   unterminated string/comment; invalid UTF-8 at start/middle/end;
   maximal identifiers; keyword-prefix identifiers (§5.3) in all three
   languages; numbers at literal-syntax edges.
4. **Fuzzing**: random and mutated inputs must terminate, never read out
   of bounds, and produce either tokens or diagnostics — with the §5.1
   O(n) guarantee spot-checked by timing pathological inputs (corpus E).
5. **Checksum stability**: the §6.2 sink value for each corpus is pinned;
   a change to it without a corresponding golden-stream change is a bug
   until proven otherwise.

## 8. Acceptance criteria

### 8.1 C / Rust / Go criteria (charter mapping)

| Reference | What it governs here | Criterion for the lexer |
|---|---|---|
| **Go** (compile fast) | Lexer throughput + compile-time share | §3.1 Target tier on corpora A–C **and** ≥ 0.8× Go scanner under §6 with the §6.3 checklist matched or mismatches headlined; lexing ≤ 15% of compile time once measurable (§3.3) |
| **C** (fast as C, gcc -O2) | Ceiling check, not the v1 bar | A straightforward C reference lexer (`gcc -O2`, same algorithm, same equivalent work) is benchmarked once to learn the headroom. Pirbaba need not beat it at v1; the gap must be **known and reported**, and any gap > 2× requires a written explanation (algorithm, assembly constraints, or measurement error) before v1 sign-off. Runtime speed of compiled programs vs C is a separate budget, not this document |
| **Rust** (memory-safe) | Safety properties, not speed | No out-of-bounds read/write, no use of uninitialised memory, no crash on any fuzz input (§7.4); all buffer access bounds-checked or sentinel-guarded (§5.2) with the argument written down; any future `unsafe`-equivalent escape in the lexer is explicit, minimal, and reviewed — speed never silently trades away rule 3 |

### 8.2 Done means

The lexer performance budget is **met** when, in one §6.4 report on a named
machine at a named commit: correctness suite §7 is green; corpora A–C meet
the §3.1 Target tier; the Go comparison meets §3.2 Target with its
checklist published; allocation budget §3.4 is verified (allocation count
reported, zero per token); and every unmet or unmeasured line is listed as
such. Meeting the Floor but not the Target is reported as exactly that —
"floor met, target not met" — not rounded up to success.

### 8.3 Explicitly not acceptance

- A throughput figure with no corpus, machine, or equivalent-work statement.
- Best-of-N timing, warm-cache-only timing presented as cold, or I/O
  excluded/included without saying which.
- Beating Go on corpus C (skip-heavy) while losing on A, headlined as
  "faster than Go".
- Any number produced before the §7 suite exists. Correctness first,
  then speed, then claims — in that order, every time.

## 9. Measurement log

| Date | Commit | Machine | Corpus | Result | Verdict |
|---|---|---|---|---|---|
| — | — | — | — | *No measurements yet. Lexer unimplemented.* | Not measured |

*Append rows per §6.4. Do not edit past rows.*
