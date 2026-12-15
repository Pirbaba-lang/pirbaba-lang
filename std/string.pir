// std/string.pir -- owned growable string, written in Pirba.
// Include with:  mod ../../std/string;

struct String {
    ptr: i64,
    len: i64,
    cap: i64,
}

fn string_new(s: &mut String) -> bool {
    unsafe {
        let p: i64 = syscall6(9, 0, 4096, 3, 34, 0 - 1, 0);
        if p < 0 && p > 0 - 4096 {
            return false;
        }
        s.ptr = p;
        s.len = 0;
        s.cap = 4096;
        return true;
    }
}

fn string_push(s: &mut String, text: &str) -> bool {
    if s.len + text.len() > s.cap {
        return false;
    }
    let mut i: i64 = 0;
    while i < text.len() {
        unsafe {
            let p: *mut i64 = (s.ptr + s.len + i) as *mut i64;
            *p = (*p & (0 - 256)) | text[i];
        }
        i += 1;
    }
    s.len += text.len();
    return true;
}

fn string_free(s: &mut String) -> i64 {
    unsafe {
        syscall(11, s.ptr, s.cap, 0);
    }
    s.ptr = 0;
    s.len = 0;
    s.cap = 0;
    return 0;
}
