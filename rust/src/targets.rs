//! Subset target emitters: wasm32, ARM64 assembly text, Windows
//! PE32+ (x86-64) and macOS Mach-O 64 (x86-64), from the
//! reference IR (`ir.rs`).
//!
//! This mirrors the assembly compiler's subset targets
//! (`compiler/targets.prr`) and its documented limits, narrowed
//! to what the IR can prove scalar: `i64`/`bool` values (bool is
//! 0/1 in one word), functions of at most 8 parameters, calls and
//! recursion, `if`/`while` control flow as lowered to CFG blocks
//! (including `break`/`continue` and short-circuit logic),
//! arithmetic/comparison/logic/bitwise/shift operators, and
//! `panic!(...)` as a trap. Overflow, division by zero,
//! `i64::MIN / -1` (and `%`), negation of `i64::MIN`, and shift
//! amounts outside `0..64` trap on every target, matching the IR
//! interpreter; they never wrap silently.
//!
//! Everything else is a diagnostic, never an approximation:
//! strings, `f64`, `char`, structs, enums, arrays, tuples,
//! closures, methods, globals/consts, references that escape a
//! variable cell (`&x` passed/returned/stored), std builtins
//! (including printing), extern imports, string literals and
//! static buffers. The assembly subset later grew some of those
//! (externs, string rodata, buffers, load/store intrinsics);
//! this module does not have them yet. See `docs/TARGETS.md`.
//!
//! Honest verification state: no artifact from this module has
//! been run on Windows, macOS, ARM hardware, an emulator, or a
//! real WebAssembly runtime. CI proves byte-level structure and
//! executes the emitted wasm bytes with a test-local interpreter
//! for the emitted opcode subset (see `tests/targets.rs`); that
//! is evidence about the bytes, not a run-verified claim, and it
//! does not pass MIGRATION gate 7. The CLI `--target` /
//! `--target-lib` flags dispatch here through
//! `crate::cli_hooks` (PE32+/Mach-O library shapes are still
//! an honest diagnostic there).
//!
//! Design: one validated scalar core. IR variable cells
//! (`Alloc`/`Load`/`Store`) are accepted only when the cell
//! reference never escapes: a cell local may be copied into slot
//! aliases and loaded/stored through, and nothing else. Such a
//! cell is exactly a plain variable, so all four emitters share
//! one slot-based instruction list and differ only in encoding.
//! Control flow is emitted as a block dispatch (wasm) or plain
//! labels (ARM64/x86-64), so any CFG the lowering produces —
//! loops, joins, short-circuit blocks — needs no structuring
//! pass and no block is ever dropped.

use crate::ir::{
    InstrKind, IrConst, IrFunction, IrModule, IrType, Operand, ReceiverKind, Terminator,
};
use crate::lexer::Diag;
use std::collections::{HashMap, HashSet};

/// Mirror of the assembly subset cap: functions per program.
pub const MAX_FUNCTIONS: usize = 512;
/// Mirror of the assembly subset cap: arguments per call.
pub const MAX_ARGS: usize = 8;
/// Slots (IR locals after cell-alias merging) per function. The
/// assembly subset caps source variables at 256; IR temporaries
/// are counted here too, so the cap is higher and named as a
/// deviation in `docs/TARGETS.md`.
pub const MAX_SLOTS: usize = 1024;

/// A subset target this module can emit.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Target {
    /// WebAssembly module; every function exported by name,
    /// `main` (when present) is `() -> i64`. No imports, no
    /// memory, no WASI: the host reads the return value.
    Wasm32,
    /// AArch64 (Linux) assembly text for GNU `as`/`ld`.
    Arm64,
    /// Windows PE32+ console executable, x86-64, no imports.
    WindowsPe32Plus,
    /// macOS Mach-O 64 executable, x86-64, `LC_MAIN` entry.
    MacosMachO64,
}

impl Target {
    /// Parse the spellings the CLI completions already advertise
    /// (`arm64 aarch64 wasm webassembly windows win64 pe macos
    /// darwin mach-o`).
    pub fn parse(name: &str) -> Option<Target> {
        match name {
            "wasm" | "wasm32" | "webassembly" => Some(Target::Wasm32),
            "arm64" | "aarch64" => Some(Target::Arm64),
            "windows" | "win64" | "pe" | "pe32+" => Some(Target::WindowsPe32Plus),
            "macos" | "darwin" | "mach-o" | "macho" => Some(Target::MacosMachO64),
            _ => None,
        }
    }

    /// Conventional artifact file extension.
    pub fn extension(&self) -> &'static str {
        match self {
            Target::Wasm32 => "wasm",
            Target::Arm64 => "s",
            Target::WindowsPe32Plus => "exe",
            Target::MacosMachO64 => "",
        }
    }
}

fn diag(msg: String) -> Diag {
    Diag::new(0, 0, msg)
}

fn unsupported(what: &str) -> Diag {
    diag(format!(
        "target subset: {what} is outside the i64/bool scalar subset \
         (see rust/docs/TARGETS.md)"
    ))
}

// ---------------------------------------------------------------------
// Scalar core: the validated, slot-based form every emitter consumes.
// ---------------------------------------------------------------------

#[derive(Debug, Clone, Copy, PartialEq)]
enum SOp {
    Const(i64),
    Slot(u32),
}

#[derive(Debug, Clone, Copy, PartialEq)]
enum BinOp {
    Add,
    Sub,
    Mul,
    Div,
    Rem,
    And,
    Or,
    Xor,
    Shl,
    Shr,
    Eq,
    Ne,
    Lt,
    Le,
    Gt,
    Ge,
}

#[derive(Debug, Clone, Copy, PartialEq)]
enum UnOp {
    Neg,
    Not,
    Truthy,
}

#[derive(Debug, Clone, PartialEq)]
enum SInstr {
    Set {
        dest: u32,
        src: SOp,
    },
    Bin {
        dest: u32,
        op: BinOp,
        lhs: SOp,
        rhs: SOp,
    },
    Un {
        dest: u32,
        op: UnOp,
        arg: SOp,
    },
    Call {
        dest: Option<u32>,
        func: usize,
        args: Vec<SOp>,
    },
    Trap,
}

#[derive(Debug, Clone, PartialEq)]
enum STerm {
    Goto(usize),
    Branch {
        cond: SOp,
        then_block: usize,
        else_block: usize,
    },
    Return(SOp),
    Trap,
}

#[derive(Debug, Clone)]
struct SBlock {
    instrs: Vec<SInstr>,
    term: STerm,
}

#[derive(Debug, Clone)]
struct SFn {
    name: String,
    arity: usize,
    nslots: usize,
    arg_slots: Vec<u32>,
    entry: usize,
    blocks: Vec<SBlock>,
}

#[derive(Debug, Clone)]
struct SModule {
    fns: Vec<SFn>,
}

impl SModule {
    fn main_index(&self) -> Option<usize> {
        self.fns.iter().position(|f| f.name == "main")
    }
}

/// Diagnostics for every way `module` falls outside the subset.
/// Empty means every emitter accepts it (PE/Mach-O additionally
/// need a `main`; see [`emit`]).
pub fn subset_diagnostics(module: &IrModule) -> Vec<Diag> {
    match normalize(module) {
        Ok(_) => Vec::new(),
        Err(diags) => diags,
    }
}

/// Whether `module` is inside the scalar subset.
pub fn is_eligible(module: &IrModule) -> bool {
    subset_diagnostics(module).is_empty()
}

/// Emit `module` for `target`. ARM64 returns assembly text as
/// bytes; the other targets return binary artifacts. PE32+ and
/// Mach-O are executables and require a zero-argument `main`;
/// wasm32 and ARM64 also accept a library shape (no `main`,
/// every function exported).
pub fn emit(module: &IrModule, target: Target) -> Result<Vec<u8>, Vec<Diag>> {
    let scalar = normalize(module)?;
    match target {
        Target::Wasm32 => Ok(emit_wasm(&scalar)),
        Target::Arm64 => Ok(emit_arm64(&scalar).into_bytes()),
        Target::WindowsPe32Plus => {
            let main = require_main(&scalar, "windows PE32+")?;
            Ok(emit_pe(&scalar, main))
        }
        Target::MacosMachO64 => {
            let main = require_main(&scalar, "macos Mach-O")?;
            Ok(emit_macho(&scalar, main))
        }
    }
}

fn require_main(module: &SModule, target: &str) -> Result<usize, Vec<Diag>> {
    module.main_index().ok_or_else(|| {
        vec![diag(format!(
            "target subset: {target} executable needs a main function"
        ))]
    })
}

fn is_scalar_type(ty: &IrType) -> bool {
    matches!(ty, IrType::I64 | IrType::Bool | IrType::Unit)
}

fn find(parent: &mut [u32], mut x: u32) -> u32 {
    while parent[x as usize] != x {
        let next = parent[parent[x as usize] as usize];
        parent[x as usize] = next;
        x = parent[x as usize];
    }
    x
}

