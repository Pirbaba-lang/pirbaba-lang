//! Registry client core: manifest/lockfile, version requirements,
//! sparse index and package metadata, local + HTTP(S) registry
//! locations, request construction for publish/yank/owners,
//! checksum and signature verification (SHA-256, HMAC-SHA256 and
//! Ed25519 verify, all pure safe Rust with no dependencies), and
//! the `.prlib` prebuilt artifact format (parse / verify / select).
//!
//! Compatibility target is the shipped assembly compiler:
//! `compiler/registry.prr`, `compiler/prebuilt.prr`,
//! `compiler/ed25519.prr`, `std/prlib.prr` and
//! `docs/BINARY_PACKAGES.md`. Wire formats, file layout, signing
//! messages, requirement semantics and selection reason codes
//! match those sources; `rust/docs/REGISTRY.md` records where
//! this core is deliberately stricter or wider.
//!
//! This module performs no I/O. Filesystem access, sockets, DNS
//! and TLS belong to the caller: remote operations are modelled
//! as [`HttpRequest`] values (plus a [`Transport`] trait the
//! caller implements), local operations as paths and
//! [`LocalAction`] plans. Nothing here executes, loads or trusts
//! artifact bytes beyond the checks documented per function.

use std::collections::BTreeMap;
use std::fmt;

/// Compiler version the shipped assembly compiler stamps into
/// `.prlib` META and `prlib.*` registry metadata. Selection
/// takes the expected compiler as a parameter instead of
/// hardcoding this, so a future release does not need a code
/// change here; the constant exists for callers and tests that
/// want today's value.
pub const SHIPPED_COMPILER_VERSION: &str = "0.13.1";
/// Current `.prlib` ABI version (`prl_verify_t` requires 1).
pub const PRLIB_ABI: u32 = 1;
/// Current `.prlib` runtime-symbol-set version (META `runtime`).
pub const PRLIB_RUNTIME: u32 = 1;
/// Default local registry directory when nothing configures one.
pub const DEFAULT_REGISTRY_PATH: &str = ".pirbaba-registry";
/// Hosted registry base URL (static hosting; reads are plain
/// HTTPS GETs under this prefix, writes need a registry server
/// or a git push to the hosting repository — see REGISTRY.md).
pub const HOSTED_REGISTRY_URL: &str = "https://pirbaba-lang.github.io/pirbaba-registry";

/// Errors from parsing, validation and verification. Parse
/// errors carry a 1-based line number when one is known.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum RegistryError {
    /// Malformed text input (manifest, lock, index, meta).
    Parse { line: usize, message: String },
    /// A value failed a semantic rule (name, version, owners…).
    Invalid(String),
    /// Bytes failed an integrity check (checksum, footer…).
    Integrity(String),
    /// A signature was present but did not verify, or a
    /// configured trusted key did not match. Always a hard
    /// error in the shipped compiler (selection reason 9).
    Signature(String),
    /// The operation needs a remote registry but got a local
    /// path, or vice versa.
    WrongLocation(String),
    /// Transport supplied by the caller failed or answered with
    /// an unexpected HTTP status.
    Transport(String),
}

impl RegistryError {
    fn parse(line: usize, message: impl Into<String>) -> Self {
        RegistryError::Parse {
            line,
            message: message.into(),
        }
    }
    fn invalid(message: impl Into<String>) -> Self {
        RegistryError::Invalid(message.into())
    }
    fn integrity(message: impl Into<String>) -> Self {
        RegistryError::Integrity(message.into())
    }
}

impl fmt::Display for RegistryError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            RegistryError::Parse { line, message } => {
                write!(f, "parse error at line {line}: {message}")
            }
            RegistryError::Invalid(m) => write!(f, "invalid: {m}"),
            RegistryError::Integrity(m) => write!(f, "integrity check failed: {m}"),
            RegistryError::Signature(m) => write!(f, "signature verification failed: {m}"),
            RegistryError::WrongLocation(m) => write!(f, "wrong registry location: {m}"),
            RegistryError::Transport(m) => write!(f, "registry transport: {m}"),
        }
    }
}

impl std::error::Error for RegistryError {}

/// Convenience result type for this module.
pub type Result<T> = std::result::Result<T, RegistryError>;

// ----------------------------------------------------------------
// Versions and requirements (reg_parse_ver / reg_satisfies)
// ----------------------------------------------------------------

/// A package version: one to three numeric components in the
/// source text, missing components read as zero, each component
/// at most 1_000_000 — exactly `reg_parse_ver`. The original
/// spelling is not retained here; index/lock entries keep it
/// beside the parsed value because registry directories are
/// named by the published spelling.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct Version {
    pub major: u32,
    pub minor: u32,
    pub patch: u32,
}

impl Version {
    pub fn new(major: u32, minor: u32, patch: u32) -> Self {
        Version {
            major,
            minor,
            patch,
        }
    }

    /// Parse `1`, `1.2` or `1.2.3`. No pre-release/build
    /// suffixes exist in the shipped registry; they are errors.
    pub fn parse(text: &str) -> Result<Self> {
        let mut parts = [0u32; 3];
        let mut count = 0usize;
        for piece in text.split('.') {
            if count >= 3 {
                return Err(RegistryError::invalid(format!(
                    "version `{text}` has more than three components"
                )));
            }
            if piece.is_empty() || !piece.bytes().all(|b| b.is_ascii_digit()) {
                return Err(RegistryError::invalid(format!(
                    "version `{text}` is not numeric"
                )));
            }
            let mut value: u32 = 0;
            for b in piece.bytes() {
                value = value * 10 + u32::from(b - b'0');
                if value > 1_000_000 {
                    return Err(RegistryError::invalid(format!(
                        "version component in `{text}` exceeds 1000000"
                    )));
                }
            }
            parts[count] = value;
            count += 1;
        }
        if count == 0 {
            return Err(RegistryError::invalid("empty version"));
        }
        Ok(Version::new(parts[0], parts[1], parts[2]))
    }
}

impl fmt::Display for Version {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "{}.{}.{}", self.major, self.minor, self.patch)
    }
}

/// Requirement operator. A bare version means caret, as in
/// `reg_satisfies` (operator 0 falls through to caret logic).
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum ReqOp {
    Any,
    Caret,
    Tilde,
    Exact,
    Greater,
    GreaterEq,
    Less,
    LessEq,
}

/// One version requirement: `*`, `^1.2.0`, `~1.2.0`, `=1.2.0`,
/// `>=1.2.0`, `>1.2.0`, `<=1.2.0`, `<1.2.0` or a bare version
/// (caret). The shipped registry has no comma conjunctions;
/// several requirements on one package conjoin at resolution.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub struct VersionReq {
    pub op: ReqOp,
    pub version: Version,
}

impl VersionReq {
    pub fn parse(text: &str) -> Result<Self> {
        let trimmed = text.trim();
        if trimmed == "*" {
            return Ok(VersionReq {
                op: ReqOp::Any,
                version: Version::new(0, 0, 0),
            });
        }
        let (op, rest) = if let Some(r) = trimmed.strip_prefix(">=") {
            (ReqOp::GreaterEq, r)
        } else if let Some(r) = trimmed.strip_prefix("<=") {
            (ReqOp::LessEq, r)
        } else if let Some(r) = trimmed.strip_prefix('^') {
            (ReqOp::Caret, r)
        } else if let Some(r) = trimmed.strip_prefix('~') {
            (ReqOp::Tilde, r)
        } else if let Some(r) = trimmed.strip_prefix('=') {
            (ReqOp::Exact, r)
        } else if let Some(r) = trimmed.strip_prefix('>') {
            (ReqOp::Greater, r)
        } else if let Some(r) = trimmed.strip_prefix('<') {
            (ReqOp::Less, r)
        } else {
            (ReqOp::Caret, trimmed)
        };
        let version = Version::parse(rest.trim())
            .map_err(|_| RegistryError::invalid(format!("invalid version requirement `{text}`")))?;
        Ok(VersionReq { op, version })
    }

    /// `reg_satisfies` semantics, including the 0.x caret rules:
    /// `^0.2.3` allows only 0.2.x, `^0.0.3` allows only 0.0.3,
    /// `~1.2.3` allows only 1.2.x at or above 1.2.3.
    pub fn satisfies(&self, version: &Version) -> bool {
        let base = &self.version;
        match self.op {
            ReqOp::Any => true,
            ReqOp::Exact => version == base,
            ReqOp::Greater => version > base,
            ReqOp::GreaterEq => version >= base,
            ReqOp::Less => version < base,
            ReqOp::LessEq => version <= base,
            ReqOp::Tilde => {
                version >= base && version.major == base.major && version.minor == base.minor
            }
            ReqOp::Caret => {
                if version < base {
                    return false;
                }
                if base.major > 0 {
                    version.major == base.major
                } else if base.minor > 0 {
                    version.major == 0 && version.minor == base.minor
                } else {
                    version.major == 0 && version.minor == 0 && version.patch == base.patch
                }
            }
        }
    }
}

impl fmt::Display for VersionReq {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        let prefix = match self.op {
            ReqOp::Any => return write!(f, "*"),
            ReqOp::Caret => "^",
            ReqOp::Tilde => "~",
            ReqOp::Exact => "=",
            ReqOp::Greater => ">",
            ReqOp::GreaterEq => ">=",
            ReqOp::Less => "<",
            ReqOp::LessEq => "<=",
        };
        write!(f, "{prefix}{}", self.version)
    }
}

/// Package-name rule (`reg_valid_name`): 1–63 chars of
/// `[a-z0-9_-]`, starting with a letter or digit.
pub fn valid_package_name(name: &str) -> bool {
    let bytes = name.as_bytes();
    if bytes.is_empty() || bytes.len() > 63 {
        return false;
    }
    if !bytes[0].is_ascii_lowercase() && !bytes[0].is_ascii_digit() {
        return false;
    }
    bytes
        .iter()
        .all(|b| b.is_ascii_lowercase() || b.is_ascii_digit() || *b == b'_' || *b == b'-')
}

/// Registry username rule (`reg_valid_user`): package-name
/// shape plus `.` inside.
pub fn valid_user_name(name: &str) -> bool {
    let bytes = name.as_bytes();
    if bytes.is_empty() || bytes.len() > 63 {
        return false;
    }
    if !bytes[0].is_ascii_lowercase() && !bytes[0].is_ascii_digit() {
        return false;
    }
    bytes.iter().all(|b| {
        b.is_ascii_lowercase() || b.is_ascii_digit() || *b == b'_' || *b == b'-' || *b == b'.'
    })
}

fn require_package_name(name: &str) -> Result<()> {
    if valid_package_name(name) {
        Ok(())
    } else {
        Err(RegistryError::invalid(format!(
            "invalid package name `{name}`"
        )))
    }
}

// ----------------------------------------------------------------
// Hex, SHA-256, SHA-512, HMAC-SHA256 (pure safe Rust, no deps)
// ----------------------------------------------------------------

/// Lowercase hex encoding, as every registry field uses.
pub fn hex_encode(bytes: &[u8]) -> String {
    const DIGITS: &[u8; 16] = b"0123456789abcdef";
    let mut out = String::with_capacity(bytes.len() * 2);
    for b in bytes {
        out.push(DIGITS[usize::from(b >> 4)] as char);
        out.push(DIGITS[usize::from(b & 0x0f)] as char);
    }
    out
}

fn hex_value(b: u8) -> Option<u8> {
    match b {
        b'0'..=b'9' => Some(b - b'0'),
        b'a'..=b'f' => Some(b - b'a' + 10),
        b'A'..=b'F' => Some(b - b'A' + 10),
        _ => None,
    }
}

/// Decode hex (either case) into bytes.
pub fn hex_decode(text: &str) -> Result<Vec<u8>> {
    let bytes = text.as_bytes();
    if !bytes.len().is_multiple_of(2) {
        return Err(RegistryError::invalid("hex text has odd length"));
    }
    let mut out = Vec::with_capacity(bytes.len() / 2);
    for pair in bytes.as_chunks::<2>().0 {
        let hi = hex_value(pair[0])
            .ok_or_else(|| RegistryError::invalid(format!("bad hex in `{text}`")))?;
        let lo = hex_value(pair[1])
            .ok_or_else(|| RegistryError::invalid(format!("bad hex in `{text}`")))?;
        out.push((hi << 4) | lo);
    }
    Ok(out)
}

fn hex_decode_exact<const N: usize>(text: &str, what: &str) -> Result<[u8; N]> {
    let decoded = hex_decode(text)?;
    decoded
        .try_into()
        .map_err(|_| RegistryError::invalid(format!("{what} must be {N} bytes of hex")))
}

/// Fixed-iteration equality for digests and MACs. Lengths are
/// public (fixed sizes), contents are compared without an
/// early exit.
pub fn constant_time_eq(a: &[u8], b: &[u8]) -> bool {
    if a.len() != b.len() {
        return false;
    }
    let mut diff = 0u8;
    for (x, y) in a.iter().zip(b.iter()) {
        diff |= x ^ y;
    }
    diff == 0
}
// Round constants are the FIPS 180-4 values, transcribed from
// the shipped std/crypto.prr tables (crypto_init) rather than
// re-derived, so this core and the assembly compiler hash with
// byte-identical constants.
const SHA256_K: [u32; 64] = [
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
];
const SHA512_K: [u64; 80] = [
    0x428a2f98_d728ae22,
    0x71374491_23ef65cd,
    0xb5c0fbcf_ec4d3b2f,
    0xe9b5dba5_8189dbbc,
    0x3956c25b_f348b538,
    0x59f111f1_b605d019,
    0x923f82a4_af194f9b,
    0xab1c5ed5_da6d8118,
    0xd807aa98_a3030242,
    0x12835b01_45706fbe,
    0x243185be_4ee4b28c,
    0x550c7dc3_d5ffb4e2,
    0x72be5d74_f27b896f,
    0x80deb1fe_3b1696b1,
    0x9bdc06a7_25c71235,
    0xc19bf174_cf692694,
    0xe49b69c1_9ef14ad2,
    0xefbe4786_384f25e3,
    0x0fc19dc6_8b8cd5b5,
    0x240ca1cc_77ac9c65,
    0x2de92c6f_592b0275,
    0x4a7484aa_6ea6e483,
    0x5cb0a9dc_bd41fbd4,
    0x76f988da_831153b5,
    0x983e5152_ee66dfab,
    0xa831c66d_2db43210,
    0xb00327c8_98fb213f,
    0xbf597fc7_beef0ee4,
    0xc6e00bf3_3da88fc2,
    0xd5a79147_930aa725,
    0x06ca6351_e003826f,
    0x14292967_0a0e6e70,
    0x27b70a85_46d22ffc,
    0x2e1b2138_5c26c926,
    0x4d2c6dfc_5ac42aed,
    0x53380d13_9d95b3df,
    0x650a7354_8baf63de,
    0x766a0abb_3c77b2a8,
    0x81c2c92e_47edaee6,
    0x92722c85_1482353b,
    0xa2bfe8a1_4cf10364,
    0xa81a664b_bc423001,
    0xc24b8b70_d0f89791,
    0xc76c51a3_0654be30,
    0xd192e819_d6ef5218,
    0xd6990624_5565a910,
    0xf40e3585_5771202a,
    0x106aa070_32bbd1b8,
    0x19a4c116_b8d2d0c8,
    0x1e376c08_5141ab53,
    0x2748774c_df8eeb99,
    0x34b0bcb5_e19b48a8,
    0x391c0cb3_c5c95a63,
    0x4ed8aa4a_e3418acb,
    0x5b9cca4f_7763e373,
    0x682e6ff3_d6b2b8a3,
    0x748f82ee_5defb2fc,
    0x78a5636f_43172f60,
    0x84c87814_a1f0ab72,
    0x8cc70208_1a6439ec,
    0x90befffa_23631e28,
    0xa4506ceb_de82bde9,
    0xbef9a3f7_b2c67915,
    0xc67178f2_e372532b,
    0xca273ece_ea26619c,
    0xd186b8c7_21c0c207,
    0xeada7dd6_cde0eb1e,
    0xf57d4f7f_ee6ed178,
    0x06f067aa_72176fba,
    0x0a637dc5_a2c898a6,
    0x113f9804_bef90dae,
    0x1b710b35_131c471b,
    0x28db77f5_23047d84,
    0x32caab7b_40c72493,
    0x3c9ebe0a_15c9bebc,
    0x431d67c4_9c100d4c,
    0x4cc5d4be_cb3e42b6,
    0x597f299c_fc657e2a,
    0x5fcb6fab_3ad6faec,
    0x6c44198c_4a475817,
];

const SHA256_H: [u32; 8] = [
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
];
const SHA512_H: [u64; 8] = [
    0x6a09e667_f3bcc908,
    0xbb67ae85_84caa73b,
    0x3c6ef372_fe94f82b,
    0xa54ff53a_5f1d36f1,
    0x510e527f_ade682d1,
    0x9b05688c_2b3e6c1f,
    0x1f83d9ab_fb41bd6b,
    0x5be0cd19_137e2179,
];

/// SHA-256 digest. Registry checksums, tree checksums and the
/// `.prlib` footer all use this.
pub fn sha256_digest(data: &[u8]) -> [u8; 32] {
    let mut state = SHA256_H;
    let bit_len = (data.len() as u64).wrapping_mul(8);
    let mut padded = Vec::with_capacity(data.len() + 72);
    padded.extend_from_slice(data);
    padded.push(0x80);
    while padded.len() % 64 != 56 {
        padded.push(0);
    }
    padded.extend_from_slice(&bit_len.to_be_bytes());
    for block in padded.as_chunks::<64>().0 {
        let mut w = [0u32; 64];
        for i in 0..16 {
            w[i] = u32::from_be_bytes([
                block[i * 4],
                block[i * 4 + 1],
                block[i * 4 + 2],
                block[i * 4 + 3],
            ]);
        }
        for i in 16..64 {
            let s0 = w[i - 15].rotate_right(7) ^ w[i - 15].rotate_right(18) ^ (w[i - 15] >> 3);
            let s1 = w[i - 2].rotate_right(17) ^ w[i - 2].rotate_right(19) ^ (w[i - 2] >> 10);
            w[i] = w[i - 16]
                .wrapping_add(s0)
                .wrapping_add(w[i - 7])
                .wrapping_add(s1);
        }
        let (mut a, mut b, mut c, mut d, mut e, mut f, mut g, mut h) = (
            state[0], state[1], state[2], state[3], state[4], state[5], state[6], state[7],
        );
        for i in 0..64 {
            let s1 = e.rotate_right(6) ^ e.rotate_right(11) ^ e.rotate_right(25);
            let ch = (e & f) ^ (!e & g);
            let t1 = h
                .wrapping_add(s1)
                .wrapping_add(ch)
                .wrapping_add(SHA256_K[i])
                .wrapping_add(w[i]);
            let s0 = a.rotate_right(2) ^ a.rotate_right(13) ^ a.rotate_right(22);
            let maj = (a & b) ^ (a & c) ^ (b & c);
            let t2 = s0.wrapping_add(maj);
            h = g;
            g = f;
            f = e;
            e = d.wrapping_add(t1);
            d = c;
            c = b;
            b = a;
            a = t1.wrapping_add(t2);
        }
        state[0] = state[0].wrapping_add(a);
        state[1] = state[1].wrapping_add(b);
        state[2] = state[2].wrapping_add(c);
        state[3] = state[3].wrapping_add(d);
        state[4] = state[4].wrapping_add(e);
        state[5] = state[5].wrapping_add(f);
        state[6] = state[6].wrapping_add(g);
        state[7] = state[7].wrapping_add(h);
    }
    let mut out = [0u8; 32];
    for (i, word) in state.iter().enumerate() {
        out[i * 4..i * 4 + 4].copy_from_slice(&word.to_be_bytes());
    }
    out
}

