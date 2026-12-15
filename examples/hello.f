// Talking to the kernel directly: the syscall intrinsic (unsafe)
// plus Ferrum-written wrappers.  No libc anywhere.
fn write(fd: i64, buf: *i64, len: i64) -> i64 {
    unsafe {
        return syscall(1, fd, buf as i64, len);
    }
}

fn main() -> i64 {
    // "Hi Ferrum!\n" packed little-endian into two i64 cells.
    let msg: [i64; 2] = [0x7572726546206948, 0x0a216d];
    let n: i64 = write(1, &raw msg, 11);
    if n == 11 {
        return 42;
    }
    return 0;
}
