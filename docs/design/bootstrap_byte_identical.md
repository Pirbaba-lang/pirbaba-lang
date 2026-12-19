# 93 — Bootstrap Byte-Identical Proof: `stage2 == stage3` (v2)

## 0. Status — honest, unimplemented

| Item | State |
|---|---|
| This document | **Specification / design / test plan only** |
| Assembly bootstrap seed (`stage0`) | **Not implemented in this repo** |
| Pirbaba compiler written in Pirbaba (`.prr`) | **Not implemented in this repo** |
| `stage1`, `stage2`, `stage3` binaries | **Do not exist; never built** |
| Byte-identical proof run | **Never run; no hashes to report** |
| C / Rust / Go measurements for this slice | **None taken; no numbers claimed** |

Nothing in this file is evidence that Pirbaba self-hosts. It defines the
procedure that must be executed, and the evidence that must be recorded,
before anyone may claim: *"Pirbaba compiles itself to a fixed point."*
Until §9 acceptance is met on a real run, the correct statement is
**unverified / unimplemented**.

Governing charter (from `CHARTER.md`, not re-decided here):

1. Trilingual 1:1:1 — English = Bangla script = Banglish, no subset.
2. Fast as C — measured vs `gcc -O2`, geomean reported, no claim without numbers.
3. Memory-safe as Rust — ownership/borrow, no null, bounds-checked, `unsafe` explicit.
4. Compile fast as Go — measured compile time.
5. Assembly-written bootstrap seed; self-hosting endgame.
6. Accurate over volume. Bootstrap only, then ask user for suggestion.

This slice serves charter item 5. It does not, by itself, satisfy 2–4;
§10 defines how it is checked against them without inflating the claim.

---

## 1. Purpose and non-goals

### 1.1 Purpose

Prove the compiler has reached a **deterministic fixed point** under
self-compilation:

> Compiling the exact same compiler source, with the exact same inputs and
> flags, using `stage2` as the compiler, produces a binary **byte-for-byte
> identical** to `stage2` itself (that output is called `stage3`).

Formally, let `C(S)` = "compile source tree `S` (the Pirbaba compiler,
written in Pirbaba) with compiler `C`, under the pinned build recipe `R`
of §4". Then:

```text
stage1 = stage0(S)     seed (assembly) compiles the compiler source
stage2 = stage1(S)     first self-compiled compiler
stage3 = stage2(S)     second self-compiled compiler

PROOF OBLIGATION:  stage2 ≡ stage3   (every byte, same length)
```

`stage1` is **not** expected to equal `stage2`: `stage0` is a different
implementation (assembly seed, presumably a subset/older code generator),
so its output legitimately differs. The fixed point is only required
from `stage2` onward, because `stage2` and `stage3` are produced by
compilers that are themselves products of the same source `S` — if the
compiler is deterministic and correct enough to reproduce itself, the
sequence `stage2, stage3, stage4, …` is constant.

An optional stronger check, `stage3 == stage4`, is cheap once the harness
exists and is recommended (§7, T7), but `stage2 == stage3` is the gate.

### 1.2 What this proof does and does not establish

Establishes (when it passes):

- The compiler is **deterministic** on its own source: no timestamps,
  randomness, addresses, hash-order, or environment leakage reaches the
  output bytes (§3).
- The compiler can **compile its own full source** end-to-end (it is not
  a toy subset that only handles demos) — assuming `S` really is the full
  compiler, which must be audited separately (§9, A2).
- A **reproducible-build** property for this one artifact: anyone with
  `stage2` + `S` + recipe `R` can regenerate the identical bytes and
  verify the published hash.

Does **not** establish:

- Correctness of generated code in general (a compiler can reproducibly
  miscompile). Correctness needs the language test suite, differential
  testing vs a reference, etc. — other slices.
- That `stage0` was trustworthy. This is the classic
  *trusting-trust* gap: a malicious or buggy seed could inject behaviour
  that self-reproduces. Mitigations (diverse double-compiling, auditable
  small seed) are noted in §11 but are **not** this slice's gate.
- Speed or safety. Those are §10 measurements, separate from identity.
- Portability: identity is claimed per target triple (§4.3), not across
  architectures or OSes. `stage2(x86-64-linux) == stage3(x86-64-linux)`
  says nothing about another target.

### 1.3 Non-goals

