#![forbid(unsafe_code)]
//! Pirbaba compiler, Rust implementation.
//!
//! Owner ruling 2026-12-22: the Rust compiler is the product and
//! the assembly compiler is retired as the direction of travel.
//! Until the parity gates in `docs/MIGRATION.md` pass, the released
//! assembly compiler remains the differential oracle/baseline and
//! the installable compiler; this crate must not claim parity it
//! has not measured. The differential method (corpus + fuzz vs the
//! released compiler, borrow-certificate verification) is retained
//! as the migration proof mechanism.

pub mod ast;
pub mod cert;
pub mod check;
pub mod codegen_c;
pub mod fuzzgen;
pub mod interp;
pub mod ir;
pub mod lexer;
pub mod lsp;
pub mod modules;
pub mod parser;
pub mod registry;
pub mod ssa;
pub mod stdmodel;
pub mod stdrt;
pub mod targets;
pub mod unicode_data;

fn check_program(prog: ast::Program) -> Result<ast::Program, Vec<lexer::Diag>> {
    let errors = check::check(&prog);
    if errors.is_empty() {
        Ok(prog)
    } else {
        Err(errors)
    }
}

/// Full reference pipeline for source text: splice (std stub only;
/// non-std imports need a file context) + check. Returns
/// diagnostics (empty = accept) via the Err arm.
pub fn check_source(src: &str) -> Result<ast::Program, Vec<lexer::Diag>> {
    match modules::load_source(src, None) {
        Ok(prog) => check_program(prog),
        Err(diags) => Err(diags),
    }
}

/// Full reference pipeline for a file: module splicing relative to
/// the entry file + check.
pub fn check_file(path: &std::path::Path) -> Result<ast::Program, Vec<lexer::Diag>> {
    match modules::load_file(path) {
        Ok(prog) => check_program(prog),
        Err(diags) => Err(diags),
    }
}

/// `pirbaba.toml` manifest parsing (CLI seat).
///
/// Depth beyond the legacy flat line scan (`compiler/cli.prr`
/// `cli_toml`, first line-start `key = "value"` anywhere in the
/// file): section-aware, so a `[dependencies]` entry named e.g.
/// `entry` cannot hijack the package entry, and the registry
/// seat's keys are all surfaced — `[package]`
/// name/version/entry/output/link/description/license,
/// `[registry] path`, and `[dependencies]` (plain requirement
/// string, or inline table with `path = "..."` /
/// `version = "..."`). Top-level (sectionless) package keys are
/// still accepted, matching the flat manifests the assembly CLI
/// has always read. Indentation, blank lines and `#` comments
/// (outside quotes) are tolerated; a trailing comment after a
/// quoted value is ignored. Within one section the last value
/// wins (duplicate keys are invalid TOML; the assembly registry
/// parser is also last-wins). No escape processing inside quoted
/// strings, mirroring `reg_unquote`.
pub mod manifest {
    #[derive(Debug, Clone, Default, PartialEq, Eq)]
    pub struct Dependency {
        pub name: String,
        /// Version requirement (`"^1.2.0"`), when not a path dep.
        pub req: Option<String>,
        /// `path = "..."` inline-table dependency, when present.
        pub path: Option<String>,
        /// Raw value text as written (trimmed), for diagnostics.
        pub raw: String,
    }

    #[derive(Debug, Clone, Default, PartialEq, Eq)]
    pub struct Manifest {
        /// True when a `pirbaba.toml` file was present and read.
        pub present: bool,
        pub name: Option<String>,
        pub version: Option<String>,
        pub entry: Option<String>,
        pub output: Option<String>,
        /// `link = "m pthread"` split into individual link inputs
        /// (the assembly `cli_cc` splits the manifest link string
        /// on space/tab the same way).
        pub link: Vec<String>,
        pub description: Option<String>,
        pub license: Option<String>,
        /// `[registry] path = "..."`.
        pub registry_path: Option<String>,
        pub dependencies: Vec<Dependency>,
    }

    impl Manifest {
        pub fn load() -> Manifest {
            match std::fs::read_to_string("pirbaba.toml") {
                Ok(text) => {
                    let mut m = Manifest::parse(&text);
                    m.present = true;
                    m
                }
                Err(_) => Manifest::default(),
            }
        }

