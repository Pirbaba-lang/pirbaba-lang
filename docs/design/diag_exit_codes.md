# 66 — Compiler/Driver Exit Codes and stdout/stderr Discipline (v2)

Status: **SPEC ONLY — UNIMPLEMENTED.**
Worker: 66/100, restart v2. Slice: exit codes of the Pirbaba (`.prr`)
compiler/driver, and which stream (stdout vs stderr) every kind of output
may use.

Honest state at time of writing: the repo contains only `CHARTER.md`,
`README.md`, and empty directories. There is **no compiler, no driver, no
CLI, no diagnostic emitter, and no test** for anything in this document.
Every code, flag, and subcommand name below is a proposal to be ratified,
not a description of existing behaviour. Nothing here has been run or
verified. Counts: implemented 0, tested 0.

Charter constraints this slice must serve:

1. Trilingual 1:1:1 — English, Bangla script, Banglish; no subset.
2. Fast as C, memory-safe as Rust, compile-time fast as Go — measured,
   no claim without numbers.
3. Assembly-written bootstrap seed; self-hosting endgame.
4. Accurate over volume.

---

## 1. Principles

P1. **The exit code is an API.** Scripts, editors, CI, and build systems
consume it. Once shipped, a code's meaning never changes and is never
reused for a different class. New classes get new codes (append-only).

