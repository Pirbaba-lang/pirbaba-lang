# Pirbaba core std

`use std;` / `byabohar std;` / `ব্যবহার std;` — or one module:
`use vec;`, `use std::vec;`, `mod vec;` (same splice, deduped, cycle-safe).
Search: input dir, input dir/std, cwd/std, input dir/../std.

Every public name exists in English, Bangla script and Banglish 1:1:1
(e.g. `Vec`/`ভেক্টর`/`vektor`, `vec_push`/`ভেক্টর_ঢোকাও`/`vektor_dhokao`,
`println`/`ছাপাও_লাইন`/`chhapao_line`).

| Module | Types | Functions |
|---|---|---|
| alloc | — | std_alloc, std_free, std_extend (bump arena over brk, in-place brk-top grow) |
| io | — | print, println, print_i64, println_i64, eprint, eprintln |
| vec | Vec | vec_init/push/get/at/set/len/pop/clear/free (at = bounds-trap, exit 101 OOB) |
| string | String | string_init/push_str/push_byte/len/byte/eq_str/clear/free, print_string, println_string |
| map | Map | map_init/put/get/contains/remove/len/free |
| box | Box | box_init/get/set/free |
| file | — | file_write, file_read, file_exists, file_remove |
| thread | Thread, Atomic, Mutex, Channel | thread_spawn (compiler form), thread_join/detach/yield/sleep_ms, atomic_init/get/set/fetch_add/fetch_sub/compare_exchange/swap_value/free, mutex_init/lock/try_lock/unlock/free, channel_init/send/recv/close/len/free |

Init pattern (no struct return yet):
`let mut v: Vec = Vec { data: 0, n: 0, cap: 0 }; vec_init(&mut v);`

Honest limits: Vec/Map/Box hold i64, String holds bytes (not generic yet —
generic composite params are not in the language); Map is open-addressing hash;
allocator is a bump arena: vec/string grow extends in place when the block is the brk top (std_extend), otherwise alloc+copy; free and non-top grow leak old memory (no reuse, no Drop);
file paths are &str literals (NUL-terminated), errors are Result<i64,i64>
with negative errno-ish codes; no net in core std yet.

Threads (step23): `thread_spawn(worker, arg)` / `suta_chalu` /
`সুতা_চালু` is a compiler form in both compilers with a basic
Send/Sync check — worker must be a safe
`fn(i64|bool|&Atomic|&Mutex|&Channel) -> i64` defined before use;
`&i64`, `&mut`, `&Vec`/other structs, struct-by-value and unsafe
workers are trilingual compile errors. Spawn returns a control
handle for `Thread.ctl`; join waits (futex + cleartid) and returns
`Option<i64>`, detach leaks stack+control. Mutex is futex-based,
channel is a bounded MPMC i64 ring (send blocks when full, recv
blocks when empty, close wakes both, recv drains then None).
Atomics are seq-cst intent on x86-64 (lock xadd/cmpxchg, xchg
store; plain qword load). Allocator holds a spinlock so threads
cannot race brk. Honest limits: i64 args can carry a forged
pointer, struct fields are public/forgable, mutex unlock by
non-owner is not prevented, no scoped threads/closures/generic
channel payload, 1MiB stack per thread.

Hot std functions are marked with the trilingual inline marker
`inline` / `shorashori` / `সরাসরি` (both compilers; ineligible marked
bodies fall back to a normal call). Unsafe builtins gained
`memcpy`/`memkopi`/`মেমকপি` (forward byte copy, rep movsb) and
`trap`/`phand`/`ফাঁদ` (exit 101 trap).
