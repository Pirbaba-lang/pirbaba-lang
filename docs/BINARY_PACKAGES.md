# Binary packages (`.prlib`) — design

Status: **implemented** (own ET_REL/linker,
generics/struct/enum/trait partition, multi-target artifacts
for x86_64-linux-elf/aarch64-linux/wasm32/x86_64-windows/
x86_64-macos, per-target lockfile pins, external Ed25519
(preferred) or legacy HMAC signatures, HTTP prebuilt
publish/download/add-to-existing/sign-later per target,
`inspect`/`extract`/`keygen`).
This document is the original design; where it differs
from LANGUAGE.md §9 / README, those describe the shipped
behaviour (notably: signature is external metadata, not a
SIG section; templates travel in IFACE, no GENERIC_SRC).
Every "today" claim below was read from `compiler/main.prr`
(compiler version 0.11.0, `VERSION`) and `LANGUAGE.md` §9. Function
names are the real ones, so an implementer can go straight to the code.

Goal: a published package may ship a **prebuilt, reusable library
artifact** (`.prlib`) next to its source. When the consumer's target
and ABI match exactly, the build links the prebuilt object and does
not recompile that package's source. On any mismatch or absence it
falls back to today's source path, unchanged. Source always ships;
`.prlib` is an optimisation and a distribution convenience, never a
replacement for auditable source.

---

## 1. Where we actually are today (the honest baseline)

### 1.1 Packages are source, spliced textually

- Registry (/47/48/49): `[dependencies]` in `pirbaba.toml`,
 resolution picks the highest satisfying version, one version per
 name, transitive (`reg_resolve`, `reg_best_version`,
 `reg_satisfies`). `pirbaba.lock` pins `name`/`version`/`source`/
 `checksum = "sha256:…"`/optional `signature = "hmac-sha256:…"`/
 `dependencies` per `[[package]]` (`reg_write_lock`,
 `reg_parse_lock`). Fetch copies the tree into `vendor/<name>/`
 after checksum verification (`reg_fetch_all`, `reg_copy_tree`,
 `reg_tree_checksum`), stamping `vendor/<name>/.pirbaba-checksum`.
 `build|run|test|check` auto-fetch via `reg_auto` → `reg_ensure`.
- Publish (`reg_publish`) requires library entry `src/lib.prr`,
 refuses an already-published version (versions are immutable),
 copies only allowlisted files — `reg_want_file` accepts `.prr`,
 `.toml`, `.md`, `.txt`, `LICENSE` and nothing else — writes
 `.pirbaba-checksum`, optional `.pirbaba-signature`, `.pirbaba-yanked`,
 `.pirbaba-owners`. Local layout `<registry>/<name>/<version>/`;
 HTTP(S) uses `GET|PUT /packages/<name>/<version>/meta|files|files/<rel>`,
 `PUT …/complete`, `PUT …/yank`, `GET /index/<name>`,
 `GET|PUT /owners/<name>` (`reg_http_publish`, `reg_http_download`,
 `reg_suffix_pkg`, `reg_meta_field`), staging into
 `.pirbaba-http-cache/`. Auth is bearer token + declared user;
 owners are enforced by `reg_owners_authorize`/`reg_owners_claim`.
- Signing is HMAC-SHA256 over `pirbaba-package-v1\n<name>\n<version>\n
 <tree-checksum>\n` (`reg_sig_for`, `reg_hmac_hex`, `reg_sha256_hex`,
 `reg_verify_sig`). Shared secret only; no public-key signatures or
 key distribution (LANGUAGE.md §9 limits). Unsigned packages work
 and are reported unsigned; signed-without-key is reported
 unverified; tamper or wrong key rejects.
- Consumption is **textual splicing**: `mod_expand`/`mod_splice`
 inline the file text of `use <name>;` (candidates 4–9 in
 `mod_splice`: `vendor/<name>/src/lib.prr`, then `vendor/<name>/lib.prr`,
 under the importing dir, cwd, and `<dir>/../../`) into one expanded
 source (≤ 4 MiB, module depth ≤ 16, dedup by dev+inode), tracking
 per-segment file origin (`origin_at`, g490–g494) so `priv` fields
 and file-private items check against the defining file. There is
 no separate compilation, no per-package symbol table, and no
 namespacing: two packages defining `fn helper()` collide in the
 one expanded source. Default visibility is public; `priv` makes an
 item file-private (LANGUAGE.md §8b).

### 1.2 Object output exists, but only whole-program, via `cc`

- Native x86-64 Linux: the compiler emits asm text; output not
 ending `.s` is assembled by the **own assembler + ELF writer**
 (`a_pass`, `a_elf`) into a static `ET_EXEC` at fixed base
 `0x400000` (`4194304 + 176` text start). Labels are resolved to
 absolute addresses (`a_label_addr`, `a_rel32`, `a_target`); there
 is **no symbol table, no relocation section, no `ET_REL` output**,
 and an undefined label is `asm_die`. Sections known to the
 assembler are only `.text`/`.rodata`/`.bss` (`a_directive`).
 The own ELF path therefore **cannot link any prebuilt object
 today** — this is the single biggest missing piece (§9).
