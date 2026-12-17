# Pirbaba v2 — 06: Lexer Operators & Punctuation

Status: **SPEC / DESIGN ONLY — UNIMPLEMENTED.** No lexer code, no tests, and no
benchmarks exist for this slice yet. Nothing in this document is a claim that
any behaviour below works today. Acceptance boxes are unchecked until code +
tests + measured numbers land (Charter rules 2–4: no claim without numbers).

Scope of this slice: the operator/punctuation token set, longest-match
(maximal munch) rules, compound assignment, arrows, range operators, and the
question-mark family. Out of scope (owned by sibling slices): keywords,
identifiers, literals/numbers, strings, comments/trivia, precedence and
associativity (parser), type checking, and code generation. Where those slices
interact with operators (notably numbers vs. `.`/`..`), this document states
the contract this slice needs from them; it does not decide their internals.

Charter constraints that bind this slice:

1. **Trilingual 1:1:1** — operator *symbols* are language-neutral and identical
   in English / Bangla script / Banglish source. There are no word-operators
   in this slice, so there is nothing to translate in the token set itself;
   but every *diagnostic* this slice emits must exist in all three forms
   (§9). A diagnostic in only one language is a defect, not a subset.
2. **Fast as C** — lexing is on the compile-time hot path; the design (§8) is
   a hand-written byte switch with bounded lookahead, no regex, no allocation
   per token. Verified only by measurement (§11), never by assertion.
3. **Memory-safe as Rust** — peeking past end-of-input must be impossible by
   construction, unknown bytes must become diagnostics, never crashes (§8, §10).
4. **Compile fast as Go** — single pass, O(n), at most 2 bytes of lookahead.
5. **Assembly bootstrap seed** — the token set is deliberately small and
   regular (max 3 bytes per operator) so it can be implemented in the
   x86-64 assembly seed without a generated table the seed cannot express.

---

## 1. Design principles

- **P1 — Symbols only.** Operators are ASCII punctuation. No alphabetic
  operators (`and`, `or`, `not`, `mod`) in this slice: word forms would need
  1:1:1 trilingual aliases and would collide with identifiers. If word
  operators are ever wanted, they are a keyword-slice decision with full
  trilingual parity, not a lexer shortcut here.
- **P2 — Longest match, no context.** The lexer always takes the longest
  operator at the current position (§4). It never looks at parser context,
  expected type, or surrounding whitespace to decide a token. Contextual
  splitting (e.g. `>>` closing two generic lists) is the parser's job (§5.4).
- **P3 — Whitespace is a hard boundary.** A multi-byte operator must be
  contiguous: `- >` is `MINUS GT`, never `ARROW`; `+ =` is `PLUS EQ`, never
  `PLUS_EQ`. Conversely, no whitespace is *required* around operators:
  `a+=b`, `x->y`, `0..n` must lex without spaces.
- **P4 — Small, regular set.** Every operator is 1–3 ASCII bytes. No 4-byte
  operators, ever, in v2. This bounds lookahead at 2 extra bytes and keeps
  the assembly seed tractable.
- **P5 — Reserve, don't silently accept.** Spellings that users from
  C/Rust/Go/JS will plausibly write but Pirbaba v2 does not support are
  either (a) lexed as a single *reserved* token so the parser can give one
  precise diagnostic, or (b) explicitly *not* tokens, lexing as their parts
  (§3.3). The choice per spelling is fixed in the tables below — never
  "whatever the implementation happens to do."
- **P6 — No silent normalisation.** Unicode look-alikes (`×`, `÷`, `≤`, `≥`,
  `≠`, `→`, `…`, full-width punctuation) are errors with a suggested ASCII
  spelling (§9), never quietly rewritten. Source text means what it says;
  an editor may offer the fix, the lexer may not apply it.

## 2. Token model (contract with the rest of the lexer)

Each operator/punctuation token carries exactly:

| Field | Type (design) | Meaning |
|---|---|---|
| `kind` | `u8` (≤ 64 kinds in this slice) | One of the kinds in §3 |
| `start` | `u32` byte offset | First byte of the lexeme |
| `len` | `u8`, 1–3 | Lexeme length in bytes |