        pub fn parse(text: &str) -> Manifest {
            let mut m = Manifest::default();
            let mut section = String::new();
            for raw_line in text.lines() {
                let line = strip_comment(raw_line).trim();
                if line.is_empty() {
                    continue;
                }
                if let Some(rest) = line.strip_prefix('[') {
                    if let Some(end) = rest.find(']') {
                        section = rest[..end].trim().to_string();
                        continue;
                    }
                }
                let Some(eq) = find_eq(line) else { continue };
                let key = unquote(line[..eq].trim());
                let value = line[eq + 1..].trim();
                match section.as_str() {
                    "" | "package" => match key.as_str() {
                        "name" => m.name = quoted(value),
                        "version" => m.version = quoted(value),
                        "entry" => m.entry = quoted(value),
                        "output" => m.output = quoted(value),
                        "link" => {
                            m.link = quoted(value)
                                .map(|s| {
                                    s.split([' ', '\t'])
                                        .filter(|t| !t.is_empty())
                                        .map(str::to_string)
                                        .collect()
                                })
                                .unwrap_or_default();
                        }
                        "description" => m.description = quoted(value),
                        "license" => m.license = quoted(value),
                        _ => {}
                    },
                    "registry" => {
                        if key == "path" {
                            m.registry_path = quoted(value);
                        }
                    }
                    "dependencies" => {
                        let dep = if value.starts_with('{') {
                            Dependency {
                                name: key,
                                req: inline_value(value, "version"),
                                path: inline_value(value, "path"),
                                raw: value.to_string(),
                            }
                        } else {
                            Dependency {
                                name: key,
                                req: quoted(value),
                                path: None,
                                raw: value.to_string(),
                            }
                        };
                        // Last definition of a dependency wins.
                        m.dependencies.retain(|d| d.name != dep.name);
                        m.dependencies.push(dep);
                    }
                    _ => {}
                }
            }
            m
        }

        /// Non-empty package field, assembly-style: an empty string
        /// value counts as absent (`load8(buf, 0) != 0` checks).
        pub fn field(value: &Option<String>) -> Option<&str> {
            value.as_deref().filter(|s| !s.is_empty())
        }
    }

    /// Remove a `#` comment that starts outside a quoted string.
    fn strip_comment(line: &str) -> &str {
        let bytes = line.as_bytes();
        let mut in_str = false;
        let mut i = 0;
        while i < bytes.len() {
            match bytes[i] {
                b'"' => in_str = !in_str,
                b'#' if !in_str => return &line[..i],
                _ => {}
            }
            i += 1;
        }
        line
    }

    /// First `=` outside a quoted string.
    fn find_eq(line: &str) -> Option<usize> {
        let bytes = line.as_bytes();
        let mut in_str = false;
        for (i, &b) in bytes.iter().enumerate() {
            match b {
                b'"' => in_str = !in_str,
                b'=' if !in_str => return Some(i),
                _ => {}
            }
        }
        None
    }

    fn unquote(s: &str) -> String {
        let s = s.trim();
        if s.len() >= 2
            && ((s.starts_with('"') && s.ends_with('"'))
                || (s.starts_with('\'') && s.ends_with('\'')))
        {
            s[1..s.len() - 1].to_string()
        } else {
            s.to_string()
        }
    }

    /// First quoted string in `value` (double or single quotes);
    /// `None` for a bare (unquoted) value, like the legacy parser
    /// which only recognised `key = "value"`.
    fn quoted(value: &str) -> Option<String> {
        let bytes = value.as_bytes();
        let start = bytes.iter().position(|&b| b == b'"' || b == b'\'')?;
        let quote = bytes[start];
        let rest = &value[start + 1..];
        let end = rest.find(quote as char)?;
        Some(rest[..end].to_string())
    }

    /// `key = "..."` inside an inline table `{ ... }`.
    fn inline_value(table: &str, key: &str) -> Option<String> {
        let mut search = table;
        loop {
            let pos = search.find(key)?;
            let after = &search[pos + key.len()..];
            let after = after.trim_start();
            if let Some(rest) = after.strip_prefix('=') {
                return quoted(rest.trim_start());
            }
            search = &search[pos + key.len()..];
        }
    }
}

/// Dispatch hooks for the registry/LSP/target CLI surface,
/// wired to the `registry`, `lsp` and `targets` cores (see
/// `cli_hooks.rs` for what is wired vs still an honest
/// diagnostic).
pub mod cli_hooks;
/// Registry CLI I/O layer driving the no-I/O `registry` core:
/// local-directory and plain-HTTP registries, vendor/lock
/// writing, prlib inspect/extract.
pub mod registry_cli;
