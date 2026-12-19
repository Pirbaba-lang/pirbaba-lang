# 49 — Codegen Debug Info v2: DWARF, Trilingual Line Tables, Panic Locations

## Status

**UNIMPLEMENTED.** This document is a specification, design, and test plan only.

At the time of writing, the repository contains no Pirbaba compiler, code
generator, DWARF emitter, runtime panic implementation, debugger integration,
or tests for any of them. Nothing in this document may be cited as evidence
that Pirbaba emits debug information, that a debugger can step through a
Pirbaba program, or that a panic reports a correct location. Every behaviour
below is a requirement to be implemented and then measured.

This slice does not define keywords, types, builtins, or diagnostic wording.
Where a user-facing name is needed (a compiler flag, a panic builtin, a
location type), the English, Bangla-script, and Banglish spellings are owned
by the lexicon/diagnostics slices and must be supplied there at full 1:1:1
parity. This document refers to such names abstractly — e.g. "the panic
builtin (EN/BN/Banglish forms)" — rather than inventing spellings.

## 1. Purpose and scope

A Pirbaba program compiled with debug information must be debuggable with
standard tools, with no Pirbaba-specific debugger plugin required for the
baseline experience:

1. **DWARF debug info** in the ELF object/executable, sufficient for source
   breakpoints, single-stepping by line, backtraces with function names and
   inlined frames, and inspection of variables and types.
2. **Line tables** that map machine addresses to source file, line, and
   column correctly for source written in any of the three surface forms —
   English, Bangla script, Banglish — including correct column accounting
   for multi-byte and combining-character text.
3. **Panic locations**: every panic (explicit or compiler-inserted) reports
   the source location a user would point at, in a stable format, and that
   location agrees with what the DWARF line table says for the same address.

In scope for v2 baseline: ELF on x86-64 Linux (the bootstrap target),
DWARF 5, `gdb` and `lldb` as reference debuggers, `addr2line` /
`llvm-symbolizer`-style symbolication, and unwind tables needed for
backtraces.

Explicitly out of scope for the v2 baseline (future slices, not silent
omissions): Windows PDB/CodeView, macOS dSYM, split DWARF (`.dwo`/`.dwp`),
debug-info compression beyond what the linker does by default, and
Pirbaba-specific debugger pretty-printers. Each must be listed as
unsupported in user-facing docs until implemented; none may be implied by
the presence of this spec.

## 2. Principles

- **Language-neutral core, trilingual surface.** Debug info describes
  locations, scopes, types, and values. A location is (file, line, column)
  regardless of which surface form the file was written in. Names recorded
  in DWARF are the names as written in the source (see §5.3); rendering a
  panic message or a diagnostic in EN/BN/Banglish is a presentation concern
  and must never change the recorded location.
- **No runtime cost when disabled, no semantic cost when enabled.**
  Enabling debug info must not change program semantics or, beyond
  alignment/padding noise that is measured and reported, generated code.
  This is the C/Rust norm and is an acceptance criterion (§9), not an
  assumption.
- **Honest degradation under optimisation.** At higher optimisation levels
  some variables will be optimised out and some lines will have no code.
  The compiler must say so through correct DWARF (e.g. no location list,
  `DW_AT_abstract_origin` for inlined instances) rather than emitting
  stale locations that make a debugger lie.
- **Deterministic output.** Same inputs, same flags, same compiler build →
  byte-identical debug sections. No timestamps, absolute build paths, or
  hash-map iteration order may leak in except where explicitly recorded
  and remappable (§6.4).
- **Standard tools first.** If `readelf --debug-dump`, `llvm-dwarfdump
  --verify`, `gdb`, and `lldb` cannot consume it, it is not done, however
  correct it looks to us.

## 3. User-facing controls (to be implemented)

The compiler must expose, at minimum, the following controls. Flag spellings
are placeholders pending the lexicon slice; each must exist in EN, BN, and
Banglish forms with identical semantics, and the three forms must be
interchangeable in a single invocation (last occurrence wins).

