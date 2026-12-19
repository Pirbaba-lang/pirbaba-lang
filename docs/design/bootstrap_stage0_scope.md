# 91 — Bootstrap Stage 0: Minimal Scope and Subset Language (v2)

Status: **SPEC ONLY. Nothing in this document is implemented.**
The repository at restart contains only `CHARTER.md`, `README.md`, and empty
directories. There is no stage 0 compiler, no runtime, no test suite, and no
benchmark result yet. Every performance or safety statement below is a
*target to be measured*, not a claim. Any number quoted before the
verification protocol in §10 has been run is unverified.

Governing charter (from `CHARTER.md`, restated because it constrains scope):

1. Trilingual 1:1:1 — every keyword/type/builtin/diagnostic in English,
   Bangla script, and Banglish. No subset.
2. Fast as C — measured vs `gcc -O2` every step, geomean reported.
3. Memory-safe as Rust — ownership/borrow, no null, bounds-checked,
   `unsafe` explicit.
4. Compile fast as Go — measured compile time every step.
5. Assembly-written bootstrap seed; self-hosting endgame.
6. Accurate over volume. Bootstrap only, then ask the user for suggestion.

---

## 1. Purpose and definition of done

Stage 0 is a compiler **written by hand in x86-64 assembly** whose only job
is to compile stage 1 — the first compiler written in Pirbaba itself — and
nothing more. It is a bootstrap seed, not a product.

Stage 0 is done when **all** of the following hold, with evidence (§11):

- It compiles the stage 1 source tree, which is written **only** in the
  subset defined in §4–§7, into a working stage 1 binary.
- That stage 1 binary compiles and correctly runs at least the acceptance
  corpus of §11 (it does not yet need to compile itself; that fixed-point
  test belongs to stage 1's scope, not stage 0's).
- The full test plan of §9 passes and the verification protocol of §10 has
  been run and reported, pass or fail, with real numbers.
- Work then **stops** and the user is asked for direction (charter rule 6).
  Stage 0 scope does not grow by accretion.

### 1.1 The one apparent contradiction, resolved

The task asks for a *subset language*; the charter says *no subset* for
trilingual parity. Both hold simultaneously under this reading, which this
spec adopts as a hard rule:

> **The feature set is a subset. Parity inside that subset is total.**
> Every keyword, type name, builtin, and diagnostic that exists in stage 0
> exists in all three dialects with identical semantics. There is no
> English-only feature, no Bangla-only feature, and no diagnostic that
> falls back to English. A feature that cannot yet be expressed 1:1:1 does
> not enter stage 0.

Conversely, features outside the subset (generics, traits, closures, …)
exist in *no* dialect at stage 0. That is a feature cut, not a parity cut.

## 2. Minimality principle

Every construct in the subset must earn its place by a concrete need of a
compiler written in it (lexing, parsing, symbol tables, AST storage, code
emission, file I/O, diagnostics). If stage 1 can be written without a
construct at acceptable clarity, the construct is cut and stage 1 may add
it to the full language later. §4.6 is the justification table; a construct
with no row there does not belong.

The dual rule: the subset must be *sufficient*. Stage 1's author must never
need to escape to assembly, FFI, or a stage-0-only hack to write a lexer,
parser, checker, and code generator. If a stage 1 need cannot be met, that
is a spec bug to fix here, before stage 0 code is written — not a workaround
to bury in stage 1.

## 3. Platform and implementation constraints (stage 0 itself)

| Decision | Choice | Reason |
|---|---|---|
| Host/target | Linux x86-64 only | One target keeps the seed small; ports are stage 1+ work. |
| Assembler dialect | GNU `as`, `.intel_syntax noprefix` | No extra dependency beyond binutils; Intel syntax is the readable form. |
| Linking | GNU `ld`, static, no libc | Raw syscalls only; nothing to version or break. |
| Stage 0 output | GNU assembly text (`.s`), assembled/linked by `as`+`ld` | Emitting text is far smaller in hand-written asm than an ELF writer with relocations, and the output is human-auditable while debugging the seed. Direct ELF emission is a stage 1+ goal. Honest consequence: stage 0 is **not** yet a single self-contained binary. |
| Runtime | Small hand-written asm runtime linked into every output program (entry, arena allocator, panic/trap path, I/O syscalls) | Compiled programs also use no libc. |
| Determinism | Same input ⇒ byte-identical `.s` output | Required for trilingual-equivalence and regression tests (§9). No hash-iteration order, timestamps, or addresses may leak into output. |
| Size expectation | Estimate only: a few thousand lines of asm total | Labelled an estimate, not a budget to game. If it balloons, scope — not cleverness — is the first suspect. |

