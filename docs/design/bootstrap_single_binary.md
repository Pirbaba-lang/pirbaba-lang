# 95 — Bootstrap: The Single `pirbaba` Binary (v2)

> **Status: SPEC ONLY — NOT IMPLEMENTED.**
> No `pirbaba` binary, compiler, embedded runtime, assembler, or ELF writer
> exists yet. Nothing in this document is a claim of working code, measured
> performance, or measured safety. Every number below is a *target/gate to be
> measured*, not a result. This slice writes this document and nothing else.

Governed by `CHARTER.md`:

1. Trilingual 1:1:1 — English = Bangla script = Banglish, no subset.
2. Fast as C — measured vs `gcc -O2`, geomean reported, no claim without numbers.
3. Memory-safe as Rust — ownership/borrow, no null, bounds-checked, `unsafe` explicit.
4. Compile fast as Go — measured compile time every step.
5. Assembly-written bootstrap seed; self-hosting endgame.
6. Accurate over volume. Bootstrap only, then ask the user.

---

## 1. Goal

One file the user downloads/copies, named exactly:

```text
pirbaba
```

That single executable is the whole toolchain for the bootstrap:

```text
pirbaba build   # .prr source  -> native executable
pirbaba run     # build + execute, forwarding args and exit code
pirbaba test    # discover, build, and run tests
pirbaba fmt     # canonical formatting, in place or --check
```

Hard requirements of "single binary":

- **No external assembler, linker, or C compiler at build time.** The binary
  must not invoke `as`, `ld`, `gcc`, `cc`, `clang`, `nasm`, or any other
  program to produce an executable. It encodes machine code itself (§6) and
  writes the ELF file itself (§7).
- **No runtime dependency for produced programs.** A program built by
  `pirbaba build` must run on a bare Linux x86-64 system with no libc, no
  dynamic loader, and no Pirbaba installation. The runtime is embedded in the
  produced executable (§5), not loaded from a shared library.
- **Copy-and-run.** Copying the one `pirbaba` file to an empty directory on a
  compatible machine (Linux, x86-64) is a complete installation. No installer,
  no registry, no environment variables required, no sibling data files.
  Standard library source, if shipped, is embedded in the binary (e.g. in
  `.rodata`), not read from a path relative to the executable.
- **Self-hosting endgame, not bootstrap claim.** The bootstrap seed is written
  in x86-64 assembly (charter §5). The endgame is `pirbaba` compiling its own
  source into the next `pirbaba`. That is a later gate (§11, M6); it is not
  claimed here and must not be reported as done until stage-2 output is
  byte-compared / behaviour-compared against stage-1.

### 1.1 Non-goals for the bootstrap

Explicitly out of scope until separately ordered; listing them prevents
silent scope creep and fake "done" claims:

- Targets other than **Linux x86-64** (no Windows/macOS/ARM, no cross-compile).
- Dynamic linking, `PT_INTERP`, linking foreign `.o`/`.a`/`.so` files, FFI to C.
- DWARF debug info, profiler integration, package manager / registry, LSP.
- Threads, async runtime, garbage collector (ownership model instead, §5.4).
- Optimising compiler passes beyond what §10's measured gates require.
- Parsing GNU-assembler syntax as user input. The assembler is internal (§6).

---

## 2. Command surface

```text
pirbaba <command> [options] [args]
pirbaba --help | -h | help [command]
pirbaba --version | -V
```

Global rules:

