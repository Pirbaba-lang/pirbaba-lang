//! Tree-walking interpreter for the core subset.
//! Deterministic, step-limited, never panics on checked programs;
//! runtime traps (overflow, bounds, division by zero) mirror
//! Pirbaba's exit-101 trap semantics as `Trap` errors.
//!
//! Async model (Phase 2 A1, LANGUAGE.md section 8a): calling an
//! async fn is lazy — it captures scalar arguments into a `Future`
//! value and the body does not run until driven by `await` or
//! `block_on`. `spawn_task` enqueues the future on a FIFO ready
//! queue; spawned tasks run only at drive points (`block_on`,
//! `await` on a task, `await yield_task()`/`sleep_task(..)`, and
//! select rounds), each running depth-first to completion or to its
//! next drive point. This is deterministic, but it is not the
//! product's stackless ready-queue round-robin: exact interleaving
//! order at yield points can differ (see docs/ASYNC_DYN_MODULES.md
//! and corpus-probes/probe_yield_interleave.prr). `sleep_task` is
//! virtual time: it never blocks, drains ready tasks, and returns
//! its milliseconds. Cancellation is deep through the currently
//! awaited task and select arms; dropping a `Task`/`select` future
//! let-local cancels it; a cancelled task yields the `-1` sentinel
//! (all-ones word: `true` for bool, NaN bits for f64).

use crate::ast::*;
use std::cell::RefCell;
use std::collections::{HashMap, VecDeque};
use std::rc::Rc;

pub type Cell = Rc<RefCell<Value>>;

#[derive(Clone)]
pub enum Value {
    Int(i64),
    Bool(bool),
    Float(f64),
    Char(char),
    /// Byte string: Pirbaba `String`/`&str` hold bytes and may contain
    /// invalid UTF-8 (hence `str_utf8_valid` in std), so the reference
    /// models bytes, not Rust `String`.
    Str(Vec<u8>),
    Struct(String, Vec<(String, Cell)>),
    Enum(String, String, Option<Box<Value>>), // enum, variant, payload
    Array(Vec<Cell>),
    /// Map<K, V> with scalar keys; insertion-ordered entries.
    Map(Vec<(Value, Cell)>),
    /// Box holding i64 only; None = uninitialised/freed.
    Boxed(Option<i64>),
    /// Cell<T> interior-mutability cell.
    CellOf(Cell),
    Tuple(Vec<Value>),
    Ref(Cell),
    Closure {
        params: Vec<Param>,
        body: Vec<Stmt>,
        env: Vec<HashMap<String, Cell>>,
    },
    FnRef(String),
    /// `&dyn Trait` / `&mut dyn Trait`: concrete receiver cell plus
    /// the trait whose vtable dispatch uses.
    Dyn {
        trait_name: String,
        cell: Cell,
        mutable: bool,
    },
    Future(Box<FutureKind>),
    /// Index into the interpreter's task table.
    Task(usize),
    Unit,
}

#[derive(Clone)]
pub enum FutureKind {
    AsyncCall {
        name: String,
        args: Vec<Value>,
    },
    Ready(Value),
    Yield,
    Sleep(i64),
    /// select2/3/4: (id for forget/drop-cancel tracking, arms).
    Select(u64, Vec<Value>),
}

#[derive(Clone, Copy, PartialEq)]
enum ScalarKind {
    Int,
    Bool,
    Float,
    Char,
    Unit,
}

enum TaskStatus {
    Pending,
    Running,
    Ready(Value),
    Cancelled,
}

struct TaskState {
    future: Option<Value>,
    status: TaskStatus,
    kind: ScalarKind,
    cancel_requested: bool,
}

/// Internal unwind marker for a task cancelled while running; never
/// surfaces as a trap.
const CANCELLED_MARKER: &str = "\u{0}pirbaba-cancelled";

impl Value {
    pub fn truthy(&self) -> bool {
        matches!(self, Value::Bool(true))
    }

    pub fn as_int(&self) -> i64 {
        match self {
            Value::Int(v) => *v,
            Value::Bool(b) => {
                if *b {
                    1
                } else {
                    0
                }
            }
            Value::Char(c) => *c as i64,
            Value::Ref(cell) => cell.borrow().as_int(),
            Value::Dyn { cell, .. } => cell.borrow().as_int(),
            _ => 0,
        }
    }

    pub fn as_float(&self) -> f64 {
        match self {
            Value::Float(v) => *v,
            Value::Int(v) => *v as f64,
            Value::Ref(cell) => cell.borrow().as_float(),
            Value::Dyn { cell, .. } => cell.borrow().as_float(),
            _ => 0.0,
        }
    }

    pub fn display(&self) -> String {
        match self {
            Value::Int(v) => v.to_string(),
            Value::Bool(b) => b.to_string(),
            Value::Float(v) => format_f64(*v),
            Value::Str(bytes) => String::from_utf8_lossy(bytes).into_owned(),
            Value::Char(c) => c.to_string(),
            Value::Ref(cell) => cell.borrow().display(),
            Value::Unit => "()".to_string(),
            Value::Enum(_, variant, payload) => match payload {
                Some(p) => format!("{variant}({})", p.display()),
                None => variant.clone(),
            },
            Value::Struct(name, fields) => {
                let inner: Vec<String> = fields
                    .iter()
                    .map(|(n, c)| format!("{n}: {}", c.borrow().display()))
                    .collect();
                format!("{name} {{ {} }}", inner.join(", "))
            }
            Value::Array(elems) => {
                let inner: Vec<String> = elems.iter().map(|c| c.borrow().display()).collect();
                format!("[{}]", inner.join(", "))
            }
            Value::Tuple(elems) => {
                let inner: Vec<String> = elems.iter().map(|v| v.display()).collect();
                format!("({})", inner.join(", "))
            }
            Value::Map(entries) => {
                let inner: Vec<String> = entries
                    .iter()
                    .map(|(k, c)| format!("{}: {}", k.display(), c.borrow().display()))
                    .collect();
                format!("Map {{ {} }}", inner.join(", "))
            }
            Value::Boxed(v) => match v {
                Some(n) => format!("Box({n})"),
                None => "Box(empty)".to_string(),
            },
            Value::CellOf(cell) => cell.borrow().display(),
            Value::Closure { .. } | Value::FnRef(_) => "<fn>".to_string(),
            Value::Dyn { trait_name, .. } => format!("<dyn {trait_name}>"),
            Value::Future(_) => "<future>".to_string(),
            Value::Task(_) => "<task>".to_string(),
        }
    }
}

// Char is carried as a distinct variant via Int codepoint wrapper:
impl From<char> for Value {
    fn from(c: char) -> Self {
        Value::Char(c)
    }
}

pub enum Flow {
    Normal,
    Return(Value),
    Break,
    Continue,
    Trap(String),
}

/// One registered scope-exit cleanup, in registration order:
/// `defer` expressions and owned-value drops interleave exactly
/// as registered (assembly oracle).
enum Cleanup {
    Defer(Expr),
    Drop(Cell),
}

pub struct Interp<'a> {
    prog: &'a Program,
    fns: HashMap<String, &'a FnDecl>,
    methods: HashMap<(String, String), Vec<&'a FnDecl>>,
    /// (trait, concrete type, method) -> impl, for dyn dispatch.
    trait_methods: HashMap<(String, String, String), &'a FnDecl>,
    scopes: Vec<HashMap<String, Cell>>,
    pub stdout: String,
    steps: u64,
    max_steps: u64,
    depth: usize,
    defers: Vec<Vec<Cleanup>>,
    pending: Option<Flow>,
    /// Environment: host snapshot at run start plus the overlay
    /// maintained by env_set/env_remove (`stdrt::EnvModel`),
    /// matching the compiled binary's real environ + overlay.
    env: crate::stdrt::EnvModel,
    /// Simulated raw memory: runtime cells, allocator, load/store,
    /// atomics (`stdrt::RawMem`). Never a host pointer.
    raw: crate::stdrt::RawMem,
    /// Synchronous thread model: thread_spawn runs the worker at
    /// spawn with its own owner id and TLS slots; join returns the
    /// stored result. ctl handle = index+1 into this table.
    threads: Vec<Option<i64>>,
    tls: HashMap<(i64, i64), i64>,
    owner_stack: Vec<i64>,
    next_owner: i64,
    channels: HashMap<i64, (std::collections::VecDeque<i64>, i64, bool)>,
    children: HashMap<i64, ChildProc>,
    dir_readers: HashMap<i64, DirState>,
    file_readers: HashMap<i64, std::fs::File>,
    file_maps: HashMap<i64, Vec<u8>>,
    ws_clients: HashMap<i64, WsState>,
    next_handle: i64,
    fn_addrs: HashMap<String, i64>,
    vec_data_ids: HashMap<usize, i64>,
    vec_data_free: Vec<i64>,
    vec_data_alloc: Vec<i64>,
    next_data_id: i64,
    tasks: Vec<Rc<RefCell<TaskState>>>,
    ready_queue: VecDeque<usize>,
    current_tasks: Vec<usize>,
    awaiting: HashMap<usize, usize>,
    detached_tasks: Vec<usize>,
    detached_selects: Vec<u64>,
    next_select_id: u64,
    /// Raw-pointer model mirroring IR exec: *mut T is the Ref
    /// cell it points at, null is Int 0; parent registry for
    /// field/element pointer arithmetic, cell registry for
    /// int->ptr cast recovery.
    ptr_parents: HashMap<i64, (Vec<Cell>, usize)>,
    ptr_cells: HashMap<i64, Cell>,
}

const MAX_STEPS: u64 = 20_000_000;
const MAX_DEPTH: usize = 100_000;

/// Spawned child process state for process_spawn/child_*.
struct ChildProc {
    child: std::process::Child,
    stdout: Option<std::process::ChildStdout>,
}

/// Open directory iteration state for dir_open/dir_next.
struct DirState {
    entries: Vec<(Vec<u8>, i64)>,
    pos: usize,
    last_ino: i64,
}

/// WebSocket client state (offline model): configuration plus
/// connected flag. A completed handshake is not modelled, so
/// `connected` stays false after any connect attempt that the
/// peer does not complete (see docs/STD_FIDELITY.md).
#[derive(Default)]
struct WsState {
    connected: bool,
    path: Vec<u8>,
    headers: Vec<Vec<u8>>,
    subprotocol: Vec<u8>,
    timeout_ms: i64,
    recv_buf: Vec<u8>,
    last_close_code: i64,
    send_buf: Option<Vec<u8>>,
}

pub struct RunResult {
    pub exit_code: i64,
    pub stdout: String,
    pub trap: Option<String>,
}

pub fn run(prog: &Program) -> RunResult {
    run_with_step_limit(prog, MAX_STEPS)
}

/// Like [`run`], with a caller-chosen step limit. Parser fuzzing
/// uses a small limit so a mutated program that deletes its loop
/// increment traps quickly instead of burning the full budget.
pub fn run_with_step_limit(prog: &Program, max_steps: u64) -> RunResult {
    // Deep Pirbaba recursion (suite thread_local recurses 3000)
    // needs more host stack than a test thread's default; run on
    // a large-stack scoped thread. Virtual reservation only.
    // Macro definitions are thread-local in the parser; carry a
    // snapshot into the worker thread.
    let macro_defs = crate::parser::macro_defs_snapshot();
    std::thread::scope(|scope| {
        match std::thread::Builder::new()
            .stack_size(512 * 1024 * 1024)
            .spawn_scoped(scope, move || {
                crate::parser::install_macro_defs(macro_defs);
                run_inner(prog, max_steps)
            }) {
            Ok(handle) => handle.join().unwrap_or_else(|_| RunResult {
                exit_code: 101,
                stdout: String::new(),
                trap: Some("interpreter thread panicked".to_string()),
            }),
            Err(_) => run_inner(prog, max_steps),
        }
    })
}

fn run_inner(prog: &Program, max_steps: u64) -> RunResult {
    let mut fns = HashMap::new();
    for f in &prog.fns {
        // A definition wins over a `decl` forward declaration.
        if f.body.is_some() || !fns.contains_key(&f.name) {
            fns.insert(f.name.clone(), f);
        }
    }
    let mut methods: HashMap<(String, String), Vec<&FnDecl>> = HashMap::new();
    let mut trait_methods = HashMap::new();
    for im in &prog.impls {
        for m in &im.methods {
            methods
                .entry((im.type_name.clone(), m.name.clone()))
                .or_default()
                .push(m);
            if let Some(trait_name) = &im.trait_name {
                trait_methods.insert(
                    (trait_name.clone(), im.type_name.clone(), m.name.clone()),
                    m,
                );
            }
        }
    }
    for tr in &prog.traits {
        for m in &tr.methods {
            if m.body.is_some() {
                methods
                    .entry(("*".to_string(), m.name.clone()))
                    .or_default()
                    .push(m);
            }
        }
    }
    let mut interp = Interp {
        prog,
        fns,
        methods,
        trait_methods,
        scopes: vec![HashMap::new()],
        stdout: String::new(),
        steps: 0,
        max_steps,
        depth: 0,
        defers: Vec::new(),
        pending: None,
        env: crate::stdrt::EnvModel::new(),
        raw: crate::stdrt::RawMem::new(),
        threads: Vec::new(),
        tls: HashMap::new(),
        owner_stack: vec![1],
        next_owner: 2,
        channels: HashMap::new(),
        children: HashMap::new(),
        dir_readers: HashMap::new(),
        file_readers: HashMap::new(),
        file_maps: HashMap::new(),
        ws_clients: HashMap::new(),
        next_handle: 1,
        fn_addrs: HashMap::new(),
        vec_data_ids: HashMap::new(),
        vec_data_free: Vec::new(),
        vec_data_alloc: Vec::new(),
        next_data_id: 1,
        tasks: Vec::new(),
        ready_queue: VecDeque::new(),
        current_tasks: Vec::new(),
        awaiting: HashMap::new(),
        detached_tasks: Vec::new(),
        detached_selects: Vec::new(),
        next_select_id: 0,
        ptr_parents: HashMap::new(),
        ptr_cells: HashMap::new(),
    };
    // consts
    for (name, _, value) in &prog.consts {
        match interp.eval(value) {
            Ok(v) => interp.declare(name, v),
            Err(msg) => {
                return RunResult {
                    exit_code: 101,
                    stdout: interp.stdout,
                    trap: Some(msg),
                }
            }
        }
    }
    let main = match interp.fns.get("main").copied() {
        Some(m) => m,
        None => {
            return RunResult {
                exit_code: 101,
                stdout: interp.stdout,
                trap: Some("no main/mul/মূল function".to_string()),
            }
        }
    };
    match interp.call_fn(main, Vec::new(), None) {
        Ok(v) => RunResult {
            exit_code: main_exit_code(&v),
            stdout: interp.stdout,
            trap: None,
        },
        Err(msg) => match msg.strip_prefix(EXIT_MARKER) {
            Some(code) => RunResult {
                exit_code: code.parse().unwrap_or(0),
                stdout: interp.stdout,
                trap: None,
            },
            None => RunResult {
                exit_code: 101,
                stdout: interp.stdout,
                trap: Some(msg),
            },
        },
    }
}

/// Internal unwind marker for process_exit / syscall exit_group;
/// carries the exit code, never surfaces as a trap.
pub const EXIT_MARKER: &str = "\u{0}pirbaba-exit:";

/// Exit code of a main return value: i64 as-is; `Ok(v)`/`Some(v)`
/// unwrap to v (main_result suite case); `Err(_)`/`None` exit 1
/// (assumption, undocumented in the product — see STD_FIDELITY).
pub fn main_exit_code(v: &Value) -> i64 {
    match v {
        Value::Enum(_, variant, payload) => match (variant.as_str(), payload) {
            ("Ok", Some(p)) | ("Some", Some(p)) => p.as_int(),
            ("Err", _) | ("None", _) => 1,
            _ => v.as_int(),
        },
        _ => v.as_int(),
    }
}

impl<'a> Interp<'a> {
    fn step(&mut self) -> Result<(), String> {
        self.steps += 1;
        if self.steps > self.max_steps {
            return Err("step limit exceeded (possible infinite loop)".to_string());
        }
        Ok(())
    }

    fn declare(&mut self, name: &str, value: Value) {
        if let Some(scope) = self.scopes.last_mut() {
            scope.insert(name.to_string(), Rc::new(RefCell::new(value)));
        }
    }

    fn declare_cell(&mut self, name: &str, cell: Cell) {
        if let Some(scope) = self.scopes.last_mut() {
            scope.insert(name.to_string(), cell);
        }
    }

    fn lookup_cell(&self, name: &str) -> Option<Cell> {
        self.scopes.iter().rev().find_map(|s| s.get(name).cloned())
    }

    /// Zero value of a type, for fallthrough returns. None for
    /// unit/unknown/reference shapes with no zero model.
    fn zero_value(&self, ty: &Type, depth: usize) -> Option<Value> {
        if depth > 32 {
            return None;
        }
        Some(match ty {
            Type::Named(name, _) => match name.as_str() {
                "i64" | "i8" | "i16" | "i32" | "u8" | "u16" | "u32" | "u64" | "usize" | "isize" => {
                    Value::Int(0)
                }
                "f64" | "f32" => Value::Float(0.0),
                "bool" => Value::Bool(false),
                "char" => Value::Char('\0'),
                "str" | "String" => Value::Str(Vec::new()),
                _ => {
                    if let Some(st) = self.prog.structs.iter().find(|s| &s.name == name) {
                        let fields = st
                            .fields
                            .iter()
                            .map(|(fname, fty, _)| {
                                (
                                    fname.clone(),
                                    Rc::new(RefCell::new(
                                        self.zero_value(fty, depth + 1).unwrap_or(Value::Unit),
                                    )),
                                )
                            })
                            .collect();
                        Value::Struct(name.clone(), fields)
                    } else if let Some(en) = self.prog.enums.iter().find(|e| &e.name == name) {
                        let (variant, payload) = en.variants.first()?;
                        Value::Enum(
                            name.clone(),
                            variant.clone(),
                            payload.as_ref().map(|pty| {
                                Box::new(self.zero_value(pty, depth + 1).unwrap_or(Value::Unit))
                            }),
                        )
                    } else if let Some((_, target)) =
                        self.prog.aliases.iter().find(|(n, _)| n == name)
                    {
                        return self.zero_value(&target.clone(), depth + 1);
                    } else {
                        return None;
                    }
                }
            },
            Type::Array(inner, len) => Value::Array(
                (0..len.unwrap_or(0).max(0))
                    .map(|_| {
                        Rc::new(RefCell::new(
                            self.zero_value(inner, depth + 1).unwrap_or(Value::Unit),
                        ))
                    })
                    .collect(),
            ),
            Type::Tuple(elems) => Value::Tuple(
                elems
                    .iter()
                    .map(|t| self.zero_value(t, depth + 1).unwrap_or(Value::Unit))
                    .collect(),
            ),
            Type::Ref(inner, _) => {
                Value::Ref(Rc::new(RefCell::new(self.zero_value(inner, depth + 1)?)))
            }
            Type::Unit
            | Type::Unknown
            | Type::Dyn(_)
            | Type::Slice(..)
            | Type::Fn(..)
            | Type::Ptr(..) => return None,
        })
    }

    /// Dyn coercion at a typed boundary (let/assignment/argument/
    /// return): wrap a concrete `&T`/`&mut T` (or rewrap an existing
    /// dyn value for a supertrait) as `&dyn Trait`.
    fn coerce_value(&self, value: Value, ty: &Type) -> Value {
        self.coerce_value_depth(value, ty, 0)
    }

    fn coerce_value_depth(&self, value: Value, ty: &Type, depth: usize) -> Value {
        if depth > 32 {
            return value;
        }
        match ty {
            Type::Ref(inner, mutable) => match &**inner {
                Type::Dyn(trait_name) => match value {
                    Value::Dyn { cell, .. } => Value::Dyn {
                        trait_name: trait_name.clone(),
                        cell: unwrap_dyn_cell(&cell),
                        mutable: *mutable,
                    },
                    Value::Ref(cell) => Value::Dyn {
                        trait_name: trait_name.clone(),
                        cell: unwrap_dyn_cell(&cell),
                        mutable: *mutable,
                    },
                    other => other,
                },
                _ => value,
            },
            Type::Named(name, args) if args.is_empty() => {
                if let Some(truncated) = truncate_sized(name, value.as_int()) {
                    return Value::Int(truncated);
                }
                if let Some((_, target)) = self.prog.aliases.iter().find(|(n, _)| n == name) {
                    let target = target.clone();
                    return self.coerce_value_depth(value, &target, depth + 1);
                }
                value
            }
            _ => value,
        }
    }

    fn coerce_args(&self, params: &[Param], args: Vec<Value>) -> Vec<Value> {
        let expected: Vec<&Param> = params.iter().filter(|p| !p.is_self).collect();
        args.into_iter()
            .enumerate()
            .map(|(i, v)| match expected.get(i) {
                Some(p) => self.coerce_value(v, &p.ty),
                None => v,
            })
            .collect()
    }

    fn call_fn(
        &mut self,
        f: &'a FnDecl,
        args: Vec<Value>,
        receiver: Option<Cell>,
    ) -> Result<Value, String> {
        if self.depth >= MAX_DEPTH {
            return Err("call depth limit exceeded (stack overflow guard)".to_string());
        }
        let body = match &f.body {
            Some(b) => b.clone(),
            None => return Err(format!("function `{}` has no body", f.name)),
        };
        self.depth += 1;
        let saved_scopes = std::mem::replace(&mut self.scopes, vec![HashMap::new()]);
        // consts stay visible
        for (name, _, _) in &self.prog.consts {
            if let Some(cell) = saved_scopes.iter().rev().find_map(|s| s.get(name).cloned()) {
                self.declare_cell(name, cell);
            }
        }
        self.defers.push(Vec::new());
        let mut arg_iter = args.into_iter();
        for p in &f.params {
            if p.is_self {
                if let Some(cell) = &receiver {
                    match p.self_ref {
                        Some(_) => self.declare("self", Value::Ref(cell.clone())),
                        None => {
                            let v = cell.borrow().clone();
                            self.declare("self", v);
                        }
                    }
                }
            } else {
                let v = arg_iter.next().unwrap_or(Value::Unit);
                self.declare(&p.name, v);
                if self.droppable_type(&p.ty, 0) {
                    if let Some(cell) = self.lookup_cell(&p.name) {
                        self.register_drop(cell);
                    }
                }
            }
        }
        let flow = self.exec_block(&body);
        let deferred = self.defers.pop().unwrap_or_default();
        let mut result = match flow {
            Flow::Return(v) => Ok(v),
            Flow::Normal => Ok(Value::Unit),
            Flow::Break | Flow::Continue => Ok(Value::Unit),
            Flow::Trap(msg) => Err(msg),
        };
        if let Some(msg) = self.run_cleanups(deferred) {
            if result.is_ok() {
                result = Err(msg);
            }
        }
        self.scopes = saved_scopes;
        self.depth -= 1;
        result.map(|v| {
            // Fallthrough / bare return in a non-unit fn yields the
            // zero value of the return type (assembly sret buffer
            // is zero-initialised; struct_return maybe()).
            let v = if matches!(v, Value::Unit) {
                self.zero_value(&f.ret, 0).unwrap_or(v)
            } else {
                v
            };
            self.coerce_value(v, &f.ret)
        })
    }

    fn run_cleanups(&mut self, frame: Vec<Cleanup>) -> Option<String> {
        let mut first_err = None;
        for cleanup in frame.iter().rev() {
            let result = match cleanup {
                Cleanup::Defer(expr) => self.eval(expr).map(|_| ()),
                Cleanup::Drop(cell) => self.drop_cell(cell, 0),
            };
            if let Err(msg) = result {
                if first_err.is_none() {
                    first_err = Some(msg);
                }
            }
        }
        first_err
    }

    fn droppable_type(&self, ty: &Type, depth: usize) -> bool {
        if depth > 16 {
            return false;
        }
        match ty {
            Type::Named(name, args) => {
                if matches!(name.as_str(), "Vec" | "String" | "Map" | "Box")
                    || self
                        .prog
                        .impls
                        .iter()
                        .any(|im| im.trait_name.as_deref() == Some("Drop") && &im.type_name == name)
                {
                    return true;
                }
                if args.iter().any(|a| self.droppable_type(a, depth + 1)) {
                    return true;
                }
                if let Some(st) = self.prog.structs.iter().find(|st| &st.name == name) {
                    return st
                        .fields
                        .iter()
                        .any(|(_, fty, _)| self.droppable_type(fty, depth + 1));
                }
                if let Some(en) = self.prog.enums.iter().find(|en| &en.name == name) {
                    return en.variants.iter().any(|(_, payload)| {
                        payload
                            .as_ref()
                            .is_some_and(|pty| self.droppable_type(pty, depth + 1))
                    });
                }
                false
            }
            Type::Array(elem, _) => self.droppable_type(elem, depth + 1),
            Type::Tuple(elems) => elems.iter().any(|e| self.droppable_type(e, depth + 1)),
            _ => false,
        }
    }

