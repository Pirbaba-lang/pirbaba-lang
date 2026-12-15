// stage1/arm.pir -- AArch64 backend subset, written in Pirba.
// Compiles: fn main() -> i64 { let/return/if/while, + - * comparisons }
// Emits AArch64 assembly; _start exits with main's return value.
mod ../std/io;
mod ../std/alloc;
mod lexer;
mod codegen;

struct ArmParser {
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
    label_counter: i64,
    var_count: i64,
    vars_base: i64,
}

fn a_advance(p: &mut ArmParser) -> i64 {
    let mut lx: Lexer = Lexer {
        base: p.lx_base, len: p.lx_len, pos: p.lx_pos,
        tok_val: 0, tok_start: 0, tok_len: 0,
    };
    let kind: i64 = lx_next(&mut lx);
    p.lx_pos = lx.pos;
    p.tok = kind;
    p.tok_val = lx.tok_val;
    p.tok_start = lx.tok_start;
    p.tok_len = lx.tok_len;
    return kind;
}

fn a_emit(p: &mut ArmParser, s: &str) -> i64 {
    let mut o: Out = Out { base: p.out_base, len: p.out_len, cap: p.out_cap };
    out_str(&mut o, s);
    p.out_len = o.len;
    return 0;
}

fn a_emit_int(p: &mut ArmParser, n: i64) -> i64 {
    let mut o: Out = Out { base: p.out_base, len: p.out_len, cap: p.out_cap };
    out_int(&mut o, n);
    p.out_len = o.len;
    return 0;
}

fn a_is_word(p: &mut ArmParser, word: &str) -> bool {
    if p.tok != 257 || p.tok_len != word.len() {
        return false;
    }
    let mut i: i64 = 0;
    while i < word.len() {
        unsafe {
            let ptr: *mut i64 = (p.lx_base + p.tok_start + i) as *mut i64;
            if (*ptr & 255) != word[i] {
                return false;
            }
        }
        i += 1;
    }
    return true;
}

fn a_var_offset(p: &mut ArmParser, start: i64, len: i64) -> i64 {
    let mut i: i64 = 0;
    while i < p.var_count {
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
        i += 1;
    }
    return 0;
}

fn a_expr(p: &mut ArmParser) -> i64 {
    a_add(&mut *p);
    let op: i64 = p.tok;
    if op == 260 || op == 261 || op == 60 || op == 62 || op == 262 || op == 263 {
        a_advance(&mut *p);
        a_emit(&mut *p, "    str x0, [sp, #-16]!\n");
        a_add(&mut *p);
        a_emit(&mut *p, "    mov x1, x0\n    ldr x0, [sp], #16\n    cmp x0, x1\n");
        if op == 260 { a_emit(&mut *p, "    cset x0, eq\n"); }
        if op == 261 { a_emit(&mut *p, "    cset x0, ne\n"); }
        if op == 60 { a_emit(&mut *p, "    cset x0, lt\n"); }
        if op == 62 { a_emit(&mut *p, "    cset x0, gt\n"); }
        if op == 262 { a_emit(&mut *p, "    cset x0, le\n"); }
        if op == 263 { a_emit(&mut *p, "    cset x0, ge\n"); }
    }
    return 0;
}

fn a_add(p: &mut ArmParser) -> i64 {
    a_mul(&mut *p);
    while p.tok == 43 || p.tok == 45 {
        let op: i64 = p.tok;
        a_advance(&mut *p);
        a_emit(&mut *p, "    str x0, [sp, #-16]!\n");
        a_mul(&mut *p);
        a_emit(&mut *p, "    mov x1, x0\n    ldr x0, [sp], #16\n");
        if op == 43 {
            a_emit(&mut *p, "    add x0, x0, x1\n");
        } else {
            a_emit(&mut *p, "    sub x0, x0, x1\n");
        }
    }
    return 0;
}

fn a_mul(p: &mut ArmParser) -> i64 {
    a_atom(&mut *p);
    while p.tok == 42 {
        a_advance(&mut *p);
        a_emit(&mut *p, "    str x0, [sp, #-16]!\n");
        a_atom(&mut *p);
        a_emit(&mut *p, "    mov x1, x0\n    ldr x0, [sp], #16\n    mul x0, x0, x1\n");
    }
    return 0;
}

fn a_atom(p: &mut ArmParser) -> i64 {
    if p.tok == 256 {
        let v: i64 = p.tok_val;
        a_advance(&mut *p);
        a_emit(&mut *p, "    mov x0, #");
        a_emit_int(&mut *p, v);
        a_emit(&mut *p, "\n");
        return 0;
    }
    if p.tok == 40 {
        a_advance(&mut *p);
        a_expr(&mut *p);
        a_advance(&mut *p);
        return 0;
    }
    if p.tok == 45 {
        a_advance(&mut *p);
        a_atom(&mut *p);
        a_emit(&mut *p, "    neg x0, x0\n");
        return 0;
    }
    let start: i64 = p.tok_start;
    let len: i64 = p.tok_len;
    a_advance(&mut *p);
    let offset: i64 = a_var_offset(&mut *p, start, len);
    a_emit(&mut *p, "    ldr x0, [x29, #");
    a_emit_int(&mut *p, 0 - offset);
    a_emit(&mut *p, "]\n");
    return 0;
}

fn a_block(p: &mut ArmParser) -> i64 {
    a_advance(&mut *p);
    while p.tok != 125 && p.tok != 0 {
        a_stmt(&mut *p);
    }
    a_advance(&mut *p);
    return 0;
}

