# Pirbaba (.prr)
English = Bangla = Banglish 1:1:1. Fast as C, memory-safe as Rust, compile-time fast as Go.
Written in x86-64 assembly. Bootstrap first. Every step verified against all three.

## Stage0 (bootstrap)
Hand-written x86-64 assembly compiler `asm/pirbabac.s` (syscalls only, no libc).
Subset: fn/let/return/if/else/while, i64/bool, arithmetic, comparisons, calls/recursion, locals,
type/mut/bounds/borrow checks, struct/enum/match, &str, Option/Result with `?`,
generics (monomorphized fn/struct/enum, turbofish + inference) and nested
composite field/payload types (Option<Point>, Pair<i64,bool>, field chains) —
each keyword in English, Bangla script and Banglish 1:1:1 (see `examples/fib_*.prr`, all exit 42).
Codegen: register-allocated locals, constant folding, compare-branch fusion (BENCH.md).
Build+test: `sh tests/run.sh` · Bench: `sh bench/bench.sh` (numbers in BENCH.md)

## Stage1 (self-hosting) + single binary (step16)
Compiler written in Pirbaba itself: `stage1/pirbabac1.prr`, with type/
mut/borrow checking, struct/enum/match, Option/Result/`?`, generics +
nested composites, trilingual
diagnostics, and an own two-pass assembler + ELF64 writer.
`pirbaba input.prr output` compiles straight to a static ELF
executable — no `as`/`ld` needed; output ending `.s` emits asm text
instead. Stage0 builds stage1 once; after that pirbaba compiles
itself with no external toolchain: stage2 == stage3 byte-identical
for both ELF and asm (proof in `tests/run.sh`).
Honest limits: assembler covers the instruction forms this compiler
emits (not general-purpose asm), x86-64 Linux ELF only, borrow
checker does last-use NLL release, move semantics, defer
(block-scope LIFO, return/`?` paths), and basic lifetime elision
(one reference param tied to reference return); limits in BENCH.md
step18 (no Polonius, no Drop trait, no panic unwinding).

## Core std + modules (step19)
`use std;` / `byabohar std;` / `ব্যবহার std;` (also `mod name;`,
`use std::vec;`): splice imports, deduped and cycle-safe, in both
compilers. Core std in Pirbaba (`std/`): alloc (bump arena), io
(print/println/print_i64/eprint), Vec, String, Map (hash), Box, file IO —
every public name in English, Bangla script and Banglish 1:1:1.
`&str` is now a parameter/return type in both compilers.
See `std/README.md` and `examples/std_{en,bn,banglish}.prr` (exit 42).
Honest limits (step19, superseded for Vec/Map by step25): Box holds
i64 and String holds bytes, allocator leaks on grow/free (arena, no
Drop), no namespaces.

## Traits + impl + methods (step22)
`trait`/`gun`/`গুণ`, `impl`/`bastobayon`/`বাস্তবায়ন`,
`for`/`jonno`/`জন্য`, `self`/`ami`/`আমি`, `Self`/`nije`/`নিজে` —
1:1:1 in both compilers. Required + default methods (defaults may
call other trait methods), associated functions, inherent impls,
`&self`/`&mut self`/by-value `self` (primitive), impl for struct /
i64 / bool, method calls on value/`&`/`&mut` receivers with borrow
checking, `Type::assoc()` calls, and generic trait bounds
(`fn f<T: Shape>(s: &T)`, up to 2 bounds per type param, inferred
or turbofish) with conformance checking: missing/extra/duplicate
methods, signature mismatch, duplicate impl, unknown trait/method,
and unsatisfied bounds are trilingual compile errors. Static
dispatch in step22 (direct calls, monomorphized bounds); `dyn`
trait objects arrived in step25; generic methods, associated
types, supertraits and enum impls arrived in step39 (below).
Trait/type/impl must be defined
before use, receiver must be a simple variable. See
`tests/cases/trait_{en,bn,banglish}.prr` (exit 42) and
`tests/reject/trait_*.prr` / `method_*.prr`.

## Threads + atomics + mutex + channel (step23)
`thread_spawn(worker, arg)` / `suta_chalu` / `সুতা_চালু` is a
compiler form in both compilers: worker must be a safe
`fn(i64|bool|&Atomic|&Mutex|&Channel) -> i64` (basic Send/Sync
check; `&i64`, `&mut`, `&Vec`, struct-by-value and unsafe workers
are trilingual compile errors). `std/thread.prr` adds Thread
(join/detach/yield/sleep_ms over clone+futex), Atomic
(get/set/fetch_add/fetch_sub/compare_exchange/swap), futex Mutex,
and a bounded MPMC i64 Channel — every public name EN/Bangla/
Banglish 1:1:1; the allocator is spinlock-guarded for threads.
See `examples/thread_{en,bn,banglish}.prr` (exit 42) and
`tests/reject/thread_spawn_*.prr`. Honest limits: i64 can carry a
forged pointer, fields are public, detach leaks, no scoped
threads/closures/generic payload yet.

## Package + CLI + release (step24)
Single binary `pirbaba` (0.6.0, `VERSION`): `pirbaba version|help`,
`pirbaba build|run|test|check [file.prr] [-- args]`,
`pirbaba fmt [--check|--write] file.prr`, plus legacy
`pirbaba input.prr [output]`. Without a file, build/run/test/check read
`pirbaba.toml` in the current directory (`[package]` name/version/entry/
output; see repo root and `examples/hello/`). `run` propagates the child
exit code; `test` passes on exit 0 or 42; `check` compiles to /dev/null;
`fmt` reindents by brace depth (step33, string/comment-aware,
idempotent) plus trailing trim, blank collapse, final newline.
Dependencies + local registry landed step43 (see below).
Release: `sh scripts/release.sh` builds the single binary, verifies
stage2==stage3, packages `dist/pirbaba-<version>-linux-x86_64.tar.gz`
(binary + std + examples + docs) and writes/verifies `dist/SHA256SUMS`.
No tag is created; version stays `-dev` until a real release decision.

## dyn trait objects + generic collections + trilingual CLI (step25)

