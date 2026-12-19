# 54 — Runtime I/O, Filesystem, Network (v2)

Status: **SPEC / DESIGN ONLY — UNIMPLEMENTED.**
Nothing in this document exists in the bootstrap yet: no `io`/`fs`/`net`
module, no `File`/`TcpStream` type, no error type, no syscall wrapper, no
test named below has been run. Every API sketch is a proposal to be
implemented and then measured. No performance, safety, or compile-time
claim is made here; §11 defines how such claims may later be earned.

Scope of this slice: the *minimal blocking* runtime surface for byte
streams, regular files/directories, standard streams, and TCP, on
Linux x86-64 (the bootstrap target). Everything else is explicitly
deferred (§10), not silently absent.

Charter constraints applied throughout:

1. Trilingual 1:1:1 — every public name and diagnostic exists in
   English, Bangla script, and Banglish, with identical semantics (§3).
   No English-only subset.
2. Fast as C — zero-allocation hot paths, no extra syscall per operation
   versus the raw-syscall C baseline; proven by measurement, not asserted (§11).
3. Memory-safe as Rust — ownership/borrow, no null, bounds-checked,
   `unsafe` explicit and the only way to touch a raw fd (§4, §8).
4. Compile fast as Go — this surface must not require whole-program
   analysis or heavy generic instantiation to use (§11.3).
5. Assembly-written bootstrap seed — the implementation is a thin,
   auditable syscall layer; policy lives above it in Pirbaba code once
   self-hosting allows, never hidden inside the seed.

---

## 1. Design principles

- **Blocking only.** No async, no reactor, no threads in v2. A call
  blocks until it completes, fails, or (for reads) returns short.
  Concurrency is a later slice; nothing here may preclude it (handles
  are movable values, no global mutable state except stdio buffers and
  the SIGPIPE disposition, §7).
- **Bytes, not text.** The core surface moves `[u8]`. Text helpers
  (`read_line`, UTF-8 validation) are layered, fallible, and never
  lossy-convert silently.
- **Errors are values.** Every fallible operation returns
  `Result<T, IoError>`. I/O failure never panics, never aborts, never
  returns a sentinel (`-1`, null, empty) that a caller can forget to check.
- **Partial progress is normal.** Short reads/writes are not errors
  (§6). Looping helpers (`write_all`, `read_exact`) are explicit opt-ins.
- **One fd, one owner.** A handle owns its file descriptor; dropping it
  closes it exactly once. Borrowing a handle never transfers ownership.
- **No hidden allocation.** `read`/`write`/`accept`/`seek` allocate
  nothing. Allocation happens only where the signature says so
  (`read_to_end`, `read_line`, directory listing, error messages).
- **No hidden syscalls.** One logical operation = one syscall, except
  documented loops (`write_all`, `read_exact`, EINTR retry, §6.3) and
  buffered stdio flush. This is testable with `strace -c` (§11.1).

## 2. Minimal surface

Names below are English canonical; §3 gives the Bangla/Banglish aliases
that must resolve to the *same* items.

### 2.1 `io` — streams and stdio

```text
trait Read   { fn read(&mut self, buf: &mut [u8]) -> Result<usize, IoError> }
trait Write  { fn write(&mut self, buf: &[u8]) -> Result<usize, IoError>
               fn flush(&mut self) -> Result<(), IoError> }
trait Seek   { fn seek(&mut self, pos: SeekFrom) -> Result<u64, IoError> }
enum  SeekFrom { Start(u64), End(i64), Current(i64) }

// Provided methods (default impls, no extra syscalls beyond the loop):
Read::read_exact(&mut self, buf: &mut [u8]) -> Result<(), IoError>
Read::read_to_end(&mut self, out: &mut Vec<u8>, limit: u64) -> Result<usize, IoError>
Write::write_all(&mut self, buf: &[u8]) -> Result<(), IoError>

fn stdin()  -> Stdin     // implements Read
fn stdout() -> Stdout    // implements Write, buffered (§7.2)
fn stderr() -> Stderr    // implements Write, unbuffered
fn print(s: &str)   -> Result<(), IoError>   // to stdout buffer
fn eprint(s: &str)  -> Result<(), IoError>   // to stderr, immediate
fn is_terminal(fd_handle) -> bool            // ioctl TCGETS probe
```

- `read_to_end` takes an explicit `limit`: exceeding it is
  `ErrorKind::TooLarge`, not unbounded memory growth. (Rust's unbounded
  default is a known footgun; Pirbaba does not copy it.)