| Rule | Specification |
|---|---|
| Language | `--lang en\|bn\|banglish`, else `PIRBABA_LANG`, else `LANG`, else English. Help text, errors, and diagnostics exist 1:1:1 in all three (charter §1). A missing translation is a build failure of the toolchain's own test suite, not a fallback to English. |
| Exit codes | `0` success; `1` user-program / test failure; `2` usage error or compile error; `3` internal compiler error (ICE). `run` propagates the child exit code verbatim (§3.2). |
| Streams | Program output → stdout. Diagnostics, progress, ICE reports → stderr. `fmt` without `--write` writes formatted source to stdout and nothing else there. |
| Colour | Colour only when stderr is a TTY and `NO_COLOR` is unset; `--color=never\|always\|auto` overrides. Never colour in piped output (CI logs stay clean). |
| Determinism | Same source + same flags + same `pirbaba` version ⇒ byte-identical output executable (§7.4). No timestamps, absolute paths, or hostnames embedded by default. |
| No network | No command accesses the network. Ever, in the bootstrap. |
| No config file required | Flags > environment > defaults. A config file may be added later; absence must never be an error. Invalid flag/env values: diagnostic + exit `2`, never panic, never silent clamp. |

Unknown command or flag: diagnostic naming the offending token, a
"did you mean" suggestion when edit distance is small, exit `2`. Never a
stack trace for user error. An ICE (exit `3`) prints: version, the input file,
a minimal "this is a compiler bug" message in the selected language, and
nothing that leaks host paths beyond what the user typed.

---

## 3. Subcommands

### 3.1 `pirbaba build`

```text
pirbaba build [FILE.prr | DIR] [-o OUTPUT] [--release | --debug]
              [--emit=exe|asm|obj] [--target=x86_64-linux] [-v]
```

- Input: a single `.prr` file, or a directory whose entry file is
  `main.prr` (provisional name — to be confirmed with the language slices;
  do not hard-code a second convention). Default input: current directory.
- Output: default `./<input-basename>` (no extension), mode `0755`.
  `-o` overrides. Refuse to overwrite the input source file.
- `--debug` (default): bounds checks on, integer-overflow checks on, panic
  messages carry file/line. `--release`: checks that the type/borrow system
  has *proven* redundant may be elided; unproven bounds/overflow checks stay.
  Release must never silently become memory-unsafe (§10.3).
- `--emit=asm`: write the compiler's own assembly *text* (for humans/debugging)
  and stop. This text is output only; the normal path never round-trips
  through an external assembler. `--emit=obj`: write the internal object
  form (§6.3) for inspection. Default `--emit=exe`.
- `--target`: only `x86_64-linux` is accepted in the bootstrap; any other
  value is a clean exit-`2` diagnostic, not a half-working code path.
- On compile error: no output file is created, and a pre-existing output file
  is left untouched (build to a temp file in the output directory, rename on
  success — never leave a truncated executable behind).
- `-v`: print the pipeline stages and timings to stderr (lex / parse / check /
  codegen / assemble / link-write), so compile-time claims (§10.2) are
  inspectable per stage.

Pipeline (all inside the one binary):

```text
.prr source
  -> lexer            (trilingual keywords normalised to one token set)
  -> parser           (AST, spans on every node for diagnostics)
  -> checker          (types, ownership/borrow, no-null, definite-init)
  -> IR               (small, typed, explicit control flow)
  -> x86-64 codegen   (instruction selection + register allocation)
  -> own assembler    (encode bytes, resolve labels/fixups)      §6
  -> internal linker  (merge runtime + user code, relocations)   §5.2
  -> own ELF writer   (headers, PT_LOAD segments, entry point)   §7
  -> executable file  (chmod +x, atomic rename)
```

### 3.2 `pirbaba run`

```text
pirbaba run [FILE.prr | DIR] [--release | --debug] [-- ARGS...]
```

