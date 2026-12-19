# 70 — Diagnostics: Internal Compiler Error (ICE) Handling, Never-Segfault, Bug-Report Bundle (v2)

Status: **SPEC / DESIGN ONLY — UNIMPLEMENTED.**
Repo state at writing: bootstrap skeleton only (`CHARTER.md`, `README.md`,
empty `asm/ bench/ docs/ tests/`). There is no compiler, no ICE handler, no
signal handler, no bundle writer, and no test in this slice. Nothing below
is a claim that any behaviour exists or has been measured. Every "must" is
an acceptance requirement for a future implementation, not a description
of current code.

Charter anchors: trilingual 1:1:1 (English = Bangla script = Banglish),
fast as C, memory-safe as Rust, compile-fast as Go, assembly bootstrap
seed, self-hosting endgame, accurate over volume.

---

## 1. Problem and non-goals

When Pirbaba itself is buggy, the user must learn three things in under
five seconds, in their own language form:

1. **This is our bug, not yours** — distinct from a diagnostic about their
   program.
2. **Your work is safe** — no corrupt/partial output artifact was left
   behind pretending to be a successful build.
3. **Here is exactly what to send us** — one self-contained bundle, created
   locally, never uploaded automatically, with secrets redacted.

Non-goals: recovering and continuing compilation after an ICE (state is
untrusted; continuing risks silently wrong code — worse than crashing);
automatic upload/telemetry of any kind; including core dumps by default;
masking a crash as a clean error to make statistics look good.

### 1.1 The never-segfault rule, stated honestly

"Never segfault" is a **gate**, not a proof. No design document can prove
a future assembly/self-hosted compiler memory-safe. The rule operationally
means:

- A signal death (`SIGSEGV`, `SIGBUS`, `SIGABRT`, `SIGFPE`, `SIGILL`,
  `SIGXFSZ` from compiler code, stack-overflow `SIGSEGV`) is **always a
  release-blocking defect**, even if a handler prints a beautiful report.
  The handler is a seatbelt, not a licence to crash.
- Acceptance is measured: zero signal exits over the fuzz/regression
  corpus defined in §9. One signal exit = gate red, regardless of report
  quality.
- Prevention (§4.1) carries the weight; detection/reporting (§4.2–4.4)
  only limit the damage when prevention fails.

## 2. Error taxonomy — four disjoint classes

Every failure of a `pirbaba` invocation is exactly one of:

| Class | Meaning | Exit code | Bundle? | Example |
|---|---|---|---|---|
| `ok` | success (warnings allowed) | 0 | no | clean build |
| `user-error` | program is wrong; normal diagnostic | 1 | no | type error, parse error |
| `host-error` | environment failed us | 2 | no (hint only) | input file missing, disk full on output, permission denied |
| `ice` | compiler invariant violated / compiler panic / caught fatal signal | 3 | yes (see §6) | assertion in codegen, unreachable reached, null deref caught |

Rules:

- Exit codes are part of the public contract; scripts may rely on them.
  No other exit codes from compiler code. (Shell/signal conventions like
  128+*n* must never be observable from a handled path; if they are, that
  is itself the never-segfault gate failing.)
- An ICE is never downgraded to `user-error` to avoid embarrassment, and
  a user error is never upgraded to ICE. Misclassification is a bug in
  either direction and has its own test (§9.6).
- `host-error` caused by resource exhaustion the compiler could have
  bounded (unbounded recursion on deeply nested input, unbounded memory
  on a huge literal) is an **ICE-class design bug**, not a host error:
  the compiler must impose its own checked limits first (§4.1.4) and
  report a clean `user-error`/`host-error` before the OS kills it.
- OOM-killer death (`SIGKILL`) cannot be handled by any process; the
  defence is bounded memory (§4.1.5) plus the parent-driver note in §4.5.

## 3. User-visible ICE message

### 3.1 Shape (English form)