fn normalize(module: &IrModule) -> Result<SModule, Vec<Diag>> {
    let mut diags = Vec::new();
    if !module.structs.is_empty() {
        diags.push(unsupported("struct declarations"));
    }
    if !module.enums.is_empty() {
        diags.push(unsupported("enum declarations"));
    }
    if !module.consts.is_empty() {
        diags.push(unsupported("module-level consts"));
    }
    if !module.methods.is_empty() {
        diags.push(unsupported("methods"));
    }
    if module.functions.is_empty() {
        diags.push(diag("target subset: module has no functions".to_string()));
    }
    if module.functions.len() > MAX_FUNCTIONS {
        diags.push(diag(format!(
            "target subset limit exceeded: functions per program (max {MAX_FUNCTIONS})"
        )));
    }
    let mut fn_index: HashMap<&str, usize> = HashMap::new();
    for (i, func) in module.functions.iter().enumerate() {
        if fn_index.insert(func.name.as_str(), i).is_some() {
            diags.push(diag(format!(
                "target subset: duplicate function name {}",
                func.name
            )));
        }
    }
    let mut fns = Vec::new();
    for func in &module.functions {
        match normalize_fn(func, module, &fn_index) {
            Ok(sfn) => fns.push(sfn),
            Err(mut errs) => diags.append(&mut errs),
        }
    }
    if diags.is_empty() {
        Ok(SModule { fns })
    } else {
        Err(diags)
    }
}

fn normalize_fn(
    func: &IrFunction,
    module: &IrModule,
    fn_index: &HashMap<&str, usize>,
) -> Result<SFn, Vec<Diag>> {
    let mut diags = Vec::new();
    let name = &func.name;
    if func.params.len() > MAX_ARGS {
        diags.push(diag(format!(
            "target subset limit exceeded: {name} has {} parameters (max {MAX_ARGS})",
            func.params.len()
        )));
    }
    for (pname, pty) in &func.params {
        if !matches!(pty, IrType::I64 | IrType::Bool) {
            diags.push(unsupported(&format!(
                "parameter {pname}: {} in {name}",
                pty.name()
            )));
        }
    }
    if !is_scalar_type(&func.ret) {
        diags.push(unsupported(&format!(
            "return type {} in {name}",
            func.ret.name()
        )));
    }
    if name == "main" && !func.params.is_empty() {
        diags.push(diag(
            "target subset: main must take no parameters".to_string(),
        ));
    }
    if !func.capture_locals.is_empty() {
        diags.push(unsupported(&format!("closure captures in {name}")));
    }
    if func.receiver != ReceiverKind::None {
        diags.push(unsupported(&format!("method receiver in {name}")));
    }
    if func.arg_locals.len() != func.params.len() {
        diags.push(diag(format!(
            "target subset: {name} arg-local count does not match parameters"
        )));
    }
    if func.blocks.is_empty() {
        diags.push(diag(format!("target subset: {name} has no blocks")));
    }
    let nlocals = func.locals.len();
    if nlocals > MAX_SLOTS {
        diags.push(diag(format!(
            "target subset limit exceeded: slots in {name} (max {MAX_SLOTS})"
        )));
    }
    // Block id -> index, rejecting duplicates and dangling targets.
    let mut block_index: HashMap<u32, usize> = HashMap::new();
    for (i, block) in func.blocks.iter().enumerate() {
        if block_index.insert(block.id, i).is_some() {
            diags.push(diag(format!(
                "target subset: duplicate block id {} in {name}",
                block.id
            )));
        }
    }
    let entry = match block_index.get(&func.entry) {
        Some(&i) => i,
        None => {
            diags.push(diag(format!(
                "target subset: entry block missing in {name}"
            )));
            0
        }
    };

    // Cell locals: Alloc destinations plus any local copied from
    // a cell (the slot alias the lowering creates per variable).
    // Aliases are unioned so every alias names the same slot.
    let mut parent: Vec<u32> = (0..nlocals as u32).collect();
    let mut cells: HashSet<u32> = HashSet::new();
    for block in &func.blocks {
        for instr in &block.instrs {
            if let (Some(dest), InstrKind::Alloc(_)) = (instr.dest, &instr.kind) {
                if (dest as usize) < nlocals {
                    cells.insert(dest);
                }
            }
        }
    }
    loop {
        let mut changed = false;
        for block in &func.blocks {
            for instr in &block.instrs {
                if let (Some(dest), InstrKind::Copy(Operand::Local(src))) =
                    (instr.dest, &instr.kind)
                {
                    if cells.contains(src) && (dest as usize) < nlocals && !cells.contains(&dest) {
                        cells.insert(dest);
                        let (a, b) = (find(&mut parent, dest), find(&mut parent, *src));
                        if a != b {
                            parent[a as usize] = b;
                        }
                        changed = true;
                    }
                }
            }
        }
        if !changed {
            break;
        }
    }
    // Compact canonical roots to dense slot ids, in local order.
    let mut slot_of_root: HashMap<u32, u32> = HashMap::new();
    let mut slot_of_local: Vec<u32> = Vec::with_capacity(nlocals);
    for local in 0..nlocals as u32 {
        let root = find(&mut parent, local);
        let next = slot_of_root.len() as u32;
        slot_of_local.push(*slot_of_root.entry(root).or_insert(next));
    }
    let nslots = slot_of_root.len();

    let ctx = FnCtx {
        func,
        module,
        fn_index,
        cells: &cells,
        slot_of_local: &slot_of_local,
    };
    let mut blocks = Vec::new();
    for block in &func.blocks {
        let mut instrs = Vec::new();
        for instr in &block.instrs {
            match ctx.instr(instr) {
                Ok(Some(sinstr)) => instrs.push(sinstr),
                Ok(None) => {}
                Err(d) => diags.push(d),
            }
        }
        let term = match ctx.term(&block.term, &block_index) {
            Ok(term) => term,
            Err(d) => {
                diags.push(d);
                STerm::Trap
            }
        };
        blocks.push(SBlock { instrs, term });
    }
    let mut arg_slots = Vec::new();
    for &arg in &func.arg_locals {
        if (arg as usize) < nlocals && !cells.contains(&arg) {
            arg_slots.push(slot_of_local[arg as usize]);
        } else {
            diags.push(diag(format!("target subset: bad argument local in {name}")));
            arg_slots.push(0);
        }
    }
    if diags.is_empty() {
        Ok(SFn {
            name: name.clone(),
            arity: func.params.len(),
            nslots,
            arg_slots,
            entry,
            blocks,
        })
    } else {
        Err(diags)
    }
}

struct FnCtx<'a> {
    func: &'a IrFunction,
    module: &'a IrModule,
    fn_index: &'a HashMap<&'a str, usize>,
    cells: &'a HashSet<u32>,
    slot_of_local: &'a [u32],
}

