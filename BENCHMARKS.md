# Ferrum benchmarks

Honest numbers, measured 2026-12-15 on the development VM.
"As fast as C" is a measured target, not a claim yet.

## fib(30), recursive

| Compiler | Time | Exit |
| --- | --- | --- |
| Ferrum (stage 0, peephole in stage 1) | 12 ms | 42 |
| gcc -O2 | 4 ms | 42 |

Ferrum is about 3x slower on this micro-benchmark. The gap is
the naive stack-machine codegen: every value goes through
push/pop and frame slots. The SSA backend with register
allocation (Phase 4) is the planned fix; the peephole optimizer
in stage 1 is the first step.
