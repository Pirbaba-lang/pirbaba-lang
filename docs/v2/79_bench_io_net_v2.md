# 79 — I/O and Network Throughput Benchmarks vs C, Syscall Overhead (v2)

Status: specification / design / test plan. No benchmark has been run for this
document and **no measured result is claimed anywhere in it**. Every table cell
for a result is `TBD (measured)`. Every numeric threshold below is a *proposed
acceptance gate to be tested against*, not a measurement, not a prediction, and
not evidence about Pirbaba, C, Rust, or Go. If a gate turns out to be inside the
noise floor of the machine it is first measured on, the gate is revised with the
variance data attached — the data is never edited to fit the gate.

Slice: file I/O, pipe/socket I/O, TCP/UDP throughput and latency, and raw
syscall overhead, benchmarked for Pirbaba against C as the primary baseline,
with Rust and Go as secondary comparators under the criteria in §9.

Out of scope for this slice: TLS handshake/record throughput, HTTP parsing,
DNS resolution, filesystem metadata-heavy workloads beyond §4.6, io_uring as a
*requirement* (it is an optional variant, §5.5), and any non-Linux platform.
Each of those, if wanted, is its own slice with its own baseline; folding them
in here would let a fast TLS library or a slow resolver masquerade as a
language result.

---

## 1. Questions this slice must answer

In priority order. A benchmark that does not help answer one of these does not
belong in this slice.

1. **Syscall path cost.** When Pirbaba code issues one syscall, how much
   user-space overhead does the language/runtime add around the kernel entry,
   compared with the same syscall issued from C? This is the floor under every
   I/O result: if this is bad, nothing above it can be good.
2. **Bulk throughput parity.** For large sequential file reads/writes and large
   socket transfers, does Pirbaba sustain the same bytes/second as C when both
   use the same buffer sizes, the same syscalls, and the same number of
   threads? Bulk transfer should be kernel- and hardware-bound; a language
   that loses here is copying, allocating, or checking something per byte.
3. **Small-operation cost.** For small reads/writes and small messages, where
   per-call overhead dominates, how close is Pirbaba to C in operations/second
   and in latency percentiles?
4. **Buffering quality.** Does Pirbaba's buffered I/O layer actually reduce
   syscall count and wall time versus unbuffered calls, and does it do so
   without extra copies that erase the win at large buffer sizes?
5. **Concurrency scaling.** As concurrent connections / worker threads grow,
   does throughput scale and does tail latency stay bounded, or does the
   runtime (scheduler, allocator, lock, GC if any) become the bottleneck
   before the kernel does?
6. **Where the time goes.** For any workload where Pirbaba trails C, can the
   harness attribute the gap to a named cause — extra syscalls, extra copies,
   allocation per operation, synchronisation, or codegen — rather than
   reporting a bare ratio? A ratio without attribution is not actionable and
   must not be reported as a conclusion.

Explicit non-goals: proving Pirbaba is "faster than C" in general, ranking
languages, or producing marketing numbers. The deliverable is a repeatable
harness plus an honest report; the numbers are whatever they are.

---

## 2. Principles (binding on every benchmark in this slice)

### 2.1 Same work, same syscalls, or say so

The primary comparison class is **like-for-like**: identical algorithm,
identical buffer sizes, identical syscall sequence (verified, §7.4), identical
thread count, identical data. If Pirbaba's standard library chooses a different
syscall sequence than the C baseline (e.g. `writev` vs `write`, `sendfile` vs
read+write, `recvmmsg` vs `recvmsg`), that is a *different variant*, reported
in its own row and labelled with the mechanism. It may be a legitimate win, but
it must never be silently compared against a C row that was forbidden from
using the same mechanism. Where Pirbaba uses a mechanism, a C variant using the
same mechanism is added before any comparative claim is made.

### 2.2 Three comparison classes, never blended

| Class | What is compared | What it proves |
|---|---|---|
| A. Raw syscall | Pirbaba raw syscall wrapper vs C `syscall(2)`/libc wrapper, same syscall, same args | Runtime/codegen overhead floor |
| B. Standard library, blocking | Pirbaba std I/O + net (blocking) vs C stdio/POSIX, Rust `std`, Go `os`/`net` | What a normal program gets |
| C. Async / batched | Pirbaba async or batched path (if/when it exists) vs C epoll/io_uring, Rust async runtime, Go goroutines | Event-loop and batching quality |

A result from one class is never quoted against another class. In particular,
"async Pirbaba beats blocking C" and "blocking Pirbaba loses to Go" (whose
`net` is internally non-blocking with a runtime poller) are both category
errors unless the class difference is stated in the same sentence as the
number. Go rows are always class B/C hybrids and are labelled as such (§9.3).

### 2.3 Correctness before speed, in the same run

