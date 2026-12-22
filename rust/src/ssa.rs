//! Own SSA backend: unboxed scalar code generation to x86-64
//! assembly, with no LLVM and no C compiler in the path.
//!
//! Owner ruling 2026-12-22: the Rust compiler is the Pirbaba
//! product, compiled programs must be faster than C, and that
//! speed must not come from LLVM optimization. This module is
//! the answer for the scalar subset: it takes the reference IR
//! (`ir.rs`, the single semantics bottleneck), promotes
//! non-escaping variable cells to SSA values (mem2reg with
//! Cytron phi placement), runs its own optimization passes
//! (constant folding/propagation, algebraic simplification,
//! global value numbering, dead-code elimination, branch
//! folding, single-block inlining, tail calls, strength
//! reduction of multiply/divide/modulo by constants), allocates
//! registers with a linear-scan allocator, and emits x86-64
//! AT&T assembly. The GNU assembler (`as`) and linker (`ld`)
//! only encode/link what this module emitted; they perform no
//! optimization. There is no libc: `_start` calls `main` and
//! exits via syscall, printing is a small assembly runtime.
//!
//! Value model: every SSA value is one machine word. `i64`,
//! `bool` (0/1), `char` (codepoint), unit (0) and references to
//! scalar cells (addresses) are all unboxed words — there is
//! no tagged `PrValue` anywhere in this backend, which is the
//! whole point: the transitional C backend measured ~58x
//! slower than C on the loop bench because every operation
//! went through tagged cells.
//!
//! Semantics mirrored from the IR interpreter: `+ - * / %`
//! and unary `-` trap on overflow (exit 101, message on
//! stderr), division by zero traps, shift amounts outside
//! `0..64` trap, `panic(code)` traps. Overflow checks are a
//! single `jo` after the arithmetic instruction; the C bench
//! equivalents are unchecked, and that asymmetry is reported
//! with the numbers, not hidden.
//!
//! Scope, honestly: word-sized values only. Scalars and f64
//! (as its bit pattern) are unboxed words; arrays, structs,
//! enums (incl. Option/Result and `?`), tuples and ranges are
//! pointers to bump-allocated arena objects whose first word
//! is a kind tag (array/tuple length, struct id, or variant
//! id in the high bits), mirroring the IR interpreter's
//! cell-sharing semantics: struct fields and array elements
//! are slots inside the object, so mutation through one alias
//! is visible through another. Methods on struct/enum
//! receivers resolve statically through the module method
//! table. A module is eligible only if every function uses
//! the supported subset; anything else — strings, Vec/Map/
//! Box, closures, dyn, globals, printing an aggregate —
//! makes [`emit_asm`] return a diagnostic and the CLI falls
//! back to the C backend (or fails, with `--backend ssa`).
//! Eligibility is all-or-nothing per module so a program is
//! never half-compiled by two backends with different value
//! models. The differential proof is the same as before:
//! compiled stdout/exit must equal interpreter stdout/exit,
//! asserted in this module's tests over the widened subset.

use crate::ir::{InstrKind, IrConst, IrFunction, IrModule, IrType, Operand, Terminator};
use crate::lexer::Diag;
use std::collections::{HashMap, HashSet};

fn diag(msg: String) -> Diag {
    Diag::new(0, 0, msg)
}

fn unsupported(what: &str) -> Vec<Diag> {
    vec![diag(format!(
        "ssa backend: {what} is outside the unboxed scalar subset"
    ))]
}

/// Scalar types this backend represents as one machine word.
/// `Unknown` appears on temporaries whose type lowering does
/// not track; those are admitted only where the instruction
/// shape itself proves scalar-ness (see eligibility checks).
fn is_scalar_type(ty: &IrType) -> bool {
    matches!(
        ty,
        IrType::I64 | IrType::Bool | IrType::Char | IrType::Unit | IrType::Unknown
    )
}

fn is_ref_type(ty: &IrType) -> bool {
    // References to word cells, including the reference-to-
    // reference slot a `&mut i64` parameter lives in.
    match ty {
        IrType::Ref(inner, _) => is_word_type(inner),
        _ => false,
    }
}

/// Types represented as one machine word: scalars, f64 bit
/// patterns, aggregate pointers (array/struct/enum/tuple),
/// references to word cells, and `Unknown` temporaries whose
/// shape the instruction itself proves. Named types that are
/// not plain struct/enum values (String/Vec/Map/Box/dyn)
/// stay outside the subset.
fn is_word_type(ty: &IrType) -> bool {
    match ty {
        IrType::I64
        | IrType::F64
        | IrType::Bool
        | IrType::Char
        | IrType::Unit
        | IrType::Unknown => true,
        IrType::Named(name) => {
            // Sized integers have truncation semantics this
            // word model does not implement yet.
            !matches!(
                name.as_str(),
                "String"
                    | "str"
                    | "Vec"
                    | "Map"
                    | "Box"
                    | "i8"
                    | "i16"
                    | "i32"
                    | "u8"
                    | "u16"
                    | "u32"
                    | "u64"
                    | "isize"
                    | "usize"
                    | "f32"
            ) && !name.starts_with("dyn ")
        }
        IrType::Array(inner, _) => is_word_type(inner),
        IrType::Tuple(elems) => elems.iter().all(is_word_type),
        IrType::Ref(inner, _) => is_word_type(inner),
        IrType::Str | IrType::Fn(..) => false,
    }
}

/// Aggregate (heap object pointer) types. A single uppercase
/// letter named type is a generic type parameter (the
/// checker's own convention), erased to a plain word.
fn is_agg_type(ty: &IrType) -> bool {
    match ty {
        IrType::Named(name) => {
            !(name.len() == 1 && name.chars().next().is_some_and(|c| c.is_uppercase()))
        }
        IrType::Array(..) | IrType::Tuple(_) => true,
        _ => false,
    }
}

/// Builtins with a scalar word implementation in this backend.
/// Everything else (string/vec/map/box/math/parse/...) makes
/// the module ineligible and the C backend handles it.
const SCALAR_BUILTINS: &[&str] = &[
    "print",
    "println",
    "eprint",
    "eprintln",
    "print_i64",
    "println_i64",
    "print_bool",
    "println_bool",
    "print_f64",
    "println_f64",
    "eprint_i64",
    "eprintln_i64",
    "panic",
    "wrapping_add",
    "wrapping_sub",
    "wrapping_mul",
    "wrapping_neg",
    "wrapping_shl",
    "wrapping_shr",
    "char_code",
    "char_of",
    "char_from_code",
    "checked_add",
    "checked_sub",
    "checked_mul",
    "f64_bits",
    "bits_f64",
    "math_abs",
    "math_floor",
    "math_ceil",
    "math_sqrt",
    "math_nan",
    "math_pi",
    "math_e",
    "argc",
    "forget",
];

// ---------------------------------------------------------------------
// SSA intermediate form
// ---------------------------------------------------------------------

pub type ValId = u32;
pub type BlockId = u32;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
enum SOp {
    Const(i64),
    Val(ValId),
}

#[derive(Debug, Clone, PartialEq)]
enum SKind {
    /// Phi node: (predecessor block, incoming value) pairs.
    Phi(Vec<(BlockId, SOp)>),
    Copy(SOp),
    Binary {
        op: &'static str,
        lhs: SOp,
        rhs: SOp,
    },
    Unary {
        op: &'static str,
        arg: SOp,
    },
    /// Cast to bool: result is 0/1.
    CastBool(SOp),
    /// Cast to char: traps on an invalid codepoint.
    CastChar(SOp),
    Call {
        func: usize,
        args: Vec<SOp>,
        tail: bool,
    },
    Builtin {
        name: &'static str,
        args: Vec<SOp>,
    },
    /// Print a string literal (print/println of a literal).
    PrintStr {
        text: String,
        newline: bool,
        stderr: bool,
    },
    /// Address of a memory cell slot in this frame.
    Lea(u32),
    /// Load a word through a pointer value.
    LoadMem(SOp),
    /// Store a word through a pointer value. No result.
    StoreMem {
        ptr: SOp,
        value: SOp,
    },
    /// Load a memory cell slot directly. (Kept distinct from
    /// LoadMem so the allocator/codegen need no lea first.)
    LoadSlot(u32),
    /// Store a memory cell slot directly. No result.
    StoreSlot {
        slot: u32,
        value: SOp,
    },
    /// Branchless select: `cond != 0 ? then : els` (cmov).
    /// Produced by if-conversion of small pure diamonds.
    Select {
        cond: SOp,
        then: SOp,
        els: SOp,
    },
    /// 0/1: would checked `op` (`+`/`-`/`*`, or unary `-`
    /// with rhs ignored) overflow on these operands? Lets
    /// if-conversion speculate a checked operation as wrapping
    /// and trap only when the trapping arm is the taken one.
    OverflowCheck {
        op: &'static str,
        lhs: SOp,
        rhs: SOp,
    },
    /// Speculated checked arithmetic from if-conversion:
    /// result is the wrapping `op` (`+`/`-`/`*`, or `neg`
    /// with rhs ignored), but the overflow trap (exit 101)
    /// fires only when the arm this came from was the taken
    /// one — `taken != 0`, or `taken == 0` when `invert`.
    /// Codegen emits the op plus a never-taken `jno` over a
    /// side-exit that tests `taken`, so the hot path carries
    /// no materialized overflow flag, no flag select, and no
    /// conditional-trap branch (the flag representation that
    /// measured slower than the branch it replaced).
    SpecChecked {
        op: &'static str,
        lhs: SOp,
        rhs: SOp,
        taken: SOp,
        invert: bool,
    },
    /// f64 arithmetic/comparison on bit-pattern words.
    /// Comparisons produce a 0/1 bool with IR NaN semantics.
    FBinary {
        op: &'static str,
        lhs: SOp,
        rhs: SOp,
    },
    /// f64 unary: `-` (sign flip), `abs`, `sqrt`, `floor`,
    /// `ceil`, on bit-pattern words.
    FUnary {
        op: &'static str,
        arg: SOp,
    },
    /// i64 -> f64 bits (cvtsi2sd).
    CastI64F64(SOp),
    /// f64 bits -> i64, saturating, NaN -> 0 (IR cast).
    CastF64I64(SOp),
    /// f64 bits -> bool: nonzero (incl. NaN) is true.
    CastBoolF64(SOp),
    /// Bump-allocate `words` zeroed arena words; result is
    /// the object pointer.
    AllocAgg(u32),
    /// Store a word at `ptr + 8*offset`. No result.
    StoreMemOff {
        ptr: SOp,
        offset: u32,
        value: SOp,
    },
    /// Address `ptr + 8*offset` (struct field slot).
    PtrOff {
        ptr: SOp,
        offset: u32,
    },
    /// Bounds-checked array element address; traps when the
    /// base is not an array or the index is out of range.
    IndexPtr {
        base: SOp,
        index: SOp,
    },
    /// Array length, or 0 for a non-array word (IR `Len`).
    AggLen(SOp),
    /// 0/1: word is an enum object (IR `IsEnum`).
    IsEnum(SOp),
    /// 0/1: word is an enum object with this header word
    /// (`(3<<60)|variant_id`, IR `IsVariant` by variant name).
    IsVariant {
        value: SOp,
        header: i64,
    },
    /// Enum payload word, or 0 for a non-enum (IR payload).
    EnumPayload(SOp),
    /// Tuple element word, or 0 when out of shape/range.
    TupleElem {
        value: SOp,
        index: u32,
    },
    /// Call a runtime routine `pr_rt_<name>`; result in rax.
    RtCall {
        name: &'static str,
        args: Vec<SOp>,
    },
}

impl SKind {
    fn operands(&self) -> Vec<SOp> {
        match self {
            SKind::Phi(edges) => edges.iter().map(|(_, v)| *v).collect(),
            SKind::Copy(a)
            | SKind::Unary { arg: a, .. }
            | SKind::CastBool(a)
            | SKind::CastChar(a)
            | SKind::LoadMem(a)
            | SKind::FUnary { arg: a, .. }
            | SKind::CastI64F64(a)
            | SKind::CastF64I64(a)
            | SKind::CastBoolF64(a)
            | SKind::AggLen(a)
            | SKind::IsEnum(a)
            | SKind::EnumPayload(a) => vec![*a],
            SKind::Binary { lhs, rhs, .. }
            | SKind::FBinary { lhs, rhs, .. }
            | SKind::OverflowCheck { lhs, rhs, .. } => vec![*lhs, *rhs],
            SKind::SpecChecked {
                lhs, rhs, taken, ..
            } => vec![*lhs, *rhs, *taken],
            SKind::Select { cond, then, els } => vec![*cond, *then, *els],
            SKind::Call { args, .. } | SKind::Builtin { args, .. } | SKind::RtCall { args, .. } => {
                args.clone()
            }
            SKind::StoreMem { ptr, value } => vec![*ptr, *value],
            SKind::StoreSlot { value, .. } => vec![*value],
            SKind::PtrOff { ptr, .. } => vec![*ptr],
            SKind::StoreMemOff { ptr, value, .. } => vec![*ptr, *value],
            SKind::IndexPtr { base, index } => vec![*base, *index],
            SKind::IsVariant { value, .. } | SKind::TupleElem { value, .. } => vec![*value],
            SKind::Lea(_) | SKind::LoadSlot(_) | SKind::PrintStr { .. } | SKind::AllocAgg(_) => {
                Vec::new()
            }
        }
    }

    fn operands_mut(&mut self) -> Vec<&mut SOp> {
        match self {
            SKind::Phi(edges) => edges.iter_mut().map(|(_, v)| v).collect(),
            SKind::Copy(a)
            | SKind::Unary { arg: a, .. }
            | SKind::CastBool(a)
            | SKind::CastChar(a)
            | SKind::LoadMem(a)
            | SKind::FUnary { arg: a, .. }
            | SKind::CastI64F64(a)
            | SKind::CastF64I64(a)
            | SKind::CastBoolF64(a)
            | SKind::AggLen(a)
            | SKind::IsEnum(a)
            | SKind::EnumPayload(a) => vec![a],
            SKind::Binary { lhs, rhs, .. }
            | SKind::FBinary { lhs, rhs, .. }
            | SKind::OverflowCheck { lhs, rhs, .. } => vec![lhs, rhs],
            SKind::SpecChecked {
                lhs, rhs, taken, ..
            } => vec![lhs, rhs, taken],
            SKind::Select { cond, then, els } => vec![cond, then, els],
            SKind::Call { args, .. } | SKind::Builtin { args, .. } | SKind::RtCall { args, .. } => {
                args.iter_mut().collect()
            }
            SKind::StoreMem { ptr, value } => vec![ptr, value],
            SKind::StoreSlot { value, .. } => vec![value],
            SKind::PtrOff { ptr, .. } => vec![ptr],
            SKind::StoreMemOff { ptr, value, .. } => vec![ptr, value],
            SKind::IndexPtr { base, index } => vec![base, index],
            SKind::IsVariant { value, .. } | SKind::TupleElem { value, .. } => vec![value],
            SKind::Lea(_) | SKind::LoadSlot(_) | SKind::PrintStr { .. } | SKind::AllocAgg(_) => {
                Vec::new()
            }
        }
    }

    /// Side effects that must survive DCE even when the result
    /// is unused: calls, printing/panic builtins, stores, and
    /// arithmetic that can trap. Trapping arithmetic is handled
    /// by [`SKind::can_trap`] separately because constant
    /// folding can prove some instances safe.
    fn has_side_effect(&self) -> bool {
        match self {
            SKind::Call { .. }
            | SKind::StoreMem { .. }
            | SKind::StoreSlot { .. }
            | SKind::StoreMemOff { .. }
            | SKind::AllocAgg(_)
            | SKind::RtCall { .. }
            | SKind::PrintStr { .. } => true,
            SKind::Builtin { name, .. } => matches!(
                *name,
                "print"
                    | "println"
                    | "eprint"
                    | "eprintln"
                    | "print_i64"
                    | "println_i64"
                    | "eprint_i64"
                    | "eprintln_i64"
                    | "print_bool"
                    | "println_bool"
                    | "eprint_bool"
                    | "eprintln_bool"
                    | "print_f64"
                    | "println_f64"
                    | "eprint_f64"
                    | "eprintln_f64"
                    | "print_char"
                    | "println_char"
                    | "eprint_char"
                    | "eprintln_char"
                    | "panic"
            ),
            _ => false,
        }
    }

    fn can_trap(&self) -> bool {
        match self {
            SKind::Binary { op, lhs, rhs } => match *op {
                "+" | "-" | "*" => {
                    !(matches!(lhs, SOp::Const(0)) || matches!(rhs, SOp::Const(0))) || *op == "*"
                }
                "/" | "%" => !matches!(rhs, SOp::Const(d) if *d != 0 && *d != -1),
                "<<" | ">>" => !matches!(rhs, SOp::Const(c) if (0..64).contains(c)),
                _ => false,
            },
            SKind::Unary { op, .. } => *op == "-",
            SKind::CastChar(_) => true,
            SKind::SpecChecked { .. } => true,
            SKind::IndexPtr { .. } => true,
            _ => false,
        }
    }
}

#[derive(Debug, Clone)]
struct SInstr {
    dest: Option<ValId>,
    kind: SKind,
}

#[derive(Debug, Clone)]
enum STerm {
    Goto(BlockId),
    Branch {
        cond: SOp,
        then_block: BlockId,
        else_block: BlockId,
    },
    Return(Option<SOp>),
    Trap(String),
}

impl STerm {
    fn successors(&self) -> Vec<BlockId> {
        match self {
            STerm::Goto(b) => vec![*b],
            STerm::Branch {
                then_block,
                else_block,
                ..
            } => vec![*then_block, *else_block],
            STerm::Return(_) | STerm::Trap(_) => Vec::new(),
        }
    }

    fn operands(&self) -> Vec<SOp> {
        match self {
            STerm::Branch { cond, .. } => vec![*cond],
            STerm::Return(Some(v)) => vec![*v],
            _ => Vec::new(),
        }
    }
}

#[derive(Debug, Clone)]
struct SBlock {
    id: BlockId,
    instrs: Vec<SInstr>,
    term: STerm,
}

#[derive(Debug, Clone)]
struct SFunction {
    name: String,
    /// SSA values holding the incoming arguments, in order.
    params: Vec<ValId>,
    blocks: Vec<SBlock>,
    entry: BlockId,
    /// Number of memory-cell slots in the frame.
    cell_slots: u32,
    next_val: ValId,
}

impl SFunction {
    fn block(&self, id: BlockId) -> &SBlock {
        self.blocks.iter().find(|b| b.id == id).expect("block id")
    }

    fn block_mut(&mut self, id: BlockId) -> &mut SBlock {
        self.blocks
            .iter_mut()
            .find(|b| b.id == id)
            .expect("block id")
    }

    fn fresh_val(&mut self) -> ValId {
        let v = self.next_val;
        self.next_val += 1;
        v
    }

    fn predecessors(&self) -> HashMap<BlockId, Vec<BlockId>> {
        let mut preds: HashMap<BlockId, Vec<BlockId>> =
            self.blocks.iter().map(|b| (b.id, Vec::new())).collect();
        for b in &self.blocks {
            for s in b.term.successors() {
                if let Some(list) = preds.get_mut(&s) {
                    list.push(b.id);
                }
            }
        }
        preds
    }

    /// Reverse postorder from entry; unreachable blocks are
    /// omitted (callers treat omission as dead).
    fn rpo(&self) -> Vec<BlockId> {
        let mut visited = HashSet::new();
        let mut post = Vec::new();
        fn dfs(f: &SFunction, b: BlockId, visited: &mut HashSet<BlockId>, post: &mut Vec<BlockId>) {
            if !visited.insert(b) {
                return;
            }
            for s in f.block(b).term.successors() {
                dfs(f, s, visited, post);
            }
            post.push(b);
        }
        dfs(self, self.entry, &mut visited, &mut post);
        post.reverse();
        post
    }

    /// Immediate dominators (Cooper et al. iterative algorithm)
    /// over reachable blocks. Entry dominates itself.
    fn dominators(&self) -> HashMap<BlockId, BlockId> {
        let rpo = self.rpo();
        let order: HashMap<BlockId, usize> = rpo.iter().enumerate().map(|(i, b)| (*b, i)).collect();
        let preds = self.predecessors();
        let mut idom: HashMap<BlockId, BlockId> = HashMap::new();
        idom.insert(self.entry, self.entry);
        fn intersect(
            mut a: BlockId,
            mut b: BlockId,
            idom: &HashMap<BlockId, BlockId>,
            order: &HashMap<BlockId, usize>,
        ) -> BlockId {
            while a != b {
                while order[&a] > order[&b] {
                    a = idom[&a];
                }
                while order[&b] > order[&a] {
                    b = idom[&b];
                }
            }
            a
        }
        let mut changed = true;
        while changed {
            changed = false;
            for &b in rpo.iter().skip(1) {
                let mut new_idom: Option<BlockId> = None;
                for &p in &preds[&b] {
                    if idom.contains_key(&p) {
                        new_idom = Some(match new_idom {
                            None => p,
                            Some(cur) => intersect(p, cur, &idom, &order),
                        });
                    }
                }
                if let Some(n) = new_idom {
                    if idom.get(&b) != Some(&n) {
                        idom.insert(b, n);
                        changed = true;
                    }
                }
            }
        }
        idom
    }
}

// ---------------------------------------------------------------------
// Eligibility and cell analysis
// ---------------------------------------------------------------------

#[derive(Debug, Clone, Copy, PartialEq)]
enum CellKind {
    /// Cell holds a scalar word.
    Scalar,
    /// Cell holds a reference (address of another cell).
    Ref,
}

#[derive(Debug)]
struct CellInfo {
    kind: CellKind,
    escaped: bool,
    /// Frame slot when not promoted.
    slot: Option<u32>,
}

#[derive(Debug)]
struct FnAnalysis {
    cells: Vec<CellInfo>,
    /// Local -> cell index for locals that statically alias a
    /// cell (the alloc dest and copies of it).
    alias: HashMap<u32, usize>,
    /// Inferred type per local (declared type refined by
    /// dataflow; `Unknown` where nothing proves a shape).
    local_ty: Vec<IrType>,
    /// Inferred content type per cell.
    cell_ty: Vec<IrType>,
    /// Resolved method calls: (block, instr pos) -> mangled
    /// callee name in the module method table.
    method_callees: HashMap<(BlockId, usize), String>,
}

fn operand_const_scalar(op: &Operand) -> bool {
    match op {
        Operand::Local(_) => true,
        Operand::Const(c) => matches!(
            c,
            IrConst::Int(_)
                | IrConst::Bool(_)
                | IrConst::Char(_)
                | IrConst::Unit
                | IrConst::Float(_)
        ),
    }
}

fn const_word(c: &IrConst) -> Option<i64> {
    match c {
        IrConst::Int(v) => Some(*v),
        IrConst::Bool(b) => Some(if *b { 1 } else { 0 }),
        IrConst::Char(ch) => Some(*ch as i64),
        IrConst::Unit => Some(0),
        IrConst::Float(v) => Some(v.to_bits() as i64),
        IrConst::Str(_) => None,
    }
}

// ---------------------------------------------------------------------
// Aggregate layouts: header tags and id assignment
// ---------------------------------------------------------------------

/// Object header tags in the top 4 bits of word 0.
const TAG_ARRAY: i64 = 1 << 60;
const TAG_STRUCT: i64 = 2 << 60;
const TAG_ENUM: i64 = 3 << 60;
const TAG_TUPLE: i64 = 4 << 60;

/// Per-module aggregate layout tables: struct field order,
/// variant-name ids (IR `IsVariant` matches by name only, so
/// ids are per variant name, not per enum), and field-name
/// ids for the runtime field lookup.
struct Layouts {
    /// (struct name, field names in declaration order)
    structs: Vec<(String, Vec<String>)>,
    struct_ids: HashMap<String, usize>,
    variant_ids: HashMap<String, i64>,
    field_ids: HashMap<String, i64>,
}

impl Layouts {
    fn build(module: &IrModule) -> Layouts {
        let mut layouts = Layouts {
            structs: Vec::new(),
            struct_ids: HashMap::new(),
            variant_ids: HashMap::new(),
            field_ids: HashMap::new(),
        };
        for (name, fields) in &module.structs {
            layouts.add_struct(name, fields.iter().map(|(n, _)| n.clone()).collect());
        }
        for (_, variants) in &module.enums {
            for (variant, _) in variants {
                layouts.variant_id(variant);
            }
        }
        // Synthetic structs (generic instantiations the struct
        // table does not carry) and every variant/field name
        // the code mentions, in first-appearance order.
        for func in &module.functions {
            for block in &func.blocks {
                for instr in &block.instrs {
                    match &instr.kind {
                        InstrKind::MakeStruct { name, fields } => {
                            if !layouts.struct_ids.contains_key(name) {
                                layouts.add_struct(
                                    name,
                                    fields.iter().map(|(n, _)| n.clone()).collect(),
                                );
                            }
                            for (field, _) in fields {
                                layouts.field_id(field);
                            }
                        }
                        InstrKind::MakeEnum { variant, .. } => {
                            layouts.variant_id(variant);
                        }
                        InstrKind::IsVariant { variant, .. } => {
                            layouts.variant_id(variant);
                        }
                        InstrKind::FieldRef { field, .. } => {
                            if field.parse::<usize>().is_err() {
                                layouts.field_id(field);
                            }
                        }
                        InstrKind::CallBuiltin { name, .. }
                            if matches!(
                                name.as_str(),
                                "checked_add" | "checked_sub" | "checked_mul" | "char_from_code"
                            ) =>
                        {
                            layouts.variant_id("Some");
                            layouts.variant_id("None");
                        }
                        _ => {}
                    }
                }
            }
        }
        layouts
    }

    fn add_struct(&mut self, name: &str, fields: Vec<String>) {
        for field in &fields {
            self.field_id(field);
        }
        let id = self.structs.len();
        self.struct_ids.insert(name.to_string(), id);
        self.structs.push((name.to_string(), fields));
    }

    fn variant_id(&mut self, variant: &str) -> i64 {
        let next = self.variant_ids.len() as i64;
        *self.variant_ids.entry(variant.to_string()).or_insert(next)
    }

    fn field_id(&mut self, field: &str) -> i64 {
        let next = self.field_ids.len() as i64;
        *self.field_ids.entry(field.to_string()).or_insert(next)
    }

    fn enum_header(&self, variant: &str) -> i64 {
        TAG_ENUM | self.variant_ids.get(variant).copied().unwrap_or(0)
    }
}

/// Whole-module eligibility: every function must be in the
/// scalar subset, because all functions share one value model
/// in the emitted program.
fn check_eligible(module: &IrModule) -> Result<(), Vec<Diag>> {
    if !module.consts.is_empty() {
        return Err(unsupported("module-level consts/globals"));
    }
    let main = module
        .function("main")
        .ok_or_else(|| unsupported("a module with no main"))?;
    if !main.params.is_empty() {
        return Err(unsupported("main with parameters"));
    }
    // _start exits with main's return word; an aggregate or
    // f64 main return has no defined exit-code meaning here.
    if is_agg_type(&main.ret) || main.ret == IrType::F64 {
        return Err(unsupported("main returning aggregate/f64"));
    }
    for func in &module.functions {
        if !func.capture_locals.is_empty() {
            return Err(unsupported(&format!(
                "closures (function `{}` captures)",
                func.name
            )));
        }
        for (_, ty) in &func.params {
            if !is_word_type(ty) {
                return Err(unsupported(&format!(
                    "parameter of type {} in `{}`",
                    ty.name(),
                    func.name
                )));
            }
        }
        if !is_word_type(&func.ret) {
            return Err(unsupported(&format!(
                "return type {} in `{}`",
                func.ret.name(),
                func.name
            )));
        }
        for (_, ty) in &func.locals {
            if !is_word_type(ty) {
                return Err(unsupported(&format!(
                    "local of type {} in `{}`",
                    ty.name(),
                    func.name
                )));
            }
        }
        for block in &func.blocks {
            for instr in &block.instrs {
                if !is_word_type(&instr.ty) {
                    return Err(unsupported(&format!(
                        "value of type {} in `{}`",
                        instr.ty.name(),
                        func.name
                    )));
                }
                check_instr_eligible(module, func, &instr.kind)?;
            }
            for op in term_operands(&block.term) {
                if !operand_const_scalar(op) {
                    return Err(unsupported("float/string constant"));
                }
            }
        }
    }
    Ok(())
}

fn term_operands(term: &Terminator) -> Vec<&Operand> {
    match term {
        Terminator::Branch { cond, .. } => vec![cond],
        Terminator::Return(Some(v)) => vec![v],
        _ => Vec::new(),
    }
}

fn check_instr_eligible(
    module: &IrModule,
    func: &IrFunction,
    kind: &InstrKind,
) -> Result<(), Vec<Diag>> {
    let operands: Vec<&Operand> = match kind {
        InstrKind::Alloc(ty) => {
            if !is_word_type(ty) {
                return Err(unsupported(&format!("alloc of {}", ty.name())));
            }
            Vec::new()
        }
        InstrKind::Load(place) | InstrKind::Copy(place) => vec![place],
        InstrKind::Store { place, value, .. } => vec![place, value],
        InstrKind::Binary { op, lhs, rhs } => {
            const OPS: &[&str] = &[
                "+", "-", "*", "/", "%", "&", "|", "^", "<<", ">>", "==", "!=", "<", "<=", ">",
                ">=",
            ];
            if !OPS.contains(&op.as_str()) {
                return Err(unsupported(&format!("operator `{op}`")));
            }
            vec![lhs, rhs]
        }
        InstrKind::Unary { op, arg } => {
            if !matches!(op.as_str(), "-" | "!" | "truthy") {
                return Err(unsupported(&format!("unary operator `{op}`")));
            }
            vec![arg]
        }
        InstrKind::Cast { ty, arg } => {
            if !is_scalar_type(ty) && !matches!(ty, IrType::F64) {
                return Err(unsupported(&format!("cast to {}", ty.name())));
            }
            vec![arg]
        }
        InstrKind::MakeStruct { fields, .. } => fields.iter().map(|(_, v)| v).collect(),
        InstrKind::MakeEnum { payload, .. } => payload.iter().collect(),
        InstrKind::MakeArray(elems) | InstrKind::MakeTuple(elems) => elems.iter().collect(),
        InstrKind::ArrayRepeat { value, .. } => vec![value],
        InstrKind::MakeRange { start, end, .. } => vec![start, end],
        InstrKind::FieldRef { base, .. } => vec![base],
        InstrKind::IndexRef { base, index } | InstrKind::IndexValue { base, index } => {
            vec![base, index]
        }
        InstrKind::Len(value)
        | InstrKind::SnapshotArray(value)
        | InstrKind::IsEnum(value)
        | InstrKind::EnumPayload(value)
        | InstrKind::NormalizeTry(value) => vec![value],
        InstrKind::IsVariant { value, .. } | InstrKind::TupleElem { value, .. } => vec![value],
        InstrKind::CallMethod {
            recv_place,
            recv,
            args,
            ..
        } => {
            // Resolution needs receiver type inference; the
            // builder rejects unresolvable method calls and
            // the CLI falls back. Here only operands check.
            let mut ops = vec![recv_place, recv];
            ops.extend(args.iter());
            ops
        }
        InstrKind::CallDirect { func: name, args } => {
            let callee = module
                .function(name)
                .ok_or_else(|| unsupported(&format!("call to unknown function `{name}`")))?;
            if callee.params.len() != args.len() {
                return Err(unsupported(&format!(
                    "call to `{name}` with {} args for {} params",
                    args.len(),
                    callee.params.len()
                )));
            }
            args.iter().collect()
        }
        InstrKind::CallBuiltin { name, args } => {
            if !SCALAR_BUILTINS.contains(&name.as_str()) {
                return Err(unsupported(&format!("builtin `{name}`")));
            }
            // print/println of a string literal is supported
            // via a rodata literal; other string constants are not.
            if matches!(name.as_str(), "print" | "println" | "eprint" | "eprintln")
                && matches!(args.first(), Some(Operand::Const(IrConst::Str(_))))
            {
                return Ok(());
            }
            args.iter().collect()
        }
        other => {
            return Err(unsupported(&format!(
                "instruction {} in `{}`",
                instr_kind_name(other),
                func.name
            )));
        }
    };
    for op in operands {
        if !operand_const_scalar(op) {
            return Err(unsupported("float/string constant"));
        }
    }
    Ok(())
}

fn instr_kind_name(kind: &InstrKind) -> &'static str {
    match kind {
        InstrKind::Alloc(_) => "alloc",
        InstrKind::Load(_) => "load",
        InstrKind::Store { .. } => "store",
        InstrKind::GlobalRef(_) => "global_ref",
        InstrKind::Copy(_) => "copy",
        InstrKind::Binary { .. } => "binary",
        InstrKind::Unary { .. } => "unary",
        InstrKind::Cast { .. } => "cast",
        InstrKind::CallDirect { .. } => "call",
        InstrKind::CallBuiltin { .. } => "builtin",
        InstrKind::CallValue { .. } => "call_value",
        InstrKind::CallMethod { .. } => "call_method",
        InstrKind::MakeStruct { .. } => "make_struct",
        InstrKind::MakeEnum { .. } => "make_enum",
        InstrKind::MakeArray(_) => "make_array",
        InstrKind::ArrayRepeat { .. } => "array_repeat",
        InstrKind::MakeTuple(_) => "make_tuple",
        InstrKind::MakeRange { .. } => "make_range",
        InstrKind::MakeClosure { .. } => "make_closure",
        InstrKind::MakeFnRef(_) => "make_fn_ref",
        InstrKind::FieldRef { .. } => "field_ref",
        InstrKind::IndexRef { .. } => "index_ref",
        InstrKind::IndexValue { .. } => "index_value",
        InstrKind::Len(_) => "len",
        InstrKind::SnapshotArray(_) => "snapshot_array",
        InstrKind::IsEnum(_) => "is_enum",
        InstrKind::IsVariant { .. } => "is_variant",
        InstrKind::EnumPayload(_) => "enum_payload",
        InstrKind::TupleElem { .. } => "tuple_elem",
        InstrKind::NormalizeTry(_) => "normalize_try",
    }
}

/// Blocks that lie on a cycle (can reach themselves).
fn cyclic_blocks(func: &IrFunction) -> HashSet<BlockId> {
    let succs: HashMap<BlockId, Vec<BlockId>> = func
        .blocks
        .iter()
        .map(|b| (b.id, ir_successors(&b.term)))
        .collect();
    let mut cyclic = HashSet::new();
    for b in &func.blocks {
        // DFS from successors looking for b itself.
        let mut stack: Vec<BlockId> = succs[&b.id].clone();
        let mut seen = HashSet::new();
        while let Some(x) = stack.pop() {
            if x == b.id {
                cyclic.insert(b.id);
                break;
            }
            if seen.insert(x) {
                if let Some(next) = succs.get(&x) {
                    stack.extend(next.iter().copied());
                }
            }
        }
    }
    cyclic
}

/// Merge two inferred types: `Unknown` yields, containers
/// merge elementwise, a genuine conflict keeps the first
/// (declared seeds are inserted first and win).
fn merge_ty(a: &IrType, b: &IrType) -> IrType {
    match (a, b) {
        (IrType::Unknown, _) => b.clone(),
        (_, IrType::Unknown) => a.clone(),
        (IrType::Array(e1, l1), IrType::Array(e2, l2)) => {
            IrType::Array(Box::new(merge_ty(e1, e2)), l1.or(*l2))
        }
        (IrType::Tuple(t1), IrType::Tuple(t2)) if t1.len() == t2.len() => IrType::Tuple(
            t1.iter()
                .zip(t2.iter())
                .map(|(x, y)| merge_ty(x, y))
                .collect(),
        ),
        (IrType::Ref(i1, m1), IrType::Ref(i2, m2)) => {
            IrType::Ref(Box::new(merge_ty(i1, i2)), *m1 || *m2)
        }
        _ => a.clone(),
    }
}

fn merge_into(slot: &mut IrType, ty: IrType) -> bool {
    let merged = merge_ty(slot, &ty);
    if merged != *slot {
        *slot = merged;
        true
    } else {
        false
    }
}

fn const_ty(c: &IrConst) -> IrType {
    match c {
        IrConst::Int(_) => IrType::I64,
        IrConst::Float(_) => IrType::F64,
        IrConst::Bool(_) => IrType::Bool,
        IrConst::Char(_) => IrType::Char,
        IrConst::Str(_) => IrType::Str,
        IrConst::Unit => IrType::Unit,
    }
}

/// Receiver type name for method resolution, dereferencing
/// one reference level like the IR interpreter.
fn receiver_type_name(ty: &IrType) -> Option<String> {
    match ty {
        IrType::Named(name) => Some(name.clone()),
        IrType::Ref(inner, _) => receiver_type_name(inner),
        IrType::Array(..) => Some("Vec".to_string()),
        IrType::Str => Some("String".to_string()),
        _ => None,
    }
}

/// Resolve a method call through the module method table:
/// exact receiver type first, then the trait-default `*`.
fn resolve_method(module: &IrModule, recv_ty: &IrType, name: &str) -> Option<String> {
    let type_name = receiver_type_name(recv_ty)?;
    module
        .methods
        .iter()
        .find(|((t, m), _)| t == &type_name && m == name)
        .or_else(|| {
            module
                .methods
                .iter()
                .find(|((t, m), _)| t == "*" && m == name)
        })
        .map(|(_, mangled)| mangled.clone())
}

/// Float/aggregate shape inference over locals and cells.
/// The IR erases most temporary types to `Unknown`; this
/// fixpoint recovers enough to choose f64 vs i64 arithmetic,
/// aggregate field offsets, and method receivers. Anything
/// still `Unknown` is treated as an i64 word, and shapes
/// that cannot be proven at a use site make the module
/// ineligible instead of guessing.
type InferredTypes = (Vec<IrType>, Vec<IrType>, HashMap<(BlockId, usize), String>);

