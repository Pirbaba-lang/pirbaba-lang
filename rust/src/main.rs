#![forbid(unsafe_code)]
//! pirbaba CLI (Rust product compiler): build / run / test /
//! check / fmt / completions (trilingual, spellings copied
//! from compiler/main.prr + compiler/cli.prr +
//! compiler/completions.prr), manifest pirbaba.toml, bare
//! `<file.prr> [output]`, plus run-ir / ast / ir / ssa /
//! compare / cert-verify / fuzz / parse-fuzz / version / help.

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
/// Deliberately NOT the legacy 0.12/0.13 numbers: parity with the
/// retired assembly compiler is not yet claimed.
const VERSION_LINE: &str = "pirbaba 0.1.0-dev (rust)";

fn print_help() {
    print!(
        "{VERSION_LINE}\n\
         usage: pirbaba <command> [options]\n\
         \n\
         commands:\n\
         \x20 build [file.prr] [output] [-o <out>] [--emit-c <path>]\n\
         \x20     compile to a native executable (own SSA backend,\n\
         \x20     C codegen + cc outside its subset; default output\n\
         \x20     a.out, or pirbaba.toml output/name; aliases:\n\
         \x20     banao, বানাও; bare `pirbaba <file.prr> [output]` too)\n\
         \x20 run [file.prr] [-- args]  build and run (chalao, চালাও;\n\
         \x20     --interp runs the interpreter instead)\n\
         \x20 test [file.prr] [-- args] build, run, verdict\n\
         \x20     (porikkha, পরীক্ষা; exit 0/42 = ok)\n\
         \x20 check [file.prr]        type/borrow-check only\n\
         \x20     (jachai, যাচাই)\n\
         \x20 fmt [--check|--write] <file.prr>\n\
         \x20     format (sajao [--jachai|--lekho], সাজাও [--যাচাই|--লেখো])\n\
         \x20 completions bash|zsh|fish | completions install [shell|all]\n\
         \x20     shell completion (puron/bosao/sob, পূরণ/বসাও/সব)\n\
         \x20 manifest: pirbaba.toml with name/version/entry/output/link\n\
         \x20 run-ir <file.prr>       lower to IR and run the IR\n\
         \x20 ast <file.prr>          print the parsed AST\n\
         \x20 ir <file.prr>           print the lowered IR
         \x20 ssa <file.prr>          print optimized SSA form\n\
         \x20 compare <dir> --pirbaba <path>\n\
         \x20     differential-compare a corpus against another pirbaba\n\
         \x20 cert-verify <file.borrow-cert>\n\
         \x20     verify a borrow certificate (exit 42 = valid)\n\
         \x20 fuzz --seed N --count M [--pirbaba <path>] [--out <dir>] [--strict]\n\
         \x20 parse-fuzz --seed N --count M [--corpus <dir>]\n\
         \x20 version                 print version (aliases: shongskoron,\n\
         \x20     সংস্করণ, --version, -V)\n\
         \x20 help                    this help (aliases: sahajjo, সাহায্য,\n\
         \x20     --help, -h)\n"
    );
}

fn real_main(args: &[String]) -> i32 {
    // No arguments: show help, exit 0 (legacy product behaviour).
    if args.len() < 2 {
        print_help();
        return 0;
    }
    // Subcommands that need no positional target.
    match args[1].as_str() {
        "help" | "sahajjo" | "সাহায্য" | "--help" | "-h" => {
            print_help();
            return 0;
        }
        "version" | "shongskoron" | "সংস্করণ" | "--version" | "-V" => {
            println!("{VERSION_LINE}");
            return 0;
        }
        "build" => return build_cmd(&args[2..], Lang::En),
        "banao" => return build_cmd(&args[2..], Lang::Banglish),
        "বানাও" => return build_cmd(&args[2..], Lang::Bn),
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
        "completions" => return completions_cmd(&args[2..], Lang::En),
        "puron" => return completions_cmd(&args[2..], Lang::Banglish),
        "পূরণ" => return completions_cmd(&args[2..], Lang::Bn),
        "fuzz" => return fuzz_cmd(&args[2..]),
        "parse-fuzz" => return parse_fuzz_cmd(&args[2..]),
        _ => {}
    }
    if args[1].ends_with(".prr") {
        return build_cmd(&args[1..], Lang::En);
    }
    if args.len() < 3 {
        eprintln!(
            "usage: pirbaba <check|run|run-ir|ast|ir|compare|cert-verify> \
             <file-or-dir> [--pirbaba <path>]\n       pirbaba help"
        );
        return 2;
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
            // Legacy bare form: `pirbaba <input.prr> [output]`.
            if other.ends_with(".prr") {
                return build_cmd(&args[1..], Lang::En);
            }
            eprintln!("unknown command `{other}`");
            2
        }
    }
}

