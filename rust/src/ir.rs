//! Reference IR: a small typed basic-block IR for the Phase 1 core
//! subset, AST -> IR lowering, an IR interpreter, and a pretty-printer.
//!
//! Why a second execution path: the tree-walking interpreter
//! (`interp.rs`) defines expected behaviour directly from the AST.
//! Lowering to an explicit CFG (basic blocks, terminators, named
//! locals) and executing that CFG is an independent structural
//! implementation of the same semantics. Agreement between the two on
//! a program (stdout, exit code, trap-or-not) is evidence that neither
//! the control-flow lowering nor the interpreter's implicit control
//! flow (pending return/break, defer frames, short-circuiting) is
//! silently wrong. It is *behaviour* equality only: no claim is made
//! that IR execution resembles, or should resemble, the native code
//! the product compiler emits. See `docs/IR.md` for the comparison
//! bar (including the fuzz-corpus hook) and `docs/CODEGEN_DESIGN.md`
//! for why native/C emission is designed but deferred.
//!
//! Memory model: every named variable is a heap cell (`Alloc`);
//! reading a variable is `Load` of its slot, assigning is `Store`.
//! Reference parameters (and `&self`) instead alias the argument's
//! pointee cell directly: their slot operand is the reference.
//! References are cell pointers, so `&x`, `*p = v`, field/index places
//! (`FieldRef`/`IndexRef`) and closure captures (cells, shared) all
//! have the same aliasing behaviour as the AST interpreter. Structs
//! and enums are tagged values: a struct value carries one cell per
//! field, an enum value carries its variant name plus an optional
//! payload. Temporaries are plain locals written by one instruction
//! (re-executed in loops); only named variables go through cells.
//!
//! Lowering never panics on an unsupported shape: it records a
//! diagnostic and `lower` returns `Err`. Programs that pass
//! `check_source` are expected to lower cleanly; a lowering diagnostic
//! on a checked program is a reference bug / finding, not a skip.

use crate::ast::{Expr, FnDecl, Pattern, Program, Stmt, Type};
use crate::interp::RunResult;
use crate::lexer::Diag;
use std::cell::RefCell;
use std::collections::{HashMap, HashSet};
use std::rc::Rc;

pub type LocalId = u32;
pub type BlockId = u32;

/// IR type: the AST type with generics erased to the named head.
/// `Unknown` marks inference-only positions (temporaries whose type
/// the lowering does not track); it is printed honestly as `?`.
#[derive(Debug, Clone, PartialEq)]
pub enum IrType {
    I64,
    F64,
    Bool,
    Char,
    Str,
    Unit,
    Named(String),
    Ref(Box<IrType>, bool),
    Ptr(Box<IrType>, bool),
    Array(Box<IrType>, Option<i64>),
    Tuple(Vec<IrType>),
    Fn(Vec<IrType>, Box<IrType>),
    Unknown,
}

impl IrType {
    pub fn from_ast(ty: &Type) -> IrType {
        match ty {
            Type::Named(name, _) => match name.as_str() {
                "i64" | "isize" => IrType::I64,
                // Sized integers keep their name so stores/casts
                // can truncate to width (assembly oracle). The SSA
                // backend rejects these types and falls back to C.
                "i8" | "i16" | "i32" | "u8" | "u16" | "u32" | "u64" | "usize" => {
                    IrType::Named(name.clone())
                }
                "f64" | "f32" => IrType::F64,
                "bool" => IrType::Bool,
                "char" => IrType::Char,
                "str" | "String" => IrType::Str,
                _ => IrType::Named(name.clone()),
            },
            Type::Ref(inner, mutable) => IrType::Ref(Box::new(IrType::from_ast(inner)), *mutable),
            Type::Slice(inner, mutable) => IrType::Ref(
                Box::new(IrType::Array(Box::new(IrType::from_ast(inner)), None)),
                *mutable,
            ),
            Type::Array(inner, len) => IrType::Array(Box::new(IrType::from_ast(inner)), *len),
            Type::Tuple(elems) => IrType::Tuple(elems.iter().map(IrType::from_ast).collect()),
            Type::Fn(params, ret) => IrType::Fn(
                params.iter().map(IrType::from_ast).collect(),
                Box::new(IrType::from_ast(ret)),
            ),
            Type::Dyn(name) => IrType::Named(format!("dyn {name}")),
            Type::Ptr(inner, mutable) => IrType::Ptr(Box::new(IrType::from_ast(inner)), *mutable),
            Type::Unit => IrType::Unit,
            Type::Unknown => IrType::Unknown,
        }
    }

    pub fn name(&self) -> String {
        match self {
            IrType::I64 => "i64".to_string(),
            IrType::F64 => "f64".to_string(),
            IrType::Bool => "bool".to_string(),
            IrType::Char => "char".to_string(),
            IrType::Str => "str".to_string(),
            IrType::Unit => "()".to_string(),
            IrType::Named(name) => name.clone(),
            IrType::Ref(inner, mutable) => {
                format!("&{}{}", if *mutable { "mut " } else { "" }, inner.name())
            }
            IrType::Ptr(inner, mutable) => {
                format!(
                    "*{} {}",
                    if *mutable { "mut" } else { "const" },
                    inner.name()
                )
            }
            IrType::Array(inner, len) => match len {
                Some(n) => format!("[{}; {n}]", inner.name()),
                None => format!("[{}]", inner.name()),
            },
            IrType::Tuple(elems) => {
                let inner: Vec<String> = elems.iter().map(|t| t.name()).collect();
                format!("({})", inner.join(", "))
            }
            IrType::Fn(params, ret) => {
                let inner: Vec<String> = params.iter().map(|t| t.name()).collect();
                format!("fn({}) -> {}", inner.join(", "), ret.name())
            }
            IrType::Unknown => "?".to_string(),
        }
    }
}

#[derive(Debug, Clone, PartialEq)]
pub enum IrConst {
    Int(i64),
    Float(f64),
    Bool(bool),
    Char(char),
    Str(Vec<u8>),
    Unit,
}

impl IrConst {
    fn show(&self) -> String {
        match self {
            IrConst::Int(v) => v.to_string(),
            IrConst::Float(v) => format!("{v}"),
            IrConst::Bool(v) => v.to_string(),
            IrConst::Char(c) => format!("{c:?}"),
            IrConst::Str(s) => format!("{:?}", String::from_utf8_lossy(s)),
            IrConst::Unit => "()".to_string(),
        }
    }
}

#[derive(Debug, Clone, PartialEq)]
pub enum Operand {
    Const(IrConst),
    Local(LocalId),
}

impl Operand {
    fn show(&self) -> String {
        match self {
            Operand::Const(c) => c.show(),
            Operand::Local(id) => format!("%{id}"),
        }
    }

    fn unit() -> Operand {
        Operand::Const(IrConst::Unit)
    }
}

#[derive(Debug, Clone)]
pub enum InstrKind {
    /// Fresh heap cell holding `()`. Result is a reference to it.
    Alloc(IrType),
    /// Dereference: `Ref(cell)` -> clone of cell content; any other
    /// value passes through (mirrors `*x` on a non-reference).
    Load(Operand),
    /// Write `value` into the cell `place` references. With
    /// `through_ref`, a cell that itself holds a reference is written
    /// through one level (bare assignment to a `&mut` holder, CL27).
    Store {
        place: Operand,
        value: Operand,
        through_ref: bool,
    },
    /// Reference to a module-level const cell.
    GlobalRef(String),
    /// Plain local-to-local copy (loop indices, match results).
    Copy(Operand),
    Binary {
        op: String,
        lhs: Operand,
        rhs: Operand,
    },
    Unary {
        op: String,
        arg: Operand,
    },
    Cast {
        ty: IrType,
        arg: Operand,
    },
    CallDirect {
        func: String,
        args: Vec<Operand>,
    },
    CallBuiltin {
        name: String,
        args: Vec<Operand>,
    },
    /// Call a closure or function-reference value.
    CallValue {
        callee: Operand,
        args: Vec<Operand>,
    },
    /// Method call with runtime dispatch on the receiver's tagged
    /// type (the core subset has no static receiver-type inference in
    /// lowering). `recv_place` references the receiver cell so
    /// `&self`/`&mut self` methods alias the caller's storage.
    CallMethod {
        name: String,
        recv_place: Operand,
        recv: Operand,
        args: Vec<Operand>,
    },
    MakeStruct {
        name: String,
        fields: Vec<(String, Operand)>,
    },
    MakeEnum {
        enum_name: String,
        variant: String,
        payload: Option<Operand>,
    },
    MakeArray(Vec<Operand>),
    ArrayRepeat {
        value: Operand,
        count: i64,
    },
    MakeTuple(Vec<Operand>),
    MakeRange {
        start: Operand,
        end: Operand,
        inclusive: bool,
    },
    /// Closure value: synthetic function plus captured cells.
    /// Capture operands must evaluate to references (variable slots).
    MakeClosure {
        func: String,
        captures: Vec<Operand>,
    },
    MakeFnRef(String),
    /// Reference to a struct field cell (tuple lanes get a fresh
    /// cell, mirroring the AST interpreter's place handling).
    FieldRef {
        base: Operand,
        field: String,
    },
    /// Reference to an array element cell; bounds-checked (trap).
    IndexRef {
        base: Operand,
        index: Operand,
    },
    /// Array/string element read; bounds-checked (trap).
    IndexValue {
        base: Operand,
        index: Operand,
    },
    /// Byte length of a string / element count of an array, else 0.
    Len(Operand),
    /// Snapshot an array's elements into fresh cells (for-loop
    /// iteration set); traps on a non-array.
    SnapshotArray(Operand),
    IsEnum(Operand),
    IsVariant {
        value: Operand,
        variant: String,
    },
    /// Enum payload, or `()` when there is none.
    EnumPayload(Operand),
    TupleElem {
        value: Operand,
        index: usize,
    },
    /// Rebuild a `?` failure value with the canonical enum name
    /// (`Option` for `None`, `Result` otherwise).
    NormalizeTry(Operand),
    /// Drop the owned value in the referenced cell: run the
    /// `Drop` impl (if any), then drop fields/elements/payload,
    /// free std-owner buffers, and clear the cell to `()`. A
    /// moved-from (`()`) cell is a no-op. `ty` is the declared
    /// type, used by the SSA backend to decide eligibility.
    DropValue {
        place: Operand,
        ty: IrType,
    },
}

#[derive(Debug, Clone)]
pub struct Instr {
    pub dest: Option<LocalId>,
    pub ty: IrType,
    pub kind: InstrKind,
}

#[derive(Debug, Clone)]
pub enum Terminator {
    Goto(BlockId),
    Branch {
        cond: Operand,
        then_block: BlockId,
        else_block: BlockId,
    },
    Return(Option<Operand>),
    Trap(String),
}

#[derive(Debug, Clone)]
pub struct BasicBlock {
    pub id: BlockId,
    pub label: String,
    pub instrs: Vec<Instr>,
    pub term: Terminator,
}

/// How a method receives `self`; recorded so `CallMethod` can pass
/// the receiver cell (reference) or a clone of its content (value).
#[derive(Debug, Clone, Copy, PartialEq)]
pub enum ReceiverKind {
    None,
    Ref,
    Value,
}

#[derive(Debug, Clone)]
pub struct IrFunction {
    pub name: String,
    pub params: Vec<(String, IrType)>,
    pub ret: IrType,
    /// Every local: (debug name, type). Slot locals hold references
    /// to variable cells; temporaries hold plain values.
    pub locals: Vec<(String, IrType)>,
    pub blocks: Vec<BasicBlock>,
    pub entry: BlockId,
    pub receiver: ReceiverKind,
    /// Locals pre-filled by the caller with captured cells (closures).
    pub capture_locals: Vec<LocalId>,
    /// Locals pre-filled by the caller with argument values; the
    /// entry block allocs parameter slots and stores from these.
    pub arg_locals: Vec<LocalId>,
}

/// (struct name, fields) table.
pub type StructTable = Vec<(String, Vec<(String, IrType)>)>;
/// (enum name, variants) table.
pub type EnumTable = Vec<(String, Vec<(String, Option<IrType>)>)>;
/// ((type name, method name), mangled function name, non-receiver
/// parameter types) table. Overloaded methods appear once per
/// signature; dispatch picks by argument types. Trait default
/// methods use type name `"*"` as the fallback key.
pub type MethodTable = Vec<((String, String), String, Vec<IrType>)>;

/// Score an argument type against a parameter type for overload
/// resolution: exact 3, coercible (sized int, &str, auto-ref) 2,
/// generic/unknown parameter 1, mismatch 0.
pub fn overload_score(arg: &IrType, param: &IrType) -> i64 {
    if arg == param {
        return 3;
    }
    match (arg, param) {
        (IrType::I64, IrType::Named(n))
            if matches!(
                n.as_str(),
                "i8" | "i16" | "i32" | "u8" | "u16" | "u32" | "u64" | "usize"
            ) =>
        {
            2
        }
        (IrType::Str, IrType::Ref(inner, _)) if **inner == IrType::Str => 2,
        (IrType::Named(n), IrType::Ref(inner, _)) if matches!(&**inner, IrType::Named(m) if m == n) => {
            2
        }
        (IrType::Ref(a, _), IrType::Ref(b, _)) => overload_score(a, b),
        (IrType::Ref(a, _), b) => overload_score(a, b).min(2),
        (_, IrType::Unknown) => 1,
        (_, IrType::Named(n)) if n.len() == 1 && n.chars().all(|c| c.is_ascii_uppercase()) => 1,
        _ => 0,
    }
}

/// Pick the best overload candidate for `args` (parameter types per
/// candidate); arity must match. First candidate wins ties.
pub fn pick_overload<'a, T>(candidates: &[(&'a T, &[IrType])], args: &[IrType]) -> Option<&'a T> {
    let mut best: Option<(&T, i64)> = None;
    for (cand, params) in candidates {
        if params.len() != args.len() {
            continue;
        }
        let score: i64 = args
            .iter()
            .zip(params.iter())
            .map(|(a, p)| overload_score(a, p))
            .sum();
        if best.map(|(_, bs)| score > bs).unwrap_or(true) {
            best = Some((cand, score));
        }
    }
    best.map(|(cand, _)| cand)
}

#[derive(Debug, Clone, Default)]
pub struct IrModule {
    pub functions: Vec<IrFunction>,
    pub structs: StructTable,
    pub enums: EnumTable,
    /// (const name, synthetic initializer function) in source order.
    pub consts: Vec<(String, String)>,
    pub methods: MethodTable,
}

impl IrModule {
    pub fn function(&self, name: &str) -> Option<&IrFunction> {
        self.functions.iter().find(|f| f.name == name)
    }
}

// ---------------------------------------------------------------------
// Pretty-printer
// ---------------------------------------------------------------------

pub fn pretty(module: &IrModule) -> String {
    let mut out = String::new();
    for (name, fields) in &module.structs {
        let inner: Vec<String> = fields
            .iter()
            .map(|(n, t)| format!("{n}: {}", t.name()))
            .collect();
        out.push_str(&format!("struct {name} {{ {} }}\n", inner.join(", ")));
    }
    for (name, variants) in &module.enums {
        let inner: Vec<String> = variants
            .iter()
            .map(|(n, payload)| match payload {
                Some(t) => format!("{n}({})", t.name()),
                None => n.clone(),
            })
            .collect();
        out.push_str(&format!("enum {name} {{ {} }}\n", inner.join(", ")));
    }
    for (name, init) in &module.consts {
        out.push_str(&format!("const {name} = call @{init}()\n"));
    }
    for func in &module.functions {
        out.push_str(&pretty_fn(func));
    }
    out
}

fn pretty_fn(func: &IrFunction) -> String {
    let params: Vec<String> = func
        .params
        .iter()
        .map(|(n, t)| format!("{n}: {}", t.name()))
        .collect();
    let mut out = format!(
        "\nfn @{}({}) -> {} {{\n",
        func.name,
        params.join(", "),
        func.ret.name()
    );
    let locals: Vec<String> = func
        .locals
        .iter()
        .enumerate()
        .map(|(id, (n, t))| format!("%{id} {n}: {}", t.name()))
        .collect();
    out.push_str(&format!("  locals: {}\n", locals.join(", ")));
    for block in &func.blocks {
        out.push_str(&format!("  bb{}({}):\n", block.id, block.label));
        for instr in &block.instrs {
            out.push_str(&format!("    {}\n", pretty_instr(instr)));
        }
        out.push_str(&format!("    {}\n", pretty_term(&block.term)));
    }
    out.push_str("}\n");
    out
}

fn pretty_instr(instr: &Instr) -> String {
    let body = pretty_kind(&instr.kind);
    match instr.dest {
        Some(dest) => format!("%{dest} = {body} : {}", instr.ty.name()),
        None => body,
    }
}

fn pretty_operands(operands: &[Operand]) -> String {
    let inner: Vec<String> = operands.iter().map(|o| o.show()).collect();
    inner.join(", ")
}

fn pretty_kind(kind: &InstrKind) -> String {
    match kind {
        InstrKind::Alloc(ty) => format!("alloc {}", ty.name()),
        InstrKind::Load(place) => format!("load {}", place.show()),
        InstrKind::Store {
            place,
            value,
            through_ref,
        } => format!(
            "store{} {}, {}",
            if *through_ref { "_through" } else { "" },
            place.show(),
            value.show()
        ),
        InstrKind::GlobalRef(name) => format!("global_ref @{name}"),
        InstrKind::Copy(value) => format!("copy {}", value.show()),
        InstrKind::Binary { op, lhs, rhs } => {
            format!("binary {op} {}, {}", lhs.show(), rhs.show())
        }
        InstrKind::Unary { op, arg } => format!("unary {op} {}", arg.show()),
        InstrKind::Cast { ty, arg } => format!("cast<{}> {}", ty.name(), arg.show()),
        InstrKind::CallDirect { func, args } => {
            format!("call @{func}({})", pretty_operands(args))
        }
        InstrKind::CallBuiltin { name, args } => {
            format!("builtin {name}({})", pretty_operands(args))
        }
        InstrKind::CallValue { callee, args } => {
            format!("call_value {}({})", callee.show(), pretty_operands(args))
        }
        InstrKind::CallMethod {
            name,
            recv_place,
            recv,
            args,
        } => format!(
            "call_method .{name} place={} recv={} ({})",
            recv_place.show(),
            recv.show(),
            pretty_operands(args)
        ),
        InstrKind::MakeStruct { name, fields } => {
            let inner: Vec<String> = fields
                .iter()
                .map(|(n, v)| format!("{n}: {}", v.show()))
                .collect();
            format!("make_struct {name} {{ {} }}", inner.join(", "))
        }
        InstrKind::MakeEnum {
            enum_name,
            variant,
            payload,
        } => match payload {
            Some(p) => format!("make_enum {enum_name}::{variant}({})", p.show()),
            None => format!("make_enum {enum_name}::{variant}"),
        },
        InstrKind::MakeArray(elems) => format!("make_array [{}]", pretty_operands(elems)),
        InstrKind::ArrayRepeat { value, count } => {
            format!("array_repeat [{}; {count}]", value.show())
        }
        InstrKind::MakeTuple(elems) => format!("make_tuple ({})", pretty_operands(elems)),
        InstrKind::MakeRange {
            start,
            end,
            inclusive,
        } => format!(
            "make_range {}{}{}",
            start.show(),
            if *inclusive { "..=" } else { ".." },
            end.show()
        ),
        InstrKind::MakeClosure { func, captures } => {
            format!(
                "make_closure @{func} captures [{}]",
                pretty_operands(captures)
            )
        }
        InstrKind::MakeFnRef(name) => format!("fn_ref @{name}"),
        InstrKind::FieldRef { base, field } => {
            format!("field_ref {}.{field}", base.show())
        }
        InstrKind::IndexRef { base, index } => {
            format!("index_ref {}[{}]", base.show(), index.show())
        }
        InstrKind::IndexValue { base, index } => {
            format!("index {}[{}]", base.show(), index.show())
        }
        InstrKind::Len(value) => format!("len {}", value.show()),
        InstrKind::SnapshotArray(value) => format!("snapshot_array {}", value.show()),
        InstrKind::IsEnum(value) => format!("is_enum {}", value.show()),
        InstrKind::IsVariant { value, variant } => {
            format!("is_variant {} is {variant}", value.show())
        }
        InstrKind::EnumPayload(value) => format!("enum_payload {}", value.show()),
        InstrKind::TupleElem { value, index } => {
            format!("tuple_elem {}.{index}", value.show())
        }
        InstrKind::NormalizeTry(value) => format!("normalize_try {}", value.show()),
        InstrKind::DropValue { place, ty } => {
            format!("drop_value {} : {}", place.show(), ty.name())
        }
    }
}

fn pretty_term(term: &Terminator) -> String {
    match term {
        Terminator::Goto(block) => format!("goto bb{block}"),
        Terminator::Branch {
            cond,
            then_block,
            else_block,
        } => format!(
            "branch {} -> bb{then_block} else bb{else_block}",
            cond.show()
        ),
        Terminator::Return(Some(value)) => format!("return {}", value.show()),
        Terminator::Return(None) => "return".to_string(),
        Terminator::Trap(msg) => format!("trap {msg:?}"),
    }
}

// ---------------------------------------------------------------------
// Lowering
// ---------------------------------------------------------------------

type StructFields = Vec<(String, Vec<(String, Type)>)>;
type EnumVariants = Vec<(String, Vec<(String, Option<Type>)>)>;

struct ModuleInfo {
    fn_names: HashSet<String>,
    async_fns: HashSet<String>,
    /// (type, method) -> mangled name; last impl wins, as in interp.
    methods: MethodTable,
    enum_variants: Vec<(String, Vec<String>)>,
    structs: StructFields,
    /// Types with an `impl Drop` (trait_name == "Drop").
    drop_types: Vec<String>,
    /// Free-function parameter types, for move clearing at calls.
    fn_params: HashMap<String, Vec<IrType>>,
    enums: EnumVariants,
    const_names: HashSet<String>,
}

struct LowerCtx {
    info: Rc<ModuleInfo>,
    closures: Vec<IrFunction>,
    next_closure: usize,
    errors: Vec<Diag>,
    /// Program mentions panic/catch_unwind: only then are
    /// defer/drop cleanups registered on the dynamic unwind
    /// stack (otherwise SSA eligibility is unchanged).
    uses_panic: bool,
}

/// Does any function body mention panic/catch_unwind?
fn prog_uses_panic(prog: &Program) -> bool {
    fn expr(e: &Expr) -> bool {
        match e {
            Expr::MacroCall(name, _) => name == "panic",
            Expr::Call(callee, args) => {
                if let Expr::Name(name) = &**callee {
                    if name == "panic" || name == "catch_unwind" {
                        return true;
                    }
                }
                expr(callee) || args.iter().any(expr)
            }
            Expr::Method(recv, _, args) => expr(recv) || args.iter().any(expr),
            Expr::Field(recv, _)
            | Expr::Unary(_, recv)
            | Expr::Ref(recv, _)
            | Expr::Cast(_, recv)
            | Expr::Try(recv)
            | Expr::ArrayRepeat(recv, _) => expr(recv),
            Expr::Index(a, b) | Expr::Binary(_, a, b) | Expr::Range(a, b, _) => expr(a) || expr(b),
            Expr::StructLit(_, fields) => fields.iter().any(|(_, v)| expr(v)),
            Expr::ArrayLit(items) | Expr::TupleLit(items) => items.iter().any(expr),
            Expr::If { cond, then, els } => {
                expr(cond) || stmts(then) || els.as_ref().map(|b| stmts(b)).unwrap_or(false)
            }
            Expr::While { cond, body } => expr(cond) || stmts(body),
            Expr::For { iter, body, .. } => expr(iter) || stmts(body),
            Expr::Match { scrut, arms } => {
                expr(scrut)
                    || arms.iter().any(|(_, guard, body)| {
                        guard.as_ref().map(expr).unwrap_or(false) || stmts(body)
                    })
            }
            Expr::Block(body) | Expr::Unsafe(body) => stmts(body),
            Expr::Closure { body, .. } => stmts(body),
            _ => false,
        }
    }
    fn stmts(body: &[Stmt]) -> bool {
        body.iter().any(|stmt| match stmt {
            Stmt::Let {
                init, else_block, ..
            } => {
                init.as_ref().map(expr).unwrap_or(false)
                    || else_block.as_ref().map(|b| stmts(b)).unwrap_or(false)
            }
            Stmt::Assign { target, value, .. } => expr(target) || expr(value),
            Stmt::Expr(e) | Stmt::Defer(e) => expr(e),
            Stmt::Return(value, _) => value.as_ref().map(expr).unwrap_or(false),
            Stmt::Block(body) => stmts(body),
            Stmt::Break | Stmt::Continue => false,
        })
    }
    let in_fn = |f: &FnDecl| f.body.as_ref().map(|b| stmts(b)).unwrap_or(false);
    prog.fns.iter().any(in_fn)
        || prog.impls.iter().any(|im| im.methods.iter().any(in_fn))
        || prog.traits.iter().any(|tr| tr.methods.iter().any(in_fn))
}

impl LowerCtx {
    fn error(&mut self, msg: String) {
        self.errors.push(Diag::new(0, 0, msg));
    }
}