`&dyn Trait` / `&mut dyn Trait` in both compilers, trilingual
spelling `dyn` / `choloman` / `চলমান` (e.g. `&choloman Akar`,
`&বদলানো চলমান আকার`). A dyn value is a fat pointer (data ptr +
vtable ptr, like `&str`); method calls dispatch through a
`.rodata` vtable emitted per (trait, concrete type) pair actually
coerced. Coercion `&T -> &dyn Trait`, `&mut T -> &mut dyn Trait`
(and `&mut dyn -> &dyn`) happens at let/assignment/argument/return
sites with conformance checking: a type without the impl is a
trilingual compile error, as are unknown methods, `&mut self`
methods through `&dyn`, and associated/by-value-`self` methods
through dyn (not object-safe). See
`examples/dyn_{en,bn,banglish}.prr` (exit 42, both compilers +
single binary) and `tests/reject/dyn_*.prr`. Honest limits: bare
`dyn Trait` without `&` is rejected; no dyn struct fields, enum
payloads, `Option<dyn>`, arrays of dyn, or dyn as a generic type
argument; no concrete-to-dyn coercion in generic-call arguments
(pass an existing dyn value); `Self` return / by-value `Self`
parameter through dyn rejected (`&Self`/`&mut Self` parameters map
to `&dyn`/`&mut dyn`); receiver must be a simple variable;
trait/impl must be defined before use; supertraits,
associated types and generic methods landed in step39
(generic-method/assoc traits are not object-safe).

Generic collections: `Vec<T>`/`ভেক্টর<T>`/`vektor<T>` and
`Map<K, V>`/`মানচিত্র<K, V>`/`manchitro<K, V>` in std, all names
1:1:1. Scalar payloads (`T`/`K`/`V` = i64 or bool) use the plain
API (`vec_push`/`vec_get`/`vec_at`/`map_put`/`map_get`, …); struct
payloads use the ref API (`vec_push_ref`/`vec_get_ref`/
`vec_set_ref`/`vec_pop_ref`, `map_put_ref`/`map_get_ref`, Bangla
`_ধার`, Banglish `_dhar`), which copies `type_words::<T>()` words.
See `examples/generic_{en,bn,banglish}.prr` (exit 42). New
trilingual builtins: `type_words::<T>()`/`prokar_shobdo`/
`প্রকার_শব্দ` (compile-time word count), `cast::<T>(x)`/
`rupantor`/`রূপান্তর` (i64<->bool), unsafe `ref_addr(x)`/
`dhar_thikana`/`ধারের_ঠিকানা` (data pointer of a reference).
Honest limits: map keys are scalar only (i64/bool, single-word
hash); struct values need the ref API (scalar API rejects them at
instantiation); bool payloads use the scalar API (`&bool` exists
since step33 for locals/fields/params/returns); nested generic inference (e.g. `&Vec<Option<T>>`)
needs turbofish; generic std functions cannot carry the inline
marker, so the stdlib bench regressed (see BENCH.md); allocator
still leaks on grow/free (arena, no Drop).

Trilingual CLI (single binary; stage0 stays the bootstrap
input->asm compiler): every command in English / Banglish /
Bangla — `build`/`banao`/`বানাও`, `run`/`chalao`/`চালাও`,
`test`/`porikkha`/`পরীক্ষা`, `check`/`jachai`/`যাচাই`,
`fmt`/`sajao`/`সাজাও` (flags `--check`/`--jachai`/`--যাচাই`,
`--write`/`--lekho`/`--লেখো`), `version`/`shongskoron`/`সংস্করণ`,
`help`/`sahajjo`/`সাহায্য` (`--help`/`--version` kept). Messages
(help, check/test ok, fmt, cannot-read) print in the language of
the command spelling; `version` output stays `pirbaba 0.6.0`
in all three. CLI tests cover all three languages.

## Tooling: debug info, cache, lint, docs (step47)

Stage1 binary only (stage0 stays the bootstrap seed), every
command/flag/message in English / Banglish / Bangla 1:1:1:

- **Debug info** — `pirbaba build --debug|--dibag|--ডিবাগ
  [file] [output]`: per-function DWARF5. The ELF gains section
  headers plus `.debug_abbrev`/`.debug_info`/`.debug_line`:
  one subprogram DIE per top-level entry-file function (name,
  low/high pc, decl_line) and one line row per function.
  `.s` output emits the same sections as asm directives.
  Honest level: no variables/types/scopes/inline frames, no
  per-statement rows, no generic/const/decl or spliced-module
  functions; `--debug` + `--target` is an error. Suite verifies
  with `readelf`/`objdump` when available.
- **Incremental cache** — `build` caches the whole program in
  `.pirbaba-cache/<sha256>.bin`: key = version + debug flag +
  output kind + entry and recursively resolved `mod`/`use`
  dependency bytes + `pirbaba.toml`/`pirbaba.lock`. Second
  build hits, is byte-identical, and skips compilation
  (`cache: hit` printed trilingually); a changed dep misses.
  `--no-cache|--cache-chhara|--ক্যাশ-ছাড়া` opts out.
  Whole-program granularity only — no per-module reuse,
  eviction, or locking.
- **Lint** — `pirbaba lint|poramorsho|পরামর্শ
  [--deny-warnings|--sotorko-nishedh|--সতর্কতা-নিষেধ] file`:
  unused variable/parameter, unused function, unreachable
  code, needless `mut`, `== true` style; trilingual
  diagnostics with stable lint codes, exit 0/1 as documented
  in `LANGUAGE.md` §9. Textual/name-based, one file, no
  autofix.
- **Docs** — `pirbaba doc|noti|নথি file [output]
  [--format|--akriti|--আকৃতি html|markdown]`: `//!` module
  docs and `///` blocks plus signatures for fn/struct/enum/
  trait items and methods, Markdown by default, HTML by
  extension or flag, headings in the command language.

## ARM64 + WebAssembly backends (step26)
`pirbaba build --target arm64|wasm|windows|macos [file] [output]` — also
`banao --lokkho arm64|wasm|windows|macos` and
`বানাও --লক্ষ্য arm64|wasm|windows|macos` (1:1:1).
Subset compiler in the single binary: fn/let/mut/return/if/else/
while/break/continue, i64/bool, arithmetic/comparison/logic/
bitwise/shift, calls/recursion (<=8 args), trilingual keywords and
Bangla digits/identifiers; overflow/div0 trap (ARM exit 101, Wasm
trap). ARM64 emits assembly text (`_start` exits with main's value;
assemble/link with clang+ld.lld or GNU as/ld for aarch64). Wasm
emits a binary module exporting `main` (i64). Verified in
`tests/run.sh`: examples/target_{en,bn,banglish}.prr run under
node (main=42) and clang-assemble for aarch64 (e_machine=183).
Honest limits: no struct/enum/string/std/unsafe/borrow checking in
the target subset yet, no qemu on the dev VM so ARM code is
assemble/link-verified, not run-verified; stage0 stays x86-64 seed.