- `print`/`eprint` return `Result`. There is no panicking print macro
  in v2; ignoring the result must be a visible `let _ =` / discard,
  and the compiler warns on an unused `Result` (§8).
- Vectored I/O (`readv`/`writev`), `copy`/`sendfile`/`splice`,
  `BufReader`/`BufWriter` as public generics: deferred (§10). Stdio
  buffering (§7.2) is internal and fixed-size.

### 2.2 `fs` — files and directories

```text
struct File            // owns fd; implements Read + Write + Seek
struct OpenOptions { read, write, append, create, create_new, truncate: bool }
impl OpenOptions { fn open(&self, path: &str) -> Result<File, IoError> }
impl File {
    fn open(path: &str) -> Result<File, IoError>          // read-only
    fn create(path: &str) -> Result<File, IoError>        // write, create+truncate
    fn metadata(&self) -> Result<Metadata, IoError>       // fstat
    fn set_len(&self, len: u64) -> Result<(), IoError>    // ftruncate
    fn sync_all(&self) -> Result<(), IoError>             // fsync
    fn sync_data(&self) -> Result<(), IoError>            // fdatasync
    fn try_clone(&self) -> Result<File, IoError>          // F_DUPFD_CLOEXEC
    fn close(self) -> Result<(), IoError>                 // consuming; §4
}
struct Metadata { len: u64, is_file: bool, is_dir: bool, is_symlink: bool,
                  modified_unix_ns: i64 /* may be unavailable -> None, not 0 */ }

fn metadata(path: &str) -> Result<Metadata, IoError>          // stat (follows links)
fn symlink_metadata(path: &str) -> Result<Metadata, IoError>  // lstat
fn remove_file(path: &str) -> Result<(), IoError>             // unlink
fn remove_dir(path: &str) -> Result<(), IoError>              // rmdir (empty only)
fn create_dir(path: &str) -> Result<(), IoError>              // mkdir, mode 0o777 & umask
fn create_dir_all(path: &str) -> Result<(), IoError>          // mkdir -p semantics
fn rename(from: &str, to: &str) -> Result<(), IoError>        // renameat2, no flags
fn read_dir(path: &str) -> Result<Vec<DirEntry>, IoError>     // getdents64, eager
struct DirEntry { name: String, is_dir: bool, is_file: bool, is_symlink: bool }
fn read(path: &str, limit: u64) -> Result<Vec<u8>, IoError>   // whole file, capped
fn write(path: &str, data: &[u8]) -> Result<(), IoError>      // create+truncate+write_all
```

Rules:

- **Paths are `&str` (UTF-8) in v2.** A path containing an interior NUL
  is rejected with `ErrorKind::InvalidInput` *before* any syscall.
  Non-UTF-8 filenames on disk are a documented limitation: `read_dir`
  returns `ErrorKind::InvalidData` naming the offending entry rather
  than lossy-converting it. An `OsStr`/byte-path type is deferred (§10)
  and must be added before claiming filesystem completeness — C, Rust,
  and Go all handle arbitrary byte paths; v2 Pirbaba does not, and says so.
- **Creation mode** is `0o666` for files, `0o777` for directories,
  always masked by the process umask. No API to set explicit mode,
  ownership, timestamps, xattrs, or ACLs in v2 (§10).
- `create_new` is `O_CREAT|O_EXCL`: it fails with `AlreadyExists`
  instead of truncating. This is the only race-free create; docs must
  steer users to it over `metadata()`-then-`create()` checks.
- `append` is `O_APPEND`: each `write` atomically seeks to end first.
  `seek` on an append handle moves the read position only; this must
  be documented on the type, as in Rust/C.
- `rename` across filesystems fails with `CrossDevice` (`EXDEV`);
  there is no copy-and-delete fallback hidden inside it.
- `read_dir` is eager (`Vec`) in v2 to keep iterator/lifetime design
  out of the bootstrap; `.` and `..` are never yielded. The allocation
  is visible in the signature.
- Every fd is opened `O_CLOEXEC`. No handle leaks into a child process
  by default; deliberate inheritance requires the unsafe raw-fd path (§8).

### 2.3 `net` — TCP only

