# Binary packages (`.prlib`) — prototype + integration plan

Status: **implemented** (step51 Phase A + step52 Phase B).
The prototype plan below is historical; shipped behaviour
is in LANGUAGE.md §9 / README / GATE_1_0.md. Companion to `docs/BINARY_PACKAGES.md`
(the design); this file records what now exists, the exact format
clarifications the prototype pins down, and the step-by-step plan to
wire it into stage1. Nothing here claims separate compilation: today
there is still no relocatable-object output from the own assembler
(`a_pass`/`a_elf` emit a static `ET_EXEC`, undefined label =
`asm_die`), no library-mode codegen, and packages still splice
textually (`mod_splice` candidates 4–9 → `vendor/<name>/src/lib.prr`).

## 1. What the prototype is

New files only; no existing file was edited.

- `std/prlib.prr` (~1700 lines, EN) — artifact pack/verify/unpack
  helpers in Pirbaba, `use alloc;` only. Not added to `std/std.prr`
  (that would edit an existing file, and BN/Banglish wrappers are
  owed first, §7).
- `tests/cases/prlib_en.prr` — 48 checks, exit 42. Verified locally
  with both compilers (stage0 from `asm/pirbabac.s`, stage1 built by
  stage0): both exit 42. Not added to `tests/run.sh` (existing file);
  the cases glob in `run.sh` picks it up for the stage0 loop anyway —
  confirm on the next full run, and add it to the stage1 list when
  integration lands.
- This document.

Extra verification done while building (throwaway programs, not
committed): SHA-256 matches `hashlib` at lengths
0,1,3,55,56,57,63,64,65,119,120,128,784,1000,4096; every single-byte
flip and every truncation of a packed artifact is rejected by
`prlib_verify` (no crash, no accept); the packed bytes parse
independently in Python (header, section table, META, footer and
per-section SHA-256 all agree).

## 2. Format as implemented (design §2, with clarifications)

Header 64B, section table, sections, footer — as designed, with
these points pinned where the design was ambiguous or wrong:

1. **Footer is 40 bytes, not 36.** Design §2.3 says "fixed 36 bytes:
   magic `PRLEND\0\0` (8) + 32-byte SHA-256" — 8+32=40. The
   prototype uses 40 (`total_len` includes it; digest covers every
   preceding byte). This was caught by the Python cross-check: with
   36 the digest overran the artifact by 4 bytes and verification
   was only self-consistent. Fix the design doc when integrating.
2. **Section-table entry layout** (design left padding implicit):
   32B = `kind u32, reserved u32=0, offset u64, length u64,
   reserved u64=0`, all little-endian. Kinds strictly increasing
   (so duplicates are rejected), unknown kinds rejected, sections
   must not overlap each other or the header/table/footer.
3. **META cannot hash itself**: `section.<kind>.sha256` lines exist
   for every present non-META section and must be absent for absent
   sections. META keys are sorted, duplicates/unknown keys rejected.
   Required keys: `abi, compiler, name, obj_format, runtime,
   source_checksum, target, version`. `abi` must equal the header
   ABI; `target` must be in the closed list (design §3);
   `source_checksum` exactly 64 hex; `obj_format` must be
   `elf64-rel` in v1.
4. **Caps added** where the design had none: META ≤ 64KiB,
   LICENSE ≤ 256KiB, SIG ≤ 4KiB, mangled name ≤ 768B, signature
   text ≤ 512B. Design caps kept: file ≤ 16MiB, OBJ ≤ 8MiB,
   IFACE/GENERIC_SRC ≤ 1MiB, SYMS ≤ 256KiB, symbols ≤ 1024,
   name ≤ 256B. Required sections: META, IFACE, SYMS, OBJ.
5. **Flags are derived, not free**: bit0 set iff SIG present, bit1
   iff GENERIC_SRC present; pack computes them, verify enforces
   the equivalence. Other bits / non-zero reserved = reject (-14).
6. **OBJ sanity**: with `obj_format=elf64-rel` the OBJ body must
   carry an ELF64 header with `ET_REL` (type 1) and `EM_X86_64`
   (machine 62). Header fields only — the object is otherwise
   opaque; no relocation/symbol validation exists yet (§6 Phase B
   must add it).
