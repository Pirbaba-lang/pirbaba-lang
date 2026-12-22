//! Seat H registry core tests: fixtures are in-code, modelled
//! on the shipped formats (compiler/registry.prr,
//! docs/BINARY_PACKAGES.md, RFC 8032 / 4231 vectors).

use pirbaba::registry::*;
use std::collections::BTreeMap;

fn hex(bytes: &[u8]) -> String {
    hex_encode(bytes)
}

#[test]
fn sha256_vectors() {
    assert_eq!(
        hex(&sha256_digest(b"")),
        "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
    );
    assert_eq!(
        hex(&sha256_digest(b"abc")),
        "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
    );
    // 56-byte FIPS message: padding spills into a second block.
    assert_eq!(
        hex(&sha256_digest(
            b"abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"
        )),
        "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1"
    );
}

#[test]
fn sha512_vectors() {
    assert_eq!(
        hex(&sha512_digest(b"abc")),
        "ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a\
         2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f"
            .replace(char::is_whitespace, "")
    );
    assert_eq!(
        hex(&sha512_digest(b"")),
        "cf83e1357eefb8bdf1542850d66d8007d620e4050b5715dc83f4a921d36ce9ce\
         47d0d13c5d85f2b0ff8318d2877eec2f63b931bd47417a81a538327af927da3e"
            .replace(char::is_whitespace, "")
    );
}

#[test]
fn hmac_rfc4231() {
    // Case 1
    assert_eq!(
        hex(&hmac_sha256(&[0x0b; 20], b"Hi There")),
        "b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7"
    );
    // Case 2
    assert_eq!(
        hex(&hmac_sha256(b"Jefe", b"what do ya want for nothing?")),
        "5bdcc146bf60754e6a042426089575c75a003f0896d2739839dec58b964ec3843"
    );
    // Case 6: key longer than the block size is hashed first.
    assert_eq!(
        hex(&hmac_sha256(
            &[0xaa; 131],
            b"Test Using Larger Than Block-Size Key - Hash Key First"
        )),
        "60e431591ee0b67f0d8a26aacbf5b77f8e0bc6213728c5140546040f0ee37f54"
    );
}

fn rfc8032_key() -> ([u8; 32], [u8; 64]) {
    let pubkey: [u8; 32] =
        hex_decode("d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a")
            .unwrap()
            .try_into()
            .unwrap();
    let signature: [u8; 64] = hex_decode(
        "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e06522490155\
         5fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b",
    )
    .unwrap()
    .try_into()
    .unwrap();
    (pubkey, signature)
}

#[test]
fn ed25519_rfc8032_vector() {
    let (pubkey, signature) = rfc8032_key();
    assert!(ed25519_verify(&pubkey, b"", &signature));
    assert!(!ed25519_verify(&pubkey, b"x", &signature));
    let mut tampered = signature;
    tampered[10] ^= 1;
    assert!(!ed25519_verify(&pubkey, b"", &tampered));
    let mut other_key = pubkey;
    other_key[0] ^= 1;
    assert!(!ed25519_verify(&other_key, b"", &signature));
}

#[test]
fn ed25519_rejects_noncanonical_and_small_order() {
    let (pubkey, signature) = rfc8032_key();
    // S = L exactly is out of range.
    let mut bad_s = signature;
    bad_s[32..].copy_from_slice(
        &hex_decode("edd3f55c1a631258d69cf7a2def9de1400000000000000000000000000000010").unwrap(),
    );
    assert!(!ed25519_verify(&pubkey, b"", &bad_s));
    // Identity encoding as pubkey: small order, rejected.
    let mut identity = [0u8; 32];
    identity[0] = 1;
    assert!(!ed25519_verify(&identity, b"", &signature));
    // Non-canonical y = p.
    let mut noncanonical = [0xffu8; 32];
    noncanonical[0] = 0xed;
    noncanonical[31] = 0x7f;
    assert!(!ed25519_verify(&noncanonical, b"", &signature));
}

