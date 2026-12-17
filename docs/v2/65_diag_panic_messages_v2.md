# 65 — Runtime Panic Messages (Trilingual) v2

Status: **SPEC ONLY — UNIMPLEMENTED.** Worker 65/100, Pirbaba restart v2.
Repo state at writing: `~/workspace/pirba` contains only `CHARTER.md`,
`README.md`, and empty `asm/ bench/ docs/ tests/` directories. There is no
compiler, no runtime, no panic handler, and no test in this repo that emits
any message below. Nothing here is verified, measured, or user-approved.
Wording — especially Bangla and Banglish — needs the user's verdict before
it is frozen.

Charter hooks: (1) trilingual 1:1:1, no subset; (2) fast as C, measured;
(3) memory-safe as Rust; (4) compile fast as Go, measured.

## 1. Scope

In scope — exactly four runtime panic classes, in all three languages:

| Code   | Class    | Trigger (safe code)                                   |
|--------|----------|-------------------------------------------------------|
| `P001` | assert   | `assert(cond)` / `assert(cond, "msg")` with cond false |
| `P002` | overflow | signed/unsigned integer arithmetic out of type range   |
| `P003` | div0     | integer division or remainder by zero                  |
| `P004` | bounds   | index outside `0 <= index < len`                      |

Out of scope for this slice (named so they are not silently absorbed):
compile-time diagnostics, `unreachable`, stack-overflow, out-of-memory,
explicit user `panic("msg")` (needs its own slice; it must reuse this
format when it lands), backtrace rendering, and panic recovery
(`catch`/`recover`-style). Until a recovery design exists, a panic is
terminal: the process prints and exits. It never resumes.

Sub-cases that belong to the four classes, not new classes:

- `P002`: `+ - *`, unary negation of the minimum value (e.g. `-i64::MIN`),
  `abs(i64::MIN)`, shift amount `>=` bit width or negative, and
  `MIN / -1` (quotient overflow — reported as `P002`, not `P003`).
- `P003`: `/` and `%` with divisor zero. Float division by zero is
  **not** a panic (IEEE inf/NaN), matching Rust/Go.
- `P004`: array, slice, and string byte/char indexing; negative index
  where the index type is signed; `index == len`; any index into an
  empty collection.
- `P001`: with and without a user message; the failed expression's
  source text is shown when available.

## 2. Safety semantics (what must panic, in every build mode)

These are semantics first, messages second. A beautiful message for a
check the optimiser deleted is worthless.

1. **Always checked in safe code.** Overflow, div0, and bounds checks
   fire in optimised builds exactly as in debug builds. This is
   deliberately stricter than Rust (overflow checks off by default in
   release) and C (overflow/div0/bounds are undefined behaviour, often
   a bare `SIGFPE`/`SIGSEGV`). Pirbaba's charter says memory-safe as
   Rust; silently wrapping arithmetic is a correctness hole, so the
   default is checked. Explicit escape hatches (`wrapping_add` etc.,
   unchecked indexing inside `unsafe`) are other slices; when they
   land, they — and only they — may skip the check, and the skip must
   be visible in the source.
2. **`assert` is never stripped.** No `-O` level, no `NDEBUG`-style
   flag removes `assert`. If a debug-only assert is ever wanted, it is
   a differently named builtin in all three languages, not a mode of
   this one.
3. **No hardware trap leaks.** The compiler emits an explicit test
   before `idiv` and before the load/store, so the user sees `P003` /
   `P004`, never a raw `SIGFPE` / `SIGSEGV` with no message. Hardware
   traps are a bug in the compiler, not a panic class.
4. **Check elimination only by proof.** The optimiser may remove a
   check only when it proves the panic unreachable (range analysis,
   dominating check, constant folding). "Probably fine" is not proof.
   This is where C-speed is won back honestly (see §8).
5. **Constant cases are compile errors, not panics.** `1 / 0`,
   `assert(false)`, constant index into a constant-length array: the
   compiler rejects them at compile time (diagnostic slice). If such a
   case reaches runtime anyway (e.g. via `unsafe` or FFI), the runtime
   message below still applies.

