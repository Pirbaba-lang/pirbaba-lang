# 18 — Parser Recursion / Depth Limits, Stack Safety, Adversarial Nesting (v2)

> **Status: SPEC ONLY — UNIMPLEMENTED.**
> As of this document, `~/workspace/pirba` contains no parser, no lexer,
> no AST, and no test harness for this slice. Nothing below is implemented,
> measured, or verified. Every limit, diagnostic, and criterion in this file
> is a *requirement for a future implementation*, not a description of
> existing behaviour. Do not cite this file as evidence that Pirbaba handles
> deep nesting today.
>
> Worker: RESTART 18/100, suffix `_v2`. Scope of this file only:
> recursion/depth limits, stack safety, adversarial nesting, graceful errors.

---

## 1. Why this slice exists

A recursive-descent parser turns input nesting directly into call-stack
depth:

```text
(((((((((( ... 1 ... ))))))))))
[[[[[[[[[[ ... ]]]]]]]]]]
!!!!!!...x        -----...x        f(f(f(f(...))))
a ? b : a ? b : a ? b : ...
type Box<Box<Box<Box<...>>>>
{ { { { { ... } } } } }
```

An adversary — or an innocent code generator, macro expansion, minified
file, or fuzz corpus — can supply millions of openers in a few megabytes.
If the parser recurses once per opener with no bound, the failure mode is
not a diagnostic. It is a stack-overflow segfault / abort, possibly after
partial output, with no span, no recovery, and (in an assembly bootstrap)
no runtime to catch it. That violates all three charter pillars at once:

| Charter pillar | How unbounded recursion breaks it |
|---|---|
| Fast as C | A crash is not fast; also, naive per-frame work (allocating, copying spans, formatting) makes deep-but-legal inputs quadratic or stack-hungry. |
| Memory-safe as Rust | Stack exhaustion is a memory-safety failure. Rust's answer is explicit limits + graceful diagnostics, never silent UB. Pirbaba must do at least that. |
| Compile fast as Go | Go's parser is famously forgiving of hostile input: it reports an error and keeps going. Crashing on the first deep file is the opposite. |
| Trilingual 1:1:1 | The depth diagnostic is a diagnostic like any other: it must exist in English, Bangla script, and Banglish with identical meaning, code, and span. No English-only error path. |

**Design goal in one line:** *No input, however deeply nested, may crash,
hang, or corrupt the compiler; legal nesting up to a documented limit
parses normally, and nesting past it produces one clear, trilingual,
span-accurate diagnostic and a clean non-zero exit.*

---

## 2. Definitions

### 2.1 Depth

**Depth** is the number of simultaneously-open recursive constructs on the
path from the root of the parse to the current token. It is a property of
the *parse tree being built*, not of file size or line count.

A construct **increments depth** when the parser enters it and **decrements
depth** when it leaves it, on *every* exit path (success, error, recovery).
Depth must never leak: after parsing `((1)) + ((2))`, depth returns to its
starting value between the two sub-expressions.

### 2.2 What counts toward depth

Every recursive entry point must be classified. Unclassified recursion is a
bug by definition (see §9, audit rule).

| Construct family | Examples | Counts? | Notes |
|---|---|---|---|
| Grouping / delimiters | `( … )`, `[ … ]`, `{ … }` in expression position | Yes, +1 each | The classic adversarial vector. |
| Blocks / statements | function body, `if`/`while`/`for` bodies, bare blocks, `match` arms | Yes, +1 each | Deep block nesting is rarer in real code, trivial to generate. |
| Prefix unary chains | `!!!x`, `---x`, `***p`, `&&&x`, `~~~x` | Yes, +1 each — or parse iteratively (§5.3) | A million `!` must not be a million frames. |
| Postfix chains | `a.b.c.d…`, `a[0][1][2]…`, `f()()()…` | Prefer iterative (§5.3); if recursive, +1 each | Left-associative chains are loops, not recursion. |
| Binary operator chains | `a+a+a+…`, `a=b=c=…`, `a?b:c?d:e…` | Left-assoc: iterative. Right-assoc / ternary: +1 each or explicit stack | Precedence climbing must not recurse per left operand. |
| Call / index / generic arguments | `f(g(h(…)))`, `Box<Box<Box<…>>>`, `Map<K, Map<K, …>>` | Yes, +1 per nesting level | Type nesting is as adversarial as expression nesting. |
| Type grammar | pointers `***T`, references, fn types `fn(fn(fn(…)))`, tuples, arrays `[ [ [ T ] ] ]` | Yes, +1 each | Types are parsed by (possibly) a separate entry point; same budget (§4.2). |
| Pattern grammar | nested tuple/struct/array patterns, `Some(Some(Some(…)))` | Yes, +1 each | Patterns recurse exactly like expressions. |
| String interpolation | `"${ "${ "${ … }" }"` if/when interpolation exists | Yes, +1 per level | Lexer↔parser re-entry is still recursion. If interpolation is not in the language, record that and delete this row — do not leave it ambiguous. |
| Nested comments | `/* /* /* … */ */ */` if block comments nest | Lexer depth, same mechanism | If comments do not nest, state so in the lexer spec; a run of `/*` is then just an unterminated comment, still graceful. |
| Macro / comptime expansion | expansion that re-enters the parser | Separate expansion-depth budget (§4.4) | Parser depth alone does not bound macro recursion. |
| AST consumers | type checker, constant folder, codegen, pretty-printer, AST destructor/free | Same AST-depth bound, enforced transitively (§6) | Bounding the parser but recursing unboundedly in codegen just moves the crash. |