## Windows + macOS targets (step31)
Same subset compiler, x86-64 machine code emitted directly:
`--target windows` (alias `win64`/`pe`, default output `a.exe`)
writes a PE32+ console executable (MZ + PE signature, machine
0x8664, one `.text` section, kernel32 `ExitProcess` import — entry
calls `main`, exits with its value; overflow/div0 trap exits 101).
`--target macos` (alias `darwin`/`mach-o`) writes a Mach-O 64
x86_64 executable (`__TEXT` segment, LC_MAIN, dyld + libSystem
load commands; entry calls `main`, exits via the macOS exit
syscall, trap exits 101). Verified in `tests/run.sh` by header
bytes for all three example languages plus `objdump` PE import
parsing when available; the emitted x86-64 code was additionally
extracted and executed on the dev VM during development (exit 42
on an ops/loop program). Honest limits: **not run on Windows or
macOS** — no such machine here, so this is header/structure
verification only, no run claim; subset only (no
struct/enum/string/std/unsafe/borrow checking, <=6 args), no
debug info, no relocations/signing/notarization, Mach-O has no
`__LINKEDIT`/chained fixups.

## Fuzz gate + spec freeze draft (step27)
`sh tests/fuzz.sh [iterations] [seed]` feeds deterministic
adversarial inputs (deep nesting, huge literals, truncations, byte
flips, token soup in all three languages) to stage0, stage1 and the
ARM64/Wasm backends. Oracle: exit 0 or 1 only — never a segfault,
hang or compiler trap; accepted asm must assemble. A bounded gate
runs inside `tests/run.sh`. First runs found and fixed: nesting
segfaults (parse depth limit 256, trilingual diagnostic), literal
overflow trap/wrap (now a compile error), and invalid imm64
cmp/add/sub emission for big constants. `LANGUAGE.md` is the spec
freeze draft and `STABILITY.md` the stability policy draft —
both pending owner ratification, freeze gaps listed honestly.

## LSP + VSCode + docs guide (step28)
`pirbaba lsp` (= `bhasha-server` = `ভাষা-সার্ভার`): stdio JSON-RPC
language server in the single binary — diagnostics from the real
compiler check (trilingual EN/BN/Banglish message, mapped to
line/character), hover (trilingual keyword/type docs), completion
(trilingual keyword/type table). VSCode extension in
`editors/vscode/` (TextMate grammar, snippets, no-deps LSP client).
Guide in three languages: `docs/guide/en.md`, `docs/guide/bn.md`,
`docs/guide/banglish.md`. Honest limits: completion not scope-aware,
hover keywords/types only, diagnostics show the first compiler
error, one open document tracked, no marketplace package yet.

## Closures + async/await (step29, capture step48)
Closure literals `|x: i64| -> i64 { return x + base; }` capture
enclosing locals in both compilers (heap env, arena lifetime).
Capture modes are chosen from body use, Rust-style: read-only Copy
scalars snapshot by copy; read-only composite values (struct, enum,
tuple, array, `String`, `Vec`, ...) are shared captures — the closure
holds a shared borrow, so the source stays readable but cannot be
mutated or mutably borrowed while the closure is live; a capture the
body mutates (`p.x = ...`, `n = n + 1`, `vec_push(&mut v, ...)`) is an
`&mut` capture — exclusive borrow, mutations are written back and
visible after the call. Capturing a `&T` copies the reference;
capturing a `&mut T` moves the holder into the closure. A move
closure — `move |...| -> T { ... }` / `sorano |...| -> T { ... }` /
`সরানো |...| -> T { ... }` (`choluk`/`চলুক` already means
`continue`, so it is not reused) — takes ownership of composite
captures: the source is moved, the closure may be returned from its
maker, and mutations persist across calls. Fn values have type
`fn(i64) -> i64` / `kaj(songkhya) -> songkhya` /
`কাজ(সংখ্যা) -> সংখ্যা` (0-3 scalar-or-reference params, scalar-or-
reference return), named functions coerce to fn values, closures pass
as arguments and return from functions. `async fn` / `ekshathe kaj` /
`একসাথে কাজ` calls are lazy: they return `Future<T>` /
`Bhabishyat<T>` / `ভবিষ্যৎ<T>` without running the body.
`await` / `opekkha` / `অপেক্ষা` inside async fns, `block_on` /
`chaliye_dao` / `চালিয়ে_দাও` from sync code, `spawn_task` /
`dol_chalu` / `দল_চালু` enqueues a future as an executor task
returning `Task<T>` / `KajDol<T>` / `কাজদল<T>`, plus `ready_task` /
`prostut` / `প্রস্তুত`, `sleep_task` / `ghumo` / `ঘুমো`,
`yield_task` / `chharo` / `ছাড়ো` — all 1:1:1, type/move checked
(fn/Future/Task are non-Copy fat values; use-after-move, await
outside async, borrow conflicts against live captures, returning a
by-reference-capturing closure, and assignment to an immutable
capture are trilingual compile errors). See
`examples/async_{en,bn,banglish}.prr` (exit 42, both compilers +
single binary), `tests/cases/closure_capture.prr`,
`tests/cases/async_lazy.prr`,
`tests/cases/closure48_{en,std_en,bn,banglish}.prr`,
`tests/reject/{await,closure,future,spawn}_*.prr`.
Honest limits (step42): executor is stackless poll/waker with
heap state machines — tasks interleave on the driving thread,
sleep is a timer, await on a Task suspends; no
cancellation/select/user poll API; fn/Future/Task capture needs a
move closure; fn/Future/Task
cannot be struct/enum/Option/Result payloads, array elements,
generic arguments or references; async fns are scalar-only, not
generic/method/trait/unsafe/inline; env/task memory is arena
(never freed); ARM64/Wasm subset rejects closures/async cleanly.

