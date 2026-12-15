// std/alloc.pir -- bump (arena) allocator, written in Pirba.
//
// The roadmap's allocation model: no GC, no hidden allocator.
// An arena owns one mmap'd region; allocation bumps a cursor,
// freeing is resetting the cursor (or dropping the whole arena).
// The stage-1 compiler will allocate its AST/IR from arenas with
// index handles instead of pointers.
//
// Include with:  mod ../../std/alloc;   (path relative to input)

struct Arena {
    base: i64,
    cap: i64,
    used: i64,
}

// Map `cap` bytes.  Returns false on failure (arena left empty).
fn arena_init(a: &mut Arena, cap: i64) -> bool {
    unsafe {
        // mmap(NULL, cap, PROT_READ|PROT_WRITE=3,
        //      MAP_PRIVATE|MAP_ANONYMOUS=0x22, -1, 0)
        let p: i64 = syscall6(9, 0, cap, 3, 34, 0 - 1, 0);
        if p < 0 && p > 0 - 4096 {
            a.base = 0;
            a.cap = 0;
            a.used = 0;
            return false;
        }
        a.base = p;
        a.cap = cap;
        a.used = 0;
        return true;
    }
}

// Bump-allocate `n` bytes, 8-byte aligned.  Null (0) when full.
fn arena_alloc(a: &mut Arena, n: i64) -> *mut i64 {
    let aligned: i64 = (n + 7) & (0 - 8);
    if a.used + aligned > a.cap {
        unsafe {
            return 0 as *mut i64;
        }
    }
    let offset: i64 = a.used;
    a.used += aligned;
    unsafe {
        return (a.base + offset) as *mut i64;
    }
}

// Free everything at once: the cursor goes back to zero.
fn arena_reset(a: &mut Arena) -> i64 {
    a.used = 0;
    return 0;
}

// How many bytes are still available.
fn arena_remaining(a: &Arena) -> i64 {
    return a.cap - a.used;
}
