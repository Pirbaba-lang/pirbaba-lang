//! CLI parity integration tests: manifest build, run/test,
//! fmt, completions, trilingual aliases, bare file form.
//! Each test runs the real binary in a fresh temp dir.

use std::path::{Path, PathBuf};
use std::process::{Command, Output};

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
    Command::new(bin())
        .args(args)
        .current_dir(dir)
        .output()
        .unwrap()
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
    let out = run(&dir, &["build", "--target", "arm64", "main.prr"]);
    assert_eq!(out.status.code(), Some(1));
    assert!(
        stderr(&out).contains("not implemented in the Rust compiler yet"),
        "{}",
        stderr(&out)
    );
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
fn header_lc_varargs_link_void_fn_static() {
    let dir = tmpdir("header_lc");
    std::fs::write(
        dir.join("ffi.prr"),
        "extern \"C\" {\n  fn c_vsum(n: i64, ...) -> i64;\n  fn c_void(p: *mut i64) -> ();\n  fn c_apply(f: fn(i64) -> i64, x: i64) -> i64;\n  #[link_name = \"memcpy\"]\n  fn c_memcpy(dst: *mut u8, src: *const u8, n: usize) -> *mut u8;\n  static c_counter: i64;\n  static c_byte: c_char;\n}\n\
         extern \"C\" #[link_name = \"pir_add\"] fn add_impl(a: i64, b: i64) -> i64 { return a + b; }\n",
    )
    .unwrap();
    let out = run(&dir, &["header", "ffi.prr"]);
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    let text = stdout(&out);
    for want in [
        "int64_t c_vsum(int64_t n, ...);\n",
        "void c_void(int64_t * p);\n",
        "int64_t c_apply(int64_t (*f)(int64_t), int64_t x);\n",
        "unsigned char * memcpy(unsigned char * dst, unsigned char const * src, size_t n);\n",
        "extern int64_t c_counter;\n",
        "extern char c_byte;\n",
        "int64_t pir_add(int64_t a, int64_t b);\n",
    ] {
        assert!(text.contains(want), "missing {want:?} in {text}");
    }
}

#[test]
fn radix_literals_check_and_run() {
    let dir = tmpdir("radix");
    std::fs::write(
        dir.join("main.prr"),
        "const MASK: i64 = 0xFF00;\nfn main() -> i64 {\n  if 0x2A != 42 { return 1; }\n  if 0b101010 != 42 { return 2; }\n  if 0o52 != 42 { return 3; }\n  if 0xDEAD_BEEF != 3735928559 { return 4; }\n  if MASK != 65280 { return 5; }\n  if 0x8000000000000000 != 0 - 9223372036854775807 - 1 { return 6; }\n  return 42;\n}\n",
    )
    .unwrap();
    let out = run(&dir, &["check", "main.prr"]);
    assert_eq!(out.status.code(), Some(0), "{}", stderr(&out));
    std::fs::write(
        dir.join("bad.prr"),
        "fn main() -> i64 { return 0x10000000000000000; }\n",
    )
    .unwrap();
    let out = run(&dir, &["check", "bad.prr"]);
    assert_ne!(out.status.code(), Some(0));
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
fn target_flag_validated_then_hook_diagnostic() {
    let dir = tmpdir("target");
    std::fs::write(dir.join("main.prr"), MAIN42).unwrap();
    // Valid target: honest diagnostic naming the hook, exit 1,
    // no output file silently produced.
    let out = run(&dir, &["build", "--target", "wasm", "main.prr"]);
    assert_eq!(out.status.code(), Some(1));
    assert!(stderr(&out).contains("--target wasm"), "{}", stderr(&out));
    assert!(stderr(&out).contains("dispatch_target"), "{}", stderr(&out));
    assert!(!dir.join("a.wasm").exists());
    let out = run(&dir, &["বানাও", "--লক্ষ্য-লিব", "arm64", "main.prr"]);
    assert_eq!(out.status.code(), Some(1));
    assert!(stderr(&out).contains("--লক্ষ্য arm64"), "{}", stderr(&out));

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
    // Consumer form: hook diagnostic, not a missing-file error.
    let out = run(&dir, &["build", "--prebuilt=always", "somelib@1.2.0"]);
    assert_eq!(out.status.code(), Some(1));
    assert!(
        stderr(&out).contains("dispatch_registry_auto"),
        "{}",
        stderr(&out)
    );
    let out = run(&dir, &["বানাও", "--আগে_তৈরি=সবসময়", "somelib@1.2.0"]);
    assert_eq!(out.status.code(), Some(1));
}

#[test]
fn registry_and_lsp_dispatch_diagnostics() {
    let dir = tmpdir("registry");
    // Usage errors match the assembly, before any hook.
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
    // Valid command lines reach the hook diagnostic.
    for args in [
        vec!["add", "foo@^1.0"],
        vec!["fetch"],
        vec!["publish", "--prebuilt"],
        vec!["update"],
        vec!["yank", "foo@1.0.0"],
        vec!["inspect", "foo.prlib"],
        vec!["keygen"],
        vec!["khojo", "foo"],
        vec!["মালিক", "foo", "--মালিক_যোগ", "alice"],
    ] {
        let out = run(&dir, &args);
        assert_eq!(out.status.code(), Some(1), "{args:?}");
        assert!(
            stderr(&out).contains("dispatch_registry"),
            "{args:?} {}",
            stderr(&out)
        );
    }
    for args in [vec!["lsp"], vec!["language-server"], vec!["ভাষা-সার্ভার"]] {
        let out = run(&dir, &args);
        assert_eq!(out.status.code(), Some(1), "{args:?}");
        assert!(
            stderr(&out).contains("dispatch_lsp"),
            "{args:?} {}",
            stderr(&out)
        );
    }
}

#[test]
fn manifest_sections_dependencies_and_link_split() {
    let dir = tmpdir("manifest-depth");
    std::fs::write(dir.join("app.prr"), MAIN42).unwrap();
    // [package] keys, comments, indentation; a [dependencies]
    // entry named `entry` must not hijack the package entry —
    // instead the dependency gate refuses honestly.
    std::fs::write(
        dir.join("pirbaba.toml"),
        "# comment\n[package]\n  name = \"myapp\" # trailing\n  version = \"0.2.0\"\n  entry = \"app.prr\"\n  description = \"demo\"\n  license = \"MIT\"\n\n[registry]\n  path = \"./reg\"\n\n[dependencies]\n  entry = \"^1.0\"\n",
    )
    .unwrap();
    let out = run(&dir, &["build"]);
    assert_eq!(out.status.code(), Some(1), "{}", stderr(&out));
    assert!(
        stderr(&out).contains("[dependencies] entry"),
        "{}",
        stderr(&out)
    );
    assert!(
        stderr(&out).contains("dispatch_registry_auto"),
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
