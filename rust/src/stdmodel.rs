//! Phase 2 std surface model: one shared table for checker + interpreter.
//!
//! Signatures and semantics are taken from `LANGUAGE.md` and
//! `std/README.md` in the Pirbaba tree (documented behaviour only; no
//! Pirbaba source is reproduced here). Every modelled name carries a
//! fidelity class, mirrored in `docs/STD_FIDELITY.md`:
//!
//! - `Real`: semantics modelled faithfully for the documented subset.
//! - `Stub`: deterministic approximation with a stated limit (never a
//!   silent wrong answer where the limit is observable in-corpus).
//! - `Diagnostic`: recognised std name the reference does not model;
//!   the checker rejects it with an explicit diagnostic and the
//!   interpreter traps if reached unchecked. Never silently mis-run.
//!
//! Trilingual 1:1:1: Bangla/Banglish spellings canonicalise to the
//! English name via [`canonical_std`], so checker and interpreter only
//! ever see one spelling. A user-defined function with the same name
//! shadows the std model (checked by callers before consulting here)
//! — except under `use std;`, where the assembly compiler splices
//! the real std definition and the two collide; the checker then
//! reports a named std-collision diagnostic instead of silently
//! shadowing (shadowable builtins such as `arg`/`argc` exempt, see
//! [`is_shadowable_builtin`]).

/// Fidelity class of a modelled std function.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Fidelity {
    Real,
    Stub,
    Diagnostic,
}

/// Return-type shape the checker needs. Element types of generic
/// containers are erased (Phase 1 generics model), so `OptionAny`
/// stands for `Option<T>` with unknown `T`.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Ret {
    I64,
    Bool,
    F64,
    Char,
    Str,
    StringT,
    VecT,
    MapT,
    BoxT,
    OptionI64,
    OptionF64,
    OptionChar,
    OptionAny,
    ResultII,
    ResultBoolI,
    Unit,
    Any,
    /// A modelled std struct type by canonical English name
    /// (Thread, Mutex, RangeIter, FileInfo, ...). The checker
    /// canonicalises the Bangla/Banglish type spellings to this.
    Named(&'static str),
}

#[derive(Debug, Clone, Copy)]
pub struct StdFn {
    pub name: &'static str,
    pub min_args: usize,
    pub max_args: usize,
    pub ret: Ret,
    pub fidelity: Fidelity,
}

const fn f(name: &'static str, args: usize, ret: Ret, fidelity: Fidelity) -> StdFn {
    StdFn {
        name,
        min_args: args,
        max_args: args,
        ret,
        fidelity,
    }
}

use Fidelity::{Diagnostic, Real, Stub};
use Ret::{
    Any, Bool, BoxT, Char, MapT, OptionAny, OptionChar, OptionF64, OptionI64, ResultBoolI,
    ResultII, Str, StringT, Unit, VecT, F64, I64,
};

