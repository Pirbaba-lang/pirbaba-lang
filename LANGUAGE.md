# Pirbaba language specification (freeze draft)

Status: **DRAFT for freeze** (step27, audited step33, 2026-12-18). This
document describes the language as implemented by both compilers
(stage0 assembly seed and stage1 self-hosted) at v0.5.0 (steps through
32), verified by `tests/run.sh`, the fuzz gate (`tests/fuzz.sh`) and
the conformance gate (`tests/conformance.sh`). 1.0 gate ledger:
`GATE_1_0.md` (verdict NOT_READY until owner ratification). It becomes normative
when the project owner ratifies it; until then, where this document and
the test suite disagree, the test suite is the evidence and this
document is the bug. Stability rules for changing it: `STABILITY.md`.

Design charter (non-negotiable): English = Bangla script = Banglish
**1:1:1** for every keyword, type, builtin, diagnostic and CLI command;
fast as C (measured, `BENCH.md`); memory-safe as Rust (ownership/borrow,
no null, bounds-checked, explicit `unsafe`); compile time fast as Go
(measured); assembly-written bootstrap seed, self-hosting endgame.

## 1. Source text

- Files use extension `.prr`, UTF-8. Identifiers may be ASCII or Bangla
  (any codepoint >= 128 is an identifier character; `A-Za-z0-9_` ASCII).
- Integer literals are decimal digits, ASCII (`42`), Bangla (`৪২`), or
  mixed (`4২`). Range: `0 ..= 9223372036854775807` (i64 max). A literal
  outside the range is a compile error in all three languages
  (step27). Write i64 min as `0 - 9223372036854775807 - 1`.
- String literals `"..."` with escapes `\n \t \0 \\ \"`; type `&str`
  (fat pointer ptr+len, byte length via `.len()`).
- Comments: `//` line and `/* ... */` block.
- Every keyword has three spellings, freely mixable in one file:

| English | Banglish | Bangla | | English | Banglish | Bangla |
|---|---|---|---|---|---|---|
| fn | kaj | কাজ | | struct | kathamo | কাঠামো |
| let | dhoro | ধরো | | enum | talika | তালিকা |
| return | ferot | ফেরত | | match | milao | মেলাও |
| if | jodi | যদি | | trait | gun | গুণ |
| else | nahole | নাহলে | | impl | bastobayon | বাস্তবায়ন |
| while | jotokkhon | যতক্ষণ | | for | jonno | জন্য |
| true | sotto | সত্য | | self | ami | আমি |
| false | mittha | মিথ্যা | | Self | nije | নিজে |
| mut | bodlano | বদলানো | | unsafe | onirapod | অনিরাপদ |
| main | mul | মূল | | defer | sheshe_koro | শেষে_করো |
| i64 | songkhya | সংখ্যা | | mod | module | মডিউল |
| f64 | doshomik64 | দশমিক৬৪ | | | | |
| bool | bul | বুল | | use | byabohar | ব্যবহার |
| priv | gopon | গোপন | | type | prokar | প্রকার |
| const | sthir | স্থির | | | | |
| str | lekha | লেখা | | inline | shorashori | সরাসরি |
| Option | bikolpo | বিকল্প | | dyn | choloman | চলমান |
| Some | kichu | কিছু | | decl | ghoshona | ঘোষণা |
| None | nei | নেই | | len | doirgho | দৈর্ঘ্য |
| Result | folafol | ফলাফল | | break | thamo | থামো |
| Ok | thik | ঠিক | | async | ekshathe | একসাথে |
| Err | bhul | ভুল | | await | opekkha | অপেক্ষা |
| Future | Bhabishyat | ভবিষ্যৎ | | Task | KajDol | কাজদল |
| block_on | chaliye_dao | চালিয়ে_দাও | | spawn_task | dol_chalu | দল_চালু |
| ready_task | prostut | প্রস্তুত | | sleep_task | ghumo | ঘুমো |
| yield_task | chharo | ছাড়ো | | continue | choluk | চলুক |

## 2. Types