P2. **stdout is for requested product, stderr is for commentary.**
If the user asked for bytes (help text, version, emitted code, formatted
source, a query answer, a run program's own output), they go to stdout.
Everything the driver says *about* the work — diagnostics, warnings,
progress, timing, errors, usage complaints — goes to stderr.

P3. **Silence on success.** A successful `build`/`check` prints nothing
on either stream by default (gcc/rustc/go convention). Success banners
are forbidden; `--verbose` may add stderr lines, never stdout lines.

P4. **User error, driver misuse, environment failure, and compiler bug
are four different codes.** A user must never have to guess whether
exit 1 means "my code is wrong" or "the compiler crashed", and a script
must be able to retry environment failures without retrying type errors.

P5. **Language, colour, and verbosity never change the code or the
stream.** English, Bangla, and Banglish runs of the same input produce
the same exit code, the same stream assignment, and the same spans.
Only message text differs.

P6. **No partial product.** A failed invocation creates no new artifact,
emits no partial stdout product, and leaves any pre-existing output file
byte-identical (see §5.4 for the debated alternative).

P7. **One exit funnel.** All termination passes through a single
`driver_exit(code)` path that flushes streams in a defined order. No
raw `exit` syscall / `process::exit` scattered through the codebase;
a static audit enforces the allowlist (§7.4).

---

## 2. Exit-code table (normative proposal)

| Code | Class | Meaning | Artifact? |
|-----:|-------|---------|-----------|
| 0 | success | Work completed. Warnings may have been emitted (stderr). | yes, if requested |
| 1 | source diagnostics | Lex/parse/type/borrow/etc. error in user source; also warnings promoted by `--deny-warnings` / `-Werror`; also `fmt --check` found unformatted input | **no new artifact** |
| 2 | usage | Bad flag, unknown subcommand, missing/extra argument, invalid flag or config value, conflicting flags | no |
| 3 | input I/O | Input file missing, unreadable, is a directory, or otherwise cannot be read; source is not valid UTF-8 where UTF-8 is required | no |
| 4 | output I/O | Output path unwritable, directory missing, disk full (`ENOSPC`), write/rename failure, broken pipe on emitted artifact | no (temp cleaned up) |
| 5 | external tool | Assembler/linker (or other invoked tool) missing, exited non-zero, or died by signal. The tool's own code/signal is reported in the stderr message, never propagated as our code | no |
| 6 | environment | Unsupported target/host, missing/incompatible stdlib or sysroot, version mismatch of on-disk cache/format | no |
| 7 | resource limit | Driver-enforced limit hit: memory cap, diagnostic cap with `--max-errors` exceeded is **not** this (that stays 1), output-size cap, internal step limit | no |
| 10 | test failure | `test` subcommand only: tests compiled and ran, at least one failed | n/a |
| 70 | internal compiler error (ICE) | Compiler bug: assertion, unreachable, panic, invariant violation, missing diagnostic translation at runtime. Borrowed from `sysexits.h` `EX_SOFTWARE`. Never used for user error | no |
| 124 | timeout | Driver-enforced wall-clock timeout expired (GNU `timeout` convention), if/when such a limit exists | no |
| 128+n | signal | Only as in §4.3: handled `SIGINT` → 130, handled `SIGTERM` → 143, or propagation of a `run` child's signal death | no partial artifact |

Reserved, never emitted by the driver itself:

- **101** — Rust's panic/cargo convention. Explicitly not adopted;
  a Pirbaba panic is an ICE (70), so users are not trained to read
  another toolchain's code.
- **126 / 127** — shell conventions (not executable / not found).
  The driver reports those conditions as 3, 5, or 6 with a message.
  They may still appear when *propagating a `run` child's* exit (§4.2).
- **64–78** other `sysexits.h` values, and **8, 9, 11–69, 71–123,
  125** — unassigned, held for append-only growth. Emitting an
  unassigned code is itself a bug (test §8.6).

Design choice recorded: a small, gcc/rustc/go-familiar core (0/1/2)
plus a few script-distinguishable classes (3–7, 10), rather than full
`sysexits.h` (64/65/66/70/73/74/77/78), which almost no compiler
actually emits and users do not recognise. 70 is kept from sysexits
because "compiler bug" deserves a number far from user-error range.
This choice needs user ratification (§10).

### 2.1 Precedence when several failures exist

Deterministic, phase-ordered; the earliest failing phase wins, except
ICE which overrides everything:

1. Usage (2) is validated before any file is touched.
2. Input I/O (3) before parsing that input.
3. Source diagnostics (1) before codegen, output (4), and linking (5):
   a program that does not compile is never linked, and no output file
   is opened for it.
4. Environment (6) checks that can be done up front (target, stdlib)
   happen before compilation, so a doomed build fails fast and cheap.
5. ICE (70) at any point overrides any code that would otherwise be
   returned, because results after a compiler bug are untrustworthy.
6. Multiple source errors: all are reported (up to the diagnostic cap),
   code stays 1. Error *order* is sorted by (file, span) regardless of
   parallelism/`-j`, so stderr is reproducible.
7. Warnings never raise the code above 0 unless promoted (§3.3), and
   promoted warnings yield exactly 1, indistinguishable in code from
   errors (the stderr text says which).

### 2.2 What the code must not encode

- No packing of error counts, error kinds, or file indices into the
  code. Counts live in stderr text / JSON diagnostics.
- No dependence on locale, colour, tty-ness, or verbosity.
- No "success with warnings = 0 but different flavour" codes.

---

## 3. Stream discipline (normative proposal)

### 3.1 stdout — exhaustive allowlist

stdout may carry **only**:

| Case | Content |
|------|---------|
| `--help` / `help` explicitly requested | help text, exit 0 |
| `--version` | one line: name + version (+ commit), exit 0 |
| `-o -` (emit to stdout) | exactly the emitted bytes, nothing else |
| `fmt` reading stdin / `--stdout` | exactly the formatted source |
| query/list subcommands (if added) | exactly the requested answer; machine formats stay machine-clean |
| `run` | the child program's stdout, byte-exact passthrough (§4.2) |
| `test` | test harness's stdout **if** that is the ratified design; otherwise stderr — must be one, documented (§10) |

Anything not on this list on stdout is a bug, including: "Compiling…",
"Finished", timing summaries, download/cache progress, deprecation
notices, and "note: run with --verbose" hints. All of those are stderr
or nothing.

### 3.2 stderr — everything else

- All diagnostics: errors, warnings, notes, help/hint lines, ICE reports.
- Usage errors: short message + short usage to **stderr**, exit 2.
  (Contrast: explicitly requested `--help` → stdout, exit 0. Same text,
  different stream and code, decided by *why* it was printed.)
- `--verbose` progress and timing; `--time-passes`-style reports.
- Forwarded assembler/linker output: captured and re-emitted to
  stderr, prefixed with the tool name, whatever stream the tool used.
  A linker spewing to its stdout must not pollute our stdout.
- JSON diagnostics (`--diagnostic-format=json`, name TBD): to
  **stderr**, one JSON object per line, no human text interleaved,
  schema-version field present. Rationale: keeps `-o -` stdout pure,
  matching rustc. Exit code unchanged by format.

### 3.3 Warnings and promotion

- Warnings → stderr, exit 0, artifact produced.
- `--deny-warnings` / `-Werror` (name TBD): warnings become errors,
  exit 1, no new artifact. The stderr wording must say the warning was
  promoted, so the user is not hunting for a phantom error.
- `-q`/`--quiet` may suppress progress and, if ratified, warnings;
  it must **never** suppress errors or change any exit code.
- `--verbose` adds stderr only; it never changes codes.

### 3.4 Colour, tty, encoding

- ANSI colour only on stderr, only when stderr is a tty, honouring
  `NO_COLOR`, `TERM=dumb`, and `--color=auto|always|never` (name TBD).
  Piped/redirected stderr is plain text. stdout product is never
  coloured, even with `--color=always`.
- Progress spinners/bars: stderr + tty only; never in pipes or CI logs.
- All driver text is UTF-8. Bangla/Banglish/English parity includes
  stream and code (P5); a missing translation found at runtime is an
  ICE (70) — and a release blocker caught earlier by a catalogue
  completeness test — never a silent English fallback or placeholder.
- Hostile filenames: control characters, ANSI escapes, and newlines in
  paths or source excerpts are escaped in stderr, so a crafted filename
  cannot inject terminal escapes or fake log lines. Code unchanged.

### 3.5 Broken pipe and closed streams

- `pirbaba --help | head -1`: `EPIPE` on informational stdout →
  exit 0, silently. No panic, no "Broken pipe" spew. (Rust's default
  SIGPIPE-ignored + `println!` panic → 101 is the anti-pattern.)
- `EPIPE` while emitting an artifact to `-o -` → exit 4 (output I/O),
  with a stderr note if stderr is still open.
- stderr closed/unwritable: diagnostics are lost, exit code is still
  exactly as specified, no crash, no fallback dumping diagnostics to
  stdout.
- stdout closed on a build that writes nothing to stdout: still exit 0.
- `/dev/full` as stdout/stderr/output file: write errors are detected
  (checked `write`/`close`, not ignored), mapped per above, never ICE.

### 3.6 Ordering and flushing

- When stdout and stderr go to the same file (`2>&1`), relative order
  is deterministic: driver flushes stdout before emitting a stderr
  diagnostic, and flushes both before spawning a child (`run`, linker).
- No duplicated output from buffered data across `fork` (the classic
  double-flush bug): buffers are flushed or marked before fork, in the
  assembly bootstrap as much as in any later self-hosted driver.
- Line-buffered on tty, block-buffered on pipe is acceptable for
  stdout product; stderr diagnostics are unbuffered or line-flushed so
  a crash/ICE does not swallow the message explaining it.

---

## 4. Per-subcommand matrix (names proposed, none exist)

| Subcommand | 0 | 1 | 2 | 3/4/5/6/7 | 10 | 70 | stdout |
|---|---|---|---|---|---|---|---|
| `build` | built | source error / promoted warning | usage | as §2 | — | ICE | empty, unless `-o -` |
| `check` | type/borrow OK, no artifact written | source error | usage | input/env only | — | ICE | empty |
| `run` | child exited 0 | compile-phase source error, child **not** executed | usage | compile/link phase | — | ICE in compile phase | child's, byte-exact |
| `test` | all tests pass | compile-phase source error | usage | compile/link phase | ≥1 test failed | ICE / harness crash | TBD (§10) |
| `fmt` | formatted (in place: silent; stdin: stdout) | parse error, or `--check` would reformat | usage | input/output I/O | — | ICE | formatted source or empty |
| `fmt --check` | already formatted | would reformat (diff, if printed, to stdout only if ratified) | usage | I/O | — | ICE | TBD |
| `--help`/`help` | always (explicit) | — | unknown help topic | — | — | — | help text |
| `--version` | always | — | extra args with it | — | — | — | version line |

### 4.1 `check` specifics

Writes no artifact and must not create/modify the would-be output path,
cache files excepted only if documented. Warnings → stderr, exit 0.

### 4.2 `run` propagation (the one deliberate ambiguity)

- Compile phase fails → §2 code (1/3/5/6/70), child never executed,
  and a test must prove non-execution (marker file the child would
  create must not exist).
- Compile succeeds → child's exit code is propagated **verbatim**
  (0–255), child's stdout/stderr pass through byte-exact, driver adds
  nothing on either stream by default (`--verbose` may add a stderr
  phase line *before* exec).
- Child killed by signal n → driver exits 128+n; any explanatory note
  is stderr and verbose-only (the shell already reports signals).
- Documented ambiguity: `run` exiting 1 can mean compile error or child
  exited 1. This matches cargo/go-run practice and is accepted, not
  hidden; scripts needing the distinction run `build` then exec.

### 4.3 Signals to the driver itself

- `SIGINT` during compile: stop, remove temp output, exit 130.
  Second `SIGINT`: immediate termination.
- `SIGTERM`: same cleanup, exit 143.
- Signal handlers do async-signal-safe work only (set a flag / write to
  a self-pipe); cleanup and message printing happen in normal flow.
  In the assembly bootstrap this means the handler is a few instructions,
  not a diagnostic formatter.
- `SIGPIPE`: disposition chosen so §3.5 holds (ignore + handle `EPIPE`,
  or default-terminate only where that cannot corrupt an artifact);
  the choice must be written down when implemented, with a test.
- A signal death must never leave a partial file at the final output
  path (§5.4 atomic rename).

### 4.4 External tools (assembler/linker)

- Tool missing from `PATH`/sysroot → 5, stderr names the tool and where
  it was looked for.
- Tool exits k≠0 → 5, stderr records k. Tool killed by signal n → 5,
  stderr records n (not 128+n, to avoid looking like our own death).
- Tool output captured, forwarded to stderr prefixed (§3.2), truncated
  at a documented cap with a truncation note, never to stdout.

---

## 5. Design sketch (future implementation, not present)

### 5.1 Single funnel and enum

One `ExitClass` enum whose discriminants are exactly §2's table; one
`driver_exit(class) -> !` that (a) flushes stdout, (b) flushes stderr,
(c) removes registered temp files on failure classes, (d) exits with
the discriminant. Error types carry their class; `main` maps
`Result<(), DriverError>` to a class in exactly one place. No other
code path may terminate the process.

### 5.2 Stream writers

Two writer objects bound to fd 1 and fd 2 at startup; product writers
and diagnostic writers are distinct types, so "print diagnostic to
stdout" is a type error in a typed implementation and a greppable
violation in assembly. All `write` results checked; `errno` mapped by
one table (`ENOENT/EACCES` on input → 3, on output → 4, `ENOSPC` → 4,
`EPIPE` per §3.5, `ENOMEM`/limit → 7, unexpected → 70 with the errno
in the ICE report, never silently 1).

### 5.3 Subprocess status decoding

One helper decodes wait status (`WIFEXITED`/`WIFSIGNALED`) for linker,
assembler, and `run` child, applying §4.4 vs §4.2 policy by caller —
the two policies differ on purpose and must not be merged.

### 5.4 Atomic output

Write to a temp file in the output directory, `fsync` if ratified,
`rename` over the target only on full success. On any failure class:
temp removed, pre-existing target byte-identical. Alternative debated:
delete pre-existing target on failure so stale binaries cannot run
(gcc-like). Rejected in this draft as destructive and surprising;
flagged for user ruling (§10). Either way, the exit code — not file
existence — is the documented source of truth.

### 5.5 ICE report

Stderr only, exit 70, no artifact, contains: "internal compiler error"
wording in the selected language, driver version/commit, subcommand
(never full argv if it may contain secrets — redact by default),
source location of the failing invariant if known, and how to report
it (destination TBD). Backtrace only with an opt-in env var
(e.g. `PIRBABA_BACKTRACE=1`, name TBD), to stderr. ICE text must not
blame the user's code.

### 5.6 Diagnostic cap

`--max-errors=N` (name TBD): after N errors, emit one stderr note that
further diagnostics were suppressed, exit still 1. Cap affects volume,
never code or stream. Default cap TBD; unbounded is acceptable only
if a pathological-input test shows stderr volume stays sane.

---

## 6. Trilingual requirements for this slice

- Every message reachable from §2–§4 (usage, I/O, tool, env, ICE,
  promoted-warning, timeout, truncation notes) exists in English,
  Bangla script, and Banglish before the feature ships. No subset.
- Catalogue completeness is a build/test gate: a message key missing
  any of the three is a failing test, not a runtime surprise.
- Golden tests run the same fixture in all three languages and assert
  identical exit code, identical stream assignment, identical spans;
  only message text differs.
- Flag/subcommand names themselves: whether they also get Bangla/
  Banglish aliases is a language-design question outside this slice;
  whichever way it is decided, aliases must not change codes/streams.

---

## 7. Static / audit checks (to build with the driver)

7.1 Table-vs-code consistency: a script extracts §2's table (or a
machine-readable copy of it) and the `ExitClass` enum and diffs them.
Doc and code cannot drift silently.

