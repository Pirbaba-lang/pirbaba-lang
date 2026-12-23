//! CLI parity integration tests: manifest build, run/test,
//! fmt, completions, trilingual aliases, bare file form.
//! Each test runs the real binary in a fresh temp dir.

use std::io::Write;
use std::path::{Path, PathBuf};
use std::process::{Command, Output, Stdio};

fn bin() -> &'static str {
    env!("CARGO_BIN_EXE_pirbaba")
}

fn tmpdir(name: &str) -> PathBuf {
    let nanos = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_nanos())
        .unwrap_or(0);
    let dir = std::env::temp_dir().join(format!(
        "pirbaba-cli-test-{name}-{}-{nanos}",
        std::process::id()
    ));
    std::fs::create_dir_all(&dir).unwrap();
    dir
}

fn run(dir: &Path, args: &[&str]) -> Output {
    run_env(dir, args, &[])
}

fn run_env(dir: &Path, args: &[&str], envs: &[(&str, &str)]) -> Output {
    let mut cmd = Command::new(bin());
    cmd.args(args).current_dir(dir);
    // Registry tests must not inherit a developer/CI registry
    // configuration.
    for name in [
        "PIRBABA_REGISTRY",
        "PIRBABA_SIGNING_KEY",
        "PIRBABA_ED25519_SEED",
        "PIRBABA_ED25519_PUBKEY",
        "PIRBABA_REGISTRY_TOKEN",
        "PIRBABA_REGISTRY_USER",
    ] {
        cmd.env_remove(name);
    }
    for (name, value) in envs {
        cmd.env(name, value);
    }
    cmd.output().unwrap()
}

fn run_stdin(dir: &Path, args: &[&str], input: &[u8]) -> Output {
    let mut child = Command::new(bin())
        .args(args)
        .current_dir(dir)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .unwrap();
    child.stdin.take().unwrap().write_all(input).unwrap();
    child.wait_with_output().unwrap()
}

fn stdout(out: &Output) -> String {
    String::from_utf8_lossy(&out.stdout).to_string()
}

fn stderr(out: &Output) -> String {
    String::from_utf8_lossy(&out.stderr).to_string()
}

const MAIN42: &str = "fn main() -> i64 { return 42; }\n";

#[test]
fn manifest_build_uses_entry_and_name() {
    let dir = tmpdir("manifest");
    std::fs::write(dir.join("app.prr"), MAIN42).unwrap();
    std::fs::write(
        dir.join("pirbaba.toml"),
        "name = \"myapp\"\nversion = \"0.1.0\"\nentry = \"app.prr\"\n",
    )
    .unwrap();
    let out = run(&dir, &["build"]);
    assert!(out.status.success(), "stderr: {}", stderr(&out));
    let exe = dir.join("myapp");
    assert!(exe.is_file(), "manifest name output missing");
    let ran = Command::new(&exe).output().unwrap();
    assert_eq!(ran.status.code(), Some(42));
}

#[test]
fn manifest_output_wins_over_name() {
    let dir = tmpdir("manifest-out");
    std::fs::write(dir.join("main.prr"), MAIN42).unwrap();
    std::fs::write(
        dir.join("pirbaba.toml"),
        "name = \"myapp\"\noutput = \"built-bin\"\n",
    )
    .unwrap();
    let out = run(&dir, &["banao"]);
    assert!(out.status.success(), "stderr: {}", stderr(&out));
    assert!(dir.join("built-bin").is_file());
}

#[test]
fn bare_file_builds() {
    let dir = tmpdir("bare");
    std::fs::write(dir.join("prog.prr"), MAIN42).unwrap();
    let out = run(&dir, &["prog.prr", "prog-bin"]);
    assert!(out.status.success(), "stderr: {}", stderr(&out));
    let ran = Command::new(dir.join("prog-bin")).output().unwrap();
    assert_eq!(ran.status.code(), Some(42));
}

#[test]
fn run_builds_execs_and_passes_args() {
    let dir = tmpdir("run");
    std::fs::write(
        dir.join("main.prr"),
        "use std;\nfn main() -> i64 { let n: i64 = println(arg_len(1)); return argc(); }\n",
    )
    .unwrap();
    let out = run(&dir, &["run", "main.prr", "--", "hello"]);
    assert_eq!(out.status.code(), Some(2), "stderr: {}", stderr(&out));
    assert_eq!(stdout(&out), "5\n");
    // Second positional is the first run arg (legacy).
    let out = run(&dir, &["chalao", "main.prr", "hello"]);
    assert_eq!(out.status.code(), Some(2), "stderr: {}", stderr(&out));
    assert_eq!(stdout(&out), "5\n");
}

#[test]
fn run_interp_still_available() {
    let dir = tmpdir("run-interp");
    std::fs::write(dir.join("main.prr"), MAIN42).unwrap();
    let out = run(&dir, &["run", "--interp", "main.prr"]);
    assert_eq!(out.status.code(), Some(42), "stderr: {}", stderr(&out));
}

#[test]
fn test_verdicts_trilingual() {
    let dir = tmpdir("test");
    std::fs::write(dir.join("main.prr"), MAIN42).unwrap();
    let out = run(&dir, &["test", "main.prr"]);
    assert_eq!(out.status.code(), Some(0), "stderr: {}", stderr(&out));
    assert_eq!(stdout(&out), "test: ok (exit 42)\n");
    let out = run(&dir, &["porikkha", "main.prr"]);
    assert_eq!(stdout(&out), "porikkha: thik ache (exit 42)\n");
    let out = run(&dir, &["পরীক্ষা", "main.prr"]);
    assert_eq!(stdout(&out), "পরীক্ষা: ঠিক আছে (exit 42)\n");

    std::fs::write(dir.join("zero.prr"), "fn main() -> i64 { return 0; }\n").unwrap();
    let out = run(&dir, &["test", "zero.prr"]);
    assert_eq!(stdout(&out), "test: ok\n");

    std::fs::write(dir.join("bad.prr"), "fn main() -> i64 { return 7; }\n").unwrap();
    let out = run(&dir, &["test", "bad.prr"]);
    assert_eq!(out.status.code(), Some(7));
    assert_eq!(stderr(&out), "test: FAILED\n");
}

#[test]
fn test_default_entry_is_tests_main() {
    let dir = tmpdir("test-default");
    std::fs::create_dir_all(dir.join("tests")).unwrap();
    std::fs::write(dir.join("tests/main.prr"), MAIN42).unwrap();
    let out = run(&dir, &["test"]);
    assert_eq!(out.status.code(), Some(0), "stderr: {}", stderr(&out));
    assert_eq!(stdout(&out), "test: ok (exit 42)\n");
}

#[test]
fn check_trilingual() {
    let dir = tmpdir("check");
    std::fs::write(dir.join("main.prr"), MAIN42).unwrap();
    for (cmd, want) in [
        ("check", "check: ok\n"),
        ("jachai", "jachai: thik ache\n"),
        ("যাচাই", "যাচাই: ঠিক আছে\n"),
    ] {
        let out = run(&dir, &[cmd, "main.prr"]);
        assert_eq!(out.status.code(), Some(0), "{cmd} stderr: {}", stderr(&out));
        assert_eq!(stdout(&out), want, "{cmd}");
    }
}

