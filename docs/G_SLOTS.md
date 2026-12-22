# g-slot registry

The stage1 compiler (`compiler/*.prr`) keeps all of its state in one
heap block `g` (the brk base; see `compiler/main.prr`), addressed by
literal word indices: `load64(g, N)` / `store64(g, N, v)`, written
`gN` in comments. There is no allocator and no name table: picking a
number *is* the allocation. This file is the registry of what is
taken, and `tests/g_slots.sh` (wired into `tests/run.sh`) fails when
code and registry disagree. No Python, shell + grep only.

Why this exists — two bugs of exactly this class shipped:

- **SY1** (fixed `24eac849`, after 0.13.0): `iv_snapshot` stored the
  varcount array at `g200+depth`, depth cap 96. `g200..g295` is live
  state (assembler tables `g243..g258`); a 24-branch else-if chain
  reached depth 48 and overwrote `g248` (undefined-refs table
  pointer) with a varcount, so the assembler dereferenced it —
  SIGSEGV, no diagnostic. Below that depth it silently corrupted
  `g201..g247`. Moved to `g600..g695`.
- **C8** (fixed `0f8d1cf2`, after 0.13.0): `idir_try` cached inline
  call arg slots/regs at `g420+i` / `g423+i` (`i < 3`), putting
  arg3's reg record on `g425` — the field-parse base-register
  scratch. Parsing a field-access arg1 stored `-1` there, so arg3
  loaded an uninitialized shadow slot; the calculator segfaulted.
  Moved to `g700..g705`.

## Layout facts that constrain allocation

- `g` is the brk base. Since CL52 the source buffers (entry file,
  expanded source `g400`, per-depth module buffers `g404`,
  preprocessed source) are `mmap`'d outside the brk layout, so
  their caps (8,000,000 bytes per file, 16,000,000 expanded /
  preprocessed) cannot overlap neighbouring tables. Before CL52
  the input buffer sat at `base+4096` (word `g512`) and slots
  `g512+` overlapped it; that hazard is gone, but `g512+` users
  still all run during/after parsing — keep it that way unless
  audited.
- `g512` itself has no literal user (comments say "tables at g512",
  the actual slots are `g513..g519`). Treat it as reserved; do not
  allocate it without auditing that comment trail.
- The stage0 seed (`compiler/seed/*.s`) does not use g-slots at all:
  it has named globals (`data.s`), so a duplicate allocation there
  is a duplicate label and the assembler/linker rejects it. The
  check asserts no g-slot form creeps into the seed.

## Indexed allocations (base + variable)

These are the dangerous ones: the extent, not the base, must be free.

| extent | owner | bound enforced in code |
|---|---|---|
| `g69..g73` | var-meta array pointers (`69+kind`, preprocess) | kind 0..4 by construction |
| `g155..g157` | assembler section offsets (`155+sec`) | sec 0..2 (.text/.rodata/.bss) |
| `g177..g185` | type-substitution save/restore (`177+i`, types) | `i < 9` loop |
| `g252..g254` | linker section buffers (`252+kind`, assembler) | `kind < 3` guard |
| `g255..g258` | linker section cursors (`255+kind`) | kind 0..3 |
| `g416..g418` | idir kill list (`416+i`, codegen) | `i < 3` inline args |
| `g600..g695` | iv snapshot varcounts (`600+d`, optimize) — SY1 fix | `d >= 96` dies |
| `g700..g702` | idir arg slots (`700+i`, codegen) — C8 fix | `i < 3` inline args |
| `g703..g705` | idir arg regs (`703+i`, codegen) — C8 fix | `i < 3` inline args |

Assembler operand records are passed as a base parameter `ob`
(fields `ob+0..ob+11`, 12 words): **`g200..g211`, `g220..g231`,
`g260..g271`** (`a_operand`/`a_enc` bases 200/220; 260 is the
nested register-operand record). Literal slots inside these extents
(`g200..g203`, `g209`, `g210`, `g220..g222`, `g260`, `g261`) are
record fields, not separate allocations.

