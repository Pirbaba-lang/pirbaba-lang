// std/box.pir -- heap box for one i64, written in Pirba.
// Include with:  mod ../../std/box;  Pair with defer box_free.

struct Box {
    ptr: i64,
}

fn box_new(b: &mut Box, value: i64) -> bool {
    unsafe {
        let p: i64 = syscall6(9, 0, 4096, 3, 34, 0 - 1, 0);
        if p < 0 && p > 0 - 4096 {
            return false;
        }
        b.ptr = p;
        let cell: *mut i64 = p as *mut i64;
        *cell = value;
        return true;
    }
}

fn box_get(b: &Box) -> i64 {
    unsafe {
        let addr: i64 = b.ptr;
        let cell: *mut i64 = addr as *mut i64;
        return *cell;
    }
}

fn box_free(b: &mut Box) -> i64 {
    unsafe {
        syscall(11, b.ptr, 4096, 0);
    }
    b.ptr = 0;
    return 0;
}
