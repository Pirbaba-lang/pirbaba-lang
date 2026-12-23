#![forbid(unsafe_code)]
//! pirbaba CLI (Rust product compiler). The full assembly CLI
//! surface in English, Banglish and Bangla; spellings and
//! messages copied from compiler/main.prr, cli.prr,
//! tooling.prr, miri.prr and completions.prr. Commands are
//! build, run, test, check, fmt, lint, doc, header, miri and
//! completions. Registry commands, lsp and the target flags
//! dispatch through `pirbaba::cli_hooks`, wired to the
//! registry/lsp/targets cores (honest diagnostics remain for
//! the pieces named in `cli_hooks.rs`). Also obj, borrow-cert and
//! prebuilt flags, the section-aware pirbaba.toml manifest,
//! the bare file form, plus Rust-only run-ir, ast, ir, ssa,
//! compare, cert-verify, fuzz and parse-fuzz.

use pirbaba::cli_hooks::{
    dispatch_lsp, dispatch_registry, dispatch_registry_auto, dispatch_target, Lang as HookLang,
    PrebuiltPolicy, RegistryCommand, RegistryRequest, TargetKind, TargetRequest,
};
use pirbaba::manifest::Manifest;
use std::io::Read;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::time::{Duration, Instant};

fn main() {
    let args: Vec<String> = std::env::args().collect();
    let code = real_main(&args);
    std::process::exit(code);
}

/// Honest development version of the Rust product compiler.
/// Deliberately NOT the legacy 0.13.1 number: parity with the
/// retired assembly compiler is not yet claimed. This line and
/// the trailing `rust-only:` line are the only differences
/// between the help texts below and the assembly compiler's.
const VERSION_LINE: &str = "pirbaba 0.1.0-dev (rust)";

const RUST_ONLY_EN: &str =
    "rust-only: run-ir|ast|ir|ssa|compare|cert-verify|fuzz|parse-fuzz (not in assembly compiler)\n";
const RUST_ONLY_BL: &str =
    "rust-shudhu: run-ir|ast|ir|ssa|compare|cert-verify|fuzz|parse-fuzz (assembly compiler e nai)\n";
const RUST_ONLY_BN: &str =
    "rust-শুধু: run-ir|ast|ir|ssa|compare|cert-verify|fuzz|parse-fuzz (অ্যাসেম্বলি কম্পাইলারে নেই)\n";

/// Assembly help, English. `full` is the no-argument variant
/// (with `version | -V | --version` and `help | -h | --help`
/// lines); the `help`/`-h`/`--help` variant omits them, exactly
/// as compiler/main.prr prints it.
fn print_help_en(full: bool) {
    print!(
        "{VERSION_LINE}\n\
         usage: pirbaba <input.prr> [output]\n\
         \x20      pirbaba build|run|test|check [file.prr] [-- args]\n\
         \x20      pirbaba fmt [--check|--write] file.prr\n\
         \x20      pirbaba build [--debug] [--no-cache] [file.prr] [output]\n\
         \x20      pirbaba lint [--deny-warnings] file.prr\n\
         \x20      pirbaba doc file.prr [output] [--format html|markdown]\n\
         \x20      pirbaba header file.prr [output.h] (FFI C header; build [--link <obj>] [--obj])\n\
         \x20      pirbaba miri file.prr (UB-check interpreter, subset)\n\
         \x20      pirbaba add <name>[@<req>] | fetch | publish [--prebuilt] | update | yank|unyank | inspect <file.prlib> | extract <file.prlib> [out] | keygen | build --prebuilt=auto|always|never <name>@<version> | search <query> | info <name> | owners <name> [--add-owner <user>] [--remove-owner <user>] [--registry <path|http(s)://host[:port][/prefix]>] [--sign-key <key>] [--sign-seed <hex>] [--verify-pubkey <hex>] [--token <token>] [--user <user>]\n"
    );
    if full {
        print!(
            "\x20      pirbaba version | -V | --version\n\
             \x20      pirbaba help | -h | --help\n"
        );
    } else {
        println!("       pirbaba version");
    }
    print!(
        "\x20      pirbaba lsp\n\
         \x20      pirbaba completions bash|zsh|fish | completions install [bash|zsh|fish|all] (Tab completion)\n\
         commands also: banao|chalao|porikkha|jachai|sajao|poramorsho|noti|shironam|shongskoron|sahajjo|puron (Banglish)\n\
         \x20              বানাও|চালাও|পরীক্ষা|যাচাই|সাজাও|পরামর্শ|নথি|শিরোনাম|সংস্করণ|সাহায্য|পূরণ (Bangla)\n\
         manifest: pirbaba.toml with name/version/entry/output/link\n\
         targets: pirbaba build --target arm64|wasm|windows|macos [file] [output]; --target-lib builds a reusable library (exports every fn)\n\
         {RUST_ONLY_EN}"
    );
}

fn print_help(lang: Lang) {
    match lang {
        Lang::En => print_help_en(false),
        Lang::Banglish => print!(
            "{VERSION_LINE}\n\
             byabohar: pirbaba <input.prr> [output]\n\
             \x20      pirbaba banao|chalao|porikkha|jachai [file.prr] [-- args]\n\
             \x20      pirbaba sajao [--jachai|--lekho] file.prr\n\
             \x20      pirbaba banao [--dibag] [--cache-chhara] [file.prr] [output]\n\
             \x20      pirbaba poramorsho [--sotorko-nishedh] file.prr\n\
             \x20      pirbaba noti file.prr [output] [--akriti html|markdown]\n\
             \x20      pirbaba miri file.prr (UB-jachai interpreter, subset)\n\
             \x20      pirbaba jog <naam>[@<req>] | ano | prokash [--age_toiri] | halnagad | batil|batil_tolo | dekho <file.prlib> | ber_koro <file.prlib> [out] | chabi_banao | banao --age_toiri=nije|shobshomoy|kokhono_na <naam>@<version> | khojo <query> | tottho <naam> | malik <naam> [--malik_jog <byaboharkari>] [--malik_bad <byaboharkari>] [--bhandar <path|http(s)://host[:port][/prefix]>] [--shakkhor_chabi <chabi>] [--shakkhor_bij <hex>] [--jachai_chabi <hex>] [--gopon_chinho <token>] [--byaboharkari <naam>]\n\
             \x20      pirbaba shongskoron\n\
             \x20      pirbaba puron bash|zsh|fish | puron bosao [bash|zsh|fish|sob] (Tab puron)\n\
             command aro: build|run|test|check|fmt|lint|doc|version|help (English)\n\
             \x20            বানাও|চালাও|পরীক্ষা|যাচাই|সাজাও|পরামর্শ|নথি|শিরোনাম|সংস্করণ|সাহায্য (Bangla)\n\
             manifest: pirbaba.toml e name/version/entry/output/link\n\
             lokkho: pirbaba banao --lokkho arm64|wasm|windows|macos [file] [output]; --lokkho-lib reusable library banay (shob fn export)\n\
             {RUST_ONLY_BL}"
        ),
        Lang::Bn => print!(
            "{VERSION_LINE}\n\
             ব্যবহার: pirbaba <input.prr> [output]\n\
             \x20      pirbaba বানাও|চালাও|পরীক্ষা|যাচাই [file.prr] [-- args]\n\
             \x20      pirbaba সাজাও [--যাচাই|--লেখো] file.prr\n\
             \x20      pirbaba বানাও [--ডিবাগ] [--ক্যাশ-ছাড়া] [file.prr] [output]\n\
             \x20      pirbaba পরামর্শ [--সতর্কতা-নিষেধ] file.prr\n\
             \x20      pirbaba নথি file.prr [output] [--আকৃতি html|markdown]\n\
             \x20      pirbaba মিরি file.prr (UB-যাচাই interpreter, subset)\n\
             \x20      pirbaba যোগ <নাম>[@<req>] | আনো | প্রকাশ [--আগে_তৈরি] | হালনাগাদ | বাতিল|বাতিল_তোলো | দেখো <file.prlib> | বের_করো <file.prlib> [out] | চাবি_বানাও | বানাও --আগে_তৈরি=নিজে|সবসময়|কখনো_না <নাম>@<সংস্করণ> | খোঁজো <কোয়েরি> | তথ্য <নাম> | মালিক <নাম> [--মালিক_যোগ <ব্যবহারকারী>] [--মালিক_বাদ <ব্যবহারকারী>] [--ভাণ্ডার <পাথ|http(s)://host[:port][/prefix]>] [--স্বাক্ষর_চাবি <চাবি>] [--স্বাক্ষর_বীজ <hex>] [--যাচাই_চাবি <hex>] [--টোকেন <টোকেন>] [--ব্যবহারকারী <নাম>]\n\
             \x20      pirbaba সংস্করণ\n\
             \x20      pirbaba পূরণ bash|zsh|fish | পূরণ বসাও [bash|zsh|fish|সব] (Tab পূরণ)\n\
             কমান্ড আরও: build|run|test|check|fmt|lint|doc|version|help (English)\n\
             \x20            banao|chalao|porikkha|jachai|sajao|poramorsho|noti|shironam|shongskoron|sahajjo (Banglish)\n\
             manifest: pirbaba.toml-এ name/version/entry/output/link\n\
             লক্ষ্য: pirbaba বানাও --লক্ষ্য arm64|wasm|windows|macos [file] [output]; --লক্ষ্য-লিব reusable library বানায় (সব fn export)\n\
             {RUST_ONLY_BN}"
        ),
    }
}
fn real_main(args: &[String]) -> i32 {
    // No arguments: full English help, exit 0 (assembly).
    if args.len() < 2 {
        print_help_en(true);
        return 0;
    }
    // Version wins over everything, including a following -h
    // (assembly checks it first).
    if matches!(
        args[1].as_str(),
        "version" | "shongskoron" | "সংস্করণ" | "--version" | "-V"
    ) {
        println!("{VERSION_LINE}");
        return 0;
    }
    // `-h`/`--help` as first or second argument: English help
    // (assembly `want_help`, checked before every command, so
    // `pirbaba build -h` and `pirbaba sahajjo -h` both print
    // the English text).
    if matches!(args[1].as_str(), "-h" | "--help")
        || args.get(2).is_some_and(|a| a == "-h" || a == "--help")
    {
        print_help_en(false);
        return 0;
    }
    match args[1].as_str() {
        "help" => {
            print_help(Lang::En);
            return 0;
        }
        "sahajjo" => {
            print_help(Lang::Banglish);
            return 0;
        }
        "সাহায্য" => {
            print_help(Lang::Bn);
            return 0;
        }
        "build" => return build_cmd(&args[2..], Lang::En, true),
        "banao" => return build_cmd(&args[2..], Lang::Banglish, true),
        "বানাও" => return build_cmd(&args[2..], Lang::Bn, true),
        "run" => return run_cmd(&args[2..], Lang::En, false),
        "chalao" => return run_cmd(&args[2..], Lang::Banglish, false),
        "চালাও" => return run_cmd(&args[2..], Lang::Bn, false),
        "test" => return run_cmd(&args[2..], Lang::En, true),
        "porikkha" => return run_cmd(&args[2..], Lang::Banglish, true),
        "পরীক্ষা" => return run_cmd(&args[2..], Lang::Bn, true),
        "check" => return check_cmd(&args[2..], Lang::En),
        "jachai" => return check_cmd(&args[2..], Lang::Banglish),
        "যাচাই" => return check_cmd(&args[2..], Lang::Bn),
        "fmt" => return fmt_cmd(&args[2..], Lang::En),
        "sajao" => return fmt_cmd(&args[2..], Lang::Banglish),
        "সাজাও" => return fmt_cmd(&args[2..], Lang::Bn),
        "lint" => return lint_cmd(&args[2..], Lang::En),
        "poramorsho" => return lint_cmd(&args[2..], Lang::Banglish),
        "পরামর্শ" => return lint_cmd(&args[2..], Lang::Bn),
        "doc" => return doc_cmd(&args[2..], Lang::En),
        "noti" => return doc_cmd(&args[2..], Lang::Banglish),
        "নথি" => return doc_cmd(&args[2..], Lang::Bn),
        "header" => return header_cmd(&args[2..], Lang::En),
        "shironam" => return header_cmd(&args[2..], Lang::Banglish),
        "শিরোনাম" => return header_cmd(&args[2..], Lang::Bn),
        // `miri` is spelled the same in English and Banglish;
        // the assembly dispatch always uses English messages
        // for it and Bangla for মিরি (its Banglish message set
        // is unreachable there too).
        "miri" => return miri_cmd(&args[2..], Lang::En),
        "মিরি" => return miri_cmd(&args[2..], Lang::Bn),
        "completions" => return completions_cmd(&args[2..], Lang::En),
        "puron" => return completions_cmd(&args[2..], Lang::Banglish),
        "পূরণ" => return completions_cmd(&args[2..], Lang::Bn),
        "lsp" | "language-server" => return lsp_cmd(&args[2..], Lang::En),
        "bhasha-server" => return lsp_cmd(&args[2..], Lang::Banglish),
        "ভাষা-সার্ভার" => return lsp_cmd(&args[2..], Lang::Bn),
        "fuzz" => return fuzz_cmd(&args[2..]),
        "parse-fuzz" => return parse_fuzz_cmd(&args[2..]),
        _ => {}
    }
    if let Some((cmd, lang)) = registry_command(&args[1]) {
        return registry_cmd(cmd, &args[2..], lang);
    }
    // Borrow-cert flag first: `pirbaba --borrow-cert
    // [build|run|test|check ...] file.prr [output]` (assembly
    // `bc_is_flag(arg(1))` + `bc_cmd_code(arg(2))`).
    if is_borrow_cert_flag(&args[1]) {
        let lang = flag_lang(&args[1]);
        if args.len() >= 3 {
            // Drop the command word, keep the flag for the
            // subcommand parser: [--borrow-cert, <rest>...].
            let mut rest: Vec<String> = vec![args[1].clone()];
            rest.extend_from_slice(&args[3..]);
            match args[2].as_str() {
                "build" => return build_cmd(&rest, Lang::En, true),
                "banao" => return build_cmd(&rest, Lang::Banglish, true),
                "বানাও" => return build_cmd(&rest, Lang::Bn, true),
                "run" => return run_cmd(&rest, Lang::En, false),
                "chalao" => return run_cmd(&rest, Lang::Banglish, false),
                "চালাও" => return run_cmd(&rest, Lang::Bn, false),
                "test" => return run_cmd(&rest, Lang::En, true),
                "porikkha" => return run_cmd(&rest, Lang::Banglish, true),
                "পরীক্ষা" => return run_cmd(&rest, Lang::Bn, true),
                "check" => return check_cmd(&rest, Lang::En),
                "jachai" => return check_cmd(&rest, Lang::Banglish),
                "যাচাই" => return check_cmd(&rest, Lang::Bn),
                _ => {}
            }
        }
        return build_cmd(&args[1..], lang, false);
    }
    // Rust-only commands need a target argument.
    if matches!(
        args[1].as_str(),
        "run-ir" | "ast" | "ir" | "ssa" | "compare" | "cert-verify"
    ) && args.len() < 3
    {
        eprintln!(
            "usage: pirbaba <run-ir|ast|ir|ssa|compare|cert-verify> \
             <file-or-dir> [--pirbaba <path>]\n       pirbaba help"
        );
        return 2;
    }
    if !matches!(
        args[1].as_str(),
        "run-ir" | "ast" | "ir" | "ssa" | "compare" | "cert-verify"
    ) {
        // Bare form (assembly): anything that is not a command
        // is an input path — `pirbaba <input.prr> [output]`,
        // flags may come first (`--target wasm in.prr`,
        // `--obj in.prr out.o`, `--debug in.prr`). No manifest
        // defaults in bare mode.
        let lang = if args[1].starts_with("--") {
            flag_lang(&args[1])
        } else {
            Lang::En
        };
        return build_cmd(&args[1..], lang, false);
    }
    let cmd = args[1].as_str();
    let target = &args[2];
    match cmd {
        "run-ir" | "ast" | "ir" | "ssa" => match pirbaba::check_file(Path::new(target)) {
            Ok(prog) => {
                if cmd == "ast" {
                    print!("{}", pirbaba::ast::pretty(&prog));
                    0
                } else if cmd == "ssa" {
                    match pirbaba::ir::lower(&prog) {
                        Ok(module) => match pirbaba::ssa::pretty_ssa(&module) {
                            Ok(text) => {
                                print!("{text}");
                                0
                            }
                            Err(diags) => {
                                for d in &diags {
                                    eprintln!("{target}: {d}");
                                }
                                1
                            }
                        },
                        Err(diags) => {
                            for d in &diags {
                                eprintln!("{target}: {d}");
                            }
                            1
                        }
                    }
                } else if cmd == "ir" || cmd == "run-ir" {
                    match pirbaba::ir::lower(&prog) {
                        Ok(module) => {
                            if cmd == "ir" {
                                print!("{}", pirbaba::ir::pretty(&module));
                                0
                            } else {
                                let result = pirbaba::ir::run_module(&module);
                                print!("{}", result.stdout);
                                if let Some(trap) = result.trap {
                                    eprintln!("trap: {trap}");
                                }
                                result.exit_code as i32
                            }
                        }
                        Err(diags) => {
                            for d in &diags {
                                eprintln!("{target}: {d}");
                            }
                            1
                        }
                    }
                } else {
                    let result = pirbaba::interp::run(&prog);
                    print!("{}", result.stdout);
                    if let Some(trap) = result.trap {
                        eprintln!("trap: {trap}");
                    }
                    result.exit_code as i32
                }
            }
            Err(diags) => {
                for d in &diags {
                    eprintln!("{target}: {d}");
                }
                1
            }
        },
        "cert-verify" => {
            // Exit codes mirror the product checker
            // (tools/borrow_cert_check.prr): 42 = valid,
            // 1 = invalid (reasons on stderr), 2 = usage/IO error.
            if args.len() != 3 {
                eprintln!("usage: pirbaba cert-verify <file.borrow-cert>");
                return 2;
            }
            let bytes = match std::fs::read(target) {
                Ok(b) => b,
                Err(e) => {
                    eprintln!("cannot read {target}: {e}");
                    return 2;
                }
            };
            let text = match String::from_utf8(bytes) {
                Ok(s) => s,
                Err(_) => {
                    eprintln!("invalid: certificate is not valid UTF-8 text");
                    return 1;
                }
            };
            let report = pirbaba::cert::verify_cert(&text);
            println!("certificate lines: {}", report.lines);
            if let Some(compiler) = &report.compiler {
                println!("compiler: {compiler}");
            }
            for (cat, n) in &report.categories {
                println!("  {cat}: {n}");
            }
            println!("digest ok: {}", report.digest_ok);
            if report.is_valid() {
                println!(
                    "valid borrow cert: loans {} invalidations {} joins {}",
                    report.loans, report.invalidations, report.joins
                );
                42
            } else {
                for p in &report.problems {
                    eprintln!("invalid: {p}");
                }
                1
            }
        }
        "compare" => {
            let mut pirbaba: Option<String> = None;
            let mut i = 3;
            while i < args.len() {
                if args[i] == "--pirbaba" && i + 1 < args.len() {
                    pirbaba = Some(args[i + 1].clone());
                    i += 2;
                } else {
                    i += 1;
                }
            }
            let pirbaba = match pirbaba {
                Some(p) => p,
                None => {
                    eprintln!("compare needs --pirbaba <path to released pirbaba binary>");
                    return 2;
                }
            };
            compare(Path::new(target), &pirbaba)
        }
        other => {
            eprintln!("unknown command `{other}`");
            2
        }
    }
}