## 3. Message format

One panic = three lines maximum on **stderr**, nothing on stdout:

```
panic[P003]: division by zero: 10 / 0
  at src/main.prr:12:9
  note: check the divisor before dividing
```

Rules:

- **Line 1 (header):** `<head>[<code>]: <what>: <facts>`. The code
  (`P001`–`P004`) is language-independent and grep-stable; scripts and
  tests match on the code, never on translated prose.
- **Line 2 (location):** `  at <file>:<line>:<col>` — two-space indent,
  path as given to the compiler, 1-based line/col, col counted in
  Unicode scalar values (not bytes) so Bangla source lines up.
  The word `at` is translated (table §4); the path/numbers are not.
- **Line 3 (note, optional):** one short hint, only where a hint is
  genuinely actionable (§4). No note is better than filler. For
  `P001` with a user message, the user message replaces the note:
  `  message: <user text verbatim>`.
- **Facts are never translated:** numbers, operators (`+ / %`),
  identifiers, file paths, type names (`i64`, `u8`) and the failed
  assert expression are printed verbatim in every language. Digits are
  ASCII `0-9` in all three languages (machine-parseable, matches source
  literals); Bangla digits are not used in panic output. This is a
  decision for the user to overrule, recorded here so it is one.
- **Exit code 101** for every panic class (Rust's convention; distinct
  from normal `0`, user `exit(1)`, and shell signal deaths `128+n`).
  The process exits via `_exit`-equivalent after writing; it does not
  raise `SIGABRT`, so no core dump by default and no shell
  "Aborted (core dumped)" noise hiding our message.
- **stdout is flushed before the panic message** if the runtime buffers
  it, so program output and panic stay in causal order when both go to
  a terminal. The panic itself never writes to stdout.
- **No colour, no emoji, no box-drawing** in v2 panic output. Plain
  UTF-8 text that survives redirection to a file or CI log unchanged.
  (Colour is a later, opt-in slice; it must not change the text.)
- **Backtrace:** not in v2. A future `PIRBABA_BACKTRACE=1` may append
  frames *after* line 3; it must never alter lines 1–3, so golden
  tests keep passing.

## 4. Wording — the 1:1:1 table

Placeholders: `{expr}` assert source text, `{msg}` user message,
`{lhs} {op} {rhs}` the arithmetic as written, `{type}` integer type,
`{index}`, `{len}`, `{lo}..{hi}` valid range (`0..len-1`).
Every template must carry the same placeholders in all three languages
— that equality is mechanically checked (§7), not eyeballed.

### 4.1 Head and location words

| Slot     | English | Bangla (বাংলা) | Banglish          |
|----------|---------|----------------|-------------------|
| head     | `panic` | `প্যানিক`       | `panic`           |
| at       | `at`    | `স্থান`         | `sthan`           |
| note     | `note`  | `পরামর্শ`       | `poramorsho`      |
| message  | `message` | `বার্তা`      | `barta`           |

Note: Banglish head stays `panic` (the word Banglish speakers actually
type); if the user prefers `pyanik`, it changes in this table and in
one runtime string — that is the point of centralising wording here.

### 4.2 P001 — assert

| Lang     | Header template |
|----------|-----------------|
| English  | `panic[P001]: assertion failed: {expr}` |
| Bangla   | `প্যানিক[P001]: যাচাই মেলেনি: {expr}` |
| Banglish | `panic[P001]: jachai meleni: {expr}` |