impl FnCtx<'_> {
    fn slot(&self, local: u32) -> Result<u32, Diag> {
        self.slot_of_local
            .get(local as usize)
            .copied()
            .ok_or_else(|| {
                diag(format!(
                    "target subset: local %{local} out of range in {}",
                    self.func.name
                ))
            })
    }

    /// A value operand. A cell local here means a reference is
    /// escaping its variable (`&x` passed, returned, stored,
    /// compared): outside the subset, by design.
    fn value(&self, operand: &Operand) -> Result<SOp, Diag> {
        match operand {
            Operand::Const(IrConst::Int(v)) => Ok(SOp::Const(*v)),
            Operand::Const(IrConst::Bool(b)) => Ok(SOp::Const(*b as i64)),
            Operand::Const(IrConst::Unit) => Ok(SOp::Const(0)),
            Operand::Const(IrConst::Float(_)) => Err(unsupported("f64 literal")),
            Operand::Const(IrConst::Char(_)) => Err(unsupported("char literal")),
            Operand::Const(IrConst::Str(_)) => Err(unsupported("string literal")),
            Operand::Local(local) => {
                if self.cells.contains(local) {
                    Err(unsupported(&format!(
                        "escaping reference to a variable in {}",
                        self.func.name
                    )))
                } else {
                    Ok(SOp::Slot(self.slot(*local)?))
                }
            }
        }
    }

    /// A load/store place: must be a variable cell alias.
    fn place(&self, operand: &Operand) -> Result<u32, Diag> {
        match operand {
            Operand::Local(local) if self.cells.contains(local) => self.slot(*local),
            _ => Err(unsupported(&format!(
                "load/store through a non-variable place in {}",
                self.func.name
            ))),
        }
    }

    fn dest_slot(&self, dest: Option<u32>) -> Result<Option<u32>, Diag> {
        match dest {
            None => Ok(None),
            Some(local) => {
                if self.cells.contains(&local) {
                    Err(unsupported(&format!(
                        "value written over a variable reference in {}",
                        self.func.name
                    )))
                } else {
                    Ok(Some(self.slot(local)?))
                }
            }
        }
    }

    fn instr(&self, instr: &crate::ir::Instr) -> Result<Option<SInstr>, Diag> {
        let dest = instr.dest;
        match &instr.kind {
            InstrKind::Alloc(ty) => {
                if !matches!(
                    ty,
                    IrType::I64 | IrType::Bool | IrType::Unit | IrType::Unknown
                ) {
                    return Err(unsupported(&format!("variable of type {}", ty.name())));
                }
                let local = dest.ok_or_else(|| unsupported("alloc without a destination"))?;
                // A fresh cell holds unit, read as 0 in this subset;
                // re-executing the alloc (loop body) resets it.
                Ok(Some(SInstr::Set {
                    dest: self.slot(local)?,
                    src: SOp::Const(0),
                }))
            }
            InstrKind::Load(place) => {
                let src = self.place(place)?;
                let dest = self
                    .dest_slot(dest)?
                    .ok_or_else(|| unsupported("load without a destination"))?;
                Ok(Some(SInstr::Set {
                    dest,
                    src: SOp::Slot(src),
                }))
            }
            InstrKind::Store { place, value, .. } => {
                // `through_ref` only matters when the cell itself
                // holds a reference; storing a reference value is
                // rejected by `value`, so the flag is inert here.
                let dest = self.place(place)?;
                Ok(Some(SInstr::Set {
                    dest,
                    src: self.value(value)?,
                }))
            }
            InstrKind::Copy(src) => {
                if let Operand::Local(local) = src {
                    if self.cells.contains(local) {
                        // Slot alias creation; already unioned.
                        return Ok(None);
                    }
                }
                let dest = self
                    .dest_slot(dest)?
                    .ok_or_else(|| unsupported("copy without a destination"))?;
                Ok(Some(SInstr::Set {
                    dest,
                    src: self.value(src)?,
                }))
            }
            InstrKind::Binary { op, lhs, rhs } => {
                let binop = match op.as_str() {
                    "+" => BinOp::Add,
                    "-" => BinOp::Sub,
                    "*" => BinOp::Mul,
                    "/" => BinOp::Div,
                    "%" => BinOp::Rem,
                    "&" => BinOp::And,
                    "|" => BinOp::Or,
                    "^" => BinOp::Xor,
                    "<<" => BinOp::Shl,
                    ">>" => BinOp::Shr,
                    "==" => BinOp::Eq,
                    "!=" => BinOp::Ne,
                    "<" => BinOp::Lt,
                    "<=" => BinOp::Le,
                    ">" => BinOp::Gt,
                    ">=" => BinOp::Ge,
                    other => return Err(unsupported(&format!("operator {other}"))),
                };
                let dest = self
                    .dest_slot(dest)?
                    .ok_or_else(|| unsupported("binary op without a destination"))?;
                Ok(Some(SInstr::Bin {
                    dest,
                    op: binop,
                    lhs: self.value(lhs)?,
                    rhs: self.value(rhs)?,
                }))
            }
            InstrKind::Unary { op, arg } => {
                let unop = match op.as_str() {
                    "-" => UnOp::Neg,
                    "!" => UnOp::Not,
                    "truthy" => UnOp::Truthy,
                    other => return Err(unsupported(&format!("unary operator {other}"))),
                };
                let dest = self
                    .dest_slot(dest)?
                    .ok_or_else(|| unsupported("unary op without a destination"))?;
                Ok(Some(SInstr::Un {
                    dest,
                    op: unop,
                    arg: self.value(arg)?,
                }))
            }
            InstrKind::Cast { ty, arg } => {
                let dest = self
                    .dest_slot(dest)?
                    .ok_or_else(|| unsupported("cast without a destination"))?;
                match ty {
                    IrType::I64 => Ok(Some(SInstr::Set {
                        dest,
                        src: self.value(arg)?,
                    })),
                    IrType::Bool => Ok(Some(SInstr::Un {
                        dest,
                        op: UnOp::Truthy,
                        arg: self.value(arg)?,
                    })),
                    other => Err(unsupported(&format!("cast to {}", other.name()))),
                }
            }
            InstrKind::CallDirect { func, args } => {
                let &index = self
                    .fn_index
                    .get(func.as_str())
                    .ok_or_else(|| unsupported(&format!("call to unknown function {func}")))?;
                let callee = &self.module.functions[index];
                if args.len() != callee.params.len() {
                    return Err(diag(format!(
                        "target subset: call to {func} with {} arguments, expected {}",
                        args.len(),
                        callee.params.len()
                    )));
                }
                if args.len() > MAX_ARGS {
                    return Err(diag(format!(
                        "target subset limit exceeded: call arguments (max {MAX_ARGS})"
                    )));
                }
                let mut sargs = Vec::new();
                for arg in args {
                    sargs.push(self.value(arg)?);
                }
                Ok(Some(SInstr::Call {
                    dest: self.dest_slot(dest)?,
                    func: index,
                    args: sargs,
                }))
            }
            InstrKind::CallBuiltin { name, .. } => {
                if name == "panic" {
                    // The panic code is not preserved: every target
                    // traps (wasm unreachable, ARM exit 101, x86
                    // ud2), matching the host trap exit class.
                    Ok(Some(SInstr::Trap))
                } else {
                    Err(unsupported(&format!(
                        "builtin {name} (no std in the subset)"
                    )))
                }
            }
            InstrKind::GlobalRef(name) => Err(unsupported(&format!("global {name}"))),
            InstrKind::CallValue { .. } => Err(unsupported("calling a function value")),
            InstrKind::CallMethod { name, .. } => Err(unsupported(&format!("method .{name}"))),
            InstrKind::MakeStruct { name, .. } => Err(unsupported(&format!("struct {name} value"))),
            InstrKind::MakeEnum { enum_name, .. } => {
                Err(unsupported(&format!("enum {enum_name} value")))
            }
            InstrKind::MakeArray(_) | InstrKind::ArrayRepeat { .. } => {
                Err(unsupported("array value"))
            }
            InstrKind::MakeTuple(_) => Err(unsupported("tuple value")),
            InstrKind::MakeRange { .. } => Err(unsupported("range value")),
            InstrKind::MakeClosure { .. } => Err(unsupported("closure value")),
            InstrKind::MakeFnRef(name) => Err(unsupported(&format!("function reference {name}"))),
            InstrKind::FieldRef { field, .. } => Err(unsupported(&format!("field .{field}"))),
            InstrKind::IndexRef { .. } | InstrKind::IndexValue { .. } => {
                Err(unsupported("indexing"))
            }
            InstrKind::Len(_) => Err(unsupported("len")),
            InstrKind::SnapshotArray(_) => Err(unsupported("array iteration")),
            InstrKind::IsEnum(_) | InstrKind::IsVariant { .. } | InstrKind::EnumPayload(_) => {
                Err(unsupported("enum inspection"))
            }
            InstrKind::TupleElem { .. } => Err(unsupported("tuple element")),
            InstrKind::NormalizeTry(_) => Err(unsupported("? operator")),
            InstrKind::DropValue { .. } => Err(unsupported("drop")),
        }
    }

    fn term(&self, term: &Terminator, block_index: &HashMap<u32, usize>) -> Result<STerm, Diag> {
        let target = |id: u32| {
            block_index.get(&id).copied().ok_or_else(|| {
                diag(format!(
                    "target subset: jump to missing block {id} in {}",
                    self.func.name
                ))
            })
        };
        match term {
            Terminator::Goto(id) => Ok(STerm::Goto(target(*id)?)),
            Terminator::Branch {
                cond,
                then_block,
                else_block,
            } => Ok(STerm::Branch {
                cond: self.value(cond)?,
                then_block: target(*then_block)?,
                else_block: target(*else_block)?,
            }),
            Terminator::Return(value) => {
                let value = match value {
                    Some(operand) => self.value(operand)?,
                    None => SOp::Const(0),
                };
                Ok(STerm::Return(value))
            }
            Terminator::Trap(_) => Ok(STerm::Trap),
        }
    }
}

// ---------------------------------------------------------------------
// wasm32 emitter.
//
// Shape: no imports, no memory, no start section. Every function
// is exported by source name with type (i64 * arity) -> i64, so
// `main` is a plain `() -> i64` a host (browser, Node, wasmtime)
// can call and read the exit value from. That shape is
// run-verifiable; it has not been run in a real runtime here.
//
// CFG lowering is a dispatch loop over a block-state local:
//   state = entry
//   loop {
//     block { br_if (state != 0); <block 0>; br loop }
//     block { br_if (state != 1); <block 1>; br loop }
//     ...
//     unreachable
//   }
// Returns and traps exit directly. This is deliberately not an
// optimizing structuring pass; correctness for arbitrary CFG is
// the point of the subset slice.
// ---------------------------------------------------------------------

fn leb_u(out: &mut Vec<u8>, mut value: u64) {
    loop {
        let mut byte = (value & 0x7f) as u8;
        value >>= 7;
        if value != 0 {
            byte |= 0x80;
        }
        out.push(byte);
        if value == 0 {
            break;
        }
    }
}

