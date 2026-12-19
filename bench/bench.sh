#!/bin/sh
set -eu; cd "$(dirname "$0")/.."; TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
as asm/pirbabac.s -o "$TMP/p.o"; ld "$TMP/p.o" -o "$TMP/pirbabac"
median_us() { # cmd... runs 21x, prints median microseconds (process spawn included)
  i=0; : > "$TMP/times"
  while [ $i -lt 21 ]; do s=$(date +%s%N); "$@" >/dev/null 2>&1 || true; e=$(date +%s%N)
    echo $(( (e-s)/1000 )) >> "$TMP/times"; i=$((i+1)); done
  sort -n "$TMP/times" | sed -n 11p; }
ratios=""
for b in fib matrix sort primes stdlib threads async float; do
  "$TMP/pirbabac" bench/$b.prr "$TMP/$b.s"; as "$TMP/$b.s" -o "$TMP/$b.o"; ld "$TMP/$b.o" -o "$TMP/${b}_pir"
  gcc -O2 -pthread bench/$b.c -o "$TMP/${b}_c"
  set +e; "$TMP/${b}_pir"; rc=$?; set -e; [ "$rc" = 42 ] || { echo "$b pirbaba exit $rc"; exit 1; }
  set +e; "$TMP/${b}_c"; rc=$?; set -e; [ "$rc" = 42 ] || { echo "$b gcc exit $rc"; exit 1; }
  p=$(median_us "$TMP/${b}_pir"); c=$(median_us "$TMP/${b}_c")
  echo "run $b pirbaba us: $p"
  echo "run $b gcc-O2  us: $c"
  ratios="$ratios $(awk -v p="$p" -v c="$c" 'BEGIN{printf "%.4f", p/c}')"
  echo "compile $b pirbaba (pirbabac+as+ld) us: $(median_us sh -c "$TMP/pirbabac bench/$b.prr $TMP/x.s && as $TMP/x.s -o $TMP/x.o && ld $TMP/x.o -o $TMP/x")"
done
echo "ratios pir/gcc:$ratios"
echo "geomean ratio: $(echo $ratios | awk '{p=1; for(i=1;i<=NF;i++) p*=$i; printf "%.3f", p^(1/NF)}')"
echo "compile fib gcc -O2 us: $(median_us gcc -O2 bench/fib.c -o "$TMP/fc")"
"$TMP/pirbabac" stage1/pirbabac1.prr "$TMP/stage1.s"; as "$TMP/stage1.s" -o "$TMP/stage1.o"; ld "$TMP/stage1.o" -o "$TMP/pirbabac1"
echo "compile stage1 self (pirbabac1+as+ld) us: $(median_us sh -c "$TMP/pirbabac1 stage1/pirbabac1.prr $TMP/x.s --no-cache && as $TMP/x.s -o $TMP/x.o && ld $TMP/x.o -o $TMP/x")"
echo "compile fib single-binary (pirbabac1 ELF, no as/ld) us: $(median_us sh -c "$TMP/pirbabac1 bench/fib.prr $TMP/x --no-cache")"
echo "compile stage1 self single-binary (pirbabac1 ELF, no as/ld) us: $(median_us sh -c "$TMP/pirbabac1 stage1/pirbabac1.prr $TMP/x --no-cache")"
"$TMP/pirbabac1" bench/fib.prr "$TMP/fib_elf"; "$TMP/pirbabac1" stage1/pirbabac1.prr "$TMP/pirbaba"
ls -l "$TMP/fib_elf" "$TMP/pirbaba" | awk '{print $5, $9}' 
ratios1=""
for b in fib matrix sort primes stdlib threads async float; do
  "$TMP/pirbabac1" bench/$b.prr "$TMP/${b}1.s"; as "$TMP/${b}1.s" -o "$TMP/${b}1.o"; ld "$TMP/${b}1.o" -o "$TMP/${b}_stage1"
  set +e; "$TMP/${b}_stage1"; rc=$?; set -e; [ "$rc" = 42 ] || { echo "$b stage1 exit $rc"; exit 1; }
  p1=$(median_us "$TMP/${b}_stage1")
  echo "run $b stage1-codegen us: $p1"
  ratios1="$ratios1 $(awk -v p="$p1" -v c="$(median_us "$TMP/${b}_c")" 'BEGIN{printf "%.4f", p/c}')"
done
echo "ratios stage1/gcc:$ratios1"
echo "geomean stage1 ratio: $(echo $ratios1 | awk '{p=1; for(i=1;i<=NF;i++) p*=$i; printf "%.3f", p^(1/NF)}')"
ls -l "$TMP/pirbabac" "$TMP/pirbabac1" "$TMP/fib_pir" "$TMP/fib_c" | awk '{print $5, $9}'
