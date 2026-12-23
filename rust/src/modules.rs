//! Module splicing (LANGUAGE.md section 6): `mod name;` /
//! `use name;` / `use std::vec;` are splice imports. The imported
//! file's items merge into one global item stream; names are global,
//! there is no module namespace in the type system.
//!
//! Reference model:
//! - Search order per importing file: importing dir, importing
//!   dir/std, cwd/std, importing dir/../std (then
//!   `vendor/<name>/src/lib.prr` for a single-segment name).
//!   Nested imports resolve relative to the importing file.
//! - Deduplicated by canonical path; cycles splice each file once
//!   (cycle-safe, as the product specifies — a cycle is detected
//!   and cut, not an error). Depth <= 16, distinct files <= 256,
//!   entry and each spliced module <= 8,000,000 bytes (CL52;
//!   the product's expanded/preprocessed caps are 16,000,000).
//! - `use std;` resolves to the modelled std surface
//!   (`crate::stdmodel` + interpreter/IR/C runtime), not a splice
//!   of the whole product tree: the product representations
//!   (Vec/String as data/n/cap words, 39k lines) conflict with the
//!   modelled values, so whole-tree splicing is not feasible
//!   honestly. `use std::x;` verifies `x` exists in the located
//!   product std tree (missing = diagnostic) and uses the modelled
//!   surface for it. Bare `use x;` splices the real file, found
//!   via the importing dir, `PIRBABA_STD`, ancestor `std/` trees
//!   (so `use alloc;` in tests/cases finds the repo std tree),
//!   cwd/std, or the executable's tree.
//! - Renaming: `use helper as h;` binds namespace alias `h`
//!   (`h::name` resolves to the spliced global `name`; a bare `h`
//!   is a checker error). `use helper::item as x;` and
//!   `use item as x;` (already-spliced item) rename `item` to `x`
//!   by AST rewriting after the whole splice. Duplicate or reserved
//!   aliases, and an alias colliding with a declared item, are
//!   errors. Known limit: the rename rewrite is scope-blind (a local
//!   shadowing the renamed item inside a body is rewritten too), and
//!   references using the original name are rewritten as well, so
//!   both spellings end up accepted where the product's textual
//!   substitution may accept only the alias.
//! - Name collisions between spliced files are diagnosed by the
//!   checker as duplicate declarations. The product instead
//!   resolves collisions by shadowing order (newest wins); the
//!   reference is deliberately stricter here so collisions surface
//!   as divergences to classify, not silent shadowing.
//! - Diagnostics inside a spliced file carry that file's line;
//!   checker errors after splicing name the entry file in the CLI
//!   prefix. Parse and missing-module errors do name the module
//!   file. Per-item file/package origins are attached for field
//!   privacy (CL53): local resolution inherits the importer's
//!   package, std paths are the std package, and
//!   `vendor/<name>/src/lib.prr` is that named package.

use crate::ast::*;
use crate::lexer::Diag;
use std::path::{Path, PathBuf};

const MAX_MODULE_DEPTH: usize = 16;
const MAX_MODULE_FILES: usize = 256;
const MAX_MODULE_BYTES: usize = 8_000_000;

struct Loader {
    prog: Program,
    errors: Vec<Diag>,
    visited: Vec<PathBuf>,
    bound_aliases: Vec<String>,
    renames: Vec<(String, String)>,
}

/// Load and splice the program rooted at `entry`.
pub fn load_file(entry: &Path) -> Result<Program, Vec<Diag>> {
    let src = match std::fs::read_to_string(entry) {
        Ok(s) => s,
        Err(e) => {
            return Err(vec![Diag::new(
                0,
                1,
                format!("cannot read {}: {e}", entry.display()),
            )])
        }
    };
    if src.len() > MAX_MODULE_BYTES {
        return Err(vec![Diag::new(
            1,
            1,
            format!(
                "module too large: {} is {} bytes (limit {} bytes)",
                entry.display(),
                src.len(),
                MAX_MODULE_BYTES
            ),
        )]);
    }
    let base_dir = entry.parent().map(|p| p.to_path_buf());
    let mut loader = Loader::new();
    if let Ok(canon) = std::fs::canonicalize(entry) {
        loader.visited.push(canon);
    }
    loader.splice_source(
        &src,
        base_dir.as_deref(),
        &entry.display().to_string(),
        0,
        false,
        "",
    );
    loader.finish()
}

/// Load and splice source text. Without a base directory, non-std
/// imports cannot be resolved and are diagnosed (use `load_file`).
pub fn load_source(src: &str, base_dir: Option<&Path>) -> Result<Program, Vec<Diag>> {
    let mut loader = Loader::new();
    loader.splice_source(src, base_dir, "<source>", 0, false, "");
    loader.finish()
}

