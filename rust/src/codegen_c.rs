//! C11 code generation from the reference IR.
//!
//! Owner ruling 2026-12-22: the assembly compiler is retired and
//! this Rust compiler is the Pirbaba product, so the IR needs a
//! native backend. This module is that backend's first slice: one
//! self-contained C11 translation unit emitted from `IrModule`
//! only (never from the AST), following the sketch in
//! `docs/CODEGEN_DESIGN.md`. The IR stays the single semantics
//! bottleneck: compiled-C behaviour must agree with the IR
//! interpreter (`ir::run_module`) on stdout, exit code and trap
//! presence, which makes `run-ir` vs compiled-C another
//! behaviour-equality differential of the same shape as AST-vs-IR.
//!
//! Value model: a tagged `PrValue` mirroring `IrValue` one-to-one
//! (int / bool / float / char / string / struct / enum / array /
//! map / box / tuple / ref / closure / fn-ref / unit). Variable
//! slots hold references to heap cells (`PrCell`), exactly the
//! IR memory model, so aliasing, closure capture and `&mut self`
//! need no special casing. Struct fields, array elements and map
//! values are cells; enum payloads and tuple lanes are plain
//! values, as in `IrValue`.
//!
//! Memory: **no GC and no freeing — leak-on-exit is accepted** for
//! this slice. Every allocation lives until process exit; growth
//! is NOT bounded by the interpreters' step limit (native code
//! carries no step accounting; a long-running allocating program
//! will grow until exit). Call depth is capped at 2,000.
//! Refcounting/GC is a later slice if long-running programs need
//! it; nothing here pretends otherwise.
//!
//! Semantics mirrored from the IR interpreter, including its
//! quirks, because the differential is against `run_module`:
//! checked `+ - * / %` and unary `-` trap on overflow, division
//! by zero traps, shift amounts outside `0..64` trap, bounds
//! violations trap; every trap prints its message to stderr and
//! exits 101. `print`/`eprint` (and the `println` family) all
//! write to **stdout**, exactly as the IR interpreter records
//! them; if the product later splits stderr, both sides move
//! together. Float display is `%.6f` with Rust spellings for
//! NaN/infinity. Method calls dispatch at runtime on the
//! receiver's tagged type name through the module method table
//! (exact type first, `"*"` trait-default fallback), then the
//! Phase 1 std stubs (`String::push_str`/`push`, `Vec::push`/
//! `pop`), then trap — the same order as `Exec::call_method`.
//!
//! Unsupported or malformed shapes are a `Diag` at emit time,
//! never a panic and never a silent stub: a module with no `main`,
//! references to unknown functions/consts/methods, builtins
//! outside the Phase 1 IR subset, unknown operators, dangling
//! block targets and out-of-range locals all diagnose. The
//! integrator wires this module into `lib.rs` and the CLI; this
//! file only provides [`emit_c`].

use crate::ir::{InstrKind, IrConst, IrModule, IrType, Operand, ReceiverKind, Terminator};
use crate::lexer::Diag;
use std::collections::{HashMap, HashSet};

/// Std builtins the IR interpreter implements (Phase 1 surface
/// widened with Vec/Map/Box/math, `IR_BUILTINS` in `ir.rs`, kept
/// in the same order). `CallBuiltin` names outside this set
/// are an emit-time diagnostic. The order defines the `PR_B_*`
/// codes in the emitted C; the C `switch` keys on the macro names
/// generated from this list, so the two cannot silently drift.
const BUILTINS: &[&str] = &[
    "arg",
    "arg_copy",
    "arg_eq",
    "arg_len",
    "argc",
    "args_all",
    "args_count",
    "atomic_add",
    "atomic_cas",
    "atomic_compare_exchange",
    "atomic_fetch_add",
    "atomic_fetch_sub",
    "atomic_free",
    "atomic_get",
    "atomic_init",
    "atomic_load",
    "atomic_new",
    "atomic_set",
    "atomic_store",
    "atomic_swap",
    "atomic_swap_value",
    "bits_f32",
    "bits_f64",
    "box_free",
    "box_get",
    "box_init",
    "box_new",
    "box_set",
    "call_ptr0",
    "call_ptr1",
    "call_ptr2",
    "call_ptr3",
    "cast",
    "catch_unwind",
    "cell_get",
    "cell_new",
    "cell_set",
    "channel_close",
    "channel_free",
    "channel_init",
    "channel_new",
    "channel_recv",
    "channel_send",
    "char_code",
    "char_from_code",
    "char_of",
    "checked_add",
    "checked_mul",
    "checked_sub",
    "child_kill",
    "child_new",
    "child_pid",
    "child_read",
    "child_wait",
    "cpu_pause",
    "cwd",
    "dir_close",
    "dir_entry_ino",
    "dir_list",
    "dir_list_string",
    "dir_next",
    "dir_open",
    "dir_reader_new",
    "env_count",
    "env_generation",
    "env_get",
    "env_get_ptr",
    "env_has",
    "env_has_ptr",
    "env_overlay_state",
    "env_overlay_state_ptr",
    "env_remove",
    "env_set",
    "env_vars",
    "eprint",
    "eprint_i64",
    "eprintln",
    "eprintln_i64",
    "f32_bits",
    "f64_bits",
    "fence",
    "file_exists",
    "file_info",
    "file_info_atime",
    "file_info_ctime",
    "file_info_dev",
    "file_info_ino",
    "file_info_is_dir",
    "file_info_is_file",
    "file_info_is_link",
    "file_info_mtime",
    "file_info_new",
    "file_info_size",
    "file_info_string",
    "file_map_byte",
    "file_map_copy",
    "file_map_new",
    "file_map_open",
    "file_read",
    "file_reader_new",
    "file_reader_open",
    "file_reader_read",
    "file_remove",
    "file_write",
    "file_write_bytes",
    "fn_addr",
    "fn_code",
    "fn_env",
    "forget",
    "home_dir",
    "is_terminal",
    "iter_collect",
    "iter_count",
    "iter_filter",
    "iter_fold",
    "iter_map",
    "load64",
    "load64_byte",
    "load8",
    "map_clear",
    "map_contains",
    "map_free",
    "map_get",
    "map_get_ref",
    "map_init",
    "map_len",
    "map_new",
    "map_put",
    "map_put_ref",
    "map_remove",
    "math_abs",
    "math_acos",
    "math_asin",
    "math_atan",
    "math_ceil",
    "math_cos",
    "math_e",
    "math_exp",
    "math_fact",
    "math_floor",
    "math_ln",
    "math_log10",
    "math_nan",
    "math_pi",
    "math_pow",
    "math_sin",
    "math_sqrt",
    "math_tan",
    "memchr_simd",
    "memchr_str",
    "memchr_string",
    "memchr_string_from",
    "memcpy",
    "mkdir",
    "mutex_free",
    "mutex_init",
    "mutex_lock",
    "mutex_new",
    "mutex_try_lock",
    "mutex_unlock",
    "panic",
    "parse_f64",
    "parse_i64",
    "path_is_dir",
    "path_is_file",
    "path_is_link",
    "phantom_data",
    "phantom_fn",
    "phantom_pinned",
    "pin_as_ref",
    "pin_box_get",
    "pin_box_new",
    "pin_get_mut",
    "pin_mut",
    "popcnt",
    "print",
    "print_bool",
    "print_f64",
    "print_i64",
    "print_string",
    "println",
    "println_bool",
    "println_f64",
    "println_i64",
    "println_string",
    "process_exit",
    "process_run",
    "process_run_input",
    "process_spawn",
    "process_spawn_capture",
    "process_status",
    "range_iter",
    "rmdir",
    "runtime_cell",
    "signal_default",
    "signal_ignore",
    "sigpipe_ignore",
    "stat_atime",
    "stat_ctime",
    "stat_mtime",
    "std_alloc",
    "std_extend",
    "std_free",
    "stderr_is_terminal",
    "stdin_is_terminal",
    "stdout_is_terminal",
    "store64",
    "store64_byte",
    "store8",
    "str_char_at",
    "str_char_count",
    "str_len",
    "str_lowercase",
    "str_ptr",
    "str_uppercase",
    "str_utf8_valid",
    "string_append_range",
    "string_as_str",
    "string_byte",
    "string_byte_at",
    "string_char_at",
    "string_char_count",
    "string_clear",
    "string_data_ptr",
    "string_eq_str",
    "string_free",
    "string_init",
    "string_len",
    "string_lowercase",
    "string_new",
    "string_pop_byte",
    "string_push",
    "string_push_byte",
    "string_push_char",
    "string_push_str",
    "string_slice",
    "str_from_bytes",
    "now_ms",
    "wall_now_ms",
    "time_pause",
    "time_resume",
    "time_advance",
    "time_is_paused",
    "string_truncate",
    "string_uppercase",
    "string_utf8_valid",
    "syscall",
    "syscall6",
    "temp_dir",
    "terminal_height",
    "terminal_width",
    "thread_detach",
    "thread_empty",
    "thread_join",
    "thread_local_get",
    "thread_local_set",
    "thread_sleep_ms",
    "thread_spawn",
    "thread_spawn_sized",
    "thread_wrap",
    "thread_yield",
    "trap",
    "tzcnt",
    "unicode_is_alnum",
    "unicode_is_alpha",
    "unicode_is_digit",
    "unicode_is_lower",
    "unicode_is_mark",
    "unicode_is_space",
    "unicode_is_upper",
    "unicode_is_word",
    "unicode_to_lower",
    "unicode_to_upper",
    "unicode_utf8_len",
    "unicode_version",
    "vec_at",
    "vec_clear",
    "vec_data_ptr",
    "vec_free",
    "vec_get",
    "vec_get_ref",
    "vec_init",
    "vec_iter",
    "vec_len",
    "vec_new",
    "vec_pop",
    "vec_pop_ref",
    "vec_push",
    "vec_push_ref",
    "vec_set",
    "vec_set_ref",
    "vec_slice",
    "vec_slice_mut",
    "wrapping_add",
    "wrapping_mul",
    "wrapping_neg",
    "wrapping_shl",
    "wrapping_shr",
    "wrapping_sub",
    "ws_accept_key",
    "ws_add_header",
    "ws_client_new",
    "ws_close",
    "ws_close_with",
    "ws_connect",
    "ws_connect_ca",
    "ws_encode_frame",
    "ws_is_connected",
    "ws_last_close_code",
    "ws_reconnect",
    "ws_recv_len",
    "ws_recv_message",
    "ws_send_begin",
    "ws_send_ping",
    "ws_send_push",
    "ws_send_text",
    "ws_set_path",
    "ws_set_subprotocol",
    "ws_set_timeout_ms",
    "await_value",
    "block_on",
    "spawn_task",
    "ready_task",
    "sleep_task",
    "yield_task",
    "cancel_task",
    "task_is_finished",
    "task_is_cancelled",
    "select2",
    "select3",
    "select4",
];

/// Binary operators the IR interpreter implements (`arith` +
/// comparisons in `ir.rs`), mapped to the emitted runtime codes.
const BINARY_OPS: &[(&str, &str)] = &[
    ("+", "PR_OP_ADD"),
    ("-", "PR_OP_SUB"),
    ("*", "PR_OP_MUL"),
    ("/", "PR_OP_DIV"),
    ("%", "PR_OP_REM"),
    ("&", "PR_OP_AND"),
    ("|", "PR_OP_OR"),
    ("^", "PR_OP_XOR"),
    ("<<", "PR_OP_SHL"),
    (">>", "PR_OP_SHR"),
    ("==", "PR_OP_EQ"),
    ("!=", "PR_OP_NE"),
    ("<", "PR_OP_LT"),
    ("<=", "PR_OP_LE"),
    (">", "PR_OP_GT"),
    (">=", "PR_OP_GE"),
];

fn diag(msg: String) -> Diag {
    Diag::new(0, 0, msg)
}

/// Quote `s` as a C string literal. Bytes outside printable ASCII
/// (and `?`, to stay clear of trigraphs) become 3-digit octal
/// escapes, so Bangla names/messages survive byte-exactly and an
/// escape can never swallow a following digit.
/// Overload signature token for one parameter type; the C
/// dispatcher scores argument values against these tokens.
fn sig_token(ty: &IrType) -> String {
    match ty {
        IrType::I64 => "i64".to_string(),
        IrType::F64 => "f64".to_string(),
        IrType::Bool => "bool".to_string(),
        IrType::Char => "char".to_string(),
        IrType::Str => "String".to_string(),
        IrType::Unit => "unit".to_string(),
        IrType::Named(name) => name.split('<').next().unwrap_or(name).to_string(),
        IrType::Ref(inner, _) => format!("&{}", sig_token(inner)),
        IrType::Ptr(inner, _) => format!("*{}", sig_token(inner)),
        IrType::Array(..) => "Vec".to_string(),
        IrType::Tuple(_) => "tuple".to_string(),
        IrType::Fn(..) => "fn".to_string(),
        IrType::Unknown => "?".to_string(),
    }
}

fn c_bytes(bytes: &[u8]) -> String {
    let mut out = String::with_capacity(bytes.len() + 2);
    out.push('"');
    for &b in bytes {
        match b {
            b'"' => out.push_str("\\\""),
            b'\\' => out.push_str("\\\\"),
            0x20..=0x7e if b != b'?' => out.push(b as char),
            _ => out.push_str(&format!("\\{b:03o}")),
        }
    }
    out.push('"');
    out
}

fn c_str(s: &str) -> String {
    let mut out = String::with_capacity(s.len() + 2);
    out.push('"');
    for &b in s.as_bytes() {
        match b {
            b'"' => out.push_str("\\\""),
            b'\\' => out.push_str("\\\\"),
            0x20..=0x7e if b != b'?' => out.push(b as char),
            _ => out.push_str(&format!("\\{b:03o}")),
        }
    }
    out.push('"');
    out
}

fn c_i64(v: i64) -> String {
    if v == i64::MIN {
        "INT64_MIN".to_string()
    } else {
        v.to_string()
    }
}

fn c_f64(v: f64) -> String {
    if v.is_nan() {
        "NAN".to_string()
    } else if v == f64::INFINITY {
        "INFINITY".to_string()
    } else if v == f64::NEG_INFINITY {
        "(-INFINITY)".to_string()
    } else {
        // 18 significant digits always round-trip an f64.
        format!("{v:.17e}")
    }
}

/// Sanitise a Pirbaba name for a C comment (names may be Bangla;
/// a hand-built module could contain `*/`, which must not break
/// out of the comment).
fn comment_name(name: &str) -> String {
    name.chars()
        .map(|c| {
            if c.is_ascii_alphanumeric() || matches!(c, '_' | ':' | '$' | '-' | ' ') {
                c
            } else {
                '?'
            }
        })
        .collect()
}

fn operand_expr(operand: &Operand) -> String {
    match operand {
        Operand::Local(id) => format!("v{id}"),
        Operand::Const(c) => match c {
            IrConst::Int(v) => format!("pr_int({})", c_i64(*v)),
            IrConst::Float(v) => format!("pr_float({})", c_f64(*v)),
            IrConst::Bool(v) => format!("pr_bool({})", if *v { 1 } else { 0 }),
            IrConst::Char(ch) => format!("pr_char({})", *ch as u32),
            IrConst::Str(s) => format!("pr_str_lit({}, {})", c_bytes(s), s.len()),
            IrConst::Unit => "pr_unit()".to_string(),
        },
    }
}

/// Argument array expression plus its length. Compound literals
/// have automatic storage at block scope; callees copy what they
/// keep, so nothing dangles.
fn args_expr(args: &[Operand]) -> (String, usize) {
    if args.is_empty() {
        ("NULL".to_string(), 0)
    } else {
        let inner: Vec<String> = args.iter().map(operand_expr).collect();
        (format!("(PrValue[]){{{}}}", inner.join(", ")), args.len())
    }
}

struct Emitter {
    fn_index: HashMap<String, usize>,
    const_index: HashMap<String, usize>,
}

impl Emitter {
    fn instr_expr(&self, kind: &InstrKind) -> String {
        match kind {
            InstrKind::Alloc(_) => "pr_ref(pr_cell_new(pr_unit()))".to_string(),
            InstrKind::Load(place) => format!("pr_deref({})", operand_expr(place)),
            InstrKind::Store {
                place,
                value,
                through_ref,
            } => format!(
                "pr_store({}, {}, {})",
                operand_expr(place),
                operand_expr(value),
                if *through_ref { 1 } else { 0 }
            ),
            InstrKind::GlobalRef(name) => {
                let idx = self.const_index.get(name).copied().unwrap_or(0);
                format!("pr_global_ref({idx}, {})", c_str(name))
            }
            InstrKind::Copy(value) => operand_expr(value),
            InstrKind::Binary { op, lhs, rhs } => {
                let code = BINARY_OPS
                    .iter()
                    .find(|(name, _)| *name == op.as_str())
                    .map(|(_, code)| *code)
                    .unwrap_or("PR_OP_ADD");
                format!(
                    "pr_binary({code}, {}, {})",
                    operand_expr(lhs),
                    operand_expr(rhs)
                )
            }
            InstrKind::Unary { op, arg } => match op.as_str() {
                "-" => format!("pr_neg({})", operand_expr(arg)),
                "!" => format!("pr_bool(!pr_truthy({}))", operand_expr(arg)),
                // "truthy" (validated); anything else diagnosed earlier.
                _ => format!("pr_bool(pr_truthy({}))", operand_expr(arg)),
            },
            InstrKind::Cast { ty, arg } => {
                let kind = match ty {
                    IrType::Ptr(..) => "PR_CAST_PTR",
                    IrType::F64 => "PR_CAST_FLOAT",
                    IrType::Bool => "PR_CAST_BOOL",
                    IrType::Char => "PR_CAST_CHAR",
                    IrType::Named(name) => match name.as_str() {
                        "i8" => "PR_CAST_I8",
                        "i16" => "PR_CAST_I16",
                        "i32" => "PR_CAST_I32",
                        "u8" => "PR_CAST_U8",
                        "u16" => "PR_CAST_U16",
                        "u32" => "PR_CAST_U32",
                        _ => "PR_CAST_INT",
                    },
                    _ => "PR_CAST_INT",
                };
                format!("pr_cast({kind}, {})", operand_expr(arg))
            }
            InstrKind::CallDirect { func, args } => {
                let idx = self.fn_index.get(func).copied().unwrap_or(0);
                let (argv, argc) = args_expr(args);
                format!("pr_call_fn({idx}, {argv}, {argc}, NULL, 0)")
            }
            InstrKind::CallBuiltin { name, args } => {
                let (argv, argc) = args_expr(args);
                if let Some(func) = name.strip_prefix("make_future:") {
                    let idx = self.fn_index.get(func).copied().unwrap_or(0);
                    return format!("pr_make_future({idx}, {argv}, {argc})");
                }
                if name.starts_with("cleanup_push_drop:") {
                    let place = args
                        .first()
                        .map(operand_expr)
                        .unwrap_or_else(|| "pr_unit()".to_string());
                    return format!("pr_int(pr_cleanup_push_drop({place}))");
                }
                if let Some(func) = name.strip_prefix("cleanup_push_defer:") {
                    let idx = self.fn_index.get(func).copied().unwrap_or(0);
                    return format!("pr_int(pr_cleanup_push_defer({idx}, {argv}, {argc}))");
                }
                if name == "cleanup_pop" {
                    let token = args
                        .first()
                        .map(operand_expr)
                        .unwrap_or_else(|| "pr_int(0)".to_string());
                    return format!("pr_cleanup_pop(pr_as_int({token}))");
                }
                format!(
                    "pr_builtin(PR_B_{}, {argv}, {argc})",
                    name.to_ascii_uppercase()
                )
            }
            InstrKind::CallValue { callee, args } => {
                let (argv, argc) = args_expr(args);
                format!("pr_call_value({}, {argv}, {argc})", operand_expr(callee))
            }
            InstrKind::CallMethod {
                name,
                recv_place,
                recv,
                args,
            } => {
                let (argv, argc) = args_expr(args);
                format!(
                    "pr_call_method({}, {}, {}, {argv}, {argc})",
                    c_str(name),
                    operand_expr(recv_place),
                    operand_expr(recv)
                )
            }
            InstrKind::MakeStruct { name, fields } => {
                if fields.is_empty() {
                    format!("pr_make_struct({}, 0, NULL, NULL)", c_str(name))
                } else {
                    let names: Vec<String> = fields.iter().map(|(n, _)| c_str(n)).collect();
                    let values: Vec<String> = fields.iter().map(|(_, v)| operand_expr(v)).collect();
                    format!(
                        "pr_make_struct({}, {}, (const char *[]){{{}}}, (PrValue[]){{{}}})",
                        c_str(name),
                        fields.len(),
                        names.join(", "),
                        values.join(", ")
                    )
                }
            }
            InstrKind::MakeEnum {
                enum_name,
                variant,
                payload,
            } => match payload {
                Some(p) => format!(
                    "pr_make_enum({}, {}, {}, 1)",
                    c_str(enum_name),
                    c_str(variant),
                    operand_expr(p)
                ),
                None => format!(
                    "pr_make_enum({}, {}, pr_unit(), 0)",
                    c_str(enum_name),
                    c_str(variant)
                ),
            },
            InstrKind::MakeArray(elems) => {
                let (argv, argc) = args_expr(elems);
                format!("pr_make_array({argv}, {argc})")
            }
            InstrKind::ArrayRepeat { value, count } => format!(
                "pr_array_repeat({}, {})",
                operand_expr(value),
                c_i64(*count)
            ),
            InstrKind::MakeTuple(elems) => {
                let (argv, argc) = args_expr(elems);
                format!("pr_make_tuple({argv}, {argc})")
            }
            InstrKind::MakeRange {
                start,
                end,
                inclusive,
            } => format!(
                "pr_make_range({}, {}, {})",
                operand_expr(start),
                operand_expr(end),
                if *inclusive { 1 } else { 0 }
            ),
            InstrKind::MakeClosure { func, captures } => {
                let idx = self.fn_index.get(func).copied().unwrap_or(0);
                let (argv, argc) = args_expr(captures);
                format!("pr_make_closure({idx}, {argv}, {argc})")
            }
            InstrKind::MakeFnRef(name) => {
                let idx = self.fn_index.get(name).copied().unwrap_or(0);
                format!("pr_fnref({idx})")
            }
            InstrKind::FieldRef { base, field } => {
                format!("pr_field_ref({}, {})", operand_expr(base), c_str(field))
            }
            InstrKind::IndexRef { base, index } => format!(
                "pr_index_ref({}, {})",
                operand_expr(base),
                operand_expr(index)
            ),
            InstrKind::IndexValue { base, index } => format!(
                "pr_index_value({}, {})",
                operand_expr(base),
                operand_expr(index)
            ),
            InstrKind::Len(value) => format!("pr_len({})", operand_expr(value)),
            InstrKind::SnapshotArray(value) => {
                format!("pr_snapshot({})", operand_expr(value))
            }
            InstrKind::IsEnum(value) => format!("pr_is_enum({})", operand_expr(value)),
            InstrKind::IsVariant { value, variant } => {
                format!("pr_is_variant({}, {})", operand_expr(value), c_str(variant))
            }
            InstrKind::EnumPayload(value) => {
                format!("pr_enum_payload({})", operand_expr(value))
            }
            InstrKind::TupleElem { value, index } => {
                format!("pr_tuple_elem({}, {index})", operand_expr(value))
            }
            InstrKind::NormalizeTry(value) => {
                format!("pr_normalize_try({})", operand_expr(value))
            }
            InstrKind::DropValue { place, .. } => {
                format!("pr_drop_value({})", operand_expr(place))
            }
        }
    }

    fn emit_fn(&self, out: &mut String, index: usize, func: &crate::ir::IrFunction) {
        out.push_str(&format!(
            "\n/* @{} */\nstatic PrValue pr_fn_{index}(PrValue *args, int64_t nargs, PrCell **caps, int64_t ncaps) {{\n",
            comment_name(&func.name)
        ));
        out.push_str("    (void)nargs; (void)ncaps;\n");
        for local in 0..func.locals.len() {
            out.push_str(&format!("    PrValue v{local} = pr_unit();\n"));
        }
        // Captured cells first, then arguments, mirroring
        // `Exec::call_inner` slot pre-fill. Short arg/capture
        // lists leave the remaining slots unit, as there.
        for (i, local) in func.capture_locals.iter().enumerate() {
            out.push_str(&format!(
                "    if ({i} < ncaps) v{local} = pr_ref(caps[{i}]);\n"
            ));
        }
        for (i, local) in func.arg_locals.iter().enumerate() {
            out.push_str(&format!("    if ({i} < nargs) v{local} = args[{i}];\n"));
        }
        out.push_str(&format!("    goto bb{};\n", func.entry));
        for block in &func.blocks {
            out.push_str(&format!("bb{}:;\n", block.id));
            // No step accounting in native code: a compiled
            // product program must run long loops to completion
            // (the three-bars bench caught the interpreter's
            // 20M-step guard trapping a legit 200M loop). The
            // guard stays in the interpreters, where it bounds
            // fuzz/compare runs.
            for instr in &block.instrs {
                let expr = self.instr_expr(&instr.kind);
                match instr.dest {
                    Some(dest) => out.push_str(&format!("    v{dest} = {expr};\n")),
                    None => out.push_str(&format!("    (void)({expr});\n")),
                }
            }
            match &block.term {
                Terminator::Goto(next) => {
                    out.push_str(&format!("    goto bb{next};\n"));
                }
                Terminator::Branch {
                    cond,
                    then_block,
                    else_block,
                } => {
                    out.push_str(&format!(
                        "    if (pr_truthy({})) goto bb{then_block}; else goto bb{else_block};\n",
                        operand_expr(cond)
                    ));
                }
                Terminator::Return(value) => match value {
                    Some(operand) => {
                        out.push_str(&format!("    return {};\n", operand_expr(operand)));
                    }
                    None => out.push_str("    return pr_unit();\n"),
                },
                Terminator::Trap(msg) => {
                    out.push_str(&format!("    pr_trap({}); return pr_unit();\n", c_str(msg)));
                }
            }
        }
        out.push_str("}\n");
    }
}

/// Validate the module shape the emitter relies on. Collects every
/// problem instead of stopping at the first, like lowering does.
fn validate(module: &IrModule, emitter: &Emitter, errors: &mut Vec<Diag>) {
    if !emitter.fn_index.contains_key("main") {
        errors.push(diag(
            "codegen_c: no `main` function in module (empty or library-only module cannot emit a program)"
                .to_string(),
        ));
    }
    for (name, init) in &module.consts {
        if !emitter.fn_index.contains_key(init) {
            errors.push(diag(format!(
                "codegen_c: const `{name}` initializer `{init}` is not a function in the module"
            )));
        }
    }
    for ((type_name, method), mangled, _) in &module.methods {
        if !emitter.fn_index.contains_key(mangled) {
            errors.push(diag(format!(
                "codegen_c: method `{type_name}::{method}` target `{mangled}` is not a function in the module"
            )));
        }
    }
    for func in &module.functions {
        let nlocals = func.locals.len();
        let check_operand = |operand: &Operand, errors: &mut Vec<Diag>| {
            if let Operand::Local(id) = operand {
                if *id as usize >= nlocals {
                    errors.push(diag(format!(
                        "codegen_c: @{} uses local %{id} but declares {nlocals} locals",
                        func.name
                    )));
                }
            }
        };
        for local in func.capture_locals.iter().chain(func.arg_locals.iter()) {
            if *local as usize >= nlocals {
                errors.push(diag(format!(
                    "codegen_c: @{} pre-fills local %{local} but declares {nlocals} locals",
                    func.name
                )));
            }
        }
        if func.blocks.is_empty() {
            errors.push(diag(format!(
                "codegen_c: @{} has no basic blocks",
                func.name
            )));
            continue;
        }
        let mut block_ids: HashSet<u32> = HashSet::new();
        for block in &func.blocks {
            if !block_ids.insert(block.id) {
                errors.push(diag(format!(
                    "codegen_c: @{} has duplicate block bb{}",
                    func.name, block.id
                )));
            }
        }
        if !block_ids.contains(&func.entry) {
            errors.push(diag(format!(
                "codegen_c: @{} entry bb{} does not exist",
                func.name, func.entry
            )));
        }
        for block in &func.blocks {
            for instr in &block.instrs {
                if let Some(dest) = instr.dest {
                    if dest as usize >= nlocals {
                        errors.push(diag(format!(
                            "codegen_c: @{} writes local %{dest} but declares {nlocals} locals",
                            func.name
                        )));
                    }
                }
                validate_instr(func, &instr.kind, emitter, &check_operand, errors);
            }
            match &block.term {
                Terminator::Goto(next) => {
                    if !block_ids.contains(next) {
                        errors.push(diag(format!(
                            "codegen_c: @{} jumps to missing bb{next}",
                            func.name
                        )));
                    }
                }
                Terminator::Branch {
                    cond,
                    then_block,
                    else_block,
                } => {
                    check_operand(cond, errors);
                    for target in [then_block, else_block] {
                        if !block_ids.contains(target) {
                            errors.push(diag(format!(
                                "codegen_c: @{} branches to missing bb{target}",
                                func.name
                            )));
                        }
                    }
                }
                Terminator::Return(value) => {
                    if let Some(operand) = value {
                        check_operand(operand, errors);
                    }
                }
                Terminator::Trap(_) => {}
            }
        }
    }
}

