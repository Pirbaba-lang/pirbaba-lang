#!/bin/sh
# GAP58 compile-cache tests. Standalone (not wired into tests/run.sh;
# that file is shared, the integrator adds one line calling this).
#
# sh tests/gap58_compile_cache.sh
# PIRBABA_COMPILER=/path/to/pirbaba sh tests/gap58_compile_cache.sh
# PIRBABA_ROOT=/path/to/clean/tree sh tests/gap58_compile_cache.sh
#
# Without PIRBABA_COMPILER, builds the single binary from PIRBABA_ROOT
# (default: repo root) exactly like scripts/release.sh: stage0 from
# asm, stage1 from stage1/pirbabac1.prr, as+ld.
set -u
script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
root=${PIRBABA_ROOT:-$(CDPATH= cd -- "$script_dir/.." && pwd)}
wrapper=$script_dir/../scripts/compile-cache.sh
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT INT TERM

if [ -n "${PIRBABA_COMPILER:-}" ]; then
 compiler=$PIRBABA_COMPILER
else
 as "$root/asm/pirbabac.s" -o "$TMP/pirbabac.o" || exit 1
 ld "$TMP/pirbabac.o" -o "$TMP/pirbabac" || exit 1
 "$TMP/pirbabac" "$root/stage1/pirbabac1.prr" "$TMP/stage1.s" || exit 1
 as "$TMP/stage1.s" -o "$TMP/stage1.o" || exit 1
 ld "$TMP/stage1.o" -o "$TMP/pirbaba" || exit 1
 compiler=$TMP/pirbaba
fi
echo "compiler: $compiler"
"$compiler" version || exit 1

pass=0; fail=0
ok { pass=$((pass+1)); echo "ok $1"; }
bad { fail=$((fail+1)); echo "FAIL $1"; }
check { # $1 = label, rest = command
 label=$1; shift
 if "$@" >/dev/null 2>&1; then ok "$label"; else bad "$label"; fi
}
run42 { # $1 = binary; true if it exits 42
 "$1" >/dev/null 2>&1; [ $? = 42 ]
}
cache { # extra wrapper args...; stats line lands in $TMP/stats
 sh "$wrapper" --compiler "$compiler" --cache-dir "$CACHE" --stats "$@" \
 2>"$TMP/stats"
}
stat_is { grep -q "pirbaba-cache: $1" "$TMP/stats"; }

# ---- cold miss, warm hit, byte-identical, runs ----
CACHE=$TMP/cache1
cd "$root"
check "cold compile fib" cache examples/fib_en.prr "$TMP/fib1"
check "cold is a miss" stat_is miss
check "cold output exits 42" run42 "$TMP/fib1"
check "warm compile fib" cache examples/fib_en.prr "$TMP/fib2"
check "warm is a hit" stat_is hit
check "hit byte-identical to cold" cmp "$TMP/fib1" "$TMP/fib2"
check "hit output exits 42" run42 "$TMP/fib2"
"$compiler" examples/fib_en.prr "$TMP/fib_direct"
check "cached byte-identical to direct" cmp "$TMP/fib1" "$TMP/fib_direct"

# mtime-only change must still hit (content key, not timestamp)
touch examples/fib_en.prr 2>/dev/null || true
# (touch may fail on a read-only tree; the proj test below covers it
# on a writable copy either way)

# ---- std-importing program ----
CACHE=$TMP/cache2
check "cold compile std_en" cache examples/std_en.prr "$TMP/std1"
check "std cold is a miss" stat_is miss
check "warm compile std_en" cache examples/std_en.prr "$TMP/std2"
check "std warm is a hit" stat_is hit
check "std hit byte-identical" cmp "$TMP/std1" "$TMP/std2"
check "std output exits 42" run42 "$TMP/std2"

# ----.s output: suffix is part of the key, mode 644 ----
check "cold compile fib.s" cache examples/fib_en.prr "$TMP/fib.s"
check "fib.s is a miss (different suffix)" stat_is miss
check "warm compile fib.s" cache examples/fib_en.prr "$TMP/fib2.s"
check "fib.s warm is a hit" stat_is hit
check "fib.s byte-identical" cmp "$TMP/fib.s" "$TMP/fib2.s"
"$compiler" examples/fib_en.prr "$TMP/fib_direct.s"
check "fib.s identical to direct" cmp "$TMP/fib.s" "$TMP/fib_direct.s"