- FFI route: if the source has a top-level `extern "C"`
 (`cli_has_extern`), or `--link`/`--obj` is given
 (`cli_is_link_flag`: `--link|--linko|--লিংক`;
 `cli_is_obj_flag`: `--obj|--bostu|--বস্তু`), or the output ends
 `.o`, `main()` emits asm to `<output>.pir.s` and invokes `cc`
 (`cli_cc`: `/usr/bin/cc`, `/bin/cc`, `/usr/local/bin/cc`;
 `--obj`/`.o` ⇒ `cc -c`, link inputs unused). `_start` is
 suppressed and `main` is renamed `__pir_main` (`emit_fn_label`,
 g501+822000 flag). This produces a genuine relocatable `.o` —
 but of the **whole program**: entry file + every spliced module +
 the full runtime block (`__argc`/`__argv`/`__runtime_cells`,
 cleanup/panic machinery `__pir_cleanup_*`, `__pir_panic`,
 `__pir_catch`, `.Ltrap101`, …) emitted unconditionally in `main()`.
 Ordinary Pirbaba functions are local labels `fn_<rawname>`
 (`emit_fn_label`); only `[pub] extern "C"` exports get `.globl`
 raw symbols via `ffi_emit_thunk`. So today's `--obj` output is
 not a reusable library: it duplicates the runtime, exports
 nothing Pirbaba-level, and its `fn_<name>` labels collide across
 packages.
- Other targets (`backend_compile`): `arm64` (asm text), `wasm`
 (module), `windows` (PE32+), `macos` (Mach-O) are a **subset**
 backend — single file, no module splicing, no packages, no FFI,
 not run-verified on Windows/macOS (LANGUAGE.md §9). They cannot
 consume registry packages at all today, prebuilt or source.

### 1.3 Language features that need the body, not just the signature

These are why "link the object, skip the source" cannot be the
whole story:

- **Generics** (fn/struct/enum/methods/impls) are monomorphized
 from templates at the use site; **inline** functions are expanded
 into the caller (with interval specialization); **const fn** and
 **macros** are evaluated/expanded at compile time; **trait
 default methods** and **closures** are synthesized as generated
 source and re-parsed; **derive** generates impls. All of these
 need the defining source present in the consumer's compilation.
- **Struct/enum/trait type definitions** are needed by the consumer
 for layout, field access, `match` exhaustiveness, and `priv`
 checks, even when every function body is prebuilt.
- Internal ABI details a prebuilt body depends on: argument words
 in registers (≤ 6 words x86-64; `&str` and fat values are two
 words, `rax`+`rdx`), struct return via sret pointer in `%r10`,
 `f64`/`f32` handling, enum tag+payload layout, `dyn` vtable
 layout, closure env layout, async state-machine layout, the
 defer/Drop cleanup-node protocol (`__pir_cleanup_push/remove`),
 panic-unwind handler protocol (`__pir_catch`, `__pir_panic`),
 and the runtime-cell indices (`runtime_cell`). None of this is
 versioned today; it changes whenever the compiler changes.

Conclusion: `.prlib` v1 must (a) carry an interface the consumer
can type-check against, (b) restrict prebuilt eligibility to items
whose bodies are not needed at the use site, with source fallback
for everything else, and (c) version the ABI explicitly.

---

## 2. The `.prlib` artifact format

One file per (package, version, target, ABI). Filename inside the
registry/vendor tree: `prebuilt/<target>-abi<abi>.prlib`
(e.g. `prebuilt/x86_64-linux-elf-abi1.prlib`).

The container is deliberately boring: fixed header, section table,
sections, footer checksum. No compression in v1 (no decompression
attack surface, reproducible bytes, `reg_sha256_hex` already
exists). All integers little-endian. All offsets/lengths are
bounds-checked against the file size before any use (§7).

### 2.1 Header (64 bytes)

| Offset | Size | Field |
|---|---|---|
| 0 | 8 | Magic: `50 52 4C 49 42 00 01 00` = `"PRLIB\0"` + format major 1, minor 0 |
| 8 | 4 | `header_len` (= 64 in v1) |
| 12 | 4 | `abi_version` (u32, §3) |
| 16 | 4 | `section_count` (u32, ≤ 16) |
| 20 | 4 | `flags` (u32; bit0 = has signature, bit1 = source-eligible fallback required for some items, rest reserved-zero) |
| 24 | 8 | `total_len` (u64, must equal file size) |
| 32 | 32 | Reserved, must be zero in v1 (reject non-zero: future-proofing without silent misparse) |

Immediately after the header: `section_count` section-table entries,
32 bytes each: `kind` u32, `offset` u64, `length` u64,
`sha256` first 12 bytes are **not** stored here — per-section
checksums live in the `META` section as hex, so the table stays
fixed-size and the whole-file checksum (§2.3) covers the table.

Section kinds: `1=META`, `2=IFACE`, `3=SYMS`, `4=OBJ`,
`5=GENERIC_SRC`, `6=LICENSE`, `7=SIG`. Unknown kinds are rejected
in v1 (not skipped — a section we don't understand might be
load-bearing).

### 2.2 Sections

