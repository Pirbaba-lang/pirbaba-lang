# Pirbaba v2 — 13. Parser: Control Flow Grammar (Trilingual)

| Field | Value |
|---|---|
| Slice | `if` / `while` / `loop` / `for` / `match` / `break` / `continue` / `return` / `defer` |
| Status | **SPEC ONLY — UNIMPLEMENTED** |
| Repo state at writing | `~/workspace/pirba` contains no parser, lexer, AST, or tests for this slice |
| Gate moved by this document | **None.** A specification is not a wired compiler feature |
| Languages | English · বাংলা (Bangla script) · Banglish (Roman Bangla) — full parity, same-to-same |

> **Honesty rule.** Nothing in this file may be quoted as "Pirbaba supports X".
> Every construct below is a *proposal to be implemented and proven*.
> It becomes true only when §11 acceptance tests pass in the wired compiler,
> with the same program written three ways producing the same AST and the
> same behaviour. Until then: **unimplemented, unverified.**

---

## 1. Goals and non-goals

### 1.1 Goals

1. **One grammar, three spellings.** Control flow is defined once. Each
   keyword has exactly three canonical spellings (English / বাংলা / Banglish)
   that lex to the *same token kind* and parse to the *same AST node*.
   There is no "Bangla subset" and no English-only feature.
2. **Readable by a 10-year-old, safe for a systems programmer.** Keywords say
   what they do in plain words; the semantics underneath are strict
   (typed conditions, exhaustive `match`, scoped `defer`).
3. **No classic traps.** No dangling-`else`, no implicit truthiness, no
   `switch` fallthrough, no unbraced bodies, no `goto`, no comma-operator
   `for` header, no assignment-as-condition.
4. **Expression where it pays, statement where it is clearer.**
   `if`, `match`, and labelled `loop` may produce a value; `while` and
   `for` are statements only (see §4.6 for why).
5. **Diagnostics are trilingual too.** Every parse/semantic error in this
   slice has one stable error code and three message renderings of equal
   information content (§9).

### 1.2 Non-goals (explicitly out of this slice)

- `goto`, labels-as-jump-targets (labels exist only for `break`/`continue`, §4.7).
- Exceptions / `try`/`catch`, generators / `yield`, `async`/`await`,
  coroutines. Error propagation (`?`-style) is a separate slice; this slice
  only fixes how it must interact with `defer` and `return` (§7.4).
- `do … while`, C-style three-clause `for (init; cond; step)`, ternary `?:`.
  Each is rejected with a targeted diagnostic, not silently accepted (§9.3).
- Pattern grammar in full: §4.5 defines only the pattern *slots* `match`
  needs. Binding modes, or-patterns, range patterns, struct destructuring
  belong to the patterns slice and must plug into those slots unchanged.

---

## 2. Trilingual keyword table (canonical)

These spellings are **proposed canonical forms**. Changing any cell is a
language change requiring the parity tests in §10 to be re-run; adding a
fourth alias is forbidden (aliases drift, then parity dies).

| Token kind | English | বাংলা | Banglish | Plain meaning |
|---|---|---|---|---|
| `KW_IF` | `if` | `যদি` | `jodi` | if |
| `KW_ELSE` | `else` | `নাহলে` | `nahole` | otherwise |
| `KW_WHILE` | `while` | `যতক্ষণ` | `jotokkhon` | as long as |
| `KW_LOOP` | `loop` | `বারবার` | `barbar` | again and again (forever, until `break`) |
| `KW_FOR` | `for` | `প্রতিটি` | `protiti` | for each |
| `KW_IN` | `in` | `থেকে` | `theke` | from / in (iterator source) |
| `KW_MATCH` | `match` | `মিলাও` | `milao` | match / compare against cases |
| `KW_BREAK` | `break` | `থামো` | `thamo` | stop |
| `KW_CONTINUE` | `continue` | `পরেরটায়_যাও` | `porertay_jao` | go to the next one |
| `KW_RETURN` | `return` | `ফেরত_দাও` | `ferot_dao` | give back |
| `KW_DEFER` | `defer` | `শেষে_করো` | `sheshe_koro` | do at the end |
| `KW_TRUE` | `true` | `সত্য` | `sotto` | true |
| `KW_FALSE` | `false` | `মিথ্যা` | `mittha` | false |