    /// Runtime droppability of a value (for moves/overwrites
    /// where the declared type is not at hand).
    fn value_droppable(&self, v: &Value) -> bool {
        match v {
            Value::Struct(name, fields) => {
                self.prog
                    .impls
                    .iter()
                    .any(|im| im.trait_name.as_deref() == Some("Drop") && &im.type_name == name)
                    || fields
                        .iter()
                        .any(|(_, c)| self.value_droppable(&c.borrow().clone()))
            }
            Value::Enum(_, _, payload) => payload.as_ref().is_some_and(|p| self.value_droppable(p)),
            Value::Array(_) | Value::Map(_) | Value::Boxed(_) => true,
            Value::Tuple(elems) => elems.iter().any(|e| self.value_droppable(e)),
            _ => false,
        }
    }

    fn register_drop(&mut self, cell: Cell) {
        if let Some(frame) = self.defers.last_mut() {
            frame.push(Cleanup::Drop(cell));
        }
    }

    /// Drop the owned value in `cell` (Drop impl, then
    /// fields/elements/payload); clear it so a second drop is a
    /// no-op. Mirrors IR `DropValue`.
    fn drop_cell(&mut self, cell: &Cell, depth: usize) -> Result<(), String> {
        if depth > 64 {
            return Ok(());
        }
        let value = cell.borrow().clone();
        if matches!(value, Value::Unit) {
            return Ok(());
        }
        *cell.borrow_mut() = Value::Unit;
        self.drop_value(value, Some(cell), depth)
    }

    fn drop_value(
        &mut self,
        value: Value,
        cell: Option<&Cell>,
        depth: usize,
    ) -> Result<(), String> {
        if depth > 64 {
            return Ok(());
        }
        match value {
            Value::Struct(name, fields) => {
                let method = self
                    .methods
                    .get(&(name.clone(), "drop".to_string()))
                    .and_then(|c| c.first().copied());
                if let (Some(m), Some(cell)) = (method, cell) {
                    *cell.borrow_mut() = Value::Struct(name.clone(), fields.clone());
                    let result = self.call_fn(m, Vec::new(), Some(cell.clone()));
                    *cell.borrow_mut() = Value::Unit;
                    result?;
                }
                for (_, field_cell) in &fields {
                    self.drop_cell(field_cell, depth + 1)?;
                }
                Ok(())
            }
            Value::Enum(_, _, Some(payload)) => self.drop_value(*payload, None, depth + 1),
            Value::Enum(_, _, None) => Ok(()),
            Value::Array(elems) => {
                for elem in &elems {
                    self.drop_cell(elem, depth + 1)?;
                }
                if let Some(cell) = cell {
                    let key = Rc::as_ptr(cell) as usize;
                    if let Some(id) = self.vec_data_ids.remove(&key) {
                        self.vec_data_free.push(id);
                    }
                }
                Ok(())
            }
            Value::Map(entries) => {
                for (_, val_cell) in &entries {
                    self.drop_cell(val_cell, depth + 1)?;
                }
                Ok(())
            }
            Value::Tuple(elems) => {
                for elem in elems {
                    self.drop_value(elem, None, depth + 1)?;
                }
                Ok(())
            }
            Value::Task(_) | Value::Future(_) => {
                self.cancel_on_drop(&value, &[], &[]);
                Ok(())
            }
            _ => Ok(()),
        }
    }

    /// Clear a moved-from named variable (droppable values only).
    fn clear_move_name(&mut self, expr: &Expr) {
        if let Expr::Name(name) = expr {
            if let Some(cell) = self.lookup_cell(name) {
                let v = cell.borrow().clone();
                if self.value_droppable(&v) {
                    *cell.borrow_mut() = Value::Unit;
                }
            }
        }
    }

    fn exec_block(&mut self, stmts: &[Stmt]) -> Flow {
        self.scopes.push(HashMap::new());
        self.defers.push(Vec::new());
        let mut flow = Flow::Normal;
        for stmt in stmts {
            flow = self.exec_stmt(stmt);
            if !matches!(flow, Flow::Normal) {
                break;
            }
        }
        let deferred = self.defers.pop().unwrap_or_default();
        if let Some(msg) = self.run_cleanups(deferred) {
            if matches!(flow, Flow::Normal) {
                flow = Flow::Trap(msg);
            }
        }
        // Dropping a Future/Task let-local cancels it deeply, unless
        // it was moved out (returned, or aliased in an outer scope)
        // or detached with forget().
        let protected: Vec<Value> = match &flow {
            Flow::Return(v) => vec![v.clone()],
            _ => Vec::new(),
        };
        self.drop_cancel_scope(&protected);
        self.scopes.pop();
        flow
    }

    fn drop_cancel_scope(&mut self, protected: &[Value]) {
        let mut protected_ids: Vec<usize> = Vec::new();
        let mut protected_selects: Vec<u64> = Vec::new();
        for v in protected {
            collect_future_ids(v, &mut protected_ids, &mut protected_selects);
        }
        let scope_len = self.scopes.len();
        for scope in self.scopes.iter().take(scope_len.saturating_sub(1)) {
            for cell in scope.values() {
                let v = cell.borrow().clone();
                collect_future_ids(&v, &mut protected_ids, &mut protected_selects);
            }
        }
        let dropped: Vec<Value> = match self.scopes.last() {
            Some(scope) => scope.values().map(|c| c.borrow().clone()).collect(),
            None => Vec::new(),
        };
        for v in dropped {
            self.cancel_on_drop(&v, &protected_ids, &protected_selects);
        }
    }

    fn cancel_on_drop(
        &mut self,
        value: &Value,
        protected_ids: &[usize],
        protected_selects: &[u64],
    ) {
        match value {
            Value::Task(id) => {
                if !protected_ids.contains(id) && !self.detached_tasks.contains(id) {
                    self.cancel_task_id(*id);
                }
            }
            Value::Future(kind) => {
                if let FutureKind::Select(id, arms) = &**kind {
                    if !protected_selects.contains(id) && !self.detached_selects.contains(id) {
                        for arm in arms.clone() {
                            self.cancel_future_value(arm);
                        }
                    }
                }
                // A plain async future that was never driven simply
                // never runs; there is nothing to cancel yet.
            }
            _ => {}
        }
    }

    fn exec_stmt(&mut self, stmt: &Stmt) -> Flow {
        let flow = self.exec_stmt_inner(stmt);
        if matches!(flow, Flow::Normal) {
            if let Some(pending) = self.pending.take() {
                return pending;
            }
        }
        flow
    }

    fn exec_stmt_inner(&mut self, stmt: &Stmt) -> Flow {
        if let Err(msg) = self.step() {
            return Flow::Trap(msg);
        }
        match stmt {
            Stmt::Let { pat, ty, init, .. } => {
                let value = match init {
                    Some(e) => match self.eval(e) {
                        Ok(v) => v,
                        Err(msg) => return Flow::Trap(msg),
                    },
                    None => Value::Unit,
                };
                let value = match ty {
                    Some(t) => self.coerce_value(value, t),
                    None => value,
                };
                // Shadowing a Task/select local in the same scope
                // drops the old value: cancel it unless it is the
                // same handle being rebound.
                if let Pattern::Binding(name, _) = pat {
                    let old = self
                        .scopes
                        .last()
                        .and_then(|s| s.get(name))
                        .map(|c| c.borrow().clone());
                    if let Some(old) = old {
                        if !same_future_handle(&old, &value) {
                            self.cancel_on_drop(&old, &[], &[]);
                        }
                    }
                }
                let bound = self.bind_pattern(pat, value);
                if let Some(t) = ty {
                    if self.droppable_type(t, 0) {
                        for cell in bound {
                            self.register_drop(cell);
                        }
                    }
                }
                if let Some(e) = init {
                    self.clear_move_name(e);
                }
                Flow::Normal
            }
            Stmt::Assign {
                target, op, value, ..
            } => {
                let v = match self.eval(value) {
                    Ok(v) => v,
                    Err(msg) => return Flow::Trap(msg),
                };
                let v = if op == "=" {
                    v
                } else {
                    let cur = match self.eval(target) {
                        Ok(c) => c,
                        Err(msg) => return Flow::Trap(msg),
                    };
                    let binop = &op[..1];
                    match self.arith(binop, &cur, &v) {
                        Ok(r) => r,
                        Err(msg) => return Flow::Trap(msg),
                    }
                };
                match self.assign(target, v) {
                    Ok(()) => {
                        if op == "=" {
                            self.clear_move_name(value);
                        }
                        Flow::Normal
                    }
                    Err(msg) => Flow::Trap(msg),
                }
            }
            Stmt::Expr(e) => match self.eval(e) {
                Ok(_) => Flow::Normal,
                Err(msg) => Flow::Trap(msg),
            },
            Stmt::Return(value, _) => {
                let v = match value {
                    Some(e) => match self.eval(e) {
                        Ok(v) => v,
                        Err(msg) => return Flow::Trap(msg),
                    },
                    None => Value::Unit,
                };
                if let Some(e) = value {
                    self.clear_move_name(e);
                }
                Flow::Return(v)
            }
            Stmt::Break => Flow::Break,
            Stmt::Continue => Flow::Continue,
            Stmt::Defer(e) => {
                if let Some(top) = self.defers.last_mut() {
                    top.push(Cleanup::Defer(e.clone()));
                }
                Flow::Normal
            }
            Stmt::Block(stmts) => self.exec_block(stmts),
        }
    }

    fn bind_pattern(&mut self, pat: &Pattern, value: Value) -> Vec<Cell> {
        let mut cells = Vec::new();
        match pat {
            Pattern::Wildcard | Pattern::Literal(_) => {}
            Pattern::Binding(name, _) => {
                self.declare(name, value);
                if let Some(cell) = self.lookup_cell(name) {
                    cells.push(cell);
                }
            }
            Pattern::Ctor(_, subs) => {
                let payload = match &value {
                    Value::Enum(_, _, Some(p)) => (**p).clone(),
                    _ => Value::Unit,
                };
                for sub in subs {
                    cells.extend(self.bind_pattern(sub, payload.clone()));
                }
            }
            Pattern::Tuple(subs) => {
                let elems = match &value {
                    Value::Tuple(es) => es.clone(),
                    _ => vec![Value::Unit; subs.len()],
                };
                for (sub, v) in subs.iter().zip(elems) {
                    cells.extend(self.bind_pattern(sub, v));
                }
            }
        }
        cells
    }

    fn assign(&mut self, target: &Expr, value: Value) -> Result<(), String> {
        match target {
            Expr::Name(name) => {
                if let Some(cell) = self.lookup_cell(name) {
                    // write through &mut holder (CL27 bare assignment)
                    let is_ref = matches!(&*cell.borrow(), Value::Ref(_));
                    if is_ref {
                        if let Value::Ref(inner) = &*cell.borrow() {
                            *inner.borrow_mut() = value;
                            return Ok(());
                        }
                    }
                    let old = cell.borrow().clone();
                    if self.value_droppable(&old) {
                        self.drop_cell(&cell.clone(), 0)?;
                    }
                    // Assignment to a &dyn variable coerces the new
                    // concrete reference to the same trait object.
                    let value = match (&old, &value) {
                        (
                            Value::Dyn {
                                trait_name,
                                mutable,
                                ..
                            },
                            Value::Ref(new_cell),
                        ) => Value::Dyn {
                            trait_name: trait_name.clone(),
                            cell: unwrap_dyn_cell(new_cell),
                            mutable: *mutable,
                        },
                        _ => value,
                    };
                    // Overwriting a Task/select local drops it.
                    if !same_future_handle(&old, &value) {
                        self.cancel_on_drop(&old, &[], &[]);
                    }
                    *cell.borrow_mut() = value;
                    Ok(())
                } else {
                    Err(format!("assignment to unknown name `{name}`"))
                }
            }
            Expr::Unary(op, inner) if op == "*" => {
                let v = self.eval(inner)?;
                match v {
                    Value::Ref(cell) => {
                        *cell.borrow_mut() = value;
                        Ok(())
                    }
                    _ => Err("dereference assignment through non-reference".to_string()),
                }
            }
            Expr::Field(base, field) => {
                let cell = self.place_cell(base)?;
                let mut borrowed = cell.borrow_mut();
                match &mut *borrowed {
                    Value::Struct(_, fields) => {
                        if let Some((_, fcell)) = fields.iter().find(|(n, _)| n == field) {
                            let fcell = fcell.clone();
                            drop(borrowed);
                            if self.value_droppable(&fcell.borrow().clone()) {
                                self.drop_cell(&fcell, 0)?;
                            }
                            *fcell.borrow_mut() = value;
                            Ok(())
                        } else {
                            Err(format!("no field `{field}`"))
                        }
                    }
                    Value::Ref(inner) => {
                        let inner = inner.clone();
                        drop(borrowed);
                        let mut b2 = inner.borrow_mut();
                        match &mut *b2 {
                            Value::Struct(_, fields) => {
                                if let Some((_, fcell)) = fields.iter().find(|(n, _)| n == field) {
                                    let fcell = fcell.clone();
                                    drop(b2);
                                    if self.value_droppable(&fcell.borrow().clone()) {
                                        self.drop_cell(&fcell, 0)?;
                                    }
                                    *fcell.borrow_mut() = value;
                                    Ok(())
                                } else {
                                    Err(format!("no field `{field}`"))
                                }
                            }
                            _ => Err("field assignment on non-struct".to_string()),
                        }
                    }
                    _ => Err("field assignment on non-struct".to_string()),
                }
            }
            Expr::Index(base, idx) => {
                let i = self.eval(idx)?.as_int();
                let cell = self.place_cell(base)?;
                let borrowed = cell.borrow();
                match &*borrowed {
                    Value::Array(elems) => {
                        if i < 0 || i as usize >= elems.len() {
                            return Err(format!("index {i} out of bounds"));
                        }
                        *elems[i as usize].borrow_mut() = value;
                        Ok(())
                    }
                    Value::Ref(inner) => {
                        let inner = inner.clone();
                        drop(borrowed);
                        let b2 = inner.borrow();
                        match &*b2 {
                            Value::Array(elems) => {
                                if i < 0 || i as usize >= elems.len() {
                                    return Err(format!("index {i} out of bounds"));
                                }
                                *elems[i as usize].borrow_mut() = value;
                                Ok(())
                            }
                            _ => Err("index assignment on non-array".to_string()),
                        }
                    }
                    _ => Err("index assignment on non-array".to_string()),
                }
            }
            _ => Err("invalid assignment target".to_string()),
        }
    }

    /// Cell for a place expression (variable, field, index, deref).
    fn ptr_addr(&mut self, cell: &Cell) -> i64 {
        let addr = Rc::as_ptr(cell) as i64;
        self.ptr_cells.insert(addr, cell.clone());
        addr
    }

    fn register_ptr_parent(&mut self, siblings: &[Cell], index: usize) {
        if let Some(cell) = siblings.get(index) {
            let addr = Rc::as_ptr(cell) as i64;
            self.ptr_parents.insert(addr, (siblings.to_vec(), index));
            self.ptr_cells.insert(addr, cell.clone());
        }
    }

    fn ptr_binary(&mut self, op: &str, lhs: &Value, rhs: &Value) -> Option<Result<Value, String>> {
        match (lhs, rhs) {
            (Value::Ref(cell), Value::Int(n)) if op == "+" || op == "-" => {
                let addr = Rc::as_ptr(cell) as i64;
                let delta = if op == "+" { *n } else { -*n };
                match self.ptr_parents.get(&addr).cloned() {
                    Some((siblings, index)) => {
                        let next = index as i64 + delta;
                        if next < 0 || next as usize >= siblings.len() {
                            Some(Err("pointer arithmetic out of bounds trap".to_string()))
                        } else {
                            self.register_ptr_parent(&siblings, next as usize);
                            Some(Ok(Value::Ref(siblings[next as usize].clone())))
                        }
                    }
                    None => Some(Err(
                        "pointer arithmetic on non-field pointer trap".to_string()
                    )),
                }
            }
            (Value::Ref(a), Value::Ref(b)) if op == "-" => {
                let (aa, bb) = (Rc::as_ptr(a) as i64, Rc::as_ptr(b) as i64);
                match (
                    self.ptr_parents.get(&aa).cloned(),
                    self.ptr_parents.get(&bb).cloned(),
                ) {
                    (Some((sa, ia)), Some((sb, ib)))
                        if !sa.is_empty() && !sb.is_empty() && Rc::ptr_eq(&sa[0], &sb[0]) =>
                    {
                        Some(Ok(Value::Int(ia as i64 - ib as i64)))
                    }
                    _ => Some(Ok(Value::Int((aa - bb) / 8))),
                }
            }
            _ if matches!(op, "==" | "!=" | "<" | "<=" | ">" | ">=")
                && (matches!(lhs, Value::Ref(_)) || matches!(rhs, Value::Ref(_))) =>
            {
                let addr_of = |exec: &mut Self, v: &Value| -> Option<i64> {
                    match v {
                        Value::Ref(cell) => Some(exec.ptr_addr(cell)),
                        Value::Int(0) => Some(0),
                        _ => None,
                    }
                };
                let a = addr_of(self, lhs)?;
                let b = addr_of(self, rhs)?;
                let ord = match (
                    self.ptr_parents.get(&a).cloned(),
                    self.ptr_parents.get(&b).cloned(),
                ) {
                    (Some((sa, ia)), Some((sb, ib)))
                        if !sa.is_empty() && !sb.is_empty() && Rc::ptr_eq(&sa[0], &sb[0]) =>
                    {
                        ia.cmp(&ib)
                    }
                    _ => a.cmp(&b),
                };
                Some(Ok(Value::Bool(match op {
                    "==" => ord == std::cmp::Ordering::Equal,
                    "!=" => ord != std::cmp::Ordering::Equal,
                    "<" => ord == std::cmp::Ordering::Less,
                    "<=" => ord != std::cmp::Ordering::Greater,
                    ">" => ord == std::cmp::Ordering::Greater,
                    _ => ord != std::cmp::Ordering::Less,
                })))
            }
            _ => None,
        }
    }

    fn place_cell(&mut self, e: &Expr) -> Result<Cell, String> {
        match e {
            Expr::Name(name) => self
                .lookup_cell(name)
                .ok_or_else(|| format!("unknown name `{name}`")),
            Expr::Field(base, field) => {
                let cell = self.place_cell(base)?;
                let borrowed = cell.borrow();
                match &*borrowed {
                    Value::Struct(_, fields) => {
                        let siblings: Vec<Cell> = fields.iter().map(|(_, c)| c.clone()).collect();
                        let index = fields.iter().position(|(n, _)| n == field);
                        drop(borrowed);
                        match index {
                            Some(index) => {
                                self.register_ptr_parent(&siblings, index);
                                Ok(siblings[index].clone())
                            }
                            None => Err(format!("no field `{field}`")),
                        }
                    }
                    Value::Ref(inner) => {
                        let inner = inner.clone();
                        drop(borrowed);
                        let found = {
                            let b2 = inner.borrow();
                            match &*b2 {
                                Value::Struct(_, fields) => {
                                    let siblings: Vec<Cell> =
                                        fields.iter().map(|(_, c)| c.clone()).collect();
                                    fields
                                        .iter()
                                        .position(|(n, _)| n == field)
                                        .map(|index| (siblings, index))
                                }
                                _ => None,
                            }
                        };
                        match found {
                            Some((siblings, index)) => {
                                self.register_ptr_parent(&siblings, index);
                                Ok(siblings[index].clone())
                            }
                            None => Err("field access on non-struct".to_string()),
                        }
                    }
                    Value::Tuple(elems) => {
                        let idx: usize = field.parse().map_err(|_| "bad tuple lane".to_string())?;
                        elems
                            .get(idx)
                            .map(|v| Rc::new(RefCell::new(v.clone())))
                            .ok_or_else(|| "tuple lane out of range".to_string())
                    }
                    _ => Err("field access on non-struct".to_string()),
                }
            }
            Expr::Index(base, idx) => {
                let i = self.eval(idx)?.as_int();
                let cell = self.place_cell(base)?;
                let borrowed = cell.borrow();
                match &*borrowed {
                    Value::Array(elems) => {
                        if i < 0 || i as usize >= elems.len() {
                            Err(format!("index {i} out of bounds"))
                        } else {
                            let elems = elems.clone();
                            drop(borrowed);
                            self.register_ptr_parent(&elems, i as usize);
                            Ok(elems[i as usize].clone())
                        }
                    }
                    Value::Ref(inner) => {
                        let inner = inner.clone();
                        drop(borrowed);
                        let found = {
                            let b2 = inner.borrow();
                            match &*b2 {
                                Value::Array(elems) if i >= 0 && (i as usize) < elems.len() => {
                                    Some(elems.clone())
                                }
                                _ => None,
                            }
                        };
                        match found {
                            Some(elems) => {
                                self.register_ptr_parent(&elems, i as usize);
                                Ok(elems[i as usize].clone())
                            }
                            None => Err("index on non-array".to_string()),
                        }
                    }
                    _ => Err("index on non-array".to_string()),
                }
            }
            Expr::Unary(op, inner) if op == "*" => {
                let v = self.eval(inner)?;
                match v {
                    Value::Ref(cell) => Ok(cell),
                    _ => Err("dereference of non-reference".to_string()),
                }
            }
            _ => {
                let v = self.eval(e)?;
                Ok(Rc::new(RefCell::new(v)))
            }
        }
    }

    fn arith(&mut self, op: &str, l: &Value, r: &Value) -> Result<Value, String> {
        let l = deref(l);
        let r = deref(r);
        if matches!(l, Value::Float(_)) || matches!(r, Value::Float(_)) {
            let (a, b) = (l.as_float(), r.as_float());
            return Ok(Value::Float(match op {
                "+" => a + b,
                "-" => a - b,
                "*" => a * b,
                "/" => a / b,
                _ => return Err(format!("operator {op} not supported on f64")),
            }));
        }
        let (a, b) = (l.as_int(), r.as_int());
        let v = match op {
            "+" => a
                .checked_add(b)
                .ok_or_else(|| "arithmetic overflow trap".to_string())?,
            "-" => a
                .checked_sub(b)
                .ok_or_else(|| "arithmetic overflow trap".to_string())?,
            "*" => a
                .checked_mul(b)
                .ok_or_else(|| "arithmetic overflow trap".to_string())?,
            "/" => {
                if b == 0 {
                    return Err("division by zero trap".to_string());
                }
                a.checked_div(b)
                    .ok_or_else(|| "arithmetic overflow trap".to_string())?
            }
            "%" => {
                if b == 0 {
                    return Err("division by zero trap".to_string());
                }
                a.checked_rem(b)
                    .ok_or_else(|| "arithmetic overflow trap".to_string())?
            }
            "&" => a & b,
            "|" => a | b,
            "^" => a ^ b,
            "<<" => {
                if !(0..64).contains(&b) {
                    return Err("shift amount trap".to_string());
                }
                a << b
            }
            ">>" => {
                if !(0..64).contains(&b) {
                    return Err("shift amount trap".to_string());
                }
                a >> b
            }
            _ => return Err(format!("unknown operator {op}")),
        };
        Ok(Value::Int(v))
    }

