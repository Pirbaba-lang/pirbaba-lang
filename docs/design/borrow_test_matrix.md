# 40 — Borrow Checker Accept/Reject Test Matrix (v2)

> **Status: SPEC / DESIGN / TEST PLAN ONLY — UNIMPLEMENTED.**
> There is no Pirbaba borrow checker, no test harness, and no test in this
> document has been run. Every "Pirbaba target" verdict below is a requirement
> for a future implementation, not a measured result. No claim of Rust parity,
> C speed, or Go compile speed is made or implied by this file.
> Charter anchors: memory-safe as Rust (ownership/borrow, no null,
> bounds-checked, `unsafe` explicit), fast as C, compile-fast as Go,
> trilingual 1:1:1 (English = Bangla script = Banglish).

## 1. Purpose and scope

Define, before any implementation, the accept/reject behaviour the Pirbaba
borrow checker must exhibit, case by case, against known Rust behaviour, so
that:

1. Soundness is testable: every program that would be use-after-free,
   double-free, data race, dangling reference, or aliased `&mut` in safe code
   is in the **must-reject** set.
2. Usability is testable: idiomatic programs Rust accepts (NLL, reborrows,
   two-phase borrows, disjoint-field borrows, split borrows) are in the
   **must-accept** set, so a naive lexical-scope checker cannot pass by
   rejecting everything.
3. Known Rust false-rejects (sound programs Rust rejects, e.g. classic
   Polonius cases) are named explicitly, with a deliberate Pirbaba decision
   per case — parity or divergence — instead of being discovered by accident.
4. Diagnostics, trilingual parity, compile time, and zero-cost runtime are
   gated by the same matrix, not bolted on later.

Out of scope for this slice: concrete Pirbaba syntax (owned by the grammar
slices), type inference, trait solving, codegen, and the assembly bootstrap.
Where a case needs example code it is written in Rust, because Rust is the
reference oracle; the Pirbaba test file is the same program transliterated
once syntax is frozen (§4.3). Inventing Pirbaba syntax here would create a
second, conflicting spec.

## 2. Reference model (what is being tested)

The checker under test is assumed to implement, at minimum:

- **Places and loans.** A *place* is a variable, field path (`x.a.b`),
  dereference (`*p`), or index (`v[i]`). A *loan* is a borrow of a place with
  kind shared (`&`) or exclusive (`&mut`), issued at a program point, live
  while the resulting reference may still be used.
- **Alias–mutation rule.** While a loan is live: many shared loans XOR one
  exclusive loan on overlapping places. Mutation through the owner while any
  loan is live is rejected; reading the owner while an exclusive loan is live
  is rejected.
- **Non-lexical lifetimes (NLL).** Loan liveness is flow-sensitive (CFG
  dataflow over a MIR-like IR), ending at last use, not at end of block.
  A lexical-scope checker is a known-failing baseline (see B01–B04).
- **Moves and partial moves.** Non-`Copy` values move; moved-from places are
  unusable until reinitialised; moving one field does not move siblings;
  use after partial move of the whole value is rejected.
- **Reborrows and two-phase borrows.** `&mut *r` reborrows with a shorter
  lifetime; method-call autoref may reserve a `&mut` loan and activate it
  after argument evaluation (two-phase), as in Rust.
- **Lifetimes as regions.** Named lifetimes, elision, outlives bounds,
  variance (covariant / contravariant / invariant positions), higher-ranked
  bounds (`for<'a>`), and `'static` are checked as region constraints.
- **Interior mutability is typed, not magic.** `Cell`/`RefCell`-equivalents
  mutate through `&` only via `UnsafeCell`-equivalent primitives inside
  `unsafe`; the checker treats `&T` where `T` contains no unsafe-cell as
  immutable and aliasable, and `&mut T` as unique and non-aliased. These
  aliasing guarantees are what an optimiser may rely on, so violating them
  in safe code is a soundness bug, not a style issue.
