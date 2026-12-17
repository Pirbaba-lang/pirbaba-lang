# 16 — Parser AST Arena Layout in Assembly (v2)

Status: **SPEC / DESIGN ONLY — NOT IMPLEMENTED.**
No parser, arena allocator, assembly routine, or test described in this
document exists yet. Nothing here has been built, run, or benchmarked.
All sizes, limits, and performance statements below are design targets
and arithmetic consequences of the proposed layout, not measurements.
Acceptance requires the implementation and tests in §11–§12 to exist
and pass; until then this slice must be reported as unimplemented.

Scope of this slice: the in-memory layout of the abstract syntax tree
(AST) produced by the Pirbaba parser — arena allocation, node
encoding, source-span storage, memory bounds, and cache behaviour —
specified precisely enough to implement directly in assembly
(x86-64 System V primary, AArch64 notes where they differ), with a
stable ABI that a C, Rust, or Go host/reference implementation could
also honour.

Out of scope: grammar, lexer, name resolution, type checking, code
generation, AST pretty-printing, and on-disk serialization format
(the arena layout is explicitly *not* a file format; see §9.4).

---

## 1. Design goals

1. **One allocation strategy for the whole tree.** Nodes, child lists,
   and spans are bump-allocated from arenas owned by one parse. No
   per-node `malloc`/`free`, no reference counting, no GC scanning of
   the tree.
2. **Fixed-size nodes, integer handles.** Every node is exactly
   32 bytes. Nodes refer to each other by 32-bit `NodeId` indices,
   never by raw pointer, so the tree is relocatable, bounds-checkable,
   and independent of load address.
3. **Hot/cold separation.** Traversal-hot data (kind, children) lives
   in the node; traversal-cold data (source spans, wide literals)
   lives in side tables reached by index. A tree walk that does not
   emit diagnostics never touches span memory.
4. **Hard memory bounds.** Every allocation is checked against an
   explicit cap before it happens. Overflow, cap exhaustion, and
   backing-store failure produce a parse error, never a wrap-around,
   never a write past the arena, never a crash-by-design.
5. **Cache-friendly order.** Nodes are allocated in the order the
   parser creates them, which for a recursive-descent / Pratt parser
   is close to depth-first pre-order; sibling child lists are stored
   contiguously. Sequential and near-sequential access should
   dominate.
6. **Assembly-implementable.** The allocator fast path is a compare,
   an add, and a store — a handful of instructions with no calls.
   All layout offsets are fixed constants, not compiler-chosen.
7. **Deterministic.** The same source bytes produce the same node
   numbering, the same arena bytes (modulo uninitialised padding,
   which must be zeroed; §4.5), and the same errors, on every run
   and every supported target.

Non-goals: incremental re-parsing / persistent (immutable, shared)
trees, concurrent mutation of one arena, and zero-copy sharing of
nodes between compilation units. If incremental parsing is ever
required, it is a new design, not an extension of this one; see §13.

---

## 2. Arena model

### 2.1 Arenas in one parse

A parse owns four arenas, all created together and destroyed
together:

| Arena        | Element            | Element size | Holds                                   |
|--------------|--------------------|--------------|-----------------------------------------|
| `nodes`      | `Node`             | 32 B         | every AST node                          |
| `children`   | `NodeId` (`u32`)   | 4 B         | contiguous child lists (call args, block statements, …) |
| `spans`      | `Span`             | 12 B packed, stored as 3 parallel `u32` arrays (§6) | source ranges |
| `extra`      | byte blob, 8 B-aligned allocations | variable | wide payloads: string literal bytes, big-integer limbs, float literal text, type-parameter lists that exceed inline fields |

Symbol interning (identifiers) is *not* in these arenas: a node stores
a `SymbolId` (`u32`) into a separate intern table owned by the
compilation session, because symbols outlive one parse. The intern
table's own design is another slice; this document only fixes that
`SymbolId 0` means "no symbol" and that ids are stable for the
session.

### 2.2 Chunked bump allocation

Each arena is a chain of chunks. Allocation bumps a cursor inside the
current chunk; when a request does not fit, a new chunk is obtained
from the backing allocator and linked in. Old chunks are never moved
or copied, so:

- an index (`NodeId`) is resolved by chunk arithmetic, not by a
  single base pointer (§3.3);
- growth cost is O(1) amortised with no copying of existing nodes;
- peak memory is at most one chunk of slack per arena.

Chunk sizes (power of two, so index math is shifts and masks):

| Arena      | Chunk size | Elements per chunk |
|------------|-----------|--------------------|
| `nodes`    | 64 KiB    | 2,048 nodes        |
| `children` | 64 KiB    | 16,384 `NodeId`s   |
| `spans`    | 48 KiB    | 4,096 spans (3 × 16 KiB arrays, §6.2) |
| `extra`    | 64 KiB    | variable           |

The first chunk of each arena may be smaller (e.g. 4 KiB) so that
parsing a tiny file does not commit 256 KiB; growth doubles chunk
size up to the table values and then stays constant. Doubling must
be capped and overflow-checked (§7).

Alternative considered — one contiguous virtual reservation
(`mmap` a large `PROT_NONE` region, commit pages on demand): gives a
single base pointer and the cheapest possible indexing
(`base + id*32`), and is attractive on 64-bit targets. It is
rejected as the *primary* design because (a) it assumes an OS with
overcommit-friendly virtual memory, which a bare-metal or
freestanding Pirbaba target may not have, (b) the reservation size
becomes a hard, platform-visible limit that must be chosen up front,
and (c) chunked allocation degrades identically on every target.
The chunked design must nevertheless keep indexing cheap (§3.3), and
an implementation *may* use the reservation trick internally as long
as observable behaviour — ids, bounds, errors — is identical.

### 2.3 Lifetime and reset

- Arenas live for exactly one parse of one compilation unit (one
  source file, or one REPL submission). Semantic analysis and code
  generation for that unit must finish, or copy out what they need,
  before the arenas are released.
