# Pirbaba 1.0 gate audit (step33)

Verdict: **NOT_READY** for 1.0. This file is the honest gate ledger:
what was measured, what was fixed in step32-33, and what still blocks a
1.0 claim. Passing tests is evidence, not a 1.0 claim.

## Ripgrep dogfood R1-R14 (2026-12-20)

Fixed in both compilers, trilingual, with regression tests:
R8 constant-left comparison assembler error (located asm error),
R7 runtime bitwise/shift, R1 readdir, R5 stat/lstat, R4 argv
strings, R2 std regex, R3 mmap + chunked reader, R6 `static mut`
i64/bool unsafe-access globals, R9 original `file:line:col`
diagnostics with snippet, R10 reserved-identifier diagnostic,
R11 signal ignore/default (SIGPIPE), R12 symlink d_type +
lstat/dev/ino (via R1/R5 fs slice), R13 memchr word-at-a-time
scan (not SIMD), R14 leftmost-first regex span + lazy quantifiers
(no capture groups). Still missing, honestly: runtime `&&`/`||`,
compound assignment, integer bitwise-not, regex captures, SIMD
byte scan, signal handlers (ignore/default only), SQLite, GUI.
Verdict remains NOT_READY.

## Measured at step33

- Full suite `sh tests/run.sh`: see BENCH.md step33 entry for the
  count from the final run of this step (positive EN/BN/Banglish,
  reject + runtime-trap in both compilers, bootstrap
  stage2 == stage3 byte-identical asm + ELF, CLI/targets/LSP,
  bounded fuzz).
- Conformance: `sh tests/conformance.sh` = full suite + deep
  deterministic fuzz sweep + release-surface consistency checks.
- Bench: median-of-3 full runs vs gcc -O2 recorded in BENCH.md
  step33; compile time measured the same way.
- Bootstrap: stage0 assembly seed builds stage1; stage1 compiles
  itself, stage2 == stage3 byte-identical (asm and ELF), in suite.

## Fixed in step33 (gap-fix)

- `&bool`/`&mut bool` in both compilers: locals, bool struct
  fields, params, elided/explicit-lifetime returns, shared copy,
  `&mut` move, deref/assign, NLL/release, inline-marked params,
  `ref_addr`; EN/BN/Banglish cases + reject cases. Generic `&T`
  with T=bool resolves in type position; `&Self` for bool impls
  and `&bool`->`&dyn` coercion are not claimed.
- Std net: blocking TCP/IPv4 (`std/net.prr`), trilingual API,
  ephemeral-port loopback cases in all three languages.
  Limits at step33: no DNS/TLS/UDP/async (UDP/DNS/TLS-wire
  landed step47 slice B, below), public fd fields.
- `fmt` is now a brace-depth reindenter (string/comment-aware,
  idempotent, `--check` after `--write` in suite).
- Mutex owner enforcement: owner tid word; non-owner unlock and
  owner relock return false (was: not prevented / deadlock).
  Fields remain public/forgable, so this is a check, not a proof.

## Fixed in step47 slice B (std net DNS/UDP/TLS-wire)

- UDP (`UdpSocket`/`ইউডিপি_সকেট`/`udp_soket`): bind/port/
  connect/send_to/send_to_bytes/recv_from/send/send_bytes/
  recv/set_timeout_ms/close, priv fd, Drop, trilingual;
  loopback cases `tests/cases/net_{en,bn,banglish}.prr`
  (stage0 glob + stage1 + single-binary lists). Sandbox
  sendto-EPERM fallback: temporary connect+send+disconnect
  on the same fd, original port re-bound.
- DNS A-record over UDP: query builder, compression-aware
  response parser (id/rcode checked, CNAME skipped),
  response builder for fake servers, resolver via first
  IPv4 nameserver in /etc/resolv.conf or explicit server
  (700 ms timeout, 2 attempts); fake-server thread loopback
  in the net47 cases. Limits: no AAAA, CNAME chasing, TCP
  retry, search domains, caching, DNSSEC.