fn validate_instr(
    func: &crate::ir::IrFunction,
    kind: &InstrKind,
    emitter: &Emitter,
    check_operand: &dyn Fn(&Operand, &mut Vec<Diag>),
    errors: &mut Vec<Diag>,
) {
    let check_all = |operands: &[Operand], errors: &mut Vec<Diag>| {
        for operand in operands {
            check_operand(operand, errors);
        }
    };
    let check_fn = |name: &str, what: &str, errors: &mut Vec<Diag>| {
        if !emitter.fn_index.contains_key(name) {
            errors.push(diag(format!(
                "codegen_c: @{} {what} unknown function `{name}`",
                func.name
            )));
        }
    };
    match kind {
        InstrKind::Alloc(_) => {}
        InstrKind::Load(place) | InstrKind::Copy(place) => check_operand(place, errors),
        InstrKind::Store { place, value, .. } => {
            check_operand(place, errors);
            check_operand(value, errors);
        }
        InstrKind::GlobalRef(name) => {
            if !emitter.const_index.contains_key(name) {
                errors.push(diag(format!(
                    "codegen_c: @{} references unknown const `{name}`",
                    func.name
                )));
            }
        }
        InstrKind::Binary { op, lhs, rhs } => {
            if !BINARY_OPS.iter().any(|(name, _)| *name == op.as_str()) {
                errors.push(diag(format!(
                    "codegen_c: @{} uses unknown binary operator `{op}`",
                    func.name
                )));
            }
            check_operand(lhs, errors);
            check_operand(rhs, errors);
        }
        InstrKind::Unary { op, arg } => {
            if !matches!(op.as_str(), "-" | "!" | "truthy") {
                errors.push(diag(format!(
                    "codegen_c: @{} uses unknown unary operator `{op}`",
                    func.name
                )));
            }
            check_operand(arg, errors);
        }
        InstrKind::Cast { arg, .. } => check_operand(arg, errors),
        InstrKind::CallDirect { func: callee, args } => {
            check_fn(callee, "calls", errors);
            check_all(args, errors);
        }
        InstrKind::CallBuiltin { name, args } => {
            if let Some(func) = name.strip_prefix("make_future:") {
                check_fn(func, "makes a future of", errors);
            } else if let Some(func) = name.strip_prefix("cleanup_push_defer:") {
                check_fn(func, "defers", errors);
            } else if name.starts_with("cleanup_push_drop:") || name == "cleanup_pop" {
                // Dynamic cleanup-stack registration (panic unwind).
            } else if !BUILTINS.contains(&name.as_str()) {
                errors.push(diag(format!(
                    "codegen_c: @{} calls builtin `{name}` outside the modelled std subset",
                    func.name
                )));
            }
            check_all(args, errors);
        }
        InstrKind::CallValue { callee, args } => {
            check_operand(callee, errors);
            check_all(args, errors);
        }
        InstrKind::CallMethod {
            recv_place,
            recv,
            args,
            ..
        } => {
            check_operand(recv_place, errors);
            check_operand(recv, errors);
            check_all(args, errors);
        }
        InstrKind::MakeStruct { fields, .. } => {
            for (_, value) in fields {
                check_operand(value, errors);
            }
        }
        InstrKind::MakeEnum { payload, .. } => {
            if let Some(payload) = payload {
                check_operand(payload, errors);
            }
        }
        InstrKind::MakeArray(elems) | InstrKind::MakeTuple(elems) => check_all(elems, errors),
        InstrKind::ArrayRepeat { value, .. } => check_operand(value, errors),
        InstrKind::MakeRange { start, end, .. } => {
            check_operand(start, errors);
            check_operand(end, errors);
        }
        InstrKind::MakeClosure {
            func: callee,
            captures,
        } => {
            check_fn(callee, "closes over", errors);
            check_all(captures, errors);
        }
        InstrKind::MakeFnRef(name) => check_fn(name, "references", errors),
        InstrKind::FieldRef { base, .. } => check_operand(base, errors),
        InstrKind::IndexRef { base, index } | InstrKind::IndexValue { base, index } => {
            check_operand(base, errors);
            check_operand(index, errors);
        }
        InstrKind::Len(value)
        | InstrKind::SnapshotArray(value)
        | InstrKind::IsEnum(value)
        | InstrKind::EnumPayload(value)
        | InstrKind::NormalizeTry(value) => check_operand(value, errors),
        InstrKind::DropValue { place, .. } => check_operand(place, errors),
        InstrKind::IsVariant { value, .. } => check_operand(value, errors),
        InstrKind::TupleElem { value, .. } => check_operand(value, errors),
    }
}

/// Emit one self-contained C11 translation unit for `module`.
///
/// The emitted program runs const initializers in source order,
/// calls the Pirbaba `main`, and returns its integer value as the
/// process exit code (truncated by the OS, as with the product
/// binary). Traps exit 101. See the module docs for the value
/// model, the leak-on-exit memory policy and the exact semantics
/// mirrored from the IR interpreter.
///
/// Errors (never panics, never silent stubs) when the module has
/// no `main`, references unknown functions/consts/methods, calls
/// a builtin outside the Phase 1 IR subset, uses an unknown
/// operator, or is structurally malformed (dangling blocks,
/// out-of-range locals, duplicate function/const names).
pub fn emit_c(module: &IrModule) -> Result<String, Vec<Diag>> {
    let mut errors: Vec<Diag> = Vec::new();
    let mut fn_index: HashMap<String, usize> = HashMap::new();
    for (i, func) in module.functions.iter().enumerate() {
        if fn_index.insert(func.name.clone(), i).is_some() {
            errors.push(diag(format!(
                "codegen_c: duplicate function `{}` in module",
                func.name
            )));
        }
    }
    let mut const_index: HashMap<String, usize> = HashMap::new();
    for (i, (name, _)) in module.consts.iter().enumerate() {
        if const_index.insert(name.clone(), i).is_some() {
            errors.push(diag(format!(
                "codegen_c: duplicate const `{name}` in module"
            )));
        }
    }
    let emitter = Emitter {
        fn_index,
        const_index,
    };
    validate(module, &emitter, &mut errors);
    if !errors.is_empty() {
        return Err(errors);
    }

    let mut out = String::new();
    out.push_str(
        "/* Generated by pirbaba codegen_c from the reference IR.\n\
         * C11, libc only. Tagged PrValue runtime mirroring IrValue;\n\
         * heap cells for variables/fields/elements; leak-on-exit\n\
         * (no GC, no freeing).\n\
         * Traps print to stderr and exit 101. */\n\
         #define _POSIX_C_SOURCE 200809L\n\
         #define _DEFAULT_SOURCE 1\n",
    );
    for (i, name) in BUILTINS.iter().enumerate() {
        out.push_str(&format!("#define PR_B_{} {i}\n", name.to_ascii_uppercase()));
    }
    out.push_str(&unicode_tables_c());
    out.push_str(RUNTIME);

    // Forward declarations so the dispatch tables below can name
    // every function regardless of definition order.
    for i in 0..module.functions.len() {
        out.push_str(&format!(
            "static PrValue pr_fn_{i}(PrValue *args, int64_t nargs, PrCell **caps, int64_t ncaps);\n"
        ));
    }
    let nglobals = module.consts.len().max(1);
    out.push_str(&format!("static PrCell *pr_globals[{nglobals}];\n"));

    for (i, func) in module.functions.iter().enumerate() {
        emitter.emit_fn(&mut out, i, func);
    }

    out.push_str("\nstatic PrFn pr_fns[] = {");
    for i in 0..module.functions.len() {
        out.push_str(&format!(" pr_fn_{i},"));
    }
    out.push_str(" };\n");
    out.push_str(&format!(
        "#define PR_NFNS {}\n#define PR_NGLOBALS {}\n",
        module.functions.len(),
        module.consts.len()
    ));

    out.push_str("static const PrMethod pr_methods[] = {\n");
    if module.methods.is_empty() {
        out.push_str("    { NULL, NULL, 0, 0, NULL },\n");
    }
    for ((type_name, method), mangled, params) in &module.methods {
        let idx = emitter.fn_index.get(mangled).copied().unwrap_or(0);
        let receiver = match module
            .functions
            .get(idx)
            .map(|f| f.receiver)
            .unwrap_or(ReceiverKind::None)
        {
            ReceiverKind::None => 0,
            ReceiverKind::Ref => 1,
            ReceiverKind::Value => 2,
        };
        let sig = params.iter().map(sig_token).collect::<Vec<_>>().join(",");
        out.push_str(&format!(
            "    {{ {}, {}, {idx}, {receiver}, {} }},\n",
            c_str(type_name),
            c_str(method),
            c_str(&sig)
        ));
    }
    out.push_str("};\n");
    out.push_str(&format!("#define PR_NMETHODS {}\n", module.methods.len()));
    out.push_str(DISPATCH);

    // Entry: const initializers in source order, then Pirbaba
    // main; its integer value is the exit code.
    out.push_str("\nint main(int argc, char **argv) {\n");
    out.push_str("    pr_argc = argc; pr_argv = argv;\n");
    for (i, (_, init)) in module.consts.iter().enumerate() {
        let idx = emitter.fn_index.get(init).copied().unwrap_or(0);
        out.push_str(&format!(
            "    pr_globals[{i}] = pr_cell_new(pr_call_fn({idx}, NULL, 0, NULL, 0));\n"
        ));
    }
    let main_idx = emitter.fn_index.get("main").copied().unwrap_or(0);
    out.push_str(&format!(
        "    PrValue pr_result = pr_call_fn({main_idx}, NULL, 0, NULL, 0);\n"
    ));
    out.push_str("    fflush(stdout);\n    return (int)pr_main_exit(pr_result);\n}\n");
    Ok(out)
}

/// Unicode 15.0.0 range tables for the C runtime, emitted from
/// the same decoded product tables the interpreters use
/// (`unicode_data.rs`, from `std/unicode.prr`).
fn unicode_tables_c() -> String {
    fn ranges(name: &str, table: &[(u32, u32)]) -> String {
        let mut out = format!("static const int pr_uni_{name}[][2] = {{");
        for (i, (start, end)) in table.iter().enumerate() {
            if i % 8 == 0 {
                out.push('\n');
            }
            out.push_str(&format!("{{{start},{end}}},"));
        }
        out.push_str(&format!(
            "\n}};\n#define PR_UNI_{}_N {}\n",
            name.to_ascii_uppercase(),
            table.len()
        ));
        out
    }
    fn case_ranges(name: &str, table: &[(u32, u32, i32)]) -> String {
        let mut out = format!("static const int pr_uni_{name}[][3] = {{");
        for (i, (start, end, delta)) in table.iter().enumerate() {
            if i % 6 == 0 {
                out.push('\n');
            }
            out.push_str(&format!("{{{start},{end},{delta}}},"));
        }
        out.push_str(&format!(
            "\n}};\n#define PR_UNI_{}_N {}\n",
            name.to_ascii_uppercase(),
            table.len()
        ));
        out
    }
    let mut out = String::new();
    out.push_str(&ranges("alpha", crate::unicode_data::ALPHA));
    out.push_str(&ranges("digit", crate::unicode_data::DIGIT));
    out.push_str(&ranges("upper", crate::unicode_data::UPPER));
    out.push_str(&ranges("lower", crate::unicode_data::LOWER));
    out.push_str(&ranges("mark", crate::unicode_data::MARK));
    out.push_str(&ranges("space", crate::unicode_data::SPACE));
    out.push_str(&case_ranges("case_lower", crate::unicode_data::CASE_LOWER));
    out.push_str(&case_ranges("case_upper", crate::unicode_data::CASE_UPPER));
    out
}

/// The emitted C runtime: tagged values, display, checked
/// arithmetic, accessors and the Phase 1 builtin set. Function /
/// method / global dispatchers live in [`DISPATCH`] because they
/// need the per-module tables emitted after the user functions.
const RUNTIME: &str = r##"
#include <stdint.h>
#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdarg.h>
#include <math.h>
#include <unistd.h>
#include <pthread.h>
#include <signal.h>
#include <errno.h>
#include <limits.h>
#include <time.h>
#include <setjmp.h>
#include <sched.h>
#include <dirent.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <sys/ioctl.h>
#include <sys/socket.h>
#include <netinet/in.h>
#include <arpa/inet.h>
#include <netdb.h>
extern char **environ;

enum {
    PR_INT, PR_BOOL, PR_FLOAT, PR_CHAR, PR_STR, PR_STRUCT, PR_ENUM,
    PR_ARRAY, PR_MAP, PR_BOX, PR_TUPLE, PR_REF, PR_CLOSURE, PR_FNREF,
    PR_UNIT, PR_CELL, PR_FUTURE, PR_TASK
};
enum {
    PR_OP_ADD, PR_OP_SUB, PR_OP_MUL, PR_OP_DIV, PR_OP_REM, PR_OP_AND,
    PR_OP_OR, PR_OP_XOR, PR_OP_SHL, PR_OP_SHR, PR_OP_EQ, PR_OP_NE,
    PR_OP_LT, PR_OP_LE, PR_OP_GT, PR_OP_GE
};
enum { PR_CAST_INT, PR_CAST_FLOAT, PR_CAST_BOOL, PR_CAST_CHAR,
       PR_CAST_I8, PR_CAST_I16, PR_CAST_I32,
       PR_CAST_U8, PR_CAST_U16, PR_CAST_U32, PR_CAST_PTR };

typedef struct PrCell PrCell;
typedef struct PrValue PrValue;
typedef struct { char *data; int64_t len; } PrStr;
struct PrValue {
    int tag;
    union {
        int64_t i;          /* PR_INT, PR_BOOL (0/1), PR_CHAR (codepoint) */
        double f;           /* PR_FLOAT */
        PrStr s;            /* PR_STR (byte string, may contain NUL) */
        struct PrStruct *st;
        struct PrEnum *en;
        struct PrArray *ar;
        struct PrMap *mp;
        struct PrBox *bx;
        struct PrTuple *tu;
        PrCell *ref;        /* PR_REF */
        struct PrClosure *cl;
        int64_t fn;         /* PR_FNREF: index into pr_fns */
        struct PrFuture *fut; /* PR_FUTURE; PR_TASK reuses fn as handle */
    } u;
};
struct PrCell { PrValue v; };
typedef struct PrStruct {
    const char *name; int64_t n; const char **fields; PrCell **cells;
} PrStruct;
typedef struct PrEnum {
    const char *enum_name; const char *variant; PrValue *payload; /* NULL: none */
} PrEnum;
typedef struct PrArray { PrCell **elems; int64_t len; int64_t cap; int64_t data_id; } PrArray;
/* Map<K, V>: insertion-ordered parallel key/value arrays; values
   are cells, as in IrValue::Map. Keys are scalar (int/bool/char). */
typedef struct PrMap {
    PrValue *keys; PrCell **vals; int64_t len; int64_t cap;
} PrMap;
/* Box: i64 only; has == 0 is uninitialised/freed. */
typedef struct PrBox { int has; int64_t v; } PrBox;
typedef struct PrTuple { PrValue *elems; int64_t len; } PrTuple;
typedef struct PrClosure { int64_t fn; PrCell **caps; int64_t ncaps; } PrClosure;
typedef PrValue (*PrFn)(PrValue *args, int64_t nargs, PrCell **caps, int64_t ncaps);
typedef struct {
    const char *type_name; const char *method; int64_t fn; int receiver;
    const char *sig;
} PrMethod;


static void pr_trap(const char *msg) {
    fflush(stdout);
    fprintf(stderr, "%s\n", msg);
    exit(101);
}
static void pr_trapf(const char *fmt, ...) {
    char buf[1024];
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(buf, sizeof(buf), fmt, ap);
    va_end(ap);
    pr_trap(buf);
}
static void *pr_alloc(size_t size) {
    void *p = malloc(size == 0 ? 1 : size);
    if (p == NULL) pr_trap("out of memory");
    return p;
}
static void *pr_realloc(void *ptr, size_t size) {
    void *p = realloc(ptr, size == 0 ? 1 : size);
    if (p == NULL) pr_trap("out of memory");
    return p;
}

/* Defined after the per-module tables, below. */
static PrValue pr_call_fn(int64_t idx, PrValue *args, int64_t nargs,
                          PrCell **caps, int64_t ncaps);
static PrValue pr_call_method(const char *name, PrValue recv_place,
                              PrValue recv, PrValue *args, int64_t nargs);
static PrValue pr_global_ref(int64_t idx, const char *name);
static PrValue pr_drop_value(PrValue place);
static int64_t pr_cleanup_push_drop(PrValue place);
static int64_t pr_cleanup_push_defer(int64_t fn, PrValue *caps, int64_t ncaps);
static PrValue pr_cleanup_pop(int64_t token);
static int64_t pr_cleanup_depth(void);
static void pr_cleanup_unwind(int64_t depth);

static PrValue pr_int(int64_t v) { PrValue r; r.tag = PR_INT; r.u.i = v; return r; }
static PrValue pr_bool(int v) { PrValue r; r.tag = PR_BOOL; r.u.i = v ? 1 : 0; return r; }
static PrValue pr_float(double v) { PrValue r; r.tag = PR_FLOAT; r.u.f = v; return r; }
static PrValue pr_char(int64_t v) { PrValue r; r.tag = PR_CHAR; r.u.i = v; return r; }
static PrValue pr_unit(void) { PrValue r; r.tag = PR_UNIT; r.u.i = 0; return r; }
static PrValue pr_ref(PrCell *cell) { PrValue r; r.tag = PR_REF; r.u.ref = cell; return r; }
static PrValue pr_fnref(int64_t fn) { PrValue r; r.tag = PR_FNREF; r.u.fn = fn; return r; }
static PrCell *pr_cell_new(PrValue v) {
    PrCell *cell = (PrCell *)pr_alloc(sizeof(PrCell));
    cell->v = v;
    return cell;
}
static PrValue pr_str_lit(const char *data, int64_t len) {
    PrValue r;
    r.tag = PR_STR;
    r.u.s.len = len;
    r.u.s.data = (char *)pr_alloc((size_t)len + 1);
    if (len > 0) memcpy(r.u.s.data, data, (size_t)len);
    r.u.s.data[len] = '\0';
    return r;
}

static PrValue pr_deref(PrValue v) {
    return v.tag == PR_REF ? v.u.ref->v : v;
}
static int pr_truthy(PrValue v) {
    return v.tag == PR_BOOL && v.u.i != 0;
}
static int64_t pr_as_int(PrValue v) {
    switch (v.tag) {
        case PR_INT: case PR_BOOL: case PR_CHAR: return v.u.i;
        case PR_REF: return pr_as_int(v.u.ref->v);
        default: return 0;
    }
}
static double pr_as_float(PrValue v) {
    switch (v.tag) {
        case PR_FLOAT: return v.u.f;
        case PR_INT: return (double)v.u.i;
        case PR_REF: return pr_as_float(v.u.ref->v);
        default: return 0.0;
    }
}

/* ---- display (mirrors IrValue::display) ---- */
typedef struct { char *data; int64_t len; int64_t cap; } PrBuf;
static void pr_buf_append(PrBuf *buf, const char *data, int64_t len) {
    if (len <= 0) return;
    if (buf->len + len + 1 > buf->cap) {
        int64_t cap = buf->cap == 0 ? 64 : buf->cap;
        while (cap < buf->len + len + 1) cap *= 2;
        buf->data = (char *)pr_realloc(buf->data, (size_t)cap);
        buf->cap = cap;
    }
    memcpy(buf->data + buf->len, data, (size_t)len);
    buf->len += len;
    buf->data[buf->len] = '\0';
}
static void pr_buf_cstr(PrBuf *buf, const char *s) {
    pr_buf_append(buf, s, (int64_t)strlen(s));
}
static void pr_buf_utf8(PrBuf *buf, int64_t cp) {
    char tmp[4];
    uint32_t c = (uint32_t)cp;
    if (cp < 0 || c > 0x10FFFFu || (c >= 0xD800u && c <= 0xDFFFu)) {
        pr_buf_append(buf, "\xef\xbf\xbd", 3); /* U+FFFD */
    } else if (c < 0x80u) {
        tmp[0] = (char)c;
        pr_buf_append(buf, tmp, 1);
    } else if (c < 0x800u) {
        tmp[0] = (char)(0xC0u | (c >> 6));
        tmp[1] = (char)(0x80u | (c & 0x3Fu));
        pr_buf_append(buf, tmp, 2);
    } else if (c < 0x10000u) {
        tmp[0] = (char)(0xE0u | (c >> 12));
        tmp[1] = (char)(0x80u | ((c >> 6) & 0x3Fu));
        tmp[2] = (char)(0x80u | (c & 0x3Fu));
        pr_buf_append(buf, tmp, 3);
    } else {
        tmp[0] = (char)(0xF0u | (c >> 18));
        tmp[1] = (char)(0x80u | ((c >> 12) & 0x3Fu));
        tmp[2] = (char)(0x80u | ((c >> 6) & 0x3Fu));
        tmp[3] = (char)(0x80u | (c & 0x3Fu));
        pr_buf_append(buf, tmp, 4);
    }
}
static void pr_display_buf(PrBuf *buf, PrValue v) {
    char tmp[512];
    int64_t i;
    switch (v.tag) {
        case PR_INT:
            snprintf(tmp, sizeof(tmp), "%lld", (long long)v.u.i);
            pr_buf_cstr(buf, tmp);
            break;
        case PR_BOOL:
            pr_buf_cstr(buf, v.u.i != 0 ? "true" : "false");
            break;
        case PR_FLOAT:
            if (isnan(v.u.f)) pr_buf_cstr(buf, "NaN");
            else if (isinf(v.u.f)) pr_buf_cstr(buf, v.u.f < 0 ? "-inf" : "inf");
            else {
                snprintf(tmp, sizeof(tmp), "%.6f", v.u.f);
                pr_buf_cstr(buf, tmp);
            }
            break;
        case PR_CHAR:
            pr_buf_utf8(buf, v.u.i);
            break;
        case PR_STR:
            pr_buf_append(buf, v.u.s.data, v.u.s.len);
            break;
        case PR_REF:
            pr_display_buf(buf, v.u.ref->v);
            break;
        case PR_STRUCT:
            pr_buf_cstr(buf, v.u.st->name);
            pr_buf_cstr(buf, " { ");
            for (i = 0; i < v.u.st->n; i++) {
                if (i > 0) pr_buf_cstr(buf, ", ");
                pr_buf_cstr(buf, v.u.st->fields[i]);
                pr_buf_cstr(buf, ": ");
                pr_display_buf(buf, v.u.st->cells[i]->v);
            }
            pr_buf_cstr(buf, " }");
            break;
        case PR_ENUM:
            pr_buf_cstr(buf, v.u.en->variant);
            if (v.u.en->payload != NULL) {
                pr_buf_cstr(buf, "(");
                pr_display_buf(buf, *v.u.en->payload);
                pr_buf_cstr(buf, ")");
            }
            break;
        case PR_ARRAY:
            pr_buf_cstr(buf, "[");
            for (i = 0; i < v.u.ar->len; i++) {
                if (i > 0) pr_buf_cstr(buf, ", ");
                pr_display_buf(buf, v.u.ar->elems[i]->v);
            }
            pr_buf_cstr(buf, "]");
            break;
        case PR_MAP:
            pr_buf_cstr(buf, "Map { ");
            for (i = 0; i < v.u.mp->len; i++) {
                if (i > 0) pr_buf_cstr(buf, ", ");
                pr_display_buf(buf, v.u.mp->keys[i]);
                pr_buf_cstr(buf, ": ");
                pr_display_buf(buf, v.u.mp->vals[i]->v);
            }
            pr_buf_cstr(buf, " }");
            break;
        case PR_BOX:
            if (v.u.bx->has) {
                snprintf(tmp, sizeof(tmp), "Box(%lld)", (long long)v.u.bx->v);
                pr_buf_cstr(buf, tmp);
            } else {
                pr_buf_cstr(buf, "Box(empty)");
            }
            break;
        case PR_TUPLE:
            pr_buf_cstr(buf, "(");
            for (i = 0; i < v.u.tu->len; i++) {
                if (i > 0) pr_buf_cstr(buf, ", ");
                pr_display_buf(buf, v.u.tu->elems[i]);
            }
            pr_buf_cstr(buf, ")");
            break;
        case PR_CLOSURE: case PR_FNREF:
            pr_buf_cstr(buf, "<fn>");
            break;
        case PR_CELL:
            pr_display_buf(buf, v.u.ref->v);
            break;
        case PR_FUTURE:
            pr_buf_cstr(buf, "<future>");
            break;
        case PR_TASK:
            pr_buf_cstr(buf, "<task>");
            break;
        default: /* PR_UNIT */
            pr_buf_cstr(buf, "()");
            break;
    }
}
static PrStr pr_display_str(PrValue v) {
    PrBuf buf;
    PrStr out;
    buf.data = NULL; buf.len = 0; buf.cap = 0;
    pr_display_buf(&buf, v);
    if (buf.data == NULL) {
        buf.data = (char *)pr_alloc(1);
        buf.data[0] = '\0';
    }
    out.data = buf.data;
    out.len = buf.len;
    return out;
}
static void pr_write_display(PrValue v) {
    PrStr s = pr_display_str(v);
    if (s.len > 0) fwrite(s.data, 1, (size_t)s.len, stdout);
}

