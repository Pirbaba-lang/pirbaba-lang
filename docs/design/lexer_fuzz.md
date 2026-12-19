# 09 — Lexer Fuzzing Plan (v2)

> **Status: SPEC / DESIGN ONLY — UNIMPLEMENTED.**
> No lexer, fuzz harness, corpus, dictionary, or CI/local fuzz job exists in
> this repository yet. Nothing in this document is a claim that any test has
> run or passed. Every number below is a *target or gate to be measured*,
> not a measured result.
>
> Charter anchors (`CHARTER.md`): (1) trilingual 1:1:1 — English = Bangla
> script = Banglish, no subset; (2) fast as C, measured, no claim without
> numbers; (3) memory-safe as Rust; (4) compile fast as Go, measured;
> (5) assembly-written bootstrap seed, self-hosting endgame;
> (6) accurate over volume.

---

## 1. Purpose

The lexer is the first code to touch untrusted input: every `.prr` file,
including malformed, truncated, adversarial, and accidentally-corrupted ones.
Fuzzing it must prove, continuously and with evidence, that:

1. **It never crashes** on any byte sequence.
2. **It never hangs** — every input terminates within a bounded budget.
3. **It never corrupts memory** — no out-of-bounds read/write, no use of
   uninitialized data, no unbounded allocation driven by input length alone
   beyond a stated linear bound.
4. **Tokenisation is faithful** — tokens round-trip to the source, spans are
   exact, and no input byte is silently dropped or double-counted.
5. **Trilingual equivalence holds under fuzzing** — the English, Bangla-script,
   and Banglish spellings of the same program lex to the *same* token stream
   (same kinds, same structure), differing only in span/lexeme text.
6. **Diagnostics are safe and stable** — malformed input yields diagnostics
   (in the selected language), never a panic, abort, or garbage output.

## 2. Scope and non-goals

### In scope

- Byte-level fuzzing of the lexer entry point (`bytes -> tokens + diagnostics`).
- Structure-aware (grammar/token-aware) fuzzing of near-valid programs.
- Metamorphic fuzzing: trilingual equivalence, whitespace/comment insertion,
  newline-style and BOM variation, Unicode normalisation variation.
- Corpus design, seed curation, dictionary, minimisation, regression corpus.
- Performance guardrails for the lexer under fuzz inputs (throughput,
  worst-case/pathological inputs), measured against the C/Go criteria in §11.

### Out of scope (owned by other slices)

- Parser/AST, type-checker, codegen fuzzing (later slices; this plan only
  guarantees the token stream they consume is well-formed).
- The canonical keyword/type/builtin registry itself. This plan *consumes*
  that registry; until it exists, keyword examples here are **illustrative
  placeholders**, not language decisions.
- Editor/LSP incremental lexing (re-lexing after edits). Noted as future work
  in §13; do not design the v1 harness around it.
- Deciding the surface syntax (string escapes, comment forms, number formats).
  Where this plan needs an example, it states the assumption explicitly so it
  can be corrected when the syntax slice lands.

## 3. Dependencies and assumptions

| # | Dependency / assumption | If absent or changed |
|---|---|---|
| D1 | A lexer entry point callable in-process with `(bytes, length) -> result`, no file I/O, no global mutable state that leaks between calls | Harness falls back to CLI subprocess fuzzing (slower; see §6.3). Global-state leakage is itself a bug to file. |
| D2 | Canonical trilingual registry: each keyword/type/builtin has exactly one English, one Bangla-script, one Banglish spelling, mapping to one token kind | Equivalence fuzzing (§8) cannot run; byte/structure fuzzing still can. |
| D3 | Token model: every token carries `kind`, `start`, `end` (byte offsets), and either the lexeme or enough to recover it from source | Round-trip oracle (§7.3) must be redesigned. |
| D4 | Trivia policy decided: whitespace/comments are either tokens, attached trivia, or skipped-with-spans recorded | Round-trip definition (§7.3) picks the matching variant; "silently dropped" is not an acceptable variant. |
| D5 | Source encoding policy decided (assumed: UTF-8, invalid sequences are diagnostics, never crashes) | If another encoding is chosen, §5.4 corpus categories change, invariants do not. |
| D6 | Diagnostics carry a stable code + span, with message text localised EN/BN/Banglish | Diagnostic oracle (§7.5) checks codes/spans only until localisation lands. |