7. **Producer vs reader asymmetry**: pack accepts only
   `x86_64-linux-elf` + `elf64-rel` (the only buildable target);
   verify reads any known target triple so future artifacts stay
   inspectable, and selection (`prlib_check`) does the exact
   ABI+target match.
8. **SYMS records** as designed (`u16 name_len, name,
   u16 mangled_len, mangled, u8 kind, u16 sig_len, sig,
   u64 size, u64 align`), sorted strictly by mangled name —
   the builder appends in caller order and validate/pack rejects
   unsorted tables. Align must be 0 or a power of two ≤ 4096.
9. **Mangling** as designed:
   `__pir_pkg_<pkg>_<srchash8>__<fn|st|vt>_<escaped>`, escaped =
   UTF-8 bytes, `[A-Za-z0-9_]` verbatim, other bytes `_xHH`
   lowercase hex. `srchash8` must be 8 hex chars.

Handles (`prlib_spec_new`, `prlib_sym_new`, `prlib_syms_new`) are
allocated slot buffers, not structs: the language caps structs at
8 fields and a spec needs 27 (measured: 9th field is a syntax
error). Same ctx pattern as `tc49_*`. All functions take ≤ 5
parameters (≤ 6 words counting `&str` as two).

### API (`std/prlib.prr`)

- Constants: `prlib_abi_current()=1`, `prlib_runtime_current()=1`,
  `prlib_sec_meta/iface/syms/obj/generic/license/sig()` = 1..7,
  `prlib_sym_fn/static/vtable()` = 1..3,
  `prlib_is_known_target(&str)`.
- Hash: `prlib_sha256(buf,len,out32)`, `prlib_sha256_hex(...)`
  (arithmetic bitwise ops — the language has none; correct, not
  fast).
- Symbols: `prlib_sym_new(name,mangled,kind)`,
  `prlib_sym_pkg(sym,pkg,hash8)`, `prlib_sym_sig(sym,sig,size,align)`,
  `prlib_sym_set_mangled`, `prlib_sym_free`, `prlib_mangle(out,cap,sym)`,
  `prlib_escape_name(out,cap,name)`, `prlib_syms_new/add/ptr/len/
  count/free`, `prlib_syms_validate(ptr,len)`.
- Pack: `prlib_spec_new()` (defaults abi=1, runtime=1,
  compiler="0.6.0", target="x86_64-linux-elf",
  obj_format="elf64-rel"), `prlib_spec_name/version/compiler/
  target/source_checksum/obj_format(spec,&str)`,
  `prlib_spec_set_abi/set_runtime`, `prlib_spec_section(spec,kind,
  ptr,len)` for kinds 2..7 (META is generated),
  `prlib_pack_len(spec)`, `prlib_pack(spec,out,cap)`,
  `prlib_spec_free`. Deterministic: same spec → identical bytes.
- Verify/unpack: `prlib_verify(buf,len)` (footer checksum checked
  before any section is trusted; parses bytes only, never executes),
  `prlib_check(buf,len,want_abi,want_target)` (exact selection
  match), `prlib_check_compiler(buf,len,want)` (strict mode),
  `prlib_abi/flags`, `prlib_section_off/len`,
  `prlib_meta_get(buf,len,key,out,cap)`,
  `prlib_unpack_section(buf,len,kind,out,cap)` (verifies first),
  `prlib_sym_count/kind/name/mangled/sig_text/size/align`.
- Error codes: -1 bad argument, -2 capacity, -3 magic/format,
  -4 truncated/bounds, -5 checksum, -6 section table, -7 META,
  -8 SYMS, -9 required section missing, -10 ABI mismatch,
  -11 target mismatch, -12 compiler mismatch, -13 unknown/
  unsupported target, -14 flags/reserved inconsistency.

## 3. Integration plan — stage1, in dependency order

Each step is its own commit-sized slice with the registry test
block green before/after; do not batch them. Function names are
the real ones in `stage1/pirbabac1.prr` at HEAD `12144b8f`.

### Step A — ABI + runtime contract constants

