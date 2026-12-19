# 52 — Runtime Panic Handler v2

> **Status: SPEC / DESIGN ONLY — UNIMPLEMENTED.**
> No panic runtime, hook, unwinder, backtrace capture, symboliser, or test
> described here exists yet. Nothing in this document is a claim of working
> code, passing tests, or roadmap-gate progress. Counts for this slice:
> implemented `0`, tested `0`, verified `0`. This file is the deliverable.
>
> Proposed decisions below are **proposals, not ratified rulings**, unless a
> later decision record says otherwise. Open questions are listed in §13.

## 1. Scope

This slice covers exactly four things:

1. The **panic handler**: what happens from the moment a panic is raised
   until the process dies.
2. The **trilingual panic message**, including source **file / line / column**.
3. **Abort semantics**: signal, exit status, flushing, re-entrancy, and what
   deliberately does *not* run.
4. The **backtrace plan**: capture, symbolisation, formatting, and phasing.

Out of scope (separate slices, referenced only at the boundary): the
allocator and OOM policy, stack-overflow guard pages, signal handling in
general, the debugger interface, `Result`/error types, and diagnostics for
compile-time errors. Where those meet panic, this document states the
interface it needs, not their design.

### 1.1 What a panic is

A panic is a **programmer-error / broken-invariant** failure, not ordinary
control flow and not an expected runtime condition. Expected failures
(file not found, parse error, network down) belong in `Result`-style
returns. Panic sources:

| Source | Example | Payload origin |
|---|---|---|
| Explicit panic | `panic("queue invariant broken")` | user message |
| Formatted panic | `panic("bad index {i} of {n}")` | user message, formatted |
| Assertion | `assert(x > 0)`, `assert_eq(a, b)` | user message or generated |
| Unwrap / expect | `opt.unwrap()`, `res.expect("config loaded")` | generated + user note |
| Bounds check | `arr[i]` out of range | generated |
| Arithmetic trap | division/remainder by zero; overflow in checked mode | generated |
| Unreachable | `unreachable()` reached | user message or generated |
| Todo / unimplemented | `todo()`, `unimplemented()` | generated |
| Explicit abort from std | invariant failure inside the standard library | generated |

Not panics (distinct paths, must not be conflated in messages or codes):
allocation failure (§9.4), stack overflow (§9.5), foreign signal
(SIGSEGV/SIGBUS from a bug or FFI), and `exit(code)` normal termination.

## 2. Design goals and non-goals

### Goals

- **G1 — Never silent.** A panic always produces a message on stderr (fd 2)
  before death, even under allocation failure, a broken heap, or a panic
  inside the handler itself. The last-resort path uses no allocation.
- **G2 — Located.** Every panic names file, line, and column of the panic
  site (or of the caller, for `#[track_caller]`-style APIs), in all three
  languages, with identical information content.
- **G3 — Trilingual parity.** English, Bangla script, and Roman Bangla
  (Banglish) carry the *same fields, same codes, same numbers*. No language
  is a reduced subset. This mirrors the standing project rule that the
  three forms are same-to-same.
- **G4 — Deterministic death.** One defined termination mechanism, one
  defined status, no destructors/`atexit` surprises on the panic path.
- **G5 — Zero cost when it never happens.** No per-call overhead in normal
  execution beyond the checks themselves (bounds, division). Location data
  lives in read-only data, not in registers or stack slots on hot paths.
- **G6 — Honest frames.** A backtrace shows real frames or says `unknown`;
  it never invents function names, lines, or inlining it cannot prove.
- **G7 — FFI-safe.** A panic never unwinds through a C ABI frame.

### Non-goals

- Recoverable exceptions as general control flow (see §4.3 on `recover`).
- Printing to stdout, logging frameworks, or crash-report upload.
- Pretty terminal UI: no colour by default on non-TTY, no box drawing.
  The message must survive `2>file`, CI logs, and `grep`.
- Translating user-supplied messages (§5.3).

## 3. Comparison criteria: C / Rust / Go

The design is judged against the three reference models. Criteria are
stated so a reviewer can score this proposal, not as marketing.

