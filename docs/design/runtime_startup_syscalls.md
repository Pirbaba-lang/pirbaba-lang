# 51 — Runtime Startup, `_start`, argc/argv/env, Linux Syscalls, Exit (v2)

> **Status: SPEC / DESIGN ONLY — NOT IMPLEMENTED.**
> No runtime, no `_start`, no syscall wrapper, no compiler support, and no
> test in this document exists in the repository yet. Nothing here is a
> claim of working behaviour, speed, size, or safety. Every "must" below is
> a requirement on a future implementation; every number is a proposed
> acceptance threshold to be measured, not a measured result.
>
> Scope of this slice: process entry on Linux x86-64, argument/environment
> capture, the no-libc syscall boundary, and process exit. Allocator,
> threads, TLS, signals beyond §8.4, file I/O semantics, and the standard
> library are owned by other slices and are only referenced where startup
> or exit touches them.
>
> Charter constraints that bind this slice (see `CHARTER.md`): trilingual
> 1:1:1 (English = Bangla script = Banglish, no subset), fast as C,
> memory-safe as Rust, compile-time fast as Go, assembly-written bootstrap
> seed, accurate over volume.

---

## 1. Goals and non-goals

### 1.1 Goals

1. A Pirbaba program starts at its own assembly `_start`, with **no libc,
   no dynamic loader, and no C runtime** (`crt1.o`/`Scrt1.o`/`crti.o` are
   never linked).
2. `argc`/`argv`, `envp`, and the ELF auxiliary vector (`auxv`) are
   captured exactly once, validated, and exposed to user code only as
   safe, borrowed, bounds-checked views.
3. All operating-system interaction goes through a small, audited,
   typed syscall layer. Raw syscalls are `unsafe` and unreachable from
   safe user code.
4. Exit is deterministic: user `main` returns an exit code; runtime
   finalisation runs in a defined order; the process terminates via
   `exit_group(2)`. There is no path that "falls off" `_start`.
5. Startup cost is minimal and measurable: no lazy initialisation
   surprises, no environment scanning beyond what is specified, no
   allocation before `main` unless a named subsystem requires it.

### 1.2 Non-goals (v2 bootstrap)

- Dynamic linking, `DT_NEEDED`, PLT/GOT lazy binding, IFUNC resolvers.
- Static-PIE self-relocation (see open decision D1, §11).
- Non-Linux targets, non-x86-64 targets. The *design* must not bake
  x86-64 assumptions into the safe API, but only Linux x86-64 is
  specified and testable in v2.
- `atexit` compatibility, C `exit` semantics, flushing C stdio (there is
  no C stdio).
- Constructors/destructors from `.init_array` / `.fini_array` sections.
  If a future slice adds them, their order relative to §3 must be
  specified there; v2 runtime must not silently execute section contents
  it does not own.

---

## 2. Binary shape

| Property | v2 requirement |
|---|---|
| ELF type | `ET_EXEC`, statically linked (D1 may revisit as static-PIE) |
| Interpreter | **None** — no `PT_INTERP` segment |
| Dynamic deps | **None** — no `DT_NEEDED`; `readelf -d` shows no dynamic section requirement |
| Entry point | `_start`, assembly, owned by the runtime seed |
| libc symbols | **Zero** — no undefined symbols at all in the final binary |
| Minimum kernel | To be pinned by test (§10); design assumes ≥ 5.10, uses no syscall newer than `getrandom` (3.17) in the core set |

Consequences that must be documented for users, not hidden:

- No glibc NSS, no locale archive, no `iconv`, no DNS resolver from libc.
  Anything of that kind is either Pirbaba code or absent.
- A static binary cannot use glibc's `dlopen`-based features. Absent by
  design, not a bug.
- Kernel ABI is the compatibility surface. Syscall numbers and `auxv`
  tags are stable Linux ABI; struct layouts used by wrappers (e.g.
  `stat`, `timespec`) must be the kernel's, verified per-wrapper (§6.4).

---

## 3. `_start` and the initial stack

### 3.1 What the kernel guarantees (Linux x86-64, System V AMD64 ABI)

At entry to `_start`:

- `%rsp` points to `argc` and is 16-byte aligned. There is **no return
  address**; `_start` must never `ret`.
- `%rdx` holds the address of a dynamic-loader finaliser
  (`rtld_fini`) for dynamically linked programs. Pirbaba v2 is static,
  so this value is ignored — but it must be ignored *explicitly*, not
  mistaken for an argument.
- All other registers are zero or unspecified. The runtime must rely on
  none of them.
