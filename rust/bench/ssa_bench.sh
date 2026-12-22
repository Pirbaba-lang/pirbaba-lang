#!/bin/sh
# SSA backend benchmark suite: paired Pirbaba/C programs in bench/ssa/,
# identical algorithms and iteration counts. For each pair: build the
# Pirbaba program with the default backend, build the C program with
# cc -O2, run each 5 times, verify stdout is identical, and report
# median runtimes plus ratio = c_ms / pirbaba_ms (>1: pirbaba faster).
# Ends with the geomean ratio and compile-time medians for one
# representative program (prime_count). Exits nonzero on any build
# failure, nonzero run exit, or stdout mismatch.
# Usage: sh bench/ssa_bench.sh <pirbaba-binary>
set -u
if [ $# -lt 1 ]; then
  echo "usage: sh bench/ssa_bench.sh <pirbaba-binary>" >&2
  exit 2
fi
BIN=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
DIR=$(cd "$(dirname "$0")" && pwd)
SSA="$DIR/ssa"
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT

# Monotonic-ish millisecond clock, three_bars.sh style: GNU date +%s%N
# when it really expands, else python3.
if [ -z "$(date +%s%N 2>/dev/null | tr -d '0-9')" ]; then
  now_ms() { echo $(( $(date +%s%N) / 1000000 )); }
else
  now_ms() { python3 -c "import time; print(int(time.time()*1000))"; }
fi

# run_median <stdout-file> <cmd...>: run cmd 5 times, stdout of the last
# run left in <stdout-file>, median wall ms in $MEDIAN. Fails hard on a
# nonzero exit.
run_median() {
  out=$1; shift
  times=""
  i=0
  while [ $i -lt 5 ]; do
    t0=$(now_ms); "$@" >"$out" 2>"$TMP/err.txt"; rc=$?; t1=$(now_ms)
    if [ $rc -ne 0 ]; then
      echo "FAIL: command exited $rc: $*" >&2
      cat "$TMP/err.txt" >&2
      exit 1
    fi
    times="$times $((t1 - t0))"
    i=$((i + 1))
  done
  MEDIAN=$(echo $times | tr ' ' '\n' | sort -n | sed -n 3p)
}

BENCHES="loop_mod fib collatz prime_count xorshift nested_loop gcd_loop tak"
ratios=""
echo "== SSA bench: runtime, median of 5 (ratio = c_ms/pirbaba_ms, >1 pirbaba faster) =="
printf '%-14s %12s %12s %8s  %s\n' bench pirbaba_ms c_ms ratio output
for name in $BENCHES; do
  if ! "$BIN" build "$SSA/$name.prr" -o "$TMP/$name.pirbaba" >"$TMP/out.txt" 2>"$TMP/err.txt"; then
    echo "FAIL: pirbaba build $name.prr" >&2; cat "$TMP/err.txt" >&2; exit 1
  fi
  if ! cc -O2 -o "$TMP/$name.c" "$SSA/$name.c" >"$TMP/out.txt" 2>"$TMP/err.txt"; then
    echo "FAIL: cc -O2 $name.c" >&2; cat "$TMP/err.txt" >&2; exit 1
  fi
  # Interleave pirbaba/C runs round by round (alternating
  # order) so runner drift hits both sides equally; the
  # reported numbers are still medians of 5.
  p_times=""; c_times=""; round=0
  while [ $round -lt 5 ]; do
    if [ $((round % 2)) -eq 0 ]; then
      t0=$(now_ms); "$TMP/$name.pirbaba" >"$TMP/$name.pirbaba.out" 2>"$TMP/err.txt"; rc=$?; t1=$(now_ms)
      [ $rc -eq 0 ] || { echo "FAIL: pirbaba $name exit $rc" >&2; cat "$TMP/err.txt" >&2; exit 1; }
      p_times="$p_times $((t1 - t0))"
      t0=$(now_ms); "$TMP/$name.c" >"$TMP/$name.c.out" 2>"$TMP/err.txt"; rc=$?; t1=$(now_ms)
      [ $rc -eq 0 ] || { echo "FAIL: c $name exit $rc" >&2; cat "$TMP/err.txt" >&2; exit 1; }
      c_times="$c_times $((t1 - t0))"
    else
      t0=$(now_ms); "$TMP/$name.c" >"$TMP/$name.c.out" 2>"$TMP/err.txt"; rc=$?; t1=$(now_ms)
      [ $rc -eq 0 ] || { echo "FAIL: c $name exit $rc" >&2; cat "$TMP/err.txt" >&2; exit 1; }
      c_times="$c_times $((t1 - t0))"
      t0=$(now_ms); "$TMP/$name.pirbaba" >"$TMP/$name.pirbaba.out" 2>"$TMP/err.txt"; rc=$?; t1=$(now_ms)
      [ $rc -eq 0 ] || { echo "FAIL: pirbaba $name exit $rc" >&2; cat "$TMP/err.txt" >&2; exit 1; }
      p_times="$p_times $((t1 - t0))"
    fi
    round=$((round + 1))
  done
  p_ms=$(echo $p_times | tr ' ' '\n' | sort -n | sed -n 3p)
  c_ms=$(echo $c_times | tr ' ' '\n' | sort -n | sed -n 3p)
  if ! cmp -s "$TMP/$name.pirbaba.out" "$TMP/$name.c.out"; then
    echo "FAIL: stdout mismatch on $name" >&2
    echo "  pirbaba: $(cat "$TMP/$name.pirbaba.out")" >&2
    echo "  c:       $(cat "$TMP/$name.c.out")" >&2
    exit 1
  fi
  ratio=$(awk -v c="$c_ms" -v p="$p_ms" 'BEGIN { if (p < 1) p = 1; printf "%.3f", c / p }')
  ratios="$ratios $ratio"
  printf '%-14s %12s %12s %8s  %s\n' "$name" "$p_ms" "$c_ms" "$ratio" "$(head -1 "$TMP/$name.c.out")"
done
geomean=$(echo $ratios | awk '{ s = 0; for (i = 1; i <= NF; i++) s += log($i); printf "%.3f", exp(s / NF) }')
echo "geomean ratio (c_ms/pirbaba_ms): $geomean"

echo "== SSA bench: compile time, median of 5 (representative: prime_count) =="
run_median "$TMP/compile.out" "$BIN" build "$SSA/prime_count.prr" -o "$TMP/prime_count.rebuild"
echo "compile pirbaba build prime_count.prr median_ms=$MEDIAN"
run_median "$TMP/compile.out" cc -O2 -o "$TMP/prime_count.crebuild" "$SSA/prime_count.c"
echo "compile cc -O2 prime_count.c          median_ms=$MEDIAN"