| # | Criterion | C | Rust | Go | Pirbaba v2 proposal |
|---|---|---|---|---|---|
| C1 | Mechanism | `abort()`, `assert` macro, signals; no language panic | panic = unwind or abort (build option) | panic = unwind goroutine stack, `recover` in `defer` | **abort-only in v2** (§4); unwind deferred, gated |
| C2 | Recoverable? | `setjmp/longjmp` (unsafe, manual) | `catch_unwind` (not for control flow) | `recover()` idiomatic at boundaries | **No recover in v2**; revisit only with unwind |
| C3 | Message + location | `assert` prints expr/file/line (libc-dependent) | `thread 'main' panicked at file:line:col:` + payload | `panic: msg` + goroutine stack | file:line:col + code + payload, trilingual (§5) |
| C4 | Payload typing | none (string at best) | `Box<dyn Any>`, string downcast | `any` value | string payload only in v2; typed payload deferred |
| C5 | Hook | `SIGABRT` handler (async-signal-unsafe traps) | `set_hook`, `PanicHookInfo` | none (runtime prints) | `set_panic_hook` (§7), panic-in-hook ⇒ abort |
| C6 | Destructors on panic | none run on `abort` | run during unwind (`Drop`) | `defer` runs during unwind | **none run** (abort); documented consequence (§4.2) |
| C7 | Thread panic | whole process dies | thread dies; `join` returns `Err`; process lives | unrecovered ⇒ whole process dies | **whole process dies** in v2 (abort); named limitation |
| C8 | FFI boundary | n/a (it is C) | panic across `extern "C"` ⇒ abort | cgo boundary rules | abort at boundary, never unwind through (§8) |
| C9 | Backtrace | `backtrace()` (glibc), often unsymbolised | `RUST_BACKTRACE=1/full`, symbolised, inlined frames | always printed, all goroutines on crash | opt-in env, symbolised when debug info exists (§10) |
| C10 | Exit status | SIGABRT (shell: 134) | 101 (unwind) / SIGABRT (abort) | exit status 2 | SIGABRT (§6.2) |
| C11 | Double panic | n/a | abort ("panic in a function that cannot unwind" / drop panic) | fatal error | immediate abort, minimal static message (§9.1) |
| C12 | Allocation in handler | libc-dependent | hook may allocate; payload pre-boxed | runtime, preallocated fatal path | **allocation-free default path** (§6.3) |
| C13 | Localisation | locale via libc, assert text fixed | English only | English only | **en / bn / Banglish parity** (§5) — the differentiator |
| C14 | Cost when unused | zero | near-zero (landing pads / tables) | defer/panic tables in binary | zero beyond checks; location in `.rodata` |
| C15 | Determinism / reproducibility | path strings as compiled | `--remap-path-prefix`, relative paths | build paths embedded | relative + remappable paths (§5.4) |

**Reading of the table.** Rust is the closest model and the main source of
borrowed semantics (location, hook, `track_caller`, backtrace env). Go is
the model for "panic is for bugs, recover only at boundaries" — but Go's
always-on full-goroutine dump and exit 2 are not adopted. C is the floor:
anything Pirbaba does must be strictly more informative and safer than
`assert` + `abort`, while keeping C's zero-cost and FFI clarity. Where v2
is weaker than Rust (C2, C6, C7), that is a deliberate phasing choice,
named as a limitation, not hidden.

## 4. Core semantic decision: abort-only in v2

### 4.1 Proposal

**v2 panics abort the process. There is no unwinding and no `recover`.**

Rationale: unwinding requires correct unwind tables, landing pads,
destructor ordering under panic, panic-safety reasoning for every std
type, and a `catch` boundary design. Shipping that half-correct is worse
than not shipping it: a buggy unwinder corrupts state silently, while
abort is loud and final. Abort-only also matches the resource-governance
posture (never hang, never half-die) and keeps the FFI story trivially
sound.

### 4.2 Consequences, stated plainly

- Destructors / `defer`-equivalents **do not run** on panic. Files may be
  unflushed, locks unreleased, temp files left behind. Code that must
  clean up must do so on its error paths, not rely on panic cleanup.
- A panic in any thread kills the whole process (Go-like, unlike Rust).
- `catch_unwind`-style isolation (e.g. per-request panic containment in a
  server) is impossible in v2; process-level isolation is the answer.
