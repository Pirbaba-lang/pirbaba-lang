#!/bin/sh
# constant_time.sh -- timing + source-audit test for the private-key /
# secret-input operations behind TLS (std/crypto.prr, std/tls.prr),
# Ed25519 registry signing (compiler/ed25519.prr), RSA and ECDSA.
#
# WHAT IT DOES
#   1. Source audit: grep-style guards for known secret-dependent
#      branch / early-exit / secret-indexed-table patterns in
#      std/crypto.prr, std/tls.prr, std/x509.prr, compiler/ed25519.prr,
#      plus positive guards that the arithmetic constant-time helpers
#      (crypto_ct_eq, crypto_ct_select, crypto_bn_cswap, ed_pt_select,
#      table-free AES S-box, eq_bytes tag/Finished compares) still
#      exist and have no early return. Each rule has a stable id so a
#      reviewed finding can be allowlisted (see CT_ALLOW below).
#   2. Timing: generates a small Pirbaba probe (in a temp dir; no repo
#      files are touched), compiles it with the stage0 seed compiler
#      (./pirbabac if present, else scripts/build-seed.sh, else
#      $PIRBABAC), and times each operation in-process with
#      clock_gettime(CLOCK_MONOTONIC) over fixed secret patterns:
#        zero / one / high-bit / dense(0x55..) / random-ish fixed
#      (RSA "random-ish" is the real tests/cases/crypto_en.prr KAT key;
#      compare ops use mismatch-at-first/middle/last/equal instead).
#      Classes are interleaved round-robin inside one process to cancel
#      drift/thermal effects; a SHA-384 public-input control op gives
#      the noise floor. Per op it reports per-class median/MAD, the
#      max/min median ratio, and the largest pairwise Welch t-statistic
#      on log-times (dudect-style), then a PASS/WARN/LEAK verdict.
#      Zero scalars for ECDH/ECDSA and d=0 for RSA are invalid keys
#      rejected after full-cost fixed-iteration work; they stay in
#      the ratio so a fast-reject regression would show up.
#
# MODES (default is report: findings never fail the run)
#   sh tests/constant_time.sh              report only, exit 0 unless
#                                          the harness itself breaks
#   sh tests/constant_time.sh --quick      fewer samples, ~30-60 s
#   sh tests/constant_time.sh --full       more samples, several min
#   sh tests/constant_time.sh --strict     exit 1 on any unallowlisted
#                                          high/med audit finding or a
#                                          timing LEAK verdict
#   sh tests/constant_time.sh --audit-only / --timing-only
#   sh tests/constant_time.sh --never-fail always exit 0 (suite-safe)
#   sh tests/constant_time.sh --ops rsa_pss,ecdsa_p256,ed25519
#   sh tests/constant_time.sh --samples 31 --allow powmod-secret-branch
#   sh tests/constant_time.sh --pin 2      taskset probe to CPU 2
#   sh tests/constant_time.sh --json out.json
#
# ENVIRONMENT
#   PIRBABAC     compiler binary (must emit asm for a .s output)
#   CT_SAMPLES   samples per class (default 15, RSA 7; quick 5/3)
#   CT_TARGET_MS calibration target per sample (default 60, quick 25)
#   CT_CALIBRATE 0 disables reps auto-calibration (fixed default reps)
#   CT_RATIO     LEAK median-ratio threshold   (default 1.15)
#   CT_T         LEAK |Welch t| threshold      (default 10)
#   CT_WARN_RATIO / CT_WARN_T   WARN thresholds (default 1.05 / 5)
#   CT_ALLOW     comma list of audit rule ids to allowlist
#   CT_TIMEOUT   per-probe-invocation timeout seconds (default 180)
#   CT_JSON      path for machine-readable results
#
# EXIT CODES: 0 ok/report, 1 strict findings, 2 harness error
# (build failure, probe crash, unexpected op result, timeout),
# 3 usage error. --never-fail forces 0.
#
# INTEGRATION: `sh tests/constant_time.sh --audit-only --strict`
# is wired into tests/run.sh as one suite check (fast, deterministic;
# info findings such as the RSA-blinding residual do not fail it).
# Timing is NOT in the suite: run it standalone in report mode, or
# --strict on a quiet host / nightly job. Timing on a loaded shared
# VM can only catch
# gross leaks (bit-length / Hamming-weight class); subtle leaks need
# many samples on an idle, pinned core. A PASS here is NOT proof of
# constant-time behaviour: cache, power, EM, compiler-introduced
# branches and division/modulo timing are out of scope, and the
# audit only knows the patterns listed below.
set -u
cd "$(dirname "$0")/.." || exit 3

MODE=report; QUICK=0; FULL=0; AUDIT=1; TIMING=1; NEVER_FAIL=0
SAMPLES_ARG=""; OPS=${CT_OPS:-}; PIN=${CT_PIN:-}
ALLOW=${CT_ALLOW:-}; JSON=${CT_JSON:-}
while [ $# -gt 0 ]; do
  case "$1" in
    --strict) MODE=strict ;;
    --report) MODE=report ;;
    --quick) QUICK=1 ;;
    --full) FULL=1 ;;
    --audit-only) TIMING=0 ;;
    --timing-only) AUDIT=0 ;;
    --never-fail) NEVER_FAIL=1 ;;
    --samples) shift; SAMPLES_ARG=${1:?--samples needs N} ;;
    --ops) shift; OPS=${1:?--ops needs a list} ;;
    --allow) shift; ALLOW=${1:?--allow needs ids} ;;
    --pin) shift; PIN=${1:?--pin needs a CPU} ;;
    --json) shift; JSON=${1:?--json needs a path} ;;
    -h|--help) sed -n '2,72p' "$0"; exit 0 ;;
    *) echo "constant_time: unknown argument: $1" >&2; exit 3 ;;
  esac
  shift
done
if [ "$QUICK" = 1 ] && [ "$FULL" = 1 ]; then
  echo "constant_time: --quick and --full conflict" >&2; exit 3
fi
command -v awk >/dev/null 2>&1 || {
  echo "constant_time: awk is required for statistics/audit" >&2
  [ "$NEVER_FAIL" = 1 ] && exit 0; exit 2; }