Every timed run also verifies: total bytes transferred, a checksum of the data
received/read, message counts, and error counts. A run that transfers the wrong
bytes is a failed run, not a fast run, and its timing is discarded and reported
as a correctness failure. This also defeats dead-code elimination: the checksum
is consumed (printed in the result record) so the compiler cannot optimise the
work away. Checksumming cost is identical across languages (same algorithm,
same place in the loop) or moved outside the timed region where the workload
allows it; which choice was made is recorded per workload.

### 2.4 No fake numbers, no borrowed numbers

- No result is copied from a blog, a paper, another machine, or a previous
  Pirbaba version. Baselines are re-measured on the same machine, in the same
  session, interleaved with the Pirbaba runs (§6.3).
- No "expected", "typical", or "should be about" figure appears in a results
  table. Estimates may appear in design discussion only if labelled
  `estimate, unmeasured`.
- A benchmark that cannot run yet (missing std API, missing async runtime) is
  reported as `NOT RUN — blocked on <slice>`, never omitted silently and never
  filled with a projection.

### 2.5 Environment is part of the result

A number without its environment record (§6.1) is not a result and must not be
quoted. Two numbers from different environment records are not comparable
unless the differing fields are shown not to affect the workload.

---

## 3. Required Pirbaba surface (dependencies)

This slice benchmarks whatever I/O surface v2 provides; it does not design that
surface. It requires, and blocks on, the following capabilities. Names are
descriptive placeholders, not proposed API spelling — the owning std slices
decide spelling, and this document is updated to match once they land.

| # | Capability needed | Used by | If missing |
|---|---|---|---|
| D1 | Open/read/write/close a file with caller-supplied buffer; seek | §4.1–4.3 | Whole file suite blocked |
| D2 | Buffered reader/writer with configurable capacity, explicit flush | §4.4 | Class B file rows blocked; class A still runs |
| D3 | TCP listen/accept/connect/read/write, set `TCP_NODELAY`, set socket buffer sizes | §4.7–4.9 | TCP suite blocked |
| D4 | UDP bind/send/recv | §4.10 | UDP suite blocked |
| D5 | Unix-domain stream socket pair or pipe creation | §4.5, §5.3 | Pipe/UDS rows blocked |
| D6 | Threads (spawn/join) or an async runtime with concurrent connections | §4.9, §4.11 | Scaling suite blocked; single-thread rows still run |
| D7 | Monotonic clock with nanosecond resolution, readable without allocation | All timing | Harness cannot self-time; external timing only, latency rows blocked |
| D8 | Raw syscall escape hatch (number + args → return + errno) | §5 (class A) | Class A blocked; overhead can then only be inferred, which must be stated |
| D9 | Vectored I/O (`readv`/`writev`) and/or `sendfile` if std exposes them | §5.5 variants | Those variants skipped and reported as not exposed |

Blocking is per-suite, never whole-slice: whatever can run, runs, and the report
lists what is blocked and on what.

---

## 4. Workloads

Conventions for all workloads:

- **Sizes.** Buffer/message sizes sweep powers of two across the range where
  behaviour changes: small (tens of bytes), page-sized, typical buffer sizes,
  and large (hundreds of KiB to MiB). Exact size list per workload is fixed in
  the harness source and printed in the report; the sweep must include at
  least one size below, at, and above the std buffered-I/O default capacity,
  so buffering cliffs are visible rather than averaged away.
- **Data.** Deterministic pseudo-random bytes from a fixed seed, generated
  before timing. All-zero data is forbidden for throughput rows (compression,
  sparse-file, and zero-page shortcuts make it unrepresentative); a zero-data
  variant may exist only as a labelled diagnostic.
- **Duration vs count.** Throughput rows run for a fixed minimum wall time
  *and* a fixed minimum operation/byte count, whichever finishes later, so
  fast and slow implementations both produce statistically usable samples.
  Latency rows run a fixed operation count.
- **Warmup.** Every workload has an untimed warmup phase (page cache, allocator
  arenas, connection pools, CPU frequency) whose length is recorded. Cold-cache
  behaviour, where wanted, is a separate labelled variant (§4.2), never mixed
  into warm numbers.

### 4.1 Sequential file read (warm cache)

Read a pre-created file start to finish in fixed-size chunks into a reused
buffer; checksum; repeat. File lives on the recorded filesystem; file size is
large enough that per-open costs are negligible and small enough to stay in
page cache for the warm variant. Report bytes/s and reads/s per chunk size.
Variants: class A raw `read`, class B buffered reader.

What it catches: per-read overhead, buffer management, accidental copies,
checksum-loop codegen differences (controlled per §2.3).

### 4.2 Sequential file read (cold cache)