- Initial stack layout, low address to high:

```
%rsp ──► argc                      (8 bytes, signed long)
         argv[0]                   (pointer to NUL-terminated bytes)
         argv[1]
         ...
         argv[argc-1]
         NULL                      (argv terminator)
         envp[0]                   (pointer to "KEY=value" bytes)
         ...
         envp[n-1]
         NULL                      (envp terminator)
         auxv[0].a_type, auxv[0].a_val
         auxv[1].a_type, auxv[1].a_val
         ...
         AT_NULL (0), 0            (auxv terminator)
         ... padding / string bytes / AT_RANDOM bytes ...
```

- `argv`/`envp` strings are NUL-terminated **byte strings**. They are
  not guaranteed to be valid UTF-8, Bangla, or any encoding. Any design
  that types them as `String`/`str` unconditionally is wrong.
- `argc` is normally ≥ 1, but `execve` with an empty/`NULL` argv is
  possible from C callers; modern kernels (≥ 5.18) rewrite it to
  `argc = 1, argv[0] = ""`. The runtime must still not crash if it ever
  observes `argc == 0` (defence in depth, §3.3).

### 3.2 `_start` duties, in order

The assembly seed performs exactly these steps and nothing else:

1. **Terminate the frame chain:** `xor %rbp, %rbp` so backtraces and
   debuggers stop at `_start`.
2. **Preserve the stack pointer** in a callee-saved register (e.g.
   `%rbx`) before any call, since `%rsp` is about to be realigned.
