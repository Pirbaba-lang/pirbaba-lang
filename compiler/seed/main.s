# Pirbaba stage0 compiler, hand-written x86-64 assembly, syscalls only, no libc.
# generic methods/associated types/supertraits/enum impls: template
# methods (generic method or generic impl) register as inline generic fns
# with receiver as param0; calls synthesize a receiver arg and reuse the
# generic-fn inline/inference/bounds/turbofish machinery. Assoc types
# type/prokar/প্রকার (kw78); projections Self::Item / Square::Item /
# S::Item resolve via assoc bindings (kind33 pool projection when abstract,
# 34/35 &/&mut projection). Supertraits: impl requires supertrait impl
# (deferred check), dyn vtable flattens super methods, &dyn with generic
# method/assoc type in trait or supertrait is die_trait (object safety).
# Enum impls: &enum/&mut enum kinds 31/32, match self, assoc fns, generic
# impls impl<T> Maybe<T>/Pair<T>. Limits: <=2 combined impl+method generic
# params, no by-value self for struct/enum, no GATs, template method
# params/ret follow generic-fn inline limits (no struct by value).
# CFG borrow/move: snapshot/join of per-var state (moved, shared
# count, mut flag, up to 4 holder targets, partial field-moved mask) at
# if/match/while joins; loop-carried moved check incl. continue states,
# break states join loop exit; block-exit holder release; dangling
# borrow by block depth; partial field moves; call-arg holder pinning;
# &mut call-return transfer; parenthesized Future/fn/Task arg moves.
# Checker-only, no new syntax/diagnostics (borrow/move kinds reused).
# Drop/FeleDao/ফেলেদাও: compiler-known traits 0/1/2 pre-registered
# (synthetic trait entries, one method drop/fele_dao/ফেলে_দাও with sig
# fn drop(&mut self) -> i64, safe only; redeclaring the trait, impl for
# scalar/enum, duplicate/overlapping impl, wrong sig, explicit .drop()
# call and partial move of a droppable field are die_drop trilingual).
# impl Drop for Vec (generic template name, no type args) covers every
# instantiation; concrete impl Drop for Vec<i64> also works (two concrete
# instantiations of one template under one spelling mangle-collide:
# known limit). Cleanup stack = defer stack raised 64 -> 256 entries,
# kinds 0=defer slice 1=drop var, LIFO interleaved; emit_defers paths
# (block exit/return/?/break/continue, inline via defer_base) drop in
# registration order reversed, own Drop method then fields in decl
# order, skipped when moved. Block fallthrough poisons dropped vars
# (moved=1) so use-after-scope rejects; return/break/continue/? do not
# poison. Overwrite assignment and droppable field assignment drop the
# old value before the store. Bare-var move marking extended to struct
# literal fields and Option/Result/enum constructor payloads (array
# elements are i64-only here, so nothing to mark). No drop for
# temporaries, array/enum/Option/Result locals, closure captures,
# Future/Task; conditional move leaks instead of double-dropping.
# forget/bhule_jao/ভুলে_যাও (kw74, safe): bare local var only (die_forget
# trilingual otherwise); marks it moved (any type, Copy included) so
# scope-exit Drop is skipped and later use is die_move; borrow-checked
# like a move, releases a borrow it holds; emits xor %eax, i64 0.
# Idempotent on already-moved x (stage1 parity: conditional forget in
# a returning branch + unconditional forget after, std net wrappers;
# moved tracking is flow-insensitive, conditional move leaks).
# private fields: priv/gopon/গোপন (kw73) struct fields,
# file-origin seal via splice segment table (origin_at pos), std
# owner fields priv + constructors; forge literal/read/write/borrow
# from another file is die_priv trilingual. Inline/generic re-parse
# checks callee file; closure/trait-default arena inherits origin.
# break/continue (break/thamo/থামো, continue/choluk/চলুক,
# kw71/72) in main language: innermost-loop globals loop_id/rotate/
# defer_base/cont_used saved+restored by do_while, inline expansion
# and parse_fn; break/continue emit defers downto loop_defer_base
# (exited scopes run theirs, outer defers do not), rotated continue
# jumps .Lcont before the trailing condition, outside-loop is
# die_loop (trilingual). scan_has_breakcont kills trip-count proof.
# closures+async: fn/Future/Task fat values (kind 23/24/25,
# %rax=code/control %rdx=env/state), heap envs and
# async futures over a header bump allocator (brk arena, futex-PI
# lock). stackless poll/waker executor, heap state
# machines, spawn_task enqueues a task (no thread). # cancel_task (kw102) + select2 (kw103) over Future/Task pairs;
# deep cancel (awaited child/select arms), select3
# (kw106) + select4 (kw107), drop-cancel of Future/Task lets;
# task word 72=cancelled, 24: 0 pending/1 done/2 cancelled
# (result -1 sentinel), waiters are heap nodes {waiter,next}
# so one parent may await two tasks (select). Closure bodies
# queue as synthesized source parsed after the program.
# dyn trait objects (&dyn/&mut dyn, dyn/choloman/চলমান, vtable
# dispatch), generic collections support, type_words/ref_addr/cast builtins.
# traits/impl/methods/bounds/Self both compilers (static dispatch).
# hot-path specialization inside inline-marked expansions
# (hot_depth>0, fn entry elig=2): inline param intervals from args,
# interval-proven comparison folding (bounds hoisting), div/mod-by-
# const result intervals, x % var power-of-two fast path (and-mask,
# guarded idiv fallback, traps preserved). Mirrors stage1.
# FFI: extern/bahir/বাহির "C" { fn name(...) -> T; } imports
# (unsafe to call, SysV thunk fn_<hash> -> raw C symbol) and
# [pub] extern "C" fn name(...) { } exports (.globl raw symbol thunk ->
# fn_<hash>). Scalar/bool/f64/f32/narrow ints, *const/*mut T, &T/&mut T
# and &str (ptr+len two regs, C struct pirbaba_str) args/returns; f64/f32
# cross in xmm regs via the thunk. No struct-by-value/varargs/other ABI.
# Usage: pirbabac [--borrow-cert] input.prr [output.s]
# (default output: stdout; --borrow-cert also writes the borrow
# certificate sidecar <output>.borrow-cert, or <input>.borrow-cert
# when output is stdout; --dhar-shakkhor and --ধার-স্বাক্ষর are the
# same flag; flag may sit anywhere in argv)
# Trilingual 1:1:1 keywords EN/Bangla/Banglish. Emits AT&T asm; assemble+link with as/ld.
# Types (kind,aux): 1 i64 2 bool 3 array 4 &i64 5 &mut i64 6 struct 7 enum
# 8 &str 9 Option 10 Result 11 &struct 12 &mut struct 13 type-param(aux=idx)
# 16/17 &param/&mut param 18/19/20 Self/&Self/&mut Self 21 &dyn 22 &mut dyn
# 26 &bool 27 &mut bool . 28 f64 29 &f64 30 &mut f64 (# bits in GPR, xmm transient, compile-time literal bits movabs).
# 31/32 &enum/&mut enum 33 projection 34/35 &/&mut projection.
# 36 *const T 37 *mut T (const/sthir/স্থির kw79; aux=interned
# pointee via pool_arg(aux,0), Copy, not a ref; deref/arith/cast unsafe,
# *mut T coerces to *const T by pointee compare, aux ids differ).
# (aux=trait idx; fat ptr %rax=data %rdx=vtable, like &str).
# 23 fn (aux sig: nparams bits0-1, param kind-1 bits2-4, ret kind-1
# bit5; params/ret i64|bool, 0..3 params) 24 Future<T> 25 Task<T>
# (aux=T kind 1/2). All three are 2-word non-Copy fat values.
# Aux: decl id for 6/7/11/12 (generic templates monomorphized into concrete
# decl entries), interned pool id for 9/10 (0=unknown, None/partial Ok/Err).
# Composite words contiguous ascending from %rax ptr (struct; enum/Option/
# Result %rdx=tag, %rax=payload scalar or ptr to payload words, tag last).
# &str is a fat pointer: %rax=ptr, %rdx=len in exprs/returns; as a param it
# takes two consecutive arg regs (ptr, len); total arg words <= 6. Vars hold
# both words in 2 stack slots (len at base, ptr at base+1), never a register.
# Var region base slot b size s: word j at slot b+s-1-j.
    .macro PPKW3 name
    lea pp_k_\name(%rip),%rcx; lea pp_k_\name\()_bl(%rip),%r8
    lea pp_k_\name\()_bn(%rip),%r9; call pp_kw3
    .endm
    .text
    .globl _start