/// SHA-512 digest. Only Ed25519 verification needs this.
pub fn sha512_digest(data: &[u8]) -> [u8; 64] {
    let mut state = SHA512_H;
    let bit_len = (data.len() as u128).wrapping_mul(8);
    let mut padded = Vec::with_capacity(data.len() + 144);
    padded.extend_from_slice(data);
    padded.push(0x80);
    while padded.len() % 128 != 112 {
        padded.push(0);
    }
    padded.extend_from_slice(&bit_len.to_be_bytes());
    for block in padded.as_chunks::<128>().0 {
        let mut w = [0u64; 80];
        for i in 0..16 {
            let mut word = [0u8; 8];
            word.copy_from_slice(&block[i * 8..i * 8 + 8]);
            w[i] = u64::from_be_bytes(word);
        }
        for i in 16..80 {
            let s0 = w[i - 15].rotate_right(1) ^ w[i - 15].rotate_right(8) ^ (w[i - 15] >> 7);
            let s1 = w[i - 2].rotate_right(19) ^ w[i - 2].rotate_right(61) ^ (w[i - 2] >> 6);
            w[i] = w[i - 16]
                .wrapping_add(s0)
                .wrapping_add(w[i - 7])
                .wrapping_add(s1);
        }
        let (mut a, mut b, mut c, mut d, mut e, mut f, mut g, mut h) = (
            state[0], state[1], state[2], state[3], state[4], state[5], state[6], state[7],
        );
        for i in 0..80 {
            let s1 = e.rotate_right(14) ^ e.rotate_right(18) ^ e.rotate_right(41);
            let ch = (e & f) ^ (!e & g);
            let t1 = h
                .wrapping_add(s1)
                .wrapping_add(ch)
                .wrapping_add(SHA512_K[i])
                .wrapping_add(w[i]);
            let s0 = a.rotate_right(28) ^ a.rotate_right(34) ^ a.rotate_right(39);
            let maj = (a & b) ^ (a & c) ^ (b & c);
            let t2 = s0.wrapping_add(maj);
            h = g;
            g = f;
            f = e;
            e = d.wrapping_add(t1);
            d = c;
            c = b;
            b = a;
            a = t1.wrapping_add(t2);
        }
        state[0] = state[0].wrapping_add(a);
        state[1] = state[1].wrapping_add(b);
        state[2] = state[2].wrapping_add(c);
        state[3] = state[3].wrapping_add(d);
        state[4] = state[4].wrapping_add(e);
        state[5] = state[5].wrapping_add(f);
        state[6] = state[6].wrapping_add(g);
        state[7] = state[7].wrapping_add(h);
    }
    let mut out = [0u8; 64];
    for (i, word) in state.iter().enumerate() {
        out[i * 8..i * 8 + 8].copy_from_slice(&word.to_be_bytes());
    }
    out
}

/// HMAC-SHA256, the legacy registry signing primitive
/// (`reg_hmac_hex`). Keys longer than the block size are hashed
/// first, per RFC 2104.
pub fn hmac_sha256(key: &[u8], message: &[u8]) -> [u8; 32] {
    let mut key_block = [0u8; 64];
    if key.len() > 64 {
        key_block[..32].copy_from_slice(&sha256_digest(key));
    } else {
        key_block[..key.len()].copy_from_slice(key);
    }
    let mut inner = Vec::with_capacity(64 + message.len());
    inner.extend(key_block.iter().map(|b| b ^ 0x36));
    inner.extend_from_slice(message);
    let inner_hash = sha256_digest(&inner);
    let mut outer = Vec::with_capacity(64 + 32);
    outer.extend(key_block.iter().map(|b| b ^ 0x5c));
    outer.extend_from_slice(&inner_hash);
    sha256_digest(&outer)
}

/// A SHA-256 checksum in registry form: `sha256:<64 hex>`.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub struct Checksum(pub [u8; 32]);

impl Checksum {
    pub fn of(data: &[u8]) -> Self {
        Checksum(sha256_digest(data))
    }

    /// Parse the prefixed `sha256:<hex>` form
    /// (`reg_checksum_valid`).
    pub fn parse(text: &str) -> Result<Self> {
        let hex = text.strip_prefix("sha256:").ok_or_else(|| {
            RegistryError::invalid(format!("checksum `{text}` lacks the sha256: prefix"))
        })?;
        Ok(Checksum(hex_decode_exact(hex, "checksum")?))
    }

    /// Parse bare 64-hex (META `source_checksum`, footer hex).
    pub fn parse_bare(text: &str) -> Result<Self> {
        Ok(Checksum(hex_decode_exact(text, "checksum")?))
    }

    /// The 64-hex digest without the prefix.
    pub fn hex(&self) -> String {
        hex_encode(&self.0)
    }

    /// First 8 hex chars: the `.prlib` symbol-mangling hash.
    pub fn hash8(&self) -> String {
        self.hex()[..8].to_string()
    }
}

impl fmt::Display for Checksum {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "sha256:{}", self.hex())
    }
}

/// A package or artifact signature in full form:
/// `ed25519:<pubkey-hex>:<sig-hex>` (preferred) or legacy
/// `hmac-sha256:<hex>`. Bare 64-hex is normalized to HMAC on
/// read, matching `reg_read_sig` / lock parsing.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
pub enum Signature {
    Ed25519 {
        pubkey: [u8; 32],
        signature: [u8; 64],
    },
    HmacSha256([u8; 32]),
}

impl Signature {
    pub fn parse(text: &str) -> Result<Self> {
        if let Some(rest) = text.strip_prefix("ed25519:") {
            let (pub_hex, sig_hex) = rest.split_once(':').ok_or_else(|| {
                RegistryError::invalid("ed25519 signature lacks the pubkey:signature split")
            })?;
            return Ok(Signature::Ed25519 {
                pubkey: hex_decode_exact(pub_hex, "ed25519 pubkey")?,
                signature: hex_decode_exact(sig_hex, "ed25519 signature")?,
            });
        }
        if let Some(hex) = text.strip_prefix("hmac-sha256:") {
            return Ok(Signature::HmacSha256(hex_decode_exact(
                hex,
                "hmac-sha256 signature",
            )?));
        }
        // Legacy bare HMAC hex.
        Ok(Signature::HmacSha256(hex_decode_exact(text, "signature")?))
    }

    pub fn is_ed25519(&self) -> bool {
        matches!(self, Signature::Ed25519 { .. })
    }
}

impl fmt::Display for Signature {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Signature::Ed25519 { pubkey, signature } => write!(
                f,
                "ed25519:{}:{}",
                hex_encode(pubkey),
                hex_encode(signature)
            ),
            Signature::HmacSha256(mac) => write!(f, "hmac-sha256:{}", hex_encode(mac)),
        }
    }
}

/// Keys a caller may configure for verification, mirroring
/// `--sign-key` / `PIRBABA_SIGNING_KEY` and
/// `--verify-pubkey` / `PIRBABA_ED25519_PUBKEY`. This core
/// never reads the environment itself.
#[derive(Debug, Clone, Default)]
pub struct VerifyKeys {
    /// HMAC shared secret, if configured.
    pub hmac_key: Option<Vec<u8>>,
    /// Trusted Ed25519 pubkey; when set, a signature whose
    /// embedded pubkey differs is rejected.
    pub ed25519_pubkey: Option<[u8; 32]>,
}

/// Outcome of checking signature metadata, mirroring
/// `reg_sig_check_msg` / `reg_verify_sig` reporting. An invalid
/// signature is an `Err`, never a status.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SignatureStatus {
    /// No signature metadata at all (legacy unsigned package).
    Unsigned,
    /// HMAC-signed but no key configured to check it with.
    SignedUnverified,
    /// Cryptographically verified. `trusted` is true only when
    /// a configured Ed25519 pubkey matched the embedded one;
    /// HMAC verification and embedded-key Ed25519 verification
    /// are trust-on-first-use against the registry metadata.
    Verified { trusted: bool },
}

/// Signing message for a source package (`reg_pkg_msg`).
pub fn package_signature_message(name: &str, version: &str, checksum_hex: &str) -> Vec<u8> {
    format!("pirbaba-package-v1\n{name}\n{version}\n{checksum_hex}\n").into_bytes()
}

/// Signing message for a `.prlib` artifact (`prl_msg`).
/// `whole_hex` is the whole-file SHA-256 hex,
/// `source_checksum_hex` the bare source tree checksum hex.
pub fn prlib_signature_message(
    name: &str,
    version: &str,
    target: Target,
    abi: u32,
    whole_hex: &str,
    source_checksum_hex: &str,
) -> Vec<u8> {
    format!(
        "pirbaba-prlib-v1\n{name}\n{version}\n{}\n{abi}\n{whole_hex}\n{source_checksum_hex}\n",
        target.name()
    )
    .into_bytes()
}

/// Verify one signature over one message. Ed25519 always
/// verifies cryptographically (embedded pubkey, plus the
/// trusted-pubkey match when configured); HMAC verifies only
/// when a key is configured, otherwise `SignedUnverified`.
pub fn verify_signature_message(
    signature: &Signature,
    message: &[u8],
    keys: &VerifyKeys,
) -> Result<SignatureStatus> {
    match signature {
        Signature::Ed25519 { pubkey, signature } => {
            let trusted = match &keys.ed25519_pubkey {
                Some(expected) => {
                    if !constant_time_eq(expected, pubkey) {
                        return Err(RegistryError::Signature(
                            "embedded pubkey does not match the configured trusted pubkey"
                                .to_string(),
                        ));
                    }
                    true
                }
                None => false,
            };
            if ed25519_verify(pubkey, message, signature) {
                Ok(SignatureStatus::Verified { trusted })
            } else {
                Err(RegistryError::Signature(
                    "ed25519 signature does not verify".to_string(),
                ))
            }
        }
        Signature::HmacSha256(mac) => match &keys.hmac_key {
            None => Ok(SignatureStatus::SignedUnverified),
            Some(key) => {
                if constant_time_eq(&hmac_sha256(key, message), mac) {
                    Ok(SignatureStatus::Verified { trusted: false })
                } else {
                    Err(RegistryError::Signature(
                        "hmac-sha256 signature does not verify (tampered or wrong key)".to_string(),
                    ))
                }
            }
        },
    }
}

/// Verify optional package signature metadata; `None` is
/// `Unsigned`, exactly as the shipped compiler reports it.
pub fn verify_package_signature(
    signature: Option<&Signature>,
    name: &str,
    version: &str,
    checksum: &Checksum,
    keys: &VerifyKeys,
) -> Result<SignatureStatus> {
    match signature {
        None => Ok(SignatureStatus::Unsigned),
        Some(sig) => verify_signature_message(
            sig,
            &package_signature_message(name, version, &checksum.hex()),
            keys,
        ),
    }
}

/// Produce a legacy HMAC signature over a message. Ed25519
/// signing is deliberately not in this core: seed handling
/// belongs to the CLI/keygen layer, and a verify-only core
/// cannot leak a seed it never holds.
pub fn sign_hmac_message(key: &[u8], message: &[u8]) -> Signature {
    Signature::HmacSha256(hmac_sha256(key, message))
}

// ----------------------------------------------------------------
// Ed25519 verification (RFC 8032, pure; verify only)
// ----------------------------------------------------------------
//
// Field arithmetic mod p = 2^255 - 19 on four little-endian
// u64 limbs, always canonical (0 <= x < p). Multiplication
// forms the 512-bit product and folds with 2^255 = 19 (mod p).
// Points use affine twisted-Edwards coordinates (a = -1) with
// the unified addition formula; every verify input is public,
// so this is not constant-time and must never be reused on a
// signing path. Strictness matches compiler/ed25519.prr:
// cofactorless equation [S]B = R + [k]A, non-canonical y
// (>= p) rejected, x = 0 with the sign bit set rejected,
// S >= L rejected, small-order A or R rejected.

type Fe = [u64; 4];

/// p = 2^255 - 19.
const FE_P: Fe = [
    0xffff_ffff_ffff_ffed,
    0xffff_ffff_ffff_ffff,
    0xffff_ffff_ffff_ffff,
    0x7fff_ffff_ffff_ffff,
];
/// Group order L = 2^252 + 27742317777372353535851937790883648493.
const ED_L: Fe = [
    0x5812_631a_5cf5_d3ed,
    0x14de_f9de_a2f7_9cd6,
    0,
    0x1000_0000_0000_0000,
];

fn fe_cmp(a: &Fe, b: &Fe) -> core::cmp::Ordering {
    for i in (0..4).rev() {
        match a[i].cmp(&b[i]) {
            core::cmp::Ordering::Equal => {}
            other => return other,
        }
    }
    core::cmp::Ordering::Equal
}

fn fe_is_zero(a: &Fe) -> bool {
    a.iter().all(|limb| *limb == 0)
}

/// a - b for a >= b (both < 2^256), no reduction.
fn fe_sub_raw(a: &Fe, b: &Fe) -> Fe {
    let mut out = [0u64; 4];
    let mut borrow = 0u64;
    for i in 0..4 {
        let (r1, b1) = a[i].overflowing_sub(b[i]);
        let (r2, b2) = r1.overflowing_sub(borrow);
        out[i] = r2;
        borrow = u64::from(b1 || b2);
    }
    out
}

fn fe_add(a: &Fe, b: &Fe) -> Fe {
    let mut out = [0u64; 4];
    let mut carry = 0u128;
    for i in 0..4 {
        let sum = u128::from(a[i]) + u128::from(b[i]) + carry;
        out[i] = sum as u64;
        carry = sum >> 64;
    }
    // a, b < p so the sum is < 2p < 2^256: one conditional
    // subtraction canonicalizes it.
    if fe_cmp(&out, &FE_P) != core::cmp::Ordering::Less {
        out = fe_sub_raw(&out, &FE_P);
    }
    out
}

fn fe_sub(a: &Fe, b: &Fe) -> Fe {
    if fe_cmp(a, b) == core::cmp::Ordering::Less {
        // a + p - b, computed as p - (b - a).
        fe_sub_raw(&FE_P, &fe_sub_raw(b, a))
    } else {
        fe_sub_raw(a, b)
    }
}

fn fe_neg(a: &Fe) -> Fe {
    if fe_is_zero(a) {
        *a
    } else {
        fe_sub_raw(&FE_P, a)
    }
}

/// Reduce a 512-bit value mod p by folding at bit 255
/// (2^255 = 19 mod p) until it fits, then canonicalize.
fn fe_reduce(mut wide: [u64; 8]) -> Fe {
    // Each fold replaces hi (bits >= 255) with 19 * hi added to
    // the low 255 bits. Two folds always suffice for a product
    // of two canonical elements; loop for safety with a bound.
    for _ in 0..4 {
        if wide[4..].iter().all(|limb| *limb == 0) && wide[3] < (1u64 << 63) {
            break;
        }
        // hi = wide >> 255, lo = wide mod 2^255.
        let mut hi = [0u64; 4];
        for i in 0..4 {
            let low = wide[i + 3] >> 63;
            let high = if i + 4 < 8 { wide[i + 4] << 1 } else { 0 };
            hi[i] = low | high;
        }
        let mut lo = [
            wide[0],
            wide[1],
            wide[2],
            wide[3] & ((1u64 << 63) - 1),
            0,
            0,
            0,
            0,
        ];
        // lo += 19 * hi
        let mut carry = 0u128;
        for i in 0..4 {
            let sum = u128::from(lo[i]) + 19 * u128::from(hi[i]) + carry;
            lo[i] = sum as u64;
            carry = sum >> 64;
        }
        let mut i = 4;
        while carry > 0 && i < 8 {
            let sum = u128::from(lo[i]) + carry;
            lo[i] = sum as u64;
            carry = sum >> 64;
            i += 1;
        }
        wide = lo;
    }
    let mut out = [wide[0], wide[1], wide[2], wide[3]];
    while fe_cmp(&out, &FE_P) != core::cmp::Ordering::Less {
        out = fe_sub_raw(&out, &FE_P);
    }
    out
}

fn fe_mul(a: &Fe, b: &Fe) -> Fe {
    let mut wide = [0u64; 8];
    for (i, a_limb) in a.iter().enumerate() {
        let mut carry = 0u128;
        for (j, b_limb) in b.iter().enumerate() {
            let idx = i + j;
            let sum = u128::from(wide[idx]) + u128::from(*a_limb) * u128::from(*b_limb) + carry;
            wide[idx] = sum as u64;
            carry = sum >> 64;
        }
        let mut idx = i + 4;
        while carry > 0 {
            let sum = u128::from(wide[idx]) + carry;
            wide[idx] = sum as u64;
            carry = sum >> 64;
            idx += 1;
        }
    }
    fe_reduce(wide)
}

fn fe_pow(base: &Fe, exp: &Fe) -> Fe {
    let mut result: Fe = [1, 0, 0, 0];
    for bit in (0..256).rev() {
        result = fe_mul(&result, &result);
        if (exp[bit / 64] >> (bit % 64)) & 1 == 1 {
            result = fe_mul(&result, base);
        }
    }
    result
}

fn fe_inv(a: &Fe) -> Fe {
    // p - 2 = 2^255 - 21.
    let exp: Fe = [
        0xffff_ffff_ffff_ffeb,
        0xffff_ffff_ffff_ffff,
        0xffff_ffff_ffff_ffff,
        0x7fff_ffff_ffff_ffff,
    ];
    fe_pow(a, &exp)
}

/// d = -121665 / 121666 (mod p), derived, not hardcoded limbs.
fn ed_d() -> Fe {
    let num: Fe = [121665, 0, 0, 0];
    let den: Fe = [121666, 0, 0, 0];
    fe_neg(&fe_mul(&num, &fe_inv(&den)))
}

/// sqrt(-1) = 2^((p-1)/4) (mod p).
fn ed_sqrt_m1() -> Fe {
    // (p - 1) / 4 = 2^253 - 5.
    let exp: Fe = [
        0xffff_ffff_ffff_fffb,
        0xffff_ffff_ffff_ffff,
        0xffff_ffff_ffff_ffff,
        0x1fff_ffff_ffff_ffff,
    ];
    fe_pow(&[2, 0, 0, 0], &exp)
}

#[derive(Clone, Copy)]
struct EdPoint {
    x: Fe,
    y: Fe,
}

fn ed_identity() -> EdPoint {
    EdPoint {
        x: [0, 0, 0, 0],
        y: [1, 0, 0, 0],
    }
}

/// Unified addition for a = -1 (complete: d is a non-square).
fn ed_add(p: &EdPoint, q: &EdPoint, d: &Fe) -> EdPoint {
    let x1x2 = fe_mul(&p.x, &q.x);
    let y1y2 = fe_mul(&p.y, &q.y);
    let dxxyy = fe_mul(d, &fe_mul(&x1x2, &y1y2));
    let x_num = fe_add(&fe_mul(&p.x, &q.y), &fe_mul(&q.x, &p.y));
    let y_num = fe_add(&y1y2, &x1x2);
    let one: Fe = [1, 0, 0, 0];
    EdPoint {
        x: fe_mul(&x_num, &fe_inv(&fe_add(&one, &dxxyy))),
        y: fe_mul(&y_num, &fe_inv(&fe_sub(&one, &dxxyy))),
    }
}

fn ed_scalarmult(point: &EdPoint, scalar: &[u8; 32], d: &Fe) -> EdPoint {
    let mut acc = ed_identity();
    for bit in (0..256).rev() {
        acc = ed_add(&acc, &acc, d);
        if (scalar[bit / 8] >> (bit % 8)) & 1 == 1 {
            acc = ed_add(&acc, point, d);
        }
    }
    acc
}

fn ed_is_identity(p: &EdPoint) -> bool {
    fe_is_zero(&p.x) && p.y == [1, 0, 0, 0]
}

fn ed_small_order(p: &EdPoint, d: &Fe) -> bool {
    let mut acc = *p;
    for _ in 0..3 {
        acc = ed_add(&acc, &acc, d);
    }
    ed_is_identity(&acc)
}