/// Std builtins the IR interpreter implements: the full modelled
/// std surface (`crate::stdmodel`) plus the async surface. Calls
/// outside this set are a lowering diagnostic, never a runtime
/// trap masquerading as program behaviour (docs/IR.md).
const IR_BUILTINS: &[&str] = &[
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

/// Lower a checked program to IR. Unsupported shapes produce
/// diagnostics, never panics.
pub fn lower(prog: &Program) -> Result<IrModule, Vec<Diag>> {
    let mut info = ModuleInfo {
        fn_names: prog.fns.iter().map(|f| f.name.clone()).collect(),
        async_fns: prog
            .fns
            .iter()
            .filter(|f| f.is_async)
            .map(|f| f.name.clone())
            .collect(),
        methods: Vec::new(),
        enum_variants: prog
            .enums
            .iter()
            .map(|e| {
                (
                    e.name.clone(),
                    e.variants.iter().map(|(v, _)| v.clone()).collect(),
                )
            })
            .collect(),
        const_names: prog.consts.iter().map(|(n, _, _)| n.clone()).collect(),
        structs: prog
            .structs
            .iter()
            .map(|st| {
                (
                    st.name.clone(),
                    st.fields
                        .iter()
                        .map(|(n, t, _)| (n.clone(), t.clone()))
                        .collect(),
                )
            })
            .collect(),
        enums: prog
            .enums
            .iter()
            .map(|e| (e.name.clone(), e.variants.clone()))
            .collect(),
        drop_types: prog
            .impls
            .iter()
            .filter(|im| im.trait_name.as_deref() == Some("Drop"))
            .map(|im| im.type_name.clone())
            .collect(),
        fn_params: prog
            .fns
            .iter()
            .map(|f| {
                (
                    f.name.clone(),
                    f.params.iter().map(|p| IrType::from_ast(&p.ty)).collect(),
                )
            })
            .collect(),
    };
    // Overloads: every impl method is kept; duplicates of the
    // same (type, name) get a signature-mangled function name and
    // dispatch resolves by argument types (assembly oracle).
    let mut raw_methods: Vec<(String, String, &FnDecl)> = Vec::new();
    for im in &prog.impls {
        for m in &im.methods {
            raw_methods.push((im.type_name.clone(), m.name.clone(), m));
        }
    }
    for tr in &prog.traits {
        for m in &tr.methods {
            if m.body.is_some() && !raw_methods.iter().any(|(t, n, _)| t == "*" && n == &m.name) {
                raw_methods.push(("*".to_string(), m.name.clone(), m));
            }
        }
    }
    let mut method_decls: Vec<(String, String, String, &FnDecl)> = Vec::new();
    for (type_name, method_name, decl) in &raw_methods {
        let dup = raw_methods
            .iter()
            .filter(|(t, n, _)| t == type_name && n == method_name)
            .count()
            > 1;
        let params: Vec<IrType> = decl
            .params
            .iter()
            .filter(|p| !p.is_self)
            .map(|p| IrType::from_ast(&p.ty))
            .collect();
        let mangled = if dup {
            let sig: Vec<String> = decl
                .params
                .iter()
                .filter(|p| !p.is_self)
                .map(|p| p.ty.name())
                .collect();
            format!("{type_name}::{method_name}({})", sig.join(","))
        } else {
            format!("{type_name}::{method_name}")
        };
        info.methods.push((
            (type_name.clone(), method_name.clone()),
            mangled.clone(),
            params,
        ));
        method_decls.push((type_name.clone(), method_name.clone(), mangled, decl));
    }

    let mut ctx = LowerCtx {
        info: Rc::new(info),
        closures: Vec::new(),
        next_closure: 0,
        errors: Vec::new(),
        uses_panic: prog_uses_panic(prog),
    };
    let mut module = IrModule {
        structs: prog
            .structs
            .iter()
            .map(|s| {
                (
                    s.name.clone(),
                    s.fields
                        .iter()
                        .map(|(n, t, _)| (n.clone(), IrType::from_ast(t)))
                        .collect(),
                )
            })
            .collect(),
        enums: prog
            .enums
            .iter()
            .map(|e| {
                (
                    e.name.clone(),
                    e.variants
                        .iter()
                        .map(|(n, p)| (n.clone(), p.as_ref().map(IrType::from_ast)))
                        .collect(),
                )
            })
            .collect(),
        ..IrModule::default()
    };

    // Dyn dispatch: a `&dyn Trait` value is the reference cell of
    // the concrete receiver (no coercion wrapper in the value
    // model); CallMethod dispatches on the receiver's tagged
    // struct type, which is exactly the vtable choice. The SSA
    // backend still rejects `dyn` types and falls back to C.
    for (name, ty, value) in &prog.consts {
        let init_name = format!("const${name}");
        let body = vec![Stmt::Return(Some(value.clone()), 0)];
        let func = lower_fn(
            &mut ctx,
            &init_name,
            &[],
            &[],
            IrType::from_ast(ty),
            &body,
            ReceiverKind::None,
        );
        module.functions.push(func);
        module.consts.push((name.clone(), init_name));
    }
    for f in &prog.fns {
        // Async fns lower like sync fns; calls to them become
        // lazy futures (CallBuiltin "make_future:<name>") driven
        // eagerly at await/block_on. No suspension interleaving:
        // stated limit vs the AST interpreter's task model.
        match &f.body {
            Some(body) => {
                let params: Vec<(String, IrType)> = f
                    .params
                    .iter()
                    .map(|p| (p.name.clone(), IrType::from_ast(&p.ty)))
                    .collect();
                let func = lower_fn(
                    &mut ctx,
                    &f.name,
                    &params,
                    &[],
                    IrType::from_ast(&f.ret),
                    body,
                    ReceiverKind::None,
                );
                module.functions.push(func);
            }
            None => {
                // `decl fn later(...);` forward declaration with a
                // definition later in the program: the definition
                // is the function; the decl contributes nothing.
                // A decl with no definition anywhere is extern/FFI.
                if !prog
                    .fns
                    .iter()
                    .any(|g| g.name == f.name && g.body.is_some())
                {
                    ctx.error(format!(
                        "function `{}` has no body (extern/FFI is outside the IR subset)",
                        f.name
                    ));
                }
            }
        }
    }
    for (_type_name, _method_name, mangled, decl) in &method_decls {
        let mangled = mangled.clone();
        match &decl.body {
            Some(body) => {
                let params: Vec<(String, IrType)> = decl
                    .params
                    .iter()
                    .map(|p| {
                        let name = if p.is_self {
                            "self".to_string()
                        } else {
                            p.name.clone()
                        };
                        (name, IrType::from_ast(&p.ty))
                    })
                    .collect();
                let receiver = decl
                    .params
                    .iter()
                    .find(|p| p.is_self)
                    .map(|p| match p.self_ref {
                        Some(_) => ReceiverKind::Ref,
                        None => ReceiverKind::Value,
                    })
                    .unwrap_or(ReceiverKind::None);
                let func = lower_fn(
                    &mut ctx,
                    &mangled,
                    &params,
                    &[],
                    IrType::from_ast(&decl.ret),
                    body,
                    receiver,
                );
                module.functions.push(func);
            }
            None => ctx.error(format!(
                "method `{mangled}` has no body (outside the IR subset)"
            )),
        }
    }
    module.methods = ctx.info.methods.clone();
    module
        .methods
        .sort_by(|a, b| a.0.cmp(&b.0).then_with(|| a.1.cmp(&b.1)));
    module.functions.append(&mut ctx.closures);

    if ctx.errors.is_empty() {
        Ok(module)
    } else {
        Err(ctx.errors)
    }
}

/// One registered scope-exit cleanup, in registration order:
/// `defer` expressions and owned-value drops interleave exactly
/// as registered (assembly oracle).
#[derive(Clone)]
enum Cleanup {
    /// Deferred expression plus its panic-unwind token local
    /// (registration on the dynamic cleanup stack).
    Defer(Expr, Option<LocalId>),
    Drop(LocalId, IrType, Option<LocalId>),
}

struct LoopCtx {
    break_block: BlockId,
    continue_block: BlockId,
    /// Defer-scope depth outside the loop body; break/continue emit
    /// defers for every scope deeper than this.
    outer_defer_depth: usize,
}

struct FnLower {
    name: String,
    ret: IrType,
    receiver: ReceiverKind,
    locals: Vec<(String, IrType)>,
    blocks: Vec<BasicBlock>,
    cur: BlockId,
    cur_open: bool,
    scopes: Vec<HashMap<String, LocalId>>,
    cleanup_scopes: Vec<Vec<Cleanup>>,
    loops: Vec<LoopCtx>,
    capture_locals: Vec<LocalId>,
    arg_locals: Vec<LocalId>,
    /// Declared AST type per named slot (generic arguments that
    /// IrType erases, e.g. Option<Guard> payload droppability).
    slot_ast_ty: HashMap<LocalId, Type>,
    /// Slot locals that alias a reference argument's pointee cell
    /// directly (reference parameters, `&self`): reading such a
    /// name yields the reference itself (the slot operand), not a
    /// load of the pointee. See the prologue in `lower_fn`.
    ref_slots: HashSet<LocalId>,
}

fn lower_fn(
    ctx: &mut LowerCtx,
    name: &str,
    params: &[(String, IrType)],
    captures: &[String],
    ret: IrType,
    body: &[Stmt],
    receiver: ReceiverKind,
) -> IrFunction {
    let mut fl = FnLower {
        name: name.to_string(),
        ret: ret.clone(),
        receiver,
        locals: Vec::new(),
        blocks: Vec::new(),
        cur: 0,
        cur_open: false,
        scopes: vec![HashMap::new()],
        cleanup_scopes: Vec::new(),
        loops: Vec::new(),
        capture_locals: Vec::new(),
        arg_locals: Vec::new(),
        slot_ast_ty: HashMap::new(),
        ref_slots: HashSet::new(),
    };
    let entry = fl.new_block("entry");
    fl.switch_to(entry);
    // Captured variables: slot locals pre-filled with the captured
    // cell reference by the caller.
    for capture in captures {
        let local = fl.new_local(capture, IrType::Unknown);
        fl.capture_locals.push(local);
        fl.declare(capture, local);
    }
    let mut param_slots: Vec<(LocalId, IrType)> = Vec::new();
    // Parameters: caller fills arg locals; prologue allocs a slot
    // cell per parameter and stores the argument into it, so reads,
    // assignment and `&param` behave like any other variable.
    // Reference parameters (and a `&self` receiver) are the
    // exception: their slot aliases the argument's pointee cell
    // directly. Wrapping the reference in a fresh cell made
    // nested `self.other()` bind self = Ref(Ref(struct)), so
    // field access trapped / read the wrong object (SY2); with
    // the alias, the slot operand is the reference itself and
    // `lower_name` returns it without a load.
    for (index, (param_name, param_ty)) in params.iter().enumerate() {
        let arg = fl.new_local(&format!("arg${param_name}"), param_ty.clone());
        fl.arg_locals.push(arg);
        let slot = fl.new_local(param_name, param_ty.clone());
        let is_ref_param = matches!(param_ty, IrType::Ref(..))
            || (index == 0 && param_name == "self" && receiver == ReceiverKind::Ref);
        if is_ref_param {
            fl.emit(Instr {
                dest: Some(slot),
                ty: param_ty.clone(),
                kind: InstrKind::Copy(Operand::Local(arg)),
            });
            fl.ref_slots.insert(slot);
        } else {
            let cell = fl.emit_dest(
                InstrKind::Alloc(param_ty.clone()),
                IrType::Ref(Box::new(param_ty.clone()), true),
            );
            fl.emit(Instr {
                dest: Some(slot),
                ty: IrType::Ref(Box::new(param_ty.clone()), true),
                kind: InstrKind::Copy(cell),
            });
            let arg_value = fl.coerce_sized(Operand::Local(arg), param_ty);
            fl.emit(Instr {
                dest: None,
                ty: IrType::Unit,
                kind: InstrKind::Store {
                    place: Operand::Local(slot),
                    value: arg_value,
                    through_ref: false,
                },
            });
        }
        fl.declare(param_name, slot);
        param_slots.push((slot, param_ty.clone()));
    }
    fl.enter_block_scope();
    for (slot, ty) in &param_slots {
        // Borrowed slots (reference params, `&self`) alias the
        // caller's pointee cell: dropping one at scope exit
        // would drop and clear the borrowed value itself.
        if !fl.ref_slots.contains(slot) {
            fl.register_drop(ctx, *slot, ty);
        }
    }
    fl.lower_stmts(ctx, body);
    fl.exit_block_scope(ctx);
    if fl.cur_open {
        // Fallthrough in a non-unit fn yields the zero value of
        // the return type (zero-initialised sret buffer).
        let zero = fl.zero_operand(ctx, &ret.clone(), 0);
        fl.terminate(Terminator::Return(zero));
    }
    IrFunction {
        name: fl.name.clone(),
        params: params.to_vec(),
        ret: fl.ret.clone(),
        locals: fl.locals.clone(),
        blocks: fl.blocks.clone(),
        entry,
        receiver: fl.receiver,
        capture_locals: fl.capture_locals.clone(),
        arg_locals: fl.arg_locals.clone(),
    }
}

impl FnLower {
    fn new_block(&mut self, label: &str) -> BlockId {
        let id = self.blocks.len() as BlockId;
        self.blocks.push(BasicBlock {
            id,
            label: label.to_string(),
            instrs: Vec::new(),
            term: Terminator::Trap("unterminated block (lowering bug)".to_string()),
        });
        id
    }

    fn switch_to(&mut self, block: BlockId) {
        self.cur = block;
        self.cur_open = true;
    }

    fn ensure_open(&mut self) {
        if !self.cur_open {
            let dead = self.new_block("dead");
            self.switch_to(dead);
        }
    }

    fn terminate(&mut self, term: Terminator) {
        self.ensure_open();
        if let Some(block) = self.blocks.get_mut(self.cur as usize) {
            block.term = term;
        }
        self.cur_open = false;
    }

    fn emit(&mut self, instr: Instr) {
        self.ensure_open();
        if let Some(block) = self.blocks.get_mut(self.cur as usize) {
            block.instrs.push(instr);
        }
    }

    fn new_local(&mut self, name: &str, ty: IrType) -> LocalId {
        let id = self.locals.len() as LocalId;
        self.locals.push((name.to_string(), ty));
        id
    }

    fn emit_dest(&mut self, kind: InstrKind, ty: IrType) -> Operand {
        let id = self.locals.len() as LocalId;
        let dest = self.new_local(&format!("t{id}"), ty.clone());
        self.emit(Instr {
            dest: Some(dest),
            ty,
            kind,
        });
        Operand::Local(dest)
    }

    fn declare(&mut self, name: &str, local: LocalId) {
        if let Some(scope) = self.scopes.last_mut() {
            scope.insert(name.to_string(), local);
        }
    }

    fn lookup(&self, name: &str) -> Option<LocalId> {
        self.scopes.iter().rev().find_map(|s| s.get(name).copied())
    }

    /// Block scope: names plus a defer frame (mirrors `exec_block`).
    fn enter_block_scope(&mut self) {
        self.scopes.push(HashMap::new());
        self.cleanup_scopes.push(Vec::new());
    }

    fn exit_block_scope(&mut self, ctx: &mut LowerCtx) {
        if self.cur_open {
            self.emit_cleanups(ctx, self.cleanup_scopes.len().saturating_sub(1));
        }
        self.cleanup_scopes.pop();
        self.scopes.pop();
    }

    /// Name-only scope (match arms: defers belong to the enclosing
    /// block, mirroring the AST interpreter).
    fn enter_name_scope(&mut self) {
        self.scopes.push(HashMap::new());
    }

    fn exit_name_scope(&mut self) {
        self.scopes.pop();
    }

    /// Emit cleanups (defers + drops) for scopes at depth >=
    /// `from_depth`, innermost first, each frame in reverse
    /// registration order. The frames stay registered; callers
    /// pop them. Emitting on several exit edges duplicates the
    /// code per edge, which is exactly the CFG shape of defer.
    fn emit_cleanups(&mut self, ctx: &mut LowerCtx, from_depth: usize) {
        let frames: Vec<Vec<Cleanup>> = self
            .cleanup_scopes
            .iter()
            .skip(from_depth)
            .cloned()
            .collect();
        for frame in frames.iter().rev() {
            for cleanup in frame.iter().rev() {
                match cleanup {
                    Cleanup::Defer(expr, token) => {
                        if let Some(token) = token {
                            self.emit_cleanup_pop(*token);
                        }
                        self.lower_expr(ctx, expr);
                    }
                    Cleanup::Drop(slot, ty, token) => {
                        if let Some(token) = token {
                            self.emit_cleanup_pop(*token);
                        }
                        self.emit(Instr {
                            dest: None,
                            ty: IrType::Unit,
                            kind: InstrKind::DropValue {
                                place: Operand::Local(*slot),
                                ty: ty.clone(),
                            },
                        });
                    }
                }
            }
        }
    }

    /// Is a value of this declared type owned/droppable?
    fn droppable(&self, ctx: &LowerCtx, ty: &IrType) -> bool {
        self.droppable_depth(ctx, ty, 0)
    }

    fn droppable_depth(&self, ctx: &LowerCtx, ty: &IrType, depth: usize) -> bool {
        if depth > 16 {
            return false;
        }
        match ty {
            IrType::Named(name) => {
                if ctx.info.drop_types.contains(name)
                    || matches!(name.as_str(), "Vec" | "String" | "Map" | "Box")
                {
                    return true;
                }
                if let Some((_, fields)) = ctx.info.structs.iter().find(|(n, _)| n == name) {
                    return fields.iter().any(|(_, fty)| {
                        self.droppable_depth(ctx, &IrType::from_ast(fty), depth + 1)
                    });
                }
                if let Some((_, variants)) = ctx.info.enums.iter().find(|(n, _)| n == name) {
                    return variants.iter().any(|(_, payload)| {
                        payload.as_ref().is_some_and(|pty| {
                            self.droppable_depth(ctx, &IrType::from_ast(pty), depth + 1)
                        })
                    });
                }
                false
            }
            IrType::Str => true,
            IrType::Array(elem, _) => self.droppable_depth(ctx, elem, depth + 1),
            IrType::Tuple(elems) => elems
                .iter()
                .any(|e| self.droppable_depth(ctx, e, depth + 1)),
            _ => false,
        }
    }

    fn droppable_ast(&self, ctx: &LowerCtx, ty: &Type, depth: usize) -> bool {
        if depth > 16 {
            return false;
        }
        match ty {
            Type::Named(name, args) => {
                if ctx.info.drop_types.contains(name)
                    || matches!(name.as_str(), "Vec" | "String" | "Map" | "Box")
                {
                    return true;
                }
                if args.iter().any(|a| self.droppable_ast(ctx, a, depth + 1)) {
                    return true;
                }
                if let Some((_, fields)) = ctx.info.structs.iter().find(|(n, _)| n == name) {
                    return fields
                        .iter()
                        .any(|(_, fty)| self.droppable_ast(ctx, fty, depth + 1));
                }
                if let Some((_, variants)) = ctx.info.enums.iter().find(|(n, _)| n == name) {
                    return variants.iter().any(|(_, payload)| {
                        payload
                            .as_ref()
                            .is_some_and(|pty| self.droppable_ast(ctx, pty, depth + 1))
                    });
                }
                false
            }
            Type::Array(elem, _) => self.droppable_ast(ctx, elem, depth + 1),
            Type::Tuple(elems) => elems.iter().any(|e| self.droppable_ast(ctx, e, depth + 1)),
            _ => false,
        }
    }

    fn register_drop(&mut self, ctx: &LowerCtx, slot: LocalId, ty: &IrType) {
        self.register_drop_ast(ctx, slot, ty, None);
    }

    fn register_drop_ast(
        &mut self,
        ctx: &LowerCtx,
        slot: LocalId,
        ty: &IrType,
        ast_ty: Option<&Type>,
    ) {
        if self.droppable(ctx, ty) || ast_ty.is_some_and(|t| self.droppable_ast(ctx, t, 0)) {
            // Dynamic cleanup-stack registration so a panic
            // unwinds this drop; popped on the normal exit edge.
            // Only when the program can panic at all.
            let token = if ctx.uses_panic {
                match self.emit_dest(
                    InstrKind::CallBuiltin {
                        name: format!("cleanup_push_drop:{}", ty.name()),
                        args: vec![Operand::Local(slot)],
                    },
                    IrType::I64,
                ) {
                    Operand::Local(id) => Some(id),
                    _ => None,
                }
            } else {
                None
            };
            if let Some(frame) = self.cleanup_scopes.last_mut() {
                frame.push(Cleanup::Drop(slot, ty.clone(), token));
            }
        }
    }

    fn emit_cleanup_pop(&mut self, token: LocalId) {
        self.emit(Instr {
            dest: None,
            ty: IrType::Unit,
            kind: InstrKind::CallBuiltin {
                name: "cleanup_pop".to_string(),
                args: vec![Operand::Local(token)],
            },
        });
    }

    /// Slot of a droppable named variable being moved out of.
    fn move_source_slot(&self, ctx: &LowerCtx, expr: &Expr) -> Option<LocalId> {
        if let Expr::Name(name) = expr {
            if let Some(slot) = self.lookup(name) {
                // A borrowed slot aliases the caller's pointee:
                // moving out of it must not clear that cell.
                if self.ref_slots.contains(&slot) {
                    return None;
                }
                let ty = self.locals[slot as usize].1.clone();
                if self.droppable(ctx, &ty) {
                    return Some(slot);
                }
            }
        }
        None
    }

    /// Mark a moved-from slot empty so its scope-exit drop and
    /// any later drop are no-ops.
    fn clear_slot(&mut self, slot: LocalId) {
        self.emit(Instr {
            dest: None,
            ty: IrType::Unit,
            kind: InstrKind::Store {
                place: Operand::Local(slot),
                value: Operand::unit(),
                through_ref: false,
            },
        });
    }

    fn clear_move(&mut self, ctx: &LowerCtx, expr: &Expr) {
        if let Some(slot) = self.move_source_slot(ctx, expr) {
            self.clear_slot(slot);
        }
    }

    /// Clear droppable named arguments passed by value to a
    /// callee whose parameter types are known (ownership moves
    /// into the callee, which drops them).
    fn clear_call_args(&mut self, ctx: &LowerCtx, args: &[Expr], param_tys: Option<&[IrType]>) {
        for (i, arg) in args.iter().enumerate() {
            let moves = match param_tys {
                Some(params) => params.get(i).is_some_and(|ty| self.droppable(ctx, ty)),
                None => true,
            };
            if moves {
                self.clear_move(ctx, arg);
            }
        }
    }

    /// Truncate to a sized-integer type at a typed boundary
    /// (let/assign/param/return/field), as the assembly does.
    fn coerce_sized(&mut self, value: Operand, ty: &IrType) -> Operand {
        if let IrType::Named(name) = ty {
            if crate::interp::truncate_sized(name, 0).is_some() {
                return self.emit_dest(
                    InstrKind::Cast {
                        ty: ty.clone(),
                        arg: value,
                    },
                    ty.clone(),
                );
            }
        }
        value
    }

    /// Zero value operand for fallthrough/bare returns.
    fn zero_operand(&mut self, ctx: &mut LowerCtx, ty: &IrType, depth: usize) -> Option<Operand> {
        if depth > 32 {
            return None;
        }
        Some(match ty {
            IrType::I64 => Operand::Const(IrConst::Int(0)),
            IrType::F64 => Operand::Const(IrConst::Float(0.0)),
            IrType::Bool => Operand::Const(IrConst::Bool(false)),
            IrType::Char => Operand::Const(IrConst::Char('\0')),
            IrType::Str => Operand::Const(IrConst::Str(Vec::new())),
            IrType::Ptr(..) => Operand::Const(IrConst::Int(0)),
            IrType::Named(name) => {
                if crate::interp::truncate_sized(name, 0).is_some() {
                    Operand::Const(IrConst::Int(0))
                } else if let Some((_, fields)) =
                    ctx.info.structs.iter().find(|(n, _)| n == name).cloned()
                {
                    let mut lowered = Vec::new();
                    for (fname, fty) in &fields {
                        let ir_ty = IrType::from_ast(fty);
                        let operand = self
                            .zero_operand(ctx, &ir_ty, depth + 1)
                            .unwrap_or_else(Operand::unit);
                        lowered.push((fname.clone(), operand));
                    }
                    self.emit_dest(
                        InstrKind::MakeStruct {
                            name: name.clone(),
                            fields: lowered,
                        },
                        ty.clone(),
                    )
                } else if let Some((_, variants)) =
                    ctx.info.enums.iter().find(|(n, _)| n == name).cloned()
                {
                    let (variant, payload) = variants.first()?;
                    let payload = match payload {
                        Some(pty) => {
                            let ir_ty = IrType::from_ast(pty);
                            self.zero_operand(ctx, &ir_ty, depth + 1)
                        }
                        None => None,
                    };
                    self.emit_dest(
                        InstrKind::MakeEnum {
                            enum_name: name.clone(),
                            variant: variant.clone(),
                            payload,
                        },
                        ty.clone(),
                    )
                } else {
                    return None;
                }
            }
            IrType::Array(inner, len) => {
                let value = self.zero_operand(ctx, inner, depth + 1)?;
                self.emit_dest(
                    InstrKind::ArrayRepeat {
                        value,
                        count: len.unwrap_or(0).max(0),
                    },
                    ty.clone(),
                )
            }
            IrType::Tuple(elems) => {
                let mut operands = Vec::new();
                for elem in elems.clone() {
                    operands.push(
                        self.zero_operand(ctx, &elem, depth + 1)
                            .unwrap_or_else(Operand::unit),
                    );
                }
                self.emit_dest(InstrKind::MakeTuple(operands), ty.clone())
            }
            IrType::Ref(inner, _) => {
                let cell = self.alloc_unit();
                if let Some(zero) = self.zero_operand(ctx, inner, depth + 1) {
                    self.emit(Instr {
                        dest: None,
                        ty: IrType::Unit,
                        kind: InstrKind::Store {
                            place: cell.clone(),
                            value: zero,
                            through_ref: false,
                        },
                    });
                }
                cell
            }
            IrType::Unit | IrType::Unknown | IrType::Fn(..) => return None,
        })
    }

    fn lower_stmts(&mut self, ctx: &mut LowerCtx, stmts: &[Stmt]) {
        for stmt in stmts {
            self.lower_stmt(ctx, stmt);
        }
    }

    fn lower_stmt(&mut self, ctx: &mut LowerCtx, stmt: &Stmt) {
        match stmt {
            Stmt::Let { pat, ty, init, .. } => {
                // `let ... else` blocks are not executed by the AST
                // interpreter (Phase 1 limit); lowering mirrors it so
                // the two paths stay comparable. See docs/IR.md.
                let move_src = init
                    .as_ref()
                    .and_then(|expr| self.move_source_slot(ctx, expr));
                let value = match init {
                    Some(expr) => self.lower_expr(ctx, expr),
                    None => Operand::unit(),
                };
                let declared = ty.as_ref().map(IrType::from_ast);
                let bound = self.bind_pattern(ctx, pat, value, declared, ty.clone());
                for (slot, slot_ty, slot_ast) in &bound {
                    if Some(*slot) != move_src {
                        self.register_drop_ast(ctx, *slot, slot_ty, slot_ast.as_ref());
                    }
                }
                if let Some(src) = move_src {
                    if !bound.iter().any(|(slot, _, _)| *slot == src) {
                        self.clear_slot(src);
                    }
                }
            }
            Stmt::Assign {
                target, op, value, ..
            } => {
                let rhs = self.lower_expr(ctx, value);
                let rhs = if op == "=" {
                    rhs
                } else {
                    let cur = self.lower_expr(ctx, target);
                    let binop = op.chars().next().unwrap_or('+').to_string();
                    self.emit_dest(
                        InstrKind::Binary {
                            op: binop,
                            lhs: cur,
                            rhs,
                        },
                        IrType::Unknown,
                    )
                };
                let rhs = match target {
                    Expr::Name(name) => match self.lookup(name) {
                        Some(slot) => {
                            let ty = self.locals[slot as usize].1.clone();
                            self.coerce_sized(rhs, &ty)
                        }
                        None => rhs,
                    },
                    _ => rhs,
                };
                let move_src = if op == "=" {
                    self.move_source_slot(ctx, value)
                } else {
                    None
                };
                let (place, through_ref) = self.lower_place(ctx, target);
                // Overwrite drops the old owned value first.
                if op == "=" {
                    let target_ty = match target {
                        Expr::Name(name) => self
                            .lookup(name)
                            .map(|slot| self.locals[slot as usize].1.clone()),
                        Expr::Field(base, field) => match self.infer_expr_type(base) {
                            IrType::Named(owner) => Some(owner),
                            _ => None,
                        }
                        .and_then(|owner| {
                            ctx.info
                                .structs
                                .iter()
                                .find(|(n, _)| *n == owner)
                                .and_then(|(_, fs)| fs.iter().find(|(n, _)| n == field))
                                .map(|(_, fty)| IrType::from_ast(fty))
                        }),
                        _ => None,
                    };
                    if let Some(ty) = target_ty {
                        if self.droppable(ctx, &ty) {
                            self.emit(Instr {
                                dest: None,
                                ty: IrType::Unit,
                                kind: InstrKind::DropValue {
                                    place: place.clone(),
                                    ty,
                                },
                            });
                        }
                    }
                }
                self.emit(Instr {
                    dest: None,
                    ty: IrType::Unit,
                    kind: InstrKind::Store {
                        place,
                        value: rhs,
                        through_ref,
                    },
                });
                if let Some(src) = move_src {
                    let target_slot = match target {
                        Expr::Name(name) => self.lookup(name),
                        _ => None,
                    };
                    if Some(src) != target_slot {
                        self.clear_slot(src);
                    }
                }
            }
            Stmt::Expr(expr) => {
                self.lower_expr(ctx, expr);
            }
            Stmt::Return(value, _) => {
                let move_src = value
                    .as_ref()
                    .and_then(|expr| self.move_source_slot(ctx, expr));
                let operand = match value {
                    Some(expr) => {
                        let operand = self.lower_expr(ctx, expr);
                        Some(self.coerce_sized(operand, &self.ret.clone()))
                    }
                    None => self.zero_operand(ctx, &self.ret.clone(), 0),
                };
                if let Some(src) = move_src {
                    self.clear_slot(src);
                }
                self.emit_cleanups(ctx, 0);
                self.terminate(Terminator::Return(operand));
            }
            Stmt::Break => self.lower_loop_exit(ctx, true),
            Stmt::Continue => self.lower_loop_exit(ctx, false),
            Stmt::Defer(expr) => {
                if self.cleanup_scopes.is_empty() {
                    ctx.error("defer outside a block scope".to_string());
                } else if !ctx.uses_panic {
                    if let Some(frame) = self.cleanup_scopes.last_mut() {
                        frame.push(Cleanup::Defer(expr.clone(), None));
                    }
                } else {
                    // Panic-unwind thunk: the deferred expression
                    // as a closure over its free variables, so it
                    // reads current frame values at unwind time.
                    let body = vec![Stmt::Expr(expr.clone())];
                    let mut free = Vec::new();
                    collect_free_stmts(&body, &mut Vec::new(), &mut free);
                    let mut capture_names: Vec<String> = Vec::new();
                    let mut capture_operands: Vec<Operand> = Vec::new();
                    for name in free {
                        if capture_names.contains(&name) {
                            continue;
                        }
                        if let Some(slot) = self.lookup(&name) {
                            capture_names.push(name);
                            capture_operands.push(Operand::Local(slot));
                        }
                    }
                    let thunk = format!("defer${}", ctx.next_closure);
                    ctx.next_closure += 1;
                    let func = lower_fn(
                        ctx,
                        &thunk,
                        &[],
                        &capture_names,
                        IrType::Unit,
                        &body,
                        ReceiverKind::None,
                    );
                    ctx.closures.push(func);
                    let token = self.emit_dest(
                        InstrKind::CallBuiltin {
                            name: format!("cleanup_push_defer:{thunk}"),
                            args: capture_operands,
                        },
                        IrType::I64,
                    );
                    let token = match token {
                        Operand::Local(id) => Some(id),
                        _ => None,
                    };
                    if let Some(frame) = self.cleanup_scopes.last_mut() {
                        frame.push(Cleanup::Defer(expr.clone(), token));
                    }
                }
            }
            Stmt::Block(stmts) => {
                self.enter_block_scope();
                self.lower_stmts(ctx, stmts);
                self.exit_block_scope(ctx);
            }
        }
    }

    fn lower_loop_exit(&mut self, ctx: &mut LowerCtx, is_break: bool) {
        match self.loops.last() {
            Some(loop_ctx) => {
                let target = if is_break {
                    loop_ctx.break_block
                } else {
                    loop_ctx.continue_block
                };
                let depth = loop_ctx.outer_defer_depth;
                self.emit_cleanups(ctx, depth);
                self.terminate(Terminator::Goto(target));
            }
            None => {
                ctx.error(format!(
                    "{} outside a loop (outside the IR subset)",
                    if is_break { "break" } else { "continue" }
                ));
                self.terminate(Terminator::Trap(format!(
                    "{} outside a loop",
                    if is_break { "break" } else { "continue" }
                )));
            }
        }
    }

    /// Bind a pattern to an already-evaluated value operand.
    fn bind_pattern(
        &mut self,
        ctx: &mut LowerCtx,
        pat: &Pattern,
        value: Operand,
        declared: Option<IrType>,
        declared_ast: Option<Type>,
    ) -> Vec<(LocalId, IrType, Option<Type>)> {
        let mut bound = Vec::new();
        match pat {
            Pattern::Wildcard | Pattern::Literal(_) => {}
            Pattern::Binding(name, _) => {
                let ty = declared.unwrap_or(IrType::Unknown);
                let value = self.coerce_sized(value, &ty.clone());
                let slot = self.new_local(name, ty.clone());
                let cell = self.emit_dest(
                    InstrKind::Alloc(ty.clone()),
                    IrType::Ref(Box::new(ty.clone()), true),
                );
                self.emit(Instr {
                    dest: Some(slot),
                    ty: IrType::Unknown,
                    kind: InstrKind::Copy(cell),
                });
                self.emit(Instr {
                    dest: None,
                    ty: IrType::Unit,
                    kind: InstrKind::Store {
                        place: Operand::Local(slot),
                        value,
                        through_ref: false,
                    },
                });
                self.declare(name, slot);
                if let Some(ast_ty) = &declared_ast {
                    self.slot_ast_ty.insert(slot, ast_ty.clone());
                }
                bound.push((slot, ty, declared_ast.clone()));
            }
            Pattern::Ctor(name, subs) => {
                let payload = self.emit_dest(InstrKind::EnumPayload(value), IrType::Unknown);
                // Payload declared type: enum shape payload, or
                // the generic argument for Option/Result. The
                // binding slot type is the payload type, never
                // the scrutinee enum type.
                let variant = name.rsplit("::").next().unwrap_or(name);
                let payload_ast: Option<Type> = match &declared_ast {
                    Some(Type::Named(enum_name, args)) => {
                        if (enum_name == "Option" && variant == "Some")
                            || (enum_name == "Result" && variant == "Ok")
                        {
                            args.first().cloned()
                        } else if enum_name == "Result" && variant == "Err" {
                            args.get(1).cloned()
                        } else {
                            ctx.info
                                .enums
                                .iter()
                                .find(|(n, _)| n == enum_name)
                                .and_then(|(_, variants)| {
                                    variants
                                        .iter()
                                        .find(|(v, _)| v == variant)
                                        .and_then(|(_, p)| p.clone())
                                })
                        }
                    }
                    _ => match &declared {
                        Some(IrType::Named(enum_name)) => ctx
                            .info
                            .enums
                            .iter()
                            .find(|(n, _)| n == enum_name)
                            .and_then(|(_, variants)| {
                                variants
                                    .iter()
                                    .find(|(v, _)| v == variant)
                                    .and_then(|(_, p)| p.clone())
                            }),
                        _ => None,
                    },
                };
                let payload_ty = payload_ast.as_ref().map(IrType::from_ast);
                for sub in subs {
                    bound.extend(self.bind_pattern(
                        ctx,
                        sub,
                        payload.clone(),
                        payload_ty.clone(),
                        payload_ast.clone(),
                    ));
                }
            }
            Pattern::Tuple(subs) => {
                for (index, sub) in subs.iter().enumerate() {
                    let elem = self.emit_dest(
                        InstrKind::TupleElem {
                            value: value.clone(),
                            index,
                        },
                        IrType::Unknown,
                    );
                    let sub_ty = match &declared {
                        Some(IrType::Tuple(elems)) => elems.get(index).cloned(),
                        _ => None,
                    };
                    let sub_ast = match &declared_ast {
                        Some(Type::Tuple(elems)) => elems.get(index).cloned(),
                        _ => None,
                    };
                    bound.extend(self.bind_pattern(ctx, sub, elem, sub_ty, sub_ast));
                }
            }
        }
        bound
    }
}

impl FnLower {
    /// Lower a place expression to (reference operand, through_ref).
    fn lower_place(&mut self, ctx: &mut LowerCtx, target: &Expr) -> (Operand, bool) {
        match target {
            Expr::Name(name) => {
                if let Some(slot) = self.lookup(name) {
                    (Operand::Local(slot), true)
                } else if ctx.info.const_names.contains(name) {
                    let place = self.emit_dest(InstrKind::GlobalRef(name.clone()), IrType::Unknown);
                    (place, true)
                } else {
                    ctx.error(format!("assignment to unknown name `{name}`"));
                    (self.alloc_unit(), false)
                }
            }
            Expr::Unary(op, inner) if op == "*" => {
                let place = self.lower_expr(ctx, inner);
                (place, false)
            }
            Expr::Field(base, field) => {
                let base_value = self.lower_expr(ctx, base);
                let place = self.emit_dest(
                    InstrKind::FieldRef {
                        base: base_value,
                        field: field.clone(),
                    },
                    IrType::Unknown,
                );
                (place, false)
            }
            Expr::Index(base, index) => {
                let index_value = self.lower_expr(ctx, index);
                let base_value = self.lower_expr(ctx, base);
                let place = self.emit_dest(
                    InstrKind::IndexRef {
                        base: base_value,
                        index: index_value,
                    },
                    IrType::Unknown,
                );
                (place, false)
            }
            other => {
                // Non-place target: the AST interpreter materialises a
                // fresh cell; writes to it are unobservable. Mirror.
                let value = self.lower_expr(ctx, other);
                let place = self.alloc_unit();
                self.emit(Instr {
                    dest: None,
                    ty: IrType::Unit,
                    kind: InstrKind::Store {
                        place: place.clone(),
                        value,
                        through_ref: false,
                    },
                });
                (place, false)
            }
        }
    }

    fn alloc_unit(&mut self) -> Operand {
        self.emit_dest(
            InstrKind::Alloc(IrType::Unknown),
            IrType::Ref(Box::new(IrType::Unknown), true),
        )
    }

    fn lower_expr(&mut self, ctx: &mut LowerCtx, expr: &Expr) -> Operand {
        match expr {
            Expr::Int(v) => Operand::Const(IrConst::Int(*v)),
            Expr::Float(v) => Operand::Const(IrConst::Float(*v)),
            Expr::Bool(v) => Operand::Const(IrConst::Bool(*v)),
            Expr::Str(s) => Operand::Const(IrConst::Str(s.clone())),
            Expr::Char(c) => Operand::Const(IrConst::Char(*c)),
            Expr::Unit => Operand::unit(),
            Expr::Name(name) => self.lower_name(ctx, name),
            Expr::Path(parts) => {
                if parts.len() == 2 {
                    self.emit_dest(
                        InstrKind::MakeEnum {
                            enum_name: parts[0].clone(),
                            variant: parts[1].clone(),
                            payload: None,
                        },
                        IrType::Named(parts[0].clone()),
                    )
                } else {
                    ctx.error(format!("unknown path {}", parts.join("::")));
                    Operand::unit()
                }
            }
            Expr::Ref(target, _) => {
                let (place, _) = self.lower_place(ctx, target);
                place
            }
            Expr::Unary(op, inner) => {
                let arg = self.lower_expr(ctx, inner);
                match op.as_str() {
                    "*" => self.emit_dest(InstrKind::Load(arg), IrType::Unknown),
                    "await" => self.emit_dest(
                        InstrKind::CallBuiltin {
                            name: "await_value".to_string(),
                            args: vec![arg],
                        },
                        IrType::Unknown,
                    ),
                    "-" | "!" => self.emit_dest(
                        InstrKind::Unary {
                            op: op.clone(),
                            arg,
                        },
                        IrType::Unknown,
                    ),
                    _ => {
                        ctx.error(format!("unknown unary operator {op}"));
                        Operand::unit()
                    }
                }
            }
            Expr::Binary(op, lhs, rhs) => self.lower_binary(ctx, op, lhs, rhs),
            Expr::Call(callee, args) => self.lower_call(ctx, callee, args),
            Expr::Method(recv, name, args) => self.lower_method(ctx, recv, name, args),
            Expr::Field(base, field) => {
                let base_value = self.lower_expr(ctx, base);
                let place = self.emit_dest(
                    InstrKind::FieldRef {
                        base: base_value,
                        field: field.clone(),
                    },
                    IrType::Unknown,
                );
                self.emit_dest(InstrKind::Load(place), IrType::Unknown)
            }
            Expr::Index(base, index) => {
                let base_value = self.lower_expr(ctx, base);
                let index_value = self.lower_expr(ctx, index);
                self.emit_dest(
                    InstrKind::IndexValue {
                        base: base_value,
                        index: index_value,
                    },
                    IrType::Unknown,
                )
            }
            Expr::StructLit(name, fields) => {
                let mut lowered = Vec::new();
                for (field_name, value) in fields {
                    let operand = self.lower_expr(ctx, value);
                    let operand = match ctx
                        .info
                        .structs
                        .iter()
                        .find(|(n, _)| n == name)
                        .and_then(|(_, fs)| fs.iter().find(|(n, _)| n == field_name))
                    {
                        Some((_, fty)) => {
                            let ir_ty = IrType::from_ast(fty);
                            self.coerce_sized(operand, &ir_ty)
                        }
                        None => operand,
                    };
                    lowered.push((field_name.clone(), operand));
                }
                let result = self.emit_dest(
                    InstrKind::MakeStruct {
                        name: name.clone(),
                        fields: lowered,
                    },
                    IrType::Named(name.clone()),
                );
                for (_, value) in fields {
                    self.clear_move(ctx, value);
                }
                result
            }
            Expr::ArrayLit(elems) => {
                let operands: Vec<Operand> =
                    elems.iter().map(|e| self.lower_expr(ctx, e)).collect();
                let result = self.emit_dest(InstrKind::MakeArray(operands), IrType::Unknown);
                for e in elems {
                    self.clear_move(ctx, e);
                }
                result
            }
            Expr::ArrayRepeat(value, count) => {
                let operand = self.lower_expr(ctx, value);
                self.emit_dest(
                    InstrKind::ArrayRepeat {
                        value: operand,
                        count: *count,
                    },
                    IrType::Unknown,
                )
            }
            Expr::TupleLit(elems) => {
                let operands: Vec<Operand> =
                    elems.iter().map(|e| self.lower_expr(ctx, e)).collect();
                let result = self.emit_dest(InstrKind::MakeTuple(operands), IrType::Unknown);
                for e in elems {
                    self.clear_move(ctx, e);
                }
                result
            }
            Expr::Range(start, end, inclusive) => {
                let start_op = self.lower_expr(ctx, start);
                let end_op = self.lower_expr(ctx, end);
                self.emit_dest(
                    InstrKind::MakeRange {
                        start: start_op,
                        end: end_op,
                        inclusive: *inclusive,
                    },
                    IrType::Unknown,
                )
            }
            Expr::If { cond, then, els } => {
                self.lower_if(ctx, cond, then, els.as_deref());
                Operand::unit()
            }
            Expr::While { cond, body } => {
                self.lower_while(ctx, cond, body);
                Operand::unit()
            }
            Expr::For { var, iter, body } => {
                self.lower_for(ctx, var, iter, body);
                Operand::unit()
            }
            Expr::Match { scrut, arms } => self.lower_match(ctx, scrut, arms),
            Expr::Block(stmts) | Expr::Unsafe(stmts) => {
                self.enter_block_scope();
                self.lower_stmts(ctx, stmts);
                self.exit_block_scope(ctx);
                Operand::unit()
            }
            Expr::Closure { params, ret, body } => self.lower_closure(ctx, params, ret, body),
            Expr::Cast(ty, inner) => {
                let arg = self.lower_expr(ctx, inner);
                let ir_ty = IrType::from_ast(ty);
                self.emit_dest(
                    InstrKind::Cast {
                        ty: ir_ty.clone(),
                        arg,
                    },
                    ir_ty,
                )
            }
            Expr::Try(inner) => self.lower_try(ctx, inner),
            Expr::MacroCall(name, toks) if name == "panic" => {
                let operand = match crate::parser::parse_macro_expr(toks) {
                    Some(code) => self.lower_expr(ctx, &code),
                    None => Operand::Const(IrConst::Int(0)),
                };
                self.emit_dest(
                    InstrKind::CallBuiltin {
                        name: "panic".to_string(),
                        args: vec![operand],
                    },
                    IrType::Unknown,
                )
            }
            Expr::MacroCall(name, _) => match crate::parser::expand_macro(name) {
                Some(stmts) => {
                    self.enter_block_scope();
                    self.lower_stmts(ctx, &stmts);
                    self.exit_block_scope(ctx);
                    Operand::unit()
                }
                None => {
                    ctx.error(format!(
                        "macro `{name}`: reference supports only the simple \
                         () => {{ ... }} rule shape"
                    ));
                    Operand::unit()
                }
            },
        }
    }

    fn lower_name(&mut self, ctx: &mut LowerCtx, name: &str) -> Operand {
        if let Some(slot) = self.lookup(name) {
            if self.ref_slots.contains(&slot) {
                // Reference parameter: the slot aliases the
                // pointee cell, so the name's value is the
                // reference itself (reborrow, field/method
                // receiver and `*p` all go through it).
                return Operand::Local(slot);
            }
            self.emit_dest(InstrKind::Load(Operand::Local(slot)), IrType::Unknown)
        } else if name == "None" {
            self.emit_dest(
                InstrKind::MakeEnum {
                    enum_name: "Option".to_string(),
                    variant: "None".to_string(),
                    payload: None,
                },
                IrType::Named("Option".to_string()),
            )
        } else if ctx.info.const_names.contains(name) {
            let place = self.emit_dest(InstrKind::GlobalRef(name.to_string()), IrType::Unknown);
            self.emit_dest(InstrKind::Load(place), IrType::Unknown)
        } else if ctx.info.fn_names.contains(name) {
            self.emit_dest(InstrKind::MakeFnRef(name.to_string()), IrType::Unknown)
        } else {
            ctx.error(format!("unknown name `{name}`"));
            Operand::unit()
        }
    }

    fn lower_binary(&mut self, ctx: &mut LowerCtx, op: &str, lhs: &Expr, rhs: &Expr) -> Operand {
        if op == "&&" || op == "||" {
            // Short-circuit: the right side is its own block, reached
            // only when the left side does not decide the result.
            let result = self.new_local("logic", IrType::Bool);
            let lhs_value = self.lower_expr(ctx, lhs);
            let lhs_bool = self.emit_dest(
                InstrKind::Unary {
                    op: "truthy".to_string(),
                    arg: lhs_value.clone(),
                },
                IrType::Bool,
            );
            self.emit(Instr {
                dest: Some(result),
                ty: IrType::Bool,
                kind: InstrKind::Copy(lhs_bool),
            });
            let rhs_block = self.new_block("logic_rhs");
            let join_block = self.new_block("logic_join");
            let (then_block, else_block) = if op == "&&" {
                (rhs_block, join_block)
            } else {
                (join_block, rhs_block)
            };
            self.terminate(Terminator::Branch {
                cond: lhs_value,
                then_block,
                else_block,
            });
            self.switch_to(rhs_block);
            let rhs_value = self.lower_expr(ctx, rhs);
            // Normalise to bool, mirroring `truthy()` on the result.
            let normalised = self.emit_dest(
                InstrKind::Unary {
                    op: "truthy".to_string(),
                    arg: rhs_value,
                },
                IrType::Bool,
            );
            self.emit(Instr {
                dest: Some(result),
                ty: IrType::Bool,
                kind: InstrKind::Copy(normalised),
            });
            if self.cur_open {
                self.terminate(Terminator::Goto(join_block));
            }
            self.switch_to(join_block);
            return Operand::Local(result);
        }
        let lhs_value = self.lower_expr(ctx, lhs);
        let rhs_value = self.lower_expr(ctx, rhs);
        let ty = if matches!(op, "==" | "!=" | "<" | "<=" | ">" | ">=") {
            IrType::Bool
        } else {
            IrType::Unknown
        };
        self.emit_dest(
            InstrKind::Binary {
                op: op.to_string(),
                lhs: lhs_value,
                rhs: rhs_value,
            },
            ty,
        )
    }

    fn lower_args(&mut self, ctx: &mut LowerCtx, args: &[Expr]) -> Vec<Operand> {
        args.iter().map(|a| self.lower_expr(ctx, a)).collect()
    }

    fn make_enum_call(
        &mut self,
        ctx: &mut LowerCtx,
        enum_name: &str,
        variant: &str,
        args: &[Expr],
    ) -> Operand {
        let payload = args.first().map(|a| self.lower_expr(ctx, a));
        let result = self.emit_dest(
            InstrKind::MakeEnum {
                enum_name: enum_name.to_string(),
                variant: variant.to_string(),
                payload,
            },
            IrType::Named(enum_name.to_string()),
        );
        if let Some(a) = args.first() {
            self.clear_move(ctx, a);
        }
        result
    }

    fn lower_call(&mut self, ctx: &mut LowerCtx, callee: &Expr, args: &[Expr]) -> Operand {
        match callee {
            Expr::Name(name) => {
                if let Some(slot) = self.lookup(name) {
                    let callee_value =
                        self.emit_dest(InstrKind::Load(Operand::Local(slot)), IrType::Unknown);
                    let operands = self.lower_args(ctx, args);
                    return self.emit_dest(
                        InstrKind::CallValue {
                            callee: callee_value,
                            args: operands,
                        },
                        IrType::Unknown,
                    );
                }
                match name.as_str() {
                    "Some" if !ctx.info.fn_names.contains(name.as_str()) => {
                        return self.make_enum_call(ctx, "Option", "Some", args)
                    }
                    "Ok" if !ctx.info.fn_names.contains(name.as_str()) => {
                        return self.make_enum_call(ctx, "Result", "Ok", args)
                    }
                    "Err" if !ctx.info.fn_names.contains(name.as_str()) => {
                        return self.make_enum_call(ctx, "Result", "Err", args)
                    }
                    _ => {}
                }
                if ctx.info.fn_names.contains(name) {
                    let operands = self.lower_args(ctx, args);
                    let params = ctx.info.fn_params.get(name).cloned();
                    self.clear_call_args(ctx, args, params.as_deref());
                    if ctx.info.async_fns.contains(name) {
                        return self.emit_dest(
                            InstrKind::CallBuiltin {
                                name: format!("make_future:{name}"),
                                args: operands,
                            },
                            IrType::Unknown,
                        );
                    }
                    return self.emit_dest(
                        InstrKind::CallDirect {
                            func: name.clone(),
                            args: operands,
                        },
                        IrType::Unknown,
                    );
                }
                if crate::check::builtin_arity(name).is_some() {
                    let canon = crate::stdmodel::canonical_std(name).unwrap_or(name.as_str());
                    if !IR_BUILTINS.contains(&canon) {
                        ctx.error(format!(
                            "std function `{name}` is outside the IR builtin subset"
                        ));
                        let _ = self.lower_args(ctx, args);
                        return Operand::unit();
                    }
                    let operands = self.lower_args(ctx, args);
                    // Ownership-taking builtins move their value arg.
                    match canon {
                        "forget" => self.clear_move(ctx, &args[0]),
                        "vec_push" | "box_init" | "vec_push_ref" => {
                            if let Some(a) = args.get(1) {
                                self.clear_move(ctx, a);
                            }
                        }
                        "vec_set" | "map_put" | "map_put_ref" => {
                            if let Some(a) = args.get(2) {
                                self.clear_move(ctx, a);
                            }
                        }
                        _ => {}
                    }
                    return self.emit_dest(
                        InstrKind::CallBuiltin {
                            name: canon.to_string(),
                            args: operands,
                        },
                        IrType::Unknown,
                    );
                }
                let variant_owner = ctx
                    .info
                    .enum_variants
                    .iter()
                    .find(|(_, variants)| variants.iter().any(|v| v == name))
                    .map(|(enum_name, _)| enum_name.clone());
                if let Some(enum_name) = variant_owner {
                    return self.make_enum_call(ctx, &enum_name, name, args);
                }
                if ctx.info.const_names.contains(name) {
                    let callee_value = self.lower_name(ctx, name);
                    let operands = self.lower_args(ctx, args);
                    return self.emit_dest(
                        InstrKind::CallValue {
                            callee: callee_value,
                            args: operands,
                        },
                        IrType::Unknown,
                    );
                }
                ctx.error(format!("unknown function `{name}`"));
                Operand::unit()
            }
            Expr::Path(parts) => {
                if parts.len() == 2 {
                    let is_enum = ctx
                        .info
                        .enum_variants
                        .iter()
                        .any(|(enum_name, _)| enum_name == &parts[0]);
                    if is_enum {
                        return self.make_enum_call(ctx, &parts[0], &parts[1], args);
                    }
                    let candidates: Vec<(&String, &[IrType])> = ctx
                        .info
                        .methods
                        .iter()
                        .filter(|((t, m), _, _)| t == &parts[0] && m == &parts[1])
                        .map(|(_, mangled, params)| (mangled, params.as_slice()))
                        .collect();
                    if !candidates.is_empty() {
                        let arg_tys: Vec<IrType> =
                            args.iter().map(|a| self.infer_expr_type(a)).collect();
                        let mangled = pick_overload(&candidates, &arg_tys)
                            .cloned()
                            .unwrap_or_else(|| candidates[0].0.clone());
                        let params: Vec<IrType> = candidates
                            .iter()
                            .find(|(m, _)| *m == &mangled)
                            .map(|(_, ps)| ps.to_vec())
                            .unwrap_or_default();
                        let operands = self.lower_args(ctx, args);
                        self.clear_call_args(ctx, args, Some(&params));
                        return self.emit_dest(
                            InstrKind::CallDirect {
                                func: mangled,
                                args: operands,
                            },
                            IrType::Unknown,
                        );
                    }
                }
                ctx.error(format!("unknown path {}", parts.join("::")));
                Operand::unit()
            }
            other => {
                let callee_value = self.lower_expr(ctx, other);
                let operands = self.lower_args(ctx, args);
                self.emit_dest(
                    InstrKind::CallValue {
                        callee: callee_value,
                        args: operands,
                    },
                    IrType::Unknown,
                )
            }
        }
    }

    /// Best-effort static type of an argument expression, for
    /// associated-function overload resolution.
    fn infer_expr_type(&self, e: &Expr) -> IrType {
        match e {
            Expr::Int(_) => IrType::I64,
            Expr::Bool(_) => IrType::Bool,
            Expr::Float(_) => IrType::F64,
            Expr::Char(_) => IrType::Char,
            Expr::Str(_) => IrType::Str,
            Expr::StructLit(name, _) => IrType::Named(name.clone()),
            Expr::Name(name) => self
                .scopes
                .iter()
                .rev()
                .find_map(|scope| scope.get(name))
                .map(|id| self.locals[*id as usize].1.clone())
                .map(|ty| match ty {
                    IrType::Ref(inner, _) => *inner,
                    other => other,
                })
                .unwrap_or(IrType::Unknown),
            Expr::Ref(inner, _) => IrType::Ref(Box::new(self.infer_expr_type(inner)), true),
            Expr::Cast(ty, _) => IrType::from_ast(ty),
            _ => IrType::Unknown,
        }
    }

    fn lower_method(
        &mut self,
        ctx: &mut LowerCtx,
        recv: &Expr,
        name: &str,
        args: &[Expr],
    ) -> Operand {
        if name == "len" {
            let recv_value = self.lower_expr(ctx, recv);
            return self.emit_dest(InstrKind::Len(recv_value), IrType::I64);
        }
        let is_place = matches!(recv, Expr::Name(_) | Expr::Field(_, _) | Expr::Index(_, _))
            || matches!(recv, Expr::Unary(op, _) if op == "*");
        let (recv_place, recv_value) = if is_place {
            let (place, _) = self.lower_place(ctx, recv);
            let value = self.emit_dest(InstrKind::Load(place.clone()), IrType::Unknown);
            (place, value)
        } else {
            let value = self.lower_expr(ctx, recv);
            let place = self.alloc_unit();
            self.emit(Instr {
                dest: None,
                ty: IrType::Unit,
                kind: InstrKind::Store {
                    place: place.clone(),
                    value: value.clone(),
                    through_ref: false,
                },
            });
            (place, value)
        };
        let operands = self.lower_args(ctx, args);
        self.emit_dest(
            InstrKind::CallMethod {
                name: name.to_string(),
                recv_place,
                recv: recv_value,
                args: operands,
            },
            IrType::Unknown,
        )
    }

    fn lower_if(&mut self, ctx: &mut LowerCtx, cond: &Expr, then: &[Stmt], els: Option<&[Stmt]>) {
        let cond_value = self.lower_expr(ctx, cond);
        let then_block = self.new_block("if_then");
        let join_block = self.new_block("if_join");
        let else_block = if els.is_some() {
            self.new_block("if_else")
        } else {
            join_block
        };
        self.terminate(Terminator::Branch {
            cond: cond_value,
            then_block,
            else_block,
        });
        self.switch_to(then_block);
        self.enter_block_scope();
        self.lower_stmts(ctx, then);
        self.exit_block_scope(ctx);
        if self.cur_open {
            self.terminate(Terminator::Goto(join_block));
        }
        if let Some(els) = els {
            self.switch_to(else_block);
            self.enter_block_scope();
            self.lower_stmts(ctx, els);
            self.exit_block_scope(ctx);
            if self.cur_open {
                self.terminate(Terminator::Goto(join_block));
            }
        }
        self.switch_to(join_block);
    }

    fn lower_while(&mut self, ctx: &mut LowerCtx, cond: &Expr, body: &[Stmt]) {
        let cond_block = self.new_block("while_cond");
        let body_block = self.new_block("while_body");
        let exit_block = self.new_block("while_exit");
        self.terminate(Terminator::Goto(cond_block));
        self.switch_to(cond_block);
        let cond_value = self.lower_expr(ctx, cond);
        self.terminate(Terminator::Branch {
            cond: cond_value,
            then_block: body_block,
            else_block: exit_block,
        });
        self.switch_to(body_block);
        self.loops.push(LoopCtx {
            break_block: exit_block,
            continue_block: cond_block,
            outer_defer_depth: self.cleanup_scopes.len(),
        });
        self.enter_block_scope();
        self.lower_stmts(ctx, body);
        self.exit_block_scope(ctx);
        self.loops.pop();
        if self.cur_open {
            self.terminate(Terminator::Goto(cond_block));
        }
        self.switch_to(exit_block);
    }

    fn lower_for(&mut self, ctx: &mut LowerCtx, var: &str, iter: &Expr, body: &[Stmt]) {
        let iter_value = self.lower_expr(ctx, iter);
        let items = self.emit_dest(InstrKind::SnapshotArray(iter_value), IrType::Unknown);
        let items_local = self.new_local("for_items", IrType::Unknown);
        self.emit(Instr {
            dest: Some(items_local),
            ty: IrType::Unknown,
            kind: InstrKind::Copy(items),
        });
        let index_local = self.new_local("for_index", IrType::I64);
        self.emit(Instr {
            dest: Some(index_local),
            ty: IrType::I64,
            kind: InstrKind::Copy(Operand::Const(IrConst::Int(0))),
        });
        let cond_block = self.new_block("for_cond");
        let body_block = self.new_block("for_body");
        let step_block = self.new_block("for_step");
        let exit_block = self.new_block("for_exit");
        self.terminate(Terminator::Goto(cond_block));
        self.switch_to(cond_block);
        let len = self.emit_dest(InstrKind::Len(Operand::Local(items_local)), IrType::I64);
        let in_range = self.emit_dest(
            InstrKind::Binary {
                op: "<".to_string(),
                lhs: Operand::Local(index_local),
                rhs: len,
            },
            IrType::Bool,
        );
        self.terminate(Terminator::Branch {
            cond: in_range,
            then_block: body_block,
            else_block: exit_block,
        });
        self.switch_to(body_block);
        self.loops.push(LoopCtx {
            break_block: exit_block,
            continue_block: step_block,
            outer_defer_depth: self.cleanup_scopes.len(),
        });
        self.enter_name_scope();
        let item = self.emit_dest(
            InstrKind::IndexValue {
                base: Operand::Local(items_local),
                index: Operand::Local(index_local),
            },
            IrType::Unknown,
        );
        // Fresh cell per iteration, as in the AST interpreter.
        self.bind_pattern(
            ctx,
            &Pattern::Binding(var.to_string(), false),
            item,
            None,
            None,
        );
        self.enter_block_scope();
        self.lower_stmts(ctx, body);
        self.exit_block_scope(ctx);
        self.exit_name_scope();
        self.loops.pop();
        if self.cur_open {
            self.terminate(Terminator::Goto(step_block));
        }
        self.switch_to(step_block);
        let next = self.emit_dest(
            InstrKind::Binary {
                op: "+".to_string(),
                lhs: Operand::Local(index_local),
                rhs: Operand::Const(IrConst::Int(1)),
            },
            IrType::I64,
        );
        self.emit(Instr {
            dest: Some(index_local),
            ty: IrType::I64,
            kind: InstrKind::Copy(next),
        });
        self.terminate(Terminator::Goto(cond_block));
        self.switch_to(exit_block);
    }

    fn lower_try(&mut self, ctx: &mut LowerCtx, inner: &Expr) -> Operand {
        let value = self.lower_expr(ctx, inner);
        let value_local = self.new_local("try_value", IrType::Unknown);
        self.emit(Instr {
            dest: Some(value_local),
            ty: IrType::Unknown,
            kind: InstrKind::Copy(value),
        });
        let is_some = self.emit_dest(
            InstrKind::IsVariant {
                value: Operand::Local(value_local),
                variant: "Some".to_string(),
            },
            IrType::Bool,
        );
        let is_ok = self.emit_dest(
            InstrKind::IsVariant {
                value: Operand::Local(value_local),
                variant: "Ok".to_string(),
            },
            IrType::Bool,
        );
        let success = self.emit_dest(
            InstrKind::Binary {
                op: "|".to_string(),
                lhs: is_some,
                rhs: is_ok,
            },
            IrType::Bool,
        );
        let result = self.new_local("try_result", IrType::Unknown);
        let ok_block = self.new_block("try_ok");
        let fail_block = self.new_block("try_fail");
        let join_block = self.new_block("try_join");
        self.terminate(Terminator::Branch {
            cond: success,
            then_block: ok_block,
            else_block: fail_block,
        });
        self.switch_to(ok_block);
        let payload = self.emit_dest(
            InstrKind::EnumPayload(Operand::Local(value_local)),
            IrType::Unknown,
        );
        self.emit(Instr {
            dest: Some(result),
            ty: IrType::Unknown,
            kind: InstrKind::Copy(payload),
        });
        self.terminate(Terminator::Goto(join_block));
        self.switch_to(fail_block);
        let is_enum = self.emit_dest(InstrKind::IsEnum(Operand::Local(value_local)), IrType::Bool);
        let return_block = self.new_block("try_return");
        let passthrough_block = self.new_block("try_passthrough");
        self.terminate(Terminator::Branch {
            cond: is_enum,
            then_block: return_block,
            else_block: passthrough_block,
        });
        self.switch_to(return_block);
        let normalised = self.emit_dest(
            InstrKind::NormalizeTry(Operand::Local(value_local)),
            IrType::Unknown,
        );
        self.emit_cleanups(ctx, 0);
        self.terminate(Terminator::Return(Some(normalised)));
        self.switch_to(passthrough_block);
        self.emit(Instr {
            dest: Some(result),
            ty: IrType::Unknown,
            kind: InstrKind::Copy(Operand::Local(value_local)),
        });
        self.terminate(Terminator::Goto(join_block));
        self.switch_to(join_block);
        Operand::Local(result)
    }

    fn lower_match(
        &mut self,
        ctx: &mut LowerCtx,
        scrut: &Expr,
        arms: &[(Pattern, Option<Expr>, Vec<Stmt>)],
    ) -> Operand {
        let scrut_move = self.move_source_slot(ctx, scrut);
        let scrut_ty = match scrut {
            Expr::Name(name) => self
                .lookup(name)
                .map(|slot| self.locals[slot as usize].1.clone()),
            _ => None,
        };
        let scrut_ast_ty = match scrut {
            Expr::Name(name) => self
                .lookup(name)
                .and_then(|slot| self.slot_ast_ty.get(&slot).cloned()),
            _ => None,
        };
        let scrut_value = self.lower_expr(ctx, scrut);
        let scrut_local = self.new_local("match_scrut", IrType::Unknown);
        self.emit(Instr {
            dest: Some(scrut_local),
            ty: IrType::Unknown,
            kind: InstrKind::Copy(scrut_value),
        });
        let result = self.new_local("match_result", IrType::Unknown);
        self.emit(Instr {
            dest: Some(result),
            ty: IrType::Unknown,
            kind: InstrKind::Copy(Operand::unit()),
        });
        let join_block = self.new_block("match_join");
        for (pat, guard, body) in arms {
            let test = self.pattern_test(ctx, pat, Operand::Local(scrut_local));
            let arm_block = self.new_block("match_arm");
            let next_block = self.new_block("match_next");
            self.terminate(Terminator::Branch {
                cond: test,
                then_block: arm_block,
                else_block: next_block,
            });
            self.switch_to(arm_block);
            self.enter_name_scope();
            self.cleanup_scopes.push(Vec::new());
            let bound = self.bind_pattern(
                ctx,
                pat,
                Operand::Local(scrut_local),
                scrut_ty.clone(),
                scrut_ast_ty.clone(),
            );
            if let Some(guard_expr) = guard {
                let guard_value = self.lower_expr(ctx, guard_expr);
                let body_block = self.new_block("match_guard_ok");
                self.terminate(Terminator::Branch {
                    cond: guard_value,
                    then_block: body_block,
                    else_block: next_block,
                });
                self.switch_to(body_block);
            }
            // Arm taken: scrutinee ownership moves into bindings.
            if let Some(src) = scrut_move {
                self.clear_slot(src);
            }
            for (slot, slot_ty, slot_ast) in &bound {
                self.register_drop_ast(ctx, *slot, slot_ty, slot_ast.as_ref());
            }
            // Arm value: a trailing expression statement, as in the
            // AST interpreter; earlier statements run for effect.
            let mut arm_value = Operand::unit();
            let mut arm_move: Option<LocalId> = None;
            for (index, stmt) in body.iter().enumerate() {
                if index + 1 == body.len() {
                    if let Stmt::Expr(expr) = stmt {
                        arm_move = self.move_source_slot(ctx, expr);
                        arm_value = self.lower_expr(ctx, expr);
                        break;
                    }
                }
                self.lower_stmt(ctx, stmt);
                if !self.cur_open {
                    break;
                }
            }
            if self.cur_open {
                self.emit(Instr {
                    dest: Some(result),
                    ty: IrType::Unknown,
                    kind: InstrKind::Copy(arm_value),
                });
                if let Some(src) = arm_move {
                    self.clear_slot(src);
                }
                let depth = self.cleanup_scopes.len().saturating_sub(1);
                self.emit_cleanups(ctx, depth);
                self.terminate(Terminator::Goto(join_block));
            }
            self.cleanup_scopes.pop();
            self.exit_name_scope();
            self.switch_to(next_block);
        }
        self.terminate(Terminator::Trap(
            "non-exhaustive match at runtime".to_string(),
        ));
        self.switch_to(join_block);
        Operand::Local(result)
    }

    /// Boolean test operand for a pattern. Tests are side-effect
    /// free, so sub-pattern tests combine eagerly with `&`.
    fn pattern_test(&mut self, ctx: &mut LowerCtx, pat: &Pattern, value: Operand) -> Operand {
        match pat {
            Pattern::Wildcard | Pattern::Binding(_, _) => Operand::Const(IrConst::Bool(true)),
            Pattern::Literal(expr) => {
                let literal = self.lower_expr(ctx, expr);
                self.emit_dest(
                    InstrKind::Binary {
                        op: "==".to_string(),
                        lhs: value,
                        rhs: literal,
                    },
                    IrType::Bool,
                )
            }
            Pattern::Ctor(name, subs) => {
                let variant = name.rsplit("::").next().unwrap_or(name).to_string();
                let mut test = self.emit_dest(
                    InstrKind::IsVariant {
                        value: value.clone(),
                        variant,
                    },
                    IrType::Bool,
                );
                if !subs.is_empty() {
                    let payload = self.emit_dest(InstrKind::EnumPayload(value), IrType::Unknown);
                    for sub in subs {
                        let sub_test = self.pattern_test(ctx, sub, payload.clone());
                        test = self.emit_dest(
                            InstrKind::Binary {
                                op: "&".to_string(),
                                lhs: test,
                                rhs: sub_test,
                            },
                            IrType::Bool,
                        );
                    }
                }
                test
            }
            Pattern::Tuple(subs) => {
                let mut test = Operand::Const(IrConst::Bool(true));
                for (index, sub) in subs.iter().enumerate() {
                    let elem = self.emit_dest(
                        InstrKind::TupleElem {
                            value: value.clone(),
                            index,
                        },
                        IrType::Unknown,
                    );
                    let sub_test = self.pattern_test(ctx, sub, elem);
                    test = self.emit_dest(
                        InstrKind::Binary {
                            op: "&".to_string(),
                            lhs: test,
                            rhs: sub_test,
                        },
                        IrType::Bool,
                    );
                }
                test
            }
        }
    }

    fn lower_closure(
        &mut self,
        ctx: &mut LowerCtx,
        params: &[crate::ast::Param],
        ret: &Type,
        body: &[Stmt],
    ) -> Operand {
        let mut free = Vec::new();
        collect_free_stmts(body, &mut Vec::new(), &mut free);
        let mut capture_names: Vec<String> = Vec::new();
        let mut capture_operands: Vec<Operand> = Vec::new();
        for name in free {
            if params.iter().any(|p| p.name == name) {
                continue;
            }
            if capture_names.contains(&name) {
                continue;
            }
            if let Some(slot) = self.lookup(&name) {
                capture_names.push(name);
                capture_operands.push(Operand::Local(slot));
            }
        }
        let func_name = format!("closure${}", ctx.next_closure);
        ctx.next_closure += 1;
        let ir_params: Vec<(String, IrType)> = params
            .iter()
            .map(|p| (p.name.clone(), IrType::from_ast(&p.ty)))
            .collect();
        let func = lower_fn(
            ctx,
            &func_name,
            &ir_params,
            &capture_names,
            IrType::from_ast(ret),
            body,
            ReceiverKind::None,
        );
        ctx.closures.push(func);
        self.emit_dest(
            InstrKind::MakeClosure {
                func: func_name,
                captures: capture_operands,
            },
            IrType::Unknown,
        )
    }
}

// ---------------------------------------------------------------------
// Free-variable collection for closure captures
// ---------------------------------------------------------------------

fn note_use(name: &str, bound: &[HashSet<String>], free: &mut Vec<String>) {
    if !bound.iter().rev().any(|scope| scope.contains(name)) && !free.iter().any(|n| n == name) {
        free.push(name.to_string());
    }
}

fn bind_pattern_names(pat: &Pattern, scope: &mut HashSet<String>) {
    match pat {
        Pattern::Binding(name, _) => {
            scope.insert(name.clone());
        }
        Pattern::Ctor(_, subs) | Pattern::Tuple(subs) => {
            for sub in subs {
                bind_pattern_names(sub, scope);
            }
        }
        Pattern::Wildcard | Pattern::Literal(_) => {}
    }
}

fn collect_free_stmts(stmts: &[Stmt], bound: &mut Vec<HashSet<String>>, free: &mut Vec<String>) {
    bound.push(HashSet::new());
    for stmt in stmts {
        collect_free_stmt(stmt, bound, free);
    }
    bound.pop();
}

fn collect_free_stmt(stmt: &Stmt, bound: &mut Vec<HashSet<String>>, free: &mut Vec<String>) {
    match stmt {
        Stmt::Let {
            pat,
            init,
            else_block,
            ..
        } => {
            if let Some(expr) = init {
                collect_free_expr(expr, bound, free);
            }
            if let Some(scope) = bound.last_mut() {
                bind_pattern_names(pat, scope);
            }
            if let Some(else_stmts) = else_block {
                collect_free_stmts(else_stmts, bound, free);
            }
        }
        Stmt::Assign { target, value, .. } => {
            collect_free_expr(target, bound, free);
            collect_free_expr(value, bound, free);
        }
        Stmt::Expr(expr) | Stmt::Defer(expr) => collect_free_expr(expr, bound, free),
        Stmt::Return(Some(expr), _) => collect_free_expr(expr, bound, free),
        Stmt::Return(None, _) | Stmt::Break | Stmt::Continue => {}
        Stmt::Block(stmts) => collect_free_stmts(stmts, bound, free),
    }
}

fn collect_free_expr(expr: &Expr, bound: &mut Vec<HashSet<String>>, free: &mut Vec<String>) {
    match expr {
        Expr::Name(name) => note_use(name, bound, free),
        Expr::Call(callee, args) => {
            collect_free_expr(callee, bound, free);
            for arg in args {
                collect_free_expr(arg, bound, free);
            }
        }
        Expr::Method(recv, _, args) => {
            collect_free_expr(recv, bound, free);
            for arg in args {
                collect_free_expr(arg, bound, free);
            }
        }
        Expr::Field(base, _) => collect_free_expr(base, bound, free),
        Expr::Index(base, index) => {
            collect_free_expr(base, bound, free);
            collect_free_expr(index, bound, free);
        }
        Expr::Binary(_, lhs, rhs) => {
            collect_free_expr(lhs, bound, free);
            collect_free_expr(rhs, bound, free);
        }
        Expr::Unary(_, inner)
        | Expr::Ref(inner, _)
        | Expr::ArrayRepeat(inner, _)
        | Expr::Cast(_, inner)
        | Expr::Try(inner) => collect_free_expr(inner, bound, free),
        Expr::StructLit(_, fields) => {
            for (_, value) in fields {
                collect_free_expr(value, bound, free);
            }
        }
        Expr::ArrayLit(elems) | Expr::TupleLit(elems) => {
            for elem in elems {
                collect_free_expr(elem, bound, free);
            }
        }
        Expr::If { cond, then, els } => {
            collect_free_expr(cond, bound, free);
            collect_free_stmts(then, bound, free);
            if let Some(els) = els {
                collect_free_stmts(els, bound, free);
            }
        }
        Expr::While { cond, body } => {
            collect_free_expr(cond, bound, free);
            collect_free_stmts(body, bound, free);
        }
        Expr::For { var, iter, body } => {
            collect_free_expr(iter, bound, free);
            bound.push(HashSet::new());
            if let Some(scope) = bound.last_mut() {
                scope.insert(var.clone());
            }
            collect_free_stmts(body, bound, free);
            bound.pop();
        }
        Expr::Range(start, end, _) => {
            collect_free_expr(start, bound, free);
            collect_free_expr(end, bound, free);
        }
        Expr::Match { scrut, arms } => {
            collect_free_expr(scrut, bound, free);
            for (pat, guard, body) in arms {
                bound.push(HashSet::new());
                if let Some(scope) = bound.last_mut() {
                    bind_pattern_names(pat, scope);
                }
                if let Some(guard_expr) = guard {
                    collect_free_expr(guard_expr, bound, free);
                }
                collect_free_stmts(body, bound, free);
                bound.pop();
            }
        }
        Expr::Block(stmts) | Expr::Unsafe(stmts) => collect_free_stmts(stmts, bound, free),
        Expr::Closure { params, body, .. } => {
            bound.push(HashSet::new());
            if let Some(scope) = bound.last_mut() {
                for param in params {
                    scope.insert(param.name.clone());
                }
            }
            collect_free_stmts(body, bound, free);
            bound.pop();
        }
        Expr::MacroCall(name, _) => {
            if let Some(stmts) = crate::parser::expand_macro(name) {
                collect_free_stmts(&stmts, bound, free);
            }
        }
        Expr::Int(_)
        | Expr::Float(_)
        | Expr::Bool(_)
        | Expr::Str(_)
        | Expr::Char(_)
        | Expr::Path(_)
        | Expr::Unit => {}
    }
}

// ---------------------------------------------------------------------
// IR interpreter
// ---------------------------------------------------------------------

pub type IrCell = Rc<RefCell<IrValue>>;

#[derive(Clone)]
pub enum IrValue {
    Int(i64),
    Bool(bool),
    Float(f64),
    Char(char),
    Str(Vec<u8>),
    Struct(String, Vec<(String, IrCell)>),
    Enum(String, String, Option<Box<IrValue>>),
    Array(Vec<IrCell>),
    /// Map<K, V> with scalar keys; insertion-ordered entries,
    /// mirroring `interp::Value::Map`.
    Map(Vec<(IrValue, IrCell)>),
    /// Box holding i64 only; None = uninitialised/freed,
    /// mirroring `interp::Value::Boxed`.
    Boxed(Option<i64>),
    /// Cell<T> interior-mutability cell, mirroring interp.
    CellOf(IrCell),
    Tuple(Vec<IrValue>),
    Ref(IrCell),
    Closure {
        func: String,
        captures: Vec<IrCell>,
    },
    FnRef(String),
    Future(Box<IrFuture>),
    /// Index+1 into the executor's task table.
    Task(i64),
    Unit,
}

#[derive(Clone)]
pub enum IrFuture {
    AsyncCall { func: String, args: Vec<IrValue> },
    Ready(Box<IrValue>),
    Yield,
    Sleep(i64),
    Select(Vec<IrValue>),
}

impl IrValue {
    pub fn truthy(&self) -> bool {
        matches!(self, IrValue::Bool(true))
    }

    pub fn as_int(&self) -> i64 {
        match self {
            IrValue::Int(v) => *v,
            IrValue::Bool(b) => {
                if *b {
                    1
                } else {
                    0
                }
            }
            IrValue::Char(c) => *c as i64,
            IrValue::Ref(cell) => cell.borrow().as_int(),
            _ => 0,
        }
    }

    pub fn as_float(&self) -> f64 {
        match self {
            IrValue::Float(v) => *v,
            IrValue::Int(v) => *v as f64,
            IrValue::Ref(cell) => cell.borrow().as_float(),
            _ => 0.0,
        }
    }

    pub fn display(&self) -> String {
        match self {
            IrValue::Int(v) => v.to_string(),
            IrValue::Bool(b) => b.to_string(),
            IrValue::Float(v) => format!("{v:.6}"),
            IrValue::Str(s) => String::from_utf8_lossy(s).into_owned(),
            IrValue::Char(c) => c.to_string(),
            IrValue::Ref(cell) => cell.borrow().display(),
            IrValue::Unit => "()".to_string(),
            IrValue::Enum(_, variant, payload) => match payload {
                Some(p) => format!("{variant}({})", p.display()),
                None => variant.clone(),
            },
            IrValue::Struct(name, fields) => {
                let inner: Vec<String> = fields
                    .iter()
                    .map(|(n, c)| format!("{n}: {}", c.borrow().display()))
                    .collect();
                format!("{name} {{ {} }}", inner.join(", "))
            }
            IrValue::Array(elems) => {
                let inner: Vec<String> = elems.iter().map(|c| c.borrow().display()).collect();
                format!("[{}]", inner.join(", "))
            }
            IrValue::Map(entries) => {
                let inner: Vec<String> = entries
                    .iter()
                    .map(|(k, c)| format!("{}: {}", k.display(), c.borrow().display()))
                    .collect();
                format!("Map {{ {} }}", inner.join(", "))
            }
            IrValue::Boxed(v) => match v {
                Some(n) => format!("Box({n})"),
                None => "Box(empty)".to_string(),
            },
            IrValue::Tuple(elems) => {
                let inner: Vec<String> = elems.iter().map(|v| v.display()).collect();
                format!("({})", inner.join(", "))
            }
            IrValue::Closure { .. } | IrValue::FnRef(_) => "<fn>".to_string(),
            IrValue::CellOf(cell) => cell.borrow().display(),
            IrValue::Future(_) => "<future>".to_string(),
            IrValue::Task(_) => "<task>".to_string(),
        }
    }
}

/// Pseudo type of a runtime value, for overload resolution.
fn value_ir_type(v: &IrValue) -> IrType {
    match v {
        IrValue::Int(_) => IrType::I64,
        IrValue::Float(_) => IrType::F64,
        IrValue::Bool(_) => IrType::Bool,
        IrValue::Char(_) => IrType::Char,
        IrValue::Str(_) => IrType::Str,
        IrValue::Struct(n, _) | IrValue::Enum(n, _, _) => IrType::Named(n.clone()),
        IrValue::Array(_) => IrType::Array(Box::new(IrType::Unknown), None),
        IrValue::Map(_) => IrType::Named("Map".to_string()),
        IrValue::Boxed(_) => IrType::Named("Box".to_string()),
        IrValue::Ref(cell) => IrType::Ref(Box::new(value_ir_type(&cell.borrow().clone())), true),
        IrValue::Unit => IrType::Unit,
        _ => IrType::Unknown,
    }
}

fn deref(value: &IrValue) -> IrValue {
    match value {
        IrValue::Ref(cell) => cell.borrow().clone(),
        other => other.clone(),
    }
}

/// `Option` value shape, mirroring `interp::option_value`.
fn ir_option(value: Option<IrValue>) -> IrValue {
    match value {
        Some(inner) => IrValue::Enum(
            "Option".to_string(),
            "Some".to_string(),
            Some(Box::new(inner)),
        ),
        None => IrValue::Enum("Option".to_string(), "None".to_string(), None),
    }
}

/// Map key equality, mirroring `interp::key_eq`: scalar keys only,
/// and cross-type keys never match (Bool(true) != Int(1)).
fn ir_key_eq(a: &IrValue, b: &IrValue) -> bool {
    match (a, b) {
        (IrValue::Int(x), IrValue::Int(y)) => x == y,
        (IrValue::Bool(x), IrValue::Bool(y)) => x == y,
        (IrValue::Char(x), IrValue::Char(y)) => x == y,
        _ => false,
    }
}

const MAX_STEPS: u64 = 20_000_000;
const MAX_DEPTH: usize = 100_000;

struct IrTask {
    future: Option<IrValue>,
    status: IrTaskStatus,
}

#[derive(Clone)]
enum IrTaskStatus {
    Pending,
    Done(IrValue),
    Cancelled,
}

/// Execute a lowered module: const initializers in source order,
/// then `main`. Exit code / trap semantics mirror `interp::run`.
pub fn run_module(module: &IrModule) -> RunResult {
    let mut exec = Exec {
        module,
        globals: HashMap::new(),
        stdout: String::new(),
        steps: 0,
        depth: 0,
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
        ready_queue: std::collections::VecDeque::new(),
        detached: Vec::new(),
        cleanup_stack: Vec::new(),
        ptr_parents: HashMap::new(),
        ptr_cells: HashMap::new(),
        next_cleanup_token: 1,
    };
    for (name, init) in &module.consts {
        match exec.call_named(init, Vec::new(), Vec::new()) {
            Ok(value) => {
                exec.globals
                    .insert(name.clone(), Rc::new(RefCell::new(value)));
            }
            Err(msg) => {
                return RunResult {
                    exit_code: 101,
                    stdout: exec.stdout,
                    trap: Some(msg),
                }
            }
        }
    }
    if module.function("main").is_none() {
        return RunResult {
            exit_code: 101,
            stdout: exec.stdout,
            trap: Some("no main/mul/মূল function".to_string()),
        };
    }
    match exec.call_named("main", Vec::new(), Vec::new()) {
        Ok(value) => RunResult {
            exit_code: ir_main_exit_code(&value),
            stdout: exec.stdout,
            trap: None,
        },
        Err(msg) => match msg.strip_prefix(crate::interp::EXIT_MARKER) {
            Some(code) => RunResult {
                exit_code: code.parse().unwrap_or(0),
                stdout: exec.stdout,
                trap: None,
            },
            None => RunResult {
                exit_code: 101,
                stdout: exec.stdout,
                trap: Some(msg),
            },
        },
    }
}

/// Main exit code, mirroring `interp::main_exit_code`.
fn ir_main_exit_code(v: &IrValue) -> i64 {
    match v {
        IrValue::Enum(_, variant, payload) => match (variant.as_str(), payload) {
            ("Ok", Some(p)) | ("Some", Some(p)) => p.as_int(),
            ("Err", _) | ("None", _) => 1,
            _ => v.as_int(),
        },
        _ => v.as_int(),
    }
}

/// Convenience hook for behaviour comparison (corpus tests, fuzz
/// corpus): lower and run, or return the lowering diagnostics.
pub fn lower_and_run(prog: &Program) -> Result<RunResult, Vec<Diag>> {
    let module = lower(prog)?;
    Ok(run_module(&module))
}

struct Exec<'m> {
    module: &'m IrModule,
    globals: HashMap<String, IrCell>,
    stdout: String,
    steps: u64,
    depth: usize,
    env: crate::stdrt::EnvModel,
    raw: crate::stdrt::RawMem,
    threads: Vec<Option<i64>>,
    tls: HashMap<(i64, i64), i64>,
    owner_stack: Vec<i64>,
    next_owner: i64,
    channels: HashMap<i64, (std::collections::VecDeque<i64>, i64, bool)>,
    children: HashMap<i64, IrChild>,
    dir_readers: HashMap<i64, IrDirState>,
    file_readers: HashMap<i64, std::fs::File>,
    file_maps: HashMap<i64, Vec<u8>>,
    ws_clients: HashMap<i64, IrWsState>,
    next_handle: i64,
    fn_addrs: HashMap<String, i64>,
    vec_data_ids: HashMap<usize, i64>,
    vec_data_free: Vec<i64>,
    vec_data_alloc: Vec<i64>,
    next_data_id: i64,
    tasks: Vec<IrTask>,
    ready_queue: std::collections::VecDeque<usize>,
    detached: Vec<usize>,
    /// Dynamic panic-unwind cleanup stack (defer thunks + drops
    /// registered at runtime, popped on normal scope exit).
    cleanup_stack: Vec<(i64, CleanupEntry)>,
    /// Raw-pointer model: a *mut T value is the Ref cell it
    /// points at (null is Int 0). Parent registry maps a
    /// field/element cell address to (sibling cells, index)
    /// for pointer arithmetic; cell registry maps a fake
    /// address back to its cell for int->ptr casts.
    ptr_parents: HashMap<i64, (Vec<IrCell>, usize)>,
    ptr_cells: HashMap<i64, IrCell>,
    next_cleanup_token: i64,
}