#[test]
fn signature_forms_and_status() {
    let checksum = Checksum::of(b"tree");
    let keys = VerifyKeys {
        hmac_key: Some(b"secret".to_vec()),
        ed25519_pubkey: None,
    };
    let message = package_signature_message("foo", "1.0.0", &checksum.hex());
    let sig = sign_hmac_message(b"secret", &message);
    assert_eq!(
        verify_package_signature(Some(&sig), "foo", "1.0.0", &checksum, &keys).unwrap(),
        SignatureStatus::Verified { trusted: false }
    );
    // Wrong key is a hard error, no key is signed-unverified.
    let wrong = VerifyKeys {
        hmac_key: Some(b"other".to_vec()),
        ed25519_pubkey: None,
    };
    assert!(verify_package_signature(Some(&sig), "foo", "1.0.0", &checksum, &wrong).is_err());
    assert_eq!(
        verify_package_signature(
            Some(&sig),
            "foo",
            "1.0.0",
            &checksum,
            &VerifyKeys::default()
        )
        .unwrap(),
        SignatureStatus::SignedUnverified
    );
    assert_eq!(
        verify_package_signature(None, "foo", "1.0.0", &checksum, &keys).unwrap(),
        SignatureStatus::Unsigned
    );
    // Bare hex normalizes to HMAC; full form round-trips.
    let bare = Signature::parse(&hex_encode(&[7u8; 32])).unwrap();
    assert_eq!(bare, Signature::HmacSha256([7u8; 32]));
    assert_eq!(Signature::parse(&sig.to_string()).unwrap(), sig);
    let (pubkey, signature) = rfc8032_key();
    let ed = Signature::Ed25519 { pubkey, signature };
    assert!(ed.to_string().starts_with("ed25519:"));
    assert_eq!(Signature::parse(&ed.to_string()).unwrap(), ed);
    // Trusted-pubkey mismatch is refused even though the
    // embedded-key signature itself is valid.
    let trusted_wrong = VerifyKeys {
        hmac_key: None,
        ed25519_pubkey: Some([9u8; 32]),
    };
    assert!(verify_signature_message(&ed, b"", &trusted_wrong).is_err());
    let trusted_right = VerifyKeys {
        hmac_key: None,
        ed25519_pubkey: Some(pubkey),
    };
    assert_eq!(
        verify_signature_message(&ed, b"", &trusted_right).unwrap(),
        SignatureStatus::Verified { trusted: true }
    );
}

#[test]
fn version_parse() {
    assert_eq!(Version::parse("1").unwrap(), Version::new(1, 0, 0));
    assert_eq!(Version::parse("1.2").unwrap(), Version::new(1, 2, 0));
    assert_eq!(Version::parse("0.13.1").unwrap().to_string(), "0.13.1");
    for bad in [
        "",
        "1.2.3.4",
        "1.x",
        "v1",
        "1.0.0-rc1",
        "1000001",
        "1..2",
        "-1",
    ] {
        assert!(Version::parse(bad).is_err(), "accepted {bad}");
    }
}

#[test]
fn requirement_semantics() {
    let v = |s: &str| Version::parse(s).unwrap();
    let req = |s: &str| VersionReq::parse(s).unwrap();
    assert!(req("*").satisfies(&v("9.9.9")));
    assert!(req("^1.2.3").satisfies(&v("1.9.0")));
    assert!(!req("^1.2.3").satisfies(&v("2.0.0")));
    assert!(!req("^1.2.3").satisfies(&v("1.2.2")));
    assert!(req("^0.2.3").satisfies(&v("0.2.9")));
    assert!(!req("^0.2.3").satisfies(&v("0.3.0")));
    assert!(req("^0.0.3").satisfies(&v("0.0.3")));
    assert!(!req("^0.0.3").satisfies(&v("0.0.4")));
    assert!(req("~1.2.3").satisfies(&v("1.2.9")));
    assert!(!req("~1.2.3").satisfies(&v("1.3.0")));
    assert!(req("=1.2.3").satisfies(&v("1.2.3")));
    assert!(req(">=1.2.3").satisfies(&v("1.2.3")));
    assert!(!req(">1.2.3").satisfies(&v("1.2.3")));
    assert!(req("<=1.2.3").satisfies(&v("1.2.3")));
    assert!(!req("<1.2.3").satisfies(&v("1.2.3")));
    // Bare means caret.
    assert_eq!(req("1.2.3").op, ReqOp::Caret);
    assert!(req("1.2.3").satisfies(&v("1.5.0")));
    for bad in ["^", ">=x", "1.2, <2", "!=1.0.0"] {
        assert!(VersionReq::parse(bad).is_err(), "accepted {bad}");
    }
}

#[test]
fn name_rules() {
    assert!(valid_package_name("foo-bar_2"));
    assert!(valid_package_name("2fa"));
    for bad in ["", "-foo", "_foo", "Foo", "foo.bar", "foo/bar"] {
        assert!(!valid_package_name(bad), "accepted {bad}");
    }
    assert!(!valid_package_name(&"a".repeat(64)));
    assert!(valid_user_name("first.last-2"));
    assert!(!valid_user_name(".hidden"));
}

const MANIFEST: &str = "\
# example package
[package]
name = \"foo\"
version = \"1.2.0\"
entry = \"src/lib.prr\"
description = \"A foo library\"
license = \"MIT\"

[registry]
path = \"https://pirbaba-lang.github.io/pirbaba-registry\"