Proposed layout (not created by this spec):

```
asm/stage0/   lexer.s  parser.s  check.s  codegen.s  diag.s  main.s
asm/runtime/  runtime.s            (linked into compiled programs)
tests/stage0/ pos/ neg/ trilingual/ bench/
docs/design/      this file and siblings
```

## 4. The subset language

Source files use the `.prr` extension. A program is one or more files
combined by `include` (§4.5); there is no module system at stage 0.

### 4.1 Lexical rules

- Encoding is UTF-8. Invalid UTF-8 is a diagnostic, never a crash.
- Identifiers: Unicode letters (explicitly including Bangla script),
  digits, and `_`, not starting with a digit. Identifiers in any script
  are legal in any dialect; dialect is a property of keywords, not files.
  Mixed-dialect programs are legal and must behave identically.
- Integer literals: decimal, `0x` hex, `0b` binary; `_` separators allowed.
  Digits may be ASCII (`0-9`) or Bangla (`০-৯`) and may be **mixed within
  one literal** (`৪2` and `4২` both equal 42) — parity applies to numerals.
- String literals: double-quoted UTF-8, escapes `\n \t \r \\ \" \0 \xNN`.
  Byte-string literals `b"..."` produce `bytes` (§4.3). No interpolation.
- Character literal `'a'` is a `u8` byte value; a multi-byte character
  literal is a diagnostic (codepoints are `i64` values obtained via
  builtins, §7 — no `char` type at stage 0).
- Comments: `//` line and `/* … */` block, non-nesting.
- Semicolons terminate statements. No significant whitespace.
- Reserved words are exactly the keyword table of §8, in all three
  spellings. A keyword in any dialect is reserved in every dialect, so
  `jodi` can never be an English-dialect identifier either. This prevents
  the same program changing meaning by dialect.

### 4.2 Grammar (EBNF, English spellings shown; §8 gives all three)

```ebnf
program     = { include | decl } ;
include     = "include" string_lit ";" ;
decl        = fn_decl | struct_decl | const_decl ;
fn_decl     = "fn" ident "(" [ param { "," param } ] ")" [ "->" type ]
              block ;
param       = [ "&" [ "mut" ] ] ident ":" type ;
struct_decl = "struct" ident "{" field { "," field } [ "," ] "}" ;
field       = ident ":" type ;
const_decl  = "const" ident ":" type "=" const_expr ";" ;

block       = "{" { stmt } "}" ;
stmt        = let_stmt | assign_stmt | if_stmt | while_stmt | for_stmt
            | return_stmt | break_stmt | continue_stmt | expr_stmt ;
let_stmt    = "let" [ "mut" ] ident [ ":" type ] "=" expr ";" ;
assign_stmt = place ( "=" | "+=" | "-=" | "*=" | "/=" | "%="
                    | "&=" | "|=" | "^=" | "<<=" | ">>=" ) expr ";" ;
if_stmt     = "if" expr block [ "else" ( if_stmt | block ) ] ;
while_stmt  = "while" expr block ;
for_stmt    = "for" ident "in" expr ".." expr block ;   (* i64 range *)
return_stmt = "return" [ expr ] ";" ;
place       = ident { "." ident | "[" expr "]" } ;

expr        = or_expr ;
or_expr     = and_expr { "or" and_expr } ;        (* short-circuit *)
and_expr    = cmp_expr { "and" cmp_expr } ;       (* short-circuit *)
cmp_expr    = bit_expr [ cmp_op bit_expr ] ;      (* non-chaining *)
bit_expr    = shift_expr { ("&" | "|" | "^") shift_expr } ;
shift_expr  = add_expr { ("<<" | ">>") add_expr } ;
add_expr    = mul_expr { ("+" | "-") mul_expr } ;
mul_expr    = unary { ("*" | "/" | "%") unary } ;
unary       = ("-" | "not" | "~") unary | postfix ;
postfix     = primary { "." ident | "[" expr "]" | "(" [ args ] ")" } ;
primary     = literal | ident | "(" expr ")"
            | struct_lit | vec_lit ;
struct_lit  = ident "{" ident ":" expr { "," ident ":" expr } [ "," ] "}" ;
vec_lit     = "[" [ expr { "," expr } ] "]" ;     (* element type inferred *)
type        = "i64" | "u64" | "u8" | "bool" | "str" | "bytes"
            | "Vec" "[" type "]" | ident ;        (* struct name *)
```