/// Modelled std/builtin functions, canonical English names only.
/// Sorted by area, not alphabetically; lookup is linear (small table,
/// oracle not product).
pub static STD_FNS: &[StdFn] = &[
    // io (print returns bytes written; eprint goes to the same captured
    // stdout buffer in the reference — stated limit, see fidelity doc)
    StdFn {
        name: "print",
        min_args: 0,
        max_args: 1,
        ret: I64,
        fidelity: Real,
    },
    StdFn {
        name: "println",
        min_args: 0,
        max_args: 1,
        ret: I64,
        fidelity: Real,
    },
    StdFn {
        name: "eprint",
        min_args: 0,
        max_args: 1,
        ret: I64,
        fidelity: Stub,
    },
    StdFn {
        name: "eprintln",
        min_args: 0,
        max_args: 1,
        ret: I64,
        fidelity: Stub,
    },
    f("print_i64", 1, I64, Real),
    f("println_i64", 1, I64, Real),
    f("eprint_i64", 1, I64, Stub),
    f("eprintln_i64", 1, I64, Stub),
    f("print_f64", 1, I64, Stub),
    f("println_f64", 1, I64, Stub),
    f("parse_f64", 1, OptionF64, Stub),
    // legacy Phase 1 names with no documented std counterpart; kept so
    // Phase 1 programs keep running, labelled honestly as stubs
    f("print_bool", 1, I64, Stub),
    f("println_bool", 1, I64, Stub),
    f("parse_i64", 1, OptionI64, Stub),
    f("str_len", 1, I64, Stub),
    f("string_push", 2, Unit, Stub),
    // compiler builtins (safe)
    StdFn {
        name: "panic",
        min_args: 0,
        max_args: 1,
        ret: Any,
        fidelity: Real,
    },
    f("cast", 1, Any, Real),
    f("forget", 1, Unit, Stub),
    f("argc", 0, I64, Real),
    f("arg", 1, I64, Real),
    f("wrapping_add", 2, I64, Real),
    f("wrapping_sub", 2, I64, Real),
    f("wrapping_mul", 2, I64, Real),
    f("wrapping_neg", 1, I64, Real),
    f("wrapping_shl", 2, I64, Real),
    f("wrapping_shr", 2, I64, Real),
    f("checked_add", 2, OptionI64, Real),
    f("checked_sub", 2, OptionI64, Real),
    f("checked_mul", 2, OptionI64, Real),
    f("char_code", 1, I64, Real),
    f("char_of", 1, Char, Real),
    f("char_from_code", 1, OptionChar, Real),
    f("f64_bits", 1, I64, Real),
    f("bits_f64", 1, F64, Real),
    f("f32_bits", 1, I64, Real),
    f("bits_f32", 1, F64, Stub),
    f("tzcnt", 1, I64, Real),
    f("popcnt", 1, I64, Real),
    // Vec<T>: scalar API + ref (move-semantics) API. vec_push's i64
    // result is undocumented (examples never assert it): stub 0.
    f("vec_new", 0, VecT, Real),
    f("vec_init", 1, I64, Real),
    f("vec_len", 1, I64, Real),
    f("vec_push", 2, I64, Stub),
    f("vec_get", 2, OptionAny, Real),
    f("vec_at", 2, Any, Real),
    f("vec_set", 3, Bool, Real),
    f("vec_pop", 1, OptionAny, Real),
    f("vec_clear", 1, I64, Real),
    f("vec_free", 1, I64, Real),
    f("vec_slice", 1, VecT, Stub),
    f("vec_slice_mut", 1, VecT, Stub),
    f("vec_push_ref", 2, I64, Stub),
    f("vec_get_ref", 3, Bool, Real),
    f("vec_set_ref", 3, Bool, Real),
    f("vec_pop_ref", 2, Bool, Real),
    // String (bytes) + &str helpers. No split/trim/replace/starts_with
    // exist in documented std; they are not invented here.
    f("string_new", 0, StringT, Real),
    f("string_init", 1, I64, Real),
    f("string_len", 1, I64, Real),
    f("string_as_str", 1, Str, Real),
    f("string_slice", 1, Str, Real),
    // TK10 lean byte view (unsafe in seed/stage1).
    f("str_from_bytes", 2, Str, Real),
    // TK5/TK13 std time clock + paused executor clock.
    f("now_ms", 0, I64, Real),
    f("wall_now_ms", 0, I64, Real),
    f("time_pause", 0, I64, Real),
    f("time_resume", 0, I64, Real),
    f("time_advance", 1, I64, Real),
    f("time_is_paused", 0, I64, Real),
    // TK12 lean owned string (std/alloc.prr).
    f("owned_str_new", 0, Ret::Named("OwnedStr"), Real),
    f("owned_str_from_bytes", 2, Ret::Named("OwnedStr"), Real),
    f("owned_str_from_str", 1, Ret::Named("OwnedStr"), Real),
    f("owned_str_ptr", 1, I64, Real),
    f("owned_str_len", 1, I64, Real),
    f("owned_str_as_str", 1, Str, Real),
    f("owned_str_free", 1, Bool, Real),
    f("string_push_str", 2, Bool, Real),
    f("string_push_byte", 2, Bool, Real),
    f("string_push_char", 2, Bool, Real),
    f("string_byte", 2, OptionI64, Real),
    f("string_byte_at", 2, I64, Real),
    f("string_eq_str", 2, Bool, Real),
    f("string_clear", 1, I64, Real),
    f("string_free", 1, I64, Real),
    f("string_pop_byte", 1, OptionI64, Real),
    f("string_truncate", 2, I64, Stub),
    f("string_append_range", 4, Any, Diagnostic),
    f("string_char_count", 1, I64, Real),
    f("string_char_at", 2, OptionChar, Real),
    f("str_char_count", 1, I64, Real),
    f("str_char_at", 2, OptionChar, Real),
    f("string_utf8_valid", 1, Bool, Real),
    f("str_utf8_valid", 1, Bool, Real),
    f("print_string", 1, I64, Real),
    f("println_string", 1, I64, Real),
    // Map<K, V>: scalar keys (i64/bool), scalar + ref value API.
    // There is no Set type in documented std.
    f("map_new", 0, MapT, Real),
    f("map_init", 1, I64, Real),
    f("map_len", 1, I64, Real),
    f("map_get", 2, OptionAny, Real),
    f("map_contains", 2, Bool, Real),
    f("map_put", 3, Bool, Real),
    f("map_remove", 2, Bool, Real),
    f("map_clear", 1, I64, Real),
    f("map_free", 1, I64, Real),
    f("map_put_ref", 3, Bool, Real),
    f("map_get_ref", 3, Bool, Real),
    // Box (i64 only) and Cell<T> / Pin / Phantom (safety)
    f("box_new", 0, BoxT, Real),
    f("box_init", 2, Bool, Real),
    f("box_get", 1, OptionI64, Real),
    f("box_set", 2, Bool, Real),
    f("box_free", 1, I64, Real),
    f("cell_new", 1, Any, Real),
    f("cell_get", 1, Any, Real),
    f("cell_set", 2, I64, Real),
    f("pin_mut", 1, Any, Stub),
    f("pin_get_mut", 1, Any, Stub),
    f("pin_as_ref", 1, Any, Stub),
    f("pin_box_new", 1, Any, Stub),
    f("pin_box_get", 1, OptionI64, Stub),
    f("phantom_data", 0, Any, Stub),
    f("phantom_fn", 0, Any, Stub),
    f("phantom_pinned", 0, Any, Stub),
    // math: domain errors are NaN, no trap (module header contract).
    // No min/max exist in documented std; not invented.
    f("math_nan", 0, F64, Real),
    f("math_pi", 0, F64, Real),
    f("math_e", 0, F64, Real),
    f("math_abs", 1, F64, Real),
    f("math_floor", 1, F64, Real),
    f("math_ceil", 1, F64, Real),
    f("math_sqrt", 1, F64, Real),
    f("math_exp", 1, F64, Stub),
    f("math_ln", 1, F64, Stub),
    f("math_log10", 1, F64, Stub),
    f("math_pow", 2, F64, Stub),
    f("math_sin", 1, F64, Stub),
    f("math_cos", 1, F64, Stub),
    f("math_tan", 1, F64, Stub),
    f("math_atan", 1, F64, Stub),
    f("math_asin", 1, F64, Stub),
    f("math_acos", 1, F64, Stub),
    f("math_fact", 1, F64, Stub),
    // env: deterministic test environment (empty base + process-local
    // overlay maintained by env_set/env_remove). Host environ is never
    // read, so reference runs are reproducible; see fidelity doc.
    f("env_get", 2, Bool, Real),
    f("env_set", 2, Bool, Real),
    f("env_remove", 1, Bool, Real),
    f("env_has", 1, Bool, Real),
    f("env_count", 0, I64, Real),
    f("env_vars", 1, ResultII, Real),
    f("env_overlay_state", 1, I64, Real),
    f("env_generation", 0, I64, Real),
    f("home_dir", 1, Bool, Real),
    f("temp_dir", 1, Bool, Real),
    f("is_terminal", 1, Bool, Real),
    f("stdin_is_terminal", 0, Bool, Real),
    f("stdout_is_terminal", 0, Bool, Real),
    f("stderr_is_terminal", 0, Bool, Real),
    f("terminal_width", 1, I64, Real),
    f("terminal_height", 1, I64, Real),
    // file: real filesystem. Ok = bytes written/read, Err = negative
    // errno. file_read appends to `out` (append-vs-replace is not
    // documented; corpus-probes carries the distinguishing case).
    f("file_write", 2, ResultII, Real),
    f("file_read", 2, ResultII, Real),
    f("file_exists", 1, Bool, Real),
    f("file_remove", 1, Bool, Real),
    f("file_write_bytes", 3, ResultII, Real),
    f("env_get_ptr", 3, Bool, Real),
    f("env_has_ptr", 2, Bool, Real),
    f("env_overlay_state_ptr", 2, I64, Real),
    // unicode: classification/case approximated with Rust char data;
    // documented tables are Unicode 15.0.0 simple 1:1 mappings.
    f("unicode_is_alpha", 1, Bool, Real),
    f("unicode_is_digit", 1, Bool, Real),
    f("unicode_is_alnum", 1, Bool, Real),
    f("unicode_is_space", 1, Bool, Real),
    f("unicode_is_upper", 1, Bool, Real),
    f("unicode_is_lower", 1, Bool, Real),
    f("unicode_is_mark", 1, Bool, Real),
    f("unicode_is_word", 1, Bool, Real),
    f("unicode_to_lower", 1, I64, Real),
    f("unicode_to_upper", 1, I64, Real),
    f("unicode_utf8_len", 1, I64, Real),
    f("unicode_version", 0, Str, Real),
    f("string_lowercase", 2, Bool, Real),
    f("string_uppercase", 2, Bool, Real),
    f("str_lowercase", 2, Bool, Real),
    f("str_uppercase", 2, Bool, Real),
    // ---- raw memory / allocator / atomics (std/alloc.prr +
    // compiler builtins; simulated arena in the interpreters,
    // real pointers in the C backend — see stdrt.rs) ----
    f("runtime_cell", 1, I64, Real),
    f("load8", 2, I64, Real),
    f("store8", 3, I64, Real),
    f("load64", 2, I64, Real),
    f("store64", 3, I64, Real),
    f("load64_byte", 2, I64, Real),
    f("store64_byte", 3, I64, Real),
    f("str_ptr", 1, I64, Real),
    f("memcpy", 3, I64, Real),
    f("atomic_load", 2, I64, Real),
    f("atomic_store", 3, I64, Real),
    f("atomic_add", 3, I64, Real),
    f("atomic_cas", 4, I64, Real),
    f("atomic_swap", 3, I64, Real),
    f("cpu_pause", 0, I64, Real),
    f("fence", 0, I64, Real),
    f("std_alloc", 1, I64, Real),
    f("std_free", 1, I64, Real),
    f("std_extend", 3, I64, Stub),
    f("syscall", 4, I64, Stub),
    f("syscall6", 7, I64, Stub),
    f("trap", 0, Any, Real),
    f("vec_data_ptr", 1, I64, Stub),
    f("string_data_ptr", 1, I64, Stub),
    f("memchr_str", 2, I64, Real),
    f("memchr_string", 2, I64, Real),
    f("memchr_string_from", 3, I64, Real),
    f("memchr_simd", 4, I64, Real),
    // ---- threads / mutex / atomic / channel (std/thread.prr).
    // Compiled: real pthreads. Interpreters: spawned worker runs
    // synchronously at spawn with its own owner id + TLS slots
    // (stated limit; join returns the stored result). ----
    f("thread_spawn", 2, I64, Real),
    f("thread_spawn_sized", 3, I64, Real),
    f("thread_wrap", 1, Ret::Named("Thread"), Real),
    f("thread_empty", 0, Ret::Named("Thread"), Real),
    f("thread_join", 1, OptionI64, Real),
    f("thread_detach", 1, Bool, Real),
    f("thread_yield", 0, I64, Real),
    f("thread_sleep_ms", 1, I64, Real),
    f("thread_local_get", 1, I64, Real),
    f("thread_local_set", 2, I64, Real),
    f("mutex_new", 0, Ret::Named("Mutex"), Real),
    f("mutex_init", 1, Bool, Real),
    f("mutex_lock", 1, Bool, Real),
    f("mutex_try_lock", 1, Bool, Real),
    f("mutex_unlock", 1, Bool, Real),
    f("mutex_free", 1, I64, Real),
    f("atomic_new", 0, Ret::Named("Atomic"), Real),
    f("atomic_init", 2, Bool, Real),
    f("atomic_get", 1, I64, Real),
    f("atomic_set", 2, I64, Real),
    f("atomic_fetch_add", 2, I64, Real),
    f("atomic_fetch_sub", 2, I64, Real),
    f("atomic_compare_exchange", 3, I64, Real),
    f("atomic_swap_value", 2, I64, Real),
    f("atomic_free", 1, I64, Real),
    f("channel_new", 0, Ret::Named("Channel"), Real),
    f("channel_init", 2, Bool, Real),
    f("channel_send", 2, Bool, Real),
    f("channel_recv", 1, OptionI64, Real),
    f("channel_close", 1, Bool, Real),
    f("channel_free", 1, I64, Real),
    // ---- iterators (std/vec.prr eager surface) ----
    f("range_iter", 2, Ret::Named("RangeIter"), Real),
    f("vec_iter", 1, Ret::Named("VecIter"), Real),
    f("iter_map", 2, VecT, Real),
    f("iter_filter", 2, VecT, Real),
    f("iter_fold", 3, Any, Real),
    f("iter_count", 1, I64, Real),
    f("iter_collect", 1, VecT, Real),
    // ---- process (std/process.prr) ----
    f("process_exit", 1, I64, Real),
    f("process_run", 3, ResultII, Real),
    f("process_run_input", 4, ResultII, Real),
    f("process_status", 2, ResultII, Real),
    f("process_spawn", 3, ResultII, Real),
    f("process_spawn_capture", 3, ResultII, Real),
    f("child_new", 0, Ret::Named("Child"), Real),
    f("child_pid", 1, I64, Real),
    f("child_read", 3, ResultII, Real),
    f("child_wait", 1, ResultII, Real),
    f("child_kill", 2, Bool, Real),
    // ---- fs (std/fs.prr): stat/dir/reader/map/argv/signals ----
    f("file_info_new", 0, Ret::Named("FileInfo"), Real),
    f("file_info", 2, ResultII, Real),
    f("file_info_string", 2, ResultII, Real),
    f("file_info_is_file", 1, Bool, Real),
    f("file_info_is_dir", 1, Bool, Real),
    f("file_info_is_link", 1, Bool, Real),
    f("file_info_size", 1, I64, Real),
    f("file_info_ino", 1, I64, Real),
    f("file_info_dev", 1, I64, Real),
    f("file_info_mtime", 1, I64, Real),
    f("file_info_atime", 1, I64, Real),
    f("file_info_ctime", 1, I64, Real),
    f("stat_mtime", 1, I64, Real),
    f("stat_atime", 1, I64, Real),
    f("stat_ctime", 1, I64, Real),
    f("path_is_dir", 1, Bool, Real),
    f("path_is_file", 1, Bool, Real),
    f("path_is_link", 1, Bool, Real),
    f("dir_list", 2, ResultII, Real),
    f("dir_list_string", 2, ResultII, Real),
    f("dir_reader_new", 0, Ret::Named("DirReader"), Real),
    f("dir_open", 2, ResultII, Real),
    f("dir_next", 2, ResultBoolI, Real),
    f("dir_entry_ino", 1, I64, Real),
    f("dir_close", 1, I64, Real),
    f("mkdir", 1, ResultII, Real),
    f("rmdir", 1, ResultII, Real),
    f("cwd", 1, Bool, Real),
    f("file_reader_new", 0, Ret::Named("FileReader"), Real),
    f("file_reader_open", 2, ResultII, Real),
    f("file_reader_read", 3, ResultII, Real),
    f("file_map_new", 0, Ret::Named("FileMap"), Real),
    f("file_map_open", 2, ResultII, Real),
    f("file_map_byte", 2, OptionI64, Real),
    f("file_map_copy", 4, Bool, Real),
    f("args_count", 0, I64, Real),
    f("arg_len", 1, I64, Real),
    f("arg_copy", 2, Bool, Real),
    f("arg_eq", 2, Bool, Real),
    f("args_all", 1, I64, Real),
    f("signal_ignore", 1, Bool, Real),
    f("signal_default", 1, Bool, Real),
    f("sigpipe_ignore", 0, Bool, Real),
    // ---- websocket offline + client state (std/websocket.prr):
    // accept key, frame encoding, validation, fail-closed connect.
    // A successful handshake is not modelled (connect returns
    // false after a real TCP attempt + upgrade request when the
    // peer does not complete it; see STD_FIDELITY). ----
    f("ws_accept_key", 2, Bool, Real),
    f("ws_encode_frame", 4, Bool, Real),
    f("ws_client_new", 0, Ret::Named("WsClient"), Real),
    f("ws_is_connected", 1, Bool, Real),
    f("ws_send_text", 2, Bool, Stub),
    f("ws_recv_message", 1, I64, Stub),
    f("ws_recv_len", 1, I64, Real),
    f("ws_close", 1, Bool, Real),
    f("ws_close_with", 2, Bool, Real),
    f("ws_send_begin", 1, Bool, Real),
    f("ws_send_push", 2, Bool, Real),
    f("ws_send_ping", 1, Bool, Stub),
    f("ws_set_path", 2, Bool, Real),
    f("ws_add_header", 2, Bool, Real),
    f("ws_set_subprotocol", 2, Bool, Real),
    f("ws_set_timeout_ms", 2, Bool, Real),
    f("ws_connect", 2, Bool, Stub),
    f("ws_connect_ca", 3, Bool, Stub),
    f("ws_reconnect", 5, Bool, Stub),
    f("ws_last_close_code", 1, I64, Real),
    // ---- function values / panic recovery (compiler builtins) ----
    f("fn_addr", 1, I64, Stub),
    f("fn_code", 1, I64, Stub),
    f("fn_env", 1, I64, Stub),
    f("call_ptr0", 1, Any, Stub),
    f("call_ptr1", 2, Any, Stub),
    f("call_ptr2", 3, Any, Stub),
    f("call_ptr3", 4, Any, Stub),
    f("catch_unwind", 1, ResultII, Stub),
];

