// Control flow and mutation: sum the even numbers from 1 to 10,
// skipping odds with continue and stopping early with break.
// 2 + 4 + 6 + 8 + 10 + 12 == 42 (the loop breaks after 12).
fn main() -> i64 {
    let mut total: i64 = 0;
    let mut i: i64 = 0;

    loop {
        i += 1;
        if i % 2 == 1 {
            continue;
        }
        total += i;
        if i >= 12 {
            break;
        }
    }

    if total == 42 && true {
        return total;
    } else {
        return 0;
    }
}
