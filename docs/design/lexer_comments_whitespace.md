# Pirbaba v2 — 05: Lexer Comments & Whitespace

> **Status: SPEC ONLY — UNIMPLEMENTED.** No lexer code exists in this repo for
> this slice. Nothing below is verified, measured, or shipped. Every "must" is a
> requirement on a future implementation, not a claim about present behaviour.
> Syntax choices marked **[DECISION]** need user/parent confirmation before code
> is written against them; the rest follows from the charter (trilingual 1:1:1,
> C speed, Rust safety, Go compile time, assembly bootstrap).

Scope of this slice: line comments, nested block comments, whitespace,
shebang, BOM, and CRLF/CR/LF line endings — i.e. everything the lexer skips
("trivia") before/in-between real tokens. Out of scope: identifiers, keywords,
numbers, strings/chars (only their interaction with comment markers is pinned
here), doc-comment attachment, and formatting (`fmt`) rules.

---

## 1. Design decisions at a glance

| # | Decision | Rationale |
|---|----------|-----------|
| D1 **[DECISION]** | Line comment `//`, block comment `/* … */`, **nested** | Rust-proven; nesting makes commenting-out code that already contains block comments work — the main failure mode of C/Go `/* */`. |
| D2 **[DECISION]** | Shebang `#!…` honoured only as the very first line | Lets `.prr` scripts be executable (`#!/usr/bin/env pirbaba`) without making `#` a general comment char (keeps `#` free for attributes/macros later). |
| D3 | Whitespace is **not** significant (no indentation rules) | Go/C/Rust model; keeps grammar and error recovery simple; formatter, not lexer, owns layout. |
| D4 | Only ASCII whitespace is whitespace; Unicode spaces are errors | Deterministic, byte-fast scanning, no invisible-character surprises (NBSP-in-code bugs). Bangla text lives in strings/comments/identifiers, not as separators. |
| D5 | One UTF-8 BOM at byte 0 is stripped; any other BOM is an error | Windows editors emit BOM; silently accepting it mid-file hides corruption. |
| D6 | LF, CRLF, and lone CR are all line terminators; positions always refer to original bytes | Files move between Windows/Linux; diagnostics must point at the real file. |
| D7 | Trivia is skipped, never tokenised, in the bootstrap lexer | Smallest true bootstrap. A trivia-preserving mode (for `fmt`/doc tools) is a later, additive flag — see §9. |
| D8 | Every diagnostic in this slice exists in English, Bangla script, and Banglish, 1:1:1 | Charter rule 1. No English-only error may ship, even in bootstrap. |

Rejected alternatives, briefly: `#` line comments (collides with future
attributes; also ambiguous with shebang handling) — revisit only if user
prefers Python-style; non-nested block comments (C/Go behaviour, breaks
comment-out); significant indentation (large grammar/test surface, no charter
requirement).

---

## 2. Grammar (EBNF, lexical level)

```ebnf
source        = [ bom ] , [ shebang ] , { trivia | token } ;
bom           = "\uFEFF" ;                       (* UTF-8 bytes EF BB BF, byte 0 only *)
shebang       = "#!" , { any-char-except-line-terminator } , line-terminator ;
                (* only if it starts at the first byte after the optional BOM;
                   a shebang at EOF with no terminator is also accepted *)

trivia        = whitespace | line-comment | block-comment ;
whitespace    = " " | "\t" | "\n" | "\r" | "\v" | "\f" ;
                (* U+0020 U+0009 U+000A U+000D U+000B U+000C — the full set, §3 *)
line-terminator = "\n" | "\r\n" | "\r" ;
line-comment  = "//" , { any-char-except-line-terminator } ;
                (* terminator itself is whitespace, not part of the comment *)
block-comment = "/*" , { block-comment | any-char } , "*/" ;
                (* nested; see §4 for the exact scanning rule *)
```

Notes:

- `any-char` means any valid UTF-8 scalar value except NUL (U+0000), which is
  an error everywhere including inside comments (§6, E5). Invalid UTF-8 is an
  error everywhere too (E6) — the lexer never lossy-decodes.
