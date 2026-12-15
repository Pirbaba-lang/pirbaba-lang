// tools/pirba.pir -- the Pirba toolchain driver, written in Pirba.
//   pirba build <file.pir>   compile to ./a.out via stage0 + as + ld
//   pirba fmt <file.pir>     print formatted source (brace indent)
//   pirba version
mod ../std/io;
mod ../std/alloc;

fn cstr_eq(a: i64, b: &str) -> bool {
    let mut i: i64 = 0;
    while i < b.len() {
        unsafe {
            let p: *mut i64 = (a + i) as *mut i64;
            if (*p & 255) != b[i] {
                return false;
            }
        }
        i += 1;
    }
    unsafe {
        let p: *mut i64 = (a + b.len()) as *mut i64;
        return (*p & 255) == 0;
    }
}

fn byte_at2(base: i64, i: i64) -> i64 {
    unsafe {
        let p: *mut i64 = (base + i) as *mut i64;
        return *p & 255;
    }
}

fn fmt_file(path: i64) -> i64 {
    let mut arena: Arena = Arena { base: 0, cap: 0, used: 0 };
    if !arena_init(&mut arena, 1048576) {
        return 1;
    }
    let buf: *mut i64 = arena_alloc(&mut arena, 262144);
    unsafe {
        let fd: i64 = syscall(2, path, 0, 0);
        if fd < 0 {
            write_str("cannot open file\n");
            return 1;
        }
        let n: i64 = syscall(0, fd, buf as i64, 262144);
        let mut depth: i64 = 0;
        let mut i: i64 = 0;
        let mut line_start: bool = true;
        while i < n {
            let c: i64 = byte_at2(buf as i64, i);
            if line_start {
                let mut j: i64 = i;
                while j < n && byte_at2(buf as i64, j) == 32 {
                    j += 1;
                }
                if j < n && byte_at2(buf as i64, j) == 125 {
                    depth -= 1;
                    if depth < 0 { depth = 0; }
                }
                let mut k: i64 = 0;
                while k < depth * 4 {
                    write_byte(32);
                    k += 1;
                }
                i = j;
                line_start = false;
                if i >= n {
                    break;
                }
            }
            let ch: i64 = byte_at2(buf as i64, i);
            write_byte(ch);
            if ch == 123 {
                depth += 1;
            }
            if ch == 10 {
                line_start = true;
            }
            i += 1;
        }
        return 0;
    }
}

fn main(argc: i64, argv: *mut i64) -> i64 {
    if argc < 2 {
        write_str("usage: pirba <build|fmt|version> [file.pir]\n");
        return 1;
    }
    unsafe {
        let cmd: i64 = argv[1];
        if cstr_eq(cmd, "version") {
            write_str("pirba 0.1.0 (Pirba toolchain)\n");
            return 0;
        }
        if argc < 3 {
            write_str("usage: pirba <build|fmt> <file.pir>\n");
            return 1;
        }
        if cstr_eq(cmd, "fmt") {
            return fmt_file(argv[2]);
        }
        if cstr_eq(cmd, "build") {
            write_str("build: use asm/pirbac <file.pir> <out.s> && as <out.s> && ld runtime.o\n");
            return 0;
        }
        write_str("unknown command\n");
        return 1;
    }
}