fn infer_types(
    module: &IrModule,
    func: &IrFunction,
    alias: &HashMap<u32, usize>,
    cell_count: usize,
) -> InferredTypes {
    let mut local_ty: Vec<IrType> = func.locals.iter().map(|(_, ty)| ty.clone()).collect();
    let mut cell_ty: Vec<IrType> = vec![IrType::Unknown; cell_count];
    // Seeds: argument locals from parameter types (the self
    // parameter's type comes from the mangled method name),
    // cell contents from Alloc types.
    let self_ty = if func.receiver == crate::ir::ReceiverKind::None {
        None
    } else {
        let type_name = func.name.split("::").next().unwrap_or("");
        if type_name.is_empty() || type_name == "*" {
            None
        } else if func.receiver == crate::ir::ReceiverKind::Ref {
            Some(IrType::Ref(
                Box::new(IrType::Named(type_name.to_string())),
                true,
            ))
        } else {
            Some(IrType::Named(type_name.to_string()))
        }
    };
    for (i, &arg) in func.arg_locals.iter().enumerate() {
        if let Some(slot) = local_ty.get_mut(arg as usize) {
            if i == 0 {
                if let Some(ty) = &self_ty {
                    *slot = ty.clone();
                    continue;
                }
            }
            if let Some((_, ty)) = func.params.get(i) {
                if *slot == IrType::Unknown {
                    *slot = ty.clone();
                }
            }
        }
    }
    {
        let mut idx = 0usize;
        for block in &func.blocks {
            for instr in &block.instrs {
                if let InstrKind::Alloc(ty) = &instr.kind {
                    if instr.dest.is_some() {
                        if let Some(slot) = cell_ty.get_mut(idx) {
                            *slot = ty.clone();
                        }
                        idx += 1;
                    }
                }
            }
        }
    }
    let operand_ty = |op: &Operand, local_ty: &[IrType], cell_ty: &[IrType]| -> IrType {
        match op {
            Operand::Const(c) => const_ty(c),
            Operand::Local(id) => {
                if let Some(&cell) = alias.get(id) {
                    IrType::Ref(
                        Box::new(cell_ty.get(cell).cloned().unwrap_or(IrType::Unknown)),
                        true,
                    )
                } else {
                    local_ty
                        .get(*id as usize)
                        .cloned()
                        .unwrap_or(IrType::Unknown)
                }
            }
        }
    };
    let mut method_callees: HashMap<(BlockId, usize), String> = HashMap::new();
    for _ in 0..200 {
        let mut changed = false;
        for block in &func.blocks {
            for (pos, instr) in block.instrs.iter().enumerate() {
                let dest_ty: IrType = match &instr.kind {
                    InstrKind::Alloc(ty) => IrType::Ref(Box::new(ty.clone()), true),
                    InstrKind::Load(place) => {
                        let place_ty = operand_ty(place, &local_ty, &cell_ty);
                        match place_ty {
                            IrType::Ref(inner, _) => *inner,
                            other => other,
                        }
                    }
                    InstrKind::Copy(src) => operand_ty(src, &local_ty, &cell_ty),
                    InstrKind::Binary { op, lhs, rhs } => {
                        let lt = operand_ty(lhs, &local_ty, &cell_ty);
                        let rt = operand_ty(rhs, &local_ty, &cell_ty);
                        if is_comparison(op) {
                            IrType::Bool
                        } else if lt == IrType::F64 || rt == IrType::F64 {
                            IrType::F64
                        } else if lt == IrType::Bool && rt == IrType::Bool {
                            IrType::Bool
                        } else if lt != IrType::Unknown || rt != IrType::Unknown {
                            IrType::I64
                        } else {
                            IrType::Unknown
                        }
                    }
                    InstrKind::Unary { op, arg } => match op.as_str() {
                        "-" => operand_ty(arg, &local_ty, &cell_ty),
                        _ => IrType::Bool,
                    },
                    InstrKind::Cast { ty, .. } => ty.clone(),
                    InstrKind::CallDirect { func: name, .. } => module
                        .function(name)
                        .map(|f| f.ret.clone())
                        .unwrap_or(IrType::Unknown),
                    InstrKind::CallBuiltin { name, .. } => match name.as_str() {
                        "math_abs" | "math_floor" | "math_ceil" | "math_sqrt" | "math_nan"
                        | "math_pi" | "math_e" | "bits_f64" => IrType::F64,
                        "checked_add" | "checked_sub" | "checked_mul" | "char_from_code" => {
                            IrType::Named("Option".to_string())
                        }
                        "char_of" => IrType::Char,
                        "forget" => IrType::Unit,
                        _ => IrType::I64,
                    },
                    InstrKind::CallMethod { name, recv, .. } => {
                        let recv_ty = operand_ty(recv, &local_ty, &cell_ty);
                        match resolve_method(module, &recv_ty, name) {
                            Some(mangled) => {
                                method_callees.insert((block.id, pos), mangled.clone());
                                module
                                    .function(&mangled)
                                    .map(|f| f.ret.clone())
                                    .unwrap_or(IrType::Unknown)
                            }
                            None => IrType::Unknown,
                        }
                    }
                    InstrKind::MakeStruct { name, .. } => IrType::Named(name.clone()),
                    InstrKind::MakeEnum { enum_name, .. } => IrType::Named(enum_name.clone()),
                    InstrKind::MakeArray(elems) => {
                        let elem = elems
                            .iter()
                            .map(|e| operand_ty(e, &local_ty, &cell_ty))
                            .find(|t| *t != IrType::Unknown)
                            .unwrap_or(IrType::Unknown);
                        IrType::Array(Box::new(elem), Some(elems.len() as i64))
                    }
                    InstrKind::ArrayRepeat { value, count } => IrType::Array(
                        Box::new(operand_ty(value, &local_ty, &cell_ty)),
                        Some(*count),
                    ),
                    InstrKind::MakeTuple(elems) => IrType::Tuple(
                        elems
                            .iter()
                            .map(|e| operand_ty(e, &local_ty, &cell_ty))
                            .collect(),
                    ),
                    InstrKind::MakeRange { .. } => IrType::Array(Box::new(IrType::I64), None),
                    InstrKind::FieldRef { base, field } => {
                        let base_ty = operand_ty(base, &local_ty, &cell_ty);
                        let inner = match &base_ty {
                            IrType::Ref(inner, _) => (**inner).clone(),
                            other => other.clone(),
                        };
                        match &inner {
                            IrType::Named(name) => module
                                .structs
                                .iter()
                                .find(|(n, _)| n == name)
                                .and_then(|(_, fields)| fields.iter().find(|(n, _)| n == field))
                                .map(|(_, ty)| IrType::Ref(Box::new(ty.clone()), true))
                                .unwrap_or(IrType::Unknown),
                            IrType::Tuple(elems) => field
                                .parse::<usize>()
                                .ok()
                                .and_then(|i| elems.get(i).cloned())
                                .map(|ty| IrType::Ref(Box::new(ty), true))
                                .unwrap_or(IrType::Unknown),
                            _ => IrType::Unknown,
                        }
                    }
                    InstrKind::IndexRef { base, .. } => {
                        let base_ty = operand_ty(base, &local_ty, &cell_ty);
                        let inner = match &base_ty {
                            IrType::Ref(inner, _) => (**inner).clone(),
                            other => other.clone(),
                        };
                        match inner {
                            IrType::Array(elem, _) => IrType::Ref(elem, true),
                            _ => IrType::Unknown,
                        }
                    }
                    InstrKind::IndexValue { base, .. } => {
                        let base_ty = operand_ty(base, &local_ty, &cell_ty);
                        let inner = match &base_ty {
                            IrType::Ref(inner, _) => (**inner).clone(),
                            other => other.clone(),
                        };
                        match inner {
                            IrType::Array(elem, _) => *elem,
                            IrType::Str => IrType::I64,
                            _ => IrType::Unknown,
                        }
                    }
                    InstrKind::Len(_) => IrType::I64,
                    InstrKind::SnapshotArray(value) => operand_ty(value, &local_ty, &cell_ty),
                    InstrKind::IsEnum(_) | InstrKind::IsVariant { .. } => IrType::Bool,
                    InstrKind::EnumPayload(value) => {
                        let value_ty = operand_ty(value, &local_ty, &cell_ty);
                        let inner = match &value_ty {
                            IrType::Ref(inner, _) => (**inner).clone(),
                            other => other.clone(),
                        };
                        match &inner {
                            IrType::Named(name) => {
                                let payloads: Vec<IrType> = module
                                    .enums
                                    .iter()
                                    .find(|(n, _)| n == name)
                                    .map(|(_, variants)| {
                                        variants.iter().filter_map(|(_, p)| p.clone()).collect()
                                    })
                                    .unwrap_or_default();
                                if !payloads.is_empty()
                                    && payloads.iter().all(|p| *p == payloads[0])
                                {
                                    payloads[0].clone()
                                } else {
                                    IrType::Unknown
                                }
                            }
                            _ => IrType::Unknown,
                        }
                    }
                    InstrKind::TupleElem { value, index } => {
                        let value_ty = operand_ty(value, &local_ty, &cell_ty);
                        let inner = match &value_ty {
                            IrType::Ref(inner, _) => (**inner).clone(),
                            other => other.clone(),
                        };
                        match inner {
                            IrType::Tuple(elems) => {
                                elems.get(*index).cloned().unwrap_or(IrType::Unknown)
                            }
                            _ => IrType::Unknown,
                        }
                    }
                    InstrKind::NormalizeTry(value) => operand_ty(value, &local_ty, &cell_ty),
                    _ => IrType::Unknown,
                };
                if let Some(dest) = instr.dest {
                    if !alias.contains_key(&dest) {
                        if let Some(slot) = local_ty.get_mut(dest as usize) {
                            changed |= merge_into(slot, dest_ty.clone());
                        }
                    }
                }
                // Backward facts: a known float dest proves
                // float operands; stores prove cell contents.
                match &instr.kind {
                    InstrKind::Binary { op, lhs, rhs } if !is_comparison(op) => {
                        let known_float = dest_ty == IrType::F64
                            || operand_ty(lhs, &local_ty, &cell_ty) == IrType::F64
                            || operand_ty(rhs, &local_ty, &cell_ty) == IrType::F64;
                        if known_float {
                            for opnd in [lhs, rhs] {
                                if let Operand::Local(id) = opnd {
                                    if !alias.contains_key(id) {
                                        if let Some(slot) = local_ty.get_mut(*id as usize) {
                                            changed |= merge_into(slot, IrType::F64);
                                        }
                                    }
                                }
                            }
                        }
                    }
                    InstrKind::Store {
                        place: Operand::Local(place_id),
                        value,
                        through_ref,
                    } => {
                        if let Some(&cell) = alias.get(place_id) {
                            let cell_is_ref = matches!(cell_ty.get(cell), Some(IrType::Ref(..)));
                            if !(*through_ref && cell_is_ref) {
                                let value_ty = operand_ty(value, &local_ty, &cell_ty);
                                if let Some(slot) = cell_ty.get_mut(cell) {
                                    let merged = merge_ty(slot, &value_ty);
                                    if merged != *slot {
                                        *slot = merged;
                                        changed = true;
                                    }
                                }
                            }
                        }
                    }
                    _ => {}
                }
            }
        }
        if !changed {
            break;
        }
    }
    (local_ty, cell_ty, method_callees)
}

fn analyze_function(module: &IrModule, func: &IrFunction) -> Result<FnAnalysis, Vec<Diag>> {
    // Cells: one per Alloc instruction.
    let mut cells: Vec<CellInfo> = Vec::new();
    let mut alloc_cell_of_dest: HashMap<u32, usize> = HashMap::new();
    let mut alloc_block: Vec<BlockId> = Vec::new();
    for block in &func.blocks {
        for instr in &block.instrs {
            if let InstrKind::Alloc(_) = instr.kind {
                if let Some(dest) = instr.dest {
                    let idx = cells.len();
                    if alloc_cell_of_dest.insert(dest, idx).is_some() {
                        // Same local receives two allocs: neither
                        // can be tracked as a static alias.
                        alloc_cell_of_dest.insert(dest, usize::MAX);
                    }
                    cells.push(CellInfo {
                        kind: CellKind::Scalar,
                        escaped: false,
                        slot: None,
                    });
                    alloc_block.push(block.id);
                }
            }
        }
    }
    // Alias fixpoint: dest of Copy(src) aliases src's cell when
    // src is an alloc dest or itself an alias, and dest has no
    // other definition.
    let mut alias: HashMap<u32, usize> = HashMap::new();
    for (dest, idx) in &alloc_cell_of_dest {
        if *idx != usize::MAX {
            alias.insert(*dest, *idx);
        }
    }
    let mut other_defs: HashSet<u32> = HashSet::new();
    for block in &func.blocks {
        for instr in &block.instrs {
            if let Some(dest) = instr.dest {
                if !matches!(instr.kind, InstrKind::Alloc(_) | InstrKind::Copy(_)) {
                    other_defs.insert(dest);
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
                    if other_defs.contains(&dest) {
                        continue;
                    }
                    if let Some(&cell) = alias.get(src) {
                        match alias.get(&dest) {
                            None => {
                                alias.insert(dest, cell);
                                changed = true;
                            }
                            Some(&existing) if existing != cell => {
                                // Ambiguous: aliases two cells.
                                alias.remove(&dest);
                                other_defs.insert(dest);
                                changed = true;
                            }
                            _ => {}
                        }
                    }
                }
            }
        }
        if !changed {
            break;
        }
    }
    for dest in &other_defs {
        alias.remove(dest);
    }

    let (local_ty, cell_ty, method_callees) = infer_types(module, func, &alias, cells.len());
    // Cell content kind from stores through an alias place;
    // a cell storing both kinds is refused. A through-ref
    // store into a reference-holding cell writes the pointee,
    // not the cell, so it says nothing about the cell kind.
    {
        let mut kinds: HashMap<usize, CellKind> = HashMap::new();
        for block in &func.blocks {
            for instr in &block.instrs {
                if let InstrKind::Store {
                    place: Operand::Local(place_id),
                    value,
                    through_ref,
                } = &instr.kind
                {
                    if let Some(&cell) = alias.get(place_id) {
                        if *through_ref && matches!(cell_ty.get(cell), Some(IrType::Ref(..))) {
                            continue;
                        }
                        let value_is_ref = match value {
                            Operand::Local(v) => {
                                alias.contains_key(v)
                                    || matches!(local_ty.get(*v as usize), Some(IrType::Ref(..)))
                            }
                            Operand::Const(_) => false,
                        };
                        let kind = if value_is_ref {
                            CellKind::Ref
                        } else {
                            CellKind::Scalar
                        };
                        match kinds.get(&cell) {
                            None => {
                                kinds.insert(cell, kind);
                            }
                            Some(&existing) if existing != kind => {
                                return Err(unsupported(
                                    "a cell holding both scalar and reference values",
                                ));
                            }
                            _ => {}
                        }
                    }
                }
            }
        }
        for (cell, kind) in kinds {
            cells[cell].kind = kind;
        }
    }

    // Escape analysis: an alias used as a value (not as a
    // load/store place, not dereferenced by scalar context)
    // escapes to a memory slot.
    let mark_escape = |cells: &mut Vec<CellInfo>, op: &Operand| {
        if let Operand::Local(id) = op {
            if let Some(&cell) = alias.get(id) {
                cells[cell].escaped = true;
            }
        }
    };
    for block in &func.blocks {
        for (pos, instr) in block.instrs.iter().enumerate() {
            match &instr.kind {
                InstrKind::Store { value, .. } => mark_escape(&mut cells, value),
                InstrKind::Copy(src) => {
                    // Copy to a non-alias dest is a value use.
                    let dest_is_alias = instr.dest.map(|d| alias.contains_key(&d)).unwrap_or(false);
                    if !dest_is_alias {
                        mark_escape(&mut cells, src);
                    }
                }
                InstrKind::CallDirect { func: name, args } => {
                    if let Some(callee) = module.function(name) {
                        for (arg, (_, ty)) in args.iter().zip(callee.params.iter()) {
                            if is_ref_type(ty) || matches!(ty, IrType::Unknown) {
                                mark_escape(&mut cells, arg);
                            }
                        }
                    }
                }
                InstrKind::CallMethod {
                    recv_place, args, ..
                } => {
                    let callee = method_callees
                        .get(&(block.id, pos))
                        .and_then(|name| module.function(name));
                    match callee {
                        Some(callee) => {
                            if callee.receiver == crate::ir::ReceiverKind::Ref {
                                mark_escape(&mut cells, recv_place);
                            }
                            let skip =
                                usize::from(callee.receiver != crate::ir::ReceiverKind::None);
                            for (arg, (_, ty)) in args.iter().zip(callee.params.iter().skip(skip)) {
                                if is_ref_type(ty) || matches!(ty, IrType::Unknown) {
                                    mark_escape(&mut cells, arg);
                                }
                            }
                        }
                        None => {
                            mark_escape(&mut cells, recv_place);
                            for arg in args {
                                mark_escape(&mut cells, arg);
                            }
                        }
                    }
                }
                InstrKind::CallBuiltin { args, .. } => {
                    for arg in args {
                        mark_escape(&mut cells, arg);
                    }
                }
                InstrKind::MakeStruct { fields, .. } => {
                    for (_, value) in fields {
                        mark_escape(&mut cells, value);
                    }
                }
                InstrKind::MakeArray(elems) | InstrKind::MakeTuple(elems) => {
                    for value in elems {
                        mark_escape(&mut cells, value);
                    }
                }
                InstrKind::MakeEnum {
                    payload: Some(value),
                    ..
                } => mark_escape(&mut cells, value),
                InstrKind::ArrayRepeat { value, .. } => mark_escape(&mut cells, value),
                _ => {}
            }
        }
        if let Terminator::Return(Some(v)) = &block.term {
            if is_ref_type(&func.ret) || matches!(func.ret, IrType::Unknown) {
                mark_escape(&mut cells, v);
            }
        }
    }

    // An escaped cell allocated inside a loop would need a
    // fresh address per iteration; a frame slot would alias
    // iterations together. Refuse (C backend handles it).
    let cyclic = cyclic_blocks(func);
    for (idx, cell) in cells.iter().enumerate() {
        if cell.escaped && cyclic.contains(&alloc_block[idx]) {
            return Err(unsupported(
                "a reference to a loop-local cell escaping its iteration",
            ));
        }
    }

    // Assign frame slots to escaped cells.
    let mut next_slot = 0u32;
    for cell in &mut cells {
        if cell.escaped {
            cell.slot = Some(next_slot);
            next_slot += 1;
        }
    }
    Ok(FnAnalysis {
        cells,
        alias,
        local_ty,
        cell_ty,
        method_callees,
    })
}

// ---------------------------------------------------------------------
// SSA construction (mem2reg + Cytron phi placement + renaming)
// ---------------------------------------------------------------------

fn ir_successors(term: &Terminator) -> Vec<BlockId> {
    match term {
        Terminator::Goto(b) => vec![*b],
        Terminator::Branch {
            then_block,
            else_block,
            ..
        } => vec![*then_block, *else_block],
        Terminator::Return(_) | Terminator::Trap(_) => Vec::new(),
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash)]
enum Var {
    Local(u32),
    Cell(usize),
}

struct Builder<'a> {
    module: &'a IrModule,
    func: &'a IrFunction,
    analysis: &'a FnAnalysis,
    layouts: &'a Layouts,
    fn_index: &'a HashMap<String, usize>,
    out: SFunction,
    stacks: HashMap<Var, Vec<SOp>>,
    /// (block, var) -> phi dest value, for edge filling.
    phi_dest: HashMap<(BlockId, Var), ValId>,
    phi_vars: HashMap<BlockId, Vec<Var>>,
    error: Option<Vec<Diag>>,
}

impl<'a> Builder<'a> {
    fn top(&self, var: Var) -> SOp {
        self.stacks
            .get(&var)
            .and_then(|s| s.last().copied())
            .unwrap_or(SOp::Const(0))
    }

    fn push_var(&mut self, var: Var, value: SOp, pushed: &mut Vec<Var>) {
        self.stacks.entry(var).or_default().push(value);
        pushed.push(var);
    }

    fn emit(&mut self, block: BlockId, dest: Option<ValId>, kind: SKind) {
        self.out.block_mut(block).instrs.push(SInstr { dest, kind });
    }

    fn fresh(&mut self) -> ValId {
        self.out.fresh_val()
    }

    fn local_type(&self, id: u32) -> Option<&IrType> {
        self.analysis.local_ty.get(id as usize)
    }

    /// Inferred type of an operand in value context (a cell
    /// alias operand is a reference to the cell content).
    fn operand_ty(&self, op: &Operand) -> IrType {
        match op {
            Operand::Const(c) => const_ty(c),
            Operand::Local(id) => {
                if let Some(&cell) = self.analysis.alias.get(id) {
                    IrType::Ref(
                        Box::new(
                            self.analysis
                                .cell_ty
                                .get(cell)
                                .cloned()
                                .unwrap_or(IrType::Unknown),
                        ),
                        true,
                    )
                } else {
                    self.analysis
                        .local_ty
                        .get(*id as usize)
                        .cloned()
                        .unwrap_or(IrType::Unknown)
                }
            }
        }
    }

    /// Operand as an aggregate object pointer: the IR
    /// dereferences one reference level at field/index/enum
    /// uses, so a reference-typed operand loads through.
    fn agg_operand(&mut self, block: BlockId, op: &Operand) -> SOp {
        match op {
            Operand::Local(id) if self.analysis.alias.contains_key(id) => {
                // Cell content: the aggregate pointer, or a
                // reference to it (self slot) needing one load.
                let cell = self.analysis.alias[id];
                let content = self.scalar_operand(block, op);
                if matches!(
                    self.analysis.cell_ty.get(cell),
                    Some(IrType::Ref(inner, _)) if is_agg_type(inner)
                ) {
                    let dest = self.fresh();
                    self.emit(block, Some(dest), SKind::LoadMem(content));
                    SOp::Val(dest)
                } else {
                    content
                }
            }
            _ => {
                let ty = self.operand_ty(op);
                let word = self.scalar_operand(block, op);
                if matches!(&ty, IrType::Ref(inner, _) if is_agg_type(inner)) {
                    // scalar_operand already loaded through a
                    // reference-typed local; the result is the
                    // aggregate pointer. (A reference held in a
                    // cell was handled above.)
                    word
                } else {
                    word
                }
            }
        }
    }

    /// Operand as f64 bits, converting an integer word the
    /// way IR `as_float` does (bool/char/unit/aggregate are
    /// 0.0 there).
    fn float_operand(&mut self, block: BlockId, op: &Operand) -> SOp {
        let ty = self.operand_ty(op);
        match ty {
            IrType::F64 => self.scalar_operand(block, op),
            IrType::Ref(inner, _) if *inner == IrType::F64 => self.scalar_operand(block, op),
            IrType::Bool | IrType::Char | IrType::Unit => SOp::Const(0.0f64.to_bits() as i64),
            t if is_agg_type(&t) => SOp::Const(0.0f64.to_bits() as i64),
            IrType::Ref(inner, _) if is_agg_type(&inner) => SOp::Const(0.0f64.to_bits() as i64),
            _ => {
                let word = self.scalar_operand(block, op);
                match word {
                    SOp::Const(c) => SOp::Const((c as f64).to_bits() as i64),
                    SOp::Val(_) => {
                        let dest = self.fresh();
                        self.emit(block, Some(dest), SKind::CastI64F64(word));
                        SOp::Val(dest)
                    }
                }
            }
        }
    }

    /// Operand as an i64 word the way IR `as_int` sees it:
    /// aggregates and floats are 0, bool/char are their word.
    fn int_operand(&mut self, block: BlockId, op: &Operand) -> SOp {
        let ty = self.operand_ty(op);
        if is_agg_type(&ty) || ty == IrType::F64 {
            SOp::Const(0)
        } else {
            self.scalar_operand(block, op)
        }
    }

    /// Operand in scalar (dereferencing) context: a cell alias
    /// reads the cell, a reference-typed local loads through
    /// the pointer, anything else is its SSA value.
    fn scalar_operand(&mut self, block: BlockId, op: &Operand) -> SOp {
        match op {
            Operand::Const(c) => SOp::Const(const_word(c).unwrap_or(0)),
            Operand::Local(id) => {
                if let Some(&cell) = self.analysis.alias.get(id) {
                    match self.analysis.cells[cell].slot {
                        None => self.top(Var::Cell(cell)),
                        Some(slot) => {
                            let dest = self.fresh();
                            self.emit(block, Some(dest), SKind::LoadSlot(slot));
                            SOp::Val(dest)
                        }
                    }
                } else if matches!(self.local_type(*id), Some(IrType::Ref(..))) {
                    let ptr = self.top(Var::Local(*id));
                    let dest = self.fresh();
                    self.emit(block, Some(dest), SKind::LoadMem(ptr));
                    SOp::Val(dest)
                } else {
                    self.top(Var::Local(*id))
                }
            }
        }
    }

    /// Operand in value (reference-preserving) context: a cell
    /// alias is its address (escaped cells only; promotion
    /// would have been prevented by escape analysis).
    fn value_operand(&mut self, op: &Operand) -> Result<SOp, Vec<Diag>> {
        match op {
            Operand::Const(c) => Ok(SOp::Const(const_word(c).unwrap_or(0))),
            Operand::Local(id) => {
                if let Some(&cell) = self.analysis.alias.get(id) {
                    if self.analysis.cells[cell].slot.is_none() {
                        return Err(unsupported("a promoted cell used as a reference value"));
                    }
                }
                Ok(self.top(Var::Local(*id)))
            }
        }
    }
}

fn build_function(
    module: &IrModule,
    func: &IrFunction,
    layouts: &Layouts,
    fn_index: &HashMap<String, usize>,
) -> Result<SFunction, Vec<Diag>> {
    let analysis = analyze_function(module, func)?;

    // Skeleton blocks in IR order.
    let mut out = SFunction {
        name: func.name.clone(),
        params: Vec::new(),
        blocks: func
            .blocks
            .iter()
            .map(|b| SBlock {
                id: b.id,
                instrs: Vec::new(),
                // Skeleton terminator carrying the real CFG
                // shape for dominator/phi computation; renaming
                // overwrites it with the translated terminator.
                term: match &b.term {
                    Terminator::Goto(t) => STerm::Goto(*t),
                    Terminator::Branch {
                        then_block,
                        else_block,
                        ..
                    } => STerm::Branch {
                        cond: SOp::Const(0),
                        then_block: *then_block,
                        else_block: *else_block,
                    },
                    Terminator::Return(_) => STerm::Return(None),
                    Terminator::Trap(msg) => STerm::Trap(msg.clone()),
                },
            })
            .collect(),
        entry: func.entry,
        cell_slots: analysis
            .cells
            .iter()
            .filter_map(|c| c.slot)
            .map(|s| s + 1)
            .max()
            .unwrap_or(0),
        next_val: 0,
    };
    for _ in &func.params {
        let v = out.fresh_val();
        out.params.push(v);
    }

    // Definition blocks per variable.
    let mut def_blocks: HashMap<Var, HashSet<BlockId>> = HashMap::new();
    let mut note_def = |var: Var, block: BlockId| {
        def_blocks.entry(var).or_default().insert(block);
    };
    for &arg in &func.arg_locals {
        note_def(Var::Local(arg), func.entry);
    }
    // Map each Alloc instruction to its cell index in order.
    let mut alloc_cell: HashMap<(BlockId, usize), usize> = HashMap::new();
    {
        let mut idx = 0usize;
        for block in &func.blocks {
            for (pos, instr) in block.instrs.iter().enumerate() {
                if let InstrKind::Alloc(_) = instr.kind {
                    if instr.dest.is_some() {
                        alloc_cell.insert((block.id, pos), idx);
                        idx += 1;
                    }
                }
            }
        }
    }
    for block in &func.blocks {
        for (pos, instr) in block.instrs.iter().enumerate() {
            if let Some(dest) = instr.dest {
                note_def(Var::Local(dest), block.id);
            }
            match &instr.kind {
                InstrKind::Alloc(_) => {
                    if let Some(&cell) = alloc_cell.get(&(block.id, pos)) {
                        if analysis.cells[cell].slot.is_none() {
                            note_def(Var::Cell(cell), block.id);
                        }
                    }
                }
                InstrKind::Store {
                    place: Operand::Local(id),
                    ..
                } => {
                    if let Some(&cell) = analysis.alias.get(id) {
                        if analysis.cells[cell].slot.is_none() {
                            note_def(Var::Cell(cell), block.id);
                        }
                    }
                }
                _ => {}
            }
        }
    }

    // Dominance frontiers + iterated phi placement (Cytron).
    let idom = out.dominators();
    let preds = out.predecessors();
    let mut df: HashMap<BlockId, HashSet<BlockId>> = HashMap::new();
    for block in &func.blocks {
        let b = block.id;
        if preds[&b].len() >= 2 {
            for &p in &preds[&b] {
                let mut runner = p;
                while runner != idom[&b] {
                    df.entry(runner).or_default().insert(b);
                    runner = idom[&runner];
                }
            }
        }
    }
    let mut phi_vars: HashMap<BlockId, Vec<Var>> = HashMap::new();
    for (var, defs) in &def_blocks {
        let mut placed: HashSet<BlockId> = HashSet::new();
        let mut work: Vec<BlockId> = defs.iter().copied().collect();
        let mut in_work: HashSet<BlockId> = defs.clone();
        while let Some(x) = work.pop() {
            in_work.remove(&x);
            if let Some(frontier) = df.get(&x) {
                for &y in frontier {
                    if placed.insert(y) {
                        phi_vars.entry(y).or_default().push(*var);
                        if !defs.contains(&y) && in_work.insert(y) {
                            work.push(y);
                        }
                    }
                }
            }
        }
    }
    // Deterministic phi order.
    for vars in phi_vars.values_mut() {
        vars.sort_by_key(|v| match v {
            Var::Local(id) => (0, *id as usize),
            Var::Cell(idx) => (1, *idx),
        });
    }

    let mut builder = Builder {
        module,
        func,
        analysis: &analysis,
        layouts,
        fn_index,
        out,
        stacks: HashMap::new(),
        phi_dest: HashMap::new(),
        phi_vars,
        error: None,
    };
    // Pre-create every phi dest/instr so predecessor edge
    // filling works regardless of dominator-tree visit order.
    {
        let mut blocks: Vec<BlockId> = builder.phi_vars.keys().copied().collect();
        blocks.sort_unstable();
        for block_id in blocks {
            let vars = builder.phi_vars[&block_id].clone();
            for var in vars {
                let dest = builder.fresh();
                builder.phi_dest.insert((block_id, var), dest);
                builder.emit(block_id, Some(dest), SKind::Phi(Vec::new()));
            }
        }
    }
    // Initial stacks: params into arg locals, everything else 0.
    for (i, &arg) in func.arg_locals.iter().enumerate() {
        let v = builder.out.params.get(i).copied().unwrap_or(0);
        builder
            .stacks
            .entry(Var::Local(arg))
            .or_default()
            .push(SOp::Val(v));
    }
    // Dominator tree children.
    let mut children: HashMap<BlockId, Vec<BlockId>> = HashMap::new();
    for (b, d) in &idom {
        if b != d {
            children.entry(*d).or_default().push(*b);
        }
    }
    for list in children.values_mut() {
        list.sort_unstable();
    }
    rename_block(&mut builder, func.entry, &children, &alloc_cell);
    if let Some(err) = builder.error {
        return Err(err);
    }
    Ok(builder.out)
}

fn rename_block(
    b: &mut Builder,
    block_id: BlockId,
    children: &HashMap<BlockId, Vec<BlockId>>,
    alloc_cell: &HashMap<(BlockId, usize), usize>,
) {
    if b.error.is_some() {
        return;
    }
    let mut pushed: Vec<Var> = Vec::new();
    // Phis first.
    let vars = b.phi_vars.get(&block_id).cloned().unwrap_or_default();
    for var in vars {
        let dest = b.phi_dest[&(block_id, var)];
        b.push_var(var, SOp::Val(dest), &mut pushed);
    }
    let ir_block = b
        .func
        .blocks
        .iter()
        .find(|x| x.id == block_id)
        .expect("ir block")
        .clone();
    for (pos, instr) in ir_block.instrs.iter().enumerate() {
        if let Err(e) = translate_instr(b, block_id, pos, instr, alloc_cell, &mut pushed) {
            b.error = Some(e);
            return;
        }
    }
    // Terminator.
    let term = match &ir_block.term {
        Terminator::Goto(target) => STerm::Goto(*target),
        Terminator::Branch {
            cond,
            then_block,
            else_block,
        } => {
            let cond = b.scalar_operand(block_id, cond);
            STerm::Branch {
                cond,
                then_block: *then_block,
                else_block: *else_block,
            }
        }
        Terminator::Return(value) => {
            let value = match value {
                Some(op) => {
                    if is_ref_type(&b.func.ret) {
                        match b.value_operand(op) {
                            Ok(v) => v,
                            Err(e) => {
                                b.error = Some(e);
                                return;
                            }
                        }
                    } else if is_agg_type(&b.func.ret) {
                        b.agg_operand(block_id, op)
                    } else if b.func.ret == IrType::F64 {
                        b.float_operand(block_id, op)
                    } else {
                        b.scalar_operand(block_id, op)
                    }
                }
                None => SOp::Const(0),
            };
            STerm::Return(Some(value))
        }
        Terminator::Trap(msg) => STerm::Trap(msg.clone()),
    };
    let successors = term.successors();
    b.out.block_mut(block_id).term = term;
    // Fill phi edges of successors from current stacks.
    for succ in successors {
        let succ_vars = b.phi_vars.get(&succ).cloned().unwrap_or_default();
        for var in succ_vars {
            let incoming = b.top(var);
            if let Some(&dest) = b.phi_dest.get(&(succ, var)) {
                for instr in &mut b.out.block_mut(succ).instrs {
                    if instr.dest == Some(dest) {
                        if let SKind::Phi(edges) = &mut instr.kind {
                            if !edges.iter().any(|(p, _)| *p == block_id) {
                                edges.push((block_id, incoming));
                            }
                        }
                    }
                }
            }
        }
    }
    if let Some(kids) = children.get(&block_id) {
        for &kid in kids {
            rename_block(b, kid, children, alloc_cell);
            if b.error.is_some() {
                return;
            }
        }
    }
    for var in pushed.iter().rev() {
        if let Some(stack) = b.stacks.get_mut(var) {
            stack.pop();
        }
    }
}

/// Word to store into an aggregate slot / payload: object
/// pointer for aggregates, bits for f64, address for a
/// reference value, plain word otherwise.
fn stored_word(b: &mut Builder, block: BlockId, value: &Operand) -> Result<SOp, Vec<Diag>> {
    let ty = b.operand_ty(value);
    if is_agg_type(&ty) {
        Ok(b.agg_operand(block, value))
    } else if ty == IrType::F64 {
        Ok(b.float_operand(block, value))
    } else {
        b.value_operand(value)
    }
}