## 1.0 gate audit + break/continue (step32)
`break`/`thamo`/`থামো` and `continue`/`choluk`/`চলুক` now work in
the main x86-64 language in both compilers (innermost loop, nested
loops, rotated-loop continue, defers of exited scopes run, outside
a loop is a trilingual compile error) — previously target-subset
only. `GATE_1_0.md` is the honest 1.0 ledger: verdict **NOT_READY**
(owner ratification of LANGUAGE.md/STABILITY.md and §12 freeze
gaps remain; safety proof limits, target run-verification and
per-run bench noise named there). `sh tests/conformance.sh` runs
the full suite + deep fuzz sweep + release-surface consistency;
the release tarball now ships LANGUAGE.md, STABILITY.md and
GATE_1_0.md. Also fixed: an LSP hover back-scan infinite loop for
words not at document start.

## Gap-fix (step33)
Closed from the GATE_1_0 ledger: `&bool`/`&mut bool` in both
compilers (locals, bool fields, params, lifetime returns, NLL/move,
trilingual cases + rejects); std net — blocking TCP/IPv4
(`TcpListener`/`TcpStream`, trilingual API, loopback cases; no
DNS/TLS/UDP/async, public fd fields); `fmt` brace-depth reindenter
(string/comment-aware, idempotent); mutex owner enforcement
(non-owner unlock / owner relock return false). Also fixed a
pre-existing async exit race: stage1 `_start` used thread-exit
(syscall 60) instead of exit_group (231), so a still-finishing
task thread could make the process exit 0 instead of main's code.
## Struct return (step34)
Struct by-value return in both compilers (EN/BN/Banglish 1:1:1):
sret pointer unified in `%r10` with stage0 enum/`Option` sret —
caller `lea temp,%r10` after argument pops, callee spills `%r10`
before param spill, return copy before defers, fallthrough
zero-fills. Generic (`Pair<T, i64>`, concrete `-> P`), method,
associated (`-> Self`), trait static + `&dyn` dispatch, `decl` +
definition all work; `main -> Struct`, wrong/scalar return and
decl/def sret mismatch are trilingual rejects. Also fixed stage0
enum-sret clobbers (5+ params, method/dyn calls). Honest limits:
no struct by-value parameters, `Option<P>` return remains
stage0-only (stage1 has no enum sret), no NRVO, internal ABI only
(not C ABI), target backends still reject struct programs.
514 tests, stage2==stage3 asm+ELF byte-identical. Verdict stays
**NOT_READY** for 1.0 — remaining blockers in `GATE_1_0.md`
(generic methods, associated types/supertraits,
enum impls, Drop, float, private fields, package registry,
stackless async, borrow/move proof, target run-verification,
owner ratification).
## Private fields (step35)
`priv`/`gopon`/`গোপন` struct fields in both compilers (1:1:1):
only the defining file may access a private field (literal, read,
write, borrow); cross-file access is a trilingual compile error.
Module splicing tracks per-segment file origin; inline/generic/
closure/trait-default bodies keep their defining file's origin, so
std inline accessors work from user code. Std owner fields sealed
(Vec/Map/String/Box/Thread/Atomic/Mutex/Channel/TcpListener/
TcpStream) with trilingual constructors (`vec_new::<T>()`,
`map_new::<K, V>()`, `string_new()`, `box_new()`, `atomic_new()`,
`mutex_new()`, `channel_new()`, `thread_empty()`,
`tcp_listener_new()`, `tcp_stream_new()`); all call sites migrated.
Also fixed stage1 turbofish-after-instance fn-value misparse and
stage0 find_member register clobber. Honest limits: file-granularity
privacy (no module-tree/friend form), `thread_wrap(ctl)` raw-handle
bridge remains, generic constructors need turbofish, unsafe forges
by design. 536 tests, stage2==stage3 asm+ELF byte-identical; bench
run2 all <=1.00 both stages (geomean stage0 0.906x, stage1 0.936x),
compile fib 7.3ms vs gcc 85.8ms. Verdict stays **NOT_READY** for
1.0 — next gaps: borrow CFG, float, generic methods.

## Drop + allocator free/reuse (step36)
Compiler-known `Drop`/`FeleDao`/`ফেলেদাও` trait, method
`drop`/`fele_dao`/`ফেলে_দাও` (`fn drop(&mut self) -> i64`, safe
only, no trait declaration) in both compilers 1:1:1. Droppable
struct locals drop at scope exit (fallthrough/return/`?`/break/
continue), LIFO interleaved with defer; own drop then fields in
declaration order; overwrite drops the old value; moved-from does
not drop; explicit `x.drop()` rejects; `forget(x)`/`bhule_jao(x)`/
`ভুলে_যাও(x)` suppresses drop. Template Drop impl
(`impl Drop for Vec`) covers all instantiations. Std owners drop:
Vec/Map/String/Box/Atomic/Mutex free, Thread detaches, Channel
closes (buffer leaked), Tcp* close fd. Allocator: 16 B header,
magic-checked `std_free` (double-free -1), free-list reuse zeroed,
small blocks chunk-bumped (256 KiB), large direct brk +
`std_extend`, large top shrink; grow frees old buffers; gap66
arena-leak characterization test rewritten as alloc_reuse.
Honest limits: no drop for temporaries/array/enum/Option/Result
locals/closure env/Task, conditional move leaks, no unwinding on
trap, Vec/Map elements not dropped, no splitting/coalescing.
565 tests, stage2==stage3 asm+ELF byte-identical. Bench three
full runs (median-of-21): geomean stage0 0.931/0.963/0.935x,
stage1 0.942/0.919/0.968x vs gcc -O2 (stdlib/threads/async cross
1.00 in some runs, VM noise); compile fib single-binary ~7.5ms vs
gcc ~86ms, stage1 self ~420ms. Alloc/free 64 B pair ~79ms per 1M
vs glibc malloc/free ~1ms (spinlock + zeroing, no tcache).
Verdict stays **NOT_READY** for 1.0 — next gaps: borrow CFG,
float, generic methods.

