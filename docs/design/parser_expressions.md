# 12 — Parser: Expressions (v2)

Status: **SPEC / DESIGN ONLY — UNIMPLEMENTED.**
No parser code exists in this repo for this slice. Nothing in this document
is a claim that any behaviour below works, compiles, or has been measured.
Every "must" below is a requirement on a future implementation, to be
proven by the tests and acceptance gates in §10–§12 before it may be
described as done.

Scope of this slice, and only this slice:

- Expression precedence and associativity (the binding-power table).
- A Pratt (precedence-climbing) expression parser, designed for
  implementation in x86-64 assembly (the bootstrap seed language).
- Cast expressions.
- Call expressions (free functions and, syntactically, method calls).
- Indexing expressions.
- Field access and method-call postfix syntax.

Out of scope (owned by other slices; this document only states the
interface it needs from them): lexing, statements, declarations, types,
name resolution, type checking, ownership/borrow checking, code
generation, the standard library. Where this slice depends on an
undecided question from another slice, it says so explicitly instead of
inventing an answer.

Charter constraints that bind this slice (see `CHARTER.md`):

1. Trilingual 1:1:1 — English = Bangla script = Banglish. The parser
   must be language-agnostic: the lexer normalises every keyword alias
   (e.g. the cast keyword) to one token kind before the parser sees it.
   No precedence rule, error, or AST node may differ by source language.
   Concrete Bangla/Banglish spellings are owned by the lexicon slice and
   are **not** invented here.
2. Fast as C, memory-safe as Rust, compile-time fast as Go — each is a
   measured gate (§12), never a claim made from design alone.
3. Assembly-written bootstrap seed; self-hosting is the endgame. The
   design in §6 is therefore written as an assembly implementation
   plan, not pseudocode for a hosted language.

---

## 1. Design principles for expressions

1. **One precedence table, total and explicit.** Every operator has a
   numeric binding power and an associativity. There is no operator
   whose grouping is "whatever the parser happens to do".
2. **No implicit conversions in syntax.** A cast is always written.
   The parser never inserts a conversion node the user did not write;
   whether a written cast is *legal* is the type checker's question.
3. **Postfix binds tightest.** Calls, indexing, field access and
   method calls chain left-to-right and bind tighter than any prefix
   or infix operator, so `a.b(c)[d].e` needs no parentheses and means
   exactly one thing (§5.4).
4. **No C-style traps kept for familiarity.** Where C, Rust and Go
   disagree, this spec picks one, says which, and says why (§3.3).
   Known C traps (bitwise-vs-comparison precedence, dangling
   assignment-in-condition shape, comma operator) are not reproduced.
5. **Assignment is not an expression.** `a = b` is a statement, not a
   value-producing expression. This kills `if (a = b)` and chained
   assignment `a = b = c` at the grammar level rather than by lint.
   (Compound assignment `a += b` likewise statement-only.) This is a
   deliberate deviation from C; it matches Rust and Go.
6. **The parser builds syntax, not meaning.** It does not resolve
   names, infer types, check arity, check index bounds, or decide
   whether `x.y` is a field or a method. Those are later passes over
   the AST this slice produces (§7). This keeps the assembly parser
   small and single-pass.
7. **Errors are values, not crashes.** Malformed input produces a
   diagnostic with a source span and a recovery point; the parser
   never segfaults, loops forever, or reads past the token stream on
   any input, including adversarial input (§9).

---

## 2. Grammar (expression fragment)

EBNF. Terminals in quotes; `IDENT`, literals and keyword token kinds
come from the lexer slice. This grammar is the *surface* shape; the
actual parse is by binding powers (§3, §6), which must accept exactly
this language and group it exactly as §3 says.

```ebnf
expr        = binary_expr ;

binary_expr = unary_expr { binop unary_expr } ;   (* grouped by §3 *)

unary_expr  = prefix_op unary_expr
            | postfix_expr ;

prefix_op   = "-" | "!" | "~" | "*" | "&" ;
            (* negation, logical not, bitwise not, deref, address-of/borrow.
               Final operator set is subject to the operators slice;
               adding/removing one changes this list and §3 together. *)

postfix_expr = primary { postfix_op } ;

postfix_op  = call_args                 (* f(x, y)          *)
            | "[" expr "]"              (* a[i]             *)
            | "." IDENT                 (* a.b   field      *)
            | "." IDENT call_args       (* a.b(x) method    *)
            | "as" type_expr ;          (* x as T  cast     *)

call_args   = "(" [ expr { "," expr } [ "," ] ] ")" ;

primary     = literal
            | IDENT
            | "(" expr ")"
            | block_expr        (* owned by statements slice; interface §8 *)
            | if_expr           (* owned by control-flow slice; interface §8 *)
            ;
```