**Assumed token kinds (illustrative, to be replaced by the real registry):**
identifiers, keywords (one kind per keyword, language-independent), integer /
float / string / char literals, operators and punctuation, line/block comments
(if trivia), end-of-file, and an explicit `Error`/`Invalid` token or diagnostic
for unlexable spans. The `Error` path is a first-class fuzz target, not an
afterthought.

## 4. Threat model — what fuzzing must catch

1. **Memory errors in hand-written assembly** (bootstrap seed): buffer overrun
   at buffer boundaries, off-by-one on final byte, reading past end on
   truncated multi-byte UTF-8, integer overflow in offset/length arithmetic
   on huge inputs.
2. **Non-termination**: a state that consumes zero bytes and loops (classic:
   unrecognised byte not advanced past; unterminated string/comment rescan;
   error-recovery loop).
3. **Quadratic blow-up**: rescanning from token start, unbounded lookahead,
   comment/string scanning that restarts — a hang in practice on large files
   and a compile-speed (Go criterion) failure.
4. **Span corruption**: overlapping, out-of-order, out-of-bounds, or
   non-monotonic spans; spans splitting a UTF-8 sequence or a grapheme in a
   way downstream code cannot handle.
5. **Silent data loss**: bytes skipped without token/trivia/diagnostic —
   breaks round-trip, formatter, and error reporting.
6. **Trilingual divergence**: a spelling recognised in one language but not
   another; Bangla keyword lexed as identifier (or vice versa); Banglish
   spelling colliding with a user identifier in a way English does not;
   Bengali digits accepted in one position but not the equivalent position.
7. **Unicode edge cases**: combining marks, ZWJ/ZWNJ, bidi controls, BOM,
   overlong/invalid UTF-8, surrogates encoded in UTF-8, NUL bytes,
   unpaired quotes, CRLF/CR/LF mixes.
8. **Diagnostic unsafety**: formatting a diagnostic crashes, emits invalid
   UTF-8, echoes unbounded input (log flooding), or leaks uninitialised bytes.

## 5. Corpus design

### 5.1 Layout (proposed, not yet created)

```
tests/fuzz/lexer/
  corpus/            # seed inputs, checked in, small and curated
    valid/           # minimal valid programs, one feature each
    trilingual/      # EN / BN / Banglish triples of the same program
    edge/            # boundary cases from §5.4
    invalid/         # known-bad inputs with expected diagnostic codes
  regression/        # minimised former crashers/hangs, one file per bug,
                     # named by issue/date; NEVER deleted, only added
  dictionary.txt     # fuzzer dictionary: keywords x3 languages, operators,
                     # comment/string delimiters, escape sequences
  harness/           # fuzz target(s) + oracle checks (§6, §7)
  README.md          # how to run, budgets, how to add a regression case
```

Rules: seeds are **small** (target ≤ 1 KiB each, most ≤ 200 B), **named by
what they exercise**, and **deduplicated by coverage**, not by filename.
Generated/mutated corpus from a run is *not* checked in wholesale; only
minimised, coverage- or bug-justified cases are promoted into `corpus/` or
`regression/`.

### 5.2 Seed categories — valid

- Empty file; whitespace-only; comment-only (each comment form).
- One minimal program per language (EN / BN / Banglish) exercising every
  keyword in the registry — generated *from* the registry once D2 lands, so
  a new keyword without a seed fails a completeness check.
- Every operator/punctuation token alone and adjacent to neighbours
  (`a+b`, `a++b`, `a+++b` style maximal-munch probes, adjusted to real syntax).
