// stage1/parser.f -- recursive-descent parser + code generator,
// written in Ferrum.  Current subset: multiple functions with
// i64 parameters and calls, let/assignment, if/else, while,
// return, comparisons, && ||, arithmetic.  Grows slice by slice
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
    vars_base: i64,
    var_count: i64,
    frame_slots: i64,
    label_counter: i64,
    depth: i64,
}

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

// Emit source bytes [start, start+len) verbatim (identifiers).
fn p_emit_span(p: &mut Parser, start: i64, len: i64) -> i64 {
    let mut o: Out = Out { base: p.out_base, len: p.out_len, cap: p.out_cap };
    let mut i: i64 = 0;
    while i < len {
        unsafe {
            let ptr: *mut i64 = (p.lx_base + start + i) as *mut i64;
            out_byte(&mut o, *ptr & 255);
        }
        i += 1;
    }
    p.out_len = o.len;
    return 0;
}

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

fn p_is_word(p: &mut Parser, word: &str) -> bool {
    if p.tok != 257 {
        return false;
    }
    return p_tok_is(p.lx_base, p.tok_start, p.tok_len, word);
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
    if !p_is_word(&mut *p, word) {
        p.failed = 1;
        return false;
    }
    p_advance(&mut *p);
    return true;
}

fn p_new_label(p: &mut Parser) -> i64 {
    let n: i64 = p.label_counter;
    p.label_counter += 1;
    return n;
}

fn p_emit_label(p: &mut Parser, n: i64) -> i64 {
    p_emit(&mut *p, ".Lferrum_");
    p_emit_int(&mut *p, n);
    p_emit(&mut *p, ":\n");
    return 0;
}

fn p_emit_jump(p: &mut Parser, insn: &str, n: i64) -> i64 {
    p_emit(&mut *p, "    ");
    p_emit(&mut *p, insn);
    p_emit(&mut *p, " .Lferrum_");
    p_emit_int(&mut *p, n);
    p_emit(&mut *p, "\n");
    return 0;
}

// Variable table entries: [name_start, name_len, frame_offset].
fn var_add(p: &mut Parser, start: i64, len: i64) -> i64 {
    p.frame_slots += 1;
    let offset: i64 = p.frame_slots * 8;
    unsafe {
        let e: *mut i64 = (p.vars_base + p.var_count * 24) as *mut i64;
        *e = start;
        let e2: *mut i64 = (p.vars_base + p.var_count * 24 + 8) as *mut i64;
        *e2 = len;
        let e3: *mut i64 = (p.vars_base + p.var_count * 24 + 16) as *mut i64;
        *e3 = offset;
    }
    p.var_count += 1;
    return offset;
}

fn var_lookup(p: &mut Parser, start: i64, len: i64) -> i64 {
    let mut i: i64 = p.var_count;
    while i > 0 {
        i -= 1;
        unsafe {
            let e: *mut i64 = (p.vars_base + i * 24) as *mut i64;
            let e2: *mut i64 = (p.vars_base + i * 24 + 8) as *mut i64;
            if *e2 == len {
                let mut same: bool = true;
                let mut j: i64 = 0;
                while j < len {
                    let a: *mut i64 = (p.lx_base + *e + j) as *mut i64;
                    let b: *mut i64 = (p.lx_base + start + j) as *mut i64;
                    if (*a & 255) != (*b & 255) {
                        same = false;
                    }
                    j += 1;
                }
                if same {
                    let e3: *mut i64 = (p.vars_base + i * 24 + 16) as *mut i64;
                    return *e3;
                }
            }
        }
    }
    return 0;
}

// expr := or ; or := and ('||' and)* ; and := cmp ('&&' cmp)* ;
// cmp := add (cmpop add)? ; add/mul/unary/atom as before.
// Emitted code leaves the value in %rax.
fn parse_expr(p: &mut Parser) -> i64 {
    parse_or(&mut *p);
    return 0;
}