- Add `prl_abi_version()` (=1) and `prl_runtime_version()` (=1)
  next to the FFI CLI block (`cli_is_link_flag`/`cli_is_obj_flag`),
  with the design §3 bump rules as a comment. Give `.Ltrap101` a
  global name `__pir_trap101` in the runtime block emitted by
  `main()` (today a local label), and list the runtime symbol set
  (design §4) in one comment. No behaviour change; bootstrap
  stage2==stage3 must stay byte-identical except the trap label.

### Step B — library-mode codegen (the hard prerequisite)

Nothing can be prebuilt until a package compiles without
`_start`/`main`/runtime and with exported mangled symbols.
Today `--obj`/`--link` (`cli_obj_flag`, `cli_cc` objmode) produce a
whole-program object: runtime embedded, ordinary functions local
`fn_<rawname>` (`emit_fn_label`), only `[pub] extern "C"` exports
`.globl` via `ffi_emit_thunk`.

- New internal mode flag (next free `g` slot beside the
  `ffi_no_start` flag at g501+822000): library mode suppresses
  `_start`, `main`/`__pir_main`, and the runtime block, like
  `ffi_no_start` already does for the first two.
- `emit_fn_label` gains a library branch: exported eligible items
  emit `.globl __pir_pkg_<pkg>_<srchash8>__fn_<escaped>` (reuse the
  prototype's mangling rules; port `prlib_mangle` logic into
  stage1 or splice `std/prlib.prr` — splicing is cheaper and keeps
  one implementation, but stage1 must not depend on `std/alloc`
  behaviour changes; decide at implementation time and record it).
  Private functions, string literals, statics, vtables get
  package-prefixed local labels so two packages cannot collide.
- References to dependency packages and runtime symbols become
  undefined symbols (decls from IFACE, §Step C); `extern "C"`
  imports are recorded for SYMS.
- Eligibility (design §4): exported non-generic, non-inline,
  non-const, non-async functions. Anything else is demoted to
  GENERIC_SRC or forces source, with a diagnostic naming the item.
- Output route Phase A: emit asm, `cli_cc(tmp,out,objmode=1)` →
  `ET_REL`. Phase B (own `ET_REL` emitter + linker, design §5.2)
  is a later, separate program of work; until it lands, docs and
  diagnostics must say prebuilt consumption needs `cc`.

### Step C — IFACE/SYMS extraction

- After checking the library, walk the fn table (entries as
  `parse_decl_skip` stores them: name fe+0/1, param count fe+4,
  param types fe+20…, aux fe+35…, return fe+19/34) plus
  struct/enum/trait/const registries; print canonical English
  `decl fn …;` + full type definitions, sorted by name. Canonical
  type printing from (kind,aux) pairs is new code; internal type
  numbers must never leak into IFACE.
- Split generic/inline/const-fn/macro/trait-default/derive items
  into GENERIC_SRC. `priv` items are absent from IFACE.
- Build SYMS with the prototype builder (sorted by mangled name,
  canonical signature text cross-checked against IFACE at consume
  time). If the public API is only GENERIC_SRC items, refuse to
  publish a `.prlib` and say why.

### Step D — registry plumbing

- Chosen-record widening 512→1024 bytes first, alone (design
  §6.2): every offset user (`reg_resolve`, `reg_fetch_all`,
  `reg_sort_chosen` swap, `reg_lock_satisfies`, `reg_base` layout
  comment). Registry tests green before and after.
- `reg_want_file`: accept `.prlib` only under `prebuilt/`.
  `reg_collect`/`reg_copy_tree`/`reg_tree_checksum`: exclude
  `prebuilt/` at the version root (via `reg_skip_name`-style
  handling) so adding an artifact never changes the pinned source
  checksum. `.prlib` reads use their own bounded path (16MiB cap),
  not the 4MiB `cli_read` source path.
- Publish: `reg_publish` gains the prebuilt path — build via
  Steps B+C + `prlib_pack`, write
  `<registry>/<name>/<version>/prebuilt/<target>-abi<abi>.prlib`,
  first-write-wins (existing artifact = reject, immutable),
  owner check via `reg_owners_authorize` exactly as publish/yank.
  Source publish unchanged and still mandatory; a prebuilt may be
  added to an already-published version without touching its
  source tree or checksum. Optional HMAC signature over
  `pirbaba-prlib-v1\n<name>\n<version>\n<target>\n<abi>\n
  <prlib-checksum-hex>\n<source-checksum-hex>\n` reusing
  `reg_hmac_hex`/`reg_sign_key`; SIG section body
  `hmac-sha256:<hex>\n`.