fn a_stmt(p: &mut ArmParser) -> i64 {
    if a_is_word(&mut *p, "let") {
        a_advance(&mut *p);
        if a_is_word(&mut *p, "mut") {
            a_advance(&mut *p);
        }
        let start: i64 = p.tok_start;
        let len: i64 = p.tok_len;
        a_advance(&mut *p);
        if p.tok == 58 {
            a_advance(&mut *p);
            a_advance(&mut *p);
        }
        a_advance(&mut *p);
        a_expr(&mut *p);
        let offset: i64 = (p.var_count + 1) * 8;
        unsafe {
            let e: *mut i64 = (p.vars_base + p.var_count * 24) as *mut i64;
            *e = start;
            let e2: *mut i64 = (p.vars_base + p.var_count * 24 + 8) as *mut i64;
            *e2 = len;
            let e3: *mut i64 = (p.vars_base + p.var_count * 24 + 16) as *mut i64;
            *e3 = offset;
        }
        p.var_count += 1;
        a_emit(&mut *p, "    str x0, [x29, #");
        a_emit_int(&mut *p, 0 - offset);
        a_emit(&mut *p, "]\n");
        a_advance(&mut *p);
        return 0;
    }
    if a_is_word(&mut *p, "return") {
        a_advance(&mut *p);
        a_expr(&mut *p);
        a_emit(&mut *p, "    mov sp, x29\n    ldp x29, x30, [sp], #16\n    ret\n");
        a_advance(&mut *p);
        return 0;
    }
    if a_is_word(&mut *p, "if") {
        a_advance(&mut *p);
        a_expr(&mut *p);
        let else_label: i64 = p.label_counter;
        p.label_counter += 1;
        let end_label: i64 = p.label_counter;
        p.label_counter += 1;
        a_emit(&mut *p, "    cbz x0, .Larm_");
        a_emit_int(&mut *p, else_label);
        a_emit(&mut *p, "\n");
        a_block(&mut *p);
        a_emit(&mut *p, "    b .Larm_");
        a_emit_int(&mut *p, end_label);
        a_emit(&mut *p, "\n.Larm_");
        a_emit_int(&mut *p, else_label);
        a_emit(&mut *p, ":\n");
        if a_is_word(&mut *p, "else") {
            a_advance(&mut *p);
            a_block(&mut *p);
        }
        a_emit(&mut *p, ".Larm_");
        a_emit_int(&mut *p, end_label);
        a_emit(&mut *p, ":\n");
        return 0;
    }
    if a_is_word(&mut *p, "while") {
        a_advance(&mut *p);
        let top: i64 = p.label_counter;
        p.label_counter += 1;
        let end: i64 = p.label_counter;
        p.label_counter += 1;
        a_emit(&mut *p, ".Larm_");
        a_emit_int(&mut *p, top);
        a_emit(&mut *p, ":\n");
        a_expr(&mut *p);
        a_emit(&mut *p, "    cbz x0, .Larm_");
        a_emit_int(&mut *p, end);
        a_emit(&mut *p, "\n");
        a_block(&mut *p);
        a_emit(&mut *p, "    b .Larm_");
        a_emit_int(&mut *p, top);
        a_emit(&mut *p, "\n.Larm_");
        a_emit_int(&mut *p, end);
        a_emit(&mut *p, ":\n");
        return 0;
    }
    // assignment: name = expr; / name += expr;
    let start: i64 = p.tok_start;
    let len: i64 = p.tok_len;
    a_advance(&mut *p);
    let op: i64 = p.tok;
    a_advance(&mut *p);
    a_expr(&mut *p);
    let offset: i64 = a_var_offset(&mut *p, start, len);
    if op == 266 {
        a_emit(&mut *p, "    ldr x1, [x29, #");
        a_emit_int(&mut *p, 0 - offset);
        a_emit(&mut *p, "]\n    add x0, x1, x0\n");
    }
    a_emit(&mut *p, "    str x0, [x29, #");
    a_emit_int(&mut *p, 0 - offset);
    a_emit(&mut *p, "]\n");
    a_advance(&mut *p);
    return 0;
}

fn main(argc: i64, argv: *mut i64) -> i64 {
    if argc < 2 {
        write_str("usage: pirbac-arm <file.pir>\n");
        return 1;
    }
    let mut arena: Arena = Arena { base: 0, cap: 0, used: 0 };
    if !arena_init(&mut arena, 4194304) {
        return 1;
    }
    let src: *mut i64 = arena_alloc(&mut arena, 262144);
    let out: *mut i64 = arena_alloc(&mut arena, 1048576);
    let vars: *mut i64 = arena_alloc(&mut arena, 65536);
    unsafe {
        let fd: i64 = syscall(2, argv[1], 0, 0);
        if fd < 0 {
            return 1;
        }
        let n: i64 = syscall(0, fd, src as i64, 262144);
        let mut p: ArmParser = ArmParser {
            lx_base: src as i64, lx_len: n, lx_pos: 0,
            tok: 0, tok_val: 0, tok_start: 0, tok_len: 0,
            out_base: out as i64, out_len: 0, out_cap: 1048576,
            label_counter: 0, var_count: 0, vars_base: vars as i64,
        };
        a_advance(&mut p);
        a_emit(&mut p, ".text\n.global _start\n_start:\n    bl main\n    mov x8, #93\n    svc #0\n.global main\nmain:\n    stp x29, x30, [sp, #-16]!\n    mov x29, sp\n    sub sp, sp, #256\n");
        // skip: fn main ( ) -> i64
        while p.tok != 123 && p.tok != 0 {
            a_advance(&mut p);
        }
        a_block(&mut p);
        a_emit(&mut p, "    mov x0, #0\n    mov sp, x29\n    ldp x29, x30, [sp], #16\n    ret\n");
        syscall(1, 1, out as i64, p.out_len);
        return 0;
    }
}