As §4.1 but cache dropped before each repetition (or file sized beyond RAM, or
`O_DIRECT` variant — three different things; the report states which). Requires
privileges or a big file; if neither is available on the bench machine, the row
is `NOT RUN — no cache control`, not approximated by a warm run. `O_DIRECT` is
its own labelled variant with its alignment rules honoured identically in all
languages.

### 4.3 Sequential file write, with and without durability

Write a fixed total of bytes in fixed-size chunks to a fresh file per
repetition. Three durability variants, always separate rows:

1. Write + close (no sync) — measures copy-to-page-cache throughput.
2. Write + `fsync` + close — measures durability cost; expected to be
   storage-bound, and any language gap here indicates extra syncs or smaller
   writes than intended, which the syscall count (§7.4) must confirm or refute.
3. `fdatasync` variant if std exposes it.

Preallocation (`fallocate`) is either used by all languages or none, recorded.
The file is unlinked after verification; leftover files from a crashed run must
not affect the next run (unique names per run).

### 4.4 Buffered I/O behaviour

Small logical writes (and reads) through the buffered layer at several buffer
capacities, measuring: wall time, resulting syscall count, and bytes per
syscall. Acceptance is as much about the syscall count as the time (§8): a
buffered writer that issues one syscall per logical write is broken regardless
of its wall time on a fast machine. Also: flush-on-close semantics verified
(data present after close without explicit flush), and behaviour when a single
logical write exceeds buffer capacity (bypass vs copy-through — either is
acceptable if documented and measured; silently doing both copies is not).

### 4.5 Pipes and Unix-domain sockets

- **Throughput:** one writer, one reader (separate threads/processes), fixed
  chunk sizes, fixed total bytes. Pipe capacity raised identically for all
  languages if the harness raises it at all.
- **Ping-pong latency:** two endpoints exchange a small fixed-size message,
  each waiting for the reply before sending the next; report round-trip latency
  percentiles and derived one-way estimate labelled as derived (half RTT is an
  estimate, not a measurement). This is the purest small-message latency row
  and the one most sensitive to syscall overhead and scheduling.

### 4.6 Random file access

Fixed-size reads/writes at pseudo-random offsets (fixed seed, same offset
sequence in every language), warm cache. Report ops/s and latency percentiles.
Catches seek+read vs `pread` differences: if Pirbaba std offers only
seek-then-read, that is measured as-is in class B and the `pread` comparison
appears in class A, so the cost of the API shape is quantified rather than
hidden.

### 4.7 TCP loopback throughput (single stream)

Client and server on loopback (`127.0.0.1`), one connection, fixed message
sizes, fixed total bytes, server reads and checksums (or discards with byte
count — recorded; checksum preferred per §2.3). `TCP_NODELAY` state, socket
buffer sizes (`SO_SNDBUF`/`SO_RCVBUF`), and whether client and server are
separate processes (preferred) or threads are recorded and identical across
languages. Report bytes/s, messages/s, and CPU time per byte (§7.2) — loopback
throughput alone saturates and hides overhead; CPU/byte is the discriminating
metric once the kernel is the limit.

### 4.8 TCP ping-pong latency

As §4.5 ping-pong over a single TCP loopback connection, `TCP_NODELAY` on
(recorded; a Nagle-on variant may exist only as a labelled diagnostic, since
delayed-ACK interaction would dominate and measure TCP timers, not Pirbaba).
Report RTT percentiles. Message sizes: small fixed sizes spanning header-only
to a few KiB.

### 4.9 TCP connection churn and concurrent connections

- **Churn:** repeatedly connect, exchange one small request/response, close.
  Report connections/s and latency percentiles. `TIME_WAIT` exhaustion is a
  harness hazard: ephemeral port range and reuse settings are recorded, and a
  run that hits port exhaustion is invalid, not slow.
- **Concurrency scaling:** N concurrent connections (N sweeping from 1 up
  through and beyond core count), each exchanging fixed-size messages, in
  class B (thread per connection) and class C (async/event loop) separately.
  Report aggregate throughput, per-connection latency percentiles, and CPU.
  The interesting output is the shape of the scaling curve and where it bends,
  not any single N.

### 4.10 UDP loopback

Fixed-size datagrams, sender and receiver on loopback, measuring delivered
datagrams/s and loss count (sequence numbers in payload). Loss must be
reported, never silently absorbed: a sender that outruns the receiver and
drops half the datagrams has not achieved the higher rate. Socket receive
buffer size recorded and identical across languages. Report offered rate,
delivered rate, loss ratio.

### 4.11 Echo server (integrated workload)

A minimal TCP echo server plus a load generator, fixed message size, sweeping
connection count. This is the one deliberately *integrated* workload: it
exercises accept loop, per-connection buffers, read/write interleaving, and
runtime scheduling together. It is reported after, and interpreted through, the
microbenchmarks — a gap here with parity in §4.7–4.9 points at integration
(accept path, buffer allocation per connection, scheduling), and the report
must say so rather than quoting the echo number alone.