```text
error: internal compiler error (this is a Pirbaba bug, not a bug in your program)
  ice-id:        PB-ICE-7f3a9c21
  phase:         codegen
  compiler:      pirbaba 0.0.0-bootstrap (commit <hash>, x86_64-linux)
  location:      src/codegen/emit.prr:412   [compiler source, not your source]
  while:         compiling main.prr, function `add`, basic block bb3
  assertion:     register allocator: live interval ends before it starts

  Your output file was NOT written; no partial artifact remains.
  A bug-report bundle was written to:
      ./pirbaba-bug-report-20261218T013442-PB-ICE-7f3a9c21.zip
  It contains your source files listed in its manifest. Nothing was sent
  anywhere. Review it, then attach it to a bug report.
  Re-run with --bug-report=off to disable bundle creation.
```

Requirements:

- First line says whose bug it is. No blame-shaped wording, no raw hex
  dump as the headline, no "segmentation fault" as the only output.
- `ice-id`: stable fingerprint (§5.3) so duplicate reports deduplicate.
- No stack trace in the default terminal output (it goes in the bundle);
  `--ice=verbose` additionally prints the backtrace to stderr. This is
  the one deliberate divergence from Go's panic dump: a wall of addresses
  is for maintainers, not for a 10-year-old learner (charter audience).
- Message goes to stderr; stdout stays machine-clean. No colour when
  stderr is not a TTY or `NO_COLOR` is set; colour never carries meaning
  alone (accessibility + log files).

### 3.2 Trilingual 1:1:1

Every fixed string in §3.1 exists in all three forms, selected by the same
locale mechanism as all diagnostics; identifiers, paths, hashes, phase
names and the assertion text (maintainer-facing) stay untranslated.
No subset: an ICE message missing any form fails the trilingual gate.

Bangla script form (template; `{…}` = substituted values):

```text
ত্রুটি: কম্পাইলারের অভ্যন্তরীণ ত্রুটি (এটি Pirbaba-র বাগ, আপনার প্রোগ্রামের বাগ নয়)
  ice-id:        {ice-id}
  phase:         {phase}
  compiler:      {compiler-version}
  location:      {compiler-location}
  while:         {context}
  assertion:     {assertion}

  আপনার আউটপুট ফাইল লেখা হয়নি; কোনো অসম্পূর্ণ ফাইল রয়ে যায়নি।
  একটি বাগ-রিপোর্ট বান্ডল লেখা হয়েছে:
      {bundle-path}
  এতে manifest-এ তালিকাভুক্ত আপনার সোর্স ফাইল আছে। কোথাও কিছু পাঠানো
  হয়নি। দেখে নিয়ে বাগ রিপোর্টে সংযুক্ত করুন।
  বান্ডল বন্ধ করতে --bug-report=off দিয়ে আবার চালান।
```

Banglish (Roman Bangla) form, same lines, same meaning, 1:1:

```text
truti: compiler-er abhyantarin truti (eti Pirbaba-r bug, apnar program-er bug noy)
  ice-id:        {ice-id}
  phase:         {phase}
  compiler:      {compiler-version}
  location:      {compiler-location}
  while:         {context}
  assertion:     {assertion}

  apnar output file lekha hoyni; kono asamparna file roye jayni.
  ekti bug-report bundle lekha hoyeche:
      {bundle-path}
  ete manifest-e talikabhukto apnar source file ache. kothao kichu pathano
  hoyni. dekhe niye bug report-e sanjukta korun.
  bundle bandha korte --bug-report=off diye abar chalan.
```

These two templates are drafts inside this spec; before implementation
they must pass the same native-speaker/consistency review as every other
diagnostic string, and snapshot tests (§9.7) freeze all three forms.

## 4. Design: five layers

### 4.1 Prevention — the compiler obeys its own charter

The compiler is the first program that must be memory-safe as Rust:

1. **Checked everything in compiler code:** bounds-checked indexing,
   checked integer arithmetic (overflow = ICE with location, never wrap
   silently in a size/offset computation), no null dereference — absence
   is a typed option, and unwrapping it is an explicit, located operation.