/// Decode a canonical point encoding; `None` for non-canonical
/// y, no square root, or x = 0 with the sign bit set.
fn ed_decompress(bytes: &[u8; 32], d: &Fe) -> Option<EdPoint> {
    let sign = bytes[31] >> 7;
    let mut y_bytes = *bytes;
    y_bytes[31] &= 0x7f;
    let mut y: Fe = [0; 4];
    for i in 0..4 {
        let mut limb = [0u8; 8];
        limb.copy_from_slice(&y_bytes[i * 8..i * 8 + 8]);
        y[i] = u64::from_le_bytes(limb);
    }
    if fe_cmp(&y, &FE_P) != core::cmp::Ordering::Less {
        return None;
    }
    // x^2 = (y^2 - 1) / (d y^2 + 1)
    let y2 = fe_mul(&y, &y);
    let u = fe_sub(&y2, &[1, 0, 0, 0]);
    let v = fe_add(&fe_mul(d, &y2), &[1, 0, 0, 0]);
    // Candidate x = (u/v)^((p+3)/8), exponent 2^252 - 2.
    let exp: Fe = [
        0xffff_ffff_ffff_fffe,
        0xffff_ffff_ffff_ffff,
        0xffff_ffff_ffff_ffff,
        0x0fff_ffff_ffff_ffff,
    ];
    let ratio = fe_mul(&u, &fe_inv(&v));
    let mut x = fe_pow(&ratio, &exp);
    let vx2 = fe_mul(&v, &fe_mul(&x, &x));
    if vx2 == fe_neg(&u) {
        x = fe_mul(&x, &ed_sqrt_m1());
    } else if vx2 != u {
        return None;
    }
    if fe_is_zero(&x) && sign == 1 {
        return None;
    }
    if (x[0] & 1) as u8 != sign {
        x = fe_neg(&x);
    }
    Some(EdPoint { x, y })
}

/// The Ed25519 base point, decoded from its canonical encoding
/// 0x58 0x66…0x66 (y = 4/5, even x).
fn ed_base_point(d: &Fe) -> EdPoint {
    let mut encoding = [0x66u8; 32];
    encoding[0] = 0x58;
    // Decoding the base point cannot fail; fall back to the
    // identity rather than panicking if the field code is ever
    // broken, so verification simply fails closed.
    ed_decompress(&encoding, d).unwrap_or_else(ed_identity)
}

/// Reduce a 512-bit hash modulo L, returning 32 little-endian
/// bytes. The hash is interpreted as a little-endian integer
/// (RFC 8032 `Hint`). Bit-serial double-and-subtract; the
/// hash is public.
fn ed_reduce_mod_l(hash: &[u8; 64]) -> [u8; 32] {
    // Accumulator < 2L fits in five limbs.
    let mut acc = [0u64; 5];
    for bit in (0..512).rev() {
        // acc *= 2
        let mut carry = 0u64;
        for limb in acc.iter_mut() {
            let next = *limb >> 63;
            *limb = (*limb << 1) | carry;
            carry = next;
        }
        if (hash[bit / 8] >> (bit % 8)) & 1 == 1 {
            acc[0] |= 1;
        }
        // if acc >= L { acc -= L }
        let ge = acc[4] > 0
            || fe_cmp(&[acc[0], acc[1], acc[2], acc[3]], &ED_L) != core::cmp::Ordering::Less;
        if ge {
            let mut borrow = 0u64;
            for i in 0..4 {
                let (r1, b1) = acc[i].overflowing_sub(ED_L[i]);
                let (r2, b2) = r1.overflowing_sub(borrow);
                acc[i] = r2;
                borrow = u64::from(b1 || b2);
            }
            acc[4] -= borrow;
        }
    }
    let mut out = [0u8; 32];
    for i in 0..4 {
        out[i * 8..i * 8 + 8].copy_from_slice(&acc[i].to_le_bytes());
    }
    out
}

/// Verify a pure Ed25519 signature (RFC 8032) with the shipped
/// compiler's strictness: S < L, canonical encodings, no
/// small-order A or R, cofactorless equation. All inputs are
/// public; this is verify-only and not constant-time.
pub fn ed25519_verify(pubkey: &[u8; 32], message: &[u8], signature: &[u8; 64]) -> bool {
    let d = ed_d();
    let mut r_bytes = [0u8; 32];
    r_bytes.copy_from_slice(&signature[..32]);
    let mut s_bytes = [0u8; 32];
    s_bytes.copy_from_slice(&signature[32..]);
    let mut s: Fe = [0; 4];
    for i in 0..4 {
        let mut limb = [0u8; 8];
        limb.copy_from_slice(&s_bytes[i * 8..i * 8 + 8]);
        s[i] = u64::from_le_bytes(limb);
    }
    if fe_cmp(&s, &ED_L) != core::cmp::Ordering::Less {
        return false;
    }
    let a_point = match ed_decompress(pubkey, &d) {
        Some(p) => p,
        None => return false,
    };
    let r_point = match ed_decompress(&r_bytes, &d) {
        Some(p) => p,
        None => return false,
    };
    if ed_small_order(&a_point, &d) || ed_small_order(&r_point, &d) {
        return false;
    }
    let mut hash_input = Vec::with_capacity(64 + message.len());
    hash_input.extend_from_slice(&r_bytes);
    hash_input.extend_from_slice(pubkey);
    hash_input.extend_from_slice(message);
    let k = ed_reduce_mod_l(&sha512_digest(&hash_input));
    let base = ed_base_point(&d);
    let lhs = ed_scalarmult(&base, &s_bytes, &d);
    let rhs = ed_add(&r_point, &ed_scalarmult(&a_point, &k, &d), &d);
    lhs.x == rhs.x && lhs.y == rhs.y
}

// ----------------------------------------------------------------
// Manifest (pirbaba.toml) and lockfile (pirbaba.lock)
// ----------------------------------------------------------------

/// One `[dependencies]` entry. A `path` dependency wins over a
/// version requirement when both are written, matching
/// `reg_parse_manifest`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Dependency {
    pub name: String,
    pub req: Option<VersionReq>,
    pub path: Option<String>,
    /// Unknown inline-table keys, retained verbatim so a future
    /// manifest knob is never silently dropped by this parser.
    pub extra: BTreeMap<String, String>,
}

impl Dependency {
    pub fn is_path(&self) -> bool {
        self.path.is_some()
    }
}

/// Parsed `pirbaba.toml` (the registry-relevant subset plus
/// retained unknown keys). Parsing does not require a package
/// identity — application manifests parse too; call
/// [`Manifest::validate_for_publish`] for the publish gate.
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Manifest {
    pub name: Option<String>,
    pub version: Option<Version>,
    /// Version exactly as written (directory spelling).
    pub version_raw: Option<String>,
    pub entry: Option<String>,
    pub description: Option<String>,
    pub license: Option<String>,
    /// `[registry] path`, if present.
    pub registry_path: Option<String>,
    pub dependencies: Vec<Dependency>,
    /// Unknown `section.key` values, retained verbatim.
    pub extra: BTreeMap<String, String>,
}

/// Strip a `#` comment that is outside quotes.
fn strip_comment(line: &str) -> &str {
    let bytes = line.as_bytes();
    let mut in_quote = false;
    let mut escaped = false;
    for (i, b) in bytes.iter().enumerate() {
        match b {
            b'\\' if in_quote => escaped = !escaped,
            b'"' if !escaped => in_quote = !in_quote,
            b'#' if !in_quote => return &line[..i],
            _ => escaped = false,
        }
    }
    line
}

/// Parse a TOML basic string (`"..."` with `\"`, `\\`, `\n`,
/// `\t`, `\r` escapes) or return the bare value trimmed. The
/// shipped parser only unquotes; escapes are a safe superset
/// because a literal backslash in a quoted registry field was
/// never meaningful.
fn parse_toml_string(raw: &str, line: usize) -> Result<String> {
    let value = raw.trim();
    if let Some(inner) = value.strip_prefix('"') {
        let inner = inner
            .strip_suffix('"')
            .ok_or_else(|| RegistryError::parse(line, format!("unterminated string `{value}`")))?;
        let mut out = String::with_capacity(inner.len());
        let mut chars = inner.chars();
        while let Some(c) = chars.next() {
            if c != '\\' {
                out.push(c);
                continue;
            }
            match chars.next() {
                Some('"') => out.push('"'),
                Some('\\') => out.push('\\'),
                Some('n') => out.push('\n'),
                Some('t') => out.push('\t'),
                Some('r') => out.push('\r'),
                Some(other) => {
                    return Err(RegistryError::parse(
                        line,
                        format!("unsupported escape `\\{other}` in string"),
                    ))
                }
                None => return Err(RegistryError::parse(line, "trailing backslash in string")),
            }
        }
        Ok(out)
    } else {
        Ok(value.to_string())
    }
}

/// Split `key = value` at the first `=` outside quotes/braces.
fn split_key_value(line: &str) -> Option<(&str, &str)> {
    let bytes = line.as_bytes();
    let mut in_quote = false;
    let mut depth = 0i32;
    for (i, b) in bytes.iter().enumerate() {
        match b {
            b'"' => in_quote = !in_quote,
            b'{' | b'[' if !in_quote => depth += 1,
            b'}' | b']' if !in_quote => depth -= 1,
            b'=' if !in_quote && depth == 0 => {
                return Some((line[..i].trim(), line[i + 1..].trim()));
            }
            _ => {}
        }
    }
    None
}

/// Split on `sep` outside quotes and nested braces/brackets.
fn split_top_level(text: &str, sep: char) -> Vec<&str> {
    let mut parts = Vec::new();
    let mut in_quote = false;
    let mut depth = 0i32;
    let mut start = 0usize;
    for (i, c) in text.char_indices() {
        match c {
            '"' => in_quote = !in_quote,
            '{' | '[' if !in_quote => depth += 1,
            '}' | ']' if !in_quote => depth -= 1,
            _ if c == sep && !in_quote && depth == 0 => {
                parts.push(&text[start..i]);
                start = i + c.len_utf8();
            }
            _ => {}
        }
    }
    parts.push(&text[start..]);
    parts
}

fn parse_dependency(name: &str, raw: &str, line: usize) -> Result<Dependency> {
    require_package_name(name)
        .map_err(|_| RegistryError::parse(line, format!("invalid dependency name `{name}`")))?;
    let value = raw.trim();
    if let Some(inner) = value.strip_prefix('{') {
        let inner = inner.strip_suffix('}').ok_or_else(|| {
            RegistryError::parse(line, format!("unterminated inline table for `{name}`"))
        })?;
        let mut dep = Dependency {
            name: name.to_string(),
            req: None,
            path: None,
            extra: BTreeMap::new(),
        };
        for part in split_top_level(inner, ',') {
            let part = part.trim();
            if part.is_empty() {
                continue;
            }
            let (key, val) = split_key_value(part).ok_or_else(|| {
                RegistryError::parse(line, format!("bad inline entry `{part}` for `{name}`"))
            })?;
            match key {
                "version" => {
                    dep.req = Some(VersionReq::parse(&parse_toml_string(val, line)?).map_err(
                        |_| {
                            RegistryError::parse(
                                line,
                                format!("invalid version requirement for `{name}`"),
                            )
                        },
                    )?);
                }
                "path" => dep.path = Some(parse_toml_string(val, line)?),
                other => {
                    dep.extra
                        .insert(other.to_string(), parse_toml_string(val, line)?);
                }
            }
        }
        if dep.req.is_none() && dep.path.is_none() {
            return Err(RegistryError::parse(
                line,
                format!("dependency `{name}` needs a version or a path"),
            ));
        }
        Ok(dep)
    } else {
        let req_text = parse_toml_string(value, line)?;
        let req = VersionReq::parse(&req_text).map_err(|_| {
            RegistryError::parse(
                line,
                format!("invalid version requirement `{req_text}` for `{name}`"),
            )
        })?;
        Ok(Dependency {
            name: name.to_string(),
            req: Some(req),
            path: None,
            extra: BTreeMap::new(),
        })
    }
}

impl Manifest {
    /// Parse manifest text. Input cap matches the shipped
    /// parser's 256 KiB read buffer. Top-level
    /// name/version/entry are accepted as well as `[package]`
    /// ones (the CLI manifest form).
    pub fn parse(text: &str) -> Result<Self> {
        if text.len() >= 262_144 {
            return Err(RegistryError::invalid("manifest exceeds 256 KiB"));
        }
        let mut manifest = Manifest::default();
        let mut section = String::new();
        for (index, raw_line) in text.lines().enumerate() {
            let line_no = index + 1;
            let line = strip_comment(raw_line).trim();
            if line.is_empty() {
                continue;
            }
            if let Some(inner) = line.strip_prefix('[') {
                let inner = inner.strip_suffix(']').ok_or_else(|| {
                    RegistryError::parse(line_no, format!("bad section header `{line}`"))
                })?;
                section = inner.trim().to_string();
                continue;
            }
            let (key, value) = split_key_value(line).ok_or_else(|| {
                RegistryError::parse(line_no, format!("expected `key = value`, got `{line}`"))
            })?;
            match (section.as_str(), key) {
                ("package", "name") | ("", "name") => {
                    manifest.name = Some(parse_toml_string(value, line_no)?);
                }
                ("package", "version") | ("", "version") => {
                    let raw = parse_toml_string(value, line_no)?;
                    manifest.version = Some(Version::parse(&raw).map_err(|_| {
                        RegistryError::parse(line_no, format!("invalid package version `{raw}`"))
                    })?);
                    manifest.version_raw = Some(raw);
                }
                ("package", "entry") | ("", "entry") => {
                    manifest.entry = Some(parse_toml_string(value, line_no)?);
                }
                ("package", "description") => {
                    manifest.description = Some(parse_toml_string(value, line_no)?);
                }
                ("package", "license") => {
                    manifest.license = Some(parse_toml_string(value, line_no)?);
                }
                ("registry", "path") => {
                    manifest.registry_path = Some(parse_toml_string(value, line_no)?);
                }
                ("dependencies", name) => {
                    manifest
                        .dependencies
                        .push(parse_dependency(name, value, line_no)?);
                }
                _ => {
                    let full_key = if section.is_empty() {
                        key.to_string()
                    } else {
                        format!("{section}.{key}")
                    };
                    manifest
                        .extra
                        .insert(full_key, parse_toml_string(value, line_no)?);
                }
            }
        }
        Ok(manifest)
    }

    /// The publish gate (`reg_publish`): valid name, valid
    /// version, library entry exactly `src/lib.prr` (an absent
    /// entry defaults to it in the shipped compiler only when
    /// the file exists — the caller checks existence).
    pub fn validate_for_publish(&self) -> Result<(&str, &str)> {
        let name = self
            .name
            .as_deref()
            .ok_or_else(|| RegistryError::invalid("manifest has no [package] name"))?;
        require_package_name(name)?;
        let version_raw = self
            .version_raw
            .as_deref()
            .ok_or_else(|| RegistryError::invalid("manifest has no [package] version"))?;
        if let Some(entry) = &self.entry {
            if entry != "src/lib.prr" {
                return Err(RegistryError::invalid(
                    "library entry must be src/lib.prr to publish",
                ));
            }
        }
        Ok((name, version_raw))
    }
}

/// A prebuilt artifact pinned in the lockfile for one target.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PrebuiltPin {
    pub target: Target,
    pub abi: u32,
    /// Whole-`.prlib`-file checksum.
    pub checksum: Checksum,
    pub signature: Option<Signature>,
    pub compiler: String,
}

/// Where a locked package came from.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum LockSource {
    Registry,
    Path(String),
}

/// One `[[package]]` lock entry.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct LockPackage {
    pub name: String,
    pub version: Version,
    pub version_raw: String,
    pub source: LockSource,
    pub checksum: Checksum,
    pub signature: Option<Signature>,
    /// Prebuilt pins, native target first when rendered.
    pub prebuilt: Vec<PrebuiltPin>,
    /// `name version` strings, as written.
    pub dependencies: Vec<String>,
    /// Unknown keys, retained on parse (not re-rendered: the
    /// shipped writer emits only known keys, and an older
    /// compiler reading a newer lock must degrade to source).
    pub extra: BTreeMap<String, String>,
}

impl LockPackage {
    pub fn prebuilt_for(&self, target: Target) -> Option<&PrebuiltPin> {
        self.prebuilt.iter().find(|pin| pin.target == target)
    }
}

/// Parsed `pirbaba.lock` (format version 1).
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct Lockfile {
    pub packages: Vec<LockPackage>,
}

/// Partial prebuilt pin while parsing: (abi, checksum,
/// signature, compiler), each optional until validated.
type PinParts = (
    Option<u32>,
    Option<Checksum>,
    Option<Signature>,
    Option<String>,
);

#[derive(Default)]
struct LockPackageBuilder {
    name: Option<String>,
    version_raw: Option<String>,
    source: Option<LockSource>,
    checksum: Option<Checksum>,
    signature: Option<Signature>,
    pins: BTreeMap<Target, PinParts>,
    dependencies: Vec<String>,
    extra: BTreeMap<String, String>,
}

impl LockPackageBuilder {
    fn finish(self, line: usize) -> Result<LockPackage> {
        let name = self
            .name
            .ok_or_else(|| RegistryError::parse(line, "lock package without a name"))?;
        require_package_name(&name).map_err(|_| {
            RegistryError::parse(line, format!("invalid lock package name `{name}`"))
        })?;
        let version_raw = self
            .version_raw
            .ok_or_else(|| RegistryError::parse(line, "lock package without a version"))?;
        let version = Version::parse(&version_raw).map_err(|_| {
            RegistryError::parse(line, format!("invalid lock version `{version_raw}`"))
        })?;
        let checksum = self
            .checksum
            .ok_or_else(|| RegistryError::parse(line, "lock package without a checksum"))?;
        let mut prebuilt = Vec::new();
        for (target, (abi, pin_checksum, signature, compiler)) in self.pins {
            let pin_checksum = pin_checksum.ok_or_else(|| {
                RegistryError::parse(
                    line,
                    format!("prebuilt pin for {} without a checksum", target.name()),
                )
            })?;
            prebuilt.push(PrebuiltPin {
                target,
                abi: abi.unwrap_or(PRLIB_ABI),
                checksum: pin_checksum,
                signature,
                compiler: compiler.unwrap_or_default(),
            });
        }
        // Native pin first, then target-index order, matching
        // the shipped writer.
        prebuilt.sort_by_key(|pin| pin.target.index());
        Ok(LockPackage {
            name,
            version,
            version_raw,
            source: self.source.unwrap_or(LockSource::Registry),
            checksum,
            signature: self.signature,
            prebuilt,
            dependencies: self.dependencies,
            extra: self.extra,
        })
    }
}