- Library code must therefore panic *less*: fallible operations return
  errors; panic is reserved for invariants the caller cannot fix.

### 4.3 Future unwind (deferred, gated)

Unwind may be added later behind a build option (`panic=unwind` vs
`panic=abort`, Rust-style), with `recover` only at explicit boundaries
(Go-style discipline). Preconditions before it can be proposed as real:
unwind-table generation proven by tests, destructor-under-panic ordering
specified, panic-safety audit of std collections, FFI boundary rule (§8)
implemented, and the abort path retained as the fallback. Until then, any
document or code claiming unwind/recover support is false.

## 5. The trilingual message

### 5.1 Language selection

Selection order (first match wins):

1. `PIRBABA_LANG` environment variable: `en` | `bn` | `banglish`
   (also accept `bn-Latn` as an alias for `banglish`, `en-US`/`en-GB` → `en`).
2. Programmatic override set before any panic
   (`runtime::set_panic_language(...)`, §7) — actually this ranks *above*
   env if explicitly called; see §13 open question Q3. Proposal: explicit
   API call wins over env, because a program embedding Pirbaba owns its UI.
3. `LANG` / `LC_ALL` if it clearly indicates Bangla (`bn_*` → `bn`).
4. Default: `en`.

An unrecognised value falls back to `en` and must not itself panic or
print noise on the panic path. Language is resolved once, cached, and
reading it must not allocate on the panic path.

### 5.2 Message format

One header line, then optional note lines, then the optional backtrace
(§10), then a final line only if a backtrace was suppressed by default
(§10.3). Fields, in fixed order, identical across languages:

```
<thread> '<name>' <panicked> <at> <file>:<line>:<col>: [<code>] <message>
```

Concrete renderings of the same panic (division by zero at
`src/main.prr:12:5`, thread `main`, code `PB-PANIC-004`):

```text
thread 'main' panicked at src/main.prr:12:5: [PB-PANIC-004] division by zero
```

```text
থ্রেড 'main' src/main.prr:12:5-এ প্যানিক করেছে: [PB-PANIC-004] শূন্য দিয়ে ভাগ করা হয়েছে
```

```text
thread 'main' src/main.prr:12:5-e panic koreche: [PB-PANIC-004] shunno diye bhag kora hoyeche
```

Rules:

- **Stable code.** Every generated panic kind has a permanent code
  (`PB-PANIC-NNN`). Codes never change meaning; new kinds get new codes.
  Codes are language-independent so logs can be grepped across languages.
- **Numbers are ASCII digits** in all three languages (line, column,
  indices, lengths). Rationale: copy-paste into editors, `grep`, and CI
  tooling. (Bangla digits are a §13 question, not silently assumed.)
- **File path, thread name, and code are byte-identical** across languages.
- Line and column are 1-based. Column counts Unicode scalar values from
  line start, not bytes and not terminal cells — so a Bangla identifier
  before the panic site does not shift the column unpredictably. This must
  match the compiler's diagnostic column convention; if diagnostics use a
  different convention, one of them is wrong and must be unified.
- The header is a **single line** unless the user message itself contains
  newlines (§5.3). No wrapping: long paths stay on one line for tooling.

### 5.3 User messages are never translated

A user-supplied message is printed **verbatim** (UTF-8) inside the
localised frame. The runtime does not translate, transliterate, or
"correct" it. Generated messages (bounds, division, unwrap, …) come from
the trilingual catalog (§5.5) and are fully localised, including their
interpolated numbers.

Sanitisation (all languages): control characters in the user message,
thread name, and file path — notably ESC (terminal escape injection),
CR, and NUL — are escaped (`\x1b`, `\r`, `\0` style) before writing, except
`\n` and `\t` in the user message which pass through. A panic message must
not be able to repaint the terminal or forge a fake second panic line
that looks like a header: continuation lines of a multi-line user message
are indented by two spaces. Invalid UTF-8 cannot occur if the string type
guarantees UTF-8; if a raw-bytes payload is ever allowed, it is escaped
losslessly, never lossy-replaced silently.

Truncation: a user message longer than 4 KiB is truncated on a UTF-8
boundary with a localised `… [truncated N bytes]` suffix. The handler must
not allocate to format an unbounded message (§6.3).