Notes:

- `"as"` is a token kind, not an English spelling. The lexer maps the
  English, Bangla-script and Banglish cast keywords to this one kind.
- `type_expr` is owned by the types slice. This slice requires only
  that parsing a type after `as` is unambiguous against a following
  operator (see §5.1, the `x as *const T` / multiplication ambiguity).
- Trailing comma in call arguments is allowed (`f(a, b,)`), matching
  Rust; it costs nothing in a Pratt parser and makes generated code
  and multi-line calls uniform. Go/C do not allow it; this is a
  deliberate, documented deviation.
- There is **no comma operator**: `,` separates call arguments and
  nothing else. `(a, b)` is a parse error in this slice unless a
  tuple slice later claims it; until then it must error, not silently
  parse as `b` (the C behaviour).
- There is **no ternary `?:`**. Conditional value selection is the
  `if` expression from the control-flow slice. This removes the
  lowest-precedence right-associative operator and its grouping
  surprises entirely.
- String/char/number literal *forms* are the lexer slice's; this
  slice consumes one literal token as one primary.

---

## 3. Precedence and associativity

### 3.1 Binding-power table

Higher number binds tighter. "Assoc." is associativity for operators
at the same level. This table is normative: the Pratt parser's table
in assembly (§6.3) must encode exactly these numbers (scaled as
needed), and the golden tests (§10) must pin every row.

| Level | Operators | Assoc. | Meaning |
|------:|-----------|--------|---------|
| 90 | `f(...)` `a[...]` `a.b` `a.b(...)` | left (chain) | call, index, field, method |
| 80 | `x as T` | left | cast |
| 70 | `-x` `!x` `~x` `*x` `&x` | right (prefix) | unary prefix |
| 60 | `*` `/` `%` | left | multiplicative |
| 50 | `+` `-` | left | additive |
| 40 | `<<` `>>` | left | shift |
| 30 | `&` | left | bitwise AND |
| 20 | `^` | left | bitwise XOR |
| 15 | `\|` | left | bitwise OR |
| 12 | `==` `!=` `<` `<=` `>` `>=` | **non-assoc.** | comparison |
| 10 | `&&` | left | logical AND |
| 5  | `\|\|` | left | logical OR |
| —  | `=` `+=` … | n/a | assignment: statement, not expression (§1.5) |
| —  | `,` | n/a | separator only, never an operator |

Worked groupings that follow from the table (all must be golden tests):

```text
a + b * c        ==  a + (b * c)
a * b + c        ==  (a * b) + c
a - b - c        ==  (a - b) - c          left assoc
a << 1 + 2       ==  a << (1 + 2)         additive tighter than shift
a & b == c       ==  (a & b) == c         bitwise tighter than comparison
a == b & c       ==  a == (b & c)         (same, both sides)
a && b || c      ==  (a && b) || c
!a == b          ==  (!a) == b
-a.b(c)[d]       ==  -(((a.b)(c))[d])     postfix tightest, prefix outside
x as i64 + 1     ==  (x as i64) + 1       cast tighter than additive
-x as i64        ==  (-x) as i64          cast looser than prefix — see §5.1
a < b < c        ==  PARSE ERROR          comparison is non-associative
```

### 3.2 Non-associative comparison

