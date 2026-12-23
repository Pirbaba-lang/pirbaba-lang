//! Registry CLI I/O layer: drives the no-I/O core in
//! `crate::registry` over a local directory registry and a
//! plain-HTTP (localhost / dotted-IPv4) registry, mirroring
//! `compiler/registry.prr` + `compiler/prebuilt.prr`.
//!
//! Wired: `add`, `fetch`, `publish`, `update`, `yank`,
//! `unyank`, `owners`, `inspect`, `extract`, `search`,
//! `info`, the automatic dependency ensure before
//! build/run/test/check (resolve -> verify checksum and
//! signature -> vendor -> `pirbaba.lock`), and `.prlib`
//! verify/select during fetch under `--prebuilt=<policy>`.
//!
//! Still honest diagnostics, refused before any side effect
//! and never faked: HTTPS transport (the zero-dependency
//! Rust compiler has no TLS stack, and certificate/hostname
//! verification must not be approximated — the hosted
//! registry stays reachable from the assembly compiler),
//! `keygen` and Ed25519 `--sign-seed` signing (the core is
//! verify-only; its field arithmetic is not constant-time
//! and must not be reused on a signing path), `publish
//! --prebuilt` and the `name@version` prebuilt consumer
//! build (the native IFACE/OBJ partitioner is not in the
//! Rust compiler yet; builds compile the vendored source).
//! HMAC-SHA256 signing/verification is wired. Secrets
//! (token, sign key) are never printed and never placed in
//! a URL or a child-process argv; there are no child
//! processes here at all.

use crate::cli_hooks::{Lang, PrebuiltPolicy as CliPolicy, RegistryCommand, RegistryRequest};
use crate::registry as reg;
use std::collections::BTreeMap;
use std::io::{Read, Write};
use std::net::TcpStream;
use std::path::{Path, PathBuf};

type R<T> = Result<T, String>;

fn fail(lang: Lang, detail: &str) -> i32 {
    eprintln!("{}: {detail}", lang.msg("error", "bhul", "ভুল"));
    1
}

fn env_nonempty(name: &str) -> Option<String> {
    std::env::var(name).ok().filter(|v| !v.is_empty())
}

/// Resolved registry context for one command. Secret fields
/// are only ever handed to the core's sign/verify/auth
/// helpers; `Debug` is deliberately not derived.
struct Ctx {
    lang: Lang,
    location: reg::RegistryLocation,
    auth: reg::RegistryAuth,
    user: Option<String>,
    sign_key: Option<String>,
    sign_seed_present: bool,
    verify_pubkey: Option<String>,
}

impl Ctx {
    fn from_request(req: &RegistryRequest) -> R<Ctx> {
        let location = reg::resolve_registry_location(
            req.registry.as_deref(),
            req.manifest.registry_path.as_deref(),
            env_nonempty("PIRBABA_REGISTRY").as_deref(),
        )
        .map_err(|e| e.to_string())?;
        let token = req
            .token
            .clone()
            .or_else(|| env_nonempty("PIRBABA_REGISTRY_TOKEN"));
        let user = req
            .user
            .clone()
            .or_else(|| env_nonempty("PIRBABA_REGISTRY_USER"));
        let auth = reg::RegistryAuth::new(token, user.clone()).map_err(|e| e.to_string())?;
        if auth.token_over_plaintext(&location) {
            eprintln!(
                "{}",
                req.lang.msg(
                    "warning: registry token will be sent over plain HTTP; \
                     use HTTPS or a local registry for anything sensitive",
                    "sotorko: registry token plain HTTP diye jabe; \
                     songbedonshil kichur jonno HTTPS ba local registry bebohar koro",
                    "সতর্কতা: রেজিস্ট্রি টোকেন plain HTTP দিয়ে যাবে; \
                     সংবেদনশীল কিছুর জন্য HTTPS বা local রেজিস্ট্রি ব্যবহার করো",
                )
            );
        }
        Ok(Ctx {
            lang: req.lang,
            location,
            auth,
            user,
            sign_key: req
                .sign_key
                .clone()
                .or_else(|| env_nonempty("PIRBABA_SIGNING_KEY")),
            sign_seed_present: req.sign_seed.is_some()
                || env_nonempty("PIRBABA_ED25519_SEED").is_some(),
            verify_pubkey: req
                .verify_pubkey
                .clone()
                .or_else(|| env_nonempty("PIRBABA_ED25519_PUBKEY")),
        })
    }

    fn for_auto(
        lang: Lang,
        manifest: &crate::manifest::Manifest,
        verify_pubkey: Option<&str>,
    ) -> R<Ctx> {
        let location = reg::resolve_registry_location(
            None,
            manifest.registry_path.as_deref(),
            env_nonempty("PIRBABA_REGISTRY").as_deref(),
        )
        .map_err(|e| e.to_string())?;
        let token = env_nonempty("PIRBABA_REGISTRY_TOKEN");
        let user = env_nonempty("PIRBABA_REGISTRY_USER");
        let auth = reg::RegistryAuth::new(token, user.clone()).map_err(|e| e.to_string())?;
        if auth.token_over_plaintext(&location) {
            eprintln!(
                "{}",
                lang.msg(
                    "warning: registry token will be sent over plain HTTP; \
                     use HTTPS or a local registry for anything sensitive",
                    "sotorko: registry token plain HTTP diye jabe; \
                     songbedonshil kichur jonno HTTPS ba local registry bebohar koro",
                    "সতর্কতা: রেজিস্ট্রি টোকেন plain HTTP দিয়ে যাবে; \
                     সংবেদনশীল কিছুর জন্য HTTPS বা local রেজিস্ট্রি ব্যবহার করো",
                )
            );
        }
        Ok(Ctx {
            lang,
            location,
            auth,
            user,
            sign_key: env_nonempty("PIRBABA_SIGNING_KEY"),
            sign_seed_present: env_nonempty("PIRBABA_ED25519_SEED").is_some(),
            verify_pubkey: verify_pubkey
                .map(|s| s.to_string())
                .or_else(|| env_nonempty("PIRBABA_ED25519_PUBKEY")),
        })
    }

    fn verify_keys(&self) -> R<reg::VerifyKeys> {
        let trusted_ed25519 = match &self.verify_pubkey {
            None => None,
            Some(hex) => {
                let bytes = reg::hex_decode(hex)
                    .ok()
                    .filter(|b| b.len() == 32)
                    .ok_or_else(|| {
                        "trusted Ed25519 pubkey must be 64 hex characters".to_string()
                    })?;
                let mut key = [0u8; 32];
                key.copy_from_slice(&bytes);
                Some(key)
            }
        };
        Ok(reg::VerifyKeys {
            hmac_key: self.sign_key.as_ref().map(|k| k.as_bytes().to_vec()),
            ed25519_pubkey: trusted_ed25519,
        })
    }

    fn require_transport(&self) -> R<()> {
        if self.location.is_https() {
            return Err(
                "https registry transport is not implemented in the Rust compiler yet \
                 (zero-dependency crate, no TLS stack; certificate and hostname \
                 verification must not be faked) — use a local registry path or \
                 http://localhost, or the assembly compiler for the hosted registry"
                    .to_string(),
            );
        }
        Ok(())
    }

    fn local_root(&self) -> Option<PathBuf> {
        match &self.location {
            reg::RegistryLocation::Local { path } => Some(PathBuf::from(path)),
            _ => None,
        }
    }

    fn display_location(&self) -> String {
        self.location.base()
    }
}

/// Plain-HTTP transport over `TcpStream`, executing the
/// core's wire rendering exactly (including the shipped
/// `Host: registry` quirk). The core location parser only
/// admits localhost / dotted-IPv4 for plain HTTP.
struct HttpTransport {
    host: String,
    port: u16,
}