2. **No unchecked "unwrap" equivalent.** Every "this cannot happen" is
   written as an invariant assertion carrying a message and a stable
   assertion id, so when it *does* happen it is a located ICE, not a
   wild jump. Bare trap instructions (`ud2`, `int3`) without a preceding
   breadcrumb (§4.3) are forbidden in compiler code.
3. **Assembly seed discipline:** the bootstrap seed follows the same
   contract by convention — every routine documents its register/memory
   contract, every pointer+length pair is validated at phase boundaries,
   and the seed's error path is a single funnel (§4.2) rather than ad-hoc
   exits. The seed is small enough to audit line-by-line; that audit is
   part of the gate, because the seed cannot yet lean on the language's
   own safety.
4. **Input-driven resource limits, checked before allocation:**
   nesting depth (parser, type checker, codegen recursion — iterative
   algorithms preferred; where recursion remains, an explicit depth
   counter with a clean diagnostic at the limit, default generous but
   finite), token/AST node counts, literal sizes, macro/expansion depth
   if macros exist. A 1 GB file of `((((…` must produce a diagnostic,
   not a stack-overflow segfault.
5. **Bounded memory:** arena/region allocation per phase with a
   configurable cap (`--max-memory`, sane default); exceeding it is a
   clean `host-error` naming the phase and the cap — never the OOM
   killer, never a half-written output. Breadcrumb ring buffer is fixed
   size (§4.3), so reporting itself cannot grow memory.
6. **Untrusted input posture:** source files, config files, and any
   cached/incremental artifacts are hostile until validated — lengths,
   offsets, and version stamps in caches are checked, and a corrupt
   cache is discarded with a note, never trusted into a crash.

### 4.2 Containment — one funnel, no partial artifacts

- All ICE paths funnel through a single `ice_raise(assertion_id, message)`
  entry (seed: single labelled routine; self-hosted: single function).
  No phase calls `exit`/`abort` directly.
- **Atomic outputs:** every output artifact is written to a temp file in
  the destination directory and renamed only on full success. On ICE
  (or any failure) temp files are unlinked. Invariant: *after a failed
  run, the output path is either absent or byte-identical to before the
  run.* This is testable and tested (§9.4).
- Compilation **stops** at the first ICE. No "recover and continue"
  mode. (Query-level recovery à la rustc is explicitly out of scope
  until the compiler is self-hosted and the recovery semantics can be
  proven not to emit wrong code.)
- Re-entrancy guard: if `ice_raise` is entered while already handling an
  ICE (bug in the reporter itself), it writes a minimal fixed string to
  stderr via a raw write and exits 3 immediately. The reporter must be
  the simplest, most-audited code in the compiler.

### 4.3 Detection & breadcrumbs

- A fixed-size ring buffer (default 64 KiB, allocated once at startup)
  records phase transitions and coarse context: phase entered/exited,
  current file, current function/item, query stack top. Writes are
  bounded, allocation-free, and cheap enough to stay always-on
  (budget: §8). This is the "flight recorder" that makes a bundle useful
  even when the crash site itself is corrupt.
- Assertion/invariant macros record `assertion_id` + compiler
  file:line into a preallocated slot *before* transferring to the funnel,
  so the report does not depend on unwinding through possibly-corrupt
  frames.
- Backtrace capture is best-effort: raw return addresses + module base
  offsets always; symbolisation if debug info is present. A failed
  backtrace degrades the bundle, never blocks the ICE message or the
  exit code.

### 4.4 Fatal-signal handler — last resort, counts as failure

- Handlers for `SIGSEGV SIGBUS SIGABRT SIGFPE SIGILL` are installed at
  startup. The handler is async-signal-safe by construction: it writes a
  preformatted minimal record (signal number, fault address if provided
  by `siginfo`, breadcrumb ring contents, assertion slot) to a
  pre-opened bundle-temp file descriptor using only `write(2)`, then
  `_exit(3)`. No allocation, no locks, no stdio, no symbolisation in
  handler context.
- A second fault inside the handler re-raises with the default
  disposition (core dump for the maintainer) — never loops.
- Stack-overflow is handled by an alternate signal stack
  (`sigaltstack`) so the handler itself has room to run; prevention
  (§4.1.4) is still the primary defence and overflow remains a gate
  failure.