    pub fn eval(&mut self, e: &Expr) -> Result<Value, String> {
        self.step()?;
        match e {
            Expr::Int(v) => Ok(Value::Int(*v)),
            Expr::Float(v) => Ok(Value::Float(*v)),
            Expr::Bool(b) => Ok(Value::Bool(*b)),
            Expr::Str(s) => Ok(Value::Str(s.clone())),
            Expr::Char(c) => Ok(Value::Char(*c)),
            Expr::Unit => Ok(Value::Unit),
            Expr::Name(name) => {
                if let Some(cell) = self.lookup_cell(name) {
                    let value = cell.borrow().clone();
                    Ok(value)
                } else if name == "None" {
                    Ok(Value::Enum("Option".to_string(), "None".to_string(), None))
                } else if let Some(f) = self.fns.get(name) {
                    if f.is_async {
                        Err(format!(
                            "async fn `{name}` cannot be used as a value; call it to get a Future"
                        ))
                    } else {
                        Ok(Value::FnRef(name.clone()))
                    }
                } else {
                    Err(format!("unknown name `{name}`"))
                }
            }
            Expr::Path(parts) => {
                // Namespace alias `h::name` -> spliced global `name`.
                if parts.len() >= 2
                    && self
                        .prog
                        .namespace_aliases
                        .iter()
                        .any(|(alias, _)| alias == &parts[0])
                {
                    if parts.len() == 2 {
                        return self.eval(&Expr::Name(parts[1].clone()));
                    }
                    return self.eval(&Expr::Path(parts[1..].to_vec()));
                }
                if parts.len() == 2 {
                    // Enum::Variant without payload
                    return Ok(Value::Enum(parts[0].clone(), parts[1].clone(), None));
                }
                Err(format!("unknown path {}", parts.join("::")))
            }
            Expr::Ref(target, _) => {
                let cell = self.place_cell(target)?;
                Ok(Value::Ref(cell))
            }
            Expr::Unary(op, x) => {
                if op == "await" {
                    let v = self.eval(x)?;
                    let result = self.drive_value(v)?;
                    self.check_cancelled()?;
                    return Ok(result);
                }
                let v = self.eval(x)?;
                match op.as_str() {
                    "-" => {
                        let v = deref(&v);
                        match v {
                            Value::Float(f) => Ok(Value::Float(-f)),
                            _ => Ok(Value::Int(
                                v.as_int()
                                    .checked_neg()
                                    .ok_or_else(|| "arithmetic overflow trap".to_string())?,
                            )),
                        }
                    }
                    "!" => Ok(Value::Bool(!v.truthy())),
                    "*" => match v {
                        Value::Ref(cell) => Ok(cell.borrow().clone()),
                        Value::Dyn { cell, .. } => Ok(cell.borrow().clone()),
                        other => Ok(other),
                    },
                    _ => Err(format!("unknown unary operator {op}")),
                }
            }
            Expr::Binary(op, l, r) => {
                match op.as_str() {
                    "&&" => {
                        let lv = self.eval(l)?;
                        if !lv.truthy() {
                            return Ok(Value::Bool(false));
                        }
                        return Ok(Value::Bool(self.eval(r)?.truthy()));
                    }
                    "||" => {
                        let lv = self.eval(l)?;
                        if lv.truthy() {
                            return Ok(Value::Bool(true));
                        }
                        return Ok(Value::Bool(self.eval(r)?.truthy()));
                    }
                    _ => {}
                }
                let lv = self.eval(l)?;
                let rv = self.eval(r)?;
                if let Some(result) = self.ptr_binary(op, &lv, &rv) {
                    return result;
                }
                match op.as_str() {
                    "==" | "!=" | "<" | "<=" | ">" | ">=" => {
                        let ord = compare(&lv, &rv);
                        Ok(Value::Bool(match op.as_str() {
                            "==" => ord == 0,
                            "!=" => ord != 0,
                            "<" => ord == -1,
                            "<=" => ord == -1 || ord == 0,
                            ">" => ord == 1,
                            _ => ord == 1 || ord == 0,
                        }))
                    }
                    _ => self.arith(op, &lv, &rv),
                }
            }
            Expr::Call(callee, args) => self.eval_call(callee, args),
            Expr::Method(recv, name, args) => self.eval_method(recv, name, args),
            Expr::Field(base, field) => {
                let cell = self.place_cell(&Expr::Field(base.clone(), field.clone()))?;
                let value = cell.borrow().clone();
                Ok(value)
            }
            Expr::Index(base, idx) => {
                let base_v = self.eval(base)?;
                let i = self.eval(idx)?.as_int();
                match deref(&base_v) {
                    Value::Array(elems) => {
                        if i < 0 || i as usize >= elems.len() {
                            Err(format!("index {i} out of bounds trap"))
                        } else {
                            Ok(elems[i as usize].borrow().clone())
                        }
                    }
                    Value::Str(bytes) => {
                        if i < 0 || i as usize >= bytes.len() {
                            Err(format!("index {i} out of bounds trap"))
                        } else {
                            Ok(Value::Int(bytes[i as usize] as i64))
                        }
                    }
                    _ => Err("index on non-array".to_string()),
                }
            }
            Expr::StructLit(name, fields) => {
                let mut cells = Vec::new();
                for (fname, value) in fields {
                    let v = self.eval(value)?;
                    cells.push((fname.clone(), Rc::new(RefCell::new(v))));
                }
                for (_, value) in fields {
                    self.clear_move_name(value);
                }
                Ok(Value::Struct(name.clone(), cells))
            }
            Expr::ArrayLit(elems) => {
                let mut cells = Vec::new();
                for e in elems {
                    cells.push(Rc::new(RefCell::new(self.eval(e)?)));
                }
                for e in elems {
                    self.clear_move_name(e);
                }
                Ok(Value::Array(cells))
            }
            Expr::ArrayRepeat(v, n) => {
                let value = self.eval(v)?;
                let mut cells = Vec::new();
                for _ in 0..*n {
                    cells.push(Rc::new(RefCell::new(value.clone())));
                }
                Ok(Value::Array(cells))
            }
            Expr::TupleLit(elems) => {
                let mut vs = Vec::new();
                for e in elems {
                    vs.push(self.eval(e)?);
                }
                for e in elems {
                    self.clear_move_name(e);
                }
                Ok(Value::Tuple(vs))
            }
            Expr::If { cond, then, els } => {
                if self.eval(cond)?.truthy() {
                    match self.exec_block(then) {
                        Flow::Normal => Ok(Value::Unit),
                        Flow::Return(v) => {
                            self.pending = Some(Flow::Return(v));
                            Ok(Value::Unit)
                        }
                        Flow::Trap(msg) => Err(msg),
                        Flow::Break => {
                            self.pending = Some(Flow::Break);
                            Ok(Value::Unit)
                        }
                        Flow::Continue => {
                            self.pending = Some(Flow::Continue);
                            Ok(Value::Unit)
                        }
                    }
                } else if let Some(els) = els {
                    match self.exec_block(els) {
                        Flow::Normal => Ok(Value::Unit),
                        Flow::Return(v) => {
                            self.pending = Some(Flow::Return(v));
                            Ok(Value::Unit)
                        }
                        Flow::Trap(msg) => Err(msg),
                        Flow::Break => {
                            self.pending = Some(Flow::Break);
                            Ok(Value::Unit)
                        }
                        Flow::Continue => {
                            self.pending = Some(Flow::Continue);
                            Ok(Value::Unit)
                        }
                    }
                } else {
                    Ok(Value::Unit)
                }
            }
            Expr::While { cond, body } => {
                loop {
                    self.step()?;
                    if !self.eval(cond)?.truthy() {
                        break;
                    }
                    match self.exec_block(body) {
                        Flow::Normal | Flow::Continue => {}
                        Flow::Break => break,
                        Flow::Return(v) => {
                            self.pending = Some(Flow::Return(v));
                            return Ok(Value::Unit);
                        }
                        Flow::Trap(msg) => return Err(msg),
                    }
                }
                Ok(Value::Unit)
            }
            Expr::For { var, iter, body } => {
                let iter_v = self.eval(iter)?;
                let items: Vec<Value> = match &iter_v {
                    Value::Array(elems) => elems.iter().map(|c| c.borrow().clone()).collect(),
                    _ => return Err("for loop over non-iterable (Phase 1: range/array)".into()),
                };
                for item in items {
                    self.step()?;
                    self.scopes.push(HashMap::new());
                    self.declare(var, item);
                    let flow = self.exec_block(body);
                    self.scopes.pop();
                    match flow {
                        Flow::Normal | Flow::Continue => {}
                        Flow::Break => break,
                        Flow::Return(v) => {
                            self.pending = Some(Flow::Return(v));
                            return Ok(Value::Unit);
                        }
                        Flow::Trap(msg) => return Err(msg),
                    }
                }
                Ok(Value::Unit)
            }
            Expr::Range(a, b, incl) => {
                let start = self.eval(a)?.as_int();
                let end = self.eval(b)?.as_int();
                let mut cells = Vec::new();
                let mut i = start;
                while i < end || (*incl && i == end) {
                    cells.push(Rc::new(RefCell::new(Value::Int(i))));
                    i += 1;
                    if cells.len() > 1_000_000 {
                        return Err("range too large".to_string());
                    }
                }
                Ok(Value::Array(cells))
            }
            Expr::Match { scrut, arms } => {
                let scrut_v = self.eval(scrut)?;
                for (pat, guard, body) in arms {
                    if pattern_matches(pat, &scrut_v) {
                        self.scopes.push(HashMap::new());
                        self.defers.push(Vec::new());
                        let bound = self.bind_pattern(pat, scrut_v.clone());
                        let guard_ok = match guard {
                            Some(g) => self.eval(g).map(|v| v.truthy()),
                            None => Ok(true),
                        };
                        match guard_ok {
                            Ok(true) => {
                                // Arm taken: scrutinee moves into
                                // bindings, which drop at arm end.
                                self.clear_move_name(scrut);
                                for cell in bound {
                                    if self.value_droppable(&cell.borrow().clone()) {
                                        self.register_drop(cell);
                                    }
                                }
                                let mut result = Ok(Value::Unit);
                                for (idx, stmt) in body.iter().enumerate() {
                                    if idx + 1 == body.len() {
                                        if let Stmt::Expr(e) = stmt {
                                            result = self.eval(e);
                                            break;
                                        }
                                    }
                                    match self.exec_stmt(stmt) {
                                        Flow::Normal => {}
                                        Flow::Return(v) => {
                                            self.pending = Some(Flow::Return(v));
                                            result = Ok(Value::Unit);
                                            break;
                                        }
                                        Flow::Trap(msg) => {
                                            result = Err(msg);
                                            break;
                                        }
                                        Flow::Break => {
                                            self.pending = Some(Flow::Break);
                                            result = Ok(Value::Unit);
                                            break;
                                        }
                                        Flow::Continue => {
                                            self.pending = Some(Flow::Continue);
                                            result = Ok(Value::Unit);
                                            break;
                                        }
                                    }
                                }
                                let protected: Vec<Value> = match &result {
                                    Ok(v) => vec![v.clone()],
                                    Err(_) => Vec::new(),
                                };
                                self.drop_cancel_scope(&protected);
                                let frame = self.defers.pop().unwrap_or_default();
                                if let Some(msg) = self.run_cleanups(frame) {
                                    if result.is_ok() {
                                        result = Err(msg);
                                    }
                                }
                                self.scopes.pop();
                                return result;
                            }
                            Ok(false) => {
                                self.drop_cancel_scope(std::slice::from_ref(&scrut_v));
                                self.defers.pop();
                                self.scopes.pop();
                                continue;
                            }
                            Err(msg) => {
                                self.defers.pop();
                                self.scopes.pop();
                                return Err(msg);
                            }
                        }
                    }
                }
                Err("non-exhaustive match at runtime".to_string())
            }
            Expr::Block(stmts) => match self.exec_block(stmts) {
                Flow::Normal => Ok(Value::Unit),
                Flow::Return(v) => {
                    self.pending = Some(Flow::Return(v));
                    Ok(Value::Unit)
                }
                Flow::Trap(msg) => Err(msg),
                Flow::Break => {
                    self.pending = Some(Flow::Break);
                    Ok(Value::Unit)
                }
                Flow::Continue => {
                    self.pending = Some(Flow::Continue);
                    Ok(Value::Unit)
                }
            },
            Expr::Closure { params, body, .. } => Ok(Value::Closure {
                params: params.clone(),
                body: body.clone(),
                env: self.scopes.clone(),
            }),
            Expr::Cast(ty, x) => {
                let raw = self.eval(x)?;
                if matches!(ty, Type::Ptr(..)) {
                    return Ok(match raw {
                        Value::Ref(cell) => {
                            self.ptr_addr(&cell);
                            Value::Ref(cell)
                        }
                        Value::Int(addr) => match self.ptr_cells.get(&addr) {
                            Some(cell) => Value::Ref(cell.clone()),
                            None => Value::Int(addr),
                        },
                        other => deref(&other),
                    });
                }
                if let Value::Ref(cell) = &raw {
                    if matches!(ty, Type::Named(n, _) if n == "i64" || n == "isize") {
                        let addr = self.ptr_addr(cell);
                        return Ok(Value::Int(addr));
                    }
                }
                let v = deref(&raw);
                Ok(match ty {
                    Type::Named(n, _) if n == "f64" || n == "f32" => Value::Float(v.as_float()),
                    Type::Named(n, _) if n == "bool" => {
                        Value::Bool(v.as_int() != 0 || v.as_float() != 0.0)
                    }
                    Type::Named(n, _) if truncate_sized(n, 0).is_some() => {
                        Value::Int(truncate_sized(n, v.as_int()).unwrap_or(0))
                    }
                    Type::Named(n, _) if n == "char" => {
                        let c = char::from_u32(v.as_int() as u32)
                            .ok_or_else(|| "invalid char cast trap".to_string())?;
                        Value::Char(c)
                    }
                    _ => Value::Int(match v {
                        Value::Float(f) => {
                            if f.is_nan() {
                                0
                            } else if f >= i64::MAX as f64 {
                                i64::MAX
                            } else if f <= i64::MIN as f64 {
                                i64::MIN
                            } else {
                                f as i64
                            }
                        }
                        _ => v.as_int(),
                    }),
                })
            }
            Expr::Try(x) => {
                let v = self.eval(x)?;
                match v {
                    Value::Enum(_, variant, payload) => {
                        if variant == "Some" || variant == "Ok" {
                            Ok(payload.map(|p| *p).unwrap_or(Value::Unit))
                        } else {
                            // early return: encode as trap with marker handled
                            // by callers via Flow; Phase 1 uses a sentinel error
                            // string that call_fn converts. Simpler: return the
                            // enum itself and let `?` sites in corpus use it as
                            // value only on the success path; failure path is a
                            // trap in the reference (documented limit).
                            self.pending = Some(Flow::Return(Value::Enum(
                                if variant == "None" {
                                    "Option".to_string()
                                } else {
                                    "Result".to_string()
                                },
                                variant,
                                payload,
                            )));
                            Ok(Value::Unit)
                        }
                    }
                    other => Ok(other),
                }
            }
            Expr::Unsafe(stmts) => match self.exec_block(stmts) {
                Flow::Normal => Ok(Value::Unit),
                Flow::Return(v) => {
                    self.pending = Some(Flow::Return(v));
                    Ok(Value::Unit)
                }
                Flow::Trap(msg) => Err(msg),
                Flow::Break => {
                    self.pending = Some(Flow::Break);
                    Ok(Value::Unit)
                }
                Flow::Continue => {
                    self.pending = Some(Flow::Continue);
                    Ok(Value::Unit)
                }
            },
            Expr::MacroCall(name, toks) if name == "panic" => {
                let code = crate::parser::parse_macro_expr(toks)
                    .map(|e| self.eval(&e))
                    .transpose()?
                    .map(|v| v.as_int())
                    .unwrap_or(0);
                Err(format!("panic({code})"))
            }
            Expr::MacroCall(name, _) => match crate::parser::expand_macro(name) {
                Some(stmts) => match self.exec_block(&stmts) {
                    Flow::Normal => Ok(Value::Unit),
                    Flow::Return(v) => {
                        self.pending = Some(Flow::Return(v));
                        Ok(Value::Unit)
                    }
                    Flow::Trap(msg) => Err(msg),
                    Flow::Break => {
                        self.pending = Some(Flow::Break);
                        Ok(Value::Unit)
                    }
                    Flow::Continue => {
                        self.pending = Some(Flow::Continue);
                        Ok(Value::Unit)
                    }
                },
                None => Err(format!(
                    "macro `{name}`: reference supports only the simple () => {{ ... }} rule shape"
                )),
            },
        }
    }

    // ----- async executor -----

    fn scalar_kind_of_value(&self, value: &Value) -> ScalarKind {
        match value {
            Value::Bool(_) => ScalarKind::Bool,
            Value::Float(_) => ScalarKind::Float,
            Value::Char(_) => ScalarKind::Char,
            Value::Unit => ScalarKind::Unit,
            Value::Future(kind) => match &**kind {
                FutureKind::AsyncCall { name, .. } => match self.fns.get(name) {
                    Some(f) => scalar_kind_of_type(&f.ret),
                    None => ScalarKind::Int,
                },
                FutureKind::Ready(v) => self.scalar_kind_of_value(v),
                FutureKind::Yield | FutureKind::Sleep(_) => ScalarKind::Int,
                FutureKind::Select(_, arms) => arms
                    .first()
                    .map(|a| self.scalar_kind_of_value(a))
                    .unwrap_or(ScalarKind::Int),
            },
            Value::Task(id) => self
                .tasks
                .get(*id)
                .map(|t| t.borrow().kind)
                .unwrap_or(ScalarKind::Int),
            _ => ScalarKind::Int,
        }
    }

    fn check_cancelled(&self) -> Result<(), String> {
        if let Some(id) = self.current_tasks.last() {
            if let Some(task) = self.tasks.get(*id) {
                if task.borrow().cancel_requested {
                    return Err(CANCELLED_MARKER.to_string());
                }
            }
        }
        Ok(())
    }

    fn spawn_task_value(&mut self, future: Value) -> Value {
        let kind = self.scalar_kind_of_value(&future);
        let id = self.tasks.len();
        self.tasks.push(Rc::new(RefCell::new(TaskState {
            future: Some(future),
            status: TaskStatus::Pending,
            kind,
            cancel_requested: false,
        })));
        self.ready_queue.push_back(id);
        Value::Task(id)
    }

    /// Cancel a task; returns 1 if newly cancelled, 0 if already
    /// completed/cancelled. Deep: propagates to the spawned child
    /// the task is currently awaiting and to select arms of a
    /// not-yet-started task future.
    fn cancel_task_id(&mut self, id: usize) -> i64 {
        let task = match self.tasks.get(id) {
            Some(t) => t.clone(),
            None => return 0,
        };
        let (newly, dropped_future) = {
            let mut state = task.borrow_mut();
            if matches!(state.status, TaskStatus::Ready(_) | TaskStatus::Cancelled) {
                (0, None)
            } else if matches!(state.status, TaskStatus::Pending) {
                state.status = TaskStatus::Cancelled;
                (1, state.future.take())
            } else if state.cancel_requested {
                (0, None)
            } else {
                state.cancel_requested = true;
                (1, None)
            }
        };
        if let Some(future) = dropped_future {
            self.cancel_future_value(future);
        }
        if newly == 1 {
            if let Some(child) = self.awaiting.get(&id).copied() {
                self.cancel_task_id(child);
            }
        }
        newly
    }

    fn cancel_future_value(&mut self, value: Value) {
        match value {
            Value::Task(id) => {
                self.cancel_task_id(id);
            }
            Value::Future(kind) => {
                if let FutureKind::Select(_, arms) = *kind {
                    for arm in arms {
                        self.cancel_future_value(arm);
                    }
                }
            }
            _ => {}
        }
    }

    fn run_one_ready_task(&mut self) -> Result<bool, String> {
        while let Some(id) = self.ready_queue.pop_front() {
            let task = match self.tasks.get(id) {
                Some(t) => t.clone(),
                None => continue,
            };
            let future = {
                let mut state = task.borrow_mut();
                if matches!(state.status, TaskStatus::Pending) {
                    state.status = TaskStatus::Running;
                    state.future.take()
                } else {
                    None
                }
            };
            let future = match future {
                Some(f) => f,
                None => continue,
            };
            self.current_tasks.push(id);
            let result = self.drive_value(future);
            self.current_tasks.pop();
            match result {
                Ok(v) => {
                    let mut state = task.borrow_mut();
                    if state.cancel_requested {
                        state.status = TaskStatus::Cancelled;
                    } else {
                        state.status = TaskStatus::Ready(v);
                    }
                }
                Err(msg) if msg == CANCELLED_MARKER => {
                    task.borrow_mut().status = TaskStatus::Cancelled;
                }
                Err(msg) => {
                    task.borrow_mut().status = TaskStatus::Cancelled;
                    return Err(msg);
                }
            }
            return Ok(true);
        }
        Ok(false)
    }

    fn run_ready_tasks(&mut self) -> Result<(), String> {
        while self.run_one_ready_task()? {}
        Ok(())
    }

    fn drive_task(&mut self, id: usize) -> Result<Value, String> {
        if let Some(&current) = self.current_tasks.last() {
            if current != id {
                self.awaiting.insert(current, id);
            }
        }
        let result = self.drive_task_inner(id);
        if let Some(&current) = self.current_tasks.last() {
            self.awaiting.remove(&current);
        }
        result
    }

    fn drive_task_inner(&mut self, id: usize) -> Result<Value, String> {
        loop {
            self.step()?;
            let task = self
                .tasks
                .get(id)
                .cloned()
                .ok_or_else(|| "await/block_on of unknown task".to_string())?;
            {
                let state = task.borrow();
                match &state.status {
                    TaskStatus::Ready(v) => return Ok(v.clone()),
                    TaskStatus::Cancelled => {
                        return Ok(cancelled_sentinel(state.kind));
                    }
                    TaskStatus::Running => {
                        return Err(
                            "deadlocked await/block_on: task is already running (trap)".to_string()
                        );
                    }
                    TaskStatus::Pending => {}
                }
            }
            if !self.run_one_ready_task()? {
                return Err("deadlocked block_on: task can never be woken (trap)".to_string());
            }
        }
    }

    fn drive_value(&mut self, value: Value) -> Result<Value, String> {
        match value {
            Value::Future(kind) => self.drive_future(*kind),
            Value::Task(id) => self.drive_task(id),
            _ => Err("await/block_on of a non-Future/Task value".to_string()),
        }
    }

    fn drive_future(&mut self, kind: FutureKind) -> Result<Value, String> {
        self.step()?;
        match kind {
            FutureKind::Ready(v) => Ok(v),
            FutureKind::Yield => {
                // Suspension point: ready spawned tasks run first.
                self.run_ready_tasks()?;
                self.check_cancelled()?;
                Ok(Value::Int(0))
            }
            FutureKind::Sleep(ms) => {
                // Virtual time: never blocks other tasks, returns ms.
                self.run_ready_tasks()?;
                self.check_cancelled()?;
                Ok(Value::Int(ms))
            }
            FutureKind::AsyncCall { name, args } => {
                let f = self
                    .fns
                    .get(&name)
                    .copied()
                    .ok_or_else(|| format!("unknown async fn `{name}`"))?;
                if !f.is_async {
                    return Err(format!("`{name}` is not an async fn"));
                }
                self.call_fn(f, args, None)
            }
            FutureKind::Select(_, arms) => self.drive_select(arms),
        }
    }

    fn select_arm_ready(&self, arm: &Value, polled: bool) -> Option<Value> {
        match arm {
            Value::Future(kind) => match &**kind {
                FutureKind::Ready(v) => Some(v.clone()),
                FutureKind::Yield if polled => Some(Value::Int(0)),
                FutureKind::Sleep(ms) if polled => Some(Value::Int(*ms)),
                _ => None,
            },
            Value::Task(id) => {
                let task = self.tasks.get(*id)?;
                let state = task.borrow();
                match &state.status {
                    TaskStatus::Ready(v) => Some(v.clone()),
                    TaskStatus::Cancelled => Some(cancelled_sentinel(state.kind)),
                    _ => None,
                }
            }
            _ => None,
        }
    }

    /// Select rounds: poll arms in order, earliest Ready wins, every
    /// loser is deep-cancelled before the winner returns. Advance
    /// order when no arm is ready: yield arms wake, then one ready
    /// spawned task runs, then an async-call/nested-select arm is
    /// driven (eager poll — a documented limit: an arm that would
    /// suspend in the product runs to completion here, so it can win
    /// over a later arm that the product would wake first), then the
    /// shortest sleep expires.
    fn drive_select(&mut self, arms: Vec<Value>) -> Result<Value, String> {
        let mut arms: Vec<(Value, bool)> = arms.into_iter().map(|a| (a, false)).collect();
        loop {
            self.step()?;
            for i in 0..arms.len() {
                if let Some(winner) = self.select_arm_ready(&arms[i].0, arms[i].1) {
                    for (j, (arm, _)) in arms.into_iter().enumerate() {
                        if j != i {
                            self.cancel_future_value(arm);
                        }
                    }
                    self.check_cancelled()?;
                    return Ok(winner);
                }
            }
            let mut advanced = false;
            for (arm, polled) in arms.iter_mut() {
                if !*polled && matches!(arm, Value::Future(k) if matches!(**k, FutureKind::Yield)) {
                    *polled = true;
                    advanced = true;
                }
            }
            if advanced {
                continue;
            }
            if self.run_one_ready_task()? {
                continue;
            }
            let eager = arms.iter().position(|(arm, _)| {
                matches!(
                    arm,
                    Value::Future(k)
                        if matches!(
                            **k,
                            FutureKind::AsyncCall { .. } | FutureKind::Select(_, _)
                        )
                )
            });
            if let Some(pos) = eager {
                let (winner_arm, _) = arms.remove(pos);
                let winner = self.drive_value(winner_arm)?;
                for (arm, _) in arms {
                    self.cancel_future_value(arm);
                }
                self.check_cancelled()?;
                return Ok(winner);
            }
            let min_sleep = arms
                .iter()
                .filter(|(_, polled)| !polled)
                .filter_map(|(arm, _)| match arm {
                    Value::Future(k) => match &**k {
                        FutureKind::Sleep(ms) => Some(*ms),
                        _ => None,
                    },
                    _ => None,
                })
                .min();
            if let Some(min_ms) = min_sleep {
                for (arm, polled) in arms.iter_mut() {
                    if let Value::Future(k) = arm {
                        if let FutureKind::Sleep(ms) = &**k {
                            if *ms == min_ms {
                                *polled = true;
                            }
                        }
                    }
                }
                continue;
            }
            return Err("select with no runnable arm (deadlock trap)".to_string());
        }
    }