With user message, line 3 is `message/বার্তা/barta: {msg}` (verbatim,
never translated — it is the programmer's own words). Without one, no
line 3: there is no generic hint for a failed assert.
If `{expr}` is unavailable (assert generated by a macro/builtin), the
header ends after the colon-less phrase: `assertion failed` /
`যাচাই মেলেনি` / `jachai meleni`. Never print a placeholder, `?`, or
an empty tail.

Example (Bangla source, Bangla message):

```
প্যানিক[P001]: যাচাই মেলেনি: বয়স >= ১৮
  স্থান src/main.prr:7:5
  বার্তা: ভোট দেওয়ার বয়স হয়নি
```

(`{expr}` and `{msg}` verbatim — including any Bangla digits the
programmer wrote. Only runtime-generated numbers are forced ASCII.)

### 4.3 P002 — overflow

| Lang     | Header template |
|----------|-----------------|
| English  | `panic[P002]: integer overflow: {lhs} {op} {rhs} is outside {type} range` |
| Bangla   | `প্যানিক[P002]: পূর্ণসংখ্যার সীমা ছাড়িয়ে গেছে: {lhs} {op} {rhs} {type} সীমার বাইরে` |
| Banglish | `panic[P002]: purnosongkhar sima chhariye geche: {lhs} {op} {rhs} {type} simar baire` |

Note line:

| Lang     | Note |
|----------|------|
| English  | `note: use a wider type, or wrapping arithmetic if wrap is intended` |
| Bangla   | `পরামর্শ: বড় ধরন ব্যবহার করুন, অথবা মোড়ানো হিসাব চাইলে wrapping ব্যবহার করুন` |
| Banglish | `poramorsho: boro dhoron bebohar korun, othoba morano hisab chaile wrapping bebohar korun` |

Unary cases (`-x`, `abs(x)`, shift): `{lhs} {op} {rhs}` becomes the
operation as written, e.g. `-(-9223372036854775808)`, `1 << 64`.
The values printed are the *operand* values, not a wrapped result —
printing the wrapped result would teach the wrong number.

### 4.4 P003 — division by zero

| Lang     | Header template |
|----------|-----------------|
| English  | `panic[P003]: division by zero: {lhs} {op} {rhs}` |
| Bangla   | `প্যানিক[P003]: শূন্য দিয়ে ভাগ করা যায় না: {lhs} {op} {rhs}` |
| Banglish | `panic[P003]: shunno diye bhag kora jay na: {lhs} {op} {rhs}` |

`{op}` is `/` or `%` as written; for `%` the English/Bangla/Banglish
verb stays "division/bhag" (remainder-by-zero is the same mistake;
a separate wording would be a subset-by-stealth). Note line:

| Lang     | Note |
|----------|------|
| English  | `note: check the divisor is not zero before dividing` |
| Bangla   | `পরামর্শ: ভাগ করার আগে ভাজক শূন্য কিনা যাচাই করুন` |
| Banglish | `poramorsho: bhag korar age bhajok shunno kina jachai korun` |

### 4.5 P004 — index out of bounds

| Lang     | Header template |
|----------|-----------------|
| English  | `panic[P004]: index out of bounds: index {index}, length {len}, valid {lo}..{hi}` |
| Bangla   | `প্যানিক[P004]: সূচক সীমার বাইরে: সূচক {index}, দৈর্ঘ্য {len}, বৈধ {lo}..{hi}` |
| Banglish | `panic[P004]: suchok simar baire: suchok {index}, doirgho {len}, boidho {lo}..{hi}` |

Empty collection (`len = 0`): there is no valid range, so the tail
changes in all three languages (same fact, same position):

| Lang     | Tail |
|----------|------|
| English  | `valid: none (empty)` |
| Bangla   | `বৈধ: কিছুই নয় (খালি)` |
| Banglish | `boidho: kichhui noy (khali)` |

No note line for `P004` — header already carries index, length, and
valid range; a hint would repeat it. Negative index prints as-is
(`index -1`); never reinterpreted as a huge unsigned value.

### 4.6 Glossary (one concept, one word per language)

| Concept    | English   | Bangla     | Banglish     |
|------------|-----------|------------|--------------|
| assertion  | assertion | যাচাই       | jachai       |
| overflow   | overflow  | সীমা ছাড়িয়ে | sima chhariye |
| integer    | integer   | পূর্ণসংখ্যা  | purnosongkha |
| division   | division  | ভাগ         | bhag         |
| zero       | zero      | শূন্য        | shunno       |
| index      | index     | সূচক        | suchok       |
| length     | length    | দৈর্ঘ্য      | doirgho      |
| valid      | valid     | বৈধ         | boidho       |
| range      | range     | সীমা         | sima         |
| empty      | empty     | খালি         | khali        |

Future diagnostics must reuse these words; inventing a synonym in a
later slice breaks 1:1:1 learnability even if each message is
individually correct.

## 5. Language selection

Precedence, highest first:

1. `--lang en|bn|banglish` flag to the compiled program if the program
   forwards runtime flags (runtime-flag syntax is another slice; the
   precedence slot is reserved here).
2. Environment `PIRBABA_LANG=en|bn|banglish`.
3. The dominant source language of the file containing the panicking
   line, recorded by the compiler in the binary (a Bangla program
   panics in Bangla with zero configuration — this is the default that
   makes trilingual real instead of decorative).
4. English.

Invalid value (`PIRBABA_LANG=xx`): fall back to rule 3/4 silently on
the panic path — a panic handler must never itself error, warn, or
allocate while reporting. (A startup-time warning is allowed later;
it is not part of the panic.) Selection is resolved once at process
start and cached in one byte; the panic path reads the byte and picks
a string table. All three tables are embedded in every binary: they
are a few hundred bytes, and embedding all three is what makes
runtime switching and rule 3 possible. Stripping unused languages is
an explicit opt-in flag later, never the default, because a stripped
binary silently breaks 1:1:1 for whoever runs it.

## 6. Runtime design (assembly bootstrap)

- **One handler:** `__pirbaba_panic(code, facts_ptr, file, line, col)`
  in the asm runtime. Generated code for a failed check loads the code
  and facts and jumps here; the check sites themselves contain no
  strings. Cold path: handler and tables live in a cold section so
  they do not pollute the instruction cache of hot code.
- **No allocation, no libc formatting.** Handler formats integers into
  a fixed stack buffer and issues `write(2, ...)` syscalls directly.
  It must work when the heap is corrupt/exhausted — that is precisely
  when panics matter. No `printf`, no locale lookup at panic time.
- **Re-entrancy guard:** a static `panicking` byte. If the handler is
  entered again (bug in handler, signal during panic), it writes only
  the minimal line `panic[P000]: panic during panic` (plus Bangla /
  Banglish equivalents from the same table mechanism) and exits 101.
  `P000` exists solely for this; it is not a fifth user class.
  Bangla: `প্যানিক[P000]: প্যানিকের মধ্যেই আবার প্যানিক`;
  Banglish: `panic[P000]: panic-er moddhei abar panic`.
- **Facts struct:** fixed layout per class (assert: expr ptr/len, msg
  ptr/len or null; overflow/div0: lhs, rhs, op byte, type tag;
  bounds: index, len). Compiler and runtime agree on this layout in
  one shared definition — a mismatch here prints garbage numbers,
  which is worse than no numbers.
- **String tables:** three parallel tables indexed by message id,
  generated from a single source table (this document's §4, transcribed
  once into a data file when implementation starts) so a missing
  translation is a build error, not a runtime surprise. Hand-maintaining
  three separate asm string blocks is forbidden by this spec: they
  *will* drift.

## 7. Tests (to be written with the implementation; none exist yet)

Golden-file tests: program + `PIRBABA_LANG` → exact stderr bytes +
exit code. Minimum matrix:

1. **Core 12:** each of P001–P004 × {en, bn, banglish}, byte-exact.
2. **Sub-cases (en + one of bn/banglish each, rotating):** assert
   without message; assert without expr; overflow `+ - *`, `-MIN`,
   `MIN / -1` (must be P002), shift `<< 64`; `% 0`; bounds
   `index == len`, `index = -1`, empty collection, string index.
3. **Optimised build:** the whole matrix rerun at the highest
   optimisation level — proves §2.1/§2.2 (checks not stripped).
4. **Stream/exit discipline:** stdout captured separately and asserted
   free of panic text; exit code exactly 101; no signal death
   (test harness distinguishes exit 101 from `SIGFPE`/`SIGABRT`).
5. **Language selection:** env overrides source language; invalid env
   falls back; Bangla-source program with no env panics in Bangla;
   Banglish-source likewise.
6. **Placeholder parity (mechanical):** a checker extracts `{...}`
   placeholders from the three tables and fails the build unless the
   multiset per message id is identical across languages, every id
   exists in all three, and every string is valid UTF-8.
7. **Verbatim facts:** assert expr / user message containing Bangla
   digits, `%`, `{`, newline-free punctuation — printed byte-identical
   (no format-string interpretation of user text).
8. **Panic-during-panic:** fault-injection test (test-only hook) →
   `P000` line, exit 101, no hang, no recursion.

## 8. Acceptance criteria

This slice is done only when all of these hold, with evidence:

- [ ] All §7 tests pass in debug **and** optimised builds; output
      shown, not summarised from memory.
- [ ] Placeholder-parity checker runs in the normal build/test path
      and demonstrably fails when a translation is deleted (negative
      test).
- [ ] User has approved (or corrected) every Bangla and Banglish
      string in §4. Until then wording is provisional, however green
      the tests are — the user's eyes are the gate for language.
- [ ] No panic path allocates or calls libc formatting (checked by
      inspecting the handler, and by a test with heap exhaustion if
      the runtime supports forcing it).
- [ ] Binary size cost of the three tables + handler measured and
      reported in bytes.
- [ ] §9 measurements reported with numbers; no speed claim without
      them.

## 9. C / Rust / Go comparison criteria

Comparison is on criteria, measured the same way for all four where
measurable. Targets below are **proposed gates for the user to ratify**,
not results — nothing has been measured.

| Criterion | C (gcc -O2) | Rust | Go | Pirbaba requirement |
|---|---|---|---|---|
| Overflow/div0/bounds behaviour | UB; often silent wrap or `SIGFPE`/`SIGSEGV`, no message | Panic w/ location; overflow unchecked in release by default | Panic w/ goroutine stack dump | Always panic, all modes (§2); message + location, no stack dump by default |
| Assert stripped by optimisation | Yes (`NDEBUG`) | `assert!` no; `debug_assert!` yes | No builtin assert | Never (§2.2) |
| Exit on panic | `abort` → SIGABRT | 101 | 2 | 101, no signal |
| Message language | English (libc) | English | English | en = bn = banglish, same facts |
| Check overhead, hot loop | Zero (no checks) | Bounds checks, usually hoisted/eliminated | Bounds checks, BCE in compiler | Measured vs gcc -O2 geomean; proposed gate: ≤1.05× on check-heavy microbench where elimination is provable, honest number reported where it is not |
| Panic-path cost | n/a | Unwinding machinery | Runtime + stack trace | Cold, allocation-free, direct `write(2)`; binary-size delta reported |
| Compile-time cost of tables | n/a | n/a | n/a | Table generation must not measurably slow compile vs Go baseline on same-size program; measured, reported |

Benchmark method when implemented: microbenchmarks where checks are
(a) provably eliminable, (b) hoistable, (c) genuinely per-iteration
(data-dependent index/arithmetic). Report each class separately —
a single geomean hiding class (c) would be exactly the volume-over-
truth failure this restart exists to avoid. Compile time measured
end-to-end on the same programs vs `go build` and `rustc -O`.

## 10. Open questions for the user

1. Bangla/Banglish wording in §4 — approve or correct, especially
   `প্যানিক` vs a pure-Bangla head word, and Banglish `panic` vs `pyanik`.
2. ASCII digits in runtime numbers (§3) — keep, or Bangla digits when
   the message language is Bangla?
3. Exit code 101 — keep Rust's convention?
4. Overflow always-checked even in optimised builds (§2.1) — this is
   the safety/speed trade at the heart of the charter; confirm.
5. Note lines (§4.3/§4.4) — helpful for a learner, or noise for a pro?
   Keep, shorten, or drop?

## 11. Honest state

Unimplemented. No code, no tests, no measurements, no approved wording.
This document is the contract the implementation will be judged
against; it is not evidence that any of it works.