No owned string, no allocation: the lexeme is always `source[start..start+len]`.
Line/column are derived from `start` by the diagnostic layer, not stored per
token. EOF is a distinct token kind owned by the core lexer slice; this slice
only requires that operator lexing at EOF terminates cleanly (§8).

Token kind names below are the canonical English identifiers for code and
test goldens. They are internal names, not user-facing keywords, so they do
not need Bangla/Banglish forms; user-facing text is diagnostics only (§9).

## 3. The token set

### 3.1 Core operators (parser must eventually accept; lexer emits today-by-spec)

Arithmetic:

| Spelling | Kind | Intended meaning (parser-owned) |
|---|---|---|
| `+` | `PLUS` | add / unary plus |
| `-` | `MINUS` | subtract / unary minus |
| `*` | `STAR` | multiply / dereference |
| `/` | `SLASH` | divide |
| `%` | `PERCENT` | remainder |

Comparison and equality:

| Spelling | Kind | Intended meaning |
|---|---|---|
| `==` | `EQ_EQ` | equal |
| `!=` | `BANG_EQ` | not equal |
| `<` | `LT` | less than |
| `<=` | `LT_EQ` | less or equal |
| `>` | `GT` | greater than |
| `>=` | `GT_EQ` | greater or equal |
| `<=>` | `SPACESHIP` | three-way compare (see §5.5) |

Logic and bitwise:

| Spelling | Kind | Intended meaning |
|---|---|---|
| `!` | `BANG` | logical not |
| `&&` | `AMP_AMP` | logical and (short-circuit) |
| `\|\|` | `PIPE_PIPE` | logical or (short-circuit) |
| `&` | `AMP` | bitwise and / reference |
| `\|` | `PIPE` | bitwise or / closure-bar (parser context) |
| `^` | `CARET` | bitwise xor |
| `~` | `TILDE` | bitwise not |
| `<<` | `SHL` | shift left |
| `>>` | `SHR` | shift right |

Assignment and compound assignment: §6.

Arrows: §7.1. Ranges and dots: §7.2. Question-mark family: §7.3.

Other core punctuation:

| Spelling | Kind | Intended meaning |
|---|---|---|
| `=` | `EQ` | assignment / binding initialiser |
| `:=` | `COLON_EQ` | short declaration (Go-style; parser-owned) |
| `:` | `COLON` | type ascription / label / field |
| `::` | `COLON_COLON` | path separator |
| `;` | `SEMI` | statement terminator |
| `,` | `COMMA` | separator |
| `.` | `DOT` | field / method access |
| `@` | `AT` | attribute / annotation marker |
| `#` | `HASH` | attribute / directive marker (one of `@`/`#` may be dropped by the attribute slice; the lexer emits both regardless) |
| `(` `)` | `L_PAREN` `R_PAREN` | grouping / call |
| `[` `]` | `L_BRACKET` `R_BRACKET` | index / array type |
| `{` `}` | `L_BRACE` `R_BRACE` | block / aggregate |

### 3.2 Reserved operators (lexed as one token; parser must reject with §9 diagnostic)

These exist so a user writing them gets one clear "not in Pirbaba, use X"
error instead of a confusing parse failure from split tokens. Reserving a
spelling now also prevents a future version from assigning it a conflicting
meaning silently.