- No new language features, no codegen changes, no optimisation work.
- No release packaging, signing, or distribution (hash publication format
  is specified in §6.3 so a later slice can sign it, but signing is out).
- No claim about `stage0 == anything`.

---

## 2. Definitions

| Term | Meaning |
|---|---|
| `S` | The complete Pirbaba compiler source tree in `.prr`, at a pinned commit. Includes every `.prr` file, embedded tables, and any data files the compiler embeds. Excludes docs/tests not compiled in. The exact file list is the manifest of §6.2. |
| `R` | The pinned build recipe: flags, target, environment, working-directory layout (§4). `R` is part of the proof; changing `R` invalidates prior hashes. |
| `stage0` | Hand-written x86-64 assembly bootstrap seed. Input: `S` (or the subset of Pirbaba it supports — see §3.4). Output: `stage1`. |
| `stage1` | First compiler binary, produced by `stage0`. |
| `stage2` | `stage1(S)` under `R`. First fully self-compiled compiler. |
| `stage3` | `stage2(S)` under `R`. Must equal `stage2` byte-for-byte. |
| Fixed point | `stage2 ≡ stage3` under byte comparison (`cmp`), corroborated by equal SHA-256 (§6). |
| Proof bundle | The recorded evidence of one proof run (§6.3): hashes, manifest, recipe, environment, verdict. |
| Determinism bug | Any input other than `S` + `R` that can change output bytes (time, PID, ASLR, filesystem order, hash seed, locale, hostname, absolute paths, uninitialised memory, …). |

Naming rule: stage numbers count **self-compilation generations**, not
releases. A release version (e.g. `0.1.0`) must never be used as a stage
name in proof records; record both, separately.

---

## 3. Design: determinism prerequisites

Byte identity is impossible unless the compiler and linker path are
deterministic by construction. These are **requirements on the compiler
implementation**, recorded here so the proof failure in §8 can point at
the violated rule. None is verified yet — there is no compiler.

### 3.1 Forbidden inputs to output bytes

The compiler, assembler, and linker steps in `R` must not embed:

1. **Time**: build timestamps, `__DATE__`/`__TIME__`-equivalents, file
   mtimes. If a timestamp field is unavoidable in the format, pin it to
   `SOURCE_DATE_EPOCH=0` (or omit the field).
2. **Randomness**: RNG output, hash seeds (`PYTHONHASHSEED`-style),
   randomised symbol suffixes, UUIDs. Any internal hash table whose
   iteration order can reach output must use a fixed seed **and** sort
   before emission (§3.2).
3. **Addresses**: ASLR base, heap/stack addresses, pointer values printed
   or hashed into output. No `printf("%p")`-equivalent in codegen paths.
4. **Paths**: absolute build paths, home directory, username, hostname.
   Debug info, if emitted at all in `R`, must use relative/canonical
   paths (`-ffile-prefix-map`-equivalent) — simplest compliant choice:
   **proof builds emit no debug info** (§4.2).
5. **Filesystem order**: directory enumeration order, inode numbers.
   Source file list comes from the sorted manifest (§6.2), never from
   `readdir` order.
6. **Environment**: locale (collation, decimal point), timezone, umask,
   environment variables not listed in `R`. `R` pins `LC_ALL=C`,
   `TZ=UTC`, and runs with a scrubbed environment (§4.4).
7. **Uninitialised / leftover memory**: padding bytes, struct holes,
   reused buffers must be zeroed before emission. This is also a
   memory-safety requirement (§10.2): uninitialised bytes in output are
   an information leak, not just nondeterminism.
8. **Build-id / content hashes of a different stage**: a build-id derived
   from output content is fine (it is a function of the bytes); a build-id
   derived from time, path, or the *input compiler's* identity is not.
   If the linker inserts one, it must be content-derived or disabled.
9. **Parallelism artefacts**: if compilation is parallel, emission order
   must be canonicalised (sorted by module/symbol) regardless of worker
   completion order. Proof recipe `R` may simply force single-threaded
   compilation; that choice must be recorded, and §10.3 compile-time
   numbers must state which mode they measured.

### 3.2 Canonical ordering rules

Everywhere a set reaches the output, order is defined, not incidental:

- Modules: manifest order (lexicographically sorted relative paths).
- Symbols in symbol/string tables: sorted by (name bytes) or by a
  documented stable key; ties broken by defining module path.