- Release frees every chunk back to the backing allocator. There is
  no per-node free and no finaliser; nodes own nothing.
- An arena may be **reset** (cursors rewound to the first chunk,
  chunks retained) for the next parse in the same session. Reset
  invalidates every previously issued id. In debug builds the arena
  carries a `generation: u32` incremented on each reset, and checked
  accessors verify a caller-supplied generation; in release builds
  use-after-reset is a caller bug, documented as such, exactly like
  use-after-free in C. The generation check must never be load-bearing
  for memory safety of *untrusted input* — source text cannot cause
  a reset.
- No node may contain a pointer into `extra`, `children`, or `spans`;
  only indices/offsets. This is what makes reset and chunk growth
  safe.

### 2.4 Threading

One arena set is used by exactly one thread at a time. Parallelism is
across files: each worker parses into its own arenas. There are no
locks, atomics, or shared cursors in the allocator. Merging trees
from several parses (e.g. for a whole-program view) is done by a
later phase building its own structures, not by sharing arenas.

---

## 3. Node identity and addressing

### 3.1 `NodeId`

```
NodeId : u32
  0            = NULL_NODE   (absent optional child)
  1 ..= N      = valid nodes, in allocation order
  0xFFFF_FFFF  = ERROR_NODE sentinel in fields that must hold a node
                 but where parsing failed; never a real allocation
```

Node 0 is never allocated; the first real node is id 1. This makes
"absent" and "zero-initialised field" coincide, which matters in
assembly: a freshly zeroed node already has absent children.

The usable id space is therefore `2^32 - 2` nodes. That is a
*representation* limit, not a promise: the configured cap (§7) will
always be far below it, and hitting the representation limit must be
impossible because the cap check fires first.

### 3.2 Why indices, not pointers

- 4 bytes instead of 8: two child references fit where one pointer
  would, which is what makes the 32-byte node possible.
- Bounds are a single unsigned compare against the node count.
- The tree can be dumped, hashed, diffed, and (in tests) compared
  byte-for-byte across runs and machines.
- No pointer provenance / aliasing questions when the same layout is
  implemented in C, Rust, or Go (§12).

Cost: every dereference is an index computation (§3.3) instead of a
load. The design accepts this; §8 discusses the cache consequences.

### 3.3 Index → address

With 2,048 nodes per chunk:

```
chunk_index = (id - 1) >> 11          ; 2048 = 2^11
slot        = (id - 1) &  0x7FF
address     = chunk_table[chunk_index] + slot * 32
```

`chunk_table` is a small growable array of chunk base pointers in the
arena header (§5). In assembly the fast path is: load table pointer,
load chunk base, `lea` with scale 32 is not encodable on x86-64
(scales are 1/2/4/8), so use `shl $5` + `add`, or keep a
`slot << 5` via `lea (,%reg,8)` twice — still 3–4 instructions, no
memory traffic beyond the two loads, and the chunk-table load hits
L1 in any traversal that stays within recent chunks. On AArch64,
`lsl #5` + `add` is two instructions.

An implementation may cache the most recent chunk base + id range in
registers across a traversal loop; it may not cache a raw node
pointer across an allocation, because allocation can grow the chunk
table (nodes themselves never move, but the table can).

Bounds check on dereference: in checked/debug mode, `id == 0`,
`id == 0xFFFF_FFFF`, or `id > node_count` is a programming error and
must trap/abort with a diagnostic, not read memory. In release mode
the parser's own construction guarantees validity; accessors used on
ids read from *untrusted* input (there should be none in v2) must
keep the check. This distinction must be explicit in code, not
implied.

---

## 4. Node encoding

### 4.1 Layout (32 bytes, 8-byte aligned)

```
offset  size  field    type    meaning
------  ----  -------  ------  ----------------------------------------
 0       2    kind     u16     NodeKind (§4.2)
 2       2    flags    u16     per-kind flag bits (§4.4)
 4       4    span_id  u32     index into spans arena; 0 = synthetic /
                               no source span (§6)
 8       4    a        u32     field A — child NodeId, SymbolId, or
                               small integer, per kind (§4.3)
12       4    b        u32     field B — same
16       4    c        u32     field C — same, or child-list offset
20       4    d        u32     field D — same, or child-list length
24       8    aux      u64     wide payload: literal bits, extra-arena
                               offset+length packed, or two more u32s
------  ----  -------  ------
total   32 bytes, alignment 8, exactly half a 64-byte cache line
```

Two nodes share one cache line; a node never straddles a cache line
if chunks are 64-byte aligned (required, §5.2). This is the central
layout decision: 32 bytes is large enough for kind + flags + span +
four `u32` fields + one `u64`, and small enough that a traversal
pulls two nodes per cache miss in the worst case and far more
effectively under prefetching (§8).

Rejected alternatives:

- **16-byte node** (kind/flags/span + two fields): too few fields;
  almost every interesting node (call, `if`, function decl) would
  spill to `extra`, turning one cache miss into two and complicating
  every accessor.
- **24-byte node**: not a power-of-two stride; index math becomes a
  multiply, nodes straddle cache lines, and alignment of the `u64`
  field is lost for odd slots.
- **64-byte node** (one per cache line): wastes bandwidth on fields
  most kinds do not use; halves the number of nodes resident in L1/L2.
- **Struct-of-arrays nodes** (separate `kinds[]`, `a[]`, `b[]`, …):
  excellent for passes that read only `kind` (e.g. counting, some
  lint walks), poor for the common case of reading several fields of
  one node, which then touches several cache lines. AoS 32-byte nodes
  are the compromise; §8.4 states the condition under which this
  should be revisited with measurements.
- **Variable-size nodes**: destroys O(1) indexing and makes every
  walk a pointer chase. Rejected outright.

### 4.2 `kind` (`u16`)

Kind values are assigned in ranges so that a range test classifies a
node without a table lookup:

