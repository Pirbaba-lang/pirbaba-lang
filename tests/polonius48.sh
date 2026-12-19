#!/bin/sh
# step48 slice A: Polonius finite model checker gate.
# Compiles tests/cases/polonius48_{en,bn,banglish}.prr with BOTH
# compilers (stage0 assembly seed, stage1 Pirbaba) and runs each:
# exit 42 means every exhaustive finite-model check passed
# (SOUNDNESS.md section 8). This checks the abstract rules only;
# it is not a proof of either compiler implementation.
# Negative control: shortening the S1 oracle path bound from 3
# to 2 must make the checker fail with code 1, proving the gate
# can actually go red.
set -eu
cd "$(dirname "$0")/.."
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
as asm/pirbabac.s -o "$TMP/pirbabac.o"
ld "$TMP/pirbabac.o" -o "$TMP/pirbabac"
"$TMP/pirbabac" stage1/pirbabac1.prr "$TMP/stage1.s"
as "$TMP/stage1.s" -o "$TMP/stage1.o"
ld "$TMP/stage1.o" -o "$TMP/pirbabac1"
for comp in pirbabac pirbabac1; do
  for lang in en bn banglish; do
    "$TMP/$comp" "tests/cases/polonius48_$lang.prr" "$TMP/pol.s"
    as "$TMP/pol.s" -o "$TMP/pol.o"
    ld "$TMP/pol.o" -o "$TMP/pol"
    set +e; timeout 10 "$TMP/pol"; rc=$?; set -e
    if [ "$rc" = 42 ]; then echo "ok polonius48 $comp $lang exit 42"
    else echo "FAIL polonius48 $comp $lang exit=$rc"; exit 1; fi
  done
done
sed 's/oracle_path_max_s1: i64 = 3/oracle_path_max_s1: i64 = 2/' \
  tests/cases/polonius48_en.prr > "$TMP/mutant.prr"
"$TMP/pirbabac" "$TMP/mutant.prr" "$TMP/mut.s"
as "$TMP/mut.s" -o "$TMP/mut.o"
ld "$TMP/mut.o" -o "$TMP/mut"
set +e; timeout 10 "$TMP/mut"; rc=$?; set -e
if [ "$rc" = 1 ]; then echo "ok polonius48 negative control (oracle bound 3->2) exit 1"
else echo "FAIL polonius48 negative control exit=$rc expected 1"; exit 1; fi
echo "== polonius48 finite model checker passed (both compilers, EN/BN/Banglish) =="
