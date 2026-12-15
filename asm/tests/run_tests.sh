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
check_file 42 "$ASM_DIR/../examples/control_flow.f"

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

# ---- control flow and mutation ---------------------------------------
check 42 <<'EOF'
fn main() -> i64 {
    if 1 < 2 { return 42; } else { return 0; }
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let x: i64 = 7;
    if x < 5 { return 1; }
    else if x == 7 { return 42; }
    else { return 0; }
}
EOF
check 55 <<'EOF'
fn main() -> i64 {
    let mut total: i64 = 0;
    let mut i: i64 = 1;
    while i <= 10 {
        total += i;
        i += 1;
    }
    return total;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let mut total: i64 = 0;
    let mut i: i64 = 0;
    while i < 7 {
        let mut j: i64 = 0;
        while j < 6 {
            total += 1;
            j += 1;
        }
        i += 1;
    }
    return total;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let mut total: i64 = 0;
    let mut i: i64 = 0;
    loop {
        i += 1;
        if i % 2 == 1 { continue; }
        total += i;
        if i >= 12 { break; }
    }
    return total;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let mut x: i64 = 10;
    x += 5;
    x -= 3;
    x *= 3;
    x /= 2;
    x %= 7;
    x = x + 38;
    return x;
}
EOF
check 42 <<'EOF'
fn bump(mut x: i64) -> i64 {
    x += 1;
    return x;
}
fn main() -> i64 { return bump(41); }
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let x: i64 = 10;
    let x: i64 = x + 1;
    {
        let x: i64 = 100;
    }
    return x + 31;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let mut total: i64 = 0;
    {
        let a: i64 = 20;
        total += a;
    }
    {
        let a: i64 = 22;
        total += a;
    }
    return total;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let mut x: i64 = 10;
    {
        let mut x: i64 = 20;
        x += 22;
        if x != 42 { return 0; }
    }
    return x + 32;
}
EOF
check 42 <<'EOF'
fn add(a: i64, b: i64) -> i64 { return a + b; }
fn main() -> i64 {
    add(1, 2);
    return 42;
}
EOF
check 55 <<'EOF'
fn fib(n: i64) -> i64 {
    if n < 2 { return n; }
    return fib(n - 1) + fib(n - 2);
}
fn main() -> i64 { return fib(10); }
EOF

# ---- richer operators --------------------------------------------------
check 42 <<'EOF'
fn main() -> i64 {
    return 38 + (3 <= 3) + (4 >= 5) + (5 == 5)
              + (6 != 6) + (7 > 6) + (8 < 9);
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    if true && !false && (false || true) { return 42; }
    return 0;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    if 0 && 1 / 0 == 0 { return 0; }
    return 42;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    if 1 || 1 / 0 == 0 { return 42; }
    return 0;
}
EOF
check 42 <<'EOF'
fn main() -> i64 { return 44 + -17 % 5; }
EOF
check 42 <<'EOF'
/* outer /* nested */ still comment */
fn main() -> i64 { return 42; }
EOF

check 42 <<'EOF'
fn add(a: i64, b: i64) -> i64 { return a + b; }
fn main() -> i64 {
    let mut x: i64 = 0;
    x += add(20, 22);
    return x;
}
EOF
check 42 <<'EOF'
fn add(a: i64, b: i64) -> i64 { return a + b; }
fn main() -> i64 {
    return add(21, (1 && add(1, 1)) + 20);
}
EOF
check 42 <<'EOF'
fn inc(x: i64) -> i64 {
    let x: i64 = x + 1;
    return x;
}
fn main() -> i64 { return inc(41); }
EOF
check 42 <<'EOF'
fn main() -> i64 {
    return 9223372036854775807 - 9223372036854775807 + 42;
}
EOF

# ---- mutation and scope errors -----------------------------------------
check_fails <<'EOF'
fn main() -> i64 {
    let x: i64 = 1;
    x = 2;
    return x;
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let x: i64 = 1;
    x += 2;
    return x;
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    missing = 2;
    return 0;
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    break;
    return 0;
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    continue;
    return 0;
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    {
        let hidden: i64 = 42;
    }
    return hidden;
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let mut x: i64 = 1;
    {
        let x: i64 = 2;
        x = 3;
    }
    return x;
}
EOF
check_fails <<'EOF'
fn same(a: i64, a: i64) -> i64 { return a; }
fn main() -> i64 { return same(1, 2); }
EOF
check_fails <<'EOF'
fn main() -> i64 { return 9223372036854775808; }
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa: i64 = 42;
    return 0;
}
EOF
check_fails <<'EOF'
/* never closed
fn main() -> i64 { return 42; }
EOF
check_fails <<'EOF'
fn main() -> i64 { return 1 & 2; }
EOF

check_fails <<'EOF'
fn bad(x: i64) -> i64 {
    x = 42;
    return x;
}
fn main() -> i64 { return bad(1); }
EOF

# ---- CLI: no arguments is a usage error (exit 2) ---------------------
"$FERROC" >/dev/null 2>&1
if [ "$?" -eq 2 ]; then PASS=$((PASS + 1)); else report_fail "no-args exit code should be 2"; fi

echo "== ferroc tests: $PASS passed, $FAIL failed =="
[ "$FAIL" -eq 0 ]
