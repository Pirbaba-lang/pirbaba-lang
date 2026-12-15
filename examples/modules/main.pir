// Include-style modules: `mod util;` splices util.pir (beside this
// file) into the program before compilation.
mod util;

fn main() -> i64 {
    return answer() + 2;
}