- String interning IDs: assigned in first-use order during a
  deterministic traversal, or sorted — pick one, document it in the
  compiler slice, never mix.
- Relocations, section contents, constant pools: emitted in the order
  generated by a deterministic traversal; deduplication must keep the
  first (or sorted-first) occurrence deterministically.

### 3.3 Self-reference rule

The compiler must not embed its own identity (its own hash, its own
build time, "compiled by stageN") into its output. If a version string
is embedded, it is a constant from `S` (same in `stage2` and `stage3`),
never derived from the compiling binary. A `stage2` that stamps
"built by stage1" while `stage3` stamps "built by stage2" can never
reach a fixed point — this exact failure is diagnosis case D6 (§8).

### 3.4 The `stage0` subset question

If `stage0` supports only a subset of Pirbaba, then either:

- (a) `S` is written within that subset (constrains compiler authors), or
- (b) `stage1` is a reduced compiler and a further generation is needed
  before the full `S` compiles — in which case stage numbering shifts
  and the fixed-point obligation moves to the first two consecutive
  generations that both compile the **full** `S`.

Whichever holds must be stated in the proof bundle. Silently compiling a
reduced `S'` for `stage2`/`stage3` and claiming self-hosting of `S` is
a false proof (§9, A2). This document assumes (a) or the shifted
numbering of (b); it does not decide — that is a bootstrap-slice decision
still owed.

### 3.5 Harness design (to be built; does not exist)

A single proof driver, e.g. `tools/bootstrap_proof` (language TBD by the
bootstrap slice; a POSIX shell script is acceptable for v1 because it
only orchestrates and hashes — it must not contain compiler logic):

```text
bootstrap_proof --source <dir> --recipe <file> --out <dir>
  1. verify clean inputs        (§5 step 1–2)
  2. build stage1 via stage0    (§5 step 3)
  3. build stage2 via stage1    (§5 step 4)
  4. build stage3 via stage2    (§5 step 5)
  5. compare + hash             (§6)
  6. emit proof bundle, exit 0 iff identical (§6.3, §7)
```

Requirements on the harness itself:

- **Fail closed**: any step error, missing file, or hash mismatch ⇒
  non-zero exit, no "partial pass" verdict.
- **No network, no writes outside `--out`** and the three build dirs.
- **Idempotent**: re-running into a fresh `--out` reproduces the bundle
  (modulo the run timestamp recorded *in the bundle*, never in binaries).
- **Trilingual verdict** (§3.6).
- It must not "fix up" binaries before comparing (no stripping one side,
  no normalising timestamps post-hoc). If stripping is part of `R`, it is
  applied identically inside every stage build, before hashing.

### 3.6 Trilingual diagnostics (charter 1:1:1)

Every user-facing verdict of the harness exists in all three forms with
identical meaning and identical placeholders. Draft wording (to be
reviewed by the user; not yet approved):

| # | English | Bangla script | Banglish |
|---|---|---|---|
| P1 | `PASS: stage2 and stage3 are byte-identical (sha256 {hash}, {size} bytes)` | `পাস: stage2 ও stage3 বাইট-হুবহু এক (sha256 {hash}, {size} বাইট)` | `PASS: stage2 ar stage3 byte-hubohu ek (sha256 {hash}, {size} byte)` |
| F1 | `FAIL: stage2 and stage3 differ at byte {offset} (sizes {size2} vs {size3})` | `ব্যর্থ: stage2 ও stage3 {offset} নম্বর বাইটে আলাদা (আকার {size2} বনাম {size3})` | `FAIL: stage2 ar stage3 {offset} nombor byte-e alada (akar {size2} bonam {size3})` |
| F2 | `FAIL: build of {stage} failed; proof not attempted` | `ব্যর্থ: {stage} তৈরি ব্যর্থ; প্রমাণ চেষ্টা করা হয়নি` | `FAIL: {stage} toiri byartho; proman chesta kora hoyni` |

Rules: same placeholders, same numbers, no language gets extra detail
the others lack; machine-readable verdict is the exit code + bundle JSON
(§6.3), never parsed from localised text.

---

## 4. The pinned build recipe `R`

`R` is data, checked in with the compiler, versioned, and hashed into
the proof bundle. Changing any field creates a new `R` and invalidates
comparison with bundles made under the old one.

