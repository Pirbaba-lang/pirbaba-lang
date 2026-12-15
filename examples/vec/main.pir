mod ../../std/vec;

fn main() -> i64 {
    let mut v: Vec = Vec { ptr: 0, len: 0, cap: 0 };
    if !vec_new(&mut v) {
        return 1;
    }
    let mut i: i64 = 0;
    while i < 10 {
        vec_push(&mut v, i);
        i += 1;
    }
    let mut total: i64 = 0;
    let mut j: i64 = 0;
    while j < v.len {
        total += vec_get(&v, j);
        j += 1;
    }
    vec_free(&mut v);
    if total == 45 {
        return 42;
    }
    return total;
}
