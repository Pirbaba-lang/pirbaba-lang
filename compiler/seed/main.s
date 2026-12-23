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
# CL53 package-private fields: priv_pkg/package_gopon/প্যাকেজ_গোপন
# (kw138), package identity from splice resolution (entry/local,
# std, vendor/<name>); consumer access is die_priv_pkg trilingual.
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
    # CL52: entry file cap 8000000, named diagnostic (was an
    # unbounded read into a 3MiB srcbuf: silent corruption)
    mov $5,%rax; mov %r12,%rdi; lea statbuf(%rip),%rsi; xor %rdx,%rdx; syscall
    test %rax,%rax; jnz 3f
    lea statbuf(%rip),%rax; cmpq $8000000,48(%rax); jbe 3f
    mov 48(%rax),%rax; mov %rax,mod_err_size(%rip); jmp entry_too_big
3:  lea srcbuf(%rip),%r13; xor %r14,%r14
1:  mov $0,%rax; mov %r12,%rdi; lea (%r13,%r14),%rsi; mov $65536,%rdx; syscall
    test %rax,%rax; js die; jz 2f; add %rax,%r14
    cmp $8000000,%r14; jbe 1b
    mov %r14,mod_err_size(%rip)
entry_too_big:
    movq $2,mod_err_kind(%rip); movq $8000000,mod_err_limit(%rip)
    mov inpath(%rip),%rax; mov %rax,mod_err_path(%rip)
    xor %rcx,%rcx
4:  cmpb $0,(%rax,%rcx); je 5f; inc %rcx; jmp 4b
5:  mov %rcx,mod_err_pathlen(%rip)
    lea srcbuf(%rip),%rdi; xor %rsi,%rsi; call mod_die_sized
2:  mov %r14,srclen(%rip); lea srcbuf(%rip),%rax; mov %rax,srcbase(%rip); mov %rax,pos(%rip); add %r14,%rax; mov %rax,endp(%rip)
    call mod_expand_main
    call panic_scan
    movq $1,outfd(%rip)
    cmpq $0,outpath(%rip); je 3f
    mov outpath(%rip),%rdi; mov $2,%rax; mov $577,%rsi; mov $420,%rdx; syscall
    test %rax,%rax; js die; mov %rax,outfd(%rip)
3:  call scan_extern; test %rax,%rax; jnz 31f
    lea s_header(%rip),%rsi; call emits; jmp 32f
31: lea s_header_ffi(%rip),%rsi; call emits
32:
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
die_overload:
    lea m_ovl_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_ovl_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_ovl_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
die_type:
    lea m_typ_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_typ_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_typ_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
die_infer:
    lea m_infer_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_infer_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_infer_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
die_cl5:
    lea m_cl5_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_cl5_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_cl5_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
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
die_implcap:
    lea m_implcap_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_implcap_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_implcap_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
die_arrbig:
    lea m_arrbig_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_arrbig_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_arrbig_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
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
die_priv_pkg:
    lea m_priv_pkg_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_priv_pkg_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_priv_pkg_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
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
die_logic:
    lea m_logic_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_logic_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_logic_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
die_fields:
    lea m_fields_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_fields_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_fields_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
die_limit:
    lea m_limit_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_limit_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_limit_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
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
    # R9: original file:line:col via segment table when pos is in
    # expbuf (pre-pp) or ppbuf (post-pp); else expanded line:col.
    movq $-1,diag_fid(%rip); movq $0,diag_segstart(%rip)
    mov $1,%rbx; mov $1,%r12
    mov pos(%rip),%rax
    lea expbuf(%rip),%rcx; cmp %rcx,%rax; jb diag_ppbuf_check
    lea 16000000(%rcx),%rdx; cmp %rdx,%rax; jae diag_ppbuf_check
    sub %rcx,%rax; jmp diag_seg_lookup
diag_ppbuf_check:
    lea ppbuf(%rip),%rcx; cmp %rcx,%rax; jb diag_line_calc
    lea 16000000(%rcx),%rdx; cmp %rdx,%rax; jae diag_line_calc
    sub %rcx,%rax
diag_seg_lookup:
    xor %rcx,%rcx
1:  cmp seg_count(%rip),%rcx; jae diag_line_calc
    lea seg_tab(%rip),%rdx; mov %rcx,%r8; imul $24,%r8; add %r8,%rdx
    cmp %rax,(%rdx); ja 2f
    cmp %rax,8(%rdx); jbe 2f
    mov 16(%rdx),%r8; mov %r8,diag_fid(%rip)
    mov (%rdx),%r8; mov %r8,diag_segstart(%rip)
    lea seg_line_tab(%rip),%rdx; mov %rcx,%r8; shl $4,%r8; add %r8,%rdx
    mov (%rdx),%rbx; mov 8(%rdx),%r12
    jmp diag_line_calc