/* ---- constructors ---- */
static PrValue pr_make_struct(const char *name, int64_t n,
                              const char **fields, PrValue *values) {
    PrStruct *st = (PrStruct *)pr_alloc(sizeof(PrStruct));
    PrValue r;
    int64_t i;
    st->name = name;
    st->n = n;
    st->fields = NULL;
    st->cells = NULL;
    if (n > 0) {
        st->fields = (const char **)pr_alloc(sizeof(const char *) * (size_t)n);
        st->cells = (PrCell **)pr_alloc(sizeof(PrCell *) * (size_t)n);
        for (i = 0; i < n; i++) {
            st->fields[i] = fields[i];
            st->cells[i] = pr_cell_new(values[i]);
        }
    }
    r.tag = PR_STRUCT; r.u.st = st;
    return r;
}
static PrValue pr_make_enum(const char *enum_name, const char *variant,
                            PrValue payload, int has_payload) {
    PrEnum *en = (PrEnum *)pr_alloc(sizeof(PrEnum));
    PrValue r;
    en->enum_name = enum_name;
    en->variant = variant;
    en->payload = NULL;
    if (has_payload) {
        en->payload = (PrValue *)pr_alloc(sizeof(PrValue));
        *en->payload = payload;
    }
    r.tag = PR_ENUM; r.u.en = en;
    return r;
}
static PrValue pr_some(PrValue v) { return pr_make_enum("Option", "Some", v, 1); }
static PrValue pr_none(void) { return pr_make_enum("Option", "None", pr_unit(), 0); }
static PrArray *pr_array_new(int64_t cap) {
    PrArray *ar = (PrArray *)pr_alloc(sizeof(PrArray));
    ar->len = 0; ar->data_id = 0;
    ar->cap = cap;
    ar->elems = NULL;
    if (cap > 0) ar->elems = (PrCell **)pr_alloc(sizeof(PrCell *) * (size_t)cap);
    return ar;
}
static void pr_array_push_cell(PrArray *ar, PrCell *cell) {
    if (ar->len == ar->cap) {
        ar->cap = ar->cap == 0 ? 4 : ar->cap * 2;
        ar->elems = (PrCell **)pr_realloc(ar->elems,
                                          sizeof(PrCell *) * (size_t)ar->cap);
    }
    ar->elems[ar->len] = cell;
    ar->len += 1;
}
static PrValue pr_array_value(PrArray *ar) {
    PrValue r; r.tag = PR_ARRAY; r.u.ar = ar; return r;
}
static PrValue pr_make_array(PrValue *values, int64_t n) {
    PrArray *ar = pr_array_new(n);
    int64_t i;
    for (i = 0; i < n; i++) pr_array_push_cell(ar, pr_cell_new(values[i]));
    return pr_array_value(ar);
}
static PrValue pr_array_repeat(PrValue value, int64_t count) {
    PrArray *ar = pr_array_new(count > 0 ? count : 0);
    int64_t i;
    for (i = 0; i < count; i++) pr_array_push_cell(ar, pr_cell_new(value));
    return pr_array_value(ar);
}
static PrMap *pr_map_new(void) {
    PrMap *mp = (PrMap *)pr_alloc(sizeof(PrMap));
    mp->keys = NULL;
    mp->vals = NULL;
    mp->len = 0;
    mp->cap = 0;
    return mp;
}
static PrValue pr_map_value(PrMap *mp) {
    PrValue r; r.tag = PR_MAP; r.u.mp = mp; return r;
}
static PrValue pr_box_value(int has, int64_t v) {
    PrBox *bx = (PrBox *)pr_alloc(sizeof(PrBox));
    PrValue r;
    bx->has = has;
    bx->v = v;
    r.tag = PR_BOX; r.u.bx = bx;
    return r;
}
/* Map key equality mirrors interp key_eq: scalar keys only, and
   cross-type keys never match (Bool(true) != Int(1)); the distinct
   PR_BOOL/PR_INT/PR_CHAR tags give that for free. */
static int pr_key_eq(PrValue a, PrValue b) {
    if (a.tag != b.tag) return 0;
    if (a.tag != PR_INT && a.tag != PR_BOOL && a.tag != PR_CHAR) return 0;
    return a.u.i == b.u.i;
}
static int64_t pr_map_find(PrMap *mp, PrValue key) {
    int64_t i;
    for (i = 0; i < mp->len; i++) {
        if (pr_key_eq(mp->keys[i], key)) return i;
    }
    return -1;
}
static PrValue pr_make_range(PrValue start_v, PrValue end_v, int inclusive) {
    int64_t start = pr_as_int(start_v);
    int64_t end = pr_as_int(end_v);
    int64_t i = start;
    PrArray *ar = pr_array_new(0);
    while (i < end || (inclusive && i == end)) {
        pr_array_push_cell(ar, pr_cell_new(pr_int(i)));
        if (ar->len > 1000000) pr_trap("range too large");
        if (i == end) break;
        i += 1;
    }
    return pr_array_value(ar);
}
static PrValue pr_make_tuple(PrValue *values, int64_t n) {
    PrTuple *tu = (PrTuple *)pr_alloc(sizeof(PrTuple));
    PrValue r;
    int64_t i;
    tu->len = n;
    tu->elems = NULL;
    if (n > 0) {
        tu->elems = (PrValue *)pr_alloc(sizeof(PrValue) * (size_t)n);
        for (i = 0; i < n; i++) tu->elems[i] = values[i];
    }
    r.tag = PR_TUPLE; r.u.tu = tu;
    return r;
}
static PrValue pr_make_closure(int64_t fn, PrValue *captures, int64_t n) {
    PrClosure *cl = (PrClosure *)pr_alloc(sizeof(PrClosure));
    PrValue r;
    int64_t i;
    cl->fn = fn;
    cl->ncaps = n;
    cl->caps = NULL;
    if (n > 0) {
        cl->caps = (PrCell **)pr_alloc(sizeof(PrCell *) * (size_t)n);
        for (i = 0; i < n; i++) {
            cl->caps[i] = captures[i].tag == PR_REF
                ? captures[i].u.ref : pr_cell_new(captures[i]);
        }
    }
    r.tag = PR_CLOSURE; r.u.cl = cl;
    return r;
}

/* ---- places and accessors (mirror Exec::exec_instr) ---- */
static PrValue pr_store(PrValue place, PrValue value, int through_ref) {
    if (place.tag != PR_REF) pr_trap("store through non-reference");
    if (through_ref && place.u.ref->v.tag == PR_REF) {
        place.u.ref->v.u.ref->v = value;
    } else {
        place.u.ref->v = value;
    }
    return pr_unit();
}
static int pr_parse_lane(const char *s, int64_t *out) {
    int64_t v = 0;
    int any = 0;
    if (*s == '+') s++;
    for (; *s != '\0'; s++) {
        if (*s < '0' || *s > '9') return 0;
        any = 1;
        if (v > (INT64_MAX - 9) / 10) return 0;
        v = v * 10 + (*s - '0');
    }
    if (!any) return 0;
    *out = v;
    return 1;
}
/* Raw-pointer model: a *mut T value is the PR_REF cell it
   points at (null is int 0). Parent registry maps a
   field/element cell to its sibling cells + index for
   pointer arithmetic; address registry recovers a cell
   from its fake address on int->ptr casts. */
typedef struct {
    PrCell *cell;
    PrCell **siblings;
    int64_t n;
    int64_t index;
} PrPtrParent;
static PrPtrParent *pr_ptr_parents = NULL;
static int64_t pr_ptr_parents_n = 0;
static int64_t pr_ptr_parents_cap = 0;
static PrCell **pr_ptr_cells = NULL;
static int64_t pr_ptr_cells_n = 0;
static int64_t pr_ptr_cells_cap = 0;
static void pr_ptr_register_cell(PrCell *cell) {
    int64_t i;
    for (i = 0; i < pr_ptr_cells_n; i++) {
        if (pr_ptr_cells[i] == cell) return;
    }
    if (pr_ptr_cells_n == pr_ptr_cells_cap) {
        pr_ptr_cells_cap = pr_ptr_cells_cap == 0 ? 16 : pr_ptr_cells_cap * 2;
        pr_ptr_cells = (PrCell **)pr_realloc(
            pr_ptr_cells, sizeof(PrCell *) * (size_t)pr_ptr_cells_cap);
    }
    pr_ptr_cells[pr_ptr_cells_n++] = cell;
}
static void pr_ptr_register_parent(PrCell **siblings, int64_t n,
                                   int64_t index) {
    int64_t i;
    PrCell *cell;
    if (index < 0 || index >= n) return;
    cell = siblings[index];
    pr_ptr_register_cell(cell);
    for (i = 0; i < pr_ptr_parents_n; i++) {
        if (pr_ptr_parents[i].cell == cell) {
            pr_ptr_parents[i].siblings = siblings;
            pr_ptr_parents[i].n = n;
            pr_ptr_parents[i].index = index;
            return;
        }
    }
    if (pr_ptr_parents_n == pr_ptr_parents_cap) {
        pr_ptr_parents_cap =
            pr_ptr_parents_cap == 0 ? 16 : pr_ptr_parents_cap * 2;
        pr_ptr_parents = (PrPtrParent *)pr_realloc(
            pr_ptr_parents, sizeof(PrPtrParent) * (size_t)pr_ptr_parents_cap);
    }
    pr_ptr_parents[pr_ptr_parents_n].cell = cell;
    pr_ptr_parents[pr_ptr_parents_n].siblings = siblings;
    pr_ptr_parents[pr_ptr_parents_n].n = n;
    pr_ptr_parents[pr_ptr_parents_n].index = index;
    pr_ptr_parents_n += 1;
}
static PrPtrParent *pr_ptr_parent_of(PrCell *cell) {
    int64_t i;
    for (i = 0; i < pr_ptr_parents_n; i++) {
        if (pr_ptr_parents[i].cell == cell) return &pr_ptr_parents[i];
    }
    return NULL;
}
static PrValue pr_field_ref(PrValue base, const char *field) {
    PrValue v = pr_deref(base);
    int64_t i;
    if (v.tag == PR_STRUCT) {
        for (i = 0; i < v.u.st->n; i++) {
            if (strcmp(v.u.st->fields[i], field) == 0) {
                pr_ptr_register_parent(v.u.st->cells, v.u.st->n, i);
                return pr_ref(v.u.st->cells[i]);
            }
        }
        pr_trapf("no field `%s`", field);
    } else if (v.tag == PR_TUPLE) {
        int64_t index;
        if (!pr_parse_lane(field, &index)) pr_trap("bad tuple lane");
        if (index < 0 || index >= v.u.tu->len) pr_trap("tuple lane out of range");
        /* Fresh cell: writes do not alias the tuple, as in the IR. */
        return pr_ref(pr_cell_new(v.u.tu->elems[index]));
    }
    pr_trap("field access on non-struct");
    return pr_unit();
}
static PrValue pr_index_ref(PrValue base, PrValue index_v) {
    int64_t index = pr_as_int(index_v);
    PrValue v = pr_deref(base);
    if (v.tag != PR_ARRAY) pr_trap("index on non-array");
    if (index < 0 || index >= v.u.ar->len) {
        pr_trapf("index %lld out of bounds", (long long)index);
    }
    pr_ptr_register_parent(v.u.ar->elems, v.u.ar->len, index);
    return pr_ref(v.u.ar->elems[index]);
}
static PrValue pr_index_value(PrValue base, PrValue index_v) {
    PrValue v = pr_deref(base);
    int64_t index = pr_as_int(index_v);
    if (v.tag == PR_ARRAY) {
        if (index < 0 || index >= v.u.ar->len) {
            pr_trapf("index %lld out of bounds trap", (long long)index);
        }
        return v.u.ar->elems[index]->v;
    } else if (v.tag == PR_STR) {
        if (index < 0 || index >= v.u.s.len) {
            pr_trapf("index %lld out of bounds trap", (long long)index);
        }
        return pr_int((int64_t)(unsigned char)v.u.s.data[index]);
    }
    pr_trap("index on non-array");
    return pr_unit();
}
static PrValue pr_len(PrValue value) {
    PrValue v = pr_deref(value);
    if (v.tag == PR_STR) return pr_int(v.u.s.len);
    if (v.tag == PR_ARRAY) return pr_int(v.u.ar->len);
    return pr_int(0);
}
static PrValue pr_snapshot(PrValue value) {
    PrValue v = pr_deref(value);
    PrArray *ar;
    int64_t i;
    if (v.tag != PR_ARRAY) {
        pr_trap("for loop over non-iterable (Phase 1: range/array)");
    }
    ar = pr_array_new(v.u.ar->len);
    for (i = 0; i < v.u.ar->len; i++) {
        pr_array_push_cell(ar, pr_cell_new(v.u.ar->elems[i]->v));
    }
    return pr_array_value(ar);
}
static PrValue pr_is_enum(PrValue value) {
    return pr_bool(pr_deref(value).tag == PR_ENUM);
}
static PrValue pr_is_variant(PrValue value, const char *variant) {
    PrValue v = pr_deref(value);
    return pr_bool(v.tag == PR_ENUM && strcmp(v.u.en->variant, variant) == 0);
}
static PrValue pr_enum_payload(PrValue value) {
    PrValue v = pr_deref(value);
    if (v.tag == PR_ENUM && v.u.en->payload != NULL) return *v.u.en->payload;
    return pr_unit();
}
static PrValue pr_tuple_elem(PrValue value, int64_t index) {
    PrValue v = pr_deref(value);
    if (v.tag == PR_TUPLE && index >= 0 && index < v.u.tu->len) {
        return v.u.tu->elems[index];
    }
    return pr_unit();
}
static PrValue pr_normalize_try(PrValue value) {
    if (value.tag != PR_ENUM) return value;
    return pr_make_enum(
        strcmp(value.u.en->variant, "None") == 0 ? "Option" : "Result",
        value.u.en->variant,
        value.u.en->payload != NULL ? *value.u.en->payload : pr_unit(),
        value.u.en->payload != NULL);
}
static const char *pr_type_name(PrValue recv) {
    PrValue v = pr_deref(recv);
    switch (v.tag) {
        case PR_STRUCT: return v.u.st->name;
        case PR_ENUM: return v.u.en->enum_name;
        case PR_STR: return "String";
        case PR_ARRAY: return "Vec";
        case PR_MAP: return "Map";
        case PR_BOX: return "Box";
        case PR_INT: return "i64";
        case PR_FLOAT: return "f64";
        case PR_BOOL: return "bool";
        case PR_CHAR: return "char";
        default: return "";
    }
}
static PrValue pr_call_value(PrValue callee, PrValue *args, int64_t nargs) {
    if (callee.tag == PR_FNREF) {
        return pr_call_fn(callee.u.fn, args, nargs, NULL, 0);
    } else if (callee.tag == PR_CLOSURE) {
        return pr_call_fn(callee.u.cl->fn, args, nargs,
                          callee.u.cl->caps, callee.u.cl->ncaps);
    }
    pr_trap("call of non-function value");
    return pr_unit();
}

/* ---- std method/builtin mutation helpers ---- */
static void pr_str_append(PrStr *s, const char *data, int64_t len) {
    if (len <= 0) return;
    s->data = (char *)pr_realloc(s->data, (size_t)(s->len + len) + 1);
    memcpy(s->data + s->len, data, (size_t)len);
    s->len += len;
    s->data[s->len] = '\0';
}
static PrValue pr_std_string_push(PrValue place, PrValue arg) {
    if (place.tag == PR_REF && place.u.ref->v.tag == PR_STR) {
        PrStr text = pr_display_str(arg);
        pr_str_append(&place.u.ref->v.u.s, text.data, text.len);
        return pr_bool(1);
    }
    return pr_bool(0);
}
static PrValue pr_std_vec_push(PrValue place, PrValue arg) {
    if (place.tag == PR_REF && place.u.ref->v.tag == PR_ARRAY) {
        pr_array_push_cell(place.u.ref->v.u.ar, pr_cell_new(arg));
    }
    return pr_int(0);
}
static PrValue pr_std_vec_pop(PrValue place) {
    if (place.tag == PR_REF && place.u.ref->v.tag == PR_ARRAY) {
        PrArray *ar = place.u.ref->v.u.ar;
        if (ar->len > 0) {
            ar->len -= 1;
            return pr_some(ar->elems[ar->len]->v);
        }
    }
    return pr_none();
}
static int pr_std_map_put(PrValue place, PrValue key, PrValue value) {
    PrMap *mp;
    int64_t at;
    if (place.tag != PR_REF || place.u.ref->v.tag != PR_MAP) return 0;
    mp = place.u.ref->v.u.mp;
    at = pr_map_find(mp, key);
    if (at >= 0) {
        (void)pr_drop_value(pr_ref(mp->vals[at]));
        mp->vals[at]->v = value;
        return 1;
    }
    if (mp->len == mp->cap) {
        mp->cap = mp->cap == 0 ? 4 : mp->cap * 2;
        mp->keys = (PrValue *)pr_realloc(mp->keys,
                                         sizeof(PrValue) * (size_t)mp->cap);
        mp->vals = (PrCell **)pr_realloc(mp->vals,
                                         sizeof(PrCell *) * (size_t)mp->cap);
    }
    mp->keys[mp->len] = key;
    mp->vals[mp->len] = pr_cell_new(value);
    mp->len += 1;
    return 1;
}
static int pr_std_map_remove(PrValue place, PrValue key) {
    PrMap *mp;
    PrCell *removed;
    int64_t at, i;
    if (place.tag != PR_REF || place.u.ref->v.tag != PR_MAP) return 0;
    mp = place.u.ref->v.u.mp;
    at = pr_map_find(mp, key);
    if (at < 0) return 0;
    removed = mp->vals[at];
    for (i = at + 1; i < mp->len; i++) {
        mp->keys[i - 1] = mp->keys[i];
        mp->vals[i - 1] = mp->vals[i];
    }
    mp->len -= 1;
    (void)pr_drop_value(pr_ref(removed));
    return 1;
}
/* box_init always stores; box_set on an empty box is false and
   leaves it empty. The cell gets a fresh PrBox, matching the IR
   copy semantics of IrValue::Boxed for aliased copies. */
static int pr_std_box_store(PrValue place, int64_t x, int is_init) {
    if (place.tag != PR_REF || place.u.ref->v.tag != PR_BOX) return 0;
    if (!is_init && !place.u.ref->v.u.bx->has) return 0;
    place.u.ref->v = pr_box_value(1, x);
    return 1;
}

/* ---- arithmetic (mirror arith/compare/cast) ---- */
static const char *pr_op_names[] = {
    "+", "-", "*", "/", "%", "&", "|", "^", "<<", ">>",
    "==", "!=", "<", "<=", ">", ">="
};
static int pr_checked_add(int64_t a, int64_t b, int64_t *out) {
    if ((b > 0 && a > INT64_MAX - b) || (b < 0 && a < INT64_MIN - b)) return 0;
    *out = a + b;
    return 1;
}
static int pr_checked_sub(int64_t a, int64_t b, int64_t *out) {
    if ((b < 0 && a > INT64_MAX + b) || (b > 0 && a < INT64_MIN + b)) return 0;
    *out = a - b;
    return 1;
}
static int pr_checked_mul(int64_t a, int64_t b, int64_t *out) {
    if (a > 0) {
        if (b > 0) { if (a > INT64_MAX / b) return 0; }
        else if (b < INT64_MIN / a) return 0;
    } else if (b > 0) {
        if (a < INT64_MIN / b) return 0;
    } else if (a != 0 && b < INT64_MAX / a) {
        return 0;
    }
    *out = a * b;
    return 1;
}
static int64_t pr_shr(int64_t a, int64_t b) {
    /* Arithmetic shift without relying on implementation-defined >>. */
    if (a >= 0) return a >> b;
    return -1 - ((-(a + 1)) >> b);
}
static int pr_compare(PrValue lhs, PrValue rhs) {
    PrValue a, b;
    if (lhs.tag == PR_REF || rhs.tag == PR_REF) {
        int64_t aa = lhs.tag == PR_REF ? (int64_t)(uintptr_t)lhs.u.ref
                     : (lhs.tag == PR_INT && lhs.u.i == 0) ? 0 : -1;
        int64_t bb = rhs.tag == PR_REF ? (int64_t)(uintptr_t)rhs.u.ref
                     : (rhs.tag == PR_INT && rhs.u.i == 0) ? 0 : -1;
        if (aa >= 0 && bb >= 0) {
            PrPtrParent *pa = lhs.tag == PR_REF
                ? pr_ptr_parent_of(lhs.u.ref) : NULL;
            PrPtrParent *pb = rhs.tag == PR_REF
                ? pr_ptr_parent_of(rhs.u.ref) : NULL;
            if (pa != NULL && pb != NULL && pa->n > 0 && pb->n > 0 &&
                pa->siblings[0] == pb->siblings[0]) {
                if (pa->index < pb->index) return -1;
                if (pa->index > pb->index) return 1;
                return 0;
            }
            if (aa < bb) return -1;
            if (aa > bb) return 1;
            return 0;
        }
    }
    a = pr_deref(lhs);
    b = pr_deref(rhs);
    if (a.tag == PR_FLOAT || b.tag == PR_FLOAT) {
        double x = pr_as_float(a);
        double y = pr_as_float(b);
        if (x < y) return -1;
        if (x > y) return 1;
        if (x == y) return 0;
        return 2; /* NaN unordered: only != holds, as in the IR */
    } else if (a.tag == PR_STR && b.tag == PR_STR) {
        int64_t n = a.u.s.len < b.u.s.len ? a.u.s.len : b.u.s.len;
        int c = n > 0 ? memcmp(a.u.s.data, b.u.s.data, (size_t)n) : 0;
        if (c != 0) return c < 0 ? -1 : 1;
        if (a.u.s.len < b.u.s.len) return -1;
        if (a.u.s.len > b.u.s.len) return 1;
        return 0;
    } else if (a.tag == PR_BOOL && b.tag == PR_BOOL) {
        if (a.u.i < b.u.i) return -1;
        if (a.u.i > b.u.i) return 1;
        return 0;
    } else {
        int64_t x = pr_as_int(a);
        int64_t y = pr_as_int(b);
        if (x < y) return -1;
        if (x > y) return 1;
        return 0;
    }
}
static PrValue pr_binary(int op, PrValue lhs, PrValue rhs) {
    PrValue a, b;
    if (lhs.tag == PR_REF && rhs.tag == PR_INT &&
        (op == PR_OP_ADD || op == PR_OP_SUB)) {
        PrPtrParent *parent = pr_ptr_parent_of(lhs.u.ref);
        int64_t next;
        if (parent == NULL) {
            pr_trap("pointer arithmetic on non-field pointer trap");
        }
        next = parent->index + (op == PR_OP_ADD ? rhs.u.i : -rhs.u.i);
        if (next < 0 || next >= parent->n) {
            pr_trap("pointer arithmetic out of bounds trap");
        }
        pr_ptr_register_parent(parent->siblings, parent->n, next);
        return pr_ref(parent->siblings[next]);
    }
    if (lhs.tag == PR_REF && rhs.tag == PR_REF && op == PR_OP_SUB) {
        PrPtrParent *pa = pr_ptr_parent_of(lhs.u.ref);
        PrPtrParent *pb = pr_ptr_parent_of(rhs.u.ref);
        if (pa != NULL && pb != NULL && pa->n > 0 && pb->n > 0 &&
            pa->siblings[0] == pb->siblings[0]) {
            return pr_int(pa->index - pb->index);
        }
        return pr_int(((int64_t)(uintptr_t)lhs.u.ref -
                       (int64_t)(uintptr_t)rhs.u.ref) / 8);
    }
    a = pr_deref(lhs);
    b = pr_deref(rhs);
    int64_t x, y, out;
    if (op >= PR_OP_EQ) {
        int ord = pr_compare(lhs, rhs);
        switch (op) {
            case PR_OP_EQ: return pr_bool(ord == 0);
            case PR_OP_NE: return pr_bool(ord != 0);
            case PR_OP_LT: return pr_bool(ord == -1);
            case PR_OP_LE: return pr_bool(ord == -1 || ord == 0);
            case PR_OP_GT: return pr_bool(ord == 1);
            default: return pr_bool(ord == 1 || ord == 0);
        }
    }
    if (a.tag == PR_BOOL && b.tag == PR_BOOL) {
        switch (op) {
            case PR_OP_AND: return pr_bool(a.u.i && b.u.i);
            case PR_OP_OR: return pr_bool(a.u.i || b.u.i);
            case PR_OP_XOR: return pr_bool((a.u.i != 0) != (b.u.i != 0));
            default:
                pr_trapf("operator %s not supported on bool", pr_op_names[op]);
                return pr_unit();
        }
    }
    if (a.tag == PR_FLOAT || b.tag == PR_FLOAT) {
        double fx = pr_as_float(a);
        double fy = pr_as_float(b);
        switch (op) {
            case PR_OP_ADD: return pr_float(fx + fy);
            case PR_OP_SUB: return pr_float(fx - fy);
            case PR_OP_MUL: return pr_float(fx * fy);
            case PR_OP_DIV: return pr_float(fx / fy);
            default:
                pr_trapf("operator %s not supported on f64", pr_op_names[op]);
                return pr_unit();
        }
    }
    x = pr_as_int(a);
    y = pr_as_int(b);
    switch (op) {
        case PR_OP_ADD:
            if (!pr_checked_add(x, y, &out)) pr_trap("arithmetic overflow trap");
            return pr_int(out);
        case PR_OP_SUB:
            if (!pr_checked_sub(x, y, &out)) pr_trap("arithmetic overflow trap");
            return pr_int(out);
        case PR_OP_MUL:
            if (!pr_checked_mul(x, y, &out)) pr_trap("arithmetic overflow trap");
            return pr_int(out);
        case PR_OP_DIV:
            if (y == 0) pr_trap("division by zero trap");
            if (x == INT64_MIN && y == -1) pr_trap("arithmetic overflow trap");
            return pr_int(x / y);
        case PR_OP_REM:
            if (y == 0) pr_trap("division by zero trap");
            if (x == INT64_MIN && y == -1) pr_trap("arithmetic overflow trap");
            return pr_int(x % y);
        case PR_OP_AND: return pr_int(x & y);
        case PR_OP_OR: return pr_int(x | y);
        case PR_OP_XOR: return pr_int(x ^ y);
        case PR_OP_SHL:
            if (y < 0 || y >= 64) pr_trap("shift amount trap");
            return pr_int((int64_t)((uint64_t)x << (unsigned)y));
        case PR_OP_SHR:
            if (y < 0 || y >= 64) pr_trap("shift amount trap");
            return pr_int(pr_shr(x, y));
        default:
            pr_trapf("unknown operator %s", pr_op_names[op]);
            return pr_unit();
    }
}
static PrValue pr_neg(PrValue value) {
    PrValue v = pr_deref(value);
    int64_t x;
    if (v.tag == PR_FLOAT) return pr_float(-v.u.f);
    x = pr_as_int(v);
    if (x == INT64_MIN) pr_trap("arithmetic overflow trap");
    return pr_int(-x);
}
static int pr_char_valid(uint32_t c) {
    return c <= 0x10FFFFu && !(c >= 0xD800u && c <= 0xDFFFu);
}
static PrValue pr_cast(int kind, PrValue value) {
    PrValue v;
    if (kind == PR_CAST_PTR) {
        int64_t i;
        if (value.tag == PR_REF) {
            pr_ptr_register_cell(value.u.ref);
            return value;
        }
        v = pr_deref(value);
        if (v.tag == PR_INT) {
            for (i = 0; i < pr_ptr_cells_n; i++) {
                if ((int64_t)(uintptr_t)pr_ptr_cells[i] == v.u.i) {
                    return pr_ref(pr_ptr_cells[i]);
                }
            }
            return pr_int(v.u.i);
        }
        return v;
    }
    if (kind == PR_CAST_INT && value.tag == PR_REF) {
        pr_ptr_register_cell(value.u.ref);
        return pr_int((int64_t)(uintptr_t)value.u.ref);
    }
    v = pr_deref(value);
    switch (kind) {
        case PR_CAST_FLOAT:
            return pr_float(pr_as_float(v));
        case PR_CAST_BOOL:
            return pr_bool(pr_as_int(v) != 0 || pr_as_float(v) != 0.0);
        case PR_CAST_CHAR: {
            uint32_t c = (uint32_t)pr_as_int(v);
            if (!pr_char_valid(c)) pr_trap("invalid char cast trap");
            return pr_char((int64_t)c);
        }
        case PR_CAST_I8: return pr_int((int64_t)(int8_t)pr_as_int(v));
        case PR_CAST_I16: return pr_int((int64_t)(int16_t)pr_as_int(v));
        case PR_CAST_I32: return pr_int((int64_t)(int32_t)pr_as_int(v));
        case PR_CAST_U8: return pr_int((int64_t)(uint8_t)pr_as_int(v));
        case PR_CAST_U16: return pr_int((int64_t)(uint16_t)pr_as_int(v));
        case PR_CAST_U32: return pr_int((int64_t)(uint32_t)pr_as_int(v));
        default: /* PR_CAST_INT */
            if (v.tag == PR_FLOAT) {
                if (isnan(v.u.f)) return pr_int(0);
                if (v.u.f >= (double)INT64_MAX) return pr_int(INT64_MAX);
                if (v.u.f <= (double)INT64_MIN) return pr_int(INT64_MIN);
                return pr_int((int64_t)v.u.f);
            }
            return pr_int(pr_as_int(v));
    }
}