/// Assemble + link SSA-backend output with GNU `as`/`ld`.
/// They only encode/link; all optimization is ours (ssa.rs).
fn assemble_and_link(
    input: &str,
    out_path: &Path,
    asm: &str,
    emit_asm: Option<&str>,
    object_only: bool,
) -> i32 {
    let parent = out_path
        .parent()
        .filter(|p| !p.as_os_str().is_empty())
        .map(|p| p.to_path_buf())
        .unwrap_or_else(|| PathBuf::from("."));
    let nanos = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_nanos())
        .unwrap_or(0);
    let stem = format!(".pirbaba-ssa-{}-{}", std::process::id(), nanos);
    let asm_path = match emit_asm {
        Some(p) => PathBuf::from(p),
        None => parent.join(format!("{stem}.s")),
    };
    // --obj: the assembler output IS the deliverable.
    let obj_path = if object_only {
        out_path.to_path_buf()
    } else {
        parent.join(format!("{stem}.o"))
    };
    let cleanup = |keep_asm: bool| {
        if !keep_asm {
            let _ = std::fs::remove_file(&asm_path);
        }
        if !object_only {
            let _ = std::fs::remove_file(&obj_path);
        }
    };
    if let Err(e) = std::fs::write(&asm_path, asm) {
        eprintln!("build: cannot write assembly {}: {e}", asm_path.display());
        return 1;
    }
    let mut steps: Vec<(&str, Vec<String>)> = vec![(
        "as",
        vec![
            "-o".to_string(),
            obj_path.display().to_string(),
            asm_path.display().to_string(),
        ],
    )];
    if !object_only {
        steps.push((
            "ld",
            vec![
                "-o".to_string(),
                out_path.display().to_string(),
                obj_path.display().to_string(),
            ],
        ));
    }
    for (tool, args) in &steps {
        match Command::new(tool).args(args).output() {
            Ok(output) if output.status.success() => {}
            Ok(output) => {
                let stderr = String::from_utf8_lossy(&output.stderr);
                if !stderr.trim().is_empty() {
                    eprint!("{stderr}");
                }
                cleanup(emit_asm.is_some());
                eprintln!(
                    "build: `{tool}` failed ({}) assembling SSA output for {input}",
                    output.status
                );
                return 1;
            }
            Err(e) => {
                cleanup(emit_asm.is_some());
                eprintln!(
                    "build: cannot run `{tool}` ({e}); GNU as/ld on PATH                      are required for the SSA backend"
                );
                return 1;
            }
        }
    }
    cleanup(emit_asm.is_some());
    #[cfg(unix)]
    if !object_only {
        use std::os::unix::fs::PermissionsExt;
        if let Err(e) = std::fs::set_permissions(out_path, std::fs::Permissions::from_mode(0o755)) {
            eprintln!("build: cannot mark {} executable: {e}", out_path.display());
            return 1;
        }
    }
    0
}

/// CLI language chosen by command spelling (legacy `cli_lang`):
/// 0 English, 1 Banglish, 2 Bangla.
#[derive(Clone, Copy, PartialEq)]
enum Lang {
    En,
    Banglish,
    Bn,
}

impl Lang {
    fn hook(self) -> HookLang {
        match self {
            Lang::En => HookLang::En,
            Lang::Banglish => HookLang::Banglish,
            Lang::Bn => HookLang::Bn,
        }
    }
}

fn msg<'a>(lang: Lang, en: &'a str, banglish: &'a str, bn: &'a str) -> &'a str {
    match lang {
        Lang::En => en,
        Lang::Banglish => banglish,
        Lang::Bn => bn,
    }
}

/// Language implied by a flag spelling (`tool_flag_lang`):
/// Banglish/Bangla spellings select their language, everything
/// else English.
fn flag_lang(flag: &str) -> Lang {
    match flag {
        "--dibag" | "--cache-chhara" | "--dhar-shakkhor" | "--lokkho" | "--lokkho-lib"
        | "--bostu" | "--linko" => Lang::Banglish,
        "--ডিবাগ" | "--ক্যাশ-ছাড়া" | "--ধার-স্বাক্ষর" | "--লক্ষ্য" | "--লক্ষ্য-লিব" | "--বস্তু" | "--লিংক" => {
            Lang::Bn
        }
        _ => Lang::En,
    }
}

fn is_borrow_cert_flag(a: &str) -> bool {
    matches!(a, "--borrow-cert" | "--dhar-shakkhor" | "--ধার-স্বাক্ষর")
}

/// Honest diagnostic for surface whose implementation is
/// another seat's module (see `pirbaba::cli_hooks`): validated
/// exactly like the assembly CLI, then refused in the command
/// language with the hook point named. Exit 1, like assembly
/// usage/unsupported errors. Never a silent success.
fn not_yet(lang: Lang, what_en: &str, what_bl: &str, what_bn: &str, hook: &str) -> i32 {
    eprintln!(
        "{}",
        msg(
            lang,
            &format!(
                "error: {what_en} is not implemented in the Rust compiler yet \
                 (the assembly compiler has it); hook: {hook}"
            ),
            &format!(
                "bhul: {what_bl} Rust compiler e ekhono nai \
                 (assembly compiler e ache); hook: {hook}"
            ),
            &format!(
                "ভুল: {what_bn} Rust কম্পাইলারে এখনো নেই \
                 (অ্যাসেম্বলি কম্পাইলারে আছে); hook: {hook}"
            ),
        )
    );
    1
}

#[derive(Default)]
struct BuildOpts {
    backend: String,
    emit_c: Option<String>,
    emit_asm: Option<String>,
    debug: bool,
    links: Vec<String>,
    /// `--obj`/`--bostu`/`--বস্তু`: emit a relocatable object.
    obj: bool,
    /// `--borrow-cert` spellings, with the flag's language.
    borrow_cert: Option<Lang>,
    /// `--target`/`--target-lib` (+ spellings): kind, lib, lang.
    target: Option<(TargetKind, bool, Lang)>,
    /// `--prebuilt=auto|never|always` (+ spellings).
    prebuilt_policy: Option<PrebuiltPolicy>,
    /// Bare `--prebuilt` (publish form; on build it is the
    /// prebuilt-consumer marker, see build_cmd).
    prebuilt: bool,
    /// `--sign-seed`/`--verify-pubkey` values (prebuilt
    /// signing; accepted and validated for presence like
    /// assembly `reg_auto`, never printed).
    sign_seed: Option<String>,
    verify_pubkey: Option<String>,
}

impl BuildOpts {
    fn new() -> Self {
        BuildOpts {
            backend: "auto".to_string(),
            ..BuildOpts::default()
        }
    }
}

/// Flags shared by build/run/test/check in the legacy CLI.
/// Returns Ok(true) when consumed (index advanced), Ok(false)
/// when not a shared flag, Err(exit code) on a diagnosed flag.
/// Validation messages/exit codes mirror the assembly CLI.
fn shared_flag(
    args: &[String],
    i: &mut usize,
    opts: &mut BuildOpts,
    lang: Lang,
) -> Result<bool, i32> {
    let a = args[*i].as_str();
    match a {
        "--debug" | "--dibag" | "--ডিবাগ" => {
            opts.debug = true;
            *i += 1;
            Ok(true)
        }
        // The Rust compiler has no build cache; accepting the
        // flag is exact, not a stub.
        "--no-cache" | "--cache-chhara" | "--ক্যাশ-ছাড়া" => {
            *i += 1;
            Ok(true)
        }
        "--link" | "--linko" | "--লিংক" => {
            if *i + 1 >= args.len() {
                eprintln!("build: {a} needs a value");
                return Err(2);
            }
            opts.links.push(args[*i + 1].clone());
            *i += 2;
            Ok(true)
        }
        "--obj" | "--bostu" | "--বস্তু" => {
            opts.obj = true;
            *i += 1;
            Ok(true)
        }
        "--borrow-cert" | "--dhar-shakkhor" | "--ধার-স্বাক্ষর" => {
            opts.borrow_cert = Some(flag_lang(a));
            *i += 1;
            Ok(true)
        }
        "--target" | "--lokkho" | "--লক্ষ্য" | "--target-lib" | "--lokkho-lib" | "--লক্ষ্য-লিব" =>
        {
            let lib = matches!(a, "--target-lib" | "--lokkho-lib" | "--লক্ষ্য-লিব");
            let tlang = flag_lang(a);
            if *i + 1 >= args.len() {
                eprintln!(
                    "{}",
                    msg(
                        tlang,
                        "error: --target needs arm64, wasm, windows or macos",
                        "bhul: --lokkho te arm64, wasm, windows ba macos lagbe",
                        "ভুল: --লক্ষ্য-তে arm64, wasm, windows বা macos লাগবে",
                    )
                );
                return Err(1);
            }
            match TargetKind::parse(&args[*i + 1]) {
                Some(kind) => {
                    opts.target = Some((kind, lib, tlang));
                    *i += 2;
                    Ok(true)
                }
                None => {
                    eprintln!(
                        "{}",
                        msg(
                            tlang,
                            "error: unknown target (arm64|wasm|windows|macos)",
                            "bhul: ojana lokkho (arm64|wasm|windows|macos)",
                            "ভুল: অজানা লক্ষ্য (arm64|wasm|windows|macos)",
                        )
                    );
                    Err(1)
                }
            }
        }
        "--prebuilt" | "--age_toiri" | "--আগে_তৈরি" => {
            opts.prebuilt = true;
            *i += 1;
            Ok(true)
        }
        "--sign-seed" | "--shakkhor_bij" | "--স্বাক্ষর_বীজ" => {
            if *i + 1 >= args.len() {
                eprintln!(
                    "{}",
                    msg(
                        lang,
                        "error: --sign-seed needs a hex seed",
                        "bhul: --shakkhor_bij-te bij lagbe",
                        "ভুল: --স্বাক্ষর_বীজ-তে বীজ লাগবে",
                    )
                );
                return Err(1);
            }
            opts.sign_seed = Some(args[*i + 1].clone());
            *i += 2;
            Ok(true)
        }
        "--verify-pubkey" | "--jachai_chabi" | "--যাচাই_চাবি" => {
            if *i + 1 >= args.len() {
                eprintln!(
                    "{}",
                    msg(
                        lang,
                        "error: --verify-pubkey needs a hex pubkey",
                        "bhul: --jachai_chabi-te chabi lagbe",
                        "ভুল: --যাচাই_চাবি-তে চাবি লাগবে",
                    )
                );
                return Err(1);
            }
            opts.verify_pubkey = Some(args[*i + 1].clone());
            *i += 2;
            Ok(true)
        }
        _ => {
            if let Some(policy) = PrebuiltPolicy::parse(a) {
                opts.prebuilt_policy = Some(policy);
                *i += 1;
                return Ok(true);
            }
            Ok(false)
        }
    }
}

/// `--borrow-cert` is parsed everywhere the assembly CLI
/// accepts it, but fact extraction lives in the borrow
/// checker (another seat): writing an empty certificate would
/// falsely claim zero loans, so refuse honestly before any
/// output is produced. Returns Some(exit) when refused.
fn borrow_cert_gate(opts: &BuildOpts) -> Option<i32> {
    opts.borrow_cert.map(|lang| {
        not_yet(
            lang,
            "--borrow-cert fact extraction",
            "--dhar-shakkhor fact ber kora",
            "--ধার-স্বাক্ষর fact বের করা",
            "borrow checker cert emitter (compiler/borrow.prr bc_write)",
        )
    })
}

/// Dependency/prebuilt gate shared by build/run/test/check
/// (assembly `reg_auto`): with no `[dependencies]` and no
/// prebuilt-consumer spec this is exact and silent; otherwise
/// the registry hook resolves/verifies/vendors first. A
/// successful dependency ensure (exit 0, no consumer spec)
/// proceeds to compile the vendored source; a failure, or a
/// prebuilt-consumer build (which the hook owns end to end),
/// returns its exit code. `--prebuilt=never` with a plain
/// file input is exact (never = do not use prebuilt objects).
fn registry_auto_gate(
    lang: Lang,
    manifest: &Manifest,
    opts: &BuildOpts,
    consumer: Option<&str>,
) -> Option<i32> {
    if consumer.is_none() && manifest.dependencies.is_empty() {
        return None;
    }
    if let Some(code) = dispatch_registry_auto(
        lang.hook(),
        manifest,
        opts.prebuilt_policy,
        consumer,
        opts.sign_seed.as_deref(),
        opts.verify_pubkey.as_deref(),
    ) {
        if code == 0 && consumer.is_none() {
            return None;
        }
        return Some(code);
    }
    let names: Vec<&str> = manifest
        .dependencies
        .iter()
        .map(|d| d.name.as_str())
        .collect();
    Some(not_yet(
        lang,
        &format!(
            "registry dependency resolution{}",
            if names.is_empty() {
                String::new()
            } else {
                format!(" for [dependencies] {}", names.join(", "))
            }
        ),
        "registry dependency resolution",
        "registry dependency resolution",
        "pirbaba::cli_hooks::dispatch_registry_auto",
    ))
}
/// Compile `input` to `out_path`. Returns 0 or a diagnostic exit.
/// Output kind follows the assembly CLI: `--obj` or a `.o`
/// output emits a relocatable object (SSA `as` output, or
/// `cc -c` on the C path — it carries `main`/`_start`, not the
/// assembly compiler's `fn_*` exports); a `.s` output writes
/// SSA assembly text. A `.s` *input* is the assembly
/// compiler's assembler mode, which the Rust compiler does
/// not have yet.
fn build_file(input: &str, out_path: &Path, opts: &BuildOpts, lang: Lang) -> i32 {
    if input.ends_with(".s") {
        return not_yet(
            lang,
            "assembler mode (building a .s input)",
            "assembler mode (.s input banao)",
            "অ্যাসেম্বলার মোড (.s ইনপুট বানানো)",
            "own assembler (compiler/assembler.prr a_rel/a_elf)",
        );
    }
    let out_name = out_path.to_string_lossy();
    let object_only = opts.obj || out_name.ends_with(".o");
    let asm_only = !object_only && out_name.ends_with(".s");
    let prog = match pirbaba::check_file(Path::new(input)) {
        Ok(p) => p,
        Err(diags) => {
            for d in &diags {
                eprintln!("{input}: {d}");
            }
            return 1;
        }
    };
    let module = match pirbaba::ir::lower(&prog) {
        Ok(m) => m,
        Err(diags) => {
            for d in &diags {
                eprintln!("{input}: {d}");
            }
            return 1;
        }
    };
    if !matches!(opts.backend.as_str(), "auto" | "ssa" | "c") {
        eprintln!(
            "build: unknown backend `{}` (expected auto, ssa or c)",
            opts.backend
        );
        return 2;
    }
    // --debug and --link need the C backend (SSA has neither);
    // a .s output needs the SSA backend (C text is not asm).
    let backend = if asm_only {
        "ssa"
    } else if opts.debug || !opts.links.is_empty() {
        "c"
    } else {
        opts.backend.as_str()
    };
    if backend != "c" {
        match pirbaba::ssa::emit_asm(&module) {
            Ok(asm) => {
                if asm_only {
                    return match std::fs::write(out_path, &asm) {
                        Ok(()) => 0,
                        Err(e) => {
                            eprintln!("build: cannot write assembly {}: {e}", out_path.display());
                            1
                        }
                    };
                }
                return assemble_and_link(
                    input,
                    out_path,
                    &asm,
                    opts.emit_asm.as_deref(),
                    object_only,
                );
            }
            Err(diags) => {
                if backend == "ssa" {
                    for d in &diags {
                        eprintln!("{input}: {d}");
                    }
                    return 1;
                }
            }
        }
    }
    let c_source = match pirbaba::codegen_c::emit_c(&module) {
        Ok(s) => s,
        Err(diags) => {
            for d in &diags {
                eprintln!("{input}: {d}");
            }
            return 1;
        }
    };
    let keep_c = opts.emit_c.is_some();
    let c_path = match &opts.emit_c {
        Some(p) => PathBuf::from(p),
        None => {
            let parent = out_path
                .parent()
                .filter(|p| !p.as_os_str().is_empty())
                .map(|p| p.to_path_buf())
                .unwrap_or_else(|| PathBuf::from("."));
            let nanos = std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .map(|d| d.as_nanos())
                .unwrap_or(0);
            parent.join(format!(".pirbaba-build-{}-{}.c", std::process::id(), nanos))
        }
    };
    if let Err(e) = std::fs::write(&c_path, &c_source) {
        eprintln!("build: cannot write C source {}: {e}", c_path.display());
        return 1;
    }
    let cleanup = |c_path: &Path| {
        if !keep_c {
            let _ = std::fs::remove_file(c_path);
        }
    };
    let mut cc = Command::new("cc");
    cc.arg("-std=c11")
        .arg(if opts.debug { "-O0" } else { "-O2" });
    if object_only {
        // Assembly cli_cc objmode: compile only, no link inputs.
        cc.arg("-c");
    }
    cc.arg("-o").arg(out_path).arg(&c_path);
    if !object_only {
        cc.arg("-lm").arg("-pthread");
    }
    for link in if object_only {
        &[][..]
    } else {
        &opts.links[..]
    } {
        if link.contains('/') || link.ends_with(".o") || link.ends_with(".a") {
            cc.arg(link);
        } else {
            cc.arg(format!("-l{link}"));
        }
    }
    let cc_output = match cc.output() {
        Ok(o) => o,
        Err(e) => {
            cleanup(&c_path);
            eprintln!(
                "build: cannot run `cc` ({e}); a C compiler named `cc` \
                 on PATH is required to link the generated C code"
            );
            return 1;
        }
    };
    if !cc_output.status.success() {
        let stderr = String::from_utf8_lossy(&cc_output.stderr);
        if !stderr.trim().is_empty() {
            eprint!("{stderr}");
            if !stderr.ends_with('\n') {
                eprintln!();
            }
        }
        cleanup(&c_path);
        eprintln!(
            "build: `cc` failed ({}) while compiling generated C for \
             {input}; no executable produced at {}",
            cc_output.status,
            out_path.display()
        );
        return 1;
    }
    cleanup(&c_path);
    #[cfg(unix)]
    if !object_only {
        use std::os::unix::fs::PermissionsExt;
        if let Err(e) = std::fs::set_permissions(out_path, std::fs::Permissions::from_mode(0o755)) {
            eprintln!("build: cannot mark {} executable: {e}", out_path.display());
            return 1;
        }
    }
    0
}