- TLS (step49): native verified TLS 1.3 client in std +
  registry HTTPS, one cipher suite
  (TLS_CHACHA20_POLY1305_SHA256 + X25519), RSA-PSS/ECDSA
  CertificateVerify, X.509 chain/hostname/validity vs
  system or explicit CA bundle. Limits: no TLS 1.2,
  HelloRetryRequest, PSK/resumption, client certificates,
  revocation, IPv6; crypto is verify-only and not
  side-channel hardened. Widening (AES-GCM suites, more
  groups) or deferring in writing is a 1.0-scope decision
  for the owner.
- Compiler capacity fix (blocks std): stage0 fn-indexed side
  tables were 512 entries; std fn count passed 512 and writes
  corrupted adjacent tables (`use std` + generics failed
  stage0). Bumped to 1024 in compiler/seed/ only; stage1
  already handled >512 fns, bootstrap stage2==stage3 held.

## Fixed in step32

- `break`/`continue` (`thamo`/`থামো`, `choluk`/`চলুক`) in the main
  x86-64 language, both compilers — was the first §12 freeze gap
  (previously target-subset only). Nested loops, outside-loop
  trilingual reject, EN/BN/Banglish cases in suite.
- Conformance suite `tests/conformance.sh` (above).
- Release tarball now ships `LANGUAGE.md`, `STABILITY.md` and this
  gate file (previously the spec/policy did not ship).
- `LANGUAGE.md`/`STABILITY.md`/`README.md` brought current with
  steps 30-32 (they still described step29/399 tests).

## Blockers still open (why NOT_READY)

Owner decisions (cannot be closed by code):
1. `LANGUAGE.md` + `STABILITY.md` ratification by the project owner.
   Until ratified they are drafts; 1.0 freezes them.
