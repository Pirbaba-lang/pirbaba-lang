# Pirbaba

A programming language where **English = Bangla = Banglish, 1:1:1** —
every keyword, type, builtin, standard-library name, diagnostic and
CLI command exists in all three, with identical meaning.

Design targets, measured at every change (see `BENCH.md`):

- **Fast as C** — native x86-64 code, register allocation, inlining,
  bounds/overflow-check elision where provably safe.
- **Memory-safe as Rust** — ownership, move semantics, borrow
  checking with lifetimes, `Drop`, bounds and overflow traps,
  an `unsafe` gate for raw pointers and syscalls.
- **Compile-time fast as Go** — a single self-hosted binary with its
  own assembler and ELF writer; no external toolchain at use time.


> **Direction change (2026-12-22, owner ruling):** the Pirbaba
> compiler is being rewritten in **Rust** and that Rust compiler is
> the product — "Rust compiler-i product, assembly bad". It lives
> in [`rust/`](rust/) with its own CI
> (`.github/workflows/rust.yml`), differential corpus against the
> released assembly compiler, suite-port measurement, and a
> three-bars bench (`rust/bench/three_bars.sh`: fast as C,
> memory-safe as Rust, compile fast as Go — measured, not claimed).
> The assembly/self-hosted compiler below is **frozen as the
> reference/oracle** until the Rust compiler passes the parity
> gates in [`rust/docs/MIGRATION.md`](rust/docs/MIGRATION.md);
> parity is **not yet reached** and releases still ship the
> assembly compiler.

Current version: **0.13.1** (interim release, 2026-12-22; latest release 0.13.1) (pre-1.0; the 1.0 gate ledger is
`GATE_1_0.md`, the language specification draft is `LANGUAGE.md`).
The installer below fetches the latest published release.

## Install

```sh
curl -fsSL https://raw.githubusercontent.com/Pirbaba-lang/pirbaba-lang/main/install.sh | sh
```

