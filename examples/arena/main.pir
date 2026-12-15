// Arena allocator from std/alloc.pir: mmap-backed bump allocation,
// written in Pirba itself.  No GC, no libc.
mod ../../std/alloc;

fn main() -> i64 {
    let mut a: Arena = Arena { base: 0, cap: 0, used: 0 };
    if !arena_init(&mut a, 65536) {
        return 1;
    }
    let p: *mut i64 = arena_alloc(&mut a, 16);
    let q: *mut i64 = arena_alloc(&mut a, 16);
    unsafe {
        *p = 40;
        *q = 2;
        let total: i64 = *p + *q;
        if arena_remaining(&a) == 65536 - 32 {
            arena_reset(&mut a);
            if arena_remaining(&a) == 65536 {
                return total;
            }
        }
    }
    return 0;
}