- `i64`, `bool`, `f64`/`doshomik64`/`দশমিক৬৪` (distinct; no implicit
  conversion), `&str`. `f64` is IEEE-754 binary64 (step38): literals
  `digits.digits[exp]` / `digits exp` (ASCII/Bangla/mixed digits,
  compile-time bits, not correctly rounded beyond ~19 significant
  digits), `+ - * /` and unary `-` via SSE, never traps
  (`1.0/0.0 = +inf`, `0.0/0.0 = NaN`), NaN-unordered comparisons,
  `-0.0 == 0.0`, no `%`, no mixed i64/f64 arithmetic, no f64
  condition. `cast::<T>` converts i64/bool/f64 all directions
  (f64->i64 saturates, NaN->0; f64->bool is `!= 0`, NaN true);
  `f64_bits`/`doshomik64_bit`/`দশমিক৬৪_বিট` and
  `bits_f64`/`bit_doshomik64`/`বিট_দশমিক৬৪` are identity bitcasts.
  Locals/params are xmm8-xmm15 resident (up to 8 live; borrowed
  or method-receiver f64 vars and further live f64 vars use a
  stack slot), expressions are destination-directed and float
  compares fuse into NaN-exact branches; the internal ABI still
  passes f64 bits in GPRs, so f64 works as
  struct field, enum/Option/Result payload, generic argument,
  closure capture/param/return, async param/return and
  `&f64`/`&mut f64`. Deferred: `[f64; N]` arrays, `Map<f64, V>`
  keys, match on f64, f32, target-subset float (rejected).
  Std: `print_f64`/`println_f64` (fixed 6 decimals, scientific
  outside 0.0001..1e12, NaN/inf; not shortest round-trip) and
  `parse_f64 -> Option<f64>`, trilingual mirrors in `std/io`.
- Raw pointers `*mut T` / `*const T` (step41; `*bodlano T` /
  `*sthir T`, `*বদলানো T` / `*স্থির T`; bare `*T` is an error).
  Pointee: i64/bool/f64/struct/enum/Option/Result/type-param/
  projection/raw pointer (nested `*mut *mut i64` works; no
  array/`&str`/reference/dyn/fn/Future/Task/Self pointee).
  Raw pointers are Copy, one word, no borrow/move/dangling
  tracking, and may be stored in struct fields, enum/Option/
  Result payloads and generic arguments, passed and returned
  (including `fn f<T>(p: *mut T) -> *mut T`, turbofish or
  inference), and compared (`== != < <= > >=`, same type,
  unsigned) in safe code. `*mut T` coerces to `*const T`.
  Dereference read/write (`*p`, `*p = v`, `p.field`,
  `p.field = v`), pointer arithmetic (`p + n`, `p - n` scaled
  by pointee size, overflow traps; `p - q` is the element
  difference) and every cast involving a raw pointer
  (`cast::<*mut T>(addr)`, `cast::<i64>(p)`, ptr-to-ptr,
  `&T`→`*const T`, `&mut T`→`*mut T`/`*const T` with matching
  pointee) require an unsafe context; write through `*const`
  is a compile error. Null is `cast::<*mut T>(0)` in unsafe.
  Limits: deref is `*ident` only (`*(p + 1)` needs a temp),
  no method call or `&p` borrow on a raw pointer, no
  `impl Trait for *mut T`, mixed `*const`/`*mut` compare or
  subtract rejects, bool pointee is a full word, and
  `cast::<*mut T>(&mut x)` does not release `x`'s borrow flag
  (plain reads of `x` stay legal; reborrow conflicts).
  Null/dangling dereference segfaults (no check, Rust parity).
- References `&T`, `&mut T` (T = i64, bool, struct; `&str`
  param/return). `&bool`/`&mut bool` (step33) borrow locals and
  bool struct fields, deref to bool, assign through `&mut bool`
  only, and follow the same shared-XOR-mut/NLL/move rules. Reference returns with basic lifetime elision:
  one reference parameter tied to the reference return
  (`fn get(r: &i64) -> &i64`, explicit `<'a>` also accepted);
  returning a borrow of a local is a compile error.