- Any invocation that reaches this handler is recorded in test/CI
  accounting as a **never-segfault violation**, distinct from a clean
  assertion ICE. The handler exists so the user still gets a bundle and
  exit code 3 instead of a bare shell message — it does not launder the
  defect.
- `--ice=no-signal-handler` exists for debugging under a debugger/core
  dump workflows; it is never the default and its use is recorded in the
  bundle manifest when a bundle is produced by other means.

### 4.5 Parent driver note (future)

If/when `pirbaba` grows a driver that spawns per-file workers, a worker
killed by a signal or OOM must be reported by the parent as an ICE with
the worker's breadcrumb file attached. Until then this is a recorded
design constraint on any future process split, not a feature.

## 5. ICE identity

### 5.1 Assertion ids
Every invariant has a stable id (`PB-A-<phase>-<n>`) that never gets
reused for a different assertion. Renaming/moving code does not change
the id.

### 5.2 Phase names
Closed set, shared with diagnostics and `--time-passes`-style output:
`lex parse resolve typecheck borrowcheck lower codegen link driver`.
An ICE outside a phase reports `phase: driver`.

### 5.3 Fingerprint (`ice-id`)
`PB-ICE-<8 hex>` = first 8 hex of SHA-256 over:
assertion id (or signal+fault-offset bucket for signal ICEs) ‖ phase ‖
top-3 return-address offsets (module-relative, ASLR-independent).
Deliberately excludes: source contents, paths, timestamps, usernames —
same bug on two machines must produce the same id; different bugs must
not collide in practice. Fingerprint algorithm changes bump the bundle
schema version (§6.3).

## 6. Bug-report bundle

### 6.1 Creation policy

`--bug-report=auto|prompt|off|<dir>` — default `auto` for interactive
and non-interactive runs alike (a CI failure is exactly when the bundle
is wanted), `prompt` asks on a TTY only, `off` never writes. Environment
override `PIRBABA_BUG_REPORT` with flag taking precedence. **No network
code exists in this path at all** — upload is the user's manual act.

If the bundle cannot be written (read-only cwd, disk full), the ICE
message still prints in full, states that the bundle failed and why,
and exit code stays 3. Bundle failure never masks the ICE.

### 6.2 Format and contents

One file: `pirbaba-bug-report-<YYYYMMDDTHHMMSS>-<ice-id>.zip`
(directory form if zip support is not yet in the seed; same internal
layout, and the message names whichever was produced). Permissions
`0600` — it contains user source. Collision-safe naming (append `-2`,
`-3`, …; never overwrite an existing bundle).

```text
manifest.json        schema version, ice-id, timestamp (UTC), exit class
compiler.json        version, commit, target triple, build profile,
                     host OS/arch, signal-handler state
invocation.json      argv (redacted, §7), cwd basename only, whitelisted
                     env (locale + PIRBABA_* minus anything secret-shaped),
                     effective config/flags, resource caps in force
ice.json             class (assertion|signal), assertion id + message or
                     signal + fault address, phase, compiler location,
                     context (file/function/item), fingerprint inputs
breadcrumbs.log      ring-buffer dump, oldest→newest
backtrace.txt        raw offsets always; symbols when available
stderr.txt           exactly what was printed to the user
inputs/              copies of input source files named in manifest,
                     each with SHA-256 in manifest.json
repro.txt            exact command line (redacted paths) to reproduce,
                     plus reduction hint (future: minimiser output)
```

- Input copies are byte-exact (hash-verified in tests); the manifest
  lists every included file so the user can audit before sending.
- Core dumps, object files, and the output artifact are **excluded** by
  default. `--bug-report=full` may add them, with the size and the
  privacy warning printed before writing.
- Size guard: if inputs exceed a documented cap (default 64 MiB), the
  bundle includes hashes + the smallest prefix information needed and
  says so in the manifest, rather than silently producing a giant file
  or failing.

