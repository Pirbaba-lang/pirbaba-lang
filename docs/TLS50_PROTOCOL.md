# Pirbaba step50 TLS protocol design

Status: design + interop slice only. No code in this step; this
document is the implementation plan/pseudocode for the integrator,
grounded in the step49 code at HEAD `12144b8f`. Companion harness:
`tests/tls50_interop.js` (scenario names below refer to it).

Scope ordered for step50: TLS 1.3 AES-128/256-GCM suites,
HelloRetryRequest, PSK resumption (NewSessionTicket, binder,
early-data rejection), groups x25519/secp256r1/secp384r1/x448,
TLS 1.2 ECDHE+AES-GCM+ChaCha20-Poly1305, client certificates,
IPv6, OCSP stapling/revocation, alerts, downgrade protection.

## 0. Where step49 stands (verified by reading the code)

`std/tls_core.prr` (1126 lines) is a TLS 1.3 **client** with
exactly one of everything:

- Suite `TLS_CHACHA20_POLY1305_SHA256` (0x1303) only; the
  ClientHello offers that single suite, `supported_versions=[772]`,
  `supported_groups=[x25519]`, one x25519 key_share,
  signature_algorithms `rsa_pss_rsae_sha256, ecdsa_secp256r1_sha256,
  rsa_pss_rsae_sha384, ecdsa_secp384r1_sha384` (2052/1027/2053/1283),
  `psk_key_exchange_modes=[psk_dhe_ke]` (advertised but no PSK is
  ever offered), ALPN `http/1.1`. No `status_request`, no
  `certificate_authorities`, no `pre_shared_key`.
- HelloRetryRequest: detected by the first 4 bytes of the HRR
  random, then hard error 4. PSK/resumption: none;
  `tls49_post_hs` handles only KeyUpdate (type 24) and silently
  skips other post-handshake messages, so NewSessionTicket is
  dropped. Client certificates: CertificateRequest (13) is an
  unknown handshake type -> error 21. TLS 1.2: a 1.2 ServerHello
  fails the cipher/version checks; there is no fallback (good) and
  no 1.2 state machine.
- Key schedule is SHA-256-hardcoded: `tls49_label_hash` /
  `tls49_label_empty` fix output 32, `tls49_derive_keys` derives a
  32-byte key + 12-byte IV, Finished is 32 bytes, transcript hash
  is `tc49_sha256` over the retained transcript bytes
  (`tls49_hs`, cap 131072, stream cap another 131072).
- EncryptedExtensions is only framing-checked; the negotiated
  ALPN is never validated. Duplicate/unknown extensions are not
  rejected in ServerHello or EE. CCS records are ignored anywhere
  in the flight and in `tls49_recv`, content unchecked. Alerts are
  never sent; a received alert collapses to a generic error code
  and its description is discarded. EOF without `close_notify`
  returns 0 from `tls49_recv` (truncation is indistinguishable
  from clean close; the code comment acknowledges this).