fn translate_instr(
    b: &mut Builder,
    block_id: BlockId,
    pos: usize,
    instr: &crate::ir::Instr,
    alloc_cell: &HashMap<(BlockId, usize), usize>,
    pushed: &mut Vec<Var>,
) -> Result<(), Vec<Diag>> {
    let dest_local = instr.dest;
    let set_dest = |b: &mut Builder, value: SOp, pushed: &mut Vec<Var>| {
        if let Some(dest) = dest_local {
            b.push_var(Var::Local(dest), value, pushed);
        }
    };
    match &instr.kind {
        InstrKind::Alloc(_) => {
            let cell = alloc_cell
                .get(&(block_id, pos))
                .copied()
                .ok_or_else(|| unsupported("alloc without a cell"))?;
            match b.analysis.cells[cell].slot {
                None => {
                    b.push_var(Var::Cell(cell), SOp::Const(0), pushed);
                    set_dest(b, SOp::Const(0), pushed);
                }
                Some(slot) => {
                    let dest = b.fresh();
                    b.emit(block_id, Some(dest), SKind::Lea(slot));
                    b.emit(
                        block_id,
                        None,
                        SKind::StoreSlot {
                            slot,
                            value: SOp::Const(0),
                        },
                    );
                    set_dest(b, SOp::Val(dest), pushed);
                }
            }
        }
        InstrKind::Load(place) => {
            let value = match place {
                Operand::Local(id) if b.analysis.alias.contains_key(id) => {
                    let cell = b.analysis.alias[id];
                    match b.analysis.cells[cell].slot {
                        None => b.top(Var::Cell(cell)),
                        Some(slot) => {
                            let dest = b.fresh();
                            b.emit(block_id, Some(dest), SKind::LoadSlot(slot));
                            SOp::Val(dest)
                        }
                    }
                }
                Operand::Local(id)
                    if matches!(
                        b.local_type(*id),
                        Some(
                            IrType::I64 | IrType::Bool | IrType::Char | IrType::Unit | IrType::F64
                        )
                    ) || matches!(b.local_type(*id), Some(ty) if is_agg_type(ty)) =>
                {
                    // Load of a plain word value passes through
                    // (IR deref of a non-reference is identity).
                    b.top(Var::Local(*id))
                }
                _ => {
                    let ptr = b.value_operand(place)?;
                    let dest = b.fresh();
                    b.emit(block_id, Some(dest), SKind::LoadMem(ptr));
                    SOp::Val(dest)
                }
            };
            set_dest(b, value, pushed);
        }
        InstrKind::Store {
            place,
            value,
            through_ref,
        } => {
            // Normalize the stored word to the target shape:
            // an aggregate cell holds the object pointer (not
            // a reference to it), an f64 cell holds bits.
            let target_ty = match place {
                Operand::Local(id) if b.analysis.alias.contains_key(id) => {
                    let cell = b.analysis.alias[id];
                    let cell_ty = b
                        .analysis
                        .cell_ty
                        .get(cell)
                        .cloned()
                        .unwrap_or(IrType::Unknown);
                    if *through_ref {
                        match cell_ty {
                            IrType::Ref(inner, _) => *inner,
                            other => other,
                        }
                    } else {
                        cell_ty
                    }
                }
                _ => match b.operand_ty(place) {
                    IrType::Ref(inner, _) => *inner,
                    other => other,
                },
            };
            let stored = if is_agg_type(&target_ty) {
                b.agg_operand(block_id, value)
            } else if target_ty == IrType::F64 {
                b.float_operand(block_id, value)
            } else {
                b.value_operand(value)?
            };
            match place {
                Operand::Local(id) if b.analysis.alias.contains_key(id) => {
                    let cell = b.analysis.alias[id];
                    let kind = b.analysis.cells[cell].kind;
                    match b.analysis.cells[cell].slot {
                        None => {
                            if *through_ref && kind == CellKind::Ref {
                                let ptr = b.top(Var::Cell(cell));
                                b.emit(block_id, None, SKind::StoreMem { ptr, value: stored });
                            } else {
                                b.push_var(Var::Cell(cell), stored, pushed);
                            }
                        }
                        Some(slot) => {
                            if *through_ref && kind == CellKind::Ref {
                                let ptr_dest = b.fresh();
                                b.emit(block_id, Some(ptr_dest), SKind::LoadSlot(slot));
                                b.emit(
                                    block_id,
                                    None,
                                    SKind::StoreMem {
                                        ptr: SOp::Val(ptr_dest),
                                        value: stored,
                                    },
                                );
                            } else {
                                b.emit(
                                    block_id,
                                    None,
                                    SKind::StoreSlot {
                                        slot,
                                        value: stored,
                                    },
                                );
                            }
                        }
                    }
                }
                _ => {
                    if *through_ref {
                        return Err(unsupported(
                            "store-through-reference via a computed pointer",
                        ));
                    }
                    let ptr = b.value_operand(place)?;
                    b.emit(block_id, None, SKind::StoreMem { ptr, value: stored });
                }
            }
            set_dest(b, SOp::Const(0), pushed);
        }
        InstrKind::Copy(src) => {
            let dest_is_alias = dest_local
                .map(|d| b.analysis.alias.contains_key(&d))
                .unwrap_or(false);
            if dest_is_alias {
                // Only a same-cell alias copy keeps the static
                // alias invariant.
                let dest_cell = b.analysis.alias[&dest_local.unwrap()];
                match src {
                    Operand::Local(src_id) if b.analysis.alias.get(src_id) == Some(&dest_cell) => {
                        let value = b.top(Var::Local(*src_id));
                        set_dest(b, value, pushed);
                    }
                    _ => {
                        return Err(unsupported(
                            "assignment of a computed reference to a variable slot",
                        ));
                    }
                }
            } else {
                let value = b.value_operand(src)?;
                set_dest(b, value, pushed);
            }
        }
        InstrKind::Binary { op, lhs, rhs } => {
            let lt = b.operand_ty(lhs);
            let rt = b.operand_ty(rhs);
            let is_float = lt == IrType::F64 || rt == IrType::F64;
            if is_float {
                if !matches!(
                    op.as_str(),
                    "+" | "-" | "*" | "/" | "==" | "!=" | "<" | "<=" | ">" | ">="
                ) {
                    return Err(unsupported(&format!(
                        "operator `{op}` on f64 (IR traps; C backend keeps it)"
                    )));
                }
                let lhs = b.float_operand(block_id, lhs);
                let rhs = b.float_operand(block_id, rhs);
                let dest = b.fresh();
                b.emit(
                    block_id,
                    Some(dest),
                    SKind::FBinary {
                        op: static_op(op),
                        lhs,
                        rhs,
                    },
                );
                set_dest(b, SOp::Val(dest), pushed);
            } else {
                // Aggregates compare/arith as IR as_int: 0.
                let lhs = b.int_operand(block_id, lhs);
                let rhs = b.int_operand(block_id, rhs);
                let dest = b.fresh();
                b.emit(
                    block_id,
                    Some(dest),
                    SKind::Binary {
                        op: static_op(op),
                        lhs,
                        rhs,
                    },
                );
                set_dest(b, SOp::Val(dest), pushed);
            }
        }
        InstrKind::Unary { op, arg } => {
            let arg_ty = b.operand_ty(arg);
            if op == "-" && arg_ty == IrType::F64 {
                let arg = b.float_operand(block_id, arg);
                let dest = b.fresh();
                b.emit(block_id, Some(dest), SKind::FUnary { op: "-", arg });
                set_dest(b, SOp::Val(dest), pushed);
            } else if op != "-" && (arg_ty == IrType::F64 || is_agg_type(&arg_ty)) {
                // truthy() is false for floats/aggregates.
                set_dest(b, SOp::Const(i64::from(op == "!")), pushed);
            } else {
                let arg = b.scalar_operand(block_id, arg);
                let dest = b.fresh();
                let kind = match op.as_str() {
                    "-" => SKind::Unary { op: "-", arg },
                    "!" => SKind::Unary { op: "!", arg },
                    _ => SKind::CastBool(arg),
                };
                b.emit(block_id, Some(dest), kind);
                set_dest(b, SOp::Val(dest), pushed);
            }
        }
        InstrKind::Cast { ty, arg } => {
            let arg_ty = b.operand_ty(arg);
            let value = match ty {
                IrType::F64 => b.float_operand(block_id, arg),
                IrType::Bool => {
                    if arg_ty == IrType::F64 {
                        let arg = b.float_operand(block_id, arg);
                        let dest = b.fresh();
                        b.emit(block_id, Some(dest), SKind::CastBoolF64(arg));
                        SOp::Val(dest)
                    } else if is_agg_type(&arg_ty) {
                        SOp::Const(0)
                    } else {
                        let arg = b.scalar_operand(block_id, arg);
                        let dest = b.fresh();
                        b.emit(block_id, Some(dest), SKind::CastBool(arg));
                        SOp::Val(dest)
                    }
                }
                IrType::Char => {
                    if arg_ty == IrType::F64 || is_agg_type(&arg_ty) {
                        // IR as_int of float/aggregate is 0.
                        SOp::Const(0)
                    } else {
                        let arg = b.scalar_operand(block_id, arg);
                        let dest = b.fresh();
                        b.emit(block_id, Some(dest), SKind::CastChar(arg));
                        SOp::Val(dest)
                    }
                }
                _ => {
                    if arg_ty == IrType::F64 {
                        let arg = b.float_operand(block_id, arg);
                        let dest = b.fresh();
                        b.emit(block_id, Some(dest), SKind::CastF64I64(arg));
                        SOp::Val(dest)
                    } else {
                        b.int_operand(block_id, arg)
                    }
                }
            };
            set_dest(b, value, pushed);
        }
        InstrKind::CallDirect { func: name, args } => {
            let callee = b
                .module
                .function(name)
                .ok_or_else(|| unsupported("call to unknown function"))?;
            let mut sargs = Vec::new();
            for (arg, (_, ty)) in args.iter().zip(callee.params.iter()) {
                if is_ref_type(ty) || matches!(ty, IrType::Unknown) {
                    sargs.push(b.value_operand(arg)?);
                } else if is_agg_type(ty) {
                    sargs.push(b.agg_operand(block_id, arg));
                } else if *ty == IrType::F64 {
                    sargs.push(b.float_operand(block_id, arg));
                } else {
                    sargs.push(b.scalar_operand(block_id, arg));
                }
            }
            let func_idx = b.fn_index[name];
            let dest = b.fresh();
            b.emit(
                block_id,
                Some(dest),
                SKind::Call {
                    func: func_idx,
                    args: sargs,
                    tail: false,
                },
            );
            set_dest(b, SOp::Val(dest), pushed);
        }
        InstrKind::CallMethod {
            name,
            recv_place,
            recv,
            args,
        } => {
            let mangled = b
                .analysis
                .method_callees
                .get(&(block_id, pos))
                .cloned()
                .ok_or_else(|| {
                    unsupported(&format!("method `{name}` with unresolvable receiver type"))
                })?;
            let callee = b
                .module
                .function(&mangled)
                .ok_or_else(|| unsupported("method callee missing"))?
                .clone();
            let mut sargs = Vec::new();
            let skip = match callee.receiver {
                crate::ir::ReceiverKind::Ref => {
                    sargs.push(b.value_operand(recv_place)?);
                    1
                }
                crate::ir::ReceiverKind::Value => {
                    let recv_ty = b.operand_ty(recv);
                    if is_agg_type(&recv_ty)
                        || matches!(&recv_ty, IrType::Ref(inner, _) if is_agg_type(inner))
                    {
                        sargs.push(b.agg_operand(block_id, recv));
                    } else {
                        sargs.push(b.scalar_operand(block_id, recv));
                    }
                    1
                }
                crate::ir::ReceiverKind::None => 0,
            };
            for (arg, (_, ty)) in args.iter().zip(callee.params.iter().skip(skip)) {
                if is_ref_type(ty) || matches!(ty, IrType::Unknown) {
                    sargs.push(b.value_operand(arg)?);
                } else if is_agg_type(ty) {
                    sargs.push(b.agg_operand(block_id, arg));
                } else if *ty == IrType::F64 {
                    sargs.push(b.float_operand(block_id, arg));
                } else {
                    sargs.push(b.scalar_operand(block_id, arg));
                }
            }
            let func_idx = b.fn_index[&mangled];
            let dest = b.fresh();
            b.emit(
                block_id,
                Some(dest),
                SKind::Call {
                    func: func_idx,
                    args: sargs,
                    tail: false,
                },
            );
            set_dest(b, SOp::Val(dest), pushed);
        }
        InstrKind::MakeStruct { name, fields } => {
            let struct_id = b
                .layouts
                .struct_ids
                .get(name)
                .copied()
                .ok_or_else(|| unsupported("struct without layout"))?;
            let decl_fields = b.layouts.structs[struct_id].1.clone();
            let obj = b.fresh();
            b.emit(
                block_id,
                Some(obj),
                SKind::AllocAgg(decl_fields.len() as u32 + 1),
            );
            b.emit(
                block_id,
                None,
                SKind::StoreMemOff {
                    ptr: SOp::Val(obj),
                    offset: 0,
                    value: SOp::Const(TAG_STRUCT | struct_id as i64),
                },
            );
            for (field, value) in fields {
                let offset = decl_fields
                    .iter()
                    .position(|n| n == field)
                    .ok_or_else(|| unsupported("struct field not in layout"))?
                    as u32
                    + 1;
                let stored = stored_word(b, block_id, value)?;
                b.emit(
                    block_id,
                    None,
                    SKind::StoreMemOff {
                        ptr: SOp::Val(obj),
                        offset,
                        value: stored,
                    },
                );
            }
            set_dest(b, SOp::Val(obj), pushed);
        }
        InstrKind::MakeEnum {
            variant, payload, ..
        } => {
            let obj = b.fresh();
            b.emit(block_id, Some(obj), SKind::AllocAgg(2));
            b.emit(
                block_id,
                None,
                SKind::StoreMemOff {
                    ptr: SOp::Val(obj),
                    offset: 0,
                    value: SOp::Const(b.layouts.enum_header(variant)),
                },
            );
            if let Some(value) = payload {
                let stored = stored_word(b, block_id, value)?;
                b.emit(
                    block_id,
                    None,
                    SKind::StoreMemOff {
                        ptr: SOp::Val(obj),
                        offset: 1,
                        value: stored,
                    },
                );
            }
            set_dest(b, SOp::Val(obj), pushed);
        }
        InstrKind::MakeArray(elems) | InstrKind::MakeTuple(elems) => {
            let is_tuple = matches!(instr.kind, InstrKind::MakeTuple(_));
            let obj = b.fresh();
            b.emit(block_id, Some(obj), SKind::AllocAgg(elems.len() as u32 + 1));
            let tag = if is_tuple { TAG_TUPLE } else { TAG_ARRAY };
            b.emit(
                block_id,
                None,
                SKind::StoreMemOff {
                    ptr: SOp::Val(obj),
                    offset: 0,
                    value: SOp::Const(tag | elems.len() as i64),
                },
            );
            for (i, value) in elems.iter().enumerate() {
                let stored = stored_word(b, block_id, value)?;
                b.emit(
                    block_id,
                    None,
                    SKind::StoreMemOff {
                        ptr: SOp::Val(obj),
                        offset: i as u32 + 1,
                        value: stored,
                    },
                );
            }
            set_dest(b, SOp::Val(obj), pushed);
        }
        InstrKind::ArrayRepeat { value, count } => {
            let stored = stored_word(b, block_id, value)?;
            let dest = b.fresh();
            b.emit(
                block_id,
                Some(dest),
                SKind::RtCall {
                    name: "array_repeat",
                    args: vec![stored, SOp::Const(*count)],
                },
            );
            set_dest(b, SOp::Val(dest), pushed);
        }
        InstrKind::MakeRange {
            start,
            end,
            inclusive,
        } => {
            let start = b.int_operand(block_id, start);
            let end = b.int_operand(block_id, end);
            let dest = b.fresh();
            b.emit(
                block_id,
                Some(dest),
                SKind::RtCall {
                    name: "range",
                    args: vec![start, end, SOp::Const(i64::from(*inclusive))],
                },
            );
            set_dest(b, SOp::Val(dest), pushed);
        }
        InstrKind::FieldRef { base, field } => {
            let base_word = b.agg_operand(block_id, base);
            let dest = b.fresh();
            if let Ok(index) = field.parse::<usize>() {
                // Tuple lane: IR materialises a fresh cell.
                b.emit(
                    block_id,
                    Some(dest),
                    SKind::RtCall {
                        name: "tuple_field",
                        args: vec![base_word, SOp::Const(index as i64)],
                    },
                );
            } else {
                let base_ty = b.operand_ty(base);
                let inner = match &base_ty {
                    IrType::Ref(inner, _) => (**inner).clone(),
                    other => other.clone(),
                };
                let known_offset = match &inner {
                    IrType::Named(name) => b.layouts.struct_ids.get(name).and_then(|&id| {
                        b.layouts.structs[id]
                            .1
                            .iter()
                            .position(|n| n == field)
                            .map(|p| p as u32 + 1)
                    }),
                    _ => None,
                };
                match known_offset {
                    Some(offset) => b.emit(
                        block_id,
                        Some(dest),
                        SKind::PtrOff {
                            ptr: base_word,
                            offset,
                        },
                    ),
                    None => {
                        let field_id = b.layouts.field_ids.get(field).copied().unwrap_or(-1);
                        b.emit(
                            block_id,
                            Some(dest),
                            SKind::RtCall {
                                name: "field_ref",
                                args: vec![base_word, SOp::Const(field_id)],
                            },
                        );
                    }
                }
            }
            set_dest(b, SOp::Val(dest), pushed);
        }
        InstrKind::IndexRef { base, index } => {
            let base_word = b.agg_operand(block_id, base);
            let index = b.int_operand(block_id, index);
            let dest = b.fresh();
            b.emit(
                block_id,
                Some(dest),
                SKind::IndexPtr {
                    base: base_word,
                    index,
                },
            );
            set_dest(b, SOp::Val(dest), pushed);
        }
        InstrKind::IndexValue { base, index } => {
            let base_word = b.agg_operand(block_id, base);
            let index = b.int_operand(block_id, index);
            let ptr = b.fresh();
            b.emit(
                block_id,
                Some(ptr),
                SKind::IndexPtr {
                    base: base_word,
                    index,
                },
            );
            let dest = b.fresh();
            b.emit(block_id, Some(dest), SKind::LoadMem(SOp::Val(ptr)));
            set_dest(b, SOp::Val(dest), pushed);
        }
        InstrKind::Len(value) => {
            let word = b.agg_operand(block_id, value);
            let dest = b.fresh();
            b.emit(block_id, Some(dest), SKind::AggLen(word));
            set_dest(b, SOp::Val(dest), pushed);
        }
        InstrKind::SnapshotArray(value) => {
            let word = b.agg_operand(block_id, value);
            let dest = b.fresh();
            b.emit(
                block_id,
                Some(dest),
                SKind::RtCall {
                    name: "snapshot",
                    args: vec![word],
                },
            );
            set_dest(b, SOp::Val(dest), pushed);
        }
        InstrKind::IsEnum(value) => {
            let word = b.agg_operand(block_id, value);
            let dest = b.fresh();
            b.emit(block_id, Some(dest), SKind::IsEnum(word));
            set_dest(b, SOp::Val(dest), pushed);
        }
        InstrKind::IsVariant { value, variant } => {
            let word = b.agg_operand(block_id, value);
            let dest = b.fresh();
            b.emit(
                block_id,
                Some(dest),
                SKind::IsVariant {
                    value: word,
                    header: b.layouts.enum_header(variant),
                },
            );
            set_dest(b, SOp::Val(dest), pushed);
        }
        InstrKind::EnumPayload(value) => {
            let word = b.agg_operand(block_id, value);
            let dest = b.fresh();
            b.emit(block_id, Some(dest), SKind::EnumPayload(word));
            set_dest(b, SOp::Val(dest), pushed);
        }
        InstrKind::TupleElem { value, index } => {
            let word = b.agg_operand(block_id, value);
            let dest = b.fresh();
            b.emit(
                block_id,
                Some(dest),
                SKind::TupleElem {
                    value: word,
                    index: *index as u32,
                },
            );
            set_dest(b, SOp::Val(dest), pushed);
        }
        InstrKind::NormalizeTry(value) => {
            // Variant-name tags make the IR enum rename a
            // no-op in this representation.
            let word = b.agg_operand(block_id, value);
            set_dest(b, word, pushed);
        }
        InstrKind::CallBuiltin { name, args } => {
            let value = translate_builtin(b, block_id, name, args)?;
            set_dest(b, value, pushed);
        }
        other => {
            return Err(unsupported(&format!(
                "instruction {}",
                instr_kind_name(other)
            )));
        }
    }
    Ok(())
}

fn static_op(op: &str) -> &'static str {
    match op {
        "+" => "+",
        "-" => "-",
        "*" => "*",
        "/" => "/",
        "%" => "%",
        "&" => "&",
        "|" => "|",
        "^" => "^",
        "<<" => "<<",
        ">>" => ">>",
        "==" => "==",
        "!=" => "!=",
        "<" => "<",
        "<=" => "<=",
        ">" => ">",
        _ => ">=",
    }
}

/// Build an Option object: `bad != 0` selects None, else
/// Some(payload).
fn make_option(b: &mut Builder, block: BlockId, bad: SOp, payload: SOp) -> SOp {
    let obj = b.fresh();
    b.emit(block, Some(obj), SKind::AllocAgg(2));
    let header = b.fresh();
    b.emit(
        block,
        Some(header),
        SKind::Select {
            cond: bad,
            then: SOp::Const(b.layouts.enum_header("None")),
            els: SOp::Const(b.layouts.enum_header("Some")),
        },
    );
    b.emit(
        block,
        None,
        SKind::StoreMemOff {
            ptr: SOp::Val(obj),
            offset: 0,
            value: SOp::Val(header),
        },
    );
    let stored = b.fresh();
    b.emit(
        block,
        Some(stored),
        SKind::Select {
            cond: bad,
            then: SOp::Const(0),
            els: payload,
        },
    );
    b.emit(
        block,
        None,
        SKind::StoreMemOff {
            ptr: SOp::Val(obj),
            offset: 1,
            value: SOp::Val(stored),
        },
    );
    SOp::Val(obj)
}

fn translate_builtin(
    b: &mut Builder,
    block_id: BlockId,
    name: &str,
    args: &[Operand],
) -> Result<SOp, Vec<Diag>> {
    let arg = |b: &mut Builder, i: usize| -> SOp {
        match args.get(i) {
            Some(op) => b.scalar_operand(block_id, op),
            None => SOp::Const(0),
        }
    };
    let emit_builtin = |b: &mut Builder, name: &'static str, sargs: Vec<SOp>| -> SOp {
        let dest = b.fresh();
        b.emit(block_id, Some(dest), SKind::Builtin { name, args: sargs });
        SOp::Val(dest)
    };
    Ok(match name {
        "print" | "eprint" | "println" | "eprintln"
            if matches!(args.first(), Some(Operand::Const(IrConst::Str(_)))) =>
        {
            let text = match &args[0] {
                Operand::Const(IrConst::Str(text)) => text.clone(),
                _ => unreachable!(),
            };
            let newline = name.starts_with("println") || name == "eprintln";
            let stderr = name.starts_with('e');
            let dest = b.fresh();
            b.emit(
                block_id,
                Some(dest),
                SKind::PrintStr {
                    text,
                    newline,
                    stderr,
                },
            );
            SOp::Val(dest)
        }
        "print" | "eprint" | "println" | "eprintln" | "print_i64" | "println_i64"
        | "eprint_i64" | "eprintln_i64" | "print_bool" | "println_bool" | "print_f64"
        | "println_f64" => {
            // The whole print family displays by value type
            // in the IR (display()), so dispatch on the
            // inferred argument type, not the builtin name.
            let newline = name.contains("println");
            let stderr = name.starts_with('e');
            let arg_ty = args
                .first()
                .map(|op| b.operand_ty(op))
                .unwrap_or(IrType::Unit);
            if is_agg_type(&arg_ty) {
                return Err(unsupported("printing an aggregate value"));
            }
            let mapped: &'static str = match (arg_ty, newline, stderr) {
                (IrType::Bool, false, false) => "print_bool",
                (IrType::Bool, true, false) => "println_bool",
                (IrType::Bool, false, true) => "eprint_bool",
                (IrType::Bool, true, true) => "eprintln_bool",
                (IrType::F64, false, false) => "print_f64",
                (IrType::F64, true, false) => "println_f64",
                (IrType::F64, false, true) => "eprint_f64",
                (IrType::F64, true, true) => "eprintln_f64",
                (IrType::Char, false, false) => "print_char",
                (IrType::Char, true, false) => "println_char",
                (IrType::Char, false, true) => "eprint_char",
                (IrType::Char, true, true) => "eprintln_char",
                (_, false, false) => "print_i64",
                (_, true, false) => "println_i64",
                (_, false, true) => "eprint_i64",
                (_, true, true) => "eprintln_i64",
            };
            let a = match args.first() {
                Some(op) if mapped.contains("f64") => b.float_operand(block_id, op),
                _ => arg(b, 0),
            };
            emit_builtin(b, mapped, vec![a])
        }
        "panic" => {
            let a = arg(b, 0);
            emit_builtin(b, "panic", vec![a])
        }
        "wrapping_add" | "wrapping_sub" | "wrapping_mul" | "wrapping_shl" | "wrapping_shr" => {
            let lhs = arg(b, 0);
            let rhs = arg(b, 1);
            let op = match name {
                "wrapping_add" => "w+",
                "wrapping_sub" => "w-",
                "wrapping_mul" => "w*",
                "wrapping_shl" => "w<<",
                _ => "w>>",
            };
            let dest = b.fresh();
            b.emit(block_id, Some(dest), SKind::Binary { op, lhs, rhs });
            SOp::Val(dest)
        }
        "wrapping_neg" => {
            let a = arg(b, 0);
            let dest = b.fresh();
            b.emit(block_id, Some(dest), SKind::Unary { op: "w-", arg: a });
            SOp::Val(dest)
        }
        "char_code" => arg(b, 0),
        "char_of" => {
            let a = arg(b, 0);
            let dest = b.fresh();
            b.emit(block_id, Some(dest), SKind::CastChar(a));
            SOp::Val(dest)
        }
        "char_from_code" => {
            // Option<char>: None on an invalid codepoint.
            let code = arg(b, 0);
            let neg = b.fresh();
            b.emit(
                block_id,
                Some(neg),
                SKind::Binary {
                    op: "<",
                    lhs: code,
                    rhs: SOp::Const(0),
                },
            );
            let big = b.fresh();
            b.emit(
                block_id,
                Some(big),
                SKind::Binary {
                    op: ">",
                    lhs: code,
                    rhs: SOp::Const(0x10FFFF),
                },
            );
            let flag_dest = b.fresh();
            b.emit(
                block_id,
                Some(flag_dest),
                SKind::Binary {
                    op: "|",
                    lhs: SOp::Val(neg),
                    rhs: SOp::Val(big),
                },
            );
            let flag = SOp::Val(flag_dest);
            // Surrogate range D800..DFFF.
            let shifted = b.fresh();
            b.emit(
                block_id,
                Some(shifted),
                SKind::Binary {
                    op: "w-",
                    lhs: code,
                    rhs: SOp::Const(0xD800),
                },
            );
            let in_surrogate = b.fresh();
            b.emit(
                block_id,
                Some(in_surrogate),
                SKind::Binary {
                    op: "<=",
                    lhs: SOp::Val(shifted),
                    rhs: SOp::Const(0x7FF),
                },
            );
            // Negative shifted values also satisfy <=; the
            // code < 0xD800 case must not count. Combine with
            // code >= 0xD800 via a second comparison and &.
            let ge = b.fresh();
            b.emit(
                block_id,
                Some(ge),
                SKind::Binary {
                    op: ">=",
                    lhs: code,
                    rhs: SOp::Const(0xD800),
                },
            );
            let surrogate = b.fresh();
            b.emit(
                block_id,
                Some(surrogate),
                SKind::Binary {
                    op: "&",
                    lhs: SOp::Val(in_surrogate),
                    rhs: SOp::Val(ge),
                },
            );
            let invalid = b.fresh();
            b.emit(
                block_id,
                Some(invalid),
                SKind::Binary {
                    op: "|",
                    lhs: flag,
                    rhs: SOp::Val(surrogate),
                },
            );
            make_option(b, block_id, SOp::Val(invalid), code)
        }
        "checked_add" | "checked_sub" | "checked_mul" => {
            let lhs = arg(b, 0);
            let rhs = arg(b, 1);
            let (checked_op, wrapping_op) = match name {
                "checked_add" => ("+", "w+"),
                "checked_sub" => ("-", "w-"),
                _ => ("*", "w*"),
            };
            let flag = b.fresh();
            b.emit(
                block_id,
                Some(flag),
                SKind::OverflowCheck {
                    op: checked_op,
                    lhs,
                    rhs,
                },
            );
            let result = b.fresh();
            b.emit(
                block_id,
                Some(result),
                SKind::Binary {
                    op: wrapping_op,
                    lhs,
                    rhs,
                },
            );
            make_option(b, block_id, SOp::Val(flag), SOp::Val(result))
        }
        "f64_bits" => match args.first() {
            Some(op) => b.float_operand(block_id, op),
            None => SOp::Const(0),
        },
        "bits_f64" => arg(b, 0),
        "math_abs" | "math_floor" | "math_ceil" | "math_sqrt" => {
            let a = match args.first() {
                Some(op) => b.float_operand(block_id, op),
                None => SOp::Const(0),
            };
            let op = match name {
                "math_abs" => "abs",
                "math_floor" => "floor",
                "math_ceil" => "ceil",
                _ => "sqrt",
            };
            let dest = b.fresh();
            b.emit(block_id, Some(dest), SKind::FUnary { op, arg: a });
            SOp::Val(dest)
        }
        "math_nan" => SOp::Const(f64::NAN.to_bits() as i64),
        "math_pi" => SOp::Const(std::f64::consts::PI.to_bits() as i64),
        "math_e" => SOp::Const(std::f64::consts::E.to_bits() as i64),
        "argc" | "forget" => SOp::Const(0),
        other => return Err(unsupported(&format!("builtin `{other}`"))),
    })
}

// ---------------------------------------------------------------------
// Optimization passes (own, no LLVM): constant folding and
// propagation, algebraic simplification, GVN, DCE, branch
// folding, block merging, LICM, single-block inlining, tail
// calls. Every pass preserves trap semantics: an instruction
// that can trap is never deleted or hoisted unless the pass
// proves it cannot trap on the path where it now executes.
// ---------------------------------------------------------------------

fn resolve(op: SOp, subst: &HashMap<ValId, SOp>) -> SOp {
    let mut cur = op;
    let mut guard = 0;
    while let SOp::Val(v) = cur {
        match subst.get(&v) {
            Some(&next) if next != cur => {
                cur = next;
                guard += 1;
                if guard > 10000 {
                    break;
                }
            }
            _ => break,
        }
    }
    cur
}

fn apply_subst(f: &mut SFunction, subst: &HashMap<ValId, SOp>) {
    if subst.is_empty() {
        return;
    }
    for block in &mut f.blocks {
        for instr in &mut block.instrs {
            for op in instr.kind.operands_mut() {
                *op = resolve(*op, subst);
            }
        }
        match &mut block.term {
            STerm::Branch { cond, .. } => *cond = resolve(*cond, subst),
            STerm::Return(Some(v)) => *v = resolve(*v, subst),
            _ => {}
        }
    }
}

/// Evaluate a binary op on constants. `None` means it would
/// trap (or is not foldable); the instruction stays so the
/// trap still happens at runtime on the same path.
fn eval_binary(op: &str, a: i64, b: i64) -> Option<i64> {
    Some(match op {
        "+" => a.checked_add(b)?,
        "-" => a.checked_sub(b)?,
        "*" => a.checked_mul(b)?,
        "/" => {
            if b == 0 {
                return None;
            }
            a.checked_div(b)?
        }
        "%" => {
            if b == 0 {
                return None;
            }
            a.checked_rem(b)?
        }
        "&" => a & b,
        "|" => a | b,
        "^" => a ^ b,
        "<<" => {
            if !(0..64).contains(&b) {
                return None;
            }
            a << b
        }
        ">>" => {
            if !(0..64).contains(&b) {
                return None;
            }
            a >> b
        }
        "==" => (a == b) as i64,
        "!=" => (a != b) as i64,
        "<" => (a < b) as i64,
        "<=" => (a <= b) as i64,
        ">" => (a > b) as i64,
        ">=" => (a >= b) as i64,
        "w+" | "s+" => a.wrapping_add(b),
        "w-" | "s-" => a.wrapping_sub(b),
        "w*" | "s*" => a.wrapping_mul(b),
        "mulhi" => ((a as i128 * b as i128) >> 64) as i64,
        "lshr" => {
            if !(0..64).contains(&b) {
                return None;
            }
            ((a as u64) >> b) as i64
        }
        "w<<" => a.wrapping_shl((b & 63) as u32),
        "w>>" => a.wrapping_shr((b & 63) as u32),
        _ => return None,
    })
}

fn simplify_binary(op: &str, lhs: SOp, rhs: SOp) -> Option<SOp> {
    if let (SOp::Const(a), SOp::Const(b)) = (lhs, rhs) {
        return eval_binary(op, a, b).map(SOp::Const);
    }
    let is_const = |op: SOp, v: i64| op == SOp::Const(v);
    // Identities that cannot trap and do not change the value.
    match op {
        "+" | "w+" | "s+" => {
            if is_const(rhs, 0) {
                return Some(lhs);
            }
            if is_const(lhs, 0) {
                return Some(rhs);
            }
        }
        "-" | "w-" | "s-" => {
            if is_const(rhs, 0) {
                return Some(lhs);
            }
            if lhs == rhs {
                return Some(SOp::Const(0));
            }
        }
        "*" | "w*" | "s*" => {
            if is_const(rhs, 1) {
                return Some(lhs);
            }
            if is_const(lhs, 1) {
                return Some(rhs);
            }
            if is_const(rhs, 0) || is_const(lhs, 0) {
                return Some(SOp::Const(0));
            }
        }
        "/" => {
            if is_const(rhs, 1) {
                return Some(lhs);
            }
            if is_const(lhs, 0) {
                // 0 / x traps when x == 0; only fold for a
                // nonzero constant divisor (handled above).
                return None;
            }
        }
        "%" => {
            if is_const(rhs, 1) || is_const(rhs, -1) {
                return Some(SOp::Const(0));
            }
        }
        "&" => {
            if is_const(rhs, 0) || is_const(lhs, 0) {
                return Some(SOp::Const(0));
            }
            if is_const(rhs, -1) {
                return Some(lhs);
            }
            if is_const(lhs, -1) {
                return Some(rhs);
            }
            if lhs == rhs {
                return Some(lhs);
            }
        }
        "|" => {
            if is_const(rhs, 0) {
                return Some(lhs);
            }
            if is_const(lhs, 0) {
                return Some(rhs);
            }
            if is_const(rhs, -1) || is_const(lhs, -1) {
                return Some(SOp::Const(-1));
            }
            if lhs == rhs {
                return Some(lhs);
            }
        }
        "^" => {
            if is_const(rhs, 0) {
                return Some(lhs);
            }
            if is_const(lhs, 0) {
                return Some(rhs);
            }
            if lhs == rhs {
                return Some(SOp::Const(0));
            }
        }
        "<<" | ">>" => {
            if is_const(rhs, 0) {
                return Some(lhs);
            }
            if is_const(lhs, 0) {
                // 0 << x still traps for x outside 0..64.
                if matches!(rhs, SOp::Const(c) if (0..64).contains(&c)) {
                    return Some(SOp::Const(0));
                }
                return None;
            }
        }
        "w<<" | "w>>" => {
            if is_const(rhs, 0) {
                return Some(lhs);
            }
            if is_const(lhs, 0) {
                return Some(SOp::Const(0));
            }
        }
        "==" | "<=" | ">=" if lhs == rhs => return Some(SOp::Const(1)),
        "!=" | "<" | ">" if lhs == rhs => return Some(SOp::Const(0)),
        _ => {}
    }
    None
}

/// One simplification sweep; returns true if anything changed.
/// `x % 2^k == 0` is `x & (2^k - 1) == 0` (also for
/// negative x: the remainder is 0 exactly when the low
/// bits are). The strength-reduced modulo sequence is
/// several instructions; the mask is one. Rewrite the
/// comparison's operand to a fresh mask instruction.
fn rewrite_mod_pow2_cmp(f: &mut SFunction) -> bool {
    let defs: HashMap<ValId, SKind> = f
        .blocks
        .iter()
        .flat_map(|b| b.instrs.iter())
        .filter_map(|i| i.dest.map(|d| (d, i.kind.clone())))
        .collect();
    let mut rewrites: Vec<(BlockId, usize, SOp, i64)> = Vec::new();
    for block in &f.blocks {
        for (pos, instr) in block.instrs.iter().enumerate() {
            let SKind::Binary { op, lhs, rhs } = &instr.kind else {
                continue;
            };
            if !matches!(*op, "==" | "!=") || *rhs != SOp::Const(0) {
                continue;
            }
            let SOp::Val(v) = lhs else { continue };
            let Some(SKind::Binary {
                op: "%",
                lhs: mod_lhs,
                rhs: SOp::Const(d),
            }) = defs.get(v)
            else {
                continue;
            };
            if *d > 1 && (*d & (*d - 1)) == 0 {
                rewrites.push((block.id, pos, *mod_lhs, d - 1));
            }
        }
    }
    if rewrites.is_empty() {
        return false;
    }
    for (bid, pos, mod_lhs, mask) in rewrites.into_iter().rev() {
        let fresh = f.fresh_val();
        let block = f.block_mut(bid);
        if let SKind::Binary { lhs, .. } = &mut block.instrs[pos].kind {
            *lhs = SOp::Val(fresh);
        }
        block.instrs.insert(
            pos,
            SInstr {
                dest: Some(fresh),
                kind: SKind::Binary {
                    op: "&",
                    lhs: mod_lhs,
                    rhs: SOp::Const(mask),
                },
            },
        );
    }
    true
}

fn simplify(f: &mut SFunction) -> bool {
    let rewritten = rewrite_mod_pow2_cmp(f);
    let mut subst: HashMap<ValId, SOp> = HashMap::new();
    for block in &f.blocks {
        for instr in &block.instrs {
            let Some(dest) = instr.dest else { continue };
            let replacement = match &instr.kind {
                SKind::Copy(a) => match resolve(*a, &subst) {
                    // A big constant materialized in a value is
                    // kept so LICM/allocator can hoist it into a
                    // register instead of rematerializing per use.
                    SOp::Const(c) if i32::try_from(c).is_err() => None,
                    other => Some(other),
                },
                SKind::Binary { op, lhs, rhs } => {
                    simplify_binary(op, resolve(*lhs, &subst), resolve(*rhs, &subst))
                }
                SKind::Unary { op, arg } => {
                    let arg = resolve(*arg, &subst);
                    match (*op, arg) {
                        ("-", SOp::Const(c)) => c.checked_neg().map(SOp::Const),
                        ("w-", SOp::Const(c)) => Some(SOp::Const(c.wrapping_neg())),
                        ("!", SOp::Const(c)) => Some(SOp::Const(if c == 0 { 1 } else { 0 })),
                        _ => None,
                    }
                }
                SKind::CastBool(a) => match resolve(*a, &subst) {
                    SOp::Const(c) => Some(SOp::Const(if c != 0 { 1 } else { 0 })),
                    _ => None,
                },
                SKind::Select { cond, then, els } => {
                    let cond = resolve(*cond, &subst);
                    let then = resolve(*then, &subst);
                    let els = resolve(*els, &subst);
                    match cond {
                        SOp::Const(0) => Some(els),
                        SOp::Const(_) => Some(then),
                        _ if then == els => Some(then),
                        _ => None,
                    }
                }
                SKind::OverflowCheck { op, lhs, rhs } => {
                    match (resolve(*lhs, &subst), resolve(*rhs, &subst)) {
                        (SOp::Const(a), SOp::Const(b)) => {
                            let overflows = match *op {
                                "+" => a.checked_add(b).is_none(),
                                "-" => a.checked_sub(b).is_none(),
                                "*" => a.checked_mul(b).is_none(),
                                _ => a.checked_neg().is_none(),
                            };
                            Some(SOp::Const(i64::from(overflows)))
                        }
                        _ => None,
                    }
                }
                SKind::FBinary { op, lhs, rhs } => {
                    match (resolve(*lhs, &subst), resolve(*rhs, &subst)) {
                        (SOp::Const(a), SOp::Const(b)) => {
                            let (a, b) = (f64::from_bits(a as u64), f64::from_bits(b as u64));
                            let value = match *op {
                                "+" => Some((a + b).to_bits() as i64),
                                "-" => Some((a - b).to_bits() as i64),
                                "*" => Some((a * b).to_bits() as i64),
                                "/" => Some((a / b).to_bits() as i64),
                                "==" => Some(i64::from(a == b)),
                                "!=" => Some(i64::from(a != b)),
                                "<" => Some(i64::from(a < b)),
                                "<=" => Some(i64::from(a <= b)),
                                // IR compare: NaN is "greater".
                                ">" => Some(i64::from(a > b || a.is_nan() || b.is_nan())),
                                ">=" => Some(i64::from(a >= b || a.is_nan() || b.is_nan())),
                                _ => None,
                            };
                            value.map(SOp::Const)
                        }
                        _ => None,
                    }
                }
                SKind::FUnary { op, arg } => match resolve(*arg, &subst) {
                    SOp::Const(c) => {
                        let a = f64::from_bits(c as u64);
                        let value = match *op {
                            "-" => -a,
                            "abs" => a.abs(),
                            "sqrt" => a.sqrt(),
                            "floor" => a.floor(),
                            "ceil" => a.ceil(),
                            _ => a,
                        };
                        Some(SOp::Const(value.to_bits() as i64))
                    }
                    _ => None,
                },
                SKind::CastI64F64(a) => match resolve(*a, &subst) {
                    SOp::Const(c) => Some(SOp::Const((c as f64).to_bits() as i64)),
                    _ => None,
                },
                SKind::CastF64I64(a) => match resolve(*a, &subst) {
                    SOp::Const(c) => {
                        let v = f64::from_bits(c as u64);
                        let value = if v.is_nan() {
                            0
                        } else if v >= i64::MAX as f64 {
                            i64::MAX
                        } else if v <= i64::MIN as f64 {
                            i64::MIN
                        } else {
                            v as i64
                        };
                        Some(SOp::Const(value))
                    }
                    _ => None,
                },
                SKind::CastBoolF64(a) => match resolve(*a, &subst) {
                    SOp::Const(c) => {
                        let v = f64::from_bits(c as u64);
                        Some(SOp::Const(i64::from(v != 0.0)))
                    }
                    _ => None,
                },
                SKind::Phi(edges) => {
                    let mut value: Option<SOp> = None;
                    let mut same = true;
                    for (_, incoming) in edges {
                        let incoming = resolve(*incoming, &subst);
                        if incoming == SOp::Val(dest) {
                            continue;
                        }
                        match value {
                            None => value = Some(incoming),
                            Some(v) if v != incoming => {
                                same = false;
                                break;
                            }
                            _ => {}
                        }
                    }
                    if same {
                        value
                    } else {
                        None
                    }
                }
                _ => None,
            };
            if let Some(replacement) = replacement {
                if replacement != SOp::Val(dest) {
                    subst.insert(dest, replacement);
                }
            }
        }
    }
    let changed = !subst.is_empty() || rewritten;
    apply_subst(f, &subst);
    changed
}