### 4.1 Recipe fields (all mandatory)

```text
recipe_version:      1
target_triple:       x86_64-unknown-linux-gnu        # example; pin the real one
source_commit:       <git commit of S>
compiler_flags:      <exact flag list, in order>
linker:              <name + version>  or "internal"
linker_flags:        <exact flag list, in order>
assembler:           <name + version>  or "internal"   # stage0 assembly step
optimisation_level:  <e.g. -O2 equivalent>
debug_info:          none
build_id:            none | content-hash
parallelism:         1            # workers; see §3.1.9
source_date_epoch:   0
locale:              C
timezone:            UTC
```

### 4.2 Choices fixed by this spec

- `debug_info: none` for proof builds (removes the largest path/time
  leak surface). A separate debug build may exist; it is not the proof.
- Optimisation level is whatever the release compiler uses — proving
  identity only at `-O0` while shipping `-O2` proves the wrong artifact.
  If both ship, both need proof runs (two bundles).
- Flags are passed as an explicit list, never inherited from environment
  variables (`CFLAGS`-style leakage is a determinism bug).

### 4.3 Scope of a proof

One bundle proves one `(S commit, R, target_triple)` triple. Cross-target
identity is neither expected nor required. A claim like "Pirbaba
self-hosts" without naming target + commit + recipe is incomplete.

### 4.4 Environment scrubbing

Each stage build runs with:

```sh
env -i PATH=<pinned> LC_ALL=C TZ=UTC SOURCE_DATE_EPOCH=0 \
       HOME=<build-dir> TMPDIR=<build-dir>/tmp \
  <compiler> <flags from R> -o <stageN> <manifest files in order>
```

- Working directory is the stage's own clean directory, and the three
  stage directories have **different absolute paths** on purpose: if
  identity holds despite different paths, path leakage is ruled out.
  (Deliberate perturbation; see also T5 in §7.)
- No network. No reading of files outside `S`, `R`, and the stage input
  binary. (Enforcement — sandbox vs. convention — is an implementation
  choice; the bundle records which was used.)

---

## 5. Proof procedure (step by step)

Preconditions: `stage0` exists and is itself reproducible from its
assembly source (its own slice proves that; here its hash is recorded),
`S` and `R` are pinned. **Today none of these hold** (§0).

```text
Step 0  Record inputs.
        - git commit of S; SHA-256 of every file in S (manifest, §6.2)
        - SHA-256 of stage0 binary and of its assembly source
        - SHA-256 of R
        Abort if the source tree is dirty (uncommitted changes):
        a proof over uncommitted source proves nothing reproducible.

Step 1  Clean slate.
        - Create fresh dirs: out/stage1-build, out/stage2-build,
          out/stage3-build (different absolute paths, §4.4).
        - Copy S into each (or mount read-only); verify manifest hashes
          of the copies match Step 0. Copies, not symlinks into a tree
          that could mutate mid-run.

Step 2  (Reserved) sanity: stage0 --version / self-test, if it has one.
        Record output in bundle. Failure here aborts (F2 verdict).

Step 3  stage1 = stage0(S) under R.
        - Assemble/link per R. Record command line verbatim, exit code,
          stdout/stderr, wall time, output size + SHA-256.
        - Smoke test stage1: compile and run a trivial program
          (e.g. print a constant); record result. A stage1 that cannot
          run makes later steps meaningless — abort early, cheaply.

Step 4  stage2 = stage1(S) under R.   (same recording + smoke test)

Step 5  stage3 = stage2(S) under R.   (same recording + smoke test)

Step 6  Compare stage2 vs stage3 (§6.1). Hash both (§6.2).
        Verdict PASS iff cmp reports no difference AND hashes equal
        AND sizes equal. (cmp is primary; hash is the portable record.)

Step 7  Emit proof bundle (§6.3). Exit 0 iff PASS.
        On FAIL, run the diagnosis playbook (§8) and attach its
        first-divergence report to the bundle. Never re-run silently
        hoping for a pass: a flaky PASS after a FAIL is itself a
        determinism bug and must be investigated as D7 (§8).
```

Timing: record wall-clock per stage build (needed for §10.3) with a
monotonic clock, plus machine description (CPU model, cores, RAM, OS,
kernel). Timings are bundle metadata, never embedded in binaries.

---

## 6. Hashing and evidence

### 6.1 Comparison