7.2 stdout-writer audit: grep/AST check that only allowlisted call
sites (§3.1) hold the stdout writer.

7.3 Termination audit: only `driver_exit` contains an exit syscall /
`process::exit` / `exit_group`; allowlist is one site.

7.4 Message-catalogue audit: every diagnostic key × 3 languages (§6).

7.5 No-101 audit: the literal 101 must not appear as an exit value
anywhere (guards against copying Rust panic handling by habit).

---

## 8. Test plan (none of these tests exist yet)

Harness shape for every case: run driver with stdout and stderr
captured **separately**, assert (exit code, exact stdout or
stdout-empty, stderr class/pattern, artifact existence + hash).
Asserting merged output is forbidden — it cannot catch stream bugs.

8.1 **Code matrix.** One fixture per §2 row × each subcommand in §4
where applicable: valid program; lex error; parse error; type error;
borrow error; warning-only; warning + `--deny-warnings`; unknown flag;
missing argument; missing input; directory as input; unreadable input
(note: running as root defeats permission fixtures — harness must
detect and skip loudly, not pass vacuously); unwritable output dir;
output to `/dev/full`; fake linker scripts that exit 7, kill
themselves with a signal, spew to stdout+stderr, and are absent from
`PATH`; unsupported target; missing stdlib; resource-limit fixture;
deliberate ICE fixture (test-only trigger flag, never in release);
timeout fixture if timeouts exist.