```
0x0000          Invalid / zeroed node — must never be observed after
                construction; its presence indicates a bug
0x0001          Error (parse-error placeholder, §9.3)
0x0100..0x01FF  Declarations   (fn, struct, enum, const, import, …)
0x0200..0x02FF  Statements     (block, if, while, for, return, …)
0x0300..0x03FF  Expressions    (binary, unary, call, index, field, …)
0x0400..0x04FF  Types          (named, pointer, slice, fn-type, …)
0x0500..0x05FF  Patterns       (binding, wildcard, tuple, variant, …)
0x0600..0x06FF  Literals & leaves (int, float, string, bool, ident)
0x0700..0x07FF  Auxiliary      (parameter, field-decl, argument
                wrapper, attribute, …)
0x0800..0xFFFE  reserved — must be rejected if encountered
0xFFFF          Tombstone (node abandoned during error recovery;
                traversals must skip; §9.3)
```

Rules:

- Values are append-only within a range; a retired kind value is
  never reused, so old dumps and test fixtures stay interpretable.
- The exact kind list belongs to the grammar slice; this document
  fixes the range discipline and the two sentinel values.
- `kind` is written once at construction and never mutated, except
  the single transition to `Tombstone` during error recovery, which
  must happen before the tree is handed to any later phase.

### 4.3 Fields `a`–`d` and `aux`: per-kind meaning

Fields are untyped `u32`s; their meaning is fixed per kind in a
single normative table (to be maintained with the grammar slice).
The conventions that table must follow:

- A direct child is a `NodeId` in `a`, then `b`, then `c`, then `d`,
  in source order, so generic walkers can iterate fields in order.
- A variable-length child list is stored as `c = children-arena
  offset`, `d = length` (in elements), reserving `a`/`b` for fixed
  children (e.g. call: `a = callee`, `c/d = arguments`; block:
  `c/d = statements`, `a = 0`). Length is a count of `NodeId`s,
  never a byte count.
- A name is a `SymbolId` in `a` (or `b` if `a` is a child).
- Small integers (operator code, literal sub-kind, arity when not a
  list) go in the first otherwise-unused field, never packed into
  `flags` if they can exceed a few bits.
- `aux` (`u64`) holds, per kind, exactly one of:
  - literal bits (signed/unsigned integer value, IEEE-754 bit
    pattern for floats — the *value*, if it fits; otherwise the
    literal text is in `extra` and `aux` points to it);
  - a packed `extra` reference: low 32 bits = offset into `extra`
    arena, high 32 bits = length in bytes;
  - two additional `u32` fields (`aux_lo`, `aux_hi`) for the rare
    kind needing five/six `u32`s — such kinds must be justified in
    the kind table, because they complicate generic walkers.
- Unused fields are **zero**. Not "unspecified": zero. This makes
  nodes comparable, hashable, and dumpable, and lets a generic walker
  treat a zero field as absent without per-kind knowledge in the
  common case.