## Float (step38)
`f64`/`doshomik64`/`দশমিক৬৪` IEEE-754 binary64 in both
compilers 1:1:1: literals (ASCII/Bangla/mixed digits,
compile-time bits), `+ - * /`, unary `-`, NaN-unordered
comparisons, never traps (inf/NaN), no `%`, no mixed
i64/f64, no f64 condition. `cast::<T>` all directions
(f64->i64 saturates, NaN->0), `f64_bits`/`bits_f64`
trilingual bitcasts. Works as struct field, enum/Option/
Result payload, generic argument, closure capture, async
param/return, `&f64`/`&mut f64`. Std `print_f64`/
`println_f64`/`parse_f64` trilingual (fixed 6 decimals,
not shortest round-trip). Honest limits: no `[f64; N]`,
no `Map<f64, V>` keys, no match on f64, subset targets
reject float, literal not correctly rounded beyond ~19
significant digits, scalar float bench ~3.4x slower than
C (GPR-resident bits, xmm round-trip per op; BENCH.md).
621 tests, stage2==stage3 asm+ELF byte-identical. Verdict
stays **NOT_READY** for 1.0 — next gaps: generic methods,
associated types/supertraits, enum impls, stackless async,
package registry, owner ratification.

## Generic methods + associated types + supertraits + enum impls (step39)
Both compilers, EN/Bangla/Banglish 1:1:1 (`type`/`prokar`/`প্রকার`
is the associated-type keyword). Generic methods inherent, trait
required/default and impl, with bounds, call inference and
turbofish, monomorphized. Associated types: trait declaration,
impl binding, `Self::Item`, concrete projection `Square::Item`,
generic projection `S::Item`, bound equality
`S: Shape<Item = i64>`; missing/extra/mismatched assoc type,
unknown projection and binding mismatch reject trilingually.
Supertraits `trait Shape: Named` (multiple with `+`): subtrait
impl requires supertrait impl, supertrait methods resolve on
subtrait receivers, through `T: Shape` bounds and through
`&dyn` vtables (flattened). Enum inherent/trait impls with
`match self`, associated functions returning the enum, and
generic impls `impl<T> Maybe<T>` / `impl<T> Named for Maybe<T>`
/ `impl<T> Pair<T>`. Object safety: `&dyn` on a trait (or
supertrait) with generic methods or associated types rejects.
Also fixed: pre-existing stage0 segfault in 4+-parameter
inline/generic calls, and a variable shadowing a same-named
struct being misparsed as a struct literal (both compilers).
Honest limits: no by-value `self` for struct/enum, no GATs,
impl+method generic params <= 2 combined, <= 4 supertraits /
<= 4 associated types per trait, supertrait declared before
subtrait, receiver must be a bare variable, concrete projection
with two same-named assoc types resolves to the first (no
ambiguity error). 660 tests, stage2==stage3 asm+ELF
byte-identical. Bench two full runs (median-of-21): 8-bench
geomean stage0 1.086/1.082x, stage1 1.062/1.098x vs gcc -O2
(float bench ~3.4x dominates, step38 gap); 7-bench geomean
without float stage0 0.922/0.918x, stage1 0.903/0.932x
(stdlib stage0 1.046/1.051x crosses 1.00, VM noise).
Compile fib single-binary 8.0-8.5ms vs gcc 87.1-87.4ms;
stage1 self single-binary ~584-585ms (compiler growth).
Verdict stays **NOT_READY** for 1.0 — next gaps: stackless
async, package registry, raw-pointer type,
borrow/move proof, target run-verification, owner ratification.

## Float xmm speed (step40)
f64 locals/params are xmm8-xmm15 resident in both compilers
(up to 8 live; borrowed/method-receiver f64 vars and the 9th+
live f64 use a stack slot), float expressions are
destination-directed (accumulators update in place;
alias-unsafe assignments go via scratch), RHS xmm operands
are direct, float compares fuse into NaN-exact branches, and
xmm locals are caller-saved around user calls. Internal ABI
unchanged (f64 bits in GPRs at call/return). Borrow-in-loop
write visibility fixed for f64. Bench two full runs
(median-of-21): float stage0 0.903/0.927x, stage1
0.945/0.938x vs gcc -O2 (was ~3.4x, step38/39); 8-bench
geomean stage0 0.901/0.953x, stage1 0.934/0.906x.
Per-bench crossings above 1.00 remain in some runs
(sort/stdlib/threads, VM noise). Compile fib single-binary
8.2-8.3ms vs gcc 86.6-88.0ms; stage1 self single-binary
620-623ms. 671 tests, stage2==stage3 asm+ELF byte-identical.
Verdict stays **NOT_READY** for 1.0 — next gaps: stackless
async, package registry, raw-pointer type, borrow/move
proof, target run-verification, owner ratification.

## Raw pointers (step41)
`*mut T` / `*const T` (`*bodlano`/`*sthir`, `*বদলানো`/`*স্থির`)
in both compilers, trilingual 1:1:1: Copy, one word, no
borrow/move tracking; struct-field/enum/Option/Result payload,
generic `*mut T`, param/return, safe same-type comparison,
`*mut`→`*const` coercion. Deref read/write, `p.field`
read/write, scaled `p ± n`, element-difference `p - q`, and
every pointer cast (`cast::<*mut T>(addr)`, `cast::<i64>(p)`,
`&T`→`*const T`, `&mut T`→`*mut T`) are unsafe-only; write
through `*const` rejects. Limits: `*ident` deref only, no
method/`&p`/`impl for *mut T`, mixed const/mut compare
rejects, cast from `&mut x` keeps `x`'s borrow flag, null
deref segfaults. Bench two full runs (median-of-21): 8-bench
geomean stage0 0.941/0.936x, stage1 0.913/0.907x vs gcc -O2
(stdlib/threads stage0 cross 1.00 in both runs, VM noise).
Compile fib single-binary 8.1-8.2ms vs gcc 84.6-85.2ms;
stage1 self single-binary 645-650ms (compiler growth).
700 tests, stage2==stage3 asm+ELF byte-identical.
Verdict stays **NOT_READY** for 1.0 — next gaps: stackless
async, package registry, borrow/move proof, target
run-verification, owner ratification.