/// Look up a canonical English std name.
pub fn std_fn(name: &str) -> Option<&'static StdFn> {
    STD_FNS.iter().find(|s| s.name == name)
}

/// Std families the reference recognises but does not model in Phase 2.
/// A call to any name with one of these prefixes (and no user
/// definition shadowing it) is a diagnostic, never a silent stub.
/// Prefix matching can over-accept a typo'd name at check time only to
/// reject it with the same diagnostic; it can never produce a wrong
/// run. Internal `*_i_*` helpers are deliberately not listed: they are
/// not public surface.
pub static DIAGNOSTIC_PREFIXES: &[&str] = &[
    // net / TLS / websocket / HTTP
    "tcp_",
    "udp_",
    "dns_",
    "tls_",
    "ipv4_",
    "ipv6_",
    "ws_",
    "websocket_",
    "http_",
    "https_",
    "টিসিপি_",
    "ইউডিপি_",
    "টিএলএস_",
    "ডিএনএস_",
    "ওয়েবসকেট_",
    "এইচটিটিপি_",
    // JSON / SQLite / regex
    "json_",
    "jeson_",
    "জেসন_",
    "sqlite_",
    "এসকিউলাইট_",
    "regex_",
    "regeks_",
    "রেজেক্স_",
    // threads / process / fs / alloc / dl / crypto (opt-in)
    "thread_",
    "atomic_",
    "mutex_",
    "channel_",
    "process_",
    "child_",
    "prokriya_",
    "shontan_",
    "প্রক্রিয়া_",
    "সন্তান_",
    "সুতা_",
    "suta_",
    "dir_",
    "path_",
    "args_",
    "arg_",
    "signal_",
    "fd_poll_",
    "fd_pora_",
    "fd_lekha_",
    "এফডি_",
    "unix_",
    "ইউনিক্স_",
    "epoll_",
    "এপোল_",
    "epol_",
    "socket_addr_",
    "সকেট_ঠিকানা",
    "soket_thikana",
    "সংকেত_",
    "shongket_",
    "memchr_",
    "std_alloc",
    "std_free",
    "std_extend",
    "dl_",
    "sha",
    "ed25519_",
    "crypto_",
    // iterators (lazy adapters; other Phase 2 work)
    "iter_",
    "range_iter",
    "vec_iter",
    // raw-pointer / unsafe builtins: known names, not executed
    "syscall",
    "load8",
    "store8",
    "load64",
    "store64",
    "str_ptr",
    "memcpy",
    "atomic_load",
    "atomic_store",
    "atomic_add",
    "atomic_cas",
    "atomic_swap",
    "fn_addr",
    "fn_code",
    "fn_env",
    "call_ptr",
    "cpu_pause",
    "fence",
    "runtime_cell",
    "clone_thread",
    "host_thread_syms",
    "host_suta_chinno",
    "হোস্ট_সুতা_চিহ্ন",
    "ref_addr",
    "memchr_simd",
    "simd_memchr",
    "drop_in_place",
    "type_words",
    "file_info",
    "file_reader_",
    "file_map_",
    "stat_",
];