- Builds exactly as `build` does, into a cache/temp location (never clobbering
  a user's `./<name>` file), then `exec`s the result.
- Everything after `--` is passed verbatim as the program's argv. `pirbaba`
  flags after `--` are the program's, not the compiler's.
- The program inherits stdin/stdout/stderr. `pirbaba run` exits with the
  program's exit code; if the program dies by signal, `pirbaba` re-raises /
  reports that signal conventionally (exit `128 + signo` at minimum) so shell
  scripts see the truth.
- Compile error ⇒ program is not run, exit `2`. There is no "run the old
  binary anyway" fallback.
- Cache: keyed by hash of (source inputs, flags, compiler version). A cache
  hit must be indistinguishable from a rebuild. `--no-cache` forces rebuild.
  Cache lives under the user's cache dir; a read-only home must degrade to a
  temp dir, not an error.

### 3.3 `pirbaba test`

```text
pirbaba test [PATH...] [--filter SUBSTRING] [--list] [-j N]
             [--timeout SECONDS] [--release | --debug]
```

- Discovery: files matching `*_test.prr` under the given paths (default:
  current directory, recursively, skipping hidden dirs), plus a `tests/`
  directory if present. The test-declaration syntax itself belongs to the
  language slices; this spec fixes only the runner contract. Provisional
  marker: a function annotated as a test (exact spelling TBD with those
  slices — runner must not invent a second, incompatible marker).
- Each test **file** is built and run as its own process, so a crash/panic in
  one file cannot mask results in another. Within a file, tests run in
  declaration order unless `-j` parallelises across files.
- Output: one line per test — `ok` / `FAIL` / `timeout` — with the test name;
  failures show the panic/assert message and source location. Final summary:
  `passed / failed / total` and wall time. `--list` prints names, runs nothing.
- `--filter` runs only tests whose name contains the substring; a filter that
  matches nothing is exit `1` with a message (a typo must not look like green).
- `--timeout` (default 60 s per file): a hung test is killed and reported as
  `timeout`, counted as failure. The runner itself must never hang.
- Exit `0` only if every discovered (and filter-selected) test passed.
  Zero tests discovered ⇒ exit `1` with "no tests found" (empty green is a lie).
- Tests are compiled with the same checker as `build`; a compile error in a
  test file is reported as that file failing, other files still run.

### 3.4 `pirbaba fmt`

```text
pirbaba fmt [FILE.prr ...] [--check | --write] [--stdin]
```

- Canonical formatting of `.prr` source: indentation, spacing, line breaks,
  trailing newline, no trailing whitespace. One style, no style options in
  the bootstrap (options are where formatters go to die).
- Default (files given, no flag): print formatted output to stdout, modify
  nothing. `--write`: rewrite files in place (atomic temp+rename).
  `--check`: modify nothing; exit `1` and list files that would change —
  this is the CI gate form. `--stdin`: read stdin, write formatted to stdout
  (editor integration).
- **Idempotent:** `fmt(fmt(x)) == fmt(x)` for every input, proven on the test
  corpus (§9). **Semantics-preserving:** formatting never changes tokens,
  only whitespace/layout; comments are preserved and stay attached to the
  code they documented.
- **Language-preserving:** `fmt` must not translate the author's chosen
  language. Bangla-script keywords stay Bangla script, Banglish stays
  Banglish, English stays English (charter §1 is parity of capability, not
  forced conversion). Mixed-language files keep each token as written.
- Unparseable input: diagnostic with span, exit `2`, file untouched —
  a formatter must never destroy source it cannot parse.

---

## 4. Trilingual surface (charter §1 applied to the binary)

- Every keyword, type name, builtin, CLI flag help string, and diagnostic
  message has exactly three forms: English, Bangla script, Banglish. The
  lexer accepts all three in the same file; the checker and codegen see one
  normalised token set, so language choice cannot change semantics.
- Diagnostics are keyed by a stable message ID internally; the three texts
  are data. The toolchain test suite fails if any ID lacks any of the three
  texts, or if placeholders (`{name}`, `{line}`…) differ between languages.
- Numbers/identifiers: identifiers may be written in Bangla script; the lexer
  is UTF-8 throughout. Invalid UTF-8 in source is a span diagnostic, not a
  crash. (Exact identifier character set: language slices own this; the
  binary must not assume ASCII anywhere.)

---

## 5. Embedded runtime

Produced programs contain a small runtime, linked in by the internal linker.
It is *embedded*: its code is part of the `pirbaba` binary (as pre-encoded
bytes or generated by the same codegen) and copied/merged into each output.
No `.a` file on disk, no libc, no dynamic loader.

### 5.1 Contents (bootstrap minimum)

| Module | Responsibility |
|---|---|
| `start` | `_start` entry: read `argc`/`argv`/`envp` from the initial stack, align stack to ABI, initialise runtime, call user `main`, exit with its code. |
| `sys` | Raw Linux syscall wrappers: `read`, `write`, `openat`, `close`, `exit_group`, `mmap`, `munmap`, `clock_gettime`, `getrandom` (as needed). No libc wrappers anywhere. |
| `alloc` | Allocator over `mmap`: size-classed free lists or arena + free list (decision at M3, §11). Deterministic behaviour; allocation failure is a defined panic, never a null deref (there is no null). |
| `panic` | Bounds-check failure, overflow (debug), explicit panic/assert: print message + file/line to stderr, exit non-zero (`101` proposed, matching no existing claim — confirm before freezing). No unwinding in the bootstrap; destructors/`Drop` semantics on panic are a language-slice decision, stated honestly when made. |
| `io` | Buffered stdout/stderr writers, stdin reader, print of ints/floats/strings/bools (float formatting correctness is its own test area, §9). |
| `str` | String/slice representation: pointer + length, always bounds-checked, UTF-8 validated at construction boundaries. No NUL-termination assumption internally. |
| `args` | `argv`/`envp` exposed to user code as checked slices of strings. |
| `mem` | `memcpy`/`memset`/`memmove` equivalents (compiler may inline small copies; runtime provides the general case). |

Explicitly **not** in the bootstrap runtime: threads, GC, reflection,
exceptions/unwinding, locale, timezone database, TLS/crypto, networking stack
beyond raw syscalls if a later slice orders it. Absence must be documented in
user-facing docs, not discovered by users.

### 5.2 Internal linking

- The linker merges: user code section(s), runtime code, read-only data
  (string literals, embedded stdlib constants), writable data, BSS.
- Symbol resolution and relocation are internal data structures; the only
  relocation kinds needed are those the codegen/assembler emit (§6.2):
  RIP-relative 32-bit, absolute 64/32-bit (minimised), relative branch 32-bit.
- Dead-code stripping: runtime modules not referenced by the program are
  omitted. A hello-world must not carry the whole runtime (§10.4 size gate).
- Duplicate/undefined symbol = ICE or a named diagnostic, never a silently
  wrong executable.

### 5.3 Startup/exit contract

- `_start` receives the kernel stack layout (`argc`, `argv[]`, `envp[]`,
  auxv). Runtime records argv/envp, zeroes BSS is *not* needed (kernel maps
  zero pages for the BSS tail of `PT_LOAD`, §7), initialises allocator lazily
  or eagerly (M3 decision), calls `main`.
- `main` return value → exit code (masked to 8 bits by the kernel, as usual).
  Falling off `main` without a value ⇒ exit `0` only if the language spec
  says so; otherwise it is a compile error, not runtime UB.
- Stack: main thread uses the kernel-provided stack; stack overflow must not
  silently corrupt memory — guard page is the kernel's; a stack-probe /
  explicit check for large frames is an M4 hardening item, tracked openly.

### 5.4 Safety model the runtime must uphold (charter §3)

- No null references: absence is an `Option`-like type; the runtime never
  manufactures a null pointer for user code to dereference.
- Every slice/string index is bounds-checked unless the checker proved it
  in-range; failure is the defined panic above, in debug *and* release.
- Ownership/borrow rules are enforced at compile time by the checker; the
  runtime allocator must still be robust (no double-free reachable from safe
  code; `unsafe` blocks are explicit, greppable, and the only place raw
  pointers may be dereferenced).
- Integer overflow: checked in `--debug`; in `--release` either checked or
  defined-wrapping per the language spec — but never UB, and the choice is
  documented and tested, not accidental.

---

## 6. Own assembler

The assembler is an internal encoder, not a user-facing GNU-as clone.

### 6.1 Design

- Input: the codegen's instruction list (structured operands: registers,
  immediates, memory operands with base/index/scale/displacement, label
  references). Not text. (`--emit=asm` renders this list as text for humans.)