fn leb_s(out: &mut Vec<u8>, mut value: i64) {
    loop {
        let mut byte = (value & 0x7f) as u8;
        value >>= 7;
        let sign = byte & 0x40 != 0;
        if (value == 0 && !sign) || (value == -1 && sign) {
            out.push(byte);
            break;
        }
        byte |= 0x80;
        out.push(byte);
    }
}

fn wasm_section(out: &mut Vec<u8>, id: u8, body: &[u8]) {
    out.push(id);
    leb_u(out, body.len() as u64);
    out.extend_from_slice(body);
}

fn wasm_name(out: &mut Vec<u8>, name: &str) {
    leb_u(out, name.len() as u64);
    out.extend_from_slice(name.as_bytes());
}

struct WasmFn<'a> {
    func: &'a SFn,
    /// Local index of slot 0; params occupy 0..arity.
    slot_base: u32,
    scratch_a: u32,
    scratch_b: u32,
    scratch_r: u32,
    state: u32,
}

impl WasmFn<'_> {
    fn local_get(&self, out: &mut Vec<u8>, local: u32) {
        out.push(0x20);
        leb_u(out, local as u64);
    }
    fn local_set(&self, out: &mut Vec<u8>, local: u32) {
        out.push(0x21);
        leb_u(out, local as u64);
    }
    fn slot(&self, slot: u32) -> u32 {
        self.slot_base + slot
    }
    fn push_op(&self, out: &mut Vec<u8>, operand: SOp) {
        match operand {
            SOp::Const(value) => {
                out.push(0x42); // i64.const
                leb_s(out, value);
            }
            SOp::Slot(slot) => self.local_get(out, self.slot(slot)),
        }
    }
    fn push_const(&self, out: &mut Vec<u8>, value: i64) {
        self.push_op(out, SOp::Const(value));
    }
    /// `if (cond) { unreachable }`; cond must be i32 on the stack.
    fn trap_if(&self, out: &mut Vec<u8>) {
        out.push(0x04); // if
        out.push(0x40); // void block type
        out.push(0x00); // unreachable
        out.push(0x0b); // end
    }
    fn cmp_trap(&self, out: &mut Vec<u8>, lhs: u32, opcode: u8, rhs: i64) {
        self.local_get(out, lhs);
        self.push_const(out, rhs);
        out.push(opcode);
        self.trap_if(out);
    }

    fn instr(&self, out: &mut Vec<u8>, instr: &SInstr) {
        match instr {
            SInstr::Set { dest, src } => {
                self.push_op(out, *src);
                self.local_set(out, self.slot(*dest));
            }
            SInstr::Trap => out.push(0x00),
            SInstr::Call { dest, func, args } => {
                for arg in args {
                    self.push_op(out, *arg);
                }
                out.push(0x10); // call
                leb_u(out, *func as u64);
                match dest {
                    Some(dest) => self.local_set(out, self.slot(*dest)),
                    None => out.push(0x1a), // drop
                }
            }
            SInstr::Un { dest, op, arg } => {
                match op {
                    UnOp::Neg => {
                        self.push_op(out, *arg);
                        self.local_set(out, self.scratch_a);
                        self.cmp_trap(out, self.scratch_a, 0x51, i64::MIN); // i64.eq
                        self.push_const(out, 0);
                        self.local_get(out, self.scratch_a);
                        out.push(0x7d); // i64.sub
                    }
                    UnOp::Not => {
                        self.push_op(out, *arg);
                        out.push(0x50); // i64.eqz
                        out.push(0xad); // i64.extend_i32_u
                    }
                    UnOp::Truthy => {
                        self.push_op(out, *arg);
                        self.push_const(out, 0);
                        out.push(0x52); // i64.ne
                        out.push(0xad);
                    }
                }
                self.local_set(out, self.slot(*dest));
            }
            SInstr::Bin { dest, op, lhs, rhs } => {
                self.push_op(out, *lhs);
                self.local_set(out, self.scratch_a);
                self.push_op(out, *rhs);
                self.local_set(out, self.scratch_b);
                let (a, b, r) = (self.scratch_a, self.scratch_b, self.scratch_r);
                match op {
                    BinOp::Add | BinOp::Sub => {
                        self.local_get(out, a);
                        self.local_get(out, b);
                        out.push(if *op == BinOp::Add { 0x7c } else { 0x7d });
                        self.local_set(out, r);
                        // add overflow: ((a^r) & (b^r)) < 0
                        // sub overflow: ((a^b) & (a^r)) < 0
                        let (x, y) = if *op == BinOp::Add { (a, b) } else { (a, a) };
                        let (x2, y2) = if *op == BinOp::Add { (r, r) } else { (b, r) };
                        self.local_get(out, x);
                        self.local_get(out, x2);
                        out.push(0x85); // i64.xor
                        self.local_get(out, y);
                        self.local_get(out, y2);
                        out.push(0x85);
                        out.push(0x83); // i64.and
                        self.push_const(out, 0);
                        out.push(0x53); // i64.lt_s
                        self.trap_if(out);
                        self.local_get(out, r);
                    }
                    BinOp::Mul => {
                        self.local_get(out, a);
                        self.local_get(out, b);
                        out.push(0x7e); // i64.mul
                        self.local_set(out, r);
                        // if a != 0 && !(a == -1 && b == MIN) && r / a != b: trap
                        self.local_get(out, a);
                        self.push_const(out, 0);
                        out.push(0x52); // i64.ne
                        out.push(0x04);
                        out.push(0x40);
                        self.local_get(out, a);
                        self.push_const(out, -1);
                        out.push(0x51);
                        self.local_get(out, b);
                        self.push_const(out, i64::MIN);
                        out.push(0x51);
                        out.push(0x71); // i32.and
                        out.push(0x45); // i32.eqz
                        out.push(0x04);
                        out.push(0x40);
                        self.local_get(out, r);
                        self.local_get(out, a);
                        out.push(0x7f); // i64.div_s (a != 0, not MIN/-1 here)
                        self.local_get(out, b);
                        out.push(0x52);
                        self.trap_if(out);
                        out.push(0x0b);
                        out.push(0x0b);
                        self.local_get(out, r);
                    }
                    BinOp::Div | BinOp::Rem => {
                        self.cmp_trap(out, b, 0x51, 0);
                        // a == MIN && b == -1 traps (wasm rem would
                        // return 0; Pirbaba checked_rem traps).
                        self.local_get(out, a);
                        self.push_const(out, i64::MIN);
                        out.push(0x51);
                        self.local_get(out, b);
                        self.push_const(out, -1);
                        out.push(0x51);
                        out.push(0x71);
                        self.trap_if(out);
                        self.local_get(out, a);
                        self.local_get(out, b);
                        out.push(if *op == BinOp::Div { 0x7f } else { 0x81 });
                    }
                    BinOp::Shl | BinOp::Shr => {
                        // wasm masks the count; Pirbaba traps.
                        self.local_get(out, b);
                        self.push_const(out, 64);
                        out.push(0x5a); // i64.ge_u
                        self.trap_if(out);
                        self.local_get(out, a);
                        self.local_get(out, b);
                        out.push(if *op == BinOp::Shl { 0x86 } else { 0x87 });
                    }
                    BinOp::And | BinOp::Or | BinOp::Xor => {
                        self.local_get(out, a);
                        self.local_get(out, b);
                        out.push(match op {
                            BinOp::And => 0x83,
                            BinOp::Or => 0x84,
                            _ => 0x85,
                        });
                    }
                    BinOp::Eq | BinOp::Ne | BinOp::Lt | BinOp::Le | BinOp::Gt | BinOp::Ge => {
                        self.local_get(out, a);
                        self.local_get(out, b);
                        out.push(match op {
                            BinOp::Eq => 0x51,
                            BinOp::Ne => 0x52,
                            BinOp::Lt => 0x53,
                            BinOp::Le => 0x57,
                            BinOp::Gt => 0x55,
                            _ => 0x59,
                        });
                        out.push(0xad); // i64.extend_i32_u
                    }
                }
                self.local_set(out, self.slot(*dest));
            }
        }
    }

    fn body(&self) -> Vec<u8> {
        let func = self.func;
        let mut out = Vec::new();
        // Declared locals: slots + 3 scratch (i64), state (i32).
        leb_u(&mut out, 2);
        leb_u(&mut out, (func.nslots + 3) as u64);
        out.push(0x7e); // i64
        leb_u(&mut out, 1);
        out.push(0x7f); // i32
                        // Copy parameters into their argument slots.
        for (param, &slot) in func.arg_slots.iter().enumerate() {
            self.local_get(&mut out, param as u32);
            self.local_set(&mut out, self.slot(slot));
        }
        out.push(0x41); // i32.const
        leb_s(&mut out, func.entry as i64);
        self.local_set(&mut out, self.state);
        out.push(0x03); // loop
        out.push(0x40);
        for (index, block) in func.blocks.iter().enumerate() {
            out.push(0x02); // block
            out.push(0x40);
            self.local_get(&mut out, self.state);
            out.push(0x41);
            leb_s(&mut out, index as i64);
            out.push(0x47); // i32.ne
            out.push(0x0d); // br_if
            leb_u(&mut out, 0);
            for instr in &block.instrs {
                self.instr(&mut out, instr);
            }
            match &block.term {
                STerm::Goto(target) => {
                    out.push(0x41);
                    leb_s(&mut out, *target as i64);
                    self.local_set(&mut out, self.state);
                    out.push(0x0c); // br (to loop)
                    leb_u(&mut out, 1);
                }
                STerm::Branch {
                    cond,
                    then_block,
                    else_block,
                } => {
                    out.push(0x41);
                    leb_s(&mut out, *then_block as i64);
                    out.push(0x41);
                    leb_s(&mut out, *else_block as i64);
                    self.push_op(&mut out, *cond);
                    self.push_const(&mut out, 0);
                    out.push(0x52); // i64.ne -> i32
                    out.push(0x1b); // select
                    self.local_set(&mut out, self.state);
                    out.push(0x0c);
                    leb_u(&mut out, 1);
                }
                STerm::Return(value) => {
                    self.push_op(&mut out, *value);
                    out.push(0x0f); // return
                }
                STerm::Trap => out.push(0x00),
            }
            out.push(0x0b); // end block
        }
        out.push(0x00); // unreachable: invalid state
        out.push(0x0b); // end loop
        out.push(0x00); // unreachable: loop only exits via return/trap
        out.push(0x0b); // end function
        out
    }
}