impl reg::Transport for HttpTransport {
    fn execute(
        &mut self,
        request: &reg::HttpRequest,
    ) -> reg::Result<reg::HttpResponse> {
        let mut stream =
            TcpStream::connect((self.host.as_str(), self.port)).map_err(|e| {
                reg::RegistryError::Transport(format!(
                    "cannot connect to registry {}:{}: {e}",
                    self.host, self.port
                ))
            })?;
        stream.write_all(&request.render_wire()).map_err(|e| {
            reg::RegistryError::Transport(format!("cannot send registry request: {e}"))
        })?;
        let mut raw = Vec::new();
        let mut buf = [0u8; 16384];
        loop {
            let n = stream.read(&mut buf).map_err(|e| {
                reg::RegistryError::Transport(format!(
                    "cannot read registry response: {e}"
                ))
            })?;
            if n == 0 {
                break;
            }
            raw.extend_from_slice(&buf[..n]);
            if raw.len() > 64 * 1024 * 1024 {
                return Err(reg::RegistryError::Transport(
                    "registry response exceeds 64 MiB".to_string(),
                ));
            }
        }
        reg::parse_http_response(&raw)
    }
}

fn http_execute(ctx: &Ctx, request: &reg::HttpRequest) -> R<reg::HttpResponse> {
    let (host, port) = match &ctx.location {
        reg::RegistryLocation::Http { host, port, .. } => (host.clone(), *port),
        _ => return Err("registry is not plain HTTP".to_string()),
    };
    let mut transport = HttpTransport { host, port };
    use reg::Transport as _;
    transport.execute(request).map_err(|e| e.to_string())
}

fn expect_ok(resp: &reg::HttpResponse, what: &str) -> R<()> {
    if matches!(resp.status, 200 | 201 | 204) {
        Ok(())
    } else {
        Err(format!(
            "registry refused {what}: HTTP {} {}",
            resp.status,
            String::from_utf8_lossy(&resp.body).trim()
        ))
    }
}

/// Walk a package tree collecting publishable files as
/// (relative path, bytes), sorted, skipping the names the
/// core marks unpublishable (`vendor`, `.git`, lockfiles,
/// sidecars, ...). Symlinks are not followed.
fn walk_publishable(root: &Path) -> R<Vec<(String, Vec<u8>)>> {
    fn walk(dir: &Path, rel: &str, depth: usize, out: &mut Vec<(String, Vec<u8>)>) -> R<()> {
        if depth > 8 {
            return Err(format!(
                "package tree deeper than 8 levels under {}: recursive or stale vendor copy?",
                dir.display()
            ));
        }
        let entries = std::fs::read_dir(dir)
            .map_err(|e| format!("cannot read {}: {e}", dir.display()))?;
        let mut names: Vec<(String, PathBuf, bool)> = Vec::new();
        for entry in entries {
            let entry = entry.map_err(|e| format!("cannot read {}: {e}", dir.display()))?;
            let name = entry.file_name().to_string_lossy().to_string();
            let file_type = entry
                .file_type()
                .map_err(|e| format!("cannot stat {}: {e}", entry.path().display()))?;
            if file_type.is_symlink() {
                continue;
            }
            names.push((name, entry.path(), file_type.is_dir()));
        }
        names.sort();
        for (name, path, is_dir) in names {
            if reg::is_skipped_name(&name) {
                continue;
            }
            let child_rel = if rel.is_empty() {
                name.clone()
            } else {
                format!("{rel}/{name}")
            };
            if is_dir {
                walk(&path, &child_rel, depth + 1, out)?;
            } else if reg::is_publishable_file(&child_rel) {
                let bytes = std::fs::read(&path)
                    .map_err(|e| format!("cannot read {}: {e}", path.display()))?;
                out.push((child_rel, bytes));
            }
            if out.len() > 1024 {
                return Err(
                    "more than 1024 package files: recursive or stale vendor copy?"
                        .to_string(),
                );
            }
        }
        Ok(())
    }
    let mut out = Vec::new();
    walk(root, "", 0, &mut out)?;
    out.sort_by(|a, b| a.0.cmp(&b.0));
    Ok(out)
}

fn read_sidecar(dir: &Path, name: &str) -> Option<String> {
    std::fs::read_to_string(dir.join(name))
        .ok()
        .map(|s| s.trim().to_string())
        .filter(|s| !s.is_empty())
}

fn execute_local_actions(actions: &[reg::LocalAction]) -> R<()> {
    for action in actions {
        match action {
            reg::LocalAction::WriteFile {
                path,
                contents,
                must_not_exist,
            } => {
                let path = Path::new(path);
                if *must_not_exist && path.exists() {
                    return Err(format!(
                        "registry file already exists (versions are immutable): {}",
                        path.display()
                    ));
                }
                if let Some(parent) = path.parent() {
                    std::fs::create_dir_all(parent)
                        .map_err(|e| format!("cannot create {}: {e}", parent.display()))?;
                }
                std::fs::write(path, contents)
                    .map_err(|e| format!("cannot write {}: {e}", path.display()))?;
            }
        }
    }
    Ok(())
}

fn http_transport(ctx: &Ctx) -> R<HttpTransport> {
    match &ctx.location {
        reg::RegistryLocation::Http { host, port, .. } => Ok(HttpTransport {
            host: host.clone(),
            port: *port,
        }),
        _ => Err("registry is not plain HTTP".to_string()),
    }
}

/// Index entries from a local registry's version directories
/// and sidecars (the `.pirbaba-index/<name>` cache is
/// self-healing output, never the resolution input).
fn local_index_entries(root: &Path, name: &str) -> Vec<reg::IndexEntry> {
    let pkg_dir = root.join(name);
    let mut entries = Vec::new();
    let Ok(read) = std::fs::read_dir(&pkg_dir) else {
        return entries;
    };
    for entry in read.flatten() {
        let version_raw = entry.file_name().to_string_lossy().to_string();
        let Ok(version) = reg::Version::parse(&version_raw) else {
            continue;
        };
        if !entry.path().is_dir() {
            continue;
        }
        let dir = entry.path();
        entries.push(reg::IndexEntry {
            version,
            version_raw,
            yanked: read_sidecar(&dir, ".pirbaba-yanked").as_deref() == Some("1"),
            checksum: read_sidecar(&dir, ".pirbaba-checksum")
                .and_then(|s| reg::Checksum::parse(&s).ok()),
            signature: read_sidecar(&dir, ".pirbaba-signature")
                .and_then(|s| reg::Signature::parse(&s).ok()),
            description: read_sidecar(&dir, ".pirbaba-description").unwrap_or_default(),
        });
    }
    entries.sort_by_key(|e| e.version);
    entries
}

fn index_of(ctx: &Ctx, name: &str) -> R<Option<Vec<reg::IndexEntry>>> {
    if !reg::valid_package_name(name) {
        return Err(format!("invalid package name `{name}`"));
    }
    if let Some(root) = ctx.local_root() {
        if !root.join(name).is_dir() {
            return Ok(None);
        }
        return Ok(Some(local_index_entries(&root, name)));
    }
    let mut transport = http_transport(ctx)?;
    reg::fetch_index(&mut transport, &ctx.location, Some(&ctx.auth), name)
        .map_err(|e| e.to_string())
}

/// Regenerate the local sparse-index cache from version
/// directories, as publish/yank/unyank/info/search do in
/// assembly. Best-effort: the cache never drives resolution.
fn refresh_local_index(ctx: &Ctx, name: &str) {
    if let Some(root) = ctx.local_root() {
        let entries = local_index_entries(&root, name);
        let dir = root.join(".pirbaba-index");
        if std::fs::create_dir_all(&dir).is_ok() {
            let _ = std::fs::write(dir.join(name), reg::render_index(&entries));
        }
    }
}

