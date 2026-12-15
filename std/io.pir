// std/io.pir -- output helpers written in Pirba (syscalls, no libc).
// Include with:  mod ../../std/io;   (path relative to input)

fn write_str(s: &str) -> i64 {
    unsafe {
        return syscall(1, 1, (s as *i64) as i64, s.len());
    }
}

fn write_byte(b: i64) -> i64 {
    let mut buf: [i64; 1] = [0; 1];
    buf[0] = b;
    unsafe {
        let p: *mut i64 = &raw mut buf[0];
        return syscall(1, 1, p as i64, 1);
    }
}

// Print a signed decimal integer (no newline).
fn print_int(n: i64) -> i64 {
    if n < 0 {
        write_byte(45);
        return print_int(0 - n);
    }
    if n >= 10 {
        print_int(n / 10);
    }
    write_byte(48 + n % 10);
    return 0;
}

fn print_newline() -> i64 {
    write_byte(10);
    return 0;
}
