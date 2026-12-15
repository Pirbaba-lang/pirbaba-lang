mod ../../std/box;

fn main() -> i64 {
    let mut b: Box = Box { ptr: 0 };
    if !box_new(&mut b, 42) {
        return 1;
    }
    defer box_free(&mut b);
    return box_get(&b);
}
