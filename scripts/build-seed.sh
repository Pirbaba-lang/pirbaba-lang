#!/bin/sh
# Build the stage0 seed compiler from compiler/seed/*.s modules.
# Usage: sh scripts/build-seed.sh <output-binary>
set -eu
cd "$(dirname "$0")/.."
OUT=${1:?usage: build-seed.sh <output-binary>}
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
as -I compiler/seed compiler/seed/main.s -o "$TMP/seed.o"
ld "$TMP/seed.o" -o "$OUT"
