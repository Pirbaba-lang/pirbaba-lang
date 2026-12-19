# Pirbaba stability policy (draft, step27; audited step33)

Status: **DRAFT**, companion to the `LANGUAGE.md` freeze draft.
Ratified together with it by the project owner. Until ratification
this is the working rule the steps already follow; after
ratification it binds releases.

## Versioning

Semantic versioning `MAJOR.MINOR.PATCH` (current: 0.6.0).

- **PATCH**: bug fixes only. A fix that makes a previously-crashing
  or miscompiling program compile correctly, or a previously
  accepted invalid program reject, is a patch-level fix — the old
  behaviour was never part of the language.
- **MINOR** (pre-1.0: may include breaking changes, listed in the
  release notes): new language surface, new std names, new targets,
  raised implementation limits.
- **MAJOR** (1.0 and after): breaking changes to anything in
  "Stable surface" below require a major bump.
- Pre-1.0 honesty rule: 0.x does not promise compatibility, but
  every breaking change is still named in the release notes with
  the old and new spelling/behaviour. Silent breakage is a bug.

## Stable surface (what users may rely on)

Once `LANGUAGE.md` is ratified, these change only per above:

1. **Trilingual 1:1:1**: every keyword, type, builtin, std public
   name, diagnostic class and CLI command exists in English, Bangla
   script and Banglish with identical meaning. Adding a name in one
   language without the other two is not allowed to ship.
2. **Language semantics** in `LANGUAGE.md`: types, safety checks,
   trap behaviour (exit 101), diagnostic format
   (`error at line:col` + EN/BN/Banglish, exit 1), implementation
   limits (exceeding one is a clean error, never a crash).
3. **CLI**: command spellings in all three languages, exit codes
   (`run` propagates, `test` passes on 0/42, compile error = 1),
   `pirbaba.toml` keys, legacy `pirbaba input.prr [output]`.
4. **Core std public names** (`std/README.md`) in all three
   languages and their documented behaviour.
5. **Bootstrap**: stage0 assembly seed builds stage1; stage1
   compiles itself with stage2 == stage3 byte-identical (asm + ELF).
   A release that breaks self-hosting does not ship.
6. **No-crash guarantee**: the compiler exits 0 or 1 on any input
   (fuzz gate, `tests/fuzz.sh`). A segfault/hang/trap inside the
   compiler is always a bug, at any version.

## Not stable (may change in any minor)

- Compiler internals: codegen strategy, register allocation,
  inlining/interval-analysis decisions, emitted asm text, ELF layout.
- Performance numbers (`BENCH.md` is measured per release, not a
  promise; regressions are reported honestly in release notes).
- Unsafe builtin set additions; unsafe semantics may tighten.
- Target-subset (ARM64/Wasm) surface until it reaches parity with
  the main language; it is labelled subset everywhere.
- `fmt` exact output details (brace-depth reindenter since step33).
- Error message wording (the three-language format and error class
  are stable; exact sentences may improve).

## How changes land

1. Every step: implementation in **both** compilers (stage0 + stage1)
   unless it is explicitly single-binary-only (CLI, ELF, targets),
   trilingual names/diagnostics, tests in `tests/run.sh` (positive
   in all three languages where surface is added, reject cases for
   new checks), fuzz gate green, bench measured and recorded in
   `BENCH.md` with honest ratios vs gcc -O2, commit + push.
2. Spec-affecting change: update `LANGUAGE.md` in the same commit.
   If the change contradicts the ratified spec, it is breaking and
   versioned as such — the spec is never silently edited to match
   a bug.
3. Deprecation: a name/behaviour slated for removal keeps working
   for at least one minor release with a trilingual deprecation
   note in the release notes before removal (pre-1.0: one step).
   Renames keep the old spelling as an alias during deprecation —
   in all three languages.
4. Freeze gaps (`LANGUAGE.md` §12) are closed by explicit steps or
   explicitly deferred at 1.0; they are not forgotten into 1.0.

## 1.0 gate (draft criteria; ledger in `GATE_1_0.md`, step33)

- `LANGUAGE.md` ratified, §12 gaps closed or formally deferred.
- Fuzz gate run long (deep seed sweep) with zero bad, in addition
  to the bounded gate in `tests/run.sh`.
- Bench geomean <= 1.00x vs gcc -O2 on the bench suite, compile
  time measured, both recorded — or the gap named in the notes.
- Release tarball + SHA256SUMS verified by download read-back,
  binary reports its version in all three languages.
