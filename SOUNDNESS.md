# Pirbaba soundness model

This document states what the two compilers (stage0 assembly,
stage1 Pirbaba) actually enforce, the invariants the checks rest
on, and what is explicitly **not** claimed. It is a conformance
contract: every rule below is exercised by `tests/run.sh` (positive
cases exit 42, `tests/reject/*.prr` must fail with a trilingual
diagnostic in both compilers, `tests/runtime_fail/*.prr` must trap
101 in both), and `tests/conformance.sh` adds deep deterministic
fuzz plus release-surface consistency. Stage2 == stage3
byte-identical (assembly and ELF) is part of the suite.

"Memory-safe as Rust" is the measured target. This document is
not a machine-checked proof of either compiler and does not
claim full Polonius. Since the abstract origin-subset /
outlives / loan-liveness rules have a machine-checked finite
model (§8): exhaustive over small finite graphs, but not
connected to the compiler implementations.

## 1. Safety invariants (safe code)

Safe code (outside `unsafe` blocks / `unsafe fn`) must not be able
to:

1. Read or write out of bounds (array index, `vec_at`): checked,
 trap exit 101. Elision only where interval analysis proves the
 index in range; semantics unchanged.
2. Overflow silently: `+ - *`, negation of i64 min, division/modulo
 by zero and `INT_MIN / -1` trap 101 unless proven safe.
3. Use a moved value, or move a borrowed value.
4. Hold a shared and a mutable borrow of the same place at the same
 time (shared XOR mutable, §2).
5. Use a borrow after its referent's scope ends (dangling), or
 return a borrow of a local.
6. Forge a std owner (Vec/Map/Box/String/Thread/Mutex/Channel/Tcp)
 by writing its fields: fields are `priv` (file granularity).
7. Drop a value twice, or use it after `forget`.
8. Call an unsafe builtin or unsafe fn, or dereference / do
 arithmetic on a raw pointer.

Unsafe code can break all of these by design; that is the unsafe
boundary (§5). Known remaining bridge in safe code:
`thread_wrap(ctl)` wraps a raw thread handle.

## 2. Borrow checking

State is tracked per variable: shared-borrow count, mutable-borrow
count, holder targets (a reference variable records up to 4
referent variables; overflow is conservative — counts leak, never
under-count), moved flag, partial-move top-field mask, scope depth.

- **CFG joins .** `if`/`match` arms and `while` bodies
 snapshot state at entry and join at exit: moved = OR, partial
 mask = OR, shared count = max, mutable count = max ( was OR, which is wrong once disjoint mutable field borrows can
 coexist). `break`/`continue` exits are recorded and joined at
 the loop exit / back edge. A move in one arm therefore makes the
 variable moved after the join (use-after-move rejects), and a
 borrow created in one arm does not leak into the sibling arm.
- **Loan liveness .** A borrow holder is released at a
 conflicting use (mutation, move, new borrow) only if the holder
 is not live on any successor path of that point. Liveness is a
 structured may-analysis over the enclosing constructs of the
 conflict point: sibling `else`/match arms are not successors of
 the current arm, loop back-edges re-enter condition and body,
 `break`/`continue`/`return` edges are honoured, reassignment
 and shadowing kill the binding, field names and comment/string
 contents are not uses, and the RHS of the invalidating assignment
 is read before the write. This accepts the conditional-borrow
 case (mutate in one arm, borrow used only in the other) and the
 dead-before-loop case, and still rejects use-after-branch and
 loop back-edge cases (`tests/reject/borrow_live_after_branch`,
 `borrow_loop_backedge`).
- **Fallbacks are conservative.** Structural surprise, a later
 same-name shadow binding (name-based liveness would be
 ambiguous), inline expansion, and defer-body re-parse fall back
 to the pre-textual last-use scan, which over-approximates
 liveness (false rejects possible, never false accepts from this
 fallback). A holder declared inside a loop is not released at a
 conflict inside a loop (register-to-shadow-slot demotion gate —
 a codegen constraint, documented as a false-reject limit).
- **Disjoint fields .** A holder whose RHS is exactly
 `&ident.field;` / `&mut ident.field;` (trilingual `mut`) records
 the top-level field ordinal. Conflict checking is per place:
 whole-variable borrows conflict with everything; same-field
 borrows follow shared XOR mutable; disjoint top-level fields do
 not conflict, for borrow creation and for field assignment.
 Borrows not recorded as holders (call-argument temporaries etc.)
 are accounted by difference from the whole-variable counts and
 conflict conservatively. Nested chains are top-level-field
 granularity. Same-field and whole-vs-field conflicts reject
 (`tests/reject/disjoint_same_field`, `disjoint_whole_vs_field`).