fn parse_or(p: &mut Parser) -> i64 {
    parse_and(&mut *p);
    loop {
        if p.tok != 265 {
            break;
        }
        p_advance(&mut *p);
        p_emit(&mut *p, "    push %rax\n");
        p.depth += 1;
        parse_and(&mut *p);
        p_emit(&mut *p, "    mov %rax, %rcx\n    pop %rax\n");
        p.depth -= 1;
        p_emit(&mut *p, "    or %rcx, %rax\n    cmp $0, %rax\n    setne %al\n    movzbq %al, %rax\n");
    }
    return 0;
}

fn parse_and(p: &mut Parser) -> i64 {
    parse_cmp(&mut *p);
    loop {
        if p.tok != 264 {
            break;
        }
        p_advance(&mut *p);
        p_emit(&mut *p, "    push %rax\n");
        p.depth += 1;
        parse_cmp(&mut *p);
        p_emit(&mut *p, "    mov %rax, %rcx\n    pop %rax\n");
        p.depth -= 1;
        p_emit(&mut *p, "    cmp $0, %rax\n    setne %al\n    movzbq %al, %rax\n    cmp $0, %rcx\n    setne %cl\n    movzbq %cl, %rcx\n    and %rcx, %rax\n");
    }
    return 0;
}

fn parse_cmp(p: &mut Parser) -> i64 {
    parse_add(&mut *p);
    if p.tok == 260 || p.tok == 261 || p.tok == 60 || p.tok == 62
        || p.tok == 262 || p.tok == 263 {
        let op: i64 = p.tok;
        p_advance(&mut *p);
        p_emit(&mut *p, "    push %rax\n");
        p.depth += 1;
        parse_add(&mut *p);
        p_emit(&mut *p, "    mov %rax, %rcx\n    pop %rax\n");
        p.depth -= 1;
        p_emit(&mut *p, "    cmp %rcx, %rax\n");
        if op == 260 {
            p_emit(&mut *p, "    sete %al\n");
        } else if op == 261 {
            p_emit(&mut *p, "    setne %al\n");
        } else if op == 60 {
            p_emit(&mut *p, "    setl %al\n");
        } else if op == 62 {
            p_emit(&mut *p, "    setg %al\n");
        } else if op == 262 {
            p_emit(&mut *p, "    setle %al\n");
        } else {
            p_emit(&mut *p, "    setge %al\n");
        }
        p_emit(&mut *p, "    movzbq %al, %rax\n");
    }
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
        p.depth += 1;
        parse_mul(&mut *p);
        p_emit(&mut *p, "    mov %rax, %rcx\n    pop %rax\n");
        p.depth -= 1;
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
        p.depth += 1;
        parse_unary(&mut *p);
        p_emit(&mut *p, "    mov %rax, %rcx\n    pop %rax\n");
        p.depth -= 1;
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
    if p.tok == 33 {
        p_advance(&mut *p);
        parse_unary(&mut *p);
        p_emit(&mut *p, "    cmp $0, %rax\n    sete %al\n    movzbq %al, %rax\n");
        return 0;
    }
    parse_atom(&mut *p);
    return 0;
}

