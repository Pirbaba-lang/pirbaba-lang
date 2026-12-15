#!/usr/bin/env bash
# End-to-end tests for pirbac, the Pirba compiler written in assembly.
# pirbac compiles a snippet, as/ld link it with runtime.s, we run the
# binary and check its exit code.
# Run it (from anywhere):  ./tests/run_tests.sh     or `make test`
set -u

HERE="$(cd "$(dirname "$0")" && pwd)"
ASM_DIR="$(cd "$HERE/.." && pwd)"
PIRBAC="$ASM_DIR/pirbac"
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
    cat > "$TMP/prog.prr"
    if ! "$PIRBAC" "$TMP/prog.prr" "$TMP/prog.s" 2>"$TMP/err"; then
        report_fail "pirbac rejected a valid program: $(cat "$TMP/err")"; return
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

# check_file <expected> <path-to-.prr>
check_file() {
    local expected="$1" path="$2"
    if ! "$PIRBAC" "$path" "$TMP/prog.s" 2>"$TMP/err"; then
        report_fail "pirbac rejected $path: $(cat "$TMP/err")"; return
    fi
    as "$TMP/prog.s" -o "$TMP/prog.o" && ld "$TMP/runtime.o" "$TMP/prog.o" -o "$TMP/prog"
    "$TMP/prog"
    local got=$?
    if [ "$got" -eq "$expected" ]; then PASS=$((PASS + 1));
    else report_fail "$path: expected exit $expected, got $got"; fi
}

# check_fails -- the compiler must reject the source on stdin
check_fails() {
    cat > "$TMP/prog.prr"
    if "$PIRBAC" "$TMP/prog.prr" "$TMP/prog.s" 2>/dev/null; then
        report_fail "compiler accepted an invalid program"
    else PASS=$((PASS + 1)); fi
}

# check_fails_with <substring> -- compiler must reject the source on
# stdin AND its error message must contain the substring (used for
# error-text + line/column position assertions, roadmap Phase 0)
check_fails_with() {
    local needle="$1"
    cat > "$TMP/prog.prr"
    if "$PIRBAC" "$TMP/prog.prr" "$TMP/prog.s" 2>"$TMP/err"; then
        report_fail "compiler accepted an invalid program (wanted error: $needle)"
    elif grep -qF "$needle" "$TMP/err"; then PASS=$((PASS + 1));
    else report_fail "error should contain '$needle', got: $(cat "$TMP/err")"; fi
}

# check_panic -- the program must compile, then panic at runtime:
# exit 1 with the bounds-check message on stderr
check_panic() {
    cat > "$TMP/prog.prr"
    if ! "$PIRBAC" "$TMP/prog.prr" "$TMP/prog.s" 2>"$TMP/err"; then
        report_fail "pirbac rejected a valid program: $(cat "$TMP/err")"; return
    fi
    if ! as "$TMP/prog.s" -o "$TMP/prog.o" 2>"$TMP/err"; then
        report_fail "generated asm does not assemble: $(cat "$TMP/err")"; return
    fi
    if ! ld "$TMP/runtime.o" "$TMP/prog.o" -o "$TMP/prog" 2>"$TMP/err"; then
        report_fail "link failed: $(cat "$TMP/err")"; return
    fi
    "$TMP/prog" 2>"$TMP/err"
    local got=$?
    if [ "$got" -eq 1 ] && grep -q "panic: array index out of bounds" "$TMP/err"; then
        PASS=$((PASS + 1))
    else
        report_fail "expected bounds panic (exit 1 + message), got exit $got: $(cat "$TMP/err")"
    fi
}

# check_panic_with <substring> -- compile, run, expect exit 1 and
# the substring on stderr
check_panic_with() {
    local needle="$1"
    cat > "$TMP/prog.prr"
    if ! "$PIRBAC" "$TMP/prog.prr" "$TMP/prog.s" 2>"$TMP/err"; then
        report_fail "pirbac rejected a valid program: $(cat "$TMP/err")"; return
    fi
    as "$TMP/prog.s" -o "$TMP/prog.o" && ld "$TMP/runtime.o" "$TMP/prog.o" -o "$TMP/prog"
    "$TMP/prog" 2>"$TMP/err"
    local got=$?
    if [ "$got" -eq 1 ] && grep -qF "$needle" "$TMP/err"; then PASS=$((PASS + 1));
    else report_fail "expected panic '$needle' exit 1, got exit $got: $(cat "$TMP/err")"; fi
}

