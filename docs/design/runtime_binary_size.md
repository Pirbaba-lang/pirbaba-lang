# 57 — Runtime Binary Size, Dead-Strip, Section GC, and Build Space / Cache Layout (v2)

| Field | Value |
|---|---|
| Status | **SPEC / DESIGN ONLY — UNIMPLEMENTED** |
| Repo state at writing | Bootstrap skeleton only (`CHARTER.md`, `README.md`, empty `asm/ bench/ tests/`, `docs/design/`) |
| Compiler / runtime / linker code for this slice | **None exists. Nothing in this document is built, measured, or verified.** |
| Primary target assumed | Linux x86-64, ELF (per charter: assembly-written bootstrap seed). Other formats are future work, §11. |
| Charter constraints | Trilingual 1:1:1 (EN = Bangla = Banglish); fast as C; memory-safe as Rust; compile-fast as Go; accurate over volume |

> Honesty rule for this slice: every number below is either (a) a *proposed budget / gate to be ratified by measurement*, or (b) a *measurement procedure*. No size, speed, or compile-time claim is made for Pirbaba, because there is no Pirbaba binary to measure yet. Any future revision that states a number must cite the exact commit, command lines, machine, and raw tool output that produced it.

---

## 1. Purpose and scope

Define how Pirbaba will:

1. **Keep produced binaries small** — by construction (fine-grained sections, reachability-based dead-strip), not by post-hoc heroics.
2. **Dead-strip / section-GC** unreachable code, data, strings, and metadata at link time, safely.
3. **Report size** so regressions are visible, attributable to a symbol/section/module, and gateable in CI/local checks.
4. **Lay out build space and caches** so builds are fast (Go-class compile time), incremental, parallel-safe, disk-bounded, and reproducible — without cache poisoning or unbounded growth on a small-RAM/disk machine.

### 1.1 Non-goals (v2)

- No packer/compressor-as-default (UPX-style). Compression, if ever offered, is an explicit opt-in post-step, never counted in headline size, and must disclose startup/RAM cost.
- No obfuscation. Stripping symbols is a size/privacy choice, not a security boundary; docs must not claim otherwise.
- No whole-program closed-world assumption by default: separately compiled modules, FFI exports, and dynamic loading must keep working (§5.4).
- No silent size/speed trade: any size optimisation that can cost runtime speed is profile-gated and measured (§3, §10).
- No new language keywords are ratified by this document. Proposed flag/diagnostic names (§9) are drafts pending the canonical trilingual glossary.

---

## 2. Definitions (so numbers cannot be gamed)

| Term | Definition used in all reports |
|---|---|
| **File size** | Bytes of the final artifact on disk (`stat` size). Headline number, always with profile + strip level attached. |
| **Load size** | Sum of `PT_LOAD` segment `p_memsz` (ELF program headers) — what the loader maps, incl. `.bss`. |
| **Text / data / bss** | As reported by `size -A` (Berkeley format forbidden in reports; section-level only). |
| **Stripped size** | File size after the profile's strip level (§3.2). Never compare a stripped Pirbaba binary against an unstripped C/Rust/Go one, or vice versa. |
| **Dead bytes** | Input section bytes discarded by section GC, reported per object/module (§6.3). |
| **Padding bytes** | Alignment gaps inside/between sections, reported separately — padding is a real cost and a common silent regression. |
| **Build space** | All on-disk state a build creates: intermediates, cache, outputs (§7). Reported as peak and retained. |
| **Cache hit** | An object reused without recompilation whose key (§7.3) matched exactly and whose stored hash verified. Anything else is a miss. |

Rules: (1) report file size **and** load size; (2) always name profile, strip level, static/dynamic linkage, and target triple; (3) debug info is reported as its own line and excluded only when split/stripped identically for every compared toolchain; (4) no rounding to KB in gates — bytes only.

---

## 3. Build profiles and size policy

### 3.1 Profiles (proposed)

