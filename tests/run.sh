#!/bin/sh
# Build stage0 from assembly, run every case, expect exit 42.
set -eu
cd "$(dirname "$0")/.."
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
pass=0; fail=0
# g-slot registry: no unregistered/overlapping compiler state slots
# (SY1/C8 class; docs/G_SLOTS.md). Cheap, fail before building.
if sh tests/g_slots.sh --self-test; then pass=$((pass+1)); echo "ok g-slot registry"
else fail=$((fail+1)); echo "FAIL g-slot registry"; fi
sh scripts/build-seed.sh "$TMP/pirbabac"
for f in examples/*.prr tests/cases/*.prr; do
  case "$f" in tests/cases/ffi_*|tests/cases/dl_*) continue;; esac
  if "$TMP/pirbabac" "$f" "$TMP/out.s" && as "$TMP/out.s" -o "$TMP/out.o" && ld "$TMP/out.o" -o "$TMP/out"; then
    set +e; timeout 5 "$TMP/out"; rc=$?; set -e
    if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok $f"
    else fail=$((fail+1)); echo "FAIL $f exit=$rc"; fi
  else fail=$((fail+1)); echo "FAIL $f compile"; fi
done
# ---- bootstrap: stage1 (Pirbaba) compiled by stage0 compiles itself ----
if "$TMP/pirbabac" compiler/main.prr "$TMP/stage1.s" && as "$TMP/stage1.s" -o "$TMP/stage1.o" && ld "$TMP/stage1.o" -o "$TMP/pirbabac1"; then
  pass=$((pass+1)); echo "ok bootstrap stage1 builds"
else fail=$((fail+1)); echo "FAIL bootstrap stage1 build"; fi
# ---- safety: reject + runtime traps in BOTH stages ----
for comp in pirbabac pirbabac1; do
  for f in tests/reject/*.prr; do
    if "$TMP/$comp" "$f" "$TMP/out.s" 2>"$TMP/err"; then
      fail=$((fail+1)); echo "FAIL $comp $f compiled, expected reject"
    elif grep -Eq '^error at (.*:)?[0-9]+:[0-9]+' "$TMP/err" && grep -q '^EN: ' "$TMP/err" && grep -q '^BN: ' "$TMP/err" && grep -q '^Banglish: ' "$TMP/err"; then
      pass=$((pass+1)); echo "ok reject $comp $f"
    else fail=$((fail+1)); echo "FAIL $comp $f diagnostic"; cat "$TMP/err"; fi
  done
  for f in tests/runtime_fail/*.prr; do
    if "$TMP/$comp" "$f" "$TMP/out.s" && as "$TMP/out.s" -o "$TMP/out.o" && ld "$TMP/out.o" -o "$TMP/out"; then
      set +e; timeout 5 "$TMP/out" >/dev/null 2>&1; rc=$?; set -e
      if [ "$rc" = 101 ]; then pass=$((pass+1)); echo "ok runtime-trap $comp $f"
      else fail=$((fail+1)); echo "FAIL $comp $f exit=$rc expected 101"; fi
    else fail=$((fail+1)); echo "FAIL $comp $f compile"; fi
  done
done
# R9: diagnostics name the original module file:line:col + snippet
for comp in pirbabac pirbabac1; do
  if "$TMP/$comp" tests/cases/diagtest/main.prr "$TMP/out.s" 2>"$TMP/err"; then
    fail=$((fail+1)); echo "FAIL diag $comp compiled, expected reject"
  elif grep -q '^error at tests/cases/diagtest/helper.prr:2:20' "$TMP/err" && grep -q '^    let x: i64 = true;' "$TMP/err" && grep -q '\^' "$TMP/err"; then
    pass=$((pass+1)); echo "ok diag-file-line $comp"
  else fail=$((fail+1)); echo "FAIL diag $comp"; cat "$TMP/err"; fi
done
# CL52: a >1MB module file (pirbaba-clap lib.prr shape) builds and
# runs in BOTH compilers, trilingual entry spellings; past the
# 8000000-byte cap the diagnostic names file+size+limit, and the
# depth cap is its own diagnostic. Generated, not committed.
mkdir -p "$TMP/bigmod"
{ echo 'fn big_answer() -> i64 { return 42; }'
  i=0; while [ $i -lt 20000 ]; do
    echo '// padding comment line to exceed the old module cap xxxxx'
    i=$((i+1)); done; } > "$TMP/bigmod/big.prr"
printf 'mod big;\nfn main() -> i64 { return big_answer(); }\n' > "$TMP/bigmod/main_en.prr"
printf 'মডিউল big;\nকাজ মূল() -> সংখ্যা { ফেরত big_answer(); }\n' > "$TMP/bigmod/main_bn.prr"
printf 'module big;\nkaj mul() -> songkhya { ferot big_answer(); }\n' > "$TMP/bigmod/main_banglish.prr"
for comp in pirbabac pirbabac1; do
  for lang in en bn banglish; do
    if "$TMP/$comp" "$TMP/bigmod/main_$lang.prr" "$TMP/o.s" && as "$TMP/o.s" -o "$TMP/o.o" && ld "$TMP/o.o" -o "$TMP/o"; then
      set +e; timeout 5 "$TMP/o"; rc=$?; set -e
      if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok bigmod $comp $lang"
      else fail=$((fail+1)); echo "FAIL bigmod $comp $lang exit=$rc"; fi
    else fail=$((fail+1)); echo "FAIL bigmod $comp $lang compile"; fi
  done
done
{ echo 'fn big_answer() -> i64 { return 42; }'
  i=0; while [ $i -lt 150000 ]; do
    echo '// padding comment line to exceed the new module cap xxxxx'
    i=$((i+1)); done; } > "$TMP/bigmod/big.prr"
bigsz=$(wc -c < "$TMP/bigmod/big.prr" | tr -d ' ')
for comp in pirbabac pirbabac1; do
  if "$TMP/$comp" "$TMP/bigmod/main_en.prr" "$TMP/o.s" 2>"$TMP/err"; then
    fail=$((fail+1)); echo "FAIL bigmod-over $comp compiled, expected reject"
  elif grep -q "module too large: $TMP/bigmod/big.prr is $bigsz bytes (limit 8000000 bytes)" "$TMP/err" \
       && grep -q '^BN: ' "$TMP/err" && grep -q '^Banglish: ' "$TMP/err"; then
    pass=$((pass+1)); echo "ok bigmod-over $comp"
  else fail=$((fail+1)); echo "FAIL bigmod-over $comp diagnostic"; cat "$TMP/err"; fi
done
mkdir -p "$TMP/deepmod"
i=0; while [ $i -lt 20 ]; do
  printf 'mod d%s;\nfn f%s() -> i64 { return %s; }\n' $((i+1)) $i $i > "$TMP/deepmod/d$i.prr"
  i=$((i+1)); done
printf 'fn f20() -> i64 { return 20; }\n' > "$TMP/deepmod/d20.prr"
printf 'mod d0;\nfn main() -> i64 { return 42; }\n' > "$TMP/deepmod/main.prr"
for comp in pirbabac pirbabac1; do
  if "$TMP/$comp" "$TMP/deepmod/main.prr" "$TMP/o.s" 2>"$TMP/err"; then
    fail=$((fail+1)); echo "FAIL deepmod $comp compiled, expected reject"
  elif grep -q '^EN: module nested too deep (limit 16)$' "$TMP/err"; then
    pass=$((pass+1)); echo "ok deepmod $comp"
  else fail=$((fail+1)); echo "FAIL deepmod $comp diagnostic"; cat "$TMP/err"; fi
done
# HB1/HB3: inference failure names the turbofish remedy; the CL5
# composite-parameter limit is named at the parameter (both stages)
for comp in pirbabac pirbabac1; do
  if "$TMP/$comp" tests/reject/hb1_infer_turbofish.prr "$TMP/out.s" 2>"$TMP/err"; then
    fail=$((fail+1)); echo "FAIL hb1-infer $comp compiled, expected reject"
  elif grep -q 'add turbofish' "$TMP/err" && grep -q '^BN: ' "$TMP/err" && grep -q '^Banglish: ' "$TMP/err"; then
    pass=$((pass+1)); echo "ok hb1-infer-turbofish-diag $comp"
  else fail=$((fail+1)); echo "FAIL hb1-infer $comp diagnostic"; cat "$TMP/err"; fi
  for f in tests/reject/hb3_option_param.prr tests/reject/hb3_ref_option_param.prr; do
    if "$TMP/$comp" "$f" "$TMP/out.s" 2>"$TMP/err"; then
      fail=$((fail+1)); echo "FAIL hb3-cl5 $comp $f compiled, expected reject"
    elif grep -Eq '^error at tests/reject/hb3_[a-z_]+_param\.prr:[0-9]+:14' "$TMP/err" && grep -q 'composite parameter limit (CL5)' "$TMP/err" && grep -q '^BN: ' "$TMP/err" && grep -q '^Banglish: ' "$TMP/err"; then
      pass=$((pass+1)); echo "ok hb3-cl5-diag $comp $f"
    else fail=$((fail+1)); echo "FAIL hb3-cl5 $comp $f diagnostic"; cat "$TMP/err"; fi
  done
done
# CL53: consumer access to a package-private field names the package rule
for comp in pirbabac pirbabac1; do
  if "$TMP/$comp" tests/reject/pkg_consumer_en.prr "$TMP/out.s" 2>"$TMP/err"; then
    fail=$((fail+1)); echo "FAIL pkg-private $comp compiled, expected reject"
  elif grep -q '^EN: package-private field: only the defining package may access it' "$TMP/err" && grep -q '^BN: প্যাকেজ_গোপন ফিল্ড' "$TMP/err" && grep -q '^Banglish: package_gopon field' "$TMP/err"; then
    pass=$((pass+1)); echo "ok pkg-private-diag $comp"
  else fail=$((fail+1)); echo "FAIL pkg-private $comp diagnostic"; cat "$TMP/err"; fi
done
for f in examples/fib_en.prr examples/fib_bn.prr examples/fib_banglish.prr \
         tests/cases/builtin_en.prr tests/cases/builtin_bn.prr tests/cases/builtin_banglish.prr \
         tests/cases/string_en.prr tests/cases/inline.prr tests/cases/inline_bn.prr tests/cases/array.prr tests/cases/borrow.prr tests/cases/shadow.prr \
         tests/cases/unsafe_en.prr tests/cases/unsafe_bn.prr tests/cases/unsafe_banglish.prr tests/cases/cmov.prr tests/cases/bounds_redundant.prr tests/cases/divmod_guard.prr tests/cases/loop_rotate.prr tests/cases/inline_depth3.prr tests/cases/leaf_frameless.prr \
         examples/struct_en.prr examples/struct_bn.prr examples/struct_banglish.prr \
         tests/cases/option_result.prr tests/cases/option_bn.prr tests/cases/result_banglish.prr \
         tests/cases/match_wildcard.prr tests/cases/question_err.prr tests/cases/struct_assign.prr tests/cases/composite_more.prr \
         tests/cases/generics_en.prr tests/cases/generics_bn.prr tests/cases/generics_banglish.prr \
         tests/cases/nll_en.prr tests/cases/defer_en.prr tests/cases/move_en.prr tests/cases/lifetime_en.prr tests/cases/nll_defer_bn.prr tests/cases/nll_defer_banglish.prr \
         examples/std_en.prr examples/std_bn.prr examples/std_banglish.prr \
         tests/cases/trait_en.prr tests/cases/trait_bn.prr tests/cases/trait_banglish.prr \
         examples/thread_en.prr examples/thread_bn.prr examples/thread_banglish.prr \
         tests/cases/str_param_en.prr tests/cases/str_param_bn.prr tests/cases/str_param_banglish.prr \
         tests/cases/inline_marked_en.prr tests/cases/inline_marked_bn.prr tests/cases/inline_marked_banglish.prr tests/cases/generic_inline_en.prr tests/cases/generic_inline_bn.prr tests/cases/generic_inline_banglish.prr tests/cases/atomic_dead_en.prr tests/cases/magic_divmod.prr tests/cases/hot_inline.prr \
         tests/cases/modtest/main_en.prr tests/cases/modtest/main_bn.prr tests/cases/modtest/main_banglish.prr \
         examples/dyn_en.prr examples/dyn_bn.prr examples/dyn_banglish.prr \
         examples/generic_en.prr examples/generic_bn.prr examples/generic_banglish.prr \
         examples/async_en.prr examples/async_bn.prr examples/async_banglish.prr tests/cases/closure_capture.prr tests/cases/async_lazy.prr \
         tests/cases/break_continue_en.prr tests/cases/break_continue_bn.prr tests/cases/break_continue_banglish.prr tests/cases/net_en.prr tests/cases/net_bn.prr tests/cases/net_banglish.prr tests/cases/mutex_owner.prr tests/cases/bool_ref_en.prr tests/cases/bool_ref_bn.prr tests/cases/bool_ref_banglish.prr tests/cases/struct_return_en.prr tests/cases/struct_return_bn.prr tests/cases/struct_return_banglish.prr tests/cases/priv_en.prr tests/cases/priv_bn.prr tests/cases/priv_banglish.prr tests/cases/modtest/priv_main_en.prr tests/cases/pkgtest/main_en.prr tests/cases/pkgtest/main_bn.prr tests/cases/pkgtest/main_banglish.prr tests/cases/drop_en.prr tests/cases/drop_bn.prr tests/cases/drop_banglish.prr tests/cases/alloc_reuse_en.prr tests/cases/cfg_en.prr tests/cases/cfg_bn.prr tests/cases/cfg_banglish.prr tests/cases/float_en.prr tests/cases/float_bn.prr tests/cases/float_banglish.prr tests/cases/generic_traits_en.prr tests/cases/generic_traits_bn.prr tests/cases/generic_traits_banglish.prr tests/cases/float_xmm_en.prr tests/cases/float_xmm_bn.prr tests/cases/float_xmm_banglish.prr tests/cases/raw_ptr_en.prr tests/cases/raw_ptr_bn.prr tests/cases/raw_ptr_banglish.prr tests/cases/async_stackless_en.prr tests/cases/async_stackless_bn.prr tests/cases/async_stackless_banglish.prr tests/cases/borrow_cfg_en.prr tests/cases/borrow_cfg_bn.prr tests/cases/borrow_cfg_banglish.prr tests/cases/ident_len_inline.prr tests/cases/inline_shadow_en.prr tests/cases/inline_shadow_bn.prr tests/cases/inline_shadow_banglish.prr tests/cases/macros_const_en.prr tests/cases/macros_const_bn.prr tests/cases/macros_const_banglish.prr tests/cases/gat_hrtb_patterns_en.prr tests/cases/gat_hrtb_patterns_bn.prr tests/cases/gat_hrtb_patterns_banglish.prr tests/cases/modtest/rename_ns_en.prr tests/cases/modtest/rename_item_en.prr tests/cases/modtest/rename_bare_bn.prr tests/cases/modtest/rename_banglish.prr tests/cases/types_tuple_slice_en.prr tests/cases/types_tuple_slice_bn.prr tests/cases/types_tuple_slice_banglish.prr tests/cases/main_result_en.prr tests/cases/main_result_bn.prr tests/cases/main_result_banglish.prr tests/cases/iterator_en.prr tests/cases/iterator_bn.prr tests/cases/iterator_banglish.prr tests/cases/iterator_chain_en.prr tests/cases/iterator_chain_bn.prr tests/cases/iterator_chain_banglish.prr tests/cases/macro_hygiene_en.prr tests/cases/macro_hygiene_bn.prr tests/cases/macro_hygiene_banglish.prr tests/cases/safety_traits_en.prr tests/cases/safety_traits_bn.prr tests/cases/safety_traits_banglish.prr tests/cases/panic_en.prr tests/cases/panic_bn.prr tests/cases/panic_banglish.prr tests/cases/const_cmp_en.prr tests/cases/const_cmp_bn.prr tests/cases/const_cmp_banglish.prr tests/cases/async_cancel_select_en.prr tests/cases/async_cancel_select_bn.prr tests/cases/async_cancel_select_banglish.prr tests/cases/async_deep_cancel_en.prr tests/cases/async_deep_cancel_bn.prr tests/cases/async_deep_cancel_banglish.prr tests/cases/polonius_en.prr tests/cases/polonius_bn.prr tests/cases/polonius_banglish.prr tests/cases/codegen_speed_en.prr tests/cases/codegen_speed_bn.prr tests/cases/codegen_speed_banglish.prr tests/cases/codegen_speed_inline_en.prr tests/cases/codegen_speed_inline_bn.prr tests/cases/codegen_speed_inline_banglish.prr tests/cases/codegen_speed2_en.prr tests/cases/codegen_speed2_bn.prr tests/cases/codegen_speed2_banglish.prr tests/cases/tls_client_en.prr tests/cases/tls_client_bn.prr tests/cases/tls_client_banglish.prr tests/cases/crypto_en.prr tests/cases/x509_en.prr tests/cases/tls12_en.prr tests/cases/tls_options_en.prr tests/cases/tls_options_bn.prr tests/cases/tls_options_banglish.prr tests/cases/prlib_en.prr tests/cases/else_if_en.prr tests/cases/else_if_bn.prr tests/cases/else_if_banglish.prr tests/cases/json_en.prr tests/cases/json_bn.prr tests/cases/json_banglish.prr tests/cases/http_en.prr tests/cases/http_bn.prr tests/cases/http_banglish.prr tests/cases/sqlite_en.prr tests/cases/sqlite_bn.prr tests/cases/sqlite_banglish.prr tests/cases/array_large_en.prr tests/cases/array_large_bn.prr tests/cases/array_large_banglish.prr tests/cases/accum_mul_en.prr tests/cases/accum_mul_bn.prr tests/cases/accum_mul_banglish.prr tests/cases/frame_large_en.prr tests/cases/frame_large_bn.prr tests/cases/frame_large_banglish.prr tests/cases/cond_const_left_en.prr tests/cases/cond_const_left_bn.prr tests/cases/cond_const_left_banglish.prr tests/cases/bitwise_en.prr tests/cases/bitwise_bn.prr tests/cases/bitwise_banglish.prr tests/cases/fs_en.prr tests/cases/fs_bn.prr tests/cases/fs_banglish.prr tests/cases/regex_en.prr tests/cases/regex_bn.prr tests/cases/regex_banglish.prr tests/cases/static_en.prr tests/cases/static_bn.prr tests/cases/static_banglish.prr tests/cases/logic_and_or_en.prr tests/cases/logic_and_or_bn.prr tests/cases/logic_and_or_banglish.prr tests/cases/thread_share_en.prr tests/cases/thread_share_bn.prr tests/cases/thread_share_banglish.prr tests/cases/field_ref.prr tests/cases/env_term_proc_en.prr tests/cases/env_term_proc_bn.prr tests/cases/env_term_proc_banglish.prr tests/cases/unicode_en.prr tests/cases/unicode_bn.prr tests/cases/unicode_banglish.prr tests/cases/movq_slot_en.prr tests/cases/movq_slot_bn.prr tests/cases/movq_slot_banglish.prr tests/cases/reserved_names_en.prr tests/cases/reserved_names_bn.prr tests/cases/reserved_names_banglish.prr tests/cases/string_checked_en.prr tests/cases/string_checked_bn.prr tests/cases/string_checked_banglish.prr tests/cases/math_string_en.prr tests/cases/math_string_bn.prr tests/cases/math_string_banglish.prr tests/cases/string_escape_en.prr tests/cases/string_escape_bn.prr tests/cases/string_escape_banglish.prr tests/cases/cast_truncate_en.prr tests/cases/cast_truncate_bn.prr tests/cases/cast_truncate_banglish.prr tests/cases/option_string_en.prr tests/cases/option_string_bn.prr tests/cases/option_string_banglish.prr tests/cases/type_alias_en.prr tests/cases/type_alias_bn.prr tests/cases/type_alias_banglish.prr tests/cases/forward_ref_en.prr tests/cases/forward_ref_bn.prr tests/cases/forward_ref_banglish.prr tests/cases/cl_small_en.prr tests/cases/cl_small_bn.prr tests/cases/cl_small_banglish.prr tests/cases/stack_args_en.prr tests/cases/stack_args_bn.prr tests/cases/stack_args_banglish.prr tests/cases/fn_slice_en.prr tests/cases/fn_slice_bn.prr tests/cases/fn_slice_banglish.prr tests/cases/overload_en.prr tests/cases/overload_bn.prr tests/cases/overload_banglish.prr tests/cases/cl22_27_en.prr tests/cases/cl22_27_bn.prr tests/cases/cl22_27_banglish.prr tests/cases/u64_wrap_en.prr tests/cases/u64_wrap_bn.prr tests/cases/u64_wrap_banglish.prr tests/cases/memchr_simd_en.prr tests/cases/memchr_simd_bn.prr tests/cases/memchr_simd_banglish.prr tests/cases/bitcnt_en.prr tests/cases/bitcnt_bn.prr tests/cases/bitcnt_banglish.prr tests/cases/cl32_vec_f64_en.prr tests/cases/gui_problems_en.prr tests/cases/cl37_cwd_en.prr tests/cases/crypto_public_en.prr tests/cases/array_huge_en.prr tests/cases/array_huge_bn.prr tests/cases/array_huge_banglish.prr tests/cases/env_cache_en.prr tests/cases/process_exit_en.prr tests/cases/process_exit_bn.prr tests/cases/process_exit_banglish.prr tests/cases/alloc_bin_en.prr tests/cases/env_public_en.prr tests/cases/env_public_bn.prr tests/cases/env_public_banglish.prr tests/cases/thread_local_en.prr tests/cases/thread_local_bn.prr tests/cases/thread_local_banglish.prr tests/cases/cl45_47_en.prr tests/cases/cl45_47_bn.prr tests/cases/cl45_47_banglish.prr tests/cases/cl48_en.prr tests/cases/cl48_bn.prr tests/cases/cl48_banglish.prr tests/cases/ref1_3_en.prr tests/cases/ref1_3_bn.prr tests/cases/ref1_3_banglish.prr tests/cases/ref5_7_en.prr tests/cases/ref5_7_bn.prr tests/cases/ref5_7_banglish.prr tests/cases/sy1_en.prr tests/cases/sy1_bn.prr tests/cases/sy1_banglish.prr tests/cases/c8_en.prr tests/cases/c8_bn.prr tests/cases/c8_banglish.prr tests/cases/sy2_en.prr tests/cases/sy2_bn.prr tests/cases/sy2_banglish.prr tests/cases/cl49_en.prr tests/cases/cl49_bn.prr tests/cases/cl49_banglish.prr tests/cases/hb1_3_en.prr tests/cases/hb1_3_bn.prr tests/cases/hb1_3_banglish.prr tests/cases/hbtest/main_en.prr tests/cases/hbtest/main_bn.prr tests/cases/hbtest/main_banglish.prr ; do
  if "$TMP/pirbabac1" "$f" "$TMP/o.s" && as "$TMP/o.s" -o "$TMP/o.o" && ld "$TMP/o.o" -o "$TMP/o"; then
    set +e; timeout 5 "$TMP/o" >/dev/null; rc=$?; set -e
    if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok stage1 $f"
    else fail=$((fail+1)); echo "FAIL stage1 $f exit=$rc"; fi
  else fail=$((fail+1)); echo "FAIL stage1 $f compile"; fi
done
# ---- movq slot: no ambiguous bare `mov $imm,mem` (32-bit
# store, upper half garbage) in either compiler's output ----
for comp in pirbabac pirbabac1; do
  for f in tests/cases/movq_slot_en.prr tests/cases/dl_en.prr; do
    if "$TMP/$comp" "$f" "$TMP/o.s" 2>/dev/null && ! grep -Eq ' mov \$-?[0-9]+,[^%]' "$TMP/o.s"; then
      pass=$((pass+1)); echo "ok movq-slot $comp $f"
    else fail=$((fail+1)); echo "FAIL movq-slot $comp $f"; grep -En ' mov \$-?[0-9]+,[^%]' "$TMP/o.s" | head -3; fi
  done
done
# ---- R22: large fn count (generated, not committed) ----
# 9000 fns + use std; over-cap 16385 must fail with the located
# trilingual limit diagnostic, never a generic syntax error.
awk 'BEGIN { print "use std;"; for (i = 0; i < 9000; i++) printf "fn fn_%d(x: i64) -> i64 { if x > 0 && x < 100 { return x; } return 0; }\n", i; print "fn main() -> i64 { return fn_8999(42); }" }' > "$TMP/manyfns.prr"
awk 'BEGIN { for (i = 0; i < 16384; i++) printf "fn fn_%d(x: i64) -> i64 { return x; }\n", i; print "fn main() -> i64 { return 42; }" }' > "$TMP/toomanyfns.prr"
for comp in pirbabac pirbabac1; do
  if "$TMP/$comp" "$TMP/manyfns.prr" "$TMP/o.s" && as "$TMP/o.s" -o "$TMP/o.o" && ld "$TMP/o.o" -o "$TMP/o"; then
    set +e; timeout 5 "$TMP/o" >/dev/null; rc=$?; set -e
    if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok manyfns $comp"
    else fail=$((fail+1)); echo "FAIL manyfns $comp exit=$rc"; fi
  else fail=$((fail+1)); echo "FAIL manyfns $comp compile"; fi
  if "$TMP/$comp" "$TMP/toomanyfns.prr" "$TMP/o.s" 2> "$TMP/err"; then
    fail=$((fail+1)); echo "FAIL toomanyfns $comp compiled"
  elif grep -q '^EN: program too large' "$TMP/err" && grep -q '^BN: ' "$TMP/err" && grep -q '^Banglish: ' "$TMP/err"; then
    pass=$((pass+1)); echo "ok toomanyfns $comp limit diagnostic"
  else fail=$((fail+1)); echo "FAIL toomanyfns $comp diagnostic"; cat "$TMP/err"; fi
done
# ---- mod/use + std under stage0 too (modtest not in cases glob) ----
for f in tests/cases/modtest/main_en.prr tests/cases/modtest/main_bn.prr tests/cases/modtest/main_banglish.prr tests/cases/modtest/priv_main_en.prr tests/cases/pkgtest/main_en.prr tests/cases/pkgtest/main_bn.prr tests/cases/pkgtest/main_banglish.prr tests/cases/modtest/rename_ns_en.prr tests/cases/modtest/rename_item_en.prr tests/cases/modtest/rename_bare_bn.prr tests/cases/modtest/rename_banglish.prr tests/cases/hbtest/main_en.prr tests/cases/hbtest/main_bn.prr tests/cases/hbtest/main_banglish.prr; do
  if "$TMP/pirbabac" "$f" "$TMP/o.s" && as "$TMP/o.s" -o "$TMP/o.o" && ld "$TMP/o.o" -o "$TMP/o"; then
    set +e; timeout 5 "$TMP/o" >/dev/null; rc=$?; set -e
    if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok stage0 $f"
    else fail=$((fail+1)); echo "FAIL stage0 $f exit=$rc"; fi
  else fail=$((fail+1)); echo "FAIL stage0 $f compile"; fi
done
if "$TMP/pirbabac1" compiler/main.prr "$TMP/stage2.s" && as "$TMP/stage2.s" -o "$TMP/stage2.o" && ld "$TMP/stage2.o" -o "$TMP/pirbabac2" \
   && "$TMP/pirbabac2" compiler/main.prr "$TMP/stage3.s" && cmp "$TMP/stage2.s" "$TMP/stage3.s"; then
  pass=$((pass+1)); echo "ok bootstrap stage2 == stage3 byte-identical"
else fail=$((fail+1)); echo "FAIL bootstrap stage2/stage3"; fi
# ---- codegen guards: cmov, guarded idiv, rotation, frameless ----
"$TMP/pirbabac" bench/primes.prr "$TMP/g.s"
if grep -q 'cmove' "$TMP/g.s" && grep -q 'idiv %ecx' "$TMP/g.s" && grep -q 'jle .Lloop' "$TMP/g.s"; then
  pass=$((pass+1)); echo "ok guard stage0 primes cmov/guarded-idiv/rotation"
else fail=$((fail+1)); echo "FAIL guard stage0 primes codegen"; fi
"$TMP/pirbabac1" bench/primes.prr "$TMP/g.s"
if grep -q 'cmove' "$TMP/g.s" && grep -q 'idiv %ecx' "$TMP/g.s" && grep -q 'jle .Lloop' "$TMP/g.s"; then
  pass=$((pass+1)); echo "ok guard stage1 primes cmov/guarded-idiv/rotation"
else fail=$((fail+1)); echo "FAIL guard stage1 primes codegen"; fi
"$TMP/pirbabac1" bench/fib.prr "$TMP/g.s"
if sed -n '/^fn_fib:/,/^main:/p' "$TMP/g.s" | grep -q 'push %rbp'; then
  fail=$((fail+1)); echo "FAIL guard stage1 fib not frameless"
else pass=$((pass+1)); echo "ok guard stage1 fib frameless"; fi
"$TMP/pirbabac" tests/runtime_fail/divmod_zero.prr "$TMP/g.s" && as "$TMP/g.s" -o "$TMP/g.o" && ld "$TMP/g.o" -o "$TMP/g"
set +e; timeout 5 "$TMP/g" 2>/dev/null; rc=$?; set -e
if [ "$rc" = 101 ]; then pass=$((pass+1)); echo "ok guard divmod-by-zero traps (101, no SIGFPE)"
else fail=$((fail+1)); echo "FAIL guard divmod-by-zero exit=$rc"; fi
# ---- guard: redundant bounds checks eliminated in sort swap ----
"$TMP/pirbabac" bench/sort.prr "$TMP/g.s"
if [ "$(grep -c 'jae .Ltrap101' "$TMP/g.s")" = 2 ]; then
  pass=$((pass+1)); echo "ok guard stage0 sort redundant-bounds (2 checks left)"
else fail=$((fail+1)); echo "FAIL guard stage0 sort bounds count=$(grep -c 'jae .Ltrap101' "$TMP/g.s")"; fi
"$TMP/pirbabac1" bench/sort.prr "$TMP/g.s"
if [ "$(grep -c 'jae .Ltrap101' "$TMP/g.s")" = 4 ]; then
  pass=$((pass+1)); echo "ok guard stage1 sort redundant-bounds (4 checks left)"
else fail=$((fail+1)); echo "FAIL guard stage1 sort bounds count=$(grep -c 'jae .Ltrap101' "$TMP/g.s")"; fi
# ---- guard: provably-safe overflow checks elided in hot loops ----
for comp in pirbabac pirbabac1; do
  "$TMP/$comp" bench/matrix.prr "$TMP/g.s"
  if [ "$(grep -c 'jo .Ltrap101' "$TMP/g.s")" = 0 ]; then
    pass=$((pass+1)); echo "ok guard $comp matrix overflow-elided (0 jo)"
  else fail=$((fail+1)); echo "FAIL guard $comp matrix jo count=$(grep -c 'jo .Ltrap101' "$TMP/g.s")"; fi
  "$TMP/$comp" bench/sort.prr "$TMP/g.s"
  if [ "$(grep -c 'jo .Ltrap101' "$TMP/g.s")" = 2 ]; then
    pass=$((pass+1)); echo "ok guard $comp sort overflow-elided (2 cold jo left)"
  else fail=$((fail+1)); echo "FAIL guard $comp sort jo count=$(grep -c 'jo .Ltrap101' "$TMP/g.s")"; fi
done
# ---- guard: f64 locals xmm-resident, destination-directed, fused cmp ----
for comp in pirbabac pirbabac1; do
  "$TMP/$comp" bench/float.prr "$TMP/g.s"
  if grep -Eq 'mulsd %xmm[0-9]+,%xmm(8|9|1[0-5])' "$TMP/g.s" && grep -Eq 'addsd %xmm[0-9]+,%xmm(8|9|1[0-5])' "$TMP/g.s" && grep -q 'ucomisd' "$TMP/g.s" && ! grep -q 'seta %al' "$TMP/g.s"; then
    pass=$((pass+1)); echo "ok guard $comp float xmm-resident destination-directed fused-cmp"
  else fail=$((fail+1)); echo "FAIL guard $comp float xmm codegen"; fi
done
# ---- guard: stackless async state machine in both compilers ----
for comp in pirbabac pirbabac1; do
  "$TMP/$comp" tests/cases/async_stackless_en.prr "$TMP/g.s"
  if grep -q '\.Laresume_' "$TMP/g.s" && grep -q 'jne \.Laready_' "$TMP/g.s" && grep -q '\.Ladisp_' "$TMP/g.s"; then
    pass=$((pass+1)); echo "ok guard $comp stackless async resume/dispatch"
  else fail=$((fail+1)); echo "FAIL guard $comp stackless async codegen"; fi
done
# ---- single binary: own assembler/ELF, no as/ld ----
# pirbabac1 compiles .prr straight to ELF executable (output not .s)
         for f in examples/fib_en.prr examples/fib_bn.prr examples/fib_banglish.prr bench/fib.prr bench/matrix.prr bench/sort.prr bench/primes.prr tests/cases/string_en.prr tests/cases/option_result.prr tests/cases/generics_en.prr tests/cases/generics_bn.prr tests/cases/generics_banglish.prr tests/cases/nll_en.prr tests/cases/defer_en.prr tests/cases/move_en.prr tests/cases/lifetime_en.prr examples/std_en.prr examples/std_bn.prr examples/std_banglish.prr tests/cases/trait_en.prr tests/cases/trait_bn.prr tests/cases/trait_banglish.prr examples/thread_en.prr examples/thread_bn.prr examples/thread_banglish.prr examples/dyn_en.prr examples/dyn_bn.prr examples/dyn_banglish.prr examples/generic_en.prr examples/generic_bn.prr examples/generic_banglish.prr examples/async_en.prr examples/async_bn.prr examples/async_banglish.prr tests/cases/closure_capture.prr tests/cases/closure_capture_full_en.prr tests/cases/closure_capture_full_std_en.prr tests/cases/closure_capture_full_bn.prr tests/cases/closure_capture_full_banglish.prr tests/cases/async_lazy.prr bench/async.prr tests/cases/break_continue_en.prr tests/cases/break_continue_bn.prr tests/cases/break_continue_banglish.prr tests/cases/net_en.prr tests/cases/net_bn.prr tests/cases/net_banglish.prr tests/cases/net_en.prr tests/cases/net_bn.prr tests/cases/net_banglish.prr tests/cases/bool_ref_en.prr tests/cases/bool_ref_bn.prr tests/cases/bool_ref_banglish.prr tests/cases/struct_return_en.prr tests/cases/struct_return_bn.prr tests/cases/struct_return_banglish.prr tests/cases/priv_en.prr tests/cases/priv_bn.prr tests/cases/priv_banglish.prr tests/cases/modtest/priv_main_en.prr tests/cases/pkgtest/main_en.prr tests/cases/pkgtest/main_bn.prr tests/cases/pkgtest/main_banglish.prr tests/cases/drop_en.prr tests/cases/drop_bn.prr tests/cases/drop_banglish.prr tests/cases/alloc_reuse_en.prr tests/cases/cfg_en.prr tests/cases/cfg_bn.prr tests/cases/cfg_banglish.prr tests/cases/float_en.prr tests/cases/float_bn.prr tests/cases/float_banglish.prr tests/cases/generic_traits_en.prr tests/cases/generic_traits_bn.prr tests/cases/generic_traits_banglish.prr tests/cases/float_xmm_en.prr tests/cases/float_xmm_bn.prr tests/cases/float_xmm_banglish.prr tests/cases/raw_ptr_en.prr tests/cases/raw_ptr_bn.prr tests/cases/raw_ptr_banglish.prr tests/cases/async_stackless_en.prr tests/cases/async_stackless_bn.prr tests/cases/async_stackless_banglish.prr tests/cases/ident_len_inline.prr tests/cases/inline_shadow_en.prr tests/cases/inline_shadow_bn.prr tests/cases/inline_shadow_banglish.prr tests/cases/macros_const_en.prr tests/cases/macros_const_bn.prr tests/cases/macros_const_banglish.prr tests/cases/gat_hrtb_patterns_en.prr tests/cases/gat_hrtb_patterns_bn.prr tests/cases/gat_hrtb_patterns_banglish.prr tests/cases/modtest/rename_ns_en.prr tests/cases/modtest/rename_item_en.prr tests/cases/modtest/rename_bare_bn.prr tests/cases/modtest/rename_banglish.prr tests/cases/types_tuple_slice_en.prr tests/cases/types_tuple_slice_bn.prr tests/cases/types_tuple_slice_banglish.prr tests/cases/main_result_en.prr tests/cases/main_result_bn.prr tests/cases/main_result_banglish.prr tests/cases/iterator_en.prr tests/cases/iterator_bn.prr tests/cases/iterator_banglish.prr tests/cases/iterator_chain_en.prr tests/cases/iterator_chain_bn.prr tests/cases/iterator_chain_banglish.prr tests/cases/macro_hygiene_en.prr tests/cases/macro_hygiene_bn.prr tests/cases/macro_hygiene_banglish.prr tests/cases/safety_traits_en.prr tests/cases/safety_traits_bn.prr tests/cases/safety_traits_banglish.prr tests/cases/panic_en.prr tests/cases/panic_bn.prr tests/cases/panic_banglish.prr tests/cases/const_cmp_en.prr tests/cases/const_cmp_bn.prr tests/cases/const_cmp_banglish.prr tests/cases/async_cancel_select_en.prr tests/cases/async_cancel_select_bn.prr tests/cases/async_cancel_select_banglish.prr tests/cases/async_deep_cancel_en.prr tests/cases/async_deep_cancel_bn.prr tests/cases/async_deep_cancel_banglish.prr tests/cases/polonius_en.prr tests/cases/polonius_bn.prr tests/cases/polonius_banglish.prr tests/cases/tls_client_en.prr tests/cases/tls_client_bn.prr tests/cases/tls_client_banglish.prr tests/cases/crypto_en.prr tests/cases/x509_en.prr tests/cases/tls12_en.prr tests/cases/tls_options_en.prr tests/cases/tls_options_bn.prr tests/cases/tls_options_banglish.prr tests/cases/prlib_en.prr tests/cases/else_if_en.prr tests/cases/else_if_bn.prr tests/cases/else_if_banglish.prr tests/cases/json_en.prr tests/cases/json_bn.prr tests/cases/json_banglish.prr tests/cases/http_en.prr tests/cases/http_bn.prr tests/cases/http_banglish.prr tests/cases/sqlite_en.prr tests/cases/sqlite_bn.prr tests/cases/sqlite_banglish.prr; do
  if env -i "$TMP/pirbabac1" "$f" "$TMP/elf_out"; then
    set +e; timeout 5 "$TMP/elf_out" >/dev/null; rc=$?; set -e
    if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok single-binary $f"
    else fail=$((fail+1)); echo "FAIL single-binary $f exit=$rc"; fi
  else fail=$((fail+1)); echo "FAIL single-binary $f compile"; fi
done
# pirbaba (ELF built by pirbabac1) compiles itself; stage2 == stage3 ELF
if env -i "$TMP/pirbabac1" compiler/main.prr "$TMP/pirbaba" \
   && env -i "$TMP/pirbaba" compiler/main.prr "$TMP/pirbaba2" \
   && env -i "$TMP/pirbaba2" compiler/main.prr "$TMP/pirbaba3" \
   && cmp "$TMP/pirbaba2" "$TMP/pirbaba3"; then
  pass=$((pass+1)); echo "ok single-binary self-host stage2 == stage3 ELF byte-identical"
else fail=$((fail+1)); echo "FAIL single-binary self-host"; fi
if env -i "$TMP/pirbaba" examples/struct_bn.prr "$TMP/elf_out"; then
  set +e; timeout 5 "$TMP/elf_out" >/dev/null; rc=$?; set -e
  if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok single-binary pirbaba struct_bn"
  else fail=$((fail+1)); echo "FAIL single-binary pirbaba struct_bn exit=$rc"; fi
else fail=$((fail+1)); echo "FAIL single-binary pirbaba struct_bn compile"; fi
# ---- CLI: version/build/run/test/check/fmt + manifest ----
if "$TMP/pirbaba" version | grep -q '^pirbaba '; then pass=$((pass+1)); echo "ok cli version"
else fail=$((fail+1)); echo "FAIL cli version"; fi
mkdir -p "$TMP/proj"
cp examples/fib_en.prr "$TMP/proj/main.prr"
printf '[package]\nname = "fibapp"\nversion = "0.1.0"\nentry = "main.prr"\noutput = "fibapp"\n' > "$TMP/proj/pirbaba.toml"
if (cd "$TMP/proj" && "$TMP/pirbaba" build && test -x fibapp); then
  set +e; "$TMP/proj/fibapp"; rc=$?; set -e
  if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok cli build manifest"; else fail=$((fail+1)); echo "FAIL cli build exit=$rc"; fi
else fail=$((fail+1)); echo "FAIL cli build"; fi
set +e; (cd "$TMP/proj" && "$TMP/pirbaba" run >/dev/null); rc=$?; set -e
if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok cli run manifest"; else fail=$((fail+1)); echo "FAIL cli run exit=$rc"; fi
if (cd "$TMP/proj" && "$TMP/pirbaba" check >/dev/null); then pass=$((pass+1)); echo "ok cli check manifest"
else fail=$((fail+1)); echo "FAIL cli check"; fi
if (cd "$TMP/proj" && "$TMP/pirbaba" test main.prr >/dev/null); then pass=$((pass+1)); echo "ok cli test file"
else fail=$((fail+1)); echo "FAIL cli test"; fi
printf 'fn main() -> i64 { return 42; }   \n\n\n' > "$TMP/proj/f.prr"
set +e; "$TMP/pirbaba" fmt --check "$TMP/proj/f.prr" 2>/dev/null; rc=$?; set -e
if [ "$rc" = 1 ] && "$TMP/pirbaba" fmt --write "$TMP/proj/f.prr" && "$TMP/pirbaba" fmt --check "$TMP/proj/f.prr"; then
  pass=$((pass+1)); echo "ok cli fmt check/write"
else fail=$((fail+1)); echo "FAIL cli fmt"; fi
printf 'fn main() -> i64 {\nlet x: i64 = 1;\nif x == 1 {\nreturn 42; // } ignored\n}\nreturn 0;\n}\n' > "$TMP/proj/reindent.prr"
if "$TMP/pirbaba" fmt --write "$TMP/proj/reindent.prr" && "$TMP/pirbaba" fmt --check "$TMP/proj/reindent.prr" && grep -q '^    return 42;' "$TMP/proj/reindent.prr" && grep -q '^  }$' "$TMP/proj/reindent.prr"; then
  pass=$((pass+1)); echo "ok cli fmt reindent"
else fail=$((fail+1)); echo "FAIL cli fmt reindent"; cat "$TMP/proj/reindent.prr"; fi
if (cd examples/hello && "$TMP/pirbaba" build >/dev/null && ./hello >/dev/null; test $? = 42); then
  pass=$((pass+1)); echo "ok cli hello example"; rm -f examples/hello/hello
else fail=$((fail+1)); echo "FAIL cli hello"; rm -f examples/hello/hello; fi

# ---- CLI trilingual: Banglish + Bangla commands/messages ----
for spec in "shongskoron sahajjo banao chalao porikkha jachai sajao" "সংস্করণ সাহায্য বানাও চালাও পরীক্ষা যাচাই সাজাও"; do
  set -- $spec
  if "$TMP/pirbaba" "$1" | grep -q '^pirbaba ' && "$TMP/pirbaba" "$2" >/dev/null; then
    pass=$((pass+1)); echo "ok cli $1/$2"
  else fail=$((fail+1)); echo "FAIL cli $1/$2"; fi
  if (cd "$TMP/proj" && "$TMP/pirbaba" "$3" >/dev/null && test -x fibapp); then
    pass=$((pass+1)); echo "ok cli $3 build manifest"
  else fail=$((fail+1)); echo "FAIL cli $3"; fi
  set +e; (cd "$TMP/proj" && "$TMP/pirbaba" "$4" >/dev/null); rc=$?; set -e
  if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok cli $4 run manifest"; else fail=$((fail+1)); echo "FAIL cli $4 exit=$rc"; fi
  if (cd "$TMP/proj" && "$TMP/pirbaba" "$5" main.prr >/dev/null); then pass=$((pass+1)); echo "ok cli $5 test file"
  else fail=$((fail+1)); echo "FAIL cli $5"; fi
  if (cd "$TMP/proj" && "$TMP/pirbaba" "$6" >/dev/null); then pass=$((pass+1)); echo "ok cli $6 check manifest"
  else fail=$((fail+1)); echo "FAIL cli $6"; fi
  printf 'fn main() -> i64 { return 42; }   \n\n\n' > "$TMP/proj/f2.prr"
  if [ "$7" = "sajao" ]; then chk=--jachai; wrt=--lekho; else chk=--যাচাই; wrt=--লেখো; fi
  set +e; "$TMP/pirbaba" "$7" "$chk" "$TMP/proj/f2.prr" 2>/dev/null; rc=$?; set -e
  if [ "$rc" = 1 ] && "$TMP/pirbaba" "$7" "$wrt" "$TMP/proj/f2.prr" && "$TMP/pirbaba" "$7" "$chk" "$TMP/proj/f2.prr"; then
    pass=$((pass+1)); echo "ok cli $7 fmt check/write"
  else fail=$((fail+1)); echo "FAIL cli $7 fmt"; fi
done
if "$TMP/pirbaba" jachai examples/dyn_en.prr | grep -q 'jachai: thik ache' \
   && "$TMP/pirbaba" যাচাই examples/dyn_en.prr | grep -q 'যাচাই: ঠিক আছে' \
   && "$TMP/pirbaba" porikkha examples/dyn_en.prr | grep -q 'porikkha: thik ache (exit 42)' \
   && "$TMP/pirbaba" পরীক্ষা examples/dyn_en.prr | grep -q 'পরীক্ষা: ঠিক আছে (exit 42)'; then
  pass=$((pass+1)); echo "ok cli localized messages"
else fail=$((fail+1)); echo "FAIL cli localized messages"; fi

# ---- ARM64 + Wasm backends (subset, trilingual CLI) ----
for f in examples/target_en.prr examples/target_bn.prr examples/target_banglish.prr; do
  if "$TMP/pirbaba" --target wasm "$f" "$TMP/t.wasm" && [ "$(od -An -tx1 -N4 "$TMP/t.wasm" | tr -d ' \n')" = "0061736d" ]; then
    if command -v node >/dev/null 2>&1; then
      if node -e "const fs=require('fs');WebAssembly.instantiate(fs.readFileSync(process.argv[1])).then(r=>process.exit(r.instance.exports.main()===42n?0:1))" "$TMP/t.wasm"; then
        pass=$((pass+1)); echo "ok wasm $f main=42 (node)"
      else fail=$((fail+1)); echo "FAIL wasm $f run"; fi
    else pass=$((pass+1)); echo "ok wasm $f magic (no node)"; fi
  else fail=$((fail+1)); echo "FAIL wasm $f compile"; fi
  if "$TMP/pirbaba" --target arm64 "$f" "$TMP/t.s" && grep -q '_start:' "$TMP/t.s" && grep -q 'svc #0' "$TMP/t.s"; then
    if command -v clang >/dev/null 2>&1; then
      if clang --target=aarch64-linux-gnu -c "$TMP/t.s" -o "$TMP/t_arm.o" 2>/dev/null && [ "$(od -An -tu1 -j18 -N1 "$TMP/t_arm.o" | tr -d ' ')" = "183" ]; then
        pass=$((pass+1)); echo "ok arm64 $f clang-assembles e_machine=183"
      else fail=$((fail+1)); echo "FAIL arm64 $f assemble"; fi
    else pass=$((pass+1)); echo "ok arm64 $f asm text (no clang)"; fi
  else fail=$((fail+1)); echo "FAIL arm64 $f compile"; fi
done
printf 'fn main() -> i64 { let mut i: i64 = 0; let mut s: i64 = 0; while i < 100 { i += 1; if i %% 2 == 0 { continue; } if i > 9 { break; } s += i; } if s == 25 { return 42; } return 1; }\n' > "$TMP/loop.prr"
if "$TMP/pirbaba" banao --lokkho wasm "$TMP/loop.prr" "$TMP/loop.wasm" && "$TMP/pirbaba" বানাও --লক্ষ্য arm64 "$TMP/loop.prr" "$TMP/loop.s"; then
  if command -v node >/dev/null 2>&1; then
    if node -e "const fs=require('fs');WebAssembly.instantiate(fs.readFileSync(process.argv[1])).then(r=>process.exit(r.instance.exports.main()===42n?0:1))" "$TMP/loop.wasm"; then
      pass=$((pass+1)); echo "ok target trilingual CLI break/continue/compound wasm=42"
    else fail=$((fail+1)); echo "FAIL target loop wasm run"; fi
  else pass=$((pass+1)); echo "ok target trilingual CLI compile"; fi
else fail=$((fail+1)); echo "FAIL target trilingual CLI"; fi
set +e; "$TMP/pirbaba" --target riscv examples/target_en.prr "$TMP/t.out" 2>/dev/null; rc=$?; set -e
if [ "$rc" = 1 ]; then pass=$((pass+1)); echo "ok target unknown rejected"
else fail=$((fail+1)); echo "FAIL target unknown rc=$rc"; fi
# LC22/LC23: cfg target_env gnu|musl + aarch64 spelling, native
# --target-env selection (trilingual flag), subset cfg evaluated
# for the arm64 target (gnu env_val=1, musl env_val=2 in asm).
lc_env_ok=1
for f in en banglish bn; do
  "$TMP/pirbaba" build "tests/cases/lc_env_$f.prr" "$TMP/lc_env" --no-cache || lc_env_ok=0
  set +e; "$TMP/lc_env"; [ "$?" = 42 ] || lc_env_ok=0; set -e
  "$TMP/pirbaba" build "tests/cases/lc_env_$f.prr" "$TMP/lc_env" --target-env musl || lc_env_ok=0
  set +e; "$TMP/lc_env"; [ "$?" = 42 ] || lc_env_ok=0; set -e
  "$TMP/pirbaba" build --target arm64 "tests/target_cfg_$f.prr" "$TMP/lc_cfg.s" || lc_env_ok=0
  grep -q 'ldr x0, =40' "$TMP/lc_cfg.s" || lc_env_ok=0
  grep -q 'ldr x0, =1' "$TMP/lc_cfg.s" || lc_env_ok=0
  "$TMP/pirbaba" build --target arm64 "tests/target_cfg_$f.prr" "$TMP/lc_cfg.s" --target-env musl || lc_env_ok=0
  grep -q 'ldr x0, =2' "$TMP/lc_cfg.s" || lc_env_ok=0
done
"$TMP/pirbaba" build tests/cases/lc_env_banglish.prr "$TMP/lc_env" --lokkho-poribesh musl || lc_env_ok=0
set +e; "$TMP/lc_env"; [ "$?" = 42 ] || lc_env_ok=0; set -e
"$TMP/pirbaba" build tests/cases/lc_env_bn.prr "$TMP/lc_env" --লক্ষ্য-পরিবেশ musl || lc_env_ok=0
set +e; "$TMP/lc_env"; [ "$?" = 42 ] || lc_env_ok=0; set -e
set +e; "$TMP/pirbaba" build tests/cases/lc_env_en.prr "$TMP/lc_env" --target-env plan9 2>/dev/null; rc=$?; set -e
[ "$rc" = 1 ] || lc_env_ok=0
if [ "$lc_env_ok" = 1 ]; then pass=$((pass+1)); echo "ok LC22/LC23 cfg target_env/aarch64 native+arm64 subset trilingual"
else fail=$((fail+1)); echo "FAIL LC22/LC23 cfg target_env"; fi
# LC24: public raw syscall + SYS_* consts, trilingual, stage1.
lc_sys_ok=1
for f in en banglish bn; do
  "$TMP/pirbaba" build "tests/cases/lc_syscall_$f.prr" "$TMP/lc_sys" --no-cache || lc_sys_ok=0
  set +e; "$TMP/lc_sys"; [ "$?" = 42 ] || lc_sys_ok=0; set -e
done
if [ "$lc_sys_ok" = 1 ]; then pass=$((pass+1)); echo "ok LC24 raw syscall/SYS_* trilingual"
else fail=$((fail+1)); echo "FAIL LC24 raw syscall"; fi
# LC25: huge function names the variable cap (seed 240, stage1
# 1000), not a bare syntax error. Generated, not committed.
{ echo 'fn main() -> i64 {'
  i=0; while [ $i -lt 1005 ]; do echo "  let v$i: i64 = $i;"; i=$((i+1)); done
  echo '  return 42; }'; } > "$TMP/huge_fn.prr"
lc_huge_ok=1
set +e; "$TMP/pirbabac" "$TMP/huge_fn.prr" "$TMP/huge.s" 2>"$TMP/huge.err"; rc=$?; set -e
[ "$rc" = 1 ] || lc_huge_ok=0
grep -q 'at most 240 variables' "$TMP/huge.err" || lc_huge_ok=0
set +e; "$TMP/pirbabac1" "$TMP/huge_fn.prr" "$TMP/huge.s" 2>"$TMP/huge.err"; rc=$?; set -e
[ "$rc" = 1 ] || lc_huge_ok=0
grep -q 'at most 1000 variables' "$TMP/huge.err" || lc_huge_ok=0
grep -q '^BN: ' "$TMP/huge.err" || lc_huge_ok=0
grep -q '^Banglish: ' "$TMP/huge.err" || lc_huge_ok=0
if [ "$lc_huge_ok" = 1 ]; then pass=$((pass+1)); echo "ok LC25 huge-fn cap named seed=240 stage1=1000"
else fail=$((fail+1)); echo "FAIL LC25 huge-fn diagnostic"; cat "$TMP/huge.err"; fi
# LC27: 4-param fn value names the 3-parameter cap in both compilers.
lc_fncap_ok=1
for comp in pirbabac pirbabac1; do
  set +e; "$TMP/$comp" tests/reject/fn_value_arity_en.prr "$TMP/fncap.s" 2>"$TMP/fncap.err"; rc=$?; set -e
  [ "$rc" = 1 ] || lc_fncap_ok=0
  grep -q "at most 3 parameters" "$TMP/fncap.err" || lc_fncap_ok=0
  grep -q "^BN: " "$TMP/fncap.err" || lc_fncap_ok=0
done
if [ "$lc_fncap_ok" = 1 ]; then pass=$((pass+1)); echo "ok LC27 fn-value arity cap named both compilers"
else fail=$((fail+1)); echo "FAIL LC27 fn-value arity diagnostic"; cat "$TMP/fncap.err"; fi

# ---- Windows PE/COFF + macOS Mach-O (subset, header-verified) ----
for f in examples/target_en.prr examples/target_bn.prr examples/target_banglish.prr; do
  if "$TMP/pirbaba" --target windows "$f" "$TMP/t.exe" \
     && [ "$(od -An -tx1 -N2 "$TMP/t.exe" | tr -d ' \n')" = "4d5a" ] \
     && [ "$(od -An -tx1 -j128 -N4 "$TMP/t.exe" | tr -d ' \n')" = "50450000" ] \
     && [ "$(od -An -tx1 -j132 -N2 "$TMP/t.exe" | tr -d ' \n')" = "6486" ] \
     && [ "$(od -An -tx1 -j152 -N2 "$TMP/t.exe" | tr -d ' \n')" = "0b02" ] \
     && grep -aq 'kernel32.dll' "$TMP/t.exe" && grep -aq 'ExitProcess' "$TMP/t.exe"; then
    if command -v objdump >/dev/null 2>&1; then
      if objdump -x "$TMP/t.exe" 2>/dev/null | grep -q 'pei-x86-64' && objdump -p "$TMP/t.exe" 2>/dev/null | grep -q 'ExitProcess'; then
        pass=$((pass+1)); echo "ok windows $f PE32+ x86-64 import ExitProcess (objdump)"
      else fail=$((fail+1)); echo "FAIL windows $f objdump"; fi
    else pass=$((pass+1)); echo "ok windows $f PE32+ header (no objdump)"; fi
  else fail=$((fail+1)); echo "FAIL windows $f compile/header"; fi
  if "$TMP/pirbaba" --target macos "$f" "$TMP/t_macho" \
     && [ "$(od -An -tx1 -N4 "$TMP/t_macho" | tr -d ' \n')" = "cffaedfe" ] \
     && [ "$(od -An -tx1 -j4 -N4 "$TMP/t_macho" | tr -d ' \n')" = "07000001" ] \
     && [ "$(od -An -tx1 -j12 -N4 "$TMP/t_macho" | tr -d ' \n')" = "02000000" ] \
     && grep -aq '__TEXT' "$TMP/t_macho" && grep -aq '/usr/lib/dyld' "$TMP/t_macho" \
     && grep -aq '/usr/lib/libSystem.B.dylib' "$TMP/t_macho"; then
    pass=$((pass+1)); echo "ok macos $f Mach-O 64 x86_64 header"
  else fail=$((fail+1)); echo "FAIL macos $f compile/header"; fi
done
if "$TMP/pirbaba" banao --lokkho windows examples/target_banglish.prr "$TMP/t.exe" \
   && "$TMP/pirbaba" বানাও --লক্ষ্য macos examples/target_bn.prr "$TMP/t_macho" \
   && "$TMP/pirbaba" --target win64 examples/target_en.prr "$TMP/t.exe" \
   && "$TMP/pirbaba" --target darwin examples/target_en.prr "$TMP/t_macho"; then
  pass=$((pass+1)); echo "ok windows/macos trilingual CLI + aliases"
else fail=$((fail+1)); echo "FAIL windows/macos trilingual CLI"; fi
mkdir -p "$TMP/winproj"
ROOT=$PWD
if (cd "$TMP/winproj" && "$TMP/pirbaba" --target windows "$ROOT/examples/target_en.prr" && test -f a.exe); then
  pass=$((pass+1)); echo "ok windows default output a.exe"
else fail=$((fail+1)); echo "FAIL windows default output"; fi
# ---- target verification: structural + host execution of PE/Mach-O
# code bytes, ARM64 assemble/link/disassemble. No qemu/wine here:
# real Windows/macOS/ARM runs are NOT verified by this. ----
if command -v python3 >/dev/null 2>&1; then
  if "$TMP/pirbaba" --target windows examples/target_en.prr "$TMP/tv.exe" \
     && python3 tests/target_verify.py pe "$TMP/tv.exe" 42 >"$TMP/tv-pe.out" 2>&1; then
    pass=$((pass+1)); echo "ok target-verify PE32+ structural + entry executed, ExitProcess(42) stubbed IAT (not Windows)"
  else fail=$((fail+1)); echo "FAIL target-verify pe"; cat "$TMP/tv-pe.out" 2>/dev/null; fi
  if "$TMP/pirbaba" --target macos examples/target_en.prr "$TMP/tv_macho" \
     && python3 tests/target_verify.py macho "$TMP/tv_macho" 42 >"$TMP/tv-macho.out" 2>&1; then
    pass=$((pass+1)); echo "ok target-verify Mach-O structural + code executed main=42, exit patched in copy (not macOS)"
  else fail=$((fail+1)); echo "FAIL target-verify macho"; cat "$TMP/tv-macho.out" 2>/dev/null; fi
else
  pass=$((pass+2)); echo "ok target-verify pe/macho skipped (no python3)"
fi
if command -v clang >/dev/null 2>&1 && command -v python3 >/dev/null 2>&1 \
   && (command -v ld.lld >/dev/null 2>&1 || command -v ld.lld-23 >/dev/null 2>&1); then
  LLD=ld.lld; command -v ld.lld >/dev/null 2>&1 || LLD=ld.lld-23
  OBJD=objdump; command -v llvm-objdump-23 >/dev/null 2>&1 && OBJD=llvm-objdump-23
  if "$TMP/pirbaba" --target arm64 examples/target_en.prr "$TMP/tv.s" \
     && clang --target=aarch64-linux-gnu -c "$TMP/tv.s" -o "$TMP/tv_arm.o" 2>/dev/null \
     && "$LLD" -o "$TMP/tv_arm" "$TMP/tv_arm.o" 2>/dev/null \
     && python3 tests/target_verify.py arm64 "$TMP/tv_arm" >"$TMP/tv-arm.out" 2>&1 \
     && "$OBJD" -d "$TMP/tv_arm" 2>/dev/null | grep -q '<_start>:' \
     && "$OBJD" -d "$TMP/tv_arm" 2>/dev/null | grep -Eq 'svc[[:space:]]+#0'; then
    pass=$((pass+1)); echo "ok target-verify arm64 clang+lld link ELF e_machine=183 disasm _start/svc (NOT executed, no qemu)"
  else fail=$((fail+1)); echo "FAIL target-verify arm64"; cat "$TMP/tv-arm.out" 2>/dev/null; fi
else pass=$((pass+1)); echo "ok target-verify arm64 skipped (no clang/lld/python3)"; fi
# ---- PE/Mach-O extern imports (compiler-unblock): multi-DLL PE
# imports + Mach-O bind opcodes, host-stub executed (not Win/Mac) ----
if command -v python3 >/dev/null 2>&1; then
  for f in en bn banglish; do
    if "$TMP/pirbaba" --target windows "tests/target_extern_$f.prr" "$TMP/te_$f.exe" \
       && python3 tests/target_verify.py pe "$TMP/te_$f.exe" 42 >"$TMP/te-pe-$f.out" 2>&1 \
       && grep -q 'user32.dll!FakeSeven' "$TMP/te-pe-$f.out"; then
      pass=$((pass+1)); echo "ok windows extern imports $f multi-DLL Win64 stack-arg stub-executed (not Windows)"
    else fail=$((fail+1)); echo "FAIL windows extern $f"; cat "$TMP/te-pe-$f.out" 2>/dev/null; fi
    if "$TMP/pirbaba" --target macos "tests/target_extern_$f.prr" "$TMP/te_$f.macho" \
       && python3 tests/target_verify.py macho "$TMP/te_$f.macho" 42 >"$TMP/te-mo-$f.out" 2>&1 \
       && grep -q '_FakeSeven' "$TMP/te-mo-$f.out"; then
      pass=$((pass+1)); echo "ok macos extern imports $f bind-opcode GOT stub-executed (not macOS)"
    else fail=$((fail+1)); echo "FAIL macos extern $f"; cat "$TMP/te-mo-$f.out" 2>/dev/null; fi
  done
else
  pass=$((pass+6)); echo "ok target extern imports skipped (no python3)"
fi
printf 'extern "x.dll" { fn F(a: f64) -> i64; }\nfn main() -> i64 { return 0; }\n' > "$TMP/te_rej1.prr"
printf 'extern "x.dll" { fn F(a: i64) -> i64; fn F(a: i64) -> i64; }\nfn main() -> i64 { return 0; }\n' > "$TMP/te_rej2.prr"
printf 'extern "C" { fn F(a: i64) -> i64; }\nfn main() -> i64 { return 0; }\n' > "$TMP/te_rej3.prr"
printf 'extern "x.dll" { fn F(a0: i64, a1: i64, a2: i64, a3: i64, a4: i64, a5: i64, a6: i64, a7: i64, a8: i64, a9: i64, a10: i64, a11: i64, a12: i64) -> i64; }\nfn main() -> i64 { return 0; }\n' > "$TMP/te_rej4.prr"
te_rej_ok=1
for t in windows macos; do
  for r in 1 2 3 4; do
    if "$TMP/pirbaba" --target $t "$TMP/te_rej$r.prr" "$TMP/te_rej.out" >/dev/null 2>&1; then te_rej_ok=0; fi
  done
done
if [ "$te_rej_ok" = 1 ]; then
  pass=$((pass+1)); echo "ok target extern rejects f64/duplicate/C/arity13"
else fail=$((fail+1)); echo "FAIL target extern rejects"; fi
# ---- all-platform subset: strings/wide/static buffers/load-store/
# &local on PE/Mach-O (host-stub), ARM64 (assemble), Wasm (node) ----
if command -v python3 >/dev/null 2>&1; then
  for f in en bn banglish; do
    if "$TMP/pirbaba" --target windows "tests/target_plat_$f.prr" "$TMP/tp_$f.exe" \
       && python3 tests/target_verify.py pe "$TMP/tp_$f.exe" 42 >"$TMP/tp-pe-$f.out" 2>&1; then
      pass=$((pass+1)); echo "ok windows strings/buffers/load-store $f stub-executed (not Windows)"
    else fail=$((fail+1)); echo "FAIL windows plat $f"; cat "$TMP/tp-pe-$f.out" 2>/dev/null; fi
    if "$TMP/pirbaba" --target macos "tests/target_plat_$f.prr" "$TMP/tp_$f.macho" \
       && python3 tests/target_verify.py macho "$TMP/tp_$f.macho" 42 >"$TMP/tp-mo-$f.out" 2>&1; then
      pass=$((pass+1)); echo "ok macos strings/buffers/load-store $f stub-executed (not macOS)"
    else fail=$((fail+1)); echo "FAIL macos plat $f"; cat "$TMP/tp-mo-$f.out" 2>/dev/null; fi
  done
else
  pass=$((pass+6)); echo "ok target plat pe/macho skipped (no python3)"
fi
if command -v clang >/dev/null 2>&1; then
  tp_arm_ok=1
  for f in en bn banglish; do
    if ! "$TMP/pirbaba" --target arm64 "tests/target_plat_$f.prr" "$TMP/tp_$f.s" \
       || ! clang --target=aarch64-linux-gnu -c "$TMP/tp_$f.s" -o "$TMP/tp_$f.o" 2>/dev/null; then tp_arm_ok=0; fi
  done
  if [ "$tp_arm_ok" = 1 ]; then
    pass=$((pass+1)); echo "ok arm64 strings/buffers/extern bl assemble (not executed)"
  else fail=$((fail+1)); echo "FAIL arm64 plat"; fi
else pass=$((pass+1)); echo "ok arm64 plat skipped (no clang)"; fi
if command -v node >/dev/null 2>&1; then
  if "$TMP/pirbaba" --target wasm tests/target_plat_wasm.prr "$TMP/tp.wasm" \
     && node -e "const fs=require('fs');WebAssembly.instantiate(fs.readFileSync(process.argv[1]),{'user32.dll':{FakeSeven:(a,b,c,d,e,f,g)=>a+b+c+d+e+f+g}}).then(r=>{process.exit(r.instance.exports.main()===42n?0:1)})" "$TMP/tp.wasm"; then
    pass=$((pass+1)); echo "ok wasm strings/buffers/import main=42 (node)"
  else fail=$((fail+1)); echo "FAIL wasm plat"; fi
else pass=$((pass+1)); echo "ok wasm plat skipped (no node)"; fi
# ---- GUI window proof programs (subset): user32 window sequence
# + AppKit/objc chain, host-stub executed (not Windows/macOS) ----
if command -v python3 >/dev/null 2>&1; then
  if "$TMP/pirbaba" --target windows tests/target_window_en.prr "$TMP/twin.exe" \
     && python3 tests/target_verify.py pe "$TMP/twin.exe" 42 >"$TMP/twin-pe.out" 2>&1 \
     && grep -q 'CreateWindowExW' "$TMP/twin-pe.out"; then
    pass=$((pass+1)); echo "ok windows GUI window sequence stub-executed (not Windows)"
  else fail=$((fail+1)); echo "FAIL windows window"; cat "$TMP/twin-pe.out" 2>/dev/null; fi
  if "$TMP/pirbaba" --target macos tests/target_window_macos.prr "$TMP/twin.macho" \
     && python3 tests/target_verify.py macho "$TMP/twin.macho" 42 >"$TMP/twin-mo.out" 2>&1 \
     && grep -q '_objc_msgSend' "$TMP/twin-mo.out"; then
    pass=$((pass+1)); echo "ok macos GUI objc/AppKit chain stub-executed (not macOS)"
  else fail=$((fail+1)); echo "FAIL macos window"; cat "$TMP/twin-mo.out" 2>/dev/null; fi
else
  pass=$((pass+2)); echo "ok window proof skipped (no python3)"
fi
# ---- subset call_ptr arg order (regression: fn-pointer word must
# not shift arg1; weighted args + stack-arg extern, host-stub) ----
if command -v python3 >/dev/null 2>&1; then
  for f in en bn banglish; do
    if "$TMP/pirbaba" --target windows "tests/target_callptr_$f.prr" "$TMP/tcp_$f.exe" \
       && python3 tests/target_verify.py pe "$TMP/tcp_$f.exe" 42 >"$TMP/tcp-pe-$f.out" 2>&1; then
      pass=$((pass+1)); echo "ok windows call_ptr arg order $f stub-executed (not Windows)"
    else fail=$((fail+1)); echo "FAIL windows call_ptr $f"; cat "$TMP/tcp-pe-$f.out" 2>/dev/null; fi
    if "$TMP/pirbaba" --target macos "tests/target_callptr_$f.prr" "$TMP/tcp_$f.macho" \
       && python3 tests/target_verify.py macho "$TMP/tcp_$f.macho" 42 >"$TMP/tcp-mo-$f.out" 2>&1; then
      pass=$((pass+1)); echo "ok macos call_ptr arg order $f stub-executed (not macOS)"
    else fail=$((fail+1)); echo "FAIL macos call_ptr $f"; cat "$TMP/tcp-mo-$f.out" 2>/dev/null; fi
  done
else
  pass=$((pass+6)); echo "ok call_ptr arg order skipped (no python3)"
fi
# ---- subset mod/use: native splicer before prescan (nested path,
# dedup, cycle), all targets; missing module is a clean reject ----
mkdir -p "$TMP/modproj/sub" "$TMP/modproj_bn" "$TMP/modproj_banglish"
printf 'fn deep_value() -> i64 { return 2; }\n' > "$TMP/modproj/sub/deep.prr"
printf 'mod sub::deep;\nfn helper_value() -> i64 { return 40 + deep_value(); }\n' > "$TMP/modproj/helper.prr"
printf 'use helper;\nuse sub::deep;\nfn main() -> i64 { return helper_value(); }\n' > "$TMP/modproj/main.prr"
printf 'কাজ সহায়ক() -> সংখ্যা { ফেরত ৪২; }\n' > "$TMP/modproj_bn/সহায়ক.prr"
printf 'ব্যবহার সহায়ক;\nকাজ মূল() -> সংখ্যা { ফেরত সহায়ক(); }\n' > "$TMP/modproj_bn/main.prr"
printf 'kaj shohayok() -> songkhya { ferot 42; }\n' > "$TMP/modproj_banglish/shohayok.prr"
printf 'byabohar shohayok;\nkaj mul() -> songkhya { ferot shohayok(); }\n' > "$TMP/modproj_banglish/main.prr"
if command -v python3 >/dev/null 2>&1; then
  if "$TMP/pirbaba" --target windows "$TMP/modproj/main.prr" "$TMP/mod.exe" \
     && python3 tests/target_verify.py pe "$TMP/mod.exe" 42 >"$TMP/mod-pe.out" 2>&1 \
     && "$TMP/pirbaba" --target windows "$TMP/modproj_bn/main.prr" "$TMP/mod_bn.exe" \
     && python3 tests/target_verify.py pe "$TMP/mod_bn.exe" 42 >"$TMP/mod-bn.out" 2>&1 \
     && "$TMP/pirbaba" --target windows "$TMP/modproj_banglish/main.prr" "$TMP/mod_bl.exe" \
     && python3 tests/target_verify.py pe "$TMP/mod_bl.exe" 42 >"$TMP/mod-bl.out" 2>&1; then
    pass=$((pass+1)); echo "ok windows subset mod/use nested+dedup trilingual stub-executed (not Windows)"
  else fail=$((fail+1)); echo "FAIL windows subset mod"; cat "$TMP/mod-pe.out" "$TMP/mod-bn.out" "$TMP/mod-bl.out" 2>/dev/null; fi
  if "$TMP/pirbaba" --target macos "$TMP/modproj/main.prr" "$TMP/mod.macho" \
     && python3 tests/target_verify.py macho "$TMP/mod.macho" 42 >"$TMP/mod-mo.out" 2>&1; then
    pass=$((pass+1)); echo "ok macos subset mod/use stub-executed (not macOS)"
  else fail=$((fail+1)); echo "FAIL macos subset mod"; cat "$TMP/mod-mo.out" 2>/dev/null; fi
else
  pass=$((pass+2)); echo "ok subset mod pe/macho skipped (no python3)"
fi
if "$TMP/pirbaba" --target wasm "$TMP/modproj/main.prr" "$TMP/mod.wasm"; then
  if command -v node >/dev/null 2>&1; then
    if node -e "const fs=require('fs');WebAssembly.instantiate(fs.readFileSync(process.argv[1])).then(r=>process.exit(r.instance.exports.main()===42n?0:1))" "$TMP/mod.wasm"; then
      pass=$((pass+1)); echo "ok wasm subset mod/use main=42 (node)"
    else fail=$((fail+1)); echo "FAIL wasm subset mod run"; fi
  else pass=$((pass+1)); echo "ok wasm subset mod compile (no node)"; fi
else fail=$((fail+1)); echo "FAIL wasm subset mod compile"; fi
if "$TMP/pirbaba" --target arm64 "$TMP/modproj/main.prr" "$TMP/mod.s"; then
  if command -v clang >/dev/null 2>&1; then
    if clang --target=aarch64-linux-gnu -c "$TMP/mod.s" -o "$TMP/mod_arm.o" 2>/dev/null; then
      pass=$((pass+1)); echo "ok arm64 subset mod/use assembles (not executed)"
    else fail=$((fail+1)); echo "FAIL arm64 subset mod assemble"; fi
  else pass=$((pass+1)); echo "ok arm64 subset mod asm text (no clang)"; fi
else fail=$((fail+1)); echo "FAIL arm64 subset mod compile"; fi
printf 'use nosuchmod;\nfn main() -> i64 { return 42; }\n' > "$TMP/modproj/missing.prr"
set +e; "$TMP/pirbaba" --target windows "$TMP/modproj/missing.prr" "$TMP/miss.exe" 2>"$TMP/miss.err"; rc=$?; set -e
if [ "$rc" = 1 ] && grep -q 'module not found' "$TMP/miss.err"; then
  pass=$((pass+1)); echo "ok subset missing module clean trilingual reject"
else fail=$((fail+1)); echo "FAIL subset missing module rc=$rc"; cat "$TMP/miss.err"; fi
# ---- subset fn cap 512 (was 64): 200 fns all targets + lib
# exports; 513 fns rejected ----
: > "$TMP/many.prr"; i=0
while [ $i -lt 200 ]; do printf 'fn f%s() -> i64 { return %s; }\n' "$i" $((i % 7)) >> "$TMP/many.prr"; i=$((i+1)); done
printf 'fn main() -> i64 { return 40 + f199() - f198() + 1; }\n' >> "$TMP/many.prr"
head -n 200 "$TMP/many.prr" > "$TMP/manylib.prr"
if command -v python3 >/dev/null 2>&1; then
  if "$TMP/pirbaba" --target windows "$TMP/many.prr" "$TMP/many.exe" \
     && python3 tests/target_verify.py pe "$TMP/many.exe" 42 >"$TMP/many-pe.out" 2>&1 \
     && "$TMP/pirbaba" build --target-lib windows "$TMP/manylib.prr" "$TMP/manylib.dll"; then
    pass=$((pass+1)); echo "ok windows 201-fn subset + 200-export lib stub-executed (not Windows)"
  else fail=$((fail+1)); echo "FAIL windows many-fn"; cat "$TMP/many-pe.out" 2>/dev/null; fi
  if "$TMP/pirbaba" --target macos "$TMP/many.prr" "$TMP/many.macho" \
     && python3 tests/target_verify.py macho "$TMP/many.macho" 42 >"$TMP/many-mo.out" 2>&1 \
     && "$TMP/pirbaba" build --target-lib macos "$TMP/manylib.prr" "$TMP/manylib.dylib"; then
    pass=$((pass+1)); echo "ok macos 201-fn subset + 200-export lib stub-executed (not macOS)"
  else fail=$((fail+1)); echo "FAIL macos many-fn"; cat "$TMP/many-mo.out" 2>/dev/null; fi
else
  pass=$((pass+2)); echo "ok many-fn pe/macho skipped (no python3)"
fi
if "$TMP/pirbaba" --target wasm "$TMP/many.prr" "$TMP/many.wasm" \
   && "$TMP/pirbaba" build --target-lib wasm "$TMP/manylib.prr" "$TMP/manylib.wasm"; then
  if command -v node >/dev/null 2>&1; then
    if node -e "const fs=require('fs');WebAssembly.instantiate(fs.readFileSync(process.argv[1])).then(r=>process.exit(r.instance.exports.main()===42n?0:1))" "$TMP/many.wasm" \
       && node -e "const fs=require('fs');WebAssembly.instantiate(fs.readFileSync(process.argv[1])).then(r=>process.exit(r.instance.exports.f199()===3n?0:1))" "$TMP/manylib.wasm"; then
      pass=$((pass+1)); echo "ok wasm 201-fn subset + 200-export lib (node)"
    else fail=$((fail+1)); echo "FAIL wasm many-fn run"; fi
  else pass=$((pass+1)); echo "ok wasm many-fn compile (no node)"; fi
else fail=$((fail+1)); echo "FAIL wasm many-fn compile"; fi
if "$TMP/pirbaba" --target arm64 "$TMP/many.prr" "$TMP/many.s" \
   && "$TMP/pirbaba" build --target-lib arm64 "$TMP/manylib.prr" "$TMP/manylib.s"; then
  if command -v clang >/dev/null 2>&1; then
    if clang --target=aarch64-linux-gnu -c "$TMP/many.s" -o "$TMP/many_arm.o" 2>/dev/null \
       && clang --target=aarch64-linux-gnu -c "$TMP/manylib.s" -o "$TMP/manylib_arm.o" 2>/dev/null; then
      pass=$((pass+1)); echo "ok arm64 201-fn subset + lib assembles (not executed)"
    else fail=$((fail+1)); echo "FAIL arm64 many-fn assemble"; fi
  else pass=$((pass+1)); echo "ok arm64 many-fn asm text (no clang)"; fi
else fail=$((fail+1)); echo "FAIL arm64 many-fn compile"; fi
: > "$TMP/toomany.prr"; i=0
while [ $i -lt 512 ]; do printf 'fn g%s() -> i64 { return 1; }\n' "$i" >> "$TMP/toomany.prr"; i=$((i+1)); done
printf 'fn main() -> i64 { return 42; }\n' >> "$TMP/toomany.prr"
set +e; "$TMP/pirbaba" --target windows "$TMP/toomany.prr" "$TMP/toomany.exe" 2>/dev/null; rc=$?; set -e
if [ "$rc" = 1 ]; then pass=$((pass+1)); echo "ok subset 513-fn cap rejected"
else fail=$((fail+1)); echo "FAIL subset 513-fn rc=$rc"; fi
# ---- subset caps: 512 externs / 256 vars per fn (generated) ----
{ printf 'extern "kernel32.dll" {\n'; i=0
  while [ $i -lt 200 ]; do printf '  fn Ext%sOne(a: i64) -> i64;\n' "$i"; i=$((i+1)); done
  printf '}\nfn main() -> i64 { return 42; }\n'; } > "$TMP/ext200.prr"
{ printf 'fn main() -> i64 {\n'; i=0
  while [ $i -lt 200 ]; do printf '  let v%s: i64 = %s;\n' "$i" $((i % 5)); i=$((i+1)); done
  printf '  return 40 + v0 + v1 + v199 - v198;\n}\n'; } > "$TMP/loc200.prr"
if command -v python3 >/dev/null 2>&1; then
  if "$TMP/pirbaba" --target windows "$TMP/ext200.prr" "$TMP/ext200.exe" \
     && python3 tests/target_verify.py pe "$TMP/ext200.exe" 42 >"$TMP/ext200-pe.out" 2>&1 \
     && "$TMP/pirbaba" --target windows "$TMP/loc200.prr" "$TMP/loc200.exe" \
     && python3 tests/target_verify.py pe "$TMP/loc200.exe" 42 >"$TMP/loc200-pe.out" 2>&1; then
    pass=$((pass+1)); echo "ok windows 200 externs + 200 locals stub-executed exit 42 (not Windows)"
  else fail=$((fail+1)); echo "FAIL windows subset caps"; cat "$TMP/ext200-pe.out" "$TMP/loc200-pe.out" 2>/dev/null; fi
  if "$TMP/pirbaba" --target macos "$TMP/ext200.prr" "$TMP/ext200.macho" \
     && python3 tests/target_verify.py macho "$TMP/ext200.macho" 42 >"$TMP/ext200-mo.out" 2>&1 \
     && "$TMP/pirbaba" --target macos "$TMP/loc200.prr" "$TMP/loc200.macho" \
     && python3 tests/target_verify.py macho "$TMP/loc200.macho" 42 >"$TMP/loc200-mo.out" 2>&1; then
    pass=$((pass+1)); echo "ok macos 200 externs + 200 locals stub-executed exit 42 (not macOS)"
  else fail=$((fail+1)); echo "FAIL macos subset caps"; cat "$TMP/ext200-mo.out" "$TMP/loc200-mo.out" 2>/dev/null; fi
else
  pass=$((pass+2)); echo "ok subset caps pe/macho skipped (no python3)"
fi
{ printf 'extern "kernel32.dll" {\n'; i=0
  while [ $i -lt 513 ]; do printf '  fn Ext%sOne(a: i64) -> i64;\n' "$i"; i=$((i+1)); done
  printf '}\nfn main() -> i64 { return 42; }\n'; } > "$TMP/ext513.prr"
set +e; "$TMP/pirbaba" --target windows "$TMP/ext513.prr" "$TMP/ext513.exe" 2>"$TMP/ext513.err"; rc=$?; set -e
if [ "$rc" = 1 ] && grep -q 'extern declarations (max 512)' "$TMP/ext513.err"; then
  pass=$((pass+1)); echo "ok subset 513-extern cap rejected naming limit (trilingual)"
else fail=$((fail+1)); echo "FAIL subset 513-extern rc=$rc"; cat "$TMP/ext513.err"; fi
{ printf 'fn main() -> i64 {\n'; i=0
  while [ $i -lt 257 ]; do printf '  let v%s: i64 = 1;\n' "$i"; i=$((i+1)); done
  printf '  return 42;\n}\n'; } > "$TMP/loc257.prr"
set +e; "$TMP/pirbaba" --target windows "$TMP/loc257.prr" "$TMP/loc257.exe" 2>"$TMP/loc257.err"; rc=$?; set -e
if [ "$rc" = 1 ] && grep -q 'variables per function, params+locals (max 256)' "$TMP/loc257.err"; then
  pass=$((pass+1)); echo "ok subset 257-var cap rejected naming limit (trilingual)"
else fail=$((fail+1)); echo "FAIL subset 257-var rc=$rc"; cat "$TMP/loc257.err"; fi
# ---- package registry: deps/lockfile/local registry trilingual ----
mkdir -p "$TMP/reg/foo/src" "$TMP/reg/bar/src" "$TMP/reg/app"
printf '[package]\nname = "bar"\nversion = "1.0.0"\nentry = "src/lib.prr"\n' > "$TMP/reg/bar/pirbaba.toml"
printf 'fn bar_value() -> i64 { return 2; }\n' > "$TMP/reg/bar/src/lib.prr"
printf '[package]\nname = "foo"\nversion = "1.0.0"\nentry = "src/lib.prr"\n\n[dependencies]\nbar = "^1.0.0"\n' > "$TMP/reg/foo/pirbaba.toml"
printf 'use bar;\nfn foo_value() -> i64 { return 40 + bar_value(); }\n' > "$TMP/reg/foo/src/lib.prr"
if (cd "$TMP/reg/bar" && "$TMP/pirbaba" publish --registry ../registry >/dev/null) \
   && (cd "$TMP/reg/foo" && "$TMP/pirbaba" publish --registry ../registry >/dev/null) \
   && sed -i 's/^version = "1.0.0"/version = "1.1.0"/' "$TMP/reg/foo/pirbaba.toml" \
   && (cd "$TMP/reg/foo" && "$TMP/pirbaba" publish --registry ../registry >/dev/null) \
   && sed -i 's/^version = "1.1.0"/version = "2.0.0"/' "$TMP/reg/foo/pirbaba.toml" \
   && printf 'use bar;\nfn foo_value() -> i64 { return 1; }\n' > "$TMP/reg/foo/src/lib.prr" \
   && (cd "$TMP/reg/foo" && "$TMP/pirbaba" publish --registry ../registry >/dev/null); then
  pass=$((pass+1)); echo "ok registry publish bar/foo 1.0.0/1.1.0/2.0.0"
else fail=$((fail+1)); echo "FAIL registry publish"; fi
printf '[package]\nname = "app"\nversion = "0.1.0"\nentry = "main.prr"\noutput = "app"\n' > "$TMP/reg/app/pirbaba.toml"
printf 'use foo;\nfn main() -> i64 { return foo_value(); }\n' > "$TMP/reg/app/main.prr"
if (cd "$TMP/reg/app" && "$TMP/pirbaba" add 'foo@^1.0.0' --registry ../registry >/dev/null) \
   && grep -q 'foo = "\^1.0.0"' "$TMP/reg/app/pirbaba.toml" \
   && grep -A1 'name = "foo"' "$TMP/reg/app/pirbaba.lock" | grep -q 'version = "1.1.0"' \
   && grep -q 'name = "bar"' "$TMP/reg/app/pirbaba.lock" \
   && grep -q 'checksum = "sha256:[0-9a-f]*"' "$TMP/reg/app/pirbaba.lock" \
   && test -f "$TMP/reg/app/vendor/foo/src/lib.prr" && test -f "$TMP/reg/app/vendor/bar/src/lib.prr"; then
  pass=$((pass+1)); echo "ok registry add caret picks 1.1.0 + transitive bar + lock checksum"
else fail=$((fail+1)); echo "FAIL registry add/lock"; cat "$TMP/reg/app/pirbaba.lock" 2>/dev/null; fi
if (cd "$TMP/reg/app" && "$TMP/pirbaba" build >/dev/null); then
  set +e; "$TMP/reg/app/app"; rc=$?; set -e
  if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok registry build with vendor deps exit 42"
  else fail=$((fail+1)); echo "FAIL registry build exit=$rc"; fi
else fail=$((fail+1)); echo "FAIL registry build"; fi
if (cd "$TMP/reg/app" && "$TMP/pirbabac" main.prr "$TMP/reg/app0.s") && as "$TMP/reg/app0.s" -o "$TMP/reg/app0.o" && ld "$TMP/reg/app0.o" -o "$TMP/reg/app0"; then
  set +e; "$TMP/reg/app0"; rc=$?; set -e
  if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok registry stage0 vendor module resolution exit 42"
  else fail=$((fail+1)); echo "FAIL registry stage0 exit=$rc"; fi
else fail=$((fail+1)); echo "FAIL registry stage0 compile"; fi
mkdir -p "$TMP/reg/app2"
cp "$TMP/reg/app/main.prr" "$TMP/reg/app/pirbaba.toml" "$TMP/reg/app/pirbaba.lock" "$TMP/reg/app2/"
if (cd "$TMP/reg/app2" && "$TMP/pirbaba" আনো --ভাণ্ডার ../registry >/dev/null && "$TMP/pirbaba" বানাও >/dev/null); then
  set +e; "$TMP/reg/app2/app"; rc=$?; set -e
  if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok registry bangla fetch/build from lock exit 42"
  else fail=$((fail+1)); echo "FAIL registry bangla exit=$rc"; fi
else fail=$((fail+1)); echo "FAIL registry bangla fetch/build"; fi
set +e; (cd "$TMP/reg/foo" && sed -i 's/^version = "2.0.0"/version = "1.1.0"/' pirbaba.toml && "$TMP/pirbaba" publish --registry ../registry >/dev/null 2>&1); rc=$?; set -e
if [ "$rc" = 1 ]; then pass=$((pass+1)); echo "ok registry duplicate publish rejected (immutable)"
else fail=$((fail+1)); echo "FAIL registry duplicate publish rc=$rc"; fi
printf 'fn bar_value() -> i64 { return 99; }\n' > "$TMP/reg/registry/bar/1.0.0/src/lib.prr"
rm -rf "$TMP/reg/app2/vendor"
set +e; (cd "$TMP/reg/app2" && "$TMP/pirbaba" fetch --registry ../registry >/dev/null 2>&1); rc=$?; set -e
printf 'fn bar_value() -> i64 { return 2; }\n' > "$TMP/reg/registry/bar/1.0.0/src/lib.prr"
if [ "$rc" = 1 ]; then pass=$((pass+1)); echo "ok registry tampered content checksum rejected"
else fail=$((fail+1)); echo "FAIL registry tamper rc=$rc"; fi
mkdir -p "$TMP/reg/app3"
printf '[package]\nname = "app3"\nversion = "0.1.0"\nentry = "main.prr"\noutput = "app3"\n\n[dependencies]\nbar = { path = "../bar" }\n' > "$TMP/reg/app3/pirbaba.toml"
printf 'use bar;\nfn main() -> i64 { return 40 + bar_value(); }\n' > "$TMP/reg/app3/main.prr"
if (cd "$TMP/reg/app3" && "$TMP/pirbaba" fetch >/dev/null) && grep -q 'source = "path:../bar"' "$TMP/reg/app3/pirbaba.lock"; then
  set +e; (cd "$TMP/reg/app3" && "$TMP/pirbaba" run >/dev/null); rc=$?; set -e
  if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok registry path dependency fetch/run exit 42"
  else fail=$((fail+1)); echo "FAIL registry path dep exit=$rc"; fi
else fail=$((fail+1)); echo "FAIL registry path dep fetch"; fi
sed -i 's/^version = "1.1.0"/version = "1.2.0"/' "$TMP/reg/foo/pirbaba.toml"
printf 'use bar;\nfn foo_value() -> i64 { return 40 + bar_value(); }\n' > "$TMP/reg/foo/src/lib.prr"
if (cd "$TMP/reg/foo" && "$TMP/pirbaba" prokash --bhandar ../registry >/dev/null) \
   && (cd "$TMP/reg/app" && "$TMP/pirbaba" ano --bhandar ../registry >/dev/null) \
   && grep -A1 'name = "foo"' "$TMP/reg/app/pirbaba.lock" | grep -q 'version = "1.1.0"' \
   && (cd "$TMP/reg/app" && "$TMP/pirbaba" halnagad --bhandar ../registry >/dev/null) \
   && grep -A1 'name = "foo"' "$TMP/reg/app/pirbaba.lock" | grep -q 'version = "1.2.0"'; then
  pass=$((pass+1)); echo "ok registry banglish publish/fetch keeps lock, update moves to 1.2.0"
else fail=$((fail+1)); echo "FAIL registry update"; fi
# CL41/stale vendor: path-dep source change re-resolves (lock +
# vendor refreshed, no manual rm), tampered vendor tree is
# refetched (stamp alone is not proof), and a recursive/deep
# tree fails naming reason + path + remedy.
printf '// v2\nfn bar_value() -> i64 { return 2; }\n' > "$TMP/reg/bar/src/lib.prr"
if (cd "$TMP/reg/app3" && "$TMP/pirbaba" fetch >/dev/null) \
   && grep -q 'v2' "$TMP/reg/app3/vendor/bar/src/lib.prr"; then
  pass=$((pass+1)); echo "ok stale path dependency re-resolves and refetches vendor"
else fail=$((fail+1)); echo "FAIL stale path dependency"; fi
printf 'fn bar_value() -> i64 { return 99; }\n' > "$TMP/reg/app3/vendor/bar/src/lib.prr"
if (cd "$TMP/reg/app3" && "$TMP/pirbaba" fetch >/dev/null) \
   && grep -q 'v2' "$TMP/reg/app3/vendor/bar/src/lib.prr"; then
  pass=$((pass+1)); echo "ok tampered vendor tree refetched (stamp not trusted)"
else fail=$((fail+1)); echo "FAIL tampered vendor refetch"; fi
mkdir -p "$TMP/reg/bar/a/b/c/d/e/f/g/h/i/j"
printf 'fn deep_x() -> i64 { return 1; }\n' > "$TMP/reg/bar/a/b/c/d/e/f/g/h/i/j/deep.prr"
set +e; (cd "$TMP/reg/app3" && "$TMP/pirbaba" fetch >"$TMP/reg/deep.out" 2>"$TMP/reg/deep.err"); rc=$?; set -e
rm -rf "$TMP/reg/bar/a"
if [ "$rc" = 1 ] && grep -q 'tree deeper than 8 levels' "$TMP/reg/deep.err" \
   && grep -q 'a/b/c/d/e/f/g/h/i' "$TMP/reg/deep.err"; then
  pass=$((pass+1)); echo "ok CL41 deep/recursive tree fetch diagnostic names reason+path"
else fail=$((fail+1)); echo "FAIL CL41 deep diagnostic rc=$rc"; cat "$TMP/reg/deep.err"; fi
# LC28: unrelated deep target/ build tree inside a path
# dependency is skipped, fetch still succeeds.
mkdir -p "$TMP/reg/bar/tools/oracle/target/aarch64-unknown-linux-musl/release/build/libc/out"
printf "fn deep_x() -> i64 { return 1; }\n" > "$TMP/reg/bar/tools/oracle/target/aarch64-unknown-linux-musl/release/build/libc/out/deep.prr"
if (cd "$TMP/reg/app3" && "$TMP/pirbaba" fetch >/dev/null); then
  pass=$((pass+1)); echo "ok LC28 fetch skips unrelated deep target/ tree"
else fail=$((fail+1)); echo "FAIL LC28 fetch deep target tree"; fi
rm -rf "$TMP/reg/bar/tools"
printf 'fn bar_value() -> i64 { return 2; }\n' > "$TMP/reg/bar/src/lib.prr"
# CL44: thread stack guard page traps overflow (139) instead of
# corrupting the control block or hanging.
cat > "$TMP/overflow.prr" <<'EOF'
use std;
fn deep(n: i64) -> i64 {
  let mut a: [i64; 16] = [n, n, n, n, n, n, n, n, n, n, n, n, n, n, n, n];
  if n <= 0 { return a[0]; }
  return deep(n - 1) + a[1];
}
fn worker(x: i64) -> i64 { return deep(100000); }
fn main() -> i64 {
  let mut t: Thread = thread_wrap(thread_spawn_sized(worker, 0, 65536));
  let r: Option<i64> = thread_join(&mut t);
  return 42;
}
EOF
if "$TMP/pirbaba" "$TMP/overflow.prr" "$TMP/overflow" >/dev/null 2>&1; then
  set +e; timeout 10 "$TMP/overflow" >/dev/null 2>&1; rc=$?; set -e
  if [ "$rc" = 139 ]; then pass=$((pass+1)); echo "ok CL44 thread stack guard page traps overflow exit 139"
  else fail=$((fail+1)); echo "FAIL CL44 guard overflow rc=$rc"; fi
else fail=$((fail+1)); echo "FAIL CL44 guard overflow build"; fi
set +e; (cd "$TMP/reg/app" && "$TMP/pirbaba" add 'nosuchpkg@^1.0.0' --registry ../registry >/dev/null 2>&1); rc=$?; set -e
if [ "$rc" = 1 ]; then pass=$((pass+1)); echo "ok registry unknown package add rejected"
else fail=$((fail+1)); echo "FAIL registry unknown add rc=$rc"; fi

# ---- registry signing + yank (local) ----
mkdir -p "$TMP/reg/sigpkg/src" "$TMP/reg/sigapp" "$TMP/reg/sigapp2"
printf '[package]\nname = "sigpkg"\nversion = "1.0.0"\nentry = "src/lib.prr"\n' > "$TMP/reg/sigpkg/pirbaba.toml"
printf 'fn sig_value() -> i64 { return 42; }\n' > "$TMP/reg/sigpkg/src/lib.prr"
if (cd "$TMP/reg/sigpkg" && PIRBABA_SIGNING_KEY=testkey123 "$TMP/pirbaba" publish --registry ../registry >"$TMP/reg/pub.out") \
   && sed -i 's/^version = "1.0.0"/version = "1.1.0"/' "$TMP/reg/sigpkg/pirbaba.toml" \
   && (cd "$TMP/reg/sigpkg" && PIRBABA_SIGNING_KEY=testkey123 "$TMP/pirbaba" publish --registry ../registry >>"$TMP/reg/pub.out") \
   && grep -q '(signed)' "$TMP/reg/pub.out" \
   && grep -q '^hmac-sha256:[0-9a-f]*$' "$TMP/reg/registry/sigpkg/1.1.0/.pirbaba-signature"; then
  pass=$((pass+1)); echo "ok registry signed publish writes hmac-sha256 metadata"
else fail=$((fail+1)); echo "FAIL registry signed publish"; cat "$TMP/reg/pub.out" 2>/dev/null; fi
printf '[package]\nname = "sigapp"\nversion = "0.1.0"\nentry = "main.prr"\noutput = "sigapp"\n' > "$TMP/reg/sigapp/pirbaba.toml"
printf 'use sigpkg;\nfn main() -> i64 { return sig_value(); }\n' > "$TMP/reg/sigapp/main.prr"
cp "$TMP/reg/sigapp/main.prr" "$TMP/reg/sigapp2/main.prr"
printf '[package]\nname = "sigapp2"\nversion = "0.1.0"\nentry = "main.prr"\noutput = "sigapp2"\n' > "$TMP/reg/sigapp2/pirbaba.toml"
if "$TMP/pirbaba" batil 'sigpkg@1.1.0' --bhandar "$TMP/reg/registry" >/dev/null \
   && (cd "$TMP/reg/sigapp" && PIRBABA_SIGNING_KEY=testkey123 "$TMP/pirbaba" add 'sigpkg@^1.0.0' --registry ../registry >"$TMP/reg/add.out") \
   && grep -A1 'name = "sigpkg"' "$TMP/reg/sigapp/pirbaba.lock" | grep -q 'version = "1.0.0"' \
   && grep -q 'signature = "hmac-sha256:[0-9a-f]*"' "$TMP/reg/sigapp/pirbaba.lock" \
   && grep -q 'signature verified sigpkg 1.0.0' "$TMP/reg/add.out"; then
  pass=$((pass+1)); echo "ok registry yanked 1.1.0 excluded, add picks signed 1.0.0"
else fail=$((fail+1)); echo "FAIL registry yank exclusion"; cat "$TMP/reg/add.out" 2>/dev/null; fi
if "$TMP/pirbaba" বাতিল_তোলো 'sigpkg@1.1.0' --ভাণ্ডার "$TMP/reg/registry" >/dev/null \
   && (cd "$TMP/reg/sigapp" && PIRBABA_SIGNING_KEY=testkey123 "$TMP/pirbaba" update --registry ../registry >/dev/null) \
   && grep -A1 'name = "sigpkg"' "$TMP/reg/sigapp/pirbaba.lock" | grep -q 'version = "1.1.0"'; then
  pass=$((pass+1)); echo "ok registry unyank (bangla) + update moves to 1.1.0"
else fail=$((fail+1)); echo "FAIL registry unyank/update"; fi
# yank again: existing lock still fetches, wrong key rejects
"$TMP/pirbaba" yank 'sigpkg@1.1.0' --registry "$TMP/reg/registry" >/dev/null
rm -rf "$TMP/reg/sigapp/vendor"
set +e; (cd "$TMP/reg/sigapp" && PIRBABA_SIGNING_KEY=wrongkey "$TMP/pirbaba" fetch --registry ../registry >/dev/null 2>&1); rc=$?; set -e
if [ "$rc" = 1 ]; then pass=$((pass+1)); echo "ok registry wrong signing key fetch rejected"
else fail=$((fail+1)); echo "FAIL registry wrong key rc=$rc"; fi
if (cd "$TMP/reg/sigapp" && PIRBABA_SIGNING_KEY=testkey123 "$TMP/pirbaba" fetch --registry ../registry >/dev/null) \
   && test -f "$TMP/reg/sigapp/vendor/sigpkg/src/lib.prr"; then
  pass=$((pass+1)); echo "ok registry yanked version still fetches from existing lock"
else fail=$((fail+1)); echo "FAIL registry yanked lock fetch"; fi
"$TMP/pirbaba" unyank 'sigpkg@1.1.0' --registry "$TMP/reg/registry" >/dev/null
printf 'fn sig_value() -> i64 { return 99; }\n' > "$TMP/reg/registry/sigpkg/1.1.0/src/lib.prr"
set +e; (cd "$TMP/reg/sigapp2" && PIRBABA_SIGNING_KEY=testkey123 "$TMP/pirbaba" add 'sigpkg@^1.0.0' --registry ../registry >/dev/null 2>&1); rc=$?; set -e
printf 'fn sig_value() -> i64 { return 42; }\n' > "$TMP/reg/registry/sigpkg/1.1.0/src/lib.prr"
if [ "$rc" = 1 ]; then pass=$((pass+1)); echo "ok registry tampered signed content rejected on add"
else fail=$((fail+1)); echo "FAIL registry signed tamper rc=$rc"; fi
rm -rf "$TMP/reg/app2/vendor"
if (cd "$TMP/reg/app2" && "$TMP/pirbaba" fetch --registry ../registry >"$TMP/reg/unsigned.out") \
   && grep -q 'note: unsigned package' "$TMP/reg/unsigned.out"; then
  pass=$((pass+1)); echo "ok registry unsigned legacy package fetches with honest note"
else fail=$((fail+1)); echo "FAIL registry unsigned note"; cat "$TMP/reg/unsigned.out" 2>/dev/null; fi
set +e; "$TMP/pirbaba" yank 'sigpkg@9.9.9' --registry "$TMP/reg/registry" >/dev/null 2>&1; rc=$?; set -e
if [ "$rc" = 1 ]; then pass=$((pass+1)); echo "ok registry yank unknown version rejected"
else fail=$((fail+1)); echo "FAIL registry yank unknown rc=$rc"; fi
if "$TMP/pirbaba" help | grep -q 'yank|unyank' && "$TMP/pirbaba" sahajjo | grep -q 'batil|batil_tolo' \
   && "$TMP/pirbaba" সাহায্য | grep -q 'বাতিল|বাতিল_তোলো'; then
  pass=$((pass+1)); echo "ok registry yank/unyank trilingual help"
else fail=$((fail+1)); echo "FAIL registry yank help"; fi
# ---- registry sparse index + search/info (local, trilingual) ----
mkdir -p "$TMP/reg/descfoo/src" "$TMP/reg/descbar/src"
printf '[package]\nname = "descfoo"\nversion = "1.0.0"\ndescription = "Fast math helpers"\nlicense = "MIT"\nentry = "src/lib.prr"\n' > "$TMP/reg/descfoo/pirbaba.toml"
printf 'fn descfoo_value() -> i64 { return 40; }\n' > "$TMP/reg/descfoo/src/lib.prr"
printf '[package]\nname = "descbar"\nversion = "2.0.0"\ndescription = "Math charts"\nentry = "src/lib.prr"\n' > "$TMP/reg/descbar/pirbaba.toml"
printf 'fn descbar_value() -> i64 { return 2; }\n' > "$TMP/reg/descbar/src/lib.prr"
if (cd "$TMP/reg/descfoo" && "$TMP/pirbaba" publish --registry ../registry >/dev/null) \
   && sed -i 's/^version = "1.0.0"/version = "1.1.0"/' "$TMP/reg/descfoo/pirbaba.toml" \
   && (cd "$TMP/reg/descfoo" && "$TMP/pirbaba" publish --registry ../registry >/dev/null) \
   && (cd "$TMP/reg/descbar" && "$TMP/pirbaba" publish --registry ../registry >/dev/null) \
   && grep -Eq '^1\.0\.0 0 sha256:[0-9a-f]{64} - Fast math helpers$' "$TMP/reg/registry/.pirbaba-index/descfoo" \
   && grep -Eq '^1\.1\.0 0 sha256:[0-9a-f]{64} - Fast math helpers$' "$TMP/reg/registry/.pirbaba-index/descfoo" \
   && "$TMP/pirbaba" search math --registry "$TMP/reg/registry" >"$TMP/reg/search.out" \
   && grep -q '^descbar 2.0.0 Math charts$' "$TMP/reg/search.out" \
   && grep -q '^descfoo 1.1.0 Fast math helpers$' "$TMP/reg/search.out" \
   && "$TMP/pirbaba" khojo descfoo --bhandar "$TMP/reg/registry" | grep -q '^descfoo 1.1.0' \
   && "$TMP/pirbaba" খোঁজো zzzqq --ভাণ্ডার "$TMP/reg/registry" | grep -q 'কোনো প্যাকেজ মেলেনি: zzzqq'; then
  pass=$((pass+1)); echo "ok registry sparse index file + search name/description trilingual"
else fail=$((fail+1)); echo "FAIL registry index/search"; cat "$TMP/reg/search.out" 2>/dev/null; fi
if "$TMP/pirbaba" info descfoo --registry "$TMP/reg/registry" >"$TMP/reg/info.out" \
   && grep -q '^name: descfoo$' "$TMP/reg/info.out" \
   && grep -q '^description: Fast math helpers$' "$TMP/reg/info.out" \
   && grep -q '^license: MIT$' "$TMP/reg/info.out" \
   && grep -Eq '^  1\.0\.0 sha256:[0-9a-f]{64}$' "$TMP/reg/info.out" \
   && grep -Eq '^  1\.1\.0 sha256:[0-9a-f]{64}$' "$TMP/reg/info.out" \
   && "$TMP/pirbaba" yank 'descfoo@1.1.0' --registry "$TMP/reg/registry" >/dev/null \
   && grep -Eq '^1\.1\.0 1 sha256:' "$TMP/reg/registry/.pirbaba-index/descfoo" \
   && "$TMP/pirbaba" তথ্য descfoo --ভাণ্ডার "$TMP/reg/registry" | grep -q '1.1.0 (বাতিল)' \
   && "$TMP/pirbaba" tottho descfoo --bhandar "$TMP/reg/registry" | grep -q '^bornona: Fast math helpers$' \
   && "$TMP/pirbaba" search descfoo --registry "$TMP/reg/registry" | grep -q '^descfoo 1.0.0 Fast math helpers$'; then
  pass=$((pass+1)); echo "ok registry info versions/checksum/license + yank visibility in index/info/search"
else fail=$((fail+1)); echo "FAIL registry info"; cat "$TMP/reg/info.out" 2>/dev/null; fi
set +e; "$TMP/pirbaba" info nosuchpkg --registry "$TMP/reg/registry" >/dev/null 2>&1; rc=$?; set -e
if [ "$rc" = 1 ]; then pass=$((pass+1)); echo "ok registry info unknown package rejected"
else fail=$((fail+1)); echo "FAIL registry info unknown rc=$rc"; fi
# ---- binary reusable libraries (prebuilt .prlib) ----
mkdir -p "$TMP/reg/mathlib/src" "$TMP/reg/papp"
printf '[package]\nname = "mathlib"\nversion = "1.0.0"\nentry = "src/lib.prr"\n' > "$TMP/reg/mathlib/pirbaba.toml"
printf 'fn add2(a: i64, b: i64) -> i64 { return a + b; }\nfn answer() -> i64 { return add2(40, 2); }\nfn greet(s: &str) -> i64 { return s.len(); }\nfn half(x: f64) -> f64 { return x / 2.0; }\nunsafe fn rg_glob_match(pat: &str, name: &str) -> i64 { return pat.len() + name.len(); }\n' > "$TMP/reg/mathlib/src/lib.prr"
printf 'pub অনিরাপদ কাজ গ্লব_মিলে(pat: &লেখা, name: &লেখা) -> সংখ্যা { ফেরত rg_glob_match(pat, name); }\n' >> "$TMP/reg/mathlib/src/lib.prr"
printf '[package]\nname = "papp"\nversion = "0.1.0"\nentry = "main.prr"\noutput = "papp"\n' > "$TMP/reg/papp/pirbaba.toml"
printf 'use mathlib;\nfn main() -> i64 { if greet("hello") != 5 { return 1; } if half(84.0) != 42.0 { return 2; } let mut gm: i64 = 0; unsafe { gm = গ্লব_মিলে("*.prr", "main.prr"); } if gm != 13 { return 3; } return answer(); }\n' > "$TMP/reg/papp/main.prr"
PRLIB="$TMP/reg/registry/mathlib/1.0.0/prebuilt/x86_64-linux-elf-abi1.prlib"
if (cd "$TMP/reg/mathlib" && "$TMP/pirbaba" publish --prebuilt --registry ../registry >"$TMP/reg/prl.out") \
   && test -f "$PRLIB" \
   && "$TMP/pirbaba" inspect "$PRLIB" | grep -q '^target=x86_64-linux-elf$' \
   && "$TMP/pirbaba" dekho "$PRLIB" | grep -q '^chinho=6$' \
   && "$TMP/pirbaba" দেখো "$PRLIB" | grep -q '^abi=1$'; then
  pass=$((pass+1)); echo "ok prebuilt publish .prlib + inspect trilingual (abi/target/symbols)"
else fail=$((fail+1)); echo "FAIL prebuilt publish/inspect"; cat "$TMP/reg/prl.out" 2>/dev/null; fi
if (cd "$TMP/reg/papp" && "$TMP/pirbaba" add 'mathlib@^1.0.0' --registry ../registry >"$TMP/reg/padd.out") \
   && grep -q '^prebuilt mathlib 1.0.0' "$TMP/reg/padd.out" \
   && (cd "$TMP/reg/papp" && "$TMP/pirbaba" build >"$TMP/reg/pbuild.out") \
   && grep -q '^prebuilt mathlib 1.0.0' "$TMP/reg/pbuild.out"; then
  set +e; "$TMP/reg/papp/papp"; rc=$?; set -e
  if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok prebuilt download+build links OBJ (scalar/&str/f64) exit 42"
  else fail=$((fail+1)); echo "FAIL prebuilt build exit=$rc"; fi
else fail=$((fail+1)); echo "FAIL prebuilt add/build"; cat "$TMP/reg/padd.out" "$TMP/reg/pbuild.out" 2>/dev/null; fi
printf 'fn answer() -> i64 { return BROKEN; }\n' > "$TMP/reg/papp/vendor/mathlib/src/lib.prr"
if (cd "$TMP/reg/papp" && rm -f papp && "$TMP/pirbaba" build >/dev/null 2>&1); then
  set +e; "$TMP/reg/papp/papp"; rc=$?; set -e
  if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok prebuilt no-rebuild: broken vendor source still builds exit 42"
  else fail=$((fail+1)); echo "FAIL prebuilt no-rebuild exit=$rc"; fi
else fail=$((fail+1)); echo "FAIL prebuilt no-rebuild build"; fi
set +e; (cd "$TMP/reg/papp" && "$TMP/pirbaba" build --prebuilt=never >/dev/null 2>&1); rc=$?; set -e
if [ "$rc" = 1 ]; then pass=$((pass+1)); echo "ok prebuilt=never forces source (broken source fails)"
else fail=$((fail+1)); echo "FAIL prebuilt=never rc=$rc"; fi
rm -rf "$TMP/reg/papp/vendor"
(cd "$TMP/reg/papp" && "$TMP/pirbaba" fetch --registry ../registry >/dev/null)
printf 'X' | dd of="$PRLIB" bs=1 seek=200 conv=notrunc 2>/dev/null
printf 'X' | dd of="$TMP/reg/papp/vendor/mathlib/prebuilt/x86_64-linux-elf-abi1.prlib" bs=1 seek=200 conv=notrunc 2>/dev/null
if (cd "$TMP/reg/papp" && rm -f papp && "$TMP/pirbaba" build >"$TMP/reg/ptamper.out" 2>/dev/null) \
   && grep -q 'prebuilt fallback, reason 1' "$TMP/reg/ptamper.out"; then
  set +e; "$TMP/reg/papp/papp"; rc=$?; set -e
  if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok prebuilt checksum tamper falls back to source exit 42"
  else fail=$((fail+1)); echo "FAIL prebuilt tamper exit=$rc"; fi
else fail=$((fail+1)); echo "FAIL prebuilt tamper fallback"; cat "$TMP/reg/ptamper.out" 2>/dev/null; fi
set +e; (cd "$TMP/reg/papp" && "$TMP/pirbaba" build --prebuilt=always >/dev/null 2>&1); rc=$?; set -e
if [ "$rc" = 1 ]; then pass=$((pass+1)); echo "ok prebuilt=always tampered artifact is error"
else fail=$((fail+1)); echo "FAIL prebuilt=always rc=$rc"; fi
rm -f "$PRLIB" "$TMP/reg/papp/vendor/mathlib/prebuilt/x86_64-linux-elf-abi1.prlib"
if (cd "$TMP/reg/papp" && rm -f papp && "$TMP/pirbaba" build >"$TMP/reg/pmissing.out" 2>/dev/null) \
   && grep -q 'prebuilt fallback, reason 7' "$TMP/reg/pmissing.out"; then
  set +e; "$TMP/reg/papp/papp"; rc=$?; set -e
  if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok prebuilt missing artifact falls back to source exit 42"
  else fail=$((fail+1)); echo "FAIL prebuilt missing exit=$rc"; fi
else fail=$((fail+1)); echo "FAIL prebuilt missing fallback"; cat "$TMP/reg/pmissing.out" 2>/dev/null; fi
if (cd "$TMP/reg/mathlib" && "$TMP/pirbaba" prokash --age_toiri --bhandar ../registry >/dev/null) \
   && test -f "$PRLIB"; then
  pass=$((pass+1)); echo "ok prebuilt banglish publish adds artifact to existing version"
else fail=$((fail+1)); echo "FAIL prebuilt banglish republish"; fi
mkdir -p "$TMP/reg/badlib/src"
printf '[package]\nname = "badlib"\nversion = "1.0.0"\nentry = "src/lib.prr"\n' > "$TMP/reg/badlib/pirbaba.toml"
printf 'decl unsafe fn ext_value() -> i64;\nfn bad_value() -> i64 { unsafe { return ext_value(); } }\n' > "$TMP/reg/badlib/src/lib.prr"
set +e; (cd "$TMP/reg/badlib" && "$TMP/pirbaba" publish --prebuilt --registry ../registry >"$TMP/reg/badlib.out" 2>/dev/null); rc=$?; set -e
if [ "$rc" = 0 ] && test -f "$TMP/reg/registry/badlib/1.0.0/src/lib.prr" \
   && test -f "$TMP/reg/registry/badlib/1.0.0/prebuilt/x86_64-linux-elf-abi1.prlib" \
   && grep -q 'note: prebuilt skipped badlib 1.0.0 (wasm32, ineligible for this target: ' "$TMP/reg/badlib.out"; then
  pass=$((pass+1)); echo "ok prebuilt decl surface native artifact + subset skip notes"
else fail=$((fail+1)); echo "FAIL prebuilt decl rc=$rc"; cat "$TMP/reg/badlib.out" 2>/dev/null; fi
# ---- binary Phase B: own ET_REL linker, generics/struct/enum/
# trait prebuilt, lockfile pin + artifact signature, HTTP prebuilt ----
mkdir -p "$TMP/reg/geolib/src" "$TMP/reg/gapp/src"
printf '[package]\nname = "geolib"\nversion = "1.0.0"\nentry = "src/lib.prr"\n' > "$TMP/reg/geolib/pirbaba.toml"
cat > "$TMP/reg/geolib/src/lib.prr" <<'EOF'
struct Point { x: i64, y: i64 }
enum Shape { Circle(i64), Square(i64) }
struct Pair<T> { a: T, b: T }
trait Area {
  fn area(&self) -> i64;
  fn double_area(&self) -> i64 { return self.area() * 2; }
}
impl Area for Point { fn area(&self) -> i64 { return self.x * self.y; } }
impl Point {
  fn origin() -> Point { return Point { x: 6, y: 7 }; }
  fn bump(&mut self) -> i64 { self.x = self.x + 1; return self.x; }
}
fn make_point(x: i64, y: i64) -> Point { return Point { x: x, y: y }; }
fn point_sum(p: &Point) -> i64 { return p.x + p.y; }
fn unit_shape() -> Shape { return Shape::Square(5); }
fn maybe() -> Option<i64> { return Some(9); }
fn ident<T>(v: T) -> T { return v; }
fn pair_sum(p: &Pair<i64>) -> i64 { return p.a + p.b; }
priv fn secret() -> i64 { return 3; }
fn with_secret() -> i64 { return secret() + 39; }
EOF
printf '[package]\nname = "gapp"\nversion = "0.1.0"\nentry = "src/main.prr"\noutput = "gapp"\n' > "$TMP/reg/gapp/pirbaba.toml"
cat > "$TMP/reg/gapp/src/main.prr" <<'EOF'
use geolib;
fn main() -> i64 {
  let mut total: i64 = 0;
  let p: Point = make_point(6, 7);
  if p.area() == 42 { total = total + 1; }
  if p.double_area() == 84 { total = total + 1; }
  if point_sum(&p) == 13 { total = total + 1; }
  let mut q: Point = Point::origin();
  if q.bump() == 7 { total = total + 1; }
  let s: Shape = unit_shape();
  let mut sv: i64 = 0;
  match s { Circle(r) => { sv = r; } Square(r) => { sv = r * 2; } }
  if sv == 10 { total = total + 1; }
  let m: Option<i64> = maybe();
  let mut mv: i64 = 0;
  match m { Some(v) => { mv = v; } None => { mv = 0; } }
  if mv == 9 { total = total + 1; }
  if ident::<i64>(11) == 11 { total = total + 1; }
  let pr = Pair { a: 4, b: 5 };
  if pair_sum(&pr) == 9 { total = total + 1; }
  if with_secret() == 42 { total = total + 1; }
  let d: &dyn Area = &p;
  if d.area() == 42 { total = total + 1; }
  if total == 10 { return 42; }
  return total;
}
EOF
GEOLIB="$TMP/reg/registry/geolib/1.0.0/prebuilt/x86_64-linux-elf-abi1.prlib"
if (cd "$TMP/reg/geolib" && env -i PIRBABA_SIGNING_KEY=testkey123 "$TMP/pirbaba" publish --prebuilt --registry ../registry >/dev/null) \
   && test -f "$GEOLIB" && test -f "$GEOLIB.signature" \
   && "$TMP/pirbaba" inspect "$GEOLIB" | grep -q '^checksum=sha256:[0-9a-f]*$' \
   && "$TMP/pirbaba" inspect "$GEOLIB" | grep -q '^signature=hmac-sha256:[0-9a-f]*$'; then
  pass=$((pass+1)); echo "ok generics/struct/enum/trait prebuilt publish signed (env -i, no cc) + inspect checksum/signature"
else fail=$((fail+1)); echo "FAIL geolib publish"; fi
if (cd "$TMP/reg/gapp" && env -i PIRBABA_SIGNING_KEY=testkey123 "$TMP/pirbaba" add geolib --registry ../registry >"$TMP/reg/gadd.out") \
   && grep -q 'signature verified' "$TMP/reg/gadd.out" \
   && grep -q '^prebuilt_target = "x86_64-linux-elf"$' "$TMP/reg/gapp/pirbaba.lock" \
   && grep -q '^prebuilt_abi = "1"$' "$TMP/reg/gapp/pirbaba.lock" \
   && grep -q '^prebuilt_checksum = "sha256:[0-9a-f]*"$' "$TMP/reg/gapp/pirbaba.lock" \
   && grep -q '^prebuilt_signature = "hmac-sha256:[0-9a-f]*"$' "$TMP/reg/gapp/pirbaba.lock" \
   && grep -q '^prebuilt_compiler = "0.13.1"$' "$TMP/reg/gapp/pirbaba.lock" \
   && grep -q "$(sha256sum "$GEOLIB" | cut -d' ' -f1)" "$TMP/reg/gapp/pirbaba.lock" \
   && (cd "$TMP/reg/gapp" && env -i PIRBABA_SIGNING_KEY=testkey123 "$TMP/pirbaba" build >/dev/null); then
  set +e; "$TMP/reg/gapp/gapp"; rc=$?; set -e
  if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok lockfile pins prebuilt checksum/signature/target/abi/compiler, build exit 42"
  else fail=$((fail+1)); echo "FAIL gapp exit=$rc"; fi
else fail=$((fail+1)); echo "FAIL gapp add/lock"; cat "$TMP/reg/gadd.out" 2>/dev/null; fi
printf 'fn broken( {\n' > "$TMP/reg/gapp/vendor/geolib/src/lib.prr"
if (cd "$TMP/reg/gapp" && rm -f gapp && env -i PIRBABA_SIGNING_KEY=testkey123 "$TMP/pirbaba" build >/dev/null); then
  set +e; "$TMP/reg/gapp/gapp"; rc=$?; set -e
  if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok mixed prebuilt no-rebuild: broken vendor source builds exit 42 (no cc)"
  else fail=$((fail+1)); echo "FAIL mixed no-rebuild exit=$rc"; fi
else fail=$((fail+1)); echo "FAIL mixed no-rebuild build"; fi
# ---- R31: generated big library prebuilt partition (sibling
# use/mod, >64 concrete fns, long names, block comment, // in
# string, generic/struct/trait templates, 12-param fn) ----
mkdir -p "$TMP/reg/biglib/src" "$TMP/reg/bigapp/src"
printf '[package]\nname = "biglib"\nversion = "1.0.0"\nentry = "src/lib.prr"\n' > "$TMP/reg/biglib/pirbaba.toml"
printf 'fn helper_value() -> i64 { return 40; }\n' > "$TMP/reg/biglib/src/helper.prr"
printf 'fn extra_value() -> i64 { return 1; }\n' > "$TMP/reg/biglib/src/extra.prr"
{ printf '/* block { } // comment */\nuse helper;\nmod extra;\n'
  printf 'struct BigBox { v: i64 }\nstruct BigPair<T> { a: T, b: T }\n'
  printf 'trait BigShow { fn show(&self) -> i64; }\n'
  printf 'impl BigShow for BigBox { fn show(&self) -> i64 { return self.v; } }\n'
  printf 'fn big_ident<T>(v: T) -> T { return v; }\n'
  printf 'fn big_url() -> &str { return "https://example.com//path"; }\n'
  i=0
  while [ $i -lt 100 ]; do
    printf '// compute fn %s with // slashes\nfn compute_value_number_%s_with_a_long_descriptive_name(x: i64) -> i64 { return x + %s; }\n' "$i" "$i" $((i % 7))
    i=$((i+1))
  done
  printf 'fn twelve(a: i64, b: i64, c: i64, d: i64, e: i64, f: i64, g: i64, h: i64, i: i64, j: i64, k: i64, l: i64) -> i64 { return a+b+c+d+e+f+g+h+i+j+k+l; }\n'
  printf 'fn a_very_long_function_name_that_goes_on_and_on_with_many_descriptive_words_to_exceed_the_old_partition_name_cap_of_one_hundred_and_twenty_bytes_for_sure_yes() -> i64 { return 1; }\n'
  printf 'fn big_selftest() -> i64 { if twelve(1,1,1,1,1,1,1,1,1,1,1,1) != 12 { return 0; } if big_ident::<i64>(3) != 3 { return 0; } return 1; }\n'
  printf 'fn big_total() -> i64 { return helper_value() + extra_value() + a_very_long_function_name_that_goes_on_and_on_with_many_descriptive_words_to_exceed_the_old_partition_name_cap_of_one_hundred_and_twenty_bytes_for_sure_yes(); }\n'
} > "$TMP/reg/biglib/src/lib.prr"
printf '[package]\nname = "bigapp"\nversion = "0.1.0"\nentry = "src/main.prr"\noutput = "bigapp"\n' > "$TMP/reg/bigapp/pirbaba.toml"
printf 'use biglib;\nfn main() -> i64 { if big_selftest() != 1 { return 1; } let b: BigBox = BigBox { v: 5 }; if b.show() != 5 { return 2; } return big_total(); }\n' > "$TMP/reg/bigapp/src/main.prr"
if (cd "$TMP/reg/biglib" && "$TMP/pirbaba" publish --prebuilt --registry ../registry >/dev/null 2>"$TMP/reg/bigpub.err") \
   && test -f "$TMP/reg/registry/biglib/1.0.0/prebuilt/x86_64-linux-elf-abi1.prlib" \
   && (cd "$TMP/reg/bigapp" && "$TMP/pirbaba" add biglib --registry ../registry >/dev/null) \
   && (cd "$TMP/reg/bigapp" && "$TMP/pirbaba" build >/dev/null); then
  set +e; "$TMP/reg/bigapp/bigapp"; rc=$?; set -e
  if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok R31 biglib sibling use/mod prebuilt publish+consumer exit 42"
  else fail=$((fail+1)); echo "FAIL bigapp exit=$rc"; fi