fn emit_wasm(module: &SModule) -> Vec<u8> {
    // One type per distinct arity, in first-use order.
    let mut arities: Vec<usize> = Vec::new();
    for func in &module.fns {
        if !arities.contains(&func.arity) {
            arities.push(func.arity);
        }
    }
    let mut out = Vec::new();
    out.extend_from_slice(b"\0asm\x01\0\0\0");
    let mut types = Vec::new();
    leb_u(&mut types, arities.len() as u64);
    for &arity in &arities {
        types.push(0x60);
        leb_u(&mut types, arity as u64);
        types.extend(std::iter::repeat_n(0x7e, arity));
        leb_u(&mut types, 1);
        types.push(0x7e);
    }
    wasm_section(&mut out, 1, &types);
    let mut functions = Vec::new();
    leb_u(&mut functions, module.fns.len() as u64);
    for func in &module.fns {
        let type_index = arities.iter().position(|&a| a == func.arity).unwrap_or(0);
        leb_u(&mut functions, type_index as u64);
    }
    wasm_section(&mut out, 3, &functions);
    let mut exports = Vec::new();
    leb_u(&mut exports, module.fns.len() as u64);
    for (index, func) in module.fns.iter().enumerate() {
        wasm_name(&mut exports, &func.name);
        exports.push(0x00); // func export
        leb_u(&mut exports, index as u64);
    }
    wasm_section(&mut out, 7, &exports);
    let mut code = Vec::new();
    leb_u(&mut code, module.fns.len() as u64);
    for func in &module.fns {
        let slot_base = func.arity as u32;
        let scratch = slot_base + func.nslots as u32;
        let emitter = WasmFn {
            func,
            slot_base,
            scratch_a: scratch,
            scratch_b: scratch + 1,
            scratch_r: scratch + 2,
            state: scratch + 3,
        };
        let body = emitter.body();
        leb_u(&mut code, body.len() as u64);
        code.extend_from_slice(&body);
    }
    wasm_section(&mut out, 10, &code);
    out
}

// ---------------------------------------------------------------------
// ARM64 assembly text emitter (AArch64 Linux, GNU as/ld).
//
// AAPCS arguments in x0..x7, result in x0, slots in a stack
// frame addressed from sp (positive offsets only, so the full
// slot cap stays inside the scaled immediate range). Scratch
// x9/x10/x11/x12. `_start` (when a main exists) calls main and
// exits with its value via the Linux exit syscall; traps exit
// 101, mirroring the host trap class. Not assembled or run on
// ARM hardware or an emulator in this slice.
// ---------------------------------------------------------------------

fn arm_load_imm(out: &mut String, reg: &str, value: i64) {
    if value == 0 {
        out.push_str(&format!("    mov {reg}, #0\n"));
        return;
    }
    if (-1..=0xffff).contains(&value) {
        out.push_str(&format!("    mov {reg}, #{value}\n"));
        return;
    }
    let bits = value as u64;
    let mut first = true;
    for chunk in 0..4 {
        let part = (bits >> (chunk * 16)) & 0xffff;
        if part == 0 {
            continue;
        }
        let shift = chunk * 16;
        if first {
            out.push_str(&format!("    movz {reg}, #{part}, lsl #{shift}\n"));
            first = false;
        } else {
            out.push_str(&format!("    movk {reg}, #{part}, lsl #{shift}\n"));
        }
    }
}

struct ArmFn<'a> {
    func: &'a SFn,
    index: usize,
    frame: usize,
    label_counter: usize,
}

impl ArmFn<'_> {
    fn slot_offset(&self, slot: u32) -> usize {
        // Layout below x29: saved pair (16 bytes) then slots.
        // sp = x29 - frame, so slot s sits at this sp offset.
        self.frame - 16 - 8 * (slot as usize + 1)
    }
    fn load(&self, out: &mut String, reg: &str, operand: SOp) {
        match operand {
            SOp::Const(value) => arm_load_imm(out, reg, value),
            SOp::Slot(slot) => out.push_str(&format!(
                "    ldr {reg}, [sp, #{}]\n",
                self.slot_offset(slot)
            )),
        }
    }
    fn store(&self, out: &mut String, reg: &str, slot: u32) {
        out.push_str(&format!(
            "    str {reg}, [sp, #{}]\n",
            self.slot_offset(slot)
        ));
    }
    fn fresh_label(&mut self) -> String {
        self.label_counter += 1;
        format!(".Lpr_f{}_ok{}", self.index, self.label_counter)
    }
    /// Trap if x9 == i64::MIN and x10 == -1 (div/rem overflow).
    fn div_overflow_check(&mut self, out: &mut String) {
        let ok = self.fresh_label();
        out.push_str("    mov x11, #-1\n");
        out.push_str("    cmp x10, x11\n");
        out.push_str(&format!("    b.ne {ok}\n"));
        arm_load_imm(out, "x11", i64::MIN);
        out.push_str("    cmp x9, x11\n");
        out.push_str("    b.eq .Lpr_trap\n");
        out.push_str(&format!("{ok}:\n"));
    }

    fn instr(&mut self, out: &mut String, instr: &SInstr) {
        match instr {
            SInstr::Set { dest, src } => {
                self.load(out, "x9", *src);
                self.store(out, "x9", *dest);
            }
            SInstr::Trap => out.push_str("    b .Lpr_trap\n"),
            SInstr::Call { dest, func, args } => {
                for (i, arg) in args.iter().enumerate() {
                    self.load(out, &format!("x{i}"), *arg);
                }
                out.push_str(&format!("    bl pr_fn_{func}\n"));
                if let Some(dest) = dest {
                    self.store(out, "x0", *dest);
                }
            }
            SInstr::Un { dest, op, arg } => {
                self.load(out, "x9", *arg);
                match op {
                    UnOp::Neg => {
                        arm_load_imm(out, "x10", i64::MIN);
                        out.push_str("    cmp x9, x10\n");
                        out.push_str("    b.eq .Lpr_trap\n");
                        out.push_str("    neg x9, x9\n");
                    }
                    UnOp::Not => {
                        out.push_str("    cmp x9, #0\n");
                        out.push_str("    cset x9, eq\n");
                    }
                    UnOp::Truthy => {
                        out.push_str("    cmp x9, #0\n");
                        out.push_str("    cset x9, ne\n");
                    }
                }
                self.store(out, "x9", *dest);
            }
            SInstr::Bin { dest, op, lhs, rhs } => {
                self.load(out, "x9", *lhs);
                self.load(out, "x10", *rhs);
                match op {
                    BinOp::Add => {
                        out.push_str("    adds x9, x9, x10\n    b.vs .Lpr_trap\n");
                    }
                    BinOp::Sub => {
                        out.push_str("    subs x9, x9, x10\n    b.vs .Lpr_trap\n");
                    }
                    BinOp::Mul => {
                        out.push_str("    mul x11, x9, x10\n");
                        out.push_str("    smulh x12, x9, x10\n");
                        out.push_str("    cmp x12, x11, asr #63\n");
                        out.push_str("    b.ne .Lpr_trap\n");
                        out.push_str("    mov x9, x11\n");
                    }
                    BinOp::Div => {
                        out.push_str("    cbz x10, .Lpr_trap\n");
                        self.div_overflow_check(out);
                        out.push_str("    sdiv x9, x9, x10\n");
                    }
                    BinOp::Rem => {
                        out.push_str("    cbz x10, .Lpr_trap\n");
                        self.div_overflow_check(out);
                        out.push_str("    sdiv x11, x9, x10\n");
                        out.push_str("    msub x9, x11, x10, x9\n");
                    }
                    BinOp::Shl | BinOp::Shr => {
                        out.push_str("    cmp x10, #64\n");
                        out.push_str("    b.hs .Lpr_trap\n");
                        let mnemonic = if *op == BinOp::Shl { "lslv" } else { "asrv" };
                        out.push_str(&format!("    {mnemonic} x9, x9, x10\n"));
                    }
                    BinOp::And => out.push_str("    and x9, x9, x10\n"),
                    BinOp::Or => out.push_str("    orr x9, x9, x10\n"),
                    BinOp::Xor => out.push_str("    eor x9, x9, x10\n"),
                    BinOp::Eq | BinOp::Ne | BinOp::Lt | BinOp::Le | BinOp::Gt | BinOp::Ge => {
                        let cond = match op {
                            BinOp::Eq => "eq",
                            BinOp::Ne => "ne",
                            BinOp::Lt => "lt",
                            BinOp::Le => "le",
                            BinOp::Gt => "gt",
                            _ => "ge",
                        };
                        out.push_str("    cmp x9, x10\n");
                        out.push_str(&format!("    cset x9, {cond}\n"));
                    }
                }
                self.store(out, "x9", *dest);
            }
        }
    }

    fn emit(&mut self, out: &mut String) {
        let func = self.func;
        out.push_str(&format!("# fn {} (arity {})\n", func.name, func.arity));
        out.push_str(&format!("    .globl {}\n", func.name));
        out.push_str(&format!("pr_fn_{}:\n", self.index));
        out.push_str(&format!("{}:\n", func.name));
        out.push_str("    stp x29, x30, [sp, #-16]!\n");
        out.push_str("    mov x29, sp\n");
        // sub immediate is imm12; chunk large frames.
        let mut remaining = self.frame;
        while remaining > 0 {
            let chunk = remaining.min(4080);
            out.push_str(&format!("    sub sp, sp, #{chunk}\n"));
            remaining -= chunk;
        }
        for (i, &slot) in func.arg_slots.iter().enumerate() {
            self.store(out, &format!("x{i}"), slot);
        }
        out.push_str(&format!("    b .Lpr_f{}_b{}\n", self.index, func.entry));
        for (index, block) in func.blocks.iter().enumerate() {
            out.push_str(&format!(".Lpr_f{}_b{}:\n", self.index, index));
            for instr in &block.instrs {
                self.instr(out, instr);
            }
            match &block.term {
                STerm::Goto(target) => {
                    out.push_str(&format!("    b .Lpr_f{}_b{}\n", self.index, target));
                }
                STerm::Branch {
                    cond,
                    then_block,
                    else_block,
                } => {
                    self.load(out, "x9", *cond);
                    out.push_str("    cmp x9, #0\n");
                    out.push_str(&format!("    b.ne .Lpr_f{}_b{}\n", self.index, then_block));
                    out.push_str(&format!("    b .Lpr_f{}_b{}\n", self.index, else_block));
                }
                STerm::Return(value) => {
                    self.load(out, "x0", *value);
                    out.push_str("    mov sp, x29\n");
                    out.push_str("    ldp x29, x30, [sp], #16\n");
                    out.push_str("    ret\n");
                }
                STerm::Trap => out.push_str("    b .Lpr_trap\n"),
            }
        }
    }
}

