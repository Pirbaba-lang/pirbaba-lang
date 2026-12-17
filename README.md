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

## Stage1 (self-hosting, step6)
Compiler written in Pirbaba itself: `stage1/pirbabac1.prr`. Stage0 builds
stage1; stage1 compiles its own source; stage2 asm is byte-identical to
stage3 asm (bootstrap proof in `tests/run.sh`, 73 tests). Stage1 subset:
fn/decl/let/mut/return/if/else/while, arithmetic/comparisons/calls,
string literals + `.len()`, borrow/deref, bounds-checked arrays,
trilingual keywords, unsafe builtins syscall/load8/store8/load64/
store64/arg/argc/str_ptr (all EN/Bangla/Banglish 1:1:1).
Honest limits: stage1 does not yet type/borrow check or handle
struct/enum/match/Option/Result; both stages emit asm for `as`/`ld`.