- Arrays `[i64; N]`, `1 <= N <= 64`, bounds-checked: constant
  out-of-bounds is a compile error, runtime out-of-bounds traps
  (exit 101). Array literals `[a, b, c]` and repeat `[0; N]`.
- Structs: named fields of i64/bool/composite type, literals
  `P { x: 42 }` (missing/duplicate/unknown field = compile error),
  field access/assignment, nested composites (`o.inner.x`).
  A field marked `priv`/`gopon`/`গোপন` may be accessed (literal,
  read, write, borrow) only from the file that defines the struct;
  other files get a trilingual compile error. Inline/generic/
  closure/trait-default bodies keep their defining file's origin,
  so std inline accessors work from user code. File granularity,
  not module-tree privacy; no friend/`pub(crate)` form yet.
  Struct return by value (any size, sret pointer in `%r10`, unified
  both compilers; `main` may not return a struct; fallthrough
  zero-fills; internal ABI, not C ABI); composite parameters are
  `&Struct`/`&mut Struct` (no struct by-value parameters yet).
- Enums: variants with optional single payload; `match` is exhaustive
  (duplicate/unknown/wrong variant = compile error), wildcard `_`.
- `Option<T>` / `Result<T, E>` built in, `?` early-return with
  return-type checking.
- Generics: `fn id<T>(x: T) -> T`, generic struct/enum
  (`Pair<T, U>`, `Maybe<T>`), monomorphized; inference from arguments
  and struct literals, turbofish `id::<i64>(42)` in all spellings.
  Generic parameter in practice i64/bool or composite via reference.
- Traits: `trait` with required + default methods, `impl Trait for T`
  and inherent `impl T`, `&self`/`&mut self`/by-value `self`
  (primitive), associated functions `Type::assoc()`, generic bounds
  `fn f<T: Shape>(s: &T)` (up to 2 bounds). Conformance is checked:
  missing/extra/duplicate method, signature mismatch, duplicate impl,
  unknown trait/method, unsatisfied bound are compile errors.
  Step39 adds, in both compilers 1:1:1: generic methods
  (`fn pick<T>(&self, x: T) -> T`, bounds on method params,
  required + default, inference and turbofish `s.pick::<bool>(true)`,
  monomorphized); associated types (`type`/`prokar`/`প্রকার`:
  trait `type Item;`, impl `type Item = i64;`, `Self::Item` in
  signatures, concrete projection `Square::Item`, generic
  projection `S::Item`, bound equality `S: Shape<Item = i64>`;
  missing/extra/mismatched assoc type, unknown projection and
  binding mismatch are compile errors); supertraits
  (`trait Shape: Named`, multiple with `+`; subtrait impl requires
  the supertrait impl, supertrait methods resolve on subtrait
  receivers and through `T: Shape` bounds and `&dyn` vtables);
  enum impls (inherent + trait, `&self`/`&mut self` with
  `match self`, associated functions returning the enum) and
  generic impls (`impl<T> Maybe<T>`, `impl<T> Named for Maybe<T>`,
  `impl<T> Pair<T>`). Limits: no by-value `self` for struct/enum,
  no GATs, impl+method generic params <= 2 combined, <= 4
  supertraits and <= 4 associated types per trait, supertrait must
  be declared before the subtrait, receiver must be a bare
  variable.
- `&dyn Trait` / `&mut dyn Trait`: fat pointer (data + vtable),
  coercion from `&T`/`&mut T` at let/assignment/argument/return with
  conformance check. Object-safety rules enforced (no associated or
  by-value-`self` methods, and no generic methods or associated
  types in the trait or any supertrait, through dyn). No bare `dyn`, no dyn fields/
  payloads/`Option<dyn>`/generic argument yet.
- Function values `fn(P..) -> R` (0-3 scalar params, scalar
  return), closure literals `|x: i64| -> i64 { ... }` capturing
  enclosing i64/bool locals by copy (snapshot, heap env), named
  functions as values. `Future<T>` / `Task<T>` (T scalar) from
  `async fn` (§8a). Fn/Future/Task are non-Copy fat values;
  no payloads/fields/generic arguments/references to them yet.