else fail=$((fail+1)); echo "FAIL biglib publish/add/build"; cat "$TMP/reg/bigpub.err" 2>/dev/null; fi
printf 'fn broken( {\n' > "$TMP/reg/bigapp/vendor/biglib/src/lib.prr"
printf 'fn broken( {\n' > "$TMP/reg/bigapp/vendor/biglib/src/helper.prr"
if (cd "$TMP/reg/bigapp" && rm -f bigapp && "$TMP/pirbaba" build >/dev/null); then
  set +e; "$TMP/reg/bigapp/bigapp"; rc=$?; set -e
  if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok R31 biglib no-rebuild: broken vendor entry+sibling builds exit 42"
  else fail=$((fail+1)); echo "FAIL biglib no-rebuild exit=$rc"; fi
else fail=$((fail+1)); echo "FAIL biglib no-rebuild build"; fi
# ---- CL51: clap-scale prebuilt (asm transform/artifact past the
# old 4MiB caps, reason 16) publishes, consumer uses it with
# broken vendor source, retry does not claim corrupt artifact ----
mkdir -p "$TMP/reg/hugelib2/src" "$TMP/reg/hugeapp/src"
printf '[package]\nname = "hugelib2"\nversion = "1.0.0"\nentry = "src/lib.prr"\n' > "$TMP/reg/hugelib2/pirbaba.toml"
{ i=0
  while [ $i -lt 180 ]; do
    printf 'fn g_%s(x: i64) -> i64 { let mut s: i64 = x;\n' $i
    j=0
    while [ $j -lt 120 ]; do
      printf 'if s > %s { s = s - %s; } else { s = s + %s; }\n' $((1000+j)) $((j%13+1)) $((j%7+1))
      j=$((j+1))
    done
    printf 'return s; }\n'
    i=$((i+1))
  done
  printf 'fn huge_answer() -> i64 { if g_0(1) < 0 { return 0; } return 42; }\n'
} > "$TMP/reg/hugelib2/src/lib.prr"
printf '[package]\nname = "hugeapp"\nversion = "0.1.0"\nentry = "src/main.prr"\noutput = "hugeapp"\n' > "$TMP/reg/hugeapp/pirbaba.toml"
printf 'use hugelib2;\nfn main() -> i64 { return huge_answer(); }\n' > "$TMP/reg/hugeapp/src/main.prr"
if (cd "$TMP/reg/hugelib2" && "$TMP/pirbaba" publish --prebuilt --registry ../registry >"$TMP/reg/hugepub.out" 2>"$TMP/reg/hugepub.err") \
   && test -f "$TMP/reg/registry/hugelib2/1.0.0/prebuilt/x86_64-linux-elf-abi1.prlib" \
   && [ "$(wc -c < "$TMP/reg/registry/hugelib2/1.0.0/prebuilt/x86_64-linux-elf-abi1.prlib")" -gt 4194304 ] \
   && (cd "$TMP/reg/hugeapp" && "$TMP/pirbaba" add hugelib2 --registry ../registry >/dev/null) \
   && (cd "$TMP/reg/hugeapp" && "$TMP/pirbaba" build >/dev/null); then
  set +e; "$TMP/reg/hugeapp/hugeapp"; rc=$?; set -e
  if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok CL51 hugelib2 >4MiB prebuilt publish+consumer exit 42"
  else fail=$((fail+1)); echo "FAIL CL51 hugeapp exit=$rc"; fi