impl Lockfile {
    /// Parse lock text. Caps and normalization match
    /// `reg_parse_lock`: at most 64 packages, bare HMAC hex
    /// signatures normalized, unknown keys ignored by the
    /// shipped compiler (retained here in `extra`).
    pub fn parse(text: &str) -> Result<Self> {
        if text.len() >= 262_144 {
            return Err(RegistryError::invalid("lockfile exceeds 256 KiB"));
        }
        let mut packages: Vec<LockPackage> = Vec::new();
        let mut current: Option<LockPackageBuilder> = None;
        let mut current_line = 0usize;
        let mut saw_version = false;
        for (index, raw_line) in text.lines().enumerate() {
            let line_no = index + 1;
            let line = strip_comment(raw_line).trim();
            if line.is_empty() {
                continue;
            }
            if line == "[[package]]" {
                if let Some(builder) = current.take() {
                    packages.push(builder.finish(current_line)?);
                }
                if packages.len() >= 64 {
                    return Err(RegistryError::parse(line_no, "more than 64 lock packages"));
                }
                current = Some(LockPackageBuilder::default());
                current_line = line_no;
                continue;
            }
            let (key, value) = split_key_value(line).ok_or_else(|| {
                RegistryError::parse(line_no, format!("expected `key = value`, got `{line}`"))
            })?;
            let Some(builder) = current.as_mut() else {
                if key == "version" {
                    let raw = value.trim();
                    if raw != "1" {
                        return Err(RegistryError::parse(
                            line_no,
                            format!("unsupported lockfile version `{raw}`"),
                        ));
                    }
                    saw_version = true;
                    continue;
                }
                return Err(RegistryError::parse(
                    line_no,
                    format!("lock key `{key}` outside a [[package]] entry"),
                ));
            };
            let string_value = parse_toml_string(value, line_no);
            match key {
                "name" => builder.name = Some(string_value?),
                "version" => builder.version_raw = Some(string_value?),
                "source" => {
                    let raw = string_value?;
                    builder.source = Some(match raw.strip_prefix("path:") {
                        Some(path) => LockSource::Path(path.to_string()),
                        None if raw == "registry" => LockSource::Registry,
                        None => {
                            return Err(RegistryError::parse(
                                line_no,
                                format!("unknown lock source `{raw}`"),
                            ))
                        }
                    });
                }
                "checksum" => {
                    builder.checksum = Some(
                        Checksum::parse(&string_value?)
                            .map_err(|_| RegistryError::parse(line_no, "invalid lock checksum"))?,
                    );
                }
                "signature" => {
                    builder.signature =
                        Some(Signature::parse(&string_value?).map_err(|_| {
                            RegistryError::parse(line_no, "invalid lock signature")
                        })?);
                }
                "dependencies" => {
                    let raw = value.trim();
                    let inner = raw
                        .strip_prefix('[')
                        .and_then(|r| r.strip_suffix(']'))
                        .ok_or_else(|| {
                            RegistryError::parse(line_no, "lock dependencies must be a list")
                        })?;
                    for part in split_top_level(inner, ',') {
                        let part = part.trim();
                        if !part.is_empty() {
                            builder.dependencies.push(parse_toml_string(part, line_no)?);
                        }
                    }
                }
                _ => {
                    if !parse_lock_pin_key(builder, key, value, line_no)? {
                        builder
                            .extra
                            .insert(key.to_string(), parse_toml_string(value, line_no)?);
                    }
                }
            }
        }
        if let Some(builder) = current.take() {
            packages.push(builder.finish(current_line)?);
        }
        if !packages.is_empty() && !saw_version {
            return Err(RegistryError::parse(1, "lockfile without `version = 1`"));
        }
        let mut seen: Vec<&str> = Vec::new();
        for package in &packages {
            if seen.contains(&package.name.as_str()) {
                return Err(RegistryError::invalid(format!(
                    "duplicate lock package `{}`",
                    package.name
                )));
            }
            seen.push(&package.name);
        }
        Ok(Lockfile { packages })
    }

    /// Render byte-compatibly with `reg_write_lock`: header,
    /// packages sorted by name, native prebuilt pin under the
    /// short `prebuilt_*` keys, other targets under
    /// `prebuilt_<target>_*`, dependencies last.
    pub fn render(&self) -> String {
        let mut sorted: Vec<&LockPackage> = self.packages.iter().collect();
        sorted.sort_by(|a, b| a.name.cmp(&b.name));
        let mut out =
            String::from("# pirbaba.lock - generated by pirbaba; do not edit\nversion = 1\n");
        for package in sorted {
            out.push_str("\n[[package]]\n");
            out.push_str(&format!("name = \"{}\"\n", package.name));
            out.push_str(&format!("version = \"{}\"\n", package.version_raw));
            match &package.source {
                LockSource::Registry => out.push_str("source = \"registry\"\n"),
                LockSource::Path(path) => {
                    out.push_str(&format!("source = \"path:{path}\"\n"));
                }
            }
            out.push_str(&format!("checksum = \"{}\"", package.checksum));
            if let Some(signature) = &package.signature {
                out.push_str(&format!("\nsignature = \"{signature}\""));
            }
            let mut pins: Vec<&PrebuiltPin> = package.prebuilt.iter().collect();
            pins.sort_by_key(|pin| pin.target.index());
            for pin in pins {
                let prefix = if pin.target == Target::X86_64LinuxElf {
                    "prebuilt".to_string()
                } else {
                    format!("prebuilt_{}", pin.target.name())
                };
                out.push_str(&format!(
                    "\n{prefix}_target = \"{}\"\n{prefix}_abi = \"{}\"\n{prefix}_checksum = \"{}\"",
                    pin.target.name(),
                    pin.abi,
                    pin.checksum
                ));
                if let Some(signature) = &pin.signature {
                    out.push_str(&format!("\n{prefix}_signature = \"{signature}\""));
                }
                out.push_str(&format!("\n{prefix}_compiler = \"{}\"", pin.compiler));
            }
            out.push_str("\ndependencies = [");
            for (i, dep) in package.dependencies.iter().enumerate() {
                if i > 0 {
                    out.push_str(", ");
                }
                out.push_str(&format!("\"{dep}\""));
            }
            out.push_str("]\n");
        }
        out
    }

    pub fn package(&self, name: &str) -> Option<&LockPackage> {
        self.packages.iter().find(|p| p.name == name)
    }
}

/// Handle one `prebuilt_*` / `prebuilt_<target>_*` lock key.
/// Returns false when the key is not a pin key.
fn parse_lock_pin_key(
    builder: &mut LockPackageBuilder,
    key: &str,
    value: &str,
    line: usize,
) -> Result<bool> {
    let Some(rest) = key.strip_prefix("prebuilt_") else {
        return Ok(false);
    };
    // Native short form first: prebuilt_target/_abi/_checksum/
    // _signature/_compiler.
    let (target, field) = match rest {
        "target" | "abi" | "checksum" | "signature" | "compiler" => (Target::X86_64LinuxElf, rest),
        _ => {
            let mut found = None;
            for target in Target::ALL {
                if target == Target::X86_64LinuxElf {
                    continue;
                }
                if let Some(field) = rest
                    .strip_prefix(target.name())
                    .and_then(|r| r.strip_prefix('_'))
                {
                    found = Some((target, field));
                    break;
                }
            }
            match found {
                Some(pair) => pair,
                None => return Ok(false),
            }
        }
    };
    let raw = parse_toml_string(value, line)?;
    let entry = builder.pins.entry(target).or_default();
    match field {
        "target" => {
            if raw != target.name() {
                return Err(RegistryError::parse(
                    line,
                    format!("lock pin target `{raw}` does not match its key"),
                ));
            }
        }
        "abi" => {
            entry.0 = Some(raw.parse::<u32>().map_err(|_| {
                RegistryError::parse(line, format!("invalid prebuilt abi `{raw}`"))
            })?);
        }
        "checksum" => {
            entry.1 =
                Some(Checksum::parse(&raw).map_err(|_| {
                    RegistryError::parse(line, "invalid prebuilt checksum in lock")
                })?);
        }
        "signature" => {
            entry.2 =
                Some(Signature::parse(&raw).map_err(|_| {
                    RegistryError::parse(line, "invalid prebuilt signature in lock")
                })?);
        }
        "compiler" => entry.3 = Some(raw),
        _ => return Ok(false),
    }
    Ok(true)
}

// ----------------------------------------------------------------
// Prebuilt targets (prl_target_* tables)
// ----------------------------------------------------------------

/// A `.prlib` target. Declaration order is the shipped target
/// index order (0..=4); only the native ELF target is linked,
/// the rest are copied for extract/inspect.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub enum Target {
    X86_64LinuxElf,
    Aarch64Linux,
    Wasm32,
    X86_64Windows,
    X86_64Macos,
}

impl Target {
    pub const ALL: [Target; 5] = [
        Target::X86_64LinuxElf,
        Target::Aarch64Linux,
        Target::Wasm32,
        Target::X86_64Windows,
        Target::X86_64Macos,
    ];

    pub fn name(&self) -> &'static str {
        match self {
            Target::X86_64LinuxElf => "x86_64-linux-elf",
            Target::Aarch64Linux => "aarch64-linux",
            Target::Wasm32 => "wasm32",
            Target::X86_64Windows => "x86_64-windows",
            Target::X86_64Macos => "x86_64-macos",
        }
    }

    pub fn obj_format(&self) -> &'static str {
        match self {
            Target::X86_64LinuxElf => "elf64-rel",
            Target::Aarch64Linux => "arm64-asm",
            Target::Wasm32 => "wasm-module",
            Target::X86_64Windows => "pe32plus-dll",
            Target::X86_64Macos => "macho-dylib",
        }
    }

    pub fn index(&self) -> usize {
        match self {
            Target::X86_64LinuxElf => 0,
            Target::Aarch64Linux => 1,
            Target::Wasm32 => 2,
            Target::X86_64Windows => 3,
            Target::X86_64Macos => 4,
        }
    }

    pub fn from_name(name: &str) -> Option<Target> {
        Target::ALL.into_iter().find(|t| t.name() == name)
    }

    /// Artifact path inside a package version directory.
    pub fn relpath(&self) -> String {
        format!("prebuilt/{}-abi{}.prlib", self.name(), PRLIB_ABI)
    }

    /// The native target is the only one whose OBJ is linked.
    pub fn is_native(&self) -> bool {
        *self == Target::X86_64LinuxElf
    }
}

impl fmt::Display for Target {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "{}", self.name())
    }
}

// ----------------------------------------------------------------
// Sparse index, search, package metadata, owners
// ----------------------------------------------------------------

/// One line of `GET /index/<name>` (and of the local
/// `.pirbaba-index/<name>` cache file):
/// `<version> <yanked 0|1> <sha256:hex|-> <signature|-> <description...>`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct IndexEntry {
    pub version: Version,
    pub version_raw: String,
    pub yanked: bool,
    pub checksum: Option<Checksum>,
    pub signature: Option<Signature>,
    pub description: String,
}

/// Parse an index body. At most 256 entries, as shipped.
pub fn parse_index(text: &str) -> Result<Vec<IndexEntry>> {
    let mut entries = Vec::new();
    for (index, raw_line) in text.lines().enumerate() {
        let line_no = index + 1;
        let line = raw_line.trim();
        if line.is_empty() {
            continue;
        }
        if entries.len() >= 256 {
            return Err(RegistryError::parse(
                line_no,
                "index has more than 256 entries",
            ));
        }
        let mut fields = line.splitn(5, ' ');
        let version_raw = fields.next().unwrap_or_default().to_string();
        let version = Version::parse(&version_raw).map_err(|_| {
            RegistryError::parse(line_no, format!("bad index version `{version_raw}`"))
        })?;
        let yanked = match fields.next() {
            Some("0") => false,
            Some("1") => true,
            other => {
                return Err(RegistryError::parse(
                    line_no,
                    format!("bad index yanked flag `{}`", other.unwrap_or("")),
                ))
            }
        };
        let checksum = match fields.next() {
            Some("-") | None => None,
            Some(raw) => Some(
                Checksum::parse(raw)
                    .map_err(|_| RegistryError::parse(line_no, "bad index checksum"))?,
            ),
        };
        let signature = match fields.next() {
            Some("-") | None => None,
            Some(raw) => Some(
                Signature::parse(raw)
                    .map_err(|_| RegistryError::parse(line_no, "bad index signature"))?,
            ),
        };
        entries.push(IndexEntry {
            version,
            version_raw,
            yanked,
            checksum,
            signature,
            description: fields.next().unwrap_or_default().trim().to_string(),
        });
    }
    Ok(entries)
}

/// Render index entries in ascending version order, as the
/// shipped index writer does. Descriptions are single-line by
/// construction; embedded newlines are replaced with spaces.
pub fn render_index(entries: &[IndexEntry]) -> String {
    let mut sorted: Vec<&IndexEntry> = entries.iter().collect();
    sorted.sort_by_key(|entry| entry.version);
    let mut out = String::new();
    for entry in sorted {
        let checksum = entry
            .checksum
            .map(|c| c.to_string())
            .unwrap_or_else(|| "-".to_string());
        let signature = entry
            .signature
            .map(|s| s.to_string())
            .unwrap_or_else(|| "-".to_string());
        let description = entry.description.replace(['\n', '\r'], " ");
        out.push_str(&format!(
            "{} {} {} {} {}\n",
            entry.version_raw,
            if entry.yanked { 1 } else { 0 },
            checksum,
            signature,
            description.trim_end()
        ));
    }
    out
}

/// One line of `GET /search/<query>`:
/// `<name> <version> <yanked 0|1> <description...>`.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SearchEntry {
    pub name: String,
    pub version: Version,
    pub version_raw: String,
    pub yanked: bool,
    pub description: String,
}

pub fn parse_search_results(text: &str) -> Result<Vec<SearchEntry>> {
    let mut entries = Vec::new();
    for (index, raw_line) in text.lines().enumerate() {
        let line_no = index + 1;
        let line = raw_line.trim();
        if line.is_empty() {
            continue;
        }
        let mut fields = line.splitn(4, ' ');
        let name = fields.next().unwrap_or_default().to_string();
        require_package_name(&name).map_err(|_| {
            RegistryError::parse(line_no, format!("bad search result name `{name}`"))
        })?;
        let version_raw = fields.next().unwrap_or_default().to_string();
        let version = Version::parse(&version_raw).map_err(|_| {
            RegistryError::parse(line_no, format!("bad search version `{version_raw}`"))
        })?;
        let yanked = match fields.next() {
            Some("0") => false,
            Some("1") => true,
            other => {
                return Err(RegistryError::parse(
                    line_no,
                    format!("bad search yanked flag `{}`", other.unwrap_or("")),
                ))
            }
        };
        entries.push(SearchEntry {
            name,
            version,
            version_raw,
            yanked,
            description: fields.next().unwrap_or_default().trim().to_string(),
        });
    }
    Ok(entries)
}

/// Prebuilt metadata for one target inside package meta.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PrebuiltMeta {
    pub target: Target,
    pub abi: u32,
    pub checksum: Checksum,
    pub signature: Option<Signature>,
    pub compiler: String,
}

/// Parsed `GET /packages/<name>/<ver>/meta` body: `key=value`
/// lines (`checksum`, `signature`, `yanked`, `owners`,
/// `description`, `license`, `prlib.<target>.*`).
#[derive(Debug, Clone, Default, PartialEq, Eq)]
pub struct PackageMeta {
    pub checksum: Option<Checksum>,
    pub signature: Option<Signature>,
    pub yanked: bool,
    /// Empty means unclaimed (legacy unauthenticated package).
    pub owners: Vec<String>,
    pub description: Option<String>,
    pub license: Option<String>,
    pub prebuilt: Vec<PrebuiltMeta>,
    pub extra: BTreeMap<String, String>,
}

impl PackageMeta {
    pub fn prebuilt_for(&self, target: Target) -> Option<&PrebuiltMeta> {
        self.prebuilt.iter().find(|m| m.target == target)
    }

    /// Parse meta text with the shipped group validation
    /// (`reg_prl_read_meta`): prlib fields without a checksum
    /// are malformed, as are bad checksum/signature forms and
    /// an abi other than the current one.
    pub fn parse(text: &str) -> Result<Self> {
        let mut meta = PackageMeta::default();
        // target -> (abi, checksum, signature, compiler, saw_any)
        type MetaGroup = (
            Option<u32>,
            Option<Checksum>,
            Option<Signature>,
            Option<String>,
            bool,
        );
        let mut groups: BTreeMap<Target, MetaGroup> = BTreeMap::new();
        for (index, raw_line) in text.lines().enumerate() {
            let line_no = index + 1;
            let line = raw_line.trim_end_matches('\r');
            if line.trim().is_empty() {
                continue;
            }
            let (key, value) = line.split_once('=').ok_or_else(|| {
                RegistryError::parse(line_no, format!("meta line without `=`: `{line}`"))
            })?;
            match key {
                "checksum" => {
                    meta.checksum = Some(if value == "-" {
                        return Err(RegistryError::parse(line_no, "meta checksum is `-`"));
                    } else {
                        Checksum::parse(value)
                            .map_err(|_| RegistryError::parse(line_no, "bad meta checksum"))?
                    });
                }
                "signature" => {
                    meta.signature = if value == "-" {
                        None
                    } else {
                        Some(
                            Signature::parse(value)
                                .map_err(|_| RegistryError::parse(line_no, "bad meta signature"))?,
                        )
                    };
                }
                "yanked" => {
                    meta.yanked = match value {
                        "0" => false,
                        "1" => true,
                        other => {
                            return Err(RegistryError::parse(
                                line_no,
                                format!("bad meta yanked value `{other}`"),
                            ))
                        }
                    };
                }
                "owners" => meta.owners = parse_owners(value)?,
                "description" => meta.description = Some(value.to_string()),
                "license" => meta.license = Some(value.to_string()),
                _ => {
                    if let Some(rest) = key.strip_prefix("prlib.") {
                        let (target_name, field) = rest.rsplit_once('.').ok_or_else(|| {
                            RegistryError::parse(line_no, format!("bad meta key `{key}`"))
                        })?;
                        let target = Target::from_name(target_name).ok_or_else(|| {
                            RegistryError::parse(
                                line_no,
                                format!("unknown prlib target `{target_name}`"),
                            )
                        })?;
                        let group = groups.entry(target).or_default();
                        group.4 = true;
                        match field {
                            "abi" => {
                                group.0 = Some(value.parse::<u32>().map_err(|_| {
                                    RegistryError::parse(line_no, "bad prlib abi in meta")
                                })?);
                            }
                            "checksum" => {
                                group.1 = Some(Checksum::parse(value).map_err(|_| {
                                    RegistryError::parse(line_no, "bad prlib checksum in meta")
                                })?);
                            }
                            "signature" => {
                                group.2 = if value == "-" {
                                    None
                                } else {
                                    Some(Signature::parse(value).map_err(|_| {
                                        RegistryError::parse(line_no, "bad prlib signature in meta")
                                    })?)
                                };
                            }
                            "compiler" => group.3 = Some(value.to_string()),
                            other => {
                                return Err(RegistryError::parse(
                                    line_no,
                                    format!("unknown prlib meta field `{other}`"),
                                ))
                            }
                        }
                    } else {
                        meta.extra.insert(key.to_string(), value.to_string());
                    }
                }
            }
        }
        for (target, (abi, checksum, signature, compiler, saw_any)) in groups {
            if !saw_any {
                continue;
            }
            let checksum = checksum.ok_or_else(|| {
                RegistryError::invalid(format!(
                    "prlib meta for {} without a checksum",
                    target.name()
                ))
            })?;
            let abi = abi.unwrap_or(PRLIB_ABI);
            if abi != PRLIB_ABI {
                return Err(RegistryError::invalid(format!(
                    "prlib meta for {} has abi {abi}, expected {PRLIB_ABI}",
                    target.name()
                )));
            }
            meta.prebuilt.push(PrebuiltMeta {
                target,
                abi,
                checksum,
                signature,
                compiler: compiler.unwrap_or_default(),
            });
        }
        meta.prebuilt.sort_by_key(|m| m.target.index());
        Ok(meta)
    }

    /// Render in shipped field order (`reg_meta_body` +
    /// `reg_prl_append_meta`).
    pub fn render(&self) -> String {
        let mut out = String::new();
        if let Some(checksum) = &self.checksum {
            out.push_str(&format!("checksum={checksum}\n"));
        }
        match &self.signature {
            Some(signature) => out.push_str(&format!("signature={signature}\n")),
            None => out.push_str("signature=-\n"),
        }
        out.push_str(&format!("yanked={}\n", if self.yanked { 1 } else { 0 }));
        if self.owners.is_empty() {
            out.push_str("owners=-\n");
        } else {
            out.push_str(&format!("owners={}\n", self.owners.join(",")));
        }
        if let Some(description) = &self.description {
            out.push_str(&format!(
                "description={}\n",
                description.replace(['\n', '\r'], " ")
            ));
        }
        if let Some(license) = &self.license {
            out.push_str(&format!("license={}\n", license.replace(['\n', '\r'], " ")));
        }
        out.push_str(&render_prebuilt_meta(&self.prebuilt));
        out
    }
}

