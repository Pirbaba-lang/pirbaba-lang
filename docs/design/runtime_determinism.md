# 60 — Runtime Determinism v2: Reproducible Builds, Hash Seeds, Timestamps, Parallel Compile Determinism

> **Status: SPEC / DESIGN ONLY — UNIMPLEMENTED.**
> Nothing in this document is implemented, wired, tested, or measured in Pirbaba
> as of this writing. The repository at `~/workspace/pirba` contains no compiler,
> runtime, build driver, or test harness that enforces any rule below. Every
> "must" is a requirement on a future implementation, not a claim about current
> behaviour. No counts, benchmarks, or pass rates are asserted. Acceptance is
> defined so a future implementer can prove — or fail — each rule mechanically.
>
> Slice: deterministic / reproducible builds, hash seed policy, timestamp
> policy, and parallel-compilation determinism. Out of scope: language
> semantics, optimiser correctness, floating-point reproducibility across
> architectures (noted only where it interacts), cryptographic signing,
> package registry / supply-chain attestation format, and sandboxing.
> Those belong to their own slices; this slice defines the determinism
> contract they must not violate.

---

## 1. Why determinism is a language-level contract, not a build flag

A compiler whose output depends on wall-clock time, process randomness,
filesystem enumeration order, thread scheduling, or the builder's username
cannot be:

- **cached soundly** — a cache key that does not capture an input that
  changes output will serve stale or wrong artifacts;
- **debugged by bisection** — "works on my machine" becomes unanswerable
  when the two machines did not, in fact, build the same program;
- **audited** — a third party cannot verify that a shipped binary
  corresponds to the claimed source (the reproducible-builds goal);
- **incrementally compiled soundly** — fingerprinting (§7) is meaningless
  if identical inputs fingerprint differently run to run;
- **parallelised safely** — nondeterminism that is merely annoying serially
  becomes flaky, order-dependent failure under parallelism.

Therefore Pirbaba v2 treats determinism as a **default, always-on invariant**,
not an opt-in `--reproducible` mode. A mode that is off by default is a mode
that is untested in practice and broken when needed. Escape hatches exist
(§4.4, §5.4) but they are explicit, recorded in artifact metadata, and
excluded from the reproducibility guarantee — loudly, not silently.

### 1.1 Definitions

| Term | Meaning in this spec |
|---|---|
| **Deterministic build** | Same declared inputs (§2.1) on the same toolchain version produce bit-identical output artifacts, regardless of time, host, user, working directory, environment (beyond declared inputs), or thread count/scheduling. |
| **Reproducible build** | A deterministic build that an independent party can recreate from source + declared inputs and obtain bit-identical artifacts (modulo the explicitly listed non-reproducible metadata in §2.4, which must be separable). |
| **Declared input** | Anything permitted to influence output: source bytes, dependency artifacts by content hash, compiler version + flags, target triple, declared environment variables (§2.2), `SOURCE_DATE_EPOCH` (§5). |
| **Undeclared input** | Everything else: wall clock, RNG, PID, hostname, username, absolute paths, filesystem order, locale, thread scheduling, ASLR addresses, hash-map iteration order seeded per-process. Undeclared inputs **must not** influence output bytes. |
| **Artifact** | Any emitted file: object, archive, executable, shared library, debug info, generated source, lockfile, manifest, diagnostic output in machine-readable mode. |
| **Build identity** | Content hash (SHA-256, §3.3) of an artifact's bytes. Two artifacts are "the same" iff identities match. |

### 1.2 Non-goals (explicit)

1. **Cross-architecture bit-identity.** Different target triples, CPU
   feature selections, or ABI choices are different declared inputs and may
   legitimately produce different bytes. Determinism is per declared-input set.
2. **Cross-toolchain-version bit-identity.** A compiler upgrade may change
   output. It must do so deterministically, and the version is a declared input.