### 2.3 Adversarial nesting

Input is **adversarial** for this slice if it is constructed to maximise
depth, frame size, or recovery work per byte, including:

1. Pure openers with no closers: `((((…` × 10⁶, EOF.
2. Balanced deep nesting: `(` × 10⁶, `1`, `)` × 10⁶.
3. Mixed delimiters: `([{([{…` and mismatched closers at depth.
4. Unary/postfix/operator floods: `!` × 10⁶, `a.` × 10⁶, `1+` × 10⁶.
5. Deep types / patterns / generics (above).
6. Deep-but-legal code near the limit, repeated many times in one file
   (tests that depth resets and that total work stays linear).
7. Many files / modules each near the limit (depth is per-parse, not global).
8. Depth combined with other errors: syntax error *at* maximum depth,
   unterminated string/comment at maximum depth, invalid UTF-8 at depth.
9. Whitespace/newline floods between openers (span/line tracking must stay
   O(1) amortised per token, not rescan).

---

## 3. Requirements (normative)

Keywords **MUST / MUST NOT / SHOULD / MAY** are used in the RFC-2119 sense.

### 3.1 Safety

- **R1.** The parser MUST NOT crash (segfault, abort, stack-overflow trap,
  illegal instruction, allocator corruption) on any byte sequence presented
  as source, at any depth, balanced or not.
- **R2.** The parser MUST NOT hang or take super-linear time in input size
  on adversarial nesting. Work before the depth error is reported MUST be
  O(depth-limit), not O(input-depth): once the limit is exceeded, the parser
  must not first scan/count the remaining million openers to "report how
  deep it was" in a way that delays or complicates the diagnostic. (It MAY
  count further openers cheaply if it can do so iteratively and in bounded
  time; it MUST NOT recurse to do so.)
- **R3.** Memory use on adversarial input MUST be bounded by
  O(depth-limit + input-size) with a small constant, and MUST NOT allocate
  per-opener heap objects before the limit check. Check first, allocate
  after (§5.2). A 10 MB file of `(` must not cause 10 M AST nodes.
- **R4.** Every recursive parse function MUST be depth-checked or provably
  iterative. There are no exceptions for "this one is shallow in practice."
- **R5.** The same bound MUST protect every later recursive AST walk
  (resolve, typecheck, const-fold, codegen, print, free/drop) — either by
  inheriting the parser's AST-depth guarantee and documenting the frame
  budget, or by carrying its own explicit stack / depth check (§6).
- **R6.** Depth accounting MUST be exception/error-path safe: unwinding via
  error return, `longjmp`-style recovery, or panic-equivalent MUST restore
  or discard the counter consistently. A recovered parse must never run
  with a corrupted (inflated or negative) depth. Depth MUST NOT underflow;
  decrementing at zero is an internal bug and must be caught in debug builds.

### 3.2 Limits

- **R7.** There MUST be a documented default depth limit, high enough that
  no plausible human-written or normally-generated program hits it, low
  enough that worst-case stack use at the limit fits comfortably in the
  smallest supported thread stack (§4.1, §5.4).
- **R8.** There MUST be a hard ceiling that even user configuration cannot
  exceed, chosen so that `ceiling × worst-case-frame-size` stays within a
  documented stack budget. Raising the limit must never re-enable the crash.