/// `pirbaba build [file.prr] [output] [-o <out>] [--backend ..]`
/// `[--emit-c <path>] [--emit-asm <path>] [--debug] [--no-cache]`
/// `[--link <lib-or-object>] [--obj] [--target <t>]`
/// `[--prebuilt=auto|never|always] [--borrow-cert]`
/// (aliases banao/বানাও; bare `<file.prr> [output]` with
/// `use_manifest = false`). With a command word and no file,
/// the manifest entry (default main.prr) and output (manifest
/// output, else manifest name, else a.out) apply; bare mode
/// has no manifest defaults (assembly `is_cmd == 0`).
fn build_cmd(args: &[String], lang: Lang, use_manifest: bool) -> i32 {
    let manifest = if use_manifest {
        Manifest::load()
    } else {
        Manifest::default()
    };
    let mut input: Option<String> = None;
    let mut output: Option<String> = None;
    let mut opts = BuildOpts::new();
    opts.links.extend(manifest.link.iter().cloned());
    let mut i = 0;
    while i < args.len() {
        let a = &args[i];
        if a == "--" {
            // Assembly: `--` ends build argument parsing.
            break;
        }
        match shared_flag(args, &mut i, &mut opts, lang) {
            Ok(true) => continue,
            Ok(false) => {}
            Err(code) => return code,
        }
        if a == "-o" || a == "--emit-c" || a == "--emit-asm" || a == "--backend" {
            if i + 1 >= args.len() {
                eprintln!("build: {a} needs a value");
                return 2;
            }
            match a.as_str() {
                "-o" => output = Some(args[i + 1].clone()),
                "--emit-c" => opts.emit_c = Some(args[i + 1].clone()),
                "--emit-asm" => opts.emit_asm = Some(args[i + 1].clone()),
                _ => opts.backend = args[i + 1].clone(),
            }
            i += 2;
        } else if let Some(v) = a.strip_prefix("--emit-c=") {
            opts.emit_c = Some(v.to_string());
            i += 1;
        } else if let Some(v) = a.strip_prefix("--emit-asm=") {
            opts.emit_asm = Some(v.to_string());
            i += 1;
        } else if let Some(v) = a.strip_prefix("--backend=") {
            opts.backend = v.to_string();
            i += 1;
        } else if let Some(v) = a.strip_prefix("-o") {
            if v.is_empty() {
                eprintln!("build: unknown argument `{a}`");
                return 2;
            }
            output = Some(v.to_string());
            i += 1;
        } else if a.starts_with("--") {
            eprintln!(
                "{}",
                msg(
                    lang,
                    "error: unknown build flag",
                    "bhul: ojana banao flag",
                    "ভুল: অজানা বানাও ফ্ল্যাগ",
                )
            );
            return 1;
        } else if input.is_none() {
            input = Some(a.clone());
            i += 1;
        } else if output.is_none() {
            output = Some(a.clone());
            i += 1;
        } else {
            eprintln!("build: unexpected extra argument `{a}`");
            return 2;
        }
    }
    if let Some(code) = borrow_cert_gate(&opts) {
        return code;
    }
    // Prebuilt consumer form: `build --prebuilt=<policy>
    // <name>@<version>` (also bare `--prebuilt <name>@<ver>`).
    // A positional with `@` that is not a .prr file, under a
    // prebuilt flag, is a package spec, not a source path.
    let consumer = match &input {
        Some(spec)
            if (opts.prebuilt_policy.is_some() || opts.prebuilt)
                && spec.contains('@')
                && !spec.ends_with(".prr") =>
        {
            Some(spec.clone())
        }
        _ => None,
    };
    if let Some(spec) = &consumer {
        if let Some(code) = registry_auto_gate(lang, &manifest, &opts, Some(spec)) {
            return code;
        }
    }
    let input = match input {
        Some(v) => v,
        None if use_manifest => Manifest::field(&manifest.entry)
            .unwrap_or("main.prr")
            .to_string(),
        None => {
            eprintln!(
                "{}",
                msg(
                    lang,
                    "usage: pirbaba <input.prr> [output]",
                    "byabohar: pirbaba <input.prr> [output]",
                    "ব্যবহার: pirbaba <input.prr> [output]",
                )
            );
            return 1;
        }
    };
    if let Some((kind, lib, tlang)) = opts.target {
        if opts.debug {
            eprintln!(
                "{}",
                msg(
                    lang,
                    "error: --debug is only for the native x86-64 target",
                    "bhul: --dibag shudhu native x86-64 lokkher jonno",
                    "ভুল: --ডিবাগ শুধু নেটিভ x86-64 লক্ষ্যের জন্য",
                )
            );
            return 1;
        }
        let output = output.unwrap_or_else(|| kind.default_output().to_string());
        let req = TargetRequest {
            target: kind,
            lib,
            lang: tlang.hook(),
            input,
            output,
            borrow_cert: opts.borrow_cert.is_some(),
        };
        if let Some(code) = dispatch_target(&req) {
            return code;
        }
        return not_yet(
            tlang,
            &format!(
                "--target {}{}",
                kind.name(),
                if lib { " library" } else { "" }
            ),
            &format!("--lokkho {}", kind.name()),
            &format!("--লক্ষ্য {}", kind.name()),
            "pirbaba::cli_hooks::dispatch_target",
        );
    }
    if use_manifest {
        if let Some(code) = registry_auto_gate(lang, &manifest, &opts, None) {
            return code;
        }
    }
    let output = output
        .or_else(|| Manifest::field(&manifest.output).map(str::to_string))
        .or_else(|| Manifest::field(&manifest.name).map(str::to_string))
        .unwrap_or_else(|| "a.out".to_string());
    build_file(&input, Path::new(&output), &opts, lang)
}

/// `pirbaba run [file.prr] [-- args]` (chalao/চালাও) and
/// `pirbaba test [file.prr] [-- args]` (porikkha/পরীক্ষা):
/// build to a temp executable, exec it inheriting stdio and
/// environment (legacy passed an empty envp; inheriting is a
/// documented deviation so env_* programs behave as built),
/// propagate the exit code (signal -> 128+sig). `run --interp`
/// keeps the interpreter path. Test verdicts mirror legacy:
/// exit 0 or 42 is ok, anything else FAILED with that code.
/// Flags are only recognised before the input file; after it,
/// everything is a run argument (legacy).
fn run_cmd(args: &[String], lang: Lang, test: bool) -> i32 {
    let manifest = Manifest::load();
    let mut input: Option<String> = None;
    let mut run_args: Vec<String> = Vec::new();
    let mut opts = BuildOpts::new();
    opts.links.extend(manifest.link.iter().cloned());
    let mut interp = false;
    let mut i = 0;
    while i < args.len() {
        let a = &args[i];
        if a == "--" {
            run_args.extend_from_slice(&args[i + 1..]);
            break;
        }
        if input.is_some() {
            // Legacy: second positional is the first run arg.
            run_args.extend_from_slice(&args[i..]);
            break;
        }
        if a == "--interp" && !test {
            interp = true;
            i += 1;
            continue;
        }
        match shared_flag(args, &mut i, &mut opts, lang) {
            Ok(true) => continue,
            Ok(false) => {}
            Err(code) => return code,
        }
        if a.starts_with('-') && a.len() > 1 {
            eprintln!("run: unknown argument `{a}`");
            return 2;
        }
        input = Some(a.clone());
        i += 1;
    }
    if let Some(code) = borrow_cert_gate(&opts) {
        return code;
    }
    if let Some((_, _, tlang)) = opts.target {
        eprintln!(
            "{}",
            if test {
                msg(
                    tlang,
                    "error: test not supported for target",
                    "bhul: lokkho te porikkha chole na",
                    "ভুল: লক্ষ্যে পরীক্ষা চলে না",
                )
            } else {
                msg(
                    tlang,
                    "error: run not supported for target",
                    "bhul: lokkho te chalao chole na",
                    "ভুল: লক্ষ্যে চালাও চলে না",
                )
            }
        );
        return 1;
    }
    if opts.obj {
        // Assembly would emit an object and then try to exec
        // it; refuse clearly instead.
        eprintln!(
            "{}",
            msg(
                lang,
                "error: --obj is only for build",
                "bhul: --bostu shudhu banao-r jonno",
                "ভুল: --বস্তু শুধু বানাও-র জন্য",
            )
        );
        return 1;
    }
    if let Some(code) = registry_auto_gate(lang, &manifest, &opts, None) {
        return code;
    }
    let input = input
        .or_else(|| Manifest::field(&manifest.entry).map(str::to_string))
        .unwrap_or_else(|| {
            if test {
                "tests/main.prr".to_string()
            } else {
                "main.prr".to_string()
            }
        });
    if interp {
        return match pirbaba::check_file(Path::new(&input)) {
            Ok(prog) => {
                let result = pirbaba::interp::run(&prog);
                print!("{}", result.stdout);
                if let Some(trap) = result.trap {
                    eprintln!("trap: {trap}");
                }
                result.exit_code as i32
            }
            Err(diags) => {
                for d in &diags {
                    eprintln!("{input}: {d}");
                }
                1
            }
        };
    }
    let nanos = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_nanos())
        .unwrap_or(0);
    let exe = std::env::temp_dir().join(format!(".pirbaba-run-{}-{}", std::process::id(), nanos));
    let rc = build_file(&input, &exe, &opts, lang);
    if rc != 0 {
        return rc;
    }
    let status = Command::new(&exe).args(&run_args).status();
    let _ = std::fs::remove_file(&exe);
    let rc = match status {
        Ok(s) => match s.code() {
            Some(code) => code,
            None => {
                #[cfg(unix)]
                {
                    use std::os::unix::process::ExitStatusExt;
                    128 + s.signal().unwrap_or(0)
                }
                #[cfg(not(unix))]
                {
                    1
                }
            }
        },
        Err(e) => {
            eprintln!("run: cannot exec built program: {e}");
            return 1;
        }
    };
    if test {
        if rc == 0 {
            println!(
                "{}",
                msg(lang, "test: ok", "porikkha: thik ache", "পরীক্ষা: ঠিক আছে")
            );
            return 0;
        }
        if rc == 42 {
            println!(
                "{}",
                msg(
                    lang,
                    "test: ok (exit 42)",
                    "porikkha: thik ache (exit 42)",
                    "পরীক্ষা: ঠিক আছে (exit 42)",
                )
            );
            return 0;
        }
        eprintln!(
            "{}",
            msg(lang, "test: FAILED", "porikkha: byartho", "পরীক্ষা: ব্যর্থ")
        );
        return rc;
    }
    rc
}

/// `pirbaba check [file.prr]` (jachai/যাচাই): type/borrow-check
/// only; legacy success line per language. `--target` still
/// validates through the targets hook (assembly compiles to
/// /dev/null); `--obj` is ignored in check mode (assembly).
fn check_cmd(args: &[String], lang: Lang) -> i32 {
    let manifest = Manifest::load();
    let mut input: Option<String> = None;
    let mut opts = BuildOpts::new();
    let mut i = 0;
    while i < args.len() {
        let a = &args[i];
        if a == "--" {
            break;
        }
        match shared_flag(args, &mut i, &mut opts, lang) {
            Ok(true) => continue,
            Ok(false) => {}
            Err(code) => return code,
        }
        if input.is_none() && !a.starts_with('-') {
            input = Some(a.clone());
            i += 1;
        } else {
            // Legacy: extra positionals are run args, ignored here.
            break;
        }
    }
    if let Some(code) = borrow_cert_gate(&opts) {
        return code;
    }
    let input = input
        .or_else(|| Manifest::field(&manifest.entry).map(str::to_string))
        .unwrap_or_else(|| "main.prr".to_string());
    if let Some((kind, lib, tlang)) = opts.target {
        if opts.debug {
            eprintln!(
                "{}",
                msg(
                    lang,
                    "error: --debug is only for the native x86-64 target",
                    "bhul: --dibag shudhu native x86-64 lokkher jonno",
                    "ভুল: --ডিবাগ শুধু নেটিভ x86-64 লক্ষ্যের জন্য",
                )
            );
            return 1;
        }
        let req = TargetRequest {
            target: kind,
            lib,
            lang: tlang.hook(),
            input,
            output: "/dev/null".to_string(),
            borrow_cert: opts.borrow_cert.is_some(),
        };
        if let Some(code) = dispatch_target(&req) {
            return code;
        }
        return not_yet(
            tlang,
            &format!("--target {}", kind.name()),
            &format!("--lokkho {}", kind.name()),
            &format!("--লক্ষ্য {}", kind.name()),
            "pirbaba::cli_hooks::dispatch_target",
        );
    }
    if let Some(code) = registry_auto_gate(lang, &manifest, &opts, None) {
        return code;
    }
    match pirbaba::check_file(Path::new(&input)) {
        Ok(_) => {
            println!(
                "{}",
                msg(lang, "check: ok", "jachai: thik ache", "যাচাই: ঠিক আছে")
            );
            0
        }
        Err(diags) => {
            for d in &diags {
                eprintln!("{input}: {d}");
            }
            1
        }
    }
}

// ---------------------------------------------------------------------
// lint / doc / header / miri: real implementations ported from
// compiler/tooling.prr (lint, doc), compiler/cli.prr (header)
// and compiler/miri.prr (command shape; execution via the Rust
// interpreter). Textual, like the assembly originals: they scan
// one file, no module expansion.
// ---------------------------------------------------------------------

#[derive(Clone, Copy)]
struct Tok {
    kind: u8, // 1 ident, 2 number, 3 punct, 4 string
    off: usize,
    len: usize,
    line: usize,
    col: usize, // byte column, like t_scan_adv
}

impl Tok {
    fn text<'a>(&self, src: &'a [u8]) -> &'a [u8] {
        &src[self.off..self.off + self.len]
    }
    fn is(&self, src: &[u8], s: &str) -> bool {
        self.text(src) == s.as_bytes()
    }
    fn kw3(&self, src: &[u8], en: &str, bl: &str, bn: &str) -> bool {
        self.kind == 1 && (self.is(src, en) || self.is(src, bl) || self.is(src, bn))
    }
}

fn tool_is_id(c: u8) -> bool {
    c >= 128 || c == b'_' || c.is_ascii_alphanumeric()
}

/// Token scanner mirroring `t_next`: whitespace and `//`/`/* */`
/// comments skipped, strings one token, two-char operators.
fn scan_tokens(src: &[u8]) -> Vec<Tok> {
    let mut toks = Vec::new();
    let mut i = 0usize;
    let mut line = 1usize;
    let mut col = 1usize;
    let adv = |i: &mut usize, line: &mut usize, col: &mut usize| {
        if *i < src.len() {
            if src[*i] == b'\n' {
                *line += 1;
                *col = 1;
            } else {
                *col += 1;
            }
            *i += 1;
        }
    };
    while i < src.len() {
        // skip whitespace/comments
        loop {
            if i >= src.len() {
                break;
            }
            let c = src[i];
            if matches!(c, b' ' | b'\t' | b'\n' | b'\r') {
                adv(&mut i, &mut line, &mut col);
                continue;
            }
            if c == b'/' && i + 1 < src.len() && src[i + 1] == b'/' {
                while i < src.len() && src[i] != b'\n' {
                    adv(&mut i, &mut line, &mut col);
                }
                continue;
            }
            if c == b'/' && i + 1 < src.len() && src[i + 1] == b'*' {
                adv(&mut i, &mut line, &mut col);
                adv(&mut i, &mut line, &mut col);
                while i < src.len() {
                    if src[i] == b'*' && i + 1 < src.len() && src[i + 1] == b'/' {
                        adv(&mut i, &mut line, &mut col);
                        adv(&mut i, &mut line, &mut col);
                        break;
                    }
                    adv(&mut i, &mut line, &mut col);
                }
                continue;
            }
            break;
        }
        if i >= src.len() {
            break;
        }
        let (start, sline, scol) = (i, line, col);
        let c0 = src[i];
        if tool_is_id(c0) {
            let isnum = c0.is_ascii_digit();
            while i < src.len() && tool_is_id(src[i]) {
                adv(&mut i, &mut line, &mut col);
            }
            toks.push(Tok {
                kind: if isnum { 2 } else { 1 },
                off: start,
                len: i - start,
                line: sline,
                col: scol,
            });
        } else if c0 == b'"' {
            adv(&mut i, &mut line, &mut col);
            while i < src.len() {
                let c = src[i];
                adv(&mut i, &mut line, &mut col);
                if c == b'\\' && i < src.len() {
                    adv(&mut i, &mut line, &mut col);
                } else if c == b'"' {
                    break;
                }
            }
            toks.push(Tok {
                kind: 4,
                off: start,
                len: i - start,
                line: sline,
                col: scol,
            });
        } else {
            let mut len = 1usize;
            if i + 1 < src.len() {
                let c1 = src[i + 1];
                let two = (c1 == b'='
                    && matches!(
                        c0,
                        b'=' | b'!' | b'<' | b'>' | b'+' | b'-' | b'*' | b'/' | b'%'
                    ))
                    || (c0 == b'-' && c1 == b'>')
                    || (c0 == b':' && c1 == b':')
                    || (c0 == b'&' && c1 == b'&')
                    || (c0 == b'|' && c1 == b'|')
                    || (c0 == b'<' && c1 == b'<')
                    || (c0 == b'>' && c1 == b'>')
                    || (c0 == b'.' && c1 == b'.');
                if two {
                    len = 2;
                }
            }
            for _ in 0..len {
                adv(&mut i, &mut line, &mut col);
            }
            toks.push(Tok {
                kind: 3,
                off: start,
                len,
                line: sline,
                col: scol,
            });
        }
    }
    toks
}