else fail=$((fail+1)); echo "FAIL CL51 hugelib2 publish/add/build"; cat "$TMP/reg/hugepub.err" 2>/dev/null; fi
printf 'fn broken( {\n' > "$TMP/reg/hugeapp/vendor/hugelib2/src/lib.prr"
if (cd "$TMP/reg/hugeapp" && rm -f hugeapp && "$TMP/pirbaba" build >/dev/null 2>&1); then
  set +e; "$TMP/reg/hugeapp/hugeapp"; rc=$?; set -e
  if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok CL51 hugelib2 no-rebuild: broken vendor source builds exit 42"
  else fail=$((fail+1)); echo "FAIL CL51 hugeapp no-rebuild exit=$rc"; fi
else fail=$((fail+1)); echo "FAIL CL51 hugeapp no-rebuild build"; fi
set +e; (cd "$TMP/reg/hugelib2" && "$TMP/pirbaba" publish --prebuilt --registry ../registry >"$TMP/reg/hugeretry.out" 2>"$TMP/reg/hugeretry.err"); rc=$?; set -e
if [ "$rc" = 1 ] && grep -q 'already published' "$TMP/reg/hugeretry.err" && ! grep -q 'corrupt' "$TMP/reg/hugeretry.err"; then
  pass=$((pass+1)); echo "ok CL51 retry names already-published, not corrupt artifact"
