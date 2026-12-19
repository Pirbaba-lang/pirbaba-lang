# 26 — Builtin Types: `Option` / `Result` (v2)

> **Status: SPEC ONLY — NOT IMPLEMENTED.**
> Nothing in this document is claimed to exist in the compiler, standard
> library, parser, type checker, code generator, or test suite. There is no
> passing test, no working example, and no shipped behaviour behind any
> statement below. Every code block is *proposed* syntax illustrating the
> design; it has not been compiled or run. Acceptance boxes are unchecked
> because they are unmet. This slice becomes real only when an implementation
> lands and the acceptance gates in §11 pass on that exact implementation.

Worker slice: 26/100 (v2 restart). Scope is exactly one thing: the two builtin
sum types `Option` and `Result`, their trilingual names, the `?` propagation
operator, and the absence of `null`. Everything else (general generics,
pattern-matching syntax, traits, error types, async) belongs to other slices
and is only referenced here as a dependency, never defined here.

---

## 1. Why these two types exist

Most real programs face two everyday questions:

1. "Maybe there is a value, maybe there is not." — a lookup that can miss, an
   optional setting, the first element of a possibly-empty list.
2. "This can succeed, or it can fail for a reason." — parsing text into a
   number, opening a file, dividing by a value that might be zero.

Languages answer these questions in different ways, and the answers decide
how many crashes ship to users:

- A `null` / `nil` value that can secretly inhabit any reference type makes
  every use a potential crash that the compiler cannot see.
- Sentinel values (`-1`, `""`, `0`, `false`) collide with real data.
- Exceptions hide failure paths from the function signature.
- A separate error return that callers may silently ignore loses failures.

Pirbaba's answer, specified here: **absence and failure are ordinary typed
values**. `Option<T>` says "a `T`, or nothing" in the type itself.
`Result<T, E>` says "a `T` on success, or an `E` explaining failure" in the
type itself. The compiler knows, the reader knows, and handling both cases
is checked, not hoped for. There is **no `null`** (§7).

This is the Rust-proven model, chosen deliberately, with one Pirbaba-specific
addition: the types and their constructors have **full trilingual parity**
(§3) — English, Bangla script, and Roman Bangla (Banglish) are three
spellings of the *same* builtin, not three similar types.

---

## 2. Definitions

### 2.1 `Option<T>`

```
Option<T>  =  Some(T)  |  None
```

- `Some(value)` — a value of type `T` is present.
- `None` — no value is present. `None` is a *variant of the type*, not a
  null pointer, not zero, not an empty string, and not comparable to any `T`.
- `T` may itself be an `Option`, so `Option<Option<T>>` ("maybe a maybe")
  is legal and distinct from `Option<T>`; the two `None` layers are not
  silently merged (see `flatten`, §6).

### 2.2 `Result<T, E>`

```
Result<T, E>  =  Ok(T)  |  Err(E)
```

- `Ok(value)` — the operation succeeded and produced a `T`.
- `Err(error)` — the operation failed and produced an `E` describing why.
- `E` is chosen by the API author: a string, an enum of failure kinds, a
  struct with context — anything. This slice does not define a universal
  error type; that belongs to the errors slice.
- A function that can fail says so in its return type. A caller cannot
  obtain the `T` without the compiler making the `Err` case visible.

### 2.3 What they are not

| Not this | Why not |
|---|---|
| `null` / `nil` | Does not exist in Pirbaba (§7). |
| A boolean plus a value | The boolean can disagree with the value; the sum type cannot. |
| An exception | Failure is in the signature and must be handled or propagated explicitly. |
| A sentinel (`-1`, `""`) | Sentinels are valid data wearing a disguise. |
| Two unrelated types per language | One builtin, three spellings (§3.2). |

---

## 3. Trilingual parity

### 3.1 The six names

| Concept | English | Bangla script | Roman Bangla (Banglish) | Literal sense |
|---|---|---|---|---|
| Optional type | `Option<T>` | `বিকল্প<T>` | `bikolpo<T>` | "alternative / option" |
| Value present | `Some(T)` | `কিছু(T)` | `kichu(T)` | "something / some" |
| Value absent | `None` | `নেই` | `nei` | "there is not / none" |
| Fallible type | `Result<T, E>` | `ফলাফল<T, E>` | `folafol<T, E>` | "result / outcome" |
| Success | `Ok(T)` | `ঠিক(T)` | `thik(T)` | "right / correct" |
| Failure | `Err(E)` | `ভুল(E)` | `bhul(E)` | "wrong / mistake" |

