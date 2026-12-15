// Distinct integer types: u8 (0..=255) and usize (pointer-sized,
// never negative).  Literals coerce with a range check; mixing
// kinds needs an explicit `as` cast.  Overflow traps.
fn add_byte(b: u8) -> u8 {
    return b + 1;
}

fn main() -> i64 {
    let b: u8 = 200;
    let n: usize = 40;
    let c: u8 = add_byte(b);
    if c == 201 && n + 2 == 42 && (300 as u8) == 44 {
        return (c as i64) - 159;
    }
    return 0;
}