```text
struct TcpListener   // owns fd
struct TcpStream     // owns fd; implements Read + Write
struct SocketAddr    // parsed IP literal + port; no DNS in v2
impl TcpListener {
    fn bind(addr: SocketAddr) -> Result<TcpListener, IoError>
    fn accept(&self) -> Result<(TcpStream, SocketAddr), IoError>  // accept4, CLOEXEC
    fn local_addr(&self) -> Result<SocketAddr, IoError>
}
impl TcpStream {
    fn connect(addr: SocketAddr) -> Result<TcpStream, IoError>
    fn peer_addr(&self) -> Result<SocketAddr, IoError>
    fn local_addr(&self) -> Result<SocketAddr, IoError>
    fn shutdown(&self, how: Shutdown) -> Result<(), IoError>  // Read|Write|Both
    fn set_nodelay(&self, on: bool) -> Result<(), IoError>    // TCP_NODELAY
    fn set_read_timeout(&self, dur: Option<Duration>) -> Result<(), IoError>
    fn set_write_timeout(&self, dur: Option<Duration>) -> Result<(), IoError>
    fn try_clone(&self) -> Result<TcpStream, IoError>
    fn close(self) -> Result<(), IoError>
}
fn parse_socket_addr(s: &str) -> Result<SocketAddr, IoError>  // "127.0.0.1:8080", "[::1]:8080"
```

Rules:

- **IP literals only (IPv4 and IPv6). No DNS resolution in v2.**
  `connect("example.com:80")` is `InvalidInput`, by design and
  documented — a resolver is a subsystem (caching, `/etc/resolv.conf`,
  NSS, timeouts), not a wrapper, and faking one over libc would break
  the assembly-seed/no-hidden-dependency rule. Deferred (§10); until
  then Pirbaba is *behind* C/Rust/Go here and must not claim otherwise.
- `bind` sets `SO_REUSEADDR` (documented, so restart-after-crash works)
  and a fixed listen backlog (128; not tunable in v2). It never sets
  `SO_REUSEPORT`.
- Timeouts map to `SO_RCVTIMEO`/`SO_SNDTIMEO`; expiry surfaces as
  `ErrorKind::TimedOut`. `None` clears the timeout (block forever,
  the default). Zero duration is `InvalidInput`, not "poll once" —
  non-blocking mode itself is deferred (§10).
- `shutdown(Write)` sends FIN after queued data; the peer reads EOF
  (`read` → `Ok(0)`) while this side may still read. Half-close is
  part of the minimal surface because request/response protocols need it.
- UDP, Unix-domain sockets, TLS, raw sockets: deferred (§10).

### 2.4 Syscall mapping (Linux x86-64 bootstrap)

| Operation | Syscall(s) | Notes |
|---|---|---|
| open | `openat(AT_FDCWD, …, O_CLOEXEC)` | flags from `OpenOptions` only |
| read / write | `read` / `write` | also used for sockets; no `send`/`recv` flags in v2 |
| close | `close` | exactly once per owned fd (§4) |
| seek | `lseek` | result checked against `u64` range |
| metadata | `fstat` / `stat` / `lstat` | via `newfstatat` where applicable |
| sync | `fsync` / `fdatasync` | |
| dir list | `openat` + `getdents64` + `close` | fd closed on every path, incl. error |
| mkdir/rmdir/unlink/rename | `mkdir` / `rmdir` / `unlink` / `renameat2` | |
| socket/bind/listen | `socket(SOCK_CLOEXEC)` / `bind` / `listen` | |
| accept | `accept4(SOCK_CLOEXEC)` | |
| connect | `connect` | EINTR special case, §6.3 |
| shutdown/options | `shutdown` / `setsockopt` / `getsockopt` | |
| SIGPIPE | `rt_sigaction(SIGPIPE, SIG_IGN)` | once, at startup (§7.1) |
| is_terminal | `ioctl(TCGETS)` | failure ⇒ `false`, not an error |

The seed exposes these as raw wrappers returning `-errno` in the
kernel convention; the Pirbaba layer converts to `IoError` (§5) exactly
once. No libc is linked for I/O: `errno` thread-local, stdio `FILE*`,
and libc buffering are all bypassed, so behaviour cannot drift with
the host libc version.

## 3. Trilingual naming (1:1:1, no subset)

Every module, type, function, enum variant, and diagnostic string in
this slice exists in all three forms, resolving to one implementation.
The table below is normative for the names it lists; any name added
later must be added in all three columns in the same change, or the
change does not land. Bangla renderings are proposals for user review
of wording — but *existence* of all three is not optional.

