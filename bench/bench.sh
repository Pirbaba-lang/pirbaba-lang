#!/bin/sh
set -eu; cd "$(dirname "$0")/.."; TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
as asm/pirbabac.s -o "$TMP/p.o"; ld "$TMP/p.o" -o "$TMP/pirbabac"
median_ms() { # cmd... runs 11x, prints median ms (process spawn included)
  i=0; : > "$TMP/times"
  while [ $i -lt 11 ]; do s=$(date +%s%N); "$@" >/dev/null 2>&1 || true; e=$(date +%s%N)
    echo $(( (e-s)/1000000 )) >> "$TMP/times"; i=$((i+1)); done
  sort -n "$TMP/times" | sed -n 6p; }
"$TMP/pirbabac" bench/fib.prr "$TMP/fib.s"; as "$TMP/fib.s" -o "$TMP/fib.o"; ld "$TMP/fib.o" -o "$TMP/fib_pir"
gcc -O2 bench/fib.c -o "$TMP/fib_c"
echo "run fib30 pirbaba ms: $(median_ms "$TMP/fib_pir")"
echo "run fib30 gcc-O2  ms: $(median_ms "$TMP/fib_c")"
echo "compile pirbaba (pirbabac+as+ld) ms: $(median_ms sh -c "$TMP/pirbabac bench/fib.prr $TMP/f.s && as $TMP/f.s -o $TMP/f.o && ld $TMP/f.o -o $TMP/f")"
echo "compile gcc -O2 ms: $(median_ms gcc -O2 bench/fib.c -o "$TMP/fc")"
ls -l "$TMP/pirbabac" "$TMP/fib_pir" "$TMP/fib_c" | awk '{print $5, $9}'