- **`unsafe` boundary.** Raw pointers, FFI, and unchecked operations may
  break the rules inside an explicit `unsafe` block; safe code must never be
  able to manufacture a dangling/aliased reference by calling safe APIs.
  Every `unsafe` API in std therefore owes a safety contract (§8, group K).

## 3. Verdict taxonomy

| Verdict | Meaning | Gate |
|---|---|---|
| `ACCEPT` | Must compile (safe code, no `unsafe` needed) | False reject = usability failure |
| `REJECT` | Must fail with a borrow/move/lifetime diagnostic | False accept = **soundness failure** if the program is UB; otherwise correctness failure |
| `REJECT-DIAG` | Must fail, and the diagnostic must name the conflicting loan, both spans, and a fix hint | As `REJECT`, plus diagnostic quality (§9) |
| `ACCEPT-UNSAFE` | Compiles only inside explicit `unsafe`; same code in safe context is `REJECT` | False accept in safe context = soundness failure |
| `DECIDE` | Rust rejects a sound program, or behaviour is edition/version-sensitive; Pirbaba must record a ruling before implementation | No gate until ruled; ruling + rationale recorded in this file |

Priority: **P0** = soundness or core idiom, blocks any "memory-safe as Rust"
claim. **P1** = common idiom / diagnostic quality, blocks 1.0. **P2** =
advanced (HRTB, variance subtleties, Polonius), blocks "Rust parity" claim
but not a safe subset release, provided P2 rejects are conservative
(false-reject, never false-accept).

## 4. Test harness design (to be built; does not exist yet)

### 4.1 File format

One case per file under `tests/borrow/{accept,reject,soundness}/`, named by
matrix ID (e.g. `B03_nll_last_use.prr`). Header directives are comments in
all three languages' comment syntax once frozen; semantics:

```text
// case: B03            matrix ID, must exist in this document
// verdict: accept      accept | reject | accept-unsafe
// rust: accept         oracle verdict recorded at authoring time + rustc version
// error-class: E0502   expected diagnostic class for reject cases (Pirbaba code TBD)
// priority: P0
```

### 4.2 Runner requirements

1. Compile each case with the Pirbaba compiler; assert exit status matches
   `verdict`. For `reject`, additionally assert the diagnostic class and that
   primary + secondary spans point at the annotated lines (`//~ ERROR` style
   annotations, as in rustc UI tests).
2. **Differential oracle:** the Rust twin of each case (same program in Rust)
   is compiled with a pinned `rustc` version in CI. If rustc's verdict ever
   differs from the recorded `rust:` field, the case is flagged for review —
   never silently updated. This catches both Pirbaba drift and Rust evolution
   (e.g. Polonius stabilisation flipping a `DECIDE` case).
3. Accept cases must also **run** and produce the annotated output, so an
   accept-by-miscompilation (e.g. silently copying instead of borrowing)
   is caught.
4. Reject cases must fail in the borrow-check phase, not crash, hang, or
   fail earlier for an unrelated reason (a parse error on a reject case is a
   harness failure, not a pass).
5. Compile-time budget per case is recorded (§10.3); a case that passes but
   blows the budget is reported, not hidden.
6. Every case runs in English, Bangla, and Banglish source form (§9.2) with
   identical verdicts.

### 4.3 Syntax freeze dependency

Until the grammar slices freeze Pirbaba syntax, cases exist only as the Rust
sketches in §5–§8 plus this matrix. Transliteration is mechanical and must
not change any verdict; if transliteration forces a verdict change, that is a
spec bug to raise, not a test to edit quietly.

## 5. Matrix A — Shared/exclusive basics (P0)

