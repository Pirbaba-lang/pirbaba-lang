# Pirbaba guide (English)

Pirbaba (.prr): English = Bangla = Banglish **1:1:1** — every keyword,
type, builtin, diagnostic and CLI command has three spellings, freely
mixable. Fast as C, memory-safe as Rust, compile-time fast as Go
(measured: `BENCH.md`). Spec: `LANGUAGE.md`, stability: `STABILITY.md`.
Bangla guide: `bn.md` · Banglish guide: `banglish.md`.

## Install / build

```sh
# from source (stage0 assembly seed builds stage1 once)
as asm/pirbabac.s -o /tmp/p.o && ld /tmp/p.o -o /tmp/pirbabac
/tmp/pirbabac stage1/pirbabac1.prr /tmp/s1.s && as /tmp/s1.s -o /tmp/s1.o && ld /tmp/s1.o -o pirbaba
./pirbaba version
```

After that, `pirbaba` is a single binary with its own assembler/ELF
writer — no `as`/`ld` needed, and it compiles itself
(stage2 == stage3 byte-identical).

## Hello / first program

```pirbaba
fn main() -> i64 {
  return 42;
}
```

```sh
pirbaba main.prr app   # compile to ELF executable
./app; echo $?         # 42
pirbaba run main.prr   # compile + run (exit code propagates)
pirbaba check main.prr # type/borrow check only
pirbaba test main.prr  # pass on exit 0 or 42
pirbaba fmt --write main.prr
```

With a `pirbaba.toml` (`name`/`version`/`entry`/`output`),
`pirbaba build|run|test|check` need no file argument.

## The same program, three ways

```pirbaba
fn fib(n: i64) -> i64 { if n < 2 { return n; } return fib(n - 1) + fib(n - 2); }
fn main() -> i64 { if fib(10) == 55 { return 42; } return 1; }
```

```pirbaba
kaj fib(n: songkhya) -> songkhya { jodi n < 2 { ferot n; } ferot fib(n - 1) + fib(n - 2); }
kaj mul() -> songkhya { jodi fib(10) == 55 { ferot 42; } ferot 1; }
```

```pirbaba
কাজ ফিব(ন: সংখ্যা) -> সংখ্যা { যদি ন < ২ { ফেরত ন; } ফেরত ফিব(ন - ১) + ফিব(ন - ২); }
কাজ মূল() -> সংখ্যা { যদি ফিব(১০) == ৫৫ { ফেরত ৪২; } ফেরত ১; }
```

CLI commands too: `build|run|test|check|fmt|version|help` =
`banao|chalao|porikkha|jachai|sajao|shongskoron|sahajjo` =
`বানাও|চালাও|পরীক্ষা|যাচাই|সাজাও|সংস্করণ|সাহায্য`, messages in the
command's language. Targets: `pirbaba build --target arm64|wasm`
(subset; `--lokkho` / `--লক্ষ্য`).

## Language tour

- Types: `i64`/`songkhya`/`সংখ্যা`, `bool`/`bul`/`বুল`, `&str`,
  references `&T`/`&mut T`, arrays `[i64; N]` (bounds-checked),
  struct/enum/match, `Option<T>`/`Result<T,E>` with `?`, generics
  (monomorphized), traits + `impl` + methods, `&dyn Trait`.
- Safety (both compilers, trilingual diagnostics): type checking,
  `mut` enforcement, borrow checking (shared XOR mutable, last-use
  NLL release), move semantics, overflow/div-by-zero/bounds traps
  (exit 101), explicit `unsafe` for raw pointers/syscalls.
- `defer` (block-scope LIFO), lifetime elision for one reference
  parameter tied to the reference return.
- Closures capture locals by copy, shared borrow, `&mut` borrow or
  move (`move |...| -> T { ... }`): struct/enum/tuple/array/String/
  Vec and `&T`/`&mut T` captures are borrow-checked in both
  compilers; move closures may escape by return.
- Modules: `use std;` / `byabohar std;` / `ব্যবহার std;`, `mod name;`.
  Core std: Vec, String, Map, Box, io (print/println), file IO,
  threads/atomics/mutex/channel — every public name trilingual.

```pirbaba
use std;
fn main() -> i64 {
  println("hello / হ্যালো / hyalo");
  return 42;
}
```

## Editor / LSP

```sh
pirbaba lsp            # = pirbaba bhasha-server = pirbaba ভাষা-সার্ভার
```

stdio JSON-RPC language server: diagnostics (real compiler check,
trilingual EN/BN/Banglish message), hover (trilingual keyword/type
docs), completion (trilingual keyword/type table).
VSCode extension in `editors/vscode/` (syntax, snippets, LSP client).

Honest limits: completion is not scope-aware, hover covers
keywords/types, diagnostics show the first compiler error.