- **META** — UTF-8 `key=value\n` lines, sorted by key, the same
 idiom as registry `meta` (`reg_meta_field`):
 `name`, `version`, `target` (triple, §3), `abi`, `compiler`
 (exact version string, e.g. `0.11.0`), `source_checksum`
 (`sha256:<hex>`, the `reg_tree_checksum` of the source tree this
 was built from — binds binary to the published source),
 `obj_format` (`elf64-rel` in v1), `section.<kind>.sha256` per
 section, `runtime` (runtime-symbol-set version, §3),
 `created_by` optional free text. No timestamps, no absolute
 paths, no hostnames — reproducibility (§7.4) forbids them.
- **IFACE** — the consumer-facing interface as **canonical Pirbaba
 declaration source**: `decl fn …;` for every exported non-generic
 function (the compiler already parses `decl` via
 `parse_decl_skip`, storing name/params/return in the fn table:
 name at fe+0/1, param count fe+4, param types fe+20…, param aux
 fe+35…, return type fe+19, return aux fe+34), plus full
 `struct`/`enum`/`trait`/`const` definitions for exported types
 (layout must be identical, so definitions, not just names), in
 canonical English spelling, sorted by name. This is spliced in
 place of `src/lib.prr` when the prebuilt is selected (§6), with
 its own origin file-id so `priv` semantics keep working: items
 that were `priv` in the package are simply absent from IFACE.
 Canonical printing of types from (kind, aux) pairs is new code
 (§9); the internal numeric type kinds must never leak into the
 format — IFACE is source, so it survives internal renumbering.
- **SYMS** — binary symbol table, one record per exported symbol:
 Pirbaba name (length-prefixed UTF-8, any of the three spellings
 as written), mangled link symbol (§4), kind
 (`fn`/`static`/`vtable`/`const-data`), signature as canonical
 type text (`fn(i64, &str) -> bool` — human-auditable, and the
 consumer cross-checks it against IFACE), size/alignment for data
 symbols. Sorted by mangled name. Caps: ≤ 1024 symbols (the
 compiler's function cap), name ≤ 256 bytes.
- **OBJ** — the relocatable object code: in v1 a standard
 **ELF64 `ET_REL`** for `x86_64-linux-elf`, produced by the
 existing asm + `cc -c` route (§5.1) and later by an own
 `ET_REL` emitter (§5.2). It contains only the package's own
 code/data: no `_start`, no `main`/`__pir_main`, no runtime block
 (runtime symbols are undefined references, §4), exported symbols
 `.globl` under mangled names, everything else local. Using a
 standard object format means `readelf`/`objdump`/`nm` audit it
 today and the future own linker consumes the same bytes.
- **GENERIC_SRC** (optional) — source fragment containing only the
 items that cannot be prebuilt: generic templates, `inline` fns,
 `const fn`, macros, trait defaults, derive targets. If present,
 it is spliced alongside IFACE (it is source, checked and
 monomorphized in the consumer as today). If a package's public
 API is *only* such items, publishing a `.prlib` is pointless and
 `publish --prebuilt` should say so instead of shipping an empty
 OBJ. Presence sets header flag bit1 so tooling can report
 "partially prebuilt".
- **LICENSE** (optional) — copied verbatim if the package has one
 (already allowlisted by `reg_want_file`).
- **SIG** (optional) — `hmac-sha256:<hex>\n`, computed exactly like
 `reg_sig_for` but over the prebuilt message (§7.2). Reserved
 room for a future `ed25519:` line; v1 readers reject unknown
 signature algorithms rather than ignoring them.

### 2.3 Footer checksum

Last 40 bytes: ASCII `sha256:` + 64 hex chars + `\n`? No — binary
footer, fixed 36 bytes: magic `PRLEND\0\0` (8) + 32-byte raw
SHA-256 of **every preceding byte** (header, table, sections).
Verification is one `reg_sha256_hex` pass over the file minus the
footer, compared before any section is trusted. Per-section
checksums in META then localise corruption and let the registry
index advertise the OBJ checksum separately if ever needed.

Size caps (clean error, never crash — LANGUAGE.md §11 style):
as implemented (CL51), every stage of the prebuilt chain —
expanded source, generated asm, asm transform, globals, OBJ,
packed artifact, and every consumer/registry/HTTP read of it —
shares one 32 MiB cap (`prl_buf_cap()` in
`compiler/prebuilt.prr`); exceeding it is a named publish
reason (15/16/17/19/20/42), never a silent truncation. The
earlier 4 MiB caps failed clap-scale libraries at publish
(reason 16) and again at consumer read.

---

## 3. Target triple and ABI version

- **Target triple**: `<arch>-<os>-<objfmt>`, lowercase, from a
 closed list. v1 defines exactly one eligible value:
 `x86_64-linux-elf`. Reserved names for later, matching
 `backend_compile` targets and `cfg` keys (`target_arch`
 x86_64/arm64/wasm32, `target_os` linux/windows/macos):
 `aarch64-linux-elf`, `x86_64-windows-coff`, `x86_64-macos-macho`,
 `wasm32-unknown-wasm`. A `.prlib` naming a target the consumer
 cannot link is simply never selected (§6) — not an error.
- **ABI version**: a single u32, starting at **1**, bumped on any
 change to: calling convention (register assignment, sret `%r10`,
 fat-value `rax:rdx`, `&str` ptr+len, float registers), type
 layout (struct field order/padding, enum/Option/Result
 tag+payload, array/slice layout), `dyn` vtable layout, closure
 env layout, async state-machine layout, cleanup/panic protocol,
 runtime symbol names or `runtime_cell` indices, trap behaviour
 (exit 101), or mangling (§4). It lives in one named constant in
 the compiler; bumping it is a deliberate, reviewed act, and the
 bump must be mentioned in the release notes. Until the ABI has
 survived a few releases, selection also records the exact
 `compiler` version and `--prebuilt=strict` (§8) requires it to
 match; plain `auto` requires target + ABI only, per the design
 goal. If that proves optimistic, tightening `auto` to exact
 compiler match is a policy change, not a format change.
- **Runtime version**: META `runtime=<n>`, bumped when the set of
 undefined runtime symbols a library may reference changes
 (§4). It is part of ABI matching in practice (folded into the
 ABI bump rule above) but recorded separately so diagnostics can
 say *which* contract moved.

---

## 4. Symbols, mangling, and the runtime contract

Today's `fn_<rawname>` labels are local and unqualified; two
packages (or a package and the consumer) defining the same name
would collide at link time, and raw Bangla/Banglish names are not
safe portable symbol bytes. Prebuilt exports therefore use:

```
__pir_pkg_<pkg>_<srchash8>__<kind>_<escaped-name>
```

- `<pkg>`: package name (already restricted by `reg_valid_name`).
- `<srchash8>`: first 8 hex of the source tree checksum — two
 versions of one package, or a fork with the same name, never
 silently interlink; the consumer's IFACE decls are bound to
 exactly the symbols of the locked version.
- `<kind>`: `fn`, `st` (static), `vt` (vtable).
- `<escaped-name>`: UTF-8 bytes of the Pirbaba name; `[A-Za-z0-9_]`
 verbatim, every other byte as `_xHH`. Reversible, ASCII-only.

Private (non-exported) functions keep local labels inside OBJ;
they must also be package-prefixed at emit time so a future own
linker merging section contents cannot confuse them with the
consumer's locals (ELF locals don't collide, but our own linker
phase might not be ELF-shaped internally — cheap insurance).
String literals (`.rodata`), statics (`.bss`), and vtables get
the same treatment; today they are emitted with program-global
labels, so library-mode codegen must namespace them (§9).