/// Dominator-scoped global value numbering for pure ops.
fn gvn(f: &mut SFunction) -> bool {
    let idom = f.dominators();
    let mut children: HashMap<BlockId, Vec<BlockId>> = HashMap::new();
    for (b, d) in &idom {
        if b != d {
            children.entry(*d).or_default().push(*b);
        }
    }
    fn key(kind: &SKind) -> Option<String> {
        match kind {
            SKind::Binary { op, lhs, rhs } => {
                let (a, b) = if matches!(
                    *op,
                    "+" | "*" | "&" | "|" | "^" | "==" | "!=" | "w+" | "w*" | "s+" | "s*"
                ) && format!("{lhs:?}") > format!("{rhs:?}")
                {
                    (rhs, lhs)
                } else {
                    (lhs, rhs)
                };
                Some(format!("bin {op} {a:?} {b:?}"))
            }
            SKind::Unary { op, arg } => Some(format!("un {op} {arg:?}")),
            SKind::CastBool(a) => Some(format!("bool {a:?}")),
            SKind::Lea(slot) => Some(format!("lea {slot}")),
            SKind::FBinary { op, lhs, rhs } => Some(format!("fbin {op} {lhs:?} {rhs:?}")),
            SKind::FUnary { op, arg } => Some(format!("fun {op} {arg:?}")),
            SKind::Select { cond, then, els } => Some(format!("sel {cond:?} {then:?} {els:?}")),
            SKind::OverflowCheck { op, lhs, rhs } => Some(format!("ovf {op} {lhs:?} {rhs:?}")),
            SKind::PtrOff { ptr, offset } => Some(format!("ptroff {ptr:?} {offset}")),
            SKind::CastI64F64(a) => Some(format!("i2f {a:?}")),
            SKind::CastF64I64(a) => Some(format!("f2i {a:?}")),
            SKind::CastBoolF64(a) => Some(format!("fbool {a:?}")),
            _ => None,
        }
    }
    fn walk(
        f: &SFunction,
        block_id: BlockId,
        children: &HashMap<BlockId, Vec<BlockId>>,
        table: &mut HashMap<String, ValId>,
        subst: &mut HashMap<ValId, SOp>,
    ) {
        let mut inserted: Vec<String> = Vec::new();
        for instr in &f.block(block_id).instrs {
            if let Some(k) = key(&instr.kind) {
                if let Some(dest) = instr.dest {
                    match table.get(&k) {
                        Some(&existing) if existing != dest => {
                            subst.insert(dest, SOp::Val(existing));
                        }
                        _ => {
                            table.insert(k.clone(), dest);
                            inserted.push(k);
                        }
                    }
                }
            }
        }
        if let Some(kids) = children.get(&block_id) {
            for &kid in kids {
                walk(f, kid, children, table, subst);
            }
        }
        for k in inserted {
            table.remove(&k);
        }
    }
    let mut subst = HashMap::new();
    walk(f, f.entry, &children, &mut HashMap::new(), &mut subst);
    let changed = !subst.is_empty();
    apply_subst(f, &subst);
    changed
}

/// Dead-code elimination: keep side effects, traps that may
/// fire, and everything they (transitively) use.
fn dce(f: &mut SFunction) -> bool {
    let mut live: HashSet<ValId> = HashSet::new();
    let mut work: Vec<ValId> = Vec::new();
    let mark = |op: SOp, live: &mut HashSet<ValId>, work: &mut Vec<ValId>| {
        if let SOp::Val(v) = op {
            if live.insert(v) {
                work.push(v);
            }
        }
    };
    // Definitions by value.
    let mut defs: HashMap<ValId, (BlockId, usize)> = HashMap::new();
    for block in &f.blocks {
        for (i, instr) in block.instrs.iter().enumerate() {
            if let Some(dest) = instr.dest {
                defs.insert(dest, (block.id, i));
            }
        }
    }
    for block in &f.blocks {
        for instr in &block.instrs {
            if instr.kind.has_side_effect() || instr.kind.can_trap() {
                for op in instr.kind.operands() {
                    mark(op, &mut live, &mut work);
                }
                if let Some(dest) = instr.dest {
                    mark(SOp::Val(dest), &mut live, &mut work);
                }
            }
        }
        for op in block.term.operands() {
            mark(op, &mut live, &mut work);
        }
    }
    while let Some(v) = work.pop() {
        if let Some(&(block_id, i)) = defs.get(&v) {
            let instr = &f.block(block_id).instrs[i];
            for op in instr.kind.operands() {
                mark(op, &mut live, &mut work);
            }
        }
    }
    let mut changed = false;
    for block in &mut f.blocks {
        let before = block.instrs.len();
        block.instrs.retain(|instr| {
            instr.kind.has_side_effect()
                || instr.kind.can_trap()
                || instr.dest.map(|d| live.contains(&d)).unwrap_or(false)
        });
        if block.instrs.len() != before {
            changed = true;
        }
    }
    changed
}

/// Fold constant branches, drop unreachable blocks, prune phi
/// edges, and merge goto chains into single-predecessor blocks.
fn cleanup_cfg(f: &mut SFunction) -> bool {
    let mut changed = false;
    for block in &mut f.blocks {
        if let STerm::Branch {
            cond: SOp::Const(c),
            then_block,
            else_block,
        } = block.term
        {
            block.term = STerm::Goto(if c != 0 { then_block } else { else_block });
            changed = true;
        }
        if let STerm::Branch {
            then_block,
            else_block,
            ..
        } = block.term
        {
            if then_block == else_block {
                block.term = STerm::Goto(then_block);
                changed = true;
            }
        }
    }
    // Unreachable blocks.
    let reachable: HashSet<BlockId> = f.rpo().into_iter().collect();
    let before = f.blocks.len();
    f.blocks.retain(|b| reachable.contains(&b.id));
    if f.blocks.len() != before {
        changed = true;
    }
    // Prune phi edges from removed predecessors.
    let preds = f.predecessors();
    for block in &mut f.blocks {
        let valid: HashSet<BlockId> = preds[&block.id].iter().copied().collect();
        for instr in &mut block.instrs {
            if let SKind::Phi(edges) = &mut instr.kind {
                let n = edges.len();
                edges.retain(|(p, _)| valid.contains(p));
                if edges.len() != n {
                    changed = true;
                }
            }
        }
    }
    // Merge: A goto B, B has one predecessor and no phis.
    loop {
        let preds = f.predecessors();
        let mut merged = false;
        let candidates: Vec<(BlockId, BlockId)> = f
            .blocks
            .iter()
            .filter_map(|b| match b.term {
                STerm::Goto(target)
                    if target != f.entry
                        && preds.get(&target).map(|p| p.len()).unwrap_or(0) == 1
                        && !f
                            .block(target)
                            .instrs
                            .iter()
                            .any(|i| matches!(i.kind, SKind::Phi(_))) =>
                {
                    Some((b.id, target))
                }
                _ => None,
            })
            .collect();
        if let Some(&(a, target)) = candidates.first() {
            let target_block = f.block(target).clone();
            let a_block = f.block_mut(a);
            a_block.instrs.extend(target_block.instrs);
            a_block.term = target_block.term;
            f.blocks.retain(|b| b.id != target);
            // Phi edges that named `target` as predecessor now
            // come from `a`.
            for block in &mut f.blocks {
                for instr in &mut block.instrs {
                    if let SKind::Phi(edges) = &mut instr.kind {
                        for edge in edges.iter_mut() {
                            if edge.0 == target {
                                edge.0 = a;
                            }
                        }
                    }
                }
            }
            merged = true;
            changed = true;
        }
        if !merged {
            break;
        }
    }
    changed
}

/// Loop-invariant code motion for pure, non-trapping ops.
fn licm(f: &mut SFunction) -> bool {
    let idom = f.dominators();
    let dominates = |a: BlockId, mut b: BlockId, idom: &HashMap<BlockId, BlockId>| -> bool {
        loop {
            if a == b {
                return true;
            }
            match idom.get(&b) {
                Some(&d) if d != b => b = d,
                _ => return false,
            }
        }
    };
    let preds = f.predecessors();
    // Natural loops from back edges u -> h (h dominates u).
    let mut loops: Vec<(BlockId, HashSet<BlockId>)> = Vec::new();
    for block in &f.blocks {
        for succ in block.term.successors() {
            if dominates(succ, block.id, &idom) {
                // Loop body: header + blocks reaching `block`
                // without passing the header.
                let mut body: HashSet<BlockId> = HashSet::new();
                body.insert(succ);
                let mut stack = vec![block.id];
                while let Some(x) = stack.pop() {
                    if body.insert(x) {
                        for &p in &preds[&x] {
                            stack.push(p);
                        }
                    }
                }
                loops.push((succ, body));
            }
        }
    }
    if loops.is_empty() {
        return false;
    }
    // Innermost first (smallest body).
    loops.sort_by_key(|(_, body)| body.len());
    let mut changed_any = false;
    for (header, body) in loops {
        if !f.blocks.iter().any(|b| b.id == header) {
            continue;
        }
        // Definition block of each value.
        let mut def_block: HashMap<ValId, BlockId> = HashMap::new();
        for block in &f.blocks {
            for instr in &block.instrs {
                if let Some(dest) = instr.dest {
                    def_block.insert(dest, block.id);
                }
            }
        }
        for &param in &f.params {
            def_block.insert(param, f.entry);
        }
        // Collect invariant instructions.
        let mut hoisted: Vec<SInstr> = Vec::new();
        let mut hoisted_vals: HashSet<ValId> = HashSet::new();
        let mut progress = true;
        while progress {
            progress = false;
            for block in &f.blocks {
                if !body.contains(&block.id) {
                    continue;
                }
                for instr in &block.instrs {
                    let Some(dest) = instr.dest else { continue };
                    if hoisted_vals.contains(&dest) {
                        continue;
                    }
                    let pure = matches!(
                        instr.kind,
                        SKind::Binary { .. }
                            | SKind::Unary { .. }
                            | SKind::CastBool(_)
                            | SKind::Copy(_)
                            | SKind::Lea(_)
                            | SKind::FBinary { .. }
                            | SKind::FUnary { .. }
                            | SKind::Select { .. }
                            | SKind::OverflowCheck { .. }
                            | SKind::PtrOff { .. }
                            | SKind::CastI64F64(_)
                            | SKind::CastBoolF64(_)
                    );
                    if !pure || instr.kind.can_trap() {
                        continue;
                    }
                    let invariant = instr.kind.operands().iter().all(|op| match op {
                        SOp::Const(_) => true,
                        SOp::Val(v) => {
                            hoisted_vals.contains(v)
                                || def_block
                                    .get(v)
                                    .map(|d| !body.contains(d) && dominates(*d, header, &idom))
                                    .unwrap_or(false)
                        }
                    });
                    if invariant {
                        hoisted.push(instr.clone());
                        hoisted_vals.insert(dest);
                        progress = true;
                    }
                }
            }
        }
        if hoisted.is_empty() {
            continue;
        }
        // Preheader: redirect outside predecessors of header.
        let outside: Vec<BlockId> = f
            .predecessors()
            .get(&header)
            .cloned()
            .unwrap_or_default()
            .into_iter()
            .filter(|p| !body.contains(p))
            .collect();
        if outside.is_empty() {
            continue;
        }
        let preheader = f.blocks.iter().map(|b| b.id).max().unwrap_or(0) + 1;
        // Header phis: outside edges move to the preheader.
        // When several outside predecessors pass different
        // values, the preheader needs its own phi for that
        // variable; a single value passes straight through.
        let mut preheader_phis: Vec<SInstr> = Vec::new();
        let mut next_val = f.next_val;
        {
            let header_block = f.block_mut(header);
            for instr in &mut header_block.instrs {
                if let SKind::Phi(edges) = &mut instr.kind {
                    let outside_edges: Vec<(BlockId, SOp)> = edges
                        .iter()
                        .filter(|(p, _)| outside.contains(p))
                        .copied()
                        .collect();
                    if outside_edges.is_empty() {
                        continue;
                    }
                    let first = outside_edges[0].1;
                    let incoming = if outside_edges.iter().all(|(_, v)| *v == first) {
                        first
                    } else {
                        let dest = next_val;
                        next_val += 1;
                        preheader_phis.push(SInstr {
                            dest: Some(dest),
                            kind: SKind::Phi(outside_edges),
                        });
                        SOp::Val(dest)
                    };
                    edges.retain(|(p, _)| !outside.contains(p));
                    edges.push((preheader, incoming));
                }
            }
        }
        f.next_val = next_val;
        for block in &mut f.blocks {
            match &mut block.term {
                STerm::Goto(t) if *t == header && outside.contains(&block.id) => {
                    *t = preheader;
                }
                STerm::Branch {
                    then_block,
                    else_block,
                    ..
                } => {
                    if *then_block == header && outside.contains(&block.id) {
                        *then_block = preheader;
                    }
                    if *else_block == header && outside.contains(&block.id) {
                        *else_block = preheader;
                    }
                }
                _ => {}
            }
        }
        // Remove hoisted from loop, place in preheader.
        for block in &mut f.blocks {
            if body.contains(&block.id) {
                block
                    .instrs
                    .retain(|i| i.dest.map(|d| !hoisted_vals.contains(&d)).unwrap_or(true));
            }
        }
        let mut preheader_instrs = preheader_phis;
        preheader_instrs.extend(hoisted);
        f.blocks.push(SBlock {
            id: preheader,
            instrs: preheader_instrs,
            term: STerm::Goto(header),
        });
        changed_any = true;
    }
    changed_any
}

/// If-conversion: a small pure diamond (branch to two arms
/// that join, or one arm that joins directly) becomes
/// branchless selects in the branch block. Checked `+ - *`
/// and unary `-` in an arm speculate as `SpecChecked`: the
/// wrapping result plus a side-exit overflow trap that
/// fires only when that arm was taken. The earlier flag
/// representation (wrapping op plus materialized overflow
/// flag, flag select and conditional trap) measured slower than
/// the branch it replaced (CI run 51021707492, where
/// nested_loop and collatz both regressed); the side-exit
/// form keeps the hot path to the op and a never-taken
/// `jno`. Checked arms convert only when small (<= 8 arm
/// instructions): each checked op adds a predictable
/// side-exit branch, and speculating a long arm wastes work
/// on the untaken side. No bench-specific pattern: any
/// small pure diamond in any program converts. Arms with
/// calls, stores, loads, or other side effects never
/// convert, and an arm already containing `SpecChecked`
/// never re-speculates (its taken test belongs to the
/// inner diamond).
fn if_convert(f: &mut SFunction) -> bool {
    fn is_checked(kind: &SKind) -> bool {
        matches!(
            kind,
            SKind::Binary {
                op: "+" | "-" | "*",
                ..
            } | SKind::Unary { op: "-", .. }
        )
    }
    fn speculatable(kind: &SKind) -> bool {
        match kind {
            SKind::Binary { op, rhs, .. } => match *op {
                "/" | "%" => matches!(rhs, SOp::Const(d) if *d != 0 && *d != -1),
                "<<" | ">>" => matches!(rhs, SOp::Const(c) if (0..64).contains(c)),
                _ => true,
            },
            SKind::Unary { .. }
            | SKind::CastBool(_)
            | SKind::Copy(_)
            | SKind::Select { .. }
            | SKind::FBinary { .. }
            | SKind::FUnary { .. }
            | SKind::OverflowCheck { .. }
            | SKind::PtrOff { .. }
            | SKind::CastI64F64(_)
            | SKind::CastBoolF64(_) => true,
            _ => false,
        }
    }
    let mut changed_any = false;
    for _ in 0..64 {
        let preds = f.predecessors();
        // Find one candidate diamond.
        struct Candidate {
            branch: BlockId,
            cond: SOp,
            join: BlockId,
            arms: Vec<(BlockId, bool, Vec<SInstr>)>, // block, is_then, instrs
            phis: Vec<(ValId, SOp, SOp)>,            // dest, then value, else value
        }
        let mut candidate: Option<Candidate> = None;
        'search: for block in &f.blocks {
            let STerm::Branch {
                cond,
                then_block,
                else_block,
            } = block.term
            else {
                continue;
            };
            if then_block == else_block || then_block == block.id || else_block == block.id {
                continue;
            }
            let goto_target = |id: BlockId| -> Option<BlockId> {
                f.blocks
                    .iter()
                    .find(|b| b.id == id)
                    .and_then(|b| match b.term {
                        STerm::Goto(t) => Some(t),
                        _ => None,
                    })
            };
            // (join, arm blocks) for diamond / single-arm shapes.
            let shapes: Vec<(BlockId, Vec<(BlockId, bool)>)> = {
                let mut shapes = Vec::new();
                if let (Some(j1), Some(j2)) = (goto_target(then_block), goto_target(else_block)) {
                    if j1 == j2 {
                        shapes.push((j1, vec![(then_block, true), (else_block, false)]));
                    }
                }
                if goto_target(then_block) == Some(else_block) {
                    shapes.push((else_block, vec![(then_block, true)]));
                }
                if goto_target(else_block) == Some(then_block) {
                    shapes.push((then_block, vec![(else_block, false)]));
                }
                shapes
            };
            for (join, arm_ids) in shapes {
                if join == block.id {
                    continue;
                }
                if arm_ids.iter().any(|(arm, _)| {
                    preds.get(arm).map(|p| p.len()).unwrap_or(0) != 1
                        || preds.get(arm).map(|p| p[0]) != Some(block.id)
                }) {
                    continue;
                }
                let mut arms: Vec<(BlockId, bool, Vec<SInstr>)> = Vec::new();
                let mut total = 0usize;
                let mut ok = true;
                for (arm, is_then) in &arm_ids {
                    let arm_block = f.block(*arm);
                    total += arm_block.instrs.len();
                    if arm_block.instrs.iter().any(|i| !speculatable(&i.kind)) {
                        ok = false;
                        break;
                    }
                    arms.push((*arm, *is_then, arm_block.instrs.clone()));
                }
                let has_checked = arms
                    .iter()
                    .flat_map(|(_, _, instrs)| instrs.iter())
                    .any(|i| is_checked(&i.kind));
                // Checked speculation only in a two-arm
                // diamond: one arm always executes there, so
                // speculation trades a mispredicted branch for
                // the untaken arm's work. A single-arm checked
                // update (nested_loop shape) measured slower
                // speculated: the branch is predictable and
                // the select lands on the loop-carried chain.
                if !ok || total > 16 || (has_checked && (total > 8 || arm_ids.len() < 2)) {
                    continue;
                }
                // Join phis must carry both sides.
                let mut phis: Vec<(ValId, SOp, SOp)> = Vec::new();
                for instr in &f.block(join).instrs {
                    if let SKind::Phi(edges) = &instr.kind {
                        let Some(dest) = instr.dest else {
                            ok = false;
                            break;
                        };
                        let edge_from =
                            |pred: BlockId| edges.iter().find(|(p, _)| *p == pred).map(|(_, v)| *v);
                        let then_value = if arm_ids.iter().any(|(_, t)| *t) {
                            edge_from(then_block)
                        } else {
                            edge_from(block.id)
                        };
                        let else_value = if arm_ids.iter().any(|(_, t)| !*t) {
                            edge_from(else_block)
                        } else {
                            edge_from(block.id)
                        };
                        match (then_value, else_value) {
                            (Some(t), Some(e)) => phis.push((dest, t, e)),
                            _ => {
                                ok = false;
                                break;
                            }
                        }
                    }
                }
                if !ok || phis.is_empty() {
                    continue;
                }
                // Arm-defined values may only be used inside
                // their arm or as join phi inputs from that arm.
                let arm_defined: HashSet<ValId> = arms
                    .iter()
                    .flat_map(|(_, _, instrs)| instrs.iter().filter_map(|i| i.dest))
                    .collect();
                let arm_ids_set: HashSet<BlockId> = arm_ids.iter().map(|(id, _)| *id).collect();
                for other in &f.blocks {
                    if arm_ids_set.contains(&other.id) {
                        continue;
                    }
                    for instr in &other.instrs {
                        if other.id == join && matches!(instr.kind, SKind::Phi(_)) {
                            continue;
                        }
                        if instr
                            .kind
                            .operands()
                            .iter()
                            .any(|op| matches!(op, SOp::Val(v) if arm_defined.contains(v)))
                        {
                            ok = false;
                        }
                    }
                    if other
                        .term
                        .operands()
                        .iter()
                        .any(|op| matches!(op, SOp::Val(v) if arm_defined.contains(v)))
                    {
                        ok = false;
                    }
                }
                if !ok {
                    continue;
                }
                candidate = Some(Candidate {
                    branch: block.id,
                    cond,
                    join,
                    arms,
                    phis,
                });
                break 'search;
            }
        }
        let Some(candidate) = candidate else {
            break;
        };
        // Resolve a `x == 0` / `x != 0` condition to the
        // inner value: selects and taken tests then test the
        // inner value directly instead of materializing the
        // comparison with setcc and testing that. `flip` is
        // true when the branch condition holds exactly when
        // the inner value is zero.
        let (test_op, flip) = match candidate.cond {
            SOp::Val(cond_val) => {
                let mut resolved = (candidate.cond, false);
                for block in &f.blocks {
                    for instr in &block.instrs {
                        if instr.dest != Some(cond_val) {
                            continue;
                        }
                        if let SKind::Binary { op, lhs, rhs } = &instr.kind {
                            if matches!(*op, "==" | "!=") {
                                if *rhs == SOp::Const(0) {
                                    resolved = (*lhs, *op == "==");
                                } else if *lhs == SOp::Const(0) {
                                    resolved = (*rhs, *op == "==");
                                }
                            }
                        }
                    }
                }
                resolved
            }
            SOp::Const(_) => (candidate.cond, false),
        };
        // Hoist arms into the branch block; checked ops
        // become SpecChecked against the arm's taken test.
        let mut hoisted: Vec<SInstr> = Vec::new();
        for (_, is_then, instrs) in &candidate.arms {
            // Arm taken exactly when test_op == 0 iff
            // is_then == flip (see resolution above).
            let invert = *is_then == flip;
            for instr in instrs {
                let kind = match &instr.kind {
                    SKind::Binary { op, lhs, rhs } if matches!(*op, "+" | "-" | "*") => {
                        SKind::SpecChecked {
                            op,
                            lhs: *lhs,
                            rhs: *rhs,
                            taken: test_op,
                            invert,
                        }
                    }
                    SKind::Unary { op: "-", arg } => SKind::SpecChecked {
                        op: "neg",
                        lhs: *arg,
                        rhs: SOp::Const(0),
                        taken: test_op,
                        invert,
                    },
                    other => other.clone(),
                };
                hoisted.push(SInstr {
                    dest: instr.dest,
                    kind,
                });
            }
        }
        // Phi selects (swapped when the test is flipped).
        let mut select_of_phi: HashMap<ValId, ValId> = HashMap::new();
        for (dest, then_value, else_value) in &candidate.phis {
            let selected = f.fresh_val();
            let (then, els) = if flip {
                (*else_value, *then_value)
            } else {
                (*then_value, *else_value)
            };
            hoisted.push(SInstr {
                dest: Some(selected),
                kind: SKind::Select {
                    cond: test_op,
                    then,
                    els,
                },
            });
            select_of_phi.insert(*dest, selected);
        }
        let arm_ids_set: HashSet<BlockId> = candidate.arms.iter().map(|(id, _, _)| *id).collect();
        let branch_block = f.block_mut(candidate.branch);
        branch_block.instrs.extend(hoisted);
        branch_block.term = STerm::Goto(candidate.join);
        // Join phis: arm/branch edges collapse to one edge
        // from the branch block carrying the select.
        let join_block = f.block_mut(candidate.join);
        for instr in &mut join_block.instrs {
            if let SKind::Phi(edges) = &mut instr.kind {
                if let Some(dest) = instr.dest {
                    if let Some(&selected) = select_of_phi.get(&dest) {
                        edges.retain(|(p, _)| *p != candidate.branch && !arm_ids_set.contains(p));
                        edges.push((candidate.branch, SOp::Val(selected)));
                    }
                }
            }
        }
        f.blocks.retain(|b| !arm_ids_set.contains(&b.id));
        changed_any = true;
    }
    changed_any
}

/// Inline small single-block callees at direct call sites.
fn inline_small(functions: &mut [SFunction]) -> bool {
    let mut changed_any = false;
    for caller_idx in 0..functions.len() {
        let mut sites: Vec<(BlockId, usize, usize)> = Vec::new(); // block, instr pos, callee
        for block in &functions[caller_idx].blocks {
            for (pos, instr) in block.instrs.iter().enumerate() {
                if let SKind::Call { func, .. } = &instr.kind {
                    if *func != caller_idx {
                        sites.push((block.id, pos, *func));
                    }
                }
            }
        }
        for (block_id, pos, callee_idx) in sites {
            let callee = functions[callee_idx].clone();
            let reachable = callee.rpo();
            if reachable.len() != 1 {
                continue;
            }
            let callee_block = callee.block(callee.entry);
            if callee_block.instrs.len() > 16 {
                continue;
            }
            if callee_block.instrs.iter().any(|i| {
                matches!(
                    i.kind,
                    SKind::Phi(_)
                        | SKind::Lea(_)
                        | SKind::LoadSlot(_)
                        | SKind::StoreSlot { .. }
                        | SKind::Call { .. }
                )
            }) {
                continue;
            }
            let STerm::Return(return_value) = callee_block.term else {
                continue;
            };
            // Locate the call again (positions may have shifted).
            let (call_dest, call_args) =
                {
                    let caller = &functions[caller_idx];
                    let Some(block) = caller.blocks.iter().find(|b| b.id == block_id) else {
                        continue;
                    };
                    let Some(call) = block.instrs.iter().find(
                        |i| matches!(&i.kind, SKind::Call { func, .. } if *func == callee_idx),
                    ) else {
                        continue;
                    };
                    match &call.kind {
                        SKind::Call { args, .. } => (call.dest, args.clone()),
                        _ => unreachable!(),
                    }
                };
            let _ = pos;
            if call_args.len() != callee.params.len() {
                continue;
            }
            // Param and dest maps are separate: a fresh caller
            // value id may numerically equal a callee param id,
            // and chaining through one map would misresolve.
            let mut param_map: HashMap<ValId, SOp> = HashMap::new();
            for (param, arg) in callee.params.iter().zip(call_args.iter()) {
                param_map.insert(*param, *arg);
            }
            let mut dest_map: HashMap<ValId, SOp> = HashMap::new();
            let map_op =
                |op: SOp, param_map: &HashMap<ValId, SOp>, dest_map: &HashMap<ValId, SOp>| -> SOp {
                    match op {
                        SOp::Val(v) => dest_map
                            .get(&v)
                            .copied()
                            .or_else(|| param_map.get(&v).copied())
                            .unwrap_or(op),
                        SOp::Const(_) => op,
                    }
                };
            let caller = &mut functions[caller_idx];
            let mut spliced: Vec<SInstr> = Vec::new();
            for instr in &callee_block.instrs {
                let mut kind = instr.kind.clone();
                for op in kind.operands_mut() {
                    *op = map_op(*op, &param_map, &dest_map);
                }
                let dest = instr.dest.map(|d| {
                    let fresh = caller.fresh_val();
                    dest_map.insert(d, SOp::Val(fresh));
                    fresh
                });
                spliced.push(SInstr { dest, kind });
            }
            if let (Some(dest), Some(rv)) = (call_dest, return_value) {
                spliced.push(SInstr {
                    dest: Some(dest),
                    kind: SKind::Copy(map_op(rv, &param_map, &dest_map)),
                });
            }
            let Some(block) = caller.blocks.iter_mut().find(|b| b.id == block_id) else {
                continue;
            };
            let Some(call_pos) = block
                .instrs
                .iter()
                .position(|i| matches!(&i.kind, SKind::Call { func, .. } if *func == callee_idx))
            else {
                continue;
            };
            block.instrs.splice(call_pos..=call_pos, spliced);
            changed_any = true;
        }
    }
    changed_any
}

/// General inlining: clone a small callee's whole CFG into
/// the caller at a direct call site, splitting the caller
/// block and joining returns through a phi. Recursive
/// callees inline too (each expansion is one more level,
/// like gcc's recursive inlining), bounded by callee size,
/// caller size, and a total expansion cap so compile time
/// and code size stay measured, not runaway. Callees with
/// frame cells (escaped references) never inline: their
/// slots belong to their own frame.
fn inline_general(functions: &mut [SFunction]) -> bool {
    let mut changed_any = false;
    for _ in 0..160 {
        // Find the first eligible call site.
        let mut site: Option<(usize, BlockId, usize, usize)> = None;
        'search: for caller_idx in 0..functions.len() {
            let caller_instrs: usize = functions[caller_idx]
                .blocks
                .iter()
                .map(|b| b.instrs.len())
                .sum();
            for block in &functions[caller_idx].blocks {
                for (pos, instr) in block.instrs.iter().enumerate() {
                    let SKind::Call {
                        func: callee_idx,
                        args,
                        tail,
                    } = &instr.kind
                    else {
                        continue;
                    };
                    if *tail {
                        continue;
                    }
                    let callee = &functions[*callee_idx];
                    let callee_instrs: usize = callee.blocks.iter().map(|b| b.instrs.len()).sum();
                    // Self-inlining a function with many recursive
                    // call sites multiplies code size per level
                    // (tak shape: 4 self-calls, measured slower);
                    // two-site recursion (fib shape) still wins.
                    let self_calls = callee
                        .blocks
                        .iter()
                        .flat_map(|b| b.instrs.iter())
                        .filter(
                            |i| matches!(&i.kind, SKind::Call { func, .. } if *func == *callee_idx),
                        )
                        .count();
                    if (caller_idx == *callee_idx && self_calls > 2)
                        || callee.name == "main"
                        || callee.cell_slots > 0
                        || callee.blocks.len() > 16
                        || callee_instrs > 48
                        || caller_instrs + callee_instrs > 512
                        || args.len() != callee.params.len()
                        || callee.blocks.iter().flat_map(|b| b.instrs.iter()).any(|i| {
                            matches!(
                                i.kind,
                                SKind::Lea(_) | SKind::LoadSlot(_) | SKind::StoreSlot { .. }
                            )
                        })
                    {
                        continue;
                    }
                    site = Some((caller_idx, block.id, pos, *callee_idx));
                    break 'search;
                }
            }
        }
        let Some((caller_idx, block_id, pos, callee_idx)) = site else {
            break;
        };
        let callee = functions[callee_idx].clone();
        let (call_dest, call_args) = {
            let block = functions[caller_idx].block(block_id);
            match &block.instrs[pos].kind {
                SKind::Call { args, .. } => (block.instrs[pos].dest, args.clone()),
                _ => unreachable!(),
            }
        };
        let caller = &mut functions[caller_idx];
        let mut next_block = caller.blocks.iter().map(|b| b.id).max().unwrap_or(0) + 1;
        let join_id = next_block;
        next_block += 1;
        let mut block_map: HashMap<BlockId, BlockId> = HashMap::new();
        for block in &callee.blocks {
            block_map.insert(block.id, next_block);
            next_block += 1;
        }
        let mut param_map: HashMap<ValId, SOp> = HashMap::new();
        for (param, arg) in callee.params.iter().zip(call_args.iter()) {
            param_map.insert(*param, *arg);
        }
        let mut dest_map: HashMap<ValId, SOp> = HashMap::new();
        for block in &callee.blocks {
            for instr in &block.instrs {
                if let Some(dest) = instr.dest {
                    let fresh = caller.fresh_val();
                    dest_map.insert(dest, SOp::Val(fresh));
                }
            }
        }
        let map_op = |op: SOp| -> SOp {
            match op {
                SOp::Val(v) => dest_map
                    .get(&v)
                    .copied()
                    .or_else(|| param_map.get(&v).copied())
                    .unwrap_or(op),
                SOp::Const(_) => op,
            }
        };
        // Clone callee blocks; returns jump to the join.
        let mut cloned: Vec<SBlock> = Vec::new();
        let mut return_edges: Vec<(BlockId, SOp)> = Vec::new();
        for block in &callee.blocks {
            let new_id = block_map[&block.id];
            let mut instrs: Vec<SInstr> = Vec::new();
            for instr in &block.instrs {
                let mut kind = instr.kind.clone();
                for op in kind.operands_mut() {
                    *op = map_op(*op);
                }
                if let SKind::Phi(edges) = &mut kind {
                    for edge in edges.iter_mut() {
                        if let Some(&mapped) = block_map.get(&edge.0) {
                            edge.0 = mapped;
                        }
                    }
                }
                if let SKind::Call { tail, .. } = &mut kind {
                    *tail = false;
                }
                let dest = instr.dest.map(|d| match dest_map[&d] {
                    SOp::Val(v) => v,
                    SOp::Const(_) => unreachable!(),
                });
                instrs.push(SInstr { dest, kind });
            }
            let term = match &block.term {
                STerm::Goto(t) => STerm::Goto(block_map[t]),
                STerm::Branch {
                    cond,
                    then_block,
                    else_block,
                } => STerm::Branch {
                    cond: map_op(*cond),
                    then_block: block_map[then_block],
                    else_block: block_map[else_block],
                },
                STerm::Return(value) => {
                    return_edges.push((new_id, value.map(map_op).unwrap_or(SOp::Const(0))));
                    STerm::Goto(join_id)
                }
                STerm::Trap(msg) => STerm::Trap(msg.clone()),
            };
            cloned.push(SBlock {
                id: new_id,
                instrs,
                term,
            });
        }
        // Split the caller block at the call.
        let (tail_instrs, original_term) = {
            let block = caller.block_mut(block_id);
            let tail: Vec<SInstr> = block.instrs.drain(pos..).skip(1).collect();
            let term = std::mem::replace(&mut block.term, STerm::Goto(block_map[&callee.entry]));
            (tail, term)
        };
        let successors = original_term.successors();
        let mut join_instrs: Vec<SInstr> = Vec::new();
        if let Some(dest) = call_dest {
            if return_edges.is_empty() {
                join_instrs.push(SInstr {
                    dest: Some(dest),
                    kind: SKind::Copy(SOp::Const(0)),
                });
            } else {
                join_instrs.push(SInstr {
                    dest: Some(dest),
                    kind: SKind::Phi(return_edges),
                });
            }
        }
        join_instrs.extend(tail_instrs);
        caller.blocks.extend(cloned);
        caller.blocks.push(SBlock {
            id: join_id,
            instrs: join_instrs,
            term: original_term,
        });
        // Phi edges that came from the split block now come
        // from the join block.
        for succ in successors {
            if caller.blocks.iter().any(|b| b.id == succ) {
                for instr in &mut caller.block_mut(succ).instrs {
                    if let SKind::Phi(edges) = &mut instr.kind {
                        for edge in edges.iter_mut() {
                            if edge.0 == block_id {
                                edge.0 = join_id;
                            }
                        }
                    }
                }
            }
        }
        changed_any = true;
    }
    changed_any
}

/// Mark `return f(args)` as a tail call when the arguments
/// cannot point into this frame.
fn mark_tail_calls(f: &mut SFunction) {
    // Values that may hold an address into this frame.
    let mut frame_addrs: HashSet<ValId> = HashSet::new();
    for block in &f.blocks {
        for instr in &block.instrs {
            if let Some(dest) = instr.dest {
                match &instr.kind {
                    SKind::Lea(_) | SKind::LoadSlot(_) | SKind::LoadMem(_) => {
                        frame_addrs.insert(dest);
                    }
                    SKind::Phi(edges)
                        if edges
                            .iter()
                            .any(|(_, v)| matches!(v, SOp::Val(x) if frame_addrs.contains(x))) =>
                    {
                        frame_addrs.insert(dest);
                    }
                    _ => {}
                }
            }
        }
    }
    for block in &mut f.blocks {
        let STerm::Return(Some(SOp::Val(ret_val))) = block.term else {
            continue;
        };
        for instr in &mut block.instrs {
            if instr.dest == Some(ret_val) {
                if let SKind::Call { args, tail, .. } = &mut instr.kind {
                    let safe = args.len() <= 6
                        && args.iter().all(|a| match a {
                            SOp::Const(_) => true,
                            SOp::Val(v) => !frame_addrs.contains(v),
                        });
                    if safe {
                        *tail = true;
                    }
                }
            }
        }
    }
}

