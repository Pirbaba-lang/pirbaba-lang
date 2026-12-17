# Benchmarks (honest, measured)

Stage0 bootstrap, 2026-12-18, dev VM. Median of 21 runs, process spawn included,
three bench runs, median-of-medians reported. Reproduce: `sh bench/bench.sh`

| Metric | Pirbaba | gcc -O2 | Verdict |
|---|---|---|---|
| fib(30) runtime | 8.3 ms | 3.8 ms | 2.2x slower — NOT yet fast as C |
| matrix 64x20000 runtime | 4.5 ms | 2.7 ms | 1.7x slower — NOT yet fast as C |
| compile fib (pirbabac+as+ld vs gcc -O2) | 8.1 ms | 86 ms | 10x faster compile |
| compile matrix (pirbabac+as+ld) | 8.3 ms | — | — |
| fib binary size | 4,856 B | 15,800 B | smaller (no libc) |
| compiler size | 44,400 B | — | hand-written asm, syscalls only |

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