else fail=$((fail+1)); echo "FAIL CL51 retry rc=$rc"; cat "$TMP/reg/hugeretry.err" 2>/dev/null; fi
set +e; (cd "$TMP/reg/gapp" && PIRBABA_SIGNING_KEY=wrongkey "$TMP/pirbaba" fetch --registry ../registry >/dev/null 2>&1); rc=$?; set -e
if [ "$rc" = 1 ]; then pass=$((pass+1)); echo "ok wrong signing key fetch rejected (source+prebuilt signature)"
else fail=$((fail+1)); echo "FAIL wrong key rc=$rc"; fi
# lock-pin tamper: replace registry+vendor artifact with another valid
# artifact (mathlib) -> whole-file checksum != lock pin, reason 8
cp "$TMP/reg/registry/mathlib/1.0.0/prebuilt/x86_64-linux-elf-abi1.prlib" "$TMP/reg/geolib-good.prlib"
cp "$GEOLIB" "$TMP/reg/geolib-orig.prlib"
cp "$TMP/reg/geolib-good.prlib" "$GEOLIB"
cp "$TMP/reg/geolib-good.prlib" "$TMP/reg/gapp/vendor/geolib/prebuilt/x86_64-linux-elf-abi1.prlib"
cp "$TMP/reg/geolib/src/lib.prr" "$TMP/reg/gapp/vendor/geolib/src/lib.prr"
if (cd "$TMP/reg/gapp" && rm -f gapp && "$TMP/pirbaba" build >"$TMP/reg/gpin.out" 2>/dev/null) \
   && grep -q 'prebuilt fallback, reason 4' "$TMP/reg/gpin.out"; then
  set +e; "$TMP/reg/gapp/gapp"; rc=$?; set -e
  if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok swapped artifact rejected by identity/pin, source fallback exit 42"
  else fail=$((fail+1)); echo "FAIL pin swap exit=$rc"; fi