Reading the Bangla aloud, the design explains itself to a beginner, which is
the point:

- `বিকল্প` — "either there is `কিছু` (something), or `নেই` (there is not)."
- `ফলাফল` — "the outcome is either `ঠিক` (right) or `ভুল` (wrong)."

The Banglish spellings are fixed as `bikolpo`, `kichu`, `nei`, `folafol`,
`thik`, `bhul` — one canonical romanisation each, not a family of accepted
variants (`bikalpa`, `kichhu`, `nai`, `folafal`, `thik`/`tik`, `vul` are
**not** aliases; accepting spelling variants would make code unsearchable and
diagnostics unpredictable). A near-miss spelling should produce a
"did you mean …?" diagnostic, not silent acceptance.

### 3.2 One type, three spellings — the parity rule

This is the load-bearing rule of the slice:

1. **Identity.** `Option<T>`, `বিকল্প<T>`, and `bikolpo<T>` denote the
   *identical* builtin type. Likewise `Result` / `ফলাফল` / `folafol`, and
   each constructor pair/triple. There is no conversion between spellings
   because there is nothing to convert.
2. **Free mixing.** A function declared in English returning `Option<i64>`
   can be called from Bangla code that matches on `কিছু` / `নেই`, and its
   result can be stored in a variable annotated `bikolpo<i64>`. Mixing
   spellings inside one file is legal (style guides may discourage it;
   the compiler must not).
3. **Same semantics, same layout, same diagnostics quality.** No spelling is
   a second-class alias with weaker inference, worse errors, or a different
   runtime representation. Parity is tested, not asserted (§10.4).
4. **Canonical form internally.** The compiler resolves all spellings to one
   internal builtin identity at name-resolution time. Later phases (type
   checking, codegen) never see which spelling was written. Diagnostics,
   however, echo the spelling the programmer used (§9).

### 3.3 Lexical rules (proposed)

- The twelve names above (four type names counting spellings, eight
  constructor names counting spellings) are **reserved**: they cannot be
  used as user variable, function, or type names in any spelling. This costs
  a few everyday words (`কিছু`, `ঠিক`, `kichu`, `thik` are common Bangla
  words) but buys unambiguous parsing and identical rules in all three
  languages. Whether reservation should be total or context-sensitive
  (constructors only in constructor position) is an open question for the
  user's ruling (§13); total reservation is the simpler default specified
  here.
- Bangla identifiers are compared after Unicode NFC normalisation, so the
  same visible word typed with different code-point sequences is one name.
- Case is significant and fixed: English constructors are capitalised
  (`Some`, `None`, `Ok`, `Err`), Banglish constructors are lowercase
  (`kichu`, `nei`, `thik`, `bhul`), Bangla script has no case. `some`,
  `SOME`, `Kichu`, and `THIK` are not aliases; they get "did you mean"
  diagnostics.
- Generic arguments use the same angle-bracket syntax in all spellings:
  `Option<i64>`, `বিকল্প<i64>`, `bikolpo<i64>`. (The generic syntax itself
  belongs to the generics slice; this slice only fixes that it is shared.)

### 3.4 Illustrative examples (proposed syntax, not runnable)

The surrounding keywords (`fn`, `let`, `match`, `return`) are placeholders
owned by the core-grammar slices. Only the `Option`/`Result` names are this
slice's subject. The three versions are the *same program*:

```text
// English
fn first_even(xs: List<i64>) -> Option<i64> {
    for x in xs {
        if x % 2 == 0 { return Some(x); }
    }
    None
}
```

```text
// Bangla script — identical program, Bangla spellings
fn first_even(xs: List<i64>) -> বিকল্প<i64> {
    for x in xs {
        if x % 2 == 0 { return কিছু(x); }
    }
    নেই
}
```

```text
// Roman Bangla — identical program, Banglish spellings
fn first_even(xs: List<i64>) -> bikolpo<i64> {
    for x in xs {
        if x % 2 == 0 { return kichu(x); }
    }
    nei
}
```

And handling a result, again three spellings of one program:

