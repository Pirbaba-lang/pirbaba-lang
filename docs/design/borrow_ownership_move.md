# Pirbaba v2 — 31: Borrow, Ownership, Move & Copy Semantics

> **Worker:** 31/100, restart v2 slice  
> **Status:** DESIGN / SPEC ONLY — **UNIMPLEMENTED**  
> **Honesty note:** No compiler, parser, borrow checker, codegen, runtime, or test harness for this slice exists in `~/workspace/pirba` at time of writing. Nothing in this document is proven, passing, or wired. Every example is illustrative pseudocode in the intended surface syntax. Do not count this document as a working feature, a closed roadmap gate, or parity achieved. Implementation, tests, and measurement are future work gated by the acceptance criteria in §9.

---

## 1. Purpose and Scope

Define Rust-like ownership for Pirbaba so that memory safety is enforced at compile time without a garbage collector, reference counting by default, or manual `free`.

**In scope:**
- Single-owner values, move semantics, `Copy` vs non-`Copy` types
- Immutable borrow `&T`, mutable borrow `&mut T`, borrow rules and lifetimes (elision + explicit, minimal)
- Use-after-move, use-after-borrow-conflict, double-mutable-borrow, borrow-outlives-owner errors
- Trilingual diagnostics: English / Bangla script (বাংলা) / Roman Bangla (Banglish) — same meaning, same code, same spans
- Partial moves, re-initialisation, moves in branches/loops/closures, `Drop`
- Interaction with `String`/`Vec`-like heap types, structs, enums, tuples, arrays/slices

**Out of scope (separate slices, not claimed here):**
- Full lifetime inference à la Polonius, async borrow checking, `Pin`, interior mutability (`Cell`/`RefCell`/`Mutex`), `unsafe` raw pointers, FFI ownership, self-referential structs, trait-object lifetime bounds beyond §6.4, drop-check / variance / `#[may_dangle]`.

**Non-goals:** GC, implicit deep copy, implicit reference counting, C-style manual free, Go-style escape-to-heap invisibility. If a value moves, the source is dead — visibly.

---

## 2. Core Model (Rust-like)

### 2.1 Ownership rules

1. Every value has exactly **one owner** (a binding, field, or temporary) at a time.
2. When the owner goes out of scope, the value is **dropped** (destructor run, heap freed) exactly once.
3. Assigning / passing / returning a non-`Copy` value **moves** it: ownership transfers, source binding becomes *moved-out* (uninitialised).
4. A value may be **borrowed** any number of times immutably (`&T`) **xor** once mutably (`&mut T`), never both overlapping.
5. A borrow must not outlive its owner (lifetime rule).
6. No use of a moved-out, partially-moved-out (for the moved part), or dropped value.

### 2.2 Move vs Copy

| Type class | Behaviour on assign/pass/return | Examples (intended) |
|---|---|---|
| `Copy` | Bitwise copy, source stays usable. No heap, no `Drop`. | `i32 i64 u8 bool char f64`, tuples/arrays of `Copy`, `&T` (shared ref is `Copy`) |
| Non-`Copy` (move) | Ownership transfers, source invalidated. | `String`, `Vec<T>`, `Box<T>`, structs/enums containing non-`Copy`, `&mut T` (moves, not copies), file handles |
| `Clone` (explicit) | Deep/explicit duplication via `.clone()`, source stays usable. Never implicit. | `String.clone()`, `Vec.clone()` |

Rules:
- `Copy` is opt-in / derivable only if all fields are `Copy` and type has no `Drop`. Compiler rejects `Copy` + `Drop` together.
- `&mut T` is **not** `Copy`; it may be *reborrowed* (`&mut *r`) for a shorter lifetime, after which the original resumes.
- Moving out of a borrowed place (`*r` where `r: &T`, `T: !Copy`) is forbidden; `clone` or `mem::replace`-equivalent required.
- Move is a bitwise transfer + source invalidation; no destructor runs on the source. Optimiser may elide the copy (NRVO-like), semantics unchanged.