struct ToolItem {
    name_off: usize,
    name_len: usize,
    line: usize,
    col: usize,
    body: Option<usize>, // offset of `{`
    end: usize,          // offset past body `}` or sig `;`
    flags: i64,          // pub=16 generic=32 const=64 unsafe=2 inline=4 async=8
    sig_start: usize,
    sig_end: usize,
    kind: i64, // 0 fn 1 struct 2 enum 3 trait
    depth: usize,
}

fn tool_modifier(src: &[u8], t: &Tok) -> i64 {
    if t.kw3(src, "pub", "prokashyo", "প্রকাশ্য") {
        1
    } else if t.kw3(src, "unsafe", "onirapod", "অনিরাপদ") {
        2
    } else if t.kw3(src, "inline", "shorashori", "সরাসরি") {
        4
    } else if t.kw3(src, "async", "ekshathe", "একসাথে") {
        8
    } else if t.kw3(src, "const", "sthir", "স্থির") {
        64
    } else {
        0
    }
}

fn tool_item_kind(src: &[u8], t: &Tok) -> i64 {
    if t.kw3(src, "fn", "kaj", "কাজ") {
        0
    } else if t.kw3(src, "struct", "kathamo", "কাঠামো") {
        1
    } else if t.kw3(src, "enum", "talika", "তালিকা") {
        2
    } else if t.kw3(src, "trait", "gun", "গুণ") {
        3
    } else {
        -1
    }
}

/// `t_collect_items`: mode 1 lint (all fn), mode 2 doc
/// (top-level items + depth-1 methods).
fn collect_items(src: &[u8], toks: &[Tok], mode: i64) -> Vec<ToolItem> {
    let mut items: Vec<ToolItem> = Vec::new();
    let mut stack: Vec<Option<usize>> = vec![None; 512];
    let mut depth = 0usize;
    let mut pend_sig: Option<usize> = None;
    let mut pend_flags: i64 = 0;
    let mut prev_decl = false;
    let mut idx = 0usize;
    while idx < toks.len() {
        let t = toks[idx];
        let mut handled = false;
        if t.kind == 3 && t.is(src, "{") {
            depth += 1;
            if depth < 512 {
                for (ii, item) in items.iter().enumerate() {
                    if item.body == Some(t.off) && item.end == usize::MAX {
                        stack[depth] = Some(ii);
                    }
                }
            }
            pend_sig = None;
            pend_flags = 0;
            handled = true;
        } else if t.kind == 3 && t.is(src, "}") {
            if depth >= 1 {
                if depth < 512 {
                    if let Some(ii) = stack[depth].take() {
                        items[ii].end = t.off + 1;
                    }
                }
                depth -= 1;
            }
            pend_sig = None;
            pend_flags = 0;
            handled = true;
        } else if t.kind == 3 && t.is(src, ";") {
            if depth <= 1 {
                pend_sig = None;
                pend_flags = 0;
            }
            handled = true;
        }
        if !handled && t.kind == 1 {
            let modv = tool_modifier(src, &t);
            if modv != 0 {
                if depth <= 1 {
                    if pend_sig.is_none() {
                        pend_sig = Some(t.off);
                    }
                    pend_flags += modv;
                    if modv == 1 {
                        pend_flags = pend_flags - 1 + 16;
                    }
                }
                handled = true;
            }
            if !handled {
                let ik = tool_item_kind(src, &t);
                if ik >= 0 {
                    let mut want = false;
                    if mode == 1 && ik == 0 {
                        want = true;
                    }
                    if mode == 2 && (depth == 0 || (depth == 1 && ik == 0)) {
                        want = true;
                    }
                    if prev_decl {
                        want = false;
                    }
                    if want {
                        let sig_start = pend_sig.unwrap_or(t.off);
                        let flags0 = pend_flags;
                        if idx + 1 < toks.len() && toks[idx + 1].kind == 1 {
                            let name = toks[idx + 1];
                            // look ahead for body / signature end
                            let mut generic = 0i64;
                            let mut body: Option<usize> = None;
                            let mut sig_end = src.len();
                            let mut paren = 0i64;
                            let mut brack = 0i64;
                            let mut first = true;
                            let mut j = idx + 2;
                            while j < toks.len() {
                                let ak = toks[j];
                                if first && ak.is(src, "<") {
                                    generic = 32;
                                }
                                first = false;
                                if ak.is(src, "(") {
                                    paren += 1;
                                }
                                if ak.is(src, ")") {
                                    paren -= 1;
                                }
                                if ak.is(src, "[") {
                                    brack += 1;
                                }
                                if ak.is(src, "]") {
                                    brack -= 1;
                                }
                                if paren == 0 && brack == 0 {
                                    if ak.is(src, "{") {
                                        body = Some(ak.off);
                                        sig_end = ak.off;
                                        break;
                                    }
                                    if ak.is(src, ";") {
                                        sig_end = ak.off + 1;
                                        break;
                                    }
                                }
                                j += 1;
                            }
                            if items.len() < 2048 {
                                items.push(ToolItem {
                                    name_off: name.off,
                                    name_len: name.len,
                                    line: t.line,
                                    col: t.col,
                                    body,
                                    end: if body.is_none() { sig_end } else { usize::MAX },
                                    flags: flags0 + generic,
                                    sig_start,
                                    sig_end,
                                    kind: ik,
                                    depth,
                                });
                            }
                        }
                        pend_sig = None;
                        pend_flags = 0;
                    }
                }
            }
        }
        prev_decl = false;
        if t.kw3(src, "decl", "ghoshona", "ঘোষণা") {
            prev_decl = true;
            if pend_sig.is_none() {
                pend_sig = Some(t.off);
            }
        }
        idx += 1;
    }
    for item in &mut items {
        if item.end == usize::MAX {
            item.end = src.len();
        }
    }
    items
}

fn read_tool_file(path: &str, lang: Lang) -> Option<Vec<u8>> {
    match std::fs::read(path) {
        Ok(b) => Some(b),
        Err(_) => {
            eprintln!(
                "{}",
                msg(
                    lang,
                    "error: cannot read file",
                    "bhul: file pora jay na",
                    "ভুল: ফাইল পড়া যায় না",
                )
            );
            None
        }
    }
}

struct LintWarn {
    line: usize,
    col: usize,
    kind: i64, // 1 unused-var 2 unused-fn 3 unreachable 4 needless-mut 5 eq-bool
    name: Option<(usize, usize)>,
}

/// Count uses of `name` in [lo,hi) after `decl_off`, excluding
/// field access; also whether it is assigned/`&mut`-borrowed/
/// member-accessed (`t_count_uses`).
fn count_uses(
    src: &[u8],
    toks: &[Tok],
    lo: usize,
    hi: usize,
    decl_off: usize,
    name: &[u8],
) -> (usize, bool) {
    let mut count = 0usize;
    let mut mutated = false;
    for (idx, t) in toks.iter().enumerate() {
        if t.kind != 1 || t.off < lo || t.off >= hi || t.off <= decl_off {
            continue;
        }
        if t.text(src) != name {
            continue;
        }
        let prev = idx.checked_sub(1).map(|p| &toks[p]);
        if let Some(p) = prev {
            if p.is(src, ".") || p.is(src, "::") {
                continue;
            }
        }
        count += 1;
        if let Some(p) = prev {
            if p.kw3(src, "mut", "bodlano", "বদলানো") {
                if let Some(p2) = idx.checked_sub(2).map(|p| &toks[p]) {
                    if p2.is(src, "&") {
                        mutated = true;
                    }
                }
            }
        }
        if let Some(n) = toks.get(idx + 1) {
            if n.kind == 3
                && matches!(
                    n.text(src),
                    b"=" | b"+=" | b"-=" | b"*=" | b"/=" | b"%=" | b"."
                )
            {
                mutated = true;
            }
        }
    }
    (count, mutated)
}

fn lint_warnings(src: &[u8]) -> Vec<LintWarn> {
    let toks = scan_tokens(src);
    let items = collect_items(src, &toks, 1);
    let mut warns: Vec<LintWarn> = Vec::new();
    // ---- variables: let bindings + fn params (t_lint_vars)
    struct Var {
        off: usize,
        len: usize,
        line: usize,
        col: usize,
        ismut: bool,
    }
    let mut vars: Vec<Var> = Vec::new();
    for (idx, t) in toks.iter().enumerate() {
        if t.kw3(src, "let", "dhoro", "ধরো") {
            let mut j = idx + 1;
            let mut ismut = false;
            if j < toks.len() && toks[j].kw3(src, "mut", "bodlano", "বদলানো") {
                ismut = true;
                j += 1;
            }
            if j < toks.len() && toks[j].kind == 1 && vars.len() < 2048 {
                vars.push(Var {
                    off: toks[j].off,
                    len: toks[j].len,
                    line: toks[j].line,
                    col: toks[j].col,
                    ismut,
                });
            }
        }
    }
    for item in &items {
        let Some(body) = item.body else { continue };
        let mut paren = 0i64;
        let mut seen_paren = false;
        let mut prev: Option<&Tok> = None;
        for t in toks
            .iter()
            .filter(|t| t.off >= item.sig_start && t.off < body)
        {
            if t.is(src, "(") {
                paren += 1;
                seen_paren = true;
            }
            if t.is(src, ")") {
                paren -= 1;
            }
            if seen_paren && paren == 1 && t.is(src, ":") {
                if let Some(p) = prev {
                    if p.kind == 1
                        && !p.kw3(src, "self", "ami", "আমি")
                        && !p.kw3(src, "mut", "bodlano", "বদলানো")
                        && vars.len() < 2048
                    {
                        vars.push(Var {
                            off: p.off,
                            len: p.len,
                            line: p.line,
                            col: p.col,
                            ismut: false,
                        });
                    }
                }
            }
            prev = Some(t);
        }
    }
    for v in &vars {
        if src.get(v.off) == Some(&b'_') {
            continue;
        }
        // smallest containing fn body
        let (mut lo, mut hi) = (0usize, src.len());
        let mut best = src.len() + 1;
        for item in &items {
            if let Some(body) = item.body {
                if v.off >= item.sig_start && v.off < item.end && item.end - body < best {
                    best = item.end - body;
                    lo = body;
                    hi = item.end;
                }
            }
        }
        let name = &src[v.off..v.off + v.len];
        let (uses, mutated) = count_uses(src, &toks, lo, hi, v.off, name);
        if uses == 0 {
            warns.push(LintWarn {
                line: v.line,
                col: v.col,
                kind: 1,
                name: Some((v.off, v.len)),
            });
        } else if v.ismut && !mutated {
            warns.push(LintWarn {
                line: v.line,
                col: v.col,
                kind: 4,
                name: Some((v.off, v.len)),
            });
        }
    }
    // ---- unused functions (t_lint_unused_fn)
    for item in &items {
        if item.depth != 0 || item.flags / 16 % 2 != 0 {
            continue;
        }
        let name = &src[item.name_off..item.name_off + item.name_len];
        let name_tok = Tok {
            kind: 1,
            off: item.name_off,
            len: item.name_len,
            line: item.line,
            col: item.col,
        };
        if name_tok.kw3(src, "main", "mul", "মূল") || name.first() == Some(&b'_') {
            continue;
        }
        let mut count = 0usize;
        for (idx, t) in toks.iter().enumerate() {
            if t.kind != 1 || t.text(src) != name {
                continue;
            }
            if let Some(p) = idx.checked_sub(1).map(|p| &toks[p]) {
                if p.is(src, ".") || p.is(src, "::") {
                    continue;
                }
            }
            count += 1;
        }
        if count <= 1 {
            warns.push(LintWarn {
                line: item.line,
                col: item.col,
                kind: 2,
                name: Some((item.name_off, item.name_len)),
            });
        }
    }
    // ---- flow: unreachable + eq-bool (t_lint_flow)
    let mut pending: Vec<bool> = vec![false; 256];
    let mut depth = 0usize;
    let mut awaiting: Option<usize> = None;
    let mut prev: Option<&Tok> = None;
    for t in &toks {
        let is_close = t.is(src, "}");
        if !is_close && depth < 256 && pending[depth] {
            if !t.is(src, ";") {
                warns.push(LintWarn {
                    line: t.line,
                    col: t.col,
                    kind: 3,
                    name: None,
                });
            }
            pending[depth] = false;
        }
        let is_bool = t.kw3(src, "true", "sotto", "সত্য") || t.kw3(src, "false", "mittha", "মিথ্যা");
        let is_eq = t.is(src, "==") || t.is(src, "!=");
        if is_bool {
            if let Some(p) = prev {
                if p.is(src, "==") || p.is(src, "!=") {
                    warns.push(LintWarn {
                        line: t.line,
                        col: t.col,
                        kind: 5,
                        name: None,
                    });
                }
            }
        }
        if is_eq {
            if let Some(p) = prev {
                if p.kw3(src, "true", "sotto", "সত্য") || p.kw3(src, "false", "mittha", "মিথ্যা")
                {
                    warns.push(LintWarn {
                        line: t.line,
                        col: t.col,
                        kind: 5,
                        name: None,
                    });
                }
            }
        }
        let is_jump = t.kw3(src, "return", "ferot", "ফেরত")
            || t.kw3(src, "break", "thamo", "থামো")
            || t.kw3(src, "continue", "choluk", "চলুক");
        if is_jump {
            let stmt_start = match prev {
                None => true,
                Some(p) => p.is(src, "{") || p.is(src, ";") || p.is(src, "}"),
            };
            if stmt_start {
                awaiting = Some(depth);
            }
        }
        if t.is(src, ";") && awaiting == Some(depth) {
            if depth < 256 {
                pending[depth] = true;
            }
            awaiting = None;
        }
        if t.is(src, "{") {
            depth += 1;
            if depth < 256 {
                pending[depth] = false;
            }
        }
        if is_close {
            if depth < 256 {
                pending[depth] = false;
            }
            depth = depth.saturating_sub(1);
            if awaiting.is_some_and(|a| a > depth) {
                awaiting = None;
            }
        }
        prev = Some(t);
    }
    warns.sort_by_key(|w| (w.line, w.col));
    warns
}

fn lint_warn_text(lang: Lang, kind: i64, name: &str) -> String {
    match kind {
        1 => format!(
            "{}{name}{}",
            msg(
                lang,
                "unused variable '",
                "byabohar-hoyni variable '",
                "অব্যবহৃত ভেরিয়েবল '",
            ),
            "' [unused-variable]"
        ),
        2 => format!(
            "{}{name}{}",
            msg(
                lang,
                "unused function '",
                "byabohar-hoyni kaj '",
                "অব্যবহৃত কাজ '",
            ),
            "' [unused-function]"
        ),
        3 => msg(
            lang,
            "unreachable code [unreachable-code]",
            "pouchano-jayna code [unreachable-code]",
            "অপৌঁছনীয় কোড [unreachable-code]",
        )
        .to_string(),
        4 => format!(
            "{}{name}{}",
            msg(lang, "variable '", "variable '", "ভেরিয়েবল '"),
            msg(
                lang,
                "' does not need to be mutable [needless-mut]",
                "' bodlano hote hobe na [needless-mut]",
                "' বদলানো হতে হবে না [needless-mut]",
            )
        ),
        _ => msg(
            lang,
            "comparison with true/false literal [eq-bool]",
            "sotto/mittha literal er sathe tulona [eq-bool]",
            "সত্য/মিথ্যা লিটারালের সাথে তুলনা [eq-bool]",
        )
        .to_string(),
    }
}

/// `pirbaba lint [--deny-warnings] file.prr`
/// (poramorsho [--sotorko-nishedh], পরামর্শ [--সতর্কতা-নিষেধ]).
fn lint_cmd(args: &[String], lang: Lang) -> i32 {
    let usage = msg(
        lang,
        "usage: pirbaba lint [--deny-warnings] file.prr",
        "byabohar: pirbaba poramorsho [--sotorko-nishedh] file.prr",
        "ব্যবহার: pirbaba পরামর্শ [--সতর্কতা-নিষেধ] file.prr",
    );
    let mut path: Option<&str> = None;
    let mut deny = false;
    for a in args {
        if matches!(
            a.as_str(),
            "--deny-warnings" | "--sotorko-nishedh" | "--সতর্কতা-নিষেধ"
        ) {
            deny = true;
        } else if path.is_none() {
            path = Some(a);
        } else {
            eprintln!("{usage}");
            return 1;
        }
    }
    let Some(path) = path else {
        eprintln!("{usage}");
        return 1;
    };
    let Some(src) = read_tool_file(path, lang) else {
        return 1;
    };
    let warns = lint_warnings(&src);
    let prefix = msg(lang, "lint: ", "poramorsho: ", "পরামর্শ: ");
    for w in &warns {
        let name = w
            .name
            .map(|(off, len)| String::from_utf8_lossy(&src[off..off + len]).into_owned())
            .unwrap_or_default();
        println!(
            "{prefix}{path}:{}:{}: {}{}",
            w.line,
            w.col,
            msg(lang, "warning: ", "sotorkota: ", "সতর্কতা: "),
            lint_warn_text(lang, w.kind, &name)
        );
    }
    if warns.is_empty() {
        println!(
            "{}",
            msg(
                lang,
                "lint: ok (no warnings)",
                "poramorsho: thik ache (sotorkota nai)",
                "পরামর্শ: ঠিক আছে (সতর্কতা নেই)",
            )
        );
        return 0;
    }
    println!(
        "{prefix}{}{}",
        warns.len(),
        msg(lang, " warning(s)", " sotorkota", " সতর্কতা")
    );
    if deny {
        1
    } else {
        0
    }
}