2:  inc %rcx; jmp 1b
diag_line_calc:
    # RT4: position inside a generated decl maps to the real fn
    # line:col; snippet suppressed for mapped positions.
    movq $0,diag_declmapped(%rip)
    cmpq $0,diag_fid(%rip); jl diag_line_scan
    mov pos(%rip),%rax
    lea ppbuf(%rip),%rcx; cmp %rcx,%rax; jb diag_line_scan
    lea 4000000(%rcx),%rdx; cmp %rdx,%rax; jae diag_line_scan
    sub %rcx,%rax
    xor %rcx,%rcx
1:  cmp pp_declmap_n(%rip),%rcx; jae diag_line_scan
    lea pp_region+3786752(%rip),%rdx; mov %rcx,%r8; shl $5,%r8; add %r8,%rdx
    cmp %rax,(%rdx); ja 2f
    cmp %rax,8(%rdx); jbe 2f
    mov 16(%rdx),%rbx; mov 24(%rdx),%r12
    movq $1,diag_declmapped(%rip)
    jmp diag_print_path
2:  inc %rcx; jmp 1b
diag_line_scan:
    mov srcbase(%rip),%rsi
    cmpq $0,diag_fid(%rip); jl 1f
    mov pos(%rip),%rax
    lea expbuf(%rip),%rcx; cmp %rcx,%rax; jb 11f
    lea 16000000(%rcx),%rdx; cmp %rdx,%rax; jae 11f
    lea expbuf(%rip),%rsi; add diag_segstart(%rip),%rsi; jmp 1f
11: lea ppbuf(%rip),%rsi; add diag_segstart(%rip),%rsi
1:  mov pos(%rip),%rcx
2:  cmp %rcx,%rsi; jae 4f; movzbq (%rsi),%rax
    cmp $10,%rax; jne 3f; inc %rbx; mov $1,%r12; inc %rsi; jmp 2b
3:  mov %rax,%rdx; and $192,%rdx; cmp $128,%rdx; je 31f; inc %r12
31: inc %rsi; jmp 2b
4:  cmpq $0,diag_fid(%rip); jl diag_print_line
diag_print_path:
    cmpq $256,diag_fid(%rip); jae diag_print_line
    lea file_path_tab(%rip),%rax; mov diag_fid(%rip),%rcx; shl $4,%rcx; add %rcx,%rax
    cmpq $0,8(%rax); je diag_print_line
    lea file_path_arena(%rip),%rsi; add (%rax),%rsi
    mov 8(%rax),%rdx; mov $1,%rax; mov $2,%rdi; syscall
    lea s_colon2(%rip),%rsi; call wr2
diag_print_line:
    mov %rbx,%rax; call wr2num; lea s_colon2(%rip),%rsi; call wr2
    mov %r12,%rax; call wr2num
    # snippet + caret
    cmpq $0,diag_declmapped(%rip); jne diag_nl
    cmpq $0,diag_fid(%rip); jl diag_nl
    mov pos(%rip),%r13
    lea expbuf(%rip),%rcx; cmp %rcx,%r13; jb 51f
    lea 16000000(%rcx),%rdx; cmp %rdx,%r13; jae 51f
    lea expbuf(%rip),%r14; add diag_segstart(%rip),%r14; jmp 52f
51: lea ppbuf(%rip),%r14; add diag_segstart(%rip),%r14
52: mov %r13,%r15
53: cmp %r14,%r15; jbe 54f
    cmpb $10,-1(%r15); je 54f
    dec %r15; jmp 53b
54: mov %r13,%rbx
55: cmpb $10,(%rbx); je 56f
    cmpb $0,(%rbx); je 56f
    inc %rbx; jmp 55b
56: mov %rbx,%rax; sub %r15,%rax
    cmp $0,%rax; je diag_nl
    cmp $240,%rax; ja diag_nl
    lea s_nl(%rip),%rsi; call wr2
    lea diag_two_spaces(%rip),%rsi; call wr2
    mov %r15,%rsi; mov %rbx,%rdx; sub %r15,%rdx
    mov $1,%rax; mov $2,%rdi; syscall
    lea s_nl(%rip),%rsi; call wr2
    lea diag_two_spaces(%rip),%rsi; call wr2
57: cmp %r13,%r15; jae 59f
    movzbq (%r15),%rax
    cmp $9,%rax; je 58f
    mov %rax,%rdx; and $192,%rdx; cmp $128,%rdx; je 581f
    lea diag_space(%rip),%rsi; call wr2; jmp 581f
58: lea diag_tab(%rip),%rsi; call wr2
581: inc %r15; jmp 57b
59: lea diag_caret(%rip),%rsi; call wr2
diag_nl:
    lea s_nl(%rip),%rsi; call wr2
    lea s_en(%rip),%rsi; call wr2; mov err_en(%rip),%rsi; call wr2; lea s_nl(%rip),%rsi; call wr2
    lea s_bn(%rip),%rsi; call wr2; mov err_bn(%rip),%rsi; call wr2; lea s_nl(%rip),%rsi; call wr2
    lea s_bl(%rip),%rsi; call wr2; mov err_bl(%rip),%rsi; call wr2; lea s_nl(%rip),%rsi; call wr2
    mov $60,%rax; mov $1,%rdi; syscall