- Every literal form at boundaries: `0`, max/min integer spellings, leading
  zeros, digit separators if any, float exponents, empty string, string with
  every escape, char literal edge cases.
- Identifiers: ASCII, Bangla script, mixed script, with digits/underscores,
  longest plausible, single character, keyword-prefix identifiers
  (e.g. identifier that *starts with* a keyword spelling in each language).

### 5.3 Seed categories — trilingual triples

For each seed program `P`, store three files that are the same program in
English, Bangla script, and Banglish spellings. Triples are the seed stock
for equivalence fuzzing (§8). Minimum triple set: hello-world equivalent,
one program per control-flow construct, one per type/builtin group, one
diagnostic-triggering program per diagnostic code (same error, three
languages).

### 5.4 Seed categories — edge / adversarial

- Truncations: every seed cut at every byte offset (generated, not stored).
- Invalid UTF-8: lone continuation bytes, truncated sequences at EOF,
  overlong encodings, 5/6-byte sequences, UTF-8-encoded surrogates, `0xFF`,
  `0xFE`, embedded NUL.
- BOM at start, BOM mid-file, double BOM; CRLF, CR-only, LF, mixed, final
  line without newline, newline inside string/comment.
- Unterminated string, char, block comment (including nested-comment probes
  if nesting is specified either way); stray closing delimiters.
- Bangla-specific: combining vowel signs at identifier start, ZWJ/ZWNJ inside
  and at edges of identifiers and keywords, Bengali digits (০–৯) in literals,
  identifiers, and mixed with ASCII digits, NFC vs NFD forms of the same
  Bangla word, bidi control characters (U+202A–U+202E, U+2066–U+2069).
- Whitespace zoo: tab, vertical tab, form feed, NBSP, other Unicode spaces,
  zero-width space — each either trivia or diagnostic, never a crash, and
  the decision recorded per character.
- Size edges: 1-byte file, input exactly at internal buffer boundaries
  (to be set once buffer size is known: N−1, N, N+1), very long single token,
  very long line, many tiny tokens, deeply repeated comment/string openers.

### 5.5 Dictionary

Generated from the registry (D2): all keyword spellings in all three
languages, type/builtin names, operators, delimiters, escape sequences,
comment markers, plus Bangla digit strings and common identifier fragments.
Hand-maintained dictionaries rot; generation from the registry is the gate.

## 6. Harness design

### 6.1 Primary: in-process coverage-guided fuzzing

- One fuzz target: `fuzz_lexer(bytes) -> ()` that calls the lexer, then runs
  **all oracles in §7** on the result. A crash in an oracle is reported
  separately from a crash in the lexer (oracle bugs must not mask lexer bugs).
- Engine choice is an implementation decision to record when made
  (e.g. libFuzzer/AFL++-style coverage guidance, or a structure-aware
  generator per §6.2). Requirements, whichever engine: coverage feedback,
  dictionary support, per-input timeout, input-size cap, corpus minimisation,
  deterministic replay of a single input from file.
- Because the bootstrap is assembly, the harness must run the lexer under
  memory-error detection equivalent to ASan/UBSan for the host build
  (guard pages / poisoned redzones around input and output buffers at
  minimum; Valgrind-style checking as a slower second pass). "It didn't
  crash" without memory checking is **not** evidence of memory safety.
- Input buffer handed to the lexer is exactly-sized and followed by an
  inaccessible guard page where the platform allows, so read-past-end faults
  deterministically instead of reading harness memory.
- The harness enforces: per-input wall-clock timeout, allocation cap, and
  token-count sanity bound (§7.2). Violations are failures, not warnings.

### 6.2 Structure-aware generation

Byte mutation rarely produces valid Bangla keywords or balanced strings.
Complement it with a generator that emits token sequences from the registry
(valid and near-valid: random keywords in a randomly chosen language per
token, identifiers, literals, operators, trivia, plus deliberate corruptions:
drop a byte, duplicate a token, swap language mid-program, truncate).
Mixed-language programs are explicitly in scope: unless the language spec
forbids mixing, the lexer must handle a program that mixes EN/BN/Banglish
spellings token-by-token, and equivalence (§8) is defined per token.

