// std/thread.pir -- OS threads via clone(2), written in Pirba.
// Include with:  mod ../../std/thread;
// spawn(fn_addr, arg): fn_addr is a function address as i64
// (take it with &raw on... no -- pass via a wrapper, see example).

fn thread_spawn(fn_addr: i64, arg: i64) -> i64 {
    unsafe {
        let stack: i64 = syscall6(9, 0, 1048576, 3, 34, 0 - 1, 0);
        if stack < 0 && stack > 0 - 4096 {
            return 0 - 1;
        }
        // CLONE_VM|CLONE_FS|CLONE_FILES|CLONE_SIGHAND|CLONE_THREAD
        let flags: i64 = 69376;
        let mut started: i64 = 0;
        let started_ptr: *mut i64 = &raw mut started;
        let tid: i64 = syscall6(56, flags, stack + 1048576, 0, 0, 0, 0);
        if tid == 0 {
            let f: i64 = fn_addr;
            let a: i64 = arg;
            atomic_add(started_ptr, 1);
            call_ptr(f, a);
            syscall(60, 0, 0, 0);
        }
        while started == 0 {
        }
        // Give the child time to load fn/arg from the shared frame
        // before this frame is reused by the parent's next call.
        thread_sleep_ms(5);
        return tid;
    }
}

fn thread_sleep_ms(ms: i64) -> i64 {
    let mut ts: [i64; 2] = [0, 0];
    ts[0] = ms / 1000;
    ts[1] = (ms % 1000) * 1000000;
    unsafe {
        let p: *mut i64 = &raw mut ts[0];
        return syscall(35, p as i64, 0, 0);
    }
}
