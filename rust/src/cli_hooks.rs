//! Dispatch hooks for CLI surface owned by other seats
//! (registry/prebuilt, LSP, cross targets), now wired to the
//! cores those seats landed: `crate::lsp` (stdio JSON-RPC),
//! `crate::targets` (wasm32/arm64/PE32+/Mach-O scalar
//! emitters) and `crate::registry` (manifest/lock/index/prlib
//! verify core, driven by `crate::registry_cli`).
//!
//! The CLI seat (`main.rs`) owns argument parsing, validation,
//! trilingual usage/errors and exit codes for the full assembly
//! surface, with spellings copied from `compiler/main.prr`:
//! `lsp`/`language-server`/`bhasha-server`/`ভাষা-সার্ভার`,
//! `--target`/`--lokkho`/`--লক্ষ্য` (+ `-lib` forms), and the
//! twelve registry commands in English/Banglish/Bangla 1:1:1.
//! Each `dispatch_*` returns `Some(exit_code)`; the `None`
//! honest-diagnostic path in `main.rs` remains as a guard if a
//! hook is ever unwired again, never a silent success.
//!
//! What is still an honest diagnostic inside the wired hooks
//! (named at the point of refusal, never faked): PE32+/Mach-O
//! `--target-lib` (DLL export directory / dylib trie are not in
//! the scalar emitter core), HTTPS registry transport (no TLS
//! stack in the zero-dependency Rust compiler; plain HTTP to
//! localhost/dotted-IPv4 and local registries are wired),
//! Ed25519 signing/keygen (the core is verify-only and its
//! field code is explicitly not for a signing path), and
//! `publish --prebuilt` (the IFACE/OBJ partitioner is not in
//! the Rust compiler yet; `.prlib` parse/verify/select/inspect/
//! extract are wired).

use crate::manifest::Manifest;

/// CLI language chosen by command/flag spelling:
/// 0 English, 1 Banglish, 2 Bangla (legacy `cli_lang`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Lang {
    En,
    Banglish,
    Bn,
}

impl Lang {
    pub fn code(self) -> i64 {
        match self {
            Lang::En => 0,
            Lang::Banglish => 1,
            Lang::Bn => 2,
        }
    }

    /// Pick the message in this language (1:1:1).
    pub fn msg<'a>(self, en: &'a str, banglish: &'a str, bn: &'a str) -> &'a str {
        match self {
            Lang::En => en,
            Lang::Banglish => banglish,
            Lang::Bn => bn,
        }
    }
}

/// Registry commands (`reg_cmd` modes 0..=11 in assembly).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum RegistryCommand {
    Add,
    Fetch,
    Publish,
    Update,
    Yank,
    Unyank,
    Owners,
    Inspect,
    Extract,
    Keygen,
    Search,
    Info,
}

impl RegistryCommand {
    /// Canonical English spelling, for diagnostics.
    pub fn name(self) -> &'static str {
        match self {
            RegistryCommand::Add => "add",
            RegistryCommand::Fetch => "fetch",
            RegistryCommand::Publish => "publish",
            RegistryCommand::Update => "update",
            RegistryCommand::Yank => "yank",
            RegistryCommand::Unyank => "unyank",
            RegistryCommand::Owners => "owners",
            RegistryCommand::Inspect => "inspect",
            RegistryCommand::Extract => "extract",
            RegistryCommand::Keygen => "keygen",
            RegistryCommand::Search => "search",
            RegistryCommand::Info => "info",
        }
    }
}

/// A validated registry command line. Flag values are kept
/// verbatim (never printed by the CLI; `--token` /
/// `--sign-key` / `--sign-seed` are secrets and must stay
/// out of logs and argv of child processes).
#[derive(Debug, Clone)]
pub struct RegistryRequest {
    pub command: RegistryCommand,
    pub lang: Lang,
    /// Positional arguments (name[@req], file.prlib, query...).
    pub positionals: Vec<String>,
    pub registry: Option<String>,
    pub sign_key: Option<String>,
    pub sign_seed: Option<String>,
    pub verify_pubkey: Option<String>,
    pub token: Option<String>,
    pub user: Option<String>,
    pub add_owner: Option<String>,
    pub remove_owner: Option<String>,
    /// Bare `--prebuilt` (publish a prebuilt library).
    pub prebuilt: bool,
    pub prebuilt_policy: Option<PrebuiltPolicy>,
    pub manifest: Manifest,
}