/// True when `name` (any spelling) belongs to a diagnostic family.
/// Modelled names win over prefixes (e.g. `arg` is modelled, `arg_len`
/// is diagnostic; `file_write` modelled, `file_info` diagnostic).
pub fn is_diagnostic_std(name: &str) -> bool {
    if std_fn(name).is_some() {
        return false;
    }
    DIAGNOSTIC_PREFIXES.iter().any(|p| name.starts_with(p))
}

/// Bangla/Banglish spelling -> canonical English std name, for every
/// modelled function that has documented mirrors. `math_nan` has no
/// documented mirror and is intentionally absent.
pub fn canonical_std(name: &str) -> Option<&'static str> {
    Some(match name {
        // io
        "chhapao" | "ছাপাও" => "print",
        "chhapao_line" | "ছাপাও_লাইন" => "println",
        "bhul_chhapao" | "ভুল_ছাপাও" => "eprint",
        "bhul_chhapao_line" | "ভুল_ছাপাও_লাইন" => "eprintln",
        "songkhya_chhapao" | "সংখ্যা_ছাপাও" => "print_i64",
        "songkhya_chhapao_line" | "সংখ্যা_ছাপাও_লাইন" => {
            "println_i64"
        }
        "bhul_songkhya_chhapao" | "ভুল_সংখ্যা_ছাপাও" => "eprint_i64",
        "bhul_songkhya_chhapao_line" | "ভুল_সংখ্যা_ছাপাও_লাইন" => {
            "eprintln_i64"
        }
        "doshomik64_chhapao" | "দশমিক৬৪_ছাপাও" => "print_f64",
        "doshomik64_chhapao_line" | "দশমিক৬৪_ছাপাও_লাইন" => {
            "println_f64"
        }
        "doshomik64_poro" | "দশমিক৬৪_পড়ো" => "parse_f64",
        "doshomik64_bit" | "দশমিক৬৪_বিট" => "f64_bits",
        "bit_doshomik64" | "বিট_দশমিক৬৪" => "bits_f64",
        // builtins
        "bhule_jao" | "ভুলে_যাও" => "forget",
        "morano_jog" | "মোড়ানো_যোগ" => "wrapping_add",
        "morano_biyog" | "মোড়ানো_বিয়োগ" => "wrapping_sub",
        "morano_gun" | "মোড়ানো_গুণ" => "wrapping_mul",
        "morano_rinattok" | "মোড়ানো_ঋণাত্মক" => "wrapping_neg",
        "jachai_jog" | "যাচাই_যোগ" => "checked_add",
        "jachai_biyog" | "যাচাই_বিয়োগ" => "checked_sub",
        "jachai_gun" | "যাচাই_গুণ" => "checked_mul",
        "akkhor_code" | "অক্ষর_কোড" => "char_code",
        "akkhor_hote" | "অক্ষর_হতে" => "char_of",
        "akkhor_code_hote" | "অক্ষর_কোড_হতে" => "char_from_code",
        "doshomik32_bit" | "দশমিক৩২_বিট" => "f32_bits",
        "bit_doshomik32" | "বিট_দশমিক৩২" => "bits_f32",
        "pichoner_shunno" | "পেছনের_শূন্য" => "tzcnt",
        "bit_gonona" | "বিট_গণনা" => "popcnt",
        // vec
        "vektor_notun" | "ভেক্টর_নতুন" => "vec_new",
        "vektor_tottho_thikana" | "ভেক্টর_তথ্য_ঠিকানা" => {
            "vec_data_ptr"
        }
        "vektor_shuru" | "ভেক্টর_শুরু" => "vec_init",
        "vektor_doirgho" | "ভেক্টর_দৈর্ঘ্য" => "vec_len",
        "vektor_dhokao" | "ভেক্টর_ঢোকাও" => "vec_push",
        "vektor_nao" | "ভেক্টর_নাও" => "vec_get",
        "vektor_at" | "ভেক্টর_অ্যাট" => "vec_at",
        "vektor_boshao" | "ভেক্টর_বসাও" => "vec_set",
        "vektor_tolo" | "ভেক্টর_তোলো" => "vec_pop",
        "vektor_khali" | "ভেক্টর_খালি" => "vec_clear",
        "vektor_mukto" | "ভেক্টর_মুক্ত" => "vec_free",
        "vec_tukro" | "ভেক্টর_টুকরো" => "vec_slice",
        "vec_tukro_bodlano" | "ভেক্টর_টুকরো_বদলানো" => {
            "vec_slice_mut"
        }
        "vektor_dhokao_dhar" | "ভেক্টর_ঢোকাও_ধার" => "vec_push_ref",
        "vektor_nao_dhar" | "ভেক্টর_নাও_ধার" => "vec_get_ref",
        "vektor_boshao_dhar" | "ভেক্টর_বসাও_ধার" => "vec_set_ref",
        "vektor_tolo_dhar" | "ভেক্টর_তোলো_ধার" => "vec_pop_ref",
        // string
        "nijlekha_notun" | "নিজলেখা_নতুন" => "string_new",
        "nijlekha_shuru" | "নিজলেখা_শুরু" => "string_init",
        "nijlekha_doirgho" | "নিজলেখা_দৈর্ঘ্য" => "string_len",
        "nijlekha_lekha" | "নিজলেখা_লেখা" => "string_as_str",
        "nijlekha_tukro" | "নিজলেখা_টুকরো" => "string_slice",
        "lekha_jog" | "লেখা_যোগ" => "string_push_str",
        "bait_jog" | "বাইট_যোগ" => "string_push_byte",
        "akkhor_jog" | "অক্ষর_যোগ" => "string_push_char",
        "nijlekha_bait" | "নিজলেখা_বাইট" => "string_byte",
        "nijlekha_bait_e" | "নিজলেখা_বাইট_এ" => "string_byte_at",
        "lekha_mil" | "লেখা_মিল" => "string_eq_str",
        "nijlekha_khali" | "নিজলেখা_খালি" => "string_clear",
        "nijlekha_mukto" | "নিজলেখা_মুক্ত" => "string_free",
        "nijlekha_shesh_bait_tolo" | "নিজলেখা_শেষ_বাইট_তোলো" => {
            "string_pop_byte"
        }
        "nijlekha_kato" | "নিজলেখা_কাটো" => "string_truncate",
        "nijlekha_jora_porishor" | "নিজলেখা_জোড়া_পরিসর" => {
            "string_append_range"
        }
        "nijlekha_akkhor_gonona" | "নিজলেখা_অক্ষর_গণনা" => {
            "string_char_count"
        }
        "nijlekha_akkhor" | "নিজলেখা_অক্ষর" => "string_char_at",
        "lekha_akkhor_gonona" | "লেখা_অক্ষর_গণনা" => "str_char_count",
        "lekha_akkhor" | "লেখা_অক্ষর" => "str_char_at",
        "nijlekha_utf8_boidho" | "নিজলেখা_ইউটিএফ৮_বৈধ" => {
            "string_utf8_valid"
        }
        "lekha_utf8_boidho" | "লেখা_ইউটিএফ৮_বৈধ" => "str_utf8_valid",
        "nijlekha_chhapao" | "নিজলেখা_ছাপাও" => "print_string",
        "nijlekha_chhapao_line" | "নিজলেখা_ছাপাও_লাইন" => {
            "println_string"
        }
        "nijlekha_chhotohater_koro" | "নিজলেখা_ছোটহাতের_করো" => {
            "string_lowercase"
        }
        "nijlekha_borohater_koro" | "নিজলেখা_বড়হাতের_করো" => {
            "string_uppercase"
        }
        "lekha_chhotohater_koro" | "লেখা_ছোটহাতের_করো" => {
            "str_lowercase"
        }
        "lekha_borohater_koro" | "লেখা_বড়হাতের_করো" => {
            "str_uppercase"
        }
        // map
        "manchitro_notun" | "মানচিত্র_নতুন" => "map_new",
        "manchitro_shuru" | "মানচিত্র_শুরু" => "map_init",
        "manchitro_doirgho" | "মানচিত্র_দৈর্ঘ্য" => "map_len",
        "manchitro_nao" | "মানচিত্র_নাও" => "map_get",
        "manchitro_ache" | "মানচিত্র_আছে" => "map_contains",
        "manchitro_rakho" | "মানচিত্র_রাখো" => "map_put",
        "manchitro_sorao" | "মানচিত্র_সরাও" => "map_remove",
        "manchitro_khali" | "মানচিত্র_খালি" => "map_clear",
        "manchitro_mukto" | "মানচিত্র_মুক্ত" => "map_free",
        "manchitro_rakho_dhar" | "মানচিত্র_রাখো_ধার" => "map_put_ref",
        "manchitro_nao_dhar" | "মানচিত্র_নাও_ধার" => "map_get_ref",
        // box / cell / phantom
        "baksho_notun" | "বাক্স_নতুন" => "box_new",
        "baksho_shuru" | "বাক্স_শুরু" => "box_init",
        "baksho_nao" | "বাক্স_নাও" => "box_get",
        "baksho_boshao" | "বাক্স_বসাও" => "box_set",
        "baksho_mukto" | "বাক্স_মুক্ত" => "box_free",
        "ghor_notun" | "ঘর_নতুন" => "cell_new",
        "ghor_nao" | "ঘর_নাও" => "cell_get",
        "ghor_boshao" | "ঘর_বসাও" => "cell_set",
        "chhaya_data_notun" | "ছায়াডেটা_নতুন" => "phantom_data",
        "chhaya_kaj_notun" | "ছায়াকাজ_নতুন" => "phantom_fn",
        "chhaya_pin_notun" | "ছায়াপিন_নতুন" => "phantom_pinned",
        // pin (std/safety.prr spellings, verified in source)
        "pin_nao" | "পিন_নাও" => "pin_mut",
        "pin_bodlano" | "পিন_বদলানো" => "pin_get_mut",
        "pin_dekho" | "পিন_দেখো" => "pin_as_ref",
        "pin_baksho_notun" | "পিন_বাক্স_নতুন" => "pin_box_new",
        "pin_baksho_nao" | "পিন_বাক্স_নাও" => "pin_box_get",
        // math
        "gonit_pai" | "গণিত_পাই" => "math_pi",
        "gonit_e" | "গণিত_ই" => "math_e",
        "gonit_porom" | "গণিত_পরম" => "math_abs",
        "gonit_mojhe" | "গণিত_মেঝে" => "math_floor",
        "gonit_chhad" | "গণিত_ছাদ" => "math_ceil",
        "gonit_borgomul" | "গণিত_বর্গমূল" => "math_sqrt",
        "gonit_ghat" | "গণিত_ঘাত" => "math_pow",
        "gonit_exp" | "গণিত_exp" => "math_exp",
        "gonit_ln" | "গণিত_ln" => "math_ln",
        "gonit_log10" | "গণিত_log10" => "math_log10",
        "gonit_sin" | "গণিত_sin" => "math_sin",
        "gonit_cos" | "গণিত_cos" => "math_cos",
        "gonit_tan" | "গণিত_tan" => "math_tan",
        "gonit_atan" | "গণিত_atan" => "math_atan",
        "gonit_asin" | "গণিত_asin" => "math_asin",
        "gonit_acos" | "গণিত_acos" => "math_acos",
        "gonit_fact" | "গণিত_fact" => "math_fact",
        // env / terminal
        "poribesh_nao" | "পরিবেশ_নাও" => "env_get",
        "poribesh_bosao" | "পরিবেশ_বসাও" => "env_set",
        "poribesh_muchho" | "পরিবেশ_মুছো" => "env_remove",
        "poribesh_achhe_ki" | "পরিবেশ_আছে_কি" => "env_has",
        "poribesh_gona" | "পরিবেশ_গণনা" => "env_count",
        "poribesh_sob" | "পরিবেশ_সব" => "env_vars",
        "poribesh_stor_obostha" | "পরিবেশ_স্তর_অবস্থা" => {
            "env_overlay_state"
        }
        "poribesh_projonmo" | "পরিবেশ_প্রজন্ম" => "env_generation",
        "barir_poth" | "বাড়ির_পথ" => "home_dir",
        "osthayi_poth" | "অস্থায়ী_পথ" => "temp_dir",
        "terminal_ki" | "টার্মিনাল_কি" => "is_terminal",
        "in_terminal_ki" | "ইন_টার্মিনাল_কি" => "stdin_is_terminal",
        "aut_terminal_ki" | "আউট_টার্মিনাল_কি" => "stdout_is_terminal",
        "bhul_terminal_ki" | "ভুল_টার্মিনাল_কি" => "stderr_is_terminal",
        "terminal_prostho" | "টার্মিনাল_প্রস্থ" => "terminal_width",
        "terminal_uchchota" | "টার্মিনাল_উচ্চতা" => "terminal_height",
        // file
        "fail_lekho" | "ফাইল_লেখো" => "file_write",
        "fail_poro" | "ফাইল_পড়ো" => "file_read",
        "fail_ache" | "ফাইল_আছে" => "file_exists",
        "fail_muchho" | "ফাইল_মুছো" => "file_remove",
        "fail_lekho_bait" | "ফাইল_লেখো_বাইট" => "file_write_bytes",
        // unicode
        "iunikod_borno_ki" | "ইউনিকোড_বর্ণ_কি" => "unicode_is_alpha",
        "iunikod_onko_ki" | "ইউনিকোড_অঙ্ক_কি" => "unicode_is_digit",
        "iunikod_bornanko_ki" | "ইউনিকোড_বর্ণাঙ্ক_কি" => {
            "unicode_is_alnum"
        }
        "iunikod_fank_ki" | "ইউনিকোড_ফাঁক_কি" => "unicode_is_space",
        "iunikod_borohater_ki" | "ইউনিকোড_বড়হাতের_কি" => {
            "unicode_is_upper"
        }
        "iunikod_chhotohater_ki" | "ইউনিকোড_ছোটহাতের_কি" => {
            "unicode_is_lower"
        }
        "iunikod_shongjojak_chinho_ki" | "ইউনিকোড_সংযোজক_চিহ্ন_কি" => {
            "unicode_is_mark"
        }
        "iunikod_shobdo_ki" | "ইউনিকোড_শব্দ_কি" => "unicode_is_word",
        "iunikod_chhotohater_koro" | "ইউনিকোড_ছোটহাতের_করো" => {
            "unicode_to_lower"
        }
        "iunikod_borohater_koro" | "ইউনিকোড_বড়হাতের_করো" => {
            "unicode_to_upper"
        }
        "iunikod_utf8_doirgho" | "ইউনিকোড_ইউটিএফ৮_দৈর্ঘ্য" => {
            "unicode_utf8_len"
        }
        "iunikod_shongskoron" | "ইউনিকোড_সংস্করণ" => "unicode_version",
        // raw memory / allocator / atomics (compiler/closures.prr
        // kw_is table + std/alloc.prr wrappers, exact spellings)
        "poro64" | "পড়ো৬৪" => "load64",
        "lekho64" | "লেখো৬৪" => "store64",
        "poro64_byte" | "পড়ো৬৪_বাইট" => "load64_byte",
        "lekho64_byte" | "লেখো৬৪_বাইট" => "store64_byte",
        "poro8" | "পড়ো৮" => "load8",
        "lekho8" | "লেখো৮" => "store8",
        "lekha_thikana" | "লেখাঠিকানা" => "str_ptr",
        "systemcall" | "সিস্টেমকল" => "syscall",
        "systemcall6" | "সিস্টেমকল৬" => "syscall6",
        "jukti" | "যুক্তি" => "arg",
        "jukti_gona" | "যুক্তিগণনা" => "argc",
        "memkopi" | "মেমকপি" => "memcpy",
        "phand" | "ফাঁদ" => "trap",
        "paromanu_poro" | "পরমাণু_পড়ো" => "atomic_load",
        "paromanu_lekho" | "পরমাণু_লেখো" => "atomic_store",
        "paromanu_jog" | "পরমাণু_যোগ" => "atomic_add",
        "paromanu_bodol" | "পরমাণু_বদল" => "atomic_cas",
        "paromanu_bodlabodli" | "পরমাণু_অদলবদল" => "atomic_swap",
        "cpu_bishram" | "সিপিইউ_বিশ্রাম" => "cpu_pause",
        "bera" | "বেড়া" => "fence",
        "runtime_ghor" | "রানটাইম_ঘর" => "runtime_cell",
        "rupantor" | "রূপান্তর" => "cast",
        "morano_bame" | "মোড়ানো_বামে" => "wrapping_shl",
        "morano_dane" | "মোড়ানো_ডানে" => "wrapping_shr",
        "panik" | "প্যানিক" => "panic",
        "panik_dhoro" | "প্যানিক_ধরো" => "catch_unwind",
        "simd_memchr" | "সিমড_মেমচর" => "memchr_simd",
        "boraddo" | "বরাদ্দ" => "std_alloc",
        "lekha_bait_theke" | "লেখা_বাইট_থেকে" => "str_from_bytes",
        "ekhon_ms" | "এখন_মিসে" => "now_ms",
        "deyal_ekhon_ms" | "দেয়াল_এখন_মিসে" => "wall_now_ms",
        "shomoy_thamao" | "সময়_থামাও" => "time_pause",
        "shomoy_chalao" | "সময়_চালাও" => "time_resume",
        "shomoy_egao" | "সময়_এগোও" => "time_advance",
        "shomoy_theme_ki" | "সময়_থেমে_কি" => "time_is_paused",
        "malik_lekha_notun" | "মালিক_লেখা_নতুন" => "owned_str_new",
        "malik_lekha_bait_theke" | "মালিক_লেখা_বাইট_থেকে" => {
            "owned_str_from_bytes"
        }
        "malik_lekha_lekha_theke" | "মালিক_লেখা_লেখা_থেকে" => {
            "owned_str_from_str"
        }
        "malik_lekha_thikana" | "মালিক_লেখা_ঠিকানা" => {
            "owned_str_ptr"
        }
        "malik_lekha_doirgho" | "মালিক_লেখা_দৈর্ঘ্য" => {
            "owned_str_len"
        }
        "malik_lekha_dekho" | "মালিক_লেখা_দেখো" => "owned_str_as_str",
        "malik_lekha_mukto" | "মালিক_লেখা_মুক্ত" => "owned_str_free",
        "mukto" | "মুক্ত" => "std_free",
        "boraddo_prosar" | "বরাদ্দ_প্রসার" => "std_extend",
        "kaj_thikana" | "কাজের_ঠিকানা" => "fn_addr",
        "kaj_code" | "কাজ_কোড" => "fn_code",
        "kaj_poribesh" | "কাজ_পরিবেশ" => "fn_env",
        "thikana_dako0" | "ঠিকানা_ডাকো০" => "call_ptr0",
        "thikana_dako1" | "ঠিকানা_ডাকো১" => "call_ptr1",
        "thikana_dako2" | "ঠিকানা_ডাকো২" => "call_ptr2",
        "thikana_dako3" | "ঠিকানা_ডাকো৩" => "call_ptr3",
        "memchr_lekha" | "মেমচর_লেখা" => "memchr_str",
        "memchr_nijlekha" | "মেমচর_নিজলেখা" => "memchr_string",
        "memchr_nijlekha_theke" | "মেমচর_নিজলেখা_থেকে" => {
            "memchr_string_from"
        }
        // env pointer forms (std/env.prr)
        "poribesh_nao_thikana" | "পরিবেশ_নাও_ঠিকানা" => "env_get_ptr",
        "poribesh_achhe_ki_thikana" | "পরিবেশ_আছে_কি_ঠিকানা" => {
            "env_has_ptr"
        }
        "poribesh_stor_obostha_thikana" | "পরিবেশ_স্তর_অবস্থা_ঠিকানা" => {
            "env_overlay_state_ptr"
        }
        // threads / mutex / atomic / channel (std/thread.prr)
        "suta_chalu" | "সুতা_চালু" => "thread_spawn",
        "suta_chalu_akar" | "সুতা_চালু_আকার" => "thread_spawn_sized",
        "suta_moro" | "সুতা_মোড়ো" => "thread_wrap",
        "suta_khali" | "সুতা_খালি" => "thread_empty",
        "suta_jogdan" | "সুতা_যোগদান" => "thread_join",
        "suta_chere_dao" | "সুতা_ছেড়ে_দাও" => "thread_detach",
        "suta_chhar" | "সুতা_ছাড়" => "thread_yield",
        "suta_ghum_ms" | "সুতা_ঘুম_মিলি" => "thread_sleep_ms",
        "suta_sthanio_nao" | "সুতা_স্থানীয়_নাও" => {
            "thread_local_get"
        }
        "suta_sthanio_bosao" | "সুতা_স্থানীয়_বসাও" => {
            "thread_local_set"
        }
        "tala_notun" | "তালা_নতুন" => "mutex_new",
        "tala_shuru" | "তালা_শুরু" => "mutex_init",
        "tala_lagao" | "তালা_লাগাও" => "mutex_lock",
        "tala_chesta" | "তালা_চেষ্টা" => "mutex_try_lock",
        "tala_kholo" | "তালা_খোলো" => "mutex_unlock",
        "tala_mukto" | "তালা_মুক্ত" => "mutex_free",
        "paromanu_notun" | "পরমাণু_নতুন" => "atomic_new",
        "paromanu_shuru" | "পরমাণু_শুরু" => "atomic_init",
        "paromanu_nao" | "পরমাণু_নাও" => "atomic_get",
        "paromanu_boshao" | "পরমাণু_বসাও" => "atomic_set",
        "paromanu_jog_nao" | "পরমাণু_যোগ_নাও" => "atomic_fetch_add",
        "paromanu_biyog_nao" | "পরমাণু_বিয়োগ_নাও" => {
            "atomic_fetch_sub"
        }
        "paromanu_mil_bodol" | "পরমাণু_মিল_বদল" => {
            "atomic_compare_exchange"
        }
        "paromanu_odal_bodol" | "পরমাণু_অদল_বদল" => "atomic_swap_value",
        "paromanu_mukto" | "পরমাণু_মুক্ত" => "atomic_free",
        "channel_notun" | "চ্যানেল_নতুন" => "channel_new",
        "channel_shuru" | "চ্যানেল_শুরু" => "channel_init",
        "channel_pathao" | "চ্যানেল_পাঠাও" => "channel_send",
        "channel_nao" | "চ্যানেল_নাও" => "channel_recv",
        "channel_bondho" | "চ্যানেল_বন্ধ" => "channel_close",
        "channel_mukto" | "চ্যানেল_মুক্ত" => "channel_free",
        // iterators (std/vec.prr)
        "porisor_shuru" | "পরিসর_শুরু" => "range_iter",
        "vektor_punorabritti_shuru" | "ভেক্টর_পুনরাবৃত্তি_শুরু" => {
            "vec_iter"
        }
        "punorabritti_rupantor" | "পুনরাবৃত্তি_রূপান্তর" => {
            "iter_map"
        }
        "punorabritti_chhakni" | "পুনরাবৃত্তি_ছাঁকনি" => {
            "iter_filter"
        }
        "punorabritti_bhaj" | "পুনরাবৃত্তি_ভাঁজ" => "iter_fold",
        "punorabritti_gonona" | "পুনরাবৃত্তি_গণনা" => "iter_count",
        "punorabritti_songroho" | "পুনরাবৃত্তি_সংগ্রহ" => {
            "iter_collect"
        }
        // process (std/process.prr)
        "prokriya_chalao" | "প্রক্রিয়া_চালাও" => "process_run",
        "prokriya_input_chalao" | "প্রক্রিয়া_ইনপুট_চালাও" => {
            "process_run_input"
        }
        "prokriya_obostha" | "প্রক্রিয়া_অবস্থা" => {
            "process_status"
        }
        "prokriya_shuru" | "প্রক্রিয়া_শুরু" => "process_spawn",
        "prokriya_dhore_shuru" | "প্রক্রিয়া_ধরে_শুরু" => {
            "process_spawn_capture"
        }
        "prokriya_ber_hao" | "প্রক্রিয়া_বের_হও" => "process_exit",
        "shontan_notun" | "সন্তান_নতুন" => "child_new",
        "shontan_pid" | "সন্তান_পিড" => "child_pid",
        "shontan_poro" | "সন্তান_পড়ো" => "child_read",
        "shontan_opekkha" | "সন্তান_অপেক্ষা" => "child_wait",
        "shontan_maro" | "সন্তান_মারো" => "child_kill",
        // fs (std/fs.prr)
        "failtottho_notun" | "ফাইলতথ্য_নতুন" => "file_info_new",
        "fail_tottho" | "ফাইল_তথ্য" => "file_info",
        "failtottho_nijlekha" | "ফাইলতথ্য_নিজলেখা" => {
            "file_info_string"
        }
        "failtottho_fail_ki" | "ফাইলতথ্য_ফাইল_কি" => {
            "file_info_is_file"
        }
        "failtottho_dir_ki" | "ফাইলতথ্য_ডির_কি" => "file_info_is_dir",
        "failtottho_link_ki" | "ফাইলতথ্য_লিংক_কি" => {
            "file_info_is_link"
        }
        "failtottho_akar" | "ফাইলতথ্য_আকার" => "file_info_size",
        "failtottho_inode" | "ফাইলতথ্য_ইনোড" => "file_info_ino",
        "failtottho_jontro" | "ফাইলতথ্য_যন্ত্র" => "file_info_dev",
        "failtottho_bodolsomoy" | "ফাইলতথ্য_বদলসময়" => {
            "file_info_mtime"
        }
        "failtottho_probeshsomoy" | "ফাইলতথ্য_প্রবেশসময়" => {
            "file_info_atime"
        }
        "failtottho_obosthabodolsomoy" | "ফাইলতথ্য_অবস্থাবদলসময়" => {
            "file_info_ctime"
        }
        "stat_bodolsomoy" | "স্ট্যাট_বদলসময়" => "stat_mtime",
        "stat_probeshsomoy" | "স্ট্যাট_প্রবেশসময়" => {
            "stat_atime"
        }
        "stat_obosthabodolsomoy" | "স্ট্যাট_অবস্থাবদলসময়" => {
            "stat_ctime"
        }
        "poth_dir_ki" | "পথ_ডির_কি" => "path_is_dir",
        "poth_fail_ki" | "পথ_ফাইল_কি" => "path_is_file",
        "poth_link_ki" | "পথ_লিংক_কি" => "path_is_link",
        "dir_talika" | "ডির_তালিকা" => "dir_list",
        "dir_talika_nijlekha" | "ডির_তালিকা_নিজলেখা" => {
            "dir_list_string"
        }
        "dirpathok_notun" | "ডিরপাঠক_নতুন" => "dir_reader_new",
        "dir_kholo" | "ডির_খোলো" => "dir_open",
        "dir_poroborti" | "ডির_পরবর্তী" => "dir_next",
        "dir_inode" | "ডির_ইনোড" => "dir_entry_ino",
        "dir_bondho" | "ডির_বন্ধ" => "dir_close",
        "dir_banao" | "ডির_বানাও" => "mkdir",
        "dir_muchho" | "ডির_মুছো" => "rmdir",
        "bortoman_dir" | "বর্তমান_ডির" => "cwd",
        "failpathok_notun" | "ফাইলপাঠক_নতুন" => "file_reader_new",
        "failpathok_kholo" | "ফাইলপাঠক_খোলো" => "file_reader_open",
        "failpathok_poro" | "ফাইলপাঠক_পড়ো" => "file_reader_read",
        "failmanchitro_notun" | "ফাইলমানচিত্র_নতুন" => {
            "file_map_new"
        }
        "failmanchitro_kholo" | "ফাইলমানচিত্র_খোলো" => {
            "file_map_open"
        }
        "failmanchitro_bait" | "ফাইলমানচিত্র_বাইট" => {
            "file_map_byte"
        }
        "failmanchitro_nokol" | "ফাইলমানচিত্র_নকল" => "file_map_copy",
        "juktisomuho_gona" | "যুক্তিসমূহ_গণনা" => "args_count",
        "jukti_doirgho" | "যুক্তি_দৈর্ঘ্য" => "arg_len",
        "jukti_nokol" | "যুক্তি_নকল" => "arg_copy",
        "jukti_mil" | "যুক্তি_মিল" => "arg_eq",
        "juktisomuho_sob" | "যুক্তিসমূহ_সব" => "args_all",
        "signal_upekkha" | "সিগন্যাল_উপেক্ষা" => "signal_ignore",
        "signal_sadharon" | "সিগন্যাল_সাধারণ" => "signal_default",
        "sigpipe_upekkha" | "সিগপাইপ_উপেক্ষা" => "sigpipe_ignore",
        // websocket (std/websocket.prr)
        "websocket_grohon_chabi" | "ওয়েবসকেট_গ্রহণ_চাবি" => {
            "ws_accept_key"
        }
        "websocket_frame_banao" | "ওয়েবসকেট_ফ্রেম_বানাও" => {
            "ws_encode_frame"
        }
        "websocket_klayent_notun" | "ওয়েবসকেট_ক্লায়েন্ট_নতুন" => {
            "ws_client_new"
        }
        "websocket_jog_ache" | "ওয়েবসকেট_যোগ_আছে" => {
            "ws_is_connected"
        }
        "websocket_lekha_pathao" | "ওয়েবসকেট_লেখা_পাঠাও" => {
            "ws_send_text"
        }
        "websocket_barta_nao" | "ওয়েবসকেট_বার্তা_নাও" => {
            "ws_recv_message"
        }
        "websocket_barta_doirgho" | "ওয়েবসকেট_বার্তা_দৈর্ঘ্য" => {
            "ws_recv_len"
        }
        "websocket_bondho" | "ওয়েবসকেট_বন্ধ" => "ws_close",
        "websocket_code_diye_bondho" | "ওয়েবসকেট_কোড_দিয়ে_বন্ধ" => {
            "ws_close_with"
        }
        "websocket_pathano_shuru" | "ওয়েবসকেট_পাঠানো_শুরু" => {
            "ws_send_begin"
        }
        "websocket_pathano_bait" | "ওয়েবসকেট_পাঠানো_বাইট" => {
            "ws_send_push"
        }
        "websocket_ping_pathao" | "ওয়েবসকেট_পিং_পাঠাও" => {
            "ws_send_ping"
        }
        "websocket_poth_boshao" | "ওয়েবসকেট_পথ_বসাও" => {
            "ws_set_path"
        }
        "websocket_header_jog" | "ওয়েবসকেট_হেডার_যোগ" => {
            "ws_add_header"
        }
        "websocket_subprotocol_boshao" | "ওয়েবসকেট_সাবপ্রোটোকল_বসাও" => {
            "ws_set_subprotocol"
        }
        "websocket_shomoy_shima_ms_boshao" | "ওয়েবসকেট_সময়সীমা_মিলি_বসাও" => {
            "ws_set_timeout_ms"
        }
        "websocket_jog" | "ওয়েবসকেট_যোগ" => "ws_connect",
        "websocket_jog_ca" | "ওয়েবসকেট_যোগ_সিএ" => "ws_connect_ca",
        "websocket_abar_jog" | "ওয়েবসকেট_আবার_যোগ" => {
            "ws_reconnect"
        }
        "websocket_shesh_bondho_code" | "ওয়েবসকেট_শেষ_বন্ধ_কোড" => {
            "ws_last_close_code"
        }
        _ => return None,
    })
}