| English | Bangla (বাংলা) | Banglish |
|---|---|---|
| `io` | `প্রবেশ_নির্গম` | `probessh_nirgom` |
| `fs` | `নথি_ব্যবস্থা` | `nothi_bebostha` |
| `net` | `জাল` | `jaal` |
| `File` | `নথি` | `Nothi` |
| `read` | `পড়ো` | `poro` |
| `write` | `লেখো` | `lekho` |
| `flush` | `ঝরাও` | `jhorao` |
| `seek` | `খোঁজো_অবস্থান` | `khojo_obosthan` |
| `close` | `বন্ধ_করো` | `bondho_koro` |
| `stdin` / `stdout` / `stderr` | `মান_প্রবেশ` / `মান_নির্গম` / `মান_ভুল` | `man_probessh` / `man_nirgom` / `man_bhul` |
| `TcpListener` | `টিসিপি_শ্রোতা` | `TcpShrota` |
| `TcpStream` | `টিসিপি_ধারা` | `TcpDhara` |
| `bind` / `accept` / `connect` | `বাঁধো` / `গ্রহণ_করো` / `সংযোগ_করো` | `bandho` / `grohon_koro` / `songjog_koro` |
| `IoError` | `প্রবেশ_নির্গম_ভুল` | `ProbesshNirgomBhul` |
| `ErrorKind` variants | one Bangla name per variant (§5) | one Banglish name per variant (§5) |

Diagnostics: an `IoError` renders in the language of the source file
that *handles* it (falling back to English only if the program set no
language), e.g. `NotFound` → "file not found" / "নথি পাওয়া যায়নি" /
"nothi pawa jayni". The raw `errno` number is always included in the
rendering so a report is unambiguous across languages.

## 4. Ownership and handle lifecycle

- `File`, `TcpStream`, `TcpListener` are **move-only** (not copyable,
  not implicitly duplicable). `try_clone` is the explicit, fallible,
  syscall-visible way to get a second handle to the same open file
  description (shared file offset, as with `dup`).
- `read`/`write`/`accept` take `&mut self` / `&self` as in §2:
  `accept(&self)` because the listener is not consumed or mutated
  logically; `read`/`write` take `&mut self` so two borrowers cannot
  interleave on one handle without an explicit `try_clone`. (This is
  stricter than Rust's `&File` I/O; it is deliberate for the bootstrap
  and may be relaxed only with a recorded decision.)
- **Drop closes.** Dropping a handle closes its fd exactly once and
  ignores the result (there is no caller left to report to). Code that
  must know — e.g. flushing a file before declaring success — calls
  the consuming `close(self) -> Result`, after which the handle no
  longer exists; use-after-close is a compile error, not a runtime
  `EBADF`. Double-close is unrepresentable in safe code.
- There is no null/empty handle state. A handle value always holds a
  valid owned fd. "Maybe a file" is `Option<File>`, checked by the type.
- Error paths do not leak: if `open` succeeds but a subsequent setup
  step fails (e.g. `setsockopt` in `bind`), the fd is closed before
  the error returns. This is tested by fd-count assertions (§9).

## 5. Error types

```text
struct IoError {
    kind: ErrorKind,
    raw_errno: Option<i32>,   // None for errors detected before any syscall
    op: &'static str,         // "open", "read", "connect", … (trilingual render)
}
enum ErrorKind {
    NotFound,          // ENOENT
    PermissionDenied,  // EACCES, EPERM
    AlreadyExists,     // EEXIST
    InvalidInput,      // EINVAL, interior-NUL path, bad address, zero timeout
    InvalidData,       // non-UTF-8 dir entry, invalid UTF-8 in text helpers
    BrokenPipe,        // EPIPE (§7.1)
    ConnectionRefused, // ECONNREFUSED
    ConnectionReset,   // ECONNRESET
    ConnectionAborted, // ECONNABORTED
    NotConnected,      // ENOTCONN
    AddrInUse,         // EADDRINUSE
    AddrNotAvailable,  // EADDRNOTAVAIL
    TimedOut,          // ETIMEDOUT, EAGAIN/EWOULDBLOCK from SO_*TIMEO expiry
    Interrupted,       // EINTR — only where §6.3 cannot retry transparently
    UnexpectedEof,     // read_exact hit EOF early (no errno)
    WriteZero,         // write_all got Ok(0) on a non-empty buffer (no errno)
    TooLarge,          // read_to_end/read limit exceeded (no errno)
    CrossDevice,       // EXDEV
    DirectoryNotEmpty, // ENOTEMPTY
    IsADirectory,      // EISDIR
    NotADirectory,     // ENOTDIR
    StorageFull,       // ENOSPC
    ReadOnlyFilesystem,// EROFS
    Unsupported,       // ENOSYS, EOPNOTSUPP
    Other,             // anything else; raw_errno preserves the truth
}
```