| Profile | Intent | Dead-strip | ICF (§5.6) | Debug info | Panic/unwind | Inlining |
|---|---|---|---|---|---|---|
| `dev` | Fast compile, debuggable | On (cheap, section-level) | Off | Full, in-file or split | Unwind + messages | Low |
| `release` | Default shipped binary | On | On (safe subset) | Split file, not in binary | Unwind, trimmed messages | Normal |
| `release-small` | Size-first, opt-in | On, aggressive roots audit | On | None in binary | Abort-on-panic *option*, explicit | Size-tuned thresholds |
| `release-fast` | Speed-first | On | Off if it measurably hurts | Split | Unwind | Aggressive |

Invariants across profiles: memory safety checks required by the language are **not** removed by any profile (bounds checks may only be elided where the compiler *proves* safety, identically in spirit to Rust; a profile flag must never become an `unsafe` backdoor). `release-small` may change panic *strategy* only as an explicit, documented, per-crate choice — never silently.

### 3.2 Strip levels (orthogonal to profile)

`none` → `debug` (drop `.debug_*`, keep symbol table) → `symbols` (also drop `.symtab`/`.strtab`, keep `.dynsym` if dynamic) → `all` (symbols + build-id/notes where legally/technically droppable). Each level must still produce a runnable binary; `all` must warn that crash symbolication then depends on the split debug file + build-id mapping (§6.4).

### 3.3 Size budgets (proposed gates — NOT yet measured, to be ratified)

Budgets exist to catch regressions, not to claim victory. Initial proposal, to be re-based on the first real measurements (§10) and then frozen per release:

| Artifact | Proposed budget (stripped, `release`, dynamic libc) | Rationale |
|---|---|---|
| Hello-world (print one line, exit 0) | ≤ 64 KiB file size | Same order as small C; far below typical Go/Rust defaults |
| Hello-world, static | ≤ 256 KiB | Static runtime + allocator, no libc |
| Empty `main` (return 0) | ≤ 16 KiB dynamic | Measures fixed runtime floor |
| Per-feature delta | Each std feature's marginal cost measured and published (§6.2) | "Pay only for what you use" must be auditable |

If measurement shows these are unachievable or trivially loose, the budget is changed **with the data attached**, not quietly. A budget breach fails the size gate (§10.4) until either fixed or explicitly re-ratified by the user.

---

## 4. Section model (compiler output contract)

Dead-strip quality is decided by how finely the compiler emits sections. Contract for codegen (assembly seed and later self-hosted compiler alike):

1. **One section per function**: `.text.<module>.<fn>` (mangled, stable, deterministic names).
2. **One section per global / constant**: `.data.<name>`, `.rodata.<name>`, `.bss.<name>`; string literals individually addressable: `.rodata.str.<hash>` to enable dedup (§5.5).
3. **Metadata in its own sections**: type info, panic location tables, unwind (`.eh_frame` per-function contribution where the format allows), reflection/registration tables — each separately GC-able, never fused into `.text`.
4. **No monolithic std object**: the standard library is emitted as many small objects/sections (or one archive of fine-grained members) so unused std code is collectable. Linking the whole std into every binary is a defect under this spec.
5. **Alignment discipline**: default alignment = natural alignment capped per profile; over-alignment (e.g. 4 KiB function alignment in `release-small`) requires justification, since padding is size. Hot/cold splitting: cold paths (panic branches, error formatting) go to `.text.unlikely.*` so they can be placed apart and, where unreachable, collected.
6. **Deterministic emission**: section order, symbol order, and hash seeds are functions of input only — required for reproducible builds and meaningful cache keys (§7.3, §8).
7. **COMDAT / weak handling**: generic instantiations and inline copies are emitted as weak/COMDAT groups so the linker keeps exactly one copy; duplicate strong definitions are a link error, never silently merged.

This contract is testable before any optimiser exists: emit two functions, call one, and the other must be collectable (§10.2, test S-01).

---

## 5. Dead-strip and section garbage collection

### 5.1 Algorithm (design)

Mark-and-sweep over sections, mirroring ELF `--gc-sections` semantics so the bootstrap can delegate to the system linker first, and a future Pirbaba linker must match or beat it:

1. **Build the graph**: nodes = input sections; edge A→B if A contains a relocation (or an absolute reference the compiler records) to a symbol defined in B. Relocations are the ground truth; compiler-emitted "keep" hints are advisory only.
2. **Roots** (§5.2) start marked.
3. **Mark**: transitive closure from roots.
4. **Sweep**: unmarked sections are discarded; their relocations, unwind entries, and debug contributions are dropped consistently (no dangling `.eh_frame`/debug references — a known source of corrupt binaries).
5. **Report**: kept vs discarded bytes per object/module (§6.3); in `dev`, optionally list discarded symbols to aid debugging ("why did my function vanish" must be answerable).

### 5.2 Roots (never collected)

- Entry point (`_start` / language entry) and everything it transitively references, incl. runtime init.
- Sections named by explicit keep directives: `#[keep]`-equivalent attribute (name TBD in glossary), linker-script `KEEP(...)`, and FFI-exported symbols.
- Init/fini arrays (`.init_array`, `.preinit_array`, `.fini_array`), TLS templates (`.tdata`/`.tbss` referenced by kept code), exception/unwind tables for kept functions.
- Symbols required by the dynamic interface: exported dynamic symbols, version scripts, `DT_NEEDED` providers actually referenced.
- Interrupt/vector tables and asm-defined globals marked global+keep in the bootstrap seed — assembly roots must be explicit, since the seed has no compiler to infer them.
- Reflection/registration metadata **only if** the program opts into reflection; otherwise that metadata is ordinary collectable data. (Opt-in roots are how "small by default" survives feature growth.)

### 5.3 Safety rules

- **Address-taken = reachable**: any function/global whose address is taken by kept code (function pointers, vtables/dispatch tables, callbacks registered with C) is marked. The graph handles this via relocations; hand-written asm must declare such references — undeclared asm references are a bootstrap bug class with a dedicated test (§10.2, S-07).
- **Weak symbols**: an unreferenced weak definition may be collected; a referenced weak resolves to the chosen definition, and only that copy is kept.
- **No collection across a dynamic boundary**: symbols that may be interposed/looked up at runtime (`dlsym`, PLT-resolved) are roots unless the program is fully static + closed-world declared.
- **Correctness over size**: if reachability is uncertain (e.g. computed jump tables without relocations), keep the section and emit a diagnostic naming it. A too-big binary is a bug; a crashing stripped binary is a worse bug.
- GC must be **idempotent and order-independent**: same inputs → same kept set regardless of object order on the command line (modulo documented weak-symbol resolution).

### 5.4 Separate compilation and libraries

- Archives (`.a`-equivalent): pull only members that resolve an undefined symbol, then section-GC inside pulled members. Both stages reported separately.
- Shared libraries: exported symbols are roots; internal symbols GC as usual. A `--closed-world` (name TBD) whole-program mode may collect more, but only when the user asserts no dynamic loading/interposition — the assertion is recorded in the size report.
- Incremental linking must not resurrect collected sections from a stale cache entry (§7.4).

### 5.5 Data and string dedup

- Identical read-only constants/strings merged (content-hash keyed, §4.2); merged strings keep correct alignment and must not merge across different mutability/visibility.
- Suffix merging of strings (one string is a suffix of another) allowed in `release-small` only, with a test that no code relies on distinct addresses of literals — or the language spec must state literal-address identity is unspecified before this is enabled.
- Zero-initialised data goes to `.bss` (no file bytes); large zero arrays in `.data` are a size-report warning.

### 5.6 Identical code folding (ICF)

Fold byte-identical functions (after relocation normalisation) to one copy, `release`/`release-small` only, **safe subset**: never fold functions whose address identity is observable per language semantics (function-pointer equality), unless the language spec declares such equality unspecified. ICF savings and folded count appear in the size report; ICF must be disableable per-function (keep-identity attribute, name TBD).

### 5.7 What dead-strip must not hide

Unused-code *warnings* are a compiler feature, separate from link GC. GC silently removing a user's intended entry/registration is mitigated by: keep-attribute, root audit report (`--size-report` lists roots and why), and a `dev`-profile note when a `pub`/exported symbol is collected from an executable.

---

## 6. Size reporting and attribution