TMP=$(mktemp -d) || exit 2
trap 'rm -rf "$TMP"' EXIT INT TERM
PROBE=""
ED_SKIP=0
if [ "$TIMING" = 1 ]; then
  # ---- compiler discovery: $PIRBABAC, ./pirbabac, else build seed ----
  COMP=${PIRBABAC:-}
  if [ -z "$COMP" ] && [ -x ./pirbabac ]; then COMP=./pirbabac; fi
  if [ -z "$COMP" ]; then
    if sh scripts/build-seed.sh "$TMP/pirbabac" 2>"$TMP/seed.log"; then
      COMP=$TMP/pirbabac
    else
      echo "constant_time: cannot build seed compiler" >&2
      cat "$TMP/seed.log" >&2
      [ "$NEVER_FAIL" = 1 ] && exit 0; exit 2
    fi
  fi
  # Ed25519 lives in compiler/, resolved beside the probe source.
  # Copy the current file so parallel hardening is what gets timed;
  # if it ever moves into std/ the copy is simply not needed, and if
  # it disappears the ed25519 op is skipped instead of breaking.
  if [ -f compiler/ed25519.prr ]; then
    cp compiler/ed25519.prr "$TMP/ed25519.prr"
  elif grep -lq 'fn ed25519_sign' std/*.prr 2>/dev/null; then
    :
  else
    ED_SKIP=1
    echo "constant_time: compiler/ed25519.prr not found; ed25519 op skipped"
  fi
  cat > "$TMP/probe.prr" <<'PROBE_EOF'
// Generated by tests/constant_time.sh -- do not edit, do not commit.
// args: op reps samples classmask. Prints "<pat> <ns>" per sample and
// a final "bad <n>" line; exit 42 iff every op returned its expected
// value. Classes (pat): 0 zero/first-mismatch, 1 one/mid-mismatch,
// 2 high-bit/last-mismatch, 3 dense/equal, 4 random-ish fixed.
// Ops: 0 ct_eq 1 eq_bytes 2 aes256gcm_seal 3 chacha_seal 4 hmac384
// 5 hkdf_label 6 x25519_pub 7 x448_pub 8 ecdh_p256 9 ecdh_p384
// 10 ecdsa_p256 11 ecdsa_p384 12 rsa_pss 13 rsa_pkcs1 14 ed25519_sign
// 15 aesgcm_open_tag 16 sha384_control(public input)
use alloc;
use crypto;
use ed25519;
unsafe fn atoi(p: i64) -> i64 {
  let mut v: i64 = 0; let mut i: i64 = 0;
  while load8(p, i) >= 48 {
    if load8(p, i) > 57 { return v; }
    v = v * 10 + load8(p, i) - 48; i = i + 1;
  }
  return v;
}
unsafe fn fill(buf: i64, len: i64, pat: i64) -> i64 {
  let mut i: i64 = 0;
  while i < len {
    let mut b: i64 = 0;
    if pat == 3 { b = 85; }
    if pat == 4 { b = (i * 73 + 41) % 256; }
    store8(buf, i, b); i = i + 1;
  }
  if pat == 1 { store8(buf, len - 1, 1); }
  if pat == 2 { store8(buf, 0, 128); store8(buf, len - 1, 1); }
  if pat == 4 { store8(buf, 0, 90); }
  return 1;
}
unsafe fn has_class(mask: i64, pat: i64) -> i64 {
  let mut d: i64 = 1; let mut i: i64 = 0;
  while i < pat { d = d * 2; i = i + 1; }
  return mask / d % 2;
}
unsafe fn now_ns(ts: i64) -> i64 {
  let r: i64 = syscall(228, 1, ts, 0);
  return load64(ts, 0) * 1000000000 + load64(ts, 1);
}
unsafe fn print_line(pat: i64, ns: i64, buf: i64) -> i64 {
  let mut n: i64 = 0;
  store8(buf, n, 48 + pat); n = n + 1;
  store8(buf, n, 32); n = n + 1;
  let mut v: i64 = ns;
  let mut digits: i64 = 0;
  if v == 0 { store8(buf + 64, 0, 48); digits = 1; }
  while v > 0 {
    store8(buf + 64, digits, 48 + v % 10);
    v = v / 10; digits = digits + 1;
  }
  let mut i: i64 = digits;
  while i > 0 { i = i - 1; store8(buf, n, load8(buf + 64, i)); n = n + 1; }
  store8(buf, n, 10); n = n + 1;
  let w: i64 = syscall(1, 1, buf, n);
  return 1;
}
unsafe fn is_eq(a: i64, b: i64) -> i64 {
  if a == b { return 1; }
  return 0;
}
unsafe fn expect_ok(op: i64, pat: i64, ret: i64) -> i64 {
  if op == 0 { if pat == 3 { return is_eq(ret, 1); } return is_eq(ret, 0); }
  if op == 1 { if pat == 3 { return is_eq(ret, 1); } return is_eq(ret, 0); }
  if op == 2 { return is_eq(ret, 80); }
  if op == 3 { return is_eq(ret, 80); }
  if op == 4 { return is_eq(ret, 48); }
  if op == 5 { return is_eq(ret, 32); }
  if op == 6 { return is_eq(ret, 32); }
  if op == 7 { return is_eq(ret, 56); }
  if op == 8 { if pat == 0 { return is_eq(ret, 0 - 1); } return is_eq(ret, 65); }
  if op == 9 { if pat == 0 { return is_eq(ret, 0 - 1); } return is_eq(ret, 97); }
  if op == 10 {
    if pat == 0 { return is_eq(ret, 0 - 1); }
    if ret > 60 { return 1; }
    return 0;
  }
  if op == 11 {
    if pat == 0 { return is_eq(ret, 0 - 1); }
    if ret > 90 { return 1; }
    return 0;
  }
  if op == 12 { if pat == 0 { return is_eq(ret, 0 - 1); } return is_eq(ret, 256); }
  if op == 13 { if pat == 0 { return is_eq(ret, 0 - 1); } return is_eq(ret, 256); }
  if op == 14 { return is_eq(ret, 0); }
  if op == 15 { if pat == 3 { return is_eq(ret, 64); } return is_eq(ret, 0 - 1); }
  if op == 16 { return is_eq(ret, 1); }
  return 0;
}
// Prepare class-dependent inputs outside the timed region.
unsafe fn setup(ctx: i64, b: i64, op: i64, pat: i64) -> i64 {
  let key: i64 = b; let iv: i64 = b + 512; let plain: i64 = b + 1024;
  let out: i64 = b + 2048; let msg: i64 = b + 4096;
  let rn: i64 = b + 16384; let rd: i64 = b + 17408; let salt: i64 = b + 18432;
  let cipher: i64 = b + 19456; let abuf: i64 = b + 19968; let bbuf: i64 = b + 20032;
  let f1: i64 = fill(iv, 12, 0);
  let f2: i64 = fill(plain, 64, 4);
  let f3: i64 = fill(msg, 64, 4);
  let f4: i64 = fill(salt, 32, 4);
  if op == 0 {
    let g1: i64 = fill(abuf, 32, 4); let g2: i64 = fill(bbuf, 32, 4);
    if pat == 0 { store8(bbuf, 0, load8(bbuf, 0) + 1); }
    if pat == 1 { store8(bbuf, 16, load8(bbuf, 16) + 1); }
    if pat == 2 { store8(bbuf, 31, load8(bbuf, 31) + 1); }
  }
  if op == 1 {
    let g1: i64 = fill(abuf, 32, 4); let g2: i64 = fill(bbuf, 32, 4);
    if pat == 0 { store8(bbuf, 0, load8(bbuf, 0) + 1); }
    if pat == 1 { store8(bbuf, 16, load8(bbuf, 16) + 1); }
    if pat == 2 { store8(bbuf, 31, load8(bbuf, 31) + 1); }
  }
  if op == 2 { let g: i64 = fill(key, 32, pat); }
  if op == 3 { let g: i64 = fill(key, 32, pat); }
  if op == 4 { let g: i64 = fill(key, 48, pat); }
  if op == 5 { let g: i64 = fill(key, 48, pat); }
  if op == 6 { let g: i64 = fill(key, 32, pat); }
  if op == 7 { let g: i64 = fill(key, 56, pat); }
  if op == 8 { let g: i64 = fill(key, 32, pat); }
  if op == 9 { let g: i64 = fill(key, 48, pat); }
  if op == 10 { let g: i64 = fill(key, 32, pat); }
  if op == 11 { let g: i64 = fill(key, 48, pat); }
  if op == 14 { let g: i64 = fill(key, 32, pat); }
  if op == 16 { let g: i64 = fill(msg, 64, pat); }
  if op >= 12 {
   if op <= 13 {
    let h1: i64 = crypto_hex_bytes(ctx, rn, str_ptr("b777f8fa676643615f2cd1d4cb030b622acf749ab8a6df0eab0bd993b71c243a2f3b52a0ce51628515c4441f272fdae677075cc8df15b6840434996f9ffca5b2c64a785ff268473a82af8125b88db20e53ebaa05646f6cffbec8feb259fac4b1d6f11b3decca97f79b8d072c3cbaaa0b2e745d3402be05993fab69069753fc1fd6e26eaf57a4d527cdf1471652aa611027e16b9761ab720661e218096f8e95a77513b5c581582b4f4061572d7173ecf712fad4bd83059d5c7a9bed0b7b348055c953477619a54bbe2e419de024821c51bd8a1ac6b04705f58e6f4cad3946ea91e4109a510dc112bc35fd32ec11d28292c369c1a3406c683cb2c1f467120e2755"), 512);
    if pat == 4 {
      let h2: i64 = crypto_hex_bytes(ctx, rd, str_ptr("0072c91cd2383442f3d36d61da95d3d1cb6ea80776c5baf6d3613088c5624ab90a58d7ef5a57103ebe050af0e937708eaea21f23c333cf8c8c0c15873f24aec251ecbdaae7b1ec8bf93a1f93d8307476722b0f1bd0993072d6e45bdc53644dab1798e2eafda8a86d6ba7bbbeebc3bdb0504e957f0fe0a757d95ed1b4b94049cb4864c3a8e99310ba6ff49784d39b969306224ad16de0b1c5745e2dd68f2fb93a7913715214e3ff9b1baedcbbda8bf147adce7d03c579f2ea2007bb96b666548456cdc6baa60024933d9d877f027249bc3fecbeac1bad1df677cfb07b3dae576075b7ceb14e9b2488c2b45819b9677f151ca5bceffb994223635af8064ae7acf1"), 512);
    } else {
      let g: i64 = fill(rd, 256, pat);
    }
    let p1: i64 = crypto_rsa_pss_params(ctx, rn, 256, rd, 256);
    let p2: i64 = crypto_rsa_pss_salt(ctx, salt, 32, 256);
   }
  }
  if op == 15 {
    let g: i64 = fill(key, 32, 4);
    let p1: i64 = crypto_aesgcm_aadlen(ctx, 0);
    let p2: i64 = crypto_aesgcm_params(ctx, key, 32, iv, 0, 0);
    let s1: i64 = crypto_aesgcm_seal(ctx, plain, 64, cipher);
  }
  return 1;
}
unsafe fn once(ctx: i64, b: i64, op: i64, pat: i64, rep: i64) -> i64 {
  let key: i64 = b; let iv: i64 = b + 512; let plain: i64 = b + 1024;
  let out: i64 = b + 2048; let out2: i64 = b + 3072; let msg: i64 = b + 4096;
  let sig: i64 = b + 8192; let cipher: i64 = b + 19456; let work: i64 = b + 19712;
  let abuf: i64 = b + 19968; let bbuf: i64 = b + 20032;
  if op == 0 { return crypto_ct_eq(abuf, bbuf, 32); }
  if op == 1 { return crypto_eq_bytes(abuf, bbuf, 32); }
  if op == 2 {
    let p1: i64 = crypto_aesgcm_aadlen(ctx, 0);
    let p2: i64 = crypto_aesgcm_params(ctx, key, 32, iv, rep, 0);
    return crypto_aesgcm_seal(ctx, plain, 64, out);
  }
  if op == 3 {
    let p1: i64 = crypto_aesgcm_aadlen(ctx, 0);
    let p2: i64 = crypto_aesgcm_params(ctx, key, 33, iv, rep, 0);
    return crypto_aesgcm_seal(ctx, plain, 64, out);
  }
  if op == 4 {
    let p1: i64 = crypto_hmac_msglen(ctx, 32);
    return crypto_hmac(ctx, 384, key, 48, msg, out);
  }
  if op == 5 {
    let p1: i64 = crypto_hkdf_params(ctx, 32, 0);
    let p2: i64 = crypto_hkdf_out(ctx, out);
    return crypto_hkdf_label50(ctx, 384, key, str_ptr("key"), 3, 0);
  }
  if op == 6 { return crypto_ecdh_pub(ctx, 25519, key, out); }
  if op == 7 { return crypto_ecdh_pub(ctx, 448, key, out); }
  if op == 8 { return crypto_ecdh_pub(ctx, 256, key, out); }
  if op == 9 { return crypto_ecdh_pub(ctx, 384, key, out); }
  if op == 10 {
    let p1: i64 = crypto_sign_params(ctx, 0, 0);
    return crypto_ecdsa_sign(ctx, 256, key, msg, 32, sig);
  }
  if op == 11 {
    let p1: i64 = crypto_sign_params(ctx, 0, 0);
    return crypto_ecdsa_sign(ctx, 384, key, msg, 32, sig);
  }
  if op == 12 { return crypto_rsa_pss_sign(ctx, msg, 32, sig); }
  if op == 13 { return crypto_rsa_pkcs1_sign(ctx, msg, 32, sig); }
  if op == 14 { return ed25519_sign(ctx, key, msg, 32, sig); }
  if op == 15 {
    let c1: i64 = memcpy(work, cipher, 80);
    if pat == 0 { store8(work, 64, load8(work, 64) + 1); }
    if pat == 1 { store8(work, 71, load8(work, 71) + 1); }
    if pat == 2 { store8(work, 79, load8(work, 79) + 1); }
    let p1: i64 = crypto_aesgcm_aadlen(ctx, 0);
    let p2: i64 = crypto_aesgcm_params(ctx, key, 32, iv, 0, 0);
    return crypto_aesgcm_open(ctx, work, 80, out2);
  }
  if op == 16 { return crypto_sha384(ctx, msg, 64, out); }
  return 0 - 99;
}
unsafe fn run(ctx: i64, b: i64, op: i64, reps: i64, samples: i64, mask: i64) -> i64 {
  let ts: i64 = b + 20160; let line: i64 = b + 20224;
  let i1: i64 = crypto_init(ctx);
  let i2: i64 = crypto_ext_init(ctx);
  let mut bad: i64 = 0;
  let mut nclass: i64 = 0;
  let mut pat: i64 = 0;
  while pat < 5 {
    if has_class(mask, pat) == 1 { nclass = nclass + 1; }
    pat = pat + 1;
  }
  if nclass == 0 { return 3; }
  // warmup: one untimed pass per class (caches, mont setup, tables)
  pat = 0;
  while pat < 5 {
    if has_class(mask, pat) == 1 {
      let s1: i64 = setup(ctx, b, op, pat);
      let mut r: i64 = 0;
      while r < reps {
        let ret: i64 = once(ctx, b, op, pat, r);
        if expect_ok(op, pat, ret) == 0 { bad = bad + 1; }
        r = r + 1;
      }
    }
    pat = pat + 1;
  }
  // interleaved rounds, class order rotated each round
  let mut round: i64 = 0;
  while round < samples {
    let mut k: i64 = 0;
    while k < 5 {
      pat = (k + round) % 5;
      if has_class(mask, pat) == 1 {
        let s1: i64 = setup(ctx, b, op, pat);
        let t0: i64 = now_ns(ts);
        let mut r: i64 = 0;
        while r < reps {
          let ret: i64 = once(ctx, b, op, pat, r);
          if expect_ok(op, pat, ret) == 0 { bad = bad + 1; }
          r = r + 1;
        }
        let t1: i64 = now_ns(ts);
        let pl: i64 = print_line(pat, t1 - t0, line);
      }
      k = k + 1;
    }
    round = round + 1;
  }
  let pl2: i64 = print_line(9, bad, line);
  if bad == 0 { return 42; }
  return 43;
}
fn main() -> i64 {
  let base: i64 = std_alloc(278528 + 32768);
  if base == 0 { return 1; }
  unsafe {
    if argc() < 5 { return 3; }
    return run(base, base + 278528, atoi(arg(1)), atoi(arg(2)),
      atoi(arg(3)), atoi(arg(4)));
  }
}
PROBE_EOF
  if [ "$ED_SKIP" = 1 ]; then
    sed -i 's/^use ed25519;$/\/\/ ed25519 unavailable/; s/return ed25519_sign(ctx, key, msg, 32, sig);/return 0 - 99;/' "$TMP/probe.prr"
  fi
  if "$COMP" "$TMP/probe.prr" "$TMP/probe.s" 2>"$TMP/build.log" \
     && as "$TMP/probe.s" -o "$TMP/probe.o" 2>>"$TMP/build.log" \
     && ld "$TMP/probe.o" -o "$TMP/probe" 2>>"$TMP/build.log"; then
    PROBE=$TMP/probe
  else
    echo "constant_time: probe build failed (compiler: $COMP)" >&2
    cat "$TMP/build.log" >&2
    [ "$NEVER_FAIL" = 1 ] && exit 0; exit 2
  fi
fi

# ---- audit + statistics in POSIX sh/awk (no Python in this project) ----
STRICT_FAIL=0
HARNESS=0
AUDIT_HIGH=0; AUDIT_MED=0; AUDIT_INFO=0; AUDIT_ALLOWED=0; AUDIT_OK=0
: > "$TMP/audit.jsonfrag"
: > "$TMP/timing.jsonfrag"
: > "$TMP/timing.results"

if [ "$AUDIT" = 1 ]; then
  echo "== source audit =="
  # id@sev@kind@files(comma)@regex(awk ERE)@description
  # kind: bad = pattern must not appear; good = must appear;
  #       absent = pattern must not appear (positive guard form)
  cat > "$TMP/rules.tsv" <<'RULES_EOF'
powmod-secret-branch@high@bad@std/crypto.prr@if crypto_bn_bit[(]ctx, exp, i[)] == 1@RSA/invmod powmod branches on private exponent bit (double-and-add)
scalarmul-secret-branch@high@bad@std/crypto.prr@if crypto_bn_bit[(]ctx, k, i[)] == 1@EC scalar mul branches on secret scalar bit (ECDH/ECDSA)
powmod-bitlen-loop@info@bad@std/crypto.prr@crypto_bn_bitlen[(]exp,@public-exponent powmod loop count = bit length of exp (must never be used with a private exponent; see rsa-private-fixed-powmod)
scalarmul-bitlen-loop@high@bad@std/crypto.prr@crypto_bn_bitlen[(]k,@EC scalar mul loop count = bit length of secret scalar
rsa-d-leading-zero-trim@high@bad@std/crypto.prr@if load8[(]d, 0[)] == 0 [{] d = d [+] 1@RSA private exponent leading zeros trimmed (d bit-length leak)
rsa-blinding@info@good@std/crypto.prr@(blind(ing|ed)?[ \t]*(factor|multiplier|value)|rsa_blind)@RSA blinding residual: signing API carries only n,d (no public exponent e) and private powmod is fixed-width, so message blinding is not available in-API and exponent blinding has no lambda; recorded as residual, not a branch/table leak
secret-table-xor-and@high@bad@std/crypto.prr@load8[(]ctx( [+] 65536)?,[^)]*[*] 256 [+]@secret byte used as index into 256x256 xor/and table (cache timing)
mont-conditional-subtract@med@bad@std/crypto.prr@if need_sub == 1@Montgomery mul final conditional subtract on secret-derived value
addmod-conditional-subtract@med@bad@std/crypto.prr@if crypto_bn_cmp[(]dst, md, nl [+] 1[)] >= 0@bn_addmod conditional subtract on secret-derived value
submod-conditional-add@med@bad@std/crypto.prr@if borrow == 1 [{]@bn_submod conditional add-back on secret-derived borrow
bn-cmp-early-exit@med@bad@std/crypto.prr@if load64[(]a, i[)] > load64[(]b, i[)] [{] return 1; [}]@bn_cmp returns at first differing limb (secret compares in addmod/ECDSA/RSA)
bn-iszero-early-exit@med@bad@std/crypto.prr@if load64[(]a, i[)] != 0 [{] return 0; [}]@bn_iszero returns at first nonzero limb (secret k/point checks)
ec-special-case-branch@med@bad@std/crypto.prr@if crypto_bn_iszero[(][(]ctx [+] (162304|166912)[)], nl[)] == 1 [{] return 1; [}]@EC dbl/add special-case branch on secret-derived point (infinity)
eq-bytes-sign-branch@med@bad@std/crypto.prr@if d < 0 [{] acc = acc - d;@crypto_eq_bytes (AEAD tag/Finished) branches on sign of byte diff
poly1305-conditional-select@med@bad@std/crypto.prr@if sel == 1 [{] h[0-4] = g[0-4]; [}]@Poly1305 final reduction selects with secret-derived branch
ed-fe-conditional-subtract@med@bad@compiler/ed25519.prr@if ed_limbs_cmp[(]dst, ed_fe[(]ctx, 0[)][)] >= 0@Ed25519 field add/mul conditional subtract on secret-derived value
ed-sc-conditional-subtract@med@bad@compiler/ed25519.prr@if ed_limbs_cmp[(](acc|cand|cur), ed_fe[(]ctx, 4[)][)] >= 0@Ed25519 scalar reduce/muladd conditional subtract (secret r/k/a)
ed-fe-sub-conditional-add@med@bad@compiler/ed25519.prr@if borrow == 1 [{]@Ed25519 field sub conditional add-back on secret-derived borrow
ed-limbs-cmp-early-exit@med@bad@compiler/ed25519.prr@if load64[(]a, i[)] > load64[(]b, i[)] [{] return 1; [}]@ed_limbs_cmp returns at first differing limb
ed-fe-pow-public-branch@info@bad@compiler/ed25519.prr@if ed_bit[(]exp, i[)] == 1@ed_fe_pow branches on exponent bit (public exponents only today; keep it so)
ecdsa-rfc6979-retry-loop@info@bad@std/crypto.prr@while tries < 100@ECDSA sign retry loop count depends on secret k/r/s validity (negligible prob.)
ecdsa-der-variable-length@info@bad@std/crypto.prr@fn crypto_der_int@ECDSA DER integer length varies with r/s top bytes (signature is public)
x509-mem-eq-early-exit@info@bad@std/x509.prr@if load8[(]a, i[)] != load8[(]b, i[)] [{] return 0; [}]@x509_mem_eq early exit (certificate/OID data is public; never use on secrets)
divmod-limb-arithmetic@info@bad@std/crypto.prr,compiler/ed25519.prr@(%|/) 67108864@limb div/mod by 2^26 on secret values (CPU divider timing not verified)
rsa-private-fixed-powmod@high@good@std/crypto.prr@crypto_bn_powmod_private[(]ctx, [(]ctx [+] 229888[)]@RSA private op uses fixed-iteration powmod_private, not bitlen powmod
ct-eq-present@high@good@std/crypto.prr@fn crypto_ct_eq[(]@crypto_ct_eq exists
ct-select-present@med@good@std/crypto.prr@fn crypto_ct_select[(]@crypto_ct_select exists
bn-cswap-present@med@good@std/crypto.prr@fn crypto_bn_cswap[(]@crypto_bn_cswap (X25519/X448 ladder) exists
ed-pt-select-present@med@good@compiler/ed25519.prr@fn ed_pt_select[(]@ed_pt_select arithmetic select exists
aes-sbox-table-free@med@absent@std/crypto.prr@sbox[ \t]*[[]|load8[(][^)]*sbox@AES S-box is computed, not a secret-indexed table
tls-eq-bytes-compare@med@good@std/tls.prr@crypto_eq_bytes[(]@TLS Finished/binder compares go through crypto_eq_bytes
aead-tag-ct-compare@med@good@std/crypto.prr@crypto_(ct_eq|eq_bytes)[(][^)]*cipher [+] plen, 16[)]@AEAD tag compares go through ct_eq/eq_bytes
RULES_EOF
  cat > "$TMP/audit.awk" <<'AWK_EOF'
BEGIN {
  FS = "@"
  na = split(allow, parts, ",")
  for (i = 1; i <= na; i++) if (parts[i] != "") allowed[parts[i]] = 1
  high = 0; med = 0; info = 0; nallow = 0; ok = 0; strictfail = 0; firstjson = 1
}
function jsonesc(s,   t) { t = s; gsub(/\\/, "\\\\", t); gsub(/"/, "\\\"", t); return t }
function emit_json(id, sev, finding, isallow, hits) {
  printf "%s{\"id\":\"%s\",\"sev\":\"%s\",\"finding\":%s,\"allowed\":%s,\"hit_count\":%d}",
    (firstjson ? "" : ","), id, sev, (finding ? "true" : "false"),
    (isallow ? "true" : "false"), hits > jsonfrag
  firstjson = 0
}
{ id[NR] = $1; sev[NR] = $2; kind[NR] = $3; files[NR] = $4; pat[NR] = $5; desc[NR] = $6; nrules = NR }
END {
  for (r = 1; r <= nrules; r++) {
    hits = 0; where = ""; missing = ""
    nf = split(files[r], fl, ",")
    for (f = 1; f <= nf; f++) {
      lineno = 0; seen = 0
      while ((getline line < fl[f]) > 0) {
        seen = 1; lineno++
        if (line ~ /^[ \t]*\/\//) continue
        if (line ~ pat[r]) {
          hits++
          if (hits <= 4) where = where (where == "" ? "" : ", ") fl[f] ":" lineno
        }
      }
      close(fl[f])
      if (!seen) missing = missing (missing == "" ? "" : ", ") fl[f]
    }
    if (kind[r] == "good") bad = (hits == 0); else bad = (hits > 0)
    isallow = (id[r] in allowed)
    emit_json(id[r], sev[r], bad, isallow, hits)
    if (!bad) {
      ok++
      printf "ok    [%s] %s: (%s) %s\n", sev[r], id[r], (kind[r] == "good" ? "present" : "absent"), desc[r]
    } else if (isallow) {
      nallow++
      printf "allow [%s] %s: %s (%d hit(s), allowlisted)\n", sev[r], id[r], desc[r], hits
    } else {
      if (sev[r] == "high") high++; else if (sev[r] == "med") med++; else info++
      if (sev[r] == "high" || sev[r] == "med") strictfail = 1
      if (kind[r] == "good") where = "pattern not found"
      else if (hits > 4) where = where " (+" (hits - 4) " more)"
      printf "FIND  [%s] %s: %s [%s]\n", sev[r], id[r], desc[r], where
    }
    if (missing != "") printf "note  %s: file(s) not found: %s\n", id[r], missing
  }
  # structural guards: ct helpers must not return inside a nested block
  nguard = split("crypto_ct_eq@std/crypto.prr crypto_ct_select@std/crypto.prr crypto_bn_cswap@std/crypto.prr ed_pt_select@compiler/ed25519.prr", guards, " ")
  for (g = 1; g <= nguard; g++) {
    split(guards[g], gp, "@"); name = gp[1]; path = gp[2]
    rid = name; gsub(/_/, "-", rid); rid = rid "-no-early-return"
    infn = 0; depth = 0; early = 0; found = 0; started = 0
    while ((getline line < path) > 0) {
      if (!infn) {
        if (line ~ ("fn " name "[(]")) { infn = 1; found = 1 }
        else continue
      }
      if (line ~ /return/ && depth >= 2) early = 1
      tmp = line; opens = gsub(/[{]/, "{", tmp)
      tmp = line; closes = gsub(/[}]/, "}", tmp)
      depth += opens - closes
      if (depth > 0) started = 1
      if (infn && started && depth <= 0) break
    }
    close(path)
    bad = (!found || early)
    isallow = (rid in allowed)
    emit_json(rid, "med", bad, isallow, 0)
    if (bad && !isallow) {
      med++; strictfail = 1
      printf "FIND  [med] %s: %s %s\n", rid, name, (found ? "returns inside its loop" : "not found in " path)
    } else if (bad) {
      nallow++
      printf "allow [med] %s: %s (allowlisted)\n", rid, name
    } else {
      ok++
      printf "ok    [med] %s: %s has no in-loop return\n", rid, name
    }
  }
  printf "audit summary: %d high, %d med, %d info finding(s); %d allowlisted; %d guard(s) ok\n", high, med, info, nallow, ok
  printf "%d %d %d %d %d %d\n", high, med, info, nallow, ok, strictfail > counts
}
AWK_EOF
  awk -v allow="$ALLOW" -v counts="$TMP/audit.counts" \
      -v jsonfrag="$TMP/audit.jsonfrag" -f "$TMP/audit.awk" "$TMP/rules.tsv"
  read AUDIT_HIGH AUDIT_MED AUDIT_INFO AUDIT_ALLOWED AUDIT_OK _sf < "$TMP/audit.counts"
  if [ "${_sf:-0}" = 1 ]; then STRICT_FAIL=1; fi
fi

# ---- timing ----
if [ "$TIMING" = 1 ]; then
  echo "== timing (interleaved classes, in-process clock_gettime) =="
  if [ -n "${CT_SAMPLES:-}" ]; then SAMPLES=$CT_SAMPLES
  elif [ "$QUICK" = 1 ]; then SAMPLES=5
  elif [ "$FULL" = 1 ]; then SAMPLES=31
  else SAMPLES=15; fi
  if [ -n "$SAMPLES_ARG" ]; then SAMPLES=$SAMPLES_ARG; fi
  TARGET_MS=${CT_TARGET_MS:-}
  if [ -z "$TARGET_MS" ]; then
    if [ "$QUICK" = 1 ]; then TARGET_MS=25
    elif [ "$FULL" = 1 ]; then TARGET_MS=100
    else TARGET_MS=60; fi
  fi
  CALIBRATE=1; [ "${CT_CALIBRATE:-1}" = 0 ] && CALIBRATE=0
  TIMEOUT_S=${CT_TIMEOUT:-180}
  TO=""; command -v timeout >/dev/null 2>&1 && TO="timeout $TIMEOUT_S"
  KNOWN_OPS="ct_eq eq_bytes aes256gcm_seal chacha_seal hmac384 hkdf_label x25519_pub x448_pub ecdh_p256_pub ecdh_p384_pub ecdsa_p256_sign ecdsa_p384_sign rsa_pss_sign rsa_pkcs1_sign ed25519_sign aesgcm_open_tag sha384_control"
  if [ -n "$OPS" ]; then
    _oldifs=$IFS; IFS=,
    for _o in $OPS; do
      case " $KNOWN_OPS " in
        *" $_o "*) ;;
        *) echo "ERROR unknown op: $_o (known: $KNOWN_OPS)"; HARNESS=1 ;;
      esac
    done
    IFS=$_oldifs
  fi
  cat > "$TMP/median.awk" <<'AWK_EOF'
{ v[++n] = $1 }
END {
  if (n == 0) { print 0; exit }
  for (i = 2; i <= n; i++) { x = v[i]; j = i - 1; while (j >= 1 && v[j] > x) { v[j+1] = v[j]; j-- } v[j+1] = x }
  if (n % 2) print v[(n+1)/2]; else print (v[n/2] + v[n/2+1]) / 2
}
AWK_EOF
  cat > "$TMP/stats.awk" <<'AWK_EOF'
function sortcopy(src, n, dst,   i, j, x) {
  for (i = 1; i <= n; i++) dst[i] = src[i]
  for (i = 2; i <= n; i++) { x = dst[i]; j = i - 1; while (j >= 1 && dst[j] > x) { dst[j+1] = dst[j]; j-- } dst[j+1] = x }
}
function median_of(pat,   tmp, n) {
  n = cnt[pat]
  for (i = 1; i <= n; i++) tmp[i] = val[pat, i]
  sortcopy(tmp, n, tmp)
  if (n % 2) return tmp[(n+1)/2]
  return (tmp[n/2] + tmp[n/2+1]) / 2
}
function mad_of(pat,   tmp, n, m, i) {
  n = cnt[pat]; m = med[pat]
  for (i = 1; i <= n; i++) { d = val[pat, i] - m; tmp[i] = (d < 0 ? -d : d) }
  sortcopy(tmp, n, tmp)
  if (n % 2) return tmp[(n+1)/2]
  return (tmp[n/2] + tmp[n/2+1]) / 2
}
function welch_t(a, b,   na, nb, ma, mb, va, vb, i, denom) {
  na = cnt[a]; nb = cnt[b]
  if (na < 3 || nb < 3) return 0
  ma = 0; mb = 0
  for (i = 1; i <= na; i++) ma += log(val[a, i])
  for (i = 1; i <= nb; i++) mb += log(val[b, i])
  ma /= na; mb /= nb
  va = 0; vb = 0
  for (i = 1; i <= na; i++) va += (log(val[a, i]) - ma) ^ 2
  for (i = 1; i <= nb; i++) vb += (log(val[b, i]) - mb) ^ 2
  va /= (na - 1); vb /= (nb - 1)
  denom = sqrt(va / na + vb / nb)
  if (denom == 0) return (ma == mb ? 0 : 999)
  return (ma - mb) / denom
}
BEGIN {
  if (labelset == "mismatch") {
    nlab = split("mismatch-first mismatch-mid mismatch-last equal", label, " ")
  } else {
    nlab = split("zero one high-bit dense random", label, " ")
  }
}
$1 != 9 { cnt[$1]++; val[$1, cnt[$1]] = $2 }
END {
  nclass = 0
  for (p = 0; p < nlab; p++) {
    if (!(p in cnt)) continue
    med[p] = median_of(p)
    if (reject0 && p == 0) {
      printf "note  %s class %s: invalid-key reject path, median %.3f ms/sample (excluded from ratio)\n", opname, label[p+1], med[p] / 1e6
      continue
    }
    if (opname == "aesgcm_open_tag" && p == 3) {
      printf "note  %s class equal: median %.3f ms/sample (decrypt runs only on valid tag by design; excluded from ratio, mismatch position is the constant-time question)\n", opname, med[p] / 1e6
      continue
    }
    cls[++nclass] = p
  }
  if (nclass < 2) {
    printf "ERROR %s: fewer than 2 classes timed\n", opname
    printf "%s 0 ERROR\n", opname >> results
    exit 11
  }
  lo = cls[1]; hi = cls[1]
  for (c = 2; c <= nclass; c++) {
    if (med[cls[c]] < med[lo]) lo = cls[c]
    if (med[cls[c]] > med[hi]) hi = cls[c]
  }
  ratio = med[hi] / med[lo]
  tmax = 0; tpair = ""
  for (a = 1; a <= nclass; a++) for (b = a + 1; b <= nclass; b++) {
    t = welch_t(cls[a], cls[b])
    if ((t < 0 ? -t : t) > (tmax < 0 ? -tmax : tmax)) {
      tmax = t; tpair = label[cls[a]+1] " vs " label[cls[b]+1]
    }
  }
  at = (tmax < 0 ? -tmax : tmax)
  if (opname == "sha384_control") verdict = "CONTROL"
  else if (ratio >= ratiothr && at >= tthr) verdict = "LEAK"
  else if (ratio >= wratio && at >= wt) verdict = "WARN"
  else if (ratio >= ratiothr) verdict = "WARN"
  else verdict = "PASS"
  if (verdict == "WARN" && controlratio > 0 && ratio <= controlratio * 1.1) verdict = "INCONCLUSIVE"
  printf "%-7s %-16s reps=%-6d n=%-3d ratio=%.3f (%s/%s) t=%+.1f [%s]\n", verdict, opname, reps, samples, ratio, label[hi+1], label[lo+1], tmax, tpair
  detail = ""
  for (p = 0; p < nlab; p++) if (p in cnt) detail = detail sprintf("%s%s=%.2fms", (detail == "" ? "" : " "), label[p+1], med[p] / 1e6)
  printf "        medians: %s\n", detail
  printf "%s %.6f %s\n", opname, ratio, verdict >> results
  printf "%s{\"op\":\"%s\",\"reps\":%d,\"samples\":%d,\"ratio\":%.6f,\"welch_t_log\":%.3f,\"verdict\":\"%s\",\"medians_ms\":{", (jsonfirst ? "" : ","), opname, reps, samples, ratio, tmax, verdict >> jsonfrag
  first = 1
  for (p = 0; p < nlab; p++) if (p in cnt) {
    printf "%s\"%s\":%.4f", (first ? "" : ","), label[p+1], med[p] / 1e6 >> jsonfrag
    first = 0
  }
  printf "}}" >> jsonfrag
  if (verdict == "LEAK") exit 10
}
AWK_EOF
  run_probe() { # op reps samples mask outfile -> 0 ok, 1 harness error
    if [ -n "$PIN" ]; then
      $TO taskset -c "$PIN" "$PROBE" "$1" "$2" "$3" "$4" > "$5" 2> "$TMP/probe.err"
    else
      $TO "$PROBE" "$1" "$2" "$3" "$4" > "$5" 2> "$TMP/probe.err"
    fi
    _rc=$?
    _bad=$(awk '$1 == 9 { print $2 }' "$5")
    if [ "$_rc" != 42 ] || [ "${_bad:-x}" != 0 ]; then
      echo "ERROR probe op $1 exit=$_rc bad=${_bad:-none} stderr=$(head -c 200 "$TMP/probe.err") (unexpected op result)"
      return 1
    fi
    return 0
  }
  JSONFIRST=1
  CONTROL_RATIO=0
  # name op default_reps labelset reject_zero_class
  while read -r name op reps labelset reject0; do
    case "$name" in ''|'#'*) continue ;; esac
    if [ -n "$OPS" ] && [ "$name" != sha384_control ]; then
      case ",$OPS," in *",$name,"*) ;; *) continue ;; esac
    fi
    if [ "$name" = ed25519_sign ] && [ "$ED_SKIP" = 1 ]; then
      echo "skip  $name: ed25519 source not found"
      continue
    fi
    n=$SAMPLES
    case "$name" in
      rsa_*) if [ -z "$SAMPLES_ARG" ] && [ -z "${CT_SAMPLES:-}" ]; then
               n=$((SAMPLES / 2)); [ "$n" -lt 3 ] && n=3
             fi ;;
    esac
    if [ "$labelset" = mismatch ]; then mask=15; refpat=3; else mask=31; refpat=4; fi
    use_reps=$reps
    if [ "$CALIBRATE" = 1 ] && [ "$reps" -gt 1 ]; then
      if run_probe "$op" "$reps" 3 "$mask" "$TMP/cal.out"; then
        _med=$(awk -v p="$refpat" '$1 == p { print $2 }' "$TMP/cal.out" | awk -f "$TMP/median.awk")
        use_reps=$(awk -v reps="$reps" -v target="$TARGET_MS" -v med="$_med" 'BEGIN {
          per = med / 1e6
          if (per <= 0) { print reps; exit }
          s = int(reps * target / per + 0.5)
          if (s < 1) s = 1
          if (s > 200000) s = 200000
          print s
        }')
      else
        HARNESS=1; continue
      fi
    fi
    if ! run_probe "$op" "$use_reps" "$n" "$mask" "$TMP/timing.out"; then
      HARNESS=1; continue
    fi
    awk -v opname="$name" -v labelset="$labelset" -v reject0="$reject0" \
        -v reps="$use_reps" -v samples="$n" \
        -v ratiothr="${CT_RATIO:-1.15}" -v tthr="${CT_T:-10}" \
        -v wratio="${CT_WARN_RATIO:-1.05}" -v wt="${CT_WARN_T:-5}" \
        -v results="$TMP/timing.results" -v jsonfrag="$TMP/timing.jsonfrag" \
        -v jsonfirst="$JSONFIRST" -v controlratio="$CONTROL_RATIO" \
        -f "$TMP/stats.awk" "$TMP/timing.out"
    _arc=$?
    JSONFIRST=0
    if [ "$name" = sha384_control ]; then
      CONTROL_RATIO=$(awk '$1 == "sha384_control" { print $2 }' "$TMP/timing.results")
      [ -n "$CONTROL_RATIO" ] || CONTROL_RATIO=0
    fi
    if [ "$_arc" = 10 ]; then STRICT_FAIL=1
    elif [ "$_arc" != 0 ]; then HARNESS=1; fi
  done <<'OPS_EOF'
sha384_control 16 1000 secret 0
ct_eq 0 20000 mismatch 0
eq_bytes 1 50000 mismatch 0
aes256gcm_seal 2 3 secret 0
chacha_seal 3 2000 secret 0
hmac384 4 100 secret 0
hkdf_label 5 50 secret 0
x25519_pub 6 10 secret 0
x448_pub 7 5 secret 0
ecdh_p256_pub 8 10 secret 0
ecdh_p384_pub 9 5 secret 0
ecdsa_p256_sign 10 5 secret 0
ecdsa_p384_sign 11 3 secret 0
rsa_pss_sign 12 1 secret 0
rsa_pkcs1_sign 13 1 secret 0
ed25519_sign 14 5 secret 0
aesgcm_open_tag 15 3 mismatch 0
OPS_EOF
  _control=$(awk '$1 == "sha384_control" { print $2 }' "$TMP/timing.results")
  if [ -n "$_control" ]; then
    echo "noise floor: sha384_control ratio=$_control (public input; op ratios near this are inconclusive)"
  fi
fi

echo "== summary =="
echo "audit findings (unallowlisted): $((AUDIT_HIGH + AUDIT_MED + AUDIT_INFO)) ($AUDIT_HIGH high, $AUDIT_MED med, $AUDIT_INFO info)"
_leaks=$(awk '$3 == "LEAK" { printf "%s%s", (n++ ? "," : ""), $1 }' "$TMP/timing.results")
_warns=$(awk '$3 == "WARN" { printf "%s%s", (n++ ? "," : ""), $1 }' "$TMP/timing.results")
echo "timing: LEAK=${_leaks:-none} WARN=${_warns:-none}"
if [ -n "$JSON" ]; then
  {
    printf '{"mode":"%s","audit":[' "$MODE"
    cat "$TMP/audit.jsonfrag"
    printf '],"timing":['
    cat "$TMP/timing.jsonfrag"
    printf '],"audit_counts":{"high":%d,"med":%d,"info":%d,"allowed":%d,"ok":%d}}\n' \
      "$AUDIT_HIGH" "$AUDIT_MED" "$AUDIT_INFO" "$AUDIT_ALLOWED" "$AUDIT_OK"
  } > "$JSON"
  echo "json written to $JSON"
fi
if [ "$HARNESS" = 1 ]; then
  echo "harness errors occurred (see ERROR lines above)"
  [ "$NEVER_FAIL" = 1 ] && exit 0
  exit 2
fi
if [ "$MODE" = strict ] && [ "$STRICT_FAIL" = 1 ]; then
  echo "STRICT: FAIL"
  [ "$NEVER_FAIL" = 1 ] && exit 0
  exit 1
fi
if [ "$MODE" = strict ]; then
  echo "STRICT: PASS"
else
  echo "REPORT: done"
fi
exit 0