/* ---- builtins (mirror Exec::call_builtin) ---- */
static PrValue pr_arg(PrValue *args, int64_t nargs, int64_t index) {
    return index < nargs ? args[index] : pr_unit();
}
static int pr_is_space(char c) {
    return c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\v' || c == '\f';
}
static void pr_trim(PrStr *s) {
    while (s->len > 0 && pr_is_space(s->data[0])) { s->data++; s->len--; }
    while (s->len > 0 && pr_is_space(s->data[s->len - 1])) s->len--;
}
static int pr_parse_i64(PrStr text, int64_t *out) {
    int64_t i = 0;
    int neg = 0;
    uint64_t limit, acc = 0;
    pr_trim(&text);
    if (text.len == 0) return 0;
    if (text.data[0] == '+' || text.data[0] == '-') {
        neg = text.data[0] == '-';
        i = 1;
    }
    if (i >= text.len) return 0;
    limit = neg ? (uint64_t)INT64_MAX + 1u : (uint64_t)INT64_MAX;
    for (; i < text.len; i++) {
        char c = text.data[i];
        uint64_t digit;
        if (c < '0' || c > '9') return 0;
        digit = (uint64_t)(c - '0');
        if (acc > (limit - digit) / 10u) return 0;
        acc = acc * 10u + digit;
    }
    if (neg) {
        *out = acc == (uint64_t)INT64_MAX + 1u ? INT64_MIN : -(int64_t)acc;
    } else {
        *out = (int64_t)acc;
    }
    return 1;
}
static int pr_parse_f64(PrStr text, double *out) {
    char *buf, *end = NULL;
    double v;
    int64_t i;
    pr_trim(&text);
    if (text.len == 0) return 0;
    for (i = 0; i < text.len; i++) {
        char c = text.data[i];
        /* Rust f64 parsing rejects hex floats and nan(payload),
           which strtod would otherwise accept. */
        if (c == '\0' || c == 'x' || c == 'X' || c == '(') return 0;
    }
    buf = (char *)pr_alloc((size_t)text.len + 1);
    memcpy(buf, text.data, (size_t)text.len);
    buf[text.len] = '\0';
    v = strtod(buf, &end);
    if (end == buf || *end != '\0') return 0;
    *out = v;
    return 1;
}

/* ---- modelled std surface (stdmodel.rs) ---- */
static int pr_argc = 0;
static char **pr_argv = NULL;
static int64_t pr_main_exit(PrValue v) {
    if (v.tag == PR_ENUM) {
        if (strcmp(v.u.en->variant, "Ok") == 0 ||
            strcmp(v.u.en->variant, "Some") == 0) {
            return v.u.en->payload != NULL ? pr_as_int(*v.u.en->payload) : 0;
        }
        if (strcmp(v.u.en->variant, "Err") == 0 ||
            strcmp(v.u.en->variant, "None") == 0) return 1;
    }
    return pr_as_int(v);
}
static PrStr pr_bytes_of(PrValue v) {
    PrValue d = pr_deref(v);
    if (d.tag == PR_STR) return d.u.s;
    return pr_display_str(v);
}
static PrValue pr_str_bytes(const char *data, int64_t len) {
    return pr_str_lit(data, len);
}
static PrValue pr_result_i64(int ok, int64_t v) {
    return pr_make_enum("Result", ok ? "Ok" : "Err", pr_int(v), 1);
}
static int64_t pr_field_int(PrValue v, const char *field) {
    PrValue d = pr_deref(v);
    int64_t i;
    if (d.tag != PR_STRUCT) return 0;
    for (i = 0; i < d.u.st->n; i++) {
        if (strcmp(d.u.st->fields[i], field) == 0) {
            return pr_as_int(d.u.st->cells[i]->v);
        }
    }
    return 0;
}
static void pr_set_field(PrValue place, const char *field, PrValue value) {
    PrValue d = pr_deref(place);
    int64_t i;
    if (d.tag != PR_STRUCT) return;
    for (i = 0; i < d.u.st->n; i++) {
        if (strcmp(d.u.st->fields[i], field) == 0) {
            d.u.st->cells[i]->v = value;
            return;
        }
    }
}
static PrValue pr_struct1(const char *name, const char *f0, int64_t v0) {
    const char *fields[1] = { f0 };
    PrValue values[1] = { pr_int(v0) };
    return pr_make_struct(name, 1, fields, values);
}
static PrValue pr_struct2(const char *name, const char *f0, int64_t v0,
                          const char *f1, int64_t v1) {
    const char *fields[2] = { f0, f1 };
    PrValue values[2] = { pr_int(v0), pr_int(v1) };
    return pr_make_struct(name, 2, fields, values);
}
/* panic/catch_unwind: panic longjmps to the innermost
   catch_unwind; other traps still exit 101. */
static jmp_buf pr_catch_bufs[64];
static int64_t pr_catch_cleanup_depth[64];
static int pr_catch_depth = 0;
static int64_t pr_panic_code = 0;
static void pr_panic(int64_t code) {
    if (pr_catch_depth > 0) {
        pr_panic_code = code;
        /* Run defer/drop cleanups registered since the innermost
           catch_unwind, LIFO, before longjmp. */
        pr_cleanup_unwind(pr_catch_cleanup_depth[pr_catch_depth - 1]);
        longjmp(pr_catch_bufs[pr_catch_depth - 1], 1);
    }
    pr_trapf("panic(%lld)", (long long)code);
}

/* ---- raw memory / allocator / atomics ---- */
static int64_t pr_cells[8192];
static const int64_t pr_alloc_magic = 5785245640850293041LL;
static const int64_t pr_alloc_bins[16] = {
    16, 32, 48, 64, 96, 128, 192, 256,
    384, 512, 768, 1024, 2048, 4096, 8192, 16384
};
static void *pr_bin_heads[16];
static void *pr_free_head = NULL;
static pthread_mutex_t pr_alloc_mu = PTHREAD_MUTEX_INITIALIZER;
static int pr_alloc_bin(int64_t rounded) {
    int i;
    for (i = 0; i < 16; i++) if (pr_alloc_bins[i] == rounded) return i;
    return -1;
}
static int64_t pr_std_alloc(int64_t bytes) {
    int64_t rounded;
    void *out = NULL;
    int bin;
    if (bytes <= 0 || bytes > (1LL << 62)) return 0;
    rounded = (bytes + 15) / 16 * 16;
    if (rounded < 16) rounded = 16;
    pthread_mutex_lock(&pr_alloc_mu);
    bin = pr_alloc_bin(rounded);
    if (bin >= 0 && pr_bin_heads[bin] != NULL) {
        out = pr_bin_heads[bin];
        pr_bin_heads[bin] = *(void **)out;
    }
    if (out == NULL) {
        void **link = &pr_free_head;
        void *best = NULL;
        void **best_link = NULL;
        int64_t best_size = 0;
        int scanned = 0;
        while (*link != NULL && scanned < 32) {
            void *cur = *link;
            int64_t sz = ((int64_t *)cur)[-2];
            scanned++;
            if (sz >= rounded && sz <= rounded * 2 + 64) {
                if (best == NULL || sz < best_size) {
                    best = cur; best_link = link; best_size = sz;
                }
                if (sz == rounded) break;
            }
            link = (void **)cur;
        }
        if (best != NULL) {
            *best_link = *(void **)best;
            out = best;
        }
    }
    if (out == NULL) {
        char *base = (char *)malloc((size_t)(16 + rounded));
        if (base == NULL) {
            pthread_mutex_unlock(&pr_alloc_mu);
            return 0;
        }
        out = base + 16;
        ((int64_t *)out)[-2] = rounded;
    }
    ((int64_t *)out)[-1] = pr_alloc_magic;
    memset(out, 0, (size_t)rounded);
    pthread_mutex_unlock(&pr_alloc_mu);
    return (int64_t)(uintptr_t)out;
}
static int64_t pr_std_free(int64_t ptr) {
    void *p = (void *)(uintptr_t)ptr;
    int64_t sz;
    int bin;
    if (ptr == 0) return 0;
    pthread_mutex_lock(&pr_alloc_mu);
    sz = ((int64_t *)p)[-2];
    if (((int64_t *)p)[-1] != pr_alloc_magic || sz < 16 || sz % 16 != 0) {
        pthread_mutex_unlock(&pr_alloc_mu);
        return -1;
    }
    ((int64_t *)p)[-1] = 0;
    bin = pr_alloc_bin(sz);
    if (bin >= 0) {
        *(void **)p = pr_bin_heads[bin];
        pr_bin_heads[bin] = p;
    } else {
        *(void **)p = pr_free_head;
        pr_free_head = p;
    }
    pthread_mutex_unlock(&pr_alloc_mu);
    return 0;
}
static int64_t pr_std_extend(int64_t ptr, int64_t oldbytes, int64_t newbytes) {
    int64_t rounded;
    if (ptr == 0) return 0;
    if (newbytes <= oldbytes) return ptr;
    if (newbytes > (1LL << 62)) return 0;
    rounded = (newbytes + 15) / 16 * 16;
    if (((int64_t *)(uintptr_t)ptr)[-1] == pr_alloc_magic &&
        rounded <= ((int64_t *)(uintptr_t)ptr)[-2]) return ptr;
    return 0;
}

/* ---- environment overlay (real environ + bookkeeping) ---- */
typedef struct { char *name; int state; } PrEnvMark;
static PrEnvMark *pr_env_marks = NULL;
static int64_t pr_env_nmarks = 0;
static int64_t pr_env_capmarks = 0;
static int64_t pr_env_generation = 0;
static pthread_mutex_t pr_env_mu = PTHREAD_MUTEX_INITIALIZER;
static void pr_env_mark(const char *name, int state) {
    int64_t i;
    for (i = 0; i < pr_env_nmarks; i++) {
        if (strcmp(pr_env_marks[i].name, name) == 0) {
            pr_env_marks[i].state = state;
            return;
        }
    }
    if (pr_env_nmarks == pr_env_capmarks) {
        pr_env_capmarks = pr_env_capmarks == 0 ? 16 : pr_env_capmarks * 2;
        pr_env_marks = (PrEnvMark *)pr_realloc(
            pr_env_marks, sizeof(PrEnvMark) * (size_t)pr_env_capmarks);
    }
    pr_env_marks[pr_env_nmarks].name = strdup(name);
    pr_env_marks[pr_env_nmarks].state = state;
    pr_env_nmarks++;
}
static int pr_env_overlay_state(const char *name) {
    int64_t i;
    int state = 0;
    pthread_mutex_lock(&pr_env_mu);
    for (i = 0; i < pr_env_nmarks; i++) {
        if (strcmp(pr_env_marks[i].name, name) == 0) state = pr_env_marks[i].state;
    }
    pthread_mutex_unlock(&pr_env_mu);
    return state;
}
static int pr_env_set(const char *name, PrStr value) {
    char *buf;
    int ok;
    if (name[0] == '\0' || strchr(name, '=') != NULL) return 0;
    buf = (char *)pr_alloc((size_t)value.len + 1);
    memcpy(buf, value.data, (size_t)value.len);
    buf[value.len] = '\0';
    pthread_mutex_lock(&pr_env_mu);
    ok = setenv(name, buf, 1) == 0;
    if (ok) {
        pr_env_mark(name, 1);
        pr_env_generation++;
    }
    pthread_mutex_unlock(&pr_env_mu);
    return ok;
}
static int pr_env_remove(const char *name) {
    int was;
    pthread_mutex_lock(&pr_env_mu);
    was = getenv(name) != NULL;
    unsetenv(name);
    pr_env_mark(name, 2);
    if (was) pr_env_generation++;
    pthread_mutex_unlock(&pr_env_mu);
    return was;
}
static int pr_env_get_into(const char *name, PrValue place) {
    const char *value;
    pthread_mutex_lock(&pr_env_mu);
    value = getenv(name);
    if (value != NULL && place.tag == PR_REF) {
        place.u.ref->v = pr_str_lit(value, (int64_t)strlen(value));
    }
    pthread_mutex_unlock(&pr_env_mu);
    return value != NULL;
}
static int pr_cmp_strp(const void *a, const void *b) {
    return strcmp(*(char *const *)a, *(char *const *)b);
}

/* ---- unicode 15.0.0 (tables emitted from unicode_data.rs) ---- */
static int pr_uni_valid(int64_t cp) {
    return cp >= 0 && cp <= 0x10FFFF && !(cp >= 0xD800 && cp <= 0xDFFF);
}
static int pr_uni_in(const int (*table)[2], int n, int64_t cp) {
    int lo = 0, hi = n - 1;
    if (!pr_uni_valid(cp)) return 0;
    while (lo <= hi) {
        int mid = (lo + hi) / 2;
        if (cp < table[mid][0]) hi = mid - 1;
        else if (cp > table[mid][1]) lo = mid + 1;
        else return 1;
    }
    return 0;
}
static int64_t pr_uni_case(const int (*table)[3], int n, int64_t cp) {
    int lo = 0, hi = n - 1;
    if (!pr_uni_valid(cp)) return cp;
    while (lo <= hi) {
        int mid = (lo + hi) / 2;
        if (cp < table[mid][0]) hi = mid - 1;
        else if (cp > table[mid][1]) lo = mid + 1;
        else return cp + table[mid][2];
    }
    return cp;
}
static int64_t pr_utf8_decode(const char *data, int64_t len, int64_t i,
                              int64_t *advance) {
    unsigned char b0 = (unsigned char)data[i];
    int64_t cp;
    int n, k;
    if (b0 < 128) { *advance = 1; return b0; }
    if (b0 >= 240) { cp = b0 - 240; n = 4; }
    else if (b0 >= 224) { cp = b0 - 224; n = 3; }
    else if (b0 >= 192) { cp = b0 - 192; n = 2; }
    else { *advance = 1; return 0xFFFD; }
    if (i + n > len) { *advance = 1; return 0xFFFD; }
    for (k = 1; k < n; k++) {
        unsigned char b = (unsigned char)data[i + k];
        if (b < 128 || b >= 192) { *advance = 1; return 0xFFFD; }
        cp = cp * 64 + (b - 128);
    }
    if (!pr_uni_valid(cp)) { *advance = 1; return 0xFFFD; }
    if ((cp < 128 && n != 1) || (cp >= 128 && cp < 2048 && n != 2) ||
        (cp >= 2048 && cp < 65536 && n != 3) || (cp >= 65536 && n != 4)) {
        *advance = 1;
        return 0xFFFD;
    }
    *advance = n;
    return cp;
}

/* ---- threads / mutex / atomic / channel ---- */
typedef struct {
    pthread_t th;
    PrValue fn;
    PrValue arg;
    int64_t result;
    int started;
    int joined;
} PrThreadCtl;
static PrThreadCtl *pr_threads = NULL;
static int64_t pr_nthreads = 0;
static int64_t pr_capthreads = 0;
static pthread_mutex_t pr_threads_mu = PTHREAD_MUTEX_INITIALIZER;
static void *pr_thread_main(void *opaque) {
    PrThreadCtl *ctl = (PrThreadCtl *)opaque;
    PrValue args[1] = { ctl->arg };
    ctl->result = pr_as_int(pr_call_value(ctl->fn, args, 1));
    return NULL;
}
static int64_t pr_thread_spawn(PrValue fn, PrValue arg, int64_t stack_bytes) {
    PrThreadCtl *ctl;
    pthread_attr_t attr;
    int rc;
    pthread_mutex_lock(&pr_threads_mu);
    if (pr_nthreads == pr_capthreads) {
        pr_capthreads = pr_capthreads == 0 ? 16 : pr_capthreads * 2;
        pr_threads = (PrThreadCtl *)pr_realloc(
            pr_threads, sizeof(PrThreadCtl) * (size_t)pr_capthreads);
    }
    ctl = &pr_threads[pr_nthreads];
    ctl->fn = pr_deref(fn);
    ctl->arg = arg;
    ctl->result = 0;
    ctl->started = 0;
    ctl->joined = 0;
    pr_nthreads++;
    pthread_mutex_unlock(&pr_threads_mu);
    pthread_attr_init(&attr);
    if (stack_bytes >= 65536) {
        pthread_attr_setstacksize(&attr, (size_t)stack_bytes);
    }
    rc = pthread_create(&ctl->th, &attr, pr_thread_main, ctl);
    pthread_attr_destroy(&attr);
    if (rc != 0) return 0;
    ctl->started = 1;
    return pr_nthreads;
}
static _Thread_local int64_t pr_tls_slots[1024];
static int64_t pr_owner_id(void) {
    return (int64_t)(uintptr_t)pthread_self();
}
static int pr_mutex_lock(int64_t ptr, int try_only) {
    int64_t *words = (int64_t *)(uintptr_t)ptr;
    int64_t me = pr_owner_id();
    if (ptr == 0) return 0;
    for (;;) {
        int64_t expected = 0;
        if (__atomic_load_n(&words[1], __ATOMIC_SEQ_CST) == me &&
            __atomic_load_n(&words[0], __ATOMIC_SEQ_CST) == 1) return 0;
        if (__atomic_compare_exchange_n(&words[0], &expected, 1, 0,
                                        __ATOMIC_SEQ_CST, __ATOMIC_SEQ_CST)) {
            __atomic_store_n(&words[1], me, __ATOMIC_SEQ_CST);
            return 1;
        }
        if (try_only) return 0;
        sched_yield();
    }
}
typedef struct {
    int64_t *queue;
    int64_t cap, head, count;
    int closed;
    pthread_mutex_t mu;
    pthread_cond_t not_full;
    pthread_cond_t not_empty;
} PrChannel;
static int pr_channel_send(PrChannel *ch, int64_t x) {
    pthread_mutex_lock(&ch->mu);
    while (!ch->closed && ch->count >= ch->cap) {
        pthread_cond_wait(&ch->not_full, &ch->mu);
    }
    if (ch->closed) {
        pthread_mutex_unlock(&ch->mu);
        return 0;
    }
    ch->queue[(ch->head + ch->count) % ch->cap] = x;
    ch->count++;
    pthread_cond_signal(&ch->not_empty);
    pthread_mutex_unlock(&ch->mu);
    return 1;
}
static int pr_channel_recv(PrChannel *ch, int64_t *out) {
    pthread_mutex_lock(&ch->mu);
    while (ch->count == 0 && !ch->closed) {
        pthread_cond_wait(&ch->not_empty, &ch->mu);
    }
    if (ch->count == 0) {
        pthread_mutex_unlock(&ch->mu);
        return 0;
    }
    *out = ch->queue[ch->head];
    ch->head = (ch->head + 1) % ch->cap;
    ch->count--;
    pthread_cond_signal(&ch->not_full);
    pthread_mutex_unlock(&ch->mu);
    return 1;
}

/* ---- iterators ---- */
static PrArray *pr_iter_snapshot(PrValue v) {
    PrValue d = pr_deref(v);
    PrArray *ar = pr_array_new(0);
    int64_t i;
    if (d.tag == PR_STRUCT && strcmp(d.u.st->name, "RangeIter") == 0) {
        int64_t cur = pr_field_int(d, "cur");
        int64_t end = pr_field_int(d, "end");
        for (i = cur; i < end; i++) {
            pr_array_push_cell(ar, pr_cell_new(pr_int(i)));
        }
    } else if (d.tag == PR_STRUCT && strcmp(d.u.st->name, "VecIter") == 0) {
        int64_t idx = pr_field_int(d, "idx");
        for (i = 0; i < d.u.st->n; i++) {
            if (strcmp(d.u.st->fields[i], "items") == 0) {
                PrValue items = d.u.st->cells[i]->v;
                int64_t j;
                if (items.tag == PR_ARRAY) {
                    for (j = idx < 0 ? 0 : idx; j < items.u.ar->len; j++) {
                        pr_array_push_cell(
                            ar, pr_cell_new(items.u.ar->elems[j]->v));
                    }
                }
            }
        }
    } else if (d.tag == PR_ARRAY) {
        for (i = 0; i < d.u.ar->len; i++) {
            pr_array_push_cell(ar, pr_cell_new(d.u.ar->elems[i]->v));
        }
    }
    return ar;
}

/* ---- process ---- */
static char *pr_cstr(PrStr s) {
    char *buf = (char *)pr_alloc((size_t)s.len + 1);
    memcpy(buf, s.data, (size_t)s.len);
    buf[s.len] = '\0';
    return buf;
}
static char **pr_argv_of(PrStr prog, PrValue args_v, int64_t *out_n) {
    PrValue d = pr_deref(args_v);
    int64_t n = d.tag == PR_ARRAY ? d.u.ar->len : 0;
    char **argv = (char **)pr_alloc(sizeof(char *) * (size_t)(n + 2));
    int64_t i;
    argv[0] = pr_cstr(prog);
    for (i = 0; i < n; i++) {
        argv[i + 1] = pr_cstr(pr_bytes_of(d.u.ar->elems[i]->v));
    }
    argv[n + 1] = NULL;
    *out_n = n;
    return argv;
}
static int64_t pr_wait_code(int status) {
    if (WIFEXITED(status)) return WEXITSTATUS(status);
    if (WIFSIGNALED(status)) return 128 + WTERMSIG(status);
    return 1;
}
/* Spawn with an exec-error pipe: Err(-errno) when exec fails. */
static int64_t pr_spawn_common(PrStr prog, PrValue args_v, int capture,
                               const char *input, int64_t input_len,
                               int has_input, int64_t *out_pid,
                               int *out_fd, PrStr *captured) {
    int errpipe[2];
    int outpipe[2] = { -1, -1 };
    int inpipe[2] = { -1, -1 };
    pid_t pid;
    int exec_errno = 0;
    ssize_t got;
    if (pipe(errpipe) != 0) return -errno;
    fcntl(errpipe[1], F_SETFD, FD_CLOEXEC);
    if (capture && pipe(outpipe) != 0) return -errno;
    if (has_input && pipe(inpipe) != 0) return -errno;
    fflush(stdout);
    pid = fork();
    if (pid < 0) return -errno;
    if (pid == 0) {
        char **argv;
        int64_t n;
        close(errpipe[0]);
        if (capture) {
            dup2(outpipe[1], 1);
            close(outpipe[0]);
            close(outpipe[1]);
        }
        if (has_input) {
            dup2(inpipe[0], 0);
            close(inpipe[0]);
            close(inpipe[1]);
        } else {
            int devnull = open("/dev/null", O_RDONLY);
            if (devnull >= 0) dup2(devnull, 0);
        }
        argv = pr_argv_of(prog, args_v, &n);
        execvp(argv[0], argv);
        exec_errno = errno;
        (void)!write(errpipe[1], &exec_errno, sizeof(exec_errno));
        _exit(127);
    }
    close(errpipe[1]);
    got = read(errpipe[0], &exec_errno, sizeof(exec_errno));
    close(errpipe[0]);
    if (got == (ssize_t)sizeof(exec_errno) && exec_errno != 0) {
        int status;
        if (capture) { close(outpipe[0]); close(outpipe[1]); }
        if (has_input) { close(inpipe[0]); close(inpipe[1]); }
        waitpid(pid, &status, 0);
        return -(int64_t)exec_errno;
    }
    *out_pid = (int64_t)pid;
    if (has_input) {
        int64_t off = 0;
        close(inpipe[0]);
        while (off < input_len) {
            ssize_t w = write(inpipe[1], input + off,
                              (size_t)(input_len - off));
            if (w <= 0) break;
            off += w;
        }
        close(inpipe[1]);
    }
    if (capture) {
        close(outpipe[1]);
        if (captured != NULL) {
            PrBuf buf;
            char tmp[4096];
            ssize_t r;
            buf.data = NULL; buf.len = 0; buf.cap = 0;
            while ((r = read(outpipe[0], tmp, sizeof(tmp))) > 0) {
                pr_buf_append(&buf, tmp, r);
            }
            close(outpipe[0]);
            if (buf.data == NULL) {
                buf.data = (char *)pr_alloc(1);
                buf.data[0] = '\0';
            }
            captured->data = buf.data;
            captured->len = buf.len;
            *out_fd = -1;
        } else {
            *out_fd = outpipe[0];
        }
    } else {
        *out_fd = -1;
    }
    return 0;
}

/* ---- fs handle tables ---- */
typedef struct {
    char **names;
    int64_t *inos;
    int64_t n, pos, last_ino;
    int used;
} PrDirState;
static PrDirState *pr_dirs = NULL;
static int64_t pr_ndirs = 0;
static FILE **pr_readers = NULL;
static int64_t pr_nreaders = 0;
typedef struct { char *data; int64_t len; int used; } PrMapState;
static PrMapState *pr_maps = NULL;
static int64_t pr_nmaps = 0;
static pthread_mutex_t pr_fs_mu = PTHREAD_MUTEX_INITIALIZER;
static int64_t pr_handle_new(int64_t *count) {
    pthread_mutex_lock(&pr_fs_mu);
    *count += 1;
    pthread_mutex_unlock(&pr_fs_mu);
    return *count;
}
static void pr_fill_file_info(PrValue place, const struct stat *st) {
    pr_set_field(place, "mode", pr_int((int64_t)st->st_mode));
    pr_set_field(place, "size", pr_int((int64_t)st->st_size));
    pr_set_field(place, "mtime", pr_int((int64_t)st->st_mtime));
    pr_set_field(place, "ino", pr_int((int64_t)st->st_ino));
    pr_set_field(place, "dev", pr_int((int64_t)st->st_dev));
    pr_set_field(place, "atime", pr_int((int64_t)st->st_atime));
    pr_set_field(place, "ctime", pr_int((int64_t)st->st_ctime));
}
static PrValue pr_file_info_new(void) {
    const char *fields[7] = { "mode", "size", "mtime", "ino",
                              "dev", "atime", "ctime" };
    PrValue values[7];
    int i;
    for (i = 0; i < 7; i++) values[i] = pr_int(0);
    return pr_make_struct("FileInfo", 7, fields, values);
}