### 6.3 Secondary: CLI black-box fuzzing

Fuzz the real binary end-to-end (file in → exit code/stdout/stderr) at lower
volume. Oracles: exit code is one of the documented set (never a signal),
no hang (timeout), stderr is valid UTF-8 and size-bounded, diagnostics
reference in-bounds spans. This catches integration bugs the in-process
harness cannot (file reading, argv, output formatting).

### 6.4 Determinism and replay

Same input + same build ⇒ byte-identical token stream and diagnostics.
Any nondeterminism (hash-order, uninitialised memory, address-dependent
output) found by double-running inputs in the harness is a bug. Every
failure must be replayable from the single saved input file with one
documented command.

## 7. Invariants (the oracles)

Checked on **every** fuzz input, valid or not. `n` = input length in bytes.

### 7.1 Never crash, never corrupt

- **I1.** Process exits normally / returns normally; no signal, abort, or
  panic path reachable from lexer input.
- **I2.** No memory error under the §6.1 memory checking: no OOB read/write,
  no use-after-free, no uninitialised read influencing output.
- **I3.** Output (tokens + diagnostics) contains no bytes copied from outside
  the input or from uninitialised memory; diagnostic text is valid UTF-8.

### 7.2 Never hang, bounded work

- **I4. Progress:** the lexer consumes ≥ 1 byte per step or terminates;
  equivalently, token+diagnostic count is `O(n)` with a stated constant
  (proposed bound: `≤ n + 1` tokens including EOF, since each non-EOF token
  or error span consumes ≥ 1 byte — to be confirmed against the real design).
- **I5. Time:** lexing completes within a per-input budget scaled to `n`
  (proposed: hard timeout in harness, plus a throughput floor in §11;
  pathological inputs from §5.4 must not be asymptotically worse than
  linear — verified by doubling tests: `time(2n) / time(n)` stays bounded).
- **I6. Memory:** peak allocation is `O(n)` with a stated constant; a small
  input cannot trigger a huge allocation (no length-prefix trust).

### 7.3 Token round-trip and span integrity

- **I7. Span sanity:** every span satisfies `0 ≤ start ≤ end ≤ n`; spans are
  in non-decreasing order and non-overlapping (trivia attachment per D4
  defined so this remains checkable).
- **I8. Coverage / no silent loss:** the union of token spans + trivia spans
  + error/diagnostic spans accounts for **every** input byte exactly once,
  except a BOM if the spec says it is consumed — and then that exception is
  explicit and tested. Concatenating the covered source slices in order
  reproduces the input byte-for-byte (modulo the stated BOM exception).
  This is the round-trip invariant: `concat(source[span] for span in spans)
  == source`.
- **I9. Lexeme fidelity:** for each token, `source[start:end]` equals the
  token's lexeme (or, for literals with a decoded value, the lexeme is the
  raw spelling and the decoded value is checked separately where defined).
- **I10. EOF discipline:** exactly one EOF token, at span `[n, n)` (or the
  documented equivalent), always last, even for empty/invalid input.
- **I11. Idempotence of re-lexing:** pretty-printing tokens by concatenating
  lexemes + trivia and re-lexing yields the same token kinds in the same
  order. (Follows from I8+I9 if maximal-munch is context-free at token
  boundaries; checked anyway because that assumption can break.)

### 7.4 Error handling

- **I12.** Every unlexable byte belongs to an `Error` token or a diagnostic
  span (no silent skip — same as I8, stated for the error path).
- **I13.** Error recovery resynchronises: after an error span, lexing
  continues and later valid tokens are still produced, unless the spec
  defines fail-fast — in which case exactly one diagnostic and EOF follow.
  Either behaviour is acceptable; *unspecified* behaviour is not.