- Two passes: pass 1 assigns offsets/sizes and records labels; pass 2 encodes
  bytes and patches fixups. Instruction sizing must be exact in pass 1
  (no relaxation surprises): where a branch could be short or near, the
  codegen/assembler picks one form deterministically (near `rel32` in the
  bootstrap; short-branch relaxation is a later size optimisation).
- Encoding coverage: exactly the instruction subset the codegen emits —
  moves, integer arithmetic/logic, compares/branches, `call`/`ret`,
  stack push/pop, sign/zero extension, shifts, and the SSE2 scalar float
  ops the language exposes. Each supported encoding is table-driven
  (REX / opcode / ModR/M / SIB construction in one place) so a new
  instruction is a table row plus tests, not new ad-hoc bit fiddling.
- Registers: full x86-64 GPR set (`rax`–`r15`, byte/word/dword/qword forms
  as emitted), `xmm0`–`xmm15` for floats. Calling convention: System V AMD64
  argument registers for internal calls too (keeps a future FFI door open
  without paying for it now).

### 6.2 Fixups / relocations emitted

| Kind | Use |
|---|---|
| `rel32` branch/call | `jmp`/`jcc`/`call` to a label |
| RIP-relative `disp32` | access to `.rodata`/`.data` (strings, globals) |
| Absolute `imm64`/`imm32` | only where unavoidable; audited, since it fights PIE (§7.3) |

