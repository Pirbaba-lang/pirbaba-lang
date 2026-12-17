# Benchmarks (honest, measured)

Stage0 bootstrap, 2026-12-18, dev VM. Median of 21 runs, process spawn included,
three bench runs, median-of-medians reported. Reproduce: `sh bench/bench.sh`

| Metric | Pirbaba | gcc -O2 | Verdict |
|---|---|---|---|
| fib(30) runtime | 8.0 ms | 3.9 ms | 2.1x slower — NOT yet fast as C |
| compile fib (pirbabac+as+ld vs gcc -O2) | 8.5 ms | 86 ms | 10x faster compile |
| fib binary size | 4,856 B | 15,800 B | smaller (no libc) |
| compiler size | 35,272 B | — | hand-written asm, syscalls only |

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