### 6.1 Report contents (`--size-report[=human|json]`, name TBD)

- File size, load size, per-section bytes (kept), padding bytes, debug bytes (in-file vs split).
- Top-N symbols by size; rollup by module and by std feature.
- Dead bytes discarded, per object/module; ICF folded bytes; string-dedup saved bytes.
- Roots list with reason (entry / export / keep / init-array / …).
- Profile, strip level, linkage, target, compiler version, input hash — everything needed to reproduce the number.
- Optional diff mode vs a baseline report: per-symbol/section deltas, new/vanished symbols, net change. This is the regression-review tool.

JSON schema is versioned (`size_report_version: 1`) and stable within a major version; human format may change freely.

### 6.2 Std feature cost table

Each std feature/module publishes its marginal size: size(feature-on hello) − size(feature-off hello), measured by the harness (§10), regenerated per release. Features with surprising cost (formatting, panic messages, Unicode tables, reflection) must be visible *before* a user pays for them. Trilingual diagnostic strings are part of this accounting: three languages of messages must not triple binary size — messages live in collectable per-language sections, and a binary embeds only the language(s) it selects at build time (default: all three for the compiler itself; user programs choose). This is a design requirement, not yet implemented.

### 6.3 Attribution accuracy

Report totals must reconcile: Σ kept sections + headers + padding = file size, exactly, in bytes. A report that does not reconcile fails its own test (§10.2, S-10). Estimates are labelled estimates; reconciled figures are the gate input.

### 6.4 Split debug info

`release` default: debug info to a sibling file keyed by build-id; binary retains build-id note so crash dumps can find symbols. Stripping must never destroy the only copy of debug info without an explicit flag saying so.

---

## 7. Build space and cache layout

### 7.1 Directory layout (proposed)

```
<project>/
  pirbaba.toml            # manifest (name TBD)
  src/                    # .prr sources
  build/                  # ALL build space; safe to delete entirely
    <target-triple>/
      <profile>/
        obj/              # intermediate objects (content-keyed names)
        deps/             # depfiles / fingerprints
        bin/  lib/        # final artifacts
        debug/            # split debug files, by build-id
        reports/          # size reports, baselines
  .pirbaba-cache/         # OPTIONAL project-local cache override
~/.cache/pirbaba/         # default user cache (XDG_CACHE_HOME respected)
  objects/<hh>/<hash>     # content-addressed object store (sharded)
  index/                  # key -> object hash, metadata
  tmp/                    # staging; atomic rename into place
```

Rules: (1) nothing is written outside `build/` + cache dir + declared outputs; (2) `build/` deletion is always safe and never loses source or user data; (3) cache dir is safe to delete at any time (a build may slow, never break); (4) no absolute paths baked into artifacts (reproducibility, §8) — debug paths remapped by default in `release`.

### 7.2 Space management

- **Quota**: configurable cache size cap (default proposed: 2 GiB) with LRU eviction by last-use; eviction never removes entries in use by a running build (lock/refcount, §7.5).
- **Accounting**: `pirbaba cache stats` (name TBD) reports entries, bytes, hit rate, oldest/newest; `cache clean` / `cache prune --older-than …` for manual control. All trilingual (§9).
- **Disk-full behaviour**: a full disk or quota during caching degrades to "build without caching that object" + one clear diagnostic — never a corrupt artifact, never a half-written cache entry visible to others.
- **Small-machine rule**: peak build space for the bootstrap + std build is measured and published; the design target is that a full clean build fits comfortably alongside the toolchain on a modest disk, and incremental builds touch O(changed) space, not O(project).

### 7.3 Cache key (correctness-critical)

An object may be reused **iff** every input that can affect its bytes is in the key:

```
key = H( compiler_version ‖ target_triple ‖ profile ‖ opt_flags ‖
         source_bytes ‖ dependency_interface_hashes ‖
         relevant_env (declared only) ‖ codegen_model_version )
```