#[test]
fn fmt_stdout_check_write() {
    let dir = tmpdir("fmt");
    let messy = "fn main() -> i64 {\nreturn 42;   \n}\n\n\nfn f() -> i64 { return 1; }\n";
    let want = "fn main() -> i64 {\n  return 42;\n}\n\nfn f() -> i64 { return 1; }\n";
    std::fs::write(dir.join("a.prr"), messy).unwrap();

    let out = run(&dir, &["fmt", "a.prr"]);
    assert_eq!(out.status.code(), Some(0), "stderr: {}", stderr(&out));
    assert_eq!(stdout(&out), want);
    // stdout mode does not modify the file.
    assert_eq!(std::fs::read_to_string(dir.join("a.prr")).unwrap(), messy);

    let out = run(&dir, &["fmt", "--check", "a.prr"]);
    assert_eq!(out.status.code(), Some(1));
    assert_eq!(stderr(&out), "fmt: needs formatting\n");

    let out = run(&dir, &["sajao", "--lekho", "a.prr"]);
    assert_eq!(out.status.code(), Some(0), "stderr: {}", stderr(&out));
    assert_eq!(std::fs::read_to_string(dir.join("a.prr")).unwrap(), want);

    let out = run(&dir, &["সাজাও", "--যাচাই", "a.prr"]);
    assert_eq!(out.status.code(), Some(0), "stderr: {}", stderr(&out));

    let out = run(&dir, &["fmt", "missing.prr"]);
    assert_eq!(out.status.code(), Some(1));
    assert_eq!(stderr(&out), "error: cannot read file\n");
}

#[test]
fn completions_scripts_trilingual() {
    let dir = tmpdir("comp");
    for (args, needle) in [
        (vec!["completions", "bash"], "complete -F _pirbaba pirbaba"),
        (vec!["completions", "zsh"], "#compdef pirbaba"),
        (vec!["completions", "fish"], "complete -c pirbaba"),
        (vec!["puron", "bash"], "banao chalao porikkha"),
        (vec!["পূরণ", "fish"], "বানাও চালাও পরীক্ষা"),
    ] {
        let out = run(&dir, &args);
        assert_eq!(
            out.status.code(),
            Some(0),
            "{args:?} stderr: {}",
            stderr(&out)
        );
        assert!(stdout(&out).contains(needle), "{args:?} missing {needle}");
    }
    let out = run(&dir, &["completions"]);
    assert_eq!(out.status.code(), Some(1));
}

#[test]
fn completions_install_idempotent() {
    let dir = tmpdir("comp-install");
    let home = dir.join("home");
    std::fs::create_dir_all(&home).unwrap();
    let install = |args: &[&str]| {
        Command::new(bin())
            .args(args)
            .current_dir(&dir)
            .env("HOME", &home)
            .env_remove("SHELL")
            .output()
            .unwrap()
    };
    let out = install(&["completions", "install", "bash"]);
    assert_eq!(out.status.code(), Some(0), "stderr: {}", stderr(&out));
    assert!(stdout(&out).contains("installed: "));
    let script = home.join(".local/share/bash-completion/completions/pirbaba");
    assert!(script.is_file());
    let bashrc = std::fs::read_to_string(home.join(".bashrc")).unwrap();
    assert_eq!(bashrc.matches("# pirbaba completion").count(), 1);
    // Second install does not duplicate the rc block.
    let out = install(&["puron", "bosao", "bash"]);
    assert_eq!(out.status.code(), Some(0), "stderr: {}", stderr(&out));
    assert!(stdout(&out).contains("bosano holo: "));
    let bashrc = std::fs::read_to_string(home.join(".bashrc")).unwrap();
    assert_eq!(bashrc.matches("# pirbaba completion").count(), 1);

    let out = install(&["পূরণ", "বসাও", "সব"]);
    assert_eq!(out.status.code(), Some(0), "stderr: {}", stderr(&out));
    assert!(home
        .join(".local/share/zsh/site-functions/_pirbaba")
        .is_file());
    assert!(home.join(".config/fish/completions/pirbaba.fish").is_file());
    assert!(home.join(".zshrc").is_file());
}

#[test]
fn build_debug_and_no_cache_flags() {
    let dir = tmpdir("flags");
    std::fs::write(dir.join("main.prr"), MAIN42).unwrap();
    let out = run(
        &dir,
        &["build", "--debug", "--no-cache", "main.prr", "-o", "dbg"],
    );
    assert!(out.status.success(), "stderr: {}", stderr(&out));
    let ran = Command::new(dir.join("dbg")).output().unwrap();
    assert_eq!(ran.status.code(), Some(42));
    let out = run(
        &dir,
        &["বানাও", "--ডিবাগ", "--ক্যাশ-ছাড়া", "main.prr", "-o", "dbg2"],
    );
    assert!(out.status.success(), "stderr: {}", stderr(&out));
}

#[test]
fn unsupported_flag_is_diagnosed_not_silent() {
    let dir = tmpdir("unsupported");
    std::fs::write(dir.join("main.prr"), MAIN42).unwrap();
    let out = run(&dir, &["build", "--bogus-flag", "main.prr"]);
    assert_eq!(out.status.code(), Some(1));
    assert!(!stderr(&out).is_empty(), "silent failure");
    // The formerly unwired --target surface now really emits.
    let out = run(&dir, &["build", "--target", "arm64", "main.prr"]);
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    let asm = std::fs::read_to_string(dir.join("a.s")).unwrap();
    assert!(asm.contains(".globl main"), "{asm}");
    assert!(asm.contains("_start"), "{asm}");
}

#[test]
fn help_and_version_match_assembly_shape() {
    let dir = tmpdir("help");
    // No args: full English help (assembly variant with the
    // version/help lines), exit 0.
    let out = run(&dir, &[]);
    assert_eq!(out.status.code(), Some(0));
    let text = stdout(&out);
    assert!(text.starts_with("pirbaba 0.1.0-dev (rust)\nusage: pirbaba <input.prr> [output]\n"));
    assert!(text.contains("pirbaba version | -V | --version\n"));
    assert!(text.contains("pirbaba help | -h | --help\n"));
    assert!(text.contains("pirbaba lint [--deny-warnings] file.prr\n"));
    assert!(text.contains("targets: pirbaba build --target arm64|wasm|windows|macos"));
    assert!(text.contains("rust-only: run-ir|ast|ir|ssa|compare|cert-verify|fuzz|parse-fuzz"));

    // help / -h / --help: assembly variant without those lines.
    for args in [
        &["help"][..],
        &["-h"][..],
        &["--help"][..],
        &["build", "-h"][..],
    ] {
        let out = run(&dir, args);
        assert_eq!(out.status.code(), Some(0), "{args:?}");
        let text = stdout(&out);
        assert!(
            text.contains("usage: pirbaba <input.prr> [output]\n"),
            "{args:?}"
        );
        assert!(!text.contains("version | -V"), "{args:?}");
    }
    // Trilingual help texts are distinct, like the assembly.
    let out = run(&dir, &["sahajjo"]);
    assert!(stdout(&out).contains("byabohar: pirbaba <input.prr> [output]\n"));
    assert!(stdout(&out).contains("pirbaba poramorsho [--sotorko-nishedh] file.prr\n"));
    let out = run(&dir, &["সাহায্য"]);
    assert!(stdout(&out).contains("ব্যবহার: pirbaba <input.prr> [output]\n"));
    assert!(stdout(&out).contains("pirbaba পরামর্শ [--সতর্কতা-নিষেধ] file.prr\n"));

    for args in [
        &["version"][..],
        &["shongskoron"][..],
        &["সংস্করণ"][..],
        &["--version"][..],
        &["-V"][..],
    ] {
        let out = run(&dir, args);
        assert_eq!(out.status.code(), Some(0), "{args:?}");
        assert_eq!(stdout(&out), "pirbaba 0.1.0-dev (rust)\n", "{args:?}");
    }
}