Primary test is byte comparison, not hash comparison:

```sh
cmp stage2 stage3            # exit 0 iff identical
cmp -l stage2 stage3 | head  # on failure: first differing bytes (octal offsets, 1-based)
```

Hashes corroborate and make the result portable (a third party can
verify a downloaded `stage2` against the bundle without having `stage3`).
Hash equality alone, without `cmp` on the actual files, is **not**
accepted as the proof step — the files compared must be the files hashed,
in the same run, with no copy in between that could swap them.

### 6.2 Hash function and manifest

- **SHA-256** is the required hash (ubiquitous tooling: `sha256sum`,
  `shasum -a 256`). A second hash (e.g. BLAKE3) may be recorded
  additionally; it never replaces SHA-256 in v1 of this spec.
- Hash the **whole file bytes**, exactly as produced: no stripping,
  no newline conversion, no archive wrapping. If the shipped artifact is
  an archive, hash both the archive and the binary inside, and state
  which one the identity claim covers (identity must hold for the binary;
  archive metadata like member timestamps is a separate reproducibility
  problem).
- **Source manifest**: sorted list of `relative/path  sha256  size` for
  every file in `S`, plus one aggregate hash over the manifest file
  itself. This pins *what was compiled* so "same source" is checkable,
  not asserted.
- Record sizes alongside every hash (a same-hash/different-size report
  indicates a recording bug and must fail the bundle validation).

### 6.3 Proof bundle format

One directory (or tarball of it) per run, e.g.
`proof-<date>-<short-commit>/`:

```text
bundle.json          machine-readable record (schema below)
manifest.txt         source manifest (§6.2)
recipe.txt           R verbatim
commands.log         exact command lines, exit codes, per stage
stage1.sha256  stage2.sha256  stage3.sha256
smoke.log            smoke-test outputs per stage
diagnosis.txt        only on FAIL (§8 output)
```

`bundle.json` required fields:

```json
{
  "spec": "93_bootstrap_byte_identical_v2",
  "verdict": "PASS | FAIL",
  "source_commit": "<git sha>",
  "source_manifest_sha256": "<hex>",
  "recipe_sha256": "<hex>",
  "target_triple": "x86_64-unknown-linux-gnu",
  "stage0":  { "sha256": "<hex>", "size": 0, "source_sha256": "<hex>" },
  "stage1":  { "sha256": "<hex>", "size": 0, "build_seconds": 0.0 },
  "stage2":  { "sha256": "<hex>", "size": 0, "build_seconds": 0.0 },
  "stage3":  { "sha256": "<hex>", "size": 0, "build_seconds": 0.0 },
  "identical": true,
  "first_diff_offset": null,
  "machine": { "cpu": "...", "cores": 0, "ram_gib": 0, "os": "...", "kernel": "..." },
  "run_started_utc": "<ISO-8601>",
  "harness_version": "<git sha or version>"
}
```

Validation rules: `verdict=PASS` requires `stage2.sha256 ==
stage3.sha256`, equal sizes, `identical=true`, `first_diff_offset=null`.
Any bundle violating its own rules is invalid evidence, whatever it claims.
The bundle is the unit that gets committed/published — **binaries and
rendered artefacts are not committed to git** (standing workspace rule);
hashes and logs are.

---

## 7. Test plan

All tests are **specified, none implemented or run** (§0). "Harness"
means the §3.5 driver once it exists; until then these are acceptance
tests for building it.