impl Loader {
    fn new() -> Self {
        crate::parser::clear_macro_defs();
        Loader {
            prog: Program::default(),
            errors: Vec::new(),
            visited: Vec::new(),
            bound_aliases: Vec::new(),
            renames: Vec::new(),
        }
    }

    fn finish(mut self) -> Result<Program, Vec<Diag>> {
        let renames = std::mem::take(&mut self.renames);
        for (from, to) in &renames {
            rename_in_program(&mut self.prog, from, to);
        }
        expand_type_aliases(&mut self.prog);
        // An alias colliding with a declared item is an error.
        let item_names: Vec<String> = self
            .prog
            .fns
            .iter()
            .map(|f| f.name.clone())
            .chain(self.prog.structs.iter().map(|s| s.name.clone()))
            .chain(self.prog.enums.iter().map(|e| e.name.clone()))
            .chain(self.prog.traits.iter().map(|t| t.name.clone()))
            .collect();
        for (alias, _) in &self.prog.namespace_aliases {
            if item_names.contains(alias) {
                self.errors.push(Diag::new(
                    0,
                    1,
                    format!("namespace alias `{alias}` collides with a declared item"),
                ));
            }
        }
        if self.errors.is_empty() {
            Ok(self.prog)
        } else {
            Err(self.errors)
        }
    }

    fn splice_source(
        &mut self,
        src: &str,
        dir: Option<&Path>,
        origin: &str,
        depth: usize,
        from_std: bool,
        pkg: &str,
    ) {
        let parsed = match crate::parser::parse_source_in_splice(src) {
            Ok(p) => p,
            Err(mut d) => {
                d.msg = format!("{origin}: {}", d.msg);
                self.errors.push(d);
                return;
            }
        };
        self.splice_program(parsed, dir, depth, origin, from_std, pkg);
    }

    fn splice_program(
        &mut self,
        mut parsed: Program,
        dir: Option<&Path>,
        depth: usize,
        origin: &str,
        from_std: bool,
        pkg: &str,
    ) {
        // CL53: stamp splice origin (file + package) for field
        // privacy. Package identity follows resolution, mirroring
        // the product compilers: entry/local = "", std = "std",
        // vendor/<name> = "vendor:<name>".
        for f in &mut parsed.fns {
            f.origin_file = origin.to_string();
            f.origin_pkg = pkg.to_string();
        }
        for s in &mut parsed.structs {
            s.origin_file = origin.to_string();
            s.origin_pkg = pkg.to_string();
        }
        for im in &mut parsed.impls {
            for m in &mut im.methods {
                m.origin_file = origin.to_string();
                m.origin_pkg = pkg.to_string();
            }
        }
        for tr in &mut parsed.traits {
            for m in &mut tr.methods {
                m.origin_file = origin.to_string();
                m.origin_pkg = pkg.to_string();
            }
        }
        for use_decl in &parsed.uses {
            self.splice_use(use_decl, dir, depth, pkg);
        }
        if from_std {
            // Remember which definitions are std's own, so the
            // checker's `use std` collision diagnostic does not
            // fire on them (see `Program::spliced_std_fns`).
            self.prog
                .spliced_std_fns
                .extend(parsed.fns.iter().map(|f| f.name.clone()));
        }
        self.prog.fns.extend(parsed.fns);
        self.prog.structs.extend(parsed.structs);
        self.prog.enums.extend(parsed.enums);
        self.prog.traits.extend(parsed.traits);
        self.prog.impls.extend(parsed.impls);
        self.prog.consts.extend(parsed.consts);
        self.prog.statics_mut.extend(parsed.statics_mut);
        self.prog.aliases.extend(parsed.aliases);
        self.prog.uses.extend(parsed.uses);
        self.prog.macros.extend(parsed.macros);
        self.prog.namespace_aliases.extend(parsed.namespace_aliases);
        self.prog.spliced_std_fns.extend(parsed.spliced_std_fns);
    }