Worked examples (illustrative; final kind numbers are the grammar
slice's):

```
BinaryExpr   a=lhs NodeId   b=rhs NodeId   c=operator code   d=0
             aux=0
CallExpr     a=callee       b=0            c=args offset     d=args len
IfStmt       a=condition    b=then-block   c=else-block|0    d=0
FnDecl       a=name Symbol  b=return-type  c=params offset   d=params len
             aux_lo=body NodeId, aux_hi=0     (justified: 5 fields)
IntLiteral   a=0 b=0 c=0 d=0  aux=value bits (or extra ref + flag)
IdentExpr    a=SymbolId     b=c=d=0  aux=0
```

### 4.4 `flags` (`u16`)

- Bits 0–7: per-kind flags (e.g. `is_mut`, `is_pub`, `has_else`
  redundant-but-cheap, literal-is-in-`extra`). Defined per kind in
  the kind table; meaningless bits must be zero.
- Bits 8–11: generic flags, same meaning for every kind:
  `SYNTHETIC` (node generated by desugaring, span may be borrowed),
  `ERROR_RECOVERY` (node contains/contains-under an error),
  `HAS_ATTRIBUTES` (attribute list in `extra`), one reserved.
- Bits 12–15: reserved, must be zero in v2; a reader encountering
  them set must treat the tree as from a newer version and refuse,
  not guess.

### 4.5 Construction discipline

Nodes are built in two steps because children are usually parsed
before the parent is known to exist, yet pre-order numbering (§8.2)
wants the parent numbered first. The resolution:

1. **Reserve-then-fill** where the kind is known up front (blocks,
   declarations, parenthesised constructs): allocate the node,
   parse children, then fill fields. The node temporarily has
   `kind = Invalid`; it must be completed before any other code can
   observe the arena, and error paths must either complete it as
   `Error` or tombstone it.
2. **Build-then-allocate** where the kind is decided by what follows
   (Pratt expression parsing: a primary becomes the lhs of a binary
   node only when an operator is seen): children get lower ids than
   the parent. This is accepted; §8.2 explains why locality is still
   good.

Either way: a node is fully initialised (all 32 bytes written,
padding-free by construction since fields tile the 32 bytes exactly)
before its id is stored into any other node or child list. There is
no observable half-written node outside the parser's own stack.

Child lists are built by first collecting child ids in a scratch
buffer on the parser stack (or a reusable scratch arena), then
copying them contiguously into the `children` arena in one bump
allocation. Appending one-by-one to the arena is forbidden: another
allocation could interleave and break contiguity. The copy is
`4 * len` bytes; for very long lists (generated code, huge array
literals) the scratch buffer itself must be bounded and growable
with the same checked arithmetic as §7.

---

## 5. Arena header and assembly ABI

### 5.1 Header layout

One header per arena, fixed offsets, identical on all targets
(pointers are native-width; the header is runtime state, not a
serialised format):

```
offset  size  field
------  ----  ------------------------------------------------------
 0       8    chunk_table      ptr to array of chunk base pointers
 8       8    cursor           ptr to next free byte in current chunk
16       8    chunk_end        ptr one past current chunk
24       8    current_chunk    base ptr of current chunk
32       4    chunk_count      u32
36       4    chunk_table_cap  u32
40       4    element_count    u32  (nodes / children / spans issued)
44       4    element_cap      u32  (configured cap, §7)
48       8    total_bytes      u64  (bytes obtained from backing alloc)
56       8    byte_cap         u64  (configured cap, §7)
64       4    generation       u32  (§2.3)
68       4    element_size     u32  (32 / 4 / 12-equivalent / 1)
72       8    backing_ctx      opaque ptr for the backing allocator
80       8    error            ptr to error record, or 0
```

Header size 88 bytes, padded to 96 for alignment of an array of
headers. Field offsets are ABI: assembly code hard-codes them, so
they change only with a version bump of this document.

### 5.2 Alignment

- Chunk bases: 64-byte aligned (cache-line aligned), so node slots
  never straddle cache lines and the first node of a chunk starts a
  fresh line.
- `cursor` starts at the chunk base and advances by multiples of the
  element size; node allocations are therefore always 32-byte
  aligned, `extra` allocations are rounded up to 8-byte alignment
  (rounding is checked arithmetic, §7).
- The backing allocator interface must guarantee 64-byte alignment
  or over-allocate and align up, storing the original pointer for
  release. Which strategy is used is invisible above the interface.

### 5.3 Allocator fast path (x86-64, illustrative)

Allocating one node, header pointer in `rdi`, returns node pointer in
`rax`, or jumps to the slow path. This is a *specification sketch*,
not existing code:

```asm
; arena_alloc_node(rdi = header) -> rax = node ptr, or slow path
    mov     rax, [rdi + 8]        ; cursor
    lea     rcx, [rax + 32]       ; candidate new cursor
    cmp     rcx, [rdi + 16]       ; chunk_end
    ja      .slow_path            ; does not fit (unsigned)
    mov     [rdi + 8], rcx        ; commit cursor
    ; caller zeroes/fills [rax, rax+32) and increments element_count
    ; after the cap check (§7) — order matters, see below
    ret
```

Requirements this sketch must satisfy in real code:

- The cap check (`element_count < element_cap`) and the chunk-fit
  check both happen **before** the cursor is committed. A failed
  allocation leaves the arena byte-for-byte unchanged, so error
  recovery can continue allocating error nodes (subject to the same
  cap; §9.3).
- The comparison is unsigned (`ja`, not `jg`): pointer arithmetic
  near the top of the address space must not invert the test.
- No calls, no stack use, no flags assumptions beyond the compare in
  the fast path; the slow path (new chunk, cap error, backing
  failure) is a separate routine with a normal calling convention.
- AArch64 equivalent: `ldr` cursor/end, `add` candidate, `cmp`,
  `b.hi` slow path, `str` cursor. Same invariants.

Whether the fast path is inlined at each parser call site or is a
leaf routine is an implementation choice; the observable contract —
checks before commit, unchanged arena on failure — is not.

### 5.4 What assembly must not do

- No node field may be accessed at a hard-coded offset that disagrees
  with §4.1; offsets are named constants shared between assembly and
  any host-language headers, generated from one source of truth if
  the toolchain allows.
- No assumption that `element_count` fits in a signed 32-bit
  register for comparison purposes; use unsigned compares throughout.
- No storing of raw node pointers in the tree, in `extra`, or across
  an allocation (§3.3).

---

## 6. Span storage

### 6.1 `Span` value

```
Span { file_id: u32, start: u32, end: u32 }   ; byte offsets, [start, end)
```

- Offsets are **byte** offsets into the source file, not character
  or line/column. Line/column is derived at diagnostic time from a
  line-start table owned by the source manager. This keeps spans
  12 bytes, makes them encoding-agnostic (UTF-8 validation is the
  lexer's problem), and avoids storing redundant data that can
  disagree.
- `end >= start` always; zero-length spans (`start == end`) are
  legal and used for insertion-point diagnostics (e.g. missing
  token). `end` may equal the file length (EOF position).
- `file_id` identifies the source file within the session;
  `file_id 0` is reserved and never a real file.
- A single file larger than 4 GiB cannot be represented. The parser
  must reject such input up front with a clear error (§7.3), not
  truncate offsets. (Splitting input is the user's remedy; v2 does
  not chunk source files.)

### 6.2 Storage: three parallel arrays

Spans are stored struct-of-arrays: three `u32` arrays `span_file[]`,
`span_start[]`, `span_end[]`, each in its own chunk chain, indexed by
`span_id`. Rationale: diagnostic rendering typically needs `start`
for many spans (sorting, filtering) before it needs `end` or
`file_id`; SoA lets that pass stream one 4-byte-per-span array
instead of striding 12-byte records. The cost — three chunk tables
instead of one — is confined to the span arena implementation.

`span_id 0` is the null span: slot 0 of each array is permanently
zero (`file_id 0, start 0, end 0`) and means "synthetic / unknown".
Every real span has `span_id >= 1`. A node whose `span_id` is 0
must still be diagnosable via its nearest ancestor with a span;
diagnostic code must implement that walk rather than assume every
node has a span.

### 6.3 Span allocation policy

- One span per node that corresponds to source text, allocated when
  the node is completed, covering the node's full extent (first
  token start to last token end). Parent spans therefore contain
  child spans for well-formed constructs; error recovery may break
  containment, and consumers must not assert it unconditionally.
- Spans are **not deduplicated** in v2. Dedup would need a hash table
  on the parse hot path to save 12 bytes per duplicate; duplicates
  are uncommon outside desugaring. Desugared/synthetic nodes reuse
  the originating node's `span_id` (sharing an id is always legal;
  spans are immutable) and set the `SYNTHETIC` flag.
- Span count is bounded by node count in practice (≤ 1 new span per
  node), but the spans arena has its own cap (§7) regardless; a
  parser bug must hit a cap, not corrupt memory.