| ID | Test | Procedure | Expected |
|---|---|---|---|
| T1 | Fixed point (the proof) | §5 steps 0–7 on pinned `S`, `R` | PASS; `stage2 ≡ stage3` |
| T2 | Repeatability | Run T1 twice, fresh dirs, same machine | Both PASS; identical `stage2` hash across runs |
| T3 | Negative control — source mutation | Flip one byte in a copy of `S` (e.g. a string constant), run §5 | `stage2` hash changes vs T1; proof still internally PASS or FAILs loudly — never silently reuses old hash. Guards against a harness that hashes the wrong file. |
| T4 | Negative control — comparison | Hand-corrupt one byte of a copy of `stage3`; run only Step 6 | FAIL verdict F1 with correct `first_diff_offset`; non-zero exit |
| T5 | Environment perturbation | Re-run T1 with different absolute build paths, different `HOME`, different umask, `TZ`/`LC_ALL` hostile in the *outer* env (harness must scrub, §4.4) | Still PASS, same `stage2` hash as T1 |
| T6 | Time perturbation | Re-run T1 at a later wall-clock time (ideally different day; at minimum after `touch`-ing all source files to a new mtime) | Still PASS, same hash — proves no timestamp/mtime leakage |
| T7 | One more generation | `stage4 = stage3(S)`; compare `stage3` vs `stage4` | Identical (recommended, not the gate) |
| T8 | Smoke equivalence | Run the compiler's own test corpus (or a fixed subset) under `stage2` and under `stage3`; compare outputs | Identical outputs — catches "identical bytes, broken compiler" being misread as success; also guards the §1.2 correctness gap partially |
| T9 | Dirty-tree refusal | Modify a file in `S` without committing; run harness | Refuses at Step 0 with F2-class verdict; no stages built |
| T10 | Trilingual verdicts | Force PASS (T1) and FAIL (T4); capture all three language forms | All three present, same placeholders/numbers (§3.6) |
| T11 | Cross-machine (stretch) | T1 on a second machine, same target triple | Same `stage2` hash. Failure here but PASS on T2 localises leakage to machine properties (CPU feature detection in codegen is the usual suspect — `R` must pin the ISA baseline, not use `-march=native`) |

Notes:

- T3/T4 are as important as T1: a proof harness that cannot fail proves
  nothing. Both negative controls must be in CI (or the local equivalent
  the user orders for Pirbaba) before the first claimed PASS.
- `-march=native`-equivalents are forbidden in `R` for exactly the T11
  reason: output must be a function of `S`+`R` only.

---

## 8. Failure diagnosis playbook

On FAIL (`stage2 ≠ stage3`), do not tweak-and-rerun blindly. Work the
steps in order; record each finding in `diagnosis.txt`.

### 8.1 Localise the divergence

```sh
ls -l stage2 stage3                 # same size?
cmp stage2 stage3                   # first differing byte (1-based)
cmp -l stage2 stage3 | wc -l        # how many bytes differ in total?
sha256sum stage2 stage3
```

Classify by shape before looking at content:

| Shape | Likely class |
|---|---|
| Same size, few bytes differ, one region | Embedded varying value: timestamp, path, build-id, version stamp → D1/D2/D6 |
| Same size, many scattered bytes | Ordering difference (symbols/strings/sections permuted) or address/relocation differences → D3/D4 |
| Different sizes | Different code/data generated: nondeterministic codegen, uninitialised-memory-dependent decisions, or `stage1`-vs-`stage2` capability gap leaking into `stage3` → D5/D8 |
| Differ only in header/trailer | Format metadata: build-id, timestamp, checksum field → D1 |
| PASS sometimes, FAIL sometimes (same inputs) | True nondeterminism: hash order, parallelism, uninitialised memory, ASLR → D7 |

### 8.2 Identify what lives at the first differing offset

```sh
# ELF example; adapt to the actual format once it exists.
readelf -S stage2                   # which section contains the offset?
xxd -s <offset-64> -l 128 stage2    # context bytes, both files
xxd -s <offset-64> -l 128 stage3
strings -a -t x stage2 | grep -i -C2 <offset-hex>   # is it a string?
objdump -d stage2 > s2.asm; objdump -d stage3 > s3.asm
diff s2.asm s3.asm | head -n 100    # code differences, if any
diff <(readelf -sW stage2) <(readelf -sW stage3)   # symbol tables
diff <(readelf -rW stage2) <(readelf -rW stage3)   # relocations
```

Question to answer in `diagnosis.txt`: *what semantic thing is at the
first differing offset, and which §3 rule would let it vary?*

### 8.3 Diagnosis catalogue