```pirbaba
// Copy: both usable
let a: i32 = 42;
let b: i32 = a;
print(a); print(b);          // OK

// Move: source dead
let s: String = String::from("hello");
let t: String = s;           // s moved into t
print(t);                    // OK
print(s);                    // ERROR E0301 use-after-move (see §7)

// Explicit clone
let u: String = t.clone();
print(t); print(u);          // OK
```

Trilingual surface parity note: keywords/identifiers for `let`, types etc. must have Bangla/Banglish aliases of equal power per the standing parity ruling; alias spellings are owned by the lexer/keyword slice, not invented here. This slice requires only that *diagnostics* (§7) are trilingual and that semantics are identical regardless of which surface language the source is written in.

### 2.3 Places, partial moves, re-initialisation

- A *place* is a binding, field (`p.x`), tuple element (`t.0`), deref (`*r`), or index with constant/known projection. Moves/borrows are tracked per-place (move-path tree).
- **Partial move:** moving `p.name` (non-`Copy`) invalidates `p.name` and whole `p`, but other fields (`p.age: i32`) remain usable. Using whole `p` afterwards is an error naming the moved field.
- **Re-initialisation:** assigning a fresh value to a moved-out binding/field makes it usable again: `let mut s = …; f(s); s = String::from("new"); print(s); // OK`
- Moving out of an array/vec by index is forbidden (would leave a hole); use `swap_remove`/`remove`/`clone` equivalents. Moving out of a fixed array element is allowed only if whole array is then treated partially-moved, or via destructuring.
- Destructuring moves each bound field: `let Point { x, y } = p;` moves `p` (if fields non-`Copy`) / copies if all `Copy`.

### 2.4 Control-flow joins

Move/borrow state is a dataflow property, joined at merges:

- Moved in **one** branch, used after join → error (possibly-moved), unless re-initialised on all paths.
- Moved in a loop body and used in a later iteration → error unless re-initialised each iteration before use.
- `if cond { f(s); } else { print(s); } print(s);` → error at final use.
- Early return / `break` / `continue` / `?`-equivalent edges carry move state; drop elaboration must drop exactly the initialised places on each edge (no double-drop, no leak-by-design).
- Unreachable code after move does not error for the move itself (dead code lint separate).

### 2.5 Drop

- `Drop` runs in reverse declaration order within a scope; fields in declaration order; temporaries at end of statement (with lifetime-extension for `let r = &temp` patterns to be specified by temporaries slice — not assumed here).
- A moved-out value is not dropped at source scope. A partially-moved struct drops only remaining initialised fields.
- Panic/unwind (if/when Pirbaba has it): drops run during unwinding; double-panic policy is out of scope. Until unwinding exists, `Drop` on normal exit only — state this limitation in user docs, do not imply Rust panic-safety.

---

## 3. Borrowing

### 3.1 Forms

```pirbaba
let s: String = String::from("hi");
let r: &String = &s;          // immutable borrow
print(r.len());               // auto-deref for method call
let r2: &String = &s;         // OK: many shared

let mut v: Vec<i32> = vec![1, 2];
let m: &mut Vec<i32> = &mut v; // exclusive
m.push(3);
// print(v.len());            // ERROR while m live
print(m.len());
 // m last use here; NLL ends borrow
print(v.len());               // OK after last use of m
```

- `&place`, `&mut place`; place must be initialised and (for `&mut`) mutably owned/accessible: `let` (immutable) binding cannot be `&mut`-borrowed nor mutated through a field.
- Method-call autoref/autoderef and field access through refs are syntactic sugar; borrow checking applies to the desugared form.
- Two-phase borrows (e.g. `v.push(v.len())`) — **deferred**: v2 spec reserves the concept, implementation may initially reject with a clear diagnostic suggesting a temporary. Do not claim support until tests in §8 pass.

