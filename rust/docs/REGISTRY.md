# Registry client core (Rust)

`rust/src/registry.rs` is the registry + prebuilt-library core for the
Rust compiler. It is compatible with the shipped assembly compiler
(`compiler/registry.prr`, `compiler/prebuilt.prr`,
`compiler/ed25519.prr`, `std/prlib.prr`, `docs/BINARY_PACKAGES.md`):
same manifest/lock/index/meta formats, same signing messages, same
requirement semantics, same `.prlib` container, same selection reason
codes, same trilingual command spellings.

It performs **no I/O**. That split is deliberate: everything that can
be decided from bytes alone is real and tested here; everything that
touches a disk, a socket, DNS or TLS is modelled as data for the
caller (the future CLI seat) to execute.

## What is real

- **Manifest** (`pirbaba.toml`): `[package]`
  name/version/entry/description/license, `[registry] path`,
  `[dependencies]` with caret-default requirements or inline
  `{ version = …, path = … }` tables. Unknown keys are retained, not
  dropped. Publish gate: valid name/version, entry `src/lib.prr`.
- **Lockfile** (`pirbaba.lock`, version 1): parse + byte-compatible
  render, including native `prebuilt_*` pins and per-target
  `prebuilt_<target>_*` pins, bare-HMAC signature normalization,
  unknown-key retention on parse.
- **Version requirements**: `*`, bare/`^` (with the 0.x caret rules),
  `~`, `=`, `>`, `>=`, `<`, `<=` — `reg_satisfies` semantics. No comma
  conjunctions exist in the shipped registry; several requirements on
  one package conjoin at resolution.
- **Sparse index / search lines / package meta**: parse + render,
  including `prlib.<target>.*` meta with the shipped malformed-group
  rejection (fields without a checksum, bad forms, abi ≠ 1).
- **Owners**: list parse/render (newline/comma), client-side
  authorization, add/remove rules (first owner must be yourself, last
  owner cannot be removed).
- **Resolution step**: highest non-yanked version satisfying every
  requirement, one version per name. Transitive expansion is the
  caller's iterate-to-fixpoint loop, as in `reg_resolve`.
- **Tree checksum**: sorted publishable files only
  (`.prr/.toml/.md/.txt/LICENSE`), skipped names (`vendor`,
  `prebuilt`, sidecars, …) excluded at any depth, so adding a
  `.prlib` never changes the source checksum.
- **Checksum/signature verification**: SHA-256, SHA-512 and
  HMAC-SHA256 implemented in pure safe Rust (constants transcribed
  from `std/crypto.prr`); Ed25519 **verify** implemented in pure safe
  Rust (field arithmetic mod 2^255−19, affine Edwards points).
  Strictness matches `compiler/ed25519.prr`: cofactorless equation,
  S < L, canonical encodings, x = 0 with sign bit rejected,
  small-order A/R rejected. Signing messages are byte-identical:
  `pirbaba-package-v1\n…` and `pirbaba-prlib-v1\n…`. HMAC signing is
  provided; Ed25519 signing is not (seed handling belongs to the
  CLI/keygen layer; a verify-only core cannot leak a seed it never
  holds). A configured trusted Ed25519 pubkey must match the embedded
  one; without it, verification is trust-on-first-use against registry
  metadata, and the API says so (`Verified { trusted: false }`).
- **`.prlib` parse/verify/pack/select**: format v1 header, section
  table, footer SHA-256 verified before any section is trusted,
  META identity + per-section checksums, SYMS records with
  package/source-bound mangling (`fn___pir_pkg_<pkg>_<srchash8>__…`),
  OBJ magic per target, size caps, overlap/reserved/unknown-kind
  rejection. Packing is deterministic and re-parsed before bytes are
  returned. Selection mirrors `prl_select`/`prl_verify_pin`, including
  reason codes 1–8, signature failure as a hard error (reason 9),
  lock-pin mismatch as fallback on auto build and hard error on
  explicit fetch, and the unsigned/unverified/verified reporting
  state. Nothing is ever executed or loaded.