8.2 **Stream matrix.** For every 8.1 case: stdout empty unless §3.1
allows product; `--help` stdout+0 vs bad-flag usage stderr+2;
`--version` stdout+0; `-o -` stdout is byte-exact artifact and stderr
carries any warnings; success build/check silent on both streams;
`--verbose` changes stderr only; `-q` never hides an error.

8.3 **`run` propagation.** Child exits 0, 1, 2, 42, 255 → driver
returns exactly that; child writes known bytes to stdout and stderr →
byte-exact passthrough, driver adds nothing; child killed by
`SIGTERM`/`SIGKILL` → 143/137; compile error → 1 and child marker
file absent; child stdout is binary/non-UTF-8 → passthrough unaltered.

8.4 **Pipe/closed-fd.** `--help | head -1` → 0, no stderr spew;
`-o -` into a closed pipe → 4; stderr to `/dev/full` or closed →
correct code, no crash, nothing rerouted to stdout; stdout closed on
silent build → 0.

8.5 **Signals.** Send `SIGINT`/`SIGTERM` mid-compile (slow fixture):
exit 130/143, no partial artifact, pre-existing output untouched,
temp files gone. Double-`SIGINT` terminates promptly.

8.6 **Fuzz/property.** Random argv, random env, random source bytes:
driver always terminates with a code from §2's assigned set (or a
propagated `run` child code), never dies by signal, never emits an
unassigned code, stdout obeys §3.1. Any ICE (70) found by fuzzing is
a filed bug, not an acceptable outcome.