/* ---- websocket ---- */
static void pr_sha1(const unsigned char *data, int64_t len,
                    unsigned char out[20]) {
    uint32_t h[5] = { 0x67452301u, 0xEFCDAB89u, 0x98BADCFEu,
                      0x10325476u, 0xC3D2E1F0u };
    uint64_t bit_len = (uint64_t)len * 8u;
    int64_t total = ((len + 9 + 63) / 64) * 64;
    unsigned char *msg = (unsigned char *)pr_alloc((size_t)total);
    int64_t chunk;
    memset(msg, 0, (size_t)total);
    memcpy(msg, data, (size_t)len);
    msg[len] = 0x80;
    for (chunk = 0; chunk < 8; chunk++) {
        msg[total - 1 - chunk] = (unsigned char)(bit_len >> (chunk * 8));
    }
    for (chunk = 0; chunk < total; chunk += 64) {
        uint32_t w[80];
        uint32_t a, b, c, d, e;
        int i;
        for (i = 0; i < 16; i++) {
            const unsigned char *p = msg + chunk + i * 4;
            w[i] = ((uint32_t)p[0] << 24) | ((uint32_t)p[1] << 16) |
                   ((uint32_t)p[2] << 8) | (uint32_t)p[3];
        }
        for (i = 16; i < 80; i++) {
            uint32_t x = w[i - 3] ^ w[i - 8] ^ w[i - 14] ^ w[i - 16];
            w[i] = (x << 1) | (x >> 31);
        }
        a = h[0]; b = h[1]; c = h[2]; d = h[3]; e = h[4];
        for (i = 0; i < 80; i++) {
            uint32_t f, k, tmp;
            if (i < 20) { f = (b & c) | ((~b) & d); k = 0x5A827999u; }
            else if (i < 40) { f = b ^ c ^ d; k = 0x6ED9EBA1u; }
            else if (i < 60) { f = (b & c) | (b & d) | (c & d); k = 0x8F1BBCDCu; }
            else { f = b ^ c ^ d; k = 0xCA62C1D6u; }
            tmp = ((a << 5) | (a >> 27)) + f + e + k + w[i];
            e = d; d = c;
            c = (b << 30) | (b >> 2);
            b = a; a = tmp;
        }
        h[0] += a; h[1] += b; h[2] += c; h[3] += d; h[4] += e;
    }
    for (chunk = 0; chunk < 5; chunk++) {
        out[chunk * 4] = (unsigned char)(h[chunk] >> 24);
        out[chunk * 4 + 1] = (unsigned char)(h[chunk] >> 16);
        out[chunk * 4 + 2] = (unsigned char)(h[chunk] >> 8);
        out[chunk * 4 + 3] = (unsigned char)h[chunk];
    }
}
static PrStr pr_base64(const unsigned char *data, int64_t len) {
    static const char table[] =
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    PrBuf buf;
    int64_t i;
    PrStr out;
    buf.data = NULL; buf.len = 0; buf.cap = 0;
    for (i = 0; i < len; i += 3) {
        int64_t rem = len - i;
        uint32_t n = ((uint32_t)data[i] << 16) |
                     ((uint32_t)(rem > 1 ? data[i + 1] : 0) << 8) |
                     (uint32_t)(rem > 2 ? data[i + 2] : 0);
        char quad[4];
        quad[0] = table[(n >> 18) & 63];
        quad[1] = table[(n >> 12) & 63];
        quad[2] = rem > 1 ? table[(n >> 6) & 63] : '=';
        quad[3] = rem > 2 ? table[n & 63] : '=';
        pr_buf_append(&buf, quad, 4);
    }
    if (buf.data == NULL) {
        buf.data = (char *)pr_alloc(1);
        buf.data[0] = '\0';
    }
    out.data = buf.data;
    out.len = buf.len;
    return out;
}
typedef struct {
    int connected;
    char *path;
    char **headers;
    int64_t nheaders;
    char *subprotocol;
    int64_t timeout_ms;
    int64_t recv_len;
    int64_t last_close_code;
    PrBuf send_buf;
    int send_open;
    int used;
} PrWsState;
static PrWsState *pr_ws = NULL;
static int64_t pr_nws = 0;
static int pr_ws_connect_attempt(PrStr url) {
    char *text = pr_cstr(url);
    int secure = 0;
    const char *rest;
    const char *slash;
    const char *colon;
    char host[512];
    char path[1024];
    int port;
    struct addrinfo hints;
    struct addrinfo *res = NULL;
    struct addrinfo *ai;
    int sock = -1;
    char request[2048];
    char response[1024];
    ssize_t got;
    if (strncmp(text, "ws://", 5) == 0) rest = text + 5;
    else if (strncmp(text, "wss://", 6) == 0) { secure = 1; rest = text + 6; }
    else return 0;
    if (strchr(rest, '#') != NULL || strchr(rest, '@') != NULL) return 0;
    slash = strchr(rest, '/');
    if (slash != NULL) {
        size_t hlen = (size_t)(slash - rest);
        if (hlen == 0 || hlen >= sizeof(host)) return 0;
        memcpy(host, rest, hlen);
        host[hlen] = '\0';
        snprintf(path, sizeof(path), "%s", slash);
    } else {
        if (strlen(rest) == 0 || strlen(rest) >= sizeof(host)) return 0;
        snprintf(host, sizeof(host), "%s", rest);
        snprintf(path, sizeof(path), "/");
    }
    colon = strrchr(host, ':');
    port = secure ? 443 : 80;
    if (colon != NULL) {
        char *end = NULL;
        long p = strtol(colon + 1, &end, 10);
        if (end == colon + 1 || *end != '\0' || p < 1 || p > 65535) return 0;
        port = (int)p;
        host[colon - host] = '\0';
    }
    if (host[0] == '\0' || secure) return 0;
    memset(&hints, 0, sizeof(hints));
    hints.ai_family = AF_UNSPEC;
    hints.ai_socktype = SOCK_STREAM;
    {
        char port_str[16];
        snprintf(port_str, sizeof(port_str), "%d", port);
        if (getaddrinfo(host, port_str, &hints, &res) != 0) return 0;
    }
    for (ai = res; ai != NULL; ai = ai->ai_next) {
        sock = socket(ai->ai_family, ai->ai_socktype, ai->ai_protocol);
        if (sock < 0) continue;
        if (connect(sock, ai->ai_addr, ai->ai_addrlen) == 0) break;
        close(sock);
        sock = -1;
    }
    freeaddrinfo(res);
    if (sock < 0) return 0;
    {
        struct timeval tv;
        tv.tv_sec = 5;
        tv.tv_usec = 0;
        setsockopt(sock, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));
    }
    snprintf(request, sizeof(request),
             "GET %s HTTP/1.1\r\nHost: %s:%d\r\nUpgrade: websocket\r\n"
             "Connection: Upgrade\r\n"
             "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n"
             "Sec-WebSocket-Version: 13\r\n\r\n", path, host, port);
    if (send(sock, request, strlen(request), 0) < 0) {
        close(sock);
        return 0;
    }
    got = recv(sock, response, sizeof(response) - 1, 0);
    close(sock);
    if (got <= 0) return 0;
    response[got] = '\0';
    return strstr(response, " 101") != NULL;
}

/* ---- async: eager drive model (mirrors IR Exec::drive) ---- */
enum { PR_FUT_CALL, PR_FUT_READY, PR_FUT_YIELD, PR_FUT_SLEEP, PR_FUT_SELECT };
typedef struct PrFuture {
    int kind;
    int64_t fn;
    PrValue *args;
    int64_t nargs;
    PrValue ready;
    int64_t ms;
    PrValue *arms;
    int64_t narms;
} PrFuture;
typedef struct {
    PrFuture *fut;
    int status; /* 0 pending, 1 done, 2 cancelled */
    PrValue result;
} PrTask;
static PrTask *pr_tasks = NULL;
static int64_t pr_ntasks = 0;
static int64_t pr_captasks = 0;
static int64_t *pr_ready_q = NULL;
static int64_t pr_ready_n = 0;
static int64_t pr_ready_head = 0;
static int64_t *pr_detached = NULL;
static int64_t pr_ndetached = 0;
static PrValue pr_future_value(PrFuture *fut) {
    PrValue r;
    r.tag = PR_FUTURE;
    r.u.fut = fut;
    return r;
}
static PrFuture *pr_future_new(int kind) {
    PrFuture *fut = (PrFuture *)pr_alloc(sizeof(PrFuture));
    memset(fut, 0, sizeof(PrFuture));
    fut->kind = kind;
    fut->ready = pr_unit();
    return fut;
}
static PrValue pr_make_future(int64_t fn, PrValue *args, int64_t nargs) {
    PrFuture *fut = pr_future_new(PR_FUT_CALL);
    int64_t i;
    fut->fn = fn;
    fut->nargs = nargs;
    if (nargs > 0) {
        fut->args = (PrValue *)pr_alloc(sizeof(PrValue) * (size_t)nargs);
        for (i = 0; i < nargs; i++) fut->args[i] = args[i];
    }
    return pr_future_value(fut);
}
static PrValue pr_drive(PrValue v);
static void pr_drain_ready(void) {
    while (pr_ready_head < pr_ready_n) {
        int64_t idx = pr_ready_q[pr_ready_head++];
        if (idx < pr_ntasks && pr_tasks[idx].status == 0) {
            PrValue task;
            task.tag = PR_TASK;
            task.u.fn = idx + 1;
            (void)pr_drive(task);
        }
    }
    pr_ready_head = 0;
    pr_ready_n = 0;
    {
        int64_t i;
        int64_t n = pr_ndetached;
        int64_t *list = pr_detached;
        pr_detached = NULL;
        pr_ndetached = 0;
        for (i = 0; i < n; i++) {
            if (list[i] < pr_ntasks && pr_tasks[list[i]].status == 0) {
                PrValue task;
                task.tag = PR_TASK;
                task.u.fn = list[i] + 1;
                (void)pr_drive(task);
            }
        }
    }
}
static int pr_select_rank(PrValue v, int64_t *ms) {
    PrValue d = pr_deref(v);
    *ms = 0;
    if (d.tag == PR_FUTURE) {
        switch (d.u.fut->kind) {
            case PR_FUT_READY: return 0;
            case PR_FUT_YIELD: return 1;
            case PR_FUT_SLEEP: *ms = d.u.fut->ms; return 3;
            default: return 2;
        }
    }
    if (d.tag == PR_TASK) {
        int64_t idx = d.u.fn - 1;
        if (idx >= 0 && idx < pr_ntasks && pr_tasks[idx].status != 0) return 0;
        return 2;
    }
    return 0;
}
static PrValue pr_drive(PrValue v) {
    PrValue d = pr_deref(v);
    if (d.tag == PR_FUTURE) {
        PrFuture *fut = d.u.fut;
        switch (fut->kind) {
            case PR_FUT_CALL:
                return pr_call_fn(fut->fn, fut->args, fut->nargs, NULL, 0);
            case PR_FUT_READY:
                return fut->ready;
            case PR_FUT_YIELD:
                pr_drain_ready();
                return pr_int(0);
            case PR_FUT_SLEEP:
                pr_drain_ready();
                return pr_int(fut->ms);
            case PR_FUT_SELECT: {
                int64_t i, best = -1, best_ms = 0;
                int best_rank = 99;
                for (i = 0; i < fut->narms; i++) {
                    int64_t ms;
                    int rank = pr_select_rank(fut->arms[i], &ms);
                    if (rank < best_rank ||
                        (rank == best_rank && rank == 3 && ms < best_ms)) {
                        best_rank = rank;
                        best_ms = ms;
                        best = i;
                    }
                }
                if (best < 0) return pr_int(-1);
                return pr_drive(fut->arms[best]);
            }
        }
    }
    if (d.tag == PR_TASK) {
        int64_t idx = d.u.fn - 1;
        if (idx < 0 || idx >= pr_ntasks) return pr_int(-1);
        if (pr_tasks[idx].status == 1) return pr_tasks[idx].result;
        if (pr_tasks[idx].status == 2) return pr_int(-1);
        if (pr_tasks[idx].fut != NULL) {
            PrValue result = pr_drive(pr_future_value(pr_tasks[idx].fut));
            pr_tasks[idx].status = 1;
            pr_tasks[idx].result = result;
            return result;
        }
        return pr_int(-1);
    }
    return d;
}
/* TK4 non-consuming status: status 1 done, 2 cancelled. */
static int64_t pr_task_status(int64_t handle, int64_t cancelled_only) {
    int64_t idx = handle - 1;
    if (idx < 0 || idx >= pr_ntasks) return 0;
    if (cancelled_only) return pr_tasks[idx].status == 2 ? 1 : 0;
    return pr_tasks[idx].status != 0 ? 1 : 0;
}
/* TK5/TK13 clocks: monotonic/wall ms + paused virtual clock. */
static int64_t pr_clock_paused = 0;
static int64_t pr_clock_virtual = 0;
static int64_t pr_real_now_ms(void) {
    struct timespec ts;
    if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0) return -1;
    return (int64_t)ts.tv_sec * 1000 + ts.tv_nsec / 1000000;
}
static int64_t pr_cancel_task(int64_t handle) {
    int64_t idx = handle - 1;
    if (idx < 0 || idx >= pr_ntasks) return 0;
    if (pr_tasks[idx].status != 0) return 0;
    if (pr_tasks[idx].fut != NULL &&
        pr_tasks[idx].fut->kind == PR_FUT_SELECT) {
        int64_t i;
        for (i = 0; i < pr_tasks[idx].fut->narms; i++) {
            PrValue arm = pr_deref(pr_tasks[idx].fut->arms[i]);
            if (arm.tag == PR_TASK) (void)pr_cancel_task(arm.u.fn);
        }
    }
    pr_tasks[idx].fut = NULL;
    pr_tasks[idx].status = 2;
    return 1;
}

