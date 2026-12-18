#!/bin/sh
# Build single-binary pirbaba, package tar.gz + SHA256SUMS. No tag created.
set -eu
cd "$(dirname "$0")/.."
VERSION=$(cat VERSION)
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
as asm/pirbabac.s -o "$TMP/pirbabac.o"
ld "$TMP/pirbabac.o" -o "$TMP/pirbabac"
"$TMP/pirbabac" stage1/pirbabac1.prr "$TMP/stage1.s"
as "$TMP/stage1.s" -o "$TMP/stage1.o"
ld "$TMP/stage1.o" -o "$TMP/pirbaba"
# self-host check: pirbaba compiles itself, stage2 == stage3
"$TMP/pirbaba" stage1/pirbabac1.prr "$TMP/pirbaba2"
"$TMP/pirbaba2" stage1/pirbabac1.prr "$TMP/pirbaba3"
cmp "$TMP/pirbaba2" "$TMP/pirbaba3"
mkdir -p dist "dist/pirbaba-$VERSION"
cp "$TMP/pirbaba" "dist/pirbaba-$VERSION/pirbaba"
cp -r std examples README.md BENCH.md CHARTER.md LANGUAGE.md STABILITY.md GATE_1_0.md SOUNDNESS.md VERSION pirbaba.toml "dist/pirbaba-$VERSION/"
tar -czf "dist/pirbaba-$VERSION-linux-x86_64.tar.gz" -C dist "pirbaba-$VERSION"
rm -rf "dist/pirbaba-$VERSION"
cd dist
sha256sum "pirbaba-$VERSION-linux-x86_64.tar.gz" > SHA256SUMS
sha256sum -c SHA256SUMS
echo "release artifact: dist/pirbaba-$VERSION-linux-x86_64.tar.gz"
cat SHA256SUMS
