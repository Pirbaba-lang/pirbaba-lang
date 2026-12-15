// References, slices and the borrow checker.
//
// A slice is a borrowed view into an array: &[i64] can read,
// &mut [i64] can write, and the borrow checker proves at compile
// time that they never alias in a conflicting way.  No garbage
// collector, no copies -- just a pointer and a length.

fn sum(s: &[i64]) -> i64 {
    let mut total: i64 = 0;
    let mut i: i64 = 0;
    while i < s.len() {
        total += s[i];          // bounds-checked, like arrays
        i += 1;
    }
    return total;
}

fn fill(s: &mut [i64], value: i64) -> i64 {
    let mut i: i64 = 0;
    while i < s.len() {
        s[i] = value;
        i += 1;
    }
    return s.len();
}

fn bump(r: &mut i64) -> i64 {
    *r += 1;
    return *r;
}

fn main() -> i64 {
    let mut a: [i64; 4] = [0, 0, 0, 0];

    // Borrow only the middle of the array, mutably.
    let filled: i64 = fill(&mut a[1..3], 20);

    // Borrow one element mutably, twice.  Each temporary borrow
    // ends when the call returns, so the array is usable again.
    let first: i64 = bump(&mut a[3]);
    let second: i64 = bump(&mut a[3]);

    // Now borrow the whole array shared and read through the slice.
    // 20 + 20 + 2 = 42.
    return sum(&a) + filled + first + second - 5;
}