Rules:

- **The raw errno is never discarded.** `kind` is for matching;
  `raw_errno` is for truth. An unmapped errno is `Other` + its number,
  never a guessed kind. The mapping table is exhaustive-tested (§9).
- `IoError` is a plain value: no allocation, no boxed trait object,
  copyable. Constructing or matching an error on the hot path is free.
- Matching on `kind` must be exhaustive-or-`_` in user code; adding a
  variant later is a breaking change and is versioned as such.
- Errors detected without a syscall (NUL path, bad address literal,
  `UnexpectedEof`, `WriteZero`, `TooLarge`) have `raw_errno: None` —
  the type never fabricates an errno.
- No error is ever reported by panic, abort, process exit, or a
  printed message from inside the runtime. The caller decides.

## 6. Partial reads and writes

### 6.1 Reads

- `read(buf)` returns `Ok(n)` with `0 <= n <= buf.len()`. `n < buf.len()`
  is normal (pipe, socket, terminal, signal boundary, file near EOF)
  and is **not** an error and **not** EOF.
- `Ok(0)` means exactly one thing: end of stream — regular-file EOF,
  pipe with all write ends closed, TCP peer sent FIN, terminal EOF
  (Ctrl-D). It is returned repeatedly on further reads, never as an error.
- `read` with an empty buffer returns `Ok(0)` immediately, without a
  syscall, and does **not** signal EOF. Callers must not infer EOF
  from it; this is documented on the method (Rust/Go have the same trap).
- `read_exact(buf)` loops until `buf` is full; EOF before that is
  `Err(UnexpectedEof)` and the bytes already read remain in `buf`
  (count unspecified — callers needing the count use `read` directly).
- The buffer is `&mut [u8]` and fully initialized by the caller.
  Uninitialized-memory read APIs (`ReadBuf` style) are deferred (§10):
  the bootstrap does not expose a way to observe uninitialized bytes.

### 6.2 Writes

- `write(buf)` returns `Ok(n)`, `0 <= n <= buf.len()`. Short writes
  are normal (full pipe, socket buffer, `RLIMIT_FSIZE`, disk pressure)
  and are not errors. Assuming `n == buf.len()` is a caller bug the
  docs call out explicitly; `#[must_use]`-style warning on the
  `Result<usize>` makes discarding `n` visible.
- `write_all(buf)` loops on short writes. `Ok(0)` from `write` on a
  non-empty buffer becomes `Err(WriteZero)` — it must never spin.
- `write` with an empty buffer returns `Ok(0)`, no syscall.
- A write that fails after partial progress (e.g. `ENOSPC` mid-loop in
  `write_all`) returns the error; bytes already written stay written.
  There is no rollback and the API does not pretend otherwise.
- Append-mode and `O_APPEND` atomicity, and the lack of any atomicity
  guarantee for writes larger than `PIPE_BUF` to pipes, are documented
  on `write`, matching POSIX rather than promising more.

### 6.3 Interrupted syscalls (EINTR)

- `read`, `write`, `accept`, `close`-adjacent waits, and `fsync` retry
  transparently on `EINTR`: the caller never sees `Interrupted` from
  them, and no bytes are lost or duplicated by the retry.
- `connect` is the exception: on Linux an interrupted `connect` may
  still be completing in the background, and blindly retrying yields
  `EALREADY`. v2 returns `Err(Interrupted)` from `connect` and
  documents that the socket state is then unspecified — the handle is
  consumed/dropped rather than handed back in a maybe-connected state.
  (Go/Rust handle this with a poll loop; that requires non-blocking
  machinery deferred in §10, so v2 is honest about the gap.)
- Signal handlers are otherwise out of scope (§10); the only signal
  the runtime itself touches is SIGPIPE (§7.1).

## 7. SIGPIPE and stdio

### 7.1 SIGPIPE: ignored, `EPIPE` is an error

- At program startup, before user `main` runs, the runtime sets
  `SIGPIPE` to `SIG_IGN` via `rt_sigaction`. A write to a closed pipe
  or socket therefore returns `Err(BrokenPipe)` instead of killing the
  process. This matches Rust's default and is the only behaviour
  compatible with "errors are values" (§1): a library write must not
  be able to terminate the program behind the caller's back.