| ID | Case (Rust sketch) | Rust | Pirbaba target | Why |
|---|---|---|---|---|
| A01 | `let r=&x; let s=&x; use(r,s)` | accept | ACCEPT | Many shared loans |
| A02 | `let r=&mut x; r.push(1)` | accept | ACCEPT | One exclusive loan |
| A03 | `let r=&x; let m=&mut x; use(r)` | reject E0502 | REJECT-DIAG | Shared live + exclusive issued |
| A04 | `let m=&mut x; let r=&x; use(m)` | reject E0502 | REJECT-DIAG | Exclusive live + shared issued |
| A05 | `let a=&mut x; let b=&mut x; use(a,b)` | reject E0499 | REJECT-DIAG | Two exclusive loans |
| A06 | `let r=&x; x=5; use(r)` | reject E0506 | REJECT-DIAG | Assign while shared loan live |
| A07 | `let m=&mut x; x=5; use(m)` | reject E0506 | REJECT-DIAG | Assign while exclusive loan live |
| A08 | `let r=&x; println!("{x}"); use(r)` | accept | ACCEPT | Read owner under shared loan |
| A09 | `let m=&mut x; println!("{x}"); use(m)` | reject E0503 | REJECT-DIAG | Read owner under exclusive loan |
| A10 | `let r=&x; drop(x); use(r)` (x non-Copy) | reject E0505 | REJECT-DIAG | Move while borrowed |
| A11 | `let r=&v[0]; v.push(1); use(r)` | reject E0502 | REJECT-DIAG | Iterator/buffer invalidation; push may realloc |
| A12 | `for e in &v { v.push(1); }` | reject E0502 | REJECT-DIAG | Mutate collection while iterating |
| A13 | `let r=&x; { let m=&mut x; use(m) } use(r)` — m after r's last use? No: r used after block | reject | REJECT | Loan live across block because r used later (NLL, not lexical) |
| A14 | Borrow of a temporary that dies: `let r=&String::new(); use(r)` | reject E0716 | REJECT-DIAG | Temporary lifetime; extension rules per §7 F09 |
| A15 | `let r=&mut x; *r=1; *r=2;` | accept | ACCEPT | Repeated use of same exclusive loan |
| A16 | Shadowing does not end a loan: `let r=&x; let x=5; use(r)` refers to old x | accept | ACCEPT | Shadow is a new place; test pins semantics |

## 6. Matrix B — NLL, control flow, loops (P0/P1)

A lexical-scope checker fails B01–B04; passing them proves flow-sensitive
liveness. A checker without proper CFG joins fails B05–B10 unsoundly.

| ID | Case | Rust | Pirbaba target | Why |
|---|---|---|---|---|
| B01 | `let r=&x; use(r); let m=&mut x; use(m)` | accept | ACCEPT (P0) | Shared loan ends at last use (NLL) |
| B02 | `let m=&mut x; use(m); let r=&x; use(r)` | accept | ACCEPT (P0) | Exclusive loan ends at last use |
| B03 | `let r=&x; if c { use(r) } let m=&mut x;` — r not used after branch | accept | ACCEPT (P0) | Liveness ends before join if no later use |
| B04 | Same but `use(r)` after the `if` | reject | REJECT (P0) | Loan live across join |
| B05 | Loan created in one branch, conflicting loan in the other, neither escapes | accept | ACCEPT (P1) | Loans on disjoint paths do not conflict |
| B06 | `let r; if c { r=&x } else { r=&y } use(r); x=5;` | reject | REJECT (P0) | Loan may be of x on some path; join merges origins |
| B07 | Loop: `while c { let r=&x; use(r); } let m=&mut x;` | accept | ACCEPT (P1) | Loan dies each iteration |
| B08 | Loop-carried: `let mut r=&x; loop { use(r); r=&y; x=5; }` | reject | REJECT (P0) | Back-edge makes loan live at assignment |
| B09 | `break`/`continue`/`return` carrying a loan out of a loop/branch | per path | ACCEPT/REJECT pair (P0) | Each exit edge checked; one test per exit kind |
| B10 | Early return while loan live, then owner mutated on fallthrough only | accept | ACCEPT (P1) | No path does both |
| B11 | Conditional last use in a closure called later: `let r=&x; let f=\|\| use(r); let m=&mut x; f();` | reject | REJECT (P0) | Closure capture keeps loan live until call |
| B12 | Match guard borrowing scrutinee while arm mutates it | reject | REJECT (P1) | Guard loan live into arm |
| B13 | `if let Some(r)=opt.as_ref() { … } else { opt=… }` | accept (Polonius-sensitive in general form, §8 J01) | ACCEPT for this shape (P1) | Else branch: loan not live |
| B14 | Unreachable code after `return`/`panic!` containing a conflict | accept | ACCEPT (P2) | Dead code still type-checked but loan conflicts on unreachable paths must not false-reject; pin exact Rust behaviour per case |