- **R9.** The limit MUST be a single unified budget across expression,
  statement, type, and pattern recursion by default (§4.2), so that mixing
  constructs cannot multiply the effective depth (`( [ { f( Box< …`).
- **R10.** Configuration, if offered, MUST be validated: non-numeric,
  zero, negative, and above-ceiling values produce a clean usage error,
  never a silent clamp, wrap, or panic. (This mirrors the resource-governance
  rule already recorded for sibling projects: invalid values rejected with a
  standard error, never silent clamp.)

### 3.3 Graceful errors

- **R11.** Exceeding the limit MUST produce exactly one primary diagnostic
  (not one per excess opener — no error flood), with: stable error code,
  file, line, column, span of the token that exceeded the limit (or of the
  innermost opener), the limit value, and a hint on how to fix it
  (split the expression, introduce a named binding/type, or raise the limit
  if configuration exists).
- **R12.** The diagnostic MUST exist in English, Bangla script, and
  Banglish, selected by the same language mechanism as every other
  diagnostic, with identical code/span/limit in all three. Adding the
  English text without the other two is an incomplete change.
- **R13.** After the diagnostic, the compiler MUST exit non-zero (or, in a
  future library/server mode, return the error) without emitting partial
  object code, partial output files presented as success, or a backtrace
  by default. Internal stack traces are for compiler bugs, not user input.
- **R14.** Recovery SHOULD resynchronise at a statement/item boundary so
  that one over-deep construct does not mask independent errors elsewhere
  in the file, but recovery MUST itself be iterative and depth-safe:
  skipping the remainder of an over-deep construct must not recurse, and
  must not loop forever on EOF or mismatched closers. If recovery proves
  too risky for the bootstrap, failing fast with the single diagnostic is
  acceptable for v1 — but that choice must be documented, not accidental.
- **R15.** Boundary behaviour MUST be exact and tested: nesting at exactly
  the limit parses; limit + 1 errors. No off-by-one, no "approximately."

---

## 4. Limit design

### 4.1 Proposed defaults (to be confirmed by measurement)

These numbers are **proposals**, pending frame-size measurement on the real
implementation. They are in the range used by production compilers
(e.g. rustc's default recursion limit of 128 for several recursive
processes; C compilers accept far deeper nesting only by growing stacks
and still diagnose pathological input). Pirbaba's grammar is not yet fixed,
so the numbers must be revisited once real frame sizes exist.

| Parameter | Proposed value | Rationale |
|---|---|---|
| `DEFAULT_DEPTH_LIMIT` | **256** | Far above human code (real nesting is rarely > 30–50 even in generated code), far below stack danger for small frames. |
| `HARD_DEPTH_CEILING` | **4096** | Only reachable via explicit config; requires the stack-budget proof of §5.4. If frame size makes 4096 unsafe, the ceiling comes down — safety wins over the number. |
| Minimum accepted config | **16** (or reject < 1; decide and document) | A limit of 0/1 makes the language unusable and is almost certainly a user error. |
| Macro/expansion depth | Separate budget, proposed **128** | Expansion re-enters parsing; combined worst case is expansion-depth × parse-depth unless the budgets share one counter (§4.4). |

> **Open decision D1:** single limit (256) vs per-family limits
> (expr 256 / type 128 / block 128 …). Recommendation: single unified
> budget (R9) — simpler to reason about, impossible to bypass by mixing
> constructs, one number to document and test. Per-family limits may be
> added later as *additional* caps, never as replacements.

> **Open decision D2:** Is the limit a language-spec guarantee (portable
> programs must stay under it; raising it is a compiler flag, not a
> language change) or an implementation detail? Recommendation:
> language-spec guarantee for the default, so programs are portable across
> the assembly bootstrap and the self-hosted compiler.

### 4.2 One counter, threaded everywhere

The parser state carries one `depth` counter (and the limit). Every
recursive entry goes through the same guard:

```text
enter_construct(parser, span) -> Result<Guard, Diagnostic>
    if parser.depth >= parser.limit:
        return Err(depth_exceeded(span, parser.limit))
    parser.depth += 1
    return Guard        // leaving scope decrements, on all paths

parse_expr(p):
    guard = enter_construct(p, current_span)?   // check BEFORE recursing/allocating
    ... recurse ...
    // guard released here, success or error
```