- Consequence, documented prominently: `pirbaba-prog | head -1` does
  **not** die silently with signal 13. If the program ignores the
  `BrokenPipe` error and keeps writing, it keeps failing; if it
  propagates the error and exits non-zero, that is its visible choice.
  The recommended pattern (exit 0 quietly on `BrokenPipe` from stdout,
  as Unix filters do) is shown in docs, not baked into `print`.
- There is **no opt-out in v2** (no "restore default SIGPIPE" API):
  signal-disposition APIs belong with the deferred signal slice (§10),
  and a half-API here would create two process-wide modes to test.
- Inheritance caveat, documented: an ignored disposition survives
  `exec`, so child processes spawned by a Pirbaba program inherit
  `SIG_IGN` for SIGPIPE unless they reset it. This is the same caveat
  Rust programs carry; it is stated, not hidden.
- `print` to a broken stdout returns `Err(BrokenPipe)`. It never
  panics (contrast Rust's `println!`) and never exits the process.

### 7.2 Stdio buffering

- `stdout`: buffered, 8 KiB fixed buffer. Line-buffered when stdout
  is a terminal, block-buffered otherwise. Flushed on buffer-full,
  on explicit `flush()`, and on normal return from `main`.
  **Not** flushed on abort, fatal signal, or a future `process::exit`
  equivalent — documented, as in C.
- `stderr`: unbuffered; every `write`/`eprint` is one `write` syscall
  (subject to partial-write looping in `write_all`).
- `stdin`: unbuffered in v2 (`read` is one syscall); a buffered
  `read_line` helper, if added, must own its buffer explicitly rather
  than hiding read-ahead that would swallow bytes from a later raw
  `read`. Deferred until that design is written (§10).
- Stdio handles are values obtained from `stdin()`/`stdout()`/
  `stderr()`; they do not own fds 0/1/2 and dropping them closes
  nothing. Closing the real stdio fds requires the unsafe path (§8).

## 8. Safety boundary

- Safe code cannot: forge a handle from an integer, read/write through
  a closed or borrowed-after-move handle, observe uninitialized buffer
  bytes, pass a non-NUL-terminated path to the kernel (the runtime
  copies the path into a bounded stack/heap buffer and appends NUL;
  over-long paths are `InvalidInput`/`ENAMETOOLONG`, never truncated),
  or race two `&mut` borrowers on one handle.
- The only escapes, all `unsafe` and explicitly named:
  `File::from_raw_fd(fd)`, `TcpStream::from_raw_fd(fd)`,
  `handle.as_raw_fd() -> i32` (borrowed; closing it behind the owner's
  back is UB and stated as such), and `handle.into_raw_fd(self) -> i32`
  (ownership transfer; drop no longer closes). Each carries a written
  safety contract at its definition.
- Bounds: slice lengths are checked by the language; the runtime never
  writes past `buf.len()` and trusts the kernel's returned count only
  after asserting `n <= buf.len()` (a violation is a runtime bug and
  aborts with a diagnostic — it indicates kernel/seed corruption, not
  a user error, so it is not an `IoError`).
- `Result` is `#[must_use]`: discarding an I/O result without an
  explicit discard is a compile warning, promoted to error in the
  project's own code.

## 9. Test plan (to be written with the implementation; none exist yet)

All tests run locally per the Pirbaba standing order (local builds,
no CI for this program) and must pass before any acceptance claim.
Filesystem tests use a fresh temp directory per test and clean up even
on failure; network tests use loopback with port `0` (ephemeral) —
never a fixed port, never an external host.

**Errors & mapping**
1. Every `ErrorKind` mapping in §5 is unit-tested against its errno(s);
   an unmapped errno yields `Other` with the number preserved.
2. Opening a missing file → `NotFound` with `raw_errno == ENOENT`;
   `create_new` on an existing file → `AlreadyExists`; opening a
   directory for writing → `IsADirectory`; path through a file →
   `NotADirectory`; NUL in path → `InvalidInput` with `raw_errno == None`
   and (via `strace` or a counting shim) zero syscalls made.
3. Permission-denied test is skipped-with-report when running as root
   (root bypasses mode bits); a skipped test is reported as skipped,
   never counted as passed.

**Partial I/O**
4. Short read: writer puts 3 bytes in a pipe, reader `read`s with a
   64-byte buffer → `Ok(3)`; next read after writer closes → `Ok(0)`;
   a third read → `Ok(0)` again.
5. `read_exact` across two pipe writes fills the buffer; `read_exact`
   past EOF → `UnexpectedEof`. Empty-buffer `read`/`write` → `Ok(0)`,
   no syscall.
6. Short write: fill a pipe to capacity with a non-blocking peer (test
   harness only), then `write_all` of a larger buffer completes only
   as the reader drains; total bytes received equal total sent, in order.
7. `write_all` against a mock `Write` returning `Ok(0)` → `WriteZero`,
   and the mock proves the loop terminated (bounded call count).
8. EINTR: a signal delivered during a blocking pipe `read` (handler
   installed by the test harness) → read still returns the data;
   caller never observes `Interrupted`.

**SIGPIPE**
9. Child process writes to stdout whose pipe reader has closed →
   child observes `Err(BrokenPipe)`, exits with its chosen code,
   and is **not** killed by signal 13 (parent asserts exit status is
   not `128+13` / `WIFSIGNALED`).
10. Same for a `TcpStream` write after peer RST/close → `BrokenPipe`
    or `ConnectionReset`, never process death.

**Filesystem**
11. create → write → `close()` → reopen → read back exact bytes;
    `create` truncates; `append` preserves and appends at end even
    after `seek(Start(0))`; `seek` End/Current arithmetic incl.
    seeking before start → `InvalidInput`, position unchanged.
12. `metadata`/`symlink_metadata` on file, dir, symlink-to-file,
    dangling symlink; `set_len` grow (zero-filled) and shrink;
    `sync_all`/`sync_data` succeed on a regular file.
13. `create_dir_all` nested + idempotent on existing; `remove_dir`
    on non-empty → `DirectoryNotEmpty`; `rename` within a directory,
    onto an existing file (replaces), and across devices if a second
    filesystem is available (`CrossDevice`; skipped-with-report if not).
14. `read_dir` yields exactly the created entries, never `.`/`..`;
    a non-UTF-8 filename (created via raw bytes by the harness) →
    `InvalidData`, other entries not silently dropped or mangled.
15. fd hygiene: `/proc/self/fd` count before/after each success and
    each forced-error path (failed open, failed bind, failed accept
    setup) is unchanged; `try_clone` + drop of original leaves the
    clone fully usable; drop closes (subsequent raw `fcntl` on the
    old fd number via harness → `EBADF`, unless reused — harness
    controls reuse).

**Network**
16. Loopback echo: bind `127.0.0.1:0`, connect, exchange payloads
    larger than socket buffers in both directions with partial
    reads/writes; byte-exact.
17. Connect to a closed loopback port → `ConnectionRefused`;
    bind the same addr twice → second `AddrInUse`; parse errors:
    `"256.0.0.1:80"`, `"host:80"` (DNS — must be `InvalidInput`),
    `"127.0.0.1:99999"`, `"[::1]80"` → all `InvalidInput`, no syscall.
18. Half-close: client `shutdown(Write)`, server reads EOF, server
    replies, client still reads the reply. Full close → peer `Ok(0)`.
19. Read timeout: `set_read_timeout(50ms)` on an idle connection →
    `TimedOut` within a generous bound (assert kind, not exact timing);
    clearing with `None` restores blocking.
20. IPv6 loopback `[::1]:0` echo, skipped-with-report if the host has
    no IPv6 — reported, not silently passed.

**Trilingual & safety (compile tests)**
21. A program using only Bangla names, and one using only Banglish
    names, perform the same file+TCP round-trip as the English one;
    diagnostics render in each language with errno present.
22. Compile-fail tests: use-after-move of a `File`, use after
    `close()`, two simultaneous `&mut` borrows, discarding a `Result`
    (warning-as-error), constructing `File` from an integer in safe code.

## 10. Explicitly deferred (not in v2, not claimed)

Async/non-blocking I/O and readiness (`poll`/`epoll`); threads and
`Send`/`Sync` handle sharing; DNS resolution; UDP; Unix-domain
sockets; TLS; vectored I/O; `sendfile`/`splice`/`copy_file_range`;
memory-mapped files; file locking (`flock`/`fcntl` locks); watching
(`inotify`); byte-paths/`OsStr`; explicit permissions/ownership/
timestamps/xattrs; signal handling beyond SIGPIPE-ignore; process
spawning and fd inheritance control; buffered reader/writer generics;
`read_line`/text layer; Windows or any non-Linux target. Each needs
its own slice spec before implementation; absence here is a decision,
and any comparison against C/Rust/Go must list these as gaps.

## 11. Acceptance criteria — C / Rust / Go

No criterion below is met today. Each is a gate the implementation
must pass, with numbers recorded in the commit that claims it.
"Fast as C / safe as Rust / compiles as fast as Go" may be claimed
for this slice only when all three columns pass on the same machine,
same day, same inputs.

### 11.1 Versus C (gcc -O2, raw syscalls and stdio)

- Benchmarks: sequential file read and write (1 MiB chunks, 256 MiB
  file, page-cache warm, `O_DIRECT` variant reported separately);
  pipe throughput (64 KiB chunks); TCP loopback throughput (64 KiB
  chunks, one connection); small-write cost (1-byte `write_all` ×
  100k to `/dev/null` and to a file); open/close churn (10k files);
  accept churn (1k loopback connections).
- Method: identical workloads in C (`read`/`write` syscalls directly,
  plus a `fread`/`fwrite` variant for stdio comparison), Pirbaba,
  Rust std, and Go; median of ≥7 runs; report per-benchmark ratio to
  C and the geomean, per charter. Machine, kernel, filesystem, and
  compiler versions recorded with the numbers.
- Gate: geomean ≥ 0.90× C across the suite, no single benchmark
  below 0.75× C without a written explanation and a follow-up issue;
  syscall counts per operation (`strace -c`) equal to the C raw-syscall
  baseline for read/write/accept/open/close (EINTR retries excluded);
  zero heap allocations in `read`/`write`/`accept`/`seek` hot paths
  (proven by allocator counter or `ltrace`-equivalent, not by reading
  the code and hoping).

### 11.2 Versus Rust (std::io / std::fs / std::net)

- Safety parity checklist, each item demonstrated by a §9 test, not
  asserted: no null handles; move-only ownership; use-after-close and
  double-close unrepresentable in safe code; bounds-checked buffers;
  no uninitialized-memory exposure; `unsafe` required for raw fds;
  errors as values with raw errno preserved; SIGPIPE ignored with
  `BrokenPipe` surfaced.
- Known deltas vs Rust, stated until closed: no DNS, no byte-paths,
  no async, no vectored I/O, `&mut self` I/O (stricter than Rust),
  `connect` EINTR returns `Interrupted` (§6.3), eager `read_dir`.
  A delta is closed only by its own slice + tests, not by rewording.
- Gate: §9 tests 1–22 pass; compile-fail tests actually fail to
  compile for the stated reason; a fuzz/property run over
  `parse_socket_addr` and the errno-mapping table finds no panic
  (panics in this layer are bugs by definition, §5).

### 11.3 Versus Go (compile time and ergonomics)

- Compile-time: a representative program importing `io`+`fs`+`net`
  and using every §2 item, built cold (empty cache) and warm, median
  of ≥7, versus the equivalent Go program (`go build`, cold/warm
  `GOCACHE`) and Rust (`rustc -O` / cargo release) on the same machine.
- Gate: warm compile within 2× of Go's warm build for the equivalent
  program, cold within 2× of Go cold; binary size and startup time
  (exec to first user instruction, measured via a no-op `main` that
  touches stdio) reported alongside — no gate on size in v2, but the
  number is published, not omitted.
- Ergonomics check: the §9.21 trilingual round-trip programs and a
  TCP echo server + file-copy tool written in Pirbaba are no longer
  (in lines, excluding blank/comments) than 1.5× their Go equivalents;
  if they are, the API — not the example — is what gets fixed.

### 11.4 Slice acceptance (all required)

- [ ] §2 surface implemented exactly as specified, or this document
      amended first with the reason.
- [ ] §9 tests written, run locally, all passing; skips reported as
      skips with reasons (root, no IPv6, single filesystem).
- [ ] Trilingual names + diagnostics complete for every public item
      (§3 table extended to cover §5 variants); a name missing in any
      language fails acceptance regardless of other results.
- [ ] §11.1–11.3 numbers measured and recorded; any gate missed is
      reported as missed with the number, not rounded into a pass.
- [ ] Deferred list (§10) re-checked against what was actually built;
      anything built beyond §2 without a slice spec is removed or
      specced, not quietly kept.
- [ ] Bangla learning section updated in the implementing commit
      (standing Pirbaba order), explaining files/TCP/errors for a
      10-year-old, premium design, SVG only, no emoji.

Until every box is checked, the honest status of this slice is:
**specified, unimplemented, unmeasured.**