- Dependency *interface* hashes (not whole dependency sources) so an implementation-only change to a dependency does not invalidate dependents — this is where Go-class compile times are won or lost.
- Undeclared environment reads during compilation are forbidden for cacheable units; a unit that needs env declares it in the manifest, and the value enters the key.
- Cache entries store their own content hash; on read, hash is verified. Mismatch = miss + evict + diagnostic counter incremented (corruption must be visible, not silently absorbed forever).
- **No cache poisoning by construction**: entries are immutable once written (write to `tmp/`, fsync, atomic rename); a crashed/killed build leaves at most orphan temp files, cleaned by age.

### 7.4 Incremental builds

- Fingerprint per module: source hash + interface hashes of deps + flags (§7.3). Unchanged fingerprint → reuse object; changed interface → recompile dependents; changed implementation only → relink only.
- Relink is always correct even if every object is cached: link inputs are enumerated from current fingerprints, never from "whatever is in `obj/`". Stale objects in `obj/` are inert garbage, pruned by age/quota, never linked by accident.
- Depfiles record every file read (headers/interfaces/generated sources) so external changes invalidate correctly.

### 7.5 Concurrency

- Parallel compilation of independent modules by default, bounded by jobs flag / CPU count and a memory-aware cap (small-RAM machines must not OOM: cap by estimated per-job memory, degrade jobs, never swap-thrash silently — report the chosen job count).
- Cache and `build/` access via per-entry atomic rename + advisory locks; two concurrent builds of the same project either share safely or one waits with a clear message — never interleaved corruption. Concurrent builds of *different* projects sharing the user cache must both succeed.
- Lock files carry PID + timestamp; stale-lock recovery after crash is automatic and tested (§10.2, C-06).

### 7.6 What is *not* cached

Final linked binaries are not served from the shared cache by default (link is comparatively cheap and root-set-sensitive); size reports and baselines live in `build/.../reports/`, not the cache. Secrets/credentials are never inputs to, or stored in, the cache.

---

## 8. Reproducibility

Same inputs + same compiler → byte-identical artifact, regardless of build directory, cache state (cold/warm), job count, or object completion order. Concretely: deterministic section/symbol ordering, no timestamps or absolute paths in output (build-id = content hash), stable hash seeds, sorted archive members. Reproducibility is a tested property (§10.2, C-08), and it is what makes size diffs (§6.1) meaningful.

---

## 9. Trilingual surface (charter 1:1:1)

Every user-facing name in this slice — profile names, flags, diagnostics, cache commands, size-report headings — exists in English, Bangla script, and Banglish with **no subset**: a flag accepted in English must be accepted in the other two, and every diagnostic (budget breach, cache corruption, collected-export note, disk-full degradation) is emitted in the user's selected language with identical information content.

Draft examples only (pending canonical glossary ratification; **not implemented, not final spellings**):

| Concept | English (draft) | Bangla (draft) | Banglish (draft) |
|---|---|---|---|
| size report | `--size-report` | `--আকার-রিপোর্ট` | `--akar-report` |
| strip level | `--strip=symbols` | `--ছাঁটাই=চিহ্ন` | `--chhatai=chinho` |
| cache stats | `cache stats` | `ক্যাশ পরিসংখ্যান` | `cache porisongkhan` |
| keep (root) | `keep` | `রাখো` | `rakho` |

Acceptance includes a parity test: the same command in all three languages produces byte-identical artifacts and equivalent diagnostics (§10.2, T-01). Until the glossary is ratified, these spellings must not be documented as stable.

---

## 10. Test and measurement plan

Nothing here has been run — there is no compiler yet. This is the plan the implementation must satisfy, in order: correctness first, then size, then speed-of-compile, each measured, none asserted.

### 10.1 Harness principles

- One harness, scripted end-to-end, raw outputs archived per run (commands, versions, machine, bytes). Local builds/tests for Pirbaba per the user's standing local-only ruling for this project; no CI claim is made by this document.
- Every benchmark program exists in semantically identical C, Rust, Go, and Pirbaba versions, reviewed for equivalence (same algorithm, same I/O, same error behaviour) before any number is compared.
- Report median of ≥ 5 runs for time; size is exact (single value, reconciled per §6.3). Cold-cache and warm-cache compile times reported separately — conflating them is how compile-time claims lie.