_start:
    mov (%rsp),%rax
    cmp $2,%rax
    jl die
    mov %rax,%rdi; lea 8(%rsp),%rsi; call bc_scan_argv
    call bc_unlink_cert
    mov inpath(%rip),%rdi
    mov $2,%rax; xor %rsi,%rsi; xor %rdx,%rdx; syscall
    test %rax,%rax; js die
    mov %rax,%r12
    lea srcbuf(%rip),%r13; xor %r14,%r14
1:  mov $0,%rax; mov %r12,%rdi; lea (%r13,%r14),%rsi; mov $65536,%rdx; syscall
    test %rax,%rax; js die; jz 2f; add %rax,%r14; jmp 1b
2:  mov %r14,srclen(%rip); lea srcbuf(%rip),%rax; mov %rax,srcbase(%rip); mov %rax,pos(%rip); add %r14,%rax; mov %rax,endp(%rip)
    call mod_expand_main
    call panic_scan
    movq $1,outfd(%rip)
    cmpq $0,outpath(%rip); je 3f
    mov outpath(%rip),%rdi; mov $2,%rax; mov $577,%rsi; mov $420,%rdx; syscall
    test %rax,%rax; js die; mov %rax,outfd(%rip)
3:  lea s_header(%rip),%rsi; call emits
    lea s_panic_runtime(%rip),%rsi; call emits
    call parse_program
    call tr_check_supertraits
    call gen_process
    call tr_emit_vtables
    call emit_drop_thunks
    call flush
    call bc_write_cert
    mov $60,%rax; xor %rdi,%rdi; syscall