| Control | Values | Meaning |
|---|---|---|
| Debug-info level | `0` / `1` / `2` (default: `0` for release profile, `2` for debug profile) | `0`: no DWARF. `1`: line tables + function symbols only (backtraces and panic symbolication work; no variable/type DIEs). `2`: full DWARF (types, variables, lexical scopes, inlined frames). |
| Frame pointers | on/off (default: on at debug level 2 with optimisation off; otherwise target default) | Whether codegen preserves a frame-pointer chain for cheap backtraces. Must be documented as a codegen change, not a debug-info-only change. |
| Path remapping | prefix → replacement, repeatable | Rewrite recorded source paths (DWARF and panic locations alike) for reproducible builds. |
| Strip behaviour | keep / strip debug / strip all | Post-link stripping must not be required to obtain a small binary, and stripping debug info must not break panic locations (§7.4). |

Invalid values are a compile error with a trilingual diagnostic, never a
silent clamp or fallback. The effective debug-info level must be printable
(e.g. in a `--version`/build-info dump) so a bug report can state it.

## 4. DWARF emission design

### 4.1 Format choices

- **DWARF version 5**, 32-bit DWARF format, little-endian, matching the
  x86-64 ELF target. DWARF64 is not emitted in v2; if a compilation unit's
  debug sections would overflow 32-bit offsets, that is a hard compiler
  error naming the unit, not silent truncation.
- **Sections emitted** (level 2): `.debug_info`, `.debug_abbrev`,
  `.debug_line`, `.debug_line_str`, `.debug_str`, `.debug_rnglists`,
  `.debug_loclists`, `.debug_aranges` (optional; emit only if it measurably
  helps debugger startup, and record the decision). Level 1 emits
  `.debug_line` (+ `.debug_line_str`) and symbol-table entries only.
- **Unwind info** (`.eh_frame` with `.eh_frame_hdr`) is emitted whenever
  panics unwind or backtraces are supported, independent of debug level;
  it is not debug info and must not be stripped by "strip debug".
  `.debug_frame` is not emitted in v2 (`.eh_frame` is the Linux norm).
- **Relocations**: in relocatable objects, all cross-section references use
  the standard `R_X86_64_32`/`R_X86_64_64` relocations the linker expects;
  no absolute addresses are baked in before linking.

### 4.2 DIE tree (level 2)

One `DW_TAG_compile_unit` per source module, with at least:

- `DW_AT_producer`: compiler name and version (exact string recorded in
  tests; no build timestamp).
- `DW_AT_language`: the closest registered DWARF language code. Pirbaba has
  no registered code; v2 uses `DW_LANG_C11` only if a tool-compatibility
  test shows a Pirbaba-specific value breaks `gdb`/`lldb` expression
  parsing, otherwise a vendor-range value. The choice, and the test that
  decided it, must be recorded in this document's implementation notes
  before release. Claiming to be C without that test is not acceptable.
- `DW_AT_name` / `DW_AT_comp_dir`: primary source file and compilation
  directory, after path remapping.
- `DW_AT_low_pc`/`DW_AT_high_pc` or `DW_AT_ranges` covering the unit's code.
- `DW_AT_stmt_list` pointing at the unit's line program.

Below the unit:

- `DW_TAG_subprogram` for every function (including generic
  instantiations, each as its own concrete subprogram referencing an
  abstract origin where the design in §4.4 applies), with
  `DW_AT_name`, `DW_AT_decl_file/line/column`, address range(s),
  `DW_AT_frame_base`, return type, and `DW_AT_inline` where applicable.
- `DW_TAG_formal_parameter` and `DW_TAG_variable` for parameters and
  locals, with `DW_AT_location` (register, stack offset, or location list
  over address ranges) or no location when optimised out, and
  `DW_AT_decl_file/line/column` always present.
- `DW_TAG_lexical_block` for nested scopes that own variables, with ranges.
- Type DIEs: base types (with `DW_AT_encoding`, `DW_AT_byte_size`),
  pointers/references, arrays, structs/unions/enums with members
  (`DW_TAG_member`, offsets), function types, and typedef-like aliases
  (`DW_TAG_typedef`) preserving the source-level name.
- `DW_TAG_inlined_subroutine` for every inlined call instance, with
  `DW_AT_abstract_origin`, `DW_AT_call_file/line/column`, and ranges —
  this is what makes backtraces and stepping through inlined code truthful.

Variable location lists must be split at every point where the value moves
(register ↔ stack ↔ constant). A location that is wrong for part of its
range is a correctness bug, not a quality issue.

### 4.3 Pipeline design

Debug info is a by-product of codegen, not a separate pass over the AST:

1. **Spans everywhere.** Every AST/HIR/MIR node that can generate code
   carries a source span (file id, byte offset range). Nodes synthesised by
   the compiler (desugaring, derived code, runtime calls) carry either the
   span of the construct that caused them or an explicit "synthetic" marker
   with a documented attribution rule (§5.4). A node with no span reaching
   codegen is a compiler bug and must fail an internal assertion in debug
   builds of the compiler.
2. **Location map in codegen.** As instructions are emitted, codegen records
   (address offset, span, scope id, inlining stack) tuples. The line program
   and DIE ranges are built from this map after final layout, so branch
   relaxation and alignment padding cannot desynchronise them.
3. **Scope/type registry.** Codegen (or a pre-pass over MIR) assigns each
   scope, variable, and type a stable id; DIEs are emitted from the
   registry, deduplicated per compilation unit. Type DIE deduplication must
   be by structural identity plus name, so two distinct named types with
   identical layout remain distinguishable in a debugger.
4. **Emitter.** A single DWARF writer module owns abbrev-table construction,
   string interning into `.debug_str`/`.debug_line_str`, ULEB128/SLEB128
   encoding, and section layout. It takes the location map and registry as
   input and knows nothing about Pirbaba syntax. This isolation is what
   makes golden-file testing (§8) feasible.
5. **Linker cooperation.** Debug sections are emitted as ordinary
   non-allocatable sections; the compiler must not require a custom linker
   script. If an external linker is used, its handling of `.debug_*`
   (including `--gc-sections` interaction: debug info for discarded code
   must not resurrect it) is part of the test matrix.

### 4.4 Inlining, generics, and abstract origins

- Each function that may be inlined gets an abstract
  `DW_TAG_subprogram` (`DW_AT_inline = DW_INL_inlined`) describing its
  parameters, locals, and scopes once; concrete out-of-line copies and
  inlined instances reference it via `DW_AT_abstract_origin` /
  `DW_AT_specification`. This mirrors Rust/LLVM practice and bounds debug
  size for generic-heavy code.
- Generic instantiations are distinct concrete subprograms; their
  `DW_AT_name` is the source name plus a documented, stable encoding of
  type arguments (the encoding is specified when generics land; until then
  this paragraph is a requirement, not a description).
- Tail calls and sibling calls, if/when implemented, must be represented so
  backtraces do not fabricate frames; if they cannot be represented
  truthfully, they are disabled at debug level 2 and that is documented.

## 5. Line tables and trilingual source

### 5.1 Line program contents

The `.debug_line` program (DWARF 5 header) records, per compilation unit:

- Directory table and file table with, per file: path (as remapped),
  directory index, MD5 checksum of file contents (`DW_LNCT_MD5`), and
  file size/timestamp only if deterministic (timestamp: omit or zero —
  never the build machine's clock).
- Line program rows with address, file, line, column, `is_stmt`,
  `basic_block`, `end_sequence`, `prologue_end`, `epilogue_begin`, and
  discriminator where needed (§5.4). `prologue_end`/`epilogue_begin` must
  be set accurately enough that `gdb`'s `step`/`next` land on user lines,
  not on prologue instructions — this is tested, not eyeballed (§8).

### 5.2 Columns and the three surface forms

This is the slice's sharpest edge. Bangla-script source contains multi-byte
UTF-8 sequences and combining marks; Banglish and English are mostly ASCII
but may contain Bangla identifiers or comments, and vice versa. Rules:

- **Internal spans are byte offsets** into the UTF-8 source file. No other
  internal representation is permitted; conversion happens only at
  emission/presentation boundaries.
- **DWARF columns are 1-based byte columns within the line** — i.e. the
  column of a token starting at byte offset *b* on a line starting at byte
  offset *s* is `b - s + 1`. Rationale: DWARF does not define column units,
  byte columns are what `gdb`/`lldb` effectively assume for UTF-8 source,
  and they are unambiguous to compute and test. This choice must be
  documented for users, because a Bangla grapheme cluster spanning several
  bytes will make byte columns differ from visual columns.
- **Human-facing columns** (panic messages, diagnostics) must state which
  unit they use. v2 requirement: panic/diagnostic output shows the same
  byte column as DWARF, so a location copied from a panic message into a
  debugger or editor lands on the same token; if a future slice adds
  grapheme-cluster columns for display, both numbers must be shown or the
  change treated as breaking. Consistency beats prettiness here.
- **Tabs** count as one byte/one column. No tab expansion anywhere in the
  pipeline.
- **Line endings**: LF and CRLF are both accepted; a CR before LF is not
  part of the line's columns. A lone CR is an error or treated as
  whitespace — the lexer's ruling (owned elsewhere) must be reflected in
  tests here. A UTF-8 BOM, if accepted by the lexer, occupies bytes but
  must not shift line 1 columns of the first token; the exact rule is
  pinned by a test once the lexer ruling exists.
- **Equivalence across surface forms**: the same program written in EN, BN,
  and Banglish forms will generally have different byte offsets and columns
  (keywords differ in length), so line tables will differ in columns and
  checksums. What must be identical is the *structure*: same set of
  statement lines (line numbers), same function/scope nesting, same
  stepping sequence by line, same panic line numbers. Column values are
  correct per-form, not equal across forms. Tests assert structural
  equivalence plus per-form column correctness (§8.3).

### 5.3 Names in DWARF

- `DW_AT_name` values are the identifiers **as written in the source**,
  UTF-8, unmodified: a function defined with a Bangla-script name is
  recorded under that name; its Banglish or English alias is not
  substituted. Symbol-table (linker) names are a separate mangling concern;
  DWARF also records `DW_AT_linkage_name` so tools can join the two.
- Because the three forms are 1:1:1 aliases, the same entity may be
  *referenced* by a different form than it was defined with. DWARF records
  the definition-site name; debugger expression parsing in another form is
  out of scope for v2 (no Pirbaba expression language in `gdb`/`lldb`
  baseline) and must be documented as such.
- File paths are recorded as given/remapped, UTF-8, without normalising
  away non-ASCII directory or file names.

### 5.4 Attribution rules for generated and expanded code

- **Desugaring** (e.g. loop forms, string interpolation, if any): generated
  instructions attribute to the span of the surface construct; discriminators
  distinguish multiple generated sequences on the same line so stepping does
  not appear to jump backwards without explanation.
- **Macro-like expansion**, if/when Pirbaba grows one: expansion-site span
  is primary in the line table; definition-site attribution requires
  `.debug_macro` or equivalent and is a separate slice. Until then, docs
  must not promise macro-aware debugging.
- **Compiler-inserted checks** (bounds checks, overflow checks, null/option
  unwraps): attribute to the user expression that necessitated the check —
  the indexing expression, the arithmetic operator, the unwrap call — never
  to a runtime-library line. This rule is shared with panic locations (§7)
  and tested jointly.
- **Runtime/library code** compiled from Pirbaba source carries its own
  debug info under its own file paths; stepping into it is allowed but
  `step` from user code must not land in runtime internals for operations
  the user wrote as a single expression (use `is_stmt` and inlined-frame
  records to achieve this).

## 6. Build-level concerns

### 6.1 Optimisation levels

Debug info must be emitted at every optimisation level when requested.
Fidelity expectations degrade honestly: at the highest level, variables may
be optimised out and statement lines reordered; the line program must still
be *correct* (every row's address really executes code from that line), even
when it is not *pleasant*. Correctness at `-O2`-equivalent is tested via
symbolication spot-checks (§8), pleasantness is only required at
optimisation-off.

### 6.2 Size and compile-time budget

Debug info is the classic compile-time and binary-size sink; Go's fast
compile is a charter target, so budgets are acceptance criteria (§9):
compile-time overhead of level 2 vs level 0, and debug-section size per
kilobyte of source, are measured on the benchmark corpus and reported.
String interning, abbrev sharing, and abstract-origin deduplication (§4.4)
are the designated mechanisms; if budgets are missed, the fix is in the
emitter, not in quietly dropping DIEs.

### 6.3 Stripping and separate debug files

- Stripping debug sections (by compiler flag or external `strip`) must
  leave a runnable binary whose panic locations still work (§7.4).
- Extracting debug info to a separate file with a build-id link
  (`objcopy --only-keep-debug` + `--add-gnu-debuglink` style workflow) must
  work with the emitted sections; the compiler emitting a GNU build-id is
  required if the target linker supports it, and its absence must be
  documented. Native split-DWARF remains out of scope (§1).

### 6.4 Reproducibility and path remapping

Two builds of the same source in different directories, with path remapping
applied, must produce byte-identical debug sections. Without remapping,
only `DW_AT_comp_dir` and file-table paths may differ. Panic locations
respect the same remapping (§7.3), so a reproduced binary panics with
reproduced paths.

## 7. Panic locations

### 7.1 What a panic reports

Every panic — explicit panic builtin, failed assertion, bounds-check
failure, arithmetic overflow (where checked), division by zero, unwrap of
an absent value, and any other compiler-inserted trap — reports, at
minimum:

- the panic message (user-supplied or the builtin's trilingual default,
  rendered in the program's selected language form);
- **location: file, line, column** of the panicking expression, per the
  attribution rules of §5.4, formatted in a single stable, documented,
  machine-parseable shape (e.g. `path:line:column`) that does not change
  with the message language;
- the function name as written in source, where available.

The exact message layout is owned by the diagnostics/runtime slices; this
slice owns the guarantee that the location is present, correct, stable in
format, and consistent with DWARF (§7.5).

### 7.2 How locations are captured

- Location is captured **at compile time** as a static (file, line, column,
  function) record passed to the panic runtime — the Rust `#[track_caller]`
  / `Location` model — not recovered from DWARF at runtime. Consequences,
  all required: panic locations work in stripped binaries, at debug level
  0, and when DWARF is absent or corrupt.
- **Caller attribution**: helper functions in the standard library that
  panic on the user's behalf (assert, unwrap, expect-style APIs) attribute
  to their call site in user code. The mechanism (a track-caller-style
  attribute in EN/BN/Banglish forms, or a compiler-known builtin list) is
  specified with the stdlib slice; the requirement here is that stdlib
  internals never appear as the panic location for a user error, and that
  inlining does not break attribution.
- Panics inside generic instantiations report the line in the generic
  definition plus, where the design allows, the instantiation site; at
  minimum the definition-site location must be correct and the limitation
  documented until instantiation-site reporting exists.
- A location value must also be obtainable programmatically (a
  caller-location builtin/type, trilingual forms) returning the same
  (file, line, column) triple, for user logging/assertion libraries. Its
  API shape is owned by the stdlib slice; its semantics must match panic
  attribution exactly.

### 7.3 Paths, language, and remapping

- The recorded file path is the path as presented to the compiler, after
  path remapping (§6.4) — identical to the path in the DWARF file table
  for the same file, so panic output and debugger agree byte-for-byte.
- Message language (EN/BN/Banglish) affects only the message text and any
  labels, never the `path:line:column` triple or its ordering.
- Non-ASCII paths and function names are printed as UTF-8, unescaped.

### 7.4 Interaction with stripping and debug levels

Panic locations are part of the program, not debug info: they survive
`strip`, debug level 0, and separate-debug-file workflows. Backtraces are
best-effort on top: with symbols/DWARF present they show function names,
inlined frames, and file:line per frame; without, they degrade to
addresses without crashing or hanging the panic path. The panic path must
never itself panic, allocate unboundedly, or depend on DWARF parsing.

### 7.5 Consistency with DWARF

For any panicking instruction, the static panic location and the DWARF line
row for that instruction's address (at debug level ≥ 1) must name the same
file and line, and the same column where the line row carries one. A test
harness (§8.4) enforces this mechanically; a disagreement is a bug in
whichever side is wrong, never "both acceptable".

### 7.6 Unwinding

If panics unwind (vs abort), unwind tables (§4.1) must let a backtrace and
a debugger cross Pirbaba frames, including through inlined frames
(reconstructed from `DW_TAG_inlined_subroutine`) and across any FFI
boundary the language permits. If v2 panics abort, that is stated plainly
in user docs and backtrace-before-abort is still required. The
unwind-vs-abort decision is owned by the runtime slice; this slice requires
whichever is chosen to be debuggable and tested.

## 8. Test plan

No test below exists yet. Each is written so it can fail: golden files are
reviewed by a human on first creation and on every change; "regenerate
goldens" is never a fix by itself.

### 8.1 DWARF structural tests

- Compile a fixed corpus of small programs at levels 0/1/2 × optimisation
  off/on; assert section presence/absence per level.
- `llvm-dwarfdump --verify` (or equivalent) passes on every output;
  `readelf --debug-dump=info,line` output matches reviewed golden files
  after normalising addresses/offsets that legitimately vary.
- DIE assertions: expected subprograms, parameters, locals, types, scopes,
  inlined instances exist with correct decl file/line/column; optimised-out
  variables have no location rather than a wrong one.

### 8.2 Debugger behaviour tests

Scripted, non-interactive sessions (batch mode) against both `gdb` and
`lldb`:

- Set a breakpoint by `file:line`, run, assert it is hit and the reported
  location matches.
- Step/next through a function; assert the sequence of reported lines
  equals the expected statement-line sequence (no prologue/epilogue lines,
  no runtime-internal lines for single-expression operations).
- Print parameters, locals, struct fields, array elements, and an
  optimised-out variable (asserting the debugger reports it unavailable
  rather than printing garbage).
- Backtrace from a nested call and from inside an inlined function;
  assert frame names, inlined-frame markers, and file:line per frame.
- Breakpoint inside a generic instantiation and inside a closure/nested
  function, if those features exist by then.

### 8.3 Trilingual line-table tests

- One reference program maintained in three files — EN, BN, Banglish —
  that are exact translations. Compile each at level 2; assert: identical
  statement-line sequences when stepping, identical panic line numbers,
  identical scope/function structure in DIEs, and per-file correct columns
  for a set of probed tokens.
- Column probes: tokens after Bangla combining marks, after multi-byte
  identifiers, after tabs, on CRLF files, on lines with mixed-script
  comments/strings, and at line starts. Expected byte columns are computed
  by an independent script from the source bytes, not by the compiler.
- File/dir names containing Bangla script round-trip through DWARF and
  panic output unchanged.

### 8.4 Panic-location tests

- For each panic kind (explicit, assert, bounds, overflow, divide-by-zero,
  unwrap): run, capture stderr, assert exit behaviour and that the reported
  `path:line:column` equals the independently computed location of the
  panicking expression.
- Same suite at debug levels 0/1/2, optimisation off/on, and after
  stripping all debug info and symbols: locations unchanged.
- Attribution: panics via stdlib helpers report the user call site;
  panics in inlined helpers still report the user line; panics in generic
  code report the documented location.
- Consistency harness: for each panicking program compiled at level ≥ 1,
  resolve the faulting/panic address through the DWARF line table
  (`addr2line` or a DWARF parser in the test) and assert agreement with
  the printed panic location (§7.5).
- Language rendering: same program panicking with message language set to
  EN, BN, Banglish — location triple byte-identical across the three.
- Path remapping: compile with a remap, assert panic path and DWARF file
  table both show the remapped path.

### 8.5 Robustness and determinism tests

- Rebuild determinism: same input twice, and in a different directory with
  remapping → byte-identical debug sections (hash compared).
- Malformed-input fuzzing of the span/location pipeline: no compiler crash
  or invalid DWARF from adversarial source (very long lines, huge column
  counts, deep nesting, thousands of files).
- Corrupt/absent DWARF at runtime: panic output and exit behaviour
  unaffected.
- `--gc-sections` (if external linker): discarded functions' debug info
  does not resurrect code; retained code still symbolicates.

### 8.6 Performance tests

On the shared benchmark corpus (owned by the benchmarking slice), record
per program: compile time at debug levels 0/1/2, executable size, debug
section size, and runtime at each level. These numbers feed §9; they are
reported, never asserted from intuition.

## 9. Acceptance criteria

This slice is done only when all of the following hold, with evidence
(commands, outputs, numbers) attached to the implementing change:

1. Levels 0/1/2 behave as specified in §3, in all three flag spellings,
   with trilingual errors for invalid values.
2. `llvm-dwarfdump --verify` passes and golden DIE/line dumps match for
   the §8.1 corpus at optimisation off and on.
3. Scripted `gdb` **and** `lldb` sessions pass §8.2 (breakpoints, stepping
   line sequence, variable printing, inlined backtraces).
4. Trilingual equivalence and column probes pass §8.3, including
   combining-mark and CRLF cases.
5. Every panic kind reports the correct `path:line:column` at all debug
   levels, after stripping, in all three message languages, with
   DWARF-consistency (§8.4) verified mechanically.
6. Determinism and remapping checks (§8.5) pass.
7. Benchmark numbers (§8.6) are published and meet the budgets in §10, or
   the shortfall is reported with a filed follow-up — not silently waived.
8. User documentation states: byte-column semantics (§5.2), optimised-out
   variable behaviour, unsupported items (§1), unwind-vs-abort behaviour
   (§7.6), and the `DW_AT_language` decision (§4.2).

Partial completion is reported as partial, naming which criteria pass.
"DWARF emitted" alone satisfies none of criteria 3–5.

## 10. Comparison criteria: C, Rust, Go

Per the charter, comparisons are measured, never asserted. The reference
points below define *what* is measured and the bar; the numbers themselves
come from §8.6 runs on the same machine, same corpus programs translated
idiomatically, and are reported as a table with the implementing change.
No claim of parity with any of the three is made by this document.

### 10.1 Reference configurations

- **C**: `gcc -g` (and `clang -g` where available) at `-O0` and `-O2`;
  DWARF 5. The maturity bar for debugger behaviour and line-table quality.
- **Rust**: `rustc -g` (debuginfo=2) and debuginfo=1/0, debug and release
  profiles. The bar for panic locations (`Location`, track-caller),
  inlined-frame backtraces, and stripped-binary panic reporting.
- **Go**: `go build` default (DWARF present) and `-ldflags "-s -w"`.
  The bar for compile-time cost of debug info and for panic/stack-trace
  usefulness without external tools. (Go's DWARF is known-imperfect for
  some debugger uses; Pirbaba's bar is C/Rust for DWARF correctness and
  Go for compile-time overhead — both, not either.)

### 10.2 Metrics and bars

| Metric | How measured | Bar |
|---|---|---|
| Compile-time overhead, level 2 vs level 0 | Wall time, benchmark corpus, geomean of ratios | ≤ 1.5× geomean, and no corpus program > 2×; compare against gcc `-g` vs no `-g`, rustc debuginfo 2 vs 0, go default vs `-s -w` on equivalent programs |
| Runtime overhead of debug info | Benchmark runtime, level 2 vs level 0, same optimisation | Within measurement noise (report mean ± spread); any systematic slowdown is a bug (§2) |
| Debug-section size | Bytes of `.debug_*` per KB of source; total binary size | Reported vs gcc/rustc/go on equivalent programs; no fixed cap in v2, but > 2× the Rust figure on the same program requires written justification |
| Stepping fidelity | §8.2 line-sequence test at optimisation off | Exact expected sequence, matching what gcc `-O0 -g` and rustc debug produce on the equivalent program |
| Symbolication accuracy | Sampled addresses → `addr2line` file:line vs ground truth, optimisation on | ≥ 99% of sampled statement addresses resolve to a correct line; failures itemised |
| Panic-location correctness | §8.4 suite | 100% correct file:line:column, all levels, stripped included — matching Rust's guarantee; Go-style file:line (no column) is explicitly below bar |
| Backtrace quality | §8.2/§8.4 frame checks | Function names + file:line + inlined frames with DWARF present; addresses-only degradation without, never a crash |
| Trilingual parity | §8.3 suite | Structural equivalence across EN/BN/Banglish — no C/Rust/Go analogue; this is a Pirbaba-only bar and is not waived by comparison results |

### 10.3 Reporting rule

Every implementing change that touches debug info reports the §10.2 table
with fresh numbers or states plainly that it did not measure. Geomeans are
reported alongside per-program figures. A regression beyond noise in
compile-time overhead or symbolication accuracy blocks the change unless
the user explicitly accepts it.

## 11. Risks and open questions

- **`DW_AT_language` value** (§4.2): needs the tool-compatibility test
  before it can be settled; affects debugger expression parsing.
- **Byte vs grapheme columns** (§5.2): byte columns are specified for
  consistency with DWARF and tooling, but Bangla-script users may find
  them unintuitive in editors that count graphemes. Revisit only with
  user evidence, and only as a documented, breaking change.
- **Bootstrap reality**: the assembly-written bootstrap seed will not emit
  DWARF initially. Until the self-hosted compiler does, debug-info criteria
  apply to whichever stage first claims them, and docs must say which
  stage a user is running. This slice must not be used to imply the
  bootstrap seed is debuggable.
- **Generics/closures/macros** may not exist when DWARF first lands; the
  corresponding requirements (§4.4, §5.4) then become acceptance criteria
  for those features' own slices, referencing this document.
- **Linker choice** (own linker vs external) affects relocations,
  `--gc-sections`, build-id, and separate-debug-file workflows (§6.3);
  the decision must be recorded and the test matrix adjusted to match.

## 12. Non-goals restated

No PDB, no dSYM, no split DWARF, no debugger pretty-printers, no
Pirbaba expression language in gdb/lldb, and no macro-aware debugging in
v2 — each is future work requiring its own slice. Their absence must be
visible in user documentation, not discoverable by failure.