fn owners_of(ctx: &Ctx, name: &str) -> R<Vec<String>> {
    if !reg::valid_package_name(name) {
        return Err(format!("invalid package name `{name}`"));
    }
    if let Some(root) = ctx.local_root() {
        return match read_sidecar(&root.join(name), ".pirbaba-owners") {
            Some(text) => reg::parse_owners(&text).map_err(|e| e.to_string()),
            None => Ok(Vec::new()),
        };
    }
    let request = reg::plan_owners_get(&ctx.location, Some(&ctx.auth), name)
        .map_err(|e| e.to_string())?;
    let resp = http_execute(ctx, &request)?;
    if resp.status == 404 {
        return Ok(Vec::new());
    }
    expect_ok(&resp, "owners fetch")?;
    let text = String::from_utf8_lossy(&resp.body).to_string();
    reg::parse_owners(&text).map_err(|e| e.to_string())
}

struct PackageData {
    files: Vec<(String, Vec<u8>)>,
    artifacts: Vec<(reg::Target, Vec<u8>, Option<reg::Signature>)>,
    meta: reg::PackageMeta,
}

fn local_meta(root: &Path, name: &str, version_raw: &str) -> reg::PackageMeta {
    let dir = root.join(name).join(version_raw);
    let mut meta = reg::PackageMeta {
        checksum: read_sidecar(&dir, ".pirbaba-checksum")
            .and_then(|s| reg::Checksum::parse(&s).ok()),
        signature: read_sidecar(&dir, ".pirbaba-signature")
            .and_then(|s| reg::Signature::parse(&s).ok()),
        yanked: read_sidecar(&dir, ".pirbaba-yanked").as_deref() == Some("1"),
        owners: read_sidecar(&root.join(name), ".pirbaba-owners")
            .and_then(|s| reg::parse_owners(&s).ok())
            .unwrap_or_default(),
        description: read_sidecar(&dir, ".pirbaba-description"),
        license: read_sidecar(&dir, ".pirbaba-license"),
        prebuilt: Vec::new(),
        extra: BTreeMap::new(),
    };
    for (target, bytes, signature) in local_artifacts(&dir) {
        meta.prebuilt.push(reg::PrebuiltMeta {
            target,
            abi: reg::PRLIB_ABI,
            checksum: reg::Checksum::of(&bytes),
            signature,
            compiler: reg::parse_prlib(&bytes)
                .map(|p| p.meta.compiler)
                .unwrap_or_else(|_| reg::SHIPPED_COMPILER_VERSION.to_string()),
        });
    }
    meta
}

fn local_artifacts(
    version_dir: &Path,
) -> Vec<(reg::Target, Vec<u8>, Option<reg::Signature>)> {
    let mut out = Vec::new();
    for target in reg::Target::ALL {
        let path = version_dir.join(target.relpath());
        if let Ok(bytes) = std::fs::read(&path) {
            let signature = std::fs::read_to_string(format!("{}.signature", path.display()))
                .ok()
                .and_then(|s| reg::Signature::parse(s.trim()).ok());
            out.push((target, bytes, signature));
        }
    }
    out
}

fn meta_of(ctx: &Ctx, name: &str, version_raw: &str) -> R<Option<reg::PackageMeta>> {
    if let Some(root) = ctx.local_root() {
        if !root.join(name).join(version_raw).is_dir() {
            return Ok(None);
        }
        return Ok(Some(local_meta(&root, name, version_raw)));
    }
    let mut transport = http_transport(ctx)?;
    reg::fetch_meta(
        &mut transport,
        &ctx.location,
        Some(&ctx.auth),
        name,
        version_raw,
    )
    .map_err(|e| e.to_string())
}

fn package_data(ctx: &Ctx, name: &str, version_raw: &str) -> R<PackageData> {
    if let Some(root) = ctx.local_root() {
        let dir = root.join(name).join(version_raw);
        if !dir.is_dir() {
            return Err(format!(
                "package {name}@{version_raw} not found in registry {}",
                ctx.display_location()
            ));
        }
        return Ok(PackageData {
            files: walk_publishable(&dir)?,
            artifacts: local_artifacts(&dir),
            meta: local_meta(&root, name, version_raw),
        });
    }
    let meta = meta_of(ctx, name, version_raw)?.ok_or_else(|| {
        format!(
            "package {name}@{version_raw} not found in registry {}",
            ctx.display_location()
        )
    })?;
    let request = reg::plan_files_request(&ctx.location, Some(&ctx.auth), name, version_raw)
        .map_err(|e| e.to_string())?;
    let resp = http_execute(ctx, &request)?;
    expect_ok(&resp, "files list fetch")?;
    let list = reg::parse_files_list(&String::from_utf8_lossy(&resp.body))
        .map_err(|e| e.to_string())?;
    let mut files = Vec::new();
    let mut artifacts = Vec::new();
    for rel in list {
        let request =
            reg::plan_file_request(&ctx.location, Some(&ctx.auth), name, version_raw, &rel)
                .map_err(|e| e.to_string())?;
        let resp = http_execute(ctx, &request)?;
        expect_ok(&resp, "file fetch")?;
        if let Some(rest) = rel.strip_prefix("prebuilt/") {
            if let Some(target_name) = rest
                .strip_suffix(".prlib")
                .and_then(|s| s.rsplit_once("-abi").map(|(t, _)| t))
            {
                if let Some(target) = reg::Target::from_name(target_name) {
                    let signature = meta.prebuilt_for(target).and_then(|m| m.signature);
                    artifacts.push((target, resp.body, signature));
                    continue;
                }
            }
        }
        if reg::is_publishable_file(rel.rsplit('/').next().unwrap_or(&rel)) {
            files.push((rel, resp.body));
        }
    }
    files.sort_by(|a, b| a.0.cmp(&b.0));
    Ok(PackageData {
        files,
        artifacts,
        meta,
    })
}

fn cmd_search(ctx: &Ctx, query: &str) -> R<i32> {
    let mut results: Vec<reg::SearchEntry> = Vec::new();
    if let Some(root) = ctx.local_root() {
        let needle = query.to_lowercase();
        if let Ok(read) = std::fs::read_dir(&root) {
            let mut names: Vec<String> = read
                .flatten()
                .map(|e| e.file_name().to_string_lossy().to_string())
                .filter(|n| reg::valid_package_name(n) && root.join(n).is_dir())
                .collect();
            names.sort();
            for name in names {
                let entries = local_index_entries(&root, &name);
                let Some(best) = entries
                    .iter()
                    .filter(|e| !e.yanked)
                    .max_by_key(|e| e.version)
                    .or_else(|| entries.iter().max_by_key(|e| e.version))
                else {
                    continue;
                };
                if name.to_lowercase().contains(&needle)
                    || best.description.to_lowercase().contains(&needle)
                {
                    refresh_local_index(ctx, &name);
                    results.push(reg::SearchEntry {
                        name,
                        version: best.version,
                        version_raw: best.version_raw.clone(),
                        yanked: best.yanked,
                        description: best.description.clone(),
                    });
                }
            }
        }
    } else {
        let request = reg::plan_search_request(&ctx.location, Some(&ctx.auth), query)
            .map_err(|e| e.to_string())?;
        let resp = http_execute(ctx, &request)?;
        if resp.status != 404 {
            expect_ok(&resp, "search")?;
            results = reg::parse_search_results(&String::from_utf8_lossy(&resp.body))
                .map_err(|e| e.to_string())?;
        }
    }
    if results.is_empty() {
        println!(
            "{}",
            ctx.lang.msg(
                &format!("no packages match: {query}"),
                &format!("kono package mile ni: {query}"),
                &format!("কোনো প্যাকেজ মেলেনি: {query}"),
            )
        );
        return Ok(0);
    }
    for entry in &results {
        let yanked = if entry.yanked {
            ctx.lang.msg(" (yanked)", " (batil)", " (বাতিল)")
        } else {
            ""
        };
        if entry.description.is_empty() {
            println!("{} {}{yanked}", entry.name, entry.version_raw);
        } else {
            println!(
                "{} {}{yanked} {}",
                entry.name, entry.version_raw, entry.description
            );
        }
    }
    Ok(0)
}