/// Overflow elision: rewrite a checked `+`/`-`/`*` (or unary
/// `-`, or an `OverflowCheck`) to its wrapping form when a
/// sound interval analysis proves the result cannot leave
/// i64 range, so the trap (exit 101) is unreachable and the
/// `jo` is dead weight. This is what makes recursion cheap:
/// in `if n < 2 { return n; } return fib(n-1) + fib(n-2);`
/// the guard proves n >= 2 on the recursive path, so both
/// subtractions are wrapping `lea`s; the addition can still
/// overflow (fib(93)) and keeps its check. Intervals come
/// from constants, the non-negativity fixpoint, defining
/// operations, and branch guards whose edge dominates the
/// use (successor has the branch as its only predecessor
/// and dominates the block). Refinement starts at the full
/// i64 interval and only intersects, so stopping after a
/// bounded number of rounds is still sound (just weaker).
fn elide_checked_overflow(f: &mut SFunction) -> bool {
    const LO: i128 = i64::MIN as i128;
    const HI: i128 = i64::MAX as i128;
    let defs: HashMap<ValId, (BlockId, usize)> = {
        let mut map = HashMap::new();
        for block in &f.blocks {
            for (i, instr) in block.instrs.iter().enumerate() {
                if let Some(dest) = instr.dest {
                    map.insert(dest, (block.id, i));
                }
            }
        }
        map
    };
    let nonneg = nonneg_values(f, &defs);
    let idom = f.dominators();
    let preds = f.predecessors();
    let dominates = |a: BlockId, mut b: BlockId| -> bool {
        loop {
            if a == b {
                return true;
            }
            match idom.get(&b) {
                Some(&parent) if parent != b => b = parent,
                _ => return false,
            }
        }
    };
    // Guard facts: (successor block, value, lo, hi). A fact
    // applies to every block the successor dominates, but
    // only when the branch edge is the successor's sole
    // entry, so taking that edge is the only way in.
    let mut guards: Vec<(BlockId, ValId, i128, i128)> = Vec::new();
    // Operand bounds are needed to phrase guards; use the
    // coarse seeds first (const / nonneg / bool), refined
    // bounds are folded in below via `bound_at` iteration
    // being unnecessary for the guard shapes that matter
    // (comparison against a constant or an unknown value,
    // where the unknown side contributes only i64 extremes).
    let seed_bound = |op: SOp| -> (i128, i128) {
        match op {
            SOp::Const(c) => (c as i128, c as i128),
            SOp::Val(v) if nonneg.contains(&v) => (0, HI),
            SOp::Val(_) => (LO, HI),
        }
    };
    for block in &f.blocks {
        let STerm::Branch {
            cond: SOp::Val(cond),
            then_block,
            else_block,
        } = block.term
        else {
            continue;
        };
        if then_block == else_block {
            continue;
        }
        let Some(&(def_block, pos)) = defs.get(&cond) else {
            continue;
        };
        if def_block != block.id {
            continue;
        }
        let SKind::Binary { op, lhs, rhs } = f.block(def_block).instrs[pos].kind else {
            continue;
        };
        if !is_comparison(op) {
            continue;
        }
        for (succ, taken) in [(then_block, true), (else_block, false)] {
            if preds.get(&succ).map(|p| p.len()).unwrap_or(0) != 1
                || !f.blocks.iter().any(|b| b.id == succ)
            {
                continue;
            }
            // Effective relation on this edge.
            let rel = if taken {
                op
            } else {
                match op {
                    "<" => ">=",
                    "<=" => ">",
                    ">" => "<=",
                    ">=" => "<",
                    "==" => "!=",
                    _ => "==",
                }
            };
            if rel == "!=" {
                continue;
            }
            // Bound each Val side from the other side's seed.
            for (side, other, flip) in [(lhs, rhs, false), (rhs, lhs, true)] {
                let SOp::Val(v) = side else { continue };
                let (olo, ohi) = seed_bound(other);
                let rel = if flip {
                    match rel {
                        "<" => ">",
                        "<=" => ">=",
                        ">" => "<",
                        ">=" => "<=",
                        other_rel => other_rel,
                    }
                } else {
                    rel
                };
                let (lo, hi) = match rel {
                    "<" => (LO, ohi - 1),
                    "<=" => (LO, ohi),
                    ">" => (olo + 1, HI),
                    ">=" => (olo, HI),
                    "==" => (olo, ohi),
                    _ => (LO, HI),
                };
                if lo > LO || hi < HI {
                    guards.push((succ, v, lo.max(LO), hi.min(HI)));
                }
            }
        }
    }
    let guard_bound = |block: BlockId, v: ValId, base: (i128, i128)| -> (i128, i128) {
        let mut bound = base;
        for &(succ, gv, lo, hi) in &guards {
            if gv == v && dominates(succ, block) {
                bound.0 = bound.0.max(lo);
                bound.1 = bound.1.min(hi);
            }
        }
        bound
    };
    // Value intervals, refined from definitions. Operand
    // bounds at a definition include that block's guards:
    // the value only exists on paths through its definition.
    let mut bounds: HashMap<ValId, (i128, i128)> = HashMap::new();
    for &param in &f.params {
        bounds.insert(param, (LO, HI));
    }
    for block in &f.blocks {
        for instr in &block.instrs {
            if let Some(dest) = instr.dest {
                let seed = if nonneg.contains(&dest) {
                    (0, HI)
                } else {
                    (LO, HI)
                };
                bounds.insert(dest, seed);
            }
        }
    }
    let op_bound =
        |op: SOp, block: BlockId, bounds: &HashMap<ValId, (i128, i128)>| -> (i128, i128) {
            match op {
                SOp::Const(c) => (c as i128, c as i128),
                SOp::Val(v) => guard_bound(block, v, bounds.get(&v).copied().unwrap_or((LO, HI))),
            }
        };
    for _ in 0..16 {
        let mut changed = false;
        for block in &f.blocks {
            for instr in &block.instrs {
                let Some(dest) = instr.dest else { continue };
                let refined = match &instr.kind {
                    SKind::Copy(a) => Some(op_bound(*a, block.id, &bounds)),
                    SKind::CastBool(_) | SKind::CastBoolF64(_) | SKind::OverflowCheck { .. } => {
                        Some((0, 1))
                    }
                    SKind::Phi(edges) => {
                        let mut acc: Option<(i128, i128)> = None;
                        for (_, v) in edges {
                            // Include self/back edges at their
                            // current (sound) bound: dropping
                            // them would claim the phi equals
                            // its entry value forever.
                            let b = match v {
                                SOp::Const(c) => (*c as i128, *c as i128),
                                SOp::Val(x) => bounds.get(x).copied().unwrap_or((LO, HI)),
                            };
                            acc = Some(match acc {
                                None => b,
                                Some((lo, hi)) => (lo.min(b.0), hi.max(b.1)),
                            });
                        }
                        acc
                    }
                    SKind::Select { then, els, .. } => {
                        let a = op_bound(*then, block.id, &bounds);
                        let b = op_bound(*els, block.id, &bounds);
                        Some((a.0.min(b.0), a.1.max(b.1)))
                    }
                    SKind::Unary { op, arg } => {
                        let a = op_bound(*arg, block.id, &bounds);
                        match *op {
                            "-" | "w-" if a.0 > LO => Some((-a.1, -a.0)),
                            "!" => Some((0, 1)),
                            _ => None,
                        }
                    }
                    SKind::Binary { op, lhs, rhs } => {
                        let a = op_bound(*lhs, block.id, &bounds);
                        let b = op_bound(*rhs, block.id, &bounds);
                        match *op {
                            "+" | "w+" | "s+" => {
                                let r = (a.0 + b.0, a.1 + b.1);
                                if matches!(*op, "+" | "s+") || (r.0 >= LO && r.1 <= HI) {
                                    Some((r.0.max(LO), r.1.min(HI)))
                                } else {
                                    None
                                }
                            }
                            "-" | "w-" | "s-" => {
                                let r = (a.0 - b.1, a.1 - b.0);
                                if matches!(*op, "-" | "s-") || (r.0 >= LO && r.1 <= HI) {
                                    Some((r.0.max(LO), r.1.min(HI)))
                                } else {
                                    None
                                }
                            }
                            "*" | "w*" | "s*" => {
                                let ps = [a.0 * b.0, a.0 * b.1, a.1 * b.0, a.1 * b.1];
                                let r = (
                                    *ps.iter().min().unwrap_or(&LO),
                                    *ps.iter().max().unwrap_or(&HI),
                                );
                                if matches!(*op, "*" | "s*") || (r.0 >= LO && r.1 <= HI) {
                                    Some((r.0.max(LO), r.1.min(HI)))
                                } else {
                                    None
                                }
                            }
                            "&" => match (lhs, rhs) {
                                (SOp::Const(c), _) | (_, SOp::Const(c)) if *c >= 0 => {
                                    Some((0, *c as i128))
                                }
                                _ => None,
                            },
                            "/" | "%" => match rhs {
                                SOp::Const(c) if *c > 0 => {
                                    if *op == "%" {
                                        Some((-(*c as i128 - 1), *c as i128 - 1))
                                    } else {
                                        Some((a.0 / *c as i128 - 1, a.1 / *c as i128 + 1))
                                    }
                                }
                                _ => None,
                            },
                            _ if is_comparison(op) => Some((0, 1)),
                            _ => None,
                        }
                    }
                    SKind::AggLen(_) => Some((0, HI)),
                    _ => None,
                };
                if let Some((lo, hi)) = refined {
                    let cur = bounds.get(&dest).copied().unwrap_or((LO, HI));
                    let next = (cur.0.max(lo), cur.1.min(hi));
                    if next != cur && next.0 <= next.1 {
                        bounds.insert(dest, next);
                        changed = true;
                    }
                }
            }
        }
        if !changed {
            break;
        }
    }
    let proven_no_overflow = |op: &str, lhs: SOp, rhs: SOp, block: BlockId| -> bool {
        let a = op_bound(lhs, block, &bounds);
        let b = op_bound(rhs, block, &bounds);
        match op {
            "+" => a.0 + b.0 >= LO && a.1 + b.1 <= HI,
            "-" => a.0 - b.1 >= LO && a.1 - b.0 <= HI,
            "*" => {
                let ps = [a.0 * b.0, a.0 * b.1, a.1 * b.0, a.1 * b.1];
                ps.iter().all(|p| *p >= LO && *p <= HI)
            }
            _ => false,
        }
    };
    let mut changed = false;
    for block in &mut f.blocks {
        let bid = block.id;
        for instr in &mut block.instrs {
            match &mut instr.kind {
                SKind::Binary { op, lhs, rhs }
                    if matches!(*op, "+" | "-" | "*")
                        && proven_no_overflow(op, *lhs, *rhs, bid) =>
                {
                    // `s+`/`s-`/`s*`: proven-safe forms,
                    // distinct from wrapping-builtin `w+`
                    // so later analyses may trust the range
                    // (e.g. non-negativity of a counter).
                    *op = match *op {
                        "+" => "s+",
                        "-" => "s-",
                        _ => "s*",
                    };
                    changed = true;
                }
                SKind::Unary { op, arg } if *op == "-" => {
                    let a = op_bound(*arg, bid, &bounds);
                    if a.0 > LO {
                        *op = "s-";
                        changed = true;
                    }
                }
                SKind::OverflowCheck { op, lhs, rhs }
                    if proven_no_overflow(op, *lhs, *rhs, bid) =>
                {
                    instr.kind = SKind::Copy(SOp::Const(0));
                    changed = true;
                }
                _ => {}
            }
        }
    }
    changed
}

/// Shrink-wrapped leaf exit: when a function's entry block
/// is a single comparison branching to an immediate return
/// of a parameter/constant (the recursion base case) or to
/// the real body, split it into a frameless wrapper that
/// performs only that test and tail-jumps to the body, and
/// the body with the test removed. Every call site (the
/// recursive ones included) is retargeted to the wrapper,
/// so a base-case call costs a compare and a return instead
/// of pushing every callee-saved register the body needs
/// (fib: 3 pushes, tak: 5) only to pop them again. The body
/// is reachable solely through the wrapper's non-exit edge,
/// so dropping its entry test is sound; the wrapper's tail
/// jump keeps stack depth and alignment identical.
fn shrink_wrap_leaf_exits(functions: &mut Vec<SFunction>) {
    let original = functions.len();
    for idx in 0..original {
        let f = &functions[idx];
        if f.params.len() > 6
            || !f
                .blocks
                .iter()
                .flat_map(|b| b.instrs.iter())
                .any(|i| matches!(i.kind, SKind::Call { .. }))
        {
            continue;
        }
        let entry = f.block(f.entry);
        if entry.instrs.len() != 1 {
            continue;
        }
        let cmp_instr = entry.instrs[0].clone();
        let (cond, op, lhs, rhs) = match (cmp_instr.dest, &cmp_instr.kind) {
            (Some(dest), SKind::Binary { op, lhs, rhs }) if is_comparison(op) => {
                (dest, *op, *lhs, *rhs)
            }
            _ => continue,
        };
        let STerm::Branch {
            cond: branch_cond,
            then_block,
            else_block,
        } = entry.term
        else {
            continue;
        };
        if branch_cond != SOp::Val(cond) || then_block == else_block {
            continue;
        }
        // The comparison result must feed only the branch:
        // the body drops the instruction entirely.
        let cond_uses = f
            .blocks
            .iter()
            .flat_map(|b| b.instrs.iter())
            .filter(|i| i.kind.operands().contains(&SOp::Val(cond)))
            .count()
            + f.blocks
                .iter()
                .filter(|b| b.term.operands().contains(&SOp::Val(cond)))
                .count();
        if cond_uses != 1 {
            continue;
        }
        let preds = f.predecessors();
        // Try each successor as the leaf exit.
        let mut split: Option<(BlockId, BlockId, SOp)> = None;
        for (leaf, body_succ) in [(then_block, else_block), (else_block, then_block)] {
            if leaf == f.entry || body_succ == f.entry {
                continue;
            }
            if preds.get(&leaf).map(|p| p.len()).unwrap_or(0) != 1
                || !f.blocks.iter().any(|b| b.id == leaf)
            {
                continue;
            }
            let leaf_block = f.block(leaf);
            if !leaf_block
                .instrs
                .iter()
                .all(|i| matches!(i.kind, SKind::Phi(_) | SKind::Copy(_)))
            {
                continue;
            }
            let STerm::Return(Some(mut value)) = leaf_block.term else {
                continue;
            };
            // Resolve through leaf phis/copies to a parameter
            // or constant the wrapper already holds.
            for _ in 0..8 {
                let SOp::Val(v) = value else { break };
                if f.params.contains(&v) {
                    break;
                }
                let Some(def) = leaf_block.instrs.iter().find(|i| i.dest == Some(v)) else {
                    break;
                };
                value = match &def.kind {
                    SKind::Copy(a) => *a,
                    SKind::Phi(edges) if edges.len() == 1 && edges[0].0 == f.entry => edges[0].1,
                    _ => break,
                };
            }
            let resolved = match value {
                SOp::Const(_) => true,
                SOp::Val(v) => f.params.contains(&v),
            };
            if resolved {
                split = Some((leaf, body_succ, value));
                break;
            }
        }
        let Some((leaf, body_succ, leaf_value)) = split else {
            continue;
        };
        let wrapper_idx = functions.len();
        let params = functions[idx].params.clone();
        let name = functions[idx].name.clone();
        // Body: drop the entry test, enter the body successor
        // directly (the wrapper proved the non-exit edge).
        {
            let body = &mut functions[idx];
            body.name = format!("{name}$body");
            let entry_id = body.entry;
            let entry_block = body.block_mut(entry_id);
            entry_block.instrs.clear();
            entry_block.term = STerm::Goto(body_succ);
        }
        // Wrapper: same parameter ids (separate function),
        // fresh ids above them for the compare/call results.
        let fresh_base = params.iter().max().copied().unwrap_or(0) + 1;
        let wrapper_cond = fresh_base;
        let call_dest = fresh_base + 1;
        let leaf_is_then = leaf == then_block;
        let wrapper = SFunction {
            name,
            params: params.clone(),
            blocks: vec![
                SBlock {
                    id: 0,
                    instrs: vec![SInstr {
                        dest: Some(wrapper_cond),
                        kind: SKind::Binary { op, lhs, rhs },
                    }],
                    term: STerm::Branch {
                        cond: SOp::Val(wrapper_cond),
                        then_block: if leaf_is_then { 1 } else { 2 },
                        else_block: if leaf_is_then { 2 } else { 1 },
                    },
                },
                SBlock {
                    id: 1,
                    instrs: Vec::new(),
                    term: STerm::Return(Some(leaf_value)),
                },
                SBlock {
                    id: 2,
                    instrs: vec![SInstr {
                        dest: Some(call_dest),
                        kind: SKind::Call {
                            func: idx,
                            args: params.iter().map(|p| SOp::Val(*p)).collect(),
                            tail: true,
                        },
                    }],
                    term: STerm::Return(Some(SOp::Val(call_dest))),
                },
            ],
            entry: 0,
            cell_slots: 0,
            next_val: fresh_base + 2,
        };
        functions.push(wrapper);
        // Retarget every pre-existing call site (recursive
        // ones in the body included) to the wrapper. The
        // wrapper's own tail call keeps pointing at the body.
        for (i, func) in functions.iter_mut().enumerate() {
            if i == wrapper_idx {
                continue;
            }
            for block in &mut func.blocks {
                for instr in &mut block.instrs {
                    if let SKind::Call { func: callee, .. } = &mut instr.kind {
                        if *callee == idx {
                            *callee = wrapper_idx;
                        }
                    }
                }
            }
        }
    }
}

fn optimize_function(f: &mut SFunction) {
    for _ in 0..8 {
        let mut changed = false;
        changed |= simplify(f);
        changed |= gvn(f);
        changed |= elide_checked_overflow(f);
        changed |= if_convert(f);
        changed |= cleanup_cfg(f);
        changed |= dce(f);
        if !changed {
            break;
        }
    }
    strength_reduce_divmod(f);
    if licm(f) {
        for _ in 0..4 {
            let mut changed = false;
            changed |= simplify(f);
            changed |= cleanup_cfg(f);
            changed |= dce(f);
            if !changed {
                break;
            }
        }
    }
    mark_tail_calls(f);
}

// ---------------------------------------------------------------------
// Register allocation (linear scan) and x86-64 code generation
// ---------------------------------------------------------------------

const ARG_REGS: [&str; 6] = ["rdi", "rsi", "rdx", "rcx", "r8", "r9"];
const CALLEE_REGS: [&str; 5] = ["rbx", "r12", "r13", "r14", "r15"];
const CALLER_REGS: [&str; 7] = ["rax", "rcx", "rdx", "rsi", "rdi", "r8", "r9"];
// r10/r11 are reserved scratch registers for code generation.

fn byte_reg(reg: &str) -> &'static str {
    match reg {
        "rax" => "al",
        "rbx" => "bl",
        "rcx" => "cl",
        "rdx" => "dl",
        "rsi" => "sil",
        "rdi" => "dil",
        "r8" => "r8b",
        "r9" => "r9b",
        "r10" => "r10b",
        "r11" => "r11b",
        "r12" => "r12b",
        "r13" => "r13b",
        "r14" => "r14b",
        "r15" => "r15b",
        _ => "al",
    }
}

#[derive(Debug, Clone, PartialEq, Eq)]
enum Loc {
    Reg(&'static str),
    /// Assembly memory operand, e.g. `-16(%rbp)`.
    Mem(String),
    /// Spill slot index; resolved to a frame offset later.
    Spill(u32),
}

struct Allocation {
    locs: HashMap<ValId, Loc>,
    spill_count: u32,
    used_callee: Vec<&'static str>,
}

fn allocate(f: &SFunction) -> Allocation {
    let order = f.rpo();
    // Instruction numbering in RPO.
    let mut block_start: HashMap<BlockId, usize> = HashMap::new();
    let mut block_end: HashMap<BlockId, usize> = HashMap::new();
    let mut instr_pos: HashMap<(BlockId, usize), usize> = HashMap::new();
    let mut pos = 0usize;
    for &bid in &order {
        block_start.insert(bid, pos);
        for i in 0..f.block(bid).instrs.len() {
            instr_pos.insert((bid, i), pos);
            pos += 2;
        }
        block_end.insert(bid, pos);
        pos += 2;
    }
    // Liveness.
    let preds = f.predecessors();
    let mut live_in: HashMap<BlockId, HashSet<ValId>> = HashMap::new();
    let mut live_out: HashMap<BlockId, HashSet<ValId>> = HashMap::new();
    for &bid in &order {
        live_in.insert(bid, HashSet::new());
        live_out.insert(bid, HashSet::new());
    }
    loop {
        let mut changed = false;
        for &bid in order.iter().rev() {
            let block = f.block(bid);
            let mut out: HashSet<ValId> = HashSet::new();
            for succ in block.term.successors() {
                if let Some(succ_in) = live_in.get(&succ) {
                    out.extend(succ_in.iter().copied());
                }
                // Phi operands of the successor are used here.
                if f.blocks.iter().any(|b| b.id == succ) {
                    for instr in &f.block(succ).instrs {
                        if let SKind::Phi(edges) = &instr.kind {
                            for (p, v) in edges {
                                if *p == bid {
                                    if let SOp::Val(x) = v {
                                        out.insert(*x);
                                    }
                                }
                            }
                        }
                    }
                }
            }
            // Phi dests of successors are not live-out here.
            for succ in block.term.successors() {
                if f.blocks.iter().any(|b| b.id == succ) {
                    for instr in &f.block(succ).instrs {
                        if matches!(instr.kind, SKind::Phi(_)) {
                            if let Some(dest) = instr.dest {
                                out.remove(&dest);
                            }
                        }
                    }
                }
            }
            let mut live = out.clone();
            for op in block.term.operands() {
                if let SOp::Val(v) = op {
                    live.insert(v);
                }
            }
            for instr in block.instrs.iter().rev() {
                if let Some(dest) = instr.dest {
                    live.remove(&dest);
                }
                if !matches!(instr.kind, SKind::Phi(_)) {
                    for op in instr.kind.operands() {
                        if let SOp::Val(v) = op {
                            live.insert(v);
                        }
                    }
                }
            }
            // Phi dests are defined here, so they are not live-in.
            for instr in &block.instrs {
                if matches!(instr.kind, SKind::Phi(_)) {
                    if let Some(dest) = instr.dest {
                        live.remove(&dest);
                    }
                }
            }
            if live_out[&bid] != out {
                live_out.insert(bid, out);
                changed = true;
            }
            if live_in[&bid] != live {
                live_in.insert(bid, live);
                changed = true;
            }
        }
        if !changed {
            break;
        }
    }
    let _ = preds;
    // Intervals.
    #[derive(Clone)]
    struct Interval {
        val: ValId,
        start: usize,
        end: usize,
        hint: Option<&'static str>,
        crosses_call: bool,
        crosses_div: bool,
        crosses_shift: bool,
    }
    let mut starts: HashMap<ValId, usize> = HashMap::new();
    let mut ends: HashMap<ValId, usize> = HashMap::new();
    let mut hints: HashMap<ValId, &'static str> = HashMap::new();
    for (i, &param) in f.params.iter().enumerate() {
        starts.insert(param, 0);
        if i < 6 {
            hints.insert(param, ARG_REGS[i]);
        }
    }
    let mut call_positions: Vec<usize> = Vec::new();
    let mut div_positions: Vec<usize> = Vec::new();
    let mut shift_positions: Vec<usize> = Vec::new();
    // Use counts for call-argument register hints: a value
    // used only as call argument i wants ARG_REGS[i], saving
    // the parallel-copy move at the call.
    let mut use_count: HashMap<ValId, usize> = HashMap::new();
    for block in &f.blocks {
        for instr in &block.instrs {
            for op in instr.kind.operands() {
                if let SOp::Val(v) = op {
                    *use_count.entry(v).or_insert(0) += 1;
                }
            }
        }
        for op in block.term.operands() {
            if let SOp::Val(v) = op {
                *use_count.entry(v).or_insert(0) += 1;
            }
        }
    }
    for &bid in &order {
        let block = f.block(bid);
        for (i, instr) in block.instrs.iter().enumerate() {
            let p = instr_pos[&(bid, i)];
            if let Some(dest) = instr.dest {
                starts.insert(dest, p);
                ends.entry(dest).or_insert(p);
                match &instr.kind {
                    SKind::Call { .. }
                    | SKind::Builtin { .. }
                    | SKind::RtCall { .. }
                    | SKind::CastF64I64(_) => {
                        hints.insert(dest, "rax");
                    }
                    SKind::Binary { op, lhs, .. }
                        if matches!(
                            *op,
                            "+" | "-"
                                | "*"
                                | "&"
                                | "|"
                                | "^"
                                | "w+"
                                | "w-"
                                | "w*"
                                | "s+"
                                | "s-"
                                | "s*"
                        ) =>
                    {
                        // Two-address hint handled via preferred
                        // value below; no fixed register.
                        let _ = lhs;
                    }
                    _ => {}
                }
            }
            match &instr.kind {
                SKind::Call { tail: true, .. } => {}
                SKind::Call { .. }
                | SKind::PrintStr { .. }
                | SKind::RtCall { .. }
                | SKind::CastF64I64(_) => call_positions.push(p),
                SKind::Builtin { name, .. } if name.contains("print") || *name == "panic" => {
                    call_positions.push(p);
                }
                SKind::Binary { op, rhs, .. } => {
                    if matches!(*op, "/" | "%" | "mulhi") {
                        div_positions.push(p);
                    }
                    if matches!(*op, "<<" | ">>" | "w<<" | "w>>") && !matches!(rhs, SOp::Const(_)) {
                        shift_positions.push(p);
                    }
                }
                _ => {}
            }
            if let SKind::Call { args, .. } | SKind::RtCall { args, .. } = &instr.kind {
                for (i, arg) in args.iter().enumerate() {
                    if i < 6 {
                        if let SOp::Val(v) = arg {
                            if use_count.get(v).copied().unwrap_or(0) == 1 {
                                hints.entry(*v).or_insert(ARG_REGS[i]);
                            }
                        }
                    }
                }
            }
            if !matches!(instr.kind, SKind::Phi(_)) {
                for op in instr.kind.operands() {
                    if let SOp::Val(v) = op {
                        let e = ends.entry(v).or_insert(p);
                        *e = (*e).max(p);
                    }
                }
                // SpecChecked reads `taken` in its side-exit
                // after writing the dest, so taken's interval
                // must extend past the dest definition or the
                // allocator could reuse its register for dest.
                if let SKind::SpecChecked {
                    taken: SOp::Val(v), ..
                } = &instr.kind
                {
                    let e = ends.entry(*v).or_insert(p + 1);
                    *e = (*e).max(p + 1);
                }
            } else if let SKind::Phi(edges) = &instr.kind {
                for (pred, v) in edges {
                    if let SOp::Val(x) = v {
                        let use_pos = block_end.get(pred).copied().unwrap_or(p);
                        let e = ends.entry(*x).or_insert(use_pos);
                        *e = (*e).max(use_pos);
                    }
                }
            }
        }
        for op in block.term.operands() {
            if let SOp::Val(v) = op {
                let e = ends.entry(v).or_insert(block_end[&bid]);
                *e = (*e).max(block_end[&bid]);
                if matches!(block.term, STerm::Return(_)) {
                    hints.insert(v, "rax");
                }
            }
        }
        for v in &live_out[&bid] {
            let e = ends.entry(*v).or_insert(block_end[&bid]);
            *e = (*e).max(block_end[&bid]);
        }
        for v in &live_in[&bid] {
            // Live at block entry: the interval must start no
            // later than here, but it may end inside the block
            // (extending to block end would make loop phis
            // interfere with their own next-iteration values).
            starts.entry(*v).or_insert(block_start[&bid]);
            ends.entry(*v).or_insert(block_start[&bid]);
        }
    }
    // Preferred-value hints: phi dest prefers an operand's
    // register, copy dest prefers source, binary dest prefers
    // a dying lhs. Resolved at allocation time if that value
    // already has a register.
    let mut prefer_val: HashMap<ValId, ValId> = HashMap::new();
    for &bid in &order {
        for instr in &f.block(bid).instrs {
            if let Some(dest) = instr.dest {
                match &instr.kind {
                    SKind::Phi(edges) => {
                        if let Some((_, SOp::Val(v))) = edges.last() {
                            prefer_val.insert(dest, *v);
                        }
                    }
                    SKind::Copy(SOp::Val(v)) => {
                        prefer_val.insert(dest, *v);
                    }
                    SKind::Binary {
                        lhs: SOp::Val(v), ..
                    } => {
                        prefer_val.insert(dest, *v);
                    }
                    SKind::SpecChecked {
                        lhs: SOp::Val(v), ..
                    } => {
                        prefer_val.insert(dest, *v);
                    }
                    SKind::FBinary {
                        lhs: SOp::Val(v), ..
                    } => {
                        prefer_val.insert(dest, *v);
                    }
                    SKind::Select {
                        els: SOp::Val(v), ..
                    } => {
                        prefer_val.insert(dest, *v);
                    }
                    _ => {}
                }
            }
        }
    }
    let mut intervals: Vec<Interval> = starts
        .iter()
        .map(|(&val, &start)| {
            let end = ends.get(&val).copied().unwrap_or(start);
            Interval {
                val,
                start,
                end,
                hint: hints.get(&val).copied(),
                crosses_call: call_positions.iter().any(|&p| start < p && p < end),
                crosses_div: div_positions.iter().any(|&p| start < p && p < end),
                crosses_shift: shift_positions.iter().any(|&p| start < p && p < end),
            }
        })
        .collect();
    intervals.sort_by_key(|i| (i.start, i.val));

    let allowed = |iv: &Interval, reg: &str| -> bool {
        if iv.crosses_call && !CALLEE_REGS.contains(&reg) {
            return false;
        }
        if iv.crosses_div && matches!(reg, "rax" | "rdx") {
            return false;
        }
        if iv.crosses_shift && reg == "rcx" {
            return false;
        }
        true
    };

    // Coalescing pairs: (phi dest, operand) and (copy dest, src)
    // may share a register even when their linear intervals
    // overlap, because the overlap is the phi edge itself.
    let mut coalesce_pairs: HashSet<(ValId, ValId)> = HashSet::new();
    let mut use_positions: HashMap<ValId, Vec<(usize, BlockId, bool)>> = HashMap::new();
    for &bid in &order {
        let block = f.block(bid);
        for (i, instr) in block.instrs.iter().enumerate() {
            let p = instr_pos[&(bid, i)];
            match &instr.kind {
                SKind::Phi(edges) => {
                    if let Some(dest) = instr.dest {
                        for (_, v) in edges {
                            if let SOp::Val(x) = v {
                                coalesce_pairs.insert((dest, *x));
                                coalesce_pairs.insert((*x, dest));
                                use_positions.entry(*x).or_default().push((p, bid, true));
                            }
                        }
                    }
                }
                SKind::Copy(SOp::Val(src)) => {
                    if let Some(dest) = instr.dest {
                        coalesce_pairs.insert((dest, *src));
                        coalesce_pairs.insert((*src, dest));
                    }
                    use_positions.entry(*src).or_default().push((p, bid, false));
                }
                _ => {
                    for op in instr.kind.operands() {
                        if let SOp::Val(v) = op {
                            use_positions.entry(v).or_default().push((p, bid, false));
                        }
                    }
                }
            }
        }
        for op in block.term.operands() {
            if let SOp::Val(v) = op {
                use_positions
                    .entry(v)
                    .or_default()
                    .push((block_end[&bid], bid, false));
            }
        }
    }
    // Blocks that can reach a given block (for loop-body checks).
    let can_reach = |from: BlockId, to: BlockId, f: &SFunction| -> bool {
        let mut stack = vec![from];
        let mut seen = HashSet::new();
        while let Some(x) = stack.pop() {
            if x == to {
                return true;
            }
            if seen.insert(x) && f.blocks.iter().any(|b| b.id == x) {
                stack.extend(f.block(x).term.successors());
            }
        }
        false
    };
    let def_block_of: HashMap<ValId, BlockId> = {
        let mut map = HashMap::new();
        for &bid in &order {
            for instr in &f.block(bid).instrs {
                if let Some(dest) = instr.dest {
                    map.insert(dest, bid);
                }
            }
        }
        map
    };

    let mut locs: HashMap<ValId, Loc> = HashMap::new();
    let mut active: Vec<(usize, ValId, &'static str)> = Vec::new(); // end, val, reg
    let mut spill_count = 0u32;
    for iv in &intervals {
        active.retain(|(end, _, _)| *end > iv.start);
        let used: HashSet<&str> = active.iter().map(|(_, _, r)| *r).collect();
        let mut pool: Vec<&'static str> = Vec::new();
        // Prefer caller-saved for short intervals (no push/pop),
        // callee-saved when crossing calls.
        if iv.crosses_call {
            pool.extend(CALLEE_REGS);
        } else {
            pool.extend(CALLER_REGS);
            pool.extend(CALLEE_REGS);
        }
        let hint_reg = iv.hint.or_else(|| {
            prefer_val
                .get(&iv.val)
                .and_then(|pv| locs.get(pv))
                .and_then(|loc| match loc {
                    Loc::Reg(r) => Some(*r),
                    _ => None,
                })
        });
        let mut chosen: Option<&'static str> = None;
        if let Some(h) = hint_reg {
            if allowed(iv, h) && !used.contains(h) {
                chosen = Some(h);
            }
        }
        if chosen.is_none() {
            chosen = pool
                .iter()
                .copied()
                .find(|r| allowed(iv, r) && !used.contains(r));
        }
        // Phi/copy coalescing: steal the hint register from a
        // coalesce partner whose old value is dead after this
        // definition (uses after here are only the phi edge or
        // outside the loop, where the new value is wanted).
        if chosen.is_none() {
            if let Some(h) = hint_reg {
                if allowed(iv, h) {
                    if let Some(idx) = active
                        .iter()
                        .position(|(_, v, r)| *r == h && coalesce_pairs.contains(&(iv.val, *v)))
                    {
                        let partner = active[idx].1;
                        let partner_block = def_block_of.get(&partner).copied();
                        let safe = use_positions
                            .get(&partner)
                            .map(|uses| {
                                uses.iter().all(|&(use_pos, use_block, is_phi_edge)| {
                                    is_phi_edge
                                        || use_pos <= iv.start
                                        || partner_block
                                            .map(|pb| !can_reach(use_block, pb, f))
                                            .unwrap_or(true)
                                })
                            })
                            .unwrap_or(true);
                        if safe {
                            let (partner_end, _, _) = active.remove(idx);
                            locs.insert(iv.val, Loc::Reg(h));
                            active.push((partner_end.max(iv.end), iv.val, h));
                            continue;
                        }
                    }
                }
            }
        }
        match chosen {
            Some(reg) => {
                locs.insert(iv.val, Loc::Reg(reg));
                active.push((iv.end, iv.val, reg));
            }
            None => {
                // Spill the active interval with the farthest
                // end if that frees a usable register and it
                // ends after this interval; else spill this one.
                let victim = active
                    .iter()
                    .enumerate()
                    .filter(|(_, (end, _, reg))| *end > iv.end && allowed(iv, reg))
                    .max_by_key(|(_, (end, _, _))| *end)
                    .map(|(i, _)| i);
                match victim {
                    Some(i) => {
                        let (_, victim_val, reg) = active.remove(i);
                        locs.insert(victim_val, Loc::Spill(spill_count));
                        spill_count += 1;
                        locs.insert(iv.val, Loc::Reg(reg));
                        active.push((iv.end, iv.val, reg));
                    }
                    None => {
                        locs.insert(iv.val, Loc::Spill(spill_count));
                        spill_count += 1;
                    }
                }
            }
        }
    }
    let used_callee: Vec<&'static str> = CALLEE_REGS
        .iter()
        .copied()
        .filter(|r| locs.values().any(|l| *l == Loc::Reg(r)))
        .collect();
    Allocation {
        locs,
        spill_count,
        used_callee,
    }
}

/// Signed magic for division by a positive constant > 1 that
/// is not a power of two (Hacker's Delight `divs` for the
/// positive case; negative divisors negate the quotient).
/// Quotient sequence: `q = mulhi(M, x); if M < 0 { q += x }
/// q >>= s (arithmetic); if x < 0 { q += 1 }`.
fn magic_div_positive(d: i64) -> (i64, u32) {
    debug_assert!(d > 1 && (d & (d - 1)) != 0);
    let ad = d as u128;
    let t: u128 = 1 << 63;
    let anc = t - 1 - ((t - 1) % ad);
    let mut p: u32 = 63;
    let mut q1 = t / anc;
    let mut r1 = t - q1 * anc;
    let mut q2 = t / ad;
    let mut r2 = t - q2 * ad;
    loop {
        p += 1;
        q1 *= 2;
        r1 *= 2;
        if r1 >= anc {
            q1 += 1;
            r1 -= anc;
        }
        q2 *= 2;
        r2 *= 2;
        if r2 >= ad {
            q2 += 1;
            r2 -= ad;
        }
        let delta = ad - r2;
        if !(q1 < delta || (q1 == delta && r1 == 0)) {
            break;
        }
    }
    let m = (q2 + 1) as u64;
    (m as i64, p - 64)
}

struct Codegen<'a> {
    f: &'a SFunction,
    fn_idx: usize,
    alloc: Allocation,
    out: String,
    /// Frame offsets (negative from rbp) for spill slots and
    /// memory-cell slots.
    spill_base: i64,
    cell_base: i64,
    frame_sub: i64,
    /// Comparison values fused into their branch.
    fused: HashSet<ValId>,
    defs: HashMap<ValId, (BlockId, usize)>,
    /// Edge blocks for phi moves on critical edges.
    edge_blocks: HashMap<(BlockId, BlockId), String>,
    trap_messages: Vec<String>,
    /// Values proven >= 0 (sign-correction elision in div/mod).
    nonneg: HashSet<ValId>,
    /// True when the frame needs rbp (spills/cells/stack args).
    use_frame: bool,
    /// Unique local label counter for inline sequences.
    next_label: u32,
}

impl<'a> Codegen<'a> {
    fn line(&mut self, text: &str) {
        self.out.push_str("    ");
        self.out.push_str(text);
        self.out.push('\n');
    }

    fn label(&mut self, text: &str) {
        self.out.push_str(text);
        self.out.push_str(":\n");
    }

    fn block_label(&self, block: BlockId) -> String {
        format!(".Lpr{}_bb{}", self.fn_idx, block)
    }

    fn loc_of(&self, val: ValId) -> Loc {
        match self.alloc.locs.get(&val) {
            Some(Loc::Spill(slot)) => {
                Loc::Mem(format!("{}(%rbp)", self.spill_base - 8 * (*slot as i64)))
            }
            Some(loc) => loc.clone(),
            None => Loc::Mem(format!("{}(%rbp)", self.spill_base)),
        }
    }

    fn cell_mem(&self, slot: u32) -> String {
        format!("{}(%rbp)", self.cell_base - 8 * (slot as i64))
    }

    /// Load an operand into `reg` (no-op if already there).
    fn load_op(&mut self, op: SOp, reg: &str) {
        match op {
            SOp::Const(c) => {
                if c == 0 {
                    self.line(&format!("xor %{reg}, %{reg}"));
                } else if i32::try_from(c).is_ok() {
                    self.line(&format!("mov ${c}, %{reg}"));
                } else {
                    self.line(&format!("movabs ${c}, %{reg}"));
                }
            }
            SOp::Val(v) => match self.loc_of(v) {
                Loc::Reg(r) if r == reg => {}
                Loc::Reg(r) => self.line(&format!("mov %{r}, %{reg}")),
                Loc::Mem(m) => self.line(&format!("mov {m}, %{reg}")),
                Loc::Spill(_) => unreachable!(),
            },
        }
    }

    /// Like `load_op` but never clobbers EFLAGS: constant 0
    /// loads with `mov`, not `xor`. For use between a compare
    /// and a cmov/setcc consuming its flags.
    fn load_op_keep_flags(&mut self, op: SOp, reg: &str) {
        match op {
            SOp::Const(0) => self.line(&format!("mov $0, %{reg}")),
            _ => self.load_op(op, reg),
        }
    }

    /// Assembly source operand for use as an instruction source
    /// (imm32 / register / memory). Returns None for a big
    /// constant that must be loaded into a scratch first.
    fn src_operand(&self, op: SOp) -> Option<String> {
        match op {
            SOp::Const(c) => {
                if i32::try_from(c).is_ok() {
                    Some(format!("${c}"))
                } else {
                    None
                }
            }
            SOp::Val(v) => match self.loc_of(v) {
                Loc::Reg(r) => Some(format!("%{r}")),
                Loc::Mem(m) => Some(m),
                Loc::Spill(_) => unreachable!(),
            },
        }
    }

    fn store_reg(&mut self, reg: &str, dest: &Loc) {
        match dest {
            Loc::Reg(r) if *r == reg => {}
            Loc::Reg(r) => self.line(&format!("mov %{reg}, %{r}")),
            Loc::Mem(m) => self.line(&format!("mov %{reg}, {m}")),
            Loc::Spill(_) => unreachable!(),
        }
    }

    fn move_op_to_loc(&mut self, op: SOp, dest: &Loc) {
        match (op, dest) {
            (SOp::Val(v), _) => {
                let src = self.loc_of(v);
                if src == *dest {
                    return;
                }
                match (&src, dest) {
                    (Loc::Reg(r), _) => {
                        let r = *r;
                        self.store_reg(r, dest);
                    }
                    (Loc::Mem(m), Loc::Reg(r)) => {
                        let (m, r) = (m.clone(), *r);
                        self.line(&format!("mov {m}, %{r}"));
                    }
                    (Loc::Mem(_), Loc::Mem(_)) => {
                        self.load_op(op, "r11");
                        self.store_reg("r11", dest);
                    }
                    _ => unreachable!(),
                }
            }
            (SOp::Const(c), Loc::Reg(r)) => {
                let r = *r;
                self.load_op(SOp::Const(c), r);
            }
            (SOp::Const(c), Loc::Mem(m)) => {
                if i32::try_from(c).is_ok() {
                    let m = m.clone();
                    self.line(&format!("movq ${c}, {m}"));
                } else {
                    self.load_op(SOp::Const(c), "r11");
                    self.store_reg("r11", dest);
                }
            }
            _ => unreachable!(),
        }
    }