## 3. Expressions and statements

- Arithmetic `+ - * / %`, comparisons `== != < <= > >=`, logic
  `&& || !`, bitwise/shift in the target subset, unary `- ! * & &mut`,
  compound assignment `+= -= *= /= %=`, calls (<= 6 argument words on
  x86-64; `&str` takes 2), recursion, method calls on simple-variable
  receivers, field/index access, `?`, cast builtin `cast::<T>(x)`
  (i64<->bool), `type_words::<T>()`.
- Statements: `let [mut] x: T = expr;`, assignment, `if/else`,
  `while`, `break`/`continue` (all spellings; innermost loop;
  outside a loop is a compile error), `return expr;`, `match`,
  `defer call;`
  (block-scope LIFO, runs on fallthrough, `return`, `?`, `break`
  and `continue` paths;
  not on trap — no unwinding), expression statements, `unsafe { }`.
- Define-before-use for functions/types/traits/impls, except `decl`
  forward declarations. Shadowing is allowed, newest binding wins.
- `main`/`mul`/`মূল` returns i64; its value is the process exit code
  (x86-64/ARM64) or the exported `main` result (Wasm).

## 4. Safety model (safe code)

Checked in **both** compilers, diagnostics trilingual with
`error at line:col` + `EN:`/`BN:`/`Banglish:` lines:

- Type checking: let/return/argument/condition/arithmetic/field/
  variant/payload/generic instantiation.
- `mut` enforcement: assignment to immutable binding/field, `&mut`
  of immutable, `&mut self` method on immutable receiver are errors.
- Borrow checking: shared XOR mutable; call-argument borrows release
  after the call; last-use (NLL-style) release — mutation after the
  borrow's last use compiles, live-borrow conflicts reject. Since
  step37 borrow/move state is CFG-joined in both compilers:
  `if`/`else` and `match` arms snapshot/restore/join (moved/mut/
  field-mask OR, shared max, holder targets union up to 4);
  `while` joins entry/body/`break` states and rejects a loop-carried
  move that is not revived by body/`continue` end. Block-scoped
  holders release at block exit. A borrow of a block-local assigned
  to an outer holder is a compile error (scope-depth check, field
  and call-return borrows included). Earlier bare holder call
  arguments are pinned: a later `&mut` argument cannot release them.
- Move semantics: struct/enum/Option/Result/`&mut` are non-Copy
  (bare-variable let/assign/return, match scrutinee, struct-literal
  field init and constructor payload move since step36);
  use-after-move is an error, reassignment revives. i64/bool/`&T`/
  `&str` are Copy. Partial moves (step37): moving a non-Copy field
  out (`let g = w.inner;`, assign/return/struct-literal/ctor/match
  scrutinee positions) marks that top-level field moved — reusing
  it or the whole owner is an error, other fields stay usable,
  field assignment revives it; droppable-field partial move stays
  rejected. Call arguments: bare (or parenthesised) Future/fn/Task
  arguments move; a bare `&mut` holder passed to a `&mut`-returning
  function transfers (holder moved, result borrows the same target),
  to other functions it is a reborrow and stays usable after.
- Drop (step36): compiler-known trait `Drop`/`FeleDao`/`ফেলেদাও`,
  method `drop`/`fele_dao`/`ফেলে_দাও`, signature exactly
  `fn drop(&mut self) -> i64`, safe only, no trait declaration
  (redeclaring is an error). `impl Drop for T` for a struct
  (concrete, generic instantiation, or generic template name with
  no args = all instantiations share one drop fn; std Vec/Map use
  the template form). Droppable struct locals (own Drop impl or any
  transitively droppable field) drop at scope exit — fallthrough,
  `return`, `?`, `break`, `continue` — LIFO interleaved with
  `defer` by registration order; own drop first, then fields in
  declaration order. Overwrite assignment drops the old value
  (whole variable and droppable field). Moved-from locals do not
  drop; match payload bindings drop at arm end. Explicit
  `x.drop()` is a compile error; `forget(x)`/`bhule_jao(x)`/
  `ভুলে_যাও(x)` suppresses drop (leak on purpose, use-after-forget
  is use-after-move). Partial move out of a droppable field
  (`let g = w.inner;`) is rejected. Limits: no drop for
  temporaries, array/enum/Option/Result locals containing
  droppable values (match binding still drops), closure captures,
  Future/Task; conditional move drops exactly once via a runtime
  drop flag (step44, SOUNDNESS.md §3; parameters/temporaries keep
  compile-time moved behaviour and can still leak); trap/panic
  does not unwind drops; Vec/Map drop frees the buffer, elements
  are not dropped; Thread drop detaches, Channel drop closes but
  does not free the buffer.
