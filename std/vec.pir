// std/vec.pir -- growable vector of i64, written in Pirba.
// Explicit ownership: vec_free releases the buffer (drop).
// Include with:  mod ../../std/vec;

struct Vec {
    ptr: i64,
    len: i64,
    cap: i64,
}

fn vec_new(v: &mut Vec) -> bool {
    unsafe {
        let p: i64 = syscall6(9, 0, 4096, 3, 34, 0 - 1, 0);
        if p < 0 && p > 0 - 4096 {
            return false;
        }
        v.ptr = p;
        v.len = 0;
        v.cap = 512;
        return true;
    }
}

fn vec_push(v: &mut Vec, value: i64) -> bool {
    if v.len >= v.cap {
        return false;
    }
    unsafe {
        let p: *mut i64 = (v.ptr + v.len * 8) as *mut i64;
        *p = value;
    }
    v.len += 1;
    return true;
}

fn vec_get(v: &Vec, i: i64) -> i64 {
    if i < 0 || i >= v.len {
        return 0;
    }
    unsafe {
        let p: *mut i64 = (v.ptr + i * 8) as *mut i64;
        return *p;
    }
}

fn vec_free(v: &mut Vec) -> i64 {
    unsafe {
        syscall(11, v.ptr, v.cap * 8, 0);
    }
    v.ptr = 0;
    v.len = 0;
    v.cap = 0;
    return 0;
}