    fn eval_async_builtin(&mut self, name: &str, args: &[Expr]) -> Result<Value, String> {
        let arg = |ck: &mut Self, i: usize| -> Result<Value, String> {
            match args.get(i) {
                Some(e) => ck.eval(e),
                None => Err(format!("`{name}` missing argument {}", i + 1)),
            }
        };
        match name {
            "block_on" => {
                let v = arg(self, 0)?;
                let result = self.drive_value(v)?;
                self.check_cancelled()?;
                Ok(result)
            }
            "spawn_task" => {
                let v = arg(self, 0)?;
                match v {
                    Value::Future(_) => Ok(self.spawn_task_value(v)),
                    _ => Err("spawn_task of a non-Future value".to_string()),
                }
            }
            "ready_task" => Ok(Value::Future(Box::new(FutureKind::Ready(arg(self, 0)?)))),
            "sleep_task" => {
                let ms = arg(self, 0)?.as_int();
                Ok(Value::Future(Box::new(FutureKind::Sleep(ms))))
            }
            "yield_task" => Ok(Value::Future(Box::new(FutureKind::Yield))),
            "cancel_task" => {
                let v = arg(self, 0)?;
                match v {
                    Value::Task(id) => Ok(Value::Int(self.cancel_task_id(id))),
                    _ => Err("cancel_task of a non-Task value".to_string()),
                }
            }
            "select2" | "select3" | "select4" => {
                let want = match name {
                    "select2" => 2,
                    "select3" => 3,
                    _ => 4,
                };
                let mut arms = Vec::new();
                for i in 0..want {
                    arms.push(arg(self, i)?);
                }
                let id = self.next_select_id;
                self.next_select_id += 1;
                Ok(Value::Future(Box::new(FutureKind::Select(id, arms))))
            }
            "forget" => {
                let v = arg(self, 0)?;
                if let Some(a) = args.first() {
                    self.clear_move_name(a);
                }
                match v {
                    Value::Task(id) => self.detached_tasks.push(id),
                    Value::Future(kind) => {
                        if let FutureKind::Select(id, _) = *kind {
                            self.detached_selects.push(id);
                        }
                    }
                    _ => {}
                }
                Ok(Value::Unit)
            }
            _ => Err(format!("builtin `{name}` is not an async builtin")),
        }
    }

    fn eval_args(&mut self, args: &[Expr]) -> Result<Vec<Value>, String> {
        let mut vs = Vec::new();
        for a in args {
            vs.push(self.eval(a)?);
        }
        Ok(vs)
    }

    fn eval_call(&mut self, callee: &Expr, args: &[Expr]) -> Result<Value, String> {
        match callee {
            Expr::Name(name) => {
                match name.as_str() {
                    "Some" | "Ok" | "Err" if !self.fns.contains_key(name.as_str()) => {
                        let payload = match args.first() {
                            Some(a) => Some(Box::new(self.eval(a)?)),
                            None => None,
                        };
                        if let Some(a) = args.first() {
                            self.clear_move_name(a);
                        }
                        let enum_name = if name == "Some" { "Option" } else { "Result" };
                        return Ok(Value::Enum(enum_name.to_string(), name.clone(), payload));
                    }
                    _ => {}
                }
                if let Some(f) = self.fns.get(name).copied() {
                    let vs = self.eval_args(args)?;
                    for (arg, param) in args.iter().zip(f.params.iter()) {
                        if self.droppable_type(&param.ty, 0) {
                            self.clear_move_name(arg);
                        }
                    }
                    if f.is_async {
                        // Lazy: arguments are copied into the future
                        // env; the body runs only when driven.
                        return Ok(Value::Future(Box::new(FutureKind::AsyncCall {
                            name: name.clone(),
                            args: vs,
                        })));
                    }
                    let vs = self.coerce_args(&f.params, vs);
                    return self.call_fn(f, vs, None);
                }
                if matches!(
                    name.as_str(),
                    "block_on"
                        | "spawn_task"
                        | "ready_task"
                        | "sleep_task"
                        | "yield_task"
                        | "cancel_task"
                        | "select2"
                        | "select3"
                        | "select4"
                        | "forget"
                ) {
                    return self.eval_async_builtin(name, args);
                }
                if crate::stdmodel::lookup_std(name).is_some()
                    || crate::stdmodel::is_diagnostic_std(name)
                {
                    return self.call_builtin(name, args);
                }
                // enum variant constructor
                for ed in &self.prog.enums {
                    if ed.variants.iter().any(|(v, _)| v == name) {
                        let payload = match args.first() {
                            Some(a) => Some(Box::new(self.eval(a)?)),
                            None => None,
                        };
                        if let Some(a) = args.first() {
                            self.clear_move_name(a);
                        }
                        return Ok(Value::Enum(ed.name.clone(), name.clone(), payload));
                    }
                }
                // closure / fn value variable
                if let Some(cell) = self.lookup_cell(name) {
                    let v = cell.borrow().clone();
                    return self.call_value(v, args);
                }
                Err(format!("unknown function `{name}`"))
            }
            Expr::Path(parts) => {
                // Namespace alias `h::name(...)` / `h::Type::assoc(...)`.
                if parts.len() >= 2
                    && self
                        .prog
                        .namespace_aliases
                        .iter()
                        .any(|(alias, _)| alias == &parts[0])
                {
                    if parts.len() == 2 {
                        return self.eval_call(&Expr::Name(parts[1].clone()), args);
                    }
                    return self.eval_call(&Expr::Path(parts[1..].to_vec()), args);
                }
                if parts.len() == 2 {
                    if self.prog.enums.iter().any(|e| e.name == parts[0]) {
                        let payload = match args.first() {
                            Some(a) => Some(Box::new(self.eval(a)?)),
                            None => None,
                        };
                        return Ok(Value::Enum(parts[0].clone(), parts[1].clone(), payload));
                    }
                    if let Some(candidates) = self
                        .methods
                        .get(&(parts[0].clone(), parts[1].clone()))
                        .cloned()
                    {
                        let vs = self.eval_args(args)?;
                        let m = Self::pick_method(&candidates, &vs)
                            .ok_or_else(|| format!("unknown path {}", parts.join("::")))?;
                        if m.is_async {
                            return Err(format!("async method `{}` is not supported", parts[1]));
                        }
                        let vs = self.coerce_args(&m.params, vs);
                        return self.call_fn(m, vs, None);
                    }
                }
                Err(format!("unknown path {}", parts.join("::")))
            }
            _ => {
                let v = self.eval(callee)?;
                self.call_value(v, args)
            }
        }
    }

    fn call_value(&mut self, v: Value, args: &[Expr]) -> Result<Value, String> {
        let vs = self.eval_args(args)?;
        self.call_value_values(v, vs)
    }

    fn call_value_values(&mut self, v: Value, vs: Vec<Value>) -> Result<Value, String> {
        match v {
            Value::FnRef(name) => {
                let f = self
                    .fns
                    .get(&name)
                    .copied()
                    .ok_or_else(|| format!("unknown function `{name}`"))?;
                if f.is_async {
                    return Err(format!(
                        "async fn `{name}` cannot be used as a value; call it to get a Future"
                    ));
                }

                let vs = self.coerce_args(&f.params, vs);
                self.call_fn(f, vs, None)
            }
            Value::Closure { params, body, env } => {
                let vs = self.coerce_args(&params, vs);
                let saved = std::mem::replace(&mut self.scopes, env);
                self.scopes.push(HashMap::new());
                for (p, v) in params.iter().zip(vs) {
                    self.declare(&p.name, v);
                }
                let flow = self.exec_block(&body);
                self.pending = None;
                self.scopes = saved;
                match flow {
                    Flow::Normal => Ok(Value::Unit),
                    Flow::Return(v) => Ok(v),
                    Flow::Trap(msg) => Err(msg),
                    Flow::Break => Err("break in closure".into()),
                    Flow::Continue => Err("continue in closure".into()),
                }
            }
            _ => Err("call of non-function value".to_string()),
        }
    }

