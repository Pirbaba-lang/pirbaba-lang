// Bounds-checked arrays: every index is checked at runtime and
// panics (message + exit 1) instead of reading/writing out of bounds.
fn main() -> i64 {
    let mut scores: [i64; 4] = [10, 20, 5, 7];
    let zeros: [i64; 3] = [0; 3];

    scores[2] += zeros.len();   // 5 + 3 = 8

    let mut total: i64 = 0;
    let mut i: i64 = 0;
    while i < scores.len() {
        total += scores[i];
        i += 1;
    }

    // 10 + 20 + 8 + 7 = 45; answer 42 when the sum is right.
    if total == 45 {
        return 42;
    } else {
        return 0;
    }
}