Unresolved label at end of pass 2 = ICE with the label name. Displacement
overflow (target beyond ±2 GiB) = named diagnostic, never truncated silently.

### 6.3 Internal object form (`--emit=obj`)

A simple, documented, versioned serialisation of sections + symbols +
fixups, for debugging and for the future multi-file build. It is **not**
ELF relocatable format and must not be advertised as linkable by `ld`.
If multi-file compilation later needs real `.o` interop, that is a new,
explicit decision.

### 6.4 Assembler verification

- Golden encoding vectors: for every table row, known-correct byte sequences
  (checked against Intel SDM examples / a reference assembler *in the test
  harness only* — reference tools are test oracles, never build dependencies).
- Round-trip: disassemble emitted bytes in tests (oracle disassembler) and
  compare instruction streams.
- Fuzz: random valid instruction lists must encode without crash; random
  byte mutations of the encoder tables must be caught by the golden vectors.

---

## 7. Own ELF writer

### 7.1 Format (bootstrap)

- ELF64, little-endian, `ET_EXEC`, machine `EM_X86_64`, OSABI `System V`.
- Entry point = address of runtime `_start`.
- Program headers: `PT_LOAD` segments only —
  `R+X` for code+rodata (or separate `R` rodata / `R+X` text if page
  alignment costs are acceptable), `R+W` for data+BSS. **W^X always:** no
  segment is both writable and executable.
- No `PT_INTERP`, no `PT_DYNAMIC`, no dynamic symbol table: the executable
  is fully static and self-contained (§1).
- Section headers: present in `--debug` (`.text`, `.rodata`, `.data`,
  `.bss`, `.symtab` for tooling), optional/stripped in `--release`.
  The kernel ignores them; humans and `readelf` do not.
- Page alignment `0x1000`; segment `p_vaddr ≡ p_offset (mod p_align)` as
  the ELF spec requires. BSS via `p_memsz > p_filesz`.

### 7.2 Layout

```text
ELF header | program headers | .text | .rodata | (page gap) | .data | .bss
^ 0x400000 base (ET_EXEC bootstrap choice, §7.3)
```

