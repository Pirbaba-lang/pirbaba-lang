# Pirbaba compiler layout

Two compilers implement the same language, trilingual 1:1:1:

- **Seed** (`seed/`): hand-written x86-64 assembly, syscalls only,
  no libc. `seed/main.s` is the entry point; it `.include`s the
  named seed modules in order. Build it with
  `sh scripts/build-seed.sh pirbabac` (or `make seed`); the
  assembler needs `-I compiler/seed` for the includes.
- **Self-hosted** (`main.prr` + `*.prr` modules): written in
  Pirbaba. `main.prr` splices the modules below with `use`, in
  order, then defines `main`. The seed compiles it once; after
  that it compiles itself with no external toolchain
  (stage2 == stage3 byte-identical, asm and ELF, in the suite).

Module order is the original single-file order; bodies were split
at section boundaries without reordering, so the generated
assembly for the compiler itself is unchanged by the split.

## Self-hosted modules (`compiler/*.prr`)

| Module | Contents |
|---|---|
| `main.prr` | header, module splice order, CLI entry `main` |
| `decls.prr` | forward declarations, diagnostics, lexer helpers |
| `modules.prr` | `mod`/`use` import expansion, file-origin table |
| `preprocess.prr` | macros, attributes/derive, `cfg`, const eval |
| `borrow.prr` | CFG borrow/move state, disjoint fields, NLL, loan liveness |
| `ownership.prr` | Drop, Send/Sync/Pin/variance, drop check |
| `types.prr` | struct/enum/match, generics, struct return |
| `optimize.prr` | interval analysis, prescans, xmm-resident f64 |
| `types_ext.prr` | tuple/slice/char/f32/int widths/SIMD |
| `closures.prr` | closures, capture modes, stackless async |
| `codegen.prr` | inlining, expression/statement/function codegen |
| `traits.prr` | traits/impl/methods, dyn dispatch |
| `ffi.prr` | `extern "C"` import/export |
| `assembler.prr` | own assembler, ELF writer, ET_REL linker |
| `cli.prr` | build/run/test/fmt/check, manifest, FFI CLI |
| `lsp.prr` | language server (diagnostics/hover/completion) |
| `registry.prr` | package registry, lockfile, signing, owners |
| `ed25519.prr` | Ed25519 public-key signing (source-level constant-time hardening) |
| `prebuilt.prr` | binary reusable libraries (`.prlib`) |
| `miri.prr` | UB-check interpreter (subset) |
| `tooling.prr` | debug info, build cache, lint, doc |
| `targets.prr` | ARM64/Wasm/Windows/macOS subset backends |

`std/tls.prr` is also spliced into the compiler (registry HTTPS
transport) via the `../std` module search path.

## Seed modules (`compiler/seed/*.s`)

`main.s` (header, entry `_start`), then in include order:
`output`, `lexer`, `modules`, `preprocess`, `borrow`, `panic`,
`optimize`, `types_ext`, `traits`, `closures`, `ffi`, `prescan`,
`codegen`, `data` (rodata/bss tables). They mirror the
self-hosted modules above where the seed implements the same
feature; the seed has no CLI/registry/LSP/targets (it is only
the bootstrap).