In the assembly bootstrap there is no RAII; the discipline is manual:
every `call parse_*` that recurses is preceded by the check-and-increment,
and every return path — including error returns — decrements before
returning, or abandons the whole parse (fail-fast) so the counter is never
read again. Mixing the two (recovering with a stale counter) is forbidden
by R6. In the self-hosted compiler, use a guard type / `defer`-equivalent
so the decrement cannot be forgotten.

### 4.3 What does *not* count

To avoid punishing flat, wide code:

- Sequential siblings: `f(1); f(2); f(3); …` — depth returns to base
  between them. Width is not depth.
- Flat lists parsed iteratively: `[1, 2, 3, …]` with 10⁶ elements is a
  memory/time question, not a depth question. (It still needs sane
  behaviour, but under input-size limits, not this slice.)
- Left-associative chains parsed as loops (§5.3).
- Lines, file size, number of items: separate resource limits, separate doc.

### 4.4 Interaction with macro / comptime expansion

If/when macros or compile-time evaluation re-enter the parser or evaluator:

- Expansion depth MUST have its own documented limit and diagnostic
  (same trilingual rule).
- The *combined* worst case must be bounded: either expansion shares the
  parser's counter, or the product of the two limits is proven stack-safe.
  Two independent 256 limits that nest inside each other are effectively
  65 536 — that arithmetic must be done explicitly, not discovered by fuzzing.
- A macro that expands to deeply nested code must hit the same graceful
  diagnostic, with span pointing at the expansion site (and ideally the
  definition), never a crash.

---

## 5. Stack-safety design

Depth limit alone is not stack safety. Four things must hold together:

### 5.1 Check before recursing

The check happens in the caller, before the recursive call and before
allocating the node for the new level. Checking inside the callee after
building a large frame still spends the stack; checking after allocating
still spends the heap (R3).

### 5.2 Small, bounded frames

- Recursive parse functions SHOULD keep frames small and fixed-size:
  no large by-value AST nodes, arrays, or formatted strings on the stack
  in recursive functions; allocate nodes in an arena / heap and pass
  pointers/handles.
- Frame size MUST be measured (disassembly / stack-usage tooling /
  runtime stack-pointer sampling in tests), not assumed. The budget
  equation is:

  ```text
  HARD_DEPTH_CEILING × worst_recursive_frame_bytes
      + non-recursive_call_chain_bytes
      + safety_margin (≥ 25%)
      ≤ smallest_supported_thread_stack_bytes
  ```

  If the equation does not hold, lower the ceiling or shrink frames.
  "It worked on my machine with an 8 MB main-thread stack" is not proof:
  the compiler may later run on a thread, in a test harness, or embedded
  with a much smaller stack.

### 5.3 Prefer iteration for chains

Depth limits are the safety net; iteration is the cure for the common
adversarial shapes:

- **Pratt / precedence-climbing expression parser** with an explicit
  operator stack (heap-allocated, itself bounded by the depth limit)
  instead of recursing per operator. Left-associative chains then use
  O(1) call stack regardless of length.
- **Prefix unary chains:** collect the run of prefix operators in a loop,
  then build nodes inside-out — or count the run against the depth budget
  iteratively. Either way, `!` × 10⁶ errors (or parses) without 10⁶ frames.
- **Postfix chains** (`.field`, `[index]`, `(args)`): loop, not recursion.
- **Delimiter matching / skipping** during error recovery: iterative
  counter, not recursion.

Where iteration is used, the explicit stack/queue MUST still be bounded
(by the depth limit or an input-size limit) so the cure does not become
an unbounded heap allocation (R3).

### 5.4 Stack probing and guard pages

- The implementation MUST NOT rely on hitting a guard page as its
  depth-limit mechanism. Guard-page faults are crashes (R1), and on some
  platforms they are unrecoverable.
- If the compiler spawns worker threads (parallel compilation, language
  server), each thread's stack size MUST be set deliberately and included
  in the §5.2 budget, not inherited by accident.
- In the assembly bootstrap: document the assumed stack (who sets it up,
  how large, what happens on overflow) in the bootstrap doc and cross-
  reference it here. An assembly parser with no stated stack contract
  cannot claim stack safety.

### 5.5 No unbounded recursion anywhere else

Audit list — each must be iterative, depth-bounded, or proven bounded by
the parser's AST-depth guarantee with measured frames:

- AST destruction / arena teardown (recursive `free` of a deep tree is the
  classic second crash).