fn cmd_info(ctx: &Ctx, name: &str) -> R<i32> {
    let entries = index_of(ctx, name)?.ok_or_else(|| {
        format!(
            "package {name} not found in registry {}",
            ctx.display_location()
        )
    })?;
    refresh_local_index(ctx, name);
    let latest = entries.iter().max_by_key(|e| e.version);
    let meta = match latest {
        Some(e) => meta_of(ctx, name, &e.version_raw)?,
        None => None,
    };
    let lang = ctx.lang;
    println!("{} {name}", lang.msg("name:", "naam:", "নাম:"));
    if let Some(desc) = meta
        .as_ref()
        .and_then(|m| m.description.clone())
        .filter(|d| !d.is_empty())
        .or_else(|| latest.map(|e| e.description.clone()).filter(|d| !d.is_empty()))
    {
        println!(
            "{} {desc}",
            lang.msg("description:", "bornona:", "বর্ণনা:")
        );
    }
    if let Some(license) = meta.as_ref().and_then(|m| m.license.clone()) {
        println!("{} {license}", lang.msg("license:", "license:", "লাইসেন্স:"));
    }
    let owners = meta
        .as_ref()
        .map(|m| m.owners.clone())
        .filter(|o| !o.is_empty())
        .unwrap_or_else(|| owners_of(ctx, name).unwrap_or_default());
    if !owners.is_empty() {
        println!(
            "{} {}",
            lang.msg("owners:", "malik:", "মালিক:"),
            owners.join(", ")
        );
    }
    println!("{}", lang.msg("versions:", "version-gulo:", "সংস্করণগুলো:"));
    for entry in &entries {
        let yanked = if entry.yanked {
            lang.msg(" (yanked)", " (batil)", " (বাতিল)")
        } else {
            ""
        };
        let checksum = entry
            .checksum
            .map(|c| c.to_string())
            .unwrap_or_else(|| "-".to_string());
        let signed = if entry.signature.is_some() {
            lang.msg(" signed", " shakkhor-kora", " স্বাক্ষর-করা")
        } else {
            ""
        };
        println!("  {}{yanked} {checksum}{signed}", entry.version_raw);
    }
    Ok(0)
}

fn cmd_owners(ctx: &Ctx, req: &RegistryRequest, name: &str) -> R<i32> {
    let current = owners_of(ctx, name)?;
    if req.add_owner.is_none() && req.remove_owner.is_none() {
        if current.is_empty() {
            println!(
                "{}",
                ctx.lang.msg(
                    &format!("no owners recorded for {name}"),
                    &format!("malik lekha nai: {name}"),
                    &format!("মালিক লেখা নেই: {name}"),
                )
            );
        } else {
            println!(
                "{}",
                ctx.lang.msg(
                    &format!("owners of {name}: {}", current.join(", ")),
                    &format!("malik: {name}: {}", current.join(", ")),
                    &format!("মালিক: {name}: {}", current.join(", ")),
                )
            );
        }
        return Ok(0);
    }
    let user = ctx
        .user
        .clone()
        .ok_or_else(|| "editing owners requires --user (or PIRBABA_REGISTRY_USER)".to_string())?;
    let next = reg::update_owners(
        &current,
        &user,
        req.add_owner.as_deref(),
        req.remove_owner.as_deref(),
    )
    .map_err(|e| e.to_string())?;
    if ctx.local_root().is_some() {
        let action = reg::plan_owners_local(&ctx.location, name, &next)
            .map_err(|e| e.to_string())?;
        execute_local_actions(&[action])?;
    } else {
        let request = reg::plan_owners_put(&ctx.location, Some(&ctx.auth), name, &next)
            .map_err(|e| e.to_string())?;
        let resp = http_execute(ctx, &request)?;
        expect_ok(&resp, "owners update")?;
    }
    println!(
        "{}",
        ctx.lang.msg(
            &format!("owners of {name}: {}", next.join(", ")),
            &format!("malik: {name}: {}", next.join(", ")),
            &format!("মালিক: {name}: {}", next.join(", ")),
        )
    );
    Ok(0)
}

fn parse_name_version(spec: &str) -> R<(String, String)> {
    let (name, version) = spec
        .rsplit_once('@')
        .ok_or_else(|| format!("expected name@version, got `{spec}`"))?;
    if !reg::valid_package_name(name) {
        return Err(format!("invalid package name `{name}`"));
    }
    reg::Version::parse(version).map_err(|e| e.to_string())?;
    Ok((name.to_string(), version.to_string()))
}

fn cmd_yank(ctx: &Ctx, spec: &str, yanked: bool) -> R<i32> {
    let (name, version) = parse_name_version(spec)?;
    if meta_of(ctx, &name, &version)?.is_none() {
        return Err(format!(
            "package {name}@{version} not found in registry {}",
            ctx.display_location()
        ));
    }
    let owners = owners_of(ctx, &name)?;
    if ctx.local_root().is_some() {
        let action = reg::plan_yank_local(
            &ctx.location,
            &owners,
            ctx.user.as_deref(),
            &name,
            &version,
            yanked,
        )
        .map_err(|e| e.to_string())?;
        execute_local_actions(&[action])?;
    } else {
        let request = reg::plan_yank_remote(
            &ctx.location,
            Some(&ctx.auth),
            &owners,
            &name,
            &version,
            yanked,
        )
        .map_err(|e| e.to_string())?;
        let resp = http_execute(ctx, &request)?;
        expect_ok(&resp, "yank update")?;
    }
    refresh_local_index(ctx, &name);
    if yanked {
        println!(
            "{}",
            ctx.lang.msg(
                &format!(
                    "yanked {name} {version} (excluded from new resolution; \
                     existing locks still fetch)"
                ),
                &format!(
                    "batil holo {name} {version} (notun resolution theke bad; \
                     purono lock ekhono fetch kore)"
                ),
                &format!(
                    "বাতিল হলো {name} {version} (নতুন রেজোলিউশন থেকে বাদ; \
                     পুরনো lock এখনো fetch করে)"
                ),
            )
        );
    } else {
        println!(
            "{}",
            ctx.lang.msg(
                &format!("unyanked {name} {version}"),
                &format!("batil tola holo {name} {version}"),
                &format!("বাতিল তোলা হলো {name} {version}"),
            )
        );
    }
    Ok(0)
}

fn read_manifest() -> R<(String, reg::Manifest)> {
    let text = std::fs::read_to_string("pirbaba.toml")
        .map_err(|_| "pirbaba.toml not found".to_string())?;
    let manifest = reg::Manifest::parse(&text).map_err(|e| e.to_string())?;
    Ok((text, manifest))
}