3. **Deterministic *runtime* behaviour of user programs** (e.g. whether a
   Pirbaba program's own hash map iterates in a stable order) — except where
   §4 fixes the seed policy the runtime exposes. Scheduling of user threads,
   I/O timing, etc. are not governed here.
4. **Hiding nondeterminism by normalising after the fact** (e.g. stripping
   timestamps from a finished binary with a post-processor as the *only*
   mechanism). Normalisation at emission (§5.3) is required; post-hoc
   scrubbing is a fallback, not the design, because it cannot fix
   order-dependent codegen.

---

## 2. The reproducibility contract

### 2.1 Declared inputs (exhaustive)

Output bytes may depend **only** on:

1. Source file bytes (after no transformation other than the language's
   specified newline/encoding normalisation, which must itself be
   locale-independent).
2. Dependency artifacts, identified by content hash, not by path or mtime.
3. Compiler identity: exact version string + build hash of the compiler
   itself (so a locally patched compiler is a different declared input).
4. Compilation flags, in canonicalised form (§6.4): flag order on the
   command line must not matter where flags commute; where they do not
   commute (e.g. last-wins `-O` level), the resolved effective value is the input.
5. Target descriptor: triple, CPU model/feature set, ABI, linker identity
   and version, sysroot identity by content hash.
6. Declared environment variables, allow-listed per §2.2.
7. `SOURCE_DATE_EPOCH`, if set, per §5.2.
8. Build profile (debug/release/etc.) as resolved effective settings.

Anything not on this list influencing output is a **bug**, severity equal to
a miscompilation, because it silently invalidates caching and audit.

### 2.2 Environment variables

- The compiler must **not** read arbitrary environment variables into output.
  In particular: `USER`, `HOME`, `HOSTNAME`, `PWD`, `TZ`, `LANG`/`LC_*`,
  `RANDOM`, and any `*_SEED` not defined by this spec must not affect bytes.
- Allow-list (initial, extensible only by spec change):
  `SOURCE_DATE_EPOCH` (§5), `PIRBABA_HASH_SEED` (§4.4, recorded, breaks
  reproducibility guarantee), `PIRBABA_BUILD_PATH_REMAP` (§6.2, if the
  remapping itself is to be a declared input rather than derived).
- Locale must not affect: sorting, case folding, number formatting,
  diagnostic ordering, or identifier handling. All internal sorting is by
  raw bytes / Unicode scalar value with a specified collation (§6.1), never
  `strcoll` or locale-aware comparison.
- Timezone must not affect any emitted timestamp (§5).

### 2.3 Filesystem inputs

- Directory enumeration order (`readdir`) is unspecified on every OS and
  must never reach output: glob expansion, module discovery, and archive
  member collection are sorted (§6.1) before use.
- File metadata — mtime, atime, inode, permissions (except the executable
  bit as an output property), ownership — must not influence output bytes.
  In particular, "newer than" logic belongs to the build driver's
  *scheduling* decisions, never to artifact contents, and incremental
  correctness must rest on content hashes (§7), not mtimes.
- Symlink vs. real path, relative vs. absolute invocation path, and
  trailing-slash differences for the same input must produce identical output
  (§6.2 path remapping).

### 2.4 Permitted non-reproducible metadata (separable only)

If a format genuinely requires a unique value (e.g. a build-id that some
linkers derive from content — content-derived is fine and preferred), it
must be either:

- **content-derived** (hash of the rest of the artifact — deterministic), or
- **separable**: stored in a clearly delimited section/field that
  verification tooling can zero/exclude, and documented here by amendment.

Random UUIDs, timestamps-as-identity, and hostnames embedded "for debugging"
are forbidden in artifacts. Debug info is an artifact (§1.1) and is held to
the same standard; "it's only debug info" is not an exemption, because debug
info is shipped, cached, and compared.

---

## 3. Hashing: one function, specified uses

### 3.1 Two different jobs, two different hashes — do not conflate

| Job | Requirement | Choice (proposed) |
|---|---|---|
| **Identity / fingerprint** (cache keys, artifact identity, dependency pinning) | Collision resistance, stability across versions and platforms, specified test vectors | SHA-256 |
| **Hash-table hashing** (in-memory maps/sets in compiler and runtime) | Speed, DoS resistance where keys are attacker-controlled, but **iteration order must not leak** (§4) | A specified non-cryptographic hash (e.g. SipHash-1-3 with fixed keys, or FxHash-style multiply-rotate) — final choice is an implementation decision recorded with test vectors |

Using the fast hash for identity invites collisions in caches; using SHA-256
for every hash-table probe wastes compile time. Using either with a
per-process random seed where order can leak is the bug §4 exists to prevent.

### 3.2 Stability rules

- Identity hashes are **versioned**: cache/fingerprint formats carry a
  format version; changing the hash function or the hashed byte layout bumps
  the version and invalidates old caches explicitly rather than colliding.
- Hashed byte layouts are specified field-by-field (length-prefixed or
  fixed-width, explicit endianness — little-endian — no padding bytes, no
  pointer values, no struct-layout dependence). Hashing an in-memory struct
  image is forbidden.
- Hash inputs must not include: absolute paths (use remapped/logical paths,
  §6.2), timestamps (§5), PIDs, addresses, or iteration-order-dependent
  sequences (sort first, §6.1).

### 3.3 Artifact identity

`identity(artifact) = SHA-256(artifact_bytes)`, hex-encoded lowercase when
printed. Build manifests (§8.3) record identities of inputs and outputs so
reproducibility can be checked without trusting timestamps.

---

## 4. Hash seed policy

### 4.1 The failure mode

A hash map with a per-process random seed (the default in several
mainstream runtimes, deliberately, as a HashDoS defence) iterates in a
different order every run. If any compiler pass iterates such a map and
emits in iteration order — symbol tables, constant pools, string tables,
diagnostics, linker input order, codegen worklists — output differs run to
run with identical inputs. This is the single most common cause of
nondeterministic compiler output in practice, ahead of timestamps.

### 4.2 Policy: fixed seed inside the compiler, order never leaks

1. **Compiler-internal maps/sets use a fixed seed** (constant keys compiled
   into the compiler, identical for every invocation of a given compiler
   version). Iteration order is therefore stable for a given insertion
   sequence — necessary, but **not sufficient** (see rule 2).
2. **Emission order must not depend on hash iteration order at all**, even
   with a fixed seed. Anything emitted in sequence is sorted by a specified
   key (§6.1) or ordered by a specified structural rule (declaration order,
   dependency topological order with sorted tie-breaking). Rationale: fixed
   seed + changed insertion order (e.g. from parallel discovery, §7) still
   permutes output; sorting is robust to both.
3. **No address-based hashing.** Hashing a pointer, or using object identity
   (`id()`, address) as a map key whose iteration order reaches output, is
   forbidden: ASLR and allocation order make it nondeterministic. Interned
   symbols/strings get sequential IDs assigned in a deterministic order
   (sorted or first-use in a deterministic traversal), never address-derived.
4. **Set/map types in compiler code must make the safe thing easy:** the
   standard internal collections are either ordered maps (tree, sorted
   iteration) or fixed-seed hash maps paired with a `sorted_entries()`
   emission helper. Reaching for a randomly-seeded map in compiler code
   requires an explicit, reviewed exception with a comment proving order
   cannot leak.

### 4.3 Runtime (user programs)

- The Pirbaba standard library's default hash map, if it uses randomised
  seeding for HashDoS resistance, must document that iteration order is
  **unspecified and varies per process**, and programs must not depend on
  it. That is a runtime-semantics decision for the stdlib slice; this slice
  requires only that (a) it is documented, (b) a deterministic alternative
  (ordered map, or fixed-seed map) exists, and (c) the compiler itself never
  uses the randomised variant (§4.2).
- If the runtime exposes a seed override for testing, it follows §4.4.

### 4.4 Seed override escape hatch

- `PIRBABA_HASH_SEED=<u64 decimal or 0x-hex>` may override the fixed seed
  **for debugging** (e.g. to hunt order-dependence bugs by varying the seed
  and checking output invariance — see test T4, §9).
- When set to anything other than the default, the build is **not**
  reproducible-guaranteed, and the value must be recorded in the build
  manifest (§8.3) and warned on stderr. Silent acceptance is forbidden.
- Invalid values are a hard error (exit non-zero, no artifact emitted),
  never silently clamped or ignored — consistent with the project's
  configuration rule: invalid values rejected, never panic, never silent clamp.
- Crucially, correct code (§4.2 rule 2) produces **identical output for any
  seed**. The override exists to prove that; if changing the seed changes
  output, that is a §4.2 violation to fix, not a supported configuration.

---

## 5. Timestamp policy

### 5.1 Rule: no wall clock in artifacts

No artifact byte may be derived from the current time, date, or any file's
mtime/atime. This includes: object/archive headers, executable headers,
debug info, generated source headers ("generated on …"), embedded version
resources, zip/tar containers produced by the toolchain, and lockfiles.

### 5.2 `SOURCE_DATE_EPOCH`

Following the reproducible-builds convention:

- If a timestamp is *required* by a format (a field that must contain a
  plausible time), its value is `SOURCE_DATE_EPOCH` (seconds since Unix
  epoch, UTC) when set; otherwise a **fixed constant** (proposed: `0`, or
  the format's epoch minimum if `0` is invalid in that format — recorded
  per format in §5.3).
- `SOURCE_DATE_EPOCH` is a declared input (§2.1): two builds with different
  values may differ in exactly those fields and nowhere else.
- Parsing is strict: non-numeric, negative, or overflowing values are a
  hard error, not a fallback to wall clock. Falling back to "now" on parse
  failure would convert a typo into silent nondeterminism.
- The compiler must not *also* embed the current time elsewhere "for
  information". Build provenance (when/where/who built it) belongs in a
  separate, separable attestation/manifest (§8.3), never interleaved into
  artifact bytes that are supposed to reproduce.

### 5.3 Per-format normalisation table (to be completed at implementation)

Each emitted format gets a row before it ships; "we didn't think about it"
is how timestamps leak. Template:

| Format | Timestamp / identity fields | Normalised value | Notes |
|---|---|---|---|
| Object file (ELF/Mach-O/COFF as applicable) | e.g. COFF `TimeDateStamp`; ELF has none by default | `SOURCE_DATE_EPOCH` or `0`; prefer content-hash build-id | COFF also has a deterministic-mode convention (`/Brepro`-style: timestamp = content hash) — evaluate and record choice |
| Static archive (`.a`) | Member header mtime/uid/gid/mode | mtime = epoch value above; uid/gid = `0`; mode = fixed `0644` (or `0755` where executable) | "Deterministic archive" mode, as in GNU `ar D`; member order sorted (§6.1) |
| Executable / shared lib | Build-id, version resource, debug directory timestamps | Content-hash build-id; other fields per epoch rule | No random UUIDs (§2.4) |
| Debug info (DWARF/PDB) | Compilation directory, producer string, timestamps, GUIDs | Remapped paths (§6.2); producer = compiler version only; GUID = content-derived or epoch-derived per format rules | PDB GUID/age handling needs explicit design if Windows is targeted |
| Generated source | Header comments | No date; generator name + version + input hash permitted | Input hash is deterministic and useful |
| Container (zip/tar) if toolchain emits | Entry mtimes, uid/gid, ordering, extra fields | Epoch rule; uid/gid `0`; entries sorted; no host-specific extra fields | Zip epoch minimum is 1980-01-01; clamp-and-record if epoch value is earlier |
| Lockfile / manifest | "Generated at" fields | Forbidden; record input hashes + compiler version instead | §8.3 |

### 5.4 Escape hatch

A flag such as `--embed-build-time` may exist for local debugging, subject
to the same rules as §4.4: explicit, warned, recorded in the manifest,
excluded from the reproducibility guarantee. It must never be implied by
another flag or by a build profile.

---

## 6. Ordering, paths, and canonicalisation

### 6.1 Sorting is specified, total, and locale-free

- Every sequence that reaches output and whose order is not semantically
  fixed by the source (declaration order, statement order) is sorted by a
  specified total order: raw byte order for paths/names (with `/` as the
  separator in logical paths regardless of host OS), numeric order for IDs,
  and explicit tie-breakers so the order is total (no "equal" elements
  whose relative order falls back to insertion or hash order).
- Sorting must be **stable-or-total**: either the key is total, or a stable
  sort over a deterministically-ordered input. Unstable sort over a
  nondeterministically-ordered input is a determinism bug even if the
  comparator is correct.
- Case sensitivity: byte order, always. Filesystem case-insensitivity
  (macOS/Windows) must not merge or reorder distinct logical names; if two
  inputs differ only by case on a case-insensitive filesystem, that is an
  error to report, not a silent pick.

### 6.2 Path remapping

- Absolute paths must not appear in artifacts (debug info, `__FILE__`-like
  constructs, panic messages embedded in binaries, dependency files in
  reproducible mode). Paths are remapped to logical forms:
  source root → `.` (or a fixed placeholder such as `/pirbaba/src`),
  dependency root → a placeholder keyed by package name+version+hash,
  sysroot → placeholder, build directory → placeholder.
- The same source tree checked out at `/home/alice/proj` and
  `C:\Users\bob\proj` must produce identical artifacts (given equal other
  declared inputs). Path separators in emitted logical paths are `/`.
- Remapping rules are part of the declared inputs if user-configurable;
  the defaults are fixed constants, not derived from `$HOME` or cwd.
- Diagnostics shown to the user on stderr may show real paths (they are not
  artifacts); machine-readable diagnostic output that is captured as an
  artifact follows the remapping rule. The distinction must be explicit in
  the diagnostics slice.

### 6.3 Numbers, floats, and text encoding in output

- Integers in artifacts: specified width and endianness; no host-layout
  leakage.
- Floating-point constants emitted into artifacts: bit patterns must be
  derived by a specified, platform-independent algorithm (correctly-rounded
  decimal→binary conversion), not by the host's `strtod` quirks or x87
  excess precision. Constant folding of float arithmetic at compile time
  must follow the language's specified rounding, identically on every host;
  if the implementation cannot guarantee that for an operation, it must not
  fold it (emit runtime computation) rather than fold it host-dependently.
- Text artifacts: UTF-8, LF line endings, final newline specified per
  format, no BOM unless the format requires it, no locale-dependent
  formatting of numbers/dates.

### 6.4 Flag and configuration canonicalisation

- Effective configuration (after profile + flags + config files + declared
  env) is canonicalised into a sorted key=value form; that canonical form
  is what is hashed into fingerprints (§7) and recorded in the manifest.
- Config files discovered by walking up directories from cwd are a
  determinism hazard: the discovered set depends on where the build is
  invoked from. Either discovery is anchored to the project root (a
  declared input), or the resolved config contents are hashed as an input
  and recorded. "Whatever was in a parent directory" must never be an
  undeclared input.

---

## 7. Parallel compilation determinism

Parallelism must change **wall-clock time only** — never output bytes,
diagnostic content/order (in machine-readable mode), or success/failure
outcome for a given input set.

### 7.1 Sources of parallel nondeterminism (checklist)

1. **Completion-order emission:** workers finish in scheduling-dependent
   order; results are appended in completion order (archive members, link
   inputs, merged diagnostics, generated index files).
2. **Shared mutable state:** a global symbol/string interner, counter, or
   cache whose assignment order depends on which worker arrives first
   (IDs, string-table offsets, constant-pool indices).
3. **Work-stealing traversal:** graph traversal order varies with load, and
   traversal order leaks into emission (see §4.2 rule 2 — same bug, new cause).
4. **Races on first-writer-wins caches:** whichever worker computes a shared
   value first wins; if computations can differ (they must not — §7.2 rule 3),
   output varies.
5. **Resource-dependent decisions:** e.g. inlining or optimisation choices
   influenced by available memory, timeouts, or "did the speculative job
   finish" — forbidden as output inputs.
6. **Error aggregation:** which error is reported first / whether later
   errors are reported at all depends on scheduling; also early-exit
   ("fail fast") cancelling sibling jobs nondeterministically. Outcome
   (success/failure) must be scheduling-independent; diagnostic *set* must
   be too, in deterministic mode.

### 7.2 Rules

1. **Deterministic merge:** parallel results are collected into slots keyed
   by a deterministic identity (module path, sorted index) and merged in
   sorted/structural order, never completion order. This applies to
   artifacts, diagnostics, and manifest entries alike.
2. **Deterministic ID assignment:** IDs that reach output (symbol IDs,
   string-table indices, type IDs) are assigned either (a) in a serial
   deterministic pre-pass, or (b) per-worker in disjoint ranges derived from
   sorted partitioning, then remapped deterministically at merge. A shared
   atomic counter whose values reach output is forbidden.
3. **Pure work units:** each parallel unit's output is a pure function of
   its declared inputs. Shared caches may memoise but must return identical
   values regardless of which worker computed them; cache *hits vs. misses*
   must not change output (including embedded "was cached" markers — none).
4. **Partitioning is not an input:** output must be identical for
   `--jobs=1`, `--jobs=2`, `--jobs=8`, and `--jobs=<more than cores>`, and
   under artificially perturbed scheduling (test T6, §9). Therefore work
   partitioning must not be visible in output: no per-worker shards in final
   artifacts unless shard boundaries are a deterministic function of sorted
   input (not of worker count), and even then merged output is canonical.
5. **No timing-based cutoffs in codegen/optimisation.** Budgets, if any,
   are deterministic counters (instructions visited, nodes expanded), never
   wall-clock deadlines that fire differently under load.
6. **Deterministic diagnostics:** in machine-readable mode, diagnostics are
   sorted by (remapped path, line, column, code) with a total tie-breaker.
   Human stderr output should follow the same order; if streaming output
   makes that impractical, the deviation is documented and the
   machine-readable mode remains the deterministic contract.
7. **Failure determinism:** if any unit fails, the build fails; the reported
   error set is the full deterministic set (or a deterministic prefix by
   sorted order with a specified cap), not "whichever failed first".
   Cancellation of sibling work for speed is permitted only if it cannot
   change the reported set — in practice: collect-or-cap deterministically,
   or document fail-fast as a non-deterministic-diagnostics mode excluded
   from the guarantee (like §4.4/§5.4, explicit and recorded).

### 7.3 Incremental compilation and fingerprinting

- Fingerprint of a unit = SHA-256 over canonicalised declared inputs
  (§2.1, §6.4): source bytes, dependency fingerprints, effective config,
  compiler version. Not mtimes, not paths, not worker identity.
- A cache hit must produce bytes identical to a cache miss recomputation.
  Cache storage format is versioned (§3.2); a version mismatch is a miss,
  never a best-effort reuse.
- Incremental reuse must not embed history: an artifact built incrementally
  after ten edits is bit-identical to a clean build of the same inputs.
  (This is the property users actually feel; test T7, §9.)
- Dependency discovery (which files a unit reads) must be complete and
  deterministic: if a unit reads a file not in its declared inputs, that is
  a bug — it breaks both determinism and incremental soundness. Sandboxed
  or traced input checking is the strong form; at minimum, tests (§9)
  perturb undeclared inputs and require invariance.

---

## 8. Build driver and manifest

### 8.1 Invocation independence

Identical declared inputs produce identical artifacts regardless of:
invoking cwd (given same project root), relative vs. absolute paths on the
command line, umask (output permissions are set explicitly per artifact
kind, not inherited), environment beyond §2.2, hostname/username, and
whether stdin is a terminal (no TTY-dependent output bytes in artifacts;
colour codes never in artifacts).

### 8.2 Linker and external tools

- The linker is part of the toolchain declared input (§2.1): its identity
  and version are recorded; its own nondeterminism (input order sensitivity,
  timestamp/UUID embedding, parallel-link merge order) must be controlled
  by passing inputs in sorted order and enabling its deterministic modes
  where they exist, or by using a linker that guarantees deterministic
  output for identical inputs. Which linker, and proof, is an
  implementation deliverable — not assumed here.
- Any external tool invoked during the build (assembler, archiver,
  code generator) is held to the same contract and listed in the manifest.

### 8.3 Build manifest (separable provenance)

Each build may emit a manifest recording: compiler version + build hash,
canonical effective config (§6.4), declared env values actually used
(including `SOURCE_DATE_EPOCH` and any §4.4/§5.4 escape-hatch values),
input identities, output identities, target descriptor, linker/tool
identities. The manifest is **not** embedded in artifacts; it is the
separable place where provenance lives (§5.2). Manifest format itself is
deterministic (sorted keys, §6.3 text rules) except for explicitly marked
provenance fields (build wall-clock time, hostname) which, if present, are
confined to a clearly delimited section so the rest can be diffed.

---

## 9. Test plan (specification — none of this exists yet)

All tests are black-box over artifact identity (§3.3) unless stated.
"Identical" means SHA-256 equality of every artifact, not "looks similar".

| ID | Test | Procedure | Pass condition |
|---|---|---|---|
| T1 | Repeat build | Build fixture project twice, clean dirs, same machine | All artifact identities equal |
| T2 | Time invariance | Build; advance/fake system clock (or wait + set `SOURCE_DATE_EPOCH` unset vs. set) | Without epoch: identical. With differing epoch: differ only in §5.3-listed fields (verified by field-aware diff, not just "different") |
| T3 | Path/host invariance | Build same tree at two different absolute paths, different `USER`/`HOME`/`HOSTNAME`/`TZ`/`LANG`, different cwd, relative vs. absolute invocation | Identical artifacts |
| T4 | Hash-seed invariance | Build with several `PIRBABA_HASH_SEED` values (§4.4) | Identical artifacts for every seed; manifest records seed; warning emitted |
| T5 | Filesystem-order invariance | Create inputs in shuffled creation order; shuffle directory entries where the FS permits; vary mtimes/permissions/umask | Identical artifacts |
| T6 | Parallel invariance | Build with `--jobs=1,2,4,8,64`; repeat `--jobs=8` many times under CPU load / injected scheduling delays | Identical artifacts and identical machine-readable diagnostics every run |
| T7 | Incremental = clean | Build, edit, rebuild incrementally through several edit sequences (including reverting to original) | Final artifacts identical to clean build of final inputs; reverted tree reproduces original identities |
| T8 | Cache soundness | Build with cold cache, warm cache, and cache populated by a different path/user | Identical artifacts in all cases |
| T9 | Error determinism | Fixture with multiple errors across modules; build serially and in parallel, repeatedly | Same failure outcome; same diagnostic set and order (machine-readable) |
| T10 | Escape-hatch honesty | Build with `--embed-build-time` / non-default seed | Warning emitted, manifest records it, artifacts excluded from guarantee — and T1–T9 fixtures never enable these |
| T11 | Cross-machine reproducibility | Build fixture on two machines/OS installs with same declared inputs (CI matrix) | Identical artifacts, or every differing field is a documented §2.4 separable field |
| T12 | Float/constant determinism | Fixture exercising decimal float literals, constant folding, string/symbol table emission | Identical artifacts across hosts in T11 matrix |
| T13 | Negative tests | Invalid `SOURCE_DATE_EPOCH`, invalid `PIRBABA_HASH_SEED`, case-colliding inputs on case-insensitive FS | Hard error, non-zero exit, no artifact emitted, error message names the offending variable/value |

Fixture requirements: at least one fixture must be large enough to exercise
parallel scheduling variance (many modules, uneven sizes), one must exercise
archives + debug info + generated source, and one must contain hash-heavy
emission (many symbols/strings/constants). A hello-world fixture passing
T1–T13 proves almost nothing and must not be reported as determinism proven.

Flakiness policy: a determinism test that fails intermittently is a
**product bug until proven otherwise**, never quarantined as "flaky test"
without a root-cause write-up. Nondeterminism is exactly the bug class that
presents as flakiness.

---

## 10. Acceptance criteria

This slice is accepted only when **all** of the following are demonstrated
with evidence (commands + artifact hashes + CI run references), not asserted:

- [ ] A1. T1–T13 implemented in the test suite and passing in CI, on the
      fixture set described in §9 (not only hello-world).
- [ ] A2. §5.3 table completed for every format the toolchain actually
      emits, with the normalisation implemented at emission, and T2's
      field-aware diff covering each listed field.
- [ ] A3. Compiler-internal collections audited against §4.2: no
      randomly-seeded map, no address-based hashing, no emission in hash
      iteration order; audit method stated (grep/lint/type-level prevention)
      so it stays true as code grows.
- [ ] A4. Parallel merge, ID assignment, diagnostics, and failure handling
      shown to follow §7.2, with T6/T9 evidence including `--jobs=1` vs.
      high-jobs identity.
- [ ] A5. Fingerprint/cache design (§7.3) implemented with versioned
      format; T7/T8 passing.
- [ ] A6. Manifest (§8.3) emitted, deterministic apart from its delimited
      provenance section, recording escape-hatch use (§4.4/§5.4) — T10.
- [ ] A7. Path remapping (§6.2) demonstrated by T3 across two distinct
      absolute paths (and across OSes in T11 if multi-OS is claimed).
- [ ] A8. Documentation for users: what is guaranteed, what the declared
      inputs are, how to verify reproducibility themselves (rebuild +
      compare hashes), and what the escape hatches cost. Trilingual parity
      (English / Bangla / Banglish) applies to user-facing docs per project
      rule — owed at implementation time, not claimed here.
- [ ] A9. Any known nondeterminism remaining is listed explicitly as a
      known-issue with a tracking reference. An empty list must be a
      measured claim (T1–T13 green), not an assumption.

Until A1–A9 hold, the honest status line for this slice is:
**specified, unimplemented, unverified.**

---

## 11. Comparative criteria: C, Rust, Go

How the reference ecosystems handle this problem, what Pirbaba should adopt,
and what to avoid. (Descriptions are of well-known, documented behaviour of
those toolchains; they are design inputs, not measurements of Pirbaba.)

### 11.1 C / C++ (GCC, Clang, GNU toolchain)

- **Strengths to adopt:** `SOURCE_DATE_EPOCH` convention originates here
  (reproducible-builds project); `-Wdate-time` warns on `__DATE__`/`__TIME__`;
  `-ffile-prefix-map` / `-fdebug-prefix-map` / `-fmacro-prefix-map` are the
  model for §6.2; deterministic archives (`ar` `D` mode: zeroed
  uid/gid/mtime, sorted-ish behaviour) model §5.3; `-frandom-seed=<string>`
  exists precisely because symbol hashing/coverage data otherwise varied —
  Pirbaba's fixed seed (§4.2) is the same idea made default and non-optional.
- **Weaknesses to avoid:** determinism is opt-in flag soup assembled by the
  builder; defaults embed paths, timestamps (COFF), and build-directory
  info; `__DATE__`/`__TIME__`/`__TIMESTAMP__` macros are ambient
  nondeterminism available to any source file. Pirbaba must not provide
  ambient time/date/host macros; if a build-time value is ever exposed to
  source, it is `SOURCE_DATE_EPOCH`-derived and declared (§5.2).
- **Criterion:** Pirbaba matches C's *best achievable* reproducibility
  (with all flags set correctly) **by default, with no flags**.

### 11.2 Rust (rustc, Cargo)

- **Strengths to adopt:** deterministic-by-default posture — rustc uses
  fixed-seed hashing internally (FxHash-style) and stable sorting in
  codegen paths; `--remap-path-prefix` models §6.2; Cargo's fingerprinting
  is content/metadata-based and its unit graph is deterministic; incremental
  compilation is designed around fingerprint equality. The Rust project's
  own reproducibility work (and `rustc`'s `-C` options such as
  `force-frame-pointers`-style explicitness) shows determinism treated as a
  compiler invariant with regression tests — the model for §9/§10.
- **Weaknesses / cautions:** proc-macros and `build.rs` are arbitrary code
  that can embed time/randomness/paths — the ecosystem's biggest
  reproducibility hole, mitigated only by convention and tools like
  `cargo`'s environment restrictions. If Pirbaba ever has build-time code
  execution or macros with I/O, it needs a sandbox/declared-input regime
  (§7.3) from day one, not retrofitted. Also note: hash-map randomisation
  in the *standard library* (`HashMap` with SipHash random keys) is exactly
  §4.3's documented-unspecified-order choice — fine for user programs,
  forbidden inside the compiler.
- **Criterion:** Pirbaba matches Rust's default determinism and fingerprint
  discipline, and closes the build-script hole by design rather than
  convention if/when build-time execution exists.

### 11.3 Go (gc, go command)

- **Strengths to adopt:** the strongest default story of the three:
  builds are reproducible by default for identical inputs; `-trimpath`
  (now effectively default in module mode) removes filesystem paths;
  build IDs are content-derived; the build cache is content-addressed
  (action IDs over inputs) — the model for §7.3; `go version -m` embeds
  module/version provenance in a structured, separable way — close to
  §8.3's manifest idea. Parallel package compilation with deterministic
  output is proven at scale here.
- **Weaknesses / cautions:** cgo reintroduces the host C toolchain as an
  undeclared-input risk; `//go:embed` and generated files are only as
  deterministic as their inputs; VCS stamping (`-buildvcs`) embeds
  repository state — useful provenance, but it must be recognised as a
  declared input that changes output when the tree is dirty, exactly the
  §8.3 separable-provenance trade-off. Pirbaba should decide explicitly
  whether VCS state is a declared input or excluded, and document it;
  silently embedding it would violate §2.1.
- **Criterion:** Pirbaba matches Go's "reproducible unless you asked
  otherwise" default and content-addressed caching, with VCS/provenance
  stamping opt-in, declared, and separable.

### 11.4 Summary table

| Concern | C | Rust | Go | Pirbaba v2 (this spec) |
|---|---|---|---|---|
| Default posture | Opt-in flags | Deterministic by default, mostly | Reproducible by default | Deterministic by default, always (§1) |
| Hash seed (compiler) | `-frandom-seed` opt-in | Fixed seed internal | Deterministic internal | Fixed seed + no order leakage (§4.2) |
| Hash seed (runtime map) | n/a (library choice) | Randomised, order unspecified | Randomised iteration (deliberate) | Documented unspecified + deterministic alternative (§4.3) |
| Timestamps | `SOURCE_DATE_EPOCH` convention, `__DATE__` hazard | No ambient time macros | No ambient time; VCS stamp optional | Epoch rule, no ambient macros (§5) |
| Paths | `-ffile-prefix-map` opt-in | `--remap-path-prefix` | `-trimpath` default-ish | Remapped by default (§6.2) |
| Parallel determinism | Make-level, builder's problem | Deterministic unit graph | Deterministic, content-addressed cache | §7.2 rules + T6 proof |
| Build-time code hole | Makefiles / generated files | `build.rs`, proc-macros | cgo, `go:generate` (manual) | Declared-input/sandbox regime required before any such feature (§7.3) |
| Provenance | External (attestations) | Limited embedded | `go version -m`, buildvcs | Separable manifest (§8.3) |

---

## 12. Open questions (decisions owed before implementation)

1. Final choice of fast hash (§3.1) and its test vectors; whether the
   runtime deterministic map and compiler map share it.
2. Linker choice and its determinism guarantees (§8.2), especially for
   parallel linking and COFF/PDB if Windows is a target (§5.3).
3. Whether VCS state is a declared input, separable provenance, or excluded
   (§11.3) — must be decided and documented, not defaulted into.
4. Exact fixed epoch constant per format where `0` is invalid (§5.2/§5.3).
5. Whether human-mode diagnostics stream (documented deviation, §7.2
   rule 6) or buffer for deterministic order.
6. Sandbox/tracing mechanism for enforcing declared inputs if build-time
   code execution is ever added (§7.3, §11.2).
7. Float constant-folding scope: which operations are folded with
   specified rounding vs. emitted for runtime evaluation (§6.3).

None of these block adopting the contract (§2); all of them block claiming
acceptance (§10).

---

## 13. Honest status

- Implemented: **nothing in this document.**
- Tested: **nothing** — T1–T13 are a test specification, not a test suite.
- Measured: **nothing** — no hashes, timings, or comparisons exist yet.
- Next step when this slice is scheduled: implement §4.2 + §5 + §6.1/§6.2
  in the compiler core first (they are cheapest before code volume grows),
  then §7 parallel merge, then §8.3 manifest, proving each with the
  corresponding §9 tests before claiming it.
