// stage1/parser.f -- recursive-descent parser + code generator,
// written in Ferrum.  Current subset: one `fn main() -> i64`
// returning an arithmetic expression over integer literals
// (+ - * / %, parentheses, unary minus).  Grows slice by slice
// toward compiling the full language (self-hosting).

struct Parser {
    lx_base: i64,
    lx_len: i64,
    lx_pos: i64,
    tok: i64,
    tok_val: i64,
    tok_start: i64,
    tok_len: i64,
    out_base: i64,
    out_len: i64,
    out_cap: i64,
    failed: i64,
}

// The Parser embeds the lexer and output state by value (Ferrum
// structs hold i64 fields); helpers rebuild views each call.
fn p_advance(p: &mut Parser) -> i64 {
    let mut lx: Lexer = Lexer {
        base: p.lx_base,
        len: p.lx_len,
        pos: p.lx_pos,
        tok_val: 0,
        tok_start: 0,
        tok_len: 0,
    };
    let kind: i64 = lx_next(&mut lx);
    p.lx_pos = lx.pos;
    p.tok = kind;
    p.tok_val = lx.tok_val;
    p.tok_start = lx.tok_start;
    p.tok_len = lx.tok_len;
    return kind;
}

fn p_emit(p: &mut Parser, s: &str) -> i64 {
    let mut o: Out = Out { base: p.out_base, len: p.out_len, cap: p.out_cap };
    out_str(&mut o, s);
    p.out_len = o.len;
    return 0;
}

fn p_emit_int(p: &mut Parser, n: i64) -> i64 {
    let mut o: Out = Out { base: p.out_base, len: p.out_len, cap: p.out_cap };
    out_int(&mut o, n);
    p.out_len = o.len;
    return 0;
}

// Is the current token's source text exactly `word`?
fn p_tok_is(base: i64, start: i64, tok_len: i64, word: &str) -> bool {
    if tok_len != word.len() {
        return false;
    }
    let mut i: i64 = 0;
    while i < word.len() {
        unsafe {
            let ptr: *mut i64 = (base + start + i) as *mut i64;
            if (*ptr & 255) != word[i] {
                return false;
            }
        }
        i += 1;
    }
    return true;
}

fn p_expect(p: &mut Parser, kind: i64) -> bool {
    if p.tok != kind {
        p.failed = 1;
        return false;
    }
    p_advance(&mut *p);
    return true;
}

fn p_expect_word(p: &mut Parser, word: &str) -> bool {
    if p.tok != 257 || !p_tok_is(p.lx_base, p.tok_start, p.tok_len, word) {
        p.failed = 1;
        return false;
    }
    p_advance(&mut *p);
    return true;
}

// expr := add ; add := mul (('+'|'-') mul)* ;
// mul := unary (('*'|'/'|'%') unary)* ;
// unary := '-' unary | atom ; atom := INT | '(' expr ')'
// Emitted code leaves the value in %rax (same convention as stage 0).
fn parse_expr(p: &mut Parser) -> i64 {
    parse_add(&mut *p);
    return 0;
}

fn parse_add(p: &mut Parser) -> i64 {
    parse_mul(&mut *p);
    loop {
        if p.tok != 43 && p.tok != 45 {
            break;
        }
        let op: i64 = p.tok;
        p_advance(&mut *p);
        p_emit(&mut *p, "    push %rax\n");
        parse_mul(&mut *p);
        p_emit(&mut *p, "    mov %rax, %rcx\n    pop %rax\n");
        if op == 43 {
            p_emit(&mut *p, "    add %rcx, %rax\n");
        } else {
            p_emit(&mut *p, "    sub %rcx, %rax\n");
        }
    }
    return 0;
}

fn parse_mul(p: &mut Parser) -> i64 {
    parse_unary(&mut *p);
    loop {
        if p.tok != 42 && p.tok != 47 && p.tok != 37 {
            break;
        }
        let op: i64 = p.tok;
        p_advance(&mut *p);
        p_emit(&mut *p, "    push %rax\n");
        parse_unary(&mut *p);
        p_emit(&mut *p, "    mov %rax, %rcx\n    pop %rax\n");
        if op == 42 {
            p_emit(&mut *p, "    imul %rcx, %rax\n");
        } else if op == 47 {
            p_emit(&mut *p, "    cqo\n    idiv %rcx\n");
        } else {
            p_emit(&mut *p, "    cqo\n    idiv %rcx\n    mov %rdx, %rax\n");
        }
    }
    return 0;
}

fn parse_unary(p: &mut Parser) -> i64 {
    if p.tok == 45 {
        p_advance(&mut *p);
        parse_unary(&mut *p);
        p_emit(&mut *p, "    neg %rax\n");
        return 0;
    }
    parse_atom(&mut *p);
    return 0;
}

fn parse_atom(p: &mut Parser) -> i64 {
    if p.tok == 256 {
        p_emit(&mut *p, "    mov $");
        let v: i64 = p.tok_val;
        p_emit_int(&mut *p, v);
        p_emit(&mut *p, ", %rax\n");
        p_advance(&mut *p);
        return 0;
    }
    if p.tok == 40 {
        p_advance(&mut *p);
        parse_expr(&mut *p);
        p_expect(&mut *p, 41);
        return 0;
    }
    p.failed = 1;
    return 0;
}

// program := 'fn' 'main' '(' ')' '->' 'i64' '{' 'return' expr ';' '}'
fn parse_program1(p: &mut Parser) -> i64 {
    p_advance(&mut *p);
    p_expect_word(&mut *p, "fn");
    p_expect_word(&mut *p, "main");
    p_expect(&mut *p, 40);
    p_expect(&mut *p, 41);
    p_expect(&mut *p, 259);
    p_expect_word(&mut *p, "i64");
    p_expect(&mut *p, 123);
    p_emit(&mut *p, ".text\n.global main\nmain:\n    push %rbp\n    mov %rsp, %rbp\n");
    p_expect_word(&mut *p, "return");
    parse_expr(&mut *p);
    p_expect(&mut *p, 59);
    p_expect(&mut *p, 125);
    p_emit(&mut *p, "    leave\n    ret\n.section .note.GNU-stack,\"\",@progbits\n");
    return p.failed;
}