/// Doc block (`///` lines, not `////`) immediately above `pos`
/// (`t_doc_above`): returns (offset, len) of the block.
fn doc_above(src: &[u8], pos: usize) -> Option<(usize, usize)> {
    let line_start = |mut p: usize| -> usize {
        while p > 0 {
            if src[p - 1] == b'\n' {
                return p;
            }
            p -= 1;
        }
        0
    };
    let mut ls = line_start(pos);
    let end = ls;
    let mut start = ls;
    while ls > 0 {
        let pls = line_start(ls - 1);
        let mut i = pls;
        while i < ls && matches!(src[i], b' ' | b'\t') {
            i += 1;
        }
        let isdoc = i + 2 < ls && &src[i..i + 3] == b"///" && !(i + 3 < ls && src[i + 3] == b'/');
        if isdoc {
            start = pls;
            ls = pls;
        } else {
            break;
        }
    }
    if start < end {
        Some((start, end - start))
    } else {
        None
    }
}

fn doc_lines(src: &[u8], off: usize, len: usize, html: bool, out: &mut String) {
    let end = off + len;
    let mut i = off;
    while i < end {
        let mut lend = i;
        while lend < end && src[lend] != b'\n' {
            lend += 1;
        }
        let mut j = i;
        while j < lend && matches!(src[j], b' ' | b'\t') {
            j += 1;
        }
        if j + 2 < lend && src[j] == b'/' {
            j += 3;
        }
        if j < lend && src[j] == b' ' {
            j += 1;
        }
        if html {
            out.push_str("<p>");
        }
        let text = String::from_utf8_lossy(&src[j..lend]);
        if html {
            for c in text.chars() {
                match c {
                    '<' => out.push_str("&lt;"),
                    '>' => out.push_str("&gt;"),
                    '&' => out.push_str("&amp;"),
                    _ => out.push(c),
                }
            }
        } else {
            out.push_str(&text);
        }
        if html {
            out.push_str("</p>\n");
        } else {
            out.push('\n');
        }
        i = lend + 1;
    }
}

/// Signature text with newlines collapsed to single spaces and
/// optional HTML escaping (`t_out_escaped`).
fn doc_escaped(src: &[u8], off: usize, len: usize, html: bool, out: &mut String) {
    let text = String::from_utf8_lossy(&src[off..off + len]);
    let mut prev_nl = false;
    for c in text.chars() {
        if c == '\n' {
            if !prev_nl {
                out.push(' ');
            }
            prev_nl = true;
        } else {
            prev_nl = false;
            if html {
                match c {
                    '<' => out.push_str("&lt;"),
                    '>' => out.push_str("&gt;"),
                    '&' => out.push_str("&amp;"),
                    _ => out.push(c),
                }
            } else {
                out.push(c);
            }
        }
    }
}

fn doc_kind_label(lang: Lang, kind: i64) -> &'static str {
    match kind {
        0 => msg(lang, "function", "kaj", "কাজ"),
        1 => msg(lang, "struct", "kathamo", "কাঠামো"),
        2 => msg(lang, "enum", "talika", "তালিকা"),
        _ => msg(lang, "trait", "gun", "গুণ"),
    }
}

/// `pirbaba doc file.prr [output] [--format html|markdown]`
/// (noti [--akriti], নথি [--আকৃতি]).
fn doc_cmd(args: &[String], lang: Lang) -> i32 {
    let usage = msg(
        lang,
        "usage: pirbaba doc file.prr [output] [--format html|markdown]\n       pirbaba header file.prr [output.h] (FFI C header; build [--link <obj>] [--obj])",
        "byabohar: pirbaba noti file.prr [output] [--akriti html|markdown]",
        "ব্যবহার: pirbaba নথি file.prr [output] [--আকৃতি html|markdown]",
    );
    let mut path: Option<&str> = None;
    let mut outpath: Option<&str> = None;
    let mut format: Option<bool> = None; // true = html
    let mut i = 0;
    while i < args.len() {
        let a = args[i].as_str();
        if matches!(a, "--format" | "--akriti" | "--আকৃতি") {
            if i + 1 >= args.len() {
                eprintln!(
                    "{}",
                    msg(
                        lang,
                        "usage: pirbaba doc file.prr [output] [--format html|markdown]\n       pirbaba header file.prr [output.h] (FFI C header; build [--link <obj>] [--obj])",
                        "byabohar: pirbaba noti file.prr [output] [--akriti html|markdown]\n       pirbaba shironam file.prr [output.h] (FFI C shironam; banao [--linko <obj>] [--bostu])",
                        "ব্যবহার: pirbaba নথি file.prr [output] [--আকৃতি html|markdown]\n       pirbaba শিরোনাম file.prr [output.h] (FFI C শিরোনাম; বানাও [--লিংক <obj>] [--বস্তু])",
                    )
                );
                return 1;
            }
            match args[i + 1].as_str() {
                "html" => format = Some(true),
                "markdown" | "md" => format = Some(false),
                _ => {
                    eprintln!(
                        "{}",
                        msg(
                            lang,
                            "error: format must be html or markdown",
                            "bhul: akriti html ba markdown hote hobe",
                            "ভুল: আকৃতি html বা markdown হতে হবে",
                        )
                    );
                    return 1;
                }
            }
            i += 2;
        } else if path.is_none() {
            path = Some(a);
            i += 1;
        } else if outpath.is_none() {
            outpath = Some(a);
            i += 1;
        } else {
            eprintln!("{usage}");
            return 1;
        }
    }
    let Some(path) = path else {
        eprintln!("{usage}");
        return 1;
    };
    let html = format.unwrap_or_else(|| outpath.is_some_and(|o| o.ends_with(".html")));
    let Some(src) = read_tool_file(path, lang) else {
        return 1;
    };
    let toks = scan_tokens(&src);
    let items = collect_items(&src, &toks, 2);
    // module doc: leading //! lines
    let mut mod_end = 0usize;
    let mut mi = 0usize;
    while mi < src.len() {
        let mut lend = mi;
        while lend < src.len() && src[lend] != b'\n' {
            lend += 1;
        }
        if mi + 2 < lend && &src[mi..mi + 3] == b"//!" {
            mod_end = lend + 1;
            mi = lend + 1;
        } else {
            break;
        }
    }
    let mut out = String::new();
    let title = msg(lang, "Documentation", "Nothi", "নথি");
    if html {
        out.push_str(&format!(
            "<!DOCTYPE html>\n<html lang=\"{}\">\n<head><meta charset=\"utf-8\"><title>{path} - {title}</title><style>body{{font-family:sans-serif;max-width:52em;margin:2em auto;padding:0 1em}}pre{{background:#f4f4f4;padding:1em;overflow-x:auto}}code{{font-family:monospace}}</style></head>\n<body>\n<h1>{path}</h1>\n",
            if lang == Lang::En { "en" } else { "bn" }
        ));
        if mod_end > 0 {
            doc_lines(&src, 0, mod_end, true, &mut out);
        }
    } else {
        out.push_str(&format!("# {path} - {title}\n\n"));
        if mod_end > 0 {
            doc_lines(&src, 0, mod_end, false, &mut out);
            out.push('\n');
        }
    }
    for item in &items {
        let name = String::from_utf8_lossy(&src[item.name_off..item.name_off + item.name_len]);
        let doc = doc_above(&src, item.sig_start);
        if html {
            out.push_str(&format!(
                "<h2>{name} <small>({})</small></h2>\n<pre><code>",
                doc_kind_label(lang, item.kind)
            ));
            doc_escaped(
                &src,
                item.sig_start,
                item.sig_end - item.sig_start,
                true,
                &mut out,
            );
            out.push_str("</code></pre>\n");
            if let Some((off, len)) = doc {
                doc_lines(&src, off, len, true, &mut out);
            }
        } else {
            out.push_str(&format!(
                "## {name} ({})\n\n```pirbaba\n",
                doc_kind_label(lang, item.kind)
            ));
            doc_escaped(
                &src,
                item.sig_start,
                item.sig_end - item.sig_start,
                false,
                &mut out,
            );
            out.push_str("\n```\n\n");
            if let Some((off, len)) = doc {
                doc_lines(&src, off, len, false, &mut out);
                out.push('\n');
            }
        }
    }
    if html {
        out.push_str("</body>\n</html>\n");
    }
    match outpath {
        None => {
            print!("{out}");
            0
        }
        Some(outpath) => match std::fs::write(outpath, &out) {
            Ok(()) => {
                println!(
                    "{}{outpath}",
                    msg(
                        lang,
                        "doc: wrote ",
                        "noti: lekha hoyeche ",
                        "নথি: লেখা হয়েছে "
                    )
                );
                0
            }
            Err(_) => {
                eprintln!(
                    "{}",
                    msg(
                        lang,
                        "error: cannot write output",
                        "bhul: output lekha jay na",
                        "ভুল: আউটপুট লেখা যায় না",
                    )
                );
                1
            }
        },
    }
}

// ---- header: textual FFI C header generation (compiler/cli.prr)

struct Hdr<'a> {
    src: &'a [u8],
    pos: usize,
}

impl Hdr<'_> {
    fn skip(&mut self) {
        loop {
            while self.pos < self.src.len()
                && matches!(self.src[self.pos], b' ' | b'\t' | b'\n' | b'\r')
            {
                self.pos += 1;
            }
            if self.pos + 1 < self.src.len()
                && self.src[self.pos] == b'/'
                && self.src[self.pos + 1] == b'/'
            {
                while self.pos < self.src.len() && self.src[self.pos] != b'\n' {
                    self.pos += 1;
                }
                continue;
            }
            break;
        }
    }
    fn peek(&mut self) -> u8 {
        self.skip();
        self.src.get(self.pos).copied().unwrap_or(0)
    }
    /// Returns (offset, len) of the identifier at the cursor.
    fn ident(&mut self) -> (usize, usize) {
        self.skip();
        let off = self.pos;
        while self.pos < self.src.len() && tool_is_id(self.src[self.pos]) {
            self.pos += 1;
        }
        (off, self.pos - off)
    }
    fn kw(&self, off: usize, len: usize, en: &str, bl: &str, bn: &str) -> bool {
        let s = &self.src[off..off + len];
        s == en.as_bytes() || s == bl.as_bytes() || s == bn.as_bytes()
    }
    fn ty(&mut self, out: &mut String) -> Result<(), ()> {
        let c = self.peek();
        if c == b'(' {
            // LC2 unit return -> C void
            self.pos += 1;
            if self.peek() != b')' {
                return Err(());
            }
            self.pos += 1;
            out.push_str("void");
            return Ok(());
        }
        if c == b'&' {
            self.pos += 1;
            let (off, len) = self.ident();
            if self.kw(off, len, "str", "lekha", "লেখা") {
                out.push_str("struct pirbaba_str");
                return Ok(());
            }
            if self.kw(off, len, "mut", "bodlano", "বদলানো") {
                self.ty(out)?;
                out.push_str(" *");
                return Ok(());
            }
            if len == 0 {
                return Err(());
            }
            self.pos = off;
            self.ty(out)?;
            out.push_str(" const *");
            return Ok(());
        }
        if c == b'*' {
            self.pos += 1;
            let (off, len) = self.ident();
            if self.kw(off, len, "const", "sthir", "স্থির") {
                self.ty(out)?;
                out.push_str(" const *");
                return Ok(());
            }
            if self.kw(off, len, "mut", "bodlano", "বদলানো") {
                self.ty(out)?;
                out.push_str(" *");
                return Ok(());
            }
            return Err(());
        }
        let (off, len) = self.ident();
        let mapped = [
            (("i64", "songkhya", "সংখ্যা"), "int64_t"),
            (("bool", "bul", "বুল"), "_Bool"),
            (("f64", "doshomik64", "দশমিক৬৪"), "double"),
            (("f32", "doshomik32", "দশমিক৩২"), "float"),
            (("i8", "songkhya8", "সংখ্যা৮"), "int8_t"),
            (("i16", "songkhya16", "সংখ্যা১৬"), "int16_t"),
            (("i32", "songkhya32", "সংখ্যা৩২"), "int32_t"),
            (("u8", "osongkhya8", "অসংখ্যা৮"), "unsigned char"),
            (("u16", "osongkhya16", "অসংখ্যা১৬"), "uint16_t"),
            (("u32", "osongkhya32", "অসংখ্যা৩২"), "uint32_t"),
            (("u64", "osongkhya64", "অসংখ্যা৬৪"), "uint64_t"),
            (("usize", "akarsongkhya", "আকারসংখ্যা"), "size_t"),
            (("isize", "chinhoakarsongkhya", "চিহ্নআকারসংখ্যা"), "ptrdiff_t"),
            (("c_char", "c_akkhor", "সি_অক্ষর"), "char"),
            (("char", "akkhor", "অক্ষর"), "uint32_t"),
        ];
        for ((en, bl, bn), c_ty) in mapped {
            if self.kw(off, len, en, bl, bn) {
                out.push_str(c_ty);
                return Ok(());
            }
        }
        Err(())
    }
    fn skip_body(&mut self) {
        // cursor is at or before `{`; skip the balanced block
        let mut depth = 0i64;
        while self.pos < self.src.len() {
            let c = self.src[self.pos];
            if c == b'"' {
                self.pos += 1;
                while self.pos < self.src.len() {
                    let s = self.src[self.pos];
                    self.pos += 1;
                    if s == b'\\' && self.pos < self.src.len() {
                        self.pos += 1;
                    } else if s == b'"' {
                        break;
                    }
                }
                continue;
            }
            self.pos += 1;
            if c == b'{' {
                depth += 1;
            }
            if c == b'}' {
                depth -= 1;
                if depth == 0 {
                    break;
                }
            }
        }
    }
    /// LC3: optional `#[link_name = "sym"]` (all spellings);
    /// returns the symbol span when present.
    fn link_attr(&mut self) -> Result<Option<(usize, usize)>, ()> {
        if self.peek() != b'#' {
            return Ok(None);
        }
        self.pos += 1;
        if self.peek() != b'[' {
            return Err(());
        }
        self.pos += 1;
        let (off, len) = self.ident();
        if !self.kw(off, len, "link_name", "linko_nam", "লিংক_নাম") {
            return Err(());
        }
        if self.peek() != b'=' {
            return Err(());
        }
        self.pos += 1;
        self.skip();
        if self.src.get(self.pos) != Some(&b'"') {
            return Err(());
        }
        let ss = self.pos + 1;
        let mut se = ss;
        while se < self.src.len() && self.src[se] != b'"' {
            se += 1;
        }
        if se >= self.src.len() {
            return Err(());
        }
        self.pos = se + 1;
        if self.peek() != b']' {
            return Err(());
        }
        self.pos += 1;
        Ok(Some((ss, se - ss)))
    }
    /// LC5 fn(P..) -> R in param position: `R (*name)(P..)`.
    fn fn_ty(&mut self, out: &mut String, poff: usize, plen: usize) -> Result<(), ()> {
        if self.peek() != b'(' {
            return Err(());
        }
        self.pos += 1;
        let mut args = String::new();
        let mut first = true;
        if self.peek() == b')' {
            self.pos += 1;
        } else {
            loop {
                if !first {
                    args.push_str(", ");
                }
                first = false;
                self.ty(&mut args)?;
                if self.peek() == b',' {
                    self.pos += 1;
                }
                if self.peek() == b')' {
                    self.pos += 1;
                    break;
                }
                if self.pos >= self.src.len() {
                    return Err(());
                }
            }
        }
        let mut ret = String::new();
        if self.peek() == b'-' {
            self.pos += 1;
            if self.peek() != b'>' {
                return Err(());
            }
            self.pos += 1;
            self.ty(&mut ret)?;
        }
        if ret.is_empty() {
            ret.push_str("int64_t");
        }
        out.push_str(&ret);
        out.push_str(" (*");
        out.push_str(&String::from_utf8_lossy(&self.src[poff..poff + plen]));
        out.push_str(")(");
        if first {
            out.push_str("void");
        } else {
            out.push_str(&args);
        }
        out.push(')');
        Ok(())
    }
    /// One extern fn declaration -> C prototype (`hdr_decl`).
    fn decl(&mut self, out: &mut String) -> Result<(), ()> {
        let sym = self.link_attr()?;
        let (mut off, mut len) = self.ident();
        if self.kw(off, len, "unsafe", "onirapod", "অনিরাপদ") {
            (off, len) = self.ident();
        }
        // LC9 extern static -> `extern T sym;`
        if self.kw(off, len, "static", "sthayi", "স্থায়ী") {
            let (mut soff, mut slen) = self.ident();
            if self.kw(soff, slen, "mut", "bodlano", "বদলানো") {
                (soff, slen) = self.ident();
            }
            if slen == 0 || self.peek() != b':' {
                return Err(());
            }
            self.pos += 1;
            out.push_str("extern ");
            self.ty(out)?;
            out.push(' ');
            let (noff, nlen) = sym.unwrap_or((soff, slen));
            out.push_str(&String::from_utf8_lossy(&self.src[noff..noff + nlen]));
            out.push_str(";\n");
            if self.peek() != b';' {
                return Err(());
            }
            self.pos += 1;
            return Ok(());
        }
        if !self.kw(off, len, "fn", "kaj", "কাজ") {
            return Err(());
        }
        let (noff, nlen) = self.ident();
        if nlen == 0 || self.peek() != b'(' {
            return Err(());
        }
        self.pos += 1;
        let mut params = String::new();
        let mut first = true;
        if self.peek() == b')' {
            self.pos += 1;
        } else {
            loop {
                if !first {
                    params.push_str(", ");
                }
                first = false;
                // LC1 varargs tail
                if self.peek() == b'.' {
                    self.pos += 3;
                    params.push_str("...");
                    if self.peek() != b')' {
                        return Err(());
                    }
                    self.pos += 1;
                    break;
                }
                let (mut poff, mut plen) = self.ident();
                if self.kw(poff, plen, "mut", "bodlano", "বদলানো") {
                    (poff, plen) = self.ident();
                }
                if self.peek() != b':' {
                    return Err(());
                }
                self.pos += 1;
                self.skip();
                let save = self.pos;
                let (toff, tlen) = self.ident();
                if self.kw(toff, tlen, "fn", "kaj", "কাজ") {
                    self.fn_ty(&mut params, poff, plen)?;
                } else {
                    self.pos = save;
                    self.ty(&mut params)?;
                    params.push(' ');
                    params.push_str(&String::from_utf8_lossy(&self.src[poff..poff + plen]));
                }
                if self.peek() == b',' {
                    self.pos += 1;
                }
                if self.peek() == b')' {
                    self.pos += 1;
                    break;
                }
                if self.pos >= self.src.len() {
                    return Err(());
                }
            }
        }
        // return type goes before the name in C
        let mut ret = String::new();
        let mut retfn = false;
        if self.peek() == b'-' {
            self.pos += 1;
            if self.peek() != b'>' {
                return Err(());
            }
            self.pos += 1;
            self.skip();
            let save = self.pos;
            let (roff, rlen) = self.ident();
            if self.kw(roff, rlen, "fn", "kaj", "কাজ") {
                retfn = true;
                let (soff, slen) = sym.unwrap_or((noff, nlen));
                self.fn_ty(&mut ret, soff, slen)?;
            } else {
                self.pos = save;
                self.ty(&mut ret)?;
            }
        }
        if ret.is_empty() {
            ret.push_str("int64_t");
        }
        out.push_str(&ret);
        if !retfn {
            out.push(' ');
            let (soff, slen) = sym.unwrap_or((noff, nlen));
            out.push_str(&String::from_utf8_lossy(&self.src[soff..soff + slen]));
        }
        out.push('(');
        if first {
            out.push_str("void");
        } else {
            out.push_str(&params);
        }
        out.push_str(");\n");
        if self.peek() == b';' {
            self.pos += 1;
            return Ok(());
        }
        if self.peek() == b'{' {
            self.skip_body();
            return Ok(());
        }
        Err(())
    }
}

