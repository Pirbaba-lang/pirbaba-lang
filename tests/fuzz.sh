#!/bin/sh
# Pirbaba compiler fuzz gate (step27).
# Feeds adversarial inputs to stage0, stage1 and the ARM64/Wasm subset
# backends. Oracle: every run must exit 0 (compiled) or 1 (clean
# diagnostic) within the timeout -- never a signal (segfault/abort),
# never a hang, never a runtime trap (101) inside the compiler itself.
# Timeout is wall-clock: 10s (step33) because shared-CPU throttling
# made a 0.3s-CPU compile take >2s wall; a real hang still trips it.
# If a compiler accepts an input, its emitted asm must assemble.
# Deterministic: same seed -> same cases. Usage:
#   sh tests/fuzz.sh [iterations] [seed]
# On failure the case is copied to ./fuzz-fail.prr for reproduction.
set -u
cd "$(dirname "$0")/.."
ITER=${1:-400}
SEED=${2:-20261218}
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
as asm/pirbabac.s -o "$TMP/p.o" && ld "$TMP/p.o" -o "$TMP/pirbabac" || exit 1
"$TMP/pirbabac" stage1/pirbabac1.prr "$TMP/s1.s" && as "$TMP/s1.s" -o "$TMP/s1.o" \
  && ld "$TMP/s1.o" -o "$TMP/pirbaba" || exit 1

runs=0; bad=0; accepted=0
check() { # file label
  for comp in pirbabac pirbaba; do
    runs=$((runs+1))
    timeout 10 "$TMP/$comp" "$1" "$TMP/out.s" >/dev/null 2>/dev/null; rc=$?
    case $rc in
      0) accepted=$((accepted+1))
         if ! as "$TMP/out.s" -o "$TMP/out.o" 2>/dev/null; then
           bad=$((bad+1)); echo "FUZZ FAIL $comp $2: accepted but asm does not assemble"
           cp "$1" ./fuzz-fail.prr; echo "  case saved to ./fuzz-fail.prr"
         fi ;;
      1) ;;
      *) bad=$((bad+1)); echo "FUZZ FAIL $comp $2: exit=$rc (signal/hang/trap)"
         cp "$1" ./fuzz-fail.prr; echo "  case saved to ./fuzz-fail.prr" ;;
    esac
  done
  # subset backends on every 4th case (label ends with digit divisible by 4
  # is overkill; caller sets CHECK_TARGET=1)
  if [ "${CHECK_TARGET:-0}" = 1 ]; then
    for tgt in wasm arm64; do
      runs=$((runs+1))
      timeout 10 "$TMP/pirbaba" --target "$tgt" "$1" "$TMP/out.bin" >/dev/null 2>/dev/null; rc=$?
      case $rc in
        0|1) ;;
        *) bad=$((bad+1)); echo "FUZZ FAIL target-$tgt $2: exit=$rc"
           cp "$1" ./fuzz-fail.prr; echo "  case saved to ./fuzz-fail.prr" ;;
      esac
    done
  fi
}