Rules:

- **R2.1 Reserved in all three forms, always.** `jodi`, `যদি`, and `if` are
  reserved even inside a file written mostly in another language. A variable
  may not be named any of the 39 spellings above. This is what makes mixed
  files and copy-paste between languages safe.
- **R2.2 Mixing is legal.** A single file — even a single construct — may mix
  spellings: `যদি x > 0 { ফেরত_দাও x } else { return 0 }` must parse.
  Style linters may warn; the parser must not reject.
- **R2.3 Normalisation point is the lexer.** The parser never sees which
  spelling was used, except via the token's source span / original text,
  retained solely for diagnostics and formatters. AST dumps (§10) must be
  identical across spellings once spans are stripped.
- **R2.4 Unicode.** বাংলা keywords are matched after NFC normalisation of
  the source. Identifiers follow the identifier slice (XID + `_`); keyword
  recognition happens on the whole identifier, never a prefix
  (`jodi2`, `যদিক` are identifiers, not `if` + junk).
- **R2.5 No transliteration guessing.** `jody`, `যদী`, `thamo2` are not
  keywords. Near-miss spellings get a "did you mean …?" diagnostic (§9),
  never silent acceptance.

### 2.1 The same program, three ways (normative example)

```pirbaba
// English
fn clamp_positive(n: i64) -> i64 {
    if n < 0 {
        return 0
    } else {
        return n
    }
}
```

```pirbaba
// বাংলা  (fn / types shown in English: they belong to other slices)
fn clamp_positive(n: i64) -> i64 {
    যদি n < 0 {
        ফেরত_দাও 0
    } নাহলে {
        ফেরত_দাও n
    }
}
```

```pirbaba
// Banglish
fn clamp_positive(n: i64) -> i64 {
    jodi n < 0 {
        ferot_dao 0
    } nahole {
        ferot_dao n
    }
}
```

All three **must** produce byte-identical span-stripped AST dumps and
identical exit behaviour. This triple is acceptance test **CF-PARITY-01**.

---

## 3. Grammar (EBNF)

Notation: `*` zero-or-more, `?` optional, `|` choice, `"…"` literal token,
`KW_*` token kinds from §2 (any of the three spellings). `Block`,
`Expr`, `Pattern`, `Ident`, `Label` are defined by their own slices;
the contracts this slice requires of them are stated inline.

```ebnf
Statement      = IfStmt | WhileStmt | LoopStmt | ForStmt | MatchStmt
               | BreakStmt | ContinueStmt | ReturnStmt | DeferStmt
               | Block | ExprStmt | DeclStmt ;        (* other slices *)

Block          = "{" Statement* TailExpr? "}" ;
               (* TailExpr: final expression without ";", the block's value.
                  Owned by the expressions slice; control flow relies on it
                  for value-producing if/match/loop. *)

(* ---- if ---- *)
IfExpr         = KW_IF Expr Block
                 ( KW_ELSE ( IfExpr | Block ) )? ;
               (* No parentheses around the condition. Condition is a
                  "no-struct-literal" expression context (§5.2) so that
                  `if x { }` cannot be misread. *)

(* ---- loops ---- *)
WhileStmt      = Label? KW_WHILE Expr Block ;
LoopExpr       = Label? KW_LOOP Block ;
ForStmt        = Label? KW_FOR Pattern KW_IN Expr Block ;
               (* Expr here is an iterator/range expression, same
                  no-struct-literal context as the if-condition. *)

Label          = "'" Ident ;        (* e.g. 'outer — see §4.7 *)

(* ---- match ---- *)
MatchExpr      = KW_MATCH Expr "{" MatchArm ( "," MatchArm )* ","? "}" ;
MatchArm       = Pattern ( KW_IF Expr )? "=>" ( Block | Expr ) ;
               (* Guard reuses KW_IF: `x যদি x > 0 => …` / `x jodi x > 0 => …`.
                  Arm body: block, or expression terminated by ",".
                  No fallthrough, ever. *)

(* ---- jumps ---- *)
BreakStmt      = KW_BREAK Label? Expr? ";"? ;
ContinueStmt   = KW_CONTINUE Label? ";"? ;
ReturnStmt     = KW_RETURN Expr? ";"? ;
DeferStmt      = KW_DEFER ( Block | ExprStmtNoSemi ) ";"? ;
               (* §4.8: deferred unit is a block or a single call expression. *)
```