### 4.12 What is deliberately not a workload

- Real NIC / cross-machine networking: adds switch, cable, and peer variance
  this slice cannot control. Loopback only; a LAN variant is a future slice.
- `io_uring`, `sendfile`, `splice`, `recvmmsg` as headline rows: they are
  mechanism variants (§5.5), because comparing them against plain `read`/`write`
  measures kernel mechanism choice, not language overhead.
- Any workload whose bottleneck is a disk, NIC, or peer that the harness does
  not record and control.

---

## 5. Syscall overhead microbenchmarks (class A)

The point is to isolate the user-space cost Pirbaba adds around a kernel entry.
All rows: fixed iteration count, timed with the monotonic clock, empty-loop
overhead measured and reported alongside (never silently subtracted — both raw
and loop-corrected figures are shown, with the correction method stated).

### 5.1 Null and near-null syscalls

- A syscall that does almost nothing in the kernel (e.g. `getpid`, `gettid`)
  issued in a tight loop: measures wrapper + entry/exit cost. Note and record
  that some libc wrappers cache results (`getpid` historically) — the C
  baseline therefore uses raw `syscall(2)` *and* the libc wrapper as separate
  rows, and Pirbaba is compared against the raw row for class A. Comparing
  against a caching wrapper would manufacture a fake Pirbaba loss; comparing a
  caching Pirbaba wrapper against raw C would manufacture a fake win. Both are
  forbidden; caching behaviour, if Pirbaba's std has any, is disclosed.
- `clock_gettime(CLOCK_MONOTONIC)` loop: on Linux this is typically vDSO, not
  a kernel entry. It is included precisely to catch a Pirbaba implementation
  that issues a real syscall where C uses the vDSO — a large, real, and
  easily-missed overhead on every timestamped operation. Row labelled vDSO.

### 5.2 Zero- and one-byte I/O syscalls

- `read`/`write` of length 0 on a valid fd; `write` of 1 byte to `/dev/null`;
  `read` of 1 byte from `/dev/zero` (or a pre-filled pipe). These bound the
  per-call cost of the I/O path with negligible data movement.
- Same calls through Pirbaba std (class B) to price the std layer over the raw
  wrapper: error handling, bounds checks, buffer bookkeeping. The class A→B
  delta per language is itself a reported result.

### 5.3 Blocking wakeup latency

Pipe ping-pong (§4.5) interpreted as syscall + scheduler cost: each round trip
is two blocking reads and two writes across two threads/processes. Reported
with thread-vs-process placement and CPU pinning recorded, since scheduler
behaviour dominates and an unpinned run measures the scheduler's mood.

### 5.4 Error-path cost

A syscall that fails cheaply and deterministically (e.g. `read` on a bad fd,
`open` of a nonexistent path in a known directory) in a loop. Error paths in
managed runtimes often allocate (error objects, strings, stack traces); this
row prices that. Allocation count per failed call (§7.3) is reported next to
the time. A slow error path is not automatically a failure — rich errors may
be a deliberate design choice — but it must be measured and owned, not
discovered by users.

### 5.5 Batched and vectored variants

Where exposed (D9): `writev` with several iovecs vs equivalent separate
`write`s; `sendfile` file→socket vs read+write loop; `recvmmsg`/`sendmmsg` vs
single-message calls; io_uring batched submission vs per-operation syscalls.
Each variant row names the mechanism, and each has a C row using the same
mechanism (§2.1). The question answered is "does Pirbaba expose and efficiently
wrap the fast path", never "is the fast path faster than the slow path" — the
latter is known and proves nothing about Pirbaba.

### 5.6 Syscall count audit

For every workload in §4, the harness records the exact syscall count by type
for a fixed-size run (via `strace -c`-equivalent counting, `perf stat`, or
ptrace-based counting — tool recorded; counting runs are separate from timed
runs because tracing perturbs timing). Pirbaba and C counts for the same
workload are diffed in the report. **Any unexplained extra syscall per
operation is a finding** even if wall time is currently equal, because it is a
latency and CPU liability that a faster kernel or slower CPU will expose.

---

## 6. Harness design

### 6.1 Environment record (mandatory, machine-readable)

Every result file embeds: date/time; hostname class (not a personal
identifier); CPU model, core/thread count, frequency governor, turbo state if
readable; RAM; kernel version; filesystem type and mount options for the bench
directory, and whether it is tmpfs or disk-backed; loopback MTU; relevant
sysctls (socket buffer defaults/maxima, ephemeral port range, `tcp_nodelay`
defaults if any); compiler/runtime versions and exact build flags for every
language; Pirbaba commit; harness commit; CPU pinning/affinity used; whether
the machine was otherwise loaded (load average at start/end). A run whose
environment record is incomplete is invalid.