- Lifetimes, variance, auto traits, Pin, drop check (step46):
  references may be stored in struct fields, enum/Option/Result
  payloads and generic arguments (`struct Ref<'a> { r: &'a i64 }`,
  `enum E<'a>`, `struct W<'a, T>`; use `Ref<'a>`, elided `Ref`, or
  `W<i64>`). Functions take up to two lifetimes with inline bounds
  (`fn pick<'a: 'b, 'b>(...)`) or a trailing where clause
  (`where 'a: 'b, T: Send`, যেখানে/jekhane); mixed
  `fn f<'a, T>` / `fn f<T, 'a>` and `&'a self` / `&'a mut self`
  receivers work. Elision: a `&self`/`&mut self` receiver plus other
  reference parameters and an elided reference return ties the
  return to `self`; otherwise an elided return needs exactly one
  reference parameter. Outlives bounds are solved transitively
  (origin subset/outlives, Polonius-style but not machine-checked
  and not full Polonius): the actual returned origin must outlive
  the declared return lifetime. Variance is checked on let/assign
  of a bare holder into a lifetime-annotated destination:
  `&T`/`PhantomData<T>` covariant, `&mut T`/`Cell<T>` invariant,
  `PhantomFn<T>` contravariant, composed through generic fields.
  `Send`/`Sync`/`Unpin` (পাঠানো/মিলিয়ে/পিন_খোলা,
  pathano/miliye/pin_khola) are compiler-derived auto traits
  (redeclaring them is an error), usable as generic bounds
  `T: Send` etc., derived recursively from fields: raw pointers
  are neither Send nor Sync, `Cell<T>` is Send but never Sync,
  `&T` is Send/Sync iff `T: Sync`, `&mut T` iff `T: Send`,
  Atomic/Mutex/Channel are Send+Sync. `std/safety.prr` adds
  `Pin<P>`/`pin`/`পিন`, `PhantomData`/`chhaya_data`/`ছায়াডেটা`,
  `PhantomFn`/`chhaya_kaj`/`ছায়াকাজ`,
  `PhantomPinned`/`chhaya_pin`/`ছায়াপিন` (makes its owner
  !Unpin) and `Cell<T>`/`ghor`/`ঘর` (one-word T), all 1:1:1.
  Moving out of a Pin (`*pin_var`) is an error; `pin_get_mut`
  (পিন_বদলানো/pin_bodlano, explicit turbofish) requires
  `T: Unpin`; `Pin<Box>` pins the i64 Box (no `Pin<Box<T>>` for
  arbitrary T yet). Drop check: storing a borrow of a deeper-scope
  local into an outer owner, or of a later-declared local into a
  droppable owner, is an error. Generic `fn id<T>(r: &mut T) ->
  &mut T` returns work. Limits: at most two lifetimes per
  fn/decl, one tracked lifetime per variable, call-site and
  return-statement lifetime variance unchecked, drop check does
  not apply inside inline/generic bodies, mutating a referent
  while a `Pin<&mut T>` of it is live is not tracked, generic
  template outlives edges are not saved per template.
- Bounds: array indexing checked (§2); `vec_at` traps out of bounds.
- Arithmetic traps, never wraps silently: `+ - *` overflow, negation
  of i64 min, division/modulo by zero and `INT_MIN / -1` all exit 101
  at runtime (constant cases may trap identically). Provably-safe
  checks may be elided by interval analysis; semantics unchanged.