else fail=$((fail+1)); echo "FAIL pin swap"; cat "$TMP/reg/gpin.out" 2>/dev/null; fi
cp "$TMP/reg/geolib-orig.prlib" "$GEOLIB"
set +e; (cd "$TMP/reg/gapp" && "$TMP/pirbaba" fetch --registry ../registry >/dev/null 2>&1); rc=$?; set -e
if [ "$rc" = 0 ]; then pass=$((pass+1)); echo "ok restored artifact fetches against lock pin"
else fail=$((fail+1)); echo "FAIL restore fetch rc=$rc"; fi
# own ET_REL emitter + linker: --obj, --link *.o, duplicate/unresolved/
# malformed object diagnostics, all without cc
mkdir -p "$TMP/reg/link"
printf 'fn helper() -> i64 { return 40; }\n' > "$TMP/reg/link/helper.prr"
printf 'decl unsafe fn helper() -> i64;\nfn main() -> i64 { unsafe { return helper() + 2; } }\n' > "$TMP/reg/link/main.prr"
if env -i "$TMP/pirbaba" build --obj "$TMP/reg/link/helper.prr" "$TMP/reg/link/helper.o" \
   && env -i "$TMP/pirbaba" build "$TMP/reg/link/main.prr" "$TMP/reg/link/app" --link "$TMP/reg/link/helper.o"; then
  set +e; "$TMP/reg/link/app"; rc=$?; set -e
  if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok own ET_REL --obj + --link *.o own linker exit 42 (env -i, no cc)"
  else fail=$((fail+1)); echo "FAIL own link exit=$rc"; fi
else fail=$((fail+1)); echo "FAIL own link build"; fi
printf 'fn helper() -> i64 { return 1; }\nfn main() -> i64 { return helper(); }\n' > "$TMP/reg/link/dup.prr"
set +e; env -i "$TMP/pirbaba" build "$TMP/reg/link/dup.prr" "$TMP/reg/link/dup" --link "$TMP/reg/link/helper.o" >"$TMP/reg/link/dup.out" 2>&1; rc=$?; set -e
printf 'decl unsafe fn nosuchfn() -> i64;\nfn main() -> i64 { unsafe { return nosuchfn(); } }\n' > "$TMP/reg/link/unres.prr"
set +e; env -i "$TMP/pirbaba" build "$TMP/reg/link/unres.prr" "$TMP/reg/link/unres" --link "$TMP/reg/link/helper.o" >"$TMP/reg/link/unres.out" 2>&1; rc2=$?; set -e
printf 'not an elf object at all........' > "$TMP/reg/link/bad.o"
set +e; env -i "$TMP/pirbaba" build "$TMP/reg/link/main.prr" "$TMP/reg/link/badapp" --link "$TMP/reg/link/bad.o" >"$TMP/reg/link/bad.out" 2>&1; rc3=$?; set -e
if [ "$rc" = 1 ] && [ "$rc2" = 1 ] && [ "$rc3" = 1 ] \
   && grep -q 'linker error' "$TMP/reg/link/dup.out" \
   && grep -q 'linker error' "$TMP/reg/link/unres.out" \
   && grep -q 'linker error' "$TMP/reg/link/bad.out"; then
  pass=$((pass+1)); echo "ok own linker duplicate/unresolved/malformed ET_REL clean trilingual errors"
else fail=$((fail+1)); echo "FAIL linker errors rc=$rc/$rc2/$rc3"; cat "$TMP/reg/link/dup.out" "$TMP/reg/link/unres.out" "$TMP/reg/link/bad.out" 2>/dev/null; fi

# ---- multi-target prebuilt + Ed25519 public-key signing ----
EDSEED=9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60
EDPUB=d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a
if "$TMP/pirbaba" keygen >"$TMP/reg/keygen.out" \
   && grep -Eq 'seed \(secret, PIRBABA_ED25519_SEED\)=[0-9a-f]{64}$' "$TMP/reg/keygen.out" \
   && grep -Eq 'pubkey \(PIRBABA_ED25519_PUBKEY\)=[0-9a-f]{64}$' "$TMP/reg/keygen.out" \
   && "$TMP/pirbaba" chabi_banao | grep -Eq 'bij \(gopon, PIRBABA_ED25519_SEED\)=[0-9a-f]{64}$' \
   && "$TMP/pirbaba" চাবি_বানাও | grep -Eq 'PIRBABA_ED25519_PUBKEY\)=[0-9a-f]{64}$'; then
  pass=$((pass+1)); echo "ok ed25519 keygen trilingual seed/pubkey hex"
else fail=$((fail+1)); echo "FAIL ed25519 keygen"; cat "$TMP/reg/keygen.out" 2>/dev/null; fi
mkdir -p "$TMP/reg/scalarlib/src" "$TMP/reg/sapp/src" "$TMP/reg/sapp2/src"
printf '[package]\nname = "scalarlib"\nversion = "1.0.0"\nentry = "src/lib.prr"\n' > "$TMP/reg/scalarlib/pirbaba.toml"
printf 'fn add(a: i64, b: i64) -> i64 { return a + b; }\nfn answer() -> i64 { return 42; }\nfn fib(n: i64) -> i64 { if n < 2 { return n; } return fib(n - 1) + fib(n - 2); }\nfn loop_sum(n: i64) -> i64 { let mut s: i64 = 0; let mut i: i64 = 1; while i <= n { s = s + i; i = i + 1; } return s; }\n' > "$TMP/reg/scalarlib/src/lib.prr"
printf '[package]\nname = "sapp"\nversion = "0.1.0"\nentry = "src/main.prr"\noutput = "sapp"\n' > "$TMP/reg/sapp/pirbaba.toml"
printf 'use scalarlib;\nfn main() -> i64 { return add(20, 22); }\n' > "$TMP/reg/sapp/src/main.prr"
cp "$TMP/reg/sapp/pirbaba.toml" "$TMP/reg/sapp2/pirbaba.toml"
cp "$TMP/reg/sapp/src/main.prr" "$TMP/reg/sapp2/src/main.prr"
SCALAR_PRE="$TMP/reg/registry/scalarlib/1.0.0/prebuilt"
if (cd "$TMP/reg/scalarlib" && "$TMP/pirbaba" publish --prebuilt --registry ../registry --sign-seed "$EDSEED" >"$TMP/reg/scalar-pub.out") \
   && grep -q '^published prebuilt scalarlib 1.0.0 (aarch64-linux, abi 1)$' "$TMP/reg/scalar-pub.out" \
   && grep -q '^published prebuilt scalarlib 1.0.0 (wasm32, abi 1)$' "$TMP/reg/scalar-pub.out" \
   && grep -q '^published prebuilt scalarlib 1.0.0 (x86_64-windows, abi 1)$' "$TMP/reg/scalar-pub.out" \
   && grep -q '^published prebuilt scalarlib 1.0.0 (x86_64-macos, abi 1)$' "$TMP/reg/scalar-pub.out" \
   && test -f "$SCALAR_PRE/x86_64-linux-elf-abi1.prlib" \
   && test -f "$SCALAR_PRE/aarch64-linux-abi1.prlib" \
   && test -f "$SCALAR_PRE/wasm32-abi1.prlib" \
   && test -f "$SCALAR_PRE/x86_64-windows-abi1.prlib" \
   && test -f "$SCALAR_PRE/x86_64-macos-abi1.prlib" \
   && grep -Eq '^ed25519:[0-9a-f]{64}:[0-9a-f]{128}$' "$SCALAR_PRE/wasm32-abi1.prlib.signature" \
   && grep -Eq '^ed25519:[0-9a-f]{64}:[0-9a-f]{128}$' "$TMP/reg/registry/scalarlib/1.0.0/.pirbaba-signature" \
   && "$TMP/pirbaba" inspect "$SCALAR_PRE/aarch64-linux-abi1.prlib" | grep -q '^obj_format=arm64-asm$' \
   && "$TMP/pirbaba" inspect "$SCALAR_PRE/wasm32-abi1.prlib" | grep -q '^target=wasm32$' \
   && "$TMP/pirbaba" inspect "$SCALAR_PRE/x86_64-windows-abi1.prlib" | grep -q '^obj_format=pe32plus-dll$' \
   && "$TMP/pirbaba" inspect "$SCALAR_PRE/x86_64-macos-abi1.prlib" | grep -q '^obj_format=macho-dylib$' \
   && "$TMP/pirbaba" inspect "$SCALAR_PRE/x86_64-macos-abi1.prlib" | grep -Eq '^signature=ed25519:[0-9a-f]{64}:[0-9a-f]{128}$'; then
  pass=$((pass+1)); echo "ok multi-target publish five artifacts + ed25519 sidecars + inspect"
else fail=$((fail+1)); echo "FAIL multi-target publish"; cat "$TMP/reg/scalar-pub.out" 2>/dev/null; fi
if "$TMP/pirbaba" extract "$SCALAR_PRE/wasm32-abi1.prlib" "$TMP/reg/scalar.wasm" >/dev/null \
   && "$TMP/pirbaba" ber_koro "$SCALAR_PRE/aarch64-linux-abi1.prlib" "$TMP/reg/scalar.s" >/dev/null \
   && "$TMP/pirbaba" বের_করো "$SCALAR_PRE/x86_64-windows-abi1.prlib" "$TMP/reg/scalar.dll" >/dev/null \
   && "$TMP/pirbaba" extract "$SCALAR_PRE/x86_64-macos-abi1.prlib" "$TMP/reg/scalar.dylib" >/dev/null \
   && "$TMP/pirbaba" extract "$SCALAR_PRE/x86_64-linux-elf-abi1.prlib" "$TMP/reg/scalar.o" >/dev/null \
   && grep -q '^\.globl "add"$' "$TMP/reg/scalar.s" \
   && grep -q '^"answer":$' "$TMP/reg/scalar.s" \
   && [ "$(od -An -tx1 -N2 "$TMP/reg/scalar.dll" | tr -d ' \n')" = "4d5a" ] \
   && [ "$(od -An -tx1 -N4 "$TMP/reg/scalar.dylib" | tr -d ' \n')" = "cffaedfe" ] \
   && [ "$(od -An -tx1 -N4 "$TMP/reg/scalar.o" | tr -d ' \n')" = "7f454c46" ] \
   && [ "$(od -An -tx1 -N4 "$TMP/reg/scalar.wasm" | tr -d ' \n')" = "0061736d" ]; then
  if command -v node >/dev/null 2>&1; then
    if node -e "const fs=require('fs');WebAssembly.instantiate(fs.readFileSync(process.argv[1]),{}).then(r=>{const e=r.instance.exports;if(e.add(20n,22n)!==42n||e.answer()!==42n||e.fib(15n)!==610n||e.loop_sum(9n)!==45n)process.exit(1);}).catch(()=>process.exit(1));" "$TMP/reg/scalar.wasm"; then
      pass=$((pass+1)); echo "ok extract five targets trilingual, wasm exports run in node (add/answer/fib/loop_sum)"
    else fail=$((fail+1)); echo "FAIL extract wasm node run"; fi
  else
    pass=$((pass+1)); echo "ok extract five targets trilingual magic/asm (node absent, wasm run skipped)"
  fi
else fail=$((fail+1)); echo "FAIL extract multi-target"; fi
if "$TMP/pirbaba" build --target-lib arm64 "$TMP/reg/scalarlib/src/lib.prr" "$TMP/reg/direct.s" \
   && "$TMP/pirbaba" build --target-lib wasm "$TMP/reg/scalarlib/src/lib.prr" "$TMP/reg/direct.wasm" \
   && "$TMP/pirbaba" banao --lokkho-lib windows "$TMP/reg/scalarlib/src/lib.prr" "$TMP/reg/direct.dll" \
   && "$TMP/pirbaba" বানাও --লক্ষ্য-লিব macos "$TMP/reg/scalarlib/src/lib.prr" "$TMP/reg/direct.dylib" \
   && grep -q '^\.globl "fib"$' "$TMP/reg/direct.s" \
   && [ "$(od -An -tx1 -N2 "$TMP/reg/direct.dll" | tr -d ' \n')" = "4d5a" ] \
   && [ "$(od -An -tx1 -N4 "$TMP/reg/direct.dylib" | tr -d ' \n')" = "cffaedfe" ]; then
  pass=$((pass+1)); echo "ok build --target-lib arm64/wasm/windows/macos trilingual flags"
else fail=$((fail+1)); echo "FAIL target-lib direct"; fi
WASM_SHA=$(sha256sum "$SCALAR_PRE/wasm32-abi1.prlib" | cut -d' ' -f1)
if (cd "$TMP/reg/sapp" && "$TMP/pirbaba" add scalarlib --registry ../registry --verify-pubkey "$EDPUB" >"$TMP/reg/sadd.out") \
   && grep -q 'signature verified scalarlib 1.0.0' "$TMP/reg/sadd.out" \
   && grep -q '^prebuilt scalarlib 1.0.0 (wasm32, abi 1)$' "$TMP/reg/sadd.out" \
   && grep -q "^prebuilt_wasm32_checksum = \"sha256:$WASM_SHA\"$" "$TMP/reg/sapp/pirbaba.lock" \
   && grep -Eq '^prebuilt_aarch64-linux_signature = "ed25519:[0-9a-f]{64}:[0-9a-f]{128}"$' "$TMP/reg/sapp/pirbaba.lock" \
   && grep -Eq '^prebuilt_x86_64-windows_signature = "ed25519:' "$TMP/reg/sapp/pirbaba.lock" \
   && grep -Eq '^prebuilt_x86_64-macos_signature = "ed25519:' "$TMP/reg/sapp/pirbaba.lock" \
   && test -f "$TMP/reg/sapp/vendor/scalarlib/prebuilt/wasm32-abi1.prlib" \
   && test -f "$TMP/reg/sapp/vendor/scalarlib/prebuilt/x86_64-windows-abi1.prlib.signature" \
   && (cd "$TMP/reg/sapp" && "$TMP/pirbaba" build --verify-pubkey "$EDPUB" >/dev/null); then
  set +e; "$TMP/reg/sapp/sapp"; rc=$?; set -e
  if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok ed25519 add/build lock multi pins + vendor artifacts exit 42"
  else fail=$((fail+1)); echo "FAIL scalar app exit=$rc"; fi
else fail=$((fail+1)); echo "FAIL scalar add/build"; cat "$TMP/reg/sadd.out" 2>/dev/null; fi
set +e; (cd "$TMP/reg/sapp2" && "$TMP/pirbaba" add scalarlib --registry ../registry --verify-pubkey 0000000000000000000000000000000000000000000000000000000000000000 >/dev/null 2>&1); rc=$?; set -e
set +e; (cd "$TMP/reg/sapp" && "$TMP/pirbaba" build --verify-pubkey 0000000000000000000000000000000000000000000000000000000000000000 >/dev/null 2>&1); rc2=$?; set -e
if [ "$rc" = 1 ] && [ "$rc2" = 1 ]; then pass=$((pass+1)); echo "ok ed25519 wrong trusted pubkey rejected on add and build"
else fail=$((fail+1)); echo "FAIL ed25519 wrong pubkey rc=$rc/$rc2"; fi
cp "$SCALAR_PRE/wasm32-abi1.prlib.signature" "$TMP/reg/wasm-sig.bak"
printf 'ed25519:%s:%s\n' "$EDPUB" "00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000" > "$SCALAR_PRE/wasm32-abi1.prlib.signature"
set +e; (cd "$TMP/reg/sapp2" && "$TMP/pirbaba" add scalarlib --registry ../registry --verify-pubkey "$EDPUB" >/dev/null 2>&1); rc=$?; set -e
cp "$TMP/reg/wasm-sig.bak" "$SCALAR_PRE/wasm32-abi1.prlib.signature"
if [ "$rc" = 1 ]; then pass=$((pass+1)); echo "ok ed25519 tampered artifact sidecar rejected on add"
else fail=$((fail+1)); echo "FAIL ed25519 tampered sidecar rc=$rc"; fi
# native missing: source fallback still copies multi-target artifacts;
# --prebuilt=never copies none of them
cp "$SCALAR_PRE/x86_64-linux-elf-abi1.prlib" "$TMP/reg/scalar-native.bak"
rm -f "$SCALAR_PRE/x86_64-linux-elf-abi1.prlib"
rm -rf "$TMP/reg/sapp/vendor"
if (cd "$TMP/reg/sapp" && "$TMP/pirbaba" fetch --registry ../registry --verify-pubkey "$EDPUB" >"$TMP/reg/sfallback.out") \
   && grep -q 'prebuilt fallback, reason 7' "$TMP/reg/sfallback.out" \
   && grep -q '^prebuilt scalarlib 1.0.0 (wasm32, abi 1)$' "$TMP/reg/sfallback.out" \
   && test -f "$TMP/reg/sapp/vendor/scalarlib/prebuilt/wasm32-abi1.prlib" \
   && (cd "$TMP/reg/sapp" && rm -f sapp && "$TMP/pirbaba" build --verify-pubkey "$EDPUB" >/dev/null); then
  set +e; "$TMP/reg/sapp/sapp"; rc=$?; set -e
  if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok native missing fallback to source, multi artifacts still copied exit 42"
  else fail=$((fail+1)); echo "FAIL native fallback exit=$rc"; fi
else fail=$((fail+1)); echo "FAIL native fallback multi copy"; cat "$TMP/reg/sfallback.out" 2>/dev/null; fi
rm -rf "$TMP/reg/sapp/vendor/scalarlib/prebuilt"
if (cd "$TMP/reg/sapp" && rm -f sapp && "$TMP/pirbaba" build --prebuilt=never --verify-pubkey "$EDPUB" >"$TMP/reg/snever.out") \
   && ! grep -q '(wasm32, abi 1)' "$TMP/reg/snever.out" \
   && test ! -f "$TMP/reg/sapp/vendor/scalarlib/prebuilt/wasm32-abi1.prlib"; then
  set +e; "$TMP/reg/sapp/sapp"; rc=$?; set -e
  if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok prebuilt=never copies no multi artifacts, source exit 42"
  else fail=$((fail+1)); echo "FAIL prebuilt=never scalar exit=$rc"; fi
else fail=$((fail+1)); echo "FAIL prebuilt=never multi"; cat "$TMP/reg/snever.out" 2>/dev/null; fi
cp "$TMP/reg/scalar-native.bak" "$SCALAR_PRE/x86_64-linux-elf-abi1.prlib"
# lock sort keeps multi pins attached to the right package
mkdir -p "$TMP/reg/aardvarklib/src" "$TMP/reg/sortapp/src"
printf '[package]\nname = "aardvarklib"\nversion = "1.0.0"\nentry = "src/lib.prr"\n' > "$TMP/reg/aardvarklib/pirbaba.toml"
printf 'fn aardvark_value() -> i64 { return 7; }\n' > "$TMP/reg/aardvarklib/src/lib.prr"
printf '[package]\nname = "sortapp"\nversion = "0.1.0"\nentry = "src/main.prr"\noutput = "sortapp"\n\n[dependencies]\nscalarlib = "^1.0.0"\naardvarklib = "^1.0.0"\n' > "$TMP/reg/sortapp/pirbaba.toml"
printf 'use scalarlib;\nuse aardvarklib;\nfn main() -> i64 { return add(aardvark_value(), 35); }\n' > "$TMP/reg/sortapp/src/main.prr"
AARD_SHA=$(cd "$TMP/reg/aardvarklib" && "$TMP/pirbaba" publish --prebuilt --registry ../registry --sign-seed "$EDSEED" >/dev/null && sha256sum ../registry/aardvarklib/1.0.0/prebuilt/wasm32-abi1.prlib | cut -d' ' -f1)
if (cd "$TMP/reg/sortapp" && "$TMP/pirbaba" update --registry ../registry --verify-pubkey "$EDPUB" >/dev/null) \
   && grep -A30 'name = "aardvarklib"' "$TMP/reg/sortapp/pirbaba.lock" | grep -q "^prebuilt_wasm32_checksum = \"sha256:$AARD_SHA\"$" \
   && grep -A30 'name = "scalarlib"' "$TMP/reg/sortapp/pirbaba.lock" | grep -q "^prebuilt_wasm32_checksum = \"sha256:$WASM_SHA\"$" \
   && (cd "$TMP/reg/sortapp" && "$TMP/pirbaba" build --verify-pubkey "$EDPUB" >/dev/null); then
  set +e; "$TMP/reg/sortapp/sortapp"; rc=$?; set -e
  if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok lock sort keeps multi pins attached per package exit 42"
  else fail=$((fail+1)); echo "FAIL sortapp exit=$rc"; fi
else fail=$((fail+1)); echo "FAIL lock sort multi pins"; fi
# local add-prebuilt-to-existing (unsigned) then sign-later (ed25519)
mkdir -p "$TMP/reg/latelib/src" "$TMP/reg/lateapp/src"
printf '[package]\nname = "latelib"\nversion = "1.0.0"\nentry = "src/lib.prr"\n' > "$TMP/reg/latelib/pirbaba.toml"
cp "$TMP/reg/scalarlib/src/lib.prr" "$TMP/reg/latelib/src/lib.prr"
printf '[package]\nname = "lateapp"\nversion = "0.1.0"\nentry = "src/main.prr"\noutput = "lateapp"\n' > "$TMP/reg/lateapp/pirbaba.toml"
printf 'use latelib;\nfn main() -> i64 { return answer(); }\n' > "$TMP/reg/lateapp/src/main.prr"
if (cd "$TMP/reg/latelib" && "$TMP/pirbaba" publish --registry ../registry >/dev/null) \
   && (cd "$TMP/reg/lateapp" && "$TMP/pirbaba" add latelib --registry ../registry >/dev/null) \
   && ! grep -q '^prebuilt_' "$TMP/reg/lateapp/pirbaba.lock" \
   && (cd "$TMP/reg/latelib" && "$TMP/pirbaba" publish --prebuilt --registry ../registry >"$TMP/reg/late-add.out") \
   && grep -q '^published prebuilt latelib 1.0.0 (wasm32, abi 1)$' "$TMP/reg/late-add.out" \
   && test ! -f "$TMP/reg/registry/latelib/1.0.0/prebuilt/wasm32-abi1.prlib.signature" \
   && (cd "$TMP/reg/lateapp" && "$TMP/pirbaba" update --registry ../registry >/dev/null) \
   && grep -q '^prebuilt_wasm32_checksum' "$TMP/reg/lateapp/pirbaba.lock" \
   && ! grep -q '^prebuilt_wasm32_signature' "$TMP/reg/lateapp/pirbaba.lock" \
   && (cd "$TMP/reg/latelib" && "$TMP/pirbaba" publish --prebuilt --registry ../registry --sign-seed "$EDSEED" >"$TMP/reg/late-sign.out") \
   && grep -q '^signed prebuilt latelib 1.0.0 (wasm32, abi 1)$' "$TMP/reg/late-sign.out" \
   && grep -q '^signed prebuilt latelib 1.0.0 (x86_64-macos, abi 1)$' "$TMP/reg/late-sign.out" \
   && (cd "$TMP/reg/lateapp" && "$TMP/pirbaba" update --registry ../registry --verify-pubkey "$EDPUB" >/dev/null) \
   && grep -Eq '^prebuilt_wasm32_signature = "ed25519:' "$TMP/reg/lateapp/pirbaba.lock" \
   && test -f "$TMP/reg/lateapp/vendor/latelib/prebuilt/wasm32-abi1.prlib.signature"; then
  pass=$((pass+1)); echo "ok local add-prebuilt-to-existing unsigned, then ed25519 sign-later all targets"
else fail=$((fail+1)); echo "FAIL local late/sign-later"; cat "$TMP/reg/late-add.out" "$TMP/reg/late-sign.out" 2>/dev/null; fi
set +e; (cd "$TMP/reg/latelib" && "$TMP/pirbaba" publish --prebuilt --registry ../registry --sign-seed "$EDSEED" >/dev/null 2>&1); rc=$?; set -e
if [ "$rc" = 1 ]; then pass=$((pass+1)); echo "ok local duplicate signed multi publish immutable rejected"
else fail=$((fail+1)); echo "FAIL local duplicate multi rc=$rc"; fi
# subset-ineligible surface: native artifact only, honest skip notes
mkdir -p "$TMP/reg/skiplib/src"
printf '[package]\nname = "skiplib"\nversion = "1.0.0"\nentry = "src/lib.prr"\n' > "$TMP/reg/skiplib/pirbaba.toml"
printf 'fn greet(s: &str) -> i64 { return s.len(); }\nfn half(x: f64) -> f64 { return x / 2.0; }\n' > "$TMP/reg/skiplib/src/lib.prr"
if (cd "$TMP/reg/skiplib" && "$TMP/pirbaba" publish --prebuilt --registry ../registry >"$TMP/reg/skip.out") \
   && grep -q 'note: prebuilt skipped skiplib 1.0.0 (wasm32, ineligible for this target: ' "$TMP/reg/skip.out" \
   && grep -q 'note: prebuilt skipped skiplib 1.0.0 (aarch64-linux, ineligible for this target: ' "$TMP/reg/skip.out" \
   && test -f "$TMP/reg/registry/skiplib/1.0.0/prebuilt/x86_64-linux-elf-abi1.prlib" \
   && test ! -f "$TMP/reg/registry/skiplib/1.0.0/prebuilt/wasm32-abi1.prlib" \
   && test ! -f "$TMP/reg/registry/skiplib/1.0.0/prebuilt/aarch64-linux-abi1.prlib"; then
  pass=$((pass+1)); echo "ok subset-ineligible publish native only with honest skip notes"
else fail=$((fail+1)); echo "FAIL subset skip"; cat "$TMP/reg/skip.out" 2>/dev/null; fi
# subset-only package (extern block): native skipped, windows
# artifact published, publish still succeeds (gui_win32 shape)
mkdir -p "$TMP/reg/winlib/src"
printf '[package]\nname = "winlib"\nversion = "1.0.0"\nentry = "src/lib.prr"\n' > "$TMP/reg/winlib/pirbaba.toml"
printf 'extern "kernel32.dll" { fn GetTickCount() -> i64; }\nfn win_answer() -> i64 { return 42; }\n' > "$TMP/reg/winlib/src/lib.prr"
if (cd "$TMP/reg/winlib" && "$TMP/pirbaba" publish --prebuilt --registry ../registry >"$TMP/reg/winlib.out" 2>/dev/null) \
   && grep -q 'note: prebuilt skipped winlib 1.0.0 (x86_64-linux-elf, ineligible for this target: ' "$TMP/reg/winlib.out" \
   && test -f "$TMP/reg/registry/winlib/1.0.0/prebuilt/x86_64-windows-abi1.prlib" \
   && test ! -f "$TMP/reg/registry/winlib/1.0.0/prebuilt/x86_64-linux-elf-abi1.prlib"; then
  pass=$((pass+1)); echo "ok subset-only prebuilt publish windows artifact, native skipped rc 0"
else fail=$((fail+1)); echo "FAIL subset-only winlib"; cat "$TMP/reg/winlib.out" 2>/dev/null; fi
# big library: >256KiB source + >512 concrete fns prebuilt
# publish/consumer/no-rebuild (gui-sized; was segfault 139)
mkdir -p "$TMP/reg/hugelib/src" "$TMP/reg/hugeapp/src"
printf '[package]\nname = "hugelib"\nversion = "1.0.0"\nentry = "src/lib.prr"\n' > "$TMP/reg/hugelib/pirbaba.toml"
{ printf '//'; head -c 300000 /dev/zero | tr '\0' 'x'; printf '\n'
  i=0; while [ $i -lt 600 ]; do
    printf 'fn huge_f%s() -> i64 { return %s; }\n' "$i" "$((i % 100))"
    i=$((i+1))
  done
  printf 'fn huge_answer() -> i64 { return 42; }\n'
} > "$TMP/reg/hugelib/src/lib.prr"
printf '[package]\nname = "hugeapp"\nversion = "0.1.0"\nentry = "src/main.prr"\noutput = "hugeapp"\n' > "$TMP/reg/hugeapp/pirbaba.toml"
printf 'use hugelib;\nfn main() -> i64 { return huge_answer() + huge_f0(); }\n' > "$TMP/reg/hugeapp/src/main.prr"
if (cd "$TMP/reg/hugelib" && "$TMP/pirbaba" publish --prebuilt --registry ../registry >/dev/null 2>&1) \
   && test -f "$TMP/reg/registry/hugelib/1.0.0/prebuilt/x86_64-linux-elf-abi1.prlib" \
   && (cd "$TMP/reg/hugeapp" && "$TMP/pirbaba" add hugelib --registry ../registry >/dev/null) \
   && (cd "$TMP/reg/hugeapp" && "$TMP/pirbaba" build >/dev/null); then
  set +e; "$TMP/reg/hugeapp/hugeapp"; rc=$?; set -e
  printf 'fn broken( {\n' > "$TMP/reg/hugeapp/vendor/hugelib/src/lib.prr"
  if [ "$rc" = 42 ] && (cd "$TMP/reg/hugeapp" && rm -f hugeapp && "$TMP/pirbaba" build >/dev/null); then
    set +e; "$TMP/reg/hugeapp/hugeapp"; rc=$?; set -e
  else rc=1; fi
  if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok hugelib >256KiB +600fn prebuilt publish/consumer/no-rebuild exit 42"
  else fail=$((fail+1)); echo "FAIL hugelib exit=$rc"; fi
else fail=$((fail+1)); echo "FAIL hugelib publish/add/build"; fi
# tampered unsigned registry content: first add must reject
# against the published checksum stamp (was rc 0)
mkdir -p "$TMP/reg/cklib/src" "$TMP/reg/ckapp/src"
printf '[package]\nname = "cklib"\nversion = "1.0.0"\nentry = "src/lib.prr"\n' > "$TMP/reg/cklib/pirbaba.toml"
printf 'fn ck_answer() -> i64 { return 42; }\n' > "$TMP/reg/cklib/src/lib.prr"
printf '[package]\nname = "ckapp"\nversion = "0.1.0"\nentry = "src/main.prr"\noutput = "ckapp"\n' > "$TMP/reg/ckapp/pirbaba.toml"
printf 'use cklib;\nfn main() -> i64 { return ck_answer(); }\n' > "$TMP/reg/ckapp/src/main.prr"
(cd "$TMP/reg/cklib" && "$TMP/pirbaba" publish --registry ../registry >/dev/null)
printf 'fn ck_answer() -> i64 { return 7; }\n' > "$TMP/reg/registry/cklib/1.0.0/src/lib.prr"
set +e; (cd "$TMP/reg/ckapp" && "$TMP/pirbaba" add cklib --registry ../registry >"$TMP/reg/ck.out" 2>&1); rc=$?; set -e
if [ "$rc" = 1 ] && grep -q 'checksum mismatch' "$TMP/reg/ck.out"; then
  pass=$((pass+1)); echo "ok tampered unsigned registry first add rejected (checksum stamp)"