    /// Parallel copy: moves are (dest, source) pairs executed
    /// as if simultaneously. r11 breaks cycles.
    fn parallel_copy(&mut self, moves: Vec<(Loc, SOp)>) {
        // Resolve sources to locations/constants, drop no-ops.
        #[derive(Clone, PartialEq)]
        enum Src {
            Loc(Loc),
            Const(i64),
        }
        let mut pending: Vec<(Loc, Src)> = Vec::new();
        for (dest, op) in moves {
            let src = match op {
                SOp::Const(c) => Src::Const(c),
                SOp::Val(v) => Src::Loc(self.loc_of(v)),
            };
            if src != Src::Loc(dest.clone()) {
                pending.push((dest, src));
            }
        }
        while !pending.is_empty() {
            // Emit a move whose dest is not a pending source.
            let idx = pending.iter().position(|(dest, _)| {
                !pending
                    .iter()
                    .any(|(_, src)| *src == Src::Loc(dest.clone()))
            });
            match idx {
                Some(i) => {
                    let (dest, src) = pending.remove(i);
                    match src {
                        Src::Const(c) => self.move_op_to_loc(SOp::Const(c), &dest),
                        Src::Loc(Loc::Reg(r)) => self.store_reg(r, &dest),
                        Src::Loc(Loc::Mem(m)) => match &dest {
                            Loc::Reg(r) => {
                                let r = *r;
                                self.line(&format!("mov {m}, %{r}"));
                            }
                            Loc::Mem(_) => {
                                self.line(&format!("mov {m}, %r11"));
                                self.store_reg("r11", &dest);
                            }
                            Loc::Spill(_) => unreachable!(),
                        },
                        Src::Loc(Loc::Spill(_)) => unreachable!(),
                    }
                }
                None => {
                    // Cycle: save one dest in r11 and rewrite
                    // sources that referenced it.
                    let saved = pending[0].0.clone();
                    match &saved {
                        Loc::Reg(r) => {
                            let r = *r;
                            self.line(&format!("mov %{r}, %r11"));
                        }
                        Loc::Mem(m) => {
                            let m = m.clone();
                            self.line(&format!("mov {m}, %r11"));
                        }
                        Loc::Spill(_) => unreachable!(),
                    }
                    for (_, src) in &mut pending {
                        if *src == Src::Loc(saved.clone()) {
                            *src = Src::Loc(Loc::Reg("r11"));
                        }
                    }
                }
            }
        }
    }

    fn trap_jump(&mut self, label: &str) {
        self.line(&format!("jmp {label}"));
    }
}

fn is_comparison(op: &str) -> bool {
    matches!(op, "==" | "!=" | "<" | "<=" | ">" | ">=")
}

fn cc_for(op: &str) -> &'static str {
    match op {
        "==" => "e",
        "!=" => "ne",
        "<" => "l",
        "<=" => "le",
        ">" => "g",
        _ => "ge",
    }
}

impl<'a> Codegen<'a> {
    /// Emit `cmp rhs, lhs` (flags for lhs ? rhs).
    fn emit_cmp(&mut self, lhs: SOp, rhs: SOp) {
        // lhs into r10 unless it is already a register that is
        // not clobbered by loading a big rhs constant into r11.
        let lhs_reg: String = match lhs {
            SOp::Val(v) => match self.loc_of(v) {
                Loc::Reg(r) => r.to_string(),
                _ => {
                    self.load_op(lhs, "r10");
                    "r10".to_string()
                }
            },
            SOp::Const(_) => {
                self.load_op(lhs, "r10");
                "r10".to_string()
            }
        };
        match self.src_operand(rhs) {
            Some(src) => self.line(&format!("cmp {src}, %{lhs_reg}")),
            None => {
                self.load_op(rhs, "r11");
                self.line(&format!("cmp %r11, %{lhs_reg}"));
            }
        }
    }

    fn emit_binary(&mut self, dest: Option<ValId>, op: &str, lhs: SOp, rhs: SOp) {
        let dest_loc = dest.map(|d| self.loc_of(d));
        if is_comparison(op) {
            self.emit_cmp(lhs, rhs);
            if let Some(dest_loc) = dest_loc {
                let work = match &dest_loc {
                    Loc::Reg(r) => *r,
                    _ => "r10",
                };
                self.line(&format!("mov $0, %{work}"));
                self.line(&format!("set{} %{}", cc_for(op), byte_reg(work)));
                self.store_reg(work, &dest_loc);
            }
            return;
        }
        match op {
            "mulhi" => {
                let Some(dest_loc) = dest_loc else { return };
                // rhs into r10 if it would be clobbered, lhs to rax.
                let rhs_reg: &'static str = match rhs {
                    SOp::Val(v) => match self.loc_of(v) {
                        Loc::Reg(r) if r != "rax" && r != "rdx" => r,
                        _ => {
                            self.load_op(rhs, "r10");
                            "r10"
                        }
                    },
                    SOp::Const(_) => {
                        self.load_op(rhs, "r10");
                        "r10"
                    }
                };
                self.load_op(lhs, "rax");
                self.line(&format!("imul %{rhs_reg}"));
                self.store_reg("rdx", &dest_loc);
                return;
            }
            "lshr" => {
                let Some(dest_loc) = dest_loc else { return };
                if let SOp::Const(c) = rhs {
                    let work: &'static str = match &dest_loc {
                        Loc::Reg(r) => r,
                        _ => "r10",
                    };
                    self.load_op(lhs, work);
                    if c != 0 {
                        self.line(&format!("shr ${c}, %{work}"));
                    }
                    self.store_reg(work, &dest_loc);
                }
                return;
            }
            "/" | "%" => {
                self.emit_divmod(dest_loc, op == "%", lhs, rhs);
                return;
            }
            "<<" | ">>" | "w<<" | "w>>" => {
                self.emit_shift(dest_loc, op, lhs, rhs);
                return;
            }
            _ => {}
        }
        // Arithmetic / bitwise two-address form.
        let Some(dest_loc) = dest_loc else { return };
        // If dest register currently holds rhs (and lhs is a
        // different value), work in r10 to avoid clobbering rhs
        // before the operation reads it.
        let dest_is_rhs = match (rhs, &dest_loc) {
            (SOp::Val(v), Loc::Reg(r)) => self.loc_of(v) == Loc::Reg(r) && lhs != rhs,
            _ => false,
        };
        let work: &'static str = match &dest_loc {
            Loc::Reg(r) if !dest_is_rhs => r,
            _ => "r10",
        };
        // Wrapping add/sub by a constant, and wrapping add
        // of two registers, are single `lea`s straight into
        // the destination: no separate load of lhs, and lea
        // reads both operands before writing, so dest may
        // alias either. This is the recursion-argument shape
        // (`lea -1(%rbx), %rdi; call`) once overflow elision
        // has proven the subtraction wrapping.
        if matches!(op, "w+" | "w-" | "s+" | "s-") {
            if let SOp::Const(c) = rhs {
                let disp = if matches!(op, "w+" | "s+") {
                    c
                } else {
                    c.checked_neg().unwrap_or(i64::MIN)
                };
                if i32::try_from(disp).is_ok() {
                    if let SOp::Val(v) = lhs {
                        if let Loc::Reg(src) = self.loc_of(v) {
                            match &dest_loc {
                                Loc::Reg(d) => {
                                    let (src, d) = (src, *d);
                                    self.line(&format!("lea {disp}(%{src}), %{d}"));
                                }
                                Loc::Mem(_) => {
                                    self.line(&format!("lea {disp}(%{src}), %r10"));
                                    self.store_reg("r10", &dest_loc);
                                }
                                Loc::Spill(_) => unreachable!(),
                            }
                            return;
                        }
                    }
                }
            }
            if matches!(op, "w+" | "s+") {
                if let (SOp::Val(a), SOp::Val(b)) = (lhs, rhs) {
                    if let (Loc::Reg(ra), Loc::Reg(rb), Loc::Reg(d)) =
                        (self.loc_of(a), self.loc_of(b), &dest_loc)
                    {
                        let (ra, rb, d) = (ra, rb, *d);
                        self.line(&format!("lea (%{ra},%{rb}), %{d}"));
                        return;
                    }
                }
            }
        }
        self.load_op(lhs, work);
        let asm_op = match op {
            "+" | "w+" | "s+" => "add",
            "-" | "w-" | "s-" => "sub",
            "*" | "w*" | "s*" => "imul",
            "&" => "and",
            "|" => "or",
            "^" => "xor",
            _ => unreachable!(),
        };
        // Multiply by a small constant via lea (wrapping only;
        // checked multiply needs imul's overflow flag).
        if op == "w*" {
            if let SOp::Const(c) = rhs {
                match c {
                    3 | 5 | 9 => {
                        self.line(&format!("lea (%{work},%{work},{}), %{work}", c - 1));
                        self.store_reg(work, &dest_loc);
                        return;
                    }
                    _ if c > 0 && (c & (c - 1)) == 0 && c < (1 << 62) => {
                        let shift = c.trailing_zeros();
                        self.line(&format!("shl ${shift}, %{work}"));
                        self.store_reg(work, &dest_loc);
                        return;
                    }
                    _ => {}
                }
            }
        }
        match self.src_operand(rhs) {
            Some(src) => self.line(&format!("{asm_op} {src}, %{work}")),
            None => {
                self.load_op(rhs, "r11");
                self.line(&format!("{asm_op} %r11, %{work}"));
            }
        }
        if matches!(op, "+" | "-" | "*") {
            self.line("jo .Lpr_trap_overflow");
        }
        self.store_reg(work, &dest_loc);
    }

    /// Speculated checked op: wrapping result, overflow trap
    /// only when the arm was taken. Hot path is the op plus
    /// a never-taken `jno` over the side-exit taken test.
    /// For a small-constant `*`/`+`/`-` the result comes
    /// from `lea` (1-cycle, flag-preserving) while the
    /// overflow check runs on a scratch copy off the result
    /// dependency chain.
    fn emit_spec_checked(
        &mut self,
        dest: Option<ValId>,
        op: &str,
        lhs: SOp,
        rhs: SOp,
        taken: SOp,
        invert: bool,
    ) {
        let dest_loc = dest.map(|d| self.loc_of(d));
        let Some(dest_loc) = dest_loc else { return };
        // Work in r10 when dest currently holds rhs (and lhs
        // is a different value), mirroring emit_binary. The
        // allocator keeps `taken` out of the dest register
        // (its interval extends past this instruction), and
        // r10/r11 are reserved scratch, so the side-exit
        // test still reads the original taken value.
        let dest_is_rhs = match (rhs, &dest_loc) {
            (SOp::Val(v), Loc::Reg(r)) => self.loc_of(v) == Loc::Reg(r) && lhs != rhs,
            _ => false,
        };
        let work: &'static str = match &dest_loc {
            Loc::Reg(r) if !dest_is_rhs => r,
            _ => "r10",
        };
        let lea_form = match (op, rhs) {
            ("*", SOp::Const(c)) if matches!(c, 3 | 5 | 9) => Some(c),
            ("+" | "-", SOp::Const(c)) if i32::try_from(c).is_ok() && c != i64::from(i32::MIN) => {
                Some(c)
            }
            _ => None,
        };
        if let Some(c) = lea_form {
            self.load_op(lhs, work);
            // Overflow check on a scratch copy; lea and mov
            // preserve the flags it sets.
            if work != "r11" {
                self.line(&format!("mov %{work}, %r11"));
            }
            match op {
                "*" => self.line(&format!("imul ${c}, %r11")),
                "+" => self.line(&format!("add ${c}, %r11")),
                _ => self.line(&format!("sub ${c}, %r11")),
            }
            match op {
                "*" => self.line(&format!("lea (%{work},%{work},{}), %{work}", c - 1)),
                "+" => self.line(&format!("lea {c}(%{work}), %{work}")),
                _ => self.line(&format!("lea {}(%{work}), %{work}", -c)),
            }
        } else if op == "neg" {
            self.load_op(lhs, work);
            self.line(&format!("neg %{work}"));
        } else {
            self.load_op(lhs, work);
            let asm_op = match op {
                "+" => "add",
                "-" => "sub",
                _ => "imul",
            };
            match self.src_operand(rhs) {
                Some(src) => self.line(&format!("{asm_op} {src}, %{work}")),
                None => {
                    self.load_op(rhs, "r11");
                    self.line(&format!("{asm_op} %r11, %{work}"));
                }
            }
        }
        // Side-exit: overflowed and arm taken -> trap;
        // overflowed on the untaken arm -> discard result.
        let done = self.fresh_label("specdone");
        self.line(&format!("jno {done}"));
        self.emit_cmp(taken, SOp::Const(0));
        if invert {
            self.line(&format!("jne {done}"));
        } else {
            self.line(&format!("je {done}"));
        }
        self.line("jmp .Lpr_trap_overflow");
        self.label(&done);
        self.store_reg(work, &dest_loc);
    }

    fn emit_shift(&mut self, dest_loc: Option<Loc>, op: &str, lhs: SOp, rhs: SOp) {
        let Some(dest_loc) = dest_loc else { return };
        let wrapping = op.starts_with('w');
        let asm_op = if op.ends_with("<<") { "shl" } else { "sar" };
        match rhs {
            SOp::Const(c) => {
                if !wrapping && !(0..64).contains(&c) {
                    self.trap_jump(".Lpr_trap_shift");
                    return;
                }
                let amount = if wrapping { c & 63 } else { c };
                let work: &'static str = match &dest_loc {
                    Loc::Reg(r) => r,
                    _ => "r10",
                };
                self.load_op(lhs, work);
                if amount != 0 {
                    self.line(&format!("{asm_op} ${amount}, %{work}"));
                }
                self.store_reg(work, &dest_loc);
            }
            SOp::Val(_) => {
                // Amount into r10, range-check, then rcx.
                self.load_op(rhs, "r10");
                if wrapping {
                    self.line("and $63, %r10");
                } else {
                    self.line("cmp $64, %r10");
                    self.line("jae .Lpr_trap_shift");
                }
                let work: &'static str = match &dest_loc {
                    Loc::Reg(r) if *r != "rcx" => r,
                    _ => "r11",
                };
                self.load_op(lhs, work);
                self.line("mov %r10, %rcx");
                self.line(&format!("{asm_op} %cl, %{work}"));
                self.store_reg(work, &dest_loc);
            }
        }
    }

    fn is_nonneg(&self, op: SOp) -> bool {
        match op {
            SOp::Const(c) => c >= 0,
            SOp::Val(v) => self.nonneg.contains(&v),
        }
    }

    fn emit_divmod(&mut self, dest_loc: Option<Loc>, is_mod: bool, lhs: SOp, rhs: SOp) {
        let Some(dest_loc) = dest_loc else { return };
        if let SOp::Const(d) = rhs {
            if d == 0 {
                self.trap_jump(".Lpr_trap_div0");
                return;
            }
            if d == 1 {
                if is_mod {
                    self.move_op_to_loc(SOp::Const(0), &dest_loc);
                } else {
                    self.move_op_to_loc(lhs, &dest_loc);
                }
                return;
            }
            if d == -1 {
                if is_mod {
                    self.move_op_to_loc(SOp::Const(0), &dest_loc);
                } else {
                    // Checked negation: INT_MIN / -1 traps.
                    let work: &'static str = match &dest_loc {
                        Loc::Reg(r) => r,
                        _ => "r10",
                    };
                    self.load_op(lhs, work);
                    self.line(&format!("neg %{work}"));
                    self.line("jo .Lpr_trap_overflow");
                    self.store_reg(work, &dest_loc);
                }
                return;
            }
            let ad = d.unsigned_abs();
            if ad.is_power_of_two() {
                self.emit_divmod_pow2(&dest_loc, is_mod, lhs, d);
                return;
            }
            // Magic multiplication, no idiv.
            // Preserve x in r11, magic in r10, product high in rdx.
            self.load_op(lhs, "r11");
            let (magic, shift) = magic_div_positive(ad as i64);
            self.line(&format!("movabs ${magic}, %r10"));
            self.line("mov %r11, %rax");
            self.line("imul %r10"); // rdx:rax = rax * r10
            if magic < 0 {
                self.line("add %r11, %rdx");
            }
            if shift > 0 {
                self.line(&format!("sar ${shift}, %rdx"));
            }
            if !self.is_nonneg(lhs) {
                // q += (x < 0) ? 1 : 0
                self.line("mov %r11, %rax");
                self.line("shr $63, %rax");
                self.line("add %rax, %rdx");
            }
            if d < 0 {
                self.line("neg %rdx");
            }
            if is_mod {
                // r = x - q * d
                if i32::try_from(d).is_ok() {
                    self.line(&format!("imul ${d}, %rdx"));
                } else {
                    self.line(&format!("movabs ${d}, %r10"));
                    self.line("imul %r10, %rdx");
                }
                self.line("mov %r11, %rax");
                self.line("sub %rdx, %rax");
                self.store_reg("rax", &dest_loc);
            } else {
                self.store_reg("rdx", &dest_loc);
            }
            return;
        }
        // General idiv path with trap checks.
        self.load_op(rhs, "r10");
        self.line("test %r10, %r10");
        self.line("je .Lpr_trap_div0");
        self.load_op(lhs, "rax");
        // INT_MIN / -1 overflow check.
        self.line("cmp $-1, %r10");
        self.line("jne 1f");
        self.line("movabs $-9223372036854775808, %r11");
        self.line("cmp %r11, %rax");
        self.line("je .Lpr_trap_overflow");
        self.label("1");
        self.line("cqto");
        self.line("idiv %r10");
        self.store_reg(if is_mod { "rdx" } else { "rax" }, &dest_loc);
    }

    fn emit_divmod_pow2(&mut self, dest_loc: &Loc, is_mod: bool, lhs: SOp, d: i64) {
        let k = d.unsigned_abs().trailing_zeros();
        // q = (x + ((x >> 63) & (2^k - 1))) >> k, negated for d < 0.
        self.load_op(lhs, "r11"); // preserve x
        self.line("mov %r11, %rax");
        if !self.is_nonneg(lhs) {
            self.line("mov %r11, %r10");
            self.line("sar $63, %r10");
            if k > 0 {
                self.line(&format!("and ${}, %r10", (1i64 << k) - 1));
            }
            self.line("add %r10, %rax");
        }
        if k > 0 {
            self.line(&format!("sar ${k}, %rax"));
        }
        if d < 0 {
            self.line("neg %rax");
        }
        if is_mod {
            if i32::try_from(d).is_ok() {
                self.line(&format!("imul ${d}, %rax"));
            } else {
                self.line(&format!("movabs ${d}, %r10"));
                self.line("imul %r10, %rax");
            }
            self.line("mov %r11, %r10");
            self.line("sub %rax, %r10");
            self.store_reg("r10", dest_loc);
        } else {
            self.store_reg("rax", dest_loc);
        }
    }
}

impl<'a> Codegen<'a> {
    fn fresh_label(&mut self, hint: &str) -> String {
        let label = format!(".Lpr{}_{}_{}", self.fn_idx, hint, self.next_label);
        self.next_label += 1;
        label
    }

    /// Load f64 bits operand into an xmm register.
    fn load_f64(&mut self, op: SOp, xmm: &str) {
        match op {
            SOp::Const(c) => {
                self.load_op(SOp::Const(c), "r11");
                self.line(&format!("movq %r11, %{xmm}"));
            }
            SOp::Val(v) => match self.loc_of(v) {
                Loc::Reg(r) => self.line(&format!("movq %{r}, %{xmm}")),
                Loc::Mem(m) => self.line(&format!("movq {m}, %{xmm}")),
                Loc::Spill(_) => unreachable!(),
            },
        }
    }

    /// Arena-range guard: jump to `bad` when r10 does not
    /// point inside the bump arena (scalar word, stale ptr).
    fn emit_arena_guard(&mut self, bad: &str) {
        self.line("cmp pr_arena_base(%rip), %r10");
        self.line(&format!("jb {bad}"));
        self.line("cmp pr_arena_cur(%rip), %r10");
        self.line(&format!("jae {bad}"));
    }

    fn emit_instr(&mut self, instr: &SInstr) {
        if let Some(dest) = instr.dest {
            if self.fused.contains(&dest) {
                return;
            }
        }
        let dest_loc = instr.dest.map(|d| self.loc_of(d));
        match &instr.kind {
            SKind::Phi(_) => {}
            SKind::Copy(a) => {
                if let Some(dest_loc) = dest_loc {
                    self.move_op_to_loc(*a, &dest_loc);
                }
            }
            SKind::Binary { op, lhs, rhs } => {
                self.emit_binary(instr.dest, op, *lhs, *rhs);
            }
            SKind::SpecChecked {
                op,
                lhs,
                rhs,
                taken,
                invert,
            } => {
                self.emit_spec_checked(instr.dest, op, *lhs, *rhs, *taken, *invert);
            }
            SKind::Unary { op, arg } => {
                if let Some(dest_loc) = dest_loc {
                    let work: &'static str = match &dest_loc {
                        Loc::Reg(r) => r,
                        _ => "r10",
                    };
                    match *op {
                        "-" => {
                            self.load_op(*arg, work);
                            self.line(&format!("neg %{work}"));
                            self.line("jo .Lpr_trap_overflow");
                        }
                        "w-" | "s-" => {
                            self.load_op(*arg, work);
                            self.line(&format!("neg %{work}"));
                        }
                        _ => {
                            // Logical not on a 0/1 bool.
                            self.emit_cmp(*arg, SOp::Const(0));
                            self.line(&format!("mov $0, %{work}"));
                            self.line(&format!("sete %{}", byte_reg(work)));
                        }
                    }
                    self.store_reg(work, &dest_loc);
                }
            }
            SKind::CastBool(a) => {
                if let Some(dest_loc) = dest_loc {
                    let work: &'static str = match &dest_loc {
                        Loc::Reg(r) => r,
                        _ => "r10",
                    };
                    self.emit_cmp(*a, SOp::Const(0));
                    self.line(&format!("mov $0, %{work}"));
                    self.line(&format!("setne %{}", byte_reg(work)));
                    self.store_reg(work, &dest_loc);
                }
            }
            SKind::CastChar(a) => {
                if let Some(dest_loc) = dest_loc {
                    let work: &'static str = match &dest_loc {
                        Loc::Reg(r) => r,
                        _ => "r10",
                    };
                    self.load_op(*a, work);
                    self.line(&format!("cmp $1114111, %{work}"));
                    self.line("ja .Lpr_trap_char");
                    self.line(&format!("lea -55296(%{work}), %r11"));
                    self.line("cmp $2047, %r11");
                    self.line("jbe .Lpr_trap_char");
                    self.store_reg(work, &dest_loc);
                }
            }
            SKind::Lea(slot) => {
                if let Some(dest_loc) = dest_loc {
                    let mem = self.cell_mem(*slot);
                    match &dest_loc {
                        Loc::Reg(r) => {
                            let r = *r;
                            self.line(&format!("lea {mem}, %{r}"));
                        }
                        Loc::Mem(_) => {
                            self.line(&format!("lea {mem}, %r10"));
                            self.store_reg("r10", &dest_loc);
                        }
                        Loc::Spill(_) => unreachable!(),
                    }
                }
            }
            SKind::LoadSlot(slot) => {
                if let Some(dest_loc) = dest_loc {
                    let mem = self.cell_mem(*slot);
                    match &dest_loc {
                        Loc::Reg(r) => {
                            let r = *r;
                            self.line(&format!("mov {mem}, %{r}"));
                        }
                        Loc::Mem(_) => {
                            self.line(&format!("mov {mem}, %r10"));
                            self.store_reg("r10", &dest_loc);
                        }
                        Loc::Spill(_) => unreachable!(),
                    }
                }
            }
            SKind::StoreSlot { slot, value } => {
                let mem = self.cell_mem(*slot);
                self.move_op_to_loc(*value, &Loc::Mem(mem));
            }
            SKind::LoadMem(ptr) => {
                if let Some(dest_loc) = dest_loc {
                    let ptr_reg: &'static str = match ptr {
                        SOp::Val(v) => match self.loc_of(*v) {
                            Loc::Reg(r) => r,
                            _ => {
                                self.load_op(*ptr, "r10");
                                "r10"
                            }
                        },
                        SOp::Const(_) => {
                            self.load_op(*ptr, "r10");
                            "r10"
                        }
                    };
                    match &dest_loc {
                        Loc::Reg(r) => {
                            let r = *r;
                            self.line(&format!("mov (%{ptr_reg}), %{r}"));
                        }
                        Loc::Mem(_) => {
                            self.line(&format!("mov (%{ptr_reg}), %r11"));
                            self.store_reg("r11", &dest_loc);
                        }
                        Loc::Spill(_) => unreachable!(),
                    }
                }
            }
            SKind::StoreMem { ptr, value } => {
                let ptr_reg: &'static str = match ptr {
                    SOp::Val(v) => match self.loc_of(*v) {
                        Loc::Reg(r) => r,
                        _ => {
                            self.load_op(*ptr, "r10");
                            "r10"
                        }
                    },
                    SOp::Const(_) => {
                        self.load_op(*ptr, "r10");
                        "r10"
                    }
                };
                // Value must not be loaded into the pointer reg.
                match self.src_operand(*value) {
                    Some(src) if src != format!("%{ptr_reg}") || matches!(value, SOp::Const(_)) => {
                        // mem-to-mem is not encodable.
                        if src.contains("(%rbp)") {
                            self.load_op(*value, "r11");
                            self.line(&format!("mov %r11, (%{ptr_reg})"));
                        } else {
                            self.line(&format!("movq {src}, (%{ptr_reg})"));
                        }
                    }
                    _ => {
                        self.load_op(*value, "r11");
                        self.line(&format!("mov %r11, (%{ptr_reg})"));
                    }
                }
            }
            SKind::Select { cond, then, els } => {
                if let Some(dest_loc) = dest_loc {
                    let work: &'static str = match &dest_loc {
                        Loc::Reg(r) => r,
                        _ => "r10",
                    };
                    self.load_op(*then, "r11");
                    self.emit_cmp(*cond, SOp::Const(0));
                    // mov preserves flags; cmovne picks `then`.
                    // (load_op's xor-zero would clobber ZF.)
                    self.load_op_keep_flags(*els, work);
                    self.line(&format!("cmovne %r11, %{work}"));
                    self.store_reg(work, &dest_loc);
                }
            }
            SKind::OverflowCheck { op, lhs, rhs } => {
                if let Some(dest_loc) = dest_loc {
                    self.load_op(*lhs, "r10");
                    match *op {
                        "neg" => self.line("neg %r10"),
                        _ => {
                            let asm_op = match *op {
                                "+" => "add",
                                "-" => "sub",
                                _ => "imul",
                            };
                            match self.src_operand(*rhs) {
                                Some(src) => self.line(&format!("{asm_op} {src}, %r10")),
                                None => {
                                    self.load_op(*rhs, "r11");
                                    self.line(&format!("{asm_op} %r11, %r10"));
                                }
                            }
                        }
                    }
                    self.line("seto %r10b");
                    self.line("movzbq %r10b, %r10");
                    self.store_reg("r10", &dest_loc);
                }
            }
            SKind::FBinary { op, lhs, rhs } => {
                if let Some(dest_loc) = dest_loc {
                    self.load_f64(*lhs, "xmm0");
                    self.load_f64(*rhs, "xmm1");
                    if is_comparison(op) {
                        // ucomisd lhs, rhs; unordered (NaN)
                        // sets ZF=PF=CF=1. IR compare treats
                        // NaN as greater, mapped per operator.
                        self.line("ucomisd %xmm1, %xmm0");
                        let work: &'static str = match &dest_loc {
                            Loc::Reg(r) => r,
                            _ => "r10",
                        };
                        self.line(&format!("mov $0, %{work}"));
                        let (cc1, cc2, combine): (&str, Option<&str>, &str) = match *op {
                            "==" => ("e", Some("np"), "and"),
                            "!=" => ("ne", Some("p"), "or"),
                            "<" => ("b", Some("np"), "and"),
                            "<=" => ("be", Some("np"), "and"),
                            ">" => ("a", Some("p"), "or"),
                            _ => ("ae", Some("p"), "or"),
                        };
                        self.line(&format!("set{cc1} %{}", byte_reg(work)));
                        if let Some(cc2) = cc2 {
                            self.line("mov $0, %r11");
                            self.line(&format!("set{cc2} %r11b"));
                            self.line(&format!("{combine} %r11, %{work}"));
                        }
                        self.store_reg(work, &dest_loc);
                    } else {
                        let asm_op = match *op {
                            "+" => "addsd",
                            "-" => "subsd",
                            "*" => "mulsd",
                            _ => "divsd",
                        };
                        self.line(&format!("{asm_op} %xmm1, %xmm0"));
                        match &dest_loc {
                            Loc::Reg(r) => {
                                let r = *r;
                                self.line(&format!("movq %xmm0, %{r}"));
                            }
                            Loc::Mem(m) => {
                                let m = m.clone();
                                self.line(&format!("movq %xmm0, {m}"));
                            }
                            Loc::Spill(_) => unreachable!(),
                        }
                    }
                }
            }
            SKind::FUnary { op, arg } => {
                if let Some(dest_loc) = dest_loc {
                    match *op {
                        "-" => {
                            let work: &'static str = match &dest_loc {
                                Loc::Reg(r) => r,
                                _ => "r10",
                            };
                            self.load_op(*arg, work);
                            self.line(&format!("btc $63, %{work}"));
                            self.store_reg(work, &dest_loc);
                        }
                        "abs" => {
                            let work: &'static str = match &dest_loc {
                                Loc::Reg(r) => r,
                                _ => "r10",
                            };
                            self.load_op(*arg, work);
                            self.line(&format!("btr $63, %{work}"));
                            self.store_reg(work, &dest_loc);
                        }
                        _ => {
                            self.load_f64(*arg, "xmm0");
                            match *op {
                                "sqrt" => self.line("sqrtsd %xmm0, %xmm0"),
                                "floor" => self.line("roundsd $1, %xmm0, %xmm0"),
                                _ => self.line("roundsd $2, %xmm0, %xmm0"),
                            }
                            match &dest_loc {
                                Loc::Reg(r) => {
                                    let r = *r;
                                    self.line(&format!("movq %xmm0, %{r}"));
                                }
                                Loc::Mem(m) => {
                                    let m = m.clone();
                                    self.line(&format!("movq %xmm0, {m}"));
                                }
                                Loc::Spill(_) => unreachable!(),
                            }
                        }
                    }
                }
            }
            SKind::CastI64F64(arg) => {
                if let Some(dest_loc) = dest_loc {
                    match arg {
                        SOp::Val(v) => match self.loc_of(*v) {
                            Loc::Reg(r) => self.line(&format!("cvtsi2sd %{r}, %xmm0")),
                            Loc::Mem(m) => self.line(&format!("cvtsi2sd {m}, %xmm0")),
                            Loc::Spill(_) => unreachable!(),
                        },
                        SOp::Const(_) => {
                            self.load_op(*arg, "r10");
                            self.line("cvtsi2sd %r10, %xmm0");
                        }
                    }
                    match &dest_loc {
                        Loc::Reg(r) => {
                            let r = *r;
                            self.line(&format!("movq %xmm0, %{r}"));
                        }
                        Loc::Mem(m) => {
                            let m = m.clone();
                            self.line(&format!("movq %xmm0, {m}"));
                        }
                        Loc::Spill(_) => unreachable!(),
                    }
                }
            }
            SKind::CastF64I64(arg) => {
                self.load_op(*arg, "rdi");
                self.line("call pr_rt_f64_to_i64");
                if let Some(dest_loc) = dest_loc {
                    self.store_reg("rax", &dest_loc);
                }
            }
            SKind::CastBoolF64(arg) => {
                if let Some(dest_loc) = dest_loc {
                    let work: &'static str = match &dest_loc {
                        Loc::Reg(r) => r,
                        _ => "r10",
                    };
                    self.load_op(*arg, work);
                    // Nonzero magnitude bits (incl. NaN) = true.
                    self.line(&format!("btr $63, %{work}"));
                    self.line(&format!("test %{work}, %{work}"));
                    self.line(&format!("mov $0, %{work}"));
                    self.line(&format!("setne %{}", byte_reg(work)));
                    self.store_reg(work, &dest_loc);
                }
            }
            SKind::AllocAgg(words) => {
                if let Some(dest_loc) = dest_loc {
                    let bytes = 8 * (*words as i64);
                    self.line("mov pr_arena_cur(%rip), %r10");
                    self.line(&format!("lea {bytes}(%r10), %r11"));
                    self.line("cmp pr_arena_end(%rip), %r11");
                    self.line("ja .Lpr_trap_oom");
                    self.line("mov %r11, pr_arena_cur(%rip)");
                    self.store_reg("r10", &dest_loc);
                }
            }
            SKind::StoreMemOff { ptr, offset, value } => {
                let ptr_reg: &'static str = match ptr {
                    SOp::Val(v) => match self.loc_of(*v) {
                        Loc::Reg(r) => r,
                        _ => {
                            self.load_op(*ptr, "r10");
                            "r10"
                        }
                    },
                    SOp::Const(_) => {
                        self.load_op(*ptr, "r10");
                        "r10"
                    }
                };
                let disp = 8 * (*offset as i64);
                match self.src_operand(*value) {
                    Some(src) if !src.contains("(%rbp)") => {
                        self.line(&format!("movq {src}, {disp}(%{ptr_reg})"));
                    }
                    _ => {
                        self.load_op(*value, "r11");
                        self.line(&format!("mov %r11, {disp}(%{ptr_reg})"));
                    }
                }
            }
            SKind::PtrOff { ptr, offset } => {
                if let Some(dest_loc) = dest_loc {
                    let disp = 8 * (*offset as i64);
                    match ptr {
                        SOp::Val(v) => match self.loc_of(*v) {
                            Loc::Reg(r) => match &dest_loc {
                                Loc::Reg(d) => {
                                    let (r, d) = (r, *d);
                                    self.line(&format!("lea {disp}(%{r}), %{d}"));
                                }
                                Loc::Mem(_) => {
                                    self.line(&format!("lea {disp}(%{r}), %r10"));
                                    self.store_reg("r10", &dest_loc);
                                }
                                Loc::Spill(_) => unreachable!(),
                            },
                            Loc::Mem(m) => {
                                let m = m.clone();
                                self.line(&format!("mov {m}, %r10"));
                                self.line(&format!("lea {disp}(%r10), %r10"));
                                self.store_reg("r10", &dest_loc);
                            }
                            Loc::Spill(_) => unreachable!(),
                        },
                        SOp::Const(_) => {
                            self.load_op(*ptr, "r10");
                            self.line(&format!("lea {disp}(%r10), %r10"));
                            self.store_reg("r10", &dest_loc);
                        }
                    }
                }
            }
            SKind::IndexPtr { base, index } => {
                if let Some(dest_loc) = dest_loc {
                    self.load_op(*base, "r10");
                    self.load_op(*index, "r11");
                    self.line("push %r11");
                    self.line("mov (%r10), %r11");
                    self.line("shr $60, %r11");
                    self.line("cmp $1, %r11");
                    self.line("jne .Lpr_trap_index");
                    self.line("mov (%r10), %r11");
                    self.line("shl $4, %r11");
                    self.line("shr $4, %r11");
                    self.line("cmp %r11, (%rsp)");
                    self.line("jae .Lpr_trap_index");
                    self.line("pop %r11");
                    self.line("lea 8(%r10,%r11,8), %r10");
                    self.store_reg("r10", &dest_loc);
                }
            }
            SKind::AggLen(value) => {
                if let Some(dest_loc) = dest_loc {
                    let bad = self.fresh_label("len0");
                    let done = self.fresh_label("lendone");
                    self.load_op(*value, "r10");
                    self.emit_arena_guard(&bad);
                    self.line("mov (%r10), %r11");
                    self.line("shr $60, %r11");
                    self.line("cmp $1, %r11");
                    self.line(&format!("jne {bad}"));
                    self.line("mov (%r10), %r10");
                    self.line("shl $4, %r10");
                    self.line("shr $4, %r10");
                    self.line(&format!("jmp {done}"));
                    self.label(&bad);
                    self.line("xor %r10, %r10");
                    self.label(&done);
                    self.store_reg("r10", &dest_loc);
                }
            }
            SKind::IsEnum(value) => {
                if let Some(dest_loc) = dest_loc {
                    let bad = self.fresh_label("isenum0");
                    let done = self.fresh_label("isenumdone");
                    self.load_op(*value, "r10");
                    self.emit_arena_guard(&bad);
                    self.line("mov (%r10), %r10");
                    self.line("shr $60, %r10");
                    self.line("cmp $3, %r10");
                    self.line("mov $0, %r10");
                    self.line("sete %r10b");
                    self.line(&format!("jmp {done}"));
                    self.label(&bad);
                    self.line("xor %r10, %r10");
                    self.label(&done);
                    self.store_reg("r10", &dest_loc);
                }
            }
            SKind::IsVariant { value, header } => {
                if let Some(dest_loc) = dest_loc {
                    let bad = self.fresh_label("isvar0");
                    let done = self.fresh_label("isvardone");
                    self.load_op(*value, "r10");
                    self.emit_arena_guard(&bad);
                    self.line(&format!("movabs ${header}, %r11"));
                    self.line("cmp %r11, (%r10)");
                    self.line("mov $0, %r10");
                    self.line("sete %r10b");
                    self.line(&format!("jmp {done}"));
                    self.label(&bad);
                    self.line("xor %r10, %r10");
                    self.label(&done);
                    self.store_reg("r10", &dest_loc);
                }
            }
            SKind::EnumPayload(value) => {
                if let Some(dest_loc) = dest_loc {
                    let bad = self.fresh_label("payload0");
                    let done = self.fresh_label("payloaddone");
                    self.load_op(*value, "r10");
                    self.emit_arena_guard(&bad);
                    self.line("mov (%r10), %r11");
                    self.line("shr $60, %r11");
                    self.line("cmp $3, %r11");
                    self.line(&format!("jne {bad}"));
                    self.line("mov 8(%r10), %r10");
                    self.line(&format!("jmp {done}"));
                    self.label(&bad);
                    self.line("xor %r10, %r10");
                    self.label(&done);
                    self.store_reg("r10", &dest_loc);
                }
            }
            SKind::TupleElem { value, index } => {
                if let Some(dest_loc) = dest_loc {
                    let bad = self.fresh_label("tuple0");
                    let done = self.fresh_label("tupledone");
                    self.load_op(*value, "r10");
                    self.emit_arena_guard(&bad);
                    self.line("mov (%r10), %r11");
                    self.line("shr $60, %r11");
                    self.line("cmp $4, %r11");
                    self.line(&format!("jne {bad}"));
                    self.line("mov (%r10), %r11");
                    self.line("shl $4, %r11");
                    self.line("shr $4, %r11");
                    self.line(&format!("cmp ${index}, %r11"));
                    self.line(&format!("jbe {bad}"));
                    self.line(&format!("mov {}(%r10), %r10", 8 * (*index as i64 + 1)));
                    self.line(&format!("jmp {done}"));
                    self.label(&bad);
                    self.line("xor %r10, %r10");
                    self.label(&done);
                    self.store_reg("r10", &dest_loc);
                }
            }
            SKind::RtCall { name, args } => {
                let mut moves: Vec<(Loc, SOp)> = Vec::new();
                for (i, arg) in args.iter().enumerate() {
                    moves.push((Loc::Reg(ARG_REGS[i]), *arg));
                }
                self.parallel_copy(moves);
                self.line(&format!("call pr_rt_{name}"));
                if let Some(dest_loc) = dest_loc {
                    self.store_reg("rax", &dest_loc);
                }
            }
            SKind::Call { func, args, tail } => {
                let mut moves: Vec<(Loc, SOp)> = Vec::new();
                for (i, arg) in args.iter().enumerate() {
                    let dest = if i < 6 {
                        Loc::Reg(ARG_REGS[i])
                    } else {
                        Loc::Mem(format!("{}(%rsp)", 8 * (i - 6)))
                    };
                    moves.push((dest, *arg));
                }
                self.parallel_copy(moves);
                if *tail {
                    self.emit_epilogue();
                    self.line(&format!("jmp pr_fn_{func}"));
                } else {
                    self.line(&format!("call pr_fn_{func}"));
                    if let Some(dest_loc) = dest_loc {
                        self.store_reg("rax", &dest_loc);
                    }
                }
            }
            SKind::PrintStr {
                text,
                newline,
                stderr,
            } => {
                let full = if *newline {
                    format!("{text}\n")
                } else {
                    text.clone()
                };
                let idx = match self.trap_messages.iter().position(|m| *m == full) {
                    Some(i) => i,
                    None => {
                        self.trap_messages.push(full.clone());
                        self.trap_messages.len() - 1
                    }
                };
                self.line(&format!("lea .Lpr_trapmsg_{idx}(%rip), %rsi"));
                self.line(&format!("mov ${}, %rdx", full.len()));
                self.line(&format!("mov ${}, %rdi", if *stderr { 2 } else { 1 }));
                self.line("call pr_rt_write_all");
                if let Some(dest_loc) = dest_loc {
                    self.move_op_to_loc(SOp::Const(0), &dest_loc);
                }
            }
            SKind::Builtin { name, args } => {
                let arg = args.first().copied().unwrap_or(SOp::Const(0));
                let newline = i64::from(name.contains("println"));
                let fd = if name.starts_with('e') { 2 } else { 1 };
                match *name {
                    "print_i64" | "println_i64" | "eprint_i64" | "eprintln_i64" => {
                        self.load_op(arg, "rdi");
                        self.line(&format!("mov ${newline}, %rsi"));
                        self.line(&format!("mov ${fd}, %rdx"));
                        self.line("call pr_rt_write_i64");
                    }
                    "print_bool" | "println_bool" | "eprint_bool" | "eprintln_bool" => {
                        self.load_op(arg, "rdi");
                        self.line(&format!("mov ${newline}, %rsi"));
                        self.line(&format!("mov ${fd}, %rdx"));
                        self.line("call pr_rt_write_bool");
                    }
                    "print_f64" | "println_f64" | "eprint_f64" | "eprintln_f64" => {
                        self.load_op(arg, "rdi");
                        self.line(&format!("mov ${newline}, %rsi"));
                        self.line(&format!("mov ${fd}, %rdx"));
                        self.line("call pr_rt_write_f64");
                    }
                    "print_char" | "println_char" | "eprint_char" | "eprintln_char" => {
                        self.load_op(arg, "rdi");
                        self.line(&format!("mov ${newline}, %rsi"));
                        self.line(&format!("mov ${fd}, %rdx"));
                        self.line("call pr_rt_write_char");
                    }
                    "panic" => {
                        self.load_op(arg, "rdi");
                        self.line("call pr_rt_panic");
                    }
                    _ => {}
                }
                if let Some(dest_loc) = dest_loc {
                    self.move_op_to_loc(SOp::Const(0), &dest_loc);
                }
            }
        }
    }

    fn emit_epilogue(&mut self) {
        let k = self.alloc.used_callee.len() as i64;
        if self.use_frame {
            if k > 0 {
                self.line(&format!("lea {}(%rbp), %rsp", -8 * k));
            } else {
                self.line("mov %rbp, %rsp");
            }
            for reg in self.alloc.used_callee.clone().iter().rev() {
                self.line(&format!("pop %{reg}"));
            }
            self.line("pop %rbp");
        } else {
            if self.frame_sub > 0 {
                self.line(&format!("add ${}, %rsp", self.frame_sub));
            }
            for reg in self.alloc.used_callee.clone().iter().rev() {
                self.line(&format!("pop %{reg}"));
            }
        }
    }

    fn phi_moves(&self, pred: BlockId, succ: BlockId) -> Vec<(Loc, SOp)> {
        let mut moves = Vec::new();
        if self.f.blocks.iter().any(|b| b.id == succ) {
            for instr in &self.f.block(succ).instrs {
                if let SKind::Phi(edges) = &instr.kind {
                    if let Some(dest) = instr.dest {
                        for (p, v) in edges {
                            if *p == pred {
                                moves.push((self.loc_of(dest), *v));
                            }
                        }
                    }
                }
            }
        }
        moves
    }

    fn emit_function(&mut self) {
        let f = self.f;
        self.line(".p2align 4");
        self.label(&format!("pr_fn_{}", self.fn_idx));
        if self.use_frame {
            self.line("push %rbp");
            self.line("mov %rsp, %rbp");
        }
        for reg in &self.alloc.used_callee.clone() {
            self.line(&format!("push %{reg}"));
        }
        if self.frame_sub > 0 {
            self.line(&format!("sub ${}, %rsp", self.frame_sub));
        }
        // Parameter moves into allocated locations.
        let mut moves: Vec<(Loc, SOp)> = Vec::new();
        // Sources are arg regs / incoming stack, represented
        // through a small hack: temporarily treat each param
        // source as a pseudo location move done manually below
        // via parallel_copy on (dest, Val) is not possible, so
        // emit with explicit source locations.
        let mut param_moves: Vec<(Loc, Loc)> = Vec::new();
        for (i, &param) in f.params.iter().enumerate() {
            let src = if i < 6 {
                Loc::Reg(ARG_REGS[i])
            } else {
                Loc::Mem(format!("{}(%rbp)", 16 + 8 * (i - 6)))
            };
            param_moves.push((self.loc_of(param), src));
        }
        self.parallel_copy_locs(param_moves);
        let _ = &mut moves;

        let order = f.rpo();
        let preds = f.predecessors();
        // Decide phi-move placement and critical-edge blocks.
        for &bid in &order {
            let block = f.block(bid);
            let succs = block.term.successors();
            for succ in succs {
                let moves = self.phi_moves(bid, succ);
                if moves.is_empty() {
                    continue;
                }
                let pred_single_succ = block.term.successors().len() == 1;
                let succ_single_pred = preds.get(&succ).map(|p| p.len()).unwrap_or(0) == 1;
                if !pred_single_succ && !succ_single_pred {
                    self.edge_blocks.insert(
                        (bid, succ),
                        format!(".Lpr{}_edge_{}_{}", self.fn_idx, bid, succ),
                    );
                }
            }
        }

        // Loop headers (back-edge targets: a successor that
        // dominates its predecessor) are 16-byte aligned so
        // the hot loop body does not straddle a fetch window
        // depending on preceding code size.
        let idom = f.dominators();
        let dominates = |a: BlockId, mut b: BlockId| -> bool {
            loop {
                if a == b {
                    return true;
                }
                match idom.get(&b) {
                    Some(&parent) if parent != b => b = parent,
                    _ => return false,
                }
            }
        };
        let loop_headers: HashSet<BlockId> = f
            .blocks
            .iter()
            .flat_map(|b| {
                b.term
                    .successors()
                    .into_iter()
                    .filter(move |succ| dominates(*succ, b.id))
            })
            .collect();
        for (index, &bid) in order.iter().enumerate() {
            let next_block = order.get(index + 1).copied();
            if loop_headers.contains(&bid) {
                self.line(".p2align 4");
            }
            self.label(&self.block_label(bid));
            // Phi moves from a single predecessor land here.
            if preds.get(&bid).map(|p| p.len()).unwrap_or(0) == 1 {
                let pred = preds[&bid][0];
                if f.block(pred).term.successors().len() > 1 {
                    let moves = self.phi_moves(pred, bid);
                    self.parallel_copy(moves);
                }
            }
            let block = f.block(bid).clone();
            for instr in &block.instrs {
                self.emit_instr(instr);
            }
            self.emit_term(bid, &block.term, next_block);
        }
        // Critical-edge blocks.
        let edge_blocks: Vec<((BlockId, BlockId), String)> = self
            .edge_blocks
            .iter()
            .map(|(k, v)| (*k, v.clone()))
            .collect();
        for ((pred, succ), label) in edge_blocks {
            self.label(&label);
            let moves = self.phi_moves(pred, succ);
            self.parallel_copy(moves);
            let target = self.block_label(succ);
            self.line(&format!("jmp {target}"));
        }
    }

    fn parallel_copy_locs(&mut self, moves: Vec<(Loc, Loc)>) {
        // Reuse parallel_copy by encoding sources as values is
        // not possible; implement the same algorithm over Locs.
        let mut pending: Vec<(Loc, Loc)> = moves.into_iter().filter(|(d, s)| d != s).collect();
        while !pending.is_empty() {
            let idx = pending
                .iter()
                .position(|(dest, _)| !pending.iter().any(|(_, src)| src == dest));
            match idx {
                Some(i) => {
                    let (dest, src) = pending.remove(i);
                    match (&src, &dest) {
                        (Loc::Reg(r), _) => {
                            let r = *r;
                            self.store_reg(r, &dest);
                        }
                        (Loc::Mem(m), Loc::Reg(r)) => {
                            let (m, r) = (m.clone(), *r);
                            self.line(&format!("mov {m}, %{r}"));
                        }
                        (Loc::Mem(m), Loc::Mem(_)) => {
                            let m = m.clone();
                            self.line(&format!("mov {m}, %r11"));
                            self.store_reg("r11", &dest);
                        }
                        _ => unreachable!(),
                    }
                }
                None => {
                    let saved = pending[0].0.clone();
                    match &saved {
                        Loc::Reg(r) => {
                            let r = *r;
                            self.line(&format!("mov %{r}, %r11"));
                        }
                        Loc::Mem(m) => {
                            let m = m.clone();
                            self.line(&format!("mov {m}, %r11"));
                        }
                        Loc::Spill(_) => unreachable!(),
                    }
                    for (_, src) in &mut pending {
                        if *src == saved {
                            *src = Loc::Reg("r11");
                        }
                    }
                }
            }
        }
    }

    fn target_label(&self, pred: BlockId, succ: BlockId) -> String {
        match self.edge_blocks.get(&(pred, succ)) {
            Some(label) => label.clone(),
            None => self.block_label(succ),
        }
    }

    fn try_loop_rotation(
        &mut self,
        bid: BlockId,
        header: BlockId,
        next_block: Option<BlockId>,
    ) -> bool {
        if !self.f.blocks.iter().any(|b| b.id == header) {
            return false;
        }
        let header_block = self.f.block(header).clone();
        let (cond, then_block, else_block) = match header_block.term {
            STerm::Branch {
                cond,
                then_block,
                else_block,
            } => (cond, then_block, else_block),
            _ => return false,
        };
        // Header must contain only phis and the fused comparison.
        let mut cmp: Option<(&'static str, SOp, SOp)> = None;
        for instr in &header_block.instrs {
            match &instr.kind {
                SKind::Phi(_) => {}
                SKind::Binary { op, lhs, rhs }
                    if is_comparison(op) && instr.dest.map(SOp::Val) == Some(cond) =>
                {
                    cmp = Some((op, *lhs, *rhs));
                }
                _ => return false,
            }
        }
        let Some((op, lhs, rhs)) = cmp else {
            return false;
        };
        // Must be a back edge: header can reach this block, and
        // the body is one of the branch targets.
        let reaches = {
            let mut stack = vec![header];
            let mut seen = HashSet::new();
            let mut found = false;
            while let Some(x) = stack.pop() {
                if x == bid {
                    found = true;
                    break;
                }
                if seen.insert(x) && self.f.blocks.iter().any(|b| b.id == x) {
                    stack.extend(self.f.block(x).term.successors());
                }
            }
            found
        };
        if !reaches || bid == header {
            return false;
        }
        // Edge blocks on header edges would need phi moves we
        // are bypassing; only rotate when both header edges are
        // direct (phi moves into body/exit are empty or were
        // placed at those blocks' starts, which we still jump
        // to, so that part is fine; but a critical edge block
        // between header and a target would be skipped).
        if self.edge_blocks.contains_key(&(header, then_block))
            || self.edge_blocks.contains_key(&(header, else_block))
        {
            return false;
        }
        self.emit_cmp(lhs, rhs);
        let then_label = self.block_label(then_block);
        let else_label = self.block_label(else_block);
        if Some(else_block) == next_block {
            self.line(&format!("j{} {then_label}", cc_for(op)));
        } else if Some(then_block) == next_block {
            let inverse = match op {
                "==" => "ne",
                "!=" => "e",
                "<" => "ge",
                "<=" => "g",
                ">" => "le",
                _ => "l",
            };
            self.line(&format!("j{inverse} {else_label}"));
        } else {
            self.line(&format!("j{} {then_label}", cc_for(op)));
            self.line(&format!("jmp {else_label}"));
        }
        true
    }

    fn emit_term(&mut self, bid: BlockId, term: &STerm, next_block: Option<BlockId>) {
        match term {
            STerm::Goto(target) => {
                // Phi moves on this edge (single-successor pred).
                let moves = self.phi_moves(bid, *target);
                self.parallel_copy(moves);
                // Loop rotation: a back edge to a header whose
                // only work is phis + a fused comparison branch
                // re-tests here and jumps straight to the body,
                // saving one jump per iteration. Phi moves above
                // already placed the next-iteration values in
                // the phi locations the comparison reads.
                if self.try_loop_rotation(bid, *target, next_block) {
                    return;
                }
                if Some(*target) != next_block || self.edge_blocks.contains_key(&(bid, *target)) {
                    let label = self.target_label(bid, *target);
                    self.line(&format!("jmp {label}"));
                }
            }
            STerm::Branch {
                cond,
                then_block,
                else_block,
            } => {
                let then_label = self.target_label(bid, *then_block);
                let else_label = self.target_label(bid, *else_block);
                // Fused comparison?
                let fused_cmp = match cond {
                    SOp::Val(v) if self.fused.contains(v) => {
                        self.defs.get(v).and_then(|&(def_block, pos)| {
                            if def_block == bid {
                                match &self.f.block(def_block).instrs[pos].kind {
                                    SKind::Binary { op, lhs, rhs } => Some((*op, *lhs, *rhs)),
                                    _ => None,
                                }
                            } else {
                                None
                            }
                        })
                    }
                    _ => None,
                };
                match fused_cmp {
                    Some((op, lhs, rhs)) => {
                        self.emit_cmp(lhs, rhs);
                        if Some(*else_block) == next_block
                            && !self.edge_blocks.contains_key(&(bid, *else_block))
                        {
                            self.line(&format!("j{} {then_label}", cc_for(op)));
                        } else if Some(*then_block) == next_block
                            && !self.edge_blocks.contains_key(&(bid, *then_block))
                        {
                            let inverse = match op {
                                "==" => "ne",
                                "!=" => "e",
                                "<" => "ge",
                                "<=" => "g",
                                ">" => "le",
                                _ => "l",
                            };
                            self.line(&format!("j{inverse} {else_label}"));
                        } else {
                            self.line(&format!("j{} {then_label}", cc_for(op)));
                            self.line(&format!("jmp {else_label}"));
                        }
                    }
                    None => {
                        self.emit_cmp(*cond, SOp::Const(0));
                        if Some(*else_block) == next_block
                            && !self.edge_blocks.contains_key(&(bid, *else_block))
                        {
                            self.line(&format!("jne {then_label}"));
                        } else if Some(*then_block) == next_block
                            && !self.edge_blocks.contains_key(&(bid, *then_block))
                        {
                            self.line(&format!("je {else_label}"));
                        } else {
                            self.line(&format!("jne {then_label}"));
                            self.line(&format!("jmp {else_label}"));
                        }
                    }
                }
            }
            STerm::Return(value) => {
                // A tail call in this block already jumped
                // away; the return below is unreachable.
                if self
                    .f
                    .block(bid)
                    .instrs
                    .iter()
                    .any(|i| matches!(i.kind, SKind::Call { tail: true, .. }))
                {
                    return;
                }
                if let Some(v) = value {
                    self.load_op(*v, "rax");
                } else {
                    self.line("xor %rax, %rax");
                }
                self.emit_epilogue();
                self.line("ret");
            }
            STerm::Trap(msg) => {
                let idx = match self.trap_messages.iter().position(|m| m == msg) {
                    Some(i) => i,
                    None => {
                        self.trap_messages.push(msg.clone());
                        self.trap_messages.len() - 1
                    }
                };
                self.line(&format!("lea .Lpr_trapmsg_{idx}(%rip), %rdi"));
                self.line(&format!("mov ${}, %rsi", msg.len()));
                self.line("call pr_rt_trap");
            }
        }
    }
}