### 6.3 Schema versioning
`manifest.json.schema = 1`. Additive fields keep the version; removing/
renaming fields or changing fingerprint inputs bumps it. A bundle from
any released compiler must remain readable by the maintainers' tooling
for that schema forever — bundles are evidence, not cache.

## 7. Privacy and security of the bundle

- **Redaction:** argv values that look like credentials (flags matching
  `*token* *secret* *password* *key*`, `user:pass@` in URLs) are replaced
  with `<redacted>`; home-directory prefixes in paths become `~/`;
  username/hostname are omitted unless `--bug-report=full`.
- **Environment:** allowlist only (locale variables, `PIRBABA_*` after
  the same secret-shape filter). Never a full env dump.
- **Path safety:** bundle member names are generated, never taken from
  user paths verbatim — no `../`, no absolute paths, no symlink members;
  input files are copied by content, symlinks are followed once at read
  time and recorded as such, symlink loops are a `host-error`, not a hang.
- **Writing safety:** bundle temp file created `O_EXCL` in the target
  directory, fsynced, renamed; a pre-planted symlink at the bundle path
  must not be followed (test §9.5).
- The terminal message always discloses that source is inside. Silence
  about contents would be a privacy bug even with perfect redaction.

## 8. Performance budget (charter: fast as C, compile-fast as Go)

ICE machinery must be invisible on the success path:

| Cost | Budget | How measured |
|---|---|---|
| Breadcrumb writes | ≤ 0.5% of compile time on the bench corpus | same corpus, breadcrumbs on vs compiled-out, geomean |
| Signal-handler install + ring alloc | one-time, ≤ 1 ms, ≤ 128 KiB RSS | startup timing / `/usr/bin/time -v` |
| Assertion checks (compiler-internal) | no measurable regression vs checks-off build beyond noise (±1%) | bench corpus geomean, reported with numbers |
| Bundle creation (ICE path only) | ≤ 2 s for inputs ≤ 10 MiB | fault-injection test timing |
| Runtime of compiled programs | **zero** — this slice is compiler-only; generated code is untouched | codegen diff must be empty |

No claim without numbers: each budget row needs a measured value in the
change that implements it, per charter rule 2/4.

## 9. Test plan (all future; none exist yet)

### 9.1 Fault injection
Hidden test-only trigger (`--ice-test=<phase>` / env in test builds only,
compiled out of release) raises an assertion ICE at each phase boundary
and mid-phase. Assert: exit 3, message shape (§3), bundle exists,
manifest validates against schema, inputs hash-match, no partial output.

### 9.2 Signal path
Test build deliberately dereferences null / divides by zero / overflows
stack via unbounded recursion in a test hook. Assert: exit 3 (not
139/134), minimal record written, bundle produced or failure disclosed,
and the test harness records it as a never-segfault *violation* sample —
proving the accounting distinguishes it from a clean assertion ICE.

### 9.3 Hostile inputs (never-segfault corpus)
Fuzz + regression corpus: truncated files, invalid UTF-8, embedded NULs,
10⁶-deep nesting, giant literals, cyclic imports, corrupt cache files,
symlink loops, unreadable files, `/dev/full` as output, read-only cwd.
Assert for every case: exit ∈ {0,1,2,3}, never a signal, wall-clock and
memory within caps, output-atomicity invariant holds.

### 9.4 Atomicity
Pre-existing output file + ICE injection ⇒ output byte-identical after.
Absent output + ICE ⇒ still absent. Temp files: none left behind.

### 9.5 Bundle safety
Pre-planted symlink at bundle path not followed; `../` in input paths
cannot escape `inputs/`; secret-shaped argv/env values absent from every
bundle member (grep the unzipped bundle); permissions `0600`; second ICE
in same second does not overwrite the first bundle.

### 9.6 Classification
Corpus of user errors must exit 1 with no bundle; host errors exit 2
with no bundle; only injected ICEs exit 3 with bundle. Any crossover
fails.

### 9.7 Trilingual snapshots
ICE message rendered in English, Bangla script, and Banglish from the
same injected ICE; snapshot-compared; all three present, same fields,
same values, only fixed strings differ.