- HTTP: reuse `GET|PUT /packages/<name>/<version>/files/<rel>`
  with `rel=prebuilt/<target>-abi<abi>.prlib` (`reg_safe_rel`
  already accepts the shape), `meta` gains `prlib.<target>.abi/
  checksum/signature/yanked`, index lines gain trailing
  `prlib:<target>:abi<n>:<checksum>`, `PUT …/prebuilt-complete`
  commit marker for artifacts added after `complete`. Old clients
  ignore unknown fields. Per-file body cap for `.prlib` downloads
  in `reg_http_download`.
- Per-target yank: `prebuilt/<target>-abi<abi>.prlib.yanked`
  (`"1\n"`), excluded from new resolution, still fetched for an
  existing lock (mirrors version yank).

### Step E — lockfile

`reg_write_lock`/`reg_parse_lock` gain optional per-package lines,
only when a prebuilt resolved for the consumer target:

```toml
prebuilt_target = "x86_64-linux-elf"
prebuilt_abi = "1"
prebuilt_checksum = "sha256:<whole-.prlib checksum>"
prebuilt_signature = "hmac-sha256:<prlib signature>"
prebuilt_compiler = "0.6.0"
```

Lock `version = 1` stays; old compilers ignore unknown keys and
source-build (correct degradation). Fields live in the widened
chosen record (Step D).

### Step F — fetch

`reg_fetch_all` additionally fetches the locked prebuilt into
`vendor/<name>/prebuilt/<target>-abi<abi>.prlib` with the same
staging discipline (`.pirbaba-http-cache/`), verifying before it
lands: footer checksum == lock `prebuilt_checksum` (via
`prlib_verify` + whole-file SHA-256), META name/version/
`source_checksum` == locked package, signature per design §7.2.
Stamp `.pirbaba-prlib-checksum` mirrors `.pirbaba-checksum`.
Checksum/signature failure is a hard fetch error, never silent
fallback. Fetch never executes, loads, or `chmod +x` the artifact.

### Step G — build-time selection + splice switch

After `reg_auto` in `main()` (call site ~line 39798), before module
expansion, decide per locked package (design §6.4 matrix):
policy `never`/opt-out → source; no locked prebuilt → source;
target mismatch → source (note); ABI mismatch → source (note);
`source_checksum` mismatch → hard error (tamper/mixup);
`strict` + compiler mismatch or unverified signature → source/
error per policy; else PREBUILT. `always` turns any mismatch
into an error. Re-verify the artifact at selection time (vendor
tree may have changed since fetch).

- Decision table in new `g` slots consulted by `mod_splice`:
  when the `use` name matches a PREBUILT package, splice IFACE
  (+ GENERIC_SRC) instead of `vendor/<name>/src/lib.prr`, with a
  distinct origin file-id so `priv` checks keep working. The OBJ
  path joins the link list: Phase A forces the `cli_cc` route
  with extracted OBJs added to its argv in dependency order
  (missing `cc`: `auto` falls back to source with a note,
  `always` errors). `check` mode checks against IFACE, links
  nothing. Subset targets (`backend_compile` arm64/wasm/windows/
  macos) never select prebuilts in v1.
- Cache key: `tool_cache_key` must additionally hash the
  per-package decision + `prebuilt_checksum` + target/ABI/policy —
  lock hash alone is insufficient (`--prebuilt=never` vs `auto`
  decide differently under the same lock).
- Diagnostics: one line per package in the command language
  (`prebuilt foo 1.1.0 (x86_64-linux-elf, abi 1)` /
  `source foo 1.1.0 (no prebuilt for target)`). No silent binary
  substitution; unsigned/unverified prebuilt note every build
  under `auto`, verified signature required under `strict`.

### Step H — CLI (trilingual 1:1:1)

New surface through `reg_cmd` flag parsing (modes: add
`inspect`=7, `verify-prebuilt`=8 beside add/fetch/publish/update/
yank/unyank/owners = 0..6), `main()` dispatch, and all three help
blocks. A spelling in one language only is a bug.