#[test]
fn lint_clean_warnings_and_deny_trilingual() {
    let dir = tmpdir("lint");
    std::fs::write(dir.join("clean.prr"), MAIN42).unwrap();
    let out = run(&dir, &["lint", "clean.prr"]);
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    assert_eq!(stdout(&out), "lint: ok (no warnings)\n");
    let out = run(&dir, &["poramorsho", "clean.prr"]);
    assert_eq!(stdout(&out), "poramorsho: thik ache (sotorkota nai)\n");
    let out = run(&dir, &["পরামর্শ", "clean.prr"]);
    assert_eq!(stdout(&out), "পরামর্শ: ঠিক আছে (সতর্কতা নেই)\n");

    std::fs::write(
        dir.join("warn.prr"),
        "fn helper(x: i64) -> i64 { let unused: i64 = 1; let mut y: i64 = x; return y; }\n\
         fn main() -> i64 { let b: bool = true; if b == true { return 1; } return 42; return 7; }\n",
    )
    .unwrap();
    let out = run(&dir, &["lint", "warn.prr"]);
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    let text = stdout(&out);
    assert!(text.contains("[unused-variable]"), "{text}");
    assert!(text.contains("[needless-mut]"), "{text}");
    assert!(text.contains("[unused-function]"), "{text}");
    assert!(text.contains("[eq-bool]"), "{text}");
    assert!(text.contains("[unreachable-code]"), "{text}");
    assert!(text.contains("warning(s)\n"), "{text}");

    let out = run(&dir, &["lint", "--deny-warnings", "warn.prr"]);
    assert_eq!(out.status.code(), Some(1));
    let out = run(&dir, &["পরামর্শ", "--সতর্কতা-নিষেধ", "warn.prr"]);
    assert_eq!(out.status.code(), Some(1));
    assert!(stdout(&out).contains("সতর্কতা: "), "{}", stdout(&out));

    let out = run(&dir, &["lint"]);
    assert_eq!(out.status.code(), Some(1));
    assert_eq!(
        stderr(&out),
        "usage: pirbaba lint [--deny-warnings] file.prr\n"
    );
    let out = run(&dir, &["lint", "missing.prr"]);
    assert_eq!(out.status.code(), Some(1));
    assert_eq!(stderr(&out), "error: cannot read file\n");
}

#[test]
fn doc_markdown_html_and_errors() {
    let dir = tmpdir("doc");
    std::fs::write(
        dir.join("lib.prr"),
        "//! Module docs.\n/// Adds one.\n/// Second line.\npub fn inc(x: i64) -> i64 { return x + 1; }\n\
         /// A point.\nstruct Point { x: i64 }\n",
    )
    .unwrap();
    let out = run(&dir, &["doc", "lib.prr"]);
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    let text = stdout(&out);
    assert!(text.starts_with("# lib.prr - Documentation\n\n"), "{text}");
    assert!(text.contains("Module docs.\n"), "{text}");
    assert!(text.contains("## inc (function)\n"), "{text}");
    assert!(text.contains("pub fn inc(x: i64) -> i64"), "{text}");
    assert!(text.contains("Adds one.\nSecond line.\n"), "{text}");
    assert!(text.contains("## Point (struct)\n"), "{text}");

    let out = run(&dir, &["doc", "lib.prr", "out.html"]);
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    assert_eq!(stdout(&out), "doc: wrote out.html\n");
    let html = std::fs::read_to_string(dir.join("out.html")).unwrap();
    assert!(
        html.starts_with("<!DOCTYPE html>\n<html lang=\"en\">"),
        "{html}"
    );
    assert!(
        html.contains("<h2>inc <small>(function)</small></h2>"),
        "{html}"
    );
    assert!(html.ends_with("</body>\n</html>\n"), "{html}");

    let out = run(&dir, &["নথি", "lib.prr", "--আকৃতি", "markdown"]);
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    assert!(stdout(&out).contains("## inc (কাজ)\n"), "{}", stdout(&out));

    let out = run(&dir, &["doc", "lib.prr", "--format", "pdf"]);
    assert_eq!(out.status.code(), Some(1));
    assert_eq!(stderr(&out), "error: format must be html or markdown\n");
    let out = run(&dir, &["doc"]);
    assert_eq!(out.status.code(), Some(1));
    assert!(stderr(&out).starts_with("usage: pirbaba doc file.prr"));
}

#[test]
fn header_stdout_output_and_reject() {
    let dir = tmpdir("header");
    std::fs::write(
        dir.join("ffi.prr"),
        "extern \"C\" {\n  fn puts(s: &str) -> i64;\n  fn scale(x: f64, n: i32) -> f64;\n}\n\
         pub extern \"C\" fn answer() -> i64 { return 42; }\nfn main() -> i64 { return 0; }\n",
    )
    .unwrap();
    let out = run(&dir, &["header", "ffi.prr"]);
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    let text = stdout(&out);
    assert!(text.starts_with("#ifndef PIRBABA_FFI_H\n"), "{text}");
    assert!(text.contains("struct pirbaba_str { const char *ptr; int64_t len; };\n"));
    assert!(
        text.contains("int64_t puts(struct pirbaba_str s);\n"),
        "{text}"
    );
    assert!(
        text.contains("double scale(double x, int32_t n);\n"),
        "{text}"
    );
    assert!(text.contains("int64_t answer(void);\n"), "{text}");
    assert!(text.ends_with("#endif\n"), "{text}");

    let out = run(&dir, &["শিরোনাম", "ffi.prr", "ffi.h"]);
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    assert!(dir.join("ffi.h").is_file());

    std::fs::write(
        dir.join("bad.prr"),
        "extern \"C\" { fn f(p: Point) -> i64; }\n",
    )
    .unwrap();
    let out = run(&dir, &["header", "bad.prr"]);
    assert_eq!(out.status.code(), Some(1));
    assert!(
        stderr(&out).contains("FFI header: extern \"C\" needs"),
        "{}",
        stderr(&out)
    );

    let out = run(&dir, &["header"]);
    assert_eq!(out.status.code(), Some(1));
    assert_eq!(stderr(&out), "error: header needs input.prr [output.h]\n");
}

#[test]
fn miri_ok_ub_and_errors() {
    let dir = tmpdir("miri");
    std::fs::write(dir.join("main.prr"), MAIN42).unwrap();
    let out = run(&dir, &["miri", "main.prr"]);
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    assert_eq!(stdout(&out), "miri: ok (main returned 42)\n");
    let out = run(&dir, &["মিরি", "main.prr"]);
    assert_eq!(stdout(&out), "মিরি: ঠিক আছে (মূল 42 ফেরত দিয়েছে)\n");

    std::fs::write(
        dir.join("ub.prr"),
        "fn main() -> i64 { let x: i64 = 0; return 10 / x; }\n",
    )
    .unwrap();
    let out = run(&dir, &["miri", "ub.prr"]);
    assert_eq!(out.status.code(), Some(101), "{}", stderr(&out));
    assert!(
        stderr(&out).contains("miri: undefined behaviour:"),
        "{}",
        stderr(&out)
    );

    let out = run(&dir, &["miri"]);
    assert_eq!(out.status.code(), Some(1));
    assert_eq!(
        stderr(&out),
        "error: miri needs a file: pirbaba miri file.prr\n"
    );
    let out = run(&dir, &["miri", "missing.prr"]);
    assert_eq!(out.status.code(), Some(1));
    assert_eq!(stderr(&out), "error: cannot read file for miri\n");
}