Notes that are part of the spec, not implementation detail:

- Comparison operators do not chain: `a < b < c` is a parse diagnostic,
  not `(a < b) < c`. (Silent-miscompile class; explicitly closed.)
- `if`/`while` conditions must be `bool`. There is no truthiness.
- A function with no `->` returns unit. `main` is `fn main() -> i64` or
  `fn main()`; its `i64` result is the process exit code.
- Missing return on any path of a value-returning function is a compile
  error, checked structurally (last statement / exhaustive `if`/`else`).
- Recursion is supported (needed for recursive-descent parsing and AST
  walks). No tail-call guarantee.
- Maximum nesting depth for expressions/blocks is a defined limit
  (proposed: 512) producing a diagnostic — deeply nested input must never
  segfault the compiler (§9 fuzz gate).

### 4.3 Types

| Type | Meaning | Copy or move |
|---|---|---|
| `i64` | Signed 64-bit. The default integer; all indexing/counts. | Copy |
| `u64` | Unsigned 64-bit, for hashing/bit work. No implicit conversion to/from `i64`; explicit builtin casts (§7). | Copy |
| `u8` | Byte. Storage in `bytes`/`Vec[u8]`; arithmetic promotes explicitly via cast, never implicitly. | Copy |
| `bool` | `true` / `false` only. Not an integer. | Copy |
| `str` | Immutable UTF-8 view. Only from string literals and builtin results; cannot be stored in a struct or `Vec`, cannot be mutated, has no null form. | Copy (view) |
| `bytes` | Owned, growable byte buffer (the compiler's workhorse: source text, output text, names). | Move |
| `Vec[T]` | Owned, growable vector. `T` is a scalar, `bytes`, a struct, or `Vec[…]` one level deep. This is the **only** generic in stage 0, monomorphised per instantiation. | Move |
| struct name | Plain data aggregate, fields in declaration order, no methods, no padding control, no inheritance. | Move if any field moves, else copy |

Deliberately absent types: floats (stage 1 parses float literals as text;
it does not need float arithmetic to compile them), `char`, tuples (use a
struct or an `&mut` out-parameter), enums/tagged unions (stage 1 represents
node kinds as `i64` constants plus struct fields — the classic
struct-of-arrays compiler design; enums are a stage 1 language addition),
slices (pass `&Vec[T]` plus an index range), pointers of any kind,
references as values (§5), `Option`/`Result` (stage 1 uses status `i64`
plus out-parameters; absence is represented explicitly, never by null).

### 4.4 Semantics that must not be left vague

- **Evaluation order** is left-to-right, including call arguments. This is
  observable through `&mut` parameters and traps, so it is specified.
- **Integer overflow** on `+ - *`, unary `-`, and `INT_MIN / -1` **traps**
  (panic path, §6) in stage 0-compiled programs. Wrapping arithmetic is
  available only through explicitly named builtins (§7). Rationale: a
  compiler that silently wraps its own offsets is a miscompile factory;
  the performance cost is measured in §10, not assumed away.
- **Division/modulo by zero traps.** It is never a raw `SIGFPE` with empty
  stderr.
- **Shifts** with count outside `0..63` trap.
- **Indexing** `v[i]` / `b[i]` is bounds-checked; out-of-range traps.
  There is no unchecked indexing in the subset.
- `for i in lo..hi` iterates `lo ≤ i < hi`, evaluates bounds once, and
  `i` is immutable. Empty or reversed ranges iterate zero times.
- Struct literal must name every field exactly once. No defaults, no
  partial literals, no field punning.
- `const` values are compile-time `i64`/`u64`/`bool`/`str` literals and
  constant arithmetic over earlier consts. No const functions.
- Name resolution: lexical scopes; shadowing is allowed only in a nested
  block, never twice in the same block. Functions and structs live in one
  declaration namespace per program; forward references are allowed
  (declaration pass before body checking, §9 design), so file order does
  not matter except for `const` dependencies, which must be acyclic.

### 4.5 `include`

`include "path";` splices another `.prr` file's declarations, resolved
relative to the including file. Cycles and duplicate inclusion of the same
canonical path are diagnostics. This is intentionally *not* a module
system: no namespaces, no visibility, no separate compilation. It exists
so stage 1 can be split into `lex.prr`, `parse.prr`, `codegen.prr`, …
instead of one multi-thousand-line file. The keyword is recognised in all
three spellings (a known failure mode of earlier attempts was splicing
that only recognised the English spelling — §9 tests this explicitly).

### 4.6 Justification table (feature → stage 1 need)

| Construct | Stage 1 need |
|---|---|
| `i64`, arithmetic, bitwise, shifts | Token kinds, AST node indices, offsets, hashing, code emission. |
| `u64` | Hash table keys without sign-extension bugs. |
| `u8`, `bytes` | Source text, output assembly text, identifier names. |
| `bool`, `and`/`or`/`not` | Parser/checker conditions. |
| `str` literals | Emitting assembly mnemonics, diagnostic text. |
| `Vec[T]` | Token stream, AST arena, symbol table, fixup lists. |
| Structs | Token, symbol, AST node, type descriptor records. |
| Functions + recursion | Recursive-descent parser, tree walks. |
| `&` / `&mut` parameters | Passing arenas/tables without copying or aliasing hazards (§5). |
| `if`/`while`/`for` range, `break`/`continue` | Lexer and codegen loops. |
| `include` | Splitting stage 1 into files. |
| File/argv/stdout/stderr builtins | A compiler's entire I/O surface. |
| `const` | Token-kind and opcode constants. |

Anything not in this table — closures, methods, generics beyond `Vec`,
traits/interfaces, enums, pattern matching, async, threads, FFI, macros,
exceptions, GC, reflection, operator overloading — is **out of stage 0**,
in every dialect equally.

## 5. Memory safety model (subset-honest)

Stage 0 does **not** implement Rust's borrow checker and must never claim
to. Instead the subset is restricted so that a small set of syntactic,
easily-checked rules gives memory safety by construction:

1. **No null, no raw pointers, no `unsafe`.** The subset has no spelling
   for any of them. There is nothing to dereference wrongly.
2. **References exist only as parameters** (`&T`, `&mut T`). A reference
   cannot be stored in a variable, field, or `Vec`, cannot be returned,
   and cannot be captured (there are no closures). Therefore no reference
   can outlive the call it was passed to, and no lifetime inference is
   needed. This is the load-bearing restriction of the whole design.
3. **Move semantics** for `bytes`, `Vec[T]`, and structs containing them:
   assignment/passing by value moves; use after move is a compile error.
   Scalars and all-copy structs copy.
4. **Aliasing rule:** in one call, the same root variable may not be
   passed as two reference arguments, nor as both a reference and a moved
   value. (Syntactic root check — simple enough for hand-written asm.)
   While a `&mut` parameter is live inside a callee, the caller cannot
   touch the value because control is in the callee and rule 2 prevents
   the reference escaping.
5. **Bounds, overflow, divide-by-zero, and shift checks** trap (§4.4);
   they are not undefined behaviour and cannot be disabled by a flag in
   stage 0.
6. **Definite assignment:** reading a variable before assignment on some
   path is a compile error. There is no uninitialised memory in the
   language. (Locals are always initialised by `let … = …`.)
7. **Type checking is total:** unknown type names are errors (never
   silently `i64`), argument counts/types must match exactly, no implicit
   numeric conversions, `bool` is not an integer.
8. **Allocation is arena/leak based** in stage 0-compiled programs: memory
   is obtained from a growing `mmap` arena and never freed; `Vec` growth
   copies and abandons the old buffer. This is safe (no use-after-free,
   no double-free, because there is no free) at the cost of memory growth
   bounded by total allocation. It is acceptable for a compiler process
   and is **explicitly a stage 0 limitation**, to be revisited with real
   ownership-based reclamation in stage 1+. It must be reported as such,
   not dressed up as Rust-equivalent resource management.
9. **Indexing a `Vec` of move-type structs yields a place, not a copy:**
   field access in place is allowed; copying the whole element out is a
   compile error (it would alias owned buffers). Passing `&v[i]` follows
   rule 4.

Known residual risks that rules 1–9 do not by themselves close, and which
§9 must probe: aliasing through two different roots that secretly share a
buffer (should be impossible if moves are checked — test it), `Vec` growth
invalidating a `&v[i]` held across a call that pushes through another path
(rule 4 is the defence — test it), and stack exhaustion from unbounded
recursion in compiled programs (define behaviour: guard page / explicit
depth check in runtime, trap with diagnostic, never silent corruption).

## 6. Diagnostics and traps

- Every compile error carries: stable code (`E001`, `E002`, …), file,
  line, and **column counted in Unicode codepoints** (not bytes — Bangla
  text must point at the right character), plus the offending source line
  with a caret.
- Every diagnostic text exists in all three dialects in one table.
  `--lang en|bn|banglish` selects the output dialect; the default is
  English, and the choice never changes *which* errors are reported, only
  their wording. A missing translation is a build/test failure of stage 0
  itself (§9), never a runtime fallback to English.
- Exit codes: `0` success; `1` source diagnostics; `2` usage/IO error.
  The compiler never exits by signal on any input (§9 fuzz gate).
- Runtime traps in compiled programs (bounds, overflow, div-by-zero,
  shift, explicit `panic`) print a trilingual-capable message with source
  location where available and exit `101`. No trap is a bare signal.

## 7. Builtins (complete list — anything else is stage 1 stdlib)

Builtins are part of the language surface, so each has three spellings
(§8) and identical semantics. The list is closed:

| Group | Builtins |
|---|---|
| Output | `write_stdout(bytes/str)`, `write_stderr(bytes/str)` |
| Files | `read_file(path: str/bytes) -> bytes` + status via out-param, `write_file(path, data) -> bool` |
| Process | `arg_count() -> i64`, `arg_bytes(i) -> bytes`, `exit(code)` |
| `bytes` | `len`, `push_byte`, `byte_at`, `set_byte`, `append_bytes`, `append_str`, `append_i64` (decimal formatting — codegen needs it), `slice_eq_str` (compare range to literal, for keyword lookup), `clear` |
| `Vec[T]` | `len`, `push`, `pop` (traps on empty), `clear`, indexing via `[]` |
| `str` | `len`, `byte_at` |
| Casts | `i64_of_u8`, `u8_of_i64` (traps out of range), `u64_of_i64`, `i64_of_u64` (bit-preserving, named as such), `i64_of_bool` |
| Wrapping math | `wrap_add`, `wrap_sub`, `wrap_mul` (for hashing) |
| Checks | `assert(cond)`, `panic(msg)` |

No `syscall` builtin, no inline asm, no FFI in the subset: stage 1 must be
writable without them, and their absence is what makes the safety story of
§5 arguable at all. If stage 1 turns out to need one, that is a spec
change requiring user-visible justification, not a quiet addition.

## 8. Trilingual keyword/type/builtin table

Spellings already established by prior user direction and reused here:
`fn = কাজ = kaj`, `let = ধরো = dhoro`, `return = ফেরত = ferot`,
`if = যদি = jodi`, `else = নাহলে = nahole`, `main = মূল = mul`,
and the type name `সংখ্যা` for the integer type.

All other Bangla/Banglish spellings below are **DRAFT proposals requiring
the user's (native speaker's) ruling before the spec is frozen.** They are
written down so the parity matrix has a concrete shape to test against,
not because they are decided. Inventing them silently and presenting them
as final would repeat a known past failure.