fn emit_arm64(module: &SModule) -> String {
    let mut out = String::new();
    out.push_str(
        "# Generated by the Pirbaba Rust compiler, ARM64 subset target.\n\
         # AArch64 Linux assembly for GNU as/ld; i64/bool scalar subset\n\
         # only. Traps exit 101. Not run-verified on ARM hardware.\n\
         \x20   .text\n",
    );
    if let Some(main) = module.main_index() {
        out.push_str("    .globl _start\n_start:\n");
        out.push_str(&format!("    bl pr_fn_{main}\n"));
        out.push_str("    mov x8, #93\n"); // exit
        out.push_str("    svc #0\n");
    }
    for (index, func) in module.fns.iter().enumerate() {
        let frame = (16 + 8 * func.nslots).div_ceil(16) * 16;
        let mut emitter = ArmFn {
            func,
            index,
            frame,
            label_counter: 0,
        };
        emitter.emit(&mut out);
    }
    out.push_str(
        ".Lpr_trap:\n    mov x0, #101\n    mov x8, #93\n    svc #0\n\
         \x20   .section .note.GNU-stack,\"\",@progbits\n",
    );
    out
}

// ---------------------------------------------------------------------
// x86-64 machine-code core, shared by the PE32+ and Mach-O
// emitters. Internal calling convention (not the platform ABI;
// nothing external is called): arguments 0..5 in rcx, rdx, r8,
// r9, r10, r11, arguments 6..7 pushed by the caller, result in
// rax, slots at [rbp - 8*(slot+1)], scratch rax/rcx/rdx. All
// branches are rel32, so the code is position-independent.
// Traps jump to a single `ud2`.
// ---------------------------------------------------------------------

const RAX: u8 = 0;
const RCX: u8 = 1;
const RDX: u8 = 2;
const RBP: u8 = 5;
const RDI: u8 = 7;
const ARG_REGS: [u8; 6] = [RCX, RDX, 8, 9, 10, 11];

#[derive(Default)]
struct X86 {
    bytes: Vec<u8>,
    labels: HashMap<String, usize>,
    fixups: Vec<(usize, String)>,
    counter: usize,
}

impl X86 {
    fn label(&mut self, name: &str) {
        self.labels.insert(name.to_string(), self.bytes.len());
    }
    fn fresh_label(&mut self) -> String {
        self.counter += 1;
        format!("ok{}", self.counter)
    }
    fn rel32(&mut self, target: &str) {
        self.fixups.push((self.bytes.len(), target.to_string()));
        self.bytes.extend_from_slice(&[0, 0, 0, 0]);
    }
    fn jmp(&mut self, target: &str) {
        self.bytes.push(0xe9);
        self.rel32(target);
    }
    fn call(&mut self, target: &str) {
        self.bytes.push(0xe8);
        self.rel32(target);
    }
    /// `jcc rel32`; `cond` is the second opcode byte (0x84 je,
    /// 0x85 jne, 0x80 jo, 0x83 jae).
    fn jcc(&mut self, cond: u8, target: &str) {
        self.bytes.extend_from_slice(&[0x0f, cond]);
        self.rel32(target);
    }
    fn rex(&mut self, reg_field: u8, rm_field: u8) {
        let mut rex = 0x48; // REX.W
        if reg_field >= 8 {
            rex |= 0x04; // REX.R
        }
        if rm_field >= 8 {
            rex |= 0x01; // REX.B
        }
        self.bytes.push(rex);
    }
    fn mov_reg_mem(&mut self, reg: u8, disp: i32) {
        self.rex(reg, RBP);
        self.bytes.push(0x8b);
        self.bytes.push(0x80 | ((reg & 7) << 3) | RBP);
        self.bytes.extend_from_slice(&disp.to_le_bytes());
    }
    fn mov_mem_reg(&mut self, reg: u8, disp: i32) {
        self.rex(reg, RBP);
        self.bytes.push(0x89);
        self.bytes.push(0x80 | ((reg & 7) << 3) | RBP);
        self.bytes.extend_from_slice(&disp.to_le_bytes());
    }
    fn mov_reg_imm64(&mut self, reg: u8, value: i64) {
        self.rex(0, reg);
        self.bytes.push(0xb8 | (reg & 7));
        self.bytes.extend_from_slice(&value.to_le_bytes());
    }
    fn mov_reg_reg(&mut self, dst: u8, src: u8) {
        self.rex(src, dst);
        self.bytes.push(0x89);
        self.bytes.push(0xc0 | ((src & 7) << 3) | (dst & 7));
    }
    fn slot_disp(slot: u32) -> i32 {
        -8 * (slot as i32 + 1)
    }
    fn load_op(&mut self, reg: u8, operand: SOp) {
        match operand {
            SOp::Const(value) => self.mov_reg_imm64(reg, value),
            SOp::Slot(slot) => self.mov_reg_mem(reg, Self::slot_disp(slot)),
        }
    }
    fn store_slot(&mut self, reg: u8, slot: u32) {
        self.mov_mem_reg(reg, Self::slot_disp(slot));
    }
    /// cmp rax, i64::MIN via rdx; je trap. Clobbers rdx.
    fn trap_if_min(&mut self) {
        self.mov_reg_imm64(RDX, i64::MIN);
        self.bytes.extend_from_slice(&[0x48, 0x39, 0xd0]); // cmp rax, rdx
        self.jcc(0x84, "trap");
    }