/// Resolve any spelling to the modelled entry, if one exists.
pub fn lookup_std(name: &str) -> Option<&'static StdFn> {
    std_fn(name).or_else(|| canonical_std(name).and_then(std_fn))
}

/// Modelled names that are compiler builtins (or legacy
/// reference-only names), not definitions spliced from the std
/// tree by `use std;`. LANGUAGE.md: "Builtin names are likewise
/// shadowable: a local, user function or generic template named
/// `arg`/`jukti`/`যুক্তি`, `argc`/`jukti_gona`/`যুক্তিগণনা`,
/// `load64`, ... wins at call sites". Defining one of these is
/// therefore never a std collision, with or without `use std;`.
/// Every other modelled name is a real `std/*.prr` definition
/// (verified against the tree: `eprint_i64` is `std/io.prr`),
/// so a user definition under `use std;` collides with the
/// spliced definition in the assembly compiler.
pub fn is_shadowable_builtin(canonical: &str) -> bool {
    matches!(
        canonical,
        "arg"
            | "argc"
            | "atomic_add"
            | "atomic_cas"
            | "atomic_load"
            | "atomic_store"
            | "atomic_swap"
            | "bits_f32"
            | "bits_f64"
            | "call_ptr0"
            | "call_ptr1"
            | "call_ptr2"
            | "call_ptr3"
            | "cast"
            | "catch_unwind"
            | "char_code"
            | "char_from_code"
            | "char_of"
            | "cpu_pause"
            | "f32_bits"
            | "f64_bits"
            | "fence"
            | "fn_addr"
            | "fn_code"
            | "fn_env"
            | "forget"
            | "load64"
            | "load64_byte"
            | "load8"
            | "memchr_simd"
            | "memcpy"
            | "panic"
            | "parse_i64"
            | "popcnt"
            | "print_bool"
            | "println_bool"
            | "runtime_cell"
            | "stat_mtime"
            | "store64"
            | "store64_byte"
            | "store8"
            | "str_len"
            | "str_ptr"
            | "string_push"
            | "string_slice"
            | "syscall"
            | "syscall6"
            | "thread_spawn"
            | "thread_spawn_sized"
            | "trap"
            | "tzcnt"
            | "vec_slice"
            | "vec_slice_mut"
            | "wrapping_add"
            | "wrapping_mul"
            | "wrapping_neg"
            | "wrapping_shl"
            | "wrapping_shr"
            | "wrapping_sub"
    )
}