| Concept | English | Bangla (draft*) | Banglish (draft*) |
|---|---|---|---|
| function | `fn` | কাজ | `kaj` |
| let | `let` | ধরো | `dhoro` |
| mutable | `mut` | বদল | `bodol` |
| return | `return` | ফেরত | `ferot` |
| if | `if` | যদি | `jodi` |
| else | `else` | নাহলে | `nahole` |
| while | `while` | যতক্ষণ | `jotokkhon` |
| for | `for` | প্রতিটি | `protiti` |
| in | `in` | মধ্যে | `moddhe` |
| break | `break` | থামো | `thamo` |
| continue | `continue` | চলো | `cholo` |
| struct | `struct` | গঠন | `gothon` |
| const | `const` | ধ্রুবক | `dhrubok` |
| include | `include` | যোগ | `jog` |
| true | `true` | সত্য | `sotyo` |
| false | `false` | মিথ্যা | `mittha` |
| and | `and` | এবং | `ebong` |
| or | `or` | অথবা | `othoba` |
| not | `not` | না | `na` |
| entry point | `main` | মূল | `mul` |
| i64 | `i64` | সংখ্যা | `songkhya` |
| u64 | `u64` | বড়সংখ্যা | `borosongkhya` |
| u8 | `u8` | বাইট | `bait` |
| bool | `bool` | বুল | `bul` |
| str | `str` | লেখা | `lekha` |
| bytes | `bytes` | বাইটসারি | `baitsari` |
| Vec | `Vec` | সারি | `sari` |