**Runtime contract**: OBJ may reference, as undefined symbols, only
the documented runtime set emitted once by the consumer's `main()`:
`__pir_cleanup_push/remove/marker`, `__pir_panic`, `__pir_catch`,
`__pir_node_alloc/free`, `__runtime_cells`, `__argc`, `__argv`,
`.Ltrap101`-equivalent trap entry (needs a real global name, e.g.
`__pir_trap101` — today it is a local label), plus the consumer's
own dependency packages' mangled exports and any `extern "C"`
symbols the package itself declared (recorded in SYMS as imports,
so the consumer knows it must `--link` them; a package with FFI
imports is prebuilt-eligible only if those imports are listed in
its manifest `link` line, which the consumer inherits).
The consumer emits the runtime exactly once, as today; libraries
never carry a copy. This is the opposite of today's `--obj`,
which embeds the runtime in every object.

Eligibility (v1): exported **non-generic, non-inline, non-const,
non-async** functions and the types they use. `async fn` exports
(state-machine layout + executor symbols), closure-typed exports
beyond plain `fn` pointers, and `dyn` vtable exports are deferred
to GENERIC_SRC/source fallback until their layouts are frozen
under the ABI version. A package using them internally is fine —
only the exported surface is restricted; internal async/closure
code compiles into OBJ as long as it doesn't cross the boundary
in an unfrozen layout. (Internal use still depends on the
cleanup/panic protocol, which is why that protocol is in the ABI
bump list.)

---

## 5. Producing the object code

### 5.1 Phase A — reuse the `cc` route (implementable first)

Library-mode compile of `src/lib.prr` (plus its own spliced
`mod`s, but **not** its registry dependencies' bodies — those are
referenced via their IFACE decls + mangled symbols, exactly as a
consumer would): emit asm with `_start`/`main`/runtime suppressed
(the `ffi_no_start` machinery in `main()` is the precedent),
exports `.globl` under mangled names, then `cli_cc(..., objmode=1)`
to get `ET_REL`. Consumer side: selecting any prebuilt forces the
existing FFI `cc` link route, with extracted OBJ files added to
the `cli_cc` argv in dependency order. Honest cost: **prebuilt
consumption requires `cc` on the consumer machine** in Phase A,
whereas pure-source builds need nothing. If `cc` is absent,
`auto` falls back to source with a note; `always` errors.

### 5.2 Phase B — own relocatable output and linker (the real fix)

Extend the own assembler: `a_pass` gains a relocation-recording
mode (every `a_label_addr`/`a_rel32`/`a_directive` `.quad label`
against an undefined or cross-section label becomes a relocation
record instead of an absolute address or `asm_die`), and a new
`a_elf_rel` writes `ET_REL` with `.symtab`/`.strtab`/`.rela.text`/
`.rela.rodata`. Then a linker mode merges the consumer's own
sections with N prebuilt OBJs: concatenate `.text`/`.rodata`/`.bss`,
resolve mangled + runtime symbols, apply relocations, and write
the same static `ET_EXEC` `a_elf` writes today. Only then does
"link prebuilt, no source compile, no `cc`" hold end-to-end, and
only then can stage0-compiled programs use prebuilts. Phase B is
a substantial slice of work and must not be hand-waved as done
when Phase A lands; LANGUAGE.md must keep saying which phase is
live.

