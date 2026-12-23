# Subset targets: wasm32, ARM64, Windows PE32+, macOS Mach-O

`src/targets.rs` emits four subset artifacts from the reference
IR. This is the Rust-compiler counterpart of the assembly
compiler's subset targets (`compiler/targets.prr`), narrowed to
what the IR can prove scalar. It is a library API
(`pirbaba::targets::emit`) and is wired into the CLI:
`build --target arm64|wasm|windows|macos` (Banglish `--lokkho`,
Bangla `--লক্ষ্য`), `check --target …` (validates, writes
nothing), and `--target-lib` for wasm/arm64, whose emitters
already export every function and accept a library with no
`main`. `--target-lib windows|macos` is an honest diagnostic:
the PE32+ DLL export directory and Mach-O dylib export trie are
not in this emitter core, and an executable is never written
under a library flag. Out-of-subset programs get the assembly
subset refusal line in the CLI language plus the emitter's named
reasons (the detailed reasons are still English only).

## Verification state (read this first)

**Nothing here is run-verified.** No artifact has run on
Windows, macOS, ARM hardware, an emulator, or a real
WebAssembly runtime. What CI proves (`tests/targets.rs`):

- wasm32: byte structure (magic, sections, exports) and
  execution of the emitted bytes by a test-local interpreter
  for the emitted opcode subset, compared against the IR
  interpreter on subset programs including trap cases. That is
  evidence about the bytes, not a runtime run.
- ARM64: assembly text shape (labels, checked arithmetic,
  trap exit). It is not assembled in CI.
- PE32+ / Mach-O: byte-level header/section/entry structure,
  including that the entry call lands on `main`'s prologue.

MIGRATION gate 7 (run-verified artifacts per target) is **not**
passed by this slice, for the same reason it is not passed by
the assembly compiler's subset targets.

## The subset

Accepted, mirroring `compiler/targets.prr`:

- `i64` and `bool` values (bool is 0/1 in one word), unit
  returns read as 0.
- Functions, calls, recursion; at most **8 parameters** per
  function and **512 functions** per program (assembly caps).
- `let`/`mut`/assignment, `if`/`else`, `while`, `break`,
  `continue`, short-circuit `&&`/`||` — as lowered to CFG
  blocks; any CFG shape is emitted, no block is dropped.
- `+ - * / % & | ^ << >>`, comparisons, unary `-`/`!`,
  casts to `i64`/`bool`.
- `panic!(...)` as a trap (the code is not preserved).
- Trilingual source works insofar as the frontend lowers it to
  the same IR; diagnostics from this module are English only,
  which is a 1:1:1 gap to close before CLI exposure.

Traps, matching the IR interpreter on every target: overflow
of `+`/`-`/`*`/unary `-`, division or remainder by zero,
`i64::MIN / -1` and `i64::MIN % -1`, shift amounts outside
`0..64`. Trap form per target: wasm `unreachable`, ARM64 exit
101, x86-64 `ud2`.

Rejected with a diagnostic, never approximated: strings and
`&str`, `f64`, `char`, structs, enums (incl. `Option`/`Result`
and `?`), arrays, tuples, ranges, closures, methods, globals
and module consts, references that escape a variable cell
(`&x` passed, returned, stored, or compared — so `&mut i64`
parameters are out), function values, indexing, field access,
and every std builtin including printing. A program in this
subset therefore communicates only through its return value.

Known gaps against the assembly subset, which later grew
extern imports, string-literal rodata, static buffers,
load/store intrinsics, `&local` addresses (x86/ARM), library
exports (PE DLL export directory, Mach-O dylib trie), and
per-function variable caps of 256: none of those exist here
yet. One deliberate deviation: the slot cap is **1024 IR
locals per function** (temporaries counted), where the
assembly cap counts 256 source variables.

## Per-target shape and limits

### wasm32 (`Target::Wasm32`, `.wasm`)

- No imports, no memory, no start section, no WASI. Every
  function is exported by source name as `(i64 * arity) -> i64`;
  `main` is `() -> i64` and the host reads the exit value from
  the return. Library shape (no `main`) is accepted.
- CFG is a dispatch loop over a block-state local. Correct for
  arbitrary CFG; not an optimizing structuring pass, and loop
  performance will not resemble the SSA backend's.
- Checked arithmetic is explicit (wasm wraps): overflow
  predicates for `+`/`-`, a divide-back check for `*`, range
  checks for shifts (wasm would mask the count).

### ARM64 (`Target::Arm64`, `.s`)

- AArch64 Linux assembly text for GNU `as`/`ld`, AAPCS
  arguments in `x0..x7`, result in `x0`, slots in a stack
  frame. Every function is `.globl` by source name; with a
  `main`, `_start` calls it and exits with its value (Linux
  `exit` syscall, so the OS truncates to 8 bits). Library
  shape (no `main`, no `_start`) is accepted.
- Overflow: `adds`/`subs` + `b.vs`; multiply via `smulh`
  sign-extension comparison. Not assembled in CI.

### Windows PE32+ (`Target::WindowsPe32Plus`, `.exe`)

- x86-64 console executable, one `.text` section, **no
  imports**, no relocations, checksum 0, NX-compatible, not
  ASLR-opted-in (the code itself is position-independent
  rel32). Requires a zero-argument `main`.
- Entry calls `main` and returns its value in `rax` to the
  loader; there is no CRT and no `ExitProcess` import, so the
  process exit code rests on loader thread-exit behaviour.
  That assumption is exactly the kind of thing only a real
  Windows run can settle.

### macOS Mach-O 64 (`Target::MacosMachO64`)

- x86-64 `MH_EXECUTE`: `__PAGEZERO`, `__TEXT/__text`,
  `LC_LOAD_DYLINKER`, `LC_BUILD_VERSION` (macOS 11.0),
  `LC_MAIN`. No code signature, no imports. Requires a
  zero-argument `main`.
- Entry calls `main` and exits via the BSD `exit` syscall
  (`0x02000001`) with its value. arm64 macOS is not emitted;
  it would also need code signing this slice does not do.

The x86-64 code shared by PE32+ and Mach-O uses an internal
calling convention (arguments in `rcx, rdx, r8, r9, r10, r11`,
then caller-pushed stack slots; result in `rax`). It is not
the Win64 or SysV ABI and must not be called from outside.

## What would close the gaps

1. Run each artifact somewhere real in CI: a wasm runtime for
   the module, `qemu-aarch64` (or cross `as`/`ld` + emulator)
   for ARM64, Windows and macOS runners for PE/Mach-O, with
   stdout/exit compared against the host build (gate 7).
2. PE32+ DLL / Mach-O dylib `--target-lib` shapes, and
   translating the detailed subset diagnostics (the refusal
   line is trilingual; the named reasons are English only).
3. Widen the subset toward the assembly one (externs, string
   rodata, buffers, printing via imports/syscalls) one
   measured slice at a time, each with its own run proof.