\* Except the established spellings named above the table.

Rules:

- The table is **closed**: a concept not in it (or in the builtin table,
  which needs the same treatment before freeze) has no spelling in any
  dialect at stage 0.
- All three spellings of a concept are interchangeable everywhere,
  including mixed within one file, one function, one line.
- The parity test (§9) is mechanical: for every row, a program using that
  spelling in keyword/type position must compile, and the three dialect
  versions of the same program must emit **byte-identical** assembly.
  Byte-identical output is the strongest cheap proof that parity is
  semantic, not cosmetic.
- Struct field names, function names, and variable names are user
  identifiers, not language surface; they are not translated. (Whether
  stage 1's *standard library* names get trilingual aliases is a stage 1
  decision, explicitly not smuggled into stage 0.)

## 9. Design of the stage 0 compiler (assembly) and test plan

### 9.1 Compiler pipeline

1. **Read** all included files into arena buffers; remember per-file line
   tables for diagnostics.
2. **Lex** the whole program into a token array in the arena (kind,
   file, line, column, payload). Keyword recognition is a table lookup
   over all three spellings mapping to one token kind — parity is
   structural here, not patched per-dialect.
3. **Declaration pass:** register every `fn` signature, `struct` layout,
   and `const` before checking any body, so forward references work.
4. **Check + codegen** per function body: recursive descent over the token
   array, type checking integrated with emission, locals in stack slots,
   expression evaluation through `rax` with push/pop for binary operands.
   No optimiser, no register allocator at stage 0 — deliberately. The
   cost is measured in §10; optimisation is stage 1's job, and a clever
   stage 0 would be a liability, not an asset.