## 7. Matrix C–F — Moves, reborrows, disjointness, lifetimes

### C. Moves, Copy, partial moves, drop (P0)

| ID | Case | Rust | Pirbaba target |
|---|---|---|---|
| C01 | `let y=x; use(x)` (x non-Copy) | reject E0382 | REJECT-DIAG |
| C02 | Same with `Copy` type (int, `&T`) | accept | ACCEPT |
| C03 | `let y=x.clone(); use(x)` | accept | ACCEPT |
| C04 | Partial move: `let a=s.field; use(s.other)` | accept | ACCEPT |
| C05 | Partial move then `use(s)` whole | reject E0382 | REJECT |
| C06 | Partial move then reinitialise `s.field=…; use(s)` | accept | ACCEPT (P1) |
| C07 | Move out of borrowed content: `fn f(r:&mut String){ let s=*r; }` | reject E0507 | REJECT-DIAG |
| C08 | Move out of `&T` where `T: Copy`: `let n=*r;` | accept | ACCEPT |
| C09 | Use after move in one branch, use after join | reject | REJECT (maybe-moved at join) |
| C10 | Reinitialise after move on all paths, then use | accept | ACCEPT (P1) |
| C11 | Drop order: locals drop in reverse declaration order; a loan must not outlive the drop of its referent | accept/reject pair | ACCEPT + REJECT (P0) |
| C12 | `drop(x)` while `&x` live (A10 variant via explicit drop fn) | reject | REJECT |
| C13 | Self-referential struct built in safe code (field borrows sibling field) | reject | REJECT (P0); safe self-reference needs pinning/`unsafe` design, out of scope until ruled |
| C14 | Move into closure (`move` capture) then use original | reject | REJECT |
| C15 | Borrow capture in closure, mutate owner while closure live | reject | REJECT |

### D. Reborrows and two-phase borrows (P0/P1)

| ID | Case | Rust | Pirbaba target |
|---|---|---|---|
| D01 | `fn g(r:&mut T); let m=&mut x; g(m); use(m)` — implicit reborrow in call | accept | ACCEPT (P0) |
| D02 | `let m=&mut x; let n=&mut *m; use(n); use(m)` | accept | ACCEPT (P0) |
| D03 | `let m=&mut x; let n=&mut *m; use(m); use(n)` interleaved | reject | REJECT (P0) |
| D04 | `let m=&mut x; let s=&*m; use(s); use(m)` | accept | ACCEPT |
| D05 | Two-phase: `v.push(v.len())` | accept | ACCEPT (P0) |
| D06 | Two-phase: `v[i] += v[j]`-style index-assign with shared read in RHS | accept | ACCEPT (P1) |
| D07 | Beyond two-phase: `v.push({ v.clear(); 1 })` mutating in argument | reject | REJECT (P0) |
| D08 | Method chain autoref/autoderef reborrow (`m.method().other()`) | accept | ACCEPT (P1) |
| D09 | Reborrow through field: `let a=&mut s.f; let b=&mut *a;` then use `s.g` | accept | ACCEPT (P1) |
| D10 | Storing a reborrow beyond parent loan's life | reject | REJECT (P0) |

### E. Disjoint fields and split borrows (P1, some P0)

