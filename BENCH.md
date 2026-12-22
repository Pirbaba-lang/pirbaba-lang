# Benchmarks (honest, measured)

Stage0 bootstrap, 2026-12-18, dev VM. Median of 21 runs, process spawn included,
three bench runs, median-of-medians reported. Reproduce: `sh bench/bench.sh`

| Metric | Pirbaba | gcc -O2 | Verdict |
|---|---|---|---|
| fib(30) runtime | — | — | 0.92x (faster) |
| matrix 64x20000 runtime | — | — | 1.04x (slower this run, noise) |
| sort bubble 64x300 runtime | — | — | 0.99x (faster) |
| primes <10000 x5 runtime | — | — | 0.84x (faster) |
| geomean ratio (4 benches) | — | — | 0.94x |
| stage1-codegen geomean | — | — | 0.93x (fib 0.94x, matrix 0.97x, sort 1.00x, primes 0.84x) |
| compile fib (pirbabac+as+ld vs gcc -O2) | 10.4 ms | 85.5 ms | 8.2x faster compile |
| compile fib single-binary (pirbaba ELF, no as/ld) | 6.9 ms | 85.5 ms | 12x faster compile |
| stage1 self-compile (pirbabac1+as+ld) | 121.9 ms | — | larger source (assembler added) |
| stage1 self-compile single-binary (no as/ld) | 134.0 ms | — | own assembler+ELF in-process |
| fib binary size (own ELF) | 8,192 B | 15,800 B | smaller (no libc, no section headers) |
| pirbaba binary size (own ELF) | 225,280 B | — | stage1 compiler + assembler + ELF writer |

Step2 codegen: locals/args in callee-saved registers (rbx,r12-r14), r15 expression
temp, frameless functions when no stack vars, immediate/var RHS operands, lea for
var+/-const, direct call-arg registers, constant folding, compare-branch fusion,
function alignment. fib(30) improved from ~11-12 ms (step1, integer-ms median)
to 8.0 ms. gcc -O2 partly transforms the recursion, so the remaining gap is not
only instruction selection. No "fast as C" claim until geomean says so.
Next: inlining/tail-call/loop strength reduction, then a multi-benchmark geomean.

Step3 safety (2026-12-18): type checking (i64/bool distinct, fn signatures,
arg/return/cond checks), mut enforcement, bounds-checked [i64; N] arrays
(const OOB = compile error, runtime OOB = exit 101 trap), borrow MVP
(shared XOR mut, lexical/function-scope, call-arg borrows released after
call), trilingual diagnostics EN/BN/Banglish with line:col. 27 tests
(16 positive exit-42, 10 reject, 1 runtime trap). fib unchanged within
noise: safety checks are compile-time, array bounds are the only new
runtime cost and fib has no arrays.
Honest limits: borrow is lexical, not NLL; no lifetimes, move, Drop,
structs, generics, unsafe, or overflow checks yet. References only to
i64 locals; arrays only [i64; N<=64]. Not yet Rust-level safety proof.

Step4 types (2026-12-18): struct/enum/match, &str with .len(), Option/Result
and `?`, all trilingual 1:1:1 (struct/kathamo/কাঠামো, enum/talika/তালিকা,
match/milao/মেলাও, str/lekha/লেখা, Option/bikolpo/বিকল্প, Some/kichu/কিছু,
None/nei/নেই, Result/folafol/ফলাফল, Ok/thik/ঠিক, Err/bhul/ভুল,
len/doirgho/দৈর্ঘ্য). Type/borrow checked: field/variant/payload types,
missing/duplicate/unknown fields, exhaustive match (duplicate/unknown/wrong
variant rejected), `?` only on Option/Result with matching return type,
&/&mut struct and field borrows under shared-XOR-mut. 52 tests
(positive exit-42 + reject with trilingual diagnostics + runtime trap).
fib/matrix unchanged within noise vs step3/step2: new types are compile-time
checked, tag+payload in registers, no runtime cost on these benches.
Honest limits: struct/enum fields and payloads are i64/bool only (no nested
composite fields, no generics beyond Option<i64>/Result<i64,i64>); composite
values cannot be function parameters (pass &Struct/&mut Struct) and struct
cannot be returned; match is a statement on a variable, not an expression;
&str is a static literal slice with .len() only (no indexing/slicing/eq,
len is byte length); borrow remains lexical, not NLL; no move/Drop/
lifetimes/unsafe/overflow checks yet. Not yet Rust-level safety proof, and
NOT yet fast as C (fib 2.2x, matrix 1.7x slower than gcc -O2).