# ---- the shipped examples -------------------------------------------
check_file 42 "$ASM_DIR/../examples/forty_two.prr"
check_file 42 "$ASM_DIR/../examples/helpers.prr"
check_file 42 "$ASM_DIR/../examples/control_flow.prr"
check_file 42 "$ASM_DIR/../examples/arrays.prr"
check_file 42 "$ASM_DIR/../examples/references.prr"
check_file 42 "$ASM_DIR/../examples/unsafe.prr"
check_file 42 "$ASM_DIR/../examples/structs.prr"
check_file 42 "$ASM_DIR/../examples/bitwise.prr"
check_file 42 "$ASM_DIR/../examples/bool.prr"
check_file 42 "$ASM_DIR/../examples/hello.prr"
check_file 42 "$ASM_DIR/../examples/types.prr"
check_file 42 "$ASM_DIR/../examples/modules/main.prr"
check_file 42 "$ASM_DIR/../examples/arena/main.prr"
check_file 42 "$ASM_DIR/../examples/vec/main.prr"
check_file 42 "$ASM_DIR/../examples/box/main.prr"
check_file 42 "$ASM_DIR/../examples/thread/main.prr"
check_file 42 "$ASM_DIR/../examples/channel/main.prr"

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
fn main() -> i64 { return (3 < 5) as i64; }
EOF
check 0 <<'EOF'
fn main() -> i64 { return (5 < 3) as i64; }
EOF
check 1 <<'EOF'
fn main() -> i64 { return (7 > 2 + 3) as i64; }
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
    return 38 + (3 <= 3) as i64 + (4 >= 5) as i64 + (5 == 5) as i64
              + (6 != 6) as i64 + (7 > 6) as i64 + (8 < 9) as i64;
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
    if false && 1 / 0 == 0 { return 0; }
    return 42;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    if true || 1 / 0 == 0 { return 42; }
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
    return add(21, (true && add(1, 1) == 2) as i64 + 20);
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
fn main() -> i64 { return 1 << ; }
EOF

check_fails <<'EOF'
fn bad(x: i64) -> i64 {
    x = 42;
    return x;
}
fn main() -> i64 { return bad(1); }
EOF

# ---- bounds-checked arrays -------------------------------------------
check 42 <<'EOF'
fn main() -> i64 {
    let a: [i64; 3] = [10, 20, 12];
    return a[0] + a[1] + a[2];
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let a: [i64; 6] = [7; 6];
    let mut total: i64 = 0;
    let mut i: i64 = 0;
    while i < a.len() {
        total += a[i];
        i += 1;
    }
    return total;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let mut a: [i64; 3] = [1, 2, 3];
    a[0] = 10;
    a[1] += 20;
    a[2] *= 4;
    a[2] -= 2;
    return a[0] + a[1] + a[2];
}
EOF
check 42 <<'EOF'
fn add(x: i64, y: i64) -> i64 { return x + y; }
fn main() -> i64 {
    let idx: [i64; 2] = [1, 0];
    let a: [i64; 3] = [40, 2, 0];
    return a[idx[0]] + a[add(0, 0)];
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let mut total: i64 = 0;
    {
        let a: [i64; 2] = [20, 0];
        total += a[0];
    }
    {
        let a: [i64; 2] = [22, 0];
        total += a[0];
    }
    return total;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let a: [i64; 0] = [];
    return a.len() + 42;
}
EOF
check 42 <<'EOF'
fn double(x: i64) -> i64 { return x + x; }
fn main() -> i64 {
    let a: [i64; 3] = [double(10), 20, 2,];
    return a[0] + a[1] + a[2];
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let a: [i64; 32] = [7; 32];
    return a[31] + 35;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let x: i64 = 1;
    let a: [i64; 31] = [1; 31];
    return x + a[30] + 40;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let a: [i64; 1] = [40];
    let a: [i64; 1] = [a[0] + 2];
    return a[0];
}
EOF

check 42 <<'EOF'
fn add(x: i64, y: i64) -> i64 { return x + y; }
fn main() -> i64 {
    let mut a: [i64; 2] = [0; 2];
    a[add(0, 1)] += add(40, 2);
    return a[1];
}
EOF
check 42 <<'EOF'
fn add(x: i64, y: i64) -> i64 { return x + y; }
fn main() -> i64 {
    let a: [i64; 2] = [20, 22];
    return add(a[0], a[1]);
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let a: [i64; 0] = [];
    let x: i64 = 42;
    return x + a.len();
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let a: [i64; 1] = [40];
    let a: i64 = a[0] + 2;
    return a;
}
EOF

# ---- array bounds panics (runtime, not compile time) -------------------
check_panic <<'EOF'
fn main() -> i64 {
    let a: [i64; 3] = [1, 2, 3];
    return a[3];
}
EOF
check_panic <<'EOF'
fn main() -> i64 {
    let a: [i64; 3] = [1, 2, 3];
    let i: i64 = 0 - 1;
    return a[i];
}
EOF
check_panic <<'EOF'
fn main() -> i64 {
    let mut a: [i64; 3] = [1, 2, 3];
    a[3] = 42;
    return a[0];
}
EOF
check_panic <<'EOF'
fn main() -> i64 {
    let mut a: [i64; 3] = [1, 2, 3];
    a[0 - 1] += 42;
    return a[0];
}
EOF
check_panic <<'EOF'
fn main() -> i64 {
    let a: [i64; 0] = [];
    return a[0];
}
EOF
check_panic <<'EOF'
fn main() -> i64 {
    let a: [i64; 3] = [1, 2, 3];
    let mut i: i64 = 0;
    let mut total: i64 = 0;
    while i <= a.len() {
        total += a[i];
        i += 1;
    }
    return total;
}
EOF