# ---- 1. structured adversarial cases (fixed) ----
gen() { # name awk-program
  awk "$2" > "$TMP/case.prr"; CHECK_TARGET=1 check "$TMP/case.prr" "structured:$1"
}
gen deep-paren 'BEGIN{printf "fn main() -> i64 { return "; for(i=0;i<10000;i++)printf "("; printf "42"; for(i=0;i<10000;i++)printf ")"; printf "; }"}'
gen deep-neg 'BEGIN{printf "fn main() -> i64 { return "; for(i=0;i<5000;i++)printf "-"; printf "42; }"}'
gen deep-not 'BEGIN{printf "fn main() -> i64 { return "; for(i=0;i<5000;i++)printf "!"; printf "true; }"}'
gen deep-if 'BEGIN{printf "fn main() -> i64 { "; for(i=0;i<5000;i++)printf "if true { "; printf "return 42;"; for(i=0;i<5000;i++)printf " }"; printf " return 0; }"}'
gen deep-while 'BEGIN{printf "fn main() -> i64 { "; for(i=0;i<5000;i++)printf "while false { "; printf "return 42;"; for(i=0;i<5000;i++)printf " }"; printf " return 0; }"}'
gen deep-some 'BEGIN{printf "fn main() -> i64 { let x: i64 = "; for(i=0;i<3000;i++)printf "Some("; printf "42"; for(i=0;i<3000;i++)printf ")"; printf "; return 42; }"}'
gen deep-call 'BEGIN{printf "fn f(x: i64) -> i64 { return x; } fn main() -> i64 { return "; for(i=0;i<2000;i++)printf "f("; printf "42"; for(i=0;i<2000;i++)printf ")"; printf "; }"}'
gen deep-type-ref 'BEGIN{printf "fn f(x: "; for(i=0;i<2000;i++)printf "&"; printf "i64) -> i64 { return 42; } fn main() -> i64 { return 42; }"}'
gen deep-generic 'BEGIN{printf "fn main() -> i64 { let x: "; for(i=0;i<500;i++)printf "Option<"; printf "i64"; for(i=0;i<500;i++)printf ">"; printf " = None; return 42; }"}'
gen deep-match 'BEGIN{printf "fn main() -> i64 { let x: Option<i64> = Some(42); "; for(i=0;i<500;i++)printf "match x { Some(v) => { "; printf "return v;"; for(i=0;i<500;i++)printf " } None => { return 1; } }"; printf " }"}'
gen huge-lit 'BEGIN{printf "fn main() -> i64 { return "; for(i=0;i<1000;i++)printf "9"; printf "; }"}'
gen huge-lit-arg 'BEGIN{printf "fn f(x: i64) -> i64 { return x; } fn main() -> i64 { return f("; for(i=0;i<100;i++)printf "9"; printf "); }"}'
gen huge-lit-index 'BEGIN{printf "fn main() -> i64 { let a: [i64; 2] = [42, 1]; return a["; for(i=0;i<100;i++)printf "9"; printf "]; }"}'
gen huge-array-size 'BEGIN{printf "fn main() -> i64 { let a: [i64; "; for(i=0;i<100;i++)printf "9"; printf "] = [0; 1]; return 42; }"}'
gen lit-max-plus1 'BEGIN{print "fn main() -> i64 { return 9223372036854775808; }"}'
gen many-fn 'BEGIN{for(i=0;i<2000;i++)printf "fn f%d() -> i64 { return %d; }\n",i,i; printf "fn main() -> i64 { return 42; }"}'
gen many-var 'BEGIN{printf "fn main() -> i64 { "; for(i=0;i<2000;i++)printf "let x%d: i64 = %d; ",i,i; printf "return 42; }"}'
gen many-field 'BEGIN{printf "struct S { "; for(i=0;i<500;i++)printf "f%d: i64, ",i; printf "} fn main() -> i64 { return 42; }"}'
gen many-arg 'BEGIN{printf "fn main() -> i64 { return f("; for(i=0;i<500;i++)printf "1,"; printf "1); }"}'
gen long-expr 'BEGIN{printf "fn main() -> i64 { return "; for(i=0;i<20000;i++)printf "1+"; printf "1; }"}'
gen huge-ident 'BEGIN{printf "fn "; for(i=0;i<5000;i++)printf "a"; printf "() -> i64 { return 42; } fn main() -> i64 { return 42; }"}'
gen huge-string 'BEGIN{printf "fn main() -> i64 { let s: &str = \""; for(i=0;i<100000;i++)printf "a"; printf "\"; return 42; }"}'
gen unterm-string 'BEGIN{printf "fn main() -> i64 { let s: &str = \"abc; return 42; }"}'
gen unterm-comment 'BEGIN{printf "fn main() -> i64 { /* comment return 42; }"}'
gen comment-nest 'BEGIN{printf "/*"; for(i=0;i<5000;i++)printf "/*"; printf "*/ fn main() -> i64 { return 42; }"}'
gen field-chain 'BEGIN{printf "struct P { x: i64 } fn main() -> i64 { let p: P = P { x: 42 }; return p"; for(i=0;i<5000;i++)printf ".x"; printf "; }"}'
gen elseif-chain 'BEGIN{printf "fn main() -> i64 { "; for(i=0;i<2000;i++)printf "if false { return 1; } else "; printf "{ return 42; } }"}'
gen big-const-positions 'BEGIN{print "fn f(x: i64) -> i64 { return x; } fn main() -> i64 { let mut x: i64 = 9223372036854775807; x = x - 9223372036854775800; if f(9223372036854775807) == 9223372036854775807 { return x + 35; } return 1; }"}'
printf '' > "$TMP/case.prr"; CHECK_TARGET=1 check "$TMP/case.prr" structured:empty
printf '\000\000\000' > "$TMP/case.prr"; CHECK_TARGET=1 check "$TMP/case.prr" structured:nul
printf '\377\376\200\201 fn main' > "$TMP/case.prr"; CHECK_TARGET=1 check "$TMP/case.prr" structured:bad-utf8
printf 'fn main() -> i64 { return 42; }\377\376' > "$TMP/case.prr"; CHECK_TARGET=1 check "$TMP/case.prr" structured:trailing-junk

