# Pirbaba (.prr)
English = Bangla = Banglish 1:1:1. Fast as C, memory-safe as Rust, compile-time fast as Go.
Written in x86-64 assembly. Bootstrap first. Every step verified against all three.

## Stage0 (bootstrap)
Hand-written x86-64 assembly compiler `asm/pirbabac.s` (syscalls only, no libc).
Subset: fn/let/return/if/else/while, i64/bool, arithmetic, comparisons, calls/recursion, locals,
type/mut/bounds/borrow checks, struct/enum/match, &str, Option/Result with `?` —
each keyword in English, Bangla script and Banglish 1:1:1 (see `examples/fib_*.prr`, all exit 42).
Codegen: register-allocated locals, constant folding, compare-branch fusion (BENCH.md).
Build+test: `sh tests/run.sh` · Bench: `sh bench/bench.sh` (numbers in BENCH.md)