#[test]
fn obj_and_asm_outputs_are_real() {
    let dir = tmpdir("obj");
    std::fs::write(dir.join("main.prr"), MAIN42).unwrap();
    for args in [
        vec!["build", "--obj", "main.prr", "prog.o"],
        vec!["বানাও", "--বস্তু", "main.prr", "prog2.o"],
        vec!["build", "main.prr", "prog3.o"],
        vec!["--obj", "main.prr", "prog4.o"],
    ] {
        let out = run(&dir, &args);
        assert_eq!(out.status.code(), Some(0), "{args:?} {}", stderr(&out));
        let obj = std::fs::read(dir.join(args[args.len() - 1])).unwrap();
        assert_eq!(&obj[0..4], b"\x7fELF", "{args:?}");
        // e_type = ET_REL (1), little-endian at offset 16.
        assert_eq!(&obj[16..18], &[1, 0], "{args:?}");
    }
    let out = run(&dir, &["build", "main.prr", "prog.s"]);
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    let asm = std::fs::read_to_string(dir.join("prog.s")).unwrap();
    assert!(asm.contains("_start"), "{asm}");

    let out = run(&dir, &["run", "--obj", "main.prr"]);
    assert_eq!(out.status.code(), Some(1));
    assert!(
        stderr(&out).contains("--obj is only for build"),
        "{}",
        stderr(&out)
    );
}

#[test]
fn target_flag_emits_all_four_targets() {
    let dir = tmpdir("target");
    std::fs::write(
        dir.join("main.prr"),
        "fn helper(x: i64) -> i64 { return x + 1; }\n\
         fn main() -> i64 { return helper(41); }\n",
    )
    .unwrap();
    // wasm: real module bytes with exports.
    let out = run(&dir, &["build", "--target", "wasm", "main.prr"]);
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    let wasm = std::fs::read(dir.join("a.wasm")).unwrap();
    assert_eq!(&wasm[..4], b"\0asm");
    assert!(wasm.windows(4).any(|w| w == b"main"), "main export");
    // windows PE32+ and macOS Mach-O byte structure. (Not
    // run-verified on those systems; see docs/TARGETS.md.)
    let out = run(&dir, &["build", "--target", "windows", "main.prr"]);
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    let pe = std::fs::read(dir.join("a.exe")).unwrap();
    assert_eq!(&pe[..2], b"MZ");
    assert!(pe.windows(4).any(|w| w == b"PE\0\0"), "PE signature");
    let out = run(&dir, &["build", "--lokkho", "macos", "main.prr"]);
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    let macho = std::fs::read(dir.join("a.out")).unwrap();
    assert_eq!(
        u32::from_le_bytes(macho[..4].try_into().unwrap()),
        0xfeed_facf,
        "MH_MAGIC_64"
    );
    // Bangla flag spelling, explicit output.
    let out = run(
        &dir,
        &["বানাও", "--লক্ষ্য", "arm64", "main.prr", "-o", "prog.s"],
    );
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    assert!(dir.join("prog.s").is_file());
    // check --target validates without leaving an artifact.
    std::fs::remove_file(dir.join("a.wasm")).unwrap();
    let out = run(&dir, &["check", "--target", "wasm", "main.prr"]);
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    assert!(!dir.join("a.wasm").exists());
    // --target-lib: wasm/arm64 accept a library with no main
    // and export every function; windows/macos library shapes
    // are an honest diagnostic, never a fake executable.
    std::fs::write(dir.join("lib.prr"), "fn answer() -> i64 { return 42; }\n").unwrap();
    let out = run(&dir, &["build", "--target-lib", "wasm", "lib.prr"]);
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    let wasm = std::fs::read(dir.join("a.wasm")).unwrap();
    assert!(wasm.windows(6).any(|w| w == b"answer"), "answer export");
    let out = run(&dir, &["বানাও", "--লক্ষ্য-লিব", "arm64", "lib.prr"]);
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    let asm = std::fs::read_to_string(dir.join("a.s")).unwrap();
    assert!(asm.contains(".globl answer"), "{asm}");
    assert!(!asm.contains("_start"), "{asm}");
    for target in ["windows", "macos"] {
        let out = run(&dir, &["build", "--target-lib", target, "lib.prr"]);
        assert_eq!(out.status.code(), Some(1), "{target}");
        assert!(
            stderr(&out).contains("not implemented in the Rust compiler yet"),
            "{target} {}",
            stderr(&out)
        );
    }
    // Out of the scalar subset: named diagnostic, no output.
    std::fs::write(
        dir.join("loud.prr"),
        "use std;\nfn main() -> i64 { println(\"hi\"); return 42; }\n",
    )
    .unwrap();
    let out = run(
        &dir,
        &["build", "--target", "wasm", "loud.prr", "-o", "loud.wasm"],
    );
    assert_eq!(out.status.code(), Some(1));
    assert!(
        stderr(&out).contains("target backend subset"),
        "{}",
        stderr(&out)
    );
    assert!(!dir.join("loud.wasm").exists());
    // Validation errors keep their assembly shape.
    let out = run(&dir, &["build", "--target", "sparc", "main.prr"]);
    assert_eq!(out.status.code(), Some(1));
    assert_eq!(
        stderr(&out),
        "error: unknown target (arm64|wasm|windows|macos)\n"
    );
    let out = run(&dir, &["build", "--target"]);
    assert_eq!(out.status.code(), Some(1));
    assert_eq!(
        stderr(&out),
        "error: --target needs arm64, wasm, windows or macos\n"
    );
    let out = run(&dir, &["run", "--target", "wasm", "main.prr"]);
    assert_eq!(out.status.code(), Some(1));
    assert_eq!(stderr(&out), "error: run not supported for target\n");
    let out = run(&dir, &["build", "--debug", "--target", "wasm", "main.prr"]);
    assert_eq!(out.status.code(), Some(1));
    assert_eq!(
        stderr(&out),
        "error: --debug is only for the native x86-64 target\n"
    );
}

#[test]
fn borrow_cert_flag_diagnosed_not_faked() {
    let dir = tmpdir("cert");
    std::fs::write(dir.join("main.prr"), MAIN42).unwrap();
    for args in [
        vec!["build", "--borrow-cert", "main.prr", "prog"],
        vec!["--borrow-cert", "build", "main.prr", "prog"],
        vec!["--borrow-cert", "main.prr", "prog"],
        vec!["check", "--dhar-shakkhor", "main.prr"],
    ] {
        let out = run(&dir, &args);
        assert_eq!(out.status.code(), Some(1), "{args:?}");
        assert!(
            stderr(&out).contains("borrow-cert") || stderr(&out).contains("dhar-shakkhor"),
            "{args:?} {}",
            stderr(&out)
        );
        assert!(!dir.join("prog.borrow-cert").exists(), "{args:?}");
        assert!(!dir.join("prog").exists(), "{args:?}");
    }
}

#[test]
fn prebuilt_policy_and_consumer_form() {
    let dir = tmpdir("prebuilt");
    std::fs::write(dir.join("main.prr"), MAIN42).unwrap();
    // never + plain file: exact, builds.
    let out = run(
        &dir,
        &["build", "--prebuilt=never", "main.prr", "-o", "prog"],
    );
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    // auto + no dependencies: exact, builds.
    let out = run(
        &dir,
        &["build", "--prebuilt=auto", "main.prr", "-o", "prog2"],
    );
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    // Consumer form: honest diagnostic naming the missing
    // partitioner/linker, not a missing-file error or a fake
    // build.
    let out = run(&dir, &["build", "--prebuilt=always", "somelib@1.2.0"]);
    assert_eq!(out.status.code(), Some(1));
    assert!(
        stderr(&out).contains("prebuilt consumer build somelib@1.2.0")
            && stderr(&out).contains("not implemented in the Rust compiler yet"),
        "{}",
        stderr(&out)
    );
    let out = run(&dir, &["বানাও", "--আগে_তৈরি=সবসময়", "somelib@1.2.0"]);
    assert_eq!(out.status.code(), Some(1));
}