### 10.2 Correctness tests (must pass before any size claim)

| ID | Test | Pass condition |
|---|---|---|
| S-01 | Two functions, one uncalled | Uncalled section absent from binary; program runs; dead bytes reported |
| S-02 | Unused std feature imported transitively | Feature code collected; size equals feature-absent build ± header noise explained in report |
| S-03 | Function pointer / callback table | Address-taken functions kept; indirect calls work after GC + strip `all` |
| S-04 | FFI export + `dlsym` lookup | Exported symbols kept and resolvable; internal symbols collected |
| S-05 | Init-array constructors, TLS | Constructors run in specified order; TLS correct after GC |
| S-06 | Weak/COMDAT generic instantiation ×3 modules | Exactly one copy in binary; all callers work |
| S-07 | Hand-written asm root + asm-referenced symbol | Declared roots kept; undeclared reference produces diagnostic, not a crash |
| S-08 | Panic/unwind through GC'd binary | Panic message + backtrace (with split debug) correct; no dangling unwind data |
| S-09 | String/constant dedup + suffix merge (`release-small`) | Output identical to dedup-off build on the full test corpus |
| S-10 | Size report reconciliation | Σ sections + headers + padding = file size, exact bytes, every profile |
| S-11 | ICF with address-identity-sensitive functions | Identity-observable functions not folded; equality semantics preserved |
| S-12 | Strip levels × profiles matrix | Every combination runs the full corpus; `all` + split-debug symbolication works |
| C-01 | Cache: unchanged rebuild | 100% hits, byte-identical artifact, near-zero compile work |
| C-02 | Cache: implementation-only dep change | Dependents not recompiled; relink only; artifact correct |
| C-03 | Cache: interface dep change | Exactly the dependents recompiled |
| C-04 | Cache corruption (flip bytes in an entry) | Detected by hash, treated as miss, rebuilt, counter/diagnostic emitted |
| C-05 | Kill build mid-compile / mid-cache-write | Next build succeeds; no corrupt entry ever served |
| C-06 | Concurrent builds (same project; two projects, shared cache) | Both succeed or one waits cleanly; stale lock after `kill -9` recovered |
| C-07 | Quota + disk-full simulation | LRU eviction respects cap; disk-full degrades with diagnostic, artifact still correct |
| C-08 | Reproducibility: cold vs warm cache, different dirs, jobs=1 vs jobs=N | Byte-identical artifacts in all combinations |
| T-01 | Trilingual parity: same build via EN / Bangla / Banglish surface | Byte-identical artifacts; diagnostics equivalent in all three |

### 10.3 Comparison criteria vs C / Rust / Go

Reference toolchains (versions pinned and recorded per run; flags below are the *fair-comparison baseline*, deviations must be justified in the report):

| | C | Rust | Go | Pirbaba |
|---|---|---|---|---|
| Compiler | `gcc -O2` (also record `clang -O2` if available) | `rustc -O` / `cargo --release` | `go build` | `pirbaba build --profile release` (TBD) |
| Dead-strip | `-ffunction-sections -fdata-sections -Wl,--gc-sections` | default (section GC on) | default | §5 (on) |
| Strip | `-s` | `-C strip=symbols` | `-ldflags="-s -w"` | `--strip=symbols` (TBD) |
| Linkage | dynamic libc (static variant reported separately) | dynamic glibc default | static-ish default — **flag the asymmetry, compare both ways where possible** | dynamic (static reported separately) |

Benchmark set (minimum): empty main; hello-world; fib/loop compute; string formatting heavy; file I/O copy; JSON-ish parse; hashmap workload; a small HTTP-less CLI tool. Each measured for: **file size, load size, runtime (median), peak RSS, cold compile time, warm/incremental compile time (one-file change), peak + retained build space.**

Fairness rules: same algorithm and I/O; no benchmark-specific tricks in any language; stdlib-only implementations (no external crates/packages unless all four get equivalents); Go/Rust runtime-inclusive sizes are reported as-is *and* the fixed-runtime floor (empty main) is shown so readers can separate floor from marginal cost; Pirbaba numbers are never published without the C/Rust/Go numbers from the same run beside them.