```text
match parse_age(text) {
    Ok(age)   => print(age),
    Err(why)  => print(why),
}
```

```text
match parse_age(text) {
    ঠিক(age)  => print(age),
    ভুল(why)  => print(why),
}
```

```text
match parse_age(text) {
    thik(age) => print(age),
    bhul(why) => print(why),
}
```

---

## 4. Construction and pattern matching

- Constructors are expressions: `Some(42)`, `কিছু(42)`, `kichu(42)`,
  `Ok(name)`, `ঠিক(name)`, `thik(name)`, `Err("too big")`, `ভুল("too big")`,
  `bhul("too big")`. `None` / `নেই` / `nei` take no payload and no
  parentheses.
- Constructors are also patterns. Matching is **exhaustive**: a `match` on
  `Option<T>` must cover both present and absent cases (directly or via a
  wildcard), and a `match` on `Result<T, E>` must cover success and failure.
  A non-exhaustive match is a compile-time error naming the missing variant
  in the programmer's spelling. There is no runtime "unhandled case" crash
  for a match the compiler accepted.
- Type inference flows through constructors: `let x = Some(1);` infers
  `Option<i64>`; `let x = None;` alone is ambiguous and needs an annotation
  or a context that fixes `T` (return position, argument position), with a
  diagnostic that says so plainly when it cannot infer.
- Payloads move/copy exactly as `T` and `E` do; wrapping a value in
  `Some`/`Ok` adds no copying, allocation, or reference counting of its own.
- Equality, hashing, and ordering, where `T`/`E` support them, are
  structural: `Some(1) == Some(1)`, `Some(1) != None`, `Ok(1) != Err(1)`
  (the last pair only compares if the types line up at all). Ordering, if
  provided by the ordering slice, must fix one documented order
  (proposed: `None < Some(_)`, `Err(_) < Ok(_)`, payloads compared within
  the same variant) and test it.

---

## 5. The `?` operator

### 5.1 What it does

`expr?` is postfix sugar for "give me the success value, or leave this
function now carrying the failure/absence with me."

On a `Result<T, E>` inside a function returning `Result<_, E>`:

```text
let age = parse_age(text)?;   // age: i64, or the function returns Err early
```

desugars to (proposed semantics, shown once in English spelling):

```text
let age = match parse_age(text) {
    Ok(value)  => value,
    Err(error) => return Err(error),
};
```

On an `Option<T>` inside a function returning `Option<_>`:

```text
let user = find_user(id)?;    // user: User, or the function returns None early
```

desugars to:

```text
let user = match find_user(id) {
    Some(value) => value,
    None        => return None,
};
```

Chaining is the everyday payoff — a pipeline of fallible steps reads top to
bottom, with every failure path still typed and visible in the signature:

```text
fn load_age(path: Path) -> Result<i64, Error> {
    let text = read_file(path)?;
    let age  = parse_age(text)?;
    Ok(age)
}
```

The same program with Bangla spellings (`ফলাফল`, `ঠিক`) and Banglish
spellings (`folafol`, `thik`) must behave identically; `?` itself is
language-neutral punctuation and needs no translation.

### 5.2 Rules

1. **Return-type match.** `?` on a `Result` is legal only where the
   enclosing function (or closure, per the closures slice) returns a
   `Result`; `?` on an `Option` only where it returns an `Option`.
   Using `?` in a function returning a plain value is a compile-time error
   that names both the expression's type and the function's return type.
2. **No implicit error conversion in v2 core.** The `E` of the expression
   must be exactly the `E` of the enclosing return type. There is no hidden
   `From`-style conversion in this slice: hidden conversions are precisely
   the kind of invisible behaviour a beginner cannot debug. To change the
   error type, the programmer writes it explicitly, e.g.
   `parse_age(text).map_err(|e| Error::Parse(e))?`. A future slice may add
   a conversion trait; if it does, it must re-specify this rule and its
   diagnostics. The mismatch diagnostic must suggest `map_err` by name.
3. **No mixing `Option` and `Result` through `?`.** `option_expr?` inside a
   `Result` function (or vice versa) is an error suggesting the explicit
   bridge: `.ok_or(error)?` / `.ok_or_else(|| error)?` to turn absence into
   failure, or `.ok()?` to turn failure into absence (§6). Absence and
   failure are different facts; the programmer states which one they mean.