/// Assemble + link SSA-backend output with GNU `as`/`ld`.
/// They only encode/link; all optimization is ours (ssa.rs).
fn assemble_and_link(input: &str, out_path: &Path, asm: &str, emit_asm: Option<&str>) -> i32 {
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
    let obj_path = parent.join(format!("{stem}.o"));
    let cleanup = |keep_asm: bool| {
        if !keep_asm {
            let _ = std::fs::remove_file(&asm_path);
        }
        let _ = std::fs::remove_file(&obj_path);
    };
    if let Err(e) = std::fs::write(&asm_path, asm) {
        eprintln!("build: cannot write assembly {}: {e}", asm_path.display());
        return 1;
    }
    for (tool, args) in [
        (
            "as",
            vec![
                "-o".to_string(),
                obj_path.display().to_string(),
                asm_path.display().to_string(),
            ],
        ),
        (
            "ld",
            vec![
                "-o".to_string(),
                out_path.display().to_string(),
                obj_path.display().to_string(),
            ],
        ),
    ] {
        match Command::new(tool).args(&args).output() {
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
    {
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

fn msg<'a>(lang: Lang, en: &'a str, banglish: &'a str, bn: &'a str) -> &'a str {
    match lang {
        Lang::En => en,
        Lang::Banglish => banglish,
        Lang::Bn => bn,
    }
}

/// `pirbaba.toml` manifest (legacy line parser: `key = "value"` at
/// line start, spaces/tabs around `=`, no escapes; first match
/// wins). Keys: name/version/entry/output/link.
#[derive(Default)]
struct Manifest {
    name: Option<String>,
    #[allow(dead_code)]
    version: Option<String>,
    entry: Option<String>,
    output: Option<String>,
    link: Option<String>,
}

fn toml_value(text: &str, key: &str) -> Option<String> {
    let bytes = text.as_bytes();
    let klen = key.len();
    let mut i = 0usize;
    while i + klen < bytes.len() {
        let at_line_start = i == 0 || bytes[i - 1] == b'\n';
        if at_line_start && &bytes[i..i + klen] == key.as_bytes() {
            let mut r = i + klen;
            while r < bytes.len() && (bytes[r] == b' ' || bytes[r] == b'\t') {
                r += 1;
            }
            if r < bytes.len() && bytes[r] == b'=' {
                r += 1;
                while r < bytes.len() && (bytes[r] == b' ' || bytes[r] == b'\t') {
                    r += 1;
                }
                if r < bytes.len() && bytes[r] == b'"' {
                    r += 1;
                    let start = r;
                    while r < bytes.len() && bytes[r] != b'"' {
                        r += 1;
                    }
                    return Some(text[start..r].to_string());
                }
            }
        }
        i += 1;
    }
    None
}

fn read_manifest() -> Manifest {
    let Ok(text) = std::fs::read_to_string("pirbaba.toml") else {
        return Manifest::default();
    };
    Manifest {
        name: toml_value(&text, "name"),
        version: toml_value(&text, "version"),
        entry: toml_value(&text, "entry"),
        output: toml_value(&text, "output"),
        link: toml_value(&text, "link"),
    }
}

struct BuildOpts {
    backend: String,
    emit_c: Option<String>,
    emit_asm: Option<String>,
    debug: bool,
    links: Vec<String>,
}

impl Default for BuildOpts {
    fn default() -> Self {
        BuildOpts {
            backend: "auto".to_string(),
            emit_c: None,
            emit_asm: None,
            debug: false,
            links: Vec::new(),
        }
    }
}

/// Flags shared by build/run/test/check in the legacy CLI.
/// Returns Ok(true) when consumed (index advanced), Ok(false)
/// when not a shared flag, Err(exit code) on a diagnosed flag.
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
        "--target"
        | "--lokkho"
        | "--লক্ষ্য"
        | "--target-lib"
        | "--lokkho-lib"
        | "--লক্ষ্য-লিব"
        | "--obj"
        | "--bostu"
        | "--বস্তু"
        | "--borrow-cert"
        | "--dhar-shakkhor"
        | "--ধার-স্বাক্ষর" => {
            eprintln!(
                "{}{a}",
                msg(
                    lang,
                    "error: flag not supported by the Rust compiler yet: ",
                    "bhul: Rust compiler e ekhono somorthito noy: ",
                    "ভুল: Rust কম্পাইলারে এখনো সমর্থিত নয়: ",
                )
            );
            Err(1)
        }
        _ => Ok(false),
    }
}