/// `--prebuilt=auto|never|always` policy (`prl_policy_arg`:
/// 0 auto, 1 never, 2 always), all three spellings.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PrebuiltPolicy {
    Auto,
    Never,
    Always,
}

impl PrebuiltPolicy {
    pub fn parse(arg: &str) -> Option<PrebuiltPolicy> {
        match arg {
            "--prebuilt=auto" | "--age_toiri=nije" | "--আগে_তৈরি=নিজে" => {
                Some(PrebuiltPolicy::Auto)
            }
            "--prebuilt=never" | "--age_toiri=kokhono_na" | "--আগে_তৈরি=কখনো_না" => {
                Some(PrebuiltPolicy::Never)
            }
            "--prebuilt=always" | "--age_toiri=shobshomoy" | "--আগে_তৈরি=সবসময়" => {
                Some(PrebuiltPolicy::Always)
            }
            _ => None,
        }
    }

    /// The same policy in the registry core's type.
    pub fn core(self) -> crate::registry::PrebuiltPolicy {
        match self {
            PrebuiltPolicy::Auto => crate::registry::PrebuiltPolicy::Auto,
            PrebuiltPolicy::Never => crate::registry::PrebuiltPolicy::Never,
            PrebuiltPolicy::Always => crate::registry::PrebuiltPolicy::Always,
        }
    }
}

/// Cross targets (`--target` values in `compiler/main.prr`).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum TargetKind {
    Arm64,
    Wasm,
    Windows,
    Macos,
}

impl TargetKind {
    pub fn parse(value: &str) -> Option<TargetKind> {
        match value {
            "arm64" | "aarch64" => Some(TargetKind::Arm64),
            "wasm" | "webassembly" => Some(TargetKind::Wasm),
            "windows" | "win64" | "pe" => Some(TargetKind::Windows),
            "macos" | "darwin" | "mach-o" => Some(TargetKind::Macos),
            _ => None,
        }
    }

    pub fn name(self) -> &'static str {
        match self {
            TargetKind::Arm64 => "arm64",
            TargetKind::Wasm => "wasm",
            TargetKind::Windows => "windows",
            TargetKind::Macos => "macos",
        }
    }

    /// Default output file when none is given (assembly).
    pub fn default_output(self) -> &'static str {
        match self {
            TargetKind::Arm64 => "a.s",
            TargetKind::Wasm => "a.wasm",
            TargetKind::Windows => "a.exe",
            TargetKind::Macos => "a.out",
        }
    }

    fn core(self) -> crate::targets::Target {
        match self {
            TargetKind::Arm64 => crate::targets::Target::Arm64,
            TargetKind::Wasm => crate::targets::Target::Wasm32,
            TargetKind::Windows => crate::targets::Target::WindowsPe32Plus,
            TargetKind::Macos => crate::targets::Target::MacosMachO64,
        }
    }
}

/// A validated `--target` / `--target-lib` build request.
#[derive(Debug, Clone)]
pub struct TargetRequest {
    pub target: TargetKind,
    /// `--target-lib`: reusable library, exports every fn.
    pub lib: bool,
    pub lang: Lang,
    pub input: String,
    pub output: String,
    pub borrow_cert: bool,
}

/// Registry seat hook: `add/fetch/publish/update/yank/
/// unyank/owners/inspect/extract/keygen/search/info`.
pub fn dispatch_registry(req: &RegistryRequest) -> Option<i32> {
    Some(crate::registry_cli::dispatch_registry(req))
}

/// Registry seat hook: automatic dependency resolution
/// before build/run/test/check (`reg_auto`/`reg_ensure`
/// mode 0) when the manifest declares `[dependencies]`,
/// plus prebuilt selection under `policy`. Called only
/// when there is work to do (dependencies present, or a
/// `name@version` prebuilt consumer build); a dependency-
/// free build never reaches here. Exit 0 with no consumer
/// spec means "dependencies vendored, proceed to compile";
/// the consumer form owns the whole build.
pub fn dispatch_registry_auto(
    lang: Lang,
    manifest: &Manifest,
    policy: Option<PrebuiltPolicy>,
    consumer: Option<&str>,
    sign_seed: Option<&str>,
    verify_pubkey: Option<&str>,
) -> Option<i32> {
    Some(crate::registry_cli::dispatch_registry_auto(
        lang,
        manifest,
        policy,
        consumer,
        sign_seed,
        verify_pubkey,
    ))
}