4. **Postfix, tightest binding, chainable.** `a?.b`, `f(x)?`, `x??` (for
   nested `Option<Option<T>>` / `Result<Result<T, E>, E>`) parse
   unambiguously; each `?` unwraps one layer. Precedence relative to other
   operators is fixed by the expression-grammar slice and tested there;
   this slice requires only that `?` binds tighter than binary operators
   and method-call arguments cannot swallow it.
5. **`?` is not a ternary and not optional-chaining.** Pirbaba has no
   `cond ? a : b` and no `a?.b` null-coalescing chain, because there is no
   null to chain over. `?` means propagation, only propagation. (If a
   future slice wants safe-navigation sugar over `Option`, it must not
   reuse this token in a way that makes `a?.b` ambiguous.)
6. **Early return is real return.** Destructors / cleanup for values already
   acquired run exactly as for an explicit `return` (semantics owned by the
   ownership/resource slices; this slice requires `?` not to bypass them).
7. **`main` may return `Result`.** Proposed: a program entry point returning
   `Result<(), E>` (any spelling) prints the `Err` payload via the debug/
   display rules of the formatting slice and exits non-zero; `Ok(())` exits
   zero. This lets beginners use `?` from their first program instead of
   unwrapping. Exit-code specifics belong to the runtime slice.

### 5.3 What `?` must never do

- Swallow an error silently, log-and-continue, or substitute a default.
- Panic. (`unwrap` panics, §6; `?` propagates. The distinction is the
  whole point.)
- Convert between error types, or between `Option` and `Result`, implicitly.
- Work on non-`Option`/`Result` types (booleans, numbers, pointers) — that
  is a type error, not a truthiness check.

---

## 6. Core operations (proposed surface)

A deliberately small core. Each operation exists under one canonical name;
whether method names also get Bangla/Banglish aliases (e.g. a Bangla
spelling of `map`) is **not** decided by this slice — it is a
whole-language parity question (§13), and inventing aliases here in
isolation would create inconsistency. Until that ruling, method names are
English in all three spellings of code, while types and constructors are
fully trilingual. This asymmetry is recorded honestly as a parity gap, not
papered over.

`Option<T>` core:

| Operation | Meaning |
|---|---|
| `is_some()` / `is_none()` | Test which variant, without consuming the payload. |
| `unwrap()` | Payload, or panic if `None`. Discouraged; see below. |
| `expect(message)` | Payload, or panic with the programmer's message if `None`. |
| `unwrap_or(default)` | Payload, or `default` if `None`. |
| `unwrap_or_else(f)` | Payload, or `f()` if `None` (lazy). |
| `map(f)` | `Some(x)` → `Some(f(x))`; `None` → `None`. |
| `and_then(f)` | `Some(x)` → `f(x)` (itself an `Option`); `None` → `None`. |
| `filter(pred)` | `Some(x)` kept only if `pred(x)`; else `None`. |
| `ok_or(error)` / `ok_or_else(f)` | Bridge to `Result`: `Some(x)` → `Ok(x)`; `None` → `Err(error)`. |
| `flatten()` | `Option<Option<T>>` → `Option<T>`, merging the two `None`s explicitly. |
| `take()` / `replace(v)` | For mutable slots: remove/replace the payload, leaving `None`/old value. (Ownership details: ownership slice.) |

`Result<T, E>` core:

| Operation | Meaning |
|---|---|
| `is_ok()` / `is_err()` | Test which variant. |
| `unwrap()` / `expect(message)` | Success payload, or panic on `Err`. Discouraged. |
| `unwrap_err()` | Error payload, or panic on `Ok`. Mainly for tests. |
| `unwrap_or(default)` / `unwrap_or_else(f)` | Success payload, or a fallback (from the error, for `_else`). |
| `map(f)` | Transform the success payload; `Err` passes through untouched. |
| `map_err(f)` | Transform the error payload; `Ok` passes through untouched. The explicit conversion `?` refuses to hide (§5.2.2). |
| `and_then(f)` | Chain another fallible step. |
| `ok()` | Bridge to `Option`: `Ok(x)` → `Some(x)`; `Err(_)` → `None` (error discarded — visibly, by name). |
| `err()` | Bridge the other way: `Err(e)` → `Some(e)`; `Ok(_)` → `None`. |
| `transpose()` | `Result<Option<T>, E>` ↔ `Option<Result<T, E>>` reshaping, both directions specified and tested. |

