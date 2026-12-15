// stage1/codegen.pir -- output buffer for emitted assembly text.

struct Out {
    base: i64,
    len: i64,
    cap: i64,
}

fn out_byte(o: &mut Out, b: i64) -> i64 {
    if o.len < o.cap {
        unsafe {
            let p: *mut i64 = (o.base + o.len) as *mut i64;
            *p = (*p & (0 - 256)) | (b & 255);
        }
        o.len += 1;
    }
    return 0;
}

fn out_str(o: &mut Out, s: &str) -> i64 {
    let mut i: i64 = 0;
    while i < s.len() {
        out_byte(&mut *o, s[i]);
        i += 1;
    }
    return 0;
}

fn out_int(o: &mut Out, n: i64) -> i64 {
    if n < 0 {
        out_byte(&mut *o, 45);
        return out_int(&mut *o, 0 - n);
    }
    if n >= 10 {
        out_int(&mut *o, n / 10);
    }
    out_byte(&mut *o, 48 + n % 10);
    return 0;
}