fn parse_atom(p: &mut Parser) -> i64 {
    if p.tok == 256 {
        let v: i64 = p.tok_val;
        p_emit(&mut *p, "    mov $");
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
    if p.tok == 257 {
        if p_is_word(&mut *p, "true") {
            p_emit(&mut *p, "    mov $1, %rax\n");
            p_advance(&mut *p);
            return 0;
        }
        if p_is_word(&mut *p, "false") {
            p_emit(&mut *p, "    xor %eax, %eax\n");
            p_advance(&mut *p);
            return 0;
        }
        let start: i64 = p.tok_start;
        let len: i64 = p.tok_len;
        p_advance(&mut *p);
        if p.tok == 40 {
            parse_call(&mut *p, start, len);
            return 0;
        }
        let offset: i64 = var_lookup(&mut *p, start, len);
        if offset == 0 {
            p.failed = 1;
            return 0;
        }
        p_emit(&mut *p, "    mov -");
        p_emit_int(&mut *p, offset);
        p_emit(&mut *p, "(%rbp), %rax\n");
        return 0;
    }
    p.failed = 1;
    return 0;
}

// Current token is '(' after the callee name.
fn parse_call(p: &mut Parser, start: i64, len: i64) -> i64 {
    p_advance(&mut *p);
    let mut argc: i64 = 0;
    if p.tok != 41 {
        loop {
            parse_expr(&mut *p);
            p_emit(&mut *p, "    push %rax\n");
            p.depth += 1;
            argc += 1;
            if p.tok != 44 {
                break;
            }
            p_advance(&mut *p);
        }
    }
    p_expect(&mut *p, 41);
    // Pop into argument registers in reverse.
    let mut i: i64 = argc;
    while i > 0 {
        i -= 1;
        if i == 0 {
            p_emit(&mut *p, "    pop %rdi\n");
        } else if i == 1 {
            p_emit(&mut *p, "    pop %rsi\n");
        } else if i == 2 {
            p_emit(&mut *p, "    pop %rdx\n");
        } else if i == 3 {
            p_emit(&mut *p, "    pop %rcx\n");
        } else if i == 4 {
            p_emit(&mut *p, "    pop %r8\n");
        } else {
            p_emit(&mut *p, "    pop %r9\n");
        }
        p.depth -= 1;
    }
    if p.depth % 2 != 0 {
        p_emit(&mut *p, "    sub $8, %rsp\n");
    }
    p_emit(&mut *p, "    call ferrum_");
    p_emit_span(&mut *p, start, len);
    p_emit(&mut *p, "\n");
    if p.depth % 2 != 0 {
        p_emit(&mut *p, "    add $8, %rsp\n");
    }
    return 0;
}

fn parse_block(p: &mut Parser) -> i64 {
    p_expect(&mut *p, 123);
    let saved: i64 = p.var_count;
    while p.tok != 125 && p.tok != 0 {
        parse_stmt(&mut *p);
    }
    p_expect(&mut *p, 125);
    p.var_count = saved;
    return 0;
}

fn parse_stmt(p: &mut Parser) -> i64 {
    if p_is_word(&mut *p, "let") {
        p_advance(&mut *p);
        if p_is_word(&mut *p, "mut") {
            p_advance(&mut *p);
        }
        let start: i64 = p.tok_start;
        let len: i64 = p.tok_len;
        p_advance(&mut *p);
        if p.tok == 58 {
            p_advance(&mut *p);
            p_advance(&mut *p);
        }
        p_expect(&mut *p, 61);
        parse_expr(&mut *p);
        let offset: i64 = var_add(&mut *p, start, len);
        p_emit(&mut *p, "    mov %rax, -");
        p_emit_int(&mut *p, offset);
        p_emit(&mut *p, "(%rbp)\n");
        p_expect(&mut *p, 59);
        return 0;
    }
    if p_is_word(&mut *p, "return") {
        p_advance(&mut *p);
        parse_expr(&mut *p);
        p_emit(&mut *p, "    leave\n    ret\n");
        p_expect(&mut *p, 59);
        return 0;
    }
    if p_is_word(&mut *p, "if") {
        p_advance(&mut *p);
        parse_expr(&mut *p);
        let else_label: i64 = p_new_label(&mut *p);
        let end_label: i64 = p_new_label(&mut *p);
        p_emit(&mut *p, "    test %rax, %rax\n");
        p_emit_jump(&mut *p, "je", else_label);
        parse_block(&mut *p);
        p_emit_jump(&mut *p, "jmp", end_label);
        p_emit_label(&mut *p, else_label);
        if p_is_word(&mut *p, "else") {
            p_advance(&mut *p);
            if p_is_word(&mut *p, "if") {
                parse_stmt(&mut *p);
            } else {
                parse_block(&mut *p);
            }
        }
        p_emit_label(&mut *p, end_label);
        return 0;
    }
    if p_is_word(&mut *p, "while") {
        p_advance(&mut *p);
        let top: i64 = p_new_label(&mut *p);
        let end: i64 = p_new_label(&mut *p);
        p_emit_label(&mut *p, top);
        parse_expr(&mut *p);
        p_emit(&mut *p, "    test %rax, %rax\n");
        p_emit_jump(&mut *p, "je", end);
        parse_block(&mut *p);
        p_emit_jump(&mut *p, "jmp", top);
        p_emit_label(&mut *p, end);
        return 0;
    }
    if p.tok == 123 {
        parse_block(&mut *p);
        return 0;
    }
    if p.tok == 59 {
        p_advance(&mut *p);
        return 0;
    }
    if p.tok == 257 {
        let start: i64 = p.tok_start;
        let len: i64 = p.tok_len;
        p_advance(&mut *p);
        if p.tok == 61 {
            p_advance(&mut *p);
            parse_expr(&mut *p);
            let offset: i64 = var_lookup(&mut *p, start, len);
            if offset == 0 {
                p.failed = 1;
            }
            p_emit(&mut *p, "    mov %rax, -");
            p_emit_int(&mut *p, offset);
            p_emit(&mut *p, "(%rbp)\n");
            p_expect(&mut *p, 59);
            return 0;
        }
        if p.tok == 266 || p.tok == 267 {
            let op: i64 = p.tok;
            p_advance(&mut *p);
            parse_expr(&mut *p);
            let offset: i64 = var_lookup(&mut *p, start, len);
            if op == 266 {
                p_emit(&mut *p, "    add %rax, -");
            } else {
                p_emit(&mut *p, "    sub %rax, -");
            }
            p_emit_int(&mut *p, offset);
            p_emit(&mut *p, "(%rbp)\n");
            p_expect(&mut *p, 59);
            return 0;
        }
        if p.tok == 40 {
            parse_call(&mut *p, start, len);
            p_expect(&mut *p, 59);
            return 0;
        }
        p.failed = 1;
        return 0;
    }
    p.failed = 1;
    p_advance(&mut *p);
    return 0;
}

fn parse_fn1(p: &mut Parser) -> i64 {
    p_expect_word(&mut *p, "fn");
    let start: i64 = p.tok_start;
    let len: i64 = p.tok_len;
    let is_main: bool = p_tok_is(p.lx_base, start, len, "main");
    p_advance(&mut *p);
    p_expect(&mut *p, 40);
    p.var_count = 0;
    p.frame_slots = 0;
    p.depth = 0;
    let mut params: i64 = 0;
    if p.tok != 41 {
        loop {
            if p_is_word(&mut *p, "mut") {
                p_advance(&mut *p);
            }
            let ps: i64 = p.tok_start;
            let pl: i64 = p.tok_len;
            p_advance(&mut *p);
            p_expect(&mut *p, 58);
            p_advance(&mut *p);
            var_add(&mut *p, ps, pl);
            params += 1;
            if p.tok != 44 {
                break;
            }
            p_advance(&mut *p);
        }
    }
    p_expect(&mut *p, 41);
    if p.tok == 259 {
        p_advance(&mut *p);
        p_advance(&mut *p);
    }
    if is_main {
        p_emit(&mut *p, ".global main\nmain:\n");
    } else {
        p_emit(&mut *p, "ferrum_");
        p_emit_span(&mut *p, start, len);
        p_emit(&mut *p, ":\n");
    }
    p_emit(&mut *p, "    push %rbp\n    mov %rsp, %rbp\n    sub $256, %rsp\n");
    let mut i: i64 = 0;
    while i < params {
        if i == 0 {
            p_emit(&mut *p, "    mov %rdi, -8(%rbp)\n");
        } else if i == 1 {
            p_emit(&mut *p, "    mov %rsi, -16(%rbp)\n");
        } else if i == 2 {
            p_emit(&mut *p, "    mov %rdx, -24(%rbp)\n");
        } else if i == 3 {
            p_emit(&mut *p, "    mov %rcx, -32(%rbp)\n");
        } else if i == 4 {
            p_emit(&mut *p, "    mov %r8, -40(%rbp)\n");
        } else {
            p_emit(&mut *p, "    mov %r9, -48(%rbp)\n");
        }
        i += 1;
    }
    parse_block(&mut *p);
    p_emit(&mut *p, "    xor %eax, %eax\n    leave\n    ret\n");
    return 0;
}

fn parse_program1(p: &mut Parser) -> i64 {
    p_advance(&mut *p);
    p_emit(&mut *p, ".text\n");
    while p.tok != 0 {
        parse_fn1(&mut *p);
    }
    p_emit(&mut *p, ".section .note.GNU-stack,\"\",@progbits\n");
    return p.failed;
}