else fail=$((fail+1)); echo "FAIL tampered first add rc=$rc"; cat "$TMP/reg/ck.out" 2>/dev/null; fi
printf 'fn ck_answer() -> i64 { return 42; }\n' > "$TMP/reg/registry/cklib/1.0.0/src/lib.prr"
# HTTP registry prebuilt: signed publish, add/build, add-to-existing
if command -v node >/dev/null 2>&1; then
  mkdir -p "$TMP/reg/hgeolib/src" "$TMP/reg/hgapp/src" "$TMP/reg/hmath/src" "$TMP/reg/hmapp/src"
  cp "$TMP/reg/geolib/pirbaba.toml" "$TMP/reg/hgeolib/pirbaba.toml"
  cp "$TMP/reg/geolib/src/lib.prr" "$TMP/reg/hgeolib/src/lib.prr"
  cp "$TMP/reg/gapp/pirbaba.toml" "$TMP/reg/hgapp/pirbaba.toml"
  cp "$TMP/reg/gapp/src/main.prr" "$TMP/reg/hgapp/src/main.prr"
  printf '[package]\nname = "hmath"\nversion = "1.0.0"\nentry = "src/lib.prr"\n' > "$TMP/reg/hmath/pirbaba.toml"
  printf 'fn answer() -> i64 { return 42; }\n' > "$TMP/reg/hmath/src/lib.prr"
  printf '[package]\nname = "hmapp"\nversion = "0.1.0"\nentry = "src/main.prr"\noutput = "hmapp"\n' > "$TMP/reg/hmapp/pirbaba.toml"
  printf 'use hmath;\nfn main() -> i64 { return answer(); }\n' > "$TMP/reg/hmapp/src/main.prr"
  node tests/registry_http_server.js "$TMP/reg/hprlreg" "$TMP/reg/hprl.port" /reg >"$TMP/reg/hprl.log" 2>&1 &
  SRV=$!
  i=0; while [ ! -f "$TMP/reg/hprl.port" ] && [ "$i" -lt 50 ]; do sleep 0.1; i=$((i+1)); done
  PURL="http://127.0.0.1:$(cat "$TMP/reg/hprl.port")/reg"
  if (cd "$TMP/reg/hgeolib" && PIRBABA_SIGNING_KEY=testkey123 "$TMP/pirbaba" publish --prebuilt --registry "$PURL" >/dev/null) \
     && (cd "$TMP/reg/hgapp" && PIRBABA_SIGNING_KEY=testkey123 "$TMP/pirbaba" add geolib --registry "$PURL" >"$TMP/reg/hgadd.out") \
     && grep -q '^prebuilt_signature = "hmac-sha256:' "$TMP/reg/hgapp/pirbaba.lock" \
     && grep -q 'signature verified' "$TMP/reg/hgadd.out" \
     && (cd "$TMP/reg/hgapp" && PIRBABA_SIGNING_KEY=testkey123 "$TMP/pirbaba" build >/dev/null); then
    set +e; "$TMP/reg/hgapp/gapp"; rc=$?; set -e
    if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok http prebuilt signed publish/add/build exit 42, lock pinned"
    else fail=$((fail+1)); echo "FAIL http prebuilt exit=$rc"; fi
  else fail=$((fail+1)); echo "FAIL http prebuilt"; cat "$TMP/reg/hgadd.out" "$TMP/reg/hprl.log" 2>/dev/null; fi
  printf 'fn broken( {\n' > "$TMP/reg/hgapp/vendor/geolib/src/lib.prr"
  if (cd "$TMP/reg/hgapp" && rm -f gapp && PIRBABA_SIGNING_KEY=testkey123 "$TMP/pirbaba" build >/dev/null); then
    set +e; "$TMP/reg/hgapp/gapp"; rc=$?; set -e
    if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok http prebuilt no-rebuild broken vendor source exit 42"
    else fail=$((fail+1)); echo "FAIL http no-rebuild exit=$rc"; fi
  else fail=$((fail+1)); echo "FAIL http no-rebuild build"; fi
  set +e; (cd "$TMP/reg/hgeolib" && PIRBABA_SIGNING_KEY=testkey123 "$TMP/pirbaba" publish --prebuilt --registry "$PURL" >/dev/null 2>&1); rc=$?; set -e
  if [ "$rc" = 1 ]; then pass=$((pass+1)); echo "ok http duplicate prebuilt publish rejected"
  else fail=$((fail+1)); echo "FAIL http duplicate rc=$rc"; fi
  if (cd "$TMP/reg/hmath" && "$TMP/pirbaba" publish --registry "$PURL" >/dev/null) \
     && (cd "$TMP/reg/hmapp" && "$TMP/pirbaba" add hmath --registry "$PURL" >/dev/null) \
     && ! grep -q '^prebuilt_' "$TMP/reg/hmapp/pirbaba.lock" \
     && (cd "$TMP/reg/hmath" && PIRBABA_SIGNING_KEY=testkey123 "$TMP/pirbaba" publish --prebuilt --registry "$PURL" >"$TMP/reg/hmadd.out") \
     && grep -q '^published prebuilt hmath 1.0.0' "$TMP/reg/hmadd.out" \
     && (cd "$TMP/reg/hmapp" && PIRBABA_SIGNING_KEY=testkey123 "$TMP/pirbaba" update --registry "$PURL" >/dev/null) \
     && grep -q '^prebuilt_signature = "hmac-sha256:' "$TMP/reg/hmapp/pirbaba.lock"; then
    printf 'fn broken( {\n' > "$TMP/reg/hmapp/vendor/hmath/src/lib.prr"
    if (cd "$TMP/reg/hmapp" && rm -f hmapp && PIRBABA_SIGNING_KEY=testkey123 "$TMP/pirbaba" build >/dev/null); then
      set +e; "$TMP/reg/hmapp/hmapp"; rc=$?; set -e
      if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok http add-prebuilt-to-existing + update pins lock, no-rebuild exit 42"
      else fail=$((fail+1)); echo "FAIL http add-existing exit=$rc"; fi
    else fail=$((fail+1)); echo "FAIL http add-existing build"; fi
  else fail=$((fail+1)); echo "FAIL http add-existing"; cat "$TMP/reg/hmadd.out" 2>/dev/null; fi
  kill "$SRV" 2>/dev/null || true
else pass=$((pass+1)); echo "ok http prebuilt skipped (no node)"; fi

# HTTP multi-target prebuilt + Ed25519: fresh, duplicate,
# add-to-existing unsigned, then sign-later
if command -v node >/dev/null 2>&1; then
  mkdir -p "$TMP/reg/hscalar/src" "$TMP/reg/hsapp/src" "$TMP/reg/hlate/src" "$TMP/reg/hlateapp/src"
  printf '[package]\nname = "hscalar"\nversion = "1.0.0"\nentry = "src/lib.prr"\n' > "$TMP/reg/hscalar/pirbaba.toml"
  cp "$TMP/reg/scalarlib/src/lib.prr" "$TMP/reg/hscalar/src/lib.prr"
  printf '[package]\nname = "hsapp"\nversion = "0.1.0"\nentry = "src/main.prr"\noutput = "hsapp"\n' > "$TMP/reg/hsapp/pirbaba.toml"
  printf 'use hscalar;\nfn main() -> i64 { return add(20, 22); }\n' > "$TMP/reg/hsapp/src/main.prr"
  printf '[package]\nname = "hlate"\nversion = "1.0.0"\nentry = "src/lib.prr"\n' > "$TMP/reg/hlate/pirbaba.toml"
  cp "$TMP/reg/scalarlib/src/lib.prr" "$TMP/reg/hlate/src/lib.prr"
  printf '[package]\nname = "hlateapp"\nversion = "0.1.0"\nentry = "src/main.prr"\noutput = "hlateapp"\n' > "$TMP/reg/hlateapp/pirbaba.toml"
  printf 'use hlate;\nfn main() -> i64 { return answer(); }\n' > "$TMP/reg/hlateapp/src/main.prr"
  node tests/registry_http_server.js "$TMP/reg/hmultireg" "$TMP/reg/hmulti.port" /reg >"$TMP/reg/hmulti.log" 2>&1 &
  SRV=$!
  i=0; while [ ! -f "$TMP/reg/hmulti.port" ] && [ "$i" -lt 50 ]; do sleep 0.1; i=$((i+1)); done
  MURL="http://127.0.0.1:$(cat "$TMP/reg/hmulti.port")/reg"
  if (cd "$TMP/reg/hscalar" && "$TMP/pirbaba" publish --prebuilt --registry "$MURL" --sign-seed "$EDSEED" >"$TMP/reg/hscalar-pub.out") \
     && grep -q '^published prebuilt hscalar 1.0.0 (wasm32, abi 1)$' "$TMP/reg/hscalar-pub.out" \
     && test ! -f "$TMP/reg/hscalar/.pirbaba-prebuilt-wasm32.prlib" \
     && (cd "$TMP/reg/hsapp" && "$TMP/pirbaba" add hscalar --registry "$MURL" --verify-pubkey "$EDPUB" >"$TMP/reg/hsadd.out") \
     && grep -q 'signature verified hscalar 1.0.0' "$TMP/reg/hsadd.out" \
     && grep -Eq '^prebuilt_wasm32_signature = "ed25519:[0-9a-f]{64}:[0-9a-f]{128}"$' "$TMP/reg/hsapp/pirbaba.lock" \
     && grep -Eq '^prebuilt_aarch64-linux_checksum = "sha256:[0-9a-f]{64}"$' "$TMP/reg/hsapp/pirbaba.lock" \
     && grep -Eq '^prebuilt_x86_64-windows_checksum = "sha256:' "$TMP/reg/hsapp/pirbaba.lock" \
     && grep -Eq '^prebuilt_x86_64-macos_checksum = "sha256:' "$TMP/reg/hsapp/pirbaba.lock" \
     && test -f "$TMP/reg/hsapp/vendor/hscalar/prebuilt/wasm32-abi1.prlib" \
     && test -f "$TMP/reg/hsapp/vendor/hscalar/prebuilt/x86_64-macos-abi1.prlib.signature" \
     && (cd "$TMP/reg/hsapp" && "$TMP/pirbaba" build --verify-pubkey "$EDPUB" >/dev/null); then
    set +e; "$TMP/reg/hsapp/hsapp"; rc=$?; set -e
    if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok http multi-target ed25519 publish/add/build lock pins exit 42"
    else fail=$((fail+1)); echo "FAIL http multi exit=$rc"; fi
  else fail=$((fail+1)); echo "FAIL http multi"; cat "$TMP/reg/hscalar-pub.out" "$TMP/reg/hsadd.out" "$TMP/reg/hmulti.log" 2>/dev/null; fi
  printf 'fn broken( {\n' > "$TMP/reg/hsapp/vendor/hscalar/src/lib.prr"
  if (cd "$TMP/reg/hsapp" && rm -f hsapp && "$TMP/pirbaba" build --verify-pubkey "$EDPUB" >/dev/null); then
    set +e; "$TMP/reg/hsapp/hsapp"; rc=$?; set -e
    if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok http multi no-rebuild broken vendor source exit 42"
    else fail=$((fail+1)); echo "FAIL http multi no-rebuild exit=$rc"; fi
  else fail=$((fail+1)); echo "FAIL http multi no-rebuild build"; fi
  set +e; (cd "$TMP/reg/hscalar" && "$TMP/pirbaba" publish --prebuilt --registry "$MURL" --sign-seed "$EDSEED" >/dev/null 2>&1); rc=$?; set -e
  if [ "$rc" = 1 ]; then pass=$((pass+1)); echo "ok http duplicate multi ed25519 publish rejected"
  else fail=$((fail+1)); echo "FAIL http duplicate multi rc=$rc"; fi
  if (cd "$TMP/reg/hlate" && "$TMP/pirbaba" publish --registry "$MURL" >/dev/null) \
     && (cd "$TMP/reg/hlateapp" && "$TMP/pirbaba" add hlate --registry "$MURL" >/dev/null) \
     && ! grep -q '^prebuilt_' "$TMP/reg/hlateapp/pirbaba.lock" \
     && (cd "$TMP/reg/hlate" && "$TMP/pirbaba" publish --prebuilt --registry "$MURL" >"$TMP/reg/hlate-add.out") \
     && grep -q '^published prebuilt hlate 1.0.0 (wasm32, abi 1)$' "$TMP/reg/hlate-add.out" \
     && (cd "$TMP/reg/hlateapp" && "$TMP/pirbaba" update --registry "$MURL" >/dev/null) \
     && grep -q '^prebuilt_wasm32_checksum' "$TMP/reg/hlateapp/pirbaba.lock" \
     && ! grep -q '^prebuilt_wasm32_signature' "$TMP/reg/hlateapp/pirbaba.lock" \
     && (cd "$TMP/reg/hlate" && "$TMP/pirbaba" publish --prebuilt --registry "$MURL" --sign-seed "$EDSEED" >/dev/null) \
     && (cd "$TMP/reg/hlateapp" && "$TMP/pirbaba" update --registry "$MURL" --verify-pubkey "$EDPUB" >/dev/null) \
     && grep -Eq '^prebuilt_wasm32_signature = "ed25519:' "$TMP/reg/hlateapp/pirbaba.lock" \
     && grep -Eq '^prebuilt_x86_64-macos_signature = "ed25519:' "$TMP/reg/hlateapp/pirbaba.lock" \
     && test -f "$TMP/reg/hlateapp/vendor/hlate/prebuilt/wasm32-abi1.prlib.signature" \
     && (cd "$TMP/reg/hlateapp" && "$TMP/pirbaba" build --verify-pubkey "$EDPUB" >/dev/null); then
    set +e; "$TMP/reg/hlateapp/hlateapp"; rc=$?; set -e
    if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok http add-multi-to-existing unsigned then ed25519 sign-later exit 42"
    else fail=$((fail+1)); echo "FAIL http late exit=$rc"; fi
  else fail=$((fail+1)); echo "FAIL http late/sign-later"; cat "$TMP/reg/hlate-add.out" "$TMP/reg/hmulti.log" 2>/dev/null; fi
  kill "$SRV" 2>/dev/null || true
