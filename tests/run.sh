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
for f in tests/reject/*.prr; do
  if "$TMP/pirbabac" "$f" "$TMP/out.s" 2>"$TMP/err"; then
    fail=$((fail+1)); echo "FAIL $f compiled, expected reject"
  elif grep -q '^error at [0-9]*:[0-9]*' "$TMP/err" && grep -q '^EN: ' "$TMP/err" && grep -q '^BN: ' "$TMP/err" && grep -q '^Banglish: ' "$TMP/err"; then
    pass=$((pass+1)); echo "ok reject $f"
  else fail=$((fail+1)); echo "FAIL $f diagnostic"; cat "$TMP/err"; fi
done
for f in tests/runtime_fail/*.prr; do
  if "$TMP/pirbabac" "$f" "$TMP/out.s" && as "$TMP/out.s" -o "$TMP/out.o" && ld "$TMP/out.o" -o "$TMP/out"; then
    set +e; timeout 5 "$TMP/out"; rc=$?; set -e
    if [ "$rc" = 101 ]; then pass=$((pass+1)); echo "ok runtime-trap $f"
    else fail=$((fail+1)); echo "FAIL $f exit=$rc expected 101"; fi
  else fail=$((fail+1)); echo "FAIL $f compile"; fi
done
# ---- bootstrap: stage1 (Pirbaba) compiled by stage0 compiles itself ----
if "$TMP/pirbabac" stage1/pirbabac1.prr "$TMP/stage1.s" && as "$TMP/stage1.s" -o "$TMP/stage1.o" && ld "$TMP/stage1.o" -o "$TMP/pirbabac1"; then
  pass=$((pass+1)); echo "ok bootstrap stage1 builds"
else fail=$((fail+1)); echo "FAIL bootstrap stage1 build"; fi
for f in examples/fib_en.prr examples/fib_bn.prr examples/fib_banglish.prr \
         tests/cases/builtin_en.prr tests/cases/builtin_bn.prr tests/cases/builtin_banglish.prr \
         tests/cases/string_en.prr tests/cases/inline.prr tests/cases/inline_bn.prr tests/cases/array.prr tests/cases/borrow.prr tests/cases/shadow.prr; do
  if "$TMP/pirbabac1" "$f" "$TMP/o.s" && as "$TMP/o.s" -o "$TMP/o.o" && ld "$TMP/o.o" -o "$TMP/o"; then
    set +e; timeout 5 "$TMP/o" >/dev/null; rc=$?; set -e
    if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok stage1 $f"
    else fail=$((fail+1)); echo "FAIL stage1 $f exit=$rc"; fi
  else fail=$((fail+1)); echo "FAIL stage1 $f compile"; fi
done
if "$TMP/pirbabac1" stage1/pirbabac1.prr "$TMP/stage2.s" && as "$TMP/stage2.s" -o "$TMP/stage2.o" && ld "$TMP/stage2.o" -o "$TMP/pirbabac2" \
   && "$TMP/pirbabac2" stage1/pirbabac1.prr "$TMP/stage3.s" && cmp "$TMP/stage2.s" "$TMP/stage3.s"; then
  pass=$((pass+1)); echo "ok bootstrap stage2 == stage3 byte-identical"
else fail=$((fail+1)); echo "FAIL bootstrap stage2/stage3"; fi
echo "== $pass passed, $fail failed =="
[ "$fail" = 0 ]