fn cmd_publish(ctx: &Ctx, req: &RegistryRequest) -> R<i32> {
    if req.prebuilt {
        return Err(
            "publish --prebuilt is not implemented in the Rust compiler yet \
             (the native IFACE/OBJ partitioner that produces .prlib sections \
             is not in this compiler; .prlib parse/verify/select/inspect/extract \
             are wired, and the assembly compiler publishes prebuilt libraries)"
                .to_string(),
        );
    }
    if ctx.sign_seed_present {
        return Err(
            "Ed25519 signing (--sign-seed / PIRBABA_ED25519_SEED) is not implemented \
             in the Rust compiler yet (the registry core is verify-only and its \
             field arithmetic is not constant-time, so it must not be reused on a \
             signing path); refusing to publish unsigned instead — use --sign-key \
             for HMAC-SHA256 or the assembly compiler for Ed25519"
                .to_string(),
        );
    }
    let (_text, manifest) = read_manifest()?;
    let (name, version) = manifest
        .validate_for_publish()
        .map_err(|e| e.to_string())?;
    let (name, version) = (name.to_string(), version.to_string());
    if !Path::new("src/lib.prr").is_file() {
        return Err("package has no src/lib.prr library entry".to_string());
    }
    let files = walk_publishable(Path::new("."))?;
    let checksum = reg::tree_checksum(&files).map_err(|e| e.to_string())?;
    let existing_owners = owners_of(ctx, &name)?;
    reg::authorize_owner(&existing_owners, ctx.user.as_deref())
        .map_err(|e| e.to_string())?;
    let owners = if existing_owners.is_empty() {
        ctx.user.clone().into_iter().collect()
    } else {
        existing_owners
    };
    let signature = ctx.sign_key.as_ref().map(|key| {
        reg::sign_hmac_message(
            key.as_bytes(),
            &reg::package_signature_message(&name, &version, &checksum.hex()),
        )
    });
    let meta = reg::PackageMeta {
        checksum: Some(checksum),
        signature,
        yanked: false,
        owners,
        description: manifest.description.clone(),
        license: manifest.license.clone(),
        prebuilt: Vec::new(),
        extra: BTreeMap::new(),
    };
    if let Some(root) = ctx.local_root() {
        if root.join(&name).join(&version).exists() {
            return Err(format!(
                "{name} {version} is already published (versions are immutable)"
            ));
        }
        let actions = reg::plan_publish_local(&ctx.location, &manifest, &meta, &files, &[])
            .map_err(|e| e.to_string())?;
        execute_local_actions(&actions)?;
        refresh_local_index(ctx, &name);
    } else {
        let plan = reg::plan_publish_remote(
            &ctx.location,
            Some(&ctx.auth),
            &manifest,
            &meta,
            &files,
            &[],
        )
        .map_err(|e| e.to_string())?;
        for request in &plan.requests {
            let resp = http_execute(ctx, request)?;
            if resp.status == 409 {
                return Err(format!(
                    "{name} {version} is already published (versions are immutable)"
                ));
            }
            expect_ok(&resp, "publish")?;
        }
    }
    let signed = signature.is_some();
    println!(
        "{}",
        ctx.lang.msg(
            &format!(
                "published {name} {version} to {} {}",
                ctx.display_location(),
                if signed {
                    "(signed)"
                } else {
                    "(unsigned: no signing key)"
                }
            ),
            &format!(
                "prokash holo {name} {version} ekhane: {} {}",
                ctx.display_location(),
                if signed {
                    "(shakkhor-kora)"
                } else {
                    "(shakkhor-chhara: chabi nai)"
                }
            ),
            &format!(
                "প্রকাশ হলো {name} {version} এখানে: {} {}",
                ctx.display_location(),
                if signed {
                    "(স্বাক্ষর-করা)"
                } else {
                    "(স্বাক্ষর-ছাড়া: চাবি নেই)"
                }
            ),
        )
    );
    Ok(0)
}

fn edit_dependency(text: &str, name: &str, req: &str) -> String {
    let line = format!("{name} = \"{req}\"");
    let mut lines: Vec<String> = text.lines().map(|l| l.to_string()).collect();
    let mut in_deps = false;
    let mut deps_header: Option<usize> = None;
    for (i, raw) in lines.iter().enumerate() {
        let trimmed = raw.trim();
        if trimmed.starts_with('[') {
            in_deps = trimmed == "[dependencies]";
            if in_deps {
                deps_header = Some(i);
            }
            continue;
        }
        if in_deps {
            if let Some((key, _)) = trimmed.split_once('=') {
                if key.trim() == name {
                    lines[i] = line;
                    let mut out = lines.join("\n");
                    out.push('\n');
                    return out;
                }
            }
        }
    }
    if let Some(header) = deps_header {
        lines.insert(header + 1, line);
        let mut out = lines.join("\n");
        out.push('\n');
        return out;
    }
    let mut out = text.to_string();
    if !out.is_empty() && !out.ends_with('\n') {
        out.push('\n');
    }
    out.push_str(&format!("[dependencies]\n{line}\n"));
    out
}

fn cmd_add(ctx: &Ctx, req: &RegistryRequest, spec: &str) -> R<i32> {
    let (name, req_text) = match spec.rsplit_once('@') {
        Some((name, req)) if !req.is_empty() => (name.to_string(), Some(req.to_string())),
        _ => (spec.to_string(), None),
    };
    if !reg::valid_package_name(&name) {
        return Err(format!("invalid package name `{name}`"));
    }
    let (original, _manifest) = read_manifest()?;
    let req_text = match req_text {
        Some(r) => r,
        None => {
            let entries = index_of(ctx, &name)?.ok_or_else(|| {
                format!(
                    "package {name} not found in registry {}",
                    ctx.display_location()
                )
            })?;
            let best = entries
                .iter()
                .filter(|e| !e.yanked)
                .max_by_key(|e| e.version)
                .ok_or_else(|| format!("no non-yanked version of {name}"))?;
            format!("^{}", best.version_raw)
        }
    };
    reg::VersionReq::parse(&req_text).map_err(|e| e.to_string())?;
    let edited = edit_dependency(&original, &name, &req_text);
    std::fs::write("pirbaba.toml", &edited)
        .map_err(|e| format!("cannot write pirbaba.toml: {e}"))?;
    let policy = req.prebuilt_policy.unwrap_or(CliPolicy::Auto);
    if let Err(e) = ensure(ctx, false, policy, false, false) {
        let _ = std::fs::write("pirbaba.toml", &original);
        return Err(e);
    }
    println!(
        "{}",
        ctx.lang.msg(
            &format!("added {name} {req_text}"),
            &format!("jog holo {name} {req_text}"),
            &format!("যোগ হলো {name} {req_text}"),
        )
    );
    Ok(0)
}

fn write_tree(base: &Path, files: &[(String, Vec<u8>)]) -> R<()> {
    for (rel, bytes) in files {
        if !reg::is_safe_rel_path(rel) {
            return Err(format!("unsafe package path `{rel}`"));
        }
        let path = base.join(rel);
        if let Some(parent) = path.parent() {
            std::fs::create_dir_all(parent)
                .map_err(|e| format!("cannot create {}: {e}", parent.display()))?;
        }
        std::fs::write(&path, bytes)
            .map_err(|e| format!("cannot write {}: {e}", path.display()))?;
    }
    Ok(())
}

fn vendor_package(
    name: &str,
    files: &[(String, Vec<u8>)],
    checksum: &reg::Checksum,
) -> R<PathBuf> {
    let base = Path::new("vendor").join(name);
    if base.exists() {
        std::fs::remove_dir_all(&base)
            .map_err(|e| format!("cannot replace {}: {e}", base.display()))?;
    }
    std::fs::create_dir_all(&base)
        .map_err(|e| format!("cannot create {}: {e}", base.display()))?;
    write_tree(&base, files)?;
    std::fs::write(base.join(".pirbaba-checksum"), format!("{checksum}\n"))
        .map_err(|e| format!("cannot write checksum stamp: {e}"))?;
    Ok(base)
}


/// Vendored copy that still matches its checksum stamp and
/// the expected (lock/index) checksum: assembly's lenient
/// vendor-fresh path, so a build works from `vendor/` +
/// `pirbaba.lock` even when the registry is unreachable.
/// A tampered or stale vendor tree is never trusted — the
/// tree checksum is recomputed, not just the stamp read.
fn vendored_fresh(name: &str, expected: Option<reg::Checksum>) -> Option<PackageData> {
    let expected = expected?;
    let base = Path::new("vendor").join(name);
    let stamp = read_sidecar(&base, ".pirbaba-checksum")?;
    if reg::Checksum::parse(&stamp).ok()? != expected {
        return None;
    }
    let files = walk_publishable(&base).ok()?;
    if reg::tree_checksum(&files).ok()? != expected {
        return None;
    }
    Some(PackageData {
        artifacts: local_artifacts(&base),
        files,
        meta: reg::PackageMeta {
            checksum: Some(expected),
            ..Default::default()
        },
    })
}