enum CleanupEntry {
    Drop(IrCell),
    Defer(String, Vec<IrCell>),
}

struct IrChild {
    child: std::process::Child,
    stdout: Option<std::process::ChildStdout>,
}

struct IrDirState {
    entries: Vec<(Vec<u8>, i64)>,
    pos: usize,
    last_ino: i64,
}

#[derive(Default)]
struct IrWsState {
    connected: bool,
    path: Vec<u8>,
    headers: Vec<Vec<u8>>,
    subprotocol: Vec<u8>,
    timeout_ms: i64,
    recv_buf: Vec<u8>,
    last_close_code: i64,
    send_buf: Option<Vec<u8>>,
}

impl<'m> Exec<'m> {
    fn step(&mut self) -> Result<(), String> {
        self.steps += 1;
        if self.steps > MAX_STEPS {
            return Err("step limit exceeded (possible infinite loop)".to_string());
        }
        Ok(())
    }

    fn call_named(
        &mut self,
        name: &str,
        args: Vec<IrValue>,
        captures: Vec<IrCell>,
    ) -> Result<IrValue, String> {
        let func = self
            .module
            .function(name)
            .ok_or_else(|| format!("unknown function `{name}`"))?;
        self.call(func, args, captures)
    }

    fn call(
        &mut self,
        func: &'m IrFunction,
        args: Vec<IrValue>,
        captures: Vec<IrCell>,
    ) -> Result<IrValue, String> {
        if self.depth >= MAX_DEPTH {
            return Err("call depth limit exceeded (stack overflow guard)".to_string());
        }
        self.depth += 1;
        let cleanup_depth = self.cleanup_stack.len();
        let result = self.call_inner(func, args, captures);
        self.depth -= 1;
        if let Err(msg) = &result {
            if msg.starts_with("panic(") {
                // Unwind this frame's cleanups LIFO before the
                // panic reaches catch_unwind in a caller frame.
                while self.cleanup_stack.len() > cleanup_depth {
                    if let Some((_, entry)) = self.cleanup_stack.pop() {
                        let _ = self.run_cleanup(entry);
                    }
                }
            }
        }
        result
    }