- Token spans are not stored in this arena. The lexer produces
  `(start, end)` pairs consumed immediately by the parser; only node
  spans persist. If a future tool needs every token (formatter,
  highlighter), it re-lexes or uses a separate token arena — it does
  not bloat this one.

### 6.4 Span arithmetic safety

`start`/`end` come from lexer offsets already validated against the
file length. Any computed span (joining two child spans) must use
`min(start)` / `max(end)` only when both spans share a `file_id`;
joining across files (macro-like expansion, includes) is forbidden —
the result is the synthetic span 0 plus the `SYNTHETIC` flag, because
a cross-file range is meaningless and historically a source of
diagnostic crashes in other compilers.

---

## 7. Memory bounds

### 7.1 Caps (all configurable, all enforced)

Every arena has two caps; exceeding either fails the allocation:

| Cap | Default (design target) | Meaning |
|-----|------------------------|---------|
| `element_cap` (nodes) | 16,000,000 | max nodes per parse (~512 MiB of node data at the cap; real files are orders of magnitude smaller) |
| `element_cap` (children) | 32,000,000 | max child-list entries |
| `element_cap` (spans) | 16,000,000 | max spans |
| `byte_cap` (per arena) | derived: `element_cap × element_size`, rounded up to chunk granularity | max bytes obtained from backing allocator |
| `byte_cap` (`extra`) | 256 MiB | max wide-payload bytes per parse |
| total parse memory | sum of arena byte caps, checked as `u64` | reported in the error when hit |