struct PathPackage {
    name: String,
    version: reg::Version,
    version_raw: String,
    path: String,
    files: Vec<(String, Vec<u8>)>,
    checksum: reg::Checksum,
    dep_names: Vec<String>,
}

/// Resolve, verify, vendor and lock every dependency in
/// `pirbaba.toml` (assembly `reg_ensure`). Existing lock
/// entries that still satisfy the requirements win, so a
/// yanked locked version still fetches; `force` (update)
/// re-resolves to the highest satisfying versions. Checksum
/// or signature failure is a hard error, never a fallback.
fn ensure(
    ctx: &Ctx,
    force: bool,
    policy: CliPolicy,
    print_no_deps: bool,
    lenient_vendor: bool,
) -> R<()> {
    let (_text, manifest) = read_manifest()?;
    if manifest.dependencies.is_empty() {
        if print_no_deps {
            println!(
                "{}",
                ctx.lang.msg(
                    "no dependencies",
                    "kono dependency nai",
                    "কোনো ডিপেন্ডেন্সি নেই",
                )
            );
        }
        return Ok(());
    }
    let old_lock = std::fs::read_to_string("pirbaba.lock")
        .ok()
        .and_then(|text| reg::Lockfile::parse(&text).ok());

    let mut reqs: Vec<(String, reg::VersionReq)> = Vec::new();
    let mut path_queue: Vec<reg::Dependency> = Vec::new();
    for dep in &manifest.dependencies {
        if dep.is_path() {
            path_queue.push(dep.clone());
        } else {
            reqs.push((
                dep.name.clone(),
                dep.req.unwrap_or_else(|| {
                    reg::VersionReq::parse("*").expect("star requirement parses")
                }),
            ));
        }
    }

    // Path dependencies (and their transitive requirements).
    let mut path_packages: Vec<PathPackage> = Vec::new();
    let mut queue_index = 0;
    while queue_index < path_queue.len() {
        let dep = path_queue[queue_index].clone();
        queue_index += 1;
        if path_packages.iter().any(|p| p.name == dep.name) {
            continue;
        }
        let path = dep.path.clone().unwrap_or_default();
        let dep_manifest_text =
            std::fs::read_to_string(Path::new(&path).join("pirbaba.toml")).map_err(|_| {
                format!("path dependency not found: {} ({path})", dep.name)
            })?;
        let dep_manifest =
            reg::Manifest::parse(&dep_manifest_text).map_err(|e| e.to_string())?;
        let version = dep_manifest
            .version
            .ok_or_else(|| format!("path dependency {} has no version", dep.name))?;
        let version_raw = dep_manifest
            .version_raw
            .clone()
            .unwrap_or_else(|| version.to_string());
        let files = walk_publishable(Path::new(&path))?;
        let checksum = reg::tree_checksum(&files).map_err(|e| e.to_string())?;
        let mut dep_names = Vec::new();
        for sub in &dep_manifest.dependencies {
            dep_names.push(sub.name.clone());
            if sub.is_path() {
                path_queue.push(sub.clone());
            } else if let Some(req) = sub.req {
                reqs.push((sub.name.clone(), req));
            }
        }
        path_packages.push(PathPackage {
            name: dep.name.clone(),
            version,
            version_raw,
            path,
            files,
            checksum,
            dep_names,
        });
    }

    // Registry resolution, expanding transitive requirements
    // to a fixpoint (one version per name).
    let mut selected: BTreeMap<String, reg::IndexEntry> = BTreeMap::new();
    let mut data_cache: BTreeMap<String, PackageData> = BTreeMap::new();
    let mut expanded: BTreeMap<String, String> = BTreeMap::new();
    let mut dep_names_of: BTreeMap<String, Vec<String>> = BTreeMap::new();
    for _round in 0..32 {
        let mut changed = false;
        let names: Vec<String> = {
            let mut seen: Vec<String> = Vec::new();
            for (name, _) in &reqs {
                if !seen.contains(name) {
                    seen.push(name.clone());
                }
            }
            seen
        };
        for name in &names {
            let reqs_for: Vec<reg::VersionReq> = reqs
                .iter()
                .filter(|(n, _)| n == name)
                .map(|(_, r)| *r)
                .collect();
            if let Some(current) = selected.get(name) {
                if reqs_for.iter().all(|r| r.satisfies(&current.version)) {
                    continue;
                }
            }
            let locked = if force {
                None
            } else {
                old_lock
                    .as_ref()
                    .and_then(|lock| lock.packages.iter().find(|p| &p.name == name))
                    .filter(|p| matches!(p.source, reg::LockSource::Registry))
                    .filter(|p| reqs_for.iter().all(|r| r.satisfies(&p.version)))
            };
            let entry = match locked {
                Some(pkg) => reg::IndexEntry {
                    version: pkg.version,
                    version_raw: pkg.version_raw.clone(),
                    yanked: false,
                    checksum: Some(pkg.checksum),
                    signature: pkg.signature,
                    description: String::new(),
                },
                None => {
                    let entries = index_of(ctx, name)?.ok_or_else(|| {
                        format!(
                            "package {name} not found in registry {}",
                            ctx.display_location()
                        )
                    })?;
                    reg::select_version(&entries, &reqs_for, false)
                        .cloned()
                        .ok_or_else(|| {
                            format!(
                                "no version of {name} satisfies the requirements \
                                 (registry: {})",
                                ctx.display_location()
                            )
                        })?
                }
            };
            if selected.get(name) != Some(&entry) {
                selected.insert(name.clone(), entry);
                changed = true;
            }
        }
        // Expand transitive requirements of the selection.
        let selection: Vec<(String, String)> = selected
            .iter()
            .map(|(n, e)| (n.clone(), e.version_raw.clone()))
            .collect();
        for (name, version_raw) in selection {
            if expanded.get(&name) == Some(&version_raw) {
                continue;
            }
            let key = format!("{name}@{version_raw}");
            if !data_cache.contains_key(&key) {
                let expected = selected.get(&name).and_then(|e| e.checksum);
                let data = match if lenient_vendor {
                    vendored_fresh(&name, expected)
                } else {
                    None
                } {
                    Some(data) => data,
                    None => package_data(ctx, &name, &version_raw)?,
                };
                data_cache.insert(key.clone(), data);
            }
            let data = &data_cache[&key];
            let dep_manifest = data
                .files
                .iter()
                .find(|(rel, _)| rel == "pirbaba.toml")
                .map(|(_, bytes)| {
                    reg::Manifest::parse(&String::from_utf8_lossy(bytes))
                        .map_err(|e| e.to_string())
                })
                .transpose()?
                .ok_or_else(|| format!("dependency manifest missing: {name}"))?;
            let mut dep_names = Vec::new();
            for sub in &dep_manifest.dependencies {
                dep_names.push(sub.name.clone());
                if sub.is_path() {
                    return Err(format!(
                        "path dependency {} inside registry package {name} is not \
                         supported by the Rust compiler yet",
                        sub.name
                    ));
                }
                if let Some(req) = sub.req {
                    if !reqs.contains(&(sub.name.clone(), req)) {
                        reqs.push((sub.name.clone(), req));
                        changed = true;
                    }
                }
            }
            dep_names_of.insert(name.clone(), dep_names);
            expanded.insert(name, version_raw);
        }
        if !changed {
            break;
        }
    }

    // Vendor + lock. Registry packages are checksum- and
    // signature-verified before a single byte is vendored.
    let keys = ctx.verify_keys()?;
    let mut lock_packages: Vec<reg::LockPackage> = Vec::new();
    let version_of = |name: &str,
                      selected: &BTreeMap<String, reg::IndexEntry>,
                      path_packages: &[PathPackage]|
     -> Option<String> {
        selected
            .get(name)
            .map(|e| e.version_raw.clone())
            .or_else(|| {
                path_packages
                    .iter()
                    .find(|p| p.name == name)
                    .map(|p| p.version_raw.clone())
            })
    };
    for pkg in &path_packages {
        vendor_package(&pkg.name, &pkg.files, &pkg.checksum)?;
        lock_packages.push(reg::LockPackage {
            name: pkg.name.clone(),
            version: pkg.version,
            version_raw: pkg.version_raw.clone(),
            source: reg::LockSource::Path(pkg.path.clone()),
            checksum: pkg.checksum,
            signature: None,
            prebuilt: Vec::new(),
            dependencies: pkg
                .dep_names
                .iter()
                .filter_map(|n| {
                    version_of(n, &selected, &path_packages).map(|v| format!("{n} {v}"))
                })
                .collect(),
            extra: BTreeMap::new(),
        });
    }
    for (name, entry) in &selected {
        let key = format!("{name}@{}", entry.version_raw);
        let data = match data_cache.remove(&key) {
            Some(d) => d,
            None => package_data(ctx, name, &entry.version_raw)?,
        };
        let checksum = reg::tree_checksum(&data.files).map_err(|e| e.to_string())?;
        let expected = entry.checksum.or(data.meta.checksum).ok_or_else(|| {
            format!("registry package has no checksum stamp: {name} {}", entry.version_raw)
        })?;
        if checksum != expected
            || data.meta.checksum.is_some_and(|declared| declared != checksum)
        {
            return Err(format!(
                "checksum mismatch (tampered registry content?): {name} {}",
                entry.version_raw
            ));
        }
        let signature = data.meta.signature.or(entry.signature);
        let status = reg::verify_package_signature(
            signature.as_ref(),
            name,
            &entry.version_raw,
            &checksum,
            &keys,
        )
        .map_err(|e| e.to_string())?;
        match status {
            reg::SignatureStatus::Unsigned => {
                eprintln!(
                    "{}",
                    ctx.lang.msg(
                        &format!("note: unsigned package {name} {}", entry.version_raw),
                        &format!(
                            "note: shakkhor-chhara package {name} {}",
                            entry.version_raw
                        ),
                        &format!(
                            "নোট: স্বাক্ষর-ছাড়া প্যাকেজ {name} {}",
                            entry.version_raw
                        ),
                    )
                );
            }
            reg::SignatureStatus::SignedUnverified => {
                eprintln!(
                    "{}",
                    ctx.lang.msg(
                        &format!(
                            "note: signed package {name} {} not verified (no HMAC key configured)",
                            entry.version_raw
                        ),
                        &format!(
                            "note: shakkhor-kora package {name} {} jachai hoy ni (HMAC chabi nai)",
                            entry.version_raw
                        ),
                        &format!(
                            "নোট: স্বাক্ষর-করা প্যাকেজ {name} {} যাচাই হয়নি (HMAC চাবি নেই)",
                            entry.version_raw
                        ),
                    )
                );
            }
            reg::SignatureStatus::Verified { .. } => {}
        }
        let base = vendor_package(name, &data.files, &checksum)?;
        // Prebuilt artifacts: verify/select under the policy
        // and pin what is copied into vendor/. The build still
        // compiles the vendored source — native prebuilt
        // linking is not in this compiler yet.
        let mut pins: Vec<reg::PrebuiltPin> = Vec::new();
        if policy != CliPolicy::Never {
            let mut native_selected = false;
            for (target, bytes, artifact_signature) in &data.artifacts {
                let lock_pin = old_lock
                    .as_ref()
                    .and_then(|lock| lock.packages.iter().find(|p| &p.name == name))
                    .and_then(|pkg| pkg.prebuilt_for(*target).cloned());
                let selection_ctx = reg::SelectionContext {
                    policy: policy.core(),
                    target: *target,
                    abi: reg::PRLIB_ABI,
                    compiler: reg::SHIPPED_COMPILER_VERSION.to_string(),
                    name: name.clone(),
                    version_raw: entry.version_raw.clone(),
                    source_checksum: checksum,
                    lock_pin,
                    signature: *artifact_signature,
                    keys: keys.clone(),
                    explicit_fetch: false,
                };
                match reg::select_prebuilt(Some(bytes), &selection_ctx)
                    .map_err(|e| e.to_string())?
                {
                    reg::Selection::Prebuilt { prlib, .. } => {
                        let dest = base.join(target.relpath());
                        if let Some(parent) = dest.parent() {
                            std::fs::create_dir_all(parent).map_err(|e| {
                                format!("cannot create {}: {e}", parent.display())
                            })?;
                        }
                        std::fs::write(&dest, bytes)
                            .map_err(|e| format!("cannot write {}: {e}", dest.display()))?;
                        if let Some(sig) = artifact_signature {
                            std::fs::write(
                                format!("{}.signature", dest.display()),
                                format!("{sig}\n"),
                            )
                            .map_err(|e| format!("cannot write signature sidecar: {e}"))?;
                        }
                        if target.is_native() {
                            native_selected = true;
                        }
                        pins.push(reg::PrebuiltPin {
                            target: *target,
                            abi: reg::PRLIB_ABI,
                            checksum: prlib.whole_checksum,
                            signature: *artifact_signature,
                            compiler: prlib.meta.compiler.clone(),
                        });
                    }
                    reg::Selection::Source { reason } => {
                        eprintln!(
                            "note: prebuilt artifact for {name} ({}) not used: {}",
                            target.name(),
                            reason.describe()
                        );
                    }
                }
            }
            if policy == CliPolicy::Always && !native_selected {
                let selection_ctx = reg::SelectionContext {
                    policy: policy.core(),
                    target: reg::Target::X86_64LinuxElf,
                    abi: reg::PRLIB_ABI,
                    compiler: reg::SHIPPED_COMPILER_VERSION.to_string(),
                    name: name.clone(),
                    version_raw: entry.version_raw.clone(),
                    source_checksum: checksum,
                    lock_pin: None,
                    signature: None,
                    keys: keys.clone(),
                    explicit_fetch: false,
                };
                // Errors under `always` when the native
                // artifact is absent; that is the point.
                reg::select_prebuilt(None, &selection_ctx).map_err(|e| e.to_string())?;
            }
        }
        lock_packages.push(reg::LockPackage {
            name: name.clone(),
            version: entry.version,
            version_raw: entry.version_raw.clone(),
            source: reg::LockSource::Registry,
            checksum,
            signature,
            prebuilt: pins,
            dependencies: dep_names_of
                .get(name)
                .map(|names| {
                    names
                        .iter()
                        .filter_map(|n| {
                            version_of(n, &selected, &path_packages)
                                .map(|v| format!("{n} {v}"))
                        })
                        .collect()
                })
                .unwrap_or_default(),
            extra: BTreeMap::new(),
        });
    }
    let lock = reg::Lockfile {
        packages: lock_packages,
    };
    std::fs::write("pirbaba.lock", lock.render())
        .map_err(|e| format!("cannot write pirbaba.lock: {e}"))?;
    Ok(())
}