    /// Dyn vtable lookup: trait impl for the concrete type, walking
    /// supertraits; falls back to a trait default method body.
    fn find_dyn_method(&self, trait_name: &str, concrete: &str, name: &str) -> Option<&'a FnDecl> {
        let mut stack = vec![trait_name.to_string()];
        let mut visited: Vec<String> = Vec::new();
        let mut default_method: Option<&'a FnDecl> = None;
        while let Some(t) = stack.pop() {
            if visited.contains(&t) {
                continue;
            }
            visited.push(t.clone());
            if let Some(m) =
                self.trait_methods
                    .get(&(t.clone(), concrete.to_string(), name.to_string()))
            {
                return Some(*m);
            }
            if let Some(td) = self.prog.traits.iter().find(|tr| tr.name == t) {
                if default_method.is_none() {
                    if let Some(m) = td
                        .methods
                        .iter()
                        .find(|m| m.name == name && m.body.is_some())
                    {
                        default_method = Some(m);
                    }
                }
                for s in &td.supertraits {
                    stack.push(s.clone());
                }
            }
        }
        default_method
    }

    /// Choose among overload candidates by argument values.
    fn pick_method<'b>(candidates: &[&'b FnDecl], args: &[Value]) -> Option<&'b FnDecl> {
        let mut best: Option<(&FnDecl, i64)> = None;
        for cand in candidates {
            let params: Vec<&Type> = cand
                .params
                .iter()
                .filter(|p| !p.is_self)
                .map(|p| &p.ty)
                .collect();
            if params.len() != args.len() {
                continue;
            }
            let score: i64 = args
                .iter()
                .zip(params.iter())
                .map(|(v, ty)| value_type_score(v, ty))
                .sum();
            if best.map(|(_, bs)| score > bs).unwrap_or(true) {
                best = Some((cand, score));
            }
        }
        best.map(|(cand, _)| cand)
            .or_else(|| candidates.first().copied())
    }

    fn eval_method(&mut self, recv: &Expr, name: &str, args: &[Expr]) -> Result<Value, String> {
        if name == "len" {
            let v = deref(&self.eval(recv)?);
            return Ok(Value::Int(match v {
                Value::Str(bytes) => bytes.len() as i64,
                Value::Array(elems) => elems.len() as i64,
                Value::Map(entries) => entries.len() as i64,
                _ => 0,
            }));
        }
        // The receiver place may itself hold a reference (`self`
        // inside a &self/&mut self method, or a &T variable): the
        // callee's `self` must alias the pointee cell, not the
        // reference slot, or nested `self.other()` calls bind
        // self = Ref(Ref(struct)) and field access traps (SY2).
        let recv_cell = self
            .place_cell(recv)
            .ok()
            .map(|cell| unwrap_ref_cell(&cell));
        let recv_v = self.eval(recv)?;
        // dyn dispatch through the trait vtable: the impl is chosen
        // by (trait, concrete type), so an inherent method with the
        // same name does not shadow the trait method here.
        if let Some((trait_name, cell)) = extract_dyn(&recv_v) {
            let concrete = match &*cell.borrow() {
                Value::Struct(n, _) => n.clone(),
                Value::Enum(n, _, _) => n.clone(),
                _ => String::new(),
            };
            let method = self.find_dyn_method(&trait_name, &concrete, name);
            return match method {
                Some(m) => {
                    let vs = self.eval_args(args)?;
                    let vs = self.coerce_args(&m.params, vs);
                    self.call_fn(m, vs, Some(cell))
                }
                None => Err(format!(
                    "no method `{name}` on `&dyn {trait_name}` for `{concrete}`"
                )),
            };
        }
        let type_name = match deref(&recv_v) {
            Value::Struct(n, _) => n,
            Value::Enum(n, _, _) => n,
            Value::Str(_) => "String".to_string(),
            Value::Array(_) => "Vec".to_string(),
            Value::Map(_) => "Map".to_string(),
            Value::Boxed(_) => "Box".to_string(),
            Value::Int(_) => "i64".to_string(),
            Value::Float(_) => "f64".to_string(),
            Value::Bool(_) => "bool".to_string(),
            Value::Char(_) => "char".to_string(),
            _ => String::new(),
        };
        let candidates = self
            .methods
            .get(&(type_name.clone(), name.to_string()))
            .cloned()
            .or_else(|| {
                self.methods
                    .get(&("*".to_string(), name.to_string()))
                    .cloned()
            });
        if let Some(candidates) = candidates {
            let vs = self.eval_args(args)?;
            let m = Self::pick_method(&candidates, &vs)
                .ok_or_else(|| format!("no method `{name}` on `{type_name}`"))?;
            if m.is_async {
                return Err(format!("async method `{name}` is not supported"));
            }
            let vs = self.coerce_args(&m.params, vs);
            // Ref-to-ref receiver (`self.m()` where self is a
            // reference): alias the concrete receiver cell.
            let recv_cell = recv_cell.map(|cell| {
                let mut cell = cell;
                loop {
                    let inner = match &*cell.borrow() {
                        Value::Ref(inner) => Some(inner.clone()),
                        _ => None,
                    };
                    match inner {
                        Some(inner) => cell = inner,
                        None => break,
                    }
                }
                cell
            });
            return self.call_fn(m, vs, recv_cell);
        }
        // Documented std is free functions, not methods; these few
        // method spellings are kept from Phase 1 with corrected
        // return shapes (bool / Option, matching the free functions).
        match (type_name.as_str(), name) {
            ("String", "push_str") | ("String", "push") => {
                if let (Some(cell), Some(arg)) = (recv_cell, args.first()) {
                    let bytes = bytes_of(&self.eval(arg)?);
                    if let Value::Str(cur) = &mut *cell.borrow_mut() {
                        cur.extend_from_slice(&bytes);
                    }
                }
                Ok(Value::Bool(true))
            }
            ("Vec", "push") => {
                if let (Some(cell), Some(arg)) = (recv_cell, args.first()) {
                    let v = self.eval(arg)?;
                    if let Value::Array(elems) = &mut *cell.borrow_mut() {
                        elems.push(Rc::new(RefCell::new(v)));
                    }
                }
                Ok(Value::Int(0))
            }
            ("Vec", "pop") => {
                if let Some(cell) = recv_cell {
                    if let Value::Array(elems) = &mut *cell.borrow_mut() {
                        if let Some(c) = elems.pop() {
                            return Ok(option_value(Some(c.borrow().clone())));
                        }
                    }
                }
                Ok(option_value(None))
            }
            _ => {
                // Fn-typed field call `v.f(args)` (fn_slice case):
                // no method `f`, but the struct field holds a
                // function value.
                let field_value = match deref(&recv_v) {
                    Value::Struct(_, fields) => fields
                        .iter()
                        .find(|(n, _)| n == name)
                        .map(|(_, c)| c.borrow().clone()),
                    _ => None,
                };
                match field_value {
                    Some(v @ (Value::FnRef(_) | Value::Closure { .. })) => {
                        let vs = self.eval_args(args)?;
                        self.call_value_values(v, vs)
                    }
                    _ => Err(format!(
                        "no method `{name}` on `{type_name}` (std is free functions; \
                         see docs/STD_FIDELITY.md)"
                    )),
                }
            }
        }
    }

    /// Cell behind a `&T` / `&mut T` argument (or a fresh cell for a
    /// by-value argument, whose mutations are then unobservable).
    fn arg_cell(&mut self, e: &Expr) -> Result<Cell, String> {
        match self.eval(e)? {
            Value::Ref(cell) => Ok(cell),
            v => Ok(Rc::new(RefCell::new(v))),
        }
    }

    fn env_lookup(&self, name: &str) -> Option<Vec<u8>> {
        self.env.lookup(name)
    }

    fn owner(&self) -> i64 {
        *self.owner_stack.last().unwrap_or(&1)
    }

    fn make_struct(&self, name: &str, fields: Vec<(&str, Value)>) -> Value {
        Value::Struct(
            name.to_string(),
            fields
                .into_iter()
                .map(|(n, v)| (n.to_string(), Rc::new(RefCell::new(v))))
                .collect(),
        )
    }

    /// Integer field of a modelled std struct value (through refs).
    fn field_int(&self, v: &Value, field: &str) -> i64 {
        match deref(v) {
            Value::Struct(_, fields) => fields
                .iter()
                .find(|(n, _)| n == field)
                .map(|(_, c)| c.borrow().as_int())
                .unwrap_or(0),
            _ => 0,
        }
    }

    fn set_field(&self, cell: &Cell, field: &str, value: Value) {
        if let Value::Struct(_, fields) = &*cell.borrow() {
            if let Some((_, slot)) = fields.iter().find(|(n, _)| n == field) {
                *slot.borrow_mut() = value;
            }
        }
    }

    /// Child environment from the overlay model, for process_*.
    fn child_env(&self) -> Vec<(String, Vec<u8>)> {
        self.env
            .vars()
            .into_iter()
            .filter_map(|entry| {
                let pos = entry.iter().position(|&b| b == b'=')?;
                Some((
                    String::from_utf8_lossy(&entry[..pos]).into_owned(),
                    entry[pos + 1..].to_vec(),
                ))
            })
            .collect()
    }

    /// process_run family core: spawn, feed stdin, capture stdout.
    /// Err(-errno) when the program cannot be started.
    fn process_capture(
        &mut self,
        prog: &[u8],
        args: &[Vec<u8>],
        input: Option<&[u8]>,
        capture: bool,
    ) -> Result<(i64, Vec<u8>), i64> {
        use std::io::{Read, Write};
        let mut cmd = std::process::Command::new(path_from_bytes(prog));
        cmd.args(args.iter().map(|a| path_from_bytes(a)));
        cmd.env_clear();
        for (k, v) in self.child_env() {
            cmd.env(k, path_from_bytes(&v));
        }
        cmd.stdin(if input.is_some() {
            std::process::Stdio::piped()
        } else {
            std::process::Stdio::null()
        });
        cmd.stdout(if capture {
            std::process::Stdio::piped()
        } else {
            std::process::Stdio::inherit()
        });
        let mut child = cmd
            .spawn()
            .map_err(|e| -(e.raw_os_error().unwrap_or(2) as i64))?;
        if let (Some(bytes), Some(mut stdin)) = (input, child.stdin.take()) {
            let _ = stdin.write_all(bytes);
        }
        let mut out = Vec::new();
        if let Some(mut stdout) = child.stdout.take() {
            let _ = stdout.read_to_end(&mut out);
        }
        let status = child
            .wait()
            .map_err(|e| -(e.raw_os_error().unwrap_or(1) as i64))?;
        Ok((exit_status_code(&status), out))
    }

    /// Raw syscall model (interpreters): write(1), brk(12),
    /// gettid(186 -> main owner id), exit(60)/exit_group(231).
    /// Anything else returns -38 (ENOSYS); the compiled backend
    /// issues the real syscall. Stated limit in STD_FIDELITY.
    fn syscall_model(&mut self, a: [i64; 7]) -> Result<Value, String> {
        match a[0] {
            1 => {
                // write(fd, ptr, len)
                if a[3] < 0 {
                    return Ok(Value::Int(-22));
                }
                let bytes = self.raw.load_bytes(a[2], a[3] as usize)?;
                if a[1] == 1 || a[1] == 2 {
                    self.stdout.push_str(&String::from_utf8_lossy(&bytes));
                }
                Ok(Value::Int(a[3]))
            }
            12 => {
                // brk(addr): 0 queries the current break. The
                // break starts above the runtime cells; growing
                // extends the arena (builtin_en stores through it).
                let cur = crate::stdrt::ARENA_BASE + 8192 * 8;
                if a[1] == 0 {
                    return Ok(Value::Int(cur));
                }
                if a[1] > cur {
                    // Grow the arena past the requested break via
                    // one covering allocation (leaked).
                    let span = a[1] - cur;
                    if span > 0 {
                        let _ = self.raw.std_alloc(span);
                    }
                }
                Ok(Value::Int(a[1]))
            }
            60 | 231 => Err(format!("{EXIT_MARKER}{}", a[1])),
            186 => Ok(Value::Int(self.owner())),
            _ => Ok(Value::Int(-38)),
        }
    }

    fn process_spawn_impl(
        &mut self,
        prog: &[u8],
        args: &[Vec<u8>],
        capture: bool,
    ) -> Result<i64, i64> {
        let mut cmd = std::process::Command::new(path_from_bytes(prog));
        cmd.args(args.iter().map(|a| path_from_bytes(a)));
        cmd.env_clear();
        for (k, v) in self.child_env() {
            cmd.env(k, path_from_bytes(&v));
        }
        cmd.stdin(std::process::Stdio::null());
        cmd.stdout(if capture {
            std::process::Stdio::piped()
        } else {
            std::process::Stdio::inherit()
        });
        let mut child = cmd
            .spawn()
            .map_err(|e| -(e.raw_os_error().unwrap_or(2) as i64))?;
        let pid = child.id() as i64;
        let stdout = child.stdout.take();
        self.children.insert(pid, ChildProc { child, stdout });
        Ok(pid)
    }

    fn call_builtin(&mut self, name: &str, args: &[Expr]) -> Result<Value, String> {
        let canon = crate::stdmodel::canonical_std(name).unwrap_or(name);
        let Some(std_fn) = crate::stdmodel::std_fn(canon) else {
            return Err(format!(
                "std function `{name}` is not modelled in pirbaba \
                 Phase 2 (diagnostic stub, see docs/STD_FIDELITY.md)"
            ));
        };
        if std_fn.fidelity == crate::stdmodel::Fidelity::Diagnostic {
            return Err(format!(
                "std function `{name}` is not modelled in pirbaba \
                 Phase 2 (diagnostic stub, see docs/STD_FIDELITY.md)"
            ));
        }
        if args.len() < std_fn.min_args || args.len() > std_fn.max_args {
            return Err(format!(
                "wrong number of arguments to `{name}`: expected {}..={}, got {}",
                std_fn.min_args,
                std_fn.max_args,
                args.len()
            ));
        }
        match canon {
            "print" | "eprint" | "println" | "eprintln" => {
                let mut n = 0i64;
                if let Some(a) = args.first() {
                    let bytes = bytes_of(&self.eval(a)?);
                    n = bytes.len() as i64;
                    self.stdout.push_str(&String::from_utf8_lossy(&bytes));
                }
                if canon == "println" || canon == "eprintln" {
                    self.stdout.push('\n');
                    n += 1;
                }
                Ok(Value::Int(n))
            }
            "print_i64" | "eprint_i64" | "println_i64" | "eprintln_i64" | "print_f64"
            | "println_f64" | "print_bool" | "println_bool" => {
                let v = self.eval(&args[0])?;
                let s = v.display();
                let mut n = s.len() as i64;
                self.stdout.push_str(&s);
                if canon.starts_with("println") || canon.starts_with("eprintln") {
                    self.stdout.push('\n');
                    n += 1;
                }
                Ok(Value::Int(n))
            }
            "print_string" | "println_string" => {
                let bytes = bytes_of(&self.eval(&args[0])?);
                let mut n = bytes.len() as i64;
                self.stdout.push_str(&String::from_utf8_lossy(&bytes));
                if canon == "println_string" {
                    self.stdout.push('\n');
                    n += 1;
                }
                Ok(Value::Int(n))
            }
            "panic" => {
                let v = match args.first() {
                    Some(a) => self.eval(a)?.as_int(),
                    None => 0,
                };
                Err(format!("panic({v})"))
            }
            "wrapping_add" | "wrapping_sub" | "wrapping_mul" => {
                let a = self.eval(&args[0])?.as_int();
                let b = self.eval(&args[1])?.as_int();
                Ok(Value::Int(match canon {
                    "wrapping_add" => a.wrapping_add(b),
                    "wrapping_sub" => a.wrapping_sub(b),
                    _ => a.wrapping_mul(b),
                }))
            }
            "wrapping_neg" => Ok(Value::Int(self.eval(&args[0])?.as_int().wrapping_neg())),
            "wrapping_shl" | "wrapping_shr" => {
                let a = self.eval(&args[0])?.as_int();
                let b = (self.eval(&args[1])?.as_int() & 63) as u32;
                Ok(Value::Int(if canon == "wrapping_shl" {
                    a.wrapping_shl(b)
                } else {
                    a.wrapping_shr(b)
                }))
            }
            "checked_add" | "checked_sub" | "checked_mul" => {
                let a = self.eval(&args[0])?.as_int();
                let b = self.eval(&args[1])?.as_int();
                let r = match canon {
                    "checked_add" => a.checked_add(b),
                    "checked_sub" => a.checked_sub(b),
                    _ => a.checked_mul(b),
                };
                Ok(option_value(r.map(Value::Int)))
            }
            "tzcnt" => Ok(Value::Int(
                self.eval(&args[0])?.as_int().trailing_zeros() as i64
            )),
            "popcnt" => Ok(Value::Int(self.eval(&args[0])?.as_int().count_ones() as i64)),
            "char_code" => Ok(Value::Int(self.eval(&args[0])?.as_int())),
            "char_of" | "char_from_code" => {
                let code = self.eval(&args[0])?.as_int();
                let found = u32::try_from(code).ok().and_then(char::from_u32);
                match (canon, found) {
                    ("char_from_code", f) => Ok(option_value(f.map(Value::Char))),
                    (_, Some(c)) => Ok(Value::Char(c)),
                    _ => Err("char_of invalid codepoint trap".into()),
                }
            }
            "f64_bits" => Ok(Value::Int(self.eval(&args[0])?.as_float().to_bits() as i64)),
            "bits_f64" => Ok(Value::Float(f64::from_bits(
                self.eval(&args[0])?.as_int() as u64
            ))),
            "f32_bits" => Ok(Value::Int(
                (self.eval(&args[0])?.as_float() as f32).to_bits() as i64,
            )),
            "bits_f32" => Ok(Value::Float(
                f32::from_bits(self.eval(&args[0])?.as_int() as u32) as f64,
            )),
            // Interpreters see a synthetic argv = ["pirbaba"]; the
            // compiled binary sees the real argv (stated limit).
            "argc" => Ok(Value::Int(1)),
            "arg" => {
                let i = self.eval(&args[0])?.as_int();
                if i == 0 {
                    Ok(Value::Int(self.raw.str_ptr(b"pirbaba")))
                } else {
                    Ok(Value::Int(0))
                }
            }
            "forget" => {
                let _ = self.eval(&args[0])?;
                self.clear_move_name(&args[0]);
                Ok(Value::Unit)
            }
            "cast" => self.eval(&args[0]),
            "parse_i64" => {
                let s = self.eval(&args[0])?.display();
                Ok(option_value(s.trim().parse::<i64>().ok().map(Value::Int)))
            }
            "parse_f64" => {
                let s = self.eval(&args[0])?.display();
                let t = s.trim();
                // Documented naive decimal parse: reject inf/nan/hex
                // spellings Rust would otherwise accept.
                let ok = !t.is_empty()
                    && t.chars()
                        .all(|c| c.is_ascii_digit() || matches!(c, '.' | '-' | '+' | 'e' | 'E'));
                let v = if ok { t.parse::<f64>().ok() } else { None };
                Ok(option_value(v.map(Value::Float)))
            }
            // ---- Vec ----
            "vec_new" => Ok(Value::Array(Vec::new())),
            "vec_init" | "vec_clear" | "vec_free" => {
                let cell = self.arg_cell(&args[0])?;
                let old = cell.borrow().clone();
                *cell.borrow_mut() = Value::Array(Vec::new());
                if let Value::Array(elems) = old {
                    for elem in &elems {
                        self.drop_cell(elem, 0)?;
                    }
                }
                if canon == "vec_free" {
                    let key = Rc::as_ptr(&cell) as usize;
                    if let Some(id) = self.vec_data_ids.remove(&key) {
                        self.vec_data_free.push(id);
                    }
                }
                Ok(Value::Int(0))
            }
            "vec_len" => {
                let v = deref(&self.eval(&args[0])?);
                Ok(Value::Int(match v {
                    Value::Array(elems) => elems.len() as i64,
                    _ => 0,
                }))
            }
            "vec_push" => {
                let cell = self.arg_cell(&args[0])?;
                let v = self.eval(&args[1])?;
                if let Value::Array(elems) = &mut *cell.borrow_mut() {
                    elems.push(Rc::new(RefCell::new(v)));
                }
                // i64 result undocumented; examples never assert it.
                Ok(Value::Int(0))
            }
            "vec_get" | "vec_at" => {
                let v = deref(&self.eval(&args[0])?);
                let i = self.eval(&args[1])?.as_int();
                match v {
                    Value::Array(elems) => {
                        let found = usize::try_from(i)
                            .ok()
                            .and_then(|idx| elems.get(idx))
                            .map(|c| c.borrow().clone());
                        match (canon, found) {
                            ("vec_get", f) => Ok(option_value(f)),
                            (_, Some(v)) => Ok(v),
                            _ => Err(format!("vec_at index {i} out of bounds trap")),
                        }
                    }
                    _ => Err(format!("{canon} on non-vec")),
                }
            }
            "vec_set" => {
                let cell = self.arg_cell(&args[0])?;
                let i = self.eval(&args[1])?.as_int();
                let v = self.eval(&args[2])?;
                let slot = match &*cell.borrow() {
                    Value::Array(elems) => usize::try_from(i)
                        .ok()
                        .and_then(|idx| elems.get(idx).cloned()),
                    _ => None,
                };
                let mut done = false;
                if let Some(slot) = slot {
                    self.drop_cell(&slot, 0)?;
                    *slot.borrow_mut() = v;
                    done = true;
                }
                Ok(Value::Bool(done))
            }
            "vec_pop" => {
                let cell = self.arg_cell(&args[0])?;
                let mut found = None;
                if let Value::Array(elems) = &mut *cell.borrow_mut() {
                    found = elems.pop().map(|c| c.borrow().clone());
                }
                Ok(option_value(found))
            }
            "vec_slice" | "vec_slice_mut" => {
                // Snapshot of shared element cells: element writes are
                // visible both ways; later pushes are not (borrow rules
                // forbid spanning a reallocating mutation anyway).
                let v = deref(&self.eval(&args[0])?);
                match v {
                    Value::Array(elems) => Ok(Value::Array(elems)),
                    _ => Err(format!("{canon} on non-vec")),
                }
            }
            "vec_push_ref" => {
                let cell = self.arg_cell(&args[0])?;
                let src = self.arg_cell(&args[1])?;
                let v = src.borrow().clone();
                *src.borrow_mut() = Value::Int(0); // zero the source
                if let Value::Array(elems) = &mut *cell.borrow_mut() {
                    elems.push(Rc::new(RefCell::new(v)));
                }
                Ok(Value::Int(0))
            }
            "vec_get_ref" | "vec_set_ref" => {
                let cell = self.arg_cell(&args[0])?;
                let i = self.eval(&args[1])?.as_int();
                let other = self.arg_cell(&args[2])?;
                let slot = match &*cell.borrow() {
                    Value::Array(elems) => usize::try_from(i)
                        .ok()
                        .and_then(|idx| elems.get(idx).cloned()),
                    _ => None,
                };
                let mut done = false;
                if let Some(slot) = slot {
                    if canon == "vec_get_ref" {
                        let v = slot.borrow().clone();
                        *slot.borrow_mut() = Value::Int(0);
                        self.drop_cell(&other, 0)?;
                        *other.borrow_mut() = v;
                    } else {
                        let v = other.borrow().clone();
                        *other.borrow_mut() = Value::Int(0);
                        self.drop_cell(&slot, 0)?;
                        *slot.borrow_mut() = v;
                    }
                    done = true;
                }
                Ok(Value::Bool(done))
            }
            "vec_pop_ref" => {
                let cell = self.arg_cell(&args[0])?;
                let dst = self.arg_cell(&args[1])?;
                let popped = match &mut *cell.borrow_mut() {
                    Value::Array(elems) => elems.pop(),
                    _ => None,
                };
                let mut done = false;
                if let Some(c) = popped {
                    let v = c.borrow().clone();
                    self.drop_cell(&dst, 0)?;
                    *dst.borrow_mut() = v;
                    done = true;
                }
                Ok(Value::Bool(done))
            }
            // ---- String ----
            "string_new" => Ok(Value::Str(Vec::new())),
            "string_init" | "string_clear" | "string_free" => {
                let cell = self.arg_cell(&args[0])?;
                *cell.borrow_mut() = Value::Str(Vec::new());
                Ok(Value::Int(0))
            }
            "string_len" | "str_len" => {
                let v = deref(&self.eval(&args[0])?);
                Ok(Value::Int(match v {
                    Value::Str(bytes) => bytes.len() as i64,
                    _ => 0,
                }))
            }
            "string_as_str" | "string_slice" => {
                // Snapshot bytes; see vec_slice note.
                Ok(Value::Str(bytes_of(&self.eval(&args[0])?)))
            }
            "string_push_str" | "string_push" => {
                let cell = self.arg_cell(&args[0])?;
                let bytes = bytes_of(&self.eval(&args[1])?);
                let mut done = false;
                if let Value::Str(cur) = &mut *cell.borrow_mut() {
                    cur.extend_from_slice(&bytes);
                    done = true;
                }
                if canon == "string_push" {
                    Ok(Value::Unit)
                } else {
                    Ok(Value::Bool(done))
                }
            }
            "string_push_byte" => {
                let cell = self.arg_cell(&args[0])?;
                let b = self.eval(&args[1])?.as_int();
                let mut done = false;
                if let Value::Str(cur) = &mut *cell.borrow_mut() {
                    cur.push(b as u8);
                    done = true;
                }
                Ok(Value::Bool(done))
            }
            "string_push_char" => {
                let cell = self.arg_cell(&args[0])?;
                let v = deref(&self.eval(&args[1])?);
                let mut done = false;
                if let Value::Char(c) = v {
                    if let Value::Str(cur) = &mut *cell.borrow_mut() {
                        let mut buf = [0u8; 4];
                        cur.extend_from_slice(c.encode_utf8(&mut buf).as_bytes());
                        done = true;
                    }
                }
                Ok(Value::Bool(done))
            }
            "string_byte" | "string_byte_at" => {
                let bytes = bytes_of(&self.eval(&args[0])?);
                let i = self.eval(&args[1])?.as_int();
                let found = usize::try_from(i)
                    .ok()
                    .and_then(|idx| bytes.get(idx))
                    .map(|b| Value::Int(*b as i64));
                match (canon, found) {
                    ("string_byte", f) => Ok(option_value(f)),
                    (_, Some(v)) => Ok(v),
                    _ => Err(format!("string_byte_at index {i} out of bounds trap")),
                }
            }
            "string_eq_str" => {
                let a = bytes_of(&self.eval(&args[0])?);
                let b = bytes_of(&self.eval(&args[1])?);
                Ok(Value::Bool(a == b))
            }
            "string_pop_byte" => {
                let cell = self.arg_cell(&args[0])?;
                let mut found = None;
                if let Value::Str(cur) = &mut *cell.borrow_mut() {
                    found = cur.pop().map(|b| Value::Int(b as i64));
                }
                Ok(option_value(found))
            }
            "string_truncate" => {
                let cell = self.arg_cell(&args[0])?;
                let n = self.eval(&args[1])?.as_int();
                let mut new_len = 0i64;
                if let Value::Str(cur) = &mut *cell.borrow_mut() {
                    if let Ok(len) = usize::try_from(n) {
                        cur.truncate(len);
                    }
                    new_len = cur.len() as i64;
                }
                // Assembly oracle: returns the new length.
                Ok(Value::Int(new_len))
            }
            "string_char_count" | "str_char_count" => {
                let bytes = bytes_of(&self.eval(&args[0])?);
                Ok(Value::Int(crate::stdrt::char_count(&bytes)))
            }
            "string_char_at" | "str_char_at" => {
                let bytes = bytes_of(&self.eval(&args[0])?);
                let i = self.eval(&args[1])?.as_int();
                let found = crate::stdrt::char_at(&bytes, i)
                    .and_then(|cp| u32::try_from(cp).ok())
                    .and_then(char::from_u32)
                    .map(Value::Char);
                Ok(option_value(found))
            }
            "string_utf8_valid" | "str_utf8_valid" => {
                let bytes = bytes_of(&self.eval(&args[0])?);
                Ok(Value::Bool(crate::stdrt::utf8_valid(&bytes)))
            }
            // ---- Map ----
            "map_new" => Ok(Value::Map(Vec::new())),
            "map_init" | "map_clear" | "map_free" => {
                let cell = self.arg_cell(&args[0])?;
                let old = cell.borrow().clone();
                *cell.borrow_mut() = Value::Map(Vec::new());
                if let Value::Map(entries) = old {
                    for (_, val_cell) in &entries {
                        self.drop_cell(val_cell, 0)?;
                    }
                }
                Ok(Value::Int(0))
            }
            "map_len" => {
                let v = deref(&self.eval(&args[0])?);
                Ok(Value::Int(match v {
                    Value::Map(entries) => entries.len() as i64,
                    _ => 0,
                }))
            }
            "map_get" | "map_contains" => {
                let v = deref(&self.eval(&args[0])?);
                let key = deref(&self.eval(&args[1])?);
                let found = match v {
                    Value::Map(entries) => entries
                        .iter()
                        .find(|(k, _)| key_eq(k, &key))
                        .map(|(_, c)| c.borrow().clone()),
                    _ => None,
                };
                if canon == "map_contains" {
                    Ok(Value::Bool(found.is_some()))
                } else {
                    Ok(option_value(found))
                }
            }
            "map_put" | "map_put_ref" => {
                let cell = self.arg_cell(&args[0])?;
                let key = deref(&self.eval(&args[1])?);
                let value = if canon == "map_put_ref" {
                    let src = self.arg_cell(&args[2])?;
                    let v = src.borrow().clone();
                    *src.borrow_mut() = Value::Int(0);
                    v
                } else {
                    deref(&self.eval(&args[2])?)
                };
                let existing = match &*cell.borrow() {
                    Value::Map(entries) => entries
                        .iter()
                        .find(|(k, _)| key_eq(k, &key))
                        .map(|(_, slot)| slot.clone()),
                    _ => None,
                };
                let mut done = false;
                if let Some(slot) = existing {
                    self.drop_cell(&slot, 0)?;
                    *slot.borrow_mut() = value;
                    done = true;
                } else if let Value::Map(entries) = &mut *cell.borrow_mut() {
                    entries.push((key, Rc::new(RefCell::new(value))));
                    done = true;
                }
                Ok(Value::Bool(done))
            }
            "map_remove" | "map_get_ref" => {
                let cell = self.arg_cell(&args[0])?;
                let key = deref(&self.eval(&args[1])?);
                let dst = if canon == "map_get_ref" {
                    Some(self.arg_cell(&args[2])?)
                } else {
                    None
                };
                let removed = match &mut *cell.borrow_mut() {
                    Value::Map(entries) => entries
                        .iter()
                        .position(|(k, _)| key_eq(k, &key))
                        .map(|pos| entries.remove(pos).1),
                    _ => None,
                };
                let mut done = false;
                if let Some(slot) = removed {
                    match dst {
                        Some(dst) => {
                            let v = slot.borrow().clone();
                            self.drop_cell(&dst, 0)?;
                            *dst.borrow_mut() = v;
                        }
                        None => self.drop_cell(&slot, 0)?,
                    }
                    done = true;
                }
                Ok(Value::Bool(done))
            }
            // ---- Box / Cell / Pin / Phantom ----
            "box_new" => Ok(Value::Boxed(None)),
            "box_init" | "box_set" => {
                let cell = self.arg_cell(&args[0])?;
                let x = self.eval(&args[1])?.as_int();
                let mut done = false;
                if let Value::Boxed(slot) = &mut *cell.borrow_mut() {
                    if canon == "box_init" || slot.is_some() {
                        *slot = Some(x);
                        done = true;
                    }
                }
                Ok(Value::Bool(done))
            }
            "box_get" => {
                let v = deref(&self.eval(&args[0])?);
                Ok(option_value(match v {
                    Value::Boxed(slot) => slot.map(Value::Int),
                    _ => None,
                }))
            }
            "box_free" => {
                let cell = self.arg_cell(&args[0])?;
                *cell.borrow_mut() = Value::Boxed(None);
                Ok(Value::Int(0))
            }
            "cell_new" => Ok(Value::CellOf(Rc::new(RefCell::new(self.eval(&args[0])?)))),
            "cell_get" => {
                let v = deref(&self.eval(&args[0])?);
                Ok(match v {
                    Value::CellOf(cell) => cell.borrow().clone(),
                    other => other,
                })
            }
            "cell_set" => {
                let v = deref(&self.eval(&args[0])?);
                let x = self.eval(&args[1])?;
                if let Value::CellOf(cell) = v {
                    *cell.borrow_mut() = x;
                }
                Ok(Value::Int(0))
            }
            "pin_mut" => {
                // Pin<&mut T> wraps the reference unchanged.
                self.eval(&args[0])
            }
            "pin_get_mut" | "pin_as_ref" => {
                // &mut Pin<&mut T> -> &mut T: unwrap one level.
                let v = self.eval(&args[0])?;
                Ok(match v {
                    Value::Ref(cell) => cell.borrow().clone(),
                    other => other,
                })
            }
            "pin_box_new" => Ok(Value::Boxed(Some(self.eval(&args[0])?.as_int()))),
            "pin_box_get" => {
                let v = deref(&self.eval(&args[0])?);
                Ok(option_value(match v {
                    Value::Boxed(slot) => slot.map(Value::Int),
                    _ => None,
                }))
            }
            "phantom_data" | "phantom_fn" | "phantom_pinned" => Ok(Value::Unit),
            // ---- math (domain errors are NaN, never a trap) ----
            "math_nan" => Ok(Value::Float(f64::NAN)),
            "math_pi" => Ok(Value::Float(std::f64::consts::PI)),
            "math_e" => Ok(Value::Float(std::f64::consts::E)),
            "math_abs" => Ok(Value::Float(self.eval(&args[0])?.as_float().abs())),
            "math_floor" => Ok(Value::Float(self.eval(&args[0])?.as_float().floor())),
            "math_ceil" => Ok(Value::Float(self.eval(&args[0])?.as_float().ceil())),
            "math_sqrt" => Ok(Value::Float(self.eval(&args[0])?.as_float().sqrt())),
            "math_exp" => Ok(Value::Float(self.eval(&args[0])?.as_float().exp())),
            "math_ln" | "math_log10" => {
                let x = self.eval(&args[0])?.as_float();
                // Pirbaba returns NaN for x <= 0 (Rust ln(0) is -inf).
                let v = if x <= 0.0 {
                    f64::NAN
                } else if canon == "math_ln" {
                    x.ln()
                } else {
                    x.log10()
                };
                Ok(Value::Float(v))
            }
            "math_pow" => {
                let x = self.eval(&args[0])?.as_float();
                let y = self.eval(&args[1])?.as_float();
                Ok(Value::Float(x.powf(y)))
            }
            "math_sin" => Ok(Value::Float(self.eval(&args[0])?.as_float().sin())),
            "math_cos" => Ok(Value::Float(self.eval(&args[0])?.as_float().cos())),
            "math_tan" => Ok(Value::Float(self.eval(&args[0])?.as_float().tan())),
            "math_atan" => Ok(Value::Float(self.eval(&args[0])?.as_float().atan())),
            "math_asin" => Ok(Value::Float(self.eval(&args[0])?.as_float().asin())),
            "math_acos" => Ok(Value::Float(self.eval(&args[0])?.as_float().acos())),
            "math_fact" => {
                let x = self.eval(&args[0])?.as_float();
                let v = if x < 0.0 || x.fract() != 0.0 || x > 170.0 {
                    f64::NAN
                } else {
                    let mut acc = 1.0f64;
                    let mut i = 2.0f64;
                    while i <= x {
                        acc *= i;
                        i += 1.0;
                    }
                    acc
                };
                Ok(Value::Float(v))
            }
            // ---- env (deterministic test environment) ----
            "env_get" | "home_dir" => {
                let name = if canon == "home_dir" {
                    "HOME".to_string()
                } else {
                    String::from_utf8_lossy(&bytes_of(&self.eval(&args[0])?)).into_owned()
                };
                let out = self.arg_cell(&args[args.len() - 1])?;
                match self.env_lookup(&name) {
                    Some(value) => {
                        *out.borrow_mut() = Value::Str(value);
                        Ok(Value::Bool(true))
                    }
                    None => Ok(Value::Bool(false)),
                }
            }
            "temp_dir" => {
                let out = self.arg_cell(&args[0])?;
                let value = self
                    .env_lookup("TMPDIR")
                    .unwrap_or_else(|| b"/tmp".to_vec());
                *out.borrow_mut() = Value::Str(value);
                Ok(Value::Bool(true))
            }
            "env_set" => {
                let name = String::from_utf8_lossy(&bytes_of(&self.eval(&args[0])?)).into_owned();
                let value = bytes_of(&self.eval(&args[1])?);
                Ok(Value::Bool(self.env.set(name, value)))
            }
            "env_remove" => {
                let name = String::from_utf8_lossy(&bytes_of(&self.eval(&args[0])?)).into_owned();
                Ok(Value::Bool(self.env.remove(&name)))
            }
            "env_has" => {
                let name = String::from_utf8_lossy(&bytes_of(&self.eval(&args[0])?)).into_owned();
                Ok(Value::Bool(self.env_lookup(&name).is_some()))
            }
            "env_count" => Ok(Value::Int(self.env.count())),
            "env_vars" => {
                let cell = self.arg_cell(&args[0])?;
                let entries = self.env.vars();
                let count = entries.len() as i64;
                if let Value::Array(elems) = &mut *cell.borrow_mut() {
                    for e in entries {
                        elems.push(Rc::new(RefCell::new(Value::Str(e))));
                    }
                }
                Ok(result_value(Ok(count)))
            }
            "env_overlay_state" => {
                let name = String::from_utf8_lossy(&bytes_of(&self.eval(&args[0])?)).into_owned();
                Ok(Value::Int(self.env.overlay_state(&name)))
            }
            "env_generation" => Ok(Value::Int(self.env.generation)),
            "env_get_ptr" | "env_has_ptr" | "env_overlay_state_ptr" => {
                let ptr = self.eval(&args[0])?.as_int();
                let len = self.eval(&args[1])?.as_int();
                let name_bytes = if len >= 0 {
                    self.raw.load_bytes(ptr, len as usize)?
                } else {
                    Vec::new()
                };
                let name = String::from_utf8_lossy(&name_bytes).into_owned();
                match canon {
                    "env_has_ptr" => Ok(Value::Bool(self.env_lookup(&name).is_some())),
                    "env_overlay_state_ptr" => Ok(Value::Int(self.env.overlay_state(&name))),
                    _ => {
                        let out = self.arg_cell(&args[2])?;
                        match self.env_lookup(&name) {
                            Some(value) => {
                                *out.borrow_mut() = Value::Str(value);
                                Ok(Value::Bool(true))
                            }
                            None => Ok(Value::Bool(false)),
                        }
                    }
                }
            }
            "is_terminal" => {
                let fd = self.eval(&args[0])?.as_int();
                Ok(Value::Bool(is_terminal_fd(fd)))
            }
            "stdin_is_terminal" => Ok(Value::Bool(is_terminal_fd(0))),
            "stdout_is_terminal" => Ok(Value::Bool(is_terminal_fd(1))),
            "stderr_is_terminal" => Ok(Value::Bool(is_terminal_fd(2))),
            "terminal_width" | "terminal_height" => {
                let fd = self.eval(&args[0])?.as_int();
                // No portable winsize without unsafe ioctls; the
                // compiled backend reports the real size. Bad fds
                // report 0 in both (suite-measured contract).
                let _ = fd;
                Ok(Value::Int(0))
            }
            "terminal_raw_enter" | "terminal_raw_restore" => {
                // No tcsetattr without unsafe (0-unsafe rule);
                // compiled std does the real ioctl. False here
                // matches the non-terminal contract.
                let _fd = self.eval(&args[0])?.as_int();
                Ok(Value::Bool(false))
            }
            "terminal_read_key" => {
                let fd = self.eval(&args[0])?.as_int();
                if fd != 0 {
                    Ok(Value::Int(-2))
                } else {
                    Ok(Value::Int(crate::stdrt::read_key_stdin()))
                }
            }
            "terminal_read_key_timeout" => {
                // No poll without unsafe; report timeout.
                let _fd = self.eval(&args[0])?.as_int();
                let _ms = self.eval(&args[1])?.as_int();
                Ok(Value::Int(-1))
            }
            // ---- file (real filesystem) ----
            "file_write" => {
                let path = bytes_of(&self.eval(&args[0])?);
                let content = bytes_of(&self.eval(&args[1])?);
                let r = std::fs::write(path_from_bytes(&path), &content)
                    .map(|()| content.len() as i64)
                    .map_err(|e| -(e.raw_os_error().unwrap_or(1) as i64));
                Ok(result_value(r))
            }
            "file_write_bytes" => {
                let path = bytes_of(&self.eval(&args[0])?);
                let ptr = self.eval(&args[1])?.as_int();
                let len = self.eval(&args[2])?.as_int();
                if len < 0 || (len > 0 && ptr == 0) {
                    return Ok(result_value(Err(-1)));
                }
                let content = self.raw.load_bytes(ptr, len as usize)?;
                let r = std::fs::write(path_from_bytes(&path), &content)
                    .map(|()| content.len() as i64)
                    .map_err(|e| -(e.raw_os_error().unwrap_or(1) as i64));
                Ok(result_value(r))
            }
            "file_read" => {
                let path = bytes_of(&self.eval(&args[0])?);
                let out = self.arg_cell(&args[1])?;
                match std::fs::read(path_from_bytes(&path)) {
                    Ok(bytes) => {
                        let n = bytes.len() as i64;
                        if let Value::Str(cur) = &mut *out.borrow_mut() {
                            cur.extend_from_slice(&bytes);
                        } else {
                            *out.borrow_mut() = Value::Str(bytes);
                        }
                        Ok(result_value(Ok(n)))
                    }
                    Err(e) => Ok(result_value(Err(-(e.raw_os_error().unwrap_or(1) as i64)))),
                }
            }
            "file_exists" => {
                let path = bytes_of(&self.eval(&args[0])?);
                Ok(Value::Bool(path_from_bytes(&path).exists()))
            }
            "file_remove" => {
                let path = bytes_of(&self.eval(&args[0])?);
                Ok(Value::Bool(
                    std::fs::remove_file(path_from_bytes(&path)).is_ok(),
                ))
            }
            // ---- unicode ----
            "unicode_version" => Ok(Value::Str(b"15.0.0".to_vec())),
            "unicode_utf8_len" => {
                let cp = self.eval(&args[0])?.as_int();
                Ok(Value::Int(crate::stdrt::unicode_utf8_len(cp)))
            }
            "unicode_is_alpha" | "unicode_is_digit" | "unicode_is_alnum" | "unicode_is_space"
            | "unicode_is_upper" | "unicode_is_lower" | "unicode_is_mark" | "unicode_is_word" => {
                let cp = self.eval(&args[0])?.as_int();
                let yes = match canon {
                    "unicode_is_alpha" => crate::stdrt::unicode_is_alpha(cp),
                    "unicode_is_digit" => crate::stdrt::unicode_is_digit(cp),
                    "unicode_is_alnum" => crate::stdrt::unicode_is_alnum(cp),
                    "unicode_is_space" => crate::stdrt::unicode_is_space(cp),
                    "unicode_is_upper" => crate::stdrt::unicode_is_upper(cp),
                    "unicode_is_lower" => crate::stdrt::unicode_is_lower(cp),
                    "unicode_is_mark" => crate::stdrt::unicode_is_mark(cp),
                    _ => crate::stdrt::unicode_is_word(cp),
                };
                Ok(Value::Bool(yes))
            }
            "unicode_to_lower" | "unicode_to_upper" => {
                let cp = self.eval(&args[0])?.as_int();
                Ok(Value::Int(if canon == "unicode_to_lower" {
                    crate::stdrt::unicode_to_lower(cp)
                } else {
                    crate::stdrt::unicode_to_upper(cp)
                }))
            }
            "string_lowercase" | "string_uppercase" | "str_lowercase" | "str_uppercase" => {
                let src = bytes_of(&self.eval(&args[0])?);
                let dst = self.arg_cell(&args[1])?;
                let out = crate::stdrt::case_convert(&src, canon.ends_with("uppercase"));
                *dst.borrow_mut() = Value::Str(out);
                Ok(Value::Bool(true))
            }
            "char_width" => {
                let cp = self.eval(&args[0])?.as_int();
                Ok(Value::Int(crate::stdrt::char_width(cp)))
            }
            "grapheme_count" | "str_width" => {
                let src = bytes_of(&self.eval(&args[0])?);
                Ok(Value::Int(if canon == "grapheme_count" {
                    crate::stdrt::grapheme_count(&src)
                } else {
                    crate::stdrt::str_width(&src)
                }))
            }
            "grapheme_next" | "grapheme_width" => {
                let src = bytes_of(&self.eval(&args[0])?);
                let start = self.eval(&args[1])?.as_int();
                Ok(Value::Int(if canon == "grapheme_next" {
                    crate::stdrt::grapheme_next(&src, start)
                } else {
                    crate::stdrt::grapheme_width(&src, start)
                }))
            }
            // ---- raw memory / allocator / atomics ----
            "runtime_cell" => {
                let i = self.eval(&args[0])?.as_int();
                Ok(Value::Int(self.raw.runtime_cell(i)?))
            }
            "load8" | "load64" | "load64_byte" => {
                let p = self.eval(&args[0])?.as_int();
                let o = self.eval(&args[1])?.as_int();
                Ok(Value::Int(match canon {
                    "load8" => self.raw.load8(p, o)?,
                    "load64" => self.raw.load64(p, o)?,
                    _ => self.raw.load64_byte(p, o)?,
                }))
            }
            "store8" | "store64" | "store64_byte" => {
                let p = self.eval(&args[0])?.as_int();
                let o = self.eval(&args[1])?.as_int();
                let v = self.eval(&args[2])?.as_int();
                Ok(Value::Int(match canon {
                    "store8" => self.raw.store8(p, o, v)?,
                    "store64" => self.raw.store64(p, o, v)?,
                    _ => self.raw.store64_byte(p, o, v)?,
                }))
            }
            "str_ptr" => {
                let bytes = bytes_of(&self.eval(&args[0])?);
                Ok(Value::Int(self.raw.str_ptr(&bytes)))
            }
            "memcpy" => {
                let d = self.eval(&args[0])?.as_int();
                let s = self.eval(&args[1])?.as_int();
                let n = self.eval(&args[2])?.as_int();
                Ok(Value::Int(self.raw.memcpy(d, s, n)?))
            }
            "atomic_load" => {
                let p = self.eval(&args[0])?.as_int();
                let o = self.eval(&args[1])?.as_int();
                Ok(Value::Int(self.raw.atomic_load(p, o)?))
            }
            "atomic_store" | "atomic_add" | "atomic_swap" => {
                let p = self.eval(&args[0])?.as_int();
                let o = self.eval(&args[1])?.as_int();
                let v = self.eval(&args[2])?.as_int();
                Ok(Value::Int(match canon {
                    "atomic_store" => self.raw.atomic_store(p, o, v)?,
                    "atomic_add" => self.raw.atomic_add(p, o, v)?,
                    _ => self.raw.atomic_swap(p, o, v)?,
                }))
            }
            "atomic_cas" => {
                let p = self.eval(&args[0])?.as_int();
                let o = self.eval(&args[1])?.as_int();
                let e = self.eval(&args[2])?.as_int();
                let d = self.eval(&args[3])?.as_int();
                Ok(Value::Int(self.raw.atomic_cas(p, o, e, d)?))
            }
            "cpu_pause" | "fence" => Ok(Value::Int(0)),
            "std_alloc" => {
                let n = self.eval(&args[0])?.as_int();
                if let Some(id) = self.vec_data_free.pop() {
                    self.vec_data_alloc.push(id);
                    return Ok(Value::Int(crate::stdrt::ARENA_BASE + id * 16));
                }
                Ok(Value::Int(self.raw.std_alloc(n)))
            }
            "std_free" => {
                let p = self.eval(&args[0])?.as_int();
                let id = (p - crate::stdrt::ARENA_BASE) / 16;
                if (p - crate::stdrt::ARENA_BASE) % 16 == 0 {
                    if let Some(pos) = self.vec_data_alloc.iter().position(|x| *x == id) {
                        self.vec_data_alloc.remove(pos);
                        self.vec_data_free.push(id);
                        return Ok(Value::Int(0));
                    }
                }
                Ok(Value::Int(self.raw.std_free(p)))
            }
            "std_extend" => {
                let p = self.eval(&args[0])?.as_int();
                let o = self.eval(&args[1])?.as_int();
                let n = self.eval(&args[2])?.as_int();
                Ok(Value::Int(self.raw.std_extend(p, o, n)))
            }
            "trap" => Err("trap".to_string()),
            "syscall" | "syscall6" => {
                let mut a = [0i64; 7];
                for (i, arg) in args.iter().enumerate() {
                    a[i] = self.eval(arg)?.as_int();
                }
                self.syscall_model(a)
            }
            "memchr_str" | "memchr_string" | "memchr_string_from" => {
                let bytes = bytes_of(&self.eval(&args[0])?);
                let byte = self.eval(&args[1])?.as_int() as u8;
                let from = if canon == "memchr_string_from" {
                    self.eval(&args[2])?.as_int()
                } else {
                    0
                };
                let start = if from < 0 { 0 } else { from as usize };
                let found = bytes
                    .iter()
                    .skip(start)
                    .position(|&b| b == byte)
                    .map(|i| (start + i) as i64)
                    .unwrap_or(-1);
                Ok(Value::Int(found))
            }
            "memchr_simd" => {
                let p = self.eval(&args[0])?.as_int();
                let len = self.eval(&args[1])?.as_int();
                let byte = self.eval(&args[2])?.as_int() as u8;
                let from = self.eval(&args[3])?.as_int();
                if len < 0 {
                    return Ok(Value::Int(-1));
                }
                let bytes = self.raw.load_bytes(p, len as usize)?;
                let start = if from < 0 { 0 } else { from as usize };
                let found = bytes
                    .iter()
                    .skip(start)
                    .position(|&b| b == byte)
                    .map(|i| (start + i) as i64)
                    .unwrap_or(-1);
                Ok(Value::Int(found))
            }
            "vec_data_ptr" => {
                let cell = self.arg_cell(&args[0])?;
                let key = Rc::as_ptr(&cell) as usize;
                if let Some(&id) = self.vec_data_ids.get(&key) {
                    return Ok(Value::Int(crate::stdrt::ARENA_BASE + id * 16));
                }
                let id = self.vec_data_free.pop().unwrap_or_else(|| {
                    let id = self.next_data_id;
                    self.next_data_id += 1;
                    id
                });
                self.vec_data_ids.insert(key, id);
                Ok(Value::Int(crate::stdrt::ARENA_BASE + id * 16))
            }
            "string_data_ptr" => {
                let bytes = bytes_of(&self.eval(&args[0])?);
                Ok(Value::Int(self.raw.str_ptr(&bytes)))
            }
            // ---- threads (synchronous model, see stdmodel) ----
            "thread_spawn" | "thread_spawn_sized" => {
                let f = deref(&self.eval(&args[0])?);
                let arg = self.eval(&args[1])?;
                if canon == "thread_spawn_sized" {
                    let _ = self.eval(&args[2])?;
                }
                let owner = self.next_owner;
                self.next_owner += 1;
                self.owner_stack.push(owner);
                let result = self.call_value_values(f, vec![arg]);
                self.owner_stack.pop();
                let stored = match result {
                    Ok(v) => Some(v.as_int()),
                    Err(msg) if msg.starts_with(EXIT_MARKER) => return Err(msg),
                    Err(_) => None,
                };
                self.threads.push(stored);
                Ok(Value::Int(self.threads.len() as i64))
            }
            "thread_wrap" => {
                let ctl = self.eval(&args[0])?.as_int();
                Ok(self.make_struct("Thread", vec![("ctl", Value::Int(ctl))]))
            }
            "thread_empty" => Ok(self.make_struct("Thread", vec![("ctl", Value::Int(0))])),
            "thread_join" => {
                let cell = self.arg_cell(&args[0])?;
                let ctl = self.field_int(&cell.borrow().clone(), "ctl");
                self.set_field(&cell, "ctl", Value::Int(0));
                let found = usize::try_from(ctl - 1)
                    .ok()
                    .and_then(|i| self.threads.get_mut(i))
                    .and_then(|slot| slot.take());
                Ok(option_value(found.map(Value::Int)))
            }
            "thread_detach" => {
                let cell = self.arg_cell(&args[0])?;
                let ctl = self.field_int(&cell.borrow().clone(), "ctl");
                self.set_field(&cell, "ctl", Value::Int(0));
                Ok(Value::Bool(ctl != 0))
            }
            "thread_yield" => Ok(Value::Int(0)),
            "thread_sleep_ms" => {
                let ms = self.eval(&args[0])?.as_int();
                if ms > 0 {
                    std::thread::sleep(std::time::Duration::from_millis(ms as u64));
                }
                Ok(Value::Int(0))
            }
            "thread_local_get" => {
                let slot = self.eval(&args[0])?.as_int();
                Ok(Value::Int(
                    *self.tls.get(&(self.owner(), slot)).unwrap_or(&0),
                ))
            }
            "thread_local_set" => {
                let slot = self.eval(&args[0])?.as_int();
                let v = self.eval(&args[1])?.as_int();
                let old = self.tls.insert((self.owner(), slot), v).unwrap_or(0);
                Ok(Value::Int(old))
            }
            "mutex_new" => Ok(self.make_struct("Mutex", vec![("ptr", Value::Int(0))])),
            "mutex_init" => {
                let cell = self.arg_cell(&args[0])?;
                let ptr = self.raw.std_alloc(16);
                self.set_field(&cell, "ptr", Value::Int(ptr));
                Ok(Value::Bool(ptr != 0))
            }
            "mutex_lock" | "mutex_try_lock" => {
                let v = self.eval(&args[0])?;
                let ptr = self.field_int(&v, "ptr");
                if ptr == 0 {
                    return Ok(Value::Bool(false));
                }
                let state = self.raw.load64(ptr, 0)?;
                let holder = self.raw.load64(ptr, 1)?;
                if state == 0 {
                    self.raw.store64(ptr, 0, 1)?;
                    self.raw.store64(ptr, 1, self.owner())?;
                    Ok(Value::Bool(true))
                } else {
                    let _ = holder;
                    Ok(Value::Bool(false))
                }
            }
            "mutex_unlock" => {
                let v = self.eval(&args[0])?;
                let ptr = self.field_int(&v, "ptr");
                if ptr == 0 {
                    return Ok(Value::Bool(false));
                }
                let state = self.raw.load64(ptr, 0)?;
                let holder = self.raw.load64(ptr, 1)?;
                if state == 1 && holder == self.owner() {
                    self.raw.store64(ptr, 0, 0)?;
                    self.raw.store64(ptr, 1, 0)?;
                    Ok(Value::Bool(true))
                } else {
                    Ok(Value::Bool(false))
                }
            }
            "mutex_free" => {
                let cell = self.arg_cell(&args[0])?;
                let ptr = self.field_int(&cell.borrow().clone(), "ptr");
                self.set_field(&cell, "ptr", Value::Int(0));
                Ok(Value::Int(self.raw.std_free(ptr)))
            }
            "atomic_new" => Ok(self.make_struct("Atomic", vec![("ptr", Value::Int(0))])),
            "atomic_init" => {
                let cell = self.arg_cell(&args[0])?;
                let x = self.eval(&args[1])?.as_int();
                let ptr = self.raw.std_alloc(8);
                if ptr != 0 {
                    self.raw.store64(ptr, 0, x)?;
                }
                self.set_field(&cell, "ptr", Value::Int(ptr));
                Ok(Value::Bool(ptr != 0))
            }
            "atomic_get" | "atomic_set" | "atomic_fetch_add" | "atomic_fetch_sub"
            | "atomic_swap_value" => {
                let v = self.eval(&args[0])?;
                let ptr = self.field_int(&v, "ptr");
                if ptr == 0 {
                    return Ok(Value::Int(0));
                }
                if canon == "atomic_get" {
                    return Ok(Value::Int(self.raw.atomic_load(ptr, 0)?));
                }
                let x = self.eval(&args[1])?.as_int();
                Ok(Value::Int(match canon {
                    "atomic_set" | "atomic_swap_value" => self.raw.atomic_store(ptr, 0, x)?,
                    "atomic_fetch_add" => self.raw.atomic_add(ptr, 0, x)?,
                    _ => self.raw.atomic_add(ptr, 0, x.wrapping_neg())?,
                }))
            }
            "atomic_compare_exchange" => {
                let v = self.eval(&args[0])?;
                let ptr = self.field_int(&v, "ptr");
                let expected = self.eval(&args[1])?.as_int();
                let desired = self.eval(&args[2])?.as_int();
                if ptr == 0 {
                    return Ok(Value::Int(0));
                }
                Ok(Value::Int(self.raw.atomic_cas(ptr, 0, expected, desired)?))
            }
            "atomic_free" => {
                let cell = self.arg_cell(&args[0])?;
                let ptr = self.field_int(&cell.borrow().clone(), "ptr");
                self.set_field(&cell, "ptr", Value::Int(0));
                Ok(Value::Int(self.raw.std_free(ptr)))
            }
            "channel_new" => Ok(self.make_struct("Channel", vec![("ptr", Value::Int(0))])),
            "channel_init" => {
                let cell = self.arg_cell(&args[0])?;
                let cap = self.eval(&args[1])?.as_int();
                if cap <= 0 {
                    return Ok(Value::Bool(false));
                }
                let ptr = self.raw.std_alloc(8);
                self.channels
                    .insert(ptr, (std::collections::VecDeque::new(), cap, false));
                self.set_field(&cell, "ptr", Value::Int(ptr));
                Ok(Value::Bool(ptr != 0))
            }
            "channel_send" => {
                let v = self.eval(&args[0])?;
                let ptr = self.field_int(&v, "ptr");
                let x = self.eval(&args[1])?.as_int();
                match self.channels.get_mut(&ptr) {
                    Some((queue, cap, closed)) if !*closed && (queue.len() as i64) < *cap => {
                        queue.push_back(x);
                        Ok(Value::Bool(true))
                    }
                    _ => Ok(Value::Bool(false)),
                }
            }
            "channel_recv" => {
                let v = self.eval(&args[0])?;
                let ptr = self.field_int(&v, "ptr");
                let found = self
                    .channels
                    .get_mut(&ptr)
                    .and_then(|(queue, _, _)| queue.pop_front());
                Ok(option_value(found.map(Value::Int)))
            }
            "channel_close" => {
                let v = self.eval(&args[0])?;
                let ptr = self.field_int(&v, "ptr");
                match self.channels.get_mut(&ptr) {
                    Some((_, _, closed)) => {
                        *closed = true;
                        Ok(Value::Bool(true))
                    }
                    None => Ok(Value::Bool(false)),
                }
            }
            "channel_free" => {
                let cell = self.arg_cell(&args[0])?;
                let ptr = self.field_int(&cell.borrow().clone(), "ptr");
                self.channels.remove(&ptr);
                self.set_field(&cell, "ptr", Value::Int(0));
                Ok(Value::Int(self.raw.std_free(ptr)))
            }
            // ---- iterators (eager, std/vec.prr) ----
            "range_iter" => {
                let cur = self.eval(&args[0])?.as_int();
                let end = self.eval(&args[1])?.as_int();
                Ok(self.make_struct(
                    "RangeIter",
                    vec![("cur", Value::Int(cur)), ("end", Value::Int(end))],
                ))
            }
            "vec_iter" => {
                let v = deref(&self.eval(&args[0])?);
                let items = match v {
                    Value::Array(elems) => {
                        elems.iter().map(|c| c.borrow().clone()).collect::<Vec<_>>()
                    }
                    _ => Vec::new(),
                };
                Ok(self.make_struct(
                    "VecIter",
                    vec![
                        (
                            "items",
                            Value::Array(
                                items
                                    .into_iter()
                                    .map(|v| Rc::new(RefCell::new(v)))
                                    .collect(),
                            ),
                        ),
                        ("idx", Value::Int(0)),
                    ],
                ))
            }
            "iter_map" | "iter_filter" => {
                let it = self.eval(&args[0])?;
                let f = deref(&self.eval(&args[1])?);
                let mut out = Vec::new();
                for item in iter_values(&it) {
                    if canon == "iter_map" {
                        out.push(self.call_value_values(f.clone(), vec![item])?);
                    } else if self
                        .call_value_values(f.clone(), vec![item.clone()])?
                        .truthy()
                    {
                        out.push(item);
                    }
                }
                Ok(Value::Array(
                    out.into_iter().map(|v| Rc::new(RefCell::new(v))).collect(),
                ))
            }
            "iter_fold" => {
                let it = self.eval(&args[0])?;
                let mut acc = self.eval(&args[1])?;
                let f = deref(&self.eval(&args[2])?);
                for item in iter_values(&it) {
                    acc = self.call_value_values(f.clone(), vec![acc, item])?;
                }
                Ok(acc)
            }
            "iter_count" => {
                let it = self.eval(&args[0])?;
                Ok(Value::Int(iter_values(&it).len() as i64))
            }
            "iter_collect" => {
                let it = self.eval(&args[0])?;
                Ok(Value::Array(
                    iter_values(&it)
                        .into_iter()
                        .map(|v| Rc::new(RefCell::new(v)))
                        .collect(),
                ))
            }
            // ---- process ----
            "process_exit" => {
                let code = self.eval(&args[0])?.as_int();
                Err(format!("{EXIT_MARKER}{code}"))
            }
            "process_run" | "process_run_input" | "process_status" => {
                let prog = bytes_of(&self.eval(&args[0])?);
                let pargs = string_vec_of(&self.eval(&args[1])?);
                let (input, out_cell) = if canon == "process_run_input" {
                    (
                        Some(bytes_of(&self.eval(&args[2])?)),
                        Some(self.arg_cell(&args[3])?),
                    )
                } else if canon == "process_run" {
                    (None, Some(self.arg_cell(&args[2])?))
                } else {
                    (None, None)
                };
                match self.process_capture(&prog, &pargs, input.as_deref(), out_cell.is_some()) {
                    Ok((code, out)) => {
                        if let Some(cell) = out_cell {
                            *cell.borrow_mut() = Value::Str(out);
                        }
                        Ok(result_value(Ok(code)))
                    }
                    Err(e) => Ok(result_value(Err(e))),
                }
            }
            "process_spawn" | "process_spawn_capture" => {
                let prog = bytes_of(&self.eval(&args[0])?);
                let pargs = string_vec_of(&self.eval(&args[1])?);
                let cell = self.arg_cell(&args[2])?;
                match self.process_spawn_impl(&prog, &pargs, canon == "process_spawn_capture") {
                    Ok(pid) => {
                        self.set_field(&cell, "pid", Value::Int(pid));
                        self.set_field(
                            &cell,
                            "out_fd",
                            Value::Int(if canon == "process_spawn_capture" {
                                1
                            } else {
                                -1
                            }),
                        );
                        self.set_field(&cell, "in_fd", Value::Int(-1));
                        Ok(result_value(Ok(pid)))
                    }
                    Err(e) => Ok(result_value(Err(e))),
                }
            }
            "child_new" => Ok(self.make_struct(
                "Child",
                vec![
                    ("pid", Value::Int(0)),
                    ("out_fd", Value::Int(-1)),
                    ("in_fd", Value::Int(-1)),
                ],
            )),
            "child_pid" => {
                let v = self.eval(&args[0])?;
                Ok(Value::Int(self.field_int(&v, "pid")))
            }
            "child_read" => {
                use std::io::Read;
                let v = self.eval(&args[0])?;
                let pid = self.field_int(&v, "pid");
                let out = self.arg_cell(&args[1])?;
                let cap = self.eval(&args[2])?.as_int();
                if cap <= 0 {
                    return Ok(result_value(Ok(0)));
                }
                let mut buf = vec![0u8; cap as usize];
                let n = match self.children.get_mut(&pid) {
                    Some(proc) => match &mut proc.stdout {
                        Some(stdout) => stdout.read(&mut buf).unwrap_or(0),
                        None => 0,
                    },
                    None => return Ok(result_value(Err(-10))),
                };
                if let Value::Str(cur) = &mut *out.borrow_mut() {
                    cur.extend_from_slice(&buf[..n]);
                }
                Ok(result_value(Ok(n as i64)))
            }
            "child_wait" => {
                let cell = self.arg_cell(&args[0])?;
                let pid = self.field_int(&cell.borrow().clone(), "pid");
                match self.children.remove(&pid) {
                    Some(mut proc) => {
                        let code = proc.child.wait().map(|s| exit_status_code(&s)).unwrap_or(1);
                        self.set_field(&cell, "pid", Value::Int(0));
                        Ok(result_value(Ok(code)))
                    }
                    None => Ok(result_value(Err(-10))),
                }
            }
            "child_kill" => {
                let v = self.eval(&args[0])?;
                let pid = self.field_int(&v, "pid");
                let sig = self.eval(&args[1])?.as_int();
                if pid <= 0 || !self.children.contains_key(&pid) {
                    return Ok(Value::Bool(false));
                }
                // No libc dependency and zero unsafe: signal via
                // /bin/kill for non-SIGKILL, Child::kill for 9.
                let done = if sig == 9 {
                    self.children
                        .get_mut(&pid)
                        .map(|p| p.child.kill().is_ok())
                        .unwrap_or(false)
                } else {
                    std::process::Command::new("/bin/kill")
                        .arg(format!("-{sig}"))
                        .arg(pid.to_string())
                        .stdout(std::process::Stdio::null())
                        .stderr(std::process::Stdio::null())
                        .status()
                        .map(|s| s.success())
                        .unwrap_or(false)
                };
                Ok(Value::Bool(done))
            }
            // ---- fs ----
            "file_info_new" => Ok(self.make_struct(
                "FileInfo",
                vec![
                    ("mode", Value::Int(0)),
                    ("size", Value::Int(0)),
                    ("mtime", Value::Int(0)),
                    ("ino", Value::Int(0)),
                    ("dev", Value::Int(0)),
                    ("atime", Value::Int(0)),
                    ("ctime", Value::Int(0)),
                ],
            )),
            "file_info" | "file_info_string" => {
                let path = bytes_of(&self.eval(&args[0])?);
                let cell = self.arg_cell(&args[1])?;
                match std::fs::metadata(path_from_bytes(&path)) {
                    Ok(md) => {
                        fill_file_info(self, &cell, &md);
                        Ok(result_value(Ok(0)))
                    }
                    Err(e) => Ok(result_value(Err(-(e.raw_os_error().unwrap_or(1) as i64)))),
                }
            }
            "file_info_is_file" | "file_info_is_dir" | "file_info_is_link" => {
                let v = self.eval(&args[0])?;
                let mode = self.field_int(&v, "mode") & 0o170000;
                Ok(Value::Bool(match canon {
                    "file_info_is_file" => mode == 0o100000,
                    "file_info_is_dir" => mode == 0o040000,
                    _ => mode == 0o120000,
                }))
            }
            "file_info_size" | "file_info_ino" | "file_info_dev" | "file_info_mtime"
            | "file_info_atime" | "file_info_ctime" | "stat_mtime" | "stat_atime"
            | "stat_ctime" => {
                let v = self.eval(&args[0])?;
                let field = match canon {
                    "file_info_size" => "size",
                    "file_info_ino" => "ino",
                    "file_info_dev" => "dev",
                    "file_info_mtime" | "stat_mtime" => "mtime",
                    "file_info_atime" | "stat_atime" => "atime",
                    _ => "ctime",
                };
                Ok(Value::Int(self.field_int(&v, field)))
            }
            "path_is_dir" | "path_is_file" | "path_is_link" => {
                let path = bytes_of(&self.eval(&args[0])?);
                let p = path_from_bytes(&path);
                Ok(Value::Bool(match canon {
                    "path_is_dir" => p.is_dir(),
                    "path_is_file" => p.is_file(),
                    _ => std::fs::symlink_metadata(&p)
                        .map(|m| m.file_type().is_symlink())
                        .unwrap_or(false),
                }))
            }
            "dir_list" | "dir_list_string" => {
                let path = bytes_of(&self.eval(&args[0])?);
                let cell = self.arg_cell(&args[1])?;
                match std::fs::read_dir(path_from_bytes(&path)) {
                    Ok(rd) => {
                        let mut names: Vec<Vec<u8>> = rd
                            .filter_map(|e| e.ok())
                            .map(|e| e.file_name().to_string_lossy().into_owned().into_bytes())
                            .collect();
                        names.sort();
                        let count = names.len() as i64;
                        if let Value::Array(elems) = &mut *cell.borrow_mut() {
                            for n in names {
                                elems.push(Rc::new(RefCell::new(Value::Str(n))));
                            }
                        }
                        Ok(result_value(Ok(count)))
                    }
                    Err(e) => Ok(result_value(Err(-(e.raw_os_error().unwrap_or(1) as i64)))),
                }
            }
            "dir_reader_new" => Ok(self.make_struct("DirReader", vec![("state", Value::Int(0))])),
            "dir_open" => {
                let path = bytes_of(&self.eval(&args[0])?);
                let cell = self.arg_cell(&args[1])?;
                match std::fs::read_dir(path_from_bytes(&path)) {
                    Ok(rd) => {
                        let mut entries: Vec<(Vec<u8>, i64)> = rd
                            .filter_map(|e| e.ok())
                            .map(|e| {
                                #[cfg(unix)]
                                let ino = {
                                    use std::os::unix::fs::DirEntryExt;
                                    e.ino() as i64
                                };
                                #[cfg(not(unix))]
                                let ino = 0i64;
                                (
                                    e.file_name().to_string_lossy().into_owned().into_bytes(),
                                    ino,
                                )
                            })
                            .collect();
                        entries.sort();
                        let handle = self.next_handle;
                        self.next_handle += 1;
                        self.dir_readers.insert(
                            handle,
                            DirState {
                                entries,
                                pos: 0,
                                last_ino: 0,
                            },
                        );
                        self.set_field(&cell, "state", Value::Int(handle));
                        Ok(result_value(Ok(0)))
                    }
                    Err(e) => Ok(result_value(Err(-(e.raw_os_error().unwrap_or(1) as i64)))),
                }
            }
            "dir_next" => {
                let v = self.eval(&args[0])?;
                let handle = self.field_int(&v, "state");
                let out = self.arg_cell(&args[1])?;
                match self.dir_readers.get_mut(&handle) {
                    Some(state) => {
                        if state.pos >= state.entries.len() {
                            Ok(Value::Enum(
                                "Result".to_string(),
                                "Ok".to_string(),
                                Some(Box::new(Value::Bool(false))),
                            ))
                        } else {
                            let (name, ino) = state.entries[state.pos].clone();
                            state.pos += 1;
                            state.last_ino = ino;
                            *out.borrow_mut() = Value::Str(name);
                            Ok(Value::Enum(
                                "Result".to_string(),
                                "Ok".to_string(),
                                Some(Box::new(Value::Bool(true))),
                            ))
                        }
                    }
                    None => Ok(result_value(Err(-9))),
                }
            }
            "dir_entry_ino" => {
                let v = self.eval(&args[0])?;
                let handle = self.field_int(&v, "state");
                Ok(Value::Int(
                    self.dir_readers
                        .get(&handle)
                        .map(|s| s.last_ino)
                        .unwrap_or(0),
                ))
            }
            "dir_close" => {
                let cell = self.arg_cell(&args[0])?;
                let handle = self.field_int(&cell.borrow().clone(), "state");
                self.dir_readers.remove(&handle);
                self.set_field(&cell, "state", Value::Int(0));
                Ok(Value::Int(0))
            }
            "mkdir" | "rmdir" => {
                let path = bytes_of(&self.eval(&args[0])?);
                let r = if canon == "mkdir" {
                    std::fs::create_dir(path_from_bytes(&path))
                } else {
                    std::fs::remove_dir(path_from_bytes(&path))
                };
                match r {
                    Ok(()) => Ok(result_value(Ok(0))),
                    Err(e) => Ok(result_value(Err(-(e.raw_os_error().unwrap_or(1) as i64)))),
                }
            }
            "cwd" => {
                let out = self.arg_cell(&args[0])?;
                match std::env::current_dir() {
                    Ok(p) => {
                        *out.borrow_mut() =
                            Value::Str(p.to_string_lossy().into_owned().into_bytes());
                        Ok(Value::Bool(true))
                    }
                    Err(_) => Ok(Value::Bool(false)),
                }
            }
            "file_reader_new" => Ok(self.make_struct("FileReader", vec![("state", Value::Int(0))])),
            "file_reader_open" => {
                let path = bytes_of(&self.eval(&args[0])?);
                let cell = self.arg_cell(&args[1])?;
                match std::fs::File::open(path_from_bytes(&path)) {
                    Ok(file) => {
                        let handle = self.next_handle;
                        self.next_handle += 1;
                        self.file_readers.insert(handle, file);
                        self.set_field(&cell, "state", Value::Int(handle));
                        Ok(result_value(Ok(0)))
                    }
                    Err(e) => Ok(result_value(Err(-(e.raw_os_error().unwrap_or(1) as i64)))),
                }
            }
            "file_reader_read" => {
                use std::io::Read;
                let v = self.eval(&args[0])?;
                let handle = self.field_int(&v, "state");
                let out = self.arg_cell(&args[1])?;
                let cap = self.eval(&args[2])?.as_int();
                if cap <= 0 {
                    return Ok(result_value(Ok(0)));
                }
                let mut buf = vec![0u8; cap as usize];
                match self.file_readers.get_mut(&handle) {
                    Some(file) => match file.read(&mut buf) {
                        Ok(n) => {
                            *out.borrow_mut() = Value::Str(buf[..n].to_vec());
                            Ok(result_value(Ok(n as i64)))
                        }
                        Err(e) => Ok(result_value(Err(-(e.raw_os_error().unwrap_or(1) as i64)))),
                    },
                    None => Ok(result_value(Err(-9))),
                }
            }
            "file_map_new" => Ok(self.make_struct(
                "FileMap",
                vec![("ptr", Value::Int(0)), ("size", Value::Int(0))],
            )),
            "file_map_open" => {
                let path = bytes_of(&self.eval(&args[0])?);
                let cell = self.arg_cell(&args[1])?;
                match std::fs::read(path_from_bytes(&path)) {
                    Ok(bytes) => {
                        let size = bytes.len() as i64;
                        let handle = self.next_handle;
                        self.next_handle += 1;
                        self.file_maps.insert(handle, bytes);
                        self.set_field(&cell, "ptr", Value::Int(handle));
                        self.set_field(&cell, "size", Value::Int(size));
                        Ok(result_value(Ok(size)))
                    }
                    Err(e) => Ok(result_value(Err(-(e.raw_os_error().unwrap_or(1) as i64)))),
                }
            }
            "file_map_byte" => {
                let v = self.eval(&args[0])?;
                let handle = self.field_int(&v, "ptr");
                let i = self.eval(&args[1])?.as_int();
                let found = self
                    .file_maps
                    .get(&handle)
                    .and_then(|bytes| usize::try_from(i).ok().and_then(|idx| bytes.get(idx)))
                    .map(|b| Value::Int(*b as i64));
                Ok(option_value(found))
            }
            "file_map_copy" => {
                let v = self.eval(&args[0])?;
                let handle = self.field_int(&v, "ptr");
                let start = self.eval(&args[1])?.as_int();
                let len = self.eval(&args[2])?.as_int();
                let out = self.arg_cell(&args[3])?;
                let copied = self.file_maps.get(&handle).and_then(|bytes| {
                    let s = usize::try_from(start).ok()?;
                    let l = usize::try_from(len).ok()?;
                    bytes.get(s..s.checked_add(l)?).map(|b| b.to_vec())
                });
                match copied {
                    Some(bytes) => {
                        *out.borrow_mut() = Value::Str(bytes);
                        Ok(Value::Bool(true))
                    }
                    None => Ok(Value::Bool(false)),
                }
            }
            "args_count" => Ok(Value::Int(1)),
            "arg_len" => {
                let i = self.eval(&args[0])?.as_int();
                Ok(Value::Int(if i == 0 { 7 } else { -1 }))
            }
            "arg_copy" => {
                let i = self.eval(&args[0])?.as_int();
                let out = self.arg_cell(&args[1])?;
                if i == 0 {
                    *out.borrow_mut() = Value::Str(b"pirbaba".to_vec());
                    Ok(Value::Bool(true))
                } else {
                    Ok(Value::Bool(false))
                }
            }
            "arg_eq" => {
                let i = self.eval(&args[0])?.as_int();
                let t = bytes_of(&self.eval(&args[1])?);
                Ok(Value::Bool(i == 0 && t == b"pirbaba"))
            }
            "args_all" => {
                let cell = self.arg_cell(&args[0])?;
                if let Value::Array(elems) = &mut *cell.borrow_mut() {
                    elems.push(Rc::new(RefCell::new(Value::Str(b"pirbaba".to_vec()))));
                }
                Ok(Value::Int(1))
            }
            "signal_ignore" | "signal_default" => {
                let sig = self.eval(&args[0])?.as_int();
                // Interpreters do not install handlers (stated
                // limit); validity matches the product range.
                Ok(Value::Bool((1..64).contains(&sig)))
            }
            "sigpipe_ignore" => Ok(Value::Bool(true)),
            // ---- websocket ----
            "ws_accept_key" => {
                let key = bytes_of(&self.eval(&args[0])?);
                let out = self.arg_cell(&args[1])?;
                *out.borrow_mut() = Value::Str(crate::stdrt::ws_accept_key(&key));
                Ok(Value::Bool(true))
            }
            "ws_encode_frame" => {
                let opcode = self.eval(&args[0])?.as_int();
                let payload = bytes_of(&self.eval(&args[1])?);
                let mask = bytes_of(&self.eval(&args[2])?);
                let out = self.arg_cell(&args[3])?;
                match crate::stdrt::ws_encode_frame(opcode, &payload, &mask) {
                    Some(frame) => {
                        *out.borrow_mut() = Value::Str(frame);
                        Ok(Value::Bool(true))
                    }
                    None => Ok(Value::Bool(false)),
                }
            }
            "ws_client_new" => {
                let handle = self.next_handle;
                self.next_handle += 1;
                self.ws_clients.insert(handle, WsState::default());
                Ok(self.make_struct("WsClient", vec![("state", Value::Int(handle))]))
            }
            "ws_is_connected" | "ws_recv_len" | "ws_last_close_code" => {
                let v = self.eval(&args[0])?;
                let handle = self.field_int(&v, "state");
                let state = self.ws_clients.get(&handle);
                Ok(match canon {
                    "ws_is_connected" => Value::Bool(state.map(|s| s.connected).unwrap_or(false)),
                    "ws_recv_len" => {
                        Value::Int(state.map(|s| s.recv_buf.len() as i64).unwrap_or(0))
                    }
                    _ => Value::Int(state.map(|s| s.last_close_code).unwrap_or(0)),
                })
            }
            "ws_send_text" | "ws_send_ping" => {
                let _ = self.eval(&args[0])?;
                if args.len() > 1 {
                    let _ = self.eval(&args[1])?;
                }
                Ok(Value::Bool(false))
            }
            "ws_recv_message" => {
                let _ = self.eval(&args[0])?;
                Ok(Value::Int(0))
            }
            "ws_close" | "ws_close_with" => {
                let v = self.eval(&args[0])?;
                let handle = self.field_int(&v, "state");
                if canon == "ws_close_with" {
                    let _ = self.eval(&args[1])?;
                }
                match self.ws_clients.get_mut(&handle) {
                    Some(state) => {
                        let was = state.connected;
                        state.connected = false;
                        // close is idempotent-true; close_with on a
                        // disconnected client is false (suite).
                        Ok(Value::Bool(canon == "ws_close" || was))
                    }
                    None => Ok(Value::Bool(false)),
                }
            }
            "ws_send_begin" => {
                let v = self.eval(&args[0])?;
                let handle = self.field_int(&v, "state");
                match self.ws_clients.get_mut(&handle) {
                    Some(state) => {
                        state.send_buf = Some(Vec::new());
                        Ok(Value::Bool(true))
                    }
                    None => Ok(Value::Bool(false)),
                }
            }
            "ws_send_push" => {
                let v = self.eval(&args[0])?;
                let handle = self.field_int(&v, "state");
                let byte = self.eval(&args[1])?.as_int();
                match self.ws_clients.get_mut(&handle) {
                    Some(state) => match &mut state.send_buf {
                        Some(buf) => {
                            buf.push(byte as u8);
                            Ok(Value::Bool(true))
                        }
                        None => Ok(Value::Bool(false)),
                    },
                    None => Ok(Value::Bool(false)),
                }
            }
            "ws_set_path" => {
                let v = self.eval(&args[0])?;
                let handle = self.field_int(&v, "state");
                let path = bytes_of(&self.eval(&args[1])?);
                if !path.starts_with(b"/") {
                    return Ok(Value::Bool(false));
                }
                match self.ws_clients.get_mut(&handle) {
                    Some(state) => {
                        state.path = path;
                        Ok(Value::Bool(true))
                    }
                    None => Ok(Value::Bool(false)),
                }
            }
            "ws_add_header" => {
                let v = self.eval(&args[0])?;
                let handle = self.field_int(&v, "state");
                let header = bytes_of(&self.eval(&args[1])?);
                if !header.contains(&b':') {
                    return Ok(Value::Bool(false));
                }
                match self.ws_clients.get_mut(&handle) {
                    Some(state) => {
                        state.headers.push(header);
                        Ok(Value::Bool(true))
                    }
                    None => Ok(Value::Bool(false)),
                }
            }
            "ws_set_subprotocol" => {
                let v = self.eval(&args[0])?;
                let handle = self.field_int(&v, "state");
                let proto = bytes_of(&self.eval(&args[1])?);
                if proto.contains(&b' ') || proto.is_empty() {
                    return Ok(Value::Bool(false));
                }
                match self.ws_clients.get_mut(&handle) {
                    Some(state) => {
                        state.subprotocol = proto;
                        Ok(Value::Bool(true))
                    }
                    None => Ok(Value::Bool(false)),
                }
            }
            "ws_set_timeout_ms" => {
                let v = self.eval(&args[0])?;
                let handle = self.field_int(&v, "state");
                let ms = self.eval(&args[1])?.as_int();
                if ms < 0 {
                    return Ok(Value::Bool(false));
                }
                match self.ws_clients.get_mut(&handle) {
                    Some(state) => {
                        state.timeout_ms = ms;
                        Ok(Value::Bool(true))
                    }
                    None => Ok(Value::Bool(false)),
                }
            }
            "ws_connect" | "ws_connect_ca" | "ws_reconnect" => {
                let v = self.eval(&args[0])?;
                let handle = self.field_int(&v, "state");
                let url = bytes_of(&self.eval(&args[1])?);
                let mut extra_ok = true;
                if canon == "ws_connect_ca" {
                    let ca = bytes_of(&self.eval(&args[2])?);
                    // Plain ws:// with a CA is rejected; a missing
                    // CA file is rejected (suite-measured).
                    extra_ok = url.starts_with(b"wss://")
                        && std::path::Path::new(&String::from_utf8_lossy(&ca).into_owned())
                            .exists();
                }
                if canon == "ws_reconnect" {
                    // (client, url, attempts, delay_ms, timeout_ms)
                    let attempts = self.eval(&args[2])?.as_int();
                    let _ = self.eval(&args[3])?;
                    let _ = self.eval(&args[4])?;
                    extra_ok = attempts > 0;
                }
                let connected = extra_ok && ws_connect_attempt(&url);
                if let Some(state) = self.ws_clients.get_mut(&handle) {
                    state.connected = connected;
                }
                Ok(Value::Bool(connected))
            }
            // ---- function values / panic recovery ----
            "fn_addr" | "fn_code" => {
                let v = deref(&self.eval(&args[0])?);
                match v {
                    Value::FnRef(name) => {
                        let next = self.fn_addrs.len() as i64 + 1;
                        let addr = *self.fn_addrs.entry(name).or_insert(next);
                        Ok(Value::Int(addr))
                    }
                    _ => Ok(Value::Int(0)),
                }
            }
            "fn_env" => {
                let _ = self.eval(&args[0])?;
                Ok(Value::Int(0))
            }
            "call_ptr0" | "call_ptr1" | "call_ptr2" | "call_ptr3" => {
                let addr = self.eval(&args[0])?.as_int();
                let mut vs = Vec::new();
                for a in &args[1..] {
                    vs.push(self.eval(a)?);
                }
                // call_ptr2(code, env, arg): env word is skipped
                // for plain fn values (closure env not modelled).
                if canon == "call_ptr2" && vs.len() == 2 {
                    vs.remove(0);
                }
                let name = self
                    .fn_addrs
                    .iter()
                    .find(|(_, &a)| a == addr)
                    .map(|(n, _)| n.clone());
                match name {
                    Some(name) => self.call_value_values(Value::FnRef(name), vs),
                    None => Err(format!("call_ptr{addr} unknown function address trap")),
                }
            }
            "catch_unwind" => {
                let f = deref(&self.eval(&args[0])?);
                match self.call_value_values(f, Vec::new()) {
                    Ok(v) => Ok(Value::Enum(
                        "Result".to_string(),
                        "Ok".to_string(),
                        Some(Box::new(v)),
                    )),
                    Err(msg) if msg.starts_with(EXIT_MARKER) => Err(msg),
                    Err(msg) => {
                        let code = msg
                            .strip_prefix("panic(")
                            .and_then(|s| s.strip_suffix(')'))
                            .and_then(|s| s.parse::<i64>().ok())
                            .unwrap_or(101);
                        Ok(result_value(Err(code)))
                    }
                }
            }
            _ => Err(format!(
                "std function `{name}` is not modelled in pirbaba \
                 Phase 2 (diagnostic stub, see docs/STD_FIDELITY.md)"
            )),
        }
    }
}