# ---- array type errors ---------------------------------------------------
check_fails <<'EOF'
fn main() -> i64 {
    let a: [i64; 2] = [1, 2];
    a[0] = 42;
    return a[0];
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let a: [i64; 3] = [1, 2];
    return a[0];
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let a: [i64; 2] = [1, 2, 3];
    return a[0];
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let a: [i64; 3] = [0; 2];
    return a[0];
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let x: i64 = 42;
    return x[0];
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let a: [i64; 2] = [40, 2];
    return a;
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let mut a: [i64; 2] = [40, 2];
    a = 42;
    return a[0];
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let a: [i64; 2] = [40, 2];
    let b: [i64; 2] = a;
    return b[0];
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let a: [i64; 129] = [0; 129];
    return a[0];
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let a: [i64; 128] = [0; 128];
    let b: [i64; 128] = [0; 128];
    let x: i64 = 42;
    return x;
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let x: i64 = 42;
    return x.len();
}
EOF
check_fails <<'EOF'
fn id(x: i64) -> i64 { return x; }
fn main() -> i64 {
    let a: [i64; 2] = [40, 2];
    return id(a);
}
EOF

# ---- references, slices and the borrow checker -----------------------
check 42 <<'EOF'
fn main() -> i64 {
    let x: i64 = 42;
    let r: &i64 = &x;
    return *r;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let mut x: i64 = 40;
    {
        let m: &mut i64 = &mut x;
        *m += 2;
    }
    return x;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let x: i64 = 21;
    let r: &i64 = &x;
    let r2: &i64 = r;
    return *r + *r2;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let mut x: i64 = 40;
    {
        let m: &mut i64 = &mut x;
        let m2: &mut i64 = m;
        *m2 += 2;
    }
    return x;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let mut x: i64 = 40;
    {
        let m: &mut i64 = &mut x;
        {
            let r: &i64 = &*m;
        }
        *m += 2;
    }
    return x;
}
EOF
check 42 <<'EOF'
fn sum(s: &[i64]) -> i64 {
    let mut total: i64 = 0;
    let mut i: i64 = 0;
    while i < s.len() {
        total += s[i];
        i += 1;
    }
    return total;
}
fn main() -> i64 {
    let a: [i64; 4] = [10, 20, 5, 7];
    return sum(&a);
}
EOF
check 42 <<'EOF'
fn fill(s: &mut [i64]) -> i64 {
    s[0] = 20;
    s[1] += 22;
    return s.len();
}
fn main() -> i64 {
    let mut a: [i64; 2] = [0, 0];
    let n: i64 = fill(&mut a);
    return a[0] + a[1] + n - 2;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let a: [i64; 4] = [1, 20, 22, 4];
    let part: &[i64] = &a[1..3];
    return part[0] + part[1] + part.len() - 2;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let a: [i64; 4] = [1, 20, 22, 4];
    let tail: &[i64] = &a[1..];
    let head: &[i64] = &tail[..2];
    let empty: &[i64] = &a[4..4];
    return head[0] + head[1] + empty.len();
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let mut a: [i64; 3] = [1, 40, 1];
    {
        let m: &mut i64 = &mut a[1];
        *m += 2;
    }
    return a[1];
}
EOF
check 42 <<'EOF'
fn read(r: &i64) -> i64 { return *r; }
fn main() -> i64 {
    let mut x: i64 = 40;
    let m: &mut i64 = &mut x;
    let v: i64 = read(m);
    *m += 2;
    return v + 2;
}
EOF
check 42 <<'EOF'
fn bump(r: &mut i64) -> i64 {
    *r += 1;
    return 0;
}
fn main() -> i64 {
    let mut x: i64 = 41;
    let m: &mut i64 = &mut x;
    let z: i64 = bump(m);
    return x;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let mut x: i64 = 0;
    while *&x < 42 {
        x += 1;
    }
    return x;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    return later(40) + 2;
}
fn later(x: i64) -> i64 { return x; }
EOF
check_panic <<'EOF'
fn main() -> i64 {
    let a: [i64; 2] = [1, 2];
    let s: &[i64] = &a;
    return s[2];
}
EOF
check_panic <<'EOF'
fn main() -> i64 {
    let a: [i64; 2] = [1, 2];
    let s: &[i64] = &a[1..3];
    return s.len();
}
EOF
check_panic <<'EOF'
fn main() -> i64 {
    let a: [i64; 2] = [1, 2];
    let s: &[i64] = &a[2..1];
    return s.len();
}
EOF
check_panic <<'EOF'
fn main() -> i64 {
    let mut a: [i64; 2] = [1, 2];
    let m: &mut i64 = &mut a[5];
    return *m;
}
EOF
# Borrow conflicts and type errors must be compile errors.
check_fails <<'EOF'
fn main() -> i64 {
    let mut x: i64 = 1;
    let r: &i64 = &x;
    x = 42;
    return *r;
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let mut x: i64 = 1;
    let m: &mut i64 = &mut x;
    return x + *m;
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let mut x: i64 = 1;
    let a: &mut i64 = &mut x;
    let b: &mut i64 = &mut x;
    return *a + *b;
}
EOF
check_fails <<'EOF'
fn f(a: &mut i64, b: &i64) -> i64 { return *b; }
fn main() -> i64 {
    let mut x: i64 = 1;
    return f(&mut x, &x);
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let x: i64 = 1;
    let m: &mut i64 = &mut x;
    return *m;
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let mut x: i64 = 1;
    let r: &i64 = &x;
    *r = 42;
    return x;
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let mut a: [i64; 1] = [1];
    let s: &[i64] = &a;
    s[0] = 42;
    return a[0];
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let mut x: i64 = 40;
    let m: &mut i64 = &mut x;
    let m2: &mut i64 = m;
    return *m + *m2;
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let x: i64 = 42;
    let r: &i64 = &x;
    let m: &mut i64 = &mut *r;
    return *m;
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let x: i64 = 42;
    let r: &i64 = &x;
    return r;
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let a: [i64; 1] = [42];
    let s: &[i64] = &a;
    return s;
}
EOF
check_fails <<'EOF'
fn nope() -> i64 { return 1; }
fn nope() -> i64 { return 2; }
fn main() -> i64 { return nope(); }
EOF
check_fails <<'EOF'
fn f() -> i64 { return 42; }
EOF
check_fails <<'EOF'
fn main() -> i64 { return missing(1); }
EOF
check_fails <<'EOF'
fn f(a: i64) -> i64 { return a; }
fn main() -> i64 { return f(1, 2); }
EOF
check_fails <<'EOF'
fn f(a: &i64) -> i64 { return *a; }
fn main() -> i64 { return f(42); }
EOF
check_fails <<'EOF'
fn f(a: [i64; 2]) -> i64 { return a[0]; }
fn main() -> i64 { return 42; }
EOF
check_fails <<'EOF'
fn f() -> &i64 {
    let x: i64 = 42;
    return &x;
}
fn main() -> i64 { return 0; }
EOF