Downloads the latest release, verifies its SHA-256 checksum,
installs to `~/.local/share/pirbaba/<version>`, symlinks
`~/.local/bin/pirbaba`, wires PATH and bash/zsh/fish Tab
completion, and verifies the install by building and running a
Bangla Fibonacci program that uses the standard library. The
compiler finds `std` relative to its own install directory (or
`$PIRBABA_HOME`), so `use std;` works from any directory.
Pin a version with `PIRBABA_VERSION=0.13.1`, or install manually
from the [releases page](https://github.com/Pirbaba-lang/pirbaba-lang/releases):
extract the tarball and put its `pirbaba` binary on your PATH,
keeping the `std/` directory beside it.

## Quick start

```sh
# build the bootstrap seed (hand-written x86-64 assembly, syscalls only)
sh scripts/build-seed.sh pirbabac   # or: make seed

# build the self-hosted compiler with it
./pirbabac compiler/main.prr stage1.s
as stage1.s -o stage1.o && ld stage1.o -o pirbaba

./pirbaba examples/fib_en.prr fib && ./fib; echo $?   # 42
./pirbaba build examples/hello/main.prr hello
./pirbaba run examples/hello/main.prr
```

The same program in Bangla or Banglish compiles identically:
`examples/fib_bn.prr`, `examples/fib_banglish.prr`.

After the one-time bootstrap, `pirbaba` compiles itself with no
external assembler or linker: stage2 and stage3 are byte-identical
(ELF and assembly), verified in the test suite.

## The language

- Functions, `let`/`mut`, `if`/`else`, `while`, `for`, `loop`,
  `break`/`continue`, `defer`, pattern matching with guards and
  or-patterns, `let`-`else`, hygienic macros (macro-introduced
  locals gensym-renamed, arguments caller-scoped), `const` items
  and `const fn`. Std iterators are generic over `Item` with lazy
  `map`/`filter` adapters and method chaining
  (`iter.map(f).filter(p).fold(init, g)` / `.count()` /
  `.collect()`), trilingual like everything else.
- Types: `i8`–`i64`, `u8`–`u64`, `usize`/`isize`, `f32`/`f64`,
  `bool`, `char` (Unicode), `&str`, `String`, tuples, arrays,
  slices `&[T]`, structs (with `priv` fields), enums,
  `Option<T>`, `Result<T, E>` with `?`, SIMD `i64x4`/`f64x2`.
- Generics with monomorphization, const generics, traits with
  associated types (including GATs), supertraits, generic methods,
  `dyn` trait objects, closures with by-copy/by-reference/move
  capture, higher-ranked trait bounds.
- Ownership and borrowing: move semantics, partial moves,
  shared-XOR-mutable borrows, NLL/CFG loan liveness, lifetimes and
  outlives bounds, `Drop`, panic unwinding with `catch_unwind`,
  derived `Send`/`Sync`/`Unpin`, `Pin`, variance markers,
  drop check. The soundness contract and its explicit non-claims
  are in `SOUNDNESS.md`.
- Stackless `async`/`await` with a poll/waker executor, task
  spawn/cancel (deep), `select2`–`select4`, timers.
- Threads, atomics, futex mutex, bounded MPMC channel.
- `unsafe` blocks/functions, raw pointers `*mut T`/`*const T`,
  FFI (`extern "C"` import/export, generated C headers).
- Attributes and derive (`Clone`, `PartialEq`, `Debug`, …), `cfg`.

Every surface above is trilingual. Example spellings:
`fn`/`kaj`/`কাজ`, `let`/`dhoro`/`ধরো`, `return`/`ferot`/`ফেরত`,
`if`/`jodi`/`যদি`, `struct`/`kathamo`/`কাঠামো`,
`trait`/`gun`/`গুণ`, `match`/`milao`/`মেলাও`,
`async`/`ekshathe`/`একসাথে`, `await`/`opekkha`/`অপেক্ষা`.

## Standard library

`use std;` (or one module: `use vec;`, `use std::vec;`).
Modules in `std/`, all public names trilingual 1:1:1:

| Module | Contents |
|---|---|
| `alloc` | free-list + chunk allocator over `brk` |
| `io` | print/println (i64, f64, str), parse |
| `vec`, `map`, `string`, `box` | `Vec<T>`, `Map<K,V>`, `String` (UTF-8), `Box` |
| `file` | read/write/exists/remove |
| `thread` | threads, atomics, mutex, channel |
| `net` | TCP/UDP (IPv4 + IPv6), DNS A/AAAA, TLS client |
| `crypto`, `x509`, `tls` | TLS 1.3 + TLS 1.2 client core (internal) |
| `safety` | `Pin`, `PhantomData`, `Cell` |

The TLS client is native and verified: TLS 1.3 (AES-128/256-GCM,
ChaCha20-Poly1305; x25519/secp256r1/secp384r1/x448;
HelloRetryRequest; PSK resumption; client certificates; OCSP
stapling) and TLS 1.2 (six ECDHE AEAD suites), X.509 chain,
hostname and validity verification against the system or an
explicit CA bundle, fail-closed. One `TlsClient` type carries
options, session resumption and client-certificate state:
`tls_connect`, `tls_connect_ca`, `tls_connect_host`,
`tls_connect_host_ca`, `tls_connect6`, `tls_connect6_ca`,
`tls_send`, `tls_recv`, `tls_close`, `tls_dispose`, plus
session/OCSP/negotiation accessors. Details: `docs/TLS.md`,
`std/README.md`.

## Toolchain

One binary, trilingual CLI (`build`/`banao`/`বানাও`, …):

- `build`, `run`, `test`, `check`, `fmt`, `lint`, `doc`, `header`
- `lsp` — language server (diagnostics, hover, completion);
  VS Code extension in `editors/vscode/`
- `miri` — UB-checking interpreter for a language subset
- `completions install` (`puron bosao` / `পূরণ বসাও`) — installs
  bash/zsh/fish Tab completion for every subcommand (all three
  languages), flags and `.prr` files, and wires your shell rc file;
  `completions bash|zsh|fish` prints the script instead. Copies
  also ship in `completions/`.
- Targets: Linux x86-64 ELF (full language); ARM64 assembly,
  WebAssembly, Windows PE and macOS Mach-O (subset, see limits)
- `--debug` DWARF5, build cache, `--obj`/`--link` with an own
  ET_REL linker

## Packages

`pirbaba.toml` manifest with dependencies (semver requirements or
path dependencies), a lockfile with SHA-256 pins, vendoring, and
local or HTTP(S) registries: `add`, `fetch`, `publish`, `update`,
`yank`, `owners`, `inspect`, `extract`, `keygen`. Libraries can
publish **prebuilt binary artifacts** (`.prlib`) for
x86_64-linux-elf (linked directly by consumers, no library-source
recompilation), aarch64-linux (asm), wasm32, x86_64-windows (DLL)
and x86_64-macos (dylib); subset-ineligible targets are skipped
with a note. Artifacts and packages are signed with Ed25519
(`--sign-seed`/`PIRBABA_ED25519_SEED`, verified against
`--verify-pubkey`/`PIRBABA_ED25519_PUBKEY`; legacy HMAC still
accepted), pinned in the lockfile per target, with source
fallback on mismatch. Design: `docs/BINARY_PACKAGES.md`.

## Repository layout

```
compiler/   self-hosted compiler (Pirbaba): main.prr splices the
            named modules (lexer via decls, borrow, codegen, cli,
            registry, prebuilt, miri, targets, ...); see
            compiler/README.md for the module map
compiler/seed/  stage0 bootstrap compiler (hand-written x86-64
            assembly modules, included by seed/main.s)
std/        standard library (Pirbaba)
examples/   trilingual example programs
tests/      conformance suite (sh tests/run.sh)
bench/      benchmarks vs gcc -O2 (sh bench/bench.sh)
docs/       guides (EN/BN/Banglish), TLS, binary packages, design papers
editors/    VS Code extension
scripts/    release packaging
```

## Verification

```sh
sh tests/run.sh          # full suite: both compilers, trilingual
                         # cases, reject/trap cases, bootstrap
                         # stage2 == stage3, fuzz gate, registry,
                         # TLS interop, prebuilt packages
sh tests/conformance.sh  # suite + deep fuzz + surface checks
sh bench/bench.sh        # speed/compile-time vs gcc -O2
```

Measured numbers, including where Pirbaba is still slower, are in
`BENCH.md`. Claims are median-based; per-bench crossings above
1.00× under VM noise are recorded, not hidden.

## Honest limits

Pre-1.0. The specification (`LANGUAGE.md`) and stability policy
(`STABILITY.md`) are drafts awaiting owner ratification. The
borrow checker is CFG/Polonius-style with a machine-checked finite
model, not a machine-checked proof of the compiler. ARM64,
Windows and macOS targets are subset backends: ARM64 is
assemble/link/disassemble-verified (never executed, no qemu),
PE/Mach-O code bytes are host-executed with the OS exit stubbed,
but none is run on real ARM/Windows/macOS systems. The registry
has sparse-index/search/info with description/license metadata,
but no download counts, features, workspaces or account system. TLS has no
early data, revocation fetching, or CT/Ed25519 certificates.
TLS/Ed25519/RSA/ECDSA private-key paths are source-level
fixed-iteration/arithmetic-select hardened with timing/source-audit
tests, but that is not a machine-checked side-channel proof:
compiler-generated branches, division/modulo timing, cache, power/EM
and speculation remain residual risks. The registry is not
crates.io-compatible. Full ledger: `GATE_1_0.md`.

## Documentation

- `docs/guide/en.md`, `docs/guide/bn.md`, `docs/guide/banglish.md`
- `LANGUAGE.md` — language specification draft
- `std/README.md` — standard library reference
- `SOUNDNESS.md`, `STABILITY.md`, `GATE_1_0.md`, `BENCH.md`
- `docs/design/` — design papers
- `docs/LINGUIST.md` — GitHub Linguist eligibility: measured state
  and the legitimate path to GitHub showing "Pirbaba" for `.prr`
- Examples: https://github.com/Pirbaba-lang/pirbaba-examples ·
  Grammar: https://github.com/Pirbaba-lang/language-pirbaba ·
  Contributing: `CONTRIBUTING.md`

## Licence

MIT — see `LICENSE`.