Defaults are starting points for implementation, to be tuned only
with evidence from real inputs; the *mechanism* (explicit caps,
checked before commit, clean error) is the specification. Caps are
settable per parse by the driver (flags > environment > config >
defaults, consistent with Pirbaba's resource-governance direction),
printed in verbose/diagnostic output, and invalid values (zero,
negative, overflowing the representation limits of §3.1/§6.1) are
rejected at startup with a standard error — never silently clamped.

### 7.2 Checked arithmetic

Every size computation is checked, in assembly as explicitly as in a
host language:

- `element_count + 1` must not wrap `u32` and must be `<= element_cap`.
- Chunk growth: `new_chunk_size = min(2 × old, max_chunk)` with the
  doubling checked against overflow and against remaining `byte_cap`.
- `extra` allocation: `align_up(len, 8)` checked; `offset + len`
  checked against `u32` (the packed `aux` reference, §4.3) and
  against `byte_cap`. An `extra` payload longer than `2^32 - 1`
  bytes is rejected, not truncated.
- Child-list copy: `len × 4` computed in 64 bits, checked against
  remaining children capacity before the copy begins.
- `total_bytes` accumulates in `u64` and is checked against
  `byte_cap` before each backing allocation, including chunk-table
  growth itself (the table is memory too).
- Pointer candidate computations (`cursor + size`) use unsigned
  comparison against `chunk_end` (§5.3); a candidate that wraps the
  address space compares as "does not fit" and takes the slow path,
  which must then fail cleanly rather than allocate a chunk that
  makes the wrap reachable.

### 7.3 Input-size bound

Before parsing, the driver checks `file_length <= 0xFFFF_FFFF`
(4 GiB − 1) so every byte offset fits the span representation with
EOF representable, and `file_id` assignment cannot overflow its
`u32`. Inputs failing this are rejected with a named error before
any arena allocation. This is a representation bound, stated here so
it is a deliberate, documented limit rather than a discovered bug.

### 7.4 Failure behaviour

Allocation failure (cap or backing store) during parsing:

1. The arena is left unchanged (§5.3).
2. The parser records a single fatal diagnostic ("input too large"
   class, naming which cap and its value) and unwinds to the top of
   the parse. It does not attempt error recovery past a memory cap:
   recovery itself needs allocations.
3. No partial tree is handed to later phases. Arenas are released or
   reset by the driver.
4. The process does not abort, segfault, or print a stack trace for
   this condition; it is an ordinary, reportable error with a
   non-zero exit status. (Aborting is reserved for internal invariant
   violations in checked builds, §3.3 — a different category.)

The distinction matters for fuzzing: *any* input bytes must produce
either a tree, a parse error, or a cap error — never a crash. That
is an acceptance criterion (§11), not an aspiration.

### 7.5 What bounds do not cover

Caps bound arena memory. They do not bound parser stack depth
(recursion on deeply nested input — the parser slice must impose
its own nesting limit and convert excess depth into a parse error,
since an arena cap does not stop `((((…` from overflowing a native
stack), lexer buffers, the symbol intern table, or later phases.
Each of those needs its own stated bound in its own slice; this
document flags the gap so it is not mistaken for covered.

---

## 8. Cache efficiency

### 8.1 Node size vs. cache lines

32-byte nodes, 64-byte lines: two nodes per line, no straddling
(§5.2). A pass reading every node streams 32 bytes per node with
perfect spatial locality within a chunk and one chunk-table lookup
per 2,048 nodes. At the default node cap the node arena is ~512 MiB
— far beyond any cache — but realistic files (10⁴–10⁶ nodes,
0.3–32 MiB) fit L2/L3 wholly or largely, which is the regime the
design optimises for. Claims beyond this arithmetic require
measurement (§10) and must not be made from the layout alone.

### 8.2 Allocation order = traversal order (approximately)

Recursive-descent parsing allocates a node when its construct is
recognised. With reserve-then-fill (§4.5) parents precede children
(pre-order); with build-then-allocate (expressions) a parent follows
its left subtree but precedes its right siblings' subtrees. Either
way, nodes visited close together in a depth-first walk tend to have
close ids, hence close addresses, hence shared cache lines and
effective hardware prefetching. Sibling subtrees are contiguous
ranges of ids except where expression nesting interleaves them —
still local.

Child lists reinforce this: the `NodeId`s of a block's statements are
contiguous in the `children` arena, so iterating statements streams
the id array and then touches statement nodes in allocation order.
The alternative (linked sibling chains through node fields) was
rejected: it serialises traversal into dependent loads and scatters
the ids across node fields.

### 8.3 Hot/cold split

- Spans (§6) and `extra` payloads are out of the node: a type-check
  or codegen walk that needs no diagnostics and no literal text
  never loads them. This is the single biggest bandwidth saving in
  the design and the reason `span_id` is 4 bytes in the node instead
  of a 12-byte inline span (which would also break the 32-byte
  stride).
- Within the node, `kind`/`flags`/`span_id` occupy the first 8
  bytes: a walk that only classifies nodes still pulls the full
  64-byte line (two nodes) — accepted, since such walks usually
  then descend into children named in the same line's second half.
- No field is placed for "alignment aesthetics" against this: the
  layout in §4.1 is final unless measurements (§10) justify a
  versioned change.

### 8.4 Known cache weaknesses (stated, not hidden)

1. **Index indirection.** Every child dereference is
   table-load + shift + add (§3.3) and a potential cache miss on the
   chunk table if a walk jumps between distant chunks. Mitigation:
   chunk table is tiny (one pointer per 2,048 nodes; 8 KiB at
   2M nodes) and stays in L1/L2.
2. **AoS waste for kind-only passes.** Reading only `kind` streams
   32 bytes per useful 2. If profiling later shows kind-only passes
   dominating, the remedy is a derived SoA index built by that pass,
   not a layout change that penalises every other pass. Decision
   requires data (§10).
3. **Child-list double touch.** Iterating a list loads the id array
   (children arena) and then each node (nodes arena): two streams.
   Both are sequential, so prefetchers handle them; a fused
   "inline first N children" scheme was considered and rejected for
   v2 complexity.
4. **`extra` pointer-chasing** for string/big-int literals: inherent;
   literal-heavy passes are rarely the bottleneck, and interning
   means repeated literals share one `extra` payload where the
   grammar slice chooses to intern them.

### 8.5 Prefetching

The design does not require software prefetch instructions; the
access pattern is sequential enough for hardware prefetchers.
An implementation *may* add prefetch of the next sibling node while
processing the current one in known-hot walks, only with before/after
measurements on representative inputs, and must not prefetch through
an unchecked id (prefetching an invalid address is architecturally
harmless on x86-64/AArch64 but masking a bug is not).

---

## 9. Semantics the layout must support

### 9.1 Generic traversal

A walker with only the kind table (§4.3) can visit every child of
every node: fixed children in `a`–`d`/`aux_lo` where the table says
"child", plus the `c/d` list where the table says "list". The kind
table must therefore be machine-readable (generated table, not prose
only) so walkers, dumpers, and validators are generated from the
same source as the parser's constructors. Hand-written per-kind
child enumeration in multiple places is a defect waiting to happen.

### 9.2 Validation

A debug/checked validator must be able to assert, for any tree the
parser produces:

- every `kind` is in a defined range, reserved flag bits are zero;
- every child `NodeId` is 0 (where optional), `ERROR_NODE`, or
  `1..=node_count`, and never points to a `Tombstone`/`Invalid` node
  in a finished tree;
- every `c/d` list lies within the children arena
  (`offset + len <= children_count`, computed in 64 bits);
- every `span_id` is `0` or `<= span_count`; every span satisfies
  `start <= end <= file_length` for its `file_id`;
- every `aux` extra-reference lies within the `extra` arena;
- unused fields are zero (§4.3);
- the tree is acyclic *by construction* (children are allocated
  before or reserved before parents complete; a validator may still
  check with a visited set in tests, where cost does not matter).

### 9.3 Error recovery

- A failed construct yields an `Error` node (kind `0x0001`) with the
  best available span, so parents always receive a valid `NodeId`
  and construction never special-cases failure. `ERROR_NODE`
  (`0xFFFF_FFFF`) is only for fields where even allocating an error
  node was impossible (cap reached — but §7.4 then aborts the parse,
  so this is a defensive sentinel, not a normal path).
- Nodes abandoned mid-construction become `Tombstone` and are
  unreferenced; they still occupy arena space until reset. Recovery
  must be bounded (max errors per parse, after which parsing stops)
  so pathological input cannot fill the arena with tombstones and
  error nodes — the caps (§7) are the backstop, the error limit is
  the polite path.
- `ERROR_RECOVERY` flag (§4.4) propagates to ancestors so later
  phases can skip subtrees containing errors without re-walking.

### 9.4 Serialisation boundary

Arena bytes are not a file format: chunking, caps, and id assignment
are implementation details that may change between versions. Any
future AST cache/dump format must serialise nodes field-by-field
with its own version header and validate on load exactly as §9.2,
treating the file as untrusted input. Dumping raw arena memory to
disk and mapping it back is forbidden.

---

## 10. Testing strategy (to be implemented with the code)

Nothing in this section has been run. It defines what must exist
before this slice can be called done.

### 10.1 Unit tests

- Allocator: allocate 0, 1, chunk-boundary−1, chunk-boundary,
  chunk-boundary+1 nodes; verify ids, addresses' alignment,
  `element_count`, and that earlier node bytes are unchanged by
  later allocations and chunk growth.
- Cap enforcement: set tiny caps (e.g. 10 nodes) via the same
  configuration path users get; verify the 11th allocation fails,
  the arena is unchanged, and the error names the cap.
- Overflow arithmetic: drive the checked-arithmetic helpers with
  values near `u32`/`u64` limits directly (they must be testable
  without allocating exabytes — factor them as pure functions).
- Span arena: null span, zero-length span, EOF span, cross-file join
  refusal (§6.4), span cap.
- Child lists: empty list (`c` arbitrary-but-zero, `d = 0` — the
  convention is `c = 0, d = 0`), single child, list spanning a
  children-chunk boundary, list length at cap.
- Reset: allocate, reset, reallocate; verify ids restart, generation
  increments, and (checked build) stale-generation access traps.
- Node encoding: construct one node of every kind via the generated
  constructors; validator (§9.2) accepts; hand-corrupt each field
  class and verify the validator rejects.

### 10.2 Property / fuzz tests

- Random valid programs (grammar-based generator): parse, validate
  (§9.2), dump, re-parse the dump where the grammar allows, compare
  tree shapes.
- Random bytes / mutated programs (coverage-guided fuzzer): the only
  permitted outcomes are tree, parse error, or cap error (§7.4).
  Any crash, hang, or sanitizer finding is a release blocker.
  Run under AddressSanitizer/UBSanitizer for host-language builds
  and under a memory checker for assembly builds where available.
- Determinism: same input parsed twice (and on both targets, once
  both exist) yields identical node dumps.

### 10.3 Bounds and adversarial tests

- Deeply nested input at and beyond the parser's nesting limit
  (§7.5): clean parse error, no stack overflow.
- Input at the 4 GiB span bound: tested with a sparse/mocked source
  length, not a real 4 GiB fixture; rejection happens before
  allocation (§7.3).
- Huge flat constructs: 1M-argument call, 1M-statement block,
  1M-element array literal — child-list scratch growth (§4.5) and
  caps behave; timing recorded to catch accidental O(n²).
- Error-recovery flood: input crafted to maximise error nodes;
  error limit (§9.3) stops the parse before caps do.

### 10.4 Performance measurement (before any performance claim)

- Benchmark corpus: small file (~1 KiB), medium (~100 KiB), large
  generated file (~5 MiB), literal-heavy and nesting-heavy variants.
- Metrics: parse wall time, nodes/sec, peak arena bytes vs. source
  bytes (target: report the ratio; no target ratio is promised
  until measured), cache misses via hardware counters
  (`perf stat` or platform equivalent) for parse and for a full
  validation walk.
- Comparisons that would justify layout changes (§8.4): AoS vs. SoA
  kind pass, inline span vs. span table, 32 B vs. 64 B node. Each
  comparison is an experiment with recorded numbers, not an opinion.
- Assembly fast path: verify by disassembly inspection that the
  inlined allocation matches §5.3's contract (checks before commit,
  unsigned compares, no calls).