### 3.2 Borrow rules (the checker invariant)

At any program point, for any place `P`:
- Either zero or more live `&P` (shared) and no live `&mut P`, no mutation of `P`;
- Or exactly one live `&mut P` and no other live borrow of `P` or overlapping sub-place, no direct use of `P`.
- Borrowing a field borrows that sub-place; disjoint fields may be borrowed simultaneously (`&mut p.x` and `&mut p.y` OK; `&mut p` and `&p.x` conflict).
- Borrow liveness is **non-lexical (NLL)**: a borrow ends at its last use, not end of scope. Lexical-only checking is a known-weaker fallback and, if shipped first, must be documented as such with the failing NLL examples listed — not silently presented as Rust-equivalent.

### 3.3 Reborrowing

`let m2: &mut T = &mut *m;` reborrows for a shorter region; `m` is frozen while `m2` live, usable after. Implicit reborrow on function call `f(m)` where `f(&mut T)` — spec decision required before implementation: Rust does this implicitly; Pirbaba v2 **proposes** the same, with explicit `&mut *m` always accepted. Mark as `DECISION-NEEDED` until ratified; tests must cover whichever is chosen and diagnostics must not depend on the choice.

---

## 4. Lifetimes (minimal, honest)

- Every reference has a lifetime (region) `'a`; elision: one input ref → output gets its lifetime; method `&self`/`&mut self` → output tied to `self`; otherwise explicit annotation required, error if ambiguous.
- Explicit: `fn longest<'a>(x: &'a str, y: &'a str) -> &'a str`
- Struct holding a reference must declare the lifetime: `struct Parser<'a> { src: &'a str }` — a struct with a reference and no lifetime is an error, never silently `'static`.
- `'static` only for truly program-lived data (string literals, leaked/statics per their slices).
- Returning a reference to a local is always an error (E0305), with suggestion to return owned value.
- Lifetime bounds on generics/traits (`T: 'a`) — minimal form in v2; full variance/subtyping (`&'long` coerces to `&'short`, `&mut` invariant in `T`) specified here, implementation may stage it: Stage A reject-unsound, Stage B accept-all-sound. Unsound acceptance is never acceptable staging.

```pirbaba
fn first_word(s: &str) -> &str { /* elided, tied to s */ }
let s: String = String::from("hello world");
let w: &str = first_word(&s);
// drop(s) / move(s) here would error while w live
print(w);
```

---

## 5. Functions, Closures, Methods

- By-value param = move in; `&T` param = shared borrow for call; `&mut T` = exclusive borrow for call; return by value = move out.
- Receiver `self` moves, `&self` shares, `&mut self` exclusive — same rules, no special exemption.
- Closures capture by borrow / mut-borrow / move inferred from use; `move`-closure keyword forces move capture. Captured moved value usable inside, dead outside. Borrowed capture conflicts checked like any borrow. Closure trait hierarchy (`Fn`/`FnMut`/`FnOnce` equivalents) is a separate slice; this slice requires only that capture mode is inferred soundly and diagnosed when a moved capture is reused.

---

## 6. Design / Implementation Plan (proposed, not built)

### 6.1 Pipeline placement
`parse → resolve → typecheck → MIR-like CFG lowering → move/borrow analysis (dataflow over places) → drop elaboration → codegen`. Borrow checking on a CFG IR (not AST) is required for correct joins/loops/NLL; AST-only checking is rejected as unsound/incomplete for §2.4.

### 6.2 Components
1. **Place/move-path tree** per function: bindings, fields, derefs; initialised/moved state bitsets.
2. **Dataflow analysis:** forward may-move / must-initialised; borrow issuance, liveness (backward), conflict check at each use/mutation/move.
3. **Region inference:** constraint graph `'a: 'b`, error on constraint cycle forcing borrow beyond owner death, with shortest explanation path for diagnostics.
4. **Drop elaboration:** drop flags only where state is path-dependent; static drop where provably initialised; no flag where provably moved.
5. **Diagnostics engine:** structured error {code, primary span, secondary spans (move site, borrow site, conflict site), suggestion} rendered in en/bn/banglish from one message catalogue — never three hand-diverged strings.

