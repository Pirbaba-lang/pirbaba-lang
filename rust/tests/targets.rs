//! Subset target emitters: byte-level structure tests for all
//! four targets, plus execution of the emitted wasm bytes by a
//! test-local interpreter for the emitted opcode subset.
//!
//! Honesty note: the wasm interpreter below proves the emitted
//! bytes mean what the IR interpreter means on these programs.
//! It is not a real WebAssembly runtime, and nothing here runs
//! on Windows, macOS, or ARM. See `rust/docs/TARGETS.md`.

use pirbaba::ir::IrModule;
use pirbaba::targets::{emit, is_eligible, subset_diagnostics, Target};

fn module_for(src: &str) -> IrModule {
    let prog = pirbaba::check_source(src).expect("check");
    pirbaba::ir::lower(&prog).expect("lower")
}

const ARITH: &str = "fn main() -> i64 {\n  let a: i64 = 7;\n  let b: i64 = 5;\n  let c: i64 = (a + b) * 3 - 100 / 10 + 17 % 5;\n  let mut total: i64 = c;\n  total = total + 14;\n  total = total - 2;\n  return total;\n}\n";
const LOOP: &str = "fn main() -> i64 {\n  let mut total: i64 = 0;\n  let mut i: i64 = 1;\n  while i <= 20 { total = total + i; i = i + 1; }\n  return total;\n}\n";
const FACT: &str = "fn fact(n: i64) -> i64 {\n  if n <= 1 { return 1; }\n  return n * fact(n - 1);\n}\nfn main() -> i64 { return fact(5); }\n";

// ---------------------------------------------------------------------
// Test-local wasm interpreter (emitted opcode subset only).
// ---------------------------------------------------------------------

struct WasmModule {
    arities: Vec<usize>,
    exports: Vec<(String, usize)>,
    bodies: Vec<(Vec<i64>, Vec<u8>)>, // declared locals (zeroed), code
}

fn read_leb_u(bytes: &[u8], pc: &mut usize) -> u64 {
    let mut result = 0u64;
    let mut shift = 0;
    loop {
        let byte = bytes[*pc];
        *pc += 1;
        result |= ((byte & 0x7f) as u64) << shift;
        if byte & 0x80 == 0 {
            return result;
        }
        shift += 7;
    }
}

fn read_leb_s(bytes: &[u8], pc: &mut usize) -> i64 {
    let mut result = 0i64;
    let mut shift = 0;
    loop {
        let byte = bytes[*pc];
        *pc += 1;
        result |= ((byte & 0x7f) as i64) << shift;
        shift += 7;
        if byte & 0x80 == 0 {
            if shift < 64 && byte & 0x40 != 0 {
                result |= -1i64 << shift;
            }
            return result;
        }
    }
}

fn parse_wasm(bytes: &[u8]) -> WasmModule {
    assert_eq!(&bytes[..4], b"\0asm", "wasm magic");
    assert_eq!(&bytes[4..8], &[1, 0, 0, 0], "wasm version");
    let mut types: Vec<usize> = Vec::new();
    let mut type_of_fn: Vec<usize> = Vec::new();
    let mut exports = Vec::new();
    let mut bodies = Vec::new();
    let mut pc = 8;
    while pc < bytes.len() {
        let id = bytes[pc];
        pc += 1;
        let size = read_leb_u(bytes, &mut pc) as usize;
        let end = pc + size;
        match id {
            1 => {
                let count = read_leb_u(bytes, &mut pc);
                for _ in 0..count {
                    assert_eq!(bytes[pc], 0x60);
                    pc += 1;
                    let params = read_leb_u(bytes, &mut pc) as usize;
                    pc += params;
                    let results = read_leb_u(bytes, &mut pc) as usize;
                    pc += results;
                    types.push(params);
                }
            }
            3 => {
                let count = read_leb_u(bytes, &mut pc);
                for _ in 0..count {
                    type_of_fn.push(read_leb_u(bytes, &mut pc) as usize);
                }
            }
            7 => {
                let count = read_leb_u(bytes, &mut pc);
                for _ in 0..count {
                    let len = read_leb_u(bytes, &mut pc) as usize;
                    let name = String::from_utf8(bytes[pc..pc + len].to_vec()).unwrap();
                    pc += len;
                    let kind = bytes[pc];
                    pc += 1;
                    assert_eq!(kind, 0, "only func exports in the subset shape");
                    let index = read_leb_u(bytes, &mut pc) as usize;
                    exports.push((name, index));
                }
            }
            10 => {
                let count = read_leb_u(bytes, &mut pc);
                for _ in 0..count {
                    let body_size = read_leb_u(bytes, &mut pc) as usize;
                    let body_end = pc + body_size;
                    let groups = read_leb_u(bytes, &mut pc);
                    let mut locals = Vec::new();
                    for _ in 0..groups {
                        let n = read_leb_u(bytes, &mut pc);
                        pc += 1; // valtype
                        locals.extend(std::iter::repeat_n(0i64, n as usize));
                    }
                    bodies.push((locals, bytes[pc..body_end].to_vec()));
                    pc = body_end;
                }
            }
            other => panic!("unexpected wasm section {other}"),
        }
        assert_eq!(pc, end, "section {id} size");
    }
    WasmModule {
        arities: type_of_fn.iter().map(|&t| types[t]).collect(),
        exports,
        bodies,
    }
}