Rules for the whole surface:

- **No operation silently discards a payload it cannot use** except the
  explicitly named bridges (`ok()`, `err()`), whose names announce the loss.
- **`unwrap`/`expect` panic** with source location and, for `expect`, the
  given message; the panic message names the variant found (`None` / `Err`)
  in the spelling the programmer wrote. Panic is for "this cannot happen,
  and if it does the program is wrong", never for ordinary failure — the
  docs and diagnostics must steer beginners to `?`, `match`, and
  `unwrap_or` first. A lint warning on `unwrap` outside tests is proposed
  for the lint slice, not mandated here.
- **Unused-`Result` warning.** Discarding a `Result` value without handling
  it (bare expression statement) is a compiler warning, because it almost
  always means a failure was ignored by accident. `Option` discarding is
  not warned on by default (absence is often legitimately ignorable);
  revisiting that asymmetry is an open question (§13).
- Combinators must not allocate, box, or call through vtables beyond what
  the closure arguments themselves require; they inline to the equivalent
  `match` (§8).

Out of scope for this slice (later slices may add): iterator integration
(`Option` as a 0-or-1 iterator), `collect` into `Result`, async `?`,
error-reporting/context helpers, and any `Try`-like generalisation of `?`
to user-defined types. `?` in v2 works on exactly these two builtins.

---

## 7. No null

1. **There is no `null` literal, no `nil`, and no null value of any type.**
   The tokens `null` and `nil` are rejected with a teaching diagnostic, e.g.
   (English form): "`null` does not exist in Pirbaba. If a value may be
   absent, use `Option<T>` with `Some(value)` / `None`." The Bangla and
   Banglish forms of that diagnostic suggest `বিকল্প` / `কিছু` / `নেই` and
   `bikolpo` / `kichu` / `nei` respectively (§9). No Bangla or Banglish
   null keyword is introduced — inventing one would defeat the purpose.
2. **References/pointers are never null.** Where the language has references
   (ownership slice), a reference always points at a live value. "Maybe a
   reference" is spelled `Option<&T>` / `বিকল্প<&T>` / `bikolpo<&T>`, and
   the compiler may use the null bit-pattern internally as the `None`
   representation (§8) without ever exposing a null to the programmer.
3. **No implicit nullability.** A parameter of type `T` cannot be passed
   "nothing"; a field of type `T` cannot be left unset; a function returning
   `T` cannot return absence. Absence must be declared: `Option<T>`.
4. **No truthiness shortcut.** `None` is not `false`, `Some(0)` is not
   `false`, `Err(...)` is not `false`. Conditions require booleans;
   variant tests use `match`, `is_some()`/`is_ok()`, or pattern binding
   (per the pattern slice).
5. **FFI boundary is where null is quarantined.** C APIs that return
   possibly-null pointers are wrapped at the boundary into `Option<Ptr>`
   (or a non-null pointer type) by the FFI slice; null never crosses into
   Pirbaba code as a value. The reverse direction (passing `None` out as a
   C `NULL`) is an explicit conversion in the wrapper, visible in code.

The beginner-facing summary, suitable for the learning material: *"In
Pirbaba, a box either has something in it — `কিছু` — or the box itself tells
you `নেই`. There is no invisible empty that crashes your program later."*

---

## 8. Representation and cost (design targets)

These are requirements on a future implementation, not measurements of one.

- **Zero-cost abstraction.** `Option<T>` / `Result<T, E>` operations compile
  to the same code as a hand-written tagged union and `match`. No heap
  allocation, no reference counting, no runtime type tags beyond the
  discriminant, no exceptions machinery.
- **Discriminant.** In the general case, one discriminant word (or the
  smallest the layout slice allows) plus the larger payload, aligned to the
  stricter payload alignment.
- **Niche optimisation (required for pointer-like payloads).** When `T` has
  a bit-pattern that is never a valid `T` — a non-null reference/pointer,
  a non-zero integer type, a function pointer — `Option<T>` must reuse that
  pattern for `None` and occupy exactly `size_of::<T>()`. This makes
  `Option<&T>` free, which is what makes "no null, use `Option`" costless
  in the common case. Which payload types qualify is enumerated by the
  layout slice; this slice requires at minimum references/pointers if the
  language has them.
