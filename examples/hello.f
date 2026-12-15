// Talking to the kernel directly: string literals, the syscall
// intrinsic (unsafe) and Ferrum-written wrappers.  No libc.
fn print(s: &str) -> i64 {
    unsafe {
        return syscall(1, 1, (s as *i64) as i64, s.len());
    }
}

fn main() -> i64 {
    let n: i64 = print("Hi Ferrum!\n");
    if n == 11 {
        return 42;
    }
    return 0;
}
