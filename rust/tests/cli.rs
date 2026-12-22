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
    assert!(stderr(&out).contains("not supported"), "{}", stderr(&out));
}