/// Bytes of a string-ish value (through references); other values use
/// their display form, matching Phase 1 print behaviour.
pub fn bytes_of(v: &Value) -> Vec<u8> {
    match deref(v) {
        Value::Str(bytes) => bytes,
        other => other.display().into_bytes(),
    }
}

/// Elements of a Vec<String> argument as byte strings.
pub fn string_vec_of(v: &Value) -> Vec<Vec<u8>> {
    match deref(v) {
        Value::Array(elems) => elems.iter().map(|c| bytes_of(&c.borrow())).collect(),
        _ => Vec::new(),
    }
}

/// Elements of an iterator value (RangeIter / VecIter / Vec).
pub fn iter_values(v: &Value) -> Vec<Value> {
    match deref(v) {
        Value::Struct(name, fields) if name == "RangeIter" => {
            let get = |field: &str| {
                fields
                    .iter()
                    .find(|(n, _)| n == field)
                    .map(|(_, c)| c.borrow().as_int())
                    .unwrap_or(0)
            };
            (get("cur")..get("end")).map(Value::Int).collect()
        }
        Value::Struct(name, fields) if name == "VecIter" => {
            let idx = fields
                .iter()
                .find(|(n, _)| n == "idx")
                .map(|(_, c)| c.borrow().as_int())
                .unwrap_or(0);
            match fields.iter().find(|(n, _)| n == "items") {
                Some((_, cell)) => match &*cell.borrow() {
                    Value::Array(elems) => elems
                        .iter()
                        .skip(if idx < 0 { 0 } else { idx as usize })
                        .map(|c| c.borrow().clone())
                        .collect(),
                    _ => Vec::new(),
                },
                None => Vec::new(),
            }
        }
        Value::Array(elems) => elems.iter().map(|c| c.borrow().clone()).collect(),
        _ => Vec::new(),
    }
}