# ---- unsafe, raw pointers and MMIO -----------------------------------
check 42 <<'EOF'
fn main() -> i64 {
    let mut x: i64 = 40;
    let p: *mut i64 = &raw mut x;
    unsafe {
        *p += 2;
    }
    return x;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let x: i64 = 42;
    let p: *i64 = &raw x;
    return unsafe { *p };
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let mut a: [i64; 3] = [10, 20, 12];
    let p: *mut i64 = &raw mut a;
    unsafe {
        volatile_write(p.add(1), 20);
        return volatile_read(p) + p[1] + a.get_unchecked(2);
    }
}
EOF
check 42 <<'EOF'
fn reg() -> *mut i64 {
    return unsafe { 0x1000 as *mut i64 };
}
fn main() -> i64 {
    let p: *mut i64 = reg();
    return unsafe { (p as i64) - 0x1000 + 42 };
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let mut a: [i64; 2] = [0, 0];
    let mut p: *mut i64 = &raw mut a;
    unsafe {
        p += 1;
        *p = 42;
    }
    return a[1];
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let mut x: i64 = 0;
    let p: *mut i64 = &raw mut x;
    unsafe {
        volatile_write(p, 42);
    }
    return x;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let a: [i64; 2] = [40, 2];
    let s: &[i64] = &a;
    return unsafe { s.get_unchecked(0) + s.get_unchecked(1) };
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let addr: i64 = 0x2a;
    let p: *i64 = unsafe { addr as *i64 };
    return unsafe { (p as i64) };
}
EOF
# Raw-pointer operations outside unsafe must be compile errors.
check_fails <<'EOF'
fn main() -> i64 {
    let x: i64 = 42;
    let p: *i64 = &raw x;
    return *p;
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let p: *mut i64 = 0x1000 as *mut i64;
    return 42;
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let mut x: i64 = 1;
    let p: *i64 = &raw x;
    unsafe {
        *p = 42;
    }
    return x;
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let a: [i64; 1] = [42];
    return a.get_unchecked(0);
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let mut x: i64 = 0;
    let p: *mut i64 = &raw mut x;
    volatile_write(p, 42);
    return x;
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let mut a: [i64; 2] = [1, 2];
    let p: *mut i64 = &raw mut a;
    let q: *mut i64 = p.add(1);
    return unsafe { *q };
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let x: i64 = 42;
    let p: *i64 = &raw x;
    return p;
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let x: i64 = 42;
    let p: *mut i64 = &raw mut x;
    return unsafe { *p };
}
EOF