| ID | Case | Rust | Pirbaba target |
|---|---|---|---|
| E01 | `let a=&mut s.x; let b=&mut s.y; use(a,b)` disjoint fields | accept | ACCEPT (P0 — core idiom) |
| E02 | `let a=&mut s.x; let b=&mut s.x;` same field | reject | REJECT (P0) |
| E03 | `let a=&s.x; s.y=1; use(a)` | accept | ACCEPT |
| E04 | Disjointness through a method call on whole struct: `let a=&s.x; s.method_mut(); use(a)` | reject | REJECT (method borrows whole `self`; known Rust limitation, parity) |
| E05 | `let (l,r)=slice.split_at_mut(n);` both mutated | accept | ACCEPT (std API must enable it soundly) |
| E06 | Manual split via indexing: `let a=&mut v[0]; let b=&mut v[1];` | reject | REJECT (index places overlap conservatively; parity) |
| E07 | Borrow field, move sibling field | accept | ACCEPT |
| E08 | Borrow field, move whole struct | reject | REJECT (P0) |
| E09 | Nested: `&mut s.a.x` vs `&mut s.a.y` accept; vs `&mut s.a` reject | accept/reject | ACCEPT + REJECT pair |
| E10 | Tuple/struct destructuring with mixed borrow/move per field | accept | ACCEPT (P1) |

### F. Lifetimes, elision, variance, generics (P0/P1/P2)

| ID | Case | Rust | Pirbaba target |
|---|---|---|---|
| F01 | Return reference to local: `fn f()->&T { let x=…; &x }` | reject E0515/E0106 | REJECT-DIAG (P0, dangling) |
| F02 | Return one of two input refs with shared lifetime param | accept | ACCEPT |
| F03 | Return ref with lifetime not tied to any input | reject | REJECT (P0) |
| F04 | Elision: `fn f(&self)->&T` ties output to `&self` | accept | ACCEPT; elision rules specified identically or divergence ruled |
| F05 | Elision ambiguity: two input refs, one output, no annotation | reject E0106 | REJECT-DIAG |
| F06 | Struct holding reference without lifetime param | reject E0106 | REJECT |
| F07 | `struct S<'a>{ r:&'a T }` used beyond `'a` | reject | REJECT (P0) |
| F08 | Outlives bound violated: `'a: 'b` required, shorter supplied | reject | REJECT |
| F09 | Temporary lifetime extension: `let r=&[1,2,3]; use(r)` in let-binding | accept | ACCEPT (P1); non-extended positions reject (A14) |
| F10 | `'static` required, local reference supplied (e.g. spawn without scope) | reject | REJECT (P0) |
| F11 | Variance: `&'long T` usable where `&'short T` expected (covariant) | accept | ACCEPT (P1) |
| F12 | Invariance: `&mut &'long T` not usable as `&mut &'short T` (would allow dangling write) | reject | REJECT (P0 soundness) |
| F13 | `Cell<&'long T>` invariant in `T` — same attack via interior mutability | reject | REJECT (P0 soundness) |
| F14 | Contravariance in fn-pointer argument lifetimes | accept/reject pair | ACCEPT + REJECT (P2) |
| F15 | HRTB: `fn f<F: for<'a> Fn(&'a T)>(…)` called with short-lived refs | accept | ACCEPT (P2) |
| F16 | HRTB violation: closure only valid for one specific lifetime | reject | REJECT (P2) |
| F17 | Generic `T: 'a` bound missing where `T` may hold refs | reject | REJECT (P1) |
| F18 | Lifetime bound on trait object: `Box<dyn Trait + 'a>` outliving `'a` | reject | REJECT (P1) |
| F19 | Impl with lifetime param unused / unconstrained | reject E0207-class | REJECT (P2) |

## 8. Matrix G–K — Interior mutability, threads, divergence, soundness

### G. Interior mutability and raw pointers (P0)