/// Fill a FileInfo struct value from host metadata.
fn fill_file_info(interp: &Interp, cell: &Cell, md: &std::fs::Metadata) {
    #[cfg(unix)]
    let (mode, ino, dev, mtime, atime, ctime) = {
        use std::os::unix::fs::MetadataExt;
        (
            md.mode() as i64,
            md.ino() as i64,
            md.dev() as i64,
            md.mtime(),
            md.atime(),
            md.ctime(),
        )
    };
    #[cfg(not(unix))]
    let (mode, ino, dev, mtime, atime, ctime) = (
        if md.is_dir() {
            0o040000
        } else if md.is_file() {
            0o100000
        } else {
            0
        },
        0,
        0,
        0,
        0,
        0,
    );
    interp.set_field(cell, "mode", Value::Int(mode));
    interp.set_field(cell, "size", Value::Int(md.len() as i64));
    interp.set_field(cell, "mtime", Value::Int(mtime));
    interp.set_field(cell, "ino", Value::Int(ino));
    interp.set_field(cell, "dev", Value::Int(dev));
    interp.set_field(cell, "atime", Value::Int(atime));
    interp.set_field(cell, "ctime", Value::Int(ctime));
}

/// WebSocket connect attempt: validate the URL (ws/wss scheme,
/// host, port range, no userinfo/fragment), then for plain ws://
/// make a real TCP connection and HTTP upgrade request; success
/// requires a 101 response. wss:// is not modelled (no TLS) and
/// fails closed. Shared shape with the C backend.
pub fn ws_connect_attempt(url: &[u8]) -> bool {
    use std::io::{Read, Write};
    let text = String::from_utf8_lossy(url).into_owned();
    let (secure, rest) = if let Some(r) = text.strip_prefix("ws://") {
        (false, r)
    } else if let Some(r) = text.strip_prefix("wss://") {
        (true, r)
    } else {
        return false;
    };
    if rest.contains('#') || rest.contains('@') {
        return false;
    }
    let (authority, path) = match rest.find('/') {
        Some(i) => (&rest[..i], &rest[i..]),
        None => (rest, "/"),
    };
    if authority.is_empty() {
        return false;
    }
    let (host, port) = match authority.rsplit_once(':') {
        Some((h, p)) => match p.parse::<u32>() {
            Ok(port) if (1..=65535).contains(&port) => (h, port as u16),
            _ => return false,
        },
        None => (authority, if secure { 443 } else { 80 }),
    };
    if host.is_empty() || secure {
        return false;
    }
    let addr = format!("{host}:{port}");
    let mut stream = match std::net::TcpStream::connect(&addr) {
        Ok(s) => s,
        Err(_) => return false,
    };
    let _ = stream.set_read_timeout(Some(std::time::Duration::from_secs(5)));
    let request = format!(
        "GET {path} HTTP/1.1\r\nHost: {authority}\r\nUpgrade: websocket\r\n\
         Connection: Upgrade\r\nSec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\n\
         Sec-WebSocket-Version: 13\r\n\r\n"
    );
    if stream.write_all(request.as_bytes()).is_err() {
        return false;
    }
    let mut buf = [0u8; 1024];
    match stream.read(&mut buf) {
        Ok(n) => String::from_utf8_lossy(&buf[..n]).contains(" 101"),
        Err(_) => false,
    }
}

