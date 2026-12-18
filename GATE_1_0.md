# Pirbaba 1.0 gate audit (step32)

Verdict: **NOT_READY** for 1.0. This file is the honest gate ledger:
what was measured, what was fixed in step32, and what still blocks a
1.0 claim. Passing tests is evidence, not a 1.0 claim.

## Measured at step32

- Full suite `sh tests/run.sh`: see BENCH.md step32 entry for the
  count from the final run of this step (positive EN/BN/Banglish,
  reject + runtime-trap in both compilers, bootstrap
  stage2 == stage3 byte-identical asm + ELF, CLI/targets/LSP,
  bounded fuzz).
- Conformance: `sh tests/conformance.sh` = full suite + deep
  deterministic fuzz sweep + release-surface consistency checks.
- Bench: median-of-3 full runs vs gcc -O2 recorded in BENCH.md
  step32; compile time measured the same way.
- Bootstrap: stage0 assembly seed builds stage1; stage1 compiles
  itself, stage2 == stage3 byte-identical (asm and ELF), in suite.

## Fixed in step32

- `break`/`continue` (`thamo`/`থামো`, `choluk`/`চলুক`) in the main
  x86-64 language, both compilers — was the first §12 freeze gap
  (previously target-subset only). Nested loops, outside-loop
  trilingual reject, EN/BN/Banglish cases in suite.
- Conformance suite `tests/conformance.sh` (above).
- Release tarball now ships `LANGUAGE.md`, `STABILITY.md` and this
  gate file (previously the spec/policy did not ship).
- `LANGUAGE.md`/`STABILITY.md`/`README.md` brought current with
  steps 30-32 (they still described step29/399 tests).

## Blockers still open (why NOT_READY)

Owner decisions (cannot be closed by code):
1. `LANGUAGE.md` + `STABILITY.md` ratification by the project owner.
   Until ratified they are drafts; 1.0 freezes them.
2. §12 freeze gaps: each closed by a step or explicitly deferred
   by the owner at 1.0. Remaining after step32 include: no struct
   return, no `&bool`, no generic methods, no associated
   types/supertraits, no enum impls, no Drop trait, closure capture
   scalar by-copy only, async executor not stackless, no
   raw-pointer type, no float type, no net in std, no package
   registry, `fmt` not a reindenter.

Safety proof gaps (measured target, not yet proof):
3. Borrow/move checking is a basic slice: NLL is last-use textual
   scan (not Polonius/CFG), move tracking covers bare-variable
   forms (not partial moves / constructor payloads / call args).
4. Struct fields are public: std owner types (Vec/Map/Box/String/
   Thread/Mutex/Channel) can be forged by writing fields directly
   in safe code; an i64 can carry a forged pointer into unsafe
   builtins; mutex unlock by non-owner is not prevented.
5. Allocator is a bump arena: free/non-top grow leaks, no Drop;
   detach leaks thread stack/control; env/task memory never freed.

Targets:
6. ARM64 assemble/link-verified only (no qemu run); Windows PE and
   macOS Mach-O header/structure-verified only, not run on those
   OSes; all four targets are a subset (no struct/enum/string/std/
   unsafe/borrow checking).

Speed/compile:
7. Geomean vs gcc -O2 is at/below 1.00x on median-of-3 (BENCH.md),
   but single runs still cross 1.00 on individual benches under VM
   noise; "fast as C" is a measured median claim, not per-run.
   Compile time is ~10x faster than gcc -O2 on fib; stage1
   self-compile is hundreds of ms (compiler size), recorded.

## Ready list (already true, with evidence)

- Trilingual 1:1:1 surface: keywords/types/builtins/std names/CLI/
  diagnostics in EN/BN/Banglish, tested in all three.
- Self-hosting bootstrap with byte-identical stage2 == stage3.
- Single binary, own assembler/ELF, no as/ld needed to use it.
- Safety checks in both compilers: type/mut/borrow/move/bounds/
  overflow/div0 traps (exit 101), unsafe gate, trilingual
  diagnostics (exit 1), fuzz gate (compiler exits 0/1 only).
- Generics, traits + dyn, closures, async, threads/atomics/mutex/
  channel, core std, LSP, ARM64/Wasm/Windows/macOS subset targets.
- Releases v0.4.0/v0.5.0 with tarball + SHA256SUMS read-back.

## 1.0 exit criteria

1. Owner ratifies LANGUAGE.md + STABILITY.md; §12 gaps each closed
   or formally deferred in writing.
2. `sh tests/conformance.sh` green on the release commit, deep fuzz
   zero bad.
3. Bench median-of-3 geomean <= 1.00x vs gcc -O2, compile time
   recorded, gaps named in release notes if any bench > 1.00.
4. Release tarball + SHA256SUMS verified by download read-back;
   binary reports version in all three languages.
5. Safety limits above either closed or stated in the 1.0 notes as
   known limits — no "as safe as Rust" claim beyond evidence.