- No null; absence is `Option`. No garbage collector.

Honest limits of the safety proof today (SOUNDNESS.md): state
joins are CFG-shaped (step37), loan liveness is a structured CFG
may-analysis (step44: conditional-borrow and dead-before-loop
cases accept, use-after-branch and loop back-edge still reject),
and disjoint top-level field borrows (`&p.x` + `&mut p.y`) accept
(step44). Step46 adds origin subset/outlives solving over the
holder-target origin sets (transitive outlives closure, actual
returned origin validated) and loop-borrow pre-demotion (the
step44 demotion gate and its stale-sync miscompile are gone;
loop-declared holders release normally). It is still not full
Polonius and not machine-checked: conservative textual fallback
for structural surprise / later same-name shadows / inline
expansion / defer re-parse, nested-field granularity is top-level
only, and holder targets cap at 4 (overflow leaks borrow counts
conservatively). Loop-carried check is literal: move-then-`break`
without revive rejects even if the break is unconditional.
Partial-move mask is top-level-field only (parenthesised/call-arg/
array-element field moves unmarked; through `&Struct` owner only
the droppable check applies). Dangling/drop check covers
let/assign/field-assign/struct-literal/ctor/return storing
(step46), but not inside inline/generic bodies. Pinning covers
earlier holder args only (`f(&mut x, r)` order slips).
Std owner
fields are `priv` since step35, so safe code cannot forge
Vec/Map/Box/String/Thread/Mutex/Channel/Tcp* by writing fields;
remaining forge bridge: `thread_wrap(ctl)` wraps a raw thread
handle (spawn cannot be wrapped generically in std yet), and
unsafe code can still forge anything by design.
"Memory-safe as Rust" is the measured target, not yet a proof.

## 5. Unsafe

`unsafe fn` and `unsafe { }` (all spellings) gate the raw builtins;
calling an unsafe function or builtin from safe context is a compile
error. Builtins (all trilingual): `syscall`, `syscall6`, `load8`,
`store8`, `load64`, `store64`, `arg`, `argc`, `str_ptr`, `memcpy`,
`trap`, `atomic_load/store/add/cas/swap`, `fn_addr`, `call_ptr`,
`cpu_pause`, `fence`, `runtime_cell`, `clone_thread`, `ref_addr`.
Unsafe code can violate every guarantee in §4; the compiler itself
is `unsafe fn` internally. Raw pointers (`*mut T`/`*const T`,
§2) are the typed address surface; deref/arithmetic/cast are
unsafe-only, and the i64-address builtins above remain.

## 6. Modules

`mod name;` / `use name;` / `use std::vec;` (all spellings): splice
imports, deduplicated, cycle-safe, nested imports resolve relative to
the importing file; search input dir, input/std, cwd/std, input/../std.
No namespaces or renaming yet: spliced names are global. Missing
module is a trilingual compile error.

## 7. Core std (`use std;`)

Written in Pirbaba, every public name 1:1:1 (see `std/README.md`):
alloc (free-list + chunk allocator over brk, step36), io
(`print`/`println`/`print_i64`/…),
`Vec<T>`, `String` (bytes), `Map<K, V>` (open-addressing hash, scalar
keys; struct values via `_ref`/`_ধার`/`_dhar` API), `Box` (i64),
file IO returning `Result`, thread (§8). Owner fields are `priv`;
construct via `vec_new::<T>()`, `map_new::<K, V>()`, `string_new()`,
`box_new()`, `atomic_new()`, `mutex_new()`, `channel_new()`,
`thread_empty()`, `tcp_listener_new()`, `tcp_stream_new()` (all
1:1:1; generic constructors need turbofish — return-type inference
from the `let` annotation does not exist yet). Allocator (step36):
16-byte header per block, `std_free` validates magic (double-free/
foreign pointer returns -1), free-list reuse with zeroing (best fit
within 2x+64, scan bounded at 32), small blocks bump inside a
256 KiB brk chunk, large blocks (>= 64 KiB) direct brk so
`std_extend` can grow in place, large top blocks (>= 256 KiB)
shrink brk on free; vec/string/map grow frees the old buffer.
Limits: no splitting/coalescing, header costs 16 B/block, chunk
retains up to 256 KiB, runtime cells 0-3 are allocator-owned.
Std owners implement Drop (Vec/Map/String/Box/Atomic/Mutex free,
Thread detaches, Channel closes, Tcp* close fd), so explicit
`*_free` is optional. Net (step33): blocking TCP/IPv4
in std (`TcpListener`/`TcpStream`, listen/accept/connect/send/
recv/close, all names 1:1:1; no DNS/TLS/UDP/async).