- **Request construction**: publish (meta → files → prebuilt files →
  `complete`), add-prebuilt/sign-later (`prebuilt-meta` → artifacts →
  `prebuilt-complete`, with immutability checks against current
  meta), yank/unyank, owners get/put, index/search/meta/files/file
  GETs — as `HttpRequest` values with shipped wire serialization
  (including plain HTTP's literal `Host: registry` quirk), auth
  headers, and token redaction in `Debug`. Local publish/yank/owners
  are `LocalAction` file plans with immutable-file markers. Publish
  plans refuse to advertise a meta checksum the files do not produce.
- **Response parsing**: status, `Content-Length` required in effect
  (chunked rejected), body truncation to the declared length.
- **Trilingual names**: registry commands and flags in
  English/Banglish/Bangla 1:1:1, lookup by any spelling, prebuilt
  policy values (`auto|never|always`, `nije|kokhono_na|shobshomoy`,
  `নিজে|কখনো_না|সবসময়`).

## What is modelled, not implemented

- **Transport**: no sockets, DNS or TLS here. `Transport` is a trait
  the caller implements; a production implementation must do HTTPS
  with certificate + hostname verification always on, no redirects,
  and must never put the token in a URL/argv/log. Plain HTTP is
  localhost/dotted-IPv4 only, matching the shipped client.
- **Filesystem execution**: local plans and vendor/fetch staging
  (`.pirbaba-http-cache/`, checksum stamps, re-vendoring) are the
  caller's job. This core decides; it does not write.
- **Hosted registry writes**: the hosted base
  `https://pirbaba-lang.github.io/pirbaba-registry` is static hosting.
  Reads are HTTPS GETs under that prefix and work through the model
  above; `PUT` publish/yank/owners need a registry server implementing
  the endpoints, or a git push to the hosting repository. The request
  plans are correct for a server; they do not make static hosting
  writable.
- **CLI wiring**: `add/fetch/publish/update/yank/unyank/owners/
  search/info/inspect/extract/keygen` dispatch, help text, env/flag
  plumbing and diagnostics are not in this seat. Location precedence
  (flag > manifest > `PIRBABA_REGISTRY` > `.pirbaba-registry`) is
  provided as a pure function; reading the environment is the
  caller's.
- **Ed25519 signing / keygen**: verify only, by design (above).

## Deliberate divergences from the shipped compiler

- **Parse is wider than select for `.prlib`.** `parse_prlib` accepts
  the full format v1 (optional GENERIC_SRC/LICENSE/SIG sections,
  files up to 16 MiB) so artifacts stay inspectable;
  `select_prebuilt` enforces the shipped consumer profile (exactly
  four sections, flags 0, ≤ 4 MiB, runtime 1, exact
  target/ABI/compiler/name/version/source binding) so selection never
  promises what the shipped compiler would refuse.
- **Compiler version is a parameter**, not hardcoded `0.13.1` as in
  `prl_verify_t`/`reg_prl_append_meta`. `SHIPPED_COMPILER_VERSION`
  records today's value.
- **Stricter where the shipped parser is lax**: duplicate lock
  packages, unsafe relative paths in files lists, non-sorted/duplicate
  META keys, SYMS mangling not bound to the package/source, reserved
  header/table bytes, and section overlaps are errors here. Honest
  artifacts and registries are unaffected.
- **Unknown fields are retained** (`extra` maps) instead of silently
  ignored, but lock rendering emits only known keys, so an older
  compiler reading a newer lock still degrades to source builds.
- Manifest string escapes (`\"`, `\\`, `\n`, `\t`, `\r`) and
  top-level `name`/`version`/`entry` are accepted as a safe superset.

## Security notes

- A `.prlib` is native code that will run with the consumer's
  privileges and is not re-checked by the consumer's compiler.
  Mitigations, in order: footer + per-section checksums, lock pinning
  of the whole-file checksum, source-checksum binding, external
  signature metadata (signed/unsigned artifact bytes are identical),
  exact target/ABI/compiler match, and `--prebuilt=never` always
  available. First resolve is trust-on-first-use against registry
  metadata — say so to users, do not oversell it.
- Signature failure is never a fallback. Corruption is not absence.
- HMAC is a shared secret: anyone with the key can forge, and there
  is no key distribution or revocation. Ed25519 with a configured
  trusted pubkey is the preferred form.
- Ed25519 verification here is over public inputs and is **not**
  constant-time; it must not be reused on a signing path. The field
  code is small and auditable rather than fast (affine points, an
  inversion per addition) — verification is not a hot path.
- Tokens travel only in the `Authorization` header, are validated
  against a header-injection-proof charset, are redacted in `Debug`,
  and plain-HTTP use is detectable via `token_over_plaintext` so the
  CLI can warn. Local-directory owner enforcement is cooperative
  only; filesystem access is the real boundary there.

## Limits

- No multi-version dependency graph, features, workspaces, build
  scripts, download counts or account system — same as shipped.
- Non-native artifacts (aarch64 asm, wasm module, Windows DLL, macOS
  dylib) are parsed/verified/selected for copy-or-extract; only the
  native target is linked, and non-native artifacts are not
  run-verified on real hardware by this core.
- Caps mirror the shipped compiler: 64 lock packages, 256 index
  entries/requirements, 1024 package files, 4 MiB per source file,
  2048 SYMS records, section caps per kind.