| ID | Case | Rust | Pirbaba target |
|---|---|---|---|
| G01 | `cell.set(1)` through `&Cell<T>` while shared refs exist | accept | ACCEPT |
| G02 | `RefCell`: two `borrow_mut()` live at once | compiles, **panics at runtime** | ACCEPT + runtime-panic test (dynamic check, documented) |
| G03 | `RefCell`: `borrow()` live, then `borrow_mut()` | compiles, panics | ACCEPT + runtime-panic test |
| G04 | Mutating through `&T` where `T` has no unsafe-cell (via safe API) | impossible/reject | REJECT (P0); any std API enabling it is a soundness bug |
| G05 | Raw pointer deref in safe code | reject E0133 | REJECT; ACCEPT-UNSAFE inside `unsafe` |
| G06 | Creating `&mut` from raw pointer aliasing a live `&` | unsafe-only | ACCEPT-UNSAFE; UB is caller's contract violation, documented |
| G07 | `UnsafeCell`-equivalent access outside `unsafe` | reject | REJECT (P0) |
| G08 | Transmute-equivalent lifetime extension in safe code | no safe API | REJECT / no such API (P0) |

### H. Threads: Send/Sync (P0)

| ID | Case | Rust | Pirbaba target |
|---|---|---|---|
| H01 | Send `&T` to another thread where `T: Sync` | accept | ACCEPT |
| H02 | Send `&Cell<T>` across threads (`Cell` not `Sync`) | reject | REJECT (P0, data race) |
| H03 | Send `&mut T` across threads where `T: Send` | accept | ACCEPT |
| H04 | Move non-`Send` type (e.g. `Rc`-equivalent) to thread | reject | REJECT (P0) |
| H05 | Scoped thread borrowing stack data, scope ends before data dies | accept | ACCEPT (P1) |
| H06 | Unscoped spawn borrowing stack data | reject (F10) | REJECT (P0) |
| H07 | `Arc<Mutex<T>>` shared mutation | accept | ACCEPT |
| H08 | Auto-trait leakage: struct containing non-`Sync` field claimed `Sync` via safe code | reject | REJECT (P0); manual `unsafe impl` is ACCEPT-UNSAFE with contract |

### I. Escape and dangling (P0)

| ID | Case | Rust | Pirbaba target |
|---|---|---|---|
| I01 | Store reference in struct/global outliving referent | reject | REJECT |
| I02 | Return reference into a parameter that is moved/dropped by caller pattern | reject | REJECT |
| I03 | Reference to element, container cleared/resized, then use (A11 variants: `clear`, `truncate`, `sort` with `&mut` element held) | reject | REJECT |
| I04 | Borrow across `await`/yield point where owner may move (async, if/when in language) | reject-or-pin | DECIDE — depends on async design slice; until ruled, no async borrow claim |
| I05 | Reference captured by closure that escapes (`'static` closure capturing `&local`) | reject | REJECT |

### J. Known Rust false-rejects — explicit Pirbaba ruling required (DECIDE)

These are sound programs current stable Rust (NLL, pre-Polonius) rejects.
Pirbaba must choose per case; "whatever the implementation does" is not a
ruling. Default recommendation: **parity first** (reject), revisit only with
a measured compile-time cost (§10.3), because Polonius-style analysis is the
known compile-time risk.