`a < b < c`, `a == b == c`, `a < b == c` are parse errors with a
dedicated diagnostic ("comparison operators do not chain; use `&&`
or parentheses"), in all three languages. Rationale: in C these parse
as `(a < b) < c`, comparing a boolean against `c` — a classic silent
bug. Rust rejects chaining; Go rejects it by typing. Pirbaba rejects
it syntactically, which is the earliest and clearest point.
Parenthesised `(a < b) == c` remains legal syntax (type checking may
still reject it). Implementation: after parsing a comparison at
level 12, if the next token is another comparison operator, error
rather than loop (§6.4).

### 3.3 Where C, Rust and Go disagree — decisions taken

| Question | C | Rust | Go | Pirbaba (this spec) |
|----------|---|------|----|---------------------|
| `a & b == c` | `a & (b == c)` | `(a & b) == c` | `(a & b) == c` | **`(a & b) == c`** — C's order is a historical accident; both modern languages fixed it. |
| Shift vs additive `a << 1 + 2` | `a << (1+2)` | `a << (1+2)` | `(a << 1) + 2` | **`a << (1+2)`** — C/Rust order; Go's is the outlier and surprises C/Rust readers. |
| Cast syntax | `(T)x` prefix | `x as T` postfix | `T(x)` call-like | **`x as T` postfix** — no ambiguity with parenthesised exprs or calls; chains read left-to-right with other postfix ops. |
| Cast vs unary `-x as T` | `-(T)x` n/a | `(-x) as T` | n/a | **`(-x) as T`** (cast level 80 < prefix 70 is *not* used; see §5.1 for the exact rule) |
| Assignment as expression | yes | no | no | **no** (§1.5) |
| Comma operator | yes | no | no | **no** (§2) |
| Ternary `?:` | yes | no (if-expr) | no (if stmt) | **no** (if-expr, other slice) |
| Comparison chaining | parses, wrong | error | type error | **parse error** (§3.2) |
| Trailing comma in calls | no | yes | no | **yes** (§2) |

Any future change to a row of this table is a spec change: update
this table, the assembly binding-power table, and the golden tests in
the same commit. Silent drift between the three is a defect.

### 3.4 What precedence does *not* decide

Precedence groups syntax only. It does not decide evaluation order of
operands, short-circuiting (`&&`/`||` semantics belong to the
semantics slice, though the AST must preserve the tree shape that
makes short-circuit possible), overflow behaviour, or whether an
operation is legal for the operand types. The parser must not
constant-fold, reassociate, or otherwise rewrite the tree: `a + b + c`
parses to `(a + b) + c` even if a later pass proves reassociation
safe. (This matters for float semantics and for honest diagnostics.)

---

## 4. Primary expressions

- **Literal**: one lexer token → one `Literal` node carrying the
  token's span and raw lexeme reference. The parser does not convert
  the lexeme to a value; range checking (e.g. integer literal too
  large for its inferred type) is a later pass. The parser must,
  however, reject a literal token kind it does not recognise rather
  than guess.
- **Identifier**: one `Name` node. Path-qualified names (`a::b::c`
  or similar) are owned by the modules/names slice; if that slice
  adopts a path separator, it must state its binding power relative
  to level 90 here before implementation. Until then, a path
  separator token in expression position is a parse error, not a
  guess.
- **Parenthesised**: `(` expr `)` returns the inner node directly —
  parentheses group, they do not create a node — but the inner node's
  span is widened to include the parentheses for diagnostics.
  Empty `()` is a parse error in this slice (unit/tuple is another
  slice's decision; erroring now is honest, guessing is not).
- **Block / if expressions**: parsed by their owning slices via the
  interface in §8. This slice treats the returned node as a primary
  that postfix operators may apply to only if that slice says so;
  default until decided: postfix after a block/if primary is a parse
  error suggesting parentheses. (Rust allows some of these; the
  ambiguity with statement position is real and must be decided
  deliberately, not by accident.)

---

## 5. Postfix and cast expressions

All postfix forms share level 90 (cast: level 80, §5.1) and chain
left-to-right: `a.b(c)[d].e(f)` is
`MethodCall(Field(Index(Call(Field(a,b),c),d),e),f)` — each step
wraps the whole previous expression. There is no limit in the grammar
on chain length; implementation limits are §9.3.

### 5.1 Casts: `x as T`

- Syntax: postfix `as` followed by a type expression. Chains:
  `x as i32 as i64` is `(x as i32) as i64` (left-associative).
- Binding: cast binds tighter than every binary operator
  (`x as i64 + 1` is `(x as i64) + 1`; `a * b as i64` is
  `a * (b as i64)`) and looser than call/index/field
  (`a.b as i64` is `(a.b) as i64`; `f(x) as i64` is `(f(x)) as i64`).
- Cast vs prefix unary: `-x as i64` is `(-x) as i64`, and
  `*p as i64` is `(*p) as i64`. I.e. a prefix operator applies to
  its operand *before* an enclosing cast. In binding-power terms the
  cast's left binding power (80) is above binary levels but the
  prefix parse (§6.2) parses its operand with a minimum binding
  power that stops before consuming a following `as` at the same
  level, letting the outer postfix loop claim it. The exact numbers
  are pinned by tests, not by this prose: `-x as i64`, `!x as bool`
  (type error later, parse shape now), `&x as *const T`-shaped input
  if pointer types exist.
  - Open dependency: whether raw-pointer types exist at all, and
    their spelling, is the types/unsafe slice's decision. This spec
    requires only that *if* a type can begin with `*` or `&`, the
    type parser consumes it greedily so `x as *const T` can never be
    misread as `(x as *const) * T` or similar. The type parser owns
    that guarantee; the expression parser must not peek inside.
- The parser records the cast target as a type-AST reference. It does
  **not** decide legality: numeric widening/narrowing, sign change,
  float↔int, pointer↔int, reference casts — all are type-checker
  rules. In particular the parser must accept syntactically any
  `expr as type` and let the checker produce the diagnostic, so that
  error messages can be about types, not about parse failure.
- No C-style `(T)x` cast and no Go-style `T(x)` cast: `(i64)x` parses
  as parenthesised `i64` followed by `x`, which is then a parse error
  (two primaries in a row) with a diagnostic suggesting `x as i64`.
  That suggestion text is required, in all three languages, because
  C programmers *will* write this.

### 5.2 Calls: `f(a, b)`

- Callee is any postfix-chain expression: `f(x)`, `a.b(x)` (method,
  §5.4), `(f)(x)`, `a[i](x)`, `f(x)(y)` (call of a call result) are
  all syntactically legal. Whether the callee is callable is a type
  question.
- Arguments are full expressions separated by `,`; each argument is
  parsed with minimum binding power 0 (loosest), so `f(a + b, c * d)`
  groups inside each argument. A trailing comma is allowed (§2).
  `f(,)` and `f(a,,b)` are parse errors at the offending comma.
- No named/keyword arguments in this slice. If a later slice adds
  them, it must define them against this grammar; until then
  `f(x = 1)` is a parse error (assignment is not an expression, §1.5),
  and the diagnostic must not claim named arguments exist.
- The parser does not check arity, argument types, or whether `f`
  exists. It records argument count and each argument node in order.
- Call node span covers callee start through the closing `)`.

### 5.3 Indexing: `a[i]`

- Syntax: postfix `[` expr `]`. The index is a full expression:
  `a[i + 1]`, `a[f(x)]`, `a[b[c]]` all parse. Chains: `a[i][j]` is
  `(a[i])[j]`.
- Empty index `a[]` is a parse error. Slice/range syntax
  (`a[1..3]`, `a[..]`) is **not** in this slice: if a ranges slice
  adopts it, it extends this production; until then `..` inside
  brackets is a parse error, not a silent extension.
- Bounds checking is not a parse concern, but the AST must preserve
  the index expression and span so the checker/codegen can emit a
  bounds check with an accurate location (charter: memory-safe as
  Rust; an unchecked index must be impossible to express without an
  explicit `unsafe` construct owned by another slice).
- Multi-dimensional syntax `a[i, j]` is not supported: `,` inside
  brackets is a parse error. (Tuple-index sugar, if ever wanted, is a
  separate decision.)

### 5.4 Field access and method calls: `a.b`, `a.b(x)`

- Syntax: postfix `.` `IDENT`, optionally followed immediately (in
  token terms; whitespace is the lexer's business) by call
  arguments. `a.b(x)` is one `MethodCall` node, **not** a `Call`
  whose callee is `Field(a, b)` — the distinction matters because
  method resolution (receiver, autoref/autoderef if any) is a later
  pass that needs to know the user wrote method syntax. Conversely
  `(a.b)(x)` *is* a plain `Call` of a field value, and the parser
  must keep the two shapes distinct. Golden tests pin both.
- `a.0` (tuple-field syntax) is not in this slice: `.` followed by a
  numeric literal is a parse error unless a tuples slice claims it.
- The member name is a single identifier token. Keywords as member
  names (`a.type`, `a.match`-shaped) are rejected by default; if the
  lexicon slice wants contextual keywords, it must say which ones and
  this section updates with it. Default-reject is the honest state.
- The parser does not decide field-vs-method existence, visibility,
  or receiver adjustment. It records: receiver node, member name
  (lexeme reference + span), and for method calls the argument list.
- A `.` not followed by an identifier is a parse error at the `.`
  span, with recovery per §9.2. `a.` at end of input must error,
  never hang or read past the token stream.

---

## 6. Pratt parser design (assembly bootstrap)

### 6.1 Shape of the algorithm

Classic precedence climbing. Two mutually recursive routines plus a
postfix loop; no generated tables beyond the binding-power table, no
backtracking, one token of lookahead. This is chosen because it is
small enough to write and audit in assembly, linear-time, and makes
the precedence table *data* (§6.3) rather than control flow — so
§3.1 and the code can be diffed against each other.

```text
parse_expr(min_bp):                 ; returns AST node index, or error
    lhs = parse_prefix()            ; primary or prefix-op expression
    loop:
        op = peek()
        if op is postfix (call/index/field/method/cast):
            if POSTFIX_BP < min_bp: break
            lhs = parse_postfix(lhs, op)     ; consumes op + operands
            continue
        if op is not a binary operator: break
        (l_bp, r_bp) = binding_powers(op)    ; §6.3
        if l_bp < min_bp: break
        consume op
        if op is comparison and next-after-rhs is comparison: error (§3.2)
        rhs = parse_expr(r_bp)
        lhs = make_binary(op, lhs, rhs)
    return lhs

parse_prefix():
    if peek() is prefix op:
        consume; operand = parse_expr(PREFIX_BP)   ; right-assoc by construction
        return make_unary(op, operand)
    return parse_primary()          ; literal / name / '(' expr ')' / §8 hooks
```

Left associativity: `r_bp = l_bp + 1` (the recursive call refuses
operators of equal level, so the outer loop folds them left).
Right associativity (prefix only, in this slice): operand parsed
with `min_bp` at the prefix level so `- -x` and `!!x` nest right.
No right-associative *binary* operator exists in §3.1; if one is
added later (e.g. power `**`), it is `r_bp = l_bp` and a table row,
not new control flow.

### 6.2 Assembly implementation plan

Target: x86-64, the bootstrap seed. This is a plan, not code; every
register/stack choice below must be re-checked against the calling
convention the bootstrap slice actually adopts. If that slice chooses
a different convention, this section updates — the algorithm and the
table do not.

- **Token stream**: an array of fixed-size token records produced by
  the lexer slice (kind, span start, span length, lexeme offset —
  exact layout owned by the lexer/AST slices). The parser holds a
  cursor index in a callee-saved register (proposed: `r12`) and the
  token base pointer in another (proposed: `r13`). `peek` is a load
  of `kind` at `[r13 + r12*TOKENSIZE]`; `advance` is `inc r12` with
  a bounds check against the token count (proposed: `r14`) so the
  cursor can never pass the final EOF token. EOF is a real token
  kind, repeated conceptually: peeking at EOF always yields EOF.
- **AST arena**: nodes are fixed-size records in a bump-allocated
  arena (layout owned by the AST slice). `make_binary`/`make_unary`/
  postfix constructors bump the arena pointer, write kind + child
  indices + span, and return the node index in `rax`. Node indices,
  not pointers, are stored in parent nodes, so arena growth (if the
  arena slice implements it) cannot invalidate references. Arena
  exhaustion is a clean diagnostic, never a wrap or overwrite (§9.3).
- **Recursion**: `parse_expr` recursion depth is bounded by input
  nesting (parentheses, prefix chains, right-nested operands).
  Assembly recursion uses the machine stack; each frame is small and
  fixed (saved `lhs`, `min_bp`, return address, callee-saved regs).
  A depth counter (proposed: a memory word incremented on entry,
  decremented on exit) enforces the §9.3 limit and turns stack
  exhaustion into a diagnostic. Unbounded recursion on adversarial
  input (`((((((…` × 1,000,000) is a denial-of-service bug, not a
  curiosity, and is tested as such (§10).
- **Binding-power lookup**: operator token kind → table index →
  packed `(l_bp, r_bp, node_kind)` word (§6.3). One indexed load,
  no branch chain per operator. Non-operator kinds map to a sentinel
  entry with `l_bp = 0`, which terminates the loop by the
  `l_bp < min_bp` check (with `min_bp ≥ 1` at top level) — the loop
  needs no separate "is operator" test on the hot path.
- **Postfix dispatch**: `(`/`[`/`.`/`as` are recognised by kind
  comparison before the binary lookup. Each postfix form is a small
  routine taking `lhs` in a register and returning the wrapped node.
  Call/index argument parsing re-enters `parse_expr(1)` (loosest) and
  then expects `,`/`)` or `]` respectively (§9.2 on mismatch).
- **Errors**: a single error path. On error, the routine records
  (diagnostic code, span) into a diagnostics buffer owned by the
  diagnostics slice, sets a sticky error flag, and unwinds by
  returning a distinguished `ERROR` node index (proposed: 0, with
  node 0 of the arena reserved as the error node). Callers check for
  `ERROR` after each recursive call and propagate it without building
  further nodes on top of it. No `longjmp`-style trickery in the
  bootstrap; explicit checks are auditable in assembly. Recovery
  (§9.2) happens at statement level, owned by the statements slice;
  this slice guarantees only that it stops cleanly and reports the
  first error accurately.
- **No allocation in the loop** beyond arena bumps; no hashing, no
  string comparison (member names and identifiers are lexeme
  references; interning, if any, is the lexer/names slice). This is
  what makes the Go-compile-speed gate (§12) plausible — plausibility
  is not a measurement, and §12 requires the measurement.

### 6.3 Binding-power table (normative encoding)

Levels from §3.1, encoded as `(l_bp, r_bp)` pairs for the table in
§6.2. Postfix and prefix are handled structurally, not via this
table, but their effective levels are listed so the whole ordering
can be reviewed in one place.

| Operator(s) | l_bp | r_bp | Assoc. |
|-------------|-----:|-----:|--------|
| `\|\|` | 5 | 6 | left |
| `&&` | 10 | 11 | left |
| `==` `!=` `<` `<=` `>` `>=` | 12 | 13 | non-assoc. (§3.2 check) |
| `\|` | 15 | 16 | left |
| `^` | 20 | 21 | left |
| `&` (binary) | 30 | 31 | left |
| `<<` `>>` | 40 | 41 | left |
| `+` `-` (binary) | 50 | 51 | left |
| `*` `/` `%` | 60 | 61 | left |
| prefix `-` `!` `~` `*` `&` | — | operand min_bp 70 | right |
| cast `as` | 80 (postfix check) | — | left (chain) |
| call/index/field/method | 90 (postfix check) | — | left (chain) |

Ambiguity the table must not create: `*` and `&` and `-` are both
prefix and binary. Position decides: `parse_prefix` sees them in
operand position; the loop sees them in operator position. `a * -b`
is `a * (-b)`; `a - -b` is `a - (-b)`; `&a & b` is `(&a) & b`.
All three are golden tests. The lexer must emit one token kind per
spelling; prefix-vs-binary is the parser's contextual decision, never
the lexer's.

### 6.4 Comparison chaining check

After parsing the RHS of a comparison, if `peek()` is a comparison
operator, emit the §3.2 diagnostic spanning the second operator and
return `ERROR`. (Equivalently: parse comparisons with a flag. The
observable behaviour — one clear error, no tree — is what is
specified; the mechanism is the implementer's choice, recorded in
code comments when written.)

---

## 7. AST nodes produced by this slice

Node kinds (names are this spec's; numeric values owned by AST slice):

| Node | Children / payload | Span |
|------|--------------------|------|
| `Literal` | lexeme ref, literal kind | token span |
| `Name` | lexeme ref | token span |
| `Unary` | op kind, operand | op start → operand end |
| `Binary` | op kind, lhs, rhs | lhs start → rhs end |
| `Cast` | operand, type-AST ref | operand start → type end |
| `Call` | callee, arg list (count + indices) | callee start → `)` |
| `Index` | base, index expr | base start → `]` |
| `Field` | base, member lexeme ref | base start → member end |
| `MethodCall` | receiver, member lexeme ref, arg list | receiver start → `)` |
| `Error` | diagnostic ref | offending span |

Requirements: every node carries a span (diagnostics in later passes
depend on it); child references are arena indices (§6.2); argument
lists preserve source order and count exactly; the tree is the
*unrewritten* grouping of §3.4. A debug AST-dump format (S-expression
style, e.g. `(+ a (* b c))`, `(call (field a b) c)`,
`(cast x i64)`, `(index a i)`, `(method a b (args c))`) is required
as the test oracle (§10) — its exact spelling is fixed when the
first golden test is written, then frozen; changing it means
regenerating every golden file deliberately, in the open.

---

## 8. Interfaces with other slices

- **Lexer → parser**: token array + EOF token (§6.2); keyword aliases
  already normalised to kinds (trilingual rule); spans on every
  token. If the lexer reports its own errors, the parser still
  receives a well-formed token array ending in EOF.
- **Types slice**: `parse_type` entry point for cast targets, with
  the greedy-consumption guarantee of §5.1; type-AST reference type.
- **Statements slice**: calls `parse_expr` for expression statements,
  conditions, initialisers, return values; owns error recovery and
  synchronisation after an `ERROR` node; owns the rule that
  assignment is a statement (§1.5) and its diagnostic when `=` appears
  where an expression was expected to end.
- **Control-flow / blocks slice**: `parse_primary` hooks for block
  and `if` expressions, and the postfix-after-block decision (§4).
- **Diagnostics slice**: diagnostic codes for every error in §9.1,
  each with English, Bangla-script and Banglish renderings (1:1:1 —
  a diagnostic existing in one language only is a charter violation
  and a test failure, §10).
- **Checker/codegen**: consume §7 nodes; own all legality, bounds
  checks, method resolution, and evaluation-order semantics.

Until a depended-on slice lands, this slice is implemented against
the interface as written here and tested with stub tokens/types
(§10); a stub is test scaffolding, never shipped behaviour.

---

## 9. Errors, recovery, limits

### 9.1 Required diagnostics (each trilingual, each with span)

1. Expected expression, found `X` (e.g. `a + )`, `f(,)`, leading `*`
   where `*` cannot start an operand — note `*p` *can*, §6.3).
2. Comparison operators do not chain (§3.2).
3. Expected `)` / `]` after call/index, found `X` (span of `X`;
   secondary span of the opening bracket where the diagnostics slice
   supports it).
4. Expected member name after `.`, found `X`.
5. Expected type after `as`, found `X`.
6. Two primaries in a row (`a b`, `(i64)x`) — with the cast
   suggestion for the parenthesised-type shape (§5.1).
7. Unexpected EOF inside any construct above (span = EOF position;
   message names the unclosed construct).
8. Nesting too deep / arena exhausted (§9.3) — a limit diagnostic,
   never a crash.

### 9.2 Recovery contract

This slice reports the first error accurately and returns `ERROR`;
it does not attempt intra-expression recovery (guessing where the
user "meant" an expression to end produces cascades of secondary
errors). Statement-level synchronisation (skip to `;` / `}` / EOF)
is the statements slice's, built on the guarantee that this slice
always terminates, always leaves the cursor within the token array,
and never consumes the EOF token.

### 9.3 Limits (explicit, tested, diagnosed)

- Maximum expression nesting depth: a named constant, chosen by the
  bootstrap slice against measured stack frame size, enforced by the
  §6.2 depth counter. Exceeding it is diagnostic 8, not a segfault.
- Arena capacity: exhaustion is diagnostic 8, not wraparound.
- Token cursor: never advances past EOF (§6.2).
- No input — empty, binary garbage tokenised as errors, 10⁶ opening
  parentheses, 10⁶ postfix `.a` — may crash, hang, or take
  super-linear time. The Pratt loop is linear in tokens consumed;
  each token is consumed once, each node created once.

---

## 10. Test plan

No test below exists yet. This is the plan an implementation must
satisfy; "tests pass" may only be claimed from an actual run (§12).

1. **Golden AST tests** (primary oracle): source snippet →
   S-expression dump (§7), compared byte-for-byte. Minimum coverage:
   every row of §3.1; every worked grouping in §3.1; every row of
   §3.3; prefix/binary ambiguity trio of §6.3; cast chains and
   cast-vs-prefix (§5.1); call/index/field/method chains incl.
   `a.b(c)[d].e(f)`, `(a.b)(x)` vs `a.b(x)` (§5.4), `f(x)(y)`,
   `a[i][j]`; trailing comma; parenthesised widening of spans
   (dump includes spans in a span-checking variant of the harness).
2. **Precedence matrix test**: for every ordered pair of binary
   operators `(op1, op2)`, `a op1 b op2 c` groups per §3.1. Generated
   from the table, not hand-written per pair, so a table edit that
   breaks a pair fails loudly. Comparison pairs expect the §3.2
   error instead of a tree.
3. **Error tests**: every diagnostic in §9.1 triggered at least once,
   asserting code + span + that parsing terminates with `ERROR`;
   each rendered in English, Bangla script and Banglish, asserting
   all three exist and are non-empty (1:1:1 gate).
4. **Trilingual equivalence tests**: the same expression written with
   English, Bangla-script and Banglish keywords (cast at minimum;
   any keyword this slice touches) produces byte-identical AST dumps.
   Spellings come from the lexicon slice when it lands; until then
   this test is written against token kinds and marked pending —
   pending is reported as pending, never as passing.
5. **Robustness / fuzz tests**: random token streams and mutated
   valid expressions fed to the parser; assert termination, cursor
   in bounds, no crash, linear-ish time. Adversarial cases from
   §9.3 (deep nesting, long postfix chains) as fixed regression
   inputs. In the bootstrap this runs against the assembly binary;
   the harness is owned by the testing slice.
6. **Differential grouping tests** (where semantics overlap):
   expressions whose grouping C/Rust/Go agree on must group the same
   here; where they disagree, §3.3 is the oracle, not any one
   language. Implemented as golden tests annotated with the
   reference language, not by invoking foreign compilers in the test
   loop (that belongs to benchmarking, §12).

---

## 11. Acceptance criteria for this slice

This slice is "done" only when **all** of the following hold, each
evidenced by a run, not asserted:

- [ ] Assembly implementation of §6 exists in the bootstrap seed and
      parses exactly the grammar of §2 — no more (error tests prove
      the "no more"), no less (golden tests prove the "no less").
- [ ] §3.1 table, assembly binding-power table, and golden tests
      agree; the precedence-matrix test (§10.2) is green.
- [ ] Casts, calls, indexing, field and method postfix all satisfy
      §5, including the `a.b(x)` vs `(a.b)(x)` distinction.
- [ ] Every §9.1 diagnostic exists in all three languages with a
      correct span; trilingual AST-equivalence (§10.4) is green or
      explicitly still pending on the lexicon slice (in which case
      this slice is *not* done, however green everything else is).
- [ ] Fuzz/robustness suite (§10.5) green, including adversarial
      depth/chain inputs; limits (§9.3) produce diagnostics, never
      crashes.
- [ ] No constant folding, reassociation, or other tree rewriting in
      the parser (§3.4) — verified by golden tests on shapes a
      folder would change (`1 + 2 * 3` stays `(+ 1 (* 2 3))`).
- [ ] §12 measurements taken and reported with numbers, whatever
      they show. A missed performance gate does not block calling
      the *parser* correct, but it blocks any "fast as …" claim.

---

## 12. C / Rust / Go criteria (measured, never claimed)

Charter: fast as C, memory-safe as Rust, compile-time fast as Go.
For a *parser* slice these decompose as follows. All measurements
are future work; this document contains no numbers because none
exist yet.

### 12.1 Compile-time speed (vs Go)

- Metric: wall-clock time to lex+parse (and, once later slices
  exist, full compile) a fixed corpus of expression-heavy `.prr`
  files, vs `go build` / `rustc` / `gcc -O2` on equivalent programs
  in each language, same machine, same corpus size in tokens,
  median of N runs with N and machine recorded.
- Gate (proposed, to be ratified by the user): parse throughput in
  tokens/second within 2× of Go's front end on the same corpus at
  bootstrap stage, tightening as self-hosting approaches. The Pratt
  design (§6.2: one lookahead, table lookup, arena bumps, no
  hashing) is chosen to make this attainable; attainability is
  proven only by the measurement.
- The corpus and harness are owned by the benchmarking slice; this
  slice supplies expression-heavy corpus files once it is
  implemented.

### 12.2 Runtime speed (vs C)

- The parser itself has no runtime-speed criterion; generated code
  does. This slice's obligation is negative: the AST must not force
  slow code. Concretely — grouping is exactly §3 (no hidden
  temporaries or conversions inserted, §1.2), call/index/field nodes
  carry enough span/type-ref information for direct codegen, and
  index nodes preserve what a bounds-check-elision pass needs.
- Gate: owned by codegen/benchmark slices (`gcc -O2` geomean per the
  charter). This slice is re-opened if a benchmark shows an AST
  shape from §7 forcing a slowdown.

### 12.3 Memory safety (vs Rust)

- Parser-level: no input causes out-of-bounds token/arena access,
  stack exhaustion, or non-termination (§9.3, §10.5). The bootstrap
  assembly is itself audited for the cursor/arena/depth checks of
  §6.2 — in assembly there is no compiler to catch their absence,
  so each check is a named, reviewable instruction sequence, and
  removing one must fail a test.
- Language-level: this slice must not make unsafe programs
  expressible by syntax. Indexing always produces an `Index` node
  the checker can bounds-check (§5.3); deref/address-of prefix ops
  produce `Unary` nodes the ownership checker can govern; there is
  no syntax here that reaches memory without a node a later pass
  sees. Whether the *language* is as safe as Rust is the ownership
  slice's gate; this slice's gate is that it never bypasses it.

---

## 13. Open questions (for the user / owning slices)

1. Final prefix-operator set (`&` borrow vs address-of spelling,
   raw-pointer deref existence) — operators + unsafe slices.
2. Path-qualified names in expressions and their binding power (§4).
3. Postfix after block/`if` primaries (§4) — allow (Rust-like) or
   require parentheses?
4. Tuple/unit syntax claim on `()` and `a.0` (§4, §5.4), and
   range/slice syntax claim on `a[..]` (§5.3).
5. Contextual keywords as member names (§5.4).
6. Nesting-depth limit value and arena sizing (§9.3) — bootstrap
   slice, against measured frame size.
7. Ratify or amend the §12.1 compile-speed gate (2× of Go front end
   at bootstrap) and the corpus it is measured on.

Until each is decided, the default stated in its section (usually:
parse error, honestly reported) is the specified behaviour.