| ID | Cause | Signature | Fix direction (in compiler/harness slice, not here) |
|---|---|---|---|
| D1 | Timestamp / build-id / checksum from time | Few header bytes; values look like epoch seconds; T6 fails | Pin `SOURCE_DATE_EPOCH=0`; content-hash or no build-id (§3.1.1, §3.1.8) |
| D2 | Absolute path / username / hostname embedded | Differing region is readable text containing a build path; T5 fails | No debug info in `R`; canonical relative paths (§3.1.4) |
| D3 | Hash-table iteration order | Same size; symbol/string order permuted; may be run-dependent | Fixed seed + sort before emission (§3.1.2, §3.2) |
| D4 | Address leakage (ASLR/heap) | Differing words look like pointers; changes every run | Never emit pointer values (§3.1.3); audit formatting/hash-of-address code |
| D5 | Uninitialised memory / padding | Differing bytes are garbage-looking, often in padding; may vary per run; also a safety bug | Zero-initialise buffers/padding (§3.1.7, §10.2) |
| D6 | Self-stamping ("built by stageN", own hash/time) | Readable version/stamp string differs by generation | Version from `S` constants only (§3.3) |
| D7 | Parallel emission race | Intermittent FAIL; order of modules/sections varies | Canonical emission order or `parallelism: 1` in `R` (§3.1.9) |
| D8 | Genuine codegen difference `stage2` vs `stage3` | Disassembly differs semantically; sizes may differ | **Most serious**: `stage1` miscompiled something, or compiler behaviour depends on its own build. Bisect: find smallest module whose output differs; treat as compiler correctness bug, not a harness issue |
| D9 | Harness bug (wrong file hashed, stale artefact reused, copies swapped) | T3/T4 negative controls also misbehave; hashes don't match `sha256sum` by hand | Fix harness; invalidate bundles it produced |
| D10 | Environment leakage (locale collation, TZ) | Ordering differs only under changed locale; T5 fails | Scrub env (§4.4); byte-wise (not locale) sorting in compiler |

### 8.4 Rules during diagnosis

- One hypothesis, one experiment: change one thing, re-run §5, record.
- A FAIL followed by a PASS with **no change** is D7-class
  nondeterminism until proven otherwise — never report the PASS alone.
- If D8 is confirmed, the bootstrap claim is blocked on a compiler bug;
  say so plainly. Do not narrow `S` to dodge the miscompiled module and
  still claim full self-hosting (§3.4).
- Keep the failing `stage2`/`stage3` pair (outside git) until diagnosis
  closes; hashes alone cannot be diffed.

---

## 9. Acceptance criteria

This slice is **done** (as a proof, not just a document) only when all
of A1–A8 hold on a real run. Until then: unimplemented (§0).