- **I14.** Diagnostic count is bounded (`O(n)`, stated constant); one bad
  byte cannot produce unbounded diagnostics.

### 7.5 Diagnostics

- **I15.** Every diagnostic has a stable code, an in-bounds span, and a
  message in the selected language (EN/BN/Banglish) once D6 lands; message
  interpolation of source text is length-capped and UTF-8-safe (never splits
  a multi-byte sequence, escapes control/bidi characters).
- **I16.** Same input ⇒ same diagnostics (codes, spans, order) across runs
  and across the three UI languages (only message text differs).

## 8. Trilingual equivalence fuzzing

The charter's 1:1:1 rule is the feature most likely to rot silently, so it
gets a dedicated metamorphic oracle rather than spot checks.

### 8.1 Equivalence definition

Let `translate(P, L)` rewrite program `P` replacing every keyword/type/
builtin spelling with its spelling in language `L ∈ {EN, BN, Banglish}`
(identifiers, literals, operators, trivia unchanged), using the registry (D2).
Then for any `P`:

- **E1. Kind equivalence:** `kinds(lex(P)) == kinds(lex(translate(P, L)))`
  for all `L`, including `Error` tokens and EOF.
- **E2. Value equivalence:** decoded literal values and identifier texts are
  identical across languages (identifier text unchanged by construction;
  literal values must not depend on keyword language — and Bengali-digit vs
  ASCII-digit spellings of the same number, if both are legal, decode equal).
- **E3. Diagnostic equivalence:** diagnostic codes and their token-index
  positions are identical across languages; only message text and byte spans
  differ (spans differ legitimately because spellings have different byte
  lengths — compare by token index, not byte offset).
- **E4. No cross-language capture:** no spelling in any language lexes as an
  identifier when it is a keyword, and no user identifier in one language
  becomes a keyword after translation of surrounding code. Registry-level
  pre-check: the three spelling sets are pairwise disjoint and disjoint from
  each other under the identifier rules, or collisions are explicitly
  specified and tested.
- **E5. Mixed-language stability:** translating a *subset* of tokens (random
  per-token language choice) preserves E1–E3. This is the strongest form and
  the default fuzz mode.

### 8.2 How it is fuzzed

1. **Seed triples** (§5.3): assert E1–E3 on every checked-in triple in the
   normal test suite (fast, deterministic, no fuzzer needed).
2. **Generated programs** (§6.2): generate `P`, emit all three translations
   plus a random mixed version, lex all four, assert E1–E3/E5.
3. **Mutated triples:** mutate `P` at byte level, then translate the
   *tokenisable* parts where possible; where mutation breaks translation,
   fall back to invariants §7 only. (Mutating after translation in each
   language independently does **not** preserve equivalence and must not be
   asserted as if it did.)
4. **Registry completeness fuzz:** for every registry entry, lex its three
   spellings in isolation and in context (`x <spelling> y` shapes per kind);
   assert same kind. A registry entry missing a spelling, or a spelling
   lexing differently, fails the build. This makes "no subset" mechanical.
5. **Normalisation equivalence:** NFC and NFD forms of the same Bangla
   keyword/identifier lex to the same kind (or the spec explicitly rejects
   one form with a diagnostic — then assert that diagnostic in all three
   languages per E3). ZWJ/ZWNJ variants: same rule — either equivalent or
   explicitly diagnosed, never silently different.

### 8.3 Known hard cases to seed explicitly

- Banglish spellings that are also plausible identifiers or English words.
- Bangla keywords containing combining marks / conjuncts; keyword followed
  immediately by a combining mark or digit with no separator.
- Keyword as prefix of identifier in each language (`<keyword>x`,
  `<keyword>১`, `<keyword>_x` shapes).
- Case sensitivity: English/Banglish keywords in wrong case; Bangla has no
  case — equivalence must not depend on it.
- Bengali digits adjacent to ASCII digits and to identifiers.