- `std/tls_crypto.prr` (`tc49_*`): SHA-256/384/512, HMAC-SHA256
  only, HKDF-SHA256 only, ChaCha20-Poly1305 AEAD only, X25519,
  RSA verify (PKCS#1 v1.5 + PSS, 1024..4096), ECDSA P-256/P-384
  **verify** only. No AES, no GHASH, no EC keygen/ECDH/signing, no
  RSA signing, no X448, no private-key parsing anywhere. Its own
  header states it is not side-channel hardened.
- `std/tls_x509.prr` (`tx49_*`): chain + hostname verification,
  SAN dNSName / IPv4 iPAddress, leaf EKU serverAuth, RSA/EC
  P-256/P-384 keys. Explicit limits: no revocation (CRL/OCSP),
  IPv6 literal hosts rejected, nameConstraints rejected, chain
  <= 8, CA bundle <= 32.
- `std/net.prr`: IPv4 only (`syscall(41, 2, ...)` = AF_INET),
  DNS A only, `TlsClient { priv fd, state, ctx }`, API shaped by
  the 6-argument limit (setters are the established pattern:
  `tx49_set_host`, `tc49_hkdf_label_params`, `tc49_rsa_params` +
  `tc49_rsa_sig_params`). EN/BN/Banglish wrappers are 1:1:1.
- ctx is caller-allocated, `tls49_ctx_size()` = 1343488, raw i64
  buffers, no allocation/globals, one ctx per thread, not
  reentrant. State qwords in use: 0 err, 1 transcript len,
  3/4 plain off/len, 5/6 client/server seq, 7 closed,
  8/9 stream len/off, 10 certs len, 11 leaf len, 12/13/14
  saw cert/certverify/finished, 15 app keys active, 20 record
  type, 21 inner type, 22 encrypt plain len, 30..33 host/CA
  ptr+len. Secret area (`tls49_sec`, 4096 bytes before
  `tls49_rin`) uses fixed 32-byte slots plus DNS scratch at
  sec+2050..4000 (pre-handshake only) and label/content scratch
  at sec+800/1400/2000. Error codes 1..53, sparse.

Design rules carried forward: fail closed, never retry a failed
handshake with weaker parameters, no allocation/globals in the
core, 6-arg limit via setter functions, trilingual 1:1:1 at the
`net.prr` layer only (core stays language-neutral `tls50_*` /
`tc50_*` / `tx50_*` names; existing `tls49_*` entry points keep
working as wrappers or are renamed in one integrator commit —
do not leave two cores).

## 1. Slice order (each slice lands + verifies separately)

| Slice | Work | Interop acceptance |
|---|---|---|
| 50a | Crypto: AES-GCM, HMAC/HKDF-SHA384, generalized AEAD/HKDF params | unit vectors (§12); `tls13-aes128-gcm-sha256`, `tls13-aes256-gcm-sha384` |
| 50b | Groups: secp256r1/secp384r1 ECDH, x448 | `tls13-group-*` |
| 50c | Negotiation: suite/group/sigalg tables, CH v2, SH/EE strict parsing, HRR | `hrr-secp384r1`, `hrr-x448`, all `tls13-*` |
| 50d | PSK resumption + ticket store + early-data rejection | `session-resumption-psk` |
| 50e | TLS 1.2 state machine | `tls12-*`, `downgrade-tls11-only-rejected` |
| 50f | Client certificates + signing + private-key parse | `client-cert-required`, `client-cert-missing-rejected` |
| 50g | IPv6 literals, AAAA, sockaddr_in6, IPv6 SAN | `ipv6-loopback-tls13` |
| 50h | OCSP stapling + revocation policy | `ocsp-stapled-good` + revoked/expired unit fixtures |
| 50i | Alerts, downgrade hardening, record limits, EOF semantics | `wrong-ca-rejected`, negative unit cases |

Crypto before protocol in every slice: no suite/group is
advertised in the ClientHello until its primitive passes vectors.

## 2. Negotiation model

### 2.1 Tables (single source of truth in tls_core)

```
suite13: id -> {hash, hashlen, keylen, aead}
  0x1301 TLS_AES_128_GCM_SHA256        sha256 32 key16 aes-gcm
  0x1302 TLS_AES_256_GCM_SHA384        sha384 48 key32 aes-gcm
  0x1303 TLS_CHACHA20_POLY1305_SHA256  sha256 32 key32 chacha
  // 0x1304/0x1305 CCM: never offered.
suite12: id -> {hash, hashlen, keylen, ivlen, aead, auth}
  0xc02f ECDHE-RSA-AES128-GCM-SHA256        sha256 key16 iv4  gcm    rsa
  0xc02b ECDHE-ECDSA-AES128-GCM-SHA256      sha256 key16 iv4  gcm    ecdsa
  0xc030 ECDHE-RSA-AES256-GCM-SHA384        sha384 key32 iv4  gcm    rsa
  0xc02c ECDHE-ECDSA-AES256-GCM-SHA384      sha384 key32 iv4  gcm    ecdsa
  0xcca8 ECDHE-RSA-CHACHA20-POLY1305        sha256 key32 iv12 chacha rsa
  0xcca9 ECDHE-ECDSA-CHACHA20-POLY1305      sha256 key32 iv12 chacha ecdsa
  // No static-RSA, CBC, NULL, EXPORT, RC4, 3DES, SHA1 suites, ever.
group: id -> {sharelen, privlen, sharedlen}
  29 x25519     share32 priv32 shared32
  23 secp256r1  share65 priv32 shared32   // 0x04||X||Y
  24 secp384r1  share97 priv48 shared48
  30 x448       share56 priv56 shared56
```

Preference order offered: suites 1301, 1302, 1303 (then the six
1.2 suites, RSA/ECDSA interleaved by strength: c02f, c02b, c030,
c02c, cca8, cca9 — a 1.3 server ignores them, a 1.2 server picks
from them); groups 29, 23, 24, 30. Options bitmask (§10) can
only *narrow* these lists, never widen them.

### 2.2 ClientHello v2

```
legacy_version        0x0303
random                32B getrandom
legacy_session_id     32B getrandom        // middlebox compat, as now
cipher_suites         suite13 ++ suite12   // 1.2 list omitted if min=1.3
compression           [0]
extensions:
  server_name (0)            iff host is a DNS name (not v4/v6 literal)
  status_request (5)         OCSPStatusRequest: responder_id_list=<>,
                             request_extensions=<>   // §8; omit if ocsp=off
  supported_groups (10)      [29, 23, 24, 30] (narrowed by options)
  ec_point_formats (11)      [0] uncompressed  // TLS1.2 servers expect it
  signature_algorithms (13)  [0804, 0403, 0805, 0503, 0806, 0401, 0501]
                             // rsa_pss 256/384/512, ecdsa p256/p384,
                             // rsa_pkcs1 256/384 for TLS1.2 SKE/CertVerify
  alpn (16)                  ["http/1.1"]
  extended_master_secret(23) empty           // TLS1.2, required (§6)
  renegotiation_info (65281) empty           // TLS1.2 initial handshake
  supported_versions (43)    [0x0304, 0x0303] // 0303 omitted if min=1.3
  psk_key_exchange_modes(45) [1]             // psk_dhe_ke ONLY, never psk_ke
  key_share (51)             shares for x25519 + secp256r1 ONLY (see below)
  pre_shared_key (41)        LAST, iff resuming (§5); binder patched in
  // never: early_data (42), session_ticket (35), padding (21)
```

Key-share subset decision: send shares for the two most likely
groups (x25519, secp256r1), advertise all four in
`supported_groups`. A server that insists on secp384r1/x448 must
send HelloRetryRequest, which is exactly what `hrr-*` interop
forces; sending all four shares up front would make HRR
unreachable in practice and bloat every ClientHello by 153 bytes.
Private keys for all offered shares are generated before CH1;
the HRR-selected group's keypair is generated on retry.

Builder pseudocode (two-pass, because the PSK binder covers a
truncated ClientHello):

```
fn tls50_build_ch(ctx, host, hlen, retry_group, cookie, cookie_len) -> len
  // writes handshake message (no record header) at rout+5,
  // returns message length; binder field zeroed, offset in state
  ext_total = sum of enabled extension sizes   // exact, no guessing
  ... emit in the order above; pre_shared_key last:
      identities: <ticket_len:u16 ticket, obfuscated_age:u32>
      binders:    <binder_len:u8 (=hashlen) binder[hashlen]=0>
  state.ch_binder_off = offset of binder bytes within message
  state.ch_trunc_len  = message_len - (1 + hashlen)  // excl binders vec
```

### 2.3 ServerHello / HelloRetryRequest parsing

One parser, `tls50_parse_sh(ctx, pl, is_retry_expected)`, returns
`SH`, `HRR`, or error. Strict rules (each violation maps to an
alert in §9):

```
legacy_version == 0x0303 else protocol_version
random == HRR_MAGIC (CF 21 AD 74 E5 9A 61 11 BE 1F 8C 02 1E 65
                     B8 91 C2 A2 11 16 7A BB 8C 5E 07 9E 09 E2
                     C8 A8 33 9C)        => HelloRetryRequest
legacy_session_id_echo == our session id (32B) else illegal_parameter
cipher_suite in offered list for the negotiated version
compression == 0
extensions: no duplicates; allowed set depends on message:
  SH(1.3): supported_versions(=0x0304), key_share, pre_shared_key
  HRR:     supported_versions(=0x0304), key_share(selected group,
           2-byte form), cookie, pre_shared_key(selected identity)
  SH(1.2): renegotiation_info, extended_master_secret, alpn,
           status_request, ec_point_formats, session_ticket(never:
           not offered -> unsupported_extension)
  anything else -> unsupported_extension(110)
```

Version decision: `supported_versions` present => TLS 1.3 path;
absent => TLS 1.2 path iff 0x0303 was offered and cipher is a
1.2 suite, after the downgrade-sentinel check (§9.2). A second
HRR, an HRR after a real SH, or SH cipher/group changing between
HRR and SH => `unexpected_message(10)` / `illegal_parameter(47)`.

HRR handling pseudocode:

```
on HRR:
  if state.hrr_seen: fail unexpected_message
  group = key_share.selected_group
  if group not in supported_groups: fail illegal_parameter
  if group already had a share in CH1: fail illegal_parameter
     // server must not retry for a share it already has
  if pre_shared_key present: selected_identity must be 0
     (we offer at most one identity) and PSK hash must match
     the HRR cipher's hash, else illegal_parameter
  cookie = cookie extension bytes verbatim (may be absent)
  transcript := message_hash(254) || u24(hashlen) ||
                Hash_suite(CH1) || HRR_message
     // NOTE: hash is the HRR cipher suite's hash; CH1 bytes are
     // retained until this point, then the transcript buffer is
     // reset to the synthetic message. This is why the transcript
     // must stay byte-retained at least through SH.
  generate keypair for `group`; build CH2 identical to CH1
  except: key_share = [selected group share] (plus optionally the
  original shares — send only the selected one), cookie echoed
  if present, binder recomputed over truncated CH2 with the new
  transcript (§5.3), no early_data (never sent anyway).
  send CH2; expect SH with same cipher; continue §3.
```

## 3. TLS 1.3 key schedule (generalized)

All lengths come from the negotiated suite; nothing is 32 by
assumption. `Hash` = suite hash, `Hlen` = 32 or 48.

```
derive(secret, label, msgs) =
    HKDF-Expand-Label(secret, label, Hash(msgs), Hlen)
label_empty(secret, label, n) =
    HKDF-Expand-Label(secret, label, "", n)

early   = HKDF-Extract(0^Hlen, psk_or_0^Hlen)
binder  = derive(early, "res binder", "")        // PSK only, §5
derived = derive(early, "derived", "")
hs      = HKDF-Extract(derived, (EC)DHE shared secret)
c_hs    = derive(hs, "c hs traffic", CH..SH)
s_hs    = derive(hs, "s hs traffic", CH..SH)
derived = derive(hs, "derived", "")
master  = HKDF-Extract(derived, 0^Hlen)
c_ap    = derive(master, "c ap traffic", CH..server Finished)
s_ap    = derive(master, "s ap traffic", CH..server Finished)
rms     = derive(master, "res master", CH..client Finished)
          // computed before wiping master; feeds ticket PSKs (§5)
key/iv  = label_empty(traffic_secret, "key", keylen),
          label_empty(traffic_secret, "iv", 12)
finished_key = label_empty(traffic_secret, "finished", Hlen)
verify_data  = HMAC-Hash(finished_key, Hash(transcript))
traffic upd: secret' = label_empty(secret, "traffic upd", Hlen)
```

Record layer: AEAD dispatch by suite (`tc50_aead_params` gains
an algorithm selector; ChaCha path unchanged). Nonce =
IV XOR seq (seq as 64-bit big-endian in the low 8 bytes), AAD =
5-byte record header, inner plaintext = content || type ||
zero padding. Enforce: ciphertext payload <= 18432, decrypted
inner plaintext <= 16384+1 else `record_overflow(22)`; CCS is
accepted only as a single 0x01 byte, at most once before the
server flight and once before client Finished (compat mode),
anything else `unexpected_message`. Sender-side AEAD limits:
force KeyUpdate (or close) before 2^24 records under AES-GCM
keys and before seq approaches 2^64 under any suite; count in
state, do not rely on the peer.

Handshake flight state machine (server, encrypted):
`EE -> [CertificateRequest] -> [Certificate -> CertificateVerify]
-> Finished`, where the bracketed certificate block is present
iff PSK was not accepted; if PSK was accepted and a Certificate
arrives anyway => `unexpected_message`. EE extensions: allow
`server_name`(empty), `alpn`(must be one offered value, else
`no_application_protocol(120)`; absent = no ALPN, proceed),
`status_request` must NOT appear in EE for 1.3 (staple rides the
Certificate entry, §8), `early_data` must NOT appear (never
offered) => `illegal_parameter`. Unknown EE extension =>
`unsupported_extension`; duplicates => `illegal_parameter`.

CertificateVerify: algorithms as offered; add `rsa_pss_rsae_sha512`
(2054, already half-supported in step49's verifier but never
advertised) and keep ecdsa 1027/1283. Content =
64x0x20 || "TLS 1.3, server CertificateVerify" || 0x00 ||
Hash(CH..Certificate) with the **suite** hash (step49 hardcoded
SHA-256 here — correct only because its only suite was SHA-256).

Client flight: `[Certificate -> CertificateVerify] -> Finished`
(certificate block iff CertificateRequest was received, §7),
encrypted under c_hs with seq continuing from 0. Then app keys,
wipe handshake secrets + private keys + PSK, keep `rms` only
until tickets are processed or the caller declines resumption.

Post-handshake (in `tls49_recv`'s loop, replacing the current
skip-unknown behaviour): NewSessionTicket (4) -> §5.2; KeyUpdate
(24) -> existing logic generalized to Hlen, `request_update`
must be 0 or 1 else `illegal_parameter`; CertificateRequest
(13) -> `unexpected_message` (post_handshake_auth is never
offered); anything else -> `unexpected_message`. These messages
may also arrive coalesced with app data records; the existing
stream/leftover buffering already handles that shape.

## 4. Crypto additions (tls_crypto, `tc50_*`)

All follow the existing contract: ctx first, params packed via
setter when >6 args, no allocation, buffers must not alias ctx.

```
tc50_hmac(ctx, alg, key, klen, msg, mlen, out)      alg=256|384
  // generalize tc49_hmac256 internals; SHA-512 HMAC not needed
  // (no suite uses it) — do not build it.
tc50_hkdf_extract / tc50_hkdf_expand / tc50_hkdf_label
  // same, alg-aware; tc49_* become alg=256 wrappers so x509 and
  // registry callers do not churn.
tc50_aes_gcm_params(ctx, keylen, key, iv, seq, aad, aadlen)
tc50_aead_seal / tc50_aead_open   // dispatch chacha vs aes-gcm
  AES-128/256 encrypt-block only (GCM never decrypts blocks),
  GHASH over GF(2^128) with the standard bit reflection,
  J0 = nonce||0x00000001, counter inc32, tag =
  GHASH(AAD||pad||C||pad||len64(AAD)||len64(C)) XOR AES_K(J0).
  Open: verify tag (ct_eq) BEFORE releasing plaintext, out
  untouched on failure — same contract as tc49_aead_open.
tc50_ec_keygen(ctx, curve, priv, pub)   // rejection-sample
  scalar in [1, n-1] from getrandom; pub = 0x04||X||Y
tc50_ecdh(ctx, curve, priv, peer_pub, shared) -> 0 on invalid
  peer point: length exact, 0x04 prefix, X,Y < p, on-curve
  y^2 = x^3 - 3x + b (mod p); shared = X of priv*peer padded
  to field length; infinity result -> 0.
  Reuse tc49 bignum/Jacobian ops; they are verify-shaped today
  (fixed ctx points A/B), so this slice adds a secret-scalar
  path — see side-channel note below.
tc50_x448(ctx, priv, pub, shared) / tc50_x448_base(...)
  p = 2^448 - 2^224 - 1, A = 156326, a24 = 39081, base u = 5,
  clamp k[0] &= 252, k[55] |= 128, no top-bit mask on decode,
  all-zero shared -> 0 (contributory check, same as x25519).
tc50_ecdsa_sign(ctx, curve, priv, msg, mlen, hashalg, out_der)
  RFC 6979 deterministic k (HMAC-DRBG with suite hash), low-s
  normalization, DER SEQUENCE of two INTEGERs.
tc50_rsa_pss_sign(...)  // EMSA-PSS-ENCODE, MGF1 = suite hash,
  salt length = hash length, trailer 0xbc; private exponent
  via tc49_bn_powmod. RSA key >= 2048 bits enforced at parse.
tc50_rsa_pkcs1_sign(...) // TLS1.2 CertificateVerify only.
```

Side-channel honesty (must land in the tls_crypto header, same
style as step49): table-driven AES leaks via cache timing;
secret-scalar EC/X448/RSA operations branch on secret bits in
the current bignum. Step50 does not claim constant-time. The
integrator decision (D1, §11) is whether bitsliced AES is in
scope now or recorded as a known limit with the AEAD tag
compare remaining the only constant-time piece. Do not silently
advertise otherwise in README/LANGUAGE.

## 5. PSK resumption

### 5.1 Ticket capture (NewSessionTicket, post-handshake)

```
struct: ticket_lifetime u32 (s), ticket_age_add u32,
        ticket_nonce <0..255>, ticket <1..65535>, extensions
parse strictly; extensions allowed: early_data (42) with
  max_early_data_size u32 — recorded, never used (§5.4);
  unknown extension -> ignore (RFC: clients ignore unknown
  ticket extensions), malformed framing -> decode_error.
psk = HKDF-Expand-Label(rms, "resumption", ticket_nonce, Hlen)
store in caller-owned session blob (§10), wipe rms after the
last ticket or on close, whichever first. Cap stored tickets
at 2 (newest wins); lifetime 0 or > 604800 (7 days) -> discard
ticket (RFC 8446 §4.6.1 server MUST NOT exceed 7 days; a longer
value is a server bug, not a longer leash).
```

Session blob (versioned, opaque to callers, bearer secret —
document that whoever holds it can impersonate the resumption):

```
magic "P50S" u8 ver=1, suite u16, hashlen u8, alpn_len u8,
alpn, server_name_len u8, server_name, ticket_len u16, ticket,
psk[Hlen], age_add u32, lifetime u32, received_at u64 (unix s),
max_early_data u32
```

### 5.2 Offering and binder

```
offer iff: blob present, age = now - received_at <= lifetime,
  server_name matches this connection's name exactly,
  suite hash == hash of at least one offered 1.3 suite
  (PSK is bound to its hash; offering it alongside only
  other-hash suites is illegal_parameter bait — narrow the
  suite list to same-hash suites when resuming, or don't offer).
obfuscated_ticket_age = (age_ms + age_add) mod 2^32
binder_key = derive(early_secret_from_psk, "res binder", "")
finished_key = label_empty(binder_key, "finished", Hlen)
binder = HMAC(finished_key,
              Hash(truncated ClientHello))   // §2.2 trunc len;
              // after HRR, Hash over the §2.3 synthetic
              // transcript prefix + truncated CH2
patch binder bytes into the built CH before sending; the full
CH (with binder) enters the transcript.
```

Single-use: delete/wipe the blob the moment it is offered,
success or failure (ticket reuse is linkable and replayable;
servers may also single-use tickets). If the server declines
(no `pre_shared_key` in SH), fall through to full certificate
authentication in the same handshake — that is normal, not an
error, and must not trigger a reconnect.

Accepted iff SH `pre_shared_key.selected_identity == 0`. Then:
no Certificate/CertificateVerify expected (§3), client Finished
still required, `state.psk_used = 1` for the getter. A
CertificateRequest may still arrive (client auth is orthogonal
to PSK); handle per §7.

### 5.3 Early data: never sent

Decision (D2): step50 clients never offer `early_data` and
never send 0-RTT data. Rationale: replay exposure, the std API
has no idempotency contract, and the registry client must not
replay PUTs. Consequences implemented, not just documented:
ticket `max_early_data` is parsed and ignored; EE containing
`early_data` => `illegal_parameter` (server accepting what was
never offered); EndOfEarlyData is never sent; if a future slice
adds 0-RTT it needs its own API opt-in per request.

## 6. TLS 1.2 state machine

Entered only from §2.3's version decision. Transcript = raw
handshake messages, hashed with the suite hash (SHA-256 for
AES128/ChaCha suites, SHA-384 for AES256 suites).

```
Server flight: ServerHello, Certificate,
  ServerKeyExchange, [CertificateRequest], ServerHelloDone
  - SH extensions: renegotiation_info must be present with
    empty renegotiated_connection; extended_master_secret must
    be present (require EMS, D3 — a server without it is
    rejected with handshake_failure rather than silently
    accepting the weaker master secret); alpn validated as §3;
    status_request present (empty) iff staple follows (§8).
  - Certificate: 1.2 format (list of DER, no per-entry
    extensions, no context). Chain verify via tx49 as today;
    auth type must match suite (RSA suite + EC leaf or vice
    versa => illegal_parameter).
  - ServerKeyExchange: curve_type=3 (named_curve), group in
    supported_groups, point validated as §4; signature over
    client_random || server_random || ecdh_params with an
    offered sigalg: rsa_pss 0804/0805/0806, rsa_pkcs1
    0401/0501/0601, ecdsa 0403/0503. Verify with leaf key.
  - HelloRequest (0) at any later point => no_renegotiation(100)
    alert + abort; renegotiation is never performed.
Client flight: [Certificate], ClientKeyExchange,
  [CertificateVerify], CCS, Finished(encrypted)
  - CKE: our ECDHE public point for the SKE group.
  - CertificateVerify (iff client cert sent): signature over
    Hash(CH .. CKE) handshake transcript (sigalg hash).
  - session_ticket extension is never offered, so no
    NewSessionTicket is expected in 1.2; one arriving =>
    unexpected_message. No session-ID resumption either:
    every 1.2 connection is a full handshake (state that
    plainly; resumption is a 1.3-only feature here).
Keys:
  pms = ECDHE shared secret (§4 lengths)
  session_hash = Hash(CH .. ClientKeyExchange)
  master = PRF(pms, "extended master secret", session_hash, 48)
  key_block = PRF(master, "key expansion",
                  server_random || client_random, needed)
  partition: client_key, server_key, client_iv, server_iv
    (MAC keys are zero-length for AEAD suites)
  PRF = P_hash with suite hash: A(1)=HMAC(secret,label||seed),
    output HMAC(secret, A(i)||label||seed) concatenated.
Records:
  AES-GCM: nonce = iv(4) || explicit(8, sent in record, use
    seq as explicit value); AAD = seq||type||version||plainlen;
    record = explicit || ciphertext || tag(16)
  ChaCha: nonce = iv(12) XOR seq; AAD as above; no explicit
    part (RFC 7905). Plaintext record cap 16384.
Finished: verify_data = PRF(master, "client finished" /
  "server finished", Hash(CH..prior msgs), 12); server
  Finished verified before app data is released.
close_notify / alerts as §9; app-data seq starts at 0 after CCS
  in each direction (Finished consumes seq 0).
```

## 7. Client certificates

API inputs (§10): certificate chain (PEM or DER, leaf first)
and private key (PEM/DER: PKCS#8 `PRIVATE KEY`, PKCS#1
`RSA PRIVATE KEY`, SEC1 `EC PRIVATE KEY`; encrypted keys
rejected with a distinct error, never prompted for). New parser
in tls_x509 (`tx50_parse_privkey`) returns key type
(RSA / EC P-256 / EC P-384) + components into a wiped-on-close
ctx region; EC keys must match their certificate's public key
(check by deriving the point), RSA modulus must match the leaf.
Own-chain sanity: leaf EKU, if present, must allow clientAuth;
expired own cert => error before connecting, not mid-handshake.

```
TLS1.3 CertificateRequest: context (echo verbatim in our
  Certificate), extensions: signature_algorithms (required;
  pick first mutually supported: rsa_pss 0804/0805/0806 for RSA
  keys, ecdsa 0403/0503 for EC), certificate_authorities
  (DER Name list; if present and our chain's issuer is not in
  it, we may still send — servers decide — but log via error
  state? No: send empty Certificate instead, D4),
  oid_filters: ignore.
  No configured cert / no matching sigalg => send empty
  Certificate (context + empty list), no CertificateVerify.
  Server then aborts with certificate_required(116) if it
  truly required one; surface that alert distinctly (§9).
  CertificateVerify content: 64x0x20 ||
    "TLS 1.3, client CertificateVerify" || 0x00 ||
    Hash(CH..our Certificate).
TLS1.2 CertificateRequest: certificate_types (1=rsa_sign,
  64=ecdsa_sign), signature_algorithms, CA names. Same
  selection; Certificate is the 1.2 list format;
  CertificateVerify per §6.
Never send a certificate that was not requested. Wipe key
material on close and on every failure path.
```

## 8. IPv6

```
Literal parser tls50_parse_ipv6(host, hlen, out16, scope_out):
  full + "::" compression (at most once), embedded trailing
  IPv4, zone id "%name" or "%num" -> scope_id via
  if_nametoindex equivalent (ioctl SIOCGIFINDEX) or numeric.
  Reject: zone on non-link-local is allowed by the parser but
  scope is passed through; brackets are stripped by the net
  API layer, never reach the core or SNI.
sockaddr_in6 (28B): family u16 host-order 10, port be16,
  flowinfo be32 = 0, addr 16B, scope_id u32 host-order.
  socket(10, SOCK_STREAM, 0); same timeouts as v4.
DNS: query AAAA (type 28, rdlen 16) and A; nameserver from
  resolv.conf may itself be IPv6 (UDP socket family follows
  the nameserver). Order: AAAA results first, then A;
  connect with a short per-address timeout using nonblocking
  connect + poll (syscalls 72 fcntl / 7 poll on x86_64, the
  arch the core already assumes), falling through on
  ECONNREFUSED/timeout — Happy-Eyeballs-lite, sequential, no
  racing threads. "localhost" resolves to ::1 then 127.0.0.1.
SNI: omitted for v6 literals exactly as for v4.
Hostname verification: tx49 host match gains iPAddress SAN
  of length 16 compared bytewise against the parsed literal;
  dNSName equal to the literal text is NOT accepted for v6
  (too many spellings) — SAN IP entry required.
net.prr: Ipv6Addr struct + tcp/tls connect variants, DNS
  result type carrying family; trilingual wrappers (§10).
```

## 9. Alerts and downgrade protection

### 9.1 Alerts

Send a fatal alert before aborting whenever the record layer
allows it (plaintext before handshake keys exist, encrypted
under the current send keys afterwards; never answer an alert
with an alert; a failed alert send never masks the real error).
Internal error -> alert description mapping (extend the 1..53
code space, §10.3):

```
malformed framing / length        decode_error(50)
extension not offered / unknown   unsupported_extension(110)
missing required extension        missing_extension(109)
bad value (group, identity, ...)  illegal_parameter(47)
wrong message for state           unexpected_message(10)
AEAD tag failure                  bad_record_mac(20)
record too large                  record_overflow(22)
version below floor / bad SH ver  protocol_version(70)
no common suite/group             handshake_failure(40)
chain invalid / hostname mismatch bad_certificate(42)
unknown issuer                    unknown_ca(48)
expired / not yet valid           certificate_expired(45)
revoked (OCSP)                    certificate_revoked(44)
OCSP staple invalid               bad_certificate_status_response(113)
SNI rejected by server            unrecognized_name(112) [received]
ALPN mismatch                     no_application_protocol(120)
renegotiation attempt             no_renegotiation(100)
internal failure                  internal_error(80)
```

Received alerts: parse level+description in both plaintext and
encrypted form, store description in state for `tls_error`
callers, treat `close_notify(0)` as clean EOF, every other
alert as connection-fatal (TLS 1.3 has no warning alerts except
`user_canceled(90)` / `close_notify`; a warning-level anything
else is still fatal to us). EOF without close_notify: keep
returning 0 from `tls_recv` for compatibility but set
`state.eof_clean = 0` and expose it (§10); callers that need
completeness (registry) must check it — flag this in LANGUAGE
as a behaviour contract, D5.

### 9.2 Downgrade protection checklist (all enforced, all tested)

```
- supported_versions offered [0304, 0303]; SH selecting
  anything else, or 1.2 when min=1.3, is fatal. No version
  below TLS 1.2 exists in the code paths at all.
- Downgrade sentinel: if TLS 1.2 is negotiated, the last 8
  bytes of server_random must not be 44 4F 57 4E 47 52 44 01
  ("DOWNGRD\x01", 1.3-capable server) or ...44 00 (1.2-capable
  server negotiating <=1.1; unreachable here, check anyway)
  => illegal_parameter. This is the RFC 8446 §4.1.3 canary
  that a MITM stripped our supported_versions.
- NEVER retry: a failed handshake is never retried with a
  lower version, fewer groups, or weaker suites, in the core
  or in net.prr helpers. TLS_FALLBACK_SCSV is never sent
  because fallback never happens.
- Floors: RSA >= 2048, EC >= P-256, hash >= SHA-256, no
  SHA-1/MD5 sigalgs offered or accepted, ECDHE only in 1.2
  (forward secrecy is not optional), EMS required in 1.2,
  compression always [0] / rejected if selected otherwise,
  psk_dhe_ke only (PSK never replaces (EC)DHE).
- HRR: group/cipher/cookie/identity rules in §2.3; CH2 differs
  from CH1 only where RFC 8446 §4.1.4 permits.
- Transcript integrity covers CH1 (via message_hash), HRR,
  CH2, and every flight message; binder covers truncated CH.
- Certificate floors stay as tx49: no CN fallback, wildcard
  single-label, validity at handshake time, pathLen, EKU.
```

## 10. API and ctx changes

### 10.1 Core setters/getters (6-arg limit pattern)

```
tls50_set_options(ctx, bits)     // MIN_TLS13, NO_PSK, OCSP_OFF,
                                 // OCSP_REQUIRE, GROUPS mask,
                                 // SUITES mask (narrowing only)
tls50_set_session(ctx, blob, len)        // §5.1 blob, copied in
tls50_get_session(ctx, out, cap) -> len  // after handshake;
                                 // 0 if no ticket (yet)
tls50_set_client_cert(ctx, chain, len)   // PEM/DER
tls50_set_client_key(ctx, key, len)      // PEM/DER, §7
tls50_negotiated(ctx, out4)  // version, suite, group, psk_used
tls50_alert(ctx) -> received alert description or -1
tls50_eof_clean(ctx) -> 1 iff close_notify received
// tls49_connect/send/recv/close keep signatures; connect reads
// whatever setters configured. Default options = step50 full
// behaviour (1.3+1.2, PSK if session set, OCSP soft, §8 policy).
```

### 10.2 ctx layout

Append-only growth so existing offsets do not move:
`tls50_ctx_size() = 1343488 + 524288`. New region at
1343488: session-in 65536, ticket-out 65536, client chain
65536, client key 16384, OCSP response 65536, CH1 retention
16384, misc/scratch rest. Inside the existing secret area,
re-map fixed slots to 48-byte secret slots (Hlen max) — every
`sec + N` literal in tls_core is touched by 50a/50c anyway;
the integrator must re-derive the map in one commit and update
the layout comment, not patch offsets piecemeal. Transcript cap
stays 131072 for step50 (large chains + HRR still fit; overflow
is a clean `internal_error`, never truncation) — streaming
transcript hashing is a recorded future slice, since binder/
HRR need retained CH bytes regardless.

State qwords, new assignments (34..63, currently free):
34 version, 35 suite, 36 group, 37 psk_used, 38 hrr_seen,
39 options, 40 alert_recv, 41 eof_clean, 42 ocsp_status
(0 none, 1 good, 2 soft-fail-absent), 43 cert_requested,
44 client_cert_sent, 45 records_sent (AEAD limit counter),
46 session_len, 47 ticket_count, 48..51 ptr/len pairs for
session-in and client cert, 52..53 client key ptr/len.

### 10.3 Error codes

Keep 1..53 meanings. Allocate 54..79: 54 hrr-invalid,
55 psk-binder/state, 56 ticket-parse, 57 tls12-flight,
58 ske-verify, 59 ems-missing, 60 downgrade-sentinel,
61 client-cert-parse, 62 client-key-parse, 63 sign-failed,
64 ipv6-parse, 65 dns-aaaa, 66 ocsp-invalid, 67 ocsp-revoked,
68 ocsp-required-absent, 69 alert-received (description in
state 40), 70 alpn-mismatch, 71 ee-extension, 72 record-limit,
73 aead-limit, 74 group-invalid-point, 75 suite-unsupported,
76 version-floor, 77 session-blob-invalid, 78 early-data-offered-
by-server, 79 renegotiation. Document each in LANGUAGE with
the alert it sends.

### 10.4 net.prr surface (trilingual, names provisional)

EN: `tls_set_session`, `tls_session_blob`, `tls_set_client_cert`
(chain+key paths), `tls_negotiated_version`, `tls_negotiated_suite`,
`tls_alert`, `tls_eof_clean`, `tls_connect_host6` / `Ipv6Addr`
variants of the connect family, options via
`tls_set_options(client, bits)`. BN and Banglish mirrors follow
the existing `tls_jog`/`টিএলএস_যোগ` naming pattern 1:1:1; the
integrator confirms BN/Banglish spellings with the user-visible
naming already in net.prr rather than inventing new roots here.
Session persistence is the caller's job: std never writes the
blob to disk (bearer secret, §5.1).

## 11. OCSP stapling and revocation policy

Request: `status_request` (5) in CH with empty responder list
and empty request extensions (no nonce — stapled responses are
pre-produced, a nonce would defeat stapling). Response:
TLS 1.3 rides the leaf CertificateEntry extension
`status_request` containing an OCSPResponse; TLS 1.2 arrives
as CertificateStatus (22) after Certificate, SH carrying the
empty `status_request` extension. Parse in tls_x509
(`tx50_ocsp_verify`): BasicOCSPResponse DER, strict TLV as
tx49; checks, all mandatory when a staple is present:

```
responseStatus == successful(0); responseType id-pkix-ocsp-basic
responder cert: either the issuing CA itself, or a delegated
  responder issued by that CA with EKU OCSP Signing and
  id-pkix-ocsp-nocheck; chain to the same trust anchor set
signature over tbsResponseData verifies (RSA/ECDSA as tx49)
singleResponse CertID: hashAlgorithm (SHA-1 standard; accept
  SHA-256), issuerNameHash = H(issuer DER Name),
  issuerKeyHash = H(issuer public key BIT STRING contents),
  serialNumber == leaf serial — all must match our leaf
certStatus == good; revoked => certificate_revoked(44) fatal;
  unknown => treated as invalid staple
thisUpdate <= now + 300s skew; nextUpdate, if present,
  >= now - 300s; absent nextUpdate => thisUpdate within 7 days
producedAt sanity (not after now + skew)
```

Policy (D6): default **soft-fail on absence, hard-fail on a
bad/revoked staple**. `OCSP_REQUIRE` option makes absence
fatal (`bad_certificate_status_response`). A leaf carrying
must-staple (OID 1.3.6.1.5.5.7.1.24, status_request feature)
makes absence fatal regardless of option — tx49 must surface
that extension instead of ignoring it. CRL fetching and OCSP
queries over HTTP are out of scope for the core (no HTTP client
in tls_core; a caller-side check can use the exported leaf
serial/issuer if ever needed) — revocation coverage is
therefore "stapled OCSP", stated exactly that way in docs,
never "revocation checking" unqualified.

Interop note: `ocsp-stapled-good` proves a stapling server
handshakes; with an external client it cannot by itself prove
the client validated the staple (a client that never sends
`status_request` also passes). Revoked/expired/wrong-serial
staples are unit fixtures (generated DER, fed to
`tx50_ocsp_verify` and to a fake-flight test), not interop
scenarios, because openssl s_server staples one static file.

## 12. Verification plan

Unit vectors before interop, per slice: NIST AES-GCM test
vectors (128/256, incl. AAD and tag-failure), RFC 5869 HKDF +
RFC 8446 HKDF-Expand-Label with SHA-384, RFC 7748 X448 vectors,
RFC 6979 ECDSA sign vectors, Wycheproof-style invalid EC points
(off-curve, infinity, wrong length, X>=p), RFC 8448 traces
(1-RTT, HelloRetryRequest, PSK resumption — byte-exact key
schedule against the trace), TLS 1.2 PRF/Finished vectors,
OCSP DER fixtures (good/revoked/expired/wrong serial/bad
signature/delegated responder without nocheck).

Interop: `tests/tls50_interop.js` — 25 scenarios, one forced
openssl s_server configuration each (every 1.3 suite, every
group, HRR for secp384r1/x448, all six 1.2 suites, 1.2 groups,
client-cert required/missing, PSK resumption across two client
runs sharing a session path, IPv6 ::1, OCSP staple, wrong-CA
and TLS1.1-only negatives). External client via
`PIRBABA_TLS50_CLIENT_CMD` template; `TLS50_REQUIRE_HRR=1` /
`TLS50_REQUIRE_RESUMPTION=1` make those scenarios fail unless
the retry/reuse is actually observed. Without a client command
it self-tests the server side with `openssl s_client` and says
so — that mode proves the forced configurations exist, nothing
about Pirbaba.

Acceptance per slice = vectors green + its interop scenarios
PASS with the real Pirbaba client template + existing suite
count not regressing + trilingual parity for any new net.prr
surface. Written is not working: a slice whose interop scenario
has only ever run in s_client self-test mode is unverified.

## 13. Open decisions for the integrator/user

- D1 AES side channels: bitsliced AES now, or table AES with
  the limit documented (§4)? Recommendation: document + ship,
  bitslice as its own slice; do not block suites on it.
- D2 Early data: never sent (§5.3). Recommendation: keep.
- D3 TLS 1.2 EMS required (§6): breaks ancient servers that
  lack RFC 7627. Recommendation: require; openssl/modern
  servers all send it.
- D4 Client cert not matching CA list: send empty Certificate
  (§7) vs send anyway. Recommendation: empty (privacy).
- D5 EOF-without-close_notify: flag-only (§9.1) vs making
  `tls_recv` return Err (breaking). Recommendation: flag now,
  Err at a major version.
- D6 OCSP default soft-fail-on-absence (§11).
  Recommendation: soft default, require opt-in, must-staple
  always hard.
- D7 Key-share subset x25519+secp256r1 (§2.2) vs all four.
  Recommendation: subset; HRR is then exercised in the wild,
  not just in tests.
- D8 Session blob persistence: caller-owned, std never writes
  it (§10.4). Recommendation: keep; registry decides its own
  storage with file permissions.
