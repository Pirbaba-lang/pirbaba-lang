// Structs, enums, and match: the shapes a compiler is built from.
// A struct groups named fields; an enum is one of several variants;
// match must handle every variant (the compiler checks).
struct Point { x: i64, y: i64 }

enum Shape { Circle(i64), Square(i64), Empty }

// The Option pattern: no null, absence is a value you must handle.
enum Option { Some(i64), None }

fn sum_point(p: &Point) -> i64 {
    return p.x + p.y;
}

fn bump(p: &mut Point) -> i64 {
    p.x += 1;
    return p.x;
}

fn area(s: Shape) -> i64 {
    return match s {
        Shape::Circle(r) => r * 3,
        Shape::Square(side) => side * side,
        Shape::Empty => 0,
    };
}

fn unwrap_or(o: Option, fallback: i64) -> i64 {
    return match o {
        Option::Some(v) => v,
        Option::None => fallback,
    };
}

fn main() -> i64 {
    let mut p: Point = Point { y: 20, x: 10 };
    let a: i64 = sum_point(&p);        // 30
    let b: i64 = bump(&mut p);         // 11, p.x is now 11
    let c: i64 = area(Shape::Circle(4)); // 12
    let d: i64 = unwrap_or(Option::None, 1); // 1
    // 30 + 11 + 12 + 1 - 12 = 42
    return a + b + c + d - 12;
}