/// isatty(fd) for the standard streams; any other fd is not a
/// terminal in the interpreters (compiled backend uses isatty).
pub fn is_terminal_fd(fd: i64) -> bool {
    use std::io::IsTerminal;
    match fd {
        0 => std::io::stdin().is_terminal(),
        1 => std::io::stdout().is_terminal(),
        2 => std::io::stderr().is_terminal(),
        _ => false,
    }
}

/// Process exit code: normal code, or 128+signal (product
/// contract measured by env_term_proc: SIGTERM kill -> 143).
pub fn exit_status_code(status: &std::process::ExitStatus) -> i64 {
    if let Some(code) = status.code() {
        return code as i64;
    }
    #[cfg(unix)]
    {
        use std::os::unix::process::ExitStatusExt;
        if let Some(sig) = status.signal() {
            return 128 + sig as i64;
        }
    }
    1
}

pub fn option_value(v: Option<Value>) -> Value {
    match v {
        Some(inner) => Value::Enum("Option".into(), "Some".into(), Some(Box::new(inner))),
        None => Value::Enum("Option".into(), "None".into(), None),
    }
}

pub fn result_value(r: Result<i64, i64>) -> Value {
    match r {
        Ok(n) => Value::Enum("Result".into(), "Ok".into(), Some(Box::new(Value::Int(n)))),
        Err(e) => Value::Enum("Result".into(), "Err".into(), Some(Box::new(Value::Int(e)))),
    }
}

/// Scalar map-key equality: i64/bool/char keys never collide across
/// kinds (bool true is not i64 1).
fn key_eq(a: &Value, b: &Value) -> bool {
    match (a, b) {
        (Value::Int(x), Value::Int(y)) => x == y,
        (Value::Bool(x), Value::Bool(y)) => x == y,
        (Value::Char(x), Value::Char(y)) => x == y,
        _ => false,
    }
}

/// Decode UTF-8 bytes to chars; each invalid byte becomes one U+FFFD
/// advancing one byte (documented Pirbaba behaviour).
pub fn decode_chars(bytes: &[u8]) -> Vec<char> {
    let mut out = Vec::new();
    let mut rest = bytes;
    while !rest.is_empty() {
        match std::str::from_utf8(rest) {
            Ok(s) => {
                out.extend(s.chars());
                break;
            }
            Err(e) => {
                let valid = e.valid_up_to();
                if valid > 0 {
                    if let Ok(s) = std::str::from_utf8(&rest[..valid]) {
                        out.extend(s.chars());
                    }
                    rest = &rest[valid..];
                } else {
                    out.push('\u{FFFD}');
                    rest = &rest[1..];
                }
            }
        }
    }
    out
}

/// print_f64 shape: fixed 6 decimals, scientific outside
/// 0.0001..1e12, NaN/inf spelled out (exact Pirbaba spelling and
/// scientific digit count are probe items; see fidelity doc).
pub fn format_f64(v: f64) -> String {
    if v.is_nan() {
        "NaN".to_string()
    } else if v.is_infinite() {
        if v > 0.0 {
            "inf".to_string()
        } else {
            "-inf".to_string()
        }
    } else if v == 0.0 || (0.0001..1e12).contains(&v.abs()) {
        format!("{v:.6}")
    } else {
        format!("{v:.6e}")
    }
}

fn path_from_bytes(bytes: &[u8]) -> std::path::PathBuf {
    #[cfg(unix)]
    {
        use std::os::unix::ffi::OsStrExt;
        std::path::PathBuf::from(std::ffi::OsStr::from_bytes(bytes))
    }
    #[cfg(not(unix))]
    {
        std::path::PathBuf::from(String::from_utf8_lossy(bytes).into_owned())
    }
}
/// Score a runtime value against a parameter type for overload
/// resolution (mirrors `ir::overload_score`).
fn value_type_score(v: &Value, ty: &Type) -> i64 {
    match ty {
        Type::Named(name, _) => match (name.as_str(), v) {
            ("i64" | "isize", Value::Int(_)) => 3,
            ("i8" | "i16" | "i32" | "u8" | "u16" | "u32" | "u64" | "usize", Value::Int(_)) => 2,
            ("bool", Value::Bool(_)) => 3,
            ("f64" | "f32", Value::Float(_)) => 3,
            ("char", Value::Char(_)) => 3,
            ("String" | "str", Value::Str(_)) => 3,
            ("Vec", Value::Array(_)) => 3,
            ("Map", Value::Map(_)) => 3,
            ("Box", Value::Boxed(_)) => 3,
            _ => match v {
                Value::Struct(n, _) | Value::Enum(n, _, _) if n == name => 3,
                Value::Ref(cell) => value_type_score(&cell.borrow().clone(), ty).min(2),
                _ if name.len() == 1 && name.chars().all(|c| c.is_ascii_uppercase()) => 1,
                _ => 0,
            },
        },
        Type::Ref(inner, _) | Type::Ptr(inner, _) => match v {
            Value::Ref(cell) => value_type_score(&cell.borrow().clone(), inner),
            _ => value_type_score(v, inner).min(2),
        },
        Type::Slice(_, _) => match v {
            Value::Array(_) | Value::Str(_) => 2,
            _ => 0,
        },
        Type::Array(_, _) => match v {
            Value::Array(_) => 3,
            _ => 0,
        },
        Type::Tuple(_) => match v {
            Value::Tuple(_) => 3,
            _ => 0,
        },
        Type::Unit => match v {
            Value::Unit => 3,
            _ => 0,
        },
        Type::Unknown => 1,
        _ => 0,
    }
}

pub fn deref(v: &Value) -> Value {
    match v {
        Value::Ref(cell) => cell.borrow().clone(),
        Value::Dyn { cell, .. } => cell.borrow().clone(),
        other => other.clone(),
    }
}

/// Follow reference slots to the pointee cell: a receiver place
/// holding `Value::Ref` (e.g. `self` in a &self method) must hand
/// the callee the pointee, not the reference slot itself.
fn unwrap_ref_cell(cell: &Cell) -> Cell {
    let inner = match &*cell.borrow() {
        Value::Ref(inner) => Some(inner.clone()),
        _ => None,
    };
    match inner {
        Some(inner) => unwrap_ref_cell(&inner),
        None => cell.clone(),
    }
}

/// Follow nested dyn wrappers to the concrete receiver cell.
fn unwrap_dyn_cell(cell: &Cell) -> Cell {
    let inner = match &*cell.borrow() {
        Value::Dyn { cell: inner, .. } => Some(inner.clone()),
        _ => None,
    };
    match inner {
        Some(inner) => unwrap_dyn_cell(&inner),
        None => cell.clone(),
    }
}

/// Extract (trait, concrete cell) from a dyn value, possibly behind
/// a reference to the dyn holder.
fn extract_dyn(value: &Value) -> Option<(String, Cell)> {
    match value {
        Value::Dyn {
            trait_name, cell, ..
        } => Some((trait_name.clone(), unwrap_dyn_cell(cell))),
        Value::Ref(cell) => {
            let inner = cell.borrow().clone();
            extract_dyn(&inner)
        }
        _ => None,
    }
}

fn scalar_kind_of_type(ty: &Type) -> ScalarKind {
    match ty {
        Type::Named(n, _) => match n.as_str() {
            "bool" => ScalarKind::Bool,
            "f64" | "f32" => ScalarKind::Float,
            "char" => ScalarKind::Char,
            _ => ScalarKind::Int,
        },
        Type::Unit => ScalarKind::Unit,
        _ => ScalarKind::Int,
    }
}

/// Cancelled-task sentinel: the all-ones word (`-1`, `true` for
/// bool tasks, NaN bits for f64 tasks).
fn cancelled_sentinel(kind: ScalarKind) -> Value {
    match kind {
        ScalarKind::Bool => Value::Bool(true),
        ScalarKind::Float => Value::Float(f64::from_bits(u64::MAX)),
        ScalarKind::Unit => Value::Unit,
        ScalarKind::Int | ScalarKind::Char => Value::Int(-1),
    }
}

fn collect_future_ids(value: &Value, task_ids: &mut Vec<usize>, select_ids: &mut Vec<u64>) {
    match value {
        Value::Task(id) => task_ids.push(*id),
        Value::Future(kind) => {
            if let FutureKind::Select(id, arms) = &**kind {
                select_ids.push(*id);
                for arm in arms {
                    collect_future_ids(arm, task_ids, select_ids);
                }
            }
        }
        _ => {}
    }
}

fn same_future_handle(a: &Value, b: &Value) -> bool {
    match (a, b) {
        (Value::Task(x), Value::Task(y)) => x == y,
        (Value::Future(x), Value::Future(y)) => match (&**x, &**y) {
            (FutureKind::Select(i, _), FutureKind::Select(j, _)) => i == j,
            _ => false,
        },
        _ => false,
    }
}

/// Sized-integer truncation (assembly oracle): storing into an
/// i8/i16/i32/u8/u16/u32 slot wraps to that width, sign-extended
/// for signed types. u64/usize wrap is the identity on i64 bits.
pub fn truncate_sized(name: &str, v: i64) -> Option<i64> {
    Some(match name {
        "i8" => v as i8 as i64,
        "i16" => v as i16 as i64,
        "i32" => v as i32 as i64,
        "u8" => v as u8 as i64,
        "u16" => v as u16 as i64,
        "u32" => v as u32 as i64,
        "u64" | "usize" => v,
        _ => return None,
    })
}

fn compare(l: &Value, r: &Value) -> i32 {
    let l = deref(l);
    let r = deref(r);
    if matches!(l, Value::Float(_)) || matches!(r, Value::Float(_)) {
        let (a, b) = (l.as_float(), r.as_float());
        if a < b {
            -1
        } else if a > b {
            1
        } else if a == b {
            0
        } else {
            2 // NaN unordered: only != holds (assembly oracle)
        }
    } else if let (Value::Str(a), Value::Str(b)) = (&l, &r) {
        match a.cmp(b) {
            std::cmp::Ordering::Less => -1,
            std::cmp::Ordering::Equal => 0,
            std::cmp::Ordering::Greater => 1,
        }
    } else if let (Value::Bool(a), Value::Bool(b)) = (&l, &r) {
        match a.cmp(b) {
            std::cmp::Ordering::Less => -1,
            std::cmp::Ordering::Equal => 0,
            std::cmp::Ordering::Greater => 1,
        }
    } else {
        let (a, b) = (l.as_int(), r.as_int());
        if a < b {
            -1
        } else if a > b {
            1
        } else {
            0
        }
    }
}

fn pattern_matches(pat: &Pattern, v: &Value) -> bool {
    match pat {
        Pattern::Wildcard | Pattern::Binding(_, _) => true,
        Pattern::Literal(e) => match e {
            Expr::Int(n) => v.as_int() == *n,
            Expr::Bool(b) => matches!(v, Value::Bool(x) if x == b),
            Expr::Str(s) => matches!(v, Value::Str(x) if x.as_slice() == s.as_slice()),
            Expr::Char(c) => matches!(v, Value::Char(x) if x == c),
            Expr::Unary(op, inner) if op == "-" => match &**inner {
                Expr::Int(n) => v.as_int() == -*n,
                _ => false,
            },
            _ => false,
        },
        Pattern::Ctor(name, _) => {
            let variant = name.rsplit("::").next().unwrap_or(name);
            matches!(v, Value::Enum(_, var, _) if var == variant)
        }
        Pattern::Tuple(_) => matches!(v, Value::Tuple(_)),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::parser::parse_source;

    #[test]
    fn runs_fib_and_out_param() {
        let src = "fn fib(n: i64) -> i64 { if n < 2 { return n; } return fib(n-1) + fib(n-2); }
                   fn set(p: &mut i64, v: i64) { *p = v; }
                   fn main() -> i64 { let mut x: i64 = 0; set(&mut x, fib(10)); return x; }";
        let prog = parse_source(src).unwrap();
        let result = run(&prog);
        assert_eq!(result.exit_code, 55);
        assert!(result.trap.is_none());
    }

    #[test]
    fn traps_are_errors_not_panics() {
        let prog = parse_source("fn main() -> i64 { return 1 / 0; }").unwrap();
        let result = run(&prog);
        assert_eq!(result.exit_code, 101);
        assert!(result.trap.is_some());
    }

    fn run_src(src: &str) -> RunResult {
        let prog = parse_source(src).expect("parse");
        run(&prog)
    }

    #[test]
    fn rt5_f64_cast_times_call() {
        // RT5: inline cast::<f64>(span) * ratio() must keep the
        // LHS (assembly compilers lost it to a caller-saved xmm;
        // the Rust compiler must agree on the value).
        let src = "fn ratio_of(st: i64) -> f64 { if st == 1 { return 0.5; } return 1.0; }
                   fn floor_i(x: f64) -> i64 { return cast::<i64>(x); }
                   fn main() -> i64 { let span_w: i64 = 9; let st: i64 = 1;
                     let filled: i64 = floor_i(cast::<f64>(span_w) * ratio_of(st));
                     if filled != 4 { return 1; }
                     let f: f64 = cast::<f64>(span_w) * ratio_of(st);
                     if f != 4.5 { return 2; }
                     return 42; }";
        let result = run_src(src);
        assert_eq!(result.exit_code, 42, "trap: {:?}", result.trap);
    }

    #[test]
    fn rt2_width_grapheme_rt3_terminal() {
        let src = "use std; fn main() -> i64 {
          if char_width(20013) != 2 { return 1; }
          if char_width(769) != 0 { return 2; }
          if str_width(\"a\u{4e2d}b\") != 4 { return 3; }
          if grapheme_count(\"hello\") != 5 { return 4; }
          if terminal_raw_enter(9999) { return 5; }
          if terminal_raw_restore(9999) { return 6; }
          if terminal_read_key_timeout(0, 0) != 0 - 1 { return 7; }
          return 42; }";
        let result = run_src(src);
        assert_eq!(result.exit_code, 42, "trap: {:?}", result.trap);
    }

    #[test]
    fn std_map_string_box_vec_pop() {
        let src = "use std; fn main() -> i64 { let mut total: i64 = 0;
          let mut m: Map<i64, i64> = map_new::<i64, i64>();
          let a: i64 = map_init(&mut m);
          if map_put(&mut m, 7, 42) == true { total = total + 1; }
          if map_put(&mut m, 7, 43) == true { total = total + 1; }
          match map_get(&m, 7) { Some(x) => { if x == 43 { total = total + 1; } } None => { } }
          if map_contains(&m, 8) == false { total = total + 1; }
          if map_remove(&mut m, 7) == true { if map_len(&m) == 0 { total = total + 1; } }
          let mut s: String = string_new();
          if string_push_str(&mut s, \"pir\") == true { total = total + 1; }
          if string_push_byte(&mut s, 98) == true { total = total + 1; }
          if string_eq_str(&s, \"pirb\") == true { total = total + 1; }
          if string_char_count(&s) == 4 { total = total + 1; }
          let mut b: Box = box_new();
          if box_init(&mut b, 42) == true { total = total + 1; }
          match box_get(&b) { Some(x) => { if x == 42 { total = total + 1; } } None => { } }
          let mut v: Vec<i64> = vec_new::<i64>();
          let p: i64 = vec_push(&mut v, 9);
          match vec_pop(&mut v) { Some(x) => { if x == 9 { total = total + 1; } } None => { } }
          match vec_pop(&mut v) { Some(x) => { } None => { total = total + 1; } }
          return total; }";
        let result = run_src(src);
        assert_eq!(result.exit_code, 13, "trap: {:?}", result.trap);
    }

    #[test]
    fn std_math_and_env_overlay() {
        let src = "use std; fn main() -> i64 { let mut total: i64 = 0;
          if math_sqrt(144.0) == 12.0 { total = total + 1; }
          if math_pow(2.0, 10.0) == 1024.0 { total = total + 1; }
          if math_floor(0.0 - 1.5) == 0.0 - 2.0 { total = total + 1; }
          if math_ceil(1.5) == 2.0 { total = total + 1; }
          if math_abs(0.0 - 3.0) == 3.0 { total = total + 1; }
          if math_pi() > 3.14 { if math_pi() < 3.15 { total = total + 1; } }
          if env_has(\"PIRBABA_REF_A2\") == false { total = total + 1; }
          if env_set(\"PIRBABA_REF_A2\", \"yes\") == true { total = total + 1; }
          let mut out: String = string_new();
          if env_get(\"PIRBABA_REF_A2\", &mut out) == true {
            if string_eq_str(&out, \"yes\") == true { total = total + 1; } }
          if env_remove(\"PIRBABA_REF_A2\") == true { total = total + 1; }
          if env_has(\"PIRBABA_REF_A2\") == false { total = total + 1; }
          return total; }";
        let result = run_src(src);
        assert_eq!(result.exit_code, 11, "trap: {:?}", result.trap);
    }

    #[test]
    fn std_diagnostic_family_traps_not_panics() {
        let src = "use std; fn main() -> i64 { let x: i64 = json_parse(\"{}\"); return x; }";
        let result = run_src(src);
        assert_eq!(result.exit_code, 101);
        assert!(result.trap.unwrap_or_default().contains("not modelled"));
    }

    #[test]
    fn std_file_roundtrip_real_fs() {
        let path = std::env::temp_dir().join("pirbaba-a2-test.txt");
        let _ = std::fs::remove_file(&path);
        let shown = path.to_string_lossy().replace('\\', "/");
        let src = format!(
            "use std; fn main() -> i64 {{ let mut total: i64 = 0;
              match file_write(\"{shown}\", \"hello\") {{ Ok(n) => {{ if n == 5 {{ total = total + 1; }} }} Err(e) => {{ }} }}
              if file_exists(\"{shown}\") == true {{ total = total + 1; }}
              let mut content: String = string_new();
              match file_read(\"{shown}\", &mut content) {{ Ok(n) => {{ if n == 5 {{ total = total + 1; }} }} Err(e) => {{ }} }}
              if string_eq_str(&content, \"hello\") == true {{ total = total + 1; }}
              if file_remove(\"{shown}\") == true {{ total = total + 1; }}
              return total; }}"
        );
        let result = run_src(&src);
        assert_eq!(result.exit_code, 5, "trap: {:?}", result.trap);
        assert!(!path.exists());
    }

    #[test]
    fn std_banglish_aliases_run() {
        let src = "byabohar std; kaj mul() -> songkhya {
          dhoro bodlano v: vektor<songkhya> = vektor_notun::<songkhya>();
          dhoro p: songkhya = vektor_dhokao(&bodlano v, 42);
          jodi vektor_doirgho(&v) == 1 { ferot 42; }
          ferot 0; }";
        let result = run_src(src);
        assert_eq!(result.exit_code, 42, "trap: {:?}", result.trap);
    }

    #[test]
    fn async_lazy_spawn_and_block_on() {
        // Body must not run until driven: "main" prints before "task".
        let src = "use std;
                   async fn mark(x: i64) -> i64 { println(\"task\"); return x; }
                   fn main() -> i64 {
                     let t: Task<i64> = spawn_task(mark(40));
                     println(\"main\");
                     let v: i64 = block_on(t);
                     return v + 2;
                   }";
        let result = run_src(src);
        assert_eq!(result.exit_code, 42, "{:?}", result.trap);
        assert_eq!(result.stdout, "main\ntask\n");
        // Never driven: body never runs.
        let src = "use std;
                   async fn mark(x: i64) -> i64 { println(\"task\"); return x; }
                   fn main() -> i64 {
                     let fut: Future<i64> = mark(1);
                     forget(fut);
                     return 42;
                   }";
        let result = run_src(src);
        assert_eq!(result.exit_code, 42);
        assert_eq!(result.stdout, "");
    }

    #[test]
    fn async_await_yield_sleep_select_cancel_drop() {
        let src = "async fn f() -> i64 {
                     let a: i64 = await yield_task();
                     let b: i64 = await sleep_task(7);
                     let c: i64 = await ready_task(35);
                     return a + b + c;
                   }
                   fn main() -> i64 { return block_on(f()); }";
        assert_eq!(run_src(src).exit_code, 42);
        // select: ready arm wins over yield; earliest ready wins ties.
        let src = "fn main() -> i64 {
                     let a: i64 = block_on(select2(yield_task(), ready_task(40)));
                     let b: i64 = block_on(select3(ready_task(1), ready_task(2), yield_task()));
                     return a + b + 1;
                   }";
        assert_eq!(run_src(src).exit_code, 42);
        // cancel before drive: body never runs, sentinel -1, second
        // cancel returns 0; cancelling a completed task is a no-op.
        let src = "use std;
                   async fn mark(x: i64) -> i64 { println(\"task\"); return x; }
                   fn main() -> i64 {
                     let t: Task<i64> = spawn_task(mark(9));
                     let c1: i64 = cancel_task(t);
                     let c2: i64 = cancel_task(t);
                     let v: i64 = block_on(t);
                     let u: Task<i64> = spawn_task(mark(3));
                     let w: i64 = block_on(u);
                     let c3: i64 = cancel_task(u);
                     if c1 == 1 { if c2 == 0 { if v == 0 - 1 { if c3 == 0 { return w + 39; } } } }
                     return 1;
                   }";
        let result = run_src(src);
        assert_eq!(result.exit_code, 42, "{:?}", result.trap);
        assert_eq!(result.stdout, "task\n");
        // drop-cancel: spawned task local dropped at scope exit.
        let src = "use std;
                   async fn mark(x: i64) -> i64 { println(\"task\"); return x; }
                   fn main() -> i64 {
                     { let t: Task<i64> = spawn_task(mark(9)); }
                     let u: Task<i64> = spawn_task(mark(42));
                     return block_on(u);
                   }";
        let result = run_src(src);
        assert_eq!(result.exit_code, 42, "{:?}", result.trap);
        assert_eq!(result.stdout, "task\n");
        // forget detaches: task still runs when executor is driven.
        let src = "use std;
                   async fn mark(x: i64) -> i64 { println(\"task\"); return x; }
                   async fn driver() -> i64 { let y: i64 = await yield_task(); return y + 42; }
                   fn main() -> i64 {
                     let t: Task<i64> = spawn_task(mark(9));
                     forget(t);
                     return block_on(driver());
                   }";
        let result = run_src(src);
        assert_eq!(result.exit_code, 42, "{:?}", result.trap);
        assert_eq!(result.stdout, "task\n");
    }

    #[test]
    fn async_nested_await_task_and_returned_handles() {
        let src = "async fn inner(x: i64) -> i64 { return x + 1; }
                   async fn outer(x: i64) -> i64 {
                     let t: Task<i64> = spawn_task(inner(x));
                     let v: i64 = await t;
                     return v * 2;
                   }
                   fn make_task() -> Task<i64> {
                     let t: Task<i64> = spawn_task(inner(20));
                     return t;
                   }
                   fn main() -> i64 {
                     let a: i64 = block_on(outer(10));
                     let b: i64 = block_on(make_task());
                     return a + b - 1;
                   }";
        assert_eq!(run_src(src).exit_code, 42);
    }

    #[test]
    fn dyn_dispatch_uses_trait_impl_not_inherent() {
        let src = "trait Shape { fn area(&self) -> i64; fn grow(&mut self) -> i64; }
                   struct Square { side: i64 }
                   struct Rect { w: i64, h: i64 }
                   impl Square { fn area(&self) -> i64 { return 1000; } }
                   impl Shape for Square {
                     fn area(&self) -> i64 { return self.side * self.side; }
                     fn grow(&mut self) -> i64 { self.side = self.side + 1; return self.side; }
                   }
                   impl Shape for Rect {
                     fn area(&self) -> i64 { return self.w * self.h; }
                     fn grow(&mut self) -> i64 { self.w = self.w + 1; return self.w; }
                   }
                   fn total(d: &dyn Shape) -> i64 { return d.area(); }
                   fn main() -> i64 {
                     let mut sq: Square = Square { side: 5 };
                     let mut rc: Rect = Rect { w: 3, h: 4 };
                     let d: &dyn Shape = &sq;
                     let mut t: i64 = d.area() + total(&rc);
                     let e: &mut dyn Shape = &mut sq;
                     let g: i64 = e.grow();
                     if t == 37 { if g == 6 { if sq.side == 6 { return 42; } } }
                     return 1;
                   }";
        let result = run_src(src);
        assert_eq!(result.exit_code, 42, "{:?}", result.trap);
        // Return-position coercion to &dyn.
        let src = "trait Shape { fn area(&self) -> i64; }
                   struct Square { side: i64 }
                   impl Shape for Square {
                     fn area(&self) -> i64 { return self.side * self.side; }
                   }
                   fn as_shape(sq: &Square) -> &dyn Shape { return sq; }
                   fn main() -> i64 {
                     let sq: Square = Square { side: 6 };
                     let d: &dyn Shape = as_shape(&sq);
                     return d.area() + 6;
                   }";
        assert_eq!(run_src(src).exit_code, 42);
    }
}