- **No guaranteed layout by default.** Field order and discriminant values
  are unspecified for ordinary Pirbaba code (the compiler may reorder).
  A C-compatible layout is available only through an explicit repr
  annotation from the FFI slice, mapping to a C struct of
  `{ bool tag; union { T ok; E err; } }` (and analogously for `Option`).
  Code must not transmute or pointer-cast its way to the discriminant.
- **Drop/move.** Destroying an `Option`/`Result` destroys exactly the live
  payload, once. Moving one moves the payload; the source is thereafter
  unusable under the ownership rules, not a secret `None`.
- **Thread-safety** follows the payloads: `Option<T>` is sendable/shareable
  exactly when `T` is (rules owned by the concurrency slice).

---

## 9. Diagnostics

Error quality is part of the spec, in all three languages:

- **Stable codes.** Each diagnostic in this slice gets a stable code in a
  reserved range (proposed `E26xx`: e.g. non-exhaustive match, `?` in wrong
  return type, `?` error-type mismatch, `Option`/`Result` mixing through
  `?`, `null`/`nil` used, reserved name reused, ambiguous `None` type).
  Codes never change meaning once shipped; messages may improve.
- **Trilingual messages.** Every `E26xx` message exists in English, Bangla
  script, and Banglish with the same information content — same facts, same
  suggestion, same span — selected by the user's language setting, not by
  which spelling the file used. A Bangla-speaking beginner must never get a
  thinner explanation than an English-speaking one.
- **Echo the programmer's spelling.** If the code says `ফলাফল`, the
  diagnostic says `ফলাফল`/`ঠিক`/`ভুল`, not `Result`/`Ok`/`Err`. If the
  file mixes spellings, each mention echoes the nearest relevant site.
- **Suggest the fix.** Mismatched `?` suggests `map_err`; `Option` in a
  `Result` function suggests `ok_or`; `null` suggests `Option`/`বিকল্প`/
  `bikolpo`; non-exhaustive match names the missing variant and offers to
  insert the arm. Suggestions are shown as code the beginner can copy.
- **No cascade.** One misuse produces one primary diagnostic; the compiler
  must not follow a `?` type error with a stream of secondary errors about
  the same expression.

---

## 10. Test plan (to be written with the implementation)

No test below exists yet. This is the list an implementation must satisfy;
writing the tests is part of implementing the slice, not a later chore.

### 10.1 Parser / name resolution

- All twelve trilingual names parse in type and constructor position.
- Reserved-name reuse (`let kichu = 1;`, `fn ঠিক() {}`, a user type named
  `Result`) is rejected with the reserved-name diagnostic.
- Near-miss spellings (`some`, `Kichu`, `bikalpa`, `vul`, `nai`) produce
  "did you mean" diagnostics, not acceptance and not a bare parse error.
- Bangla names in NFC and non-NFC byte forms resolve identically.
- `null` and `nil` produce the teaching diagnostic (§7.1) in all three
  message languages.

### 10.2 Type checker

- Constructor inference: `Some(1)`, `কিছু(1)`, `kichu(1)` all infer the same
  type; bare `None`/`নেই`/`nei` without context errors helpfully, and with
  context (return, argument, annotation) infers.
- Exhaustiveness: missing `None` arm, missing `Err` arm, and redundant arm
  each diagnosed; wildcard arm accepted.
- `?` accepted in matching return types; rejected in plain-return
  functions, in `Option`↔`Result` mixes, and on non-`Option`/`Result`
  operands — each with its specific diagnostic and suggestion.
- `?` with mismatched error types rejected, suggesting `map_err`;
  the same code with explicit `map_err` accepted.
- No implicit conversion: `Option<i64>` is not an `i64`, `None` is not an
  `i64`, `Ok(1)` is not an `i64`, in argument, return, and assignment
  positions.
- Nested types: `Option<Option<T>>` and `Result<Result<T, E>, E>` type-check,
  `x??` unwraps two layers, `flatten`/`transpose` have the specified types.

### 10.3 Runtime behaviour

- Golden programs: safe division, list search returning `Option`, text
  parsing returning `Result`, a three-step `?` pipeline failing at each
  step in turn — exact stdout and exit code asserted.