/// The std module file that defines a modelled name, for the
/// io surface where the origin is certain (`std/io.prr`).
/// `None` for the rest of the modelled surface: the diagnostic
/// then names `use std` without inventing a file.
pub fn std_origin_module(canonical: &str) -> Option<&'static str> {
    match canonical {
        "print" | "println" | "eprint" | "eprintln" | "print_i64" | "println_i64"
        | "eprint_i64" | "eprintln_i64" | "print_f64" | "println_f64" | "parse_f64" => {
            Some("std/io.prr")
        }
        _ => None,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn table_names_unique_and_aliases_resolve() {
        let mut names: Vec<&str> = STD_FNS.iter().map(|s| s.name).collect();
        names.sort_unstable();
        names.dedup();
        assert_eq!(names.len(), STD_FNS.len());
        assert_eq!(
            lookup_std("vektor_dhokao").map(|s| s.name),
            Some("vec_push")
        );
        assert_eq!(lookup_std("ভেক্টর_ঢোকাও").map(|s| s.name), Some("vec_push"));
        assert_eq!(
            lookup_std("gonit_borgomul").map(|s| s.name),
            Some("math_sqrt")
        );
        // pin / vec_data_ptr trilingual spellings (std/safety.prr,
        // std/vec.prr) resolve to the modelled entries.
        assert_eq!(lookup_std("pin_nao").map(|s| s.name), Some("pin_mut"));
        assert_eq!(lookup_std("পিন_নাও").map(|s| s.name), Some("pin_mut"));
        assert_eq!(
            lookup_std("pin_bodlano").map(|s| s.name),
            Some("pin_get_mut")
        );
        assert_eq!(lookup_std("পিন_দেখো").map(|s| s.name), Some("pin_as_ref"));
        assert_eq!(
            lookup_std("pin_baksho_notun").map(|s| s.name),
            Some("pin_box_new")
        );
        assert_eq!(
            lookup_std("পিন_বাক্স_নাও").map(|s| s.name),
            Some("pin_box_get")
        );
        assert_eq!(
            lookup_std("vektor_tottho_thikana").map(|s| s.name),
            Some("vec_data_ptr")
        );
        assert_eq!(
            lookup_std("ভেক্টর_তথ্য_ঠিকানা").map(|s| s.name),
            Some("vec_data_ptr")
        );
        assert!(lookup_std("vec_sort").is_none());
        assert!(lookup_std("string_split").is_none());
    }

    #[test]
    fn diagnostic_families_never_shadow_modelled() {
        assert!(is_diagnostic_std("json_parse"));
        assert!(is_diagnostic_std("sqlite_exec"));
        assert!(is_diagnostic_std("tls_connect"));
        assert!(is_diagnostic_std("regex_new"));
        assert!(is_diagnostic_std("http_get"));
        assert!(!is_diagnostic_std("file_write"));
        assert!(!is_diagnostic_std("arg"));
        assert!(!is_diagnostic_std("arg_len"));
    }
}
