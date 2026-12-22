#!/bin/sh
# Suite-port gate measurement: run the legacy suite cases
# (tests/cases/*.prr, expect exit 42) through the Rust compiler.
# Report-only until parity: prints pass/total, all failures,
# and a failure-class summary over ALL failures.
# Usage: suite_port.sh <rust-pirbaba-binary> <repo-root>
# Programs run with cwd = repo root (fs cases read README.md/std
# relative paths, as under the product suite harness).
set -u
BIN=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
ROOT=$(cd "$2" && pwd)
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
pass=0; total=0; shown=0
: > "$TMP/classes"
# Layer probe for wrong-exit / ir-subset failures: which execution
# layer first diverges from the assembly oracle (exit 42)?
# interp = AST interpreter, ir = IR interpreter, c/ssa = backends.
probe() {
  (cd "$ROOT" && timeout 5 "$BIN" run --interp "$1") >"$TMP/p.out" 2>"$TMP/p1.err"; pi=$?
  (cd "$ROOT" && timeout 5 "$BIN" run-ir "$1") >"$TMP/p.out" 2>"$TMP/p2.err"; pr=$?
  pc=buildfail; ps=buildfail
  if timeout 20 "$BIN" build --backend c "$1" -o "$TMP/prog-c" >"$TMP/p.out" 2>"$TMP/p.err"; then
    (cd "$ROOT" && timeout 5 "$TMP/prog-c") >"$TMP/p.out" 2>"$TMP/p.err"; pc=$?
  fi
  if timeout 20 "$BIN" build --backend ssa "$1" -o "$TMP/prog-s" >"$TMP/p.out" 2>"$TMP/p.err"; then
    (cd "$ROOT" && timeout 5 "$TMP/prog-s") >"$TMP/p.out" 2>"$TMP/p.err"; ps=$?
  fi
  echo "  probe interp=$pi ir=$pr c=$pc ssa=$ps interp_err=$(head -1 "$TMP/p1.err") ir_err=$(head -1 "$TMP/p2.err")"
}
for f in "$ROOT"/tests/cases/*.prr; do
  case "$f" in *ffi_*|*dl_*) continue;; esac
  total=$((total + 1))
  if timeout 20 "$BIN" build "$f" -o "$TMP/prog" >"$TMP/b.out" 2>"$TMP/b.err"; then
    (cd "$ROOT" && timeout 5 "$TMP/prog") >"$TMP/r.out" 2>"$TMP/r.err"; rc=$?
    if [ "$rc" = 42 ]; then pass=$((pass + 1)); continue; fi
    reason="exit=$rc"
    echo "wrong-exit" >> "$TMP/classes"
  else
    reason="build: $(head -1 "$TMP/b.err")"
    first=$(head -1 "$TMP/b.err")
    case "$first" in
      *"not modelled"*) echo "unmodelled-std" >> "$TMP/classes";;
      *"unknown function"*) echo "unknown-function" >> "$TMP/classes";;
      *"missing module"*) echo "missing-module" >> "$TMP/classes";;
      *"outside the IR subset"*|*"IR subset"*) echo "ir-subset" >> "$TMP/classes";;
      *"expected"*) echo "parser-expected" >> "$TMP/classes";;
      *"moved"*) echo "checker-moved" >> "$TMP/classes";;
      *"unknown trait"*) echo "checker-unknown-trait" >> "$TMP/classes";;
      *"unknown struct"*) echo "checker-unknown-struct" >> "$TMP/classes";;
      *"no method"*) echo "checker-no-method" >> "$TMP/classes";;
      *"duplicate"*) echo "checker-duplicate" >> "$TMP/classes";;
      *"await"*) echo "checker-await" >> "$TMP/classes";;
      *"immutable"*|*"cannot assign"*) echo "checker-immutable" >> "$TMP/classes";;
      *"return"*) echo "checker-return" >> "$TMP/classes";;
      *"capture"*) echo "checker-capture" >> "$TMP/classes";;
      *"overload"*|*"argument"*) echo "checker-args" >> "$TMP/classes";;
      *) echo "other-build" >> "$TMP/classes";;
    esac
  fi
  echo "FAIL $f $reason"
  case "$reason" in
    exit=*|*"IR subset"*) probe "$f";;
  esac
  shown=$((shown + 1))
done
echo "SUITE-PORT rust compiler on legacy cases: $pass/$total exit-42"
echo "SUITE-PORT failure classes:"
sort "$TMP/classes" | uniq -c | sort -rn | while read -r n class; do
  echo "  $class: $n"
done