- Every combinator in §6 exercised on both variants (present/absent,
  success/failure), including laziness: `unwrap_or_else`/`ok_or_else`
  closures are not called on the success path (asserted with a counter).
- `unwrap`/`expect` on the wrong variant panic with the specified message
  shape and location; `?` never panics.
- Cleanup on `?` early-return: a resource acquired before a failing `?`
  is released exactly once (with the ownership slice's test harness).
- Equality/ordering table from §4 verified exhaustively for small payloads.
- Layout assertions: `size_of::<Option<&T>>() == size_of::<&T>()` (niche),
  general-case size/alignment within the bounds §8 states, C-repr layout
  matches the specified struct byte-for-byte (with the FFI slice).

### 10.4 Trilingual equivalence (the parity proof)

- For every golden program in §10.3, three versions exist — English,
  Bangla, Banglish spellings, otherwise identical — and must produce
  **identical** stdout, stderr (modulo the echoed spelling), exit code,
  and, where the compiler exposes it, identical intermediate
  representation after name resolution.
- Mixed-spelling programs (declare in one language, construct in another,
  match in the third) compile and behave identically.
- Every `E26xx` diagnostic is snapshot-tested in all three message
  languages, asserting the same code, span, and suggestion content.

### 10.5 Negative / robustness

- Fuzzed or mutated programs around `?`, constructors, and matches never
  crash the compiler; they produce diagnostics.
- Deeply nested `Option<Option<Option<…>>>` and long `?` chains hit, at
  worst, a documented recursion limit with a clean diagnostic — never a
  stack-overflow crash.

---

## 11. Acceptance criteria

This slice is done only when **all** of the following hold on one exact
implementation, verified by running its test suite (not by reading code):

- [ ] `Option`/`বিকল্প`/`bikolpo` and `Result`/`ফলাফল`/`folafol`, with all
      six constructor spellings each, parse, resolve to single builtin
      identities, and mix freely (§3.2).
- [ ] Exhaustive matching enforced; non-exhaustive matches rejected with
      the missing variant named in the programmer's spelling.
- [ ] `?` propagates for both types under the rules of §5.2, including
      rejection cases and their suggestions; no implicit error conversion
      and no `Option`↔`Result` mixing through `?`.
- [ ] No `null`/`nil` value or literal exists; both tokens produce the
      trilingual teaching diagnostic; references cannot be null and
      `Option<&T>` is the spelling of "maybe a reference".
- [ ] The §6 core operations exist with the specified semantics, laziness,
      and panic behaviour; unused-`Result` warning fires.
- [ ] Niche optimisation holds for pointer-like payloads; combinators
      introduce no allocation; C-repr mapping matches §8.
- [ ] All `E26xx` diagnostics exist in English, Bangla, and Banglish with
      equal content, stable codes, and spelling echo.
- [ ] The full §10 test plan is implemented and green, including the
      trilingual-equivalence suite (§10.4) — parity demonstrated, not
      claimed.
- [ ] Learning material explains `বিকল্প`/`কিছু`/`নেই` and
      `ফলাফল`/`ঠিক`/`ভুল` with a worked example a beginner can follow,
      in all three languages, matching the implemented behaviour exactly.

Until every box is checked against a real implementation, the honest status
of this slice remains: **specified, not implemented**.

---

## 12. Comparison criteria: C, Rust, Go

How Pirbaba's design should be judged against the three reference points.
This is a criteria table for evaluating the eventual implementation — not a
claim that Pirbaba currently beats anyone at anything, since Pirbaba's
version does not exist yet.

| Criterion | C | Rust | Go | Pirbaba target (this spec) |
|---|---|---|---|---|
| Absence | `NULL` pointer; any pointer may be null, unchecked | `Option<T>`, exhaustive | `nil` for pointers/interfaces/maps/slices; unchecked | `Option`/`বিকল্প`/`bikolpo`; no null at all (§7) |
| Failure | Return codes, `errno`, out-parameters; easily ignored | `Result<T, E>`, must handle or propagate | `(T, error)` pair; error can be assigned to `_` and ignored | `Result`/`ফলাফল`/`folafol`; unused-`Result` warning (§6) |
| Propagation | Manual `if (rc) goto fail;` chains | `?` with implicit `From` error conversion | Manual `if err != nil { return err }` after every call | `?`, but **no implicit conversion** — explicit `map_err` (§5.2.2) |
| Exhaustiveness | None; `switch` may omit cases silently | Compiler-enforced | None for error/absence | Compiler-enforced (§4) |
| Runtime cost | Manual tagged union; zero overhead, zero safety | Zero-cost; niche optimisation (`Option<&T>` = pointer size) | Interface error values may allocate; nil checks are cheap but manual | Zero-cost with niche optimisation required (§8) |
| FFI reality | Native: nulls and codes are the ABI | Wrappers convert at the boundary | cgo boundary converts | Boundary quarantines null into `Option` (§7.5); C-repr tagged union (§8) |
| Beginner learnability | Simple syntax, invisible traps | Powerful, but `?` + `From` + trait errors overwhelm newcomers | Very learnable; verbosity is the tax | Bangla-first names that explain themselves (`কিছু`/`নেই`, `ঠিক`/`ভুল`); hidden conversions refused |
| Diagnostics | Minimal | Excellent, English-only | Plain, English-only | Trilingual, equal content, spelling echo (§9) |

Judgement criteria for the implementation review, in priority order:

1. **Safety parity with Rust**: no null dereference, no ignored failure, no
   non-exhaustive handling can compile. Anything less fails the slice,
   however ergonomic it feels.
2. **Cost parity with C/Rust**: `Option<&T>` pointer-sized, combinators
   allocation-free. "Use `Option` instead of null" must never be a
   performance regression a user can measure.
3. **Ergonomics between Go and Rust**: `?` removes Go's repetitive
   `if err != nil` tax; refusing implicit conversion keeps the explicitness
   Go programmers value and beginners can trace. If real programs drown in
   `map_err`, that is evidence to revisit §5.2.2 in a later slice — with
   data, not taste.
4. **Learnability beyond all three**: a Bangla-speaking beginner reads
   `বিকল্প`, `কিছু`, `নেই`, `ফলাফল`, `ঠিক`, `ভুল` and guesses the
   semantics correctly before being taught. Test this on actual beginners
   if possible; the names are a hypothesis until then.
5. **FFI honesty**: wrapping a C API that returns `NULL`/error codes takes
   a small, obvious wrapper — not a fight. If the boundary is painful,
   users will route around the types, and the safety story collapses.

Known trade-offs accepted by this design: sum types make some C/Go idioms
(sentinel returns, nullable fields) require restructuring rather than
transliteration; exhaustive matching makes adding a variant a breaking
change at every match site (a feature for correctness, a cost for API
evolution — a non-exhaustive-variant mechanism belongs to the enum slice if
wanted); and reserving common Bangla words (§3.3) removes them from user
code.

---

## 13. Open questions (need rulings, not guesses)

1. **Method-name parity.** Do `map`, `unwrap`, `is_some`, … get Bangla and
   Banglish aliases, and if so, under what whole-language rule? (§6 records
   the current asymmetry as a parity gap.)
2. **Reservation strictness.** Total reservation of the twelve names, or
   context-sensitive (only in type/constructor position), freeing `কিছু` /
   `ঠিক` / `kichu` / `thik` as ordinary identifiers elsewhere? (§3.3)
3. **Error conversion.** Does a later slice add a `From`-like conversion for
   `?`, and what diagnostic/learning safeguards come with it? (§5.2.2)
4. **Unused-`Option` warning.** Warn like unused-`Result`, or stay silent?
   (§6)
5. **`main` returning `Result`.** Exact exit codes and error printing, with
   the runtime slice. (§5.2.7)
6. **Ordering.** Confirm `None < Some(_)`, `Err(_) < Ok(_)` with the
   ordering slice. (§4)

None of these block writing the spec; all of them block claiming the slice
is finished.

---

## 14. Dependencies on other slices

Core grammar and expression precedence (`?` binding, §5.2.4) · generics
(`Option<T>` syntax and inference) · pattern matching (exhaustiveness
machinery) · ownership/resources (payload move/drop, cleanup on `?`) ·
layout (discriminant, niche set) · FFI (C-repr, null quarantine) ·
diagnostics framework (codes, trilingual message catalogue) · formatting
(panic/`main`-error printing) · closures (combinator arguments, `?` inside
closures) · concurrency (send/share rules). This slice specifies the
*contract* those slices must jointly satisfy for `Option`/`Result`; it
implements none of them.
