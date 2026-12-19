# 08 — Hand-Written x86-64 Assembly Lexer: Design v2

> **Status: DESIGN ONLY — UNIMPLEMENTED.** No lexer code exists in this
> repository at the time of writing. Nothing in this document is a claim
> that any behaviour, throughput, or safety property below has been
> achieved, measured, or tested. Every number is a *budget / acceptance
> target* to be proven later by the tests and benchmarks specified here.
> Until those run green on a named commit, the honest status of every
> item is **unverified**.

Scope of this slice: the design of the Pirbaba (`.prr`) lexer as
hand-written x86-64 assembly — classification tables, keyword hashing,
SIMD / fast paths, memory layout, and a strict no-allocation rule —
plus its specification, test plan, and acceptance criteria against the
charter's three bars: fast as C, memory-safe as Rust, compile-time fast
as Go. This document writes no code and changes no other file.

Charter constraints inherited (see `CHARTER.md`):

1. Trilingual 1:1:1 — every keyword in English, Bangla script, and
   Banglish (Roman Bangla), mapping to the *same* token kind. No subset.
2. Fast as C — measured vs `gcc -O2`, geomean reported, no claim
   without numbers.
3. Memory-safe as Rust — no null dereference, bounds-checked, unsafe
   explicit. For the lexer this means: never read/write outside
   caller-supplied buffers, on any input, including hostile input.
4. Compile fast as Go — measured compile time every step; the lexer
   gets an explicit share of that budget (§11).
5. Assembly-written bootstrap seed; self-hosting endgame. The lexer is
   part of the seed, so it must stay small, auditable, and free of
   runtime dependencies (no libc calls in the hot path; ideally none
   at all).

---

## 1. Non-goals

- Parsing, AST construction, name resolution, type checking. The lexer
  emits a flat token stream; it knows no grammar beyond token shapes.
- String interning, symbol tables, or identifier canonicalisation.
  Identifiers are emitted as `(offset, len)` slices into the source.
  Interning, if wanted, is a later pass with its own allocation policy.
- Unicode normalisation, grapheme clustering, or full UAX #31
  identifier validation (see §5.4 for the deliberately narrower rule
  and its open question).
- Error *recovery strategy* beyond "emit an error token and resync at
  the next byte" (§7). Diagnostic wording in three languages belongs
  to the diagnostics slice; the lexer emits only numeric error codes
  plus positions.
- Incremental / re-lexing for editors. Whole-buffer lexing only in v2.

## 2. Contract (specification)

### 2.1 Inputs

| Input | Type | Preconditions (caller guarantees) |
|---|---|---|
| `src` | `*const u8` | Points to `src_len` readable bytes, **plus 64 bytes of readable padding after `src_len`** (see §6.3). Padding content is ignored; zero-filled is recommended. |
| `src_len` | `u64` | `0 ≤ src_len ≤ 2^31 - 1` (offsets are `u32`; larger files are rejected by the driver before lexing, not truncated). |
| `tokens` | `*mut Token` | Writable array of `tokens_cap` tokens (§4.2). May be `null` only when `tokens_cap == 0` (count-only mode). |
| `tokens_cap` | `u64` | Capacity in tokens, not bytes. |
| `state` | `*mut LexState` | Caller-owned, 64-byte aligned, writable (§4.1). |

The padding requirement is the single most important safety contract:
SIMD loads read up to 31 bytes past the logical end of a token (and
past `src_len` at EOF). The lexer must never fault because of that,
and must never *interpret* padding bytes as source. A driver that
cannot pad (e.g. `mmap` ending exactly at a guard page) must copy —
that copy is the driver's allocation, not the lexer's. An alternative
scalar-only entry point with no padding requirement is specified in
§6.4 for such callers; it is a correctness fallback, not the fast path.

### 2.2 Outputs

- Return value: number of tokens the full input *would* produce
  (`u64`), regardless of `tokens_cap`. If the return value exceeds
  `tokens_cap`, only the first `tokens_cap` tokens were written and
  the caller may re-call with a bigger buffer. This makes count-only
  mode (`tokens_cap == 0`) a supported, allocation-free sizing pass —
  at the cost of lexing twice, which the driver should avoid by using
  the sizing heuristic in §4.3.
- The final token is always `EOF` with `offset == src_len`, `len == 0`,
  and is included in the count. Empty input therefore yields exactly
  one token.
- `state` on return: final line/column, first-error record (§7), and
  statistics counters (§4.1) for benchmarking. No other side effects.
  The lexer writes nowhere except `tokens[0..min(count, cap)]` and
  `state`. It does not modify `src`.

### 2.3 Determinism and purity

Same `(src, src_len)` ⇒ byte-identical token array, on every CPU
feature path (scalar / SSE2 / AVX2). SIMD is an optimisation, never a
semantic difference; §10 requires differential tests that force each
path and compare outputs exactly. The lexer keeps no global mutable
state, so concurrent lexing of different buffers on different threads
is safe provided each call has its own `state` and `tokens`.