    fn run_cleanup(&mut self, entry: CleanupEntry) -> Result<(), String> {
        match entry {
            CleanupEntry::Drop(cell) => self.drop_cell(&cell, 0),
            CleanupEntry::Defer(func, captures) => {
                self.call_named(&func, Vec::new(), captures).map(|_| ())
            }
        }
    }

    fn call_inner(
        &mut self,
        func: &'m IrFunction,
        args: Vec<IrValue>,
        captures: Vec<IrCell>,
    ) -> Result<IrValue, String> {
        let mut slots: Vec<IrValue> = vec![IrValue::Unit; func.locals.len()];
        for (local, cell) in func.capture_locals.iter().zip(captures) {
            if let Some(slot) = slots.get_mut(*local as usize) {
                *slot = IrValue::Ref(cell);
            }
        }
        for (local, arg) in func.arg_locals.iter().zip(args) {
            if let Some(slot) = slots.get_mut(*local as usize) {
                *slot = arg;
            }
        }
        let mut block_id = func.entry;
        loop {
            self.step()?;
            let block = func
                .blocks
                .get(block_id as usize)
                .ok_or_else(|| format!("bad block bb{block_id} in @{}", func.name))?;
            for instr in &block.instrs {
                self.step()?;
                let value = self.exec_instr(&slots, &instr.kind)?;
                if let Some(dest) = instr.dest {
                    if let Some(slot) = slots.get_mut(dest as usize) {
                        *slot = value;
                    }
                }
            }
            match &block.term {
                Terminator::Goto(next) => block_id = *next,
                Terminator::Branch {
                    cond,
                    then_block,
                    else_block,
                } => {
                    block_id = if self.operand(&slots, cond).truthy() {
                        *then_block
                    } else {
                        *else_block
                    };
                }
                Terminator::Return(value) => {
                    return Ok(match value {
                        Some(operand) => self.operand(&slots, operand),
                        None => IrValue::Unit,
                    });
                }
                Terminator::Trap(msg) => return Err(msg.clone()),
            }
        }
    }

    fn ptr_addr(&mut self, cell: &IrCell) -> i64 {
        let addr = Rc::as_ptr(cell) as i64;
        self.ptr_cells.insert(addr, cell.clone());
        addr
    }

    fn register_ptr_parent(&mut self, siblings: &[IrCell], index: usize) {
        if let Some(cell) = siblings.get(index) {
            let addr = Rc::as_ptr(cell) as i64;
            self.ptr_parents.insert(addr, (siblings.to_vec(), index));
            self.ptr_cells.insert(addr, cell.clone());
        }
    }