### 5.4 File path rules

- Paths are stored **relative to the build/workspace root** where
  possible; absolute paths from the build machine must not leak by
  default (privacy + reproducibility, criterion C15).
- A `--remap-path-prefix <from>=<to>` compiler option (Rust-style)
  rewrites stored prefixes; remapping applies to panic locations and
  backtrace file names alike.
- Path separator in messages is `/` on all platforms.
- If location is genuinely unknown (e.g. panic raised from a foreign
  callback with no Pirbaba frame), print `<unknown>` localised
  (`<unknown>` / `<অজানা>` / `<ojana>`) instead of inventing a file.
  A fabricated location is a bug, not a fallback.

### 5.5 Generated-message catalog (initial set)

Each entry: code, meaning, and the three renderings with `{placeholders}`.
This catalog is the parity contract — adding a kind requires all three
rows in the same change.

| Code | en | bn | banglish |
|---|---|---|---|
| PB-PANIC-001 | `explicit panic` | `স্পষ্ট প্যানিক` | `sposto panic` |
| PB-PANIC-002 | `assertion failed: {expr}` | `দাবি ব্যর্থ হয়েছে: {expr}` | `dabi byartho hoyeche: {expr}` |
| PB-PANIC-003 | `index out of bounds: index {i}, length {n}` | `সূচক সীমার বাইরে: সূচক {i}, দৈর্ঘ্য {n}` | `suchok shimar baire: suchok {i}, doirgho {n}` |
| PB-PANIC-004 | `division by zero` | `শূন্য দিয়ে ভাগ করা হয়েছে` | `shunno diye bhag kora hoyeche` |
| PB-PANIC-005 | `remainder by zero` | `শূন্য দিয়ে ভাগশেষ বের করা হয়েছে` | `shunno diye bhagshesh ber kora hoyeche` |
| PB-PANIC-006 | `arithmetic overflow` | `গাণিতিক ওভারফ্লো` | `ganitik overflow` |
| PB-PANIC-007 | `called unwrap on an empty value` | `খালি মানের উপর unwrap ডাকা হয়েছে` | `khali maner upor unwrap daka hoyeche` |
| PB-PANIC-008 | `called unwrap on an error value: {err}` | `ত্রুটি মানের উপর unwrap ডাকা হয়েছে: {err}` | `truti maner upor unwrap daka hoyeche: {err}` |
| PB-PANIC-009 | `reached unreachable code` | `অপৌঁছনীয় কোডে পৌঁছানো হয়েছে` | `opouchhoniyo code-e pouchhano hoyeche` |
| PB-PANIC-010 | `not yet implemented` | `এখনো বাস্তবায়িত হয়নি` | `ekhono bastobayito hoyni` |
| PB-PANIC-011 | `internal error: {detail}` | `অভ্যন্তরীণ ত্রুটি: {detail}` | `obhyontorin truti: {detail}` |

Wording is draft and needs a native-speaker review pass for the Bangla
and Banglish rows before freeze; the *structure* (codes, placeholders,
parity) is the spec, the exact phrasing is revisable until v2 freezes.
Note `unwrap`, `panic`, `overflow`, `code` stay as loanwords in all three
— consistent with how these terms are actually used — rather than
inventing purist translations nobody recognises.

## 6. Abort semantics

### 6.1 Sequence

On panic, the default handler performs, in order:

1. **Claim the panic slot.** Atomically mark "panicking" (thread-local
   flag + process-global state). If already panicking on this thread,
   go straight to §9.1 (double panic).
2. **Capture** location, payload, thread name/id, and (if enabled, §10)
   return addresses into preallocated / stack storage. No allocation.
3. **Invoke the hook** if one is installed (§7); otherwise the default
   printer. The hook receives the full `PanicInfo`; if it returns, the
   process still aborts — a hook can observe and log, never veto death.
4. **Flush stdout best-effort** (so prior program output is not lost or
   reordered after the panic message), with a bounded, non-blocking
   attempt: if stdout is a full pipe with no reader, the handler must not
   hang. Proposal: attempt flush only if stdout is a TTY or regular file;
   never block indefinitely. (Open detail, §13 Q4.)