---

## 6. Registry, lockfile, fetch, and build-time selection

### 6.1 Registry layout and publish/download

Source publishing is unchanged and remains mandatory. Prebuilts
live **beside** the immutable source version, in their own
first-write-wins namespace, so a target artifact can be added
after the source version was published without violating version
immutability (`reg_publish`'s exists-check) and without changing
the source tree checksum that existing locks pin:

```
<registry>/<name>/<version>/…source tree… (unchanged)
<registry>/<name>/<version>/prebuilt/<target>-abi<abi>.prlib
<registry>/<name>/<version>/prebuilt/<target>-abi<abi>.prlib.yanked (optional, "1\n")
```

- Local registry: plain files; publishing a prebuilt whose path
 already exists is rejected (immutable, same rule as versions).
- HTTP(S): reuse the existing endpoints with `rel =
 prebuilt/<target>-abi<abi>.prlib` under
 `GET|PUT /packages/<name>/<version>/files/<rel>` — `reg_safe_rel`
 already accepts this shape — plus `meta` gaining optional lines
 `prlib.<target>.abi=<n>`, `prlib.<target>.checksum=sha256:<hex>`,
 `prlib.<target>.signature=ed25519:<pubhex>:<sighex>|
 hmac-sha256:<hex>|"-"`,
 `prlib.<target>.yanked=0|1`, and `GET /index/<name>` lines
 gaining trailing `prlib:<target>:abi<n>:<checksum>` fields.
 Old clients ignore unknown meta/index fields (they parse by key
 prefix); new clients treat a missing `prlib.*` as "no prebuilt".
 `PUT …/complete` remains the commit marker; a prebuilt uploaded
 for an already-complete version uses `PUT …/files/<rel>` +
 a `PUT …/prebuilt-complete` marker so a half-uploaded artifact
 is never visible. Servers must enforce owners on prebuilt
 upload exactly as on publish/yank (client checks via
 `reg_owners_authorize` first; local-directory enforcement stays
 cooperative, as today).
- `reg_want_file` must learn `.prlib` **only** under `prebuilt/`
 (a stray `.prlib` elsewhere in a source tree is still rejected),
 and `reg_collect`/`reg_copy_tree`/`reg_tree_checksum` must
 **exclude** `prebuilt/` from the source tree checksum (add to
 `reg_skip_name`-style handling at the version root), otherwise
 adding an artifact would change the pinned source checksum.
 Binary safety: the tree-checksum path reads files into a 4 MiB
 buffer (`reg_tree_checksum`, `cli_read` cap) — `.prlib` handling
 needs its own streaming/bounded read at the 16 MiB cap, not the
 source-tree path. HTTP body limits in `reg_http_download`
 (meta/list caps) need a corresponding per-file cap check for
 `.prlib` downloads.

### 6.2 Lockfile entries

`reg_write_lock`/`reg_parse_lock` gain optional per-package lines,
written only when a prebuilt was resolved for the consumer's
target at lock time:

```toml
[[package]]
name = "foo"
version = "1.1.0"
source = "registry"
checksum = "sha256:<source tree checksum>"
signature = "hmac-sha256:<source signature>"
prebuilt_target = "x86_64-linux-elf"
prebuilt_abi = "1"
prebuilt_checksum = "sha256:<whole-.prlib checksum>"
prebuilt_signature = "ed25519:<pubhex>:<sighex>"
prebuilt_wasm32_checksum = "sha256:<whole-.prlib checksum>"
prebuilt_wasm32_signature = "ed25519:<pubhex>:<sighex>"
prebuilt_compiler = "0.11.0"
dependencies = ["bar 1.0.0"]
```

Lock `version = 1` stays: `reg_parse_lock` matches known keys and
ignores the rest, so an older compiler reads a new lock and simply
source-builds — the correct degradation. Implementation note: the
chosen-package record is a fixed 512-byte slot (name+0, version+64,
checksum+96, source-path+176, signature+440, path-flag qword 54);
there is no room for five more fields. Widen chosen records to
1024 bytes (64 × 1024) and update every offset user
(`reg_resolve`, `reg_fetch_all`, `reg_sort_chosen`'s 512-byte
swap, `reg_lock_satisfies`, buffer layout comment at `reg_base`).
That widening is mechanical but touches all registry code; do it
as its own step with the registry test block green before/after.

### 6.3 Fetch

`reg_fetch_all` additionally fetches the locked prebuilt (if any)
into `vendor/<name>/prebuilt/<target>-abi<abi>.prlib`, via the
same staging discipline as HTTP source download
(`.pirbaba-http-cache/`), verifying **before** it lands in
`vendor/`: footer checksum == `prebuilt_checksum` from the lock,
header magic/format/ABI/target sanity, META `name`/`version`/
`source_checksum` match the locked package, signature per §7.2.
A `.pirbaba-prlib-checksum` stamp next to it mirrors
`.pirbaba-checksum` freshness logic. Fetch **never executes,
loads, or `chmod +x`** anything from the artifact; it is parsed as
data with the caps of §2.3. A checksum/signature failure is a hard
fetch error (same posture as source tamper today), never a silent
fallback — fallback is for *absence/mismatch of target or ABI*,
not for *corruption*. Yanked prebuilt (per-target yank, §7.3):
excluded from new resolution, still fetched for an existing lock,
mirroring version yank semantics.

### 6.4 Build-time selection

After `reg_auto` in `main()`, before module expansion, the build
decides **per dependency** (mixed prebuilt/source graphs are
normal; transitive deps decide independently):

```
for each locked package P:
 if policy == never, or manifest/dependency opted out: source
 elif no prebuilt locked/fetched for P: source
 elif prlib.target != build target: source (note)
 elif prlib.abi != compiler ABI: source (note)
 elif prlib.source_checksum != locked source checksum: ERROR (tamper/mixup)
 elif policy == strict and prlib.compiler != compiler: source (note)
 else: PREBUILT
```

- PREBUILT: `mod_splice` must not splice `vendor/<name>/src/lib.prr`.
 A per-package decision table (new `g` slots, consulted by
 `mod_splice` when the `use` name matches a locked package)
 makes it splice IFACE (+ GENERIC_SRC if present) instead, with
 a distinct origin file-id; the OBJ path joins the link list
 (§5.1 `cli_cc` argv, later §5.2 own linker). The consumer still
 type/borrow-checks every call against IFACE decls; what is
 skipped is parsing/checking/codegen of the package's bodies.
- Source: exactly today's path. No behaviour change.
- `check` mode: PREBUILT means check against IFACE, link nothing
 (parity with `check` never linking FFI today).
- `--target arm64|wasm|windows|macos`: no prebuilt selection in
 v1 (subset backend has no packages at all); policy `always`
 there is an error, `auto` is a no-op. Do not pretend otherwise.
- Whole-program build cache: the cache key already hashes
 `pirbaba.lock` and every spliced dependency's bytes; it must
 additionally hash the per-package decision + `prebuilt_checksum`
 + target/ABI, or a cache hit could serve a binary linked from a
 different artifact than the lock now pins. (Lock hash alone is
 insufficient because the same lock can decide differently under
 `--prebuilt=never` vs `auto`.)
- Diagnostics: one line per package in the command language,
 e.g. `prebuilt foo 1.1.0 (x86_64-linux-elf, abi 1)` /
 `source foo 1.1.0 (no prebuilt for target)` — the user must
 always be able to see which path each dependency took. Silent
 binary substitution is not acceptable.

---

## 7. Security

### 7.1 Threat model in one paragraph

A `.prlib` is native code that will run inside the consumer's
program with the consumer's privileges. It is strictly more
dangerous than source: source can be read, diffed, and is
re-checked by the consumer's compiler (borrow/type/unsafe rules);
a prebuilt body is checked by nobody at consume time. Every
mechanism below exists to keep that trade explicit and verifiable,
and source fallback must always remain one flag away.

### 7.2 Integrity and signing

- Whole-file SHA-256 footer (§2.3) verified at fetch and again at
 build selection (vendor tree could have been modified between
 fetch and build; `reg_fetch_all`'s stamp freshness has the same
 gap for source and prebuilt must not widen it).
- Lock pinning: `prebuilt_checksum` in `pirbaba.lock` is the
 trust anchor after first resolve, exactly like source
 `checksum`. First resolve is TOFU against the registry meta/
 index, same as source today — say so in docs, don't oversell.
- Signature: HMAC-SHA256 reusing `reg_hmac_hex`, message
 `pirbaba-prlib-v1\n<name>\n<version>\n<target>\n<abi>\n
 <prlib-checksum-hex>\n<source-checksum-hex>\n`, key from
 `--sign-key|--shakkhor_chabi|--স্বাক্ষর_চাবি` /
 `PIRBABA_SIGNING_KEY` (`reg_sign_key`), verified with
 `reg_verify_sig`'s modes and messages: unsigned ⇒ reported
 unsigned, signed-without-key ⇒ reported unverified, wrong key
 or tamper ⇒ reject. Because binary is less auditable than
 source, `auto` prints the unsigned/unverified note **every**
 build (not only fetch) when a prebuilt is actually linked, and
 `--prebuilt=strict` additionally requires a verified signature.
 Honest limit, inherited: HMAC is a shared secret — anyone with
 the key can forge, and there is no key distribution or
 revocation story. Public-key signatures (ed25519) are the
 known future work; the SIG section reserves the algorithm tag.
- Binding to source: META `source_checksum` must equal the locked
 source checksum, so a registry cannot pair version X's source
 with a binary built from something else without detection by
 anyone who rebuilds (§7.4).

### 7.3 No execution at fetch/publish-verify; parser hardening

Fetch, `inspect` (§8), and selection only parse bytes. The
`.prlib` parser is new attack surface in a compiler that must
never crash on any input (fuzz gate, LANGUAGE.md §10/§11):
bounds-check every offset/length, cap counts before allocating,
reject overlapping sections, non-zero reserved fields, unknown
section kinds/algorithms, duplicate META keys, and SYMS records
whose mangled names don't match the §4 scheme for this package.
OBJ bytes are handed to `cc`/the own linker only after checksum
verification; the Phase B own linker must validate relocation
types and offsets with the same paranoia (a crafted OBJ is the
classic linker-exploit vector). Per-target prebuilt yank
(`.prlib.yanked`) lets owners kill a bad binary without yanking
the source version; yanked artifacts follow existing-lock
semantics (§6.3).

### 7.4 Reproducibility

Same source tree + same compiler version + same target ⇒
byte-identical `.prlib`: sorted META/SYMS/IFACE, no timestamps,
no absolute paths, zeroed padding, deterministic label numbering
in library-mode codegen (today's label counters are already
deterministic per input; library mode must not leak consumer or
filesystem state into them). This is what makes
`source_checksum` binding meaningful: a sceptical consumer (or
CI) rebuilds the `.prlib` from the vendored source and compares
checksums before trusting it. Ship a `verify` flow (§8) that does
exactly that comparison locally.

---

## 8. CLI (trilingual 1:1:1, following existing patterns)

Existing spellings reused unchanged: `publish|prokash|প্রকাশ`,
`fetch|ano|আনো`, `--registry|--bhandar|--ভাণ্ডার`,
`--sign-key|--shakkhor_chabi|--স্বাক্ষর_চাবি`,
`--token|--gopon_chinho|--টোকেন`, `--user|--byaboharkari|--ব্যবহারকারী`,
`--target|--lokkho|--লক্ষ্য`, `--link|--linko|--লিংক`,
`--obj|--bostu|--বস্তু`. New surface, same shape
(`reg_cmd` flag parsing + `main()` command dispatch + help text
in all three languages):

| English | Banglish | Bangla | Meaning |
|---|---|---|---|
| `publish --prebuilt <target>` | `prokash --age_toiri <target>` | `প্রকাশ --আগে_তৈরি <target>` | publish source (if new) **and** build+upload `.prlib` for target; for an existing version, upload only the artifact (owner auth required) |
| `build --prebuilt=auto\|always\|never\|strict` | `banao --age_toiri=nije\|shobshomoy\|kokhono_na\|kora` | `বানাও --আগে_তৈরি=নিজে\|সবসময়\|কখনো_না\|কড়া` | selection policy (§6.4); default `auto`; `always` = mismatch is an error, not fallback; `strict` = exact compiler + verified signature required. Also on `run\|test\|check` and Banglish/Bangla spellings |
| `inspect <file.prlib>` | `dekho <file.prlib>` | `দেখো <file.prlib>` | print header/META/SYMS, verify footer checksum; never executes |
| `verify-prebuilt <name>` | `age_toiri_jachai <name>` | `আগে_তৈরি_যাচাই <name>` | rebuild `.prlib` from `vendor/<name>` source with this compiler and compare checksum (§7.4) |

Manifest knobs: `[package] prebuilt = ["x86_64-linux-elf"]`
(targets `publish --prebuilt` builds when none is named);
per-dependency opt-out `foo = { version = "^1.0.0", prebuilt = false }`
(parsed in `reg_parse_manifest` alongside `path =`).
All new diagnostics go through `reg_msg`/`reg_err`/`cli_msg`
with EN/Banglish/Bangla strings; help text (`main()`'s three
help blocks) gains the new lines in all three languages. A
spelling that exists in one language only is a bug, per the
1:1:1 rule.

---

## 9. What must be built (in dependency order)

Nothing here exists today; this is the honest work list.

1. **ABI constant + runtime symbol contract.** Name the ABI
 version, freeze the runtime symbol set (incl. giving
 `.Ltrap101` a global name), document the bump rules (§3).
2. **Library-mode codegen.** Compile `src/lib.prr` without
 `_start`/`main`/runtime; export eligible items `.globl` under
 §4 mangling; namespace string/static/vtable labels; reference
 dependencies and runtime as undefined symbols. (Precedent:
 `ffi_no_start` path in `main()`, `ffi_emit_thunk` exports.)
3. **Interface extraction.** Walk the fn table + struct/enum/
 trait/const registries after checking the library; print
 canonical IFACE decls/definitions and SYMS; split
 generic/inline/const/macro items into GENERIC_SRC; reject or
 demote ineligible exports (async/closure/dyn surface, §4)
 with a clear diagnostic listing what forced source.
4. **`.prlib` writer/reader.** Header/table/sections/footer,
 caps, hardened parser, `inspect` command; fuzz it (§10).
5. **Registry plumbing.** `reg_want_file`/`reg_skip_name`
 changes, prebuilt publish/fetch paths (local + HTTP meta/
 index/files), per-target yank, chosen-record widening
 512→1024, lock write/parse of `prebuilt_*` keys.
6. **Selection + splice switch.** Decision table in `main()`
 after `reg_auto`; `mod_splice` consults it and splices
 IFACE/GENERIC_SRC instead of `src/lib.prr`; cache-key
 extension; per-package decision diagnostics.
7. **Phase A linking.** Extracted OBJ joins the `cli_cc` argv;
 selecting a prebuilt forces the `cc` route; missing `cc`
 ⇒ fallback (`auto`) or error (`always`).
8. **Phase B own `ET_REL` + linker** (§5.2). Until this lands,
 docs must state prebuilt consumption needs `cc`, and stage0
 (asm seed, source-only) never consumes prebuilts — vendored
 source remains its path, which is why source always ships.
9. **Docs.** LANGUAGE.md §9 packages paragraph gains the
 prebuilt rules and limits; this file's status line flips
 section by section as phases land. No claiming Phase B
 behaviour while Phase A is live.

Explicit non-goals for v1: shared libraries / dynamic linking,
prebuilts for subset targets, binary-only packages (no source),
cross-version symbol reuse, incremental per-function artifacts,
compression, public-key signing.

---

## 10. Test plan

In the style of `tests/run.sh`'s registry block (publish/fetch/
build exit-42 cases, tamper rejection, trilingual commands) and
`tests/registry_http_server.js` for HTTP:

- **Format**: golden `.prlib` for a fixture package; header/
 section/footer round-trip via `inspect`; every truncation and
 single-byte flip of a small artifact is a clean error (fuzz
 corpus entry, oracle exit 0/1, never crash/hang); caps
 (oversize file/sections/symbol count) rejected.
- **Publish/fetch**: local registry publish `--prebuilt`, fetch
 into `vendor/…/prebuilt/`, lock gains `prebuilt_*` lines;
 duplicate prebuilt publish rejected (immutable); adding a
 prebuilt to an already-published version leaves source checksum
 and old locks valid; HTTP publish/fetch via the test server,
 incl. meta/index fields and `prebuilt-complete` visibility;
 non-owner prebuilt upload refused; per-target yank excludes
 from new resolution, existing lock still fetches.
- **Selection matrix**: exact target+ABI ⇒ prebuilt linked and
 package bodies not recompiled (prove it: make the vendored
 source body uncompilable-but-interface-identical after fetch —
 build must still succeed — then `--prebuilt=never` must fail);
 wrong target, wrong ABI, missing artifact, `never`, dependency
 opt-out ⇒ source fallback with the note printed; `always` +
 mismatch ⇒ error; `strict` + unsigned or different compiler ⇒
 fallback/error per §8; mixed graph (A prebuilt, its dep B
 source, and vice versa); two packages exporting the same fn
 name link without collision (mangling); consumer defining the
 same name as a package export still works.