# ---- 2+3. seeded token soup + seed-file mutations ----
# LCG state in shell for mutation choices; awk has its own for soup.
state=$SEED
rnd() { state=$(( (state * 1664525 + 1013904223) % 4294967296 )); R=$state; }
seeds="examples/fib_en.prr examples/fib_bn.prr examples/struct_en.prr examples/dyn_en.prr examples/generic_en.prr examples/std_en.prr examples/thread_en.prr tests/cases/trait_en.prr tests/cases/generics_en.prr stage1/pirbabac1.prr"
i=0
while [ $i -lt "$ITER" ]; do
  i=$((i+1))
  rnd; kind=$(( R % 3 ))
  if [ $kind = 0 ]; then
    # token soup
    awk -v seed=$((SEED + i)) 'BEGIN{
      st=seed;
      n=split("fn kaj কাজ let dhoro ধরো return ferot ফেরত if jodi যদি else nahole নাহলে while jotokkhon যতক্ষণ mut bodlano বদলানো struct kathamo কাঠামো enum talika তালিকা match milao মেলাও trait gun গুণ impl bastobayon বাস্তবায়ন unsafe onirapod অনিরাপদ dyn choloman চলমান main mul মূল i64 songkhya সংখ্যা bool bul বুল str lekha লেখা true sotto সত্য false mittha মিথ্যা Option bikolpo বিকল্প Some kichu কিছু None nei নেই Result folafol ফলাফল Ok thik ঠিক Err bhul ভুল defer sheshe_koro শেষে_করো mod module মডিউল use byabohar ব্যবহার x y z foo 42 0 1 9223372036854775807 99999999999999999999999 ৪২ ( ) { } [ ] ; , : -> => :: < > <= >= == != && || + - * / % ! & = += -= ? . \"hi\" /*c*/ //c", tok, " ");
      len=5 + (st % 160);
      for(k=0;k<len;k++){ st=(st*1664525+1013904223)%4294967296; printf "%s ", tok[1 + (st % n)]; if(k%17==16) printf "\n"; }
    }' > "$TMP/case.prr"
    label="soup:$i"
  else
    # mutation of a seed file: truncate, delete chunk, or flip a byte
    set -- $seeds; nseed=$#
    rnd; pick=$(( R % nseed + 1 )); eval "src=\${$pick}"
    size=$(wc -c < "$src"); size=$(echo $size)
    rnd; pos=$(( R % size ))
    rnd; mode=$(( R % 3 ))
    if [ $mode = 0 ]; then
      head -c "$pos" "$src" > "$TMP/case.prr"
    elif [ $mode = 1 ]; then
      { head -c "$pos" "$src"; rnd; tail -c +$((pos + 2 + R % 200)) "$src"; } > "$TMP/case.prr"
    else
      rnd; byte=$(( R % 256 ))
      { head -c "$pos" "$src"; printf "\\$(printf '%03o' "$byte")"; tail -c +$((pos + 2)) "$src"; } > "$TMP/case.prr"
    fi
    label="mutate:$i:$src@$pos"
  fi
  if [ $((i % 4)) = 0 ]; then CHECK_TARGET=1; else CHECK_TARGET=0; fi
  check "$TMP/case.prr" "$label"
done

echo "fuzz: $runs compiler runs, $accepted accepted, $bad bad (seed $SEED, iterations $ITER)"
[ "$bad" = 0 ]