else pass=$((pass+1)); echo "ok http multi prebuilt skipped (no node)"; fi
# ---- HTTP registry (loopback fixture, no external network) ----
if command -v node >/dev/null 2>&1; then
  mkdir -p "$TMP/reg/httpbar/src" "$TMP/reg/httppkg/src" "$TMP/reg/happ" "$TMP/reg/happ2"
  printf '[package]\nname = "httpbar"\nversion = "1.0.0"\nentry = "src/lib.prr"\n' > "$TMP/reg/httpbar/pirbaba.toml"
  printf 'fn httpbar_value() -> i64 { return 2; }\n' > "$TMP/reg/httpbar/src/lib.prr"
  printf '[package]\nname = "httppkg"\nversion = "1.0.0"\ndescription = "Http math package"\nlicense = "Apache-2.0"\nentry = "src/lib.prr"\n\n[dependencies]\nhttpbar = "^1.0.0"\n' > "$TMP/reg/httppkg/pirbaba.toml"
  printf 'use httpbar;\nfn httppkg_value() -> i64 { return 40 + httpbar_value(); }\n' > "$TMP/reg/httppkg/src/lib.prr"
  printf 'use httppkg;\nfn main() -> i64 { return httppkg_value(); }\n' > "$TMP/reg/happ/main.prr"
  cp "$TMP/reg/happ/main.prr" "$TMP/reg/happ2/main.prr"
  node tests/registry_http_server.js "$TMP/reg/httpreg" "$TMP/reg/http.port" /reg >"$TMP/reg/http.log" 2>&1 &
  SRV=$!
  i=0; while [ ! -f "$TMP/reg/http.port" ] && [ "$i" -lt 50 ]; do sleep 0.1; i=$((i+1)); done
  HURL="http://127.0.0.1:$(cat "$TMP/reg/http.port")/reg"
  if (cd "$TMP/reg/httpbar" && "$TMP/pirbaba" publish --registry "$HURL" --sign-key testkey123 >/dev/null) \
     && (cd "$TMP/reg/httppkg" && "$TMP/pirbaba" publish --registry "$HURL" --sign-key testkey123 >/dev/null) \
     && sed -i 's/^version = "1.0.0"/version = "1.1.0"/' "$TMP/reg/httppkg/pirbaba.toml" \
     && (cd "$TMP/reg/httppkg" && "$TMP/pirbaba" prokash --bhandar "$HURL" --shakkhor_chabi testkey123 >/dev/null); then
    pass=$((pass+1)); echo "ok http registry publish signed httpbar/httppkg (prefix /reg)"
  else fail=$((fail+1)); echo "FAIL http registry publish"; cat "$TMP/reg/http.log"; fi
  set +e; (cd "$TMP/reg/httppkg" && "$TMP/pirbaba" publish --registry "$HURL" --sign-key testkey123 >/dev/null 2>&1); rc=$?; set -e
  if [ "$rc" = 1 ]; then pass=$((pass+1)); echo "ok http registry duplicate publish rejected (immutable)"
  else fail=$((fail+1)); echo "FAIL http registry duplicate rc=$rc"; fi
  printf '[package]\nname = "happ"\nversion = "0.1.0"\nentry = "main.prr"\noutput = "happ"\n\n[registry]\npath = "%s"\n' "$HURL" > "$TMP/reg/happ/pirbaba.toml"
  if (cd "$TMP/reg/happ" && PIRBABA_SIGNING_KEY=testkey123 "$TMP/pirbaba" add 'httppkg@^1.0.0' >"$TMP/reg/hadd.out") \
     && grep -A1 'name = "httppkg"' "$TMP/reg/happ/pirbaba.lock" | grep -q 'version = "1.1.0"' \
     && grep -q 'name = "httpbar"' "$TMP/reg/happ/pirbaba.lock" \
     && grep -q 'signature verified httppkg 1.1.0' "$TMP/reg/hadd.out" \
     && (cd "$TMP/reg/happ" && PIRBABA_SIGNING_KEY=testkey123 "$TMP/pirbaba" build >/dev/null); then
    set +e; "$TMP/reg/happ/happ"; rc=$?; set -e
    if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok http registry add transitive + manifest url + build exit 42"
    else fail=$((fail+1)); echo "FAIL http registry build exit=$rc"; fi
  else fail=$((fail+1)); echo "FAIL http registry add"; cat "$TMP/reg/hadd.out" 2>/dev/null; fi
  if "$TMP/pirbaba" yank 'httppkg@1.1.0' --registry "$HURL" >/dev/null; then
    rm -rf "$TMP/reg/happ/vendor" "$TMP/reg/happ/.pirbaba-http-cache"
    printf '[package]\nname = "happ2"\nversion = "0.1.0"\nentry = "main.prr"\noutput = "happ2"\n' > "$TMP/reg/happ2/pirbaba.toml"
    if (cd "$TMP/reg/happ" && PIRBABA_SIGNING_KEY=testkey123 "$TMP/pirbaba" ano --bhandar "$HURL" >/dev/null) \
       && (cd "$TMP/reg/happ2" && PIRBABA_REGISTRY="$HURL" PIRBABA_SIGNING_KEY=testkey123 "$TMP/pirbaba" add 'httppkg@^1.0.0' >/dev/null) \
       && grep -A1 'name = "httppkg"' "$TMP/reg/happ2/pirbaba.lock" | grep -q 'version = "1.0.0"'; then
      pass=$((pass+1)); echo "ok http registry yank: lock fetches 1.1.0, new add (env url) picks 1.0.0"
    else fail=$((fail+1)); echo "FAIL http registry yank/lock"; fi
  else fail=$((fail+1)); echo "FAIL http registry yank"; fi
  if "$TMP/pirbaba" বাতিল_তোলো 'httppkg@1.1.0' --ভাণ্ডার "$HURL" >/dev/null \
     && (cd "$TMP/reg/happ2" && PIRBABA_REGISTRY="$HURL" PIRBABA_SIGNING_KEY=testkey123 "$TMP/pirbaba" update >/dev/null) \
     && grep -A1 'name = "httppkg"' "$TMP/reg/happ2/pirbaba.lock" | grep -q 'version = "1.1.0"'; then
    pass=$((pass+1)); echo "ok http registry unyank (bangla) + update to 1.1.0"
  else fail=$((fail+1)); echo "FAIL http registry unyank/update"; fi
  printf 'use httpbar;\nfn httppkg_value() -> i64 { return 99; }\n' > "$TMP/reg/httpreg/httppkg/1.1.0/src/lib.prr"
  rm -rf "$TMP/reg/happ/vendor" "$TMP/reg/happ/.pirbaba-http-cache"
  set +e; (cd "$TMP/reg/happ" && PIRBABA_SIGNING_KEY=testkey123 "$TMP/pirbaba" fetch >/dev/null 2>&1); rc=$?; set -e
  printf 'use httpbar;\nfn httppkg_value() -> i64 { return 40 + httpbar_value(); }\n' > "$TMP/reg/httpreg/httppkg/1.1.0/src/lib.prr"
  if [ "$rc" = 1 ]; then pass=$((pass+1)); echo "ok http registry tampered content rejected on fetch"
  else fail=$((fail+1)); echo "FAIL http registry tamper rc=$rc"; fi
  set +e; (cd "$TMP/reg/happ" && PIRBABA_SIGNING_KEY=wrongkey "$TMP/pirbaba" fetch >/dev/null 2>&1); rc=$?; set -e
  if [ "$rc" = 1 ]; then pass=$((pass+1)); echo "ok http registry wrong signing key rejected"
  else fail=$((fail+1)); echo "FAIL http registry wrong key rc=$rc"; fi
  set +e; (cd "$TMP/reg/happ" && "$TMP/pirbaba" fetch --registry https://127.0.0.1:9/reg >/dev/null 2>"$TMP/reg/unreach.err"); rc=$?; set -e
  if [ "$rc" = 1 ] && grep -q 'TCP connect to the registry failed' "$TMP/reg/unreach.err" \
     && grep -q 'registry: https://127.0.0.1:9/reg' "$TMP/reg/unreach.err"; then
    pass=$((pass+1)); echo "ok https registry unreachable named connect diagnostic (C7)"
  else fail=$((fail+1)); echo "FAIL https registry rc=$rc"; cat "$TMP/reg/unreach.err"; fi
  if "$TMP/pirbaba" search math --registry "$HURL" >"$TMP/reg/hsearch.out" \
     && grep -q '^httppkg 1.1.0 Http math package$' "$TMP/reg/hsearch.out" \
     && "$TMP/pirbaba" info httppkg --registry "$HURL" >"$TMP/reg/hinfo.out" \
     && grep -q '^description: Http math package$' "$TMP/reg/hinfo.out" \
     && grep -q '^license: Apache-2.0$' "$TMP/reg/hinfo.out" \
     && grep -Eq '^  1\.0\.0 sha256:[0-9a-f]{64} signed$' "$TMP/reg/hinfo.out" \
     && grep -Eq '^  1\.1\.0 sha256:[0-9a-f]{64} signed$' "$TMP/reg/hinfo.out" \
     && "$TMP/pirbaba" khojo httppkg --bhandar "$HURL" | grep -q '^httppkg 1.1.0'; then
    pass=$((pass+1)); echo "ok http registry search endpoint + info index/meta description/license/signed"
  else fail=$((fail+1)); echo "FAIL http registry search/info"; cat "$TMP/reg/hsearch.out" "$TMP/reg/hinfo.out" 2>/dev/null; fi
  kill "$SRV" 2>/dev/null || true
else pass=$((pass+1)); echo "ok http registry skipped (no node)"; fi


# ---- registry owners (local) + auth/https ----
mkdir -p "$TMP/reg/ownpkg/src" "$TMP/reg/ownapp"
printf '[package]\nname = "ownpkg"\nversion = "1.0.0"\nentry = "src/lib.prr"\n' > "$TMP/reg/ownpkg/pirbaba.toml"
printf 'fn own_value() -> i64 { return 42; }\n' > "$TMP/reg/ownpkg/src/lib.prr"
if (cd "$TMP/reg/ownpkg" && "$TMP/pirbaba" publish --registry ../ownreg --user alice >"$TMP/reg/own.out") \
   && grep -q 'claimed ownpkg for owner alice' "$TMP/reg/own.out" \
   && [ "$(cat "$TMP/reg/ownreg/ownpkg/.pirbaba-owners")" = "alice" ] \
   && [ "$(cat "$TMP/reg/ownreg/ownpkg/1.0.0/.pirbaba-owners")" = "alice" ] \
   && "$TMP/pirbaba" owners ownpkg --registry "$TMP/reg/ownreg" | grep -q 'owners of ownpkg: alice'; then
  pass=$((pass+1)); echo "ok owners local first publish claims + metadata + list"
else fail=$((fail+1)); echo "FAIL owners local claim"; cat "$TMP/reg/own.out" 2>/dev/null; fi
sed -i 's/^version = "1.0.0"/version = "1.1.0"/' "$TMP/reg/ownpkg/pirbaba.toml"
set +e; (cd "$TMP/reg/ownpkg" && "$TMP/pirbaba" publish --registry ../ownreg --user bob >"$TMP/reg/own2.out" 2>&1); rc=$?; set -e
set +e; (cd "$TMP/reg/ownpkg" && "$TMP/pirbaba" publish --registry ../ownreg >/dev/null 2>&1); rc2=$?; set -e
set +e; "$TMP/pirbaba" yank 'ownpkg@1.0.0' --registry "$TMP/reg/ownreg" --user bob >/dev/null 2>&1; rc3=$?; set -e
if [ "$rc" = 1 ] && [ "$rc2" = 1 ] && [ "$rc3" = 1 ] && grep -q 'not an owner of ownpkg (owners: alice)' "$TMP/reg/own2.out"; then
  pass=$((pass+1)); echo "ok owners local non-owner/anonymous publish+yank denied"
else fail=$((fail+1)); echo "FAIL owners local deny rc=$rc/$rc2/$rc3"; cat "$TMP/reg/own2.out"; fi
if "$TMP/pirbaba" malik ownpkg --bhandar "$TMP/reg/ownreg" --byaboharkari alice --malik_jog bob | grep -q 'malik: ownpkg: alice,bob' \
   && (cd "$TMP/reg/ownpkg" && "$TMP/pirbaba" prokash --bhandar ../ownreg --byaboharkari bob >/dev/null) \
   && "$TMP/pirbaba" মালিক ownpkg --ভাণ্ডার "$TMP/reg/ownreg" --ব্যবহারকারী bob --মালিক_বাদ alice | grep -q 'মালিক: ownpkg: bob'; then
  pass=$((pass+1)); echo "ok owners trilingual add-owner, co-owner publish, remove-owner"
else fail=$((fail+1)); echo "FAIL owners trilingual add/remove"; fi
set +e; "$TMP/pirbaba" owners ownpkg --registry "$TMP/reg/ownreg" --user bob --remove-owner bob >/dev/null 2>&1; rc=$?; set -e
printf '[package]\nname = "ownapp"\nversion = "0.1.0"\nentry = "main.prr"\noutput = "ownapp"\n' > "$TMP/reg/ownapp/pirbaba.toml"
printf 'use ownpkg;\nfn main() -> i64 { return own_value(); }\n' > "$TMP/reg/ownapp/main.prr"
if [ "$rc" = 1 ] && (cd "$TMP/reg/ownapp" && "$TMP/pirbaba" add ownpkg --registry ../ownreg >/dev/null && "$TMP/pirbaba" build >/dev/null); then
  set +e; "$TMP/reg/ownapp/ownapp"; rc=$?; set -e
  if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok owners last-owner removal denied, owned pkg fetches/builds 42"
  else fail=$((fail+1)); echo "FAIL owners app exit=$rc"; fi
else fail=$((fail+1)); echo "FAIL owners last-owner/fetch"; fi
set +e; "$TMP/pirbaba" owners ownpkg --registry 'ftp://127.0.0.1/reg' >/dev/null 2>"$TMP/reg/scheme.err"; rc=$?; set -e
set +e; "$TMP/pirbaba" owners ownpkg --registry 'https://user@127.0.0.1/reg' >/dev/null 2>"$TMP/reg/userinfo.err"; rc2=$?; set -e
set +e; "$TMP/pirbaba" fetch --registry "$TMP/reg/ownreg" --token 'bad token!' >/dev/null 2>"$TMP/reg/token.err"; rc3=$?; set -e
if [ "$rc" = 1 ] && [ "$rc2" = 1 ] && [ "$rc3" = 1 ] \
   && grep -q 'unsupported registry url scheme' "$TMP/reg/scheme.err" \
   && grep -q 'invalid https registry url' "$TMP/reg/userinfo.err" \
   && grep -q 'invalid registry token' "$TMP/reg/token.err"; then
  pass=$((pass+1)); echo "ok registry scheme/userinfo/token-charset rejected"
else fail=$((fail+1)); echo "FAIL registry validation rc=$rc/$rc2/$rc3"; fi
if "$TMP/pirbaba" help | grep -q 'owners <name>' && "$TMP/pirbaba" sahajjo | grep -q 'malik <naam>' \
   && "$TMP/pirbaba" সাহায্য | grep -q 'মালিক <নাম>'; then
  pass=$((pass+1)); echo "ok owners/token/user trilingual help"
else fail=$((fail+1)); echo "FAIL owners help"; fi
if command -v node >/dev/null 2>&1; then
  mkdir -p "$TMP/reg/authpkg/src" "$TMP/reg/authapp"
  printf '[package]\nname = "authpkg"\nversion = "1.0.0"\nentry = "src/lib.prr"\n' > "$TMP/reg/authpkg/pirbaba.toml"
  printf 'fn auth_value() -> i64 { return 42; }\n' > "$TMP/reg/authpkg/src/lib.prr"
  PIRBABA_TEST_TOKENS='alice:tok-a-secret,bob:tok-b-secret' \
    node tests/registry_http_server.js "$TMP/reg/authreg" "$TMP/reg/auth.port" /reg >"$TMP/reg/auth.log" 2>&1 &
  SRV=$!
  i=0; while [ ! -f "$TMP/reg/auth.port" ] && [ "$i" -lt 50 ]; do sleep 0.1; i=$((i+1)); done
  AURL="http://127.0.0.1:$(cat "$TMP/reg/auth.port")/reg"
  set +e; (cd "$TMP/reg/authpkg" && "$TMP/pirbaba" publish --registry "$AURL" --user alice >/dev/null 2>"$TMP/reg/auth1.err"); rc=$?; set -e
  set +e; (cd "$TMP/reg/authpkg" && "$TMP/pirbaba" publish --registry "$AURL" --user alice --token wrong >/dev/null 2>"$TMP/reg/auth2.err"); rc2=$?; set -e
  if [ "$rc" = 1 ] && [ "$rc2" = 1 ] && grep -q '401' "$TMP/reg/auth2.err" \
     && ! grep -q 'tok-a-secret' "$TMP/reg/auth1.err" "$TMP/reg/auth2.err"; then
    pass=$((pass+1)); echo "ok http auth publish without/with wrong token rejected 401, no token in output"
  else fail=$((fail+1)); echo "FAIL http auth 401 rc=$rc/$rc2"; cat "$TMP/reg/auth2.err"; fi
  if (cd "$TMP/reg/authpkg" && "$TMP/pirbaba" publish --registry "$AURL" --user alice --token tok-a-secret >"$TMP/reg/auth3.out" 2>"$TMP/reg/auth3.err") \
     && grep -q 'warning: registry token sent over plain http' "$TMP/reg/auth3.err" \
     && [ "$(cat "$TMP/reg/authreg/authpkg/.pirbaba-owners")" = "alice" ]; then
    pass=$((pass+1)); echo "ok http auth alice publish claims, plain-http token warning"
  else fail=$((fail+1)); echo "FAIL http auth publish"; cat "$TMP/reg/auth3.out" "$TMP/reg/auth3.err" 2>/dev/null; fi
  sed -i 's/^version = "1.0.0"/version = "1.1.0"/' "$TMP/reg/authpkg/pirbaba.toml"
  set +e; (cd "$TMP/reg/authpkg" && "$TMP/pirbaba" publish --registry "$AURL" --user bob --token tok-b-secret >/dev/null 2>"$TMP/reg/auth4.err"); rc=$?; set -e
  set +e; "$TMP/pirbaba" yank 'authpkg@1.0.0' --registry "$AURL" --user bob --token tok-b-secret >/dev/null 2>&1; rc2=$?; set -e
  if [ "$rc" = 1 ] && [ "$rc2" = 1 ] && grep -q 'not an owner of authpkg' "$TMP/reg/auth4.err"; then
    pass=$((pass+1)); echo "ok http owners non-owner publish+yank denied"
  else fail=$((fail+1)); echo "FAIL http owners deny rc=$rc/$rc2"; cat "$TMP/reg/auth4.err"; fi
  printf '[package]\nname = "authapp"\nversion = "0.1.0"\nentry = "main.prr"\noutput = "authapp"\n' > "$TMP/reg/authapp/pirbaba.toml"
  printf 'use authpkg;\nfn main() -> i64 { return auth_value(); }\n' > "$TMP/reg/authapp/main.prr"
  set +e; (cd "$TMP/reg/authapp" && "$TMP/pirbaba" add authpkg --registry "$AURL" >/dev/null 2>"$TMP/reg/auth5.err"); rc=$?; set -e
  if [ "$rc" = 1 ] && grep -q '401' "$TMP/reg/auth5.err" \
     && "$TMP/pirbaba" owners authpkg --registry "$AURL" --user alice --token tok-a-secret --add-owner bob >/dev/null 2>&1 \
     && (cd "$TMP/reg/authpkg" && PIRBABA_REGISTRY_TOKEN=tok-b-secret PIRBABA_REGISTRY_USER=bob "$TMP/pirbaba" publish --registry "$AURL" >/dev/null 2>&1) \
     && (cd "$TMP/reg/authapp" && PIRBABA_REGISTRY_TOKEN=tok-b-secret "$TMP/pirbaba" add authpkg --registry "$AURL" >/dev/null 2>&1) \
     && grep -A1 'name = "authpkg"' "$TMP/reg/authapp/pirbaba.lock" | grep -q 'version = "1.1.0"' \
     && [ "$(cat "$TMP/reg/authapp/.pirbaba-http-cache/authpkg/1.1.0/.pirbaba-owners")" = "alice
bob" ] \
     && (cd "$TMP/reg/authapp" && "$TMP/pirbaba" build >/dev/null); then
    set +e; "$TMP/reg/authapp/authapp"; rc=$?; set -e
    if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok http auth fetch 401 w/o token, env-token add-owner/publish/fetch/build 42 + owners snapshot"
    else fail=$((fail+1)); echo "FAIL http auth app exit=$rc"; fi
  else fail=$((fail+1)); echo "FAIL http auth fetch/owners flow"; cat "$TMP/reg/auth5.err"; fi
  kill "$SRV" 2>/dev/null || true
  # ---- https registry (native TLS 1.3, self-signed fixture CA) ----
  if command -v openssl >/dev/null 2>&1; then
    mkdir -p "$TMP/reg/tlspkg/src" "$TMP/reg/tlsapp"
    printf '[package]\nname = "tlspkg"\nversion = "1.0.0"\nentry = "src/lib.prr"\n' > "$TMP/reg/tlspkg/pirbaba.toml"
    printf 'fn tls_value() -> i64 { return 42; }\n' > "$TMP/reg/tlspkg/src/lib.prr"
    openssl req -x509 -newkey rsa:2048 -keyout "$TMP/reg/tls-key.pem" -out "$TMP/reg/tls-cert.pem" \
      -days 2 -nodes -subj '/CN=127.0.0.1' -addext 'subjectAltName=IP:127.0.0.1,DNS:localhost,DNS:registry.test' >/dev/null 2>&1
    PIRBABA_TEST_TOKENS='alice:tok-a-secret,bob:tok-b-secret' \
    PIRBABA_TEST_TLS_CERT="$TMP/reg/tls-cert.pem" PIRBABA_TEST_TLS_KEY="$TMP/reg/tls-key.pem" \
      node tests/registry_http_server.js "$TMP/reg/tlsreg" "$TMP/reg/tls.port" /reg >"$TMP/reg/tls.log" 2>&1 &
    SRV=$!
    i=0; while [ ! -f "$TMP/reg/tls.port" ] && [ "$i" -lt 50 ]; do sleep 0.1; i=$((i+1)); done
    TURL="https://127.0.0.1:$(cat "$TMP/reg/tls.port")/reg"
    set +e; (cd "$TMP/reg/tlspkg" && PIRBABA_CURL=/nonexistent/curl "$TMP/pirbaba" publish --registry "$TURL" --user alice --token tok-a-secret >/dev/null 2>"$TMP/reg/tls1.err"); rc=$?; set -e
    if [ "$rc" = 1 ] && grep -q 'certificate verification failed' "$TMP/reg/tls1.err"; then
      pass=$((pass+1)); echo "ok https native self-signed rejected without CA (verification on, no curl)"
    else fail=$((fail+1)); echo "FAIL https cert reject rc=$rc"; cat "$TMP/reg/tls1.err"; fi
    if (cd "$TMP/reg/tlspkg" && PIRBABA_CURL=/nonexistent/curl PIRBABA_REGISTRY_CA="$TMP/reg/tls-cert.pem" "$TMP/pirbaba" publish --registry "$TURL" --user alice --token tok-a-secret >/dev/null 2>&1) \
       && [ "$(cat "$TMP/reg/tlsreg/tlspkg/.pirbaba-owners")" = "alice" ]; then
      pass=$((pass+1)); echo "ok https native verified publish with CA bundle claims owner (curl absent)"
    else fail=$((fail+1)); echo "FAIL https publish"; cat "$TMP/reg/tls.log"; fi
    sed -i 's/^version = "1.0.0"/version = "1.1.0"/' "$TMP/reg/tlspkg/pirbaba.toml"
    set +e; (cd "$TMP/reg/tlspkg" && PIRBABA_REGISTRY_CA="$TMP/reg/tls-cert.pem" "$TMP/pirbaba" publish --registry "$TURL" --user bob --token tok-b-secret >/dev/null 2>"$TMP/reg/tls2.err"); rc=$?; set -e
    printf '[package]\nname = "tlsapp"\nversion = "0.1.0"\nentry = "main.prr"\noutput = "tlsapp"\n' > "$TMP/reg/tlsapp/pirbaba.toml"
    printf 'use tlspkg;\nfn main() -> i64 { return tls_value(); }\n' > "$TMP/reg/tlsapp/main.prr"
    LURL="https://localhost:$(cat "$TMP/reg/tls.port")/reg"
    if [ "$rc" = 1 ] && grep -q 'not an owner of tlspkg' "$TMP/reg/tls2.err" \
       && (cd "$TMP/reg/tlsapp" && PIRBABA_CURL=/nonexistent/curl PIRBABA_REGISTRY_CA="$TMP/reg/tls-cert.pem" PIRBABA_REGISTRY_TOKEN=tok-b-secret "$TMP/pirbaba" add tlspkg --registry "$LURL" >/dev/null 2>&1) \
       && (cd "$TMP/reg/tlsapp" && "$TMP/pirbaba" build >/dev/null); then
      set +e; "$TMP/reg/tlsapp/tlsapp"; rc=$?; set -e
      if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok https native owner deny + hostname fetch/build 42 (DNS+TLS, no curl)"
      else fail=$((fail+1)); echo "FAIL https app exit=$rc"; fi
    else fail=$((fail+1)); echo "FAIL https deny/fetch"; cat "$TMP/reg/tls2.err"; fi
    set +e; (cd "$TMP/reg/tlsapp" && PIRBABA_REGISTRY_CA=/nonexistent/ca.pem "$TMP/pirbaba" fetch --registry "$TURL" >/dev/null 2>"$TMP/reg/tls3.err"); rc=$?; set -e
    if [ "$rc" = 1 ] && grep -q 'CA bundle not readable' "$TMP/reg/tls3.err"; then
      pass=$((pass+1)); echo "ok https unreadable CA bundle honest error"
    else fail=$((fail+1)); echo "FAIL https CA unreadable rc=$rc"; cat "$TMP/reg/tls3.err"; fi
    # ---- C7: proxy CONNECT + auth, chunked, large file, named diagnostics ----
    cat > "$TMP/reg/proxy.js" <<'EOF'
const net = require('net'), fs = require('fs');
const targetPort = parseInt(process.argv[2], 10);
const wantAuth = 'Basic ' + Buffer.from('proxyuser:proxypass').toString('base64');
const s = net.createServer((c) => {
  c.on('error', () => {});
  let buf = Buffer.alloc(0);
  c.on('data', function onData(d) {
    buf = Buffer.concat([buf, d]);
    const end = buf.indexOf('\r\n\r\n');
    if (end < 0) return;
    c.removeListener('data', onData);
    const head = buf.slice(0, end).toString('latin1');
    if (!/^CONNECT \S+ HTTP\/1\.1/.test(head) || !head.includes('Proxy-Authorization: ' + wantAuth)) {
      c.end('HTTP/1.1 407 Proxy Authentication Required\r\nContent-Length: 0\r\n\r\n');
      return;
    }
    c.pause();
    const up = net.connect(targetPort, '127.0.0.1', () => {
      c.write('HTTP/1.1 200 Connection Established\r\n\r\n');
      const rest = buf.slice(end + 4);
      if (rest.length) up.write(rest);
      c.pipe(up); up.pipe(c);
      c.resume();
    });
    up.on('error', () => c.destroy());
  });
});
s.listen(0, '127.0.0.1', () => fs.writeFileSync(process.argv[3], String(s.address().port)));
EOF
    TLSPORT=$(cat "$TMP/reg/tls.port")
    node "$TMP/reg/proxy.js" "$TLSPORT" "$TMP/reg/proxy.port" >"$TMP/reg/proxy.log" 2>&1 &
    PROXYPID=$!
    i=0; while [ ! -f "$TMP/reg/proxy.port" ] && [ "$i" -lt 50 ]; do sleep 0.1; i=$((i+1)); done
    PPORT=$(cat "$TMP/reg/proxy.port")
    mkdir -p "$TMP/reg/proxyapp"
    printf '[package]\nname = "proxyapp"\nversion = "0.1.0"\nentry = "main.prr"\noutput = "proxyapp"\n' > "$TMP/reg/proxyapp/pirbaba.toml"
    printf 'use tlspkg;\nfn main() -> i64 { return tls_value(); }\n' > "$TMP/reg/proxyapp/main.prr"
    if (cd "$TMP/reg/proxyapp" && https_proxy="http://proxyuser:proxypass@127.0.0.1:$PPORT" no_proxy= PIRBABA_REGISTRY_CA="$TMP/reg/tls-cert.pem" PIRBABA_REGISTRY_TOKEN=tok-b-secret timeout 60 "$TMP/pirbaba" add tlspkg --registry "https://registry.test:$TLSPORT/reg" >/dev/null 2>"$TMP/reg/proxy.err") \
       && (cd "$TMP/reg/proxyapp" && "$TMP/pirbaba" build >/dev/null); then
      set +e; "$TMP/reg/proxyapp/proxyapp"; rc=$?; set -e
      if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok https registry via proxy CONNECT + basic auth add/build 42 (C7)"
      else fail=$((fail+1)); echo "FAIL proxy app exit=$rc"; fi
    else fail=$((fail+1)); echo "FAIL https proxy add"; cat "$TMP/reg/proxy.err" "$TMP/reg/proxy.log"; fi
    set +e; (cd "$TMP/reg/proxyapp" && https_proxy="http://proxyuser:wrongpass@127.0.0.1:$PPORT" no_proxy= PIRBABA_REGISTRY_CA="$TMP/reg/tls-cert.pem" timeout 30 "$TMP/pirbaba" info tlspkg --registry "https://registry.test:$TLSPORT/reg" >/dev/null 2>"$TMP/reg/proxy2.err"); rc=$?; set -e
    if [ "$rc" = 1 ] && grep -q 'proxy refused the CONNECT tunnel (proxy answered HTTP 407)' "$TMP/reg/proxy2.err" \
       && grep -q 'request: /reg/index/tlspkg' "$TMP/reg/proxy2.err"; then
      pass=$((pass+1)); echo "ok https proxy auth refused named diagnostic + request path (C7)"
    else fail=$((fail+1)); echo "FAIL proxy auth diagnostic rc=$rc"; cat "$TMP/reg/proxy2.err"; fi
    kill "$PROXYPID" 2>/dev/null || true
    set +e; (cd "$TMP/reg/proxyapp" && https_proxy='socks5://127.0.0.1:1080' no_proxy= timeout 30 "$TMP/pirbaba" info tlspkg --registry "https://registry.test:$TLSPORT/reg" >/dev/null 2>"$TMP/reg/proxy3.err"); rc=$?; set -e
    if [ "$rc" = 1 ] && grep -q 'proxy configuration invalid or unsupported' "$TMP/reg/proxy3.err"; then
      pass=$((pass+1)); echo "ok socks proxy named config diagnostic (C7)"
    else fail=$((fail+1)); echo "FAIL socks proxy diagnostic rc=$rc"; cat "$TMP/reg/proxy3.err"; fi
    set +e; (cd "$TMP/reg/proxyapp" && https_proxy='socks5://127.0.0.1:1080' no_proxy= timeout 30 "$TMP/pirbaba" তথ্য tlspkg --ভাণ্ডার "https://registry.test:$TLSPORT/reg" >/dev/null 2>"$TMP/reg/proxy4.err"); rc=$?; set -e
    if [ "$rc" = 1 ] && grep -q 'প্রক্সি সাজানো ঠিক না' "$TMP/reg/proxy4.err"; then
      pass=$((pass+1)); echo "ok proxy diagnostic bangla (C7 trilingual)"
    else fail=$((fail+1)); echo "FAIL proxy bangla diagnostic rc=$rc"; cat "$TMP/reg/proxy4.err"; fi
    set +e; (cd "$TMP/reg/proxyapp" && https_proxy='http://127.0.0.1:9' no_proxy= timeout 30 "$TMP/pirbaba" info tlspkg --registry "https://registry.test:$TLSPORT/reg" >/dev/null 2>"$TMP/reg/proxy5.err"); rc=$?; set -e
    if [ "$rc" = 1 ] && grep -q 'proxy unreachable' "$TMP/reg/proxy5.err"; then
      pass=$((pass+1)); echo "ok dead proxy named diagnostic (C7)"
    else fail=$((fail+1)); echo "FAIL dead proxy diagnostic rc=$rc"; cat "$TMP/reg/proxy5.err"; fi
    # chunked transfer-encoding registry (no Content-Length):
    # forwarder re-chunks an HTTP registry server's responses
    PIRBABA_TEST_TOKENS='alice:tok-a-secret,bob:tok-b-secret' \
      node tests/registry_http_server.js "$TMP/reg/tlsreg" "$TMP/reg/chunkup.port" /reg >"$TMP/reg/chunkup.log" 2>&1 &
    CHUNKUPPID=$!
    i=0; while [ ! -f "$TMP/reg/chunkup.port" ] && [ "$i" -lt 50 ]; do sleep 0.1; i=$((i+1)); done
    cat > "$TMP/reg/chunked.js" <<'EOF'
const http = require('http'), fs = require('fs');
const upstream = parseInt(process.argv[2], 10);
const s = http.createServer((req, res) => {
  const chunks = [];
  req.on('data', (d) => chunks.push(d));
  req.on('end', () => {
    const body = Buffer.concat(chunks);
    const up = http.request({host: '127.0.0.1', port: upstream, path: req.url, method: req.method,
      headers: {'Content-Length': body.length,
        'Authorization': req.headers['authorization'] || '',
        'X-Pirbaba-User': req.headers['x-pirbaba-user'] || ''}}, (ur) => {
      const parts = [];
      ur.on('data', (d) => parts.push(d));
      ur.on('end', () => {
        const data = Buffer.concat(parts);
        res.writeHead(ur.statusCode, {'Transfer-Encoding': 'chunked',
          'Content-Type': 'application/octet-stream'});
        let off = 0;
        const step = () => {
          if (off >= data.length) { res.end(); return; }
          const n = Math.min(997, data.length - off);
          res.write(data.slice(off, off + n));
          off += n;
          setImmediate(step);
        };
        step();
      });
    });
    up.on('error', () => { res.writeHead(502, {'Transfer-Encoding': 'chunked'}); res.end('bad gateway'); });
    up.end(body);
  });
});
s.listen(0, '127.0.0.1', () => fs.writeFileSync(process.argv[3], String(s.address().port)));
EOF
    node "$TMP/reg/chunked.js" "$(cat "$TMP/reg/chunkup.port")" "$TMP/reg/chunked.port" >"$TMP/reg/chunked.log" 2>&1 &
    CHUNKPID=$!
    i=0; while [ ! -f "$TMP/reg/chunked.port" ] && [ "$i" -lt 50 ]; do sleep 0.1; i=$((i+1)); done
    CPORT=$(cat "$TMP/reg/chunked.port")
    mkdir -p "$TMP/reg/chunkapp"
    printf '[package]\nname = "chunkapp"\nversion = "0.1.0"\nentry = "main.prr"\noutput = "chunkapp"\n' > "$TMP/reg/chunkapp/pirbaba.toml"
    printf 'use tlspkg;\nfn main() -> i64 { return tls_value(); }\n' > "$TMP/reg/chunkapp/main.prr"
    if (cd "$TMP/reg/chunkapp" && PIRBABA_REGISTRY_TOKEN=tok-b-secret timeout 60 "$TMP/pirbaba" add tlspkg --registry "http://127.0.0.1:$CPORT/reg" >/dev/null 2>"$TMP/reg/chunked.err") \
       && (cd "$TMP/reg/chunkapp" && "$TMP/pirbaba" build >/dev/null); then
      set +e; "$TMP/reg/chunkapp/chunkapp"; rc=$?; set -e
      if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok chunked registry add/build 42 (C7)"
      else fail=$((fail+1)); echo "FAIL chunked app exit=$rc"; fi
    else fail=$((fail+1)); echo "FAIL chunked add"; cat "$TMP/reg/chunked.err" "$TMP/reg/chunked.log"; fi
    kill "$CHUNKPID" "$CHUNKUPPID" 2>/dev/null || true
    # large file over https: 600 KiB lib.prr must fetch fast + intact
    mkdir -p "$TMP/reg/bigpkg/src" "$TMP/reg/bigapp"
    printf '[package]\nname = "bigpkg"\nversion = "1.0.0"\nentry = "src/lib.prr"\n' > "$TMP/reg/bigpkg/pirbaba.toml"
    node -e 'const fs=require("fs");let s="fn big_value() -> i64 { return 42; }\n";while(s.length<614400){s+="// padding padding padding padding padding padding padding\n";}fs.writeFileSync(process.argv[1],s);' "$TMP/reg/bigpkg/src/lib.prr"
    printf '[package]\nname = "bigapp"\nversion = "0.1.0"\nentry = "main.prr"\noutput = "bigapp"\n' > "$TMP/reg/bigapp/pirbaba.toml"
    printf 'use bigpkg;\nfn main() -> i64 { return big_value(); }\n' > "$TMP/reg/bigapp/main.prr"
    if (cd "$TMP/reg/bigpkg" && PIRBABA_REGISTRY_CA="$TMP/reg/tls-cert.pem" timeout 60 "$TMP/pirbaba" publish --registry "$TURL" --user alice --token tok-a-secret >/dev/null 2>"$TMP/reg/big1.err") \
       && (cd "$TMP/reg/bigapp" && PIRBABA_REGISTRY_CA="$TMP/reg/tls-cert.pem" PIRBABA_REGISTRY_TOKEN=tok-a-secret timeout 60 "$TMP/pirbaba" add bigpkg --registry "$TURL" >/dev/null 2>"$TMP/reg/big2.err") \
       && [ "$(wc -c < "$TMP/reg/bigapp/vendor/bigpkg/src/lib.prr")" -ge 614400 ]; then
      pass=$((pass+1)); echo "ok https large file (600 KiB) publish+add intact (C7 AEAD speed)"
    else fail=$((fail+1)); echo "FAIL https large file"; cat "$TMP/reg/big1.err" "$TMP/reg/big2.err" 2>/dev/null; fi
    kill "$SRV" 2>/dev/null || true
    # ---- std TLS 1.3 handshake: RSA chain + EC leaf, trilingual ----
    mkdir -p "$TMP/tls"
    openssl req -x509 -newkey rsa:2048 -keyout "$TMP/tls/root-key.pem" -out "$TMP/tls/root.pem" \
      -days 2 -nodes -subj '/CN=Pirbaba Test Root' -addext 'basicConstraints=critical,CA:TRUE' \
      -addext 'keyUsage=critical,keyCertSign,cRLSign' >/dev/null 2>&1
    openssl req -newkey rsa:2048 -keyout "$TMP/tls/leaf-key.pem" -out "$TMP/tls/leaf.csr" \
      -nodes -subj '/CN=localhost' >/dev/null 2>&1
    printf 'subjectAltName=DNS:localhost\nextendedKeyUsage=serverAuth\n' > "$TMP/tls/leaf.ext"
    openssl x509 -req -in "$TMP/tls/leaf.csr" -CA "$TMP/tls/root.pem" -CAkey "$TMP/tls/root-key.pem" \
      -CAcreateserial -days 2 -extfile "$TMP/tls/leaf.ext" -out "$TMP/tls/leaf.pem" >/dev/null 2>&1
    cat "$TMP/tls/leaf.pem" "$TMP/tls/root.pem" > "$TMP/tls/chain.pem"
    openssl req -newkey ec -pkeyopt ec_paramgen_curve:P-256 -keyout "$TMP/tls/ec-key.pem" \
      -out "$TMP/tls/ec.csr" -nodes -subj '/CN=localhost' >/dev/null 2>&1
    openssl x509 -req -in "$TMP/tls/ec.csr" -CA "$TMP/tls/root.pem" -CAkey "$TMP/tls/root-key.pem" \
      -CAcreateserial -days 2 -extfile "$TMP/tls/leaf.ext" -out "$TMP/tls/ec-leaf.pem" >/dev/null 2>&1
    cat "$TMP/tls/ec-leaf.pem" "$TMP/tls/root.pem" > "$TMP/tls/ec-chain.pem"
    cat > "$TMP/tls/server.js" <<'EOF'
const https = require('https'), fs = require('fs');
const s = https.createServer({key: fs.readFileSync(process.argv[2]), cert: fs.readFileSync(process.argv[3])},
  (req, res) => { res.writeHead(200, {'Content-Length': 5}); res.end('hello'); });
s.listen(0, '127.0.0.1', () => fs.writeFileSync(process.argv[4], String(s.address().port)));
EOF
    for variant in rsa ec; do
      if [ "$variant" = rsa ]; then SKEY="$TMP/tls/leaf-key.pem"; SCERT="$TMP/tls/chain.pem";
      else SKEY="$TMP/tls/ec-key.pem"; SCERT="$TMP/tls/ec-chain.pem"; fi
      rm -f "$TMP/tls/port"
      node "$TMP/tls/server.js" "$SKEY" "$SCERT" "$TMP/tls/port" >"$TMP/tls/srv.log" 2>&1 &
      SRV=$!
      i=0; while [ ! -f "$TMP/tls/port" ] && [ "$i" -lt 50 ]; do sleep 0.1; i=$((i+1)); done
      TPORT=$(cat "$TMP/tls/port")
      cat > "$TMP/tls/prog_en.prr" <<EOF
use std;
fn main() -> i64 {
  let mut client: TlsClient = tls_client_new();
  if tls_connect_host_ca(&mut client, "localhost", $TPORT, "$TMP/tls/root.pem") == false { return 10; }
  let s: Result<i64, i64> = tls_send(&client, "GET / HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n");
  match s { Ok(n) => { }, Err(e) => { return 20; } }
  let mut out: String = string_new();
  let mut total: i64 = 0;
  let mut go: i64 = 1;
  while go == 1 {
    let r: Result<i64, i64> = tls_recv(&mut client, &mut out, 4096);
    match r { Ok(n) => { if n == 0 { go = 0; } total = total + n; }, Err(e) => { return 30; } }
  }
  if total < 40 { return 40; }
  if string_len(&out) != total { return 41; }
  let c: bool = tls_close(&mut client);
  let mut bad: TlsClient = tls_client_new();
  let loopback: Ipv4Addr = ipv4_new(127, 0, 0, 1);
  if tls_connect_ca(&mut bad, &loopback, $TPORT, "$TMP/tls/root.pem") == true { return 50; }
  return 42;
}
EOF
      "$TMP/pirbabac" "$TMP/tls/prog_en.prr" "$TMP/tls/prog.s" && as "$TMP/tls/prog.s" -o "$TMP/tls/prog.o" && ld "$TMP/tls/prog.o" -o "$TMP/tls/prog0"
      set +e; timeout 20 "$TMP/tls/prog0"; rc=$?; set -e
      if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok std tls $variant chain handshake+echo+wrong-host reject (stage0)"
      else fail=$((fail+1)); echo "FAIL std tls $variant stage0 exit=$rc"; cat "$TMP/tls/srv.log"; fi
      "$TMP/pirbaba" "$TMP/tls/prog_en.prr" "$TMP/tls/prog1"
      set +e; timeout 20 "$TMP/tls/prog1"; rc=$?; set -e
      if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok std tls $variant chain handshake+echo+wrong-host reject (stage1)"
      else fail=$((fail+1)); echo "FAIL std tls $variant stage1 exit=$rc"; fi
      kill "$SRV" 2>/dev/null || true
    done
    # trilingual handshake (RSA server, BN + Banglish programs, stage1)
    rm -f "$TMP/tls/port"
    node "$TMP/tls/server.js" "$TMP/tls/leaf-key.pem" "$TMP/tls/chain.pem" "$TMP/tls/port" >"$TMP/tls/srv.log" 2>&1 &
    SRV=$!
    i=0; while [ ! -f "$TMP/tls/port" ] && [ "$i" -lt 50 ]; do sleep 0.1; i=$((i+1)); done
    TPORT=$(cat "$TMP/tls/port")
    cat > "$TMP/tls/prog_bn.prr" <<EOF
ব্যবহার std;
কাজ মূল() -> সংখ্যা {
  ধরো বদলানো client: টিএলএস_ক্লায়েন্ট = টিএলএস_ক্লায়েন্ট_নতুন();
  যদি টিএলএস_যোগ_হোস্ট_সিএ(&বদলানো client, "localhost", $TPORT, "$TMP/tls/root.pem") == মিথ্যা { ফেরত 10; }
  ধরো s: ফলাফল<সংখ্যা, সংখ্যা> = টিএলএস_পাঠাও(&client, "GET / HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n");
  মেলাও s { ঠিক(n) => { }, ভুল(e) => { ফেরত 20; } }
  ধরো বদলানো out: নিজলেখা = নিজলেখা_নতুন();
  ধরো বদলানো total: সংখ্যা = 0;
  ধরো বদলানো go: সংখ্যা = 1;
  যতক্ষণ go == 1 {
    ধরো r: ফলাফল<সংখ্যা, সংখ্যা> = টিএলএস_নাও(&বদলানো client, &বদলানো out, 4096);
    মেলাও r { ঠিক(n) => { যদি n == 0 { go = 0; } total = total + n; }, ভুল(e) => { ফেরত 30; } }
  }
  যদি total < 40 { ফেরত 40; }
  ধরো c: বুল = টিএলএস_বন্ধ(&বদলানো client);
  ফেরত 42;
}
EOF
    cat > "$TMP/tls/prog_banglish.prr" <<EOF
byabohar std;
kaj mul() -> songkhya {
  dhoro bodlano client: tls_klayent = tls_klayent_notun();
  jodi tls_jog_host_ca(&bodlano client, "localhost", $TPORT, "$TMP/tls/root.pem") == mittha { ferot 10; }
  dhoro s: folafol<songkhya, songkhya> = tls_pathao(&client, "GET / HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n");
  milao s { thik(n) => { }, bhul(e) => { ferot 20; } }
  dhoro bodlano out: nijlekha = nijlekha_notun();
  dhoro bodlano total: songkhya = 0;
  dhoro bodlano go: songkhya = 1;
  jotokkhon go == 1 {
    dhoro r: folafol<songkhya, songkhya> = tls_nao(&bodlano client, &bodlano out, 4096);
    milao r { thik(n) => { jodi n == 0 { go = 0; } total = total + n; }, bhul(e) => { ferot 30; } }
  }
  jodi total < 40 { ferot 40; }
  dhoro c: bul = tls_bondho(&bodlano client);
  ferot 42;
}
EOF
    for lang in bn banglish; do
      "$TMP/pirbaba" "$TMP/tls/prog_$lang.prr" "$TMP/tls/prog_$lang"
      set +e; timeout 20 "$TMP/tls/prog_$lang"; rc=$?; set -e
      if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok std tls handshake trilingual $lang"
      else fail=$((fail+1)); echo "FAIL std tls $lang exit=$rc"; fi
    done
    kill "$SRV" 2>/dev/null || true
  else pass=$((pass+1)); echo "ok https/tls skipped (no openssl)"; fi
else pass=$((pass+1)); echo "ok auth/https registry skipped (no node)"; fi

# ---- panic unwind observable order + miri interpreter ----
for comp in pirbabac pirbaba; do
  if [ "$comp" = pirbabac ]; then
    "$TMP/pirbabac" tests/runtime_fail/panic_uncaught.prr "$TMP/pu.s" && as "$TMP/pu.s" -o "$TMP/pu.o" && ld "$TMP/pu.o" -o "$TMP/pu"
  else
    "$TMP/pirbaba" tests/runtime_fail/panic_uncaught.prr "$TMP/pu"
  fi
  set +e; timeout 5 "$TMP/pu" > "$TMP/pu.out" 2> "$TMP/pu.err"; rc=$?; set -e
  if [ "$rc" = 101 ] && [ "$(cat "$TMP/pu.out")" = "4
3
2
1" ] && grep -q '^EN: panic: 7' "$TMP/pu.err" && grep -q '^BN: ' "$TMP/pu.err" && grep -q '^Banglish: panik: 7' "$TMP/pu.err"; then
    pass=$((pass+1)); echo "ok panic uncaught cleanup order $comp"
  else fail=$((fail+1)); echo "FAIL panic uncaught $comp exit=$rc out=$(cat "$TMP/pu.out")"; cat "$TMP/pu.err"; fi
done
for f in tests/miri/ok_en.prr tests/miri/ok_bn.prr tests/miri/ok_banglish.prr tests/miri/ok_heap.prr; do
  set +e; timeout 5 "$TMP/pirbaba" miri "$f" > "$TMP/miri.out" 2> "$TMP/miri.err"; rc=$?; set -e
  if [ "$rc" = 0 ] && grep -q 'miri: ok (main returned 42)' "$TMP/miri.out"; then
    pass=$((pass+1)); echo "ok miri $f"
  else fail=$((fail+1)); echo "FAIL miri $f exit=$rc"; cat "$TMP/miri.out" "$TMP/miri.err"; fi
done
for f in tests/miri/ub_*.prr; do
  set +e; timeout 5 "$TMP/pirbaba" miri "$f" > "$TMP/miri.out" 2> "$TMP/miri.err"; rc=$?; set -e
  if [ "$rc" = 101 ] && grep -Eq '^error at (.*:)?[0-9]+:[0-9]+' "$TMP/miri.err" && grep -q '^EN: miri: ' "$TMP/miri.err" && grep -q '^BN: ' "$TMP/miri.err" && grep -q '^Banglish: miri: ' "$TMP/miri.err"; then
    pass=$((pass+1)); echo "ok miri ub $f"
  else fail=$((fail+1)); echo "FAIL miri ub $f exit=$rc"; cat "$TMP/miri.out" "$TMP/miri.err"; fi
done
set +e; timeout 5 "$TMP/pirbaba" miri tests/miri/unsupported.prr > "$TMP/miri.out" 2> "$TMP/miri.err"; rc=$?; set -e
if [ "$rc" = 1 ] && grep -q '^EN: miri: unsupported' "$TMP/miri.err"; then
  pass=$((pass+1)); echo "ok miri unsupported exit 1"
else fail=$((fail+1)); echo "FAIL miri unsupported exit=$rc"; cat "$TMP/miri.err"; fi
if "$TMP/pirbaba" মিরি tests/miri/ok_bn.prr | grep -q 'মিরি: ঠিক আছে'; then
  pass=$((pass+1)); echo "ok miri bangla alias"
else fail=$((fail+1)); echo "FAIL miri bangla alias"; fi
set +e; "$TMP/pirbaba" miri "$TMP/no_such_file.prr" >/dev/null 2>&1; rc=$?; set -e
if [ "$rc" = 1 ]; then pass=$((pass+1)); echo "ok miri missing file exit 1"
else fail=$((fail+1)); echo "FAIL miri missing file exit=$rc"; fi
if "$TMP/pirbaba" help | grep -q 'pirbaba miri file.prr'; then
  pass=$((pass+1)); echo "ok miri in help"
else fail=$((fail+1)); echo "FAIL miri in help"; fi
# ---- borrow certificate gate: fact extraction + checker ----
if sh tests/borrow_cert.sh > "$TMP/bcert.log" 2>&1; then
  pass=$((pass+1)); echo "ok borrow cert gate ($(tail -1 "$TMP/bcert.log"))"
else fail=$((fail+1)); echo "FAIL borrow cert gate"; cat "$TMP/bcert.log"; fi
# ---- fuzz gate: adversarial inputs, no signal/hang/trap ----
if sh tests/fuzz.sh 200 20261218 > "$TMP/fuzz.log" 2>&1; then
  pass=$((pass+1)); echo "ok fuzz gate ($(tail -1 "$TMP/fuzz.log"))"
else fail=$((fail+1)); echo "FAIL fuzz gate"; cat "$TMP/fuzz.log"; fi
# ---- LSP: diagnostics/hover/completion trilingual ----
if command -v node >/dev/null 2>&1; then
  if node tests/lsp_test.js "$TMP/pirbaba" > "$TMP/lsp.log" 2>&1 && grep -q LSP_OK "$TMP/lsp.log"; then
    pass=$((pass+1)); echo "ok lsp diagnostics/hover/completion"
  else fail=$((fail+1)); echo "FAIL lsp"; cat "$TMP/lsp.log"; fi
else pass=$((pass+1)); echo "ok lsp skipped (no node)"; fi
if "$TMP/pirbaba" bhasha-server </dev/null; then pass=$((pass+1)); echo "ok lsp banglish alias EOF exit"
else fail=$((fail+1)); echo "FAIL lsp banglish alias"; fi
if "$TMP/pirbaba" ভাষা-সার্ভার </dev/null; then pass=$((pass+1)); echo "ok lsp bangla alias EOF exit"
else fail=$((fail+1)); echo "FAIL lsp bangla alias"; fi
# ---- shell completion: bash/zsh/fish print + install, trilingual ----
if "$TMP/pirbaba" completions bash > "$TMP/comp.bash" && bash -n "$TMP/comp.bash" \
   && grep -q 'complete -F _pirbaba pirbaba' "$TMP/comp.bash" \
   && cmp -s "$TMP/comp.bash" completions/pirbaba.bash \
   && "$TMP/pirbaba" puron zsh > "$TMP/comp.zsh" && grep -q '#compdef pirbaba' "$TMP/comp.zsh" \
   && cmp -s "$TMP/comp.zsh" completions/_pirbaba \
   && "$TMP/pirbaba" পূরণ fish > "$TMP/comp.fish" && grep -q 'complete -c pirbaba' "$TMP/comp.fish" \
   && cmp -s "$TMP/comp.fish" completions/pirbaba.fish; then
  pass=$((pass+1)); echo "ok completions bash/zsh/fish print (puron/পূরণ, shipped copies match)"
else fail=$((fail+1)); echo "FAIL completions print"; fi
if command -v zsh >/dev/null 2>&1; then
  if zsh -n "$TMP/comp.zsh"; then pass=$((pass+1)); echo "ok completions zsh syntax"
  else fail=$((fail+1)); echo "FAIL completions zsh syntax"; fi
else pass=$((pass+1)); echo "ok completions zsh syntax skipped (no zsh)"; fi
if command -v fish >/dev/null 2>&1; then
  if fish -n "$TMP/comp.fish"; then pass=$((pass+1)); echo "ok completions fish syntax"
  else fail=$((fail+1)); echo "FAIL completions fish syntax"; fi
else pass=$((pass+1)); echo "ok completions fish syntax skipped (no fish)"; fi
# simulate Tab in bash: subcommands (EN+BN), completions args, targets, flags
if bash -c '
  source "$1"
  COMP_WORDS=(pirbaba b); COMP_CWORD=1; _pirbaba
  case " ${COMPREPLY[*]} " in *" build "*) ;; *) exit 1;; esac
  COMP_WORDS=(pirbaba ব); COMP_CWORD=1; _pirbaba
  case " ${COMPREPLY[*]} " in *" বানাও "*) ;; *) exit 1;; esac
  COMP_WORDS=(pirbaba completions ""); COMP_CWORD=2; _pirbaba
  case " ${COMPREPLY[*]} " in *" install "*) ;; *) exit 1;; esac
  COMP_WORDS=(pirbaba build --target ""); COMP_CWORD=3; _pirbaba
  case " ${COMPREPLY[*]} " in *" arm64 "*) ;; *) exit 1;; esac
  COMP_WORDS=(pirbaba build --d); COMP_CWORD=2; _pirbaba
  case " ${COMPREPLY[*]} " in *" --debug "*) ;; *) exit 1;; esac