- **Pinning / transfer.** Earlier holder arguments are pinned
 during a call; `&mut` holder transfer moves the mutable count
 instead of double-counting.
- **Lifetimes.** Elision plus explicit lifetime form; returning a
 borrow of a local rejects; a caller borrow is tied to its source;
 dangling is checked by scope depth at let/assign/field-assign.

Not claimed: full Polonius (origin subset/outlives solving over
holder-target origin sets landed, §7; its abstract rules
are finite-model-checked, §8, but neither compiler
implementation is machine-checked), holder targets beyond 4,
borrow stored via struct-literal/ctor into a pre-existing outer
owner (dangling check gap), pinning for later holder args
(`f(&mut x, r)` order).

## 3. Move and Drop

- Non-Copy values move; use-after-move rejects; reassignment
 revives. Partial move of a top-level field is masked; moving a
 droppable field out of its owner rejects.
- Droppable struct locals (own `Drop` impl or transitively
 droppable field) drop at scope exit — fallthrough, `return`,
 `?`, `break`, `continue` — LIFO interleaved with `defer`; own
 drop first, then fields in declaration order. Overwrite
 assignment drops the old value. Match payload bindings drop at
 arm end. `forget(x)` suppresses drop; use-after-forget is
 use-after-move.
- **Conditional-move drop flag .** Every droppable local
 registered for drop carries a runtime flag slot allocated with
 the variable: 1 = owns a value that needs dropping. Registration
 (let / match binding) and overwrite assignment set it; move-out
 and `forget` clear it at the runtime point of the move; scope
 exit checks and clears it before dropping. A conditional move
 therefore drops exactly once on either path — taken path through
 the destination, not-taken path through the source — instead of
 the pre-leak. Conditional `forget` likewise suppresses
 exactly on the taken path.
- Parameters and temporaries have no flag slot and keep
 compile-time moved behaviour (a conditional move out of a
 parameter still leaks rather than double-dropping).

Not claimed: drop for temporaries, array/enum/Option/Result
locals containing droppable values (match binding still drops),
closure captures, Future/Task; trap/panic does not unwind drops;
Vec/Map elements are not dropped; Channel drop closes but leaks
its buffer; detached thread stack/control and closure env/task
memory leak.

## 4. Threads and async

- Worker must be a safe `fn(i64|bool|&Atomic|&Mutex|&Channel) ->
 i64` defined before use; `&i64`, `&mut Mutex`, `&Vec`, and unsafe
 workers reject trilingually (basic Send/Sync slice, not a full
 Send/Sync proof).
- Mutex owner-tid check: non-owner unlock and owner relock return
 false. Allocator is spinlock-guarded; freed blocks are reused
 (free-list + chunk, no splitting/coalescing claim).
- Stackless async: poll/waker executor, heap state
 machines; borrow-across-await and cancellation limits are in
 LANGUAGE.md §8a.

## 5. Unsafe boundary

`unsafe` blocks and `unsafe fn` (trilingual) may use raw pointers
(`*mut T`/`*const T` deref/arithmetic/cast), `syscall6`, atomic
primitives, `fn_addr`/`call_ptr`, `runtime_cell`, `clone_thread`,
and direct memory access. Safe code calling any of these is a
compile error in both compilers. The stage1 compiler itself is
honestly `unsafe fn` where it uses raw memory and syscalls.
Anything unsafe code forges is outside the invariants of §1.

## 6. Conformance evidence

A change to the rules above is done only when, in both compilers:

1. `sh tests/run.sh` passes (positive, reject, runtime-trap,
 bootstrap stage2 == stage3 assembly and ELF, codegen guards).
2. `sh tests/conformance.sh` passes (full suite + deep
 deterministic fuzz + release-surface consistency).
3. New checking claims ship with positive trilingual cases and
 reject cases; new elisions ship with runtime-trap guards.
4. Speed and compile time are re-measured (BENCH.md, median-based,
 single-run crossings disclosed).

Test counts are evidence of coverage, not proof by themselves.
Remaining 1.0 gate items and non-claims live in GATE_1_0.md;
language surface and limits live in LANGUAGE.md.

## 7. Lifetimes, variance, auto traits, Pin, drop check

- Origin model: holder target sets (≤4, CFG-joined, /44)
 are the origin sets. adds explicit lifetime parameters
 (≤2 per fn/decl, struct/enum/generic decls, `&'a self`), inline
 and `where` outlives bounds solved by transitive closure, the
 `&self`+other-refs elision rule, and validation that the actual
 returned origin outlives the declared return lifetime. This is
 Polonius-style subset/outlives solving over those origin sets,
 not full Polonius; the abstract rules are finite-model-checked
 (§8), the compiler implementation is not machine-checked.
 Loop-borrowed
 variables are pre-demoted to their shadow slot at declaration,
 removing the demotion gate and its stale-sync miscompile
 (`&mut` in a loop now accumulates correctly).