tmpfs vs disk is called out specially: file throughput on tmpfs measures page
cache and copy speed, on disk it may measure the device. Both are legitimate;
mixing them in one comparison is not. The report states which, per row.

### 6.2 Build configuration

- **C:** optimised build (`-O2` primary; `-O3` variant if reported, labelled),
  recorded compiler and version, no `-march=native` unless applied to every
  language that supports an equivalent and recorded — checksum loops are the
  main place this bites.
- **Pirbaba:** release/optimised build, exact flags recorded. If Pirbaba has
  safety checks that can be toggled (bounds, overflow), the default-release
  configuration is the headline row; a checks-off variant may be added,
  labelled, never substituted silently.
- **Rust:** `--release`, recorded rustc version, std-only for class B; async
  runtime (if used) named with version for class C.
- **Go:** recorded Go version, default build; `GOMAXPROCS` recorded and set
  deliberately (default = cores; single-thread rows set it to 1 or state why
  not).

Debug builds are never benchmarked except as a labelled diagnostic.

### 6.3 Run protocol

1. Build all languages; verify each binary passes the correctness checks (§7.1)
   at small scale before any timing.
2. Warmup phase per workload (§4).
3. Repetitions: enough repetitions per row to report a median and a spread;
   the count is fixed in the harness, identical across languages, and printed.
   Single-run numbers are never reported as results.
4. **Interleaving:** languages are interleaved within a session (e.g.
   C, Pirbaba, Rust, Go, C, Pirbaba, …) rather than run in blocks, so thermal
   drift, frequency scaling, and background load hit all languages alike.
   Order is rotated between repetitions to cancel first-run effects.
5. CPU pinning for latency rows (client and server on separate, recorded
   cores); throughput rows state pinning or its absence.
6. Background-load guard: if load average or a co-run canary workload deviates
   beyond a recorded bound during a repetition, that repetition is flagged in
   the raw data and excluded from aggregates with the exclusion counted and
   reported. Silent exclusion is forbidden; so is silent inclusion of a
   visibly contaminated run.
7. Raw per-repetition data is saved (machine-readable, e.g. JSON/CSV) next to
   the summary. Summaries without raw data are not accepted as evidence.

### 6.4 Statistics

Report per row: median (headline), mean, min, max, standard deviation or IQR,
and coefficient of variation. Latency rows additionally: p50, p90, p95, p99,
and max, from per-operation samples (or a histogram with recorded bucket
resolution — never from averaging batch times and calling it a percentile).
Ratios vs C are computed from medians and reported with the spreads of both
sides; a ratio whose two spreads overlap heavily is reported as
"indistinguishable within noise", not as a win or loss for either side.
Outliers are shown, not trimmed away invisibly; if a trimming rule is used it
is stated, applied identically to all languages, and the untrimmed figures are
in the raw data.

### 6.5 Harness layout (proposed, created by the implementing slice)

```
bench/io_net/
  README.md            # how to run, how to read results, environment record spec
  harness/             # driver: build, interleave, collect env, aggregate, report
  c/                   # C baselines, one file per workload, shared helpers
  pirbaba/             # Pirbaba equivalents, same workload names
  rust/                # Rust comparators
  go/                  # Go comparators
  results/             # raw + summary output, one directory per session (not committed by default)
```

Workload names are identical across language directories; a workload present
for one language and missing for another shows up in the report as `MISSING`,
which is a finding, not a formatting issue. The driver refuses to produce a
summary if any binary fails its correctness check, and says which.

---

## 7. Metrics and instrumentation

### 7.1 Correctness checks (gate for every timed run)

Bytes transferred equals bytes expected; checksum matches; message/datagram
counts match (UDP: loss counted, §4.10); no unexpected errors; files verified
by re-reading after write workloads. Failure invalidates the run (§2.3).

### 7.2 Primary metrics per row

Throughput (bytes/s and ops/s), latency percentiles where applicable, wall
time, user CPU, system CPU, and derived CPU-per-byte / CPU-per-op. User vs
system split matters: equal wall time with double the system CPU means more
kernel work (more syscalls, more copies) and predicts worse scaling — the
report must surface it, not hide it inside wall time.

### 7.3 Allocation and memory

Allocations per operation and bytes allocated per operation (via runtime
counters, allocator instrumentation, or `perf`/heap profiling — method
recorded per language; methods differ, so cross-language allocation comparison
is qualitative unless the same method applies). Peak RSS per workload. A
per-operation allocation in a hot I/O path is a finding even at equal wall
time, for the same reason as §5.6.

### 7.4 Syscall accounting

Per §5.6: count by syscall type for a fixed-size run of each workload, all
languages, diffed. Also context-switch counts (voluntary/involuntary) for
latency and concurrency rows.