### 10.5 Cross-target tests

- Same test corpus on x86-64 and AArch64 (native or emulated CI):
  identical dumps, identical errors, identical cap behaviour.
- Header-offset static assertions in every language that touches
  the layout (C `_Static_assert`, Rust `const` assertions, Go
  `unsafe.Offsetof` tests) so an offset drift fails the build, not
  a user.

---

## 11. Acceptance criteria

This slice is done when **all** of the following are true, with
evidence (test output / CI run / benchmark record) for each.
Until then it is unimplemented, regardless of how much code exists.

1. [ ] Arena allocator implemented (assembly fast path per §5.3, or
       a host-language equivalent honouring the same contract) with
       chunked growth, 64-byte-aligned chunks, reset + generation.
2. [ ] Node layout exactly per §4.1 (32 B, field offsets as tabled),
       enforced by static assertions in every consuming language.
3. [ ] Kind ranges, flag discipline, unused-fields-zero, and the
       machine-readable kind/field table (§9.1) in place; generic
       walker and validator generated from it.
4. [ ] Span arena per §6 (SoA, null span, byte offsets, cross-file
       join refusal) and ancestor-span diagnostic fallback.
5. [ ] All caps of §7.1 configurable, validated at startup, enforced
       before commit; allocation failure leaves arenas unchanged and
       produces the §7.4 error behaviour.
6. [ ] Checked arithmetic (§7.2) everywhere sizes are computed,
       including chunk-table growth and `extra` alignment rounding.
7. [ ] Input-size bound (§7.3) enforced before allocation.
8. [ ] Error recovery per §9.3: `Error` nodes, tombstones, error
       limit, `ERROR_RECOVERY` propagation; no partial tree escapes
       a failed parse.
9. [ ] Unit tests (§10.1) pass, including tiny-cap and
       boundary tests.
10. [ ] Fuzzing (§10.2) run for a recorded duration with zero
        crashes/hangs/sanitizer findings; corpus checked in.
11. [ ] Adversarial tests (§10.3) pass, including nesting limit and
        huge flat constructs without quadratic blow-up.
12. [ ] Determinism verified (§10.2): identical dumps across runs
        (and targets, when both exist).
13. [ ] Performance measured per §10.4 and recorded; any layout
        change since this document justified by those numbers and
        made as a versioned revision of this spec.
14. [ ] Documentation updated: this file's status line changed from
        "not implemented" only when 1–13 hold, with pointers to the
        implementation and evidence.

Explicitly **not** acceptance evidence: lines of code written, node
kinds enumerated, benchmarks of other compilers' arenas, or a demo
parse of one small file.

---

## 12. C / Rust / Go implementation criteria

The layout is language-neutral; the implementation language for the
parser/arena (and for any reference implementation used to validate
the assembly) must be judged against the criteria below. These are
criteria and known trade-offs, not a decision — the decision belongs
to the project owner with §10.4 measurements in hand. No
implementation in any of the three exists yet.

### 12.1 Criteria (apply to whichever language is chosen)

| # | Criterion | Why it matters here |
|---|-----------|---------------------|
| 1 | Exact layout control: 32 B node, fixed offsets, no hidden fields | §4.1 is ABI for assembly interop |
| 2 | Checked arithmetic without heroic effort | §7.2 is the memory-safety story for untrusted input |
| 3 | No GC scanning/pause over arena memory; predictable release | Arenas are large, pointer-free (by design), and freed whole |
| 4 | Assembly interop: calling convention, header struct sharing, inlinable fast path or FFI to it | §5 is specified at the ABI level |
| 5 | Fuzzing + sanitizer story | §10.2 acceptance depends on it |
| 6 | Cross-target: x86-64 + AArch64, same behaviour | §10.5 |
| 7 | Build reproducibility and toolchain availability on the owner's machines | A design that cannot be built cannot be accepted |
| 8 | Maintenance: how easily the kind table (§9.1) generates constructors/walkers/validators | Prevents hand-synchronised tables |