## 8. Threads

`thread_spawn(worker, arg)` is a compiler form with a derived
Send/Sync check (step46): worker must be a safe fn defined before
use whose single parameter is a scalar (i64/bool/f64), `&T` where
`T: Sync` (so `&Atomic`, `&Mutex`, `&Channel`, `&i64` and
`&SyncStruct` accept; `&Cell<T>` and structs holding raw pointers
or Cells reject), returning i64. `&mut T` and raw-pointer
parameters reject (no scoped threads).
`std/thread.prr`: Thread join/detach/yield/sleep_ms (clone+futex,
1 MiB stack), Atomic (seq-cst intent on x86-64), futex Mutex,
bounded MPMC i64 Channel (blocks full/empty, close wakes both,
drains then `None`). Allocator is spinlock-guarded. Limits: detach
leaks, mutex owner-checked (non-owner unlock and owner relock
return false; fields still public/forgable), no scoped threads/
generic payload (closures: step29, §8a).

## 8a. Async/await (step29, stackless step42)

`async fn name(scalar params) -> scalar { body }` (all spellings,
<= 6 scalar params): calling it is lazy, returns `Future<T>` with
arguments copied to a heap state env; the body does not run until
polled. `await expr` (async fns only) and `block_on(expr)` (sync)
consume a `Future<T>`/`Task<T>` and yield `T`.
`spawn_task(future) -> Task<T>` enqueues the future as a task on
the local executor (not a thread; use `thread_spawn` for threads);
it runs when the executor is driven by `block_on` or by an awaiting
task, and may never run if never driven. `ready_task(v)`,
`sleep_task(ms) -> Future<i64>` (timer, returns ms),
`yield_task() -> Future<i64>` (0, wakes itself and suspends once).

Stackless model (step42): every future is polled as
`poll(state, waker) -> Ready(value) | Pending`. An async fn body is
a heap state machine: at each `await` it stores the child future,
spills its frame/locals to the heap env and returns Pending; the
executor ready queue + timer list wake it (yield self-wake, sleep
deadline, task completion) and resume dispatch restores the frame
and re-polls the child. Tasks interleave deterministically on the
driving thread; sleep does not block other tasks. A live borrow
across `await` is a compile error (frame address changes between
polls). Limits: no cancellation, no select, no user-visible
poll/waker API; dropping a Future/Task does not cancel it;
env/task memory is arena (never freed, 8512 bytes per async
future); a task that can never be woken traps 101 in `block_on`
instead of hanging; async fns scalar-only, not
generic/method/trait/unsafe/inline; fn/Future/Task cannot be
payloads/fields/array elements/generic arguments/references.

## 9. Targets and CLI

- x86-64 Linux (primary): single binary `pirbaba input.prr output`
  emits a static ELF directly (own assembler+ELF writer, no as/ld);
  output ending `.s` emits asm text. Stage0 seed emits asm only.
- ARM64 + WebAssembly (step26, subset): `pirbaba build --target
  arm64|wasm` (trilingual `--lokkho`/`--লক্ষ্য`). Subset: fn/let/mut/
  return/if/else/while/break/continue, i64/bool, arithmetic/
  comparison/logic/bitwise/shift, calls/recursion <= 8 args,
  trilingual keywords/digits; overflow/div0 trap. ARM64 emits asm
  text; Wasm emits a module exporting `main` (i64). No
  struct/enum/string/std/unsafe/borrow checking in the subset yet.
