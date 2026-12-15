// Driver: tokenize a file with the Ferrum-written lexer and
// print the token count.  Usage: lex_main <file>
mod ../std/io;
mod ../std/alloc;
mod lexer;

fn main(argc: i64, argv: *mut i64) -> i64 {
    if argc < 2 {
        write_str("usage: lex_main <file>\n");
        return 1;
    }
    let mut arena: Arena = Arena { base: 0, cap: 0, used: 0 };
    let ok: bool = arena_init(&mut arena, 1048576);
    if !ok {
        return 1;
    }
    let buf: *mut i64 = arena_alloc(&mut arena, 262144);
    unsafe {
        let path: i64 = argv[1];
        let fd: i64 = syscall(2, path, 0, 0);
        if fd < 0 {
            write_str("cannot open file\n");
            return 1;
        }
        let n: i64 = syscall(0, fd, buf as i64, 262144);
        if n < 0 {
            return 1;
        }
        let mut lx: Lexer = Lexer {
            base: buf as i64,
            len: n,
            pos: 0,
            tok_val: 0,
            tok_start: 0,
            tok_len: 0,
        };
        let mut count: i64 = 0;
        loop {
            let kind: i64 = lx_next(&mut lx);
            if kind == 0 {
                break;
            }
            count += 1;
        }
        print_int(count);
        print_newline();
        return 0;
    }
}