/// Matching end/else positions for structured instructions.
fn match_targets(code: &[u8]) -> std::collections::HashMap<usize, (usize, Option<usize>)> {
    let mut map = std::collections::HashMap::new();
    let mut stack: Vec<(usize, Option<usize>)> = Vec::new();
    let mut pc = 0;
    while pc < code.len() {
        let at = pc;
        let op = code[pc];
        pc += 1;
        match op {
            0x02..=0x04 => {
                pc += 1; // block type
                stack.push((at, None));
            }
            0x05 => {
                let top = stack.last_mut().expect("else without if");
                top.1 = Some(at);
            }
            0x0b => {
                if let Some((start, else_at)) = stack.pop() {
                    map.insert(start, (at, else_at));
                    if let Some(else_at) = else_at {
                        map.insert(else_at, (at, None));
                    }
                }
            }
            0x0c | 0x0d | 0x10 | 0x20 | 0x21 => {
                read_leb_u(code, &mut pc);
            }
            0x41 | 0x42 => {
                read_leb_s(code, &mut pc);
            }
            _ => {}
        }
    }
    map
}

#[derive(Clone, Copy, PartialEq)]
enum FrameKind {
    Block,
    Loop,
}

struct Frame {
    kind: FrameKind,
    start: usize,
    end: usize,
    stack_len: usize,
}

