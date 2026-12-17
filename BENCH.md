# Benchmarks (honest, measured)

Stage0 bootstrap, 2026-12-18, dev VM. Median of 21 runs, process spawn included,
three bench runs, median-of-medians reported. Reproduce: `sh bench/bench.sh`

| Metric | Pirbaba | gcc -O2 | Verdict |
|---|---|---|---|
| fib(30) runtime | 8.0 ms | 3.8 ms | 2.1x slower — NOT yet fast as C |
| compile fib (pirbabac+as+ld vs gcc -O2) | 8.2 ms | 85.5 ms | 10.4x faster compile |
| fib binary size | 4,856 B | 15,800 B | smaller (no libc) |
| compiler size | 27,000 B | — | hand-written asm, syscalls only |

Step2 codegen: locals/args in callee-saved registers (rbx,r12-r14), r15 expression
temp, frameless functions when no stack vars, immediate/var RHS operands, lea for
var+/-const, direct call-arg registers, constant folding, compare-branch fusion,
function alignment. fib(30) improved from ~11-12 ms (step1, integer-ms median)
to 8.0 ms. gcc -O2 partly transforms the recursion, so the remaining gap is not
only instruction selection. No "fast as C" claim until geomean says so.
Next: inlining/tail-call/loop strength reduction, then a multi-benchmark geomean.