Layout is computed by the writer from section sizes; every offset/address is
checked arithmetic (overflow ⇒ diagnostic, not a wrapped header).

### 7.3 `ET_EXEC` now, PIE later — stated honestly

Bootstrap uses `ET_EXEC` at a fixed base: simplest correct writer, and the
codegen already prefers RIP-relative addressing (§6.2). Moving to `ET_DYN`
(static-PIE) later requires auditing absolute relocations and is a named
milestone (M5), not a silent assumption. ASLR for produced programs is
therefore **absent in the bootstrap** and must be documented as such.

### 7.4 Reproducibility

No timestamps, no build-id hash of host data, no absolute paths in the
output by default. Identical inputs ⇒ identical bytes, verified by building
twice in different directories and comparing hashes (§9). If a build-id is
added later, it is a hash of content only.

### 7.5 ELF verification

- `readelf -a` / `file` (test-harness oracles only) parse every produced
  executable in CI; headers checked field-by-field against §7.1.
- Produced hello-world runs in an empty directory with an empty `PATH` and
  no loader present (e.g. minimal container / `chroot`-like test), proving
  §1's no-dependency claim rather than asserting it.
- Truncation/corruption tests: the writer's own size arithmetic is unit-
  tested at boundary values (empty rodata, page-exact text, huge BSS).

---

## 8. Proposed internal layout (not yet created)

For when implementation is ordered — this slice creates none of it:

```text
pirba/
  asm/            bootstrap seed (x86-64 assembly) — charter §5
  src/            compiler source (seed language, later Pirbaba itself)
    main.*        CLI dispatch: build / run / test / fmt
    lex.*  parse.*  check.*  ir.*  codegen.*
    assemble.*    §6 encoder + fixups
    link.*        §5.2 internal linker
    elf.*         §7 writer
    runtime/      §5.1 modules, embedded into the binary
    diag/         message IDs + en / bn / banglish texts (§4)
  tests/          §9 suites + benchmark programs (§10)
  docs/design/        this spec series
```

One binary out; internal modularity is for the authors, not the user.

---

## 9. Test plan

All of the following must exist and run in CI before any "works" claim.
Per workspace law, verification is by GitHub Actions CI (no local-build
claims), and every verdict is reported with its run, pass or fail.

| Layer | What is proven |
|---|---|
| Unit | Lexer (all 3 languages, UTF-8 edges), parser, checker (incl. compile-fail corpus), encoder golden vectors (§6.4), ELF header arithmetic (§7.5), allocator, float formatting. |
| Compile-fail | Programs that must be rejected: use-after-move, double mutable borrow, null construction, out-of-bounds *constant* index, missing return, type mismatch — each in en/bn/banglish, each diagnostic snapshot-tested in all 3 languages. |
| End-to-end | `.prr` → executable → run: hello world, args/env echo, exit codes, stdin/stdout, file I/O, recursion, strings/slices, structs/enums per language slices, panic paths (bounds, overflow, assert) with exact stderr + exit code. |
| CLI contract | §2/§3 behaviours: exit codes, `--` forwarding, `run` signal propagation, `test` filter/timeout/no-tests, `fmt --check/--write/--stdin`, unknown flag suggestions, `NO_COLOR`. |
| `fmt` corpus | Idempotence + token-preservation + comment-preservation + language-preservation on every `.prr` file in the repo and a dedicated nasty-cases corpus. |
| No-external-tools | Build with `PATH` emptied and `as`/`ld`/`gcc` absent (or shimmed to fail loudly if invoked): build must still succeed. This is the §1 proof. |
| Bare-run | Produced executable runs with no loader/libc (§7.5) and after being copied alone to a fresh directory. |
| Reproducibility | Two builds, different dirs/times ⇒ identical SHA-256. |
| Fuzz | Lexer/parser/checker fuzzing (no crash, only diagnostics); safe-code program fuzzing (no segfault — only defined panics); encoder fuzz (§6.4). |
| Differential | Same algorithm in Pirbaba and in C/Rust/Go reference versions (§10) must produce identical output on shared inputs. |