# ---- structs, enums, match -------------------------------------------
check 42 <<'EOF'
struct Point { x: i64, y: i64 }
fn main() -> i64 {
    let p: Point = Point { y: 22, x: 20 };
    return p.x + p.y;
}
EOF
check 42 <<'EOF'
struct Point { x: i64, y: i64 }
fn main() -> i64 {
    let mut p: Point = Point { x: 1, y: 2 };
    p.x = 20;
    p.y += 20;
    return p.x + p.y;
}
EOF
check 42 <<'EOF'
struct Point { x: i64, y: i64 }
fn sum(p: &Point) -> i64 { return p.x + p.y; }
fn bump(p: &mut Point) -> i64 { p.y += 1; return p.y; }
fn main() -> i64 {
    let mut p: Point = Point { x: 20, y: 21 };
    let a: i64 = sum(&p);
    let b: i64 = bump(&mut p);
    return a + b - 21;
}
EOF
check 42 <<'EOF'
struct Point { x: i64, y: i64 }
fn main() -> i64 {
    let p: Point = Point { x: 20, y: 22 };
    let q: Point = p;
    let mut r: Point = Point { x: 0, y: 0 };
    r = q;
    return r.x + r.y;
}
EOF
check 42 <<'EOF'
enum Shape { Circle(i64), Square(i64), Empty }
fn area(s: Shape) -> i64 {
    return match s {
        Shape::Circle(r) => r * 3,
        Shape::Square(side) => side * side,
        Shape::Empty => 0,
    };
}
fn main() -> i64 {
    let s: Shape = Shape::Square(6);
    return area(s) + area(Shape::Empty) + 6;
}
EOF
check 42 <<'EOF'
enum Option { Some(i64), None }
fn unwrap_or(o: Option, d: i64) -> i64 {
    return match o {
        Option::Some(v) => v,
        Option::None => d,
    };
}
fn main() -> i64 {
    return unwrap_or(Option::Some(40), 0) + unwrap_or(Option::None, 2);
}
EOF
check 42 <<'EOF'
enum Shape { Circle(i64), Empty }
fn main() -> i64 {
    let mut s: Shape = Shape::Empty;
    s = Shape::Circle(42);
    return match s {
        Shape::Circle(r) => r,
        _ => 0,
    };
}
EOF
check_fails <<'EOF'
struct Point { x: i64, y: i64 }
fn main() -> i64 {
    let p: Point = Point { x: 1 };
    return p.x;
}
EOF
check_fails <<'EOF'
struct Point { x: i64 }
fn main() -> i64 {
    let p: Point = Point { x: 1 };
    return p.z;
}
EOF
check_fails <<'EOF'
enum Shape { Circle(i64), Empty }
fn main() -> i64 {
    let s: Shape = Shape::Empty;
    return match s {
        Shape::Circle(r) => r,
    };
}
EOF
check_fails <<'EOF'
enum Shape { Empty }
fn main() -> i64 {
    let s: Shape = Shape::Circle(1);
    return 42;
}
EOF
check_fails <<'EOF'
struct Point { x: i64 }
fn f(p: &Point) -> i64 {
    p.x = 1;
    return p.x;
}
fn main() -> i64 {
    let p: Point = Point { x: 1 };
    return f(&p);
}
EOF
check_fails <<'EOF'
struct Point { x: i64 }
fn main() -> i64 {
    let mut p: Point = Point { x: 1 };
    let r: &Point = &p;
    p.x = 2;
    return r.x;
}
EOF
check_fails <<'EOF'
struct Point { x: i64 }
fn f(p: Point) -> i64 { return p.x; }
fn main() -> i64 { return 42; }
EOF
check_fails <<'EOF'
struct Point { x: i64 }
struct Point { y: i64 }
fn main() -> i64 { return 42; }
EOF

# ---- bitwise operators, shifts, binary literals --------------------
check 42 <<'EOF'
fn main() -> i64 {
    return (6 & 3) + (6 | 3) + (6 ^ 3) + (1 << 4) + (64 >> 4) + 8;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    // precedence: << above +, & above ^ above |, all above ==
    if 1 << 2 + 1 == 8 && 1 | 2 ^ 3 & 1 == 3 { return 42; }
    return 0;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let mask: i64 = 0b1111_0000;
    return (mask >> 4) + (~0 + 1) + 27;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let x: i64 = 0 - 16;
    return (x >> 2) + 46;
}
EOF
check_panic_with "panic: shift count out of range" <<'EOF'
fn main() -> i64 { return 1 << 64; }
EOF
check_panic_with "panic: shift count out of range" <<'EOF'
fn main() -> i64 {
    let n: i64 = 0 - 1;
    return 8 >> n;
}
EOF
check_fails <<'EOF'
fn main() -> i64 { return 0b; }
EOF
check_fails <<'EOF'
fn main() -> i64 { return 0b102; }
EOF