fn run_wasm_fn(
    module: &WasmModule,
    index: usize,
    args: &[i64],
    depth: usize,
) -> Result<i64, String> {
    if depth > 10_000 {
        return Err("call depth".to_string());
    }
    assert_eq!(args.len(), module.arities[index], "arity");
    let (declared, code) = &module.bodies[index];
    let mut locals: Vec<i64> = args.to_vec();
    locals.extend_from_slice(declared);
    let targets = match_targets(code);
    let mut stack: Vec<i64> = Vec::new();
    let mut frames: Vec<Frame> = Vec::new();
    let mut pc = 0usize;
    let mut steps = 0u64;
    macro_rules! pop {
        () => {
            stack.pop().expect("value stack underflow")
        };
    }
    loop {
        steps += 1;
        if steps > 50_000_000 {
            return Err("step limit".to_string());
        }
        let at = pc;
        let op = code[pc];
        pc += 1;
        match op {
            0x00 => return Err("unreachable trap".to_string()),
            0x02 | 0x03 => {
                pc += 1;
                let (end, _) = targets[&at];
                frames.push(Frame {
                    kind: if op == 0x03 {
                        FrameKind::Loop
                    } else {
                        FrameKind::Block
                    },
                    start: pc,
                    end,
                    stack_len: stack.len(),
                });
            }
            0x04 => {
                pc += 1;
                let cond = pop!();
                let (end, else_at) = targets[&at];
                if cond != 0 {
                    frames.push(Frame {
                        kind: FrameKind::Block,
                        start: pc,
                        end,
                        stack_len: stack.len(),
                    });
                } else if let Some(else_at) = else_at {
                    frames.push(Frame {
                        kind: FrameKind::Block,
                        start: else_at + 1,
                        end,
                        stack_len: stack.len(),
                    });
                    pc = else_at + 1;
                } else {
                    pc = end + 1;
                }
            }
            0x05 => {
                // else: reached from the then arm; jump to end.
                let (end, _) = targets[&at];
                frames.pop();
                pc = end + 1;
            }
            0x0b => {
                if frames.pop().is_none() {
                    // Function end.
                    return Ok(stack.pop().unwrap_or(0));
                }
            }
            0x0c | 0x0d => {
                let depth_label = read_leb_u(code, &mut pc) as usize;
                if op == 0x0d && pop!() == 0 {
                    continue;
                }
                let frame_index = frames.len() - 1 - depth_label;
                let frame = &frames[frame_index];
                let (kind, start, end, stack_len) =
                    (frame.kind, frame.start, frame.end, frame.stack_len);
                stack.truncate(stack_len);
                if kind == FrameKind::Loop {
                    frames.truncate(frame_index + 1);
                    pc = start;
                } else {
                    frames.truncate(frame_index);
                    pc = end + 1;
                }
            }
            0x0f => return Ok(stack.pop().unwrap_or(0)),
            0x10 => {
                let callee = read_leb_u(code, &mut pc) as usize;
                let arity = module.arities[callee];
                let args: Vec<i64> = stack.split_off(stack.len() - arity);
                let value = run_wasm_fn(module, callee, &args, depth + 1)?;
                stack.push(value);
            }
            0x1a => {
                pop!();
            }
            0x1b => {
                let cond = pop!();
                let else_value = pop!();
                let then_value = pop!();
                stack.push(if cond != 0 { then_value } else { else_value });
            }
            0x20 => {
                let local = read_leb_u(code, &mut pc) as usize;
                stack.push(locals[local]);
            }
            0x21 => {
                let local = read_leb_u(code, &mut pc) as usize;
                locals[local] = pop!();
            }
            0x41 | 0x42 => {
                let value = read_leb_s(code, &mut pc);
                stack.push(value);
            }
            0x45 | 0x50 => {
                let a = pop!();
                stack.push((a == 0) as i64);
            }
            0x47 => {
                let b = pop!();
                let a = pop!();
                stack.push((a != b) as i64);
            }
            0x51..=0x5a => {
                let b = pop!();
                let a = pop!();
                let value = match op {
                    0x51 => a == b,
                    0x52 => a != b,
                    0x53 => a < b,
                    0x55 => a > b,
                    0x57 => a <= b,
                    0x59 => a >= b,
                    0x5a => (a as u64) >= (b as u64),
                    _ => panic!("comparison opcode {op:#x} not in subset"),
                };
                stack.push(value as i64);
            }
            0x71 => {
                let b = pop!();
                let a = pop!();
                stack.push(a & b);
            }
            0x7c..=0x87 => {
                let b = pop!();
                let a = pop!();
                let value = match op {
                    0x7c => a.wrapping_add(b),
                    0x7d => a.wrapping_sub(b),
                    0x7e => a.wrapping_mul(b),
                    0x7f => a.checked_div(b).ok_or("div trap")?,
                    0x81 => {
                        if b == 0 {
                            return Err("rem trap".to_string());
                        }
                        a.wrapping_rem(b)
                    }
                    0x83 => a & b,
                    0x84 => a | b,
                    0x85 => a ^ b,
                    0x86 => a.wrapping_shl((b & 63) as u32),
                    0x87 => a.wrapping_shr((b & 63) as u32),
                    _ => panic!("arith opcode {op:#x} not in subset"),
                };
                stack.push(value);
            }
            0xad => {
                let a = pop!();
                stack.push(a & 0xffff_ffff);
            }
            other => panic!("opcode {other:#x} not in emitted subset"),
        }
    }
}

fn run_wasm_export(bytes: &[u8], name: &str, args: &[i64]) -> Result<i64, String> {
    let module = parse_wasm(bytes);
    let index = module
        .exports
        .iter()
        .find(|(export, _)| export == name)
        .map(|(_, index)| *index)
        .unwrap_or_else(|| panic!("export {name} missing"));
    run_wasm_fn(&module, index, args, 0)
}