- Variance (let/assign of a bare holder into a lifetime-annotated
 destination): `&T` and `PhantomData<T>` covariant, `&mut T` and
 `Cell<T>` invariant, `PhantomFn<T>` contravariant, composed
 through generic struct/enum fields. One tracked lifetime per
 variable/annotation; call-site argument and return-statement
 lifetime variance are unchecked.
- Send/Sync/Unpin are derived recursively from fields in both
 compilers and checked as generic bounds and at `thread_spawn`:
 scalars Send+Sync+Unpin; raw pointers neither Send nor Sync
 (Unpin yes); `Cell<T>` Send iff T Send, never Sync;
 Atomic/Mutex/Channel Send+Sync+Unpin; Vec/Map by their
 arguments (Unpin yes); Box/String/Thread/Tcp* yes;
 `PhantomData<T>` by T; `PhantomPinned` Send+Sync, !Unpin;
 `PhantomFn<T>` always; `Pin<P>` by P; `&T` Send/Sync iff
 T Sync; `&mut T` iff T Send; fn types yes; Future/Task/dyn/
 type-parameter/projection conservatively no.
- Pin: `*pin_var` (move out) rejects; `pin_get_mut` requires
 `T: Unpin` at instantiation; the priv field blocks direct
 access from other files. Moving the Pin itself is allowed
 (Rust parity). Not tracked: mutating the referent through
 another path while a `Pin<&mut T>` is live (holder tracking is
 lost through the struct-returning generic constructor).
 `Pin<Box>` pins the i64 Box only.
- Drop check: at borrow creation, every enclosing storing
 context (let/assign/field-assign/struct-literal/enum-ctor/
 Option-Result payload/return composite) whose owner type can
 store a borrow is checked: a referent from a deeper scope than
 the owner, or declared after a droppable owner, rejects. Scalar
 owners cannot store a borrow and are skipped. Not applied
 inside inline/generic bodies; a borrow inside a call argument
 within a storing context is conservatively checked.
- Known implementation wart: in `std/safety.prr` the
 `phantom_pinned()` constructors are declared before the generic
 functions in each language section; the natural position broke
 `use std;` under stage1 (unknown name at the spliced site, root
 cause unknown).

## 8. Polonius finite model checker (slice A)

`tests/cases/polonius_{en,bn,banglish}.prr` is a Pirbaba
program that exhaustively model-checks the abstract rules of
§2/§7 over small finite universes. It is compiled by both
compilers (stage0 glob in `tests/run.sh`, stage1 and
single-binary lists, plus the explicit `tests/polonius.sh`
gate inside `tests/conformance.sh`, including a negative
control: shortening the S1 oracle path bound 3 -> 2 must fail
with code 1). Exit 42 = all checks pass; any other exit code
identifies the failing check (table below). Runtime is about
one second of CPU per run.

**What this is:** a machine-checked finite model of the rules
as stated here. Solver = Warshall / fixpoint iteration as the
compilers conceptually compute; oracle = explicit simple-path
enumeration (path length <= n-1, which suffices on n nodes) or
an independently encoded spec table. Enumeration counts and
non-vacuity counts (how many instances are nontrivial) are
asserted exactly, so a vacuous loop cannot pass.

**Compiler fact extraction + certificate checker.** With
`--borrow-cert` (Banglish `--dhar-shakkhor`, Bangla
`--ধার-স্বাক্ষর`) either compiler writes `<output>.borrow-cert`
after a successful compile: loan facts (holder/target name
hashes, kind, field) with `contains`/`outlives`, invalidation
facts (write / borrow-shared / borrow-mut, field) observed at
`nll_release`/`dj_conflict` with the compiler's live decision
per loan, and CFG join facts (a/b/result moved/shared/mut/mask)
at join points, plus counts and a polynomial digest. The exact
`pirbaba-borrow-cert 1` line grammar and digest polynomial
(`d=5381; d=(d*31+byte)%2147483647` over all bytes before the
end line) are documented in LANGUAGE.md (borrow certificates,
REF-4); `tools/borrow_cert_check.prr` header states the same
grammar, encodings and caps.
`tools/borrow_cert_check.prr` — a Pirbaba program compiled by
either compiler, exit 42 = valid — independently re-checks:
format/seq/counts/digest, contains+outlives presence and
transitive closure with contains propagation, the S5 error
rule with the S6 conflict matrix (disjoint fields never
conflict), and S7 join LUB. `tests/borrow_cert.sh` (in the
suite and conformance) generates certs from both compilers,
checks them with both checker builds, and runs negative
controls (tampered digest/live/join, truncated, unknown line).
Loans are observed at invalidation points only; a loan never
invalidated emits no fact, inline-expansion re-parses emit no
`nll_release` facts, name-hash collisions merge origins, and
the live decision itself is compiler-asserted — the checker
validates its consistency with the model rules, it does not
re-derive liveness from source.