A test that cannot fail is not a test; snapshot/golden files are reviewed
on change, never auto-blessed blindly.

---

## 10. Acceptance criteria — vs C, vs Rust, vs Go

The charter's three comparisons are **measured gates**, staged so the
bootstrap can be honest: correctness first, then tightening numbers.
No stage may be reported as passed without the published measurements
(machine spec, compiler versions, commands, raw timings) in the repo.

### 10.0 Benchmark methodology (applies to all three)

- Fixed benchmark set, same algorithms, idiomatic in each language:
  e.g. fib (recursive + iterative), prime sieve, matrix multiply,
  string processing / word count, sorting, hash-map workload, file I/O,
  hello-world (compile + size). Set is versioned; changing it re-baselines.
- Reference toolchains pinned and recorded: `gcc -O2` (C), `rustc -O` /
  `cargo --release` (Rust), `go build` (Go), `pirbaba build --release`.
- Each measurement: ≥ 10 runs after warm-up, median reported; cold-cache
  compile time reported separately. Geomean across the set is the headline
  number (charter §2), with per-benchmark numbers always shown — a geomean
  must never hide a 10× outlier.
- Same machine, same session, nothing else heavy running. Results committed
  as data (CSV/JSON) plus a summary table, regenerated by a script anyone
  can re-run.

### 10.1 Runtime speed — "fast as C" (charter §2)

| Gate | Criterion |
|---|---|
| Bootstrap (M4) | Correct results on the whole set; geomean runtime ≤ **2.0×** `gcc -O2`; every benchmark's ratio published, including bad ones. |
| v1 target | Geomean ≤ **1.10×** `gcc -O2`, no single benchmark > 1.5× without a written explanation and a filed optimisation task. |
| Claim rule | "Fast as C" may only be said publicly when geomean ≤ 1.0× is measured. Until then the honest sentence is the measured ratio. |

### 10.2 Compile speed — "compile fast as Go" (charter §4)

Measured end-to-end: source → executable, including assemble+link-write
(§6/§7 are part of the product, not excluded to flatter the number).

| Gate | Criterion |
|---|---|
| Bootstrap (M4) | Hello-world cold build ≤ 1 s on the reference machine; geomean compile time ≤ **2.0×** `go build` on the benchmark set; per-stage timings available via `build -v`. |
| v1 target | Geomean ≤ **1.0×** `go build`; incremental/no-op rebuild (cache hit, §3.2) ≤ 50 ms. |
| Claim rule | Same as §10.1: the claim follows the measurement, never precedes it. |

### 10.3 Memory safety — "safe as Rust" (charter §3)

Safety is a pass/fail corpus, not a vibe:

| Gate | Criterion |
|---|---|
| Compile-fail parity | The §9 compile-fail corpus (use-after-move, aliasing mutable borrows, null, definite-init, type errors) is rejected 100%, with diagnostics in all 3 languages. Each corpus case names the Rust rule it mirrors. |
| Runtime checks | Out-of-bounds, overflow (per §5.4 policy), and failed asserts produce defined panics — never segfaults — in debug **and** release, proven by tests. |
| Fuzz | §9 fuzzing finds no memory-safety violation reachable from safe code; any find is a release-blocking bug with a regression test. |
| `unsafe` audit | `unsafe` is explicit and greppable; the stdlib/runtime `unsafe` surface is listed in one audited file. Safe user code cannot forge a pointer. |
| Claim rule | "Safe as Rust" is claimed only for the rules actually implemented and corpus-proven; unimplemented Rust rules (e.g. lifetimes beyond the bootstrap checker, `Send`/`Sync` — no threads yet) are listed as gaps, not implied. |

### 10.4 Binary size & startup (secondary, still measured)

