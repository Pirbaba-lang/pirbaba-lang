// stage1/ferroc1.f -- the Ferrum compiler written in Ferrum
// (stage 1).  Reads a .f file, writes assembly to stdout.
// Compiled by stage 0 (asm/ferroc.s); grows toward self-hosting.
mod ../std/io;
mod ../std/alloc;
mod lexer;
mod codegen;
mod parser;

fn main(argc: i64, argv: *mut i64) -> i64 {
    if argc < 2 {
        write_str("usage: ferroc1 <file.f>\n");
        return 1;
    }
    let mut arena: Arena = Arena { base: 0, cap: 0, used: 0 };
    let ok: bool = arena_init(&mut arena, 4194304);
    if !ok {
        return 1;
    }
    let src: *mut i64 = arena_alloc(&mut arena, 262144);
    let out: *mut i64 = arena_alloc(&mut arena, 1048576);
    let vars: *mut i64 = arena_alloc(&mut arena, 65536);
    unsafe {
        let path: i64 = argv[1];
        let fd: i64 = syscall(2, path, 0, 0);
        if fd < 0 {
            write_str("cannot open file\n");
            return 1;
        }
        let n: i64 = syscall(0, fd, src as i64, 262144);
        if n < 0 {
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
        };
        let failed: i64 = parse_program1(&mut p);
        if failed != 0 {
            write_str("error: parse failed\n");
            return 1;
        }
        syscall(1, 1, out as i64, p.out_len);
        return 0;
    }
}