# ---- distinct bool type ---------------------------------------------
check 42 <<'EOF'
fn negate(b: bool) -> bool { return !b; }
fn main() -> i64 {
    let mut flag: bool = false;
    flag = negate(flag);
    let n: i64 = 5 as bool as i64;
    if flag && n == 1 { return 42; }
    return 0;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let mut i: i64 = 0;
    let mut go: bool = true;
    while go {
        i += 1;
        go = i < 42;
    }
    return i;
}
EOF
check_fails_with "expected bool" <<'EOF'
fn main() -> i64 {
    if 1 { return 42; }
    return 0;
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let b: bool = 1;
    return 0;
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let n: i64 = true;
    return n;
}
EOF
check_fails_with "expected i64" <<'EOF'
fn main() -> i64 { return true + 1; }
EOF
check_fails <<'EOF'
fn main() -> i64 {
    if !1 { return 42; }
    return 0;
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    if 1 && true { return 42; }
    return 0;
}
EOF
check_fails <<'EOF'
fn main() -> i64 { return true; }
EOF
check_fails <<'EOF'
fn main() -> i64 {
    if true < false { return 42; }
    return 0;
}
EOF
check_fails <<'EOF'
fn take(b: bool) -> i64 { return b as i64; }
fn main() -> i64 { return take(1); }
EOF

# ---- integer overflow traps -----------------------------------------
check 42 <<'EOF'
fn main() -> i64 {
    let max: i64 = 9223372036854775807;
    return max - max + 42;
}
EOF
check_panic_with "panic: integer overflow" <<'EOF'
fn main() -> i64 { return 9223372036854775807 + 1; }
EOF
check_panic_with "panic: integer overflow" <<'EOF'
fn main() -> i64 {
    let min: i64 = 0 - 9223372036854775807 - 1;
    return min - 1;
}
EOF
check_panic_with "panic: integer overflow" <<'EOF'
fn main() -> i64 { return 4611686018427387904 * 2; }
EOF
check_panic_with "panic: integer overflow" <<'EOF'
fn main() -> i64 {
    let min: i64 = 0 - 9223372036854775807 - 1;
    return -min;
}
EOF
check_panic_with "panic: integer overflow" <<'EOF'
fn main() -> i64 {
    let min: i64 = 0 - 9223372036854775807 - 1;
    return min / (0 - 1);
}
EOF
check_panic_with "panic: integer overflow" <<'EOF'
fn main() -> i64 {
    let mut x: i64 = 9223372036854775807;
    x += 1;
    return x;
}
EOF

# ---- syscall intrinsic ----------------------------------------------
check 42 <<'EOF'
fn getpid() -> i64 {
    unsafe {
        return syscall(39, 0, 0, 0);
    }
}
fn main() -> i64 {
    if getpid() > 0 { return 42; }
    return 0;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    unsafe {
        syscall(60, 42, 0, 0);
    }
    return 0;
}
EOF
check_fails_with "unsafe" <<'EOF'
fn main() -> i64 { return syscall(39, 0, 0, 0); }
EOF
check_fails <<'EOF'
fn main() -> i64 {
    unsafe {
        return syscall(39, 0, 0);
    }
}
EOF

# ---- string literals and &str ---------------------------------------
check 42 <<'EOF'
fn first(s: &str) -> i64 { return s[0]; }
fn main() -> i64 {
    let msg: &str = "Pirba";
    let copy: &str = msg;
    if copy.len() == 5 && first(msg) == 80 && msg[4] == 97 {
        return 42;
    }
    return 0;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let s: &str = "a\tb\n\"q\"\\";
    if s.len() == 8 && s[1] == 9 && s[3] == 10 && s[4] == 34 {
        return 42;
    }
    return 0;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let empty: &str = "";
    return empty.len() + 42;
}
EOF
check_panic <<'EOF'
fn main() -> i64 {
    let s: &str = "hi";
    return s[2];
}
EOF
check_fails_with "unterminated string" <<'EOF'
fn main() -> i64 {
    let s: &str = "oops;
    return 0;
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let s: &str = "hi";
    s[0] = 65;
    return 0;
}
EOF