/// Emitted wasm must agree with the IR interpreter: same exit
/// value, or both trap.
fn assert_wasm_matches_interp(src: &str) {
    let prog = pirbaba::check_source(src).expect("check");
    let interp = pirbaba::interp::run(&prog);
    let module = pirbaba::ir::lower(&prog).expect("lower");
    let bytes = emit(&module, Target::Wasm32).expect("wasm emit");
    match (run_wasm_export(&bytes, "main", &[]), &interp.trap) {
        (Ok(value), None) => assert_eq!(value, interp.exit_code, "src: {src}"),
        (Err(_), Some(_)) => {}
        (got, trap) => panic!(
            "wasm {got:?} vs interp exit {} trap {trap:?}: {src}",
            interp.exit_code
        ),
    }
}

#[test]
fn wasm_shape_and_exports() {
    let module = module_for(FACT);
    let bytes = emit(&module, Target::Wasm32).expect("wasm");
    let parsed = parse_wasm(&bytes);
    let names: Vec<&str> = parsed.exports.iter().map(|(n, _)| n.as_str()).collect();
    assert_eq!(names, ["fact", "main"]);
    assert_eq!(run_wasm_export(&bytes, "fact", &[6]), Ok(720));
    assert_eq!(run_wasm_export(&bytes, "main", &[]), Ok(120));
    // Deterministic bytes.
    assert_eq!(bytes, emit(&module, Target::Wasm32).expect("wasm again"));
}

#[test]
fn wasm_matches_interpreter_on_subset_programs() {
    let cases = [
        ARITH,
        LOOP,
        FACT,
        // if/else chain
        "fn points(score: i64) -> i64 {\n  if score >= 90 { return 4; }\n  else if score >= 75 { return 3; }\n  else if score >= 50 { return 2; }\n  else { return 1; }\n}\nfn main() -> i64 { return points(95) + points(80) + points(60) + points(10); }\n",
        // bool logic with short circuit
        "fn main() -> i64 {\n  let a: bool = true;\n  let b: bool = false;\n  let mut total: i64 = 0;\n  if a && !b { total = total + 10; }\n  if b || a { total = total + 20; }\n  if false && a { total = total + 100; }\n  if true || b { total = total + 5; }\n  return total + 7;\n}\n",
        // bitwise and shifts
        "fn main() -> i64 {\n  let x: i64 = 12 & 10;\n  let y: i64 = 12 | 10;\n  let z: i64 = 12 ^ 10;\n  let s: i64 = 1 << 5;\n  let t: i64 = 256 >> 3;\n  let mut total: i64 = x + y + z;\n  if s == t { total = total + 14; }\n  return total;\n}\n",
        // nested loops with break/continue
        "fn main() -> i64 {\n  let mut total: i64 = 0;\n  let mut i: i64 = 0;\n  while i < 6 {\n    i = i + 1;\n    if i == 4 { continue; }\n    let mut j: i64 = 0;\n    while j < 10 {\n      j = j + 1;\n      if j > 2 { break; }\n      total = total + 1;\n    }\n  }\n  return total * 4 + 2;\n}\n",
        // eight arguments, recursion, negative arithmetic
        "fn sum8(a: i64, b: i64, c: i64, d: i64, e: i64, f: i64, g: i64, h: i64) -> i64 {\n  return a + b + c + d + e + f + g + h;\n}\nfn fib(n: i64) -> i64 {\n  if n < 2 { return n; }\n  return fib(n - 1) + fib(n - 2);\n}\nfn main() -> i64 { return sum8(1, 2, 3, 4, 5, 6, 7, 8) + fib(10) - 49; }\n",
        // compound assignment and unary
        "fn main() -> i64 {\n  let mut x: i64 = 50;\n  x += 10;\n  x -= 3;\n  let y: i64 = -x;\n  return x + y + 42;\n}\n",
        // traps: overflow, div by zero, MIN / -1, MIN % -1,
        // bad shift, negated MIN, panic
        "fn main() -> i64 { let x: i64 = 9223372036854775807; return x + 1; }\n",
        "fn main() -> i64 { let x: i64 = 0 - 9223372036854775807 - 1; return x - 1; }\n",
        "fn main() -> i64 { let x: i64 = 3037000500; return x * x; }\n",
        "fn main() -> i64 { let z: i64 = 0; return 10 / z; }\n",
        "fn main() -> i64 { let x: i64 = 0 - 9223372036854775807 - 1; let y: i64 = 0 - 1; return x / y; }\n",
        "fn main() -> i64 { let x: i64 = 0 - 9223372036854775807 - 1; let y: i64 = 0 - 1; return x % y; }\n",
        "fn main() -> i64 { let s: i64 = 64; return 1 << s; }\n",
        "fn main() -> i64 { let s: i64 = 0 - 1; return 8 >> s; }\n",
        "fn main() -> i64 { let x: i64 = 0 - 9223372036854775807 - 1; return -x; }\n",
        "fn main() -> i64 { panic!(7); return 0; }\n",
        // boundary values that must not trap
        "fn main() -> i64 { let x: i64 = 0 - 9223372036854775807 - 1; if x / 1 == x { return 42; } return 1; }\n",
        "fn main() -> i64 { let x: i64 = 9223372036854775807; if x % 10 == 7 { return 42; } return 1; }\n",
    ];
    for src in cases {
        assert_wasm_matches_interp(src);
    }
}