| Spelling | Kind | Why reserved / suggested alternative |
|---|---|---|
| `&&=` | `RES_AMP_AMP_EQ` | Logical compound assignment: short-circuit + assignment hides evaluation order. Write `x = x && y` explicitly. |
| `\|\|=` | `RES_PIPE_PIPE_EQ` | Same as above. Write `x = x \|\| y`. |
| `??=` | `RES_QQ_EQ` | Same family. Write `x = x ?? y`. |
| `\|>` | `RES_PIPE_GT` | Pipe operator: plausible future feature, not in v2 bootstrap. No alternative; restructure as nested calls. |
| `<-` | `RES_LT_MINUS` | Channel send/receive: concurrency model undecided in v2. Reserving prevents `a <- b` being read as `a < -b` by accident in future. Note the cost: today-by-spec `a<-b` lexes as `a RES_LT_MINUS b`, so "less than negative" **requires a space**: `a < -b`. This is a deliberate, documented trade-off (§5.3). |
| `**` | `RES_STAR_STAR` | Power: no operator in v2; use a `pow` builtin (builtin slice owns its trilingual name). Prevents `a**b` being read as `a * *b` (deref). |
| `...` | `RES_DOT_DOT_DOT` | Spread/rest/variadic: not in v2 bootstrap. See §7.2 for interaction with `..`. |
| `$` | `RES_DOLLAR` | String interpolation / macro marker undecided. Lexed so it errors precisely instead of as an unknown character. |
| `` ` `` | `RES_BACKTICK` | Raw-string / quasi-quote marker undecided. Same rationale as `$`. |
| `\` | `RES_BACKSLASH` | No meaning outside string/char literals (literal slice owns escapes *inside* literals). Outside a literal it is reserved, not unknown, for a precise diagnostic. |

### 3.3 Explicitly NOT tokens (lex as their parts)

| Spelling | Lexes as | Rationale |
|---|---|---|
| `++` | `PLUS PLUS` | No increment operator (Rust-style): `x += 1` is explicit and avoids prefix/postfix ambiguity. `a+++b` is `a PLUS PLUS PLUS b` → parser error, which is correct: it is genuinely ambiguous to a human reader too. |
| `--` | `MINUS MINUS` | Same. `x -= 1`. Note `a--b` ≠ `a - -b` only in readability; both lex identically by design, parser rejects the former shape as it would any `a - - b` it chooses to reject. |
| `===`, `!==` | `EQ_EQ EQ`, `BANG_EQ EQ` | No strict-equality tier; one equality. Longest match stops at 2 bytes here (§4). |
| `=>>`, `->>` | `EQ_GT GT`, `ARROW GT` | No such operators; longest match, then remainder. |
| `?.` vs `? .` | `QUESTION_DOT` vs `QUESTION DOT` | Contiguity rule P3. |
| `?:` | `QUESTION COLON` | **No ternary operator in v2.** Conditional is an `if` expression (control-flow slice). `?` keeps exactly the meanings in §7.3. |
| `.. <`, `.<` etc. | parts | No Swift-style `..<`. Half-open range is `..` (§7.2). |
| `<>`, `><` | `LT GT`, `GT LT` | No not-equal digraphs; `!=` only. |

## 4. Longest-match (maximal munch) rules

**Rule:** at each position, among all spellings in §3.1 + §3.2 that match the
input starting at that position, emit the longest. Ties are impossible (no
duplicate spellings). If no spelling matches and the byte is not owned by
another slice (letter, digit, quote, whitespace, comment start), emit the
unknown-character diagnostic (§9) and advance one byte (one Unicode scalar
for non-ASCII, §8).

Consequences that must hold (each is a test in §10):

1. `a==b` → `a EQ_EQ b`, never `a EQ EQ b`.
2. `a===b` → `a EQ_EQ EQ b` (longest match is 2; the third `=` starts fresh).
3. `a<<=b` → `a SHL_EQ b`; `a<< =b` → `a SHL EQ b`; `a< <=b` → `a LT LT_EQ b`.
4. `a<=>b` → `a SPACESHIP b`; `a<= >b` → `a LT_EQ GT b`; `a< =>b` → `a LT EQ_GT b`.
5. `a..=b` → `a DOT_DOT_EQ b`; `a.. =b` → `a DOT_DOT EQ b`; `a. .=b` → `a DOT DOT_EQ`…
   wait, `.=` is not a token: `a. .=b` → `a DOT DOT EQ b`. (Included to pin
   that `.=` never forms.)
6. `a...b` → `a RES_DOT_DOT_DOT b`; `a....b` → `a RES_DOT_DOT_DOT DOT b`;
   `a.....b` → `a RES_DOT_DOT_DOT DOT_DOT b`.
7. `a??b` → `a QUESTION_QUESTION b`; `a???b` → `a QUESTION_QUESTION QUESTION b`;
   `a?.b` → `a QUESTION_DOT b`; `a?..b` → `a QUESTION_DOT DOT b` — **not**
   `QUESTION DOT_DOT`. Longest match at `?` wins over the range reading.
   Users wanting "propagate, then range" must write `a? .. b` or `(a?)..b`.
   This is the sharpest edge in the set and must be in the user docs.
8. `a->b` → `a ARROW b`; `a- >b` → `a MINUS GT b`; `a-->b` → `a MINUS ARROW b`.
9. `a=>b` → `a FAT_ARROW b`; `a= >b` → `a EQ GT b`; `a==>b` → `a EQ_EQ GT b`.
10. `a::b` → `a COLON_COLON b`; `a:=b` → `a COLON_EQ b`; `a: :b` → `a COLON COLON b`;
    `a::=b` → `a COLON_COLON EQ b` (no `::=` token).
11. `a&&=b` → `a RES_AMP_AMP_EQ b`; `a&& =b` → `a AMP_AMP EQ b`;
    `a& &=b` → `a AMP AMP_EQ b`. Same pattern for `||=`, `??=`, `<<=`, `>>=`.
12. `a**=b` → `a RES_STAR_STAR EQ b` (no `**=`; reserved token, then `=`).
13. `a|>=b` → `a RES_PIPE_GT EQ b`; `a||>b` → `a PIPE_PIPE GT b` — longest
    match at the first `|` is `||` (2) vs `|>` (2): both length 2, but only
    `||` matches the actual bytes `||`, so no tie arises. Pinned as a test
    because it looks ambiguous and is not.
14. EOF truncation: input ending in a prefix of an operator (`a<`, `a..`,
    `a?`, `a&&`, `a<<`) lexes the longest complete token available
    (`LT`, `DOT_DOT`, `QUESTION`, `AMP_AMP`, `SHL`) and then EOF. It must
    never read past the buffer, panic, or hang (§8, §10).

**No backtracking.** Once the longest match at a position is emitted, the
lexer never revisits it, even if the parser later fails. `a?..b` failing to
parse is a parser diagnostic pointing at `QUESTION_DOT`; the lexer does not
retry as `QUESTION DOT_DOT`. This keeps lexing single-pass and errors local.

## 5. Ambiguity decisions (fixed by this spec)

### 5.1 `&` / `*` / `-` unary vs binary
Lexer emits one kind each (`AMP`, `STAR`, `MINUS`); unary/binary/deref/
reference is parser context. The lexer must not emit distinct unary kinds.

### 5.2 `|` closure bars vs bitwise or
One kind (`PIPE`). Parser context decides. `||` in a closure-parameter
position is still `PIPE_PIPE`; if the closure slice wants `||` to mean an
empty parameter list, the parser splits `PIPE_PIPE` there — lexer unchanged.

### 5.3 `<-` reservation cost
As noted in §3.2: `a<-b` is `RES_LT_MINUS`, so less-than-negative needs a
space (`a < -b`). Accepted because (a) `a<-b` without spaces is rare and
already hard to read, (b) silently reinterpreting it later when channels
arrive would be a breaking change to valid programs. If the concurrency
slice rejects channels permanently, `<-` should be *removed* from reserved
in a later version with a migration note — not quietly repurposed.

### 5.4 `>>` and generics
`Vec<Vec<T>>` lexes the closing `>>` as one `SHR` token. The parser, when
expecting `>` to close a generic argument list and seeing `SHR`, consumes
half of it (the classic Rust/C++11 solution) by splitting the token span.
Lexer stays context-free (P2). Same for `>>=` in that position
(`SHR_EQ` → `>` + `>=` remainder handling is parser-owned; if that proves
too hairy, the generics slice may forbid `>>=` adjacency there and require
a space — lexer still unchanged).

### 5.5 `<=>` (spaceship)
Included as core because three-way comparison is otherwise spelled as nested
`<`/`==`/`>` with repeated evaluation risk, and because reserving it later
would break `a<=>b` currently lexing as `LT_EQ GT`. Cost: one more 3-byte
token. If the comparison/ordering slice decides against it before v2 ships,
demote to reserved — do not delete the spelling from the lexer.

### 5.6 `:=` vs `=` and `::`
`:=` (short declaration) and `=` (assignment) are distinct tokens; whether
both survive is a declaration-slice decision. Lexer emits both so that
decision does not require a lexer change. `::` is path-only; `:` alone is
never a path separator.

## 6. Compound assignment

Core compound-assignment tokens — exactly these ten:

| Spelling | Kind | Desugaring contract (parser/semantics-owned) |
|---|---|---|
| `+=` | `PLUS_EQ` | `x = x + e` |
| `-=` | `MINUS_EQ` | `x = x - e` |
| `*=` | `STAR_EQ` | `x = x * e` |
| `/=` | `SLASH_EQ` | `x = x / e` |
| `%=` | `PERCENT_EQ` | `x = x % e` |
| `&=` | `AMP_EQ` | `x = x & e` |
| `\|=` | `PIPE_EQ` | `x = x \| e` |
| `^=` | `CARET_EQ` | `x = x ^ e` |
| `<<=` | `SHL_EQ` | `x = x << e` |
| `>>=` | `SHR_EQ` | `x = x >> e` |

There is **no**
compound form for `&&`, `||`, `??` (reserved, §3.2), none for `**`
(reserved base), and none for comparisons or ranges. (`..=` looks like a
compound assignment but is the inclusive-range token, §7.2; it must never
be treated as assignment-to-range.)

Lexer-level rules:

- Compound assignment is **one token**, never `PLUS EQ`. `a += b` and `a+=b`
  are identical token streams; `a+ =b` is `PLUS EQ` and will fail in the
  parser — by design (P3).
- The lexer does not check that the left side is assignable, that the
  operator is defined for the types, or evaluation-once semantics for
  `a[i()] += 1`. Those are parser/semantics contracts; this slice only
  guarantees the token and its span so those layers can point at it.
- Overflow behaviour of `+=` etc. (checked vs wrapping) is a semantics
  decision, not a lexer one. No `+%=`, `+:=`-style overflow-variant
  spellings are reserved in v2; adding them later would be a new-token
  addition, not a reinterpretation, so it is safe to leave unreserved.

## 7. Arrows, ranges, question mark

### 7.1 Arrows

| Spelling | Kind | Intended meaning |
|---|---|---|
| `->` | `ARROW` | Function return type; also available for match-style or pointer-access use if those slices claim it — lexer does not distinguish. |
| `=>` | `FAT_ARROW` | Match arm; lambda body if the function slice claims it. |

Rules: `->` and `=>` are single tokens under longest match (§4.8–4.9).
There is no `<-` core arrow (reserved, §5.3), no `-->`, `==>`, `~>`, or
`->>` token (§3.3). Unicode `→`/`⇒` are §9 errors suggesting `->`/`=>`.

### 7.2 Ranges and dots

| Spelling | Kind | Intended meaning |
|---|---|---|
| `..` | `DOT_DOT` | Half-open range `[lo, hi)`; also open-ended forms (`lo..`, `..hi`, `..`) if the range slice adopts them — all lex identically. |
| `..=` | `DOT_DOT_EQ` | Inclusive range `[lo, hi]`. |
| `.` | `DOT` | Field/method access. |
| `...` | `RES_DOT_DOT_DOT` | Reserved (§3.2). |

Interaction with numeric literals (contract on the numbers slice):
`1..10` must lex as `INT(1) DOT_DOT INT(10)`, **not** as a float `1.` 
followed by `.10`. Symmetrically `1.5` is one float token (numbers slice),
and `1.5..2.5` is `FLOAT DOT_DOT FLOAT`. The standard resolution — a `.`
immediately followed by another `.` is never part of a number — is required
of the numbers slice; this slice's tests (§10) include the boundary cases
so the two slices cannot drift apart. `x.0` (tuple index, if adopted) is
`IDENT DOT INT(0)` at the lexer level; no special token.

### 7.3 Question-mark family

| Spelling | Kind | Intended meaning |
|---|---|---|
| `?` | `QUESTION` | Error/option propagation postfix (Rust-style `expr?`). Exact semantics owned by the error-handling slice. |
| `?.` | `QUESTION_DOT` | Optional chaining: `a?.b` short-circuits if `a` is absent. |
| `??` | `QUESTION_QUESTION` | Default/coalesce: `a ?? b` yields `b` if `a` is absent. |
| `??=` | `RES_QQ_EQ` | Reserved (§3.2). |
| `?:` | — | Not a token; no ternary (§3.3). |

Rules and edges:

- Longest match governs all collisions: `a??b`, `a?.b`, `a?b`, and the sharp
  `a?..b` → `QUESTION_DOT DOT` case (§4.7). `a?? .b` is
  `QUESTION_QUESTION DOT`; `a? ?.b` is `QUESTION QUESTION_DOT`.
- `?` is postfix-only by intended grammar, but the lexer emits `QUESTION`
  wherever it appears; prefix `?x` is a parser error, not a lexer error.
- Whether `?.` and `??` both survive depends on the option/error model
  (a Rust-pure model might keep only `?`). Lexer emits all three so that
  decision is free; removing one later means demoting it to reserved,
  never deleting the spelling.
- No `?[` optional-index token in v2: `a?.[i]` is not a spelling; write
  `a?.b` chains or whatever the collections slice provides. `a?[i]` lexes
  as `a QUESTION L_BRACKET i R_BRACKET`. If optional indexing is adopted
  later, `?.[` would be a 3-byte addition — possible without breaking
  existing tokenisation of `?.` followed by `[` only if adopted before
  any program relies on `a?.[i]` meaning something else; flag for that slice.

## 8. Implementation design (to be built; not built)

- **Shape:** one function `lex_operator(src, pos) -> (kind, len)` dispatched
  by a `match`/switch on `src[pos]`, with at most two peeked bytes
  (`src[pos+1]`, `src[pos+2]`). No regex, no table generated by a tool the
  assembly seed cannot reproduce, no allocation, no backtracking (P2/§4).
- **EOF safety by construction:** the input buffer is presented with a
  sentinel (or length-checked peeks) so peek never reads out of bounds.
  In the assembly seed this is a padded buffer; in a future self-hosted
  lexer it is a bounds-checked slice access that the type system proves.
  Either way, "peek past EOF" must be unrepresentable, not merely tested.
- **ASCII fast path:** all operator bytes are ASCII (< 0x80). A byte ≥ 0x80
  at operator position is never an operator start: it is either an
  identifier character (identifier slice, e.g. Bangla script) or an
  unknown-character diagnostic (§9). The operator switch therefore never
  decodes UTF-8; decoding for diagnostics happens once, on the error path.
- **Determinism:** same input bytes → same token stream, on every platform.
  No locale, no hash-map iteration order, no environment input.
- **Complexity:** O(n) time, O(1) extra space beyond the token stream.
  Each input byte is examined at most 3 times (as start, peek-1, peek-2).
- **Span fidelity:** `len` is the exact lexeme length; concatenating all
  token lexemes plus trivia (whitespace/comments, trivia slice) must
  reproduce the input byte-for-byte. This losslessness is a tested
  property (§10), enabling formatters and precise diagnostics later.

## 9. Diagnostics (trilingual, mandatory)

Every diagnostic from this slice ships in English, Bangla script, and
Banglish with identical information content (Charter rule 1). The user's
selected language picks the rendering; the diagnostic *code* is stable
across languages so tests can assert on code + span, not on prose.

| Code | Trigger | English | Bangla | Banglish |
|---|---|---|---|---|
| `LEX-OP-001` | Unknown character at operator position | ``unknown character `×`; use `*` for multiplication`` | ``অজানা অক্ষর `×`; গুণের জন্য `*` ব্যবহার করুন`` | ``ojana okkhor `×`; guner jonno `*` bebohar korun`` |
| `LEX-OP-002` | Reserved operator used | ``operator `&&=` is not part of Pirbaba; write `x = x && y` explicitly`` | ```&&=` অপারেটরটি Pirbaba-তে নেই; স্পষ্টভাবে `x = x && y` লিখুন`` | ```&&=` operator-ti Pirbaba-te nei; sposhtobhabe `x = x && y` likhun`` |
| `LEX-OP-003` | Unicode look-alike of an operator | ```→` is not an operator; use `->` `` | ```→` কোনো অপারেটর নয়; `->` ব্যবহার করুন`` | ```→` kono operator noy; `->` bebohar korun`` |

Requirements:

- `LEX-OP-001` covers any byte/scalar no slice owns (e.g. `× ÷ ≤ ≥ ≠ ± ·`,
  emoji, control characters other than tab/newline/CR). Where a known
  look-alike mapping exists (`×`→`*`, `÷`→`/`, `≤`→`<=`, `≥`→`>=`,
  `≠`→`!=`, `→`→`->`, `⇒`→`=>`, `…`→`...` reserved-note, full-width
  `＋－＊／＝`→ASCII), the suggestion is mandatory; otherwise the message
  names the character and its code point without inventing a suggestion.
  (`LEX-OP-003` is the specialised form of `LEX-OP-001` for look-alikes;
  one code may be merged into the other at implementation time if the
  message set stays identical — decision recorded then, not silently.)
- `LEX-OP-002` message varies per reserved spelling using the "suggested
  alternative" column of §3.2; each variant needs all three languages.
  Reserved tokens are still *emitted* (so the parser can continue and
  report further errors); the diagnostic is raised by whichever layer
  rejects them, with the token's span.
- Recovery: after `LEX-OP-001`, skip exactly one Unicode scalar and
  continue lexing, so one bad character yields one diagnostic, not a
  cascade. Lexing never aborts the whole file for an operator error.
- The Bangla/Banglish strings above are drafts for review by a fluent
  speaker before shipping; shipping English-only while they are "pending"
  violates rule 1. Draft status is recorded here honestly rather than
  presenting them as final.

## 10. Test plan (to be written; none exist yet)

Golden token-stream tests (input → exact kind sequence + spans):

1. **Every spelling alone:** each §3.1/§3.2 spelling lexes as its single
   kind with correct span, alone and between identifiers with/without spaces.
2. **Longest-match matrix:** every §4 numbered case verbatim, plus the
   exhaustive prefix family: for each multi-byte operator, all its proper
   prefixes followed by each of `=<>!&|?:.+-*/%` and EOF, asserting the
   longest-match result. (Generated table, checked in as goldens so a
   change is a visible diff.)
3. **Not-a-token cases:** every §3.3 spelling lexes as its parts.
4. **Boundary/EOF:** each operator prefix at EOF (§4.14); empty input;
   input that is only operators; operator immediately before/after
   newline, tab, CR, comment start (comment slice contract), string quote.
5. **Number boundary:** `1..10`, `1.5`, `1.5..2.5`, `1..=10`, `x.0`,
   `1...10` (→ `INT RES_DOT_DOT_DOT INT` — pinning that `...` wins over
   float+`..` readings).
6. **Question-mark edges:** §7.3 cases including `a?..b`, `a???b`, `a?.[i]`.
7. **Diagnostics:** each §9 code, each reserved spelling, each look-alike
   mapping, in all three languages (assert code + span + that all three
   renderings exist and are non-empty; prose snapshot per language).
8. **Recovery:** `a × b + c` yields one `LEX-OP-001` and the remaining
   tokens lex normally; multiple unknown characters yield one diagnostic
   each, in order, with correct spans.

Property / fuzz tests:

9. **Losslessness:** for arbitrary generated inputs, token lexemes + trivia
   concatenate to the exact input bytes.
10. **No panic / no hang / no OOB:** fuzz random bytes (including invalid
    UTF-8, NUL, truncated multi-byte sequences at EOF) — lexer always
    terminates with tokens and/or diagnostics. In the assembly seed this
    is exercised via the test harness feeding crafted buffers; the
    sentinel design (§8) is the primary defence, fuzzing is the check.
11. **Determinism:** same input lexed twice (and on each supported
    platform) yields byte-identical token streams.
12. **Span sanity:** spans are increasing, non-overlapping, within bounds,
    and `len` ∈ 1..=3 for every token from this slice.

## 11. Acceptance criteria — C / Rust / Go yardsticks

This slice is **done** only when all boxes are checked with evidence linked
(commit + CI run + numbers). Until then its status stays UNIMPLEMENTED.

Functional:

- [ ] Lexer implements §3–§7 exactly; §10 tests 1–8 pass in CI.
- [ ] §10 property/fuzz tests 9–12 pass in CI (fuzz run of recorded
      duration/seed, not a token gesture).
- [ ] All §9 diagnostics exist in English + Bangla + Banglish, fluent-speaker
      reviewed; no English-only path.
- [ ] Parser consumes the token set including `>>`-splitting (§5.4) or the
      generics slice records a different decision; reserved tokens produce
      `LEX-OP-002`, never a bare parse error.

Fast as C (Charter rule 2):

- [ ] Lexer throughput measured on a fixed corpus (operator-dense and
      realistic mixed source, corpus checked in) against an equivalent
      hand-written C lexer compiled `gcc -O2`, same machine, same corpus,
      median of ≥ 5 runs. Report MB/s for both and the ratio; geomean
      across corpora. **Target: ratio ≥ 0.9** (within 10% of C) for this
      slice; below target is reported as below target, not rounded up.
- [ ] No per-token allocation in the operator path (verified by design
      review + allocation counter in the benchmark harness, not by claim).

Memory-safe as Rust (Charter rule 3):

- [ ] Peek-past-EOF unrepresentable by construction (§8 sentinel/bounds),
      with the mechanism named in code comments.
- [ ] Fuzz evidence (test 10) with zero crashes/hangs/OOB; any `unsafe`
      (or raw assembly equivalent) in this path is explicit, minimal, and
      carries a written safety argument.
- [ ] Unknown/reserved input always yields diagnostics + recovery, never
      a crash, abort, or silent skip.

Compile fast as Go (Charter rule 4):

- [ ] End-to-end compile time on the §11 corpus measured against `go build`
      on an equivalent-size Go program, same machine, median of ≥ 5 runs,
      cold and warm cache reported separately. Lexing must be shown to be
      a small fraction (report the measured %) of total compile time, so
      this slice is provably not the bottleneck — or the numbers say it is,
      and that is reported instead.
- [ ] Single-pass O(n) behaviour demonstrated by scaling measurement
      (1×/2×/4× corpus → near-linear time), not just by asymptotic argument.

Honesty gate:

- [ ] README/status claims updated only with the measured numbers above;
      no "fast as C / safe as Rust / compiles like Go" claim for this slice
      before its row has numbers.

## 12. Open questions (for user / sibling slices; none block writing tests)

1. Keep `<=>` as core, or demote to reserved (§5.5)? Default in this spec: core.
2. Keep both `@` and `#`, or one attribute marker? Lexer emits both either way.
3. Keep `:=` alongside `=`? Lexer emits both either way.
4. Does the option/error model keep all of `?`, `?.`, `??` (§7.3)?
5. Channels: if permanently rejected, remove `<-` from reserved (§5.3) and
   accept the `a<-b` reading change with a migration note.
6. Optional indexing `?.[` (§7.3): decide before programs rely on `a?.[i]`
   tokenisation.
7. Bangla/Banglish diagnostic drafts (§9): fluent-speaker review and sign-off.

---

*Worker 06/100, suffix `_v2`. Spec/design/test-plan only. No code written,
no tests run, no benchmarks taken — by design for this slice. Next step on
user go-ahead: implement §8 in the bootstrap seed and land §10 goldens with it.*
