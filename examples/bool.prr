// bool is its own type: true/false, comparisons and &&/||/! produce
// it, conditions require it, and converting to i64 is explicit.
fn is_big(n: i64) -> bool {
    return n > 10;
}

fn main() -> i64 {
    let ready: bool = is_big(42) && !false;
    let mut done: bool = false;
    done = ready == true;
    if done {
        return 40 + (ready as i64) + (done as i64);
    }
    return 0;
}