/// Values proven >= 0. Greatest fixpoint so loop phis prove
/// by induction (entry operand >= 0, back operand preserves
/// it); a phi additionally needs a non-self operand that is a
/// non-negative constant or a non-phi value, so a baseless
/// phi cycle cannot prove itself.
fn nonneg_values(f: &SFunction, defs: &HashMap<ValId, (BlockId, usize)>) -> HashSet<ValId> {
    let mut set: HashSet<ValId> = HashSet::new();
    for block in &f.blocks {
        for instr in &block.instrs {
            if let Some(dest) = instr.dest {
                set.insert(dest);
            }
        }
    }
    let op_nonneg = |op: SOp, set: &HashSet<ValId>| match op {
        SOp::Const(c) => c >= 0,
        SOp::Val(v) => set.contains(&v),
    };
    // For phi base operands: a value defined in a block
    // that strictly dominates the phi block comes from
    // outside this loop, so its own proof is well-founded
    // even when it is itself a phi (outer-loop counter
    // feeding an inner-loop phi, the collatz shape).
    let idom = f.dominators();
    let dominates = |a: BlockId, mut b: BlockId| -> bool {
        loop {
            if a == b {
                return true;
            }
            match idom.get(&b) {
                Some(&parent) if parent != b => b = parent,
                _ => return false,
            }
        }
    };
    loop {
        let mut changed = false;
        for block in &f.blocks {
            for instr in &block.instrs {
                let Some(dest) = instr.dest else { continue };
                if !set.contains(&dest) {
                    continue;
                }
                let proven = match &instr.kind {
                    SKind::Copy(a) => op_nonneg(*a, &set),
                    SKind::CastBool(_) => true,
                    SKind::Phi(edges) => {
                        !edges.is_empty()
                            && edges
                                .iter()
                                .all(|(_, v)| *v == SOp::Val(dest) || op_nonneg(*v, &set))
                            && edges.iter().any(|(_, v)| match v {
                                SOp::Const(c) => *c >= 0,
                                SOp::Val(x) => {
                                    *x != dest
                                        && set.contains(x)
                                        && match defs.get(x) {
                                            Some(&(def_block, i)) => {
                                                !matches!(
                                                    f.block(def_block).instrs[i].kind,
                                                    SKind::Phi(_)
                                                ) || (def_block != block.id
                                                    && dominates(def_block, block.id)
                                                    && !dominates(block.id, def_block))
                                            }
                                            None => true,
                                        }
                                }
                            })
                    }
                    SKind::Binary { op, lhs, rhs } => match *op {
                        "+" | "*" | "s+" | "s*" => op_nonneg(*lhs, &set) && op_nonneg(*rhs, &set),
                        "s-" => op_nonneg(*lhs, &set) && matches!(rhs, SOp::Const(c) if *c <= 0),
                        "&" => {
                            matches!(lhs, SOp::Const(c) if *c >= 0)
                                || matches!(rhs, SOp::Const(c) if *c >= 0)
                        }
                        ">>" | "lshr" => op_nonneg(*lhs, &set),
                        "/" | "%" => {
                            op_nonneg(*lhs, &set) && matches!(rhs, SOp::Const(c) if *c > 0)
                        }
                        _ if is_comparison(op) => true,
                        _ => false,
                    },
                    // Speculated checked +/* of non-negative
                    // operands: on the taken path the checked
                    // result is non-negative (or traps); on
                    // the untaken path the wrapped value is
                    // discarded by the phi select, and no
                    // speculatable consumer traps on its sign,
                    // so sign-correction elision based on this
                    // proof only affects the discarded value.
                    SKind::SpecChecked { op, lhs, rhs, .. } => {
                        matches!(*op, "+" | "*") && op_nonneg(*lhs, &set) && op_nonneg(*rhs, &set)
                    }
                    SKind::Builtin { .. } | SKind::PrintStr { .. } => true,
                    SKind::Select { then, els, .. } => {
                        op_nonneg(*then, &set) && op_nonneg(*els, &set)
                    }
                    SKind::OverflowCheck { .. }
                    | SKind::IsEnum(_)
                    | SKind::IsVariant { .. }
                    | SKind::AggLen(_)
                    | SKind::AllocAgg(_)
                    | SKind::PtrOff { .. }
                    | SKind::IndexPtr { .. }
                    | SKind::CastBoolF64(_) => true,
                    SKind::FBinary { op, .. } => is_comparison(op),
                    _ => false,
                };
                if !proven {
                    set.remove(&dest);
                    changed = true;
                }
            }
        }
        if !changed {
            break;
        }
    }
    set
}

/// Strength-reduce division/modulo by a non-power-of-two
/// constant into a magic multiply sequence at SSA level, so
/// LICM can hoist the magic constant out of loops and the
/// allocator can keep it in a register. No idiv remains.
fn strength_reduce_divmod(f: &mut SFunction) {
    let defs: HashMap<ValId, (BlockId, usize)> = {
        let mut map = HashMap::new();
        for block in &f.blocks {
            for (i, instr) in block.instrs.iter().enumerate() {
                if let Some(dest) = instr.dest {
                    map.insert(dest, (block.id, i));
                }
            }
        }
        map
    };
    let nonneg = nonneg_values(f, &defs);
    for block in &mut f.blocks {
        let mut out: Vec<SInstr> = Vec::new();
        for instr in block.instrs.drain(..) {
            // Power-of-two div/mod of a proven non-negative
            // value is a shift/mask, no sign correction.
            let pow2 = match (&instr.kind, instr.dest) {
                (
                    SKind::Binary {
                        op,
                        lhs,
                        rhs: SOp::Const(d),
                    },
                    Some(dest),
                ) if matches!(*op, "/" | "%")
                    && d.unsigned_abs().is_power_of_two()
                    && *d != 1
                    && *d != -1
                    && match lhs {
                        SOp::Const(c) => *c >= 0,
                        SOp::Val(v) => nonneg.contains(v),
                    } =>
                {
                    Some((*op == "%", *lhs, *d, dest))
                }
                _ => None,
            };
            if let Some((is_mod, lhs, d, dest)) = pow2 {
                let k = d.unsigned_abs().trailing_zeros() as i64;
                if is_mod {
                    out.push(SInstr {
                        dest: Some(dest),
                        kind: SKind::Binary {
                            op: "&",
                            lhs,
                            rhs: SOp::Const(d.unsigned_abs() as i64 - 1),
                        },
                    });
                } else if d > 0 {
                    out.push(SInstr {
                        dest: Some(dest),
                        kind: SKind::Binary {
                            op: ">>",
                            lhs,
                            rhs: SOp::Const(k),
                        },
                    });
                } else {
                    let shifted = f.next_val;
                    f.next_val += 1;
                    out.push(SInstr {
                        dest: Some(shifted),
                        kind: SKind::Binary {
                            op: ">>",
                            lhs,
                            rhs: SOp::Const(k),
                        },
                    });
                    out.push(SInstr {
                        dest: Some(dest),
                        kind: SKind::Unary {
                            op: "w-",
                            arg: SOp::Val(shifted),
                        },
                    });
                }
                continue;
            }
            let replacement = match (&instr.kind, instr.dest) {
                (
                    SKind::Binary {
                        op,
                        lhs,
                        rhs: SOp::Const(d),
                    },
                    Some(dest),
                ) if matches!(*op, "/" | "%")
                    && *d != 0
                    && *d != 1
                    && *d != -1
                    && !d.unsigned_abs().is_power_of_two() =>
                {
                    Some((*op == "%", *lhs, *d, dest))
                }
                _ => None,
            };
            match replacement {
                None => out.push(instr),
                Some((is_mod, lhs, d, dest)) => {
                    let (magic, shift) = magic_div_positive(d.unsigned_abs() as i64);
                    let mut fresh = || {
                        let v = f.next_val;
                        f.next_val += 1;
                        v
                    };
                    let magic_val = fresh();
                    out.push(SInstr {
                        dest: Some(magic_val),
                        kind: SKind::Copy(SOp::Const(magic)),
                    });
                    let hi = fresh();
                    out.push(SInstr {
                        dest: Some(hi),
                        kind: SKind::Binary {
                            op: "mulhi",
                            lhs,
                            rhs: SOp::Val(magic_val),
                        },
                    });
                    let mut q = SOp::Val(hi);
                    if magic < 0 {
                        let adjusted = fresh();
                        out.push(SInstr {
                            dest: Some(adjusted),
                            kind: SKind::Binary {
                                op: "w+",
                                lhs: q,
                                rhs: lhs,
                            },
                        });
                        q = SOp::Val(adjusted);
                    }
                    if shift > 0 {
                        let shifted = fresh();
                        out.push(SInstr {
                            dest: Some(shifted),
                            kind: SKind::Binary {
                                op: ">>",
                                lhs: q,
                                rhs: SOp::Const(shift as i64),
                            },
                        });
                        q = SOp::Val(shifted);
                    }
                    let lhs_nonneg = match lhs {
                        SOp::Const(c) => c >= 0,
                        SOp::Val(v) => nonneg.contains(&v),
                    };
                    if !lhs_nonneg {
                        let sign = fresh();
                        out.push(SInstr {
                            dest: Some(sign),
                            kind: SKind::Binary {
                                op: "lshr",
                                lhs,
                                rhs: SOp::Const(63),
                            },
                        });
                        let corrected = fresh();
                        out.push(SInstr {
                            dest: Some(corrected),
                            kind: SKind::Binary {
                                op: "w+",
                                lhs: q,
                                rhs: SOp::Val(sign),
                            },
                        });
                        q = SOp::Val(corrected);
                    }
                    if d < 0 {
                        let negated = fresh();
                        out.push(SInstr {
                            dest: Some(negated),
                            kind: SKind::Unary { op: "w-", arg: q },
                        });
                        q = SOp::Val(negated);
                    }
                    if is_mod {
                        let product = fresh();
                        out.push(SInstr {
                            dest: Some(product),
                            kind: SKind::Binary {
                                op: "w*",
                                lhs: q,
                                rhs: SOp::Const(d),
                            },
                        });
                        out.push(SInstr {
                            dest: Some(dest),
                            kind: SKind::Binary {
                                op: "w-",
                                lhs,
                                rhs: SOp::Val(product),
                            },
                        });
                    } else {
                        out.push(SInstr {
                            dest: Some(dest),
                            kind: SKind::Copy(q),
                        });
                    }
                }
            }
        }
        block.instrs = out;
    }
}

fn codegen_function(f: &SFunction, fn_idx: usize, trap_messages: &mut Vec<String>) -> String {
    let alloc = allocate(f);
    let k = alloc.used_callee.len() as i64;
    let spill_base = -8 * k - 8;
    let cell_base = spill_base - 8 * (alloc.spill_count as i64);
    let max_stack_args = f
        .blocks
        .iter()
        .flat_map(|b| b.instrs.iter())
        .filter_map(|i| match &i.kind {
            SKind::Call { args, .. } => Some(args.len().saturating_sub(6)),
            _ => None,
        })
        .max()
        .unwrap_or(0) as i64;
    // Frame-pointer omission when nothing is addressed via
    // rbp (no spills, no memory cells, no stack args/params).
    let use_frame =
        alloc.spill_count > 0 || f.cell_slots > 0 || max_stack_args > 0 || f.params.len() > 6;
    let mut frame_sub =
        8 * (alloc.spill_count as i64) + 8 * (f.cell_slots as i64) + 8 * max_stack_args;
    // Keep rsp 16-byte aligned immediately before `call`.
    // Entry rsp % 16 == 8 (return address). With a frame,
    // push rbp + k callee pushes + frame_sub must bring rsp
    // to % 16 == 0; without, k pushes + frame_sub must.
    let base = if use_frame { 8 + 8 * k } else { 8 * k };
    while (base + frame_sub) % 16 != 8 {
        frame_sub += 8;
    }
    // Fused comparisons: branch cond defined by a comparison
    // in the same block with exactly one use.
    let mut use_count: HashMap<ValId, usize> = HashMap::new();
    let mut defs: HashMap<ValId, (BlockId, usize)> = HashMap::new();
    for block in &f.blocks {
        for (i, instr) in block.instrs.iter().enumerate() {
            if let Some(dest) = instr.dest {
                defs.insert(dest, (block.id, i));
            }
            for op in instr.kind.operands() {
                if let SOp::Val(v) = op {
                    *use_count.entry(v).or_insert(0) += 1;
                }
            }
        }
        for op in block.term.operands() {
            if let SOp::Val(v) = op {
                *use_count.entry(v).or_insert(0) += 1;
            }
        }
    }
    let mut fused = HashSet::new();
    for block in &f.blocks {
        if let STerm::Branch {
            cond: SOp::Val(v), ..
        } = block.term
        {
            if use_count.get(&v).copied().unwrap_or(0) == 1 {
                if let Some(&(def_block, pos)) = defs.get(&v) {
                    if def_block == block.id {
                        if let SKind::Binary { op, .. } = &block.instrs[pos].kind {
                            if is_comparison(op) {
                                fused.insert(v);
                            }
                        }
                    }
                }
            }
        }
    }
    let nonneg = nonneg_values(f, &defs);
    let mut cg = Codegen {
        f,
        fn_idx,
        alloc,
        out: String::new(),
        spill_base,
        cell_base,
        frame_sub,
        fused,
        defs,
        edge_blocks: HashMap::new(),
        trap_messages: std::mem::take(trap_messages),
        nonneg,
        use_frame,
        next_label: 0,
    };
    cg.emit_function();
    *trap_messages = cg.trap_messages;
    cg.out
}

const RUNTIME_ASM: &str = r#"
    .text
    .globl _start
_start:
    xor %rbp, %rbp
    # Bump arena for aggregate objects: 4 GiB virtual,
    # MAP_NORESERVE so untouched pages cost nothing. Bump
    # allocation never reuses memory, so fresh objects are
    # zero-filled by the kernel.
    mov $9, %rax
    xor %rdi, %rdi
    movabs $4294967296, %rsi
    mov $3, %rdx
    mov $16418, %r10
    mov $-1, %r8
    xor %r9, %r9
    syscall
    cmp $-4095, %rax
    jae .Lpr_trap_oom
    mov %rax, pr_arena_base(%rip)
    mov %rax, pr_arena_cur(%rip)
    movabs $4294967296, %rcx
    add %rax, %rcx
    mov %rcx, pr_arena_end(%rip)
    call pr_fn_MAINIDX
    mov %rax, %rdi
    mov $231, %rax
    syscall

# pr_rt_alloc(rdi=bytes) -> rax=ptr. Clobbers rax/rcx only.
pr_rt_alloc:
    mov pr_arena_cur(%rip), %rax
    lea (%rax,%rdi), %rcx
    cmp pr_arena_end(%rip), %rcx
    ja .Lpr_trap_oom
    mov %rcx, pr_arena_cur(%rip)
    ret

# pr_rt_field_ref(rdi=base, rsi=field_id) -> rax=field slot ptr
pr_rt_field_ref:
    cmp pr_arena_base(%rip), %rdi
    jb .Lpr_trap_field
    cmp pr_arena_cur(%rip), %rdi
    jae .Lpr_trap_field
    mov (%rdi), %rax
    shr $60, %rax
    cmp $2, %rax
    jne .Lpr_trap_field
    mov (%rdi), %rax
    shl $4, %rax
    shr $4, %rax
    cmp pr_struct_count(%rip), %rax
    jae .Lpr_trap_field
    lea pr_struct_offsets(%rip), %rcx
    mov (%rcx,%rax,8), %rcx
    mov (%rcx), %rdx
    lea 8(%rcx), %rcx
.Lpr_field_loop:
    test %rdx, %rdx
    je .Lpr_trap_field
    cmp %rsi, (%rcx)
    je .Lpr_field_found
    add $16, %rcx
    dec %rdx
    jmp .Lpr_field_loop
.Lpr_field_found:
    mov 8(%rcx), %rax
    lea (%rdi,%rax,8), %rax
    ret

# pr_rt_tuple_field(rdi=base, rsi=index) -> rax=fresh cell ptr
# holding a copy of the lane (IR tuple place semantics).
pr_rt_tuple_field:
    push %rbx
    mov %rdi, %rbx
    cmp pr_arena_base(%rip), %rbx
    jb .Lpr_trap_field
    cmp pr_arena_cur(%rip), %rbx
    jae .Lpr_trap_field
    mov (%rbx), %rax
    shr $60, %rax
    cmp $4, %rax
    jne .Lpr_trap_field
    mov (%rbx), %rax
    shl $4, %rax
    shr $4, %rax
    cmp %rax, %rsi
    jae .Lpr_trap_field
    mov $8, %rdi
    call pr_rt_alloc
    mov 8(%rbx,%rsi,8), %rcx
    mov %rcx, (%rax)
    pop %rbx
    ret

# pr_rt_snapshot(rdi=base) -> rax=copied array object
pr_rt_snapshot:
    push %rbx
    push %r12
    mov %rdi, %rbx
    cmp pr_arena_base(%rip), %rbx
    jb .Lpr_trap_snapshot
    cmp pr_arena_cur(%rip), %rbx
    jae .Lpr_trap_snapshot
    mov (%rbx), %rax
    shr $60, %rax
    cmp $1, %rax
    jne .Lpr_trap_snapshot
    mov (%rbx), %r12
    shl $4, %r12
    shr $4, %r12
    lea 8(,%r12,8), %rdi
    call pr_rt_alloc
    xor %rcx, %rcx
.Lpr_snapshot_loop:
    mov (%rbx,%rcx,8), %rdx
    mov %rdx, (%rax,%rcx,8)
    inc %rcx
    cmp %r12, %rcx
    jbe .Lpr_snapshot_loop
    pop %r12
    pop %rbx
    ret

# pr_rt_range(rdi=start, rsi=end, rdx=inclusive) -> rax=array
pr_rt_range:
    push %rbx
    push %r12
    push %r13
    mov %rdi, %rbx
    xor %r12, %r12
    test %rdx, %rdx
    je .Lpr_range_exclusive
    cmp %rsi, %rbx
    jg .Lpr_range_alloc
    mov %rsi, %r12
    sub %rbx, %r12
    inc %r12
    jmp .Lpr_range_alloc
.Lpr_range_exclusive:
    cmp %rsi, %rbx
    jge .Lpr_range_alloc
    mov %rsi, %r12
    sub %rbx, %r12
.Lpr_range_alloc:
    cmp $1000000, %r12
    ja .Lpr_trap_range
    lea 8(,%r12,8), %rdi
    call pr_rt_alloc
    movabs $1152921504606846976, %rcx
    or %r12, %rcx
    mov %rcx, (%rax)
    xor %r13, %r13
.Lpr_range_loop:
    cmp %r12, %r13
    jae .Lpr_range_done
    lea (%rbx,%r13), %rcx
    mov %rcx, 8(%rax,%r13,8)
    inc %r13
    jmp .Lpr_range_loop
.Lpr_range_done:
    pop %r13
    pop %r12
    pop %rbx
    ret

# pr_rt_array_repeat(rdi=value, rsi=count) -> rax=array
pr_rt_array_repeat:
    push %rbx
    push %r12
    push %r13
    mov %rdi, %rbx
    mov %rsi, %r12
    test %r12, %r12
    jns .Lpr_repeat_alloc
    xor %r12, %r12
.Lpr_repeat_alloc:
    lea 8(,%r12,8), %rdi
    call pr_rt_alloc
    movabs $1152921504606846976, %rcx
    or %r12, %rcx
    mov %rcx, (%rax)
    xor %r13, %r13
.Lpr_repeat_loop:
    cmp %r12, %r13
    jae .Lpr_repeat_done
    mov %rbx, 8(%rax,%r13,8)
    inc %r13
    jmp .Lpr_repeat_loop
.Lpr_repeat_done:
    pop %r13
    pop %r12
    pop %rbx
    ret

# pr_rt_f64_to_i64(rdi=bits) -> rax: saturating, NaN -> 0
pr_rt_f64_to_i64:
    movq %rdi, %xmm0
    ucomisd %xmm0, %xmm0
    jp .Lpr_f2i_nan
    movsd .Lpr_f64_2p63(%rip), %xmm1
    ucomisd %xmm1, %xmm0
    jae .Lpr_f2i_max
    movsd .Lpr_f64_neg2p63(%rip), %xmm1
    ucomisd %xmm1, %xmm0
    jbe .Lpr_f2i_min
    cvttsd2si %xmm0, %rax
    ret
.Lpr_f2i_nan:
    xor %rax, %rax
    ret
.Lpr_f2i_max:
    movabs $9223372036854775807, %rax
    ret
.Lpr_f2i_min:
    movabs $-9223372036854775808, %rax
    ret

# pr_rt_write_i64(rdi=value, rsi=newline, rdx=fd) -> rax=0
# Caller-saved registers only.
pr_rt_write_i64:
    sub $48, %rsp
    mov %rdi, %rax
    mov %rdx, %r8
    lea 40(%rsp), %rcx
    test %rsi, %rsi
    je 1f
    movb $10, (%rcx)
    dec %rcx
1:
    xor %r9, %r9
    test %rax, %rax
    jns 2f
    mov $1, %r9
    neg %rax
2:
    mov $10, %r10
3:
    xor %rdx, %rdx
    div %r10
    add $48, %rdx
    mov %dl, (%rcx)
    dec %rcx
    test %rax, %rax
    jne 3b
    test %r9, %r9
    je 4f
    movb $45, (%rcx)
    dec %rcx
4:
    inc %rcx
    lea 41(%rsp), %rdx
    sub %rcx, %rdx
    mov %rcx, %rsi
    mov %r8, %rdi
    call pr_rt_write_all
    add $48, %rsp
    xor %rax, %rax
    ret

# pr_rt_write_bool(rdi=value, rsi=newline, rdx=fd) -> rax=0
pr_rt_write_bool:
    push %rsi
    push %rdx
    test %rdi, %rdi
    je 1f
    lea .Lpr_true(%rip), %rsi
    mov $4, %rdx
    jmp 2f
1:
    lea .Lpr_false(%rip), %rsi
    mov $5, %rdx
2:
    mov (%rsp), %rdi
    call pr_rt_write_all
    pop %rdx
    pop %rsi
    test %rsi, %rsi
    je 3f
    lea .Lpr_newline(%rip), %rsi
    push %rdx
    mov $1, %rdx
    pop %rdi
    call pr_rt_write_all
3:
    xor %rax, %rax
    ret