fn generate_header(src: &[u8]) -> (String, bool) {
    let mut out = String::from(
        "#ifndef PIRBABA_FFI_H\n#define PIRBABA_FFI_H\n#include <stdint.h>\n#include <stddef.h>\n#ifdef __cplusplus\nextern \"C\" {\n#endif\nstruct pirbaba_str { const char *ptr; int64_t len; };\n",
    );
    let mut hdr = Hdr { src, pos: 0 };
    let mut depth = 0i64;
    let mut ok = true;
    while hdr.pos < src.len() && ok {
        let c = hdr.peek();
        if c == 0 {
            break;
        }
        if c == b'{' {
            depth += 1;
            hdr.pos += 1;
            continue;
        }
        if c == b'}' {
            depth -= 1;
            hdr.pos += 1;
            continue;
        }
        if c == b'"' {
            hdr.pos += 1;
            while hdr.pos < src.len() {
                let s = src[hdr.pos];
                hdr.pos += 1;
                if s == b'\\' && hdr.pos < src.len() {
                    hdr.pos += 1;
                } else if s == b'"' {
                    break;
                }
            }
            continue;
        }
        if tool_is_id(c) {
            let (off, len) = hdr.ident();
            if depth == 0 && hdr.kw(off, len, "extern", "bahir", "বাহির") {
                // expect "C"
                hdr.skip();
                if src.get(hdr.pos..hdr.pos + 3) != Some(b"\"C\"".as_slice()) {
                    ok = false;
                    break;
                }
                hdr.pos += 3;
                if hdr.peek() == b'{' {
                    hdr.pos += 1;
                    loop {
                        if hdr.peek() == b'}' {
                            hdr.pos += 1;
                            break;
                        }
                        if hdr.peek() == 0 || hdr.decl(&mut out).is_err() {
                            ok = false;
                            break;
                        }
                    }
                } else if hdr.decl(&mut out).is_err() {
                    ok = false;
                }
            }
            continue;
        }
        hdr.pos += 1;
    }
    out.push_str("#ifdef __cplusplus\n}\n#endif\n#endif\n");
    (out, ok)
}

/// `pirbaba header file.prr [output.h]`
/// (shironam, শিরোনাম).
fn header_cmd(args: &[String], lang: Lang) -> i32 {
    if args.is_empty() {
        eprintln!(
            "{}",
            msg(
                lang,
                "error: header needs input.prr [output.h]",
                "bhul: shironam e input.prr [output.h] lagbe",
                "ভুল: শিরোনাম-এ input.prr [output.h] লাগবে",
            )
        );
        return 1;
    }
    let Some(src) = read_tool_file(&args[0], lang) else {
        return 1;
    };
    let (text, ok) = generate_header(&src);
    // Assembly writes the header even when a declaration is
    // rejected, then reports the error.
    let write_rc = match args.get(1) {
        Some(out) => std::fs::write(out, &text).map_err(|_| 1),
        None => {
            print!("{text}");
            Ok(())
        }
    };
    if write_rc.is_err() {
        return 1;
    }
    if !ok {
        eprintln!(
            "{}",
            msg(
                lang,
                "error: FFI header: extern \"C\" needs scalar/pointer/&str types (no struct-by-value/other ABI)",
                "bhul: FFI shironam: bahir \"C\" te scalar/pointer/&lekha type lagbe (kathamo-man/onno ABI noy)",
                "ভুল: FFI শিরোনাম: বাহির \"C\"-তে স্কেলার/পয়েন্টার/&লেখা টাইপ লাগবে (কাঠামো-মান/অন্য ABI নয়)",
            )
        );
        return 1;
    }
    0
}

/// `pirbaba miri file.prr` (মিরি): UB-check interpreter.
/// Assembly interprets a documented subset and reports UB
/// with exit 101, syntax/unsupported/missing-main with exit
/// 1, and a clean run with exit 0 plus the ok line. The Rust
/// version runs the full checked program through the
/// interpreter (a superset: modules splice, more constructs
/// run) and maps traps the same way; trap positions are not
/// available from the interpreter, so diagnostics name the
/// trap without line:col (documented limit).
fn miri_cmd(args: &[String], lang: Lang) -> i32 {
    if args.is_empty() {
        eprintln!(
            "{}",
            msg(
                lang,
                "error: miri needs a file: pirbaba miri file.prr",
                "bhul: miri te file lagbe: pirbaba miri file.prr",
                "ভুল: মিরিতে ফাইল লাগবে: pirbaba মিরি file.prr",
            )
        );
        return 1;
    }
    let path = &args[0];
    if std::fs::metadata(path).is_err() {
        eprintln!(
            "{}",
            msg(
                lang,
                "error: cannot read file for miri",
                "bhul: miri file pora jayni",
                "ভুল: মিরির ফাইল পড়া যায়নি",
            )
        );
        return 1;
    }
    let prog = match pirbaba::check_file(Path::new(path)) {
        Ok(p) => p,
        Err(diags) => {
            for d in &diags {
                eprintln!("{path}: {d}");
            }
            return 1;
        }
    };
    let result = pirbaba::interp::run(&prog);
    print!("{}", result.stdout);
    if let Some(trap) = result.trap {
        let unsupported = trap.contains("not modelled")
            || trap.contains("no main")
            || trap.contains("unknown")
            || trap.contains("step limit");
        eprintln!(
            "{}",
            msg(
                lang,
                &format!(
                    "miri: {}: {trap}",
                    if unsupported {
                        "unsupported"
                    } else {
                        "undefined behaviour"
                    }
                ),
                &format!(
                    "miri: {}: {trap}",
                    if unsupported {
                        "somorthito noy"
                    } else {
                        "undefined behaviour"
                    }
                ),
                &format!(
                    "মিরি: {}: {trap}",
                    if unsupported {
                        "সমর্থিত নয়"
                    } else {
                        "undefined behaviour"
                    }
                ),
            )
        );
        return if unsupported { 1 } else { 101 };
    }
    println!(
        "{}",
        msg(
            lang,
            &format!("miri: ok (main returned {})", result.exit_code),
            &format!("miri: thik ache (mul {} ferot diyeche)", result.exit_code),
            &format!("মিরি: ঠিক আছে (মূল {} ফেরত দিয়েছে)", result.exit_code),
        )
    );
    0
}

// ---- registry + lsp dispatch (cli_hooks)

fn registry_command(word: &str) -> Option<(RegistryCommand, Lang)> {
    use RegistryCommand as R;
    let (cmd, lang) = match word {
        "add" => (R::Add, Lang::En),
        "jog" => (R::Add, Lang::Banglish),
        "যোগ" => (R::Add, Lang::Bn),
        "fetch" => (R::Fetch, Lang::En),
        "ano" => (R::Fetch, Lang::Banglish),
        "আনো" => (R::Fetch, Lang::Bn),
        "publish" => (R::Publish, Lang::En),
        "prokash" => (R::Publish, Lang::Banglish),
        "প্রকাশ" => (R::Publish, Lang::Bn),
        "update" => (R::Update, Lang::En),
        "halnagad" => (R::Update, Lang::Banglish),
        "হালনাগাদ" => (R::Update, Lang::Bn),
        "yank" => (R::Yank, Lang::En),
        "batil" => (R::Yank, Lang::Banglish),
        "বাতিল" => (R::Yank, Lang::Bn),
        "unyank" => (R::Unyank, Lang::En),
        "batil_tolo" => (R::Unyank, Lang::Banglish),
        "বাতিল_তোলো" => (R::Unyank, Lang::Bn),
        "owners" => (R::Owners, Lang::En),
        "malik" => (R::Owners, Lang::Banglish),
        "মালিক" => (R::Owners, Lang::Bn),
        "inspect" => (R::Inspect, Lang::En),
        "dekho" => (R::Inspect, Lang::Banglish),
        "দেখো" => (R::Inspect, Lang::Bn),
        "extract" => (R::Extract, Lang::En),
        "ber_koro" => (R::Extract, Lang::Banglish),
        "বের_করো" => (R::Extract, Lang::Bn),
        "keygen" => (R::Keygen, Lang::En),
        "chabi_banao" => (R::Keygen, Lang::Banglish),
        "চাবি_বানাও" => (R::Keygen, Lang::Bn),
        "search" => (R::Search, Lang::En),
        "khojo" => (R::Search, Lang::Banglish),
        "খোঁজো" => (R::Search, Lang::Bn),
        "info" => (R::Info, Lang::En),
        "tottho" => (R::Info, Lang::Banglish),
        "তথ্য" => (R::Info, Lang::Bn),
        _ => return None,
    };
    Some((cmd, lang))
}

/// Registry command line: validated exactly like assembly
/// `reg_cmd` (flag spellings, missing-value and usage errors,
/// exit 1), then dispatched to the registry seat's hook.
fn registry_cmd(cmd: RegistryCommand, args: &[String], lang: Lang) -> i32 {
    let mut req = RegistryRequest {
        command: cmd,
        lang: lang.hook(),
        positionals: Vec::new(),
        registry: None,
        sign_key: None,
        sign_seed: None,
        verify_pubkey: None,
        token: None,
        user: None,
        add_owner: None,
        remove_owner: None,
        prebuilt: false,
        prebuilt_policy: None,
        manifest: Manifest::load(),
    };
    // (spellings, error en/bl/bn, slot)
    let mut i = 0;
    while i < args.len() {
        let a = args[i].as_str();
        let slot: Option<(&str, &str, &str, u8)> = match a {
            "--registry" | "--bhandar" | "--ভাণ্ডার" => Some((
                "error: --registry needs a path or http(s) url",
                "bhul: --bhandar-e path ba http(s) url lagbe",
                "ভুল: --ভাণ্ডার-এ পাথ বা http(s) url লাগবে",
                0,
            )),
            "--sign-key" | "--shakkhor_chabi" | "--স্বাক্ষর_চাবি" => {
                Some((
                    "error: --sign-key needs a key",
                    "bhul: --shakkhor_chabi-te chabi lagbe",
                    "ভুল: --স্বাক্ষর_চাবি-তে চাবি লাগবে",
                    1,
                ))
            }
            "--token" | "--gopon_chinho" | "--টোকেন" => Some((
                "error: --token needs a token",
                "bhul: --gopon_chinho-te token lagbe",
                "ভুল: --টোকেন-এ টোকেন লাগবে",
                2,
            )),
            "--user" | "--byaboharkari" | "--ব্যবহারকারী" => Some((
                "error: --user needs a user name",
                "bhul: --byaboharkari-te naam lagbe",
                "ভুল: --ব্যবহারকারী-তে নাম লাগবে",
                3,
            )),
            "--add-owner" | "--malik_jog" | "--মালিক_যোগ" => Some((
                "error: --add-owner needs a user name",
                "bhul: --malik_jog-e naam lagbe",
                "ভুল: --মালিক_যোগ-এ নাম লাগবে",
                4,
            )),
            "--remove-owner" | "--malik_bad" | "--মালিক_বাদ" => Some((
                "error: --remove-owner needs a user name",
                "bhul: --malik_bad-e naam lagbe",
                "ভুল: --মালিক_বাদ-এ নাম লাগবে",
                5,
            )),
            "--sign-seed" | "--shakkhor_bij" | "--স্বাক্ষর_বীজ" => Some((
                "error: --sign-seed needs a hex seed",
                "bhul: --shakkhor_bij-te bij lagbe",
                "ভুল: --স্বাক্ষর_বীজ-তে বীজ লাগবে",
                6,
            )),
            "--verify-pubkey" | "--jachai_chabi" | "--যাচাই_চাবি" => Some((
                "error: --verify-pubkey needs a hex pubkey",
                "bhul: --jachai_chabi-te chabi lagbe",
                "ভুল: --যাচাই_চাবি-তে চাবি লাগবে",
                7,
            )),
            _ => None,
        };
        if let Some((en, bl, bn, which)) = slot {
            if i + 1 >= args.len() {
                eprintln!("{}", msg(lang, en, bl, bn));
                return 1;
            }
            let value = args[i + 1].clone();
            match which {
                0 => req.registry = Some(value),
                1 => req.sign_key = Some(value),
                2 => req.token = Some(value),
                3 => req.user = Some(value),
                4 => req.add_owner = Some(value),
                5 => req.remove_owner = Some(value),
                6 => req.sign_seed = Some(value),
                _ => req.verify_pubkey = Some(value),
            }
            i += 2;
            continue;
        }
        if matches!(a, "--prebuilt" | "--age_toiri" | "--আগে_তৈরি") {
            req.prebuilt = true;
            i += 1;
            continue;
        }
        if let Some(policy) = PrebuiltPolicy::parse(a) {
            req.prebuilt_policy = Some(policy);
            i += 1;
            continue;
        }
        if a.starts_with("--") {
            eprintln!(
                "{}",
                msg(
                    lang,
                    "error: unknown flag",
                    "bhul: ojana flag",
                    "ভুল: অজানা ফ্ল্যাগ",
                )
            );
            return 1;
        }
        req.positionals.push(a.to_string());
        i += 1;
    }
    // Usage errors for commands that need a spec (assembly).
    let usage: Option<(&str, &str, &str)> = match cmd {
        RegistryCommand::Add => Some((
            "usage: pirbaba add <name>[@<req>] [--registry <path>]",
            "byabohar: pirbaba jog <naam>[@<req>] [--bhandar <path>]",
            "ব্যবহার: pirbaba যোগ <নাম>[@<req>] [--ভাণ্ডার <পাথ>]",
        )),
        RegistryCommand::Inspect => Some((
            "usage: pirbaba inspect <file.prlib>",
            "byabohar: pirbaba dekho <file.prlib>",
            "ব্যবহার: pirbaba দেখো <file.prlib>",
        )),
        RegistryCommand::Extract => Some((
            "usage: pirbaba extract <file.prlib> [out]",
            "byabohar: pirbaba ber_koro <file.prlib> [out]",
            "ব্যবহার: pirbaba বের_করো <file.prlib> [out]",
        )),
        RegistryCommand::Yank => Some((
            "usage: pirbaba yank <name>@<version> [--registry <path|url>]",
            "byabohar: pirbaba batil <naam>@<version> [--bhandar <path|url>]",
            "ব্যবহার: pirbaba বাতিল <নাম>@<সংস্করণ> [--ভাণ্ডার <পাথ|url>]",
        )),
        RegistryCommand::Unyank => Some((
            "usage: pirbaba unyank <name>@<version> [--registry <path|url>]",
            "byabohar: pirbaba batil_tolo <naam>@<version> [--bhandar <path|url>]",
            "ব্যবহার: pirbaba বাতিল_তোলো <নাম>@<সংস্করণ> [--ভাণ্ডার <পাথ|url>]",
        )),
        RegistryCommand::Search => Some((
            "usage: pirbaba search <query> [--registry <path|url>]",
            "byabohar: pirbaba khojo <query> [--bhandar <path|url>]",
            "ব্যবহার: pirbaba খোঁজো <কোয়েরি> [--ভাণ্ডার <পাথ|url>]",
        )),
        RegistryCommand::Info => Some((
            "usage: pirbaba info <name> [--registry <path|url>]",
            "byabohar: pirbaba tottho <naam> [--bhandar <path|url>]",
            "ব্যবহার: pirbaba তথ্য <নাম> [--ভাণ্ডার <পাথ|url>]",
        )),
        RegistryCommand::Owners => Some((
            "usage: pirbaba owners <name> [--add-owner <user>] [--remove-owner <user>] [--registry <path|url>]",
            "byabohar: pirbaba malik <naam> [--malik_jog <byaboharkari>] [--malik_bad <byaboharkari>] [--bhandar <path|url>]",
            "ব্যবহার: pirbaba মালিক <নাম> [--মালিক_যোগ <ব্যবহারকারী>] [--মালিক_বাদ <ব্যবহারকারী>] [--ভাণ্ডার <পাথ|url>]",
        )),
        _ => None,
    };
    if let Some((en, bl, bn)) = usage {
        if req.positionals.is_empty() {
            eprintln!("{}", msg(lang, en, bl, bn));
            return 1;
        }
    }
    if let Some(code) = dispatch_registry(&req) {
        return code;
    }
    not_yet(
        lang,
        &format!("registry command `{}`", cmd.name()),
        &format!("registry command `{}`", cmd.name()),
        &format!("registry কমান্ড `{}`", cmd.name()),
        "pirbaba::cli_hooks::dispatch_registry",
    )
}

/// `pirbaba lsp` (language-server / bhasha-server /
/// ভাষা-সার্ভার): dispatched to the LSP seat's hook.
fn lsp_cmd(args: &[String], lang: Lang) -> i32 {
    if let Some(code) = dispatch_lsp(lang.hook(), args) {
        return code;
    }
    not_yet(
        lang,
        "lsp server",
        "lsp server",
        "lsp সার্ভার",
        "pirbaba::cli_hooks::dispatch_lsp",
    )
}

