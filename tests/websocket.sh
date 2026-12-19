#!/bin/sh
# WebSocket client tests: offline cases + live node fixture
# (plain ws, wss with explicit CA, reconnect with backoff),
# both compilers (seed asm + stage1 single binary), and the
# stage2 == stage3 self-host check. Expect exit 42 everywhere.
set -eu
cd "$(dirname "$0")/.."
TMP=$(mktemp -d)
SRV=""
cleanup() {
  if [ -n "$SRV" ]; then kill "$SRV" 2>/dev/null || true; fi
  rm -rf "$TMP"
}
trap cleanup EXIT
pass=0; fail=0
ok() { pass=$((pass+1)); echo "ok $1"; }
bad() { fail=$((fail+1)); echo "FAIL $1"; }

sh scripts/build-seed.sh "$TMP/pirbabac"
"$TMP/pirbabac" compiler/main.prr "$TMP/stage1.s"
as "$TMP/stage1.s" -o "$TMP/stage1.o"
ld "$TMP/stage1.o" -o "$TMP/pirbabac1"
env -i "$TMP/pirbabac1" compiler/main.prr "$TMP/pirbaba"
ok "build seed + stage1 + single-binary pirbaba"

seed_build() { # src out
  "$TMP/pirbabac" "$1" "$TMP/out.s" && as "$TMP/out.s" -o "$TMP/out.o" \
    && ld "$TMP/out.o" -o "$2"
}
run42() { # label prog
  set +e; timeout 90 "$2" >/dev/null 2>&1; rc=$?; set -e
  if [ "$rc" = 42 ]; then ok "$1"; else bad "$1 exit=$rc"; fi
}

# ---- offline cases, both compilers ----
for lang in en bn banglish; do
  if seed_build "tests/cases/websocket_$lang.prr" "$TMP/off0"; then
    run42 "websocket offline $lang (seed)" "$TMP/off0"
  else bad "websocket offline $lang (seed) compile"; fi
  if env -i "$TMP/pirbaba" "tests/cases/websocket_$lang.prr" "$TMP/off1"; then
    run42 "websocket offline $lang (stage1 single)" "$TMP/off1"
  else bad "websocket offline $lang (stage1 single) compile"; fi
done

if ! command -v node >/dev/null 2>&1; then
  echo "ok websocket live skipped (no node)"
  echo "websocket: $pass passed, $fail failed"
  [ "$fail" = 0 ]
  exit 0
fi

start_server() { # portfile [key cert] [port]
  rm -f "$1"
  if [ $# -ge 3 ]; then
    node tests/websocket_server.js "$1" "$2" "$3" "${4:-0}" \
      >"$TMP/srv.log" 2>&1 &
  else
    node tests/websocket_server.js "$1" "" "" "${2:-0}" \
      >"$TMP/srv.log" 2>&1 &
  fi
  SRV=$!
  i=0
  while [ ! -f "$1" ] && [ "$i" -lt 100 ]; do sleep 0.1; i=$((i+1)); done
  PORT_OUT=$(cat "$1")
}
stop_server() {
  if [ -n "$SRV" ]; then kill "$SRV" 2>/dev/null || true; SRV=""; fi
  sleep 0.2
}
gen_client() { # template out url bad_url ca mode
  sed -e "s|__WS_URL__|$3|g" -e "s|__WS_BAD_URL__|$4|g" \
      -e "s|__WS_CA__|$5|g" -e "s|__WS_MODE__|$6|g" "$1" > "$2"
}
live_client() { # label template url bad_url ca mode
  gen_client "$2" "$TMP/client.prr" "$3" "$4" "$5" "$6"
  if seed_build "$TMP/client.prr" "$TMP/client0"; then
    run42 "$1 (seed)" "$TMP/client0"
  else bad "$1 (seed) compile"; fi
  if env -i "$TMP/pirbaba" "$TMP/client.prr" "$TMP/client1"; then
    run42 "$1 (stage1 single)" "$TMP/client1"
  else bad "$1 (stage1 single) compile"; fi
}

# ---- plain ws: echo/binary/fragment/ping-pong/big/close ----
start_server "$TMP/port"
PORT=$PORT_OUT
live_client "websocket ws en" tests/websocket_client_en.prr \
  "ws://127.0.0.1:$PORT/echo" "ws://127.0.0.1:$PORT/bad-accept" "" 0
live_client "websocket ws bn" tests/websocket_client_bn.prr \
  "ws://localhost:$PORT/echo" "" "" 0
live_client "websocket ws banglish" tests/websocket_client_banglish.prr \
  "ws://127.0.0.1:$PORT/echo" "" "" 0

# ---- reconnect: server down, comes up mid-backoff ----
stop_server
gen_client tests/websocket_client_en.prr "$TMP/recon.prr" \
  "ws://127.0.0.1:$PORT/echo" "" "" 1
if seed_build "$TMP/recon.prr" "$TMP/recon0"; then
  timeout 30 "$TMP/recon0" >/dev/null 2>&1 &
  RECON=$!
  sleep 0.6
  start_server "$TMP/port2" "$PORT"
  set +e; wait "$RECON"; rc=$?; set -e
  if [ "$rc" = 42 ]; then ok "websocket reconnect backoff (seed)"
  else bad "websocket reconnect backoff (seed) exit=$rc"; fi
else bad "websocket reconnect (seed) compile"; fi
stop_server

# ---- wss: explicit CA verifies, system CA must reject ----
if command -v openssl >/dev/null 2>&1; then
  openssl req -x509 -newkey rsa:2048 -keyout "$TMP/ws-key.pem" \
    -out "$TMP/ws-cert.pem" -days 2 -nodes -subj '/CN=localhost' \
    -addext 'subjectAltName=DNS:localhost' >/dev/null 2>&1
  start_server "$TMP/tport" "$TMP/ws-key.pem" "$TMP/ws-cert.pem"
  TPORT=$PORT_OUT
  live_client "websocket wss en" tests/websocket_client_en.prr \
    "wss://localhost:$TPORT/echo" "wss://localhost:$TPORT/bad-accept" \
    "$TMP/ws-cert.pem" 0
  stop_server
else
  echo "ok websocket wss skipped (no openssl)"
fi

# ---- self-host: stage2 == stage3 byte-identical ELF ----
if env -i "$TMP/pirbaba" compiler/main.prr "$TMP/pirbaba2" \
   && env -i "$TMP/pirbaba2" compiler/main.prr "$TMP/pirbaba3" \
   && cmp "$TMP/pirbaba2" "$TMP/pirbaba3"; then
  ok "bootstrap stage2 == stage3 ELF byte-identical"
else bad "bootstrap stage2/stage3"; fi

echo "websocket: $pass passed, $fail failed"
[ "$fail" = 0 ]