- Pretty-printing / debug-dumping the AST.
- Name resolution, type checking, const evaluation, code generation.
- Diagnostic rendering that walks nested spans/notes.
- Serialising/deserialising any cached AST/IR.

---

## 6. Downstream guarantee

If the parser enforces `AST depth ≤ limit`, downstream recursive walks
inherit a bounded input — *provided* they do not increase depth
(e.g. type inference constructing types deeper than anything in source,
or macro expansion after parsing). Therefore:

- Each downstream pass MUST state, in its own doc, whether it is
  iterative, carries its own depth check, or relies on the parser bound
  plus a measured frame budget.
- Passes that can *create* deeper structures than the source (inference,
  monomorphisation, inlining, const-eval) need their own limits and
  diagnostics; they cannot hide behind the parser's.
- The depth diagnostic's error code namespace should reserve codes for
  these sibling limits so users see a consistent family of errors.

---

## 7. Diagnostic specification

### 7.1 Shape

```text
error[E####]: nesting too deep: exceeds the limit of 256
  --> file.prr:1:257
   |
 1 | ((((( ... ((((1)))) ... )))))
   |             ^ this construct exceeds the maximum nesting depth
   |
   = note: split this expression into smaller parts with named bindings,
           or raise the limit with --depth-limit=<n> (maximum 4096)
```

Requirements:

- Stable error code (assign from the diagnostics registry; do not invent
  a final number in this doc — `E####` is a placeholder until the registry
  exists).
- Span = the opener/token that crossed the limit. For a million-opener
  file this is near column 257, *not* at EOF: the user sees where it
  became too deep, and the compiler need not scan to EOF (R2).
- The rendered source line MUST be truncated safely: never print a
  megabyte-long line, never split a multi-byte UTF-8 / Bangla grapheme
  cluster in the snippet or caret positioning. Column counting rules
  (bytes vs code points vs graphemes) must match the rest of the
  diagnostic system — decide once, globally, not per-diagnostic.
- Exactly one primary diagnostic per over-deep construct (R11); recovery,
  if implemented, must not emit a cascade of "expected `)`" errors for
  every unclosed opener. Suppress or summarise unclosed-delimiter errors
  that are consequences of the depth error.
- Exit code: the same non-zero code as other parse errors. Distinct
  crash-like codes (139, 134) on this path are a test failure.

### 7.2 Trilingual texts (draft — needs native review)

All three must carry: what happened, the limit, and the fix hint.
Drafts below are placeholders for structure, **not** approved final copy;
Bangla/Banglish wording must be reviewed for naturalness and terminology
consistency with the keyword/diagnostic glossary before shipping.

| Lang | Draft message |
|---|---|
| English | `nesting too deep: exceeds the limit of {limit}` / hint: `split this into smaller parts with named bindings` |
| Bangla | `অতিরিক্ত গভীর নেস্টিং: সীমা {limit} অতিক্রম করেছে` / hint: `নামযুক্ত বাইন্ডিং দিয়ে এটিকে ছোট ছোট অংশে ভাগ করুন` |
| Banglish | `otirikto govir nesting: shima {limit} otikrom koreche` / hint: `namjukto binding diye etike chhoto chhoto ongshe vag korun` |

The `{limit}` interpolation, error code, and span MUST be identical across
languages; only the human text changes. A test must assert all three
renderings exist and contain the same limit value (§8).

---

## 8. Test plan

No tests exist yet; this is the required suite for the implementing change.
Generators, not giant checked-in files: deep inputs are produced by a small
script/helper at test time (checked-in megabyte fixtures are forbidden —
they bloat the repo and hide the parameter being tested).

### 8.1 Boundary and correctness