/// Render only the `prlib.<target>.*` meta lines — also the
/// `PUT .../prebuilt-meta` body shape.
pub fn render_prebuilt_meta(prebuilt: &[PrebuiltMeta]) -> String {
    let mut sorted: Vec<&PrebuiltMeta> = prebuilt.iter().collect();
    sorted.sort_by_key(|m| m.target.index());
    let mut out = String::new();
    for meta in sorted {
        let target = meta.target.name();
        out.push_str(&format!("prlib.{target}.abi={}\n", meta.abi));
        out.push_str(&format!("prlib.{target}.checksum={}\n", meta.checksum));
        match &meta.signature {
            Some(signature) => {
                out.push_str(&format!("prlib.{target}.signature={signature}\n"));
            }
            None => out.push_str(&format!("prlib.{target}.signature=-\n")),
        }
        out.push_str(&format!("prlib.{target}.compiler={}\n", meta.compiler));
    }
    out
}

/// Parse an owners list: newline, comma or space separated
/// (`GET /owners/<name>` uses newlines, meta uses commas);
/// `-` or empty means unclaimed.
pub fn parse_owners(text: &str) -> Result<Vec<String>> {
    let mut owners = Vec::new();
    for token in text.split(|c: char| c == ',' || c.is_whitespace()) {
        let token = token.trim();
        if token.is_empty() || token == "-" {
            continue;
        }
        if !valid_user_name(token) {
            return Err(RegistryError::invalid(format!(
                "invalid owner username `{token}`"
            )));
        }
        if !owners.iter().any(|o: &String| o == token) {
            owners.push(token.to_string());
        }
    }
    Ok(owners)
}

/// Render owners for `PUT /owners/<name>` (one per line).
pub fn render_owners(owners: &[String]) -> String {
    let mut out = String::new();
    for owner in owners {
        out.push_str(owner);
        out.push('\n');
    }
    out
}

/// Client-side owner authorization, mirroring
/// `reg_check_owner`: unclaimed packages accept the first
/// publisher; claimed packages require the acting user to be
/// an owner. A registry server must enforce the same rule —
/// local checks are cooperative only.
pub fn authorize_owner(owners: &[String], user: Option<&str>) -> Result<()> {
    if owners.is_empty() {
        return Ok(());
    }
    match user {
        Some(user) if owners.iter().any(|o| o == user) => Ok(()),
        Some(user) => Err(RegistryError::invalid(format!(
            "user `{user}` is not an owner of this package"
        ))),
        None => Err(RegistryError::invalid(
            "this package has owners; a user identity is required",
        )),
    }
}

/// Apply an owners edit with the shipped rules: only an owner
/// may edit a claimed package, the first owner of an unclaimed
/// package must be yourself, and the last owner cannot be
/// removed.
pub fn update_owners(
    current: &[String],
    user: &str,
    add: Option<&str>,
    remove: Option<&str>,
) -> Result<Vec<String>> {
    if !valid_user_name(user) {
        return Err(RegistryError::invalid(format!("invalid username `{user}`")));
    }
    authorize_owner(current, Some(user))?;
    let mut next: Vec<String> = current.to_vec();
    if let Some(add) = add {
        if !valid_user_name(add) {
            return Err(RegistryError::invalid(format!("invalid username `{add}`")));
        }
        if current.is_empty() && add != user {
            return Err(RegistryError::invalid(
                "the first owner of an unclaimed package must be yourself",
            ));
        }
        if !next.iter().any(|o| o == add) {
            next.push(add.to_string());
        }
    }
    if let Some(remove) = remove {
        if !next.iter().any(|o| o == remove) {
            return Err(RegistryError::invalid(format!(
                "`{remove}` is not an owner"
            )));
        }
        if next.len() == 1 {
            return Err(RegistryError::invalid("the last owner cannot be removed"));
        }
        next.retain(|o| o != remove);
    }
    Ok(next)
}

// ----------------------------------------------------------------
// Resolution and source-tree checksum
// ----------------------------------------------------------------

/// Pick the highest version satisfying every requirement.
/// Yanked versions are excluded unless `allow_yanked` (an
/// existing lock entry still fetches a yanked version).
pub fn select_version<'a>(
    entries: &'a [IndexEntry],
    reqs: &[VersionReq],
    allow_yanked: bool,
) -> Option<&'a IndexEntry> {
    entries
        .iter()
        .filter(|entry| allow_yanked || !entry.yanked)
        .filter(|entry| reqs.iter().all(|req| req.satisfies(&entry.version)))
        .max_by(|a, b| a.version.cmp(&b.version))
}

/// Resolve a flat requirement list against per-package index
/// entries: one version per name, highest satisfying the
/// conjunction of its requirements. Transitive expansion is
/// the caller's loop (fetch each selected manifest, add its
/// dependencies, re-resolve) exactly as `reg_resolve` drives
/// it; caps match the shipped resolver (256 reqs, 64 names).
pub fn resolve_versions(
    requirements: &[(String, VersionReq)],
    index: &BTreeMap<String, Vec<IndexEntry>>,
) -> Result<BTreeMap<String, IndexEntry>> {
    if requirements.len() > 256 {
        return Err(RegistryError::invalid("more than 256 requirements"));
    }
    let mut by_name: BTreeMap<String, Vec<VersionReq>> = BTreeMap::new();
    for (name, req) in requirements {
        require_package_name(name)?;
        by_name.entry(name.clone()).or_default().push(*req);
    }
    if by_name.len() > 64 {
        return Err(RegistryError::invalid("more than 64 packages"));
    }
    let mut resolved = BTreeMap::new();
    for (name, reqs) in &by_name {
        let entries = index.get(name).ok_or_else(|| {
            RegistryError::invalid(format!("package `{name}` not found in registry"))
        })?;
        let chosen = select_version(entries, reqs, false).ok_or_else(|| {
            RegistryError::invalid(format!(
                "no version of `{name}` satisfies {}",
                reqs.iter()
                    .map(|r| r.to_string())
                    .collect::<Vec<_>>()
                    .join(", ")
            ))
        })?;
        resolved.insert(name.clone(), chosen.clone());
    }
    Ok(resolved)
}

/// Directory/file names skipped at any depth during publish
/// and checksum walks (`reg_skip_name`).
pub fn is_skipped_name(name: &str) -> bool {
    matches!(
        name,
        "." | ".."
            | "vendor"
            | "prebuilt"
            | ".git"
            | "dist"
            | "target"
            | "pirbaba.lock"
            | ".pirbaba-checksum"
            | ".pirbaba-signature"
            | ".pirbaba-yanked"
            | ".pirbaba-owners"
            | ".pirbaba-description"
            | ".pirbaba-license"
            | ".pirbaba-http-cache"
    )
}

/// Publish allowlist by basename (`reg_want_file`): `LICENSE`
/// or a non-empty stem with `.prr` / `.toml` / `.md` / `.txt`.
pub fn is_publishable_file(basename: &str) -> bool {
    if basename == "LICENSE" {
        return true;
    }
    for (suffix, min_len) in [(".prr", 4usize), (".toml", 5), (".md", 3), (".txt", 4)] {
        if basename.len() > min_len && basename.ends_with(suffix) {
            return true;
        }
    }
    false
}

/// Safe relative path for registry file transfer
/// (`reg_safe_rel`): no leading slash, no `..` component, no
/// empty component, restricted charset, at most 400 chars.
pub fn is_safe_rel_path(path: &str) -> bool {
    if path.is_empty() || path.len() > 400 || path.starts_with('/') {
        return false;
    }
    if !path
        .bytes()
        .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'.' | b'_' | b'/' | b'-'))
    {
        return false;
    }
    path.split('/')
        .all(|component| !component.is_empty() && component != "..")
}

/// Source-tree checksum (`reg_tree_checksum`): SHA-256 over
/// the sorted relative paths of publishable files, each
/// contributing `<rel>\n<bytes>\n`. `prebuilt/` and the other
/// skipped names never contribute, so artifacts cannot change
/// the source checksum they are bound to. Input is the walked
/// tree as `(relpath, bytes)` pairs; caps match the shipped
/// walk (depth 8, 1024 files, under 4 MiB each, rel < 240).
pub fn tree_checksum(files: &[(String, Vec<u8>)]) -> Result<Checksum> {
    let mut included: Vec<(&String, &Vec<u8>)> = Vec::new();
    for (rel, bytes) in files {
        if !is_safe_rel_path(rel) || rel.len() >= 240 {
            return Err(RegistryError::invalid(format!(
                "unsafe package path `{rel}`"
            )));
        }
        let components: Vec<&str> = rel.split('/').collect();
        if components.len() > 9 {
            return Err(RegistryError::invalid(format!(
                "package path `{rel}` exceeds depth 8"
            )));
        }
        if components.iter().any(|c| is_skipped_name(c)) {
            continue;
        }
        let basename = components[components.len() - 1];
        if !is_publishable_file(basename) {
            continue;
        }
        if bytes.len() >= 4 * 1024 * 1024 {
            return Err(RegistryError::invalid(format!(
                "package file `{rel}` is 4 MiB or larger"
            )));
        }
        included.push((rel, bytes));
    }
    if included.is_empty() {
        return Err(RegistryError::invalid("package has no publishable files"));
    }
    if included.len() > 1024 {
        return Err(RegistryError::invalid("package has more than 1024 files"));
    }
    included.sort_by(|a, b| a.0.cmp(b.0));
    for pair in included.windows(2) {
        if pair[0].0 == pair[1].0 {
            return Err(RegistryError::invalid(format!(
                "duplicate package path `{}`",
                pair[0].0
            )));
        }
    }
    let mut material = Vec::new();
    for (rel, bytes) in included {
        material.extend_from_slice(rel.as_bytes());
        material.push(b'\n');
        material.extend_from_slice(bytes);
        material.push(b'\n');
    }
    Ok(Checksum::of(&material))
}

// ----------------------------------------------------------------
// Registry locations, auth, HTTP model
// ----------------------------------------------------------------

/// Where a registry lives. Plain HTTP is restricted to
/// localhost / dotted IPv4 (the shipped client does no DNS);
/// HTTPS takes a hostname and must verify certificate and
/// hostname in the caller's TLS stack — there is no insecure
/// mode to model.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum RegistryLocation {
    Local {
        path: String,
    },
    Http {
        host: String,
        port: u16,
        prefix: String,
    },
    Https {
        host: String,
        port: u16,
        prefix: String,
    },
}

fn parse_host_port(rest: &str, default_port: u16) -> Result<(String, u16, String)> {
    if rest.contains('@') {
        return Err(RegistryError::invalid(
            "registry URL must not contain userinfo",
        ));
    }
    if rest.contains('?') || rest.contains('#') {
        return Err(RegistryError::invalid(
            "registry URL must not contain a query or fragment",
        ));
    }
    let (authority, prefix) = match rest.split_once('/') {
        Some((authority, tail)) => (authority, format!("/{tail}")),
        None => (rest, String::new()),
    };
    let (host, port) = match authority.rsplit_once(':') {
        Some((host, port_text)) => {
            let port: u32 = port_text
                .parse()
                .map_err(|_| RegistryError::invalid(format!("bad registry port `{port_text}`")))?;
            if port == 0 || port > 65535 {
                return Err(RegistryError::invalid(format!(
                    "registry port {port} out of range"
                )));
            }
            (host.to_string(), port as u16)
        }
        None => (authority.to_string(), default_port),
    };
    if host.is_empty() {
        return Err(RegistryError::invalid("registry URL has no host"));
    }
    let prefix = prefix.trim_end_matches('/').to_string();
    if !prefix
        .bytes()
        .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'.' | b'-' | b'_' | b'~' | b'/'))
    {
        return Err(RegistryError::invalid(format!(
            "bad registry URL prefix `{prefix}`"
        )));
    }
    Ok((host, port, prefix))
}

fn is_dotted_ipv4(host: &str) -> bool {
    let parts: Vec<&str> = host.split('.').collect();
    parts.len() == 4
        && parts.iter().all(|part| {
            !part.is_empty()
                && part.len() <= 3
                && part.bytes().all(|b| b.is_ascii_digit())
                && part.parse::<u32>().is_ok_and(|v| v <= 255)
        })
}

impl RegistryLocation {
    /// Parse a `--registry` value / manifest `[registry] path`
    /// / `PIRBABA_REGISTRY` value.
    pub fn parse(text: &str) -> Result<Self> {
        let text = text.trim();
        if text.is_empty() {
            return Err(RegistryError::invalid("empty registry location"));
        }
        if let Some(rest) = text.strip_prefix("https://") {
            let (host, port, prefix) = parse_host_port(rest, 443)?;
            if !host
                .bytes()
                .all(|b| b.is_ascii_alphanumeric() || b == b'.' || b == b'-')
            {
                return Err(RegistryError::invalid(format!(
                    "bad registry hostname `{host}`"
                )));
            }
            return Ok(RegistryLocation::Https { host, port, prefix });
        }
        if let Some(rest) = text.strip_prefix("http://") {
            let (host, port, prefix) = parse_host_port(rest, 80)?;
            if host != "localhost" && !is_dotted_ipv4(&host) {
                return Err(RegistryError::invalid(
                    "plain-HTTP registries must be localhost or a dotted IPv4 address; use https for hostnames",
                ));
            }
            return Ok(RegistryLocation::Http { host, port, prefix });
        }
        if text.contains("://") {
            return Err(RegistryError::invalid(format!(
                "unsupported registry scheme in `{text}`"
            )));
        }
        let path = text.trim_end_matches('/');
        if path.is_empty() {
            return Err(RegistryError::invalid("empty registry path"));
        }
        Ok(RegistryLocation::Local {
            path: path.to_string(),
        })
    }

    pub fn is_remote(&self) -> bool {
        !matches!(self, RegistryLocation::Local { .. })
    }

    pub fn is_https(&self) -> bool {
        matches!(self, RegistryLocation::Https { .. })
    }

    /// Base URL for remote locations (`https://host[:port]`
    /// plus prefix), or the local path.
    pub fn base(&self) -> String {
        match self {
            RegistryLocation::Local { path } => path.clone(),
            RegistryLocation::Http { host, port, prefix } => {
                if *port == 80 {
                    format!("http://{host}{prefix}")
                } else {
                    format!("http://{host}:{port}{prefix}")
                }
            }
            RegistryLocation::Https { host, port, prefix } => {
                if *port == 443 {
                    format!("https://{host}{prefix}")
                } else {
                    format!("https://{host}:{port}{prefix}")
                }
            }
        }
    }

    fn remote_parts(&self) -> Result<(&str, u16, &str, bool)> {
        match self {
            RegistryLocation::Local { path } => Err(RegistryError::WrongLocation(format!(
                "`{path}` is a local registry; this operation needs http(s)"
            ))),
            RegistryLocation::Http { host, port, prefix } => Ok((host, *port, prefix, false)),
            RegistryLocation::Https { host, port, prefix } => Ok((host, *port, prefix, true)),
        }
    }

    fn local_path(&self) -> Result<&str> {
        match self {
            RegistryLocation::Local { path } => Ok(path),
            remote => Err(RegistryError::WrongLocation(format!(
                "`{}` is a remote registry; this operation needs a local path",
                remote.base()
            ))),
        }
    }
}

/// Registry location precedence: `--registry` flag, then
/// manifest `[registry] path`, then `PIRBABA_REGISTRY`, then
/// the default `.pirbaba-registry` directory. Values are
/// passed in; this core reads no environment.
pub fn resolve_registry_location(
    flag: Option<&str>,
    manifest: Option<&str>,
    env: Option<&str>,
) -> Result<RegistryLocation> {
    let chosen = flag
        .filter(|v| !v.trim().is_empty())
        .or_else(|| manifest.filter(|v| !v.trim().is_empty()))
        .or_else(|| env.filter(|v| !v.trim().is_empty()))
        .unwrap_or(DEFAULT_REGISTRY_PATH);
    RegistryLocation::parse(chosen)
}

/// Bearer token + username for registry writes. The token is
/// validated against the shipped charset, never rendered into
/// a URL, and redacted from `Debug`.
#[derive(Clone, PartialEq, Eq)]
pub struct RegistryAuth {
    token: Option<String>,
    user: Option<String>,
}

impl RegistryAuth {
    pub fn new(token: Option<String>, user: Option<String>) -> Result<Self> {
        if let Some(token) = &token {
            let ok = !token.is_empty()
                && token.len() <= 512
                && token.bytes().all(|b| {
                    b.is_ascii_alphanumeric()
                        || matches!(b, b'.' | b'_' | b'~' | b'+' | b'/' | b'=')
                });
            if !ok {
                return Err(RegistryError::invalid(
                    "registry token has characters outside [A-Za-z0-9._~+/=] or bad length",
                ));
            }
        }
        if let Some(user) = &user {
            if !valid_user_name(user) {
                return Err(RegistryError::invalid(format!(
                    "invalid registry username `{user}`"
                )));
            }
        }
        Ok(RegistryAuth { token, user })
    }

    pub fn user(&self) -> Option<&str> {
        self.user.as_deref()
    }

    pub fn has_token(&self) -> bool {
        self.token.is_some()
    }

    /// True when a token would cross the wire in cleartext;
    /// the CLI must warn, as the shipped compiler does.
    pub fn token_over_plaintext(&self, location: &RegistryLocation) -> bool {
        self.token.is_some() && matches!(location, RegistryLocation::Http { .. })
    }
}

impl fmt::Debug for RegistryAuth {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("RegistryAuth")
            .field("token", &self.token.as_ref().map(|_| "<redacted>"))
            .field("user", &self.user)
            .finish()
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum HttpMethod {
    Get,
    Put,
}

impl HttpMethod {
    pub fn as_str(&self) -> &'static str {
        match self {
            HttpMethod::Get => "GET",
            HttpMethod::Put => "PUT",
        }
    }
}

/// One modelled registry HTTP request. `headers` excludes
/// `Host` and `Content-Length`, which [`HttpRequest::render_wire`]
/// derives. `Debug` redacts the Authorization value.
#[derive(Clone, PartialEq, Eq)]
pub struct HttpRequest {
    pub method: HttpMethod,
    /// Full URL (for display and for a real HTTP client).
    pub url: String,
    /// Origin-form path including the registry prefix.
    pub path: String,
    pub host_header: String,
    pub headers: Vec<(String, String)>,
    pub body: Vec<u8>,
}

impl HttpRequest {
    /// Serialize exactly as the shipped client writes it:
    /// request line, `Host`, auth headers, `Content-Length`,
    /// `Connection: close`, blank line, body. (The shipped
    /// plain-HTTP client sends the literal `Host: registry`;
    /// HTTPS sends the real host. Both are preserved so a
    /// registry server sees identical bytes from either
    /// compiler.)
    pub fn render_wire(&self) -> Vec<u8> {
        let mut out = format!(
            "{} {} HTTP/1.1\r\nHost: {}\r\n",
            self.method.as_str(),
            self.path,
            self.host_header
        )
        .into_bytes();
        for (name, value) in &self.headers {
            out.extend_from_slice(format!("{name}: {value}\r\n").as_bytes());
        }
        out.extend_from_slice(
            format!(
                "Content-Length: {}\r\nConnection: close\r\n\r\n",
                self.body.len()
            )
            .as_bytes(),
        );
        out.extend_from_slice(&self.body);
        out
    }
}

impl fmt::Debug for HttpRequest {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        let headers: Vec<(&str, &str)> = self
            .headers
            .iter()
            .map(|(name, value)| {
                if name.eq_ignore_ascii_case("authorization") {
                    (name.as_str(), "Bearer <redacted>")
                } else {
                    (name.as_str(), value.as_str())
                }
            })
            .collect();
        f.debug_struct("HttpRequest")
            .field("method", &self.method)
            .field("url", &self.url)
            .field("path", &self.path)
            .field("host_header", &self.host_header)
            .field("headers", &headers)
            .field("body_len", &self.body.len())
            .finish()
    }
}

/// A modelled HTTP response: status plus body bytes.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct HttpResponse {
    pub status: u16,
    pub body: Vec<u8>,
}