5. **Emit** `.s` text deterministically; a driver runs `as` + `ld` with
   the runtime. Compile-time measurement reports stage 0 alone and the
   full pipeline separately (§10), so `as`/`ld` time is never hidden.

Internal data structures in asm mirror what stage 1 will use in Pirbaba
(arena, token array, open-addressing hash table for symbols, fixup-free
emission because signatures are known before bodies). If a structure is
too painful in asm, it is probably too painful to require of stage 1 in
the subset — that feedback loop is intentional.

### 9.2 Test plan

| Suite | Contents | Pass condition |
|---|---|---|
| Positive | One program per construct and per builtin; recursion; struct-of-arrays mini-compiler toy (tokenise + count) as a subset-sufficiency smoke test | Compiles, runs, exact expected stdout/exit code |
| Negative | One program per diagnostic code; use-after-move; double `&mut`; OOB index (compile-time where constant, trap where dynamic); overflow; div-by-zero; missing return; unknown type; chained comparison; include cycle; duplicate declaration | Rejected with the right code/position, or traps with message + exit 101; **never** a signal, never silent acceptance |
| Trilingual | Every §8 row exercised in keyword/type position in all 3 spellings; same program in pure English / pure Bangla / pure Banglish / mixed; Bangla and mixed numerals; `include` in each spelling; diagnostics emitted in each `--lang` | All compile; emitted `.s` **byte-identical** across dialects; diagnostic codes/positions identical, wording per dialect |
| Determinism | Compile the largest test program twice; compile with files included in different order where legal | Byte-identical output |
| Robustness/fuzz | Mutated/truncated/random-byte inputs, deeply nested expressions past the §4.2 limit, huge literals, invalid UTF-8, unterminated string/comment/include | Always exit 0/1/2 with a diagnostic or success; never a signal, hang, or unbounded memory (timeout + cap in harness). Minimum 100k cases before acceptance |
| Bootstrap | Compile the stage 1 tree; run stage 1 on the acceptance corpus | §11 |