### 6.3 Soundness invariants (must hold even in Stage A)
No use-after-move, no use-after-free, no double-free, no aliased `&mut`, no data race via `&mut` aliasing in safe code, no returning dangling ref. Rejecting sound programs (false positives) is acceptable staging; accepting unsound programs is a release blocker.

### 6.4 Explicitly deferred
Polonius-grade precision, async generators, `unsafe` (separate slice with its own contract), interior mutability, `Pin`/self-referential, higher-ranked lifetimes beyond simple `for<'a>` if needed by closures. Each deferred item must produce a clear "not yet supported" diagnostic, never a crash or silent miscompile.

---

## 7. Diagnostics — Trilingual

One error code, one meaning, three renderings. Locale chosen by CLI flag / env / config (precedence owned by config slice); default must be documented, and `--lang en|bn|banglish` (proposed) must switch *all* of: headline, labels, notes, suggestions. Code identifiers, type names, and source snippets are never translated. Bangla script and Banglish must be full translations, not transliterated fragments — parity ruling applies.

| Code | English (headline) | বাংলা (headline) | Banglish (headline) |
|---|---|---|---|
| E0301 | use of moved value: `{name}` | সরানো (moved) মান ব্যবহার করা হয়েছে: `{name}` | sorano (moved) man byabohar kora hoyeche: `{name}` |
| E0302 | cannot borrow `{name}` as mutable because it is also borrowed as immutable | `{name}`-কে mutable হিসেবে ধার নেওয়া যাবে না, কারণ এটি immutable হিসেবেও ধার নেওয়া আছে | `{name}`-ke mutable hishebe dhar neoa jabe na, karon eti immutable hishebeo dhar neoa ache |
| E0303 | cannot borrow `{name}` as mutable more than once at a time | `{name}`-কে একই সময়ে একবারের বেশি mutable হিসেবে ধার নেওয়া যাবে না | `{name}`-ke eki shomoye ekbarer beshi mutable hishebe dhar neoa jabe na |
| E0304 | cannot use `{name}` because it was mutably borrowed | `{name}` ব্যবহার করা যাবে না, কারণ এটি mutable হিসেবে ধার নেওয়া হয়েছে | `{name}` byabohar kora jabe na, karon eti mutable hishebe dhar neoa hoyeche |
| E0305 | borrowed value does not live long enough / returns reference to local | ধার নেওয়া মান যথেষ্ট সময় বেঁচে থাকে না / local-এর reference ফেরত দেওয়া হচ্ছে | dhar neoa man jotheshto shomoy benche thake na / local-er reference ferot deoa hocche |
| E0306 | cannot move out of borrowed content | ধার নেওয়া বিষয়বস্তু থেকে move করা যাবে না | dhar neoa bishoybostu theke move kora jabe na |
| E0307 | cannot assign to / borrow as mutable: `{name}` is not declared mutable | `{name}` mutable হিসেবে ঘোষণা করা হয়নি, তাই mutable ধার/assignment যাবে না | `{name}` mutable hishebe ghoshona kora hoyni, tai mutable dhar/assignment jabe na |
| E0308 | use of partially moved value: `{name}` (field `{field}` moved) | আংশিকভাবে সরানো মান ব্যবহার: `{name}` (`{field}` field সরানো হয়েছে) | angshikbhabe sorano man byabohar: `{name}` (`{field}` field sorano hoyeche) |

> Translation quality note: the Bangla/Banglish strings above are **draft catalogue entries** for spec purposes. They require review by a fluent speaker (the user) before being presented as final — simple enough for a 10-year-old learner, per the learning-section ruling, without losing technical precision. Do not ship them unreviewed as "parity achieved".

