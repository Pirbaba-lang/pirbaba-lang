#!/usr/bin/env bash
# build.sh <input.prr> <output-binary>
# Glue only: runs the asm compiler (pirbac), then as + ld with runtime.s.
set -eu

HERE="$(cd "$(dirname "$0")" && pwd)"
if [ "$#" -ne 2 ]; then
    echo "usage: asm/build.sh <input.prr> <output-binary>" >&2
    exit 2
fi
SRC="$1" OUT="$2"

"$HERE/pirbac" "$SRC" "${OUT}.s"
as "${OUT}.s" -o "${OUT}.o"
as "$HERE/../runtime.s" -o "$HERE/runtime.o"
ld "$HERE/runtime.o" "${OUT}.o" -o "$OUT"
echo "built $OUT"