' _ "$TMP/comp.bash"; then
  pass=$((pass+1)); echo "ok completions bash Tab simulation (commands/targets/flags)"
else fail=$((fail+1)); echo "FAIL completions bash Tab simulation"; fi
mkdir -p "$TMP/comp-home"
if HOME="$TMP/comp-home" SHELL=/bin/bash "$TMP/pirbaba" completions install > "$TMP/comp-install.log" \
   && test -f "$TMP/comp-home/.local/share/bash-completion/completions/pirbaba" \
   && grep -q '# pirbaba completion' "$TMP/comp-home/.bashrc" \
   && HOME="$TMP/comp-home" "$TMP/pirbaba" পূরণ বসাও সব >> "$TMP/comp-install.log" \
   && test -f "$TMP/comp-home/.local/share/zsh/site-functions/_pirbaba" \
   && test -f "$TMP/comp-home/.config/fish/completions/pirbaba.fish" \
   && grep -q 'site-functions' "$TMP/comp-home/.zshrc" \
   && [ "$(grep -c '# pirbaba completion' "$TMP/comp-home/.bashrc")" = 1 ] \
   && [ "$(grep -c '# pirbaba completion' "$TMP/comp-home/.zshrc")" = 1 ]; then
  pass=$((pass+1)); echo "ok completions install bash+zsh+fish (rc wired, idempotent)"
else fail=$((fail+1)); echo "FAIL completions install"; cat "$TMP/comp-install.log"; fi
set +e; "$TMP/pirbaba" puron nosuchshell >/dev/null 2>"$TMP/comp-err.log"; rc=$?; set -e
if [ "$rc" = 1 ] && grep -q 'puron bosao' "$TMP/comp-err.log"; then
  pass=$((pass+1)); echo "ok completions unknown shell rejected (banglish usage)"
else fail=$((fail+1)); echo "FAIL completions unknown shell rc=$rc"; fi
# ---- -h/--help, -V/--version, no-args help (exit 0) ----
if "$TMP/pirbaba" -h | grep -q 'usage: pirbaba' && "$TMP/pirbaba" --help | grep -q 'completions install' \
   && "$TMP/pirbaba" build --help | grep -q 'usage: pirbaba' \
   && "$TMP/pirbaba" -V | grep -q '^pirbaba ' && "$TMP/pirbaba" --version | grep -q '^pirbaba ' \
   && "$TMP/pirbaba" | grep -q 'usage: pirbaba'; then
  pass=$((pass+1)); echo "ok cli -h/--help -V/--version no-args help exit 0"
else fail=$((fail+1)); echo "FAIL cli -h/-V/no-args"; fi
# ---- installed layout: std found via exe dir / PIRBABA_HOME ----
mkdir -p "$TMP/inst/install" "$TMP/inst/work" "$TMP/inst/layout/bin" "$TMP/inst/onlybin"
cp "$TMP/pirbaba" "$TMP/inst/install/pirbaba"
cp -r std "$TMP/inst/install/std"
cp "$TMP/pirbaba" "$TMP/inst/layout/bin/pirbaba"
cp -r std "$TMP/inst/layout/std"
cp "$TMP/pirbaba" "$TMP/inst/onlybin/pirbaba"
printf 'use std;\nfn main() -> i64 { let x: i64 = println_i64(42); return 0; }\n' > "$TMP/inst/work/app.prr"
if (cd "$TMP/inst/work" && ../install/pirbaba build --no-cache app.prr app >/dev/null && ./app | grep -q '^42$') \
   && (cd "$TMP/inst/work" && ../layout/bin/pirbaba build --no-cache app.prr app2 >/dev/null && ./app2 | grep -q '^42$') \
   && (cd "$TMP/inst/work" && PIRBABA_HOME="$TMP/inst/install" ../onlybin/pirbaba build --no-cache app.prr app3 >/dev/null && ./app3 | grep -q '^42$'); then
  pass=$((pass+1)); echo "ok installed std discovery (exe-dir, bin/../std, PIRBABA_HOME)"
else fail=$((fail+1)); echo "FAIL installed std discovery"; fi
# ---- install.sh: syntax + contract (network install tested manually) ----
if sh -n install.sh && grep -q 'sha256sum -c' install.sh && grep -q 'completions install' install.sh \
   && grep -q 'PIRBABA_HOME' install.sh && grep -q 'raw.githubusercontent.com/Pirbaba-lang/pirbaba-lang/main/install.sh' README.md; then
  pass=$((pass+1)); echo "ok install.sh syntax/checksum/completion/verify contract"
else fail=$((fail+1)); echo "FAIL install.sh contract"; fi
if "$TMP/pirbaba" help | grep -q 'completions install' && "$TMP/pirbaba" sahajjo | grep -q 'puron bosao' \
   && "$TMP/pirbaba" সাহায্য | grep -q 'পূরণ বসাও'; then
  pass=$((pass+1)); echo "ok completions trilingual help"
else fail=$((fail+1)); echo "FAIL completions help"; fi
# ---- tooling: debug info, incremental cache, lint, doc ----
mkdir -p "$TMP/tools"
printf '/// Adds one.\nfn helper(x: i64) -> i64 { return x + 1; }\nfn main() -> i64 { return helper(41); }\n' > "$TMP/tools/app.prr"
if "$TMP/pirbaba" build --debug --no-cache "$TMP/tools/app.prr" "$TMP/tools/app_dbg" \
   && "$TMP/tools/app_dbg"; test $? = 42; then
  pass=$((pass+1)); echo "ok debug build runs exit 42"
else fail=$((fail+1)); echo "FAIL debug build run"; fi
if command -v readelf >/dev/null 2>&1; then
  if readelf -S "$TMP/tools/app_dbg" | grep -q '\.debug_info' \
     && readelf -S "$TMP/tools/app_dbg" | grep -q '\.debug_line' \
     && readelf -S "$TMP/tools/app_dbg" | grep -q '\.debug_abbrev' \
     && readelf --debug-dump=info "$TMP/tools/app_dbg" | grep -q 'DW_AT_name.*helper' \
     && readelf --debug-dump=info "$TMP/tools/app_dbg" | grep -q 'DW_AT_decl_line.*2' \
     && readelf --debug-dump=decodedline "$TMP/tools/app_dbg" | grep -q 'app\.prr.*2'; then
    pass=$((pass+1)); echo "ok debug ELF DWARF sections/info/line (readelf)"
  else fail=$((fail+1)); echo "FAIL debug ELF DWARF readelf"; fi
  if command -v objdump >/dev/null 2>&1 && objdump -h "$TMP/tools/app_dbg" | grep -q '\.debug_line'; then
    pass=$((pass+1)); echo "ok debug ELF sections (objdump)"
  else pass=$((pass+1)); echo "ok debug objdump skipped (no objdump)"; fi
else
  if grep -aq '\.debug_info' "$TMP/tools/app_dbg" && grep -aq 'helper' "$TMP/tools/app_dbg"; then
    pass=$((pass+1)); echo "ok debug ELF sections (binary grep, no readelf)"
  else fail=$((fail+1)); echo "FAIL debug ELF sections grep"; fi
  pass=$((pass+1)); echo "ok debug objdump skipped (no readelf/objdump)"
fi
if "$TMP/pirbaba" banao --dibag --cache-chhara "$TMP/tools/app.prr" "$TMP/tools/app_dbg2" \
   && "$TMP/pirbaba" বানাও --ডিবাগ --ক্যাশ-ছাড়া "$TMP/tools/app.prr" "$TMP/tools/app_dbg3" \
   && grep -aq '\.debug_info' "$TMP/tools/app_dbg2" && grep -aq '\.debug_info' "$TMP/tools/app_dbg3"; then
  pass=$((pass+1)); echo "ok debug banglish/bangla flags"
else fail=$((fail+1)); echo "FAIL debug banglish/bangla flags"; fi
if "$TMP/pirbaba" build --debug --no-cache "$TMP/tools/app.prr" "$TMP/tools/app.s" \
   && grep -q 'pirbaba debug: fn helper line 2' "$TMP/tools/app.s" \
   && grep -q '\.section \.debug_info' "$TMP/tools/app.s" \
   && grep -q '\.section \.debug_line' "$TMP/tools/app.s" \
   && as "$TMP/tools/app.s" -o "$TMP/tools/app.o" && ld "$TMP/tools/app.o" -o "$TMP/tools/app_asm" \
   && "$TMP/tools/app_asm"; test $? = 42; then
  pass=$((pass+1)); echo "ok debug asm .s DWARF directives assemble+run 42"
else fail=$((fail+1)); echo "FAIL debug asm"; fi
if command -v readelf >/dev/null 2>&1; then
  if readelf -S "$TMP/tools/app_asm" | grep -q '\.debug_info' \
     && readelf --debug-dump=info "$TMP/tools/app_asm" | grep -q 'DW_AT_name.*helper'; then
    pass=$((pass+1)); echo "ok debug asm linked DWARF (readelf)"
  else fail=$((fail+1)); echo "FAIL debug asm linked DWARF"; fi
else pass=$((pass+1)); echo "ok debug asm readelf skipped"; fi
# incremental cache: whole-program sha256 key in .pirbaba-cache
mkdir -p "$TMP/cacheproj"
rm -rf "$TMP/cacheproj/.pirbaba-cache"
printf 'fn val() -> i64 { return 41; }\n' > "$TMP/cacheproj/helper.prr"
printf 'mod helper;\nuse helper;\nfn main() -> i64 { return val() + 1; }\n' > "$TMP/cacheproj/main.prr"
if (cd "$TMP/cacheproj" && "$TMP/pirbaba" build main.prr app1 >miss.log && grep -q 'cache: miss' miss.log && test -d .pirbaba-cache); then
  pass=$((pass+1)); echo "ok cache first build miss + .pirbaba-cache"
else fail=$((fail+1)); echo "FAIL cache first build"; fi
if (cd "$TMP/cacheproj" && "$TMP/pirbaba" build main.prr app2 >hit.log && grep -q 'cache: hit' hit.log && cmp app1 app2 && ./app2; test $? = 42); then
  pass=$((pass+1)); echo "ok cache second build hit byte-identical exit 42"
else fail=$((fail+1)); echo "FAIL cache second build hit"; fi
printf 'fn val() -> i64 { return 40; }\n' > "$TMP/cacheproj/helper.prr"
set +e; (cd "$TMP/cacheproj" && "$TMP/pirbaba" build main.prr app3 >miss2.log && ./app3); rc=$?; set -e
if [ "$rc" = 41 ] && grep -q 'cache: miss' "$TMP/cacheproj/miss2.log"; then
  pass=$((pass+1)); echo "ok cache dep change misses (exit 41)"
else fail=$((fail+1)); echo "FAIL cache dep change rc=$rc"; fi
if (cd "$TMP/cacheproj" && "$TMP/pirbaba" banao main.prr app4 >hit2.log && grep -q 'pawa geche' hit2.log \
    && "$TMP/pirbaba" বানাও main.prr app5 >hit3.log && grep -q 'ক্যাশ: হিট' hit3.log && cmp app4 app5); then
  pass=$((pass+1)); echo "ok cache banglish/bangla hit messages"
else fail=$((fail+1)); echo "FAIL cache banglish/bangla hit"; fi
if (cd "$TMP/cacheproj" && "$TMP/pirbaba" build --no-cache main.prr app6 >nc.log && ! grep -q 'cache:' nc.log && cmp app5 app6); then
  pass=$((pass+1)); echo "ok cache --no-cache opt-out byte-identical"
else fail=$((fail+1)); echo "FAIL cache --no-cache"; fi
# lint: unused var/fn, unreachable, needless mut, == true
printf 'fn unused_helper(x: i64) -> i64 { return x; }\nfn main() -> i64 {\n  let unused_var: i64 = 5;\n  let mut needless: i64 = 40;\n  let flag: bool = true;\n  if flag == true {\n    return needless + 2;\n    let unreachable_var: i64 = 1;\n  }\n  return 0;\n}\n' > "$TMP/tools/linty.prr"
if "$TMP/pirbaba" lint "$TMP/tools/linty.prr" >"$TMP/tools/lint.log" \
   && grep -q 'unused-function' "$TMP/tools/lint.log" \
   && grep -q 'unused-variable' "$TMP/tools/lint.log" \
   && grep -q 'needless-mut' "$TMP/tools/lint.log" \
   && grep -q 'eq-bool' "$TMP/tools/lint.log" \
   && grep -q 'unreachable-code' "$TMP/tools/lint.log" \
   && grep -q 'lint: .*warning(s)' "$TMP/tools/lint.log"; then
  pass=$((pass+1)); echo "ok lint all five checks exit 0"
else fail=$((fail+1)); echo "FAIL lint checks"; cat "$TMP/tools/lint.log"; fi
set +e; "$TMP/pirbaba" lint --deny-warnings "$TMP/tools/linty.prr" >/dev/null; rc=$?; set -e
if [ "$rc" = 1 ]; then pass=$((pass+1)); echo "ok lint --deny-warnings exit 1"
else fail=$((fail+1)); echo "FAIL lint deny rc=$rc"; fi
if "$TMP/pirbaba" poramorsho "$TMP/tools/linty.prr" | grep -q 'poramorsho:.*sotorkota:.*unused-variable'; then
  pass=$((pass+1)); echo "ok lint banglish diagnostics"
else fail=$((fail+1)); echo "FAIL lint banglish"; fi
set +e; "$TMP/pirbaba" পরামর্শ --সতর্কতা-নিষেধ "$TMP/tools/linty.prr" >"$TMP/tools/lint_bn.log"; rc=$?; set -e
if [ "$rc" = 1 ] && grep -q 'পরামর্শ:.*সতর্কতা:' "$TMP/tools/lint_bn.log"; then
  pass=$((pass+1)); echo "ok lint bangla diagnostics + deny exit 1"
else fail=$((fail+1)); echo "FAIL lint bangla rc=$rc"; fi
printf 'fn helper(x: i64) -> i64 { return x + 1; }\nfn main() -> i64 {\n  let mut total: i64 = 0;\n  total = total + helper(41);\n  return total;\n}\n' > "$TMP/tools/clean.prr"
if "$TMP/pirbaba" lint "$TMP/tools/clean.prr" | grep -q 'lint: ok'; then
  pass=$((pass+1)); echo "ok lint clean file ok"
else fail=$((fail+1)); echo "FAIL lint clean"; fi
set +e; "$TMP/pirbaba" lint >/dev/null 2>&1; rc=$?; set -e
if [ "$rc" = 1 ]; then pass=$((pass+1)); echo "ok lint usage exit 1"
else fail=$((fail+1)); echo "FAIL lint usage rc=$rc"; fi
# doc: /// + signatures to markdown/html
printf '//! Module docs.\n/// Adds one.\n/// Second line.\nfn helper(x: i64) -> i64 { return x + 1; }\n/// A point.\nstruct Point { x: i64, y: i64 }\nfn main() -> i64 { return helper(41); }\n' > "$TMP/tools/doc.prr"
if "$TMP/pirbaba" doc "$TMP/tools/doc.prr" >"$TMP/tools/doc.md" \
   && grep -q '# .* - Documentation' "$TMP/tools/doc.md" \
   && grep -q 'Module docs' "$TMP/tools/doc.md" \
   && grep -q '## helper (function)' "$TMP/tools/doc.md" \
   && grep -q 'fn helper(x: i64) -> i64' "$TMP/tools/doc.md" \
   && grep -q 'Adds one' "$TMP/tools/doc.md" \
   && grep -q '## Point (struct)' "$TMP/tools/doc.md"; then
  pass=$((pass+1)); echo "ok doc markdown signatures + /// comments"
else fail=$((fail+1)); echo "FAIL doc markdown"; cat "$TMP/tools/doc.md"; fi
if "$TMP/pirbaba" doc "$TMP/tools/doc.prr" "$TMP/tools/doc.html" >/dev/null \
   && grep -q '<h2>helper' "$TMP/tools/doc.html" \
   && grep -q 'fn helper(x: i64) -&gt; i64' "$TMP/tools/doc.html" \
   && grep -q '<p>Adds one.</p>' "$TMP/tools/doc.html"; then
  pass=$((pass+1)); echo "ok doc html output file"
else fail=$((fail+1)); echo "FAIL doc html"; fi
if "$TMP/pirbaba" noti "$TMP/tools/doc.prr" | grep -q 'Nothi' \
   && "$TMP/pirbaba" নথি "$TMP/tools/doc.prr" --আকৃতি html | grep -q 'নথি'; then
  pass=$((pass+1)); echo "ok doc banglish/bangla commands"
else fail=$((fail+1)); echo "FAIL doc banglish/bangla"; fi
set +e; "$TMP/pirbaba" doc >/dev/null 2>&1; rc=$?; set -e
if [ "$rc" = 1 ]; then pass=$((pass+1)); echo "ok doc usage exit 1"
else fail=$((fail+1)); echo "FAIL doc usage rc=$rc"; fi
if "$TMP/pirbaba" help | grep -q 'pirbaba lint' && "$TMP/pirbaba" help | grep -q 'pirbaba doc' \
   && "$TMP/pirbaba" sahajjo | grep -q 'poramorsho' && "$TMP/pirbaba" সাহায্য | grep -q 'পরামর্শ'; then
  pass=$((pass+1)); echo "ok tooling in trilingual help"
else fail=$((fail+1)); echo "FAIL tooling help"; fi
rm -rf examples/hello/.pirbaba-cache
# ---- FFI C interop: extern "C" import/export, both compilers ----
if command -v cc >/dev/null 2>&1; then
  cc -c tests/ffi.c -o "$TMP/ffi_c.o" 2>/dev/null
  cc -c -DFFI_C_MAIN tests/ffi.c -o "$TMP/ffi_cmain.o" 2>/dev/null
  for comp in pirbabac pirbabac1; do
    for lang in en bn banglish; do
      if "$TMP/$comp" "tests/cases/ffi_$lang.prr" "$TMP/ffi.s" && as "$TMP/ffi.s" -o "$TMP/ffi.o" && ld "$TMP/ffi.o" "$TMP/ffi_c.o" -o "$TMP/ffi_prog" 2>/dev/null; then
        set +e; timeout 5 "$TMP/ffi_prog"; rc=$?; set -e
        if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok ffi $comp ffi_$lang Pirbaba->C exit 42"
        else fail=$((fail+1)); echo "FAIL ffi $comp ffi_$lang exit=$rc"; fi
      else fail=$((fail+1)); echo "FAIL ffi $comp ffi_$lang compile/link"; fi
    done
    if "$TMP/$comp" tests/ffi_export_en.prr "$TMP/ffi.s" && as "$TMP/ffi.s" -o "$TMP/ffi.o" && ld "$TMP/ffi.o" "$TMP/ffi_cmain.o" -o "$TMP/ffi_cmain" 2>/dev/null; then
      set +e; timeout 5 "$TMP/ffi_cmain"; rc=$?; set -e
      if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok ffi $comp C main->exported Pirbaba exit 42"
      else fail=$((fail+1)); echo "FAIL ffi $comp C main exit=$rc"; fi
    else fail=$((fail+1)); echo "FAIL ffi $comp C main compile/link"; fi
  done
  # single binary: --link object/archive/shared, manifest link, --obj+header
  for lang in en bn banglish; do
    if "$TMP/pirbaba" build "tests/cases/ffi_$lang.prr" "$TMP/ffi_bin" --link "$TMP/ffi_c.o" 2>/dev/null; then
      set +e; timeout 5 "$TMP/ffi_bin"; rc=$?; set -e
      if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok ffi single-binary --link object ffi_$lang exit 42"
      else fail=$((fail+1)); echo "FAIL ffi single-binary ffi_$lang exit=$rc"; fi
    else fail=$((fail+1)); echo "FAIL ffi single-binary ffi_$lang build"; fi
  done
  ar rcs "$TMP/libffi.a" "$TMP/ffi_c.o"
  if "$TMP/pirbaba" build tests/cases/ffi_en.prr "$TMP/ffi_bin" --link "$TMP/libffi.a" 2>/dev/null; then
    set +e; timeout 5 "$TMP/ffi_bin"; rc=$?; set -e
    if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok ffi single-binary --link archive exit 42"
    else fail=$((fail+1)); echo "FAIL ffi archive exit=$rc"; fi
  else fail=$((fail+1)); echo "FAIL ffi archive build"; fi
  cc -shared -fPIC tests/ffi.c -o "$TMP/libffi.so" 2>/dev/null
  if "$TMP/pirbaba" build tests/cases/ffi_en.prr "$TMP/ffi_bin" --link "$TMP/libffi.so" --link "-Wl,-rpath,$TMP" 2>/dev/null; then
    set +e; timeout 5 "$TMP/ffi_bin"; rc=$?; set -e
    if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok ffi single-binary --link shared exit 42"
    else fail=$((fail+1)); echo "FAIL ffi shared exit=$rc"; fi
  else fail=$((fail+1)); echo "FAIL ffi shared build"; fi
  mkdir -p "$TMP/ffiproj"
  cp tests/cases/ffi_en.prr "$TMP/ffiproj/main.prr"
  cp "$TMP/ffi_c.o" "$TMP/ffiproj/"
  printf 'name = "ffiproj"\nentry = "main.prr"\nlink = "ffi_c.o"\n' > "$TMP/ffiproj/pirbaba.toml"
  if (cd "$TMP/ffiproj" && "$TMP/pirbaba" build >/dev/null 2>&1); then
    set +e; timeout 5 "$TMP/ffiproj/ffiproj"; rc=$?; set -e
    if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok ffi manifest link exit 42"
    else fail=$((fail+1)); echo "FAIL ffi manifest exit=$rc"; fi
  else fail=$((fail+1)); echo "FAIL ffi manifest build"; fi
  if "$TMP/pirbaba" header tests/cases/ffi_en.prr "$TMP/ffi.h" \
     && "$TMP/pirbaba" shironam tests/cases/ffi_banglish.prr "$TMP/ffi_bl.h" \
     && "$TMP/pirbaba" শিরোনাম tests/cases/ffi_bn.prr "$TMP/ffi_bn.h" \
     && grep -q 'pir_add' "$TMP/ffi.h" && grep -q 'pir_add' "$TMP/ffi_bl.h" && grep -q 'pir_add' "$TMP/ffi_bn.h" \
     && "$TMP/pirbaba" build tests/ffi_export_en.prr "$TMP/pir_exp.o" 2>/dev/null \
     && cc tests/ffi_main.c "$TMP/pir_exp.o" "$TMP/ffi_c.o" -I"$TMP" -o "$TMP/ffi_hdr_main" 2>/dev/null; then
    set +e; timeout 5 "$TMP/ffi_hdr_main"; rc=$?; set -e
    if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok ffi header|shironam|শিরোনাম + --obj C main exit 42"
    else fail=$((fail+1)); echo "FAIL ffi header/obj exit=$rc"; fi
  else fail=$((fail+1)); echo "FAIL ffi header/obj build"; fi
  if "$TMP/pirbaba" check tests/cases/ffi_en.prr >/dev/null; then
    pass=$((pass+1)); echo "ok ffi check (no link)"
  else fail=$((fail+1)); echo "FAIL ffi check"; fi
  # ---- R17 std/dl: opt-in dynamic loading, both compilers ----
  cc -shared -fPIC tests/dl_fixture.c -o "$TMP/libpir_dl.so" 2>/dev/null
  for lang in en bn banglish; do
    if "$TMP/pirbaba" build "tests/cases/dl_$lang.prr" "$TMP/dl_bin" --link -lc 2>/dev/null; then
      set +e; timeout 5 "$TMP/dl_bin" "$TMP/libpir_dl.so"; rc=$?; set -e
      if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok dl stage1 dl_$lang dlopen fixture+libc exit 42"
      else fail=$((fail+1)); echo "FAIL dl stage1 dl_$lang exit=$rc"; fi
    else fail=$((fail+1)); echo "FAIL dl stage1 dl_$lang build"; fi
    if "$TMP/pirbabac" "tests/cases/dl_$lang.prr" "$TMP/dl_seed.s" && cc -nostartfiles "$TMP/dl_seed.s" -o "$TMP/dl_seed_bin" -lc 2>/dev/null; then
      set +e; timeout 5 "$TMP/dl_seed_bin" "$TMP/libpir_dl.so"; rc=$?; set -e
      if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok dl seed dl_$lang dlopen fixture+libc exit 42"
      else fail=$((fail+1)); echo "FAIL dl seed dl_$lang exit=$rc"; fi
    else fail=$((fail+1)); echo "FAIL dl seed dl_$lang compile/link"; fi
  done
  # R35: concurrent dl_call into libc from workers (foreign
  # start must spawn real pthreads; clone+SETTLS FS pointed at
  # the control block and concurrent malloc segfaulted)
  for lang in en bn banglish; do
    if "$TMP/pirbaba" build "tests/cases/dl_thread_$lang.prr" "$TMP/dl_thread_bin" --link -lc 2>/dev/null; then
      set +e; timeout 10 "$TMP/dl_thread_bin"; rc=$?; set -e
      if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok dl stage1 dl_thread_$lang concurrent libc malloc exit 42"
      else fail=$((fail+1)); echo "FAIL dl stage1 dl_thread_$lang exit=$rc"; fi
    else fail=$((fail+1)); echo "FAIL dl stage1 dl_thread_$lang build"; fi
    if "$TMP/pirbabac" "tests/cases/dl_thread_$lang.prr" "$TMP/dl_thread_seed.s" && cc -nostartfiles "$TMP/dl_thread_seed.s" -o "$TMP/dl_thread_seed_bin" -lc 2>/dev/null; then
      set +e; timeout 10 "$TMP/dl_thread_seed_bin"; rc=$?; set -e
      if [ "$rc" = 42 ]; then pass=$((pass+1)); echo "ok dl seed dl_thread_$lang concurrent libc malloc exit 42"
      else fail=$((fail+1)); echo "FAIL dl seed dl_thread_$lang exit=$rc"; fi
    else fail=$((fail+1)); echo "FAIL dl seed dl_thread_$lang compile/link"; fi
  done
  # dl is opt-in: use std alone must stay a static no-INTERP binary
  printf 'use std;\nfn main() -> i64 { let p: i64 = print("hi\\n"); return 42; }\n' > "$TMP/hello_std.prr"
  if env -i "$TMP/pirbaba" build "$TMP/hello_std.prr" "$TMP/hello_std" 2>/dev/null; then
    set +e; timeout 5 "$TMP/hello_std" >/dev/null; rc=$?; set -e
    interp=0
    if command -v readelf >/dev/null 2>&1 && readelf -l "$TMP/hello_std" 2>/dev/null | grep -q INTERP; then interp=1; fi
    if [ "$rc" = 42 ] && [ "$interp" = 0 ]; then pass=$((pass+1)); echo "ok dl opt-in: use std static no-INTERP exit 42 (env -i)"
    else fail=$((fail+1)); echo "FAIL use std static rc=$rc interp=$interp"; fi
  else fail=$((fail+1)); echo "FAIL use std static build"; fi
else pass=$((pass+1)); echo "ok ffi skipped (no cc)"; fi
# ---- constant-time source audit (timing mode is standalone: ----
# ---- tests/constant_time.sh --quick/--strict on a quiet host) ----
if sh tests/constant_time.sh --audit-only --strict >"$TMP/constant_time.log" 2>&1; then
  pass=$((pass+1)); echo "ok constant-time source audit (no high/med secret branch/table findings)"
else fail=$((fail+1)); echo "FAIL constant-time source audit"; cat "$TMP/constant_time.log"; fi
# ---- SQLite interop with real sqlite3 (skips when absent) ----
if sh tests/sqlite_interop.sh "$TMP/pirbabac" >"$TMP/sqlite_interop.log" 2>&1; then
  pass=$((pass+1)); echo "ok sqlite interop (real sqlite3, both directions)"
else fail=$((fail+1)); echo "FAIL sqlite interop"; cat "$TMP/sqlite_interop.log"; fi
# ---- output-open diagnostic: ETXTBSY / bad dir, never "assembler error" ----
printf 'fn main() -> i64 { return 42; }\n' > "$TMP/outdiag.prr"
set +e; "$TMP/pirbaba" "$TMP/outdiag.prr" "$TMP/no_such_dir/out" 2>"$TMP/outdiag.err"; rc=$?; set -e
if [ "$rc" = 1 ] && grep -q "cannot write output" "$TMP/outdiag.err" && grep -q "errno 2" "$TMP/outdiag.err" && ! grep -q "assembler error" "$TMP/outdiag.err"; then
  pass=$((pass+1)); echo "ok output-open bad-dir diagnostic (path+errno, not assembler)"
else fail=$((fail+1)); echo "FAIL output-open bad-dir rc=$rc"; cat "$TMP/outdiag.err"; fi
printf 'fn main() -> i64 { let mut i: i64 = 0; while i < 2000000000 { i = i + 1; } return 42; }\n' > "$TMP/outloop.prr"
if "$TMP/pirbaba" "$TMP/outloop.prr" "$TMP/outloop_bin" 2>/dev/null; then
  "$TMP/outloop_bin" & outloop_pid=$!
  sleep 1
  set +e; "$TMP/pirbaba" "$TMP/outdiag.prr" "$TMP/outloop_bin" 2>"$TMP/outbusy.err"; rc=$?; set -e
  kill "$outloop_pid" 2>/dev/null; wait "$outloop_pid" 2>/dev/null || true
  if [ "$rc" = 1 ] && grep -q "text file busy" "$TMP/outbusy.err" && grep -q "errno 26" "$TMP/outbusy.err" && ! grep -q "assembler error" "$TMP/outbusy.err"; then
    pass=$((pass+1)); echo "ok output-open ETXTBSY diagnostic (running program named)"
  else fail=$((fail+1)); echo "FAIL output-open ETXTBSY rc=$rc"; cat "$TMP/outbusy.err"; fi
else fail=$((fail+1)); echo "FAIL output-open ETXTBSY loop build"; fi
echo "== $pass passed, $fail failed =="
[ "$fail" = 0 ]