## 9. Run modes and budgets (proposed gates, to be ratified)

| Mode | When | Budget (proposed) | Failure handling |
|---|---|---|---|
| Smoke | Every change, in the normal test suite | Regression corpus + seed triples + fixed-seed generated cases; seconds, deterministic | Blocks the change |
| Short fuzz | Every change or nightly, per project cadence | Fixed wall-clock (e.g. 10 min) or fixed exec count, whichever first; coverage reported | New crasher ⇒ minimised, filed, added to `regression/` |
| Long fuzz | Periodic campaign (e.g. weekly / pre-release) | Hours; corpus minimisation + coverage review after | Same; coverage plateau reviewed, seeds added for uncovered lexer states |
| Release gate | Before any release/tag | Long fuzz clean + regression corpus green + equivalence suite green | Blocks release |

Budgets are proposals until the first harness exists and real exec/sec is
measured; ratify them with numbers, per charter rule 2/4. No mode may be
described as "passing" in reports unless it actually ran, with exec count,
coverage, and duration stated.

## 10. Bug workflow

1. Save the failing input; minimise automatically (byte-level delta debugging
   preserving the failure class: crash / hang / invariant ID / equivalence).
2. Classify by invariant ID (I1–I16, E1–E5) — reports cite the ID, not just
   "fuzzer found a bug".
3. Add the minimised case to `regression/` **before** or **with** the fix;
   it must fail on the unfixed lexer and pass after.
4. Fix root cause (charter/house rule: no masking, no skipping the case).
5. Re-run: regression corpus, equivalence suite, and a short fuzz seeded
   with the new case to look for siblings.

## 11. Acceptance criteria — C / Rust / Go

The charter's three comparisons, made concrete for the lexer. **All are
unmeasured today**; each row states how it will be measured so the eventual
claim is checkable. Baselines must be named with versions and flags when
measured (e.g. `gcc -O2` per charter), on the same machine, same inputs.

### 11.1 Fast as C (runtime performance of produced code; lexer share)

The lexer itself is compiler-internal, so "fast as C" applies to it as:
lexing must not be the bottleneck that makes overall compile time
uncompetitive, and pathological inputs must not degrade it.

- **C1.** Lexer throughput (MB/s) measured on: (a) a large valid corpus in
  each language, (b) the §5.4 adversarial corpus, (c) fuzz-generated inputs.
  Reported per language — Bangla-script throughput must be reported
  separately, not hidden inside an English average.
- **C2.** No superlinear behaviour: doubling tests (I5) pass on string,
  comment, identifier, and error-recovery paths.
- **C3.** Comparison baseline recorded when measured (e.g. a reference C
  lexer or `gcc -O2`-built equivalent tokeniser over the same corpus);
  geomean reported per charter. Until then: **no speed claim**.

### 11.2 Memory-safe as Rust (safety)

- **R1.** I1–I3 hold across smoke + short + long fuzz (§9) under memory-error
  detection (§6.1). Zero known crashers/hangs/memory errors at release gate.
- **R2.** Every invariant I1–I16 and equivalence E1–E5 is checked by the
  harness on every input — safety is asserted by oracles, not assumed from
  "no crash observed".
- **R3.** Unsafe surface is explicit (charter rule 3): any lexer code path
  that bypasses bounds checks is listed, justified, and covered by a
  dedicated seed + fuzz dictionary entry. Fuzz coverage of those paths is
  reported, not assumed.
- **R4.** Resource bounds I4–I6, I14 hold under fuzzing: hostile input cannot
  force unbounded time, memory, tokens, or diagnostics.

### 11.3 Compile fast as Go (compile-time)

- **G1.** Lexing time as a share of total compile time measured on the valid
  corpus per language; budget proposed: lexer ≤ 10% of end-to-end compile
  time on representative programs (ratify with real numbers).
- **G2.** Absolute lexing latency on small files (the common edit-compile
  loop) measured and reported; no fixed startup cost that dominates tiny
  inputs (e.g. loading a huge table per invocation) without justification.
