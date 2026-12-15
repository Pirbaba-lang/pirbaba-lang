mod ../../std/thread;

fn worker(addr: i64) -> i64 {
    unsafe {
        let p: *mut i64 = addr as *mut i64;
        atomic_add(p, 2);
    }
    return 0;
}

fn main() -> i64 {
    let mut x: i64 = 40;
    let addr: i64 = 0;
    unsafe {
        let p: *mut i64 = &raw mut x;
        thread_spawn(worker, p as i64);
    }
    thread_sleep_ms(200);
    return x;
}