/// Legacy formatter (compiler/cli.prr `cli_fmt`), ported
/// byte-for-byte: trim trailing space/tab/CR, collapse blank
/// runs to one (none leading), reindent 2 spaces per brace
/// depth (leading `}` dedents, clamp 0..32), verbatim inside
/// strings/block comments, brace counting ignores strings and
/// `//` comments.
fn format_source(src: &[u8]) -> Vec<u8> {
    let len = src.len();
    let mut out: Vec<u8> = Vec::new();
    let mut i = 0usize;
    let mut blank_run = 0i64;
    let mut depth = 0i64;
    let mut in_str = false;
    let mut esc = false;
    let mut in_block = false;
    while i < len {
        let line_start = i;
        let mut lend = line_start;
        while lend < len && src[lend] != b'\n' {
            lend += 1;
        }
        let mut trim = lend;
        while trim > line_start && matches!(src[trim - 1], b' ' | b'\t' | b'\r') {
            trim -= 1;
        }
        if trim == line_start {
            if in_str {
                out.push(b'\n');
            } else if !in_block {
                blank_run += 1;
                if blank_run <= 1 && !out.is_empty() {
                    out.push(b'\n');
                }
            }
        } else {
            blank_run = 0;
            let mut first = line_start;
            while first < trim && matches!(src[first], b' ' | b'\t') {
                first += 1;
            }
            let mut eff = depth;
            if !in_str && !in_block {
                let mut lp = first;
                while lp < trim {
                    match src[lp] {
                        b'}' => {
                            eff -= 1;
                            lp += 1;
                        }
                        b' ' | b'\t' => lp += 1,
                        _ => break,
                    }
                }
            }
            eff = eff.clamp(0, 32);
            if !in_str && !in_block {
                out.extend(std::iter::repeat_n(b' ', (eff * 2) as usize));
                out.extend_from_slice(&src[first..trim]);
            } else {
                out.extend_from_slice(&src[line_start..lend]);
            }
            out.push(b'\n');
            let mut k = line_start;
            let mut comment = false;
            while k < lend {
                let ch = src[k];
                if in_block {
                    if ch == b'*' && k + 1 < lend && src[k + 1] == b'/' {
                        in_block = false;
                        k += 1;
                    }
                } else if !comment {
                    if in_str {
                        if esc {
                            esc = false;
                        } else if ch == b'\\' {
                            esc = true;
                        } else if ch == b'"' {
                            in_str = false;
                        }
                    } else {
                        if ch == b'"' {
                            in_str = true;
                            esc = false;
                        }
                        if ch == b'/' && k + 1 < lend && src[k + 1] == b'/' {
                            comment = true;
                        }
                        if ch == b'/' && k + 1 < lend && src[k + 1] == b'*' {
                            in_block = true;
                            k += 1;
                        }
                        if !comment {
                            if ch == b'{' {
                                depth += 1;
                            }
                            if ch == b'}' {
                                depth -= 1;
                                if depth < 0 {
                                    depth = 0;
                                }
                            }
                        }
                    }
                }
                k += 1;
            }
        }
        i = lend + 1;
    }
    out
}

/// `pirbaba fmt [--check|--write] file.prr` (sajao [--jachai|
/// --lekho], সাজাও [--যাচাই|--লেখো]); default stdout.
fn fmt_cmd(args: &[String], lang: Lang) -> i32 {
    let usage = msg(
        lang,
        "usage: pirbaba fmt [--check|--write] file.prr",
        "byabohar: pirbaba sajao [--jachai|--lekho] file.prr",
        "ব্যবহার: pirbaba সাজাও [--যাচাই|--লেখো] file.prr",
    );
    if args.is_empty() {
        eprintln!("{usage}");
        return 1;
    }
    let (mode, file) = match args[0].as_str() {
        "--check" | "--jachai" | "--যাচাই" => {
            if args.len() < 2 {
                return 1;
            }
            ("check", &args[1])
        }
        "--write" | "--lekho" | "--লেখো" => {
            if args.len() < 2 {
                return 1;
            }
            ("write", &args[1])
        }
        _ => ("stdout", &args[0]),
    };
    let src = match std::fs::read(file) {
        Ok(s) => s,
        Err(_) => {
            eprintln!(
                "{}",
                msg(
                    lang,
                    "error: cannot read file",
                    "bhul: file pora jay na",
                    "ভুল: ফাইল পড়া যায় না",
                )
            );
            return 1;
        }
    };
    if src.len() >= 2_000_000 {
        eprintln!(
            "{}",
            msg(
                lang,
                "fmt: file too large",
                "sajao: file onek boro",
                "সাজাও: ফাইল অনেক বড়",
            )
        );
        return 1;
    }
    let formatted = format_source(&src);
    match mode {
        "check" => {
            if formatted != src {
                eprintln!(
                    "{}",
                    msg(
                        lang,
                        "fmt: needs formatting",
                        "sajao: sajano dorkar",
                        "সাজাও: সাজানো দরকার",
                    )
                );
                1
            } else {
                0
            }
        }
        "write" => match std::fs::write(file, &formatted) {
            Ok(()) => 0,
            Err(_) => 1,
        },
        _ => {
            use std::io::Write;
            let mut stdout = std::io::stdout().lock();
            if stdout.write_all(&formatted).is_err() {
                return 1;
            }
            0
        }
    }
}

const COMP_COMMANDS: &str = "build run test check fmt lint doc header miri lsp language-server add fetch publish update yank unyank inspect extract keygen search info owners version help completions banao chalao porikkha jachai sajao poramorsho noti shironam bhasha-server jog ano prokash halnagad batil batil_tolo dekho ber_koro chabi_banao khojo tottho malik shongskoron sahajjo puron বানাও চালাও পরীক্ষা যাচাই সাজাও পরামর্শ নথি শিরোনাম মিরি ভাষা-সার্ভার যোগ আনো প্রকাশ হালনাগাদ বাতিল বাতিল_তোলো দেখো বের_করো চাবি_বানাও খোঁজো তথ্য মালিক সংস্করণ সাহায্য পূরণ";
const COMP_FLAGS: &str = "--target --target-lib --debug --no-cache --check --write --deny-warnings --format --link --obj --registry --prebuilt --prebuilt=auto --prebuilt=always --prebuilt=never --sign-key --sign-seed --verify-pubkey --token --user --add-owner --remove-owner --borrow-cert --help -h --version -V --lokkho --lokkho-lib --dibag --cache-chhara --jachai --lekho --bhandar --age_toiri --age_toiri=nije --age_toiri=shobshomoy --age_toiri=kokhono_na --shakkhor_chabi --shakkhor_bij --jachai_chabi --gopon_chinho --byaboharkari --malik_jog --malik_bad --লক্ষ্য --লক্ষ্য-লিব --ডিবাগ --ক্যাশ-ছাড়া --যাচাই --লেখো --ভাণ্ডার --আগে_তৈরি --স্বাক্ষর_চাবি --স্বাক্ষর_বীজ --যাচাই_চাবি --টোকেন --ব্যবহারকারী --মালিক_যোগ --মালিক_বাদ --ধার-স্বাক্ষর";

/// Completion script for shell 0 bash, 1 zsh, 2 fish; templates
/// copied from compiler/completions.prr `comp_script`.
fn comp_script(shell: usize) -> String {
    let cmds = COMP_COMMANDS;
    let flags = COMP_FLAGS;
    match shell {
        0 => format!(
            "# pirbaba bash completion (generated by: pirbaba completions bash)\n\
             _pirbaba() {{\n  local cur prev\n\
             \x20 cur=\"${{COMP_WORDS[COMP_CWORD]}}\"\n  prev=\"${{COMP_WORDS[COMP_CWORD-1]}}\"\n\
             \x20 local commands=\"{cmds}\"\n  local flags=\"{flags}\"\n  case \"$prev\" in\n\
             \x20   --target|--lokkho|--লক্ষ্য|--target-lib|--lokkho-lib|--লক্ষ্য-লিব)\n\
             \x20     COMPREPLY=( $(compgen -W \"arm64 aarch64 wasm webassembly windows win64 pe macos darwin mach-o\" -- \"$cur\") ); return ;;\n\
             \x20   completions|puron|পূরণ)\n\
             \x20     COMPREPLY=( $(compgen -W \"bash zsh fish install bosao বসাও\" -- \"$cur\") ); return ;;\n\
             \x20   install|bosao|বসাও)\n\
             \x20     COMPREPLY=( $(compgen -W \"bash zsh fish all sob সব\" -- \"$cur\") ); return ;;\n\
             \x20   --format|--akriti|--আকৃতি)\n\
             \x20     COMPREPLY=( $(compgen -W \"html markdown\" -- \"$cur\") ); return ;;\n\
             \x20 esac\n  if [ \"$COMP_CWORD\" -eq 1 ]; then\n\
             \x20   COMPREPLY=( $(compgen -W \"$commands\" -- \"$cur\") $(compgen -f -- \"$cur\") )\n    return\n  fi\n\
             \x20 case \"$cur\" in\n    -*) COMPREPLY=( $(compgen -W \"$flags\" -- \"$cur\") ); return ;;\n  esac\n\
             \x20 COMPREPLY=( $(compgen -f -- \"$cur\") )\n}}\ncomplete -F _pirbaba pirbaba\n"
        ),
        1 => format!(
            "#compdef pirbaba\n# pirbaba zsh completion (generated by: pirbaba completions zsh)\n\
             _pirbaba() {{\n  local -a commands flags\n  commands=({cmds})\n  flags=({flags})\n\
             \x20 case \"${{words[CURRENT-1]}}\" in\n\
             \x20   --target|--lokkho|--লক্ষ্য|--target-lib|--lokkho-lib|--লক্ষ্য-লিব)\n\
             \x20     compadd arm64 aarch64 wasm webassembly windows win64 pe macos darwin mach-o; return ;;\n\
             \x20   completions|puron|পূরণ)\n      compadd bash zsh fish install bosao বসাও; return ;;\n\
             \x20   install|bosao|বসাও)\n      compadd bash zsh fish all sob সব; return ;;\n\
             \x20   --format|--akriti|--আকৃতি)\n      compadd html markdown; return ;;\n  esac\n\
             \x20 if (( CURRENT == 2 )); then\n    compadd -a commands\n    _files -g '*.prr'\n    return\n  fi\n\
             \x20 if [[ \"${{words[CURRENT]}}\" == -* ]]; then\n    compadd -a flags\n    return\n  fi\n  _files\n}}\n_pirbaba \"$@\"\n"
        ),
        _ => format!(
            "# pirbaba fish completion (generated by: pirbaba completions fish)\n\
             complete -c pirbaba -f -n \"__fish_use_subcommand\" -a \"{cmds}\"\n\
             complete -c pirbaba -f -n \"__fish_seen_subcommand_from completions puron পূরণ\" -a \"bash zsh fish install bosao বসাও\"\n\
             complete -c pirbaba -f -n \"__fish_seen_subcommand_from install bosao বসাও\" -a \"bash zsh fish all sob সব\"\n\
             complete -c pirbaba -f -l target -l lokkho -l লক্ষ্য -l target-lib -l lokkho-lib -l লক্ষ্য-লিব -r -a \"arm64 aarch64 wasm webassembly windows win64 pe macos darwin mach-o\"\n\
             complete -c pirbaba -f -l format -l akriti -l আকৃতি -r -a \"html markdown\"\n\
             complete -c pirbaba -f -l debug -l dibag -l ডিবাগ -l no-cache -l cache-chhara -l ক্যাশ-ছাড়া -l check -l jachai -l যাচাই -l write -l lekho -l লেখো -l obj -l help -l version\n\
             complete -c pirbaba -l link -l registry -l bhandar -l ভাণ্ডার -l token -l user -l sign-key -l sign-seed -l verify-pubkey -r -F\n\
             complete -c pirbaba -a \"(__fish_complete_suffix .prr)\"\n"
        ),
    }
}

fn comp_install_one(lang: Lang, shell: usize, home: &Path) -> i32 {
    let rel = match shell {
        0 => ".local/share/bash-completion/completions/pirbaba",
        1 => ".local/share/zsh/site-functions/_pirbaba",
        _ => ".config/fish/completions/pirbaba.fish",
    };
    let path = home.join(rel);
    if let Some(parent) = path.parent() {
        let _ = std::fs::create_dir_all(parent);
    }
    if std::fs::write(&path, comp_script(shell)).is_err() {
        eprintln!(
            "{}{}",
            msg(
                lang,
                "error: cannot write completion file: ",
                "bhul: completion file lekha jay na: ",
                "ভুল: কমপ্লিশন ফাইল লেখা যায় না: ",
            ),
            path.display()
        );
        return 1;
    }
    let rc: Option<(&str, &str)> = match shell {
        0 => Some((
            ".bashrc",
            "# pirbaba completion\n[ -f \"$HOME/.local/share/bash-completion/completions/pirbaba\" ] && source \"$HOME/.local/share/bash-completion/completions/pirbaba\"\n",
        )),
        1 => Some((
            ".zshrc",
            "# pirbaba completion\nfpath=(\"$HOME/.local/share/zsh/site-functions\" $fpath)\nautoload -Uz compinit && compinit\n",
        )),
        _ => None,
    };
    if let Some((rc_name, block)) = rc {
        let rc_path = home.join(rc_name);
        let existing = std::fs::read_to_string(&rc_path).unwrap_or_default();
        if !existing.contains("# pirbaba completion") {
            use std::io::Write;
            let mut text = existing;
            if !text.is_empty() && !text.ends_with('\n') {
                text.push('\n');
            }
            text.push_str(block);
            let write_rc = std::fs::OpenOptions::new()
                .write(true)
                .create(true)
                .truncate(true)
                .open(&rc_path)
                .and_then(|mut f| f.write_all(text.as_bytes()));
            if write_rc.is_err() {
                return 1;
            }
        }
    }
    println!(
        "{}{}",
        msg(lang, "installed: ", "bosano holo: ", "বসানো হলো: "),
        path.display()
    );
    match shell {
        0 => println!(
            "{}",
            msg(
                lang,
                "open a new terminal, or run: source ~/.bashrc  (then: pirbaba <Tab>)",
                "notun terminal kholo, ba chalao: source ~/.bashrc  (tarpor: pirbaba <Tab>)",
                "নতুন টার্মিনাল খোলো, বা চালাও: source ~/.bashrc  (তারপর: pirbaba <Tab>)",
            )
        ),
        1 => println!(
            "{}",
            msg(
                lang,
                "open a new terminal, or run: source ~/.zshrc  (then: pirbaba <Tab>)",
                "notun terminal kholo, ba chalao: source ~/.zshrc  (tarpor: pirbaba <Tab>)",
                "নতুন টার্মিনাল খোলো, বা চালাও: source ~/.zshrc  (তারপর: pirbaba <Tab>)",
            )
        ),
        _ => println!(
            "{}",
            msg(
                lang,
                "fish loads it automatically in a new terminal  (then: pirbaba <Tab>)",
                "fish notun terminal-e nijei load kore  (tarpor: pirbaba <Tab>)",
                "fish নতুন টার্মিনালে নিজেই লোড করে  (তারপর: pirbaba <Tab>)",
            )
        ),
    }
    0
}

/// `pirbaba completions bash|zsh|fish`,
/// `pirbaba completions install [bash|zsh|fish|all]`
/// (puron/bosao/sob, পূরণ/বসাও/সব).
fn completions_cmd(args: &[String], lang: Lang) -> i32 {
    let usage = msg(
        lang,
        "usage: pirbaba completions bash|zsh|fish\n       pirbaba completions install [bash|zsh|fish|all]",
        "byabohar: pirbaba puron bash|zsh|fish\n       pirbaba puron bosao [bash|zsh|fish|sob]",
        "ব্যবহার: pirbaba পূরণ bash|zsh|fish\n       pirbaba পূরণ বসাও [bash|zsh|fish|সব]",
    );
    if args.is_empty() {
        eprintln!("{usage}");
        return 1;
    }
    let shell_of = |s: &str| match s {
        "bash" => Some(0usize),
        "zsh" => Some(1),
        "fish" => Some(2),
        _ => None,
    };
    if let Some(shell) = shell_of(&args[0]) {
        print!("{}", comp_script(shell));
        return 0;
    }
    if !matches!(args[0].as_str(), "install" | "bosao" | "বসাও") {
        eprintln!("{usage}");
        return 1;
    }
    let mut want: Option<usize> = None; // None = all three
    if args.len() >= 2 {
        match args[1].as_str() {
            "all" | "sob" | "সব" => {}
            other => match shell_of(other) {
                Some(s) => want = Some(s),
                None => {
                    eprintln!("{usage}");
                    return 1;
                }
            },
        }
    } else if let Ok(sh) = std::env::var("SHELL") {
        // Legacy order: zsh, then fish, then bash wins.
        if sh.contains("zsh") {
            want = Some(1);
        }
        if sh.contains("fish") {
            want = Some(2);
        }
        if sh.contains("bash") {
            want = Some(0);
        }
    }
    let home = match std::env::var("HOME") {
        Ok(h) if !h.is_empty() => PathBuf::from(h),
        _ => {
            eprintln!(
                "{}",
                msg(
                    lang,
                    "error: HOME is not set",
                    "bhul: HOME set nai",
                    "ভুল: HOME সেট নেই",
                )
            );
            return 1;
        }
    };
    match want {
        Some(shell) => comp_install_one(lang, shell, &home),
        None => {
            let mut rc = 0;
            for shell in 0..3 {
                if comp_install_one(lang, shell, &home) != 0 {
                    rc = 1;
                }
            }
            rc
        }
    }
}

struct Outcome {
    accepted: bool,
    exit_code: Option<i32>,
    signal: Option<i32>,
    stdout: String,
    note: String,
    timed_out: bool,
    panicked: bool,
}

impl Outcome {
    fn simple(accepted: bool, note: String) -> Self {
        Outcome {
            accepted,
            exit_code: None,
            signal: None,
            stdout: String::new(),
            note,
            timed_out: false,
            panicked: false,
        }
    }

    fn to_side(&self) -> pirbaba::fuzzgen::SideOutcome {
        pirbaba::fuzzgen::SideOutcome {
            accepted: self.accepted,
            exit_code: self.exit_code,
            signal: self.signal,
            stdout: self.stdout.clone(),
            timed_out: self.timed_out,
            panicked: self.panicked,
            note: self.note.clone(),
        }
    }
}

