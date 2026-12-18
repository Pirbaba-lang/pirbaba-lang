# Pirbaba (.prr)
English = Bangla = Banglish 1:1:1. Fast as C, memory-safe as Rust, compile-time fast as Go.
Written in x86-64 assembly. Bootstrap first. Every step verified against all three.

## Stage0 (bootstrap)
Hand-written x86-64 assembly compiler `asm/pirbabac.s` (syscalls only, no libc).
Subset: fn/let/return/if/else/while, i64/bool, arithmetic, comparisons, calls/recursion, locals,
type/mut/bounds/borrow checks, struct/enum/match, &str, Option/Result with `?`,
generics (monomorphized fn/struct/enum, turbofish + inference) and nested
composite field/payload types (Option<Point>, Pair<i64,bool>, field chains) —
each keyword in English, Bangla script and Banglish 1:1:1 (see `examples/fib_*.prr`, all exit 42).
Codegen: register-allocated locals, constant folding, compare-branch fusion (BENCH.md).
Build+test: `sh tests/run.sh` · Bench: `sh bench/bench.sh` (numbers in BENCH.md)

## Stage1 (self-hosting) + single binary (step16)
Compiler written in Pirbaba itself: `stage1/pirbabac1.prr`, with type/
mut/borrow checking, struct/enum/match, Option/Result/`?`, generics +
nested composites, trilingual
diagnostics, and an own two-pass assembler + ELF64 writer.
`pirbaba input.prr output` compiles straight to a static ELF
executable — no `as`/`ld` needed; output ending `.s` emits asm text
instead. Stage0 builds stage1 once; after that pirbaba compiles
itself with no external toolchain: stage2 == stage3 byte-identical
for both ELF and asm (proof in `tests/run.sh`, 278 tests).
Honest limits: assembler covers the instruction forms this compiler
emits (not general-purpose asm), x86-64 Linux ELF only, borrow
checker does last-use NLL release, move semantics, defer
(block-scope LIFO, return/`?` paths), and basic lifetime elision
(one reference param tied to reference return); limits in BENCH.md
step18 (no Polonius, no Drop trait, no panic unwinding).

## Core std + modules (step19)
`use std;` / `byabohar std;` / `ব্যবহার std;` (also `mod name;`,
`use std::vec;`): splice imports, deduped and cycle-safe, in both
compilers. Core std in Pirbaba (`std/`): alloc (bump arena), io
(print/println/print_i64/eprint), Vec, String, Map (hash), Box, file IO —
every public name in English, Bangla script and Banglish 1:1:1.
`&str` is now a parameter/return type in both compilers.
See `std/README.md` and `examples/std_{en,bn,banglish}.prr` (exit 42).
Honest limits: Vec/Map/Box hold i64 and String holds bytes (not generic
yet), allocator leaks on grow/free (arena, no Drop), no namespaces.
