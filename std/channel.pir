// std/channel.pir -- mutex + single-slot channel, written in Pirba.
// Built on atomic_cas (lock cmpxchg) and atomic_add.
// A channel is two i64 cells: [value, full]; pass &raw mut ch.
mod ../../std/thread;

fn mutex_lock(p: *mut i64) -> i64 {
    unsafe {
        while atomic_cas(p, 0, 1) == 0 {
            thread_sleep_ms(1);
        }
        return 0;
    }
}

fn mutex_unlock(p: *mut i64) -> i64 {
    unsafe {
        atomic_add(p, 0 - 1);
        return 0;
    }
}

fn channel_send(base: *mut i64, v: i64) -> i64 {
    unsafe {
        let fp: *mut i64 = (base as i64 + 8) as *mut i64;
        while atomic_cas(fp, 0, 2) == 0 {
            thread_sleep_ms(1);
        }
        *base = v;
        atomic_add(fp, 0 - 1);
        return 0;
    }
}

fn channel_recv(base: *mut i64) -> i64 {
    unsafe {
        let fp: *mut i64 = (base as i64 + 8) as *mut i64;
        while atomic_cas(fp, 1, 0) == 0 {
            thread_sleep_ms(1);
        }
        return *base;
    }
}