    fn splice_use(&mut self, use_decl: &UseDecl, dir: Option<&Path>, depth: usize, pkg: &str) {
        let path = &use_decl.path;
        if path.is_empty() {
            return;
        }
        // `use std;` / `use std::x;`: modelled surface (see module
        // docs). A named submodule must exist in the located
        // product std tree when one is locatable.
        if path[0] == "std" {
            if path.len() >= 2 && path[1] != "*" {
                if let Some(root) = std_root(dir) {
                    let candidate = root.join(format!("{}.prr", path[1]));
                    if !candidate.is_file() {
                        self.errors.push(Diag::new(
                            use_decl.line,
                            1,
                            format!("missing module `std::{}`", path[1]),
                        ));
                        return;
                    }
                }
            }
            if let Some(alias) = &use_decl.alias {
                self.bind_namespace_alias(alias, "std", use_decl.line);
            }
            return;
        }
        let glob = path.last().map(|s| s.as_str()) == Some("*");
        let segments: Vec<String> = if glob {
            path[..path.len() - 1].to_vec()
        } else {
            path.clone()
        };
        if segments.is_empty() {
            self.errors.push(Diag::new(
                use_decl.line,
                1,
                "empty module path in use".to_string(),
            ));
            return;
        }
        // Full path as a file first; with an alias (or a multi-segment
        // path) fall back to prefix file + item rename.
        if let Some((file, file_pkg)) = self.resolve_module(&segments, dir) {
            let file_pkg = file_pkg.as_deref().unwrap_or(pkg);
            self.splice_file(&file, use_decl.line, depth, file_pkg);
            if let Some(alias) = &use_decl.alias {
                let module = segments.last().cloned().unwrap_or_default();
                self.bind_namespace_alias(alias, &module, use_decl.line);
            }
            return;
        }
        if segments.len() >= 2 {
            let item = segments[segments.len() - 1].clone();
            let prefix = segments[..segments.len() - 1].to_vec();
            if prefix[0] == "std" {
                return;
            }
            if let Some((file, file_pkg)) = self.resolve_module(&prefix, dir) {
                let file_pkg = file_pkg.as_deref().unwrap_or(pkg);
                self.splice_file(&file, use_decl.line, depth, file_pkg);
                if let Some(alias) = &use_decl.alias {
                    self.bind_rename(&item, alias, use_decl.line);
                }
                return;
            }
        }
        // `use item as x;` renaming an already-spliced name.
        if segments.len() == 1 {
            if let Some(alias) = &use_decl.alias {
                if self.item_exists(&segments[0]) {
                    let item = segments[0].clone();
                    self.bind_rename(&item, alias, use_decl.line);
                    return;
                }
            }
        }
        let hint = if dir.is_none() {
            " (source text has no base directory; load from a file to splice modules)"
        } else {
            ""
        };
        self.errors.push(Diag::new(
            use_decl.line,
            1,
            format!("missing module `{}`{hint}", segments.join("::")),
        ));
    }

    fn item_exists(&self, name: &str) -> bool {
        self.prog.fns.iter().any(|f| f.name == name)
            || self.prog.structs.iter().any(|s| s.name == name)
            || self.prog.enums.iter().any(|e| e.name == name)
            || self.prog.traits.iter().any(|t| t.name == name)
            || self.prog.consts.iter().any(|(n, _, _)| n == name)
            || self.prog.aliases.iter().any(|(n, _)| n == name)
    }

    fn check_alias(&mut self, alias: &str, line: usize) -> bool {
        if crate::lexer::is_reserved(alias) {
            self.errors.push(Diag::new(
                line,
                1,
                format!("reserved word `{alias}` cannot be used as a use alias"),
            ));
            return false;
        }
        if self.bound_aliases.iter().any(|a| a == alias) {
            self.errors
                .push(Diag::new(line, 1, format!("duplicate use alias `{alias}`")));
            return false;
        }
        self.bound_aliases.push(alias.to_string());
        true
    }

    fn bind_namespace_alias(&mut self, alias: &str, module: &str, line: usize) {
        if self.check_alias(alias, line) {
            self.prog
                .namespace_aliases
                .push((alias.to_string(), module.to_string()));
        }
    }

    fn bind_rename(&mut self, item: &str, alias: &str, line: usize) {
        if !self.item_exists(item) {
            self.errors.push(Diag::new(
                line,
                1,
                format!("cannot rename `{item}`: no such spliced item"),
            ));
            return;
        }
        if self.check_alias(alias, line) {
            self.renames.push((item.to_string(), alias.to_string()));
        }
    }

    /// Resolve a module path to a file plus its package override
    /// (CL53): `None` inherits the importing file's package (local
    /// resolution), `Some("std")` for std search paths, and
    /// `Some("vendor:<name>")` for a fetched dependency.
    fn resolve_module(
        &self,
        segments: &[String],
        dir: Option<&Path>,
    ) -> Option<(PathBuf, Option<String>)> {
        let dir = dir?;
        let rel: PathBuf = segments.iter().collect();
        let mut roots: Vec<(PathBuf, Option<String>)> = vec![
            (dir.to_path_buf(), None),
            (dir.join("std"), Some("std".into())),
        ];
        if let Some(root) = std_root(Some(dir)) {
            roots.push((root, Some("std".into())));
        }
        if let Ok(cwd) = std::env::current_dir() {
            roots.push((cwd.join("std"), Some("std".into())));
        }
        roots.push((dir.join("..").join("std"), Some("std".into())));
        for (root, pkg) in &roots {
            let candidate = root.join(&rel).with_extension("prr");
            if candidate.is_file() {
                return Some((candidate, pkg.clone()));
            }
        }
        if segments.len() == 1 {
            let candidate = dir
                .join("vendor")
                .join(&segments[0])
                .join("src")
                .join("lib.prr");
            if candidate.is_file() {
                return Some((candidate, Some(format!("vendor:{}", segments[0]))));
            }
        }
        None
    }

