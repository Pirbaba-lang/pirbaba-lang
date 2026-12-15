// Functions calling functions: a helper with arguments,
// called from main. 19 + 23 == 42.
fn add(a: i64, b: i64) -> i64 {
    return a + b;
}

fn main() -> i64 {
    return add(19, 23);
}