- Hello-world executable size and startup time published alongside §10.1/10.2
  (dead-stripping, §5.2, is what makes this respectable). Bootstrap gate:
  hello-world ≤ 256 KiB, startup indistinguishable from a static C hello
  at measurement resolution. The `pirbaba` binary's own size is reported too.

### 10.5 Functional acceptance (the §1/§3 contract)

The bootstrap is accepted only when **all** hold, each backed by a §9 test:

1. `pirbaba build hello.prr && ./hello` works; `./hello` also works copied
   alone into an empty dir on a bare system (§7.5).
2. Build succeeds with empty `PATH` and no `as`/`ld`/`gcc` present (§9).
3. `run` forwards args, streams, exit code, and signals (§3.2).
4. `test` discovers, filters, times out, and reports truthfully, including
   the no-tests and filter-matches-nothing failures (§3.3).
5. `fmt` is idempotent, comment- and language-preserving, `--check` gates CI (§3.4).
6. Help + a representative diagnostic render correctly in en, bn, and
   banglish; the missing-translation test (§4) is green.
7. Reproducible output (§7.4) verified by hash.
8. §10.1–10.3 bootstrap gates measured and published — pass or fail, in the open.

---

## 11. Milestones (each ends with a reported CI verdict)

| # | Milestone | Exit proof |
|---|---|---|
| M0 | This spec + language-slice specs agreed; open questions (§12) ruled by user. | User approval. No code claimed. |
| M1 | Assembly bootstrap seed: `_start`, syscalls, print, exit; ELF writer emits a runnable hello-world from hand-encoded bytes. | Bare-run test (§7.5); `readelf` oracle check. |
| M2 | Lexer/parser/checker for the bootstrap language subset; trilingual diagnostics skeleton (§4). | Unit + compile-fail corpus green in CI. |
| M3 | Codegen + own assembler (§6) + internal linker + embedded runtime (§5); allocator decision recorded. | End-to-end suite; no-external-tools proof. |
| M4 | `build`/`run`/`test`/`fmt` complete per §3; benchmark harness (§10.0) running. | §10.5 functional acceptance + bootstrap gates measured/published. |
| M5 | Hardening: PIE (`ET_DYN`) audit (§7.3), stack checks, fuzz campaign, size/startup gates (§10.4). | Fuzz + hardening tests green; gaps list updated. |
| M6 | Self-hosting: `pirbaba` compiles its own source; stage-2 vs stage-1 compared. | Reproducible self-build proof. Only now may "self-hosting" be claimed. |

Per charter §6 ("bootstrap only, then ask user for suggestion"): after M4,
stop and ask the user before expanding scope (new targets, package manager,
threads, FFI…). M5/M6 proceed only on the user's word.

---

## 12. Open questions for the user

1. Entry-file convention for directory builds (`main.prr`?) and test-marker
   syntax — owned jointly with the language slices (§3.1, §3.3).
2. Panic exit code (`101` proposed, §5.1) and whether panic runs destructors
   in the bootstrap or aborts immediately.
3. Release-mode integer overflow: checked, or defined-wrapping (§5.4)?
4. Allocator strategy for M3 (free-list vs arena-first) — affects §10.1 numbers.
5. Is `ET_EXEC` (no ASLR) acceptable for the bootstrap, with PIE at M5 (§7.3)?
6. Benchmark set membership (§10.0) — any workload the user specifically
   wants represented before numbers are published?

---

## 13. Honesty ledger

- Implemented today: **nothing in this document.** The repo contains the
  charter, README, and this spec series; there is no binary to run.
- Every performance/safety/size number above is a gate to be measured under
  §10.0, not a result. Reporting any of them as achieved without the
  committed measurements would violate charter §2/§4/§6.
- Known bootstrap gaps, by design: Linux x86-64 only, no ASLR/PIE, no
  threads/GC/FFI/dynamic linking, no DWARF, no package manager (§1.1).
  These are limitations to state to users, not details to omit.