/* vec_data_ptr identity pool */
static int64_t *pr_data_pool = NULL;
static int64_t pr_data_pool_n = 0;
static int64_t *pr_data_alloc = NULL;
static int64_t pr_data_alloc_n = 0;
static int64_t pr_data_next = 1;
static pthread_mutex_t pr_data_mu = PTHREAD_MUTEX_INITIALIZER;
static PrValue pr_builtin(int code, PrValue *args, int64_t nargs) {
    PrValue a0 = pr_arg(args, nargs, 0);
    PrValue a1 = pr_arg(args, nargs, 1);
    PrValue a2 = pr_arg(args, nargs, 2);
    int64_t x = pr_as_int(a0);
    int64_t y = pr_as_int(a1);
    int64_t out;
    switch (code) {
        case PR_B_PRINT: case PR_B_EPRINT: {
            PrStr s = nargs >= 1 ? pr_display_str(a0) : pr_bytes_of(a0);
            if (nargs >= 1 && s.len > 0) fwrite(s.data, 1, (size_t)s.len, stdout);
            return pr_int(nargs >= 1 ? s.len : 0);
        }
        case PR_B_PRINTLN: case PR_B_EPRINTLN: {
            PrStr s = nargs >= 1 ? pr_display_str(a0) : pr_bytes_of(a0);
            if (nargs >= 1 && s.len > 0) fwrite(s.data, 1, (size_t)s.len, stdout);
            putchar(10);
            return pr_int((nargs >= 1 ? s.len : 0) + 1);
        }
        case PR_B_PRINT_I64: case PR_B_PRINT_F64: case PR_B_PRINT_BOOL: {
            PrStr s = pr_display_str(a0);
            if (s.len > 0) fwrite(s.data, 1, (size_t)s.len, stdout);
            return pr_int(s.len);
        }
        case PR_B_PRINTLN_I64: case PR_B_PRINTLN_F64: case PR_B_PRINTLN_BOOL: {
            PrStr s = pr_display_str(a0);
            if (s.len > 0) fwrite(s.data, 1, (size_t)s.len, stdout);
            putchar(10);
            return pr_int(s.len + 1);
        }
        case PR_B_PANIC:
            pr_panic(nargs >= 1 ? x : 0);
            return pr_unit();
        case PR_B_WRAPPING_ADD:
            return pr_int((int64_t)((uint64_t)x + (uint64_t)y));
        case PR_B_WRAPPING_SUB:
            return pr_int((int64_t)((uint64_t)x - (uint64_t)y));
        case PR_B_WRAPPING_MUL:
            return pr_int((int64_t)((uint64_t)x * (uint64_t)y));
        case PR_B_WRAPPING_NEG:
            return pr_int((int64_t)(0u - (uint64_t)x));
        case PR_B_WRAPPING_SHL:
            return pr_int((int64_t)((uint64_t)x << (unsigned)(((y % 64) + 64) % 64)));
        case PR_B_WRAPPING_SHR:
            return pr_int(pr_shr(x, ((y % 64) + 64) % 64));
        case PR_B_CHECKED_ADD:
            return pr_checked_add(x, y, &out) ? pr_some(pr_int(out)) : pr_none();
        case PR_B_CHECKED_SUB:
            return pr_checked_sub(x, y, &out) ? pr_some(pr_int(out)) : pr_none();
        case PR_B_CHECKED_MUL:
            return pr_checked_mul(x, y, &out) ? pr_some(pr_int(out)) : pr_none();
        case PR_B_STRING_NEW:
            return pr_str_lit("", 0);
        case PR_B_STRING_LEN: case PR_B_STR_LEN: {
            PrValue v = pr_deref(a0);
            return pr_int(v.tag == PR_STR ? v.u.s.len : 0);
        }
        case PR_B_STRING_PUSH:
            (void)pr_std_string_push(a0, a1);
            return pr_unit();
        case PR_B_STRING_PUSH_STR:
            return pr_std_string_push(a0, a1);
        case PR_B_VEC_NEW:
            return pr_array_value(pr_array_new(0));
        /* Init/clear/free reset the referenced cell to an empty
           vec whatever it held; a non-reference argument is
           unobservable and still returns 0. */
        case PR_B_VEC_INIT: case PR_B_VEC_CLEAR: case PR_B_VEC_FREE:
            if (a0.tag == PR_REF) {
                if (a0.u.ref->v.tag == PR_ARRAY) {
                    PrArray *ar = a0.u.ref->v.u.ar;
                    int64_t ei;
                    for (ei = 0; ei < ar->len; ei++) {
                        (void)pr_drop_value(pr_ref(ar->elems[ei]));
                    }
                }
                if (code == PR_B_VEC_FREE &&
                    a0.u.ref->v.tag == PR_ARRAY &&
                    a0.u.ref->v.u.ar->data_id != 0) {
                    pthread_mutex_lock(&pr_data_mu);
                    pr_data_pool = (int64_t *)pr_realloc(
                        pr_data_pool,
                        sizeof(int64_t) * (size_t)(pr_data_pool_n + 1));
                    pr_data_pool[pr_data_pool_n++] =
                        a0.u.ref->v.u.ar->data_id;
                    pthread_mutex_unlock(&pr_data_mu);
                }
                a0.u.ref->v = pr_array_value(pr_array_new(0));
            }
            return pr_int(0);
        case PR_B_VEC_GET: {
            PrValue v = pr_deref(a0);
            if (v.tag != PR_ARRAY) pr_trap("vec_get on non-vec");
            if (y < 0 || y >= v.u.ar->len) return pr_none();
            return pr_some(v.u.ar->elems[y]->v);
        }
        case PR_B_VEC_PUSH:
            (void)pr_std_vec_push(a0, a1);
            return pr_int(0);
        case PR_B_VEC_LEN: {
            PrValue v = pr_deref(a0);
            return pr_int(v.tag == PR_ARRAY ? v.u.ar->len : 0);
        }
        case PR_B_VEC_AT: {
            PrValue v = pr_deref(a0);
            if (v.tag != PR_ARRAY) pr_trap("vec_at on non-vec");
            if (y < 0 || y >= v.u.ar->len) {
                pr_trapf("vec_at index %lld out of bounds trap", (long long)y);
            }
            return v.u.ar->elems[y]->v;
        }
        case PR_B_VEC_SET:
            if (a0.tag == PR_REF && a0.u.ref->v.tag == PR_ARRAY &&
                y >= 0 && y < a0.u.ref->v.u.ar->len) {
                (void)pr_drop_value(pr_ref(a0.u.ref->v.u.ar->elems[y]));
                a0.u.ref->v.u.ar->elems[y]->v = a2;
                return pr_bool(1);
            }
            return pr_bool(0);
        case PR_B_VEC_POP:
            return pr_std_vec_pop(a0);
        case PR_B_MAP_NEW:
            return pr_map_value(pr_map_new());
        case PR_B_MAP_INIT: case PR_B_MAP_CLEAR: case PR_B_MAP_FREE:
            if (a0.tag == PR_REF) {
                if (a0.u.ref->v.tag == PR_MAP) {
                    PrMap *mp = a0.u.ref->v.u.mp;
                    int64_t mi;
                    for (mi = 0; mi < mp->len; mi++) {
                        (void)pr_drop_value(pr_ref(mp->vals[mi]));
                    }
                }
                a0.u.ref->v = pr_map_value(pr_map_new());
            }
            return pr_int(0);
        case PR_B_MAP_LEN: {
            PrValue v = pr_deref(a0);
            return pr_int(v.tag == PR_MAP ? v.u.mp->len : 0);
        }
        case PR_B_MAP_GET: case PR_B_MAP_CONTAINS: {
            PrValue v = pr_deref(a0);
            int64_t at = v.tag == PR_MAP
                ? pr_map_find(v.u.mp, pr_deref(a1)) : -1;
            if (code == PR_B_MAP_CONTAINS) return pr_bool(at >= 0);
            return at >= 0 ? pr_some(v.u.mp->vals[at]->v) : pr_none();
        }
        case PR_B_MAP_PUT:
            return pr_bool(pr_std_map_put(a0, pr_deref(a1), pr_deref(a2)));
        case PR_B_MAP_REMOVE:
            return pr_bool(pr_std_map_remove(a0, pr_deref(a1)));
        case PR_B_BOX_NEW:
            return pr_box_value(0, 0);
        case PR_B_BOX_INIT: case PR_B_BOX_SET:
            return pr_bool(pr_std_box_store(a0, y, code == PR_B_BOX_INIT));
        case PR_B_BOX_GET: {
            PrValue v = pr_deref(a0);
            if (v.tag == PR_BOX && v.u.bx->has) return pr_some(pr_int(v.u.bx->v));
            return pr_none();
        }
        case PR_B_BOX_FREE:
            if (a0.tag == PR_REF) a0.u.ref->v = pr_box_value(0, 0);
            return pr_int(0);
        /* math: domain errors are NaN, never a trap. The pi/e
           literals are the shortest spellings of the same doubles
           as Rust std::f64::consts::PI / E. */
        case PR_B_MATH_NAN:
            return pr_float(NAN);
        case PR_B_MATH_PI:
            return pr_float(3.141592653589793);
        case PR_B_MATH_E:
            return pr_float(2.718281828459045);
        case PR_B_MATH_ABS:
            return pr_float(fabs(pr_as_float(a0)));
        case PR_B_MATH_FLOOR:
            return pr_float(floor(pr_as_float(a0)));
        case PR_B_MATH_CEIL:
            return pr_float(ceil(pr_as_float(a0)));
        case PR_B_MATH_SQRT:
            return pr_float(sqrt(pr_as_float(a0)));
        case PR_B_MATH_EXP:
            return pr_float(exp(pr_as_float(a0)));
        case PR_B_MATH_LN: case PR_B_MATH_LOG10: {
            double fx = pr_as_float(a0);
            /* Pirbaba returns NaN for x <= 0 (log(0) is -inf). */
            if (fx <= 0.0) return pr_float(NAN);
            return pr_float(code == PR_B_MATH_LN ? log(fx) : log10(fx));
        }
        case PR_B_MATH_POW:
            return pr_float(pow(pr_as_float(a0), pr_as_float(a1)));
        case PR_B_MATH_SIN:
            return pr_float(sin(pr_as_float(a0)));
        case PR_B_MATH_COS:
            return pr_float(cos(pr_as_float(a0)));
        case PR_B_MATH_TAN:
            return pr_float(tan(pr_as_float(a0)));
        case PR_B_MATH_ATAN:
            return pr_float(atan(pr_as_float(a0)));
        case PR_B_MATH_ASIN:
            return pr_float(asin(pr_as_float(a0)));
        case PR_B_MATH_ACOS:
            return pr_float(acos(pr_as_float(a0)));
        case PR_B_MATH_FACT: {
            double fx = pr_as_float(a0);
            double acc = 1.0;
            double i;
            if (fx < 0.0 || fx != floor(fx) || fx > 170.0) {
                return pr_float(NAN);
            }
            for (i = 2.0; i <= fx; i += 1.0) acc *= i;
            return pr_float(acc);
        }
        case PR_B_PARSE_I64:
            return pr_parse_i64(pr_display_str(a0), &out)
                ? pr_some(pr_int(out)) : pr_none();
        case PR_B_PARSE_F64: {
            double fv;
            return pr_parse_f64(pr_display_str(a0), &fv)
                ? pr_some(pr_float(fv)) : pr_none();
        }
        case PR_B_CHAR_CODE:
            return pr_int(x);
        case PR_B_CHAR_OF: case PR_B_CHAR_FROM_CODE: {
            uint32_t c = (uint32_t)x;
            if (pr_char_valid(c)) {
                return code == PR_B_CHAR_FROM_CODE
                    ? pr_some(pr_char((int64_t)c)) : pr_char((int64_t)c);
            }
            if (code == PR_B_CHAR_FROM_CODE) return pr_none();
            pr_trap("char_of invalid codepoint trap");
            return pr_unit();
        }
        case PR_B_F64_BITS: {
            double fv = pr_as_float(a0);
            int64_t bits;
            memcpy(&bits, &fv, sizeof(bits));
            return pr_int(bits);
        }
        case PR_B_BITS_F64: {
            double fv;
            memcpy(&fv, &x, sizeof(fv));
            return pr_float(fv);
        }
        case PR_B_ARGC:
            return pr_int(pr_argc);
        case PR_B_FORGET: {
            PrValue d = pr_deref(a0);
            if (d.tag == PR_TASK) {
                int64_t idx = d.u.fn - 1;
                if (idx >= 0 && idx < pr_ntasks) {
                    pr_detached = (int64_t *)pr_realloc(
                        pr_detached,
                        sizeof(int64_t) * (size_t)(pr_ndetached + 1));
                    pr_detached[pr_ndetached++] = idx;
                }
            }
            return pr_unit();
        }
        case PR_B_PRINT_STRING: case PR_B_PRINTLN_STRING: {
            PrStr s = pr_bytes_of(a0);
            int64_t n = s.len;
            if (s.len > 0) fwrite(s.data, 1, (size_t)s.len, stdout);
            if (code == PR_B_PRINTLN_STRING) { putchar('\n'); n++; }
            return pr_int(n);
        }
        case PR_B_EPRINT_I64: case PR_B_EPRINTLN_I64:
            pr_write_display(a0);
            if (code == PR_B_EPRINTLN_I64) putchar('\n');
            return pr_int(0);
        case PR_B_TZCNT:
            return pr_int(x == 0 ? 64 : __builtin_ctzll((unsigned long long)x));
        case PR_B_POPCNT:
            return pr_int(__builtin_popcountll((unsigned long long)x));
        case PR_B_F32_BITS: {
            float fv = (float)pr_as_float(a0);
            int32_t bits;
            memcpy(&bits, &fv, sizeof(bits));
            return pr_int(bits);
        }
        case PR_B_BITS_F32: {
            int32_t bits = (int32_t)x;
            float fv;
            memcpy(&fv, &bits, sizeof(fv));
            return pr_float((double)fv);
        }
        case PR_B_CAST:
            return a0;
        case PR_B_TRAP:
            pr_trap("trap");
            return pr_unit();
        case PR_B_RUNTIME_CELL:
            if (x < 0 || x >= 8192) {
                pr_trapf("runtime_cell(%lld) out of range trap", (long long)x);
            }
            return pr_int((int64_t)(uintptr_t)&pr_cells[x]);
        case PR_B_LOAD8:
            return pr_int((int64_t)*(unsigned char *)(uintptr_t)(x + y));
        case PR_B_STORE8:
            *(unsigned char *)(uintptr_t)(x + y) =
                (unsigned char)pr_as_int(a2);
            return pr_int(pr_as_int(a2));
        case PR_B_LOAD64: {
            int64_t v;
            memcpy(&v, (void *)(uintptr_t)(x + y * 8), 8);
            return pr_int(v);
        }
        case PR_B_STORE64: {
            int64_t v = pr_as_int(a2);
            memcpy((void *)(uintptr_t)(x + y * 8), &v, 8);
            return pr_int(v);
        }
        case PR_B_LOAD64_BYTE: {
            int64_t v;
            memcpy(&v, (void *)(uintptr_t)(x + y), 8);
            return pr_int(v);
        }
        case PR_B_STORE64_BYTE: {
            int64_t v = pr_as_int(a2);
            memcpy((void *)(uintptr_t)(x + y), &v, 8);
            return pr_int(v);
        }
        case PR_B_STR_PTR: {
            PrStr s = pr_bytes_of(a0);
            return pr_int((int64_t)(uintptr_t)s.data);
        }
        case PR_B_MEMCPY:
            memcpy((void *)(uintptr_t)x, (void *)(uintptr_t)y,
                   (size_t)pr_as_int(a2));
            return pr_int(x);
        case PR_B_ATOMIC_LOAD:
            return pr_int(__atomic_load_n(
                (int64_t *)(uintptr_t)(x + y * 8), __ATOMIC_SEQ_CST));
        case PR_B_ATOMIC_STORE: case PR_B_ATOMIC_SWAP:
            return pr_int(__atomic_exchange_n(
                (int64_t *)(uintptr_t)(x + y * 8), pr_as_int(a2),
                __ATOMIC_SEQ_CST));
        case PR_B_ATOMIC_ADD:
            return pr_int(__atomic_fetch_add(
                (int64_t *)(uintptr_t)(x + y * 8), pr_as_int(a2),
                __ATOMIC_SEQ_CST));
        case PR_B_ATOMIC_CAS: {
            int64_t expected = pr_as_int(a2);
            int64_t desired = pr_as_int(pr_arg(args, nargs, 3));
            (void)__atomic_compare_exchange_n(
                (int64_t *)(uintptr_t)(x + y * 8), &expected, desired, 0,
                __ATOMIC_SEQ_CST, __ATOMIC_SEQ_CST);
            return pr_int(expected);
        }
        case PR_B_CPU_PAUSE:
#if defined(__x86_64__) || defined(__i386__)
            __builtin_ia32_pause();
#endif
            return pr_int(0);
        case PR_B_FENCE:
            __atomic_thread_fence(__ATOMIC_SEQ_CST);
            return pr_int(0);
        case PR_B_STD_ALLOC: {
            /* A dropped/freed Vec buffer is reused first (same
               allocator in the assembly oracle). */
            int64_t id = 0;
            pthread_mutex_lock(&pr_data_mu);
            if (pr_data_pool_n > 0) {
                id = pr_data_pool[--pr_data_pool_n];
                pr_data_alloc = (int64_t *)pr_realloc(
                    pr_data_alloc,
                    sizeof(int64_t) * (size_t)(pr_data_alloc_n + 1));
                pr_data_alloc[pr_data_alloc_n++] = id;
            }
            pthread_mutex_unlock(&pr_data_mu);
            if (id != 0) return pr_int(id * 16 + 0x10000000LL);
            return pr_int(pr_std_alloc(x));
        }
        case PR_B_STD_FREE: {
            int64_t id = (x - 0x10000000LL) / 16;
            int64_t i;
            int found = 0;
            if ((x - 0x10000000LL) % 16 == 0) {
                pthread_mutex_lock(&pr_data_mu);
                for (i = 0; i < pr_data_alloc_n; i++) {
                    if (pr_data_alloc[i] == id) {
                        pr_data_alloc[i] =
                            pr_data_alloc[--pr_data_alloc_n];
                        pr_data_pool = (int64_t *)pr_realloc(
                            pr_data_pool,
                            sizeof(int64_t) * (size_t)(pr_data_pool_n + 1));
                        pr_data_pool[pr_data_pool_n++] = id;
                        found = 1;
                        break;
                    }
                }
                pthread_mutex_unlock(&pr_data_mu);
            }
            if (found) return pr_int(0);
            return pr_int(pr_std_free(x));
        }
        case PR_B_STD_EXTEND:
            return pr_int(pr_std_extend(x, y, pr_as_int(a2)));
        case PR_B_SYSCALL: case PR_B_SYSCALL6: {
            if (x == 12) {
                /* brk: model over a static arena. A real brk
                   move would corrupt glibc malloc's top chunk
                   (the assembly oracle has no malloc arena). */
                static _Alignas(16) char pr_brk_arena[1 << 24];
                static int64_t pr_brk_cur = 65536;
                int64_t base = (int64_t)(uintptr_t)pr_brk_arena;
                if (y == 0) return pr_int(base + pr_brk_cur);
                if (y < base || y > base + (int64_t)sizeof(pr_brk_arena)) {
                    return pr_int(base + pr_brk_cur);
                }
                pr_brk_cur = y - base;
                return pr_int(y);
            }
            int64_t r = (int64_t)syscall(
                (long)x, (long)y, (long)pr_as_int(a2),
                (long)pr_as_int(pr_arg(args, nargs, 3)),
                (long)pr_as_int(pr_arg(args, nargs, 4)),
                (long)pr_as_int(pr_arg(args, nargs, 5)),
                (long)pr_as_int(pr_arg(args, nargs, 6)));
            return pr_int(r);
        }
        case PR_B_MEMCHR_STR: case PR_B_MEMCHR_STRING:
        case PR_B_MEMCHR_STRING_FROM: {
            PrStr s = pr_bytes_of(a0);
            int64_t from = code == PR_B_MEMCHR_STRING_FROM
                ? pr_as_int(a2) : 0;
            int64_t i;
            if (from < 0) from = 0;
            for (i = from; i < s.len; i++) {
                if ((unsigned char)s.data[i] == (unsigned char)y) {
                    return pr_int(i);
                }
            }
            return pr_int(-1);
        }
        case PR_B_MEMCHR_SIMD: {
            const unsigned char *p = (const unsigned char *)(uintptr_t)x;
            int64_t from = pr_as_int(pr_arg(args, nargs, 3));
            int64_t i;
            if (from < 0) from = 0;
            for (i = from; i < y; i++) {
                if (p[i] == (unsigned char)pr_as_int(a2)) return pr_int(i);
            }
            return pr_int(-1);
        }
        case PR_B_VEC_DATA_PTR: {
            PrValue d = pr_deref(a0);
            int64_t id = 0;
            if (d.tag == PR_ARRAY) {
                pthread_mutex_lock(&pr_data_mu);
                if (d.u.ar->data_id == 0) {
                    d.u.ar->data_id = pr_data_pool_n > 0
                        ? pr_data_pool[--pr_data_pool_n] : pr_data_next++;
                }
                id = d.u.ar->data_id;
                pthread_mutex_unlock(&pr_data_mu);
            }
            return pr_int(id * 16 + 0x10000000LL);
        }
        case PR_B_STRING_DATA_PTR: {
            PrStr s = pr_bytes_of(a0);
            return pr_int((int64_t)(uintptr_t)s.data);
        }
        case PR_B_ARG:
            if (x >= 0 && x < pr_argc) {
                return pr_int((int64_t)(uintptr_t)pr_argv[x]);
            }
            return pr_int(0);
        /* ---- env ---- */
        case PR_B_ENV_GET: case PR_B_HOME_DIR: {
            char *name = code == PR_B_HOME_DIR
                ? (char *)"HOME" : pr_cstr(pr_bytes_of(a0));
            PrValue place = code == PR_B_HOME_DIR ? a0 : a1;
            return pr_bool(pr_env_get_into(name, place));
        }
        case PR_B_TEMP_DIR:
            if (pr_env_get_into("TMPDIR", a0)) return pr_bool(1);
            if (a0.tag == PR_REF) a0.u.ref->v = pr_str_lit("/tmp", 4);
            return pr_bool(1);
        case PR_B_ENV_SET:
            return pr_bool(pr_env_set(pr_cstr(pr_bytes_of(a0)),
                                      pr_bytes_of(a1)));
        case PR_B_ENV_REMOVE:
            return pr_bool(pr_env_remove(pr_cstr(pr_bytes_of(a0))));
        case PR_B_ENV_HAS:
            return pr_bool(getenv(pr_cstr(pr_bytes_of(a0))) != NULL);
        case PR_B_ENV_COUNT: {
            int64_t n = 0;
            while (environ[n] != NULL) n++;
            return pr_int(n);
        }
        case PR_B_ENV_VARS: {
            int64_t n = 0, i;
            char **copy;
            while (environ[n] != NULL) n++;
            copy = (char **)pr_alloc(sizeof(char *) * (size_t)(n > 0 ? n : 1));
            for (i = 0; i < n; i++) copy[i] = environ[i];
            qsort(copy, (size_t)n, sizeof(char *), pr_cmp_strp);
            if (a0.tag == PR_REF && a0.u.ref->v.tag == PR_ARRAY) {
                for (i = 0; i < n; i++) {
                    pr_array_push_cell(
                        a0.u.ref->v.u.ar,
                        pr_cell_new(pr_str_lit(copy[i],
                                               (int64_t)strlen(copy[i]))));
                }
            }
            return pr_result_i64(1, n);
        }
        case PR_B_ENV_OVERLAY_STATE:
            return pr_int(pr_env_overlay_state(pr_cstr(pr_bytes_of(a0))));
        case PR_B_ENV_GENERATION:
            return pr_int(pr_env_generation);
        case PR_B_ENV_GET_PTR: case PR_B_ENV_HAS_PTR:
        case PR_B_ENV_OVERLAY_STATE_PTR: {
            char *name = (char *)pr_alloc((size_t)(y > 0 ? y : 0) + 1);
            memcpy(name, (void *)(uintptr_t)x, (size_t)(y > 0 ? y : 0));
            name[y > 0 ? y : 0] = '\0';
            if (code == PR_B_ENV_HAS_PTR) {
                return pr_bool(getenv(name) != NULL);
            }
            if (code == PR_B_ENV_OVERLAY_STATE_PTR) {
                return pr_int(pr_env_overlay_state(name));
            }
            return pr_bool(pr_env_get_into(name, a2));
        }
        case PR_B_IS_TERMINAL:
            return pr_bool(isatty((int)x));
        case PR_B_STDIN_IS_TERMINAL:
            return pr_bool(isatty(0));
        case PR_B_STDOUT_IS_TERMINAL:
            return pr_bool(isatty(1));
        case PR_B_STDERR_IS_TERMINAL:
            return pr_bool(isatty(2));
        case PR_B_TERMINAL_WIDTH: case PR_B_TERMINAL_HEIGHT: {
            struct winsize ws;
            if (ioctl((int)x, TIOCGWINSZ, &ws) != 0) return pr_int(0);
            return pr_int(code == PR_B_TERMINAL_WIDTH
                              ? ws.ws_col : ws.ws_row);
        }
        /* ---- unicode ---- */
        case PR_B_UNICODE_VERSION:
            return pr_str_lit("15.0.0", 6);
        case PR_B_UNICODE_UTF8_LEN:
            if (!pr_uni_valid(x)) return pr_int(0);
            return pr_int(x < 128 ? 1 : x < 2048 ? 2 : x < 65536 ? 3 : 4);
        case PR_B_UNICODE_IS_ALPHA:
            return pr_bool(pr_uni_in(pr_uni_alpha, PR_UNI_ALPHA_N, x));
        case PR_B_UNICODE_IS_DIGIT:
            return pr_bool(pr_uni_in(pr_uni_digit, PR_UNI_DIGIT_N, x));
        case PR_B_UNICODE_IS_ALNUM:
            return pr_bool(pr_uni_in(pr_uni_alpha, PR_UNI_ALPHA_N, x) ||
                           pr_uni_in(pr_uni_digit, PR_UNI_DIGIT_N, x));
        case PR_B_UNICODE_IS_SPACE:
            return pr_bool(pr_uni_in(pr_uni_space, PR_UNI_SPACE_N, x));
        case PR_B_UNICODE_IS_UPPER:
            return pr_bool(pr_uni_in(pr_uni_upper, PR_UNI_UPPER_N, x));
        case PR_B_UNICODE_IS_LOWER:
            return pr_bool(pr_uni_in(pr_uni_lower, PR_UNI_LOWER_N, x));
        case PR_B_UNICODE_IS_MARK:
            return pr_bool(pr_uni_in(pr_uni_mark, PR_UNI_MARK_N, x));
        case PR_B_UNICODE_IS_WORD:
            return pr_bool(x == 95 ||
                           pr_uni_in(pr_uni_alpha, PR_UNI_ALPHA_N, x) ||
                           pr_uni_in(pr_uni_digit, PR_UNI_DIGIT_N, x) ||
                           pr_uni_in(pr_uni_mark, PR_UNI_MARK_N, x));
        case PR_B_UNICODE_TO_LOWER:
            return pr_int(pr_uni_case(pr_uni_case_lower,
                                      PR_UNI_CASE_LOWER_N, x));
        case PR_B_UNICODE_TO_UPPER:
            return pr_int(pr_uni_case(pr_uni_case_upper,
                                      PR_UNI_CASE_UPPER_N, x));
        case PR_B_STRING_LOWERCASE: case PR_B_STRING_UPPERCASE:
        case PR_B_STR_LOWERCASE: case PR_B_STR_UPPERCASE: {
            PrStr src = pr_bytes_of(a0);
            PrBuf buf;
            int64_t i = 0;
            int upper = code == PR_B_STRING_UPPERCASE ||
                        code == PR_B_STR_UPPERCASE;
            buf.data = NULL; buf.len = 0; buf.cap = 0;
            while (i < src.len) {
                int64_t advance;
                int64_t cp = pr_utf8_decode(src.data, src.len, i, &advance);
                int64_t mapped = upper
                    ? pr_uni_case(pr_uni_case_upper, PR_UNI_CASE_UPPER_N, cp)
                    : pr_uni_case(pr_uni_case_lower, PR_UNI_CASE_LOWER_N, cp);
                pr_buf_utf8(&buf, mapped);
                i += advance;
            }
            if (a1.tag == PR_REF) {
                PrValue r;
                r.tag = PR_STR;
                r.u.s.data = buf.data != NULL ? buf.data : (char *)"";
                r.u.s.len = buf.len;
                a1.u.ref->v = r;
            }
            return pr_bool(1);
        }
        /* ---- string family ---- */
        case PR_B_STRING_INIT: case PR_B_STRING_CLEAR: case PR_B_STRING_FREE:
            if (a0.tag == PR_REF) a0.u.ref->v = pr_str_lit("", 0);
            return pr_int(0);
        case PR_B_STRING_AS_STR: case PR_B_STRING_SLICE: {
            PrStr s = pr_bytes_of(a0);
            return pr_str_lit(s.data, s.len);
        }
        /* TK10 lean byte view (copies in the C model). */
        case PR_B_STR_FROM_BYTES:
            return pr_str_lit((const char *)(uintptr_t)x, y);
        /* TK5/TK13 clocks. */
        case PR_B_NOW_MS:
            if (pr_clock_paused) return pr_int(pr_clock_virtual);
            return pr_int(pr_real_now_ms());
        case PR_B_WALL_NOW_MS: {
            struct timespec ts;
            if (clock_gettime(CLOCK_REALTIME, &ts) != 0)
                return pr_int(-1);
            return pr_int((int64_t)ts.tv_sec * 1000 +
                          ts.tv_nsec / 1000000);
        }
        case PR_B_TIME_PAUSE: {
            int64_t real;
            if (pr_clock_paused) return pr_int(0);
            real = pr_real_now_ms();
            if (real < 0) return pr_int(0);
            pr_clock_virtual = real;
            pr_clock_paused = 1;
            return pr_int(1);
        }
        case PR_B_TIME_RESUME:
            if (!pr_clock_paused) return pr_int(0);
            pr_clock_paused = 0;
            return pr_int(1);
        case PR_B_TIME_ADVANCE:
            if (x < 0 || !pr_clock_paused) return pr_int(-1);
            pr_clock_virtual += x;
            return pr_int(pr_clock_virtual);
        case PR_B_TIME_IS_PAUSED:
            return pr_int(pr_clock_paused ? 1 : 0);
        case PR_B_STRING_PUSH_BYTE:
            if (a0.tag == PR_REF && a0.u.ref->v.tag == PR_STR) {
                char b = (char)y;
                pr_str_append(&a0.u.ref->v.u.s, &b, 1);
                return pr_bool(1);
            }
            return pr_bool(0);
        case PR_B_STRING_PUSH_CHAR:
            if (a0.tag == PR_REF && a0.u.ref->v.tag == PR_STR) {
                PrBuf buf;
                buf.data = NULL; buf.len = 0; buf.cap = 0;
                pr_buf_utf8(&buf, y);
                pr_str_append(&a0.u.ref->v.u.s, buf.data, buf.len);
                return pr_bool(1);
            }
            return pr_bool(0);
        case PR_B_STRING_BYTE: case PR_B_STRING_BYTE_AT: {
            PrStr s = pr_bytes_of(a0);
            if (y < 0 || y >= s.len) {
                if (code == PR_B_STRING_BYTE) return pr_none();
                pr_trapf("string_byte_at index %lld out of bounds trap",
                         (long long)y);
            }
            if (code == PR_B_STRING_BYTE) {
                return pr_some(pr_int((unsigned char)s.data[y]));
            }
            return pr_int((unsigned char)s.data[y]);
        }
        case PR_B_STRING_EQ_STR: {
            PrStr a = pr_bytes_of(a0);
            PrStr b = pr_bytes_of(a1);
            return pr_bool(a.len == b.len &&
                           (a.len == 0 ||
                            memcmp(a.data, b.data, (size_t)a.len) == 0));
        }
        case PR_B_STRING_POP_BYTE:
            if (a0.tag == PR_REF && a0.u.ref->v.tag == PR_STR &&
                a0.u.ref->v.u.s.len > 0) {
                PrStr *s = &a0.u.ref->v.u.s;
                s->len--;
                return pr_some(pr_int((unsigned char)s->data[s->len]));
            }
            return pr_none();
        case PR_B_STRING_TRUNCATE:
            if (a0.tag == PR_REF && a0.u.ref->v.tag == PR_STR) {
                if (y >= 0 && y < a0.u.ref->v.u.s.len) {
                    a0.u.ref->v.u.s.len = y;
                    a0.u.ref->v.u.s.data[y] = '\0';
                }
                /* Assembly oracle: returns the new length. */
                return pr_int(a0.u.ref->v.u.s.len);
            }
            return pr_int(0);
        case PR_B_STRING_CHAR_COUNT: case PR_B_STR_CHAR_COUNT: {
            PrStr s = pr_bytes_of(a0);
            int64_t i = 0, n = 0;
            while (i < s.len) {
                int64_t advance;
                (void)pr_utf8_decode(s.data, s.len, i, &advance);
                i += advance;
                n++;
            }
            return pr_int(n);
        }
        case PR_B_STRING_CHAR_AT: case PR_B_STR_CHAR_AT: {
            PrStr s = pr_bytes_of(a0);
            int64_t i = 0, n = 0;
            while (i < s.len) {
                int64_t advance;
                int64_t cp = pr_utf8_decode(s.data, s.len, i, &advance);
                if (n == y) return pr_some(pr_char(cp));
                i += advance;
                n++;
            }
            return pr_none();
        }
        case PR_B_STRING_UTF8_VALID: case PR_B_STR_UTF8_VALID: {
            PrStr s = pr_bytes_of(a0);
            int64_t i = 0;
            while (i < s.len) {
                int64_t advance;
                int64_t cp = pr_utf8_decode(s.data, s.len, i, &advance);
                if (cp == 0xFFFD && (unsigned char)s.data[i] >= 128 &&
                    !(advance == 3 && (unsigned char)s.data[i] == 0xEF)) {
                    return pr_bool(0);
                }
                i += advance;
            }
            return pr_bool(1);
        }
        /* ---- vec/map ref forms ---- */
        case PR_B_VEC_SLICE: case PR_B_VEC_SLICE_MUT: {
            PrValue d = pr_deref(a0);
            PrArray *ar;
            int64_t i;
            if (d.tag != PR_ARRAY) pr_trap("vec_slice on non-vec");
            ar = pr_array_new(d.u.ar->len);
            for (i = 0; i < d.u.ar->len; i++) {
                pr_array_push_cell(ar, d.u.ar->elems[i]);
            }
            return pr_array_value(ar);
        }
        case PR_B_VEC_PUSH_REF:
            if (a0.tag == PR_REF && a0.u.ref->v.tag == PR_ARRAY &&
                a1.tag == PR_REF) {
                pr_array_push_cell(a0.u.ref->v.u.ar,
                                   pr_cell_new(a1.u.ref->v));
                a1.u.ref->v = pr_int(0);
            }
            return pr_int(0);
        case PR_B_VEC_GET_REF: case PR_B_VEC_SET_REF:
            if (a0.tag == PR_REF && a0.u.ref->v.tag == PR_ARRAY &&
                y >= 0 && y < a0.u.ref->v.u.ar->len && a2.tag == PR_REF) {
                PrCell *slot = a0.u.ref->v.u.ar->elems[y];
                if (code == PR_B_VEC_GET_REF) {
                    PrValue taken = slot->v;
                    slot->v = pr_int(0);
                    (void)pr_drop_value(a2);
                    a2.u.ref->v = taken;
                } else {
                    PrValue taken = a2.u.ref->v;
                    a2.u.ref->v = pr_int(0);
                    (void)pr_drop_value(pr_ref(slot));
                    slot->v = taken;
                }
                return pr_bool(1);
            }
            return pr_bool(0);
        case PR_B_VEC_POP_REF:
            if (a0.tag == PR_REF && a0.u.ref->v.tag == PR_ARRAY &&
                a0.u.ref->v.u.ar->len > 0 && a1.tag == PR_REF) {
                PrArray *ar = a0.u.ref->v.u.ar;
                PrValue taken;
                ar->len--;
                taken = ar->elems[ar->len]->v;
                (void)pr_drop_value(a1);
                a1.u.ref->v = taken;
                return pr_bool(1);
            }
            return pr_bool(0);
        case PR_B_MAP_PUT_REF:
            if (a2.tag == PR_REF) {
                int done = pr_std_map_put(a0, pr_deref(a1), a2.u.ref->v);
                a2.u.ref->v = pr_int(0);
                return pr_bool(done);
            }
            return pr_bool(0);
        case PR_B_MAP_GET_REF: {
            PrValue d = pr_deref(a0);
            int64_t at = d.tag == PR_MAP
                ? pr_map_find(d.u.mp, pr_deref(a1)) : -1;
            if (at >= 0 && a2.tag == PR_REF) {
                PrValue taken = d.u.mp->vals[at]->v;
                d.u.mp->vals[at]->v = pr_unit();
                (void)pr_drop_value(a2);
                a2.u.ref->v = taken;
                return pr_bool(pr_std_map_remove(a0, pr_deref(a1)));
            }
            return pr_bool(0);
        }
        /* ---- cell / pin / phantom ---- */
        case PR_B_CELL_NEW: {
            PrValue r;
            r.tag = PR_CELL;
            r.u.ref = pr_cell_new(a0);
            return r;
        }
        case PR_B_CELL_GET: {
            PrValue d = pr_deref(a0);
            return d.tag == PR_CELL ? d.u.ref->v : d;
        }
        case PR_B_CELL_SET: {
            PrValue d = pr_deref(a0);
            if (d.tag == PR_CELL) d.u.ref->v = a1;
            return pr_int(0);
        }
        case PR_B_PIN_MUT:
            return a0;
        case PR_B_PIN_GET_MUT: case PR_B_PIN_AS_REF:
            return pr_deref(a0);
        case PR_B_PIN_BOX_NEW:
            return pr_box_value(1, x);
        case PR_B_PIN_BOX_GET: {
            PrValue d = pr_deref(a0);
            if (d.tag == PR_BOX && d.u.bx->has) {
                return pr_some(pr_int(d.u.bx->v));
            }
            return pr_none();
        }
        case PR_B_PHANTOM_DATA: case PR_B_PHANTOM_FN:
        case PR_B_PHANTOM_PINNED:
            return pr_unit();
        /* ---- file ---- */
        case PR_B_FILE_WRITE: {
            char *path = pr_cstr(pr_bytes_of(a0));
            PrStr content = pr_bytes_of(a1);
            FILE *f = fopen(path, "wb");
            if (f == NULL) return pr_result_i64(0, -errno);
            if (content.len > 0) {
                (void)fwrite(content.data, 1, (size_t)content.len, f);
            }
            fclose(f);
            return pr_result_i64(1, content.len);
        }
        case PR_B_FILE_WRITE_BYTES: {
            char *path = pr_cstr(pr_bytes_of(a0));
            int64_t ptr = pr_as_int(a1);
            int64_t len = pr_as_int(a2);
            FILE *f;
            if (len < 0 || (len > 0 && ptr == 0)) return pr_result_i64(0, -1);
            f = fopen(path, "wb");
            if (f == NULL) return pr_result_i64(0, -errno);
            if (len > 0) (void)fwrite((const void *)(intptr_t)ptr, 1, (size_t)len, f);
            fclose(f);
            return pr_result_i64(1, len);
        }
        case PR_B_FILE_READ: {
            char *path = pr_cstr(pr_bytes_of(a0));
            FILE *f = fopen(path, "rb");
            PrBuf buf;
            char tmp[4096];
            size_t r;
            if (f == NULL) return pr_result_i64(0, -errno);
            buf.data = NULL; buf.len = 0; buf.cap = 0;
            while ((r = fread(tmp, 1, sizeof(tmp), f)) > 0) {
                pr_buf_append(&buf, tmp, (int64_t)r);
            }
            fclose(f);
            if (a1.tag == PR_REF && a1.u.ref->v.tag == PR_STR) {
                pr_str_append(&a1.u.ref->v.u.s, buf.data, buf.len);
            } else if (a1.tag == PR_REF) {
                PrValue v;
                v.tag = PR_STR;
                v.u.s.data = buf.data != NULL ? buf.data : (char *)"";
                v.u.s.len = buf.len;
                a1.u.ref->v = v;
            }
            return pr_result_i64(1, buf.len);
        }
        case PR_B_FILE_EXISTS:
            return pr_bool(access(pr_cstr(pr_bytes_of(a0)), F_OK) == 0);
        case PR_B_FILE_REMOVE:
            return pr_bool(remove(pr_cstr(pr_bytes_of(a0))) == 0);
        /* ---- threads / mutex / atomic / channel ---- */
        case PR_B_THREAD_SPAWN:
            return pr_int(pr_thread_spawn(a0, a1, 0));
        case PR_B_THREAD_SPAWN_SIZED:
            return pr_int(pr_thread_spawn(a0, a1, pr_as_int(a2)));
        case PR_B_THREAD_WRAP:
            return pr_struct1("Thread", "ctl", x);
        case PR_B_THREAD_EMPTY:
            return pr_struct1("Thread", "ctl", 0);
        case PR_B_THREAD_JOIN: {
            int64_t ctl = pr_field_int(a0, "ctl");
            pr_set_field(a0, "ctl", pr_int(0));
            if (ctl >= 1 && ctl <= pr_nthreads &&
                pr_threads[ctl - 1].started &&
                !pr_threads[ctl - 1].joined) {
                pr_threads[ctl - 1].joined = 1;
                pthread_join(pr_threads[ctl - 1].th, NULL);
                return pr_some(pr_int(pr_threads[ctl - 1].result));
            }
            return pr_none();
        }
        case PR_B_THREAD_DETACH: {
            int64_t ctl = pr_field_int(a0, "ctl");
            pr_set_field(a0, "ctl", pr_int(0));
            if (ctl >= 1 && ctl <= pr_nthreads &&
                pr_threads[ctl - 1].started &&
                !pr_threads[ctl - 1].joined) {
                pr_threads[ctl - 1].joined = 1;
                pthread_detach(pr_threads[ctl - 1].th);
                return pr_bool(1);
            }
            return pr_bool(0);
        }
        case PR_B_THREAD_YIELD:
            sched_yield();
            return pr_int(0);
        case PR_B_THREAD_SLEEP_MS:
            if (x > 0) {
                struct timespec ts;
                ts.tv_sec = x / 1000;
                ts.tv_nsec = (x % 1000) * 1000000L;
                nanosleep(&ts, NULL);
            }
            return pr_int(0);
        case PR_B_THREAD_LOCAL_GET:
            return pr_int(x >= 0 && x < 1024 ? pr_tls_slots[x] : 0);
        case PR_B_THREAD_LOCAL_SET: {
            int64_t old = 0;
            if (x >= 0 && x < 1024) {
                old = pr_tls_slots[x];
                pr_tls_slots[x] = y;
            }
            return pr_int(old);
        }
        case PR_B_MUTEX_NEW:
            return pr_struct1("Mutex", "ptr", 0);
        case PR_B_MUTEX_INIT: {
            int64_t ptr = pr_std_alloc(16);
            pr_set_field(a0, "ptr", pr_int(ptr));
            return pr_bool(ptr != 0);
        }
        case PR_B_MUTEX_LOCK:
            return pr_bool(pr_mutex_lock(pr_field_int(a0, "ptr"), 0));
        case PR_B_MUTEX_TRY_LOCK:
            return pr_bool(pr_mutex_lock(pr_field_int(a0, "ptr"), 1));
        case PR_B_MUTEX_UNLOCK: {
            int64_t ptr = pr_field_int(a0, "ptr");
            int64_t *words = (int64_t *)(uintptr_t)ptr;
            if (ptr != 0 &&
                __atomic_load_n(&words[0], __ATOMIC_SEQ_CST) == 1 &&
                __atomic_load_n(&words[1], __ATOMIC_SEQ_CST) ==
                    pr_owner_id()) {
                __atomic_store_n(&words[1], 0, __ATOMIC_SEQ_CST);
                __atomic_store_n(&words[0], 0, __ATOMIC_SEQ_CST);
                return pr_bool(1);
            }
            return pr_bool(0);
        }
        case PR_B_MUTEX_FREE: {
            int64_t ptr = pr_field_int(a0, "ptr");
            pr_set_field(a0, "ptr", pr_int(0));
            return pr_int(pr_std_free(ptr));
        }
        case PR_B_ATOMIC_NEW:
            return pr_struct1("Atomic", "ptr", 0);
        case PR_B_ATOMIC_INIT: {
            int64_t ptr = pr_std_alloc(8);
            if (ptr != 0) *(int64_t *)(uintptr_t)ptr = y;
            pr_set_field(a0, "ptr", pr_int(ptr));
            return pr_bool(ptr != 0);
        }
        case PR_B_ATOMIC_GET: {
            int64_t ptr = pr_field_int(a0, "ptr");
            if (ptr == 0) return pr_int(0);
            return pr_int(__atomic_load_n((int64_t *)(uintptr_t)ptr,
                                          __ATOMIC_SEQ_CST));
        }
        case PR_B_ATOMIC_SET: case PR_B_ATOMIC_SWAP_VALUE: {
            int64_t ptr = pr_field_int(a0, "ptr");
            if (ptr == 0) return pr_int(0);
            return pr_int(__atomic_exchange_n((int64_t *)(uintptr_t)ptr, y,
                                              __ATOMIC_SEQ_CST));
        }
        case PR_B_ATOMIC_FETCH_ADD: case PR_B_ATOMIC_FETCH_SUB: {
            int64_t ptr = pr_field_int(a0, "ptr");
            if (ptr == 0) return pr_int(0);
            return pr_int(__atomic_fetch_add(
                (int64_t *)(uintptr_t)ptr,
                code == PR_B_ATOMIC_FETCH_ADD ? y : -y,
                __ATOMIC_SEQ_CST));
        }
        case PR_B_ATOMIC_COMPARE_EXCHANGE: {
            int64_t ptr = pr_field_int(a0, "ptr");
            int64_t expected = y;
            if (ptr == 0) return pr_int(0);
            (void)__atomic_compare_exchange_n(
                (int64_t *)(uintptr_t)ptr, &expected, pr_as_int(a2), 0,
                __ATOMIC_SEQ_CST, __ATOMIC_SEQ_CST);
            return pr_int(expected);
        }
        case PR_B_ATOMIC_FREE: {
            int64_t ptr = pr_field_int(a0, "ptr");
            pr_set_field(a0, "ptr", pr_int(0));
            return pr_int(pr_std_free(ptr));
        }
        case PR_B_CHANNEL_NEW:
            return pr_struct1("Channel", "ptr", 0);
        case PR_B_CHANNEL_INIT: {
            PrChannel *ch;
            if (y <= 0) return pr_bool(0);
            ch = (PrChannel *)pr_alloc(sizeof(PrChannel));
            ch->queue = (int64_t *)pr_alloc(sizeof(int64_t) * (size_t)y);
            ch->cap = y;
            ch->head = 0;
            ch->count = 0;
            ch->closed = 0;
            pthread_mutex_init(&ch->mu, NULL);
            pthread_cond_init(&ch->not_full, NULL);
            pthread_cond_init(&ch->not_empty, NULL);
            pr_set_field(a0, "ptr",
                         pr_int((int64_t)(uintptr_t)ch));
            return pr_bool(1);
        }
        case PR_B_CHANNEL_SEND: {
            int64_t ptr = pr_field_int(a0, "ptr");
            if (ptr == 0) return pr_bool(0);
            return pr_bool(pr_channel_send(
                (PrChannel *)(uintptr_t)ptr, y));
        }
        case PR_B_CHANNEL_RECV: {
            int64_t ptr = pr_field_int(a0, "ptr");
            int64_t value;
            if (ptr == 0) return pr_none();
            if (pr_channel_recv((PrChannel *)(uintptr_t)ptr, &value)) {
                return pr_some(pr_int(value));
            }
            return pr_none();
        }
        case PR_B_CHANNEL_CLOSE: {
            int64_t ptr = pr_field_int(a0, "ptr");
            PrChannel *ch = (PrChannel *)(uintptr_t)ptr;
            if (ptr == 0) return pr_bool(0);
            pthread_mutex_lock(&ch->mu);
            ch->closed = 1;
            pthread_cond_broadcast(&ch->not_full);
            pthread_cond_broadcast(&ch->not_empty);
            pthread_mutex_unlock(&ch->mu);
            return pr_bool(1);
        }
        case PR_B_CHANNEL_FREE:
            pr_set_field(a0, "ptr", pr_int(0));
            return pr_int(0);
        /* ---- iterators ---- */
        case PR_B_RANGE_ITER:
            return pr_struct2("RangeIter", "cur", x, "end", y);
        case PR_B_VEC_ITER: {
            const char *fields[2] = { "items", "idx" };
            PrValue d = pr_deref(a0);
            PrArray *ar = pr_array_new(0);
            PrValue values[2];
            int64_t i;
            if (d.tag == PR_ARRAY) {
                for (i = 0; i < d.u.ar->len; i++) {
                    pr_array_push_cell(
                        ar, pr_cell_new(d.u.ar->elems[i]->v));
                }
            }
            values[0] = pr_array_value(ar);
            values[1] = pr_int(0);
            return pr_make_struct("VecIter", 2, fields, values);
        }
        case PR_B_ITER_MAP: case PR_B_ITER_FILTER: {
            PrArray *items = pr_iter_snapshot(a0);
            PrArray *ar = pr_array_new(0);
            int64_t i;
            for (i = 0; i < items->len; i++) {
                PrValue item = items->elems[i]->v;
                PrValue call_args[1] = { item };
                PrValue r = pr_call_value(pr_deref(a1), call_args, 1);
                if (code == PR_B_ITER_MAP) {
                    pr_array_push_cell(ar, pr_cell_new(r));
                } else if (pr_truthy(r)) {
                    pr_array_push_cell(ar, pr_cell_new(item));
                }
            }
            return pr_array_value(ar);
        }
        case PR_B_ITER_FOLD: {
            PrArray *items = pr_iter_snapshot(a0);
            PrValue acc = a1;
            int64_t i;
            for (i = 0; i < items->len; i++) {
                PrValue call_args[2] = { acc, items->elems[i]->v };
                acc = pr_call_value(pr_deref(a2), call_args, 2);
            }
            return acc;
        }
        case PR_B_ITER_COUNT:
            return pr_int(pr_iter_snapshot(a0)->len);
        case PR_B_ITER_COLLECT:
            return pr_array_value(pr_iter_snapshot(a0));
        /* ---- process ---- */
        case PR_B_PROCESS_EXIT:
            fflush(stdout);
            _exit((int)x);
            return pr_int(0);
        case PR_B_PROCESS_RUN: case PR_B_PROCESS_RUN_INPUT:
        case PR_B_PROCESS_STATUS: {
            PrStr prog = pr_bytes_of(a0);
            PrStr input = pr_bytes_of(a2);
            int has_input = code == PR_B_PROCESS_RUN_INPUT;
            int capture = code != PR_B_PROCESS_STATUS;
            int64_t pid = 0;
            int out_fd = -1;
            PrStr captured;
            int64_t err;
            int status;
            captured.data = NULL;
            captured.len = 0;
            err = pr_spawn_common(
                prog, a1, capture,
                has_input ? input.data : NULL,
                has_input ? input.len : 0, has_input,
                &pid, &out_fd, capture ? &captured : NULL);
            if (err != 0) return pr_result_i64(0, err);
            if (capture) {
                PrValue place = has_input
                    ? pr_arg(args, nargs, 3) : a2;
                if (place.tag == PR_REF) {
                    PrValue v;
                    v.tag = PR_STR;
                    v.u.s = captured;
                    if (v.u.s.data == NULL) {
                        v.u.s.data = (char *)"";
                        v.u.s.len = 0;
                    }
                    place.u.ref->v = v;
                }
            }
            waitpid((pid_t)pid, &status, 0);
            return pr_result_i64(1, pr_wait_code(status));
        }
        case PR_B_PROCESS_SPAWN: case PR_B_PROCESS_SPAWN_CAPTURE: {
            int capture = code == PR_B_PROCESS_SPAWN_CAPTURE;
            int64_t pid = 0;
            int out_fd = -1;
            int64_t err = pr_spawn_common(pr_bytes_of(a0), a1, capture,
                                          NULL, 0, 0, &pid, &out_fd,
                                          NULL);
            if (err != 0) return pr_result_i64(0, err);
            pr_set_field(a2, "pid", pr_int(pid));
            pr_set_field(a2, "out_fd", pr_int(out_fd));
            pr_set_field(a2, "in_fd", pr_int(-1));
            return pr_result_i64(1, pid);
        }
        case PR_B_CHILD_NEW: {
            const char *fields[3] = { "pid", "out_fd", "in_fd" };
            PrValue values[3] = { pr_int(0), pr_int(-1), pr_int(-1) };
            return pr_make_struct("Child", 3, fields, values);
        }
        case PR_B_CHILD_PID:
            return pr_int(pr_field_int(a0, "pid"));
        case PR_B_CHILD_READ: {
            int fd = (int)pr_field_int(a0, "out_fd");
            int64_t cap = pr_as_int(a2);
            char *buf;
            ssize_t r;
            if (fd < 0) return pr_result_i64(0, -10);
            if (cap <= 0) return pr_result_i64(1, 0);
            buf = (char *)pr_alloc((size_t)cap);
            r = read(fd, buf, (size_t)cap);
            if (r < 0) return pr_result_i64(0, -errno);
            if (a1.tag == PR_REF && a1.u.ref->v.tag == PR_STR) {
                pr_str_append(&a1.u.ref->v.u.s, buf, (int64_t)r);
            }
            return pr_result_i64(1, (int64_t)r);
        }
        case PR_B_CHILD_WAIT: {
            int64_t pid = pr_field_int(a0, "pid");
            int status;
            if (pid <= 0) return pr_result_i64(0, -10);
            if (waitpid((pid_t)pid, &status, 0) < 0) {
                return pr_result_i64(0, -errno);
            }
            pr_set_field(a0, "pid", pr_int(0));
            return pr_result_i64(1, pr_wait_code(status));
        }
        case PR_B_CHILD_KILL: {
            int64_t pid = pr_field_int(a0, "pid");
            if (pid <= 0) return pr_bool(0);
            return pr_bool(kill((pid_t)pid, (int)y) == 0);
        }
        /* ---- fs ---- */
        case PR_B_FILE_INFO_NEW:
            return pr_file_info_new();
        case PR_B_FILE_INFO: case PR_B_FILE_INFO_STRING: {
            struct stat st;
            if (stat(pr_cstr(pr_bytes_of(a0)), &st) != 0) {
                return pr_result_i64(0, -errno);
            }
            pr_fill_file_info(a1, &st);
            return pr_result_i64(1, 0);
        }
        case PR_B_FILE_INFO_IS_FILE:
            return pr_bool((pr_field_int(a0, "mode") & 0170000) == 0100000);
        case PR_B_FILE_INFO_IS_DIR:
            return pr_bool((pr_field_int(a0, "mode") & 0170000) == 0040000);
        case PR_B_FILE_INFO_IS_LINK:
            return pr_bool((pr_field_int(a0, "mode") & 0170000) == 0120000);
        case PR_B_FILE_INFO_SIZE:
            return pr_int(pr_field_int(a0, "size"));
        case PR_B_FILE_INFO_INO:
            return pr_int(pr_field_int(a0, "ino"));
        case PR_B_FILE_INFO_DEV:
            return pr_int(pr_field_int(a0, "dev"));
        case PR_B_FILE_INFO_MTIME: case PR_B_STAT_MTIME:
            return pr_int(pr_field_int(a0, "mtime"));
        case PR_B_FILE_INFO_ATIME: case PR_B_STAT_ATIME:
            return pr_int(pr_field_int(a0, "atime"));
        case PR_B_FILE_INFO_CTIME: case PR_B_STAT_CTIME:
            return pr_int(pr_field_int(a0, "ctime"));
        case PR_B_PATH_IS_DIR: case PR_B_PATH_IS_FILE:
        case PR_B_PATH_IS_LINK: {
            struct stat st;
            char *path = pr_cstr(pr_bytes_of(a0));
            int rc = code == PR_B_PATH_IS_LINK
                ? lstat(path, &st) : stat(path, &st);
            if (rc != 0) return pr_bool(0);
            if (code == PR_B_PATH_IS_DIR) return pr_bool(S_ISDIR(st.st_mode));
            if (code == PR_B_PATH_IS_FILE) return pr_bool(S_ISREG(st.st_mode));
            return pr_bool(S_ISLNK(st.st_mode));
        }
        case PR_B_DIR_LIST: case PR_B_DIR_LIST_STRING: {
            DIR *dir = opendir(pr_cstr(pr_bytes_of(a0)));
            char **names = NULL;
            int64_t n = 0, cap = 0, i;
            struct dirent *entry;
            if (dir == NULL) return pr_result_i64(0, -errno);
            while ((entry = readdir(dir)) != NULL) {
                if (strcmp(entry->d_name, ".") == 0 ||
                    strcmp(entry->d_name, "..") == 0) continue;
                if (n == cap) {
                    cap = cap == 0 ? 16 : cap * 2;
                    names = (char **)pr_realloc(
                        names, sizeof(char *) * (size_t)cap);
                }
                names[n++] = strdup(entry->d_name);
            }
            closedir(dir);
            qsort(names, (size_t)n, sizeof(char *), pr_cmp_strp);
            if (a1.tag == PR_REF && a1.u.ref->v.tag == PR_ARRAY) {
                for (i = 0; i < n; i++) {
                    pr_array_push_cell(
                        a1.u.ref->v.u.ar,
                        pr_cell_new(pr_str_lit(
                            names[i], (int64_t)strlen(names[i]))));
                }
            }
            return pr_result_i64(1, n);
        }
        case PR_B_DIR_READER_NEW:
            return pr_struct1("DirReader", "state", 0);
        case PR_B_DIR_OPEN: {
            DIR *dir = opendir(pr_cstr(pr_bytes_of(a0)));
            PrDirState *state;
            int64_t handle;
            struct dirent *entry;
            int64_t cap = 0;
            if (dir == NULL) return pr_result_i64(0, -errno);
            handle = pr_handle_new(&pr_ndirs);
            pthread_mutex_lock(&pr_fs_mu);
            pr_dirs = (PrDirState *)pr_realloc(
                pr_dirs, sizeof(PrDirState) * (size_t)(handle + 1));
            pthread_mutex_unlock(&pr_fs_mu);
            state = &pr_dirs[handle];
            memset(state, 0, sizeof(PrDirState));
            state->used = 1;
            while ((entry = readdir(dir)) != NULL) {
                if (strcmp(entry->d_name, ".") == 0 ||
                    strcmp(entry->d_name, "..") == 0) continue;
                if (state->n == cap) {
                    cap = cap == 0 ? 16 : cap * 2;
                    state->names = (char **)pr_realloc(
                        state->names, sizeof(char *) * (size_t)cap);
                    state->inos = (int64_t *)pr_realloc(
                        state->inos, sizeof(int64_t) * (size_t)cap);
                }
                state->names[state->n] = strdup(entry->d_name);
                state->inos[state->n] = (int64_t)entry->d_ino;
                state->n++;
            }
            closedir(dir);
            pr_set_field(a1, "state", pr_int(handle));
            return pr_result_i64(1, 0);
        }
        case PR_B_DIR_NEXT: {
            int64_t handle = pr_field_int(a0, "state");
            PrDirState *state;
            if (handle < 1 || handle > pr_ndirs) {
                return pr_result_i64(0, -9);
            }
            state = &pr_dirs[handle];
            if (!state->used || state->pos >= state->n) {
                return pr_make_enum("Result", "Ok", pr_bool(0), 1);
            }
            if (a1.tag == PR_REF) {
                a1.u.ref->v = pr_str_lit(
                    state->names[state->pos],
                    (int64_t)strlen(state->names[state->pos]));
            }
            state->last_ino = state->inos[state->pos];
            state->pos++;
            return pr_make_enum("Result", "Ok", pr_bool(1), 1);
        }
        case PR_B_DIR_ENTRY_INO: {
            int64_t handle = pr_field_int(a0, "state");
            if (handle < 1 || handle > pr_ndirs) return pr_int(0);
            return pr_int(pr_dirs[handle].last_ino);
        }
        case PR_B_DIR_CLOSE: {
            int64_t handle = pr_field_int(a0, "state");
            if (handle >= 1 && handle <= pr_ndirs) {
                pr_dirs[handle].used = 0;
            }
            pr_set_field(a0, "state", pr_int(0));
            return pr_int(0);
        }
        case PR_B_MKDIR:
            if (mkdir(pr_cstr(pr_bytes_of(a0)), 0777) != 0) {
                return pr_result_i64(0, -errno);
            }
            return pr_result_i64(1, 0);
        case PR_B_RMDIR:
            if (rmdir(pr_cstr(pr_bytes_of(a0))) != 0) {
                return pr_result_i64(0, -errno);
            }
            return pr_result_i64(1, 0);
        case PR_B_CWD: {
            char buf[4096];
            if (getcwd(buf, sizeof(buf)) == NULL) return pr_bool(0);
            if (a0.tag == PR_REF) {
                a0.u.ref->v = pr_str_lit(buf, (int64_t)strlen(buf));
            }
            return pr_bool(1);
        }
        case PR_B_FILE_READER_NEW:
            return pr_struct1("FileReader", "state", 0);
        case PR_B_FILE_READER_OPEN: {
            FILE *f = fopen(pr_cstr(pr_bytes_of(a0)), "rb");
            int64_t handle;
            if (f == NULL) return pr_result_i64(0, -errno);
            handle = pr_handle_new(&pr_nreaders);
            pthread_mutex_lock(&pr_fs_mu);
            pr_readers = (FILE **)pr_realloc(
                pr_readers, sizeof(FILE *) * (size_t)(handle + 1));
            pthread_mutex_unlock(&pr_fs_mu);
            pr_readers[handle] = f;
            pr_set_field(a1, "state", pr_int(handle));
            return pr_result_i64(1, 0);
        }
        case PR_B_FILE_READER_READ: {
            int64_t handle = pr_field_int(a0, "state");
            int64_t cap = pr_as_int(a2);
            char *buf;
            size_t r;
            if (handle < 1 || handle > pr_nreaders ||
                pr_readers[handle] == NULL) {
                return pr_result_i64(0, -9);
            }
            if (cap <= 0) return pr_result_i64(1, 0);
            buf = (char *)pr_alloc((size_t)cap);
            r = fread(buf, 1, (size_t)cap, pr_readers[handle]);
            if (a1.tag == PR_REF) {
                a1.u.ref->v = pr_str_lit(buf, (int64_t)r);
            }
            return pr_result_i64(1, (int64_t)r);
        }
        case PR_B_FILE_MAP_NEW:
            return pr_struct2("FileMap", "ptr", 0, "size", 0);
        case PR_B_FILE_MAP_OPEN: {
            FILE *f = fopen(pr_cstr(pr_bytes_of(a0)), "rb");
            PrBuf buf;
            char tmp[4096];
            size_t r;
            int64_t handle;
            if (f == NULL) return pr_result_i64(0, -errno);
            buf.data = NULL; buf.len = 0; buf.cap = 0;
            while ((r = fread(tmp, 1, sizeof(tmp), f)) > 0) {
                pr_buf_append(&buf, tmp, (int64_t)r);
            }
            fclose(f);
            handle = pr_handle_new(&pr_nmaps);
            pthread_mutex_lock(&pr_fs_mu);
            pr_maps = (PrMapState *)pr_realloc(
                pr_maps, sizeof(PrMapState) * (size_t)(handle + 1));
            pthread_mutex_unlock(&pr_fs_mu);
            pr_maps[handle].data = buf.data;
            pr_maps[handle].len = buf.len;
            pr_maps[handle].used = 1;
            pr_set_field(a1, "ptr", pr_int(handle));
            pr_set_field(a1, "size", pr_int(buf.len));
            return pr_result_i64(1, buf.len);
        }
        case PR_B_FILE_MAP_BYTE: {
            int64_t handle = pr_field_int(a0, "ptr");
            if (handle < 1 || handle > pr_nmaps || !pr_maps[handle].used ||
                y < 0 || y >= pr_maps[handle].len) {
                return pr_none();
            }
            return pr_some(pr_int(
                (unsigned char)pr_maps[handle].data[y]));
        }
        case PR_B_FILE_MAP_COPY: {
            int64_t handle = pr_field_int(a0, "ptr");
            int64_t start = y;
            int64_t len = pr_as_int(a2);
            PrValue place = pr_arg(args, nargs, 3);
            if (handle < 1 || handle > pr_nmaps || !pr_maps[handle].used ||
                start < 0 || len < 0 ||
                start + len > pr_maps[handle].len) {
                return pr_bool(0);
            }
            if (place.tag == PR_REF) {
                place.u.ref->v = pr_str_lit(
                    pr_maps[handle].data + start, len);
            }
            return pr_bool(1);
        }
        case PR_B_ARGS_COUNT:
            return pr_int(pr_argc);
        case PR_B_ARG_LEN:
            if (x < 0 || x >= pr_argc) return pr_int(-1);
            return pr_int((int64_t)strlen(pr_argv[x]));
        case PR_B_ARG_COPY:
            if (x < 0 || x >= pr_argc) return pr_bool(0);
            if (a1.tag == PR_REF) {
                a1.u.ref->v = pr_str_lit(
                    pr_argv[x], (int64_t)strlen(pr_argv[x]));
            }
            return pr_bool(1);
        case PR_B_ARG_EQ: {
            PrStr t = pr_bytes_of(a1);
            if (x < 0 || x >= pr_argc) return pr_bool(0);
            return pr_bool((int64_t)strlen(pr_argv[x]) == t.len &&
                           memcmp(pr_argv[x], t.data, (size_t)t.len) == 0);
        }
        case PR_B_ARGS_ALL: {
            int64_t i;
            if (a0.tag == PR_REF && a0.u.ref->v.tag == PR_ARRAY) {
                for (i = 0; i < pr_argc; i++) {
                    pr_array_push_cell(
                        a0.u.ref->v.u.ar,
                        pr_cell_new(pr_str_lit(
                            pr_argv[i], (int64_t)strlen(pr_argv[i]))));
                }
            }
            return pr_int(pr_argc);
        }
        case PR_B_SIGNAL_IGNORE: case PR_B_SIGNAL_DEFAULT:
            if (x < 1 || x >= 64) return pr_bool(0);
            return pr_bool(signal((int)x, code == PR_B_SIGNAL_IGNORE
                                              ? SIG_IGN : SIG_DFL) !=
                           SIG_ERR);
        case PR_B_SIGPIPE_IGNORE:
            return pr_bool(signal(SIGPIPE, SIG_IGN) != SIG_ERR);
        /* ---- websocket ---- */
        case PR_B_WS_ACCEPT_KEY: {
            PrStr key = pr_bytes_of(a0);
            static const char guid[] =
                "258EAFA5-E914-47DA-95CA-C5AB0DC85B11";
            unsigned char digest[20];
            PrBuf buf;
            PrStr encoded;
            buf.data = NULL; buf.len = 0; buf.cap = 0;
            pr_buf_append(&buf, key.data, key.len);
            pr_buf_append(&buf, guid, (int64_t)strlen(guid));
            pr_sha1((const unsigned char *)buf.data, buf.len, digest);
            encoded = pr_base64(digest, 20);
            if (a1.tag == PR_REF) {
                PrValue v;
                v.tag = PR_STR;
                v.u.s = encoded;
                a1.u.ref->v = v;
            }
            return pr_bool(1);
        }
        case PR_B_WS_ENCODE_FRAME: {
            PrStr payload = pr_bytes_of(a1);
            PrStr mask = pr_bytes_of(a2);
            PrBuf buf;
            int64_t i;
            if (mask.len < 4 || x < 0 || x >= 16) return pr_bool(0);
            buf.data = NULL; buf.len = 0; buf.cap = 0;
            {
                char head[10];
                int64_t n = 0;
                head[n++] = (char)(0x80 | (unsigned char)x);
                if (payload.len < 126) {
                    head[n++] = (char)(0x80 | (unsigned char)payload.len);
                } else if (payload.len <= 65535) {
                    head[n++] = (char)(0x80 | 126);
                    head[n++] = (char)(payload.len >> 8);
                    head[n++] = (char)payload.len;
                } else {
                    int k;
                    head[n++] = (char)(0x80 | 127);
                    for (k = 7; k >= 0; k--) {
                        head[n++] = (char)(payload.len >> (k * 8));
                    }
                }
                pr_buf_append(&buf, head, n);
            }
            pr_buf_append(&buf, mask.data, 4);
            for (i = 0; i < payload.len; i++) {
                char b = (char)(payload.data[i] ^ mask.data[i % 4]);
                pr_buf_append(&buf, &b, 1);
            }
            if (pr_arg(args, nargs, 3).tag == PR_REF) {
                PrValue v;
                v.tag = PR_STR;
                v.u.s.data = buf.data;
                v.u.s.len = buf.len;
                pr_arg(args, nargs, 3).u.ref->v = v;
            }
            return pr_bool(1);
        }
        case PR_B_WS_CLIENT_NEW: {
            int64_t handle;
            pthread_mutex_lock(&pr_fs_mu);
            pr_nws++;
            handle = pr_nws;
            pr_ws = (PrWsState *)pr_realloc(
                pr_ws, sizeof(PrWsState) * (size_t)(handle + 1));
            pthread_mutex_unlock(&pr_fs_mu);
            memset(&pr_ws[handle], 0, sizeof(PrWsState));
            pr_ws[handle].used = 1;
            return pr_struct1("WsClient", "state", handle);
        }
        case PR_B_WS_IS_CONNECTED: {
            int64_t handle = pr_field_int(a0, "state");
            return pr_bool(handle >= 1 && handle <= pr_nws &&
                           pr_ws[handle].connected);
        }
        case PR_B_WS_SEND_TEXT: case PR_B_WS_SEND_PING:
            return pr_bool(0);
        case PR_B_WS_RECV_MESSAGE:
            return pr_int(0);
        case PR_B_WS_RECV_LEN: {
            int64_t handle = pr_field_int(a0, "state");
            if (handle < 1 || handle > pr_nws) return pr_int(0);
            return pr_int(pr_ws[handle].recv_len);
        }
        case PR_B_WS_CLOSE: case PR_B_WS_CLOSE_WITH: {
            int64_t handle = pr_field_int(a0, "state");
            int was;
            if (handle < 1 || handle > pr_nws) return pr_bool(0);
            was = pr_ws[handle].connected;
            pr_ws[handle].connected = 0;
            return pr_bool(code == PR_B_WS_CLOSE || was);
        }
        case PR_B_WS_SEND_BEGIN: {
            int64_t handle = pr_field_int(a0, "state");
            if (handle < 1 || handle > pr_nws) return pr_bool(0);
            pr_ws[handle].send_buf.data = NULL;
            pr_ws[handle].send_buf.len = 0;
            pr_ws[handle].send_buf.cap = 0;
            pr_ws[handle].send_open = 1;
            return pr_bool(1);
        }
        case PR_B_WS_SEND_PUSH: {
            int64_t handle = pr_field_int(a0, "state");
            char b = (char)y;
            if (handle < 1 || handle > pr_nws ||
                !pr_ws[handle].send_open) return pr_bool(0);
            pr_buf_append(&pr_ws[handle].send_buf, &b, 1);
            return pr_bool(1);
        }
        case PR_B_WS_SET_PATH: {
            int64_t handle = pr_field_int(a0, "state");
            PrStr path = pr_bytes_of(a1);
            if (path.len == 0 || path.data[0] != '/') return pr_bool(0);
            if (handle < 1 || handle > pr_nws) return pr_bool(0);
            pr_ws[handle].path = pr_cstr(path);
            return pr_bool(1);
        }
        case PR_B_WS_ADD_HEADER: {
            int64_t handle = pr_field_int(a0, "state");
            PrStr header = pr_bytes_of(a1);
            int64_t i;
            int has_colon = 0;
            for (i = 0; i < header.len; i++) {
                if (header.data[i] == ':') has_colon = 1;
            }
            if (!has_colon) return pr_bool(0);
            if (handle < 1 || handle > pr_nws) return pr_bool(0);
            pr_ws[handle].headers = (char **)pr_realloc(
                pr_ws[handle].headers,
                sizeof(char *) * (size_t)(pr_ws[handle].nheaders + 1));
            pr_ws[handle].headers[pr_ws[handle].nheaders++] =
                pr_cstr(header);
            return pr_bool(1);
        }
        case PR_B_WS_SET_SUBPROTOCOL: {
            int64_t handle = pr_field_int(a0, "state");
            PrStr proto = pr_bytes_of(a1);
            int64_t i;
            if (proto.len == 0) return pr_bool(0);
            for (i = 0; i < proto.len; i++) {
                if (proto.data[i] == ' ') return pr_bool(0);
            }
            if (handle < 1 || handle > pr_nws) return pr_bool(0);
            pr_ws[handle].subprotocol = pr_cstr(proto);
            return pr_bool(1);
        }
        case PR_B_WS_SET_TIMEOUT_MS: {
            int64_t handle = pr_field_int(a0, "state");
            if (y < 0) return pr_bool(0);
            if (handle < 1 || handle > pr_nws) return pr_bool(0);
            pr_ws[handle].timeout_ms = y;
            return pr_bool(1);
        }
        case PR_B_WS_CONNECT: case PR_B_WS_CONNECT_CA:
        case PR_B_WS_RECONNECT: {
            int64_t handle = pr_field_int(a0, "state");
            PrStr url = pr_bytes_of(a1);
            int extra_ok = 1;
            int connected;
            if (code == PR_B_WS_CONNECT_CA) {
                PrStr ca = pr_bytes_of(a2);
                extra_ok = url.len >= 6 &&
                           memcmp(url.data, "wss://", 6) == 0 &&
                           access(pr_cstr(ca), F_OK) == 0;
            }
            if (code == PR_B_WS_RECONNECT) {
                extra_ok = pr_as_int(a2) > 0;
            }
            connected = extra_ok && pr_ws_connect_attempt(url);
            if (handle >= 1 && handle <= pr_nws) {
                pr_ws[handle].connected = connected;
            }
            return pr_bool(connected);
        }
        case PR_B_WS_LAST_CLOSE_CODE: {
            int64_t handle = pr_field_int(a0, "state");
            if (handle < 1 || handle > pr_nws) return pr_int(0);
            return pr_int(pr_ws[handle].last_close_code);
        }
        /* ---- async ---- */
        case PR_B_BLOCK_ON: case PR_B_AWAIT_VALUE:
            pr_drain_ready();
            return pr_drive(a0);
        case PR_B_SPAWN_TASK: {
            PrValue d = pr_deref(a0);
            int64_t idx;
            if (pr_ntasks == pr_captasks) {
                pr_captasks = pr_captasks == 0 ? 16 : pr_captasks * 2;
                pr_tasks = (PrTask *)pr_realloc(
                    pr_tasks, sizeof(PrTask) * (size_t)pr_captasks);
            }
            idx = pr_ntasks++;
            pr_tasks[idx].fut = d.tag == PR_FUTURE ? d.u.fut : NULL;
            pr_tasks[idx].status = 0;
            pr_tasks[idx].result = pr_unit();
            pr_ready_q = (int64_t *)pr_realloc(
                pr_ready_q, sizeof(int64_t) * (size_t)(pr_ready_n + 1));
            pr_ready_q[pr_ready_n++] = idx;
            {
                PrValue r;
                r.tag = PR_TASK;
                r.u.fn = idx + 1;
                return r;
            }
        }
        case PR_B_READY_TASK: {
            PrFuture *fut = pr_future_new(PR_FUT_READY);
            fut->ready = a0;
            return pr_future_value(fut);
        }
        case PR_B_SLEEP_TASK: {
            PrFuture *fut = pr_future_new(PR_FUT_SLEEP);
            fut->ms = x;
            return pr_future_value(fut);
        }
        case PR_B_YIELD_TASK:
            return pr_future_value(pr_future_new(PR_FUT_YIELD));
        case PR_B_CANCEL_TASK: {
            PrValue d = pr_deref(a0);
            if (d.tag != PR_TASK) return pr_int(0);
            return pr_int(pr_cancel_task(d.u.fn));
        }
        case PR_B_TASK_IS_FINISHED: case PR_B_TASK_IS_CANCELLED: {
            PrValue d = pr_deref(a0);
            if (d.tag != PR_TASK) return pr_int(0);
            return pr_int(pr_task_status(
                d.u.fn, code == PR_B_TASK_IS_CANCELLED));
        }
        case PR_B_SELECT2: case PR_B_SELECT3: case PR_B_SELECT4: {
            PrFuture *fut = pr_future_new(PR_FUT_SELECT);
            int64_t i;
            fut->narms = nargs;
            fut->arms = (PrValue *)pr_alloc(
                sizeof(PrValue) * (size_t)(nargs > 0 ? nargs : 1));
            for (i = 0; i < nargs; i++) fut->arms[i] = args[i];
            return pr_future_value(fut);
        }
        /* ---- function values / panic recovery ---- */
        case PR_B_FN_ADDR: case PR_B_FN_CODE: {
            PrValue d = pr_deref(a0);
            if (d.tag == PR_FNREF) return pr_int(d.u.fn + 1);
            if (d.tag == PR_CLOSURE) return pr_int(d.u.cl->fn + 1);
            return pr_int(0);
        }
        case PR_B_FN_ENV:
            return pr_int(0);
        case PR_B_CALL_PTR0:
            return pr_call_fn(x - 1, NULL, 0, NULL, 0);
        case PR_B_CALL_PTR1: {
            PrValue call_args[1] = { a1 };
            return pr_call_fn(x - 1, call_args, 1, NULL, 0);
        }
        case PR_B_CALL_PTR2: {
            PrValue call_args[1] = { a2 };
            return pr_call_fn(x - 1, call_args, 1, NULL, 0);
        }
        case PR_B_CALL_PTR3: {
            PrValue call_args[2] = { a2, pr_arg(args, nargs, 3) };
            return pr_call_fn(x - 1, call_args, 2, NULL, 0);
        }
        case PR_B_CATCH_UNWIND: {
            PrValue result;
            if (pr_catch_depth >= 64) pr_trap("catch_unwind nesting");
            pr_catch_cleanup_depth[pr_catch_depth] = pr_cleanup_depth();
            if (setjmp(pr_catch_bufs[pr_catch_depth]) == 0) {
                pr_catch_depth++;
                result = pr_call_value(pr_deref(a0), NULL, 0);
                pr_catch_depth--;
                return pr_make_enum("Result", "Ok", result, 1);
            }
            pr_catch_depth--;
            return pr_result_i64(0, pr_panic_code);
        }
        default:
            pr_trap("builtin not in Phase 1 subset");
            return pr_unit();
    }
}
"##;

