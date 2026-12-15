mod ../../std/channel;

fn sender(arg: i64) -> i64 {
    unsafe {
        let base: *mut i64 = arg as *mut i64;
        channel_send(base, 42);
        return 0;
    }
}

fn main() -> i64 {
    let mut ch: [i64; 2] = [0, 0];
    unsafe {
        let p: *mut i64 = &raw mut ch[0];
        thread_spawn(sender, p as i64);
        let v: i64 = channel_recv(p);
        return v;
    }
}