    fn instr(&mut self, instr: &SInstr) {
        match instr {
            SInstr::Set { dest, src } => {
                self.load_op(RAX, *src);
                self.store_slot(RAX, *dest);
            }
            SInstr::Trap => self.jmp("trap"),
            SInstr::Call { dest, func, args } => {
                let stack_args = args.len().saturating_sub(ARG_REGS.len());
                for arg in args.iter().skip(ARG_REGS.len()).rev() {
                    self.load_op(RAX, *arg);
                    self.bytes.push(0x50); // push rax
                }
                for (i, arg) in args.iter().take(ARG_REGS.len()).enumerate() {
                    self.load_op(ARG_REGS[i], *arg);
                }
                self.call(&format!("fn{func}"));
                if stack_args > 0 {
                    // add rsp, 8*stack_args
                    self.bytes
                        .extend_from_slice(&[0x48, 0x83, 0xc4, (8 * stack_args) as u8]);
                }
                if let Some(dest) = dest {
                    self.store_slot(RAX, *dest);
                }
            }
            SInstr::Un { dest, op, arg } => {
                self.load_op(RAX, *arg);
                match op {
                    UnOp::Neg => {
                        self.trap_if_min();
                        self.bytes.extend_from_slice(&[0x48, 0xf7, 0xd8]); // neg rax
                    }
                    UnOp::Not | UnOp::Truthy => {
                        self.bytes.extend_from_slice(&[0x48, 0x85, 0xc0]); // test rax, rax
                        let setcc = if *op == UnOp::Not { 0x94 } else { 0x95 };
                        self.bytes.extend_from_slice(&[0x0f, setcc, 0xc0]); // setcc al
                        self.bytes.extend_from_slice(&[0x48, 0x0f, 0xb6, 0xc0]);
                        // movzx rax, al
                    }
                }
                self.store_slot(RAX, *dest);
            }
            SInstr::Bin { dest, op, lhs, rhs } => {
                self.load_op(RAX, *lhs);
                self.load_op(RCX, *rhs);
                match op {
                    BinOp::Add => {
                        self.bytes.extend_from_slice(&[0x48, 0x01, 0xc8]); // add rax, rcx
                        self.jcc(0x80, "trap"); // jo
                    }
                    BinOp::Sub => {
                        self.bytes.extend_from_slice(&[0x48, 0x29, 0xc8]); // sub rax, rcx
                        self.jcc(0x80, "trap");
                    }
                    BinOp::Mul => {
                        self.bytes.extend_from_slice(&[0x48, 0x0f, 0xaf, 0xc1]); // imul rax, rcx
                        self.jcc(0x80, "trap");
                    }
                    BinOp::Div | BinOp::Rem => {
                        self.bytes.extend_from_slice(&[0x48, 0x85, 0xc9]); // test rcx, rcx
                        self.jcc(0x84, "trap");
                        let ok = self.fresh_label();
                        self.bytes.extend_from_slice(&[0x48, 0x83, 0xf9, 0xff]); // cmp rcx, -1
                        self.jcc(0x85, &ok);
                        self.trap_if_min();
                        self.label(&ok);
                        self.bytes.extend_from_slice(&[0x48, 0x99]); // cqo
                        self.bytes.extend_from_slice(&[0x48, 0xf7, 0xf9]); // idiv rcx
                        if *op == BinOp::Rem {
                            self.mov_reg_reg(RAX, RDX);
                        }
                    }
                    BinOp::Shl | BinOp::Shr => {
                        self.bytes.extend_from_slice(&[0x48, 0x83, 0xf9, 64]); // cmp rcx, 64
                        self.jcc(0x83, "trap"); // jae (unsigned: negatives trap too)
                        let shift = if *op == BinOp::Shl { 0xe0 } else { 0xf8 };
                        self.bytes.extend_from_slice(&[0x48, 0xd3, shift]); // shl/sar rax, cl
                    }
                    BinOp::And => self.bytes.extend_from_slice(&[0x48, 0x21, 0xc8]),
                    BinOp::Or => self.bytes.extend_from_slice(&[0x48, 0x09, 0xc8]),
                    BinOp::Xor => self.bytes.extend_from_slice(&[0x48, 0x31, 0xc8]),
                    BinOp::Eq | BinOp::Ne | BinOp::Lt | BinOp::Le | BinOp::Gt | BinOp::Ge => {
                        self.bytes.extend_from_slice(&[0x48, 0x39, 0xc8]); // cmp rax, rcx
                        let setcc = match op {
                            BinOp::Eq => 0x94,
                            BinOp::Ne => 0x95,
                            BinOp::Lt => 0x9c,
                            BinOp::Le => 0x9e,
                            BinOp::Gt => 0x9f,
                            _ => 0x9d,
                        };
                        self.bytes.extend_from_slice(&[0x0f, setcc, 0xc0]);
                        self.bytes.extend_from_slice(&[0x48, 0x0f, 0xb6, 0xc0]);
                    }
                }
                self.store_slot(RAX, *dest);
            }
        }
    }

    fn function(&mut self, index: usize, func: &SFn) {
        self.label(&format!("fn{index}"));
        self.bytes.push(0x55); // push rbp
        self.bytes.extend_from_slice(&[0x48, 0x89, 0xe5]); // mov rbp, rsp
        let frame = (8 * func.nslots).div_ceil(16) * 16;
        if frame > 0 {
            self.bytes.extend_from_slice(&[0x48, 0x81, 0xec]); // sub rsp, frame
            self.bytes.extend_from_slice(&(frame as u32).to_le_bytes());
        }
        for (i, &slot) in func.arg_slots.iter().enumerate() {
            if i < ARG_REGS.len() {
                self.store_slot(ARG_REGS[i], slot);
            } else {
                // Caller-pushed: [rbp + 16 + 8*(i-6)].
                let disp = 16 + 8 * (i - ARG_REGS.len()) as i32;
                self.mov_reg_mem(RAX, disp);
                self.store_slot(RAX, slot);
            }
        }
        self.jmp(&format!("fn{index}b{}", func.entry));
        for (block_index, block) in func.blocks.iter().enumerate() {
            self.label(&format!("fn{index}b{block_index}"));
            for instr in &block.instrs {
                self.instr(instr);
            }
            match &block.term {
                STerm::Goto(target) => self.jmp(&format!("fn{index}b{target}")),
                STerm::Branch {
                    cond,
                    then_block,
                    else_block,
                } => {
                    self.load_op(RAX, *cond);
                    self.bytes.extend_from_slice(&[0x48, 0x85, 0xc0]); // test rax, rax
                    self.jcc(0x85, &format!("fn{index}b{then_block}"));
                    self.jmp(&format!("fn{index}b{else_block}"));
                }
                STerm::Return(value) => {
                    self.load_op(RAX, *value);
                    self.bytes.push(0xc9); // leave
                    self.bytes.push(0xc3); // ret
                }
                STerm::Trap => self.jmp("trap"),
            }
        }
    }

    fn finish(mut self) -> Vec<u8> {
        self.label("trap");
        self.bytes.extend_from_slice(&[0x0f, 0x0b]); // ud2
        for (pos, target) in &self.fixups {
            let target_pos = self.labels.get(target).copied().unwrap_or(0);
            let rel = target_pos as i64 - (*pos as i64 + 4);
            self.bytes[*pos..*pos + 4].copy_from_slice(&(rel as i32).to_le_bytes());
        }
        self.bytes
    }
}

/// Machine code with the entry wrapper first, so the entry point
/// is offset 0 of the code blob for both executable formats.
fn emit_x86(module: &SModule, main: usize, macos: bool) -> Vec<u8> {
    let mut x86 = X86::default();
    x86.call(&format!("fn{main}"));
    if macos {
        x86.mov_reg_reg(RDI, RAX);
        // mov eax, 0x02000001 (BSD exit syscall); zero-extends.
        x86.bytes.push(0xb8);
        x86.bytes.extend_from_slice(&0x0200_0001u32.to_le_bytes());
        x86.bytes.extend_from_slice(&[0x0f, 0x05]); // syscall
        x86.bytes.extend_from_slice(&[0x0f, 0x0b]); // ud2
    } else {
        // Windows: return to the loader with main's value in rax.
        x86.bytes.push(0xc3); // ret
    }
    for (index, func) in module.fns.iter().enumerate() {
        x86.function(index, func);
    }
    x86.finish()
}

fn align_up(value: usize, align: usize) -> usize {
    value.div_ceil(align) * align
}

// ---------------------------------------------------------------------
// Windows PE32+ emitter: one .text section, no imports, no
// relocations (code is position-independent but the image does
// not opt into ASLR), checksum 0. Entry calls main and returns
// its value to the loader. Not run on Windows.
// ---------------------------------------------------------------------

