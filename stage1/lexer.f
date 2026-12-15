// stage1/lexer.f -- the Ferrum lexer, written in Ferrum.
//
// Phase 2 (self-hosting): stage 0 (asm/ferroc.s) compiles this;
// eventually the whole compiler lives here and stage 0 is only
// the auditable bootstrap seed.
//
// Token kinds match stage 0: 0=EOF 256=INT 257=IDENT 258=KEYWORD
// 259='->' 260='==' 261='!=' 262='<=' 263='>=' 264='&&' 265='||'
// 266='+=' 267='-=' 268='*=' 269='/=' 270='%=' 271='..' 272='::'
// 273='<<' 274='>>' 275=STRING; otherwise the ASCII code itself.

struct Lexer {
    base: i64,
    len: i64,
    pos: i64,
    tok_val: i64,
    tok_start: i64,
    tok_len: i64,
}

fn lx_byte(lx: &Lexer, i: i64) -> i64 {
    if i >= lx.len {
        return 0;
    }
    unsafe {
        let p: *mut i64 = (lx.base + i) as *mut i64;
        return *p & 255;
    }
}

fn lx_peek(lx: &Lexer) -> i64 {
    return lx_byte(lx, lx.pos);
}

fn lx_peek2(lx: &Lexer) -> i64 {
    return lx_byte(lx, lx.pos + 1);
}

fn is_digit(c: i64) -> bool {
    return c >= 48 && c <= 57;
}

fn is_alpha(c: i64) -> bool {
    return (c >= 65 && c <= 90) || (c >= 97 && c <= 122) || c == 95;
}

fn is_alnum(c: i64) -> bool {
    return is_alpha(c) || is_digit(c);
}

// Skip whitespace and // /* */ comments (nested block comments).
fn lx_skip(lx: &mut Lexer) -> i64 {
    loop {
        let c: i64 = lx_peek(lx);
        if c == 32 || c == 9 || c == 10 || c == 13 {
            lx.pos += 1;
            continue;
        }
        if c == 47 && lx_peek2(lx) == 47 {
            while lx_peek(lx) != 10 && lx.pos < lx.len {
                lx.pos += 1;
            }
            continue;
        }
        if c == 47 && lx_peek2(lx) == 42 {
            let mut depth: i64 = 1;
            lx.pos += 2;
            while depth > 0 && lx.pos < lx.len {
                if lx_peek(lx) == 47 && lx_peek2(lx) == 42 {
                    depth += 1;
                    lx.pos += 2;
                } else if lx_peek(lx) == 42 && lx_peek2(lx) == 47 {
                    depth -= 1;
                    lx.pos += 2;
                } else {
                    lx.pos += 1;
                }
            }
            continue;
        }
        break;
    }
    return 0;
}

// Two-character operators; returns kind or 0.
fn lx_two_char(a: i64, b: i64) -> i64 {
    if a == 45 && b == 62 { return 259; }
    if a == 61 && b == 61 { return 260; }
    if a == 33 && b == 61 { return 261; }
    if a == 60 && b == 61 { return 262; }
    if a == 62 && b == 61 { return 263; }
    if a == 38 && b == 38 { return 264; }
    if a == 124 && b == 124 { return 265; }
    if a == 43 && b == 61 { return 266; }
    if a == 45 && b == 61 { return 267; }
    if a == 42 && b == 61 { return 268; }
    if a == 47 && b == 61 { return 269; }
    if a == 37 && b == 61 { return 270; }
    if a == 46 && b == 46 { return 271; }
    if a == 58 && b == 58 { return 272; }
    if a == 60 && b == 60 { return 273; }
    if a == 62 && b == 62 { return 274; }
    if a == 61 && b == 62 { return 276; }
    return 0;
}

// Advance to the next token; returns its kind.  tok_val holds the
// integer value for INT; tok_start/tok_len span the source bytes.
fn lx_next(lx: &mut Lexer) -> i64 {
    lx_skip(&mut *lx);
    lx.tok_start = lx.pos;
    lx.tok_val = 0;
    if lx.pos >= lx.len {
        lx.tok_len = 0;
        return 0;
    }
    let c: i64 = lx_peek(lx);
    if is_digit(c) {
        let mut value: i64 = 0;
        if c == 48 && (lx_peek2(lx) == 120 || lx_peek2(lx) == 98) {
            let mut base: i64 = 2;
            if lx_peek2(lx) == 120 { base = 16; }
            lx.pos += 2;
            loop {
                let d: i64 = lx_peek(lx);
                let mut digit: i64 = 0 - 1;
                if is_digit(d) { digit = d - 48; }
                if d >= 97 && d <= 102 { digit = d - 87; }
                if d >= 65 && d <= 70 { digit = d - 55; }
                if digit < 0 || digit >= base {
                    break;
                }
                value = value * base + digit;
                lx.pos += 1;
            }
            lx.tok_val = value;
            lx.tok_len = lx.pos - lx.tok_start;
            return 256;
        }
        while is_digit(lx_peek(lx)) || lx_peek(lx) == 95 {
            if lx_peek(lx) != 95 {
                value = value * 10 + (lx_peek(lx) - 48);
            }
            lx.pos += 1;
        }
        lx.tok_val = value;
        lx.tok_len = lx.pos - lx.tok_start;
        return 256;
    }
    if is_alpha(c) {
        while is_alnum(lx_peek(lx)) {
            lx.pos += 1;
        }
        lx.tok_len = lx.pos - lx.tok_start;
        return 257;
    }
    if c == 34 {
        lx.pos += 1;
        while lx.pos < lx.len && lx_peek(lx) != 34 {
            if lx_peek(lx) == 92 {
                lx.pos += 1;
            }
            lx.pos += 1;
        }
        lx.pos += 1;
        lx.tok_len = lx.pos - lx.tok_start;
        return 275;
    }
    let two: i64 = lx_two_char(c, lx_peek2(lx));
    if two != 0 {
        lx.pos += 2;
        lx.tok_len = 2;
        lx.tok_val = two;
        return two;
    }
    lx.pos += 1;
    lx.tok_len = 1;
    lx.tok_val = c;
    return c;
}