2. §12 freeze gaps: each closed by a step or explicitly deferred
   by the owner at 1.0. Remaining after step39 (generic methods,
   associated types, supertraits, enum + generic impls landed
   both compilers, 660 tests) include: closure capture
   scalar by-copy only. (Async cancellation/select landed
   step47: cancel_task + select2 both compilers; step48 deep
   cancellation + select3/select4 + drop-cancel. Package registry landed
   step43: local-directory registry, deps/lockfile/sha256/vendor
   fetch, trilingual add/fetch/publish/update, 723 tests; step47
   adds plain-HTTP registry (raw TCP, documented endpoints,
   loopback-tested), HMAC-SHA256 signing, yank/unyank,
   trilingual. Step48 adds HTTPS (verified TLS, token off
   argv), bearer-token auth and
   per-package owners (claim on first publish, non-owner
   publish/yank/owners edits refused, local + HTTP(S)),
   trilingual; step49 replaces the curl transport with the
   native TLS 1.3 client (one suite, DNS A, hostname
   verification); limits: plain HTTP no DNS beyond
   localhost/dotted IPv4, no account
   system, not crates.io, shared-secret HMAC only; limits in
   LANGUAGE.md §9. Stackless async landed step42: poll/waker
   executor + heap state machines both compilers; limits in
   LANGUAGE.md §8a. Async cancellation/select landed step47, deep + N-way
   step48: cancel_task/select2/select3/select4 trilingual both
   compilers, cancelled block_on/await yields -1, cancellation
   propagates to the awaited spawned child / select arms,
   losers deep-cancelled, dropping a Future/Task let local
   cancels (forget detaches); limits in LANGUAGE.md §8a. Raw pointers
   landed step41: *mut/*const
   both compilers, unsafe-only deref/arith/cast, 700 tests;
   limits in LANGUAGE.md §2. Float landed step38:
   f64/doshomik64/দশমিক৬৪ both compilers; limits in LANGUAGE.md §2.)
   (Private fields landed step35, file granularity only; Drop +
   allocator free/reuse landed step36, limits in LANGUAGE.md §4/§7.)

Safety proof gaps (measured target, not yet proof):
3. Borrow/move checking: CFG snapshot/join (step37), structured
   CFG loan liveness + disjoint top-level field borrows +
   conditional-move runtime drop flag + SOUNDNESS.md conformance
   contract (step44; trilingual step44 cases + 4 new rejects,
   both compilers). Step46d adds origin subset/outlives solving,
   fuller lifetimes (struct/enum/generic, where bounds, &self
   elision), variance, derived Send/Sync/Unpin, Pin and drop
   check (trilingual step46d cases + 11 new rejects, both
   compilers; SOUNDNESS.md §7). Step48 slice A adds an executable
   exhaustive finite model checker for the abstract origin
   subset/outlives/loan-liveness rules (trilingual `polonius`
   cases compiled by both compilers, in conformance;
   SOUNDNESS.md §8). Still not a proof: the finite model checker
   is not connected to either compiler implementation (no facts
   extracted, no refinement argument), not full Polonius,
   conservative textual fallback cases, holder targets cap at 4,
   partial mask top-level only, parameter/temporary conditional
   move can still leak.
4. Owner forge via fields is closed (step35): std owner fields are
   `priv`, literal/read/write/borrow from another file is a
   trilingual compile error in both compilers. Remaining bridges:
   `thread_wrap(ctl)` wraps a raw thread handle, and unsafe code
   forges by design. Privacy is file-granularity, no friend form.
5. Allocator reuses freed blocks (step36 free-list + chunk, header
   16 B/block, no splitting/coalescing); detach leaks thread
   stack/control; closure env/task memory never freed; Channel
   drop closes but leaks the buffer; Vec/Map elements not dropped.

Targets:
6. ARM64 assemble/link/disassemble-verified only (no qemu run,
   never executed); Windows PE and macOS Mach-O structure parsed
   and generated x86-64 code bytes host-executed with
   ExitProcess/exit stubbed (tests/target_verify.py), still not
   run on those OSes (no wine/macOS); all four targets are a
   subset (no struct/enum/string/std/unsafe/borrow checking).

Speed/compile:
7. Geomean vs gcc -O2 is at/below 1.00x on median-of-3 (BENCH.md),
   but single runs still cross 1.00 on individual benches under VM
   noise; "fast as C" is a measured median claim, not per-run.
   Compile time is ~10x faster than gcc -O2 on fib; stage1
   self-compile is hundreds of ms (compiler size), recorded.

## Ready list (already true, with evidence)

- Trilingual 1:1:1 surface: keywords/types/builtins/std names/CLI/
  diagnostics in EN/BN/Banglish, tested in all three.
- Self-hosting bootstrap with byte-identical stage2 == stage3.
- Single binary, own assembler/ELF, no as/ld needed to use it.
- Safety checks in both compilers: type/mut/borrow/move/bounds/
  overflow/div0 traps (exit 101), unsafe gate, trilingual
  diagnostics (exit 1), fuzz gate (compiler exits 0/1 only).
- Generics, traits + dyn, closures, async, threads/atomics/mutex/
  channel, core std, LSP, ARM64/Wasm/Windows/macOS subset targets.
- FFI C interop (step47 slice D): `extern "C"` import (unsafe to
  call) + exported Pirbaba fn callable from C, SysV thunk ABI
  (scalar/pointer/bool/f64/f32/narrow/`&str` ptr+len), `--link`
  object/archive/shared + manifest `link`, `--obj`, C header
  generation `header|shironam|শিরোনাম`, both compilers,
  EN/BN/Banglish exit-42 tests in suite (1002 passed). Limits:
  no bindgen, no struct-by-value/varargs/other ABI, header
  scans one file, FFI builds need `cc` (own ELF writer cannot
  link undefined symbols), no FFI in target subsets, trap/panic
  in an export exits 101 instead of unwinding into C.
- Releases v0.4.0/v0.5.0/v0.6.0/v0.7.0/v0.8.0/v0.9.0/v0.10.0/v0.10.1/v0.11.0 with tarball + SHA256SUMS read-back.
- Tooling (step47 slice E): per-function DWARF5 debug info
  (`build --debug`, ELF sections + asm directives, readelf/
  objdump-verified in suite), whole-program sha256 build cache
  in `.pirbaba-cache` (hit byte-identical, dep change misses,
  `--no-cache` opt-out), `lint` with five checks and
  `--deny-warnings`, `doc` extracting `///` + signatures to
  Markdown/HTML — all trilingual 1:1:1. Honest limits: debug
  is per-function only (no variables/types/statement rows,
  entry file only), cache is whole-program (no per-module
  reuse/eviction/locking), lint is textual/name-based, doc is
  single-file. None of these close the 1.0 blockers above.

## 1.0 exit criteria

1. Owner ratifies LANGUAGE.md + STABILITY.md; §12 gaps each closed
   or formally deferred in writing.
2. `sh tests/conformance.sh` green on the release commit, deep fuzz
   zero bad.
3. Bench median-of-3 geomean <= 1.00x vs gcc -O2, compile time
   recorded, gaps named in release notes if any bench > 1.00.
4. Release tarball + SHA256SUMS verified by download read-back;
   binary reports version in all three languages.
5. Safety limits above either closed or stated in the 1.0 notes as
   known limits — no "as safe as Rust" claim beyond evidence.

## Step50 TLS + step51 binary libraries (2026-12-19)

- TLS complete slice: TLS 1.3 AES-GCM/ChaCha, four groups,
  HRR, PSK resumption, client certs, OCSP stapling, IPv6;
  TLS 1.2 six ECDHE AEAD suites EMS-required. OpenSSL
  interop 25/25 stage0 client + 25/25 stage1 client.
  Limits: no early data, no revocation fetching (stapled
  OCSP/CRL helpers only), no CT/policy/Ed25519 certs,
  private-key ops not constant-time, ALPN fixed http/1.1.
- Binary reusable libraries Phase A: .prlib publish/
  download, checksum/ABI/target/source/compiler verify,
  source fallback, no library-source rebuild on match.
  Limits then: eligible scalar/&str/ref fn surface only,
  needs cc, stage0 source-only, x86_64-linux-elf ABI1 only,
  no lockfile prebuilt fields or artifact signature yet.
- 1.0 verdict remains NOT_READY (spec ratification owed).

## Step52 binary Phase B (2026-12-19)

- Own ET_REL emitter + linker: `--obj`/`.o` and `--link *.o`
  (incl. prebuilt OBJ) need no `cc`; duplicate/unresolved/
  malformed objects are clean trilingual linker errors.
  `cc` remains for extern-C executable links, manifest
  `link`, archive/shared/cc-flag inputs.
- Generics/struct/enum/trait prebuilt: definitions and
  generic/inline/const/macro templates verbatim in IFACE
  (consumer-side monomorphization); concrete fn + concrete
  impl-method bodies in OBJ behind internal-ABI decl
  wrappers. Extern/decl/mod and private-template-reference
  packages are source-only (honest publish error).
- Lockfile pins prebuilt target/abi/whole-file checksum/
  signature/compiler; artifact HMAC-SHA256 signature is
  external metadata (sidecar / HTTP prlib.* meta / lock),
  shared-secret only, trust-on-first-use.
- HTTP registry prebuilt publish/download/add-to-existing/
  sign-later tested end to end (loopback fixture).
- Limits: stage0 source-only, x86_64-linux-elf ABI1 only,
  templates still compile consumer-side, registry is not
  crates.io, HMAC is not public-key signing.
- 1.0 verdict remains NOT_READY (spec ratification owed).

## Step53 professional naming (2026-12-19)

- Std modules: `net` (TCP/UDP/DNS/TLS client), `tls`,
  `crypto`, `x509` — numbered slice files folded in, no
  opt-in module, one `TlsClient` (options/session/
  client-cert/OCSP on the same type, `tls_close` keeps
  ctx, `tls_dispose` frees), public `tls_*` 1:1:1.
- Whole-repo audit: numbered/step test, reject, runtime
  and design files renamed by feature; design papers in
  `docs/design/`; README rewritten as current-state
  documentation; step references removed from public
  surface and code comments (this ledger and BENCH.md
  keep the historical record).
- Behavior fix found by the merge: `dns_resolve_a`/
  `dns_resolve_aaaa` resolve `localhost` locally.
- Suite 1194/1194, stage2==stage3 byte-identical.
- 1.0 verdict remains NOT_READY (spec ratification owed).

## Prebuilt multi-target + Ed25519 signing (2026-12-19)

- `publish --prebuilt` stores one `.prlib` per eligible target:
  x86_64-linux-elf (native ET_REL, consumer-linked, no library
  source recompilation), aarch64-linux (ARM64 asm text),
  wasm32 (module exporting every fn), x86_64-windows (PE32+
  DLL), x86_64-macos (Mach-O dylib). Non-native artifacts are
  subset-backend library code (`build --target-lib` trilingual);
  subset-ineligible libraries publish native only with per-target
  skip notes. `extract` writes the OBJ section; `inspect` is
  target-aware.
- Ed25519 public-key signing for packages and artifacts:
  `keygen` trilingual, seed via `--sign-seed`/
  `PIRBABA_ED25519_SEED`, trusted pubkey via `--verify-pubkey`/
  `PIRBABA_ED25519_PUBKEY`, full form
  `ed25519:<pubhex>:<sighex>` in sidecar/HTTP meta/lock;
  legacy HMAC accepted, bare HMAC normalized. Wrong trusted
  pubkey and tampered sidecar reject.
- Per-target lock pins (`prebuilt_<target>_target/abi/checksum/
  signature/compiler`), probe/copy on native fallback,
  `--prebuilt=never` copies none, local+HTTP
  add-prebuilt-to-existing and sign-later per target with
  per-target immutability in the HTTP fixture.
- Suite 1221/1221, stage2==stage3 byte-identical. Bench
  geomean stage0 0.856x / stage1 0.875x vs gcc -O2
  (median-of-21; per-bench crossings disclosed in BENCH.md).
- Limits: non-native not run-verified on real ARM/Windows/
  macOS hardware; DLL/dylib unsigned, no code signature/
  relocations/unwind; Ed25519 not constant-time; templates
  still compile consumer-side; stage0 source-only; registry
  is not crates.io.
- 1.0 verdict remains NOT_READY (spec ratification owed).

## Constant-time crypto hardening (2026-12-19)

- TLS/Ed25519/RSA/ECDSA private-key paths: arithmetic byte
  xor/and (no secret-indexed 256x256 tables), fixed-limb bignum
  compare/iszero/add/sub/Montgomery with arithmetic selects,
  fixed-width RSA private powmod (public-exponent powmod keeps
  public bit-length loop with uniform multiply/select/square),
  EC scalar mul always double+add+select over fixed width,
  X25519/X448 arithmetic cswap, ECDSA fixed 4-attempt RFC 6979
  first-valid select + fixed-scan DER, Ed25519 fixed-limb
  field/scalar conditional-reduction selects and always
  add+double scalar mul.
- `tests/constant_time.sh`: source audit strict wired into
  suite (0 high, 0 med, 5 info, 31 guards ok); timing probe
  standalone report/strict (dudect-style median ratio + Welch t
  on log-times), not in ordinary suite to avoid VM flakiness.
  Suite 1222/1222, stage2==stage3 byte-identical (asm+ELF).
  Timing --quick report: 16/16 ops PASS, LEAK=none WARN=none
  (control ratio 1.006; rsa_pkcs1_sign ratio 1.139 at n=3 is
  noise-level, near threshold -- not proof).
- Bench geomean stage0 0.878x / stage1 0.858x vs gcc -O2
  (median-of-21; per-bench crossings disclosed in BENCH.md).
- Limits: source-level discipline, not a machine-checked
  side-channel proof. Compiler-generated branches,
  division/modulo timing, cache, power/EM, speculation, DER
  public length, and no RSA blinding (signing API has n,d only,
  no e/lambda) remain residual.
- 1.0 verdict remains NOT_READY (spec ratification owed).

## Registry index/search/info + target verification (2026-12-19)

- Sparse index: per-package lines
  `ver yanked sha256:checksum signature|- description...` —
  remote `GET /index/<name>` (description now trailing),
  local `<registry>/.pirbaba-index/<name>` rewritten from the
  version dirs (source of truth) on publish/yank/unyank/
  info/search. Manifest `[package] description`/`license`
  publish metadata (local sidecars excluded from checksum,
  HTTP(S) meta fields).
- `search|khojo|খোঁজো <query>`: name/description substring,
  latest non-yanked version, yanked marked; local scan +
  remote `GET /search/<query>` (fixture implemented; old
  servers without it get an honest error). `info|tottho|তথ্য
  <name>`: description/license/owners + all versions
  ascending with yanked mark, checksum, signed mark.
- Target verification (`tests/target_verify.py`, wired in
  suite): PE32+ parsed (headers/sections/imports), image
  mapped at ImageBase, entry executed on Linux host with
  ExitProcess IAT stubbed (records exit code); Mach-O parsed
  (load commands/LC_MAIN), code executed with only the macOS
  exit-syscall sequence patched to return; ARM64 asm
  clang-assembled + ld.lld-linked, ELF parsed
  (e_machine=183, entry in exec segment, svc present) and
  llvm-objdump disassembled. qemu/wine absent on dev VM
  (apt has no qemu-user candidate); nothing installed.
- Suite 1229/1229, stage2==stage3 byte-identical.
- Limits: still NOT run on real ARM/Windows/macOS hardware
  or OSes — host execution of x86-64 code bytes with OS
  exit stubbed is not a Windows/macOS run, ARM64 is never
  executed. Registry still not crates.io: no download
  counts, categories/keywords, features, workspaces,
  account system/token issuance, or read ACLs.
- 1.0 verdict remains NOT_READY (spec ratification owed).

## Macro hygiene + iterator generic chaining (2026-12-19)

- Macro hygiene, both compilers: macro-introduced `let`/`mut`
  bindings (incl. tuple/struct/variant patterns, let-else),
  match-arm pattern bindings (incl. guards/or-patterns) and
  closure params are gensym-renamed (`__hyg<n>_<name>`) with
  scope-aware use renaming inside the expansion; macro
  parameters/arguments stay caller-scoped, nested macros get
  fresh gensyms, `$param`/strings/comments/field names/path
  segments are not renamed. Capture regression wired
  trilingual: macro defines `tmp`, caller `tmp` unchanged.
  No labels exist in the language, so label hygiene is
  vacuous. Limits: item/fn names and generic params in a
  macro body are not renamed; capitalized bare pattern names
  are treated as unit variants (Bangla bare names as
  bindings); caps 384 bindings / 96 KiB body per expansion.
  Not full Rust hygiene (no syntax-context resolution).
- Iterator generic chaining, std trilingual: generic
  `Item` (`VecIterOf<T>`, `MapIter<I,U>` Item=U,
  `FilterIter<I,T>` Item=T), lazy `map`/`filter` adapters
  (nothing runs until a terminal), method chaining
  `iter.map(...).filter(...).fold/count/collect` on
  RangeIter/VecIter/VecIterOf/MapIter/FilterIter, free
  `iter_map/filter/fold/count/collect` generic over Item.
  Map/filter snapshot-copy the receiver (original iterator
  unchanged); terminals advance the receiver. Language
  support both compilers: generic/projection fn types
  `fn(T) -> U`, `fn(I::Item) -> U`, struct temporary-
  receiver method calls (copy, no write-back), unsafe
  `call_ptr2`/`call_ptr3`/`fn_code`/`fn_env` builtins.
- Limits: lazy map/filter/fold word paths take one-word
  scalar Item/result/accumulator (struct/enum/fn/ref Items
  unsupported there; f64/f32 Vec bits not preserved, so
  excluded from Vec-backed/collect paths). After an
  adapter, `map` is same-type only and `fold` accumulator
  is i64 (2-generic-param limit); type-changing map /
  generic fold after an adapter go through the free
  functions. No free lazy helpers; enum/scalar/ref/dyn
  temporary receivers unsupported. Not full Rust Iterator
  parity (no Iterator trait-default adapters, no
  size_hint/ExactSizeIterator, no by-ref iteration).
- Suite 1257/1257, stage2==stage3 byte-identical.
- 1.0 verdict remains NOT_READY (spec ratification owed).