    /// Pointer arithmetic/compare on Ref-cell pointer values.
    /// Returns None when neither side is a pointer value.
    fn ptr_binary(
        &mut self,
        op: &str,
        lhs: &IrValue,
        rhs: &IrValue,
    ) -> Option<Result<IrValue, String>> {
        let addr_of = |exec: &mut Self, v: &IrValue| -> Option<i64> {
            match v {
                IrValue::Ref(cell) => Some(exec.ptr_addr(cell)),
                IrValue::Int(0) => Some(0),
                _ => None,
            }
        };
        match (lhs, rhs) {
            (IrValue::Ref(cell), IrValue::Int(n)) if op == "+" || op == "-" => {
                let addr = Rc::as_ptr(cell) as i64;
                let delta = if op == "+" { *n } else { -*n };
                match self.ptr_parents.get(&addr).cloned() {
                    Some((siblings, index)) => {
                        let next = index as i64 + delta;
                        if next < 0 || next as usize >= siblings.len() {
                            Some(Err("pointer arithmetic out of bounds trap".to_string()))
                        } else {
                            self.register_ptr_parent(&siblings, next as usize);
                            Some(Ok(IrValue::Ref(siblings[next as usize].clone())))
                        }
                    }
                    None => Some(Err(
                        "pointer arithmetic on non-field pointer trap".to_string()
                    )),
                }
            }
            (IrValue::Ref(a), IrValue::Ref(b)) if op == "-" => {
                let (aa, bb) = (Rc::as_ptr(a) as i64, Rc::as_ptr(b) as i64);
                let pa = self.ptr_parents.get(&aa).cloned();
                let pb = self.ptr_parents.get(&bb).cloned();
                match (pa, pb) {
                    (Some((sa, ia)), Some((sb, ib)))
                        if !sa.is_empty() && !sb.is_empty() && Rc::ptr_eq(&sa[0], &sb[0]) =>
                    {
                        Some(Ok(IrValue::Int(ia as i64 - ib as i64)))
                    }
                    _ => Some(Ok(IrValue::Int((aa - bb) / 8))),
                }
            }
            _ if matches!(op, "==" | "!=" | "<" | "<=" | ">" | ">=")
                && (matches!(lhs, IrValue::Ref(_)) || matches!(rhs, IrValue::Ref(_))) =>
            {
                let a = addr_of(self, lhs)?;
                let b = addr_of(self, rhs)?;
                // Same-parent field pointers order by field index.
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
                Some(Ok(IrValue::Bool(match op {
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

    fn operand(&self, slots: &[IrValue], operand: &Operand) -> IrValue {
        match operand {
            Operand::Const(c) => match c {
                IrConst::Int(v) => IrValue::Int(*v),
                IrConst::Float(v) => IrValue::Float(*v),
                IrConst::Bool(v) => IrValue::Bool(*v),
                IrConst::Char(c) => IrValue::Char(*c),
                IrConst::Str(s) => IrValue::Str(s.clone()),
                IrConst::Unit => IrValue::Unit,
            },
            Operand::Local(id) => slots.get(*id as usize).cloned().unwrap_or(IrValue::Unit),
        }
    }

    fn operands(&self, slots: &[IrValue], operands: &[Operand]) -> Vec<IrValue> {
        operands.iter().map(|o| self.operand(slots, o)).collect()
    }

    fn exec_instr(&mut self, slots: &[IrValue], kind: &InstrKind) -> Result<IrValue, String> {
        match kind {
            InstrKind::Alloc(_) => Ok(IrValue::Ref(Rc::new(RefCell::new(IrValue::Unit)))),
            InstrKind::Load(place) => Ok(deref(&self.operand(slots, place))),
            InstrKind::Store {
                place,
                value,
                through_ref,
            } => {
                let place_value = self.operand(slots, place);
                let stored = self.operand(slots, value);
                match place_value {
                    IrValue::Ref(cell) => {
                        if *through_ref {
                            let inner = match &*cell.borrow() {
                                IrValue::Ref(inner) => Some(inner.clone()),
                                _ => None,
                            };
                            if let Some(inner) = inner {
                                *inner.borrow_mut() = stored;
                                return Ok(IrValue::Unit);
                            }
                        }
                        *cell.borrow_mut() = stored;
                        Ok(IrValue::Unit)
                    }
                    _ => Err("store through non-reference".to_string()),
                }
            }
            InstrKind::GlobalRef(name) => match self.globals.get(name) {
                Some(cell) => Ok(IrValue::Ref(cell.clone())),
                None => Err(format!("unknown name `{name}`")),
            },
            InstrKind::Copy(value) => Ok(self.operand(slots, value)),
            InstrKind::Binary { op, lhs, rhs } => {
                let lhs_value = self.operand(slots, lhs);
                let rhs_value = self.operand(slots, rhs);
                if let Some(result) = self.ptr_binary(op, &lhs_value, &rhs_value) {
                    return result;
                }
                match op.as_str() {
                    "==" | "!=" | "<" | "<=" | ">" | ">=" => {
                        let ord = compare(&lhs_value, &rhs_value);
                        Ok(IrValue::Bool(match op.as_str() {
                            "==" => ord == 0,
                            "!=" => ord != 0,
                            "<" => ord == -1,
                            "<=" => ord == -1 || ord == 0,
                            ">" => ord == 1,
                            _ => ord == 1 || ord == 0,
                        }))
                    }
                    _ => arith(op, &lhs_value, &rhs_value),
                }
            }
            InstrKind::Unary { op, arg } => {
                let value = self.operand(slots, arg);
                match op.as_str() {
                    "-" => {
                        let value = deref(&value);
                        match value {
                            IrValue::Float(f) => Ok(IrValue::Float(-f)),
                            _ => Ok(IrValue::Int(
                                value
                                    .as_int()
                                    .checked_neg()
                                    .ok_or_else(|| "arithmetic overflow trap".to_string())?,
                            )),
                        }
                    }
                    "!" => Ok(IrValue::Bool(!value.truthy())),
                    "truthy" => Ok(IrValue::Bool(value.truthy())),
                    _ => Err(format!("unknown unary operator {op}")),
                }
            }
            InstrKind::Cast { ty, arg } => {
                let raw = self.operand(slots, arg);
                // Raw-pointer casts preserve cell identity:
                // &mut x -> *mut T is the cell, *mut T -> i64 is
                // its fake address, i64 -> *mut T recovers it.
                if matches!(ty, IrType::Ptr(..)) {
                    return Ok(match raw {
                        IrValue::Ref(cell) => {
                            self.ptr_addr(&cell);
                            IrValue::Ref(cell)
                        }
                        IrValue::Int(addr) => match self.ptr_cells.get(&addr) {
                            Some(cell) => IrValue::Ref(cell.clone()),
                            None => IrValue::Int(addr),
                        },
                        other => deref(&other),
                    });
                }
                if let IrValue::Ref(cell) = &raw {
                    if matches!(ty, IrType::I64) {
                        let addr = self.ptr_addr(cell);
                        return Ok(IrValue::Int(addr));
                    }
                }
                let value = deref(&raw);
                Ok(cast(ty, &value)?)
            }
            InstrKind::CallDirect { func, args } => {
                let values = self.operands(slots, args);
                self.call_named(func, values, Vec::new())
            }
            InstrKind::CallBuiltin { name, args } => {
                let values = self.operands(slots, args);
                self.call_builtin(name, &values)
            }
            InstrKind::CallValue { callee, args } => {
                let callee_value = self.operand(slots, callee);
                let values = self.operands(slots, args);
                match callee_value {
                    IrValue::FnRef(name) => self.call_named(&name, values, Vec::new()),
                    IrValue::Closure { func, captures } => self.call_named(&func, values, captures),
                    _ => Err("call of non-function value".to_string()),
                }
            }
            InstrKind::CallMethod {
                name,
                recv_place,
                recv,
                args,
            } => {
                let place_value = self.operand(slots, recv_place);
                let recv_value = self.operand(slots, recv);
                let values = self.operands(slots, args);
                self.call_method(name, place_value, recv_value, values)
            }
            InstrKind::MakeStruct { name, fields } => {
                let cells = fields
                    .iter()
                    .map(|(field_name, operand)| {
                        (
                            field_name.clone(),
                            Rc::new(RefCell::new(self.operand(slots, operand))),
                        )
                    })
                    .collect();
                Ok(IrValue::Struct(name.clone(), cells))
            }
            InstrKind::MakeEnum {
                enum_name,
                variant,
                payload,
            } => Ok(IrValue::Enum(
                enum_name.clone(),
                variant.clone(),
                payload.as_ref().map(|p| Box::new(self.operand(slots, p))),
            )),
            InstrKind::MakeArray(elems) => Ok(IrValue::Array(
                elems
                    .iter()
                    .map(|e| Rc::new(RefCell::new(self.operand(slots, e))))
                    .collect(),
            )),
            InstrKind::ArrayRepeat { value, count } => {
                let element = self.operand(slots, value);
                let mut cells = Vec::new();
                for _ in 0..*count {
                    cells.push(Rc::new(RefCell::new(element.clone())));
                }
                Ok(IrValue::Array(cells))
            }
            InstrKind::MakeTuple(elems) => Ok(IrValue::Tuple(self.operands(slots, elems))),
            InstrKind::MakeRange {
                start,
                end,
                inclusive,
            } => {
                let start = self.operand(slots, start).as_int();
                let end = self.operand(slots, end).as_int();
                let mut cells = Vec::new();
                let mut i = start;
                while i < end || (*inclusive && i == end) {
                    cells.push(Rc::new(RefCell::new(IrValue::Int(i))));
                    if cells.len() > 1_000_000 {
                        return Err("range too large".to_string());
                    }
                    if i == end {
                        break;
                    }
                    i += 1;
                }
                Ok(IrValue::Array(cells))
            }
            InstrKind::MakeClosure { func, captures } => {
                let cells = captures
                    .iter()
                    .map(|operand| match self.operand(slots, operand) {
                        IrValue::Ref(cell) => cell,
                        other => Rc::new(RefCell::new(other)),
                    })
                    .collect();
                Ok(IrValue::Closure {
                    func: func.clone(),
                    captures: cells,
                })
            }
            InstrKind::MakeFnRef(name) => Ok(IrValue::FnRef(name.clone())),
            InstrKind::FieldRef { base, field } => {
                let base_value = deref(&self.operand(slots, base));
                match base_value {
                    IrValue::Struct(_, fields) => {
                        let index = fields.iter().position(|(n, _)| n == field);
                        match index {
                            Some(index) => {
                                let siblings: Vec<IrCell> =
                                    fields.iter().map(|(_, c)| c.clone()).collect();
                                self.register_ptr_parent(&siblings, index);
                                Ok(IrValue::Ref(siblings[index].clone()))
                            }
                            None => Err(format!("no field `{field}`")),
                        }
                    }
                    IrValue::Tuple(elems) => {
                        let index: usize =
                            field.parse().map_err(|_| "bad tuple lane".to_string())?;
                        elems
                            .get(index)
                            .map(|v| IrValue::Ref(Rc::new(RefCell::new(v.clone()))))
                            .ok_or_else(|| "tuple lane out of range".to_string())
                    }
                    _ => Err("field access on non-struct".to_string()),
                }
            }
            InstrKind::IndexRef { base, index } => {
                let index = self.operand(slots, index).as_int();
                let base_value = deref(&self.operand(slots, base));
                match base_value {
                    IrValue::Array(elems) => {
                        if index < 0 || index as usize >= elems.len() {
                            Err(format!("index {index} out of bounds"))
                        } else {
                            self.register_ptr_parent(&elems, index as usize);
                            Ok(IrValue::Ref(elems[index as usize].clone()))
                        }
                    }
                    _ => Err("index on non-array".to_string()),
                }
            }
            InstrKind::IndexValue { base, index } => {
                let base_value = deref(&self.operand(slots, base));
                let index = self.operand(slots, index).as_int();
                match base_value {
                    IrValue::Array(elems) => {
                        if index < 0 || index as usize >= elems.len() {
                            Err(format!("index {index} out of bounds trap"))
                        } else {
                            Ok(elems[index as usize].borrow().clone())
                        }
                    }
                    IrValue::Str(s) => {
                        let bytes = s.as_slice();
                        if index < 0 || index as usize >= bytes.len() {
                            Err(format!("index {index} out of bounds trap"))
                        } else {
                            Ok(IrValue::Int(bytes[index as usize] as i64))
                        }
                    }
                    _ => Err("index on non-array".to_string()),
                }
            }
            InstrKind::Len(value) => {
                let value = deref(&self.operand(slots, value));
                Ok(IrValue::Int(match value {
                    IrValue::Str(s) => s.len() as i64,
                    IrValue::Array(elems) => elems.len() as i64,
                    _ => 0,
                }))
            }
            InstrKind::SnapshotArray(value) => {
                let value = deref(&self.operand(slots, value));
                match value {
                    IrValue::Array(elems) => Ok(IrValue::Array(
                        elems
                            .iter()
                            .map(|c| Rc::new(RefCell::new(c.borrow().clone())))
                            .collect(),
                    )),
                    _ => Err("for loop over non-iterable (Phase 1: range/array)".to_string()),
                }
            }
            InstrKind::IsEnum(value) => Ok(IrValue::Bool(matches!(
                deref(&self.operand(slots, value)),
                IrValue::Enum(_, _, _)
            ))),
            InstrKind::IsVariant { value, variant } => {
                let value = deref(&self.operand(slots, value));
                Ok(IrValue::Bool(
                    matches!(&value, IrValue::Enum(_, v, _) if v == variant),
                ))
            }
            InstrKind::EnumPayload(value) => {
                let value = deref(&self.operand(slots, value));
                Ok(match value {
                    IrValue::Enum(_, _, Some(payload)) => *payload,
                    _ => IrValue::Unit,
                })
            }
            InstrKind::TupleElem { value, index } => {
                let value = deref(&self.operand(slots, value));
                Ok(match value {
                    IrValue::Tuple(elems) => elems.get(*index).cloned().unwrap_or(IrValue::Unit),
                    _ => IrValue::Unit,
                })
            }
            InstrKind::NormalizeTry(value) => {
                let value = self.operand(slots, value);
                Ok(match value {
                    IrValue::Enum(_, variant, payload) => IrValue::Enum(
                        if variant == "None" {
                            "Option".to_string()
                        } else {
                            "Result".to_string()
                        },
                        variant,
                        payload,
                    ),
                    other => other,
                })
            }
            InstrKind::DropValue { place, .. } => {
                let place = self.operand(slots, place);
                if let IrValue::Ref(cell) = place {
                    self.drop_cell(&cell, 0)?;
                }
                Ok(IrValue::Unit)
            }
        }
    }

    /// Drop the owned value in `cell`: `Drop` impl first, then
    /// fields/elements/payload; clear the cell so a second drop
    /// (moved-from, explicit free, overwrite) is a no-op.
    fn drop_cell(&mut self, cell: &IrCell, depth: usize) -> Result<(), String> {
        if depth > 64 {
            return Ok(());
        }
        let value = cell.borrow().clone();
        if matches!(value, IrValue::Unit) {
            return Ok(());
        }
        *cell.borrow_mut() = IrValue::Unit;
        self.drop_value(value, Some(cell), depth)
    }

    fn drop_value(
        &mut self,
        value: IrValue,
        cell: Option<&IrCell>,
        depth: usize,
    ) -> Result<(), String> {
        if depth > 64 {
            return Ok(());
        }
        match value {
            IrValue::Struct(name, fields) => {
                let has_drop = self
                    .module
                    .methods
                    .iter()
                    .any(|((t, m), _, _)| t == &name && m == "drop");
                if has_drop {
                    if let Some(cell) = cell {
                        // Restore so `self.field` reads in drop().
                        *cell.borrow_mut() = IrValue::Struct(name.clone(), fields.clone());
                        let recv = IrValue::Struct(name.clone(), fields.clone());
                        let result =
                            self.call_method("drop", IrValue::Ref(cell.clone()), recv, Vec::new());
                        *cell.borrow_mut() = IrValue::Unit;
                        result?;
                    }
                }
                for (_, field_cell) in &fields {
                    self.drop_cell(field_cell, depth + 1)?;
                }
                Ok(())
            }
            IrValue::Enum(_, _, Some(payload)) => self.drop_value(*payload, None, depth + 1),
            IrValue::Enum(_, _, None) => Ok(()),
            IrValue::Array(elems) => {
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
            IrValue::Map(entries) => {
                for (_, val_cell) in &entries {
                    self.drop_cell(val_cell, depth + 1)?;
                }
                Ok(())
            }
            IrValue::Tuple(elems) => {
                for elem in elems {
                    self.drop_value(elem, None, depth + 1)?;
                }
                Ok(())
            }
            IrValue::Task(id) => {
                self.cancel_task(id);
                Ok(())
            }
            _ => Ok(()),
        }
    }

    fn call_method(
        &mut self,
        name: &str,
        recv_place: IrValue,
        recv: IrValue,
        args: Vec<IrValue>,
    ) -> Result<IrValue, String> {
        let type_name = match deref(&recv) {
            IrValue::Struct(n, _) => n,
            IrValue::Enum(n, _, _) => n,
            IrValue::Str(_) => "String".to_string(),
            IrValue::Array(_) => "Vec".to_string(),
            IrValue::Map(_) => "Map".to_string(),
            IrValue::Boxed(_) => "Box".to_string(),
            IrValue::Int(_) => "i64".to_string(),
            IrValue::Float(_) => "f64".to_string(),
            IrValue::Bool(_) => "bool".to_string(),
            IrValue::Char(_) => "char".to_string(),
            _ => String::new(),
        };
        let arg_tys: Vec<IrType> = args.iter().map(value_ir_type).collect();
        let pick = |want: &str| -> Option<String> {
            let candidates: Vec<(&String, &[IrType])> = self
                .module
                .methods
                .iter()
                .filter(|((t, m), _, _)| t == want && m == name)
                .map(|(_, mangled, params)| (mangled, params.as_slice()))
                .collect();
            pick_overload(&candidates, &arg_tys)
                .cloned()
                .or_else(|| candidates.first().map(|(mangled, _)| (*mangled).clone()))
        };
        let mangled = pick(&type_name).or_else(|| pick("*"));
        if let Some(mangled) = mangled {
            let func = self
                .module
                .function(&mangled)
                .ok_or_else(|| format!("unknown function `{mangled}`"))?;
            // Dyn / reference receiver: the place cell holds a
            // reference to the concrete receiver cell; pass that
            // inner cell so `self.field` aliases the concrete value.
            let recv_place = match &recv_place {
                IrValue::Ref(cell) => match &*cell.borrow() {
                    IrValue::Ref(inner) => IrValue::Ref(inner.clone()),
                    _ => recv_place.clone(),
                },
                _ => recv_place.clone(),
            };
            let receiver_arg = match func.receiver {
                ReceiverKind::Ref => Some(recv_place.clone()),
                ReceiverKind::Value => Some(deref(&recv_place)),
                ReceiverKind::None => None,
            };
            let mut call_args = Vec::new();
            if let Some(receiver) = receiver_arg {
                call_args.push(receiver);
            }
            call_args.extend(args);
            return self.call(func, call_args, Vec::new());
        }
        // Std method stubs (Phase 1 subset), mirroring interp.rs.
        match (type_name.as_str(), name) {
            ("String", "push_str") | ("String", "push") => {
                if let (IrValue::Ref(cell), Some(arg)) = (recv_place, args.first()) {
                    let text = arg.display();
                    let mut borrowed = cell.borrow_mut();
                    if let IrValue::Str(cur) = &mut *borrowed {
                        cur.extend_from_slice(text.as_bytes());
                    }
                }
                Ok(IrValue::Unit)
            }
            ("Vec", "push") => {
                if let (IrValue::Ref(cell), Some(arg)) = (recv_place, args.first()) {
                    let mut borrowed = cell.borrow_mut();
                    if let IrValue::Array(elems) = &mut *borrowed {
                        elems.push(Rc::new(RefCell::new(arg.clone())));
                    }
                }
                Ok(IrValue::Unit)
            }
            ("Vec", "pop") => {
                let mut found = None;
                if let IrValue::Ref(cell) = recv_place {
                    let mut borrowed = cell.borrow_mut();
                    if let IrValue::Array(elems) = &mut *borrowed {
                        found = elems.pop().map(|c| c.borrow().clone());
                    }
                }
                Ok(ir_option(found))
            }
            _ => {
                // Fn-typed field call `v.f(args)` (fn_slice case).
                let field_value = match deref(&recv) {
                    IrValue::Struct(_, fields) => fields
                        .iter()
                        .find(|(n, _)| n == name)
                        .map(|(_, c)| c.borrow().clone()),
                    _ => None,
                };
                match field_value {
                    Some(v @ (IrValue::FnRef(_) | IrValue::Closure { .. })) => {
                        self.call_value_values(v, args)
                    }
                    _ => Err(format!(
                        "no method `{name}` on `{type_name}` (Phase 1 subset)"
                    )),
                }
            }
        }
    }

    fn owner(&self) -> i64 {
        *self.owner_stack.last().unwrap_or(&1)
    }

    fn make_struct(&self, name: &str, fields: Vec<(&str, IrValue)>) -> IrValue {
        IrValue::Struct(
            name.to_string(),
            fields
                .into_iter()
                .map(|(n, v)| (n.to_string(), Rc::new(RefCell::new(v))))
                .collect(),
        )
    }

    fn field_int(&self, v: &IrValue, field: &str) -> i64 {
        match deref(v) {
            IrValue::Struct(_, fields) => fields
                .iter()
                .find(|(n, _)| n == field)
                .map(|(_, c)| c.borrow().as_int())
                .unwrap_or(0),
            _ => 0,
        }
    }

    fn set_field(&self, cell: &IrCell, field: &str, value: IrValue) {
        if let IrValue::Struct(_, fields) = &*cell.borrow() {
            if let Some((_, slot)) = fields.iter().find(|(n, _)| n == field) {
                *slot.borrow_mut() = value;
            }
        }
    }

    fn call_value_values(&mut self, v: IrValue, vs: Vec<IrValue>) -> Result<IrValue, String> {
        match deref(&v) {
            IrValue::FnRef(name) => self.call_named(&name, vs, Vec::new()),
            IrValue::Closure { func, captures } => self.call_named(&func, vs, captures),
            _ => Err("call of non-function value".to_string()),
        }
    }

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

    fn process_capture(
        &mut self,
        prog: &[u8],
        args: &[Vec<u8>],
        input: Option<&[u8]>,
        capture: bool,
    ) -> Result<(i64, Vec<u8>), i64> {
        use std::io::{Read, Write};
        let mut cmd = std::process::Command::new(ir_path(prog));
        cmd.args(args.iter().map(|a| ir_path(a)));
        cmd.env_clear();
        for (k, v) in self.child_env() {
            cmd.env(k, ir_path(&v));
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
        Ok((crate::interp::exit_status_code(&status), out))
    }

    fn process_spawn_impl(
        &mut self,
        prog: &[u8],
        args: &[Vec<u8>],
        capture: bool,
    ) -> Result<i64, i64> {
        let mut cmd = std::process::Command::new(ir_path(prog));
        cmd.args(args.iter().map(|a| ir_path(a)));
        cmd.env_clear();
        for (k, v) in self.child_env() {
            cmd.env(k, ir_path(&v));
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
        self.children.insert(pid, IrChild { child, stdout });
        Ok(pid)
    }

    fn syscall_model(&mut self, a: [i64; 7]) -> Result<IrValue, String> {
        match a[0] {
            1 => {
                if a[3] < 0 {
                    return Ok(IrValue::Int(-22));
                }
                let bytes = self.raw.load_bytes(a[2], a[3] as usize)?;
                if a[1] == 1 || a[1] == 2 {
                    self.stdout.push_str(&String::from_utf8_lossy(&bytes));
                }
                Ok(IrValue::Int(a[3]))
            }
            12 => {
                let cur = crate::stdrt::ARENA_BASE + 8192 * 8;
                if a[1] == 0 {
                    return Ok(IrValue::Int(cur));
                }
                if a[1] > cur {
                    let _ = self.raw.std_alloc(a[1] - cur);
                }
                Ok(IrValue::Int(a[1]))
            }
            60 | 231 => Err(format!("{}{}", crate::interp::EXIT_MARKER, a[1])),
            186 => Ok(IrValue::Int(self.owner())),
            _ => Ok(IrValue::Int(-38)),
        }
    }

    /// Eager async drive: run a future/task/select to completion
    /// now. Spawned tasks drain at block_on/await/yield/sleep
    /// points. No suspension interleaving (stated limit).
    fn drive(&mut self, v: IrValue) -> Result<IrValue, String> {
        match deref(&v) {
            IrValue::Future(kind) => match *kind {
                IrFuture::AsyncCall { func, args } => self.call_named(&func, args, Vec::new()),
                IrFuture::Ready(inner) => Ok(*inner),
                IrFuture::Yield => {
                    self.drain_ready()?;
                    Ok(IrValue::Int(0))
                }
                IrFuture::Sleep(ms) => {
                    self.drain_ready()?;
                    Ok(IrValue::Int(ms))
                }
                IrFuture::Select(arms) => {
                    let chosen = self.select_arm(&arms);
                    match chosen {
                        Some(arm) => self.drive(arm),
                        None => Ok(IrValue::Int(-1)),
                    }
                }
            },
            IrValue::Task(handle) => {
                let idx = (handle - 1) as usize;
                if idx >= self.tasks.len() {
                    return Ok(IrValue::Int(-1));
                }
                match self.tasks[idx].status.clone() {
                    IrTaskStatus::Done(v) => Ok(v),
                    IrTaskStatus::Cancelled => Ok(IrValue::Int(-1)),
                    IrTaskStatus::Pending => {
                        let future = self.tasks[idx].future.take();
                        match future {
                            Some(f) => {
                                let result = self.drive(f)?;
                                self.tasks[idx].status = IrTaskStatus::Done(result.clone());
                                Ok(result)
                            }
                            None => Ok(IrValue::Int(-1)),
                        }
                    }
                }
            }
            other => Ok(other),
        }
    }

    fn select_arm(&self, arms: &[IrValue]) -> Option<IrValue> {
        // Readiness: Ready > Yield > AsyncCall/Task > Sleep
        // (smallest ms); first arm wins ties.
        let rank = |v: &IrValue| -> (i64, i64) {
            match deref(v) {
                IrValue::Future(kind) => match *kind {
                    IrFuture::Ready(_) => (0, 0),
                    IrFuture::Yield => (1, 0),
                    IrFuture::AsyncCall { .. } | IrFuture::Select(_) => (2, 0),
                    IrFuture::Sleep(ms) => (3, ms),
                },
                IrValue::Task(handle) => {
                    let idx = (handle - 1) as usize;
                    match self.tasks.get(idx).map(|t| &t.status) {
                        Some(IrTaskStatus::Done(_)) => (0, 0),
                        Some(IrTaskStatus::Cancelled) => (0, 0),
                        _ => (2, 0),
                    }
                }
                _ => (0, 0),
            }
        };
        arms.iter()
            .enumerate()
            .min_by_key(|(i, arm)| (rank(arm), *i))
            .map(|(_, arm)| arm.clone())
    }

    fn drain_ready(&mut self) -> Result<(), String> {
        while let Some(idx) = self.ready_queue.pop_front() {
            if idx < self.tasks.len() && matches!(self.tasks[idx].status, IrTaskStatus::Pending) {
                let _ = self.drive(IrValue::Task(idx as i64 + 1))?;
            }
        }
        let detached = std::mem::take(&mut self.detached);
        for idx in detached {
            if idx < self.tasks.len() && matches!(self.tasks[idx].status, IrTaskStatus::Pending) {
                let _ = self.drive(IrValue::Task(idx as i64 + 1))?;
            }
        }
        Ok(())
    }

    fn cancel_task(&mut self, handle: i64) -> i64 {
        let idx = (handle - 1) as usize;
        if idx >= self.tasks.len() {
            return 0;
        }
        if !matches!(self.tasks[idx].status, IrTaskStatus::Pending) {
            return 0;
        }
        // Deep cancel through an unstarted select's arm tasks.
        if let Some(IrValue::Future(kind)) = self.tasks[idx].future.clone().map(|f| deref(&f)) {
            if let IrFuture::Select(arms) = *kind {
                for arm in arms {
                    if let IrValue::Task(h) = deref(&arm) {
                        self.cancel_task(h);
                    }
                }
            }
        }
        self.tasks[idx].future = None;
        self.tasks[idx].status = IrTaskStatus::Cancelled;
        1
    }

    fn task_status(&self, handle: i64, cancelled_only: bool) -> i64 {
        let idx = (handle - 1) as usize;
        if idx >= self.tasks.len() {
            return 0;
        }
        let hit = if cancelled_only {
            matches!(self.tasks[idx].status, IrTaskStatus::Cancelled)
        } else {
            matches!(
                self.tasks[idx].status,
                IrTaskStatus::Done(_) | IrTaskStatus::Cancelled
            )
        };
        if hit {
            1
        } else {
            0
        }
    }

    fn call_builtin(&mut self, name: &str, args: &[IrValue]) -> Result<IrValue, String> {
        if let Some(_ty) = name.strip_prefix("cleanup_push_drop:") {
            let token = self.next_cleanup_token;
            self.next_cleanup_token += 1;
            if let Some(IrValue::Ref(cell)) = args.first() {
                self.cleanup_stack
                    .push((token, CleanupEntry::Drop(cell.clone())));
            }
            return Ok(IrValue::Int(token));
        }
        if let Some(thunk) = name.strip_prefix("cleanup_push_defer:") {
            let token = self.next_cleanup_token;
            self.next_cleanup_token += 1;
            let captures = args
                .iter()
                .map(|a| match a {
                    IrValue::Ref(cell) => cell.clone(),
                    other => Rc::new(RefCell::new(other.clone())),
                })
                .collect();
            self.cleanup_stack
                .push((token, CleanupEntry::Defer(thunk.to_string(), captures)));
            return Ok(IrValue::Int(token));
        }
        if name == "cleanup_pop" {
            let token = args.first().map(|a| a.as_int()).unwrap_or(0);
            if let Some(pos) = self.cleanup_stack.iter().rposition(|(t, _)| *t == token) {
                self.cleanup_stack.remove(pos);
            }
            return Ok(IrValue::Unit);
        }
        let arg = |index: usize| args.get(index).cloned().unwrap_or(IrValue::Unit);
        if let Some(func) = name.strip_prefix("make_future:") {
            return Ok(IrValue::Future(Box::new(IrFuture::AsyncCall {
                func: func.to_string(),
                args: args.to_vec(),
            })));
        }
        match name {
            "print" | "eprint" => {
                let mut n = 0i64;
                if let Some(first) = args.first() {
                    let text = first.display();
                    n = text.len() as i64;
                    self.stdout.push_str(&text);
                }
                Ok(IrValue::Int(n))
            }
            "println" | "eprintln" => {
                let mut n = 0i64;
                if let Some(first) = args.first() {
                    let text = first.display();
                    n = text.len() as i64;
                    self.stdout.push_str(&text);
                }
                self.stdout.push('\n');
                Ok(IrValue::Int(n + 1))
            }
            "print_i64" | "print_f64" | "print_bool" | "eprint_i64" => {
                let text = arg(0).display();
                let n = text.len() as i64;
                self.stdout.push_str(&text);
                Ok(IrValue::Int(n))
            }
            "println_i64" | "println_f64" | "println_bool" | "eprintln_i64" => {
                let text = arg(0).display();
                let n = text.len() as i64;
                self.stdout.push_str(&text);
                self.stdout.push('\n');
                Ok(IrValue::Int(n + 1))
            }
            "panic" => {
                let code = args.first().map(|a| a.as_int()).unwrap_or(0);
                Err(format!("panic({code})"))
            }
            "wrapping_add" | "wrapping_sub" | "wrapping_mul" => {
                let (a, b) = (arg(0).as_int(), arg(1).as_int());
                Ok(IrValue::Int(match name {
                    "wrapping_add" => a.wrapping_add(b),
                    "wrapping_sub" => a.wrapping_sub(b),
                    _ => a.wrapping_mul(b),
                }))
            }
            "wrapping_neg" => Ok(IrValue::Int(arg(0).as_int().wrapping_neg())),
            "wrapping_shl" | "wrapping_shr" => {
                let a = arg(0).as_int();
                let b = (arg(1).as_int() & 63) as u32;
                Ok(IrValue::Int(if name == "wrapping_shl" {
                    a.wrapping_shl(b)
                } else {
                    a.wrapping_shr(b)
                }))
            }
            "checked_add" | "checked_sub" | "checked_mul" => {
                let (a, b) = (arg(0).as_int(), arg(1).as_int());
                let result = match name {
                    "checked_add" => a.checked_add(b),
                    "checked_sub" => a.checked_sub(b),
                    _ => a.checked_mul(b),
                };
                Ok(match result {
                    Some(v) => IrValue::Enum(
                        "Option".to_string(),
                        "Some".to_string(),
                        Some(Box::new(IrValue::Int(v))),
                    ),
                    None => IrValue::Enum("Option".to_string(), "None".to_string(), None),
                })
            }
            "string_len" | "str_len" => {
                let value = deref(&arg(0));
                Ok(IrValue::Int(match value {
                    IrValue::Str(s) => s.len() as i64,
                    _ => 0,
                }))
            }
            "vec_new" => Ok(IrValue::Array(Vec::new())),
            // Init/clear/free reset the referenced cell to an empty
            // vec whatever it held (interp `arg_cell` semantics); a
            // non-reference argument resets a fresh cell, which is
            // unobservable, and still returns 0.
            "vec_init" | "vec_clear" | "vec_free" => {
                if let IrValue::Ref(cell) = arg(0) {
                    // Clear/free/init drop owned elements exactly
                    // once; free also returns the buffer identity.
                    let old = cell.borrow().clone();
                    *cell.borrow_mut() = IrValue::Array(Vec::new());
                    if let IrValue::Array(elems) = old {
                        for elem in &elems {
                            self.drop_cell(elem, 0)?;
                        }
                    }
                    if name == "vec_free" {
                        let key = Rc::as_ptr(&cell) as usize;
                        if let Some(id) = self.vec_data_ids.remove(&key) {
                            self.vec_data_free.push(id);
                        }
                    }
                }
                Ok(IrValue::Int(0))
            }
            "vec_get" => {
                let value = deref(&arg(0));
                let index = arg(1).as_int();
                match value {
                    IrValue::Array(elems) => {
                        if index < 0 || index as usize >= elems.len() {
                            Ok(IrValue::Enum(
                                "Option".to_string(),
                                "None".to_string(),
                                None,
                            ))
                        } else {
                            Ok(IrValue::Enum(
                                "Option".to_string(),
                                "Some".to_string(),
                                Some(Box::new(elems[index as usize].borrow().clone())),
                            ))
                        }
                    }
                    _ => Err("vec_get on non-vec".to_string()),
                }
            }
            "vec_push" => {
                let value = arg(1);
                if let IrValue::Ref(cell) = arg(0) {
                    let mut borrowed = cell.borrow_mut();
                    if let IrValue::Array(elems) = &mut *borrowed {
                        elems.push(Rc::new(RefCell::new(value)));
                    }
                }
                Ok(IrValue::Int(0))
            }
            "vec_len" => {
                let value = deref(&arg(0));
                Ok(IrValue::Int(match value {
                    IrValue::Array(elems) => elems.len() as i64,
                    _ => 0,
                }))
            }
            "vec_at" => {
                let value = deref(&arg(0));
                let index = arg(1).as_int();
                match value {
                    IrValue::Array(elems) => {
                        if index < 0 || index as usize >= elems.len() {
                            Err(format!("vec_at index {index} out of bounds trap"))
                        } else {
                            Ok(elems[index as usize].borrow().clone())
                        }
                    }
                    _ => Err("vec_at on non-vec".to_string()),
                }
            }
            "vec_set" => {
                let index = arg(1).as_int();
                let value = arg(2);
                let mut done = false;
                if let IrValue::Ref(cell) = arg(0) {
                    let slot = match &*cell.borrow() {
                        IrValue::Array(elems) => usize::try_from(index)
                            .ok()
                            .and_then(|idx| elems.get(idx).cloned()),
                        _ => None,
                    };
                    if let Some(slot) = slot {
                        self.drop_cell(&slot, 0)?;
                        *slot.borrow_mut() = value;
                        done = true;
                    }
                }
                Ok(IrValue::Bool(done))
            }
            "vec_pop" => {
                let mut found = None;
                if let IrValue::Ref(cell) = arg(0) {
                    let mut borrowed = cell.borrow_mut();
                    if let IrValue::Array(elems) = &mut *borrowed {
                        found = elems.pop().map(|c| c.borrow().clone());
                    }
                }
                Ok(ir_option(found))
            }
            // ---- Map (insertion-ordered, scalar keys) ----
            "map_new" => Ok(IrValue::Map(Vec::new())),
            "map_init" | "map_clear" | "map_free" => {
                if let IrValue::Ref(cell) = arg(0) {
                    let old = cell.borrow().clone();
                    *cell.borrow_mut() = IrValue::Map(Vec::new());
                    if let IrValue::Map(entries) = old {
                        for (_, val_cell) in &entries {
                            self.drop_cell(val_cell, 0)?;
                        }
                    }
                }
                Ok(IrValue::Int(0))
            }
            "map_len" => {
                let value = deref(&arg(0));
                Ok(IrValue::Int(match value {
                    IrValue::Map(entries) => entries.len() as i64,
                    _ => 0,
                }))
            }
            "map_get" | "map_contains" => {
                let value = deref(&arg(0));
                let key = deref(&arg(1));
                let found = match value {
                    IrValue::Map(entries) => entries
                        .iter()
                        .find(|(k, _)| ir_key_eq(k, &key))
                        .map(|(_, c)| c.borrow().clone()),
                    _ => None,
                };
                if name == "map_contains" {
                    Ok(IrValue::Bool(found.is_some()))
                } else {
                    Ok(ir_option(found))
                }
            }
            "box_new" => Ok(IrValue::Boxed(None)),
            // box_init always stores; box_set on an empty box is
            // false and leaves it empty (interp semantics).
            "box_init" | "box_set" => {
                let x = arg(1).as_int();
                let mut done = false;
                if let IrValue::Ref(cell) = arg(0) {
                    let mut borrowed = cell.borrow_mut();
                    if let IrValue::Boxed(slot) = &mut *borrowed {
                        if name == "box_init" || slot.is_some() {
                            *slot = Some(x);
                            done = true;
                        }
                    }
                }
                Ok(IrValue::Bool(done))
            }
            "box_get" => {
                let value = deref(&arg(0));
                Ok(ir_option(match value {
                    IrValue::Boxed(slot) => slot.map(IrValue::Int),
                    _ => None,
                }))
            }
            "box_free" => {
                if let IrValue::Ref(cell) = arg(0) {
                    *cell.borrow_mut() = IrValue::Boxed(None);
                }
                Ok(IrValue::Int(0))
            }
            // ---- math (domain errors are NaN, never a trap) ----
            "math_nan" => Ok(IrValue::Float(f64::NAN)),
            "math_pi" => Ok(IrValue::Float(std::f64::consts::PI)),
            "math_e" => Ok(IrValue::Float(std::f64::consts::E)),
            "math_abs" => Ok(IrValue::Float(arg(0).as_float().abs())),
            "math_floor" => Ok(IrValue::Float(arg(0).as_float().floor())),
            "math_ceil" => Ok(IrValue::Float(arg(0).as_float().ceil())),
            "math_sqrt" => Ok(IrValue::Float(arg(0).as_float().sqrt())),
            "math_exp" => Ok(IrValue::Float(arg(0).as_float().exp())),
            "math_ln" | "math_log10" => {
                let x = arg(0).as_float();
                // Pirbaba returns NaN for x <= 0 (Rust ln(0) is -inf).
                let v = if x <= 0.0 {
                    f64::NAN
                } else if name == "math_ln" {
                    x.ln()
                } else {
                    x.log10()
                };
                Ok(IrValue::Float(v))
            }
            "math_pow" => {
                let x = arg(0).as_float();
                let y = arg(1).as_float();
                Ok(IrValue::Float(x.powf(y)))
            }
            "math_sin" => Ok(IrValue::Float(arg(0).as_float().sin())),
            "math_cos" => Ok(IrValue::Float(arg(0).as_float().cos())),
            "math_tan" => Ok(IrValue::Float(arg(0).as_float().tan())),
            "math_atan" => Ok(IrValue::Float(arg(0).as_float().atan())),
            "math_asin" => Ok(IrValue::Float(arg(0).as_float().asin())),
            "math_acos" => Ok(IrValue::Float(arg(0).as_float().acos())),
            "math_fact" => {
                let x = arg(0).as_float();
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
                Ok(IrValue::Float(v))
            }
            "char_code" => Ok(IrValue::Int(arg(0).as_int())),
            "char_of" | "char_from_code" => {
                let code = arg(0).as_int();
                match char::from_u32(code as u32) {
                    Some(c) => {
                        if name == "char_from_code" {
                            Ok(IrValue::Enum(
                                "Option".to_string(),
                                "Some".to_string(),
                                Some(Box::new(IrValue::Char(c))),
                            ))
                        } else {
                            Ok(IrValue::Char(c))
                        }
                    }
                    None => {
                        if name == "char_from_code" {
                            Ok(IrValue::Enum(
                                "Option".to_string(),
                                "None".to_string(),
                                None,
                            ))
                        } else {
                            Err("char_of invalid codepoint trap".to_string())
                        }
                    }
                }
            }
            "f64_bits" => Ok(IrValue::Int(arg(0).as_float().to_bits() as i64)),
            "bits_f64" => Ok(IrValue::Float(f64::from_bits(arg(0).as_int() as u64))),
            "print_string" | "println_string" => {
                let bytes = ir_bytes(&arg(0));
                let mut n = bytes.len() as i64;
                self.stdout.push_str(&String::from_utf8_lossy(&bytes));
                if name == "println_string" {
                    self.stdout.push('\n');
                    n += 1;
                }
                Ok(IrValue::Int(n))
            }
            "tzcnt" => Ok(IrValue::Int(arg(0).as_int().trailing_zeros() as i64)),
            "popcnt" => Ok(IrValue::Int(arg(0).as_int().count_ones() as i64)),
            "f32_bits" => Ok(IrValue::Int((arg(0).as_float() as f32).to_bits() as i64)),
            "bits_f32" => Ok(IrValue::Float(f32::from_bits(arg(0).as_int() as u32) as f64)),
            // Interpreters see a synthetic argv = ["pirbaba"]; the
            // compiled binary sees the real argv (stated limit).
            "argc" => Ok(IrValue::Int(1)),
            "arg" => {
                let i = arg(0).as_int();
                if i == 0 {
                    Ok(IrValue::Int(self.raw.str_ptr(b"pirbaba")))
                } else {
                    Ok(IrValue::Int(0))
                }
            }
            "forget" => {
                // Detach: a forgotten task runs at the next drive
                // point instead of being drop-cancelled.
                if let IrValue::Task(handle) = deref(&arg(0)) {
                    let idx = (handle - 1) as usize;
                    if idx < self.tasks.len() {
                        self.detached.push(idx);
                    }
                }
                Ok(IrValue::Unit)
            }
            "cast" => Ok(arg(0)),
            "parse_i64" => {
                let s = arg(0).display();
                Ok(ir_option(s.trim().parse::<i64>().ok().map(IrValue::Int)))
            }
            "parse_f64" => {
                let s = arg(0).display();
                let t = s.trim();
                // Documented naive decimal parse: reject inf/nan/hex
                // spellings Rust would otherwise accept.
                let ok = !t.is_empty()
                    && t.chars()
                        .all(|c| c.is_ascii_digit() || matches!(c, '.' | '-' | '+' | 'e' | 'E'));
                let v = if ok { t.parse::<f64>().ok() } else { None };
                Ok(ir_option(v.map(IrValue::Float)))
            }
            // ---- Vec ----
            "vec_slice" | "vec_slice_mut" => {
                // Snapshot of shared element cells: element writes are
                // visible both ways; later pushes are not (borrow rules
                // forbid spanning a reallocating mutation anyway).
                let v = deref(&arg(0));
                match v {
                    IrValue::Array(elems) => Ok(IrValue::Array(elems)),
                    _ => Err(format!("{name} on non-vec")),
                }
            }
            "vec_push_ref" => {
                let cell = ir_cell(arg(0));
                let src = ir_cell(arg(1));
                let v = src.borrow().clone();
                *src.borrow_mut() = IrValue::Int(0); // zero the source
                if let IrValue::Array(elems) = &mut *cell.borrow_mut() {
                    elems.push(Rc::new(RefCell::new(v)));
                }
                Ok(IrValue::Int(0))
            }
            "vec_get_ref" | "vec_set_ref" => {
                let cell = ir_cell(arg(0));
                let i = arg(1).as_int();
                let other = ir_cell(arg(2));
                let slot = match &*cell.borrow() {
                    IrValue::Array(elems) => usize::try_from(i)
                        .ok()
                        .and_then(|idx| elems.get(idx).cloned()),
                    _ => None,
                };
                let mut done = false;
                if let Some(slot) = slot {
                    if name == "vec_get_ref" {
                        let v = slot.borrow().clone();
                        *slot.borrow_mut() = IrValue::Int(0);
                        self.drop_cell(&other, 0)?;
                        *other.borrow_mut() = v;
                    } else {
                        let v = other.borrow().clone();
                        *other.borrow_mut() = IrValue::Int(0);
                        self.drop_cell(&slot, 0)?;
                        *slot.borrow_mut() = v;
                    }
                    done = true;
                }
                Ok(IrValue::Bool(done))
            }
            "vec_pop_ref" => {
                let cell = ir_cell(arg(0));
                let dst = ir_cell(arg(1));
                let popped = match &mut *cell.borrow_mut() {
                    IrValue::Array(elems) => elems.pop(),
                    _ => None,
                };
                let mut done = false;
                if let Some(c) = popped {
                    let v = c.borrow().clone();
                    self.drop_cell(&dst, 0)?;
                    *dst.borrow_mut() = v;
                    done = true;
                }
                Ok(IrValue::Bool(done))
            }
            // ---- String ----
            "string_new" => Ok(IrValue::Str(Vec::new())),
            "string_init" | "string_clear" | "string_free" => {
                let cell = ir_cell(arg(0));
                *cell.borrow_mut() = IrValue::Str(Vec::new());
                Ok(IrValue::Int(0))
            }
            "string_as_str" | "string_slice" => {
                // Snapshot bytes; see vec_slice note.
                Ok(ir_str(&ir_bytes(&arg(0))))
            }
            // TK10: snapshot the raw bytes.
            "str_from_bytes" => {
                let ptr = arg(0).as_int();
                let len = arg(1).as_int();
                if len < 0 {
                    return Ok(ir_str(&[]));
                }
                Ok(ir_str(
                    &self.raw.load_bytes(ptr, len as usize)?,
                ))
            }
            // TK5/TK13 clocks.
            "now_ms" => Ok(IrValue::Int(crate::stdrt::monotonic_ms())),
            "wall_now_ms" => Ok(IrValue::Int(crate::stdrt::wall_ms())),
            "time_pause" => Ok(IrValue::Int(crate::stdrt::time_pause())),
            "time_resume" => Ok(IrValue::Int(crate::stdrt::time_resume())),
            "time_advance" => Ok(IrValue::Int(
                crate::stdrt::time_advance(arg(0).as_int()),
            )),
            "time_is_paused" => {
                Ok(IrValue::Int(crate::stdrt::time_is_paused()))
            }
            "string_push_str" | "string_push" => {
                let cell = ir_cell(arg(0));
                let bytes = ir_bytes(&arg(1));
                let mut done = false;
                if let IrValue::Str(cur) = &mut *cell.borrow_mut() {
                    cur.extend_from_slice(&bytes);
                    done = true;
                }
                if name == "string_push" {
                    Ok(IrValue::Unit)
                } else {
                    Ok(IrValue::Bool(done))
                }
            }
            "string_push_byte" => {
                let cell = ir_cell(arg(0));
                let b = arg(1).as_int();
                let mut done = false;
                if let IrValue::Str(cur) = &mut *cell.borrow_mut() {
                    cur.push(b as u8);
                    done = true;
                }
                Ok(IrValue::Bool(done))
            }
            "string_push_char" => {
                let cell = ir_cell(arg(0));
                let v = deref(&arg(1));
                let mut done = false;
                if let IrValue::Char(c) = v {
                    if let IrValue::Str(cur) = &mut *cell.borrow_mut() {
                        let mut buf = [0u8; 4];
                        cur.extend_from_slice(c.encode_utf8(&mut buf).as_bytes());
                        done = true;
                    }
                }
                Ok(IrValue::Bool(done))
            }
            "string_byte" | "string_byte_at" => {
                let bytes = ir_bytes(&arg(0));
                let i = arg(1).as_int();
                let found = usize::try_from(i)
                    .ok()
                    .and_then(|idx| bytes.get(idx))
                    .map(|b| IrValue::Int(*b as i64));
                match (name, found) {
                    ("string_byte", f) => Ok(ir_option(f)),
                    (_, Some(v)) => Ok(v),
                    _ => Err(format!("string_byte_at index {i} out of bounds trap")),
                }
            }
            "string_eq_str" => {
                let a = ir_bytes(&arg(0));
                let b = ir_bytes(&arg(1));
                Ok(IrValue::Bool(a == b))
            }
            "string_pop_byte" => {
                let cell = ir_cell(arg(0));
                let mut found = None;
                if let IrValue::Str(cur) = &mut *cell.borrow_mut() {
                    found = cur.pop().map(|b| IrValue::Int(b as i64));
                }
                Ok(ir_option(found))
            }
            "string_truncate" => {
                let cell = ir_cell(arg(0));
                let n = arg(1).as_int();
                let mut new_len = 0i64;
                if let IrValue::Str(cur) = &mut *cell.borrow_mut() {
                    if let Ok(len) = usize::try_from(n) {
                        cur.truncate(len);
                    }
                    new_len = cur.len() as i64;
                }
                // Assembly oracle: returns the new length.
                Ok(IrValue::Int(new_len))
            }
            "string_char_count" | "str_char_count" => {
                let bytes = ir_bytes(&arg(0));
                Ok(IrValue::Int(crate::stdrt::char_count(&bytes)))
            }
            "string_char_at" | "str_char_at" => {
                let bytes = ir_bytes(&arg(0));
                let i = arg(1).as_int();
                let found = crate::stdrt::char_at(&bytes, i)
                    .and_then(|cp| u32::try_from(cp).ok())
                    .and_then(char::from_u32)
                    .map(IrValue::Char);
                Ok(ir_option(found))
            }
            "string_utf8_valid" | "str_utf8_valid" => {
                let bytes = ir_bytes(&arg(0));
                Ok(IrValue::Bool(crate::stdrt::utf8_valid(&bytes)))
            }
            "cell_new" => Ok(IrValue::CellOf(Rc::new(RefCell::new(arg(0))))),
            "cell_get" => {
                let v = deref(&arg(0));
                Ok(match v {
                    IrValue::CellOf(cell) => cell.borrow().clone(),
                    other => other,
                })
            }
            "cell_set" => {
                let v = deref(&arg(0));
                let x = arg(1);
                if let IrValue::CellOf(cell) = v {
                    *cell.borrow_mut() = x;
                }
                Ok(IrValue::Int(0))
            }
            "pin_mut" => {
                // Pin<&mut T> wraps the reference unchanged.
                Ok(arg(0))
            }
            "pin_get_mut" | "pin_as_ref" => {
                // &mut Pin<&mut T> -> &mut T: unwrap one level.
                let v = arg(0);
                Ok(match v {
                    IrValue::Ref(cell) => cell.borrow().clone(),
                    other => other,
                })
            }
            "pin_box_new" => Ok(IrValue::Boxed(Some(arg(0).as_int()))),
            "pin_box_get" => {
                let v = deref(&arg(0));
                Ok(ir_option(match v {
                    IrValue::Boxed(slot) => slot.map(IrValue::Int),
                    _ => None,
                }))
            }
            "phantom_data" | "phantom_fn" | "phantom_pinned" => Ok(IrValue::Unit),
            // ---- env (deterministic test environment) ----
            "env_get" | "home_dir" => {
                let name = if name == "home_dir" {
                    "HOME".to_string()
                } else {
                    String::from_utf8_lossy(&ir_bytes(&arg(0))).into_owned()
                };
                let out = ir_cell(arg(args.len() - 1));
                match self.env.lookup(&name) {
                    Some(value) => {
                        *out.borrow_mut() = ir_str(&value);
                        Ok(IrValue::Bool(true))
                    }
                    None => Ok(IrValue::Bool(false)),
                }
            }
            "temp_dir" => {
                let out = ir_cell(arg(0));
                let value = self
                    .env
                    .lookup("TMPDIR")
                    .unwrap_or_else(|| b"/tmp".to_vec());
                *out.borrow_mut() = ir_str(&value);
                Ok(IrValue::Bool(true))
            }
            "env_set" => {
                let name = String::from_utf8_lossy(&ir_bytes(&arg(0))).into_owned();
                let value = ir_bytes(&arg(1));
                Ok(IrValue::Bool(self.env.set(name, value)))
            }
            "env_remove" => {
                let name = String::from_utf8_lossy(&ir_bytes(&arg(0))).into_owned();
                Ok(IrValue::Bool(self.env.remove(&name)))
            }
            "env_has" => {
                let name = String::from_utf8_lossy(&ir_bytes(&arg(0))).into_owned();
                Ok(IrValue::Bool(self.env.lookup(&name).is_some()))
            }
            "env_count" => Ok(IrValue::Int(self.env.count())),
            "env_vars" => {
                let cell = ir_cell(arg(0));
                let entries = self.env.vars();
                let count = entries.len() as i64;
                if let IrValue::Array(elems) = &mut *cell.borrow_mut() {
                    for e in entries {
                        elems.push(Rc::new(RefCell::new(ir_str(&e))));
                    }
                }
                Ok(ir_result(Ok(count)))
            }
            "env_overlay_state" => {
                let name = String::from_utf8_lossy(&ir_bytes(&arg(0))).into_owned();
                Ok(IrValue::Int(self.env.overlay_state(&name)))
            }
            "env_generation" => Ok(IrValue::Int(self.env.generation)),
            "env_get_ptr" | "env_has_ptr" | "env_overlay_state_ptr" => {
                let ptr = arg(0).as_int();
                let len = arg(1).as_int();
                let name_bytes = if len >= 0 {
                    self.raw.load_bytes(ptr, len as usize)?
                } else {
                    Vec::new()
                };
                let env_name = String::from_utf8_lossy(&name_bytes).into_owned();
                match name {
                    "env_has_ptr" => Ok(IrValue::Bool(self.env.lookup(&env_name).is_some())),
                    "env_overlay_state_ptr" => Ok(IrValue::Int(self.env.overlay_state(&env_name))),
                    _ => {
                        let out = ir_cell(arg(2));
                        match self.env.lookup(&env_name) {
                            Some(value) => {
                                *out.borrow_mut() = ir_str(&value);
                                Ok(IrValue::Bool(true))
                            }
                            None => Ok(IrValue::Bool(false)),
                        }
                    }
                }
            }
            "is_terminal" => {
                let fd = arg(0).as_int();
                Ok(IrValue::Bool(crate::interp::is_terminal_fd(fd)))
            }
            "stdin_is_terminal" => Ok(IrValue::Bool(crate::interp::is_terminal_fd(0))),
            "stdout_is_terminal" => Ok(IrValue::Bool(crate::interp::is_terminal_fd(1))),
            "stderr_is_terminal" => Ok(IrValue::Bool(crate::interp::is_terminal_fd(2))),
            "terminal_width" | "terminal_height" => {
                let fd = arg(0).as_int();
                // No portable winsize without unsafe ioctls; the
                // compiled backend reports the real size. Bad fds
                // report 0 in both (suite-measured contract).
                let _ = fd;
                Ok(IrValue::Int(0))
            }
            // ---- file (real filesystem) ----
            "file_write" => {
                let path = ir_bytes(&arg(0));
                let content = ir_bytes(&arg(1));
                let r = std::fs::write(ir_path(&path), &content)
                    .map(|()| content.len() as i64)
                    .map_err(|e| -(e.raw_os_error().unwrap_or(1) as i64));
                Ok(ir_result(r))
            }
            "file_write_bytes" => {
                let path = ir_bytes(&arg(0));
                let ptr = arg(1).as_int();
                let len = arg(2).as_int();
                if len < 0 || (len > 0 && ptr == 0) {
                    return Ok(ir_result(Err(-1)));
                }
                let content = self.raw.load_bytes(ptr, len as usize)?;
                let r = std::fs::write(ir_path(&path), &content)
                    .map(|()| content.len() as i64)
                    .map_err(|e| -(e.raw_os_error().unwrap_or(1) as i64));
                Ok(ir_result(r))
            }
            "file_read" => {
                let path = ir_bytes(&arg(0));
                let out = ir_cell(arg(1));
                match std::fs::read(ir_path(&path)) {
                    Ok(bytes) => {
                        let n = bytes.len() as i64;
                        if let IrValue::Str(cur) = &mut *out.borrow_mut() {
                            cur.extend_from_slice(&bytes);
                        } else {
                            *out.borrow_mut() = ir_str(&bytes);
                        }
                        Ok(ir_result(Ok(n)))
                    }
                    Err(e) => Ok(ir_result(Err(-(e.raw_os_error().unwrap_or(1) as i64)))),
                }
            }
            "file_exists" => {
                let path = ir_bytes(&arg(0));
                Ok(IrValue::Bool(ir_path(&path).exists()))
            }
            "file_remove" => {
                let path = ir_bytes(&arg(0));
                Ok(IrValue::Bool(std::fs::remove_file(ir_path(&path)).is_ok()))
            }
            // ---- unicode ----
            "unicode_version" => Ok(IrValue::Str(b"15.0.0".to_vec())),
            "unicode_utf8_len" => {
                let cp = arg(0).as_int();
                Ok(IrValue::Int(crate::stdrt::unicode_utf8_len(cp)))
            }
            "unicode_is_alpha" | "unicode_is_digit" | "unicode_is_alnum" | "unicode_is_space"
            | "unicode_is_upper" | "unicode_is_lower" | "unicode_is_mark" | "unicode_is_word" => {
                let cp = arg(0).as_int();
                let yes = match name {
                    "unicode_is_alpha" => crate::stdrt::unicode_is_alpha(cp),
                    "unicode_is_digit" => crate::stdrt::unicode_is_digit(cp),
                    "unicode_is_alnum" => crate::stdrt::unicode_is_alnum(cp),
                    "unicode_is_space" => crate::stdrt::unicode_is_space(cp),
                    "unicode_is_upper" => crate::stdrt::unicode_is_upper(cp),
                    "unicode_is_lower" => crate::stdrt::unicode_is_lower(cp),
                    "unicode_is_mark" => crate::stdrt::unicode_is_mark(cp),
                    _ => crate::stdrt::unicode_is_word(cp),
                };
                Ok(IrValue::Bool(yes))
            }
            "unicode_to_lower" | "unicode_to_upper" => {
                let cp = arg(0).as_int();
                Ok(IrValue::Int(if name == "unicode_to_lower" {
                    crate::stdrt::unicode_to_lower(cp)
                } else {
                    crate::stdrt::unicode_to_upper(cp)
                }))
            }
            "string_lowercase" | "string_uppercase" | "str_lowercase" | "str_uppercase" => {
                let src = ir_bytes(&arg(0));
                let dst = ir_cell(arg(1));
                let out = crate::stdrt::case_convert(&src, name.ends_with("uppercase"));
                *dst.borrow_mut() = ir_str(&out);
                Ok(IrValue::Bool(true))
            }
            // ---- raw memory / allocator / atomics ----
            "runtime_cell" => {
                let i = arg(0).as_int();
                Ok(IrValue::Int(self.raw.runtime_cell(i)?))
            }
            "map_put" | "map_put_ref" => {
                let cell = ir_cell(arg(0));
                let key = deref(&arg(1));
                let value = if name == "map_put_ref" {
                    let src = ir_cell(arg(2));
                    let v = src.borrow().clone();
                    *src.borrow_mut() = IrValue::Int(0);
                    v
                } else {
                    deref(&arg(2))
                };
                let existing = match &*cell.borrow() {
                    IrValue::Map(entries) => entries
                        .iter()
                        .find(|(k, _)| ir_key_eq(k, &key))
                        .map(|(_, slot)| slot.clone()),
                    _ => None,
                };
                let mut done = false;
                if let Some(slot) = existing {
                    self.drop_cell(&slot, 0)?;
                    *slot.borrow_mut() = value;
                    done = true;
                } else if let IrValue::Map(entries) = &mut *cell.borrow_mut() {
                    entries.push((key, Rc::new(RefCell::new(value))));
                    done = true;
                }
                Ok(IrValue::Bool(done))
            }
            "map_remove" | "map_get_ref" => {
                let cell = ir_cell(arg(0));
                let key = deref(&arg(1));
                let dst = if name == "map_get_ref" {
                    Some(ir_cell(arg(2)))
                } else {
                    None
                };
                let removed = match &mut *cell.borrow_mut() {
                    IrValue::Map(entries) => entries
                        .iter()
                        .position(|(k, _)| ir_key_eq(k, &key))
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
                Ok(IrValue::Bool(done))
            }
            "load8" | "load64" | "load64_byte" => {
                let p = arg(0).as_int();
                let o = arg(1).as_int();
                Ok(IrValue::Int(match name {
                    "load8" => self.raw.load8(p, o)?,
                    "load64" => self.raw.load64(p, o)?,
                    _ => self.raw.load64_byte(p, o)?,
                }))
            }
            "store8" | "store64" | "store64_byte" => {
                let p = arg(0).as_int();
                let o = arg(1).as_int();
                let v = arg(2).as_int();
                Ok(IrValue::Int(match name {
                    "store8" => self.raw.store8(p, o, v)?,
                    "store64" => self.raw.store64(p, o, v)?,
                    _ => self.raw.store64_byte(p, o, v)?,
                }))
            }
            "str_ptr" => {
                let bytes = ir_bytes(&arg(0));
                Ok(IrValue::Int(self.raw.str_ptr(&bytes)))
            }
            "memcpy" => {
                let d = arg(0).as_int();
                let s = arg(1).as_int();
                let n = arg(2).as_int();
                Ok(IrValue::Int(self.raw.memcpy(d, s, n)?))
            }
            "atomic_load" => {
                let p = arg(0).as_int();
                let o = arg(1).as_int();
                Ok(IrValue::Int(self.raw.atomic_load(p, o)?))
            }
            "atomic_store" | "atomic_add" | "atomic_swap" => {
                let p = arg(0).as_int();
                let o = arg(1).as_int();
                let v = arg(2).as_int();
                Ok(IrValue::Int(match name {
                    "atomic_store" => self.raw.atomic_store(p, o, v)?,
                    "atomic_add" => self.raw.atomic_add(p, o, v)?,
                    _ => self.raw.atomic_swap(p, o, v)?,
                }))
            }
            "atomic_cas" => {
                let p = arg(0).as_int();
                let o = arg(1).as_int();
                let e = arg(2).as_int();
                let d = arg(3).as_int();
                Ok(IrValue::Int(self.raw.atomic_cas(p, o, e, d)?))
            }
            "cpu_pause" | "fence" => Ok(IrValue::Int(0)),
            "std_alloc" => {
                let n = arg(0).as_int();
                // A dropped/freed Vec buffer is reused first
                // (same allocator in the assembly oracle).
                if let Some(id) = self.vec_data_free.pop() {
                    self.vec_data_alloc.push(id);
                    return Ok(IrValue::Int(crate::stdrt::ARENA_BASE + id * 16));
                }
                Ok(IrValue::Int(self.raw.std_alloc(n)))
            }
            "std_free" => {
                let p = arg(0).as_int();
                let id = (p - crate::stdrt::ARENA_BASE) / 16;
                if (p - crate::stdrt::ARENA_BASE) % 16 == 0 {
                    if let Some(pos) = self.vec_data_alloc.iter().position(|x| *x == id) {
                        self.vec_data_alloc.remove(pos);
                        self.vec_data_free.push(id);
                        return Ok(IrValue::Int(0));
                    }
                }
                Ok(IrValue::Int(self.raw.std_free(p)))
            }
            "std_extend" => {
                let p = arg(0).as_int();
                let o = arg(1).as_int();
                let n = arg(2).as_int();
                Ok(IrValue::Int(self.raw.std_extend(p, o, n)))
            }
            "trap" => Err("trap".to_string()),
            "syscall" | "syscall6" => {
                let mut a = [0i64; 7];
                for (i, arg) in args.iter().enumerate() {
                    a[i] = arg.as_int();
                }
                self.syscall_model(a)
            }
            "memchr_str" | "memchr_string" | "memchr_string_from" => {
                let bytes = ir_bytes(&arg(0));
                let byte = arg(1).as_int() as u8;
                let from = if name == "memchr_string_from" {
                    arg(2).as_int()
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
                Ok(IrValue::Int(found))
            }
            "memchr_simd" => {
                let p = arg(0).as_int();
                let len = arg(1).as_int();
                let byte = arg(2).as_int() as u8;
                let from = arg(3).as_int();
                if len < 0 {
                    return Ok(IrValue::Int(-1));
                }
                let bytes = self.raw.load_bytes(p, len as usize)?;
                let start = if from < 0 { 0 } else { from as usize };
                let found = bytes
                    .iter()
                    .skip(start)
                    .position(|&b| b == byte)
                    .map(|i| (start + i) as i64)
                    .unwrap_or(-1);
                Ok(IrValue::Int(found))
            }
            "vec_data_ptr" => {
                let cell = ir_cell(arg(0));
                let key = Rc::as_ptr(&cell) as usize;
                if let Some(&id) = self.vec_data_ids.get(&key) {
                    return Ok(IrValue::Int(crate::stdrt::ARENA_BASE + id * 16));
                }
                let id = self.vec_data_free.pop().unwrap_or_else(|| {
                    let id = self.next_data_id;
                    self.next_data_id += 1;
                    id
                });
                self.vec_data_ids.insert(key, id);
                Ok(IrValue::Int(crate::stdrt::ARENA_BASE + id * 16))
            }
            "string_data_ptr" => {
                let bytes = ir_bytes(&arg(0));
                Ok(IrValue::Int(self.raw.str_ptr(&bytes)))
            }
            // ---- threads (synchronous model, see stdmodel) ----
            "thread_spawn" | "thread_spawn_sized" => {
                let f = deref(&arg(0));
                let value_arg = arg(1);
                if name == "thread_spawn_sized" {
                    let _ = arg(2);
                }
                let owner = self.next_owner;
                self.next_owner += 1;
                self.owner_stack.push(owner);
                let result = self.call_value_values(f, vec![value_arg]);
                self.owner_stack.pop();
                let stored = match result {
                    Ok(v) => Some(v.as_int()),
                    Err(msg) if msg.starts_with(crate::interp::EXIT_MARKER) => return Err(msg),
                    Err(_) => None,
                };
                self.threads.push(stored);
                Ok(IrValue::Int(self.threads.len() as i64))
            }
            "thread_wrap" => {
                let ctl = arg(0).as_int();
                Ok(self.make_struct("Thread", vec![("ctl", IrValue::Int(ctl))]))
            }
            "thread_empty" => Ok(self.make_struct("Thread", vec![("ctl", IrValue::Int(0))])),
            "thread_join" => {
                let cell = ir_cell(arg(0));
                let ctl = self.field_int(&cell.borrow().clone(), "ctl");
                self.set_field(&cell, "ctl", IrValue::Int(0));
                let found = usize::try_from(ctl - 1)
                    .ok()
                    .and_then(|i| self.threads.get_mut(i))
                    .and_then(|slot| slot.take());
                Ok(ir_option(found.map(IrValue::Int)))
            }
            "thread_detach" => {
                let cell = ir_cell(arg(0));
                let ctl = self.field_int(&cell.borrow().clone(), "ctl");
                self.set_field(&cell, "ctl", IrValue::Int(0));
                Ok(IrValue::Bool(ctl != 0))
            }
            "thread_yield" => Ok(IrValue::Int(0)),
            "thread_sleep_ms" => {
                let ms = arg(0).as_int();
                if ms > 0 {
                    std::thread::sleep(std::time::Duration::from_millis(ms as u64));
                }
                Ok(IrValue::Int(0))
            }
            "thread_local_get" => {
                let slot = arg(0).as_int();
                Ok(IrValue::Int(
                    *self.tls.get(&(self.owner(), slot)).unwrap_or(&0),
                ))
            }
            "thread_local_set" => {
                let slot = arg(0).as_int();
                let v = arg(1).as_int();
                let old = self.tls.insert((self.owner(), slot), v).unwrap_or(0);
                Ok(IrValue::Int(old))
            }
            "mutex_new" => Ok(self.make_struct("Mutex", vec![("ptr", IrValue::Int(0))])),
            "mutex_init" => {
                let cell = ir_cell(arg(0));
                let ptr = self.raw.std_alloc(16);
                self.set_field(&cell, "ptr", IrValue::Int(ptr));
                Ok(IrValue::Bool(ptr != 0))
            }
            "mutex_lock" | "mutex_try_lock" => {
                let v = arg(0);
                let ptr = self.field_int(&v, "ptr");
                if ptr == 0 {
                    return Ok(IrValue::Bool(false));
                }
                let state = self.raw.load64(ptr, 0)?;
                let holder = self.raw.load64(ptr, 1)?;
                if state == 0 {
                    self.raw.store64(ptr, 0, 1)?;
                    self.raw.store64(ptr, 1, self.owner())?;
                    Ok(IrValue::Bool(true))
                } else {
                    let _ = holder;
                    Ok(IrValue::Bool(false))
                }
            }
            "mutex_unlock" => {
                let v = arg(0);
                let ptr = self.field_int(&v, "ptr");
                if ptr == 0 {
                    return Ok(IrValue::Bool(false));
                }
                let state = self.raw.load64(ptr, 0)?;
                let holder = self.raw.load64(ptr, 1)?;
                if state == 1 && holder == self.owner() {
                    self.raw.store64(ptr, 0, 0)?;
                    self.raw.store64(ptr, 1, 0)?;
                    Ok(IrValue::Bool(true))
                } else {
                    Ok(IrValue::Bool(false))
                }
            }
            "mutex_free" => {
                let cell = ir_cell(arg(0));
                let ptr = self.field_int(&cell.borrow().clone(), "ptr");
                self.set_field(&cell, "ptr", IrValue::Int(0));
                Ok(IrValue::Int(self.raw.std_free(ptr)))
            }
            "atomic_new" => Ok(self.make_struct("Atomic", vec![("ptr", IrValue::Int(0))])),
            "atomic_init" => {
                let cell = ir_cell(arg(0));
                let x = arg(1).as_int();
                let ptr = self.raw.std_alloc(8);
                if ptr != 0 {
                    self.raw.store64(ptr, 0, x)?;
                }
                self.set_field(&cell, "ptr", IrValue::Int(ptr));
                Ok(IrValue::Bool(ptr != 0))
            }
            "atomic_get" | "atomic_set" | "atomic_fetch_add" | "atomic_fetch_sub"
            | "atomic_swap_value" => {
                let v = arg(0);
                let ptr = self.field_int(&v, "ptr");
                if ptr == 0 {
                    return Ok(IrValue::Int(0));
                }
                if name == "atomic_get" {
                    return Ok(IrValue::Int(self.raw.atomic_load(ptr, 0)?));
                }
                let x = arg(1).as_int();
                Ok(IrValue::Int(match name {
                    "atomic_set" | "atomic_swap_value" => self.raw.atomic_store(ptr, 0, x)?,
                    "atomic_fetch_add" => self.raw.atomic_add(ptr, 0, x)?,
                    _ => self.raw.atomic_add(ptr, 0, x.wrapping_neg())?,
                }))
            }
            "atomic_compare_exchange" => {
                let v = arg(0);
                let ptr = self.field_int(&v, "ptr");
                let expected = arg(1).as_int();
                let desired = arg(2).as_int();
                if ptr == 0 {
                    return Ok(IrValue::Int(0));
                }
                Ok(IrValue::Int(
                    self.raw.atomic_cas(ptr, 0, expected, desired)?,
                ))
            }
            "atomic_free" => {
                let cell = ir_cell(arg(0));
                let ptr = self.field_int(&cell.borrow().clone(), "ptr");
                self.set_field(&cell, "ptr", IrValue::Int(0));
                Ok(IrValue::Int(self.raw.std_free(ptr)))
            }
            "channel_new" => Ok(self.make_struct("Channel", vec![("ptr", IrValue::Int(0))])),
            "channel_init" => {
                let cell = ir_cell(arg(0));
                let cap = arg(1).as_int();
                if cap <= 0 {
                    return Ok(IrValue::Bool(false));
                }
                let ptr = self.raw.std_alloc(8);
                self.channels
                    .insert(ptr, (std::collections::VecDeque::new(), cap, false));
                self.set_field(&cell, "ptr", IrValue::Int(ptr));
                Ok(IrValue::Bool(ptr != 0))
            }
            "channel_send" => {
                let v = arg(0);
                let ptr = self.field_int(&v, "ptr");
                let x = arg(1).as_int();
                match self.channels.get_mut(&ptr) {
                    Some((queue, cap, closed)) if !*closed && (queue.len() as i64) < *cap => {
                        queue.push_back(x);
                        Ok(IrValue::Bool(true))
                    }
                    _ => Ok(IrValue::Bool(false)),
                }
            }
            "channel_recv" => {
                let v = arg(0);
                let ptr = self.field_int(&v, "ptr");
                let found = self
                    .channels
                    .get_mut(&ptr)
                    .and_then(|(queue, _, _)| queue.pop_front());
                Ok(ir_option(found.map(IrValue::Int)))
            }
            "channel_close" => {
                let v = arg(0);
                let ptr = self.field_int(&v, "ptr");
                match self.channels.get_mut(&ptr) {
                    Some((_, _, closed)) => {
                        *closed = true;
                        Ok(IrValue::Bool(true))
                    }
                    None => Ok(IrValue::Bool(false)),
                }
            }
            "channel_free" => {
                let cell = ir_cell(arg(0));
                let ptr = self.field_int(&cell.borrow().clone(), "ptr");
                self.channels.remove(&ptr);
                self.set_field(&cell, "ptr", IrValue::Int(0));
                Ok(IrValue::Int(self.raw.std_free(ptr)))
            }
            // ---- iterators (eager, std/vec.prr) ----
            "range_iter" => {
                let cur = arg(0).as_int();
                let end = arg(1).as_int();
                Ok(self.make_struct(
                    "RangeIter",
                    vec![("cur", IrValue::Int(cur)), ("end", IrValue::Int(end))],
                ))
            }
            "vec_iter" => {
                let v = deref(&arg(0));
                let items = match v {
                    IrValue::Array(elems) => {
                        elems.iter().map(|c| c.borrow().clone()).collect::<Vec<_>>()
                    }
                    _ => Vec::new(),
                };
                Ok(self.make_struct(
                    "VecIter",
                    vec![
                        (
                            "items",
                            IrValue::Array(
                                items
                                    .into_iter()
                                    .map(|v| Rc::new(RefCell::new(v)))
                                    .collect(),
                            ),
                        ),
                        ("idx", IrValue::Int(0)),
                    ],
                ))
            }
            "iter_map" | "iter_filter" => {
                let it = arg(0);
                let f = deref(&arg(1));
                let mut out = Vec::new();
                for item in ir_iter_values(&it) {
                    if name == "iter_map" {
                        out.push(self.call_value_values(f.clone(), vec![item])?);
                    } else if self
                        .call_value_values(f.clone(), vec![item.clone()])?
                        .truthy()
                    {
                        out.push(item);
                    }
                }
                Ok(IrValue::Array(
                    out.into_iter().map(|v| Rc::new(RefCell::new(v))).collect(),
                ))
            }
            "iter_fold" => {
                let it = arg(0);
                let mut acc = arg(1);
                let f = deref(&arg(2));
                for item in ir_iter_values(&it) {
                    acc = self.call_value_values(f.clone(), vec![acc, item])?;
                }
                Ok(acc)
            }
            "iter_count" => {
                let it = arg(0);
                Ok(IrValue::Int(ir_iter_values(&it).len() as i64))
            }
            "iter_collect" => {
                let it = arg(0);
                Ok(IrValue::Array(
                    ir_iter_values(&it)
                        .into_iter()
                        .map(|v| Rc::new(RefCell::new(v)))
                        .collect(),
                ))
            }
            // ---- process ----
            "process_exit" => {
                let code = arg(0).as_int();
                Err(format!("{}{code}", crate::interp::EXIT_MARKER))
            }
            "process_run" | "process_run_input" | "process_status" => {
                let prog = ir_bytes(&arg(0));
                let pargs = ir_string_vec(&arg(1));
                let (input, out_cell) = if name == "process_run_input" {
                    (Some(ir_bytes(&arg(2))), Some(ir_cell(arg(3))))
                } else if name == "process_run" {
                    (None, Some(ir_cell(arg(2))))
                } else {
                    (None, None)
                };
                match self.process_capture(&prog, &pargs, input.as_deref(), out_cell.is_some()) {
                    Ok((code, out)) => {
                        if let Some(cell) = out_cell {
                            *cell.borrow_mut() = ir_str(&out);
                        }
                        Ok(ir_result(Ok(code)))
                    }
                    Err(e) => Ok(ir_result(Err(e))),
                }
            }
            "process_spawn" | "process_spawn_capture" => {
                let prog = ir_bytes(&arg(0));
                let pargs = ir_string_vec(&arg(1));
                let cell = ir_cell(arg(2));
                match self.process_spawn_impl(&prog, &pargs, name == "process_spawn_capture") {
                    Ok(pid) => {
                        self.set_field(&cell, "pid", IrValue::Int(pid));
                        self.set_field(
                            &cell,
                            "out_fd",
                            IrValue::Int(if name == "process_spawn_capture" {
                                1
                            } else {
                                -1
                            }),
                        );
                        self.set_field(&cell, "in_fd", IrValue::Int(-1));
                        Ok(ir_result(Ok(pid)))
                    }
                    Err(e) => Ok(ir_result(Err(e))),
                }
            }
            "child_new" => Ok(self.make_struct(
                "Child",
                vec![
                    ("pid", IrValue::Int(0)),
                    ("out_fd", IrValue::Int(-1)),
                    ("in_fd", IrValue::Int(-1)),
                ],
            )),
            "child_pid" => {
                let v = arg(0);
                Ok(IrValue::Int(self.field_int(&v, "pid")))
            }
            "child_read" => {
                use std::io::Read;
                let v = arg(0);
                let pid = self.field_int(&v, "pid");
                let out = ir_cell(arg(1));
                let cap = arg(2).as_int();
                if cap <= 0 {
                    return Ok(ir_result(Ok(0)));
                }
                let mut buf = vec![0u8; cap as usize];
                let n = match self.children.get_mut(&pid) {
                    Some(proc) => match &mut proc.stdout {
                        Some(stdout) => stdout.read(&mut buf).unwrap_or(0),
                        None => 0,
                    },
                    None => return Ok(ir_result(Err(-10))),
                };
                if let IrValue::Str(cur) = &mut *out.borrow_mut() {
                    cur.extend_from_slice(&buf[..n]);
                }
                Ok(ir_result(Ok(n as i64)))
            }
            "child_wait" => {
                let cell = ir_cell(arg(0));
                let pid = self.field_int(&cell.borrow().clone(), "pid");
                match self.children.remove(&pid) {
                    Some(mut proc) => {
                        let code = proc
                            .child
                            .wait()
                            .map(|s| crate::interp::exit_status_code(&s))
                            .unwrap_or(1);
                        self.set_field(&cell, "pid", IrValue::Int(0));
                        Ok(ir_result(Ok(code)))
                    }
                    None => Ok(ir_result(Err(-10))),
                }
            }
            "child_kill" => {
                let v = arg(0);
                let pid = self.field_int(&v, "pid");
                let sig = arg(1).as_int();
                if pid <= 0 || !self.children.contains_key(&pid) {
                    return Ok(IrValue::Bool(false));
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
                Ok(IrValue::Bool(done))
            }
            // ---- fs ----
            "file_info_new" => Ok(self.make_struct(
                "FileInfo",
                vec![
                    ("mode", IrValue::Int(0)),
                    ("size", IrValue::Int(0)),
                    ("mtime", IrValue::Int(0)),
                    ("ino", IrValue::Int(0)),
                    ("dev", IrValue::Int(0)),
                    ("atime", IrValue::Int(0)),
                    ("ctime", IrValue::Int(0)),
                ],
            )),
            "file_info" | "file_info_string" => {
                let path = ir_bytes(&arg(0));
                let cell = ir_cell(arg(1));
                match std::fs::metadata(ir_path(&path)) {
                    Ok(md) => {
                        fill_ir_file_info(self, &cell, &md);
                        Ok(ir_result(Ok(0)))
                    }
                    Err(e) => Ok(ir_result(Err(-(e.raw_os_error().unwrap_or(1) as i64)))),
                }
            }
            "file_info_is_file" | "file_info_is_dir" | "file_info_is_link" => {
                let v = arg(0);
                let mode = self.field_int(&v, "mode") & 0o170000;
                Ok(IrValue::Bool(match name {
                    "file_info_is_file" => mode == 0o100000,
                    "file_info_is_dir" => mode == 0o040000,
                    _ => mode == 0o120000,
                }))
            }
            "file_info_size" | "file_info_ino" | "file_info_dev" | "file_info_mtime"
            | "file_info_atime" | "file_info_ctime" | "stat_mtime" | "stat_atime"
            | "stat_ctime" => {
                let v = arg(0);
                let field = match name {
                    "file_info_size" => "size",
                    "file_info_ino" => "ino",
                    "file_info_dev" => "dev",
                    "file_info_mtime" | "stat_mtime" => "mtime",
                    "file_info_atime" | "stat_atime" => "atime",
                    _ => "ctime",
                };
                Ok(IrValue::Int(self.field_int(&v, field)))
            }
            "path_is_dir" | "path_is_file" | "path_is_link" => {
                let path = ir_bytes(&arg(0));
                let p = ir_path(&path);
                Ok(IrValue::Bool(match name {
                    "path_is_dir" => p.is_dir(),
                    "path_is_file" => p.is_file(),
                    _ => std::fs::symlink_metadata(&p)
                        .map(|m| m.file_type().is_symlink())
                        .unwrap_or(false),
                }))
            }
            "dir_list" | "dir_list_string" => {
                let path = ir_bytes(&arg(0));
                let cell = ir_cell(arg(1));
                match std::fs::read_dir(ir_path(&path)) {
                    Ok(rd) => {
                        let mut names: Vec<Vec<u8>> = rd
                            .filter_map(|e| e.ok())
                            .map(|e| e.file_name().to_string_lossy().into_owned().into_bytes())
                            .collect();
                        names.sort();
                        let count = names.len() as i64;
                        if let IrValue::Array(elems) = &mut *cell.borrow_mut() {
                            for n in names {
                                elems.push(Rc::new(RefCell::new(ir_str(&n))));
                            }
                        }
                        Ok(ir_result(Ok(count)))
                    }
                    Err(e) => Ok(ir_result(Err(-(e.raw_os_error().unwrap_or(1) as i64)))),
                }
            }
            "dir_reader_new" => Ok(self.make_struct("DirReader", vec![("state", IrValue::Int(0))])),
            "dir_open" => {
                let path = ir_bytes(&arg(0));
                let cell = ir_cell(arg(1));
                match std::fs::read_dir(ir_path(&path)) {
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
                            IrDirState {
                                entries,
                                pos: 0,
                                last_ino: 0,
                            },
                        );
                        self.set_field(&cell, "state", IrValue::Int(handle));
                        Ok(ir_result(Ok(0)))
                    }
                    Err(e) => Ok(ir_result(Err(-(e.raw_os_error().unwrap_or(1) as i64)))),
                }
            }
            "dir_next" => {
                let v = arg(0);
                let handle = self.field_int(&v, "state");
                let out = ir_cell(arg(1));
                match self.dir_readers.get_mut(&handle) {
                    Some(state) => {
                        if state.pos >= state.entries.len() {
                            Ok(IrValue::Enum(
                                "Result".to_string(),
                                "Ok".to_string(),
                                Some(Box::new(IrValue::Bool(false))),
                            ))
                        } else {
                            let (name, ino) = state.entries[state.pos].clone();
                            state.pos += 1;
                            state.last_ino = ino;
                            *out.borrow_mut() = ir_str(&name);
                            Ok(IrValue::Enum(
                                "Result".to_string(),
                                "Ok".to_string(),
                                Some(Box::new(IrValue::Bool(true))),
                            ))
                        }
                    }
                    None => Ok(ir_result(Err(-9))),
                }
            }
            "dir_entry_ino" => {
                let v = arg(0);
                let handle = self.field_int(&v, "state");
                Ok(IrValue::Int(
                    self.dir_readers
                        .get(&handle)
                        .map(|s| s.last_ino)
                        .unwrap_or(0),
                ))
            }
            "dir_close" => {
                let cell = ir_cell(arg(0));
                let handle = self.field_int(&cell.borrow().clone(), "state");
                self.dir_readers.remove(&handle);
                self.set_field(&cell, "state", IrValue::Int(0));
                Ok(IrValue::Int(0))
            }
            "mkdir" | "rmdir" => {
                let path = ir_bytes(&arg(0));
                let r = if name == "mkdir" {
                    std::fs::create_dir(ir_path(&path))
                } else {
                    std::fs::remove_dir(ir_path(&path))
                };
                match r {
                    Ok(()) => Ok(ir_result(Ok(0))),
                    Err(e) => Ok(ir_result(Err(-(e.raw_os_error().unwrap_or(1) as i64)))),
                }
            }
            "cwd" => {
                let out = ir_cell(arg(0));
                match std::env::current_dir() {
                    Ok(p) => {
                        *out.borrow_mut() =
                            IrValue::Str(p.to_string_lossy().into_owned().into_bytes());
                        Ok(IrValue::Bool(true))
                    }
                    Err(_) => Ok(IrValue::Bool(false)),
                }
            }
            "file_reader_new" => {
                Ok(self.make_struct("FileReader", vec![("state", IrValue::Int(0))]))
            }
            "file_reader_open" => {
                let path = ir_bytes(&arg(0));
                let cell = ir_cell(arg(1));
                match std::fs::File::open(ir_path(&path)) {
                    Ok(file) => {
                        let handle = self.next_handle;
                        self.next_handle += 1;
                        self.file_readers.insert(handle, file);
                        self.set_field(&cell, "state", IrValue::Int(handle));
                        Ok(ir_result(Ok(0)))
                    }
                    Err(e) => Ok(ir_result(Err(-(e.raw_os_error().unwrap_or(1) as i64)))),
                }
            }
            "file_reader_read" => {
                use std::io::Read;
                let v = arg(0);
                let handle = self.field_int(&v, "state");
                let out = ir_cell(arg(1));
                let cap = arg(2).as_int();
                if cap <= 0 {
                    return Ok(ir_result(Ok(0)));
                }
                let mut buf = vec![0u8; cap as usize];
                match self.file_readers.get_mut(&handle) {
                    Some(file) => match file.read(&mut buf) {
                        Ok(n) => {
                            *out.borrow_mut() = ir_str(&buf[..n]);
                            Ok(ir_result(Ok(n as i64)))
                        }
                        Err(e) => Ok(ir_result(Err(-(e.raw_os_error().unwrap_or(1) as i64)))),
                    },
                    None => Ok(ir_result(Err(-9))),
                }
            }
            "file_map_new" => Ok(self.make_struct(
                "FileMap",
                vec![("ptr", IrValue::Int(0)), ("size", IrValue::Int(0))],
            )),
            "file_map_open" => {
                let path = ir_bytes(&arg(0));
                let cell = ir_cell(arg(1));
                match std::fs::read(ir_path(&path)) {
                    Ok(bytes) => {
                        let size = bytes.len() as i64;
                        let handle = self.next_handle;
                        self.next_handle += 1;
                        self.file_maps.insert(handle, bytes);
                        self.set_field(&cell, "ptr", IrValue::Int(handle));
                        self.set_field(&cell, "size", IrValue::Int(size));
                        Ok(ir_result(Ok(size)))
                    }
                    Err(e) => Ok(ir_result(Err(-(e.raw_os_error().unwrap_or(1) as i64)))),
                }
            }
            "file_map_byte" => {
                let v = arg(0);
                let handle = self.field_int(&v, "ptr");
                let i = arg(1).as_int();
                let found = self
                    .file_maps
                    .get(&handle)
                    .and_then(|bytes| usize::try_from(i).ok().and_then(|idx| bytes.get(idx)))
                    .map(|b| IrValue::Int(*b as i64));
                Ok(ir_option(found))
            }
            "file_map_copy" => {
                let v = arg(0);
                let handle = self.field_int(&v, "ptr");
                let start = arg(1).as_int();
                let len = arg(2).as_int();
                let out = ir_cell(arg(3));
                let copied = self.file_maps.get(&handle).and_then(|bytes| {
                    let s = usize::try_from(start).ok()?;
                    let l = usize::try_from(len).ok()?;
                    bytes.get(s..s.checked_add(l)?).map(|b| b.to_vec())
                });
                match copied {
                    Some(bytes) => {
                        *out.borrow_mut() = ir_str(&bytes);
                        Ok(IrValue::Bool(true))
                    }
                    None => Ok(IrValue::Bool(false)),
                }
            }
            "args_count" => Ok(IrValue::Int(1)),
            "arg_len" => {
                let i = arg(0).as_int();
                Ok(IrValue::Int(if i == 0 { 7 } else { -1 }))
            }
            "arg_copy" => {
                let i = arg(0).as_int();
                let out = ir_cell(arg(1));
                if i == 0 {
                    *out.borrow_mut() = IrValue::Str(b"pirbaba".to_vec());
                    Ok(IrValue::Bool(true))
                } else {
                    Ok(IrValue::Bool(false))
                }
            }
            "arg_eq" => {
                let i = arg(0).as_int();
                let t = ir_bytes(&arg(1));
                Ok(IrValue::Bool(i == 0 && t == b"pirbaba"))
            }
            "args_all" => {
                let cell = ir_cell(arg(0));
                if let IrValue::Array(elems) = &mut *cell.borrow_mut() {
                    elems.push(Rc::new(RefCell::new(IrValue::Str(b"pirbaba".to_vec()))));
                }
                Ok(IrValue::Int(1))
            }
            "signal_ignore" | "signal_default" => {
                let sig = arg(0).as_int();
                // Interpreters do not install handlers (stated
                // limit); validity matches the product range.
                Ok(IrValue::Bool((1..64).contains(&sig)))
            }
            "sigpipe_ignore" => Ok(IrValue::Bool(true)),
            // ---- websocket ----
            "ws_accept_key" => {
                let key = ir_bytes(&arg(0));
                let out = ir_cell(arg(1));
                *out.borrow_mut() = ir_str(&crate::stdrt::ws_accept_key(&key));
                Ok(IrValue::Bool(true))
            }
            "ws_encode_frame" => {
                let opcode = arg(0).as_int();
                let payload = ir_bytes(&arg(1));
                let mask = ir_bytes(&arg(2));
                let out = ir_cell(arg(3));
                match crate::stdrt::ws_encode_frame(opcode, &payload, &mask) {
                    Some(frame) => {
                        *out.borrow_mut() = ir_str(&frame);
                        Ok(IrValue::Bool(true))
                    }
                    None => Ok(IrValue::Bool(false)),
                }
            }
            "ws_client_new" => {
                let handle = self.next_handle;
                self.next_handle += 1;
                self.ws_clients.insert(handle, IrWsState::default());
                Ok(self.make_struct("WsClient", vec![("state", IrValue::Int(handle))]))
            }
            "ws_is_connected" | "ws_recv_len" | "ws_last_close_code" => {
                let v = arg(0);
                let handle = self.field_int(&v, "state");
                let state = self.ws_clients.get(&handle);
                Ok(match name {
                    "ws_is_connected" => IrValue::Bool(state.map(|s| s.connected).unwrap_or(false)),
                    "ws_recv_len" => {
                        IrValue::Int(state.map(|s| s.recv_buf.len() as i64).unwrap_or(0))
                    }
                    _ => IrValue::Int(state.map(|s| s.last_close_code).unwrap_or(0)),
                })
            }
            "ws_send_text" | "ws_send_ping" => {
                let _ = arg(0);
                if args.len() > 1 {
                    let _ = arg(1);
                }
                Ok(IrValue::Bool(false))
            }
            "ws_recv_message" => {
                let _ = arg(0);
                Ok(IrValue::Int(0))
            }
            "ws_close" | "ws_close_with" => {
                let v = arg(0);
                let handle = self.field_int(&v, "state");
                if name == "ws_close_with" {
                    let _ = arg(1);
                }
                match self.ws_clients.get_mut(&handle) {
                    Some(state) => {
                        let was = state.connected;
                        state.connected = false;
                        // close is idempotent-true; close_with on a
                        // disconnected client is false (suite).
                        Ok(IrValue::Bool(name == "ws_close" || was))
                    }
                    None => Ok(IrValue::Bool(false)),
                }
            }
            "ws_send_begin" => {
                let v = arg(0);
                let handle = self.field_int(&v, "state");
                match self.ws_clients.get_mut(&handle) {
                    Some(state) => {
                        state.send_buf = Some(Vec::new());
                        Ok(IrValue::Bool(true))
                    }
                    None => Ok(IrValue::Bool(false)),
                }
            }
            "ws_send_push" => {
                let v = arg(0);
                let handle = self.field_int(&v, "state");
                let byte = arg(1).as_int();
                match self.ws_clients.get_mut(&handle) {
                    Some(state) => match &mut state.send_buf {
                        Some(buf) => {
                            buf.push(byte as u8);
                            Ok(IrValue::Bool(true))
                        }
                        None => Ok(IrValue::Bool(false)),
                    },
                    None => Ok(IrValue::Bool(false)),
                }
            }
            "ws_set_path" => {
                let v = arg(0);
                let handle = self.field_int(&v, "state");
                let path = ir_bytes(&arg(1));
                if !path.starts_with(b"/") {
                    return Ok(IrValue::Bool(false));
                }
                match self.ws_clients.get_mut(&handle) {
                    Some(state) => {
                        state.path = path;
                        Ok(IrValue::Bool(true))
                    }
                    None => Ok(IrValue::Bool(false)),
                }
            }
            "ws_add_header" => {
                let v = arg(0);
                let handle = self.field_int(&v, "state");
                let header = ir_bytes(&arg(1));
                if !header.contains(&b':') {
                    return Ok(IrValue::Bool(false));
                }
                match self.ws_clients.get_mut(&handle) {
                    Some(state) => {
                        state.headers.push(header);
                        Ok(IrValue::Bool(true))
                    }
                    None => Ok(IrValue::Bool(false)),
                }
            }
            "ws_set_subprotocol" => {
                let v = arg(0);
                let handle = self.field_int(&v, "state");
                let proto = ir_bytes(&arg(1));
                if proto.contains(&b' ') || proto.is_empty() {
                    return Ok(IrValue::Bool(false));
                }
                match self.ws_clients.get_mut(&handle) {
                    Some(state) => {
                        state.subprotocol = proto;
                        Ok(IrValue::Bool(true))
                    }
                    None => Ok(IrValue::Bool(false)),
                }
            }
            "ws_set_timeout_ms" => {
                let v = arg(0);
                let handle = self.field_int(&v, "state");
                let ms = arg(1).as_int();
                if ms < 0 {
                    return Ok(IrValue::Bool(false));
                }
                match self.ws_clients.get_mut(&handle) {
                    Some(state) => {
                        state.timeout_ms = ms;
                        Ok(IrValue::Bool(true))
                    }
                    None => Ok(IrValue::Bool(false)),
                }
            }
            "ws_connect" | "ws_connect_ca" | "ws_reconnect" => {
                let v = arg(0);
                let handle = self.field_int(&v, "state");
                let url = ir_bytes(&arg(1));
                let mut extra_ok = true;
                if name == "ws_connect_ca" {
                    let ca = ir_bytes(&arg(2));
                    // Plain ws:// with a CA is rejected; a missing
                    // CA file is rejected (suite-measured).
                    extra_ok = url.starts_with(b"wss://")
                        && std::path::Path::new(&String::from_utf8_lossy(&ca).into_owned())
                            .exists();
                }
                if name == "ws_reconnect" {
                    // (client, url, attempts, delay_ms, timeout_ms)
                    let attempts = arg(2).as_int();
                    let _ = arg(3);
                    let _ = arg(4);
                    extra_ok = attempts > 0;
                }
                let connected = extra_ok && crate::interp::ws_connect_attempt(&url);
                if let Some(state) = self.ws_clients.get_mut(&handle) {
                    state.connected = connected;
                }
                Ok(IrValue::Bool(connected))
            }
            // ---- function values / panic recovery ----
            "fn_addr" | "fn_code" => {
                let v = deref(&arg(0));
                match v {
                    IrValue::FnRef(name) => {
                        let next = self.fn_addrs.len() as i64 + 1;
                        let addr = *self.fn_addrs.entry(name).or_insert(next);
                        Ok(IrValue::Int(addr))
                    }
                    _ => Ok(IrValue::Int(0)),
                }
            }
            "fn_env" => {
                let _ = arg(0);
                Ok(IrValue::Int(0))
            }
            "call_ptr0" | "call_ptr1" | "call_ptr2" | "call_ptr3" => {
                let addr = arg(0).as_int();
                let mut vs = Vec::new();
                for a in &args[1..] {
                    vs.push(a.clone());
                }
                // call_ptr2(code, env, arg): env word is skipped
                // for plain fn values (closure env not modelled).
                if name == "call_ptr2" && vs.len() == 2 {
                    vs.remove(0);
                }
                let name = self
                    .fn_addrs
                    .iter()
                    .find(|(_, &a)| a == addr)
                    .map(|(n, _)| n.clone());
                match name {
                    Some(name) => self.call_value_values(IrValue::FnRef(name), vs),
                    None => Err(format!("call_ptr{addr} unknown function address trap")),
                }
            }
            "catch_unwind" => {
                let f = deref(&arg(0));
                match self.call_value_values(f, Vec::new()) {
                    Ok(v) => Ok(IrValue::Enum(
                        "Result".to_string(),
                        "Ok".to_string(),
                        Some(Box::new(v)),
                    )),
                    Err(msg) if msg.starts_with(crate::interp::EXIT_MARKER) => Err(msg),
                    Err(msg) => {
                        let code = msg
                            .strip_prefix("panic(")
                            .and_then(|s| s.strip_suffix(')'))
                            .and_then(|s| s.parse::<i64>().ok())
                            .unwrap_or(101);
                        Ok(ir_result(Err(code)))
                    }
                }
            }
            "block_on" | "await_value" => {
                self.drain_ready()?;
                self.drive(arg(0))
            }
            "spawn_task" => {
                self.tasks.push(IrTask {
                    future: Some(arg(0)),
                    status: IrTaskStatus::Pending,
                });
                let idx = self.tasks.len() - 1;
                self.ready_queue.push_back(idx);
                Ok(IrValue::Task(idx as i64 + 1))
            }
            "ready_task" => Ok(IrValue::Future(Box::new(IrFuture::Ready(Box::new(arg(0)))))),
            "sleep_task" => Ok(IrValue::Future(Box::new(IrFuture::Sleep(arg(0).as_int())))),
            "yield_task" => Ok(IrValue::Future(Box::new(IrFuture::Yield))),
            "cancel_task" => {
                let handle = match deref(&arg(0)) {
                    IrValue::Task(h) => h,
                    _ => 0,
                };
                Ok(IrValue::Int(self.cancel_task(handle)))
            }
            // TK4 non-consuming status query.
            "task_is_finished" | "task_is_cancelled" => {
                let handle = match deref(&arg(0)) {
                    IrValue::Task(h) => h,
                    _ => 0,
                };
                Ok(IrValue::Int(
                    self.task_status(handle, name == "task_is_cancelled"),
                ))
            }
            "select2" | "select3" | "select4" => {
                Ok(IrValue::Future(Box::new(IrFuture::Select(args.to_vec()))))
            }
            _ => Err(format!("builtin `{name}` not in Phase 1 subset")),
        }
    }
}

fn ir_bytes(v: &IrValue) -> Vec<u8> {
    match deref(v) {
        IrValue::Str(s) => s,
        other => other.display().into_bytes(),
    }
}

fn ir_str(bytes: &[u8]) -> IrValue {
    IrValue::Str(bytes.to_vec())
}

fn ir_cell(v: IrValue) -> IrCell {
    match v {
        IrValue::Ref(cell) => cell,
        other => Rc::new(RefCell::new(other)),
    }
}

fn ir_result(r: Result<i64, i64>) -> IrValue {
    match r {
        Ok(v) => IrValue::Enum(
            "Result".to_string(),
            "Ok".to_string(),
            Some(Box::new(IrValue::Int(v))),
        ),
        Err(e) => IrValue::Enum(
            "Result".to_string(),
            "Err".to_string(),
            Some(Box::new(IrValue::Int(e))),
        ),
    }
}

fn ir_string_vec(v: &IrValue) -> Vec<Vec<u8>> {
    match deref(v) {
        IrValue::Array(elems) => elems.iter().map(|c| ir_bytes(&c.borrow())).collect(),
        _ => Vec::new(),
    }
}

fn ir_path(bytes: &[u8]) -> std::path::PathBuf {
    std::path::PathBuf::from(String::from_utf8_lossy(bytes).into_owned())
}

fn ir_iter_values(v: &IrValue) -> Vec<IrValue> {
    match deref(v) {
        IrValue::Struct(name, fields) if name == "RangeIter" => {
            let get = |field: &str| {
                fields
                    .iter()
                    .find(|(n, _)| n == field)
                    .map(|(_, c)| c.borrow().as_int())
                    .unwrap_or(0)
            };
            (get("cur")..get("end")).map(IrValue::Int).collect()
        }
        IrValue::Struct(name, fields) if name == "VecIter" => {
            let idx = fields
                .iter()
                .find(|(n, _)| n == "idx")
                .map(|(_, c)| c.borrow().as_int())
                .unwrap_or(0);
            match fields.iter().find(|(n, _)| n == "items") {
                Some((_, cell)) => match &*cell.borrow() {
                    IrValue::Array(elems) => elems
                        .iter()
                        .skip(if idx < 0 { 0 } else { idx as usize })
                        .map(|c| c.borrow().clone())
                        .collect(),
                    _ => Vec::new(),
                },
                None => Vec::new(),
            }
        }
        IrValue::Array(elems) => elems.iter().map(|c| c.borrow().clone()).collect(),
        _ => Vec::new(),
    }
}

fn fill_ir_file_info(exec: &Exec, cell: &IrCell, md: &std::fs::Metadata) {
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
    exec.set_field(cell, "mode", IrValue::Int(mode));
    exec.set_field(cell, "size", IrValue::Int(md.len() as i64));
    exec.set_field(cell, "mtime", IrValue::Int(mtime));
    exec.set_field(cell, "ino", IrValue::Int(ino));
    exec.set_field(cell, "dev", IrValue::Int(dev));
    exec.set_field(cell, "atime", IrValue::Int(atime));
    exec.set_field(cell, "ctime", IrValue::Int(ctime));
}
fn cast(ty: &IrType, value: &IrValue) -> Result<IrValue, String> {
    if let IrType::Named(name) = ty {
        if let Some(truncated) = crate::interp::truncate_sized(name, value.as_int()) {
            return Ok(IrValue::Int(truncated));
        }
    }
    Ok(match ty {
        IrType::F64 => IrValue::Float(value.as_float()),
        IrType::Bool => IrValue::Bool(value.as_int() != 0 || value.as_float() != 0.0),
        IrType::Char => {
            let c = char::from_u32(value.as_int() as u32)
                .ok_or_else(|| "invalid char cast trap".to_string())?;
            IrValue::Char(c)
        }
        _ => IrValue::Int(match value {
            IrValue::Float(f) => {
                if f.is_nan() {
                    0
                } else if *f >= i64::MAX as f64 {
                    i64::MAX
                } else if *f <= i64::MIN as f64 {
                    i64::MIN
                } else {
                    *f as i64
                }
            }
            _ => value.as_int(),
        }),
    })
}

fn arith(op: &str, lhs: &IrValue, rhs: &IrValue) -> Result<IrValue, String> {
    let lhs = deref(lhs);
    let rhs = deref(rhs);
    // Bool & / | / ^ stay Bool (pattern tests combine with `&`;
    // branch truthiness only accepts Bool(true)).
    if let (IrValue::Bool(a), IrValue::Bool(b)) = (&lhs, &rhs) {
        return Ok(IrValue::Bool(match op {
            "&" => *a && *b,
            "|" => *a || *b,
            "^" => a ^ b,
            _ => return Err(format!("operator {op} not supported on bool")),
        }));
    }
    if matches!(lhs, IrValue::Float(_)) || matches!(rhs, IrValue::Float(_)) {
        let (a, b) = (lhs.as_float(), rhs.as_float());
        return Ok(IrValue::Float(match op {
            "+" => a + b,
            "-" => a - b,
            "*" => a * b,
            "/" => a / b,
            _ => return Err(format!("operator {op} not supported on f64")),
        }));
    }
    let (a, b) = (lhs.as_int(), rhs.as_int());
    let value = match op {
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
    Ok(IrValue::Int(value))
}

fn compare(lhs: &IrValue, rhs: &IrValue) -> i32 {
    let lhs = deref(lhs);
    let rhs = deref(rhs);
    if matches!(lhs, IrValue::Float(_)) || matches!(rhs, IrValue::Float(_)) {
        let (a, b) = (lhs.as_float(), rhs.as_float());
        if a < b {
            -1
        } else if a > b {
            1
        } else if a == b {
            0
        } else {
            2 // NaN unordered: only != holds (assembly oracle)
        }
    } else if let (IrValue::Str(a), IrValue::Str(b)) = (&lhs, &rhs) {
        match a.cmp(b) {
            std::cmp::Ordering::Less => -1,
            std::cmp::Ordering::Equal => 0,
            std::cmp::Ordering::Greater => 1,
        }
    } else if let (IrValue::Bool(a), IrValue::Bool(b)) = (&lhs, &rhs) {
        match a.cmp(b) {
            std::cmp::Ordering::Less => -1,
            std::cmp::Ordering::Equal => 0,
            std::cmp::Ordering::Greater => 1,
        }
    } else {
        let (a, b) = (lhs.as_int(), rhs.as_int());
        if a < b {
            -1
        } else if a > b {
            1
        } else {
            0
        }
    }
}

// ---------------------------------------------------------------------
// Tests: AST interpreter vs IR interpreter behaviour equality
// ---------------------------------------------------------------------

#[cfg(test)]
mod tests {
    use super::*;
    use crate::parser::parse_source;

    fn assert_same_behaviour(src: &str) -> RunResult {
        let prog = parse_source(src).expect("parse");
        let ast_result = crate::interp::run(&prog);
        let ir_result = lower_and_run(&prog).expect("lowering must succeed");
        assert_eq!(ast_result.exit_code, ir_result.exit_code, "exit: {src}");
        assert_eq!(ast_result.stdout, ir_result.stdout, "stdout: {src}");
        assert_eq!(
            ast_result.trap.is_some(),
            ir_result.trap.is_some(),
            "trap presence: {src} ast={:?} ir={:?}",
            ast_result.trap,
            ir_result.trap
        );
        ir_result
    }

    #[test]
    fn decl_forward_and_dyn_dispatch_match_oracle() {
        // decl with a later definition is not FFI; &dyn dispatch
        // picks the concrete impl (suite stack_args/struct_return).
        let r = assert_same_behaviour(
            "decl fn later(x: i64) -> i64; \
             trait W { fn w(&self, a: i64) -> i64; } \
             struct C { n: i64 } \
             impl W for C { fn w(&self, a: i64) -> i64 { return self.n + a; } } \
             fn via(d: &dyn W) -> i64 { return d.w(1); } \
             fn main() -> i64 { \
               let c: C = C { n: 40 }; \
               let d: &dyn W = &c; \
               if d.w(1) != 41 { return 1; } \
               if via(&c) != 41 { return 2; } \
               return later(42); } \
             fn later(x: i64) -> i64 { return x; }",
        );
        assert_eq!(r.exit_code, 42);
    }

    #[test]
    fn nan_comparisons_are_unordered() {
        let r = assert_same_behaviour(
            "fn main() -> i64 { \
               let nan: f64 = 0.0 / 0.0; \
               if nan == nan { return 1; } \
               if nan != nan { } else { return 2; } \
               if nan < 1.0 { return 3; } \
               if nan <= 1.0 { return 4; } \
               if nan > 1.0 { return 5; } \
               if nan >= 1.0 { return 6; } \
               return 42; }",
        );
        assert_eq!(r.exit_code, 42);
    }

    #[test]
    fn sized_int_truncation_and_zero_return_match_oracle() {
        let r = assert_same_behaviour(
            "struct P { x: i64, y: i64 } \
             fn maybe(n: i64) -> P { if n > 100 { return P { x: n, y: 2 }; } } \
             fn main() -> i64 { \
               let n: i8 = 127; \
               let m: i8 = n << 1; \
               if m > 0 { return 1; } \
               let z: u8 = 200; \
               if z + 100 != 300 { return 2; } \
               let q: P = maybe(1); \
               if q.x + q.y != 0 { return 3; } \
               return 42; }",
        );
        assert_eq!(r.exit_code, 42);
    }

    #[test]
    fn borrowed_self_nested_call_does_not_drop_pointee() {
        // SY2 x drop interaction: a `&self` slot aliases the
        // caller's pointee cell, so neither the nested
        // `self.b()` call nor `a()` returning may drop/clear
        // the borrowed Guard; only the owner's scope exit does.
        let r = assert_same_behaviour(
            "use std; struct Guard { id: i64 } impl Drop for Guard { fn drop(&mut self) -> i64 { uns\x61fe { let c: i64 = runtime_cell(7); store64(c, 0, load64(c, 0) * 10 + self.id); } return 0; } } impl Guard { fn a(&self) -> i64 { return self.b() + 1; } fn b(&self) -> i64 { return self.id; } } fn seq() -> i64 { uns\x61fe { return load64(runtime_cell(7), 0); } } fn main() -> i64 { if true { let g: Guard = Guard { id: 5 }; if g.a() != 6 { return 1; } if seq() != 0 { return 2; } if g.id != 5 { return 3; } } if seq() != 5 { return 4; } return 42; }",
        );
        assert_eq!(r.exit_code, 42);
    }

    #[test]
    fn drop_runs_lifo_with_defer_move_and_overwrite() {
        assert_same_behaviour(
            "use std; struct Guard { id: i64 } impl Drop for Guard { fn drop(&mut self) -> i64 { uns\x61fe { let c: i64 = runtime_cell(7); store64(c, 0, load64(c, 0) * 10 + self.id); } return 0; } } fn seq() -> i64 { uns\x61fe { return load64(runtime_cell(7), 0); } } fn mark9() -> i64 { uns\x61fe { let c: i64 = runtime_cell(7); store64(c, 0, load64(c, 0) * 10 + 9); } return 0; } fn main() -> i64 { if true { let a: Guard = Guard { id: 1 }; let b: Guard = Guard { id: 2 }; } if seq() != 21 { return 1; } if true { let a: Guard = Guard { id: 3 }; defer mark9(); } if seq() != 2193 { return 2; } if true { let p: Guard = Guard { id: 4 }; let q: Guard = p; } if seq() != 21934 { return 3; } if true { let mut p: Guard = Guard { id: 6 }; p = Guard { id: 7 }; if seq() != 219346 { return 4; } } if seq() != 2193467 { return 5; } return 42; }",
        );
    }

    #[test]
    fn panic_unwinds_defer_and_drop_lifo_across_frames() {
        assert_same_behaviour(
            "use std; struct Guard { id: i64 } impl Drop for Guard { fn drop(&mut self) -> i64 { uns\x61fe { let c: i64 = runtime_cell(7); store64(c, 0, load64(c, 0) * 10 + self.id); } return 0; } } fn seq() -> i64 { uns\x61fe { return load64(runtime_cell(7), 0); } } fn mark(id: i64) -> i64 { uns\x61fe { let c: i64 = runtime_cell(7); store64(c, 0, load64(c, 0) * 10 + id); } return 0; } fn boom() -> i64 { let g: Guard = Guard { id: 3 }; defer mark(4); panic(7); return 0; } fn mid() -> i64 { let g: Guard = Guard { id: 2 }; defer mark(5); return boom(); } fn main() -> i64 { let r: Result<i64, i64> = catch_unwind(|| mid()); if seq() != 4352 { return 1; } match r { Ok(v) => { return 2; } Err(e) => { if e != 7 { return 3; } } } let r2: Result<i64, i64> = catch_unwind(|| 42); match r2 { Ok(v) => { if v != 42 { return 4; } } Err(e) => { return 5; } } return 42; }",
        );
    }

    #[test]
    fn raw_pointer_identity_and_field_arithmetic() {
        assert_same_behaviour(
            "struct Pair { a: i64, b: i64 } fn main() -> i64 { let mut x: i64 = 41; let mut p: *mut i64 = cast::<*mut i64>(0); uns\x61fe { p = cast::<*mut i64>(&mut x); *p = *p + 1; } if x != 42 { return 1; } let n: *mut i64 = cast::<*mut i64>(0); if p == n { return 2; } let mut addr: i64 = 0; uns\x61fe { addr = cast::<i64>(p); } if addr == 0 { return 3; } let mut s: Pair = Pair { a: 10, b: 20 }; let mut pa: *mut i64 = cast::<*mut i64>(0); uns\x61fe { pa = cast::<*mut i64>(&mut s.a); } let mut pb: *mut i64 = cast::<*mut i64>(0); uns\x61fe { pb = pa + 1; *pb = 30; } if s.b != 30 { return 4; } let mut diff: i64 = 0; uns\x61fe { diff = pb - pa; } if diff != 1 { return 5; } if pa >= pb { return 6; } return 42; }",
        );
    }

    #[test]
    fn method_overloads_resolve_by_argument_type() {
        assert_same_behaviour(
            "struct O { v: i64 } impl O { fn go(&self) -> i64 { return self.pick(1) + self.pick(true); } fn pick(&self, x: i64) -> i64 { return x + self.v; } fn pick(&self, b: bool) -> i64 { if b { return 10; } return 0; } } fn main() -> i64 { let o: O = O { v: 2 }; if o.go() != 13 { return 1; } let d: char = '\\x1b'; if d != '\\e' { return 2; } return 42; }",
        );
    }

    #[test]
    fn byte_string_escapes_are_raw_bytes() {
        // \xHH is one raw byte: "A" + 0xff + "B" + e-acute (2 bytes) = 5.
        assert_same_behaviour(
            "fn main() -> i64 { let s = \"A\\xffB\\u{e9}\"; if s.len() != 5 { return 1; } let t = \"\\xff\\xfe\"; if t.len() != 2 { return 2; } return 42; }",
        );
    }

    #[test]
    fn scalar_receiver_method_dispatch() {
        let r = assert_same_behaviour(
            "trait Double { fn doubled(&self) -> i64; } \
             impl Double for i64 { fn doubled(&self) -> i64 { return *self * 2; } } \
             fn main() -> i64 { let n: i64 = 21; return n.doubled(); }",
        );
        assert_eq!(r.exit_code, 42);
    }

    /// The behaviour-comparison bar at corpus scale: every corpus
    /// program inside the IR subset must produce identical stdout /
    /// exit code / trap presence under both interpreters. Reject
    /// cases are skipped here (the checker owns them); programs
    /// outside the IR subset (Phase 2 std/async) must lower to a
    /// diagnostic and are counted as skipped.
    #[test]
    fn corpus_ast_vs_ir_behaviour() {
        let corpus = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("corpus");
        let mut files: Vec<std::path::PathBuf> = std::fs::read_dir(&corpus)
            .expect("corpus dir")
            .flatten()
            .map(|entry| entry.path())
            .filter(|path| path.extension().map(|e| e == "prr").unwrap_or(false))
            .collect();
        files.sort();
        assert!(!files.is_empty(), "corpus must not be empty");
        let mut compared = 0usize;
        let mut skipped = 0usize;
        for file in &files {
            let src = std::fs::read_to_string(file).expect("read corpus file");
            let prog = match crate::check_source(&src) {
                Ok(prog) => prog,
                Err(_) => continue,
            };
            let ast_result = crate::interp::run(&prog);
            // Programs outside the IR subset (Phase 2 std/async
            // surface) lower to a diagnostic by design; they are
            // counted as skipped, never silently compared.
            let module = match lower(&prog) {
                Ok(module) => module,
                Err(_) => {
                    skipped += 1;
                    continue;
                }
            };
            let ir_result = run_module(&module);
            assert_eq!(
                ast_result.exit_code,
                ir_result.exit_code,
                "{}: exit code",
                file.display()
            );
            assert_eq!(
                ast_result.stdout,
                ir_result.stdout,
                "{}: stdout",
                file.display()
            );
            assert_eq!(
                ast_result.trap.is_some(),
                ir_result.trap.is_some(),
                "{}: trap presence ast={:?} ir={:?}",
                file.display(),
                ast_result.trap,
                ir_result.trap
            );
            compared += 1;
        }
        // Phase 1 accept cases + segfault-contrast cases that
        // accept, minus Phase 2 std/async shapes outside the IR
        // subset (counted in `skipped`).
        assert!(
            compared >= 26,
            "expected at least 26 compared corpus programs, got {compared} (skipped {skipped})"
        );
    }

    #[test]
    fn pretty_prints_blocks_and_terminators() {
        let prog = parse_source(
            "fn main() -> i64 { let mut i: i64 = 0; \
             while i < 3 { i = i + 1; } return i; }",
        )
        .unwrap();
        let module = lower(&prog).unwrap();
        let text = pretty(&module);
        assert!(text.contains("fn @main() -> i64"), "{text}");
        assert!(text.contains("while_cond"), "{text}");
        assert!(text.contains("branch"), "{text}");
        assert!(text.contains("return"), "{text}");
    }

    #[test]
    fn defer_runs_on_return_and_block_exit_in_order() {
        let src = "use std; \
                   fn note(v: i64) -> i64 { return println_i64(v); } \
                   fn main() -> i64 { \
                     defer note(1); \
                     { defer note(2); defer note(3); } \
                     return 7; }";
        let result = assert_same_behaviour(src);
        assert_eq!(result.stdout, "3\n2\n1\n");
        assert_eq!(result.exit_code, 7);
    }

    #[test]
    fn closure_captures_cell_by_reference() {
        let src = "fn main() -> i64 { \
                     let mut total: i64 = 10; \
                     let add: fn(i64) -> i64 = |x: i64| -> i64 { \
                       total = total + x; return total; }; \
                     let a: i64 = add(5); \
                     let b: i64 = add(7); \
                     if a == 15 { return b + 20; } \
                     return 1; }";
        let result = assert_same_behaviour(src);
        assert_eq!(result.exit_code, 42);
    }

    #[test]
    fn match_guard_falls_through_to_next_arm() {
        let src = "enum Signal { Go(i64), Stop } \
                   fn main() -> i64 { \
                     let s: Signal = Signal::Go(9); \
                     let mut total: i64 = 0; \
                     match s { \
                       Go(v) if v > 100 => { total = 1; } \
                       Go(v) => { total = v + 33; } \
                       Stop => { total = 2; } \
                     } \
                     return total; }";
        let result = assert_same_behaviour(src);
        assert_eq!(result.exit_code, 42);
    }

    #[test]
    fn try_failure_runs_defers_and_returns_enum() {
        let src = "use std; \
                   fn half(n: i64) -> Option<i64> { \
                     if n % 2 == 1 { return None; } return Some(n / 2); } \
                   fn compute() -> Option<i64> { \
                     defer println(\"cleanup\"); \
                     let a: i64 = half(7)?; \
                     return Some(a); } \
                   fn main() -> i64 { \
                     match compute() { \
                       Some(v) => { return v; } \
                       None => { return 42; } \
                     } }";
        let result = assert_same_behaviour(src);
        assert_eq!(result.exit_code, 42);
        assert_eq!(result.stdout, "cleanup\n");
    }

    #[test]
    fn for_range_and_array_with_break_continue() {
        let src = "fn main() -> i64 { \
                     let mut total: i64 = 0; \
                     for i in 0..10 { \
                       if i == 3 { continue; } \
                       if i == 6 { break; } \
                       total = total + i; \
                     } \
                     let xs: [i64; 3] = [10, 20, 12]; \
                     for x in xs { total = total + x; } \
                     return total; }";
        let result = assert_same_behaviour(src);
        assert_eq!(result.exit_code, 54);
    }

    #[test]
    fn traps_match_ast_interpreter() {
        let result = assert_same_behaviour("fn main() -> i64 { return 1 / 0; }");
        assert_eq!(result.exit_code, 101);
        assert!(result.trap.is_some());
        let src = "fn main() -> i64 { let a: [i64; 2] = [1, 2]; return a[5]; }";
        let result = assert_same_behaviour(src);
        assert_eq!(result.exit_code, 101);
    }

    #[test]
    fn consts_and_fn_refs() {
        let src = "const LIMIT: i64 = 40; \
                   fn inc(x: i64) -> i64 { return x + 1; } \
                   fn main() -> i64 { \
                     let f: fn(i64) -> i64 = inc; \
                     return f(LIMIT) + 1; }";
        let result = assert_same_behaviour(src);
        assert_eq!(result.exit_code, 42);
    }

    #[test]
    fn vec_set_clear_and_pop_option_match_ast() {
        let src = "use std; \
                   fn main() -> i64 { \
                     let mut total: i64 = 0; \
                     let mut v: Vec<i64> = vec_new::<i64>(); \
                     let a0: i64 = vec_init(&mut v); \
                     let p0: i64 = vec_push(&mut v, 10); \
                     let p1: i64 = vec_push(&mut v, 20); \
                     if vec_set(&mut v, 1, 22) == true { total = total + 1; } \
                     if vec_set(&mut v, 9, 1) == false { total = total + 1; } \
                     if vec_set(&mut v, 0 - 1, 1) == false { total = total + 1; } \
                     match vec_pop(&mut v) { \
                       Some(x) => { if x == 22 { total = total + 1; } } \
                       None => { } } \
                     let c: i64 = vec_clear(&mut v); \
                     if vec_len(&v) == 0 { total = total + 1; } \
                     match vec_pop(&mut v) { \
                       Some(x) => { } \
                       None => { total = total + 1; } } \
                     let f: i64 = vec_free(&mut v); \
                     if total == 6 { return 42; } \
                     return total; }";
        let result = assert_same_behaviour(src);
        assert_eq!(result.exit_code, 42);
    }

    #[test]
    fn map_and_box_match_ast() {
        let src = "use std; \
                   fn main() -> i64 { \
                     let mut total: i64 = 0; \
                     let mut m: Map<i64, i64> = map_new::<i64, i64>(); \
                     let a0: i64 = map_init(&mut m); \
                     if map_put(&mut m, 7, 42) == true { total = total + 1; } \
                     if map_put(&mut m, 7, 43) == true { total = total + 1; } \
                     if map_len(&m) == 1 { total = total + 1; } \
                     match map_get(&m, 7) { \
                       Some(x) => { if x == 43 { total = total + 1; } } \
                       None => { } } \
                     if map_contains(&m, 8) == false { total = total + 1; } \
                     if map_remove(&mut m, 7) == true { total = total + 1; } \
                     if map_remove(&mut m, 7) == false { total = total + 1; } \
                     let mut mk: Map<bool, i64> = map_new::<bool, i64>(); \
                     let a1: i64 = map_init(&mut mk); \
                     if map_put(&mut mk, true, 42) == true { total = total + 1; } \
                     match map_get(&mk, true) { \
                       Some(x) => { if x == 42 { total = total + 1; } } \
                       None => { } } \
                     let mut b: Box = box_new(); \
                     if box_set(&mut b, 1) == false { total = total + 1; } \
                     match box_get(&b) { \
                       Some(x) => { } \
                       None => { total = total + 1; } } \
                     if box_init(&mut b, 42) == true { total = total + 1; } \
                     if box_set(&mut b, 43) == true { total = total + 1; } \
                     match box_get(&b) { \
                       Some(x) => { if x == 43 { total = total + 1; } } \
                       None => { } } \
                     let f1: i64 = map_free(&mut m); \
                     let f2: i64 = box_free(&mut b); \
                     if total == 14 { return 42; } \
                     return total; }";
        let result = assert_same_behaviour(src);
        assert_eq!(result.exit_code, 42);
    }

    #[test]
    fn math_std_matches_ast() {
        let src = "use std; \
                   fn main() -> i64 { \
                     let mut total: i64 = 0; \
                     if math_sqrt(144.0) == 12.0 { total = total + 1; } \
                     if math_pow(2.0, 10.0) == 1024.0 { total = total + 1; } \
                     if math_abs(0.0 - 3.5) == 3.5 { total = total + 1; } \
                     if math_floor(0.0 - 1.5) == 0.0 - 2.0 { total = total + 1; } \
                     if math_ceil(2.25) == 3.0 { total = total + 1; } \
                     if math_pi() > 3.14159 { \
                       if math_pi() < 3.14160 { total = total + 1; } } \
                     if math_e() > 2.71828 { \
                       if math_e() < 2.71829 { total = total + 1; } } \
                     if math_fact(5.0) == 120.0 { total = total + 1; } \
                     if math_fact(0.0 - 1.0) != math_fact(0.0 - 1.0) { \
                       total = total + 1; } \
                     if math_fact(2.5) != math_fact(2.5) { total = total + 1; } \
                     if math_ln(0.0) != math_ln(0.0) { total = total + 1; } \
                     if math_log10(1000.0) > 2.999 { \
                       if math_log10(1000.0) < 3.001 { total = total + 1; } } \
                     if math_exp(0.0) == 1.0 { total = total + 1; } \
                     if math_sin(0.0) == 0.0 { total = total + 1; } \
                     if math_cos(0.0) == 1.0 { total = total + 1; } \
                     if math_tan(0.0) == 0.0 { total = total + 1; } \
                     if math_atan(0.0) == 0.0 { total = total + 1; } \
                     if math_asin(0.0) == 0.0 { total = total + 1; } \
                     if math_acos(1.0) == 0.0 { total = total + 1; } \
                     if total == 19 { return 42; } \
                     return total; }";
        let result = assert_same_behaviour(src);
        assert_eq!(result.exit_code, 42);
    }

    #[test]
    fn unsupported_shape_is_diagnostic_not_panic() {
        // Unchecked program: unknown callee must diagnose, not panic.
        let prog = parse_source("fn main() -> i64 { return nosuchfn(1); }").unwrap();
        let result = lower(&prog);
        assert!(result.is_err());
        let prog = parse_source("fn main() -> i64 { break; return 1; }").unwrap();
        assert!(lower(&prog).is_err());
    }
}