/// LSP seat hook: `lsp` / `language-server` /
/// `bhasha-server` / `ভাষা-সার্ভার` (stdio JSON-RPC server).
/// The assembly dispatch ignores any following arguments, and
/// so does this one. Stdout is the protocol channel, so a
/// transport failure is reported on stderr only.
pub fn dispatch_lsp(lang: Lang, _args: &[String]) -> Option<i32> {
    let code = match crate::lsp::run_stdio() {
        Ok(code) => code,
        Err(e) => {
            eprintln!(
                "{}",
                lang.msg(
                    &format!("error: lsp server failed: {e}"),
                    &format!("bhul: lsp server byartho: {e}"),
                    &format!("ভুল: lsp সার্ভার ব্যর্থ: {e}"),
                )
            );
            1
        }
    };
    Some(code)
}

/// Targets seat hook: `--target arm64|wasm|windows|macos`
/// and `--target-lib` (`backend_compile` /
/// `backend_compile_lib` in assembly), over the scalar
/// subset emitters in `crate::targets`. Programs outside
/// the i64/bool scalar subset get the emitter's named
/// diagnostics, never an approximation. `--target-lib`
/// exports every function on wasm/arm64 (the emitters'
/// native shape, no `main` required); PE32+ DLL and Mach-O
/// dylib library shapes are not in the emitter core yet and
/// are refused honestly instead of writing an executable
/// under a library flag.
pub fn dispatch_target(req: &TargetRequest) -> Option<i32> {
    Some(run_target(req))
}

fn run_target(req: &TargetRequest) -> i32 {
    let lang = req.lang;
    if req.lib && matches!(req.target, TargetKind::Windows | TargetKind::Macos) {
        eprintln!(
            "{}",
            lang.msg(
                &format!(
                    "error: --target-lib {} is not implemented in the Rust compiler yet \
                     (PE32+ DLL export directory / Mach-O dylib export trie are not in \
                     the scalar emitter core; the assembly compiler has it)",
                    req.target.name()
                ),
                &format!(
                    "bhul: --lokkho-lib {} Rust compiler e ekhono nai \
                     (PE32+ DLL export / Mach-O dylib trie scalar emitter core e nai; \
                     assembly compiler e ache)",
                    req.target.name()
                ),
                &format!(
                    "ভুল: --লক্ষ্য-লিব {} Rust কম্পাইলারে এখনো নেই \
                     (PE32+ DLL export / Mach-O dylib trie scalar emitter core-এ নেই; \
                     অ্যাসেম্বলি কম্পাইলারে আছে)",
                    req.target.name()
                ),
            )
        );
        return 1;
    }
    let prog = match crate::check_file(std::path::Path::new(&req.input)) {
        Ok(p) => p,
        Err(diags) => {
            for d in &diags {
                eprintln!("{}: {d}", req.input);
            }
            return 1;
        }
    };
    let module = match crate::ir::lower(&prog) {
        Ok(m) => m,
        Err(diags) => {
            for d in &diags {
                eprintln!("{}: {d}", req.input);
            }
            return 1;
        }
    };
    let bytes = match crate::targets::emit(&module, req.target.core()) {
        Ok(b) => b,
        Err(diags) => {
            // Assembly subset refusal is trilingual
            // (compiler/targets.prr `be_die`); keep that shape
            // and add the emitter's named reasons.
            eprintln!(
                "{}",
                lang.msg(
                    "error: target backend subset: unsupported syntax or name",
                    "bhul: lokkho backend subset: osomorthito syntax ba nam",
                    "ভুল: লক্ষ্য ব্যাকএন্ড উপসেট: অসমর্থিত সিনট্যাক্স বা নাম",
                )
            );
            for d in &diags {
                eprintln!("{}: {d}", req.input);
            }
            return 1;
        }
    };
    // `check --target` passes /dev/null as the output: the
    // emit above is the validation, writing there is exact.
    match std::fs::write(&req.output, &bytes) {
        Ok(()) => 0,
        Err(e) => {
            eprintln!(
                "{}",
                lang.msg(
                    &format!("error: cannot write {}: {e}", req.output),
                    &format!("bhul: {} lekha jay na: {e}", req.output),
                    &format!("ভুল: {} লেখা যায় না: {e}", req.output),
                )
            );
            1
        }
    }
}
