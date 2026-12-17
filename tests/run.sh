#!/bin/sh
# Build stage0 from assembly, run every case, expect exit 42.
set -eu
cd "$(dirname "$0")/.."
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
as asm/pirbabac.s -o "$TMP/pirbabac.o"
ld "$TMP/pirbabac.o" -o "$TMP/pirbabac"
pass=0; fail=0
for f in examples/*.prr tests/cases/*.prr; do
  if "$TMP/pirbabac" "$f" "$TMP/out.s" && as "$TMP/out.s" -o "$TMP/out.o" && ld "$TMP/out.o" -o "$TMP/out"; then
    set +e; timeout 5 "$TMP/out"; rc=$?; set -e
    if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok $f"
    else fail=$((fail+1)); echo "FAIL $f exit=$rc"; fi
  else fail=$((fail+1)); echo "FAIL $f compile"; fi
done
echo "== $pass passed, $fail failed =="
[ "$fail" = 0 ]