## Stackless async (step42)
`async fn` bodies are heap state machines in both compilers,
trilingual 1:1:1: poll(state, waker) -> Ready/Pending, executor
ready queue + timer list, `spawn_task` enqueues a task (no
thread), `sleep_task` is a timer, `yield_task` wakes itself and
suspends once, awaiting a Task suspends until completion wakes
the waiter. Tasks interleave deterministically on the driving
thread (proven 1,2,3,4 in `tests/cases/async_stackless_*`);
locals i64/bool/f64 survive suspension; nested await, await in
loops, await Task inside async, 100 spawned tasks and a
200-deep await chain are tested in all three languages, both
compilers + single binary. Live borrow across `await` rejects
trilingually. Honest limits: no cancellation/select/user
poll-waker API, dropping a Future/Task does not cancel it, a
spawned task that is never driven may never run, env/task
memory is arena (8512 bytes per async future), unwakeable
`block_on` traps 101, async fns scalar-only (<= 6 params).
Bench two full runs (median-of-21): 8-bench geomean stage0
0.862/0.879x, stage1 0.873/0.870x vs gcc -O2; async ratio
0.480/0.549x stage0, 0.468/0.510x stage1 — mostly removed
thread cost (C bench still pthread_create/join x50), not pure
codegen. Compile fib single-binary 8.0-8.2ms vs gcc
84.0-84.3ms; stage1 self single-binary 627-633ms.
713 tests, stage2==stage3 asm+ELF byte-identical.

## Package registry (step43, HTTP/signing/yank step47, HTTPS/auth/owners step48)
`pirbaba.toml` gains `[dependencies]`: `foo = "^1.0.0"` (caret
default; also `~`, `=`, `>=`, `>`, `<=`, `<`, `*`) or
`bar = { path = "../bar" }`. CLI trilingual 1:1:1:
`add|jog|যোগ <name>[@<req>]`, `fetch|ano|আনো`,
`publish|prokash|প্রকাশ`, `update|halnagad|হালনাগাদ`,
`yank|batil|বাতিল <name>@<version>`,
`unyank|batil_tolo|বাতিল_তোলো <name>@<version>`,
`owners|malik|মালিক <name> [--add-owner <user>]
[--remove-owner <user>]` (trilingual flags too), with
`--registry|--bhandar|--ভাণ্ডার <path|url>` (else manifest
`[registry] path`, else `PIRBABA_REGISTRY`, else
`.pirbaba-registry`), `--sign-key|--shakkhor_chabi|
--স্বাক্ষর_চাবি <key>` (else `PIRBABA_SIGNING_KEY`),
`--token|--gopon_chinho|--টোকেন <token>` (else
`PIRBABA_REGISTRY_TOKEN`) and `--user|--byaboharkari|
--ব্যবহারকারী <user>` (else `PIRBABA_REGISTRY_USER`). The
registry is a local directory `<registry>/<name>/<version>/`,
plain HTTP `http://<ipv4|localhost>[:port][/prefix]` via
raw TCP in the stage1 CLI, or HTTPS
`https://<host>[:port][/prefix]` via the native TLS 1.3
client (step49, `std/tls_core.prr`, no external curl) with
certificate + hostname verification always on, no
redirects, token only in the `Authorization` header inside
TLS — never argv/URL/logs; `PIRBABA_REGISTRY_CA` overrides
the system CA bundle for private CAs, still verified). Endpoints: `GET /index/<name>`,
`GET|PUT /packages/<name>/<version>/meta`,
`GET /packages/<name>/<version>/files`,
`GET|PUT /packages/<name>/<version>/files/<rel>`,
`PUT .../complete`, `PUT .../yank`,
`GET|PUT /owners/<name>`; `Content-Length` required, no
chunked encoding; test fixture
`tests/registry_http_server.js` (token auth + owners
enforcement + optional TLS via env). Auth: bearer token +
declared user on HTTP(S) requests (plain-HTTP token warns,
cleartext), 401/403 surfaced. Owners: per-package list
(local `.pirbaba-owners`, `/owners/<name>` endpoint, meta
`owners=`); first publish with a user claims the package,
non-owner publish/yank/owners edits are refused (client
and server), last owner cannot be removed; no user + no
owners = legacy unauthenticated mode. Local-directory
enforcement is cooperative only. Published versions are
immutable (duplicate publish rejects). Resolution picks the
highest non-yanked version satisfying every requirement
(transitive included, one version per name), writes
`pirbaba.lock` with sha256 tree checksums (and signature when
present), and fetches into `vendor/<name>/`; tampered
registry content fails checksum verification. Publish with a
signing key writes HMAC-SHA256 signature metadata over
name/version/tree-checksum; fetch/add verify with a key
(tamper/wrong key rejects), unsigned legacy packages still
work and are reported unsigned. Yanked versions are excluded
from new resolution; existing locks still fetch them.
`build|run|test|check` auto-fetch when dependencies exist;
`use <name>;` resolves `vendor/<name>/src/lib.prr` in both
compilers (stage0 asm + stage1). Library entry must be
`src/lib.prr` to publish. Binary reusable libraries (step51 Phase A, step52 Phase B):
`publish --prebuilt` (`prokash --age_toiri` /
`প্রকাশ --আগে_তৈরি`) also stores
`prebuilt/x86_64-linux-elf-abi1.prlib` (META/IFACE/SYMS/OBJ,
footer SHA-256) beside the source, so consumers whose
target/ABI/compiler match exactly link the binary object
without recompiling library source. Struct/enum/trait
definitions and generic/inline/const/macro templates travel
verbatim in IFACE (monomorphized consumer-side); concrete
`fn` and concrete impl-method bodies are the binary part,
behind internal-ABI `decl` wrappers (composite signatures
included). Fetch/build verifies checksum + ABI 1 + target +
name/version/source-checksum + compiler
(`--prebuilt=auto|never|always`, trilingual; mismatch falls
back to source with a reason note, `always` errors).
`pirbaba.lock` pins `prebuilt_target/abi/checksum`
(whole-file SHA-256)`/signature/compiler`; the artifact
HMAC-SHA256 signature is external metadata (sidecar file,
HTTP `prlib.*` meta, lock field; shared-secret only).
HTTP registry prebuilt publish/download and
add-to-existing-version are tested end to end. Own ET_REL
emitter + linker (`--obj`, `--link *.o`): publish and
consume need no `cc`. `inspect|dekho|দেখো <file.prlib>`
prints metadata + checksum + signature. Stage0 always uses
source; x86_64-linux-elf ABI1 only.
Honest limits: native TLS (step50) is TLS 1.3
(AES-128/256-GCM + ChaCha20-Poly1305, groups
x25519/secp256r1/secp384r1/x448, HelloRetryRequest, PSK
resumption, client certificates, OCSP stapling) + TLS 1.2
(six ECDHE AEAD suites, EMS required) over IPv4/IPv6 with
DNS A/AAAA; no early data, no revocation fetching, no
CT/policy/Ed25519 certs, private-key ops not constant-time;
plain HTTP no DNS beyond localhost/dotted IPv4, single bearer token + declared user
(no accounts/issuance/rotation, no client read ACLs), not
crates.io, HMAC shared-secret signing only, single version
per name (no multi-version graph), package files are
`.prr/.toml/.md/.txt/LICENSE` only, no build
scripts/features/workspaces. Fn cap raised 512 -> 1024 in
both compilers (stage1 source passed 512 fns).
Bench two full runs (median-of-21): 8-bench geomean stage0
0.870/0.885x, stage1 0.851/0.879x vs gcc -O2; per-bench
crossings above 1.00 remain (stdlib/threads, VM noise).
Compile fib single-binary 7.9-8.0ms vs gcc 84.6-84.8ms;
stage1 self single-binary 676-677ms (was 627-633ms step42;
registry code in stage1).
723 tests, stage2==stage3 asm+ELF byte-identical.
Verdict stays **NOT_READY** for 1.0 — next gaps: borrow/move
proof, target run-verification, owner ratification.