die:
    lea m_syn_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_syn_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_syn_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
die_closure:
    lea m_clo_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_clo_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_clo_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
die_params:
    lea m_par_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_par_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_par_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
die_type:
    lea m_typ_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_typ_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_typ_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
die_mut:
    lea m_mut_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_mut_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_mut_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
die_borrow:
    lea m_bor_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_bor_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_bor_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
die_move:
    lea m_mov_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_mov_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_mov_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
die_unknown:
    lea m_unk_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_unk_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_unk_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
die_unsafe:
    lea m_uns_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_uns_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_uns_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
die_ffi:
    lea m_ffi_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_ffi_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_ffi_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
die_bounds:
    lea m_bnd_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_bnd_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_bnd_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
die_thread:
    lea m_thr_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_thr_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_thr_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
die_depth:
    lea m_dep_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_dep_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_dep_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
die_literal:
    lea m_lit_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_lit_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_lit_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
die_loop:
    lea m_loop_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_loop_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_loop_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
die_priv:
    lea m_priv_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_priv_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_priv_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
die_drop:
    lea m_drop_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_drop_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_drop_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
die_forget:
    lea m_forget_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_forget_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_forget_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
die_lifetime:
    lea m_lt_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_lt_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_lt_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
die_sendsync:
    lea m_ss_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_ss_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_ss_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
die_pin:
    lea m_pin_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_pin_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_pin_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
die_dropcheck:
    lea m_dc_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_dc_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_dc_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
wr2: # rsi cstr -> stderr
    xor %rdx,%rdx
1:  cmpb $0,(%rsi,%rdx); je 2f; inc %rdx; jmp 1b
2:  mov $1,%rax; mov $2,%rdi; syscall; ret
wr2num: # rax unsigned -> stderr
    sub $32,%rsp; lea 32(%rsp),%rsi; mov $10,%rcx
1:  xor %rdx,%rdx; div %rcx; add $48,%dl; dec %rsi; mov %dl,(%rsi); test %rax,%rax; jnz 1b
    lea 32(%rsp),%rdx; sub %rsi,%rdx; mov $1,%rax; mov $2,%rdi; syscall
    add $32,%rsp; ret
diag:
    lea s_errat(%rip),%rsi; call wr2
    # line:col (codepoint col) from srcbuf to pos
    mov srcbase(%rip),%rsi; mov pos(%rip),%rcx; mov $1,%rbx; mov $1,%r12
1:  cmp %rcx,%rsi; jae 3f; movzbq (%rsi),%rax
    cmp $10,%rax; jne 2f; inc %rbx; mov $1,%r12; inc %rsi; jmp 1b
2:  mov %rax,%rdx; and $192,%rdx; cmp $128,%rdx; je 21f; inc %r12
21: inc %rsi; jmp 1b
3:  mov %rbx,%rax; call wr2num; lea s_colon2(%rip),%rsi; call wr2
    mov %r12,%rax; call wr2num; lea s_nl(%rip),%rsi; call wr2
    lea s_en(%rip),%rsi; call wr2; mov err_en(%rip),%rsi; call wr2; lea s_nl(%rip),%rsi; call wr2
    lea s_bn(%rip),%rsi; call wr2; mov err_bn(%rip),%rsi; call wr2; lea s_nl(%rip),%rsi; call wr2
    lea s_bl(%rip),%rsi; call wr2; mov err_bl(%rip),%rsi; call wr2; lea s_nl(%rip),%rsi; call wr2
    mov $60,%rax; mov $1,%rdi; syscall

# Seed modules, included in the original single-file order.
.include "output.s"
.include "lexer.s"
.include "modules.s"
.include "preprocess.s"
.include "borrow.s"
.include "panic.s"
.include "optimize.s"
.include "types_ext.s"
.include "traits.s"
.include "closures.s"
.include "ffi.s"
.include "prescan.s"
.include "codegen.s"
.include "data.s"