- **G3.** Fuzz inputs included in compile-time measurement: worst-case
  lexing time per byte on adversarial inputs is bounded and reported, so
  "fast compile" is not only a happy-path claim.

### 11.4 Overall acceptance for this slice

This slice is **done** (as a plan) when this document is accepted. The
*implementation* it describes is done only when **all** of the following are
evidenced with runs, not assertions:

- [ ] Harness (§6.1) + oracles I1–I16 implemented; smoke mode in test suite.
- [ ] Corpus (§5) checked in, dictionary generated from registry (D2).
- [ ] Equivalence suite E1–E5 (§8) green on triples + generated programs.
- [ ] Regression workflow (§10) demonstrated on at least one real or
      deliberately injected bug (injected-bug drill proves the harness can
      actually fail — a harness that has never failed proves nothing).
- [ ] Short-fuzz run completed with exec count, coverage, duration reported;
      zero open crashers/hangs.
- [ ] C1–C3, R1–R4, G1–G3 measured and reported with baselines, or explicitly
      deferred with reason. No unmeasured claim in any report.

## 12. Test matrix (summary)

| Layer | Inputs | Oracles | Mode |
|---|---|---|---|
| Unit seeds | `corpus/valid`, `corpus/edge`, `corpus/invalid` | Exact tokens / diagnostic codes | Smoke |
| Trilingual triples | `corpus/trilingual` | E1–E3 | Smoke |
| Registry completeness | Generated from registry | E4 + §8.2(4) | Smoke |
| Byte fuzz | Mutated seeds + dictionary | I1–I16 | Short / Long |
| Structure fuzz | Generated token programs | I1–I16, E5 | Short / Long |
| Equivalence fuzz | Generated + translated + mixed | E1–E5 | Short / Long |
| CLI fuzz | Mutated files via binary | §6.3 oracles | Short |
| Regression | `regression/` | Original invariant ID | Smoke, forever |
| Perf guard | Large valid + adversarial corpora | C1–C3, G1–G3, I5 | Per release |

## 13. Risks and open questions

1. **Registry does not exist yet (D2).** Equivalence fuzzing, dictionary
   generation, and completeness checks all block on it. Byte fuzzing does not.
2. **Assembly harness friction.** Coverage instrumentation and sanitizers are
   built for C/Rust/Go toolchains; for an assembly lexer, coverage may need
   manual basic-block counters or emulation-based coverage. Decide early —
   it shapes the harness. Guard-page + oracle checking (§6.1) works regardless.
3. **Trivia and round-trip definition (D4)** must be settled before I8 can be
   implemented; retrofitting round-trip after a formatter exists is painful.
4. **Unicode policy**: identifier character set, normalisation, ZWJ/ZWNJ,
   bidi controls, whitespace set. Each needs a spec decision; fuzzing then
   enforces it. Undecided ≠ untested: seed the cases (§5.4) and assert
   "diagnostic or token, never crash" until decided.
5. **Mixed-language programs**: allowed or forbidden? This plan assumes
   allowed at lexer level (E5). If forbidden, the *parser/spec* should say
   so and the lexer still must not crash on mixed input.
6. **Incremental lexing** for editors is future work; if adopted, it needs
   its own equivalence oracle (incremental result == full re-lex result).
7. **Fuzz compute budget**: who runs long fuzz, where, and how often is a
   project decision (§9 proposals). A plan nobody runs is not a gate.

## 14. Honest status

- Implemented: **nothing.** No lexer, harness, corpus, or dictionary exists.
- This document is the complete deliverable of slice 09 (v2): the plan,
  invariants, corpus design, equivalence oracle, and acceptance criteria
  above, ready to implement against once D1–D6 land.
- Next concrete step (for whoever picks this up): land the trilingual
  registry (D2) and token model (D3/D4), then build the §6.1 harness with
  oracles I1–I16 and the §8 equivalence checks, seeded from §5.