# ---- for loops over ranges ------------------------------------------
check 42 <<'EOF'
fn main() -> i64 {
    let mut total: i64 = 0;
    for i in 1..10 {
        total += i;
    }
    return total - 3;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let mut n: i64 = 0;
    for i in 0..100 {
        if i % 2 == 0 { continue; }
        n += 1;
        if n == 42 { break; }
    }
    return n;
}
EOF
check 42 <<'EOF'
fn main() -> i64 {
    let mut total: i64 = 0;
    for i in 5..5 {
        total += 1;
    }
    for j in 10..0 {
        total += 1;
    }
    return total + 42;
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    for i in 0..10 {
        i = 5;
    }
    return 0;
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    for i in 0..10 {
        let x: i64 = i;
    }
    return i;
}
EOF

# ---- exact frames and the larger frame budget -----------------------
check 42 <<'EOF'
fn deep(n: i64) -> i64 {
    let a: [i64; 64] = [0; 64];
    if n == 0 { return 42; }
    return deep(n - 1) + a[63];
}
fn main() -> i64 { return deep(100); }
EOF

# ---- u8 and usize ----------------------------------------------------
check 42 <<'EOF'
fn main() -> i64 {
    let mut b: u8 = 250;
    b += 5;
    let n: usize = (0 - 1) as usize;
    if b == 255 && n > 0 && (n as i64) == 0 - 1 {
        return 42;
    }
    return 0;
}
EOF
check_panic_with "panic: integer overflow" <<'EOF'
fn main() -> i64 {
    let b: u8 = 255;
    return (b + 1) as i64;
}
EOF
check_fails_with "out of range for u8" <<'EOF'
fn main() -> i64 {
    let b: u8 = 256;
    return b as i64;
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let b: u8 = 10;
    let x: i64 = 5;
    return b + x;
}
EOF
check_fails <<'EOF'
fn main() -> i64 {
    let n: usize = 5;
    return n;
}
EOF

# ---- stack arguments beyond six registers ---------------------------
check 42 <<'EOF'
fn sum10(a: i64, b: i64, c: i64, d: i64, e: i64, f: i64,
         g: i64, h: i64, i: i64, j: i64) -> i64 {
    return a + b + c + d + e + f + g + h + i + j;
}
fn main() -> i64 {
    return sum10(1, 2, 3, 4, 5, 6, 7, 8, 0 - 1, 7)
         + sum10(0, 0, 0, 0, 0, 0, 0, 0, 0, 0);
}
EOF
check 42 <<'EOF'
fn pick(a: i64, b: i64, c: i64, d: i64, e: i64, s: &[i64]) -> i64 {
    return a + s[0] + s.len();
}
fn main() -> i64 {
    let xs: [i64; 3] = [30, 1, 2];
    return pick(9, 0, 0, 0, 0, &xs);
}
EOF
check 42 <<'EOF'
fn seven(a: i64, b: i64, c: i64, d: i64, e: i64, f: i64, g: i64) -> i64 {
    return g;
}
fn main() -> i64 {
    return seven(0, 0, 0, 0, 0, 0, seven(0, 0, 0, 0, 0, 0, 42));
}
EOF

# ---- modules ---------------------------------------------------------
check_fails_with "cannot open module" <<'EOF'
mod does_not_exist_xyz;
fn main() -> i64 { return 42; }
EOF

# ---- constants -------------------------------------------------------
check 42 <<'EOF'
const ANSWER: i64 = 40;
const NEG: i64 = -2;
const FLAG: bool = true;
fn main() -> i64 {
    if FLAG { return ANSWER - NEG; }
    return 0;
}
EOF
check_fails_with "duplicate constant" <<'EOF'
const A: i64 = 1;
const A: i64 = 2;
fn main() -> i64 { return A; }
EOF
check_fails <<'EOF'
const A: i64 = 1;
fn main() -> i64 {
    A = 2;
    return A;
}
EOF