### 7.1 Worked example — E0301 in all three locales

Source:
```pirbaba
let s: String = String::from("hello");
let t: String = s;
print(s);
```

**en**
```
error[E0301]: use of moved value: `s`
 --> main.prr:3:7
  |
2 | let t: String = s;
  |                 - value moved here
3 | print(s);
  |       ^ value used here after move
  = note: `String` does not implement `Copy`, so assignment moves it
  = help: clone it before moving (`s.clone()`), borrow it (`&s`),
          or use `t` instead
```

**bn**
```
error[E0301]: সরানো (moved) মান ব্যবহার করা হয়েছে: `s`
 --> main.prr:3:7
  |
2 | let t: String = s;
  |                 - মানটি এখানে সরানো হয়েছে
3 | print(s);
  |       ^ সরানোর পরে এখানে ব্যবহার করা হয়েছে
  = note: `String`-এর `Copy` নেই, তাই assignment-এ এটি move হয়
  = help: move-এর আগে clone করুন (`s.clone()`), ধার নিন (`&s`),
          অথবা `t` ব্যবহার করুন
```

**banglish**
```
error[E0301]: sorano (moved) man byabohar kora hoyeche: `s`
 --> main.prr:3:7
  |
2 | let t: String = s;
  |                 - manti ekhane sorano hoyeche
3 | print(s);
  |       ^ soranor pore ekhane byabohar kora hoyeche
  = note: `String`-er `Copy` nei, tai assignment-e eti move hoy
  = help: move-er age clone korun (`s.clone()`), dhar nin (`&s`),
          othoba `t` byabohar korun
```

Every diagnostic must carry: code, primary span, move/borrow origin span, plain-language why, and at least one concrete fix suggestion where one exists. A bare "borrow checker error" with no spans/suggestion fails acceptance.

---

## 8. Test Plan (to be written with implementation; none exist yet)

Harness requirement: compile-pass / compile-fail suites where fail cases assert **error code + primary span + locale rendering** (snapshot per locale), not just non-zero exit. No test may be weakened/skipped to go green.

**Move/Copy (pass):** Copy scalars reused; `&T` copied; clone then reuse; re-initialise after move; partial move + use other field; destructure Copy struct; move into fn, use return value; disjoint field `&mut` borrows; NLL: borrow ends at last use, owner mutated after; reborrow then resume original; elided lifetimes; `longest<'a>` correct use.
**Move/Copy (fail):** E0301 basic, in branch-join, in loop second iteration, after move into closure, after partial move whole-value use (E0308), move out of `&T` (E0306), move out of `Vec` index, use after move into `Vec::push`.
**Borrow (fail):** E0302 shared+mut overlap, E0303 double `&mut`, E0304 use owner while `&mut` live, mutate through `&T`, `&mut` of immutable binding (E0307), borrow outlives owner / return local ref (E0305), store `&local` in outer struct, iterator invalidation pattern (`for x in &v { v.push(…) }`).
**Drop:** order of drops (observable via test `Drop` impl logging), moved value not double-dropped, partial-move drops remaining fields only, drop on early return / break edges.
**Trilingual:** every E03xx rendered in en/bn/banglish from same structured error; snapshot diff proves only language changed (same code/spans/suggestion target); missing translation = build failure of catalogue, never English fallback silently.
**Soundness fuzz/property (later stage):** generated programs checked for double-free/use-after-free under ASan/valgrind-equivalent on the target; borrow checker must never crash (panic) on malformed input — diagnostic or internal-error with bug-report text.

---

## 9. Acceptance Criteria

This slice is **done** only when all hold, verified by the project's then-current proof gate (local build/test for Pirbaba per standing ruling — no CI claim, no invented green):