#[test]
fn registry_usage_and_honest_diagnostics() {
    let dir = tmpdir("registry");
    // Usage errors match the assembly, before any dispatch.
    let out = run(&dir, &["add"]);
    assert_eq!(out.status.code(), Some(1));
    assert_eq!(
        stderr(&out),
        "usage: pirbaba add <name>[@<req>] [--registry <path>]\n"
    );
    let out = run(&dir, &["যোগ"]);
    assert_eq!(
        stderr(&out),
        "ব্যবহার: pirbaba যোগ <নাম>[@<req>] [--ভাণ্ডার <পাথ>]\n"
    );
    let out = run(&dir, &["add", "foo", "--registry"]);
    assert_eq!(out.status.code(), Some(1));
    assert_eq!(
        stderr(&out),
        "error: --registry needs a path or http(s) url\n"
    );
    let out = run(&dir, &["search", "foo", "--bogus"]);
    assert_eq!(out.status.code(), Some(1));
    assert_eq!(stderr(&out), "error: unknown flag\n");
    // fetch with no manifest / no dependencies is a real
    // answer now, in all three spellings.
    let out = run(&dir, &["fetch"]);
    assert_eq!(out.status.code(), Some(1));
    assert!(
        stderr(&out).contains("pirbaba.toml not found"),
        "{}",
        stderr(&out)
    );
    std::fs::write(
        dir.join("pirbaba.toml"),
        "[package]\nname = \"app\"\nversion = \"0.1.0\"\n",
    )
    .unwrap();
    for (args, want) in [
        (vec!["fetch"], "no dependencies"),
        (vec!["ano"], "kono dependency nai"),
        (vec!["আনো"], "কোনো ডিপেন্ডেন্সি নেই"),
    ] {
        let out = run(&dir, &args);
        assert_eq!(out.status.code(), Some(0), "{args:?} {}", stderr(&out));
        assert!(stdout(&out).contains(want), "{args:?} {}", stdout(&out));
    }
    // Still-honest diagnostics: keygen (Ed25519 signing),
    // HTTPS transport, publish --prebuilt / --sign-seed.
    // Each refuses before any side effect, never fakes.
    for args in [vec!["keygen"], vec!["chabi_banao"], vec!["চাবি_বানাও"]] {
        let out = run(&dir, &args);
        assert_eq!(out.status.code(), Some(1), "{args:?}");
        assert!(
            stderr(&out).contains("keygen") || stderr(&out).contains("Ed25519"),
            "{args:?} {}",
            stderr(&out)
        );
    }
    let out = run(
        &dir,
        &[
            "search",
            "foo",
            "--registry",
            "https://pirbaba-lang.github.io/pirbaba-registry",
        ],
    );
    assert_eq!(out.status.code(), Some(1));
    assert!(
        stderr(&out).contains("https registry transport is not implemented"),
        "{}",
        stderr(&out)
    );
    let out = run(&dir, &["publish", "--prebuilt"]);
    assert_eq!(out.status.code(), Some(1));
    assert!(
        stderr(&out).contains("publish --prebuilt is not implemented"),
        "{}",
        stderr(&out)
    );
    let seed = "00".repeat(32);
    let out = run(
        &dir,
        &["publish", "--sign-seed", &seed, "--registry", "reg2"],
    );
    assert_eq!(out.status.code(), Some(1));
    assert!(stderr(&out).contains("Ed25519 signing"), "{}", stderr(&out));
    assert!(!dir.join("reg2").exists(), "refused before side effects");
    assert!(!stderr(&out).contains(&seed), "seed never echoed");
}

fn lsp_frame(body: &str) -> Vec<u8> {
    format!("Content-Length: {}\r\n\r\n{body}", body.len()).into_bytes()
}