#[test]
fn arm64_asm_shape() {
    let module = module_for(FACT);
    let asm = String::from_utf8(emit(&module, Target::Arm64).expect("arm64")).unwrap();
    for needle in [
        ".globl _start",
        "_start:",
        ".globl fact",
        "fact:",
        "bl pr_fn_",
        "stp x29, x30, [sp, #-16]!",
        "ldp x29, x30, [sp], #16",
        "svc #0",
        ".Lpr_trap:",
        "mov x0, #101",
        "Not run-verified",
    ] {
        assert!(asm.contains(needle), "missing {needle}:\n{asm}");
    }
    // Checked arithmetic and overflow-checked multiply.
    let module = module_for(
        "fn f(a: i64, b: i64) -> i64 { return a * b + a / b; }\nfn main() -> i64 { return f(6, 7); }\n",
    );
    let asm = String::from_utf8(emit(&module, Target::Arm64).expect("arm64")).unwrap();
    for needle in [
        "adds x9, x9, x10",
        "b.vs .Lpr_trap",
        "smulh",
        "sdiv",
        "cbz x10, .Lpr_trap",
    ] {
        assert!(asm.contains(needle), "missing {needle}:\n{asm}");
    }
    // Deterministic text.
    assert_eq!(
        asm,
        String::from_utf8(emit(&module, Target::Arm64).unwrap()).unwrap()
    );
}

fn u16_at(bytes: &[u8], at: usize) -> u16 {
    u16::from_le_bytes(bytes[at..at + 2].try_into().unwrap())
}
fn u32_at(bytes: &[u8], at: usize) -> u32 {
    u32::from_le_bytes(bytes[at..at + 4].try_into().unwrap())
}
fn u64_at(bytes: &[u8], at: usize) -> u64 {
    u64::from_le_bytes(bytes[at..at + 8].try_into().unwrap())
}

#[test]
fn windows_pe32plus_shape() {
    let module = module_for(FACT);
    let pe = emit(&module, Target::WindowsPe32Plus).expect("pe");
    assert_eq!(&pe[..2], b"MZ");
    let pe_at = u32_at(&pe, 0x3c) as usize;
    assert_eq!(&pe[pe_at..pe_at + 4], b"PE\0\0");
    let coff = pe_at + 4;
    assert_eq!(u16_at(&pe, coff), 0x8664, "machine x86-64");
    assert_eq!(u16_at(&pe, coff + 2), 1, "one section");
    assert_eq!(u16_at(&pe, coff + 16), 240, "optional header size");
    let opt = coff + 20;
    assert_eq!(u16_at(&pe, opt), 0x20b, "PE32+ magic");
    assert_eq!(u32_at(&pe, opt + 16), 0x1000, "entry RVA");
    assert_eq!(u64_at(&pe, opt + 24), 0x1_4000_0000, "image base");
    assert_eq!(u16_at(&pe, opt + 68), 3, "console subsystem");
    assert_eq!(u32_at(&pe, opt + 108), 16, "data directories");
    // No imports: directory 1 (import table) is zero.
    assert_eq!(u64_at(&pe, opt + 112 + 8), 0);
    let section = opt + 240;
    assert_eq!(&pe[section..section + 5], b".text");
    let vsize = u32_at(&pe, section + 8) as usize;
    let raw_size = u32_at(&pe, section + 16) as usize;
    let raw_ptr = u32_at(&pe, section + 20) as usize;
    assert_eq!(u32_at(&pe, section + 36), 0x6000_0020, "code|exec|read");
    assert_eq!(pe.len(), raw_ptr + raw_size);
    assert!(vsize <= raw_size && raw_size.is_multiple_of(0x200));
    // Entry wrapper: call main; ret. The call target is a
    // function prologue (push rbp; mov rbp, rsp).
    let code = &pe[raw_ptr..raw_ptr + vsize];
    assert_eq!(code[0], 0xe8, "entry is a call");
    let rel = i32::from_le_bytes(code[1..5].try_into().unwrap());
    let main_at = (5 + rel) as usize;
    assert_eq!(&code[main_at..main_at + 4], &[0x55, 0x48, 0x89, 0xe5]);
    assert_eq!(code[5], 0xc3, "entry returns to loader");
    assert!(
        code.windows(2).any(|w| w == [0x0f, 0x0b]),
        "ud2 trap present"
    );
    assert_eq!(pe, emit(&module, Target::WindowsPe32Plus).unwrap());
}