| English | Banglish | Bangla |
|---|---|---|
| `publish --prebuilt <target>` | `prokash --age_toiri <target>` | `প্রকাশ --আগে_তৈরি <target>` |
| `build --prebuilt=auto\|always\|never\|strict` | `banao --age_toiri=nije\|shobshomoy\|kokhono_na\|kora` | `বানাও --আগে_তৈরি=নিজে\|সবসময়\|কখনো_না\|কড়া` |
| `inspect <file.prlib>` | `dekho <file.prlib>` | `দেখো <file.prlib>` |
| `verify-prebuilt <name>` | `age_toiri_jachai <name>` | `আগে_তৈরি_যাচাই <name>` |

Policy flag also on `run|test|check` and their Banglish/Bangla
spellings; default `auto`. Reused unchanged: `--registry|
--bhandar|--ভাণ্ডার`, `--sign-key|--shakkhor_chabi|--স্বাক্ষর_চাবি`,
`--token|--gopon_chinho|--টোকেন`, `--user|--byaboharkari|
--ব্যবহারকারী`, `--target|--lokkho|--লক্ষ্য`, `--link|--linko|
--লিংক`, `--obj|--bostu|--বস্তু`. Manifest knobs parsed in
`reg_parse_manifest`: `[package] prebuilt = ["x86_64-linux-elf"]`,
per-dependency `foo = { version = "^1.0.0", prebuilt = false }`.
All diagnostics via `reg_msg`/`reg_err`/`cli_msg` in three
languages. `inspect` prints header/META/SYMS and verifies the
footer, never executes. `verify-prebuilt` rebuilds from
`vendor/<name>` source and compares checksums (reproducibility:
sorted META/SYMS/IFACE, no timestamps/paths/hostnames, zeroed
padding, deterministic label numbering).

### Step I — docs

LANGUAGE.md §9 gains the prebuilt rules/limits (design §11);
`docs/BINARY_PACKAGES.md` status flips per phase and its §2.3
footer size is corrected 36→40. BN/Banglish wrappers for
`std/prlib.prr` (1:1:1) before it joins `std/std.prr`.

## 4. Generics / inline / closures policy

- **Generics** (fn/struct/enum/methods/impls): monomorphized at
  the use site from templates — never prebuilt in v1. Templates go
  to GENERIC_SRC and compile in the consumer as today. A generic
  type's layout must still match across the boundary: its
  definition ships in IFACE, instantiations are consumer-side.
- **Inline functions**: expanded into the caller (with interval
  specialization) — GENERIC_SRC, same as generics. An exported
  `inline fn` is never an OBJ symbol.
- **Const fn / macros / derive / trait default methods**:
  evaluated or synthesized as generated source at compile time —
  GENERIC_SRC (macros/derive targets) or IFACE (trait definition
  incl. defaults). Never prebuilt.
- **Closures**: closure-typed exports beyond plain `fn` pointers
  are not prebuilt in v1 (env layout unfrozen); demote to
  GENERIC_SRC/source with a diagnostic. Internal closure use
  inside a prebuilt body is fine — it compiles into OBJ as long
  as no unfrozen layout crosses the boundary.
- **Async fn exports, `dyn` vtable exports**: same demotion until
  state-machine/vtable layouts are frozen under the ABI version.
  Internal async/dyn use is fine.
- Everything demoted still works: GENERIC_SRC is spliced and
  checked/monomorphized in the consumer, and whole-package source
  fallback (`--prebuilt=never`, mismatch, absence) is always one
  flag away. Partially-prebuilt packages set header flag bit1 so
  tooling reports them honestly.

## 5. Test plan

Prototype already covers: SHA-256 vectors, escape/mangle,
syms build/validate (incl. unsorted reject), pack/verify/unpack
round-trip, META accessors, ABI/target/compiler selection codes,
determinism (byte-identical repack), tamper/magic/truncation
rejection, GENERIC_SRC flag, unknown-target pack rejection,
every-byte-flip + every-truncation rejection, independent Python
parse. Remaining, per integration step, in `tests/run.sh` registry
style (exit-42 cases, tamper rejection, trilingual commands) and
`tests/registry_http_server.js` for HTTP:

- Format fuzz corpus entry: truncations/flips/crafted headers
  (overlap, huge counts, unknown section/algorithm, bad mangling,
  non-zero reserved) are clean errors, oracle exit 0/1, never
  crash/hang; caps rejected.
- Publish/fetch: local + HTTP `--prebuilt`, lock gains
  `prebuilt_*`, duplicate artifact rejected, adding a prebuilt to
  a published version leaves source checksum/old locks valid,
  non-owner upload refused, per-target yank semantics.
- Selection matrix: exact match links prebuilt and skips bodies
  (prove it: vendored body made uncompilable-but-interface-
  identical after fetch — build succeeds, `--prebuilt=never`
  fails); wrong target/ABI/missing/`never`/opt-out → source with
  note; `always`+mismatch → error; `strict`+unsigned/different
  compiler; mixed graphs; same fn name in two packages and in
  consumer links without collision (mangling).
- Boundary semantics: struct return (sret `%r10`), `&str`, `f64`,
  enum/Option/Result payloads, `priv` field access from consumer
  rejected, Drop/defer + panic unwind crossing into consumer
  `catch_unwind`, trap exit 101, GENERIC_SRC generic/inline/
  const-fn/macro items work, async/dyn/closure exports demoted
  with diagnostic. EN/Banglish/Bangla exit-42 where linguistic.
- Security: flipped byte in OBJ/META/SYMS rejected at fetch and
  at build; `source_checksum` mismatch hard error; signature
  valid/wrong-key/unsigned/signed-no-key matrix; hostile artifact
  fetch executes nothing (no marker file, no `+x`); path-traversal
  `rel` rejected by `reg_safe_rel`.
- Reproducibility: publish twice from clean trees →
  byte-identical; `verify-prebuilt` passes genuine, fails
  rebuilt-from-modified-source.
- Compatibility: old lock + new compiler → source; new lock +
  old compiler → source; stage0 vendor build unchanged;
  bootstrap stage2==stage3 byte-identical; full `tests/run.sh` +
  fuzz gate green; compile-time bench shows the prebuilt path
  actually skipping package codegen (measure, BENCH.md style).

## 6. Honest limits

- **No separate compilation exists yet.** The prototype is a
  container + verifier only. There is no library-mode codegen, no
  IFACE extraction, no registry/lockfile/fetch/selection wiring,
  and no linker that consumes OBJ: the own assembler emits
  absolute-addressed `ET_EXEC` only, and FFI `--obj` is
  whole-program via `cc` with the runtime embedded. Until Steps
  B–G land, a `.prlib` cannot be produced from a real package or
  consumed by a build.
- **Phase A needs `cc`** on the consumer machine; pure-source
  builds need nothing. Phase B (own `ET_REL` + linker) removes
  that and is substantial work — do not claim it when Phase A
  lands. Stage0 never consumes prebuilts; vendored source is its
  path, which is why source always ships.
- **v1 target is `x86_64-linux-elf` only**; subset targets have
  no packages at all today. No shared libraries/dynamic linking,
  no binary-only packages, no cross-version symbol reuse, no
  compression, no public-key signing (HMAC shared-secret, same
  limits as source signing; first resolve is TOFU against the
  registry).
- **A prebuilt body is not re-checked** by the consumer's
  compiler (borrow/type/unsafe rules). Mitigations are checksum,
  signature, source-binding, reproducibility, and
  `--prebuilt=never`. OBJ validation in the prototype is header
  fields only; the Phase B linker must validate relocations with
  full paranoia (crafted OBJ = classic linker-exploit vector).
- **ABI is versioned but young**: selection records the exact
  compiler version; `strict` requires it to match. If `auto`
  (target+ABI only) proves optimistic, tightening it is a policy
  change, not a format change.
- **Prototype-specific**: EN only (BN/Banglish wrappers owed,
  §Step I); not in `std/std.prr`; SHA-256 is arithmetic and slow
  relative to stage1's `reg_sha256_hex` (fine at artifact sizes,
  ~820B artifact verifies instantly; an 8MiB OBJ will be
  noticeable — measure before wiring fetch to it, or port to the
  table-driven approach); symbol builder does not sort (caller
  order, validate rejects); handles are raw slot buffers with no
  type safety beyond the accessors.
