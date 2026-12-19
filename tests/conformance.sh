#!/bin/sh
# Pirbaba 1.0 conformance gate .
# Evidence, not claims: full suite (positive EN/BN/Banglish, reject +
# runtime-trap in both compilers, bootstrap stage2==stage3 asm+ELF,
# CLI/targets/LSP, bounded fuzz), then a deeper deterministic fuzz
# sweep, then release-surface consistency checks.
# Usage: sh tests/conformance.sh [fuzz-iterations] [fuzz-seed]
set -eu
cd "$(dirname "$0")/.."
ITERS=${1:-1500}
SEED=${2:-424242}

echo "== conformance: full suite =="
sh tests/run.sh

echo "== conformance: Polonius finite model checker  =="
sh tests/polonius.sh
echo "== conformance: borrow certificate checker =="
sh tests/borrow_cert.sh

echo "== conformance: deep fuzz ($ITERS iterations, seed $SEED) =="
sh tests/fuzz.sh "$ITERS" "$SEED"

echo "== conformance: release surface consistency =="
VERSION=$(cat VERSION)
fail=0
check() { # description, file, fixed-string
  if grep -qF "$3" "$2"; then echo "ok $1"
  else echo "FAIL $1: '$3' not in $2"; fail=1; fi
}
check "manifest version" pirbaba.toml "version = \"$VERSION\""
check "spec names current version" LANGUAGE.md "v$VERSION"
check "stability names current version" STABILITY.md "current: $VERSION"
check "readme names current version" README.md "pirbaba $VERSION"
check "spec has freeze-gap section" LANGUAGE.md "## 12. Known freeze gaps"
check "stability has 1.0 gate" STABILITY.md "## 1.0 gate"
check "gate audit present" GATE_1_0.md "NOT_READY"
# Spec/stability/gate docs must ship in the release tarball.
check "release ships LANGUAGE.md" scripts/release.sh "LANGUAGE.md"
check "release ships STABILITY.md" scripts/release.sh "STABILITY.md"
check "release ships GATE_1_0.md" scripts/release.sh "GATE_1_0.md"
check "soundness model present" SOUNDNESS.md "not a machine-checked proof"
check "finite model checker documented" SOUNDNESS.md "machine-checked finite model"
check "finite model checker in spec" LANGUAGE.md "polonius"
check "finite model checker in gate" GATE_1_0.md "finite model checker"
check "release ships SOUNDNESS.md" scripts/release.sh "SOUNDNESS.md"
[ "$fail" = 0 ] || { echo "== conformance FAILED (surface) =="; exit 1; }
echo "== conformance passed (suite + deep fuzz + surface) =="
echo "NOTE: passing conformance is not a 1.0 claim; see GATE_1_0.md."