## Proof (step44)
Borrow checking gains structured CFG loan liveness (conditional
borrow and dead-before-loop accept; use-after-branch and loop
back-edge still reject), disjoint top-level field borrows
(`&p.x` + `&mut p.y`, `&mut` + `&mut`, field assignment), and a
runtime drop flag so a conditional move drops exactly once on
either path instead of leaking. `SOUNDNESS.md` states the safety
invariants, borrow/move/drop rules, unsafe boundary, and explicit
non-claims (not Polonius, not a machine-checked proof) as a
conformance contract; it ships in the release tarball. Found and
worked around a stage1 inline-expansion miscompile (small helpers
with early returns inside loops; regression case
`tests/cases/ident_len_inline.prr`, stage0 passes, stage1 list
excludes it until the inline bug itself is fixed).
Bench two full runs (median-of-21): geomean stage0 0.854x,
stage1 0.904/0.845x vs gcc -O2; per-bench crossings above 1.00
remain (stdlib/threads, VM noise). Compile fib single-binary
7.9-8.1ms vs gcc 85.3-86.3ms; stage1 self single-binary
726-733ms.
738 tests, stage2==stage3 asm+ELF byte-identical, conformance
passed. Verdict stays **NOT_READY** for 1.0 — next gaps: target
run-verification, owner ratification, remaining SOUNDNESS.md
non-claims.

## Inline bug (step45)
The step44 stage1 inline miscompile is fixed at the root: the
idir shadow scan computed identifier length by jumping to the
argument end, so a general inline argument mentioning a callee
param name (`lv_byte(g, i + n)`) was not detected and read the
unassigned inline param instead of the caller variable. Stage0's
scan was already correct. All step44 workarounds are removed
(no-inline padding comments; `lv_ident_len` direct checks), and
`tests/cases/ident_len_inline.prr` plus trilingual
`inline_shadow_{en,bn,banglish}` cases run under stage0, stage1,
and the single binary. Bench two full runs (median-of-21):
geomean stage0 0.867/0.866x, stage1 0.898/0.876x vs gcc -O2;
per-bench crossings above 1.00 remain (stdlib/threads, VM
noise). Compile fib single-binary 8.1-8.2ms vs gcc
84.8-86.4ms; stage1 self single-binary 749-759ms (helpers
inline again in the compiler itself).
749 tests, stage2==stage3 asm+ELF byte-identical.
Verdict stays **NOT_READY** for 1.0 — next gaps: target
run-verification, owner ratification, remaining SOUNDNESS.md
non-claims.

## Macros/attributes/cfg/pub/use-rename/const (step46 slice A)
Both compilers gain a checked textual preprocessor after module
splice (segment/file-origin preserving): declarative macros
(`macro`/`macro_rules!`, arm by arg count, `$param` substitution,
no hygiene), attributes `#[derive(Clone, PartialEq, Debug)]`
(real inherent impls, all three method spellings; non-generic
struct only), `#[cfg(...)]` item inclusion + `cfg!(...)`
expression (not/all/any, target_os/arch/family;
debug_assertions/test/feature always false; cfg cannot gate
use/mod), `pub` marker + `priv` file-private items, `use x as y`
namespace/item/bare renaming, and `const` items + `const fn`
compile-time scalar evaluation (i64/bool, overflow/div-zero/
non-const rejected trilingually). All keywords/diagnostics
1:1:1 EN/Banglish/Bangla; see LANGUAGE.md §8b for syntax and
honest limits. Main input cap raised 1MiB -> 3MiB (stage1 source
crossed 1MiB).
804 tests, stage2==stage3 asm+ELF byte-identical.
Verdict stays **NOT_READY** for 1.0 — next gaps: target
run-verification, owner ratification, remaining SOUNDNESS.md
non-claims.

## Panic unwind + miri interpreter (step46)
`panic(value)` / `panic!(value)` (panik/প্যানিক, i64 payload,
`panic()` = 0) prints a trilingual stderr message, then unwinds:
live `defer` + Drop cleanup runs LIFO across frames on the
current thread down to the nearest `catch_unwind(f)`
(panik_dhoro/প্যানিক_ধরো), which returns `Result<i64, i64>` —
`Ok(value)` or `Err(panic_value)`. Uncaught panic runs all
same-thread cleanup, then exits 101; panic during unwinding
with no inner catch aborts 101 skipping remaining cleanup.
Both compilers, identical semantics; programs naming neither
builtin pay no registration cost. Limits: arithmetic/bounds
traps and `trap()` stay abort-style 101 (not catchable), panic
is i64-typed not never, uncaught worker-thread panic exits the
process, panic across async suspension unsupported.
`pirbaba miri file.prr` (= `pirbaba মিরি file.prr`; Banglish
spelling also `miri`) is a Miri-like UB-check interpreter in the
single binary over a documented subset (fn/let/if/while/
arithmetic/calls/arrays/refs/raw-pointer subset, abstract
allocations): OOB index, div/mod by zero, signed overflow,
use-after-free/double-free/invalid free, dangling/null deref,
uninitialized read, interpreted panic — trilingual diagnostic,
exit 101; clean run exit 0 with main's return value; syntax/
unsupported/limit errors exit 1. Subset interpreter, not full
Miri: no struct/enum/match/closure/async/generic/std execution.
Merged with step46 slices A-D (macros/cfg, scalar/composite
types, const generics/GAT/HRTB/iterator, lifetimes/variance/
Send-Sync-Unpin/Pin/drop-check): panic keyword/builtin ids
renumbered after the slice-B types, `panic!` passes through the
macro preprocessor as the builtin (macro/const named
panic/catch_unwind rejected), LANGUAGE panic section is §8c
(§8b is macros). 969 tests, stage2==stage3 asm+ELF
byte-identical. Verdict stays **NOT_READY** for 1.0.