impl HttpResponse {
    pub fn body_text(&self) -> Result<String> {
        String::from_utf8(self.body.clone())
            .map_err(|_| RegistryError::Transport("registry response is not UTF-8".to_string()))
    }
}

/// Parse a raw HTTP/1.1 response as the shipped client does
/// (`reg_parse_response`): status from the status line,
/// `Content-Length` honoured (short body is an error, extra
/// bytes truncated), chunked encoding rejected because
/// registry servers must send a length.
pub fn parse_http_response(raw: &[u8]) -> Result<HttpResponse> {
    if raw.len() < 12 || !raw.starts_with(b"HTTP/") {
        return Err(RegistryError::Transport(
            "response does not start with HTTP/".to_string(),
        ));
    }
    let status_text = std::str::from_utf8(&raw[9..12])
        .map_err(|_| RegistryError::Transport("bad HTTP status".to_string()))?;
    let status: u16 = status_text
        .parse()
        .map_err(|_| RegistryError::Transport("bad HTTP status".to_string()))?;
    if !(100..=599).contains(&status) {
        return Err(RegistryError::Transport(format!(
            "HTTP status {status} out of range"
        )));
    }
    let header_end = raw
        .windows(4)
        .position(|w| w == b"\r\n\r\n")
        .ok_or_else(|| RegistryError::Transport("response has no header terminator".to_string()))?;
    let headers = String::from_utf8_lossy(&raw[..header_end]).to_ascii_lowercase();
    if headers.contains("transfer-encoding:") && headers.contains("chunked") {
        return Err(RegistryError::Transport(
            "chunked registry responses are not supported; server must send Content-Length"
                .to_string(),
        ));
    }
    let body_start = header_end + 4;
    let body = match headers.find("content-length:") {
        Some(pos) => {
            let rest = &headers[pos + "content-length:".len()..];
            let digits: String = rest
                .trim_start()
                .chars()
                .take_while(|c| c.is_ascii_digit())
                .collect();
            let declared: usize = digits.parse().map_err(|_| {
                RegistryError::Transport("bad Content-Length in response".to_string())
            })?;
            if raw.len() - body_start < declared {
                return Err(RegistryError::Transport(
                    "response body shorter than Content-Length".to_string(),
                ));
            }
            raw[body_start..body_start + declared].to_vec()
        }
        None => raw[body_start..].to_vec(),
    };
    Ok(HttpResponse { status, body })
}

/// Caller-implemented transport: sockets + TLS for remote
/// registries, an in-memory fake in tests. Implementations
/// must verify TLS certificates and hostnames for HTTPS and
/// must not follow redirects (the shipped client does not).
pub trait Transport {
    fn execute(&mut self, request: &HttpRequest) -> Result<HttpResponse>;
}

fn build_request(
    location: &RegistryLocation,
    auth: Option<&RegistryAuth>,
    method: HttpMethod,
    suffix: &str,
    body: Vec<u8>,
) -> Result<HttpRequest> {
    let (host, port, prefix, https) = location.remote_parts()?;
    let path = format!("{prefix}{suffix}");
    let url = format!("{}{suffix}", location.base());
    let host_header = if https {
        if port == 443 {
            host.to_string()
        } else {
            format!("{host}:{port}")
        }
    } else {
        // Shipped plain-HTTP client quirk, preserved on purpose.
        "registry".to_string()
    };
    let mut headers = Vec::new();
    if let Some(auth) = auth {
        if let Some(token) = &auth.token {
            headers.push(("Authorization".to_string(), format!("Bearer {token}")));
        }
        if let Some(user) = &auth.user {
            headers.push(("X-Pirbaba-User".to_string(), user.clone()));
        }
    }
    Ok(HttpRequest {
        method,
        url,
        path,
        host_header,
        headers,
        body,
    })
}

fn expect_status(response: &HttpResponse, want: &[u16], what: &str) -> Result<()> {
    if want.contains(&response.status) {
        return Ok(());
    }
    let detail = match response.status {
        401 | 403 => " (authentication/ownership refused)",
        404 => " (not found)",
        409 => " (already exists / immutable)",
        _ => "",
    };
    Err(RegistryError::Transport(format!(
        "{what} failed with HTTP {}{detail}",
        response.status
    )))
}

/// `GET /index/<name>` request.
pub fn plan_index_request(
    location: &RegistryLocation,
    auth: Option<&RegistryAuth>,
    name: &str,
) -> Result<HttpRequest> {
    require_package_name(name)?;
    build_request(
        location,
        auth,
        HttpMethod::Get,
        &format!("/index/{name}"),
        Vec::new(),
    )
}

/// Fetch and parse an index through a caller transport.
/// `Ok(None)` is a 404: the package does not exist there.
pub fn fetch_index(
    transport: &mut dyn Transport,
    location: &RegistryLocation,
    auth: Option<&RegistryAuth>,
    name: &str,
) -> Result<Option<Vec<IndexEntry>>> {
    let request = plan_index_request(location, auth, name)?;
    let response = transport.execute(&request)?;
    if response.status == 404 {
        return Ok(None);
    }
    expect_status(&response, &[200], "index fetch")?;
    Ok(Some(parse_index(&response.body_text()?)?))
}

/// `GET /search/<query>` request. The query charset matches
/// the shipped client (package-name characters).
pub fn plan_search_request(
    location: &RegistryLocation,
    auth: Option<&RegistryAuth>,
    query: &str,
) -> Result<HttpRequest> {
    if query.is_empty()
        || !query
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || b == b'-' || b == b'_')
    {
        return Err(RegistryError::invalid(format!(
            "invalid search query `{query}`"
        )));
    }
    build_request(
        location,
        auth,
        HttpMethod::Get,
        &format!("/search/{query}"),
        Vec::new(),
    )
}

/// `GET /packages/<name>/<version>/meta` request.
pub fn plan_meta_request(
    location: &RegistryLocation,
    auth: Option<&RegistryAuth>,
    name: &str,
    version: &str,
) -> Result<HttpRequest> {
    require_package_name(name)?;
    Version::parse(version)?;
    build_request(
        location,
        auth,
        HttpMethod::Get,
        &format!("/packages/{name}/{version}/meta"),
        Vec::new(),
    )
}

/// Fetch and parse package meta; `Ok(None)` is a 404.
pub fn fetch_meta(
    transport: &mut dyn Transport,
    location: &RegistryLocation,
    auth: Option<&RegistryAuth>,
    name: &str,
    version: &str,
) -> Result<Option<PackageMeta>> {
    let request = plan_meta_request(location, auth, name, version)?;
    let response = transport.execute(&request)?;
    if response.status == 404 {
        return Ok(None);
    }
    expect_status(&response, &[200], "meta fetch")?;
    Ok(Some(PackageMeta::parse(&response.body_text()?)?))
}

/// `GET /packages/<name>/<version>/files` request.
pub fn plan_files_request(
    location: &RegistryLocation,
    auth: Option<&RegistryAuth>,
    name: &str,
    version: &str,
) -> Result<HttpRequest> {
    require_package_name(name)?;
    Version::parse(version)?;
    build_request(
        location,
        auth,
        HttpMethod::Get,
        &format!("/packages/{name}/{version}/files"),
        Vec::new(),
    )
}

/// Parse a files list, rejecting any unsafe relative path so a
/// hostile registry cannot write outside the vendor directory.
pub fn parse_files_list(text: &str) -> Result<Vec<String>> {
    let mut files = Vec::new();
    for (index, raw_line) in text.lines().enumerate() {
        let rel = raw_line.trim();
        if rel.is_empty() {
            continue;
        }
        if !is_safe_rel_path(rel) {
            return Err(RegistryError::parse(
                index + 1,
                format!("unsafe path `{rel}` in registry files list"),
            ));
        }
        files.push(rel.to_string());
    }
    Ok(files)
}

/// `GET /packages/<name>/<version>/files/<rel>` request.
pub fn plan_file_request(
    location: &RegistryLocation,
    auth: Option<&RegistryAuth>,
    name: &str,
    version: &str,
    rel: &str,
) -> Result<HttpRequest> {
    require_package_name(name)?;
    Version::parse(version)?;
    if !is_safe_rel_path(rel) {
        return Err(RegistryError::invalid(format!(
            "unsafe package path `{rel}`"
        )));
    }
    build_request(
        location,
        auth,
        HttpMethod::Get,
        &format!("/packages/{name}/{version}/files/{rel}"),
        Vec::new(),
    )
}

/// A complete remote publish: requests in execution order.
/// The version is invisible until the final `complete` PUT,
/// so an interrupted publish never exposes a partial package.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PublishPlan {
    pub name: String,
    pub version: String,
    pub checksum: Checksum,
    pub requests: Vec<HttpRequest>,
}

/// Build the remote publish sequence: `PUT meta` (claims the
/// version; 409 if taken), one `PUT files/<rel>` per source
/// file and prebuilt artifact, then `PUT complete`. Source
/// files must be exactly the publishable tree whose checksum
/// the meta carries, and must include `src/lib.prr`.
pub fn plan_publish_remote(
    location: &RegistryLocation,
    auth: Option<&RegistryAuth>,
    manifest: &Manifest,
    meta: &PackageMeta,
    source_files: &[(String, Vec<u8>)],
    artifacts: &[(Target, Vec<u8>)],
) -> Result<PublishPlan> {
    let (name, version) = manifest.validate_for_publish()?;
    let checksum = tree_checksum(source_files)?;
    if !source_files.iter().any(|(rel, _)| rel == "src/lib.prr") {
        return Err(RegistryError::invalid(
            "package has no src/lib.prr library entry",
        ));
    }
    match &meta.checksum {
        Some(declared) if *declared == checksum => {}
        _ => {
            return Err(RegistryError::integrity(
                "meta checksum does not match the source tree checksum",
            ))
        }
    }
    authorize_owner(&meta.owners, auth.and_then(|a| a.user()))?;
    for (target, bytes) in artifacts {
        let declared = meta.prebuilt_for(*target).ok_or_else(|| {
            RegistryError::invalid(format!(
                "artifact for {} has no prlib meta entry",
                target.name()
            ))
        })?;
        if declared.checksum != Checksum::of(bytes) {
            return Err(RegistryError::integrity(format!(
                "prlib meta checksum for {} does not match the artifact bytes",
                target.name()
            )));
        }
    }
    let mut requests = vec![build_request(
        location,
        auth,
        HttpMethod::Put,
        &format!("/packages/{name}/{version}/meta"),
        meta.render().into_bytes(),
    )?];
    let mut sorted: Vec<&(String, Vec<u8>)> = source_files.iter().collect();
    sorted.sort_by(|a, b| a.0.cmp(&b.0));
    for (rel, bytes) in sorted {
        let basename = rel.rsplit('/').next().unwrap_or(rel);
        if rel.split('/').any(is_skipped_name) || !is_publishable_file(basename) {
            continue;
        }
        requests.push(build_request(
            location,
            auth,
            HttpMethod::Put,
            &format!("/packages/{name}/{version}/files/{rel}"),
            bytes.clone(),
        )?);
    }
    let mut sorted_artifacts: Vec<&(Target, Vec<u8>)> = artifacts.iter().collect();
    sorted_artifacts.sort_by_key(|(target, _)| target.index());
    for (target, bytes) in sorted_artifacts {
        requests.push(build_request(
            location,
            auth,
            HttpMethod::Put,
            &format!("/packages/{name}/{version}/files/{}", target.relpath()),
            bytes.clone(),
        )?);
    }
    requests.push(build_request(
        location,
        auth,
        HttpMethod::Put,
        &format!("/packages/{name}/{version}/complete"),
        b"1\n".to_vec(),
    )?);
    Ok(PublishPlan {
        name: name.to_string(),
        version: version.to_string(),
        checksum,
        requests,
    })
}

/// Build an add-prebuilt / sign-later sequence against an
/// existing version: `PUT prebuilt-meta` (combined meta for
/// every target), artifact file PUTs for newly added targets,
/// `PUT prebuilt-complete`. Immutability rules match the
/// shipped compiler: an existing signed artifact cannot
/// change checksum or signature; an unsigned one may gain a
/// signature; absent targets may be added.
pub fn plan_add_prebuilt_remote(
    location: &RegistryLocation,
    auth: Option<&RegistryAuth>,
    name: &str,
    version: &str,
    current: &PackageMeta,
    additions: &[PrebuiltMeta],
    artifacts: &[(Target, Vec<u8>)],
) -> Result<Vec<HttpRequest>> {
    require_package_name(name)?;
    Version::parse(version)?;
    authorize_owner(&current.owners, auth.and_then(|a| a.user()))?;
    let mut combined: Vec<PrebuiltMeta> = current.prebuilt.clone();
    for addition in additions {
        match combined.iter_mut().find(|m| m.target == addition.target) {
            Some(existing) => {
                if existing.checksum != addition.checksum {
                    return Err(RegistryError::invalid(format!(
                        "prebuilt artifact for {} is immutable (checksum change refused)",
                        addition.target.name()
                    )));
                }
                match (&existing.signature, &addition.signature) {
                    (Some(old), Some(new)) if old != new => {
                        return Err(RegistryError::invalid(format!(
                            "prebuilt signature for {} is immutable",
                            addition.target.name()
                        )));
                    }
                    (None, Some(_)) => existing.signature = addition.signature,
                    _ => {}
                }
            }
            None => combined.push(addition.clone()),
        }
    }
    for (target, bytes) in artifacts {
        let declared = combined
            .iter()
            .find(|m| m.target == *target)
            .ok_or_else(|| {
                RegistryError::invalid(format!(
                    "artifact for {} has no prlib meta entry",
                    target.name()
                ))
            })?;
        if declared.checksum != Checksum::of(bytes) {
            return Err(RegistryError::integrity(format!(
                "prlib meta checksum for {} does not match the artifact bytes",
                target.name()
            )));
        }
    }
    let mut requests = vec![build_request(
        location,
        auth,
        HttpMethod::Put,
        &format!("/packages/{name}/{version}/prebuilt-meta"),
        render_prebuilt_meta(&combined).into_bytes(),
    )?];
    let mut sorted_artifacts: Vec<&(Target, Vec<u8>)> = artifacts.iter().collect();
    sorted_artifacts.sort_by_key(|(target, _)| target.index());
    for (target, bytes) in sorted_artifacts {
        requests.push(build_request(
            location,
            auth,
            HttpMethod::Put,
            &format!("/packages/{name}/{version}/files/{}", target.relpath()),
            bytes.clone(),
        )?);
    }
    requests.push(build_request(
        location,
        auth,
        HttpMethod::Put,
        &format!("/packages/{name}/{version}/prebuilt-complete"),
        b"1\n".to_vec(),
    )?);
    Ok(requests)
}

/// `PUT /packages/<name>/<version>/yank` with body `1\n`/`0\n`.
pub fn plan_yank_remote(
    location: &RegistryLocation,
    auth: Option<&RegistryAuth>,
    owners: &[String],
    name: &str,
    version: &str,
    yanked: bool,
) -> Result<HttpRequest> {
    require_package_name(name)?;
    Version::parse(version)?;
    authorize_owner(owners, auth.and_then(|a| a.user()))?;
    build_request(
        location,
        auth,
        HttpMethod::Put,
        &format!("/packages/{name}/{version}/yank"),
        if yanked {
            b"1\n".to_vec()
        } else {
            b"0\n".to_vec()
        },
    )
}

/// `GET /owners/<name>` request.
pub fn plan_owners_get(
    location: &RegistryLocation,
    auth: Option<&RegistryAuth>,
    name: &str,
) -> Result<HttpRequest> {
    require_package_name(name)?;
    build_request(
        location,
        auth,
        HttpMethod::Get,
        &format!("/owners/{name}"),
        Vec::new(),
    )
}

/// `PUT /owners/<name>` request for an already-validated new
/// owner list (see [`update_owners`]).
pub fn plan_owners_put(
    location: &RegistryLocation,
    auth: Option<&RegistryAuth>,
    name: &str,
    owners: &[String],
) -> Result<HttpRequest> {
    require_package_name(name)?;
    for owner in owners {
        if !valid_user_name(owner) {
            return Err(RegistryError::invalid(format!(
                "invalid owner username `{owner}`"
            )));
        }
    }
    build_request(
        location,
        auth,
        HttpMethod::Put,
        &format!("/owners/{name}"),
        render_owners(owners).into_bytes(),
    )
}

/// One planned local-registry filesystem write. The caller
/// executes these (creating parent directories); a
/// `must_not_exist` write failing means the version is taken.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum LocalAction {
    WriteFile {
        path: String,
        contents: Vec<u8>,
        must_not_exist: bool,
    },
}

/// Plan a local publish into
/// `<registry>/<name>/<version>/` plus the authoritative
/// `<registry>/<name>/.pirbaba-owners`, with the shipped
/// sidecar files (`.pirbaba-checksum`, `-signature`,
/// `-yanked`, `-description`, `-license`, `-owners`) and
/// prebuilt artifacts with `.signature` sidecars.
pub fn plan_publish_local(
    location: &RegistryLocation,
    manifest: &Manifest,
    meta: &PackageMeta,
    source_files: &[(String, Vec<u8>)],
    artifacts: &[(Target, Vec<u8>)],
) -> Result<Vec<LocalAction>> {
    let root = location.local_path()?;
    let (name, version) = manifest.validate_for_publish()?;
    let checksum = tree_checksum(source_files)?;
    if !source_files.iter().any(|(rel, _)| rel == "src/lib.prr") {
        return Err(RegistryError::invalid(
            "package has no src/lib.prr library entry",
        ));
    }
    match &meta.checksum {
        Some(declared) if *declared == checksum => {}
        _ => {
            return Err(RegistryError::integrity(
                "meta checksum does not match the source tree checksum",
            ))
        }
    }
    let version_dir = format!("{root}/{name}/{version}");
    let mut actions = Vec::new();
    let mut sorted: Vec<&(String, Vec<u8>)> = source_files.iter().collect();
    sorted.sort_by(|a, b| a.0.cmp(&b.0));
    for (rel, bytes) in sorted {
        let basename = rel.rsplit('/').next().unwrap_or(rel);
        if rel.split('/').any(is_skipped_name) || !is_publishable_file(basename) {
            continue;
        }
        actions.push(LocalAction::WriteFile {
            path: format!("{version_dir}/{rel}"),
            contents: bytes.clone(),
            must_not_exist: true,
        });
    }
    let mut sidecar = |file: &str, contents: Vec<u8>| {
        actions.push(LocalAction::WriteFile {
            path: format!("{version_dir}/{file}"),
            contents,
            must_not_exist: false,
        });
    };
    sidecar(".pirbaba-checksum", checksum.to_string().into_bytes());
    if let Some(signature) = &meta.signature {
        sidecar(".pirbaba-signature", format!("{signature}\n").into_bytes());
    }
    sidecar(
        ".pirbaba-yanked",
        if meta.yanked {
            b"1\n".to_vec()
        } else {
            b"0\n".to_vec()
        },
    );
    if let Some(description) = &meta.description {
        sidecar(".pirbaba-description", description.clone().into_bytes());
    }
    if let Some(license) = &meta.license {
        sidecar(".pirbaba-license", license.clone().into_bytes());
    }
    if !meta.owners.is_empty() {
        sidecar(".pirbaba-owners", render_owners(&meta.owners).into_bytes());
        actions.push(LocalAction::WriteFile {
            path: format!("{root}/{name}/.pirbaba-owners"),
            contents: render_owners(&meta.owners).into_bytes(),
            must_not_exist: false,
        });
    }
    let mut sorted_artifacts: Vec<&(Target, Vec<u8>)> = artifacts.iter().collect();
    sorted_artifacts.sort_by_key(|(target, _)| target.index());
    for (target, bytes) in sorted_artifacts {
        let declared = meta.prebuilt_for(*target).ok_or_else(|| {
            RegistryError::invalid(format!(
                "artifact for {} has no prlib meta entry",
                target.name()
            ))
        })?;
        if declared.checksum != Checksum::of(bytes) {
            return Err(RegistryError::integrity(format!(
                "prlib meta checksum for {} does not match the artifact bytes",
                target.name()
            )));
        }
        actions.push(LocalAction::WriteFile {
            path: format!("{version_dir}/{}", target.relpath()),
            contents: bytes.clone(),
            must_not_exist: true,
        });
        if let Some(signature) = &declared.signature {
            actions.push(LocalAction::WriteFile {
                path: format!("{version_dir}/{}.signature", target.relpath()),
                contents: format!("{signature}\n").into_bytes(),
                must_not_exist: false,
            });
        }
    }
    Ok(actions)
}