    fn splice_file(&mut self, file: &Path, line: usize, depth: usize, pkg: &str) {
        if depth + 1 > MAX_MODULE_DEPTH {
            self.errors.push(Diag::new(
                line,
                1,
                format!("module splice depth exceeds {MAX_MODULE_DEPTH}"),
            ));
            return;
        }
        let canon = std::fs::canonicalize(file).unwrap_or_else(|_| file.to_path_buf());
        if self.visited.contains(&canon) {
            // Dedup, including cycles: each file splices once.
            return;
        }
        if self.visited.len() >= MAX_MODULE_FILES {
            self.errors.push(Diag::new(
                line,
                1,
                format!("distinct module files exceed {MAX_MODULE_FILES}"),
            ));
            return;
        }
        // Mark before recursing so import cycles terminate.
        self.visited.push(canon);
        let src = match std::fs::read_to_string(file) {
            Ok(s) => s,
            Err(e) => {
                self.errors.push(Diag::new(
                    line,
                    1,
                    format!("cannot read module {}: {e}", file.display()),
                ));
                return;
            }
        };
        if src.len() > MAX_MODULE_BYTES {
            self.errors.push(Diag::new(
                line,
                1,
                format!(
                    "module too large: {} is {} bytes (limit {} bytes)",
                    file.display(),
                    src.len(),
                    MAX_MODULE_BYTES
                ),
            ));
            return;
        }
        let dir = file.parent().map(|p| p.to_path_buf());
        // A file directly inside a `std/` tree that carries the
        // `std.prr` marker is a product std module (`use io;`).
        let from_std = dir.as_deref().is_some_and(|d| {
            d.file_name().map(|n| n == "std").unwrap_or(false) && d.join("std.prr").is_file()
        });
        self.splice_source(
            &src,
            dir.as_deref(),
            &file.display().to_string(),
            depth + 1,
            from_std,
            pkg,
        );
    }
}

/// Locate the product std tree: `$PIRBABA_STD`, then `std/std.prr`
/// in the importing dir or up to six ancestors, then cwd ancestors,
/// then the executable's ancestors (installed layout
/// `<prefix>/bin/pirbaba` + `<prefix>/std`, repo layout
/// `rust/target/release/pirbaba` + repo `std`).
pub fn std_root(dir: Option<&Path>) -> Option<PathBuf> {
    if let Ok(env) = std::env::var("PIRBABA_STD") {
        let root = PathBuf::from(env);
        if root.join("std.prr").is_file() {
            return Some(root);
        }
    }
    let mut starts: Vec<PathBuf> = Vec::new();
    if let Some(dir) = dir {
        starts.push(dir.to_path_buf());
    }
    if let Ok(cwd) = std::env::current_dir() {
        starts.push(cwd);
    }
    if let Ok(exe) = std::env::current_exe() {
        if let Some(parent) = exe.parent() {
            starts.push(parent.to_path_buf());
        }
    }
    for start in starts {
        let mut cur: Option<&Path> = Some(&start);
        for _ in 0..7 {
            let Some(path) = cur else { break };
            let candidate = path.join("std");
            if candidate.join("std.prr").is_file() {
                return Some(candidate);
            }
            if path.file_name().map(|n| n == "std").unwrap_or(false)
                && path.join("std.prr").is_file()
            {
                return Some(path.to_path_buf());
            }
            cur = path.parent();
        }
    }
    None
}

/// Expand `type Alias = Target;` where Target is a declared
/// struct/enum (or a scalar type name) by renaming Alias to
/// Target throughout the spliced program, so struct literals,
/// `impl Alias`, `Alias::assoc` and `Alias::Variant` resolve to
/// the real declaration in checker/IR/interpreter alike
/// (LANGUAGE.md CL1 type aliases). Aliases to composite types
/// (`Option<T>`, `Vec<T>`, tuples, references) stay in
/// `prog.aliases` for the checker's type resolution; they have
/// no literal/impl position. A name that is also a declared
/// item, a duplicate alias, or a self-alias is left alone for
/// the checker to diagnose.
fn expand_type_aliases(prog: &mut Program) {
    const SCALARS: [&str; 16] = [
        "i64", "i8", "i16", "i32", "u8", "u16", "u32", "u64", "usize", "isize", "bool", "f64",
        "f32", "char", "str", "String",
    ];
    for _ in 0..=prog.aliases.len() {
        let declared: Vec<String> = prog
            .structs
            .iter()
            .map(|s| s.name.clone())
            .chain(prog.enums.iter().map(|e| e.name.clone()))
            .collect();
        let item_names: Vec<String> = declared
            .iter()
            .cloned()
            .chain(prog.fns.iter().map(|f| f.name.clone()))
            .chain(prog.traits.iter().map(|t| t.name.clone()))
            .chain(prog.consts.iter().map(|(n, _, _)| n.clone()))
            .collect();
        let mut expanded: Option<(String, String)> = None;
        for (name, ty) in &prog.aliases {
            if item_names.contains(name) {
                continue;
            }
            if prog.aliases.iter().filter(|(n, _)| n == name).count() > 1 {
                continue;
            }
            if let Type::Named(target, args) = ty {
                if args.is_empty()
                    && target != name
                    && (declared.contains(target) || SCALARS.contains(&target.as_str()))
                {
                    expanded = Some((name.clone(), target.clone()));
                    break;
                }
            }
        }
        let Some((from, to)) = expanded else {
            break;
        };
        prog.aliases.retain(|(n, _)| n != &from);
        rename_in_program(prog, &from, &to);
    }
}