8.7 **Trilingual goldens.** §6 fixtures × 3 languages: same code,
same streams, same spans.

8.8 **Colour/tty.** Under a pty: colour on stderr only; piped: no
ANSI anywhere; `NO_COLOR` and `--color=never` honoured;
`--color=always` still never colours stdout product.

8.9 **Determinism.** Same failing multi-file input, repeated runs and
varying `-j`: identical code, identical stderr byte-for-byte.

8.10 **Atomicity.** Pre-existing output + each failure class →
output hash unchanged, no temp litter in the directory. Success →
output replaced atomically (no observable partial file).

---

## 9. C / Rust / Go comparison criteria

This slice is correctness, not speed; the charter's three-way
comparison applies as (a) convention parity/divergence and
(b) overhead budgets. **No numbers exist yet; none are claimed.**
When a driver exists, record tool versions, machine, warm/cold state,
run count (≥30 for startup timings), median and p95, and report the
geomean across the benchmark set — per charter, no claim without
numbers.

### 9.1 Convention criteria (what to match, what to deliberately differ)

| Reference | Adopt | Deliberately differ |
|---|---|---|
| C: gcc/clang | 0/1 core, silent success, diagnostics to stderr, `-o -` stdout purity | gcc collapses usage/IO/link failures mostly into 1; Pirbaba distinguishes 2/3/4/5 for scripts |
| Rust: rustc/cargo | diagnostics + JSON diagnostics to stderr, warnings→0 / deny→1, ICE is a distinct class with a bug-report message, colour/`NO_COLOR` handling | rustc/cargo panic/ICE surface as 101; Pirbaba uses 70 and treats any panic path as a bug to eliminate, incl. EPIPE panics |
| Go: go tool / gofmt | fast, quiet driver; `fmt --check`-style exit 1; single-binary simplicity | `go run` wraps child failure messaging; Pirbaba propagates child code verbatim and stays silent (§4.2). `go test` failure is 1; Pirbaba proposes 10 so CI can tell "tests failed" from "didn't compile" |

