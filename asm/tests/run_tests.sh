#!/usr/bin/env bash
# End-to-end tests for ferroc, the Ferrum compiler written in assembly.
# ferroc compiles a snippet, as/ld link it with runtime.s, we run the
# binary and check its exit code.
# Run it (from anywhere):  ./tests/run_tests.sh     or `make test`
set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
ASM_DIR="$(cd "$HERE/.." && pwd)"
FERROC="$ASM_DIR/ferroc"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

if ! as "$ASM_DIR/../runtime.s" -o "$TMP/runtime.o" 2>"$TMP/err"; then
    echo "FAIL setup: cannot assemble runtime.s: $(cat "$TMP/err")"; exit 1
fi

PASS=0; FAIL=0
report_fail() { echo "FAIL: $1"; FAIL=$((FAIL + 1)); }

# check <expected-exit-code>   -- program source on stdin
check() {
    local expected="$1"
    cat > "$TMP/prog.f"
    if ! "$FERROC" "$TMP/prog.f" "$TMP/prog.s" 2>"$TMP/err"; then
        report_fail "ferroc rejected a valid program: $(cat "$TMP/err")"; return
    fi
    if ! as "$TMP/prog.s" -o "$TMP/prog.o" 2>"$TMP/err"; then
        report_fail "generated asm does not assemble: $(cat "$TMP/err")"; return
    fi
    if ! ld "$TMP/runtime.o" "$TMP/prog.o" -o "$TMP/prog" 2>"$TMP/err"; then
        report_fail "link failed: $(cat "$TMP/err")"; return
    fi
    "$TMP/prog"
    local got=$?
    if [ "$got" -eq "$expected" ]; then PASS=$((PASS + 1));
    else report_fail "expected exit $expected, got $got"; fi
}

# check_file <expected> <path-to-.f>
check_file() {
    local expected="$1" path="$2"
    if ! "$FERROC" "$path" "$TMP/prog.s" 2>"$TMP/err"; then
        report_fail "ferroc rejected $path: $(cat "$TMP/err")"; return
    fi
    as "$TMP/prog.s" -o "$TMP/prog.o" && ld "$TMP/runtime.o" "$TMP/prog.o" -o "$TMP/prog"
    "$TMP/prog"
    local got=$?
    if [ "$got" -eq "$expected" ]; then PASS=$((PASS + 1));
    else report_fail "$path: expected exit $expected, got $got"; fi
}

# check_fails -- the compiler must reject the source on stdin
check_fails() {
    cat > "$TMP/prog.f"
    if "$FERROC" "$TMP/prog.f" "$TMP/prog.s" 2>/dev/null; then
        report_fail "compiler accepted an invalid program"
    else PASS=$((PASS + 1)); fi
}

# ---- the shipped examples -------------------------------------------
check_file 42 "$ASM_DIR/../examples/forty_two.f"
check_file 42 "$ASM_DIR/../examples/helpers.f"

# ---- arithmetic, precedence, parentheses ----------------------------
check 14 <<'EOF'
fn main() -> i64 { return 2 + 3 * 4; }
EOF
check 20 <<'EOF'
fn main() -> i64 { return (2 + 3) * 4; }
EOF
check 12 <<'EOF'
fn main() -> i64 { return 100 / 5 - 8; }
EOF
check 42 <<'EOF'
fn main() -> i64 { return 50 - 8; }
EOF

# ---- comparisons and unary minus ------------------------------------
check 1 <<'EOF'
fn main() -> i64 { return 3 < 5; }
EOF
check 0 <<'EOF'
fn main() -> i64 { return 5 < 3; }
EOF
check 1 <<'EOF'
fn main() -> i64 { return 7 > 2 + 3; }
EOF
check 42 <<'EOF'
fn main() -> i64 { return -5 + 47; }
EOF
check 42 <<'EOF'
fn main() -> i64 { return 0 - -42; }
EOF

# ---- let variables ----------------------------------------------------
check 42 <<'EOF'
fn main() -> i64 {
    let x: i64 = 20;
    let y: i64 = x + 2;
    return y * 2 - 2;
}
EOF

# ---- function calls: simple, nested, in expressions, recursive -------
check 42 <<'EOF'
fn add(a: i64, b: i64) -> i64 { return a + b; }
fn main() -> i64 { return add(19, 23); }
EOF
check 42 <<'EOF'
fn add(a: i64, b: i64) -> i64 { return a + b; }
fn main() -> i64 { return add(add(10, 2), add(20, 10)); }
EOF
check 42 <<'EOF'
fn add(a: i64, b: i64) -> i64 { return a + b; }
fn main() -> i64 { return 1 + add(20, 21) * 1; }
EOF
check 42 <<'EOF'
fn double(x: i64) -> i64 { return x + x; }
fn main() -> i64 { return double(double(10)) + 2; }
EOF
check 21 <<'EOF'
fn sum6(a: i64, b: i64, c: i64, d: i64, e: i64, f: i64) -> i64 {
    return a + b + c + d + e + f;
}
fn main() -> i64 { return sum6(1, 2, 3, 4, 5, 6); }
EOF

# ---- comments and whitespace -----------------------------------------
check 42 <<'EOF'
// leading comment
fn main() -> i64 {   // trailing comment
    return 40 + 2;   // the answer
}
EOF

# ---- error cases: compiler must reject -------------------------------
check_fails <<'EOF'
fn main() -> i64 { return nope; }
EOF
check_fails <<'EOF'
fn main() -> i64 { return 1 + ; }
EOF
check_fails <<'EOF'
fn main() -> i64 { let x: i64 = 1 }
EOF

# ---- CLI: no arguments is a usage error (exit 2) ---------------------
"$FERROC" >/dev/null 2>&1
if [ "$?" -eq 2 ]; then PASS=$((PASS + 1)); else report_fail "no-args exit code should be 2"; fi

echo "== ferroc tests: $PASS passed, $FAIL failed =="
[ "$FAIL" -eq 0 ]
