# Benchmarks (honest, measured)

Stage0 bootstrap, 2026-12-18, dev VM. Median of 11 runs, process spawn included.
Reproduce: `sh bench/bench.sh`

| Metric | Pirbaba | gcc -O2 | Verdict |
|---|---|---|---|
| fib(30) runtime | 12 ms | 4 ms | 3.0x slower — NOT yet fast as C |
| compile fib (pirbabac+as+ld vs gcc -O2) | 9 ms | 90 ms | 10x faster compile |
| fib binary size | 4,920 B | 15,800 B | smaller (no libc) |
| compiler size | 14,600 B | — | hand-written asm, syscalls only |

Gap cause: naive stack-machine codegen (push/pop per binary op, fixed 1024B frames).
Next: register allocation / peephole in stage0, then re-measure. No "fast as C" claim until geomean says so.