/// Dispatchers emitted after the per-module function/method/global
/// tables. Method resolution mirrors `Exec::call_method`: exact
/// (type, method) first, `"*"` trait-default fallback, then the
/// Phase 1 std stubs, then trap.
const DISPATCH: &str = r##"
static _Thread_local int64_t pr_depth = 0;
static PrValue pr_call_fn(int64_t idx, PrValue *args, int64_t nargs,
                          PrCell **caps, int64_t ncaps) {
    PrValue result;
    if (idx < 0 || idx >= PR_NFNS) pr_trap("unknown function");
    if (pr_depth >= 100000) {
        pr_trap("call depth limit exceeded (stack overflow guard)");
    }
    pr_depth += 1;
    result = pr_fns[idx](args, nargs, caps, ncaps);
    pr_depth -= 1;
    return result;
}
static PrValue pr_global_ref(int64_t idx, const char *name) {
    if (idx < 0 || idx >= PR_NGLOBALS || pr_globals[idx] == NULL) {
        pr_trapf("unknown name `%s`", name);
    }
    return pr_ref(pr_globals[idx]);
}
/* Overload scoring: exact type 3, coercible 2, generic 1. */
static int pr_token_score(const char *tok, int64_t tok_len, PrValue arg) {
    const char *arg_type = pr_type_name(arg);
    int is_ref = arg.tag == PR_REF;
    if (tok_len > 0 && tok[0] == '&') {
        int inner = pr_token_score(tok + 1, tok_len - 1, pr_deref(arg));
        if (inner == 3) return is_ref ? 3 : 2;
        return inner > 2 ? 2 : inner;
    }
    if (tok_len == 1 && tok[0] == '?') return 1;
    if (tok_len == 1 && tok[0] >= 'A' && tok[0] <= 'Z') return 1;
    if ((int64_t)strlen(arg_type) == tok_len &&
        strncmp(arg_type, tok, (size_t)tok_len) == 0) return 3;
    if (strcmp(arg_type, "i64") == 0 &&
        ((tok_len == 2 && (strncmp(tok, "i8", 2) == 0 || strncmp(tok, "u8", 2) == 0)) ||
         (tok_len == 3 && (strncmp(tok, "i16", 3) == 0 || strncmp(tok, "i32", 3) == 0 ||
                           strncmp(tok, "u16", 3) == 0 || strncmp(tok, "u32", 3) == 0 ||
                           strncmp(tok, "u64", 3) == 0)) ||
         (tok_len == 5 && strncmp(tok, "usize", 5) == 0))) return 2;
    if (is_ref) {
        int inner = pr_token_score(tok, tok_len, pr_deref(arg));
        return inner > 2 ? 2 : inner;
    }
    return 0;
}
static int pr_sig_score(const char *sig, PrValue *args, int64_t nargs) {
    int64_t count = 0;
    const char *p;
    int score = 0;
    int64_t idx = 0;
    if (sig == NULL || sig[0] == '\0') return nargs == 0 ? 0 : -1;
    for (p = sig; *p != '\0'; p++) {
        if (*p == ',') count += 1;
    }
    count += 1;
    if (count != nargs) return -1;
    p = sig;
    while (idx < nargs) {
        const char *comma = strchr(p, ',');
        int64_t tok_len = comma != NULL ? (int64_t)(comma - p) : (int64_t)strlen(p);
        score += pr_token_score(p, tok_len, args[idx]);
        idx += 1;
        p = comma != NULL ? comma + 1 : p + tok_len;
    }
    return score;
}
/* Dynamic panic-unwind cleanup stack: defer thunks + drops
   registered at runtime, popped on normal scope exit, run LIFO
   by pr_panic down to the innermost catch_unwind depth. */