### 7.5 Profiling follow-up

For any row failing its gate (§8), the report includes a profile (e.g.
`perf record`/`perf report` summary or language equivalent) naming the top
user-space and kernel functions, so the gap is attributed (§1 Q6) before any
optimisation work is proposed. Optimisation without attribution is out of
scope for this slice and must not be smuggled in as benchmark tweaks.

---

## 8. Acceptance criteria

Gates are ratios against the C baseline **measured in the same session**,
applied to medians, and only where the difference exceeds the combined noise
(§6.4); otherwise the verdict is "indistinguishable", which passes a parity
gate. All thresholds below are proposed starting gates for v2, to be confirmed
or revised — with variance data — after the first full session. Revising a gate
requires recording the old gate, the new gate, and the data that justified the
change; gates are never revised retroactively to turn a recorded failure into
a pass.

### 8.1 Class A — raw syscall overhead

| Row | Gate (Pirbaba vs raw C) |
|---|---|
| Null syscall loop (§5.1) | Median per-call time ≤ 1.25× C, and absolute delta reported in ns |
| `clock_gettime` loop (§5.1) | Uses vDSO path if C does; per-call ≤ 1.25× C. A real-syscall implementation fails regardless of ratio on a fast machine |
| 0/1-byte read/write (§5.2) | Median per-call ≤ 1.25× C |
| Error path (§5.4) | Measured and reported; no ratio gate for v2, but allocations per failed call must be counted and disclosed |

Rationale for a ratio-plus-absolute rule: at nanosecond scales a ratio alone
can fail on noise or pass on a large absolute overhead; both figures are
reported and the gate considers both. If the measured noise floor makes 1.25×
unresolvable, the verdict is "unresolvable on this machine", with the noise
data — not a pass.

### 8.2 Class B — standard library, blocking

| Workload | Gate (Pirbaba vs C, same class) |
|---|---|
| Sequential file read/write, large chunks (§4.1, §4.3.1) | Throughput ≥ 0.90× C; CPU/byte ≤ 1.15× C |
| Sequential file read/write, small chunks | Throughput ≥ 0.80× C |
| Buffered small writes (§4.4) | Syscall count ≤ 1.10× C stdio count for same logical writes; throughput ≥ 0.85× C |
| Random access (§4.6) | Ops/s ≥ 0.85× C (`pread` C row if Pirbaba uses `pread`; seek+read compared like-for-like and the API-shape delta reported separately) |
| Pipe/UDS throughput (§4.5) | ≥ 0.90× C at large chunks; ≥ 0.80× at small chunks |
| Pipe/UDS + TCP ping-pong latency (§4.5, §4.8) | Median RTT ≤ 1.20× C; p99 RTT ≤ 1.50× C |
| TCP loopback throughput (§4.7) | ≥ 0.90× C bytes/s **and** CPU/byte ≤ 1.15× C (both must hold; throughput alone saturates) |
| TCP churn (§4.9) | Connections/s ≥ 0.80× C |
| UDP delivered rate (§4.10) | ≥ 0.85× C at equal-or-lower loss; loss ratio reported, never traded silently for rate |
| fsync write (§4.3.2) | No throughput gate (storage-bound); gate is syscall-count parity: same number of syncs and writes as C, verified per §5.6 |

### 8.3 Class C — async / concurrent (only if the runtime exists)

| Workload | Gate |
|---|---|
| Concurrent connections scaling (§4.9) | Aggregate throughput at each N ≥ 0.80× the best class-C comparator row at same N; p99 latency ≤ 1.50× that comparator; curve shape reported, no collapse (throughput regression as N grows beyond core count) unexplained |
| Echo server (§4.11) | Reported with attribution; gate deferred until §4.7–4.9 pass, then set from measured data as a new recorded gate |

If Pirbaba has no async runtime in v2, class C rows are `NOT RUN — no async
runtime` and class B thread-per-connection rows carry the concurrency story,
labelled as such. Absence is reported, not papered over.

### 8.4 Cross-cutting gates (all classes)

1. **Correctness:** every timed run passes §7.1. Any failure fails the slice
   until fixed and re-measured, regardless of speed.
2. **Syscall parity:** no unexplained extra syscall per operation vs C in any
   §4 workload (§5.6). Explained extras (documented design choice) are listed
   with their measured cost.
3. **Allocation discipline:** no per-operation allocation in large-chunk
   throughput paths; allocations/op elsewhere counted and disclosed (§7.3).
4. **Repeatability:** coefficient of variation within a session small enough
   that gate verdicts are stable across two sessions on the same machine; if
   not, the harness (pinning, interleaving, load guard) is fixed before any
   language conclusion is drawn.