### 2.4 Token kinds (v2 set)

Kinds are `u16`. Ranges are reserved so later slices can extend without
renumbering:

| Range | Class | Examples (final list owned by language spec) |
|---|---|---|
| `0` | `EOF` | — |
| `1` | `ERROR` | invalid byte, unterminated string/comment (§7) |
| `2..15` | literals & names | `IDENT`, `INT`, `FLOAT`, `STRING`, `CHAR` |
| `16..127` | keywords | one kind per concept; EN/BN/Banglish spellings share the kind (§5.3) |
| `128..191` | punctuation / operators | `( ) { } [ ] , ; : . -> => == != <= >= && \|\| + - * / % = < > ! & \| ^ ~ << >> += …` |
| `192..255` | reserved | attributes, doc-comments, future operators |
| `256..` | reserved | must not be emitted by v2 lexer |

The exact keyword and operator inventories are inputs to this design,
not decided by it. The design must accommodate up to ~112 keyword
concepts (×3 spellings = ~336 keyword strings) and ~64 operators
without structural change; exceeding that is a redesign trigger, not
a silent table overflow.

## 3. Lexical specification (what the tables must encode)

### 3.1 Whitespace and comments

- Whitespace bytes: space `0x20`, tab `0x09`, LF `0x0A`, CR `0x0D`.
  CR, LF, and CRLF each count as **one** line break. No other Unicode
  space is whitespace in v2 (a non-breaking space in source is an
  error token, not silently skipped — deliberate, revisit only with
  a language-spec change).
- Line comments: `//` to end of line (not including the newline).
- Block comments: `/* … */`, **nesting** (depth counter, `u32`;
  overflow of depth is impossible in practice since depth ≤
  `src_len/2 < 2^30`). Unterminated block comment ⇒ one `ERROR` token
  spanning to EOF, error code `UNTERMINATED_COMMENT`.
- Comments and whitespace produce no tokens, but advance line/col.

### 3.2 Identifiers

- ASCII start: `[A-Za-z_]`. ASCII continue: `[A-Za-z0-9_]`.
- Non-ASCII: any well-formed UTF-8 sequence whose code point is in the
  Bengali block (`U+0980..U+09FF`) or is a combining mark in the
  accepted set (§5.4) may start/continue an identifier. This is what
  makes Bangla-script keywords and identifiers possible at all.
- Maximal munch: the longest run of continue-bytes is one identifier,
  then keyword lookup decides `IDENT` vs keyword kind. `letter` must
  never lex as `let` + `ter`; keyword match requires exact full length.

### 3.3 Numbers

- Integer: decimal, `0x` hex, `0b` binary, `0o` octal; `_` separators
  allowed between digits (not leading/trailing/doubled — violations
  are `ERROR`, code `BAD_NUMBER`, spanning the whole run).
- Float: digits with `.` and/or exponent `e/E [+-] digits`. A `.`
  is part of the number only if followed by a digit, so `1.method()`
  lexes as `INT(1) DOT IDENT(method)` and `1..2` (if ranges exist)
  is not swallowed. Exact range syntax is a language-spec input.
- The lexer validates *shape only*. It does not convert to binary
  (no `strtod`, no overflow checking): the token is a slice; value
  conversion and range errors belong to the parser/semantic pass.
  This keeps the lexer free of floating-point code entirely — no x87,
  no SSE scalar FP, no locale dependence.
- A number immediately followed by an identifier-start byte
  (e.g. `123abc`, `0x1g`) is one `ERROR` token (`BAD_NUMBER`), not
  `INT` + `IDENT`. Silent splitting hides typos.

### 3.4 Strings and chars

- String: `"` … `"` with `\` escapes. The lexer validates that escapes
  are well-formed *shapes* (`\n \t \r \\ \" \0 \xHH \u{…}` — final set
  from language spec) and that the closing quote exists before EOF;
  it does not decode the string. Raw newline inside a non-raw string
  is `UNTERMINATED_STRING` error ending at the newline.
- Char literal: `'` … `'` under the same escape rules; exactly one
  code point or one escape between quotes, else `BAD_CHAR`.
- Raw strings, byte strings, and interpolation are **not** in v2
  unless the language spec adds them; if added, they enter as new
  token kinds in the reserved range, not by overloading `STRING`.

### 3.5 Operators and punctuation