#[test]
fn lsp_serves_stdio_jsonrpc_trilingual() {
    let dir = tmpdir("lsp");
    let mut input = Vec::new();
    input.extend(lsp_frame(
        r#"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}"#,
    ));
    input.extend(lsp_frame(
        r#"{"jsonrpc":"2.0","method":"initialized","params":{}}"#,
    ));
    input.extend(lsp_frame(
        r#"{"jsonrpc":"2.0","method":"textDocument/didOpen","params":{"textDocument":{"uri":"file:///x.prr","text":"fn main() -> i64 { return missing; }"}}}"#,
    ));
    input.extend(lsp_frame(r#"{"jsonrpc":"2.0","id":2,"method":"shutdown"}"#));
    input.extend(lsp_frame(r#"{"jsonrpc":"2.0","method":"exit"}"#));
    for args in [
        vec!["lsp"],
        vec!["language-server"],
        vec!["bhasha-server"],
        vec!["ভাষা-সার্ভার"],
    ] {
        let out = run_stdin(&dir, &args, &input);
        assert_eq!(out.status.code(), Some(0), "{args:?} {}", stderr(&out));
        let text = stdout(&out);
        assert!(text.contains("Content-Length:"), "{args:?} {text}");
        assert!(text.contains("pirbaba-lsp"), "{args:?} {text}");
        assert!(
            text.contains("textDocument/publishDiagnostics"),
            "{args:?} {text}"
        );
    }
}

#[test]
fn manifest_sections_dependencies_and_link_split() {
    let dir = tmpdir("manifest-depth");
    std::fs::write(dir.join("app.prr"), MAIN42).unwrap();
    // [package] keys, comments, indentation; a [dependencies]
    // entry named `entry` must not hijack the package entry —
    // the dependency gate resolves it as a package (absent from
    // ./reg, so the build refuses naming the package).
    std::fs::write(
        dir.join("pirbaba.toml"),
        "# comment\n[package]\n  name = \"myapp\" # trailing\n  version = \"0.2.0\"\n  entry = \"app.prr\"\n  description = \"demo\"\n  license = \"MIT\"\n\n[registry]\n  path = \"./reg\"\n\n[dependencies]\n  entry = \"^1.0\"\n",
    )
    .unwrap();
    let out = run(&dir, &["build"]);
    assert_eq!(out.status.code(), Some(1), "{}", stderr(&out));
    assert!(
        stderr(&out).contains("package entry not found in registry"),
        "{}",
        stderr(&out)
    );

    // Without dependencies, [package] entry/name apply and the
    // manifest link string splits into separate link inputs.
    std::fs::write(
        dir.join("pirbaba.toml"),
        "[package]\nname = \"myapp\"\nentry = \"app.prr\"\nlink = \"m pthread\"\n",
    )
    .unwrap();
    let out = run(&dir, &["build"]);
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    let ran = Command::new(dir.join("myapp")).output().unwrap();
    assert_eq!(ran.status.code(), Some(42));

    // Bare mode ignores manifest defaults (assembly).
    let out = run(&dir, &["app.prr"]);
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    assert!(dir.join("a.out").is_file());
}

#[test]
fn unknown_build_flag_and_bare_input() {
    let dir = tmpdir("unknown");
    std::fs::write(dir.join("main.prr"), MAIN42).unwrap();
    let out = run(&dir, &["build", "--bogus", "main.prr"]);
    assert_eq!(out.status.code(), Some(1));
    assert_eq!(stderr(&out), "error: unknown build flag\n");
    // Unknown word is a bare input path (assembly), so the
    // error is about the missing file, not the command.
    let out = run(&dir, &["nosuchcmd"]);
    assert_eq!(out.status.code(), Some(1));
    assert!(stderr(&out).contains("nosuchcmd"), "{}", stderr(&out));
}

#[test]
fn sy2_later_impl_method_callable_from_earlier() {
    // SY2: a method must be callable from earlier code even when
    // it is defined later in the same impl block, in a separate
    // impl block, or after `main`. Inherent forward call, trait
    // forward call, generic method forward call, associated fn
    // forward call, main before every impl. The assembly
    // compilers cover the same shapes in tests/cases/sy2_*.prr;
    // this pins the Rust compiler (whole-program method tables
    // built before any body is checked, interpreted or lowered).
    let dir = tmpdir("sy2");
    let src = "\
fn main() -> i64 {
  let s: S = S { v: 3 };
  if s.a() != 10 { return 1; }
  if S::make() != 5 { return 2; }
  let t: T = T { n: 4 };
  if t.twice() != 8 { return 3; }
  if t.wrap() != 1 { return 4; }
  return 42;
}
struct S { v: i64 }
impl S {
  fn a(&self) -> i64 { return self.b() + 3; }
  fn b(&self) -> i64 { return self.v + 4; }
}
impl S {
  fn make() -> i64 { return S::seed(); }
  fn seed() -> i64 { return 5; }
}
trait Dbl {
  fn val(&self) -> i64;
  fn twice(&self) -> i64;
}
struct T { n: i64 }
impl Dbl for T {
  fn twice(&self) -> i64 { return self.val() * 2; }
  fn val(&self) -> i64 { return self.n; }
}
impl T {
  fn wrap(&self) -> i64 { return self.id(1); }
  fn id<X>(&self, x: X) -> X { return x; }
}
";
    std::fs::write(dir.join("main.prr"), src).unwrap();
    let out = run(&dir, &["run", "--interp", "main.prr"]);
    assert_eq!(
        out.status.code(),
        Some(42),
        "interp stderr: {}",
        stderr(&out)
    );
    let out = run(&dir, &["build", "main.prr", "-o", "sy2-bin"]);
    assert_eq!(out.status.code(), Some(0), "build stderr: {}", stderr(&out));
    let ran = Command::new(dir.join("sy2-bin")).output().unwrap();
    assert_eq!(ran.status.code(), Some(42), "native exit");
}

#[test]
fn hb1_generic_constructor_inference_and_hb3_cl5_param() {
    // HB1: generic constructor type inferred from the let
    // annotation (free fn and associated fn), associated call on
    // a generic type inside a generic fn. HB3: by-value Option
    // and &Option parameters are the named CL5 limit, not a bare
    // type mismatch. Assembly compilers cover the same shapes in
    // tests/cases/hb1_3_*.prr and tests/reject/hb3_*.prr.
    let dir = tmpdir("hb13");
    let src = "\
struct Bag<K> { priv st: i64, n: i64 }
impl<K> Bag<K> {
  fn new() -> Bag<K> { return Bag { st: 40, n: 1 }; }
  fn get(&self) -> i64 { return self.st + self.n; }
}
fn bag_new<K>() -> Bag<K> { return Bag::new(); }
fn main() -> i64 {
  let mut a: Bag<i64> = bag_new();
  let mut b: Bag<i64> = Bag::new();
  return a.get() + b.get() - 40;
}
";
    std::fs::write(dir.join("main.prr"), src).unwrap();
    let out = run(&dir, &["run", "--interp", "main.prr"]);
    assert_eq!(
        out.status.code(),
        Some(42),
        "interp stderr: {}",
        stderr(&out)
    );
    for (name, bad) in [
        (
            "hb3a.prr",
            "fn f(o: Option<i64>) -> i64 { match o { Some(v) => { return v; } None => { return 0; } } }\nfn main() -> i64 { return 42; }\n",
        ),
        (
            "hb3b.prr",
            "fn f(o: &Option<i64>) -> i64 { return 0; }\nfn main() -> i64 { return 42; }\n",
        ),
    ] {
        std::fs::write(dir.join(name), bad).unwrap();
        let out = run(&dir, &["check", name]);
        assert_ne!(
            out.status.code(),
            Some(0),
            "{name} compiled, expected CL5 reject"
        );
        assert!(
            stderr(&out).contains("composite parameter limit (CL5)"),
            "{name} stderr: {}",
            stderr(&out)
        );
    }
}

#[test]
fn hb15_option_returning_closure() {
    // HB15: pirbaba-hashbrown's and_replace_entry_with needs
    // `f: kaj(songkhya, songkhya) -> bikolpo<songkhya>`; the
    // assembly compilers rejected the Option return with the
    // generic closure error. One-word-payload Option/Result
    // returns are supported there (tests/cases/
    // hb15_option_closure_*.prr, both stages) and here, in all
    // three languages; composite fn-type parameters name CL5
    // and larger tagged returns name the HB15 limit.
    let dir = tmpdir("hb15");
    let en = "\
fn bump(k: i64, v: i64) -> Option<i64> {\n\
  if k == v { return None; }\n\
  return Some(v + 1);\n\
}\n\
struct E { val: i64 }\n\
impl E {\n\
  fn replace(&mut self, f: fn(i64, i64) -> Option<i64>) -> bool {\n\
    let r: Option<i64> = f(7, self.val);\n\
    let mut keep: bool = false;\n\
    match r {\n\
      Some(nv) => { self.val = nv; keep = true; }\n\
      None => { keep = false; }\n\
    }\n\
    return keep;\n\
  }\n\
}\n\
fn main() -> i64 {\n\
  let mut e: E = E { val: 40 };\n\
  if e.replace(|k: i64, v: i64| -> Option<i64> { return Some(v + 1); }) == false { return 1; }\n\
  if e.replace(bump) == false { return 2; }\n\
  if e.val != 42 { return 3; }\n\
  let g: fn(i64) -> Result<i64, i64> = |x: i64| -> Result<i64, i64> { return Ok(x); };\n\
  let r: Result<i64, i64> = g(42);\n\
  match r {\n\
    Ok(n) => { if n != 42 { return 4; } }\n\
    Err(e2) => { return 5; }\n\
  }\n\
  return 42;\n\
}\n";
    std::fs::write(dir.join("main.prr"), en).unwrap();
    let out = run(&dir, &["run", "--interp", "main.prr"]);
    assert_eq!(
        out.status.code(),
        Some(42),
        "interp stderr: {}",
        stderr(&out)
    );
    let out = run(&dir, &["build", "main.prr", "-o", "hb15-bin"]);
    assert_eq!(out.status.code(), Some(0), "build stderr: {}", stderr(&out));
    let ran = Command::new(dir.join("hb15-bin")).output().unwrap();
    assert_eq!(ran.status.code(), Some(42), "native exit");
    for (name, src) in [
        (
            "hb15_banglish.prr",
            "kaj mul() -> songkhya {\n  dhoro f: kaj(songkhya, songkhya) -> bikolpo<songkhya> = |k: songkhya, v: songkhya| -> bikolpo<songkhya> { jodi k == v { ferot nei; } ferot kichu(v + 1); };\n  dhoro r: bikolpo<songkhya> = f(1, 41);\n  milao r { kichu(v) => { ferot v; } nei => { ferot 1; } }\n}\n",
        ),
        (
            "hb15_bn.prr",
            "কাজ মূল() -> সংখ্যা {\n  ধরো f: কাজ(সংখ্যা, সংখ্যা) -> বিকল্প<সংখ্যা> = |k: সংখ্যা, v: সংখ্যা| -> বিকল্প<সংখ্যা> { যদি k == v { ফেরত নেই; } ফেরত কিছু(v + 1); };\n  ধরো r: বিকল্প<সংখ্যা> = f(1, 41);\n  মেলাও r { কিছু(v) => { ফেরত v; } নেই => { ফেরত 1; } }\n}\n",
        ),
    ] {
        std::fs::write(dir.join(name), src).unwrap();
        let out = run(&dir, &["run", "--interp", name]);
        assert_eq!(
            out.status.code(),
            Some(42),
            "{name} interp stderr: {}",
            stderr(&out)
        );
    }
    for (name, bad, needle) in [
        (
            "hb15a.prr",
            "fn apply(f: fn(Option<i64>) -> i64) -> i64 { return f(Some(42)); }\nfn main() -> i64 { return 42; }\n",
            "composite parameter limit (CL5)",
        ),
        (
            "hb15b.prr",
            "struct P { a: i64, b: i64 }\nfn main() -> i64 {\n  let f: fn(i64) -> Option<P> = |x: i64| -> Option<P> { return Some(P { a: x, b: x }); };\n  return 42;\n}\n",
            "closure return limit (HB15)",
        ),
    ] {
        std::fs::write(dir.join(name), bad).unwrap();
        let out = run(&dir, &["check", name]);
        assert_ne!(
            out.status.code(),
            Some(0),
            "{name} compiled, expected reject"
        );
        assert!(
            stderr(&out).contains(needle),
            "{name} stderr: {}",
            stderr(&out)
        );
    }
}

#[test]
fn registry_local_end_to_end() {
    let root = tmpdir("registry-e2e");
    let reg = root.join("reg");
    let reg_arg = reg.to_string_lossy().to_string();
    let lib = root.join("libsrc");
    std::fs::create_dir_all(lib.join("src")).unwrap();
    std::fs::write(
        lib.join("pirbaba.toml"),
        "[package]\nname = \"mathlib\"\nversion = \"1.0.0\"\ndescription = \"math helpers\"\nlicense = \"MIT\"\n",
    )
    .unwrap();
    std::fs::write(
        lib.join("src/lib.prr"),
        "pub fn answer() -> i64 { return 42; }\n",
    )
    .unwrap();
    // Publish (HMAC-signed, first owner claims the package).
    let out = run(
        &lib,
        &[
            "publish",
            "--registry",
            &reg_arg,
            "--user",
            "alice",
            "--sign-key",
            "testkey",
        ],
    );
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    assert!(
        stdout(&out).contains("published mathlib 1.0.0"),
        "{}",
        stdout(&out)
    );
    assert!(stdout(&out).contains("(signed)"), "{}", stdout(&out));
    assert!(!stdout(&out).contains("testkey"), "key never echoed");
    assert!(reg.join("mathlib/1.0.0/src/lib.prr").is_file());
    assert!(reg.join("mathlib/1.0.0/.pirbaba-checksum").is_file());
    assert!(reg.join(".pirbaba-index/mathlib").is_file());
    // Versions are immutable.
    let out = run(
        &lib,
        &["publish", "--registry", &reg_arg, "--user", "alice"],
    );
    assert_eq!(out.status.code(), Some(1));
    assert!(stderr(&out).contains("immutable"), "{}", stderr(&out));
    // Search/info/owners, trilingual spellings included.
    let app = root.join("app");
    std::fs::create_dir_all(&app).unwrap();
    for args in [
        vec!["search", "math", "--registry", &reg_arg],
        vec!["khojo", "math", "--bhandar", &reg_arg],
        vec!["খোঁজো", "math", "--ভাণ্ডার", &reg_arg],
    ] {
        let out = run(&app, &args);
        assert_eq!(out.status.code(), Some(0), "{args:?} {}", stderr(&out));
        assert!(
            stdout(&out).contains("mathlib 1.0.0 math helpers"),
            "{args:?} {}",
            stdout(&out)
        );
    }
    let out = run(&app, &["search", "zzz", "--registry", &reg_arg]);
    assert!(
        stdout(&out).contains("no packages match: zzz"),
        "{}",
        stdout(&out)
    );
    let out = run(&app, &["info", "mathlib", "--registry", &reg_arg]);
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    let text = stdout(&out);
    assert!(text.contains("name: mathlib"), "{text}");
    assert!(text.contains("license: MIT"), "{text}");
    assert!(text.contains("owners: alice"), "{text}");
    assert!(text.contains("1.0.0"), "{text}");
    assert!(text.contains("signed"), "{text}");
    let out = run(&app, &["owners", "mathlib", "--registry", &reg_arg]);
    assert!(
        stdout(&out).contains("owners of mathlib: alice"),
        "{}",
        stdout(&out)
    );
    let out = run(
        &app,
        &[
            "owners",
            "mathlib",
            "--registry",
            &reg_arg,
            "--user",
            "eve",
            "--add-owner",
            "mallory",
        ],
    );
    assert_eq!(out.status.code(), Some(1), "non-owner refused");
    let out = run(
        &app,
        &[
            "মালিক",
            "mathlib",
            "--ভাণ্ডার",
            &reg_arg,
            "--ব্যবহারকারী",
            "alice",
            "--মালিক_যোগ",
            "bob",
        ],
    );
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    assert!(stdout(&out).contains("alice, bob"), "{}", stdout(&out));
    // Add the dependency: resolves, verifies, vendors, locks.
    std::fs::write(
        app.join("pirbaba.toml"),
        format!(
            "[package]\nname = \"app\"\nversion = \"0.1.0\"\nentry = \"main.prr\"\n\n[registry]\npath = \"{reg_arg}\"\n"
        ),
    )
    .unwrap();
    std::fs::write(
        app.join("main.prr"),
        "use mathlib;\nfn main() -> i64 { return answer(); }\n",
    )
    .unwrap();
    let out = run_env(
        &app,
        &["add", "mathlib"],
        &[("PIRBABA_SIGNING_KEY", "testkey")],
    );
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    assert!(
        stdout(&out).contains("added mathlib ^1.0.0"),
        "{}",
        stdout(&out)
    );
    assert!(app.join("vendor/mathlib/src/lib.prr").is_file());
    let lock = std::fs::read_to_string(app.join("pirbaba.lock")).unwrap();
    assert!(lock.contains("mathlib"), "{lock}");
    assert!(lock.contains("sha256:"), "{lock}");
    // Build auto-ensures and links the vendored source.
    let out = run_env(&app, &["build"], &[("PIRBABA_SIGNING_KEY", "testkey")]);
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    let ran = Command::new(app.join("app")).output().unwrap();
    assert_eq!(ran.status.code(), Some(42));
    // Yank: excluded from new resolution, existing lock fetches.
    let out = run(
        &app,
        &[
            "yank",
            "mathlib@1.0.0",
            "--registry",
            &reg_arg,
            "--user",
            "alice",
        ],
    );
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    assert!(
        stdout(&out).contains("yanked mathlib 1.0.0"),
        "{}",
        stdout(&out)
    );
    let out = run_env(&app, &["fetch"], &[("PIRBABA_SIGNING_KEY", "testkey")]);
    assert_eq!(
        out.status.code(),
        Some(0),
        "locked yanked fetch: {}",
        stderr(&out)
    );
    let fresh = root.join("fresh");
    std::fs::create_dir_all(&fresh).unwrap();
    std::fs::write(
        fresh.join("pirbaba.toml"),
        format!(
            "[package]\nname = \"fresh\"\nversion = \"0.1.0\"\n\n[registry]\npath = \"{reg_arg}\"\n"
        ),
    )
    .unwrap();
    let out = run(&fresh, &["add", "mathlib"]);
    assert_eq!(out.status.code(), Some(1), "yanked excluded from add");
    let out = run(
        &app,
        &[
            "unyank",
            "mathlib@1.0.0",
            "--registry",
            &reg_arg,
            "--user",
            "alice",
        ],
    );
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    // Tampered registry content is a hard checksum failure.
    std::fs::write(
        reg.join("mathlib/1.0.0/src/lib.prr"),
        "pub fn answer() -> i64 { return 7; }\n",
    )
    .unwrap();
    let out = run_env(&app, &["fetch"], &[("PIRBABA_SIGNING_KEY", "testkey")]);
    assert_eq!(out.status.code(), Some(1));
    assert!(
        stderr(&out).contains("checksum mismatch"),
        "{}",
        stderr(&out)
    );
}

#[test]
fn registry_http_localhost_end_to_end() {
    use std::io::{Read, Write};
    // A one-package plain-HTTP registry on 127.0.0.1, serving
    // the shipped endpoint shapes with Content-Length.
    let files: Vec<(String, Vec<u8>)> = vec![
        (
            "pirbaba.toml".to_string(),
            b"[package]\nname = \"mathlib\"\nversion = \"1.0.0\"\ndescription = \"math helpers\"\n"
                .to_vec(),
        ),
        (
            "src/lib.prr".to_string(),
            b"pub fn answer() -> i64 { return 42; }\n".to_vec(),
        ),
    ];
    let checksum = pirbaba::registry::tree_checksum(&files).unwrap();
    let listener = std::net::TcpListener::bind("127.0.0.1:0").unwrap();
    let port = listener.local_addr().unwrap().port();
    std::thread::spawn(move || {
        for stream in listener.incoming() {
            let Ok(mut stream) = stream else { continue };
            let mut raw = Vec::new();
            let mut buf = [0u8; 4096];
            loop {
                match stream.read(&mut buf) {
                    Ok(0) => break,
                    Ok(n) => {
                        raw.extend_from_slice(&buf[..n]);
                        if raw.windows(4).any(|w| w == b"\r\n\r\n") {
                            break;
                        }
                    }
                    Err(_) => break,
                }
            }
            let request = String::from_utf8_lossy(&raw).to_string();
            let path = request.split_whitespace().nth(1).unwrap_or("/").to_string();
            let body: Vec<u8> = match path.as_str() {
                "/index/mathlib" => {
                    format!("1.0.0 0 {checksum} - math helpers\n").into_bytes()
                }
                "/search/math" => b"mathlib 1.0.0 0 math helpers\n".to_vec(),
                "/packages/mathlib/1.0.0/meta" => format!(
                    "checksum={checksum}\nsignature=-\nyanked=0\nowners=alice\ndescription=math helpers\n"
                )
                .into_bytes(),
                "/packages/mathlib/1.0.0/files" => {
                    b"pirbaba.toml\nsrc/lib.prr\n".to_vec()
                }
                "/packages/mathlib/1.0.0/files/pirbaba.toml" => files[0].1.clone(),
                "/packages/mathlib/1.0.0/files/src/lib.prr" => files[1].1.clone(),
                _ => {
                    let _ = stream.write_all(
                        b"HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\nConnection: close\r\n\r\n",
                    );
                    continue;
                }
            };
            let _ = stream.write_all(
                format!(
                    "HTTP/1.1 200 OK\r\nContent-Length: {}\r\nConnection: close\r\n\r\n",
                    body.len()
                )
                .as_bytes(),
            );
            let _ = stream.write_all(&body);
        }
    });
    let dir = tmpdir("registry-http");
    let registry = format!("http://127.0.0.1:{port}");
    let out = run(&dir, &["search", "math", "--registry", &registry]);
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    assert!(
        stdout(&out).contains("mathlib 1.0.0 math helpers"),
        "{}",
        stdout(&out)
    );
    std::fs::write(
        dir.join("pirbaba.toml"),
        format!(
            "[package]\nname = \"app\"\nversion = \"0.1.0\"\nentry = \"main.prr\"\n\n[registry]\npath = \"{registry}\"\n"
        ),
    )
    .unwrap();
    std::fs::write(
        dir.join("main.prr"),
        "use mathlib;\nfn main() -> i64 { return answer(); }\n",
    )
    .unwrap();
    let out = run(&dir, &["add", "mathlib@^1.0"]);
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    assert!(dir.join("vendor/mathlib/src/lib.prr").is_file());
    let out = run(&dir, &["build"]);
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    let ran = Command::new(dir.join("app")).output().unwrap();
    assert_eq!(ran.status.code(), Some(42));
}

#[test]
fn registry_inspect_extract_prlib() {
    use pirbaba::registry::{
        mangle_fn, pack_prlib, Checksum, PrlibSpec, PrlibSymbol, SymbolKind, Target, PRLIB_ABI,
        PRLIB_RUNTIME, SHIPPED_COMPILER_VERSION,
    };
    let dir = tmpdir("prlib-cli");
    let source_checksum = Checksum::of(b"foo source tree");
    let mut obj = vec![0u8; 64];
    obj[0] = 0x7f;
    obj[1] = b'E';
    obj[2] = b'L';
    obj[3] = b'F';
    obj[4] = 2;
    obj[5] = 1;
    obj[16] = 1;
    obj[18] = 62;
    let bytes = pack_prlib(&PrlibSpec {
        name: "foo".to_string(),
        version_raw: "1.0.0".to_string(),
        target: Target::X86_64LinuxElf,
        abi: PRLIB_ABI,
        compiler: SHIPPED_COMPILER_VERSION.to_string(),
        runtime: PRLIB_RUNTIME,
        source_checksum,
        iface: "decl fn answer() -> i64;\n".to_string(),
        symbols: vec![PrlibSymbol {
            name: "answer".to_string(),
            mangled: mangle_fn("foo", &source_checksum, "answer"),
            kind: SymbolKind::Fn,
            signature: "fn() -> i64".to_string(),
            size: 0,
            align: 16,
        }],
        obj: obj.clone(),
        generic_src: None,
        license: None,
        sig: None,
    })
    .unwrap();
    std::fs::write(dir.join("foo.prlib"), &bytes).unwrap();
    let out = run(&dir, &["inspect", "foo.prlib"]);
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    let text = stdout(&out);
    assert!(text.contains("name=foo"), "{text}");
    assert!(text.contains("symbols=1"), "{text}");
    assert!(text.contains("checksum=sha256:"), "{text}");
    assert!(text.contains("signature=-"), "{text}");
    let out = run(&dir, &["dekho", "foo.prlib"]);
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    assert!(stdout(&out).contains("chinho=1"), "{}", stdout(&out));
    let out = run(&dir, &["extract", "foo.prlib"]);
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    assert!(stdout(&out).contains("extracted lib.o"), "{}", stdout(&out));
    assert_eq!(std::fs::read(dir.join("lib.o")).unwrap(), obj);
    // Tampered artifacts are refused, not extracted.
    let mut tampered = bytes.clone();
    tampered[100] ^= 0xff;
    std::fs::write(dir.join("bad.prlib"), &tampered).unwrap();
    let out = run(&dir, &["inspect", "bad.prlib"]);
    assert_eq!(out.status.code(), Some(1));
    let out = run(&dir, &["extract", "bad.prlib", "bad.o"]);
    assert_eq!(out.status.code(), Some(1));
    assert!(!dir.join("bad.o").exists());
}

#[test]
fn std_collision_diagnostic_cli() {
    let dir = tmpdir("std-collision");
    std::fs::write(
        dir.join("main.prr"),
        "use std;\nfn eprint_i64(x: i64) -> i64 { return x + 1; }\nfn main() -> i64 { return eprint_i64(41); }\n",
    )
    .unwrap();
    let out = run(&dir, &["check", "main.prr"]);
    assert_eq!(out.status.code(), Some(1));
    assert!(
        stderr(&out).contains("std-collision")
            && stderr(&out).contains("eprint_i64")
            && stderr(&out).contains("std/io.prr"),
        "{}",
        stderr(&out)
    );
    // Shadowable builtins keep working under use std.
    std::fs::write(
        dir.join("main.prr"),
        "use std;\nfn arg(x: i64) -> i64 { return x + 1; }\nfn argc(x: i64) -> i64 { return x + 1; }\nfn main() -> i64 { return arg(41) + argc(0) - 1; }\n",
    )
    .unwrap();
    let out = run(&dir, &["check", "main.prr"]);
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
}