/// AST rename for `use helper::item as x;`: declaration and every
/// reference. Method/field names and binding names are untouched.
fn rename_in_program(prog: &mut Program, from: &str, to: &str) {
    for f in &mut prog.fns {
        rename_fn(f, from, to);
    }
    for s in &mut prog.structs {
        if s.name == from {
            s.name = to.to_string();
        }
        for (_, ty, _) in &mut s.fields {
            rename_type(ty, from, to);
        }
    }
    for e in &mut prog.enums {
        if e.name == from {
            e.name = to.to_string();
        }
        for (_, payload) in &mut e.variants {
            if let Some(ty) = payload {
                rename_type(ty, from, to);
            }
        }
    }
    for t in &mut prog.traits {
        if t.name == from {
            t.name = to.to_string();
        }
        for sup in &mut t.supertraits {
            if sup == from {
                *sup = to.to_string();
            }
        }
        for m in &mut t.methods {
            rename_fn(m, from, to);
        }
    }
    for im in &mut prog.impls {
        if let Some(trait_name) = &mut im.trait_name {
            if trait_name == from {
                *trait_name = to.to_string();
            }
        }
        if im.type_name == from {
            im.type_name = to.to_string();
        }
        for m in &mut im.methods {
            rename_fn(m, from, to);
        }
    }
    for (name, ty, value) in &mut prog.consts {
        if name == from {
            *name = to.to_string();
        }
        rename_type(ty, from, to);
        rename_expr(value, from, to);
    }
    for name in &mut prog.statics_mut {
        if name == from {
            *name = to.to_string();
        }
    }
    for (name, ty) in &mut prog.aliases {
        if name == from {
            *name = to.to_string();
        }
        rename_type(ty, from, to);
    }
}

fn rename_fn(f: &mut FnDecl, from: &str, to: &str) {
    if f.name == from {
        f.name = to.to_string();
    }
    for p in &mut f.params {
        rename_type(&mut p.ty, from, to);
    }
    rename_type(&mut f.ret, from, to);
    if let Some(body) = &mut f.body {
        for stmt in body {
            rename_stmt(stmt, from, to);
        }
    }
}

fn rename_type(ty: &mut Type, from: &str, to: &str) {
    match ty {
        Type::Named(name, args) => {
            if name == from {
                *name = to.to_string();
            } else {
                let prefix = format!("{from}::");
                if let Some(rest) = name.strip_prefix(prefix.as_str()) {
                    let renamed = format!("{to}::{rest}");
                    *name = renamed;
                }
            }
            for arg in args {
                rename_type(arg, from, to);
            }
        }
        Type::Dyn(name) => {
            if name == from {
                *name = to.to_string();
            }
        }
        Type::Ref(inner, _)
        | Type::Slice(inner, _)
        | Type::Array(inner, _)
        | Type::Ptr(inner, _) => rename_type(inner, from, to),
        Type::Tuple(ts) => {
            for t in ts {
                rename_type(t, from, to);
            }
        }
        Type::Fn(params, ret) => {
            for p in params {
                rename_type(p, from, to);
            }
            rename_type(ret, from, to);
        }
        Type::Unit | Type::Unknown => {}
    }
}

fn rename_pattern(pat: &mut Pattern, from: &str, to: &str) {
    match pat {
        Pattern::Ctor(name, subs) => {
            if name == from {
                *name = to.to_string();
            } else {
                let prefix = format!("{from}::");
                if let Some(rest) = name.strip_prefix(prefix.as_str()) {
                    let renamed = format!("{to}::{rest}");
                    *name = renamed;
                }
            }
            for sub in subs {
                rename_pattern(sub, from, to);
            }
        }
        Pattern::Tuple(subs) => {
            for sub in subs {
                rename_pattern(sub, from, to);
            }
        }
        Pattern::Literal(e) => rename_expr(e, from, to),
        Pattern::Wildcard | Pattern::Binding(_, _) => {}
    }
}