[dependencies]
bar = \"^1.0.0\"
baz = { version = \"~0.3.0\" }
local = { path = \"../local\", version = \"^9.9.9\" }
";

#[test]
fn manifest_parse_and_publish_gate() {
    let manifest = Manifest::parse(MANIFEST).unwrap();
    assert_eq!(manifest.name.as_deref(), Some("foo"));
    assert_eq!(manifest.version, Some(Version::new(1, 2, 0)));
    assert_eq!(manifest.validate_for_publish().unwrap(), ("foo", "1.2.0"));
    assert_eq!(manifest.dependencies.len(), 3);
    assert!(!manifest.dependencies[0].is_path());
    assert!(manifest.dependencies[2].is_path());
    assert_eq!(
        manifest.registry_path.as_deref(),
        Some("https://pirbaba-lang.github.io/pirbaba-registry")
    );
    let bad_entry =
        Manifest::parse("[package]\nname = \"x\"\nversion = \"1.0.0\"\nentry = \"src/main.prr\"\n")
            .unwrap();
    assert!(bad_entry.validate_for_publish().is_err());
    let no_name = Manifest::parse("[package]\nversion = \"1.0.0\"\n").unwrap();
    assert!(no_name.validate_for_publish().is_err());
}

fn lock_fixture() -> String {
    let checksum = Checksum::of(b"foo tree");
    let native = Checksum::of(b"native prlib");
    let wasm = Checksum::of(b"wasm prlib");
    let sig = sign_hmac_message(b"k", b"m");
    format!(
        "# pirbaba.lock - generated by pirbaba; do not edit\n\
         version = 1\n\
         \n\
         [[package]]\n\
         name = \"foo\"\n\
         version = \"1.2.0\"\n\
         source = \"registry\"\n\
         checksum = \"{checksum}\"\n\
         signature = \"{sig}\"\n\
         prebuilt_target = \"x86_64-linux-elf\"\n\
         prebuilt_abi = \"1\"\n\
         prebuilt_checksum = \"{native}\"\n\
         prebuilt_compiler = \"{SHIPPED_COMPILER_VERSION}\"\n\
         prebuilt_wasm32_target = \"wasm32\"\n\
         prebuilt_wasm32_abi = \"1\"\n\
         prebuilt_wasm32_checksum = \"{wasm}\"\n\
         prebuilt_wasm32_compiler = \"{SHIPPED_COMPILER_VERSION}\"\n\
         dependencies = [\"bar 1.0.0\"]\n"
    )
}

#[test]
fn lock_round_trip_byte_exact() {
    let text = lock_fixture();
    let lock = Lockfile::parse(&text).unwrap();
    assert_eq!(lock.render(), text);
    let foo = lock.package("foo").unwrap();
    assert_eq!(foo.prebuilt.len(), 2);
    assert!(foo.prebuilt_for(Target::Wasm32).is_some());
    assert_eq!(foo.dependencies, vec!["bar 1.0.0".to_string()]);
}

#[test]
fn lock_normalization_and_rejects() {
    // Bare HMAC signature normalizes; unknown keys retained.
    let checksum = Checksum::of(b"x");
    let text = format!(
        "version = 1\n\n[[package]]\nname = \"a\"\nversion = \"0.1.0\"\n\
         source = \"path:../a\"\nchecksum = \"{checksum}\"\n\
         signature = \"{}\"\nfuture_key = \"kept\"\ndependencies = []\n",
        hex_encode(&[3u8; 32])
    );
    let lock = Lockfile::parse(&text).unwrap();
    let a = lock.package("a").unwrap();
    assert_eq!(a.signature, Some(Signature::HmacSha256([3u8; 32])));
    assert_eq!(a.extra.get("future_key").map(String::as_str), Some("kept"));
    assert_eq!(a.source, LockSource::Path("../a".to_string()));
    // Duplicate package, wrong format version, missing checksum.
    let dup = format!(
        "{text}\n[[package]]\nname = \"a\"\nversion = \"0.2.0\"\nchecksum = \"{checksum}\"\n"
    );
    assert!(Lockfile::parse(&dup).is_err());
    assert!(Lockfile::parse("version = 2\n").is_err());
    assert!(
        Lockfile::parse("version = 1\n\n[[package]]\nname = \"a\"\nversion = \"0.1.0\"\n").is_err()
    );
}

#[test]
fn index_parse_render_and_selection() {
    let checksum = Checksum::of(b"tree");
    let text = format!(
        "1.0.0 0 {checksum} - first\n\
         1.2.0 1 {checksum} - yanked one\n\
         1.1.0 0 - - second\n"
    );
    let entries = parse_index(&text).unwrap();
    assert_eq!(entries.len(), 3);
    let rendered = render_index(&entries);
    assert!(rendered.starts_with("1.0.0 "));
    assert_eq!(parse_index(&rendered).unwrap().len(), 3);
    // Yanked excluded from new resolution, visible to a lock.
    let req = [VersionReq::parse("^1.0.0").unwrap()];
    assert_eq!(
        select_version(&entries, &req, false).unwrap().version_raw,
        "1.1.0"
    );
    assert_eq!(
        select_version(&entries, &req, true).unwrap().version_raw,
        "1.2.0"
    );
    assert!(parse_index("1.0.0 2 - - bad flag\n").is_err());
    let search = parse_search_results("foo 1.2.0 0 A foo library\n").unwrap();
    assert_eq!(search[0].name, "foo");
    assert_eq!(search[0].description, "A foo library");
}

#[test]
fn resolve_conjunction() {
    let mut index: BTreeMap<String, Vec<IndexEntry>> = BTreeMap::new();
    index.insert(
        "bar".to_string(),
        parse_index("1.0.0 0 - - a\n1.5.0 0 - - b\n2.0.0 0 - - c\n").unwrap(),
    );
    let requirements = vec![
        ("bar".to_string(), VersionReq::parse("^1.0.0").unwrap()),
        ("bar".to_string(), VersionReq::parse("<1.4.0").unwrap()),
    ];
    let resolved = resolve_versions(&requirements, &index).unwrap();
    assert_eq!(resolved["bar"].version_raw, "1.0.0");
    let impossible = vec![("bar".to_string(), VersionReq::parse("^3.0.0").unwrap())];
    assert!(resolve_versions(&impossible, &index).is_err());
    let missing = vec![("nope".to_string(), VersionReq::parse("*").unwrap())];
    assert!(resolve_versions(&missing, &index).is_err());
}

#[test]
fn meta_parse_render_and_group_validation() {
    let checksum = Checksum::of(b"tree");
    let artifact = Checksum::of(b"prlib bytes");
    let text = format!(
        "checksum={checksum}\n\
         signature=-\n\
         yanked=0\n\
         owners=alice,bob\n\
         description=A foo library\n\
         license=MIT\n\
         prlib.x86_64-linux-elf.abi=1\n\
         prlib.x86_64-linux-elf.checksum={artifact}\n\
         prlib.x86_64-linux-elf.signature=-\n\
         prlib.x86_64-linux-elf.compiler={SHIPPED_COMPILER_VERSION}\n"
    );
    let meta = PackageMeta::parse(&text).unwrap();
    assert_eq!(meta.render(), text);
    assert_eq!(meta.owners, vec!["alice".to_string(), "bob".to_string()]);
    assert!(meta.prebuilt_for(Target::X86_64LinuxElf).is_some());
    // prlib fields without checksum, and abi != 1, are malformed.
    assert!(PackageMeta::parse("prlib.wasm32.abi=1\n").is_err());
    assert!(PackageMeta::parse(&format!(
        "prlib.wasm32.abi=2\nprlib.wasm32.checksum={artifact}\n"
    ))
    .is_err());
    assert!(PackageMeta::parse("yanked=3\n").is_err());
}

#[test]
fn owners_rules() {
    let current = vec!["alice".to_string()];
    assert!(authorize_owner(&current, Some("alice")).is_ok());
    assert!(authorize_owner(&current, Some("mallory")).is_err());
    assert!(authorize_owner(&current, None).is_err());
    assert!(authorize_owner(&[], None).is_ok());
    // First owner must be yourself; last owner stays.
    assert!(update_owners(&[], "alice", Some("bob"), None).is_err());
    assert_eq!(
        update_owners(&[], "alice", Some("alice"), None).unwrap(),
        vec!["alice".to_string()]
    );
    assert!(update_owners(&current, "alice", None, Some("alice")).is_err());
    let two = update_owners(&current, "alice", Some("bob"), None).unwrap();
    assert_eq!(
        update_owners(&two, "bob", None, Some("alice")).unwrap(),
        vec!["bob".to_string()]
    );
    assert_eq!(parse_owners("alice\nbob\n").unwrap().len(), 2);
    assert!(parse_owners("-").unwrap().is_empty());
    assert_eq!(render_owners(&two), "alice\nbob\n");
}

#[test]
fn tree_checksum_excludes_prebuilt_and_sidecars() {
    let source = vec![
        ("pirbaba.toml".to_string(), b"[package]\n".to_vec()),
        ("src/lib.prr".to_string(), b"fn answer() {}\n".to_vec()),
    ];
    let with_junk = vec![
        ("pirbaba.toml".to_string(), b"[package]\n".to_vec()),
        ("src/lib.prr".to_string(), b"fn answer() {}\n".to_vec()),
        (
            "prebuilt/x86_64-linux-elf-abi1.prlib".to_string(),
            b"binary".to_vec(),
        ),
        (".pirbaba-checksum".to_string(), b"sha256:x".to_vec()),
        ("vendor/dep/src/lib.prr".to_string(), b"dep".to_vec()),
        ("notes.bin".to_string(), b"not publishable".to_vec()),
    ];
    assert_eq!(
        tree_checksum(&source).unwrap(),
        tree_checksum(&with_junk).unwrap()
    );
    // Independent composition oracle: sorted rel\nbytes\n.
    let mut material = Vec::new();
    material.extend_from_slice(b"pirbaba.toml\n[package]\n\n");
    material.extend_from_slice(b"src/lib.prr\nfn answer() {}\n\n");
    assert_eq!(tree_checksum(&source).unwrap(), Checksum::of(&material));
    assert!(tree_checksum(&[("../evil.prr".to_string(), b"x".to_vec())]).is_err());
    assert!(tree_checksum(&[]).is_err());
    assert!(is_publishable_file("LICENSE"));
    assert!(!is_publishable_file(".prr"));
    assert!(is_skipped_name("prebuilt"));
    assert!(!is_safe_rel_path("a//b.prr"));
    assert!(!is_safe_rel_path("/abs.prr"));
    assert!(is_safe_rel_path("src/lib.prr"));
}

#[test]
fn location_parsing_and_precedence() {
    let hosted = RegistryLocation::parse(HOSTED_REGISTRY_URL).unwrap();
    assert!(hosted.is_https());
    assert_eq!(hosted.base(), HOSTED_REGISTRY_URL);
    let local = RegistryLocation::parse("./reg/").unwrap();
    assert_eq!(local.base(), "./reg");
    let http = RegistryLocation::parse("http://127.0.0.1:8080/reg").unwrap();
    assert_eq!(http.base(), "http://127.0.0.1:8080/reg");
    for bad in [
        "",
        "ftp://example.com",
        "https://user@example.com",
        "https://example.com?x=1",
        "http://example.com",
        "https://example.com:0",
        "https://example.com:99999",
    ] {
        assert!(RegistryLocation::parse(bad).is_err(), "accepted {bad}");
    }
    // flag > manifest > env > default
    assert_eq!(
        resolve_registry_location(Some("./a"), Some("./b"), Some("./c"))
            .unwrap()
            .base(),
        "./a"
    );
    assert_eq!(
        resolve_registry_location(None, Some("./b"), Some("./c"))
            .unwrap()
            .base(),
        "./b"
    );
    assert_eq!(
        resolve_registry_location(None, None, Some("./c"))
            .unwrap()
            .base(),
        "./c"
    );
    assert_eq!(
        resolve_registry_location(None, None, None).unwrap().base(),
        DEFAULT_REGISTRY_PATH
    );
}

#[test]
fn http_wire_and_response() {
    let location = RegistryLocation::parse(HOSTED_REGISTRY_URL).unwrap();
    let auth = RegistryAuth::new(Some("tok.en_1".to_string()), Some("alice".to_string())).unwrap();
    let request = plan_index_request(&location, Some(&auth), "foo").unwrap();
    assert_eq!(
        request.url,
        "https://pirbaba-lang.github.io/pirbaba-registry/index/foo"
    );
    assert_eq!(request.path, "/pirbaba-registry/index/foo");
    let wire = String::from_utf8(request.render_wire()).unwrap();
    assert!(wire.starts_with(
        "GET /pirbaba-registry/index/foo HTTP/1.1\r\nHost: pirbaba-lang.github.io\r\n"
    ));
    assert!(wire.contains("Authorization: Bearer tok.en_1\r\n"));
    assert!(wire.contains("X-Pirbaba-User: alice\r\n"));
    assert!(wire.ends_with("Content-Length: 0\r\nConnection: close\r\n\r\n"));
    // Debug never leaks the token.
    assert!(!format!("{request:?}").contains("tok.en_1"));
    assert!(!format!("{auth:?}").contains("tok.en_1"));
    assert!(RegistryAuth::new(Some("bad token!".to_string()), None).is_err());

    let response =
        parse_http_response(b"HTTP/1.1 200 OK\r\nContent-Length: 5\r\n\r\nhelloEXTRA").unwrap();
    assert_eq!(response.status, 200);
    assert_eq!(response.body, b"hello");
    assert!(parse_http_response(b"HTTP/1.1 200 OK\r\nContent-Length: 9\r\n\r\nshort").is_err());
    assert!(
        parse_http_response(b"HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n0\r\n\r\n")
            .is_err()
    );
    assert!(parse_http_response(b"nope").is_err());
}

struct FakeTransport {
    responses: BTreeMap<String, HttpResponse>,
    seen: Vec<String>,
}

impl Transport for FakeTransport {
    fn execute(&mut self, request: &HttpRequest) -> Result<HttpResponse> {
        self.seen
            .push(format!("{} {}", request.method.as_str(), request.path));
        Ok(self
            .responses
            .get(&request.path)
            .cloned()
            .unwrap_or(HttpResponse {
                status: 404,
                body: Vec::new(),
            }))
    }
}

#[test]
fn fetch_index_through_fake_transport() {
    let location = RegistryLocation::parse(HOSTED_REGISTRY_URL).unwrap();
    let mut transport = FakeTransport {
        responses: BTreeMap::from([(
            "/pirbaba-registry/index/foo".to_string(),
            HttpResponse {
                status: 200,
                body: b"1.0.0 0 - - first\n".to_vec(),
            },
        )]),
        seen: Vec::new(),
    };
    let entries = fetch_index(&mut transport, &location, None, "foo")
        .unwrap()
        .unwrap();
    assert_eq!(entries[0].version_raw, "1.0.0");
    assert!(fetch_index(&mut transport, &location, None, "missing")
        .unwrap()
        .is_none());
    assert_eq!(transport.seen.len(), 2);
    assert!(parse_files_list("src/lib.prr\n../evil\n").is_err());
    assert_eq!(
        parse_files_list("src/lib.prr\npirbaba.toml\n")
            .unwrap()
            .len(),
        2
    );
}

fn publish_fixture() -> (Manifest, PackageMeta, Vec<(String, Vec<u8>)>) {
    let manifest = Manifest::parse(MANIFEST).unwrap();
    let files = vec![
        ("pirbaba.toml".to_string(), MANIFEST.as_bytes().to_vec()),
        ("src/lib.prr".to_string(), b"fn answer() {}\n".to_vec()),
    ];
    let meta = PackageMeta {
        checksum: Some(tree_checksum(&files).unwrap()),
        signature: None,
        yanked: false,
        owners: vec!["alice".to_string()],
        description: Some("A foo library".to_string()),
        license: Some("MIT".to_string()),
        prebuilt: Vec::new(),
        extra: BTreeMap::new(),
    };
    (manifest, meta, files)
}

#[test]
fn publish_yank_owners_request_sequences() {
    let location = RegistryLocation::parse(HOSTED_REGISTRY_URL).unwrap();
    let auth = RegistryAuth::new(Some("tok".to_string()), Some("alice".to_string())).unwrap();
    let (manifest, meta, files) = publish_fixture();
    let plan = plan_publish_remote(&location, Some(&auth), &manifest, &meta, &files, &[]).unwrap();
    let sequence: Vec<String> = plan
        .requests
        .iter()
        .map(|r| format!("{} {}", r.method.as_str(), r.path))
        .collect();
    assert_eq!(
        sequence,
        vec![
            "PUT /pirbaba-registry/packages/foo/1.2.0/meta",
            "PUT /pirbaba-registry/packages/foo/1.2.0/files/pirbaba.toml",
            "PUT /pirbaba-registry/packages/foo/1.2.0/files/src/lib.prr",
            "PUT /pirbaba-registry/packages/foo/1.2.0/complete",
        ]
    );
    assert_eq!(plan.requests[3].body, b"1\n");
    // Non-owner publish is refused client-side.
    let mallory = RegistryAuth::new(Some("tok".to_string()), Some("mallory".to_string())).unwrap();
    assert!(plan_publish_remote(&location, Some(&mallory), &manifest, &meta, &files, &[]).is_err());
    // Meta checksum must match the tree.
    let mut wrong_meta = meta.clone();
    wrong_meta.checksum = Some(Checksum::of(b"other"));
    assert!(
        plan_publish_remote(&location, Some(&auth), &manifest, &wrong_meta, &files, &[]).is_err()
    );
    let yank =
        plan_yank_remote(&location, Some(&auth), &meta.owners, "foo", "1.2.0", true).unwrap();
    assert_eq!(yank.path, "/pirbaba-registry/packages/foo/1.2.0/yank");
    assert_eq!(yank.body, b"1\n");
    let owners = plan_owners_put(
        &location,
        Some(&auth),
        "foo",
        &["alice".to_string(), "bob".to_string()],
    )
    .unwrap();
    assert_eq!(owners.body, b"alice\nbob\n");
}

#[test]
fn add_prebuilt_immutability() {
    let location = RegistryLocation::parse(HOSTED_REGISTRY_URL).unwrap();
    let auth = RegistryAuth::new(Some("tok".to_string()), Some("alice".to_string())).unwrap();
    let artifact = b"wasm bytes".to_vec();
    let addition = PrebuiltMeta {
        target: Target::Wasm32,
        abi: PRLIB_ABI,
        checksum: Checksum::of(&artifact),
        signature: None,
        compiler: SHIPPED_COMPILER_VERSION.to_string(),
    };
    let current = PackageMeta {
        owners: vec!["alice".to_string()],
        ..PackageMeta::default()
    };
    let requests = plan_add_prebuilt_remote(
        &location,
        Some(&auth),
        "foo",
        "1.2.0",
        &current,
        std::slice::from_ref(&addition),
        &[(Target::Wasm32, artifact.clone())],
    )
    .unwrap();
    let paths: Vec<&str> = requests.iter().map(|r| r.path.as_str()).collect();
    assert_eq!(
        paths,
        vec![
            "/pirbaba-registry/packages/foo/1.2.0/prebuilt-meta",
            "/pirbaba-registry/packages/foo/1.2.0/files/prebuilt/wasm32-abi1.prlib",
            "/pirbaba-registry/packages/foo/1.2.0/prebuilt-complete",
        ]
    );
    // Changing an existing artifact checksum is refused.
    let existing = PackageMeta {
        owners: vec!["alice".to_string()],
        prebuilt: vec![addition.clone()],
        ..PackageMeta::default()
    };
    let mut changed = addition.clone();
    changed.checksum = Checksum::of(b"different");
    assert!(plan_add_prebuilt_remote(
        &location,
        Some(&auth),
        "foo",
        "1.2.0",
        &existing,
        &[changed],
        &[],
    )
    .is_err());
    // Signing an unsigned artifact later is allowed.
    let mut signed = addition;
    signed.signature = Some(sign_hmac_message(b"k", b"m"));
    assert!(plan_add_prebuilt_remote(
        &location,
        Some(&auth),
        "foo",
        "1.2.0",
        &existing,
        &[signed],
        &[],
    )
    .is_ok());
}

#[test]
fn local_publish_and_yank_plans() {
    let location = RegistryLocation::parse("./reg").unwrap();
    let (manifest, meta, files) = publish_fixture();
    let actions = plan_publish_local(&location, &manifest, &meta, &files, &[]).unwrap();
    let paths: Vec<String> = actions
        .iter()
        .map(|action| match action {
            LocalAction::WriteFile { path, .. } => path.clone(),
        })
        .collect();
    assert!(paths.contains(&"./reg/foo/1.2.0/src/lib.prr".to_string()));
    assert!(paths.contains(&"./reg/foo/1.2.0/.pirbaba-checksum".to_string()));
    assert!(paths.contains(&"./reg/foo/1.2.0/.pirbaba-yanked".to_string()));
    assert!(paths.contains(&"./reg/foo/.pirbaba-owners".to_string()));
    let yank =
        plan_yank_local(&location, &meta.owners, Some("alice"), "foo", "1.2.0", true).unwrap();
    match yank {
        LocalAction::WriteFile { path, contents, .. } => {
            assert_eq!(path, "./reg/foo/1.2.0/.pirbaba-yanked");
            assert_eq!(contents, b"1\n");
        }
    }
    // Remote location refuses local plans and vice versa.
    let remote = RegistryLocation::parse(HOSTED_REGISTRY_URL).unwrap();
    assert!(plan_publish_local(&remote, &manifest, &meta, &files, &[]).is_err());
    assert!(plan_index_request(&location, None, "foo").is_err());
}

fn elf_obj() -> Vec<u8> {
    let mut obj = vec![0u8; 64];
    obj[0] = 0x7f;
    obj[1] = b'E';
    obj[2] = b'L';
    obj[3] = b'F';
    obj[4] = 2; // ELFCLASS64
    obj[5] = 1; // little-endian
    obj[16] = 1; // ET_REL
    obj[18] = 62; // EM_X86_64
    obj
}

fn prlib_fixture() -> (Vec<u8>, Checksum) {
    let source_checksum = Checksum::of(b"foo source tree");
    let spec = PrlibSpec {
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
        obj: elf_obj(),
        generic_src: None,
        license: None,
        sig: None,
    };
    (pack_prlib(&spec).unwrap(), source_checksum)
}

#[test]
fn prlib_pack_parse_round_trip() {
    let (bytes, source_checksum) = prlib_fixture();
    let prlib = parse_prlib(&bytes).unwrap();
    assert_eq!(prlib.meta.name, "foo");
    assert_eq!(prlib.meta.target, Target::X86_64LinuxElf);
    assert_eq!(prlib.meta.source_checksum, source_checksum);
    assert_eq!(prlib.section_kinds().len(), 4);
    assert_eq!(prlib.symbols.len(), 1);
    assert_eq!(prlib.iface(), "decl fn answer() -> i64;\n");
    assert_eq!(prlib.whole_checksum, Checksum::of(&bytes));
    // Deterministic: packing again is byte-identical.
    let (again, _) = prlib_fixture();
    assert_eq!(bytes, again);
    assert_eq!(escape_symbol("a-b.c"), "a_x2db_x2ec");
}

#[test]
fn prlib_tamper_rejected() {
    let (bytes, _) = prlib_fixture();
    for offset in [0usize, 10, 100, bytes.len() / 2, bytes.len() - 1] {
        let mut tampered = bytes.clone();
        tampered[offset] ^= 0xff;
        assert!(parse_prlib(&tampered).is_err(), "offset {offset} accepted");
    }
    assert!(parse_prlib(&bytes[..bytes.len() - 10]).is_err());
    assert!(parse_prlib(&[]).is_err());
    assert!(parse_prlib(&vec![0u8; 300]).is_err());
}

fn selection_ctx(source_checksum: Checksum) -> SelectionContext {
    SelectionContext {
        policy: PrebuiltPolicy::Auto,
        target: Target::X86_64LinuxElf,
        abi: PRLIB_ABI,
        compiler: SHIPPED_COMPILER_VERSION.to_string(),
        name: "foo".to_string(),
        version_raw: "1.0.0".to_string(),
        source_checksum,
        lock_pin: None,
        signature: None,
        keys: VerifyKeys::default(),
        explicit_fetch: false,
    }
}

#[test]
fn prlib_selection_matrix() {
    let (bytes, source_checksum) = prlib_fixture();
    let ctx = selection_ctx(source_checksum);
    match select_prebuilt(Some(&bytes), &ctx).unwrap() {
        Selection::Prebuilt {
            signature_status, ..
        } => {
            assert_eq!(signature_status, SignatureStatus::Unsigned);
        }
        other => panic!("expected prebuilt, got {other:?}"),
    }
    // never: source even when absent, reason 6.
    let mut never = ctx.clone();
    never.policy = PrebuiltPolicy::Never;
    assert_eq!(
        select_prebuilt(None, &never).unwrap(),
        Selection::Source {
            reason: FallbackReason::PolicyNever
        }
    );
    assert_eq!(FallbackReason::PolicyNever.code(), 6);
    // absent under auto: reason 7; under always: error.
    assert_eq!(
        select_prebuilt(None, &ctx).unwrap(),
        Selection::Source {
            reason: FallbackReason::Absent
        }
    );
    let mut always = ctx.clone();
    always.policy = PrebuiltPolicy::Always;
    assert!(select_prebuilt(None, &always).is_err());
    // Wrong source checksum: identity fallback, reason 4.
    let wrong_source = selection_ctx(Checksum::of(b"other tree"));
    assert_eq!(
        select_prebuilt(Some(&bytes), &wrong_source).unwrap(),
        Selection::Source {
            reason: FallbackReason::IdentityOrSource
        }
    );
    // Wrong compiler stamp: reason 5. Wrong target: reason 3.
    let mut wrong_compiler = ctx.clone();
    wrong_compiler.compiler = "0.12.0".to_string();
    assert_eq!(
        select_prebuilt(Some(&bytes), &wrong_compiler).unwrap(),
        Selection::Source {
            reason: FallbackReason::Compiler
        }
    );
    let mut wrong_target = ctx.clone();
    wrong_target.target = Target::Wasm32;
    assert_eq!(
        select_prebuilt(Some(&bytes), &wrong_target).unwrap(),
        Selection::Source {
            reason: FallbackReason::Target
        }
    );
}

#[test]
fn prlib_lock_pin_and_signature() {
    let (bytes, source_checksum) = prlib_fixture();
    let whole = Checksum::of(&bytes);
    let message = prlib_signature_message(
        "foo",
        "1.0.0",
        Target::X86_64LinuxElf,
        PRLIB_ABI,
        &whole.hex(),
        &source_checksum.hex(),
    );
    let sig = sign_hmac_message(b"secret", &message);
    let mut ctx = selection_ctx(source_checksum);
    ctx.keys = VerifyKeys {
        hmac_key: Some(b"secret".to_vec()),
        ed25519_pubkey: None,
    };
    ctx.lock_pin = Some(PrebuiltPin {
        target: Target::X86_64LinuxElf,
        abi: PRLIB_ABI,
        checksum: whole,
        signature: Some(sig),
        compiler: SHIPPED_COMPILER_VERSION.to_string(),
    });
    match select_prebuilt(Some(&bytes), &ctx).unwrap() {
        Selection::Prebuilt {
            signature_status, ..
        } => {
            assert_eq!(
                signature_status,
                SignatureStatus::Verified { trusted: false }
            );
        }
        other => panic!("expected prebuilt, got {other:?}"),
    }
    // Wrong HMAC key: hard error, never a source fallback.
    let mut wrong_key = ctx.clone();
    wrong_key.keys.hmac_key = Some(b"wrong".to_vec());
    assert!(select_prebuilt(Some(&bytes), &wrong_key).is_err());
    // Pin checksum mismatch: fallback (8) on auto build, hard
    // error on explicit fetch.
    let mut bad_pin = ctx.clone();
    bad_pin.lock_pin.as_mut().unwrap().checksum = Checksum::of(b"other artifact");
    assert_eq!(
        select_prebuilt(Some(&bytes), &bad_pin).unwrap(),
        Selection::Source {
            reason: FallbackReason::LockPinMismatch
        }
    );
    bad_pin.explicit_fetch = true;
    assert!(select_prebuilt(Some(&bytes), &bad_pin).is_err());
}

#[test]
fn trilingual_names() {
    for name in REGISTRY_COMMANDS.iter().chain(REGISTRY_FLAGS.iter()) {
        for lang in [Lang::English, Lang::Banglish, Lang::Bangla] {
            assert_eq!(name.lang_of(name.in_lang(lang)), Some(lang));
        }
    }
    assert_eq!(lookup_command("publish").unwrap().0.bangla, "প্রকাশ");
    assert_eq!(lookup_command("prokash").unwrap().1, Lang::Banglish);
    assert_eq!(lookup_command("প্রকাশ").unwrap().1, Lang::Bangla);
    assert_eq!(lookup_flag("--registry").unwrap().0.banglish, "bhandar");
    assert_eq!(lookup_flag("ভাণ্ডার").unwrap().0.english, "registry");
    assert!(lookup_command("frobnicate").is_none());
    assert_eq!(PrebuiltPolicy::parse("auto"), Some(PrebuiltPolicy::Auto));
    assert_eq!(PrebuiltPolicy::parse("nije"), Some(PrebuiltPolicy::Auto));
    assert_eq!(PrebuiltPolicy::parse("নিজে"), Some(PrebuiltPolicy::Auto));
    assert_eq!(PrebuiltPolicy::parse("strict"), None);
}