Statement termination (`;` vs newline) is owned by the lexer/statements
slice; this grammar writes `";"?` to mean "whatever that slice mandates,
applied uniformly". Control-flow constructs ending in `}` never require a
following `;` when used as statements, and must not be *required* to have
one. If used as a value (`let x = if … { } else { };`) the enclosing
declaration's terminator applies.

---

## 4. Semantics per construct

### 4.1 `if` / `যদি` / `jodi`

- Condition **must** be `bool`. Integers, pointers, optionals, strings are
  a type error — no truthiness (C's `if (p)`, Go already agrees, Rust agrees;
  Pirbaba sides with Rust/Go). Write `যদি p আছে` style checks explicitly
  via whatever the optionals slice provides.
- Assignment in condition is impossible by construction: `=` is not an
  expression operator in Pirbaba (statement-level only), so C's
  `if (x = 0)` bug class cannot be written.
- Bodies are **always blocks**. `if c return 1` is a parse error with a
  fix-it suggesting braces. This kills dangling-`else` and the
  "added a second line, silently unguarded" bug.
- `else if` chains: `KW_ELSE` followed by `IfExpr` (not a block) is the
  chain form; it is sugar for a nested `if` in the else position and must
  produce the nested AST (no special chain node — formatters may re-flatten).
- As an **expression**, both branches are required and must unify to one
  type; a missing `else` in value position is error `CF-E102` (§9).
  As a **statement**, `else` is optional and branch values are discarded
  (with an unused-value warning if a branch tail is non-`()`).

### 4.2 `while` / `যতক্ষণ` / `jotokkhon`

- Condition re-evaluated before each iteration; must be `bool`.
- Statement only: `let x = while …` is error `CF-E103` suggesting `loop`
  with `break value` if a value was intended.
- No `while let` in this slice. If pattern-conditions are wanted later,
  they must be added as `যতক্ষণ মিলাও …` sugar over `loop` + `match`,
  not as a second condition grammar. Recorded as an open question (§12),
  not silently included.

### 4.3 `loop` / `বারবার` / `barbar`

- Unconditional iteration; exits only via `break`, `return`, or
  error/panic propagation. The compiler must treat code after a `loop`
  with no reachable `break` as unreachable (warning, not error).
- As an **expression**, `loop` yields the value of its `break expr`;
  all `break`s targeting it must unify in type; a bare `break` in a
  value-`loop` is `CF-E104`. This is Rust's model, adopted deliberately:
  it replaces C's `while(1)` + out-variable and Go's labelled-break +
  pre-declared result variable.
- A `loop` used as a statement may `break` with or without a value;
  a value there is discarded with an unused-value warning.

### 4.4 `for` / `প্রতিটি … থেকে` / `protiti … theke`

```pirbaba
for item in items { … }          // English
প্রতিটি item থেকে items { … }     // বাংলা
protiti item theke items { … }   // Banglish
```

- Iterates an **iterator / range / collection** expression. There is no
  C-style `for (i = 0; i < n; i++)`: counting is `for i in 0..n`
  (range syntax owned by the expressions slice; this slice requires only
  that ranges are iterable values). Attempting the C form yields `CF-E105`
  with a rewrite suggestion.
- The loop variable is a **pattern** (`for (k, v) in map { … }` once the
  patterns slice lands; a plain identifier is the degenerate pattern).
  It is immutable unless the bindings slice provides an explicit mutable
  form; mutating the collection being iterated is governed by the
  borrow/ownership slice — the parser's job is only to not offer syntax
  that implies it is free.
- Statement only, like `while`. "Collect results" is expressed with
  iterator combinators or an explicit accumulator, not a value-`for`.
- Iteration order for unordered collections must be specified by the
  collections slice; the parser must not promise source order it cannot keep.

### 4.5 `match` / `মিলাও` / `milao`