/// Plan a local yank/unyank: rewrite `.pirbaba-yanked`.
pub fn plan_yank_local(
    location: &RegistryLocation,
    owners: &[String],
    user: Option<&str>,
    name: &str,
    version: &str,
    yanked: bool,
) -> Result<LocalAction> {
    let root = location.local_path()?;
    require_package_name(name)?;
    Version::parse(version)?;
    authorize_owner(owners, user)?;
    Ok(LocalAction::WriteFile {
        path: format!("{root}/{name}/{version}/.pirbaba-yanked"),
        contents: if yanked {
            b"1\n".to_vec()
        } else {
            b"0\n".to_vec()
        },
        must_not_exist: false,
    })
}

/// Plan a local owners update (authoritative name-level file).
pub fn plan_owners_local(
    location: &RegistryLocation,
    name: &str,
    owners: &[String],
) -> Result<LocalAction> {
    let root = location.local_path()?;
    require_package_name(name)?;
    for owner in owners {
        if !valid_user_name(owner) {
            return Err(RegistryError::invalid(format!(
                "invalid owner username `{owner}`"
            )));
        }
    }
    Ok(LocalAction::WriteFile {
        path: format!("{root}/{name}/.pirbaba-owners"),
        contents: render_owners(owners).into_bytes(),
        must_not_exist: false,
    })
}

// ----------------------------------------------------------------
// .prlib prebuilt artifacts (docs/BINARY_PACKAGES.md, std/prlib)
// ----------------------------------------------------------------

/// `.prlib` section kinds, in required table order.
#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub enum SectionKind {
    Meta = 1,
    Iface = 2,
    Syms = 3,
    Obj = 4,
    GenericSrc = 5,
    License = 6,
    Sig = 7,
}

impl SectionKind {
    pub fn from_u32(value: u32) -> Option<SectionKind> {
        match value {
            1 => Some(SectionKind::Meta),
            2 => Some(SectionKind::Iface),
            3 => Some(SectionKind::Syms),
            4 => Some(SectionKind::Obj),
            5 => Some(SectionKind::GenericSrc),
            6 => Some(SectionKind::License),
            7 => Some(SectionKind::Sig),
            _ => None,
        }
    }

    pub fn code(&self) -> u32 {
        *self as u32
    }

    /// Per-section size cap from `std/prlib.prr`.
    pub fn cap(&self) -> usize {
        match self {
            SectionKind::Meta => 64 * 1024,
            SectionKind::Iface | SectionKind::GenericSrc => 1024 * 1024,
            SectionKind::Syms => 256 * 1024,
            SectionKind::Obj => 8 * 1024 * 1024,
            SectionKind::License => 256 * 1024,
            SectionKind::Sig => 4 * 1024,
        }
    }

    pub fn meta_key(&self) -> String {
        format!("section.{}.sha256", self.code())
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum SymbolKind {
    Fn = 1,
    Static = 2,
    Vtable = 3,
}

impl SymbolKind {
    pub fn from_u8(value: u8) -> Option<SymbolKind> {
        match value {
            1 => Some(SymbolKind::Fn),
            2 => Some(SymbolKind::Static),
            3 => Some(SymbolKind::Vtable),
            _ => None,
        }
    }
}

/// One SYMS record.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PrlibSymbol {
    pub name: String,
    pub mangled: String,
    pub kind: SymbolKind,
    pub signature: String,
    pub size: u64,
    pub align: u64,
}

/// Parsed META section: sorted `key=value` lines binding the
/// artifact to package identity and per-section hashes. No
/// timestamps, paths or hostnames — packing is deterministic.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PrlibMeta {
    pub name: String,
    pub version: Version,
    pub version_raw: String,
    pub target: Target,
    pub abi: u32,
    pub compiler: String,
    pub runtime: u32,
    pub obj_format: String,
    /// Bare source-tree checksum the artifact was built from.
    pub source_checksum: Checksum,
    /// `section.<kind>.sha256` for every non-META section.
    pub section_checksums: BTreeMap<SectionKind, Checksum>,
    pub extra: BTreeMap<String, String>,
}

/// A parsed and integrity-verified `.prlib` container. The
/// footer hash and every META section hash have been checked;
/// identity/selection checks are [`select_prebuilt`]'s job.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Prlib {
    pub abi: u32,
    pub flags: u32,
    pub meta: PrlibMeta,
    pub symbols: Vec<PrlibSymbol>,
    sections: BTreeMap<SectionKind, Vec<u8>>,
    /// SHA-256 of the whole file (lock/meta pin value).
    pub whole_checksum: Checksum,
    pub byte_len: usize,
}

impl Prlib {
    pub fn section(&self, kind: SectionKind) -> Option<&[u8]> {
        self.sections.get(&kind).map(|bytes| bytes.as_slice())
    }

    pub fn section_kinds(&self) -> Vec<SectionKind> {
        self.sections.keys().copied().collect()
    }

    /// IFACE declarations (UTF-8 checked at parse).
    pub fn iface(&self) -> &str {
        let bytes = self.section(SectionKind::Iface).unwrap_or(&[]);
        std::str::from_utf8(bytes).unwrap_or("")
    }

    pub fn obj(&self) -> &[u8] {
        self.section(SectionKind::Obj).unwrap_or(&[])
    }
}

/// Symbol escaping (`prl_escape`): `[A-Za-z0-9_]` verbatim,
/// every other UTF-8 byte as `_xHH` (lowercase hex).
pub fn escape_symbol(text: &str) -> String {
    let mut out = String::new();
    for b in text.bytes() {
        if b.is_ascii_alphanumeric() || b == b'_' {
            out.push(b as char);
        } else {
            out.push_str(&format!("_x{b:02x}"));
        }
    }
    out
}

/// Declaration prefix binding symbols to one exact source
/// tree: `__pir_pkg_<escaped-pkg>_<srchash8>__`.
pub fn symbol_prefix(package: &str, source_checksum: &Checksum) -> String {
    format!(
        "__pir_pkg_{}_{}__",
        escape_symbol(package),
        source_checksum.hash8()
    )
}

/// Mangled name the shipped packer writes for a function:
/// `fn_` + declaration name (prefix + escaped name).
pub fn mangle_fn(package: &str, source_checksum: &Checksum, name: &str) -> String {
    format!(
        "fn_{}{}",
        symbol_prefix(package, source_checksum),
        escape_symbol(name)
    )
}

fn read_u32_le(bytes: &[u8], offset: usize) -> u32 {
    u32::from_le_bytes([
        bytes[offset],
        bytes[offset + 1],
        bytes[offset + 2],
        bytes[offset + 3],
    ])
}

fn read_u64_le(bytes: &[u8], offset: usize) -> u64 {
    let mut word = [0u8; 8];
    word.copy_from_slice(&bytes[offset..offset + 8]);
    u64::from_le_bytes(word)
}

/// OBJ magic check per target, as `prl_verify_t` performs it.
/// This is a format sniff, not a loader: the native linker
/// still validates the relocatable properly.
fn obj_magic_ok(target: Target, obj: &[u8]) -> bool {
    match target {
        Target::X86_64LinuxElf => {
            obj.len() >= 20
                && obj[0] == 0x7f
                && obj[1] == b'E'
                && obj[2] == b'L'
                && obj[3] == b'F'
                && obj[4] == 2
                && obj[16] == 1
                && obj[18] == 62
        }
        Target::Aarch64Linux => obj.starts_with(b".text"),
        Target::Wasm32 => obj.starts_with(b"\0asm"),
        Target::X86_64Windows => obj.starts_with(b"MZ"),
        Target::X86_64Macos => obj.starts_with(&[0xcf, 0xfa, 0xed, 0xfe]),
    }
}

fn parse_prlib_meta(text: &str) -> Result<PrlibMeta> {
    let mut fields: BTreeMap<String, String> = BTreeMap::new();
    let mut previous_key = "";
    for (index, line) in text.lines().enumerate() {
        let line_no = index + 1;
        if line.is_empty() {
            continue;
        }
        let (key, value) = line
            .split_once('=')
            .ok_or_else(|| RegistryError::parse(line_no, "META line without `=`"))?;
        if key <= previous_key {
            return Err(RegistryError::integrity(
                "META keys are not strictly sorted/unique",
            ));
        }
        previous_key = key;
        fields.insert(key.to_string(), value.to_string());
    }
    let mut take = |key: &str| -> Result<String> {
        fields
            .remove(key)
            .ok_or_else(|| RegistryError::integrity(format!("META lacks `{key}`")))
    };
    let abi: u32 = take("abi")?
        .parse()
        .map_err(|_| RegistryError::integrity("META abi is not a number"))?;
    let compiler = take("compiler")?;
    let name = take("name")?;
    require_package_name(&name)
        .map_err(|_| RegistryError::integrity("META name is not a package name"))?;
    let obj_format = take("obj_format")?;
    let runtime: u32 = take("runtime")?
        .parse()
        .map_err(|_| RegistryError::integrity("META runtime is not a number"))?;
    let source_checksum = Checksum::parse_bare(&take("source_checksum")?)
        .map_err(|_| RegistryError::integrity("META source_checksum is not bare sha256 hex"))?;
    let target_name = take("target")?;
    let target = Target::from_name(&target_name)
        .ok_or_else(|| RegistryError::integrity(format!("META target `{target_name}` unknown")))?;
    if obj_format != target.obj_format() {
        return Err(RegistryError::integrity(format!(
            "META obj_format `{obj_format}` does not match target {}",
            target.name()
        )));
    }
    let version_raw = take("version")?;
    let version = Version::parse(&version_raw)
        .map_err(|_| RegistryError::integrity("META version is invalid"))?;
    let mut section_checksums = BTreeMap::new();
    let mut extra = BTreeMap::new();
    for (key, value) in fields {
        let mut parsed = false;
        if let Some(rest) = key.strip_prefix("section.") {
            if let Some(code) = rest.strip_suffix(".sha256") {
                if let Ok(code) = code.parse::<u32>() {
                    if let Some(kind) = SectionKind::from_u32(code) {
                        let checksum = Checksum::parse_bare(&value).map_err(|_| {
                            RegistryError::integrity(format!("META {key} is not bare sha256 hex"))
                        })?;
                        section_checksums.insert(kind, checksum);
                        parsed = true;
                    }
                }
            }
        }
        if !parsed {
            extra.insert(key, value);
        }
    }
    Ok(PrlibMeta {
        name,
        version,
        version_raw,
        target,
        abi,
        compiler,
        runtime,
        obj_format,
        source_checksum,
        section_checksums,
        extra,
    })
}

fn parse_prlib_syms(bytes: &[u8]) -> Result<Vec<PrlibSymbol>> {
    if bytes.len() < 4 {
        return Err(RegistryError::integrity("SYMS section too short"));
    }
    let count = read_u32_le(bytes, 0) as usize;
    if count > 2048 {
        return Err(RegistryError::integrity("SYMS count exceeds 2048"));
    }
    let mut offset = 4usize;
    let mut symbols = Vec::with_capacity(count);
    let take_text = |offset: &mut usize, cap: usize, what: &str| -> Result<String> {
        if *offset + 2 > bytes.len() {
            return Err(RegistryError::integrity("SYMS record truncated"));
        }
        let len = usize::from(u16::from_le_bytes([bytes[*offset], bytes[*offset + 1]]));
        *offset += 2;
        if len > cap || *offset + len > bytes.len() {
            return Err(RegistryError::integrity(format!(
                "SYMS {what} length out of bounds"
            )));
        }
        let text = std::str::from_utf8(&bytes[*offset..*offset + len])
            .map_err(|_| RegistryError::integrity(format!("SYMS {what} is not UTF-8")))?;
        *offset += len;
        Ok(text.to_string())
    };
    for _ in 0..count {
        let name = take_text(&mut offset, 256, "name")?;
        let mangled = take_text(&mut offset, 768, "mangled")?;
        if offset >= bytes.len() {
            return Err(RegistryError::integrity("SYMS record truncated"));
        }
        let kind = SymbolKind::from_u8(bytes[offset])
            .ok_or_else(|| RegistryError::integrity("SYMS kind byte unknown"))?;
        offset += 1;
        let signature = take_text(&mut offset, 512, "signature")?;
        if offset + 16 > bytes.len() {
            return Err(RegistryError::integrity("SYMS record truncated"));
        }
        let size = read_u64_le(bytes, offset);
        let align = read_u64_le(bytes, offset + 8);
        offset += 16;
        symbols.push(PrlibSymbol {
            name,
            mangled,
            kind,
            signature,
            size,
            align,
        });
    }
    if offset != bytes.len() {
        return Err(RegistryError::integrity("SYMS section has trailing bytes"));
    }
    for pair in symbols.windows(2) {
        if pair[0].mangled >= pair[1].mangled {
            return Err(RegistryError::integrity(
                "SYMS records are not sorted by mangled name",
            ));
        }
    }
    Ok(symbols)
}

/// Parse and integrity-verify a `.prlib` container (format
/// v1): header, section table, 40-byte footer hash over every
/// preceding byte, META identity fields, per-section hashes,
/// SYMS structure and mangling binding, OBJ magic. This is
/// wider than the shipped consumer check (which accepts only
/// the exact 4-section, flags-0 shape); [`select_prebuilt`]
/// applies that narrower acceptance policy.
pub fn parse_prlib(bytes: &[u8]) -> Result<Prlib> {
    if bytes.len() > 16 * 1024 * 1024 {
        return Err(RegistryError::integrity(".prlib exceeds 16 MiB"));
    }
    if bytes.len() < 232 {
        return Err(RegistryError::integrity(".prlib too short"));
    }
    if &bytes[0..6] != b"PRLIB\0" || bytes[6] != 1 || bytes[7] != 0 {
        return Err(RegistryError::integrity("bad .prlib magic/version"));
    }
    if read_u32_le(bytes, 8) != 64 {
        return Err(RegistryError::integrity(".prlib header_len is not 64"));
    }
    let abi = read_u32_le(bytes, 12);
    let section_count = read_u32_le(bytes, 16) as usize;
    let flags = read_u32_le(bytes, 20);
    if !(4..=7).contains(&section_count) {
        return Err(RegistryError::integrity(
            ".prlib section_count outside 4..=7",
        ));
    }
    if flags & !0b11 != 0 {
        return Err(RegistryError::integrity(".prlib flags have unknown bits"));
    }
    if read_u64_le(bytes, 24) != bytes.len() as u64 {
        return Err(RegistryError::integrity(
            ".prlib total_len does not match file size",
        ));
    }
    if bytes[32..64].iter().any(|b| *b != 0) {
        return Err(RegistryError::integrity(
            ".prlib reserved header bytes are nonzero",
        ));
    }
    // Footer first: nothing else is trusted until it verifies.
    let footer_start = bytes.len() - 40;
    if &bytes[footer_start..footer_start + 8] != b"PRLEND\0\0" {
        return Err(RegistryError::integrity("bad .prlib footer magic"));
    }
    let footer_hash = &bytes[footer_start + 8..];
    if !constant_time_eq(&sha256_digest(&bytes[..footer_start]), footer_hash) {
        return Err(RegistryError::integrity(
            ".prlib footer hash mismatch (corrupt or tampered)",
        ));
    }
    let table_end = 64 + section_count * 32;
    if table_end > footer_start {
        return Err(RegistryError::integrity(
            ".prlib section table overruns the body",
        ));
    }
    let mut sections: BTreeMap<SectionKind, Vec<u8>> = BTreeMap::new();
    let mut spans: Vec<(usize, usize)> = Vec::new();
    let mut previous_kind = 0u32;
    for i in 0..section_count {
        let entry = 64 + i * 32;
        let kind_code = read_u32_le(bytes, entry);
        if read_u32_le(bytes, entry + 4) != 0 || read_u64_le(bytes, entry + 24) != 0 {
            return Err(RegistryError::integrity(
                ".prlib section table reserved fields are nonzero",
            ));
        }
        let kind = SectionKind::from_u32(kind_code)
            .ok_or_else(|| RegistryError::integrity("unknown .prlib section kind"))?;
        if kind_code <= previous_kind {
            return Err(RegistryError::integrity(
                ".prlib section kinds are not strictly increasing",
            ));
        }
        previous_kind = kind_code;
        let offset = read_u64_le(bytes, entry + 8) as usize;
        let length = read_u64_le(bytes, entry + 16) as usize;
        if length > kind.cap() {
            return Err(RegistryError::integrity(format!(
                ".prlib section {} exceeds its size cap",
                kind.code()
            )));
        }
        if offset < table_end || offset > footer_start || length > footer_start - offset {
            return Err(RegistryError::integrity(
                ".prlib section lies outside the body",
            ));
        }
        for (start, end) in &spans {
            if offset < *end && *start < offset + length {
                return Err(RegistryError::integrity(".prlib sections overlap"));
            }
        }
        spans.push((offset, offset + length));
        sections.insert(kind, bytes[offset..offset + length].to_vec());
    }
    for required in [
        SectionKind::Meta,
        SectionKind::Iface,
        SectionKind::Syms,
        SectionKind::Obj,
    ] {
        if !sections.contains_key(&required) {
            return Err(RegistryError::integrity(format!(
                ".prlib lacks required section {}",
                required.code()
            )));
        }
    }
    if (flags & 1 != 0) != sections.contains_key(&SectionKind::Sig) {
        return Err(RegistryError::integrity(
            ".prlib SIG flag disagrees with section table",
        ));
    }
    if (flags & 2 != 0) != sections.contains_key(&SectionKind::GenericSrc) {
        return Err(RegistryError::integrity(
            ".prlib GENERIC_SRC flag disagrees with section table",
        ));
    }
    let meta_text = std::str::from_utf8(&sections[&SectionKind::Meta])
        .map_err(|_| RegistryError::integrity("META section is not UTF-8"))?;
    let meta = parse_prlib_meta(meta_text)?;
    if meta.abi != abi {
        return Err(RegistryError::integrity(
            "META abi disagrees with header abi",
        ));
    }
    // Section hashes: exact set, every non-META section.
    for (kind, data) in &sections {
        if *kind == SectionKind::Meta {
            continue;
        }
        match meta.section_checksums.get(kind) {
            Some(expected) if constant_time_eq(&Checksum::of(data).0, &expected.0) => {}
            _ => {
                return Err(RegistryError::integrity(format!(
                    ".prlib section {} hash mismatch or missing",
                    kind.code()
                )))
            }
        }
    }
    for kind in meta.section_checksums.keys() {
        if *kind == SectionKind::Meta || !sections.contains_key(kind) {
            return Err(RegistryError::integrity(
                "META lists a section hash for an absent section",
            ));
        }
    }
    if std::str::from_utf8(&sections[&SectionKind::Iface]).is_err() {
        return Err(RegistryError::integrity("IFACE section is not UTF-8"));
    }
    if let Some(generic) = sections.get(&SectionKind::GenericSrc) {
        if std::str::from_utf8(generic).is_err() {
            return Err(RegistryError::integrity("GENERIC_SRC section is not UTF-8"));
        }
    }
    if let Some(sig) = sections.get(&SectionKind::Sig) {
        let text = std::str::from_utf8(sig)
            .map_err(|_| RegistryError::integrity("SIG section is not UTF-8"))?;
        Signature::parse(text.trim())
            .map_err(|_| RegistryError::integrity("SIG section is not a signature"))?;
    }
    if !obj_magic_ok(meta.target, &sections[&SectionKind::Obj]) {
        return Err(RegistryError::integrity(format!(
            "OBJ magic does not match target {}",
            meta.target.name()
        )));
    }
    let symbols = parse_prlib_syms(&sections[&SectionKind::Syms])?;
    // Mangling binding: every symbol must belong to this exact
    // package + source tree, so artifacts cannot be swapped
    // between packages that share a name.
    let prefix = symbol_prefix(&meta.name, &meta.source_checksum);
    for symbol in &symbols {
        let bound = match symbol.kind {
            SymbolKind::Fn => symbol
                .mangled
                .strip_prefix("fn_")
                .is_some_and(|rest| rest.starts_with(&prefix)),
            SymbolKind::Static | SymbolKind::Vtable => symbol.mangled.starts_with(&prefix),
        };
        if !bound {
            return Err(RegistryError::integrity(format!(
                "SYMS entry `{}` is not bound to this package/source",
                symbol.mangled
            )));
        }
    }
    Ok(Prlib {
        abi,
        flags,
        meta,
        symbols,
        sections,
        whole_checksum: Checksum::of(bytes),
        byte_len: bytes.len(),
    })
}