3. **Realign `%rsp`** to the ABI requirement for calling compiled code
   (16-byte alignment immediately before a `call`, i.e. `%rsp % 16 == 8`
   at the callee's entry after the return address is pushed). Getting
   this wrong corrupts SSE-using callees intermittently — it is a named
   test case (§9, T-START-04), not an assumption.
4. **Call `__pirbaba_rt_init(stack_ptr)`** — the first Pirbaba-level
   runtime function. It receives the *original* stack pointer, parses
   §3.1, and fills the startup record (§4).
5. **Call user `main`** through the typed entry shim (§5).
6. **Call `__pirbaba_rt_fini(exit_code)`** (§8), which does not return.
7. If control ever reaches the instruction after the fini call, execute
   `ud2` (trap). Falling through into padding is a defect; trapping
   makes it loud.

`_start` itself contains no parsing logic, no syscalls, and no branches
on user data. All logic lives in testable runtime code; the assembly is
the smallest possible trusted shim, consistent with the charter's
assembly-seed rule.

### 3.3 Validation of the initial stack

`__pirbaba_rt_init` must treat the stack image as untrusted input (a
hand-crafted `execve`, a ptrace'd process, or a future kernel change
must not become memory unsafety):

- `argc < 0` or `argc` absurdly large (> 2^20, far above any
  `ARG_MAX`-bounded reality) → trap via the fatal path (§8.3) before
  dereferencing `argv`.
- The `argv` array is walked only up to `argc` entries; the slot at
  `argv[argc]` must be `NULL`. Mismatch → fatal path.
- `envp` is walked to its `NULL` terminator with a hard cap
  (2^20 entries). No terminator within the cap → fatal path.
- `auxv` is walked in `(type, value)` pairs to `AT_NULL` with a hard
  cap (1024 pairs). No terminator → fatal path.
- Individual `argv`/`envp` strings are **not** scanned at startup
  (that would make startup O(total bytes) for every program). Length is
  computed lazily, once, on first access, and cached; the scan is
  bounded by the kernel's per-string limit (`MAX_ARG_STRLEN`, 32 pages)
  plus margin, and exceeding it is a fatal runtime error, not a
  truncation.

The fatal path at this stage cannot assume buffered I/O, an allocator,
or even a valid stdout. It writes a fixed byte string to fd 2 with a
raw `write` syscall (best-effort, result ignored) and calls
`exit_group(127)`. It must not allocate, format, or localise — see
§7.3 for why the trilingual diagnostic rule has a deliberate, documented
exception at this layer.

### 3.4 Standard fds 0, 1, 2

A process may be started with stdin/stdout/stderr closed. If the
runtime later opens a file and receives fd 1, "print to stdout" would
silently write into that file — a classic security/correctness trap.

Requirement: during init, for each of fds 0, 1, 2, probe with
`fcntl(fd, F_GETFD)`. If it fails with `EBADF`, open `/dev/null`
(`openat(AT_FDCWD, "/dev/null", O_RDWR)`) so the slot is occupied by a
harmless device. This matches the hardening behaviour of several
production runtimes. If `/dev/null` cannot be opened, startup continues
(best-effort) but the fact is recorded in the startup record for
diagnostics. This is the **only** file the runtime opens implicitly.

### 3.5 Auxiliary vector use

The runtime reads, and only reads, these `auxv` entries in v2:

| Tag | Use |
|---|---|
| `AT_PAGESZ` | Page size for allocator/mmap alignment. Fall back to 4096 if absent. |
| `AT_RANDOM` | 16 kernel random bytes: stack-guard / hash-seed material (§3.6). Never logged, never exposed to user code. |
| `AT_HWCAP` / `AT_HWCAP2` | CPU feature hints; the authoritative source remains `CPUID` where a slice needs exactness. |
| `AT_SECURE` | If nonzero (setuid/setgid/file-caps), environment is treated as hostile: no env var may influence runtime behaviour (there are no `LD_*` vars to honour anyway — no loader). Recorded for library code. |
| `AT_EXECFN`, `AT_PLATFORM` | Diagnostic only; never used for logic. |
| `AT_SYSINFO_EHDR` | vDSO base. v2 core does **not** call vDSO functions (e.g. `clock_gettime` via vDSO); raw syscalls only, for auditability. A future optimisation slice may revisit with measurements. |

Unknown tags are skipped. Duplicate tags: first occurrence wins
(kernel emits each at most once; anything else is malformed input).

### 3.6 Stack guard and hash seed

If `AT_RANDOM` is present, its bytes seed (a) the stack canary value if
the compiler slice emits canary checks, and (b) the per-process hash
seed for hash-map DoS resistance. If absent (should not happen on
supported kernels), fall back to `getrandom(2)`; if that also fails,
the runtime must still start (availability) but must not pretend the
seed is strong — the degradation is recorded, and no security claim is
made. Seed material is zeroed from any temporary buffer after use.

---

## 4. The startup record

Init produces one immutable record, written once before `main`, read-only
thereafter (no locks needed; single-threaded at this point by
construction):

```
StartupInfo {
    argc:        i64 (validated, §3.3)
    argv:        *const *const u8   // kernel-owned, process lifetime
    envp:        *const *const u8   // kernel-owned, process lifetime
    env_count:   usize
    auxv:        *const AuxvPair
    page_size:   usize
    secure:      bool               // AT_SECURE != 0
    std_fds_ok:  [bool; 3]          // §3.4 outcome
}
```

Rules:

- `argv`/`envp` memory is **borrowed from the kernel** for the whole
  process lifetime. The runtime never frees it, never writes to it, and
  never hands out a mutable reference to it. (Mutating `argv` bytes to
  rewrite the process title, a C trick, is explicitly not supported in
  v2; if ever wanted, it needs its own spec because it breaks the
  borrow rules below.)
- The record itself lives in runtime-owned static storage (`.bss`).
  Kernel-zeroed `.bss` may be relied on for its initial state — that is
  part of the ELF loading contract — but init must not rely on `.bss`
  being zero *after* any earlier runtime code has run; init runs first.
- No heap allocation occurs before or during init in v2. If a future
  subsystem needs pre-`main` allocation, it must be added to this spec
  with its failure mode (allocation failure before `main` = §3.3 fatal
  path; there is no user code to report to yet).

---

## 5. User-facing entry: `main`, args, env

### 5.1 `main` signatures

The compiler slice owns syntax; this slice owns the contract. Exactly
these entry shapes are supported in v2 (names shown in English;
Bangla/Banglish equivalents are minted by the lexicon slice, §7 — this
document deliberately does not invent spellings):

| Shape | Meaning |
|---|---|
| `main()` | No args/env access; exit code 0 on normal return. |
| `main() -> ExitCode` | Explicit exit code. |
| `main(args: Args) -> ExitCode` | Argument access. |
| `main(args: Args, env: Env) -> ExitCode` | Argument + environment access. |

- `ExitCode` is a distinct type wrapping a `u8`-range value at the API
  level (see §8.1 for why wider ints are not accepted silently).
  Returning a plain integer where `ExitCode` is required is a type
  error, not an implicit conversion.
- A program with no `main`, or two `main`s, is a compile-time/link-time
  error with a trilingual diagnostic — never a runtime surprise.
- `main` is an ordinary function: it may be called recursively by user
  code only if the language slice permits it; the runtime calls it
  exactly once. Its parameters are values (views), not globals, so
  library code that needs args/env receives them explicitly — no hidden
  global `environ`-style access in safe code.

### 5.2 `Args`

- Iteration yields `argv[0]`, `argv[1]`, … in order. `argv[0]` is
  exposed (programs legitimately use it for multicall dispatch and
  usage messages) but a convenience accessor for "args after argv[0]"
  must exist, since that is the common case.
- Each item is a borrowed byte-string view (`&[u8]`-equivalent) with
  process lifetime. Converting to text is explicit and fallible:
  `as_str()` returns a result/error on invalid UTF-8; a lossy
  conversion, if offered, must be named as lossy. Silent replacement
  characters are forbidden.
- Length is computed lazily and cached per item (§3.3); iterating args
  a program never reads costs nothing.
- `Args` is copyable/cloneable as a view (it owns nothing); the
  underlying bytes are immutable, so aliasing is safe.

### 5.3 `Env`

- Lookup by key: keys are byte strings, compared bytewise, case
  sensitive (Linux semantics). `get(key)` returns an optional borrowed
  byte-string view; absence is a normal result, not an error.
- Entries are split at the **first** `=`. An entry with no `=` (possible
  via raw `execve`) is exposed during iteration as key-with-no-value
  and never matches a `get` for a value; it must not crash parsing.
  An entry `=value` (empty key) likewise round-trips through iteration.
- Duplicate keys: `get` returns the **first** match, matching
  `getenv` behaviour. Iteration exposes all entries in kernel order,
  duplicates included.
- No `setenv`/`unsetenv` in v2 safe API. Mutating the environment
  interacts with threads, `execve` of children, and the borrowed views
  above; it needs its own design. Programs that must pass a modified
  environment to a child construct it explicitly at the spawn call
  (process slice).
- Environment values may contain secrets. The runtime must never log,
  dump, or include env contents in panic/fatal messages.

### 5.4 What user code cannot do

- Obtain a raw pointer to `argv`/`envp`/`auxv` from safe code.
- Free, write to, or extend the lifetime claims of kernel strings
  beyond the process (they die with it; there is no "after exit").
- Read args/env before init or after fini — unrepresentable, since the
  views only exist as `main` parameters and values derived from them.

---

## 6. Syscall layer (no libc)

### 6.1 Raw layer

One assembly primitive family, `raw_syscall0..6`, implementing the
x86-64 Linux convention exactly:

- Number in `%rax`; arguments in `%rdi, %rsi, %rdx, %r10, %r8, %r9`
  (note: 4th argument is `%r10`, **not** `%rcx` as in the function-call
  ABI — the single most common hand-rolled-syscall bug, named test
  T-SYS-01).
- Instruction: `syscall`. It clobbers `%rcx` (return RIP) and `%r11`
  (saved RFLAGS); the wrapper's register constraints must declare both
  clobbered, plus memory where the syscall reads/writes user buffers.
- Return in `%rax`: values in `[-4095, -1]` are `-errno`; everything
  else is a genuine result (including negative-looking results outside
  that range, e.g. a valid pointer or `off_t`).
- The raw layer is `unsafe`, runtime-private, and not nameable from
  user code. Its contract: caller guarantees pointer/length validity
  exactly as the kernel requires; the kernel validates user pointers
  and returns `EFAULT` rather than crashing, but safe wrappers must
  never *rely* on `EFAULT` for memory safety of Pirbaba code itself.

### 6.2 Typed wrappers and errors

Every syscall the runtime or standard library uses gets a typed wrapper:

- Arguments are Pirbaba types (owned fd, borrowed slice, duration,
  flags enum/bitflags), never bare integers where a type can prevent a
  category error (e.g. passing a length where an fd belongs).
- Result is a `Result<T, Errno>`-equivalent. `Errno` is a closed enum
  for known codes plus an `Unknown(i32)`-equivalent catch-all — new
  kernel errnos must degrade gracefully, not become undefined behaviour.
- `EINTR` policy is per-wrapper and documented: blocking I/O wrappers
  used by the runtime retry on `EINTR` internally **only** where no
  user-visible state changed; wrappers whose retry could duplicate a
  side effect (e.g. a partially completed `write`) surface the partial
  progress instead (§6.3). No wrapper silently retries forever.
- Flags arguments are validated bitflags types; unknown bits are a
  compile-time impossibility in safe code, not a runtime check.

### 6.3 Partial progress

`read`/`write` wrappers return the actual byte count, including short
counts and 0 (EOF / nothing written). A `write_all` convenience loops
until done, error, or zero-progress (zero progress on a blocking fd is
reported as an error, never an infinite loop). This mirrors the
hard-won semantics of Rust's `std::io` and Go's `io.Writer` contract;
C's raw `write` returning short counts that callers ignore is the
failure mode being designed out.

### 6.4 Kernel struct layouts

Wrappers that exchange structs with the kernel (`stat`/`statx`,
`timespec`, `sigaction`, `rlimit`, …) must define the layout from
kernel headers for x86-64, with compile-time size/offset assertions in
the implementation, and a runtime sanity test against a known file
(§9). "It worked on my machine" is not verification of a struct layout.
Padding bytes passed *to* the kernel are zeroed (no uninitialised
memory disclosure to the kernel or, via `execve`, to children).

### 6.5 v2 core syscall whitelist

The runtime core (startup, exit, panic/fatal path, and the minimal
support the compiler's generated code needs) may use **only**:

| # | Syscall | Used for |
|---|---|---|
| 0 | `read` | stdin / fd reads via typed wrapper |
| 1 | `write` | stdout/stderr, fatal path |
| 3 | `close` | fd lifecycle |
| 9 | `mmap` | allocator arenas (allocator slice), guard pages |
| 10 | `mprotect` | guard/permission changes |
| 11 | `munmap` | arena release |
| 12 | `brk` | *Optional* main-arena growth — see D2, §11 |
| 13 | `rt_sigaction` | Only if §8.4 decision requires it |
| 14 | `rt_sigprocmask` | Only if §8.4 decision requires it |
| 39 | `getpid` | Diagnostics, abort path |
| 72 | `fcntl` | §3.4 fd probe, fd flags |
| 228 | `clock_gettime` | Monotonic time (raw syscall; no vDSO in v2, §3.5) |
| 231 | `exit_group` | Termination (§8) |
| 257 | `openat` | §3.4 `/dev/null`; all opens (never legacy `open`) |
| 262 | `newfstatat` | File metadata (never legacy `stat` family) |
| 318 | `getrandom` | Seed fallback (§3.6) |

Rules:

- Adding a syscall to the core set requires amending this table in the
  same change that adds the wrapper, with the reason. The standard
  library's wider set (sockets, `futex`, `clone3`, `io_uring`, …) is
  specified by its own slices, under the same typed-wrapper rules.
- Legacy variants (`open`, `stat`, `fork`, `select`, `poll` where a
  modern replacement exists) are not used. `exit` (60) is not used;
  `exit_group` (231) is correct even before threads exist, so the exit
  path never changes when threads arrive.
- `strace` of a trivial program (§9, T-SYS-05) must show only
  whitelisted syscalls before `main` runs. An unexpected syscall is a
  test failure, not a curiosity.

### 6.6 What "no libc" must not become

- No re-implementing libc badly under a Pirbaba name: wrappers expose
  kernel semantics honestly (e.g. `openat` flags are the kernel's),
  and higher-level policy lives in clearly named library code.
- No hidden global state in wrappers (no `errno` TLS variable, no
  cached `environ`). Errors are return values. This is what makes the
  layer thread-safe by construction when threads arrive.

---

## 7. Trilingual surface (1:1:1)

1. Every user-visible name introduced by this slice — entry-point
   concept, `Args`, `Env`, `ExitCode`, each `Errno` variant's display
   text, and every diagnostic mentioning startup/args/env/exit — must
   exist in English, Bangla script, and Banglish with identical
   semantics. A name that exists in only one or two languages is a
   charter violation and blocks the slice.
2. This document does not mint those spellings. The lexicon slice owns
   naming; until it ratifies them, implementations must use clearly
   marked placeholders and must not ship a subset as if it were final.
3. Deliberate exception: the §3.3 pre-`main` fatal path emits a fixed
   ASCII byte string. Rationale: at that point the process state is
   known-bad, and formatting/localisation machinery is exactly what
   cannot be trusted. The exception is narrow (fixed string + exit
   127), documented here, and any widening of it requires amending this
   section. All *reachable-in-normal-operation* diagnostics, including
   panic messages after init, are fully trilingual.
4. Exit codes, errno numbers, and syscall numbers are language-neutral
   integers and are identical across the three surfaces.

---

## 8. Exit, abort, panic

### 8.1 Normal exit

- `main` returns `ExitCode`. The runtime then, in order:
  1. Flushes Pirbaba buffered output streams (library slice defines
     buffering; this slice defines that flushing happens here, once,
     and that a flush error on stdout/stderr changes the exit code to
     a documented nonzero value if it was 0 — silently losing output
     while reporting success is forbidden).
  2. Runs registered finalisers in reverse registration order, if a
     future slice adds registration. v2 has none; the step exists in
     the sequence so adding them later does not reorder flushing.
  3. Calls `exit_group(code)`. This never returns; the instruction
     after it is `ud2`.
- The kernel reports only the low 8 bits of the exit status to a
  waiting parent (`WEXITSTATUS`). `ExitCode` therefore wraps a
  `u8`-range value at the API level so `exit(256)` silently becoming
  success (0) is unrepresentable in safe code. Code `0` = success;
  nonzero = failure; specific values are the program's contract with
  its caller. Runtime-reserved codes: **101** panic (§8.3), **127**
  pre-`main` fatal (§3.3). Programs should not use 101/127 for their
  own meanings; if they do, the collision is documented, not prevented.
- Returning from `main` and calling the library `exit(code)` function
  are equivalent, including flushing. A separate immediate-exit
  (`exit_now`-equivalent, no flushing, no finalisers) must exist for
  use after `fork`-like operations and in fatal paths, and must be
  named so the difference is unmissable in all three languages.

### 8.2 Destructors and unwinding at exit

- Values owned by `main`'s frame are destroyed by normal scope rules
  before `main` returns, per the language slice. The runtime does not
  run destructors for statics/globals at exit in v2 (no such
  destructors exist); if statics with destructors are ever added, their
  exit order and thread-safety need their own spec — C++'s static
  destruction order fiasco is the cautionary tale.
- Unwinding across `main`'s boundary is impossible: a panic that
  reaches the entry shim is caught there and converted to §8.3. There
  is no frame above `main` to unwind into, and `_start` has no unwind
  information by design.

### 8.3 Panic and fatal paths

- Panic (bounds check, explicit panic, arithmetic trap per language
  rules): write a trilingual diagnostic (message, location) to fd 2
  using unbuffered `write`, then `exit_group(101)`. Buffered stdout is
  **not** flushed on panic (it may be in an inconsistent state); this
  is documented behaviour, matching Rust's choice.
- The panic path must not allocate (the allocator may be the thing
  that panicked) and must not re-enter itself: a panic during panic
  handling goes straight to `exit_group(101)` with no further output.
- Pre-`main` fatal: §3.3 (fixed string, exit 127).
- Abort (user-requested, or unrecoverable runtime corruption): raise
  `SIGABRT` so the parent sees death-by-signal and a core dump is
  possible — via `tgkill(getpid(), gettid(), SIGABRT)` once the thread
  slice provides `gettid`, or `kill(getpid(), SIGABRT)` in the
  single-threaded v2 — after resetting the `SIGABRT` disposition to
  default if the runtime ever changed it. If the signal is somehow
  blocked/ignored, fall back to `exit_group(134)` (128 + 6, the shell
  convention) rather than returning. Abort never flushes.

### 8.4 Signals at startup

- The runtime installs **no** signal handlers during init in v2, and
  does not alter the inherited signal mask or dispositions, with one
  open decision:
- **D3 (§11): `SIGPIPE`.** C leaves the default (process killed when
  writing to a broken pipe); Rust's std ignores it (writes return
  `EPIPE` errors); Go has its own nuanced rules. Pirbaba must choose
  deliberately, document it in all three languages, and test it —
  "whatever the kernel default is" is only acceptable if chosen on
  purpose. This spec takes no position; the decision blocks the I/O
  slice, not this one.

---

## 9. Test plan

All tests are **to be written**; none exist. Each test names the
requirement it guards. "Run the binary and check exit status/output"
tests are black-box; stack-parser tests feed synthetic stack images to
`__pirbaba_rt_init` in-process.

### 9.1 Startup / stack parsing

| ID | Test | Guards |
|---|---|---|
| T-START-01 | Program exits 0, prints nothing, given no args/env. | §3.2, §8.1 |
| T-START-02 | Echo `argc` and each `argv[i]`; run with 0 (via C `execve` helper), 1, 2, and 1000 args, including empty-string and space-containing args. | §3.1, §5.2 |
| T-START-03 | Non-UTF-8 bytes in argv and env (via `execve` helper): byte view round-trips exactly; `as_str()` errors; no crash, no replacement chars. | §5.2, §5.3 |
| T-START-04 | `main` calls a function requiring 16-byte stack alignment (aligned SSE store) as its first action; also under deep call chain. | §3.2 step 3 |
| T-START-05 | Synthetic stack images: `argc = -1`, `argc = 2^30`, missing argv NULL, missing envp NULL, missing `AT_NULL`, over-cap envp. Each must take the §3.3 fatal path (exit 127), never segfault. | §3.3 |
| T-START-06 | Empty environment; env with duplicates (first wins for `get`, all visible in iteration); entry without `=`; entry `=value`; value containing `=`. | §5.3 |
| T-START-07 | Start with fd 0, 1, or 2 closed (each, and all three): program opening a file does not receive a std fd number; writes to stdout go to `/dev/null`, not into the opened file. | §3.4 |
| T-START-08 | `AT_SECURE` path: run via a setuid test binary (CI permitting) or synthetic auxv; env does not influence runtime; `secure` flag observable in test harness. | §3.5 |
| T-START-09 | Backtrace/`gdb` at a breakpoint in `main` terminates at `_start` (no garbage frames). | §3.2 step 1 |

### 9.2 Syscalls

| ID | Test | Guards |
|---|---|---|
| T-SYS-01 | Wrapper with ≥ 4 arguments (e.g. `openat` + `newfstatat` flags path, or a 6-arg `mmap`) verifies `%r10` 4th-argument convention. | §6.1 |
| T-SYS-02 | Error mapping: open nonexistent file → `ENOENT` variant; write to read-only fd → `EBADF`; unknown errno (synthetic) → catch-all variant, no UB. | §6.2 |
| T-SYS-03 | Short writes: `write_all` to a pipe with a slow/small reader delivers all bytes; `write` wrapper reports short count honestly. | §6.3 |
| T-SYS-04 | `EINTR`: blocking read interrupted by a signal with a handler; documented per-wrapper behaviour observed. | §6.2 |
| T-SYS-05 | `strace -f -e trace=%syscall` on trivial program: only §6.5 whitelisted syscalls, none before `main` beyond init's documented set. | §6.5 |
| T-SYS-06 | `readelf -l -d`, `nm`, `ldd`: no `PT_INTERP`, no `DT_NEEDED`, no undefined symbols, `ldd` reports not dynamic. | §2 |
| T-SYS-07 | Struct layout: `newfstatat` on a known file matches `stat(1)` size/mode/inode; compile-time offset assertions present. | §6.4 |

### 9.3 Exit / panic / abort

| ID | Test | Guards |
|---|---|---|
| T-EXIT-01 | Exit codes 0, 1, 42, 255 observed exactly by parent; `ExitCode` API rejects 256 at compile time (compile-fail test). | §8.1 |
| T-EXIT-02 | Buffered stdout flushed on normal return and on library `exit`; not flushed on panic or immediate-exit. | §8.1, §8.3 |
| T-EXIT-03 | Flush failure (stdout = full pipe with no reader / `/dev/full`): exit code becomes documented nonzero. | §8.1 step 1 |
| T-EXIT-04 | Panic in `main`: trilingual diagnostic on stderr, exit 101, no stdout flush, no hang. Panic during panic handling: exit 101, no loop. | §8.3 |
| T-EXIT-05 | Abort: parent observes termination by `SIGABRT` (`WIFSIGNALED`), not exit 134, in the normal case. | §8.3 |
| T-EXIT-06 | `SIGPIPE` behaviour matches the D3 decision once made; test is written against the decision, not before it. | §8.4 |
| T-EXIT-07 | No `main` / duplicate `main`: compile-time error, trilingual, no binary produced. | §5.1 |

---

## 10. Acceptance criteria, including C / Rust / Go comparison

### 10.1 Functional acceptance (all must pass)

- [ ] Every test in §9 implemented and green in CI on Linux x86-64.
- [ ] §2 binary-shape checks (T-SYS-06) automated in CI, not manual.
- [ ] Whitelist (§6.5) enforced by T-SYS-05 in CI.
- [ ] Trilingual surface (§7) complete for every name/diagnostic this
      slice introduces — checked against the lexicon, all three
      languages, no placeholders remaining.
- [ ] Open decisions D1–D3 (§11) resolved and recorded in this document
      before the implementation is called done.

### 10.2 Comparative measurement protocol

Charter claims ("fast as C", "compile fast as Go") are only ever made
from numbers produced by this protocol. Until it has run, the honest
statement is **"unmeasured"**.

Workloads (identical observable behaviour in all four languages):

- **W1 exit-only:** `main` returns 0 immediately.
- **W2 argv/env scan:** iterate all args and env entries, sum lengths,
  exit with `sum % 251` (forces the work to happen; parent verifies).
- **W3 hello:** write `hello\n` to stdout (buffered where the language
  buffers by default), exit 0.

Baselines, same machine, same session:

- **C:** `gcc -O2`, both dynamically linked glibc and `-static`
  (the static one is the fair comparison for a no-libc binary; the
  dynamic one is what C users actually ship — report both).
- **Rust:** `rustc -O` (or cargo `--release`) with std; optionally
  `#![no_std]` as a secondary reference, labelled as such.
- **Go:** `go build` with default flags; `CGO_ENABLED=0` (Go's static
  mode) as the primary baseline.

Metrics per workload: wall time per exec (median and p95 over ≥ 1000
runs after warmup, CPU pinned, `hyperfine` or equivalent), binary size
on disk (stripped and unstripped), peak RSS (`/usr/bin/time -v` or
`wait4` rusage), syscall count and distinct syscalls (`strace -c`),
and — for the charter's compile-time claim — clean-build compile time
of the workload source.

Reporting rules:

- Raw numbers first, ratios second, geomean across workloads last.
  A single workload never supports a general claim.
- Exec/fork overhead of the harness is measured with `/bin/true` and
  stated alongside; startup differences smaller than harness noise are
  reported as "indistinguishable", not as wins.
- Machine, kernel, compiler versions, and flags are recorded with the
  numbers. Numbers without provenance are not reported at all.

### 10.3 Proposed thresholds (to ratify, not results)

| Metric | Proposed bar |
|---|---|
| W1/W3 startup wall time | ≤ 1.10× C-static; ≤ Rust-std; expected ≪ Go (Go runtime init is comparatively heavy — verify, don't assume) |
| Binary size (stripped, W1) | ≤ C-static; ≤ Rust-std; expected ≪ Go |
| Peak RSS (W1) | ≤ C-static + 64 KiB |
| Syscalls before `main` (W1) | ≤ 6, all whitelisted (§6.5) |
| Compile time (W1–W3 sources) | ≤ Go's, per charter; report C/Rust for context |

Missing a bar is a finding to report and act on, not a reason to move
the bar quietly. Bars may be revised only with the measured numbers and
the reason recorded next to them.

---

## 11. Open decisions

| ID | Decision | Options / notes | Blocks |
|---|---|---|---|
| D1 | `ET_EXEC` vs static-PIE (`ET_DYN`, self-relocating) | Static-PIE gains ASLR for the executable image; costs self-relocation code in `_start` (RELA processing before any global is touched) and complicates the trusted shim. v2 spec assumes `ET_EXEC`; switching amends §2, §3.2. | Linker slice |
| D2 | `brk` vs mmap-only allocator arena | mmap-only is simpler and uniform; `brk` can be cheaper for the main arena but interacts with ASLR layout and other mappings. Owned by allocator slice; §6.5 lists `brk` as optional pending this. | Allocator slice |
| D3 | `SIGPIPE` disposition | Default-terminate (C) vs ignore/`EPIPE` (Rust) vs Go-style rules. §8.4. | I/O slice |
| D4 | Reserved exit codes 101/127 | Confirm values; check no clash with lexicon/library conventions. §8.1. | Library slice |
| D5 | Minimum kernel version | Design assumes ≥ 5.10; pin by CI matrix and state in user docs. §2. | Release |

---

## 12. Implementation sketch (future work, not present)

For the implementer, in dependency order. Each step lands with its §9
tests; no step is "done" on the basis of this document.

1. Assembly `_start` (§3.2) + `raw_syscall0..6` (§6.1) in the seed.
2. `__pirbaba_rt_init`: stack parse + validation (§3.3), fd hardening
   (§3.4), auxv capture (§3.5), startup record (§4).
3. Typed wrappers for the §6.5 whitelist with `Errno` (§6.2).
4. Entry shim: `main` shapes (§5.1), `Args`/`Env` views (§5.2–5.3).
5. Exit/fini/panic/abort paths (§8).
6. CI wiring: §9 tests, T-SYS-05/06 gates, §10.2 measurement job
   (manual/nightly is acceptable; per-commit benchmarking is noise).
7. Trilingual names/diagnostics from the lexicon (§7) replacing every
   placeholder; acceptance checklist (§10.1) signed off with numbers.

---

## 13. Honesty box

- Implemented today: **nothing in this document.**
- Measured today: **nothing.** All performance/size statements are
  protocol and proposed thresholds (§10), not results.
- The kernel/ABI facts in §3.1 and §6.1 are stable, documented Linux
  x86-64 ABI; they are the only claims in this document that do not
  require Pirbaba code to exist. Everything else is design intent
  awaiting implementation and test.