Step5 speed (2026-12-18): scalar vars now take registers even after an
array/struct pushed stack slots past them (matrix i/total/rep/j in
rbx/r12/r13/r14, previously all stack); r10/r11 added as 5th/6th var
registers, preserved around calls (primes prime/d, sort j/t in regs);
accumulator/induction assignment `x = x + term` emits add directly to
the destination (no load/push/store); div/mod/mul by constant strength
reduction (pow2 shift/mask with signed correction, *0/*1/*-1, /1, %1);
const array index loads/stores directly with compile-time bounds proof;
bounds trap is fallthrough instead of a taken jmp over the trap block.
New sort/primes benches; bench.sh reports the 4-bench geomean (1.47x).
Matrix bench expected value was wrong in both .prr and .c (1740800000,
true sum 915200000) — both exited 1; timing was still the same loop,
now both exit 42 and bench.sh verifies that. 57 tests.
Honest limits: fib still 2.1x (gcc transforms the recursion; inlining /
tail-call not yet implemented — single-pass compiler has no fn body
capture yet); no loop unrolling or bounds-check hoisting; div/mod by
non-pow2 constants still idiv. NOT yet fast as C.

Step6 bootstrap (2026-12-18): stage1 compiler written in Pirbaba
(`stage1/pirbabac1.prr`, 828 lines), compiled by stage0 asm, compiles
itself, stage2 asm == stage3 asm byte-identical (proof in tests/run.sh,
73 tests). Stage1 subset: fn/decl/let/mut/return/if/else/while,
arithmetic/comparisons/calls, string literals + .len(), borrow/deref,
bounds-checked [i64; N] arrays, trilingual keywords, unsafe builtins
syscall/load8/store8/load64/store64/arg/argc/str_ptr (added to stage0
trilingual, plus `decl` forward declarations and a shadowing fix:
stage0 variable lookup now searches newest-first).
Measured this run (median 21, spawn included): stage1 self-compile
(pirbabac1+as+ld on its own 25 KB source) 18.5 ms; fib(30) via stage1
stack-machine codegen 11.2 ms vs stage0 codegen 8.3 ms vs gcc -O2
4.1 ms (stage1 fib 2.8x slower than C — NOT yet fast as C; stage0
geomean 1.46x this run). Compile time remains ~10x faster than gcc.
Honest limits: stage1 parses types but does not type/borrow check
(stage0 does, for the same source); no struct/enum/match/Option/Result
in stage1 yet; builtins are unsafe primitives with no unsafe-block gate
yet; stage1 error is bare "error" (trilingual diagnostics are stage0
only so far); both compilers still emit asm for as/ld (own ELF emitter
is a later step). Bootstrap gate: PASSED for the subset above.
Next suggestion gate per charter: user chooses direction after bootstrap.

Step7 speed (2026-12-18, user chose speed first): stage1 codegen now
register-allocates first 4 scalar vars/params in rbx/r12/r13/r14
(demoted to stack slot on borrow), simple-RHS peephole (imm/var operand,
no push/pop), compare-branch fusion for if/while, direct single-arg
calls with lea for var+/-const, r15 temp for call+call, only-used
callee-saved pushes and exact frame size via backpatch, fn align 32.
Stage0 unchanged except bench coverage (inlining/tail-call not yet:
single-pass, no fn-body capture). bench.sh now measures both stages on
all 4 benches. Median-of-medians, 3 runs, spawn included, noisy VM:
stage0 fib 8.3ms vs gcc-O2 4.0ms (2.1x), geomean 1.44x; stage1 fib
12.4ms (3.1x vs gcc, was 11.2ms/2.8x in step6 run — within VM noise,
not a measured win on fib), stage1 geomean 1.65x (matrix ~1.41x,
sort ~1.52x, primes ~1.17x); compile fib 8.5ms vs gcc 87ms (~10x
faster compile); stage1 self-compile 21.9ms. NOT yet fast as C.
Next: stage0/stage1 inlining of recursive/small fns is the fib gap
(gcc inlines recursion); leaf frameless stage1 fns.

Step8 speed inline (2026-12-18): both compilers inline small functions
(stage0 body <=160B, stage1 <=80B to bound asm blowup; <=3 scalar params,
scalar return, no borrow/array/field/? in body), depth 1 only — a
self-recursive call inlines once and its inner recursive calls stay real,
halving fib call count (2.69M -> 1.35M calls for fib(30)). Fn body spans
captured at definition (registered before body parse, so self-calls see
it); call site re-parses the body with params as fresh vars, return jumps
to an inline-end label, r15 pushed/popped around the expansion, compiler
state (vars/slots/regs, cond, let, ctor, ret) saved/restored. Stage0
needed maxregcount + slot reuse after inline (monotonic slots overflowed
the fixed frame when compiling stage1). Median-of-medians, 3 runs:
stage0 fib 6.6ms vs gcc-O2 4.0ms = 1.7x slower (was 2.1x), geomean 1.39x
(was 1.44x); stage1 fib 7.1ms = 1.8x (was 3.1x), geomean 1.50x (was
1.65x); compile fib 8.6ms vs gcc 86ms (~10x faster compile); stage1
self-compile 27.0ms (was 21.9ms — inlining work + larger asm for as/ld;
stage1 limit cut 300->80 after measuring 42ms at 300). 77 tests incl.
inline multi-arg/shadow/condition/Bangla cases in both compilers,
stage2==stage3 byte-identical. NOT yet fast as C: gcc still transforms
the recursion further; next is deeper/base-case specialization or
loop conversion, plus matrix/sort bounds-check hoisting.

Step9 speed (2026-12-18, user: speed until no gap): inline depth 1->2 in
both compilers (fib call count quarters vs no inline); array layout
ascending so runtime index needs no neg; bounds trap hoisted out of line
(shared .Ltrap101, cmp+jae only); loop-range bounds-check elimination in
both compilers — while var<const with var known-nonneg (const init, no
sub-assign, decl-depth rule vs back-edge) proves a[var], a[var+k] and
a[len-1-var] in bounds until var is assigned/borrowed or a call/builtin
runs in the body (dirty flag; runtime-trap test guards the dirty case);
direct register index addressing a[var]/a[var+k]/a[var-k]/a[k-var] load
and store; stage1 accumulator/induction assignment (x=x+term chain emits
add/sub directly to the register, addq for const), r10/r11 as 5th/6th
stage1 var registers preserved around calls (r11 around syscall), and
stage1 condition-expression fusion (d*d<=n, j+1<n emit cmp+inverse jump,
no setcc/test). Median-of-medians, 3 runs, spawn included, noisy VM:
stage0 fib 4.8ms vs gcc-O2 3.9ms = 1.25x (was 1.7x step8), geomean 1.11x
(was 1.39x); stage1 fib 5.2ms = 1.34x (was 1.8x), geomean 1.12x (was
1.50x); matrix/sort now ~parity both stages; compile fib 8.5ms vs gcc
86.9ms (~10x faster compile); stage1 self-compile 37.5ms (was 27.0ms —
depth-2 inlining grows asm for as/ld, honest compile-time cost). 79
tests incl. loop-bounds-hoist positive + dirty-loop runtime trap,
stage2==stage3 byte-identical. NOT yet fast as C: remaining gap is fib
recursion (gcc transforms further; next depth-3/base-case specialization
or tail/loop conversion, watching self-compile blowup) and primes idiv
loop; leaf frameless stage1 fns still not done.

Step10 speed (2026-12-18, user: speed until no gap): selective inline
depth 3 in both compilers — only small (<=80B) self-recursive fns go to
depth 3, depth 2 general, per-function inline expansion budget 8192B;
inline limits tightened (stage0 body <=96B, stage1 non-self <=64B) after
measuring asm/self-compile blowup (stage0-compiled stage1 asm 968->407 KB,
pirbabac1 198->90 KB, faster). Inline single-param direct lea/mov to the
param register (no mov via rax), push/pop %r15 around inline only when a
live +call LHS is in r15. If-conversion in both compilers:
`if cond { x = const|var; }` with no else emits cond cmp + cmov (primes
prime=0 branch mispredict eliminated). While-loop rotation in both
compilers for short call-free conditions: entry guard + body + bottom
jump-if-true, no unconditional jmp per iteration. Guarded 32-bit div/mod
in both compilers: when both operands sign-extend from 32 bits, cltd +
idiv %ecx + movslq result, else cqo + idiv %rcx; /0 and INT_MIN/-1 still
trap (SIGFPE guard test). Stage1 div/mod simple-var RHS direct to %rcx
(no push/pop). Stage1 leaf/no-stack functions are now frameless (only
used callee-saved pushes + alignment, r15 only when used; stage0 already
was). Median-of-medians, 3 runs, spawn included, noisy VM: stage0 fib
4.4ms vs gcc-O2 3.8ms = 1.14x (was 1.25x step9), geomean 0.98x (was
1.11x); stage1 fib 1.11x (was 1.34x), geomean 0.97x (was 1.12x);
primes 0.87x/0.85x (was 1.17x/1.22x) — faster than gcc-O2 on this bench;
compile fib 8.5ms vs gcc 84.6ms (~10x faster compile); stage1
self-compile 40.3ms (was 37.5ms — stage1 source grew 62->79 KB for the
new codegen; stage2 asm 364 KB, asm/source ratio 5.2->4.6, so inline
blowup is controlled but absolute self-compile is honestly worse).
93 tests incl. cmov/divmod-guard/loop-rotate/inline-depth3/leaf-frameless
cases in both compilers, codegen grep guards, stage2==stage3
byte-identical. NOT yet fast as C on fib: gcc transforms the recursion
into loops; geomean below 1.0 is carried by primes/matrix/sort. Next fib
step would be base-case specialization / recursion-to-loop conversion.

Step11 speed fib (2026-12-18): selective inline depth 3->5 for small
(<=80B) self-recursive fns in both compilers (depth<=2 general, 8192B
per-function expansion budget unchanged; depth 6 measured slower from
code size). Dead-jump elimination in both compilers: no-else `if` no
longer emits jmp over nothing to .Lend, and a trailing `return` at
inline/function end falls through to the ret label instead of jmp+xor
(output-buffer truncation, flush-guarded). Median-of-medians, 3 runs,
spawn included: stage0 fib 3.35ms vs gcc-O2 3.96ms = 0.84x (was 1.14x
step10) — fib gap closed on this bench; geomean 0.92x (was 0.98x);
stage1 fib 0.86x (was 1.11x), geomean 0.93x (was 0.97x). Honest costs:
fib binary 5,840->8,984 B, compile fib 8.5->10.4ms (larger asm for
as/ld, still ~8x faster than gcc); sort now 1.04x/1.02x behind (noise
or code-layout), so "no gap anywhere" is NOT claimed. 93 tests,
stage2==stage3 byte-identical.

Step12 speed sort (2026-12-18): redundant bounds-check elimination in both
compilers. A dominating check `cmp $limit,%j; jae .Ltrap101` is remembered
(strongest limit per index var); later a[j]/a[j+k] loads/stores whose needed
limit is >= the checked limit skip the check. State is saved/restored per
block (checks made inside a block do not leak out; an invalidation inside a
block — assignment/borrow of the index var, any call/inline/builtin, deref
assign — kills it for after the block too), and stage1 also restores around
`if` (else-if conditions do not dominate what follows). Sort inner loop:
the swap's four bounds checks are proven by the compare's two, leaving
2 checks in stage0 sort asm (4 in stage1, incl. const-index a[0]/a[63]).
Median-of-medians, 3 runs, spawn included: stage0 sort 1.04x -> 0.96x,
geomean 0.92x -> 0.90x; stage1 sort 1.02x -> 0.93x, geomean 0.93x ->
0.90x. All four benches now below gcc -O2 in both stages on
median-of-medians; honest noise note: single runs still cross 1.0x on
sort/matrix (stage0 sort 1.02x in run 2, stage1 sort 1.03x in run 3), so
the margin on those two is within VM noise. 98 tests incl. redundant-bounds
positive (both stages), runtime-trap guard where the index changes inside
an if (check must stay), sort check-count guards, stage2 == stage3
byte-identical.

Step13 safety (2026-12-18): stage1 now type/mut/borrow-checks like
stage0 (i64/bool/&str/&i64/&mut i64/[i64;N] subset), trilingual
diagnostics with line:col in both stages, unsafe gate in both stages
(unsafe fn / unsafe block, trilingual; builtins and unsafe-fn calls
rejected in safe context), signed overflow (+,-,*,neg,accumulator)
and div/mod-by-zero + INT_MIN/-1 trap with exit 101 in both stages
(no more SIGFPE). Reject and runtime-trap suites now run through BOTH
compilers. 152 tests, stage2 == stage3 byte-identical. Honest speed
cost: overflow `jo` in inner loops — 7 runs, median ratios stage0
fib 0.91x matrix 1.06x sort 1.01x primes 0.86x (geomean ~0.96x),
stage1 fib 0.92x matrix 1.02x sort 1.00x primes 0.85x (geomean
~0.95x). Geomean still below gcc -O2; matrix/sort margin is gone /
within noise — "no gap anywhere" is NOT claimed after the safety
traps. Compile fib ~9.9ms vs gcc ~83.7ms (~8x faster); stage1
self-compile ~49.2ms. Honest safety limits: borrow checker is lexical
MVP (no NLL/lifetimes/Drop), stage1 still lacks struct/enum/match/
Option/Result, stage1 compiler internals are unsafe fn (raw
memory/syscall builtins), both compilers still emit asm for as/ld.

Step14 speed margin (2026-12-18): provably-safe overflow-check elision in
both compilers. Interval analysis ([lo,hi] per var + array-element join,
block snapshot/restore, kill on borrow/call/deref/unsafe-store) proves
add/sub/mul/neg cannot overflow (magnitude caps 2^61 add/sub, 2^31 mul);
while-loop body prescan refines the condition var (x<B, x<=B, x>B, x>=B,
x<y, x+k<y — sort's `j+1<n` proven in entry and rotated evaluations) and
kills assigned vars at body entry; trip-count accumulator proof
(single x=x+term in the outermost loop, no call/borrow/array-write/deref,
entry + term*product-of-trips cap-checked) elides matrix's
`total=total+a[j]*a[63-j]`. Matrix asm: 0 `jo` left in either stage;
sort asm: 2 cold `jo` left (per-rep check accumulation), inner loops
zero. Overflow traps unchanged: all runtime_fail overflow cases
(incl. new overflow_loop, an unprovable loop accumulator) exit 101 in
both stages; jo-count guards in tests/run.sh. 158 tests,
stage2 == stage3 byte-identical. Median-of-medians, 7 runs, spawn
included: stage0 fib 0.91x matrix 0.97x sort 0.99x primes 0.85x
(geomean 0.93x, was 0.96x step13 with matrix 1.06x sort 1.01x);
stage1 fib 0.95x matrix 0.97x sort 0.97x primes 0.85x (geomean
0.94x, was 0.95x). All benches <=1.00x on median-of-medians; honest
noise note: single runs still cross 1.0x (stage0 matrix 1.27x in one
contended run, stage1 sort 1.05x in one), margin on matrix/sort is
within VM noise. Honest cost: stage1 self-compile 49.2 -> 83.0 ms
(interval analysis over its own larger source; stage1 binary
168,720 B), compile fib unchanged ~10.3 ms vs gcc 87.5 ms.

Step15 feature parity (2026-12-18): stage1 now compiles the full
stage0 subset — struct/enum/match/Option<i64>/Result<i64,i64>/?,
trilingual (struct/kathamo/কাঠামো, enum/talika/তালিকা,
match/milao/মেলাও, Option/Some/None, Result/Ok/Err and Bangla/
Banglish forms), type/mut/borrow-checked like stage0: field/variant/
payload types, struct literal missing/duplicate/unknown field,
exhaustive match with duplicate-arm and binding checks, `?` return-type
matching, &Struct/&mut Struct params, &p.x field borrows, whole-value
struct/enum/Option/Result assignment. Stage1 positive suite now runs
the struct examples (EN/BN/Banglish) and Option/Result/match cases;
new composite_more case (bool payload, enum assign, &mut Struct write,
field borrow, prefix patterns, Option `?` success + None early return,
struct-literal field access) and 11 new reject cases run through BOTH
compilers. Two latent stage0 bugs found and fixed on the way:
s_restore_all epilogue clobbered %rax with xor (hit once stage1 asm
passed the 800KB patch limit), match Enum::Variant prefix patterns
never matched, and struct-literal .field used a clobbered member index.
191 tests, stage2 == stage3 byte-identical. Speed unchanged within
noise, median-of-medians 3 runs: stage0 fib 0.92x matrix 0.95x
sort 0.97x primes 0.84x (geomean 0.92x); stage1 fib 0.95x matrix
0.94x sort 0.95x primes 0.85x (geomean 0.93x); single runs still
cross 1.0x on fib/matrix/sort, margin within VM noise. Compile fib
~10.3ms vs gcc ~86.6ms; stage1 self-compile ~103.5ms (larger source),
stage1 binary 208,080 B. Honest limits unchanged: field/payload types
i64/bool only, Option/Result fixed <i64>, no composite params except
&Struct, no struct return, match scrutinee is a variable only,
borrow checker lexical MVP (no NLL/lifetimes/Drop), compiler internals
unsafe, both compilers emit asm for as/ld (no single binary yet).

Step16 single binary (2026-12-18): stage1 compiler gained an own
two-pass assembler + ELF64 writer (written in Pirbaba, in
stage1/pirbabac1.prr). `pirbaba input.prr output` writes a static
ELF executable directly — no as/ld subprocess, verified with empty
environment (env -i) in tests; output ending `.s` still emits asm
text for the bootstrap/oracle path, no output argument writes
`a.out`. ELF layout: RX PT_LOAD (headers+text+rodata), RW PT_LOAD
(bss), no section headers, entry _start. The assembler encodes the
instruction forms this compiler emits (generic ModRM/SIB, rel32
branches, rip-relative, numeric local labels, .byte/.quad/.p2align,
interleaved .text/.rodata/.bss) from the in-memory asm text — honest
limit: it is not a general-purpose assembler and not yet structured
IR encoding. Stage0 (asm seed) still emits asm for as/ld; it is only
needed once to bootstrap stage1, after which pirbaba compiles itself
with no external toolchain: stage2 ELF == stage3 ELF byte-identical
and stage2 asm == stage3 asm byte-identical, both in tests.
202 tests. Bench median-of-medians 3 runs: compile fib single-binary
6.9ms vs pirbabac+as+ld 10.4ms vs gcc -O2 85.5ms; self-compile
single-binary 134.0ms vs +as/ld 121.9ms (own assembler is slower
than gas+ld on the 1MB self asm, honest); runtime geomean stage0
0.94x, stage1 0.93x (matrix/sort single runs cross 1.0x, VM noise).
Limits: asm text buffer cap 2MB in ELF mode, label table 32749
entries, numeric labels 8192, x86-64 Linux ELF only, no debug info.

Step17 generics + nested composites (2026-12-18): both compilers
monomorphize generic fns (<=2 type params, explicit turbofish
id::<i64>(42) / পরিচয়::<সংখ্যা>(৪২) / porichoy::<songkhya>(42) and
inference id(true)), generic struct/enum templates (stage0 <=4
params, stage1 <=2), and nested composite field/payload types:
struct fields and enum payloads may be struct/enum/Option<T>/
Result<T,E> recursively (Outer { inner: Point, opt: Option<Point>,
pair: Pair<i64,bool> }, Wrap::Full(Point), Result<Point,bool>,
Option<Option<i64>> in stage1), with field chains o.inner.x,
field-chain assignment, match on a field (match o.opt) with
composite bindings, all trilingual 1:1:1 and type-checked in both
compilers (4 new reject cases: generic fn arg, generic struct
field, Option payload, nested field). Representation: composite
words contiguous; enum/Option/Result tag in %rdx, payload scalar
or pointer to payload words in %rax. 219 tests, stage2 == stage3
byte-identical for ELF and asm. Bench median-of-medians 3 runs:
stage0 fib 0.89x matrix 0.95x sort 0.95x primes 0.85x (geomean
0.91x); stage1 fib 0.95x matrix 0.92x sort 0.99x primes 0.85x
(geomean 0.93x); single runs still cross 1.0x on matrix/sort, VM
noise. Compile fib single-binary 7.0ms vs gcc -O2 87.4ms;
self-compile single-binary 156.8ms (larger source), stage1 binary
262,144 B. Honest limits: generic fn type params effectively
i64/bool (stage0 rejects composite T; stage1 rejects composite
params/returns, struct return, and enum/Option/Result return with
payload >1 word — stage0 returns those via sret), no composite
fn params except &Struct/&mut Struct, no str/array/ref fields or
payloads, recursive by-value composites rejected, generic struct
lit inference only from direct T/U fields (turbofish otherwise),
match scrutinee var/field-chain in stage0 (stage1: any tagged
expression), borrow checker still lexical MVP (no NLL/lifetimes/
Drop), compiler internals unsafe.

Step18 NLL + move + defer + lifetime elision (2026-12-18): both
compilers now do last-use (non-lexical) borrow release: a reference
holder whose name has no later textual use in the function body (or
pending defer) releases its shared/mut borrow at assignment, field
assignment, new borrow, or move conflict points, so mutate-after-
last-use compiles while still-live borrows reject (alias copies keep
the borrow alive; loop bodies and inline expansions stay
conservative lexical, no release there). Move semantics: struct/
enum/Option/Result/&mut are non-Copy (bare-var let/assign/return and
match scrutinee move; use-after-move is a trilingual compile error;
reassignment revives), i64/bool/&T/&str are Copy (shared copy keeps
borrow count). defer/শেষে_করো/sheshe_koro: block-scope LIFO, runs on
fallthrough, return, and `?` early return (no break/continue or
panic unwinding exists yet, so no defer on trap); call expression
re-parsed at exit, arguments evaluated at exit time. Lifetime
elision basic: fn get<'a>(r: &'a i64) -> &'a i64 and elided
fn get(r: &i64) -> &i64 (exactly one reference param, or exactly one
param matching the return lifetime; &mut/&Struct/&mut Struct too),
returning a borrow of a local rejects, caller-side let r = get(&x)
ties r's borrow to x. 255 tests (6 new cases incl. Bangla/Banglish,
10 new reject cases, both compilers + single-binary), stage2 ==
stage3 byte-identical for ELF and asm. Bench single run: stage0
fib 0.90x matrix 0.98x sort 0.90x primes 0.85x (geomean 0.91x);
stage1 fib 0.88x matrix 0.97x sort 0.97x primes 0.86x (geomean
0.92x); compile fib single-binary 7.1ms vs gcc -O2 85.6ms;
self-compile single-binary 170.9ms, stage1 binary 282,624 B.
Honest limits: NLL is last-use textual scan, not Polonius/CFG
(name shadowing and comments can false-reject; no release inside
loops/inline), moves only tracked for bare-var let/assign/return/
match (not ctor payloads, field initializers, call args, partial
moves, or branch-sensitive state), no Drop trait (defer only), no
generic+lifetime parameter combination, multiple params sharing the
return lifetime rejected, compiler internals unsafe. Not yet
Rust-level safety proof.

Step19 stdlib+modules (2026-12-18): mod/use imports (trilingual,
dedup/cycle-safe splice) and &str params in both compilers; core std
in Pirbaba (alloc/io/Vec/String/hash-Map/Box/file, EN/BN/Banglish
1:1:1). 278 tests, stage2==stage3 ELF+asm byte-identical.
New bench/stdlib (vec 200k push/get + map 2k put/get + string 20k
push_str vs equivalent C hash/vec/string): Pirbaba 7.8ms vs gcc-O2
3.7ms = 2.09x slower this run (stage1-codegen 2.10x); 5-bench geomean
1.11x. Honest: std calls are not inlined (vec_push/get, string_push_str
call + Option match per element) and C strength-reduces the mod —
stdlib speed is NOT yet fast-as-C, next gate is inlining std hot paths.
Compile stdlib program 20.2ms (pirbabac+as+ld, whole std spliced).
Limits: Vec/Map/Box i64-only, String bytes, bump-arena allocator
leaks on grow/free, no namespaces/renaming, expanded-source caps
(4MB total, 1MB/module, depth 16).

Step20 std speed (2026-12-18): explicit trilingual inline marker
(inline/shorashori/সরাসরি, both compilers; marked body <=1024B,
<=3 params, scalar/ref/&str params, i64/bool/Option/Result return,
ineligible bodies fall back to a call) + std hot paths marked
(vec/map/string/box len/push/get/set/pop/at, grow extracted cold)
+ memcpy/memkopi/মেমকপি and trap/phand/ফাঁদ unsafe builtins
(rep movsb / jmp .Ltrap101, stage1 assembler taught both)
+ interval-gated magic-number div/mod by constant (0<=x<2^31,
3<=d<=2^31-1 non-pow2; idiv trap path otherwise)
+ vec_at/ভেক্টর_অ্যাট/vektor_at bounds-trap API (bench get loop now
uses vec_at; C bench uses unchecked raw array access)
+ field-of-ref direct operands, field inc/dec in place, builtin
direct simple args, inline multi-arg direct assignment (both
compilers, borrow release + interval kill preserved).
286 tests, stage2==stage3 ELF+asm byte-identical.
Bench median of 3 runs: stdlib stage0 5421us vs gcc-O2 3640us
= 1.49x slower (was 2.09x step19); stage1-codegen 5586us = 1.53x;
5-bench geomean stage0 1.015x, stage1 1.040x. Compile fib
single-binary ~7.3ms vs gcc ~83ms; stage1 self single-binary
~202ms. Honest: stdlib is still NOT fast-as-C (goal <=1.00x not
met). Remaining gap is vec push/get loops: per-iteration param
lea/mov, two bounds compares in vec_at, field loads for n/cap/data
(no loop-invariant caching), overflow jo, vs C register-resident
n/cap/data and a 4-instruction pointer-bump get loop. Next gate:
loop-invariant field/param caching + bounds-check hoisting.

Step21 std speed (2026-12-18): hot-path specialization inside
inline-marked expansions only (both compilers, mirrored), plus
allocator in-place grow. Diagnosis first: hand-written register
caching of v.data/v.n/v.cap across the push loop measured only ~2%
in isolation — the 1.49x gap was mostly allocator page faults
(bump arena abandons old blocks on doubling grow, faulting ~2x the
final size; C realloc mremaps), map hash idivs, the vec_at i<0
compare, and rep movsb for 7-byte string appends. No general LICM
was implemented; instead:
+ std_extend/বরাদ্দ_প্রসার/boraddo_prosar: grow the most recent
  allocation in place by moving brk when it is exactly the brk top
  (vec/string grow; alloc+copy fallback when another allocation
  intervened, semantics unchanged).
+ inline param intervals from args (simple/const/general, single
  and multi-arg) + cond-var body interval kept across inline calls
  when never borrowed (stage1; stage0 already kept it).
+ interval-proven comparison folding in hot expansions: vec_at
  i<0 compare folds away when the caller loop proves i>=0; the
  i>=v.n trap compare stays (runtime_fail/vec_at_oob guard, exit
  101 both compilers).
+ div/mod-by-const result intervals + x%var power-of-two fast path
  (and-mask, guarded idiv fallback; map_hash %cap no longer idiv,
  traps for 0/negative/non-pow2 preserved) + stage1 magic div/mod
  LHS-interval bug fix (i%97 in push loop is magic in both).
+ read-only i64 inline param aliasing: param shares the simple var
  arg's register/slot, no per-iteration mov (blocked when param is
  assigned/borrowed, body borrows anything, write-capable unsafe
  builtin present, or same var is borrowed in the call).
+ &str literal length interval through t.len() + hot memcpy with
  const len 0..16 as forward byte copy (overlap semantics kept;
  movzbq/mov %dl forms the stage1 assembler accepts).
290 tests, stage2==stage3 ELF+asm byte-identical.
Bench median of 3 runs (each median-of-21): stdlib stage0 3372us
vs gcc-O2 3520us = 0.96x (median of per-run ratios 0.97x);
stage1-codegen 3324us = 0.94x (median ratio 0.93x); 5-bench
geomean stage0 0.93x, stage1 0.93x. Goal <=1.00x met on median
for both compilers, honestly with noise: individual runs crossed
1.00x (stage0 up to 0.99x, stage1 up to 1.02x in the final set;
earlier sets up to 1.07x stage1) on this shared 1.5-CPU VM.
Remaining costs: string append param stack roundtrip, map field
loads, vec field loads per iteration (no LICM), overflow jo on
accumulators. Allocator still leaks on free/non-top grow.

Step22 traits/impl/methods (2026-12-18): trait/gun/গুণ,
impl/bastobayon/বাস্তবায়ন, for/jonno/জন্য, self/ami/আমি,
Self/nije/নিজে in both compilers — required/default methods,
associated functions, inherent impls, &self/&mut self/by-value
self, impl for struct/i64/bool, borrow-checked method calls,
Type::assoc(), generic bounds T: Trait (+ second bound) with
& T / &mut T params, conformance + bound checking with trilingual
diagnostics. Static dispatch only: method calls are direct calls
to mangled fns (no vtable/dyn, no generic methods, no associated
types/supertraits, no enum impl, receiver must be a simple
variable, definitions before use; generic-body method calls are
checked against the concrete type at instantiation, not only the
declared bounds). 315 tests, stage2==stage3 ELF+asm byte-identical.
Bench median of 3 runs (each median-of-21): 5-bench geomean
stage0 0.936x, stage1 0.920x vs gcc-O2; stdlib stage0 0.97x,
stage1 0.90x (individual runs cross 1.00x on this shared VM, as
before). Compile fib single-binary ~6.3ms vs gcc ~86.7ms; stage1
self single-binary ~179ms (larger compiler source). Bench
programs do not use traits, so this measures no regression, not
method-call speed; method calls bypass small-fn inlining.

Step23 threads/channels/atomics/mutex (2026-12-18): compiler form
thread_spawn/suta_chalu/সুতা_চালু in both compilers with basic
Send/Sync check (safe fn(i64|bool|&Atomic|&Mutex|&Channel) -> i64;
&i64/&mut/&Vec/struct-by-value/unsafe worker rejected trilingually),
unsafe primitives syscall6/atomic_load/store/add/cas/swap/fn_addr/
call_ptr/cpu_pause/fence/runtime_cell/clone_thread (all trilingual),
stage1 assembler lock/xadd/cmpxchg/xchg/mfence/pause/call-*reg.
std/thread.prr: Thread join/detach/yield/sleep_ms (clone 1MiB stack,
futex join; join waits cleartid before munmap — munmap-on-done raced
child exit and segfaulted ~1/6 runs, found by repeat-running the
bench, fixed and re-verified 80/80), Atomic, futex Mutex, bounded
MPMC i64 Channel; allocator spinlock (runtime cell 0). 332 tests,
stage2==stage3 ELF+asm byte-identical. Bench (median-of-21, process
spawn included): threads (4 threads x 500k contended atomic_fetch_add
vs C pthread+_Atomic) stage0 87738us vs gcc 85623us = 1.02x,
stage1-codegen 82846us = 1.03x against its re-measured C — within
shared-VM noise, not claimed faster; 6-bench geomean stage0 0.933x,
stage1 0.937x. Compile fib single-binary 6.8ms vs gcc 85.1ms;
stage1 self single-binary 197ms. Honest limits: Send/Sync is basic
(i64 forged pointers, public fields), detach leaks stack+control,
mutex unlock by non-owner unprevented, channel i64-only bounded,
no scoped threads/closures, atomic load is plain qword load.

Step24 package/CLI/release (2026-12-18): pirbaba.toml manifest
(name/version/entry/output) + build/run/test/check/fmt/version/help
inside the single binary (stage1), scripts/release.sh tar.gz +
SHA256SUMS (verified), VERSION 0.4.0-dev, no tag. 339 tests,
stage2==stage3 ELF+asm byte-identical. Bench single run: stage0
geomean 0.943x, stage1 0.957x vs gcc-O2 (sort/stdlib/threads cross
1.00x this run, shared-VM noise); compile fib single-binary 6.7ms
vs gcc 88.4ms; self single-binary 200ms. Honest limits: fmt is
whitespace-only (no reindent), manifest has no dependencies/registry/
lockfile, test is single-entry exit-code convention (0 or 42), CLI
messages English-only (diagnostics remain trilingual), check compiles
to /dev/null ELF.

Step25 dyn trait objects + generic collections + trilingual CLI
(2026-12-18): &dyn/&mut dyn (dyn/choloman/চলমান) with vtable
dispatch and conformance rejection in both compilers; Vec<T> and
Map<K, V> in std (scalar i64/bool API + struct-payload ref API);
type_words/ref_addr/cast builtins (trilingual); CLI commands and
messages in English/Banglish/Bangla. 384 tests, stage2==stage3
ELF+asm byte-identical. Bench median of 3 full runs (each
median-of-21, process spawn included; run 3 threads stage0 was a
41ms outlier vs ~86ms gcc and is excluded by the median):
6-bench geomean stage0 0.953x, stage1 0.988x vs gcc-O2 — worse
than step24's single-run 0.943x/0.957x, honestly: generic std
functions cannot carry the inline marker, so stdlib regressed to
stage0 1.024x / stage1 1.149x (median ratios) while fib/matrix/
sort/primes stay under 1.00x. Compile fib single-binary ~7.0ms
vs gcc ~86ms; stage1 self single-binary ~218ms. Honest limits:
dyn not object-safe for associated/by-value-self methods, no dyn
fields/payloads/generic type argument, no concrete-to-dyn
coercion in generic-call args; map keys scalar only, struct
values via ref API, bool via scalar API only; allocator leaks.

Release v0.4.0 (2026-12-18): VERSION bumped 0.4.0-dev -> 0.4.0
(VERSION, pirbaba.toml, README, stage1 CLI strings). 384 tests,
stage2==stage3 ELF+asm byte-identical. Bench median of 3 full
runs (each median-of-21, spawn included): 6-bench geomean
stage0 0.980x, stage1 0.984x vs gcc-O2; per-bench median ratios
stage0 fib 0.897x, matrix 0.952x, sort 0.974x, primes 0.854x,
stdlib 1.047x, threads 1.069x — stdlib/threads still slower
than C, honestly (generic std inline + thread noise). Compile
fib single-binary ~6.7ms vs gcc ~85ms (~12x faster compile);
stage1 self single-binary ~218ms.

Step26 ARM64+Wasm backends (2026-12-18): subset compiler in stage1
single binary, --target/--lokkho/--লক্ষ্য arm64|wasm trilingual CLI.
395 tests, stage2==stage3 ELF+asm byte-identical. Wasm examples
target_{en,bn,banglish} run under node main=42; ARM64 asm
clang-assembles + ld.lld links, e_machine=183 (no qemu on dev VM,
ARM not run-verified). Target compile ~1ms for the example.
Bench single run: 6-bench geomean stage0 0.953x, stage1 0.976x vs
gcc-O2 (stdlib 1.066x/1.102x, threads 1.006x/1.070x still slower,
honestly); compile fib single-binary 6.9ms vs gcc 85.1ms; stage1
self single-binary 242ms (backend code added). Fn cap raised
256->512 in both compilers (stage1 source passed 256 fns).
Honest limits: target subset only (no struct/enum/string/std/
unsafe/borrow check), ARM emits asm text not ELF, Wasm exports
main only, no memory/imports.

Step27 fuzz + spec freeze draft (2026-12-18): deterministic fuzz gate
tests/fuzz.sh (structured adversarial + seeded token soup + seed-file
mutations; oracle: compiler exits 0/1 only, never signal/hang/trap,
accepted asm must assemble; stage0+stage1+ARM64/Wasm targets).
Bounded 200-iteration gate wired into tests/run.sh; deeper runs:
sh tests/fuzz.sh 1500 <seed>. First runs found real bugs, all fixed
in both compilers with trilingual diagnostics: (1) deep nesting
segfaulted stage1 (paren/unary/Some) and stage0 (block/if/while) --
parse depth limit 256 now, clean "nesting too deep" error; backend
be_expr/be_block/be_unary same guard. (2) Integer literal past i64
max trapped stage1 (101) and silently wrapped stage0 -- now a
compile error in both (Bangla digits too), lookahead scanners
saturate instead of trapping. (3) Stage1 emitted invalid
cmpq/addq/subq $imm64 for big constants in condition/accumulator
paths (asm did not assemble) -- big const now takes the generic
movabs path; regression tests/cases/big_const_cmp.prr +
tests/reject/literal_range.prr. LANGUAGE.md spec freeze draft +
STABILITY.md policy added (draft, owner ratification pending;
freeze gaps listed honestly, incl. break/continue existing only in
the target subset). 399 tests, stage2==stage3 byte-identical.
Bench single run: 6-bench geomean stage0 0.963x, stage1 1.000x vs
gcc-O2 (sort 1.059x stage0, stdlib 1.194x stage1, threads
1.033x/1.075x this run -- VM noise, still not uniformly <=1.00,
honestly); compile fib single-binary 6.8ms vs gcc 85.5ms; stage1
self single-binary 244ms. Fuzz gate adds ~5s to tests/run.sh.

Step28 LSP/docs: pirbaba lsp/bhasha-server/ভাষা-সার্ভার in single
binary (diagnostics via child self-check, trilingual hover/
completion), VSCode extension, docs/guide EN/BN/Banglish.
402 tests, stage2==stage3 byte-identical (suite).
Bench single run: 6-bench geomean stage0 0.947x, stage1 0.983x vs
gcc-O2 (stdlib 1.024x/1.093x, threads 1.025x/1.077x this run --
VM noise, not uniformly <=1.00, honestly); compile fib
single-binary 6.7ms vs gcc 87.3ms; stage1 self single-binary 257ms.

Step29 closures + async/await (2026-12-18): closure literals with
scalar by-copy capture, fn values, async fn lazy Future, await,
block_on, spawn_task (thread-backed Task), ready/sleep/yield —
trilingual 1:1:1 both compilers, type/move checked. 434 tests,
stage2==stage3 ELF+asm byte-identical. New bench/async (200k
closure indirect calls + 50 spawn/join vs C fn-pointer + pthread):
stage0 0.997x, stage1 0.827x vs gcc-O2 this run. 7-bench geomean
single run: stage0 0.993x, stage1 0.977x (matrix/stdlib/threads
>1.0x this run — VM noise, not uniformly <=1.00, honestly);
compile fib single-binary 7.5ms vs gcc 85.3ms; stage1 self
single-binary 354ms (compiler grew). Honest executor: lazy future
runs on awaiting thread, sleep blocks it, await Task joins; no
stackless state machine/cancellation/waker/select; capture scalar
by-copy only; env/task arena never freed.

Release v0.5.0 (2026-12-18): VERSION bumped 0.4.0 -> 0.5.0
(VERSION, pirbaba.toml, README, LANGUAGE/STABILITY, VSCode
extension, stage1 CLI/LSP strings). 434 tests,
stage2==stage3 ELF+asm byte-identical. Bench median of 3 full
runs (each median-of-21, spawn included), per-bench median
ratios vs gcc-O2 (fib/matrix/sort/primes/stdlib/threads/async):
stage0 0.877/0.942/1.002/0.829/1.063/1.045/0.865, geomean of
medians 0.942x; stage1 0.942/0.909/0.978/0.854/1.158/1.056/
0.716, geomean of medians 0.935x. Sort/stdlib/threads remain
at or slower than C on median, honestly; VM noise is large
(one stage1 matrix run measured 0.458x). Compile fib
single-binary median 7.7ms vs gcc 87.7ms (~11x faster compile);
stage1 self single-binary median 354ms.

Step30 speed gap (2026-12-18): generic fn inline marker
(inline/shorashori/সরাসরি) both compilers, hot Vec/Map generics
marked trilingual, generic + ref-simple direct-arg inline paths,
builtin const-index displacement, cast unwrap in direct args,
dead-result atomic_add -> lock addq $delta (used result keeps
lock xadd), closure 1-arg direct, spawn_task ctl/stack cache,
thread_join pause-spin before yield, thread spawn single
mmap (ctl page + 256KiB stack), binop/cond RHS index-load via
r15 temp instead of push/pop. 442 tests, stage2==stage3
ELF+asm byte-identical. Bench median of 3 full runs (each
median-of-21, spawn included), per-bench median ratios vs
gcc-O2 (fib/matrix/sort/primes/stdlib/threads/async): stage0
0.965/0.910/0.976/0.840/0.972/0.989/0.773, geomean of medians
0.915x; stage1 0.930/0.899/0.897/0.850/0.950/0.963/0.899,
geomean of medians 0.912x. All benches <=1.00 on median-of-3
both stages this measurement; VM noise remains large and
single runs still cross 1.00 (e.g. stage0 fib 1.145x and
threads 1.011x in individual runs of the same set), honestly.
Compile fib single-binary median 7.3ms vs gcc 85.7ms; stage1
self single-binary median 364ms.

Step31 Windows/macOS (2026-12-18): subset backend now also emits
x86-64 machine code wrapped as PE32+ (`--target windows`, kernel32
ExitProcess import, default a.exe) and Mach-O 64 (`--target
macos`, LC_MAIN + dyld/libSystem, exit syscall), trilingual CLI
(--lokkho/--লক্ষ্য, aliases win64/pe/darwin/mach-o). 450 tests,
stage2==stage3 ELF+asm byte-identical (suite). Header-verified in
tests/run.sh for target_{en,bn,banglish} (MZ/PE/machine 0x8664/
PE32+ magic + objdump import parse; Mach-O magic/cpu/filetype +
__TEXT/dyld/libSystem strings); emitted x86-64 code extracted and
run on the dev VM during development (ops/loop program exit 42,
after fixing negative disp32 encoding and a shift reg encoding).
NOT run on Windows or macOS -- no run claim. Target compile
examples/target_en.prr avg of 21: windows 876us, macos 702us
(arm64 875us, wasm 666us); output sizes 1536B PE, 775B Mach-O.
Bench single run this step: stage0 ratios fib/matrix/sort/primes/
stdlib/threads/async 0.904/0.899/1.004/0.842/0.970/2.132/0.822,
geomean 1.022 (threads stage0 run contended -- stage1 threads
1.042 in same script, honestly not uniformly <=1.00); stage1
geomean 0.923. Compile fib single-binary 7.2ms vs gcc 86.5ms;
stage1 self single-binary 380ms.

Step32 1.0 gate audit (2026-12-18): break/continue
(break/thamo/থামো, continue/choluk/চলুক) in main language both
compilers, conformance suite tests/conformance.sh, GATE_1_0.md
verdict NOT_READY. 467 tests, stage2==stage3 asm+ELF
byte-identical; conformance deep fuzz 3878 compiler runs 0 bad
(seed 424242). Bench median of 3 full runs (each median-of-21),
per-bench median ratios vs gcc-O2
(fib/matrix/sort/primes/stdlib/threads/async): stage0
0.964/0.857/0.912/0.856/0.975/1.053/0.708, geomean of medians
0.897x; stage1 0.948/0.907/0.944/0.856/1.011/0.969/0.745,
geomean of medians 0.908x. Threads (stage0) and stdlib (stage1)
remain above 1.00 on median this measurement, honestly; single
runs cross 1.00 more often (VM noise). Compile fib single-binary
median 7.5ms vs gcc 86.2ms; stage1 self single-binary median
394ms. LSP hover back-scan infinite loop fixed (pre-existing).

Step33 gap-fix (2026-12-18): &bool/&mut bool both compilers, std
net (blocking TCP/IPv4), fmt brace-depth reindenter, mutex owner
enforcement; fixed stage1 _start thread-exit (60) -> exit_group
(231) async exit-code race found by suite flake (also present at
step32 HEAD). 497 tests, stage2==stage3 asm+ELF byte-identical.
Bench median of 3 full runs (each median-of-21), per-bench median
ratios vs gcc-O2 (fib/matrix/sort/primes/stdlib/threads/async):
stage0 0.640/0.893/1.272/0.945/1.115/1.117/0.643, geomean of
medians 0.918x; stage1 1.028/0.985/0.732/0.846/0.722/1.005/1.008,
geomean of medians 0.895x. VM was heavily CPU-throttled during
this measurement (gcc fib compile median 392ms vs ~86ms normal;
individual ratios swung 0.14-6.60), so per-bench >1.00 medians
(sort/stdlib/threads stage0, fib/threads/async stage1) are not
comparable to step32's quieter run -- geomean only, honestly.
Compile fib single-binary median 27.0ms vs gcc 391.7ms under the
same throttling; stage1 self single-binary median 1687ms.

Step34 struct return (2026-12-18): struct by-value return both
compilers, sret pointer unified in %r10 with stage0 enum sret
(caller lea temp,%r10 after arg pops; callee spills %r10 before
param spill; return copy before defers; fallthrough zero-fill;
main/wrong/scalar/decl-mismatch rejects; generic/method/assoc/dyn).
Also fixed stage0 enum-sret 5+param %r10 clobber and method/dyn
missing sret lea, and stage1 own-assembler "lea - 8(%rbp)" disp
parse. 514 tests, stage2==stage3 asm+ELF byte-identical. Bench
single full run (median-of-21 per bench, VM contended): stage0
ratios fib/matrix/sort/primes/stdlib/threads/async
0.973/0.944/1.080/0.834/1.015/1.158/0.612, geomean 0.928x;
stage1 geomean 0.922x. Compile fib single-binary 8.0ms vs gcc
89.5ms; stage1 self single-binary 406ms. Struct-return codegen
adds no cost to non-struct-return benches (no sret lea/spill
emitted); per-bench >1.00 (sort/stdlib/threads stage0) is the
same VM-noise pattern as step33, honestly not uniformly <=1.00.

Step35 private fields (2026-12-18): `priv`/`gopon`/`গোপন` struct
fields, file-origin seal in both compilers (literal/read/write/
borrow from another file = trilingual compile error; inline/
generic/closure/trait-default bodies keep defining-file origin).
Std owner fields sealed (Vec/Map/String/Box/Thread/Atomic/Mutex/
Channel/Tcp*) with trilingual constructors; `thread_wrap(ctl)` raw
handle bridge remains. Also fixed stage1 turbofish-after-instance
fn-value misparse (`vec_new::<T>()` second instantiation) and
stage0 find_member rdx clobber. 536 tests, stage2==stage3 asm+ELF
byte-identical. Bench two full runs (median-of-21 per bench): run1
stage0 geomean 0.997x (fib 1.333 outlier), stage1 0.938x; run2 all
benches <=1.00 both stages, stage0 geomean 0.906x, stage1 0.936x.
Compile fib single-binary 7.3ms vs gcc 85.8ms; stage1 self
single-binary 403ms. Privacy is compile-time only; constructor
migration shows no runtime regression beyond VM noise.

Step36 Drop + allocator free/reuse (2026-12-18): compiler-known
Drop/FeleDao/ফেলেদাও in both compilers (scope-exit drop LIFO with
defer, fields after own drop, overwrite drops old, forget
suppresses), std owners drop (Vec/Map template impl), allocator
header+free-list reuse zeroed, small-block 256 KiB chunk bump,
large direct brk + extend, large top shrink, grow frees old.
565 tests, stage2==stage3 asm+ELF byte-identical. Bench three
full runs (median-of-21 per bench, process spawn included):
run1 ratios stage0 fib/matrix/sort/primes/stdlib/threads/async
0.964/0.869/0.954/0.861/0.981/1.070/0.839 geomean 0.931x,
stage1 geomean 0.942x (stdlib 1.020, threads 1.137);
run2 stage0 geomean 0.963x (stdlib 1.052, threads 1.062),
stage1 0.919x (stdlib 1.017);
run3 stage0 all <=1.00 geomean 0.935x, stage1 0.968x
(threads 1.101, async 1.059). Per-bench >1.00 crossings are the
same VM-noise pattern as step33-35, honestly not uniformly
<=1.00. Compile fib single-binary 7.5-7.8ms vs gcc 85.9-87.7ms;
stage1 self single-binary 420-433ms. Allocator micro (1M pairs,
64 B): alloc+free ~79ms, alloc-only chunk bump ~103ms (was
~1302ms arena brk-per-alloc), glibc malloc/free ~1ms -- spinlock
+ zeroing + no tcache, honestly slower than glibc.

Step37 borrow CFG (2026-12-18): CFG snapshot/join borrow/move
state (if/match/while+break/continue), partial-move field mask,
call-arg pinning + &mut transfer, dangling scope-depth, block-exit
holder release, both compilers. Checker-only: stage0 output
byte-identical on all previously-compiling examples/cases and
stage1 source. 600 tests (13 new rejects x2 compilers, cfg
trilingual x stage0/stage1/single-binary), stage2==stage3 asm+ELF
byte-identical. Bench two full runs (median-of-21 per bench):
run1 ratios stage0 fib/matrix/sort/primes/stdlib/threads/async
1.001/0.944/1.066/0.836/1.055/1.115/0.788 geomean 0.965x,
stage1 geomean 0.924x; run2 stage0 geomean 0.970x (stdlib 1.078,
async 1.048), stage1 0.947x (threads 1.038, async 1.075).
Per-bench >1.00 crossings are the same VM-noise pattern as
step33-36, honestly not uniformly <=1.00; checker change adds no
runtime code. Compile fib single-binary 7.9-8.2ms vs gcc 89.2ms;
stage1 self single-binary 484-488ms (was 420-433ms step36;
compiler source +~950 lines and O(vars) snapshot per CFG
construct).

Step38 float (2026-12-18): f64/doshomik64/দশমিক৬৪ IEEE-754
binary64 in both compilers (SSE add/sub/mul/div/ucomisd,
compile-time literal bits, cast saturating, print/parse std).
Bench set grows 7 -> 8 (series break): new bench/float scalar
kernel (2M iterations, s += x*x - x/3) vs gcc -O2 without
fast-math. Two full runs (median-of-21 per bench): run1 ratios
stage0 fib/matrix/sort/primes/stdlib/threads/async/float
0.915/0.715/0.976/0.836/1.054/2.176/1.039/3.378 geomean
1.200, stage1 geomean 1.099 (float 3.570); run2 stage0
0.948/0.885/0.999/0.840/1.033/0.989/0.850/3.445 geomean
1.098, stage1 1.063 (float 3.409). Honest gap: scalar float
is ~3.4x slower than C -- bits live in GPRs (internal ABI),
every op round-trips GPR<->xmm and the accumulation chain is
latency-bound, while C keeps values in xmm registers. The
7-bench geomean without float stays ~0.92-0.95x; with float
it is above 1.00 until xmm-resident allocation lands.
Compile fib single-binary 7.9-8.2ms vs gcc 85.2-87.1ms;
stage1 self single-binary 514-524ms (was 484-488ms step37;
float code in both compilers + stage1 source growth).
621 tests, stage2==stage3 asm+ELF byte-identical.

Step39 generic methods/associated types/supertraits/enum impls
(2026-12-18): both compilers, trilingual; checker/codegen for
new forms only, no runtime change to existing benches. Two full
runs (median-of-21 per bench): run1 ratios stage0
fib/matrix/sort/primes/stdlib/threads/async/float
0.967/0.908/0.903/0.852/1.046/0.964/0.833/3.421 geomean
1.086x, stage1 geomean 1.062x (float 3.320); run2 stage0
0.965/0.909/0.871/0.846/1.051/0.990/0.820/3.413 geomean
1.082x, stage1 1.098x (float 3.454). 7-bench geomean without
float: stage0 0.922/0.918x, stage1 0.903/0.932x; stdlib
stage0 crosses 1.00 in both runs (1.046/1.051x), other
per-bench crossings are VM noise. Float remains ~3.4x slower
than C (step38 GPR-resident gap), so the 8-bench geomean
stays above 1.00 until xmm-resident allocation. Compile fib
single-binary 8.0-8.5ms vs gcc 87.1-87.4ms; stage1 self
single-binary 584-585ms (was 514-524ms step38; compiler
source growth from step39 in both compilers).
660 tests, stage2==stage3 asm+ELF byte-identical.

Step40 float xmm speed (2026-12-18): f64 locals/params are
xmm8-xmm15 resident in both compilers (up to 8; borrowed or
method-receiver f64 vars and the 9th+ live f64 fall back to a
stack slot), destination-directed float expressions (bench
accumulators update in place, alias-unsafe assignments go via
scratch), direct xmm RHS operands, fused NaN-exact float
compare branches, caller-save xmm spill around user calls.
Internal ABI unchanged (f64 bits in GPRs at call/return).
Borrow-in-loop write visibility fixed for f64 (borrowed vars
get a memory home before allocation). Two full runs
(median-of-21 per bench): run1 ratios stage0
fib/matrix/sort/primes/stdlib/threads/async/float
0.940/0.906/1.005/0.843/0.997/0.995/0.675/0.903 geomean
0.901x, stage1 geomean 0.934x (float 0.945, threads 1.112);
run2 stage0 0.917/0.865/0.964/0.848/1.041/1.125/0.964/0.927
geomean 0.953x, stage1 geomean 0.906x (float 0.938).
Float bench: 3.42/3.41x (step39 stage0) -> 0.903/0.927x;
stage1 3.32/3.45x -> 0.945/0.938x. Per-bench crossings above
1.00 remain in some runs (sort/stdlib/threads, VM noise);
single runs can still cross 1.00. Compile fib single-binary
8.2-8.3ms vs gcc 86.6-88.0ms; stage1 self single-binary
620-623ms (was 584-585ms step39; xmm codegen in both
compilers + stage1 source growth).
671 tests, stage2==stage3 asm+ELF byte-identical.

Step41 raw pointers (2026-12-18): *mut T / *const T
(const/sthir/স্থির) both compilers, trilingual; unsafe-only
deref/arith/cast, Copy, no borrow tracking. Checker/codegen
for new forms only; no runtime change to existing benches.
Two full runs (median-of-21 per bench): run1 ratios stage0
fib/matrix/sort/primes/stdlib/threads/async/float
0.927/0.894/0.973/0.839/1.034/1.034/0.904/0.938 geomean
0.941x, stage1 geomean 0.913x; run2 stage0
0.947/0.943/0.957/0.860/1.022/1.031/0.805/0.944 geomean
0.936x, stage1 geomean 0.907x. Per-bench crossings above
1.00 remain (stdlib/threads stage0 both runs, VM noise);
single runs can still cross 1.00. Compile fib single-binary
8.1-8.2ms vs gcc 84.6-85.2ms; stage1 self single-binary
645-650ms (was 620-623ms step40; raw-pointer code in both
compilers + stage1 source growth).
700 tests, stage2==stage3 asm+ELF byte-identical.

Step42 stackless async (2026-12-18): poll/waker executor +
heap state machines in both compilers, trilingual. Semantic
change in the async bench: spawn_task no longer creates a
thread (executor task on the driving thread), while bench/async.c
still does 50x pthread_create/join sequentially, so the async
ratio drop is mostly the removed thread cost, not pure codegen.
Two full runs (median-of-21 per bench): run1 ratios stage0
fib/matrix/sort/primes/stdlib/threads/async/float
0.956/0.879/0.945/0.836/1.004/1.007/0.480/0.946 geomean
0.862x, stage1 geomean 0.873x (async 0.468); run2 stage0
0.904/0.905/0.932/0.842/1.077/0.978/0.549/0.957 geomean
0.879x, stage1 0.870x (async 0.510). Async bench was
0.904/0.805x stage0 at step41 (thread-backed). Per-bench
crossings above 1.00 remain (stdlib/threads, VM noise);
single runs can still cross 1.00. Compile fib single-binary
8.0-8.2ms vs gcc 84.0-84.3ms; stage1 self single-binary
627-633ms (was 645-650ms step41, VM noise; executor code in
both compilers).
713 tests, stage2==stage3 asm+ELF byte-identical.

Step43 package registry (2026-12-18): deps + lockfile + local
registry (add/fetch/publish/update trilingual, sha256 tree
checksums, vendor fetch, auto-fetch on build; vendor module
resolution in both compilers; fn cap 512 -> 1024 both
compilers). CLI-only change, no codegen change to existing
benches. Two full runs (median-of-21 per bench): run1 ratios
stage0 fib/matrix/sort/primes/stdlib/threads/async/float
0.931/1.030/0.957/0.850/1.008/1.031/0.431/0.941 geomean
0.870x, stage1 geomean 0.851x; run2 stage0
0.920/0.865/0.949/0.858/1.043/1.097/0.537/0.942 geomean
0.885x, stage1 geomean 0.879x. Per-bench crossings above
1.00 remain (stdlib/threads, VM noise); single runs can
still cross 1.00. Compile fib single-binary 7.9-8.0ms vs
gcc 84.6-84.8ms; stage1 self single-binary 676-677ms (was
627-633ms step42; registry code in stage1 source).
723 tests, stage2==stage3 asm+ELF byte-identical.

Step44 proof (2026-12-19): CFG loan liveness + disjoint-field
borrows + conditional-move drop flag + SOUNDNESS.md, both
compilers. Borrow checking is compile-time; drop flag adds one
movq/cmpq per droppable local registration/move/scope-exit, no
bench uses droppable locals in hot paths. Two full runs
(median-of-21 per bench): run1 stage1 ratios
fib/matrix/sort/primes/stdlib/threads/async/float
0.970/0.914/0.902/0.859/0.987/1.006/0.706/0.932 geomean
0.904x; run2 stage0 0.918/0.882/0.951/0.853/1.062/0.988/
0.434/0.944 geomean 0.854x, stage1 geomean 0.845x. Per-bench
crossings above 1.00 remain (stdlib/threads, VM noise; async
ratio swings with thread cost in the C bench). Compile fib
single-binary 7.9-8.1ms vs gcc 85.3-86.3ms; stage1 self
single-binary 726-733ms (was 676-677ms step43; liveness code
in stage1 source).
738 tests, stage2==stage3 asm+ELF byte-identical, conformance
(suite + deep fuzz + surface) passed.

Step45 inline bug (2026-12-19): stage1 idir shadow scan fixed
(identifier-end scan jumped to arg end, so a general inline arg
mentioning a callee param name, e.g. lv_byte(g, i + n), read the
unassigned inline param instead of the caller variable; stage0
scan was already correct). Step44 workarounds removed: 12
no-inline padding comments deleted and lv_ident_len restored to
nested is_ident_byte(lv_byte(..)), so the small helpers inline
again. Two full runs (median-of-21 per bench): run1 ratios stage0
fib/matrix/sort/primes/stdlib/threads/async/float
0.900/0.904/0.955/0.827/1.029/1.008/0.505/0.949 geomean
0.867x, stage1 geomean 0.898x; run2 stage0
0.911/0.920/0.904/0.838/1.047/1.021/0.488/0.960 geomean
0.866x, stage1 geomean 0.876x. Per-bench crossings above 1.00
remain (stdlib/threads, VM noise). Compile fib single-binary
8.1-8.2ms vs gcc 84.8-86.4ms; stage1 self single-binary
749-759ms (was 726-733ms step44; helpers inline again in the
compiler itself, more expansion work despite smaller source).
749 tests, stage2==stage3 asm+ELF byte-identical.

Step46 language+safety parity (2026-12-19): macros/derive/cfg/pub/
rename/const, tuple/slice/char/f32/int widths/SIMD, const generics/
GAT/HRTB/guards/or-patterns/let-else/?/iterator, Polonius-style
origins/lifetimes/Send-Sync-Unpin/Pin/variance/drop-check, panic
unwind + miri interpreter; both compilers, trilingual. Two full
bench runs (median-of-21) on a throttled VM (gcc fib compile swung
84.9-126.5ms vs usual ~85ms, so ratios are noisy): run1 geomean
stage0 0.968x, stage1 0.874x; run2 stage0 0.978x, stage1 1.040x
(sort/stdlib outliers 2.12/1.97 in run2). Per-bench crossings
above 1.00 remain (stdlib/threads, VM noise); no per-bench claim.
Compile fib single-binary 9.8-18.4ms vs gcc 84.9-126.5ms.
Self-compile regression found and fixed in-step: assembler label
hash (32749 slots, 35169 labels) collapsed; table enlarged to
262144 + frontend string-compare prefilters. Stage1 self
single-binary median 3.62s -> ~0.96-1.32s wall (0.84s CPU) despite
larger source (1.27MB). 969 tests, stage2==stage3 asm+ELF
byte-identical.

Step47 std/ecosystem+tooling (2026-12-19): async cancel/select,
UDP/DNS-A/TLS record+hello probe (session fail-closed), plain-HTTP
registry + HMAC-SHA256 signing + yank/unyank, FFI extern "C"
import/export with cc link route, per-function DWARF5 debug,
whole-program build cache, lint, doc gen; stage0 constant-compare
fold bug fixed (true == false folded true: operator dispatch
clobbered the value-compare flags). Integration cap fixes: fn table
1024->2048 (stage1 1792), gen_bounds 512->2048 entries (std fn
count past 512 corrupted adjacent bound tables, breaking
use-std + impl), struct/enum 128->256, impl 64->128, method
256->512, trait 32->64 (stage0; stage1 trait table layout still
caps at 32). Two full bench runs (median-of-21, throttled VM, gcc
fib compile 116-123ms vs usual ~85ms): run1 stage0 ratios
fib/matrix/sort/primes/stdlib/threads/async/float
0.898/0.957/0.834/0.906/1.269/1.032/0.644/0.970 geomean 0.924x,
stage1 geomean 0.889x; run2 stage0
0.928/0.997/0.927/0.865/1.201/1.021/0.564/0.933 geomean 0.912x,
stage1 geomean 0.901x. Per-bench crossings above 1.00 remain
(stdlib/threads, VM noise); no per-bench claim. Compile fib
single-binary 9.2-9.7ms (--no-cache; bench.sh now passes it so the
new build cache cannot skew compile medians) vs gcc 116-123ms.
Stage1 self single-binary 1.25-1.30s (source 1.43MB with
registry/tooling/FFI CLI). 1059 tests, stage2==stage3 asm+ELF
byte-identical.

Release v0.6.0 (2026-12-19): VERSION bumped 0.5.0 -> 0.6.0
(steps 33-47: struct return, private fields, Drop, borrow CFG +
loan liveness, f64 + xmm speed, generic methods/assoc/supertraits,
raw pointers, stackless async, local+HTTP registry, language
parity, safety parity, std/ecosystem/tooling/FFI). Suite 1059/1059,
stage2==stage3 asm+ELF byte-identical (release script self-host
check). Bench numbers are the step47 entry above (throttled VM,
geomean stage0 0.912-0.924x, stage1 0.889-0.901x; stdlib/threads
per-bench crossings above 1.00 remain, no per-bench claim).
NOT 1.0: GATE_1_0.md verdict stays NOT_READY (owner ratification
of LANGUAGE/STABILITY outstanding, target run-verification
outstanding).

Step48 slice E stdlib/threads speed (2026-12-19, branch
step48-speed): general signed magic div/mod-by-constant for
unknown-sign LHS (both compilers; previously idiv unless interval
analysis proved [0,2^31); Mp=2^63 divisor falls back to idiv),
chunked memcpy for const len<=16 (head/tail word/dword/qword;
snapshot semantics for overlapping len<=16, was byte smear; own
assembler gained movl + word registers), loop-head .p2align 4,
emit peepholes (adjacent push/pop -> mov/nothing, redundant
mov %A,%B, slot store/load roundtrip on last line), std field
caching in vec_push/vec_at/map_put/map_get/string_push_str
(EN/BN/Banglish 1:1:1), map initial cap 16->64, alloc reused-block
zeroing unrolled x8, thread control+stack block cache (joined
blocks reused, cap 8 blocks ~2.1MiB retained, excess munmapped).
No check weakened: bounds/overflow traps unchanged.
Measured interleaved median-of-21 (spawn included) vs gcc -O2 on
a contended VM (sibling step48 slices running, load 1.3-3.1,
1.5 CPU quota; ratios swing run to run, no per-run claim):
stdlib stage0 1.03-1.19x, stage1 0.98-1.15x across runs (step47
sequential: 1.20-1.27x); same-load A/B vs pristine 472e97b6
binaries: stdlib new/old stage0 0.915-0.916x, stage1
0.904-0.925x. Threads stage0 0.86-1.04x, stage1 0.88-1.05x
(4 threads on 1.5 CPU: contention-dominated, median crosses
1.00 both ways). Official bench.sh one run under load 2.63:
geomean stage0 0.904x, stage1 0.881x; stdlib 1.095/1.256,
threads 1.205/0.862 (sequential, later stage1 stdlib measured
under heavier load). Honest limit: stdlib median is NOT
reliably <=1.00 yet on this VM; remaining gap is scalar
inline-call/field codegen vs gcc tight loops + vectorized sum,
partly offset by ~0.48ms lower process startup. 1062 tests
(1059 + speed48 EN/BN/Banglish), stage2==stage3 asm+ELF
byte-identical.

Step48 speed round2 (2026-12-19, branch step48-speed2): inline
ref params take registers (loop-borrow name demotion no longer
spills a param shadowed by a caller var of the same name; no &&T
exists so the param slot is never borrowed), scalar field =
simple RHS direct store (const/var/field, imm32-guarded; stage1
duplicate store removed), generic general inline args direct
(unify binds/checks at assign; vec_push/map_put arg expressions
no longer push/pop), &str literal/bare-var direct inline args
(string_push_str; arg-split string scan fixed in stage1),
dead-let register reclaim + dead store elision, load8/store8/
load64/store64 direct addressing (reg base/index, byte regs,
own assembler gained movb), trap-if peephole (jcc .Lelse /
jmp .Ltrap101 / [mov %rax,X] / .Lelse: -> inverted jcc
.Ltrap101; trap check preserved exactly), bare ref-param hot
alias (atomic bump), cast interval preservation + div/mod-by-
const identity when |lhs| < divisor is proven (map hash).
No bench workload change, no check weakened: bounds/overflow/
borrow/type checks unchanged, runtime traps still exit 101.
Measured median-of-21, spawn included, load ~1.0-1.2:
official bench.sh run1 geomean stage0 0.837x stage1 0.871x,
stdlib 0.978/0.991, threads 1.013/1.002; run2 geomean
0.861/0.864, stdlib 0.930/0.941, threads 1.038/0.963.
Interleaved median-of-21 x2: stdlib stage0 0.952/0.958,
stage1 0.962/0.959; threads stage0 0.994/1.017, stage1
1.010/1.015. Stdlib is now <=1.00 both stages in every run
above (was 1.040/1.110 at round start). Threads is NOT
reliably <=1.00: 4 threads on 1.5 CPU quota, contention-
dominated, median crosses 1.00 both ways; gcc also unrolls
the atomic loop x2 with rip-relative lock addq and no pointer
load, Pirbaba loads the Atomic data pointer each iteration.
Remaining stdlib limit: vec_at sum loop is scalar bounds-
checked vs gcc vectorized sum, offset by push/string/map
gains and lower startup. 1137 tests (1128 + speed48/speed48b
EN/BN/Banglish stage1 + speed48b stage0), stage2==stage3
byte-identical (suite bootstrap check).

Step48 integration final (2026-12-19, main a06c3d8c + this entry):
all five slices merged (Polonius finite model checker, closure
composite/ref/move capture, registry HTTPS/auth/owners, async
deep cancel + select3/4 + drop-cancel, speed rounds 1-2) plus
integration renumbering (select3/4 kw106/107 + builtin 55/56,
fat-drop cleanup kind 3 vs cap-nodrop skip kind 2). Suite
1137/1137, stage2==stage3 asm+ELF byte-identical, conformance
passed (suite + deep fuzz + surface, pre-speed2 merge; suite
re-run post-merge). Final bench.sh median-of-21 vs gcc -O2:
stage0 ratios fib/matrix/sort/primes/stdlib/threads/async/float
0.930/0.888/0.940/0.867/0.996/0.768/0.416/0.942, geomean
0.819x; stage1 0.969/0.910/0.940/0.856/0.954/1.002/0.507/
0.955, geomean 0.870x. Stdlib <=1.00 both stages in this and
round2 runs; threads stage1 1.002 in this run and crosses
1.00 both ways across runs (contention, 4 threads / 1.5 CPU)
-- not reliably <=1.00, no per-bench/per-run claim. Compile
fib single-binary 10.1ms vs gcc 83.9ms; stage1 self
single-binary 978ms. 1.0 verdict NOT_READY unchanged.

Step49 native TLS 1.3 (2026-12-19): std + registry HTTPS client
in Pirbaba (std/crypto.prr + x509.prr + tls_core.prr,
spliced into std/net and stage1 registry; external curl
transport removed). One suite TLS_CHACHA20_POLY1305_SHA256 +
X25519, HKDF key schedule, RSA-PSS/ECDSA CertificateVerify,
X.509 chain/hostname/validity vs system/explicit CA. Suite
1152 tests (1137 + tls49 EN/BN/Banglish stage0+stage1+
single-binary, https native publish/deny/hostname-fetch/
CA-error, std RSA-chain + EC-leaf handshake stage0+stage1,
BN/Banglish handshake), stage2==stage3 ELF byte-identical.
bench.sh median-of-21 vs gcc -O2: stage0 ratios
0.938/0.864/0.931/0.853/1.016/0.972/0.523/0.937 geomean
0.864x; stage1 1.026/0.913/0.897/0.848/0.968/0.931/0.467/
0.935 geomean 0.853x. Per-bench crossings above 1.00 remain
(stage0 stdlib 1.016, stage1 fib 1.026 this run; VM noise,
no per-bench claim). Compile fib single-binary 10.4ms vs
gcc 82.9ms; stage1 self single-binary 1147ms (TLS source
spliced in, was 978ms step48); pirbaba binary 1478656
bytes. TLS handshake+HTTP GET vs local Node RSA-2048
self-signed server: 42-53ms per run incl. process spawn
(5 runs). 1.0 verdict NOT_READY unchanged.

Step50 TLS complete + step51 binary libraries (2026-12-19):
TLS 1.3 AES-128/256-GCM + ChaCha20-Poly1305, groups
x25519/secp256r1/secp384r1/x448, HelloRetryRequest, PSK
resumption (binder finished-key derivation fixed), client
certificates, OCSP stapling, IPv6/DNS AAAA; TLS 1.2 six
ECDHE AEAD suites, EMS required. OpenSSL 3.0.13 interop
harness tests/tls_interop.js: 25/25 scenarios pass with
stage0-built client and 25/25 with stage1-built client
(HRR + resumption observed, wrong-CA/downgrade rejected).
Binary reusable libraries: publish --prebuilt stores
.prlib (META/IFACE/SYMS/OBJ, footer SHA-256); fetch/build
verifies checksum/ABI/target/source-checksum/compiler,
links prebuilt OBJ without recompiling library source,
mismatch falls back to source (suite: no-rebuild proof with
broken vendor source, tamper/missing fallback, never/always,
ineligible surface source-only). bench.sh median-of-21 vs
gcc -O2: stage0 ratios 0.895/0.889/0.963/0.870/0.971/
0.977/0.484/0.947 geomean 0.857x; stage1 1.013/0.888/
0.969/0.873/0.949/1.092/0.497/0.916 geomean 0.880x.
Per-bench crossings remain (stage1 fib 1.013, threads
1.092 this run; contention/VM noise, no per-bench claim).
Compile fib single-binary 10.2ms vs gcc 84.1ms; stage1
self single-binary 1324ms (TLS+prebuilt source spliced);
pirbaba binary 1712128 bytes. 1.0 verdict NOT_READY.

Step52 binary Phase B (2026-12-19): own ET_REL emitter +
linker (no cc for --obj/--link *.o/prebuilt), generics/
struct/enum/trait prebuilt partition, lockfile prebuilt
pin + external HMAC artifact signature, HTTP registry
prebuilt publish/download/add-to-existing tested. Suite
1194/1194, stage2==stage3 asm+ELF byte-identical, fuzz
gate in suite. bench.sh median-of-21 vs gcc -O2 (VM
throttled this run: gcc fib compile 117.5ms vs ~84ms in
step50/51 run, so absolute compile times inflated):
stage0 ratios fib/matrix/sort/primes/stdlib/threads/
async/float 1.122/0.917/0.933/0.932/0.978/0.997/0.544/
0.939, geomean 0.904x; stage1 0.946/0.861/0.948/0.866/
0.898/0.989/0.589/0.949, geomean 0.871x. Per-bench
crossing remains (stage0 fib 1.122 this run; no
per-bench/per-run claim). Compile fib single-binary
10.6ms vs gcc 117.5ms this run; stage1 self
single-binary 2148ms this run (1324ms step50/51,
throttling + larger stage1 source); pirbaba binary
1806336 bytes. 1.0 verdict NOT_READY unchanged.

Step53 professional naming (2026-12-19): std numbered
modules folded into proper modules (net/tls/crypto/x509,
one TlsClient with options/session/client-cert, public
tls_* 1:1:1, internal crypto_/x509_/tls_core_/net_
prefixes), numbered/step test and design files renamed
by feature (docs/design/), README rewritten as
current-state documentation, step references removed
from public surface and code comments (ledgers keep
history). Behavior change: dns_resolve_a/aaaa now
resolve localhost to 127.0.0.1/::1 like the TLS core.
Suite 1194/1194, stage2==stage3 asm+ELF byte-identical
(in suite). bench.sh median-of-21 vs gcc -O2 (VM
throttled: gcc fib compile 112.0ms): stage0 ratios
fib/matrix/sort/primes/stdlib/threads/async/float
0.874/0.991/0.906/0.826/1.126/1.037/0.492/0.933,
geomean 0.876x; stage1 1.030/0.929/0.929/0.859/0.960/
0.872/0.563/0.946, geomean 0.874x. Per-bench crossings
remain (stdlib/threads/fib this run; no per-bench
claim). Compile fib single-binary 10.4ms vs gcc
112.0ms this run; stage1 self single-binary 3806ms
this run (throttling); pirbaba binary 1806336 bytes.
1.0 verdict NOT_READY unchanged.

Release v0.7.0 (2026-12-19): VERSION bumped 0.6.0 -> 0.7.0
(VERSION, pirbaba.toml, stage1 CLI/LSP/help + prlib compiler
strings, std/prlib.prr, README, LANGUAGE (steps through 53),
STABILITY, VSCode extension, binary-package docs/tests).
Suite 1194/1194, stage2==stage3 asm+ELF byte-identical.
Bench carried from step53 entry above (median-of-21 vs
gcc -O2, throttled VM): geomean stage0 0.876x, stage1
0.874x; per-bench crossings above 1.00 remain, no
per-bench claim. Compile fib single-binary 10.4ms vs
gcc 112.0ms that run. NOT 1.0: GATE_1_0 verdict
NOT_READY, spec ratification owed.

Professional structure (2026-12-19): asm/pirbabac.s split into
compiler/seed/{main,output,lexer,modules,preprocess,borrow,
panic,optimize,types_ext,traits,closures,ffi,prescan,codegen,
data}.s (.include in original order, scripts/build-seed.sh);
stage1/pirbabac1.prr split into compiler/main.prr + 20 named
modules (decls, modules, preprocess, borrow, ownership, types,
optimize, types_ext, closures, codegen, traits, ffi, assembler,
cli, lsp, registry, prebuilt, miri, tooling, targets; use-splice
in original order, compiler/README.md module map, Makefile).
Split at section boundaries without reordering: module bodies
concatenate byte-identical to the single files, and the seed's
generated stage1 assembly is byte-identical to pre-split.
Suite 1194/1194, stage2==stage3 asm+ELF byte-identical (in
suite); tests/polonius.sh gate repaired (step53 rename had
left polonius48 paths; conformance strings updated).
bench.sh median-of-21 vs gcc -O2 (VM throttled: gcc fib
compile 97.5ms): stage1 ratios fib/matrix/sort/primes/
stdlib/threads/async/float 0.988/0.919/0.954/0.877/1.012/
0.898/0.465/0.943, geomean 0.861x; per-bench crossing
remains (stdlib this run; no per-bench claim). Compile fib
single-binary 11.5ms vs gcc 97.5ms this run; stage1 self
single-binary 2883ms this run (throttling). 1.0 verdict
NOT_READY unchanged.

Borrow compiler proof + else-if (2026-12-19): else-if chains
and else + single statement now compile in BOTH compilers
(seed do_if mirrors stage1 parse_stmt fallback; liveness
else-single-statement structural scan both compilers, no
textual fallback). Borrow fact extraction: --borrow-cert /
--dhar-shakkhor / --ধার-স্বাক্ষর writes <output>.borrow-cert
(loan/contains/outlives/invalidate/live/join facts + digest)
from either compiler; tools/borrow_cert_check.prr (compiled
by either compiler) independently re-checks Polonius model
rules (error rule, conflict matrix, join LUB, outlives
closure), negative controls in tests/borrow_cert.sh (48 ok),
wired into suite + conformance. Flag absent: output
unchanged. Suite 1204/1204, stage2==stage3 byte-identical
(in suite). bench.sh median-of-21 vs gcc -O2: stage0 ratios
fib/matrix/sort/primes/stdlib/threads/async/float
0.942/0.925/0.921/0.871/0.989/0.955/0.441/0.940, geomean
0.850x; stage1 1.017/0.867/0.931/0.866/1.004/0.961/0.541/
0.970, geomean 0.880x. Per-bench crossings remain (stage1
fib/stdlib this run; no per-bench claim). Compile fib
single-binary 12.2ms vs gcc 84.3ms; stage1 self
single-binary 1582ms. Certificate is a checked fact trace,
not a compiler proof (SOUNDNESS.md §8); 1.0 verdict
NOT_READY unchanged.

Prebuilt multi-target + Ed25519 signing (2026-12-19): five-target
.prlib publish (x86_64-linux-elf/aarch64-linux/wasm32/
x86_64-windows/x86_64-macos), target-lib library mode,
extract/keygen, Ed25519 public-key signing/verify (legacy HMAC
accepted), per-target lock pins, local+HTTP add-to-existing and
sign-later per target. Suite 1221/1221, stage2==stage3
byte-identical (in suite). bench.sh median-of-21 vs gcc -O2,
spawn included: stage0 ratios fib/matrix/sort/primes/stdlib/
threads/async/float 0.929/0.858/1.003/0.905/1.029/0.908/
0.452/0.940, geomean 0.856x; stage1 1.015/0.905/0.959/0.849/
0.974/0.907/0.555/0.938, geomean 0.875x. Per-bench crossings
remain (stage0 sort/stdlib, stage1 fib this run; no per-bench
or per-run claim). Compile fib single-binary 10.2ms vs gcc
108.5ms; stage1 self single-binary 2017ms (compiler grew:
ed25519 + target library mode + multi-target registry).
Non-native artifacts not run-verified on real ARM/Windows/
macOS hardware; Ed25519 not constant-time; 1.0 verdict
NOT_READY unchanged.

Release v0.8.0 (2026-12-19): VERSION bumped 0.7.0 -> 0.8.0
(professional compiler structure, borrow certificate checker,
prebuilt multi-target + Ed25519 signing). Suite and bench as
recorded in the entries above (1221/1221, geomean stage0 0.856x /
stage1 0.875x median-of-21 vs gcc -O2, per-bench crossings remain,
no per-bench claim). NOT 1.0: GATE_1_0 verdict NOT_READY, spec
ratification owed, non-native targets not run-verified on real
ARM/Windows/macOS hardware, borrow certificate is a checked fact
trace not a compiler proof, Ed25519/TLS private-key operations
not constant-time.

Constant-time crypto hardening (2026-12-19): TLS/Ed25519/RSA/ECDSA
private-key paths moved to source-level fixed-iteration/
arithmetic-select structure (arithmetic byte xor/and instead of
secret-indexed tables; fixed-limb bignum compare/iszero/add/sub/
Montgomery; fixed-width RSA private powmod; EC scalar mul always
double+add+select; X25519/X448 arithmetic cswap; ECDSA fixed
4-attempt RFC 6979 select; Ed25519 fixed-limb field/scalar
selects). tests/constant_time.sh source audit strict: 0 high,
0 med, 5 info findings, 31 guards ok; audit wired into suite,
timing standalone. Suite 1222/1222, stage2==stage3 byte-identical
(asm+ELF, in suite). Timing --quick report (70s, loaded VM):
all 16 timed ops PASS, LEAK=none WARN=none, control ratio
1.006; largest ratio rsa_pkcs1_sign 1.139 (n=3, t=1.9, near the
1.15 LEAK threshold -- noise-level, not proof either way). This is not a machine-checked side-channel
proof: compiler-generated branches, division/modulo timing,
cache, power/EM, speculation and no RSA blinding remain residual.
bench.sh median-of-21 vs gcc -O2, spawn included: stage0 ratios
fib/matrix/sort/primes/stdlib/threads/async/float
0.915/0.956/0.989/0.870/1.078/1.017/0.450/0.954, geomean
0.878x; stage1 1.046/0.891/0.927/0.840/1.008/0.845/0.497/
0.957, geomean 0.858x. Per-bench crossings remain (stage0
stdlib/threads, stage1 fib/stdlib this run; no per-bench or
per-run claim). Compile fib single-binary 9.9ms vs gcc 86.7ms;
stage1 self single-binary 2080ms. 1.0 verdict NOT_READY
unchanged.

Release v0.9.0 (2026-12-19): VERSION bumped 0.8.0 -> 0.9.0
(constant-time crypto hardening). Suite and bench as recorded in
the entry above (1222/1222, geomean stage0 0.878x / stage1 0.858x
median-of-21 vs gcc -O2, per-bench crossings remain, no per-bench
claim). Version sequence continues 0.10, 0.11; this is NOT 1.0:
GATE_1_0 verdict NOT_READY, spec ratification owed, non-native
targets not run-verified on real ARM/Windows/macOS hardware,
borrow certificate is a checked fact trace not a compiler proof,
and constant-time hardening is source-level structure, not a
machine-checked side-channel proof.

0.10 speed slice (2026-12-19): builtin index-pattern direct
addressing in BOTH compilers (load8/store8/load64/store64 with
index var[*2|*4][+/-const] and stack/field base or index, e.g.
map probe load64(keys, i*2+1) now mov/shl/mov instead of
push/pop/imul/jo; addressing arithmetic wraps in unsafe context,
the load/store faults on a wild index as before), stage1 pow2
div/mod-by-const strength reduction + /1,%1 (seed already had
pow2), identity folds (0*x, x*0, x*1, x+-0; seed 0*const),
mul-by-small-const (2,3,4,5,8,9) via lea only when overflow is
interval-proven impossible (jo kept otherwise), std map
load-factor check n >= cap - cap/4 (identical grow point for
cap % 4 == 0, trilingual), thread_join tid spin 2000 -> 64 then
yield (long pause-spin starves the exiting thread under CPU
quota). No bench workload or C baseline change, no bounds/
overflow/borrow check weakened. Inline depth 4 and 6 for fib
measured slower than depth 5 (code size), kept 5. Suite 1297/1297 on the combined tree (1257 + JSON/HTTP 18 +
array-cap 8 + P8 reject 8 + codegen_speed2 EN/BN/Banglish x both stages 6;
speed tree alone 1263/1263),
stage2==stage3 byte-identical (in suite); one earlier suite run
1261/1263 with crypto_en 5s-timeouts under load 9-12, crypto
alone 2.3s exit 42, rerun green.
Measured under sibling-wave load (load 1.5-12, 1.5 CPU quota;
sequential bench.sh ratios swing run to run, no per-bench
claim): bench.sh run1 geomean stage0 0.907x stage1 0.836x
(stage0 fib/matrix/sort/primes/stdlib/threads/async/float
1.124/0.833/1.008/0.943/0.934/0.926/0.597/0.999; stage1
1.104/0.878/0.908/0.650/0.836/1.011/0.493/1.004); run2 geomean
0.959/0.895 (stage0 sort 1.686 and stdlib 1.236 in a load
spike, stage1 fib 1.083 stdlib 1.105); run3 geomean
0.794/0.931 (gcc fib measured in a spike, ratio 0.609 not
credible as a codegen claim). Interleaved median-of-41 (15 for
threads) x2, same binaries vs gcc -O2: geomean stage0
0.809/0.797, stage1 0.819/0.830; per-bench crossings rotate
with noise (stdlib stage0 1.043 then 0.902, fib stage1 0.955
then 1.088, threads stage1 0.905 then 1.009), so per-bench
<=1.00 is NOT reliably proven on this VM. Same-load A/B vs
pre-slice binaries: stdlib new/old stage0 0.93x stage1 0.92x
median; map-heavy variant (100x 2000 put/get) stage0
59.1->30.4ms, stage1 22.4->17.3ms median. Compile fib
single-binary 10.1-13.9ms vs gcc 131-197ms across runs (load);
stage1 self single-binary 2.29-2.79s. Remaining limits:
vec_at sum loop scalar bounds-checked vs gcc vectorized
reduction, threads lock-xadd contention on 1.5 CPU with
pointer reload + dead const-arg materialization per iteration,
fib gcc recursion transform. 1.0 verdict NOT_READY unchanged.

v0.10.0 release tree (WebSocket 255c3d4d merged, version bump):
full suite 1306/1306, stage2==stage3 asm+ELF byte-identical
in suite. No new bench run for the bump; numbers above stand,
per-bench <=1.00 still NOT reliably proven on this VM.

v0.10.1 release tree (P9 large-frame miscompile fix 3c3edb3f,
version bump): full suite 1312/1312, stage2==stage3 asm+ELF
byte-identical in suite. No new bench run for the bump; numbers
above stand, per-bench <=1.00 still NOT reliably proven.

v0.11.0 release tree (R1-R22 fixes e59f3c83..3404e801, movq
literal-to-slot store fix 5da9b084, version bump): full suite
1415/1415, stage2==stage3 asm+ELF byte-identical in suite. No
new bench run for the bump; numbers above stand, per-bench
<=1.00 still NOT reliably proven.

SIMD memchr (dogfood speed, post-0.12 tree): 16MiB buffer,
needle at last byte, 200 reps (3.2GiB scanned), same binary
A/B vs the old word-extract loop (load64_byte corrected):
SIMD user 0.125s vs old 5.0s, about 40x. VM noise large;
single-machine indicative, not a parity claim vs libc/rg
(AVX2 memchr and regex-engine costs remain).

v0.13.0 interim release tree (2026-12-22, version bump from
0.13.0-dev; CL41-CL48 + REF-1..7 + SIMD memchr + proxy/TLS
trust-store fixes since 0.12.0): full suite first run 1591 ok
with 7 fails all traced to /tmp tmpfs disk-full + load timeout
(crypto_en exit 124; regex/thread compile fails), aborted at
the installed-layout copy; the 5 named cases rerun individually
exit 42, tail sections (install layout onward) 52/52, borrow
cert gate 48/48, stage2==stage3 asm+ELF byte-identical in
suite. No new bench run for the bump; numbers above stand,
per-bench <=1.00 still NOT reliably proven. Interim release so
consumers can re-pin; NOT 1.0, GATE_1_0 NOT_READY unchanged.

v0.13.1 interim release tree (2026-12-22, SY1 + C8 g-slot overlap
fixes and R34 frame-placeholder hardening since 0.13.0, plus the
g-slot registry/check): full suite 1663 passed, 3 failed, all
three exit-124 load timeouts (crypto_en both compilers,
polonius_banglish seed) rerun individually exit 42 both compilers,
so effectively 1666/1666; borrow cert 48/48, fuzz 628 runs 0 bad,
stage2==stage3 asm+ELF byte-identical in suite. No new bench run
for the bump; numbers above stand, per-bench <=1.00 still NOT
reliably proven. Interim release so consumers can re-pin past the
SY1/C8 segfaults; NOT 1.0, GATE_1_0 NOT_READY unchanged.