Tests are data files with expected stdout/exit/diagnostic-code, run by one
command, with a counted pass/fail summary. A test that is skipped is
reported as skipped, never silently counted as passed.

## 10. Verification protocol: C speed, Rust safety, Go compile time

All three charter comparisons are measured **every step**, from the first
working stage 0, not once at the end. Methodology is fixed here so numbers
are comparable across steps:

- Same machine, same session, release builds: `gcc -O2`, `rustc -O`
  (or `cargo --release`), `go build`. Versions recorded with results.
- Each timing is the median of at least 7 runs after 1 warmup; report
  per-benchmark ratios and the geometric mean. Report raw times too —
  ratios alone hide regressions.
- Benchmarks use the *same algorithm* in each language, written idiomatically
  but not micro-tuned per language. Any benchmark where that is impossible
  says so explicitly.

### 10.1 Fast as C (runtime)

Kernel suite (all expressible in the subset): recursive `fib(35)`, sieve of
Eratosthenes to 10⁷, i64 matrix multiply 512³, hash-table insert/lookup
(10⁶ entries), byte-scan lexer over a 10 MB input, merge sort of 10⁶ i64,
string/bytes append-and-format loop (codegen-shaped).

- **Stage 0 gate:** geomean runtime ≤ **3.0×** `gcc -O2`, no single kernel
  > 5× without a written explanation. This is a *reporting gate with a
  bound*, honestly looser than parity because stage 0 has no optimiser
  (§9.1) and has checked arithmetic (§4.4). Claiming C parity for an
  unoptimised stack-machine codegen would be false; the charter's parity
  target binds stage 1+ (optimising compiler), and stage 0's job is to
  quantify the gap it hands over.
- Also report the same suite compiled by stage 0 vs `rustc -O` and vs Go,
  for context, with the same geomean discipline.

### 10.2 Memory-safe as Rust

Safety is verified by attempted violation, not by assertion:

- The negative suite (§9.2) covers each §5 rule; every case must be a
  compile error or a clean trap. One silent acceptance or one signal
  fails the gate.
- The fuzz gate (§9.2) covers compiler robustness on hostile input.
- A feature-by-feature honesty table is maintained with results:
  ownership ✓ (move checking), borrow ✓-restricted (parameters only, no
  lifetimes), no null ✓, bounds ✓, overflow ✓-trapping, `unsafe` —
  absent (stronger than Rust here, weaker in expressiveness), RAII/
  destructors ✗ (arena leak, §5.8), data-race freedom — N/A (no threads),
  generics/traits ✗ (out of subset). Gaps are listed, never elided.