5. **Completeness:** every workload × language cell is either a measured
   result with environment record, `NOT RUN` with a named blocker, or
   `MISSING` flagged as a finding. No silent gaps.
6. **Attribution:** every gate failure ships with a profile-based attribution
   (§7.5) and a named follow-up (fix, API change, or accepted trade-off with
   rationale). "Slower, unknown why" is not an acceptable final state.

### 8.5 What passing means — and does not mean

Passing means: on the recorded machine, for these workloads, Pirbaba's I/O and
networking overhead is within the stated bands of C. It does not mean Pirbaba
is "as fast as C" in general, on other hardware, on a real network, or for
workloads not listed. The report's summary must carry the machine and workload
scope in the same paragraph as any pass/fail claim.

---

## 9. Comparator criteria: C, Rust, Go

### 9.1 C — primary baseline

- Role: defines the overhead floor and the parity gates (§8). If Pirbaba is
  within band of C, the I/O path is not the problem; if it is outside, §7.5
  attribution decides why.
- Implementation rules: idiomatic POSIX/stdio, no hand-tuned heroics that a
  normal C program would not contain, and no deliberate handicaps (no
  byte-at-a-time stdio against buffered Pirbaba, no unbuffered C against
  buffered Pirbaba in the same row). Where C has both a stdio and a raw-POSIX
  way, both rows exist and Pirbaba std is compared to the closer analogue,
  named in the report.
- The C source is part of the deliverable and reviewable; a baseline nobody can
  inspect is not a baseline.

### 9.2 Rust — secondary comparator

- Role: shows what a modern systems language with a comparable safety story
  achieves through `std`; useful for judging whether a Pirbaba gap is "cost of
  safety" or "cost of our implementation". If Rust std is at C parity on a row
  and Pirbaba is not, "safety" is not an available explanation for that row.
- Rules: `std` only for class B (no external crates in headline rows);
  async runtime named/versioned for class C; release build (§6.2); unsafe
  tricks that bypass std are class A rows and labelled.
- No gate is set against Rust in v2; Rust rows are evidence for attribution.
  A future slice may promote a Rust row to a gate, with rationale recorded.

### 9.3 Go — secondary comparator, with labelling

- Role: shows the integrated-runtime point in the design space (goroutines,
  runtime poller, GC) for concurrent network workloads especially.
- Labelling: Go `net`/`os` rows are **not** pure blocking class B — the
  runtime makes them non-blocking internally. Every Go row carries that label,
  and Go is never used as the baseline for a blocking-parity gate. Go
  comparisons are most meaningful in §4.9/§4.11 concurrency rows.
- Rules: idiomatic stdlib (`io.Copy`, `bufio`, `net`) for headline rows;
  `GOMAXPROCS` recorded (§6.2); GC effects, if visible in p99, are reported as
  observed, not tuned away with environment knobs unless the knob is recorded
  and an untuned row also exists.
- No gate is set against Go in v2, for the same reason as Rust.

### 9.4 Fairness checklist (applied to every row before publication)

- [ ] Same algorithm, buffer sizes, thread/connection counts, data, seed.
- [ ] Same syscall mechanism, or mechanism named and C row added (§2.1).
- [ ] Same durability/sync semantics; same `TCP_NODELAY` and buffer settings.
- [ ] Same checksum placement/cost, or checksum outside timed region (§2.3).
- [ ] Optimised builds everywhere; flags recorded; no debug build in a row.
- [ ] Interleaved run order; warmup done; environment record complete.
- [ ] Correctness verified in-run; syscall counts diffed; allocations counted.
- [ ] Class (A/B/C) labelled; Go hybrid labelling present where applicable.
- [ ] Ratios from medians with spreads; noise-overlap verdicts stated as such.

A row failing any checklist item is published, if at all, as a diagnostic with
the failed item named — never as a headline comparison.

---

## 10. Test plan

### 10.1 Harness self-tests (before any language result is trusted)

1. **Known-answer:** a workload with a precomputed byte count and checksum
   passes verification in every language; corrupting one byte makes the
   harness reject the run.
2. **Null workload:** timing an empty loop yields the recorded loop overhead
   and a stable, near-zero corrected figure; instability here invalidates
   §5 rows until fixed.
3. **C-vs-C control:** the C binary run against itself under two names
   produces ratios indistinguishable from 1.0 within noise. This calibrates
   the noise floor and the minimum resolvable gate. If C-vs-C "fails" a gate,
   the harness or machine is at fault, not any language.
4. **Load-guard:** an artificially loaded repetition is flagged and excluded
   with the exclusion counted (§6.3.6).
5. **Interleaving/order:** run logs show rotated interleaved order (§6.3.4).

### 10.2 Correctness tests for the I/O paths under benchmark

