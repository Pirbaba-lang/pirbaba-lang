#!/bin/sh
# Suite-port gate measurement: run the legacy suite cases
# (tests/cases/*.prr, expect exit 42) through the Rust compiler.
# Report-only until parity: prints pass/total and every failure
# (so regressions can be diffed between runs).
# Usage: suite_port.sh <rust-pirbaba-binary> <repo-root>
set -u
BIN=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
ROOT=$2
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
pass=0; total=0; shown=0
for f in "$ROOT"/tests/cases/*.prr; do
  case "$f" in *ffi_*|*dl_*) continue;; esac
  total=$((total + 1))
  if timeout 20 "$BIN" build "$f" -o "$TMP/prog" >"$TMP/b.out" 2>"$TMP/b.err"; then
    timeout 5 "$TMP/prog" >"$TMP/r.out" 2>"$TMP/r.err"; rc=$?
    if [ "$rc" = 42 ]; then pass=$((pass + 1)); continue; fi
    reason="exit=$rc"
  else reason="build: $(head -1 "$TMP/b.err")"; fi
  echo "FAIL $f $reason"; shown=$((shown + 1))
done
echo "SUITE-PORT rust compiler on legacy cases: $pass/$total exit-42"