**What this is not:** a proof of the stage0 or stage1 compiler.
There is still no refinement argument connecting the model to
the implementations; fact extraction could in principle omit
or misstate a fact, which the checker cannot detect. It therefore does not close the §2/§7
implementation limits: conservative textual fallback, holder
targets cap at 4 (modelled in S7 as conservative overflow, not
removed), top-level-field granularity, one tracked lifetime
per variable, call-site/return variance unchecked, pinning for
later holder args, reborrow parent suspension, drop check, and
borrow-across-await are all outside or only abstractly inside
the model. Instances are finite (<= 4 origins/points, truncated
borrow counts 0..3 in S7); the checker verifies those instances
only and makes no inductive claim for larger universes.

Model definitions: edge `a -> b` in S1/S2/S5 means origin `a`
outlives origin `b` (`'a: 'b`), so a loan contained in `a` may
be used as `b` and containment propagates `a -> b`. In S3/S4
edge `q -> s` is a CFG successor edge; a loan is live at `q`
iff a use point is reachable from `q` (S4: with no kill point —
reassignment/shadowing — strictly before the use; a use at the
kill point itself counts). Error (S5) at point `p` iff some
origin containing some loan is live at `p` while that loan is
invalidated at `p`; origin liveness is an enumerated input
there because S3 checks its computation separately.

| Section | Universe (all instances) | Checked | Codes |
|---|---|---|---|
| S1 outlives closure | 4 origins, all 2^16 relations; 1,048,576 single-edge additions; 65,520 nontrivial closures | Warshall closure == path oracle; reflexive, edge-containing, transitive, minimal decomposition; SCC equivalence vs oracle; variance acceptance read off closure/SCC masks (covariant `bit(r[a],b)`, invariant `bit(s[a],b)`, contravariant `bit(r[b],a)`); idempotence; addition monotonicity + exact update `f[a] = r[a] ∪ (r[v] if a reaches u)` | 1-9 |
| S2 contains-loan | 3 origins x 3 loans, all 2^9 outlives x 2^9 initial contains = 262,144; 228,960 propagate | fixpoint propagation == path-union oracle; closed under edges; covers initial; every propagated loan has a predecessor witness | 11-15 |
| S3 loan liveness | 4 CFG points, all 2^16 CFGs x 2^4 use masks = 1,048,576; 827,392 live != use; 4,194,304 use additions | backward fixpoint == reachable-use oracle; predecessor closure; minimality; dead characterization; adding a use grows live by exactly the points reaching it | 21-26 |
| S4 liveness + kill | 3 points, 2^9 CFGs x 2^3 use x 2^3 kill = 32,768; kill changes outcome in 10,752 | fixpoint == kill-free-path oracle; killed non-use point is dead; kill only shrinks liveness vs no-kill | 31-34 |
| S5 error rule | 2 origins, 2 loans, 3 points: 2^4 x 2^4 x 2^6 x 2^6 = 1,048,576; 792,640 with an error | solver contains+error == oracle contains+error | 41-43 |
| S6 conflict matrix | kind {shared, mut} x place {whole, field0, field1}, ordered pairs x liveness = 144; actions {read, write, move, borrow-shared, borrow-mut} = 180 | rule formulation == spec tables; symmetry; shared+shared never conflicts; disjoint fields never conflict; dead loan never conflicts | 51-54 |
| S7 joins + holder cap | join states (moved, shared 0..3, mut 0..3): all 32^3 triples; partial-move masks 8^3; origin sets 16^3; holder subsets of 5 referents, all 32x32 pairs | join is commutative/idempotent/associative least upper bound (moved OR, counts max; mask/origin union); recorded holder set covers actual, exact up to 4, full set at 5, monotone | 61-66 |
| tables | all 4-bit mask pairs | bit/or tables match arithmetic definitions | 90 |

Closing the remaining gap would require a verified
translation of the checker state (or re-deriving liveness in
the checker from source/CFG facts) — not done here, and the
1.0 gate verdict is unchanged (GATE_1_0.md, NOT_READY).