- Windows + macOS (step31, same subset, <= 6 args): `--target
  windows` (alias `win64`/`pe`) emits a PE32+ x86-64 console
  executable importing kernel32 `ExitProcess`; `--target macos`
  (alias `darwin`/`mach-o`) emits a Mach-O 64 x86_64 executable
  (LC_MAIN, dyld/libSystem load commands, exit syscall). Entry
  calls `main` and exits with its value; trap exits 101.
  Header/structure-verified only — not run on Windows/macOS.
- CLI (all commands trilingual): `build|run|test|check [file]`,
  `fmt [--check|--write] file`, `version`, `help`, legacy
  `pirbaba input.prr [output]`. `pirbaba.toml` manifest
  (`[package]` name/version/entry/output) supplies defaults.
  `run` propagates exit code; `test` passes on exit 0 or 42;
  `check` compiles to /dev/null; `fmt` reindents by brace depth
  (2 spaces/level, string/comment-aware, idempotent; step33)
  plus trailing trim, blank collapse, final newline.
- Packages (step43): `[dependencies]` in `pirbaba.toml`,
  `name = "^1.2.0"` (caret default; `~`, `=`, `>=`, `>`, `<=`,
  `<`, `*`) or `name = { path = "../foo" }`. Commands
  `add|jog|যোগ`, `fetch|ano|আনো`, `publish|prokash|প্রকাশ`,
  `update|halnagad|হালনাগাদ` with
  `--registry|--bhandar|--ভাণ্ডার <path>` (else `[registry] path`,
  else `PIRBABA_REGISTRY`, else `.pirbaba-registry`). Local
  directory registry `<registry>/<name>/<version>/`, immutable
  versions, highest-satisfying resolution (transitive, one
  version per name), `pirbaba.lock` with sha256 tree checksums,
  fetch into `vendor/<name>/`, checksum-verified.
  `build|run|test|check` auto-fetch; `use <name>;` resolves
  `vendor/<name>/src/lib.prr` in both compilers. Publish
  requires library entry `src/lib.prr`. Limits: no network
  registry/signing/yank, no multi-version graph, no build
  scripts/features/workspaces.

## 10. Diagnostics

Compile errors exit 1 and print, in order: `error at line:col`
(codepoint column), then `EN:`, `BN:`, `Banglish:` messages.
Error classes: syntax, type, mut, borrow, unknown name, bounds,
unsafe, use-of-moved, trait/impl/method, thread Send/Sync,
nesting-too-deep, literal-out-of-range. The compiler must never
crash, hang, or trap on any input: exit 0 or 1 only — enforced by
the fuzz gate (§11). Runtime traps exit 101.

## 11. Implementation limits (normative for the freeze draft)

Exceeding a limit is a clean compile error, never a crash:

- Parse nesting depth <= 256 (expressions, blocks, types combined).
- Integer literal <= i64 max (§1).
- Array length <= 64; functions <= 1024 (both compilers, step43) — stage0 seed caps
  may be lower; the single binary is the reference compiler.
- Expanded source (after module splice) <= 4 MiB; module depth <= 16.
- Argument words <= 6 (x86-64), <= 8 (ARM64/Wasm subset).

Conformance: `sh tests/conformance.sh` (full suite + deep fuzz +
release-surface consistency; step32) and `sh tests/run.sh` (positive exit-42 cases in all three
languages, reject cases with trilingual diagnostics in both
compilers, runtime-trap cases, bootstrap stage2 == stage3
byte-identical for asm and ELF, CLI/target checks) plus
`sh tests/fuzz.sh` (deterministic adversarial inputs; oracle exit
0/1, accepted asm must assemble). A change that breaks conformance
is a breaking change under `STABILITY.md`.

## 12. Known freeze gaps (must close or explicitly defer before 1.0)

- Closure capture scalar by-copy only, async has no
  cancellation/select/user poll API (§8a), package registry
  is local-directory only (no network/signing; step43),
  ARM64 not run-verified (no qemu
  on the dev VM), Windows/macOS header-verified only (not run),
  target subset lacks most of the language.
- Borrow/move checking is a basic slice (§4 limits), not a proof.
