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
| io | — | print, println, print_i64, println_i64, eprint, eprintln, print_f64, println_f64, parse_f64 (step38; দশমিক৬৪_ছাপাও/ছাপাও_লাইন/পড়ো, doshomik64_chhapao/chhapao_line/poro) |
| vec | Vec<T> | vec_init/push/get/at/set/len/pop/clear/free + push_ref/get_ref/set_ref/pop_ref (at = bounds-trap, exit 101 OOB) |
| string | String | string_init/push_str/push_byte/len/byte/eq_str/clear/free, char_count/char_at/push_char + str_char_count/str_char_at (UTF-8, step46b), print_string, println_string |
| map | Map<K, V> | map_init/put/get/contains/remove/len/free + put_ref/get_ref |
| box | Box | box_init/get/set/free |
| file | — | file_write, file_read, file_exists, file_remove |
| net | TcpListener, TcpStream | tcp_listen/port/accept/connect/send/recv/close_stream/close_listener (blocking TCP/IPv4, step33; Bangla টিসিপি_*, Banglish tcp_shono/grohon/jog/pathao/nao/…) |
| thread | Thread, Atomic, Mutex, Channel | thread_spawn (compiler form, step46d derived Send/Sync: scalar or &T with T: Sync), thread_join/detach/yield/sleep_ms, atomic_init/get/set/fetch_add/fetch_sub/compare_exchange/swap_value/free, mutex_init/lock/try_lock/unlock/free, channel_init/send/recv/close/len/free |
| safety | Pin<P>, PhantomData<T>, PhantomFn<T>, PhantomPinned, Cell<T> | pin_mut/pin_get_mut (Unpin-checked)/pin_as_ref/pin_box_new/pin_box_get, phantom_data/phantom_fn/phantom_pinned, cell_new/get/set (step46d; পিন/ছায়াডেটা/ছায়াকাজ/ছায়াপিন/ঘর, pin/chhaya_data/chhaya_pin/ghor) |

Owner fields are `priv`/`gopon`/`গোপন` (step35): safe code cannot
forge Vec/Map/String/Box/Thread/Atomic/Mutex/Channel/Tcp* by writing
fields. Construct via `vec_new::<T>()`/`ভেক্টর_নতুন::<T>()`/
`vektor_notun::<T>()`, `map_new::<K, V>()`/`মানচিত্র_নতুন`/
`manchitro_notun`, `string_new()`/`নিজলেখা_নতুন()`/`nijlekha_notun()`,
`box_new()`/`বাক্স_নতুন()`/`baksho_notun()`, `atomic_new()`/
`পরমাণু_নতুন()`/`paromanu_notun()`, `mutex_new()`/`তালা_নতুন()`/
`tala_notun()`, `channel_new()`/`চ্যানেল_নতুন()`/`channel_notun()`,
`thread_empty()`/`সুতা_খালি()`/`suta_khali()`, `tcp_listener_new()`/
`টিসিপি_শ্রোতা_নতুন()`/`tcp_shrota_notun()`, `tcp_stream_new()`/
`টিসিপি_ধারা_নতুন()`/`tcp_dhara_notun()`. Generic constructors need
turbofish. `thread_wrap(ctl)`/`সুতা_মোড়ো`/`suta_moro` wraps the raw
`thread_spawn` handle — the one remaining forge bridge.

Generic collections (step25): `Vec<T>`/`ভেক্টর<T>`/`vektor<T>` and
`Map<K, V>`/`মানচিত্র<K, V>`/`manchitro<K, V>`. Scalar payloads
(i64/bool) use the plain API; struct payloads use the ref API
(`vec_push_ref`/`vec_get_ref`/`vec_set_ref`/`vec_pop_ref`,
`map_put_ref`/`map_get_ref`; Bangla `_ধার`, Banglish `_dhar`),
copying `type_words::<T>()`/`prokar_shobdo`/`প্রকার_শব্দ` words via
unsafe `ref_addr`/`dhar_thikana`/`ধারের_ঠিকানা`; `cast::<T>(x)`/
`rupantor`/`রূপান্তর` converts i64<->bool. See
`examples/generic_{en,bn,banglish}.prr`.

Honest limits: Box holds i64, String holds bytes; Vec/Map are generic
(step25) but map keys are scalar only (i64/bool), struct values need
the ref API, bool payloads use the scalar API, and
dyn trait objects cannot be collection elements; Map is open-addressing hash;
allocator (step36) is a free-list + chunk allocator: header per block, std_free validates magic (double-free returns -1), reuse is zeroed, small blocks bump in a 256 KiB chunk, large blocks direct brk (std_extend grows in place at the top, otherwise alloc+copy+free); std owners implement Drop/FeleDao/ফেলেদাও (Vec/Map/String/Box/Atomic/Mutex free at scope exit, Thread detaches, Channel closes, Tcp* close), explicit *_free optional, forget/bhule_jao/ভুলে_যাও suppresses drop;
file paths are &str literals (NUL-terminated), errors are Result<i64,i64>
with negative errno-ish codes; net is blocking TCP/IPv4 only
(no DNS/TLS/UDP/async, public fd fields, init `TcpListener { fd: 0 - 1 }`).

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
non-owner unlock / owner relock return false (owner tid word;
fields still forgable), no scoped threads/closures/generic
channel payload, 1MiB stack per thread.

Hot std functions are marked with the trilingual inline marker
`inline` / `shorashori` / `সরাসরি` (both compilers; ineligible marked
bodies fall back to a normal call). Unsafe builtins gained
`memcpy`/`memkopi`/`মেমকপি` (forward byte copy, rep movsb) and
`trap`/`phand`/`ফাঁদ` (exit 101 trap).

Generic std functions cannot carry the inline marker (step25), so
vec/map hot paths are plain calls now; the stdlib bench regressed
above 1.00x vs gcc-O2 — see BENCH.md for the honest numbers.

## Iterator chain (step46)

`Iterator` / `পুনরাবৃত্তি` / `punorabritti` trait (`Item`/`উপাদান`/`upadan`,
`next`/`পরবর্তী`/`poroborti`), lazy `RangeIter` (`range_iter`) and
`VecIter` (`vec_iter`) over `i64`, and adapters `iter_map`,
`iter_filter`, `iter_fold`, `iter_count`, `iter_collect` with
BN/Banglish mirrors (`পুনরাবৃত্তি_রূপান্তর`, `punorabritti_rupantor`, ...).
Map/filter are eager and return `Vec<i64>`; chain via `vec_iter`.
`VecIter` snapshots the Vec buffer pointer/length: do not mutate or
free the Vec while iterating.