# pr_rt_write_char(rdi=codepoint, rsi=newline, rdx=fd) -> rax=0
# UTF-8 encodes the codepoint.
pr_rt_write_char:
    sub $16, %rsp
    mov %rdx, %r8
    mov %rsi, %r9
    lea (%rsp), %rcx
    cmp $128, %rdi
    jb .Lpr_char_1
    cmp $2048, %rdi
    jb .Lpr_char_2
    cmp $65536, %rdi
    jb .Lpr_char_3
    mov %rdi, %rax
    shr $18, %rax
    or $240, %rax
    mov %al, (%rcx)
    mov %rdi, %rax
    shr $12, %rax
    and $63, %rax
    or $128, %rax
    mov %al, 1(%rcx)
    mov %rdi, %rax
    shr $6, %rax
    and $63, %rax
    or $128, %rax
    mov %al, 2(%rcx)
    mov %rdi, %rax
    and $63, %rax
    or $128, %rax
    mov %al, 3(%rcx)
    mov $4, %rdx
    jmp .Lpr_char_write
.Lpr_char_3:
    mov %rdi, %rax
    shr $12, %rax
    or $224, %rax
    mov %al, (%rcx)
    mov %rdi, %rax
    shr $6, %rax
    and $63, %rax
    or $128, %rax
    mov %al, 1(%rcx)
    mov %rdi, %rax
    and $63, %rax
    or $128, %rax
    mov %al, 2(%rcx)
    mov $3, %rdx
    jmp .Lpr_char_write
.Lpr_char_2:
    mov %rdi, %rax
    shr $6, %rax
    or $192, %rax
    mov %al, (%rcx)
    mov %rdi, %rax
    and $63, %rax
    or $128, %rax
    mov %al, 1(%rcx)
    mov $2, %rdx
    jmp .Lpr_char_write
.Lpr_char_1:
    mov %dil, (%rcx)
    mov $1, %rdx
.Lpr_char_write:
    test %r9, %r9
    je .Lpr_char_go
    movb $10, (%rcx,%rdx)
    inc %rdx
.Lpr_char_go:
    mov %rcx, %rsi
    mov %r8, %rdi
    call pr_rt_write_all
    add $16, %rsp
    xor %rax, %rax
    ret

# pr_rt_write_scaled(rdi=scaled>=0, rsi=fd): prints
# scaled/1000000 '.' scaled%1000000 zero-padded to 6 digits.
pr_rt_write_scaled:
    push %rbx
    push %r12
    sub $16, %rsp
    mov %rsi, %rbx
    mov %rdi, %rax
    xor %rdx, %rdx
    mov $1000000, %rcx
    div %rcx
    mov %rdx, %r12
    mov %rax, %rdi
    xor %rsi, %rsi
    mov %rbx, %rdx
    call pr_rt_write_i64
    lea .Lpr_dot(%rip), %rsi
    mov $1, %rdx
    mov %rbx, %rdi
    call pr_rt_write_all
    lea (%rsp), %rcx
    mov $100000, %r8
.Lpr_scaled_loop:
    mov %r12, %rax
    xor %rdx, %rdx
    div %r8
    add $48, %rax
    mov %al, (%rcx)
    inc %rcx
    mov %rdx, %r12
    mov %r8, %rax
    xor %rdx, %rdx
    mov $10, %r9
    div %r9
    mov %rax, %r8
    test %r8, %r8
    jne .Lpr_scaled_loop
    lea (%rsp), %rsi
    mov $6, %rdx
    mov %rbx, %rdi
    call pr_rt_write_all
    add $16, %rsp
    pop %r12
    pop %rbx
    ret

# pr_rt_write_f64(rdi=bits, rsi=newline, rdx=fd) -> rax=0
# Pirbaba print_f64 shape: fixed 6 decimals for 0 and
# 0.0001<=|v|<1e12, scientific 6 decimals outside, NaN/inf
# spelled out. Rounding is round-half-up on the scaled
# double (exact decimal ties may differ from the
# interpreter's exact formatting; noted as a limit).
pr_rt_write_f64:
    push %rbx
    push %r12
    push %r13
    mov %rdx, %rbx
    mov %rsi, %r12
    mov %rdi, %rax
    mov %rax, %rcx
    shr $52, %rcx
    and $2047, %rcx
    cmp $2047, %rcx
    jne .Lpr_f64_finite
    mov %rdi, %rcx
    shl $12, %rcx
    je .Lpr_f64_inf
    lea .Lpr_nan(%rip), %rsi
    mov $3, %rdx
    mov %rbx, %rdi
    call pr_rt_write_all
    jmp .Lpr_f64_newline
.Lpr_f64_inf:
    test %rdi, %rdi
    jns .Lpr_f64_posinf
    lea .Lpr_neginf(%rip), %rsi
    mov $4, %rdx
    jmp .Lpr_f64_infwrite
.Lpr_f64_posinf:
    lea .Lpr_inf(%rip), %rsi
    mov $3, %rdx
.Lpr_f64_infwrite:
    mov %rbx, %rdi
    call pr_rt_write_all
    jmp .Lpr_f64_newline
.Lpr_f64_finite:
    test %rdi, %rdi
    jns .Lpr_f64_abs
    push %rdi
    lea .Lpr_minus(%rip), %rsi
    mov $1, %rdx
    mov %rbx, %rdi
    call pr_rt_write_all
    pop %rdi
    btr $63, %rdi
.Lpr_f64_abs:
    movq %rdi, %xmm0
    xorps %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je .Lpr_f64_fixed
    movsd .Lpr_f64_1em4(%rip), %xmm1
    ucomisd %xmm1, %xmm0
    jb .Lpr_f64_sci
    movsd .Lpr_f64_1e12(%rip), %xmm1
    ucomisd %xmm1, %xmm0
    jae .Lpr_f64_sci
.Lpr_f64_fixed:
    mulsd .Lpr_f64_1e6(%rip), %xmm0
    addsd .Lpr_f64_half(%rip), %xmm0
    cvttsd2si %xmm0, %rdi
    mov %rbx, %rsi
    call pr_rt_write_scaled
    jmp .Lpr_f64_newline
.Lpr_f64_sci:
    xor %r13, %r13
.Lpr_f64_sci_big:
    movsd .Lpr_f64_10(%rip), %xmm1
    ucomisd %xmm1, %xmm0
    jb .Lpr_f64_sci_small
    divsd %xmm1, %xmm0
    inc %r13
    jmp .Lpr_f64_sci_big
.Lpr_f64_sci_small:
    movsd .Lpr_f64_1(%rip), %xmm1
    ucomisd %xmm1, %xmm0
    jae .Lpr_f64_sci_scaled
    mulsd .Lpr_f64_10(%rip), %xmm0
    dec %r13
    jmp .Lpr_f64_sci_small
.Lpr_f64_sci_scaled:
    mulsd .Lpr_f64_1e6(%rip), %xmm0
    addsd .Lpr_f64_half(%rip), %xmm0
    cvttsd2si %xmm0, %rdi
    cmp $10000000, %rdi
    jne .Lpr_f64_sci_print
    mov $1000000, %rdi
    inc %r13
.Lpr_f64_sci_print:
    mov %rbx, %rsi
    call pr_rt_write_scaled
    lea .Lpr_e(%rip), %rsi
    mov $1, %rdx
    mov %rbx, %rdi
    call pr_rt_write_all
    mov %r13, %rdi
    xor %rsi, %rsi
    mov %rbx, %rdx
    call pr_rt_write_i64
.Lpr_f64_newline:
    test %r12, %r12
    je .Lpr_f64_done
    lea .Lpr_newline(%rip), %rsi
    mov $1, %rdx
    mov %rbx, %rdi
    call pr_rt_write_all
.Lpr_f64_done:
    pop %r13
    pop %r12
    pop %rbx
    xor %rax, %rax
    ret

# pr_rt_write_all(rdi=fd, rsi=buf, rdx=len): loop over partial writes
pr_rt_write_all:
    test %rdx, %rdx
    je 2f
1:
    mov $1, %rax
    syscall
    test %rax, %rax
    jle 2f
    add %rax, %rsi
    sub %rax, %rdx
    jne 1b
2:
    ret

# pr_rt_trap(rdi=msg, rsi=len): message + newline to stderr, exit 101
pr_rt_trap:
    mov %rsi, %rdx
    mov %rdi, %rsi
    mov $2, %rdi
    call pr_rt_write_all
    lea .Lpr_newline(%rip), %rsi
    mov $1, %rdx
    mov $2, %rdi
    call pr_rt_write_all
    mov $101, %rdi
    mov $231, %rax
    syscall

# pr_rt_panic(rdi=code): "panic(<code>)" to stderr, exit 101
pr_rt_panic:
    push %rdi
    lea .Lpr_panic_open(%rip), %rsi
    mov $6, %rdx
    mov $2, %rdi
    call pr_rt_write_all
    pop %rdi
    xor %rsi, %rsi
    mov $2, %rdx
    call pr_rt_write_i64
    lea .Lpr_panic_close(%rip), %rsi
    mov $2, %rdx
    mov $2, %rdi
    call pr_rt_write_all
    mov $101, %rdi
    mov $231, %rax
    syscall

.Lpr_trap_overflow:
    lea .Lpr_msg_overflow(%rip), %rdi
    mov $24, %rsi
    jmp pr_rt_trap
.Lpr_trap_div0:
    lea .Lpr_msg_div0(%rip), %rdi
    mov $21, %rsi
    jmp pr_rt_trap
.Lpr_trap_shift:
    lea .Lpr_msg_shift(%rip), %rdi
    mov $17, %rsi
    jmp pr_rt_trap
.Lpr_trap_char:
    lea .Lpr_msg_char(%rip), %rdi
    mov $22, %rsi
    jmp pr_rt_trap
.Lpr_trap_index:
    lea .Lpr_msg_index(%rip), %rdi
    mov $24, %rsi
    jmp pr_rt_trap
.Lpr_trap_oom:
    lea .Lpr_msg_oom(%rip), %rdi
    mov $18, %rsi
    jmp pr_rt_trap
.Lpr_trap_field:
    lea .Lpr_msg_field(%rip), %rdi
    mov $18, %rsi
    jmp pr_rt_trap
.Lpr_trap_snapshot:
    lea .Lpr_msg_snapshot(%rip), %rdi
    mov $31, %rsi
    jmp pr_rt_trap
.Lpr_trap_range:
    lea .Lpr_msg_range(%rip), %rdi
    mov $20, %rsi
    jmp pr_rt_trap

    .section .rodata
.Lpr_true: .ascii "true"
.Lpr_false: .ascii "false"
.Lpr_newline: .ascii "\n"
.Lpr_dot: .ascii "."
.Lpr_minus: .ascii "-"
.Lpr_e: .ascii "e"
.Lpr_nan: .ascii "NaN"
.Lpr_inf: .ascii "inf"
.Lpr_neginf: .ascii "-inf"
.Lpr_panic_open: .ascii "panic("
.Lpr_panic_close: .ascii ")\n"
.Lpr_msg_overflow: .ascii "arithmetic overflow trap"
.Lpr_msg_div0: .ascii "division by zero trap"
.Lpr_msg_shift: .ascii "shift amount trap"
.Lpr_msg_char: .ascii "invalid char cast trap"
.Lpr_msg_index: .ascii "index out of bounds trap"
.Lpr_msg_oom: .ascii "out of memory trap"
.Lpr_msg_field: .ascii "no such field trap"
.Lpr_msg_snapshot: .ascii "for loop over non-iterable trap"
.Lpr_msg_range: .ascii "range too large trap"
    .align 8
.Lpr_f64_1e6: .double 1000000.0
.Lpr_f64_half: .double 0.5
.Lpr_f64_10: .double 10.0
.Lpr_f64_1: .double 1.0
.Lpr_f64_1em4: .double 0.0001
.Lpr_f64_1e12: .double 1000000000000.0
.Lpr_f64_2p63: .double 9223372036854775808.0
.Lpr_f64_neg2p63: .double -9223372036854775808.0

    .section .bss
    .align 8
pr_arena_base: .quad 0
pr_arena_cur: .quad 0
pr_arena_end: .quad 0

    .section .rodata
"#;

/// Build + optimize the SSA form of a module. Shared by
/// [`emit_asm`] and [`pretty_ssa`].
fn build_ssa(module: &IrModule) -> Result<(Vec<SFunction>, Layouts), Vec<Diag>> {
    check_eligible(module)?;
    let layouts = Layouts::build(module);
    let fn_index: HashMap<String, usize> = module
        .functions
        .iter()
        .enumerate()
        .map(|(i, f)| (f.name.clone(), i))
        .collect();
    let mut functions = Vec::new();
    for func in &module.functions {
        functions.push(build_function(module, func, &layouts, &fn_index)?);
    }
    // Inline, then optimize each function; inlining again
    // after optimization exposes more small callees (and one
    // more recursion level where the size caps allow).
    inline_small(&mut functions);
    inline_general(&mut functions);
    for f in &mut functions {
        optimize_function(f);
    }
    let mut again = inline_small(&mut functions);
    again |= inline_general(&mut functions);
    if again {
        for f in &mut functions {
            optimize_function(f);
        }
    }
    shrink_wrap_leaf_exits(&mut functions);
    Ok((functions, layouts))
}

/// Emit x86-64 assembly for a module in the scalar subset.
/// `Err` means the module is outside the subset (the caller
/// decides whether that is a hard error or a fallback).
pub fn emit_asm(module: &IrModule) -> Result<String, Vec<Diag>> {
    let (functions, layouts) = build_ssa(module)?;
    let main_idx = functions
        .iter()
        .position(|f| f.name == "main")
        .ok_or_else(|| unsupported("a module with no main"))?;
    let mut out = String::new();
    out.push_str(
        "# Generated by the Pirbaba SSA backend (own optimizer +\n\
         # register allocator, no LLVM, no C compiler).\n\
         \x20   .text\n",
    );
    let mut trap_messages: Vec<String> = Vec::new();
    for (idx, f) in functions.iter().enumerate() {
        out.push_str(&format!("# fn {} ({})\n", f.name, idx));
        out.push_str(&codegen_function(f, idx, &mut trap_messages));
    }
    out.push_str(&RUNTIME_ASM.replace("MAINIDX", &main_idx.to_string()));
    for (i, msg) in trap_messages.iter().enumerate() {
        out.push_str(&format!(".Lpr_trapmsg_{i}: .ascii {}\n", asm_string(msg)));
    }
    // Struct field tables for the runtime field lookup:
    // pr_struct_offsets[id] -> {count, (field_id, word_offset)*}
    out.push_str("    .section .rodata\n");
    out.push_str(&format!(
        "pr_struct_count: .quad {}\n",
        layouts.structs.len()
    ));
    out.push_str("pr_struct_offsets:");
    for i in 0..layouts.structs.len() {
        out.push_str(&format!(" .quad .Lpr_struct_{i}\n"));
    }
    if layouts.structs.is_empty() {
        out.push_str(" .quad 0\n");
    }
    for (i, (_, fields)) in layouts.structs.iter().enumerate() {
        out.push_str(&format!(".Lpr_struct_{i}: .quad {}\n", fields.len()));
        for (pos, field) in fields.iter().enumerate() {
            let field_id = layouts.field_ids.get(field).copied().unwrap_or(-1);
            out.push_str(&format!("    .quad {field_id}, {}\n", pos + 1));
        }
    }
    out.push_str("    .section .note.GNU-stack,\"\",@progbits\n");
    Ok(out)
}

fn asm_string(s: &str) -> String {
    let mut out = String::from("\"");
    for &b in s.as_bytes() {
        match b {
            b'"' => out.push_str("\\\""),
            b'\\' => out.push_str("\\\\"),
            0x20..=0x7e => out.push(b as char),
            _ => out.push_str(&format!("\\{b:03o}")),
        }
    }
    out.push('"');
    out
}

/// Pretty-print the optimized SSA form (debugging / tests).
pub fn pretty_ssa(module: &IrModule) -> Result<String, Vec<Diag>> {
    let (functions, _) = build_ssa(module)?;
    let mut out = String::new();
    for f in &functions {
        out.push_str(&format!(
            "\nfn @{}({}) {{\n",
            f.name,
            f.params
                .iter()
                .map(|p| format!("%{p}"))
                .collect::<Vec<_>>()
                .join(", ")
        ));
        for &bid in &f.rpo() {
            let block = f.block(bid);
            out.push_str(&format!("  bb{bid}:\n"));
            for instr in &block.instrs {
                let dest = match instr.dest {
                    Some(d) => format!("%{d} = "),
                    None => String::new(),
                };
                out.push_str(&format!("    {dest}{:?}\n", instr.kind));
            }
            out.push_str(&format!("    {:?}\n", block.term));
        }
        out.push_str("}\n");
    }
    Ok(out)
}

/// Whether a module is in the SSA backend's scalar subset.
pub fn is_eligible(module: &IrModule) -> bool {
    emit_asm(module).is_ok()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn module_for(src: &str) -> IrModule {
        let prog = crate::check_source(src).expect("check");
        crate::ir::lower(&prog).expect("lower")
    }

    #[test]
    fn magic_division_matches_truncating_division() {
        // Simulate the emitted sequence in i128 arithmetic.
        fn simulate(x: i64, d: i64) -> i64 {
            if d < 0 {
                return -simulate(x, -d);
            }
            let (magic, shift) = magic_div_positive(d);
            let mut q = ((magic as i128 * x as i128) >> 64) as i64;
            if magic < 0 {
                q = q.wrapping_add(x);
            }
            q >>= shift;
            if x < 0 {
                q += 1;
            }
            q
        }
        let divisors = [
            3i64,
            5,
            6,
            7,
            9,
            10,
            11,
            13,
            100,
            999,
            12345,
            1_000_003,
            (1 << 40) + 15,
            (1 << 62) - 57,
            i64::MAX - 24,
            -3,
            -7,
            -10,
            -999,
            -12345,
        ];
        let values = [
            0i64,
            1,
            -1,
            6,
            7,
            8,
            -7,
            -8,
            100,
            -100,
            1 << 62,
            -(1 << 62),
            i64::MAX,
            i64::MIN,
            123_456_789_012_345,
            -98_765_432_198_765,
        ];
        for d in divisors {
            for x in values {
                assert_eq!(simulate(x, d), x / d, "x={x} d={d}");
                assert_eq!(x - simulate(x, d) * d, x % d, "mod x={x} d={d}");
            }
        }
    }

    #[test]
    fn loop_program_is_eligible_and_uses_phi() {
        let module = module_for(
            "use std;\nfn main() -> i64 {\n  let mut s: i64 = 0;\n  let mut i: i64 = 0;\n  while i < 200000000 {\n    s = s + i % 7;\n    i = i + 1;\n  }\n  let w: i64 = println_i64(s);\n  return 0;\n}\n",
        );
        let pretty = pretty_ssa(&module).expect("ssa");
        assert!(pretty.contains("Phi"), "loop vars become phis:\n{pretty}");
        let asm = emit_asm(&module).expect("asm");
        assert!(
            !asm.contains("idiv"),
            "modulo by 7 must not use idiv:\n{asm}"
        );
        assert!(asm.contains("imul"), "magic multiply expected:\n{asm}");
        assert!(asm.contains("_start"));
    }

    #[test]
    fn recursion_and_references_are_eligible() {
        let module = module_for(
            "fn bump(p: &mut i64) -> i64 { *p = *p + 5; return *p; }\n\
             fn fact(n: i64) -> i64 { if n <= 1 { return 1; } return n * fact(n - 1); }\n\
             fn main() -> i64 { let mut x: i64 = 32; let r: i64 = bump(&mut x); \
             if r == 37 { return fact(5); } return 1; }\n",
        );
        assert!(is_eligible(&module));
    }

    #[test]
    fn inlining_does_not_misresolve_fresh_values() {
        // Regression: fresh caller value ids can numerically
        // equal callee param ids; inlining add3(2, 5, 8) must
        // fold to 42, not to 2 + 8.
        let module = module_for(
            "fn add3(a: i64, b: i64, c: i64) -> i64 { return a + b * c; }\n\
             fn main() -> i64 { if add3(2, 5, 8) == 42 { return 42; } return 1; }\n",
        );
        let pretty = pretty_ssa(&module).expect("ssa");
        assert!(pretty.contains("Const(42)"), "{pretty}");
    }

    #[test]
    fn strings_are_outside_the_subset() {
        let module = module_for("fn main() -> i64 { let s: &str = \"hi\"; return str_len(s); }\n");
        assert!(!is_eligible(&module));
    }

    #[test]
    fn overflow_trap_is_emitted() {
        let module =
            module_for("fn main() -> i64 { let x: i64 = 9223372036854775807; return x + 1; }\n");
        // Constant folding must not fold the trapping add away:
        // either the jo check or the trap label is present.
        let asm = emit_asm(&module).expect("asm");
        assert!(asm.contains("trap_overflow"), "{asm}");
    }

    #[test]
    fn fib_recursion_elides_sub_overflow_and_shrink_wraps_leaf() {
        // Guard n >= 2 proves n-1/n-2 cannot overflow: they
        // become lea arguments with no jo. The additions can
        // overflow (fib(93)) and must keep their checks. The
        // base case is shrink-wrapped into a frameless
        // wrapper tail-jumping to the body.
        let src = "use std;\nfn fib(n: i64) -> i64 {\n  if n < 2 { return n; }\n  return fib(n - 1) + fib(n - 2);\n}\nfn main() -> i64 { let w: i64 = println_i64(fib(20)); return 0; }\n";
        let module = module_for(src);
        let asm = emit_asm(&module).expect("asm");
        assert!(asm.contains("lea -1(%"), "{asm}");
        assert!(asm.contains("lea -2(%"), "{asm}");
        // In the fib body exactly the two checked additions
        // keep jo (the inlined level's and the outer one);
        // no subtraction remains to guard. (main inlines its
        // own fib tree and the runtime has its own checks,
        // so scope the count to the body section.)
        let body = asm
            .split("# fn fib$body")
            .nth(1)
            .and_then(|rest| rest.split("# fn ").next())
            .unwrap_or("");
        assert_eq!(body.matches("jo .Lpr_trap_overflow").count(), 2, "{body}");
        assert!(!body.contains("sub $"), "{body}");
        assert!(asm.contains("jmp pr_fn_"), "tail jump to body: {asm}");
        let (exit, stdout) = run_native(src);
        assert_eq!((exit, stdout.as_str()), (0, "6765\n"));
        // A checked addition that can overflow still traps.
        let big = "fn add2(x: i64) -> i64 { return x + x; } fn main() -> i64 { return add2(9223372036854775807); }\n";
        let (exit, _) = run_native(big);
        assert_eq!(exit, 101);
        // Negative base case still returns the argument.
        let neg = "fn fib(n: i64) -> i64 { if n < 2 { return n; } return fib(n - 1) + fib(n - 2); } fn main() -> i64 { return fib(0 - 5) + 47; }\n";
        let (exit, _) = run_native(neg);
        assert_eq!(exit, 42);
    }

    #[test]
    fn collatz_shape_masks_mod_and_proves_nonneg() {
        // x % 2 == 0 becomes x & 1 == 0; x is proven
        // non-negative through the outer counter phi, so
        // x / 2 needs no sign correction.
        let src = "fn main() -> i64 { let mut total: i64 = 0; let mut n: i64 = 1; \
                   while n <= 100 { let mut x: i64 = n; \
                     while x > 1 { if x % 2 == 0 { x = x / 2; } else { x = 3 * x + 1; } \
                       total = total + 1; } n = n + 1; } return total - 3100; }\n";
        let (exit, _) = run_native(src);
        assert_eq!(exit, 42);
        let module = module_for(src);
        let asm = emit_asm(&module).expect("asm");
        assert!(asm.contains("and $1,"), "{asm}");
        assert!(!asm.contains("sar $63"), "sign correction remains: {asm}");
    }

    #[test]
    fn overflow_elision_keeps_unproven_checks() {
        // x - 1 with no guard can overflow at i64::MIN.
        let src = "fn dec(x: i64) -> i64 { return x - 1; } fn main() -> i64 { return dec(0 - 9223372036854775807 - 1); }\n";
        let (exit, _) = run_native(src);
        assert_eq!(exit, 101);
        // Loop counter bounded by its guard: i + 1 elides,
        // result unchanged.
        let src = "fn main() -> i64 { let mut s: i64 = 0; let mut i: i64 = 0; while i < 100 { s = s + i; i = i + 1; } return s - 4908; }\n";
        let (exit, _) = run_native(src);
        assert_eq!(exit, 42);
    }

    /// Assemble + link + run SSA output; returns (exit, stdout).
    fn run_native(src: &str) -> (i32, String) {
        use std::sync::atomic::{AtomicU32, Ordering};
        static NEXT: AtomicU32 = AtomicU32::new(0);
        let module = module_for(src);
        let asm = emit_asm(&module).expect("ssa eligible");
        let id = NEXT.fetch_add(1, Ordering::SeqCst);
        let dir =
            std::env::temp_dir().join(format!("pirbaba-ssa-test-{}-{id}", std::process::id()));
        std::fs::create_dir_all(&dir).expect("temp dir");
        let asm_path = dir.join("prog.s");
        let obj_path = dir.join("prog.o");
        let bin_path = dir.join("prog");
        std::fs::write(&asm_path, asm).expect("write asm");
        let as_out = std::process::Command::new("as")
            .arg("-o")
            .arg(&obj_path)
            .arg(&asm_path)
            .output()
            .expect("run as");
        assert!(
            as_out.status.success(),
            "as failed: {}",
            String::from_utf8_lossy(&as_out.stderr)
        );
        let ld_out = std::process::Command::new("ld")
            .arg("-o")
            .arg(&bin_path)
            .arg(&obj_path)
            .output()
            .expect("run ld");
        assert!(
            ld_out.status.success(),
            "ld failed: {}",
            String::from_utf8_lossy(&ld_out.stderr)
        );
        let out = std::process::Command::new(&bin_path)
            .output()
            .expect("run native");
        let _ = std::fs::remove_dir_all(&dir);
        (
            out.status.code().unwrap_or(-1),
            String::from_utf8_lossy(&out.stdout).into_owned(),
        )
    }

    /// Differential proof for the widened subset: SSA-native
    /// stdout/exit must equal interpreter stdout/exit (trap
    /// in the interpreter means exit 101 natively).
    fn assert_differential(name: &str, src: &str) {
        let prog =
            crate::check_source(src).unwrap_or_else(|e| panic!("{name}: check failed: {e:?}"));
        let interp = crate::interp::run(&prog);
        let (exit, stdout) = run_native(src);
        let dump = || {
            let module = crate::ir::lower(&prog).expect("lower");
            let pretty = pretty_ssa(&module).unwrap_or_else(|e| format!("{e:?}"));
            let asm = emit_asm(&module).unwrap_or_else(|e| format!("{e:?}"));
            format!("{pretty}\n{asm}")
        };
        assert_eq!(stdout, interp.stdout, "{name}: stdout\n{}", dump());
        if interp.trap.is_some() {
            assert_eq!(exit, 101, "{name}: trap exit\n{}", dump());
        } else {
            assert_eq!(exit as i64, interp.exit_code, "{name}: exit\n{}", dump());
        }
    }

    #[test]
    fn widened_subset_differential() {
        let cases: &[(&str, &str)] = &[
            (
                "array_sum_mutate_alias",
                "fn main() -> i64 { let mut a: [i64; 4] = [10, 20, 30, 40]; \
                 a[1] = 5; \
                 return a[0] + a[1] + a[2] + a[3] - 43; }\n",
            ),
            (
                "array_repeat_len_loop",
                "fn main() -> i64 { let a: [i64; 5] = [7; 5]; \
                 let mut s: i64 = 0; let mut i: i64 = 0; \
                 while i < a.len() { s = s + a[i]; i = i + 1; } return s; }\n",
            ),
            (
                "struct_fields_alias",
                "struct Point { x: i64, y: i64 }\n\
                 fn main() -> i64 { let mut p: Point = Point { x: 30, y: 12 }; \
                 let q: &mut Point = &mut p; q.x = 40; return p.x + p.y - 10; }\n",
            ),
            (
                "struct_methods",
                "struct Counter { value: i64, step: i64 }\n\
                 impl Counter { fn get(&self) -> i64 { return self.value; } \
                 fn bump(&mut self) -> i64 { self.value = self.value + self.step; \
                 return self.value; } }\n\
                 fn main() -> i64 { let mut c: Counter = Counter { value: 10, step: 8 }; \
                 let r1: i64 = c.bump(); let r2: i64 = c.bump(); \
                 if r1 == 18 { if r2 == 26 { return c.get() + 16; } } return 1; }\n",
            ),
            (
                "enum_match_payload",
                "enum Signal { Stop, Go(i64), Wait }\n\
                 fn main() -> i64 { let a: Signal = Signal::Go(30); \
                 let b: Signal = Signal::Wait; let mut total: i64 = 0; \
                 match a { Go(v) => { total = total + v; } \
                 Stop => { total = total + 1; } Wait => { total = total + 2; } } \
                 match b { Go(v) => { total = total + v; } \
                 Stop => { total = total + 1; } Wait => { total = total + 12; } } \
                 return total; }\n",
            ),
            (
                "option_question",
                "fn halve_even(n: i64) -> Option<i64> { \
                 if n % 2 == 1 { return None; } return Some(n / 2); }\n\
                 fn compute() -> Option<i64> { let a: i64 = halve_even(84)?; \
                 let b: i64 = halve_even(a + 6)?; return Some(b); }\n\
                 fn main() -> i64 { let mut total: i64 = 1; \
                 match compute() { Some(v) => { total = v; } None => { total = 1; } } \
                 return total + 18; }\n",
            ),
            (
                "result_question",
                "fn require_positive(n: i64) -> Result<i64, i64> { \
                 if n <= 0 { return Err(0 - n); } return Ok(n); }\n\
                 fn compute() -> Result<i64, i64> { \
                 let a: i64 = require_positive(18)?; \
                 let b: i64 = require_positive(22)?; return Ok(a + b); }\n\
                 fn main() -> i64 { let mut total: i64 = 1; \
                 match compute() { Ok(v) => { total = v; } Err(e) => { total = e; } } \
                 return total + 2; }\n",
            ),
            (
                "f64_arith_cast",
                "fn main() -> i64 { let a: f64 = 1.5; let b: f64 = 2.25; \
                 let c: f64 = a * b + 0.625; \
                 if a < b { if c == 4.0 { return cast::<i64>(c * 10.5); } } \
                 return 1; }\n",
            ),
            (
                "f64_print_and_math",
                "use std;\nfn main() -> i64 { \
                 let w: i64 = println_f64(2.25); \
                 let x: i64 = println_f64(0.0 - 1.5); \
                 if math_sqrt(144.0) == 12.0 { return 42; } return 1; }\n",
            ),
            (
                "tuple_destructure",
                "fn main() -> i64 { let pair: (i64, bool) = (40, true); \
                 let (n, flag) = pair; if flag { return n + 2; } return 1; }\n",
            ),
            (
                "array_of_structs",
                "struct Cell { v: i64 }\n\
                 fn main() -> i64 { let mut a: [Cell; 3] = \
                 [Cell { v: 10 }, Cell { v: 20 }, Cell { v: 12 }]; \
                 a[1].v = 22; return a[0].v + a[1].v + a[2].v - 2; }\n",
            ),
            (
                "checked_and_char_option",
                "fn main() -> i64 { let mut total: i64 = 0; \
                 match checked_add(20, 22) { Some(v) => { total = v; } \
                 None => { total = 1; } } \
                 match checked_mul(9223372036854775807, 2) { \
                 Some(v) => { total = total + v; } None => { total = total + 0; } } \
                 return total; }\n",
            ),
            (
                "index_out_of_bounds_traps",
                "fn main() -> i64 { let a: [i64; 3] = [1, 2, 3]; \
                 let i: i64 = 5; return a[i]; }\n",
            ),
            (
                "select_overflow_trap_preserved",
                "fn pick(x: i64, odd: bool) -> i64 { \
                 if odd { return 3 * x + 1; } return x / 2; }\n\
                 fn main() -> i64 { return pick(9223372036854775807, true); }\n",
            ),
            (
                "select_no_spurious_trap",
                "fn pick(x: i64, odd: bool) -> i64 { \
                 if odd { return 3 * x + 1; } return x / 2; }\n\
                 fn main() -> i64 { return pick(84, false); }\n",
            ),
            (
                // Speculated 3*x+1 overflows on every iteration
                // but the arm is never taken: no spurious trap.
                // x is loop-derived so nothing constant-folds.
                "spec_checked_no_spurious_trap",
                "fn main() -> i64 { let mut total: i64 = 0; \
                 let mut i: i64 = 0; while i < 6 { \
                 let x: i64 = 9223372036854775807 - i + i; \
                 let mut r: i64 = 0; \
                 if i % 2 == 0 { r = x / 2; } else { r = 3 * x + 1; } \
                 total = total + (r % 100); i = i + 2; } \
                 return total; }\n",
            ),
            (
                // Same diamond, overflowing arm taken: trap.
                "spec_checked_trap_when_taken",
                "fn main() -> i64 { let mut total: i64 = 0; \
                 let mut i: i64 = 1; while i < 6 { \
                 let x: i64 = 9223372036854775807 - i + i; \
                 let mut r: i64 = 0; \
                 if i % 2 == 0 { r = x / 2; } else { r = 3 * x + 1; } \
                 total = total + (r % 100); i = i + 2; } \
                 return total; }\n",
            ),
            (
                // Single-arm checked add at i64::MAX, arm not
                // taken (nested_loop shape): no spurious trap.
                "spec_checked_single_arm_no_spurious",
                "fn main() -> i64 { let mut s: i64 = 9223372036854775807; \
                 let mut i: i64 = 1; while i < 6 { \
                 if i % 2 == 0 { s = s + 1; } i = i + 2; } \
                 return s % 100; }\n",
            ),
            (
                // Speculated unary neg of i64::MIN, arm taken
                // on the second iteration: trap.
                "spec_checked_neg_trap_when_taken",
                "fn main() -> i64 { let mut total: i64 = 0; \
                 let mut i: i64 = 0; while i < 4 { \
                 let x: i64 = 0 - 9223372036854775807 - 1 + i - i; \
                 let mut r: i64 = 0; \
                 if i % 2 == 0 { r = 7; } else { r = -x; } \
                 total = total + r; i = i + 1; } \
                 return total; }\n",
            ),
            (
                "collatz_small",
                "use std;\nfn main() -> i64 { let mut total: i64 = 0; \
                 let mut n: i64 = 1; while n <= 100 { let mut x: i64 = n; \
                 while x > 1 { if x % 2 == 0 { x = x / 2; } \
                 else { x = 3 * x + 1; } total = total + 1; } n = n + 1; } \
                 let w: i64 = println_i64(total); return 0; }\n",
            ),
            (
                "fib_recursion",
                "fn fib(n: i64) -> i64 { if n < 2 { return n; } \
                 return fib(n - 1) + fib(n - 2); }\n\
                 fn main() -> i64 { return fib(20) % 100; }\n",
            ),
            (
                "generics_erased_word",
                "fn id<T>(x: T) -> T { return x; }\n\
                 fn pick_first<T>(a: T, b: T) -> T { return a; }\n\
                 fn main() -> i64 { let mut total: i64 = id::<i64>(40); \
                 if id(true) == true { total = total + 1; } \
                 if pick_first(1, 99) == 1 { total = total + 1; } \
                 return total; }\n",
            ),
            (
                "enum_payload_struct",
                "struct Box2 { v: i64 }\nenum Wrap { Full(Box2), Empty }\n\
                 fn main() -> i64 { let w: Wrap = Wrap::Full(Box2 { v: 42 }); \
                 match w { Full(b) => { return b.v; } Empty => { return 1; } } }\n",
            ),
        ];
        for (name, src) in cases {
            assert_differential(name, src);
        }
    }

    #[test]
    fn corpus_widened_cases_are_ssa_eligible() {
        let corpus = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("corpus");
        for name in [
            "07_arrays",
            "08_structs_methods",
            "09_enums_match",
            "10_option_question",
            "11_result_question",
            "16_f64_arithmetic",
            "22_tuples",
            "24_nested_loops",
        ] {
            let src =
                std::fs::read_to_string(corpus.join(format!("{name}.prr"))).expect("corpus file");
            let prog = crate::check_source(&src).expect("check");
            let module = crate::ir::lower(&prog).expect("lower");
            assert!(is_eligible(&module), "{name} must be SSA-eligible");
            // And it must run identically natively.
            let interp = crate::interp::run(&prog);
            let (exit, stdout) = run_native(&src);
            assert_eq!(stdout, interp.stdout, "{name} stdout");
            assert_eq!(exit as i64, interp.exit_code, "{name} exit");
        }
    }

    #[test]
    fn suite_shapes_differential() {
        // Legacy suite shapes that the widened subset now
        // claims: SSA-native must match the interpreter.
        let cases = std::path::Path::new(env!("CARGO_MANIFEST_DIR")).join("../tests/cases");
        // trait_en stays SSA-ineligible (method on i64
        // receiver) and falls back to the C backend;
        // struct_return_en is outside the IR subset (dyn/FFI).
        for name in ["loop_rotate", "composite_more", "generics_en"] {
            let src = std::fs::read_to_string(cases.join(format!("{name}.prr")))
                .expect("suite case file");
            assert_differential(name, &src);
        }
    }

    #[test]
    fn if_conversion_emits_cmov() {
        let module = module_for(
            "fn pick(x: i64, odd: bool) -> i64 { let mut r: i64 = 0; \
             if odd { r = x >> 1; } else { r = x & 7; } return r; }\n\
             fn main() -> i64 { let mut x: i64 = 84; \
             return pick(x, false); }\n",
        );
        let pretty = pretty_ssa(&module).expect("ssa");
        assert!(pretty.contains("Select"), "if-conversion: {pretty}");
        let asm = emit_asm(&module).expect("asm");
        assert!(asm.contains("cmovne"), "cmov expected: {asm}");
    }

    #[test]
    fn checked_diamond_if_converts_to_spec_checked() {
        // Collatz shape: checked 3*x+1 arm must if-convert
        // to SpecChecked + Select, not stay a branch and not
        // materialize an overflow flag.
        let module = module_for(
            "fn step(x: i64) -> i64 { let mut r: i64 = 0; \
             if x % 2 == 0 { r = x / 2; } else { r = 3 * x + 1; } \
             return r; }\n\
             fn main() -> i64 { let mut x: i64 = 27; \
             let mut i: i64 = 0; while i < 10 { x = step(x); \
             i = i + 1; } return x % 100; }\n",
        );
        let pretty = pretty_ssa(&module).expect("ssa");
        assert!(pretty.contains("SpecChecked"), "spec-checked: {pretty}");
        assert!(pretty.contains("Select"), "select: {pretty}");
        assert!(
            !pretty.contains("OverflowCheck"),
            "no materialized overflow flag: {pretty}"
        );
        let asm = emit_asm(&module).expect("asm");
        assert!(asm.contains("cmovne"), "cmov expected: {asm}");
        assert!(asm.contains("jno"), "side-exit jno expected: {asm}");
    }
}