# ---- target output: wasm magic, cached separately ----
check "cold compile wasm" cache --target wasm examples/target_en.prr "$TMP/t1.wasm"
check "wasm cold is a miss" stat_is miss
check "warm compile wasm" cache --target wasm examples/target_en.prr "$TMP/t2.wasm"
check "wasm warm is a hit" stat_is hit
check "wasm byte-identical" cmp "$TMP/t1.wasm" "$TMP/t2.wasm"
magic=$(od -An -tx1 -N4 "$TMP/t1.wasm" | tr -d ' \n')
[ "$magic" = "0061736d" ] && ok "wasm magic bytes" || bad "wasm magic bytes ($magic)"

# ---- project: edit input / edit import / unrelated edit / touch ----
mkdir -p "$TMP/proj"
cat > "$TMP/proj/helper.prr" <<'EOF'
fn helper_val -> i64 { return 41; }
EOF
cat > "$TMP/proj/main.prr" <<'EOF'
use helper;
fn main -> i64 { return helper_val + 1; }
EOF
CACHE=$TMP/cache3
cd "$TMP/proj"
check "proj cold" cache main.prr "$TMP/proj_out1"
check "proj cold miss" stat_is miss
check "proj exits 42" run42 "$TMP/proj_out1"
touch main.prr helper.prr
check "proj after touch" cache main.prr "$TMP/proj_out2"
check "touch-only still hits" stat_is hit
sed -i 's/return 41/return 40/' helper.prr
check "proj after import edit" cache main.prr "$TMP/proj_out3"
check "import edit misses" stat_is miss
"$TMP/proj_out3" >/dev/null 2>&1; [ $? = 41 ] \
 && ok "import edit took effect (exit 41)" || bad "import edit took effect"
sed -i 's/return 40/return 41/' helper.prr
echo '// unrelated' > "$TMP/proj/unrelated.prr"
check "proj after unrelated.prr appears" cache main.prr "$TMP/proj_out4"
check "unrelated.prr conservatively misses" stat_is miss
check "proj warm again" cache main.prr "$TMP/proj_out5"
check "proj warm hits" stat_is hit
check "proj output exits 42 again" run42 "$TMP/proj_out5"

# ---- compiler failure: propagated, never cached, output untouched ----
cat > "$TMP/proj/broken.prr" <<'EOF'
fn main -> i64 { return nope; }
EOF
echo sentinel > "$TMP/broken_out"
cache broken.prr "$TMP/broken_out" 2>/dev/null; rc=$?
[ "$rc" -ne 0 ] && ok "broken source fails (rc=$rc)" || bad "broken source fails"
[ "$(cat "$TMP/broken_out")" = sentinel ] \
 && ok "failed compile leaves output untouched" \
 || bad "failed compile leaves output untouched"
cache broken.prr "$TMP/broken_out" 2>/dev/null
check "broken source misses again (failure not cached)" stat_is miss

# ---- fake compiler: compiler-content change invalidates ----
mkdir -p "$TMP/fakeproj"
echo 'fn main -> i64 { return 42; }' > "$TMP/fakeproj/m.prr"
cat > "$TMP/fakecc" <<'EOF'
#!/bin/sh
# last arg is the output path
for last; do:; done
printf 'fake-v1\n' > "$last"
EOF
chmod +x "$TMP/fakecc"
CACHE=$TMP/cache4
cd "$TMP/fakeproj"
sh "$wrapper" --compiler "$TMP/fakecc" --cache-dir "$CACHE" --stats \
 m.prr "$TMP/fake_out1" 2>"$TMP/stats"
check "fake cold miss" stat_is miss
sh "$wrapper" --compiler "$TMP/fakecc" --cache-dir "$CACHE" --stats \
 m.prr "$TMP/fake_out2" 2>"$TMP/stats"