Divergences are only acceptable if they stay in this table with a
reason; an accidental divergence found by tests is a bug.

### 9.2 Overhead criteria (budgets to ratify, then measure)

- `--version` / `--help` startup: median wall time no worse than the
  Go tool's equivalent on the same machine (Go is the compile-speed
  reference; a driver that is slow to say hello will be slow to build).
- Success-path overhead: stream/exit machinery adds no measurable
  time to a silent successful build vs the same build measured
  end-to-end against `gcc -O2`, `rustc`, and `go build` on the
  charter's benchmark programs; report all four, geomean included.
- Error-path latency: time from invocation to final diagnostic +
  exit for a fixture with 1 error and one with 100 errors, vs
  gcc/clang, rustc, go build on equivalent broken programs.
  Diagnostic rendering (incl. Bangla/Banglish text) must not make
  the error path the slow path users avoid.
- Memory: peak RSS on success and error paths reported alongside
  timings; resource-limit class (7) must trigger before the host
  OOM-killer does (memory-safe-as-Rust includes the driver itself).

### 9.3 Acceptance thresholds

- 100% of §8 matrix green, in all three languages, before this slice
  is called done. Partial matrix = not done, reported as a fraction.
- Zero unassigned codes and zero signal deaths in the §8.6 fuzz run
  (corpus size and duration recorded with the result).
- §7 audits wired into the project's verification path and green.
- §9.2 numbers measured and published in-repo next to the budgets;
  a missed budget is reported as missed, not re-baselined silently.

---

## 10. Open questions for the user

1. Ratify the §2 table (small core + 3–7/10/70), or prefer full
   `sysexits.h` values, or strict gcc-style 0/1/2 only?
2. `run`: verbatim child-code propagation (§4.2), accepting the
   exit-1 ambiguity — or wrap child failure in a distinct code?
3. `test` failure = 10 (distinct from compile error 1), or 1 like Go?
4. Pre-existing output on failure: untouched (§5.4, this draft) or
   deleted so stale artifacts cannot run?
5. `test` harness output stream, and `fmt --check` diff stream (§4).
6. Flag names: `--deny-warnings` vs `-Werror`, diagnostic-format and
   colour flag spellings, and whether flags/subcommands get
   Bangla/Banglish aliases (§6).
7. ICE report destination and backtrace env-var name (§5.5).
8. Default diagnostic cap, if any (§5.6); timeout feature existence
   (code 124 reserved either way).

---

## 11. Acceptance checklist for this slice

- [ ] §10 questions answered; §2 table frozen as append-only API.
- [ ] Driver implements §2–§5; `ExitClass` enum matches §2 exactly.
- [ ] §7 audits exist and pass.
- [ ] §8 test matrix implemented and green ×3 languages; fraction
      reported honestly until it is 100%.
- [ ] §9.2 measurements taken vs gcc/clang, rustc/cargo, go tool on
      one machine, versions + geomean recorded; budgets met or misses
      reported as misses.
- [ ] Docs updated from "proposal" to "behaviour" only after the
      above; until then this file's UNIMPLEMENTED header stays.

Until every box is checked: **unimplemented, unverified, no claim.**