/// Inputs for packing a `.prlib` (the `pack` side of
/// `std/prlib.prr`). Optional sections drive the header flags.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct PrlibSpec {
    pub name: String,
    pub version_raw: String,
    pub target: Target,
    pub abi: u32,
    pub compiler: String,
    pub runtime: u32,
    pub source_checksum: Checksum,
    pub iface: String,
    pub symbols: Vec<PrlibSymbol>,
    pub obj: Vec<u8>,
    pub generic_src: Option<String>,
    pub license: Option<Vec<u8>>,
    pub sig: Option<Signature>,
}

/// Pack a deterministic `.prlib`: symbols sorted by mangled
/// name, META keys sorted with section hashes, no timestamps.
/// The output is re-parsed before returning, so a spec that
/// would produce an unverifiable artifact is an error here,
/// not at the consumer.
pub fn pack_prlib(spec: &PrlibSpec) -> Result<Vec<u8>> {
    require_package_name(&spec.name)?;
    Version::parse(&spec.version_raw)?;
    if spec.iface.len() > SectionKind::Iface.cap() {
        return Err(RegistryError::invalid("IFACE exceeds its size cap"));
    }
    if spec.obj.len() > SectionKind::Obj.cap() {
        return Err(RegistryError::invalid("OBJ exceeds its size cap"));
    }
    if !obj_magic_ok(spec.target, &spec.obj) {
        return Err(RegistryError::invalid(format!(
            "OBJ magic does not match target {}",
            spec.target.name()
        )));
    }
    if spec.symbols.len() > 2048 {
        return Err(RegistryError::invalid("more than 2048 symbols"));
    }
    let mut symbols = spec.symbols.clone();
    symbols.sort_by(|a, b| a.mangled.cmp(&b.mangled));
    let mut syms = Vec::new();
    syms.extend_from_slice(&(symbols.len() as u32).to_le_bytes());
    for symbol in &symbols {
        for (text, cap, what) in [
            (&symbol.name, 256usize, "name"),
            (&symbol.mangled, 768, "mangled"),
            (&symbol.signature, 512, "signature"),
        ] {
            if text.len() > cap {
                return Err(RegistryError::invalid(format!(
                    "symbol {what} exceeds {cap} bytes"
                )));
            }
        }
        syms.extend_from_slice(&(symbol.name.len() as u16).to_le_bytes());
        syms.extend_from_slice(symbol.name.as_bytes());
        syms.extend_from_slice(&(symbol.mangled.len() as u16).to_le_bytes());
        syms.extend_from_slice(symbol.mangled.as_bytes());
        syms.push(symbol.kind as u8);
        syms.extend_from_slice(&(symbol.signature.len() as u16).to_le_bytes());
        syms.extend_from_slice(symbol.signature.as_bytes());
        syms.extend_from_slice(&symbol.size.to_le_bytes());
        syms.extend_from_slice(&symbol.align.to_le_bytes());
    }
    if syms.len() > SectionKind::Syms.cap() {
        return Err(RegistryError::invalid("SYMS exceeds its size cap"));
    }
    let mut payloads: Vec<(SectionKind, Vec<u8>)> = vec![
        (SectionKind::Iface, spec.iface.clone().into_bytes()),
        (SectionKind::Syms, syms),
        (SectionKind::Obj, spec.obj.clone()),
    ];
    if let Some(generic) = &spec.generic_src {
        if generic.len() > SectionKind::GenericSrc.cap() {
            return Err(RegistryError::invalid("GENERIC_SRC exceeds its size cap"));
        }
        payloads.push((SectionKind::GenericSrc, generic.clone().into_bytes()));
    }
    if let Some(license) = &spec.license {
        if license.len() > SectionKind::License.cap() {
            return Err(RegistryError::invalid("LICENSE exceeds its size cap"));
        }
        payloads.push((SectionKind::License, license.clone()));
    }
    if let Some(sig) = &spec.sig {
        payloads.push((SectionKind::Sig, format!("{sig}\n").into_bytes()));
    }
    payloads.sort_by_key(|(kind, _)| kind.code());
    // META with sorted keys; section hashes cover every
    // non-META section.
    let mut meta_fields: BTreeMap<String, String> = BTreeMap::new();
    meta_fields.insert("abi".to_string(), spec.abi.to_string());
    meta_fields.insert("compiler".to_string(), spec.compiler.clone());
    meta_fields.insert("name".to_string(), spec.name.clone());
    meta_fields.insert(
        "obj_format".to_string(),
        spec.target.obj_format().to_string(),
    );
    meta_fields.insert("runtime".to_string(), spec.runtime.to_string());
    for (kind, data) in &payloads {
        meta_fields.insert(kind.meta_key(), Checksum::of(data).hex());
    }
    meta_fields.insert("source_checksum".to_string(), spec.source_checksum.hex());
    meta_fields.insert("target".to_string(), spec.target.name().to_string());
    meta_fields.insert("version".to_string(), spec.version_raw.clone());
    let mut meta_text = String::new();
    for (key, value) in &meta_fields {
        meta_text.push_str(&format!("{key}={value}\n"));
    }
    if meta_text.len() > SectionKind::Meta.cap() {
        return Err(RegistryError::invalid("META exceeds its size cap"));
    }
    let mut all: Vec<(SectionKind, Vec<u8>)> = vec![(SectionKind::Meta, meta_text.into_bytes())];
    all.extend(payloads);
    all.sort_by_key(|(kind, _)| kind.code());
    let flags: u32 = (u32::from(spec.sig.is_some())) | (u32::from(spec.generic_src.is_some()) << 1);
    let section_count = all.len();
    let table_end = 64 + section_count * 32;
    let body_len: usize = all.iter().map(|(_, data)| data.len()).sum();
    let total_len = table_end + body_len + 40;
    let mut out = Vec::with_capacity(total_len);
    out.extend_from_slice(b"PRLIB\0");
    out.extend_from_slice(&[1, 0]);
    out.extend_from_slice(&64u32.to_le_bytes());
    out.extend_from_slice(&spec.abi.to_le_bytes());
    out.extend_from_slice(&(section_count as u32).to_le_bytes());
    out.extend_from_slice(&flags.to_le_bytes());
    out.extend_from_slice(&(total_len as u64).to_le_bytes());
    out.extend_from_slice(&[0u8; 32]);
    let mut offset = table_end;
    for (kind, data) in &all {
        out.extend_from_slice(&kind.code().to_le_bytes());
        out.extend_from_slice(&0u32.to_le_bytes());
        out.extend_from_slice(&(offset as u64).to_le_bytes());
        out.extend_from_slice(&(data.len() as u64).to_le_bytes());
        out.extend_from_slice(&0u64.to_le_bytes());
        offset += data.len();
    }
    for (_, data) in &all {
        out.extend_from_slice(data);
    }
    let footer_hash = sha256_digest(&out);
    out.extend_from_slice(b"PRLEND\0\0");
    out.extend_from_slice(&footer_hash);
    // Fail at pack time, not at the consumer.
    parse_prlib(&out)?;
    Ok(out)
}

/// `--prebuilt` policy (`prl_policy`): auto / never / always.
/// There is no shipped `strict`; signature failure is a hard
/// error under every policy.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum PrebuiltPolicy {
    Auto,
    Never,
    Always,
}

impl PrebuiltPolicy {
    /// Parse English, Banglish or Bangla policy values.
    pub fn parse(text: &str) -> Option<PrebuiltPolicy> {
        match text {
            "auto" | "nije" | "নিজে" => Some(PrebuiltPolicy::Auto),
            "never" | "kokhono_na" | "কখনো_না" => Some(PrebuiltPolicy::Never),
            "always" | "shobshomoy" | "সবসময়" => Some(PrebuiltPolicy::Always),
            _ => None,
        }
    }

    pub fn names(&self) -> TrilingualName {
        match self {
            PrebuiltPolicy::Auto => TrilingualName {
                english: "auto",
                banglish: "nije",
                bangla: "নিজে",
            },
            PrebuiltPolicy::Never => TrilingualName {
                english: "never",
                banglish: "kokhono_na",
                bangla: "কখনো_না",
            },
            PrebuiltPolicy::Always => TrilingualName {
                english: "always",
                banglish: "shobshomoy",
                bangla: "সবসময়",
            },
        }
    }
}

/// Why selection fell back to source; codes are the shipped
/// `prl_reason` values (9, signature, is a hard error and
/// never a fallback).
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FallbackReason {
    FormatOrChecksum,
    Abi,
    Target,
    IdentityOrSource,
    Compiler,
    PolicyNever,
    Absent,
    LockPinMismatch,
}

impl FallbackReason {
    pub fn code(&self) -> u32 {
        match self {
            FallbackReason::FormatOrChecksum => 1,
            FallbackReason::Abi => 2,
            FallbackReason::Target => 3,
            FallbackReason::IdentityOrSource => 4,
            FallbackReason::Compiler => 5,
            FallbackReason::PolicyNever => 6,
            FallbackReason::Absent => 7,
            FallbackReason::LockPinMismatch => 8,
        }
    }

    pub fn describe(&self) -> &'static str {
        match self {
            FallbackReason::FormatOrChecksum => "artifact format/checksum check failed",
            FallbackReason::Abi => "artifact abi does not match",
            FallbackReason::Target => "artifact target does not match",
            FallbackReason::IdentityOrSource => "artifact identity/source checksum does not match",
            FallbackReason::Compiler => "artifact compiler version does not match",
            FallbackReason::PolicyNever => "prebuilt disabled by policy",
            FallbackReason::Absent => "no prebuilt artifact present",
            FallbackReason::LockPinMismatch => "artifact does not match the lockfile pin",
        }
    }
}

/// Selection outcome: link the artifact, or build from source
/// for a stated reason. Never a silent substitution.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Selection {
    Prebuilt {
        prlib: Box<Prlib>,
        signature_status: SignatureStatus,
    },
    Source {
        reason: FallbackReason,
    },
}

/// Everything selection needs to know about the consumer side.
#[derive(Debug, Clone)]
pub struct SelectionContext {
    pub policy: PrebuiltPolicy,
    pub target: Target,
    pub abi: u32,
    /// Expected compiler stamp (today
    /// [`SHIPPED_COMPILER_VERSION`]).
    pub compiler: String,
    pub name: String,
    pub version_raw: String,
    pub source_checksum: Checksum,
    /// Lockfile pin for this target, if the lock carries one.
    pub lock_pin: Option<PrebuiltPin>,
    /// Sidecar/meta signature, if present.
    pub signature: Option<Signature>,
    pub keys: VerifyKeys,
    /// True for an explicit fetch of this artifact: a lock-pin
    /// mismatch is then a hard error instead of a fallback.
    pub explicit_fetch: bool,
}

/// Decide prebuilt vs source for one artifact, mirroring
/// `prl_select` + `prl_verify_pin`. `bytes` is `None` when no
/// artifact exists. Signature failure and pin/sidecar
/// signature disagreement are hard errors under every policy;
/// `always` turns every fallback into an error.
pub fn select_prebuilt(bytes: Option<&[u8]>, ctx: &SelectionContext) -> Result<Selection> {
    let fallback = |reason: FallbackReason| -> Result<Selection> {
        if ctx.policy == PrebuiltPolicy::Always {
            Err(RegistryError::integrity(format!(
                "prebuilt=always but {} (reason {})",
                reason.describe(),
                reason.code()
            )))
        } else {
            Ok(Selection::Source { reason })
        }
    };
    if ctx.policy == PrebuiltPolicy::Never {
        return Ok(Selection::Source {
            reason: FallbackReason::PolicyNever,
        });
    }
    let Some(bytes) = bytes else {
        return fallback(FallbackReason::Absent);
    };
    // Shipped consumer shape: at most 4 MiB, exactly the four
    // required sections, flags 0, current runtime.
    if bytes.len() > 4 * 1024 * 1024 {
        return fallback(FallbackReason::FormatOrChecksum);
    }
    let prlib = match parse_prlib(bytes) {
        Ok(prlib) => prlib,
        Err(_) => return fallback(FallbackReason::FormatOrChecksum),
    };
    if prlib.section_kinds().len() != 4 || prlib.flags != 0 || prlib.meta.runtime != PRLIB_RUNTIME {
        return fallback(FallbackReason::FormatOrChecksum);
    }
    if prlib.abi != ctx.abi || prlib.meta.abi != ctx.abi {
        return fallback(FallbackReason::Abi);
    }
    if prlib.meta.target != ctx.target {
        return fallback(FallbackReason::Target);
    }
    if prlib.meta.name != ctx.name
        || prlib.meta.version_raw != ctx.version_raw
        || prlib.meta.source_checksum != ctx.source_checksum
    {
        return fallback(FallbackReason::IdentityOrSource);
    }
    if prlib.meta.compiler != ctx.compiler {
        return fallback(FallbackReason::Compiler);
    }
    // Lock pin: target/abi/compiler/checksum must agree.
    if let Some(pin) = &ctx.lock_pin {
        let pin_ok = pin.target == ctx.target
            && pin.abi == ctx.abi
            && (pin.compiler.is_empty() || pin.compiler == ctx.compiler)
            && pin.checksum == prlib.whole_checksum;
        if !pin_ok {
            if ctx.explicit_fetch {
                return Err(RegistryError::integrity(
                    "artifact does not match the lockfile pin",
                ));
            }
            return fallback(FallbackReason::LockPinMismatch);
        }
        if let (Some(pin_sig), Some(sidecar_sig)) = (&pin.signature, &ctx.signature) {
            if pin_sig != sidecar_sig {
                return Err(RegistryError::Signature(
                    "lockfile pin signature disagrees with registry signature".to_string(),
                ));
            }
        }
    }
    let signature = ctx
        .lock_pin
        .as_ref()
        .and_then(|pin| pin.signature.as_ref())
        .or(ctx.signature.as_ref());
    let signature_status = match signature {
        None => SignatureStatus::Unsigned,
        Some(sig) => verify_signature_message(
            sig,
            &prlib_signature_message(
                &ctx.name,
                &ctx.version_raw,
                ctx.target,
                ctx.abi,
                &prlib.whole_checksum.hex(),
                &ctx.source_checksum.hex(),
            ),
            &ctx.keys,
        )?,
    };
    Ok(Selection::Prebuilt {
        prlib: Box::new(prlib),
        signature_status,
    })
}

// ----------------------------------------------------------------
// Trilingual command / flag names (compiler/main.prr help)
// ----------------------------------------------------------------

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Lang {
    English,
    Banglish,
    Bangla,
}

/// One name in all three shipped spellings. Pirbaba is
/// English = Bangla = Banglish 1:1:1; every registry command
/// and flag answers to all three.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct TrilingualName {
    pub english: &'static str,
    pub banglish: &'static str,
    pub bangla: &'static str,
}

impl TrilingualName {
    pub fn in_lang(&self, lang: Lang) -> &'static str {
        match lang {
            Lang::English => self.english,
            Lang::Banglish => self.banglish,
            Lang::Bangla => self.bangla,
        }
    }

    pub fn lang_of(&self, text: &str) -> Option<Lang> {
        if text == self.english {
            Some(Lang::English)
        } else if text == self.banglish {
            Some(Lang::Banglish)
        } else if text == self.bangla {
            Some(Lang::Bangla)
        } else {
            None
        }
    }
}

/// Registry subcommands as shipped (`pirbaba <command>`).
pub const REGISTRY_COMMANDS: [TrilingualName; 12] = [
    TrilingualName {
        english: "add",
        banglish: "jog",
        bangla: "যোগ",
    },
    TrilingualName {
        english: "fetch",
        banglish: "ano",
        bangla: "আনো",
    },
    TrilingualName {
        english: "publish",
        banglish: "prokash",
        bangla: "প্রকাশ",
    },
    TrilingualName {
        english: "update",
        banglish: "halnagad",
        bangla: "হালনাগাদ",
    },
    TrilingualName {
        english: "yank",
        banglish: "batil",
        bangla: "বাতিল",
    },
    TrilingualName {
        english: "unyank",
        banglish: "batil_tolo",
        bangla: "বাতিল_তোলো",
    },
    TrilingualName {
        english: "owners",
        banglish: "malik",
        bangla: "মালিক",
    },
    TrilingualName {
        english: "search",
        banglish: "khojo",
        bangla: "খোঁজো",
    },
    TrilingualName {
        english: "info",
        banglish: "tottho",
        bangla: "তথ্য",
    },
    TrilingualName {
        english: "inspect",
        banglish: "dekho",
        bangla: "দেখো",
    },
    TrilingualName {
        english: "extract",
        banglish: "ber_koro",
        bangla: "বের_করো",
    },
    TrilingualName {
        english: "keygen",
        banglish: "chabi_banao",
        bangla: "চাবি_বানাও",
    },
];

/// Registry flags as shipped (without the leading `--`).
pub const REGISTRY_FLAGS: [TrilingualName; 10] = [
    TrilingualName {
        english: "registry",
        banglish: "bhandar",
        bangla: "ভাণ্ডার",
    },
    TrilingualName {
        english: "token",
        banglish: "gopon_chinho",
        bangla: "টোকেন",
    },
    TrilingualName {
        english: "user",
        banglish: "byaboharkari",
        bangla: "ব্যবহারকারী",
    },
    TrilingualName {
        english: "sign-key",
        banglish: "shakkhor_chabi",
        bangla: "স্বাক্ষর_চাবি",
    },
    TrilingualName {
        english: "sign-seed",
        banglish: "shakkhor_bij",
        bangla: "স্বাক্ষর_বীজ",
    },
    TrilingualName {
        english: "verify-pubkey",
        banglish: "jachai_chabi",
        bangla: "যাচাই_চাবি",
    },
    TrilingualName {
        english: "prebuilt",
        banglish: "age_toiri",
        bangla: "আগে_তৈরি",
    },
    TrilingualName {
        english: "add-owner",
        banglish: "malik_jog",
        bangla: "মালিক_যোগ",
    },
    TrilingualName {
        english: "remove-owner",
        banglish: "malik_bad",
        bangla: "মালিক_বাদ",
    },
    TrilingualName {
        english: "target",
        banglish: "lokkho",
        bangla: "লক্ষ্য",
    },
];

/// Look a subcommand spelling up in any of the three
/// languages; returns the canonical entry and its language.
pub fn lookup_command(text: &str) -> Option<(&'static TrilingualName, Lang)> {
    REGISTRY_COMMANDS
        .iter()
        .find_map(|name| name.lang_of(text).map(|lang| (name, lang)))
}

/// Look a flag spelling up (with or without `--`) in any of
/// the three languages.
pub fn lookup_flag(text: &str) -> Option<(&'static TrilingualName, Lang)> {
    let bare = text.strip_prefix("--").unwrap_or(text);
    REGISTRY_FLAGS
        .iter()
        .find_map(|name| name.lang_of(bare).map(|lang| (name, lang)))
}