1. All §8 pass/fail cases implemented as automated tests and passing; fail cases assert code+span in all three locales.
2. No known unsound acceptance: §6.3 invariants hold; any discovered unsoundness is a blocker, documented until fixed.
3. NLL behaviour either implemented (tests prove §3.2) or explicitly documented as lexical-only with the rejected-sound examples listed in user docs.
4. Diagnostics catalogue complete for E0301–E0308 in en/bn/banglish, user-reviewed translations, no silent fallback.
5. Learning section (Bangla, simple, SVG-only, no emoji per standing rules) explains move vs copy vs borrow with the E0301 example, updated in the same commit as implementation.
6. Deferred items (§6.4, two-phase borrows) emit "not yet supported" diagnostics, tested.
7. Spec-vs-implementation divergences found during implementation are folded back into this document in the same change — spec must not drift into fiction.

Until then: **status = UNIMPLEMENTED DESIGN**. Line/module/test counts, if any appear, are not progress toward this gate unless the tests above pass.

---

## 10. Comparison Criteria — C / Rust / Go

Judge Pirbaba's eventual implementation against these, honestly, on the same example programs (use-after-move, iterator invalidation, dangling return, double-free attempt, aliased mutation):

| Criterion | C | Rust | Go | Pirbaba v2 target |
|---|---|---|---|---|
| Use-after-move/free | Compiles; UB at runtime, maybe ASan catches | Compile error E0382-class with spans | No move; GC keeps alive, aliasing bugs instead | Compile error E0301, trilingual, spans+suggestion — Rust-class |
| Double-free / leak | Manual; both common | Prevented by ownership+Drop | GC prevents; leaks via retained refs possible | Prevented by ownership+Drop; no GC |
| Aliased mutation / data race (safe code) | Unchecked | `&mut` exclusivity + Send/Sync (Sync out of scope here) | Race detector at runtime, not compile time | `&mut` exclusivity at compile time; thread-safety traits separate slice, not claimed |
| Dangling reference return | Compiles, UB | Compile error (lifetime) | Escapes to heap, safe but hidden alloc | Compile error E0305; explicit owned return |
| Runtime cost | Zero, unsafe | Zero-cost moves/borrows; drop flags only where needed | GC pauses, heap escape, write barriers | Zero-cost target; measure drop-flag/alloc overhead vs Rust on bench suite before claiming parity |
| Ergonomics / false positives | No checker, all burden on programmer | NLL+Polonius, still rejects some sound programs | Easiest; invisible copies/escapes | Aim Rust-class; Stage A may reject more — must document each class, never claim Rust parity until §8 + comparison examples match Rust accept/reject |
| Diagnostic quality | n/a (no checker) | Best-in-class spans/suggestions, English only | n/a for ownership | Rust-class spans/suggestions **plus** bn/banglish — the differentiator; unproven until catalogue reviewed + snapshot-tested |
| Escape hatches | Everything is unsafe | `unsafe` scoped, auditable | `unsafe` package, GC still present | `unsafe` separate slice; safe code must need none for §8 pass cases |

**Scoring rule:** Pirbaba scores a row only with a runnable example + test demonstrating it. "Designed to" scores zero. Where Rust accepts and Pirbaba rejects, list it as a gap; where C/Go accept unsound/aliasing code Pirbaba rejects, that is the intended win, shown by the E03xx diagnostic.

---

## 11. Open Decisions

1. Implicit reborrow on call (§3.3) — propose yes, needs ratification.
2. Two-phase borrows — defer with diagnostic, or implement in Stage A?
3. `move` closure keyword spelling + Bangla/Banglish aliases (keyword slice owns spelling).
4. Panic/unwind existence — affects Drop guarantees (§2.5); until decided, promise normal-exit drop only.
5. Default diagnostic locale and config precedence (config slice).
6. Whether `Copy` is derive-only or also auto for plain-old-data structs — propose derive/explicit only, to keep moves visible.

*End of slice 31. Design only — unimplemented, unverified, no gate closed.*