# ---- error positions: line/column in every compiler error ----------
check_fails_with "error: undefined variable (line 3," <<'EOF'
fn main() -> i64 {
    let x: i64 = 1;
    return y;
}
EOF
check_fails_with "error: unexpected character (line 1, column 29)" <<'EOF'
fn main() -> i64 { return 1 $ 2; }
EOF
check_fails_with "error: unterminated block comment (line 2, column 1)" <<'EOF'
fn main() -> i64 { return 42; }
/* never closed
EOF
check_fails_with "cannot assign to immutable variable" <<'EOF'
fn main() -> i64 {
    let x: i64 = 1;
    x = 2;
    return x;
}
EOF
check_fails_with "match is not exhaustive (add the missing variants or _) (line 6," <<'EOF'
enum Shape { Circle(i64), Empty }
fn main() -> i64 {
    let s: Shape = Shape::Empty;
    return match s {
        Shape::Circle(r) => r,
    };
}
EOF

# ---- generics, Result, ? ---------------------------------------------
check 42 <<'EOF'
enum Result<T, E> { Ok(T), Err(E) }
fn divide(a: i64, b: i64) -> Result<i64, i64> {
    if b == 0 { return Result::Err(7); }
    return Result::Ok(a / b);
}
fn compute() -> Result<i64, i64> {
    let r: Result<i64, i64> = divide(84, 2);
    let v: i64 = r?;
    return Result::Ok(v);
}
fn main() -> i64 {
    let r: Result<i64, i64> = compute();
    return match r {
        Result::Ok(v) => v,
        Result::Err(e) => e,
    };
}
EOF

# ---- defer (scope-exit cleanup / drop) -------------------------------
check 42 <<'EOF'
struct Counter { n: i64 }
fn cleanup(c: &mut Counter) -> i64 { c.n += 2; return 0; }
fn main() -> i64 {
    let mut c: Counter = Counter { n: 40 };
    defer cleanup(&mut c);
    if c.n == 40 { return c.n + 2; }
    return 0;
}
EOF

# ---- trait / impl / method calls -------------------------------------
check 42 <<'EOF'
struct Counter { n: i64 }
trait Bump { fn bump(self: &mut Counter, by: i64) -> i64; }
impl Bump for Counter {
    fn bump(self: &mut Counter, by: i64) -> i64 {
        self.n += by;
        return self.n;
    }
}
fn main() -> i64 {
    let mut c: Counter = Counter { n: 40 };
    return c.bump(2);
}
EOF

# ---- lifetimes --------------------------------------------------------
check 42 <<'EOF'
fn first<'a>(s: &'a [i64]) -> i64 { return s[0]; }
fn main() -> i64 {
    let a: [i64; 3] = [42, 1, 2];
    return first(&a);
}
EOF

# ---- stage 1: Pirba-written lexer tokenizes a file ------------------
"$PIRBAC" "$ASM_DIR/../stage1/lex_main.prr" "$TMP/lex.s" 2>/dev/null \
    && true && as "$TMP/lex.s" -o "$TMP/lex.o" \
    && ld "$TMP/runtime.o" "$TMP/lex.o" -o "$TMP/lex_main" \
    && [ "$("$TMP/lex_main" "$ASM_DIR/../examples/forty_two.prr")" = "27" ]
if [ "$?" -eq 0 ]; then PASS=$((PASS + 1)); else report_fail "stage1 lexer token count"; fi

# ---- stage 1 compiler: self-hosting proof -----------------------------
# pirbac1 (Pirba-written, built by stage 0) compiles its own source;
# the resulting stage-2 compiler compiles the same source again and
# must produce byte-identical assembly.
"$PIRBAC" "$ASM_DIR/../stage1/pirbac1.prr" "$TMP/f1.s" 2>/dev/null \
    && as "$TMP/f1.s" -o "$TMP/f1.o" \
    && ld "$TMP/runtime.o" "$TMP/f1.o" -o "$TMP/pirbac1" \
    && "$TMP/pirbac1" "$ASM_DIR/../stage1/pirbac1.prr" > "$TMP/stage2.s" \
    && as "$TMP/stage2.s" -o "$TMP/stage2.o" \
    && ld "$TMP/runtime.o" "$TMP/stage2.o" -o "$TMP/pirbac2" \
    && "$TMP/pirbac2" "$ASM_DIR/../stage1/pirbac1.prr" > "$TMP/stage3.s" \
    && cmp "$TMP/stage2.s" "$TMP/stage3.s"
if [ "$?" -eq 0 ]; then PASS=$((PASS + 1)); else report_fail "stage1 self-hosting proof"; fi

# ---- pirba toolchain driver ------------------------------------------
"$PIRBAC" "$ASM_DIR/../tools/pirba.prr" "$TMP/pirba.s" 2>/dev/null \
    && as "$TMP/pirba.s" -o "$TMP/pirba.o" \
    && ld "$TMP/runtime.o" "$TMP/pirba.o" -o "$TMP/pirba" \
    && "$TMP/pirba" version | grep -q "pirba 0.1.0"
if [ "$?" -eq 0 ]; then PASS=$((PASS + 1)); else report_fail "pirba version"; fi

# ---- LSP server -------------------------------------------------------
"$PIRBAC" "$ASM_DIR/../tools/lsp.prr" "$TMP/lsp.s" 2>/dev/null \
    && as "$TMP/lsp.s" -o "$TMP/lsp.o" \
    && ld "$TMP/runtime.o" "$TMP/lsp.o" -o "$TMP/pirba-lsp" \
    && printf '{"method":"initialize"}' | "$TMP/pirba-lsp" | grep -q "pirba-lsp"
if [ "$?" -eq 0 ]; then PASS=$((PASS + 1)); else report_fail "lsp initialize"; fi

# ---- CLI: no arguments is a usage error (exit 2) ---------------------
"$PIRBAC" >/dev/null 2>&1
if [ "$?" -eq 2 ]; then PASS=$((PASS + 1)); else report_fail "no-args exit code should be 2"; fi

echo "== pirbac tests: $PASS passed, $FAIL failed =="
[ "$FAIL" -eq 0 ]