- Where a subset program has a direct Rust equivalent, behaviour
  (stdout/exit) is diffed against the Rust build as a differential oracle.

### 10.3 Compile fast as Go

- Corpus: the kernel suite plus a stage-1-sized input (the stage 1 tree
  itself once it exists; before that, the largest test program, labelled
  as a proxy).
- Measure: stage 0 alone, stage 0 + `as` + `ld` pipeline, `go build`,
  `gcc -O2`, `rustc -O`, cold (fresh output dir) wall time, median of 7.
- **Stage 0 gate:** full pipeline geomean ≤ **1.0×** `go build` on the
  corpus, with stage-0-only time also reported. An assembly compiler that
  cannot beat Go's compile time on its own subset has a design problem to
  explain, not a number to bury. Binary sizes reported alongside.

If any gate fails, the result is reported as failed with the numbers, and
the fix-or-waive decision goes to the user. Gates are never loosened
retroactively to turn a red result green.

## 11. Acceptance checklist (all required, evidence attached)

- [ ] A1. Stage 0 assembles from a clean checkout with only binutils;
      build command documented and run.
- [ ] A2. Positive, negative, trilingual, determinism suites pass with
      counted results (§9.2); zero unexplained skips.
- [ ] A3. Fuzz gate: ≥100k hostile inputs, zero signals/hangs.
- [ ] A4. Trilingual byte-identical-output proof for the corpus program
      in English, Bangla, Banglish, and mixed forms.
- [ ] A5. §10 measurements run and reported: C-runtime ratios + geomean,
      Rust-safety honesty table + negative/fuzz results, Go compile-time
      ratios (stage 0 alone and full pipeline). Gates met or failures
      reported with numbers and a decision requested.
- [ ] A6. Stage 1 source (subset-only, checked by compiling it with
      stage 0 and by grep-level audit for out-of-subset constructs)
      compiles under stage 0 into a stage 1 binary.
- [ ] A7. Stage 1 binary compiles and correctly runs the acceptance
      corpus (hello, fib, sieve, bytes/file I/O, one trilingual program
      per dialect).
- [ ] A8. Known limitations written down where a user will see them:
      Linux x86-64 only, emits assembly needing `as`/`ld`, arena-leak
      memory model, no optimiser, subset feature list.
- [ ] A9. Work stops; user asked for direction before any stage 1 feature
      expansion (charter rule 6).

## 12. Open questions for the user (block spec freeze, not drafting)

1. **Keyword spellings:** approve/correct the draft Bangla/Banglish column
   of §8, and the builtin spellings (to be tabled the same way). Until
   then they are placeholders, and code written against them may churn.
2. **Overflow semantics:** trapping arithmetic (§4.4) vs C-style wrapping
   with opt-in checks — safety and compiler-correctness argue trap;
   raw speed argues wrap. Stage 0 proposes trap; ruling requested.
3. **Arena-leak memory model** for stage 0-compiled programs (§5.8):
   acceptable for the bootstrap seed only, with real reclamation as a
   stage 1 requirement — confirm.
4. **Emit assembly + `as`/`ld`** (§3) vs investing stage 0 effort in a
   direct ELF writer for a single binary sooner — spec proposes assembly
   first, ELF in stage 1+.
5. **Stage 0 performance gate** at ≤3.0× C geomean with parity deferred
   to the optimising stage 1 (§10.1) — confirm this is an honest reading
   of "fast as C, measured every step," rather than parity demanded of
   the seed itself.

## 13. Explicit non-claims

- Not implemented: everything. This file is the design.
- Stage 0, when built, will not be a general-purpose Pirbaba compiler, will
  not be self-hosting (it is assembly), will not match Rust's full safety
  model (§5, §10.2), and will not be claimed C-fast until §10.1 numbers
  exist and say so.
- Self-hosting is achieved only when a Pirbaba-written compiler compiles
  itself to a fixed point. That is stage 1's acceptance, foreshadowed
  here so stage 0 is scoped to make it possible — and no further.