/// Compile `input` to `out_path`. Returns 0 or a diagnostic exit.
fn build_file(input: &str, out_path: &Path, opts: &BuildOpts) -> i32 {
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
    // --debug and --link need the C backend (SSA has neither).
    let backend = if opts.debug || !opts.links.is_empty() {
        "c"
    } else {
        opts.backend.as_str()
    };
    if backend != "c" {
        match pirbaba::ssa::emit_asm(&module) {
            Ok(asm) => {
                return assemble_and_link(input, out_path, &asm, opts.emit_asm.as_deref());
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
        .arg(if opts.debug { "-O0" } else { "-O2" })
        .arg("-o")
        .arg(out_path)
        .arg(&c_path)
        .arg("-lm")
        .arg("-pthread");
    for link in &opts.links {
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
    {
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
/// `[--link <lib-or-object>]` (aliases banao/বানাও). With no file,
/// the manifest entry (default main.prr) and output (manifest
/// output, else manifest name, else a.out) apply.
fn build_cmd(args: &[String], lang: Lang) -> i32 {
    let manifest = read_manifest();
    let mut input: Option<String> = None;
    let mut output: Option<String> = None;
    let mut opts = BuildOpts::default();
    if let Some(link) = &manifest.link {
        if !link.is_empty() {
            opts.links.push(link.clone());
        }
    }
    let mut i = 0;
    while i < args.len() {
        let a = &args[i];
        if a == "-h" || a == "--help" {
            print_help();
            return 0;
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
        } else if a.starts_with('-') && a.len() > 1 {
            eprintln!(
                "{}",
                msg(
                    lang,
                    "error: unknown build flag",
                    "bhul: ojana banao flag",
                    "ভুল: অজানা বানাও ফ্ল্যাগ",
                )
            );
            eprintln!("build: unknown argument `{a}`");
            return 2;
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
    let input = input
        .or_else(|| manifest.entry.clone())
        .unwrap_or_else(|| "main.prr".to_string());
    let output = output
        .or_else(|| manifest.output.clone())
        .or_else(|| manifest.name.clone())
        .unwrap_or_else(|| "a.out".to_string());
    build_file(&input, Path::new(&output), &opts)
}

/// `pirbaba run [file.prr] [-- args]` (chalao/চালাও) and
/// `pirbaba test [file.prr] [-- args]` (porikkha/পরীক্ষা):
/// build to a temp executable, exec it inheriting stdio and
/// environment (legacy passed an empty envp; inheriting is a
/// documented deviation so env_* programs behave as built),
/// propagate the exit code (signal -> 128+sig). `run --interp`
/// keeps the interpreter path. Test verdicts mirror legacy:
/// exit 0 or 42 is ok, anything else FAILED with that code.
fn run_cmd(args: &[String], lang: Lang, test: bool) -> i32 {
    let manifest = read_manifest();
    let mut input: Option<String> = None;
    let mut run_args: Vec<String> = Vec::new();
    let mut opts = BuildOpts::default();
    if let Some(link) = &manifest.link {
        if !link.is_empty() {
            opts.links.push(link.clone());
        }
    }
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
    let input = input.or_else(|| manifest.entry.clone()).unwrap_or_else(|| {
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
    let rc = build_file(&input, &exe, &opts);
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
/// only; legacy success line per language.
fn check_cmd(args: &[String], lang: Lang) -> i32 {
    let manifest = read_manifest();
    let mut input: Option<String> = None;
    let mut opts = BuildOpts::default();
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
    let input = input
        .or_else(|| manifest.entry.clone())
        .unwrap_or_else(|| "main.prr".to_string());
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