These run as tests, not benchmarks, and must pass before timing (§6.3.1):
partial reads/writes handled (short counts looped correctly); EOF and
zero-length operations; interrupted syscall retry behaviour where applicable;
buffered writer flush-on-close and large-write bypass (§4.4); TCP half-close
and peer-reset handling without hang or crash; UDP loss accounting; error
paths return errors rather than crashing (§5.4 rows double as smoke tests);
concurrent connections complete without cross-talk (per-connection checksum).

### 10.3 Benchmark execution checklist (per session)

Environment record captured → builds recorded → correctness gate green →
C-vs-C control within noise → interleaved repetitions complete → raw data
saved → syscall-count audit done → aggregates computed per §6.4 → gates
evaluated per §8 → failures attributed per §7.5 → report written with scope
statement (§8.5). Skipping the control run or the syscall audit invalidates
the session's conclusions, however good the numbers look.

### 10.4 Regression use

Once a first full session exists, a reduced subset (null syscall, large-chunk
file read/write, TCP throughput + CPU/byte, ping-pong latency, buffered-write
syscall count) becomes the regression suite run on I/O-touching changes.
Regression verdicts compare against the previous recorded session on the same
machine class, with environment diffs shown. The full suite re-runs at
milestones. Thresholds for regression alarms are set from measured session
variance, recorded when set — not invented in advance.

---

## 11. Reporting template

One report per session. Result cells start as `TBD (measured)` and are filled
only from raw data of that session.

```
Session: <date>  Machine: <env record id>  Pirbaba: <commit>  Harness: <commit>
Scope: loopback + local filesystem only; workloads §4–§5; classes A/B/C as labelled.

| Workload | Class | Size | C median | Pirbaba median | Ratio | Spread (C / Pirbaba) | CPU/op or /byte | Syscalls/op (C / Pirbaba) | Gate | Verdict |
|---|---|---|---|---|---|---|---|---|---|---|
| e.g. seq file read | B | <size> | TBD (measured) | TBD (measured) | TBD | TBD | TBD | TBD | §8.2 | TBD |
| ... one row per workload × size × language pair ... |

Blocked / not run: <row — blocker>
Gate failures with attribution: <row — profile summary — follow-up>
Fairness checklist (§9.4): <pass, or failed items per row>
```

Summary paragraph rules: name the machine class, the workload scope, the class
labels, and the noise verdicts; quote ratios only with their spreads available
in the table; never quote a single best run.

---

## 12. Risks and open questions

1. **Noise floor vs gates.** On a shared or thermally throttling machine,
   §8.1 ratios may be unresolvable. Mitigation: C-vs-C control (§10.1.3)
   decides resolvability before Pirbaba is judged.
2. **Loopback saturation.** TCP/file throughput may saturate kernel/hardware
   and hide user-space overhead. Mitigation: CPU/byte and small-chunk rows are
   co-headlines, not footnotes (§4.7, §8.2).
3. **API shape vs implementation.** A missing `pread`/`writev`/buffered layer
   will show up as a "language" gap. Mitigation: class A vs B separation and
   explicit API-shape delta reporting (§4.6); the fix may be an API slice, not
   an optimisation.
4. **Runtime unknowns.** If v2 Pirbaba has a GC, scheduler, or allocator whose
   behaviour under §4.9 concurrency is uncharacterised, tail latency may
   dominate. That is a finding this slice is designed to produce, with
   attribution, not a reason to shrink the workload.
5. **Comparator drift.** Rust/Go/C versions move; rows are comparable only
   within a session (§2.5). Version bumps trigger re-baselining, not
   cross-session ratio quotes.
6. **Open:** does v2 expose a raw syscall escape hatch (D8)? An async runtime
   (class C)? Vectored I/O / `sendfile` (D9)? Buffered I/O with configurable
   capacity (D2)? Each answer changes which rows run; none changes the
   methodology.
7. **Open:** bench machine selection and whether cold-cache rows (§4.2) and
   CPU pinning are permitted there. Until decided, those rows are planned, not
   promised.

---

## 13. Deliverables and done criteria

Deliverables from the implementing slice (not this document):

1. Harness + per-language workload sources per §6.5, reviewable, with identical
   workload names across languages.
2. Harness self-test results (§10.1), including the C-vs-C control.
3. One full session report per §11 with raw data, environment record, syscall
   audit, gate verdicts, and attributions for failures.
4. Regression subset wired per §10.4, or an explicit deferral with reason.

This slice is done when: every §4/§5 row is measured, `NOT RUN` with a named
blocker, or `MISSING` flagged; every §8 gate has a verdict (pass / fail /
indistinguishable / unresolvable, each with data); every failure has an
attribution and follow-up; and no number in the report lacks raw data and an
environment record behind it. Speed itself is not the done criterion — an
honest, repeatable measurement with owned gaps is.