| # | Test | Expected |
|---|---|---|
| T1 | Nesting at limit−1, limit, limit+1 for each construct family in §2.2 (parens, brackets, braces/blocks, unary, call, generic/type, pattern) | limit−1 and limit parse; limit+1 gives the single depth diagnostic, correct span, non-zero exit |
| T2 | Mixed nesting summing past the limit (`([{f(Box<…`) | Same diagnostic; proves unified budget (R9) |
| T3 | Deep-but-legal construct repeated 1000× sequentially in one file | Parses; proves depth resets (R6), no leak |
| T4 | Over-deep construct followed by a valid item (if recovery implemented) | Depth diagnostic + valid item still parsed / its own independent error still reported; if fail-fast chosen, test asserts exactly one diagnostic and clean exit |
| T5 | Syntax error at maximum legal depth; unterminated string/comment at depth; mismatched closer at depth | The *other* error is reported correctly; no crash, no depth-counter corruption |
| T6 | Config: valid raise/lower of limit; zero, negative, non-numeric, above-ceiling values | Valid values take effect exactly (repeat T1 at new limit); invalid values give clean usage error, no clamp (R10) |
| T7 | Diagnostic in all three languages | Same code/span/limit; all three texts present and non-empty (§7.2) |
| T8 | Flat wide code: 100k-element list, 100k sequential statements, long left-assoc chain `1+1+1+…` | Parses (subject to separate size limits) without depth error; proves width ≠ depth (§4.3) |

### 8.2 Adversarial / robustness

| # | Test | Expected |
|---|---|---|
| A1 | `(` × 10⁶, EOF (unbalanced) | One depth diagnostic at the crossing point, fast (time-bounded), no crash, bounded memory |
| A2 | `(` × 10⁶ + `1` + `)` × 10⁶ (balanced) | Same; compiler must not scan/recurse through all of it first (R2) |
| A3 | Each flood shape from §2.3 (unary, postfix, operator, type, pattern, block, mixed/mismatched delimiters) at 10⁵–10⁶ scale | Graceful diagnostic or successful iterative parse, per design; never crash/hang |
| A4 | Fuzzing: grammar-aware and byte-level fuzz corpus run against the parser (e.g. libFuzzer/AFL-style harness or equivalent for the bootstrap), with crash/hang/OOM as failures | Zero crashes; any crash found becomes a regression test before fixing |
| A5 | Resource assertions on A1–A3: wall-time ceiling and peak-RSS ceiling, measured in the harness | Within documented budgets; a "graceful but quadratic" implementation fails here |
| A6 | Deep AST through the whole pipeline: parse at exactly the limit, then typecheck/codegen/print/free | No downstream crash (§5.5, §6) |

### 8.3 Stack-safety proof

| # | Test | Expected |
|---|---|---|
| S1 | Run T1/A2 under a deliberately small stack (e.g. `ulimit -s` reduced, or a small-stack thread in the harness) | Still graceful: diagnostic, not segfault. The smallest stack that must work is documented (§5.2). |
| S2 | Frame-size measurement for every recursive parse function, recorded in the implementing PR/commit | Budget equation (§5.2) shown to hold at `HARD_DEPTH_CEILING` |
| S3 | Audit: grep-able list of all recursive functions in parser + AST walks, each annotated checked / iterative / bounded-by-parser | No unannotated recursion (R4) |

---

## 9. Acceptance criteria

This slice is **done** only when all of the following are demonstrably true
on the real implementation — not when this document is merged:

- [ ] Default limit, hard ceiling, and config behaviour implemented as
      specified (or deviations documented with reasons and updated numbers).
- [ ] Every construct family in §2.2 is classified and covered by T1-style
      boundary tests; the recursion audit list (S3) exists and is complete.
- [ ] A1–A3 adversarial inputs produce one trilingual diagnostic, clean
      non-zero exit, within time/memory budgets; no crash, hang, or
      error flood, including under reduced stack (S1).
- [ ] Depth resets correctly (T3); error paths do not corrupt the counter
      (T5); recovery behaviour (or documented fail-fast) matches R14.
- [ ] Downstream passes state their depth story (§6); A6 passes end-to-end.
- [ ] Frame sizes measured; §5.2 budget equation verified at the ceiling.
- [ ] Fuzz harness (A4) exists and has run clean for a documented duration
      / corpus size; found crashes are regression tests.
- [ ] Diagnostic registered with a real error code; English, Bangla, and
      Banglish texts reviewed and tested (T7).
- [ ] User-facing docs state the limit, why it exists, and how to fix code
      that hits it (in all three languages, per charter).

Until every box is checked, the honest status remains: **unimplemented**.

---

## 10. C / Rust / Go comparison criteria

Per charter, every step is verified against all three. For this slice the
comparison is about *robustness behaviour and cost*, measured — not asserted.

### 10.1 What to compare

