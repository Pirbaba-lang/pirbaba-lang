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
    type_kind: i64,
    type_aux: i64,
    loop_top: i64,
    loop_end: i64,
    struct_count: i64,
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

// Variable table entries (48 bytes):
// [name_start, name_len, frame_offset, kind, aux, pad]
// kind: 0 scalar, 1 array (aux=len), 8 struct (aux=type index)
fn var_add(p: &mut Parser, start: i64, len: i64) -> i64 {
    let kind: i64 = p.type_kind;
    let aux: i64 = p.type_aux;
    let mut slots: i64 = 1;
    if kind == 1 {
        slots = aux;
    }
    if kind == 8 {
        slots = struct_field_count(&mut *p, aux);
    }
    let offset: i64 = (p.frame_slots + slots) * 8;
    p.frame_slots += slots;
    unsafe {
        let base: i64 = p.vars_base + p.var_count * 48;
        let e: *mut i64 = base as *mut i64;
        *e = start;
        let e2: *mut i64 = (base + 8) as *mut i64;
        *e2 = len;
        let e3: *mut i64 = (base + 16) as *mut i64;
        *e3 = offset;
        let e4: *mut i64 = (base + 24) as *mut i64;
        *e4 = kind;
        let e5: *mut i64 = (base + 32) as *mut i64;
        *e5 = aux;
    }
    p.var_count += 1;
    return offset;
}

fn var_entry(p: &mut Parser, idx: i64, field: i64) -> i64 {
    unsafe {
        let e: *mut i64 = (p.vars_base + idx * 48 + field * 8) as *mut i64;
        return *e;
    }
}

fn span_eq(p: &mut Parser, a_start: i64, b_start: i64, len: i64) -> bool {
    let mut j: i64 = 0;
    while j < len {
        unsafe {
            let a: *mut i64 = (p.lx_base + a_start + j) as *mut i64;
            let b: *mut i64 = (p.lx_base + b_start + j) as *mut i64;
            if (*a & 255) != (*b & 255) {
                return false;
            }
        }
        j += 1;
    }
    return true;
}

fn var_find(p: &mut Parser, start: i64, len: i64) -> i64 {
    let mut i: i64 = p.var_count;
    while i > 0 {
        i -= 1;
        if var_entry(&mut *p, i, 1) == len {
            let name_start: i64 = var_entry(&mut *p, i, 0);
            if span_eq(&mut *p, name_start, start, len) {
                return i;
            }
        }
    }
    return 0 - 1;
}

fn var_lookup(p: &mut Parser, start: i64, len: i64) -> i64 {
    let idx: i64 = var_find(&mut *p, start, len);
    if idx < 0 {
        return 0;
    }
    return var_entry(&mut *p, idx, 2);
}

// Struct registry at vars_base + 40000, entry stride 280 bytes:
// [name_start, name_len, field_count, (field_start, field_len) x16]
fn struct_entry(p: &mut Parser, idx: i64, field: i64) -> i64 {
    unsafe {
        let e: *mut i64 = (p.vars_base + 40000 + idx * 280 + field * 8) as *mut i64;
        return *e;
    }
}

fn struct_set(p: &mut Parser, idx: i64, field: i64, value: i64) -> i64 {
    unsafe {
        let e: *mut i64 = (p.vars_base + 40000 + idx * 280 + field * 8) as *mut i64;
        *e = value;
    }
    return 0;
}

fn struct_field_count(p: &mut Parser, idx: i64) -> i64 {
    return struct_entry(&mut *p, idx, 2);
}

fn struct_find(p: &mut Parser, start: i64, len: i64) -> i64 {
    let mut i: i64 = 0;
    while i < p.struct_count {
        if struct_entry(&mut *p, i, 1) == len {
            let name_start: i64 = struct_entry(&mut *p, i, 0);
            if span_eq(&mut *p, name_start, start, len) {
                return i;
            }
        }
        i += 1;
    }
    return 0 - 1;
}

fn field_find(p: &mut Parser, type_idx: i64, start: i64, len: i64) -> i64 {
    let count: i64 = struct_field_count(&mut *p, type_idx);
    let mut i: i64 = 0;
    while i < count {
        if struct_entry(&mut *p, type_idx, 4 + i * 2) == len {
            let name_start: i64 = struct_entry(&mut *p, type_idx, 3 + i * 2);
            if span_eq(&mut *p, name_start, start, len) {
                return i;
            }
        }
        i += 1;
    }
    return 0 - 1;
}