```pirbaba
match shape {
    Circle(r)  => area_circle(r),
    Square(s)  => s * s,
    _          => 0,
}
মিলাও shape {
    Circle(r)  => area_circle(r),
    Square(s)  => s * s,
    _          => 0,
}
milao shape {
    Circle(r)  => area_circle(r),
    Square(s)  => s * s,
    _          => 0,
}
```

- **Exhaustive or it does not compile.** A non-exhaustive `match` is error
  `CF-E106` listing the missing cases (in the user's language, §9).
  `_` wildcard is the explicit escape hatch. This is Rust's model;
  C `switch` (silent fallthrough, optional `default`) and Go `switch`
  (implicit break, optional `default`) are both rejected as defaults
  because missing-case bugs are exactly what a beginner language must catch.
- **No fallthrough.** One arm runs. Shared handling is written with
  or-patterns (patterns slice) or by calling a common function.
- **Guards:** `Pattern KW_IF Expr => …`. Guard must be `bool`; guard
  failure falls through to the *next arm* (not into the arm body).
  Exhaustiveness checking must treat guarded arms as non-covering.
- Arms are tried top-to-bottom; first matching pattern (+guard) wins.
  Unreachable arms are a warning (`CF-W107`), not silent dead code.
- As an expression, all arm bodies unify to one type. As a statement,
  arm values are discarded with the usual unused-value warning.
- Scrutinee is evaluated **once**. `match` on `bool` with both arms is
  legal but linted toward `if`/`else`.

### 4.6 Why `while`/`for` are statements but `if`/`match`/`loop` can be values

A value needs a well-defined "the iteration that produced it".
`loop`+`break value` has one; `while` (condition false ⇒ no value) and
`for` (empty collection ⇒ no value) do not, without inventing an
`else`-value clause that beginners misread. Rust makes the same cut;
Pirbaba adopts it for the same reason. If a future slice adds
`while … else { value }`, it must do so as new syntax with new tests,
not by quietly changing this rule.

### 4.7 Labels, `break`, `continue`

```pirbaba
'outer: loop {          // label definition: 'name before the loop
    loop {
        break 'outer    // থামো 'outer  /  thamo 'outer
        continue 'outer // পরেরটায়_যাও 'outer  /  porertay_jao 'outer
    }
}
```

- Labels are defined only on `while`/`loop`/`for` and referenced only by
  `break`/`continue`. They are **not** jump targets; there is no `goto`.
- Unlabelled `break`/`continue` target the innermost enclosing loop.
  `break`/`continue` outside any loop: `CF-E108`. Unknown label: `CF-E109`.
  Duplicate label in scope: `CF-E110`. Label defined but never used: warning.
- `continue` in a `for` advances the iterator; in `while` re-tests the
  condition; in `loop` restarts the body. `defer`s registered in the
  current iteration run before the next iteration begins (§7.2) — this
  must be specified now because it is observable.
- `break` with a value may only target a `loop` (value-`while`/`for`
  do not exist, §4.6): `break 'while_label value` is `CF-E111`.

### 4.8 `return` / `ফেরত_দাও` / `ferot_dao`

- `return expr` / bare `return` (only in `()`-returning functions).
  Type must match the function's declared return type; bare `return`
  in a value function is `CF-E112`, and vice versa.
- `return` is a statement, not an expression usable as a value
  (`let x = return 1` is rejected in this slice; Rust's diverging-expression
  treatment is recorded as an open question, §12, because it interacts
  with `defer` ordering proofs).
- All `defer`s in scope run on `return`, innermost scope first (§7).

### 4.9 `defer` / `শেষে_করো` / `sheshe_koro`

```pirbaba
fn read_all(path: Path) -> Bytes {
    let f = open(path)
    defer close(f)          // শেষে_করো close(f)  /  sheshe_koro close(f)
    defer { log("done") }   // block form
    return read(f)
}
```

- Registers a unit of code to run when the **enclosing block scope** exits,
  by any path: fallthrough, `break`, `continue`, `return`, error/panic
  propagation. (Scope-exit, not function-exit: a `defer` inside a loop body
  runs at the end of that iteration. This differs from Go's function-exit
  `defer` and is chosen because it composes with loops and matches the
  plain meaning "শেষে করো" = "do it at the end [of this block]".
  The difference must be called out in docs aimed at Go programmers.)
- **LIFO order** within a scope: last registered, first run. Nested scopes:
  inner scope's defers complete before outer scope's.
- **Argument evaluation:** in the call form `defer close(f)`, the callee
  and arguments are evaluated **at registration time** and captured by
  value (Go's model). In the block form `defer { close(f) }`, the body
  reads variables **at exit time**. Both forms exist precisely so this
  choice is visible in the source, not a trivia question. Capturing a
  variable that is later moved/destroyed before scope exit is governed by
  the ownership slice; the parser must represent the two forms as distinct
  AST nodes (`DeferCall` vs `DeferBlock`) so that check is possible.
- Deferred code may not `return`, `break`, or `continue` out of the
  enclosing construct (`CF-E113`): it is cleanup, not a second exit path.
  It may itself register `defer`s (they run immediately after it, LIFO
  within the deferred unit's own scope).
- `defer` of a non-call expression (`defer x + 1`) is `CF-E114`:
  only a call or a block. This prevents "deferred but useless" code
  that looks like it does something.

---

## 5. Parser design

### 5.1 Shape

- Hand-written **recursive descent** for statements/constructs in this
  slice, calling the expression parser (Pratt or equivalent, owned by the
  expressions slice) for conditions, scrutinees, guards, and values.
  No parser generator: error messages in three languages need hand control.
- One function per construct: `parse_if`, `parse_while`, `parse_loop`,
  `parse_for`, `parse_match`, `parse_break`, `parse_continue`,
  `parse_return`, `parse_defer`. Each consumes its `KW_*` token without
  branching on spelling (R2.3) — a code-review checklist item, because a
  spelling branch in the parser is a parity bug waiting to happen.

### 5.2 The condition-expression problem

`if x { }`, `while x { }`, `for i in xs { }`, `match x { }` all place an
expression immediately before a `{`. If struct literals use `{ … }`, the
parser cannot tell where the condition ends. Required contract with the
expressions slice, one of:

1. **No-struct-literal context** (Rust's solution): in condition/scrutinee/
   iterator position, a bare struct literal is not parsed; `if (Point { … }).ok { }`
   needs parentheses. **Recommended.**
2. Mandatory parentheses around conditions (C/Go-ish): rejected — it makes
   the Bangla/Banglish forms read like translated C, against the
   plain-words goal, and Go proved parens are unnecessary.

Whichever is chosen, it must be chosen **once**, documented in both slices,
and covered by a test with a struct-literal condition in all three languages.

### 5.3 AST nodes (minimum)

```text
If        { cond, then_block, else_branch: Option<Box<If|Block>>, span }
While     { label, cond, body, span }
Loop      { label, body, span }
For       { label, pattern, iter, body, span }
Match     { scrutinee, arms: [ { pattern, guard, body, span } ], span }
Break     { label, value: Option<Expr>, span }
Continue  { label, span }
Return    { value: Option<Expr>, span }
DeferCall { callee, args, span }      // args evaluated at registration
DeferBlock{ body, span }              // body evaluated at scope exit
```

Every node carries a source span (byte range + line/col). Spans are the
*only* permitted difference between the three language versions of a program.

### 5.4 Error recovery

- On a malformed construct, synchronise at the next `}` at the same nesting
  depth or the next construct keyword, emit **one** primary diagnostic per
  construct, and continue parsing the rest of the file. A file with three
  broken `if`s reports three errors, not thirty.
- Missing `}` / missing block after condition: diagnostic points at the
  construct keyword and at where the block was expected (two-span message).
- The parser must never panic on user input, however malformed; fuzzing
  (§10.4) is the proof obligation, not a hope.

---

## 6. Desugaring / lowering contract

Lowering is owned by later slices, but this slice fixes the *observable*
contract they must preserve:

| Construct | Lowers to (conceptually) | Observable requirement |
|---|---|---|
| `else if` | nested `If` in else position | identical diagnostics/spans as hand-nested form |
| `while c { b }` | `loop { if !c { break } b }` | `continue` re-tests `c`; condition evaluated exactly once per iteration + once at exit |
| `for p in it { b }` | iterator protocol: `next()` until exhausted | iterator created once; `continue` advances; dropping the iterator on early `break`/`return` runs its cleanup |
| `match` | decision tree over patterns | scrutinee evaluated once; arms tried in source order; guard evaluated only if its pattern matched |
| `defer` | cleanup stack per block scope | LIFO, all exit paths, §7 ordering vs destructors/ownership cleanup |
| `break 'l v` | exit labelled loop with value | value moved, not copied, if ownership slice says so |

If a lowering cannot preserve a row, the lowering is wrong — the spec
does not bend to the implementation.

---

## 7. Interaction rules (the part that bites)

### 7.1 `defer` ordering vs everything

On any scope exit, order is: (1) `defer`s of the innermost scope, LIFO;
(2) destructors / ownership cleanup of that scope's locals, reverse
declaration order; (3) repeat outward. Whether (1) and (2) interleave by
registration/declaration time instead is an **open question for the
ownership slice** (§12) — but it must be decided before either ships,
because user code will observe it. This slice's placeholder (defers first)
is a placeholder, labelled as such.

### 7.2 `defer` inside loops

A `defer` in a loop body registers fresh each iteration and runs at that
iteration's end, including on `continue`. It must **not** accumulate until
function exit (the Go behaviour this design deliberately does not copy,
§4.9). Test CF-DEFER-03 pins this.

### 7.3 `break`/`continue`/`return` through `defer` scopes

Jumping out through N scopes runs all N scopes' defers, innermost first,
before control reaches the target. A `defer` that itself errors/panics
during an in-flight exit: the original exit reason wins, the secondary
failure is reported, never silently swallowed (exact mechanism belongs to
the error-handling slice; the "never swallowed" rule belongs here).

### 7.4 Error propagation (`?`-style, future slice)

Whatever operator that slice introduces, early-return-by-error must run
defers exactly as `return` does. If it cannot, it does not ship.

### 7.5 Unreachability

Statements after `return`, after an infinite `loop` with no reachable
`break`, and `match` arms subsumed by earlier arms: warnings with spans,
never hard errors (generated code and macros-to-come need the slack),
never silence.

---

## 8. Worked examples (normative)

### 8.1 Labelled loop with value, three ways

```pirbaba
let found = 'search: loop {
    for row in grid {
        for cell in row {
            if cell == target { break 'search cell }
        }
    }
    break 'search none
}
```

```pirbaba
let found = 'search: বারবার {
    প্রতিটি row থেকে grid {
        প্রতিটি cell থেকে row {
            যদি cell == target { থামো 'search cell }
        }
    }
    থামো 'search none
}
```

```pirbaba
let found = 'search: barbar {
    protiti row theke grid {
        protiti cell theke row {
            jodi cell == target { thamo 'search cell }
        }
    }
    thamo 'search none
}
```

(`let`, `none`, `==` belong to other slices; only the control-flow
spelling parity is normative here.)

### 8.2 `match` with guard + `defer`, mixed spelling (legal per R2.2)

```pirbaba
fn describe(n: i64) -> Text {
    defer log("described")
    মিলাও n {
        0 => "zero",
        x jodi x < 0 => "negative",
        _ => "positive",
    }
}
```

---

## 9. Diagnostics

### 9.1 Rules

- Every error below has a stable code (`CF-Exxx`), one meaning, and three
  message templates (English / বাংলা / Banglish) with identical
  placeholders. A message existing in only one or two languages is a
  **build failure** for the compiler's own test suite, not a TODO.
- Message language follows the user's configured diagnostic language,
  **not** the source file's keyword spelling (a Banglish file may get
  বাংলা diagnostics if that is the user's setting).
- Each diagnostic: primary span, secondary span where §5.4 requires it,
  and a fix-it suggestion where one is mechanical (missing braces,
  C-style `for`, missing `else` in value position).

### 9.2 Error catalogue (this slice)

| Code | Condition |
|---|---|
| CF-E101 | Condition / guard is not `bool` |
| CF-E102 | `if` used as value without `else`, or branch types differ |
| CF-E103 | `while`/`for` used as a value |
| CF-E104 | Bare `break` (or mismatched break types) in value-`loop` |
| CF-E105 | C-style three-clause `for` attempted |
| CF-E106 | Non-exhaustive `match` (lists missing cases) |
| CF-W107 | Unreachable `match` arm / statement (warning) |
| CF-E108 | `break`/`continue` outside any loop |
| CF-E109 | Unknown label |
| CF-E110 | Duplicate label in scope |
| CF-E111 | `break label value` targeting `while`/`for` |
| CF-E112 | `return` value presence/type mismatch with function signature |
| CF-E113 | `return`/`break`/`continue` inside deferred code |
| CF-E114 | `defer` of a non-call, non-block expression |
| CF-E115 | Unbraced body after `if`/`while`/`loop`/`for`/`else` |
| CF-E116 | Keyword near-miss spelling ("did you mean `jodi` / `যদি` / `if`?") |

### 9.3 Rejected-syntax diagnostics (teach, don't just fail)

`do … while`, ternary `?:`, `switch`, `goto`, C-style `for`: each gets a
diagnostic naming the Pirbaba replacement (`loop` + `break`, `if`/`else`
expression, `match`, labelled `break`, `for i in 0..n`). A beginner who
arrives from C should leave the error message knowing the Pirbaba way.

---

## 10. Test plan

No test below exists yet. This is the plan the implementation must satisfy;
writing the implementation without these tests does not count as done.

### 10.1 Parity tests (the trilingual core)

- **CF-PARITY-01…N:** every example in this file, plus one program per
  construct per nesting combination (loop-in-match, match-in-if,
  defer-in-for, labelled break through three levels…), written three ways.
  Assert: span-stripped AST dumps identical; program output identical;
  diagnostics (codes + spans) identical when deliberately broken three ways.
- **Mixed-spelling test:** §8.2-style file parses and behaves identically
  to its three pure versions.
- **Reserved-word test:** each of the 39 spellings rejected as an identifier,
  in files of each language.

### 10.2 Positive / negative grammar tests

- Golden AST dump per construct (including `else if` chain flattening to
  nested `If`, guard attachment, label attachment, `DeferCall` vs
  `DeferBlock` distinction).
- One negative test per error code in §9.2, asserting code + primary span,
  in all three diagnostic languages (message text may differ; code/span may not).
- Rejected-syntax tests for §9.3 forms.

### 10.3 Semantic tests (once execution exists)

- `CF-DEFER-01` LIFO order; `CF-DEFER-02` defer on `return`/`break`/
  `continue`/error paths; `CF-DEFER-03` per-iteration defer in a loop
  (§7.2); `CF-DEFER-04` call-form captures arguments at registration,
  block-form reads at exit.
- `CF-LOOP-01` `break value` through labels; `CF-MATCH-01` guard
  fallthrough to next arm; `CF-MATCH-02` exhaustiveness error lists
  exactly the missing cases; `CF-WHILE-01` condition evaluation count.

### 10.4 Robustness

- Parser fuzzing: random bytes / mutated valid programs must never panic
  or hang; every input yields an AST or diagnostics.
- Deep nesting (e.g. 10,000 nested `if`s) must produce a clean
  nesting-limit diagnostic, not a stack overflow crash.

---

## 11. Acceptance criteria

This slice is **done** only when all of the following are demonstrably true
in the wired compiler (not in a prototype, not in this document):

1. All §10.1 parity tests pass — same AST, same behaviour, same error codes,
   three spellings, plus mixed spelling.
2. Every §9.2 error code is produced by its negative test, with messages
   present in all three languages (compiler test fails if a template is missing).
3. §10.3 semantic tests pass, including per-iteration `defer` and
   argument-capture timing.
4. Fuzz + deep-nesting tests (§10.4) pass; parser never panics on user input.
5. The §5.2 condition-expression contract is implemented as chosen and
   tested with struct-literal conditions in three languages.
6. Docs/learning material shows each construct in all three languages with
   the same example (parity in teaching, not only in code).
7. Nothing in the implementation branches on keyword spelling outside the
   lexer (grep-able / reviewable invariant, R2.3).

Partial completion must be reported as partial, naming which numbered
criteria fail. "Parser written" is not an acceptance state.

---

## 12. Open questions (need a ruling, not a guess)

1. `while let`-style pattern conditions: add later as sugar, or never? (§4.2)
2. `return`/`break` as diverging expressions (Rust-style)? (§4.8)
3. `defer` vs destructor ordering: grouped or interleaved by time? (§7.1)
4. Label syntax: `'outer` (Rust-like) vs `outer:` (Go-like) vs a Bangla-first
   form? §3 uses `'outer` as a placeholder; the ruling affects §8 examples.
5. `match` arm separator: `,` required, optional after block bodies (Rust),
   or newline-based? §3 requires `,` with trailing comma allowed.
6. Keyword final spellings: §2 is a proposal. In particular `প্রতিটি … থেকে`
   ("each … from") vs a shorter `for`-equivalent, and `পরেরটায়_যাও`
   (long, but says exactly what `continue` does) vs a short form.
   Shorter is not automatically better for a 10-year-old; ruling needed
   before the lexer is written, because changing keywords later breaks code.

---

## 13. Comparison criteria: C / Rust / Go

Pirbaba is not required to beat these languages everywhere; it is required
to **not repeat their known control-flow traps**, and to match the best of
them where the design is settled. Each row is a checkable criterion.

| Criterion | C | Rust | Go | Pirbaba requirement (this spec) |
|---|---|---|---|---|
| Dangling `else` | Possible (unbraced bodies) | Impossible (braces mandatory) | Impossible (braces mandatory) | **Match Rust/Go:** braces mandatory, CF-E115 |
| Condition truthiness | Any scalar (`if (p)`) | `bool` only | `bool` only | **Match Rust/Go:** `bool` only, CF-E101 |
| Assignment in condition | Legal, classic bug | Not an expression | Not an expression | **Match Rust/Go:** impossible by construction |
| `switch`/`match` fallthrough | Default, opt-out `break` | None | Opt-in `fallthrough` | **Match Rust:** none, no opt-in |
| Exhaustiveness | No (`default` optional) | Yes, compiler-checked | No | **Match Rust:** required, CF-E106 |
| Loop as value | No (out-variable) | Yes (`loop` + `break v`) | No (out-variable) | **Match Rust:** `loop` only, §4.6 |
| Labelled break/continue | No (needs `goto`) | Yes | Yes | **Match Rust/Go:** labels, no `goto` |
| `goto` | Yes | No | Yes (restricted) | **Match Rust:** absent, §9.3 diagnostic |
| `defer` | No (manual cleanup / `goto fail`) | No (`Drop`/RAII instead) | Yes, function-scope, LIFO | **Adopt Go's idea, change scope:** block-scope, LIFO, §4.9 — deviation documented and tested (CF-DEFER-03) |
| Deferred-arg evaluation | n/a | n/a | At registration | **Match Go** for call form; block form reads at exit — both explicit in syntax |
| Iteration form | C-style `for(;;)` + manual index | `for x in iter` | `for range` (+ C-style) | **Match Rust:** iterator/range only, CF-E105 for C form |
| Ternary | `?:` | `if` expression | None (statement `if`) | **Match Rust:** `if` expression, no `?:` |
| Multilingual keywords | No | No | No | **Pirbaba-only requirement:** 3 spellings, one grammar, §10.1 parity proof |
| Beginner diagnostics for foreign syntax | n/a | Partial | Partial | **Exceed:** §9.3 teach-the-replacement errors in 3 languages |

**How to judge:** for each row, the acceptance test named in the right-hand
column either passes or the row is reported as not met. "Inspired by Rust"
is not a verdict; CF-E106 firing on a non-exhaustive `match` in all three
languages is.

---

## 14. Implementation order (suggested, when authorised)

1. Lexer: 39 keyword spellings → 13 token kinds; reserved-word tests.
2. Parser: §5.1 functions + AST (§5.3) + recovery (§5.4); golden-dump tests.
3. Parity harness (§10.1) **before** semantics — parity is cheaper to keep
   than to retrofit.
4. Semantic checks: §9.2 codes, exhaustiveness, label resolution.
5. Lowering per §6 contract; §10.3 execution tests.
6. Fuzzing (§10.4); diagnostics completeness gate (§9.1).
7. Trilingual learning material for each construct (§11.6).

Each step reports against §11 criteria by number. No step is "the slice is
done" except the last one passing all seven.