fn rename_stmt(stmt: &mut Stmt, from: &str, to: &str) {
    match stmt {
        Stmt::Let {
            pat,
            ty,
            init,
            else_block,
            ..
        } => {
            rename_pattern(pat, from, to);
            if let Some(t) = ty {
                rename_type(t, from, to);
            }
            if let Some(e) = init {
                rename_expr(e, from, to);
            }
            if let Some(block) = else_block {
                for s in block {
                    rename_stmt(s, from, to);
                }
            }
        }
        Stmt::Assign { target, value, .. } => {
            rename_expr(target, from, to);
            rename_expr(value, from, to);
        }
        Stmt::Expr(e) | Stmt::Defer(e) => rename_expr(e, from, to),
        Stmt::Return(value, _) => {
            if let Some(e) = value {
                rename_expr(e, from, to);
            }
        }
        Stmt::Break | Stmt::Continue => {}
        Stmt::Block(stmts) => {
            for s in stmts {
                rename_stmt(s, from, to);
            }
        }
    }
}

fn rename_expr(expr: &mut Expr, from: &str, to: &str) {
    match expr {
        Expr::Name(name) => {
            if name == from {
                *name = to.to_string();
            }
        }
        Expr::Path(parts) => {
            if let Some(first) = parts.first_mut() {
                if first == from {
                    *first = to.to_string();
                }
            }
        }
        Expr::Call(f, args) => {
            rename_expr(f, from, to);
            for a in args {
                rename_expr(a, from, to);
            }
        }
        Expr::Method(recv, _, args) => {
            rename_expr(recv, from, to);
            for a in args {
                rename_expr(a, from, to);
            }
        }
        Expr::Field(base, _)
        | Expr::Unary(_, base)
        | Expr::Ref(base, _)
        | Expr::Try(base)
        | Expr::ArrayRepeat(base, _) => rename_expr(base, from, to),
        Expr::Index(base, idx) => {
            rename_expr(base, from, to);
            rename_expr(idx, from, to);
        }
        Expr::Binary(_, l, r) | Expr::Range(l, r, _) => {
            rename_expr(l, from, to);
            rename_expr(r, from, to);
        }
        Expr::StructLit(name, fields) => {
            if name == from {
                *name = to.to_string();
            }
            for (_, v) in fields {
                rename_expr(v, from, to);
            }
        }
        Expr::ArrayLit(elems) | Expr::TupleLit(elems) => {
            for e in elems {
                rename_expr(e, from, to);
            }
        }
        Expr::If { cond, then, els } => {
            rename_expr(cond, from, to);
            for s in then {
                rename_stmt(s, from, to);
            }
            if let Some(block) = els {
                for s in block {
                    rename_stmt(s, from, to);
                }
            }
        }
        Expr::While { cond, body } => {
            rename_expr(cond, from, to);
            for s in body {
                rename_stmt(s, from, to);
            }
        }
        Expr::For { iter, body, .. } => {
            rename_expr(iter, from, to);
            for s in body {
                rename_stmt(s, from, to);
            }
        }
        Expr::Match { scrut, arms } => {
            rename_expr(scrut, from, to);
            for (pat, guard, body) in arms {
                rename_pattern(pat, from, to);
                if let Some(g) = guard {
                    rename_expr(g, from, to);
                }
                for s in body {
                    rename_stmt(s, from, to);
                }
            }
        }
        Expr::Block(stmts) | Expr::Unsafe(stmts) => {
            for s in stmts {
                rename_stmt(s, from, to);
            }
        }
        Expr::Closure { params, ret, body } => {
            for p in params {
                rename_type(&mut p.ty, from, to);
            }
            rename_type(ret, from, to);
            for s in body {
                rename_stmt(s, from, to);
            }
        }
        Expr::Cast(ty, x) => {
            rename_type(ty, from, to);
            rename_expr(x, from, to);
        }
        Expr::MacroCall(name, _) => {
            if name == from {
                *name = to.to_string();
            }
        }
        Expr::Int(_)
        | Expr::Float(_)
        | Expr::Bool(_)
        | Expr::Str(_)
        | Expr::Char(_)
        | Expr::Unit => {}
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::fs;

    fn temp_dir(tag: &str) -> PathBuf {
        let dir = std::env::temp_dir().join(format!("pirbaba-a1-{tag}-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        fs::create_dir_all(&dir).unwrap();
        dir
    }

    fn write(dir: &Path, name: &str, src: &str) {
        fs::write(dir.join(name), src).unwrap();
    }

    fn run_entry(dir: &Path, entry: &str) -> crate::interp::RunResult {
        let prog = crate::check_file(&dir.join(entry)).unwrap();
        crate::interp::run(&prog)
    }

    #[test]
    fn splices_sibling_nested_and_dedups() {
        let dir = temp_dir("splice");
        write(
            &dir,
            "inner.prr",
            "fn inner_value() -> i64 { return 20; }\n",
        );
        write(
            &dir,
            "helper.prr",
            "use inner;\nfn helper_value() -> i64 { return inner_value() + 22; }\n",
        );
        write(
            &dir,
            "main.prr",
            "use helper;\nuse inner;\nfn main() -> i64 { return helper_value(); }\n",
        );
        let result = run_entry(&dir, "main.prr");
        assert_eq!(result.exit_code, 42, "{:?}", result.trap);
        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn cycle_splices_once_and_missing_module_errors() {
        let dir = temp_dir("cycle");
        write(
            &dir,
            "a.prr",
            "use b;\nfn a_value() -> i64 { return b_value() + 1; }\n",
        );
        write(
            &dir,
            "b.prr",
            "use a;\nfn b_value() -> i64 { return 41; }\n",
        );
        write(
            &dir,
            "main.prr",
            "use a;\nfn main() -> i64 { return a_value(); }\n",
        );
        let result = run_entry(&dir, "main.prr");
        assert_eq!(result.exit_code, 42, "{:?}", result.trap);
        write(
            &dir,
            "bad.prr",
            "use no_such_module_a1;\nfn main() -> i64 { return 0; }\n",
        );
        let errors = crate::check_file(&dir.join("bad.prr")).unwrap_err();
        assert!(
            errors.iter().any(|d| d.msg.contains("missing module")),
            "{errors:?}"
        );
        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn namespace_alias_and_item_rename() {
        let dir = temp_dir("alias");
        write(
            &dir,
            "helper.prr",
            "fn add(a: i64, b: i64) -> i64 { return a + b; }\nstruct Box2 { v: i64 }\n",
        );
        write(
            &dir,
            "main.prr",
            "use helper as h;\nuse helper::add as jog;\nfn main() -> i64 { let b: h::Box2 = h::Box2 { v: 2 }; return jog(40, b.v); }\n",
        );
        let result = run_entry(&dir, "main.prr");
        assert_eq!(result.exit_code, 42, "{:?}", result.trap);
        // Bare namespace alias and duplicate alias are errors.
        write(
            &dir,
            "bare.prr",
            "use helper as h;\nfn main() -> i64 { return h; }\n",
        );
        assert!(crate::check_file(&dir.join("bare.prr")).is_err());
        write(
            &dir,
            "dup.prr",
            "use helper as h;\nuse helper as h;\nfn main() -> i64 { return 0; }\n",
        );
        assert!(crate::check_file(&dir.join("dup.prr")).is_err());
        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn splice_collision_is_diagnosed() {
        let dir = temp_dir("collision");
        write(&dir, "helper.prr", "fn value() -> i64 { return 1; }\n");
        write(
            &dir,
            "main.prr",
            "use helper;\nfn value() -> i64 { return 2; }\nfn main() -> i64 { return value(); }\n",
        );
        let errors = crate::check_file(&dir.join("main.prr")).unwrap_err();
        assert!(
            errors.iter().any(|d| d.msg.contains("duplicate")),
            "{errors:?}"
        );
        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn type_alias_to_struct_and_enum_expands() {
        let dir = temp_dir("alias");
        write(
            &dir,
            "main.prr",
            "struct Command { st: i64, n: i64 }\n\
             type Adesh = Command;\n\
             type Songkhya = i64;\n\
             enum Kind { A(i64), B }\n\
             type Dhoron = Kind;\n\
             impl Adesh { fn new(st: i64, n: i64) -> Adesh { return Adesh { st: st, n: n }; } \
               fn total(&self) -> i64 { return self.st * 10 + self.n; } }\n\
             fn score(c: &Adesh) -> i64 { return c.st + c.n; }\n\
             fn main() -> i64 { let a: Adesh = Adesh::new(4, 2); \
               let k: Dhoron = Dhoron::A(0); \
               let mut total: Songkhya = score(&a) + a.total(); \
               match k { A(v) => { total = total + v; } B => { total = total + 100; } } \
               if total == 48 { return 42; } return total; }\n",
        );
        let result = run_entry(&dir, "main.prr");
        assert_eq!(result.exit_code, 42, "{:?}", result.trap);
        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn module_over_old_1mb_cap_splices_and_over_cap_names_size() {
        // CL52: a >1,000,000-byte module (pirbaba-clap's lib.prr
        // shape) must splice; past 8,000,000 the diagnostic names
        // file, size and limit.
        let dir = temp_dir("bigmod");
        let pad = "// padding comment line to exceed module caps xxxxxxxxxx\n";
        let mut big = String::from("fn big_answer() -> i64 { return 42; }\n");
        while big.len() <= 1_100_000 {
            big.push_str(pad);
        }
        write(&dir, "big.prr", &big);
        write(
            &dir,
            "main.prr",
            "mod big;\nfn main() -> i64 { return big_answer(); }\n",
        );
        assert_eq!(run_entry(&dir, "main.prr").exit_code, 42);
        while big.len() <= MAX_MODULE_BYTES {
            big.push_str(pad);
        }
        let size = big.len();
        write(&dir, "big.prr", &big);
        let errors = crate::check_file(&dir.join("main.prr")).unwrap_err();
        assert!(
            errors.iter().any(|d| d.msg.contains("module too large")
                && d.msg.contains("big.prr")
                && d.msg.contains(&size.to_string())
                && d.msg.contains("8000000")),
            "{errors:?}"
        );
        let _ = fs::remove_dir_all(&dir);
    }

    #[test]
    fn package_private_same_package_ok_consumer_rejected() {
        // CL53: same-package peer files share priv_pkg fields in
        // all three spellings; priv stays file-sealed.
        let dir = temp_dir("pkgpriv");
        write(
            &dir,
            "owner.prr",
            "struct Handle { priv_pkg st: i64, priv secret: i64, open: i64 }\n\
             struct PakHandle { package_gopon st: i64, open: i64 }\n\
             struct BnHandle { প্যাকেজ_গোপন st: i64, open: i64 }\n\
             fn handle_new(x: i64) -> Handle { return Handle { st: x, secret: 2, open: 0 }; }\n\
             fn handle_secret(v: &Handle) -> i64 { return v.secret; }\n",
        );
        write(
            &dir,
            "peer.prr",
            "use owner;\n\
             fn peer_touch(v: &mut Handle) -> i64 { v.st = v.st + 1; return v.st; }\n\
             fn peer_forge() -> PakHandle { return PakHandle { st: 0, open: 0 }; }\n\
             fn peer_bn() -> BnHandle { return BnHandle { st: 0, open: 0 }; }\n",
        );
        write(
            &dir,
            "main.prr",
            "use owner;\nuse peer;\n\
             fn main() -> i64 { let mut v: Handle = handle_new(39); \
             let p: PakHandle = peer_forge(); let b: BnHandle = peer_bn(); \
             return peer_touch(&mut v) + handle_secret(&v) + p.st + b.st; }\n",
        );
        let result = run_entry(&dir, "main.prr");
        assert_eq!(result.exit_code, 42, "{:?}", result.trap);
        // priv is still file-sealed across same-package files.
        write(
            &dir,
            "bad_priv.prr",
            "use owner;\nfn main() -> i64 { let v: Handle = handle_new(1); return v.secret; }\n",
        );
        let errors = crate::check_file(&dir.join("bad_priv.prr")).unwrap_err();
        assert!(
            errors.iter().any(|d| d.msg.contains("private field")),
            "{errors:?}"
        );
        // A vendor consumer may not read, write or forge priv_pkg.
        let lib_dir = dir.join("vendor").join("pkghandle").join("src");
        fs::create_dir_all(&lib_dir).unwrap();
        write(
            &lib_dir,
            "lib.prr",
            "struct PkgHandle { priv_pkg st: i64, open: i64 }\n\
             use peer;\n\
             fn pkg_handle_new(x: i64) -> PkgHandle { return PkgHandle { st: x, open: 0 }; }\n\
             fn pkg_handle_bump(v: &mut PkgHandle) -> i64 { return pkg_peer_bump(v); }\n",
        );
        write(
            &lib_dir,
            "peer.prr",
            "fn pkg_peer_bump(v: &mut PkgHandle) -> i64 { v.st = v.st + 1; return v.st; }\n",
        );
        write(
            &dir,
            "consumer.prr",
            "use pkghandle;\nfn main() -> i64 { let mut v: PkgHandle = pkg_handle_new(41); \
             let x: i64 = pkg_handle_bump(&mut v); return x; }\n",
        );
        let result = run_entry(&dir, "consumer.prr");
        assert_eq!(result.exit_code, 42, "{:?}", result.trap);
        for (name, src) in [
            (
                "bad_read.prr",
                "use pkghandle;\nfn main() -> i64 { let v: PkgHandle = pkg_handle_new(1); return v.st; }\n",
            ),
            (
                "bad_write.prr",
                "use pkghandle;\nfn main() -> i64 { let mut v: PkgHandle = pkg_handle_new(1); v.st = 2; return v.open; }\n",
            ),
            (
                "bad_forge.prr",
                "use pkghandle;\nfn main() -> i64 { let v: PkgHandle = PkgHandle { st: 42, open: 0 }; return v.open; }\n",
            ),
        ] {
            write(&dir, name, src);
            let errors = crate::check_file(&dir.join(name)).unwrap_err();
            assert!(
                errors
                    .iter()
                    .any(|d| d.msg.contains("package-private field")),
                "{name}: {errors:?}"
            );
        }
        let _ = fs::remove_dir_all(&dir);
    }
}
