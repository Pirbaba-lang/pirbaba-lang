#!/bin/sh
# Build single-binary pirbaba, package tar.gz + SHA256SUMS. No tag created.
set -eu
cd "$(dirname "$0")/.."
VERSION=$(cat VERSION)
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
sh scripts/build-seed.sh "$TMP/pirbabac"
"$TMP/pirbabac" compiler/main.prr "$TMP/stage1.s"
as "$TMP/stage1.s" -o "$TMP/stage1.o"
ld "$TMP/stage1.o" -o "$TMP/pirbaba"
# self-host check: pirbaba compiles itself, stage2 == stage3
"$TMP/pirbaba" compiler/main.prr "$TMP/pirbaba2"
"$TMP/pirbaba2" compiler/main.prr "$TMP/pirbaba3"
cmp "$TMP/pirbaba2" "$TMP/pirbaba3"
mkdir -p dist "dist/pirbaba-$VERSION"
cp "$TMP/pirbaba" "dist/pirbaba-$VERSION/pirbaba"
cp -r std examples completions README.md BENCH.md CHARTER.md LANGUAGE.md STABILITY.md GATE_1_0.md SOUNDNESS.md VERSION pirbaba.toml "dist/pirbaba-$VERSION/"
tar -czf "dist/pirbaba-$VERSION-linux-x86_64.tar.gz" -C dist "pirbaba-$VERSION"
rm -rf "dist/pirbaba-$VERSION"
cd dist
sha256sum "pirbaba-$VERSION-linux-x86_64.tar.gz" > SHA256SUMS
sha256sum -c SHA256SUMS
echo "release artifact: dist/pirbaba-$VERSION-linux-x86_64.tar.gz"
cat SHA256SUMS