### 9.8 Determinism
Same injected ICE twice ⇒ same `ice-id`, same fingerprint inputs,
manifests equal except timestamp/bundle name. Same ICE with different
source contents/paths/usernames ⇒ same `ice-id`.

### 9.9 Reporter robustness
Bundle target unwritable / disk full during bundle write / ICE raised
inside bundle writing ⇒ original ICE message intact, exit 3, no hang,
no second bundle attempt loop.

## 10. Acceptance criteria

This slice is done only when **all** hold, with evidence attached:

1. §9.1–9.9 tests exist and pass in the project's verification path.
2. Never-segfault corpus (§9.3) shows **zero** signal exits; the count
   is reported, not asserted.
3. Exit-code contract (§2) verified by §9.6; no other codes observed.
4. Atomicity invariant (§4.2) verified by §9.4.
5. Bundle schema v1 documented in-code, manifest validates, redaction
   verified by §9.5 grep, permissions `0600`, no network syscalls in
   the ICE path (strace or equivalent evidence).
6. Trilingual snapshots (§9.7) green — 1:1:1, no missing form.
7. Performance budgets (§8) measured and reported with numbers;
   generated-code diff empty.
8. Signal-handler path (§9.2) demonstrated **and** accounted as a
   violation class, not a pass.
9. Docs updated: user-facing "compiler crashed — what to send us" page
   in all three language forms; Bangla learning section updated in the
   same commit (standing project rule).

Until then the honest status line for this slice is: **designed,
unimplemented, unverified.**

## 11. Comparison criteria vs C / Rust / Go

Reference behaviours (to be re-verified against installed versions when
implementing; not measured here):

- **GCC (C):** prints `internal compiler error: …` plus "Please submit a
  full bug report" with a URL, and a backtrace; no automatic bundle —
  the user must assemble preprocessed source themselves (`-freport-bug`
  exists in newer GCC and produces a tarball; check installed version).
- **rustc (Rust):** ICE message with query stack, note to file an issue
  with the backtrace, `RUST_BACKTRACE` controls detail; no bundle —
  user copies terminal output and source manually.
- **Go compiler:** panics with a full goroutine stack dump to stderr;
  no bundle, no redaction, output aimed at maintainers.

Pirbaba must match or beat each axis below; "beat" claims require the
side-by-side evidence in the implementing change:

| Axis | Bar |
|---|---|
| Whose-bug clarity | First line states it is a Pirbaba bug, in user's language form (≥ rustc/gcc; Go has no equivalent) |
| Exit-code contract | Distinct documented ICE code 3; never 128+signal (≥ all three) |
| Partial-output safety | Atomicity invariant proven by test (explicit where gcc/rustc/go leave it implicit) |
| Report completeness | One bundle: repro command + inputs + versions + breadcrumbs + backtrace (beats manual assembly in all three) |
| Privacy | Redaction + allowlisted env + `0600` + contents disclosed before sending (no equivalent default in the three) |
| No-phone-home | Zero network in ICE path, proven (§10.5) |
| Learner readability | Default output ≤ ~15 lines, no address wall; detail in bundle/`--ice=verbose` (beats Go dump for charter audience) |
| Success-path cost | §8 budgets measured; compile-time geomean vs gcc -O2 / rustc / go build reported per charter, ICE machinery included — not excluded to flatter the number |
| Crash honesty | Signal death counted as gate failure even when reported cleanly (stricter than all three) |

## 12. Open questions for the user / later slices

1. Bundle default `auto` vs `prompt` on TTY — spec says `auto`
   (disclosed, local-only); confirm.
2. Zip vs directory in the assembly seed phase — spec allows directory
   first; confirm acceptable for early bootstrap reports.
3. `--max-memory` default value and whether exceeding it is
   `host-error` (spec) or a diagnostic with a suggested flag value.
4. Minimiser/reducer tool (`pirbaba reduce`) — future slice; bundle
   format already reserves `repro.txt` for its output.
5. Where bundles are sent (issue tracker choice) — message text in §3
   deliberately names no URL until that exists; inventing one would be
   a false promise to users.