typedef struct {
    int64_t token;
    int kind; /* 0 = drop place, 1 = defer thunk */
    PrValue place;
    int64_t fn;
    PrCell **caps;
    int64_t ncaps;
} PrCleanup;
static PrCleanup *pr_cleanups = NULL;
static int64_t pr_cleanups_n = 0;
static int64_t pr_cleanups_cap = 0;
static int64_t pr_cleanup_next_token = 1;
static int pr_cleanup_running = 0;
static int64_t pr_cleanup_depth(void) { return pr_cleanups_n; }
static int64_t pr_cleanup_push_entry(PrCleanup entry) {
    entry.token = pr_cleanup_next_token++;
    if (pr_cleanups_n == pr_cleanups_cap) {
        pr_cleanups_cap = pr_cleanups_cap == 0 ? 16 : pr_cleanups_cap * 2;
        pr_cleanups = (PrCleanup *)pr_realloc(
            pr_cleanups, sizeof(PrCleanup) * (size_t)pr_cleanups_cap);
    }
    pr_cleanups[pr_cleanups_n++] = entry;
    return entry.token;
}
static int64_t pr_cleanup_push_drop(PrValue place) {
    PrCleanup entry;
    entry.kind = 0;
    entry.place = place;
    entry.fn = 0;
    entry.caps = NULL;
    entry.ncaps = 0;
    return pr_cleanup_push_entry(entry);
}
static int64_t pr_cleanup_push_defer(int64_t fn, PrValue *caps,
                                     int64_t ncaps) {
    PrCleanup entry;
    int64_t i;
    entry.kind = 1;
    entry.place = pr_unit();
    entry.fn = fn;
    entry.ncaps = ncaps;
    entry.caps = ncaps > 0
        ? (PrCell **)pr_alloc(sizeof(PrCell *) * (size_t)ncaps)
        : NULL;
    for (i = 0; i < ncaps; i++) {
        entry.caps[i] = caps[i].tag == PR_REF ? caps[i].u.ref
                                              : pr_cell_new(caps[i]);
    }
    return pr_cleanup_push_entry(entry);
}
static PrValue pr_cleanup_pop(int64_t token) {
    int64_t i;
    for (i = pr_cleanups_n - 1; i >= 0; i--) {
        if (pr_cleanups[i].token == token) {
            memmove(&pr_cleanups[i], &pr_cleanups[i + 1],
                    sizeof(PrCleanup) * (size_t)(pr_cleanups_n - i - 1));
            pr_cleanups_n -= 1;
            break;
        }
    }
    return pr_unit();
}
static void pr_cleanup_unwind(int64_t depth) {
    if (pr_cleanup_running) return;
    pr_cleanup_running = 1;
    while (pr_cleanups_n > depth) {
        PrCleanup entry = pr_cleanups[--pr_cleanups_n];
        if (entry.kind == 0) {
            (void)pr_drop_value(entry.place);
        } else {
            (void)pr_call_fn(entry.fn, NULL, 0, entry.caps, entry.ncaps);
        }
    }
    pr_cleanup_running = 0;
}
/* Drop the owned value in the referenced cell: Drop impl
   first, then fields/elements/payload, free std-owner buffers,
   clear the cell so a second drop is a no-op. */
static void pr_drop_owned(PrValue v, PrValue place, int depth);
static PrValue pr_drop_value(PrValue place) {
    PrValue v;
    if (place.tag != PR_REF) return pr_unit();
    v = place.u.ref->v;
    if (v.tag == PR_UNIT) return pr_unit();
    place.u.ref->v = pr_unit();
    pr_drop_owned(v, place, 0);
    return pr_unit();
}
static void pr_drop_owned(PrValue v, PrValue place, int depth) {
    int64_t i;
    if (depth > 64) return;
    switch (v.tag) {
        case PR_STRUCT: {
            int has_drop = 0;
            for (i = 0; i < PR_NMETHODS; i++) {
                if (strcmp(pr_methods[i].type_name, v.u.st->name) == 0 &&
                    strcmp(pr_methods[i].method, "drop") == 0) {
                    has_drop = 1;
                    break;
                }
            }
            if (has_drop && place.tag == PR_REF) {
                place.u.ref->v = v;
                (void)pr_call_method("drop", place, v, NULL, 0);
                place.u.ref->v = pr_unit();
            }
            for (i = 0; i < v.u.st->n; i++) {
                (void)pr_drop_value(pr_ref(v.u.st->cells[i]));
            }
            break;
        }
        case PR_ENUM:
            if (v.u.en->payload != NULL) {
                pr_drop_owned(*v.u.en->payload, pr_unit(), depth + 1);
            }
            break;
        case PR_ARRAY:
            for (i = 0; i < v.u.ar->len; i++) {
                (void)pr_drop_value(pr_ref(v.u.ar->elems[i]));
            }
            if (v.u.ar->data_id != 0) {
                pthread_mutex_lock(&pr_data_mu);
                pr_data_pool = (int64_t *)pr_realloc(
                    pr_data_pool,
                    sizeof(int64_t) * (size_t)(pr_data_pool_n + 1));
                pr_data_pool[pr_data_pool_n++] = v.u.ar->data_id;
                pthread_mutex_unlock(&pr_data_mu);
                v.u.ar->data_id = 0;
            }
            break;
        case PR_MAP:
            for (i = 0; i < v.u.mp->len; i++) {
                (void)pr_drop_value(pr_ref(v.u.mp->vals[i]));
            }
            break;
        case PR_TUPLE:
            for (i = 0; i < v.u.tu->len; i++) {
                pr_drop_owned(v.u.tu->elems[i], pr_unit(), depth + 1);
            }
            break;
        case PR_STR:
            free(v.u.s.data);
            break;
        case PR_TASK:
            (void)pr_cancel_task(v.u.fn);
            break;
        default:
            break;
    }
}
static PrValue pr_call_method(const char *name, PrValue recv_place,
                              PrValue recv, PrValue *args, int64_t nargs) {
    const char *type_name = pr_type_name(recv);
    /* Dyn / reference receiver: place cell holds a reference to
       the concrete receiver cell; pass the inner cell. */
    while (recv_place.tag == PR_REF && recv_place.u.ref->v.tag == PR_REF) {
        recv_place = recv_place.u.ref->v;
    }
    int pass;
    int64_t i;
    for (pass = 0; pass < 2; pass++) {
        /* Overload resolution: best argument-type score wins;
           first candidate wins ties, arity must match. */
        const PrMethod *best = NULL;
        int best_score = -1;
        for (i = 0; i < PR_NMETHODS; i++) {
            const PrMethod *m = &pr_methods[i];
            int type_matches = pass == 0
                ? strcmp(m->type_name, type_name) == 0
                : strcmp(m->type_name, "*") == 0;
            if (type_matches && strcmp(m->method, name) == 0) {
                int score = pr_sig_score(m->sig, args, nargs);
                if (score > best_score) {
                    best_score = score;
                    best = m;
                }
            }
        }
        if (best != NULL) {
            const PrMethod *m = best;
            {
                PrValue *call_args =
                    (PrValue *)pr_alloc(sizeof(PrValue) * (size_t)(nargs + 1));
                int64_t n = 0;
                if (m->receiver == 1) {
                    call_args[n] = recv_place; n += 1;
                } else if (m->receiver == 2) {
                    call_args[n] = pr_deref(recv_place); n += 1;
                }
                if (nargs > 0) {
                    memcpy(call_args + n, args, sizeof(PrValue) * (size_t)nargs);
                    n += nargs;
                }
                return pr_call_fn(m->fn, call_args, n, NULL, 0);
            }
        }
    }
    if (strcmp(type_name, "String") == 0 &&
        (strcmp(name, "push_str") == 0 || strcmp(name, "push") == 0)) {
        if (nargs >= 1) return pr_std_string_push(recv_place, args[0]);
        return pr_unit();
    }
    if (strcmp(type_name, "Vec") == 0 && strcmp(name, "push") == 0) {
        if (nargs >= 1) return pr_std_vec_push(recv_place, args[0]);
        return pr_unit();
    }
    if (strcmp(type_name, "Vec") == 0 && strcmp(name, "pop") == 0) {
        return pr_std_vec_pop(recv_place);
    }
    {
        /* Fn-typed field call `v.f(args)` (fn_slice case). */
        PrValue v = pr_deref(recv);
        if (v.tag == PR_STRUCT) {
            for (i = 0; i < v.u.st->n; i++) {
                if (strcmp(v.u.st->fields[i], name) == 0) {
                    PrValue fv = pr_deref(v.u.st->cells[i]->v);
                    if (fv.tag == PR_FNREF || fv.tag == PR_CLOSURE) {
                        return pr_call_value(fv, args, nargs);
                    }
                }
            }
        }
    }
    pr_trapf("no method `%s` on `%s` (Phase 1 subset)", name, type_name);
    return pr_unit();
}
"##;

#[cfg(test)]
mod tests {
    use super::*;
    use crate::ir::{BasicBlock, IrFunction, ReceiverKind};

    fn emit_source(src: &str) -> String {
        let prog = crate::check_source(src).expect("check");
        let module = crate::ir::lower(&prog).expect("lower");
        emit_c(&module).expect("emit_c")
    }

    #[test]
    fn emits_c_for_struct_method_enum_closure_and_print() {
        let c = emit_source(
            "use std; \
             struct Counter { value: i64, step: i64 } \
             impl Counter { \
               fn bump(&mut self) -> i64 { \
                 self.value = self.value + self.step; \
                 return self.value; } } \
             enum Signal { Go(i64), Stop } \
             fn main() -> i64 { \
               let mut c: Counter = Counter { value: 10, step: 8 }; \
               let r: i64 = c.bump(); \
               let s: Signal = Signal::Go(r); \
               let f: fn(i64) -> i64 = |x: i64| -> i64 { return x + 1; }; \
               let w: i64 = println(\"hi\"); \
               match s { \
                 Go(v) => { return f(v) + w + 23; } \
                 Stop => { return 1; } \
               } \
               return 1; }",
        );
        // Runtime shape: tagged values, trap exit, entry point.
        assert!(c.contains("typedef struct PrValue PrValue;"), "{c}");
        assert!(c.contains("exit(101)"), "{c}");
        assert!(c.contains("int main(int argc, char **argv)"), "{c}");
        assert!(c.contains("return (int)pr_main_exit(pr_result);"), "{c}");
        // One C function per IR function, blocks as labels/gotos.
        assert!(c.contains("static PrFn pr_fns[]"), "{c}");
        assert!(c.contains("bb0:;"), "{c}");
        assert!(c.contains("goto bb"), "{c}");
        // The constructs in the program reach their runtime helpers.
        assert!(c.contains("pr_make_struct(\"Counter\""), "{c}");
        assert!(c.contains("pr_call_method(\"bump\""), "{c}");
        assert!(c.contains("pr_make_enum(\"Signal\", \"Go\""), "{c}");
        assert!(c.contains("pr_make_closure("), "{c}");
        assert!(c.contains("pr_call_value("), "{c}");
        assert!(c.contains("pr_builtin(PR_B_PRINTLN"), "{c}");
        assert!(c.contains("pr_binary(PR_OP_ADD"), "{c}");
        // Method table carries the receiver kind for &mut self.
        assert!(c.contains("{ \"Counter\", \"bump\""), "{c}");
    }

    #[test]
    fn emits_const_initializers_and_fn_refs() {
        let c = emit_source(
            "const LIMIT: i64 = 40; \
             fn inc(x: i64) -> i64 { return x + 1; } \
             fn main() -> i64 { \
               let f: fn(i64) -> i64 = inc; \
               return f(LIMIT) + 1; }",
        );
        assert!(c.contains("static PrCell *pr_globals[1];"), "{c}");
        assert!(c.contains("pr_globals[0] = pr_cell_new(pr_call_fn("), "{c}");
        assert!(c.contains("pr_global_ref(0, \"LIMIT\")"), "{c}");
        assert!(c.contains("pr_fnref("), "{c}");
    }

    #[test]
    fn emits_c_for_vec_map_box_and_math_std() {
        let c = emit_source(
            "use std; \
             fn main() -> i64 { \
               let mut total: i64 = 0; \
               let mut v: Vec<i64> = vec_new::<i64>(); \
               let a0: i64 = vec_init(&mut v); \
               let p0: i64 = vec_push(&mut v, 20); \
               if vec_set(&mut v, 0, 22) == true { total = total + 1; } \
               match vec_pop(&mut v) { \
                 Some(x) => { if x == 22 { total = total + 1; } } \
                 None => { } } \
               let c0: i64 = vec_clear(&mut v); \
               let mut m: Map<bool, i64> = map_new::<bool, i64>(); \
               let a1: i64 = map_init(&mut m); \
               if map_put(&mut m, true, 42) == true { total = total + 1; } \
               if map_contains(&m, true) == true { total = total + 1; } \
               if map_len(&m) == 1 { total = total + 1; } \
               match map_get(&m, true) { \
                 Some(x) => { if x == 42 { total = total + 1; } } \
                 None => { } } \
               if map_remove(&mut m, true) == true { total = total + 1; } \
               let mut b: Box = box_new(); \
               if box_init(&mut b, 42) == true { total = total + 1; } \
               if box_set(&mut b, 43) == true { total = total + 1; } \
               match box_get(&b) { \
                 Some(x) => { if x == 43 { total = total + 1; } } \
                 None => { } } \
               let f1: i64 = map_free(&mut m); \
               let f2: i64 = box_free(&mut b); \
               let f3: i64 = vec_free(&mut v); \
               if math_sqrt(144.0) == 12.0 { total = total + 1; } \
               if math_pow(2.0, 10.0) == 1024.0 { total = total + 1; } \
               if math_fact(5.0) == 120.0 { total = total + 1; } \
               if math_pi() > 3.14159 { total = total + 1; } \
               if math_e() > 2.71828 { total = total + 1; } \
               if math_ln(0.0) != math_ln(0.0) { total = total + 1; } \
               if total == 16 { return 42; } \
               return total; }",
        );
        // Every widened builtin reaches its C runtime case.
        for marker in [
            "pr_builtin(PR_B_VEC_SET",
            "pr_builtin(PR_B_VEC_CLEAR",
            "pr_builtin(PR_B_MAP_NEW",
            "pr_builtin(PR_B_MAP_PUT",
            "pr_builtin(PR_B_MAP_GET",
            "pr_builtin(PR_B_MAP_CONTAINS",
            "pr_builtin(PR_B_MAP_REMOVE",
            "pr_builtin(PR_B_MAP_LEN",
            "pr_builtin(PR_B_BOX_NEW",
            "pr_builtin(PR_B_BOX_INIT",
            "pr_builtin(PR_B_BOX_SET",
            "pr_builtin(PR_B_BOX_GET",
            "pr_builtin(PR_B_MATH_SQRT",
            "pr_builtin(PR_B_MATH_POW",
            "pr_builtin(PR_B_MATH_FACT",
            "pr_builtin(PR_B_MATH_PI",
            "pr_builtin(PR_B_MATH_E",
            "pr_builtin(PR_B_MATH_LN",
            "case PR_B_MAP_PUT:",
            "case PR_B_BOX_GET:",
            "case PR_B_MATH_FACT:",
            "typedef struct PrMap {",
            "typedef struct PrBox {",
            "pr_std_map_put",
            "pr_std_box_store",
            "return pr_float(sqrt(pr_as_float(a0)));",
        ] {
            assert!(c.contains(marker), "missing {marker} in:\n{c}");
        }
    }

    #[test]
    fn empty_module_is_diagnostic_not_panic() {
        let err = emit_c(&IrModule::default()).expect_err("no main must diagnose");
        assert!(err.iter().any(|d| d.msg.contains("no `main`")), "{err:?}");
    }

    #[test]
    fn unknown_builtin_is_diagnostic_not_stub() {
        let module = IrModule {
            functions: vec![IrFunction {
                name: "main".to_string(),
                params: Vec::new(),
                ret: IrType::I64,
                locals: vec![("t".to_string(), IrType::Unknown)],
                blocks: vec![BasicBlock {
                    id: 0,
                    label: "entry".to_string(),
                    instrs: vec![crate::ir::Instr {
                        dest: Some(0),
                        ty: IrType::Unknown,
                        kind: InstrKind::CallBuiltin {
                            name: "nosuch_builtin".to_string(),
                            args: Vec::new(),
                        },
                    }],
                    term: Terminator::Return(Some(Operand::Local(0))),
                }],
                entry: 0,
                receiver: ReceiverKind::None,
                capture_locals: Vec::new(),
                arg_locals: Vec::new(),
            }],
            ..IrModule::default()
        };
        let err = emit_c(&module).expect_err("unknown builtin must diagnose");
        assert!(
            err.iter().any(|d| d.msg.contains("nosuch_builtin")),
            "{err:?}"
        );
    }
}