fn run_with_timeout(mut cmd: Command, secs: u64) -> Outcome {
    cmd.stdout(Stdio::piped()).stderr(Stdio::piped());
    let mut child = match cmd.spawn() {
        Ok(c) => c,
        Err(e) => return Outcome::simple(false, format!("spawn failed: {e}")),
    };
    // Drain both pipes on threads: reading only after exit deadlocks
    // against a child that fills the pipe buffer (chatty compiler
    // diagnostics, or a generated program printing in a loop).
    let out_thread = child.stdout.take().map(|mut so| {
        std::thread::spawn(move || {
            let mut buf = String::new();
            let _ = so.read_to_string(&mut buf);
            buf
        })
    });
    let err_thread = child.stderr.take().map(|mut se| {
        std::thread::spawn(move || {
            let mut buf = String::new();
            let _ = se.read_to_string(&mut buf);
            buf
        })
    });
    let start = Instant::now();
    let (status, timed_out) = loop {
        match child.try_wait() {
            Ok(Some(status)) => break (Some(status), false),
            Ok(None) => {
                if start.elapsed() > Duration::from_secs(secs) {
                    let _ = child.kill();
                    break (child.wait().ok(), true);
                }
                std::thread::sleep(Duration::from_millis(10));
            }
            Err(e) => return Outcome::simple(false, format!("wait failed: {e}")),
        }
    };
    let stdout = out_thread.and_then(|t| t.join().ok()).unwrap_or_default();
    let _stderr = err_thread.and_then(|t| t.join().ok()).unwrap_or_default();
    if timed_out {
        let mut o = Outcome::simple(false, format!("timeout after {secs}s"));
        o.timed_out = true;
        o.stdout = stdout;
        return o;
    }
    let status = match status {
        Some(s) => s,
        None => return Outcome::simple(false, "wait returned no status".to_string()),
    };
    #[cfg(unix)]
    let signal = {
        use std::os::unix::process::ExitStatusExt;
        status.signal()
    };
    #[cfg(not(unix))]
    let signal = None;
    Outcome {
        accepted: status.success() || status.code().is_some(),
        exit_code: status.code(),
        signal,
        stdout,
        note: String::new(),
        timed_out: false,
        panicked: false,
    }
}

fn ref_outcome(file: &Path) -> Outcome {
    let file_owned = file.to_path_buf();
    ref_outcome_checked(move || pirbaba::check_file(&file_owned))
}

/// Reference outcome for an in-memory source string (fuzz programs;
/// no module splicing base directory, so non-std imports diagnose).
fn ref_outcome_source(src: &str) -> Outcome {
    let owned = src.to_string();
    ref_outcome_checked(move || pirbaba::check_source(&owned))
}

fn ref_outcome_checked<F>(check: F) -> Outcome
where
    F: FnOnce() -> Result<pirbaba::ast::Program, Vec<pirbaba::lexer::Diag>>
        + std::panic::UnwindSafe,
{
    let result = std::panic::catch_unwind(move || match check() {
        Ok(prog) => {
            let run = pirbaba::interp::run(&prog);
            Outcome {
                accepted: true,
                exit_code: Some(run.exit_code as i32),
                signal: None,
                stdout: run.stdout,
                note: run.trap.unwrap_or_default(),
                timed_out: false,
                panicked: false,
            }
        }
        Err(diags) => Outcome::simple(
            false,
            diags
                .first()
                .map(|d| d.msg.clone())
                .unwrap_or_else(|| "reject".to_string()),
        ),
    });
    match result {
        Ok(o) => o,
        Err(_) => {
            let mut o = Outcome::simple(false, "REFERENCE PANICKED (reference bug)".to_string());
            o.signal = Some(-1);
            o.panicked = true;
            o
        }
    }
}

fn pirbaba_outcome(
    pirbaba: &str,
    file: &Path,
    tmp: &Path,
    build_secs: u64,
    run_secs: u64,
) -> Outcome {
    let out_bin: PathBuf = tmp.join("prog");
    let _ = std::fs::remove_file(&out_bin);
    let mut build = Command::new(pirbaba);
    build.arg("build").arg(file).arg(&out_bin);
    let build_out = run_with_timeout(build, build_secs);
    if build_out.timed_out {
        let mut o = Outcome::simple(false, format!("compiler {}", build_out.note));
        o.timed_out = true;
        return o;
    }
    if build_out.signal.is_some() {
        let mut o = Outcome::simple(
            false,
            format!("compiler killed by signal {:?}", build_out.signal),
        );
        o.signal = build_out.signal;
        return o;
    }
    if build_out.exit_code != Some(0) {
        let mut o = Outcome::simple(false, "compile rejected".to_string());
        o.exit_code = build_out.exit_code;
        return o;
    }
    let run = Command::new(&out_bin);
    let run_out = run_with_timeout(run, run_secs);
    Outcome {
        accepted: true,
        exit_code: run_out.exit_code,
        signal: run_out.signal,
        stdout: run_out.stdout,
        note: run_out.note,
        timed_out: run_out.timed_out,
        panicked: false,
    }
}

fn compare(corpus: &Path, pirbaba: &str) -> i32 {
    let mut files: Vec<PathBuf> = Vec::new();
    match std::fs::read_dir(corpus) {
        Ok(entries) => {
            for entry in entries.flatten() {
                let path = entry.path();
                // `*_helper.prr` files are module-splice fixtures for
                // a corpus entry, not corpus cases themselves.
                let is_helper = path
                    .file_name()
                    .map(|n| n.to_string_lossy().ends_with("_helper.prr"))
                    .unwrap_or(false);
                if !is_helper && path.extension().map(|e| e == "prr").unwrap_or(false) {
                    files.push(path);
                }
            }
        }
        Err(e) => {
            eprintln!("cannot read corpus dir {}: {e}", corpus.display());
            return 2;
        }
    }
    files.sort();
    let tmp = std::env::temp_dir().join("pirbaba-compare");
    let _ = std::fs::create_dir_all(&tmp);

    let mut agree = 0usize;
    let mut diverge = 0usize;
    let mut contrast = 0usize;
    println!(
        "{:<38} {:<28} {:<28} verdict",
        "case", "pirbaba", "pirbaba 0.12.0"
    );
    for file in &files {
        let name = file
            .file_name()
            .map(|n| n.to_string_lossy().to_string())
            .unwrap_or_default();
        let is_contrast = name.starts_with("segfault_");
        let r = ref_outcome(file);
        let p = pirbaba_outcome(pirbaba, file, &tmp, 30, 10);
        let describe = |o: &Outcome| -> String {
            if let Some(sig) = o.signal {
                format!("SIGNAL {sig}")
            } else if o.accepted {
                format!("run exit={:?}", o.exit_code)
            } else {
                "reject".to_string()
            }
        };
        let same = r.accepted == p.accepted
            && r.signal.is_none()
            && p.signal.is_none()
            && (!r.accepted
                || (r.exit_code.map(|c| c & 0xff) == p.exit_code.map(|c| c & 0xff)
                    && r.stdout == p.stdout));
        let verdict = if is_contrast {
            contrast += 1;
            if r.signal.is_some() {
                "CONTRAST-FAIL ref crashed"
            } else if p.signal.is_some() {
                "CONTRAST pirbaba segfaults, ref clean"
            } else if same {
                "CONTRAST both clean, agree"
            } else {
                "CONTRAST both clean, diverge"
            }
        } else if same {
            agree += 1;
            "agree"
        } else {
            diverge += 1;
            "DIVERGE"
        };
        println!(
            "{:<38} {:<28} {:<28} {}",
            name,
            describe(&r),
            describe(&p),
            verdict
        );
        if verdict == "DIVERGE" || verdict.starts_with("CONTRAST") {
            if !r.note.is_empty() {
                println!("    ref note: {}", r.note);
            }
            if !p.note.is_empty() {
                println!("    pirbaba note: {}", p.note);
            }
            if r.accepted && p.accepted && r.stdout != p.stdout {
                println!("    ref stdout: {:?}", r.stdout);
                println!("    pirbaba stdout: {:?}", p.stdout);
            }
        }
    }
    println!(
        "corpus={} agree={} diverge={} contrast={}",
        files.len(),
        agree,
        diverge,
        contrast
    );
    0
}

// ---------------------------------------------------------------------
// Differential fuzzing (Phase 2, worker B).
//
// Cost model: the reference side runs in-process (microseconds per
// program); the Pirbaba side costs one `pirbaba build` + one run per
// program and dominates wall time. Assuming ~0.2-1.0s per build on a
// CI runner, count=300 is ~1-5 minutes; count=2000 is a manual /
// workflow_dispatch run (~7-35 minutes). There is no batch-compile
// mode in released Pirbaba 0.12.0, so programs are built one by one;
// if a future Pirbaba gains one, this loop is the place to use it.
//
// Exit-code policy (documented for CI): divergences are findings,
// not CI failures — exit 0 with a printed summary and repro files.
// Exit 1 only when the reference itself panics (ref-bug class), or
// with --strict, on any divergence. Usage/IO errors exit 2.
// ---------------------------------------------------------------------

struct FuzzArgs {
    seed: u64,
    count: usize,
    pirbaba: Option<String>,
    out: PathBuf,
    build_secs: u64,
    run_secs: u64,
    strict: bool,
}

/// Parse `--name value` / `--flag` pairs. Unknown flags are an error
/// (exit 2), never silently ignored.
fn flag_value<'a>(args: &'a [String], name: &str) -> Option<&'a str> {
    args.windows(2)
        .find(|w| w[0] == name)
        .map(|w| w[1].as_str())
}

fn parse_u64_flag(args: &[String], name: &str, default: u64) -> Result<u64, String> {
    match flag_value(args, name) {
        None => Ok(default),
        Some(v) => v
            .parse::<u64>()
            .map_err(|_| format!("{name} needs a non-negative integer, got `{v}`")),
    }
}

fn check_known_flags(args: &[String], known: &[&str]) -> Result<(), String> {
    let mut i = 0;
    while i < args.len() {
        let a = &args[i];
        if known.contains(&a.as_str()) {
            // Value-taking flags consume the next argument; boolean
            // flags (--strict) are listed with a trailing `!`.
            if i + 1 >= args.len() {
                return Err(format!("{a} needs a value"));
            }
            i += 2;
        } else if known
            .iter()
            .any(|k| k.strip_suffix('!') == Some(a.as_str()))
        {
            i += 1;
        } else {
            return Err(format!("unknown argument `{a}`"));
        }
    }
    Ok(())
}

fn fuzz_cmd(args: &[String]) -> i32 {
    let known = [
        "--seed",
        "--count",
        "--pirbaba",
        "--out",
        "--build-timeout-secs",
        "--run-timeout-secs",
        "--strict!",
    ];
    if let Err(e) = check_known_flags(args, &known) {
        eprintln!("fuzz: {e}");
        return 2;
    }
    let parsed = (|| -> Result<FuzzArgs, String> {
        Ok(FuzzArgs {
            seed: parse_u64_flag(args, "--seed", 1)?,
            count: parse_u64_flag(args, "--count", 300)? as usize,
            pirbaba: flag_value(args, "--pirbaba").map(str::to_string),
            out: flag_value(args, "--out")
                .map(PathBuf::from)
                .unwrap_or_else(|| PathBuf::from("fuzz-out")),
            build_secs: parse_u64_flag(args, "--build-timeout-secs", 10)?,
            run_secs: parse_u64_flag(args, "--run-timeout-secs", 5)?,
            strict: args.iter().any(|a| a == "--strict"),
        })
    })();
    let opts = match parsed {
        Ok(o) => o,
        Err(e) => {
            eprintln!("fuzz: {e}");
            return 2;
        }
    };
    run_fuzz(&opts)
}

fn run_fuzz(opts: &FuzzArgs) -> i32 {
    use pirbaba::fuzzgen::{classify, generate, Class, Expect};
    let programs = generate(opts.seed, opts.count);
    if let Err(e) = std::fs::create_dir_all(&opts.out) {
        eprintln!("fuzz: cannot create out dir {}: {e}", opts.out.display());
        return 2;
    }
    let work = opts.out.join("work");
    if let Err(e) = std::fs::create_dir_all(&work) {
        eprintln!("fuzz: cannot create work dir {}: {e}", work.display());
        return 2;
    }
    let started = Instant::now();
    let mut counts: Vec<(Class, usize)> = Vec::new();
    let mut shape_divergences: Vec<(&'static str, usize)> = Vec::new();
    let mut ref_expectation_mismatches = 0usize;
    let mut repro_files = 0usize;
    for prog in &programs {
        // Reference first (in-process, cheap); Pirbaba build is the
        // expensive side and only runs when a binary was given.
        let r = ref_outcome_source(&prog.source);
        let ref_matches_expect = match prog.expect {
            Expect::Run => r.accepted && !r.panicked,
            Expect::Reject => !r.accepted && !r.panicked,
        };
        if !ref_matches_expect {
            ref_expectation_mismatches += 1;
        }
        let Some(pirbaba) = &opts.pirbaba else {
            continue;
        };
        let file = work.join("case.prr");
        if let Err(e) = std::fs::write(&file, &prog.source) {
            eprintln!("fuzz: cannot write {}: {e}", file.display());
            return 2;
        }
        let p = pirbaba_outcome(pirbaba, &file, &work, opts.build_secs, opts.run_secs);
        let (class, reason) = classify(prog.expect, &r.to_side(), &p.to_side());
        match counts.iter_mut().find(|(c, _)| *c == class) {
            Some((_, n)) => *n += 1,
            None => counts.push((class, 1)),
        }
        if class.is_divergence() {
            match shape_divergences.iter_mut().find(|(s, _)| *s == prog.shape) {
                Some((_, n)) => *n += 1,
                None => shape_divergences.push((prog.shape, 1)),
            }
            let stem = format!(
                "seed{}-{:05}-{}-{}",
                opts.seed,
                prog.index,
                prog.shape,
                class.as_str()
            );
            let repro = opts.out.join(format!("{stem}.prr"));
            let sidecar = opts.out.join(format!("{stem}.txt"));
            let report = format!(
                "seed={} index={} shape={} expect={}\nclass={} reason={}\n\
                 ref: {} note={:?} stdout={:?}\n\
                 pirbaba: {} note={:?} stdout={:?}\n\
                 reproduce: pirbaba fuzz --seed {} --count {} --pirbaba <path>\n",
                opts.seed,
                prog.index,
                prog.shape,
                prog.expect.as_str(),
                class.as_str(),
                reason,
                r.to_side().describe(),
                r.note,
                r.stdout,
                p.to_side().describe(),
                p.note,
                p.stdout,
                opts.seed,
                prog.index + 1,
            );
            if std::fs::write(&repro, &prog.source).is_ok()
                && std::fs::write(&sidecar, report).is_ok()
            {
                repro_files += 1;
            }
        }
    }
    let elapsed = started.elapsed().as_secs_f64();
    println!(
        "fuzz seed={} count={} pirbaba={} elapsed={:.1}s",
        opts.seed,
        opts.count,
        opts.pirbaba.as_deref().unwrap_or("(ref-only)"),
        elapsed
    );
    println!("ref-expectation-mismatches={ref_expectation_mismatches}");
    let mut divergences = 0usize;
    let mut ref_bugs = 0usize;
    for class in [
        Class::Agree,
        Class::PirbabaBugCandidate,
        Class::RefBug,
        Class::SpecAmbiguity,
        Class::Timeout,
    ] {
        let n = counts
            .iter()
            .find(|(c, _)| *c == class)
            .map(|(_, n)| *n)
            .unwrap_or(0);
        println!("  {}={n}", class.as_str());
        if class.is_divergence() {
            divergences += n;
        }
        if class == Class::RefBug {
            ref_bugs = n;
        }
    }
    if !shape_divergences.is_empty() {
        shape_divergences.sort_by(|a, b| b.1.cmp(&a.1).then(a.0.cmp(b.0)));
        println!("divergences by shape:");
        for (shape, n) in &shape_divergences {
            println!("  {shape}={n}");
        }
    }
    println!(
        "repro files: {repro_files} in {} (one .prr + .txt per divergence)",
        opts.out.display()
    );
    if ref_bugs > 0 {
        println!("FAIL: reference bug(s) found (ref-bug class)");
        return 1;
    }
    if opts.pirbaba.is_none() && ref_expectation_mismatches > 0 {
        println!("FAIL: reference disagrees with generator expectation (ref-only mode)");
        return 1;
    }
    if opts.strict && divergences > 0 {
        println!("FAIL: --strict and {divergences} divergence(s) found");
        return 1;
    }
    0
}

fn parse_fuzz_cmd(args: &[String]) -> i32 {
    let known = ["--seed", "--count", "--corpus"];
    if let Err(e) = check_known_flags(args, &known) {
        eprintln!("parse-fuzz: {e}");
        return 2;
    }
    let seed = match parse_u64_flag(args, "--seed", 1) {
        Ok(v) => v,
        Err(e) => {
            eprintln!("parse-fuzz: {e}");
            return 2;
        }
    };
    let count = match parse_u64_flag(args, "--count", 5000) {
        Ok(v) => v as usize,
        Err(e) => {
            eprintln!("parse-fuzz: {e}");
            return 2;
        }
    };
    let corpus = flag_value(args, "--corpus").unwrap_or("corpus");
    // Seed programs: every .prr in the corpus dir, sorted for
    // determinism. A missing dir degrades to token-soup/random only.
    let mut seed_sources: Vec<String> = Vec::new();
    if let Ok(entries) = std::fs::read_dir(corpus) {
        let mut paths: Vec<PathBuf> = entries
            .flatten()
            .map(|e| e.path())
            .filter(|p| p.extension().is_some_and(|e| e == "prr"))
            .collect();
        paths.sort();
        for path in paths {
            if let Ok(src) = std::fs::read_to_string(&path) {
                seed_sources.push(src);
            }
        }
    }
    let seeds: Vec<&str> = seed_sources.iter().map(String::as_str).collect();
    let started = Instant::now();
    let summary = pirbaba::fuzzgen::parse_fuzz(seed, count, &seeds);
    println!(
        "parse-fuzz seed={seed} count={count} corpus-seeds={} elapsed={:.1}s",
        seeds.len(),
        started.elapsed().as_secs_f64()
    );
    println!(
        "  accepted={} rejected={} panicked={}",
        summary.accepted, summary.rejected, summary.panicked
    );
    if let Some((index, input)) = &summary.first_panic {
        println!(
            "FAIL: reference panicked on mutated input index={index} ({} bytes): {:?}",
            input.len(),
            String::from_utf8_lossy(input)
        );
        return 1;
    }
    0
}