Maximal munch over the operator set, longest first (`<<=` before
`<<` before `<`). Implementation via the two/three-byte dispatch in
§5.2, not a general trie walk, because operator length is capped at
3 bytes in v2. Any byte that starts no token (control bytes other
than tab/CR/LF, stray `0x80..0xFF` not forming valid UTF-8, `` ` ``,
`$`, `@` if unused, …) is a single-byte `ERROR` token
(`INVALID_BYTE`) and lexing continues at the next byte. The lexer
**never** aborts early and **never** loops without consuming ≥1 byte
(except at EOF): progress is a provable invariant (§9).

### 3.6 Positions

Each token carries byte `offset` and `len`. Line/column are **not**
stored per token (saves 8 bytes/token and all per-token line tracking
in the hot loop); they are derived on demand from a line-start index
built by a separate pass, or tracked in `state` only for the *first
error*. Rationale: most tokens never need line/col; diagnostics do,
and diagnostics are cold. If a later slice proves per-token line/col
is needed, that is a `Token` layout change (§4.2) with a measured
cost, not a free addition. Column, when computed, counts Unicode code
points, not bytes and not display cells — display width is a
diagnostics-rendering concern.

## 4. Memory layout and the no-allocation rule

### 4.1 `LexState` (caller-owned, 64 bytes, one cache line)

```text
offset  size  field
 0       8    src            ; *const u8 (echo of input, for debuggers)
 8       8    src_len        ; u64
16       8    pos            ; u64 cursor (byte offset)
24       8    tok_count      ; u64 tokens produced so far
32       4    line           ; u32, 1-based, at pos
36       4    col            ; u32, 1-based, code points, at pos
40       4    first_err_code ; u32, 0 = none (§7)
44       4    first_err_off  ; u32 byte offset of first error
48       4    err_count     ; u32 total error tokens
52       4    flags         ; u32: feature path used, truncated-output bit
56       8    reserved       ; must be zeroed by caller; lexer preserves
```

Exactly 64 bytes so it never straddles cache lines when 64-aligned,
and so the whole mutable state of a lex is visible in one struct —
no hidden globals, no thread-local storage, no heap. The lexer must
work correctly with `state` in any writable memory (stack, static,
arena); it must not retain the pointer after return.

### 4.2 `Token` (16 bytes)

```text
offset  size  field
 0       2    kind           ; u16 (§2.4)
 2       2    flags          ; u16: e.g. HAS_ESCAPE, NON_ASCII, keyword language tag (§5.3)
 4       4    len            ; u32 byte length of lexeme
 8       4    offset         ; u32 byte offset into src
12       4    aux            ; u32: keyword id / error code / 0; meaning per kind
```

16 bytes = 4 tokens per cache line, power-of-two stride so indexing
is a shift (`shl 4`), and the store of a token is two 64-bit stores
(or one 16-byte SSE store where profitable — measure, don't assume).
`offset`/`len` as `u32` is why `src_len ≤ 2^31 - 1` (§2.1): offsets
stay non-negative in signed 32-bit, which keeps parser arithmetic
simple. The token array is the *only* bulk output; its size is
`16 × tok_count` bytes, owned and allocated by the caller.

### 4.3 No allocation — the rule and its consequences

The lexer **allocates nothing**: no `malloc`, no `mmap`, no stack
growth beyond a fixed frame (≤ 128 bytes, no VLAs, no recursion), no
interning table, no line index. All memory it touches is (a) the
read-only tables in `.rodata` (§5), (b) `src`, (c) `tokens`,
(d) `state`, (e) registers and its fixed stack frame.

Consequences the driver must accept:

- **Sizing.** Caller picks `tokens_cap`. Heuristic: `src_len / 4 + 16`
  tokens covers typical code (average token + separator ≥ 4 bytes);
  pathological input (`a+a+a+…`, 2 bytes/token) overflows the
  heuristic, the return value reports the true count, and the driver
  reallocates and re-lexes. Correctness never depends on the
  heuristic; only the double-lex penalty does. Benchmarks (§11) must
  report which path was taken — a benchmark that silently double-lexes
  is measuring the driver, not the lexer.
- **No decoded strings, no identifier copies.** Downstream passes work
  on slices. Anyone wanting owned strings copies them in their own
  pass with their own allocator.
- **Errors are data, not exceptions.** No `longjmp`, no panic path.
  Every input byte sequence, including random garbage, produces a
  well-defined token stream ending in `EOF` (§7, §10 fuzzing).

### 4.4 Read-only data budget

All tables live in `.rodata`, are position-independent (no absolute
pointers requiring relocation — offsets/`lea` only), and total
**≤ 16 KiB** for v2 (target ≈ 4–6 KiB, §5.5). They are shared,
immutable, and need no initialisation at startup: zero startup cost
is part of the compile-time budget (§11.3). Any design that builds
tables at runtime (e.g. generating a perfect hash on first use) is
rejected — tables are generated at *build* time by a checked-in
generator script and committed as assembly data, with the generator
and its inputs reviewable (§5.3).

## 5. Tables and keyword hashing

### 5.1 Byte-class table (256 bytes)

One byte per input byte value, bit flags:

```text
bit0  WS        space / tab / CR / LF
bit1  IDENT_START_ASCII
bit2  IDENT_CONT_ASCII
bit3  DIGIT
bit4  NON_ASCII (>= 0x80: possible UTF-8 lead/continuation)
bit5  OP_START  can start an operator/punctuation token
bit6  QUOTE     " or '
bit7  SPECIAL   / (comment or divide), . (number or dot), other multi-role
```

The main dispatch is: load byte, load class, test bits in frequency
order (whitespace, ident, digit, operator, quote, non-ASCII, other).
A 256-entry jump table (computed `jmp` through `.rodata` offsets) is
an alternative; it is *not* assumed faster — indirect-branch
prediction on modern x86-64 is good but a mispredict costs more than
the predictable bit-test chain for skewed real code. Decision rule:
implement bit-test dispatch first; try jump table as a measured
variant; keep whichever wins on the §11 corpus, and record the numbers
in the commit that chooses. No table may encode control flow that
depends on unvalidated input beyond the byte itself (no
input-indexed function pointers from writable memory — tables are
`.rodata`, full stop).

### 5.2 Operator dispatch

Operators are recognised by first byte via a 256-byte table giving
`(kind_if_single, max_len)` packed in one byte where possible, then
explicit compares for the 2nd/3rd byte on the small set of prefixes
that extend (`<`, `>`, `=`, `!`, `&`, `|`, `+`, `-`, `*`, `/`, `%`,
`.`, `:`, `-` for `->`, `=` for `=>`, …). This is a hand-unrolled
trie of depth ≤ 3: branchy but tiny, and each path is a couple of
compares. A generic trie walker is rejected for v2 — more code, more
indirection, no benefit at depth 3. `/` is special-cased before
operator dispatch to check for `//` and `/*`.

### 5.3 Keyword recognition — trilingual hash table

Requirement: up to ~112 concepts × 3 spellings (English, Bangla
script UTF-8, Banglish) ≈ 336 strings, each mapping to
`(kind, keyword_id, lang_tag)` where `lang_tag ∈ {EN, BN, BANGLISH}`
is recorded in token `flags` so later passes (and tests) can prove
1:1:1 parity and, if the language ever wants it, warn on mixed-language
source. The lexer itself accepts all three spellings everywhere,
always — language choice is never a lexer mode.

Chosen design: **open-addressing hash table in `.rodata`, power-of-two
size, linear probing, FNV-1a (or a measured-better cheap hash) over
the lexeme bytes, with length pre-check.**

- Table size 1024 slots for ~336 entries (load factor ≈ 0.33) keeps
  expected probes ≈ 1–2. Each slot is 16 bytes:
  `{u32 hash, u32 str_offset_in_rodata, u16 len, u16 kind, u16 keyword_id, u8 lang, u8 pad}`
  — 16 KiB at 1024 slots, which *exceeds* the §4.4 budget; so either
  512 slots × 16 B = 8 KiB (load 0.66, more probes) or a packed
  8-byte slot `{u32 hash, u16 len_kind_packed, …}` with strings
  referenced by index into a separate string blob. **Open decision**
  (§12) to be settled by measurement: probe count vs cache footprint.
  The keyword strings themselves live in one `.rodata` blob
  (estimated 2–4 KiB for 336 short strings; Bangla spellings are
  3 bytes per code point in UTF-8, so budget generously).
- Lookup: compute hash while scanning the identifier (fold each byte
  in as it is consumed — no second pass over the lexeme), mask to
  slot, compare `hash` first (rejects almost all non-keywords in one
  compare), then `len`, then byte-compare against the blob. Ordinary
  identifiers — the common case — must cost one hash, one table load,
  one compare, and exit. That fast-reject path is the design centre;
  keyword hits are comparatively rare.
- Why not a perfect hash (gperf-style)? It gives one probe guaranteed,
  but the generated hash function for 336 strings including multibyte
  Bangla tends to be a large table + arithmetic that is hard to audit
  in assembly, and regenerating it on every keyword change produces
  huge diffs. Open addressing with a good load factor is auditable,
  incremental (adding a keyword = regenerating one table), and its
  worst case is bounded and testable (§10: assert max probe length
  over the real keyword set ≤ a stated bound, e.g. 8).
- Why not a trie / DAWG? Excellent for prefix sharing, but pointer
  chasing per byte in assembly, and Bangla UTF-8 prefixes share
  lead bytes heavily, unbalancing it. Rejected for v2; revisit only
  if profiling shows keyword lookup is the bottleneck (it should not
  be — identifiers are scanned once and hashed incrementally).
- Length filter first: if lexeme length > longest keyword length
  (a build-time constant, expected ≤ 24 bytes even with Bangla
  spellings), skip hashing table probe entirely. Long identifiers
  are common and must not pay for keyword machinery. (Hash is still
  computed during scan only if length stays ≤ max; the scan loop
  can stop folding once length exceeds it — branch predicted
  not-taken for short identifiers.)
- **Parity is a build-time proof, not a hope.** The table generator
  takes one source list of `(concept, en, bn, banglish)` rows and
  *fails the build* if any cell is empty, any spelling duplicates
  another concept's spelling, or any spelling is not a valid
  identifier under §3.2. A generated test (§10) lexes every spelling
  and asserts identical `kind`/`keyword_id` with the correct
  `lang_tag`. 1:1:1 is thereby mechanically enforced, per charter.

### 5.4 Non-ASCII identifiers (Bangla script)

UTF-8 decoding in the lexer is deliberately minimal:

- Lead byte `0xE0..0xEF` (3-byte sequence) covering the Bengali block
  `U+0980..U+09FF` (UTF-8 `E0 A6 80` .. `E0 A7 BF`): validate the two
  continuation bytes and the range; accept as identifier byte
  sequence. Bengali vowel signs and the virama are combining marks
  *inside* the block, so accepting the whole block as both start and
  continue is simple and matches how Bangla words are written —
  with the known wart that a word could theoretically *start* with a
  combining mark. v2 accepts that wart (documented, not hidden);
  tightening to true UAX #31 / Indic syllable rules is a language-spec
  decision (§12), and the table-driven design localises the change
  to the non-ASCII path.
- Other multibyte sequences (2-byte, 4-byte, other 3-byte ranges):
  not identifier characters in v2. Inside a string/comment they are
  fine (strings/comments are byte-scanned, §6.2); in code position
  they produce `ERROR` (`INVALID_BYTE` or `BAD_UTF8` if malformed).
  Whether other scripts' identifiers are ever allowed is a language
  decision, not a lexer accident.
- Malformed UTF-8 (bad continuation, overlong, truncated at EOF):
  one `ERROR` token consuming exactly the lead byte, resync at the
  next byte. Never consume bytes that might start a valid token.

### 5.5 Table inventory and size accounting

| Table | Size (target) |
|---|---|
| Byte-class table | 256 B |
| Operator first-byte table | 256 B |
| Keyword hash table | 4–8 KiB (open decision §5.3) |
| Keyword string blob | 2–4 KiB |
| SIMD shuffle/compare constants | ≤ 256 B |
| **Total** | **≤ 16 KiB hard cap, ≈ 6–12 KiB expected** |

The build must print the actual `.rodata` size of the lexer object;
exceeding 16 KiB fails acceptance (§11) until the cap is consciously
raised with a reason recorded here.

## 6. SIMD and fast paths

### 6.1 Feature dispatch

- Baseline: **SSE2** (architecturally guaranteed on x86-64). The
  scalar path must also exist and be correct alone (for the
  no-padding entry point §6.4, for debugging, and as the differential
  reference).
- Optional: **AVX2** path selected by `CPUID` (leaf 7 EBX bit 5, plus
  OSXSAVE/XCR0 checks for YMM state) once per process, cached in a
  driver-owned word passed via `flags` — the lexer does not run
  `CPUID` per call and does not write globals. AVX-512 is out of
  scope for v2 (frequency/licensing variance, code size, and the
  user's Vega-7-class hardware has none; revisit only with numbers).
- Every path must produce identical output (§2.3). A path that cannot
  be differentially tested does not ship.

### 6.2 Where SIMD actually pays

In expected order of value (to be confirmed by profiling, §11):

1. **Whitespace skipping.** Load 16/32 bytes, compare against
   space/tab/CR/LF set (via shuffle-based classification or
   compare-and-`pmovmskb`), find first non-whitespace via `tzcnt`
   on the inverted mask. Newlines inside the skipped run must still
   be counted: count LF bytes in the mask (and handle CR/CRLF per
   §3.1) before advancing — line tracking must not be approximated.
2. **Identifier/number scanning.** Classify 16/32 bytes against
   continue-set ranges (`[A-Za-z0-9_]` via unsigned range compares:
   `(b - 'a') <= 25` style tricks vectorised with `psubb`/`pcmpgtb`
   biasing), mask, `tzcnt` for run length. Non-ASCII byte in the
   block ⇒ fall back to scalar for that identifier (Bangla identifiers
   are correct via scalar; SIMD accelerates the ASCII majority).
   Hash folding (§5.3) for SIMD-scanned identifiers: either fold the
   ≤ max-keyword-length prefix scalar-ly after the scan (cheap, short)
   or skip table probe via length filter. Do not vectorise the hash
   in v2.
3. **Comment/string body scanning.** Search for terminator bytes
   (`\n` for line comment; `"` and `\` for string; `*` for block
   comment) with `pcmpeqb` + `pmovmskb` + `tzcnt`. Strings must also
   stop at raw newline (§3.4) — include `\n` in the search set.
4. **Block-comment nesting** stays scalar at `/*`/`*/` boundaries;
   SIMD only accelerates the run between interesting bytes (`/` and
   `*` search set).

Explicit non-goals for SIMD: operator dispatch (inherently scalar,
1–3 bytes), keyword byte-compare (short, `memcmp`-style scalar or a
single unaligned load + mask compare for ≤16-byte spellings if
measured worthwhile), number validation beyond digit-run scanning.

### 6.3 Boundary safety (the padding contract in detail)

- SIMD loads are **unaligned** (`movdqu`/`vmovdqu`) at the cursor and
  may read up to 15 (SSE2) / 31 (AVX2) bytes past `src_len`. Hence
  the 64-byte readable padding of §2.1 (64, not 32, so a future
  64-byte path or a load at `pos = src_len` with offset stays inside
  the contract; the contract is written once, generously).
- Mask bits corresponding to positions `≥ src_len` must be forced to
  "stop" before `tzcnt` (compare cursor+lane against `src_len`, or
  precompute an EOF mask for the final block). Padding bytes must
  never be classified as source, even if the caller filled padding
  with identifier bytes. §10 tests this adversarially: padding filled
  with `a`, `"`, `/`, `0xFF`, etc., output must be unchanged.
- No load may cross into a page the caller did not guarantee: the
  padding guarantee is exactly what makes unaligned loads safe.
  There is no "read a page-aligned block containing the cursor"
  trickery in v2 — it complicates the proof for no measured gain.

### 6.4 Scalar-only entry point

`lex_scalar` (name illustrative): same contract minus padding
(`src` readable for exactly `src_len`), byte-at-a-time, no SIMD.
Uses: drivers that cannot pad, differential reference in tests,
bring-up/debugging, and a fallback if a CPU erratum ever indicts a
SIMD path. It is not a second implementation to keep in sync by hand
where avoidable: shared subroutines (keyword lookup, operator
dispatch, error emission) are used by both paths; only the scanning
loops differ.

### 6.5 Register and ABI discipline

- System V AMD64 calling convention at the entry point; internal
  routines may use a documented private convention but must restore
  callee-saved registers before return. No red-zone reliance across
  calls (there are no calls out of the lexer at all in the hot path;
  ideally none anywhere — the lexer is a leaf).
- Hot-loop register plan (illustrative, final assignment is the
  implementer's, recorded in code comments): cursor, end pointer,
  token write pointer, token count, class-table base, state pointer
  pinned in callee-saved registers; scratch in caller-saved.
- No `x87`, no MXCSR changes, `vzeroupper` on exit from any AVX2 path
  (avoid SSE/AVX transition penalties for the caller), direction flag
  clear on entry and exit (`cld` discipline; no `std` anywhere).
- Position-independent: all table access via `lea reg, [rip + table]`.
  No absolute relocations, so the object links into PIE/static/self-
  hosted images unchanged — required for the bootstrap-seed role.

## 7. Error model

- Error kinds are tokens (`kind = ERROR`, `aux = error code`), so the
  parser sees a complete stream and decides how to report/recover.
  The lexer also records first-error code/offset and total error
  count in `state` for drivers that only want a summary.
- Error codes (v2): `INVALID_BYTE`, `BAD_UTF8`, `BAD_NUMBER`,
  `UNTERMINATED_STRING`, `BAD_ESCAPE`, `BAD_CHAR`,
  `UNTERMINATED_COMMENT`. Codes are numeric only; trilingual message
  text lives in the diagnostics slice and must cover every code in
  all three languages (charter 1:1:1 applies to diagnostics too —
  the generator/checker for that is the diagnostics slice's job, but
  adding a code here without messages there must fail *some* build
  check; §12 open item to wire that cross-check).
- Resync rule: an error token consumes the maximal run that is
  unambiguously part of the bad construct (whole bad number, string
  up to newline/EOF, comment to EOF) or exactly one byte (invalid
  byte / bad UTF-8 lead), never more. After an error token, lexing
  continues normally. There is no error cap and no early exit:
  a file of 1M invalid bytes yields 1M error tokens + `EOF`
  (subject to `tokens_cap` truncation semantics, §2.2).

## 8. Worked examples (normative for tests)

```text
Input:  let x = 42;            (English keyword spelling illustrative)
Tokens: LET(0,3) IDENT(4,1) EQ(6,1) INT(8,2) SEMI(10,1) EOF(11,0)

Input:  <Bangla spelling of let> x = 42;
Tokens: LET(0,N) IDENT(N+1,1) EQ …   ; same kind/id, lang_tag=BN,
                                      N = UTF-8 byte length of spelling

Input:  letter = 1
Tokens: IDENT(0,6) EQ INT          ; never LET + IDENT("ter")

Input:  1.method()
Tokens: INT(0,1) DOT IDENT(2,6) LPAREN RPAREN EOF

Input:  123abc
Tokens: ERROR(BAD_NUMBER,0,6) EOF

Input:  "abc<LF>def"
Tokens: ERROR(UNTERMINATED_STRING,0,4) IDENT(5,3) ERROR(…quote…) EOF
        ; exact resync asserted by golden tests, §10

Input:  (empty)        → EOF(0,0)
Input:  \xFF\xFE       → ERROR(INVALID_BYTE,0,1) ERROR(INVALID_BYTE,1,1) EOF
```

Keyword spellings above are illustrative placeholders; the real
trilingual inventory comes from the language spec and the generator
input (§5.3). Tests must be generated from that inventory, not from
examples in this document.

## 9. Safety argument (Rust-bar, for assembly)

The lexer is `unsafe` by construction (hand-written assembly); the
charter's bar is that its *behaviour* is as safe as safe Rust. The
proof obligations, each tied to a test in §10:

1. **No out-of-bounds read** beyond `src[0..src_len+64)`; no read of
   `src` at all when `src_len == 0` except within padding.
2. **No out-of-bounds write**: token stores only while
   `tok_count < tokens_cap`; `state` writes only within its 64 bytes.
3. **No null dereference**: `tokens == null` allowed only with
   `cap == 0` and then never stored through; `src` may be null only
   if `src_len == 0` *and* padding is still readable — in practice
   drivers pass a valid pointer; the lexer must not dereference a
   null `src` on empty input (check length before first load).
4. **Progress / termination**: every iteration consumes ≥1 byte or
   emits `EOF` and returns; block-comment depth and all counters are
   bounded by `src_len`. No input causes an infinite loop.
5. **No uninitialised output**: every field of every emitted token is
   written (including `flags`/`aux` = 0 when unused); `state` fields
   listed in §4.1 are all written on every return path.
6. **No control-flow hijack from input**: dispatch indices are bytes
   (0–255) into fixed `.rodata` tables; no input-derived pointers,
   lengths are checked before use as indices, integer overflow in
   cursor arithmetic is impossible given `src_len ≤ 2^31-1` and
   64-bit cursor registers.
7. **Caller-state preservation**: callee-saved registers, stack
   balance, direction flag, and `vzeroupper` per §6.5.

These are stated as obligations for the implementation and its
reviewer, not as established facts. Assembly review must check them
path by path; fuzzing (§10) is evidence, not a substitute for review.

## 10. Test plan

All tests are to be written *with* the implementation; none exist yet.

### 10.1 Golden / unit tests

- One golden file per construct in §3 and §8: whitespace/CRLF mixes,
  nested block comments, every operator (including maximal-munch
  triples and prefix pairs like `<` vs `<<` vs `<<=`), every number
  form and malformed number, strings/chars with each escape and each
  malformation, identifiers ASCII + Bangla + mixed.
- **Generated keyword parity test**: from the generator's source list,
  lex each of the ~336 spellings alone and in context
  (`<kw> x`), assert `kind`/`keyword_id` equal across the three
  languages and `lang_tag` correct; assert near-miss identifiers
  (keyword + suffix letter, keyword minus last byte) lex as `IDENT`.
- Boundary tests: empty input, single byte of every class, token
  ending exactly at `src_len`, unterminated constructs at EOF,
  `tokens_cap` = 0 / 1 / exact / one-short (truncation semantics),
  `src_len` at a page boundary with padding in the next page.
- Adversarial padding test (§6.3): identical source, padding filled
  with `a`, `"`, `/`, `*`, `0x00`, `0xFF` in turn ⇒ identical tokens.

### 10.2 Differential tests

- A **reference lexer** in a high-level language (Python is fine; it
  is a test oracle, not shipped code) implementing §3 directly and
  obviously. Random and structured inputs must produce identical
  token streams from: reference, `lex_scalar`, SSE2 path, AVX2 path
  (forced via `flags`, bypassing `CPUID` selection).
- Structured generator: random token soup from the real token set
  (valid programs-ish), plus mutations (byte flips, truncations,
  insertions) of golden inputs.

### 10.3 Fuzzing

- Coverage-guided or at minimum mutation fuzzing (libFuzzer/AFL-style
  harness around the assembly object, or a home-grown mutator if
  tooling is unavailable on the build machine) with AddressSanitizer
  on the *harness* side and guard pages around `src`+padding and
  `tokens` to catch over-read/over-write. Minimum bar before the
  lexer is called done: ≥ 10^7 executions or ≥ 1 CPU-hour, zero
  crashes, zero guard-page faults, zero differential mismatches,
  corpus checked in. Numbers actually achieved must be reported;
  the bar is not met by assertion.
- Property checks on every fuzz output: tokens are ordered,
  non-overlapping, within `[0, src_len]`, last is `EOF`, gaps between
  tokens consist only of whitespace/comments, error tokens obey
  resync rules.

### 10.4 Table/generator tests

- Generator fails on: missing language cell, duplicate spelling,
  invalid identifier spelling, keyword longer than max-length
  constant, probe length over bound (§5.3), table size over cap (§4.4).
- Checked-in generated tables are byte-identical to generator output
  (CI regenerates and diffs — no hand-edited tables).

## 11. Acceptance criteria — C / Rust / Go bars

### 11.1 Correctness gate (must pass before any performance claim)

- §10.1–10.4 all green on the named commit; fuzz bar met and reported
  with real numbers; safety obligations §9 reviewed path-by-path by
  a second reader (or, solo, by a written checklist in the commit).
- Trilingual parity test green: every keyword concept lexes
  identically in English, Bangla script, and Banglish.

### 11.2 Performance gate — "fast as C", honestly scoped

The lexer alone cannot make the *language* fast as C; it can only
avoid being the bottleneck and meet its compile-time share. Criteria:

- **Throughput target**: ≥ 500 MB/s single-threaded on the benchmark
  corpus (typical source, ~10–20 bytes/token incl. whitespace) on the
  user's Ryzen 5 PRO 5650G-class machine, SSE2 path; AVX2 reported
  separately where available. Stretch: ≥ 1 GB/s. These are targets
  to measure against, not predictions; missing them is reported as
  missing, with profiling data, not redefined away.
- **Reference comparison**: same corpus, same token output (verified
  byte-identical), lexed by (a) a straightforward C lexer compiled
  `gcc -O2`, (b) a straightforward Rust lexer (`rustc -O`, safe code,
  slice-based), (c) a Go lexer (`go build`, idiomatic, no unsafe
  tricks). Report MB/s and tokens/s for each, geomean across corpus
  files, machine, compiler versions, and corpus identity (checked-in
  files + sizes + token counts). Acceptance: Pirbaba asm lexer
  ≥ C reference geomean, and ≥ Rust and Go references; if it loses
  to any of them, that is the headline result and the next slice's
  problem — not a footnote.
- **Corpus**: at least (i) Pirbaba's own future source once it exists,
  (ii) a large synthetic file of typical code shape, (iii) keyword-
  dense, (iv) identifier-dense, (v) comment/string-dense,
  (vi) Bangla-identifier-dense files, so trilingual cost is measured,
  not assumed free. Each file ≥ 1 MiB to drown startup noise; also
  report small-file (≤ 4 KiB) latency, where per-call overhead rules.
- **Method**: median of ≥ 15 runs, warm cache and cold-cache numbers
  separated, CPU frequency/governor noted, no other load. Benchmark
  harness and raw numbers checked in with the results.

### 11.3 Compile-time budget — "compile fast as Go", lexer's share

Go's bar is whole-program compile time; the lexer gets a budget
inside it:

- Lexing must be ≤ **5% of total compile time** for a typical program
  and ≤ **1 ms per 64 KiB** of source on the reference machine
  (≈ 65 MB/s floor — far below the §11.2 target, deliberately: the
  budget must hold even on the scalar path and small files).
- Zero startup cost: no table building, no `CPUID` per call, no
  allocation (§4.3) — first lex of a 4 KiB file, process-cold, is
  measured and reported.
- Whole-compiler compile time vs Go (`go build` on an equivalent
  program) is tracked by the driver/overall slice, not claimed here;
  this slice only guarantees the lexer does not blow its share.
  If total compile time misses the Go bar while the lexer meets its
  budget, the report says exactly that.

### 11.4 Size and simplicity gate

- Lexer object: `.text` ≤ 8 KiB, `.rodata` ≤ 16 KiB (§4.4), reported
  from the actual object file. Hand-written assembly that balloons
  past this has stopped being an auditable bootstrap seed.
- No external symbols required by the lexer object (self-contained;
  `nm` output checked in CI). No libc, no runtime, no relocations
  beyond PC-relative.

### 11.5 What "done" means for this slice

Implementation exists, §11.1–11.4 measured and reported with real
numbers on a named commit (pass *or* fail stated plainly), docs
updated to match reality where the implementation diverged from this
design and why. Until then: **unimplemented, unverified.**

## 12. Open questions / decisions owed

1. Keyword table slot size vs count (§5.3): 512×16 B vs packed 8 B
   slots vs 1024 slots over the `.rodata` cap. Decide by measured
   probe counts + cache behaviour once the real keyword list exists.
2. Final keyword/operator inventories and the three spellings per
   concept (language spec input). The lexer design is blocked on
   counts, not on exact words.
3. Identifier rules for combining marks at word start (§5.4) and
   whether scripts beyond Bengali are ever allowed.
4. Raw strings / interpolation / doc-comments: in or out for v2?
   Each adds token kinds and scan paths.
5. Range operator shape vs float lexing (`1..2`, §3.3) — language
   spec must fix the syntax before number scanning is finalised.
6. Cross-check that every lexer error code has trilingual diagnostic
   text (§7): which build step enforces it?
7. Per-token line/col (§3.6): confirm downstream passes accept
   deriving positions, or budget the larger `Token` now.
8. Assembler dialect/toolchain for the seed (GAS vs NASM), object
   format, and how the generator emits tables for it — build slice's
   call, but table format (§5) must match it.

## 13. Risks

- **Bangla keyword byte length** inflates hash/compare cost and the
  string blob; mitigated by length filter + hash-first reject, but
  only measurement on a Bangla-dense corpus (§11.2) settles it.
- **Padding contract misuse** by a future driver is the most likely
  source of a crash; mitigated by the scalar entry point, guard-page
  tests, and stating the contract at the top of the eventual header/
  interface doc, not buried here.
- **Assembly maintenance cost**: every language change touches tables
  (cheap, generated) and possibly scan loops (expensive, hand-written).
  Keeping semantics in tables and loops generic is the mitigation;
  resist special-casing individual keywords in code.
- **Benchmark self-deception**: synthetic corpora flatter SIMD paths.
  Mitigated by the multi-corpus rule, reference implementations, and
  reporting losses as headlines (§11.2).