| ID | Case | Rust (stable) | Options |
|---|---|---|---|
| J01 | Conditional borrow in branch, mutate in else: `if let Some(v)=map.get_mut(k){…} else { map.insert(k,…); }` (Polonius case #1) | reject | DECIDE: parity-reject (P1) vs accept via Polonius-style origins |
| J02 | Borrow in loop, mutate on path where borrow ended, loan origin flows around back-edge (Polonius loop cases) | reject | DECIDE as J01 |
| J03 | Disjointness through method calls / accessor methods (E04 general form) | reject | DECIDE: parity; view-types/field-splitting annotations are a language-design change, not a checker tweak |
| J04 | Split borrow of `Vec` by manual index arithmetic in safe code (E06) | reject | DECIDE: parity; std `split_at_mut`-style APIs are the sanctioned path |
| J05 | Self-referential structs in safe code (C13) | reject | DECIDE: parity; pinning design is separate slice |

If Pirbaba accepts any J-case Rust rejects, the differential harness (§4.2)
must record it as an intentional divergence with the ruling reference, and
the soundness argument for that case must be written down before the gate
counts as passed.

### K. Soundness adversarial set (P0, zero false-accepts tolerated)

Each case is a minimal program that is UB if accepted. Several are attacks
on std APIs / `unsafe` contracts rather than the checker core; they belong
in this matrix because "memory-safe as Rust" fails if any safe program
reaches UB, whatever component is at fault.

| ID | Attack | Must |
|---|---|---|
| K01 | Use-after-free via returned/captured dangling reference (F01/I05 variants, incl. through generics and trait objects) | REJECT |
| K02 | Double-free via `Copy` on owning type, or move-then-use through a second path (C01/C09 variants) | REJECT |
| K03 | Aliased `&mut` via reborrow interleaving (D03), two-phase overreach (D07), or disjoint-field overlap (E02/E09) | REJECT |
| K04 | Iterator invalidation via `push`/`clear`/`insert` during iteration or while element ref live (A11/A12/I03) | REJECT |
| K05 | Data race via `Cell`/`Rc` across threads (H02/H04), or `Sync` auto-impl hole (H08) | REJECT |
| K06 | Lifetime laundering via variance (F12/F13): write short-lived ref into long-lived slot through `&mut`/`Cell` | REJECT |
| K07 | Drop-order UAF: field/local dropped while a later-dropped value holds a reference to it (C11) | REJECT |
| K08 | Panic/unwind path: mutation during unwinding leaves a borrowed place inconsistent; destructor observes borrowed state. Test: `Drop` impl accessing a place under live loan during panic | REJECT or documented panic-safety contract per std type; never UB |
| K09 | `mem::forget`-equivalent leaking a guard (`RefCell` borrow, lock) — must be safe (leak ≠ UB) | ACCEPT, no UB; resource leak documented |
| K10 | Safe abstraction over `unsafe` with insufficient bounds (e.g. unchecked indexing wrapper, `split_at_mut` with overlapping halves from safe inputs) | REJECT at API design review; adversarial test per std unsafe-using API |
| K11 | FFI: passing `&T`/`&mut T` to foreign code that retains/mutates it beyond the call | ACCEPT-UNSAFE only; contract documented; safe wrapper must prevent retention |
| K12 | Integer/bounds interplay: index borrow `&v[i]` with `i` mutated between check and use (TOCTOU within one expression) | REJECT or evaluate-once semantics pinned by test |
| K13 | Recursive type / infinitely sized borrow chain causing checker non-termination | REJECT with diagnostic, within compile-time budget (§10.3) |
| K14 | Checker stack overflow on deeply nested places/expressions (adversarial source) | Graceful diagnostic, no crash (fuzz gate §10.2) |

## 9. Diagnostics and trilingual requirements

### 9.1 Diagnostic quality (REJECT-DIAG cases)

Every P0/P1 reject must produce: (a) primary span at the conflicting use,
(b) secondary span at loan creation, (c) note naming where the loan is last
used / why it is still live, (d) a concrete fix hint where one exists
(end borrow earlier, clone, split fields, use `split_at_mut`-equivalent).
Golden-file tests pin the full rendered diagnostic, as rustc UI tests do.
A correct verdict with a useless diagnostic counts as a P1 failure, not a pass.

### 9.2 Trilingual parity (charter law 1)

1. Each matrix case exists in English, Bangla-script, and Banglish source;
   verdict and error class must be identical across all three.
2. Each diagnostic renders fully in each language — no English fallback
   fragments, no subset. Golden files per language.
3. Keywords for borrow/move/`unsafe`/lifetime concepts are part of the 1:1:1
   table owned by the language slices; this matrix adds the requirement that
   no borrow concept exists in one language only.

## 10. Acceptance criteria

### 10.1 Correctness gates (all must hold before any safety claim)

| Gate | Criterion |
|---|---|
| P0 verdicts | 100% of P0 cases match target verdict; **zero false-accepts** in groups A–K P0 and all of K |
| P1 verdicts | 100% match, or each miss recorded as a known false-reject with issue reference (false-accepts never waivable) |
| P2 verdicts | Conservative behaviour only: false-reject acceptable if documented; false-accept is a P0 failure |
| DECIDE cases | Each J-case has a written ruling before the checker ships; unruled = not shipped |
| Differential oracle | Rust twins compiled against pinned rustc in CI; drift flagged, never auto-accepted (§4.2) |
| Accept-case execution | All ACCEPT cases run with expected output (§4.2.3) |
| Diagnostics | Golden files pass in all three languages for REJECT-DIAG cases |

### 10.2 Robustness gates

- Fuzzing: mutated/truncated accept+reject sources (and random programs from
  a grammar fuzzer once syntax freezes) must never crash or hang the checker;
  any crash is a P0 bug. Minimum campaign size and seed corpus to be set when
  the harness exists — not invented here.
- Adversarial size: deeply nested places, huge CFGs, and K13/K14 shapes
  terminate with a diagnostic inside the compile-time budget.
- No `unsafe` in the checker's own implementation may be reachable from
  untrusted source shape without a written safety argument (the checker is
  part of the trusted base).

### 10.3 C / Rust / Go criteria (measured, never asserted)

Per charter, comparisons are numbers from measurement on the same machine,
same programs, reported with method. Thresholds below are **proposed gates
to be ratified by the user**, not results.

| Axis | Reference | Method | Proposed gate |
|---|---|---|---|
| Runtime speed | C (`gcc -O2`) | Borrow-heavy benchmarks (iteration over collections, split borrows, reborrow chains) compiled in Pirbaba and equivalent C; geomean reported | Borrow checking is compile-time only: runtime geomean within noise of C equivalent (target ≤1.05×, ratify before claiming); any runtime check the checker forces (e.g. `RefCell`-style) must be opt-in and visible in source |
| Safety parity | Rust (pinned rustc) | This matrix + differential oracle (§4.2); count accept/reject agreement on P0/P1 | 100% P0 agreement, 100% P1 agreement or documented false-rejects; J-case divergences only by written ruling. Note C and Go are not safety references here: C accepts every K-case (UB), Go prevents them via GC — Pirbaba must prevent them statically with no GC |
| Compile speed | Go (`go build`), Rust (`rustc`) as upper bound | Wall-clock compile of the accept-case corpus + a borrow-heavy synthetic crate-equivalent, cold cache, same machine; borrow-check phase timed separately | Total compile within a ratified multiple of Go on equivalent-size programs, and borrow-check phase a bounded fraction of total (propose ≤25%, ratify); Polonius-style analysis (J01/J02) adopted only if it fits this budget on the corpus, since its known cost is the main risk |
| Diagnostic speed/quality | Rust | Golden-file comparison (§9.1); time-to-diagnostic on reject corpus | Quality per §9.1; reject path must not be pathologically slower than accept path (no exponential loan search on error) |
| Memory of compiler | Go / Rust | Peak RSS compiling the corpus | Reported alongside compile time; gate ratified with the compile-speed gate |

Explicit non-claims until measured: "as safe as Rust", "as fast as C",
"compiles as fast as Go" are charter goals. This document defines how each
would be proven for the borrow checker; it proves none of them.

### 10.4 Definition of done for this slice's implementation (future)

1. Harness (§4) exists; every matrix ID has a test file or a recorded ruling.
2. §10.1 gates green in CI on the exact commit claimed.
3. §10.3 numbers measured and reported with method, machine, and versions.
4. Trilingual golden diagnostics (§9.2) green.
5. Any verdict change vs this matrix lands as an edit to this file in the
   same commit, with rationale — matrix and implementation never drift silently.

## 11. Honest status

- Implemented: **nothing.** No checker, no harness, no test files, no
  measurements. This file is the complete deliverable of worker 40/100 v2.
- Syntax: not frozen; Rust sketches are the oracle, not Pirbaba source (§4.3).
- Open rulings: J01–J05 (Polonius / disjointness / self-reference),
  I04 (async borrows), §10.3 threshold ratification, error-code numbering.
- Next step after user review: freeze the minimal syntax needed to
  transliterate groups A–C, build the harness (§4), and implement the
  P0 subset (flow-sensitive loans + moves) before any P1/P2 surface.
