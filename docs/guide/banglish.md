# Pirbaba guide (Banglish)

Pirbaba (.prr): English = Bangla = Banglish **1:1:1** — prottek
keyword, type, builtin, error message ar CLI command-er tinta banan,
ek file-e mishiyeo lekha jay. C-er moto fast, Rust-er moto
memory-safe, Go-er moto fast compile (mapa number: `BENCH.md`).
Spec: `LANGUAGE.md` · English: `en.md` · Bangla: `bn.md`.

## Banao / install

```sh
as asm/pirbabac.s -o /tmp/p.o && ld /tmp/p.o -o /tmp/pirbabac
/tmp/pirbabac stage1/pirbabac1.prr /tmp/s1.s && as /tmp/s1.s -o /tmp/s1.o && ld /tmp/s1.o -o pirbaba
./pirbaba shongskoron
```

Erpor `pirbaba` ektai binary, nijer assembler/ELF writer shoho —
`as`/`ld` lage na, nijei nijeke compile kore
(stage2 == stage3 byte-identical).

## Prothom program

```pirbaba
kaj mul() -> songkhya {
  ferot 42;
}
```

```sh
pirbaba main.prr app    # ELF executable banao
./app; echo $?          # 42
pirbaba chalao main.prr  # compile + chalao
pirbaba jachai main.prr  # shudhu type/dhar jachai
pirbaba porikkha main.prr # exit 0 ba 42 hole pass
pirbaba sajao --lekho main.prr
```

`pirbaba.toml` thakle (`name`/`version`/`entry`/`output`)
`pirbaba banao|chalao|porikkha|jachai`-te file-er nam lage na.

## Ek-i program, tinbhabe

```pirbaba
kaj fib(n: songkhya) -> songkhya { jodi n < 2 { ferot n; } ferot fib(n - 1) + fib(n - 2); }
kaj mul() -> songkhya { jodi fib(10) == 55 { ferot 42; } ferot 1; }
```

```pirbaba
fn fib(n: i64) -> i64 { if n < 2 { return n; } return fib(n - 1) + fib(n - 2); }
fn main() -> i64 { if fib(10) == 55 { return 42; } return 1; }
```

```pirbaba
কাজ ফিব(ন: সংখ্যা) -> সংখ্যা { যদি ন < ২ { ফেরত ন; } ফেরত ফিব(ন - ১) + ফিব(ন - ২); }
কাজ মূল() -> সংখ্যা { যদি ফিব(১০) == ৫৫ { ফেরত ৪২; } ফেরত ১; }
```

CLI command-o tin bhashay: `banao|chalao|porikkha|jachai|sajao|shongskoron|sahajjo`
= `build|run|test|check|fmt|version|help`
= `বানাও|চালাও|পরীক্ষা|যাচাই|সাজাও|সংস্করণ|সাহায্য`, message command-er bhashay.
Lokkho: `pirbaba banao --lokkho arm64|wasm` (subset).

## Bhasha bhromon

- Type: `songkhya`/`i64`/`সংখ্যা`, `bul`/`bool`/`বুল`, `&lekha`,
  reference `&T`/`&bodlano T`, array `[songkhya; N]` (bounds-checked),
  kathamo/talika/milao, `bikolpo<T>`/`folafol<T,E>` ar `?`, generic,
  gun + bastobayon + poddhoti, `&choloman gun`.
- Safety (dui compiler-ei, trilingual error): type check, bodlano
  enforcement, dhar check (shared XOR mutable, last-use NLL release),
  move semantics, overflow/div0/bounds trap (exit 101), kancha
  pointer/syscall-er jonno sposhto `onirapod`.
- `sheshe_koro` (block-sheshe LIFO), ek reference parameter-er
  lifetime elision.
- Bondhoni local man dhore copy, shared dhar, `&bodlano` dhar othoba
  sorano (`sorano |...| -> T { ... }`) diye: kathamo/talika/tuple/
  array/string/vektor ebong `&T`/`&bodlano T` dhora dui compiler-ei
  dhar-check kora; sorano bondhoni ferot diye berote pare.
- Module: `byabohar std;` / `use std;` / `ব্যবহার std;`.
  Core std: vektor, string, map, box, chhapao, file,
  suta/paromanu/tala/channel — prottek nam trilingual.

```pirbaba
byabohar std;
kaj mul() -> songkhya {
  chhapao_line("hyalo / hello / হ্যালো");
  ferot 42;
}
```

## Editor / LSP

```sh
pirbaba bhasha-server  # = pirbaba lsp = pirbaba ভাষা-সার্ভার
```

stdio JSON-RPC language server: diagnostics (ashol compiler check,
EN/BN/Banglish message), hover (trilingual keyword/type docs),
completion (trilingual keyword/type table).
VSCode extension `editors/vscode/`-te.

Sotyi limit: completion scope-aware na, hover keyword/type-e,
diagnostics-e compiler-er prothom bhultai dekhay.