#[test]
fn macos_macho64_shape() {
    let module = module_for(FACT);
    let macho = emit(&module, Target::MacosMachO64).expect("macho");
    assert_eq!(u32_at(&macho, 0), 0xfeed_facf, "MH_MAGIC_64");
    assert_eq!(u32_at(&macho, 4), 0x0100_0007, "CPU_TYPE_X86_64");
    assert_eq!(u32_at(&macho, 12), 2, "MH_EXECUTE");
    let ncmds = u32_at(&macho, 16);
    let sizeof_cmds = u32_at(&macho, 20) as usize;
    assert_eq!(ncmds, 5);
    // Walk load commands; collect the facts the shape promises.
    let mut at = 32usize;
    let mut saw_pagezero = false;
    let mut saw_text = false;
    let mut saw_dyld = false;
    let mut entryoff = None;
    for _ in 0..ncmds {
        let cmd = u32_at(&macho, at);
        let cmdsize = u32_at(&macho, at + 4) as usize;
        match cmd {
            0x19 => {
                let name = &macho[at + 8..at + 24];
                if name.starts_with(b"__PAGEZERO") {
                    saw_pagezero = true;
                    assert_eq!(u64_at(&macho, at + 32), 0x1_0000_0000, "pagezero vmsize");
                }
                if name.starts_with(b"__TEXT") {
                    saw_text = true;
                    assert_eq!(u32_at(&macho, at + 64), 1, "one section");
                    let section = at + 72;
                    assert!(macho[section..section + 16].starts_with(b"__text"));
                    let offset = u32_at(&macho, section + 48) as usize;
                    let size = u64_at(&macho, section + 40) as usize;
                    assert!(offset + size <= macho.len());
                }
            }
            0x0e => {
                saw_dyld = true;
                assert!(macho[at + 12..at + cmdsize].starts_with(b"/usr/lib/dyld\0"));
            }
            0x8000_0028 => entryoff = Some(u64_at(&macho, at + 8) as usize),
            0x32 => assert_eq!(u32_at(&macho, at + 8), 1, "platform macOS"),
            other => panic!("unexpected load command {other:#x}"),
        }
        at += cmdsize;
    }
    assert_eq!(at, 32 + sizeof_cmds);
    assert!(saw_pagezero && saw_text && saw_dyld);
    let entryoff = entryoff.expect("LC_MAIN");
    assert!(entryoff >= at && entryoff % 16 == 0);
    // Entry wrapper: call main; mov rdi, rax; exit syscall.
    let code = &macho[entryoff..];
    assert_eq!(code[0], 0xe8, "entry is a call");
    let rel = i32::from_le_bytes(code[1..5].try_into().unwrap());
    let main_at = (5 + rel) as usize;
    assert_eq!(&code[main_at..main_at + 4], &[0x55, 0x48, 0x89, 0xe5]);
    assert_eq!(&code[5..8], &[0x48, 0x89, 0xc7], "mov rdi, rax");
    assert_eq!(code[8], 0xb8, "mov eax, exit syscall number");
    assert_eq!(u32_at(code, 9), 0x0200_0001);
    assert_eq!(&code[13..15], &[0x0f, 0x05], "syscall");
    assert_eq!(macho, emit(&module, Target::MacosMachO64).unwrap());
}