fn emit_pe(module: &SModule, main: usize) -> Vec<u8> {
    let code = emit_x86(module, main, false);
    const FILE_ALIGN: usize = 0x200;
    const SECTION_ALIGN: usize = 0x1000;
    const TEXT_RVA: usize = 0x1000;
    let raw_size = align_up(code.len(), FILE_ALIGN);
    let mut out = vec![0u8; FILE_ALIGN];
    // DOS header: MZ + e_lfanew at 0x3c.
    out[0] = b'M';
    out[1] = b'Z';
    out[0x3c..0x40].copy_from_slice(&64u32.to_le_bytes());
    // PE signature + COFF header at 64.
    out[64..68].copy_from_slice(b"PE\0\0");
    let coff = 68;
    out[coff..coff + 2].copy_from_slice(&0x8664u16.to_le_bytes()); // x86-64
    out[coff + 2..coff + 4].copy_from_slice(&1u16.to_le_bytes()); // sections
    out[coff + 16..coff + 18].copy_from_slice(&240u16.to_le_bytes()); // optional size
    out[coff + 18..coff + 20].copy_from_slice(&0x0022u16.to_le_bytes()); // executable, large-address-aware
                                                                         // Optional header PE32+ at 88, 240 bytes.
    let opt = coff + 20;
    out[opt..opt + 2].copy_from_slice(&0x20bu16.to_le_bytes());
    out[opt + 4..opt + 8].copy_from_slice(&(raw_size as u32).to_le_bytes()); // size of code
    out[opt + 16..opt + 20].copy_from_slice(&(TEXT_RVA as u32).to_le_bytes()); // entry RVA
    out[opt + 20..opt + 24].copy_from_slice(&(TEXT_RVA as u32).to_le_bytes()); // base of code
    out[opt + 24..opt + 32].copy_from_slice(&0x1_4000_0000u64.to_le_bytes()); // image base
    out[opt + 32..opt + 36].copy_from_slice(&(SECTION_ALIGN as u32).to_le_bytes());
    out[opt + 36..opt + 40].copy_from_slice(&(FILE_ALIGN as u32).to_le_bytes());
    out[opt + 40..opt + 42].copy_from_slice(&6u16.to_le_bytes()); // OS major
    out[opt + 44..opt + 46].copy_from_slice(&6u16.to_le_bytes()); // subsystem major
    let size_of_image = align_up(TEXT_RVA + code.len(), SECTION_ALIGN);
    out[opt + 56..opt + 60].copy_from_slice(&(size_of_image as u32).to_le_bytes());
    out[opt + 60..opt + 64].copy_from_slice(&(FILE_ALIGN as u32).to_le_bytes()); // size of headers
    out[opt + 68..opt + 70].copy_from_slice(&3u16.to_le_bytes()); // subsystem: console
    out[opt + 70..opt + 72].copy_from_slice(&0x0100u16.to_le_bytes()); // NX compatible
    out[opt + 72..opt + 80].copy_from_slice(&0x10_0000u64.to_le_bytes()); // stack reserve
    out[opt + 80..opt + 88].copy_from_slice(&0x1000u64.to_le_bytes()); // stack commit
    out[opt + 88..opt + 96].copy_from_slice(&0x10_0000u64.to_le_bytes()); // heap reserve
    out[opt + 96..opt + 104].copy_from_slice(&0x1000u64.to_le_bytes()); // heap commit
    out[opt + 108..opt + 112].copy_from_slice(&16u32.to_le_bytes()); // data directories
                                                                     // Section header after the optional header.
    let section = opt + 240;
    out[section..section + 5].copy_from_slice(b".text");
    out[section + 8..section + 12].copy_from_slice(&(code.len() as u32).to_le_bytes());
    out[section + 12..section + 16].copy_from_slice(&(TEXT_RVA as u32).to_le_bytes());
    out[section + 16..section + 20].copy_from_slice(&(raw_size as u32).to_le_bytes());
    out[section + 20..section + 24].copy_from_slice(&(FILE_ALIGN as u32).to_le_bytes());
    out[section + 36..section + 40].copy_from_slice(&0x6000_0020u32.to_le_bytes());
    out.extend_from_slice(&code);
    out.resize(FILE_ALIGN + raw_size, 0);
    out
}

// ---------------------------------------------------------------------
// macOS Mach-O 64 emitter: __PAGEZERO + __TEXT/__text, dyld
// load command, LC_BUILD_VERSION, LC_MAIN entry. Entry calls
// main and exits via the BSD exit syscall with its value. No
// code signature (arm64 macOS would require one; this is
// x86-64). Not run on macOS.
// ---------------------------------------------------------------------

fn put_u32(out: &mut Vec<u8>, value: u32) {
    out.extend_from_slice(&value.to_le_bytes());
}
fn put_u64(out: &mut Vec<u8>, value: u64) {
    out.extend_from_slice(&value.to_le_bytes());
}
fn put_name(out: &mut Vec<u8>, name: &str) {
    let mut field = [0u8; 16];
    field[..name.len()].copy_from_slice(name.as_bytes());
    out.extend_from_slice(&field);
}

fn emit_macho(module: &SModule, main: usize) -> Vec<u8> {
    let code = emit_x86(module, main, true);
    // Header 32 + __PAGEZERO 72 + __TEXT 72+80 + dyld 32 +
    // build-version 24 + LC_MAIN 24 = 336, aligned to 16.
    const HEADER_SIZE: usize = 32;
    const SIZEOF_CMDS: usize = 72 + 152 + 32 + 24 + 24;
    let code_offset = align_up(HEADER_SIZE + SIZEOF_CMDS, 16);
    let file_size = code_offset + code.len();
    let text_vmsize = align_up(file_size, 0x1000);
    const TEXT_VMADDR: u64 = 0x1_0000_0000;
    let mut out = Vec::new();
    // mach_header_64
    put_u32(&mut out, 0xfeed_facf); // MH_MAGIC_64
    put_u32(&mut out, 0x0100_0007); // CPU_TYPE_X86_64
    put_u32(&mut out, 3); // CPU_SUBTYPE_ALL
    put_u32(&mut out, 2); // MH_EXECUTE
    put_u32(&mut out, 5); // ncmds
    put_u32(&mut out, SIZEOF_CMDS as u32);
    put_u32(&mut out, 0x0020_0085); // NOUNDEFS | DYLDLINK | TWOLEVEL | PIE
    put_u32(&mut out, 0); // reserved
                          // LC_SEGMENT_64 __PAGEZERO
    put_u32(&mut out, 0x19);
    put_u32(&mut out, 72);
    put_name(&mut out, "__PAGEZERO");
    put_u64(&mut out, 0); // vmaddr
    put_u64(&mut out, TEXT_VMADDR); // vmsize
    put_u64(&mut out, 0); // fileoff
    put_u64(&mut out, 0); // filesize
    put_u32(&mut out, 0); // maxprot
    put_u32(&mut out, 0); // initprot
    put_u32(&mut out, 0); // nsects
    put_u32(&mut out, 0); // flags
                          // LC_SEGMENT_64 __TEXT with one __text section
    put_u32(&mut out, 0x19);
    put_u32(&mut out, 152);
    put_name(&mut out, "__TEXT");
    put_u64(&mut out, TEXT_VMADDR);
    put_u64(&mut out, text_vmsize as u64);
    put_u64(&mut out, 0);
    put_u64(&mut out, file_size as u64);
    put_u32(&mut out, 5); // maxprot r-x
    put_u32(&mut out, 5); // initprot r-x
    put_u32(&mut out, 1); // nsects
    put_u32(&mut out, 0);
    put_name(&mut out, "__text");
    put_name(&mut out, "__TEXT");
    put_u64(&mut out, TEXT_VMADDR + code_offset as u64); // addr
    put_u64(&mut out, code.len() as u64); // size
    put_u32(&mut out, code_offset as u32); // offset
    put_u32(&mut out, 4); // align 2^4
    put_u32(&mut out, 0); // reloff
    put_u32(&mut out, 0); // nreloc
    put_u32(&mut out, 0x8000_0400); // S_REGULAR | PURE/SOME_INSTRUCTIONS
    put_u32(&mut out, 0); // reserved1
    put_u32(&mut out, 0); // reserved2
    put_u32(&mut out, 0); // reserved3
                          // LC_LOAD_DYLINKER
    put_u32(&mut out, 0x0e);
    put_u32(&mut out, 32);
    put_u32(&mut out, 12); // string offset
    let mut dyld = b"/usr/lib/dyld\0".to_vec();
    dyld.resize(20, 0);
    out.extend_from_slice(&dyld);
    // LC_BUILD_VERSION: macOS 11.0
    put_u32(&mut out, 0x32);
    put_u32(&mut out, 24);
    put_u32(&mut out, 1); // platform macOS
    put_u32(&mut out, 0x000b_0000); // minos
    put_u32(&mut out, 0x000b_0000); // sdk
    put_u32(&mut out, 0); // ntools
                          // LC_MAIN
    put_u32(&mut out, 0x8000_0028);
    put_u32(&mut out, 24);
    put_u64(&mut out, code_offset as u64); // entryoff
    put_u64(&mut out, 0); // stacksize
    debug_assert_eq!(out.len(), HEADER_SIZE + SIZEOF_CMDS);
    out.resize(code_offset, 0);
    out.extend_from_slice(&code);
    out
}
