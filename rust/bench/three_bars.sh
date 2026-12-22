#!/bin/sh
# Three bars, measured (owner charter): fast as C, memory-safe as
# Rust, compile fast as Go. Prints medians; claims nothing itself.
# Usage: three_bars.sh <rust-pirbaba-binary> [legacy-pirbaba-binary]
set -u
BIN=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
LEGACY=${2:-}
DIR=$(cd "$(dirname "$0")" && pwd)
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
now_ms() { python3 -c "import time; print(int(time.time()*1000))"; }
median5() { # median5 <label> <cmd...>
  label=$1; shift
  times=""
  i=0
  while [ $i -lt 5 ]; do
    t0=$(now_ms); "$@" >"$TMP/out.txt" 2>"$TMP/err.txt"; rc=$?; t1=$(now_ms)
    times="$times $((t1 - t0))"
    i=$((i + 1))
  done
  med=$(echo $times | tr ' ' '\n' | sort -n | sed -n 3p)
  echo "$label median_ms=$med runs_ms=[$times ] last_rc=$rc out=$(head -1 "$TMP/out.txt")"
}
echo "== bar 1: runtime speed (200M loop, median of 5) =="
"$BIN" build "$DIR/loop.prr" -o "$TMP/loop_rust" || { echo "rust build FAILED"; exit 1; }
cc -O2 -o "$TMP/loop_c" "$DIR/loop.c" || { echo "cc FAILED"; exit 1; }
median5 "runtime pirbaba-rust" "$TMP/loop_rust"
median5 "runtime c-gcc-O2    " "$TMP/loop_c"
if [ -n "$LEGACY" ]; then
  if "$LEGACY" build "$DIR/loop.prr" "$TMP/loop_legacy" --no-cache >"$TMP/err.txt" 2>&1 && [ -x "$TMP/loop_legacy" ]; then
    median5 "runtime pirbaba-asm " "$TMP/loop_legacy"
  else echo "runtime pirbaba-asm  build failed (see oracle limits)"; fi
fi
echo "== bar 2: memory safety (reject + trap, not a proof) =="
rej_pass=0; rej_total=0
for f in "$DIR"/../corpus/*reject*.prr; do
  rej_total=$((rej_total + 1))
  if "$BIN" check "$f" >/dev/null 2>&1; then echo "NOT-REJECTED $f"; else rej_pass=$((rej_pass + 1)); fi
done
echo "reject corpus: $rej_pass/$rej_total rejected at compile time"
"$BIN" build "$DIR/trap.prr" -o "$TMP/trap" >/dev/null 2>&1
"$TMP/trap" >/dev/null 2>&1; echo "overflow trap exit=$? (expect 101, no UB, no segfault)"
echo "compiler itself: Rust, unsafe block/fn/impl/trait hits in src: $(grep -rhE '\bunsafe[[:space:]]*(\{|fn[[:space:]]|impl[[:space:]]|trait[[:space:]]|extern[[:space:]])' "$DIR"/../src/*.rs | grep -vc '"unsafe') (zero-unsafe hard rule; #![forbid(unsafe_code)] + CI grep gate)"
echo "== bar 3: compile time (same loop program, median of 5) =="
median5 "compile pirbaba-rust (SSA backend)" "$BIN" build "$DIR/loop.prr" -o "$TMP/loop_rust2"
median5 "compile gcc -O2                    " cc -O2 -o "$TMP/loop_c2" "$DIR/loop.c"
if command -v go >/dev/null 2>&1; then
  cp "$DIR/loop.go" "$TMP/loop.go"
  median5 "compile go build                   " go build -o "$TMP/loop_go" "$TMP/loop.go"
  median5 "runtime go                         " "$TMP/loop_go"
else echo "compile go: go toolchain absent, unmeasured"; fi
if [ -n "$LEGACY" ]; then
  median5 "compile pirbaba-asm (--no-cache)   " "$LEGACY" build "$DIR/loop.prr" "$TMP/loop_legacy2" --no-cache
fi