#[test]
fn library_shape_needs_no_main_except_executables() {
    let module = module_for("fn add(a: i64, b: i64) -> i64 { return a + b; }\n");
    let wasm = emit(&module, Target::Wasm32).expect("wasm lib");
    assert_eq!(run_wasm_export(&wasm, "add", &[19, 23]), Ok(42));
    let asm = String::from_utf8(emit(&module, Target::Arm64).expect("arm lib")).unwrap();
    assert!(asm.contains(".globl add"));
    assert!(!asm.contains("_start:"), "no entry without main:\n{asm}");
    for target in [Target::WindowsPe32Plus, Target::MacosMachO64] {
        let err = emit(&module, target).expect_err("executable needs main");
        assert!(err[0].msg.contains("main"), "{}", err[0].msg);
    }
}

#[test]
fn outside_subset_is_diagnosed_not_emitted() {
    let cases: &[(&str, &str)] = &[
        ("fn main() -> i64 { let s: &str = \"hi\"; return str_len(s); }\n", "str"),
        ("fn main() -> i64 { let x: f64 = 1.5; return 0; }\n", "f64"),
        (
            "struct P { x: i64 }\nfn main() -> i64 { let p: P = P { x: 42 }; return p.x; }\n",
            "struct",
        ),
        ("fn main() -> i64 { let a: [i64; 3] = [1, 2, 3]; return a[0]; }\n", "array"),
        ("use std;\nfn main() -> i64 { let w: i64 = println_i64(42); return 0; }\n", "println_i64"),
        (
            "fn bump(p: &mut i64) -> i64 { *p = *p + 1; return *p; }\nfn main() -> i64 { let mut x: i64 = 41; return bump(&mut x); }\n",
            "&mut",
        ),
        (
            "fn nine(a: i64, b: i64, c: i64, d: i64, e: i64, f: i64, g: i64, h: i64, i: i64) -> i64 { return a; }\nfn main() -> i64 { return nine(1, 2, 3, 4, 5, 6, 7, 8, 9); }\n",
            "max 8",
        ),
    ];
    for (src, needle) in cases {
        let prog = pirbaba::check_source(src).expect("check");
        let module = pirbaba::ir::lower(&prog).expect("lower");
        assert!(!is_eligible(&module), "should reject: {src}");
        let diags = subset_diagnostics(&module);
        assert!(
            diags.iter().any(|d| d.msg.contains(needle)),
            "expected a diagnostic naming {needle:?} for {src}, got {diags:?}"
        );
        for target in [
            Target::Wasm32,
            Target::Arm64,
            Target::WindowsPe32Plus,
            Target::MacosMachO64,
        ] {
            assert!(
                emit(&module, target).is_err(),
                "{target:?} must reject: {src}"
            );
        }
    }
    assert!(is_eligible(&module_for(ARITH)));
    assert!(subset_diagnostics(&module_for(LOOP)).is_empty());
}

#[test]
fn target_names_parse_like_cli_completions() {
    assert_eq!(Target::parse("arm64"), Some(Target::Arm64));
    assert_eq!(Target::parse("aarch64"), Some(Target::Arm64));
    assert_eq!(Target::parse("wasm"), Some(Target::Wasm32));
    assert_eq!(Target::parse("webassembly"), Some(Target::Wasm32));
    assert_eq!(Target::parse("windows"), Some(Target::WindowsPe32Plus));
    assert_eq!(Target::parse("win64"), Some(Target::WindowsPe32Plus));
    assert_eq!(Target::parse("pe"), Some(Target::WindowsPe32Plus));
    assert_eq!(Target::parse("macos"), Some(Target::MacosMachO64));
    assert_eq!(Target::parse("darwin"), Some(Target::MacosMachO64));
    assert_eq!(Target::parse("mach-o"), Some(Target::MacosMachO64));
    assert_eq!(Target::parse("riscv"), None);
    assert_eq!(Target::Wasm32.extension(), "wasm");
    assert_eq!(Target::WindowsPe32Plus.extension(), "exe");
}