## FFI C interop (step47 slice D)
`extern "C"` imports and exports, trilingual 1:1:1
(`extern`/`bahir`/`বাহির`, `fn`/`kaj`/`কাজ`,
`pub`/`prokashyo`/`প্রকাশ্য`), both compilers:
```pirbaba
extern "C" {
  fn c_add(a: i64, b: i64) -> i64;
  fn c_strlen(s: *const u8) -> i64;
}
pub extern "C" fn pir_add(a: i64, b: i64) -> i64 { return a + b; }
fn main() -> i64 { unsafe { return c_add(20, 22); } }
```
Single-declaration form `extern "C" fn c_add(...) -> i64;` also
works; a body instead of `;` exports the function under its raw
C name (`.globl`, no mangling). Imported functions are unsafe to
call (outside an unsafe context is the usual trilingual unsafe
diagnostic). ABI is SysV AMD64 via a generated thunk per
import/export: integer/pointer/`bool`/narrow-int args in
rdi/rsi/rdx/rcx/r8/r9, `f64`/`f32` in xmm0.. (mixed int/float
signatures handled, AL=0), narrow ints and `bool` extended at
the boundary, `&str` crosses as ptr+len in two registers — in C
`struct pirbaba_str { const char *ptr; int64_t len; }` passed
and returned by value. Types allowed: `i64`, `bool`, `f64`,
`i8/i16/i32/u8/u16/u32/u64/usize/isize/char/f32`, `*const T`,
`*mut T`, `&T`/`&mut T` (scalar/struct), `&str`; at most 6
params and 6 argument words (`&str` counts 2). Names must be
ASCII C identifiers and not Pirbaba keywords.
Linking: stage0 asm output links with `ld`/`cc` directly
(`as out.s -o out.o && ld out.o c.o -o prog`). The single
binary has its own ET_REL emitter + linker (step52):
`--obj`/`.o` output and `--link *.o` need no `cc`. Only
`extern "C"` executable links, manifest `link`, and
non-`.o` `--link` inputs (archive/shared/cc flags) emit asm
to `<output>.pir.s` and invoke `cc`; non-FFI builds keep
the own-ELF path and need no cc.
`pirbaba build main.prr prog --link c.o --link libx.a --link
./liby.so --link -Wl,-rpath,.` (flags `--link`/`--linko`/
`--লিংক`, repeatable, passed to cc in order; manifest
`link = "c.o libx.a"` in `pirbaba.toml` also works).
`pirbaba build lib.prr lib.o` (or `--obj`/`--bostu`/`--বস্তু`)
emits a relocatable object with no `_start` for linking into a
C program. `pirbaba header|shironam|শিরোনাম file.prr [out.h]`
generates a C header (include guard, `struct pirbaba_str`,
declarations for imports and exports; `u8` maps to
`unsigned char`, `bool` to `_Bool`).
Limits: no bindgen (C header -> Pirbaba declarations are written
by hand), no struct/enum/Option/Result/dyn/fn/array/tuple/slice
by value (only `&str` ptr+len), no varargs declarations, no
other ABI than `"C"`, no generics/async exports, header scan is
one file (no module expansion), extern-C/archive/shared
FFI links need `cc` on the
machine, `check` does not link, target backends (ARM64/Wasm/
Windows/macOS subset) have no FFI, and a trap/panic inside an
exported function exits the process (101) instead of unwinding
into C. Tests: `tests/cases/ffi47_{en,bn,banglish}.prr` +
`tests/ffi47.c`/`tests/ffi47_main.c`/`tests/ffi47_export_en.prr`
in `tests/run.sh` (both compilers, Pirbaba->C and C main->
exported Pirbaba, exit 42; archive/shared/manifest/header/obj).

## Async deep cancel + selectN + drop-cancel (step48 slice D)
Supersedes the step47 shallow limits above: `cancel_task`/
`kaj_batil`/`কাজ_বাতিল` now propagates deep — to the spawned
child the cancelled task was awaiting, through nested async
futures and every arm of an awaited select, recursively (sleep
timers disarmed, waiters woken, `-1` sentinel unchanged).
`select3`/`bachai3`/`বাছাই৩` and `select4`/`bachai4`/`বাছাই৪`
join `select2`: 2/3/4 `Future<T>`/`Task<T>` arms of one `T`,
first Ready in poll order wins, every loser deep-cancelled.
Dropping a `Future<T>`/`Task<T>` let local cancels it deeply
(scope exit / return / break / continue / `?` / overwrite /
panic unwind, conditional-move flag exact); `forget(task)`
detaches. Both compilers, trilingual 1:1:1, LSP hover/completion
included. Note: `select3`/`bachai3`/`বাছাই৩`/`select4`/`bachai4`/
`বাছাই৪` are now reserved builtin names (the inline-shadow
Banglish test's user fn `bachai3` renamed `bachai_tin`).
Honest limits: deep cancel follows only the currently-awaited
child/select arms (a spawned task held in a local but not
awaited is reached by dropping that local, not by cancelling
its parent; a cancelled parent's locals do not drop),
temporaries/parameters/fields do not drop-cancel, select is
2/3/4-way only (no variadic, no timeout combinator), no
user-visible poll/waker API. Tests:
`tests/cases/async48_{en,bn,banglish}.prr` (exit 42, both
compilers + single binary) + `tests/reject/{select3_*,select4_arity,cancel_future}.prr`.
1076 tests, stage2==stage3 asm+ELF byte-identical.