| Axis | Reference behaviour to match or beat | Pirbaba criterion |
|---|---|---|
| **Rust (safety)** | rustc enforces explicit recursion limits with a graceful `recursion limit reached` diagnostic instead of overflowing; safe Rust cannot segfault on hostile source. | Same contract: documented limit, graceful trilingual diagnostic, zero crashes under A1–A4 fuzz/adversarial suites. Any segfault on source input is a release-blocking bug, exactly as a soundness hole would be. |
| **Go (compile speed + forgiveness)** | `go/parser` reports errors and recovers; Go tooling is the charter's compile-time bar. Deep/hostile files must not turn into multi-second stalls. | Time-to-diagnostic on A1/A2 and parse time on deep-but-legal files measured against `go/parser` on equivalent nesting shapes; Pirbaba must be in the same order of magnitude, with numbers reported. Recovery behaviour (R14) compared qualitatively: errors reported, no cascade flood. |
| **C (raw speed)** | gcc/clang parse deeply nested C (parens, braces, declarators) fast; the charter bar is geomean vs `gcc -O2` for compiled output, and parser overhead must not eat that budget. | Parse throughput on large, normally-nested files measured vs gcc/clang front-end time on comparable input; depth checking itself must be O(1) per construct with no allocation — its overhead must be unmeasurable within noise on normal code, demonstrated by benchmark, not claimed. |

### 10.2 Measurement protocol (when implemented)

1. **Corpus:** generated nesting shapes from §2.3 at depths
   {10, 50, limit−1, limit, limit+1, 10⁵, 10⁶}, plus a large realistic
   file (normal nesting) for overhead measurement. Same shapes translated
   to C / Rust / Go syntax as closely as each grammar allows; note where
   translation is inexact.
2. **Metrics:** wall time to success-or-diagnostic, peak RSS, exit code,
   diagnostic quality (span? single error? hint?), crash/hang = automatic fail.
3. **Environment:** same machine, same stack limit, release/optimised
   builds, multiple runs, median reported. Record compiler versions.
4. **Reporting:** table of numbers in the implementing change; geomean
   where the charter asks for it. No number, no claim — "fast", "safe",
   and "graceful" are conclusions drawn from the table, not adjectives
   applied in advance.
5. **Regression gate:** A1–A3 + T1 run in the project's normal verification
   path (per the project's standing proof order) so the limit cannot
   silently regress.

### 10.3 Explicit non-claims

- This document does **not** claim Pirbaba currently matches gcc, rustc, or
  Go on any axis. There is no implementation to measure.
- Matching rustc's *number* (128) is not the goal; matching its *contract*
  (graceful, documented, fuzz-hardened) is.
- A higher limit than another compiler is not "better" if it weakens the
  stack budget; the §5.2 equation arbitrates.

---

## 11. Risks and open questions

| # | Item | Needed decision / evidence |
|---|---|---|
| Q1 | Final grammar: which constructs in §2.2 actually exist (interpolation? nested comments? ternary? patterns?) | Grammar spec; prune/extend the table to match reality exactly. |
| Q2 | Default limit value (256 proposed) vs real frame sizes and real generated-code depth | Frame measurement (S2) + a survey of plausible generated code. |
| Q3 | Recovery vs fail-fast for the bootstrap (R14) | Bootstrap complexity budget; document the choice either way. |
| Q4 | Column counting for diagnostics with Bangla text (bytes / code points / grapheme clusters) | Global diagnostics decision; this slice inherits it (§7.1). |
| Q5 | Does configuration exist at all in v1, or is the limit fixed until self-hosting? | Simpler bootstrap = fixed limit; but then R10/R8 apply when config is added, and the diagnostic hint must not mention a flag that does not exist. |
| Q6 | Macro/comptime design and its depth interaction (§4.4) | Macro spec; combined-budget arithmetic before either limit ships. |
| Q7 | Smallest supported stack (main thread? worker threads? embedded?) | Runtime/bootstrap doc (§5.4); feeds the §5.2 equation. |

---

## 12. Non-goals

- Input-size, token-count, line-length, and file-count limits (separate slice).
- Type-inference / monomorphisation depth (sibling limits, §6 — same
  pattern, different doc).
- Making arbitrarily deep programs compile. The point of a limit is that
  some programs are rejected clearly instead of crashing unclearly.
- Sandboxing untrusted code execution. This slice is about the compiler
  surviving hostile *source text*, not about running hostile programs.

---

*End of spec. Implementation status: none. Next step when this slice is
scheduled: confirm Q1/Q5/Q7, implement the unified counter + diagnostic,
then land T1–T8 and A1–A3 with the first parser code — not after it.*