- **Semantics across the boundary**: struct return (sret), `&str`,
 `f64`, enum/Option/Result payloads, `priv` field access from
 consumer rejected, Drop/defer + panic unwind crossing from
 prebuilt into consumer `catch_unwind`, trap exit 101, generic
 fn from GENERIC_SRC monomorphized in consumer, inline/const-fn/
 macro items still work, async/dyn/closure exports demoted to
 source with diagnostic. Exit-42 positive cases in EN/Banglish/
 Bangla where the surface is linguistic.
- **Security**: flipped byte in OBJ/META/SYMS ⇒ checksum reject
 at fetch and at build; `source_checksum` mismatch ⇒ hard error;
 signature valid/wrong-key/unsigned/signed-no-key matrix
 (mirroring existing signing tests); crafted header (overlap,
 huge counts, unknown section/algorithm, bad mangling) rejected
 without crash; fetch of a hostile artifact executes nothing
 (no marker file, no `+x` bit); path-traversal `rel` rejected
 by `reg_safe_rel` as today.
- **Reproducibility**: publish twice from clean trees ⇒
 byte-identical `.prlib`; `verify-prebuilt` passes on the
 genuine artifact and fails on a rebuilt-from-modified-source
 one.
- **Compatibility**: old lock (no `prebuilt_*`) + new compiler ⇒
 source build; new lock + old compiler ⇒ source build (unknown
 keys ignored); stage0 vendor build unchanged; bootstrap
 stage2 == stage3 byte-identical (asm and ELF) unaffected;
 full `tests/run.sh` + fuzz gate green; compile-time bench
 shows the prebuilt path actually skipping package codegen
 (measure, don't assert — BENCH.md style).

---

## 11. Summary of limits (shipped behaviour: LANGUAGE.md §9)

Prebuilt packages are an optimisation over source packages, never
a replacement: source always publishes and vendors; native
selection is exact target + ABI or it falls back. Targets:
x86_64-linux-elf (native ET_REL, consumer-linked),
aarch64-linux (asm text), wasm32 (module exporting every fn),
x86_64-windows (PE32+ DLL), x86_64-macos (Mach-O dylib);
non-native artifacts carry subset-backend library code and
subset-ineligible libraries publish native only with per-target
skip notes. Generic/inline/const/macro templates still compile
consumer-side. Signing is Ed25519 full form
(`ed25519:<pubhex>:<sighex>`, seed via `--sign-seed`/
`PIRBABA_ED25519_SEED`, trusted pubkey via `--verify-pubkey`/
`PIRBABA_ED25519_PUBKEY`) with legacy HMAC accepted; the
Ed25519 implementation uses source-level fixed-iteration/
arithmetic-select hardening, not a machine-checked side-channel
proof, and there is no key distribution/revocation. Non-native
artifacts are not run-verified on real ARM/Windows/macOS hardware; DLL/dylib are
unsigned with no code signature, relocations or unwind info;
overflow traps exit 101 in the host process (wasm traps; wasm
overflow wraps). Stage0 is source-only. A prebuilt body is not
re-checked by the consumer's compiler — checksum, signature,
source-binding and reproducibility are the mitigations, and
`--prebuilt=never` is always available.