- Comment markers inside a string/char literal are **not** comments; comment
  markers inside a comment start/end nothing except nested `/*`/`*/` in a
  block comment. This falls out of single-pass left-to-right scanning (§7) and
  must be tested once literals exist (§8, T31–T33).
- `///`, `//!`, `/**`, `/*!` have **no special meaning** in bootstrap: they lex
  as ordinary comments. Reserving doc-comment syntax is a later decision;
  code written today with `///` must not change meaning silently, so if doc
  comments are adopted later they need an edition/migration note.

---

## 3. Whitespace

1. The whitespace set is exactly: space `U+0020`, tab `U+0009`, LF `U+000A`,
   CR `U+000D`, VT `U+000B`, FF `U+000C`. (Same set as Rust's
   `char::is_ascii_whitespace` plus VT; C's `isspace` in the "C" locale.)
2. Whitespace separates tokens and is otherwise ignored. It is **required**
   only where two adjacent tokens would merge into one (e.g. between two
   identifiers/keywords/numbers: `let x` ≠ `letx`); it is never required
   around punctuation (`a+b`, `f(x)`, `a//comment` all lex unambiguously —
   but see the maximal-munch warning in §4.4).
3. Indentation, blank lines, and trailing whitespace carry no meaning and
   produce no warnings in bootstrap. (A future `fmt`/lint may normalise them;
   the lexer must not.)
4. Non-ASCII whitespace (NBSP U+00A0, U+2000–U+200A, U+3000, U+FEFF mid-file,
   etc.) outside strings/comments is error **E4**, with a diagnostic naming the
   code point — never silently treated as whitespace, never as an identifier
   character. Inside comments/strings it is ordinary content.
5. Other ASCII control characters (U+0001–U+0008, U+000E–U+001F, U+007F)
   outside strings/comments are error **E5**. Inside comments they are also
   E5 except tab/VT/FF/CR/LF — a comment is not a place to hide control bytes.
   (Escape sequences in strings are the string slice's business.)

---

## 4. Comments

### 4.1 Line comments

- `//` consumes everything up to but not including the next line terminator
  (LF, CRLF, or lone CR) or EOF. `// comment` at EOF with no newline is valid.
- The terminator is then processed as whitespace, so line counting advances
  exactly once per terminator (§5).
- `//` inside a block comment is inert text. `/*` inside a line comment does
  **not** open a block comment.

### 4.2 Block comments (nested)

- `/*` opens; each further `/*` increments depth; each `*/` decrements it;
  the comment ends when depth returns to 0. Content may span lines; line
  terminators inside still advance the line counter.
- Scanning is byte-oriented for the ASCII delimiters: `/*` and `*/` can never
  appear inside a multi-byte UTF-8 sequence (continuation bytes are ≥ 0x80),
  so delimiter search needs no decoding — but the content must still be
  validated as UTF-8 / no-NUL (E5/E6), which may be done in the same pass.
- Edge cases pinned down:
  - `/**/` — empty comment, valid. `/***/` — valid (`/*` + `*` + `*/`).
  - `/*/` — **unterminated** (E1): the trailing `/` does not close anything;
    `*/` was never seen. Implementations must not treat `/*/` as `/*` + `/`
    closing itself.
  - `/* /* */` — unterminated (depth 1 at EOF), E1 pointing at the **outer**
    unclosed `/*`.
  - `*/` outside any comment is error **E2** (stray close), not two operator
    tokens — this catches the classic "commented out too much" mistake with a
    clear message instead of a parser cascade. (If `/` and `*` operators are
    later needed adjacently, `a * / b` with whitespace remains available;
    `a */ b` being E2 is the deliberate Rust-like trade-off. **[DECISION]**)
  - `//` inside block comment: inert. `/*` inside line comment: inert (§4.1).
- Depth limit: nesting depth is a counter, not recursion — scanning must be
  iterative so depth cannot overflow any stack (Rust-safety criterion, §10).
  A hard cap of **256** nested levels; exceeding it is error **E3**. Rationale:
  real code never nests this deep; a cap turns pathological/adversarial input
  into a diagnostic instead of unbounded state. The cap value is tunable but
  must exist and be tested at cap and cap+1.

### 4.3 Shebang

- If the file (after optional BOM) begins with exactly `#!`, everything to the
  first line terminator (or EOF) is skipped as trivia. It is never executed,
  interpreted, or validated by the compiler — `#!anything at all` is fine.
- `#!` anywhere else (after whitespace, after a comment, on line 2+) is
  **not** a shebang: `#` lexes as whatever the token grammar says (today:
  unexpected-character error from the token slice). In particular a leading
  blank line or leading spaces before `#!` disable shebang handling — this
  matches kernel `exec` behaviour, so a file the kernel would not run as a
  script is not treated as one by the compiler either.
- `#` not followed by `!` at file start is not a comment (see rejected
  alternatives, §1).

### 4.4 Maximal munch interaction (must document for users)

`a//b` is `a` + line comment, not `a / / b`. `a/*b*/c` is `a` + `c` (two
identifiers — a parser error later, not a lexer error). `x = a / *p` needs the
space to avoid opening a comment. This is standard C/Rust/Go behaviour; the
learning material must show it explicitly in all three languages.

---

## 5. BOM, line endings, and source positions

1. **BOM**: bytes `EF BB BF` at offset 0 are skipped. The first real token's
   span starts after them. A BOM anywhere else (including a second BOM at
   offset 3, or after the shebang) is E4. UTF-16/32 BOMs (`FF FE`, `FE FF`,
   …) are not transcoded: the bytes are invalid UTF-8/control input → E6/E5
   with a hint that the file must be UTF-8. Source encoding is always UTF-8;
   there is no encoding declaration.
2. **Line endings**: LF, CRLF, and lone CR each count as **one** line
   terminator. CRLF is one terminator, not two (no phantom blank line). Mixed
   endings in one file are accepted without warning in bootstrap.
3. **Positions**: every token/error span carries (a) byte offset range in the
   original file, (b) 1-based line, (c) 1-based column. Column counts Unicode
   scalar values from line start (a tab is 1 column; display expansion is the
   renderer's job, and diagnostic rendering must handle tabs and wide Bangla
   combining characters without misaligning the caret — rendering detail, but
   the span data must make it possible). Spans never refer to a normalised
   copy of the source: CRLF files report offsets in the CRLF file.
4. A line comment ending at a lone CR, and a block comment containing CRLF,
   must advance line numbers exactly as §5.2 says — covered by tests T20–T24.

---

## 6. Diagnostics (trilingual 1:1:1)

Each error has a stable code, a span, and three messages with identical
meaning and identical interpolated values. Bangla/Banglish wording below is a
draft for native-speaker review — the requirement is parity, not these exact
strings. Diagnostics are errors, not warnings; the lexer reports the first
error and stops in bootstrap (recovery/multi-error is later work, §9).

| Code | Condition | English | বাংলা | Banglish |
|------|-----------|---------|-------|----------|
| E1 | Unterminated block comment (span = outermost unclosed `/*`) | `unterminated block comment` | `ব্লক কমেন্ট শেষ হয়নি` | `block comment shesh hoyni` |
| E2 | Stray `*/` outside a comment | ``unexpected `*/` outside a comment`` | ``কমেন্টের বাইরে অপ্রত্যাশিত `*/` `` | ``comment-er baire oprottashito `*/` `` |
| E3 | Nesting depth > 256 | `block comments nested too deeply (limit 256)` | `ব্লক কমেন্ট অতিরিক্ত গভীরে নেস্ট হয়েছে (সীমা ২৫৬)` | `block comment otirikto gobhire nest hoyeche (shima 256)` |
| E4 | Non-ASCII whitespace / stray BOM at U+XXXX | `unexpected whitespace character U+XXXX; use a regular space` | `অপ্রত্যাশিত হোয়াইটস্পেস অক্ষর U+XXXX; সাধারণ স্পেস ব্যবহার করুন` | `oprottashito whitespace okkhor U+XXXX; shadharon space bebohar korun` |
| E5 | NUL / disallowed control character U+XXXX | `unexpected control character U+XXXX` | `অপ্রত্যাশিত কন্ট্রোল অক্ষর U+XXXX` | `oprottashito control okkhor U+XXXX` |
| E6 | Invalid UTF-8 at byte N | `invalid UTF-8 in source file` | `সোর্স ফাইলে অবৈধ UTF-8 আছে` | `source file-e oboidho UTF-8 ache` |

Rules: numbers/codes/code-points interpolate identically in all three (Bangla
digits in Bangla text are acceptable only if the value is unchanged); no
message may exist in fewer than three languages — a missing translation is a
build/test failure (§8, T40), not a fallback to English.

---

## 7. Implementation design (future; nothing built yet)

Single left-to-right pass over the source bytes; no preprocessing pass, no
normalised copy, no allocation for trivia.

```
state: pos (byte offset), line, line_start (byte offset), depth (u32)
skip_bom_and_shebang()          # §5.1, §4.3 — only at pos 0
loop over next token:
    skip_trivia():
        while pos < len:
            b = src[pos]
            if b in {space, tab, VT, FF}: pos += 1
            elif b == LF: pos += 1; line += 1; line_start = pos
            elif b == CR: pos += 1; if src[pos] == LF: pos += 1
                          line += 1; line_start = pos
            elif src[pos..pos+2] == "//": advance to (not past) terminator/EOF,
                          validating UTF-8/no-control on the way (E5/E6)
            elif src[pos..pos+2] == "/*": scan_block_comment()  # below
            elif src[pos..pos+2] == "*/": error E2
            else: break
    scan_block_comment():
        start = pos; depth = 1; pos += 2
        while pos < len and depth > 0:
            if src[pos..pos+2] == "/*": depth += 1; if depth > 256: error E3
                                         pos += 2
            elif src[pos..pos+2] == "*/": depth -= 1; pos += 2
            elif terminator at pos: consume per §5.2; line += 1; line_start = pos
            else: validate one UTF-8 scalar (E5/E6); pos += its length
        if depth > 0: error E1 at span of `start` (outermost unclosed —
                      track the stack of open positions only if needed for
                      the span; a single saved outermost offset suffices
                      because E1 reports the outermost)
```

Invariants the implementation must maintain (and tests must probe):

- **I1 Progress**: every loop iteration consumes ≥ 1 byte or errors — no hang
  on any input, including EOF inside any construct.
- **I2 Bounds**: all lookahead (`pos+1`) is bounds-checked; a lone `/` or `*`
  as the last byte of file is handled (operator token or E1/E2 as
  appropriate), never an out-of-bounds read. In the assembly bootstrap this
  means explicit length checks before every peek — no sentinel-byte tricks
  unless the buffer is provably padded and that padding is documented.
- **I3 No recursion** on nesting depth; depth is a bounded counter (§4.2).
- **I4 Position fidelity**: `line`/`line_start` after skipping trivia equal
  what a naive recount of terminators in the skipped bytes gives (§5).
- **I5 Zero allocation** for trivia skipping; O(n) time, O(1) extra space in
  source size (excluding the token stream itself).
- **I6 Determinism**: same bytes → same tokens/errors on every platform;
  no locale dependence (never call locale-aware `isspace`-equivalents).

Bootstrap note: this slice is small enough to be among the first hand-written
assembly routines, and its test vectors (§8) double as the conformance suite
the self-hosted lexer must later pass unchanged.

---

## 8. Test plan

Vector format: input bytes → expected token stream (kinds + spans) or expected
error code + span. `␣` space, `⇥` tab, `␍` CR, `␊` LF, `␀` NUL, `⌁` BOM.
Token kinds here use placeholders (`IDENT(a)`, `PLUS`, …) until the token
slice lands; trivia behaviour is what is being pinned.

| # | Input | Expected |
|---|-------|----------|
| T1 | `a␣b` / `a⇥b` / `a␊b` / `a␍␊b` / `a␍b` / `a␋b`(VT) / `a␌b`(FF) | `IDENT(a) IDENT(b)`; b on line 2 for LF/CRLF/CR cases, line 1 otherwise |
| T2 | `a+b`, `a␣+␣b`, `␣␣a␣␣` | identical token streams (spans aside) |
| T3 | `` (empty), `␣⇥␊␍␊` (trivia only) | zero tokens, EOF, no error |
| T4 | `// hello␊a` | `IDENT(a)` line 2 |
| T5 | `a // trailing` (EOF, no newline) | `IDENT(a)`, no error |
| T6 | `// /* still line comment ␊ a` | `IDENT(a)` — `/*` inert |
| T7 | `/* hello */ a` | `IDENT(a)` |
| T8 | `/* outer /* inner */ still outer */ a` | `IDENT(a)` — nesting works |
| T9 | `/* a /* b /* c */ b */ a */ x` | `IDENT(x)` — depth 3 |
| T10 | `/**/` , `/***/` , `/*␊␊*/a` | no tokens / `IDENT(a)` line 3 |
| T11 | `/* unterminated` | E1, span at the `/*` |
| T12 | `/*/` | E1 |
| T13 | `/* /* */` | E1, span at outer `/*` |
| T14 | `a */ b` | E2 at `*/` |
| T15 | `/* // inert */ a` | `IDENT(a)` |
| T16 | depth 256 nested `/*…*/` | OK; depth 257 → E3 |
| T17 | `a//comment␊b` | `IDENT(a) IDENT(b)` (maximal munch §4.4) |
| T18 | `a/*x*/b` | `IDENT(a) IDENT(b)` |
| T19 | `/* বাংলা মন্তব্য */ a`, `// বাংলা␊a` | `IDENT(a)`; columns after Bangla text correct per §5.3 |
| T20 | `// c␍␊a` , `// c␍a` | `IDENT(a)` line 2 both |
| T21 | `/*␍␊␍␊*/a` | `IDENT(a)` line 3 (CRLF counts once) |
| T22 | mixed `a␊b␍␊c␍d` | lines 1,2,3,4 |
| T23 | `⌁a`, `⌁#!/usr/bin/env pirbaba␊a` | `IDENT(a)`; span starts after BOM |
| T24 | `a⌁b`, `⌁⌁a` | E4 |
| T25 | `#!/usr/bin/env pirbaba␊a` | `IDENT(a)` line 2 |
| T26 | `#!only shebang, EOF` | zero tokens, no error |
| T27 | `␣#!not shebang␊a`, `␊#!late␊a`, `# not comment␊a` | `#` is not trivia → token-slice error, **not** skipped |
| T28 | `a` + NBSP + `b`, `a` + U+2003 + `b` | E4 naming the code point |
| T29 | `/*␀*/`, `//␀␊a`, `a␀b` | E5 |
| T30 | invalid UTF-8 `0xFF` in code / in line comment / in block comment | E6 in all three positions |
| T31 | `"/* not comment */" a` | string token + `IDENT(a)` *(needs string slice)* |
| T32 | `"// not comment" a` | string token + `IDENT(a)` *(needs string slice)* |
| T33 | `/* " */ a` | `IDENT(a)` — quote inert in comment |
| T34 | `/` at EOF; `a /` EOF; `*` at EOF | no hang, no OOB; operator/EOF per token slice |
| T35 | `/*` + 1 MB of `x` + `*/ a` | `IDENT(a)`; linear time (see §10) |
| T36 | CRLF file: span byte offsets of token after `␍␊` | offsets count both bytes (§5.3) |
| T37 | tab-indented line, error after tabs | column counts tab as 1 (§5.3) |
| T38 | `// comment` + CR only at EOF | zero tokens, no error |
| T39 | shebang with CRLF: `#!x␍␊a` | `IDENT(a)` line 2 |
| T40 | diagnostic catalogue | every code E1–E6 has EN + বাংলা + Banglish strings; test fails if any missing |

Property/fuzz tests (once a harness exists):

- **P1 No panic/hang**: arbitrary random bytes (including invalid UTF-8, NULs,
  partial delimiters) always terminate with tokens or one E-code.
- **P2 Trivia invariance**: inserting whitespace/comments (balanced, valid)
  between any two tokens of a valid program does not change the token stream
  (kinds/lexemes), only spans.
- **P3 Line fidelity**: for random trivia, reported line of the next token
  equals an independent terminator count per §5.2.
- **P4 Comment-out**: wrapping any valid token sequence in `/* … */` (with
  nesting) removes exactly those tokens.

---

## 9. Acceptance criteria

This slice is **done** only when all of the following are demonstrably true
(each with evidence, not assertion):

1. T1–T40 implemented as automated tests and passing in CI (or the project's
   then-current verification gate); T31/T32 may be marked pending only until
   the string slice lands, and must be listed as pending, not passing.
2. P1–P4 run in CI (fuzz corpus checked in; any crash/hang is a blocker).
3. Diagnostics E1–E6 render in all three languages with correct spans on a
   CRLF file and on a file with Bangla comment text (screenshot/log evidence).
4. Depth cap, BOM, shebang, and stray-`*/` behaviours match §4–§5 exactly,
   including the `/*/` and leading-whitespace-before-`#!` edges.
5. Performance numbers from §10 measured and recorded (not estimated).
6. Learning material explains comments/whitespace/shebang in English, Bangla,
   and Banglish with the §4.4 maximal-munch examples (charter: parity).

Explicitly **not** required for this slice: doc comments, trivia preservation
for `fmt`, multi-error recovery, warnings for trailing whitespace/mixed line
endings, `#` comments. Each needs its own spec slice before implementation.

---

## 10. C / Rust / Go criteria

The charter's three yardsticks applied to *this* slice. All comparisons are
**to be measured when code exists**; today every cell is unverified.

| Yardstick | Criterion for this slice | How to measure |
|-----------|--------------------------|----------------|
| **Fast as C** (runtime) | N/A directly — trivia skipping is compile-time. Indirect: comment/whitespace handling must never force a slower codegen path or a preprocessing pass over the source. | Design review: single pass (§7), no source copy. |
| **Compile fast as Go** | Lexer throughput on trivia-heavy input within 2× of Go's `go/scanner` and Rust's `rustc_lexer` on the same bytes, and ≥ 100 MB/s absolute on the reference machine — target, to be confirmed/revised with first numbers. | Bench corpus: 10 MB generated file, ~50% comments/whitespace incl. nested blocks and CRLF variant; time full lex (tokens counted, not printed) for Pirbaba vs a small Go program using `go/scanner` vs a small Rust program using `rustc_lexer`; report MB/s and ratios. Same machine, same input, median of ≥ 5 runs. |
| **Memory-safe as Rust** | No input — valid, invalid, adversarial — causes OOB read/write, stack overflow, hang, or crash; worst case is one E-code. Depth capped and iterative (I2/I3). | P1 fuzzing (≥ 1M random inputs or coverage-guided equivalent) with zero crashes; T16/T34 edge vectors; in assembly, bounds-check audit of every peek. |
| **Parity/divergence honesty** | Where Pirbaba differs from C/Go (nested block comments, stray `*/` = E2, NBSP = E4) the difference is deliberate, documented here, and covered by a test; where it matches (maximal munch, whitespace set, shebang-only-first-line) tests pin the match. | This document + T8/T14/T17/T27/T28. |

No claim of "as fast as Go" or "as safe as Rust" may be made for this slice
until the bench and fuzz rows above have real numbers attached.

---

## 11. Open questions for user/parent

1. D1: `//` + nested `/* */` confirmed, or is `#` wanted as well/instead?
2. D2: shebang support wanted at all in bootstrap, or defer?
3. E2 trade-off: stray `*/` as a hard lexer error (Rust-like) — acceptable?
4. Depth cap 256 — any reason to pick a different number?
5. Doc comments (`///`) — reserve now (lex as special token, ignore) or leave
   as plain comments until specified?