### 12.2 C

- Layout: `struct` with `_Static_assert(sizeof == 32)` and offset
  asserts; full control, zero overhead. Fast path inlines trivially;
  assembly interop is native (System V / AAPCS64).
- Safety: none by default. Every §7.2 check is manual; a missed check
  is memory corruption on untrusted input. Mitigations required if
  chosen: `-fsanitize=address,undefined` in CI and fuzzing,
  `-fwrapv` must *not* be used to paper over signed-overflow bugs,
  checked-arithmetic helpers as the only way to compute sizes,
  and the validator (§9.2) in debug builds.
- GC: none; arena release is explicit. Criterion 3 fully met.
- Verdict shape: best ABI/assembly fit, worst safety margin. Viable
  only with the sanitizer/fuzz discipline of §10 treated as
  non-optional.

### 12.3 Rust

- Layout: `#[repr(C)]` node struct with `const` size/offset
  assertions; `NodeId` as a `#[repr(transparent)]` newtype over
  `u32` prevents id/offset confusion at compile time — a real
  advantage given §4.3's untyped fields.
- Safety: bounds-checked slice access and checked arithmetic
  (`checked_add` etc.) make §7.2 natural; the arena itself needs
  either safe chunk storage (`Vec<Box<[Node; 2048]>>`-style, with
  index math in safe code) or a small, audited `unsafe` core behind
  a safe API. The `unsafe` surface, if any, must be enumerated and
  justified per block.
- GC: none; ownership models arena lifetime well (ids are `Copy`
  integers, so the borrow checker is not fighting the tree shape —
  a key reason indices beat references here).
- Assembly interop: `extern "C"` header struct + inline fast path in
  Rust, or `core::arch::asm!` where truly needed; must not let
  inlining assumptions break §5.3's contract.
- Fuzzing: `cargo-fuzz`/libFuzzer and sanitizer support are mature.
- Verdict shape: strongest safety/layout balance; cost is toolchain
  weight and the discipline of keeping `unsafe` minimal and audited.

### 12.4 Go

- Layout: struct field order is compiler-chosen in principle
  (in practice source order), no `repr(C)` equivalent; exact offsets
  require `unsafe.Offsetof` tests and can break across Go versions.
  Sharing the §5.1 header with assembly means cgo or `//go:linkname`
  hacks — both fragile.
- Safety: bounds checks and memory safety are strong, but integer
  overflow wraps silently (checks are manual, as in C, though the
  consequence is a wrong value rather than corruption — provided
  no `unsafe` is used; the moment `unsafe` enters for layout
  control, that protection thins).
- GC: the arena would be a large `[]Node`/`[]byte`; pointer-free
  element types keep GC scanning cheap, but allocation of chunk
  backing store goes through the Go heap, release timing is the
  GC's, and the §5.3 assembly fast path is effectively unavailable
  (Go assembly is its own dialect, no inlining of hand-written asm
  into the parser). Criterion 3 partially met, criterion 4 poorly.
- Strengths: fastest to write a *reference* implementation in,
  excellent tooling, trivial cross-compilation, built-in fuzzing
  (`go test -fuzz`).
- Verdict shape: good for a throwaway/reference parser to validate
  the design and generate test fixtures; poor fit for the
  assembly-ABI production implementation this document specifies.
  If used as reference, its dumps must match the production
  implementation byte-for-byte (§10.2 determinism) — that equality,
  not the Go code, is the deliverable.

### 12.5 Decision rule

Pick the production language by scoring §12.1 with evidence:
a spike implementing §5 + §4 allocation and one traversal in each
candidate, measured per §10.4, fuzzed briefly per §10.2, and
reviewed for the size of its unsafe/manual-check surface. Record
the scores and the decision in a revision of this document.
Choosing by familiarity alone, or claiming a winner without the
spike, does not meet this slice's acceptance bar.

---

## 13. Risks and open questions

1. **Incremental parsing.** If Pirbaba later wants IDE-grade
   incremental reparse, this arena (mutable, single-parse, ids by
   allocation order) is the wrong foundation; a persistent tree
   design would replace it. Deciding early that v2 does not need
   this is a product decision the owner should make explicitly.
2. **Desugaring volume.** Heavy desugaring inflates node count with
   synthetic nodes. If a later phase desugars aggressively, it
   should build its own arena rather than mutate the parse tree,
   preserving span/flag semantics. Undecided; flagged here.
3. **Kind-table ownership.** §9.1 requires a machine-readable kind
   table shared by parser, walker, validator, and dumpers. Which
   slice owns it, and in what format, is open.
4. **Cap defaults.** §7.1 numbers are placeholders with the right
   shape. Real defaults need the §10.4 corpus and a decision about
   the largest file Pirbaba intends to support gracefully.
5. **32-bit targets.** Header (§5.1) assumes 64-bit pointers.
   A 32-bit target needs a header variant; node layout is unaffected.
   Whether 32-bit is a v2 target at all is open.
6. **Symbol interning interaction.** `SymbolId` stability across
   parses (§2.1) couples arena lifetime to session lifetime; the
   intern table slice must confirm this contract.
7. **Error-node span quality.** §9.3 requires "best available span";
   what that means per construct is grammar-slice detail that
   diagnostic quality depends on.

---

## 14. Summary

Fixed 32-byte nodes addressed by `u32` ids, bump-allocated in
64 KiB chunks; child lists contiguous in their own arena; spans in a
separate struct-of-arrays table reached by `span_id`; wide payloads
in an `extra` byte arena; every allocation cap-checked and
overflow-checked before the cursor moves; failure is a clean parse
error, never corruption; allocation order tracks traversal order so
cache behaviour is sequential by construction. The layout is
specified to assembly-ABI precision and is implementable in C or
Rust for production, with Go suited to a reference implementation.

**None of it is implemented yet.** This document is the design and
the acceptance bar (§11), not evidence of progress beyond design.