| ID | Criterion |
|---|---|
| A1 | §5 executed end-to-end by the harness (§3.5) on a pinned, clean `S` commit and versioned `R`; verdict PASS; exit code 0. |
| A2 | `S` audited to be the **full** compiler source (file list in manifest matches the compiler's real source tree; no reduced `S'` substitution, §3.4). Auditor + date recorded in bundle. |
| A3 | Proof bundle (§6.3) produced, self-consistent under its validation rules, and stored where the user directs (hashes/logs only in git; no binaries committed). |
| A4 | Negative controls T3 and T4 pass (harness demonstrably can fail, and fails with the correct offset/verdict). |
| A5 | Repeatability T2 and perturbations T5 + T6 pass with unchanged `stage2` hash. |
| A6 | Trilingual verdicts T10 verified in all three forms with identical data. |
| A7 | §10 measurements taken on the same `stage2`/`stage3` artifact and reported with the bundle (numbers, machine, method) — or explicitly recorded as "not yet measured", with no speed/safety claim made. |
| A8 | Result reported to the user with the exact scope: target triple, source commit, recipe version, `stage2` SHA-256 and size. No unscoped "self-hosting done" claim. |

Explicitly **not** acceptance: `stage1 == stage2` (not required),
identity at a different optimisation level than shipped (§4.2), a PASS
from a dirty tree, a PASS without bundle, a PASS after an unexplained
FAIL (§8.4).

---

## 10. C / Rust / Go criteria for this slice

Charter items 2–4 apply to every step. For a proof-procedure slice the
honest mapping is: identity is the gate; the three axes are measured on
the artifact the proof produces, with targets stated now and numbers
owed at implementation time. **No numbers exist today.**

### 10.1 Fast as C (runtime performance)

- What is measured: runtime of programs compiled by `stage2` (= `stage3`)
  on the project's benchmark suite, vs the same programs in C compiled
  with `gcc -O2`, same machine, same inputs; geomean of per-benchmark
  ratios reported (charter wording).
- Relevance to this slice: the proof must not be bought by crippling the
  compiler (e.g. disabling optimisations to make identity easier).
  Therefore the proof runs at the shipping optimisation level (§4.2),
  and the benchmark numbers attached to the bundle (A7) are for that
  same artifact.
- Target (to be confirmed by user; not a result): geomean runtime ratio
  Pirbaba/C ≤ 1.10 on the agreed suite, no single benchmark > 1.5×
  without a recorded explanation. Until measured: **unverified**.
- Also measured: `stage2`'s own speed compiling `S` is a compile-time
  metric (§10.3), not a C-runtime metric; do not conflate them.

### 10.2 Memory-safe as Rust

- What is checked: (a) the compiler source `S` uses no `unsafe`
  (or every `unsafe` block is listed in the bundle with its justification);
  (b) compiling `S` with `stage1` and `stage2` produces no memory errors
  under whatever checker the project adopts (ASan-equivalent / valgrind /
  built-in bounds checks — TBD by the safety slice); (c) determinism
  rule §3.1.7 holds — no uninitialised bytes in output (D5 is treated as
  a safety defect, severity equal to a crash).
- Relevance to this slice: a fixed point reached by a compiler that
  leaks uninitialised memory into its output is neither safe nor stable;
  T2/T5/T6 passing is weak positive evidence, the checker run is the
  real evidence.
- Target: zero `unsafe` in `S` outside an explicit, reviewed list; zero
  checker findings on the §5 builds. Until run: **unverified**.

### 10.3 Compile fast as Go

- What is measured: wall-clock of Step 4 and Step 5 builds (compiling
  the full compiler source `S`), lines of `.prr` in `S`, derived
  lines/second; same machine description as §5. Reference point: Go
  compiling a comparably-sized Go program, or `go build` of a named
  reference package on the same machine — the comparison basis must be
  stated in the bundle, since "as fast as Go" without a basis is not a
  measurement.
- Relevance to this slice: §5 already records per-stage build seconds;
  the proof harness is the measurement instrument. If `R` forces
  `parallelism: 1` (§3.1.9), the recorded time is single-threaded and
  must be labelled as such; a parallel-mode time may be reported
  additionally, never substituted silently.
- Target (to be confirmed by user; not a result): self-compile of `S`
  in the same order of magnitude as Go's self-hosted toolchain builds —
  concretely, report seconds + LOC/s and let the user set the bar from
  the first real numbers. Until measured: **unverified**.

### 10.4 Reporting rule

Every bundle and every user report from this slice carries the three
axes as either *measured numbers with method* or the explicit words
"not yet measured". Identity PASS must never be phrased so it sounds
like a speed or safety result.

---

## 11. Risks and open questions (for the user / later slices)

1. **Trusting trust**: `stage2 == stage3` does not audit `stage0`.
   Options when the seed exists: keep `stage0` small enough to audit by
   hand; diverse double-compiling (build `S` with an independent
   compiler and compare). Decision owed; not blocking this spec.
2. **`stage0` subset vs full `S`** (§3.4): decides stage numbering and
   how constrained compiler authors are. Owed by the bootstrap slice.
3. **Output format**: ELF assumed in §8.2 examples. If Pirbaba emits its
   own format or assembly text then assembles, §8.2 tooling changes;
   the procedure (§5–§7) does not.
4. **Linker/assembler dependence**: if external `ld`/`as` are in `R`,
   their versions are pinned in the recipe and their determinism is
   part of the proof surface. Internal linker/assembler removes that
   dependency but adds compiler scope. Owed.
5. **ISA baseline**: `R` must pin a CPU baseline (no `-march=native`
   equivalent) or T11 will fail and, worse, `stage2` may not run on
   older machines. Baseline choice owed.
6. **Where bundles live** and whether hashes get signed/published:
   user decision at first PASS (A3/A8).
7. **Trilingual wording** in §3.6 is draft; user review owed before it
   ships in the harness (charter 1:1:1 is about parity, and the exact
   Bangla/Banglish phrasing is the user's call).

---

## 12. Summary

```text
stage1 = stage0(S)     assembly seed compiles the compiler
stage2 = stage1(S)     first self-compiled compiler
stage3 = stage2(S)     must be byte-identical to stage2

Proof  = pinned S + pinned R + scrubbed env + cmp + SHA-256 + bundle
Gate   = §9 A1–A8, including negative controls that prove it can fail
Today  = specification only. No seed, no compiler, no stages, no hashes,
         no C/Rust/Go numbers. Unimplemented and unverified.
```