5. **Write the message** to fd 2 with raw `write(2)`-equivalent calls,
   retrying on `EINTR`, stopping silently on `EPIPE`/closed stderr.
   stdio buffering is bypassed entirely.
6. **Abort**: raise `SIGABRT` (see §6.2), so debuggers, core dumps, and
   supervisors see a crash, not a clean exit. If `SIGABRT` is blocked or
   ignored, reset its disposition to default and re-raise; final fallback
   is `_exit(134)`-equivalent so the process cannot survive its own panic.

### 6.2 Exit status

Death by `SIGABRT`: a shell reports `134` (128+6); `waitpid` reports
"terminated by signal 6". This is chosen over Rust's `101` and Go's `2`
because (a) it matches C `abort()` expectations of supervisors and CI,
(b) it enables core dumps where the system allows them, and (c) it cannot
be confused with a program that merely returned an error code. The
trade-off — some harnesses treat signal death as "crashed" vs "failed" —
is accepted and must be documented for test-runner integration.
Core-dump generation itself is the OS's policy (`ulimit -c`, systemd),
not something the runtime forces or suppresses.

### 6.3 Allocation-free, re-entrancy-safe handler

The default path must work when the heap is exhausted or corrupted:

- Formatting uses a fixed stack buffer (proposal: 8 KiB) and
  write-what-fits semantics; overflow truncates with the §5.3 suffix.
- No locks that user code could hold: the handler takes no mutex that is
  ever held across user code. Concurrent panics on multiple threads:
  the first to claim the global slot prints the full message; others
  print a one-line localised "panic in thread '<name>' while panicking"
  (or nothing, if even that risks interleaving) and abort. Interleaved
  half-lines from two threads are a defect.
- The handler is **not** async-signal-safe by accident: it is entered
  from normal code, not from a signal handler, and must never be called
  from one. Stack-overflow and SIGSEGV paths (§9.5) use a separate
  minimal printer on an alternate stack, if/when they exist.
- Locale, language, and backtrace settings are read from cached atomics,
  never by re-parsing the environment on the panic path (env access is
  not thread-safe against concurrent `setenv`).

## 7. Panic hook API (proposed surface)

```text
struct PanicInfo {
    message: &str,            // payload, verbatim user text or catalog text
    code: PanicCode,          // PB-PANIC-NNN, or None for pure user panic?
    location: Option<Location>, // file, line, col
    thread_name: &str,
    thread_id: ThreadId,
}

fn set_panic_hook(hook: fn(&PanicInfo))        // replaces default printer
fn take_panic_hook() -> Option<...>            // restore default
fn set_panic_language(lang: Language)          // en | bn | banglish
```

Rules:

- Exactly one hook at a time; installing replaces, it does not chain
  (chaining is the installer's job, Rust-style). Default printer is
  restored by `take_panic_hook`.
- The hook runs on the panicking thread, before abort. It may allocate
  and do I/O at its own risk; the runtime guarantees only that the
  *default* path is allocation-free.
- **A panic inside the hook is a double panic** (§9.1): minimal static
  message, immediate abort. The hook is never re-entered.
- The hook cannot resume execution, suppress the abort, or change the
  exit status. Returning from the hook = proceed to abort.
- Hook installation is process-global and thread-safe; a hook installed
  concurrently with a panic may or may not observe that panic — this
  race is documented, not synchronised away.
- `PanicInfo` field set is deliberately small in v2 (string payload
  only, criterion C4). Typed payloads, if ever added, extend — never
  break — this struct (non-exhaustive).

Whether a pure user `panic("msg")` carries code `PB-PANIC-001` or no
code is §13 Q2; proposal: it carries `001`, so every panic line is
greppable by code.

## 8. FFI boundary

- A panic must **never unwind through a C frame** (and in abort-only v2,
  never "return" through one either). A Pirbaba function exported with C
  ABI that panics aborts inside the boundary wrapper; the C caller sees
  process death, never a half-returned call.
- Conversely, a foreign callback invoked from Pirbaba that longjmps or
  throws through Pirbaba frames is undefined behaviour and documented as
  such; the runtime makes no attempt to catch it in v2.
- If a future unwind mode exists, the boundary wrapper catches the panic
  and converts it to abort (Rust's `extern "C"` rule), with a distinct
  localised note: "panic in function that cannot unwind across FFI
  boundary" (catalog entry to be added then, in all three languages).

## 9. Edge cases

### 9.1 Double panic / panic in handler or hook

Second panic on the same thread while handling the first: print one
static, pre-rendered line per language (no formatting, no allocation,
chosen by cached language) — e.g. en: `panic while panicking — aborting`
— then abort immediately. No backtrace attempt. This path must be
testable by a hook that panics.

### 9.2 Panic in a destructor-equivalent / cleanup

In abort-only v2 destructors do not run on panic, so this reduces to: a
panic raised *during normal cleanup* (scope exit on a non-panic path) is
an ordinary panic. If unwind is ever added, panic-during-unwind becomes
the double-panic abort above. Specifying this now prevents a future
design from inventing different semantics silently.

### 9.3 Concurrent panics

Covered in §6.3: one full message, others minimal, single abort. The
process must die exactly once, promptly, even if N threads panic at once.

### 9.4 Allocation failure is not a panic

OOM gets its own message and code family (e.g. `PB-OOM-001`,
"memory allocation of {n} bytes failed" + trilingual rows, owned by the
allocator slice) and the same abort mechanism. It must not be reported
as a user panic, must not run the panic hook (the hook may allocate),
and must not attempt a formatted backtrace that allocates. Interface
needed from this slice: the allocation-free printer and abort sequence
of §6, reusable with a different header.

### 9.5 Stack overflow is not a panic

Overflow is detected by guard page / SIGSEGV on an alternate signal
stack, with a minimal static message ("thread '<name>' has overflowed
its stack" + trilingual rows) and abort. It cannot use the normal
handler (the stack is gone). Detection design belongs to the threading /
runtime slice; this slice only fixes the message-parity and
not-a-panic requirements so the two are never merged.

### 9.6 Broken / closed stderr, full disk

Writes fail silently; abort proceeds. The handler never retries
indefinitely, never writes the panic message to stdout as a fallback
(that would corrupt program output protocols), and never blocks on a
full pipe beyond the OS `write` semantics for fd 2.

### 9.7 Very long / hostile inputs

Huge user message (truncation, §5.3), message with ANSI escapes / CR /
fake header lines (escaping + indent, §5.3), file path with newline or
escape (escaped), thread name likewise, non-ASCII identifiers in paths
(passed through as UTF-8). Each is a named test (§11), not a hope.

## 10. Backtrace plan

### 10.1 Phasing (honest)

| Phase | Capability | Status |
|---|---|---|
| B0 | No backtrace; header line + "backtrace disabled" note when env requests one | first shippable step |
| B1 | Capture return addresses; print raw `frame N: 0xADDR` list | needs frame-pointer or unwind-table walk |
| B2 | Symbolise: function name (demangled, trilingual identifiers intact) via symbol table | needs symbol table in binary / side file |
| B3 | File:line per frame via DWARF (or platform equivalent), inline frames expanded and marked | needs debug-info emission + parser |
| B4 | Short vs full modes, std/runtime frames collapsed in short mode | polish on B3 |

No phase is implemented. B0's note must say plainly that backtraces are
not yet supported, in the selected language — never silently omit a
requested backtrace, and never print fake frames to look complete.

### 10.2 Controls

- `PIRBABA_BACKTRACE=0` (default proposal): no backtrace; header carries
  a one-line localised hint that `PIRBABA_BACKTRACE=1` enables it.
  Default-off matches Rust and keeps CI logs short; Go's always-on dump
  is rejected for noise, but see §13 Q1.
- `PIRBABA_BACKTRACE=1`: short backtrace (user frames, runtime frames
  collapsed to a single `… N runtime frames hidden …` localised line).
- `PIRBABA_BACKTRACE=full`: every frame, including runtime/std, with
  inline frames expanded.
- A programmatic override mirrors the hook API for embedders.
- Capture cost is paid only on panic; symbolisation is lazy (only when
  printing). Normal execution pays nothing (G5) — which constrains the
  codegen choice: frame pointers kept, or `.eh_frame`-style unwind
  tables emitted, but not both paid for blindly. That codegen decision
  belongs to the backend slice; this slice requires *one* of them to be
  guaranteed in builds that claim B1+, and tail-call optimisation must
  be documented as frame-eliding (a tail-called frame legitimately does
  not appear; the printer must not resurrect it).

### 10.3 Format

```text
stack backtrace:
   0: pirbaba::runtime::panic_handler
   1: my_app::queue::push
             at src/queue.prr:48:9
   2: my_app::main
             at src/main.prr:12:5
note: some details are omitted, run with PIRBABA_BACKTRACE=full for a verbose backtrace.
```

- Header, `at`, omission note, and `unknown` frames are localised;
  function names, paths, and numbers are not translated.
- Unknown frame: `  N: <unknown>` (localised) — address shown only in
  `full` mode. Raw addresses are omitted in short mode (ASLR noise,
  useless in bug reports, mildly privacy-relevant).
- Stripped binary / no debug info: frames degrade to names-only, then
  to `<unknown>`, with a localised note that debug info is missing.
  Degradation is announced, never silent.
- Inlined frames (B3) are marked localised `(inlined)` so a reader does
  not hunt for a call that does not exist in the binary.

### 10.4 What backtraces must never do

Allocate unboundedly, read arbitrary files beyond the binary's own
debug data, follow network paths, demangle into a different language's
identifiers, or take so long that a supervisor's kill timeout fires
first (proposal budget: symbolisation capped, e.g. 256 frames max,
truncation announced localised).

## 11. Test plan

All tests are **to be written**; none exist. Panic tests are necessarily
subprocess tests: spawn a small program that panics, assert on stderr
bytes, death-by-signal, and absence of stdout corruption.

### 11.1 Message and location

- T1 Golden files: each catalog code (§5.5) × each language (en/bn/
  banglish) — exact stderr match, including code, file, line, col.
  Parity check is mechanical: same code/numbers/path across the three
  goldens, enforced by the test harness, not by eyeballing.
- T2 Location accuracy: panic at known line/col, including after Bangla
  identifiers and multi-byte characters on the same line (column =
  scalar count, §5.2); panic inside a `track_caller` API reports the
  *caller's* location; nested `track_caller` chains report the outermost
  non-`track_caller` caller.
- T3 Language selection: env precedence (§5.1), invalid value → `en`,
  `bn-Latn` alias, API override, cached (changing env after start does
  not flip language mid-process — or, if that is decided otherwise, the
  test pins whichever behaviour was chosen).
- T4 User message verbatim: Bangla message under `en` frame and vice
  versa; multi-line message indented, cannot forge a header; ANSI/CR/NUL
  escaped; 100 KiB message truncated at 4 KiB on a UTF-8 boundary with
  localised suffix.

### 11.2 Abort semantics

- T5 Death is by SIGABRT (signal 6), not exit code; shell status 134.
- T6 Destructors/`atexit` handlers do **not** run (pin the §4.2
  consequence so it cannot change silently).
- T7 Stdout written before the panic is present and ordered before the
  stderr message when both go to the same file; no stdout deadlock when
  stdout is a full pipe (timeout-guarded test).
- T8 Closed stderr / `EPIPE`: process still dies by SIGABRT, promptly.
- T9 Double panic: hook that panics → static double-panic line, SIGABRT,
  no recursion, no hang.
- T10 Concurrent panics: N threads panic simultaneously → exactly one
  full header, no interleaved partial lines, single SIGABRT, bounded time.
- T11 Thread panic kills process (pin §4.2 limitation explicitly).
- T12 FFI: exported C-ABI function panics → SIGABRT, C caller never
  regains control (test harness in C asserts it does not return).

### 11.3 Hook

- T13 Custom hook receives correct `PanicInfo` (message, code, location,
  thread name); process still aborts after hook returns.
- T14 `take_panic_hook` restores default printer; replacing a hook does
  not chain to the previous one.

### 11.4 Backtrace (per phase, gated)

- T15 B0: `PIRBABA_BACKTRACE=1` prints the honest not-yet-supported note
  in the selected language; default prints the enable-hint line.
- T16 B1+: known call chain appears in order; recursion depth capped at
  256 frames with truncation note; tail-called frame absent (documented).
- T17 B2/B3: names demangled incl. Bangla/Banglish identifiers; file:line
  correct for non-inlined frames; inlined frames marked; stripped binary
  degrades with the missing-debug-info note and `<unknown>` frames, no
  fabricated names; short mode hides runtime frames with the count line,
  `full` shows them.
- T18 Backtrace header/notes localised in all three languages (goldens).

### 11.5 Non-panic neighbours

- T19 OOM path (with allocator slice): distinct code/message, hook not
  invoked, SIGABRT. Until the allocator slice lands, this test is
  marked blocked, not faked.
- T20 Stack overflow (with threading slice): distinct message, SIGABRT,
  no normal-handler involvement. Blocked until that slice lands.

## 12. Acceptance criteria

This slice is **done** only when all of the following are demonstrably
true (each checkable by a named test or artifact, not by assertion):

- [ ] A1. Every panic source in §1.1 produces the §5.2 header with
      correct file:line:col, stable code, and payload — T1, T2 green.
- [ ] A2. Trilingual parity is mechanical: for every catalog code, the
      en/bn/banglish goldens differ only in localised text; codes,
      numbers, paths identical — T1 harness enforces it.
- [ ] A3. Language selection follows §5.1 exactly, including fallback
      and alias — T3 green.
- [ ] A4. Death is by SIGABRT in all panic paths, including double
      panic, concurrent panic, hook panic, FFI panic, closed stderr —
      T5, T8–T12 green.
- [ ] A5. No destructor/`atexit` runs on panic; stdout ordering and
      no-deadlock behaviour pinned — T6, T7 green.
- [ ] A6. Default handler allocates nothing: proven by a test that
      panics with allocation forced to fail (fault injection) and still
      prints the full header — new test to add with the allocator slice;
      until then A6 is **unmet**, however the code looks.
- [ ] A7. Hook semantics per §7 — T13, T14 green.
- [ ] A8. Backtrace phase claimed is the phase proven: B0 note honesty
      (T15) for the first release; B1–B4 only claimed when T16–T18 pass
      at that phase, including stripped-binary degradation.
- [ ] A9. Hostile-input handling (escapes, fake headers, truncation,
      newline in path) — T4 and path cases green.
- [ ] A10. Documentation states the §4.2 limitations (no unwind, no
      recover, no destructors, thread panic kills process) wherever
      panic is taught, in all three languages, same-to-same.

Explicitly **not** acceptance: line counts, module counts, "handler
written", or a demo screenshot. Only the tests above, run and green,
count. Until then this slice's honest status remains: **spec written,
implementation 0, acceptance 0/10.**

## 13. Open questions (need a ruling, not a guess)

- Q1. Backtrace default: off with hint (Rust-like, proposed) or on
  (Go-like, friendlier for beginners — a 10-year-old learner may benefit
  from seeing the chain without knowing an env var)? A middle option:
  on when stderr is a TTY, off when piped.
- Q2. Does a pure user `panic("msg")` carry code `PB-PANIC-001`
  (proposed) or no code?
- Q3. Precedence: programmatic language override vs `PIRBABA_LANG` env
  (proposed: API wins). And should there be a per-program default
  language declared in source, given trilingual source parity?
- Q4. Stdout flush policy on panic (§6.1 step 4): TTY/file only, or
  always attempt with a timeout?
- Q5. Bangla digits for line/column under `bn`, or ASCII digits
  everywhere (proposed, for tooling)? This affects goldens and editor
  integration; decide before freeze.
- Q6. Is abort-only acceptable for v2's first release, with unwind
  explicitly deferred (§4.3) — or is unwind a v2 gate? This is the
  largest scope fork in the document.
- Q7. Catalog wording review: Bangla/Banglish rows in §5.5 need native
  review; loanword policy (`panic`, `unwrap`, `overflow` untranslated)
  needs confirmation.

## 14. Summary

Panic in Pirbaba v2 is proposed as: **abort-only, always located,
trilingual with mechanical parity, allocation-free on the default path,
hookable but never vetoable, FFI-safe, and honest about backtraces**
(phased B0→B4, degrading loudly). It borrows Rust's location/hook/env
model, Go's "panic is for bugs" discipline, and C's abort determinism,
and it is weaker than Rust exactly where §4.2 says so. None of it is
implemented; §11–§12 define what proof would change that sentence.
