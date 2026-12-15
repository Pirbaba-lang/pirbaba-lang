// stage1/parser.pir -- recursive-descent parser + code generator,
// written in Pirba.  Current subset: multiple functions with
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
    str_count: i64,
    enum_count: i64,
    const_count: i64,
    defer_count: i64,
    impl_start: i64,
    impl_len: i64,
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
    p_emit(&mut *p, ".Lpirba_");
    p_emit_int(&mut *p, n);
    p_emit(&mut *p, ":\n");
    return 0;
}

fn p_emit_jump(p: &mut Parser, insn: &str, n: i64) -> i64 {
    p_emit(&mut *p, "    ");
    p_emit(&mut *p, insn);
    p_emit(&mut *p, " .Lpirba_");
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
    if kind == 4 || kind == 5 || kind == 15 || kind == 9 {
        slots = 2;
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
fn skip_generics1(p: &mut Parser) -> i64 {
    if p.tok != 60 {
        return 0;
    }
    let mut depth: i64 = 0;
    loop {
        if p.tok == 60 { depth += 1; }
        if p.tok == 62 {
            depth -= 1;
            if depth == 0 {
                p_advance(&mut *p);
                return 0;
            }
        }
        p_advance(&mut *p);
    }
}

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
    if p.tok == 38 {
        p_advance(&mut *p);
        let mut mut_flag: i64 = 0;
        if p_is_word(&mut *p, "mut") {
            mut_flag = 1;
            p_advance(&mut *p);
        }
        if p.tok == 91 {
            p_advance(&mut *p);
            p_advance(&mut *p);
            p_expect(&mut *p, 93);
            p.type_kind = 4 + mut_flag;
            return 0;
        }
        if p_is_word(&mut *p, "str") {
            p_advance(&mut *p);
            p.type_kind = 15;
            return 0;
        }
        let start: i64 = p.tok_start;
        let len: i64 = p.tok_len;
        let idx: i64 = struct_find(&mut *p, start, len);
        p_advance(&mut *p);
        if idx >= 0 {
            p.type_kind = 10 + mut_flag;
            p.type_aux = idx;
        } else {
            p.type_kind = 2 + mut_flag;
        }
        return 0;
    }
    if p.tok == 42 {
        p_advance(&mut *p);
        let mut mut_flag: i64 = 0;
        if p_is_word(&mut *p, "mut") {
            mut_flag = 1;
            p_advance(&mut *p);
        }
        p_advance(&mut *p);
        p.type_kind = 6 + mut_flag;
        return 0;
    }
    let start: i64 = p.tok_start;
    let len: i64 = p.tok_len;
    let idx: i64 = struct_find(&mut *p, start, len);
    let eidx: i64 = enum_find(&mut *p, start, len);
    p_advance(&mut *p);
    skip_generics1(&mut *p);
    if idx >= 0 {
        p.type_kind = 8;
        p.type_aux = idx;
    } else if eidx >= 0 {
        p.type_kind = 9;
        p.type_aux = eidx;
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
    if p.type_kind == 4 || p.type_kind == 5 || p.type_kind == 15
        || p.type_kind == 9 {
        return 2;
    }
    return 1;
}

// Enum registry at vars_base + 60000, same layout as structs.
fn enum_entry(p: &mut Parser, idx: i64, field: i64) -> i64 {
    unsafe {
        let e: *mut i64 = (p.vars_base + 60000 + idx * 280 + field * 8) as *mut i64;
        return *e;
    }
}

fn enum_set(p: &mut Parser, idx: i64, field: i64, value: i64) -> i64 {
    unsafe {
        let e: *mut i64 = (p.vars_base + 60000 + idx * 280 + field * 8) as *mut i64;
        *e = value;
    }
    return 0;
}

fn enum_find(p: &mut Parser, start: i64, len: i64) -> i64 {
    let mut i: i64 = 0;
    while i < p.enum_count {
        if enum_entry(&mut *p, i, 1) == len {
            let name_start: i64 = enum_entry(&mut *p, i, 0);
            if span_eq(&mut *p, name_start, start, len) {
                return i;
            }
        }
        i += 1;
    }
    return 0 - 1;
}

fn variant_find(p: &mut Parser, type_idx: i64, start: i64, len: i64) -> i64 {
    let count: i64 = enum_entry(&mut *p, type_idx, 2);
    let mut i: i64 = 0;
    while i < count {
        if enum_entry(&mut *p, type_idx, 4 + i * 2) == len {
            let name_start: i64 = enum_entry(&mut *p, type_idx, 3 + i * 2);
            if span_eq(&mut *p, name_start, start, len) {
                return i;
            }
        }
        i += 1;
    }
    return 0 - 1;
}

// Constants at vars_base + 70000, stride 24: [start, len, value]
fn const_find(p: &mut Parser, start: i64, len: i64) -> i64 {
    let mut i: i64 = 0;
    while i < p.const_count {
        unsafe {
            let e: *mut i64 = (p.vars_base + 70000 + i * 24) as *mut i64;
            let e2: *mut i64 = (p.vars_base + 70000 + i * 24 + 8) as *mut i64;
            if *e2 == len && span_eq(&mut *p, *e, start, len) {
                let e3: *mut i64 = (p.vars_base + 70000 + i * 24 + 16) as *mut i64;
                return *e3;
            }
        }
        i += 1;
    }
    return 0 - 9223372036854775807;
}

// String literal pool: spans at vars_base + 50000, stride 16.
fn str_register(p: &mut Parser, start: i64, len: i64) -> i64 {
    let idx: i64 = p.str_count;
    unsafe {
        let e: *mut i64 = (p.vars_base + 50000 + idx * 16) as *mut i64;
        *e = start;
        let e2: *mut i64 = (p.vars_base + 50000 + idx * 16 + 8) as *mut i64;
        *e2 = len;
    }
    p.str_count += 1;
    return idx;
}

fn str_decoded_len(p: &mut Parser, start: i64, len: i64) -> i64 {
    let mut n: i64 = 0;
    let mut i: i64 = 1;
    while i < len - 1 {
        unsafe {
            let ptr: *mut i64 = (p.lx_base + start + i) as *mut i64;
            if (*ptr & 255) == 92 {
                i += 1;
            }
        }
        n += 1;
        i += 1;
    }
    return n;
}

// Emit a reference/fat-pointer value: ptr in %rax, len in %rdx
// for fat pointers.  Returns slot count (1 or 2).
fn parse_ref_value(p: &mut Parser) -> i64 {
    if p.tok == 275 {
        let start: i64 = p.tok_start;
        let len: i64 = p.tok_len;
        let idx: i64 = str_register(&mut *p, start, len);
        let decoded: i64 = str_decoded_len(&mut *p, start, len);
        p_emit(&mut *p, "    lea .Lstr_");
        p_emit_int(&mut *p, idx);
        p_emit(&mut *p, "(%rip), %rax\n    mov $");
        p_emit_int(&mut *p, decoded);
        p_emit(&mut *p, ", %rdx\n");
        p_advance(&mut *p);
        return 2;
    }
    if p.tok == 38 {
        p_advance(&mut *p);
        if p_is_word(&mut *p, "raw") {
            p_advance(&mut *p);
        }
        if p_is_word(&mut *p, "mut") {
            p_advance(&mut *p);
        }
        if p.tok == 42 {
            p_advance(&mut *p);
            let start: i64 = p.tok_start;
            let len: i64 = p.tok_len;
            p_advance(&mut *p);
            let offset: i64 = var_lookup(&mut *p, start, len);
            p_emit(&mut *p, "    mov -");
            p_emit_int(&mut *p, offset);
            p_emit(&mut *p, "(%rbp), %rax\n");
            return 1;
        }
        let start: i64 = p.tok_start;
        let len: i64 = p.tok_len;
        p_advance(&mut *p);
        let idx: i64 = var_find(&mut *p, start, len);
        let offset: i64 = var_entry(&mut *p, idx, 2);
        let kind: i64 = var_entry(&mut *p, idx, 3);
        let aux: i64 = var_entry(&mut *p, idx, 4);
        if p.tok == 91 {
            p_advance(&mut *p);
            parse_expr(&mut *p);
            p_expect(&mut *p, 93);
            if kind == 1 {
                p_emit(&mut *p, "    lea -");
                p_emit_int(&mut *p, offset);
                p_emit(&mut *p, "(%rbp,%rax,8), %rax\n");
            } else {
                p_emit(&mut *p, "    mov -");
                p_emit_int(&mut *p, offset);
                p_emit(&mut *p, "(%rbp), %rcx\n    lea (%rcx,%rax,8), %rax\n");
            }
            return 1;
        }
        if kind == 1 {
            p_emit(&mut *p, "    lea -");
            p_emit_int(&mut *p, offset);
            p_emit(&mut *p, "(%rbp), %rax\n    mov $");
            p_emit_int(&mut *p, aux);
            p_emit(&mut *p, ", %rdx\n");
            return 2;
        }
        if kind == 4 || kind == 5 || kind == 15 {
            p_emit(&mut *p, "    mov -");
            p_emit_int(&mut *p, offset);
            p_emit(&mut *p, "(%rbp), %rax\n    mov -");
            p_emit_int(&mut *p, offset - 8);
            p_emit(&mut *p, "(%rbp), %rdx\n");
            return 2;
        }
        if kind == 2 || kind == 3 || kind == 10 || kind == 11 {
            p_emit(&mut *p, "    mov -");
            p_emit_int(&mut *p, offset);
            p_emit(&mut *p, "(%rbp), %rax\n");
            return 1;
        }
        p_emit(&mut *p, "    lea -");
        p_emit_int(&mut *p, offset);
        p_emit(&mut *p, "(%rbp), %rax\n");
        return 1;
    }
    if p.tok == 257 {
        let start: i64 = p.tok_start;
        let len: i64 = p.tok_len;
        let idx: i64 = var_find(&mut *p, start, len);
        if idx >= 0 {
            let kind: i64 = var_entry(&mut *p, idx, 3);
            if kind == 4 || kind == 5 || kind == 15 || kind == 9 {
                let offset: i64 = var_entry(&mut *p, idx, 2);
                let saved_pos: i64 = p.lx_pos;
                let saved_tok: i64 = p.tok;
                let saved_val: i64 = p.tok_val;
                let saved_start: i64 = p.tok_start;
                let saved_len: i64 = p.tok_len;
                p_advance(&mut *p);
                if p.tok != 44 && p.tok != 41 && p.tok != 59 {
                    p.lx_pos = saved_pos;
                    p.tok = saved_tok;
                    p.tok_val = saved_val;
                    p.tok_start = saved_start;
                    p.tok_len = saved_len;
                    parse_expr(&mut *p);
                    return 1;
                }
                p_emit(&mut *p, "    mov -");
                p_emit_int(&mut *p, offset);
                p_emit(&mut *p, "(%rbp), %rax\n    mov -");
                p_emit_int(&mut *p, offset - 8);
                p_emit(&mut *p, "(%rbp), %rdx\n");
                return 2;
            }
        }
    }
    parse_expr(&mut *p);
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

fn parse_bitwise(p: &mut Parser, level: i64) -> i64 {
    if level == 0 {
        parse_add(&mut *p);
        return 0;
    }
    parse_bitwise(&mut *p, level - 1);
    loop {
        let op: i64 = p.tok;
        let mut mine: bool = false;
        if level == 1 && (op == 273 || op == 274) { mine = true; }
        if level == 2 && op == 38 { mine = true; }
        if level == 3 && op == 94 { mine = true; }
        if level == 4 && op == 124 { mine = true; }
        if !mine {
            break;
        }
        p_advance(&mut *p);
        p_emit(&mut *p, "    push %rax\n");
        p.depth += 1;
        parse_bitwise(&mut *p, level - 1);
        p_emit(&mut *p, "    mov %rax, %rcx\n    pop %rax\n");
        p.depth -= 1;
        if op == 38 {
            p_emit(&mut *p, "    and %rcx, %rax\n");
        } else if op == 94 {
            p_emit(&mut *p, "    xor %rcx, %rax\n");
        } else if op == 124 {
            p_emit(&mut *p, "    or %rcx, %rax\n");
        } else if op == 273 {
            p_emit(&mut *p, "    shl %cl, %rax\n");
        } else {
            p_emit(&mut *p, "    sar %cl, %rax\n");
        }
    }
    return 0;
}

fn parse_cmp(p: &mut Parser) -> i64 {
    parse_bitwise(&mut *p, 4);
    if p.tok == 260 || p.tok == 261 || p.tok == 60 || p.tok == 62
        || p.tok == 262 || p.tok == 263 {
        let op: i64 = p.tok;
        p_advance(&mut *p);
        p_emit(&mut *p, "    push %rax\n");
        p.depth += 1;
        parse_bitwise(&mut *p, 4);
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

fn parse_cast(p: &mut Parser) -> i64 {
    parse_unary(&mut *p);
    loop {
        if !p_is_word(&mut *p, "as") {
            break;
        }
        p_advance(&mut *p);
        parse_type1(&mut *p);
    }
    return 0;
}

fn parse_mul(p: &mut Parser) -> i64 {
    parse_cast(&mut *p);
    loop {
        if p.tok != 42 && p.tok != 47 && p.tok != 37 {
            break;
        }
        let op: i64 = p.tok;
        p_advance(&mut *p);
        p_emit(&mut *p, "    push %rax\n");
        p.depth += 1;
        parse_cast(&mut *p);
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
    if p.tok == 42 {
        p_advance(&mut *p);
        parse_unary(&mut *p);
        p_emit(&mut *p, "    mov (%rax), %rax\n");
        return 0;
    }
    if p.tok == 38 {
        parse_ref_value(&mut *p);
        return 0;
    }
    parse_atom(&mut *p);
    return 0;
}

fn parse_atom(p: &mut Parser) -> i64 {
    if p_is_word(&mut *p, "unsafe") {
        p_advance(&mut *p);
        p_expect(&mut *p, 123);
        parse_expr(&mut *p);
        p_expect(&mut *p, 125);
        return 0;
    }
    if p.tok == 275 {
        parse_ref_value(&mut *p);
        return 0;
    }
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
    if p_is_word(&mut *p, "match") {
        p_advance(&mut *p);
        let vs: i64 = p.tok_start;
        let vl: i64 = p.tok_len;
        p_advance(&mut *p);
        let vidx: i64 = var_find(&mut *p, vs, vl);
        let voffset: i64 = var_entry(&mut *p, vidx, 2);
        let vaux: i64 = var_entry(&mut *p, vidx, 4);
        p_expect(&mut *p, 123);
        let end_label: i64 = p_new_label(&mut *p);
        while p.tok != 125 {
            if p.tok == 95 {
                p_advance(&mut *p);
                p_expect(&mut *p, 276);
                parse_expr(&mut *p);
                p_emit_jump(&mut *p, "jmp", end_label);
            } else {
                p_advance(&mut *p);
                p_expect(&mut *p, 272);
                let ns: i64 = p.tok_start;
                let nl: i64 = p.tok_len;
                p_advance(&mut *p);
                let tag: i64 = variant_find(&mut *p, vaux, ns, nl);
                let next_label: i64 = p_new_label(&mut *p);
                p_emit(&mut *p, "    cmpq $");
                p_emit_int(&mut *p, tag);
                p_emit(&mut *p, ", -");
                p_emit_int(&mut *p, voffset);
                p_emit(&mut *p, "(%rbp)\n");
                p_emit_jump(&mut *p, "jne", next_label);
                let saved_vars: i64 = p.var_count;
                if p.tok == 40 {
                    p_advance(&mut *p);
                    let bs: i64 = p.tok_start;
                    let bl: i64 = p.tok_len;
                    p_advance(&mut *p);
                    p_expect(&mut *p, 41);
                    p.type_kind = 0;
                    p.type_aux = 0;
                    let boff: i64 = var_add(&mut *p, bs, bl);
                    p_emit(&mut *p, "    mov -");
                    p_emit_int(&mut *p, voffset - 8);
                    p_emit(&mut *p, "(%rbp), %rax\n    mov %rax, -");
                    p_emit_int(&mut *p, boff);
                    p_emit(&mut *p, "(%rbp)\n");
                }
                p_expect(&mut *p, 276);
                parse_expr(&mut *p);
                p.var_count = saved_vars;
                p_emit_jump(&mut *p, "jmp", end_label);
                p_emit_label(&mut *p, next_label);
            }
            if p.tok == 44 {
                p_advance(&mut *p);
            }
        }
        p_expect(&mut *p, 125);
        p_emit_label(&mut *p, end_label);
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
        if p.tok == 272 {
            let eidx: i64 = enum_find(&mut *p, start, len);
            p_advance(&mut *p);
            let vs: i64 = p.tok_start;
            let vl: i64 = p.tok_len;
            p_advance(&mut *p);
            let tag: i64 = variant_find(&mut *p, eidx, vs, vl);
            if p.tok == 40 {
                p_advance(&mut *p);
                parse_expr(&mut *p);
                p_expect(&mut *p, 41);
                p_emit(&mut *p, "    mov %rax, %rdx\n");
            } else {
                p_emit(&mut *p, "    xor %edx, %edx\n");
            }
            p_emit(&mut *p, "    mov $");
            p_emit_int(&mut *p, tag);
            p_emit(&mut *p, ", %rax\n");
            return 0;
        }
        if p.tok == 63 {
            p_advance(&mut *p);
            let idx: i64 = var_find(&mut *p, start, len);
            let offset: i64 = var_entry(&mut *p, idx, 2);
            let ok_label: i64 = p_new_label(&mut *p);
            p_emit(&mut *p, "    cmpq $0, -");
            p_emit_int(&mut *p, offset);
            p_emit(&mut *p, "(%rbp)\n");
            p_emit_jump(&mut *p, "je", ok_label);
            p_emit(&mut *p, "    mov -");
            p_emit_int(&mut *p, offset);
            p_emit(&mut *p, "(%rbp), %rax\n    mov -");
            p_emit_int(&mut *p, offset - 8);
            p_emit(&mut *p, "(%rbp), %rdx\n    leave\n    ret\n");
            p_emit_label(&mut *p, ok_label);
            p_emit(&mut *p, "    mov -");
            p_emit_int(&mut *p, offset - 8);
            p_emit(&mut *p, "(%rbp), %rax\n");
            return 0;
        }
        if p.tok == 40 {
            parse_call(&mut *p, start, len);
            return 0;
        }
        if p.tok == 91 {
            let idx: i64 = var_find(&mut *p, start, len);
            let offset: i64 = var_entry(&mut *p, idx, 2);
            let alen: i64 = var_entry(&mut *p, idx, 4);
            let vkind: i64 = var_entry(&mut *p, idx, 3);
            p_advance(&mut *p);
            parse_expr(&mut *p);
            p_expect(&mut *p, 93);
            if vkind == 1 {
                p_emit(&mut *p, "    cmpq $");
                p_emit_int(&mut *p, alen);
                p_emit(&mut *p, ", %rax\n    jae _pirba_panic\n    mov -");
                p_emit_int(&mut *p, offset);
                p_emit(&mut *p, "(%rbp,%rax,8), %rax\n");
            } else if vkind == 15 {
                p_emit(&mut *p, "    cmp -");
                p_emit_int(&mut *p, offset - 8);
                p_emit(&mut *p, "(%rbp), %rax\n    jae _pirba_panic\n    mov -");
                p_emit_int(&mut *p, offset);
                p_emit(&mut *p, "(%rbp), %rcx\n    movzbq (%rcx,%rax,1), %rax\n");
            } else if vkind == 4 || vkind == 5 {
                p_emit(&mut *p, "    cmp -");
                p_emit_int(&mut *p, offset - 8);
                p_emit(&mut *p, "(%rbp), %rax\n    jae _pirba_panic\n    mov -");
                p_emit_int(&mut *p, offset);
                p_emit(&mut *p, "(%rbp), %rcx\n    mov (%rcx,%rax,8), %rax\n");
            } else {
                p_emit(&mut *p, "    mov -");
                p_emit_int(&mut *p, offset);
                p_emit(&mut *p, "(%rbp), %rcx\n    mov (%rcx,%rax,8), %rax\n");
            }
            return 0;
        }
        if p.tok == 46 {
            let idx: i64 = var_find(&mut *p, start, len);
            let offset: i64 = var_entry(&mut *p, idx, 2);
            let aux: i64 = var_entry(&mut *p, idx, 4);
            p_advance(&mut *p);
            let vkind: i64 = var_entry(&mut *p, idx, 3);
            let saved_pos2: i64 = p.lx_pos;
            let saved_tok2: i64 = p.tok;
            let saved_val2: i64 = p.tok_val;
            let saved_start2: i64 = p.tok_start;
            let saved_len2: i64 = p.tok_len;
            let is_len_word: bool = p_is_word(&mut *p, "len");
            p_advance(&mut *p);
            let is_len_call: bool = is_len_word && p.tok == 40;
            p.lx_pos = saved_pos2;
            p.tok = saved_tok2;
            p.tok_val = saved_val2;
            p.tok_start = saved_start2;
            p.tok_len = saved_len2;
            if is_len_call {
                p_advance(&mut *p);
                p_expect(&mut *p, 40);
                p_expect(&mut *p, 41);
                if vkind == 1 {
                    p_emit(&mut *p, "    mov $");
                    p_emit_int(&mut *p, aux);
                    p_emit(&mut *p, ", %rax\n");
                } else {
                    p_emit(&mut *p, "    mov -");
                    p_emit_int(&mut *p, offset - 8);
                    p_emit(&mut *p, "(%rbp), %rax\n");
                }
                return 0;
            }
            let fs: i64 = p.tok_start;
            let fl: i64 = p.tok_len;
            p_advance(&mut *p);
            let fi: i64 = field_find(&mut *p, aux, fs, fl);
            if fi < 0 && p.tok == 40 {
                // method call: self first, then args
                if vkind == 10 || vkind == 11 {
                    p_emit(&mut *p, "    mov -");
                    p_emit_int(&mut *p, offset);
                    p_emit(&mut *p, "(%rbp), %rax\n    push %rax\n");
                } else {
                    p_emit(&mut *p, "    lea -");
                    p_emit_int(&mut *p, offset);
                    p_emit(&mut *p, "(%rbp), %rax\n    push %rax\n");
                }
                p.depth += 1;
                let mut argc: i64 = 1;
                p_advance(&mut *p);
                if p.tok != 41 {
                    loop {
                        let slots: i64 = parse_ref_value(&mut *p);
                        p_emit(&mut *p, "    push %rax\n");
                        p.depth += 1;
                        argc += 1;
                        if slots == 2 {
                            p_emit(&mut *p, "    push %rdx\n");
                            p.depth += 1;
                            argc += 1;
                        }
                        if p.tok != 44 {
                            break;
                        }
                        p_advance(&mut *p);
                    }
                }
                p_expect(&mut *p, 41);
                let mut i2: i64 = argc;
                while i2 > 0 {
                    i2 -= 1;
                    if i2 == 0 {
                        p_emit(&mut *p, "    pop %rdi\n");
                    } else if i2 == 1 {
                        p_emit(&mut *p, "    pop %rsi\n");
                    } else if i2 == 2 {
                        p_emit(&mut *p, "    pop %rdx\n");
                    } else if i2 == 3 {
                        p_emit(&mut *p, "    pop %rcx\n");
                    } else if i2 == 4 {
                        p_emit(&mut *p, "    pop %r8\n");
                    } else {
                        p_emit(&mut *p, "    pop %r9\n");
                    }
                    p.depth -= 1;
                }
                if p.depth % 2 != 0 {
                    p_emit(&mut *p, "    sub $8, %rsp\n");
                }
                let ts: i64 = struct_entry(&mut *p, aux, 0);
                let tl: i64 = struct_entry(&mut *p, aux, 1);
                p_emit(&mut *p, "    call pirba_");
                p_emit_span(&mut *p, ts, tl);
                p_emit(&mut *p, "_");
                p_emit_span(&mut *p, fs, fl);
                p_emit(&mut *p, "\n");
                if p.depth % 2 != 0 {
                    p_emit(&mut *p, "    add $8, %rsp\n");
                }
                return 0;
            }
            if vkind == 10 || vkind == 11 {
                p_emit(&mut *p, "    mov -");
                p_emit_int(&mut *p, offset);
                p_emit(&mut *p, "(%rbp), %rax\n    mov ");
                p_emit_int(&mut *p, fi * 8);
                p_emit(&mut *p, "(%rax), %rax\n");
            } else {
                p_emit(&mut *p, "    mov -");
                p_emit_int(&mut *p, offset - fi * 8);
                p_emit(&mut *p, "(%rbp), %rax\n");
            }
            return 0;
        }
        let offset: i64 = var_lookup(&mut *p, start, len);
        if offset == 0 {
            let cval: i64 = const_find(&mut *p, start, len);
            if cval == 0 - 9223372036854775807 {
                p_emit(&mut *p, "    lea pirba_");
                p_emit_span(&mut *p, start, len);
                p_emit(&mut *p, "(%rip), %rax\n");
                return 0;
            }
            p_emit(&mut *p, "    mov $");
            p_emit_int(&mut *p, cval);
            p_emit(&mut *p, ", %rax\n");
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
    let is_syscall: bool = p_tok_is(p.lx_base, start, len, "syscall");
    let is_syscall6: bool = p_tok_is(p.lx_base, start, len, "syscall6");
    let is_atomic: bool = p_tok_is(p.lx_base, start, len, "atomic_add");
    let is_callptr: bool = p_tok_is(p.lx_base, start, len, "call_ptr");
    p_advance(&mut *p);
    let mut argc: i64 = 0;
    if p.tok != 41 {
        loop {
            let slots: i64 = parse_ref_value(&mut *p);
            p_emit(&mut *p, "    push %rax\n");
            p.depth += 1;
            argc += 1;
            if slots == 2 {
                p_emit(&mut *p, "    push %rdx\n");
                p.depth += 1;
                argc += 1;
            }
            if p.tok != 44 {
                break;
            }
            p_advance(&mut *p);
        }
    }
    p_expect(&mut *p, 41);
    if is_syscall {
        p_emit(&mut *p, "    pop %rdx\n    pop %rsi\n    pop %rdi\n    pop %rax\n    syscall\n");
        p.depth -= 4;
        return 0;
    }
    if is_atomic {
        p_emit(&mut *p, "    pop %rax\n    pop %rcx\n    lock xadd %rax, (%rcx)\n");
        p.depth -= 2;
        return 0;
    }
    if is_callptr {
        p_emit(&mut *p, "    pop %rdi\n    pop %rcx\n    call *%rcx\n");
        p.depth -= 2;
        return 0;
    }
    if is_syscall6 {
        p_emit(&mut *p, "    pop %r9\n    pop %r8\n    pop %r10\n    pop %rdx\n    pop %rsi\n    pop %rdi\n    pop %rax\n    syscall\n");
        p.depth -= 7;
        return 0;
    }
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
    p_emit(&mut *p, "    call pirba_");
    p_emit_span(&mut *p, start, len);
    p_emit(&mut *p, "\n");
    if p.depth % 2 != 0 {
        p_emit(&mut *p, "    add $8, %rsp\n");
    }
    return 0;
}

fn emit_defers(p: &mut Parser, from_count: i64) -> i64 {
    let mut i: i64 = p.defer_count;
    while i > from_count {
        i -= 1;
        unsafe {
            let e: *mut i64 = (p.vars_base + 80000 + i * 24) as *mut i64;
            let e2: *mut i64 = (p.vars_base + 80000 + i * 24 + 8) as *mut i64;
            let e3: *mut i64 = (p.vars_base + 80000 + i * 24 + 16) as *mut i64;
            let start: i64 = *e;
            let len: i64 = *e2;
            let offset: i64 = *e3;
            p_emit(&mut *p, "    lea -");
            p_emit_int(&mut *p, offset);
            p_emit(&mut *p, "(%rbp), %rdi\n    call pirba_");
            p_emit_span(&mut *p, start, len);
            p_emit(&mut *p, "\n");
        }
    }
    return 0;
}

fn parse_block(p: &mut Parser) -> i64 {
    p_expect(&mut *p, 123);
    let saved: i64 = p.var_count;
    let saved_defers: i64 = p.defer_count;
    while p.tok != 125 && p.tok != 0 {
        parse_stmt(&mut *p);
    }
    p_expect(&mut *p, 125);
    emit_defers(&mut *p, saved_defers);
    p.defer_count = saved_defers;
    p.var_count = saved;
    return 0;
}

fn parse_stmt(p: &mut Parser) -> i64 {
    if p_is_word(&mut *p, "unsafe") {
        p_advance(&mut *p);
        parse_block(&mut *p);
        return 0;
    }
    if p.tok == 42 {
        p_advance(&mut *p);
        let start: i64 = p.tok_start;
        let len: i64 = p.tok_len;
        p_advance(&mut *p);
        let offset: i64 = var_lookup(&mut *p, start, len);
        if p.tok == 266 || p.tok == 267 {
            let op: i64 = p.tok;
            p_advance(&mut *p);
            parse_expr(&mut *p);
            p_emit(&mut *p, "    mov -");
            p_emit_int(&mut *p, offset);
            p_emit(&mut *p, "(%rbp), %rcx\n");
            if op == 266 {
                p_emit(&mut *p, "    add %rax, (%rcx)\n");
            } else {
                p_emit(&mut *p, "    sub %rax, (%rcx)\n");
            }
        } else {
            p_expect(&mut *p, 61);
            parse_expr(&mut *p);
            p_emit(&mut *p, "    mov -");
            p_emit_int(&mut *p, offset);
            p_emit(&mut *p, "(%rbp), %rcx\n    mov %rax, (%rcx)\n");
        }
        p_expect(&mut *p, 59);
        return 0;
    }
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
        } else if kind == 9 && p.tok != 257 {
            parse_expr(&mut *p);
            p_emit(&mut *p, "    mov %rax, -");
            p_emit_int(&mut *p, offset);
            p_emit(&mut *p, "(%rbp)\n    mov %rdx, -");
            p_emit_int(&mut *p, offset - 8);
            p_emit(&mut *p, "(%rbp)\n");
        } else if kind == 9 {
            // literal, call, or enum variable: peek for ::
            let saved_pos3: i64 = p.lx_pos;
            let saved_tok3: i64 = p.tok;
            let saved_val3: i64 = p.tok_val;
            let saved_start3: i64 = p.tok_start;
            let saved_len3: i64 = p.tok_len;
            p_advance(&mut *p);
            let is_literal: bool = p.tok == 272;
            p.lx_pos = saved_pos3;
            p.tok = saved_tok3;
            p.tok_val = saved_val3;
            p.tok_start = saved_start3;
            p.tok_len = saved_len3;
            if !is_literal {
                let vs2: i64 = p.tok_start;
                let vl2: i64 = p.tok_len;
                p_advance(&mut *p);
                if p.tok == 40 {
                    parse_call(&mut *p, vs2, vl2);
                    p_emit(&mut *p, "    mov %rax, -");
                    p_emit_int(&mut *p, offset);
                    p_emit(&mut *p, "(%rbp)\n    mov %rdx, -");
                    p_emit_int(&mut *p, offset - 8);
                    p_emit(&mut *p, "(%rbp)\n");
                } else {
                    let vidx2: i64 = var_find(&mut *p, vs2, vl2);
                    let voff2: i64 = var_entry(&mut *p, vidx2, 2);
                    p_emit(&mut *p, "    mov -");
                    p_emit_int(&mut *p, voff2);
                    p_emit(&mut *p, "(%rbp), %rax\n    mov %rax, -");
                    p_emit_int(&mut *p, offset);
                    p_emit(&mut *p, "(%rbp)\n    mov -");
                    p_emit_int(&mut *p, voff2 - 8);
                    p_emit(&mut *p, "(%rbp), %rax\n    mov %rax, -");
                    p_emit_int(&mut *p, offset - 8);
                    p_emit(&mut *p, "(%rbp)\n");
                }
            } else {
            p_advance(&mut *p);
            p_expect(&mut *p, 272);
            let vs: i64 = p.tok_start;
            let vl: i64 = p.tok_len;
            p_advance(&mut *p);
            let tag: i64 = variant_find(&mut *p, aux, vs, vl);
            p_emit(&mut *p, "    mov $");
            p_emit_int(&mut *p, tag);
            p_emit(&mut *p, ", %rax\n    mov %rax, -");
            p_emit_int(&mut *p, offset);
            p_emit(&mut *p, "(%rbp)\n");
            if p.tok == 40 {
                p_advance(&mut *p);
                parse_expr(&mut *p);
                p_expect(&mut *p, 41);
                p_emit(&mut *p, "    mov %rax, -");
                p_emit_int(&mut *p, offset - 8);
                p_emit(&mut *p, "(%rbp)\n");
            }
            }
        } else if kind == 4 || kind == 5 || kind == 15 {
            parse_ref_value(&mut *p);
            p_emit(&mut *p, "    mov %rax, -");
            p_emit_int(&mut *p, offset);
            p_emit(&mut *p, "(%rbp)\n    mov %rdx, -");
            p_emit_int(&mut *p, offset - 8);
            p_emit(&mut *p, "(%rbp)\n");
        } else if kind == 2 || kind == 3 || kind == 6 || kind == 7
            || kind == 10 || kind == 11 {
            parse_ref_value(&mut *p);
            p_emit(&mut *p, "    mov %rax, -");
            p_emit_int(&mut *p, offset);
            p_emit(&mut *p, "(%rbp)\n");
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
    if p_is_word(&mut *p, "defer") {
        p_advance(&mut *p);
        let fname_start: i64 = p.tok_start;
        let fname_len: i64 = p.tok_len;
        p_advance(&mut *p);
        p_expect(&mut *p, 40);
        p_advance(&mut *p);
        if p_is_word(&mut *p, "mut") {
            p_advance(&mut *p);
        }
        let vstart: i64 = p.tok_start;
        let vlen: i64 = p.tok_len;
        p_advance(&mut *p);
        let offset: i64 = var_lookup(&mut *p, vstart, vlen);
        unsafe {
            let e: *mut i64 = (p.vars_base + 80000 + p.defer_count * 24) as *mut i64;
            *e = fname_start;
            let e2: *mut i64 = (p.vars_base + 80000 + p.defer_count * 24 + 8) as *mut i64;
            *e2 = fname_len;
            let e3: *mut i64 = (p.vars_base + 80000 + p.defer_count * 24 + 16) as *mut i64;
            *e3 = offset;
        }
        p.defer_count += 1;
        p_expect(&mut *p, 41);
        p_expect(&mut *p, 59);
        return 0;
    }
    if p_is_word(&mut *p, "return") {
        p_advance(&mut *p);
        parse_expr(&mut *p);
        p_emit(&mut *p, "    push %rax\n    push %rdx\n");
        emit_defers(&mut *p, 0);
        p_emit(&mut *p, "    pop %rdx\n    pop %rax\n    leave\n    ret\n");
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
            p_emit(&mut *p, "    cmpq $");
            p_emit_int(&mut *p, alen);
            p_emit(&mut *p, ", %rax\n    jae _pirba_panic\n    push %rax\n");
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
            let vkind: i64 = var_entry(&mut *p, idx, 3);
            let disp: i64 = offset - fi * 8;
            if vkind == 10 || vkind == 11 {
                if p.tok == 266 || p.tok == 267 {
                    let op: i64 = p.tok;
                    p_advance(&mut *p);
                    parse_expr(&mut *p);
                    p_emit(&mut *p, "    mov -");
                    p_emit_int(&mut *p, offset);
                    p_emit(&mut *p, "(%rbp), %rcx\n");
                    if op == 266 {
                        p_emit(&mut *p, "    add %rax, ");
                    } else {
                        p_emit(&mut *p, "    sub %rax, ");
                    }
                    p_emit_int(&mut *p, fi * 8);
                    p_emit(&mut *p, "(%rcx)\n");
                } else {
                    p_expect(&mut *p, 61);
                    parse_expr(&mut *p);
                    p_emit(&mut *p, "    mov -");
                    p_emit_int(&mut *p, offset);
                    p_emit(&mut *p, "(%rbp), %rcx\n    mov %rax, ");
                    p_emit_int(&mut *p, fi * 8);
                    p_emit(&mut *p, "(%rcx)\n");
                }
                p_expect(&mut *p, 59);
                return 0;
            }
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
        p_emit(&mut *p, "pirba_");
        if p.impl_len > 0 {
            let is2: i64 = p.impl_start;
            let il2: i64 = p.impl_len;
            p_emit_span(&mut *p, is2, il2);
            p_emit(&mut *p, "_");
        }
        p_emit_span(&mut *p, start, len);
        p_emit(&mut *p, ":\n");
    }
    p_emit(&mut *p, "    push %rbp\n    mov %rsp, %rbp\n    sub $8192, %rsp\n");
    let mut reg: i64 = 0;
    let mut vi: i64 = 0;
    while vi < params {
        let offset: i64 = var_entry(&mut *p, vi, 2);
        let vkind: i64 = var_entry(&mut *p, vi, 3);
        let mut slots: i64 = 1;
        if vkind == 4 || vkind == 5 || vkind == 15 || vkind == 9 {
            slots = 2;
        }
        let mut j: i64 = 0;
        while j < slots {
            if reg == 0 {
                p_emit(&mut *p, "    mov %rdi, -");
            } else if reg == 1 {
                p_emit(&mut *p, "    mov %rsi, -");
            } else if reg == 2 {
                p_emit(&mut *p, "    mov %rdx, -");
            } else if reg == 3 {
                p_emit(&mut *p, "    mov %rcx, -");
            } else if reg == 4 {
                p_emit(&mut *p, "    mov %r8, -");
            } else {
                p_emit(&mut *p, "    mov %r9, -");
            }
            p_emit_int(&mut *p, offset - j * 8);
            p_emit(&mut *p, "(%rbp)\n");
            reg += 1;
            j += 1;
        }
        vi += 1;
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

fn parse_enum_decl1(p: &mut Parser) -> i64 {
    p_expect_word(&mut *p, "enum");
    let idx: i64 = p.enum_count;
    let start: i64 = p.tok_start;
    let len: i64 = p.tok_len;
    enum_set(&mut *p, idx, 0, start);
    enum_set(&mut *p, idx, 1, len);
    p_advance(&mut *p);
    skip_generics1(&mut *p);
    p_expect(&mut *p, 123);
    let mut count: i64 = 0;
    while p.tok != 125 {
        let vs: i64 = p.tok_start;
        let vl: i64 = p.tok_len;
        enum_set(&mut *p, idx, 3 + count * 2, vs);
        enum_set(&mut *p, idx, 4 + count * 2, vl);
        count += 1;
        p_advance(&mut *p);
        if p.tok == 40 {
            p_advance(&mut *p);
            parse_type1(&mut *p);
            p_expect(&mut *p, 41);
        }
        if p.tok == 44 {
            p_advance(&mut *p);
        }
    }
    enum_set(&mut *p, idx, 2, count);
    p.enum_count += 1;
    p_expect(&mut *p, 125);
    return 0;
}

fn parse_const_decl1(p: &mut Parser) -> i64 {
    p_expect_word(&mut *p, "const");
    let start: i64 = p.tok_start;
    let len: i64 = p.tok_len;
    p_advance(&mut *p);
    p_expect(&mut *p, 58);
    parse_type1(&mut *p);
    p_expect(&mut *p, 61);
    let mut sign: i64 = 1;
    if p.tok == 45 {
        sign = 0 - 1;
        p_advance(&mut *p);
    }
    let mut value: i64 = p.tok_val;
    if p_is_word(&mut *p, "true") {
        value = 1;
    }
    if p_is_word(&mut *p, "false") {
        value = 0;
    }
    p_advance(&mut *p);
    p_expect(&mut *p, 59);
    unsafe {
        let e: *mut i64 = (p.vars_base + 70000 + p.const_count * 24) as *mut i64;
        *e = start;
        let e2: *mut i64 = (p.vars_base + 70000 + p.const_count * 24 + 8) as *mut i64;
        *e2 = len;
        let e3: *mut i64 = (p.vars_base + 70000 + p.const_count * 24 + 16) as *mut i64;
        *e3 = sign * value;
    }
    p.const_count += 1;
    return 0;
}

fn parse_program1(p: &mut Parser) -> i64 {
    p_advance(&mut *p);
    p_emit(&mut *p, ".text\n");
    while p.tok != 0 {
        if p_is_word(&mut *p, "struct") {
            parse_struct_decl1(&mut *p);
        } else if p_is_word(&mut *p, "enum") {
            parse_enum_decl1(&mut *p);
        } else if p_is_word(&mut *p, "const") {
            parse_const_decl1(&mut *p);
        } else if p_is_word(&mut *p, "trait") {
            let mut depth2: i64 = 0;
            loop {
                if p.tok == 123 {
                    depth2 += 1;
                }
                if p.tok == 125 {
                    depth2 -= 1;
                    p_advance(&mut *p);
                    if depth2 == 0 {
                        break;
                    }
                } else {
                    p_advance(&mut *p);
                }
                if p.tok == 0 {
                    break;
                }
            }
        } else if p_is_word(&mut *p, "impl") {
            p_advance(&mut *p);
            let mut is3: i64 = p.tok_start;
            let mut il3: i64 = p.tok_len;
            p_advance(&mut *p);
            if p_is_word(&mut *p, "for") {
                p_advance(&mut *p);
                is3 = p.tok_start;
                il3 = p.tok_len;
                p_advance(&mut *p);
            }
            p.impl_start = is3;
            p.impl_len = il3;
            p_expect(&mut *p, 123);
            while p.tok != 125 && p.tok != 0 {
                parse_fn1(&mut *p);
            }
            p_expect(&mut *p, 125);
            p.impl_len = 0;
        } else {
            parse_fn1(&mut *p);
        }
    }
    if p.str_count > 0 {
        p_emit(&mut *p, ".section .rodata\n");
        let mut i: i64 = 0;
        while i < p.str_count {
            unsafe {
                let e: *mut i64 = (p.vars_base + 50000 + i * 16) as *mut i64;
                let e2: *mut i64 = (p.vars_base + 50000 + i * 16 + 8) as *mut i64;
                p_emit(&mut *p, ".Lstr_");
                p_emit_int(&mut *p, i);
                p_emit(&mut *p, ": .byte ");
                let mut j: i64 = 1;
                let mut first: bool = true;
                while j < *e2 - 1 {
                    let ptr: *mut i64 = (p.lx_base + *e + j) as *mut i64;
                    let mut b: i64 = *ptr & 255;
                    if b == 92 {
                        j += 1;
                        let ptr2: *mut i64 = (p.lx_base + *e + j) as *mut i64;
                        let c: i64 = *ptr2 & 255;
                        if c == 110 { b = 10; }
                        if c == 116 { b = 9; }
                        if c == 114 { b = 13; }
                        if c == 48 { b = 0; }
                        if c == 92 { b = 92; }
                        if c == 34 { b = 34; }
                    }
                    if !first {
                        p_emit(&mut *p, ",");
                    }
                    first = false;
                    p_emit_int(&mut *p, b);
                    j += 1;
                }
                if first {
                    p_emit(&mut *p, "0");
                }
                p_emit(&mut *p, "\n");
            }
            i += 1;
        }
    }
    p_emit(&mut *p, ".section .note.GNU-stack,\"\",@progbits\n");
    return p.failed;
}
