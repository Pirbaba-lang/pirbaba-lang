// stage1/pirbac1.pir -- the Pirba compiler written in Pirba
// (stage 1).  Reads a .pir file, writes assembly to stdout.
// Compiled by stage 0 (asm/pirbac.s); grows toward self-hosting.
mod ../std/io;
mod ../std/alloc;
mod lexer;
mod codegen;
mod parser;

fn byte_at(base: i64, i: i64) -> i64 {
    unsafe {
        let p: *mut i64 = (base + i) as *mut i64;
        return *p & 255;
    }
}

fn byte_put(base: i64, i: i64, b: i64) -> i64 {
    unsafe {
        let p: *mut i64 = (base + i) as *mut i64;
        *p = (*p & (0 - 256)) | (b & 255);
    }
    return 0;
}

// Expand `mod name;` lines (include-style, like stage 0).
// Returns new length, or -1 on error.  Ping-pongs src <-> exp.
fn expand_mods(src: i64, src_len: i64, exp: i64, path: i64) -> i64 {
    let mut cur: i64 = src;
    let mut cur_len: i64 = src_len;
    let mut dst: i64 = exp;
    let mut pass: i64 = 0;
    while pass < 8 {
        let mut out_len: i64 = 0;
        let mut expanded: bool = false;
        let mut i: i64 = 0;
        while i < cur_len {
            let mut line_end: i64 = i;
            while line_end < cur_len && byte_at(cur, line_end) != 10 {
                line_end += 1;
            }
            let mut j: i64 = i;
            while j < line_end && (byte_at(cur, j) == 32 || byte_at(cur, j) == 9) {
                j += 1;
            }
            let is_mod: bool = j + 4 <= line_end
                && byte_at(cur, j) == 109 && byte_at(cur, j + 1) == 111
                && byte_at(cur, j + 2) == 100 && byte_at(cur, j + 3) == 32;
            if is_mod {
                expanded = true;
                let mut name_start: i64 = j + 4;
                while name_start < line_end && byte_at(cur, name_start) == 32 {
                    name_start += 1;
                }
                let mut name_end: i64 = name_start;
                while name_end < line_end && byte_at(cur, name_end) != 59
                    && byte_at(cur, name_end) != 32 {
                    name_end += 1;
                }
                // Build path: dir of input + name + ".pir" into exp tail.
                let path_buf: i64 = exp + 900000;
                let mut plen: i64 = 0;
                let mut last_slash: i64 = 0 - 1;
                let mut k: i64 = 0;
                while byte_at(path, k) != 0 {
                    if byte_at(path, k) == 47 {
                        last_slash = k;
                    }
                    k += 1;
                }
                let mut d: i64 = 0;
                while d <= last_slash {
                    byte_put(path_buf, plen, byte_at(path, d));
                    plen += 1;
                    d += 1;
                }
                let mut m: i64 = name_start;
                while m < name_end {
                    byte_put(path_buf, plen, byte_at(cur, m));
                    plen += 1;
                    m += 1;
                }
                byte_put(path_buf, plen, 46);
                byte_put(path_buf, plen + 1, 112);
                byte_put(path_buf, plen + 2, 105);
                byte_put(path_buf, plen + 3, 114);
                byte_put(path_buf, plen + 4, 0);
                unsafe {
                    let fd: i64 = syscall(2, path_buf, 0, 0);
                    if fd < 0 {
                        return 0 - 1;
                    }
                    let n: i64 = syscall(0, fd, dst + out_len, 262144);
                    if n < 0 {
                        return 0 - 1;
                    }
                    out_len += n;
                    syscall(3, fd, 0, 0);
                }
                byte_put(dst, out_len, 10);
                out_len += 1;
            } else {
                let mut c: i64 = i;
                while c < line_end {
                    byte_put(dst, out_len, byte_at(cur, c));
                    out_len += 1;
                    c += 1;
                }
                byte_put(dst, out_len, 10);
                out_len += 1;
            }
            i = line_end + 1;
        }
        if !expanded {
            if cur != src {
                let mut c: i64 = 0;
                while c < cur_len {
                    byte_put(src, c, byte_at(cur, c));
                    c += 1;
                }
            }
            return cur_len;
        }
        let tmp: i64 = cur;
        cur = dst;
        dst = tmp;
        cur_len = out_len;
        pass += 1;
    }
    return 0 - 1;
}

// Peephole optimizer: remove push/pop pairs of the same register
// and mov %rax, %rax.  Returns the new length.
fn match_at(base: i64, pos: i64, pat: &str) -> bool {
    let mut i: i64 = 0;
    while i < pat.len() {
        if byte_at(base, pos + i) != pat[i] {
            return false;
        }
        i += 1;
    }
    return true;
}

fn peephole(base: i64, len: i64) -> i64 {
    let mut read: i64 = 0;
    let mut write: i64 = 0;
    while read < len {
        let mut skip: i64 = 0;
        if match_at(base, read, "    push %rax\n    pop %rax\n") { skip = 27; }
        if match_at(base, read, "    push %rcx\n    pop %rcx\n") { skip = 27; }
        if match_at(base, read, "    push %rdx\n    pop %rdx\n") { skip = 27; }
        if match_at(base, read, "    mov %rax, %rax\n") { skip = 19; }
        if match_at(base, read, "    mov %rcx, %rcx\n") { skip = 19; }
        if skip > 0 {
            read += skip;
        } else {
            byte_put(base, write, byte_at(base, read));
            write += 1;
            read += 1;
        }
    }
    return write;
}

fn main(argc: i64, argv: *mut i64) -> i64 {
    if argc < 2 {
        write_str("usage: pirbac1 <file.pir>\n");
        return 1;
    }
    let mut arena: Arena = Arena { base: 0, cap: 0, used: 0 };
    let ok: bool = arena_init(&mut arena, 8388608);
    if !ok {
        return 1;
    }
    let src: *mut i64 = arena_alloc(&mut arena, 1048576);
    let exp: *mut i64 = arena_alloc(&mut arena, 1048576);
    let out: *mut i64 = arena_alloc(&mut arena, 1048576);
    let vars: *mut i64 = arena_alloc(&mut arena, 131072);
    unsafe {
        let path: i64 = argv[1];
        let fd: i64 = syscall(2, path, 0, 0);
        if fd < 0 {
            write_str("cannot open file\n");
            return 1;
        }
        let raw_n: i64 = syscall(0, fd, src as i64, 1048576);
        if raw_n < 0 {
            return 1;
        }
        let n: i64 = expand_mods(src as i64, raw_n, exp as i64, path);
        if n < 0 {
            write_str("cannot open module\n");
            return 1;
        }
        let mut p: Parser = Parser {
            lx_base: src as i64,
            lx_len: n,
            lx_pos: 0,
            tok: 0,
            tok_val: 0,
            tok_start: 0,
            tok_len: 0,
            out_base: out as i64,
            out_len: 0,
            out_cap: 1048576,
            failed: 0,
            vars_base: vars as i64,
            var_count: 0,
            frame_slots: 0,
            label_counter: 0,
            depth: 0,
            type_kind: 0,
            type_aux: 0,
            loop_top: 0,
            loop_end: 0,
            struct_count: 0,
            str_count: 0,
            enum_count: 0,
            const_count: 0,
            defer_count: 0,
            impl_start: 0,
            impl_len: 0,
        };
        let failed: i64 = parse_program1(&mut p);
        if failed != 0 {
            write_str("error: parse failed\n");
            return 1;
        }
        let opt_len: i64 = peephole(out as i64, p.out_len);
        syscall(1, 1, out as i64, opt_len);
        return 0;
    }
}