// Parse a type; sets p.type_kind / p.type_aux.
fn parse_type1(p: &mut Parser) -> i64 {
    p.type_kind = 0;
    p.type_aux = 0;
    if p.tok == 91 {
        p_advance(&mut *p);
        p_advance(&mut *p);
        p_expect(&mut *p, 59);
        let n: i64 = p.tok_val;
        p_advance(&mut *p);
        p_expect(&mut *p, 93);
        p.type_kind = 1;
        p.type_aux = n;
        return 0;
    }
    let start: i64 = p.tok_start;
    let len: i64 = p.tok_len;
    let idx: i64 = struct_find(&mut *p, start, len);
    p_advance(&mut *p);
    if idx >= 0 {
        p.type_kind = 8;
        p.type_aux = idx;
    }
    return 0;
}

fn type_slots(p: &mut Parser) -> i64 {
    if p.type_kind == 1 {
        return p.type_aux;
    }
    if p.type_kind == 8 {
        let aux: i64 = p.type_aux;
        return struct_field_count(&mut *p, aux);
    }
    return 1;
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
        if p.tok == 91 {
            let idx: i64 = var_find(&mut *p, start, len);
            let offset: i64 = var_entry(&mut *p, idx, 2);
            let alen: i64 = var_entry(&mut *p, idx, 4);
            p_advance(&mut *p);
            parse_expr(&mut *p);
            p_expect(&mut *p, 93);
            p_emit(&mut *p, "    cmp $");
            p_emit_int(&mut *p, alen);
            p_emit(&mut *p, ", %rax\n    jae _ferro_panic\n    mov -");
            p_emit_int(&mut *p, offset);
            p_emit(&mut *p, "(%rbp,%rax,8), %rax\n");
            return 0;
        }
        if p.tok == 46 {
            let idx: i64 = var_find(&mut *p, start, len);
            let offset: i64 = var_entry(&mut *p, idx, 2);
            let aux: i64 = var_entry(&mut *p, idx, 4);
            p_advance(&mut *p);
            if p_is_word(&mut *p, "len") {
                p_advance(&mut *p);
                p_expect(&mut *p, 40);
                p_expect(&mut *p, 41);
                p_emit(&mut *p, "    mov $");
                p_emit_int(&mut *p, aux);
                p_emit(&mut *p, ", %rax\n");
                return 0;
            }
            let fs: i64 = p.tok_start;
            let fl: i64 = p.tok_len;
            p_advance(&mut *p);
            let fi: i64 = field_find(&mut *p, aux, fs, fl);
            p_emit(&mut *p, "    mov -");
            p_emit_int(&mut *p, offset - fi * 8);
            p_emit(&mut *p, "(%rbp), %rax\n");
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
        p.type_kind = 0;
        p.type_aux = 0;
        if p.tok == 58 {
            p_advance(&mut *p);
            parse_type1(&mut *p);
        }
        let kind: i64 = p.type_kind;
        let aux: i64 = p.type_aux;
        let slots: i64 = type_slots(&mut *p);
        let offset: i64 = (p.frame_slots + slots) * 8;
        p_expect(&mut *p, 61);
        if kind == 1 {
            // Array literal: [e, e, ...] or [e; N]
            p_expect(&mut *p, 91);
            parse_expr(&mut *p);
            if p.tok == 59 {
                p_advance(&mut *p);
                p_advance(&mut *p);
                p_expect(&mut *p, 93);
                let mut i: i64 = 0;
                while i < aux {
                    p_emit(&mut *p, "    mov %rax, -");
                    p_emit_int(&mut *p, offset - i * 8);
                    p_emit(&mut *p, "(%rbp)\n");
                    i += 1;
                }
            } else {
                let mut i: i64 = 0;
                loop {
                    p_emit(&mut *p, "    mov %rax, -");
                    p_emit_int(&mut *p, offset - i * 8);
                    p_emit(&mut *p, "(%rbp)\n");
                    i += 1;
                    if p.tok != 44 {
                        break;
                    }
                    p_advance(&mut *p);
                    if p.tok == 93 {
                        break;
                    }
                    parse_expr(&mut *p);
                }
                p_expect(&mut *p, 93);
            }
        } else if kind == 8 {
            // Struct literal: Name { field: expr, ... }
            p_advance(&mut *p);
            p_expect(&mut *p, 123);
            while p.tok != 125 {
                let fs: i64 = p.tok_start;
                let fl: i64 = p.tok_len;
                p_advance(&mut *p);
                p_expect(&mut *p, 58);
                parse_expr(&mut *p);
                let fi: i64 = field_find(&mut *p, aux, fs, fl);
                p_emit(&mut *p, "    mov %rax, -");
                p_emit_int(&mut *p, offset - fi * 8);
                p_emit(&mut *p, "(%rbp)\n");
                if p.tok == 44 {
                    p_advance(&mut *p);
                }
            }
            p_expect(&mut *p, 125);
        } else {
            parse_expr(&mut *p);
            p_emit(&mut *p, "    mov %rax, -");
            p_emit_int(&mut *p, offset);
            p_emit(&mut *p, "(%rbp)\n");
        }
        p.type_kind = kind;
        p.type_aux = aux;
        var_add(&mut *p, start, len);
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
        let saved_top: i64 = p.loop_top;
        let saved_end: i64 = p.loop_end;
        p.loop_top = top;
        p.loop_end = end;
        parse_block(&mut *p);
        p.loop_top = saved_top;
        p.loop_end = saved_end;
        p_emit_jump(&mut *p, "jmp", top);
        p_emit_label(&mut *p, end);
        return 0;
    }
    if p_is_word(&mut *p, "loop") {
        p_advance(&mut *p);
        let top: i64 = p_new_label(&mut *p);
        let end: i64 = p_new_label(&mut *p);
        p_emit_label(&mut *p, top);
        let saved_top: i64 = p.loop_top;
        let saved_end: i64 = p.loop_end;
        p.loop_top = top;
        p.loop_end = end;
        parse_block(&mut *p);
        p.loop_top = saved_top;
        p.loop_end = saved_end;
        p_emit_jump(&mut *p, "jmp", top);
        p_emit_label(&mut *p, end);
        return 0;
    }
    if p_is_word(&mut *p, "for") {
        p_advance(&mut *p);
        let start: i64 = p.tok_start;
        let len: i64 = p.tok_len;
        p_advance(&mut *p);
        p_expect_word(&mut *p, "in");
        parse_expr(&mut *p);
        p.type_kind = 0;
        p.type_aux = 0;
        let offset: i64 = var_add(&mut *p, start, len);
        p_emit(&mut *p, "    mov %rax, -");
        p_emit_int(&mut *p, offset);
        p_emit(&mut *p, "(%rbp)\n");
        p_expect(&mut *p, 271);
        parse_expr(&mut *p);
        p.type_kind = 0;
        let end_off: i64 = var_add(&mut *p, start, 0);
        p_emit(&mut *p, "    mov %rax, -");
        p_emit_int(&mut *p, end_off);
        p_emit(&mut *p, "(%rbp)\n");
        let top: i64 = p_new_label(&mut *p);
        let cont: i64 = p_new_label(&mut *p);
        let end: i64 = p_new_label(&mut *p);
        p_emit_label(&mut *p, top);
        p_emit(&mut *p, "    mov -");
        p_emit_int(&mut *p, offset);
        p_emit(&mut *p, "(%rbp), %rax\n    cmp -");
        p_emit_int(&mut *p, end_off);
        p_emit(&mut *p, "(%rbp), %rax\n");
        p_emit_jump(&mut *p, "jge", end);
        let saved_top: i64 = p.loop_top;
        let saved_end: i64 = p.loop_end;
        let saved_vars: i64 = p.var_count;
        p.loop_top = cont;
        p.loop_end = end;
        parse_block(&mut *p);
        p.loop_top = saved_top;
        p.loop_end = saved_end;
        p.var_count = saved_vars - 2;
        p_emit_label(&mut *p, cont);
        p_emit(&mut *p, "    addq $1, -");
        p_emit_int(&mut *p, offset);
        p_emit(&mut *p, "(%rbp)\n");
        p_emit_jump(&mut *p, "jmp", top);
        p_emit_label(&mut *p, end);
        return 0;
    }
    if p_is_word(&mut *p, "break") {
        p_advance(&mut *p);
        let end: i64 = p.loop_end;
        p_emit_jump(&mut *p, "jmp", end);
        p_expect(&mut *p, 59);
        return 0;
    }
    if p_is_word(&mut *p, "continue") {
        p_advance(&mut *p);
        let top: i64 = p.loop_top;
        p_emit_jump(&mut *p, "jmp", top);
        p_expect(&mut *p, 59);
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
        if p.tok == 91 {
            let idx: i64 = var_find(&mut *p, start, len);
            let offset: i64 = var_entry(&mut *p, idx, 2);
            let alen: i64 = var_entry(&mut *p, idx, 4);
            p_advance(&mut *p);
            parse_expr(&mut *p);
            p_expect(&mut *p, 93);
            p_emit(&mut *p, "    cmp $");
            p_emit_int(&mut *p, alen);
            p_emit(&mut *p, ", %rax\n    jae _ferro_panic\n    push %rax\n");
            p.depth += 1;
            if p.tok == 266 || p.tok == 267 {
                let op: i64 = p.tok;
                p_advance(&mut *p);
                parse_expr(&mut *p);
                p_emit(&mut *p, "    pop %rcx\n");
                p.depth -= 1;
                if op == 266 {
                    p_emit(&mut *p, "    add %rax, -");
                } else {
                    p_emit(&mut *p, "    sub %rax, -");
                }
                p_emit_int(&mut *p, offset);
                p_emit(&mut *p, "(%rbp,%rcx,8)\n");
            } else {
                p_expect(&mut *p, 61);
                parse_expr(&mut *p);
                p_emit(&mut *p, "    pop %rcx\n    mov %rax, -");
                p.depth -= 1;
                p_emit_int(&mut *p, offset);
                p_emit(&mut *p, "(%rbp,%rcx,8)\n");
            }
            p_expect(&mut *p, 59);
            return 0;
        }
        if p.tok == 46 {
            let idx: i64 = var_find(&mut *p, start, len);
            let offset: i64 = var_entry(&mut *p, idx, 2);
            let aux: i64 = var_entry(&mut *p, idx, 4);
            p_advance(&mut *p);
            let fs: i64 = p.tok_start;
            let fl: i64 = p.tok_len;
            p_advance(&mut *p);
            let fi: i64 = field_find(&mut *p, aux, fs, fl);
            let disp: i64 = offset - fi * 8;
            if p.tok == 266 || p.tok == 267 {
                let op: i64 = p.tok;
                p_advance(&mut *p);
                parse_expr(&mut *p);
                if op == 266 {
                    p_emit(&mut *p, "    add %rax, -");
                } else {
                    p_emit(&mut *p, "    sub %rax, -");
                }
                p_emit_int(&mut *p, disp);
                p_emit(&mut *p, "(%rbp)\n");
            } else {
                p_expect(&mut *p, 61);
                parse_expr(&mut *p);
                p_emit(&mut *p, "    mov %rax, -");
                p_emit_int(&mut *p, disp);
                p_emit(&mut *p, "(%rbp)\n");
            }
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
            parse_type1(&mut *p);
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
        parse_type1(&mut *p);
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

fn parse_struct_decl1(p: &mut Parser) -> i64 {
    p_expect_word(&mut *p, "struct");
    let idx: i64 = p.struct_count;
    let start: i64 = p.tok_start;
    let len: i64 = p.tok_len;
    struct_set(&mut *p, idx, 0, start);
    struct_set(&mut *p, idx, 1, len);
    p_advance(&mut *p);
    p_expect(&mut *p, 123);
    let mut count: i64 = 0;
    while p.tok != 125 {
        let fs: i64 = p.tok_start;
        let fl: i64 = p.tok_len;
        struct_set(&mut *p, idx, 3 + count * 2, fs);
        struct_set(&mut *p, idx, 4 + count * 2, fl);
        count += 1;
        p_advance(&mut *p);
        p_expect(&mut *p, 58);
        parse_type1(&mut *p);
        if p.tok == 44 {
            p_advance(&mut *p);
        }
    }
    struct_set(&mut *p, idx, 2, count);
    p.struct_count += 1;
    p_expect(&mut *p, 125);
    return 0;
}

fn parse_program1(p: &mut Parser) -> i64 {
    p_advance(&mut *p);
    p_emit(&mut *p, ".text\n");
    while p.tok != 0 {
        if p_is_word(&mut *p, "struct") {
            parse_struct_decl1(&mut *p);
        } else {
            parse_fn1(&mut *p);
        }
    }
    p_emit(&mut *p, ".section .note.GNU-stack,\"\",@progbits\n");
    return p.failed;
}