fn cmd_inspect(lang: Lang, file: &str) -> R<i32> {
    let bytes =
        std::fs::read(file).map_err(|e| format!("cannot read {file}: {e}"))?;
    let prlib = reg::parse_prlib(&bytes).map_err(|e| e.to_string())?;
    let meta = &prlib.meta;
    println!("name={}", meta.name);
    println!("version={}", meta.version_raw);
    println!("target={}", meta.target.name());
    println!("abi={}", meta.abi);
    println!("compiler={}", meta.compiler);
    println!("runtime={}", meta.runtime);
    println!("obj_format={}", meta.obj_format);
    println!("source_checksum={}", meta.source_checksum.hex());
    for (kind, checksum) in &meta.section_checksums {
        println!("{}={}", kind.meta_key(), checksum.hex());
    }
    for (key, value) in &meta.extra {
        println!("{key}={value}");
    }
    println!(
        "{}={}",
        lang.msg("symbols", "chinho", "চিহ্ন"),
        prlib.symbols.len()
    );
    println!(
        "{}={}",
        lang.msg("checksum", "checksum", "চেকসাম"),
        prlib.whole_checksum
    );
    let signature = std::fs::read_to_string(format!("{file}.signature"))
        .map(|s| s.trim().to_string())
        .unwrap_or_else(|_| "-".to_string());
    println!(
        "{}={signature}",
        lang.msg("signature", "shakkhor", "স্বাক্ষর")
    );
    Ok(0)
}

