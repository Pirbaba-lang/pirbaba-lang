// stage1/arm.pir -- RISC-V backend subset, written in Pirba.
// Compiles: fn main() -> i64 { let/return/if/while, + - * comparisons }
// Emits RISC-V assembly; _start exits with main's return value.
mod ../std/io;
mod ../std/alloc;
mod lexer;
mod codegen;

struct RvParser {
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

fn r_advance(p: &mut RvParser) -> i64 {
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

fn r_emit(p: &mut RvParser, s: &str) -> i64 {
    let mut o: Out = Out { base: p.out_base, len: p.out_len, cap: p.out_cap };
    out_str(&mut o, s);
    p.out_len = o.len;
    return 0;
}

fn r_emit_int(p: &mut RvParser, n: i64) -> i64 {
    let mut o: Out = Out { base: p.out_base, len: p.out_len, cap: p.out_cap };
    out_int(&mut o, n);
    p.out_len = o.len;
    return 0;
}

fn r_is_word(p: &mut RvParser, word: &str) -> bool {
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

fn r_var_offset(p: &mut RvParser, start: i64, len: i64) -> i64 {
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

fn r_expr(p: &mut RvParser) -> i64 {
    r_add(&mut *p);
    let op: i64 = p.tok;
    if op == 260 || op == 261 || op == 60 || op == 62 || op == 262 || op == 263 {
        r_advance(&mut *p);
        r_emit(&mut *p, "    addi sp, sp, -16\n    sd a0, 0(sp)\n");
        r_add(&mut *p);
        r_emit(&mut *p, "    mv a1, a0\n    ld a0, 0(sp)\n    addi sp, sp, 16\n");
        if op == 260 { r_emit(&mut *p, "    sub a0, a0, a1\n    seqz a0, a0\n"); }
        if op == 261 { r_emit(&mut *p, "    sub a0, a0, a1\n    snez a0, a0\n"); }
        if op == 60 { r_emit(&mut *p, "    slt a0, a0, a1\n"); }
        if op == 62 { r_emit(&mut *p, "    slt a0, a1, a0\n"); }
        if op == 262 { r_emit(&mut *p, "    slt a0, a1, a0\n    xori a0, a0, 1\n"); }
        if op == 263 { r_emit(&mut *p, "    slt a0, a0, a1\n    xori a0, a0, 1\n"); }
    }
    return 0;
}

fn r_add(p: &mut RvParser) -> i64 {
    r_mul(&mut *p);
    while p.tok == 43 || p.tok == 45 {
        let op: i64 = p.tok;
        r_advance(&mut *p);
        r_emit(&mut *p, "    addi sp, sp, -16\n    sd a0, 0(sp)\n");
        r_mul(&mut *p);
        r_emit(&mut *p, "    mv a1, a0\n    ld a0, 0(sp)\n    addi sp, sp, 16\n");
        if op == 43 {
            r_emit(&mut *p, "    add a0, a0, a1\n");
        } else {
            r_emit(&mut *p, "    sub a0, a0, a1\n");
        }
    }
    return 0;
}

fn r_mul(p: &mut RvParser) -> i64 {
    r_atom(&mut *p);
    while p.tok == 42 {
        r_advance(&mut *p);
        r_emit(&mut *p, "    addi sp, sp, -16\n    sd a0, 0(sp)\n");
        r_atom(&mut *p);
        r_emit(&mut *p, "    mv a1, a0\n    ld a0, 0(sp)\n    addi sp, sp, 16\n    mul a0, a0, a1\n");
    }
    return 0;
}

fn r_atom(p: &mut RvParser) -> i64 {
    if p.tok == 256 {
        let v: i64 = p.tok_val;
        r_advance(&mut *p);
        r_emit(&mut *p, "    li a0, ");
        r_emit_int(&mut *p, v);
        r_emit(&mut *p, "\n");
        return 0;
    }
    if p.tok == 40 {
        r_advance(&mut *p);
        r_expr(&mut *p);
        r_advance(&mut *p);
        return 0;
    }
    if p.tok == 45 {
        r_advance(&mut *p);
        r_atom(&mut *p);
        r_emit(&mut *p, "    neg a0, a0\n");
        return 0;
    }
    let start: i64 = p.tok_start;
    let len: i64 = p.tok_len;
    r_advance(&mut *p);
    let offset: i64 = r_var_offset(&mut *p, start, len);
    r_emit(&mut *p, "    ld a0, ");
    r_emit_int(&mut *p, 0 - offset);
    r_emit(&mut *p, "(s0)\n");
    return 0;
}

fn r_block(p: &mut RvParser) -> i64 {
    r_advance(&mut *p);
    while p.tok != 125 && p.tok != 0 {
        r_stmt(&mut *p);
    }
    r_advance(&mut *p);
    return 0;
}

fn r_stmt(p: &mut RvParser) -> i64 {
    if r_is_word(&mut *p, "let") {
        r_advance(&mut *p);
        if r_is_word(&mut *p, "mut") {
            r_advance(&mut *p);
        }
        let start: i64 = p.tok_start;
        let len: i64 = p.tok_len;
        r_advance(&mut *p);
        if p.tok == 58 {
            r_advance(&mut *p);
            r_advance(&mut *p);
        }
        r_advance(&mut *p);
        r_expr(&mut *p);
        let offset: i64 = (p.var_count + 1) * 8 + 16;
        unsafe {
            let e: *mut i64 = (p.vars_base + p.var_count * 24) as *mut i64;
            *e = start;
            let e2: *mut i64 = (p.vars_base + p.var_count * 24 + 8) as *mut i64;
            *e2 = len;
            let e3: *mut i64 = (p.vars_base + p.var_count * 24 + 16) as *mut i64;
            *e3 = offset;
        }
        p.var_count += 1;
        r_emit(&mut *p, "    sd a0, ");
        r_emit_int(&mut *p, 0 - offset);
        r_emit(&mut *p, "(s0)\n");
        r_advance(&mut *p);
        return 0;
    }
    if r_is_word(&mut *p, "return") {
        r_advance(&mut *p);
        r_expr(&mut *p);
        r_emit(&mut *p, "    ld ra, 264(sp)\n    ld s0, 256(sp)\n    addi sp, sp, 272\n    ret\n");
        r_advance(&mut *p);
        return 0;
    }
    if r_is_word(&mut *p, "if") {
        r_advance(&mut *p);
        r_expr(&mut *p);
        let else_label: i64 = p.label_counter;
        p.label_counter += 1;
        let end_label: i64 = p.label_counter;
        p.label_counter += 1;
        r_emit(&mut *p, "    beqz a0, .Lrv_");
        r_emit_int(&mut *p, else_label);
        r_emit(&mut *p, "\n");
        r_block(&mut *p);
        r_emit(&mut *p, "    j .Lrv_");
        r_emit_int(&mut *p, end_label);
        r_emit(&mut *p, "\n.Lrv_");
        r_emit_int(&mut *p, else_label);
        r_emit(&mut *p, ":\n");
        if r_is_word(&mut *p, "else") {
            r_advance(&mut *p);
            r_block(&mut *p);
        }
        r_emit(&mut *p, ".Lrv_");
        r_emit_int(&mut *p, end_label);
        r_emit(&mut *p, ":\n");
        return 0;
    }
    if r_is_word(&mut *p, "while") {
        r_advance(&mut *p);
        let top: i64 = p.label_counter;
        p.label_counter += 1;
        let end: i64 = p.label_counter;
        p.label_counter += 1;
        r_emit(&mut *p, ".Lrv_");
        r_emit_int(&mut *p, top);
        r_emit(&mut *p, ":\n");
        r_expr(&mut *p);
        r_emit(&mut *p, "    beqz a0, .Lrv_");
        r_emit_int(&mut *p, end);
        r_emit(&mut *p, "\n");
        r_block(&mut *p);
        r_emit(&mut *p, "    j .Lrv_");
        r_emit_int(&mut *p, top);
        r_emit(&mut *p, "\n.Lrv_");
        r_emit_int(&mut *p, end);
        r_emit(&mut *p, ":\n");
        return 0;
    }
    // assignment: name = expr; / name += expr;
    let start: i64 = p.tok_start;
    let len: i64 = p.tok_len;
    r_advance(&mut *p);
    let op: i64 = p.tok;
    r_advance(&mut *p);
    r_expr(&mut *p);
    let offset: i64 = r_var_offset(&mut *p, start, len);
    if op == 266 {
        r_emit(&mut *p, "    ld a1, ");
        r_emit_int(&mut *p, 0 - offset);
        r_emit(&mut *p, "(s0)\n    add a0, a1, a0\n");
    }
    r_emit(&mut *p, "    sd a0, ");
    r_emit_int(&mut *p, 0 - offset);
    r_emit(&mut *p, "(s0)\n");
    r_advance(&mut *p);
    return 0;
}

fn main(argc: i64, argv: *mut i64) -> i64 {
    if argc < 2 {
        write_str("usage: pirbac-riscv <file.pir>\n");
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
        let mut p: RvParser = RvParser {
            lx_base: src as i64, lx_len: n, lx_pos: 0,
            tok: 0, tok_val: 0, tok_start: 0, tok_len: 0,
            out_base: out as i64, out_len: 0, out_cap: 1048576,
            label_counter: 0, var_count: 0, vars_base: vars as i64,
        };
        r_advance(&mut p);
        r_emit(&mut p, ".text\n.global _start\n_start:\n    call main\n    li a7, 93\n    ecall\n.global main\nmain:\n    addi sp, sp, -272\n    sd ra, 264(sp)\n    sd s0, 256(sp)\n    addi s0, sp, 272\n");
        // skip: fn main ( ) -> i64
        while p.tok != 123 && p.tok != 0 {
            r_advance(&mut p);
        }
        r_block(&mut p);
        r_emit(&mut p, "    li a0, 0\n    ld ra, 264(sp)\n    ld s0, 256(sp)\n    addi sp, sp, 272\n    ret\n");
        syscall(1, 1, out as i64, p.out_len);
        return 0;
    }
}