## Literal slots

452 distinct literal slots are in use, in these ranges (owners are
the module header comments; the check snapshots this exact set):

```
0-114 115-118 120-145 150-203 209-210 220-222 242-258 260-261
272-280 296-297 300-419 424-511 513-519 600 700 703
```

Rough bands by referencing modules (scan of `compiler/*.prr`):

| band | referenced from |
|---|---|
| `g0..g114` | core parse/codegen state — nearly every module |
| `g115..g145` | borrow, closures, codegen, ffi, main, optimize, ownership, traits, types, types_ext |
| `g150..g203` | assembler, closures, codegen, decls, ffi, main, ownership, tooling, traits, types, types_ext |
| `g209..g222` | assembler (operand-record fields) |
| `g242..g261` | assembler, main (assembler/linker tables) |
| `g272..g280` | assembler, decls, main, modules, preprocess |
| `g296..g419` | borrow, closures, codegen, ffi, main, modules, optimize, ownership, preprocess, traits, types, types_ext |
| `g424..g481` | assembler, borrow, closures, codegen, decls, main, ownership, traits, types_ext (`g481` = SY2 decl-mode flag) |
| `g482..g511` | borrow, closures, codegen, decls, ffi, main, modules, optimize, preprocess, traits, types |
| `g513..g519` | closures, codegen, traits, types (srcbuf-overlap region, see above) |
| `g600..g705` | codegen, optimize (indexed extents above) |

Scalar scratch sharing is deliberate: many slots (e.g. `g63..g68`
type/aux, `g425` field-parse scratch) are reused by unrelated code
whose lifetimes do not overlap. The registry records that a slot is
*taken*, not who owns it exclusively.

## Free space (as of 0.13.1)

Accounting for indexed/operand extents, not just literal gaps:

- Below `g512` (safe at any phase): `g119`,
  `g146..g149`, `g232..g241`, `g259`, `g281..g295`, `g298..g299`,
  `g420..g423` (vacated by C8). (`g113`/`g114` = SY2 scanned
  segment start/end, `g481` = SY2 decl-mode flag.)
- `g512`: reserved, see above.
- Above `g512` (post-expansion only): `g520..g599`, `g706+`.
  `g601..g699` and `g701..g702`/`g704..g705` look free literally
  but are inside the SY1/C8 extents — they are taken.

## Allocating a new slot

1. Scalar: take from a free block below `g512` if it must be live
   before/during preprocessing, else any free block. Add it to the
   literal ranges here **and** the snapshot in `tests/g_slots.sh`
   in the same commit, and document it in the owning module header.
2. Indexed/array: extent must be entirely free. Wide extents
   (> 16 words) go at `g600+` (next free: `g706+`); the check
   enforces this. Register base, end, bound enforcement, and any
   literal field slots inside the extent, here and in the script.
3. Never reuse a slot across a nested parse without a liveness
   argument in a comment (CL18 `g481`, C8 `g425`): if parsing an
   argument/field/body can run between store and load, the value
   belongs in a local, not a g-slot.

## What the check can and cannot catch

`tests/g_slots.sh` mechanically catches: literal-slot set drift
from the snapshot; unregistered or vanished indexed bases; a
registered extent containing a literal slot not listed as part of
it (the SY1/C8 overlap shape); overlapping registered extents;
wide extents below `g600`; operand-record bases other than
200/220 or field offsets above `ob+11`; g-slot forms in the seed.
`--self-test` replays the SY1 (`600+d` → `200+d`) and C8
(`703+i` → `423+i`) shapes on a scratch copy and requires rejection.

It cannot catch: two purposes sharing one literal slot with
overlapping lifetimes; an index not of the form `BASE + var` or a
base passed through a variable other than `ob`; whether a declared
extent end is truly enforced in code (the table trusts the bound
named above); collisions inside the arenas pointer slots point to.
Those remain review's job — this registry just makes the overlap
class visible before it ships.