### 10.4 Acceptance gates (proposed; all must hold on measured data)

1. **Correctness**: §10.2 suite 100% pass. Any GC/strip/cache correctness failure blocks release regardless of size.
2. **Size vs C**: geomean file-size ratio Pirbaba/C ≤ 1.5× across the benchmark set in `release`+strip-symbols, and hello-world within the §3.3 budget. (C is the size floor; parity is the aspiration, 1.5× is the proposed v2 gate — ratify or tighten with first data.)
3. **Size vs Rust/Go**: geomean ratio ≤ 1.0× vs Rust and ≤ 0.5× vs Go on the same set, same strip discipline — i.e. no larger than Rust, at most half of Go. If unmet, report the actual ratios plainly; do not re-baseline silently.
4. **No speed-for-size cheat**: `release` runtime geomean vs `gcc -O2` reported alongside size (charter: fast as C); `release-small` runtime regression vs `release` measured and published, proposed gate ≤ 10% geomean.
5. **Compile time vs Go**: cold full build and one-file incremental build each ≤ 2× Go's on the benchmark set (proposed v2 gate; charter aspiration is parity), warm-cache no-op rebuild < 100 ms for a small project. Cache hit-rate and build-space figures published with the times.
6. **Build space**: retained `build/` + cache growth per benchmark published; quota enforcement (C-07) passing; clean-build peak space within a ratified budget set from first measurement.
7. **Reproducibility + parity**: C-08 and T-01 pass; size report reconciles (S-10) on every benchmark.
8. **Regression gate**: size diff vs previous release baseline (§6.1) reviewed; any benchmark growing > 2% or > 4 KiB (whichever larger) without an accepted explanation fails the gate.

Gates 2–6 are **proposals awaiting first measurements and user ratification**. Until then the honest status of every gate is: **NOT MEASURED**.

---

## 11. Risks, open questions, future work

- **Linker strategy**: delegate to system linker (`ld`/`lld --gc-sections`) for bootstrap vs own linker for self-hosting endgame. Spec is written so both can satisfy it; decision affects §5 fidelity (ICF, report detail) and compile time. *Open.*
- **Other formats**: Mach-O (`-dead_strip`, different section model) and PE/COFF (`/OPT:REF,ICF`) need their own section/root mapping; not v2 scope, but the compiler section contract (§4) must not paint them into a corner.
- **Dynamic linking of Pirbaba std**: shared std could shrink per-binary size further but adds versioning/ABI surface; measure static-archive+GC first. *Open.*
- **Allocator choice** dominates small-binary floor; size and speed both depend on it. Decide with data (system malloc vs bundled), per profile if needed. *Open.*
- **Panic message + trilingual strings**: three languages × message tables is a real size cost; per-language collectable sections (§6.2) are required, and message-trimming policy for `release-small` needs a language-spec decision.
- **Reflection/registration roots** are the classic dead-strip defeat; any future reflection design must present its root set and size cost up front.
- **Cache trust**: shared/remote cache is explicitly out of scope for v2 (poisoning, privacy); local content-addressed cache only.
- **Bootstrap seed size**: the assembly seed itself should be measured and kept minimal — it is the first binary this spec applies to, and its size is a public honesty check.

---

## 12. Implementation order (when authorised)

1. Section contract (§4) in the bootstrap emitter + system-linker GC flags; S-01/S-03/S-10 tests.
2. Size report (§6) with reconciliation; baseline capture for empty/hello.
3. First C/Rust/Go comparison run (§10.3); ratify or revise §3.3/§10.4 numbers with the user.
4. Build layout + fingerprint/incremental (§7.1, §7.4); C-01…C-03, C-08.
5. Content-addressed cache + quota/concurrency (§7.2–7.3, §7.5); C-04…C-07.
6. Dedup/ICF/hot-cold (§5.5–5.6, §4.5); S-09/S-11; `release-small` profile.
7. Trilingual surface completion + T-01; std feature cost table (§6.2).

Each step: measured before claimed, numbers reported with commands and raw output, per charter. **Until step 1 exists, this entire slice remains unimplemented.**