# R35: scan_extern -> rax 1 if expanded source has a top-level
# extern/bahir/BN "C" item (mirrors stage1 cli_has_extern):
# such programs link libc, so the header must not overwrite FS
# (libc TLS) with the Pirbaba TLS block; workers then spawn as
# real pthreads (std/thread host path) instead of clone+SETTLS
# pointing FS at the control block. Strings/comments/nesting
# do not trigger it.
scan_extern:
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov srcbase(%rip),%rbx; mov endp(%rip),%r12; xor %r13,%r13
se_loop:
    cmp %r12,%rbx; jae se_no
    movzbq (%rbx),%rax
    cmp $47,%rax; jne se_ncomment
    lea 1(%rbx),%rcx; cmp %r12,%rcx; jae se_adv
    cmpb $47,(%rcx); jne se_adv
se_comment:
    cmp %r12,%rbx; jae se_no
    cmpb $10,(%rbx); je se_loop
    inc %rbx; jmp se_comment
se_ncomment:
    cmp $34,%rax; jne se_nstring
    inc %rbx
se_string:
    cmp %r12,%rbx; jae se_no
    movzbq (%rbx),%rax; inc %rbx
    cmp $92,%rax; jne se_str2
    inc %rbx; jmp se_string
se_str2:
    cmp $34,%rax; jne se_string
    jmp se_loop
se_nstring:
    cmp $123,%rax; jne se_nopen
    inc %r13; jmp se_adv
se_nopen:
    cmp $125,%rax; jne se_nclose
    dec %r13; jmp se_adv
se_nclose:
    call se_isid; test %rax,%rax; jz se_adv
    mov %rbx,%r14
se_ident:
    cmp %r12,%rbx; jae se_iddone
    movzbq (%rbx),%rax; mov %rax,%rcx; call se_isid; test %rax,%rax; jnz se_idadv
    cmp $48,%rcx; jb se_iddone
    cmp $57,%rcx; ja se_iddone
se_idadv:
    inc %rbx; jmp se_ident
se_iddone:
    test %r13,%r13; jnz se_loop
    mov %rbx,%r15; sub %r14,%r15
    lea se_kw_extern(%rip),%rsi; mov $6,%rdx; call se_eq; test %rax,%rax; jnz se_checkc
    lea se_kw_bahir(%rip),%rsi; mov $5,%rdx; call se_eq; test %rax,%rax; jnz se_checkc
    lea se_kw_bn(%rip),%rsi; mov $15,%rdx; call se_eq; test %rax,%rax; jz se_loop
se_checkc:
    cmp %r12,%rbx; jae se_no
    movzbq (%rbx),%rax
    cmp $32,%rax; je se_ws
    cmp $9,%rax; je se_ws
    cmp $10,%rax; je se_ws
    cmp $13,%rax; je se_ws
    jmp se_cq
se_ws:
    inc %rbx; jmp se_checkc
se_cq:
    cmp $34,%rax; jne se_loop
    lea 2(%rbx),%rcx; cmp %r12,%rcx; jae se_no
    cmpb $67,1(%rbx); jne se_loop
    cmpb $34,2(%rbx); jne se_loop
    mov $1,%rax; jmp se_ret
se_adv:
    inc %rbx; jmp se_loop
se_no:
    xor %eax,%eax
se_ret:
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx; ret
se_isid: # rax byte -> rax 1 if [A-Za-z_] or >=128 (clobbers rcx)
    cmp $128,%rax; jae se_id1
    cmp $95,%rax; je se_id1
    cmp $65,%rax; jb se_id0
    cmp $90,%rax; jbe se_id1
    cmp $97,%rax; jb se_id0
    cmp $122,%rax; ja se_id0
se_id1:
    mov $1,%rax; ret
se_id0:
    xor %eax,%eax; ret
se_eq: # r14 ptr, r15 len, rsi bytes, rdx len -> rax 1/0
    cmp %rdx,%r15; jne se_eq0
    xor %rcx,%rcx
se_eqloop:
    cmp %rdx,%rcx; jae se_eq1
    movzbq (%r14,%rcx),%rax; cmp %al,(%rsi,%rcx); jne se_eq0
    inc %rcx; jmp se_eqloop
se_eq1:
    mov $1,%rax; ret
se_eq0:
    xor %eax,%eax; ret
    .section .rodata
se_kw_extern: .ascii "extern"
se_kw_bahir: .ascii "bahir"
se_kw_bn: .byte 224,166,172,224,166,190,224,166,185,224,166,191,224,166,176
    .text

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