check "fake warm hit" stat_is hit
sed -i 's/fake-v1/fake-v2/' "$TMP/fakecc"
sh "$wrapper" --compiler "$TMP/fakecc" --cache-dir "$CACHE" --stats \
 m.prr "$TMP/fake_out3" 2>"$TMP/stats"
check "compiler change misses" stat_is miss
[ "$(cat "$TMP/fake_out3")" = "fake-v2" ] \
 && ok "compiler change took effect" || bad "compiler change took effect"
# same compiler content at a different path still hits
cp "$TMP/fakecc" "$TMP/fakecc_copy"; chmod +x "$TMP/fakecc_copy"
sh "$wrapper" --compiler "$TMP/fakecc_copy" --cache-dir "$CACHE" --stats \
 m.prr "$TMP/fake_out4" 2>"$TMP/stats"
check "identical compiler copy hits" stat_is hit

# ---- corrupt entry: detected, evicted, recompiled correctly ----
CACHE=$TMP/cache5
cd "$root"
cache examples/fib_en.prr "$TMP/corrupt1"
entry=$(ls "$CACHE"/*.bin | head -n 1)
printf 'XXXX' | dd of="$entry" bs=1 seek=100 conv=notrunc 2>/dev/null
cache examples/fib_en.prr "$TMP/corrupt2"
check "corrupt entry detected" stat_is corrupt
check "recompiled after corruption exits 42" run42 "$TMP/corrupt2"
check "recompiled byte-identical to direct" cmp "$TMP/corrupt2" "$TMP/fib_direct"
cache examples/fib_en.prr "$TMP/corrupt3"
check "entry healthy again (hit)" stat_is hit

# ---- --no-cache bypass creates no entry ----
CACHE=$TMP/cache6
sh "$wrapper" --compiler "$compiler" --cache-dir "$CACHE" --stats \
 --no-cache examples/fib_en.prr "$TMP/bypass_out" 2>"$TMP/stats"
check "bypass reported" stat_is bypass
check "bypass output exits 42" run42 "$TMP/bypass_out"
[ ! -e "$CACHE" ] && ok "bypass created no cache dir" \
 || bad "bypass created no cache dir"

# ---- concurrent cold compiles of one key ----
CACHE=$TMP/cache7
pids=
i=1
while [ $i -le 8 ]; do
 sh "$wrapper" --compiler "$compiler" --cache-dir "$CACHE" \
 examples/std_en.prr "$TMP/conc$i" 2>/dev/null &
 pids="$pids $!"
 i=$((i+1))
done
conc_fail=0
for p in $pids; do wait "$p" || conc_fail=1; done
[ "$conc_fail" = 0 ] && ok "8 concurrent cold compiles succeed" \
 || bad "8 concurrent cold compiles succeed"
conc_same=1
i=2
while [ $i -le 8 ]; do cmp -s "$TMP/conc1" "$TMP/conc$i" || conc_same=0; i=$((i+1)); done
[ "$conc_same" = 1 ] && ok "concurrent outputs identical" \
 || bad "concurrent outputs identical"
check "concurrent output exits 42" run42 "$TMP/conc1"

# ---- --clear: marker-guarded ----
sh "$wrapper" --cache-dir "$CACHE" --clear >/dev/null 2>&1
[ ! -e "$CACHE" ] && ok "--clear removes cache" || bad "--clear removes cache"
mkdir -p "$TMP/notacache"; echo keep > "$TMP/notacache/file"
if sh "$wrapper" --cache-dir "$TMP/notacache" --clear >/dev/null 2>&1; then
 bad "--clear refuses unmarked dir"
else
 ok "--clear refuses unmarked dir"
fi
[ -f "$TMP/notacache/file" ] && ok "unmarked dir untouched" \
 || bad "unmarked dir untouched"

# ---- argument guards ----
if sh "$wrapper" --compiler "$compiler" examples/fib_en.prr out.prr 2>/dev/null; then
 bad "output.prr rejected"
else ok "output.prr rejected"; fi
if sh "$wrapper" --compiler "$compiler" examples/fib_en.prr "$TMP/nope/out" 2>/dev/null; then
 bad "missing output dir rejected"
else ok "missing output dir rejected"; fi

echo "gap58 compile-cache: $pass passed, $fail failed"
[ "$fail" = 0 ]
