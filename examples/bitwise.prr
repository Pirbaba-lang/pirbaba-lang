// Bitwise operators and shifts: & | ^ ~ << >>, binary literals.
// Flags are the classic use: one number, many on/off switches.
fn main() -> i64 {
    let flags: i64 = 0b1010;          // switches 2 and 4 on
    let both: i64 = flags & 0b1100;   // keep only switch 4 -> 8
    let more: i64 = both | 0b0010;    // turn switch 2 on  -> 10
    let flipped: i64 = more ^ 0b1111; // flip low switches -> 5
    let shifted: i64 = flipped << 3;  // 5 * 8 = 40
    return shifted + (64 >> 5);       // 40 + 2 = 42
}