fn cmd_extract(lang: Lang, file: &str, out: Option<&str>) -> R<i32> {
    let bytes =
        std::fs::read(file).map_err(|e| format!("cannot read {file}: {e}"))?;
    let prlib = reg::parse_prlib(&bytes).map_err(|e| e.to_string())?;
    let default_out = match prlib.meta.target {
        reg::Target::X86_64LinuxElf => "lib.o",
        reg::Target::Aarch64Linux => "lib.s",
        reg::Target::Wasm32 => "lib.wasm",
        reg::Target::X86_64Windows => "lib.dll",
        reg::Target::X86_64Macos => "lib.dylib",
    };
    let out = out.unwrap_or(default_out);
    std::fs::write(out, prlib.obj())
        .map_err(|e| format!("cannot write {out}: {e}"))?;
    println!(
        "{}",
        lang.msg(
            &format!("extracted {out} ({})", prlib.meta.target.name()),
            &format!("ber holo {out} ({})", prlib.meta.target.name()),
            &format!("বের হলো {out} ({})", prlib.meta.target.name()),
        )
    );
    Ok(0)
}

fn keygen_diagnostic(lang: Lang) -> i32 {
    eprintln!(
        "{}",
        lang.msg(
            "error: keygen is not implemented in the Rust compiler yet \
             (Ed25519 pubkey derivation/signing is not in the registry core, \
             which is verify-only and not constant-time; generating a key \
             with it would be unsafe) — use the assembly compiler's keygen",
            "bhul: keygen Rust compiler e ekhono nai \
             (Ed25519 chabi toiri/shakkhor registry core e nai, core shudhu \
             jachai kore ar constant-time na; oita diye chabi banano nirapod \
             na) — assembly compiler er keygen bebohar koro",
            "ভুল: keygen Rust কম্পাইলারে এখনো নেই \
             (Ed25519 চাবি তৈরি/স্বাক্ষর registry core-এ নেই, core শুধু \
             যাচাই করে আর constant-time না; ওটা দিয়ে চাবি বানানো নিরাপদ \
             না) — অ্যাসেম্বলি কম্পাইলারের keygen ব্যবহার করো",
        )
    );
    1
}

pub fn dispatch_registry(req: &RegistryRequest) -> i32 {
    let lang = req.lang;
    let result: R<i32> = (|| {
        match req.command {
            RegistryCommand::Inspect => {
                let file = req
                    .positionals
                    .first()
                    .ok_or_else(|| "inspect requires a .prlib file".to_string())?;
                cmd_inspect(lang, file)
            }
            RegistryCommand::Extract => {
                let file = req
                    .positionals
                    .first()
                    .ok_or_else(|| "extract requires a .prlib file".to_string())?;
                cmd_extract(lang, file, req.positionals.get(1).map(|s| s.as_str()))
            }
            RegistryCommand::Keygen => Ok(keygen_diagnostic(lang)),
            command => {
                let ctx = Ctx::from_request(req)?;
                ctx.require_transport()?;
                let positional = req.positionals.first().map(|s| s.as_str());
                match command {
                    RegistryCommand::Add => {
                        let spec = positional
                            .ok_or_else(|| "add requires a package name".to_string())?;
                        cmd_add(&ctx, req, spec)
                    }
                    RegistryCommand::Fetch => {
                        ensure(
                            &ctx,
                            false,
                            req.prebuilt_policy.unwrap_or(CliPolicy::Auto),
                            true,
                            false,
                        )?;
                        Ok(0)
                    }
                    RegistryCommand::Update => {
                        ensure(
                            &ctx,
                            true,
                            req.prebuilt_policy.unwrap_or(CliPolicy::Auto),
                            true,
                            false,
                        )?;
                        Ok(0)
                    }
                    RegistryCommand::Publish => cmd_publish(&ctx, req),
                    RegistryCommand::Yank | RegistryCommand::Unyank => {
                        let spec = positional
                            .ok_or_else(|| "yank requires name@version".to_string())?;
                        cmd_yank(&ctx, spec, command == RegistryCommand::Yank)
                    }
                    RegistryCommand::Owners => {
                        let name = positional
                            .ok_or_else(|| "owners requires a package name".to_string())?;
                        cmd_owners(&ctx, req, name)
                    }
                    RegistryCommand::Search => {
                        let query = positional
                            .ok_or_else(|| "search requires a query".to_string())?;
                        cmd_search(&ctx, query)
                    }
                    RegistryCommand::Info => {
                        let name = positional
                            .ok_or_else(|| "info requires a package name".to_string())?;
                        cmd_info(&ctx, name)
                    }
                    RegistryCommand::Inspect
                    | RegistryCommand::Extract
                    | RegistryCommand::Keygen => unreachable!("handled above"),
                }
            }
        }
    })();
    match result {
        Ok(code) => code,
        Err(detail) => fail(lang, &detail),
    }
}

pub fn dispatch_registry_auto(
    lang: Lang,
    manifest: &crate::manifest::Manifest,
    policy: Option<CliPolicy>,
    consumer: Option<&str>,
    _sign_seed: Option<&str>,
    verify_pubkey: Option<&str>,
) -> i32 {
    if let Some(spec) = consumer {
        eprintln!(
            "{}",
            lang.msg(
                &format!(
                    "error: prebuilt consumer build {spec} is not implemented in \
                     the Rust compiler yet (native prebuilt linking needs the \
                     IFACE/OBJ partitioner, which is not in this compiler; add \
                     the package as a dependency and build from vendored source, \
                     or use the assembly compiler)"
                ),
                &format!(
                    "bhul: prebuilt consumer build {spec} Rust compiler e ekhono \
                     nai (native prebuilt linking er IFACE/OBJ partitioner ei \
                     compiler e nai; package ta dependency hishebe jog kore \
                     vendor source theke build koro, ba assembly compiler \
                     bebohar koro)"
                ),
                &format!(
                    "ভুল: prebuilt consumer build {spec} Rust কম্পাইলারে এখনো \
                     নেই (native prebuilt linking-এর IFACE/OBJ partitioner এই \
                     কম্পাইলারে নেই; প্যাকেজটা ডিপেন্ডেন্সি হিসেবে যোগ করে \
                     vendor source থেকে build করো, বা অ্যাসেম্বলি কম্পাইলার \
                     ব্যবহার করো)"
                ),
            )
        );
        return 1;
    }
    let result: R<()> = (|| {
        let ctx = Ctx::for_auto(lang, manifest, verify_pubkey)?;
        ctx.require_transport()?;
        ensure(&ctx, false, policy.unwrap_or(CliPolicy::Auto), false, true)
    })();
    match result {
        Ok(()) => 0,
        Err(detail) => fail(lang, &detail),
    }
}
