# Pirbaba stage0 compiler, hand-written x86-64 assembly, syscalls only, no libc.
# Step39 generic methods/associated types/supertraits/enum impls: template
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
# Step37 CFG borrow/move: snapshot/join of per-var state (moved, shared
# count, mut flag, up to 4 holder targets, partial field-moved mask) at
# if/match/while joins; loop-carried moved check incl. continue states,
# break states join loop exit; block-exit holder release; dangling
# borrow by block depth; partial field moves; call-arg holder pinning;
# &mut call-return transfer; parenthesized Future/fn/Task arg moves.
# Checker-only, no new syntax/diagnostics (borrow/move kinds reused).
# Step36 Drop/FeleDao/ফেলেদাও: compiler-known traits 0/1/2 pre-registered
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
# Step35 private fields: priv/gopon/গোপন (kw73) struct fields,
# file-origin seal via splice segment table (origin_at pos), std
# owner fields priv + constructors; forge literal/read/write/borrow
# from another file is die_priv trilingual. Inline/generic re-parse
# checks callee file; closure/trait-default arena inherits origin.
# Step32 break/continue (break/thamo/থামো, continue/choluk/চলুক,
# kw71/72) in main language: innermost-loop globals loop_id/rotate/
# defer_base/cont_used saved+restored by do_while, inline expansion
# and parse_fn; break/continue emit defers downto loop_defer_base
# (exited scopes run theirs, outer defers do not), rotated continue
# jumps .Lcont before the trailing condition, outside-loop is
# die_loop (trilingual). scan_has_breakcont kills trip-count proof.
# Step29 closures+async: fn/Future/Task fat values (kind 23/24/25,
# %rax=code/control %rdx=env/state), capture-by-copy heap envs and
# async futures over a header bump allocator (brk arena, futex-PI
# lock). Step42: stackless poll/waker executor, heap state
# machines, spawn_task enqueues a task (no thread). Closure bodies
# queue as synthesized source parsed after the program.
# Step25 dyn trait objects (&dyn/&mut dyn, dyn/choloman/চলমান, vtable
# dispatch), generic collections support, type_words/ref_addr/cast builtins.
# Step22 traits/impl/methods/bounds/Self both compilers (static dispatch).
# Step21 hot-path specialization inside inline-marked expansions
# (hot_depth>0, fn entry elig=2): inline param intervals from args,
# interval-proven comparison folding (bounds hoisting), div/mod-by-
# const result intervals, x % var power-of-two fast path (and-mask,
# guarded idiv fallback, traps preserved). Mirrors stage1.
# Step47 FFI: extern/bahir/বাহির "C" { fn name(...) -> T; } imports
# (unsafe to call, SysV thunk fn_<hash> -> raw C symbol) and
# [pub] extern "C" fn name(...) { } exports (.globl raw symbol thunk ->
# fn_<hash>). Scalar/bool/f64/f32/narrow ints, *const/*mut T, &T/&mut T
# and &str (ptr+len two regs, C struct pirbaba_str) args/returns; f64/f32
# cross in xmm regs via the thunk. No struct-by-value/varargs/other ABI.
# Usage: pirbabac input.prr [output.s]   (default output: stdout)
# Trilingual 1:1:1 keywords EN/Bangla/Banglish. Emits AT&T asm; assemble+link with as/ld.
# Types (kind,aux): 1 i64 2 bool 3 array 4 &i64 5 &mut i64 6 struct 7 enum
# 8 &str 9 Option 10 Result 11 &struct 12 &mut struct 13 type-param(aux=idx)
# 16/17 &param/&mut param 18/19/20 Self/&Self/&mut Self 21 &dyn 22 &mut dyn
# 26 &bool 27 &mut bool (step33). 28 f64 29 &f64 30 &mut f64 (step38,
# bits in GPR, xmm transient, compile-time literal bits movabs).
# 31/32 &enum/&mut enum 33 projection 34/35 &/&mut projection.
# 36 *const T 37 *mut T (step41, const/sthir/স্থির kw79; aux=interned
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
    mov 16(%rsp),%rdi; mov %rdi,inpath(%rip)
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
    mov (%rsp),%rax; cmp $3,%rax; jl 3f
    mov 24(%rsp),%rdi; mov $2,%rax; mov $577,%rsi; mov $420,%rdx; syscall
    test %rax,%rax; js die; mov %rax,outfd(%rip)
3:  lea s_header(%rip),%rsi; call emits
    lea s_panic_runtime(%rip),%rsi; call emits
    call parse_program
    call tr_check_supertraits
    call gen_process
    call tr_emit_vtables
    call emit_drop_thunks
    call flush
    mov $60,%rax; xor %rdi,%rdi; syscall
die:
    lea m_syn_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_syn_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_syn_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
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

# ---- output ----
flush:
    mov outpos(%rip),%rdx; test %rdx,%rdx; jz 1f
    mov $1,%rax; mov outfd(%rip),%rdi; lea outbuf(%rip),%rsi; syscall
    movq $0,outpos(%rip); incq flushctr(%rip)
1:  ret
emit: # rsi=ptr rdx=len
    push %rbx; push %r12; push %r13
    mov %rsi,%r12; mov %rdx,%r13
    mov outpos(%rip),%rbx
    lea outbuf(%rip),%rdi; add %rbx,%rdi
    mov %rdx,%rcx; cld; rep movsb
    mov %r12,%rsi
    add %r13,%rbx; mov %rbx,outpos(%rip)
    cmp $900000,%rbx; jb 3f; call flush
3:  pop %r13; pop %r12; pop %rbx; ret
emits: # rsi=cstr
    xor %rdx,%rdx
1:  cmpb $0,(%rsi,%rdx); je emit; inc %rdx; jmp 1b
emitnum: # rax unsigned
    push %rbx; sub $32,%rsp; lea 32(%rsp),%rbx; mov $10,%rcx
1:  xor %rdx,%rdx; div %rcx; add $48,%dl; dec %rbx; mov %dl,(%rbx); test %rax,%rax; jnz 1b
    mov %rbx,%rsi; lea 32(%rsp),%rdx; sub %rbx,%rdx; call emit
    add $32,%rsp; pop %rbx; ret
emitlabel: # rax=id, prefix in rsi cstr e.g. ".L"
    push %rax; call emits; pop %rax; jmp emitnum

# ---- lexer helpers ----
skip:
    mov pos(%rip),%rax; mov endp(%rip),%rcx
1:  cmp %rcx,%rax; jae 9f; movzbq (%rax),%rdx
    cmp $32,%rdx; je 8f; cmp $9,%rdx; je 8f; cmp $10,%rdx; je 8f; cmp $13,%rdx; je 8f
    cmp $47,%rdx; jne 9f; cmp %rcx,%rax; jae 9f; cmpb $47,1(%rax); jne 9f
2:  cmp %rcx,%rax; jae 9f; cmpb $10,(%rax); je 1b; inc %rax; jmp 2b
8:  inc %rax; jmp 1b
9:  mov %rax,pos(%rip); ret
peekc: # -> rax char or 0
    call skip; mov pos(%rip),%rax; cmp endp(%rip),%rax; jae 1f; movzbq (%rax),%rax; ret
1:  xor %eax,%eax; ret
isident: # r8b -> carry if ident char
    cmp $128,%r8b; jae 1f; cmp $95,%r8b; je 1f
    cmp $48,%r8b; jb 2f; cmp $57,%r8b; jbe 1f
    cmp $65,%r8b; jb 2f; cmp $90,%r8b; jbe 1f
    cmp $97,%r8b; jb 2f; cmp $122,%r8b; jbe 1f
2:  clc; ret
1:  stc; ret
peekident: # -> rax ptr, rdx len (0 if none), does not consume
    call skip; mov pos(%rip),%rax; xor %rdx,%rdx; mov endp(%rip),%rcx
1:  lea (%rax,%rdx),%rsi; cmp %rcx,%rsi; jae 2f; movzbq (%rsi),%r8
    cmp $97,%r8; jb 3f; cmp $122,%r8; jbe 4f
3:  cmp $65,%r8; jb 5f; cmp $90,%r8; jbe 4f
5:  cmp $48,%r8; jb 6f; cmp $57,%r8; jbe 4f
6:  cmp $95,%r8; je 4f; cmp $128,%r8; jae 4f; jmp 2f
4:  inc %rdx; jmp 1b
2:  ret
kwid: # rax ptr rdx len -> rax id or 0
    push %rbx; push %r12; push %r13; push %r14
    mov %rax,%r12; mov %rdx,%r13; lea kwtab(%rip),%rbx
1:  lea kwtab_end(%rip),%rax; cmp %rax,%rbx; jae 9f
    cmp 8(%rbx),%r13; jne 8f; mov (%rbx),%rsi
    test %r13,%r13; jz 7f
    mov (%r12),%al; cmp %al,(%rsi); jne 8f; xor %rcx,%rcx
2:  cmp %r13,%rcx; jae 7f; mov (%r12,%rcx),%al; cmp %al,(%rsi,%rcx); jne 8f; inc %rcx; jmp 2b
7:  mov 16(%rbx),%rax; jmp 10f
8:  add $24,%rbx; jmp 1b
9:  xor %eax,%eax
10: pop %r14; pop %r13; pop %r12; pop %rbx; ret
acceptkw: # rdi=id -> rax 1 consumed / 0
    push %rbx; mov %rdi,%rbx; call peekident; test %rdx,%rdx; jz 9f
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    cmp %rbx,%rax; jne 9f; add %rdx,pos(%rip); mov $1,%rax; pop %rbx; ret
9:  xor %eax,%eax; pop %rbx; ret
expectc: # dil char
    push %rbx; mov %rdi,%rbx; call peekc; cmp %rbx,%rax; jne die; incq pos(%rip); pop %rbx; ret
acceptc: # dil -> rax
    push %rbx; mov %rdi,%rbx; call peekc; cmp %rbx,%rax; jne 9f
    incq pos(%rip); mov $1,%rax; pop %rbx; ret
9:  xor %eax,%eax; pop %rbx; ret
hashname: # rax ptr rdx len -> rax fnv1a
    push %rbx; push %r12; mov %rax,%r12; mov %rdx,%rbx
    movabs $1469598103934665603,%rax; movabs $1099511628211,%rcx; xor %rsi,%rsi
1:  cmp %rbx,%rsi; jae 2f; movzbq (%r12,%rsi),%rdx; xor %rdx,%rax; imul %rcx,%rax; inc %rsi; jmp 1b
2:  pop %r12; pop %rbx; ret
emitfnlabel: # rax ptr rdx len ; main aliases -> main, else fn_<hash>
    push %rax; push %rdx; call kwid; cmp $10,%rax; pop %rdx; pop %rax; je 1f
    push %rax; push %rdx; lea s_fn(%rip),%rsi; call emits; pop %rdx; pop %rax
    call hashname; jmp emitnum
1:  lea s_main(%rip),%rsi; jmp emits

# ---- step19 mod/use imports ----
# Directive at brace depth 0: kw35 mod/module/মডিউল or kw36
# use/byabohar/ব্যবহার, then path (:: path)* ; -- file text spliced at
# top level into expbuf before parsing, each file once (dedup by
# st_dev+st_ino, so repeats/cycles splice once). Search order:
# <dir>/<path>.prr, <dir>/std/<name>.prr, std/<name>.prr (cwd),
# <dir>/../std/<name>.prr, then vendor/<name>/src/lib.prr and
# vendor/<name>/lib.prr (step43 fetched deps; <dir>, cwd, <dir>/../../); <path> is the :: path as directories,
# <name> its last segment, <dir> the importing file's directory.
mod_die_syntax: # rdi buf rsi off
    lea m_syn_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_syn_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_syn_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp mod_die_go
mod_die_notfound:
    lea m_mod_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_mod_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_mod_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp mod_die_go
mod_die_large:
    lea m_big_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_big_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_big_bl(%rip),%rax; mov %rax,err_bl(%rip)
mod_die_go:
    mov %rdi,srcbase(%rip); lea (%rdi,%rsi),%rax; mov %rax,pos(%rip); jmp diag
origin_at: # rdi ptr -> rax file id owning that source position, -1 none
    lea genbuf(%rip),%rax; cmp %rax,%rdi; jb 1f
    lea 2097152(%rax),%rax; cmp %rax,%rdi; jae 1f
    lea genbuf(%rip),%rax; sub %rax,%rdi
    mov $-1,%rax; xor %rcx,%rcx
2:  cmp gen_org_count(%rip),%rcx; jae 9f
    lea gen_org_tab(%rip),%rdx; mov %rcx,%r8; shl $4,%r8; add %r8,%rdx
    cmp %rdi,(%rdx); ja 9f
    mov 8(%rdx),%rax; inc %rcx; jmp 2b
1:  lea tr_arena(%rip),%rax; cmp %rax,%rdi; jb 3f
    lea 500000(%rax),%rax; cmp %rax,%rdi; jae 3f
    mov arena_origin(%rip),%rax; dec %rax; ret
3:  lea ppbuf(%rip),%rax; sub %rax,%rdi
    xor %rcx,%rcx
4:  cmp seg_count(%rip),%rcx; jae 8f
    lea seg_tab(%rip),%rdx; mov %rcx,%r8; imul $24,%r8; add %r8,%rdx
    cmp %rdi,(%rdx); ja 5f
    cmp %rdi,8(%rdx); jbe 5f
    mov 16(%rdx),%rax; ret
5:  inc %rcx; jmp 4b
8:  mov $-1,%rax
9:  ret
mod_copy: # rdi buf rsi start rdx end -> append to expbuf (char lits
# rewritten to char_of(cp) so textual scanners stay safe)
    push %rbp; mov %rsp,%rbp; sub $80,%rsp; push %rbx; push %r12
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rdx,%rcx; sub %rsi,%rcx
    mov explen(%rip),%rax; lea (%rax,%rcx,2),%rax; add $64,%rax
    cmp $4000000,%rax; ja mod_die_large
    test %rcx,%rcx; jz 99f
    cmpq $8192,seg_count(%rip); jae mod_die_large
    lea seg_tab(%rip),%r8; mov seg_count(%rip),%r9; imul $24,%r9; add %r9,%r8
    mov %r8,-32(%rbp)
    mov explen(%rip),%r9; mov %r9,(%r8)
    mov cur_file(%rip),%r9; mov %r9,16(%r8); incq seg_count(%rip)
    mov -16(%rbp),%rax; mov %rax,-40(%rbp) # i
    movq $0,-48(%rbp) # state
1:  mov -40(%rbp),%rax; cmp -24(%rbp),%rax; jae 9f
    mov -8(%rbp),%rcx; movzbq (%rcx,%rax),%rcx
    cmpq $1,-48(%rbp); je 2f
    cmpq $2,-48(%rbp); je 3f
    cmp $34,%rcx; je 21f
    cmp $47,%rcx; je 31f
    cmp $39,%rcx; je 4f
    jmp 8f
21: movq $1,-48(%rbp); jmp 8f
2:  cmp $92,%rcx; je 22f
    cmp $34,%rcx; jne 8f; movq $0,-48(%rbp); jmp 8f
22: # copy escape pair
    call mc_putc; incq -40(%rbp)
    mov -40(%rbp),%rax; cmp -24(%rbp),%rax; jae 9f
    mov -8(%rbp),%rcx; movzbq (%rcx,%rax),%rcx
    jmp 8f
31: mov -40(%rbp),%rax; inc %rax; cmp -24(%rbp),%rax; jae 32f
    mov -8(%rbp),%rcx; cmpb $47,(%rcx,%rax); jne 32f
    movq $2,-48(%rbp)
32: mov -40(%rbp),%rax; mov -8(%rbp),%rcx; movzbq (%rcx,%rax),%rcx
    jmp 8f
3:  cmp $10,%rcx; jne 8f; movq $0,-48(%rbp); jmp 8f
4:  mov -8(%rbp),%rdi; add -40(%rbp),%rdi
    mov -8(%rbp),%rsi; add -24(%rbp),%rsi
    call s46_scan_char; cmp $0,%rax; jge 40f
    mov -40(%rbp),%rax; mov -8(%rbp),%rcx; movzbq (%rcx,%rax),%rcx
    jmp 8f
40:
    mov %rax,-56(%rbp); mov %rdx,-64(%rbp)
    lea s46s_char_of(%rip),%rbx
41: movzbq (%rbx),%rcx; test %rcx,%rcx; jz 42f
    push %rbx; call mc_putc; pop %rbx; inc %rbx; jmp 41b
42: mov -56(%rbp),%rax; xor %r12,%r12
    test %rax,%rax; jnz 43f; push $48; inc %r12; jmp 45f
43: test %rax,%rax; jz 45f
    xor %rdx,%rdx; mov $10,%rcx; div %rcx
    add $48,%rdx; push %rdx; inc %r12; jmp 43b
45: test %r12,%r12; jz 46f
    pop %rcx; push %r12; call mc_putc; pop %r12; dec %r12; jmp 45b
46: mov $41,%rcx; call mc_putc
    mov -64(%rbp),%rax; add %rax,-40(%rbp); jmp 1b
8:  call mc_putc; incq -40(%rbp); jmp 1b
9:  mov -32(%rbp),%rax; mov explen(%rip),%rcx; mov %rcx,8(%rax)
99: pop %r12; pop %rbx; leave; ret
mc_putc: # rcx byte -> expbuf[explen++]
    lea expbuf(%rip),%rax; add explen(%rip),%rax
    mov %cl,(%rax); incq explen(%rip); ret
mod_putn: # rdi dst rsi n rdx src rcx len -> rax n+len or -1 (cap 4000)
    cmp $0,%rsi; jl 9f
    lea (%rsi,%rcx),%rax; cmp $4000,%rax; ja 9f
    push %rax; lea (%rdi,%rsi),%rdi; mov %rdx,%rsi; cld; rep movsb; pop %rax; ret
9:  mov $-1,%rax; ret
mod_puts: # rdi dst rsi n rdx cstr -> rax
    xor %rcx,%rcx
1:  cmpb $0,(%rdx,%rcx); je mod_putn; inc %rcx; jmp 1b
mod_skip: # rdi buf rsi len rdx i -> rax i past ws/comments
    mov %rdx,%rax
1:  cmp %rsi,%rax; jae 9f; movzbq (%rdi,%rax),%rcx
    cmp $32,%rcx; je 8f; cmp $9,%rcx; je 8f; cmp $10,%rcx; je 8f; cmp $13,%rcx; je 8f
    cmp $47,%rcx; jne 9f
    lea 1(%rax),%r8; cmp %rsi,%r8; jae 9f; cmpb $47,(%rdi,%r8); jne 9f
2:  cmp %rsi,%rax; jae 9f; cmpb $10,(%rdi,%rax); je 1b; inc %rax; jmp 2b
8:  inc %rax; jmp 1b
9:  ret
mod_expand_main:
    mov inpath(%rip),%rdi; mov $4,%rax; lea statbuf(%rip),%rsi; xor %rdx,%rdx; syscall
    test %rax,%rax; jnz 1f
    lea statbuf(%rip),%rax; mov (%rax),%rcx; lea dedup_pairs(%rip),%rdx; mov %rcx,(%rdx)
    mov 8(%rax),%rcx; mov %rcx,8(%rdx); movq $1,dedup_count(%rip)
1:  mov inpath(%rip),%rax; xor %rcx,%rcx; xor %r9,%r9
2:  cmpb $0,(%rax,%rcx); je 3f
    cmpb $47,(%rax,%rcx); jne 21f; lea 1(%rcx),%r9
21: inc %rcx; jmp 2b
3:  lea srcbuf(%rip),%rdi; mov srclen(%rip),%rsi; mov inpath(%rip),%rdx
    mov %r9,%rcx; xor %r8,%r8; xor %r9,%r9; call mod_expand
    call pp_run
    lea ppbuf(%rip),%rax; mov %rax,srcbase(%rip); mov %rax,pos(%rip)
    add explen(%rip),%rax; mov %rax,endp(%rip); ret
mod_expand: # rdi buf rsi len rdx dir rcx dirlen r8 depth r9 fileid
    push %rbp; mov %rsp,%rbp; sub $192,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp); mov %r8,-40(%rbp)
    mov cur_file(%rip),%rax; mov %rax,-104(%rbp); mov %r9,cur_file(%rip)
    movq $0,-48(%rbp); movq $0,-56(%rbp); movq $0,-64(%rbp)
    cmp $16,%r8; jbe mod_exp_loop
    mov -8(%rbp),%rdi; xor %rsi,%rsi; call mod_die_large
mod_exp_loop:
    mov -48(%rbp),%rax; cmp -16(%rbp),%rax; jae mod_exp_done
    mov -8(%rbp),%rdi; movzbq (%rdi,%rax),%rcx
    cmp $34,%rcx; je mod_exp_string
    cmp $47,%rcx; je mod_exp_comment
    cmp $123,%rcx; je mod_exp_open
    cmp $125,%rcx; je mod_exp_close
    mov %cl,%r8b; call isident; jc mod_exp_ident
    incq -48(%rbp); jmp mod_exp_loop
mod_exp_string:
    incq -48(%rbp)
1:  mov -48(%rbp),%rax; cmp -16(%rbp),%rax; jae mod_exp_loop
    mov -8(%rbp),%rdi; movzbq (%rdi,%rax),%rcx; incq -48(%rbp)
    cmp $92,%rcx; jne 2f; incq -48(%rbp); jmp 1b
2:  cmp $34,%rcx; jne 1b; jmp mod_exp_loop
mod_exp_comment:
    mov -48(%rbp),%rax; lea 1(%rax),%rcx; cmp -16(%rbp),%rcx; jae mod_exp_next
    mov -8(%rbp),%rdi; cmpb $47,(%rdi,%rcx); jne mod_exp_next
1:  mov -48(%rbp),%rax; cmp -16(%rbp),%rax; jae mod_exp_loop
    mov -8(%rbp),%rdi; cmpb $10,(%rdi,%rax); je mod_exp_loop
    incq -48(%rbp); jmp 1b
mod_exp_open:
    incq -64(%rbp); jmp mod_exp_next
mod_exp_close:
    decq -64(%rbp)
mod_exp_next:
    incq -48(%rbp); jmp mod_exp_loop
mod_exp_ident:
    mov -48(%rbp),%rax; mov %rax,-72(%rbp)
1:  mov -48(%rbp),%rax; cmp -16(%rbp),%rax; jae 2f
    mov -8(%rbp),%rdi; mov (%rdi,%rax),%r8b; call isident; jnc 2f
    incq -48(%rbp); jmp 1b
2:  cmpq $0,-64(%rbp); jne mod_exp_loop
    mov -8(%rbp),%rax; add -72(%rbp),%rax
    mov -48(%rbp),%rdx; sub -72(%rbp),%rdx; call kwid
    cmp $35,%rax; je mod_exp_directive
    cmp $36,%rax; je mod_exp_directive
    jmp mod_exp_loop
mod_exp_directive:
    mov -8(%rbp),%rdi; mov -56(%rbp),%rsi; mov -72(%rbp),%rdx; call mod_copy
    mov -40(%rbp),%rax; shl $13,%rax; lea pathbufs(%rip),%rcx; add %rcx,%rax
    mov %rax,-88(%rbp); movq $0,-80(%rbp)
    movq $0,-112(%rbp); movq $0,-152(%rbp)
mod_exp_seg:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -48(%rbp),%rdx; call mod_skip
    mov %rax,-48(%rbp); mov %rax,-96(%rbp)
    cmpq $0,-112(%rbp); je mod_exp_seg_scan
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -96(%rbp),%rdx
    call pp_ident_end; mov %rax,-160(%rbp)
    mov -8(%rbp),%rdi; mov -96(%rbp),%rsi
    mov -160(%rbp),%rdx; sub -96(%rbp),%rdx; PPKW3 as
    test %rax,%rax; jz mod_exp_seg_scan
    mov -160(%rbp),%rax; mov %rax,-48(%rbp); jmp mod_exp_alias
mod_exp_seg_scan:
1:  mov -48(%rbp),%rax; cmp -16(%rbp),%rax; jae 2f
    mov -8(%rbp),%rdi; mov (%rdi,%rax),%r8b; call isident; jnc 2f
    incq -48(%rbp); jmp 1b
2:  mov -48(%rbp),%rax; cmp -96(%rbp),%rax; je mod_exp_synerr
    mov -8(%rbp),%rdi; add -96(%rbp),%rdi; movzbq (%rdi),%rcx
    cmp $48,%rcx; jb 3f; cmp $57,%rcx; jbe mod_exp_synerr
3:  mov -8(%rbp),%rax; add -96(%rbp),%rax
    mov -48(%rbp),%rdx; sub -96(%rbp),%rdx; call kwid
    cmp $35,%rax; je mod_exp_synerr; cmp $36,%rax; je mod_exp_synerr
    cmpq $0,-80(%rbp); je 4f
    mov -88(%rbp),%rdi; mov -80(%rbp),%rsi; lea s_slash(%rip),%rdx; call mod_puts
    mov %rax,-80(%rbp)
4:  mov -88(%rbp),%rdi; mov -80(%rbp),%rsi
    mov -8(%rbp),%rdx; add -96(%rbp),%rdx
    mov -48(%rbp),%rcx; sub -96(%rbp),%rcx; call mod_putn
    mov %rax,-80(%rbp); cmp $0,%rax; jl mod_exp_bigerr
    incq -112(%rbp)
    mov -96(%rbp),%rax; mov %rax,-120(%rbp)
    mov -48(%rbp),%rax; sub -96(%rbp),%rax; mov %rax,-128(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -48(%rbp),%rdx; call mod_skip
    mov %rax,-48(%rbp); cmp -16(%rbp),%rax; jae mod_exp_synerr
    mov -8(%rbp),%rdi; movzbq (%rdi,%rax),%rcx
    cmp $59,%rcx; je mod_exp_splice
    cmp $58,%rcx; jne mod_exp_maybe_as
    lea 1(%rax),%rcx; cmp -16(%rbp),%rcx; jae mod_exp_synerr
    cmpb $58,(%rdi,%rcx); jne mod_exp_synerr
    addq $2,-48(%rbp); jmp mod_exp_seg
mod_exp_maybe_as:
    mov -48(%rbp),%rax; mov %rax,-96(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -96(%rbp),%rdx
    call pp_ident_end; mov %rax,-160(%rbp)
    mov -8(%rbp),%rdi; mov -96(%rbp),%rsi
    mov -160(%rbp),%rdx; sub -96(%rbp),%rdx; PPKW3 as
    test %rax,%rax; jz mod_exp_synerr
    mov -160(%rbp),%rax; mov %rax,-48(%rbp)
mod_exp_alias:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -48(%rbp),%rdx; call mod_skip
    mov %rax,-48(%rbp); mov %rax,-136(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -136(%rbp),%rdx
    call pp_ident_end; mov %rax,-144(%rbp)
    cmp -136(%rbp),%rax; je mod_exp_synerr
    mov -8(%rbp),%rdi; mov -136(%rbp),%rsi
    mov -144(%rbp),%rdx; sub -136(%rbp),%rdx; call pp_is_any_kw
    test %rax,%rax; jnz mod_exp_alias_die
    movq $1,-152(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -144(%rbp),%rdx; call mod_skip
    mov %rax,-48(%rbp); cmp -16(%rbp),%rax; jae mod_exp_synerr
    mov -8(%rbp),%rdi; cmpb $59,(%rdi,%rax); jne mod_exp_synerr
    jmp mod_exp_splice
mod_exp_alias_die:
    mov -8(%rbp),%rax; mov %rax,pp_buf(%rip)
    mov -136(%rbp),%rax; mov %rax,pp_i(%rip); movq $0,pp_seg_base(%rip)
    mov $18,%rdi; call pp_die
mod_exp_splice:
    incq -48(%rbp)
    mov -8(%rbp),%rax; mov %rax,sp_buf(%rip)
    mov -72(%rbp),%rax; mov %rax,sp_off(%rip)
    mov -24(%rbp),%rax; mov %rax,sp_dir(%rip)
    mov -32(%rbp),%rax; mov %rax,sp_dirlen(%rip)
    cmpq $0,-152(%rbp); je mod_exp_splice_plain
    movq $1,pp_try(%rip)
    mov -80(%rbp),%rdi; mov -40(%rbp),%rsi; call mod_splice
    movq $0,pp_try(%rip)
    cmp $0,%rax; jl mod_exp_alias_item
    xor %r8,%r8; call mod_exp_register_alias
    jmp mod_exp_splice_nl
mod_exp_alias_item:
    cmpq $2,-112(%rbp); jb mod_exp_alias_bare
    mov -80(%rbp),%rdi; sub -128(%rbp),%rdi; dec %rdi
    mov -40(%rbp),%rsi; call mod_splice
    mov $1,%r8; call mod_exp_register_alias
    jmp mod_exp_splice_nl
mod_exp_alias_bare:
    mov $1,%r8; call mod_exp_register_alias
    mov -48(%rbp),%rax; mov %rax,-56(%rbp); jmp mod_exp_loop
mod_exp_register_alias: # r8 kind; caller frame slots
    mov -8(%rbp),%rax; mov %rax,pp_buf(%rip)
    mov -136(%rbp),%rax; mov %rax,pp_i(%rip); movq $0,pp_seg_base(%rip)
    mov -8(%rbp),%rax; mov %rax,pp_reg_tbuf(%rip)
    mov -120(%rbp),%rax; mov %rax,pp_reg_toff(%rip)
    mov -128(%rbp),%rax; mov %rax,pp_reg_tlen(%rip)
    mov cur_file(%rip),%rdi; mov -8(%rbp),%rsi; mov -136(%rbp),%rdx
    mov -144(%rbp),%rcx; sub -136(%rbp),%rcx
    jmp pp_register_rename
mod_exp_splice_plain:
    mov -80(%rbp),%rdi; mov -40(%rbp),%rsi; call mod_splice
mod_exp_splice_nl:
    cmpq $4000000,explen(%rip); jae mod_exp_bigerr
    lea expbuf(%rip),%rax; add explen(%rip),%rax; movb $10,(%rax); incq explen(%rip)
    mov -48(%rbp),%rax; mov %rax,-56(%rbp); jmp mod_exp_loop
mod_exp_synerr:
    mov -8(%rbp),%rdi; mov -72(%rbp),%rsi; call mod_die_syntax
mod_exp_bigerr:
    mov -8(%rbp),%rdi; mov -72(%rbp),%rsi; call mod_die_large
mod_exp_done:
    mov -8(%rbp),%rdi; mov -56(%rbp),%rsi; mov -16(%rbp),%rdx; call mod_copy
    mov -104(%rbp),%rax; mov %rax,cur_file(%rip)
    leave; ret
mod_splice: # rdi seglen rsi depth -> rax 1 spliced / 0 already seen
    push %rbp; mov %rsp,%rbp; sub $96,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); movq $0,-24(%rbp)
    mov %rsi,%rax; shl $13,%rax; lea pathbufs(%rip),%rcx; add %rcx,%rax
    mov %rax,-80(%rbp); lea 4096(%rax),%rax; mov %rax,-72(%rbp)
mod_spl_loop:
    cmpq $10,-24(%rbp); jae mod_spl_notfound
    movq $0,-32(%rbp)
    cmpq $0,-24(%rbp); je mod_spl_dir
    cmpq $1,-24(%rbp); je mod_spl_dirstd
    cmpq $2,-24(%rbp); je mod_spl_std
    cmpq $3,-24(%rbp); je mod_spl_dotdot
    cmpq $6,-24(%rbp); je mod_spl_vendor
    cmpq $7,-24(%rbp); je mod_spl_vendor
    cmpq $8,-24(%rbp); jae mod_spl_dotdot_vendor
    # which 4,5: <dir>vendor/
    mov -72(%rbp),%rdi; mov -32(%rbp),%rsi; mov sp_dir(%rip),%rdx
    mov sp_dirlen(%rip),%rcx; call mod_putn; mov %rax,-32(%rbp)
mod_spl_vendor:
    mov -72(%rbp),%rdi; mov -32(%rbp),%rsi; lea s_vendor_slash(%rip),%rdx
    call mod_puts; mov %rax,-32(%rbp); jmp mod_spl_tail
mod_spl_dotdot_vendor:
    mov -72(%rbp),%rdi; mov -32(%rbp),%rsi; mov sp_dir(%rip),%rdx
    mov sp_dirlen(%rip),%rcx; call mod_putn; mov %rax,-32(%rbp)
    mov -72(%rbp),%rdi; mov -32(%rbp),%rsi; lea s_dotdot_vendor(%rip),%rdx
    call mod_puts; mov %rax,-32(%rbp); jmp mod_spl_tail
mod_spl_dotdot:
    mov -72(%rbp),%rdi; mov -32(%rbp),%rsi; mov sp_dir(%rip),%rdx
    mov sp_dirlen(%rip),%rcx; call mod_putn; mov %rax,-32(%rbp)
    mov -72(%rbp),%rdi; mov -32(%rbp),%rsi; lea s_dotdot_std(%rip),%rdx
    call mod_puts; mov %rax,-32(%rbp); jmp mod_spl_tail
mod_spl_dir:
    mov -72(%rbp),%rdi; mov -32(%rbp),%rsi; mov sp_dir(%rip),%rdx
    mov sp_dirlen(%rip),%rcx; call mod_putn; mov %rax,-32(%rbp); jmp mod_spl_tail
mod_spl_dirstd:
    mov -72(%rbp),%rdi; mov -32(%rbp),%rsi; mov sp_dir(%rip),%rdx
    mov sp_dirlen(%rip),%rcx; call mod_putn; mov %rax,-32(%rbp)
mod_spl_std:
    mov -72(%rbp),%rdi; mov -32(%rbp),%rsi; lea s_std_slash(%rip),%rdx
    call mod_puts; mov %rax,-32(%rbp)
mod_spl_tail:
    mov -80(%rbp),%rdx; mov -8(%rbp),%rcx
    cmpq $0,-24(%rbp); je 1f
    xor %r8,%r8; xor %r9,%r9
2:  cmp -8(%rbp),%r9; jae 3f
    cmpb $47,(%rdx,%r9); jne 21f; lea 1(%r9),%r8
21: inc %r9; jmp 2b
3:  add %r8,%rdx; sub %r8,%rcx
1:  mov -72(%rbp),%rdi; mov -32(%rbp),%rsi; call mod_putn; mov %rax,-32(%rbp)
    cmpq $4,-24(%rbp); jb mod_spl_sfx_prr
    cmpq $5,-24(%rbp); je mod_spl_sfx_lib
    cmpq $7,-24(%rbp); je mod_spl_sfx_lib
    cmpq $9,-24(%rbp); je mod_spl_sfx_lib
    mov -72(%rbp),%rdi; mov -32(%rbp),%rsi; lea s_src_lib(%rip),%rdx
    call mod_puts; mov %rax,-32(%rbp); jmp mod_spl_sfx_done
mod_spl_sfx_lib:
    mov -72(%rbp),%rdi; mov -32(%rbp),%rsi; lea s_lib(%rip),%rdx
    call mod_puts; mov %rax,-32(%rbp); jmp mod_spl_sfx_done
mod_spl_sfx_prr:
    mov -72(%rbp),%rdi; mov -32(%rbp),%rsi; lea s_dot_prr(%rip),%rdx
    call mod_puts; mov %rax,-32(%rbp)
mod_spl_sfx_done:
    cmp $0,%rax; jl mod_spl_next
    mov -72(%rbp),%rdi; movb $0,(%rdi,%rax)
    mov $2,%rax; xor %rsi,%rsi; xor %rdx,%rdx; syscall
    test %rax,%rax; js mod_spl_next
    mov %rax,-40(%rbp)
    mov $5,%rax; mov -40(%rbp),%rdi; lea statbuf(%rip),%rsi; xor %rdx,%rdx; syscall
    lea statbuf(%rip),%rax; mov 24(%rax),%eax; and $61440,%eax; cmp $32768,%eax
    jne mod_spl_close_next
    lea statbuf(%rip),%rax; mov (%rax),%rcx; mov %rcx,-48(%rbp)
    mov 8(%rax),%rcx; mov %rcx,-56(%rbp)
    xor %rcx,%rcx
1:  cmp dedup_count(%rip),%rcx; jae 2f
    lea dedup_pairs(%rip),%rax; mov %rcx,%rdx; shl $4,%rdx; add %rdx,%rax
    mov -48(%rbp),%rdx; cmp %rdx,(%rax); jne 11f
    mov -56(%rbp),%rdx; cmp %rdx,8(%rax); je mod_spl_seen
11: inc %rcx; jmp 1b
2:  cmpq $256,dedup_count(%rip); jae mod_spl_bigerr
    lea dedup_pairs(%rip),%rax; mov dedup_count(%rip),%rcx; shl $4,%rcx; add %rcx,%rax
    mov -48(%rbp),%rcx; mov %rcx,(%rax)
    mov -56(%rbp),%rcx; mov %rcx,8(%rax)
    mov dedup_count(%rip),%rcx; mov %rcx,-88(%rbp); incq dedup_count(%rip)
    movq $0,-64(%rbp)
mod_spl_read:
    cmpq $1000000,-64(%rbp); jae mod_spl_bigerr
    mov -16(%rbp),%rax; imul $1000000,%rax; lea modbufs(%rip),%rsi; add %rax,%rsi
    add -64(%rbp),%rsi; mov $1000000,%rdx; sub -64(%rbp),%rdx
    xor %rax,%rax; mov -40(%rbp),%rdi; syscall
    test %rax,%rax; js mod_spl_notfound2; jz mod_spl_read_done
    add %rax,-64(%rbp); jmp mod_spl_read
mod_spl_read_done:
    mov $3,%rax; mov -40(%rbp),%rdi; syscall
    xor %rcx,%rcx; xor %rdx,%rdx
1:  cmp -32(%rbp),%rcx; jae 2f
    mov -72(%rbp),%rax; cmpb $47,(%rax,%rcx); jne 11f; lea 1(%rcx),%rdx
11: inc %rcx; jmp 1b
2:  mov -16(%rbp),%rax; imul $1000000,%rax; lea modbufs(%rip),%rdi; add %rax,%rdi
    mov -64(%rbp),%rsi; mov -72(%rbp),%r8; mov %rdx,%rcx; mov %r8,%rdx
    mov -16(%rbp),%r8; inc %r8; mov -88(%rbp),%r9; call mod_expand
    mov $1,%rax; leave; ret
mod_spl_seen:
    mov $3,%rax; mov -40(%rbp),%rdi; syscall
    xor %eax,%eax; leave; ret
mod_spl_close_next:
    mov $3,%rax; mov -40(%rbp),%rdi; syscall
mod_spl_next:
    incq -24(%rbp); jmp mod_spl_loop
mod_spl_notfound2:
    mov $3,%rax; mov -40(%rbp),%rdi; syscall
mod_spl_notfound:
    cmpq $0,pp_try(%rip); je 1f
    mov $-1,%rax; leave; ret
1:  mov sp_buf(%rip),%rdi; mov sp_off(%rip),%rsi; call mod_die_notfound
mod_spl_bigerr:
    mov sp_buf(%rip),%rdi; mov sp_off(%rip),%rsi; call mod_die_large

# ---- step46 slice A preprocessor (stage0 mirror of stage1 pp) ----
# Macros, attributes/derive, cfg, pub/priv items, use-rename, const
# fn/items: textual desugar over module-spliced source, segment by
# segment (origin file ids preserved), tables persist across segments.
# Table region pp_region offsets match stage1: arena 8192 (1MiB),
# macro 1056768 (256x64B), arm 1073152 (1024x96B), const 1171456
# (512x48B), cfn 1196032 (256x192B), rename 1245184 (512x48B),
# struct 1269760 (512x32B), env 1286144 (512x32B), fields 1302528
# (64x48B), temp 1310720 (32x64KiB), newseg 3407872.
pp_die: # rdi kind 15 macro 16 attr/cfg 17 const 18 vis/use 19 derive 20 large
    cmp $15,%rdi; je pp_die15
    cmp $16,%rdi; je pp_die16
    cmp $17,%rdi; je pp_die17
    cmp $18,%rdi; je pp_die18
    cmp $19,%rdi; je pp_die19
    lea m_pp_big_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_pp_big_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_pp_big_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp pp_die_go
pp_die15:
    lea m_pp_mac_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_pp_mac_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_pp_mac_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp pp_die_go
pp_die16:
    lea m_pp_attr_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_pp_attr_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_pp_attr_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp pp_die_go
pp_die17:
    lea m_pp_const_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_pp_const_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_pp_const_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp pp_die_go
pp_die18:
    lea m_pp_vis_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_pp_vis_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_pp_vis_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp pp_die_go
pp_die19:
    lea m_pp_der_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_pp_der_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_pp_der_bl(%rip),%rax; mov %rax,err_bl(%rip)
pp_die_go:
    mov pp_buf(%rip),%rax; add pp_seg_base(%rip),%rax; mov %rax,srcbase(%rip)
    mov pp_buf(%rip),%rax; add pp_i(%rip),%rax; mov %rax,pos(%rip); jmp diag
pp_out_c: # dil
    cmpq $3999990,pp_outlen(%rip); jae pp_out_big
    lea ppbuf(%rip),%rax; add pp_outlen(%rip),%rax; mov %dil,(%rax)
    incq pp_outlen(%rip); ret
pp_out_big:
    mov $20,%rdi; jmp pp_die
pp_out_n: # rdi buf rsi off rdx len
    push %rbx; push %r12; push %r13
    mov %rsi,%r12
    mov pp_outlen(%rip),%rax; add %rdx,%rax
    cmp $3999990,%rax; ja pp_out_big
    lea (%rdi,%rsi),%rsi
    lea ppbuf(%rip),%rdi; add pp_outlen(%rip),%rdi
    mov %rdx,%rcx; cld; rep movsb
    mov %rax,pp_outlen(%rip); mov %r12,%rsi
    pop %r13; pop %r12; pop %rbx; ret
pp_out_s: # rdi cstr
    push %rbx; push %r12
    mov %rdi,%rbx; mov pp_outlen(%rip),%r12
1:  mov (%rbx),%dil; test %dil,%dil; jz 2f
    cmp $3999990,%r12; jae 3f
    lea ppbuf(%rip),%rax; mov %dil,(%rax,%r12)
    inc %r12; inc %rbx; jmp 1b
3:  mov %r12,pp_outlen(%rip); jmp pp_out_big
2:  mov %r12,pp_outlen(%rip); pop %r12; pop %rbx; ret
pp_out_num: # rdi signed
    push %rbx
    mov %rdi,%rbx
    movabs $-9223372036854775808,%rax; cmp %rax,%rbx; jne 1f
    lea pp_s_intmin(%rip),%rdi; call pp_out_s; pop %rbx; ret
1:  test %rbx,%rbx; jns 2f
    mov $45,%rdi; call pp_out_c; neg %rbx
2:  cmp $10,%rbx; jb 3f
    mov %rbx,%rax; xor %rdx,%rdx; mov $10,%rcx; div %rcx
    push %rdx; mov %rax,%rdi; call pp_out_num; pop %rdx
    lea 48(%rdx),%rdi; call pp_out_c; pop %rbx; ret
3:  lea 48(%rbx),%rdi; call pp_out_c; pop %rbx; ret
pp_arena_put: # rdi buf rsi off rdx len -> rax ptr
    mov pp_arena_len(%rip),%rax; add %rdx,%rax; cmp $1048576,%rax; ja pp_out_big
    lea pp_region+8192(%rip),%rax; add pp_arena_len(%rip),%rax
    push %rax; lea (%rdi,%rsi),%rsi; mov %rax,%rdi; mov %rdx,%rcx
    cld; rep movsb; pop %rax
    add %rdx,pp_arena_len(%rip); ret
pp_kw: # rdi buf rsi off rdx len rcx cstr -> rax 1/0
    test %rdx,%rdx; jnz 1f
    cmpb $0,(%rcx); je 8f; jmp 9f
1:  lea (%rdi,%rsi),%rax; mov (%rax),%al; cmp %al,(%rcx); jne 9f
    cmpb $0,(%rcx,%rdx); jne 9f
    mov $1,%r8
3:  cmp %rdx,%r8; jae 8f
    lea (%rdi,%rsi),%rax; mov (%rax,%r8),%al; cmp %al,(%rcx,%r8); jne 9f
    cmpb $0,(%rcx,%r8); je 9f
    inc %r8; jmp 3b
8:  mov $1,%rax; ret
9:  xor %eax,%eax; ret
pp_kw3: # rdi buf rsi off rdx len rcx/r8/r9 cstrs -> rax 1/0
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,%rbx; mov %rsi,%r12; mov %rdx,%r13; mov %r8,%r14; mov %r9,%r15
    call pp_kw; test %rax,%rax; jnz 9f
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; mov %r14,%rcx; call pp_kw
    test %rax,%rax; jnz 9f
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; mov %r15,%rcx; call pp_kw
9:  pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx; ret
pp_skip_ws: # rdi buf rsi end rdx i -> rax i past ws/comments
    mov %rdx,%rax
1:  cmp %rsi,%rax; jae 9f; movzbq (%rdi,%rax),%rcx
    cmp $32,%rcx; je 8f; cmp $9,%rcx; je 8f; cmp $10,%rcx; je 8f; cmp $13,%rcx; je 8f
    cmp $47,%rcx; jne 9f
    lea 1(%rax),%r8; cmp %rsi,%r8; jae 9f
    cmpb $47,(%rdi,%r8); je 2f
    cmpb $42,(%rdi,%r8); jne 9f
    add $2,%rax
3:  lea 1(%rax),%r8; cmp %rsi,%r8; jae 31f
    cmpb $42,(%rdi,%rax); jne 32f
    cmpb $47,(%rdi,%r8); je 33f
32: inc %rax; jmp 3b
33: add $2,%rax; jmp 1b
31: mov %rsi,%rax; jmp 1b
2:  cmp %rsi,%rax; jae 1b; cmpb $10,(%rdi,%rax); je 1b; inc %rax; jmp 2b
8:  inc %rax; jmp 1b
9:  ret
pp_ident_end: # rdi buf rsi end rdx i -> rax end
    mov %rdx,%rax
1:  cmp %rsi,%rax; jae 9f
    movzbq (%rdi,%rax),%r8
    cmp $97,%r8; jb 3f; cmp $122,%r8; jbe 4f
3:  cmp $65,%r8; jb 5f; cmp $90,%r8; jbe 4f
5:  cmp $48,%r8; jb 6f; cmp $57,%r8; jbe 4f
6:  cmp $95,%r8; je 4f; cmp $128,%r8; jae 4f; jmp 9f
4:  inc %rax; jmp 1b
9:  ret
pp_name_eq: # rdi buf rsi off rdx len rcx p r8 plen -> rax 1/0
    cmp %rdx,%r8; jne 9f
    xor %r9,%r9
1:  cmp %rdx,%r9; jae 8f
    lea (%rdi,%rsi),%rax; mov (%rax,%r9),%al; cmp %al,(%rcx,%r9); jne 9f
    inc %r9; jmp 1b
8:  mov $1,%rax; ret
9:  xor %eax,%eax; ret
pp_balanced: # rdi buf rsi end rdx i rcx open r8 kind -> rax past close
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp); mov %r8,-40(%rbp)
    movq $41,-48(%rbp)
    cmpq $123,-32(%rbp); jne 1f; movq $125,-48(%rbp)
1:  cmpq $91,-32(%rbp); jne 2f; movq $93,-48(%rbp)
2:  movq $0,-56(%rbp); mov %rdx,%rbx
pp_bal_loop:
    cmp -16(%rbp),%rbx; jae pp_bal_die
    mov -8(%rbp),%rdi; movzbq (%rdi,%rbx),%rcx
    cmp $34,%rcx; je pp_bal_str
    cmp $47,%rcx; je pp_bal_comment
    cmp -32(%rbp),%rcx; jne 3f; incq -56(%rbp)
3:  cmp -48(%rbp),%rcx; jne 4f
    decq -56(%rbp); cmpq $0,-56(%rbp); jne 4f
    lea 1(%rbx),%rax; jmp pp_bal_ret
4:  inc %rbx; jmp pp_bal_loop
pp_bal_str:
    inc %rbx
1:  cmp -16(%rbp),%rbx; jae pp_bal_loop
    mov -8(%rbp),%rdi; movzbq (%rdi,%rbx),%rcx; inc %rbx
    cmp $92,%rcx; jne 2f; inc %rbx; jmp 1b
2:  cmp $34,%rcx; jne 1b; jmp pp_bal_loop
pp_bal_comment:
    lea 1(%rbx),%rax; cmp -16(%rbp),%rax; jae pp_bal_next
    mov -8(%rbp),%rdi
    cmpb $47,(%rdi,%rax); je pp_bal_line
    cmpb $42,(%rdi,%rax); jne pp_bal_next
    add $2,%rbx
1:  lea 1(%rbx),%rax; cmp -16(%rbp),%rax; jae pp_bal_end
    mov -8(%rbp),%rdi
    cmpb $42,(%rdi,%rbx); jne 2f
    cmpb $47,(%rdi,%rax); je 3f
2:  inc %rbx; jmp 1b
3:  add $2,%rbx; jmp pp_bal_loop
pp_bal_end:
    mov -16(%rbp),%rbx; jmp pp_bal_loop
pp_bal_line:
    cmp -16(%rbp),%rbx; jae pp_bal_loop
    mov -8(%rbp),%rdi; cmpb $10,(%rdi,%rbx); je pp_bal_loop
    inc %rbx; jmp pp_bal_line
pp_bal_next:
    inc %rbx; jmp pp_bal_loop
pp_bal_die:
    mov -8(%rbp),%rax; mov %rax,pp_buf(%rip)
    mov -24(%rbp),%rax; mov %rax,pp_i(%rip); movq $0,pp_seg_base(%rip)
    mov -40(%rbp),%rdi; call pp_die
pp_bal_ret:
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx
    leave; ret
pp_scalar_type: # rdi buf rsi off rdx len -> 1 i64 2 bool 3 f64 0
    push %rbx; push %r12; push %r13
    mov %rdi,%rbx; mov %rsi,%r12; mov %rdx,%r13
    PPKW3 i64; test %rax,%rax; jz 1f; mov $1,%rax; jmp 9f
1:  mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 bool
    test %rax,%rax; jz 2f; mov $2,%rax; jmp 9f
2:  mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 f64
    test %rax,%rax; jz 3f; mov $3,%rax; jmp 9f
3:  xor %eax,%eax
9:  pop %r13; pop %r12; pop %rbx; ret
pp_is_any_kw: # rdi buf rsi off rdx len -> 1/0
    push %rbx; push %r12; push %r13
    mov %rdi,%rbx; mov %rsi,%r12; mov %rdx,%r13
    lea (%rbx,%r12),%rax; mov %r13,%rdx; call kwid
    cmp $35,%rax; je pp_any_yes; cmp $36,%rax; je pp_any_yes
    .macro PPAK name
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 \name
    test %rax,%rax; jnz pp_any_yes
    .endm
    PPAK fn; PPAK let; PPAK struct; PPAK enum; PPAK trait; PPAK impl
    PPAK const; PPAK pub; PPAK priv; PPAK macro; PPAK macro_rules
    PPAK cfg; PPAK as; PPAK panic; PPAK catch_unwind
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; call pp_scalar_type
    test %rax,%rax; jnz pp_any_yes
    xor %eax,%eax; jmp pp_any_ret
pp_any_yes:
    mov $1,%rax
pp_any_ret:
    pop %r13; pop %r12; pop %rbx; ret
pp_register_rename: # rdi fileid rsi fbuf rdx foff rcx flen r8 kind; target pp_reg_t*
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    push %rbx; push %r12; push %r13
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp); mov %r8,-40(%rbp)
    xor %rbx,%rbx
1:  cmp pp_rename_n(%rip),%rbx; jae 2f
    lea pp_region+1245184(%rip),%rax; mov %rbx,%rcx; imul $48,%rcx; add %rcx,%rax
    mov -8(%rbp),%rcx; cmp %rcx,(%rax); jne 3f
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; mov -32(%rbp),%rdx
    mov 8(%rax),%rcx; mov 16(%rax),%r8; call pp_name_eq
    test %rax,%rax; jz 3f
    mov $18,%rdi; call pp_die
3:  inc %rbx; jmp 1b
2:  cmpq $512,pp_rename_n(%rip); jae pp_out_big
    lea pp_region+1245184(%rip),%rbx
    mov pp_rename_n(%rip),%rax; imul $48,%rax; add %rax,%rbx
    mov -8(%rbp),%rax; mov %rax,(%rbx)
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; mov -32(%rbp),%rdx
    call pp_arena_put; mov %rax,8(%rbx)
    mov -32(%rbp),%rax; mov %rax,16(%rbx)
    mov pp_reg_tbuf(%rip),%rdi; mov pp_reg_toff(%rip),%rsi
    mov pp_reg_tlen(%rip),%rdx; call pp_arena_put; mov %rax,24(%rbx)
    mov pp_reg_tlen(%rip),%rax; mov %rax,32(%rbx)
    mov -40(%rbp),%rax; mov %rax,40(%rbx)
    incq pp_rename_n(%rip)
    pop %r13; pop %r12; pop %rbx; leave; ret
# generic table find: rdi buf rsi off rdx len, table params in globals
# pp_find_tab (base) pp_find_stride pp_find_count pp_find_fidoff (-1 none)
pp_find_generic:
    push %rbx; push %r12; push %r13; push %r14
    mov %rdi,%rbx; mov %rsi,%r12; mov %rdx,%r13
    xor %r14,%r14
1:  cmp pp_find_count(%rip),%r14; jae 9f
    mov pp_find_tab(%rip),%rax; mov %r14,%rcx; imul pp_find_stride(%rip),%rcx
    add %rcx,%rax
    cmpq $-100,pp_find_fidoff(%rip); jl 2f
    mov pp_find_fidoff(%rip),%rcx; mov (%rax,%rcx),%rcx
    cmp $0,%rcx; jl 2f
    cmp pp_fileid(%rip),%rcx; jne 3f
2:  mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx
    mov (%rax),%rcx; mov 8(%rax),%r8; call pp_name_eq
    test %rax,%rax; jnz 8f
3:  inc %r14; jmp 1b
8:  mov %r14,%rax; jmp 10f
9:  mov $-1,%rax
10: pop %r14; pop %r13; pop %r12; pop %rbx; ret
pp_find_rename:
    lea pp_region+1245184(%rip),%rax; add $8,%rax; mov %rax,pp_find_tab(%rip)
    movq $48,pp_find_stride(%rip)
    mov pp_rename_n(%rip),%rax; mov %rax,pp_find_count(%rip)
    movq $-8,pp_find_fidoff(%rip)
    # rename entry: fileid at -8 from name ptr slot; fid check custom:
    # pp_find_generic reads fid at entry+fidoff; fileid must equal pp_fileid
    # (no -1 global for renames) -- handled by fid>=0 path mismatch when
    # fileid differs; but fid=-1 never occurs here.
    jmp pp_find_generic
pp_find_const:
    lea pp_region+1171456(%rip),%rax; mov %rax,pp_find_tab(%rip)
    movq $48,pp_find_stride(%rip)
    mov pp_const_n(%rip),%rax; mov %rax,pp_find_count(%rip)
    movq $32,pp_find_fidoff(%rip); jmp pp_find_generic
pp_find_cfn:
    lea pp_region+1196032(%rip),%rax; mov %rax,pp_find_tab(%rip)
    movq $192,pp_find_stride(%rip)
    mov pp_cfn_n(%rip),%rax; mov %rax,pp_find_count(%rip)
    movq $32,pp_find_fidoff(%rip); jmp pp_find_generic
pp_find_macro:
    lea pp_region+1056768(%rip),%rax; mov %rax,pp_find_tab(%rip)
    movq $64,pp_find_stride(%rip)
    mov pp_macro_n(%rip),%rax; mov %rax,pp_find_count(%rip)
    movq $16,pp_find_fidoff(%rip); jmp pp_find_generic
pp_find_struct:
    lea pp_region+1269760(%rip),%rax; mov %rax,pp_find_tab(%rip)
    movq $32,pp_find_stride(%rip)
    mov pp_struct_n(%rip),%rax; mov %rax,pp_find_count(%rip)
    movq $-999,pp_find_fidoff(%rip); jmp pp_find_generic
pp_register_struct: # rdi buf rsi off rdx len rcx kind r8 flags
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp); mov %r8,-40(%rbp)
    call pp_find_struct; cmp $0,%rax; jl 1f
    lea pp_region+1269760(%rip),%rbx; imul $32,%rax; add %rax,%rbx
    mov 16(%rbx),%rax; mov %rax,%rcx
    mov -40(%rbp),%rdx
    test $1,%rdx; jz 2f; test $1,%rcx; jnz 2f; inc %rax
2:  test $2,%rdx; jz 3f; test $2,%rcx; jnz 3f; add $2,%rax
3:  test $4,%rdx; jz 4f; test $4,%rcx; jnz 4f; add $4,%rax
4:  mov %rax,16(%rbx); jmp 9f
1:  cmpq $512,pp_struct_n(%rip); jae pp_out_big
    lea pp_region+1269760(%rip),%rbx
    mov pp_struct_n(%rip),%rax; imul $32,%rax; add %rax,%rbx
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    call pp_arena_put; mov %rax,(%rbx)
    mov -24(%rbp),%rax; mov %rax,8(%rbx)
    mov -40(%rbp),%rax; mov %rax,16(%rbx)
    mov -32(%rbp),%rax; mov %rax,24(%rbx)
    incq pp_struct_n(%rip)
9:  pop %rbx; leave; ret
pp_cfg_eval: # rdi buf rsi i rdx end -> rax 0/1, pp_cfg_pos past cond
    push %rbp; mov %rsp,%rbp; sub $96,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,-8(%rbp); mov %rdx,-16(%rbp); mov %rsi,-72(%rbp)
    mov -16(%rbp),%rsi; mov -72(%rbp),%rdx
    call pp_skip_ws; mov %rax,%rbx
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rbx,%rdx
    call pp_ident_end; mov %rax,%r12
    cmp %rbx,%r12; je pp_cfg_die
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%r13
    movq $0,-24(%rbp)
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 not; test %rax,%rax; jz 1f; movq $1,-24(%rbp)
1:  mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 all; test %rax,%rax; jz 2f; movq $2,-24(%rbp)
2:  mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 any; test %rax,%rax; jz 3f; movq $3,-24(%rbp)
3:  cmpq $0,-24(%rbp); je pp_cfg_key
    cmp -16(%rbp),%r13; jae pp_cfg_die
    mov -8(%rbp),%rdi; cmpb $40,(%rdi,%r13); jne pp_cfg_die
    inc %r13
    movq $0,-32(%rbp)
    cmpq $2,-24(%rbp); jne 4f; movq $1,-32(%rbp)
4:  movq $0,-40(%rbp)
pp_cfg_comb_loop:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r13,%rdx
    call pp_skip_ws; mov %rax,%r13
    cmp -16(%rbp),%r13; jae 5f
    mov -8(%rbp),%rdi; cmpb $41,(%rdi,%r13); jne 5f
    inc %r13; jmp pp_cfg_comb_done
5:  # i in rsi
    mov -8(%rbp),%rdi; mov %r13,%rsi; mov -16(%rbp),%rdx
    call pp_cfg_eval
    mov %rax,%r14; mov pp_cfg_pos(%rip),%r13
    incq -40(%rbp)
    cmpq $1,-24(%rbp); jne 6f; mov $1,%rax; sub %r14,%rax; mov %rax,-32(%rbp)
6:  cmpq $2,-24(%rbp); jne 7f; test %r14,%r14; jnz 7f; movq $0,-32(%rbp)
7:  cmpq $3,-24(%rbp); jne 8f; test %r14,%r14; jz 8f; movq $1,-32(%rbp)
8:  mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r13,%rdx
    call pp_skip_ws; mov %rax,%r13
    cmp -16(%rbp),%r13; jae pp_cfg_comb_loop
    mov -8(%rbp),%rdi; cmpb $44,(%rdi,%r13); jne pp_cfg_comb_loop
    inc %r13; jmp pp_cfg_comb_loop
pp_cfg_comb_done:
    cmpq $1,-24(%rbp); jne 1f; cmpq $1,-40(%rbp); jne pp_cfg_die
1:  mov %r13,pp_cfg_pos(%rip); mov -32(%rbp),%rax; jmp pp_cfg_ret
pp_cfg_key:
    movq $0,-48(%rbp); movq $0,-56(%rbp); movq $0,-64(%rbp)
    cmp -16(%rbp),%r13; jae pp_cfg_key_eval
    mov -8(%rbp),%rdi; cmpb $61,(%rdi,%r13); jne pp_cfg_key_eval
    lea 1(%r13),%rdx; mov -8(%rbp),%rdi; mov -16(%rbp),%rsi
    call pp_skip_ws; mov %rax,%r13
    cmp -16(%rbp),%r13; jae pp_cfg_die
    mov -8(%rbp),%rdi; cmpb $34,(%rdi,%r13); jne pp_cfg_die
    lea 1(%r13),%rax; mov %rax,-48(%rbp); mov %rax,%r14
1:  cmp -16(%rbp),%r14; jae pp_cfg_die
    mov -8(%rbp),%rdi; cmpb $34,(%rdi,%r14); je 2f
    inc %r14; jmp 1b
2:  mov %r14,-56(%rbp); movq $1,-64(%rbp); lea 1(%r14),%r13
pp_cfg_key_eval:
    mov %r13,pp_cfg_pos(%rip)
    # target_os
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 target_os; test %rax,%rax; jz pp_cfg_arch
    cmpq $0,-64(%rbp); je pp_cfg_die
    mov -8(%rbp),%rdi; mov -48(%rbp),%rsi; mov -56(%rbp),%rdx; sub -48(%rbp),%rdx
    lea pp_k_linux(%rip),%rcx; call pp_kw; test %rax,%rax; jz 1f
    xor %eax,%eax; cmpq $0,pp_target(%rip); je pp_cfg_one
    cmpq $1,pp_target(%rip); je pp_cfg_one; jmp pp_cfg_ret
1:  mov -8(%rbp),%rdi; mov -48(%rbp),%rsi; mov -56(%rbp),%rdx; sub -48(%rbp),%rdx
    lea pp_k_windows(%rip),%rcx; call pp_kw; test %rax,%rax; jz 2f
    xor %eax,%eax; cmpq $3,pp_target(%rip); je pp_cfg_one; jmp pp_cfg_ret
2:  mov -8(%rbp),%rdi; mov -48(%rbp),%rsi; mov -56(%rbp),%rdx; sub -48(%rbp),%rdx
    lea pp_k_macos(%rip),%rcx; call pp_kw; test %rax,%rax; jz pp_cfg_die
    xor %eax,%eax; cmpq $4,pp_target(%rip); je pp_cfg_one; jmp pp_cfg_ret
pp_cfg_arch:
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 target_arch; test %rax,%rax; jz pp_cfg_family
    cmpq $0,-64(%rbp); je pp_cfg_die
    mov -8(%rbp),%rdi; mov -48(%rbp),%rsi; mov -56(%rbp),%rdx; sub -48(%rbp),%rdx
    lea pp_k_x86_64(%rip),%rcx; call pp_kw; test %rax,%rax; jz 1f
    xor %eax,%eax; cmpq $0,pp_target(%rip); je pp_cfg_one
    cmpq $3,pp_target(%rip); je pp_cfg_one
    cmpq $4,pp_target(%rip); je pp_cfg_one; jmp pp_cfg_ret
1:  mov -8(%rbp),%rdi; mov -48(%rbp),%rsi; mov -56(%rbp),%rdx; sub -48(%rbp),%rdx
    lea pp_k_arm64(%rip),%rcx; call pp_kw; test %rax,%rax; jz 2f
    xor %eax,%eax; cmpq $1,pp_target(%rip); je pp_cfg_one; jmp pp_cfg_ret
2:  mov -8(%rbp),%rdi; mov -48(%rbp),%rsi; mov -56(%rbp),%rdx; sub -48(%rbp),%rdx
    lea pp_k_wasm32(%rip),%rcx; call pp_kw; test %rax,%rax; jz pp_cfg_die
    xor %eax,%eax; cmpq $2,pp_target(%rip); je pp_cfg_one; jmp pp_cfg_ret
pp_cfg_family:
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 target_family; test %rax,%rax; jz pp_cfg_dbg
    cmpq $0,-64(%rbp); je pp_cfg_die
    mov -8(%rbp),%rdi; mov -48(%rbp),%rsi; mov -56(%rbp),%rdx; sub -48(%rbp),%rdx
    lea pp_k_unix(%rip),%rcx; call pp_kw; test %rax,%rax; jz 1f
    mov $1,%rax; cmpq $3,pp_target(%rip); je pp_cfg_zero
    cmpq $2,pp_target(%rip); je pp_cfg_zero; jmp pp_cfg_ret
1:  mov -8(%rbp),%rdi; mov -48(%rbp),%rsi; mov -56(%rbp),%rdx; sub -48(%rbp),%rdx
    lea pp_k_windows(%rip),%rcx; call pp_kw; test %rax,%rax; jz pp_cfg_die
    xor %eax,%eax; cmpq $3,pp_target(%rip); je pp_cfg_one; jmp pp_cfg_ret
pp_cfg_dbg:
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 debug_assertions; test %rax,%rax; jz pp_cfg_test
    cmpq $0,-64(%rbp); jne pp_cfg_die
    xor %eax,%eax; jmp pp_cfg_ret
pp_cfg_test:
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 test; test %rax,%rax; jz pp_cfg_feature
    cmpq $0,-64(%rbp); jne pp_cfg_die
    xor %eax,%eax; jmp pp_cfg_ret
pp_cfg_feature:
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 feature; test %rax,%rax; jz pp_cfg_die
    cmpq $0,-64(%rbp); je pp_cfg_die
    xor %eax,%eax; jmp pp_cfg_ret
pp_cfg_one:
    mov $1,%rax; jmp pp_cfg_ret
pp_cfg_zero:
    xor %eax,%eax; jmp pp_cfg_ret
pp_cfg_die:
    mov -8(%rbp),%rax; mov %rax,pp_buf(%rip)
    mov %rbx,pp_i(%rip); movq $0,pp_seg_base(%rip)
    mov $16,%rdi; call pp_die
pp_cfg_ret:
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx
    leave; ret
ce_die:
    mov pp_ce_buf(%rip),%rax; mov %rax,pp_buf(%rip)
    mov pp_ce_pos(%rip),%rax; mov %rax,pp_i(%rip)
    movq $0,pp_seg_base(%rip)
    mov $17,%rdi; jmp pp_die
ce_skip:
    mov pp_ce_buf(%rip),%rdi; mov pp_ce_end(%rip),%rsi
    mov pp_ce_pos(%rip),%rdx; call pp_skip_ws
    mov %rax,pp_ce_pos(%rip); ret
ce_peek:
    call ce_skip
    mov pp_ce_pos(%rip),%rax; cmp pp_ce_end(%rip),%rax; jae 1f
    mov pp_ce_buf(%rip),%rdi; movzbq (%rdi,%rax),%rax; ret
1:  xor %eax,%eax; ret
ce_peek2:
    call ce_skip
    mov pp_ce_pos(%rip),%rax; inc %rax; cmp pp_ce_end(%rip),%rax; jae 1f
    mov pp_ce_buf(%rip),%rdi; movzbq (%rdi,%rax),%rax; ret
1:  xor %eax,%eax; ret
ce_env_find: # rdi buf rsi off rdx len -> idx/-1
    push %rbx; push %r12; push %r13; push %r14
    mov %rdi,%rbx; mov %rsi,%r12; mov %rdx,%r13
    mov pp_env_n(%rip),%r14
1:  test %r14,%r14; jz 9f; dec %r14
    lea pp_region+1286144(%rip),%rax; mov %r14,%rcx; imul $32,%rcx; add %rcx,%rax
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx
    mov (%rax),%rcx; mov 8(%rax),%r8; call pp_name_eq
    test %rax,%rax; jz 1b
    mov %r14,%rax; jmp 10f
9:  mov $-1,%rax
10: pop %r14; pop %r13; pop %r12; pop %rbx; ret
ce_env_push: # rdi nptr rsi nlen rdx val rcx typ
    cmpq $512,pp_env_n(%rip); jae ce_die
    lea pp_region+1286144(%rip),%rax
    mov pp_env_n(%rip),%r8; imul $32,%r8; add %r8,%rax
    mov %rdi,(%rax); mov %rsi,8(%rax); mov %rdx,16(%rax); mov %rcx,24(%rax)
    incq pp_env_n(%rip); ret
ce_bitwise: # rdi op rsi a rdx b -> rax
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,%rbx
    lea pp_region+4096(%rip),%rax; mov %rsi,(%rax); mov %rdx,8(%rax)
    xor %r12,%r12
1:  cmp $8,%r12; jae 9f
    lea pp_region+4096(%rip),%rax
    movzbq (%rax,%r12),%r13; movzbq 8(%rax,%r12),%r14
    xor %r15,%r15; mov $1,%rcx; xor %rdx,%rdx
2:  cmp $8,%rdx; jae 3f
    mov %r13,%rax; xor %r8,%r8
    push %rdx; push %rcx; xor %rdx,%rdx; div %rcx; and $1,%rax; mov %rax,%r8
    pop %rcx; pop %rdx
    mov %r14,%rax; push %rdx; push %rcx; xor %rdx,%rdx; div %rcx
    and $1,%rax; pop %rcx; pop %rdx
    xor %r9,%r9
    cmp $14,%rbx; jne 21f; test %r8,%r8; jz 24f; test %rax,%rax; jz 24f; mov $1,%r9; jmp 24f
21: cmp $15,%rbx; jne 22f; test %r8,%r8; jnz 23f; test %rax,%rax; jz 24f
23: mov $1,%r9; jmp 24f
22: cmp %rax,%r8; je 24f; mov $1,%r9
24: mov %r9,%rax; imul %rcx,%rax; add %rax,%r15
    shl $1,%rcx; inc %rdx; jmp 2b
3:  lea pp_region+4096(%rip),%rax; mov %r15b,16(%rax,%r12)
    inc %r12; jmp 1b
9:  lea pp_region+4096(%rip),%rax; mov 16(%rax),%rax
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx; ret
ce_binop: # rdi op rsi a rdx at rcx b r8 bt -> rax, pp_ce_type
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,%rbx; mov %rsi,%r12; mov %rdx,%r13; mov %rcx,%r14; mov %r8,%r15
    cmpq $0,pp_validate(%rip); je 1f
    mov %r13,pp_ce_type(%rip); xor %eax,%eax; jmp ce_binop_ret
1:  cmp $12,%rbx; je ce_binop_logic
    cmp $13,%rbx; je ce_binop_logic
    cmp $6,%rbx; je ce_binop_eq
    cmp $7,%rbx; je ce_binop_eq
    cmp $1,%r13; jne ce_die
    cmp $1,%r15; jne ce_die
    cmp $8,%rbx; jb ce_binop_arith
    cmp $11,%rbx; ja ce_binop_arith
    movq $2,pp_ce_type(%rip)
    cmp $8,%rbx; jne 2f; cmp %r14,%r12; setl %al; movzbq %al,%rax; jmp ce_binop_ret
2:  cmp $9,%rbx; jne 3f; cmp %r14,%r12; setle %al; movzbq %al,%rax; jmp ce_binop_ret
3:  cmp $10,%rbx; jne 4f; cmp %r14,%r12; setg %al; movzbq %al,%rax; jmp ce_binop_ret
4:  cmp %r14,%r12; setge %al; movzbq %al,%rax; jmp ce_binop_ret
ce_binop_logic:
    cmp $2,%r13; jne ce_die
    cmp $2,%r15; jne ce_die
    movq $2,pp_ce_type(%rip)
    cmp $12,%rbx; jne 1f
    xor %eax,%eax; test %r12,%r12; jz ce_binop_ret
    test %r14,%r14; jz ce_binop_ret; mov $1,%rax; jmp ce_binop_ret
1:  xor %eax,%eax; test %r12,%r12; jnz 2f; test %r14,%r14; jz ce_binop_ret
2:  mov $1,%rax; jmp ce_binop_ret
ce_binop_eq:
    cmp %r15,%r13; jne ce_die
    movq $2,pp_ce_type(%rip)
    cmp $6,%rbx; jne 1f
    cmp %r14,%r12; sete %al; movzbq %al,%rax; jmp ce_binop_ret
1:  cmp %r14,%r12; setne %al; movzbq %al,%rax; jmp ce_binop_ret
ce_binop_arith:
    movq $1,pp_ce_type(%rip)
    cmp $1,%rbx; jne ce_binop_sub
    mov %r12,%rax; add %r14,%rax; jo ce_die; jmp ce_binop_ret
ce_binop_sub:
    cmp $2,%rbx; jne ce_binop_mul
    mov %r12,%rax; sub %r14,%rax; jo ce_die; jmp ce_binop_ret
ce_binop_mul:
    cmp $3,%rbx; jne ce_binop_div
    mov %r12,%rax; imul %r14,%rax; jo ce_die; jmp ce_binop_ret
ce_binop_div:
    cmp $4,%rbx; jne ce_binop_mod
    test %r14,%r14; jz ce_die
    cmp $-1,%r14; jne 1f
    movabs $-9223372036854775808,%rax; cmp %rax,%r12; je ce_die
1:  mov %r12,%rax; cqo; idiv %r14; jmp ce_binop_ret
ce_binop_mod:
    cmp $5,%rbx; jne ce_binop_bit
    test %r14,%r14; jz ce_die
    cmp $-1,%r14; jne 1f
    movabs $-9223372036854775808,%rax; cmp %rax,%r12; jne 1f
    xor %eax,%eax; jmp ce_binop_ret
1:  mov %r12,%rax; cqo; idiv %r14; mov %rdx,%rax; jmp ce_binop_ret
ce_binop_bit:
    cmp $14,%rbx; jb ce_binop_shl
    cmp $16,%rbx; ja ce_binop_shl
    mov %rbx,%rdi; mov %r12,%rsi; mov %r14,%rdx; call ce_bitwise
    jmp ce_binop_ret
ce_binop_shl:
    cmp $17,%rbx; jne ce_binop_shr
    test %r14,%r14; js ce_die
    cmp $63,%r14; ja ce_die
    test %r12,%r12; jz ce_binop_zero
    cmp $63,%r14; jne 1f
    cmp $-1,%r12; jne ce_die
    movabs $-9223372036854775808,%rax; jmp ce_binop_ret
1:  mov $1,%rax; mov %r14,%rcx; shl %cl,%rax; mov %rax,%rcx
    test %r12,%r12; js 2f
    movabs $9223372036854775807,%rax; xor %rdx,%rdx; div %rcx
    cmp %rax,%r12; ja ce_die; jmp 3f
2:  movabs $-9223372036854775808,%rax; cqo; idiv %rcx
    cmp %rax,%r12; jl ce_die
3:  mov %r12,%rax; imul %rcx,%rax; jmp ce_binop_ret
ce_binop_zero:
    xor %eax,%eax; jmp ce_binop_ret
ce_binop_shr:
    cmp $18,%rbx; jne ce_die
    test %r14,%r14; js ce_die
    cmp $63,%r14; ja ce_die
    mov %r12,%rax; mov %r14,%rcx; sar %cl,%rax; jmp ce_binop_ret
ce_binop_ret:
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx
    leave; ret
ce_op_prec: # rdi op -> rax
    cmp $13,%rdi; jne 1f; mov $1,%rax; ret
1:  cmp $12,%rdi; jne 2f; mov $2,%rax; ret
2:  cmp $15,%rdi; jne 3f; mov $3,%rax; ret
3:  cmp $16,%rdi; jne 4f; mov $4,%rax; ret
4:  cmp $14,%rdi; jne 5f; mov $5,%rax; ret
5:  cmp $6,%rdi; je 6f; cmp $7,%rdi; je 6f
    cmp $8,%rdi; jb 7f; cmp $11,%rdi; ja 7f
6:  mov $6,%rax; ret
7:  cmp $17,%rdi; je 8f; cmp $18,%rdi; jne 9f
8:  mov $7,%rax; ret
9:  cmp $1,%rdi; je 10f; cmp $2,%rdi; jne 11f
10: mov $8,%rax; ret
11: mov $9,%rax; ret
ce_look_op: # -> rax op or 0, pp_tmp = op len
    push %rbx; push %r12
    call ce_peek; mov %rax,%rbx
    call ce_peek2; mov %rax,%r12
    movq $1,pp_tmp(%rip)
    cmp $124,%rbx; jne 1f
    cmp $124,%r12; jne 11f; movq $2,pp_tmp(%rip); mov $13,%rax; jmp 99f
11: mov $15,%rax; jmp 99f
1:  cmp $38,%rbx; jne 2f
    cmp $38,%r12; jne 21f; movq $2,pp_tmp(%rip); mov $12,%rax; jmp 99f
21: mov $14,%rax; jmp 99f
2:  cmp $61,%rbx; jne 3f
    cmp $61,%r12; jne 90f; movq $2,pp_tmp(%rip); mov $6,%rax; jmp 99f
3:  cmp $33,%rbx; jne 4f
    cmp $61,%r12; jne 90f; movq $2,pp_tmp(%rip); mov $7,%rax; jmp 99f
4:  cmp $60,%rbx; jne 5f
    cmp $61,%r12; jne 41f; movq $2,pp_tmp(%rip); mov $9,%rax; jmp 99f
41: cmp $60,%r12; jne 42f; movq $2,pp_tmp(%rip); mov $17,%rax; jmp 99f
42: mov $8,%rax; jmp 99f
5:  cmp $62,%rbx; jne 6f
    cmp $61,%r12; jne 51f; movq $2,pp_tmp(%rip); mov $11,%rax; jmp 99f
51: cmp $62,%r12; jne 52f; movq $2,pp_tmp(%rip); mov $18,%rax; jmp 99f
52: mov $10,%rax; jmp 99f
6:  cmp $43,%rbx; jne 7f; mov $1,%rax; jmp 99f
7:  cmp $45,%rbx; jne 8f; mov $2,%rax; jmp 99f
8:  cmp $42,%rbx; jne 9f; mov $3,%rax; jmp 99f
9:  cmp $47,%rbx; jne 10f; mov $4,%rax; jmp 99f
10: cmp $37,%rbx; jne 12f; mov $5,%rax; jmp 99f
12: cmp $94,%rbx; jne 90f; mov $16,%rax; jmp 99f
90: xor %eax,%eax
99: pop %r12; pop %rbx; ret
ce_expr: # rdi minp -> rax value, pp_ce_type
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,-8(%rbp)
    incq pp_ce_steps(%rip); cmpq $10000000,pp_ce_steps(%rip); ja ce_die
    incq pp_ce_depth(%rip); cmpq $256,pp_ce_depth(%rip); ja ce_die
    call ce_unary; mov %rax,%rbx; mov pp_ce_type(%rip),%r12
ce_expr_loop:
    call ce_look_op; test %rax,%rax; jz ce_expr_done
    mov %rax,%r13
    mov %rax,%rdi; call ce_op_prec; cmp -8(%rbp),%rax; jb ce_expr_done
    mov pp_tmp(%rip),%rax; add %rax,pp_ce_pos(%rip)
    movq $0,-16(%rbp)
    cmp $12,%r13; jne 1f; test %rbx,%rbx; jnz 1f; movq $1,-16(%rbp)
1:  cmp $13,%r13; jne 2f; test %rbx,%rbx; jz 2f; movq $1,-16(%rbp)
2:  cmpq $0,pp_validate(%rip); je 3f; movq $0,-16(%rbp)
3:  cmpq $0,-16(%rbp); je 4f; incq pp_validate(%rip)
4:  mov %r13,%rdi; call ce_op_prec; lea 1(%rax),%rdi; call ce_expr
    mov %rax,%r14; mov pp_ce_type(%rip),%r15
    cmpq $0,-16(%rbp); je 5f; decq pp_validate(%rip)
5:  mov %r13,%rdi; mov %rbx,%rsi; mov %r12,%rdx; mov %r14,%rcx; mov %r15,%r8
    call ce_binop; mov %rax,%rbx; mov pp_ce_type(%rip),%r12
    jmp ce_expr_loop
ce_expr_done:
    decq pp_ce_depth(%rip)
    mov %r12,pp_ce_type(%rip); mov %rbx,%rax
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx
    leave; ret
ce_unary:
    push %rbx
    call ce_peek; mov %rax,%rbx
    cmp $45,%rbx; jne 1f
    incq pp_ce_pos(%rip); call ce_unary
    cmpq $0,pp_validate(%rip); jne 9f
    cmpq $1,pp_ce_type(%rip); jne ce_die
    movabs $-9223372036854775808,%rcx; cmp %rcx,%rax; je ce_die
    neg %rax; jmp 9f
1:  cmp $33,%rbx; jne 2f
    incq pp_ce_pos(%rip); call ce_unary
    cmpq $0,pp_validate(%rip); jne 9f
    cmpq $2,pp_ce_type(%rip); jne ce_die
    movq $2,pp_ce_type(%rip)
    test %rax,%rax; jz 11f; xor %eax,%eax; jmp 9f
11: mov $1,%rax; jmp 9f
2:  cmp $43,%rbx; jne 3f
    incq pp_ce_pos(%rip); call ce_unary; jmp 9f
3:  call ce_atom
9:  pop %rbx; ret
ce_atom:
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    call ce_peek; cmp $40,%rax; jne ce_atom_ident
    incq pp_ce_pos(%rip)
    mov $1,%rdi; call ce_expr; mov %rax,%rbx
    call ce_peek; cmp $41,%rax; jne ce_die
    incq pp_ce_pos(%rip); mov %rbx,%rax; jmp ce_atom_ret
ce_atom_ident:
    mov pp_ce_pos(%rip),%rbx
    mov pp_ce_buf(%rip),%rdi; mov pp_ce_end(%rip),%rsi; mov %rbx,%rdx
    call pp_ident_end; mov %rax,%r12
    cmp %rbx,%r12; je ce_die
    # number?
    movq $1,-8(%rbp); movq $0,-16(%rbp); mov %rbx,%r13
ce_atom_num_loop:
    cmp %r12,%r13; jae ce_atom_num_done
    mov pp_ce_buf(%rip),%rdi; movzbq (%rdi,%r13),%rax
    mov $-1,%r14
    cmp $48,%rax; jb 1f; cmp $57,%rax; ja 1f
    lea -48(%rax),%r14; inc %r13; jmp 2f
1:  cmp $224,%rax; jne 2f
    lea 2(%r13),%rax; cmp %r12,%rax; jae 2f
    mov pp_ce_buf(%rip),%rdi
    cmpb $167,1(%rdi,%r13); jne 2f
    movzbq 2(%rdi,%r13),%rax
    cmp $166,%rax; jb 2f; cmp $175,%rax; ja 2f
    lea -166(%rax),%r14; add $3,%r13
2:  cmp $0,%r14; jge 3f
    movq $0,-8(%rbp); jmp ce_atom_num_done
3:  mov -16(%rbp),%rax
    movabs $922337203685477580,%rcx; cmp %rcx,%rax; ja ce_die
    jne 4f; cmp $7,%r14; ja ce_die
4:  imul $10,%rax; add %r14,%rax; mov %rax,-16(%rbp)
    jmp ce_atom_num_loop
ce_atom_num_done:
    cmpq $0,-8(%rbp); je ce_atom_name
    mov %r12,pp_ce_pos(%rip)
    call ce_peek; cmp $46,%rax; je ce_die
    movq $1,pp_ce_type(%rip); mov -16(%rbp),%rax; jmp ce_atom_ret
ce_atom_name:
    mov %r12,pp_ce_pos(%rip)
    mov pp_ce_buf(%rip),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 true; test %rax,%rax; jz 1f
    movq $2,pp_ce_type(%rip); mov $1,%rax; jmp ce_atom_ret
1:  mov pp_ce_buf(%rip),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 false; test %rax,%rax; jz 2f
    movq $2,pp_ce_type(%rip); xor %eax,%eax; jmp ce_atom_ret
2:  mov pp_ce_buf(%rip),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 cfg; test %rax,%rax; jz ce_atom_call
    cmp pp_ce_end(%rip),%r12; jae ce_die
    mov pp_ce_buf(%rip),%rdi; cmpb $33,(%rdi,%r12); jne ce_die
    lea 1(%r12),%rax; cmp pp_ce_end(%rip),%rax; jae ce_die
    cmpb $40,(%rdi,%rax); jne ce_die
    mov pp_ce_buf(%rip),%rdi; mov pp_ce_end(%rip),%rsi
    lea 1(%r12),%rdx; mov $40,%rcx; mov $16,%r8; call pp_balanced
    mov %rax,%r13
    mov pp_ce_buf(%rip),%rdi; lea 2(%r12),%rsi; lea -1(%r13),%rdx
    call pp_cfg_eval; mov %rax,%r14
    mov pp_ce_buf(%rip),%rdi; lea -1(%r13),%rsi; mov pp_cfg_pos(%rip),%rdx
    call pp_skip_ws; lea -1(%r13),%rcx; cmp %rcx,%rax; jne ce_die
    mov %r13,pp_ce_pos(%rip)
    movq $2,pp_ce_type(%rip); mov %r14,%rax; jmp ce_atom_ret
ce_atom_call:
    call ce_peek; cmp $40,%rax; jne ce_atom_var
    mov pp_ce_buf(%rip),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_find_cfn; cmp $0,%rax; jl ce_die
    mov %rax,%rdi; call ce_call; jmp ce_atom_ret
ce_atom_var:
    mov pp_ce_buf(%rip),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call ce_env_find; cmp $0,%rax; jl ce_atom_const
    lea pp_region+1286144(%rip),%rcx; imul $32,%rax; add %rax,%rcx
    mov 24(%rcx),%rax; mov %rax,pp_ce_type(%rip)
    cmpq $0,pp_validate(%rip); jne ce_atom_zero
    mov 16(%rcx),%rax; jmp ce_atom_ret
ce_atom_const:
    mov pp_ce_buf(%rip),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_find_const; cmp $0,%rax; jl ce_atom_unknown
    lea pp_region+1171456(%rip),%rcx; imul $48,%rax; add %rax,%rcx
    mov 24(%rcx),%rax; mov %rax,pp_ce_type(%rip)
    cmpq $0,pp_validate(%rip); jne ce_atom_zero
    mov 16(%rcx),%rax; jmp ce_atom_ret
ce_atom_unknown:
    cmpq $0,pp_validate(%rip); je ce_die
    movq $1,pp_ce_type(%rip)
ce_atom_zero:
    xor %eax,%eax
ce_atom_ret:
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx
    leave; ret
ce_call: # rdi cidx; ce_pos at '('
    push %rbp; mov %rsp,%rbp; sub $80,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,%rbx
    lea pp_region+1196032(%rip),%rax; mov %rbx,%rcx; imul $192,%rcx
    add %rcx,%rax; mov %rax,-8(%rbp)
    incq pp_ce_pos(%rip)
    mov pp_env_n(%rip),%r12
    lea 6(%r12),%rax; cmp $512,%rax; ja ce_die
    xor %rcx,%rcx
1:  cmp $6,%rcx; jae 2f
    lea pp_region+1286144(%rip),%rax; lea (%r12,%rcx),%rdx; imul $32,%rdx
    add %rdx,%rax; movq $0,(%rax); movq $0,8(%rax)
    inc %rcx; jmp 1b
2:  lea 6(%r12),%rax; mov %rax,pp_env_n(%rip)
    xor %r13,%r13
    call ce_peek; cmp $41,%rax; je ce_call_args_done
ce_call_arg_loop:
    cmp $6,%r13; jae ce_die
    mov $1,%rdi; call ce_expr
    lea pp_region+1286144(%rip),%rcx; lea (%r12,%r13),%rdx; imul $32,%rdx
    add %rdx,%rcx; mov %rax,16(%rcx)
    mov pp_ce_type(%rip),%rax; mov %rax,24(%rcx)
    inc %r13
    call ce_peek; cmp $44,%rax; jne ce_call_args_done
    incq pp_ce_pos(%rip); jmp ce_call_arg_loop
ce_call_args_done:
    call ce_peek; cmp $41,%rax; jne ce_die
    incq pp_ce_pos(%rip)
    mov %r12,pp_env_n(%rip)
    mov -8(%rbp),%rax; cmp 16(%rax),%r13; jne ce_die
    mov 24(%rax),%rax; mov %rax,pp_ce_type(%rip)
    cmpq $0,pp_validate(%rip); jne ce_call_zero
    xor %r14,%r14
1:  cmp %r13,%r14; jae 2f
    lea pp_region+1286144(%rip),%rax; lea (%r12,%r14),%rcx; imul $32,%rcx
    add %rcx,%rax; mov 24(%rax),%rax
    mov -8(%rbp),%rcx; mov %r14,%rdx; imul $24,%rdx
    cmp 72(%rcx,%rdx),%rax; jne ce_die
    inc %r14; jmp 1b
2:  incq pp_cfn_depth(%rip); cmpq $128,pp_cfn_depth(%rip); ja ce_die
    mov pp_ce_buf(%rip),%rax; mov %rax,-16(%rbp)
    mov pp_ce_pos(%rip),%rax; mov %rax,-24(%rbp)
    mov pp_ce_end(%rip),%rax; mov %rax,-32(%rbp)
    mov pp_env_n(%rip),%rax; mov %rax,-40(%rbp)
    mov %r12,pp_env_n(%rip)
    xor %r14,%r14
3:  cmp %r13,%r14; jae 4f
    lea pp_region+1286144(%rip),%rax; lea (%r12,%r14),%rcx; imul $32,%rcx
    add %rcx,%rax; mov 16(%rax),%r15
    mov -8(%rbp),%rax; mov %r14,%rcx; imul $24,%rcx
    mov 56(%rax,%rcx),%rdi; mov 64(%rax,%rcx),%rsi
    mov %r15,%rdx; mov 72(%rax,%rcx),%rcx; call ce_env_push
    inc %r14; jmp 3b
4:  mov -8(%rbp),%rax; mov 40(%rax),%rax; mov %rax,pp_ce_buf(%rip)
    movq $0,pp_ce_pos(%rip)
    mov -8(%rbp),%rax; mov 48(%rax),%rax; mov %rax,pp_ce_end(%rip)
    movq $0,pp_exec_sig(%rip)
    mov pp_ce_end(%rip),%rdi; call ce_block
    mov pp_exec_sig(%rip),%r14; mov pp_exec_val(%rip),%r15
    mov pp_exec_type(%rip),%rax; mov %rax,-48(%rbp)
    mov -16(%rbp),%rax; mov %rax,pp_ce_buf(%rip)
    mov -24(%rbp),%rax; mov %rax,pp_ce_pos(%rip)
    mov -32(%rbp),%rax; mov %rax,pp_ce_end(%rip)
    mov -40(%rbp),%rax; mov %rax,pp_env_n(%rip)
    decq pp_cfn_depth(%rip)
    cmp $1,%r14; jne ce_die
    mov -8(%rbp),%rax; mov 24(%rax),%rax; cmp -48(%rbp),%rax; jne ce_die
    mov %rax,pp_ce_type(%rip); mov %r15,%rax; jmp ce_call_ret
ce_call_zero:
    xor %eax,%eax
ce_call_ret:
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx
    leave; ret
ce_block: # rdi bound
    push %rbx; push %r12
    mov %rdi,%rbx; mov pp_env_n(%rip),%r12
1:  call ce_skip
    cmp %rbx,pp_ce_pos(%rip); jae 9f
    cmpq $0,pp_exec_sig(%rip); jne 9f
    incq pp_ce_steps(%rip); cmpq $10000000,pp_ce_steps(%rip); ja ce_die
    mov %rbx,%rdi; call ce_stmt; jmp 1b
9:  mov %r12,pp_env_n(%rip)
    pop %r12; pop %rbx; ret
ce_expect: # rdi char
    push %rbx; mov %rdi,%rbx
    call ce_peek; cmp %rbx,%rax; jne ce_die
    incq pp_ce_pos(%rip); pop %rbx; ret
ce_braced: # rdi exec
    push %rbx; push %r12; push %r13
    mov %rdi,%rbx
    call ce_peek; cmp $123,%rax; jne ce_die
    mov pp_ce_pos(%rip),%r12
    mov pp_ce_buf(%rip),%rdi; mov pp_ce_end(%rip),%rsi; mov %r12,%rdx
    mov $123,%rcx; mov $17,%r8; call pp_balanced; mov %rax,%r13
    test %rbx,%rbx; jz 1f
    lea 1(%r12),%rax; mov %rax,pp_ce_pos(%rip)
    lea -1(%r13),%rdi; call ce_block
1:  mov %r13,pp_ce_pos(%rip)
    pop %r13; pop %r12; pop %rbx; ret
ce_stmt: # rdi bound
    push %rbp; mov %rsp,%rbp; sub $96,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,-8(%rbp)
    call ce_peek; cmp $123,%rax; jne ce_stmt_ident
    mov $1,%rdi; call ce_braced; jmp ce_stmt_ret
ce_stmt_ident:
    mov pp_ce_pos(%rip),%rbx
    mov pp_ce_buf(%rip),%rdi; mov pp_ce_end(%rip),%rsi; mov %rbx,%rdx
    call pp_ident_end; mov %rax,%r12
    cmp %rbx,%r12; je ce_die
    mov pp_ce_buf(%rip),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 let; test %rax,%rax; jnz ce_stmt_let
    mov pp_ce_buf(%rip),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 return; test %rax,%rax; jnz ce_stmt_return
    mov pp_ce_buf(%rip),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 if; test %rax,%rax; jnz ce_stmt_if
    mov pp_ce_buf(%rip),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 while; test %rax,%rax; jnz ce_stmt_while
    mov pp_ce_buf(%rip),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 break; test %rax,%rax; jnz ce_stmt_break
    mov pp_ce_buf(%rip),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 continue; test %rax,%rax; jnz ce_stmt_continue
    jmp ce_stmt_assign
ce_stmt_let:
    mov %r12,pp_ce_pos(%rip); call ce_skip
    mov pp_ce_pos(%rip),%r13
    mov pp_ce_buf(%rip),%rdi; mov pp_ce_end(%rip),%rsi; mov %r13,%rdx
    call pp_ident_end; mov %rax,%r14
    mov pp_ce_buf(%rip),%rdi; mov %r13,%rsi; mov %r14,%rdx; sub %r13,%rdx
    PPKW3 mut; test %rax,%rax; jz 1f
    mov %r14,pp_ce_pos(%rip); call ce_skip
    mov pp_ce_pos(%rip),%r13
    mov pp_ce_buf(%rip),%rdi; mov pp_ce_end(%rip),%rsi; mov %r13,%rdx
    call pp_ident_end; mov %rax,%r14
1:  cmp %r13,%r14; je ce_die
    mov pp_ce_buf(%rip),%rdi; mov %r13,%rsi; mov %r14,%rdx; sub %r13,%rdx
    call pp_is_any_kw; test %rax,%rax; jnz ce_die
    mov %r14,pp_ce_pos(%rip)
    movq $0,-16(%rbp)
    call ce_peek; cmp $58,%rax; jne 2f
    incq pp_ce_pos(%rip); call ce_skip
    mov pp_ce_pos(%rip),%r15
    mov pp_ce_buf(%rip),%rdi; mov pp_ce_end(%rip),%rsi; mov %r15,%rdx
    call pp_ident_end; mov %rax,-24(%rbp)
    mov pp_ce_buf(%rip),%rdi; mov %r15,%rsi; mov -24(%rbp),%rdx; sub %r15,%rdx
    call pp_scalar_type; mov %rax,-16(%rbp)
    cmp $0,%rax; je ce_die; cmp $3,%rax; je ce_die
    mov -24(%rbp),%rax; mov %rax,pp_ce_pos(%rip)
2:  mov $61,%rdi; call ce_expect
    mov $1,%rdi; call ce_expr; mov %rax,%r15
    cmpq $0,-16(%rbp); je 3f
    cmpq $0,pp_validate(%rip); jne 3f
    mov -16(%rbp),%rax; cmp pp_ce_type(%rip),%rax; jne ce_die
3:  mov $59,%rdi; call ce_expect
    mov pp_ce_buf(%rip),%rdi; mov %r13,%rsi; mov %r14,%rdx; sub %r13,%rdx
    call pp_arena_put
    mov %rax,%rdi; mov %r14,%rsi; sub %r13,%rsi
    mov %r15,%rdx; mov pp_ce_type(%rip),%rcx; call ce_env_push
    jmp ce_stmt_ret
ce_stmt_return:
    mov %r12,pp_ce_pos(%rip)
    mov $1,%rdi; call ce_expr; mov %rax,%r13
    mov $59,%rdi; call ce_expect
    movq $1,pp_saw_return(%rip)
    cmpq $0,pp_validate(%rip); jne ce_stmt_ret
    movq $1,pp_exec_sig(%rip); mov %r13,pp_exec_val(%rip)
    mov pp_ce_type(%rip),%rax; mov %rax,pp_exec_type(%rip)
    jmp ce_stmt_ret
ce_stmt_if:
    mov %r12,pp_ce_pos(%rip)
    mov $1,%rdi; call ce_expr; mov %rax,%r13
    cmpq $0,pp_validate(%rip); jne 1f
    cmpq $2,pp_ce_type(%rip); jne ce_die
1:  movq $0,-16(%rbp); movq $0,-24(%rbp)
    cmpq $0,pp_validate(%rip); je 2f
    movq $1,-16(%rbp); movq $1,-24(%rbp); jmp 3f
2:  test %r13,%r13; jz 21f; movq $1,-16(%rbp); jmp 3f
21: movq $1,-24(%rbp)
3:  mov -16(%rbp),%rdi; call ce_braced
    call ce_skip
    mov pp_ce_pos(%rip),%r13
    mov pp_ce_buf(%rip),%rdi; mov pp_ce_end(%rip),%rsi; mov %r13,%rdx
    call pp_ident_end; mov %rax,%r14
    mov pp_ce_buf(%rip),%rdi; mov %r13,%rsi; mov %r14,%rdx; sub %r13,%rdx
    PPKW3 else; test %rax,%rax; jz ce_stmt_ret
    mov %r14,pp_ce_pos(%rip); call ce_skip
    mov pp_ce_pos(%rip),%r13
    mov pp_ce_buf(%rip),%rdi; mov pp_ce_end(%rip),%rsi; mov %r13,%rdx
    call pp_ident_end; mov %rax,%r14
    mov pp_ce_buf(%rip),%rdi; mov %r13,%rsi; mov %r14,%rdx; sub %r13,%rdx
    PPKW3 if; test %rax,%rax; jz 4f
    cmpq $0,-24(%rbp); je 5f
    mov -8(%rbp),%rdi; call ce_stmt; jmp ce_stmt_ret
5:  incq pp_validate(%rip)
    mov -8(%rbp),%rdi; call ce_stmt
    decq pp_validate(%rip); jmp ce_stmt_ret
4:  mov -24(%rbp),%rdi; call ce_braced; jmp ce_stmt_ret
ce_stmt_while:
    mov %r12,pp_ce_pos(%rip)
    mov pp_ce_pos(%rip),%r13
    movq $0,-16(%rbp)
ce_while_loop:
    mov %r13,pp_ce_pos(%rip)
    mov $1,%rdi; call ce_expr; mov %rax,%r14
    cmpq $0,pp_validate(%rip); jne 1f
    cmpq $2,pp_ce_type(%rip); jne ce_die
1:  mov pp_ce_pos(%rip),%r15
    xor %rdi,%rdi
    cmpq $0,pp_validate(%rip); je 2f; mov $1,%rdi; jmp 3f
2:  test %r14,%r14; jz 3f; mov $1,%rdi
3:  mov %rdi,-24(%rbp)
    mov %r15,pp_ce_pos(%rip)
    call ce_braced
    incq -16(%rbp); cmpq $1000000,-16(%rbp); ja ce_die
    cmpq $0,pp_validate(%rip); jne ce_stmt_ret
    cmpq $2,pp_exec_sig(%rip); jne 4f
    movq $0,pp_exec_sig(%rip); jmp ce_stmt_ret
4:  cmpq $3,pp_exec_sig(%rip); jne 5f
    movq $0,pp_exec_sig(%rip)
5:  cmpq $1,pp_exec_sig(%rip); je ce_stmt_ret
    cmpq $0,-24(%rbp); je ce_stmt_ret
    jmp ce_while_loop
ce_stmt_break:
    mov %r12,pp_ce_pos(%rip)
    mov $59,%rdi; call ce_expect
    cmpq $0,pp_validate(%rip); jne ce_stmt_ret
    movq $2,pp_exec_sig(%rip); jmp ce_stmt_ret
ce_stmt_continue:
    mov %r12,pp_ce_pos(%rip)
    mov $59,%rdi; call ce_expect
    cmpq $0,pp_validate(%rip); jne ce_stmt_ret
    movq $3,pp_exec_sig(%rip); jmp ce_stmt_ret
ce_stmt_assign:
    mov pp_ce_buf(%rip),%rdi; mov pp_ce_end(%rip),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%r13
    movq $-1,-16(%rbp)
    cmp pp_ce_end(%rip),%r13; jae ce_stmt_expr
    mov pp_ce_buf(%rip),%rdi; movzbq (%rdi,%r13),%rax
    cmp $61,%rax; jne 1f
    lea 1(%r13),%rcx; cmp pp_ce_end(%rip),%rcx; jae 11f
    cmpb $61,(%rdi,%rcx); je 1f
11: movq $0,-16(%rbp); jmp 2f
1:  lea 1(%r13),%rcx; cmp pp_ce_end(%rip),%rcx; jae 2f
    cmpb $61,(%rdi,%rcx); jne 2f
    cmp $43,%rax; jne 12f; movq $1,-16(%rbp); jmp 2f
12: cmp $45,%rax; jne 13f; movq $2,-16(%rbp); jmp 2f
13: cmp $42,%rax; jne 14f; movq $3,-16(%rbp); jmp 2f
14: cmp $47,%rax; jne 15f; movq $4,-16(%rbp); jmp 2f
15: cmp $37,%rax; jne 2f; movq $5,-16(%rbp)
2:  cmpq $0,-16(%rbp); jl ce_stmt_expr
    mov pp_ce_buf(%rip),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call ce_env_find; cmp $0,%rax; jl ce_die
    mov %rax,%r14
    cmpq $0,-16(%rbp); jne 3f
    lea 1(%r13),%rax; mov %rax,pp_ce_pos(%rip); jmp 4f
3:  lea 2(%r13),%rax; mov %rax,pp_ce_pos(%rip)
4:  mov $1,%rdi; call ce_expr; mov %rax,%r15
    mov $59,%rdi; call ce_expect
    cmpq $0,pp_validate(%rip); jne ce_stmt_ret
    lea pp_region+1286144(%rip),%rcx; mov %r14,%rax; imul $32,%rax; add %rax,%rcx
    mov %rcx,-24(%rbp)
    cmpq $0,-16(%rbp); jne 5f
    mov 24(%rcx),%rax; cmp pp_ce_type(%rip),%rax; jne ce_die
    mov %r15,16(%rcx); jmp ce_stmt_ret
5:  mov -16(%rbp),%rdi; mov 16(%rcx),%rsi; mov 24(%rcx),%rdx
    mov %r15,%rcx; mov pp_ce_type(%rip),%r8; call ce_binop
    mov -24(%rbp),%rcx; mov %rax,16(%rcx); jmp ce_stmt_ret
ce_stmt_expr:
    mov %rbx,pp_ce_pos(%rip)
    mov $1,%rdi; call ce_expr
    mov $59,%rdi; call ce_expect
ce_stmt_ret:
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx
    leave; ret
pp_macro_def: # rdi buf rsi i rdx end rcx is_rules -> rax ni; pp_pend_priv
    push %rbp; mov %rsp,%rbp; sub $96,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp)
    mov %rdi,pp_buf(%rip); mov %rsi,pp_i(%rip); movq $0,pp_seg_base(%rip)
    cmpq $0,-32(%rbp); je 1f
    cmpq $0,-32(%rbp); je 1f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rcx
    cmp -24(%rbp),%rcx; jae pp_macro_die
    cmpb $33,(%rdi,%rcx); jne pp_macro_die
    incq -16(%rbp)
1:  mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov -16(%rbp),%rdx
    call pp_skip_ws; mov %rax,%rbx
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %rbx,%rdx
    call pp_ident_end; mov %rax,%r12
    cmp %rbx,%r12; je pp_macro_die
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_is_any_kw; test %rax,%rax; jnz pp_macro_die
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_find_macro; cmp $0,%rax; jge pp_macro_die
    cmpq $256,pp_macro_n(%rip); jae pp_out_big
    lea pp_region+1056768(%rip),%r13
    mov pp_macro_n(%rip),%rax; imul $64,%rax; add %rax,%r13
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_arena_put; mov %rax,(%r13)
    mov %r12,%rax; sub %rbx,%rax; mov %rax,8(%r13)
    movq $-1,16(%r13)
    cmpq $0,pp_pend_priv(%rip); je 2f
    mov pp_fileid(%rip),%rax; mov %rax,16(%r13)
2:  mov pp_arm_n(%rip),%rax; mov %rax,24(%r13)
    movq $0,32(%r13)
    incq pp_macro_n(%rip)
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%r14
    cmp -24(%rbp),%r14; jae pp_macro_die
    mov -8(%rbp),%rdi; cmpb $123,(%rdi,%r14); jne pp_macro_die
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r14,%rdx
    mov $123,%rcx; mov $15,%r8; call pp_balanced; mov %rax,%r15
    lea 1(%r14),%rbx
pp_macro_arm_loop:
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %rbx,%rdx
    call pp_skip_ws; mov %rax,%rbx
    lea -1(%r15),%rax; cmp %rax,%rbx; jae pp_macro_arms_done
    cmpq $1024,pp_arm_n(%rip); jae pp_out_big
    lea pp_region+1073152(%rip),%r13
    mov pp_arm_n(%rip),%rax; imul $96,%rax; add %rax,%r13
    movq $0,16(%r13)
    cmp -24(%rbp),%rbx; jae pp_macro_die
    mov -8(%rbp),%rdi; cmpb $40,(%rdi,%rbx); jne pp_macro_die
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %rbx,%rdx
    mov $40,%rcx; mov $15,%r8; call pp_balanced; mov %rax,-40(%rbp)
    lea 1(%rbx),%r12
pp_macro_param_loop:
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%r12
    mov -40(%rbp),%rax; dec %rax; cmp %rax,%r12; jae pp_macro_params_done
    mov -8(%rbp),%rdi; cmpb $36,(%rdi,%r12); jne pp_macro_die
    lea 1(%r12),%r12
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r12,%rdx
    call pp_ident_end; mov %rax,-48(%rbp)
    cmp %r12,-48(%rbp); je pp_macro_die
    cmpq $4,16(%r13); jae pp_macro_die
    mov -8(%rbp),%rdi; mov %r12,%rsi; mov -48(%rbp),%rdx; sub %r12,%rdx
    call pp_arena_put
    mov 16(%r13),%rcx; imul $16,%rcx; mov %rax,24(%r13,%rcx)
    mov -48(%rbp),%rax; sub %r12,%rax; mov %rax,32(%r13,%rcx)
    incq 16(%r13)
    mov -48(%rbp),%r12
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%r12
    cmp -24(%rbp),%r12; jae pp_macro_die
    mov -8(%rbp),%rdi; cmpb $58,(%rdi,%r12); jne 1f
    lea 1(%r12),%rdx; mov -8(%rbp),%rdi; mov -24(%rbp),%rsi
    call pp_skip_ws; mov %rax,%r12
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r12,%rdx
    call pp_ident_end; mov %rax,%r12
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%r12
1:  cmp -24(%rbp),%r12; jae pp_macro_die
    mov -8(%rbp),%rdi; cmpb $44,(%rdi,%r12); jne pp_macro_param_loop
    inc %r12; jmp pp_macro_param_loop
pp_macro_params_done:
    mov -40(%rbp),%rbx
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %rbx,%rdx
    call pp_skip_ws; mov %rax,%rbx
    lea 1(%rbx),%rax; cmp -24(%rbp),%rax; jae pp_macro_die
    mov -8(%rbp),%rdi
    cmpb $61,(%rdi,%rbx); jne pp_macro_die
    cmpb $62,(%rdi,%rax); jne pp_macro_die
    lea 2(%rbx),%rdx; mov -8(%rbp),%rdi; mov -24(%rbp),%rsi
    call pp_skip_ws; mov %rax,%rbx
    cmp -24(%rbp),%rbx; jae pp_macro_die
    mov -8(%rbp),%rdi; cmpb $123,(%rdi,%rbx); jne pp_macro_die
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %rbx,%rdx
    mov $123,%rcx; mov $15,%r8; call pp_balanced; mov %rax,-40(%rbp)
    lea 1(%rbx),%rax
    mov -8(%rbp),%rdi; mov %rax,%rsi; mov -40(%rbp),%rdx
    sub %rax,%rdx; dec %rdx; call pp_arena_put
    mov %rax,(%r13)
    mov -40(%rbp),%rax; sub %rbx,%rax; sub $2,%rax; mov %rax,8(%r13)
    incq pp_arm_n(%rip)
    lea pp_region+1056768(%rip),%rax
    mov pp_macro_n(%rip),%rcx; dec %rcx; imul $64,%rcx; add %rcx,%rax
    incq 32(%rax)
    mov -40(%rbp),%rbx
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %rbx,%rdx
    call pp_skip_ws; mov %rax,%rbx
    cmp -24(%rbp),%rbx; jae pp_macro_arm_loop
    mov -8(%rbp),%rdi; cmpb $59,(%rdi,%rbx); jne pp_macro_arm_loop
    inc %rbx; jmp pp_macro_arm_loop
pp_macro_arms_done:
    lea pp_region+1056768(%rip),%rax
    mov pp_macro_n(%rip),%rcx; dec %rcx; imul $64,%rcx; add %rcx,%rax
    cmpq $0,32(%rax); je pp_macro_die
    mov %r15,%rax; jmp pp_macro_ret
pp_macro_die:
    mov -8(%rbp),%rax; mov %rax,pp_buf(%rip)
    mov -16(%rbp),%rax; mov %rax,pp_i(%rip); movq $0,pp_seg_base(%rip)
    mov $15,%rdi; call pp_die
pp_macro_ret:
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx
    leave; ret
pp_macro_invoke: # rdi buf rsi ns rdx ne rcx end -> rax close; emits expansion
    push %rbp; mov %rsp,%rbp; sub $96,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp)
    mov %rdi,pp_buf(%rip); mov %rsi,pp_i(%rip); movq $0,pp_seg_base(%rip)
    mov %rdi,%rdi; mov %rsi,%rsi; mov %rdx,%rdx; sub %rsi,%rdx
    call pp_find_macro; cmp $0,%rax; jl pp_invoke_die
    lea pp_region+1056768(%rip),%r13; imul $64,%rax; add %rax,%r13
    mov %r13,-40(%rbp)
    mov -8(%rbp),%rdi; mov -32(%rbp),%rsi
    mov -24(%rbp),%rdx; inc %rdx
    mov $40,%rcx; mov $15,%r8; call pp_balanced; mov %rax,%r15
    movq $0,-48(%rbp)
    mov -24(%rbp),%rax; add $2,%rax; mov %rax,%rbx
    mov -8(%rbp),%rdi; mov -32(%rbp),%rsi; mov %rbx,%rdx
    call pp_skip_ws; mov %rax,%rbx
    lea -1(%r15),%rax; cmp %rax,%rbx; jae pp_invoke_args_done
pp_invoke_arg_loop:
    cmpq $4,-48(%rbp); jae pp_invoke_die
    mov %rbx,-56(%rbp); movq $0,-64(%rbp)
pp_invoke_scan:
    lea -1(%r15),%rax; cmp %rax,%rbx; jae pp_invoke_arg_done
    mov -8(%rbp),%rdi; movzbq (%rdi,%rbx),%rcx
    cmp $34,%rcx; je pp_invoke_str
    cmp $40,%rcx; je pp_invoke_open
    cmp $123,%rcx; je pp_invoke_open
    cmp $91,%rcx; je pp_invoke_open
    cmp $41,%rcx; je pp_invoke_close
    cmp $125,%rcx; je pp_invoke_close
    cmp $93,%rcx; je pp_invoke_close
    cmp $44,%rcx; jne pp_invoke_next
    cmpq $0,-64(%rbp); je pp_invoke_arg_done
    jmp pp_invoke_next
pp_invoke_open:
    incq -64(%rbp); jmp pp_invoke_next
pp_invoke_close:
    decq -64(%rbp); jmp pp_invoke_next
pp_invoke_str:
    inc %rbx
1:  lea -1(%r15),%rax; cmp %rax,%rbx; jae pp_invoke_scan
    mov -8(%rbp),%rdi; movzbq (%rdi,%rbx),%rcx; inc %rbx
    cmp $92,%rcx; jne 2f; inc %rbx; jmp 1b
2:  cmp $34,%rcx; jne 1b; jmp pp_invoke_scan
pp_invoke_next:
    inc %rbx; jmp pp_invoke_scan
pp_invoke_arg_done:
    lea pp_region+1302528(%rip),%rax
    mov -48(%rbp),%rcx; imul $48,%rcx; add %rcx,%rax
    mov -8(%rbp),%rcx; mov %rcx,(%rax)
    mov -56(%rbp),%rcx; mov %rcx,8(%rax)
    mov %rbx,%rcx; sub -56(%rbp),%rcx; mov %rcx,16(%rax)
    incq -48(%rbp)
    lea -1(%r15),%rax; cmp %rax,%rbx; jae pp_invoke_args_done
    inc %rbx; jmp pp_invoke_arg_loop
pp_invoke_args_done:
    mov -40(%rbp),%r13
    movq $-1,-56(%rbp); xor %r12,%r12
1:  cmp 32(%r13),%r12; jae 2f
    lea pp_region+1073152(%rip),%rax
    mov 24(%r13),%rcx; add %r12,%rcx; imul $96,%rcx; add %rcx,%rax
    mov 16(%rax),%rcx; cmp -48(%rbp),%rcx; jne 3f
    mov %rax,-56(%rbp); jmp 2f
3:  inc %r12; jmp 1b
2:  cmpq $0,-56(%rbp); jl pp_invoke_die
    cmpq $32,pp_macro_depth(%rip); jae pp_invoke_die
    lea pp_region+1310720(%rip),%rbx
    mov pp_macro_depth(%rip),%rax; imul $65536,%rax; add %rax,%rbx
    mov %rbx,-64(%rbp); movq $0,-72(%rbp)
    mov -56(%rbp),%r13
    xor %r12,%r12
pp_invoke_body_loop:
    cmp 8(%r13),%r12; jae pp_invoke_body_done
    mov (%r13),%rdi; movzbq (%rdi,%r12),%rcx
    cmp $36,%rcx; jne pp_invoke_copy1
    lea 1(%r12),%rax
    mov (%r13),%rdi; mov 8(%r13),%rsi; lea 1(%r12),%rdx
    call pp_ident_end; mov %rax,-80(%rbp)
    cmp %rax,%r12; jae pp_invoke_copy1
    lea 1(%r12),%rax; cmp -80(%rbp),%rax; je pp_invoke_copy1
    movq $-1,-88(%rbp); xor %r14,%r14
1:  cmp 16(%r13),%r14; jae 2f
    mov %r14,%rcx; imul $16,%rcx
    mov (%r13),%rdi; lea 1(%r12),%rsi
    mov -80(%rbp),%rdx; sub %r12,%rdx; dec %rdx
    mov 24(%r13,%rcx),%rcx; mov %rcx,-96(%rbp)
    mov %r14,%rcx; imul $16,%rcx; mov 32(%r13,%rcx),%r8
    mov -96(%rbp),%rcx; call pp_name_eq
    test %rax,%rax; jz 3f; mov %r14,-88(%rbp); jmp 2f
3:  inc %r14; jmp 1b
2:  cmpq $0,-88(%rbp); jl pp_invoke_copy1
    lea pp_region+1302528(%rip),%rax
    mov -88(%rbp),%rcx; imul $48,%rcx; add %rcx,%rax
    mov %rax,-96(%rbp)
    xor %r14,%r14
4:  mov -96(%rbp),%rax; cmp 16(%rax),%r14; jae 5f
    cmpq $65536,-72(%rbp); jae pp_invoke_die
    mov (%rax),%rdi; add 8(%rax),%rdi; movzbq (%rdi,%r14),%rcx
    mov -64(%rbp),%rax; add -72(%rbp),%rax; mov %cl,(%rax)
    incq -72(%rbp); inc %r14; jmp 4b
5:  mov -80(%rbp),%r12; jmp pp_invoke_body_loop
pp_invoke_copy1:
    cmpq $65536,-72(%rbp); jae pp_invoke_die
    mov (%r13),%rdi; movzbq (%rdi,%r12),%rcx
    mov -64(%rbp),%rax; add -72(%rbp),%rax; mov %cl,(%rax)
    incq -72(%rbp); inc %r12; jmp pp_invoke_body_loop
pp_invoke_body_done:
    incq pp_macro_depth(%rip)
    mov -64(%rbp),%rdi; xor %rsi,%rsi; mov -72(%rbp),%rdx
    call pp_scan_range
    decq pp_macro_depth(%rip)
    mov %r15,%rax; jmp pp_invoke_ret
pp_invoke_die:
    mov -8(%rbp),%rax; mov %rax,pp_buf(%rip)
    mov -16(%rbp),%rax; mov %rax,pp_i(%rip); movq $0,pp_seg_base(%rip)
    mov $15,%rdi; call pp_die
pp_invoke_ret:
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx
    leave; ret
pp_const_item: # rdi buf rsi i rdx end -> rax ni; pp_pend_priv
    push %rbp; mov %rsp,%rbp; sub $80,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rdi,pp_buf(%rip); mov %rsi,pp_i(%rip); movq $0,pp_seg_base(%rip)
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov -16(%rbp),%rdx
    call pp_skip_ws; mov %rax,%rbx
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %rbx,%rdx
    call pp_ident_end; mov %rax,%r12
    cmp %rbx,%r12; je pp_const_die
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_is_any_kw; test %rax,%rax; jnz pp_const_die
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_find_const; cmp $0,%rax; jge pp_const_die
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_find_cfn; cmp $0,%rax; jge pp_const_die
    movq $0,-32(%rbp)
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%r13
    cmp -24(%rbp),%r13; jae pp_const_die
    mov -8(%rbp),%rdi; cmpb $58,(%rdi,%r13); jne 1f
    lea 1(%r13),%rdx; mov -8(%rbp),%rdi; mov -24(%rbp),%rsi
    call pp_skip_ws; mov %rax,%r13
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r13,%rdx
    call pp_ident_end; mov %rax,%r14
    mov -8(%rbp),%rdi; mov %r13,%rsi; mov %r14,%rdx; sub %r13,%rdx
    call pp_scalar_type; mov %rax,-32(%rbp)
    cmp $0,%rax; je pp_const_die; cmp $3,%rax; je pp_const_die
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r14,%rdx
    call pp_skip_ws; mov %rax,%r13
1:  cmp -24(%rbp),%r13; jae pp_const_die
    mov -8(%rbp),%rdi; cmpb $61,(%rdi,%r13); jne pp_const_die
    lea 1(%r13),%rax; mov %rax,pp_ce_pos(%rip)
    mov -8(%rbp),%rax; mov %rax,pp_ce_buf(%rip)
    mov -24(%rbp),%rax; mov %rax,pp_ce_end(%rip)
    movq $0,pp_validate(%rip)
    mov $1,%rdi; call ce_expr; mov %rax,%r15
    cmpq $0,-32(%rbp); je 2f
    mov -32(%rbp),%rax; cmp pp_ce_type(%rip),%rax; jne pp_const_die
2:  call ce_peek; cmp $59,%rax; jne pp_const_die
    incq pp_ce_pos(%rip)
    cmpq $512,pp_const_n(%rip); jae pp_out_big
    lea pp_region+1171456(%rip),%r13
    mov pp_const_n(%rip),%rax; imul $48,%rax; add %rax,%r13
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_arena_put; mov %rax,(%r13)
    mov %r12,%rax; sub %rbx,%rax; mov %rax,8(%r13)
    mov %r15,16(%r13)
    mov pp_ce_type(%rip),%rax; mov %rax,24(%r13)
    movq $-1,32(%r13)
    cmpq $0,pp_pend_priv(%rip); je 3f
    mov pp_fileid(%rip),%rax; mov %rax,32(%r13)
3:  movq $0,40(%r13); incq pp_const_n(%rip)
    mov pp_ce_pos(%rip),%rax; jmp pp_const_ret
pp_const_die:
    mov -8(%rbp),%rax; mov %rax,pp_buf(%rip)
    mov -16(%rbp),%rax; mov %rax,pp_i(%rip); movq $0,pp_seg_base(%rip)
    mov $17,%rdi; call pp_die
pp_const_ret:
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx
    leave; ret
pp_emit_mangled: # rdi buf rsi off rdx len
    push %rbx; push %r12; push %r13
    mov %rdi,%rbx; mov %rsi,%r12; mov %rdx,%r13
    lea pp_s_privpre(%rip),%rdi; call pp_out_s
    mov pp_fileid(%rip),%rdi; call pp_out_num
    mov $95,%rdi; call pp_out_c
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; call pp_out_n
    pop %r13; pop %r12; pop %rbx; ret
pp_const_fn: # rdi buf rsi i rdx end -> rax ni; pp_pend_priv
    push %rbp; mov %rsp,%rbp; sub $112,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rdi,pp_buf(%rip); mov %rsi,pp_i(%rip); movq $0,pp_seg_base(%rip)
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov -16(%rbp),%rdx
    call pp_skip_ws; mov %rax,%rbx
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %rbx,%rdx
    call pp_ident_end; mov %rax,%rbx
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %rbx,%rdx
    call pp_skip_ws; mov %rax,%rbx
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %rbx,%rdx
    call pp_ident_end; mov %rax,%r12
    cmp %rbx,%r12; je pp_cfn_die
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_is_any_kw; test %rax,%rax; jnz pp_cfn_die
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_find_cfn; cmp $0,%rax; jge pp_cfn_die
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_find_const; cmp $0,%rax; jge pp_cfn_die
    cmpq $256,pp_cfn_n(%rip); jae pp_out_big
    lea pp_region+1196032(%rip),%r13
    mov pp_cfn_n(%rip),%rax; imul $192,%rax; add %rax,%r13
    mov %r13,-32(%rbp)
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_arena_put; mov %rax,(%r13)
    mov %r12,%rax; sub %rbx,%rax; mov %rax,8(%r13)
    movq $0,16(%r13); movq $0,24(%r13)
    movq $-1,32(%r13)
    cmpq $0,pp_pend_priv(%rip); je 1f
    mov pp_fileid(%rip),%rax; mov %rax,32(%r13)
1:  incq pp_cfn_n(%rip)
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%r14
    cmp -24(%rbp),%r14; jae pp_cfn_die
    mov -8(%rbp),%rdi; cmpb $40,(%rdi,%r14); jne pp_cfn_die
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r14,%rdx
    mov $40,%rcx; mov $17,%r8; call pp_balanced; mov %rax,-40(%rbp)
    lea 1(%r14),%r15
pp_cfn_param_loop:
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r15,%rdx
    call pp_skip_ws; mov %rax,%r15
    mov -40(%rbp),%rax; dec %rax; cmp %rax,%r15; jae pp_cfn_params_done
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r15,%rdx
    call pp_ident_end; mov %rax,-48(%rbp)
    cmp %r15,-48(%rbp); je pp_cfn_die
    mov -8(%rbp),%rdi; mov %r15,%rsi; mov -48(%rbp),%rdx; sub %r15,%rdx
    PPKW3 mut; test %rax,%rax; jz 2f
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov -48(%rbp),%rdx
    call pp_skip_ws; mov %rax,%r15
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r15,%rdx
    call pp_ident_end; mov %rax,-48(%rbp)
    cmp %r15,-48(%rbp); je pp_cfn_die
2:  mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov -48(%rbp),%rdx
    call pp_skip_ws; mov %rax,-56(%rbp)
    cmp -24(%rbp),%rax; jae pp_cfn_die
    mov -8(%rbp),%rdi; mov -56(%rbp),%rcx; cmpb $58,(%rdi,%rcx); jne pp_cfn_die
    mov -56(%rbp),%rdx; inc %rdx
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; call pp_skip_ws; mov %rax,-56(%rbp)
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov -56(%rbp),%rdx
    call pp_ident_end; mov %rax,-64(%rbp)
    mov -8(%rbp),%rdi; mov -56(%rbp),%rsi
    mov -64(%rbp),%rdx; sub -56(%rbp),%rdx; call pp_scalar_type
    cmp $0,%rax; je pp_cfn_die; cmp $3,%rax; je pp_cfn_die
    mov -32(%rbp),%r13; cmpq $6,16(%r13); jae pp_cfn_die
    mov %rax,-72(%rbp)
    mov -8(%rbp),%rdi; mov %r15,%rsi; mov -48(%rbp),%rdx; sub %r15,%rdx
    call pp_arena_put
    mov 16(%r13),%rcx; imul $24,%rcx
    mov %rax,56(%r13,%rcx)
    mov -48(%rbp),%rax; sub %r15,%rax; mov %rax,64(%r13,%rcx)
    mov -72(%rbp),%rax; mov %rax,72(%r13,%rcx)
    incq 16(%r13)
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov -64(%rbp),%rdx
    call pp_skip_ws; mov %rax,%r15
    cmp -24(%rbp),%r15; jae pp_cfn_param_loop
    mov -8(%rbp),%rdi; cmpb $44,(%rdi,%r15); jne pp_cfn_param_loop
    inc %r15; jmp pp_cfn_param_loop
pp_cfn_params_done:
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov -40(%rbp),%rdx
    call pp_skip_ws; mov %rax,%r14
    lea 1(%r14),%rax; cmp -24(%rbp),%rax; jae pp_cfn_die
    mov -8(%rbp),%rdi
    cmpb $45,(%rdi,%r14); jne pp_cfn_die
    cmpb $62,(%rdi,%rax); jne pp_cfn_die
    lea 2(%r14),%rdx; mov -8(%rbp),%rdi; mov -24(%rbp),%rsi
    call pp_skip_ws; mov %rax,%r14
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r14,%rdx
    call pp_ident_end; mov %rax,%r15
    mov -8(%rbp),%rdi; mov %r14,%rsi; mov %r15,%rdx; sub %r14,%rdx
    call pp_scalar_type
    cmp $0,%rax; je pp_cfn_die; cmp $3,%rax; je pp_cfn_die
    mov -32(%rbp),%r13; mov %rax,24(%r13)
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r15,%rdx
    call pp_skip_ws; mov %rax,%r14
    cmp -24(%rbp),%r14; jae pp_cfn_die
    mov -8(%rbp),%rdi; cmpb $123,(%rdi,%r14); jne pp_cfn_die
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r14,%rdx
    mov $123,%rcx; mov $17,%r8; call pp_balanced; mov %rax,-40(%rbp)
    lea 1(%r14),%rax
    mov -8(%rbp),%rdi; mov %rax,%rsi
    mov -40(%rbp),%rdx; sub %rax,%rdx; dec %rdx; call pp_arena_put
    mov -32(%rbp),%r13; mov %rax,40(%r13)
    mov -40(%rbp),%rax; sub %r14,%rax; sub $2,%rax; mov %rax,48(%r13)
    # validate body
    mov pp_env_n(%rip),%rax; mov %rax,-80(%rbp)
    xor %r15,%r15
1:  cmp 16(%r13),%r15; jae 2f
    mov %r15,%rcx; imul $24,%rcx
    mov 56(%r13,%rcx),%rdi; mov 64(%r13,%rcx),%rsi
    xor %rdx,%rdx; mov 72(%r13,%rcx),%rcx; call ce_env_push
    inc %r15; jmp 1b
2:  mov -32(%rbp),%r13
    mov 40(%r13),%rax; mov %rax,pp_ce_buf(%rip)
    movq $0,pp_ce_pos(%rip)
    mov 48(%r13),%rax; mov %rax,pp_ce_end(%rip)
    movq $1,pp_validate(%rip); movq $0,pp_exec_sig(%rip)
    movq $0,pp_saw_return(%rip)
    mov pp_ce_end(%rip),%rdi; call ce_block
    mov -80(%rbp),%rax; mov %rax,pp_env_n(%rip)
    movq $0,pp_validate(%rip)
    cmpq $0,pp_saw_return(%rip); je pp_cfn_die
    # emit fn
    lea pp_k_fn(%rip),%rdi; call pp_out_s
    mov $32,%rdi; call pp_out_c
    cmpq $0,pp_pend_priv(%rip); je 3f
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_emit_mangled; jmp 4f
3:  mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_out_n
4:  mov -8(%rbp),%rdi; mov %r12,%rsi; mov -40(%rbp),%rdx
    call pp_scan_range
    mov -40(%rbp),%rax; jmp pp_cfn_ret
pp_cfn_die:
    mov -8(%rbp),%rax; mov %rax,pp_buf(%rip)
    mov -16(%rbp),%rax; mov %rax,pp_i(%rip); movq $0,pp_seg_base(%rip)
    mov $17,%rdi; call pp_die
pp_cfn_ret:
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx
    leave; ret
pp_derive_helpers:
    cmpq $0,pp_dbg_emitted(%rip); jne 9f
    movq $1,pp_dbg_emitted(%rip)
    lea pp_s_dbg_helpers(%rip),%rdi; call pp_out_s
9:  ret
pp_field_class: # rdi buf rsi ts rdx te -> class 0..7, pp_tmp=struct idx
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,-8(%rbp); mov %rsi,%rbx; mov %rdx,%r12
    mov %rdi,%rdi; mov %rdx,%rsi; mov %rbx,%rdx; call pp_skip_ws
    mov %rax,%rbx
1:  cmp %rbx,%r12; jbe 2f
    mov -8(%rbp),%rdi; lea -1(%r12),%rax; movzbq (%rdi,%rax),%rcx
    cmp $32,%rcx; je 11f; cmp $9,%rcx; je 11f
    cmp $10,%rcx; je 11f; cmp $13,%rcx; jne 2f
11: dec %r12; jmp 1b
2:  mov %rbx,%r13
3:  cmp %r12,%r13; jae 4f
    mov -8(%rbp),%rdi; cmpb $60,(%rdi,%r13); je pp_fc_zero
    cmpb $91,(%rdi,%r13); je pp_fc_zero
    inc %r13; jmp 3b
4:  mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_scalar_type
    cmp $1,%rax; jne 41f; mov $1,%rax; jmp pp_fc_ret
41: cmp $2,%rax; jne 42f; mov $2,%rax; jmp pp_fc_ret
42: cmp $3,%rax; jne 5f; mov $3,%rax; jmp pp_fc_ret
5:  mov -8(%rbp),%rdi; cmpb $38,(%rdi,%rbx); jne 6f
    lea 1(%rbx),%rdx; mov -8(%rbp),%rdi; mov %r12,%rsi; call pp_skip_ws
    mov %rax,%r13
    mov -8(%rbp),%rdi; mov %r13,%rsi; mov %r12,%rdx; sub %r13,%rdx
    PPKW3 str; test %rax,%rax; jz pp_fc_zero
    mov $4,%rax; jmp pp_fc_ret
6:  mov -8(%rbp),%rdi; cmpb $42,(%rdi,%rbx); jne 7f
    mov $5,%rax; jmp pp_fc_ret
7:  mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_find_struct; cmp $0,%rax; jl pp_fc_zero
    mov %rax,pp_tmp(%rip)
    lea pp_region+1269760(%rip),%rcx; imul $32,%rax; add %rax,%rcx
    cmpq $0,24(%rcx); jne 8f; mov $6,%rax; jmp pp_fc_ret
8:  mov $7,%rax; jmp pp_fc_ret
pp_fc_zero:
    xor %eax,%eax
pp_fc_ret:
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx
    leave; ret
pp_derive_struct: # rdi buf rsi s rdx end -> rax after; pend flags
    push %rbp; mov %rsp,%rbp; sub $128,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rdi,pp_buf(%rip); mov %rsi,pp_i(%rip); movq $0,pp_seg_base(%rip)
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov -16(%rbp),%rdx
    call pp_skip_ws; mov %rax,%rbx
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %rbx,%rdx
    call pp_ident_end; mov %rax,%r12
    cmp %rbx,%r12; je pp_der_die
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%r13
    cmp -24(%rbp),%r13; jae pp_der_die
    mov -8(%rbp),%rdi; cmpb $60,(%rdi,%r13); je pp_der_die
    cmpb $123,(%rdi,%r13); jne pp_der_die
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r13,%rdx
    mov $123,%rcx; mov $19,%r8; call pp_balanced; mov %rax,%r14
    movq $0,-32(%rbp)
    lea 1(%r13),%r15
pp_der_field_loop:
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r15,%rdx
    call pp_skip_ws; mov %rax,%r15
    lea -1(%r14),%rax; cmp %rax,%r15; jae pp_der_fields_done
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r15,%rdx
    call pp_ident_end; mov %rax,-40(%rbp)
    mov -8(%rbp),%rdi; mov %r15,%rsi; mov -40(%rbp),%rdx; sub %r15,%rdx
    PPKW3 pub; test %rax,%rax; jnz pp_der_field_vis
    mov -8(%rbp),%rdi; mov %r15,%rsi; mov -40(%rbp),%rdx; sub %r15,%rdx
    PPKW3 priv; test %rax,%rax; jz pp_der_field_name
pp_der_field_vis:
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov -40(%rbp),%rdx
    call pp_skip_ws; mov %rax,%r15
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r15,%rdx
    call pp_ident_end; mov %rax,-40(%rbp)
pp_der_field_name:
    cmp %r15,-40(%rbp); je pp_der_die
    mov %r15,-80(%rbp)
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov -40(%rbp),%rdx
    call pp_skip_ws; mov %rax,-48(%rbp)
    cmp -24(%rbp),%rax; jae pp_der_die
    mov -8(%rbp),%rdi; mov -48(%rbp),%rcx; cmpb $58,(%rdi,%rcx); jne pp_der_die
    mov -48(%rbp),%rax; inc %rax; mov %rax,-56(%rbp)
    movq $0,-64(%rbp); mov -56(%rbp),%r15
pp_der_type_scan:
    lea -1(%r14),%rax; cmp %rax,%r15; jae pp_der_type_done
    mov -8(%rbp),%rdi; movzbq (%rdi,%r15),%rcx
    cmp $60,%rcx; jne 1f; incq -64(%rbp)
1:  cmp $62,%rcx; jne 2f; decq -64(%rbp)
2:  cmp $44,%rcx; jne 3f; cmpq $0,-64(%rbp); je pp_der_type_done
3:  inc %r15; jmp pp_der_type_scan
pp_der_type_done:
    cmpq $64,-32(%rbp); jae pp_der_die
    lea pp_region+1302528(%rip),%rax
    mov -32(%rbp),%rcx; imul $48,%rcx; add %rcx,%rax
    mov %rax,-72(%rbp)
    mov -80(%rbp),%rcx; mov %rcx,(%rax)
    mov %r15,8(%rax)
    mov -8(%rbp),%rdi; mov -56(%rbp),%rsi; mov %r15,%rdx
    call pp_field_class
    mov -72(%rbp),%rcx; mov %rax,16(%rcx)
    mov pp_tmp(%rip),%rax; mov %rax,24(%rcx)
    mov %r15,32(%rcx)
    mov -40(%rbp),%rax; mov %rax,40(%rcx)
    incq -32(%rbp)
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r15,%rdx
    call pp_skip_ws; mov %rax,%r15
    cmp -24(%rbp),%r15; jae pp_der_field_loop
    mov -8(%rbp),%rdi; cmpb $44,(%rdi,%r15); jne pp_der_field_loop
    inc %r15; jmp pp_der_field_loop
pp_der_fields_done:
    # field slot layout: 0 buf 8 fname_start... wait fname start lost;
    # stored: 0 buf, 8 type_end, 16 class, 24 struct idx, 32 type_end,
    # 40 fname_end. fname_start needs slot: reuse 8 (set below fix).
    jmp pp_der_validate
pp_der_validate:
    xor %r15,%r15
1:  cmp -32(%rbp),%r15; jae pp_der_emit
    lea pp_region+1302528(%rip),%rax; mov %r15,%rcx; imul $48,%rcx
    add %rcx,%rax; mov 16(%rax),%rcx
    test %rcx,%rcx; jz pp_der_die
    cmp $7,%rcx; jne 2f
    testq $6,pp_pend_derive(%rip); jnz pp_der_die
2:  cmp $6,%rcx; jne 3f
    lea pp_region+1269760(%rip),%rdx; mov 24(%rax),%r8; imul $32,%r8
    add %r8,%rdx; mov 16(%rdx),%rdx
    testq $1,pp_pend_derive(%rip); jz 21f
    test $1,%rdx; jz pp_der_die
21: testq $2,pp_pend_derive(%rip); jz 22f
    test $2,%rdx; jz pp_der_die
22: testq $4,pp_pend_derive(%rip); jz 3f
    test $4,%rdx; jz pp_der_die
3:  inc %r15; jmp 1b
pp_der_name_out: # caller frame: rbx name start r12 name end -8 buf
    cmpq $0,pp_pend_priv(%rip); je 1f
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    jmp pp_emit_mangled
1:  mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    jmp pp_out_n
    .macro PPFIELD
    mov -8(%rbp),%rdi; mov (%r13),%rsi; mov 40(%r13),%rdx; sub (%r13),%rdx
    call pp_out_n
    .endm
pp_der_emit:
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    xor %rcx,%rcx; mov pp_pend_derive(%rip),%r8; call pp_register_struct
    cmpq $0,pp_pend_priv(%rip); je pp_der_emit_plain
    mov %r13,-88(%rbp); mov %r14,-96(%rbp)
    mov %rbx,%r13; mov %r12,%r14; call pp_build_mangle_target
    mov -88(%rbp),%r13; mov -96(%rbp),%r14
    mov pp_fileid(%rip),%rdi; mov -8(%rbp),%rsi; mov %rbx,%rdx
    mov %r12,%rcx; sub %rbx,%rcx; mov $2,%r8; call pp_register_rename
    lea pp_s_struct_sp(%rip),%rdi; call pp_out_s
    call pp_der_name_out
    mov -8(%rbp),%rdi; mov %r12,%rsi; mov %r14,%rdx
    call pp_scan_range
    mov $10,%rdi; call pp_out_c
    jmp pp_der_impl
pp_der_emit_plain:
    lea pp_s_struct_sp(%rip),%rdi; call pp_out_s
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r14,%rdx
    call pp_scan_range
    mov $10,%rdi; call pp_out_c
pp_der_impl:
    testq $4,pp_pend_derive(%rip); jz 1f
    call pp_derive_helpers
1:  lea pp_s_impl_sp(%rip),%rdi; call pp_out_s
    call pp_der_name_out
    lea pp_s_open_nl(%rip),%rdi; call pp_out_s
    movq $0,-88(%rbp)
pp_der_m_loop:
    cmpq $3,-88(%rbp); jae pp_der_close
    testq $1,pp_pend_derive(%rip); jz pp_der_eq
    cmpq $0,-88(%rbp); jne 1f
    lea pp_s_clone0(%rip),%rdi; call pp_out_s; jmp 3f
1:  cmpq $1,-88(%rbp); jne 2f
    lea pp_s_clone1(%rip),%rdi; call pp_out_s; jmp 3f
2:  lea pp_s_clone2(%rip),%rdi; call pp_out_s
3:  call pp_der_name_out
    lea pp_s_open_sp(%rip),%rdi; call pp_out_s
    xor %r15,%r15
pp_der_clone_loop:
    cmp -32(%rbp),%r15; jae pp_der_clone_done
    lea pp_region+1302528(%rip),%r13; mov %r15,%rcx; imul $48,%rcx
    add %rcx,%r13
    PPFIELD
    lea pp_s_colon_self(%rip),%rdi; call pp_out_s
    PPFIELD
    cmpq $6,16(%r13); jne 1f
    lea pp_s_dot_clone(%rip),%rdi; call pp_out_s
1:  lea pp_s_comma_sp(%rip),%rdi; call pp_out_s
    inc %r15; jmp pp_der_clone_loop
pp_der_clone_done:
    lea pp_s_clone_post(%rip),%rdi; call pp_out_s
pp_der_eq:
    testq $2,pp_pend_derive(%rip); jz pp_der_dbg
    cmpq $0,-88(%rbp); jne 1f
    lea pp_s_eq0(%rip),%rdi; call pp_out_s; jmp 3f
1:  cmpq $1,-88(%rbp); jne 2f
    lea pp_s_eq1(%rip),%rdi; call pp_out_s; jmp 3f
2:  lea pp_s_eq2(%rip),%rdi; call pp_out_s
3:  call pp_der_name_out
    lea pp_s_eq_mid(%rip),%rdi; call pp_out_s
    xor %r15,%r15
pp_der_eq_loop:
    cmp -32(%rbp),%r15; jae pp_der_eq_done
    lea pp_region+1302528(%rip),%r13; mov %r15,%rcx; imul $48,%rcx
    add %rcx,%r13
    cmpq $4,16(%r13); je pp_der_eq_str
    cmpq $6,16(%r13); je pp_der_eq_nested
    lea pp_s_if_self(%rip),%rdi; call pp_out_s
    PPFIELD
    lea pp_s_ne_other(%rip),%rdi; call pp_out_s
    PPFIELD
    lea pp_s_ret_false(%rip),%rdi; call pp_out_s
    jmp pp_der_eq_next
pp_der_eq_nested:
    lea pp_s_if_self(%rip),%rdi; call pp_out_s
    PPFIELD
    lea pp_s_dot_eq_other(%rip),%rdi; call pp_out_s
    PPFIELD
    lea pp_s_ret_false2(%rip),%rdi; call pp_out_s
    jmp pp_der_eq_next
pp_der_eq_str:
    lea pp_s_if_self(%rip),%rdi; call pp_out_s
    PPFIELD
    lea pp_s_eq_str1(%rip),%rdi; call pp_out_s
    PPFIELD
    lea pp_s_eq_str2(%rip),%rdi; call pp_out_s
    PPFIELD
    lea pp_s_eq_str3(%rip),%rdi; call pp_out_s
    PPFIELD
    lea pp_s_eq_str4(%rip),%rdi; call pp_out_s
    PPFIELD
    lea pp_s_eq_str5(%rip),%rdi; call pp_out_s
pp_der_eq_next:
    inc %r15; jmp pp_der_eq_loop
pp_der_eq_done:
    lea pp_s_eq_post(%rip),%rdi; call pp_out_s
pp_der_dbg:
    testq $4,pp_pend_derive(%rip); jz pp_der_m_next
    cmpq $0,-88(%rbp); jne 1f
    lea pp_s_dbg0(%rip),%rdi; call pp_out_s; jmp 3f
1:  cmpq $1,-88(%rbp); jne 2f
    lea pp_s_dbg1(%rip),%rdi; call pp_out_s; jmp 3f
2:  lea pp_s_dbg2(%rip),%rdi; call pp_out_s
3:  mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_out_n
    lea pp_s_dbg_open(%rip),%rdi; call pp_out_s
    mov %r12,%rdi; sub %rbx,%rdi; add $3,%rdi; call pp_out_num
    lea pp_s_dbg_semi2(%rip),%rdi; call pp_out_s
    xor %r15,%r15
pp_der_dbg_loop:
    cmp -32(%rbp),%r15; jae pp_der_dbg_done
    lea pp_region+1302528(%rip),%r13; mov %r15,%rcx; imul $48,%rcx
    add %rcx,%r13
    test %r15,%r15; jz 1f
    lea pp_s_dbg_sep(%rip),%rdi; call pp_out_s
1:  lea pp_s_dbg_fpre(%rip),%rdi; call pp_out_s
    PPFIELD
    lea pp_s_dbg_colon(%rip),%rdi; call pp_out_s
    mov 40(%r13),%rdi; sub (%r13),%rdi; add $2,%rdi; call pp_out_num
    lea pp_s_dbg_semi2(%rip),%rdi; call pp_out_s
    cmpq $1,16(%r13); je pp_der_dbg_i64
    cmpq $2,16(%r13); je pp_der_dbg_bool
    cmpq $3,16(%r13); je pp_der_dbg_f64
    cmpq $4,16(%r13); je pp_der_dbg_str
    cmpq $5,16(%r13); je pp_der_dbg_ptr
    lea pp_s_dbg_nested_pre(%rip),%rdi; call pp_out_s
    PPFIELD
    lea pp_s_dbg_nested_post(%rip),%rdi; call pp_out_s
    jmp pp_der_dbg_next
pp_der_dbg_i64:
    lea pp_s_dbg_i64_pre(%rip),%rdi; call pp_out_s
    PPFIELD
    lea pp_s_dbg_semi(%rip),%rdi; call pp_out_s
    jmp pp_der_dbg_next
pp_der_dbg_bool:
    lea pp_s_dbg_bool_pre(%rip),%rdi; call pp_out_s
    PPFIELD
    lea pp_s_dbg_bool_post(%rip),%rdi; call pp_out_s
    jmp pp_der_dbg_next
pp_der_dbg_f64:
    lea pp_s_dbg_f64_pre(%rip),%rdi; call pp_out_s
    PPFIELD
    lea pp_s_dbg_semi(%rip),%rdi; call pp_out_s
    jmp pp_der_dbg_next
pp_der_dbg_str:
    lea pp_s_dbg_str_pre(%rip),%rdi; call pp_out_s
    PPFIELD
    lea pp_s_dbg_str_mid(%rip),%rdi; call pp_out_s
    PPFIELD
    lea pp_s_dbg_str_post(%rip),%rdi; call pp_out_s
    jmp pp_der_dbg_next
pp_der_dbg_ptr:
    lea pp_s_dbg_ptr_pre(%rip),%rdi; call pp_out_s
    PPFIELD
    lea pp_s_dbg_ptr_post(%rip),%rdi; call pp_out_s
pp_der_dbg_next:
    inc %r15; jmp pp_der_dbg_loop
pp_der_dbg_done:
    lea pp_s_dbg_post(%rip),%rdi; call pp_out_s
pp_der_m_next:
    incq -88(%rbp); jmp pp_der_m_loop
pp_der_close:
    lea pp_s_close_nl(%rip),%rdi; call pp_out_s
    mov %r14,%rax; jmp pp_der_ret
pp_der_die:
    mov -8(%rbp),%rax; mov %rax,pp_buf(%rip)
    mov -16(%rbp),%rax; mov %rax,pp_i(%rip); movq $0,pp_seg_base(%rip)
    mov $19,%rdi; call pp_die
pp_der_ret:
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx
    leave; ret
pp_attribute: # rdi buf rsi i rdx end -> rax ni (i at '#')
    push %rbp; mov %rsp,%rbp; sub $96,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rdi,pp_buf(%rip); mov %rsi,pp_i(%rip); movq $0,pp_seg_base(%rip)
    lea 1(%rsi),%rdx; mov -8(%rbp),%rdi; mov -24(%rbp),%rsi
    call pp_skip_ws; mov %rax,%rbx
    cmp -24(%rbp),%rbx; jae pp_attr_die
    mov -8(%rbp),%rdi; cmpb $91,(%rdi,%rbx); jne pp_attr_die
    lea 1(%rbx),%rdx; mov -8(%rbp),%rdi; mov -24(%rbp),%rsi
    call pp_skip_ws; mov %rax,%rbx
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %rbx,%rdx
    call pp_ident_end; mov %rax,%r12
    cmp %rbx,%r12; je pp_attr_die
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 derive; test %rax,%rax; jnz pp_attr_derive
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 cfg; test %rax,%rax; jnz pp_attr_cfg
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 inline; test %rax,%rax; jnz pp_attr_inline
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 allow; test %rax,%rax; jnz pp_attr_allow
    jmp pp_attr_die
pp_attr_derive:
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%r13
    cmp -24(%rbp),%r13; jae pp_attr_die
    mov -8(%rbp),%rdi; cmpb $40,(%rdi,%r13); jne pp_attr_die
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r13,%rdx
    mov $40,%rcx; mov $16,%r8; call pp_balanced; mov %rax,%r14
    lea 1(%r13),%r15
pp_attr_der_loop:
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r15,%rdx
    call pp_skip_ws; mov %rax,%r15
    lea -1(%r14),%rax; cmp %rax,%r15; jae pp_attr_der_done
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r15,%rdx
    call pp_ident_end; mov %rax,-32(%rbp)
    cmp %r15,-32(%rbp); je pp_attr_die
    movq $0,-40(%rbp)
    mov -8(%rbp),%rdi; mov %r15,%rsi; mov -32(%rbp),%rdx; sub %r15,%rdx
    PPKW3 clone_t; test %rax,%rax; jz 1f; movq $1,-40(%rbp)
1:  mov -8(%rbp),%rdi; mov %r15,%rsi; mov -32(%rbp),%rdx; sub %r15,%rdx
    PPKW3 partialeq; test %rax,%rax; jz 2f; movq $2,-40(%rbp)
2:  mov -8(%rbp),%rdi; mov %r15,%rsi; mov -32(%rbp),%rdx; sub %r15,%rdx
    PPKW3 debug_t; test %rax,%rax; jz 3f; movq $4,-40(%rbp)
3:  cmpq $0,-40(%rbp); je pp_attr_die
    mov pp_pend_derive(%rip),%rax
    mov -40(%rbp),%rcx; test %rcx,%rax; jnz 4f; add %rcx,%rax
4:  mov %rax,pp_pend_derive(%rip)
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov -32(%rbp),%rdx
    call pp_skip_ws; mov %rax,%r15
    cmp -24(%rbp),%r15; jae pp_attr_der_loop
    mov -8(%rbp),%rdi; cmpb $44,(%rdi,%r15); jne pp_attr_der_loop
    inc %r15; jmp pp_attr_der_loop
pp_attr_der_done:
    cmpq $0,pp_pend_derive(%rip); je pp_attr_die
    mov %r14,%r13; jmp pp_attr_close
pp_attr_cfg:
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%r13
    cmp -24(%rbp),%r13; jae pp_attr_die
    mov -8(%rbp),%rdi; cmpb $40,(%rdi,%r13); jne pp_attr_die
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r13,%rdx
    mov $40,%rcx; mov $16,%r8; call pp_balanced; mov %rax,%r14
    mov -8(%rbp),%rdi; lea 1(%r13),%rsi; lea -1(%r14),%rdx
    call pp_cfg_eval; mov %rax,%r15
    mov -8(%rbp),%rdi; lea -1(%r14),%rsi; mov pp_cfg_pos(%rip),%rdx
    call pp_skip_ws; lea -1(%r14),%rcx; cmp %rcx,%rax; jne pp_attr_die
    cmpq $0,pp_pend_cfg(%rip); jl 1f
    test %r15,%r15; jnz 2f; movq $0,pp_pend_cfg(%rip); jmp 2f
1:  mov %r15,pp_pend_cfg(%rip)
2:  mov %r14,%r13; jmp pp_attr_close
pp_attr_inline:
    movq $1,pp_pend_inline(%rip); mov %r12,%r13; jmp pp_attr_close
pp_attr_allow:
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%r13
    cmp -24(%rbp),%r13; jae pp_attr_die
    mov -8(%rbp),%rdi; cmpb $40,(%rdi,%r13); jne pp_attr_die
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r13,%rdx
    mov $40,%rcx; mov $16,%r8; call pp_balanced; mov %rax,%r14
    lea 1(%r13),%r15
pp_attr_allow_loop:
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r15,%rdx
    call pp_skip_ws; mov %rax,%r15
    lea -1(%r14),%rax; cmp %rax,%r15; jae pp_attr_allow_done
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r15,%rdx
    call pp_ident_end; mov %rax,-32(%rbp)
    cmp %r15,-32(%rbp); je pp_attr_die
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov -32(%rbp),%rdx
    call pp_skip_ws; mov %rax,%r15
    cmp -24(%rbp),%r15; jae pp_attr_allow_loop
    mov -8(%rbp),%rdi; cmpb $44,(%rdi,%r15); jne pp_attr_allow_loop
    inc %r15; jmp pp_attr_allow_loop
pp_attr_allow_done:
    mov %r14,%r13
pp_attr_close:
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r13,%rdx
    call pp_skip_ws; mov %rax,%r13
    cmp -24(%rbp),%r13; jae pp_attr_die
    mov -8(%rbp),%rdi; cmpb $93,(%rdi,%r13); jne pp_attr_die
    lea 1(%r13),%rax; jmp pp_attr_ret
pp_attr_die:
    mov -8(%rbp),%rax; mov %rax,pp_buf(%rip)
    mov -16(%rbp),%rax; mov %rax,pp_i(%rip); movq $0,pp_seg_base(%rip)
    mov $16,%rdi; call pp_die
pp_attr_ret:
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx
    leave; ret
pp_clear_pending:
    movq $0,pp_pend_derive(%rip); movq $-1,pp_pend_cfg(%rip)
    movq $0,pp_pend_inline(%rip); movq $0,pp_pend_pub(%rip)
    movq $0,pp_pend_priv(%rip); ret
pp_has_pending:
    cmpq $0,pp_pend_derive(%rip); jne 1f
    cmpq $0,pp_pend_cfg(%rip); jge 1f
    cmpq $0,pp_pend_inline(%rip); jne 1f
    xor %eax,%eax; ret
1:  mov $1,%rax; ret
pp_skip_item: # rdi buf rsi i rdx end -> rax ni
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    push %rbx; push %r12; push %r13
    mov %rdi,-8(%rbp); mov %rdx,-16(%rbp)
    mov %rsi,%rbx
1:  mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rbx,%rdx
    call pp_skip_ws; mov %rax,%rbx
    lea 1(%rbx),%rax; cmp -16(%rbp),%rax; jae 2f
    mov -8(%rbp),%rdi
    cmpb $35,(%rdi,%rbx); jne 2f
    cmpb $91,(%rdi,%rax); jne 2f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; lea 1(%rbx),%rdx
    mov $91,%rcx; mov $16,%r8; call pp_balanced; mov %rax,%rbx; jmp 1b
2:  movq $0,-24(%rbp)
pp_skip_loop:
    cmp -16(%rbp),%rbx; jae pp_skip_done
    mov -8(%rbp),%rdi; movzbq (%rdi,%rbx),%rcx
    cmp $34,%rcx; je pp_skip_str
    cmp $123,%rcx; jne 3f; incq -24(%rbp)
3:  cmp $125,%rcx; jne 4f
    decq -24(%rbp); cmpq $0,-24(%rbp); jne 4f
    inc %rbx; jmp pp_skip_done
4:  cmp $59,%rcx; jne 5f
    cmpq $0,-24(%rbp); jne 5f
    inc %rbx; jmp pp_skip_done
5:  inc %rbx; jmp pp_skip_loop
pp_skip_str:
    inc %rbx
1:  cmp -16(%rbp),%rbx; jae pp_skip_loop
    mov -8(%rbp),%rdi; movzbq (%rdi,%rbx),%rcx; inc %rbx
    cmp $92,%rcx; jne 2f; inc %rbx; jmp 1b
2:  cmp $34,%rcx; jne 1b; jmp pp_skip_loop
pp_skip_done:
    mov %rbx,%rax
    pop %r13; pop %r12; pop %rbx; leave; ret
pp_die_at_rbx: # rdi kind; caller rbx=pos, -8(rbp)=buf
    mov -8(%rbp),%rax; mov %rax,pp_buf(%rip)
    mov %rbx,pp_i(%rip); movq $0,pp_seg_base(%rip)
    jmp pp_die
pp_build_mangle_target: # r13 name start r14 name end, buf -8(rbp)
    push %rbx; push %r12
    lea pp_mangle_buf(%rip),%rbx
    lea pp_s_privpre(%rip),%rsi; xor %rcx,%rcx
1:  cmp $6,%rcx; jae 2f
    mov (%rsi,%rcx),%al; mov %al,(%rbx,%rcx); inc %rcx; jmp 1b
2:  mov pp_fileid(%rip),%rcx; lea 6(%rbx),%r12
    test %rcx,%rcx; jnz 3f
    movb $48,(%r12); inc %r12; jmp 5f
3:  xor %r8,%r8
31: test %rcx,%rcx; jz 32f
    mov %rcx,%rax; xor %rdx,%rdx; mov $10,%r9; div %r9
    push %rdx; inc %r8; mov %rax,%rcx; jmp 31b
32: test %r8,%r8; jz 5f
    pop %rdx; lea 48(%rdx),%rax; mov %al,(%r12); inc %r12; dec %r8; jmp 32b
5:  movb $95,(%r12); inc %r12
    mov -8(%rbp),%rsi; mov %r13,%rcx
6:  cmp %r14,%rcx; jae 7f
    mov (%rsi,%rcx),%al; mov %al,(%r12); inc %r12; inc %rcx; jmp 6b
7:  lea pp_mangle_buf(%rip),%rax; mov %rax,pp_reg_tbuf(%rip)
    movq $0,pp_reg_toff(%rip)
    mov %r12,%rax; lea pp_mangle_buf(%rip),%rcx; sub %rcx,%rax
    mov %rax,pp_reg_tlen(%rip)
    pop %r12; pop %rbx; ret
# pp_scan_ident rdi buf rsi i rdx end -> rax ni; mirrors stage1
pp_scan_ident:
    push %rbp; mov %rsp,%rbp; sub $128,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,-8(%rbp); mov %rsi,%rbx; mov %rdx,-16(%rbp)
    mov %rdi,%rdi; mov %rdx,%rsi; mov %rbx,%rdx; call pp_ident_end
    mov %rax,%r12
    # cfg-excluded item
    cmpq $0,pp_pend_cfg(%rip); jne pp_si_pub_check
    cmpq $0,pp_brace(%rip); jne pp_si_pub_check
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov -16(%rbp),%rdx
    call pp_skip_item; mov %rax,%r13
    call pp_clear_pending
    mov $10,%rdi; call pp_out_c
    movq $3,pp_prev(%rip)
    mov %r13,%rax; jmp pp_si_ret
pp_si_pub_check:
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 pub; test %rax,%rax; jz pp_si_priv_check
    cmpq $0,pp_pend_pub(%rip); jne pp_si_vis_die
    cmpq $0,pp_pend_priv(%rip); jne pp_si_vis_die
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%r13
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r13,%rdx
    call pp_ident_end; mov %rax,%r14
    cmp %r13,%r14; je pp_si_vis_die
    movq $0,-24(%rbp)
    cmpq $0,pp_brace(%rip); jne pp_si_pub_field
    .macro PPSIPUB name
    mov -8(%rbp),%rdi; mov %r13,%rsi; mov %r14,%rdx; sub %r13,%rdx
    PPKW3 \name; test %rax,%rax; jz 1f; movq $1,-24(%rbp)
1:
    .endm
    PPSIPUB fn; PPSIPUB struct; PPSIPUB enum; PPSIPUB trait
    PPSIPUB impl; PPSIPUB const; PPSIPUB macro; PPSIPUB macro_rules
    PPSIPUB inline; PPSIPUB async; PPSIPUB unsafe; PPSIPUB decl; PPSIPUB extern
    PPSIPUB mod; PPSIPUB use
    jmp pp_si_pub_done
pp_si_pub_field:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r14,%rdx
    call pp_skip_ws; mov %rax,%r15
    cmp -16(%rbp),%r15; jae 1f
    mov -8(%rbp),%rdi; cmpb $58,(%rdi,%r15); jne 1f
    lea 1(%r15),%rax; cmp -16(%rbp),%rax; jae 2f
    cmpb $58,(%rdi,%rax); je 1f
2:  movq $1,-24(%rbp)
1:  mov -8(%rbp),%rdi; mov %r13,%rsi; mov %r14,%rdx; sub %r13,%rdx
    PPKW3 priv; test %rax,%rax; jnz pp_si_vis_die
pp_si_pub_done:
    cmpq $0,-24(%rbp); je pp_si_vis_die
    cmpq $0,pp_brace(%rip); jne 1f
    movq $1,pp_pend_pub(%rip)
1:  movq $4,pp_prev(%rip)
    mov %r12,%rax; jmp pp_si_ret
pp_si_vis_die:
    mov $18,%rdi; call pp_die_at_rbx
pp_si_priv_check:
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 priv; test %rax,%rax; jz pp_si_macro_check
    cmpq $0,pp_brace(%rip); jne pp_si_macro_check
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%r13
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r13,%rdx
    call pp_ident_end; mov %rax,%r14
    movq $0,-24(%rbp)
    .macro PPSIPRIV name
    mov -8(%rbp),%rdi; mov %r13,%rsi; mov %r14,%rdx; sub %r13,%rdx
    PPKW3 \name; test %rax,%rax; jz 1f; movq $1,-24(%rbp)
1:
    .endm
    PPSIPRIV fn; PPSIPRIV struct; PPSIPRIV enum; PPSIPRIV const
    PPSIPRIV macro; PPSIPRIV macro_rules; PPSIPRIV inline
    PPSIPRIV async; PPSIPRIV unsafe
    cmpq $0,-24(%rbp); je pp_si_vis_die
    cmpq $0,pp_pend_pub(%rip); jne pp_si_vis_die
    cmpq $0,pp_pend_priv(%rip); jne pp_si_vis_die
    movq $1,pp_pend_priv(%rip)
    movq $4,pp_prev(%rip)
    mov %r12,%rax; jmp pp_si_ret
pp_si_macro_check:
    movq $0,-24(%rbp)
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 macro; test %rax,%rax; jz 1f; movq $1,-24(%rbp)
1:  mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 macro_rules; test %rax,%rax; jz 2f; movq $2,-24(%rbp)
2:  cmpq $0,-24(%rbp); je pp_si_const_check
    cmpq $0,pp_brace(%rip); jne pp_si_macro_die
    cmpq $0,pp_pend_derive(%rip); jne pp_si_der_die
    cmpq $0,pp_pend_inline(%rip); jne pp_si_attr_die
    mov -8(%rbp),%rdi; mov %r12,%rsi; mov -16(%rbp),%rdx
    mov -24(%rbp),%rcx; dec %rcx; call pp_macro_def; mov %rax,%r13
    call pp_clear_pending
    movq $3,pp_prev(%rip)
    mov $10,%rdi; call pp_out_c
    mov %r13,%rax; jmp pp_si_ret
pp_si_macro_die:
    mov $15,%rdi; call pp_die_at_rbx
pp_si_der_die:
    mov $19,%rdi; call pp_die_at_rbx
pp_si_attr_die:
    mov $16,%rdi; call pp_die_at_rbx
pp_si_const_check:
    cmpq $0,pp_angle(%rip); jne pp_si_struct_check
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 const; test %rax,%rax; jz pp_si_struct_check
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%r13
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r13,%rdx
    call pp_ident_end; mov %rax,%r14
    mov -8(%rbp),%rdi; mov %r13,%rsi; mov %r14,%rdx; sub %r13,%rdx
    PPKW3 fn; test %rax,%rax; jz pp_si_const_item_check
    cmpq $0,pp_pend_derive(%rip); jne pp_si_der_die
    cmpq $0,pp_pend_inline(%rip); jne pp_si_attr_die
    mov -8(%rbp),%rdi; mov %r13,%rsi; mov -16(%rbp),%rdx
    call pp_const_fn; mov %rax,%r13
    call pp_clear_pending
    movq $3,pp_prev(%rip)
    mov %r13,%rax; jmp pp_si_ret
pp_si_const_item_check:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r14,%rdx
    call pp_skip_ws; mov %rax,%r15
    cmp -16(%rbp),%r15; jae pp_si_struct_check
    mov -8(%rbp),%rdi; cmpb $58,(%rdi,%r15); jne pp_si_struct_check
    lea 1(%r15),%rax; cmp -16(%rbp),%rax; jae 1f
    cmpb $58,(%rdi,%rax); je pp_si_struct_check
1:  cmpq $0,pp_pend_derive(%rip); jne pp_si_der_die
    cmpq $0,pp_pend_inline(%rip); jne pp_si_attr_die
    mov -8(%rbp),%rdi; mov %r12,%rsi; mov -16(%rbp),%rdx
    call pp_const_item; mov %rax,%r13
    call pp_clear_pending
    movq $3,pp_prev(%rip)
    mov $10,%rdi; call pp_out_c
    mov %r13,%rax; jmp pp_si_ret
pp_si_struct_check:
    cmpq $0,pp_brace(%rip); jne pp_si_fn_check
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 struct; test %rax,%rax; jz pp_si_enum_check
    cmpq $0,pp_pend_inline(%rip); jne pp_si_attr_die
    cmpq $0,pp_pend_derive(%rip); je pp_si_struct_plain
    mov -8(%rbp),%rdi; mov %r12,%rsi; mov -16(%rbp),%rdx
    call pp_derive_struct; mov %rax,%r13
    call pp_clear_pending
    movq $3,pp_prev(%rip)
    mov %r13,%rax; jmp pp_si_ret
pp_si_struct_plain:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%r13
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r13,%rdx
    call pp_ident_end; mov %rax,%r14
    cmp %r13,%r14; je pp_si_struct_emit
    mov -8(%rbp),%rdi; mov %r13,%rsi; mov %r14,%rdx; sub %r13,%rdx
    xor %rcx,%rcx; xor %r8,%r8; call pp_register_struct
    cmpq $0,pp_pend_priv(%rip); je pp_si_struct_emit
    call pp_build_mangle_target
    mov pp_fileid(%rip),%rdi; mov -8(%rbp),%rsi; mov %r13,%rdx
    mov %r14,%rcx; sub %r13,%rcx; mov $2,%r8; call pp_register_rename
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_out_n
    mov $32,%rdi; call pp_out_c
    mov -8(%rbp),%rdi; mov %r13,%rsi; mov %r14,%rdx; sub %r13,%rdx
    call pp_emit_mangled
    call pp_clear_pending
    movq $3,pp_prev(%rip)
    mov %r14,%rax; jmp pp_si_ret
pp_si_struct_emit:
    call pp_clear_pending
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_out_n
    movq $4,pp_prev(%rip)
    mov %r12,%rax; jmp pp_si_ret
pp_si_enum_check:
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 enum; test %rax,%rax; jz pp_si_fn_check
    cmpq $0,pp_pend_derive(%rip); jne pp_si_der_die
    cmpq $0,pp_pend_inline(%rip); jne pp_si_attr_die
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%r13
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r13,%rdx
    call pp_ident_end; mov %rax,%r14
    cmp %r13,%r14; je pp_si_enum_emit
    mov -8(%rbp),%rdi; mov %r13,%rsi; mov %r14,%rdx; sub %r13,%rdx
    mov $1,%rcx; xor %r8,%r8; call pp_register_struct
    cmpq $0,pp_pend_priv(%rip); je pp_si_enum_emit
    call pp_build_mangle_target
    mov pp_fileid(%rip),%rdi; mov -8(%rbp),%rsi; mov %r13,%rdx
    mov %r14,%rcx; sub %r13,%rcx; mov $2,%r8; call pp_register_rename
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_out_n
    mov $32,%rdi; call pp_out_c
    mov -8(%rbp),%rdi; mov %r13,%rsi; mov %r14,%rdx; sub %r13,%rdx
    call pp_emit_mangled
    call pp_clear_pending
    movq $3,pp_prev(%rip)
    mov %r14,%rax; jmp pp_si_ret
pp_si_enum_emit:
    call pp_clear_pending
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_out_n
    movq $4,pp_prev(%rip)
    mov %r12,%rax; jmp pp_si_ret
pp_si_fn_check:
    cmpq $0,pp_brace(%rip); jne pp_si_pending_check
    movq $0,-24(%rbp); movq $0,-32(%rbp); movq $0,-40(%rbp)
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 fn; test %rax,%rax; jz 1f; movq $1,-24(%rbp)
1:  .macro PPSIPFX name
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 \name; test %rax,%rax; jz 1f; movq $1,-32(%rbp)
1:
    .endm
    PPSIPFX inline; PPSIPFX async; PPSIPFX unsafe
    .macro PPSITEM name
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 \name; test %rax,%rax; jz 1f; movq $1,-40(%rbp)
1:
    .endm
    PPSITEM trait; PPSITEM impl; PPSITEM decl; PPSITEM extern
    cmpq $0,-32(%rbp); je pp_si_is_fn
    cmpq $0,pp_pend_derive(%rip); jne pp_si_der_die
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_out_n
    mov $32,%rdi; call pp_out_c
    movq $4,pp_prev(%rip)
    mov %r12,%rax; jmp pp_si_ret
pp_si_is_fn:
    cmpq $0,-24(%rbp); je pp_si_is_item
    cmpq $0,pp_pend_derive(%rip); jne pp_si_der_die
    cmpq $0,pp_pend_inline(%rip); je 1f
    lea pp_s_inline_sp(%rip),%rdi; call pp_out_s
1:  mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%r13
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r13,%rdx
    call pp_ident_end; mov %rax,%r14
    cmpq $0,pp_pend_priv(%rip); je pp_si_fn_emit
    cmp %r13,%r14; je pp_si_vis_die
    mov -8(%rbp),%rdi; mov %r13,%rsi; mov %r14,%rdx; sub %r13,%rdx
    PPKW3 main; test %rax,%rax; jnz pp_si_vis_die
    call pp_build_mangle_target
    mov pp_fileid(%rip),%rdi; mov -8(%rbp),%rsi; mov %r13,%rdx
    mov %r14,%rcx; sub %r13,%rcx; mov $2,%r8; call pp_register_rename
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_out_n
    mov $32,%rdi; call pp_out_c
    mov -8(%rbp),%rdi; mov %r13,%rsi; mov %r14,%rdx; sub %r13,%rdx
    call pp_emit_mangled
    call pp_clear_pending
    movq $3,pp_prev(%rip)
    mov %r14,%rax; jmp pp_si_ret
pp_si_fn_emit:
    call pp_clear_pending
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_out_n
    movq $4,pp_prev(%rip)
    mov %r12,%rax; jmp pp_si_ret
pp_si_is_item:
    cmpq $0,-40(%rbp); je pp_si_pending_check
    cmpq $0,pp_pend_derive(%rip); jne pp_si_der_die
    cmpq $0,pp_pend_inline(%rip); jne pp_si_attr_die
    cmpq $0,pp_pend_priv(%rip); jne pp_si_vis_die
    call pp_clear_pending
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_out_n
    movq $4,pp_prev(%rip)
    mov %r12,%rax; jmp pp_si_ret
pp_si_pending_check:
    call pp_has_pending; test %rax,%rax; jz 1f
    cmpq $0,pp_brace(%rip); je pp_si_attr_die
1:  cmpq $0,pp_pend_pub(%rip); jne pp_si_vis_die
    cmpq $0,pp_pend_priv(%rip); jne pp_si_vis_die
    lea 1(%r12),%rax; cmp -16(%rbp),%rax; jae pp_si_subst
    mov -8(%rbp),%rdi
    cmpb $33,(%rdi,%r12); jne pp_si_subst
    cmpb $40,(%rdi,%rax); jne pp_si_subst
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 cfg; test %rax,%rax; jz pp_si_macro_call
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; lea 1(%r12),%rdx
    mov $40,%rcx; mov $16,%r8; call pp_balanced; mov %rax,%r13
    mov -8(%rbp),%rdi; lea 2(%r12),%rsi; lea -1(%r13),%rdx
    call pp_cfg_eval; mov %rax,%r14
    mov -8(%rbp),%rdi; lea -1(%r13),%rsi; mov pp_cfg_pos(%rip),%rdx
    call pp_skip_ws; lea -1(%r13),%rcx; cmp %rcx,%rax; jne pp_si_attr_die
    test %r14,%r14; jz 1f
    lea pp_k_true(%rip),%rdi; call pp_out_s; jmp 2f
1:  lea pp_k_false(%rip),%rdi; call pp_out_s
2:  movq $3,pp_prev(%rip)
    mov %r13,%rax; jmp pp_si_ret
pp_si_macro_call: # panic!(...) is the builtin, not a macro call
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 panic; test %rax,%rax; jnz pp_si_subst
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; mov -16(%rbp),%rcx
    call pp_macro_invoke; mov %rax,%r13
    movq $3,pp_prev(%rip)
    mov %r13,%rax; jmp pp_si_ret
pp_si_subst:
    movq $1,-24(%rbp)
    cmpq $2,pp_prev(%rip); jne 1f; movq $0,-24(%rbp)
1:  mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%r13
    cmp -16(%rbp),%r13; jae pp_si_subst_go
    mov -8(%rbp),%rdi; cmpb $58,(%rdi,%r13); jne pp_si_subst_go
    lea 1(%r13),%rax; cmp -16(%rbp),%rax; jae 2f
    cmpb $58,(%rdi,%rax); je pp_si_subst_go
2:  movq $0,-24(%rbp)
pp_si_subst_go:
    cmpq $0,-24(%rbp); je pp_si_verbatim
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_find_rename; cmp $0,%rax; jl pp_si_const_sub
    cmpq $4,pp_prev(%rip); je pp_si_vis_die
    lea pp_region+1245184(%rip),%r14; imul $48,%rax; add %rax,%r14
    cmpq $0,40(%r14); jne pp_si_rename_item
    lea 1(%r13),%rax; cmp -16(%rbp),%rax; jae pp_si_vis_die
    mov -8(%rbp),%rdi
    cmpb $58,(%rdi,%r13); jne pp_si_vis_die
    cmpb $58,(%rdi,%rax); jne pp_si_vis_die
    movq $3,pp_prev(%rip)
    lea 2(%r13),%rax; jmp pp_si_ret
pp_si_rename_item:
    cmpq $1,40(%r14); jne pp_si_rename_priv
    mov 24(%r14),%rdi; xor %rsi,%rsi; mov 32(%r14),%rdx
    call pp_out_n
    movq $1,pp_prev(%rip)
    mov %r12,%rax; jmp pp_si_ret
pp_si_rename_priv:
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_emit_mangled
    movq $1,pp_prev(%rip)
    mov %r12,%rax; jmp pp_si_ret
pp_si_const_sub:
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_find_const; cmp $0,%rax; jl pp_si_verbatim
    cmpq $4,pp_prev(%rip); je pp_si_const_die
    lea pp_region+1171456(%rip),%r14; imul $48,%rax; add %rax,%r14
    cmpq $2,24(%r14); jne 1f
    cmpq $0,16(%r14); je 2f
    lea pp_k_true(%rip),%rdi; call pp_out_s; jmp 3f
2:  lea pp_k_false(%rip),%rdi; call pp_out_s; jmp 3f
1:  mov $40,%rdi; call pp_out_c
    mov 16(%r14),%rdi; call pp_out_num
    mov $41,%rdi; call pp_out_c
3:  movq $1,pp_prev(%rip)
    mov %r12,%rax; jmp pp_si_ret
pp_si_const_die:
    mov $17,%rdi; call pp_die_at_rbx
pp_si_verbatim:
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_out_n
    movq $1,pp_prev(%rip)
    .macro PPSIDECL name
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 \name; test %rax,%rax; jz 1f; movq $4,pp_prev(%rip)
1:
    .endm
    PPSIDECL let; PPSIDECL mut; PPSIDECL fn; PPSIDECL struct; PPSIDECL enum
    mov %r12,%rax
pp_si_ret:
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx
    leave; ret
pp_scan_range: # rdi buf rsi start rdx end; saves/restores scanner state
    push %rbp; mov %rsp,%rbp; sub $96,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,-8(%rbp); mov %rsi,%rbx; mov %rdx,-16(%rbp)
    mov pp_brace(%rip),%rax; mov %rax,-24(%rbp)
    mov pp_prev(%rip),%rax; mov %rax,-32(%rbp)
    mov pp_pend_derive(%rip),%rax; mov %rax,-40(%rbp)
    mov pp_pend_cfg(%rip),%rax; mov %rax,-48(%rbp)
    mov pp_pend_inline(%rip),%rax; mov %rax,-56(%rbp)
    mov pp_pend_pub(%rip),%rax; mov %rax,-64(%rbp)
    mov pp_pend_priv(%rip),%rax; mov %rax,-72(%rbp)
    mov pp_angle(%rip),%rax; mov %rax,-80(%rbp)
    movq $0,pp_brace(%rip); movq $0,pp_prev(%rip); movq $0,pp_angle(%rip)
    call pp_clear_pending
pp_scan_loop:
    cmp -16(%rbp),%rbx; jae pp_scan_done
    mov -8(%rbp),%rdi; movzbq (%rdi,%rbx),%rcx
    cmp $34,%rcx; je pp_scan_str
    cmp $47,%rcx; je pp_scan_comment
    cmp $35,%rcx; je pp_scan_hash
    mov %cl,%r8b; call isident; jc pp_scan_ident_go
    call pp_has_pending; test %rax,%rax; jz pp_scan_char
    mov -8(%rbp),%rdi; movzbq (%rdi,%rbx),%rcx
    cmp $32,%rcx; je pp_scan_char; cmp $9,%rcx; je pp_scan_char
    cmp $10,%rcx; je pp_scan_char; cmp $13,%rcx; je pp_scan_char
    mov -8(%rbp),%rax; mov %rax,pp_buf(%rip)
    mov %rbx,pp_i(%rip); movq $0,pp_seg_base(%rip)
    mov $16,%rdi; call pp_die
pp_scan_char:
    mov -8(%rbp),%rdi; movzbq (%rdi,%rbx),%rcx
    cmp $123,%rcx; jne 1f; incq pp_brace(%rip)
1:  cmp $125,%rcx; jne 2f; decq pp_brace(%rip)
2:  cmp $60,%rcx; jne 21f; incq pp_angle(%rip)
21: cmp $62,%rcx; jne 22f; cmpq $0,pp_angle(%rip); je 22f; decq pp_angle(%rip)
22: mov %rcx,%rdi; call pp_out_c
    mov -8(%rbp),%rdi; movzbq (%rdi,%rbx),%rcx
    cmp $46,%rcx; jne 3f; movq $2,pp_prev(%rip); jmp 5f
3:  cmp $32,%rcx; je 5f; cmp $9,%rcx; je 5f
    cmp $10,%rcx; je 5f; cmp $13,%rcx; je 5f
    movq $3,pp_prev(%rip)
5:  inc %rbx; jmp pp_scan_loop
pp_scan_ident_go:
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov -16(%rbp),%rdx
    call pp_scan_ident; mov %rax,%rbx; jmp pp_scan_loop
pp_scan_str:
    call pp_has_pending; test %rax,%rax; jz 1f
    mov -8(%rbp),%rax; mov %rax,pp_buf(%rip)
    mov %rbx,pp_i(%rip); movq $0,pp_seg_base(%rip)
    mov $16,%rdi; call pp_die
1:  mov %rbx,%r12; inc %r12
2:  cmp -16(%rbp),%r12; jae 3f
    mov -8(%rbp),%rdi; movzbq (%rdi,%r12),%rcx; inc %r12
    cmp $92,%rcx; jne 21f; inc %r12; jmp 2b
21: cmp $34,%rcx; jne 2b
3:  cmp -16(%rbp),%r12; jbe 4f; mov -16(%rbp),%r12
4:  mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_out_n
    mov %r12,%rbx; movq $3,pp_prev(%rip); jmp pp_scan_loop
pp_scan_comment:
    lea 1(%rbx),%rax; cmp -16(%rbp),%rax; jae pp_scan_char
    mov -8(%rbp),%rdi
    cmpb $47,(%rdi,%rax); je pp_scan_line
    cmpb $42,(%rdi,%rax); jne pp_scan_char
    lea 2(%rbx),%r12
1:  lea 1(%r12),%rax; cmp -16(%rbp),%rax; jae 2f
    mov -8(%rbp),%rdi
    cmpb $42,(%rdi,%r12); jne 11f
    cmpb $47,(%rdi,%rax); je 12f
11: inc %r12; jmp 1b
12: add $2,%r12; jmp 3f
2:  mov -16(%rbp),%r12
3:  mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_out_n
    mov %r12,%rbx; jmp pp_scan_loop
pp_scan_line:
    mov %rbx,%r12
1:  cmp -16(%rbp),%r12; jae 2f
    mov -8(%rbp),%rdi; cmpb $10,(%rdi,%r12); je 2f
    inc %r12; jmp 1b
2:  mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_out_n
    mov %r12,%rbx; jmp pp_scan_loop
pp_scan_hash:
    cmpq $0,pp_brace(%rip); jne pp_scan_hash_die
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov -16(%rbp),%rdx
    call pp_attribute; mov %rax,%rbx
    mov $10,%rdi; call pp_out_c
    jmp pp_scan_loop
pp_scan_hash_die:
    mov -8(%rbp),%rax; mov %rax,pp_buf(%rip)
    mov %rbx,pp_i(%rip); movq $0,pp_seg_base(%rip)
    mov $16,%rdi; call pp_die
pp_scan_done:
    call pp_has_pending; test %rax,%rax; jnz pp_scan_pend_die
    cmpq $0,pp_pend_pub(%rip); jne pp_scan_vis_die
    cmpq $0,pp_pend_priv(%rip); jne pp_scan_vis_die
    mov -24(%rbp),%rax; mov %rax,pp_brace(%rip)
    mov -32(%rbp),%rax; mov %rax,pp_prev(%rip)
    mov -80(%rbp),%rax; mov %rax,pp_angle(%rip)
    mov -40(%rbp),%rax; mov %rax,pp_pend_derive(%rip)
    mov -48(%rbp),%rax; mov %rax,pp_pend_cfg(%rip)
    mov -56(%rbp),%rax; mov %rax,pp_pend_inline(%rip)
    mov -64(%rbp),%rax; mov %rax,pp_pend_pub(%rip)
    mov -72(%rbp),%rax; mov %rax,pp_pend_priv(%rip)
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx
    leave; ret
pp_scan_pend_die:
    mov -8(%rbp),%rax; mov %rax,pp_buf(%rip)
    mov %rbx,pp_i(%rip); movq $0,pp_seg_base(%rip)
    mov $16,%rdi; call pp_die
pp_scan_vis_die:
    mov -8(%rbp),%rax; mov %rax,pp_buf(%rip)
    mov %rbx,pp_i(%rip); movq $0,pp_seg_base(%rip)
    mov $18,%rdi; call pp_die
pp_run:
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    movq $0,pp_outlen(%rip)
    call pp_clear_pending
    movq $0,-8(%rbp); movq $0,-16(%rbp)
pp_run_loop:
    mov -8(%rbp),%rax; cmp seg_count(%rip),%rax; jae pp_run_done
    lea seg_tab(%rip),%rbx; imul $24,%rax; add %rax,%rbx
    mov (%rbx),%r12; mov 8(%rbx),%r13; mov 16(%rbx),%r14
    mov pp_outlen(%rip),%r15
    mov %r14,pp_fileid(%rip)
    lea expbuf(%rip),%rdi; mov %r12,%rsi; mov %r13,%rdx
    call pp_scan_range
    cmp pp_outlen(%rip),%r15; jae pp_run_next
    lea pp_region+3407872(%rip),%rax
    mov -16(%rbp),%rcx; imul $24,%rcx; add %rcx,%rax
    mov %r15,(%rax)
    mov pp_outlen(%rip),%rcx; mov %rcx,8(%rax)
    mov %r14,16(%rax)
    incq -16(%rbp)
pp_run_next:
    incq -8(%rbp); jmp pp_run_loop
pp_run_done:
    xor %rbx,%rbx
1:  cmp -16(%rbp),%rbx; jae 2f
    lea pp_region+3407872(%rip),%rax; mov %rbx,%rcx; imul $24,%rcx
    add %rcx,%rax
    lea seg_tab(%rip),%rdx; add %rcx,%rdx
    mov (%rax),%rcx; mov %rcx,(%rdx)
    mov 8(%rax),%rcx; mov %rcx,8(%rdx)
    mov 16(%rax),%rcx; mov %rcx,16(%rdx)
    inc %rbx; jmp 1b
2:  mov -16(%rbp),%rax; mov %rax,seg_count(%rip)
    mov pp_outlen(%rip),%rax; mov %rax,explen(%rip)
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx
    leave; ret


# vars: 256 entries x64B ptr,len,slot,type,mut,arrlen/target,borrow_shared,borrow_mut
# types: 1 i64 2 bool 3 array 4 &i64 5 &mut i64
addvar: # rax ptr rdx len, globals new_type/new_mut/new_arrlen -> rax slot
    mov varcount(%rip),%rcx; cmp $240,%rcx; jae die
    mov %rcx,lastvar(%rip)
    lea nonneg(%rip),%r8; movq $0,(%r8,%rcx,8)
    lea moved_flags(%rip),%r8; movq $0,(%r8,%rcx,8)
    lea var_target(%rip),%r8; movq $-1,(%r8,%rcx,8)
    lea var_targ2(%rip),%r8; movq $-1,(%r8,%rcx,8)
    lea var_targ3(%rip),%r8; movq $-1,(%r8,%rcx,8)
    lea var_targ4(%rip),%r8; movq $-1,(%r8,%rcx,8)
    lea field_mask(%rip),%r8; movq $0,(%r8,%rcx,8)
    lea var_depth(%rip),%r8; mov block_depth(%rip),%r9; mov %r9,(%r8,%rcx,8)
    lea decldepth(%rip),%r8; mov while_depth(%rip),%r9; mov %r9,(%r8,%rcx,8)
    lea declok(%rip),%r8; movq $1,(%r8,%rcx,8)
    lea rng_flags(%rip),%r8; movq $0,(%r8,%rcx,8)
    lea elem_flags(%rip),%r8; movq $0,(%r8,%rcx,8)
    lea rng_stamp(%rip),%r8; mov assign_gen(%rip),%r9; mov %r9,(%r8,%rcx,8)
    cmpq $0,if_depth(%rip); je 13f; movq $0,(%r8,%rcx,8)
13:
    lea vars(%rip),%rsi; mov %rcx,%rdi; shl $6,%rdi; add %rdi,%rsi
    mov %rax,(%rsi); mov %rdx,8(%rsi)
    mov new_type(%rip),%rax; mov %rax,24(%rsi)
    mov new_mut(%rip),%rax; mov %rax,32(%rsi)
    mov new_arrlen(%rip),%rax; mov %rax,40(%rsi)
    movq $0,48(%rsi); movq $0,56(%rsi)
    lea holder_field(%rip),%r8; mov varcount(%rip),%rcx; movq $0,(%r8,%rcx,8)
    lea s46_inline_param(%rip),%r8; movq $0,(%r8,%rcx,8)
    lea s46_var_lt_len(%rip),%r8; movq $0,(%r8,%rcx,8)
    lea s46_var_lt_ptr(%rip),%r8; movq $0,(%r8,%rcx,8)
    lea dropflag_slot(%rip),%r8; movq $0,(%r8,%rcx,8)
    lea dropflag_cand(%rip),%r8; movq $0,(%r8,%rcx,8)
    # step40: f64 vars take xmm8-15 (slot 5000-5007) unless borrowed/method
    # receiver name was pre-scanned (needs a memory home) or pool full.
    cmpq $28,new_type(%rip); jne 14f
    cmpq $0,fborrow_overflow(%rip); jne 11f
    mov (%rsi),%rax; mov 8(%rsi),%rdx; push %rsi; call fborrow_has; pop %rsi
    test %rax,%rax; jnz 11f
    mov (%rsi),%rax; mov 8(%rsi),%rdx; push %rsi; call s46_lb_has; pop %rsi
    test %rax,%rax; jnz 11f
    cmpq $8,xmmcount(%rip); jae 14f
    mov xmmcount(%rip),%rax; add $5000,%rax; mov %rax,16(%rsi)
    incq xmmcount(%rip); incq varcount(%rip); ret
14:
    # step46: loop-borrowed vars pre-demoted to shadow slot
    mov (%rsi),%rax; mov 8(%rsi),%rdx; push %rsi; call s46_lb_has; pop %rsi
    test %rax,%rax; jnz 11f
    # scalar vars take a free register (1-4) even after arrays/structs
    # pushed nextslot past 4; stack allocation is unaffected.
    cmpq $3,new_type(%rip); je 11f
    cmpq $21,new_type(%rip); je 11f; cmpq $22,new_type(%rip); je 11f
    cmpq $23,new_type(%rip); je 11f; cmpq $24,new_type(%rip); je 11f
    cmpq $25,new_type(%rip); je 11f
    cmpq $6,new_type(%rip); jb 10f; cmpq $10,new_type(%rip); jbe 11f
10: cmpq $6,regcount(%rip); jae 11f
    mov regcount(%rip),%rax; inc %rax; mov %rax,16(%rsi)
    incq regcount(%rip); mov regcount(%rip),%rax; cmp maxregcount(%rip),%rax
    jbe 12f; mov %rax,maxregcount(%rip)
12: incq varcount(%rip); ret
11: mov nextslot(%rip),%rax
    cmp $7,%rax; jae 1f; mov $7,%rax
1:  mov %rax,16(%rsi); mov %rax,%rdx
    cmpq $3,new_type(%rip); jne 2f; add new_arrlen(%rip),%rax; jmp 3f
2:  cmpq $21,new_type(%rip); je 22f; cmpq $22,new_type(%rip); je 22f
    cmpq $23,new_type(%rip); je 22f; cmpq $24,new_type(%rip); je 22f
    cmpq $25,new_type(%rip); je 22f
    cmpq $6,new_type(%rip); jb 21f; cmpq $10,new_type(%rip); ja 21f
22: add new_size(%rip),%rax; jmp 3f
21: inc %rax
3:  mov %rax,nextslot(%rip); dec %rax; cmp maxslot(%rip),%rax; jbe 31f; mov %rax,maxslot(%rip)
31:
    cmpq $6,new_type(%rip); jne 4f
    push %rdx; mov new_arrlen(%rip),%rdi; call droppable_aux; pop %rdx
    test %rax,%rax; jz 4f
    mov nextslot(%rip),%rax; inc %rax
    lea dropflag_cand(%rip),%rcx; mov varcount(%rip),%r8; mov %rax,(%rcx,%r8,8)
    inc %rax; mov %rax,nextslot(%rip); dec %rax; cmp maxslot(%rip),%rax; jbe 4f; mov %rax,maxslot(%rip)
4:  incq varcount(%rip); mov %rdx,%rax; ret
findvaridx: # rax ptr rdx len -> rax idx or -1 (reverse: shadowing)
    push %rbx; push %r12; push %r13; mov %rax,%r12; mov %rdx,%r13
    mov varcount(%rip),%rbx
1:  test %rbx,%rbx; jz 9f; dec %rbx
    lea vars(%rip),%rsi; mov %rbx,%rax; shl $6,%rax; add %rax,%rsi
    cmp 8(%rsi),%r13; jne 1b; mov (%rsi),%rdi; xor %rcx,%rcx
2:  cmp %r13,%rcx; jae 7f; mov (%r12,%rcx),%al; cmp %al,(%rdi,%rcx); jne 1b; inc %rcx; jmp 2b
7:  mov %rbx,%rax; jmp 10f
9:  mov $-1,%rax
10: pop %r13; pop %r12; pop %rbx; ret
varentry: # rax idx -> rax entry ptr
    shl $6,%rax; lea vars(%rip),%rcx; add %rcx,%rax; ret
findvar: # rax ptr rdx len -> rax slot or 0
    call findvaridx; cmp $0,%rax; jl 9f; call varentry; mov 16(%rax),%rax; ret
9:  xor %eax,%eax; ret

# ---- step18: NLL borrow, move semantics, defer, lifetime elision ----
check_not_moved: # rax idx, preserves rax
    push %rax; lea moved_flags(%rip),%rcx
    cmpq $0,(%rcx,%rax,8); jne die_move; pop %rax; ret
name_used_in: # rdi ptr rsi len rdx start rcx end -> rax 1/0 (skips strings)
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    push %rbx; push %r12; push %r13; push %r14
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,%rbx; mov %rcx,%r12
1:  cmp %r12,%rbx; jae 9f; movzbq (%rbx),%rax
    cmp $34,%rax; jne 2f; inc %rbx
11: cmp %r12,%rbx; jae 9f; movzbq (%rbx),%rax; inc %rbx
    cmp $92,%rax; jne 12f; inc %rbx; jmp 11b
12: cmp $34,%rax; jne 11b; jmp 1b
2:  mov %al,%r8b; call isident; jnc 3f
    mov %rbx,%r13
21: cmp %r12,%rbx; jae 22f; mov (%rbx),%r8b; call isident; jnc 22f
    inc %rbx; jmp 21b
22: mov %rbx,%rax; sub %r13,%rax; cmp -16(%rbp),%rax; jne 1b
    xor %rcx,%rcx; mov -8(%rbp),%rsi
23: cmp -16(%rbp),%rcx; jae 8f
    mov (%r13,%rcx),%al; cmp %al,(%rsi,%rcx); jne 1b
    inc %rcx; jmp 23b
8:  mov $1,%rax; jmp 10f
3:  inc %rbx; jmp 1b
9:  xor %eax,%eax
10: pop %r14; pop %r13; pop %r12; pop %rbx; leave; ret
is_ref_type: # rax type -> rax 1/0 (shared or mut ref kinds)
    cmp $4,%rax; je 1f; cmp $5,%rax; je 1f; cmp $11,%rax; je 1f
    cmp $12,%rax; je 1f; cmp $21,%rax; je 1f; cmp $22,%rax; je 1f
    cmp $26,%rax; je 1f; cmp $27,%rax; je 1f
    cmp $29,%rax; je 1f; cmp $30,%rax; je 1f
    cmp $31,%rax; je 1f; cmp $32,%rax; je 1f
    cmp $51,%rax; je 1f; cmp $52,%rax; je 1f
    xor %eax,%eax; ret
1:  mov $1,%rax; ret
is_mut_ref_type: # rax type -> rax 1/0
    cmp $5,%rax; je 1f; cmp $12,%rax; je 1f; cmp $22,%rax; je 1f
    cmp $27,%rax; je 1f; cmp $30,%rax; je 1f; cmp $32,%rax; je 1f
    cmp $52,%rax; je 1f
    xor %eax,%eax; ret
1:  mov $1,%rax; ret
clear_expr_targ:
    lea expr_targ(%rip),%rcx
    movq $-1,(%rcx); movq $-1,8(%rcx); movq $-1,16(%rcx); movq $-1,24(%rcx)
    ret
set_expr_targ_single: # rdi target idx (or -1); also expr_target
    mov %rdi,expr_target(%rip)
    lea expr_targ(%rip),%rcx
    mov %rdi,(%rcx); movq $-1,8(%rcx); movq $-1,16(%rcx); movq $-1,24(%rcx)
    ret
copy_var_targets_expr: # rdi var idx -> expr_targ/expr_target
    lea var_target(%rip),%rcx; lea expr_targ(%rip),%rdx; xor %rax,%rax
1:  cmp $4,%rax; jae 2f
    mov %rax,%rsi; shl $11,%rsi; add %rcx,%rsi
    mov (%rsi,%rdi,8),%rsi; mov %rsi,(%rdx,%rax,8)
    inc %rax; jmp 1b
2:  lea expr_targ(%rip),%rcx; mov (%rcx),%rax; mov %rax,expr_target(%rip); ret
clear_var_targets: # rdi var idx
    lea var_target(%rip),%rcx; xor %rax,%rax
1:  cmp $4,%rax; jae 2f
    mov %rax,%rdx; shl $11,%rdx; add %rcx,%rdx
    movq $-1,(%rdx,%rdi,8); inc %rax; jmp 1b
2:  ret
set_var_targets_expr: # rdi var idx <- expr_targ (dedup, >=0)
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx; push %r12
    mov %rdi,-8(%rbp); call clear_var_targets
    xor %rbx,%rbx; xor %r12,%r12
1:  cmp $4,%rbx; jae 9f
    lea expr_targ(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    cmp $0,%rax; jl 8f
    xor %rcx,%rcx
2:  cmp %r12,%rcx; jae 3f
    lea var_target(%rip),%rdx; mov %rcx,%rsi; shl $11,%rsi; add %rdx,%rsi
    mov -8(%rbp),%rdx; cmp %rax,(%rsi,%rdx,8); je 8f
    inc %rcx; jmp 2b
3:  cmp $4,%r12; jae 8f
    lea var_target(%rip),%rdx; mov %r12,%rsi; shl $11,%rsi; add %rdx,%rsi
    mov -8(%rbp),%rdx; mov %rax,(%rsi,%rdx,8); inc %r12
8:  inc %rbx; jmp 1b
9:  pop %r12; pop %rbx; leave; ret
holder_has_target: # rdi holder rsi target -> rax 1/0
    lea var_target(%rip),%rcx; xor %rax,%rax
1:  cmp $4,%rax; jae 9f
    mov %rax,%rdx; shl $11,%rdx; add %rcx,%rdx
    cmp %rsi,(%rdx,%rdi,8); je 8f
    inc %rax; jmp 1b
8:  mov $1,%rax; ret
9:  xor %eax,%eax; ret
check_dangling: # rdi holder depth; expr_targ target deeper -> die_borrow
    xor %rcx,%rcx
1:  cmp $4,%rcx; jae 9f
    lea expr_targ(%rip),%rax; mov (%rax,%rcx,8),%rax
    cmp $0,%rax; jl 8f
    lea var_depth(%rip),%rdx; cmp %rdi,(%rdx,%rax,8); ja die_borrow
8:  inc %rcx; jmp 1b
9:  ret
field_bit: # rsi ordinal -> rax bit (ordinal capped at 62)
    mov %rsi,%rcx; cmp $62,%rcx; jbe 1f; mov $62,%rcx
1:  mov $1,%rax; shl %cl,%rax; ret
check_field_not_moved: # rdi var idx rsi ordinal
    push %rdi; call field_bit; pop %rdi
    lea field_mask(%rip),%rcx; test %rax,(%rcx,%rdi,8); jnz die_move; ret
mark_field_moved: # rdi var idx rsi ordinal
    push %rdi; call field_bit; pop %rdi
    lea field_mask(%rip),%rcx; or %rax,(%rcx,%rdi,8); ret
clear_field_moved: # rdi var idx rsi ordinal
    push %rdi; call field_bit; pop %rdi; not %rax
    lea field_mask(%rip),%rcx; and %rax,(%rcx,%rdi,8); ret
check_whole_not_partial: # rdi var idx; mask!=0 -> die_move
    lea field_mask(%rip),%rcx; cmpq $0,(%rcx,%rdi,8); jne die_move; ret
pin_push: # rdi var idx; pin bare holder arg against nll_release
    cmp $0,%rdi; jl 9f
    push %rdi; mov %rdi,%rax; call varentry; mov 24(%rax),%rax
    call is_ref_type; pop %rdi; test %rax,%rax; jz 9f
    mov pin_count(%rip),%rcx; cmp $64,%rcx; jae 9f
    lea pin_idx(%rip),%rax; mov %rdi,(%rax,%rcx,8); incq pin_count(%rip)
9:  ret
is_pinned: # rdi var idx -> rax 1/0
    xor %rcx,%rcx
1:  cmp pin_count(%rip),%rcx; jae 9f
    lea pin_idx(%rip),%rax; cmp %rdi,(%rax,%rcx,8); je 8f
    inc %rcx; jmp 1b
8:  mov $1,%rax; ret
9:  xor %eax,%eax; ret
# ---- step44 disjoint-field borrows (mirror stage1 dj_*) ----
# holder_field[idx]: 0 whole, else top field ordinal+1.
dj_conflict: # rdi tidx, rsi field (-1 whole), rdx ismut -> die_borrow
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    push %rbx; push %r12; push %r13
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    movq $0,-32(%rbp); movq $0,-40(%rbp); xor %rbx,%rbx
1:  cmp varcount(%rip),%rbx; jae 5f
    mov %rbx,%rax; call varentry; mov 24(%rax),%rax; mov %rax,-48(%rbp)
    call is_ref_type; test %rax,%rax; jz 4f
    mov %rbx,%rdi; mov -8(%rbp),%rsi; call holder_has_target
    test %rax,%rax; jz 4f
    lea holder_field(%rip),%rcx; mov (%rcx,%rbx,8),%r12
    xor %r13,%r13
    test %r12,%r12; jz 2f
    cmpq $0,-16(%rbp); jl 2f
    mov -16(%rbp),%rax; inc %rax; cmp %rax,%r12; jne 3f
2:  mov $1,%r13
3:  mov -48(%rbp),%rax; call is_mut_ref_type; test %rax,%rax; jnz 31f
    incq -32(%rbp)
    cmpq $0,-24(%rbp); je 4f
    test %r13,%r13; jnz die_borrow
    jmp 4f
31: incq -40(%rbp)
    test %r13,%r13; jnz die_borrow
4:  inc %rbx; jmp 1b
5:  mov -8(%rbp),%rax; call varentry
    mov 48(%rax),%rcx; sub -32(%rbp),%rcx
    mov 56(%rax),%rdx; sub -40(%rbp),%rdx
    cmp $0,%rdx; jg die_borrow
    cmpq $0,-24(%rbp); je 9f
    cmp $0,%rcx; jg die_borrow
9:  pop %r13; pop %r12; pop %rbx; leave; ret
dj_push: # rdi value
    mov dj_depth(%rip),%rcx; cmp $256,%rcx; jae die
    lea dj_stack(%rip),%rax; mov %rdi,(%rax,%rcx,8); incq dj_depth(%rip); ret
dj_pop: # -> rax
    decq dj_depth(%rip); mov dj_depth(%rip),%rcx
    lea dj_stack(%rip),%rax; mov (%rax,%rcx,8),%rax; ret
dj_scan: # RHS exactly &ident.field ; -> rax field+1 else 0, no consume
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    push %rbx; push %r12; push %r13
    mov pos(%rip),%rax; mov %rax,-8(%rbp); movq $0,-56(%rbp)
    call skip; call peekc; cmp $38,%rax; jne dj_scan_no
    incq pos(%rip); call skip
    call peekident; test %rdx,%rdx; jz dj_scan_no
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    cmp $9,%rax; jne 1f; add %rdx,pos(%rip); call skip
1:  call peekident; test %rdx,%rdx; jz dj_scan_no
    mov %rax,-16(%rbp); mov %rdx,-24(%rbp)
    call findvaridx; cmp $0,%rax; jl dj_scan_no
    mov %rax,%rbx; call varentry
    cmpq $6,24(%rax); jne dj_scan_no
    mov 40(%rax),%rax; mov %rax,-32(%rbp)
    mov -16(%rbp),%rax; add -24(%rbp),%rax; mov %rax,pos(%rip)
    call skip; call peekc; cmp $46,%rax; jne dj_scan_no
    incq pos(%rip); call skip
    call peekident; test %rdx,%rdx; jz dj_scan_no
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov -32(%rbp),%rax; call struct_entry
    mov -40(%rbp),%rsi; mov -48(%rbp),%rdx; call find_member
    cmp $0,%rax; jl dj_scan_no
    inc %rax; mov %rax,-56(%rbp)
    mov -40(%rbp),%rax; add -48(%rbp),%rax; mov %rax,pos(%rip)
    call skip; call peekc; cmp $59,%rax; je dj_scan_out
    movq $0,-56(%rbp)
    jmp dj_scan_out
dj_scan_no:
    movq $0,-56(%rbp)
dj_scan_out:
    mov -8(%rbp),%rax; mov %rax,pos(%rip)
    mov -56(%rbp),%rax
    pop %r13; pop %r12; pop %rbx; leave; ret
release_holder: # rax idx: release all holder targets (shared dec / mut clear)
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    push %rbx; push %r12; push %r13
    mov %rax,-8(%rbp)
    call varentry; mov 40(%rax),%rcx; mov %rcx,-24(%rbp)
    mov 24(%rax),%rax; mov %rax,-16(%rbp)
    call is_ref_type; test %rax,%rax; jnz rh_go
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; call s46_holder
    test %rax,%rax; jz 9f
rh_go:
    xor %rbx,%rbx
1:  cmp $4,%rbx; jae 9f
    lea var_target(%rip),%rcx; mov %rbx,%rdx; shl $11,%rdx; add %rdx,%rcx
    mov -8(%rbp),%rax; mov (%rcx,%rax,8),%r12
    cmp $0,%r12; jl 8f
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; call s46_holder
    cmp $2,%rax; je 2f
    mov -16(%rbp),%rax; call is_mut_ref_type; test %rax,%rax; jnz 2f
    mov %r12,%rax; call varentry
    cmpq $0,48(%rax); jle 8f; decq 48(%rax); jmp 8f
2:  mov %r12,%rax; call varentry; cmpq $0,56(%rax); jle 8f; decq 56(%rax)
8:  inc %rbx; jmp 1b
9:  mov -8(%rbp),%rdi; call clear_var_targets
    pop %r13; pop %r12; pop %rbx; leave; ret
# ---- Step44 Polonius-style CFG loan liveness (stage0 asm) ----
# Mirror of the stage1 lv_* module: structured CFG liveness query for
# nll_release. Positions are source pointers. State st = alive +
# 2*shadowed; exit mask fall st -> bit st, break -> bit 4+st,
# continue -> bit 8+st. Any structural surprise sets lv_fallback and
# the caller uses the old textual scan. Frame record 64B: kind, end,
# cont, x, y, z, w, pad. Kinds: 0 block, 1 if-then, 2 if-else,
# 3 while-body, 4 match-arm, 5 if-cond, 6 while-cond, 7 fallback.
lv_skip: # rdi i, rsi end -> rax
    mov %rdi,%rax
1:  cmp %rsi,%rax; jae 9f; movzbq (%rax),%rcx
    cmp $32,%rcx; je 2f; cmp $9,%rcx; je 2f
    cmp $10,%rcx; je 2f; cmp $13,%rcx; jne 3f
2:  inc %rax; jmp 1b
3:  cmp $47,%rcx; jne 9f
    lea 1(%rax),%rcx; cmp %rsi,%rcx; jae 9f
    cmpb $47,1(%rax); jne 9f
    add $2,%rax
4:  cmp %rsi,%rax; jae 9f; cmpb $10,(%rax); je 1b; inc %rax; jmp 4b
9:  ret
lv_ident_len: # rdi i, rsi end -> rax len
    xor %rax,%rax
1:  lea (%rdi,%rax),%rcx; cmp %rsi,%rcx; jae 9f
    movzbq (%rcx),%rcx; push %rax; push %rdi; push %rsi
    call idir_isident; mov %rax,%rcx; pop %rsi; pop %rdi; pop %rax
    test %rcx,%rcx; jz 9f; inc %rax; jmp 1b
9:  ret
lv_str_end: # rdi i at quote, rsi end -> rax after quote
    lea 1(%rdi),%rax
1:  cmp %rsi,%rax; jae 9f; movzbq (%rax),%rcx; inc %rax
    cmp $92,%rcx; jne 2f; inc %rax; jmp 1b
2:  cmp $34,%rcx; jne 1b
9:  ret
lv_match_brace: # rdi i at {, rsi end -> rax } ptr or -1
    push %rbx; push %r12; push %r13
    mov %rdi,%rbx; mov %rsi,%r12; xor %r13,%r13
1:  cmp %r12,%rbx; jae 8f; movzbq (%rbx),%rcx
    cmp $34,%rcx; jne 2f
    mov %rbx,%rdi; mov %r12,%rsi; call lv_str_end; mov %rax,%rbx; jmp 1b
2:  cmp $47,%rcx; jne 3f
    lea 1(%rbx),%rax; cmp %r12,%rax; jae 3f
    cmpb $47,1(%rbx); jne 3f
    mov %rbx,%rdi; mov %r12,%rsi; call lv_skip; mov %rax,%rbx; jmp 1b
3:  cmp $123,%rcx; jne 4f; inc %r13; jmp 5f
4:  cmp $125,%rcx; jne 5f; dec %r13; jnz 5f
    mov %rbx,%rax; jmp 9f
5:  inc %rbx; jmp 1b
8:  mov $-1,%rax
9:  pop %r13; pop %r12; pop %rbx; ret
lv_find_brace: # rdi i, rsi end -> rax { ptr at depth0 or -1
    push %rbx; push %r12; push %r13
    mov %rdi,%rbx; mov %rsi,%r12; xor %r13,%r13
1:  cmp %r12,%rbx; jae 8f; movzbq (%rbx),%rcx
    cmp $34,%rcx; jne 2f
    mov %rbx,%rdi; mov %r12,%rsi; call lv_str_end; mov %rax,%rbx; jmp 1b
2:  cmp $40,%rcx; je 21f; cmp $91,%rcx; jne 22f
21: inc %r13; jmp 5f
22: cmp $41,%rcx; je 23f; cmp $93,%rcx; jne 3f
23: dec %r13; jmp 5f
3:  test %r13,%r13; jnz 5f
    cmp $123,%rcx; jne 4f; mov %rbx,%rax; jmp 9f
4:  cmp $59,%rcx; je 8f; cmp $125,%rcx; je 8f
5:  inc %rbx; jmp 1b
8:  mov $-1,%rax
9:  pop %r13; pop %r12; pop %rbx; ret
lv_stmt_end: # rdi i, rsi end -> rax ; or } ptr or end
    push %rbx; push %r12; push %r13
    mov %rdi,%rbx; mov %rsi,%r12; xor %r13,%r13
1:  cmp %r12,%rbx; jae 7f; movzbq (%rbx),%rcx
    cmp $34,%rcx; jne 2f
    mov %rbx,%rdi; mov %r12,%rsi; call lv_str_end; mov %rax,%rbx; jmp 1b
2:  cmp $47,%rcx; jne 3f
    lea 1(%rbx),%rax; cmp %r12,%rax; jae 3f
    cmpb $47,1(%rbx); jne 3f
    mov %rbx,%rdi; mov %r12,%rsi; call lv_skip; mov %rax,%rbx; jmp 1b
3:  cmp $40,%rcx; je 31f; cmp $91,%rcx; je 31f; cmp $123,%rcx; jne 32f
31: inc %r13; jmp 5f
32: cmp $41,%rcx; je 33f; cmp $93,%rcx; jne 34f
33: dec %r13; jmp 5f
34: cmp $125,%rcx; jne 4f
    test %r13,%r13; jnz 35f; mov %rbx,%rax; jmp 9f
35: dec %r13; jmp 5f
4:  test %r13,%r13; jnz 5f
    cmp $59,%rcx; jne 5f; mov %rbx,%rax; jmp 9f
5:  inc %rbx; jmp 1b
7:  mov %r12,%rax
9:  pop %r13; pop %r12; pop %rbx; ret
lv_bc: # rdi mask -> rax break/cont bits
    mov %rdi,%rax; and $0xff0,%rax; ret
lv_fall_state: # rdi mask, rsi shadow_before -> rax state or -1
    xor %rcx,%rcx; xor %rdx,%rdx; xor %r8,%r8
1:  cmp $4,%rcx; jae 2f
    bt %rcx,%rdi; jnc 11f
    mov $1,%rdx; test $1,%rcx; jz 11f; mov $1,%r8
11: inc %rcx; jmp 1b
2:  test %rdx,%rdx; jnz 3f; mov $-1,%rax; ret
3:  lea (%r8,%rsi,2),%rax; ret
lv_name_eq: # rdi ptr, rsi len -> rax 1 if holder name
    cmp lv_name_len(%rip),%rsi; jne 8f
    mov lv_name_ptr(%rip),%rdx; xor %rcx,%rcx
1:  cmp %rsi,%rcx; jae 7f
    mov (%rdi,%rcx),%al; cmp %al,(%rdx,%rcx); jne 8f
    inc %rcx; jmp 1b
7:  mov $1,%rax; ret
8:  xor %eax,%eax; ret
lv_scan_expr: # rdi i, rsi end, rdx st
    test $1,%rdx; jz 99f; test $2,%rdx; jnz 99f
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    push %rbx; push %r12; push %r13
    mov %rdi,%rbx; mov %rsi,%r12; movq $0,-8(%rbp)
1:  cmp %r12,%rbx; jae 9f
    cmpq $0,lv_used(%rip); jne 9f
    movzbq (%rbx),%rcx
    cmp $34,%rcx; jne 2f
    mov %rbx,%rdi; mov %r12,%rsi; call lv_str_end
    mov %rax,%rbx; movq $34,-8(%rbp); jmp 1b
2:  cmp $47,%rcx; jne 3f
    lea 1(%rbx),%rax; cmp %r12,%rax; jae 3f
    cmpb $47,1(%rbx); jne 3f
    mov %rbx,%rdi; mov %r12,%rsi; call lv_skip; mov %rax,%rbx; jmp 1b
3:  cmp $124,%rcx; jne 4f
    lea 1(%rbx),%rdi; mov %r12,%rsi; call lv_skip
    mov %rax,%rdi; mov %r12,%rsi; call lv_ident_len
    test %rax,%rax; jz 31f
    mov %rax,%rsi; call lv_name_eq
    test %rax,%rax; jz 31f; movq $1,lv_fallback(%rip)
31: movq $124,-8(%rbp); inc %rbx; jmp 1b
4:  mov %rcx,%r13
    push %rcx; call idir_isident; pop %rcx
    test %rax,%rax; jz 6f
    mov %rbx,%rdi; mov %r12,%rsi; call lv_ident_len
    mov %rax,-16(%rbp)
    mov %rbx,%rdi; mov %rax,%rsi; call lv_name_eq
    test %rax,%rax; jz 5f
    cmpq $46,-8(%rbp); je 5f
    mov %rbx,%rdi; add -16(%rbp),%rdi; mov %r12,%rsi; call lv_skip
    cmp %r12,%rax; jae 41f
    cmpb $58,(%rax); jne 41f
    lea 1(%rax),%rcx; cmp %r12,%rcx; jae 5f
    cmpb $58,1(%rax); jne 5f
41: movq $1,lv_used(%rip)
5:  movq $65,-8(%rbp); add -16(%rbp),%rbx; jmp 1b
6:  cmp $32,%r13; je 61f; cmp $9,%r13; je 61f
    cmp $10,%r13; je 61f; cmp $13,%r13; je 61f
    mov %r13,-8(%rbp)
61: inc %rbx; jmp 1b
9:  pop %r13; pop %r12; pop %rbx; leave
99: ret
lv_if_after: # rdi i (after if kw), rsi end -> rax after-if ptr or -1
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    push %rbx; push %r12
    mov %rsi,%r12
    call lv_find_brace; cmp $0,%rax; jl 8f
    mov %rax,%rdi; mov %r12,%rsi; call lv_match_brace
    cmp $0,%rax; jl 8f; mov %rax,-8(%rbp)
    lea 1(%rax),%rdi; mov %r12,%rsi; call lv_skip; mov %rax,%rbx
    mov %rbx,%rdi; mov %r12,%rsi; call lv_ident_len
    test %rax,%rax; jz 7f
    mov %rbx,%rax; mov %rax,%rdi
    mov %rbx,%rax; push %rax
    mov %rbx,%rdi; mov %r12,%rsi; call lv_ident_len
    mov %rax,%rdx; pop %rax; call kwid
    cmp $5,%rax; jne 7f
    mov %rbx,%rdi; mov %r12,%rsi; call lv_ident_len
    lea (%rbx,%rax),%rdi; mov %r12,%rsi; call lv_skip; mov %rax,%rbx
    mov %rbx,%rdi; mov %r12,%rsi; call lv_ident_len
    test %rax,%rax; jz 6f
    mov %rax,%rdx; mov %rbx,%rax; call kwid
    cmp $4,%rax; jne 6f
    mov %rbx,%rdi; mov %r12,%rsi; call lv_ident_len
    lea (%rbx,%rax),%rdi; mov %r12,%rsi; call lv_if_after
    jmp 9f
6:  cmp %r12,%rbx; jae 8f
    cmpb $123,(%rbx); jne 8f
    mov %rbx,%rdi; mov %r12,%rsi; call lv_match_brace
    cmp $0,%rax; jl 8f; inc %rax; jmp 9f
7:  mov -8(%rbp),%rax; inc %rax; jmp 9f
8:  mov $-1,%rax
9:  pop %r12; pop %rbx; leave; ret
lv_seq: # rdi i, rsi end, rdx st -> rax exit mask
    push %rbp; mov %rsp,%rbp; sub $160,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    movq $0,-32(%rbp)
    incq lv_depth(%rip); cmpq $400,lv_depth(%rip); jbe 1f
    movq $1,lv_fallback(%rip)
1:  mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call lv_skip
    mov %rax,-8(%rbp)
    cmp -16(%rbp),%rax; jae lv_seq_fall
    movzbq (%rax),%rcx
    cmp $125,%rcx; jne 2f
    movq $1,lv_fallback(%rip); jmp lv_seq_fall
2:  cmp $123,%rcx; jne lv_seq_ident
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call lv_match_brace
    cmp $0,%rax; jge 21f
    movq $1,lv_fallback(%rip); jmp lv_seq_fall
21: mov %rax,-56(%rbp)
    mov -8(%rbp),%rdi; inc %rdi; mov %rax,%rsi; mov -24(%rbp),%rdx
    call lv_seq; mov %rax,-80(%rbp)
    mov %rax,%rdi; call lv_bc; or %rax,-32(%rbp)
    mov -24(%rbp),%rsi; shr $1,%rsi; mov -80(%rbp),%rdi
    call lv_fall_state; cmp $0,%rax; jl lv_seq_bc
    mov %rax,-24(%rbp)
    mov -56(%rbp),%rax; inc %rax; mov %rax,-8(%rbp); jmp 1b
lv_seq_ident:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call lv_ident_len
    mov %rax,-40(%rbp); movq $0,-48(%rbp)
    test %rax,%rax; jz lv_seq_expr
    mov -8(%rbp),%rax; mov -40(%rbp),%rdx; call kwid
    mov %rax,-48(%rbp)
    cmp $2,%rax; je lv_seq_let
    cmp $3,%rax; je lv_seq_return
    cmp $71,%rax; je lv_seq_break
    cmp $72,%rax; je lv_seq_continue
    cmp $4,%rax; je lv_seq_if
    cmp $6,%rax; je lv_seq_while
    cmp $15,%rax; je lv_seq_match
    cmp $34,%rax; je lv_seq_defer
    cmp $33,%rax; je lv_seq_unsafe
    cmp $1,%rax; jne lv_seq_expr
    movq $1,lv_fallback(%rip); jmp lv_seq_fall
lv_seq_let:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call lv_stmt_end
    mov %rax,-56(%rbp)
    mov -8(%rbp),%rdi; add -40(%rbp),%rdi; mov -16(%rbp),%rsi
    call lv_skip; mov %rax,-64(%rbp)
    mov %rax,%rdi; mov -16(%rbp),%rsi; call lv_ident_len
    test %rax,%rax; jz 11f
    mov %rax,%rdx; mov -64(%rbp),%rax; call kwid
    cmp $9,%rax; jne 11f
    mov -64(%rbp),%rdi; mov -16(%rbp),%rsi; call lv_ident_len
    add %rax,-64(%rbp)
    mov -64(%rbp),%rdi; mov -16(%rbp),%rsi; call lv_skip
    mov %rax,-64(%rbp)
11: mov -64(%rbp),%rdi; mov -16(%rbp),%rsi; call lv_ident_len
    mov %rax,-72(%rbp)
    test %rax,%rax; jnz 12f; movq $1,lv_fallback(%rip)
12: mov -64(%rbp),%rax; add -72(%rbp),%rax; mov %rax,-80(%rbp)
    movq $0,-88(%rbp); movq $-1,-96(%rbp)
13: mov -80(%rbp),%rax; cmp -56(%rbp),%rax; jae 16f
    movzbq (%rax),%rcx
    cmp $34,%rcx; jne 14f
    mov -80(%rbp),%rdi; mov -56(%rbp),%rsi; call lv_str_end
    mov %rax,-80(%rbp); jmp 13b
14: cmp $40,%rcx; je 141f; cmp $91,%rcx; je 141f; cmp $123,%rcx; jne 142f
141: incq -88(%rbp); jmp 15f
142: cmp $41,%rcx; je 143f; cmp $93,%rcx; je 143f; cmp $125,%rcx; jne 144f
143: decq -88(%rbp); jmp 15f
144: cmpq $0,-88(%rbp); jne 15f
    cmp $61,%rcx; jne 15f
    mov -80(%rbp),%rax; lea 1(%rax),%rcx; cmp -56(%rbp),%rcx; jae 145f
    cmpb $61,1(%rax); je 15f; cmpb $62,1(%rax); je 15f
145: mov -80(%rbp),%rax; inc %rax; mov %rax,-96(%rbp); jmp 16f
15: incq -80(%rbp); jmp 13b
16: cmpq $0,-96(%rbp); jl 17f
    mov -96(%rbp),%rdi; mov -56(%rbp),%rsi; mov -24(%rbp),%rdx
    call lv_scan_expr
17: mov -64(%rbp),%rdi; mov -72(%rbp),%rsi; call lv_name_eq
    test %rax,%rax; jz 18f
    mov -24(%rbp),%rax; and $1,%rax; add $2,%rax; mov %rax,-24(%rbp)
18: mov -56(%rbp),%rax; inc %rax; mov %rax,-8(%rbp); jmp 1b
lv_seq_return:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call lv_stmt_end
    mov %rax,%rsi; mov -8(%rbp),%rdi; add -40(%rbp),%rdi
    mov -24(%rbp),%rdx; call lv_scan_expr
    jmp lv_seq_bc
lv_seq_break:
    mov -32(%rbp),%rax; mov -24(%rbp),%rcx; add $4,%rcx
    bts %rcx,%rax; jmp lv_seq_out
lv_seq_continue:
    mov -32(%rbp),%rax; mov -24(%rbp),%rcx; add $8,%rcx
    bts %rcx,%rax; jmp lv_seq_out
lv_seq_defer:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call lv_stmt_end
    mov %rax,-56(%rbp)
    mov -8(%rbp),%rdi; add -40(%rbp),%rdi; mov %rax,%rsi
    mov -24(%rbp),%rdx; call lv_scan_expr
    mov -56(%rbp),%rax; inc %rax; mov %rax,-8(%rbp); jmp 1b
lv_seq_unsafe:
    mov -8(%rbp),%rdi; add -40(%rbp),%rdi; mov -16(%rbp),%rsi
    call lv_skip; mov %rax,-56(%rbp)
    cmp -16(%rbp),%rax; jae lv_seq_expr
    cmpb $123,(%rax); jne lv_seq_expr
    mov %rax,%rdi; mov -16(%rbp),%rsi; call lv_match_brace
    cmp $0,%rax; jge 21f
    movq $1,lv_fallback(%rip); jmp lv_seq_fall
21: mov %rax,-64(%rbp)
    mov -56(%rbp),%rdi; inc %rdi; mov %rax,%rsi; mov -24(%rbp),%rdx
    call lv_seq; mov %rax,-80(%rbp)
    mov %rax,%rdi; call lv_bc; or %rax,-32(%rbp)
    mov -24(%rbp),%rsi; shr $1,%rsi; mov -80(%rbp),%rdi
    call lv_fall_state; cmp $0,%rax; jl lv_seq_bc
    mov %rax,-24(%rbp)
    mov -64(%rbp),%rax; inc %rax; mov %rax,-8(%rbp); jmp 1b
lv_seq_if:
    mov -8(%rbp),%rdi; add -40(%rbp),%rdi; mov -16(%rbp),%rsi
    call lv_find_brace; mov %rax,-64(%rbp)
    cmp $0,%rax; jge 21f; movq $1,lv_fallback(%rip); jmp lv_seq_fall
21: mov %rax,%rdi; mov -16(%rbp),%rsi; call lv_match_brace
    mov %rax,-72(%rbp)
    cmp $0,%rax; jge 22f; movq $1,lv_fallback(%rip); jmp lv_seq_fall
22: mov -8(%rbp),%rdi; add -40(%rbp),%rdi; mov -64(%rbp),%rsi
    mov -24(%rbp),%rdx; call lv_scan_expr
    mov -64(%rbp),%rdi; inc %rdi; mov -72(%rbp),%rsi; mov -24(%rbp),%rdx
    call lv_seq; mov %rax,-80(%rbp)
    xor %eax,%eax; mov -24(%rbp),%rcx; bts %rcx,%rax; mov %rax,-88(%rbp)
    mov -72(%rbp),%rax; inc %rax; mov %rax,-96(%rbp)
    mov -72(%rbp),%rdi; inc %rdi; mov -16(%rbp),%rsi; call lv_skip
    mov %rax,-104(%rbp)
    mov %rax,%rdi; mov -16(%rbp),%rsi; call lv_ident_len
    test %rax,%rax; jz 29f
    mov %rax,%rdx; mov -104(%rbp),%rax; call kwid
    cmp $5,%rax; jne 29f
    mov -104(%rbp),%rdi; mov -16(%rbp),%rsi; call lv_ident_len
    add %rax,-104(%rbp)
    mov -104(%rbp),%rdi; mov -16(%rbp),%rsi; call lv_skip
    mov %rax,-104(%rbp)
    mov %rax,%rdi; mov -16(%rbp),%rsi; call lv_ident_len
    test %rax,%rax; jz 26f
    mov %rax,%rdx; mov -104(%rbp),%rax; call kwid
    cmp $4,%rax; jne 26f
    # else-if: stage0 syntax rejects later; scan structurally anyway
    mov -104(%rbp),%rdi; mov -16(%rbp),%rsi; call lv_ident_len
    mov -104(%rbp),%rdi; add %rax,%rdi; mov -16(%rbp),%rsi
    call lv_if_after; mov %rax,-96(%rbp)
    cmp $0,%rax; jge 25f
    movq $1,lv_fallback(%rip); mov -16(%rbp),%rax; mov %rax,-96(%rbp)
25: mov -104(%rbp),%rdi; mov -96(%rbp),%rsi; mov -24(%rbp),%rdx
    call lv_seq; mov %rax,-88(%rbp); jmp 29f
26: mov -104(%rbp),%rax; cmp -16(%rbp),%rax; jae 28f
    cmpb $123,(%rax); jne 28f
    mov %rax,%rdi; mov -16(%rbp),%rsi; call lv_match_brace
    cmp $0,%rax; jl 28f
    mov %rax,-112(%rbp)
    mov -104(%rbp),%rdi; inc %rdi; mov %rax,%rsi; mov -24(%rbp),%rdx
    call lv_seq; mov %rax,-88(%rbp)
    mov -112(%rbp),%rax; inc %rax; mov %rax,-96(%rbp); jmp 29f
28: movq $1,lv_fallback(%rip)
29: mov -80(%rbp),%rax; or -88(%rbp),%rax; mov %rax,-80(%rbp)
    mov %rax,%rdi; call lv_bc; or %rax,-32(%rbp)
    mov -24(%rbp),%rsi; shr $1,%rsi; mov -80(%rbp),%rdi
    call lv_fall_state; cmp $0,%rax; jl lv_seq_bc
    mov %rax,-24(%rbp); mov -96(%rbp),%rax; mov %rax,-8(%rbp); jmp 1b
lv_seq_while:
    mov -8(%rbp),%rdi; add -40(%rbp),%rdi; mov -16(%rbp),%rsi
    call lv_find_brace; mov %rax,-64(%rbp)
    cmp $0,%rax; jge 21f; movq $1,lv_fallback(%rip); jmp lv_seq_fall
21: mov %rax,%rdi; mov -16(%rbp),%rsi; call lv_match_brace
    mov %rax,-72(%rbp)
    cmp $0,%rax; jge 22f; movq $1,lv_fallback(%rip); jmp lv_seq_fall
22: mov -8(%rbp),%rdi; add -40(%rbp),%rdi; mov -64(%rbp),%rsi
    mov -24(%rbp),%rdx; call lv_scan_expr
    mov -64(%rbp),%rdi; inc %rdi; mov -72(%rbp),%rsi; mov -24(%rbp),%rdx
    call lv_seq; mov %rax,-80(%rbp)
    mov -24(%rbp),%rax; and $1,%rax; mov %rax,-88(%rbp)
    xor %rbx,%rbx
23: cmp $4,%rbx; jae 24f
    lea 4(%rbx),%rcx; bt %rcx,-80(%rbp); jnc 231f
    test $1,%rbx; jz 231f; movq $1,-88(%rbp)
231: inc %rbx; jmp 23b
24: mov -24(%rbp),%rax; and $2,%rax; add -88(%rbp),%rax
    mov %rax,-24(%rbp)
    mov -72(%rbp),%rax; inc %rax; mov %rax,-8(%rbp); jmp 1b
lv_seq_match:
    mov -8(%rbp),%rdi; add -40(%rbp),%rdi; mov -16(%rbp),%rsi
    call lv_find_brace; mov %rax,-64(%rbp)
    cmp $0,%rax; jge 21f; movq $1,lv_fallback(%rip); jmp lv_seq_fall
21: mov %rax,%rdi; mov -16(%rbp),%rsi; call lv_match_brace
    mov %rax,-72(%rbp)
    cmp $0,%rax; jge 22f; movq $1,lv_fallback(%rip); jmp lv_seq_fall
22: mov -8(%rbp),%rdi; add -40(%rbp),%rdi; mov -64(%rbp),%rsi
    mov -24(%rbp),%rdx; call lv_scan_expr
    movq $0,-80(%rbp); movq $0,-88(%rbp)
    mov -64(%rbp),%rax; inc %rax; mov %rax,-96(%rbp)
23: mov -96(%rbp),%rdi; mov -72(%rbp),%rsi; call lv_skip
    mov %rax,-96(%rbp)
    cmp -72(%rbp),%rax; jae 29f
    cmpb $44,(%rax); jne 24f
    incq -96(%rbp); jmp 23b
24: movq $0,-104(%rbp)
    mov -96(%rbp),%rax; mov %rax,-112(%rbp)
    movq $0,-120(%rbp); movq $-1,-128(%rbp)
25: mov -112(%rbp),%rax; cmp -72(%rbp),%rax; jae 26f
    movzbq (%rax),%rcx
    cmp $40,%rcx; jne 251f; incq -120(%rbp); jmp 253f
251: cmp $41,%rcx; jne 252f; decq -120(%rbp); jmp 253f
252: cmp $61,%rcx; jne 253f
    cmpq $0,-120(%rbp); jne 253f
    lea 1(%rax),%rdx; cmp -72(%rbp),%rdx; jae 253f
    cmpb $62,1(%rax); jne 253f
    mov %rax,-128(%rbp); jmp 26f
253: cmpq $0,-120(%rbp); jle 254f
    movzbq (%rax),%rcx; call idir_isident
    test %rax,%rax; jz 254f
    mov -112(%rbp),%rdi; mov -72(%rbp),%rsi; call lv_ident_len
    mov %rax,-136(%rbp)
    mov -112(%rbp),%rdi; mov %rax,%rsi; call lv_name_eq
    test %rax,%rax; jz 2531f; movq $1,-104(%rbp)
2531: mov -136(%rbp),%rax; add %rax,-112(%rbp); jmp 25b
254: incq -112(%rbp); jmp 25b
26: cmpq $0,-128(%rbp); jge 27f
    movq $1,lv_fallback(%rip); jmp 29f
27: mov -128(%rbp),%rdi; add $2,%rdi; mov -72(%rbp),%rsi; call lv_skip
    mov %rax,-112(%rbp)
    cmp -72(%rbp),%rax; jae 28f
    cmpb $123,(%rax); jne 28f
    mov %rax,%rdi; mov -72(%rbp),%rsi; call lv_match_brace
    cmp $0,%rax; jl 28f
    mov %rax,-136(%rbp)
    mov -24(%rbp),%rax; mov %rax,-144(%rbp)
    cmpq $0,-104(%rbp); je 271f
    and $1,%rax; add $2,%rax; mov %rax,-144(%rbp)
271: mov -112(%rbp),%rdi; inc %rdi; mov -136(%rbp),%rsi
    mov -144(%rbp),%rdx; call lv_seq
    or %rax,-80(%rbp); incq -88(%rbp)
    mov -136(%rbp),%rax; inc %rax; mov %rax,-96(%rbp); jmp 23b
28: movq $1,lv_fallback(%rip)
29: cmpq $0,-88(%rbp); jne 291f; movq $1,lv_fallback(%rip)
291: mov -80(%rbp),%rdi; call lv_bc; or %rax,-32(%rbp)
    mov -24(%rbp),%rsi; shr $1,%rsi; mov -80(%rbp),%rdi
    call lv_fall_state; cmp $0,%rax; jl lv_seq_bc
    mov %rax,-24(%rbp)
    mov -72(%rbp),%rax; inc %rax; mov %rax,-8(%rbp); jmp 1b
lv_seq_expr:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call lv_stmt_end
    mov %rax,-56(%rbp); movq $0,-64(%rbp)
    mov -8(%rbp),%rdi; mov -40(%rbp),%rsi; call lv_name_eq
    test %rax,%rax; jz 32f
    cmpq $0,-40(%rbp); je 32f
    mov -8(%rbp),%rdi; add -40(%rbp),%rdi; mov -56(%rbp),%rsi
    call lv_skip; mov %rax,-72(%rbp)
    cmp -56(%rbp),%rax; jae 32f
    cmpb $61,(%rax); jne 32f
    lea 1(%rax),%rcx; cmp -56(%rbp),%rcx; jae 31f
    cmpb $61,1(%rax); je 32f; cmpb $62,1(%rax); je 32f
31: movq $1,-64(%rbp)
    mov -72(%rbp),%rdi; inc %rdi; mov -56(%rbp),%rsi
    mov -24(%rbp),%rdx; call lv_scan_expr
32: cmpq $0,-64(%rbp); jne 33f
    mov -8(%rbp),%rdi; mov -56(%rbp),%rsi; mov -24(%rbp),%rdx
    call lv_scan_expr; jmp 34f
33: cmpq $0,-24(%rbp); jne 34f
    # st shadowed bit only: keep; alive+shadow: kill alive
34: cmpq $0,-64(%rbp); je 35f
    mov -24(%rbp),%rax; and $2,%rax; mov %rax,-24(%rbp)
35: mov -56(%rbp),%rax; inc %rax; mov %rax,-8(%rbp); jmp 1b
lv_seq_fall:
    mov -32(%rbp),%rax; mov -24(%rbp),%rcx; bts %rcx,%rax
    jmp lv_seq_out
lv_seq_bc:
    mov -32(%rbp),%rax
lv_seq_out:
    decq lv_depth(%rip)
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx; leave; ret
lv_push: # rdi kind, rsi end, rdx cont
    mov lv_nframes(%rip),%rcx; cmp $64,%rcx; jb 1f
    movq $1,lv_fallback(%rip); ret
1:  lea lv_frames(%rip),%rax; mov %rcx,%r8; shl $6,%r8; add %r8,%rax
    mov %rdi,(%rax); mov %rsi,8(%rax); mov %rdx,16(%rax)
    movq $0,24(%rax); movq $0,32(%rax); movq $0,40(%rax); movq $0,48(%rax)
    incq lv_nframes(%rip); ret
lv_push4: # rdi x, rsi y, rdx z, rcx w (last frame)
    mov lv_nframes(%rip),%rax; dec %rax; shl $6,%rax
    lea lv_frames(%rip),%r8; add %r8,%rax
    mov %rdi,24(%rax); mov %rsi,32(%rax); mov %rdx,40(%rax); mov %rcx,48(%rax)
    ret
lv_frame: # rdi level, rsi slot -> rax
    mov %rdi,%rax; shl $6,%rax; lea lv_frames(%rip),%rcx; add %rcx,%rax
    mov (%rax,%rsi,8),%rax; ret
lv_walk: # rdi i, rsi end, rdx pos
    push %rbp; mov %rsp,%rbp; sub $160,%rsp
    push %rbx; push %r12; push %r13
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    incq lv_depth(%rip); cmpq $400,lv_depth(%rip); jbe 1f
    movq $1,lv_fallback(%rip)
1:  mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call lv_skip
    mov %rax,-8(%rbp)
    cmp -16(%rbp),%rax; jae lv_walk_out
    cmp -24(%rbp),%rax; ja lv_walk_out
    movzbq (%rax),%rcx; mov %rcx,-32(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call lv_ident_len
    mov %rax,-40(%rbp); movq $0,-48(%rbp)
    test %rax,%rax; jz 2f
    mov -8(%rbp),%rax; mov -40(%rbp),%rdx; call kwid
    mov %rax,-48(%rbp)
2:  cmpq $123,-32(%rbp); jne lv_walk_kw
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call lv_match_brace
    cmp $0,%rax; jge 21f; movq $1,lv_fallback(%rip); jmp lv_walk_out
21: mov %rax,-56(%rbp)
    cmp -24(%rbp),%rax; jbe 22f
    xor %edi,%edi; mov %rax,%rsi; lea 1(%rax),%rdx; call lv_push
    mov -8(%rbp),%rdi; inc %rdi; mov -56(%rbp),%rsi; mov -24(%rbp),%rdx
    call lv_walk; jmp lv_walk_out
22: mov -56(%rbp),%rax; inc %rax; mov %rax,-8(%rbp); jmp 1b
lv_walk_kw:
    cmpq $4,-48(%rbp); je lv_walk_if
    cmpq $6,-48(%rbp); je lv_walk_while
    cmpq $15,-48(%rbp); je lv_walk_match
    cmpq $33,-48(%rbp); je lv_walk_unsafe
    jmp lv_walk_stmt
lv_walk_stmt:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call lv_stmt_end
    cmp -24(%rbp),%rax; jae lv_walk_out
    inc %rax; mov %rax,-8(%rbp); jmp 1b
lv_walk_unsafe:
    mov -8(%rbp),%rdi; add -40(%rbp),%rdi; mov -16(%rbp),%rsi
    call lv_skip; mov %rax,-56(%rbp)
    cmp -16(%rbp),%rax; jae lv_walk_stmt
    cmpb $123,(%rax); jne lv_walk_stmt
    mov %rax,%rdi; mov -16(%rbp),%rsi; call lv_match_brace
    cmp $0,%rax; jge 21f; movq $1,lv_fallback(%rip); jmp lv_walk_out
21: mov %rax,-64(%rbp)
    cmp -24(%rbp),%rax; jbe 22f
    mov -56(%rbp),%rax; cmp -24(%rbp),%rax; jae 22f
    xor %edi,%edi; mov -64(%rbp),%rsi; lea 1(%rsi),%rdx; call lv_push
    mov -56(%rbp),%rdi; inc %rdi; mov -64(%rbp),%rsi; mov -24(%rbp),%rdx
    call lv_walk; jmp lv_walk_out
22: mov -64(%rbp),%rax; inc %rax; mov %rax,-8(%rbp); jmp 1b
lv_walk_if:
    mov -8(%rbp),%rdi; add -40(%rbp),%rdi; mov -16(%rbp),%rsi
    call lv_find_brace; mov %rax,-56(%rbp)
    cmp $0,%rax; jge 21f; movq $1,lv_fallback(%rip); jmp lv_walk_out
21: mov %rax,%rdi; mov -16(%rbp),%rsi; call lv_match_brace
    mov %rax,-64(%rbp)
    cmp $0,%rax; jge 22f; movq $1,lv_fallback(%rip); jmp lv_walk_out
22: movq $-1,-72(%rbp); movq $-1,-80(%rbp)
    mov -64(%rbp),%rax; inc %rax; mov %rax,-88(%rbp)
    movq $-1,-96(%rbp)
    mov -64(%rbp),%rdi; inc %rdi; mov -16(%rbp),%rsi; call lv_skip
    mov %rax,-104(%rbp)
    mov %rax,%rdi; mov -16(%rbp),%rsi; call lv_ident_len
    test %rax,%rax; jz 29f
    mov %rax,%rdx; mov -104(%rbp),%rax; call kwid
    cmp $5,%rax; jne 29f
    mov -104(%rbp),%rdi; mov -16(%rbp),%rsi; call lv_ident_len
    add %rax,-104(%rbp)
    mov -104(%rbp),%rdi; mov -16(%rbp),%rsi; call lv_skip
    mov %rax,-104(%rbp)
    mov %rax,%rdi; mov -16(%rbp),%rsi; call lv_ident_len
    test %rax,%rax; jz 26f
    mov %rax,%rdx; mov -104(%rbp),%rax; call kwid
    cmp $4,%rax; jne 26f
    mov -104(%rbp),%rax; mov %rax,-96(%rbp); mov %rax,-72(%rbp)
    mov -104(%rbp),%rdi; mov -16(%rbp),%rsi; call lv_ident_len
    mov -104(%rbp),%rdi; add %rax,%rdi; mov -16(%rbp),%rsi
    call lv_if_after; mov %rax,-88(%rbp)
    dec %rax; mov %rax,-80(%rbp); jmp 29f
26: mov -104(%rbp),%rax; cmp -16(%rbp),%rax; jae 29f
    cmpb $123,(%rax); jne 29f
    mov %rax,-72(%rbp)
    mov %rax,%rdi; mov -16(%rbp),%rsi; call lv_match_brace
    mov %rax,-80(%rbp)
    cmp $0,%rax; jl 29f; inc %rax; mov %rax,-88(%rbp)
29: mov -56(%rbp),%rax; cmp -24(%rbp),%rax; jbe 30f
    mov $5,%rdi; mov -56(%rbp),%rsi; mov -88(%rbp),%rdx; call lv_push
    mov -56(%rbp),%rdi; mov -64(%rbp),%rsi
    mov -72(%rbp),%rdx; mov -80(%rbp),%rcx; call lv_push4
    jmp lv_walk_out
30: mov -64(%rbp),%rax; cmp -24(%rbp),%rax; jbe 31f
    mov $1,%rdi; mov -64(%rbp),%rsi; mov -88(%rbp),%rdx; call lv_push
    mov -56(%rbp),%rdi; inc %rdi; mov -64(%rbp),%rsi; mov -24(%rbp),%rdx
    call lv_walk; jmp lv_walk_out
31: cmpq $0,-72(%rbp); jl 33f
    mov -88(%rbp),%rax; cmp -24(%rbp),%rax; jbe 33f
    cmpq $0,-96(%rbp); jl 32f
    mov $2,%rdi; mov -88(%rbp),%rsi; dec %rsi; mov -88(%rbp),%rdx
    call lv_push
    mov -96(%rbp),%rdi; mov -88(%rbp),%rsi; mov -24(%rbp),%rdx
    call lv_walk; jmp lv_walk_out
32: mov -80(%rbp),%rax; cmp -24(%rbp),%rax; jbe 33f
    mov $2,%rdi; mov -80(%rbp),%rsi; mov -88(%rbp),%rdx; call lv_push
    mov -72(%rbp),%rdi; inc %rdi; mov -80(%rbp),%rsi; mov -24(%rbp),%rdx
    call lv_walk; jmp lv_walk_out
33: mov -88(%rbp),%rax; mov %rax,-8(%rbp)
    cmp -24(%rbp),%rax; jbe 1b; jmp lv_walk_out
lv_walk_while:
    mov -8(%rbp),%rdi; add -40(%rbp),%rdi; mov -16(%rbp),%rsi
    call lv_find_brace; mov %rax,-56(%rbp)
    cmp $0,%rax; jge 21f; movq $1,lv_fallback(%rip); jmp lv_walk_out
21: mov %rax,%rdi; mov -16(%rbp),%rsi; call lv_match_brace
    mov %rax,-64(%rbp)
    cmp $0,%rax; jge 22f; movq $1,lv_fallback(%rip); jmp lv_walk_out
22: mov -56(%rbp),%rax; cmp -24(%rbp),%rax; jbe 23f
    mov $6,%rdi; mov -56(%rbp),%rsi; mov -64(%rbp),%rdx; inc %rdx
    call lv_push
    mov -56(%rbp),%rdi; mov -64(%rbp),%rsi
    mov -8(%rbp),%rdx; add -40(%rbp),%rdx; xor %ecx,%ecx; call lv_push4
    jmp lv_walk_out
23: mov -64(%rbp),%rax; cmp -24(%rbp),%rax; jbe 24f
    mov $3,%rdi; mov -64(%rbp),%rsi; lea 1(%rsi),%rdx; call lv_push
    mov -8(%rbp),%rdi; add -40(%rbp),%rdi
    mov -56(%rbp),%rsi; mov -56(%rbp),%rdx; xor %ecx,%ecx; call lv_push4
    mov -56(%rbp),%rdi; inc %rdi; mov -64(%rbp),%rsi; mov -24(%rbp),%rdx
    call lv_walk; jmp lv_walk_out
24: mov -64(%rbp),%rax; inc %rax; mov %rax,-8(%rbp); jmp 1b
lv_walk_match:
    mov -8(%rbp),%rdi; add -40(%rbp),%rdi; mov -16(%rbp),%rsi
    call lv_find_brace; mov %rax,-56(%rbp)
    cmp $0,%rax; jge 21f; movq $1,lv_fallback(%rip); jmp lv_walk_out
21: mov %rax,%rdi; mov -16(%rbp),%rsi; call lv_match_brace
    mov %rax,-64(%rbp)
    cmp $0,%rax; jge 22f; movq $1,lv_fallback(%rip); jmp lv_walk_out
22: mov -56(%rbp),%rax; cmp -24(%rbp),%rax; jbe 23f
    mov $7,%rdi; mov -64(%rbp),%rsi; lea 1(%rsi),%rdx; call lv_push
    jmp lv_walk_out
23: mov -64(%rbp),%rax; cmp -24(%rbp),%rax; jbe 29f
    movq $0,-72(%rbp)
    mov -56(%rbp),%rax; inc %rax; mov %rax,-80(%rbp)
24: mov -80(%rbp),%rdi; mov -64(%rbp),%rsi; call lv_skip
    mov %rax,-80(%rbp)
    cmp -64(%rbp),%rax; jae 28f
    cmpb $44,(%rax); jne 25f
    incq -80(%rbp); jmp 24b
25: mov -80(%rbp),%rax; mov %rax,-88(%rbp)
    movq $0,-96(%rbp); movq $-1,-104(%rbp)
26: mov -88(%rbp),%rax; cmp -64(%rbp),%rax; jae 27f
    movzbq (%rax),%rcx
    cmp $40,%rcx; jne 261f; incq -96(%rbp); jmp 263f
261: cmp $41,%rcx; jne 262f; decq -96(%rbp); jmp 263f
262: cmp $61,%rcx; jne 263f
    cmpq $0,-96(%rbp); jne 263f
    lea 1(%rax),%rdx; cmp -64(%rbp),%rdx; jae 263f
    cmpb $62,1(%rax); jne 263f
    mov %rax,-104(%rbp); jmp 27f
263: incq -88(%rbp); jmp 26b
27: cmpq $0,-104(%rbp); jge 271f
    movq $1,lv_fallback(%rip); jmp 28f
271: mov -104(%rbp),%rdi; add $2,%rdi; mov -64(%rbp),%rsi; call lv_skip
    mov %rax,-88(%rbp)
    cmp -64(%rbp),%rax; jae 28f
    cmpb $123,(%rax); jne 28f
    mov %rax,%rdi; mov -64(%rbp),%rsi; call lv_match_brace
    cmp $0,%rax; jl 28f
    mov %rax,-112(%rbp)
    cmp -24(%rbp),%rax; jbe 272f
    mov -88(%rbp),%rax; cmp -24(%rbp),%rax; ja 272f
    mov $4,%rdi; mov -112(%rbp),%rsi; mov -64(%rbp),%rdx; inc %rdx
    call lv_push
    mov -88(%rbp),%rdi; inc %rdi; mov -112(%rbp),%rsi; mov -24(%rbp),%rdx
    call lv_walk
    movq $1,-72(%rbp); jmp 28f
272: mov -88(%rbp),%rax; cmp -24(%rbp),%rax; jbe 273f
    movq $2,-72(%rbp); jmp 28f
273: mov -112(%rbp),%rax; inc %rax; mov %rax,-80(%rbp); jmp 24b
28: cmpq $1,-72(%rbp); je lv_walk_out
    mov $7,%rdi; mov -64(%rbp),%rsi; lea 1(%rsi),%rdx; call lv_push
    jmp lv_walk_out
29: mov -64(%rbp),%rax; inc %rax; mov %rax,-8(%rbp); jmp 1b
lv_walk_out:
    decq lv_depth(%rip)
    pop %r13; pop %r12; pop %rbx; leave; ret
lv_solve_from: # rdi level, rsi start, rdx st -> rax mask
    cmp $0,%rdi; jge 1f
    xor %eax,%eax; mov %rdx,%rcx; bts %rcx,%rax; ret
1:  push %rbp; mov %rsp,%rbp; sub $48,%rsp
    push %rbx; push %r12; push %r13
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov $1,%rsi; call lv_frame
    cmp %rax,-16(%rbp); jbe 2f
    xor %eax,%eax; mov -24(%rbp),%rcx; bts %rcx,%rax
    mov -8(%rbp),%rdi; mov %rax,%rsi; call lv_unwind; jmp 9f
2:  mov -16(%rbp),%rdi; mov %rax,%rsi; mov -24(%rbp),%rdx
    call lv_seq
    mov -8(%rbp),%rdi; mov %rax,%rsi; call lv_unwind
9:  pop %r13; pop %r12; pop %rbx; leave; ret
lv_unwind: # rdi level, rsi mask -> rax mask at fn boundary
    cmp $0,%rdi; jge 1f; mov %rsi,%rax; ret
1:  push %rbp; mov %rsp,%rbp; sub $160,%rsp
    push %rbx; push %r12; push %r13
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    xor %esi,%esi; call lv_frame; mov %rax,-24(%rbp)
    mov -8(%rbp),%rdi; mov $1,%rsi; call lv_frame; mov %rax,-32(%rbp)
    mov -8(%rbp),%rdi; mov $2,%rsi; call lv_frame; mov %rax,-40(%rbp)
    cmpq $7,-24(%rbp); jne 2f
    movq $1,lv_fallback(%rip); mov -16(%rbp),%rax; jmp lv_unwind_out
2:  movq $0,-48(%rbp); movq $0,-56(%rbp)
3:  cmpq $4,-56(%rbp); jae 8f
    mov -56(%rbp),%rcx; bt %rcx,-16(%rbp); jnc 7f
    mov -56(%rbp),%rax; and $1,%rax; mov %rax,-64(%rbp)
    cmpq $0,-24(%rbp); je lv_unwind_cont
    cmpq $1,-24(%rbp); je lv_unwind_cont
    cmpq $2,-24(%rbp); je lv_unwind_cont
    cmpq $4,-24(%rbp); je lv_unwind_cont
    cmpq $3,-24(%rbp); je lv_unwind_while_body
    cmpq $5,-24(%rbp); je lv_unwind_if_cond
    cmpq $6,-24(%rbp); je lv_unwind_while_cond
    jmp 7f
lv_unwind_cont:
    mov -8(%rbp),%rdi; dec %rdi; mov -40(%rbp),%rsi; mov -64(%rbp),%rdx
    call lv_solve_from; or %rax,-48(%rbp); jmp 7f
lv_unwind_while_body:
    mov -8(%rbp),%rdi; dec %rdi; mov -40(%rbp),%rsi; mov -64(%rbp),%rdx
    call lv_solve_from; or %rax,-48(%rbp)
    mov -8(%rbp),%rdi; mov $3,%rsi; call lv_frame; mov %rax,-88(%rbp)
    mov -8(%rbp),%rdi; mov $4,%rsi; call lv_frame; mov %rax,-96(%rbp)
    mov -8(%rbp),%rdi; mov $5,%rsi; call lv_frame; mov %rax,-104(%rbp)
    mov -88(%rbp),%rdi; mov -96(%rbp),%rsi; mov -64(%rbp),%rdx
    call lv_scan_expr
    mov -104(%rbp),%rdi; inc %rdi; mov -32(%rbp),%rsi; mov -64(%rbp),%rdx
    call lv_seq; mov %rax,-72(%rbp)
    movq $0,-80(%rbp)
31: cmpq $4,-80(%rbp); jae 7f
    mov -80(%rbp),%rcx; add $4,%rcx; bt %rcx,-72(%rbp); jnc 32f
    mov -8(%rbp),%rdi; dec %rdi; mov -40(%rbp),%rsi
    mov -80(%rbp),%rdx; and $1,%rdx; call lv_solve_from
    or %rax,-48(%rbp)
32: incq -80(%rbp); jmp 31b
lv_unwind_if_cond:
    mov -8(%rbp),%rdi; mov $3,%rsi; call lv_frame; mov %rax,-88(%rbp)
    mov -8(%rbp),%rdi; mov $4,%rsi; call lv_frame; mov %rax,-96(%rbp)
    mov -8(%rbp),%rdi; mov $5,%rsi; call lv_frame; mov %rax,-104(%rbp)
    mov -8(%rbp),%rdi; mov $6,%rsi; call lv_frame; mov %rax,-112(%rbp)
    mov -88(%rbp),%rdi; inc %rdi; mov -96(%rbp),%rsi; mov -64(%rbp),%rdx
    call lv_seq; mov %rax,-72(%rbp)
    xor %eax,%eax; mov -64(%rbp),%rcx; bts %rcx,%rax; mov %rax,-120(%rbp)
    cmpq $0,-104(%rbp); jl 52f
    mov -104(%rbp),%rax; cmpb $123,(%rax); jne 51f
    mov %rax,%rdi; inc %rdi; mov -112(%rbp),%rsi; mov -64(%rbp),%rdx
    call lv_seq; mov %rax,-120(%rbp); jmp 52f
51: mov -104(%rbp),%rdi; mov -40(%rbp),%rsi; mov -64(%rbp),%rdx
    call lv_seq; mov %rax,-120(%rbp)
52: mov -120(%rbp),%rax; or %rax,-72(%rbp)
    movq $0,-80(%rbp)
53: cmpq $4,-80(%rbp); jae 54f
    mov -80(%rbp),%rcx; bt %rcx,-72(%rbp); jnc 531f
    mov -8(%rbp),%rdi; dec %rdi; mov -40(%rbp),%rsi
    mov -80(%rbp),%rdx; and $1,%rdx; call lv_solve_from
    or %rax,-48(%rbp)
531: incq -80(%rbp); jmp 53b
54: mov -72(%rbp),%rdi; call lv_bc
    mov -8(%rbp),%rdi; dec %rdi; mov %rax,%rsi; call lv_unwind
    or %rax,-48(%rbp); jmp 7f
lv_unwind_while_cond:
    mov -8(%rbp),%rdi; mov $3,%rsi; call lv_frame; mov %rax,-88(%rbp)
    mov -8(%rbp),%rdi; mov $4,%rsi; call lv_frame; mov %rax,-96(%rbp)
    mov -8(%rbp),%rdi; mov $5,%rsi; call lv_frame; mov %rax,-104(%rbp)
    mov -8(%rbp),%rdi; dec %rdi; mov -40(%rbp),%rsi; mov -64(%rbp),%rdx
    call lv_solve_from; or %rax,-48(%rbp)
    mov -88(%rbp),%rdi; inc %rdi; mov -96(%rbp),%rsi; mov -64(%rbp),%rdx
    call lv_seq; mov %rax,-72(%rbp)
    movq $0,-80(%rbp)
61: cmpq $4,-80(%rbp); jae 7f
    mov -80(%rbp),%rcx; add $4,%rcx; bt %rcx,-72(%rbp); jnc 62f
    mov -8(%rbp),%rdi; dec %rdi; mov -40(%rbp),%rsi
    mov -80(%rbp),%rdx; and $1,%rdx; call lv_solve_from
    or %rax,-48(%rbp)
62: mov -80(%rbp),%rcx; bt %rcx,-72(%rbp); jnc 63f
    mov -104(%rbp),%rdi; mov -88(%rbp),%rsi
    mov -80(%rbp),%rdx; and $1,%rdx; call lv_scan_expr
63: mov -80(%rbp),%rcx; add $8,%rcx; bt %rcx,-72(%rbp); jnc 64f
    mov -104(%rbp),%rdi; mov -88(%rbp),%rsi
    mov -80(%rbp),%rdx; and $1,%rdx; call lv_scan_expr
64: incq -80(%rbp); jmp 61b
7:  cmpq $3,-24(%rbp); jne 71f
    mov -56(%rbp),%rcx; add $4,%rcx; bt %rcx,-16(%rbp); jnc 72f
    mov -8(%rbp),%rdi; dec %rdi; mov -40(%rbp),%rsi
    mov -56(%rbp),%rdx; and $1,%rdx; call lv_solve_from
    or %rax,-48(%rbp)
72: mov -56(%rbp),%rcx; add $8,%rcx; bt %rcx,-16(%rbp); jnc 71f
    mov -56(%rbp),%rax; and $1,%rax; mov %rax,-64(%rbp)
    jmp lv_unwind_while_body_cont
71: incq -56(%rbp); jmp 3b
lv_unwind_while_body_cont:
    mov -8(%rbp),%rdi; dec %rdi; mov -40(%rbp),%rsi; mov -64(%rbp),%rdx
    call lv_solve_from; or %rax,-48(%rbp)
    mov -8(%rbp),%rdi; mov $3,%rsi; call lv_frame; mov %rax,-88(%rbp)
    mov -8(%rbp),%rdi; mov $4,%rsi; call lv_frame; mov %rax,-96(%rbp)
    mov -8(%rbp),%rdi; mov $5,%rsi; call lv_frame; mov %rax,-104(%rbp)
    mov -88(%rbp),%rdi; mov -96(%rbp),%rsi; mov -64(%rbp),%rdx
    call lv_scan_expr
    mov -104(%rbp),%rdi; inc %rdi; mov -32(%rbp),%rsi; mov -64(%rbp),%rdx
    call lv_seq; mov %rax,-72(%rbp)
    movq $0,-80(%rbp)
73: cmpq $4,-80(%rbp); jae 71b
    mov -80(%rbp),%rcx; add $4,%rcx; bt %rcx,-72(%rbp); jnc 74f
    mov -8(%rbp),%rdi; dec %rdi; mov -40(%rbp),%rsi
    mov -80(%rbp),%rdx; and $1,%rdx; call lv_solve_from
    or %rax,-48(%rbp)
74: incq -80(%rbp); jmp 73b
8:  cmpq $3,-24(%rbp); je 81f
    mov -16(%rbp),%rdi; call lv_bc
    mov -8(%rbp),%rdi; dec %rdi; mov %rax,%rsi; call lv_unwind
    or %rax,-48(%rbp)
81: mov -48(%rbp),%rax
lv_unwind_out:
    pop %r13; pop %r12; pop %rbx; leave; ret
lv_loan_live: # rdi name ptr, rsi len, rdx pos -> rax 1/0
    push %rbp; mov %rsp,%rbp; sub $80,%rsp
    push %rbx; push %r12; push %r13
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov lv_body_start(%rip),%rax
    test %rax,%rax; jz lv_loan_textual
    cmp %rax,-24(%rbp); jb lv_loan_textual
    mov fn_body_end(%rip),%rax; cmp %rax,-24(%rbp); jae lv_loan_textual
    mov -8(%rbp),%rax; mov %rax,lv_name_ptr(%rip)
    mov -16(%rbp),%rax; mov %rax,lv_name_len(%rip)
    movq $0,lv_used(%rip); movq $0,lv_fallback(%rip)
    movq $0,lv_nframes(%rip); movq $0,lv_depth(%rip)
    xor %edi,%edi; mov fn_body_end(%rip),%rsi; dec %rsi
    mov fn_body_end(%rip),%rdx; call lv_push
    mov lv_body_start(%rip),%rdi; inc %rdi
    mov fn_body_end(%rip),%rsi; dec %rsi; mov -24(%rbp),%rdx
    call lv_walk
    cmpq $0,lv_fallback(%rip); jne lv_loan_textual
    mov lv_nframes(%rip),%rax; dec %rax; mov %rax,-32(%rbp)
    mov %rax,%rdi; mov $1,%rsi; call lv_frame; mov %rax,-40(%rbp)
    mov -24(%rbp),%rax; mov %rax,-48(%rbp)
    mov -24(%rbp),%rdi; mov -40(%rbp),%rsi; call lv_skip
    cmp -40(%rbp),%rax; jae 2f
    cmpb $61,(%rax); jne 2f
    lea 1(%rax),%rcx; cmp -40(%rbp),%rcx; jae 1f
    cmpb $61,1(%rax); je 2f; cmpb $62,1(%rax); je 2f
1:  mov %rax,%rdi; mov -40(%rbp),%rsi; call lv_stmt_end
    cmp -40(%rbp),%rax; jbe 11f; movq $1,lv_fallback(%rip)
11: inc %rax; mov %rax,-48(%rbp)
2:  cmpq $0,lv_fallback(%rip); jne lv_loan_textual
    mov -48(%rbp),%rdi; mov -40(%rbp),%rsi; mov $1,%rdx; call lv_seq
    mov -32(%rbp),%rdi; mov %rax,%rsi; call lv_unwind
    cmpq $0,lv_fallback(%rip); jne lv_loan_textual
    mov lv_used(%rip),%rax; jmp lv_loan_out
lv_loan_textual:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi
    mov -24(%rbp),%rdx; mov fn_body_end(%rip),%rcx
    call name_used_in
lv_loan_out:
    pop %r13; pop %r12; pop %rbx; leave; ret
nll_release: # rax target idx: release holders not live on any CFG path
    # Step44: no while_depth blanket guard; CFG liveness handles loops.
    cmpq $0,inline_active(%rip); jne 99f
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    push %rbx; push %r12; push %r13
    mov %rax,-8(%rbp); xor %rbx,%rbx
1:  cmp varcount(%rip),%rbx; jae 9f
    mov %rbx,%rdi; call is_pinned; test %rax,%rax; jnz 8f
    mov %rbx,%rdi; mov -8(%rbp),%rsi; call holder_has_target
    test %rax,%rax; jz 8f
    # step46: demotion gate removed; loop-borrowed vars pre-demoted
11: mov %rbx,%rax; call varentry
    mov 40(%rax),%rsi; mov 24(%rax),%rdi; push %rdi; push %rsi
    mov %rdi,%rax; call is_ref_type; pop %rsi; pop %rdi
    test %rax,%rax; jnz nll_holder_ok
    call s46_holder; test %rax,%rax; jz 8f
nll_holder_ok:
    mov %rbx,%rax; call varentry; mov (%rax),%rdi; mov 8(%rax),%rsi
    mov %rdi,-16(%rbp); mov %rsi,-24(%rbp)
    cmpq $0,lv_defer_emit(%rip); jne 21f
    # shadowed at conflict point? later same-name var in table
    lea 1(%rbx),%r13
22: cmp varcount(%rip),%r13; jae 23f
    mov %r13,%rax; call varentry
    mov 8(%rax),%rcx; cmp -24(%rbp),%rcx; jne 24f
    mov (%rax),%rsi; mov -16(%rbp),%rdi; xor %rcx,%rcx
25: cmp -24(%rbp),%rcx; jae 21f
    mov (%rdi,%rcx),%al; cmp %al,(%rsi,%rcx); jne 24f
    inc %rcx; jmp 25b
24: inc %r13; jmp 22b
23: mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; mov pos(%rip),%rdx
    call lv_loan_live; test %rax,%rax; jnz 8f; jmp 26f
21: mov -16(%rbp),%rdi; mov -24(%rbp),%rsi
    mov pos(%rip),%rdx; mov fn_body_end(%rip),%rcx
    call name_used_in; test %rax,%rax; jnz 8f
26: mov defer_base(%rip),%r12
3:  cmp defer_count(%rip),%r12; jae 4f
    mov %rbx,%rax; call varentry; mov (%rax),%rdi; mov 8(%rax),%rsi
    lea defer_starts(%rip),%rcx; mov (%rcx,%r12,8),%rdx
    lea defer_ends(%rip),%rcx; mov (%rcx,%r12,8),%rcx
    call name_used_in; test %rax,%rax; jnz 8f
    inc %r12; jmp 3b
4:  mov %rbx,%rax; call release_holder
8:  inc %rbx; jmp 1b
9:  pop %r13; pop %r12; pop %rbx; leave
99: ret
# ---- step37 CFG snapshot/join ----
# state record per var (64B): moved,shared,mutb,t0,t1,t2,t3,mask
# frame = 4 buffers x 16384B in cfg_pool, LIFO by cfg_depth
cfg_acquire: # -> rax frame ptr
    mov cfg_depth(%rip),%rax; cmp $128,%rax; jae die
    incq cfg_depth(%rip); shl $16,%rax
    lea cfg_pool(%rip),%rcx; add %rcx,%rax; ret
cfg_release:
    cmpq $0,cfg_depth(%rip); je 9f; decq cfg_depth(%rip)
9:  ret
cfg_snapshot: # rdi buf rsi N: current -> buf
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    push %rbx; push %r12; push %r13
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); xor %rbx,%rbx
1:  cmp -16(%rbp),%rbx; jae 9f
    mov %rbx,%r13; shl $6,%r13; add -8(%rbp),%r13
    lea moved_flags(%rip),%rcx; mov (%rcx,%rbx,8),%rax; mov %rax,(%r13)
    mov %rbx,%rax; call varentry
    mov 48(%rax),%rcx; mov %rcx,8(%r13)
    mov 56(%rax),%rcx; mov %rcx,16(%r13)
    xor %r12,%r12
2:  cmp $4,%r12; jae 3f
    lea var_target(%rip),%rcx; mov %r12,%rdx; shl $11,%rdx; add %rdx,%rcx
    mov (%rcx,%rbx,8),%rax; mov %rax,24(%r13,%r12,8)
    inc %r12; jmp 2b
3:  lea field_mask(%rip),%rcx; mov (%rcx,%rbx,8),%rax; mov %rax,56(%r13)
    inc %rbx; jmp 1b
9:  pop %r13; pop %r12; pop %rbx; leave; ret
cfg_restore: # rdi buf rsi N: buf -> current
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    push %rbx; push %r12; push %r13
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); xor %rbx,%rbx
1:  cmp -16(%rbp),%rbx; jae 9f
    mov %rbx,%r13; shl $6,%r13; add -8(%rbp),%r13
    lea moved_flags(%rip),%rcx; mov (%r13),%rax; mov %rax,(%rcx,%rbx,8)
    mov %rbx,%rax; call varentry
    mov 8(%r13),%rcx; mov %rcx,48(%rax)
    mov 16(%r13),%rcx; mov %rcx,56(%rax)
    xor %r12,%r12
2:  cmp $4,%r12; jae 3f
    lea var_target(%rip),%rcx; mov %r12,%rdx; shl $11,%rdx; add %rdx,%rcx
    mov 24(%r13,%r12,8),%rax; mov %rax,(%rcx,%rbx,8)
    inc %r12; jmp 2b
3:  lea field_mask(%rip),%rcx; mov 56(%r13),%rax; mov %rax,(%rcx,%rbx,8)
    inc %rbx; jmp 1b
9:  pop %r13; pop %r12; pop %rbx; leave; ret
cfg_join_buf: # rdi dst rsi src rdx N: dst = join(dst,src)
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); xor %rbx,%rbx
1:  cmp -24(%rbp),%rbx; jae 9f
    mov %rbx,%r13; shl $6,%r13; add -8(%rbp),%r13
    mov %rbx,%r14; shl $6,%r14; add -16(%rbp),%r14
    mov (%r14),%rax; or %rax,(%r13)
    mov 8(%r14),%rax; cmp 8(%r13),%rax; jle 11f; mov %rax,8(%r13)
11: mov 16(%r14),%rax; cmp 16(%r13),%rax; jle 12f; mov %rax,16(%r13)
12:
    mov 56(%r14),%rax; or %rax,56(%r13)
    xor %r12,%r12
2:  cmp $4,%r12; jae 8f
    mov 24(%r14,%r12,8),%r15; cmp $0,%r15; jl 7f
    xor %rcx,%rcx
3:  cmp $4,%rcx; jae 4f
    cmp %r15,24(%r13,%rcx,8); je 7f
    inc %rcx; jmp 3b
4:  xor %rcx,%rcx
5:  cmp $4,%rcx; jae 7f
    cmpq $0,24(%r13,%rcx,8); jge 6f
    mov %r15,24(%r13,%rcx,8); jmp 7f
6:  inc %rcx; jmp 5b
7:  inc %r12; jmp 2b
8:  inc %rbx; jmp 1b
9:  pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx; leave; ret
cfg_join_cur_buf: # rdi buf rsi N: current = join(current,buf)
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); xor %rbx,%rbx
1:  cmp -16(%rbp),%rbx; jae 9f
    mov %rbx,%r13; shl $6,%r13; add -8(%rbp),%r13
    lea moved_flags(%rip),%rcx; mov (%r13),%rax; or %rax,(%rcx,%rbx,8)
    lea field_mask(%rip),%rcx; mov 56(%r13),%rax; or %rax,(%rcx,%rbx,8)
    mov %rbx,%rax; call varentry; mov %rax,-24(%rbp)
    mov -24(%rbp),%rcx; mov 8(%r13),%rax; cmp 48(%rcx),%rax; jle 11f
    mov %rax,48(%rcx)
11: mov -24(%rbp),%rcx; mov 16(%r13),%rax; cmp 56(%rcx),%rax; jle 12f; mov %rax,56(%rcx)
12:
    xor %r12,%r12
2:  cmp $4,%r12; jae 8f
    mov 24(%r13,%r12,8),%r15; cmp $0,%r15; jl 7f
    mov %rbx,%rdi; mov %r15,%rsi; call holder_has_target
    test %rax,%rax; jnz 7f
    xor %rcx,%rcx
4:  cmp $4,%rcx; jae 7f
    lea var_target(%rip),%rdx; mov %rcx,%rsi; shl $11,%rsi; add %rdx,%rsi
    cmpq $0,(%rsi,%rbx,8); jge 6f
    mov %r15,(%rsi,%rbx,8); jmp 7f
6:  inc %rcx; jmp 4b
7:  inc %r12; jmp 2b
8:  inc %rbx; jmp 1b
9:  pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx; leave; ret
cfg_copy_buf: # rdi dst rsi src rdx N
    mov %rdx,%rcx; shl $3,%rcx; cld; rep movsq; ret
cfg_acc_exit: # rdi acc rsi N rdx spare rcx flagptr: join current (break/cont state)
    push %rbp; mov %rsp,%rbp; sub $80,%rsp
    push %rbx; push %r12; push %r13
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    mov %rdx,%rdi; mov %rsi,%rsi; call cfg_snapshot
    # holders declared inside loop (idx>=N) die at exit: undo their counts
    mov -16(%rbp),%rbx
1:  cmp varcount(%rip),%rbx; jae 5f
    mov %rbx,%rax; call varentry; mov 24(%rax),%rax; mov %rax,-40(%rbp)
    call is_ref_type; test %rax,%rax; jz 4f
    xor %r12,%r12
2:  cmp $4,%r12; jae 4f
    lea var_target(%rip),%rcx; mov %r12,%rdx; shl $11,%rdx; add %rdx,%rcx
    mov (%rcx,%rbx,8),%r13; cmp $0,%r13; jl 3f; cmp -16(%rbp),%r13; jae 3f
    mov %r13,%rax; shl $6,%rax; add -24(%rbp),%rax
    push %rax; mov -40(%rbp),%rax; call is_mut_ref_type; pop %rcx
    test %rax,%rax; jnz 21f
    cmpq $0,8(%rcx); jle 3f; decq 8(%rcx); jmp 3f
21: cmpq $0,16(%rcx); jle 3f; decq 16(%rcx)
3:  inc %r12; jmp 2b
4:  inc %rbx; jmp 1b
5:  mov -32(%rbp),%rax; cmpq $0,(%rax); jne 6f
    movq $1,(%rax)
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov -16(%rbp),%rdx
    call cfg_copy_buf; jmp 9f
6:  mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov -16(%rbp),%rdx
    call cfg_join_buf
9:  pop %r13; pop %r12; pop %rbx; leave; ret
cfg_record_exit: # rdi 0=break 1=continue
    cmpq $0,loop_cfg_depth(%rip); je 9f
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov %rdi,-8(%rbp)
    mov loop_cfg_depth(%rip),%rcx; dec %rcx; mov %rcx,-16(%rbp)
    lea loop_cfg_stack(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,-24(%rbp)
    lea loop_cfg_n(%rip),%rax; mov -16(%rbp),%rcx; mov (%rax,%rcx,8),%rax
    mov %rax,-32(%rbp)
    mov -24(%rbp),%rdi; add $16384,%rdi
    lea loop_cfg_bflag(%rip),%rcx; mov -16(%rbp),%rax; lea (%rcx,%rax,8),%rcx
    cmpq $0,-8(%rbp); je 1f
    add $16384,%rdi
    lea loop_cfg_cflag(%rip),%rcx; mov -16(%rbp),%rax; lea (%rcx,%rax,8),%rcx
1:  mov -32(%rbp),%rsi; mov -24(%rbp),%rdx; add $49152,%rdx
    call cfg_acc_exit
    leave
9:  ret
cfg_loop_push: # snapshot entry E, push loop frame (before body parse)
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    call cfg_acquire; mov %rax,-8(%rbp)
    mov %rax,%rdi; mov varcount(%rip),%rsi; call cfg_snapshot
    mov loop_cfg_depth(%rip),%rcx; cmp $64,%rcx; jae die
    lea loop_cfg_stack(%rip),%rax; mov -8(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea loop_cfg_n(%rip),%rax; mov varcount(%rip),%rdx; mov %rdx,(%rax,%rcx,8)
    lea loop_cfg_bflag(%rip),%rax; movq $0,(%rax,%rcx,8)
    lea loop_cfg_cflag(%rip),%rax; movq $0,(%rax,%rcx,8)
    incq loop_cfg_depth(%rip)
    leave; ret
cfg_check_carried: # rdi Ebuf rsi Bbuf rdx N: moved in B but not E -> die_move
    xor %rcx,%rcx
1:  cmp %rdx,%rcx; jae 9f
    mov %rcx,%rax; shl $6,%rax
    cmpq $0,(%rdi,%rax); jne 8f
    cmpq $0,(%rsi,%rax); jne die_move
8:  inc %rcx; jmp 1b
9:  ret
cfg_loop_finish: # after body parse: carried check + exit join + release
    cmpq $0,loop_cfg_depth(%rip); je 99f
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    mov loop_cfg_depth(%rip),%rcx; dec %rcx; mov %rcx,-16(%rbp)
    lea loop_cfg_stack(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,-8(%rbp)
    lea loop_cfg_n(%rip),%rax; mov -16(%rbp),%rcx; mov (%rax,%rcx,8),%rax
    mov %rax,-24(%rbp)
    mov -8(%rbp),%rdi; add $49152,%rdi; mov -24(%rbp),%rsi
    call cfg_snapshot
    mov -8(%rbp),%rdi; mov -8(%rbp),%rsi; add $49152,%rsi; mov -24(%rbp),%rdx
    call cfg_check_carried
    lea loop_cfg_cflag(%rip),%rax; mov -16(%rbp),%rcx
    cmpq $0,(%rax,%rcx,8); je 1f
    mov -8(%rbp),%rdi; mov -8(%rbp),%rsi; add $32768,%rsi; mov -24(%rbp),%rdx
    call cfg_check_carried
1:  mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; call cfg_restore
    mov -8(%rbp),%rdi; add $49152,%rdi; mov -24(%rbp),%rsi
    call cfg_join_cur_buf
    lea loop_cfg_bflag(%rip),%rax; mov -16(%rbp),%rcx
    cmpq $0,(%rax,%rcx,8); je 2f
    mov -8(%rbp),%rdi; add $16384,%rdi; mov -24(%rbp),%rsi
    call cfg_join_cur_buf
2:  decq loop_cfg_depth(%rip); call cfg_release
    leave
99: ret
bare_var_ahead: # rdi terminator char -> rax var idx or -1 (no consume)
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    push %rbx
    mov %rdi,-24(%rbp)
    call peekident; test %rdx,%rdx; jz 9f
    mov %rax,-8(%rbp); mov %rdx,-16(%rbp)
    call kwid; test %rax,%rax; jnz 9f
    mov -8(%rbp),%rax; mov -16(%rbp),%rdx; call findvaridx
    cmp $0,%rax; jl 9f; mov %rax,%rbx
    mov -8(%rbp),%rax; add -16(%rbp),%rax
1:  cmp endp(%rip),%rax; jae 9f; movzbq (%rax),%rcx
    cmp $32,%rcx; je 2f; cmp $9,%rcx; je 2f
    cmp $10,%rcx; je 2f; cmp $13,%rcx; jne 3f
2:  inc %rax; jmp 1b
3:  cmp -24(%rbp),%rcx; jne 9f
    mov %rbx,%rax; jmp 10f
9:  mov $-1,%rax
10: pop %rbx; leave; ret
paren_bare_ahead: # -> var idx or -1 (no consume): '(' ident ')' then ',' or ')'
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    push %rbx; push %r12; push %r13
    call peekc; cmp $40,%rax; jne 9f
    mov pos(%rip),%rbx; inc %rbx
1:  cmp endp(%rip),%rbx; jae 9f; movzbq (%rbx),%rax
    cmp $32,%rax; je 11f; cmp $9,%rax; je 11f
    cmp $10,%rax; je 11f; cmp $13,%rax; je 11f
    cmp $47,%rax; jne 2f; cmpb $47,1(%rbx); jne 2f
12: cmp endp(%rip),%rbx; jae 9f; cmpb $10,(%rbx); je 1b; inc %rbx; jmp 12b
11: inc %rbx; jmp 1b
2:  mov %rbx,%r12; xor %r13,%r13
21: lea (%r12,%r13),%rax; cmp endp(%rip),%rax; jae 22f
    mov (%rax),%r8b; push %rax; call isident; pop %rax; jnc 22f
    inc %r13; jmp 21b
22: test %r13,%r13; jz 9f
    mov %r12,%rax; mov %r13,%rdx; call kwid; test %rax,%rax; jnz 9f
    mov %r12,%rax; mov %r13,%rdx; call findvaridx
    cmp $0,%rax; jl 9f; mov %rax,-8(%rbp)
    lea (%r12,%r13),%rbx
3:  cmp endp(%rip),%rbx; jae 9f; movzbq (%rbx),%rax
    cmp $32,%rax; je 31f; cmp $9,%rax; je 31f
    cmp $10,%rax; je 31f; cmp $13,%rax; jne 4f
31: inc %rbx; jmp 3b
4:  cmp $41,%rax; jne 9f; inc %rbx
5:  cmp endp(%rip),%rbx; jae 9f; movzbq (%rbx),%rax
    cmp $32,%rax; je 51f; cmp $9,%rax; je 51f
    cmp $10,%rax; je 51f; cmp $13,%rax; jne 6f
51: inc %rbx; jmp 5b
6:  cmp $44,%rax; je 8f; cmp $41,%rax; jne 9f
8:  mov -8(%rbp),%rax; jmp 10f
9:  mov $-1,%rax
10: pop %r13; pop %r12; pop %rbx; leave; ret
is_copy_type: # rax type -> rax 1/0
    cmp $38,%rax; jb is_copy_old; cmp $48,%rax; jbe 1f
is_copy_old:
    cmp $1,%rax; je 1f; cmp $2,%rax; je 1f; cmp $4,%rax; je 1f
    cmp $8,%rax; je 1f; cmp $11,%rax; je 1f; cmp $16,%rax; je 1f
    cmp $21,%rax; je 1f; cmp $26,%rax; je 1f
    cmp $28,%rax; je 1f; cmp $29,%rax; je 1f; cmp $31,%rax; je 1f
    cmp $36,%rax; je 1f; cmp $37,%rax; je 1f
    xor %eax,%eax; ret
1:  mov $1,%rax; ret
move_or_copy: # rdi src idx or -1; expr_type/expr_targ/expr_pending set
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    push %rbx; push %r12
    mov %rdi,-8(%rbp)
    cmpq $0,expr_pending(%rip); je 1f
    movq $0,expr_pending(%rip)
    xor %rbx,%rbx
11: cmp $4,%rbx; jae 19f
    lea expr_targ(%rip),%rcx; mov (%rcx,%rbx,8),%r12
    cmp $0,%r12; jl 18f
    mov expr_type(%rip),%rdi; mov expr_aux(%rip),%rsi; call s46_holder
    cmp $2,%rax; je 12f
    mov expr_type(%rip),%rax; call is_mut_ref_type; test %rax,%rax; jnz 12f
    mov %r12,%rax; call varentry; incq 48(%rax); jmp 18f
12: mov %r12,%rax; call varentry; movq $1,56(%rax)
18: inc %rbx; jmp 11b
19: pop %r12; pop %rbx; leave; ret
1:  cmpq $0,-8(%rbp); jl 19b
    mov expr_type(%rip),%rax; call is_copy_type; test %rax,%rax; jz 2f
    mov expr_type(%rip),%rax; call is_ref_type; test %rax,%rax; jz 19b
    xor %rbx,%rbx
13: cmp $4,%rbx; jae 19b
    lea expr_targ(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    cmp $0,%rax; jl 14f
    call varentry; incq 48(%rax)
14: inc %rbx; jmp 13b
2:  mov expr_type(%rip),%rax; call is_mut_ref_type; test %rax,%rax; jz 4f
    mov -8(%rbp),%rcx; lea moved_flags(%rip),%rax; movq $1,(%rax,%rcx,8)
    mov -8(%rbp),%rdi; call clear_var_targets; jmp 19b
4:  mov -8(%rbp),%rax; call nll_release
    mov -8(%rbp),%rax; call varentry
    cmpq $0,48(%rax); jne die_borrow; cmpq $0,56(%rax); jne die_borrow
    mov -8(%rbp),%rcx; lea moved_flags(%rip),%rax; movq $1,(%rax,%rcx,8)
    mov -8(%rbp),%rdi; xor %rsi,%rsi; call drop_flag_emit
    jmp 19b

# ---- step36 Drop helpers ----
init_drop_traits: # pre-register synthetic traits 0/1/2 (once)
    movq $-1,cur_trait_idx(%rip); movq $-1,tr_ctx_trait(%rip)
    cmpq $0,tr_trait_count(%rip); jne 9f
    push %rbx; xor %rbx,%rbx
1:  cmp $3,%rbx; jae 8f
    lea tr_traits(%rip),%rax; mov %rbx,%rcx; shl $11,%rcx; add %rcx,%rax
    lea drop_trait_names(%rip),%rcx; mov (%rcx,%rbx,8),%rcx; mov %rcx,(%rax)
    lea drop_trait_lens(%rip),%rcx; mov (%rcx,%rbx,8),%rcx; mov %rcx,8(%rax)
    movq $1,16(%rax)
    lea 24(%rax),%rax
    lea drop_method_names(%rip),%rcx; mov (%rcx,%rbx,8),%rcx; mov %rcx,(%rax)
    lea drop_method_lens(%rip),%rcx; mov (%rcx,%rbx,8),%rcx; mov %rcx,8(%rax)
    movq $2,16(%rax); movq $1,24(%rax); movq $20,32(%rax)
    movq $0,80(%rax); movq $1,128(%rax); movq $0,136(%rax); movq $0,144(%rax)
    inc %rbx; jmp 1b
8:  movq $3,tr_trait_count(%rip); pop %rbx
9:  ret
is_drop_trait_name: # rdi ptr rsi len -> rax 1/0
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); xor %rbx,%rbx
1:  cmp $3,%rbx; jae 9f
    lea drop_trait_names(%rip),%rax; mov (%rax,%rbx,8),%rdi
    lea drop_trait_lens(%rip),%rax; mov (%rax,%rbx,8),%rsi
    mov -8(%rbp),%rdx; mov -16(%rbp),%rcx
    push %rbx; call tr_name_eq; pop %rbx; test %rax,%rax; jnz 8f
    inc %rbx; jmp 1b
8:  mov $1,%rax; pop %rbx; leave; ret
9:  xor %eax,%eax; pop %rbx; leave; ret
is_drop_method_name: # rdi ptr rsi len -> rax 1/0
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); xor %rbx,%rbx
1:  cmp $3,%rbx; jae 9f
    lea drop_method_names(%rip),%rax; mov (%rax,%rbx,8),%rdi
    lea drop_method_lens(%rip),%rax; mov (%rax,%rbx,8),%rsi
    mov -8(%rbp),%rdx; mov -16(%rbp),%rcx
    push %rbx; call tr_name_eq; pop %rbx; test %rax,%rax; jnz 8f
    inc %rbx; jmp 1b
8:  mov $1,%rax; pop %rbx; leave; ret
9:  xor %eax,%eax; pop %rbx; leave; ret
has_drop_impl: # rdi struct aux -> rax 1/0 (exact or template, any spelling)
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rdi,-8(%rbp); movq $-1,-16(%rbp)
    mov %rdi,%rax; call struct_entry
    cmpq $2,296(%rax); jne 1f; mov 288(%rax),%rax; mov %rax,-16(%rbp)
1:  xor %rbx,%rbx
2:  cmp tr_impl_count(%rip),%rbx; jae 9f
    lea tr_impls(%rip),%rax; mov %rbx,%rcx; shl $7,%rcx; add %rcx,%rax
    cmpq $3,(%rax); jae 3f
    cmpq $6,8(%rax); jne 3f
    mov -8(%rbp),%rcx; cmp %rcx,16(%rax); je 8f
    mov -16(%rbp),%rcx; cmp %rcx,16(%rax); je 8f
3:  inc %rbx; jmp 2b
8:  mov $1,%rax; pop %rbx; leave; ret
9:  xor %eax,%eax; pop %rbx; leave; ret
find_drop_method: # rdi struct aux -> rax fn idx or -1
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rdi,-8(%rbp); movq $-1,-16(%rbp)
    mov %rdi,%rax; call struct_entry
    cmpq $2,296(%rax); jne 1f; mov 288(%rax),%rax; mov %rax,-16(%rbp)
1:  xor %rbx,%rbx
2:  cmp tr_method_count(%rip),%rbx; jae 9f
    lea tr_methods(%rip),%rax; mov %rbx,%rcx; shl $7,%rcx; add %rcx,%rax
    cmpq $6,(%rax); jne 3f
    cmpq $3,32(%rax); jae 3f
    mov -8(%rbp),%rcx; cmp %rcx,8(%rax); je 8f
    mov -16(%rbp),%rcx; cmp %rcx,8(%rax); je 8f
3:  inc %rbx; jmp 2b
8:  lea tr_methods(%rip),%rax; mov %rbx,%rcx; shl $7,%rcx; add %rcx,%rax
    mov 48(%rax),%rax; pop %rbx; leave; ret
9:  mov $-1,%rax; pop %rbx; leave; ret
droppable_aux: # rdi struct aux -> rax 1/0 (Drop impl or droppable field)
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx
    mov %rdi,-8(%rbp)
    cmpq $64,drop_depth(%rip); jae 90f
    incq drop_depth(%rip)
    mov -8(%rbp),%rdi; call has_drop_impl; test %rax,%rax; jnz 8f
    mov -8(%rbp),%rax; call struct_entry; mov %rax,-16(%rbp); xor %rbx,%rbx
1:  mov -16(%rbp),%rax; cmp 16(%rax),%rbx; jae 9f
    lea 24(%rax),%rcx; mov %rbx,%rdx; shl $5,%rdx; add %rdx,%rcx
    cmpq $6,16(%rcx); jne 2f
    mov 24(%rcx),%rdi; push %rbx; call droppable_aux; pop %rbx
    test %rax,%rax; jnz 8f
2:  inc %rbx; jmp 1b
8:  decq drop_depth(%rip); mov $1,%rax; pop %rbx; leave; ret
9:  decq drop_depth(%rip); xor %eax,%eax; pop %rbx; leave; ret
90: xor %eax,%eax; pop %rbx; leave; ret
# ---- step46 safety: Send/Sync/Unpin, variance, outlives, drop-check ----
# Mirror of stage1 s46_* (asm type codes). Decl kinds: 1 Pin 2 PhantomData
# 3 PhantomPinned 4 Cell 5 Atomic 6 Mutex 7 Channel 8 Vec 9 Map 10 Box
# 11 String 12 Thread 13 TcpListener 14 TcpStream 15 PhantomFn.
s46_name3: # rdi ptr rsi len rdx first of 3 consecutive cstrs -> rax 1/0
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx; push %r12
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,%r12; xor %rbx,%rbx
1:  cmp $3,%rbx; jae 9f
    xor %rcx,%rcx
2:  cmpb $0,(%r12,%rcx); je 3f; inc %rcx; jmp 2b
3:  mov %r12,%rdi; mov %rcx,%rsi; mov -8(%rbp),%rdx; mov -16(%rbp),%rcx
    push %rsi; call tr_name_eq; pop %rsi
    test %rax,%rax; jnz 8f
    lea 1(%r12,%rsi),%r12; inc %rbx; jmp 1b
8:  mov $1,%rax; jmp 10f
9:  xor %eax,%eax
10: pop %r12; pop %rbx; leave; ret
s46_decl_kind: # rdi which rsi idx -> rax kind (struct only)
    test %rdi,%rdi; jnz 9f
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rsi,%rax; call struct_entry
    mov (%rax),%rcx; mov %rcx,-8(%rbp)
    mov 8(%rax),%rcx; mov %rcx,-16(%rbp)
    xor %rbx,%rbx
1:  cmp $15,%rbx; jae 90f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi
    lea s46_decl_tab(%rip),%rdx; mov (%rdx,%rbx,8),%rdx
    push %rbx; call s46_name3; pop %rbx
    test %rax,%rax; jnz 8f
    inc %rbx; jmp 1b
8:  lea 1(%rbx),%rax; pop %rbx; leave; ret
90: xor %eax,%eax; pop %rbx; leave; ret
9:  xor %eax,%eax; ret
s46_bound_kind: # rdi ptr rsi len -> rax 1 Send 2 Sync 3 Unpin 0
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); xor %rbx,%rbx
1:  cmp $3,%rbx; jae 9f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi
    lea s46_bound_tab(%rip),%rdx; mov (%rdx,%rbx,8),%rdx
    push %rbx; call s46_name3; pop %rbx
    test %rax,%rax; jnz 8f
    inc %rbx; jmp 1b
8:  lea 1(%rbx),%rax; pop %rbx; leave; ret
9:  xor %eax,%eax; pop %rbx; leave; ret
s46_decl_arg: # rdi idx rsi which rdx k -> rax kind, rdx aux (0,0 if not inst)
    push %rbx; mov %rdx,%rbx
    mov %rdi,%rax; test %rsi,%rsi; jnz 1f; call struct_entry; jmp 2f
1:  call enum_entry
2:  cmpq $2,296(%rax); jne 9f
    lea 384(%rax),%rcx; mov %rbx,%rdx; shl $4,%rdx; add %rdx,%rcx
    mov 8(%rcx),%rdx; mov (%rcx),%rax; pop %rbx; ret
9:  xor %eax,%eax; xor %edx,%edx; pop %rbx; ret
s46_is_shared: # rax kind -> rax 1/0 (shared ref, excl dyn)
    cmp $4,%rax; je 1f; cmp $11,%rax; je 1f; cmp $26,%rax; je 1f
    cmp $29,%rax; je 1f; cmp $31,%rax; je 1f; cmp $16,%rax; je 1f
    cmp $51,%rax; je 1f
    xor %eax,%eax; ret
1:  mov $1,%rax; ret
s46_is_mut: # rax kind -> rax 1/0 (mut ref, excl dyn)
    cmp $5,%rax; je 1f; cmp $12,%rax; je 1f; cmp $27,%rax; je 1f
    cmp $30,%rax; je 1f; cmp $32,%rax; je 1f; cmp $17,%rax; je 1f
    cmp $52,%rax; je 1f
    xor %eax,%eax; ret
1:  mov $1,%rax; ret
# s46_type_auto: rdi kind rsi aux rdx which(1 Send 2 Sync 3 Unpin) rcx depth
s46_type_auto:
    push %rbp; mov %rsp,%rbp; sub $80,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    cmp $32,%rcx; ja 90f
    cmp $1,%rdi; je 91f; cmp $2,%rdi; je 91f; cmp $28,%rdi; je 91f
    cmp $3,%rdi; je 91f; cmp $8,%rdi; je 91f; cmp $23,%rdi; je 91f
    cmp $38,%rdi; jb 351f; cmp $48,%rdi; jbe 91f
351:
    cmp $36,%rdi; je 36f; cmp $37,%rdi; jne 37f
36: cmpq $3,-24(%rbp); je 91f; jmp 90f
37: mov -8(%rbp),%rax; call s46_is_shared; test %rax,%rax; jz 40f
    cmpq $3,-24(%rbp); je 91f
    cmpq $21,-8(%rbp); je 90f
    movq $1,-40(%rbp); movq $0,-48(%rbp)
    cmpq $26,-8(%rbp); jne 371f; movq $2,-40(%rbp)
371: cmpq $29,-8(%rbp); jne 372f; movq $28,-40(%rbp)
372: cmpq $11,-8(%rbp); jne 373f
    movq $6,-40(%rbp); mov -16(%rbp),%rax; mov %rax,-48(%rbp)
373: cmpq $31,-8(%rbp); jne 374f
    movq $7,-40(%rbp); mov -16(%rbp),%rax; mov %rax,-48(%rbp)
374: cmpq $16,-8(%rbp); je 90f
    mov -40(%rbp),%rdi; mov -48(%rbp),%rsi; mov $2,%rdx
    mov -32(%rbp),%rcx; inc %rcx; call s46_type_auto; jmp 99f
40: mov -8(%rbp),%rax; call s46_is_mut; test %rax,%rax; jz 50f
    cmpq $3,-24(%rbp); je 91f
    movq $1,-40(%rbp); movq $0,-48(%rbp)
    cmpq $27,-8(%rbp); jne 401f; movq $2,-40(%rbp)
401: cmpq $30,-8(%rbp); jne 402f; movq $28,-40(%rbp)
402: cmpq $12,-8(%rbp); jne 403f
    movq $6,-40(%rbp); mov -16(%rbp),%rax; mov %rax,-48(%rbp)
403: cmpq $32,-8(%rbp); jne 404f
    movq $7,-40(%rbp); mov -16(%rbp),%rax; mov %rax,-48(%rbp)
404: cmpq $17,-8(%rbp); je 90f
    mov -40(%rbp),%rdi; mov -48(%rbp),%rsi; mov $1,%rdx
    mov -32(%rbp),%rcx; inc %rcx; call s46_type_auto; jmp 99f
50: cmpq $9,-8(%rbp); jne 51f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call s46_type_auto; jmp 99f
51: cmpq $10,-8(%rbp); jne 60f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call s46_type_auto
    test %rax,%rax; jz 99f
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call s46_type_auto; jmp 99f
60: cmpq $6,-8(%rbp); jne 70f
    xor %rdi,%rdi; mov -16(%rbp),%rsi; call s46_decl_kind; mov %rax,-40(%rbp)
    cmp $3,%rax; jne 601f
    cmpq $3,-24(%rbp); je 90f; jmp 91f
601: cmp $15,%rax; je 91f
    cmp $5,%rax; jb 602f; cmp $7,%rax; jbe 91f
602: cmp $10,%rax; jb 603f; cmp $14,%rax; jbe 91f
603: cmp $1,%rax; je 61f; cmp $2,%rax; je 61f
    cmp $4,%rax; jne 604f
    cmpq $2,-24(%rbp); je 90f; jmp 61f
604: cmp $8,%rax; jne 605f
    cmpq $3,-24(%rbp); je 91f; jmp 61f
605: cmp $9,%rax; jne 62f
    cmpq $3,-24(%rbp); je 91f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; xor %rdx,%rdx; call s46_decl_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call s46_type_auto
    test %rax,%rax; jz 99f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; mov $1,%rdx; call s46_decl_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call s46_type_auto; jmp 99f
61: mov -16(%rbp),%rdi; xor %rsi,%rsi; xor %rdx,%rdx; call s46_decl_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call s46_type_auto; jmp 99f
62: mov -16(%rbp),%rax; call struct_entry; mov %rax,-48(%rbp); xor %rbx,%rbx
621: mov -48(%rbp),%rax; cmp 16(%rax),%rbx; jae 91f
    lea 24(%rax),%rcx; mov %rbx,%rdx; shl $5,%rdx; add %rdx,%rcx
    cmpq $0,16(%rcx); je 622f
    mov 16(%rcx),%rdi; mov 24(%rcx),%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx
    push %rbx; call s46_type_auto; pop %rbx
    test %rax,%rax; jz 99f
622: inc %rbx; jmp 621b
70: cmpq $7,-8(%rbp); jne 90f
    mov -16(%rbp),%rax; call enum_entry; mov %rax,-48(%rbp); xor %rbx,%rbx
701: mov -48(%rbp),%rax; cmp 16(%rax),%rbx; jae 91f
    lea 24(%rax),%rcx; mov %rbx,%rdx; shl $5,%rdx; add %rdx,%rcx
    cmpq $0,16(%rcx); je 702f
    mov 16(%rcx),%rdi; mov 24(%rcx),%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx
    push %rbx; call s46_type_auto; pop %rbx
    test %rax,%rax; jz 99f
702: inc %rbx; jmp 701b
90: xor %eax,%eax; jmp 99f
91: mov $1,%rax
99: pop %rbx; leave; ret
s46_var_combine: # rdi a rsi b -> rax
    test %rdi,%rdi; jnz 1f; mov %rsi,%rax; ret
1:  test %rsi,%rsi; jnz 2f; mov %rdi,%rax; ret
2:  cmp $3,%rdi; je 3f; cmp $3,%rsi; je 3f
    cmp %rsi,%rdi; je 4f
3:  mov $3,%rax; ret
4:  mov %rdi,%rax; ret
s46_var_flip: # rdi v -> rax
    cmp $1,%rdi; je 2f; cmp $2,%rdi; je 1f; mov %rdi,%rax; ret
1:  mov $2,%rax; ret
2:  mov $1,%rax; ret
s46_var_through: # rdi outer rsi inner -> rax
    test %rdi,%rdi; jz 9f; test %rsi,%rsi; jz 9f
    cmp $3,%rdi; je 3f; cmp $3,%rsi; je 3f
    cmp $2,%rdi; jne 4f; mov %rsi,%rdi; jmp s46_var_flip
3:  mov $3,%rax; ret
4:  mov %rsi,%rax; ret
9:  xor %eax,%eax; ret
# s46_decl_variance: rdi which rsi idx rdx mode rcx depth -> rax
s46_decl_variance:
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    cmp $32,%rcx; ja 93f
    mov %rsi,%rax; test %rdi,%rdi; jnz 1f; call struct_entry; jmp 2f
1:  call enum_entry
2:  mov %rax,-40(%rbp)
    cmpq $2,296(%rax); jne 3f
    mov -8(%rbp),%rdi; mov 288(%rax),%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call s46_decl_variance; jmp 99f
3:  cmpq $0,-8(%rbp); jne 4f
    xor %rdi,%rdi; mov -16(%rbp),%rsi; call s46_decl_kind; mov %rax,-48(%rbp)
    cmpq $0,-24(%rbp); jne 31f
    cmp $2,%rax; je 91f; cmp $15,%rax; je 92f; cmp $4,%rax; je 93f
    cmp $1,%rax; je 91f; cmp $8,%rax; je 91f; cmp $9,%rax; je 91f
    jmp 4f
31: cmpq $1,-24(%rbp); jne 4f
    cmpq $9,-48(%rbp); je 91f
4:  movq $0,-56(%rbp); xor %rbx,%rbx
41: mov -40(%rbp),%rax; cmp 16(%rax),%rbx; jae 42f
    lea 24(%rax),%rcx; mov %rbx,%rdx; shl $5,%rdx; add %rdx,%rcx
    cmpq $0,16(%rcx); je 411f
    mov 16(%rcx),%rdi; mov 24(%rcx),%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx
    push %rbx; call s46_type_variance; pop %rbx
    mov %rax,%rsi; mov -56(%rbp),%rdi; call s46_var_combine
    mov %rax,-56(%rbp)
411: inc %rbx; jmp 41b
42: mov -56(%rbp),%rax; jmp 99f
91: mov $1,%rax; jmp 99f
92: mov $2,%rax; jmp 99f
93: mov $3,%rax
99: pop %rbx; leave; ret
# s46_type_variance: rdi kind rsi aux rdx mode rcx depth -> rax
s46_type_variance:
    push %rbp; mov %rsp,%rbp; sub $96,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    cmp $32,%rcx; ja 93f
    cmpq $13,-8(%rbp); jne 1f
    cmp -24(%rbp),%rsi; je 91f; jmp 90f
1:  cmpq $2,-24(%rbp); jne 2f
    mov -8(%rbp),%rax; call s46_is_shared; test %rax,%rax; jnz 91f
    mov -8(%rbp),%rax; call s46_is_mut; test %rax,%rax; jnz 93f
2:  mov -8(%rbp),%rax; call s46_is_shared; test %rax,%rax; jz 3f
    cmpq $11,-8(%rbp); jne 21f
    xor %rdi,%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call s46_decl_variance; jmp 99f
21: cmpq $31,-8(%rbp); jne 90f
    mov $1,%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call s46_decl_variance; jmp 99f
3:  mov -8(%rbp),%rax; call s46_is_mut; test %rax,%rax; jz 4f
    movq $0,-40(%rbp)
    cmpq $12,-8(%rbp); jne 31f
    xor %rdi,%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call s46_decl_variance; mov %rax,-40(%rbp)
31: cmpq $32,-8(%rbp); jne 32f
    mov $1,%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call s46_decl_variance; mov %rax,-40(%rbp)
32: cmpq $0,-40(%rbp); jne 93f; jmp 90f
4:  cmpq $16,-8(%rbp); jne 41f
    mov -16(%rbp),%rax; cmp -24(%rbp),%rax; je 91f; jmp 90f
41: cmpq $17,-8(%rbp); jne 5f
    mov -16(%rbp),%rax; cmp -24(%rbp),%rax; je 93f; jmp 90f
5:  cmpq $36,-8(%rbp); jne 51f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call s46_type_variance; jmp 99f
51: cmpq $37,-8(%rbp); jne 52f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call s46_type_variance
    test %rax,%rax; jnz 93f; jmp 90f
52: cmpq $9,-8(%rbp); jne 53f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call s46_type_variance; jmp 99f
53: cmpq $10,-8(%rbp); jne 60f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call s46_type_variance; mov %rax,-40(%rbp)
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call s46_type_variance
    mov %rax,%rsi; mov -40(%rbp),%rdi; call s46_var_combine; jmp 99f
60: cmpq $6,-8(%rbp); jne 70f
    xor %rdi,%rdi; mov -16(%rbp),%rsi; call s46_decl_kind; mov %rax,-40(%rbp)
    cmp $15,%rax; jne 601f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; xor %rdx,%rdx; call s46_decl_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call s46_type_variance
    mov %rax,%rdi; call s46_var_flip; jmp 99f
601: cmp $4,%rax; jne 602f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; xor %rdx,%rdx; call s46_decl_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call s46_type_variance
    test %rax,%rax; jnz 93f; jmp 90f
602: mov -16(%rbp),%rax; call struct_entry; mov %rax,-48(%rbp)
    cmpq $2,296(%rax); jne 61f
    mov 288(%rax),%rax; mov %rax,-56(%rbp)
    mov -16(%rbp),%rdi; xor %rsi,%rsi; xor %rdx,%rdx; call s46_decl_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call s46_type_variance; mov %rax,-64(%rbp)
    mov -16(%rbp),%rdi; xor %rsi,%rsi; mov $1,%rdx; call s46_decl_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call s46_type_variance; mov %rax,-72(%rbp)
    xor %rdi,%rdi; mov -56(%rbp),%rsi; xor %rdx,%rdx
    mov -32(%rbp),%rcx; inc %rcx; call s46_decl_variance
    mov %rax,%rdi; mov -64(%rbp),%rsi; call s46_var_through; mov %rax,-64(%rbp)
    xor %rdi,%rdi; mov -56(%rbp),%rsi; mov $1,%rdx
    mov -32(%rbp),%rcx; inc %rcx; call s46_decl_variance
    mov %rax,%rdi; mov -72(%rbp),%rsi; call s46_var_through
    mov %rax,%rsi; mov -64(%rbp),%rdi; call s46_var_combine; jmp 99f
61: xor %rdi,%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call s46_decl_variance; jmp 99f
70: cmpq $7,-8(%rbp); jne 90f
    mov -16(%rbp),%rax; call enum_entry; mov %rax,-48(%rbp)
    cmpq $2,296(%rax); jne 71f
    mov 288(%rax),%rax; mov %rax,-56(%rbp)
    mov -16(%rbp),%rdi; mov $1,%rsi; xor %rdx,%rdx; call s46_decl_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call s46_type_variance; mov %rax,-64(%rbp)
    mov -16(%rbp),%rdi; mov $1,%rsi; mov $1,%rdx; call s46_decl_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call s46_type_variance; mov %rax,-72(%rbp)
    mov $1,%rdi; mov -56(%rbp),%rsi; xor %rdx,%rdx
    mov -32(%rbp),%rcx; inc %rcx; call s46_decl_variance
    mov %rax,%rdi; mov -64(%rbp),%rsi; call s46_var_through; mov %rax,-64(%rbp)
    mov $1,%rdi; mov -56(%rbp),%rsi; mov $1,%rdx
    mov -32(%rbp),%rcx; inc %rcx; call s46_decl_variance
    mov %rax,%rdi; mov -72(%rbp),%rsi; call s46_var_through
    mov %rax,%rsi; mov -64(%rbp),%rdi; call s46_var_combine; jmp 99f
71: mov $1,%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call s46_decl_variance; jmp 99f
90: xor %eax,%eax; jmp 99f
91: mov $1,%rax; jmp 99f
93: mov $3,%rax
99: pop %rbx; leave; ret
s46_lt_add: # rdi aptr rsi alen rdx bptr rcx blen
    mov s46_lt_edge_count(%rip),%rax; cmp $32,%rax; jae die_lifetime
    lea s46_lt_edges(%rip),%r8; shl $5,%rax; add %rax,%r8
    mov %rdi,(%r8); mov %rsi,8(%r8); mov %rdx,16(%r8); mov %rcx,24(%r8)
    incq s46_lt_edge_count(%rip); ret
# s46_lt_outlives_d: rdi aptr rsi alen rdx bptr rcx blen r8 depth -> rax
s46_lt_outlives_d:
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp); mov %r8,-40(%rbp)
    cmpq $0,-16(%rbp); je 90f; cmpq $0,-32(%rbp); je 90f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx; mov -32(%rbp),%rcx
    call tr_name_eq; test %rax,%rax; jnz 91f
    cmpq $32,-40(%rbp); ja 90f
    xor %rbx,%rbx
1:  cmp s46_lt_edge_count(%rip),%rbx; jae 90f
    lea s46_lt_edges(%rip),%rax; mov %rbx,%rcx; shl $5,%rcx; add %rcx,%rax
    mov (%rax),%rdi; mov 8(%rax),%rsi; mov -8(%rbp),%rdx; mov -16(%rbp),%rcx
    push %rbx; call tr_name_eq; pop %rbx
    test %rax,%rax; jz 2f
    lea s46_lt_edges(%rip),%rax; mov %rbx,%rcx; shl $5,%rcx; add %rcx,%rax
    mov 16(%rax),%rdi; mov 24(%rax),%rsi; mov -24(%rbp),%rdx; mov -32(%rbp),%rcx
    mov -40(%rbp),%r8; inc %r8
    push %rbx; call s46_lt_outlives_d; pop %rbx
    test %rax,%rax; jnz 91f
2:  inc %rbx; jmp 1b
90: xor %eax,%eax; jmp 99f
91: mov $1,%rax
99: pop %rbx; leave; ret
s46_lt_outlives: # rdi aptr rsi alen rdx bptr rcx blen -> rax
    xor %r8,%r8; jmp s46_lt_outlives_d
s46_var_lt_set: # rdi idx rsi ptr rdx len
    cmp $0,%rdi; jl 9f; cmp $256,%rdi; jae 9f
    lea s46_var_lt_ptr(%rip),%rcx; mov %rsi,(%rcx,%rdi,8)
    lea s46_var_lt_len(%rip),%rcx; mov %rdx,(%rcx,%rdi,8)
9:  ret
s46_decl_lt_count: # rdi which rsi idx -> rax
    push %rbx; mov %rdi,%rbx
    mov %rsi,%rax; test %rdi,%rdi; jnz 1f; call struct_entry; jmp 2f
1:  call enum_entry
2:  cmpq $2,296(%rax); jne 3f; mov 288(%rax),%rsi
3:  lea s46_decl_lt_tab(%rip),%rcx
    mov %rbx,%rax; shl $7,%rax; add %rsi,%rax
    mov (%rcx,%rax,8),%rax; pop %rbx; ret
# s46_check_assign_lt: rdi dt rsi daux rdx dptr rcx dlen r8 src idx
s46_check_assign_lt:
    push %rbp; mov %rsp,%rbp; sub $80,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp); mov %r8,-40(%rbp)
    cmpq $0,-32(%rbp); je 99f
    cmpq $0,-40(%rbp); jl 99f; cmpq $256,-40(%rbp); jae 99f
    lea s46_var_lt_ptr(%rip),%rcx; mov -40(%rbp),%rax
    mov (%rcx,%rax,8),%rcx; mov %rcx,-48(%rbp)
    lea s46_var_lt_len(%rip),%rcx; mov -40(%rbp),%rax
    mov (%rcx,%rax,8),%rcx; mov %rcx,-56(%rbp)
    cmpq $0,-56(%rbp); je 99f
    mov -48(%rbp),%rdi; mov -56(%rbp),%rsi; mov -24(%rbp),%rdx; mov -32(%rbp),%rcx
    call tr_name_eq; test %rax,%rax; jnz 99f
    movq $3,-64(%rbp)
    mov -8(%rbp),%rax; call s46_is_shared; test %rax,%rax; jz 1f
    movq $1,-64(%rbp)
1:  mov -8(%rbp),%rax; call s46_is_mut; test %rax,%rax; jz 2f
    movq $3,-64(%rbp)
2:  mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call s46_holder
    cmp $1,%rax; jne 20f; movq $1,-64(%rbp); jmp 3f
20: cmp $2,%rax; jne 201f; movq $3,-64(%rbp); jmp 3f
201: cmpq $11,-8(%rbp); jne 21f
    mov $6,%rdi; mov -16(%rbp),%rsi; mov $2,%rdx; xor %rcx,%rcx
    call s46_type_variance; mov %rax,-64(%rbp)
    cmpq $0,-64(%rbp); jne 3f; movq $1,-64(%rbp); jmp 3f
21: cmpq $31,-8(%rbp); jne 22f
    mov $7,%rdi; mov -16(%rbp),%rsi; mov $2,%rdx; xor %rcx,%rcx
    call s46_type_variance; mov %rax,-64(%rbp)
    cmpq $0,-64(%rbp); jne 3f; movq $1,-64(%rbp); jmp 3f
22: cmpq $6,-8(%rbp); jne 23f
    xor %rdi,%rdi; mov -16(%rbp),%rsi; call s46_decl_lt_count
    test %rax,%rax; jz 221f
    xor %rdi,%rdi; mov -16(%rbp),%rsi; mov $2,%rdx; xor %rcx,%rcx
    call s46_decl_variance; mov %rax,-64(%rbp); jmp 3f
221: mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov $2,%rdx; xor %rcx,%rcx
    call s46_type_variance; mov %rax,-64(%rbp); jmp 3f
23: cmpq $7,-8(%rbp); jne 3f
    mov $1,%rdi; mov -16(%rbp),%rsi; call s46_decl_lt_count
    test %rax,%rax; jz 231f
    mov $1,%rdi; mov -16(%rbp),%rsi; mov $2,%rdx; xor %rcx,%rcx
    call s46_decl_variance; mov %rax,-64(%rbp); jmp 3f
231: mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov $2,%rdx; xor %rcx,%rcx
    call s46_type_variance; mov %rax,-64(%rbp)
3:  cmpq $1,-64(%rbp); jne 31f
    mov -48(%rbp),%rdi; mov -56(%rbp),%rsi; mov -24(%rbp),%rdx; mov -32(%rbp),%rcx
    call s46_lt_outlives; test %rax,%rax; jnz 99f
31: cmpq $2,-64(%rbp); jne 32f
    mov -24(%rbp),%rdi; mov -32(%rbp),%rsi; mov -48(%rbp),%rdx; mov -56(%rbp),%rcx
    call s46_lt_outlives; test %rax,%rax; jnz 99f
32: jmp die_lifetime
99: leave; ret
# s46_dc_begin: rdi owner rsi odepth rdx ot rcx oaux
s46_dc_begin:
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    cmpq $64,s46_dc_depth(%rip); jae die
    movq $0,-40(%rbp)
    cmpq $6,-24(%rbp); jne 1f
    mov -32(%rbp),%rdi; call droppable_aux; mov %rax,-40(%rbp); jmp 3f
1:  cmpq $7,-24(%rbp); jne 3f
    mov -32(%rbp),%rax; call enum_entry; mov %rax,-48(%rbp); xor %rbx,%rbx
11: mov -48(%rbp),%rax; cmp 16(%rax),%rbx; jae 3f
    lea 24(%rax),%rcx; mov %rbx,%rdx; shl $5,%rdx; add %rdx,%rcx
    cmpq $6,16(%rcx); jne 12f
    mov 24(%rcx),%rdi; push %rbx; call droppable_aux; pop %rbx
    test %rax,%rax; jz 12f; movq $1,-40(%rbp)
12: inc %rbx; jmp 11b
3:  lea s46_dc_stack(%rip),%rax; mov s46_dc_depth(%rip),%rcx
    shl $5,%rcx; add %rcx,%rax
    mov -8(%rbp),%rcx; mov %rcx,(%rax)
    mov -16(%rbp),%rcx; mov %rcx,8(%rax)
    mov -40(%rbp),%rcx; mov %rcx,16(%rax)
    mov -24(%rbp),%rcx; mov %rcx,24(%rax)
    incq s46_dc_depth(%rip)
    pop %rbx; leave; ret
s46_dc_end:
    cmpq $0,s46_dc_depth(%rip); je 9f; decq s46_dc_depth(%rip)
9:  ret
s46_dc_owner: # -> rax owner or varcount
    cmpq $0,s46_dc_depth(%rip); jne 1f
    mov varcount(%rip),%rax; ret
1:  lea s46_dc_stack(%rip),%rax; mov s46_dc_depth(%rip),%rcx
    dec %rcx; shl $5,%rcx; add %rcx,%rax; mov (%rax),%rax; ret
s46_dc_odepth: # -> rax odepth or block_depth
    cmpq $0,s46_dc_depth(%rip); jne 1f
    mov block_depth(%rip),%rax; ret
1:  lea s46_dc_stack(%rip),%rax; mov s46_dc_depth(%rip),%rcx
    dec %rcx; shl $5,%rcx; add %rcx,%rax; mov 8(%rax),%rax; ret
s46_dc_borrow: # rdi tidx; inline/generic bodies: caller dc does not apply
    cmpq $0,inline_active(%rip); jne 9f
    cmpq $0,s46_dc_depth(%rip); je 9f
    cmp $0,%rdi; jl 9f
    push %rbx; push %r12; mov %rdi,%r12; xor %rbx,%rbx
1:  cmp s46_dc_depth(%rip),%rbx; jae 8f
    lea s46_dc_stack(%rip),%rax; mov %rbx,%rcx; shl $5,%rcx; add %rcx,%rax
    mov 24(%rax),%rcx
    cmp $4,%rcx; je 11f; cmp $5,%rcx; je 11f
    cmp $6,%rcx; je 11f; cmp $7,%rcx; je 11f
    cmp $9,%rcx; je 11f; cmp $10,%rcx; je 11f
    cmp $11,%rcx; je 11f; cmp $12,%rcx; je 11f
    cmp $16,%rcx; je 11f; cmp $17,%rcx; je 11f
    cmp $26,%rcx; je 11f; cmp $27,%rcx; je 11f
    cmp $29,%rcx; je 11f; cmp $30,%rcx; je 11f
    cmp $31,%rcx; je 11f; cmp $32,%rcx; jne 2f
11: lea var_depth(%rip),%rcx; mov (%rcx,%r12,8),%rcx
    cmp 8(%rax),%rcx; ja die_dropcheck
    cmpq $0,16(%rax); je 2f
    cmp (%rax),%r12; ja die_dropcheck
2:  inc %rbx; jmp 1b
8:  pop %r12; pop %rbx
9:  ret
s46_is_pin: # rdi kind rsi aux -> rax
    cmp $6,%rdi; jne 9f
    xor %rdi,%rdi; call s46_decl_kind
    cmp $1,%rax; je 8f
9:  xor %eax,%eax; ret
8:  mov $1,%rax; ret
s46_lb_has: # rax ptr rdx len -> rax 1/0
    cmpq $0,s46_lb_overflow(%rip); jne 8f
    push %rbx; push %r12; push %r13
    mov %rax,%r12; mov %rdx,%r13; xor %rbx,%rbx
1:  cmp s46_lb_count(%rip),%rbx; jae 9f
    lea s46_lb_lens(%rip),%rax; cmp %r13,(%rax,%rbx,8); jne 2f
    lea s46_lb_ptrs(%rip),%rax; mov (%rax,%rbx,8),%rdi
    mov %r13,%rsi; mov %r12,%rdx; mov %r13,%rcx
    push %rbx; call tr_name_eq; pop %rbx
    test %rax,%rax; jnz 7f
2:  inc %rbx; jmp 1b
7:  mov $1,%rax; jmp 10f
9:  xor %eax,%eax
10: pop %r13; pop %r12; pop %rbx; ret
8:  mov $1,%rax; ret
s46_lb_add: # rdi ptr rsi len
    push %rdi; push %rsi; mov %rdi,%rax; mov %rsi,%rdx
    call s46_lb_has; pop %rsi; pop %rdi
    test %rax,%rax; jnz 9f
    cmpq $128,s46_lb_count(%rip); jae 8f
    mov s46_lb_count(%rip),%rcx
    lea s46_lb_ptrs(%rip),%rax; mov %rdi,(%rax,%rcx,8)
    lea s46_lb_lens(%rip),%rax; mov %rsi,(%rax,%rcx,8)
    incq s46_lb_count(%rip); ret
8:  movq $1,s46_lb_overflow(%rip)
9:  ret
# s46_parse_where: rdi tidx (-1 = non-generic, lifetime bounds only;
# >=0 generic template, T bounds go to gp_tmp_bounds). pos after ret type.
s46_parse_where:
    push %rbp; mov %rsp,%rbp; sub $80,%rsp; push %rbx
    mov %rdi,-8(%rbp)
    call peekident; test %rdx,%rdx; jz 99f
    mov %rax,%rdi; mov %rdx,%rsi; lea s46_n_where(%rip),%rdx
    push %rsi; call s46_name3; pop %rsi
    test %rax,%rax; jz 99f
    add %rsi,pos(%rip)
1:  mov $39,%rdi; call acceptc; test %rax,%rax; jz 5f
    call peekident; test %rdx,%rdx; jz die_lifetime
    mov %rax,-16(%rbp); mov %rdx,-24(%rbp); add %rdx,pos(%rip)
    mov $58,%rdi; call expectc
    mov $39,%rdi; call expectc
    call peekident; test %rdx,%rdx; jz die_lifetime
    mov %rdx,%rcx; mov %rax,%rdx
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi
    mov %rax,%rdx; add %rcx,pos(%rip)
    call s46_lt_add; jmp 8f
5:  call peekident; test %rdx,%rdx; jz die_lifetime
    mov %rax,-16(%rbp); mov %rdx,-24(%rbp); add %rdx,pos(%rip)
    cmpq $0,-8(%rbp); jl die_lifetime
    xor %rbx,%rbx
51: cmp gp_tmp_n(%rip),%rbx; jae die_lifetime
    lea gp_tmp_ptrs(%rip),%rax; mov (%rax,%rbx,8),%rdi
    lea gp_tmp_lens(%rip),%rax; mov (%rax,%rbx,8),%rsi
    mov -16(%rbp),%rdx; mov -24(%rbp),%rcx
    push %rbx; call tr_name_eq; pop %rbx
    test %rax,%rax; jnz 52f
    inc %rbx; jmp 51b
52: mov %rbx,-40(%rbp)
    mov $58,%rdi; call expectc
6:  call peekident; test %rdx,%rdx; jz die_lifetime
    mov %rax,%rdi; mov %rdx,%rsi; add %rdx,pos(%rip)
    call s46_bound_kind; test %rax,%rax; jz die_lifetime
    neg %rax; sub $2,%rax; mov %rax,-48(%rbp)
    mov -40(%rbp),%rcx; shl $1,%rcx; xor %rbx,%rbx
61: cmp $2,%rbx; jae die_lifetime
    lea gp_tmp_bounds(%rip),%rax; lea (%rcx,%rbx),%rdx
    cmpq $-1,(%rax,%rdx,8); je 62f
    inc %rbx; jmp 61b
62: lea gp_tmp_bounds(%rip),%rax; mov -40(%rbp),%rcx; shl $1,%rcx
    add %rbx,%rcx; mov -48(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    mov $43,%rdi; call acceptc; test %rax,%rax; jnz 6b
8:  mov $44,%rdi; call acceptc; test %rax,%rax; jnz 1b
99: pop %rbx; leave; ret
s46_check_return_origin: # validate/record actual returned origin param
    cmpq $0,inline_active(%rip); jne 99f
    cmpq $0,s46_ret_lt_len(%rip); je 99f
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov bare_src(%rip),%rax; cmp $0,%rax; jge 1f
    mov expr_target(%rip),%rax
1:  mov %rax,-8(%rbp)
    cmp $0,%rax; jl 98f
    cmp cur_param_count(%rip),%rax; jae 98f
    lea param_lt_ids(%rip),%rcx; mov (%rcx,%rax,8),%rax
    test %rax,%rax; jz die_lifetime
    dec %rax
    lea lt_decl_ptrs(%rip),%rcx; mov (%rcx,%rax,8),%rdi
    lea lt_decl_lens(%rip),%rcx; mov (%rcx,%rax,8),%rsi
    mov s46_ret_lt_ptr(%rip),%rdx; mov s46_ret_lt_len(%rip),%rcx
    call s46_lt_outlives; test %rax,%rax; jz die_lifetime
    cmpq $-2,s46_cur_origin(%rip); jne 2f
    mov -8(%rbp),%rax; mov %rax,s46_cur_origin(%rip); jmp 98f
2:  mov -8(%rbp),%rax; cmp s46_cur_origin(%rip),%rax; jne die_lifetime
98: leave
99: ret
# ---- step44 conditional-move drop flag (mirror stage1) ----
drop_flag_emit: # rdi idx rsi val; emit movq $val,-slot*8(%rbp) if flagged
    lea dropflag_slot(%rip),%rcx; mov (%rcx,%rdi,8),%rcx
    test %rcx,%rcx; jle 9f
    push %rcx; push %rsi
    lea s_movq_dollar(%rip),%rsi; call emits
    pop %rax; call emitnum
    lea s_comma_minus(%rip),%rsi; call emits
    pop %rax; imul $8,%rax; call emitnum
    lea s_rbp_nl(%rip),%rsi; jmp emits
9:  ret
# ---- step46 panic unwind ----
# panic/panik/প্যানিক[(v)] + panic!(v); catch_unwind/panik_dhoro/
# প্যানিক_ধরো(f) -> Result<i64,i64>. Defer/drop registrations push a
# runtime cleanup node (only when a panic name appears in the
# expanded source) so unwinding runs defer+Drop LIFO across frames
# to the nearest catch handler, else prints the panic value
# trilingually, cleans up and exits 101. Double panic aborts 101.
# Arithmetic/bounds traps still abort without unwinding.
panic_scan: # set panic_used if a panic/catch name token appears
    push %rbp; mov %rsp,%rbp; sub $16,%rsp; push %rbx; push %r12
    mov srcbase(%rip),%rbx
1:  cmp endp(%rip),%rbx; jae 9f
    movzbq (%rbx),%rax
    cmp $34,%rax; je 2f
    cmp $47,%rax; jne 3f
    lea 1(%rbx),%rax; cmp endp(%rip),%rax; jae 3f; cmpb $47,1(%rbx); jne 3f
21: cmp endp(%rip),%rbx; jae 9f; cmpb $10,(%rbx); je 4f; inc %rbx; jmp 21b
2:  inc %rbx
22: cmp endp(%rip),%rbx; jae 9f; movzbq (%rbx),%rax; inc %rbx
    cmp $92,%rax; jne 23f; inc %rbx; jmp 22b
23: cmp $34,%rax; jne 22b; jmp 1b
3:  mov (%rbx),%r8b; call isident; jnc 4f
    mov %rbx,%r12
31: cmp endp(%rip),%rbx; jae 32f; mov (%rbx),%r8b; call isident; jnc 32f
    inc %rbx; jmp 31b
32: mov %r12,%rax; mov %rbx,%rdx; sub %r12,%rdx; call kwid
    cmp $100,%rax; je 8f; cmp $101,%rax; je 8f; jmp 1b
4:  inc %rbx; jmp 1b
8:  movq $1,panic_used(%rip)
9:  pop %r12; pop %rbx; leave; ret
emit_cleanup_push: # rdi entry rsi isdrop rdx thunk/aux rcx argslot r8 flagslot
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp); mov %r8,-40(%rbp)
    mov $1,%rdi; call alloc_temp; mov %rax,-48(%rbp)
    lea defer_node_slots(%rip),%rcx; mov -8(%rbp),%rdx; mov %rax,(%rcx,%rdx,8)
    lea s_push(%rip),%rsi; call emits
    lea s_push_rdx(%rip),%rsi; call emits
    call emit_preserve29
    cmpq $1,-16(%rbp); je 1f
    lea s_pn_lea_deferthunk(%rip),%rsi; call emits
    mov -24(%rbp),%rax; call emitnum; jmp 2f
1:  lea s_pn_lea_dropthunk(%rip),%rsi; call emits
    mov -24(%rbp),%rax; call emitnum
    xor %rbx,%rbx
11: cmp dropthunk_count(%rip),%rbx; jae 12f
    lea dropthunk_auxs(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    cmp -24(%rbp),%rax; je 2f; inc %rbx; jmp 11b
12: cmpq $512,dropthunk_count(%rip); jae die
    lea dropthunk_auxs(%rip),%rcx; mov dropthunk_count(%rip),%rdx
    mov -24(%rbp),%rax; mov %rax,(%rcx,%rdx,8); incq dropthunk_count(%rip)
2:  lea s_pn_rip_rdi(%rip),%rsi; call emits
    cmpq $1,-16(%rbp); je 3f
    lea s_pn_mov_rbp_rsi(%rip),%rsi; call emits; jmp 4f
3:  lea s_lea_minus(%rip),%rsi; call emits
    mov -32(%rbp),%rax; inc %rax; imul $8,%rax; call emitnum
    lea s_pn_rbp_rsi(%rip),%rsi; call emits
    lea s_lea_minus(%rip),%rsi; call emits
    mov -40(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_pn_rbp_rdx(%rip),%rsi; call emits
4:  lea s_pn_call_push(%rip),%rsi; call emits
    mov -48(%rbp),%rax; inc %rax; imul $8,%rax; call emitnum
    lea s_rbp_nl(%rip),%rsi; call emits
    call emit_restore29
    lea s_pop_rdx(%rip),%rsi; call emits
    lea s_pop_rax(%rip),%rsi; call emits
    pop %rbx; leave; ret
demote_all_regs: # spill reg/xmm vars to frame slots for a defer thunk
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx; push %r12
    lea s_push(%rip),%rsi; call emits
    xor %rbx,%rbx
1:  cmp varcount(%rip),%rbx; jae 9f
    mov %rbx,%rax; call varentry; mov %rax,%r12
    mov 16(%r12),%rax; mov %rax,-8(%rbp)
    cmp $5000,%rax; jb 2f; cmp $5007,%rax; ja 2f
    jmp 3f
2:  cmp $1,%rax; jb 8f; cmp $6,%rax; ja 8f
3:  mov nextslot(%rip),%rax; cmp $7,%rax; jae 31f; mov $7,%rax
31: mov %rax,-16(%rbp); lea 1(%rax),%rcx; mov %rcx,nextslot(%rip)
    cmp maxslot(%rip),%rax; jbe 32f; mov %rax,maxslot(%rip)
32: movq $1,force_frame(%rip)
    cmpq $5000,-8(%rbp); jae 5f
    mov -8(%rbp),%rcx; mov borrowed_bitmap(%rip),%rdx; bt %rcx,%rdx; jc 4f
    lea s_mov(%rip),%rsi; call emits
    mov -8(%rbp),%rax; dec %rax; lea varregs(%rip),%rsi
    mov (%rsi,%rax,8),%rsi; call emits
    lea s_comma_rax(%rip),%rsi; call emits; jmp 6f
4:  lea s_mov_minus(%rip),%rsi; call emits
    mov -8(%rbp),%rax; add $6,%rax; imul $8,%rax; call emitnum
    lea s_rbp_rax(%rip),%rsi; call emits; jmp 6f
5:  lea s_movq(%rip),%rsi; call emits
    mov -8(%rbp),%rax; sub $4992,%rax; call emit_xmm_reg
    lea s_comma_minus(%rip),%rsi; call emits
    mov -16(%rbp),%rax; inc %rax; imul $8,%rax; call emitnum
    lea s_rbp_nl(%rip),%rsi; call emits; jmp 7f
6:  lea s_movstore2(%rip),%rsi; call emits
    mov -16(%rbp),%rax; call emit_slot_stack
    lea s_nl(%rip),%rsi; call emits
7:  mov -16(%rbp),%rax; mov %rax,16(%r12)
8:  inc %rbx; jmp 1b
9:  lea s_pop_rax(%rip),%rsi; call emits
    pop %r12; pop %rbx; leave; ret
emit_drop_thunks: # .Ldropthunk<aux>: %rdi = value ptr, for unwinding
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx
1:  mov dropthunk_emitted(%rip),%rax; cmp dropthunk_count(%rip),%rax; jae 9f
    lea dropthunk_auxs(%rip),%rcx; mov (%rcx,%rax,8),%rbx
    incq dropthunk_emitted(%rip)
    lea s_pn_Ldropthunk(%rip),%rsi; call emits
    mov %rbx,%rax; call emitnum
    lea s_pn_colon_nl(%rip),%rsi; call emits
    mov regcount(%rip),%rax; mov %rax,-8(%rbp); movq $6,regcount(%rip)
    mov xmmcount(%rip),%rax; mov %rax,-16(%rbp); movq $0,xmmcount(%rip)
    lea s_pn_push_rdi(%rip),%rsi; call emits
    xor %rdi,%rdi; mov %rbx,%rsi; call emit_drop_at_ptr
    lea s_pn_pop_rcx(%rip),%rsi; call emits
    lea s_pn_ret(%rip),%rsi; call emits
    mov -8(%rbp),%rax; mov %rax,regcount(%rip)
    mov -16(%rbp),%rax; mov %rax,xmmcount(%rip)
    jmp 1b
9:  pop %rbx; leave; ret
register_drop: # rdi var idx rsi struct aux; no-op unless droppable
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    mov %rsi,%rdi; call droppable_aux; test %rax,%rax; jz 9f
    cmpq $256,defer_count(%rip); jae die
    mov defer_count(%rip),%rcx; mov %rcx,-32(%rbp)
    lea defer_kinds(%rip),%rax; movq $1,(%rax,%rcx,8)
    lea defer_vars(%rip),%rax; mov -8(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea defer_auxs(%rip),%rax; mov -16(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea defer_starts(%rip),%rax; movq $0,(%rax,%rcx,8)
    lea defer_ends(%rip),%rax; movq $0,(%rax,%rcx,8)
    incq defer_count(%rip)
    lea dropflag_cand(%rip),%rcx; mov -8(%rbp),%rdx; mov (%rcx,%rdx,8),%rax
    test %rax,%rax; jnz 71f
    mov -8(%rbp),%rax; call varentry; mov 16(%rax),%rax; mov %rax,-24(%rbp)
    mov $6,%rax; mov -16(%rbp),%rdi; call type_size; add -24(%rbp),%rax; inc %rax
    cmp nextslot(%rip),%rax; jae 6f; mov nextslot(%rip),%rax; inc %rax
6:  cmp maxslot(%rip),%rax; ja 7f; mov maxslot(%rip),%rax; inc %rax
7:  cmp $7,%rax; jae 71f; mov $7,%rax
71: lea dropflag_slot(%rip),%rcx
    mov -8(%rbp),%rdx; mov %rax,(%rcx,%rdx,8); mov %rax,-40(%rbp)
    mov %rax,maxslot(%rip); inc %rax
    cmp nextslot(%rip),%rax; jbe 8f; mov %rax,nextslot(%rip)
8:  mov -8(%rbp),%rdi; mov $1,%rsi; call drop_flag_emit
    cmpq $1,panic_used(%rip); jne 9f
    mov -8(%rbp),%rax; call varentry; mov 16(%rax),%rax; mov %rax,-24(%rbp)
    mov $6,%rax; mov -16(%rbp),%rdi; call type_size
    add -24(%rbp),%rax; dec %rax; mov %rax,%rcx
    mov -32(%rbp),%rdi; mov $1,%rsi; mov -16(%rbp),%rdx; mov -40(%rbp),%r8
    call emit_cleanup_push
9:  pop %rbx; leave; ret
emit_drop_preserve: # push rax/rdx + r10/r11 var regs; drop_stack_off=bytes
    movq $1,temp_used(%rip)
    lea s_push(%rip),%rsi; call emits
    lea s_push_rdx(%rip),%rsi; call emits
    movq $16,drop_stack_off(%rip)
    cmpq $4,regcount(%rip); jbe 9f
    lea s_push_r10(%rip),%rsi; call emits
    cmpq $5,regcount(%rip); jbe 1f
    lea s_push_r11(%rip),%rsi; call emits; jmp 2f
1:  lea s_sub8_rsp(%rip),%rsi; call emits
2:  movq $32,drop_stack_off(%rip)
9:  ret
emit_drop_restore:
    cmpq $4,regcount(%rip); jbe 9f
    cmpq $5,regcount(%rip); jbe 1f
    lea s_pop_r11(%rip),%rsi; call emits; jmp 2f
1:  lea s_add8_rsp(%rip),%rsi; call emits
2:  lea s_pop_r10(%rip),%rsi; call emits
9:  lea s_pop_rdx(%rip),%rsi; call emits
    lea s_pop_rax(%rip),%rsi; jmp emits
emit_drop_call: # rdi fn idx; receiver already in %rdi at runtime
    push %rdi; call emit_xmm_spill; lea s_call(%rip),%rsi; call emits; pop %rax
    imul $384,%rax; lea fns(%rip),%rcx; add %rcx,%rax
    mov 8(%rax),%rdx; mov (%rax),%rax; call emitfnlabel
    lea s_nl(%rip),%rsi; call emits; jmp emit_xmm_restore
emit_drop_rec_slot: # rdi word0 slot rsi aux; own drop, then fields decl order
    push %rbp; mov %rsp,%rbp; sub $96,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    mov %rsi,%rdi; call find_drop_method; cmp $0,%rax; jl 1f
    mov %rax,-24(%rbp)
    lea s_lea_minus(%rip),%rsi; call emits
    mov -8(%rbp),%rax; inc %rax; imul $8,%rax; call emitnum
    lea s_rbp_rdi(%rip),%rsi; call emits
    mov -24(%rbp),%rdi; call emit_drop_call
1:  mov -16(%rbp),%rax; call struct_entry; mov %rax,-32(%rbp); xor %rbx,%rbx
2:  mov -32(%rbp),%rax; cmp 16(%rax),%rbx; jae 9f
    mov -32(%rbp),%rdi; mov %rbx,%rsi; push %rbx; call member_info; pop %rbx
    cmpq $6,member_type(%rip); jne 3f
    mov member_aux(%rip),%rax; mov %rax,-40(%rbp)
    mov member_off(%rip),%rax; mov %rax,-48(%rbp)
    mov -40(%rbp),%rdi; push %rbx; call droppable_aux; pop %rbx
    test %rax,%rax; jz 3f
    mov -8(%rbp),%rdi; sub -48(%rbp),%rdi; mov -40(%rbp),%rsi
    push %rbx; call emit_drop_rec_slot; pop %rbx
3:  inc %rbx; jmp 2b
9:  pop %rbx; leave; ret
emit_drop_at_slot: # rdi word0 slot rsi aux; preserves rax/rdx/r10/r11
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    call emit_drop_preserve
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call emit_drop_rec_slot
    call emit_drop_restore
    leave; ret
emit_drop_rec_ptr: # rdi off words rsi aux; base ptr at drop_stack_off(%rsp)
    push %rbp; mov %rsp,%rbp; sub $96,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    mov %rsi,%rdi; call find_drop_method; cmp $0,%rax; jl 1f
    mov %rax,-24(%rbp)
    lea s_mov_sp(%rip),%rsi; call emits
    mov drop_stack_off(%rip),%rax; call emitnum
    lea s_rsp_rdi(%rip),%rsi; call emits
    lea s_lea(%rip),%rsi; call emits
    mov -8(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_rdi_rdi(%rip),%rsi; call emits
    mov -24(%rbp),%rdi; call emit_drop_call
1:  mov -16(%rbp),%rax; call struct_entry; mov %rax,-32(%rbp); xor %rbx,%rbx
2:  mov -32(%rbp),%rax; cmp 16(%rax),%rbx; jae 9f
    mov -32(%rbp),%rdi; mov %rbx,%rsi; push %rbx; call member_info; pop %rbx
    cmpq $6,member_type(%rip); jne 3f
    mov member_aux(%rip),%rax; mov %rax,-40(%rbp)
    mov member_off(%rip),%rax; mov %rax,-48(%rbp)
    mov -40(%rbp),%rdi; push %rbx; call droppable_aux; pop %rbx
    test %rax,%rax; jz 3f
    mov -8(%rbp),%rdi; add -48(%rbp),%rdi; mov -40(%rbp),%rsi
    push %rbx; call emit_drop_rec_ptr; pop %rbx
3:  inc %rbx; jmp 2b
9:  pop %rbx; leave; ret
emit_drop_at_ptr: # rdi off words rsi aux; base ptr on runtime stack top
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    call emit_drop_preserve
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call emit_drop_rec_ptr
    call emit_drop_restore
    leave; ret
emit_drop_var: # rdi var idx; runtime drop-flag if present, else moved
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx
    mov %rdi,-8(%rbp); movq $0,-32(%rbp)
    lea dropflag_slot(%rip),%rcx; mov (%rcx,%rdi,8),%rax; mov %rax,-40(%rbp)
    test %rax,%rax; jg 1f
    lea moved_flags(%rip),%rcx; cmpq $0,(%rcx,%rdi,8); jne 9f
1:  mov -8(%rbp),%rax; call varentry; mov %rax,-16(%rbp)
    cmpq $6,24(%rax); jne 9f
    mov 40(%rax),%rax; mov %rax,-24(%rbp)
    mov %rax,%rdi; call droppable_aux; test %rax,%rax; jz 9f
    cmpq $0,-40(%rbp); jle 2f
    incq labelctr(%rip); mov labelctr(%rip),%rax; mov %rax,-32(%rbp)
    lea s_cmpq0_minus(%rip),%rsi; call emits
    mov -40(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_rbp_je(%rip),%rsi; call emits
    mov -32(%rbp),%rax; lea s_Ldf(%rip),%rsi; call emitlabel
    lea s_nl(%rip),%rsi; call emits
    mov -8(%rbp),%rdi; xor %rsi,%rsi; call drop_flag_emit
2:  mov $6,%rax; mov -24(%rbp),%rdi; call type_size
    mov -16(%rbp),%rcx; add 16(%rcx),%rax; dec %rax
    mov %rax,%rdi; mov -24(%rbp),%rsi; call emit_drop_at_slot
    cmpq $0,-32(%rbp); je 9f
    mov -32(%rbp),%rax; lea s_Ldf(%rip),%rsi; call emitlabel
    lea s_colon_nl(%rip),%rsi; call emits
9:  pop %rbx; leave; ret
move_bare: # rdi var idx or -1; mark moved if expr_type non-Copy
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rdi,%rbx; cmp $0,%rbx; jl 9f
    mov expr_type(%rip),%rax; call is_copy_type; test %rax,%rax; jnz 9f
    mov %rbx,%rax; call nll_release
    mov %rbx,%rax; call varentry
    cmpq $0,48(%rax); jne die_borrow; cmpq $0,56(%rax); jne die_borrow
    lea moved_flags(%rip),%rcx; movq $1,(%rcx,%rbx,8)
    mov %rbx,%rdi; xor %rsi,%rsi; call drop_flag_emit
9:  pop %rbx; leave; ret
check_partial_move: # rdi term1 rsi term2(0=none); pos at RHS, no consume.
    # Bare field chain a.b.c + terminator is a partial-move position:
    # droppable struct end -> die_drop (as before); otherwise push a
    # pending entry (owner, top-field ordinal, end type) applied by
    # apply_partial_move after the RHS parses. Always pushes one entry.
    push %rbp; mov %rsp,%rbp; sub $96,%rsp
    push %rbx; push %r12; push %r13
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); movq $0,-40(%rbp)
    movq $-1,-64(%rbp); movq $0,-72(%rbp)
    call peekident; test %rdx,%rdx; jz 99f
    mov %rax,-48(%rbp); mov %rdx,-56(%rbp)
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    test %rax,%rax; jnz 99f
    mov -48(%rbp),%rax; mov -56(%rbp),%rdx; call findvaridx
    cmp $0,%rax; jl 99f
    mov %rax,-64(%rbp)
    call varentry
    cmpq $6,24(%rax); je 1f; cmpq $11,24(%rax); je 1f
    cmpq $12,24(%rax); jne 99f
1:  movq $6,-24(%rbp); mov 40(%rax),%rcx; mov %rcx,-32(%rbp)
    mov -48(%rbp),%rbx; add -56(%rbp),%rbx
2:  cmp endp(%rip),%rbx; jae 99f; movzbq (%rbx),%rax
    cmp $32,%rax; je 21f; cmp $9,%rax; je 21f
    cmp $10,%rax; je 21f; cmp $13,%rax; je 21f
    cmp $47,%rax; jne 3f; cmpb $47,1(%rbx); jne 3f
22: cmp endp(%rip),%rbx; jae 99f; cmpb $10,(%rbx); je 2b
    inc %rbx; jmp 22b
21: inc %rbx; jmp 2b
3:  cmp $46,%rax; jne 5f
    cmpq $6,-24(%rbp); jne 99f
    inc %rbx
31: cmp endp(%rip),%rbx; jae 99f; movzbq (%rbx),%rax
    cmp $32,%rax; je 32f; cmp $9,%rax; je 32f
    cmp $10,%rax; je 32f; cmp $13,%rax; jne 33f
32: inc %rbx; jmp 31b
33: mov %rbx,%r12; xor %r13,%r13
34: lea (%r12,%r13),%rax; cmp endp(%rip),%rax; jae 35f
    mov (%rax),%r8b; push %rax; call isident; pop %rax; jnc 35f
    inc %r13; jmp 34b
35: test %r13,%r13; jz 99f
    mov -32(%rbp),%rax; call struct_entry
    mov %r12,%rsi; mov %r13,%rdx; call find_member
    cmp $0,%rax; jl 99f
    cmpq $0,-40(%rbp); jne 36f; mov %rax,-72(%rbp)
36: incq -40(%rbp)
    mov member_type(%rip),%rax; mov %rax,-24(%rbp)
    mov member_aux(%rip),%rax; mov %rax,-32(%rbp)
    mov %r12,%rbx; add %r13,%rbx; jmp 2b
5:  cmpq $0,-40(%rbp); je 99f
    cmp -8(%rbp),%rax; je 6f
    cmpq $0,-16(%rbp); je 99f; cmp -16(%rbp),%rax; jne 99f
6:  cmpq $6,-24(%rbp); jne 7f
    mov -32(%rbp),%rdi; call droppable_aux; test %rax,%rax; jz 7f
    jmp die_drop
7:  # push pending partial move
    mov pm_count(%rip),%rcx; cmp $64,%rcx; jae die
    lea pm_idx(%rip),%rax; mov -64(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea pm_field(%rip),%rax; mov -72(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea pm_type(%rip),%rax; mov -24(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    incq pm_count(%rip)
    pop %r13; pop %r12; pop %rbx; leave; ret
99: mov pm_count(%rip),%rcx; cmp $64,%rcx; jae die
    lea pm_idx(%rip),%rax; movq $-1,(%rax,%rcx,8)
    lea pm_field(%rip),%rax; movq $0,(%rax,%rcx,8)
    lea pm_type(%rip),%rax; movq $0,(%rax,%rcx,8)
    incq pm_count(%rip)
    pop %r13; pop %r12; pop %rbx; leave; ret
apply_partial_move: # pop pending entry; mark top field moved if non-Copy
    cmpq $0,pm_count(%rip); je 9f
    decq pm_count(%rip); mov pm_count(%rip),%rcx
    lea pm_idx(%rip),%rax; mov (%rax,%rcx,8),%rdi
    cmp $0,%rdi; jl 9f
    lea pm_type(%rip),%rax; mov (%rax,%rcx,8),%rax
    push %rdi; push %rcx; call is_copy_type; pop %rcx; pop %rdi
    test %rax,%rax; jnz 9f
    lea pm_field(%rip),%rax; mov (%rax,%rcx,8),%rsi
    jmp mark_field_moved
9:  ret
emit_defers: # rdi downto: emit pending defers/drops LIFO, preserve rax/rdx
    cmp defer_count(%rip),%rdi; jae 99f
    incq lv_defer_emit(%rip)
    push %rbp; mov %rsp,%rbp; sub $96,%rsp
    push %rbx; push %r12
    mov %rdi,-8(%rbp)
    mov pos(%rip),%rax; mov %rax,-16(%rbp)
    mov expr_type(%rip),%rax; mov %rax,-24(%rbp)
    mov expr_aux(%rip),%rax; mov %rax,-32(%rbp)
    mov expr_target(%rip),%rax; mov %rax,-40(%rbp)
    mov expr_origin(%rip),%rax; mov %rax,-48(%rbp)
    mov expr_pending(%rip),%rax; mov %rax,-56(%rbp)
    mov borrow_mode(%rip),%rax; mov %rax,-64(%rbp)
    mov hint_kind(%rip),%rax; mov %rax,-72(%rbp)
    mov hint_aux(%rip),%rax; mov %rax,-80(%rbp)
    mov callborrow_count(%rip),%rax; mov %rax,-88(%rbp)
    lea s_push(%rip),%rsi; call emits
    lea s_push_rdx(%rip),%rsi; call emits
    mov defer_count(%rip),%rbx
1:  cmp -8(%rbp),%rbx; jbe 2f; dec %rbx
    cmpq $1,panic_used(%rip); jne 12f
    # unregister this node before inline cleanup (no double run)
    call emit_preserve29
    lea s_pn_mov_minus(%rip),%rsi; call emits
    lea defer_node_slots(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    inc %rax; imul $8,%rax; call emitnum
    lea s_pn_call_remove(%rip),%rsi; call emits
    call emit_restore29
12: lea defer_kinds(%rip),%rcx; cmpq $0,(%rcx,%rbx,8); je 11f
    lea defer_vars(%rip),%rcx; mov (%rcx,%rbx,8),%rdi
    push %rbx; call emit_drop_var; pop %rbx; jmp 1b
11: lea defer_starts(%rip),%rcx; mov (%rcx,%rbx,8),%rax; mov %rax,pos(%rip)
    movq $1,borrow_mode(%rip); movq $0,hint_kind(%rip)
    push %rbx; call parse_expr; pop %rbx
    mov -88(%rbp),%rcx
3:  cmp callborrow_count(%rip),%rcx; jae 4f
    lea callborrows(%rip),%rax; mov (%rax,%rcx,8),%rax
    push %rcx; call varentry; pop %rcx
    lea callborrow_mut(%rip),%rdx; cmpq $0,(%rdx,%rcx,8); je 31f
    cmpq $0,56(%rax); jle 98f; decq 56(%rax)
98:; jmp 32f
31: decq 48(%rax)
32: inc %rcx; jmp 3b
4:  mov -88(%rbp),%rax; mov %rax,callborrow_count(%rip)
    jmp 1b
2:  lea s_pop_rdx(%rip),%rsi; call emits
    lea s_pop_rax(%rip),%rsi; call emits
    mov -16(%rbp),%rax; mov %rax,pos(%rip)
    mov -24(%rbp),%rax; mov %rax,expr_type(%rip)
    mov -32(%rbp),%rax; mov %rax,expr_aux(%rip)
    mov -40(%rbp),%rax; mov %rax,expr_target(%rip)
    mov -48(%rbp),%rax; mov %rax,expr_origin(%rip)
    mov -56(%rbp),%rax; mov %rax,expr_pending(%rip)
    mov -64(%rbp),%rax; mov %rax,borrow_mode(%rip)
    mov -72(%rbp),%rax; mov %rax,hint_kind(%rip)
    mov -80(%rbp),%rax; mov %rax,hint_aux(%rip)
    mov -8(%rbp),%rdi
    pop %r12; pop %rbx; leave
    decq lv_defer_emit(%rip)
    cmpq $1,panic_used(%rip); jne 99f
    jmp emit_defer_thunks
99: ret
emit_defer_thunks: # rdi downto; generate .Ldeferthunk<id> bodies
    push %rbp; mov %rsp,%rbp; sub $128,%rsp; push %rbx; push %r12
    mov %rdi,-8(%rbp)
    mov %rdi,%rbx; xor %r12,%r12
1:  cmp defer_count(%rip),%rbx; jae 2f
    lea defer_kinds(%rip),%rcx; cmpq $0,(%rcx,%rbx,8); jne 11f
    lea defer_thunk_done(%rip),%rcx; cmpq $0,(%rcx,%rbx,8); jne 11f
    mov $1,%r12
11: inc %rbx; jmp 1b
2:  test %r12,%r12; jz 9f
    incq labelctr(%rip); mov labelctr(%rip),%rax; mov %rax,-16(%rbp)
    lea s_pn_jmp(%rip),%rsi; call emits
    mov -16(%rbp),%rax; lea s_pn_Ldeferdone(%rip),%rsi; call emitlabel
    lea s_nl(%rip),%rsi; call emits
    # interval/nonneg facts from the cleanup point must not fold
    xor %rbx,%rbx
21: cmp varcount(%rip),%rbx; jae 22f
    lea rng_flags(%rip),%rcx; movq $0,(%rcx,%rbx,8)
    lea elem_flags(%rip),%rcx; movq $0,(%rcx,%rbx,8)
    lea nonneg(%rip),%rcx; movq $0,(%rcx,%rbx,8)
    inc %rbx; jmp 21b
22: call chk_invalidate
    mov pos(%rip),%rax; mov %rax,-24(%rbp)
    mov expr_type(%rip),%rax; mov %rax,-32(%rbp)
    mov expr_aux(%rip),%rax; mov %rax,-40(%rbp)
    mov expr_target(%rip),%rax; mov %rax,-48(%rbp)
    mov expr_origin(%rip),%rax; mov %rax,-56(%rbp)
    mov expr_pending(%rip),%rax; mov %rax,-64(%rbp)
    mov borrow_mode(%rip),%rax; mov %rax,-72(%rbp)
    mov hint_kind(%rip),%rax; mov %rax,-80(%rbp)
    mov hint_aux(%rip),%rax; mov %rax,-88(%rbp)
    mov callborrow_count(%rip),%rax; mov %rax,-96(%rbp)
    incq lv_defer_emit(%rip)
    mov -8(%rbp),%rbx
3:  cmp defer_count(%rip),%rbx; jae 4f
    lea defer_kinds(%rip),%rcx; cmpq $0,(%rcx,%rbx,8); jne 31f
    lea defer_thunk_done(%rip),%rcx; cmpq $0,(%rcx,%rbx,8); jne 31f
    movq $1,(%rcx,%rbx,8)
    lea s_pn_Ldeferthunk(%rip),%rsi; call emits
    lea defer_thunk_ids(%rip),%rcx; mov (%rcx,%rbx,8),%rax; call emitnum
    lea s_pn_thunk_pro(%rip),%rsi; call emits
    lea defer_starts(%rip),%rcx; mov (%rcx,%rbx,8),%rax; mov %rax,pos(%rip)
    movq $1,borrow_mode(%rip); movq $0,hint_kind(%rip)
    push %rbx; call parse_expr; pop %rbx
    mov -96(%rbp),%rcx
32: cmp callborrow_count(%rip),%rcx; jae 33f
    lea callborrows(%rip),%rax; mov (%rax,%rcx,8),%rax
    push %rcx; call varentry; pop %rcx
    lea callborrow_mut(%rip),%rdx; cmpq $0,(%rdx,%rcx,8); je 321f
    cmpq $0,56(%rax); jle 322f; decq 56(%rax)
322: jmp 323f
321: decq 48(%rax)
323: inc %rcx; jmp 32b
33: mov -96(%rbp),%rax; mov %rax,callborrow_count(%rip)
    lea s_pn_thunk_epi(%rip),%rsi; call emits
31: inc %rbx; jmp 3b
4:  decq lv_defer_emit(%rip)
    mov -24(%rbp),%rax; mov %rax,pos(%rip)
    mov -32(%rbp),%rax; mov %rax,expr_type(%rip)
    mov -40(%rbp),%rax; mov %rax,expr_aux(%rip)
    mov -48(%rbp),%rax; mov %rax,expr_target(%rip)
    mov -56(%rbp),%rax; mov %rax,expr_origin(%rip)
    mov -64(%rbp),%rax; mov %rax,expr_pending(%rip)
    mov -72(%rbp),%rax; mov %rax,borrow_mode(%rip)
    mov -80(%rbp),%rax; mov %rax,hint_kind(%rip)
    mov -88(%rbp),%rax; mov %rax,hint_aux(%rip)
    mov -16(%rbp),%rax; lea s_pn_Ldeferdone(%rip),%rsi; call emitlabel
    lea s_pn_colon_nl(%rip),%rsi; call emits
9:  pop %r12; pop %rbx; leave; ret
do_defer: # defer <call expr> ;
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    push %rbx; push %r12; push %r13
    call skip; mov pos(%rip),%rbx; mov %rbx,-8(%rbp)
    xor %r12,%r12; xor %r13,%r13
1:  cmp endp(%rip),%rbx; jae die; movzbq (%rbx),%rax
    cmp $34,%rax; jne 2f; inc %rbx
11: cmp endp(%rip),%rbx; jae die; movzbq (%rbx),%rax; inc %rbx
    cmp $92,%rax; jne 12f; inc %rbx; jmp 11b
12: cmp $34,%rax; jne 11b; jmp 1b
2:  cmp $40,%rax; jne 21f; inc %r12; mov $1,%r13; jmp 3f
21: cmp $41,%rax; jne 22f; dec %r12; jmp 3f
22: cmp $63,%rax; je die
    cmp $59,%rax; jne 3f; test %r12,%r12; jz 4f
3:  inc %rbx; jmp 1b
4:  test %r13,%r13; jz die
    cmpq $256,defer_count(%rip); jae die
    mov defer_count(%rip),%rcx; mov %rcx,-16(%rbp)
    lea defer_kinds(%rip),%rax; movq $0,(%rax,%rcx,8)
    lea defer_starts(%rip),%rax; mov -8(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea defer_ends(%rip),%rax; mov %rbx,(%rax,%rcx,8)
    incq defer_count(%rip)
    lea 1(%rbx),%rax; mov %rax,pos(%rip)
    cmpq $1,panic_used(%rip); jne 9f
    call demote_all_regs
    incq defer_thunk_ctr(%rip)
    lea defer_thunk_ids(%rip),%rcx; mov -16(%rbp),%rdx
    mov defer_thunk_ctr(%rip),%rax; mov %rax,(%rcx,%rdx,8)
    lea defer_thunk_done(%rip),%rcx; movq $0,(%rcx,%rdx,8)
    mov -16(%rbp),%rdi; xor %rsi,%rsi; mov defer_thunk_ctr(%rip),%rdx
    xor %rcx,%rcx; xor %r8,%r8; call emit_cleanup_push
9:  pop %r13; pop %r12; pop %rbx; leave; ret
parse_lt_decl: # '<' next and quote after: parse fn<'a: 'b, 'b> into lt_decl_*
    # -> rax 1 if whole <...> consumed, 0 if stopped at a type param
    # (mixed <'a, T>: pos at T, lt_decl_* filled, edges added)
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    push %rbx
    movq $0,lt_decl_count(%rip)
    mov $60,%rdi; call expectc
1:  cmpq $2,lt_decl_count(%rip); jae die_lifetime
    mov $39,%rdi; call expectc
    call peekident; test %rdx,%rdx; jz die_lifetime
    mov %rax,-8(%rbp); mov %rdx,-16(%rbp)
    mov lt_decl_count(%rip),%rcx
    lea lt_decl_ptrs(%rip),%rsi; mov %rax,(%rsi,%rcx,8)
    lea lt_decl_lens(%rip),%rsi; mov %rdx,(%rsi,%rcx,8)
    add %rdx,pos(%rip); incq lt_decl_count(%rip)
    mov $58,%rdi; call acceptc; test %rax,%rax; jz 2f
    mov $39,%rdi; call expectc
    call peekident; test %rdx,%rdx; jz die_lifetime
    mov %rdx,%rcx; mov %rax,%rdx
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi
    mov %rax,%rdx; add %rcx,pos(%rip)
    call s46_lt_add
2:  mov $44,%rdi; call acceptc; test %rax,%rax; jz 3f
    call peekc; cmp $39,%rax; je 1b
    xor %eax,%eax; pop %rbx; leave; ret
3:  mov $62,%rdi; call expectc
    mov $1,%rax; pop %rbx; leave; ret
lt_id_of_parsed: # parsed_lt_ptr/len -> rax 0 none, 1/2 declared, die if undeclared
    cmpq $0,parsed_lt_len(%rip); je 9f
    xor %rcx,%rcx
1:  cmp lt_decl_count(%rip),%rcx; jae die_lifetime
    lea lt_decl_lens(%rip),%rax; mov (%rax,%rcx,8),%rax
    cmp parsed_lt_len(%rip),%rax; jne 2f
    lea lt_decl_ptrs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi
    mov parsed_lt_ptr(%rip),%rdi; xor %rdx,%rdx
3:  cmp parsed_lt_len(%rip),%rdx; jae 8f
    mov (%rdi,%rdx),%al; cmp %al,(%rsi,%rdx); jne 2f
    inc %rdx; jmp 3b
8:  lea 1(%rcx),%rax; ret
2:  inc %rcx; jmp 1b
9:  xor %eax,%eax; ret
# s46_param_lt_outlives: rdi param idx, rsi ret lt id -> rax 1/0
s46_param_lt_outlives:
    lea param_lt_ids(%rip),%rcx; mov (%rcx,%rdi,8),%rax
    cmp %rsi,%rax; je 8f
    test %rax,%rax; jz 9f; test %rsi,%rsi; jz 9f
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    dec %rax; lea lt_decl_ptrs(%rip),%rcx; mov (%rcx,%rax,8),%rcx
    mov %rcx,-8(%rbp)
    lea lt_decl_lens(%rip),%rcx; mov (%rcx,%rax,8),%rcx
    mov %rcx,-16(%rbp)
    dec %rsi; lea lt_decl_ptrs(%rip),%rcx; mov (%rcx,%rsi,8),%rdx
    lea lt_decl_lens(%rip),%rcx; mov (%rcx,%rsi,8),%rcx
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi
    call s46_lt_outlives; leave; ret
8:  mov $1,%rax; ret
9:  xor %eax,%eax; ret
resolve_ret_ref: # fn_ret_type/param_types/param_lt_ids/param_count -> ret_ref_param
    # step46: &self elision, outlives matching (first match wins)
    movq $-1,ret_ref_param(%rip)
    mov parsed_lt_ptr(%rip),%rax; mov %rax,s46_ret_lt_ptr(%rip)
    mov parsed_lt_len(%rip),%rax; mov %rax,s46_ret_lt_len(%rip)
    mov fn_ret_type(%rip),%rax
    cmp $8,%rax; je 8f
    cmp $4,%rax; je 1f; cmp $5,%rax; je 1f
    cmp $11,%rax; je 1f; cmp $12,%rax; je 1f
    cmp $16,%rax; je 1f; cmp $17,%rax; je 1f
    cmp $21,%rax; je 1f; cmp $22,%rax; je 1f; cmp $26,%rax; je 1f; cmp $27,%rax; je 1f
    cmp $29,%rax; je 1f; cmp $30,%rax; je 1f
    cmp $31,%rax; je 1f; cmp $32,%rax; je 1f
    cmp $6,%rax; jne 99f
    mov $6,%rdi; mov fn_ret_aux(%rip),%rsi; call s46_holder
    test %rax,%rax; jz 99f; jmp 1f
8:  # &str return: no elision gate (fat ptr copy); an explicit lifetime
    # must be declared and match exactly one param lifetime.
    push %rbx; push %r12; push %r13
    call lt_id_of_parsed; mov %rax,%r13; test %rax,%rax; jz 82f
    xor %rbx,%rbx; xor %r12,%r12
81: cmp param_count(%rip),%rbx; jae 83f
    mov %rbx,%rdi; mov %r13,%rsi; push %rbx
    call s46_param_lt_outlives; pop %rbx
    test %rax,%rax; jz 84f
    test %r12,%r12; jnz 85f; mov %rbx,ret_ref_param(%rip)
85: inc %r12
84: inc %rbx; jmp 81b
83: cmp $1,%r12; jb die_lifetime
82: pop %r13; pop %r12; pop %rbx; ret
1:  push %rbx; push %r12; push %r13
    call lt_id_of_parsed; mov %rax,%r13
    test %rax,%rax; jnz 10f
    cmpq $1,s46_recv_kind(%rip); je 11f
    cmpq $2,s46_recv_kind(%rip); jne 10f
11: movq $0,ret_ref_param(%rip)
    pop %r13; pop %r12; pop %rbx; ret
10: xor %rbx,%rbx; xor %r12,%r12
2:  cmp param_count(%rip),%rbx; jae 3f
    lea param_types(%rip),%rax; mov (%rax,%rbx,8),%rax
    cmp $4,%rax; je 21f; cmp $5,%rax; je 21f
    cmp $11,%rax; je 21f; cmp $12,%rax; je 21f
    cmp $16,%rax; je 21f; cmp $17,%rax; je 21f
    cmp $21,%rax; je 21f; cmp $22,%rax; je 21f; cmp $26,%rax; je 21f; cmp $27,%rax; je 21f
    cmp $29,%rax; je 21f; cmp $30,%rax; je 21f
    cmp $31,%rax; je 21f; cmp $32,%rax; je 21f
    cmp $6,%rax; jne 22f
    lea param_auxs(%rip),%rax; mov (%rax,%rbx,8),%rsi; mov $6,%rdi
    call s46_holder; test %rax,%rax; jz 22f
21: test %r13,%r13; jnz 23f
    inc %r12; mov %rbx,ret_ref_param(%rip); jmp 22f
23: mov %rbx,%rdi; mov %r13,%rsi; push %rbx
    call s46_param_lt_outlives; pop %rbx
    test %rax,%rax; jz 22f
    test %r12,%r12; jnz 24f; mov %rbx,ret_ref_param(%rip)
24: inc %r12
22: inc %rbx; jmp 2b
3:  test %r13,%r13; jnz 31f
    cmp $1,%r12; jne die_lifetime; jmp 32f
31: cmp $1,%r12; jb die_lifetime
32: pop %r13; pop %r12; pop %rbx
99: ret
count_param_word: # rax param type -> param_words += 1 (2 for &str/dyn)
    incq param_words(%rip)
    cmp $8,%rax; je 2f; cmp $21,%rax; je 2f; cmp $22,%rax; je 2f
    cmp $23,%rax; je 2f; cmp $24,%rax; je 2f; cmp $25,%rax; jne 1f
2:  incq param_words(%rip)
1:  cmpq $6,param_words(%rip); ja die_type; ret

acc_proven: # rdi op -> rax 1 if trip-count bound proves accumulator add safe
    push %rbp; mov %rsp,%rbp; sub $96,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    cmp $43,%rdi; jne 90f
    cmpq $0,acc_first(%rip); je 90f
    cmpq $3,acc_term_flags(%rip); jne 90f
    cmpq $0,while_depth(%rip); je 90f
    cmpq $16,while_depth(%rip); ja 90f
    # trips product + pos inside every frame body
    movq $1,-8(%rbp); xor %rbx,%rbx
1:  cmp while_depth(%rip),%rbx; jae 2f
    lea frame_trip(%rip),%rax; mov (%rax,%rbx,8),%rcx; test %rcx,%rcx; jle 90f
    lea frame_body_start(%rip),%rax; mov (%rax,%rbx,8),%rax
    cmp pos(%rip),%rax; ja 90f
    lea frame_body_end(%rip),%rax; mov (%rax,%rbx,8),%rax
    cmp pos(%rip),%rax; jb 90f
    mov -8(%rbp),%rax; imul %rcx,%rax; jo 90f
    movabs $1099511627776,%rcx; cmp %rcx,%rax; ja 90f
    mov %rax,-8(%rbp); inc %rbx; jmp 1b
2:  # entry interval of x in outermost frame snapshot
    mov cur_assign_idx(%rip),%rcx; cmp $256,%rcx; jae 90f
    lea frame_rng(%rip),%rax
    mov 4096(%rax,%rcx,8),%rdx; cmp $3,%rdx; jne 90f
    mov (%rax,%rcx,8),%rdx; mov %rdx,-16(%rbp)
    mov 2048(%rax,%rcx,8),%rdx; mov %rdx,-24(%rbp)
    mov -16(%rbp),%rax; movabs $2305843009213693952,%rdx; call rng_cap_ok
    test %rax,%rax; jz 90f
    mov -24(%rbp),%rax; movabs $2305843009213693952,%rdx; call rng_cap_ok
    test %rax,%rax; jz 90f
    # prescan outermost body, target x
    mov cur_assign_idx(%rip),%rax; call varentry
    mov (%rax),%rcx; mov %rcx,scan_target_ptr(%rip); mov %rcx,-32(%rbp)
    mov 8(%rax),%rcx; mov %rcx,scan_target_len(%rip); mov %rcx,-40(%rbp)
    lea frame_body_start(%rip),%rax; mov (%rax),%rdi; call scan_body
    cmpq $0,scan_overflow(%rip); jne 90f
    cmpq $0,scan_has_call(%rip); jne 90f
    cmpq $0,scan_has_borrow(%rip); jne 90f
    cmpq $0,scan_has_arrwrite(%rip); jne 90f
    cmpq $0,scan_has_deref(%rip); jne 90f
    cmpq $0,scan_has_unsafe(%rip); jne 90f
    cmpq $0,scan_has_breakcont(%rip); jne 90f
    cmpq $1,scan_target_count(%rip); jne 90f
    cmpq $1,scan_target_acc(%rip); jne 90f
    # x not shadowed by let in outer body
    xor %rbx,%rbx
3:  cmp scan_let_count(%rip),%rbx; jae 4f
    lea scan_let_ptrs(%rip),%rax; mov (%rax,%rbx,8),%rsi
    lea scan_let_lens(%rip),%rax; mov (%rax,%rbx,8),%rdx
    mov -32(%rbp),%rcx; mov -40(%rbp),%r8; call scan_name_eq
    test %rax,%rax; jnz 90f; inc %rbx; jmp 3b
4:  # every assigned name: x, a frame cond var, or a let local
    xor %rbx,%rbx
41: cmp scan_assign_count(%rip),%rbx; jae 50f
    lea scan_assign_ptrs(%rip),%rax; mov (%rax,%rbx,8),%r12
    lea scan_assign_lens(%rip),%rax; mov (%rax,%rbx,8),%r13
    mov %r12,%rsi; mov %r13,%rdx; mov -32(%rbp),%rcx; mov -40(%rbp),%r8
    call scan_name_eq; test %rax,%rax; jnz 49f
    xor %r14,%r14
42: cmp while_depth(%rip),%r14; jae 43f
    lea frame_cond_idx(%rip),%rax; mov (%rax,%r14,8),%rax
    cmp $0,%rax; jl 421f; call varentry
    mov (%rax),%rcx; mov 8(%rax),%r8
    mov %r12,%rsi; mov %r13,%rdx; call scan_name_eq
    test %rax,%rax; jnz 49f
421: inc %r14; jmp 42b
43: xor %r14,%r14
44: cmp scan_let_count(%rip),%r14; jae 90f
    lea scan_let_ptrs(%rip),%rax; mov (%rax,%r14,8),%rcx
    lea scan_let_lens(%rip),%rax; mov (%rax,%r14,8),%r8
    mov %r12,%rsi; mov %r13,%rdx; call scan_name_eq
    test %rax,%rax; jnz 49f; inc %r14; jmp 44b
49: inc %rbx; jmp 41b
50: # bound: hi=entry_hi+max(0,term_hi)*trips lo=entry_lo+min(0,term_lo)*trips
    mov -24(%rbp),%r12; mov acc_term_hi(%rip),%rax; test %rax,%rax; jle 51f
    imul -8(%rbp),%rax; jo 90f; add %rax,%r12; jo 90f
51: mov -16(%rbp),%r13; mov acc_term_lo(%rip),%rax; test %rax,%rax; jge 52f
    imul -8(%rbp),%rax; jo 90f; add %rax,%r13; jo 90f
52: mov %r12,%rax; movabs $4611686018427387904,%rdx; call rng_cap_ok
    test %rax,%rax; jz 90f
    mov %r13,%rax; movabs $4611686018427387904,%rdx; call rng_cap_ok
    test %rax,%rax; jz 90f
    mov %r13,expr_lo(%rip); mov %r12,expr_hi(%rip); movq $3,expr_flags(%rip)
    mov $1,%rax; jmp 99f
90: xor %eax,%eax
99: pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx; leave; ret
# ---- interval analysis helpers ----
# expr interval in expr_lo/hi/flags; var interval rng_*; array elem elem_*
rng_kill_all:
    xor %rcx,%rcx
1:  cmp $128,%rcx; jae 9f
    lea rng_flags(%rip),%rax; movq $0,(%rax,%rcx,8)
    lea elem_flags(%rip),%rax; movq $0,(%rax,%rcx,8)
    inc %rcx; jmp 1b
9:  ret
rng_mark: # rax idx
    cmp $0,%rax; jl 9f; cmp $128,%rax; jae 9f
    lea rng_stamp(%rip),%rcx; mov assign_gen(%rip),%rdx; mov %rdx,(%rcx,%rax,8)
9:  ret
rng_kill_var: # rax idx
    cmp $0,%rax; jl 9f; cmp $128,%rax; jae 9f
    lea rng_flags(%rip),%rcx; movq $0,(%rcx,%rax,8)
9:  ret
rng_expr_from_var: # rax idx
    lea rng_lo(%rip),%rcx; mov (%rcx,%rax,8),%rcx; mov %rcx,expr_lo(%rip)
    lea rng_hi(%rip),%rcx; mov (%rcx,%rax,8),%rcx; mov %rcx,expr_hi(%rip)
    lea rng_flags(%rip),%rcx; mov (%rcx,%rax,8),%rcx; mov %rcx,expr_flags(%rip)
    ret
rng_expr_from_elem: # rax idx
    lea elem_lo(%rip),%rcx; mov (%rcx,%rax,8),%rcx; mov %rcx,expr_lo(%rip)
    lea elem_hi(%rip),%rcx; mov (%rcx,%rax,8),%rcx; mov %rcx,expr_hi(%rip)
    lea elem_flags(%rip),%rcx; mov (%rcx,%rax,8),%rcx; mov %rcx,expr_flags(%rip)
    ret
rng_set_var_expr: # rax idx: var interval = expr interval
    lea rng_lo(%rip),%rcx; mov expr_lo(%rip),%rdx; mov %rdx,(%rcx,%rax,8)
    lea rng_hi(%rip),%rcx; mov expr_hi(%rip),%rdx; mov %rdx,(%rcx,%rax,8)
    lea rng_flags(%rip),%rcx; mov expr_flags(%rip),%rdx; mov %rdx,(%rcx,%rax,8)
    ret
idx_of_i64_slot: # rax slot -> rax var idx or -1 (newest i64 var with slot)
    mov varcount(%rip),%rcx
1:  test %rcx,%rcx; jz 9f; dec %rcx
    push %rax; push %rcx; mov %rcx,%rax; call varentry
    cmpq $1,24(%rax); jne 2f
    mov 16(%rax),%rdx; cmp 8(%rsp),%rdx; je 3f
2:  pop %rcx; pop %rax; jmp 1b
3:  pop %rcx; pop %rax; mov %rcx,%rax; ret
9:  mov $-1,%rax; ret
hot_set_param_rng: # rdi idx, rsi lo, rdx hi, rcx flags; hot only, preserves rbx
    cmpq $0,hot_depth(%rip); je 9f
    cmp $0,%rdi; jl 9f; cmp $128,%rdi; jae 9f
    lea rng_lo(%rip),%rax; mov %rsi,(%rax,%rdi,8)
    lea rng_hi(%rip),%rax; mov %rdx,(%rax,%rdi,8)
    lea rng_flags(%rip),%rax; mov %rcx,(%rax,%rdi,8)
9:  ret
rng_join_elem: # rax idx: elem interval = join(elem, expr); unknown expr kills
    cmpq $3,expr_flags(%rip); jne 8f
    lea elem_flags(%rip),%rcx; cmpq $3,(%rcx,%rax,8); jne 1f
    lea elem_lo(%rip),%rcx; mov expr_lo(%rip),%rdx; cmp (%rcx,%rax,8),%rdx; jge 2f
    mov %rdx,(%rcx,%rax,8)
2:  lea elem_hi(%rip),%rcx; mov expr_hi(%rip),%rdx; cmp (%rcx,%rax,8),%rdx; jle 9f
    mov %rdx,(%rcx,%rax,8); ret
1:  lea elem_lo(%rip),%rcx; mov expr_lo(%rip),%rdx; mov %rdx,(%rcx,%rax,8)
    lea elem_hi(%rip),%rcx; mov expr_hi(%rip),%rdx; mov %rdx,(%rcx,%rax,8)
    lea elem_flags(%rip),%rcx; movq $3,(%rcx,%rax,8); ret
8:  lea elem_flags(%rip),%rcx; movq $0,(%rcx,%rax,8)
9:  ret
rng_cap_ok: # rax bound, rdx cap -> rax 1 if -cap<=bound<=cap
    cmp %rdx,%rax; jg 9f; neg %rdx; cmp %rdx,%rax; jl 9f
    mov $1,%rax; ret
9:  xor %eax,%eax; ret
# rng_combine: rdi op(43/45/42), rsi lhs_lo, rdx lhs_hi, rcx lhs_flags
# rhs = expr interval; result -> expr interval; rax 1 if proven no overflow
rng_combine:
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    mov expr_lo(%rip),%rax; mov %rax,-40(%rbp)
    mov expr_hi(%rip),%rax; mov %rax,-48(%rbp)
    mov expr_flags(%rip),%rax; mov %rax,-56(%rbp)
    movq $0,expr_flags(%rip)
    cmpq $42,-8(%rbp); je 50f
    # add/sub: cap 2^61 on every valid bound used
    movabs $2305843009213693952,%rdx
    testq $1,-32(%rbp); jz 11f; mov -16(%rbp),%rax; call rng_cap_ok; test %rax,%rax; jz 90f
11: testq $2,-32(%rbp); jz 12f; mov -24(%rbp),%rax; movabs $2305843009213693952,%rdx; call rng_cap_ok; test %rax,%rax; jz 90f
12: testq $1,-56(%rbp); jz 13f; mov -40(%rbp),%rax; movabs $2305843009213693952,%rdx; call rng_cap_ok; test %rax,%rax; jz 90f
13: testq $2,-56(%rbp); jz 14f; mov -48(%rbp),%rax; movabs $2305843009213693952,%rdx; call rng_cap_ok; test %rax,%rax; jz 90f
14: cmpq $43,-8(%rbp); jne 20f
    # add lo=l_lo+r_lo hi=l_hi+r_hi
    mov -32(%rbp),%rax; and -56(%rbp),%rax; and $1,%rax; jz 15f
    mov -16(%rbp),%rax; add -40(%rbp),%rax; mov %rax,expr_lo(%rip); orq $1,expr_flags(%rip)
15: mov -32(%rbp),%rax; and -56(%rbp),%rax; and $2,%rax; jz 90f
    mov -24(%rbp),%rax; add -48(%rbp),%rax; mov %rax,expr_hi(%rip); orq $2,expr_flags(%rip)
    jmp 90f
20: # sub lo=l_lo-r_hi hi=l_hi-r_lo
    testq $1,-32(%rbp); jz 21f; testq $2,-56(%rbp); jz 21f
    mov -16(%rbp),%rax; sub -48(%rbp),%rax; mov %rax,expr_lo(%rip); orq $1,expr_flags(%rip)
21: testq $2,-32(%rbp); jz 90f; testq $1,-56(%rbp); jz 90f
    mov -24(%rbp),%rax; sub -40(%rbp),%rax; mov %rax,expr_hi(%rip); orq $2,expr_flags(%rip)
    jmp 90f
50: # mul: all bounds valid, cap 2^31
    cmpq $3,-32(%rbp); jne 90f; cmpq $3,-56(%rbp); jne 90f
    mov -16(%rbp),%rax; mov $2147483648,%rdx; call rng_cap_ok; test %rax,%rax; jz 90f
    mov -24(%rbp),%rax; mov $2147483648,%rdx; call rng_cap_ok; test %rax,%rax; jz 90f
    mov -40(%rbp),%rax; mov $2147483648,%rdx; call rng_cap_ok; test %rax,%rax; jz 90f
    mov -48(%rbp),%rax; mov $2147483648,%rdx; call rng_cap_ok; test %rax,%rax; jz 90f
    mov -16(%rbp),%rax; imul -40(%rbp),%rax; mov %rax,expr_lo(%rip); mov %rax,expr_hi(%rip)
    mov -16(%rbp),%rax; imul -48(%rbp),%rax; call rng_minmax
    mov -24(%rbp),%rax; imul -40(%rbp),%rax; call rng_minmax
    mov -24(%rbp),%rax; imul -48(%rbp),%rax; call rng_minmax
    movq $3,expr_flags(%rip)
90: cmpq $3,expr_flags(%rip); sete %al; movzbq %al,%rax; leave; ret
rng_minmax: # rax candidate vs expr_lo/hi
    cmp expr_lo(%rip),%rax; jge 1f; mov %rax,expr_lo(%rip)
1:  cmp expr_hi(%rip),%rax; jle 9f; mov %rax,expr_hi(%rip)
9:  ret
emit_jo: # rax proven -> emit newline or jo line
    test %rax,%rax; jnz 1f; lea s_nl_jo(%rip),%rsi; jmp emits
1:  lea s_nl(%rip),%rsi; jmp emits
emit_comma_rax_jo: # rax proven
    test %rax,%rax; jnz 1f; lea s_comma_rax_jo(%rip),%rsi; jmp emits
1:  lea s_comma_rax(%rip),%rsi; jmp emits
var_is_i64_slot: # rax slot -> rax 1 if some var with slot is plain i64 not borrowed-reg
    push %rbx; mov %rax,%rbx; xor %rcx,%rcx
1:  cmp varcount(%rip),%rcx; jae 9f
    lea vars(%rip),%rsi; mov %rcx,%rax; shl $6,%rax; add %rax,%rsi
    cmp %rbx,16(%rsi); jne 8f
    cmpq $1,24(%rsi); jne 9f
    cmpq $0,48(%rsi); jne 9f; cmpq $0,56(%rsi); jne 9f
    mov $1,%rax; pop %rbx; ret
8:  inc %rcx; jmp 1b
9:  xor %eax,%eax; pop %rbx; ret
# register allocation: vars 1-4 in callee-saved rbx,r12,r13,r14; r15 = expr temp.
# stack vars slot>=5 at -(slot+1)*8(%rbp) (saved regs occupy -8..-40).
emit_var_operand: # rax=slot, or >=10000 field code 10000+slot*100+offwords
    cmp $10000,%rax; jb 2f
    sub $10000,%rax; xor %rdx,%rdx; mov $100,%rcx; div %rcx
    push %rax; mov %rdx,%rax; imul $8,%rax; call emitnum
    lea s_lparen(%rip),%rsi; call emits; pop %rax
    dec %rax; lea varregs(%rip),%rsi; mov (%rsi,%rax,8),%rsi; call emits
    lea s_rparen_only(%rip),%rsi; jmp emits
2:  cmp $5000,%rax; jb 21f; cmp $5007,%rax; ja 21f
    sub $4992,%rax; jmp emit_xmm_reg
21: cmp $6,%rax; ja 1f
    dec %rax; lea varregs(%rip),%rsi; mov (%rsi,%rax,8),%rsi; jmp emits
1:  push %rax; lea s_minus(%rip),%rsi; call emits; pop %rax
    inc %rax; imul $8,%rax; call emitnum; lea s_rbp(%rip),%rsi; jmp emits
emit_var_load: # rax=slot -> mov operand,%rax (shadow if borrowed reg var)
    cmp $5000,%rax; jb 2f; cmp $5007,%rax; ja 2f
    sub $4992,%rax; mov %rax,%rdi; jmp emit_movq_xmm_rax
2:  cmp $6,%rax; ja 1f
    mov %rax,%rcx; mov borrowed_bitmap(%rip),%rdx; bt %rcx,%rdx; jnc 1f
    push %rax; lea s_mov_minus(%rip),%rsi; call emits; pop %rax
    add $6,%rax; imul $8,%rax; call emitnum; lea s_rbp_rax(%rip),%rsi; jmp emits
1:  push %rax; lea s_mov(%rip),%rsi; call emits; pop %rax
    call emit_var_operand; lea s_comma_rax(%rip),%rsi; jmp emits
emit_var_store: # rax=slot -> mov %rax,operand (+shadow sync if borrowed)
    cmp $5000,%rax; jb 2f; cmp $5007,%rax; ja 2f
    sub $4992,%rax; mov %rax,%rdi; jmp emit_movq_rax_xmm
2:  push %rax; lea s_movstore2(%rip),%rsi; call emits; pop %rax
    push %rax; call emit_var_operand; lea s_nl(%rip),%rsi; call emits; pop %rax
    cmp $6,%rax; ja 1f
    mov %rax,%rcx; mov borrowed_bitmap(%rip),%rdx; bt %rcx,%rdx; jnc 1f
    push %rax; lea s_movstore2(%rip),%rsi; call emits; pop %rax
    add $6,%rax; imul $8,%rax; push %rax; lea s_minus(%rip),%rsi; call emits
    pop %rax; call emitnum; lea s_rbp_nl(%rip),%rsi; jmp emits
1:  ret
# ---- step40 float xmm helpers ----
emit_xmm_reg: # rax reg 0-15 -> "%xmmN" text
    push %rax; lea s_xmm(%rip),%rsi; call emits; pop %rax; jmp emitnum
emit_movq_xmm_rax: # rdi reg -> movq %xmmN,%rax
    push %rdi; lea s_movq(%rip),%rsi; call emits; pop %rax
    call emit_xmm_reg; lea s_comma_rax(%rip),%rsi; jmp emits
emit_movq_rax_xmm: # rdi reg -> movq %rax,%xmmN
    push %rdi; lea s_movq(%rip),%rsi; call emits
    lea s_rax_comma(%rip),%rsi; call emits; pop %rax
    call emit_xmm_reg; lea s_nl(%rip),%rsi; jmp emits
emit_movsd_rr: # rdi src reg, rsi dst reg (skip if same)
    cmp %rsi,%rdi; je 9f
    push %rsi; push %rdi; lea s_movsd(%rip),%rsi; call emits
    pop %rax; call emit_xmm_reg; lea s_comma(%rip),%rsi; call emits
    pop %rax; call emit_xmm_reg; lea s_nl(%rip),%rsi; jmp emits
9:  ret
emit_fop_rr: # rdi op char, rsi src reg, rdx dst reg
    push %rdx; push %rsi
    cmp $43,%rdi; je 1f; cmp $45,%rdi; je 2f; cmp $42,%rdi; je 3f
    lea s_divsd(%rip),%rsi; jmp 4f
1:  lea s_addsd(%rip),%rsi; jmp 4f
2:  lea s_subsd(%rip),%rsi; jmp 4f
3:  lea s_mulsd(%rip),%rsi
4:  call emits; pop %rax; call emit_xmm_reg
    lea s_comma(%rip),%rsi; call emits; pop %rax; call emit_xmm_reg
    lea s_nl(%rip),%rsi; jmp emits
falloc_scratch: # -> rax reg 0-7 or -1; marks mask
    xor %rcx,%rcx
1:  cmp $8,%rcx; jae 9f
    mov fscratch_mask(%rip),%rax; bt %rcx,%rax; jnc 2f
    inc %rcx; jmp 1b
2:  mov fscratch_mask(%rip),%rax; bts %rcx,%rax; mov %rax,fscratch_mask(%rip)
    mov %rcx,%rax; ret
9:  mov $-1,%rax; ret
ffree_scratch: # rdi reg (only 0-7)
    cmp $8,%rdi; jae 9f
    mov fscratch_mask(%rip),%rax; btr %rdi,%rax; mov %rax,fscratch_mask(%rip)
9:  ret
fdest_reg: # -> rax dest reg or -1
    mov fdest(%rip),%rax; dec %rax; ret
emit_fdest_from_rax: # if fdest and not done: movq %rax,dest; done=1
    cmpq $0,fdest(%rip); je 9f; cmpq $0,fdest_done(%rip); jne 9f
    call fdest_reg; mov %rax,%rdi; call emit_movq_rax_xmm
    movq $1,fdest_done(%rip)
9:  ret
emit_fdest_to_rax: # if fdest and done: movq dest,%rax
    cmpq $0,fdest(%rip); je 9f; cmpq $0,fdest_done(%rip); je 9f
    call fdest_reg; mov %rax,%rdi; jmp emit_movq_xmm_rax
9:  ret
fdest_finish_rax: # dest done -> rax; clear fdest, free scratch
    cmpq $0,fdest(%rip); je 9f
    call emit_fdest_to_rax
    call fdest_reg; mov %rax,%rdi; call ffree_scratch
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
9:  ret
fdest_begin_scratch: # allocate scratch dest if possible
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    call falloc_scratch; cmp $0,%rax; jl 9f
    inc %rax; mov %rax,fdest(%rip)
9:  ret
fdest_push_clear: # save outer dest, clear for non-float subexpr/call args
    mov fdest_depth(%rip),%rcx; cmp $64,%rcx; jae die
    lea fdest_stack(%rip),%rax; mov fdest(%rip),%rdx; mov %rdx,(%rax,%rcx,8)
    incq fdest_depth(%rip); movq $0,fdest(%rip); movq $0,fdest_done(%rip); ret
fdest_pop_restore: # restore outer dest; result in rax so done=0
    decq fdest_depth(%rip); mov fdest_depth(%rip),%rcx
    lea fdest_stack(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,fdest(%rip)
    movq $0,fdest_done(%rip); ret
emit_fop_mem_rsp: # rdi op, rsi dst reg: op (%rsp),%xmmDst
    push %rsi
    cmp $43,%rdi; je 1f; cmp $45,%rdi; je 2f; cmp $42,%rdi; je 3f
    lea s_divsd(%rip),%rsi; jmp 4f
1:  lea s_addsd(%rip),%rsi; jmp 4f
2:  lea s_subsd(%rip),%rsi; jmp 4f
3:  lea s_mulsd(%rip),%rsi
4:  call emits; lea s_rsp_mem_comma(%rip),%rsi; call emits
    pop %rax; call emit_xmm_reg; lea s_nl(%rip),%rsi; jmp emits
# emit_fcond_jump: rdi op rsi has_eq; ucomisd already emitted with operand
# order chosen by caller (</<= swapped). Jump to cond label when the
# branch direction requires it; NaN unordered handled exactly.
emit_fcond_jump:
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    cmpq $0,cond_positive(%rip); jne 50f
    # jump if false
    cmpq $61,-8(%rbp); je 20f; cmpq $33,-8(%rbp); je 21f
    cmpq $60,-8(%rbp); je 23f
    cmpq $0,-16(%rbp); jne 22f; lea s_jbe(%rip),%rsi; jmp 30f
22: lea s_jb(%rip),%rsi; jmp 30f
23: lea s_jp(%rip),%rsi; call emits; call emit_cond_label
    cmpq $0,-16(%rbp); jne 24f; lea s_jae(%rip),%rsi; jmp 30f
24: lea s_ja(%rip),%rsi; jmp 30f
20: lea s_jp(%rip),%rsi; call emits; call emit_cond_label
    lea s_jne(%rip),%rsi; jmp 30f
21: incq labelctr(%rip); mov labelctr(%rip),%rax; mov %rax,-24(%rbp)
    lea s_jp(%rip),%rsi; call emits; mov -24(%rbp),%rax
    lea s_Lfskip(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
    lea s_je(%rip),%rsi; call emits; call emit_cond_label
    mov -24(%rbp),%rax; lea s_Lfskip(%rip),%rsi; call emitlabel
    lea s_colon(%rip),%rsi; call emits; leave; ret
50: # jump if true
    cmpq $61,-8(%rbp); je 60f; cmpq $33,-8(%rbp); je 61f
    cmpq $60,-8(%rbp); je 63f
    cmpq $0,-16(%rbp); jne 62f; lea s_ja(%rip),%rsi; jmp 30f
62: lea s_jae(%rip),%rsi; jmp 30f
63: incq labelctr(%rip); mov labelctr(%rip),%rax; mov %rax,-24(%rbp)
    lea s_jp(%rip),%rsi; call emits; mov -24(%rbp),%rax
    lea s_Lfskip(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
    cmpq $0,-16(%rbp); jne 64f; lea s_jb(%rip),%rsi; jmp 65f
64: lea s_jbe(%rip),%rsi
65: call emits; call emit_cond_label
    mov -24(%rbp),%rax; lea s_Lfskip(%rip),%rsi; call emitlabel
    lea s_colon(%rip),%rsi; call emits; leave; ret
61: lea s_jp(%rip),%rsi; call emits; call emit_cond_label
    lea s_jne(%rip),%rsi; jmp 30f
60: incq labelctr(%rip); mov labelctr(%rip),%rax; mov %rax,-24(%rbp)
    lea s_jp(%rip),%rsi; call emits; mov -24(%rbp),%rax
    lea s_Lfskip(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
    lea s_je(%rip),%rsi; call emits; call emit_cond_label
    mov -24(%rbp),%rax; lea s_Lfskip(%rip),%rsi; call emitlabel
    lea s_colon(%rip),%rsi; call emits; leave; ret
30: call emits; call emit_cond_label; leave; ret
emit_cond_label:
    mov cond_label(%rip),%rax; mov cond_prefix(%rip),%rsi; call emitlabel
    lea s_nl(%rip),%rsi; jmp emits
emit_xmm_spill: # caller-save xmm8..8+xmmcount-1 around a user call
    cmpq $0,xmmcount(%rip); je 9f
    push %rbx; lea s_sub_rsp(%rip),%rsi; call emits
    mov $64,%rax; call emitnum; lea s_rsp_nl2(%rip),%rsi; call emits
    xor %rbx,%rbx
1:  cmp xmmcount(%rip),%rbx; jae 8f
    lea s_movsd(%rip),%rsi; call emits
    lea 8(%rbx),%rax; call emit_xmm_reg; lea s_comma(%rip),%rsi; call emits
    test %rbx,%rbx; jz 2f; mov %rbx,%rax; imul $8,%rax; call emitnum
2:  lea s_rsp_mem_nl(%rip),%rsi; call emits; inc %rbx; jmp 1b
8:  pop %rbx
9:  ret
emit_xmm_restore:
    cmpq $0,xmmcount(%rip); je 9f
    push %rbx; xor %rbx,%rbx
1:  cmp xmmcount(%rip),%rbx; jae 8f
    lea s_movsd(%rip),%rsi; call emits
    test %rbx,%rbx; jz 2f; mov %rbx,%rax; imul $8,%rax; call emitnum
2:  lea s_rsp_mem_comma(%rip),%rsi; call emits
    lea 8(%rbx),%rax; call emit_xmm_reg; lea s_nl(%rip),%rsi; call emits
    inc %rbx; jmp 1b
8:  lea s_add_rsp(%rip),%rsi; call emits
    mov $64,%rax; call emitnum; lea s_rsp_nl2(%rip),%rsi; call emits
    pop %rbx
9:  ret
fborrow_has: # rax ptr rdx len -> rax 1/0
    push %rbx; push %r12; push %r13
    mov %rax,%r12; mov %rdx,%r13; xor %rbx,%rbx
1:  cmp fborrow_count(%rip),%rbx; jae 9f
    lea fborrow_lens(%rip),%rax; cmp %r13,(%rax,%rbx,8); jne 8f
    lea fborrow_ptrs(%rip),%rax; mov (%rax,%rbx,8),%rsi; xor %rcx,%rcx
2:  cmp %r13,%rcx; jae 7f
    mov (%r12,%rcx),%al; cmp %al,(%rsi,%rcx); jne 8f
    inc %rcx; jmp 2b
7:  mov $1,%rax; jmp 10f
8:  inc %rbx; jmp 1b
9:  xor %eax,%eax
10: pop %r13; pop %r12; pop %rbx; ret
fborrow_add: # rdi ptr rsi len
    cmpq $64,fborrow_count(%rip); jae 9f
    mov fborrow_count(%rip),%rcx
    lea fborrow_ptrs(%rip),%rax; mov %rdi,(%rax,%rcx,8)
    lea fborrow_lens(%rip),%rax; mov %rsi,(%rax,%rcx,8)
    incq fborrow_count(%rip); ret
9:  movq $1,fborrow_overflow(%rip); ret
fborrow_scan_range:
    # step46: also collect names borrowed inside loop bodies (s46_lb_*)
    # for pre-demotion; brace stack local at -576(%rbp), 64 deep.
    push %rbp; mov %rsp,%rbp; sub $576,%rsp
    push %rbx; push %r12; push %r13; push %r14
    mov %rdi,%rbx; mov %rsi,%r12
    movq $0,-24(%rbp); movq $0,-32(%rbp); movq $0,-40(%rbp)
1:  cmp %r12,%rbx; jae 99f; movzbq (%rbx),%rcx
    cmp $34,%rcx; jne 2f; inc %rbx
11: cmp %r12,%rbx; jae 99f; movzbq (%rbx),%rcx; inc %rbx
    cmp $92,%rcx; jne 12f; inc %rbx; jmp 11b
12: cmp $34,%rcx; jne 11b; jmp 1b
2:  cmp $47,%rcx; jne 25f; lea 1(%rbx),%rax; cmp %r12,%rax; jae 25f
    cmpb $47,1(%rbx); jne 25f
21: cmp %r12,%rbx; jae 99f; cmpb $10,(%rbx); je 1b; inc %rbx; jmp 21b
25: cmp $123,%rcx; jne 26f
    cmpq $64,-24(%rbp); jae 251f
    lea -576(%rbp),%rax; mov -24(%rbp),%rdx
    mov -40(%rbp),%rcx; mov %rcx,(%rax,%rdx,8)
    cmpq $0,-40(%rbp); je 251f; incq -32(%rbp)
251: incq -24(%rbp); movq $0,-40(%rbp); inc %rbx; jmp 1b
26: cmp $125,%rcx; jne 3f
    cmpq $0,-24(%rbp); je 261f
    decq -24(%rbp)
    cmpq $64,-24(%rbp); jae 261f
    lea -576(%rbp),%rax; mov -24(%rbp),%rdx
    cmpq $0,(%rax,%rdx,8); je 261f; decq -32(%rbp)
261: inc %rbx; jmp 1b
3:  cmp $38,%rcx; jne 4f
    inc %rbx; call fbs_skipws
    call fbs_ident; test %rdx,%rdx; jz 1b
    mov %rax,-8(%rbp); mov %rdx,-16(%rbp)
    call kwid; cmp $9,%rax; jne 31f
    call fbs_skipws; call fbs_ident; test %rdx,%rdx; jz 1b
    mov %rax,-8(%rbp); mov %rdx,-16(%rbp)
31: mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call fborrow_add
    cmpq $0,-32(%rbp); je 1b
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call s46_lb_add; jmp 1b
4:  mov %cl,%r8b; call isident; jnc 5f
    call fbs_ident; test %rdx,%rdx; jz 1b
    mov %rax,-8(%rbp); mov %rdx,-16(%rbp)
    call kwid; cmp $6,%rax; jne 41f; movq $1,-40(%rbp); jmp 1b
41: cmp %r12,%rbx; jae 1b; cmpb $46,(%rbx); jne 1b
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call fborrow_add; jmp 1b
5:  inc %rbx; jmp 1b
99: pop %r14; pop %r13; pop %r12; pop %rbx; leave; ret
fbs_skipws: # rbx cursor, r12 end; clobbers rax
1:  cmp %r12,%rbx; jae 9f; movzbq (%rbx),%rax
    cmp $32,%rax; je 2f; cmp $9,%rax; je 2f
    cmp $10,%rax; je 2f; cmp $13,%rax; jne 9f
2:  inc %rbx; jmp 1b
9:  ret
fbs_ident: # rbx cursor -> rax ptr rdx len, advances rbx; 0 len if none
    cmp %r12,%rbx; jae 9f; movzbq (%rbx),%rcx; mov %cl,%r8b
    call isident; jnc 9f
    mov %rbx,%rax; xor %rdx,%rdx
1:  cmp %r12,%rbx; jae 2f; movzbq (%rbx),%rcx; mov %cl,%r8b
    push %rax; push %rdx; call isident; pop %rdx; pop %rax; jnc 2f
    inc %rbx; inc %rdx; jmp 1b
2:  ret
9:  xor %eax,%eax; xor %rdx,%rdx; ret
# fborrow_scan_fn: scan from pos (at '(') to matching body close / decl ;
fborrow_scan_fn:
    push %rbx; push %r12; push %r13; push %r14
    mov pos(%rip),%rbx; xor %r12,%r12; xor %r13,%r13
1:  cmp endp(%rip),%rbx; jae 9f; movzbq (%rbx),%rcx
    test %r13,%r13; jnz 5f
    cmp $34,%rcx; jne 2f; mov $1,%r13; inc %rbx; jmp 1b
2:  cmp $47,%rcx; jne 3f; cmpb $47,1(%rbx); jne 3f
21: cmp endp(%rip),%rbx; jae 9f; cmpb $10,(%rbx); je 1b; inc %rbx; jmp 21b
3:  cmp $123,%rcx; jne 31f; inc %r12; inc %rbx; jmp 1b
31: cmp $125,%rcx; jne 32f; dec %r12; inc %rbx
    test %r12,%r12; jnz 1b; jmp 9f
32: cmp $59,%rcx; jne 33f; test %r12,%r12; jnz 33f; inc %rbx; jmp 9f
33: inc %rbx; jmp 1b
5:  cmp $92,%rcx; jne 51f; add $2,%rbx; jmp 1b
51: cmp $34,%rcx; jne 52f; xor %r13,%r13
52: inc %rbx; jmp 1b
9:  mov pos(%rip),%rdi; mov %rbx,%rsi
    pop %r14; pop %r13; pop %r12; pop %rbx
    jmp fborrow_scan_range

# fassign_safe: rdi name ptr rsi len; pos at RHS. Destination-directed
# assignment into the target xmm reg is only safe when the target is the
# first token and occurs exactly once (later reads would see the
# partially-updated target, e.g. v = 0.0 - v). Otherwise use scratch.
# peek_f64_xmm_var: rdi mode (0 add-RHS,1 mul-RHS,2 cmp-LHS,3 cmp-RHS);
# pos at expr start. If expr is exactly an xmm-resident f64 var in this
# context, rax=xmm reg, fpeek_len/idx set, pos unchanged; else rax=-1.
peek_f64_xmm_var:
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov %rdi,-8(%rbp)
    call peekident; test %rdx,%rdx; jz 90f
    mov %rax,-16(%rbp); mov %rdx,-24(%rbp)
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    test %rax,%rax; jnz 90f
    mov %rcx,%rax; call findvaridx; cmp $0,%rax; jl 90f
    mov %rax,-32(%rbp); call varentry
    cmpq $28,24(%rax); jne 90f
    mov 16(%rax),%rax; cmp $5000,%rax; jb 90f; cmp $5007,%rax; ja 90f
    sub $4992,%rax; mov %rax,-40(%rbp)
    mov -16(%rbp),%rax; add -24(%rbp),%rax
1:  cmp endp(%rip),%rax; jae 2f; movzbq (%rax),%rcx
    cmp $32,%rcx; je 11f; cmp $9,%rcx; je 11f
    cmp $10,%rcx; je 11f; cmp $13,%rcx; jne 2f
11: inc %rax; jmp 1b
2:  cmp endp(%rip),%rax; jae 90f; movzbq (%rax),%rcx
    cmp $46,%rcx; je 90f; cmp $40,%rcx; je 90f; cmp $91,%rcx; je 90f
    cmpq $2,-8(%rbp); je 22f
    cmpq $0,-8(%rbp); jne 21f
    cmp $42,%rcx; je 90f; cmp $47,%rcx; je 90f; cmp $37,%rcx; je 90f
21: cmpq $3,-8(%rbp); jne 23f
    cmp $43,%rcx; je 90f; cmp $45,%rcx; je 90f
    cmp $42,%rcx; je 90f; cmp $47,%rcx; je 90f; cmp $37,%rcx; je 90f
23: mov -24(%rbp),%rax; mov %rax,fpeek_len(%rip)
    mov -32(%rbp),%rax; mov %rax,fpeek_idx(%rip)
    mov -40(%rbp),%rax; leave; ret
22: cmp $60,%rcx; je 23b; cmp $62,%rcx; je 23b
    cmp $61,%rcx; jne 221f; cmpb $61,1(%rax); je 23b; jmp 90f
221: cmp $33,%rcx; jne 90f; cmpb $61,1(%rax); je 23b; jmp 90f
90: mov $-1,%rax; leave; ret
fassign_safe:
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,%r12; mov %rsi,%r13; mov pos(%rip),%rbx
    xor %r14,%r14; xor %r15,%r15
1:  cmp endp(%rip),%rbx; jae 90f; movzbq (%rbx),%rcx
    cmp $32,%rcx; je 11f; cmp $9,%rcx; je 11f
    cmp $10,%rcx; je 11f; cmp $13,%rcx; jne 12f
11: inc %rbx; jmp 1b
12: cmp $47,%rcx; jne 13f; lea 1(%rbx),%rax; cmp endp(%rip),%rax; jae 13f
    cmpb $47,1(%rbx); jne 13f
121: cmp endp(%rip),%rbx; jae 90f; cmpb $10,(%rbx); je 1b; inc %rbx; jmp 121b
13: cmp $34,%rcx; jne 14f; inc %rbx
131: cmp endp(%rip),%rbx; jae 90f; movzbq (%rbx),%rcx; inc %rbx
    cmp $92,%rcx; jne 132f; inc %rbx; jmp 131b
132: cmp $34,%rcx; jne 131b
    test %r15,%r15; jz 90f; jmp 1b
14: cmp $59,%rcx; je 80f
    cmp $123,%rcx; je 90f
    mov %cl,%r8b; call isident; jnc 15f
    mov %rbx,%rax; xor %rdx,%rdx
141: cmp endp(%rip),%rbx; jae 142f; movzbq (%rbx),%rcx; mov %cl,%r8b
    push %rax; push %rdx; call isident; pop %rdx; pop %rax; jnc 142f
    inc %rbx; inc %rdx; jmp 141b
142: cmp %r13,%rdx; jne 143f; xor %rcx,%rcx
144: cmp %rdx,%rcx; jae 145f; mov (%rax,%rcx),%dil; cmp %dil,(%r12,%rcx); jne 143f
    inc %rcx; jmp 144b
145: inc %r14
143: test %r15,%r15; jnz 1b; mov $1,%r15
    cmp $1,%r14; jne 90f; jmp 1b
15: test %r15,%r15; jz 90f; inc %rbx; jmp 1b
80: cmp $1,%r14; jne 90f; mov $1,%rax; jmp 99f
90: xor %eax,%eax
99: pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx; ret
# ---- step46 slice B helpers: tuple/slice/char/f32/ints/SIMD ----
# kinds: 38 i8 39 i16 40 i32 41 u8 42 u16 43 u32 44 u64 45 usize
#        46 isize 47 char 48 f32. Tuple/slice/SIMD are synthetic
# struct decls (296=3, cat at 464: 1 tuple 2 &[T] 3 &mut [T]
# 4 i64x4 5 f64x2; slice elem kind/aux at 472/480).
s46_is_int: # rax kind -> rax 1/0
    cmp $38,%rax; jb 9f; cmp $46,%rax; ja 9f; mov $1,%rax; ret
9:  xor %eax,%eax; ret
s46_is_scalar: # rax kind -> rax 1/0
    cmp $38,%rax; jb 9f; cmp $48,%rax; ja 9f; mov $1,%rax; ret
9:  xor %eax,%eax; ret
s46_cat: # rdi kind rsi aux -> rax cat or 0
    cmp $6,%rdi; jne 9f
    mov %rsi,%rax; call struct_entry
    cmpq $3,296(%rax); jne 9f; mov 464(%rax),%rax; ret
9:  xor %eax,%eax; ret
s46_holder: # rdi kind rsi aux -> rax 0 none 1 shared 2 mut (slice)
    call s46_cat; cmp $2,%rax; je 1f; cmp $3,%rax; je 2f
    xor %eax,%eax; ret
1:  mov $1,%rax; ret
2:  mov $2,%rax; ret
s46_lit_ok: # rdi kind rsi val -> rax 1/0
    cmp $44,%rdi; je 44f; cmp $45,%rdi; je 44f
    lea s46_lo_tab(%rip),%rax; mov %rdi,%rcx; sub $38,%rcx
    cmp (%rax,%rcx,8),%rsi; jl 9f
    lea s46_hi_tab(%rip),%rax; cmp (%rax,%rcx,8),%rsi; jg 9f
    cmp $47,%rdi; jne 8f
    cmp $55296,%rsi; jb 8f; cmp $57343,%rsi; jbe 9f
8:  mov $1,%rax; ret
44: test %rsi,%rsi; js 9f; mov $1,%rax; ret
9:  xor %eax,%eax; ret
s46_emit_range: # rdi kind; emitted value in %rax, trap if out of range
    cmp $44,%rdi; je 9f; cmp $45,%rdi; je 9f
    cmp $46,%rdi; je 9f; cmp $48,%rdi; je 9f
    push %rdi; lea s46s_movabs_rcx(%rip),%rsi; call emits
    pop %rdi; push %rdi
    lea s46_hi_tab(%rip),%rax; mov %rdi,%rcx; sub $38,%rcx
    mov (%rax,%rcx,8),%rax; call emitnum
    lea s46s_range_cmp(%rip),%rsi; call emits; pop %rdi
    cmp $47,%rdi; jne 9f
    lea s46s_char_surr(%rip),%rsi; call emits
9:  ret
s46_emit_trunc: # rdi kind; emitted %rax -> canonical value of kind
    cmp $38,%rdi; je 38f; cmp $39,%rdi; je 39f; cmp $40,%rdi; je 40f
    cmp $41,%rdi; je 41f; cmp $42,%rdi; je 42f; cmp $43,%rdi; je 43f
    cmp $47,%rdi; je s46_emit_range
    cmp $48,%rdi; je 48f; ret
38: lea s46s_tr38(%rip),%rsi; jmp emits
39: lea s46s_tr39(%rip),%rsi; jmp emits
40: lea s46s_tr40(%rip),%rsi; jmp emits
41: lea s46s_tr41(%rip),%rsi; jmp emits
42: lea s46s_tr42(%rip),%rsi; jmp emits
43: lea s46s_tr43(%rip),%rsi; jmp emits
48: lea s46s_tr48(%rip),%rsi; jmp emits
s46_rhs_ok: # rdi ltype; expr_type/s46_lit describe RHS in %rax
    cmp expr_type(%rip),%rdi; je 9f
    cmpq $1,expr_type(%rip); jne 1f
    cmpq $1,s46_lit(%rip); jne die_type
    mov s46_litval(%rip),%rsi; call s46_lit_ok
    test %rax,%rax; jz die_type; ret
1:  cmp $48,%rdi; jne die_type
    cmpq $28,expr_type(%rip); jne die_type
    cmpq $2,s46_lit(%rip); jne die_type
    mov $48,%rdi; call s46_emit_trunc
    movq $48,expr_type(%rip)
9:  ret
s46_synth: # globals s46_syn_* -> rax decl idx (dedup/create)
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx; push %r12
    xor %rbx,%rbx
1:  cmp structcount(%rip),%rbx; jae 2f
    mov %rbx,%rax; call struct_entry; mov %rax,-8(%rbp)
    cmpq $3,296(%rax); jne 19f
    mov s46_syn_cat(%rip),%rcx; cmp %rcx,464(%rax); jne 19f
    mov s46_syn_n(%rip),%rcx; cmp %rcx,16(%rax); jne 19f
    mov s46_syn_ek(%rip),%rcx; cmp %rcx,472(%rax); jne 19f
    mov s46_syn_ea(%rip),%rcx; cmp %rcx,480(%rax); jne 19f
    xor %r12,%r12
11: cmp s46_syn_n(%rip),%r12; jae 12f
    mov -8(%rbp),%rax; lea 24(%rax),%rcx; mov %r12,%rdx; shl $5,%rdx; add %rdx,%rcx
    lea s46_syn_t(%rip),%rdx; mov (%rdx,%r12,8),%rdx; cmp %rdx,16(%rcx); jne 19f
    lea s46_syn_a(%rip),%rdx; mov (%rdx,%r12,8),%rdx; cmp %rdx,24(%rcx); jne 19f
    inc %r12; jmp 11b
12: mov %rbx,%rax; jmp 99f
19: inc %rbx; jmp 1b
2:  mov structcount(%rip),%rbx; cmp $128,%rbx; jae die
    incq structcount(%rip)
    mov %rbx,%rax; call struct_entry; mov %rax,-8(%rbp)
    mov %rax,%rdi; xor %eax,%eax; mov $64,%rcx; cld; rep stosq
    mov -8(%rbp),%rax
    mov s46_syn_n(%rip),%rcx; mov %rcx,16(%rax)
    movq $-1,288(%rax); movq $3,296(%rax)
    mov s46_syn_cat(%rip),%rcx; mov %rcx,464(%rax)
    mov s46_syn_ek(%rip),%rcx; mov %rcx,472(%rax)
    mov s46_syn_ea(%rip),%rcx; mov %rcx,480(%rax)
    xor %r12,%r12
21: cmp s46_syn_n(%rip),%r12; jae 22f
    mov -8(%rbp),%rax; lea 24(%rax),%rcx; mov %r12,%rdx; shl $5,%rdx; add %rdx,%rcx
    lea s46_syn_t(%rip),%rdx; mov (%rdx,%r12,8),%rdx; mov %rdx,16(%rcx)
    lea s46_syn_a(%rip),%rdx; mov (%rdx,%r12,8),%rdx; mov %rdx,24(%rcx)
    inc %r12; jmp 21b
22: xor %rdi,%rdi; mov %rbx,%rsi; call compute_decl_size
    mov %rbx,%rax
99: pop %r12; pop %rbx; leave; ret
s46_emit_arith: # rdi kind rsi op; emitted lhs %rax rhs %rcx -> %rax
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    cmp $48,%rdi; je 48f
    cmp $47,%rdi; je die_type
    cmpq $43,-16(%rbp); je 43f; cmpq $45,-16(%rbp); je 45f
    cmpq $42,-16(%rbp); je 42f
    # div/mod
    lea s46s_test_rcx(%rip),%rsi; call emits
    cmpq $44,-8(%rbp); je 471f; cmpq $45,-8(%rbp); je 471f
    lea s46s_sdiv_pre(%rip),%rsi; call emits
    cmpq $47,-16(%rbp); je 472f
    lea s46s_idiv_mod(%rip),%rsi; call emits; jmp 473f
472: lea s46s_idiv(%rip),%rsi; call emits
473: mov -8(%rbp),%rdi; call s46_emit_range; leave; ret
471: lea s46s_udiv_pre(%rip),%rsi; call emits
    cmpq $47,-16(%rbp); je 474f
    lea s46s_udiv_mod(%rip),%rsi; call emits; leave; ret
474: lea s46s_udiv(%rip),%rsi; call emits; leave; ret
43: lea s46s_add(%rip),%rsi; call emits; jmp 49f
45: lea s46s_sub(%rip),%rsi; call emits; jmp 49f
42: cmpq $44,-8(%rbp); je 421f; cmpq $45,-8(%rbp); je 421f
    lea s46s_imul(%rip),%rsi; call emits; jmp 49f
421: lea s46s_umul(%rip),%rsi; call emits; leave; ret
49: cmpq $44,-8(%rbp); je 491f; cmpq $45,-8(%rbp); je 491f
    cmpq $46,-8(%rbp); je 492f
    mov -8(%rbp),%rdi; call s46_emit_range; leave; ret
491: lea s46s_jc(%rip),%rsi; call emits; leave; ret
492: lea s46s_jo(%rip),%rsi; call emits; leave; ret
48: cmpq $37,-16(%rbp); je die_type
    lea s46s_f32_pre(%rip),%rsi; call emits
    cmpq $43,-16(%rbp); je 481f; cmpq $45,-16(%rbp); je 482f
    cmpq $42,-16(%rbp); je 483f
    lea s46s_divss(%rip),%rsi; jmp 484f
481: lea s46s_addss(%rip),%rsi; jmp 484f
482: lea s46s_subss(%rip),%rsi; jmp 484f
483: lea s46s_mulss(%rip),%rsi
484: call emits; lea s46s_f32_post(%rip),%rsi; call emits
    leave; ret
s46_emit_cmp: # rdi kind rsi code 0eq 1ne 2lt 3le 4gt 5ge; lhs %rax rhs %rcx
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    cmp $48,%rdi; je 48f
    lea s46s_cmp(%rip),%rsi; call emits
    cmpq $0,-16(%rbp); je 0f; cmpq $1,-16(%rbp); je 1f
    cmpq $44,-8(%rbp); je 44f; cmpq $45,-8(%rbp); je 44f
    cmpq $2,-16(%rbp); je 2f; cmpq $3,-16(%rbp); je 3f
    cmpq $4,-16(%rbp); je 4f
    lea s46s_setge(%rip),%rsi; jmp 9f
0:  lea s46s_sete(%rip),%rsi; jmp 9f
1:  lea s46s_setne(%rip),%rsi; jmp 9f
2:  lea s46s_setl(%rip),%rsi; jmp 9f
3:  lea s46s_setle(%rip),%rsi; jmp 9f
4:  lea s46s_setg(%rip),%rsi; jmp 9f
44: cmpq $2,-16(%rbp); je 442f; cmpq $3,-16(%rbp); je 443f
    cmpq $4,-16(%rbp); je 444f
    lea s46s_setae(%rip),%rsi; jmp 9f
442: lea s46s_setb(%rip),%rsi; jmp 9f
443: lea s46s_setbe(%rip),%rsi; jmp 9f
444: lea s46s_seta(%rip),%rsi; jmp 9f
48: lea s46s_f32_cmp_pre(%rip),%rsi; call emits
    cmpq $0,-16(%rbp); je 480f; cmpq $1,-16(%rbp); je 481f
    cmpq $2,-16(%rbp); je 482f; cmpq $3,-16(%rbp); je 483f
    cmpq $4,-16(%rbp); je 484f
    lea s46s_setae(%rip),%rsi; jmp 9f
480: lea s46s_f32_eq(%rip),%rsi; jmp 9f
481: lea s46s_f32_ne(%rip),%rsi; jmp 9f
482: lea s46s_f32_lt(%rip),%rsi; jmp 9f
483: lea s46s_f32_le(%rip),%rsi; jmp 9f
484: lea s46s_seta(%rip),%rsi
9:  call emits; lea s46s_movzb(%rip),%rsi; call emits
    leave; ret
s46_emit_simd: # rdi cat rsi op; lhs ptr %rax rhs ptr %rcx -> %rax temp ptr
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    cmpq $4,-8(%rbp); je 4f
    cmpq $37,-16(%rbp); je die_type
    mov $2,%rdi; call alloc_temp; mov %rax,-24(%rbp)
    lea s46s_push_rax(%rip),%rsi; call emits
    lea s46s_lea_slot_pre(%rip),%rsi; call emits
    mov -24(%rbp),%rax; inc %rax; call emit_slot_stack
    lea s46s_comma_rdx(%rip),%rsi; call emits
    lea s46s_pop_rax(%rip),%rsi; call emits
    lea s46s_movdqu_rax(%rip),%rsi; call emits
    lea s46s_movdqu_rcx1(%rip),%rsi; call emits
    cmpq $43,-16(%rbp); je 51f; cmpq $45,-16(%rbp); je 52f
    cmpq $42,-16(%rbp); je 53f
    lea s46s_divpd(%rip),%rsi; jmp 54f
51: lea s46s_addpd(%rip),%rsi; jmp 54f
52: lea s46s_subpd(%rip),%rsi; jmp 54f
53: lea s46s_mulpd(%rip),%rsi
54: call emits
    lea s46s_movdqu_store(%rip),%rsi; call emits
    mov -24(%rbp),%rax; inc %rax; call emit_lea_slot
    pop %rbx; leave; ret
4:  cmpq $47,-16(%rbp); je die_type; cmpq $37,-16(%rbp); je die_type
    mov $4,%rdi; call alloc_temp; mov %rax,-24(%rbp)
    lea s46s_push_rax(%rip),%rsi; call emits
    lea s46s_lea_slot_pre(%rip),%rsi; call emits
    mov -24(%rbp),%rax; add $3,%rax; call emit_slot_stack
    lea s46s_comma_rdx(%rip),%rsi; call emits
    lea s46s_pop_rax(%rip),%rsi; call emits
    cmpq $42,-16(%rbp); je 42f
    lea s46s_movdqu_rax(%rip),%rsi; call emits
    lea s46s_movdqu_rcx1(%rip),%rsi; call emits
    cmpq $43,-16(%rbp); je 41f
    lea s46s_psubq(%rip),%rsi; jmp 411f
41: lea s46s_paddq(%rip),%rsi
411: call emits
    lea s46s_movdqu_store(%rip),%rsi; call emits
    lea s46s_movdqu_rax16(%rip),%rsi; call emits
    lea s46s_movdqu_rcx1_16(%rip),%rsi; call emits
    cmpq $43,-16(%rbp); je 412f
    lea s46s_psubq(%rip),%rsi; jmp 413f
412: lea s46s_paddq(%rip),%rsi
413: call emits
    lea s46s_movdqu_store16(%rip),%rsi; call emits
    jmp 49f
42: xor %rbx,%rbx
421: cmp $4,%rbx; jae 49f
    lea s46s_mov_off_rax_r8(%rip),%rsi; call emits
    mov %rbx,%rax; imul $8,%rax; call emitnum
    lea s46s_rax_r8_end(%rip),%rsi; call emits
    lea s46s_imul_off_rcx_r8(%rip),%rsi; call emits
    mov %rbx,%rax; imul $8,%rax; call emitnum
    lea s46s_rcx_r8_jo(%rip),%rsi; call emits
    lea s46s_mov_r8_off_rdx(%rip),%rsi; call emits
    mov %rbx,%rax; imul $8,%rax; call emitnum
    lea s46s_rdx_end(%rip),%rsi; call emits
    inc %rbx; jmp 421b
49: mov -24(%rbp),%rax; add $3,%rax; call emit_lea_slot
    pop %rbx; leave; ret
s46_utf8: # rdi ptr rsi end -> rax cp rdx len rcx ok(1/0)
    cmp %rsi,%rdi; jae 9f
    movzbq (%rdi),%rax; cmp $128,%rax; jae 1f
    mov $1,%rdx; mov $1,%rcx; ret
1:  cmp $194,%rax; jb 9f; cmp $224,%rax; jb 2f
    cmp $240,%rax; jb 3f; cmp $245,%rax; jae 9f
    lea 4(%rdi),%rcx; cmp %rsi,%rcx; ja 9f
    movzbq 1(%rdi),%rcx; mov %rcx,%rdx; and $192,%rdx; cmp $128,%rdx; jne 9f
    movzbq 2(%rdi),%rcx; mov %rcx,%rdx; and $192,%rdx; cmp $128,%rdx; jne 9f
    movzbq 3(%rdi),%rcx; mov %rcx,%rdx; and $192,%rdx; cmp $128,%rdx; jne 9f
    and $7,%rax; shl $18,%rax
    movzbq 1(%rdi),%rcx; and $63,%rcx; shl $12,%rcx; or %rcx,%rax
    movzbq 2(%rdi),%rcx; and $63,%rcx; shl $6,%rcx; or %rcx,%rax
    movzbq 3(%rdi),%rcx; and $63,%rcx; or %rcx,%rax
    cmp $65536,%rax; jb 9f; cmp $1114111,%rax; ja 9f
    mov $4,%rdx; mov $1,%rcx; ret
3:  lea 3(%rdi),%rcx; cmp %rsi,%rcx; ja 9f
    movzbq 1(%rdi),%rcx; mov %rcx,%rdx; and $192,%rdx; cmp $128,%rdx; jne 9f
    movzbq 2(%rdi),%rcx; mov %rcx,%rdx; and $192,%rdx; cmp $128,%rdx; jne 9f
    and $15,%rax; shl $12,%rax
    movzbq 1(%rdi),%rcx; and $63,%rcx; shl $6,%rcx; or %rcx,%rax
    movzbq 2(%rdi),%rcx; and $63,%rcx; or %rcx,%rax
    cmp $2048,%rax; jb 9f
    cmp $55296,%rax; jb 31f; cmp $57343,%rax; jbe 9f
31: mov $3,%rdx; mov $1,%rcx; ret
2:  lea 2(%rdi),%rcx; cmp %rsi,%rcx; ja 9f
    movzbq 1(%rdi),%rcx; mov %rcx,%rdx; and $192,%rdx; cmp $128,%rdx; jne 9f
    and $31,%rax; shl $6,%rax
    movzbq 1(%rdi),%rcx; and $63,%rcx; or %rcx,%rax
    cmp $128,%rax; jb 9f
    mov $2,%rdx; mov $1,%rcx; ret
9:  xor %eax,%eax; xor %edx,%edx; xor %ecx,%ecx; ret
s46_scan_char: # rdi ptr(at ') rsi end -> rax cp or -1, rdx consumed
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    lea 1(%rdi),%rax; cmp %rsi,%rax; jae 9f
    cmpb $92,1(%rdi); je 5f
    cmpb $39,1(%rdi); je 9f; cmpb $10,1(%rdi); je 9f
    lea 1(%rdi),%rdi; call s46_utf8
    test %rcx,%rcx; jz 9f
    mov %rax,-24(%rbp); mov %rdx,-32(%rbp)
    mov -8(%rbp),%rax; add -32(%rbp),%rax; inc %rax
    cmp -16(%rbp),%rax; jae 9f
    cmpb $39,(%rax); jne 9f
    mov -24(%rbp),%rax; mov -32(%rbp),%rdx; add $2,%rdx
    leave; ret
5:  lea 2(%rdi),%rax; cmp %rsi,%rax; jae 9f
    movzbq 2(%rdi),%rax
    cmp $110,%rax; je 51f; cmp $116,%rax; je 52f; cmp $114,%rax; je 53f
    cmp $48,%rax; je 54f; cmp $92,%rax; je 55f; cmp $39,%rax; je 56f
    cmp $34,%rax; je 57f; cmp $117,%rax; je 58f; jmp 9f
51: mov $10,%rax; jmp 59f
52: mov $9,%rax; jmp 59f
53: mov $13,%rax; jmp 59f
54: xor %eax,%eax; jmp 59f
55: mov $92,%rax; jmp 59f
56: mov $39,%rax; jmp 59f
57: mov $34,%rax; jmp 59f
59: mov %rax,-24(%rbp)
    mov -8(%rbp),%rax; cmpb $39,3(%rax); jne 9f
    mov -24(%rbp),%rax; mov $4,%rdx; leave; ret
58: mov -8(%rbp),%rax; cmpb $123,3(%rax); jne 9f
    xor %rcx,%rcx; lea 4(%rax),%rdx
581: cmp -16(%rbp),%rdx; jae 9f
    movzbq (%rdx),%rax
    cmp $125,%rax; je 582f
    cmp $48,%rax; jb 583f; cmp $57,%rax; ja 583f; sub $48,%rax; jmp 584f
583: cmp $97,%rax; jb 585f; cmp $102,%rax; ja 585f; sub $87,%rax; jmp 584f
585: cmp $65,%rax; jb 9f; cmp $70,%rax; ja 9f; sub $55,%rax
584: shl $4,%rcx; add %rax,%rcx; cmp $1114111,%rcx; ja 9f
    inc %rdx; jmp 581b
582: lea 1(%rdx),%rax; cmp -16(%rbp),%rax; jae 9f
    cmpb $39,1(%rdx); jne 9f
    cmp $55296,%rcx; jb 586f; cmp $57343,%rcx; jbe 9f
586: mov %rcx,%rax; sub -8(%rbp),%rdx; add $2,%rdx; leave; ret
9:  mov $-1,%rax; xor %edx,%edx; leave; ret
valid_member_kind: # rax kind -> rax 1 if allowed as field/payload type (stored refs, scalars, tuple/slice/arrayref)
    cmp $1,%rax; je 1f; cmp $2,%rax; je 1f; cmp $6,%rax; je 1f
    cmp $7,%rax; je 1f; cmp $9,%rax; je 1f; cmp $10,%rax; je 1f
    cmp $13,%rax; je 1f; cmp $28,%rax; je 1f; cmp $33,%rax; je 1f
    cmp $36,%rax; je 1f; cmp $37,%rax; je 1f; cmp $49,%rax; je 1f
    cmp $3,%rax; je 1f; cmp $23,%rax; je 1f; cmp $51,%rax; je 1f; cmp $52,%rax; je 1f
    cmp $4,%rax; je 1f; cmp $5,%rax; je 1f; cmp $11,%rax; je 1f
    cmp $12,%rax; je 1f; cmp $16,%rax; je 1f; cmp $17,%rax; je 1f
    cmp $26,%rax; je 1f; cmp $27,%rax; je 1f; cmp $29,%rax; je 1f
    cmp $30,%rax; je 1f; cmp $31,%rax; je 1f; cmp $32,%rax; je 1f
    cmp $34,%rax; je 1f; cmp $35,%rax; je 1f
    cmp $38,%rax; jb 9f; cmp $48,%rax; ja 9f
1:  mov $1,%rax; ret
9:  xor %eax,%eax; ret
# step46: store member lifetime (parsed_lt_*) + validate declared.
# rdi which rsi idx rdx member
s46_member_lt_store:
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov -8(%rbp),%rax; shl $7,%rax; add -16(%rbp),%rax
    shl $3,%rax; add -24(%rbp),%rax; mov %rax,-32(%rbp)
    lea s46_member_lt_ptr(%rip),%rcx
    mov parsed_lt_ptr(%rip),%rax; mov -32(%rbp),%rdx
    mov %rax,(%rcx,%rdx,8)
    lea s46_member_lt_len(%rip),%rcx
    mov parsed_lt_len(%rip),%rax; mov %rax,(%rcx,%rdx,8)
    cmpq $0,parsed_lt_len(%rip); je 99f
    lea s46_decl_lt_tab(%rip),%rcx
    mov -8(%rbp),%rax; shl $7,%rax; add -16(%rbp),%rax
    mov (%rcx,%rax,8),%rax; mov %rax,-40(%rbp)
    xor %rbx,%rbx
1:  cmp -40(%rbp),%rbx; jae die_lifetime
    mov -8(%rbp),%rax; shl $7,%rax; add -16(%rbp),%rax
    shl $1,%rax; add %rbx,%rax; mov %rax,-48(%rbp)
    lea s46_decl_lt_ptr(%rip),%rcx; mov (%rcx,%rax,8),%rdi
    lea s46_decl_lt_len(%rip),%rcx; mov -48(%rbp),%rax
    mov (%rcx,%rax,8),%rsi
    mov parsed_lt_ptr(%rip),%rdx; mov parsed_lt_len(%rip),%rcx
    push %rbx; call tr_name_eq; pop %rbx
    test %rax,%rax; jnz 99f
    inc %rbx; jmp 1b
99: pop %rbx; leave; ret
# parse_decl_type: rdi which(0 struct 1 enum), rsi decl idx, pos after name.
# Template: parse <args> (mixed lifetimes/types), instantiate.
# Concrete with lifetime params: optional <'a>, captured in parsed_lt_*.
# -> rax kind 6/7, parsed_aux decl idx.
parse_decl_type:
    push %rbp; mov %rsp,%rbp; sub $160,%rsp
    push %rbx; push %r12
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    movq $0,-104(%rbp); movq $0,-112(%rbp); movq $0,-120(%rbp)
    movq $0,parsed_lt_ptr(%rip); movq $0,parsed_lt_len(%rip)
    mov %rsi,%rax; test %rdi,%rdi; jnz 1f; call struct_entry; jmp 2f
1:  call enum_entry
2:  mov %rax,-128(%rbp)
    mov 296(%rax),%rax; mov %rax,-136(%rbp)
    mov -128(%rbp),%rax; mov 280(%rax),%rax; mov %rax,-24(%rbp)
    lea s46_decl_lt_tab(%rip),%rcx
    mov -8(%rbp),%rax; shl $7,%rax; add -16(%rbp),%rax
    mov (%rcx,%rax,8),%rax; mov %rax,-144(%rbp)
    call peekc; cmp $60,%rax; je 3f
    cmpq $1,-136(%rbp); je die_type
    mov -16(%rbp),%rax; mov %rax,parsed_aux(%rip)
    mov -8(%rbp),%rax; add $6,%rax; jmp 99f
3:  cmpq $1,-136(%rbp); je 31f
    cmpq $0,-144(%rbp); je die_type
31: mov $60,%rdi; call expectc; xor %rbx,%rbx
32: call peekc; cmp $39,%rax; jne 33f
    incq pos(%rip)
    call peekident; test %rdx,%rdx; jz die_lifetime
    cmpq $0,-120(%rbp); jne 321f
    mov %rax,parsed_lt_ptr(%rip); mov %rdx,parsed_lt_len(%rip)
321: add %rdx,pos(%rip); incq -120(%rbp)
    jmp 34f
33: cmpq $1,-136(%rbp); jne die_type
    cmp -24(%rbp),%rbx; jae die_type
    mov parsed_lt_ptr(%rip),%rax; mov %rax,-104(%rbp)
    mov parsed_lt_len(%rip),%rax; mov %rax,-112(%rbp)
    # step46 const-generic arg (kind50) among lifetime/type args
    mov -16(%rbp),%rax; cmpq $0,-8(%rbp); jne 332f; call struct_entry; jmp 333f
332: call enum_entry
333: mov 456(%rax),%rax; shr $24,%rax; mov %rbx,%rcx; shr %cl,%rax; test $1,%rax; jz 334f
    push %rbx; call cg_const_arg; pop %rbx
    lea -64(%rbp),%rcx; movq $50,(%rcx,%rbx,8)
    lea -96(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; jmp 34f
334:
    push %rbx; call parse_type; pop %rbx
    cmpq $0,-120(%rbp); je 331f
    mov -104(%rbp),%rax; mov %rax,parsed_lt_ptr(%rip)
    mov -112(%rbp),%rax; mov %rax,parsed_lt_len(%rip)
331:
    push %rax; push %rbx; call valid_member_kind; test %rax,%rax; jz die_type
    pop %rbx; pop %rax
    lea -64(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -96(%rbp),%rcx; mov parsed_aux(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    inc %rbx
34: mov $44,%rdi; call acceptc; test %rax,%rax; jnz 32b
    mov $62,%rdi; call expectc
    mov -120(%rbp),%rax; cmp -144(%rbp),%rax; ja die_lifetime
    cmpq $1,-136(%rbp); je 35f
    mov -120(%rbp),%rax; cmp -144(%rbp),%rax; jne die_lifetime
    mov -16(%rbp),%rax; mov %rax,parsed_aux(%rip)
    mov -8(%rbp),%rax; add $6,%rax; jmp 99f
35: cmp -24(%rbp),%rbx; jne die_type
    mov -24(%rbp),%rax; mov %rax,inst_n(%rip); xor %rbx,%rbx
36: cmp -24(%rbp),%rbx; jae 37f
    lea -64(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    lea inst_kind(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -96(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    lea inst_aux(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; jmp 36b
37: mov parsed_lt_ptr(%rip),%rax; mov %rax,-104(%rbp)
    mov parsed_lt_len(%rip),%rax; mov %rax,-112(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call instantiate
    mov %rax,parsed_aux(%rip)
    mov -104(%rbp),%rax; mov %rax,parsed_lt_ptr(%rip)
    mov -112(%rbp),%rax; mov %rax,parsed_lt_len(%rip)
    mov -8(%rbp),%rax; add $6,%rax
99: pop %r12; pop %rbx; leave; ret
parse_proj_suffix: # rdi basek rsi baseaux -> rax proj kind or 0 (no ::)
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    call skip; mov pos(%rip),%rax
    cmpb $58,(%rax); jne 9f; cmpb $58,1(%rax); jne 9f
    addq $2,pos(%rip)
    call peekident; test %rdx,%rdx; jz die_trait
    mov %rax,-24(%rbp); mov %rdx,-32(%rbp)
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    test %rax,%rax; jnz die_trait
    mov -32(%rbp),%rax; add %rax,pos(%rip)
    # step46 GAT argument <'a> / <T>
    movq $0,gat_arg_kind(%rip); movq $0,gat_arg_aux(%rip)
    mov -24(%rbp),%rdi; mov -32(%rbp),%rsi; call gat_pkind_of
    mov %rax,-40(%rbp); movq $0,gat_pkind(%rip)
    call skip; mov pos(%rip),%rax; cmpb $60,(%rax); jne pps_noarg
    cmpq $0,-40(%rbp); jle die_trait
    incq pos(%rip)
    cmpq $1,-40(%rbp); jne pps_tyarg
    mov $39,%rdi; call expectc
    call peekident; test %rdx,%rdx; jz die_trait; add %rdx,pos(%rip)
    movq $1,gat_pkind(%rip); jmp pps_argdone
pps_tyarg:
    call skip; mov pos(%rip),%rax; cmpb $39,(%rax); je die_trait
    call parse_type
    mov %rax,gat_arg_kind(%rip)
    mov parsed_aux(%rip),%rax; mov %rax,gat_arg_aux(%rip)
    movq $2,gat_pkind(%rip)
pps_argdone:
    mov $62,%rdi; call expectc
    jmp pps_resolve
pps_noarg:
    cmpq $0,-40(%rbp); jg die_trait
pps_resolve:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi
    mov -24(%rbp),%rdx; mov -32(%rbp),%rcx; call tr_resolve_projection
    mov tr_aux_out(%rip),%rcx; mov %rcx,parsed_aux(%rip)
    leave; ret
9:  xor %eax,%eax; leave; ret
s46_parse_tuple_type: # '(' consumed -> rax 6, parsed_aux synth idx
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx
    movq $1,s46_syn_cat(%rip); movq $0,s46_syn_ek(%rip); movq $0,s46_syn_ea(%rip)
    mov $41,%rdi; call acceptc; test %rax,%rax; jz 1f
    movq $0,s46_syn_n(%rip); call s46_synth
    mov %rax,parsed_aux(%rip); mov $6,%rax; pop %rbx; leave; ret
1:  xor %rbx,%rbx; movq $0,-8(%rbp)
2:  cmp $8,%rbx; jae die_type
    push %rbx; call parse_type; pop %rbx
    cmp $13,%rax; je die_type; cmp $3,%rax; je die_type
    cmp $16,%rax; je die_type; cmp $17,%rax; je die_type
    lea s46_syn_t(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea s46_syn_a(%rip),%rcx; mov parsed_aux(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    inc %rbx
    mov $44,%rdi; call acceptc; test %rax,%rax; jz 3f
    movq $1,-8(%rbp)
    mov $41,%rdi; call acceptc; test %rax,%rax; jnz 4f
    jmp 2b
3:  mov $41,%rdi; call expectc
    cmpq $1,%rbx; jne 4f
    cmpq $0,-8(%rbp); jne 4f
    lea s46_syn_t(%rip),%rax; mov (%rax),%rax
    lea s46_syn_a(%rip),%rcx; mov (%rcx),%rcx; mov %rcx,parsed_aux(%rip)
    pop %rbx; leave; ret
4:  mov %rbx,s46_syn_n(%rip); call s46_synth
    mov %rax,parsed_aux(%rip); mov $6,%rax; pop %rbx; leave; ret
parse_type: # -> rax kind, parsed_aux, parsed_arrlen (arrays)
    push %rbp; mov %rsp,%rbp; sub $96,%rsp
    movq $0,parsed_arrlen(%rip); movq $0,parsed_aux(%rip)
    movq $0,parsed_lt_len(%rip); movq $0,parsed_lt_ptr(%rip)
    mov $40,%rdi; call acceptc; test %rax,%rax; jz pt_no_tuple
    call s46_parse_tuple_type; leave; ret
pt_no_tuple:
    mov $38,%rdi; call acceptc; test %rax,%rax; jz 1f
    mov $39,%rdi; call acceptc; test %rax,%rax; jz 15f
    call peekident; test %rdx,%rdx; jz die_type
    mov %rax,parsed_lt_ptr(%rip); mov %rdx,parsed_lt_len(%rip)
    add %rdx,pos(%rip)
15: cmpq $0,for_lt_depth(%rip); je 151f
    cmpq $0,parsed_lt_len(%rip); je 151f
    call lt_id_of_parsed
151: mov parsed_lt_ptr(%rip),%rax; mov %rax,-40(%rbp)
    mov parsed_lt_len(%rip),%rax; mov %rax,-48(%rbp)
    mov $9,%rdi; call acceptkw; mov %rax,-8(%rbp)
    call peekc; cmp $91,%rax; jne 152f
    # &[T] slice vs &[T;N] array-ref: ';' at bracket depth 1 => array-ref
    mov pos(%rip),%rax; xor %rcx,%rcx
pt_ref_scan: cmp endp(%rip),%rax; jae pt_slice
    movzbq (%rax),%rdx; inc %rax
    cmp $91,%rdx; je pt_ref_open; cmp $93,%rdx; je pt_ref_close
    cmp $59,%rdx; jne pt_ref_scan; cmp $1,%rcx; je pt_ref_arr; jmp pt_ref_scan
pt_ref_open: inc %rcx; jmp pt_ref_scan
pt_ref_close: dec %rcx; jnz pt_ref_scan; jmp pt_slice
pt_ref_arr:
    call parse_type; cmp $3,%rax; jne die_type
    mov parsed_aux(%rip),%rax; mov %rax,-56(%rbp)
    mov -56(%rbp),%rdi; xor %rsi,%rsi; call pool_arg; mov %rax,-64(%rbp); mov %rdx,-72(%rbp)
    mov -56(%rbp),%rdi; mov $1,%rsi; call pool_arg; mov %rax,-80(%rbp)
    mov $51,%rdi; cmpq $0,-8(%rbp); je 153f; mov $52,%rdi
153: mov -64(%rbp),%rsi; mov -72(%rbp),%rdx; mov -80(%rbp),%rcx; xor %r8,%r8; call intern_type
    mov %rax,parsed_aux(%rip); mov -40(%rbp),%rax; mov %rax,parsed_lt_ptr(%rip)
    mov -48(%rbp),%rax; mov %rax,parsed_lt_len(%rip)
    cmpq $0,-8(%rbp); jne 154f; mov $51,%rax; leave; ret
154: mov $52,%rax; leave; ret
152:
    call peekident; test %rdx,%rdx; jz die_type
    mov %rax,-16(%rbp); mov %rdx,-24(%rbp)
    call kwid; cmp $16,%rax; jne 12f
    cmpq $0,-8(%rbp); jne die_type
    mov -24(%rbp),%rax; add %rax,pos(%rip)
    mov -40(%rbp),%rax; mov %rax,parsed_lt_ptr(%rip)
    mov -48(%rbp),%rax; mov %rax,parsed_lt_len(%rip)
    mov $8,%rax; leave; ret
12: mov -16(%rbp),%rax; mov -24(%rbp),%rdx; call kwid
    cmp $58,%rax; jne 120f
    mov -24(%rbp),%rax; add %rax,pos(%rip)
    call peekident; test %rdx,%rdx; jz die_trait
    mov %rax,%rdi; mov %rdx,%rsi; add %rdx,pos(%rip)
    call tr_find_trait; cmp $0,%rax; jl die_trait
    mov %rax,parsed_aux(%rip); mov %rax,%rdi; call tr_object_safe
    mov -40(%rbp),%rax; mov %rax,parsed_lt_ptr(%rip)
    mov -48(%rbp),%rax; mov %rax,parsed_lt_len(%rip)
    cmpq $0,-8(%rbp); jne 119f; mov $21,%rax; leave; ret
119: mov $22,%rax; leave; ret
120: mov -16(%rbp),%rax; mov -24(%rbp),%rdx; call kwid
    cmp $43,%rax; jne 121f
    mov -24(%rbp),%rax; add %rax,pos(%rip)
    mov -40(%rbp),%rax; mov %rax,parsed_lt_ptr(%rip)
    mov -48(%rbp),%rax; mov %rax,parsed_lt_len(%rip)
    mov $18,%rdi; xor %rsi,%rsi; call parse_proj_suffix
    test %rax,%rax; jnz pt_ref_proj
    cmpq $0,tr_sig_mode(%rip); je 122f
    cmpq $0,-8(%rbp); jne 123f; mov $19,%rax; leave; ret
123: mov $20,%rax; leave; ret
122: cmpq $0,tr_ctx_kind(%rip); je die_trait
    mov tr_ctx_aux(%rip),%rax; mov %rax,parsed_aux(%rip)
    mov tr_ctx_kind(%rip),%rdi; mov -8(%rbp),%rsi; call tr_ref_kind
    test %rax,%rax; jz die_trait; leave; ret
pt_ref_proj: # rax proj/resolved kind, -8 mut, parsed_aux set
    cmp $33,%rax; jne 901f
    cmpq $0,-8(%rbp); jne 902f; mov $34,%rax; leave; ret
902: mov $35,%rax; leave; ret
901: mov %rax,%rdi; mov -8(%rbp),%rsi; call tr_ref_kind
    test %rax,%rax; jz die_type; leave; ret
121: xor %rcx,%rcx
127: cmp gp_n(%rip),%rcx; jae 128f
    lea gp_lens(%rip),%rax; mov (%rax,%rcx,8),%rax; cmp -24(%rbp),%rax; jne 129f
    lea gp_ptrs(%rip),%rax; mov (%rax,%rcx,8),%rsi; xor %rdx,%rdx
1271: cmp -24(%rbp),%rdx; jae 1272f
    mov -16(%rbp),%rax; mov (%rax,%rdx),%al; cmp %al,(%rsi,%rdx); jne 129f
    inc %rdx; jmp 1271b
1272: mov -24(%rbp),%rax; add %rax,pos(%rip)
    mov -40(%rbp),%rax; mov %rax,parsed_lt_ptr(%rip)
    mov -48(%rbp),%rax; mov %rax,parsed_lt_len(%rip)
    mov %rcx,-56(%rbp)
    mov $13,%rdi; mov %rcx,%rsi; call parse_proj_suffix
    test %rax,%rax; jnz pt_ref_proj
    mov -56(%rbp),%rcx
    cmpq $0,gp_concrete(%rip); je 1273f
    lea subst_kind(%rip),%rax; mov (%rax,%rcx,8),%rax; test %rax,%rax; jz 1273f
    lea subst_aux(%rip),%rdx; mov (%rdx,%rcx,8),%rdx; mov %rdx,parsed_aux(%rip)
    cmp $6,%rax; jne 1274f
    cmpq $0,-8(%rbp); jne 1275f; mov $11,%rax; leave; ret
1275: mov $12,%rax; leave; ret
1274: cmp $28,%rax; jne 12741f
    cmpq $0,-8(%rbp); jne 12742f; mov $29,%rax; leave; ret
12742: mov $30,%rax; leave; ret
12741: cmp $2,%rax; jne 12743f
    cmpq $0,-8(%rbp); jne 12744f; mov $26,%rax; leave; ret
12744: mov $27,%rax; leave; ret
12743: cmp $7,%rax; jne 12745f
    cmpq $0,-8(%rbp); jne 12746f; mov $31,%rax; leave; ret
12746: mov $32,%rax; leave; ret
12745: cmp $33,%rax; jne 12747f
    cmpq $0,-8(%rbp); jne 12748f; mov $34,%rax; leave; ret
12748: mov $35,%rax; leave; ret
12747: cmp $13,%rax; jne 12749f
    cmpq $0,-8(%rbp); jne 1277f; mov $16,%rax; leave; ret
12749: cmp $1,%rax; jne die_type
    cmpq $0,-8(%rbp); jne 1276f; mov $4,%rax; leave; ret
1276: mov $5,%rax; leave; ret
1273: mov %rcx,parsed_aux(%rip)
    cmpq $0,-8(%rbp); jne 1277f; mov $16,%rax; leave; ret
1277: mov $17,%rax; leave; ret
129: inc %rcx; jmp 127b
128: mov -16(%rbp),%rax; mov -24(%rbp),%rdx; call find_struct
    cmp $0,%rax; jl 1281f
    mov %rax,-32(%rbp); mov -24(%rbp),%rax; add %rax,pos(%rip)
    xor %rdi,%rdi; mov -32(%rbp),%rsi; call parse_decl_type
    cmpq $0,-48(%rbp); je 1282f
    mov -40(%rbp),%rax; mov %rax,parsed_lt_ptr(%rip)
    mov -48(%rbp),%rax; mov %rax,parsed_lt_len(%rip)
1282:
    mov parsed_aux(%rip),%rax; mov %rax,-56(%rbp)
    mov $6,%rdi; mov %rax,%rsi; call parse_proj_suffix
    test %rax,%rax; jnz pt_ref_proj
    mov -56(%rbp),%rax; mov %rax,parsed_aux(%rip)
    cmpq $0,-8(%rbp); jne 14f; mov $11,%rax; leave; ret
14: mov $12,%rax; leave; ret
1281: mov -16(%rbp),%rax; mov -24(%rbp),%rdx; call find_enum
    cmp $0,%rax; jl 13f
    mov %rax,-32(%rbp); mov -24(%rbp),%rax; add %rax,pos(%rip)
    mov $1,%rdi; mov -32(%rbp),%rsi; call parse_decl_type
    cmpq $0,-48(%rbp); je 1283f
    mov -40(%rbp),%rax; mov %rax,parsed_lt_ptr(%rip)
    mov -48(%rbp),%rax; mov %rax,parsed_lt_len(%rip)
1283:
    mov parsed_aux(%rip),%rax; mov %rax,-56(%rbp)
    mov $7,%rdi; mov %rax,%rsi; call parse_proj_suffix
    test %rax,%rax; jnz pt_ref_proj
    mov -56(%rbp),%rax; mov %rax,parsed_aux(%rip)
    cmpq $0,-8(%rbp); jne 141f; mov $31,%rax; leave; ret
141: mov $32,%rax; leave; ret
13: call parse_type; cmp $1,%rax; je 131f; cmp $28,%rax; je 133f; cmp $2,%rax; jne die_type
    mov -40(%rbp),%rax; mov %rax,parsed_lt_ptr(%rip)
    mov -48(%rbp),%rax; mov %rax,parsed_lt_len(%rip)
    cmpq $0,-8(%rbp); jne 132f; mov $26,%rax; leave; ret
132: mov $27,%rax; leave; ret
133: mov -40(%rbp),%rax; mov %rax,parsed_lt_ptr(%rip)
    mov -48(%rbp),%rax; mov %rax,parsed_lt_len(%rip)
    cmpq $0,-8(%rbp); jne 134f; mov $29,%rax; leave; ret
134: mov $30,%rax; leave; ret
131: mov -40(%rbp),%rax; mov %rax,parsed_lt_ptr(%rip)
    mov -48(%rbp),%rax; mov %rax,parsed_lt_len(%rip)
    cmpq $0,-8(%rbp); jne 11f; mov $4,%rax; leave; ret
11: mov $5,%rax; leave; ret
1:  mov $42,%rdi; call acceptc; test %rax,%rax; jnz pt_ptr
    mov $91,%rdi; call acceptc; test %rax,%rax; jz 2f
    call parse_type; mov %rax,-56(%rbp); mov parsed_aux(%rip),%rax; mov %rax,-64(%rbp)
    cmpq $1,-56(%rbp); je 161f; cmpq $2,-56(%rbp); je 161f; cmpq $28,-56(%rbp); je 161f; cmpq $13,-56(%rbp); je 161f
    cmpq $38,-56(%rbp); jb die_type; cmpq $48,-56(%rbp); ja die_type
161: mov $59,%rdi; call expectc
    call scan_number; test %rdx,%rdx; jnz 162f
    call peekident; test %rdx,%rdx; jz die_type; mov %rax,-72(%rbp); mov %rdx,-80(%rbp); xor %rcx,%rcx
163: cmp gp_n(%rip),%rcx; jae die_type
    lea subst_kind(%rip),%rax; cmpq $50,(%rax,%rcx,8); jne 164f
    lea gp_lens(%rip),%rax; mov (%rax,%rcx,8),%rax; cmp -80(%rbp),%rax; jne 164f
    lea gp_ptrs(%rip),%rax; mov (%rax,%rcx,8),%rsi; xor %rdx,%rdx
165: cmp -80(%rbp),%rdx; jae 166f; mov -72(%rbp),%rax; mov (%rax,%rdx),%al; cmp %al,(%rsi,%rdx); jne 164f; inc %rdx; jmp 165b
166: mov -80(%rbp),%rax; add %rax,pos(%rip)
    lea subst_aux(%rip),%rax; mov (%rax,%rcx,8),%rax; test %rax,%rax; jnz 167f
    mov %rcx,%rax; inc %rax; neg %rax
167: jmp 168f
164: inc %rcx; jmp 163b
162: test %rax,%rax; jz die_bounds; cmp $64,%rax; ja die_bounds
168: mov %rax,parsed_arrlen(%rip); mov %rax,-72(%rbp)
    mov $93,%rdi; call expectc
    mov $3,%rdi; mov -56(%rbp),%rsi; mov -64(%rbp),%rdx; mov -72(%rbp),%rcx; xor %r8,%r8; call intern_type
    mov %rax,parsed_aux(%rip); mov $3,%rax; leave; ret
2:  # step46 HRTB: for<'a> fn(...) -> ...
    mov lt_decl_count(%rip),%rax; mov %rax,-80(%rbp)
    call accept_for_lt; test %rax,%rax; jz pt_nofor
    incq for_lt_depth(%rip)
    call parse_type
    decq for_lt_depth(%rip)
    mov %rax,-88(%rbp)
    mov -80(%rbp),%rax; mov %rax,lt_decl_count(%rip)
    cmpq $23,-88(%rbp); jne die_type
    mov $23,%rax; leave; ret
pt_nofor:
    call peekident; test %rdx,%rdx; jz die_type
    mov %rax,-16(%rbp); mov %rdx,-24(%rbp); call kwid
    cmp $58,%rax; je die_trait
    cmp $1,%rax; je pt_fn; cmp $64,%rax; je pt_fut; cmp $65,%rax; je pt_task
    cmp $62,%rax; je die_type; cmp $63,%rax; je die_type
    cmp $80,%rax; jb pt_no_s46; cmp $92,%rax; jbe pt_s46_scalar
pt_no_s46:
    cmp $11,%rax; je 21f; cmp $12,%rax; je 22f; cmp $75,%rax; je 221f
    cmp $17,%rax; je 23f; cmp $20,%rax; je 24f
    cmp $43,%rax; jne 25f
    mov -24(%rbp),%rax; add %rax,pos(%rip)
    mov $18,%rdi; xor %rsi,%rsi; call parse_proj_suffix
    test %rax,%rax; jz 252f; leave; ret
252: cmpq $0,tr_sig_mode(%rip); je 251f; mov $18,%rax; leave; ret
251: cmpq $0,tr_ctx_kind(%rip); je die_trait
    mov tr_ctx_aux(%rip),%rax; mov %rax,parsed_aux(%rip)
    mov tr_ctx_kind(%rip),%rax; leave; ret
25:
    # generic parameter name?
    xor %rcx,%rcx
25: cmp gp_n(%rip),%rcx; jae 26f
    lea gp_lens(%rip),%rax; mov (%rax,%rcx,8),%rax; cmp -24(%rbp),%rax; jne 27f
    lea gp_ptrs(%rip),%rax; mov (%rax,%rcx,8),%rsi; xor %rdx,%rdx
28: cmp -24(%rbp),%rdx; jae 29f
    mov -16(%rbp),%rax; mov (%rax,%rdx),%al; cmp %al,(%rsi,%rdx); jne 27f
    inc %rdx; jmp 28b
29: mov -24(%rbp),%rax; add %rax,pos(%rip)
    mov %rcx,-56(%rbp)
    mov $13,%rdi; mov %rcx,%rsi; call parse_proj_suffix
    test %rax,%rax; jz 292f; leave; ret
292: mov -56(%rbp),%rcx
    cmpq $0,gp_concrete(%rip); je 291f
    lea subst_kind(%rip),%rax; mov (%rax,%rcx,8),%rax; test %rax,%rax; jz 291f
    lea subst_aux(%rip),%rdx; mov (%rdx,%rcx,8),%rdx; mov %rdx,parsed_aux(%rip)
    leave; ret
291: mov %rcx,parsed_aux(%rip); mov $13,%rax; leave; ret
27: inc %rcx; jmp 25b
26: mov -16(%rbp),%rax; mov -24(%rbp),%rdx; call find_struct
    cmp $0,%rax; jl 261f
    mov %rax,-32(%rbp); mov -24(%rbp),%rax; add %rax,pos(%rip)
    xor %rdi,%rdi; mov -32(%rbp),%rsi; call parse_decl_type
    mov parsed_aux(%rip),%rax; mov %rax,-56(%rbp)
    mov $6,%rdi; mov %rax,%rsi; call parse_proj_suffix
    test %rax,%rax; jnz 262f
    mov -56(%rbp),%rax; mov %rax,parsed_aux(%rip); mov $6,%rax
262: leave; ret
261: mov -16(%rbp),%rax; mov -24(%rbp),%rdx; call find_enum
    cmp $0,%rax; jl die_type
    mov %rax,-32(%rbp); mov -24(%rbp),%rax; add %rax,pos(%rip)
    mov $1,%rdi; mov -32(%rbp),%rsi; call parse_decl_type
    mov parsed_aux(%rip),%rax; mov %rax,-56(%rbp)
    mov $7,%rdi; mov %rax,%rsi; call parse_proj_suffix
    test %rax,%rax; jnz 262b
    mov -56(%rbp),%rax; mov %rax,parsed_aux(%rip); mov $7,%rax; leave; ret
21: mov -24(%rbp),%rax; add %rax,pos(%rip)
    mov $1,%rdi; xor %rsi,%rsi; call parse_proj_suffix
    test %rax,%rax; jnz 262b; mov $1,%rax; leave; ret
22: mov -24(%rbp),%rax; add %rax,pos(%rip)
    mov $2,%rdi; xor %rsi,%rsi; call parse_proj_suffix
    test %rax,%rax; jnz 262b; mov $2,%rax; leave; ret
221: mov -24(%rbp),%rax; add %rax,pos(%rip)
    mov $28,%rdi; xor %rsi,%rsi; call parse_proj_suffix
    test %rax,%rax; jnz 262b; mov $28,%rax; leave; ret
23: mov -24(%rbp),%rax; add %rax,pos(%rip)
    mov $60,%rdi; call expectc; call parse_type
    mov %rax,-32(%rbp); mov parsed_aux(%rip),%rax; mov %rax,-40(%rbp)
    mov -32(%rbp),%rax; call valid_member_kind; test %rax,%rax; jz die_type
    mov $62,%rdi; call expectc
    mov $9,%rdi; mov -32(%rbp),%rsi; mov -40(%rbp),%rdx
    xor %rcx,%rcx; xor %r8,%r8; call intern_type
    mov %rax,parsed_aux(%rip); mov $9,%rax; leave; ret
24: mov -24(%rbp),%rax; add %rax,pos(%rip)
    mov $60,%rdi; call expectc; call parse_type
    mov %rax,-32(%rbp); mov parsed_aux(%rip),%rax; mov %rax,-40(%rbp)
    mov -32(%rbp),%rax; call valid_member_kind; test %rax,%rax; jz die_type
    mov $44,%rdi; call expectc; call parse_type
    mov %rax,-48(%rbp); mov parsed_aux(%rip),%rax; mov %rax,-56(%rbp)
    mov -48(%rbp),%rax; call valid_member_kind; test %rax,%rax; jz die_type
    mov $62,%rdi; call expectc
    mov $10,%rdi; mov -32(%rbp),%rsi; mov -40(%rbp),%rdx
    mov -48(%rbp),%rcx; mov -56(%rbp),%r8; call intern_type
    mov %rax,parsed_aux(%rip); mov $10,%rax; leave; ret
pt_slice: # &[T] / &mut [T]; -8 mut, -40/-48 lifetime
    incq pos(%rip); call parse_type
    mov %rax,-56(%rbp); mov parsed_aux(%rip),%rax; mov %rax,-64(%rbp)
    cmpq $13,-56(%rbp); je die_type; cmpq $3,-56(%rbp); je die_type
    cmpq $8,-56(%rbp); je die_type; cmpq $21,-56(%rbp); je die_type
    cmpq $22,-56(%rbp); je die_type; cmpq $23,-56(%rbp); je die_type
    cmpq $24,-56(%rbp); je die_type; cmpq $25,-56(%rbp); je die_type
    mov -56(%rbp),%rax; call is_ref_type; test %rax,%rax; jnz die_type
    mov $93,%rdi; call expectc
    movq $2,s46_syn_cat(%rip)
    cmpq $0,-8(%rbp); je pt_slice_cat; movq $3,s46_syn_cat(%rip)
pt_slice_cat:
    movq $2,s46_syn_n(%rip)
    lea s46_syn_t(%rip),%rax; movq $1,(%rax); movq $1,8(%rax)
    lea s46_syn_a(%rip),%rax; movq $0,(%rax); movq $0,8(%rax)
    mov -56(%rbp),%rax; mov %rax,s46_syn_ek(%rip)
    mov -64(%rbp),%rax; mov %rax,s46_syn_ea(%rip)
    call s46_synth; mov %rax,parsed_aux(%rip)
    mov -40(%rbp),%rax; mov %rax,parsed_lt_ptr(%rip)
    mov -48(%rbp),%rax; mov %rax,parsed_lt_len(%rip)
    mov $6,%rax; leave; ret
pt_s46_scalar: # rax kwid 80..92, -16 ptr -24 len
    cmp $91,%rax; jae pt_s46_simd
    sub $42,%rax; push %rax
    mov -24(%rbp),%rax; add %rax,pos(%rip)
    pop %rax; leave; ret
pt_s46_simd:
    sub $87,%rax; mov %rax,s46_syn_cat(%rip)
    mov -24(%rbp),%rax; add %rax,pos(%rip)
    movq $0,s46_syn_ek(%rip); movq $0,s46_syn_ea(%rip)
    lea s46_syn_a(%rip),%rax
    movq $0,(%rax); movq $0,8(%rax); movq $0,16(%rax); movq $0,24(%rax)
    lea s46_syn_t(%rip),%rax
    cmpq $4,s46_syn_cat(%rip); jne pt_s46_f64x2
    movq $4,s46_syn_n(%rip)
    movq $1,(%rax); movq $1,8(%rax); movq $1,16(%rax); movq $1,24(%rax)
    jmp pt_s46_synth
pt_s46_f64x2:
    movq $2,s46_syn_n(%rip)
    movq $28,(%rax); movq $28,8(%rax)
pt_s46_synth:
    call s46_synth; mov %rax,parsed_aux(%rip)
    mov $6,%rax; leave; ret
pt_fut:
    mov $24,%rax; jmp pt_fut_task
pt_task:
    mov $25,%rax
pt_fut_task:
    mov %rax,-64(%rbp)
    mov -24(%rbp),%rax; add %rax,pos(%rip)
    mov $60,%rdi; call expectc
    call parse_scalar_type; mov %rax,parsed_aux(%rip)
    mov $62,%rdi; call expectc
    mov -64(%rbp),%rax; leave; ret
pt_fn: # fn(P..)->R / kaj(..)->R, P,R i64|bool, 0..3 params
    mov -24(%rbp),%rax; add %rax,pos(%rip)
    movq $0,-64(%rbp); movq $0,-72(%rbp)
    mov $40,%rdi; call expectc
pt_fn_loop:
    mov $41,%rdi; call acceptc; test %rax,%rax; jnz pt_fn_ret
    cmpq $3,-64(%rbp); jae die_type
    # optional param name: ident ':' (not '::')
    call peekident; test %rdx,%rdx; jz pt_fn_type
    lea (%rax,%rdx),%rcx
pt_fn_ws:
    cmp endp(%rip),%rcx; jae pt_fn_type
    cmpb $32,(%rcx); je pt_fn_ws1; cmpb $9,(%rcx); je pt_fn_ws1
    cmpb $10,(%rcx); je pt_fn_ws1; cmpb $13,(%rcx); jne pt_fn_colon
pt_fn_ws1:
    inc %rcx; jmp pt_fn_ws
pt_fn_colon:
    cmpb $58,(%rcx); jne pt_fn_type
    cmpb $58,1(%rcx); je pt_fn_type
    add %rdx,pos(%rip); mov $58,%rdi; call expectc
pt_fn_type:
    call parse_type
    mov %rax,-72(%rbp); call sig_kind_ok; test %rax,%rax; jz die_type
    mov -64(%rbp),%rcx
    lea sig_in_kinds(%rip),%rax; mov -72(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea sig_in_auxes(%rip),%rax; mov parsed_aux(%rip),%rdx; mov %rdx,(%rax,%rcx,8)
    incq -64(%rbp)
    mov $44,%rdi; call acceptc; jmp pt_fn_loop
pt_fn_ret:
    mov $45,%rdi; call expectc; mov $62,%rdi; call expectc
    call parse_type
    mov %rax,sig_in_ret(%rip); call sig_kind_ok; test %rax,%rax; jz die_type
    mov parsed_aux(%rip),%rax; mov %rax,sig_in_retaux(%rip)
    mov -64(%rbp),%rax; mov %rax,sig_in_n(%rip)
    # zero unused kind/aux slots for a canonical intern key
    mov -64(%rbp),%rcx
pt_fn_zero:
    cmp $3,%rcx; jae pt_fn_enc
    lea sig_in_kinds(%rip),%rax; movq $0,(%rax,%rcx,8)
    lea sig_in_auxes(%rip),%rax; movq $0,(%rax,%rcx,8)
    inc %rcx; jmp pt_fn_zero
pt_fn_enc:
    call sig_encode; mov %rax,parsed_aux(%rip)
    mov $23,%rax; leave; ret
pt_ptr: # *const T (36) / *mut T (37); bare *T is die_type
    mov $79,%rdi; call acceptkw; test %rax,%rax; jnz pt_ptr_const
    mov $9,%rdi; call acceptkw; test %rax,%rax; jz die_type
    movq $37,-64(%rbp); jmp pt_ptr_pointee
pt_ptr_const:
    movq $36,-64(%rbp)
pt_ptr_pointee:
    call parse_type
    mov %rax,-32(%rbp); mov parsed_aux(%rip),%rax; mov %rax,-40(%rbp)
    cmpq $1,-32(%rbp); je pt_ptr_ok
    cmpq $2,-32(%rbp); je pt_ptr_ok
    cmpq $28,-32(%rbp); je pt_ptr_ok
    cmpq $6,-32(%rbp); je pt_ptr_ok
    cmpq $7,-32(%rbp); je pt_ptr_ok
    cmpq $9,-32(%rbp); je pt_ptr_ok
    cmpq $10,-32(%rbp); je pt_ptr_ok
    cmpq $13,-32(%rbp); je pt_ptr_ok
    cmpq $33,-32(%rbp); je pt_ptr_ok
    cmpq $36,-32(%rbp); je pt_ptr_ok
    cmpq $37,-32(%rbp); je pt_ptr_ok
    cmpq $38,-32(%rbp); jb die_type; cmpq $48,-32(%rbp); ja die_type
pt_ptr_ok:
    mov -64(%rbp),%rdi; mov -32(%rbp),%rsi; mov -40(%rbp),%rdx
    xor %rcx,%rcx; xor %r8,%r8; call intern_type
    mov %rax,parsed_aux(%rip); mov -64(%rbp),%rax; leave; ret
parse_scalar_type: # -> rax 1 i64 / 2 bool / 28 f64 (all spellings)
    call parse_type; cmp $1,%rax; je 1f; cmp $2,%rax; je 1f; cmp $28,%rax; jne die_type
1:  ret
scalar_code: # rax kind 1/2/28 -> rax code 0/1/2
    cmp $28,%rax; jne 1f; mov $2,%rax; ret
1:  dec %rax; ret
code_scalar: # rax code 0/1/2 -> rax kind 1/2/28
    cmp $2,%rax; jne 1f; mov $28,%rax; ret
1:  inc %rax; ret
check_i64_expr:
    cmpq $1,expr_type(%rip); jne die_type; ret

# --- prolog/epilog with backpatch: save only regs actually used ---
# needed: rbx/r12/r13/r14 if varcount>0/1/2/3, r15 if temp_used.
can_patch: # -> rax 1 if prolog still in outbuf with headroom
    mov flushctr(%rip),%rax; cmp prolog_flush(%rip),%rax; jne 9f
    cmpq $800000,outpos(%rip); ja 9f; mov $1,%rax; ret
9:  xor %eax,%eax; ret
emit_saved_pushes: # push needed regs, -> rax count k
    xor %rbx,%rbx; xor %rcx,%rcx
1:  cmp $4,%rcx; jae 2f; cmp maxregcount(%rip),%rcx; jae 2f
    push %rcx; push %rbx; lea s_pushsp(%rip),%rsi; call emits
    pop %rbx; pop %rcx; push %rcx; push %rbx
    lea varregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi; call emits; lea s_nl(%rip),%rsi; call emits
    pop %rbx; pop %rcx; inc %rbx; inc %rcx; jmp 1b
2:  cmpq $0,temp_used(%rip); je 3f
    push %rbx; lea s_push_r15(%rip),%rsi; call emits; pop %rbx; inc %rbx
3:  mov %rbx,%rax; ret
emit_restore: # restore needed regs (dynamic offsets)
    mov $8,%rbx; xor %rcx,%rcx
1:  cmp $4,%rcx; jae 2f; cmp maxregcount(%rip),%rcx; jae 2f
    push %rcx; push %rbx; lea s_mov_minus(%rip),%rsi; call emits
    pop %rbx; pop %rcx; push %rcx; push %rbx; mov %rbx,%rax; call emitnum
    lea s_rbp_comma(%rip),%rsi; call emits
    pop %rbx; pop %rcx; push %rcx; push %rbx
    lea varregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi; call emits; lea s_nl(%rip),%rsi; call emits
    pop %rbx; pop %rcx; add $8,%rbx; inc %rcx; jmp 1b
2:  cmpq $0,temp_used(%rip); je 3f
    push %rbx; lea s_mov_minus(%rip),%rsi; call emits; pop %rbx; push %rbx
    mov %rbx,%rax; call emitnum; lea s_rbp_r15(%rip),%rsi; call emits; pop %rbx
3:  ret
saved_count: # -> rax k
    mov maxregcount(%rip),%rax; cmp $4,%rax; jbe 1f; mov $4,%rax
1:  add temp_used(%rip),%rax; ret
frame_needed: # -> rax 1 if stack frame required
    cmpq $4,maxslot(%rip); ja 1f; cmpq $0,force_frame(%rip); jne 1f
    xor %eax,%eax; ret
1:  mov $1,%rax; ret
emit_frameless_epilog: # add $8 if k even; pop saved reverse; ret
    call saved_count; test $1,%rax; jnz 1f
    lea s_add8_rsp(%rip),%rsi; call emits
1:  cmpq $0,temp_used(%rip); je 2f
    lea s_pop_r15(%rip),%rsi; call emits
2:  mov maxregcount(%rip),%rcx; cmp $4,%rcx; jbe 21f; mov $4,%rcx
21:
3:  test %rcx,%rcx; jz 9f; dec %rcx; push %rcx
    lea s_popsp(%rip),%rsi; call emits; pop %rcx; push %rcx
    lea varregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi; call emits; lea s_nl(%rip),%rsi; call emits
    pop %rcx; jmp 3b
9:  lea s_ret_only(%rip),%rsi; jmp emits
backpatch_prolog: # rewrite full prolog placeholder with only-needed saves + comment pad
    call can_patch; test %rax,%rax; jz 9f
    push outpos(%rip)
    mov outpos(%rip),%rax; sub prolog_pos(%rip),%rax; push %rax # not used
    mov prolog_pos(%rip),%rax; mov %rax,outpos(%rip)
    call frame_needed; test %rax,%rax; jnz 5f
    # frameless: pushes only (+sub $8 if k even for call alignment)
    call emit_saved_pushes
    test $1,%rax; jnz 6f
    lea s_sub8_rsp(%rip),%rsi; call emits; jmp 6f
5:  lea s_prolog_head(%rip),%rsi; call emits
    call emit_saved_pushes # rax=k
    push %rax; lea s_subframe(%rip),%rsi; call emits; pop %rax
    # frame size: default 1016/1024, enlarged for many/large composite slots
    mov %rax,%rcx
    mov maxslot(%rip),%rax; add $8,%rax; shl $3,%rax
    add $15,%rax; and $-16,%rax
    test $1,%rcx; jz 1f
    cmp $1016,%rax; jae 11f; mov $1016,%rax; jmp 2f
11: add $8,%rax; jmp 2f
1:  cmp $1024,%rax; jae 2f; mov $1024,%rax
2:  call emitnum; lea s_rsp_nl(%rip),%rsi; call emits
6:
    # pad to original prolog end: prolog_pos + prolog_len
    mov prolog_pos(%rip),%rax; add prolog_len(%rip),%rax; sub outpos(%rip),%rax
    test %rax,%rax; jle 8f
    push %rax; lea s_hash(%rip),%rsi; call emits; pop %rax; sub $2,%rax
3:  test %rax,%rax; jle 4f; push %rax; lea s_space(%rip),%rsi; call emits; pop %rax; dec %rax; jmp 3b
4:  lea s_nl(%rip),%rsi; call emits
8:  pop %rax; pop %rax; mov %rax,outpos(%rip)
9:  ret


# decls: structs/enums 128 x 512B: name ptr,len,count, 8x(ptr,len,type,aux)
# 280 nparams/nargs 288 base template 296 kind(0 concrete 1 template
# 2 instantiation) 304 size 312 enum payload size 320 param names x4
# 384 instantiation args x4 (kind,aux) 448 size-visiting flag
find_decl: # rax ptr rdx len, decl_base/decl_count -> rax idx or -1
    push %rbx; push %r12; push %r13; mov %rax,%r12; mov %rdx,%r13; xor %rbx,%rbx
1:  cmp decl_count(%rip),%rbx; jae 9f
    mov decl_base(%rip),%rsi; mov %rbx,%rax; shl $9,%rax; add %rax,%rsi
    cmp 8(%rsi),%r13; jne 8f; mov (%rsi),%rdi; xor %rcx,%rcx
2:  cmp %r13,%rcx; jae 7f; mov (%r12,%rcx),%al; cmp %al,(%rdi,%rcx); jne 8f; inc %rcx; jmp 2b
7:  mov %rbx,%rax; jmp 10f
8:  inc %rbx; jmp 1b
9:  mov $-1,%rax
10: pop %r13; pop %r12; pop %rbx; ret
find_struct:
    lea structs(%rip),%rcx; mov %rcx,decl_base(%rip)
    mov structcount(%rip),%rcx; mov %rcx,decl_count(%rip); jmp find_decl
find_enum:
    lea enums(%rip),%rcx; mov %rcx,decl_base(%rip)
    mov enumcount(%rip),%rcx; mov %rcx,decl_count(%rip); jmp find_decl
decl_entry: # rax idx, decl_base -> rax entry
    shl $9,%rax; add decl_base(%rip),%rax; ret
struct_entry:
    lea structs(%rip),%rcx; mov %rcx,decl_base(%rip); jmp decl_entry
enum_entry:
    lea enums(%rip),%rcx; mov %rcx,decl_base(%rip); jmp decl_entry
decl_entry_for: # rdi kind rsi aux -> rax entry
    mov %rsi,%rax; cmp $7,%rdi; je enum_entry
    cmp $31,%rdi; je enum_entry; cmp $32,%rdi; je enum_entry
    jmp struct_entry
intern_type: # rdi kind rsi a0k rdx a0aux rcx a1k r8 a1aux -> rax id>=1
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,%r12; mov %rsi,%r13; mov %rdx,%r14; mov %rcx,%r15
    push %r8; xor %rbx,%rbx
1:  cmp poolcount(%rip),%rbx; jae 2f
    lea typepool(%rip),%rax; mov %rbx,%rcx; shl $6,%rcx; add %rcx,%rax
    cmp %r12,(%rax); jne 8f; cmp %r13,8(%rax); jne 8f
    cmp %r14,16(%rax); jne 8f; cmp %r15,24(%rax); jne 8f
    mov (%rsp),%rcx; cmp %rcx,32(%rax); jne 8f
    mov intern_x1(%rip),%rcx; cmp %rcx,40(%rax); jne 8f
    mov intern_x2(%rip),%rcx; cmp %rcx,48(%rax); jne 8f
    lea 1(%rbx),%rax; jmp 9f
8:  inc %rbx; jmp 1b
2:  cmp $512,%rbx; jae die
    lea typepool(%rip),%rax; mov %rbx,%rcx; shl $6,%rcx; add %rcx,%rax
    mov %r12,(%rax); mov %r13,8(%rax); mov %r14,16(%rax)
    mov %r15,24(%rax); mov (%rsp),%rcx; mov %rcx,32(%rax)
    mov intern_x1(%rip),%rcx; mov %rcx,40(%rax)
    mov intern_x2(%rip),%rcx; mov %rcx,48(%rax)
    incq poolcount(%rip); lea 1(%rbx),%rax
9:  movq $0,intern_x1(%rip); movq $0,intern_x2(%rip)
    pop %r8; pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx; ret
pool_arg: # rdi aux rsi idx -> rax kind rdx aux (0,0 if aux=0)
    test %rdi,%rdi; jz 9f
    lea typepool(%rip),%rax; dec %rdi; shl $6,%rdi; add %rdi,%rax
    test %rsi,%rsi; jnz 1f; mov 16(%rax),%rdx; mov 8(%rax),%rax; ret
1:  mov 32(%rax),%rdx; mov 24(%rax),%rax; ret
9:  xor %eax,%eax; xor %edx,%edx; ret
compute_decl_size: # rdi which rsi idx -> rax size (cached at 304)
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx; push %r12
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    mov %rsi,%rax; test %rdi,%rdi; jnz 1f; call struct_entry; jmp 2f
1:  call enum_entry
2:  mov %rax,-24(%rbp); cmpq $0,304(%rax); je 3f; mov 304(%rax),%rax; jmp 99f
3:  cmpq $0,448(%rax); jne die_type; movq $1,448(%rax)
    movq $0,-32(%rbp); xor %rbx,%rbx
4:  mov -24(%rbp),%rax; cmp 16(%rax),%rbx; jae 5f
    lea 24(%rax),%rsi; mov %rbx,%rax; shl $5,%rax; add %rax,%rsi
    cmpq $0,16(%rsi); je 41f
    mov 16(%rsi),%rax; mov 24(%rsi),%rdi; push %rbx; call type_size; pop %rbx
    cmpq $0,-8(%rbp); jne 42f; add %rax,-32(%rbp); jmp 41f
42: cmp -32(%rbp),%rax; jbe 41f; mov %rax,-32(%rbp)
41: inc %rbx; jmp 4b
5:  mov -24(%rbp),%rax; movq $0,448(%rax)
    cmpq $0,-8(%rbp); jne 6f
    mov -32(%rbp),%rax; test %rax,%rax; jnz 51f; mov $1,%rax; mov %rax,-32(%rbp)
51: mov -24(%rbp),%rcx; mov %rax,304(%rcx); jmp 99f
6:  cmpq $0,-32(%rbp); jne 61f; movq $1,-32(%rbp)
61: mov -24(%rbp),%rcx; mov -32(%rbp),%rax; mov %rax,312(%rcx)
    inc %rax; mov %rax,304(%rcx)
99: pop %r12; pop %rbx; leave; ret
type_size: # rax kind, rdi aux -> rax slots
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov %rax,-8(%rbp); mov %rdi,-16(%rbp)
    incq size_depth(%rip); cmpq $64,size_depth(%rip); ja die_type
    cmpq $6,-8(%rbp); je 6f; cmpq $7,-8(%rbp); je 7f
    cmpq $9,-8(%rbp); je 9f; cmpq $10,-8(%rbp); je 10f
    cmpq $8,-8(%rbp); je 8f; cmpq $21,-8(%rbp); je 8f
    cmpq $22,-8(%rbp); je 8f; cmpq $23,-8(%rbp); je 8f
    cmpq $24,-8(%rbp); je 8f; cmpq $25,-8(%rbp); je 8f
    cmpq $33,-8(%rbp); je 33f; cmpq $49,-8(%rbp); je 33f
    cmpq $3,-8(%rbp); je 34f
    mov $1,%rax; jmp 99f
34: mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg; cmp $1,%rax; jl 341f; jmp 99f
341: mov $1,%rax; jmp 99f
33: mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call subst_type
    cmp -8(%rbp),%rax; jne 331f
    cmp -16(%rbp),%rdx; je 8b
331: mov %rdx,%rdi; call type_size; jmp 99f
8:  mov $2,%rax; jmp 99f
6:  xor %rdi,%rdi; mov -16(%rbp),%rsi; call compute_decl_size; jmp 99f
7:  mov $1,%rdi; mov -16(%rbp),%rsi; call compute_decl_size; jmp 99f
9:  cmpq $0,-16(%rbp); je 8b
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    test %rax,%rax; jz 8b; mov %rdx,%rdi; call type_size; inc %rax; jmp 99f
10: cmpq $0,-16(%rbp); je 8b
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    test %rax,%rax; jz 101f; mov %rdx,%rdi; call type_size; jmp 102f
101: mov $1,%rax
102: mov %rax,-24(%rbp)
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg
    test %rax,%rax; jz 103f; mov %rdx,%rdi; call type_size; jmp 104f
103: mov $1,%rax
104: cmp -24(%rbp),%rax; jae 105f; mov -24(%rbp),%rax
105: inc %rax
99: decq size_depth(%rip); leave; ret
member_info: # rdi entry rsi idx -> member_type/aux/off/size
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); movq $0,member_off(%rip)
    xor %rbx,%rbx
1:  cmp -16(%rbp),%rbx; jae 2f
    mov -8(%rbp),%rax; lea 24(%rax),%rsi; mov %rbx,%rax; shl $5,%rax; add %rax,%rsi
    cmpq $0,16(%rsi); je 11f
    mov 16(%rsi),%rax; mov 24(%rsi),%rdi; push %rbx; call type_size; pop %rbx
    add %rax,member_off(%rip)
11: inc %rbx; jmp 1b
2:  mov -8(%rbp),%rax; lea 24(%rax),%rsi; mov -16(%rbp),%rax; shl $5,%rax; add %rax,%rsi
    mov 16(%rsi),%rax; mov %rax,member_type(%rip)
    mov 24(%rsi),%rax; mov %rax,member_aux(%rip)
    cmpq $0,member_type(%rip); jne 3f; movq $0,member_size(%rip); jmp 9f
3:  mov member_type(%rip),%rax; mov member_aux(%rip),%rdi; call type_size
    mov %rax,member_size(%rip)
9:  pop %rbx; leave; ret
find_member: # rax decl entry, rsi name ptr, rdx len -> rax idx or -1
    push %rbx; push %r12; push %r13; push %r14
    mov %rax,%r12; mov %rsi,%r13; mov %rdx,%r14; xor %rbx,%rbx
1:  cmp 16(%r12),%rbx; jae 9f
    lea 24(%r12),%rsi; mov %rbx,%rax; shl $5,%rax; add %rax,%rsi
    cmp 8(%rsi),%r14; jne 8f; mov (%rsi),%rdi; xor %rcx,%rcx
2:  cmp %r14,%rcx; jae 7f; mov (%r13,%rcx),%al; cmp %al,(%rdi,%rcx); jne 8f; inc %rcx; jmp 2b
7:  push %rdx; push %r8
    mov 456(%r12),%rax; mov %rax,%rcx; and $255,%rcx
    mov $1,%rdx; mov %rbx,%r8
71: test %r8,%r8; jz 72f; shl $1,%rdx; dec %r8; jmp 71b
72: test %rdx,%rcx; jz 73f
    shr $8,%rax; push %rax; mov pos(%rip),%rdi; call origin_at; pop %rcx
    cmp %rcx,%rax; jne die_priv
73: pop %r8; pop %rdx
    mov %r12,%rdi; mov %rbx,%rsi; push %rbx; call member_info; pop %rbx
    mov %rbx,%rax; jmp 10f
8:  inc %rbx; jmp 1b
9:  mov $-1,%rax
10: pop %r14; pop %r13; pop %r12; pop %rbx; ret
type_has_param: # rdi kind rsi aux -> rax 1/0
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    cmp $13,%rdi; je 8f
    cmp $16,%rdi; je 8f; cmp $17,%rdi; je 8f
    cmp $9,%rdi; je 9f; cmp $10,%rdi; je 10f
    cmp $6,%rdi; je 6f; cmp $7,%rdi; je 6f
    cmp $11,%rdi; je 6f; cmp $12,%rdi; je 6f
    cmp $31,%rdi; je 6f; cmp $32,%rdi; je 6f
    cmp $33,%rdi; je 33f; cmp $34,%rdi; je 33f; cmp $35,%rdi; je 33f
    cmp $36,%rdi; je 33f; cmp $37,%rdi; je 33f; cmp $49,%rdi; je 38f
    cmp $3,%rdi; je 39f; cmp $51,%rdi; je 39f; cmp $52,%rdi; je 39f
    xor %eax,%eax; jmp 99f
39: mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg; cmp $0,%rax; jl 8f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call type_has_param; jmp 99f
38: mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call type_has_param
    test %rax,%rax; jnz 99f
    lea typepool(%rip),%rax; mov -16(%rbp),%rcx; dec %rcx; shl $6,%rcx
    add %rcx,%rax; mov 40(%rax),%rdi; mov 48(%rax),%rsi
    call type_has_param; jmp 99f
33: mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call type_has_param; jmp 99f
8:  mov $1,%rax; jmp 99f
9:  mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call type_has_param; jmp 99f
10: mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call type_has_param
    test %rax,%rax; jnz 99f
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call type_has_param; jmp 99f
6:  mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call decl_entry_for
    cmpq $2,296(%rax); jne 61f
    mov %rax,-24(%rbp); xor %rbx,%rbx
62: cmp 280(%rax),%rbx; jae 61f
    lea 384(%rax),%rcx; mov %rbx,%rdx; shl $4,%rdx; add %rdx,%rcx
    mov (%rcx),%rdi; mov 8(%rcx),%rsi; push %rbx; call type_has_param; pop %rbx
    test %rax,%rax; jnz 99f
    mov -24(%rbp),%rax; inc %rbx; jmp 62b
61: xor %eax,%eax
99: pop %rbx; leave; ret
subst_type: # rdi kind rsi aux -> rax kind rdx aux (subst_* context)
    push %rbp; mov %rsp,%rbp; sub $160,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    cmp $13,%rdi; je 13f
    cmp $16,%rdi; je 161f; cmp $17,%rdi; je 171f
    cmp $18,%rdi; je 18f; cmp $19,%rdi; je 18f; cmp $20,%rdi; je 18f
    cmp $33,%rdi; je 33f; cmp $34,%rdi; je 33f; cmp $35,%rdi; je 33f
    cmp $49,%rdi; je subst_gat
    cmp $3,%rdi; je subst_arr; cmp $51,%rdi; je subst_arr; cmp $52,%rdi; je subst_arr
    cmp $36,%rdi; je subst_ptr; cmp $37,%rdi; je subst_ptr
    cmp $9,%rdi; je 9f; cmp $10,%rdi; je 10f
    cmp $6,%rdi; je 6f; cmp $7,%rdi; je 6f
    cmp $11,%rdi; je 6f; cmp $12,%rdi; je 6f
    cmp $31,%rdi; je 6f; cmp $32,%rdi; je 6f
    mov -8(%rbp),%rax; mov -16(%rbp),%rdx; jmp 99f
18: cmpq $0,subst_self_kind(%rip); je 61f
    cmpq $18,-8(%rbp); jne 181f
    mov subst_self_kind(%rip),%rax; mov subst_self_aux(%rip),%rdx; jmp 99f
181: mov subst_self_kind(%rip),%rdi
    xor %rsi,%rsi; cmpq $20,-8(%rbp); jne 182f; mov $1,%rsi
182: call tr_ref_kind; test %rax,%rax; jz die_trait
    mov subst_self_aux(%rip),%rdx; jmp 99f
33: # projection pool: a0 base kind/aux, a1 name ptr/len
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-24(%rbp); mov %rdx,-32(%rbp)
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov -24(%rbp),%rdi; mov -32(%rbp),%rsi; call subst_type
    mov %rax,-24(%rbp); mov %rdx,-32(%rbp)
    cmp $13,%rax; je 331f; cmp $18,%rax; je 331f
    mov $-1,%rdi; mov -24(%rbp),%rsi; mov -32(%rbp),%rdx
    mov -40(%rbp),%rcx; mov -48(%rbp),%r8; call tr_assoc_lookup
    test %rax,%rax; jz die_trait; cmp $2,%rax; je 331f
    cmpq $33,-8(%rbp); jne 332f
    mov assoc_out_kind(%rip),%rax; mov assoc_out_aux(%rip),%rdx; jmp 99f
332: cmpq $33,assoc_out_kind(%rip); jne 333f
    mov -8(%rbp),%rax; mov assoc_out_aux(%rip),%rdx; jmp 99f
333: mov assoc_out_kind(%rip),%rdi
    xor %rsi,%rsi; cmpq $35,-8(%rbp); jne 334f; mov $1,%rsi
334: call tr_ref_kind; test %rax,%rax; jz die_trait
    mov assoc_out_aux(%rip),%rdx; jmp 99f
331: mov $33,%rdi; mov -24(%rbp),%rsi; mov -32(%rbp),%rdx
    mov -40(%rbp),%rcx; mov -48(%rbp),%r8; call intern_type
    mov %rax,%rdx; mov -8(%rbp),%rax; jmp 99f
subst_arr: # kind3/40/41 pool a0 elem, a1 len
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-24(%rbp); mov %rdx,-32(%rbp)
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg; mov %rax,-40(%rbp)
    mov -24(%rbp),%rdi; mov -32(%rbp),%rsi; call subst_type
    mov %rax,-24(%rbp); mov %rdx,-32(%rbp)
    cmpq $0,-40(%rbp); jge 341f
    mov -40(%rbp),%rcx; neg %rcx; dec %rcx; cmp $4,%rcx; jae 341f
    lea subst_kind(%rip),%rax; cmpq $50,(%rax,%rcx,8); jne 341f
    lea subst_aux(%rip),%rax; mov (%rax,%rcx,8),%rax; test %rax,%rax; jz 341f; mov %rax,-40(%rbp)
341: mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov -32(%rbp),%rdx; mov -40(%rbp),%rcx; xor %r8,%r8; call intern_type
    mov %rax,%rdx; mov -8(%rbp),%rax; jmp 99f
subst_gat: # kind38 pool: a0 base, a1 name, x1/x2 GAT arg
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-24(%rbp); mov %rdx,-32(%rbp)
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    lea typepool(%rip),%rax; mov -16(%rbp),%rcx; dec %rcx; shl $6,%rcx
    add %rcx,%rax; mov 40(%rax),%rcx; mov %rcx,-56(%rbp)
    mov 48(%rax),%rcx; mov %rcx,-64(%rbp)
    mov -24(%rbp),%rdi; mov -32(%rbp),%rsi; call subst_type
    mov %rax,-24(%rbp); mov %rdx,-32(%rbp)
    mov -56(%rbp),%rdi; mov -64(%rbp),%rsi; call subst_type
    mov %rax,-56(%rbp); mov %rdx,-64(%rbp)
    cmpq $13,-24(%rbp); je subst_gat_defer
    cmpq $18,-24(%rbp); je subst_gat_defer
    movq $2,gat_pkind(%rip)
    mov $-1,%rdi; mov -24(%rbp),%rsi; mov -32(%rbp),%rdx
    mov -40(%rbp),%rcx; mov -48(%rbp),%r8; call tr_assoc_lookup
    test %rax,%rax; jz die_trait; cmp $2,%rax; je subst_gat_defer
    mov assoc_out_kind(%rip),%rdi; mov assoc_out_aux(%rip),%rsi
    mov gat_slot(%rip),%rdx; mov -56(%rbp),%rcx; mov -64(%rbp),%r8
    call gat_subst_binding
    jmp 99f
subst_gat_defer:
    mov -56(%rbp),%rax; mov %rax,intern_x1(%rip)
    mov -64(%rbp),%rax; mov %rax,intern_x2(%rip)
    mov $49,%rdi; mov -24(%rbp),%rsi; mov -32(%rbp),%rdx
    mov -40(%rbp),%rcx; mov -48(%rbp),%r8; call intern_type
    mov %rax,%rdx; mov $49,%rax; jmp 99f
subst_ptr: # recurse pointee, re-intern same ptr kind
    cmpq $0,-16(%rbp); je subst_ptr_id
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call subst_type
    mov %rax,-24(%rbp); mov %rdx,-32(%rbp)
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov -32(%rbp),%rdx
    xor %rcx,%rcx; xor %r8,%r8; call intern_type
    mov %rax,%rdx; mov -8(%rbp),%rax; jmp 99f
subst_ptr_id:
    mov -8(%rbp),%rax; mov -16(%rbp),%rdx; jmp 99f
13: cmp subst_n(%rip),%rsi; jae 131f
    lea subst_kind(%rip),%rax; mov (%rax,%rsi,8),%rax; test %rax,%rax; jz 131f
    lea subst_aux(%rip),%rdx; mov (%rdx,%rsi,8),%rdx; jmp 99f
131: mov $13,%rax; mov -16(%rbp),%rdx; jmp 99f
161: cmp subst_n(%rip),%rsi; jae 131f
    lea subst_kind(%rip),%rax; mov (%rax,%rsi,8),%rax; test %rax,%rax; jz 131f
    lea subst_aux(%rip),%rdx; mov (%rdx,%rsi,8),%rdx
    cmp $6,%rax; jne 162f; mov $11,%rax; jmp 99f
162: cmp $7,%rax; jne 1620f; mov $31,%rax; jmp 99f
1620: cmp $13,%rax; jne 1623f; mov $16,%rax; jmp 99f
1623: cmp $33,%rax; jne 1624f; mov $34,%rax; jmp 99f
1624: cmp $28,%rax; jne 1621f; mov $29,%rax; jmp 99f
1621: cmp $2,%rax; jne 1622f; mov $26,%rax; jmp 99f
1622: mov $4,%rax; jmp 99f
171: cmp subst_n(%rip),%rsi; jae 131f
    lea subst_kind(%rip),%rax; mov (%rax,%rsi,8),%rax; test %rax,%rax; jz 131f
    lea subst_aux(%rip),%rdx; mov (%rdx,%rsi,8),%rdx
    cmp $6,%rax; jne 172f; mov $12,%rax; jmp 99f
172: cmp $7,%rax; jne 1720f; mov $32,%rax; jmp 99f
1720: cmp $13,%rax; jne 1723f; mov $17,%rax; jmp 99f
1723: cmp $33,%rax; jne 1724f; mov $35,%rax; jmp 99f
1724: cmp $28,%rax; jne 1721f; mov $30,%rax; jmp 99f
1721: cmp $2,%rax; jne 1722f; mov $27,%rax; jmp 99f
1722: mov $5,%rax; jmp 99f
9:  cmpq $0,-16(%rbp); je 91f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call subst_type
    mov %rax,-24(%rbp); mov %rdx,-32(%rbp)
    mov $9,%rdi; mov -24(%rbp),%rsi; mov -32(%rbp),%rdx
    xor %rcx,%rcx; xor %r8,%r8; call intern_type
    mov %rax,%rdx; mov $9,%rax; jmp 99f
91: mov $9,%rax; xor %edx,%edx; jmp 99f
10: cmpq $0,-16(%rbp); je 101f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call subst_type
    mov %rax,-24(%rbp); mov %rdx,-32(%rbp)
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call subst_type
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov $10,%rdi; mov -24(%rbp),%rsi; mov -32(%rbp),%rdx
    mov -40(%rbp),%rcx; mov -48(%rbp),%r8; call intern_type
    mov %rax,%rdx; mov $10,%rax; jmp 99f
101: mov $10,%rax; xor %edx,%edx; jmp 99f
6:  mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call decl_entry_for
    cmpq $2,296(%rax); jne 61f
    mov %rax,-24(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call type_has_param
    test %rax,%rax; jz 61f
    xor %rbx,%rbx
62: mov -24(%rbp),%rax; cmp 280(%rax),%rbx; jae 63f
    lea 384(%rax),%rcx; mov %rbx,%rdx; shl $4,%rdx; add %rdx,%rcx
    mov (%rcx),%rdi; mov 8(%rcx),%rsi; push %rbx; call subst_type; pop %rbx
    lea -96(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -128(%rbp),%rcx; mov %rdx,(%rcx,%rbx,8)
    inc %rbx; jmp 62b
63: mov -24(%rbp),%rax; mov 280(%rax),%rax; mov %rax,inst_n(%rip)
    xor %rbx,%rbx
64: cmp inst_n(%rip),%rbx; jae 65f
    lea -96(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    lea inst_kind(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -128(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    lea inst_aux(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; jmp 64b
65: xor %rdi,%rdi; cmpq $7,-8(%rbp); je 651f
    cmpq $31,-8(%rbp); je 651f; cmpq $32,-8(%rbp); jne 66f
651: mov $1,%rdi
66: mov -24(%rbp),%rax; mov 288(%rax),%rsi; call instantiate
    mov %rax,%rdx; mov -8(%rbp),%rax; jmp 99f
61: mov -8(%rbp),%rax; mov -16(%rbp),%rdx
99: pop %rbx; leave; ret
instantiate: # rdi which rsi template idx, args inst_* -> rax decl idx
    push %rbp; mov %rsp,%rbp; sub $192,%rsp; push %rbx; push %r12
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    # dedup
    xor %rbx,%rbx
1:  cmpq $0,-8(%rbp); jne 11f; cmp structcount(%rip),%rbx; jae 2f; jmp 12f
11: cmp enumcount(%rip),%rbx; jae 2f
12: mov %rbx,%rax; cmpq $0,-8(%rbp); jne 13f; call struct_entry; jmp 14f
13: call enum_entry
14: cmpq $2,296(%rax); jne 19f
    mov -16(%rbp),%rcx; cmp %rcx,288(%rax); jne 19f
    mov inst_n(%rip),%rcx; cmp %rcx,280(%rax); jne 19f
    mov %rax,-24(%rbp); xor %r12,%r12
15: cmp inst_n(%rip),%r12; jae 16f
    mov -24(%rbp),%rax; lea 384(%rax),%rcx; mov %r12,%rdx; shl $4,%rdx; add %rdx,%rcx
    lea inst_kind(%rip),%rdx; mov (%rdx,%r12,8),%rdx; cmp %rdx,(%rcx); jne 19f
    lea inst_aux(%rip),%rdx; mov (%rdx,%r12,8),%rdx; cmp %rdx,8(%rcx); jne 19f
    inc %r12; jmp 15b
16: mov %rbx,%rax; jmp 99f
19: inc %rbx; jmp 1b
2:  cmpq $0,-8(%rbp); jne 21f
    mov structcount(%rip),%rbx; cmp $128,%rbx; jae die
    incq structcount(%rip); jmp 22f
21: mov enumcount(%rip),%rbx; cmp $128,%rbx; jae die
    incq enumcount(%rip)
22: mov %rbx,-32(%rbp)
    mov -16(%rbp),%rax; cmpq $0,-8(%rbp); jne 23f; call struct_entry; jmp 24f
23: call enum_entry
24: mov %rax,%rsi
    mov %rbx,%rax; cmpq $0,-8(%rbp); jne 25f; call struct_entry; jmp 26f
25: call enum_entry
26: mov %rax,-24(%rbp); mov %rax,%rdi; mov 456(%rsi),%rax; mov %rax,-48(%rbp)
    mov $35,%rcx; cld; rep movsq
    mov -24(%rbp),%rax; mov -48(%rbp),%rcx; mov %rcx,456(%rax)
    mov -24(%rbp),%rax
    movq $2,296(%rax); mov -16(%rbp),%rcx; mov %rcx,288(%rax)
    mov inst_n(%rip),%rcx; mov %rcx,280(%rax)
    movq $0,304(%rax); movq $0,312(%rax); movq $0,448(%rax)
    xor %rbx,%rbx
27: cmp inst_n(%rip),%rbx; jae 28f
    mov -24(%rbp),%rax; lea 384(%rax),%rcx; mov %rbx,%rdx; shl $4,%rdx; add %rdx,%rcx
    lea inst_kind(%rip),%rdx; mov (%rdx,%rbx,8),%rdx; mov %rdx,(%rcx)
    lea inst_aux(%rip),%rdx; mov (%rdx,%rbx,8),%rdx; mov %rdx,8(%rcx)
    inc %rbx; jmp 27b
28: # save subst context, set to inst args, substitute members
    mov subst_n(%rip),%rax; mov %rax,-40(%rbp); xor %rbx,%rbx
281: cmp $4,%rbx; jae 282f
    lea subst_kind(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    lea -80(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    lea subst_aux(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    lea -112(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; jmp 281b
282: mov inst_n(%rip),%rax; mov %rax,subst_n(%rip); xor %rbx,%rbx
283: cmp $4,%rbx; jae 284f
    lea inst_kind(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    lea subst_kind(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea inst_aux(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    lea subst_aux(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; jmp 283b
284: xor %rbx,%rbx
29: mov -24(%rbp),%rax; cmp 16(%rax),%rbx; jae 30f
    lea 24(%rax),%rcx; mov %rbx,%rdx; shl $5,%rdx; add %rdx,%rcx
    cmpq $0,16(%rcx); je 291f
    mov 16(%rcx),%rdi; mov 24(%rcx),%rsi; push %rbx; call subst_type; pop %rbx
    mov -24(%rbp),%rcx; lea 24(%rcx),%rcx; mov %rbx,%rsi; shl $5,%rsi; add %rsi,%rcx
    mov %rax,16(%rcx); mov %rdx,24(%rcx)
291: inc %rbx; jmp 29b
30: mov -40(%rbp),%rax; mov %rax,subst_n(%rip); xor %rbx,%rbx
301: cmp $4,%rbx; jae 302f
    lea -80(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    lea subst_kind(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -112(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    lea subst_aux(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; jmp 301b
302: mov -8(%rbp),%rdi; mov -32(%rbp),%rsi; call compute_decl_size
    mov -32(%rbp),%rax
99: pop %r12; pop %rbx; leave; ret
types_compat: # rdi expk rsi expa rdx actk rcx acta -> rax 1/0
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    cmpq $0,-8(%rbp); je 8f; cmpq $0,-24(%rbp); je 8f
    mov -8(%rbp),%rax; cmp -24(%rbp),%rax; je tc_same
    cmpq $49,-8(%rbp); je tc_gat_exp
    cmpq $49,-24(%rbp); je tc_gat_act
    cmpq $33,-8(%rbp); je tc_gat_exp
    # &mut T coerces to &T (step36: drop(&mut self) calling &T helpers)
    cmpq $33,-8(%rbp); je tc_proj; cmpq $34,-8(%rbp); je tc_proj
    cmpq $35,-8(%rbp); je tc_proj
    cmpq $33,-24(%rbp); je 9f; cmpq $34,-24(%rbp); je 9f
    cmpq $35,-24(%rbp); je 9f
    cmpq $31,-8(%rbp); jne tc_m0; cmpq $32,-24(%rbp); je 6f; jmp 9f
tc_m0: cmpq $11,-8(%rbp); jne tc_m1; cmpq $12,-24(%rbp); je 6f; jmp 9f
tc_proj: mov -8(%rbp),%rax; cmp -24(%rbp),%rax; jne 9f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov -32(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    cmp -40(%rbp),%rax; jne 9f; cmp -48(%rbp),%rdx; jne 9f
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov -32(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rdx,%rcx; mov %rax,%rdx; mov -40(%rbp),%rdi; mov -48(%rbp),%rsi
    call tr_name_eq; leave; ret
tc_gat_exp:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call subst_type
    cmp -8(%rbp),%rax; jne tc_gat_exp2
    cmp -16(%rbp),%rdx; jne tc_gat_exp2
    # deferred generic/Self projection: shape checked at instantiation
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    cmp $13,%rax; je 8f; cmp $18,%rax; je 8f; jmp 9f
tc_gat_exp2:
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx; mov -32(%rbp),%rcx
    call types_compat; leave; ret
tc_gat_act:
    mov -24(%rbp),%rdi; mov -32(%rbp),%rsi; call subst_type
    cmp -24(%rbp),%rax; jne tc_gat_act2
    cmp -32(%rbp),%rdx; jne tc_gat_act2
    mov -32(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    cmp $13,%rax; je 8f; cmp $18,%rax; je 8f; jmp 9f
tc_gat_act2:
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi
    mov -40(%rbp),%rdx; mov -48(%rbp),%rcx
    call types_compat; leave; ret
tc_m1: cmpq $4,-8(%rbp); jne tc_m2; cmpq $5,-24(%rbp); je 8f; jmp 9f
tc_m2: cmpq $26,-8(%rbp); jne tc_m21; cmpq $27,-24(%rbp); je 8f; jmp 9f
tc_m21: cmpq $29,-8(%rbp); jne tc_m22; cmpq $30,-24(%rbp); je 8f; jmp 9f
tc_m22: cmpq $51,-8(%rbp); jne tc_m3; cmpq $52,-24(%rbp); jne 9f
    mov -16(%rbp),%rax; cmp -32(%rbp),%rax; je 8f; jmp 9f
tc_m3: cmpq $36,-8(%rbp); jne tc_m4; cmpq $37,-24(%rbp); jne 9f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov -32(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    cmp -40(%rbp),%rax; jne 9f; cmp -48(%rbp),%rdx; je 8f; jmp 9f
tc_m4: cmpq $16,-8(%rbp); jne 9f; cmpq $17,-24(%rbp); jne 9f
    mov -16(%rbp),%rax; cmp -32(%rbp),%rax; je 8f; jmp 9f
tc_same:
    cmpq $9,-8(%rbp); je 91f; cmpq $10,-8(%rbp); je 92f
    cmpq $21,-8(%rbp); je 65f; cmpq $22,-8(%rbp); je 65f
    cmpq $23,-8(%rbp); je 65f; cmpq $24,-8(%rbp); je 65f
    cmpq $25,-8(%rbp); je 65f
    cmpq $6,-8(%rbp); je 6f; cmpq $7,-8(%rbp); je 6f
    cmpq $11,-8(%rbp); je 6f; cmpq $12,-8(%rbp); je 6f
    cmpq $31,-8(%rbp); je 6f; cmpq $32,-8(%rbp); je 6f
    cmpq $36,-8(%rbp); je 65f; cmpq $37,-8(%rbp); je 65f
    cmpq $3,-8(%rbp); je 65f; cmpq $51,-8(%rbp); je 65f; cmpq $52,-8(%rbp); je 65f
    jmp 8f
65: mov -16(%rbp),%rax; cmp -32(%rbp),%rax; je 8f; jmp 9f
6:  mov -16(%rbp),%rax; cmp -32(%rbp),%rax; je 8f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call decl_entry_for; mov %rax,-40(%rbp)
    mov -24(%rbp),%rdi; mov -32(%rbp),%rsi; call decl_entry_for; mov %rax,-48(%rbp)
    cmpq $1,296(%rax); jne 61f
    mov -40(%rbp),%rax; mov 288(%rax),%rax; cmp -32(%rbp),%rax; je 8f
61: mov -40(%rbp),%rax; cmpq $1,296(%rax); jne 9f
    mov -48(%rbp),%rax; mov 288(%rax),%rax; cmp -16(%rbp),%rax; je 8f; jmp 9f
91: cmpq $0,-16(%rbp); je 8f; cmpq $0,-32(%rbp); je 8f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov -32(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rdx,%rcx; mov %rax,%rdx; mov -40(%rbp),%rdi; mov -48(%rbp),%rsi
    call types_compat; leave; ret
92: cmpq $0,-16(%rbp); je 8f; cmpq $0,-32(%rbp); je 8f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov -32(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rdx,%rcx; mov %rax,%rdx; mov -40(%rbp),%rdi; mov -48(%rbp),%rsi
    call types_compat; test %rax,%rax; jz 9f
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov -32(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rdx,%rcx; mov %rax,%rdx; mov -40(%rbp),%rdi; mov -48(%rbp),%rsi
    call types_compat; leave; ret
8:  mov $1,%rax; leave; ret
9:  xor %eax,%eax; leave; ret
unify_type: # rdi patk rsi pata rdx actk rcx acta -> rax 1/0 (subst slots)
    push %rbp; mov %rsp,%rbp; sub $96,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    cmpq $13,-8(%rbp); je 13f
    cmpq $16,-8(%rbp); je 161f; cmpq $17,-8(%rbp); je 171f
    cmpq $33,-8(%rbp); je 33f; cmpq $34,-8(%rbp); je 33f
    cmpq $35,-8(%rbp); je 33f
    cmpq $0,-24(%rbp); je 8f; cmpq $0,-8(%rbp); je 8f
    # &mut actual unifies with & pattern (same aux checked below)
    cmpq $11,-8(%rbp); jne 201f; cmpq $12,-24(%rbp); jne 201f
    movq $11,-24(%rbp); jmp 202f
201: cmpq $31,-8(%rbp); jne 203f; cmpq $32,-24(%rbp); jne 203f
    movq $31,-24(%rbp); jmp 202f
203: cmpq $4,-8(%rbp); jne 204f; cmpq $5,-24(%rbp); jne 204f
    movq $4,-24(%rbp); jmp 202f
204: cmpq $26,-8(%rbp); jne 205f; cmpq $27,-24(%rbp); jne 205f
    movq $26,-24(%rbp); jmp 202f
205: cmpq $29,-8(%rbp); jne 206f; cmpq $30,-24(%rbp); jne 206f
    movq $29,-24(%rbp); jmp 202f
206: cmpq $36,-8(%rbp); jne 202f; cmpq $37,-24(%rbp); jne 202f
    cmpq $51,-8(%rbp); jne 207f; cmpq $52,-24(%rbp); jne 207f; movq $51,-24(%rbp); jmp 202f
207:
    movq $36,-24(%rbp)
202:
    mov -8(%rbp),%rax; cmp -24(%rbp),%rax; jne 9f
    cmpq $9,-8(%rbp); je 91f; cmpq $10,-8(%rbp); je 92f
    cmpq $21,-8(%rbp); je 65f; cmpq $22,-8(%rbp); je 65f
    cmpq $23,-8(%rbp); je 65f; cmpq $24,-8(%rbp); je 65f
    cmpq $25,-8(%rbp); je 65f
    cmpq $6,-8(%rbp); je 6f; cmpq $7,-8(%rbp); je 6f
    cmpq $11,-8(%rbp); je 6f; cmpq $12,-8(%rbp); je 6f
    cmpq $31,-8(%rbp); je 6f; cmpq $32,-8(%rbp); je 6f
    cmpq $36,-8(%rbp); je unify_ptr; cmpq $37,-8(%rbp); je unify_ptr
    cmpq $3,-8(%rbp); je unify_arr; cmpq $51,-8(%rbp); je unify_arr; cmpq $52,-8(%rbp); je unify_arr
    jmp 8f
65: mov -16(%rbp),%rax; cmp -32(%rbp),%rax; je 8f; jmp 9f
unify_arr:
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov -32(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rdx,%rcx; mov %rax,%rdx; mov -40(%rbp),%rdi; mov -48(%rbp),%rsi
    call unify_type; test %rax,%rax; jz 9f
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg; mov %rax,-40(%rbp)
    mov -32(%rbp),%rdi; mov $1,%rsi; call pool_arg; mov %rax,-48(%rbp)
    cmpq $0,-40(%rbp); jge 241f
    mov -40(%rbp),%rcx; neg %rcx; dec %rcx; cmp $4,%rcx; jae 9f
    lea subst_kind(%rip),%rax; cmpq $50,(%rax,%rcx,8); jne 242f
    lea subst_aux(%rip),%rax; cmpq $0,(%rax,%rcx,8); jne 243f
    mov -48(%rbp),%rdx; mov %rdx,(%rax,%rcx,8); jmp 8f
243: mov (%rax,%rcx,8),%rax; cmp -48(%rbp),%rax; je 8f; jmp 9f
242: cmpq $0,(%rax,%rcx,8); jne 9f
    movq $50,(%rax,%rcx,8); lea subst_aux(%rip),%rax; mov -48(%rbp),%rdx; mov %rdx,(%rax,%rcx,8); jmp 8f
241: mov -40(%rbp),%rax; cmp -48(%rbp),%rax; je 8f; jmp 9f
unify_ptr: # recurse pointee (pattern may be *mut T / *const T)
    cmpq $0,-16(%rbp); je 8f; cmpq $0,-32(%rbp); je 8f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov -32(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rdx,%rcx; mov %rax,%rdx; mov -40(%rbp),%rdi; mov -48(%rbp),%rsi
    call unify_type; pop %rbx; leave; ret
13: mov -16(%rbp),%rcx; cmp $4,%rcx; jae 9f
    lea subst_kind(%rip),%rax; cmpq $0,(%rax,%rcx,8); jne 131f
    mov -24(%rbp),%rax; lea subst_kind(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    mov -32(%rbp),%rax; lea subst_aux(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    jmp 8f
161: cmpq $11,-24(%rbp); je 162f; cmpq $12,-24(%rbp); je 162f
    cmpq $4,-24(%rbp); je 163f; cmpq $5,-24(%rbp); je 163f
    cmpq $26,-24(%rbp); je 164f; cmpq $27,-24(%rbp); je 164f
    cmpq $29,-24(%rbp); je 165f; cmpq $30,-24(%rbp); je 165f
    cmpq $31,-24(%rbp); je 166f; cmpq $32,-24(%rbp); je 166f; jmp 9f
162: movq $6,-24(%rbp); jmp 13b
163: movq $1,-24(%rbp); movq $0,-32(%rbp); jmp 13b
164: movq $2,-24(%rbp); movq $0,-32(%rbp); jmp 13b
165: movq $28,-24(%rbp); movq $0,-32(%rbp); jmp 13b
166: movq $7,-24(%rbp); jmp 13b
171: cmpq $12,-24(%rbp); je 162b
    cmpq $5,-24(%rbp); je 163b; cmpq $27,-24(%rbp); je 164b
    cmpq $30,-24(%rbp); je 165b; cmpq $32,-24(%rbp); je 166b; jmp 9f
34: mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg; cmp $1,%rax; jl 341f; jmp 99f
341: mov $1,%rax; jmp 99f
33: mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call subst_type
    cmp $33,%rax; je 9f; cmp $34,%rax; je 9f; cmp $35,%rax; je 9f
    mov %rax,%rdi; mov %rdx,%rsi
    mov -24(%rbp),%rdx; mov -32(%rbp),%rcx; call unify_type
    pop %rbx; leave; ret
131: lea subst_kind(%rip),%rax; mov (%rax,%rcx,8),%rdi
    lea subst_aux(%rip),%rax; mov (%rax,%rcx,8),%rsi
    mov -24(%rbp),%rdx; mov -32(%rbp),%rcx; call types_compat
    test %rax,%rax; jnz 8f; jmp 9f
91: cmpq $0,-16(%rbp); je 8f; cmpq $0,-32(%rbp); je 8f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov -32(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rdx,%rcx; mov %rax,%rdx; mov -40(%rbp),%rdi; mov -48(%rbp),%rsi
    call unify_type; leave; ret
92: cmpq $0,-16(%rbp); je 8f; cmpq $0,-32(%rbp); je 8f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov -32(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rdx,%rcx; mov %rax,%rdx; mov -40(%rbp),%rdi; mov -48(%rbp),%rsi
    call unify_type; test %rax,%rax; jz 9f
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov -32(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rdx,%rcx; mov %rax,%rdx; mov -40(%rbp),%rdi; mov -48(%rbp),%rsi
    call unify_type; leave; ret
6:  mov -16(%rbp),%rax; cmp -32(%rbp),%rax; je 8f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call decl_entry_for; mov %rax,-40(%rbp)
    mov -24(%rbp),%rdi; mov -32(%rbp),%rsi; call decl_entry_for; mov %rax,-48(%rbp)
    cmpq $1,296(%rax); jne 61f
    mov -40(%rbp),%rax; mov 288(%rax),%rax; cmp -32(%rbp),%rax; je 8f; jmp 9f
61: mov -40(%rbp),%rax; cmpq $1,296(%rax); jne 62f
    mov -48(%rbp),%rax; cmpq $2,296(%rax); jne 9f
    mov 288(%rax),%rax; cmp -16(%rbp),%rax; jne 9f
    xor %rbx,%rbx
611: mov -48(%rbp),%rax; cmp 280(%rax),%rbx; jae 8f
    lea 384(%rax),%rcx; mov %rbx,%rdx; shl $4,%rdx; add %rdx,%rcx
    mov $13,%rdi; mov %rbx,%rsi; mov (%rcx),%rdx; mov 8(%rcx),%rcx
    push %rbx; call unify_type; pop %rbx; test %rax,%rax; jz 9f
    inc %rbx; jmp 611b
62: mov -40(%rbp),%rax; cmpq $2,296(%rax); jne 9f
    mov -48(%rbp),%rax; cmpq $2,296(%rax); jne 9f
    mov -40(%rbp),%rax; mov 288(%rax),%rax
    mov -48(%rbp),%rcx; cmp %rax,288(%rcx); jne 9f
    xor %rbx,%rbx
621: mov -40(%rbp),%rax; cmp 280(%rax),%rbx; jae 8f
    lea 384(%rax),%rcx; mov %rbx,%rdx; shl $4,%rdx; add %rdx,%rcx
    mov (%rcx),%rax; mov %rax,-56(%rbp); mov 8(%rcx),%rax; mov %rax,-64(%rbp)
    mov -48(%rbp),%rax; lea 384(%rax),%rcx; mov %rbx,%rdx; shl $4,%rdx; add %rdx,%rcx
    mov -56(%rbp),%rdi; mov -64(%rbp),%rsi; mov (%rcx),%rdx; mov 8(%rcx),%rcx
    push %rbx; call unify_type; pop %rbx; test %rax,%rax; jz 9f
    inc %rbx; jmp 621b
8:  mov $1,%rax; pop %rbx; leave; ret
9:  xor %eax,%eax; pop %rbx; leave; ret
dyn_coerce: # rdi exp kind(21/22) rsi tidx rdx tk rcx taux; %rax=data ptr
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    mov %rsi,%rdi; mov -24(%rbp),%rsi; mov -32(%rbp),%rdx
    call tr_impl_exists; test %rax,%rax; jz die_trait
    xor %rbx,%rbx
1:  cmp vt_count(%rip),%rbx; jae 2f
    lea vt_table(%rip),%rax; mov %rbx,%rcx; shl $5,%rcx; add %rcx,%rax
    mov -16(%rbp),%rcx; cmp %rcx,(%rax); jne 3f
    mov -24(%rbp),%rcx; cmp %rcx,8(%rax); jne 3f
    mov -32(%rbp),%rcx; cmp %rcx,16(%rax); je 4f
3:  inc %rbx; jmp 1b
2:  cmpq $64,vt_count(%rip); jae die
    lea vt_table(%rip),%rax; mov vt_count(%rip),%rcx; shl $5,%rcx; add %rcx,%rax
    mov -16(%rbp),%rcx; mov %rcx,(%rax)
    mov -24(%rbp),%rcx; mov %rcx,8(%rax)
    mov -32(%rbp),%rcx; mov %rcx,16(%rax)
    incq vt_count(%rip)
4:  lea s_lea_vt(%rip),%rsi; call emits
    mov -16(%rbp),%rax; call emitnum
    lea s_us(%rip),%rsi; call emits
    mov -24(%rbp),%rax; call emitnum
    lea s_us(%rip),%rsi; call emits
    mov -32(%rbp),%rax; call emitnum
    lea s_rip_rdx(%rip),%rsi; call emits
    mov -8(%rbp),%rax; mov %rax,expr_type(%rip)
    mov -16(%rbp),%rax; mov %rax,expr_aux(%rip)
    pop %rbx; leave; ret
check_expr_typed: # rdi kind rsi aux vs expr_type/expr_aux
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    cmpq $21,-8(%rbp); jne 1f
    cmpq $22,expr_type(%rip); jne 2f
    mov expr_aux(%rip),%rax; cmp -16(%rbp),%rax; jne 2f
    movq $21,expr_type(%rip); jmp 9f
2:  cmpq $11,expr_type(%rip); jne 21f
    mov $21,%rdi; mov -16(%rbp),%rsi; mov $6,%rdx; mov expr_aux(%rip),%rcx
    call dyn_coerce; jmp 9f
21: cmpq $31,expr_type(%rip); jne 22f
    mov $21,%rdi; mov -16(%rbp),%rsi; mov $7,%rdx; mov expr_aux(%rip),%rcx
    call dyn_coerce; jmp 9f
22: cmpq $26,expr_type(%rip); jne 23f
    mov $21,%rdi; mov -16(%rbp),%rsi; mov $2,%rdx; xor %rcx,%rcx
    call dyn_coerce; jmp 9f
23: cmpq $29,expr_type(%rip); jne 3f
    mov $21,%rdi; mov -16(%rbp),%rsi; mov $28,%rdx; xor %rcx,%rcx
    call dyn_coerce; jmp 9f
3:  cmpq $4,expr_type(%rip); jne 9f
    mov $21,%rdi; mov -16(%rbp),%rsi; mov $1,%rdx; xor %rcx,%rcx
    call dyn_coerce; jmp 9f
1:  cmpq $22,-8(%rbp); jne 9f
    cmpq $12,expr_type(%rip); jne 41f
    mov $22,%rdi; mov -16(%rbp),%rsi; mov $6,%rdx; mov expr_aux(%rip),%rcx
    call dyn_coerce; jmp 9f
41: cmpq $32,expr_type(%rip); jne 42f
    mov $22,%rdi; mov -16(%rbp),%rsi; mov $7,%rdx; mov expr_aux(%rip),%rcx
    call dyn_coerce; jmp 9f
42: cmpq $27,expr_type(%rip); jne 43f
    mov $22,%rdi; mov -16(%rbp),%rsi; mov $2,%rdx; xor %rcx,%rcx
    call dyn_coerce; jmp 9f
43: cmpq $30,expr_type(%rip); jne 4f
    mov $22,%rdi; mov -16(%rbp),%rsi; mov $28,%rdx; xor %rcx,%rcx
    call dyn_coerce; jmp 9f
4:  cmpq $5,expr_type(%rip); jne 9f
    mov $22,%rdi; mov -16(%rbp),%rsi; mov $1,%rdx; xor %rcx,%rcx
    call dyn_coerce; jmp 9f
9:  # step46 literal coercion + &mut [T] -> &[T]
    cmpq $38,-8(%rbp); jb cet_slice; cmpq $47,-8(%rbp); ja cet_f32
    cmpq $1,expr_type(%rip); jne cet_slice
    cmpq $1,s46_lit(%rip); jne cet_slice
    mov -8(%rbp),%rdi; mov s46_litval(%rip),%rsi; call s46_lit_ok
    test %rax,%rax; jz die_type
    mov -8(%rbp),%rax; mov %rax,expr_type(%rip); jmp cet_go
cet_f32:
    cmpq $48,-8(%rbp); jne cet_slice
    cmpq $28,expr_type(%rip); jne cet_slice
    cmpq $2,s46_lit(%rip); jne cet_slice
    mov $48,%rdi; call s46_emit_trunc
    movq $48,expr_type(%rip); jmp cet_go
cet_slice:
    cmpq $6,-8(%rbp); jne cet_go
    cmpq $6,expr_type(%rip); jne cet_go
    mov $6,%rdi; mov -16(%rbp),%rsi; call s46_cat
    cmp $2,%rax; jne cet_go
    mov $6,%rdi; mov expr_aux(%rip),%rsi; call s46_cat
    cmp $3,%rax; jne cet_go
    mov -16(%rbp),%rax; call struct_entry
    mov 472(%rax),%rcx; mov 480(%rax),%rdx
    push %rcx; push %rdx
    mov expr_aux(%rip),%rax; call struct_entry
    pop %rdx; pop %rcx
    cmp %rcx,472(%rax); jne cet_go; cmp %rdx,480(%rax); jne cet_go
    mov -16(%rbp),%rax; mov %rax,expr_aux(%rip)
cet_go:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi
    mov expr_type(%rip),%rdx; mov expr_aux(%rip),%rcx
    call types_compat; test %rax,%rax; jz die_type
    mov -8(%rbp),%rax; mov -16(%rbp),%rdi; call type_size; mov %rax,-24(%rbp)
    mov expr_type(%rip),%rax; mov expr_aux(%rip),%rdi; call type_size
    cmp -24(%rbp),%rax; jne die_type
    leave; ret
parse_decl: # rdi 13 struct / 14 enum
    push %rbp; mov %rsp,%rbp; sub $96,%rsp; push %rbx
    mov %rdi,-8(%rbp); call acceptkw; test %rax,%rax; jz die
    call peekident; test %rdx,%rdx; jz die
    mov %rax,-16(%rbp); mov %rdx,-24(%rbp)
    call kwid; test %rax,%rax; jnz die
    mov -24(%rbp),%rax; add %rax,pos(%rip)
    cmpq $13,-8(%rbp); je 1f
    mov -16(%rbp),%rax; mov -24(%rbp),%rdx; call find_enum; cmp $0,%rax; jge die
    mov enumcount(%rip),%rax; cmp $128,%rax; jae die; mov %rax,-32(%rbp)
    call enum_entry; mov %rax,-40(%rbp); incq enumcount(%rip); jmp 2f
1:  mov -16(%rbp),%rax; mov -24(%rbp),%rdx; call find_struct; cmp $0,%rax; jge die
    mov structcount(%rip),%rax; cmp $128,%rax; jae die; mov %rax,-32(%rbp)
    call struct_entry; mov %rax,-40(%rbp); incq structcount(%rip)
2:  mov -16(%rbp),%rdi; call origin_at; shl $8,%rax
    mov -40(%rbp),%rcx; mov %rax,456(%rcx)
    mov -40(%rbp),%rax; mov -16(%rbp),%rcx; mov %rcx,(%rax)
    mov -24(%rbp),%rcx; mov %rcx,8(%rax); movq $0,16(%rax)
    movq $0,280(%rax); movq $-1,288(%rax); movq $0,296(%rax)
    movq $0,304(%rax); movq $0,312(%rax); movq $0,448(%rax)
    movq $0,-48(%rbp); movq $0,-88(%rbp)
    mov $60,%rdi; call acceptc; test %rax,%rax; jz 21f
20: call peekc; cmp $39,%rax; jne 201f
    cmpq $2,-88(%rbp); jae die_lifetime
    incq pos(%rip)
    call peekident; test %rdx,%rdx; jz die_lifetime
    mov %rax,-56(%rbp); mov %rdx,-64(%rbp); add %rdx,pos(%rip)
    xor %rcx,%rcx; cmpq $13,-8(%rbp); je 202f; mov $1,%rcx
202: mov %rcx,%rax; shl $7,%rax; add -32(%rbp),%rax
    shl $1,%rax; add -88(%rbp),%rax
    lea s46_decl_lt_ptr(%rip),%rcx; mov -56(%rbp),%rdx
    mov %rdx,(%rcx,%rax,8)
    lea s46_decl_lt_len(%rip),%rcx; mov -64(%rbp),%rdx
    mov %rdx,(%rcx,%rax,8)
    incq -88(%rbp)
    mov $58,%rdi; call acceptc; test %rax,%rax; jz 203f
    mov $39,%rdi; call expectc
    call peekident; test %rdx,%rdx; jz die_lifetime
    mov %rdx,%rcx; mov %rax,%rdx
    mov -56(%rbp),%rdi; mov -64(%rbp),%rsi
    mov %rax,%rdx; add %rcx,pos(%rip)
    call s46_lt_add
203: mov $44,%rdi; call acceptc; test %rax,%rax; jnz 20b
    mov $62,%rdi; call expectc; jmp 21f
201: cmpq $4,-48(%rbp); jae die
    mov $79,%rdi; call acceptkw; mov %rax,-96(%rbp) # const param flag (lt count is -88)
    call peekident; test %rdx,%rdx; jz die
    mov %rax,-56(%rbp); mov %rdx,-64(%rbp); call kwid; test %rax,%rax; jnz die
    mov -64(%rbp),%rax; add %rax,pos(%rip)
    mov -40(%rbp),%rax; lea 320(%rax),%rcx; mov -48(%rbp),%rdx; shl $4,%rdx; add %rdx,%rcx
    mov -56(%rbp),%rax; mov %rax,(%rcx); mov -64(%rbp),%rax; mov %rax,8(%rcx)
    incq -48(%rbp)
    cmpq $0,-96(%rbp); je 201f
    mov $58,%rdi; call expectc; call parse_type; cmp $1,%rax; jne die_type
    mov -48(%rbp),%rcx; dec %rcx; mov $1,%rax; shl %cl,%rax; shl $24,%rax
    mov -40(%rbp),%rcx; or %rax,456(%rcx)
    mov -48(%rbp),%rcx; dec %rcx; lea subst_kind(%rip),%rax; movq $50,(%rax,%rcx,8)
    lea subst_aux(%rip),%rax; movq $0,(%rax,%rcx,8)
201:
    mov $44,%rdi; call acceptc; test %rax,%rax; jnz 20b
    mov $62,%rdi; call expectc
21: mov -40(%rbp),%rax; mov -48(%rbp),%rcx; mov %rcx,280(%rax)
    cmpq $0,-48(%rbp); je 2110f
    mov -40(%rbp),%rax; movq $1,296(%rax)
2110: xor %rcx,%rcx; cmpq $13,-8(%rbp); je 2111f; mov $1,%rcx
2111: mov %rcx,%rax; shl $7,%rax; add -32(%rbp),%rax
    lea s46_decl_lt_tab(%rip),%rcx; mov -88(%rbp),%rdx
    mov %rdx,(%rcx,%rax,8)
    # generic param context for member types
    mov gp_n(%rip),%rax; mov %rax,-72(%rbp)
    mov -48(%rbp),%rax; mov %rax,gp_n(%rip); movq $0,gp_concrete(%rip)
    xor %rbx,%rbx
211: cmp -48(%rbp),%rbx; jae 212f
    mov -40(%rbp),%rax; lea 320(%rax),%rcx; mov %rbx,%rdx; shl $4,%rdx; add %rdx,%rcx
    mov (%rcx),%rax; lea gp_ptrs(%rip),%rdx; mov %rax,(%rdx,%rbx,8)
    mov 8(%rcx),%rax; lea gp_lens(%rip),%rdx; mov %rax,(%rdx,%rbx,8)
    inc %rbx; jmp 211b
212: mov $123,%rdi; call expectc; xor %rbx,%rbx
3:  mov $125,%rdi; call acceptc; test %rax,%rax; jnz 9f
    cmp $8,%rbx; jae die
    mov $73,%rdi; call acceptkw; mov %rax,-80(%rbp)
    test %rax,%rax; jz 31f; cmpq $13,-8(%rbp); jne die
31: call peekident; test %rdx,%rdx; jz die
    mov %rax,-56(%rbp); mov %rdx,-64(%rbp)
    push %rbx; call kwid; pop %rbx; test %rax,%rax; jnz die
    mov -64(%rbp),%rax; add %rax,pos(%rip)
    mov -40(%rbp),%rax; lea 24(%rax),%rsi; mov %rbx,%rax; shl $5,%rax; add %rax,%rsi
    mov -56(%rbp),%rax; mov %rax,(%rsi)
    mov -64(%rbp),%rax; mov %rax,8(%rsi); movq $0,16(%rsi); movq $0,24(%rsi)
    cmpq $13,-8(%rbp); je 4f
    mov $40,%rdi; call acceptc; test %rax,%rax; jz 5f
    push %rbx; call parse_type; pop %rbx
    push %rax; push %rbx; call valid_member_kind; test %rax,%rax; jz die_type
    pop %rbx; pop %rax
    mov -40(%rbp),%rcx; lea 24(%rcx),%rsi; mov %rbx,%rcx; shl $5,%rcx; add %rcx,%rsi
    mov %rax,16(%rsi); mov parsed_aux(%rip),%rax; mov %rax,24(%rsi)
    mov $1,%rdi; mov -32(%rbp),%rsi; mov %rbx,%rdx
    push %rbx; call s46_member_lt_store; pop %rbx
    mov $41,%rdi; call expectc; jmp 5f
4:  mov $58,%rdi; call expectc
    push %rbx; call parse_type; pop %rbx
    push %rax; push %rbx; call valid_member_kind; test %rax,%rax; jz die_type
    pop %rbx; pop %rax
    mov -40(%rbp),%rcx; lea 24(%rcx),%rsi; mov %rbx,%rcx; shl $5,%rcx; add %rcx,%rsi
    mov %rax,16(%rsi); mov parsed_aux(%rip),%rax; mov %rax,24(%rsi)
    xor %rdi,%rdi; mov -32(%rbp),%rsi; mov %rbx,%rdx
    push %rbx; call s46_member_lt_store; pop %rbx
5:  cmpq $0,-80(%rbp); je 51f
    mov $1,%rax; mov %rbx,%rcx
52: test %rcx,%rcx; jz 53f; shl $1,%rax; dec %rcx; jmp 52b
53: mov -40(%rbp),%rcx; or %rax,456(%rcx)
51: inc %rbx; mov -40(%rbp),%rax; mov %rbx,16(%rax)
    mov $44,%rdi; call acceptc; jmp 3b
9:  test %rbx,%rbx; jz die
    mov -72(%rbp),%rax; mov %rax,gp_n(%rip)
    xor %rdi,%rdi; cmpq $13,-8(%rbp); je 91f; mov $1,%rdi
91: mov -32(%rbp),%rsi; call compute_decl_size
    pop %rbx; leave; ret
emit_slot_stack: # rax slot -> -(slot+1)*8(%rbp) text
    push %rax; lea s_minus(%rip),%rsi; call emits; pop %rax
    inc %rax; imul $8,%rax; call emitnum; lea s_rbp(%rip),%rsi; jmp emits
emit_lea_slot: # rax slot -> lea -(slot+1)*8(%rbp),%rax
    push %rax; lea s_lea_minus(%rip),%rsi; call emits; pop %rax
    inc %rax; imul $8,%rax; call emitnum; lea s_rbp_rax(%rip),%rsi; jmp emits
alloc_temp: # rdi words -> rax base slot
    mov nextslot(%rip),%rax; cmp $7,%rax; jae 1f; mov $7,%rax
1:  lea (%rax,%rdi),%rcx; mov %rcx,nextslot(%rip)
    dec %rcx; cmp maxslot(%rip),%rcx; jbe 2f; mov %rcx,maxslot(%rip)
2:  movq $1,force_frame(%rip); ret
emit_copy_words_slots: # rdi word0 slot rsi count; runtime %rax=src ptr
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); xor %rbx,%rbx
1:  cmp -16(%rbp),%rbx; jae 9f
    lea s_mov_off_rax_rcx(%rip),%rsi; call emits
    mov %rbx,%rax; imul $8,%rax; call emitnum; lea s_rax_rcx_end(%rip),%rsi; call emits
    lea s_mov_rcx(%rip),%rsi; call emits
    mov -8(%rbp),%rax; sub %rbx,%rax; call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
    inc %rbx; jmp 1b
9:  pop %rbx; leave; ret
emit_store_typed_word0: # rdi word0 slot rsi kind rdx aux; value %rax/%rdx
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rsi,%rax; mov %rdx,%rdi; call type_size; mov %rax,-32(%rbp)
    cmpq $6,-16(%rbp); je 6f
    cmpq $7,-16(%rbp); je 7f; cmpq $9,-16(%rbp); je 7f
    cmpq $10,-16(%rbp); je 7f; cmpq $8,-16(%rbp); je 7f
    cmpq $21,-16(%rbp); je 7f; cmpq $22,-16(%rbp); je 7f
    cmpq $23,-16(%rbp); je 7f; cmpq $24,-16(%rbp); je 7f
    cmpq $25,-16(%rbp); je 7f
    lea s_movstore2(%rip),%rsi; call emits
    mov -8(%rbp),%rax; call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
    leave; ret
6:  mov -8(%rbp),%rdi; mov -32(%rbp),%rsi; call emit_copy_words_slots
    leave; ret
7:  lea s_mov_rdx(%rip),%rsi; call emits
    mov -8(%rbp),%rax; sub -32(%rbp),%rax; inc %rax; call emit_slot_stack
    lea s_nl(%rip),%rsi; call emits
    cmpq $2,-32(%rbp); jne 71f
    lea s_movstore2(%rip),%rsi; call emits
    mov -8(%rbp),%rax; call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
    leave; ret
71: mov -8(%rbp),%rdi; mov -32(%rbp),%rsi; dec %rsi
    call emit_copy_words_slots; leave; ret
emit_store_typed: # rax slot, rcx kind, rdi aux (old interface)
    cmp $6,%rcx; je 1f; cmp $7,%rcx; je 1f; cmp $8,%rcx; je 1f
    cmp $9,%rcx; je 1f; cmp $10,%rcx; je 1f
    cmp $21,%rcx; je 1f; cmp $22,%rcx; je 1f
    cmp $23,%rcx; je 1f; cmp $24,%rcx; je 1f; cmp $25,%rcx; je 1f
    jmp emit_var_store
1:  push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov %rax,-8(%rbp); mov %rcx,-16(%rbp); mov %rdi,-24(%rbp)
    mov %rcx,%rax; call type_size
    add -8(%rbp),%rax; dec %rax; mov %rax,%rdi
    mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    call emit_store_typed_word0; leave; ret
emit_load2: # rax slot -> rax=slot+1 payload/ptr, rdx=slot tag/len
    push %rbx; mov %rax,%rbx
    lea s_mov(%rip),%rsi; call emits; mov %rbx,%rax; call emit_slot_stack
    lea s_comma_rdx(%rip),%rsi; call emits
    lea s_mov(%rip),%rsi; call emits; lea 1(%rbx),%rax; call emit_slot_stack
    lea s_comma_rax(%rip),%rsi; call emits; pop %rbx; ret
emit_load_var_typed: # rax var entry -> emit value load
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov %rax,-8(%rbp)
    mov 24(%rax),%rax; mov -8(%rbp),%rcx; mov 40(%rcx),%rdi
    cmp $6,%rax; je 6f
    cmp $7,%rax; je 7f; cmp $9,%rax; je 7f; cmp $10,%rax; je 7f
    cmp $8,%rax; je 7f; cmp $21,%rax; je 7f; cmp $22,%rax; je 7f
    cmp $23,%rax; je 7f; cmp $24,%rax; je 7f; cmp $25,%rax; je 7f
    mov -8(%rbp),%rax; mov 16(%rax),%rax; call emit_var_load; leave; ret
6:  call type_size; mov -8(%rbp),%rcx; add 16(%rcx),%rax; dec %rax
    call emit_lea_slot; leave; ret
7:  call type_size; cmp $2,%rax; jne 71f
    mov -8(%rbp),%rax; mov 16(%rax),%rax; call emit_load2; leave; ret
71: mov %rax,-16(%rbp)
    lea s_mov(%rip),%rsi; call emits
    mov -8(%rbp),%rax; mov 16(%rax),%rax; call emit_slot_stack
    lea s_comma_rdx(%rip),%rsi; call emits
    mov -8(%rbp),%rax; mov 16(%rax),%rax; add -16(%rbp),%rax; dec %rax
    call emit_lea_slot; leave; ret
emit_field_from_ptr: # rdi off rsi kind rdx aux; runtime %rax=base ptr
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rsi,%rax; mov %rdx,%rdi; call type_size; mov %rax,-32(%rbp)
    cmpq $6,-16(%rbp); je 6f
    cmpq $7,-16(%rbp); je 7f; cmpq $9,-16(%rbp); je 7f; cmpq $10,-16(%rbp); je 7f
    lea s_mov_off_rax(%rip),%rsi; call emits
    mov -8(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_raxmem_rax_end(%rip),%rsi; call emits; leave; ret
6:  lea s_lea(%rip),%rsi; call emits
    mov -8(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_raxmem_rax_end(%rip),%rsi; call emits; leave; ret
7:  lea s_mov_off_rax(%rip),%rsi; call emits
    mov -8(%rbp),%rax; add -32(%rbp),%rax; dec %rax; imul $8,%rax; call emitnum
    lea s_rax_rdx_end(%rip),%rsi; call emits
    lea s_lea(%rip),%rsi; call emits
    mov -8(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_raxmem_rax_end(%rip),%rsi; call emits; leave; ret
emit_field_from_slot: # rdi base rsi structsize rdx off rcx kind r8 aux
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp); mov %r8,-40(%rbp)
    mov %rcx,%rax; mov %r8,%rdi; call type_size; mov %rax,-48(%rbp)
    mov -8(%rbp),%rax; add -16(%rbp),%rax; dec %rax; sub -24(%rbp),%rax
    mov %rax,-56(%rbp) # word0 slot
    cmpq $6,-32(%rbp); je 6f
    cmpq $7,-32(%rbp); je 7f; cmpq $9,-32(%rbp); je 7f; cmpq $10,-32(%rbp); je 7f
    lea s_mov(%rip),%rsi; call emits; mov -56(%rbp),%rax; call emit_slot_stack
    lea s_comma_rax(%rip),%rsi; call emits; leave; ret
6:  mov -56(%rbp),%rax; call emit_lea_slot; leave; ret
7:  lea s_mov(%rip),%rsi; call emits
    mov -56(%rbp),%rax; sub -48(%rbp),%rax; inc %rax; call emit_slot_stack
    lea s_comma_rdx(%rip),%rsi; call emits
    mov -56(%rbp),%rax; call emit_lea_slot; leave; ret
emit_store_typed_ptr: # rdi off rsi kind rdx aux; runtime %rcx=base %rax/%rdx val
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rsi,%rax; mov %rdx,%rdi; call type_size; mov %rax,-32(%rbp)
    cmpq $6,-16(%rbp); je 6f
    cmpq $7,-16(%rbp); je 7f; cmpq $9,-16(%rbp); je 7f
    cmpq $10,-16(%rbp); je 7f; cmpq $8,-16(%rbp); je 7f
    lea s_mov_rax_off_rcx(%rip),%rsi; call emits
    mov -8(%rbp),%rax; imul $8,%rax; call emitnum; lea s_rcx_end(%rip),%rsi; call emits
    pop %rbx; leave; ret
6:  xor %rbx,%rbx
61: cmp -32(%rbp),%rbx; jae 69f
    lea s_mov_off_rax(%rip),%rsi; call emits
    mov %rbx,%rax; imul $8,%rax; call emitnum; lea s_rax_r8_end(%rip),%rsi; call emits
    lea s_mov_r8(%rip),%rsi; call emits
    mov -8(%rbp),%rax; add %rbx,%rax; imul $8,%rax; call emitnum
    lea s_rcx_end(%rip),%rsi; call emits; inc %rbx; jmp 61b
69: pop %rbx; leave; ret
7:  lea s_mov_rdx(%rip),%rsi; call emits
    mov -8(%rbp),%rax; add -32(%rbp),%rax; dec %rax; imul $8,%rax; call emitnum
    lea s_rcx_end(%rip),%rsi; call emits
    cmpq $2,-32(%rbp); jne 71f
    lea s_mov_rax_off_rcx(%rip),%rsi; call emits
    mov -8(%rbp),%rax; imul $8,%rax; call emitnum; lea s_rcx_end(%rip),%rsi; call emits
    pop %rbx; leave; ret
71: decq -32(%rbp); jmp 6b
materialize_pair: # rdi kind rsi aux: if register-pair composite, spill to temp
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    cmp $7,%rdi; je 1f; cmp $8,%rdi; je 1f
    cmp $9,%rdi; je 1f; cmp $10,%rdi; je 1f; leave; ret
1:  mov %rdi,%rax; mov %rsi,%rdi; call type_size; cmp $2,%rax; jne 9f
    mov $2,%rdi; call alloc_temp; mov %rax,-24(%rbp)
    lea 1(%rax),%rdi; mov -8(%rbp),%rsi; mov -16(%rbp),%rdx
    call emit_store_typed_word0
    mov -24(%rbp),%rax; inc %rax; call emit_lea_slot
9:  leave; ret
struct_field_slot: # rax base, rdi struct id, rsi idx -> rax field word0 slot
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov %rax,-8(%rbp); mov %rdi,-16(%rbp); mov %rsi,-24(%rbp)
    mov %rdi,%rax; call struct_entry; mov %rax,-32(%rbp)
    mov %rax,%rdi; mov -24(%rbp),%rsi; call member_info
    mov $6,%rax; mov -16(%rbp),%rdi; call type_size
    add -8(%rbp),%rax; dec %rax; sub member_off(%rip),%rax
    leave; ret
register_fn: # rax ptr rdx len, param_count/param_types/fn_ret_type globals
    push %rbx; push %r12; push %r13
    mov %rax,%r12; mov %rdx,%r13
    call find_fn; cmp $0,%rax; jl 20f
    # existing: only a decl may be followed by a definition
    imul $384,%rax; lea fns(%rip),%rsi; add %rax,%rsi
    cmpq $0,184(%rsi); jne die
    cmpq $0,fn_is_decl(%rip); jne die
    lea fns(%rip),%rcx; mov %rsi,%rax; sub %rcx,%rax; xor %rdx,%rdx
    mov $384,%rcx; div %rcx; lea ffi_kind_arr(%rip),%rcx
    cmpq $0,(%rcx,%rax,8); jne die_ffi
    # decl/def sret guard: if either side is sret (struct/enum payload),
    # ret kind/aux, sret size and param count must match exactly, else
    # the callee writes through a garbage %r10 / caller temp stays stale.
    cmpq $0,320(%rsi); jne 205f; cmpq $0,fn_sret_size(%rip); je 206f
205: mov 16(%rsi),%rax; cmp fn_ret_type(%rip),%rax; jne die_type
    mov 80(%rsi),%rax; cmp fn_ret_aux(%rip),%rax; jne die_type
    mov 320(%rsi),%rax; cmp fn_sret_size(%rip),%rax; jne die_type
    mov 24(%rsi),%rax; cmp param_count(%rip),%rax; jne die_type
206: movq $1,184(%rsi); mov $-1,%rbx; jmp 21f
20: mov fncount(%rip),%rbx; cmp $1024,%rbx; jae die
    lea fns(%rip),%rsi; mov %rbx,%rax; imul $384,%rax; add %rax,%rsi
    movq $1,184(%rsi); cmpq $0,fn_is_decl(%rip); je 21f; movq $0,184(%rsi)
21:
    mov %r12,(%rsi); mov %r13,8(%rsi)
    mov fn_ret_type(%rip),%rax; mov %rax,16(%rsi)
    mov param_count(%rip),%rax; mov %rax,24(%rsi)
    mov fn_ret_aux(%rip),%rax; mov %rax,80(%rsi)
    xor %rcx,%rcx
1:  cmp $6,%rcx; jae 26f; lea param_types(%rip),%rax; mov (%rax,%rcx,8),%rax
    mov %rax,32(%rsi,%rcx,8)
    lea param_auxs(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,88(%rsi,%rcx,8)
    inc %rcx; jmp 1b
26: mov inline_body_ptr(%rip),%rax; mov %rax,192(%rsi)
    mov inline_body_len(%rip),%rax; mov %rax,200(%rsi)
    mov inline_elig(%rip),%rax; mov %rax,208(%rsi)
    cmpq $3,param_count(%rip); ja 21f
    cmpq $0,fn_inline_mark(%rip); jne reg_mark
    cmpq $2,fn_ret_type(%rip); ja 21f
    xor %rcx,%rcx
22: cmp param_count(%rip),%rcx; jae 23f
    lea param_types(%rip),%rax; cmpq $2,(%rax,%rcx,8); ja 21f
    inc %rcx; jmp 22b
reg_mark: # inline-marked: ret i64/bool/Option/Result, params scalar/ref/&str/&Struct
    cmpq $2,fn_ret_type(%rip); jbe reg_mark_params
    cmpq $9,fn_ret_type(%rip); je reg_mark_params
    cmpq $10,fn_ret_type(%rip); je reg_mark_params
    cmpq $13,fn_ret_type(%rip); jne 21f
reg_mark_params:
    xor %rcx,%rcx
reg_mark_loop: cmp param_count(%rip),%rcx; jae 23f
    lea param_types(%rip),%rax; mov (%rax,%rcx,8),%rax
    cmp $2,%rax; jbe reg_mark_next
    cmp $4,%rax; je reg_mark_next
    cmp $5,%rax; je reg_mark_next
    cmp $8,%rax; je reg_mark_next
    cmp $11,%rax; je reg_mark_next
    cmp $12,%rax; je reg_mark_next
    cmp $26,%rax; je reg_mark_next
    cmp $27,%rax; je reg_mark_next
    cmp $13,%rax; je reg_mark_next
    cmp $16,%rax; je reg_mark_next
    cmp $17,%rax; je reg_mark_next
    jmp 21f
reg_mark_next: inc %rcx; jmp reg_mark_loop
23: mov %r12,%rax; mov %r13,%rdx; push %rsi; call kwid; pop %rsi
    cmp $10,%rax; jne 24f
21: movq $0,208(%rsi)
24: cmpq $0,208(%rsi); je 241f
    cmpq $0,fn_inline_mark(%rip); je 241f
    movq $2,208(%rsi) # step21: elig 2 = inline-marked (hot)
241: movq $0,264(%rsi)
    mov fn_unsafe(%rip),%rax; mov %rax,272(%rsi)
    mov 192(%rsi),%r8; test %r8,%r8; jz 26f
    mov %r8,%r11; mov 200(%rsi),%r9; add %r8,%r9
41: lea (%r8,%r13),%rax; cmp %r9,%rax; ja 26f
    cmp %r11,%r8; je 42f
    movzbq -1(%r8),%rcx; push %r8; mov %rcx,%r8; call isident; pop %r8; jc 49f
42: xor %rcx,%rcx
43: cmp %r13,%rcx; jae 44f
    mov (%r12,%rcx),%al; cmp %al,(%r8,%rcx); jne 49f
    inc %rcx; jmp 43b
44: lea (%r8,%r13),%rax
45: cmp %r9,%rax; jae 26f; movzbq (%rax),%rcx
    cmp $32,%rcx; je 451f; cmp $9,%rcx; je 451f
    cmp $10,%rcx; je 451f; cmp $13,%rcx; jne 46f
451: inc %rax; jmp 45b
46: cmp $40,%rcx; jne 49f
    movq $1,264(%rsi); jmp 26f
49: inc %r8; jmp 41b
26: xor %rcx,%rcx
25: cmp $6,%rcx; jae 2f
    lea param_name_ptrs(%rip),%rax; mov (%rax,%rcx,8),%rax
    cmp $3,%rcx; jae 251f; mov %rax,216(%rsi,%rcx,8); jmp 252f
251: lea -3(%rcx),%rdx; mov %rax,136(%rsi,%rdx,8)
252: lea param_name_lens(%rip),%rax; mov (%rax,%rcx,8),%rax
    cmp $3,%rcx; jae 253f; mov %rax,240(%rsi,%rcx,8); jmp 254f
253: lea -3(%rcx),%rdx; mov %rax,160(%rsi,%rdx,8)
254: inc %rcx; jmp 25b
2:  mov gen_nparams(%rip),%rax; mov %rax,280(%rsi)
    lea gen_name_ptrs(%rip),%rax; mov (%rax),%rax; mov %rax,288(%rsi)
    lea gen_name_lens(%rip),%rax; mov (%rax),%rax; mov %rax,296(%rsi)
    lea gen_name_ptrs(%rip),%rax; mov 8(%rax),%rax; mov %rax,304(%rsi)
    lea gen_name_lens(%rip),%rax; mov 8(%rax),%rax; mov %rax,312(%rsi)
    mov fn_sret_size(%rip),%rax; mov %rax,320(%rsi)
    mov ret_ref_param(%rip),%rax; mov %rax,328(%rsi)
    xor %rcx,%rcx
28: cmp $6,%rcx; jae 29f
    lea param_lt_ids(%rip),%rax; mov (%rax,%rcx,8),%rax
    mov %rax,336(%rsi,%rcx,8); inc %rcx; jmp 28b
29:
    cmpq $0,gen_nparams(%rip); je 27f
    cmpq $0,208(%rsi); jne 27f; movq $1,208(%rsi)
27: cmp $0,%rbx; jl 3f; incq fncount(%rip)
3:  pop %r13; pop %r12; pop %rbx; ret
find_fn: # rax ptr rdx len -> rax idx or -1 (main aliases normalized by kwid)
    push %rbx; push %r12; push %r13; push %r14
    mov %rax,%r12; mov %rdx,%r13; xor %rbx,%rbx
    call kwid; mov %rax,%r14
1:  cmp fncount(%rip),%rbx; jae 9f
    lea fns(%rip),%rsi; mov %rbx,%rax; imul $384,%rax; add %rax,%rsi
    cmp $10,%r14; jne 3f
    push %rsi; mov (%rsi),%rax; mov 8(%rsi),%rdx; call kwid; pop %rsi
    cmp $10,%rax; je 7f; jmp 8f
3:  cmp 8(%rsi),%r13; jne 8f; mov (%rsi),%rdi; xor %rcx,%rcx
2:  cmp %r13,%rcx; jae 7f; mov (%r12,%rcx),%al; cmp %al,(%rdi,%rcx); jne 8f; inc %rcx; jmp 2b
7:  mov %rbx,%rax; jmp 10f
8:  inc %rbx; jmp 1b
9:  mov $-1,%rax
10: pop %r14; pop %r13; pop %r12; pop %rbx; ret
# ---- step22 traits/impl/methods (mirror stage1) ----
# Trait entry 2048B: name ptr/len, nmethods; method i at +24+i*256:
# name ptr/len, recv, nparams, param kinds x6, param auxs x6, ret kind,
# ret aux, has_default, sig_start, sig_end, body_start, body_end (ptrs).
# Impl entry 128B: trait, type kind, type aux. Method entry 128B:
# type kind, type aux, name ptr/len, trait, recv, fn idx.
die_trait:
    lea m_tr_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_tr_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_tr_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
tr_name_eq: # rdi p1 rsi l1 rdx p2 rcx l2 -> rax 1/0
    cmp %rcx,%rsi; jne 9f; xor %rax,%rax
1:  cmp %rsi,%rax; jae 8f; mov (%rdi,%rax),%r8b; cmp %r8b,(%rdx,%rax); jne 9f
    inc %rax; jmp 1b
8:  mov $1,%rax; ret
9:  xor %eax,%eax; ret
tr_arena_put: # rdi ptr rsi len -> rax ptr
    mov tr_arena_next(%rip),%rax; test %rax,%rax; jnz 1f
    lea tr_arena(%rip),%rax; mov %rax,tr_arena_next(%rip)
1:  lea tr_arena(%rip),%rcx; add $500000,%rcx
    mov %rax,%rdx; add %rsi,%rdx; cmp %rcx,%rdx; ja die
    xor %rcx,%rcx
2:  cmp %rsi,%rcx; jae 3f; mov (%rdi,%rcx),%r8b; mov %r8b,(%rax,%rcx)
    inc %rcx; jmp 2b
3:  add %rsi,tr_arena_next(%rip); ret
tr_arena_puts: # rdi cstr -> rax ptr, tr_aux_out len
    xor %rsi,%rsi
1:  cmpb $0,(%rdi,%rsi); je 2f; inc %rsi; jmp 1b
2:  mov %rsi,tr_aux_out(%rip); jmp tr_arena_put
tr_type_name: # rdi tk rsi taux -> rax ptr, tr_aux_out len
    cmp $1,%rdi; jne 1f; lea s_tr_i64(%rip),%rdi; jmp tr_arena_puts
1:  cmp $2,%rdi; jne 11f; lea s_tr_bool(%rip),%rdi; jmp tr_arena_puts
11: cmp $28,%rdi; jne 2f; lea s_tr_f64(%rip),%rdi; jmp tr_arena_puts
2:  mov %rsi,%rax; cmp $7,%rdi; je 21f; call struct_entry; jmp 22f
21: call enum_entry
22:
    mov 8(%rax),%rcx; mov %rcx,tr_aux_out(%rip)
    mov (%rax),%rdi; mov %rcx,%rsi; jmp tr_arena_put
tr_mangle: # rdi mptr rsi mlen (ctx globals) -> rax ptr rdx len
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    mov tr_arena_next(%rip),%rax; test %rax,%rax; jnz 1f
    lea tr_arena(%rip),%rax; mov %rax,tr_arena_next(%rip)
1:  mov %rax,-24(%rbp)
    mov tr_ctx_kind(%rip),%rdi; mov tr_ctx_aux(%rip),%rsi; call tr_type_name
    lea s_tr_us(%rip),%rdi; call tr_arena_puts
    cmpq $0,tr_ctx_trait(%rip); jl 2f
    lea tr_traits(%rip),%rax; mov tr_ctx_trait(%rip),%rcx; shl $11,%rcx
    add %rcx,%rax; mov (%rax),%rdi; mov 8(%rax),%rsi; call tr_arena_put
    lea s_tr_us(%rip),%rdi; call tr_arena_puts
2:  mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call tr_arena_put
    cmpq $6,tr_ctx_kind(%rip); je 3f; cmpq $7,tr_ctx_kind(%rip); jne 9f
3:  mov tr_ctx_kind(%rip),%rdi; mov tr_ctx_aux(%rip),%rsi
    call decl_entry_for; cmpq $2,296(%rax); jne 9f
    mov %rax,-32(%rbp); movq $0,-40(%rbp)
4:  mov -32(%rbp),%rax; mov -40(%rbp),%rcx; cmp 280(%rax),%rcx; jae 9f
    lea s_tr_us(%rip),%rdi; call tr_arena_puts
    mov -32(%rbp),%rax; lea 384(%rax),%rcx; mov -40(%rbp),%rdx
    shl $4,%rdx; add %rdx,%rcx; mov (%rcx),%rdi; call tr_arena_putnum
    lea s_tr_us(%rip),%rdi; call tr_arena_puts
    mov -32(%rbp),%rax; lea 384(%rax),%rcx; mov -40(%rbp),%rdx
    shl $4,%rdx; add %rdx,%rcx; mov 8(%rcx),%rdi; call tr_arena_putnum
    incq -40(%rbp); jmp 4b
9:  mov -24(%rbp),%rax; mov tr_arena_next(%rip),%rdx; sub %rax,%rdx
    leave; ret
tr_find_trait: # rdi ptr rsi len -> rax idx or -1
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); xor %rbx,%rbx
1:  cmp tr_trait_count(%rip),%rbx; jae 9f
    lea tr_traits(%rip),%rax; mov %rbx,%rcx; shl $11,%rcx; add %rcx,%rax
    mov (%rax),%rdi; mov 8(%rax),%rsi; mov -8(%rbp),%rdx; mov -16(%rbp),%rcx
    call tr_name_eq; test %rax,%rax; jnz 8f; inc %rbx; jmp 1b
8:  mov %rbx,%rax; pop %rbx; leave; ret
9:  mov $-1,%rax; pop %rbx; leave; ret
# ---- step39 helpers: supertraits, assoc types, generic params ----
tr_trait_entry: # rdi idx -> rax entry
    lea tr_traits(%rip),%rax; mov %rdi,%rcx; shl $11,%rcx; add %rcx,%rax; ret
tr_ref_kind: # rdi base kind rsi mut -> rax ref kind or 0
    cmp $1,%rdi; je 1f; cmp $2,%rdi; je 2f; cmp $28,%rdi; je 3f
    cmp $6,%rdi; je 4f; cmp $7,%rdi; je 5f; cmp $13,%rdi; je 6f
    cmp $18,%rdi; je 7f; cmp $33,%rdi; je 8f; xor %eax,%eax; ret
1:  mov $4,%rax; test %rsi,%rsi; jz 9f; mov $5,%rax; ret
2:  mov $26,%rax; test %rsi,%rsi; jz 9f; mov $27,%rax; ret
3:  mov $29,%rax; test %rsi,%rsi; jz 9f; mov $30,%rax; ret
4:  mov $11,%rax; test %rsi,%rsi; jz 9f; mov $12,%rax; ret
5:  mov $31,%rax; test %rsi,%rsi; jz 9f; mov $32,%rax; ret
6:  mov $16,%rax; test %rsi,%rsi; jz 9f; mov $17,%rax; ret
7:  mov $19,%rax; test %rsi,%rsi; jz 9f; mov $20,%rax; ret
8:  mov $34,%rax; test %rsi,%rsi; jz 9f; mov $35,%rax; ret
9:  ret
tr_deref_kind: # rdi ref kind -> rax base kind or 0
    cmp $4,%rdi; je 1f; cmp $5,%rdi; je 1f
    cmp $26,%rdi; je 2f; cmp $27,%rdi; je 2f
    cmp $29,%rdi; je 3f; cmp $30,%rdi; je 3f
    cmp $11,%rdi; je 4f; cmp $12,%rdi; je 4f
    cmp $31,%rdi; je 5f; cmp $32,%rdi; je 5f
    cmp $16,%rdi; je 6f; cmp $17,%rdi; je 6f
    cmp $19,%rdi; je 7f; cmp $20,%rdi; je 7f
    cmp $34,%rdi; je 8f; cmp $35,%rdi; je 8f
    xor %eax,%eax; ret
1:  mov $1,%rax; ret
2:  mov $2,%rax; ret
3:  mov $28,%rax; ret
4:  mov $6,%rax; ret
5:  mov $7,%rax; ret
6:  mov $13,%rax; ret
7:  mov $18,%rax; ret
8:  mov $33,%rax; ret
tr_base_cat: # rdi kind -> rax category kind
    cmp $11,%rdi; je 1f; cmp $12,%rdi; je 1f
    cmp $31,%rdi; je 2f; cmp $32,%rdi; je 2f
    mov %rdi,%rax; ret
1:  mov $6,%rax; ret
2:  mov $7,%rax; ret
tr_decl_base: # rdi kind rsi aux -> rax base decl idx, rdx decl kind296
    push %rbp; mov %rsp,%rbp; sub $16,%rsp
    mov %rsi,-8(%rbp); call decl_entry_for
    mov 296(%rax),%rdx; cmp $2,%rdx; jne 1f
    mov 288(%rax),%rax; leave; ret
1:  mov -8(%rbp),%rax; leave; ret
tr_type_covers: # rdi entry k rsi entry aux rdx query k rcx query aux -> 1/0
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    call tr_base_cat; mov %rax,-40(%rbp)
    mov -24(%rbp),%rdi; call tr_base_cat; cmp -40(%rbp),%rax; jne 9f
    cmpq $6,-40(%rbp); je 1f; cmpq $7,-40(%rbp); je 1f
    mov $1,%rax; leave; ret
1:  mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call tr_decl_base
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov -24(%rbp),%rdi; mov -32(%rbp),%rsi; call tr_decl_base
    cmp -40(%rbp),%rax; jne 9f
    mov -16(%rbp),%rax; cmp -32(%rbp),%rax; je 8f
    cmpq $1,-48(%rbp); je 8f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call type_has_param
    test %rax,%rax; jz 9f
    mov -24(%rbp),%rdi; mov -32(%rbp),%rsi; call type_has_param
    test %rax,%rax; jnz 9f
8:  mov $1,%rax; leave; ret
9:  xor %eax,%eax; leave; ret
tr_type_overlap: # rdi ak rsi aaux rdx bk rcx baux -> 1/0
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    call tr_type_covers; test %rax,%rax; jnz 8f
    mov -24(%rbp),%rdi; mov -32(%rbp),%rsi; mov -8(%rbp),%rdx; mov -16(%rbp),%rcx
    call tr_type_covers; leave; ret
8:  mov $1,%rax; leave; ret
tr_is_super: # rdi sub rsi super -> 1 if super reachable via supertraits
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); xor %rbx,%rbx
1:  lea tr_super_n(%rip),%rax; mov -8(%rbp),%rcx
    cmp (%rax,%rcx,8),%rbx; jae 9f
    lea tr_supers(%rip),%rax; mov -8(%rbp),%rcx; shl $2,%rcx; add %rbx,%rcx
    mov (%rax,%rcx,8),%rax; cmp -16(%rbp),%rax; je 8f
    mov %rax,%rdi; mov -16(%rbp),%rsi; push %rbx; call tr_is_super; pop %rbx
    test %rax,%rax; jnz 8f; inc %rbx; jmp 1b
8:  mov $1,%rax; pop %rbx; leave; ret
9:  xor %eax,%eax; pop %rbx; leave; ret
tr_trait_has: # rdi sub rsi target -> 1 if sub==target or target is super
    cmp %rsi,%rdi; je 1f; jmp tr_is_super
1:  mov $1,%rax; ret
# step46 GAT helpers. Param kind 0 none, 1 lifetime, 2 type.
gat_parse_decl_param: # pos after assoc name -> rax pkind, gat_name_*
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    movq $0,gat_name_ptr(%rip); movq $0,gat_name_len(%rip)
    mov $60,%rdi; call acceptc; test %rax,%rax; jz 9f
    movq $2,-8(%rbp)
    mov $39,%rdi; call acceptc; test %rax,%rax; jz 1f
    movq $1,-8(%rbp)
1:  call peekident; test %rdx,%rdx; jz die_trait
    mov %rax,gat_name_ptr(%rip); mov %rdx,gat_name_len(%rip)
    add %rdx,pos(%rip)
    mov $62,%rdi; call expectc
    mov -8(%rbp),%rax; leave; ret
9:  xor %eax,%eax; leave; ret
gat_pkind_of: # rdi nameptr rsi namelen -> rax pkind or -1 (any trait)
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx; push %r12
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); xor %rbx,%rbx
1:  cmp tr_trait_count(%rip),%rbx; jae 9f
    xor %r12,%r12
2:  lea tr_assoc_n(%rip),%rax; cmp (%rax,%rbx,8),%r12; jae 3f
    lea tr_assoc_ptrs(%rip),%rax; mov %rbx,%rcx; shl $2,%rcx; add %r12,%rcx
    mov (%rax,%rcx,8),%rdi
    lea tr_assoc_lens(%rip),%rax; mov %rbx,%rcx; shl $2,%rcx; add %r12,%rcx
    mov (%rax,%rcx,8),%rsi; mov -8(%rbp),%rdx; mov -16(%rbp),%rcx
    push %rbx; push %r12; call tr_name_eq; pop %r12; pop %rbx
    test %rax,%rax; jz 21f
    lea tr_assoc_pkind(%rip),%rax; mov %rbx,%rcx; shl $2,%rcx; add %r12,%rcx
    mov (%rax,%rcx,8),%rax; pop %r12; pop %rbx; leave; ret
21: inc %r12; jmp 2b
3:  inc %rbx; jmp 1b
9:  mov $-1,%rax; pop %r12; pop %rbx; leave; ret
gat_subst_binding: # rdi bk rsi baux rdx slot rcx argk r8 argaux
    # -> rax kind rdx aux; substitute arg for param slot in binding
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp); mov %r8,-40(%rbp)
    mov subst_n(%rip),%rax; mov %rax,-48(%rbp)
    lea subst_kind(%rip),%rax; mov -24(%rbp),%rcx; mov (%rax,%rcx,8),%rax
    mov %rax,-56(%rbp)
    lea subst_aux(%rip),%rax; mov -24(%rbp),%rcx; mov (%rax,%rcx,8),%rax
    mov %rax,-64(%rbp)
    mov -24(%rbp),%rax; inc %rax; cmp subst_n(%rip),%rax; jbe 1f
    mov %rax,subst_n(%rip)
1:  lea subst_kind(%rip),%rax; mov -24(%rbp),%rcx
    mov -32(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea subst_aux(%rip),%rax; mov -24(%rbp),%rcx
    mov -40(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call subst_type
    mov %rax,-8(%rbp); mov %rdx,-16(%rbp)
    mov -48(%rbp),%rax; mov %rax,subst_n(%rip)
    lea subst_kind(%rip),%rax; mov -24(%rbp),%rcx
    mov -56(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea subst_aux(%rip),%rax; mov -24(%rbp),%rcx
    mov -64(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    mov -8(%rbp),%rax; mov -16(%rbp),%rdx; leave; ret
gat_param_mask: # rdi kind rsi aux -> rax bitmask of param slots mentioned
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); movq $0,-24(%rbp)
    cmp $13,%rdi; je 13f; cmp $16,%rdi; je 13f; cmp $17,%rdi; je 13f
    cmp $9,%rdi; je 9f; cmp $10,%rdi; je 10f
    cmp $6,%rdi; je 6f; cmp $7,%rdi; je 6f
    cmp $49,%rdi; je 38f
    cmp $36,%rdi; je 36f; cmp $37,%rdi; je 36f
    xor %eax,%eax; pop %rbx; leave; ret
13: mov $1,%rax; mov -16(%rbp),%rcx; cmp $8,%rcx; jae 131f
    shl %cl,%rax; pop %rbx; leave; ret
131: mov $255,%rax; pop %rbx; leave; ret
9:  cmpq $0,-16(%rbp); je 91f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call gat_param_mask
    pop %rbx; leave; ret
91: xor %eax,%eax; pop %rbx; leave; ret
10: cmpq $0,-16(%rbp); je 91b
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call gat_param_mask; mov %rax,-24(%rbp)
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call gat_param_mask
    or -24(%rbp),%rax; pop %rbx; leave; ret
39: mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg; cmp $0,%rax; jl 8f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call type_has_param; jmp 99f
38: mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call gat_param_mask; mov %rax,-24(%rbp)
    lea typepool(%rip),%rax; mov -16(%rbp),%rcx; dec %rcx; shl $6,%rcx
    add %rcx,%rax; mov 40(%rax),%rdi; mov 48(%rax),%rsi
    call gat_param_mask
    or -24(%rbp),%rax; pop %rbx; leave; ret
36: cmpq $0,-16(%rbp); je 91b
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call gat_param_mask
    pop %rbx; leave; ret
6:  mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call decl_entry_for
    cmpq $2,296(%rax); jne 91b
    mov %rax,-32(%rbp); xor %rbx,%rbx
61: mov -32(%rbp),%rax; cmp 280(%rax),%rbx; jae 62f
    lea 384(%rax),%rcx; mov %rbx,%rdx; shl $4,%rdx; add %rdx,%rcx
    mov (%rcx),%rdi; mov 8(%rcx),%rsi; push %rbx
    call gat_param_mask; pop %rbx; or %rax,-24(%rbp)
    inc %rbx; jmp 61b
62: mov -24(%rbp),%rax; pop %rbx; leave; ret
tr_assoc_decl: # rdi tidx rsi nameptr rdx namelen -> rax 1/0, assoc_owner
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); xor %rbx,%rbx
1:  lea tr_assoc_n(%rip),%rax; mov -8(%rbp),%rcx
    cmp (%rax,%rcx,8),%rbx; jae 2f
    lea tr_assoc_ptrs(%rip),%rax; mov -8(%rbp),%rcx; shl $2,%rcx; add %rbx,%rcx
    mov (%rax,%rcx,8),%rdi
    lea tr_assoc_lens(%rip),%rax; mov -8(%rbp),%rcx; shl $2,%rcx; add %rbx,%rcx
    mov (%rax,%rcx,8),%rsi; mov -16(%rbp),%rdx; mov -24(%rbp),%rcx
    push %rbx; call tr_name_eq; pop %rbx
    test %rax,%rax; jz 11f
    mov -8(%rbp),%rax; mov %rax,assoc_owner(%rip)
    mov $1,%rax; pop %rbx; leave; ret
11: inc %rbx; jmp 1b
2:  xor %rbx,%rbx
21: lea tr_super_n(%rip),%rax; mov -8(%rbp),%rcx
    cmp (%rax,%rcx,8),%rbx; jae 9f
    lea tr_supers(%rip),%rax; mov -8(%rbp),%rcx; shl $2,%rcx; add %rbx,%rcx
    mov (%rax,%rcx,8),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    push %rbx; call tr_assoc_decl; pop %rbx
    test %rax,%rax; jnz 8f; inc %rbx; jmp 21b
8:  mov $1,%rax; pop %rbx; leave; ret
9:  xor %eax,%eax; pop %rbx; leave; ret
tr_assoc_lookup: # rdi hint(-1 any) rsi tk rdx taux rcx name r8 namelen
    # -> rax 0 none 1 resolved 2 unresolved; assoc_out_kind/aux
    push %rbp; mov %rsp,%rbp; sub $288,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp); mov %r8,-40(%rbp)
    movq $0,-48(%rbp); movq $0,-56(%rbp); movq $0,-64(%rbp); movq $0,-72(%rbp)
    xor %rbx,%rbx
1:  cmp tr_assoc_impl_count(%rip),%rbx; jae 9f
    lea tr_assoc_impls(%rip),%rax; mov %rbx,%rcx; shl $6,%rcx; add %rcx,%rax
    mov %rax,-80(%rbp)
    mov 24(%rax),%rdi; mov 32(%rax),%rsi; mov -32(%rbp),%rdx; mov -40(%rbp),%rcx
    push %rbx; call tr_name_eq; pop %rbx; test %rax,%rax; jz 7f
    cmpq $0,-8(%rbp); jl 2f
    mov -8(%rbp),%rdi; mov -80(%rbp),%rax; mov (%rax),%rsi
    push %rbx; call tr_trait_has; pop %rbx; test %rax,%rax; jz 7f
2:  mov -80(%rbp),%rax; mov 8(%rax),%rdi; mov 16(%rax),%rsi
    mov -16(%rbp),%rdx; mov -24(%rbp),%rcx
    push %rbx; call tr_type_covers; pop %rbx; test %rax,%rax; jz 7f
    mov -80(%rbp),%rax; mov 56(%rax),%rcx
    mov %rcx,%rdx; and $3,%rdx; mov %rdx,gat_pkind(%rip)
    shr $2,%rcx; mov %rcx,gat_slot(%rip)
    mov -80(%rbp),%rax; mov 40(%rax),%rcx; mov %rcx,-88(%rbp)
    mov 48(%rax),%rcx; mov %rcx,-96(%rbp)
    # resolve binding if it mentions params and query is instantiation
    cmpq $13,-88(%rbp); je 3f; cmpq $16,-88(%rbp); je 3f
    cmpq $17,-88(%rbp); je 3f; cmpq $33,-88(%rbp); je 3f
    cmpq $34,-88(%rbp); je 3f; cmpq $35,-88(%rbp); je 3f
    mov -88(%rbp),%rdi; mov -96(%rbp),%rsi
    push %rbx; call type_has_param; pop %rbx; test %rax,%rax; jz 5f
3:  cmpq $6,-16(%rbp); je 31f; cmpq $7,-16(%rbp); je 31f
    cmpq $11,-16(%rbp); je 31f; cmpq $12,-16(%rbp); je 31f
    cmpq $31,-16(%rbp); je 31f; cmpq $32,-16(%rbp); je 31f; jmp 5f
31: mov -16(%rbp),%rdi; mov -24(%rbp),%rsi
    push %rbx; call decl_entry_for; pop %rbx
    cmpq $2,296(%rax); jne 5f; mov %rax,-104(%rbp)
    # save subst context at -112..-200
    mov subst_n(%rip),%rax; mov %rax,-112(%rbp)
    mov subst_self_kind(%rip),%rax; mov %rax,-120(%rbp)
    mov subst_self_aux(%rip),%rax; mov %rax,-128(%rbp)
    xor %rcx,%rcx
32: cmp $4,%rcx; jae 33f
    lea subst_kind(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea -168(%rbp),%rdx; mov %rax,(%rdx,%rcx,8)
    lea subst_aux(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea -200(%rbp),%rdx; mov %rax,(%rdx,%rcx,8)
    inc %rcx; jmp 32b
33: mov -104(%rbp),%rax; mov 280(%rax),%rax; mov %rax,subst_n(%rip)
    mov -16(%rbp),%rax; mov %rax,subst_self_kind(%rip)
    mov -24(%rbp),%rax; mov %rax,subst_self_aux(%rip)
    xor %rcx,%rcx
34: cmp subst_n(%rip),%rcx; jae 35f
    mov -104(%rbp),%rax; lea 384(%rax),%rdx; mov %rcx,%r8; shl $4,%r8; add %r8,%rdx
    mov (%rdx),%rax; lea subst_kind(%rip),%r8; mov %rax,(%r8,%rcx,8)
    mov 8(%rdx),%rax; lea subst_aux(%rip),%r8; mov %rax,(%r8,%rcx,8)
    inc %rcx; jmp 34b
35: mov -88(%rbp),%rdi; mov -96(%rbp),%rsi
    push %rbx; call subst_type; pop %rbx
    mov %rax,-88(%rbp); mov %rdx,-96(%rbp)
    mov -112(%rbp),%rax; mov %rax,subst_n(%rip)
    mov -120(%rbp),%rax; mov %rax,subst_self_kind(%rip)
    mov -128(%rbp),%rax; mov %rax,subst_self_aux(%rip)
    xor %rcx,%rcx
36: cmp $4,%rcx; jae 5f
    lea -168(%rbp),%rdx; mov (%rdx,%rcx,8),%rax
    lea subst_kind(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea -200(%rbp),%rdx; mov (%rdx,%rcx,8),%rax
    lea subst_aux(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    inc %rcx; jmp 36b
5:  # unresolved?
    movq $0,-72(%rbp)
    cmpq $33,-88(%rbp); je 51f; cmpq $34,-88(%rbp); je 51f
    cmpq $35,-88(%rbp); je 51f; cmpq $49,-88(%rbp); je 51f
    mov -88(%rbp),%rdi; mov -96(%rbp),%rsi
    push %rbx; call gat_param_mask; pop %rbx
    cmpq $2,gat_pkind(%rip); jne 501f
    mov $1,%rcx; push %rax; mov gat_slot(%rip),%rax
    mov %rax,%rcx; pop %rax
    mov $1,%rdx; shl %cl,%rdx; not %rdx; and %rdx,%rax
501: test %rax,%rax; jz 52f
51: movq $1,-72(%rbp)
52: cmpq $0,-48(%rbp); jne 6f
    movq $1,-48(%rbp); mov -88(%rbp),%rax; mov %rax,-56(%rbp)
    mov -96(%rbp),%rax; mov %rax,-64(%rbp)
    mov -72(%rbp),%rax; mov %rax,-208(%rbp); jmp 7f
6:  mov -88(%rbp),%rdi; mov -96(%rbp),%rsi; mov -56(%rbp),%rdx; mov -64(%rbp),%rcx
    push %rbx; call types_compat; pop %rbx; test %rax,%rax; jz die_trait
    mov -56(%rbp),%rdi; mov -64(%rbp),%rsi; mov -88(%rbp),%rdx; mov -96(%rbp),%rcx
    push %rbx; call types_compat; pop %rbx; test %rax,%rax; jz die_trait
7:  inc %rbx; jmp 1b
9:  cmpq $0,-48(%rbp); je 91f
    mov -56(%rbp),%rax; mov %rax,assoc_out_kind(%rip)
    mov -64(%rbp),%rax; mov %rax,assoc_out_aux(%rip)
    cmpq $0,-208(%rbp); jne 92f; mov $1,%rax; pop %rbx; leave; ret
92: mov $2,%rax; pop %rbx; leave; ret
91: xor %eax,%eax; pop %rbx; leave; ret
tr_resolve_projection: # rdi basek rsi baseaux rdx name rcx namelen
    # -> rax kind, tr_aux_out aux; die_trait unknown
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    cmp $18,%rdi; je 18f; cmp $13,%rdi; je 13f
    cmp $33,%rdi; je die_trait; cmp $34,%rdi; je die_trait
    cmp $35,%rdi; je die_trait
    mov $-1,%rdi; mov -8(%rbp),%rsi; mov -16(%rbp),%rdx
    mov -24(%rbp),%rcx; mov -32(%rbp),%r8; call tr_assoc_lookup
    test %rax,%rax; jz die_trait; cmp $2,%rax; je 1f
    cmpq $2,gat_pkind(%rip); jne 11f
    mov assoc_out_kind(%rip),%rdi; mov assoc_out_aux(%rip),%rsi
    mov gat_slot(%rip),%rdx; mov gat_arg_kind(%rip),%rcx
    mov gat_arg_aux(%rip),%r8; call gat_subst_binding
    mov %rdx,tr_aux_out(%rip); leave; ret
11: mov assoc_out_aux(%rip),%rax; mov %rax,tr_aux_out(%rip)
    mov assoc_out_kind(%rip),%rax; leave; ret
1:  cmpq $2,gat_pkind(%rip); jne 12f
    mov gat_arg_kind(%rip),%rax; mov %rax,intern_x1(%rip)
    mov gat_arg_aux(%rip),%rax; mov %rax,intern_x2(%rip)
    mov $49,%rdi; jmp 13f
12: mov $33,%rdi
13: mov -8(%rbp),%rsi; mov -16(%rbp),%rdx
    mov -24(%rbp),%rcx; mov -32(%rbp),%r8; call intern_type
    mov %rax,tr_aux_out(%rip)
    cmpq $2,gat_pkind(%rip); je 14f; mov $33,%rax; leave; ret
14: mov $49,%rax; leave; ret
18: cmpq $0,tr_sig_mode(%rip); je 181f
    cmpq $0,cur_trait_idx(%rip); jl die_trait
    mov cur_trait_idx(%rip),%rdi; mov -24(%rbp),%rsi; mov -32(%rbp),%rdx
    call tr_assoc_decl; test %rax,%rax; jz die_trait
    cmpq $2,gat_pkind(%rip); jne 180f
    mov gat_arg_kind(%rip),%rax; mov %rax,intern_x1(%rip)
    mov gat_arg_aux(%rip),%rax; mov %rax,intern_x2(%rip)
    mov $49,%rdi; jmp 1801f
180: mov $33,%rdi
1801: mov $18,%rsi; xor %rdx,%rdx
    mov -24(%rbp),%rcx; mov -32(%rbp),%r8; call intern_type
    mov %rax,tr_aux_out(%rip)
    cmpq $2,gat_pkind(%rip); je 1802f; mov $33,%rax; leave; ret
1802: mov $49,%rax; leave; ret
181: cmpq $0,tr_ctx_kind(%rip); je die_trait
    mov tr_ctx_trait(%rip),%rdi; mov tr_ctx_kind(%rip),%rsi
    mov tr_ctx_aux(%rip),%rdx; mov -24(%rbp),%rcx; mov -32(%rbp),%r8
    call tr_assoc_lookup
    test %rax,%rax; jz die_trait; cmp $2,%rax; je 182f
    cmpq $2,gat_pkind(%rip); jne 1811f
    mov assoc_out_kind(%rip),%rdi; mov assoc_out_aux(%rip),%rsi
    mov gat_slot(%rip),%rdx; mov gat_arg_kind(%rip),%rcx
    mov gat_arg_aux(%rip),%r8; call gat_subst_binding
    mov %rdx,tr_aux_out(%rip); leave; ret
1811: mov assoc_out_aux(%rip),%rax; mov %rax,tr_aux_out(%rip)
    mov assoc_out_kind(%rip),%rax; leave; ret
182: cmpq $2,gat_pkind(%rip); jne 1820f
    mov gat_arg_kind(%rip),%rax; mov %rax,intern_x1(%rip)
    mov gat_arg_aux(%rip),%rax; mov %rax,intern_x2(%rip)
    mov $49,%rdi; jmp 1821f
1820: mov $33,%rdi
1821: mov tr_ctx_kind(%rip),%rsi; mov tr_ctx_aux(%rip),%rdx
    mov -24(%rbp),%rcx; mov -32(%rbp),%r8; call intern_type
    mov %rax,tr_aux_out(%rip)
    cmpq $2,gat_pkind(%rip); je 1822f; mov $33,%rax; leave; ret
1822: mov $49,%rax; leave; ret
13: cmpq $0,gp_concrete(%rip); je 131f
    mov -16(%rbp),%rcx; cmp $4,%rcx; jae 131f
    lea subst_kind(%rip),%rax; mov (%rax,%rcx,8),%rax; test %rax,%rax; jz 131f
    cmp $13,%rax; je 132f
    mov %rax,-40(%rbp)
    lea subst_aux(%rip),%rax; mov -16(%rbp),%rcx; mov (%rax,%rcx,8),%rax
    mov %rax,-48(%rbp)
    mov -40(%rbp),%rdi; mov -48(%rbp),%rsi; mov -24(%rbp),%rdx; mov -32(%rbp),%rcx
    call tr_resolve_projection; leave; ret
132: lea subst_aux(%rip),%rax; mov -16(%rbp),%rcx; mov (%rax,%rcx,8),%rdx
    cmpq $2,gat_pkind(%rip); jne 1320f
    push %rdx
    mov gat_arg_kind(%rip),%rax; mov %rax,intern_x1(%rip)
    mov gat_arg_aux(%rip),%rax; mov %rax,intern_x2(%rip)
    pop %rdx; mov $49,%rdi; jmp 1321f
1320: mov $33,%rdi
1321: mov $13,%rsi; mov -24(%rbp),%rcx; mov -32(%rbp),%r8
    call intern_type; mov %rax,tr_aux_out(%rip)
    cmpq $2,gat_pkind(%rip); je 1322f; mov $33,%rax; leave; ret
1322: mov $49,%rax; leave; ret
131: cmpq $2,gat_pkind(%rip); jne 1310f
    mov gat_arg_kind(%rip),%rax; mov %rax,intern_x1(%rip)
    mov gat_arg_aux(%rip),%rax; mov %rax,intern_x2(%rip)
    mov $49,%rdi; jmp 1311f
1310: mov $33,%rdi
1311: mov $13,%rsi; mov -16(%rbp),%rdx
    mov -24(%rbp),%rcx; mov -32(%rbp),%r8; call intern_type
    mov %rax,tr_aux_out(%rip)
    cmpq $2,gat_pkind(%rip); je 1312f; mov $33,%rax; leave; ret
1312: mov $49,%rax; leave; ret
tr_object_safe: # rdi tidx; die_trait if generic method/assoc in hierarchy
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rdi,-8(%rbp)
    lea tr_assoc_n(%rip),%rax; cmpq $0,(%rax,%rdi,8); jne die_trait
    call tr_trait_entry; mov %rax,-16(%rbp); xor %rbx,%rbx
1:  mov -16(%rbp),%rax; cmp 16(%rax),%rbx; jae 2f
    lea 24(%rax),%rcx; mov %rbx,%rdx; shl $8,%rdx; add %rdx,%rcx
    cmpq $0,184(%rcx); jne die_trait; inc %rbx; jmp 1b
2:  xor %rbx,%rbx
21: lea tr_super_n(%rip),%rax; mov -8(%rbp),%rcx
    cmp (%rax,%rcx,8),%rbx; jae 9f
    lea tr_supers(%rip),%rax; mov -8(%rbp),%rcx; shl $2,%rcx; add %rbx,%rcx
    mov (%rax,%rcx,8),%rdi; push %rbx; call tr_object_safe; pop %rbx
    inc %rbx; jmp 21b
9:  pop %rbx; leave; ret
cg_const_arg: # -> rax value 1..64
    call scan_number; test %rdx,%rdx; jz die_type
    test %rax,%rax; jz die_bounds; cmp $64,%rax; ja die_bounds; ret
parse_gen_params: # rdi base_n, pos at '<'; gp_ptrs[0..base) preset by caller
    # -> gp_tmp_* ; gp_n=base+tmp_n, gp_concrete=0
    push %rbp; mov %rsp,%rbp; sub $80,%rsp; push %rbx; push %r12
    mov %rdi,-8(%rbp); movq $0,gp_tmp_n(%rip); movq $0,gp_concrete(%rip); movq $0,gp_tmp_cmask(%rip)
    xor %rcx,%rcx
1:  cmp $4,%rcx; jae 2f
    lea gp_tmp_bounds(%rip),%rax; movq $-1,(%rax,%rcx,8)
    lea gp_tmp_assoc_np(%rip),%rax; movq $0,(%rax,%rcx,8)
    lea gp_tmp_assoc_nl(%rip),%rax; movq $0,(%rax,%rcx,8)
    lea gp_tmp_assoc_ek(%rip),%rax; movq $0,(%rax,%rcx,8)
    lea gp_tmp_assoc_ea(%rip),%rax; movq $0,(%rax,%rcx,8)
    inc %rcx; jmp 1b
2:  cmpq $0,s46_angle_open(%rip); jne 21f
    mov $60,%rdi; call expectc; jmp 3f
21: movq $0,s46_angle_open(%rip)
3:  call peekc; cmp $39,%rax; jne 30f
    cmpq $2,lt_decl_count(%rip); jae die_lifetime
    incq pos(%rip)
    call peekident; test %rdx,%rdx; jz die_lifetime
    mov %rax,-64(%rbp); mov %rdx,-72(%rbp)
    mov lt_decl_count(%rip),%rcx
    lea lt_decl_ptrs(%rip),%rsi; mov %rax,(%rsi,%rcx,8)
    lea lt_decl_lens(%rip),%rsi; mov %rdx,(%rsi,%rcx,8)
    add %rdx,pos(%rip); incq lt_decl_count(%rip)
    mov $58,%rdi; call acceptc; test %rax,%rax; jz 22f
    mov $39,%rdi; call expectc
    call peekident; test %rdx,%rdx; jz die_lifetime
    mov %rdx,%rcx; mov %rax,%rdx
    mov -64(%rbp),%rdi; mov -72(%rbp),%rsi
    mov %rax,%rdx; add %rcx,pos(%rip)
    call s46_lt_add
22: mov $44,%rdi; call acceptc; test %rax,%rax; jnz 3b
    mov $62,%rdi; call expectc
    pop %r12; pop %rbx; leave; ret
30: cmpq $2,gp_tmp_n(%rip); jae die_trait
    mov $79,%rdi; call acceptkw; mov %rax,cg_isconst(%rip)
    mov -8(%rbp),%rax; add gp_tmp_n(%rip),%rax; cmp $2,%rax; ja die_trait
    call peekident; test %rdx,%rdx; jz die_trait
    mov %rax,-16(%rbp); mov %rdx,-24(%rbp)
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    test %rax,%rax; jnz die_trait
    mov -24(%rbp),%rax; add %rax,pos(%rip)
    xor %rbx,%rbx
31: mov -8(%rbp),%rax; add gp_tmp_n(%rip),%rax; cmp %rax,%rbx; jae 32f
    lea gp_ptrs(%rip),%rax; mov (%rax,%rbx,8),%rdi
    lea gp_lens(%rip),%rax; mov (%rax,%rbx,8),%rsi
    mov -16(%rbp),%rdx; mov -24(%rbp),%rcx
    push %rbx; call tr_name_eq; pop %rbx; test %rax,%rax; jnz die_trait
    inc %rbx; jmp 31b
32: mov gp_tmp_n(%rip),%rcx
    lea gp_tmp_ptrs(%rip),%rax; mov -16(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea gp_tmp_lens(%rip),%rax; mov -24(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    mov -8(%rbp),%rcx; add gp_tmp_n(%rip),%rcx
    lea gp_ptrs(%rip),%rax; mov -16(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea gp_lens(%rip),%rax; mov -24(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    incq gp_tmp_n(%rip)
    mov -8(%rbp),%rax; add gp_tmp_n(%rip),%rax; mov %rax,gp_n(%rip)
    movq $0,-32(%rbp) # bound slots used for this param
    cmpq $0,cg_isconst(%rip); je 302f
    mov $58,%rdi; call expectc; call parse_type; cmp $1,%rax; jne die_type
    mov gp_tmp_n(%rip),%rcx; dec %rcx; mov $1,%rax; shl %cl,%rax; or %rax,gp_tmp_cmask(%rip)
    mov -8(%rbp),%rcx; add gp_tmp_n(%rip),%rcx; dec %rcx; lea subst_kind(%rip),%rax; movq $50,(%rax,%rcx,8)
    lea subst_aux(%rip),%rax; movq $0,(%rax,%rcx,8); jmp 6f
302:
    mov $58,%rdi; call acceptc; test %rax,%rax; jz 6f
4:  call accept_for_lt
4:  call peekident; test %rdx,%rdx; jz die_trait
    mov %rax,-48(%rbp); mov %rdx,-56(%rbp)
    mov %rax,%rdi; mov %rdx,%rsi; call s46_bound_kind
    test %rax,%rax; jz 40f
    neg %rax; sub $2,%rax; mov %rax,-40(%rbp)
    mov -56(%rbp),%rax; add %rax,pos(%rip)
    jmp 5f
40: mov -48(%rbp),%rdi; mov -56(%rbp),%rsi
    mov -56(%rbp),%rax; add %rax,pos(%rip); call tr_find_trait
    cmp $0,%rax; jl die_trait; mov %rax,-40(%rbp)
    call peekc; cmp $60,%rax; jne 5f
    incq pos(%rip)
41: call peekident; test %rdx,%rdx; jz die_trait
    mov %rax,-48(%rbp); mov %rdx,-56(%rbp); add %rdx,pos(%rip)
    mov -40(%rbp),%rdi; mov -48(%rbp),%rsi; mov -56(%rbp),%rdx; call tr_assoc_decl
    test %rax,%rax; jz die_trait
    mov $61,%rdi; call expectc
    call parse_type; mov %rax,-64(%rbp)
    mov parsed_aux(%rip),%rax; mov %rax,-72(%rbp)
    cmpq $2,-32(%rbp); jae die_trait
    mov gp_tmp_n(%rip),%rcx; dec %rcx; shl $1,%rcx; add -32(%rbp),%rcx
    lea gp_tmp_bounds(%rip),%rax; mov -40(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea gp_tmp_assoc_np(%rip),%rax; mov -48(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea gp_tmp_assoc_nl(%rip),%rax; mov -56(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea gp_tmp_assoc_ek(%rip),%rax; mov -64(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea gp_tmp_assoc_ea(%rip),%rax; mov -72(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    incq -32(%rbp)
    mov $44,%rdi; call acceptc; test %rax,%rax; jnz 41b
    mov $62,%rdi; call expectc; jmp 51f
5:  cmpq $2,-32(%rbp); jae die_trait
    mov gp_tmp_n(%rip),%rcx; dec %rcx; shl $1,%rcx; add -32(%rbp),%rcx
    lea gp_tmp_bounds(%rip),%rax; mov -40(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    incq -32(%rbp)
51: mov $43,%rdi; call acceptc; test %rax,%rax; jnz 4b
6:  mov $44,%rdi; call acceptc; test %rax,%rax; jnz 3b
    mov $62,%rdi; call expectc
    pop %r12; pop %rbx; leave; ret
copy_bounds_to_fn: # rdi fidx rsi param offset rdx nparams; bound_src_* set
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rsi,%rbx; shl $1,%rbx
1:  cmp $4,%rbx; jae 9f
    mov %rbx,%rcx; mov -16(%rbp),%rax; shl $1,%rax; sub %rax,%rcx
    mov %rcx,-32(%rbp)
    mov -8(%rbp),%rax; shl $2,%rax; add %rbx,%rax; mov %rax,-40(%rbp)
    mov -24(%rbp),%rax; shl $1,%rax; cmp %rax,%rcx; jae 2f
    mov bound_src_bounds(%rip),%rax; mov -32(%rbp),%rcx
    mov (%rax,%rcx,8),%rdx; jmp 3f
2:  mov $-1,%rdx
3:  lea gen_bounds(%rip),%rax; mov -8(%rbp),%rcx; shl $5,%rcx
    add %rcx,%rax; mov %rdx,(%rax,%rbx,8)
    mov -24(%rbp),%rax; shl $1,%rax; cmp %rax,-32(%rbp); jae 4f
    mov bound_src_anp(%rip),%rax; mov -32(%rbp),%rcx
    mov (%rax,%rcx,8),%rdx; jmp 5f
4:  xor %edx,%edx
5:  lea fn_bound_assoc_np(%rip),%rax; mov -40(%rbp),%rcx
    mov %rdx,(%rax,%rcx,8)
    mov -24(%rbp),%rax; shl $1,%rax; cmp %rax,-32(%rbp); jae 6f
    mov bound_src_anl(%rip),%rax; mov -32(%rbp),%rcx
    mov (%rax,%rcx,8),%rdx
    lea fn_bound_assoc_nl(%rip),%rax; mov -40(%rbp),%rcx
    mov %rdx,(%rax,%rcx,8)
    mov bound_src_aek(%rip),%rax; mov -32(%rbp),%rcx
    mov (%rax,%rcx,8),%rdx
    lea fn_bound_assoc_ek(%rip),%rax; mov -40(%rbp),%rcx
    mov %rdx,(%rax,%rcx,8)
    mov bound_src_aea(%rip),%rax; mov -32(%rbp),%rcx
    mov (%rax,%rcx,8),%rdx
    lea fn_bound_assoc_ea(%rip),%rax; mov -40(%rbp),%rcx
    mov %rdx,(%rax,%rcx,8)
6:  inc %rbx; jmp 1b
9:  pop %rbx; leave; ret
tr_check_assoc_bound: # rdi tidx rsi tk rdx taux rcx name r8 namelen
    # assoc_exp_kind/aux = expected (may mention params); subst_* current
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp); mov %r8,-40(%rbp)
    mov assoc_exp_kind(%rip),%rdi; mov assoc_exp_aux(%rip),%rsi
    call subst_type; mov %rax,-48(%rbp); mov %rdx,assoc_exp_aux(%rip)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; mov -40(%rbp),%r8; call tr_assoc_lookup
    cmp $1,%rax; jne die_trait
    mov -48(%rbp),%rax; cmp assoc_out_kind(%rip),%rax; jne 1f
    mov assoc_exp_aux(%rip),%rax; cmp assoc_out_aux(%rip),%rax; je 9f
1:  mov -48(%rbp),%rdi; mov assoc_exp_aux(%rip),%rsi
    mov assoc_out_kind(%rip),%rdx; mov assoc_out_aux(%rip),%rcx
    call types_compat; test %rax,%rax; jz die_trait
    mov assoc_out_kind(%rip),%rdi; mov assoc_out_aux(%rip),%rsi
    mov -48(%rbp),%rdx; mov assoc_exp_aux(%rip),%rcx
    call types_compat; test %rax,%rax; jz die_trait
9:  leave; ret
tr_impl_exists: # rdi tidx rsi tk rdx taux -> rax 1/0 (generic impl covers)
    cmp $3,%rdi; jae 1f
    cmp $6,%rsi; jne 9f
    mov %rdx,%rdi; jmp has_drop_impl
1:  push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); xor %rbx,%rbx
2:  cmp tr_impl_count(%rip),%rbx; jae 9f
    lea tr_impls(%rip),%rax; mov %rbx,%rcx; shl $7,%rcx; add %rcx,%rax
    mov -8(%rbp),%rcx; cmp %rcx,(%rax); jne 3f
    mov 8(%rax),%rdi; mov 16(%rax),%rsi; mov -16(%rbp),%rdx; mov -24(%rbp),%rcx
    push %rbx; call tr_type_covers; pop %rbx; test %rax,%rax; jnz 8f
3:  inc %rbx; jmp 2b
8:  mov $1,%rax; pop %rbx; leave; ret
9:  xor %eax,%eax; pop %rbx; leave; ret
tr_impl_overlap: # rdi tidx rsi tk rdx taux -> 1 if overlapping impl exists
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); xor %rbx,%rbx
1:  cmp tr_impl_count(%rip),%rbx; jae 9f
    lea tr_impls(%rip),%rax; mov %rbx,%rcx; shl $7,%rcx; add %rcx,%rax
    mov -8(%rbp),%rcx; cmp %rcx,(%rax); jne 2f
    mov 8(%rax),%rdi; mov 16(%rax),%rsi; mov -16(%rbp),%rdx; mov -24(%rbp),%rcx
    push %rbx; call tr_type_overlap; pop %rbx; test %rax,%rax; jnz 8f
2:  inc %rbx; jmp 1b
8:  mov $1,%rax; pop %rbx; leave; ret
9:  xor %eax,%eax; pop %rbx; leave; ret
tr_find_method: # rdi tk rsi taux rdx mptr rcx mlen r8 assoc -> idx/-1/-2
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx; push %r12
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp); mov %r8,-40(%rbp); movq $-1,-48(%rbp); movq $0,-56(%rbp)
    xor %r12,%r12
1:  cmp $2,%r12; jae 9f; xor %rbx,%rbx
2:  cmp tr_method_count(%rip),%rbx; jae 3f
    lea tr_methods(%rip),%rax; mov %rbx,%rcx; shl $7,%rcx; add %rcx,%rax
    mov %rax,-64(%rbp)
    cmpq $0,-40(%rbp); je 21f; cmpq $0,40(%rax); jne 4f; jmp 22f
21: cmpq $0,40(%rax); je 4f
22: test %r12,%r12; jnz 23f; cmpq $0,32(%rax); jge 4f; jmp 24f
23: cmpq $0,32(%rax); jl 4f
24: mov (%rax),%rdi; mov 8(%rax),%rsi; mov -8(%rbp),%rdx; mov -16(%rbp),%rcx
    push %rbx; push %r12; call tr_type_covers; pop %r12; pop %rbx
    test %rax,%rax; jz 4f
    mov -64(%rbp),%rax; mov 16(%rax),%rdi; mov 24(%rax),%rsi
    mov -24(%rbp),%rdx; mov -32(%rbp),%rcx
    push %rbx; push %r12; call tr_name_eq; pop %r12; pop %rbx
    test %rax,%rax; jz 4f
    test %r12,%r12; jnz 25f; mov %rbx,%rax; jmp 99f
25: cmpq $0,-48(%rbp); jl 26f; movq $1,-56(%rbp)
26: mov %rbx,-48(%rbp)
4:  inc %rbx; jmp 2b
3:  inc %r12; jmp 1b
9:  cmpq $0,-56(%rbp); je 91f; mov $-2,%rax; jmp 99f
91: mov -48(%rbp),%rax
99: pop %r12; pop %rbx; leave; ret
tr_recv_type: # rdi recv, ctx kind/aux -> rax kind, tr_aux_out aux
    mov tr_ctx_aux(%rip),%rax; mov %rax,tr_aux_out(%rip)
    cmp $3,%rdi; jne 1f
    cmpq $6,tr_ctx_kind(%rip); je die_trait
    cmpq $7,tr_ctx_kind(%rip); je die_trait
    mov tr_ctx_kind(%rip),%rax; ret
1:  xor %rsi,%rsi; cmp $2,%rdi; jne 2f; mov $1,%rsi
2:  mov tr_ctx_kind(%rip),%rdi; jmp tr_ref_kind
tr_resolve_sig: # rdi k rsi aux rdx tk rcx taux -> rax kind, tr_aux_out
    # normalize trait sig type against impl type tk/taux (Self, Self::Assoc)
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    mov subst_n(%rip),%rax; push %rax; movq $0,subst_n(%rip)
    mov subst_self_kind(%rip),%rax; mov %rax,-40(%rbp)
    mov subst_self_aux(%rip),%rax; mov %rax,-48(%rbp)
    mov -24(%rbp),%rax; mov %rax,subst_self_kind(%rip)
    mov -32(%rbp),%rax; mov %rax,subst_self_aux(%rip)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call subst_type
    mov %rax,-8(%rbp); mov %rdx,-16(%rbp)
    mov -40(%rbp),%rax; mov %rax,subst_self_kind(%rip)
    mov -48(%rbp),%rax; mov %rax,subst_self_aux(%rip)
    pop %rax; mov %rax,subst_n(%rip)
    mov -16(%rbp),%rax; mov %rax,tr_aux_out(%rip)
    mov -8(%rbp),%rax; leave; ret
tr_skip_body: # pos at '{' -> pos after matching '}'
    mov $123,%rdi; call expectc; mov $1,%rcx; xor %rdx,%rdx
1:  test %rcx,%rcx; jz 9f
    mov pos(%rip),%rax; cmp endp(%rip),%rax; jae die
    movzbq (%rax),%r8; incq pos(%rip)
    test %rdx,%rdx; jz 2f
    cmp $92,%r8; jne 11f; incq pos(%rip); jmp 1b
11: cmp $34,%r8; jne 1b; xor %rdx,%rdx; jmp 1b
2:  cmp $34,%r8; jne 21f; mov $1,%rdx; jmp 1b
21: cmp $123,%r8; jne 22f; inc %rcx; jmp 1b
22: cmp $125,%r8; jne 1b; dec %rcx; jmp 1b
9:  ret
# ---- step39 prescan / sig check / supertrait check ----
tr_arena_putnum: # rdi unsigned -> append decimal to tr_arena
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov %rdi,%rax; lea -1(%rbp),%rcx; movb $0,(%rcx)
1:  xor %rdx,%rdx; mov $10,%r8; div %r8; add $48,%rdx
    dec %rcx; mov %dl,(%rcx); test %rax,%rax; jnz 1b
    mov %rcx,%rdi; call tr_arena_puts; leave; ret
copy_tmp_to_impl:
    mov gp_tmp_n(%rip),%rax; mov %rax,impl_gen_n(%rip)
    xor %rcx,%rcx
1:  cmp $2,%rcx; jae 2f
    lea gp_tmp_ptrs(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea impl_gen_ptrs(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea gp_tmp_lens(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea impl_gen_lens(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    inc %rcx; jmp 1b
2:  xor %rcx,%rcx
3:  cmp $4,%rcx; jae 9f
    lea gp_tmp_bounds(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea impl_gen_bounds(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea gp_tmp_assoc_np(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea impl_bound_assoc_np(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea gp_tmp_assoc_nl(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea impl_bound_assoc_nl(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea gp_tmp_assoc_ek(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea impl_bound_assoc_ek(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea gp_tmp_assoc_ea(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea impl_bound_assoc_ea(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    inc %rcx; jmp 3b
9:  ret
copy_tmp_to_meth:
    mov gp_tmp_n(%rip),%rax; mov %rax,meth_gen_n(%rip)
    xor %rcx,%rcx
1:  cmp $2,%rcx; jae 2f
    lea gp_tmp_ptrs(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea meth_gen_ptrs(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea gp_tmp_lens(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea meth_gen_lens(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    inc %rcx; jmp 1b
2:  xor %rcx,%rcx
3:  cmp $4,%rcx; jae 9f
    lea gp_tmp_bounds(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea meth_gen_bounds(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea gp_tmp_assoc_np(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea meth_bound_assoc_np(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea gp_tmp_assoc_nl(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea meth_bound_assoc_nl(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea gp_tmp_assoc_ek(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea meth_bound_assoc_ek(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea gp_tmp_assoc_ea(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea meth_bound_assoc_ea(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    inc %rcx; jmp 3b
9:  ret
tr_prescan_trait_assoc: # rdi tidx, pos after '{' -> registers assoc decls
    push %rbp; mov %rsp,%rbp; sub $96,%rsp; push %rbx; push %r12; push %r13
    mov %rdi,-8(%rbp); mov pos(%rip),%rax; mov %rax,-40(%rbp)
    mov %rax,%rbx; mov $1,%r12; xor %r13,%r13
pta_loop:
    cmp endp(%rip),%rbx; jae die
    movzbq (%rbx),%rcx
    test %r13,%r13; jz pta_nostr
    cmp $92,%rcx; jne pta_str1; add $2,%rbx; jmp pta_loop
pta_str1: cmp $34,%rcx; jne pta_str2; xor %r13,%r13
pta_str2: inc %rbx; jmp pta_loop
pta_nostr:
    cmp $34,%rcx; jne pta_nc; mov $1,%r13; inc %rbx; jmp pta_loop
pta_nc: cmp $47,%rcx; jne pta_nb; cmpb $47,1(%rbx); jne pta_nb
pta_comment: cmp endp(%rip),%rbx; jae die
    cmpb $10,(%rbx); je pta_loop; inc %rbx; jmp pta_comment
pta_nb: cmp $123,%rcx; jne pta_ncb; inc %r12; inc %rbx; jmp pta_loop
pta_ncb: cmp $125,%rcx; jne pta_ident
    dec %r12; inc %rbx; test %r12,%r12; jnz pta_loop; jmp pta_done
pta_ident:
    mov %rcx,%r8; push %rcx; call isident; pop %rcx; jnc pta_other
    mov %rbx,-16(%rbp)
pta_tok: cmp endp(%rip),%rbx; jae pta_tokend
    movzbq (%rbx),%r8; push %rbx; call isident; pop %rbx; jnc pta_tokend
    inc %rbx; jmp pta_tok
pta_tokend:
    cmp $1,%r12; jne pta_loop
    mov -16(%rbp),%rax; mov %rbx,%rdx; sub %rax,%rdx
    push %rbx; call kwid; pop %rbx; cmp $78,%rax; jne pta_loop
    mov %rbx,pos(%rip)
    call peekident; test %rdx,%rdx; jz die_trait
    mov %rax,-48(%rbp); mov %rdx,-56(%rbp)
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    test %rax,%rax; jnz die_trait
    mov -56(%rbp),%rax; add %rax,pos(%rip)
    lea tr_assoc_n(%rip),%rax; mov -8(%rbp),%rcx; mov (%rax,%rcx,8),%rax
    cmp $4,%rax; jae die_trait; mov %rax,-64(%rbp)
    xor %rcx,%rcx
pta_dup: cmp -64(%rbp),%rcx; jae pta_reg
    lea tr_assoc_ptrs(%rip),%rax; mov -8(%rbp),%rdx; shl $2,%rdx
    add %rcx,%rdx; mov (%rax,%rdx,8),%rdi
    lea tr_assoc_lens(%rip),%rax; mov -8(%rbp),%rdx; shl $2,%rdx
    add %rcx,%rdx; mov (%rax,%rdx,8),%rsi
    mov -48(%rbp),%rdx; push %rcx; mov -56(%rbp),%rcx; call tr_name_eq
    pop %rcx; test %rax,%rax; jnz die_trait; inc %rcx; jmp pta_dup
pta_reg:
    lea tr_assoc_ptrs(%rip),%rax; mov -8(%rbp),%rcx; shl $2,%rcx
    add -64(%rbp),%rcx; mov -48(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea tr_assoc_lens(%rip),%rax; mov -8(%rbp),%rcx; shl $2,%rcx
    add -64(%rbp),%rcx; mov -56(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea tr_assoc_bounds(%rip),%rax; mov -8(%rbp),%rcx; shl $3,%rcx
    mov -64(%rbp),%rdx; shl $1,%rdx; add %rdx,%rcx
    movq $-1,(%rax,%rcx,8); movq $-1,8(%rax,%rcx,8)
    lea tr_assoc_n(%rip),%rax; mov -8(%rbp),%rcx; incq (%rax,%rcx,8)
    call gat_parse_decl_param
    lea tr_assoc_pkind(%rip),%rcx; mov -8(%rbp),%rdx; shl $2,%rdx
    add -64(%rbp),%rdx; mov %rax,(%rcx,%rdx,8)
    lea tr_assoc_pptr(%rip),%rcx; mov -8(%rbp),%rdx; shl $2,%rdx
    add -64(%rbp),%rdx; mov gat_name_ptr(%rip),%rax; mov %rax,(%rcx,%rdx,8)
    lea tr_assoc_plen(%rip),%rcx; mov -8(%rbp),%rdx; shl $2,%rdx
    add -64(%rbp),%rdx; mov gat_name_len(%rip),%rax; mov %rax,(%rcx,%rdx,8)
    movq $0,-72(%rbp)
    mov $58,%rdi; call acceptc; test %rax,%rax; jz pta_semi
pta_bound:
    call peekident; test %rdx,%rdx; jz die_trait
    mov %rax,%rdi; mov %rdx,%rsi; add %rdx,pos(%rip)
    call tr_find_trait; cmp $3,%rax; jl die_trait
    cmpq $2,-72(%rbp); jae die_trait
    lea tr_assoc_bounds(%rip),%rcx; mov -8(%rbp),%rdx; shl $3,%rdx
    mov -64(%rbp),%r8; shl $1,%r8; add %r8,%rdx; add -72(%rbp),%rdx
    mov %rax,(%rcx,%rdx,8); incq -72(%rbp)
    mov $43,%rdi; call acceptc; test %rax,%rax; jnz pta_bound
pta_semi:
    mov $59,%rdi; call expectc
    mov pos(%rip),%rbx; jmp pta_loop
pta_other: inc %rbx; jmp pta_loop
pta_done:
    mov -40(%rbp),%rax; mov %rax,pos(%rip)
    pop %r13; pop %r12; pop %rbx; leave; ret
tr_assoc_binding_exists: # rdi tidx rsi tk rdx taux rcx name r8 namelen
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp); mov %r8,-40(%rbp); xor %rbx,%rbx
1:  cmp tr_assoc_impl_count(%rip),%rbx; jae 9f
    lea tr_assoc_impls(%rip),%rax; mov %rbx,%rcx; shl $6,%rcx; add %rcx,%rax
    mov %rax,-48(%rbp)
    mov -8(%rbp),%rcx; cmp %rcx,(%rax); jne 2f
    mov 24(%rax),%rdi; mov 32(%rax),%rsi; mov -32(%rbp),%rdx; mov -40(%rbp),%rcx
    push %rbx; call tr_name_eq; pop %rbx; test %rax,%rax; jz 2f
    mov -48(%rbp),%rax; mov 8(%rax),%rdi; mov 16(%rax),%rsi
    mov -16(%rbp),%rdx; mov -24(%rbp),%rcx
    push %rbx; call tr_type_overlap; pop %rbx; test %rax,%rax; jnz 8f
2:  inc %rbx; jmp 1b
8:  mov $1,%rax; pop %rbx; leave; ret
9:  xor %eax,%eax; pop %rbx; leave; ret
tr_prescan_impl_assoc: # rdi tidx rsi tk rdx taux, pos after '{', gp/ctx set
    push %rbp; mov %rsp,%rbp; sub $128,%rsp; push %rbx; push %r12; push %r13
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov pos(%rip),%rax; mov %rax,-40(%rbp)
    mov %rax,%rbx; mov $1,%r12; xor %r13,%r13
pia_loop:
    cmp endp(%rip),%rbx; jae die
    movzbq (%rbx),%rcx
    test %r13,%r13; jz pia_nostr
    cmp $92,%rcx; jne pia_str1; add $2,%rbx; jmp pia_loop
pia_str1: cmp $34,%rcx; jne pia_str2; xor %r13,%r13
pia_str2: inc %rbx; jmp pia_loop
pia_nostr:
    cmp $34,%rcx; jne pia_nc; mov $1,%r13; inc %rbx; jmp pia_loop
pia_nc: cmp $47,%rcx; jne pia_nb; cmpb $47,1(%rbx); jne pia_nb
pia_comment: cmp endp(%rip),%rbx; jae die
    cmpb $10,(%rbx); je pia_loop; inc %rbx; jmp pia_comment
pia_nb: cmp $123,%rcx; jne pia_ncb; inc %r12; inc %rbx; jmp pia_loop
pia_ncb: cmp $125,%rcx; jne pia_ident
    dec %r12; inc %rbx; test %r12,%r12; jnz pia_loop; jmp pia_done
pia_ident:
    mov %rcx,%r8; push %rcx; call isident; pop %rcx; jnc pia_other
    mov %rbx,-32(%rbp)
pia_tok: cmp endp(%rip),%rbx; jae pia_tokend
    movzbq (%rbx),%r8; push %rbx; call isident; pop %rbx; jnc pia_tokend
    inc %rbx; jmp pia_tok
pia_tokend:
    cmp $1,%r12; jne pia_loop
    mov -32(%rbp),%rax; mov %rbx,%rdx; sub %rax,%rdx
    push %rbx; call kwid; pop %rbx; cmp $78,%rax; jne pia_loop
    cmpq $0,-8(%rbp); jl die_trait
    mov %rbx,pos(%rip)
    call peekident; test %rdx,%rdx; jz die_trait
    mov %rax,-48(%rbp); mov %rdx,-56(%rbp)
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    test %rax,%rax; jnz die_trait
    mov -56(%rbp),%rax; add %rax,pos(%rip)
    call gat_parse_decl_param; mov %rax,-120(%rbp)
    # validate param kind against trait decl
    mov -48(%rbp),%rdi; mov -56(%rbp),%rsi; call gat_pkind_of
    cmp -120(%rbp),%rax; jne die_trait
    mov $61,%rdi; call expectc
    cmpq $2,-120(%rbp); jne pia_nogat
    cmpq $2,impl_gen_n(%rip); jae die_trait
    mov impl_gen_n(%rip),%rcx
    lea gp_ptrs(%rip),%rax; mov gat_name_ptr(%rip),%rdx; mov %rdx,(%rax,%rcx,8)
    lea gp_lens(%rip),%rax; mov gat_name_len(%rip),%rdx; mov %rdx,(%rax,%rcx,8)
    mov impl_gen_n(%rip),%rax; inc %rax; mov %rax,gp_n(%rip)
pia_nogat:
    call parse_type; mov %rax,-64(%rbp)
    mov parsed_aux(%rip),%rax; mov %rax,-72(%rbp)
    mov impl_gen_n(%rip),%rax; mov %rax,gp_n(%rip)
    mov $59,%rdi; call expectc
    cmpq $3,-64(%rbp); je die_trait
    cmpq $23,-64(%rbp); je die_trait; cmpq $24,-64(%rbp); je die_trait
    cmpq $25,-64(%rbp); je die_trait
    mov -8(%rbp),%rdi; mov -48(%rbp),%rsi; mov -56(%rbp),%rdx
    call tr_assoc_decl; test %rax,%rax; jz die_trait
    mov assoc_owner(%rip),%rax; cmp -8(%rbp),%rax; jne die_trait
    # own assoc index for bounds
    movq $-1,-80(%rbp); xor %rcx,%rcx
pia_idx: lea tr_assoc_n(%rip),%rax; mov -8(%rbp),%rdx
    cmp (%rax,%rdx,8),%rcx; jae pia_dup
    lea tr_assoc_ptrs(%rip),%rax; mov -8(%rbp),%rdx; shl $2,%rdx
    add %rcx,%rdx; mov (%rax,%rdx,8),%rdi
    lea tr_assoc_lens(%rip),%rax; mov -8(%rbp),%rdx; shl $2,%rdx
    add %rcx,%rdx; mov (%rax,%rdx,8),%rsi
    mov -48(%rbp),%rdx; push %rcx; mov -56(%rbp),%rcx; call tr_name_eq
    pop %rcx; test %rax,%rax; jz pia_idx1; mov %rcx,-80(%rbp)
pia_idx1: inc %rcx; jmp pia_idx
pia_dup:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    mov -48(%rbp),%rcx; mov -56(%rbp),%r8; call tr_assoc_binding_exists
    test %rax,%rax; jnz die_trait
    mov tr_assoc_impl_count(%rip),%rcx; cmp $128,%rcx; jae die
    incq tr_assoc_impl_count(%rip)
    lea tr_assoc_impls(%rip),%rax; shl $6,%rcx; add %rcx,%rax
    mov -8(%rbp),%rcx; mov %rcx,(%rax)
    mov -16(%rbp),%rcx; mov %rcx,8(%rax)
    mov -24(%rbp),%rcx; mov %rcx,16(%rax)
    mov -48(%rbp),%rcx; mov %rcx,24(%rax)
    mov -56(%rbp),%rcx; mov %rcx,32(%rax)
    mov -64(%rbp),%rcx; mov %rcx,40(%rax)
    mov -72(%rbp),%rcx; mov %rcx,48(%rax)
    mov impl_gen_n(%rip),%rcx; shl $2,%rcx; add -120(%rbp),%rcx
    mov %rcx,56(%rax)
    # assoc bound check
    movq $0,-88(%rbp)
pia_bnd: cmpq $2,-88(%rbp); jae pia_next
    lea tr_assoc_bounds(%rip),%rax; mov -8(%rbp),%rcx; shl $3,%rcx
    mov -80(%rbp),%rdx; shl $1,%rdx; add %rdx,%rcx; add -88(%rbp),%rcx
    mov (%rax,%rcx,8),%rax; mov %rax,-96(%rbp)
    cmp $0,%rax; jl pia_bnd1
    cmpq $13,-64(%rbp); je pia_bnd_param
    cmpq $16,-64(%rbp); je pia_bnd1; cmpq $17,-64(%rbp); je pia_bnd1
    cmpq $33,-64(%rbp); je pia_bnd1; cmpq $34,-64(%rbp); je pia_bnd1
    cmpq $35,-64(%rbp); je pia_bnd1
    mov -64(%rbp),%rdi; mov -72(%rbp),%rsi; call type_has_param
    test %rax,%rax; jnz pia_bnd1
    mov -64(%rbp),%rdi; call tr_deref_kind
    test %rax,%rax; jnz pia_bnd_q; mov -64(%rbp),%rax
pia_bnd_q: mov %rax,%rdi; call tr_base_cat; mov %rax,%rsi
    mov -96(%rbp),%rdi; mov -72(%rbp),%rdx; call tr_impl_exists
    test %rax,%rax; jz die_trait; jmp pia_bnd1
pia_bnd_param:
    movq $0,-104(%rbp); movq $0,-112(%rbp)
pia_bp: cmpq $2,-112(%rbp); jae pia_bp_done
    mov -72(%rbp),%rcx; shl $1,%rcx; add -112(%rbp),%rcx
    lea impl_gen_bounds(%rip),%rax; mov (%rax,%rcx,8),%rdi
    cmp $0,%rdi; jl pia_bp1
    mov -96(%rbp),%rsi; call tr_trait_has
    test %rax,%rax; jz pia_bp1; movq $1,-104(%rbp)
pia_bp1: incq -112(%rbp); jmp pia_bp
pia_bp_done: cmpq $0,-104(%rbp); je die_trait
pia_bnd1: incq -88(%rbp); jmp pia_bnd
pia_next:
    mov pos(%rip),%rbx; jmp pia_loop
pia_other: inc %rbx; jmp pia_loop
pia_done:
    mov -40(%rbp),%rax; mov %rax,pos(%rip)
    pop %r13; pop %r12; pop %rbx; leave; ret
tr_check_super_rec: # rdi tidx rsi tk rdx taux rcx srcpos
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp); xor %rbx,%rbx
1:  lea tr_super_n(%rip),%rax; mov -8(%rbp),%rcx
    cmp (%rax,%rcx,8),%rbx; jae 9f
    lea tr_supers(%rip),%rax; mov -8(%rbp),%rcx; shl $2,%rcx; add %rbx,%rcx
    mov (%rax,%rcx,8),%rax; mov %rax,-40(%rbp)
    mov %rax,%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    push %rbx; call tr_impl_exists; pop %rbx
    test %rax,%rax; jnz 2f
    mov -32(%rbp),%rax; mov %rax,pos(%rip); jmp die_trait
2:  mov -40(%rbp),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; push %rbx; call tr_check_super_rec; pop %rbx
    inc %rbx; jmp 1b
9:  pop %rbx; leave; ret
tr_check_supertraits:
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    xor %rbx,%rbx
1:  cmp tr_impl_count(%rip),%rbx; jae 9f
    lea tr_impls(%rip),%rax; mov %rbx,%rcx; shl $7,%rcx; add %rcx,%rax
    cmpq $3,(%rax); jb 2f
    mov (%rax),%rdi; mov 8(%rax),%rsi; mov 16(%rax),%rdx; mov 24(%rax),%rcx
    push %rbx; call tr_check_super_rec; pop %rbx
2:  inc %rbx; jmp 1b
9:  pop %rbx; leave; ret
tr_check_sig_template: # rdi tidx rsi mptr rdx mlen rcx fidx; ctx/meth_gen set
    push %rbp; mov %rsp,%rbp; sub $160,%rsp; push %rbx; push %r12
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    mov %rdi,%rax; call tr_trait_entry; mov %rax,-40(%rbp)
    movq $-1,-48(%rbp); xor %rbx,%rbx
tcst_find: mov -40(%rbp),%rax; cmp 16(%rax),%rbx; jae tcst_found
    lea 24(%rax),%rax; mov %rbx,%rcx; shl $8,%rcx; add %rcx,%rax
    mov (%rax),%rdi; mov 8(%rax),%rsi; mov -16(%rbp),%rdx; mov -24(%rbp),%rcx
    push %rbx; call tr_name_eq; pop %rbx; test %rax,%rax; jz tcst_f1
    mov %rbx,-48(%rbp)
tcst_f1: inc %rbx; jmp tcst_find
tcst_found: cmpq $0,-48(%rbp); jl die_trait
    mov -40(%rbp),%rax; lea 24(%rax),%rax
    mov -48(%rbp),%rcx; shl $8,%rcx; add %rcx,%rax; mov %rax,-56(%rbp)
    lea fns(%rip),%rax; mov -32(%rbp),%rcx; imul $384,%rcx; add %rcx,%rax
    mov %rax,-64(%rbp)
    mov tr_ctx_recv(%rip),%rcx; mov -56(%rbp),%rax
    cmp 16(%rax),%rcx; jne die_trait
    mov -64(%rbp),%rax; mov 24(%rax),%rcx
    mov -56(%rbp),%rax; cmp 24(%rax),%rcx; jne die_trait
    mov -56(%rbp),%rax; mov 184(%rax),%rax
    cmp meth_gen_n(%rip),%rax; jne die_trait
    # subst setup: trait param i -> 13/(impl_n+i), Self -> ctx
    mov subst_n(%rip),%rax; mov %rax,-72(%rbp)
    mov subst_self_kind(%rip),%rax; mov %rax,-80(%rbp)
    mov subst_self_aux(%rip),%rax; mov %rax,-88(%rbp)
    movq $2,subst_n(%rip)
    lea subst_kind(%rip),%rax; movq $13,(%rax); movq $13,8(%rax)
    lea subst_aux(%rip),%rax; mov impl_gen_n(%rip),%rcx
    mov %rcx,(%rax); inc %rcx; mov %rcx,8(%rax)
    mov tr_ctx_kind(%rip),%rax; mov %rax,subst_self_kind(%rip)
    mov tr_ctx_aux(%rip),%rax; mov %rax,subst_self_aux(%rip)
    # bounds compare
    xor %rbx,%rbx
tcst_bnd: cmp $4,%rbx; jae tcst_params
    mov -56(%rbp),%rax; mov 224(%rax,%rbx,8),%rax
    lea meth_gen_bounds(%rip),%rcx; cmp (%rcx,%rbx,8),%rax; jne die_trait
    mov -8(%rbp),%rax; shl $5,%rax; mov -48(%rbp),%rcx; shl $2,%rcx
    add %rcx,%rax; add %rbx,%rax; mov %rax,-96(%rbp)
    lea tr_meth_assoc_np(%rip),%rcx; mov (%rcx,%rax,8),%rax
    lea meth_bound_assoc_np(%rip),%rcx; mov (%rcx,%rbx,8),%rcx
    test %rax,%rax; jnz tcst_bnd_assoc
    test %rcx,%rcx; jnz die_trait; jmp tcst_bnd_next
tcst_bnd_assoc:
    test %rcx,%rcx; jz die_trait
    mov %rax,-104(%rbp); mov %rcx,-112(%rbp)
    lea tr_meth_assoc_nl(%rip),%rcx; mov -96(%rbp),%rax
    mov (%rcx,%rax,8),%rsi; mov -104(%rbp),%rdi
    lea meth_bound_assoc_nl(%rip),%rcx; mov (%rcx,%rbx,8),%rcx
    mov -112(%rbp),%rdx; push %rbx; call tr_name_eq; pop %rbx
    test %rax,%rax; jz die_trait
    lea tr_meth_assoc_ek(%rip),%rcx; mov -96(%rbp),%rax
    mov (%rcx,%rax,8),%rdi
    lea tr_meth_assoc_ea(%rip),%rcx; mov -96(%rbp),%rax
    mov (%rcx,%rax,8),%rsi; push %rbx; call subst_type; pop %rbx
    mov %rax,-104(%rbp); mov %rdx,-112(%rbp)
    lea meth_bound_assoc_ek(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    cmp -104(%rbp),%rax; jne tcst_bnd_compat
    lea meth_bound_assoc_ea(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    cmp -112(%rbp),%rax; je tcst_bnd_next
tcst_bnd_compat:
    mov -104(%rbp),%rdi; mov -112(%rbp),%rsi
    lea meth_bound_assoc_ek(%rip),%rcx; mov (%rcx,%rbx,8),%rdx
    lea meth_bound_assoc_ea(%rip),%rcx; mov (%rcx,%rbx,8),%rcx
    push %rbx; call types_compat; pop %rbx; test %rax,%rax; jz die_trait
tcst_bnd_next: inc %rbx; jmp tcst_bnd
tcst_params:
    xor %rbx,%rbx
tcst_p: mov -56(%rbp),%rax; cmp 24(%rax),%rbx; jae tcst_ret
    mov 32(%rax,%rbx,8),%rdi; mov 80(%rax,%rbx,8),%rsi
    push %rbx; call subst_type; pop %rbx
    mov %rax,-104(%rbp); mov %rdx,-112(%rbp)
    mov -64(%rbp),%rax; mov 32(%rax,%rbx,8),%rax; mov %rax,-120(%rbp)
    mov -64(%rbp),%rax; mov 88(%rax,%rbx,8),%rax; mov %rax,-128(%rbp)
    mov -104(%rbp),%rax; cmp -120(%rbp),%rax; jne tcst_p_compat
    mov -112(%rbp),%rax; cmp -128(%rbp),%rax; je tcst_p_next
tcst_p_compat:
    mov -104(%rbp),%rdi; mov -112(%rbp),%rsi
    mov -120(%rbp),%rdx; mov -128(%rbp),%rcx
    push %rbx; call types_compat; pop %rbx; test %rax,%rax; jz die_trait
    mov -120(%rbp),%rdi; mov -128(%rbp),%rsi
    mov -104(%rbp),%rdx; mov -112(%rbp),%rcx
    push %rbx; call types_compat; pop %rbx; test %rax,%rax; jz die_trait
tcst_p_next: inc %rbx; jmp tcst_p
tcst_ret:
    mov -56(%rbp),%rax; mov 128(%rax),%rdi; mov 136(%rax),%rsi
    call subst_type; mov %rax,-104(%rbp); mov %rdx,-112(%rbp)
    mov -64(%rbp),%rax; mov 16(%rax),%rax; mov %rax,-120(%rbp)
    mov -64(%rbp),%rax; mov 80(%rax),%rax; mov %rax,-128(%rbp)
    mov -104(%rbp),%rax; cmp -120(%rbp),%rax; jne tcst_r_compat
    mov -112(%rbp),%rax; cmp -128(%rbp),%rax; je tcst_done
tcst_r_compat:
    mov -104(%rbp),%rdi; mov -112(%rbp),%rsi
    mov -120(%rbp),%rdx; mov -128(%rbp),%rcx
    call types_compat; test %rax,%rax; jz die_trait
    mov -120(%rbp),%rdi; mov -128(%rbp),%rsi
    mov -104(%rbp),%rdx; mov -112(%rbp),%rcx
    call types_compat; test %rax,%rax; jz die_trait
tcst_done:
    mov -72(%rbp),%rax; mov %rax,subst_n(%rip)
    mov -80(%rbp),%rax; mov %rax,subst_self_kind(%rip)
    mov -88(%rbp),%rax; mov %rax,subst_self_aux(%rip)
    pop %r12; pop %rbx; leave; ret
parse_trait: # pos at trait kw
    push %rbp; mov %rsp,%rbp; sub $128,%rsp; push %rbx; push %r12
    mov $40,%rdi; call acceptkw; test %rax,%rax; jz die
    call peekident; test %rdx,%rdx; jz die_trait
    mov %rax,-8(%rbp); mov %rdx,-16(%rbp)
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx; test %rax,%rax; jnz die_trait
    mov -16(%rbp),%rax; add %rax,pos(%rip)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call s46_bound_kind
    test %rax,%rax; jnz die_sendsync
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call tr_find_trait
    cmp $0,%rax; jl pt_new; cmp $3,%rax; jb die_drop; jmp die_trait
pt_new: mov tr_trait_count(%rip),%rbx; cmp $32,%rbx; jae die
    incq tr_trait_count(%rip)
    lea tr_traits(%rip),%rax; mov %rbx,%rcx; shl $11,%rcx; add %rcx,%rax
    mov %rax,-24(%rbp)
    xor %rcx,%rcx
1:  cmp $256,%rcx; jae 2f; movq $0,(%rax,%rcx,8); inc %rcx; jmp 1b
2:  mov -24(%rbp),%rax; mov -8(%rbp),%rcx; mov %rcx,(%rax)
    mov -16(%rbp),%rcx; mov %rcx,8(%rax)
    mov %rbx,-104(%rbp); mov %rbx,cur_trait_idx(%rip)
    lea tr_super_n(%rip),%rax; movq $0,(%rax,%rbx,8)
    lea tr_assoc_n(%rip),%rax; movq $0,(%rax,%rbx,8)
    mov $58,%rdi; call acceptc; test %rax,%rax; jz pt_brace
pt_super:
    call peekident; test %rdx,%rdx; jz die_trait
    mov %rax,-32(%rbp); mov %rdx,-40(%rbp)
    mov %rax,%rdi; mov %rdx,%rsi; mov -8(%rbp),%rdx; mov -16(%rbp),%rcx
    call tr_name_eq; test %rax,%rax; jnz die_trait
    mov -32(%rbp),%rdi; mov -40(%rbp),%rsi
    mov -40(%rbp),%rax; add %rax,pos(%rip)
    call tr_find_trait; cmp $3,%rax; jl die_trait
    mov %rax,-112(%rbp)
    lea tr_super_n(%rip),%rcx; mov -104(%rbp),%rdx
    cmpq $4,(%rcx,%rdx,8); jae die_trait
    xor %rcx,%rcx
pt_super_dup:
    lea tr_super_n(%rip),%rax; mov -104(%rbp),%rdx
    cmp (%rax,%rdx,8),%rcx; jae pt_super_add
    lea tr_supers(%rip),%rax; mov -104(%rbp),%rdx; shl $2,%rdx
    add %rcx,%rdx; mov (%rax,%rdx,8),%rax; cmp -112(%rbp),%rax
    je die_trait; inc %rcx; jmp pt_super_dup
pt_super_add:
    lea tr_supers(%rip),%rax; mov -104(%rbp),%rcx; shl $2,%rcx
    lea tr_super_n(%rip),%rdx; mov -104(%rbp),%r8
    add (%rdx,%r8,8),%rcx; mov -112(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea tr_super_n(%rip),%rax; mov -104(%rbp),%rcx; incq (%rax,%rcx,8)
    mov $43,%rdi; call acceptc; test %rax,%rax; jnz pt_super
pt_brace:
    mov $123,%rdi; call expectc; xor %r12,%r12
    mov -104(%rbp),%rdi; call tr_prescan_trait_assoc
3:  mov $125,%rdi; call acceptc; test %rax,%rax; jnz 99f
    mov $78,%rdi; call acceptkw; test %rax,%rax; jz pt_method
    call peekident; test %rdx,%rdx; jz die_trait; add %rdx,pos(%rip)
    call gat_parse_decl_param
    mov $58,%rdi; call acceptc; test %rax,%rax; jz pt_assoc_semi
pt_assoc_bound:
    call peekident; test %rdx,%rdx; jz die_trait; add %rdx,pos(%rip)
    mov $43,%rdi; call acceptc; test %rax,%rax; jnz pt_assoc_bound
pt_assoc_semi:
    mov $59,%rdi; call expectc; jmp 3b
pt_method:
    cmp $8,%r12; jae die
    mov $33,%rdi; call acceptkw
    mov $1,%rdi; call acceptkw; test %rax,%rax; jz die_trait
    call peekident; test %rdx,%rdx; jz die_trait
    mov %rax,-32(%rbp); mov %rdx,-40(%rbp)
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx; test %rax,%rax; jnz die_trait
    mov -40(%rbp),%rax; add %rax,pos(%rip)
    xor %rbx,%rbx
31: cmp %r12,%rbx; jae 32f
    mov -24(%rbp),%rax; lea 24(%rax),%rax; mov %rbx,%rcx; shl $8,%rcx; add %rcx,%rax
    mov (%rax),%rdi; mov 8(%rax),%rsi; mov -32(%rbp),%rdx; mov -40(%rbp),%rcx
    push %rbx; call tr_name_eq; pop %rbx; test %rax,%rax; jnz die_trait
    inc %rbx; jmp 31b
32: mov -24(%rbp),%rax; lea 24(%rax),%rax; mov %r12,%rcx; shl $8,%rcx; add %rcx,%rax
    mov %rax,-48(%rbp)
    mov -32(%rbp),%rcx; mov %rcx,(%rax); mov -40(%rbp),%rcx; mov %rcx,8(%rax)
    call skip; mov pos(%rip),%rax; mov -48(%rbp),%rcx; mov %rax,152(%rcx)
    movq $0,gp_n(%rip); movq $0,gp_concrete(%rip); movq $0,lt_decl_count(%rip)
    call peekc; cmp $60,%rax; jne pt_no_gen
    xor %rdi,%rdi; call parse_gen_params
    mov -48(%rbp),%rax; mov gp_tmp_n(%rip),%rcx; mov %rcx,184(%rax)
    lea gp_tmp_ptrs(%rip),%rcx; mov (%rcx),%rdx; mov %rdx,192(%rax)
    lea gp_tmp_lens(%rip),%rcx; mov (%rcx),%rdx; mov %rdx,200(%rax)
    lea gp_tmp_ptrs(%rip),%rcx; mov 8(%rcx),%rdx; mov %rdx,208(%rax)
    lea gp_tmp_lens(%rip),%rcx; mov 8(%rcx),%rdx; mov %rdx,216(%rax)
    xor %rcx,%rcx
pt_gen_bnd: cmp $4,%rcx; jae pt_gen_done
    lea gp_tmp_bounds(%rip),%rax; mov (%rax,%rcx,8),%rdx
    mov -48(%rbp),%rax; mov %rdx,224(%rax,%rcx,8)
    mov -104(%rbp),%rax; shl $5,%rax; mov %r12,%rdx; shl $2,%rdx
    add %rdx,%rax; add %rcx,%rax; mov %rax,-112(%rbp)
    lea gp_tmp_assoc_np(%rip),%rax; mov (%rax,%rcx,8),%rdx
    lea tr_meth_assoc_np(%rip),%rax; mov -112(%rbp),%r8; mov %rdx,(%rax,%r8,8)
    lea gp_tmp_assoc_nl(%rip),%rax; mov (%rax,%rcx,8),%rdx
    lea tr_meth_assoc_nl(%rip),%rax; mov -112(%rbp),%r8; mov %rdx,(%rax,%r8,8)
    lea gp_tmp_assoc_ek(%rip),%rax; mov (%rax,%rcx,8),%rdx
    lea tr_meth_assoc_ek(%rip),%rax; mov -112(%rbp),%r8; mov %rdx,(%rax,%r8,8)
    lea gp_tmp_assoc_ea(%rip),%rax; mov (%rax,%rcx,8),%rdx
    lea tr_meth_assoc_ea(%rip),%rax; mov -112(%rbp),%r8; mov %rdx,(%rax,%r8,8)
    inc %rcx; jmp pt_gen_bnd
pt_gen_done:
    mov gp_tmp_n(%rip),%rax; mov %rax,gp_n(%rip)
    jmp pt_params
pt_no_gen:
    mov -48(%rbp),%rax; movq $0,184(%rax)
    movq $-1,224(%rax); movq $-1,232(%rax)
    movq $-1,240(%rax); movq $-1,248(%rax)
pt_params:
    mov $40,%rdi; call expectc
    movq $1,tr_sig_mode(%rip); movq $0,-56(%rbp); movq $0,-64(%rbp)
    mov $41,%rdi; call acceptc; test %rax,%rax; jnz 5f
4:  cmpq $6,-64(%rbp); jae die
    movq $0,-72(%rbp)
    cmpq $0,-64(%rbp); jne 44f
    call peekc; cmp $38,%rax; jne 41f
    incq pos(%rip)
    mov $39,%rdi; call acceptc; test %rax,%rax; jz 401f
    call peekident; test %rdx,%rdx; jz die_trait; add %rdx,pos(%rip)
401: mov $9,%rdi; call acceptkw; mov %rax,-80(%rbp)
    mov $39,%rdi; call acceptc; test %rax,%rax; jz 402f
    call peekident; test %rdx,%rdx; jz die_trait; add %rdx,pos(%rip)
    cmpq $0,-80(%rbp); jne 402f
    mov $9,%rdi; call acceptkw; mov %rax,-80(%rbp)
402: call peekident; test %rdx,%rdx; jz die_trait
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    cmp $44,%rax; jne die_trait; add %rdx,pos(%rip)
    movq $1,-56(%rbp); cmpq $0,-80(%rbp); je 40f; movq $2,-56(%rbp)
40: mov -48(%rbp),%rax; mov -56(%rbp),%rcx; add $18,%rcx; mov %rcx,32(%rax)
    movq $0,80(%rax); movq $1,-72(%rbp); jmp 48f
41: call peekident; test %rdx,%rdx; jz 44f
    mov %rax,-88(%rbp); mov %rdx,-96(%rbp)
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    cmp $44,%rax; jne 44f
    mov pos(%rip),%rax; add %rdx,%rax
42: cmp endp(%rip),%rax; jae 44f; movzbq (%rax),%rcx
    cmp $32,%rcx; je 43f; cmp $9,%rcx; je 43f
    cmp $10,%rcx; je 43f; cmp $13,%rcx; jne 421f
43: inc %rax; jmp 42b
421: cmp $44,%rcx; je 422f; cmp $41,%rcx; jne 44f
422: mov -96(%rbp),%rax; add %rax,pos(%rip)
    movq $3,-56(%rbp)
    mov -48(%rbp),%rax; movq $18,32(%rax); movq $0,80(%rax)
    movq $1,-72(%rbp); jmp 48f
44: mov $9,%rdi; call acceptkw
    call peekident; test %rdx,%rdx; jz die_trait; add %rdx,pos(%rip)
    mov $58,%rdi; call expectc; call parse_type
    mov -48(%rbp),%rcx; mov -64(%rbp),%rdx
    mov %rax,32(%rcx,%rdx,8)
    mov parsed_aux(%rip),%rax; mov %rax,80(%rcx,%rdx,8)
48: incq -64(%rbp)
    mov $44,%rdi; call acceptc; test %rax,%rax; jnz 4b
    mov $41,%rdi; call expectc
5:  mov -48(%rbp),%rax; mov -56(%rbp),%rcx; mov %rcx,16(%rax)
    mov -64(%rbp),%rcx; mov %rcx,24(%rax)
    movq $1,128(%rax); movq $0,136(%rax)
    call peekc; cmp $45,%rax; jne 6f
    incq pos(%rip); mov $62,%rdi; call expectc; call parse_type
    mov -48(%rbp),%rcx; mov %rax,128(%rcx)
    mov parsed_aux(%rip),%rax; mov %rax,136(%rcx)
6:  movq $0,tr_sig_mode(%rip); movq $0,gp_n(%rip); movq $0,gp_concrete(%rip)
    call skip; mov pos(%rip),%rax; mov -48(%rbp),%rcx; mov %rax,160(%rcx)
    mov $59,%rdi; call acceptc; test %rax,%rax; jnz 7f
    call peekc; cmp $123,%rax; jne die_trait
    mov -48(%rbp),%rax; movq $1,144(%rax)
    mov pos(%rip),%rax; mov -48(%rbp),%rcx; mov %rax,168(%rcx)
    call tr_skip_body
    mov pos(%rip),%rax; mov -48(%rbp),%rcx; mov %rax,176(%rcx)
7:  inc %r12; mov -24(%rbp),%rax; mov %r12,16(%rax); jmp 3b
99: test %r12,%r12; jnz pt_done
    lea tr_assoc_n(%rip),%rax; mov -104(%rbp),%rcx
    cmpq $0,(%rax,%rcx,8); je die_trait
pt_done:
    movq $-1,cur_trait_idx(%rip); movq $0,gp_n(%rip)
    pop %r12; pop %rbx; leave; ret
tr_parse_impl_type: # rdi ptr rsi len -> rax tk, tr_aux_out taux
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); movq $0,tr_aux_out(%rip)
    mov %rdi,%rax; mov %rsi,%rdx; call kwid
    cmp $11,%rax; jne 1f; mov $1,%rax; leave; ret
1:  cmp $12,%rax; jne 11f; mov $2,%rax; leave; ret
11: cmp $75,%rax; jne 2f; mov $28,%rax; leave; ret
2:  mov -8(%rbp),%rax; mov -16(%rbp),%rdx; call find_struct
    cmp $0,%rax; jl 3f; mov %rax,-24(%rbp)
    xor %rdi,%rdi; mov %rax,%rsi; call parse_decl_type
    cmp $6,%rax; jne die_trait
    mov parsed_aux(%rip),%rax; mov %rax,tr_aux_out(%rip); mov $6,%rax
    leave; ret
3:  mov -8(%rbp),%rax; mov -16(%rbp),%rdx; call find_enum
    cmp $0,%rax; jl die_trait; mov %rax,-24(%rbp)
    mov $1,%rdi; mov %rax,%rsi; call parse_decl_type
    cmp $7,%rax; jne die_trait
    mov parsed_aux(%rip),%rax; mov %rax,tr_aux_out(%rip); mov $7,%rax
    leave; ret
tr_register_method: # rdi mptr rsi mlen rdx fidx (ctx globals)
    mov tr_method_count(%rip),%rcx; cmp $256,%rcx; jae die
    incq tr_method_count(%rip)
    lea tr_methods(%rip),%rax; shl $7,%rcx; add %rcx,%rax
    mov tr_ctx_kind(%rip),%rcx; mov %rcx,(%rax)
    mov tr_ctx_aux(%rip),%rcx; mov %rcx,8(%rax)
    mov %rdi,16(%rax); mov %rsi,24(%rax)
    mov tr_ctx_trait(%rip),%rcx; mov %rcx,32(%rax)
    mov tr_ctx_recv(%rip),%rcx; mov %rcx,40(%rax)
    mov %rdx,48(%rax); ret
tr_check_sig: # rdi tidx rsi mptr rdx mlen rcx fidx (ctx kind/aux set)
    push %rbp; mov %rsp,%rbp; sub $96,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    lea tr_traits(%rip),%rax; shl $11,%rdi; add %rdi,%rax; mov %rax,-40(%rbp)
    movq $-1,-48(%rbp); xor %rbx,%rbx
1:  cmp 16(%rax),%rbx; jae 2f
    lea 24(%rax),%rax; mov %rbx,%rcx; shl $8,%rcx; add %rcx,%rax
    mov (%rax),%rdi; mov 8(%rax),%rsi; mov -16(%rbp),%rdx; mov -24(%rbp),%rcx
    push %rbx; call tr_name_eq; pop %rbx; test %rax,%rax; jz 11f
    mov %rbx,-48(%rbp)
11: inc %rbx; mov -40(%rbp),%rax; jmp 1b
2:  cmpq $0,-48(%rbp); jl tcs_die
    mov -40(%rbp),%rax; lea 24(%rax),%rax
    mov -48(%rbp),%rcx; shl $8,%rcx; add %rcx,%rax; mov %rax,-56(%rbp)
    lea fns(%rip),%rax; mov -32(%rbp),%rcx; imul $384,%rcx; add %rcx,%rax
    mov %rax,-64(%rbp)
    mov -56(%rbp),%rax; cmpq $0,184(%rax); jne tcs_die
    mov tr_ctx_recv(%rip),%rcx
    mov -56(%rbp),%rax; cmp 16(%rax),%rcx; jne tcs_die
    mov -64(%rbp),%rax; mov 24(%rax),%rcx
    mov -56(%rbp),%rax; cmp 24(%rax),%rcx; jne tcs_die
    xor %rbx,%rbx
3:  mov -56(%rbp),%rax; cmp 24(%rax),%rbx; jae 4f
    mov 32(%rax,%rbx,8),%rdi; mov 80(%rax,%rbx,8),%rsi
    mov tr_ctx_kind(%rip),%rdx; mov tr_ctx_aux(%rip),%rcx
    push %rbx; call tr_resolve_sig; pop %rbx
    mov %rax,%rdi; mov tr_aux_out(%rip),%rsi
    mov -64(%rbp),%rax; mov 32(%rax,%rbx,8),%rdx; mov 88(%rax,%rbx,8),%rcx
    push %rbx; call types_compat; pop %rbx; test %rax,%rax; jz tcs_die
    inc %rbx; jmp 3b
4:  mov -56(%rbp),%rax; mov 128(%rax),%rdi; mov 136(%rax),%rsi
    mov tr_ctx_kind(%rip),%rdx; mov tr_ctx_aux(%rip),%rcx; call tr_resolve_sig
    mov %rax,%rdi; mov tr_aux_out(%rip),%rsi
    mov -64(%rbp),%rax; mov 16(%rax),%rdx; mov 80(%rax),%rcx
    call types_compat; test %rax,%rax; jz tcs_die
    mov -48(%rbp),%rax; pop %rbx; leave; ret
tcs_die: cmpq $3,-8(%rbp); jb die_drop; jmp die_trait
tr_parse_one_method: # rdi tidx rsi tk rdx taux
    push %rbp; mov %rsp,%rbp; sub $160,%rsp; push %rbx; push %r12
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov pos(%rip),%rax; mov %rax,-32(%rbp)
    mov $37,%rdi; call acceptkw; mov %rax,-80(%rbp)
    mov $33,%rdi; call acceptkw; mov %rax,-88(%rbp)
    test %rax,%rax; jz tpm_fn
    cmpq $0,-8(%rbp); jl tpm_fn; cmpq $3,-8(%rbp); jb die_drop
tpm_fn:
    mov $1,%rdi; call acceptkw; test %rax,%rax; jz tpm_die
    call peekident; test %rdx,%rdx; jz tpm_die
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp); add %rdx,pos(%rip)
    xor %rbx,%rbx
tpm_dup: cmp tr_method_count(%rip),%rbx; jae tpm_dup_done
    lea tr_methods(%rip),%rax; mov %rbx,%rcx; shl $7,%rcx; add %rcx,%rax
    mov %rax,-56(%rbp)
    mov -8(%rbp),%rcx; cmp %rcx,32(%rax); jne tpm_dup_next
    mov 16(%rax),%rdi; mov 24(%rax),%rsi; mov -40(%rbp),%rdx; mov -48(%rbp),%rcx
    push %rbx; call tr_name_eq; pop %rbx; test %rax,%rax; jz tpm_dup_next
    mov -56(%rbp),%rax; mov (%rax),%rdi; mov 8(%rax),%rsi
    mov -16(%rbp),%rdx; mov -24(%rbp),%rcx
    push %rbx; call tr_type_overlap; pop %rbx; test %rax,%rax; jnz tpm_die
tpm_dup_next: inc %rbx; jmp tpm_dup
tpm_dup_done:
    cmpq $0,-8(%rbp); jl tpm_gen
    mov -8(%rbp),%rdi; call tr_trait_entry; mov %rax,-56(%rbp)
    movq $0,-64(%rbp); xor %rbx,%rbx
tpm_exist: mov -56(%rbp),%rax; cmp 16(%rax),%rbx; jae tpm_exist_done
    lea 24(%rax),%rax; mov %rbx,%rcx; shl $8,%rcx; add %rcx,%rax
    mov (%rax),%rdi; mov 8(%rax),%rsi; mov -40(%rbp),%rdx; mov -48(%rbp),%rcx
    push %rbx; call tr_name_eq; pop %rbx; test %rax,%rax; jz tpm_exist_next
    movq $1,-64(%rbp)
tpm_exist_next: inc %rbx; jmp tpm_exist
tpm_exist_done: cmpq $0,-64(%rbp); je tpm_die
tpm_gen:
    movq $0,meth_gen_n(%rip)
    xor %rcx,%rcx
tpm_meth_init: cmp $4,%rcx; jae tpm_meth_init_done
    lea meth_gen_bounds(%rip),%rax; movq $-1,(%rax,%rcx,8)
    lea meth_bound_assoc_np(%rip),%rax; movq $0,(%rax,%rcx,8)
    inc %rcx; jmp tpm_meth_init
tpm_meth_init_done:
    call peekc; cmp $60,%rax; jne tpm_template_check
    xor %rcx,%rcx
tpm_gp_preset: cmp impl_gen_n(%rip),%rcx; jae tpm_gp_preset_done
    lea impl_gen_ptrs(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea gp_ptrs(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea impl_gen_lens(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea gp_lens(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    inc %rcx; jmp tpm_gp_preset
tpm_gp_preset_done:
    mov impl_gen_n(%rip),%rdi; call parse_gen_params
    call copy_tmp_to_meth
tpm_template_check:
    cmpq $0,impl_gen_n(%rip); jne tpm_template
    cmpq $0,meth_gen_n(%rip); jne tpm_template
    # concrete path
    mov -32(%rbp),%rax; mov %rax,pos(%rip)
    mov -16(%rbp),%rax; mov %rax,tr_ctx_kind(%rip)
    mov -24(%rbp),%rax; mov %rax,tr_ctx_aux(%rip)
    mov -8(%rbp),%rax; mov %rax,tr_ctx_trait(%rip)
    movq $0,tr_ctx_recv(%rip); movq $0,gp_n(%rip)
    mov fncount(%rip),%rax; mov %rax,-72(%rbp)
    call parse_fn
    mov fncount(%rip),%rax; cmp -72(%rbp),%rax; je tpm_die
    cmpq $0,-8(%rbp); jl tpm_concrete_reg
    mov -8(%rbp),%rdi; mov -40(%rbp),%rsi; mov -48(%rbp),%rdx
    mov -72(%rbp),%rcx; call tr_check_sig
tpm_concrete_reg:
    mov -40(%rbp),%rdi; mov -48(%rbp),%rsi; mov -72(%rbp),%rdx
    call tr_register_method
    movq $0,56(%rax); movq $0,64(%rax)
    movq $0,tr_ctx_kind(%rip)
    pop %r12; pop %rbx; leave; ret
tpm_template:
    movq $0,param_words(%rip); movq $0,hint_kind(%rip)
    mov impl_gen_n(%rip),%rax; add meth_gen_n(%rip),%rax
    cmp $2,%rax; ja die_trait; mov %rax,-96(%rbp)
    mov -16(%rbp),%rax; mov %rax,tr_ctx_kind(%rip)
    mov -24(%rbp),%rax; mov %rax,tr_ctx_aux(%rip)
    mov -8(%rbp),%rax; mov %rax,tr_ctx_trait(%rip)
    movq $0,tr_ctx_recv(%rip)
    xor %rcx,%rcx
tpm_gp_all: cmp -96(%rbp),%rcx; jae tpm_gp_all_done
    cmp impl_gen_n(%rip),%rcx; jae tpm_gp_meth
    lea impl_gen_ptrs(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea gp_ptrs(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea impl_gen_lens(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea gp_lens(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    inc %rcx; jmp tpm_gp_all
tpm_gp_meth:
    mov %rcx,%rdx; sub impl_gen_n(%rip),%rdx
    lea meth_gen_ptrs(%rip),%rax; mov (%rax,%rdx,8),%rax
    lea gp_ptrs(%rip),%r8; mov %rax,(%r8,%rcx,8)
    lea meth_gen_lens(%rip),%rax; mov (%rax,%rdx,8),%rax
    lea gp_lens(%rip),%r8; mov %rax,(%r8,%rcx,8)
    inc %rcx; jmp tpm_gp_all
tpm_gp_all_done:
    mov -96(%rbp),%rax; mov %rax,gp_n(%rip); movq $0,gp_concrete(%rip)
    mov $40,%rdi; call expectc; xor %rbx,%rbx
tpm_param_loop:
    mov $41,%rdi; call acceptc; test %rax,%rax; jnz tpm_params_done
    cmp $6,%rbx; jae die
    test %rbx,%rbx; jnz tpm_param_normal
    call peekc; cmp $38,%rax; jne tpm_param_byval
    incq pos(%rip)
    mov $39,%rdi; call acceptc; test %rax,%rax; jz tpm_recv1
    call peekident; test %rdx,%rdx; jz die_trait; add %rdx,pos(%rip)
tpm_recv1: mov $9,%rdi; call acceptkw; mov %rax,-104(%rbp)
    mov $39,%rdi; call acceptc; test %rax,%rax; jz tpm_recv2
    call peekident; test %rdx,%rdx; jz die_trait; add %rdx,pos(%rip)
    cmpq $0,-104(%rbp); jne tpm_recv2
    mov $9,%rdi; call acceptkw; mov %rax,-104(%rbp)
tpm_recv2:
    call peekident; test %rdx,%rdx; jz die_trait
    mov %rax,-112(%rbp); mov %rdx,-120(%rbp)
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    cmp $44,%rax; jne die_trait
    mov -120(%rbp),%rax; add %rax,pos(%rip)
    movq $1,tr_ctx_recv(%rip); cmpq $0,-104(%rbp); je tpm_recv_type
    movq $2,tr_ctx_recv(%rip)
tpm_recv_type:
    mov tr_ctx_recv(%rip),%rdi; call tr_recv_type
    test %rax,%rax; jz die_trait
    lea param_types(%rip),%rcx; mov %rax,(%rcx)
    lea param_auxs(%rip),%rcx; mov tr_aux_out(%rip),%rax; mov %rax,(%rcx)
    lea param_name_ptrs(%rip),%rcx; mov -112(%rbp),%rax; mov %rax,(%rcx)
    lea param_name_lens(%rip),%rcx; mov -120(%rbp),%rax; mov %rax,(%rcx)
    lea param_lt_ids(%rip),%rcx; movq $0,(%rcx)
    inc %rbx; mov $44,%rdi; call acceptc; jmp tpm_param_loop
tpm_param_byval:
    call peekident; test %rdx,%rdx; jz tpm_param_normal
    mov %rax,-112(%rbp); mov %rdx,-120(%rbp)
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    cmp $44,%rax; jne tpm_param_normal
    mov pos(%rip),%rax; add -120(%rbp),%rax
tpm_byval_ws: cmp endp(%rip),%rax; jae tpm_param_normal
    movzbq (%rax),%rcx
    cmp $32,%rcx; je tpm_byval_ws1; cmp $9,%rcx; je tpm_byval_ws1
    cmp $10,%rcx; je tpm_byval_ws1; cmp $13,%rcx; jne tpm_byval_chk
tpm_byval_ws1: inc %rax; jmp tpm_byval_ws
tpm_byval_chk: cmp $44,%rcx; je tpm_byval_ok
    cmp $41,%rcx; jne tpm_param_normal
tpm_byval_ok:
    mov -120(%rbp),%rax; add %rax,pos(%rip)
    movq $3,tr_ctx_recv(%rip)
    cmpq $6,tr_ctx_kind(%rip); je die_trait
    cmpq $7,tr_ctx_kind(%rip); je die_trait
    lea param_types(%rip),%rcx; mov tr_ctx_kind(%rip),%rax; mov %rax,(%rcx)
    lea param_auxs(%rip),%rcx; mov tr_ctx_aux(%rip),%rax; mov %rax,(%rcx)
    lea param_name_ptrs(%rip),%rcx; mov -112(%rbp),%rax; mov %rax,(%rcx)
    lea param_name_lens(%rip),%rcx; mov -120(%rbp),%rax; mov %rax,(%rcx)
    lea param_lt_ids(%rip),%rcx; movq $0,(%rcx)
    inc %rbx; mov $44,%rdi; call acceptc; jmp tpm_param_loop
tpm_param_normal:
    mov $9,%rdi; call acceptkw
    call peekident; test %rdx,%rdx; jz die_trait
    lea param_name_ptrs(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea param_name_lens(%rip),%rcx; mov %rdx,(%rcx,%rbx,8)
    add %rdx,pos(%rip)
    mov $58,%rdi; call expectc
    push %rbx; call parse_type; pop %rbx
    cmp $3,%rax; je die_type
    cmp $6,%rax; je die_type; cmp $7,%rax; je die_type
    cmp $9,%rax; je die_type; cmp $10,%rax; je die_type
    cmp $18,%rax; jne tpm_param_store
    cmpq $6,tr_ctx_kind(%rip); je die_type
    cmpq $7,tr_ctx_kind(%rip); je die_type
    mov tr_ctx_kind(%rip),%rax
    mov tr_ctx_aux(%rip),%rcx; mov %rcx,parsed_aux(%rip)
tpm_param_store:
    lea param_types(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea param_auxs(%rip),%rcx; mov parsed_aux(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    lea param_lt_ids(%rip),%rcx; movq $0,(%rcx,%rbx,8)
    inc %rbx; mov $44,%rdi; call acceptc; jmp tpm_param_loop
tpm_params_done:
    mov %rbx,param_count(%rip)
    movq $1,fn_ret_type(%rip); movq $0,fn_ret_aux(%rip)
    movq $-1,ret_ref_param(%rip)
    call peekc; cmp $45,%rax; jne tpm_ret_done
    incq pos(%rip); mov $62,%rdi; call expectc
    call parse_type
    cmp $3,%rax; je die_type; cmp $6,%rax; je die_type
    mov %rax,fn_ret_type(%rip)
    mov parsed_aux(%rip),%rax; mov %rax,fn_ret_aux(%rip)
    cmpq $18,fn_ret_type(%rip); jne tpm_ret_size
    cmpq $6,tr_ctx_kind(%rip); je die_type
    cmpq $7,tr_ctx_kind(%rip); je die_type
    mov tr_ctx_kind(%rip),%rax; mov %rax,fn_ret_type(%rip)
    mov tr_ctx_aux(%rip),%rax; mov %rax,fn_ret_aux(%rip)
tpm_ret_size:
    cmpq $7,fn_ret_type(%rip); je tpm_ret_sz
    cmpq $9,fn_ret_type(%rip); je tpm_ret_sz
    cmpq $10,fn_ret_type(%rip); jne tpm_ret_done
tpm_ret_sz:
    mov fn_ret_type(%rip),%rax; mov fn_ret_aux(%rip),%rdi; call type_size
    cmp $2,%rax; ja die_type
tpm_ret_done:
    call resolve_ret_ref
    call peekc; cmp $123,%rax; jne die_trait
    mov -88(%rbp),%rax; mov %rax,fn_unsafe(%rip)
    mov -80(%rbp),%rax; mov %rax,fn_inline_mark(%rip)
    call scan_inline_body
    mov inline_body_ptr(%rip),%rax; add inline_body_len(%rip),%rax
    mov %rax,pos(%rip)
    movq $0,fn_sret_size(%rip); movq $0,fn_is_decl(%rip)
    mov -96(%rbp),%rax; mov %rax,gen_nparams(%rip)
    xor %rcx,%rcx
tpm_gen_names: cmp $2,%rcx; jae tpm_gen_names_done
    lea gp_ptrs(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea gen_name_ptrs(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea gp_lens(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea gen_name_lens(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    inc %rcx; jmp tpm_gen_names
tpm_gen_names_done:
    mov -40(%rbp),%rdi; mov -48(%rbp),%rsi; call tr_mangle
    mov %rax,-112(%rbp); mov %rdx,-120(%rbp)
    mov fncount(%rip),%rax; mov %rax,-72(%rbp)
    mov -112(%rbp),%rax; mov -120(%rbp),%rdx; call register_fn
    mov fncount(%rip),%rax; cmp -72(%rbp),%rax; je tpm_die
    # bounds: impl then meth
    lea impl_gen_bounds(%rip),%rax; mov %rax,bound_src_bounds(%rip)
    lea impl_bound_assoc_np(%rip),%rax; mov %rax,bound_src_anp(%rip)
    lea impl_bound_assoc_nl(%rip),%rax; mov %rax,bound_src_anl(%rip)
    lea impl_bound_assoc_ek(%rip),%rax; mov %rax,bound_src_aek(%rip)
    lea impl_bound_assoc_ea(%rip),%rax; mov %rax,bound_src_aea(%rip)
    mov -72(%rbp),%rdi; xor %rsi,%rsi; mov impl_gen_n(%rip),%rdx
    call copy_bounds_to_fn
    lea meth_gen_bounds(%rip),%rax; mov %rax,bound_src_bounds(%rip)
    lea meth_bound_assoc_np(%rip),%rax; mov %rax,bound_src_anp(%rip)
    lea meth_bound_assoc_nl(%rip),%rax; mov %rax,bound_src_anl(%rip)
    lea meth_bound_assoc_ek(%rip),%rax; mov %rax,bound_src_aek(%rip)
    lea meth_bound_assoc_ea(%rip),%rax; mov %rax,bound_src_aea(%rip)
    mov -72(%rbp),%rdi; mov impl_gen_n(%rip),%rsi; mov meth_gen_n(%rip),%rdx
    call copy_bounds_to_fn
    lea fn_srcbase(%rip),%rax; mov -72(%rbp),%rcx
    mov srcbase(%rip),%rdx; mov %rdx,(%rax,%rcx,8)
    lea fn_endp(%rip),%rax; mov endp(%rip),%rdx; mov %rdx,(%rax,%rcx,8)
    lea fn_origin(%rip),%rax; mov arena_origin(%rip),%rdx
    mov %rdx,(%rax,%rcx,8)
    lea fn_ctx_kind(%rip),%rax; mov -16(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea fn_ctx_aux(%rip),%rax; mov -24(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea fn_ctx_trait(%rip),%rax; mov -8(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    cmpq $0,-8(%rbp); jl tpm_template_reg
    mov -8(%rbp),%rdi; mov -40(%rbp),%rsi; mov -48(%rbp),%rdx
    mov -72(%rbp),%rcx; call tr_check_sig_template
tpm_template_reg:
    mov -40(%rbp),%rdi; mov -48(%rbp),%rsi; mov -72(%rbp),%rdx
    call tr_register_method
    mov impl_gen_n(%rip),%rcx; mov %rcx,56(%rax)
    mov meth_gen_n(%rip),%rcx; mov %rcx,64(%rax)
    movq $0,tr_ctx_kind(%rip); movq $0,gp_n(%rip)
    movq $0,gen_nparams(%rip); movq $0,fn_inline_mark(%rip)
    pop %r12; pop %rbx; leave; ret
tpm_die: cmpq $0,-8(%rbp); jl die_trait; cmpq $3,-8(%rbp); jb die_drop
    jmp die_trait
tr_gen_default: # rdi tidx rsi tk rdx taux rcx mi
    push %rbp; mov %rsp,%rbp; sub $96,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    lea tr_traits(%rip),%rax; shl $11,%rdi; add %rdi,%rax
    lea 24(%rax),%rax; shl $8,%rcx; add %rcx,%rax; mov %rax,-40(%rbp)
    mov tr_arena_next(%rip),%rax; test %rax,%rax; jnz 1f
    lea tr_arena(%rip),%rax; mov %rax,tr_arena_next(%rip)
1:  mov %rax,-48(%rbp)
    lea s_tr_fn(%rip),%rdi; call tr_arena_puts
    mov -40(%rbp),%rax; mov (%rax),%rdi; mov 8(%rax),%rsi; call tr_arena_put
    mov -40(%rbp),%rax; mov 152(%rax),%rdi
    mov 160(%rax),%rsi; sub %rdi,%rsi; call tr_arena_put
    mov -40(%rbp),%rax; mov 168(%rax),%rdi
    mov 176(%rax),%rsi; sub %rdi,%rsi; call tr_arena_put
    mov pos(%rip),%rax; mov %rax,-56(%rbp)
    mov endp(%rip),%rax; mov %rax,-64(%rbp)
    mov srcbase(%rip),%rax; mov %rax,-72(%rbp)
    mov -40(%rbp),%rax; mov 168(%rax),%rdi; call origin_at; inc %rax; mov %rax,arena_origin(%rip)
    mov -48(%rbp),%rax; mov %rax,pos(%rip); mov %rax,srcbase(%rip)
    mov tr_arena_next(%rip),%rax; mov %rax,endp(%rip)
    mov -40(%rbp),%rax; cmpq $0,184(%rax); jne tgd_template
    cmpq $0,impl_gen_n(%rip); jne tgd_template
    mov -16(%rbp),%rax; mov %rax,tr_ctx_kind(%rip)
    mov -24(%rbp),%rax; mov %rax,tr_ctx_aux(%rip)
    mov -8(%rbp),%rax; mov %rax,tr_ctx_trait(%rip)
    movq $0,tr_ctx_recv(%rip)
    mov fncount(%rip),%rax; mov %rax,-80(%rbp)
    call parse_fn
    movq $0,arena_origin(%rip)
    mov -56(%rbp),%rax; mov %rax,pos(%rip)
    mov -64(%rbp),%rax; mov %rax,endp(%rip)
    mov -72(%rbp),%rax; mov %rax,srcbase(%rip)
    mov fncount(%rip),%rax; cmp -80(%rbp),%rax; je die_trait
    mov -8(%rbp),%rdi; mov -40(%rbp),%rax; mov (%rax),%rsi
    mov 8(%rax),%rdx; mov -80(%rbp),%rcx; call tr_check_sig
    mov -40(%rbp),%rax; mov (%rax),%rdi; mov 8(%rax),%rsi
    mov -80(%rbp),%rdx; call tr_register_method
    movq $0,56(%rax); movq $0,64(%rax)
    movq $0,tr_ctx_kind(%rip)
    leave; ret
tgd_template:
    # synthesized text is "fn name<sig><body>"; skip "fn " prefix by
    # parsing as one method: pos at arena start, one_method expects fn kw
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    call tr_parse_one_method
    movq $0,arena_origin(%rip)
    mov -56(%rbp),%rax; mov %rax,pos(%rip)
    mov -64(%rbp),%rax; mov %rax,endp(%rip)
    mov -72(%rbp),%rax; mov %rax,srcbase(%rip)
    leave; ret
parse_impl: # pos at impl kw
    push %rbp; mov %rsp,%rbp; sub $128,%rsp; push %rbx; push %r12
    mov pos(%rip),%rax; mov %rax,-96(%rbp)
    movq $0,impl_gen_n(%rip); movq $0,gp_n(%rip)
    mov $41,%rdi; call acceptkw; test %rax,%rax; jz die
    call peekc; cmp $60,%rax; jne pi_no_gen
    xor %rdi,%rdi; call parse_gen_params
    call copy_tmp_to_impl
pi_no_gen:
    call peekident; test %rdx,%rdx; jz die_trait
    mov %rax,-8(%rbp); mov %rdx,-16(%rbp); add %rdx,pos(%rip)
    movq $-1,-24(%rbp)
    mov $42,%rdi; call acceptkw; test %rax,%rax; jz 2f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call tr_find_trait
    cmp $0,%rax; jl die_trait; mov %rax,-24(%rbp)
    call peekident; test %rdx,%rdx; jz die_trait
    mov %rax,-32(%rbp); mov %rdx,-40(%rbp); add %rdx,pos(%rip)
    cmpq $3,-24(%rbp); jb pi_drop_type
    mov -32(%rbp),%rdi; mov -40(%rbp),%rsi; call tr_parse_impl_type
    mov %rax,-48(%rbp); mov tr_aux_out(%rip),%rax; mov %rax,-56(%rbp)
    mov -24(%rbp),%rdi; mov -48(%rbp),%rsi; mov -56(%rbp),%rdx
    call tr_impl_overlap; test %rax,%rax; jnz die_trait
    jmp pi_register
pi_drop_type: # impl Drop for T: struct / instantiation / template name
    cmpq $0,impl_gen_n(%rip); jne die_drop
    mov -32(%rbp),%rax; mov -40(%rbp),%rdx; call kwid
    test %rax,%rax; jnz die_drop
    mov -32(%rbp),%rax; mov -40(%rbp),%rdx; call find_struct
    cmp $0,%rax; jl die_drop; mov %rax,-88(%rbp)
    call struct_entry; cmpq $1,296(%rax); jne pi_drop_concrete
    call peekc; cmp $60,%rax; je pi_drop_inst
    movq $6,-48(%rbp); mov -88(%rbp),%rax; mov %rax,-56(%rbp)
    jmp pi_drop_overlap
pi_drop_inst:
    xor %rdi,%rdi; mov -88(%rbp),%rsi; call parse_decl_type
    movq $6,-48(%rbp); mov parsed_aux(%rip),%rax; mov %rax,-56(%rbp)
    jmp pi_drop_overlap
pi_drop_concrete:
    call peekc; cmp $60,%rax; je die_drop
    xor %rdi,%rdi; mov -88(%rbp),%rsi; call parse_decl_type
    movq $6,-48(%rbp); mov parsed_aux(%rip),%rax; mov %rax,-56(%rbp)
pi_drop_overlap: # duplicate exact or template-overlapping, any spelling
    xor %rbx,%rbx
pi_ov_loop: cmp tr_impl_count(%rip),%rbx; jae pi_register
    lea tr_impls(%rip),%rax; mov %rbx,%rcx; shl $7,%rcx; add %rcx,%rax
    cmpq $3,(%rax); jae pi_ov_next
    cmpq $6,8(%rax); jne pi_ov_next
    mov 16(%rax),%rax; mov %rax,-64(%rbp)
    cmp -56(%rbp),%rax; je die_drop
    mov -64(%rbp),%rax; call struct_entry; cmpq $1,296(%rax); jne pi_ov_newtmpl
    mov -56(%rbp),%rax; call struct_entry; cmpq $2,296(%rax); jne pi_ov_next
    mov 288(%rax),%rax; cmp -64(%rbp),%rax; je die_drop; jmp pi_ov_next
pi_ov_newtmpl:
    mov -56(%rbp),%rax; call struct_entry; cmpq $1,296(%rax); jne pi_ov_next
    mov -64(%rbp),%rax; call struct_entry; cmpq $2,296(%rax); jne pi_ov_next
    mov 288(%rax),%rax; cmp -56(%rbp),%rax; je die_drop
pi_ov_next: inc %rbx; jmp pi_ov_loop
pi_register:
    mov tr_impl_count(%rip),%rcx; cmp $64,%rcx; jae die
    incq tr_impl_count(%rip)
    lea tr_impls(%rip),%rax; shl $7,%rcx; add %rcx,%rax
    mov -24(%rbp),%rcx; mov %rcx,(%rax)
    mov -48(%rbp),%rcx; mov %rcx,8(%rax)
    mov -56(%rbp),%rcx; mov %rcx,16(%rax)
    mov -96(%rbp),%rcx; mov %rcx,24(%rax)
    jmp 3f
2:  mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call tr_parse_impl_type
    mov %rax,-48(%rbp); mov tr_aux_out(%rip),%rax; mov %rax,-56(%rbp)
3:  mov $123,%rdi; call expectc
    mov -48(%rbp),%rax; mov %rax,tr_ctx_kind(%rip)
    mov -56(%rbp),%rax; mov %rax,tr_ctx_aux(%rip)
    mov -24(%rbp),%rax; mov %rax,tr_ctx_trait(%rip)
    xor %rcx,%rcx
pi_gp: cmp impl_gen_n(%rip),%rcx; jae pi_gp_done
    lea impl_gen_ptrs(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea gp_ptrs(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea impl_gen_lens(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea gp_lens(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    inc %rcx; jmp pi_gp
pi_gp_done:
    mov impl_gen_n(%rip),%rax; mov %rax,gp_n(%rip)
    movq $0,gp_concrete(%rip)
    mov -24(%rbp),%rdi; mov -48(%rbp),%rsi; mov -56(%rbp),%rdx
    call tr_prescan_impl_assoc
    movq $0,tr_ctx_kind(%rip)
    cmpq $3,-24(%rbp); jb pi_items
    xor %r12,%r12
pi_assoc_missing:
    lea tr_assoc_n(%rip),%rax; mov -24(%rbp),%rcx
    cmp (%rax,%rcx,8),%r12; jae pi_items
    lea tr_assoc_ptrs(%rip),%rax; mov -24(%rbp),%rcx; shl $2,%rcx
    add %r12,%rcx; mov (%rax,%rcx,8),%rcx
    lea tr_assoc_lens(%rip),%rax; mov -24(%rbp),%rdx; shl $2,%rdx
    add %r12,%rdx; mov (%rax,%rdx,8),%r8
    mov -24(%rbp),%rdi; mov -48(%rbp),%rsi; mov -56(%rbp),%rdx
    push %r12; call tr_assoc_binding_exists; pop %r12
    test %rax,%rax; jz die_trait
    inc %r12; jmp pi_assoc_missing
pi_items:
31: mov $125,%rdi; call acceptc; test %rax,%rax; jnz 4f
    mov $78,%rdi; call acceptkw; test %rax,%rax; jz pi_method
    call peekident; test %rdx,%rdx; jz die_trait; add %rdx,pos(%rip)
    call gat_parse_decl_param; mov %rax,-120(%rbp)
    mov $61,%rdi; call expectc
    mov -48(%rbp),%rax; mov %rax,tr_ctx_kind(%rip)
    mov -56(%rbp),%rax; mov %rax,tr_ctx_aux(%rip)
    mov -24(%rbp),%rax; mov %rax,tr_ctx_trait(%rip)
    xor %rcx,%rcx
pi_gp2: cmp impl_gen_n(%rip),%rcx; jae pi_gp2_done
    lea impl_gen_ptrs(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea gp_ptrs(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea impl_gen_lens(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea gp_lens(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    inc %rcx; jmp pi_gp2
pi_gp2_done:
    mov impl_gen_n(%rip),%rax; mov %rax,gp_n(%rip)
    cmpq $2,-120(%rbp); jne pi_nogat
    mov impl_gen_n(%rip),%rcx
    lea gp_ptrs(%rip),%rax; mov gat_name_ptr(%rip),%rdx; mov %rdx,(%rax,%rcx,8)
    lea gp_lens(%rip),%rax; mov gat_name_len(%rip),%rdx; mov %rdx,(%rax,%rcx,8)
    incq gp_n(%rip)
pi_nogat:
    movq $0,gp_concrete(%rip)
    call parse_type
    mov $59,%rdi; call expectc
    movq $0,tr_ctx_kind(%rip); jmp 31b
pi_method:
    mov -24(%rbp),%rdi; mov -48(%rbp),%rsi; mov -56(%rbp),%rdx
    call tr_parse_one_method; jmp 31b
4:  cmpq $0,-24(%rbp); jl 99f
    lea tr_traits(%rip),%rax; mov -24(%rbp),%rcx; shl $11,%rcx; add %rcx,%rax
    mov %rax,-64(%rbp); movq $0,-104(%rbp)
pi_pass: xor %r12,%r12
41: mov -64(%rbp),%rax; cmp 16(%rax),%r12; jae pi_pass_done
    lea 24(%rax),%rax; mov %r12,%rcx; shl $8,%rcx; add %rcx,%rax
    mov %rax,-72(%rbp); movq $0,-80(%rbp); xor %rbx,%rbx
42: cmp tr_method_count(%rip),%rbx; jae 43f
    lea tr_methods(%rip),%rax; mov %rbx,%rcx; shl $7,%rcx; add %rcx,%rax
    mov %rax,-112(%rbp)
    mov -24(%rbp),%rcx; cmp %rcx,32(%rax); jne 421f
    mov (%rax),%rdi; mov 8(%rax),%rsi; mov -48(%rbp),%rdx; mov -56(%rbp),%rcx
    push %rbx; call tr_type_overlap; pop %rbx; test %rax,%rax; jz 421f
    mov -112(%rbp),%rax
    mov 16(%rax),%rdi; mov 24(%rax),%rsi
    mov -72(%rbp),%rax; mov (%rax),%rdx; mov 8(%rax),%rcx
    push %rbx; call tr_name_eq; pop %rbx; test %rax,%rax; jz 421f
    movq $1,-80(%rbp)
421: inc %rbx; jmp 42b
43: cmpq $0,-80(%rbp); jne 44f
    mov -72(%rbp),%rax; cmpq $0,144(%rax); jne 431f
    cmpq $3,-24(%rbp); jb die_drop; jmp die_trait
431: # default: template defaults in pass0, concrete in pass1
    mov -72(%rbp),%rax; cmpq $0,184(%rax); jne pi_def_tmpl
    cmpq $0,impl_gen_n(%rip); jne pi_def_tmpl
    cmpq $0,-104(%rbp); je 44f; jmp pi_def_gen
pi_def_tmpl:
    cmpq $0,-104(%rbp); jne 44f
pi_def_gen:
    mov -24(%rbp),%rdi; mov -48(%rbp),%rsi; mov -56(%rbp),%rdx
    mov %r12,%rcx; call tr_gen_default
44: inc %r12; jmp 41b
pi_pass_done:
    incq -104(%rbp); cmpq $2,-104(%rbp); jb pi_pass
99: movq $0,impl_gen_n(%rip); movq $0,gp_n(%rip)
    movq $0,tr_ctx_kind(%rip)
    pop %r12; pop %rbx; leave; ret
tr_check_bounds: # tr_bound_entry = fn entry; subst_* concrete
    push %rbp; mov %rsp,%rbp; sub $80,%rsp; push %rbx; push %r12
    mov tr_bound_entry(%rip),%rax; lea fns(%rip),%rcx; sub %rcx,%rax
    xor %rdx,%rdx; mov $384,%rcx; div %rcx; mov %rax,-8(%rbp)
    xor %rbx,%rbx
tcb_param: cmp $2,%rbx; jae tcb_done
    xor %r12,%r12
tcb_slot: cmp $2,%r12; jae tcb_param_next
    mov -8(%rbp),%rax; shl $5,%rax; lea gen_bounds(%rip),%rcx; add %rcx,%rax
    mov %rbx,%rcx; shl $4,%rcx; add %rcx,%rax
    mov (%rax,%r12,8),%rax; mov %rax,-16(%rbp)
    cmp $-3,%rax; je tcb_auto; cmp $-4,%rax; je tcb_auto
    cmp $-5,%rax; je tcb_auto
    cmp $0,%rax; jl tcb_slot_next
    jmp tcb_trait
tcb_auto:
    lea subst_kind(%rip),%rax; mov (%rax,%rbx,8),%rdi
    lea subst_aux(%rip),%rax; mov (%rax,%rbx,8),%rsi
    mov -16(%rbp),%rdx; neg %rdx; sub $2,%rdx
    xor %rcx,%rcx
    push %rbx; push %r12; call s46_type_auto; pop %r12; pop %rbx
    test %rax,%rax; jz die_sendsync
    jmp tcb_slot_next
tcb_trait:
    lea subst_kind(%rip),%rax; mov (%rax,%rbx,8),%rax; mov %rax,-24(%rbp)
    lea subst_aux(%rip),%rax; mov (%rax,%rbx,8),%rax; mov %rax,-32(%rbp)
    cmpq $0,-24(%rbp); je die_trait
    mov -24(%rbp),%rdi; call tr_deref_kind
    test %rax,%rax; jz tcb_query
    mov %rax,-24(%rbp)
    cmp $6,%rax; je tcb_query; cmp $7,%rax; je tcb_query
    movq $0,-32(%rbp)
tcb_query:
    mov -24(%rbp),%rdi; call tr_base_cat; mov %rax,-24(%rbp)
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; mov -32(%rbp),%rdx
    push %rbx; push %r12; call tr_impl_exists; pop %r12; pop %rbx
    test %rax,%rax; jz die_trait
    mov -8(%rbp),%rax; shl $2,%rax; mov %rbx,%rcx; shl $1,%rcx
    add %rcx,%rax; add %r12,%rax; mov %rax,-40(%rbp)
    lea fn_bound_assoc_np(%rip),%rcx; mov (%rcx,%rax,8),%rax
    test %rax,%rax; jz tcb_slot_next
    mov %rax,-48(%rbp)
    lea fn_bound_assoc_nl(%rip),%rcx; mov -40(%rbp),%rax
    mov (%rcx,%rax,8),%rax; mov %rax,-56(%rbp)
    lea fn_bound_assoc_ek(%rip),%rcx; mov -40(%rbp),%rax
    mov (%rcx,%rax,8),%rax; mov %rax,assoc_exp_kind(%rip)
    lea fn_bound_assoc_ea(%rip),%rcx; mov -40(%rbp),%rax
    mov (%rcx,%rax,8),%rax; mov %rax,assoc_exp_aux(%rip)
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; mov -32(%rbp),%rdx
    mov -48(%rbp),%rcx; mov -56(%rbp),%r8
    push %rbx; push %r12; call tr_check_assoc_bound; pop %r12; pop %rbx
tcb_slot_next: inc %r12; jmp tcb_slot
tcb_param_next: inc %rbx; jmp tcb_param
tcb_done: pop %r12; pop %rbx; leave; ret
tr_call_common: # tr_call_fidx/first/words0 globals; pos at '('
    push %rbp; mov %rsp,%rbp; sub $224,%rsp; push %rbx
    lea fns(%rip),%rax; mov tr_call_fidx(%rip),%rcx; imul $384,%rcx
    add %rcx,%rax; mov %rax,-8(%rbp)
    cmpq $0,272(%rax); je 1f; cmpq $0,unsafe_depth(%rip); je die_unsafe
1:  mov -8(%rbp),%rax; mov 320(%rax),%rax; mov %rax,-40(%rbp); movq $0,-48(%rbp)
    test %rax,%rax; jz 11f; mov %rax,%rdi; call alloc_temp; mov %rax,-48(%rbp)
11: mov $40,%rdi; call expectc
    mov callborrow_count(%rip),%rax; mov %rax,-16(%rbp)
    mov borrow_mode(%rip),%rax; mov %rax,-24(%rbp); movq $1,borrow_mode(%rip)
    mov pin_count(%rip),%rax; mov %rax,-56(%rbp)
    xor %rcx,%rcx
111: cmp $6,%rcx; jae 112f
    lea -112(%rbp),%rax; movq $-1,(%rax,%rcx,8)
    lea -160(%rbp),%rax; movq $-1,(%rax,%rcx,8)
    inc %rcx; jmp 111b
112:
    mov tr_call_first(%rip),%rbx; mov tr_call_words0(%rip),%rax; mov %rax,-32(%rbp)
2:  mov $41,%rdi; call acceptc; test %rax,%rax; jnz 3f
    mov -8(%rbp),%rax; cmp 24(%rax),%rbx; jae die_type
    mov 32(%rax,%rbx,8),%rcx; mov %rcx,hint_kind(%rip)
    mov 88(%rax,%rbx,8),%rcx; mov %rcx,hint_aux(%rip)
    movq $-1,expr_target(%rip); call clear_expr_targ
    push %rbx; mov $44,%rdi; call bare_var_ahead; pop %rbx
    cmp $0,%rax; jge tr_bare
    push %rbx; mov $41,%rdi; call bare_var_ahead; pop %rbx
    cmp $0,%rax; jge tr_bare
    push %rbx; call paren_bare_ahead; pop %rbx
tr_bare:
    lea -112(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    push %rbx; call parse_expr; pop %rbx
    lea arg_targets(%rip),%rcx; mov expr_target(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    lea -160(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -112(%rbp),%rcx; mov (%rcx,%rbx,8),%rdi; call pin_push
    mov -8(%rbp),%rax; mov 32(%rax,%rbx,8),%rdi; mov 88(%rax,%rbx,8),%rsi
    push %rbx; call check_expr_typed; pop %rbx
    lea s_push(%rip),%rsi; call emits; incq -32(%rbp)
    mov -8(%rbp),%rax; cmpq $8,32(%rax,%rbx,8); je 211f
    cmpq $21,32(%rax,%rbx,8); je 211f; cmpq $22,32(%rax,%rbx,8); je 211f
    cmpq $23,32(%rax,%rbx,8); je 211f; cmpq $24,32(%rax,%rbx,8); je 211f
    cmpq $25,32(%rax,%rbx,8); jne 21f
211: lea s_push_rdx(%rip),%rsi; call emits; incq -32(%rbp)
21: inc %rbx
    mov $44,%rdi; call acceptc; jmp 2b
3:  mov -56(%rbp),%rax; mov %rax,pin_count(%rip)
    mov -8(%rbp),%rax; cmp 24(%rax),%rbx; jne die_type
    mov -32(%rbp),%rcx
31: test %rcx,%rcx; jle 32f; dec %rcx
    push %rcx; lea s_pop(%rip),%rsi; call emits; pop %rcx
    push %rcx; lea argregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi; call emits
    lea s_nl(%rip),%rsi; call emits; pop %rcx; jmp 31b
32: cmpq $0,-40(%rbp); je 321f
    lea s_lea_minus(%rip),%rsi; call emits
    mov -48(%rbp),%rax; add -40(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_rbp_r10(%rip),%rsi; call emits
321: call emit_xmm_spill; lea s_call(%rip),%rsi; call emits
    mov -8(%rbp),%rax; mov 8(%rax),%rdx; mov (%rax),%rax; call emitfnlabel
    lea s_nl(%rip),%rsi; call emits; call emit_xmm_restore
    mov -16(%rbp),%rcx
4:  cmp callborrow_count(%rip),%rcx; jae 5f
    lea callborrows(%rip),%rax; mov (%rax,%rcx,8),%rax; push %rcx; call varentry
    pop %rcx; lea callborrow_mut(%rip),%rdx; cmpq $0,(%rdx,%rcx,8); je 41f
    cmpq $0,56(%rax); jle 98f; decq 56(%rax)
98:
    push %rcx; lea callborrows(%rip),%rax; mov (%rax,%rcx,8),%rax
    push %rax; call rng_mark; pop %rax; call rng_kill_var
    lea elem_flags(%rip),%rcx; movq $0,(%rcx,%rax,8); pop %rcx; jmp 42f
41: decq 48(%rax)
42: inc %rcx; jmp 4b
5:  call chk_invalidate
    mov -16(%rbp),%rax; mov %rax,callborrow_count(%rip)
    mov -24(%rbp),%rax; mov %rax,borrow_mode(%rip)
    mov -8(%rbp),%rax; mov 80(%rax),%rcx; mov %rcx,expr_aux(%rip)
    movq $0,expr_origin(%rip); movq $0,expr_pending(%rip); movq $-1,expr_target(%rip)
    call clear_expr_targ
    mov -8(%rbp),%rax; mov 328(%rax),%rax; cmp $0,%rax; jl 51f
    mov %rax,-64(%rbp)
    mov -8(%rbp),%rax; mov 16(%rax),%rax; call is_mut_ref_type
    test %rax,%rax; jz tr_ret_pending
    lea -112(%rbp),%rcx; mov -64(%rbp),%rax; mov (%rcx,%rax,8),%rax
    cmp $0,%rax; jl tr_ret_pending
    mov %rax,-72(%rbp)
    call varentry; mov 24(%rax),%rax; call is_mut_ref_type
    test %rax,%rax; jz tr_ret_pending
    mov -72(%rbp),%rdi; call copy_var_targets_expr
    mov -72(%rbp),%rcx; lea moved_flags(%rip),%rax; movq $1,(%rax,%rcx,8)
    mov -72(%rbp),%rdi; call clear_var_targets
    movq $2,expr_origin(%rip); movq $0,expr_pending(%rip)
    jmp 51f
tr_ret_pending:
    lea -160(%rbp),%rcx; mov -64(%rbp),%rax; mov (%rcx,%rax,8),%rdi
    call set_expr_targ_single
    movq $2,expr_origin(%rip); movq $1,expr_pending(%rip)
51: call clear_const
    mov -8(%rbp),%rax; mov 16(%rax),%rax; mov %rax,expr_type(%rip)
    pop %rbx; leave; ret
tr_preserve_regs:
    cmpq $4,regcount(%rip); jbe 9f
    lea s_push_r10(%rip),%rsi; call emits
    cmpq $5,regcount(%rip); jbe 1f
    lea s_push_r11(%rip),%rsi; call emits; ret
1:  lea s_sub8_rsp(%rip),%rsi; call emits
9:  ret
tr_restore_regs:
    cmpq $4,regcount(%rip); jbe 9f
    cmpq $5,regcount(%rip); jbe 1f
    lea s_pop_r11(%rip),%rsi; call emits; jmp 2f
1:  lea s_add8_rsp(%rip),%rsi; call emits
2:  lea s_pop_r10(%rip),%rsi; call emits
9:  ret
tr_method_call: # tr_recv_idx/tr_call_fidx/tr_recv_kind globals; pos at '('
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    movq $1,loop_dirty(%rip)
    mov tr_recv_idx(%rip),%rax; call check_not_moved
    mov tr_recv_idx(%rip),%rax; call mark_dirty_idx
    call tr_preserve_regs
    mov tr_recv_idx(%rip),%rax; call varentry; mov %rax,-8(%rbp)
    movq $0,-16(%rbp)
    cmpq $6,24(%rax); jne 2f
    cmpq $3,tr_recv_kind(%rip); je die_trait
    cmpq $2,tr_recv_kind(%rip); jne 11f
    cmpq $0,32(%rax); je die_mut
    mov tr_recv_idx(%rip),%rax; call nll_release
    mov -8(%rbp),%rax; cmpq $0,48(%rax); jne die_borrow
    cmpq $0,56(%rax); jne die_borrow; movq $1,56(%rax); movq $2,-16(%rbp)
    jmp 12f
11: mov tr_recv_idx(%rip),%rax; call nll_release
    mov -8(%rbp),%rax; cmpq $0,56(%rax); jne die_borrow
    incq 48(%rax); movq $1,-16(%rbp)
12: movq $1,force_frame(%rip)
    mov $6,%rax; mov -8(%rbp),%rcx; mov 40(%rcx),%rdi; call type_size
    mov -8(%rbp),%rcx; add 16(%rcx),%rax; dec %rax; call emit_lea_slot
    lea s_push(%rip),%rsi; call emits; jmp 9f
2:  cmpq $11,24(%rax); jne 3f
    cmpq $1,tr_recv_kind(%rip); jne die_borrow
    mov 16(%rax),%rax; call emit_var_load
    lea s_push(%rip),%rsi; call emits; jmp 9f
3:  cmpq $12,24(%rax); jne 4f
    cmpq $3,tr_recv_kind(%rip); je die_trait
    mov 16(%rax),%rax; call emit_var_load
    lea s_push(%rip),%rsi; call emits; jmp 9f
4:  cmpq $1,24(%rax); je 41f; cmpq $2,24(%rax); je 41f
    cmpq $28,24(%rax); jne 5f
41:
    cmpq $3,tr_recv_kind(%rip); jne 411f
    mov 16(%rax),%rax; call emit_var_load
    lea s_push(%rip),%rsi; call emits; jmp 9f
411: cmpq $2,tr_recv_kind(%rip); jne 42f
    cmpq $0,32(%rax); je die_mut
    mov tr_recv_idx(%rip),%rax; call nll_release
    mov -8(%rbp),%rax; cmpq $0,48(%rax); jne die_borrow
    cmpq $0,56(%rax); jne die_borrow; movq $1,56(%rax); movq $2,-16(%rbp)
    jmp 43f
42: mov tr_recv_idx(%rip),%rax; call nll_release
    mov -8(%rbp),%rax; cmpq $0,56(%rax); jne die_borrow
    incq 48(%rax); movq $1,-16(%rbp)
43: movq $1,force_frame(%rip)
    mov -8(%rbp),%rax; mov 16(%rax),%rax
    cmp $5000,%rax; jb 433f; cmp $5007,%rax; ja 433f
    mov nextslot(%rip),%rcx; cmp $7,%rcx; jae 434f; mov $7,%rcx
434: mov -8(%rbp),%rdx; mov %rcx,16(%rdx)
    lea 1(%rcx),%rdx; mov %rdx,nextslot(%rip)
    cmp maxslot(%rip),%rcx; jbe 435f; mov %rcx,maxslot(%rip)
435: push %rcx; push %rax; lea s_movq(%rip),%rsi; call emits
    pop %rax; sub $4992,%rax; call emit_xmm_reg
    lea s_comma_minus(%rip),%rsi; call emits
    pop %rax; inc %rax; imul $8,%rax; call emitnum; lea s_rbp_nl(%rip),%rsi; call emits
    mov -8(%rbp),%rax; mov 16(%rax),%rax; jmp 44f
433: cmp $6,%rax; ja 44f
    mov %rax,%rcx; mov borrowed_bitmap(%rip),%rdx
    bts %rcx,%rdx; mov %rdx,borrowed_bitmap(%rip)
    mov nextslot(%rip),%rcx; cmp $7,%rcx; jae 431f; mov $7,%rcx
431: mov -8(%rbp),%rdx; mov %rcx,16(%rdx)
    lea 1(%rcx),%rdx; mov %rdx,nextslot(%rip)
    cmp maxslot(%rip),%rcx; jbe 432f; mov %rcx,maxslot(%rip)
432: push %rcx; push %rax; lea s_mov(%rip),%rsi; call emits
    pop %rax; call emit_var_operand
    lea s_comma_minus(%rip),%rsi; call emits
    pop %rax; inc %rax; imul $8,%rax; call emitnum; lea s_rbp_nl(%rip),%rsi; call emits
    mov -8(%rbp),%rax; mov 16(%rax),%rax
44: call emit_lea_slot
    lea s_push(%rip),%rsi; call emits; jmp 9f
5:  cmpq $7,24(%rax); jne 6f
    cmpq $3,tr_recv_kind(%rip); je die_trait
    cmpq $2,tr_recv_kind(%rip); jne 51f
    cmpq $0,32(%rax); je die_mut
    mov tr_recv_idx(%rip),%rax; call nll_release
    mov -8(%rbp),%rax; cmpq $0,48(%rax); jne die_borrow
    cmpq $0,56(%rax); jne die_borrow; movq $1,56(%rax); movq $2,-16(%rbp)
    jmp 52f
51: mov tr_recv_idx(%rip),%rax; call nll_release
    mov -8(%rbp),%rax; cmpq $0,56(%rax); jne die_borrow
    incq 48(%rax); movq $1,-16(%rbp)
52: movq $1,force_frame(%rip)
    mov $7,%rax; mov -8(%rbp),%rcx; mov 40(%rcx),%rdi; call type_size
    mov -8(%rbp),%rcx; add 16(%rcx),%rax; dec %rax; call emit_lea_slot
    lea s_push(%rip),%rsi; call emits; jmp 9f
6:  cmpq $4,24(%rax); je 61f; cmpq $26,24(%rax); je 61f
    cmpq $29,24(%rax); je 61f; cmpq $11,24(%rax); je 61f
    cmpq $31,24(%rax); jne 7f
61: cmpq $1,tr_recv_kind(%rip); jne die_borrow
    mov -8(%rbp),%rax; mov 16(%rax),%rax; call emit_var_load
    lea s_push(%rip),%rsi; call emits; jmp 9f
7:  cmpq $5,24(%rax); je 71f; cmpq $27,24(%rax); je 71f
    cmpq $30,24(%rax); je 71f; cmpq $12,24(%rax); je 71f
    cmpq $32,24(%rax); jne die_trait
71: cmpq $3,tr_recv_kind(%rip); je die_trait
    mov -8(%rbp),%rax; mov 16(%rax),%rax; call emit_var_load
    lea s_push(%rip),%rsi; call emits
9:  movq $1,tr_call_first(%rip); movq $1,tr_call_words0(%rip)
    mov pin_count(%rip),%rax; mov %rax,-24(%rbp)
    mov tr_recv_idx(%rip),%rdi; call pin_push
    call tr_call_common
    mov -24(%rbp),%rax; mov %rax,pin_count(%rip)
    call tr_restore_regs
    cmpq $1,-16(%rbp); jne 91f
    mov tr_recv_idx(%rip),%rax; call varentry; decq 48(%rax)
91: cmpq $2,-16(%rbp); jne 92f
    mov tr_recv_idx(%rip),%rax; call varentry; movq $0,56(%rax)
    mov tr_recv_idx(%rip),%rax; push %rax; call rng_mark
    pop %rax; call rng_kill_var
    mov tr_recv_idx(%rip),%rax; lea elem_flags(%rip),%rcx; movq $0,(%rcx,%rax,8)
92: lea fns(%rip),%rax; mov tr_call_fidx(%rip),%rcx; imul $384,%rcx; add %rcx,%rax
    cmpq $0,328(%rax); jne 99f
    mov 16(%rax),%rax; call is_mut_ref_type; test %rax,%rax; jz 93f
    mov tr_recv_idx(%rip),%rax; call varentry; mov 24(%rax),%rax
    call is_mut_ref_type; test %rax,%rax; jz 93f
    mov tr_recv_idx(%rip),%rdi; call copy_var_targets_expr
    mov tr_recv_idx(%rip),%rcx; lea moved_flags(%rip),%rax
    movq $1,(%rax,%rcx,8)
    mov tr_recv_idx(%rip),%rdi; call clear_var_targets
    movq $2,expr_origin(%rip); movq $0,expr_pending(%rip); jmp 99f
93: mov tr_recv_idx(%rip),%rdi; call set_expr_targ_single
    movq $2,expr_origin(%rip); movq $1,expr_pending(%rip)
99: leave; ret
tr_assoc_call: # tr_call_fidx global; pos at '('
    movq $1,loop_dirty(%rip)
    call tr_preserve_regs
    movq $0,tr_call_first(%rip); movq $0,tr_call_words0(%rip)
    call tr_call_common
    jmp tr_restore_regs

# ---- step39 dyn flatten + template method call ----
dyn_flat_count: # rdi tidx -> rax flattened method count (own + supers)
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rdi,-8(%rbp); call tr_trait_entry
    mov 16(%rax),%rax; mov %rax,-16(%rbp); xor %rbx,%rbx
1:  lea tr_super_n(%rip),%rax; mov -8(%rbp),%rcx
    cmp (%rax,%rcx,8),%rbx; jae 9f
    lea tr_supers(%rip),%rax; mov -8(%rbp),%rcx; shl $2,%rcx; add %rbx,%rcx
    mov (%rax,%rcx,8),%rdi; push %rbx; call dyn_flat_count; pop %rbx
    add %rax,-16(%rbp); inc %rbx; jmp 1b
9:  mov -16(%rbp),%rax; pop %rbx; leave; ret
dyn_find_rec: # rdi tidx rsi name rdx namelen rcx start -> rax idx or -1
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp)
    call tr_trait_entry; mov %rax,-40(%rbp); xor %rbx,%rbx
1:  mov -40(%rbp),%rax; cmp 16(%rax),%rbx; jae 2f
    lea 24(%rax),%rax; mov %rbx,%rcx; shl $8,%rcx; add %rcx,%rax
    mov %rax,-48(%rbp)
    mov (%rax),%rdi; mov 8(%rax),%rsi; mov -16(%rbp),%rdx; mov -24(%rbp),%rcx
    push %rbx; call tr_name_eq; pop %rbx; test %rax,%rax; jz 11f
    mov -48(%rbp),%rax; mov %rax,dyn_found_entry(%rip)
    mov -8(%rbp),%rax; mov %rax,dyn_found_trait(%rip)
    mov -32(%rbp),%rax; add %rbx,%rax; pop %rbx; leave; ret
11: inc %rbx; jmp 1b
2:  mov -40(%rbp),%rax; mov 16(%rax),%rax; add -32(%rbp),%rax
    mov %rax,-32(%rbp); xor %rbx,%rbx
21: lea tr_super_n(%rip),%rax; mov -8(%rbp),%rcx
    cmp (%rax,%rcx,8),%rbx; jae 9f
    lea tr_supers(%rip),%rax; mov -8(%rbp),%rcx; shl $2,%rcx; add %rbx,%rcx
    mov (%rax,%rcx,8),%rax; mov %rax,-56(%rbp)
    mov %rax,%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; push %rbx; call dyn_find_rec; pop %rbx
    cmp $0,%rax; jge 8f
    mov -56(%rbp),%rdi; push %rbx; call dyn_flat_count; pop %rbx
    add %rax,-32(%rbp); inc %rbx; jmp 21b
8:  pop %rbx; leave; ret
9:  mov $-1,%rax; pop %rbx; leave; ret
dyn_emit_rec: # rdi tidx rsi tk rdx taux; emit flattened vtable slots
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx; push %r12
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    call tr_trait_entry; mov %rax,-32(%rbp); xor %r12,%r12
1:  mov -32(%rbp),%rax; cmp 16(%rax),%r12; jae 2f
    lea 24(%rax),%rax; mov %r12,%rcx; shl $8,%rcx; add %rcx,%rax
    mov %rax,-40(%rbp)
    cmpq $1,16(%rax); je 11f; cmpq $2,16(%rax); jne 6f
11: mov -16(%rbp),%rdi; mov -24(%rbp),%rsi
    mov -40(%rbp),%rax; mov (%rax),%rdx; mov 8(%rax),%rcx
    xor %r8,%r8; push %r12; call tr_find_method; pop %r12
    cmp $0,%rax; jl 6f
    lea tr_methods(%rip),%rcx; shl $7,%rax; add %rax,%rcx
    mov 48(%rcx),%rax; imul $384,%rax; lea fns(%rip),%rcx; add %rcx,%rax
    mov %rax,-48(%rbp)
    lea s_quad_sp(%rip),%rsi; call emits
    mov -48(%rbp),%rax; mov 8(%rax),%rdx; mov (%rax),%rax; call emitfnlabel
    lea s_nl(%rip),%rsi; call emits; jmp 61f
6:  lea s_quad_sp(%rip),%rsi; call emits
    xor %eax,%eax; call emitnum; lea s_nl(%rip),%rsi; call emits
61: inc %r12; jmp 1b
2:  xor %rbx,%rbx
21: lea tr_super_n(%rip),%rax; mov -8(%rbp),%rcx
    cmp (%rax,%rcx,8),%rbx; jae 9f
    lea tr_supers(%rip),%rax; mov -8(%rbp),%rcx; shl $2,%rcx; add %rbx,%rcx
    mov (%rax,%rcx,8),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    push %rbx; call dyn_emit_rec; pop %rbx
    inc %rbx; jmp 21b
9:  pop %r12; pop %rbx; leave; ret
tmpl_check_inline: # tr_call_fidx set; depth/unsafe/budget like generic fn
    lea fns(%rip),%rax; mov tr_call_fidx(%rip),%rcx; imul $384,%rcx
    add %rcx,%rax
    cmpq $8,inline_active(%rip); jae die_type
    cmpq $0,272(%rax); je 1f; cmpq $0,unsafe_depth(%rip); je die_unsafe
1:  mov inline_budget(%rip),%rcx; add 200(%rax),%rcx
    cmp $65536,%rcx; ja die_type; mov %rcx,inline_budget(%rip)
    ret
tr_template_assoc_call: # tr_call_fidx/tmpl_impl_n/tmpl_meth_n; pos '(' or '::<'
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    movq $1,loop_dirty(%rip)
    call skip; mov pos(%rip),%rax
    cmpb $58,(%rax); jne tta_paren
    cmpb $58,1(%rax); jne tta_paren
    cmpb $60,2(%rax); jne tta_paren
    cmpq $0,tmpl_meth_n(%rip); je tta_off0
    mov tmpl_impl_n(%rip),%rax; mov %rax,exp_offset(%rip); jmp tta_turbo
tta_off0: movq $0,exp_offset(%rip)
tta_turbo: call parse_turbofish_types
tta_paren:
    mov $40,%rdi; call expectc
    call tmpl_check_inline
    lea fns(%rip),%rax; mov tr_call_fidx(%rip),%rcx; imul $384,%rcx
    add %rcx,%rax; mov (%rax),%rcx; mov 8(%rax),%rdx
    lea tta_after(%rip),%rax; push %rax; push %rcx; push %rdx
    jmp do_inline_call
tta_after:
    leave; ret
tr_template_method_call: # tr_recv_idx/fidx/recv_kind, tmpl_*; pos '(' or '::<'
    push %rbp; mov %rsp,%rbp; sub $160,%rsp; push %rbx; push %r12; push %r13
    movq $1,loop_dirty(%rip)
    mov pos(%rip),%rax; mov %rax,-8(%rbp)
    mov endp(%rip),%rax; mov %rax,-16(%rbp)
    mov srcbase(%rip),%rax; mov %rax,-24(%rbp)
    mov arena_origin(%rip),%rax; mov %rax,-32(%rbp)
    call skip; mov pos(%rip),%rax
    cmpb $58,(%rax); jne ttm_paren
    cmpb $58,1(%rax); jne ttm_paren
    cmpb $60,2(%rax); jne ttm_paren
    cmpq $0,tmpl_meth_n(%rip); je ttm_off0
    mov tmpl_impl_n(%rip),%rax; mov %rax,exp_offset(%rip); jmp ttm_turbo
ttm_off0: movq $0,exp_offset(%rip)
ttm_turbo: call parse_turbofish_types
ttm_paren:
    call peekc; cmp $40,%rax; jne die_trait
    mov pos(%rip),%rax; mov %rax,-40(%rbp) # '(' pos
    # scan matching ')'
    mov %rax,%rbx; xor %r12,%r12; xor %r13,%r13
ttm_scan:
    cmp endp(%rip),%rbx; jae die
    movzbq (%rbx),%rcx
    test %r13,%r13; jz ttm_nostr
    cmp $92,%rcx; jne ttm_str1; add $2,%rbx; jmp ttm_scan
ttm_str1: cmp $34,%rcx; jne ttm_str2; xor %r13,%r13
ttm_str2: inc %rbx; jmp ttm_scan
ttm_nostr:
    cmp $34,%rcx; jne ttm_nc; mov $1,%r13; inc %rbx; jmp ttm_scan
ttm_nc: cmp $47,%rcx; jne ttm_nb; cmpb $47,1(%rbx); jne ttm_nb
ttm_comment: cmp endp(%rip),%rbx; jae die
    cmpb $10,(%rbx); je ttm_scan; inc %rbx; jmp ttm_comment
ttm_nb: cmp $40,%rcx; je ttm_open; cmp $91,%rcx; je ttm_open
    cmp $123,%rcx; jne ttm_close
ttm_open: inc %r12; inc %rbx; jmp ttm_scan
ttm_close: cmp $41,%rcx; je ttm_close1; cmp $93,%rcx; je ttm_close1
    cmp $125,%rcx; jne ttm_other
ttm_close1: dec %r12; inc %rbx; test %r12,%r12; jnz ttm_scan
    jmp ttm_scanned
ttm_other: inc %rbx; jmp ttm_scan
ttm_scanned:
    mov %rbx,-48(%rbp) # after ')'
    mov -40(%rbp),%rax; inc %rax; mov %rax,-56(%rbp) # arg text start
    mov %rbx,%rax; dec %rax; mov %rax,-64(%rbp) # arg text end
    # receiver var info
    mov tr_recv_idx(%rip),%rax; call varentry; mov %rax,-72(%rbp)
    mov 24(%rax),%rax; mov %rax,-80(%rbp)
    # build synthesized arg list in tr_arena
    mov tr_arena_next(%rip),%rax; test %rax,%rax; jnz ttm_arena
    lea tr_arena(%rip),%rax; mov %rax,tr_arena_next(%rip)
ttm_arena: mov %rax,-88(%rbp)
    mov -80(%rbp),%rax; call is_ref_type; test %rax,%rax; jnz ttm_recv_name
    cmpq $3,tr_recv_kind(%rip); je ttm_recv_name
    cmpq $2,tr_recv_kind(%rip); jne ttm_recv_shared
    lea s_amp_mut(%rip),%rdi; call tr_arena_puts; jmp ttm_recv_name
ttm_recv_shared:
    lea s_amp(%rip),%rdi; call tr_arena_puts
ttm_recv_name:
    mov -72(%rbp),%rax; mov (%rax),%rdi; mov 8(%rax),%rsi
    call tr_arena_put
    # comma if arg text has non-ws
    mov -56(%rbp),%rbx
ttm_arg_ws: cmp -64(%rbp),%rbx; jae ttm_no_args
    movzbq (%rbx),%rcx
    cmp $32,%rcx; je ttm_arg_ws1; cmp $9,%rcx; je ttm_arg_ws1
    cmp $10,%rcx; je ttm_arg_ws1; cmp $13,%rcx; jne ttm_has_args
ttm_arg_ws1: inc %rbx; jmp ttm_arg_ws
ttm_has_args:
    lea s_comma_ch(%rip),%rdi; call tr_arena_puts
    mov -56(%rbp),%rdi; mov -64(%rbp),%rsi; sub %rdi,%rsi
    call tr_arena_put
ttm_no_args:
    lea s_rparen_ch(%rip),%rdi; call tr_arena_puts
    call tmpl_check_inline
    cmpq $0,-32(%rbp); jne ttm_origin_done
    mov -8(%rbp),%rdi; call origin_at; inc %rax
    mov %rax,arena_origin(%rip)
ttm_origin_done:
    mov -88(%rbp),%rax; mov %rax,pos(%rip); mov %rax,srcbase(%rip)
    mov tr_arena_next(%rip),%rax; mov %rax,endp(%rip)
    lea fns(%rip),%rax; mov tr_call_fidx(%rip),%rcx; imul $384,%rcx
    add %rcx,%rax; mov (%rax),%rcx; mov 8(%rax),%rdx
    lea ttm_after(%rip),%rax; push %rax; push %rcx; push %rdx
    jmp do_inline_call
ttm_after:
    mov -48(%rbp),%rax; mov %rax,pos(%rip)
    mov -16(%rbp),%rax; mov %rax,endp(%rip)
    mov -24(%rbp),%rax; mov %rax,srcbase(%rip)
    mov -32(%rbp),%rax; mov %rax,arena_origin(%rip)
    lea fns(%rip),%rax; mov tr_call_fidx(%rip),%rcx; imul $384,%rcx
    add %rcx,%rax; cmpq $0,328(%rax); jne ttm_done
    mov expr_type(%rip),%rax; call is_ref_type; test %rax,%rax; jz ttm_done
    mov tr_recv_idx(%rip),%rdi; call set_expr_targ_single
    movq $2,expr_origin(%rip); movq $1,expr_pending(%rip)
ttm_done:
    pop %r13; pop %r12; pop %rbx; leave; ret
tr_dyn_call: # tr_recv_idx/dyn_mptr/dyn_mlen globals; pos at '('
    push %rbp; mov %rsp,%rbp; sub $160,%rsp; push %rbx
    movq $1,loop_dirty(%rip)
    mov tr_recv_idx(%rip),%rax; mov %rax,-8(%rbp)
    call varentry; mov 24(%rax),%rcx; mov %rcx,-24(%rbp)
    mov 40(%rax),%rcx; mov %rcx,-16(%rbp)
    mov 16(%rax),%rcx; mov %rcx,-64(%rbp)
    mov -16(%rbp),%rdi; mov dyn_mptr(%rip),%rsi
    mov dyn_mlen(%rip),%rdx; xor %rcx,%rcx; call dyn_find_rec
    cmp $0,%rax; jl die_trait; mov %rax,%rbx
    mov dyn_found_entry(%rip),%rax; mov %rax,-40(%rbp)
2:  mov %rbx,-32(%rbp)
    mov -40(%rbp),%rax; mov 16(%rax),%rcx; mov %rcx,-48(%rbp)
    cmp $1,%rcx; je 21f; cmp $2,%rcx; jne die_trait
    cmpq $21,-24(%rbp); je die_borrow
21: mov -40(%rbp),%rax; mov 128(%rax),%rcx; mov %rcx,-56(%rbp)
    cmp $18,%rcx; je die_trait; cmp $19,%rcx; je die_trait
    cmp $20,%rcx; je die_trait
    movq $0,-104(%rbp); movq $0,-112(%rbp)
    cmp $6,%rcx; je 211f; cmp $7,%rcx; je 212f
    cmp $9,%rcx; je 212f; cmp $10,%rcx; jne 213f
212: mov -56(%rbp),%rax; mov -40(%rbp),%rcx; mov 136(%rcx),%rdi
    call type_size; cmp $2,%rax; jbe 213f; dec %rax; jmp 214f
211: mov $6,%rax; mov -40(%rbp),%rcx; mov 136(%rcx),%rdi
    call type_size; test %rax,%rax; jnz 214f; mov $1,%rax
214: mov %rax,-104(%rbp); mov %rax,%rdi; call alloc_temp; mov %rax,-112(%rbp)
213:
    mov -8(%rbp),%rax; call check_not_moved
    mov -8(%rbp),%rax; call mark_dirty_idx
    call tr_preserve_regs
    movq $1,force_frame(%rip)
    lea s_mov(%rip),%rsi; call emits
    mov -64(%rbp),%rax; inc %rax; call emit_slot_stack
    lea s_comma_rax(%rip),%rsi; call emits
    lea s_push(%rip),%rsi; call emits
    movq $1,-72(%rbp)
    mov $40,%rdi; call expectc
    mov callborrow_count(%rip),%rax; mov %rax,-80(%rbp)
    mov borrow_mode(%rip),%rax; mov %rax,-88(%rbp); movq $1,borrow_mode(%rip)
    mov pin_count(%rip),%rax; mov %rax,-128(%rbp)
    mov -8(%rbp),%rdi; call pin_push
    movq $1,-96(%rbp)
3:  mov $41,%rdi; call acceptc; test %rax,%rax; jnz 4f
    mov -40(%rbp),%rax; mov -96(%rbp),%rcx; cmp 24(%rax),%rcx; jae die_type
    mov 32(%rax,%rcx,8),%rcx; mov %rcx,-104(%rbp)
    mov -40(%rbp),%rax; mov -96(%rbp),%rcx; mov 80(%rax,%rcx,8),%rcx
    mov %rcx,-112(%rbp)
    cmpq $18,-104(%rbp); je die_trait
    cmpq $19,-104(%rbp); jne 31f
    movq $21,-104(%rbp); mov -16(%rbp),%rax; mov %rax,-112(%rbp); jmp 33f
31: cmpq $20,-104(%rbp); jne 33f
    movq $22,-104(%rbp); mov -16(%rbp),%rax; mov %rax,-112(%rbp)
33: mov -104(%rbp),%rax; mov %rax,hint_kind(%rip)
    mov -112(%rbp),%rax; mov %rax,hint_aux(%rip)
    movq $-1,expr_target(%rip); call clear_expr_targ
    mov $44,%rdi; call bare_var_ahead; cmp $0,%rax; jge dyn_bare
    mov $41,%rdi; call bare_var_ahead; cmp $0,%rax; jge dyn_bare
    call paren_bare_ahead
dyn_bare: mov %rax,-136(%rbp)
    call parse_expr
    lea arg_targets(%rip),%rcx; mov -96(%rbp),%rdx
    mov expr_target(%rip),%rax; mov %rax,(%rcx,%rdx,8)
    mov -136(%rbp),%rdi; call pin_push
    mov -104(%rbp),%rdi; mov -112(%rbp),%rsi; call check_expr_typed
    lea s_push(%rip),%rsi; call emits; incq -72(%rbp)
    cmpq $8,-104(%rbp); je 34f; cmpq $21,-104(%rbp); je 34f
    cmpq $22,-104(%rbp); jne 35f
34: lea s_push_rdx(%rip),%rsi; call emits; incq -72(%rbp)
35: incq -96(%rbp)
    mov $44,%rdi; call acceptc; jmp 3b
4:  mov -128(%rbp),%rax; mov %rax,pin_count(%rip)
    mov -40(%rbp),%rax; mov -96(%rbp),%rcx; cmp 24(%rax),%rcx; jne die_type
    mov -72(%rbp),%rcx
41: test %rcx,%rcx; jle 42f; dec %rcx
    push %rcx; lea s_pop(%rip),%rsi; call emits; pop %rcx
    push %rcx; lea argregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi; call emits
    lea s_nl(%rip),%rsi; call emits; pop %rcx; jmp 41b
42: cmpq $0,-104(%rbp); je 421f
    lea s_lea_minus(%rip),%rsi; call emits
    mov -112(%rbp),%rax; add -104(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_rbp_r10(%rip),%rsi; call emits
421: call emit_xmm_spill; lea s_mov(%rip),%rsi; call emits
    mov -64(%rbp),%rax; call emit_slot_stack
    lea s_comma_r11(%rip),%rsi; call emits
    lea s_mov_vt_r10_pre(%rip),%rsi; call emits
    mov -32(%rbp),%rax; shl $3,%rax; call emitnum
    lea s_vt_r11_post(%rip),%rsi; call emits
    call emit_xmm_restore; call tr_restore_regs
    mov -80(%rbp),%rcx
5:  cmp callborrow_count(%rip),%rcx; jae 6f
    lea callborrows(%rip),%rax; mov (%rax,%rcx,8),%rax; push %rcx; call varentry
    pop %rcx; lea callborrow_mut(%rip),%rdx; cmpq $0,(%rdx,%rcx,8); je 51f
    cmpq $0,56(%rax); jle 98f; decq 56(%rax)
98:
    push %rcx; lea callborrows(%rip),%rax; mov (%rax,%rcx,8),%rax
    push %rax; call rng_mark; pop %rax; call rng_kill_var
    lea elem_flags(%rip),%rcx; movq $0,(%rcx,%rax,8); pop %rcx; jmp 52f
51: decq 48(%rax)
52: inc %rcx; jmp 5b
6:  call chk_invalidate
    mov -80(%rbp),%rax; mov %rax,callborrow_count(%rip)
    mov -88(%rbp),%rax; mov %rax,borrow_mode(%rip)
    mov -40(%rbp),%rax; mov 136(%rax),%rcx; mov %rcx,expr_aux(%rip)
    movq $0,expr_origin(%rip); movq $0,expr_pending(%rip); movq $-1,expr_target(%rip)
    call clear_const
    mov -56(%rbp),%rax; mov %rax,expr_type(%rip)
    pop %rbx; leave; ret
tr_emit_vtables: # after parse_program; .rodata vtable per registered pair
    push %rbp; mov %rsp,%rbp; sub $96,%rsp; push %rbx; push %r12
    cmpq $0,vt_count(%rip); je 99f
    lea s_section_ro(%rip),%rsi; call emits
    xor %rbx,%rbx
1:  cmp vt_count(%rip),%rbx; jae 8f
    lea vt_table(%rip),%rax; mov %rbx,%rcx; shl $5,%rcx; add %rcx,%rax
    mov (%rax),%rcx; mov %rcx,-8(%rbp)
    mov 8(%rax),%rcx; mov %rcx,-16(%rbp)
    mov 16(%rax),%rcx; mov %rcx,-24(%rbp)
    lea s_vt_label(%rip),%rsi; call emits
    mov -8(%rbp),%rax; call emitnum
    lea s_us(%rip),%rsi; call emits
    mov -16(%rbp),%rax; call emitnum
    lea s_us(%rip),%rsi; call emits
    mov -24(%rbp),%rax; call emitnum
    lea s_colon(%rip),%rsi; call emits
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    push %rbx; call dyn_emit_rec; pop %rbx
    inc %rbx; jmp 1b
8:  lea s_section_text(%rip),%rsi; call emits
99: pop %r12; pop %rbx; leave; ret
tr_maybe_method: # rdi name ptr rsi len, pos after name at '.' -> rax 1/0
    push %rbp; mov %rsp,%rbp; sub $160,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    mov %rdi,%rax; mov %rsi,%rdx; call findvaridx
    cmp $0,%rax; jl 90f; mov %rax,-24(%rbp); call varentry
    mov 24(%rax),%rcx; mov %rcx,-32(%rbp)
    mov 40(%rax),%rcx; mov %rcx,-40(%rbp)
    movq $0,-48(%rbp); movq $0,-56(%rbp)
    cmpq $6,-32(%rbp); jne tmm_no_synth
    mov $6,%rdi; mov -40(%rbp),%rsi; call s46_cat
    test %rax,%rax; jnz 90f
tmm_no_synth:
    cmpq $6,-32(%rbp); je 1f; cmpq $11,-32(%rbp); je 1f
    cmpq $12,-32(%rbp); jne 2f
1:  movq $6,-48(%rbp); mov -40(%rbp),%rax; mov %rax,-56(%rbp); jmp 3f
2:  cmpq $7,-32(%rbp); je 21f; cmpq $31,-32(%rbp); je 21f
    cmpq $32,-32(%rbp); jne 22f
21: movq $7,-48(%rbp); mov -40(%rbp),%rax; mov %rax,-56(%rbp); jmp 3f
22: cmpq $1,-32(%rbp); je 23f; cmpq $4,-32(%rbp); je 23f
    cmpq $5,-32(%rbp); jne 24f
23: movq $1,-48(%rbp); jmp 3f
24: cmpq $2,-32(%rbp); je 25f; cmpq $26,-32(%rbp); je 25f
    cmpq $27,-32(%rbp); jne 26f
25: movq $2,-48(%rbp); jmp 3f
26: cmpq $28,-32(%rbp); je 27f; cmpq $29,-32(%rbp); je 27f
    cmpq $30,-32(%rbp); jne 28f
27: movq $28,-48(%rbp); jmp 3f
28: cmpq $21,-32(%rbp); je 29f; cmpq $22,-32(%rbp); jne 90f
29: movq $21,-48(%rbp); mov -40(%rbp),%rax; mov %rax,-56(%rbp)
3:  mov pos(%rip),%rax; mov %rax,-64(%rbp)
    incq pos(%rip)
    call peekident; test %rdx,%rdx; jz 91f
    mov %rax,-72(%rbp); mov %rdx,-80(%rbp); add %rdx,pos(%rip)
    movq $0,-112(%rbp)
    call peekc; cmp $40,%rax; je tmm_call
    cmp $58,%rax; jne 91f
    mov pos(%rip),%rax
    cmpb $58,1(%rax); jne 91f; cmpb $60,2(%rax); jne 91f
    movq $1,-112(%rbp)
tmm_call:
    mov -72(%rbp),%rdi; mov -80(%rbp),%rsi; call is_drop_method_name
    test %rax,%rax; jz 30f
    cmpq $21,-48(%rbp); jne 301f
    cmpq $3,-56(%rbp); jb die_drop; jmp 30f
301: cmpq $6,-48(%rbp); jne 30f
    mov $79,%rdi; call acceptkw; mov %rax,cg_isconst(%rip)
    mov -56(%rbp),%rdi; call has_drop_impl; test %rax,%rax; jnz die_drop
30: cmpq $21,-48(%rbp); jne 31f
    cmpq $0,-112(%rbp); jne die_trait
    mov -24(%rbp),%rax; mov %rax,tr_recv_idx(%rip)
    mov -72(%rbp),%rax; mov %rax,dyn_mptr(%rip)
    mov -80(%rbp),%rax; mov %rax,dyn_mlen(%rip)
    call fdest_push_clear; call tr_dyn_call; call fdest_pop_restore
    mov $1,%rax; leave; ret
31: mov -48(%rbp),%rdi; mov -56(%rbp),%rsi; mov -72(%rbp),%rdx
    mov -80(%rbp),%rcx; xor %r8,%r8; call tr_find_method
    cmp $-2,%rax; je die_trait; cmp $0,%rax; jl 4f
    lea tr_methods(%rip),%rcx; shl $7,%rax; add %rax,%rcx
    mov %rcx,-96(%rbp)
    mov 48(%rcx),%rax; mov %rax,tr_call_fidx(%rip)
    mov 40(%rcx),%rax; mov %rax,tr_recv_kind(%rip)
    mov 56(%rcx),%rax; mov %rax,tmpl_impl_n(%rip)
    mov 64(%rcx),%rax; mov %rax,tmpl_meth_n(%rip)
    mov -24(%rbp),%rax; mov %rax,tr_recv_idx(%rip)
    lea fns(%rip),%rax; mov tr_call_fidx(%rip),%rcx; imul $384,%rcx
    add %rcx,%rax; cmpq $0,280(%rax); je tmm_concrete
    cmpq $2,tr_recv_kind(%rip); jne tmm_template
    cmpq $11,-32(%rbp); je die_borrow; cmpq $31,-32(%rbp); je die_borrow
    cmpq $4,-32(%rbp); je die_borrow; cmpq $26,-32(%rbp); je die_borrow
    cmpq $29,-32(%rbp); je die_borrow
tmm_template:
    call fdest_push_clear; call tr_template_method_call; call fdest_pop_restore
    mov $1,%rax; leave; ret
tmm_concrete:
    cmpq $0,-112(%rbp); jne die_trait
    call fdest_push_clear; call tr_method_call; call fdest_pop_restore
    mov $1,%rax; leave; ret
4:  cmpq $0,-112(%rbp); jne die_trait
    cmpq $6,-48(%rbp); jne die_trait
    mov -56(%rbp),%rax; call struct_entry
    mov -72(%rbp),%rsi; mov -80(%rbp),%rdx; call find_member
    cmp $0,%rax; jge 91f; jmp die_trait
91: mov -64(%rbp),%rax; mov %rax,pos(%rip)
90: xor %eax,%eax; leave; ret
tr_maybe_assoc: # rdi name ptr rsi len, pos at '::' -> rax 1/0
    push %rbp; mov %rsp,%rbp; sub $128,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    mov %rdi,%rax; mov %rsi,%rdx; call kwid
    cmp $11,%rax; jne 1f; movq $1,-24(%rbp); movq $0,-32(%rbp); jmp 3f
1:  cmp $12,%rax; jne 11f; movq $2,-24(%rbp); movq $0,-32(%rbp); jmp 3f
11: cmp $75,%rax; jne 2f; movq $28,-24(%rbp); movq $0,-32(%rbp); jmp 3f
2:  cmp $43,%rax; jne 21f
    cmpq $0,tr_ctx_kind(%rip); je die_trait
    mov tr_ctx_kind(%rip),%rax; mov %rax,-24(%rbp)
    mov tr_ctx_aux(%rip),%rax; mov %rax,-32(%rbp); jmp 3f
21: mov -8(%rbp),%rax; mov -16(%rbp),%rdx; call find_struct
    cmp $0,%rax; jl 22f; movq $6,-24(%rbp); mov %rax,-32(%rbp); jmp 3f
22: mov -8(%rbp),%rax; mov -16(%rbp),%rdx; call find_enum
    cmp $0,%rax; jl 90f; movq $7,-24(%rbp); mov %rax,-32(%rbp)
3:  mov pos(%rip),%rax; mov %rax,-40(%rbp)
    addq $2,pos(%rip)
    call peekident; test %rdx,%rdx; jz 91f
    mov %rax,-48(%rbp); mov %rdx,-56(%rbp); add %rdx,pos(%rip)
    movq $0,-72(%rbp)
    call peekc; cmp $40,%rax; je tma_call
    cmp $58,%rax; jne 91f
    mov pos(%rip),%rax
    cmpb $58,1(%rax); jne 91f; cmpb $60,2(%rax); jne 91f
    movq $1,-72(%rbp)
tma_call:
    mov -48(%rbp),%rdi; mov -56(%rbp),%rsi; call is_drop_method_name
    test %rax,%rax; jz 30f
    cmpq $6,-24(%rbp); jne 30f
    mov -32(%rbp),%rdi; call has_drop_impl; test %rax,%rax; jnz die_drop
30: mov -24(%rbp),%rdi; mov -32(%rbp),%rsi; mov -48(%rbp),%rdx
    mov -56(%rbp),%rcx; mov $1,%r8; call tr_find_method
    cmp $-2,%rax; je die_trait
    cmp $0,%rax; jge 31f
    cmpq $7,-24(%rbp); je 91f
    jmp die_trait
31: lea tr_methods(%rip),%rcx; shl $7,%rax; add %rax,%rcx
    mov 48(%rcx),%rax; mov %rax,tr_call_fidx(%rip)
    mov 56(%rcx),%rax; mov %rax,tmpl_impl_n(%rip)
    mov 64(%rcx),%rax; mov %rax,tmpl_meth_n(%rip)
    lea fns(%rip),%rax; mov tr_call_fidx(%rip),%rcx; imul $384,%rcx
    add %rcx,%rax; cmpq $0,280(%rax); je tma_concrete
    call fdest_push_clear; call tr_template_assoc_call; call fdest_pop_restore
    mov $1,%rax; leave; ret
tma_concrete:
    cmpq $0,-72(%rbp); jne die_trait
    call fdest_push_clear; call tr_assoc_call; call fdest_pop_restore
    mov $1,%rax; leave; ret
91: mov -40(%rbp),%rax; mov %rax,pos(%rip)
90: xor %eax,%eax; leave; ret
# ---- step29 closures + async ----
# Fat values: fn/Future/Task in %rax=code/control, %rdx=env/state.
# Closure code = generated fn(env,args..); named fn code = trampoline
# shifting args down, env = fn addr; async future code = body poll
# fn, env = heap state; Task code = __pir_task_poll, env = task.
emit_preserve29: # preserve r10/r11 var regs across a runtime/indirect call
    cmpq $4,regcount(%rip); jbe 9f
    lea s_push_r10(%rip),%rsi; call emits
    cmpq $5,regcount(%rip); jbe 1f
    lea s_push_r11(%rip),%rsi; call emits; ret
1:  lea s_sub8_rsp(%rip),%rsi; call emits
9:  ret
emit_restore29:
    cmpq $4,regcount(%rip); jbe 9f
    cmpq $5,regcount(%rip); jbe 1f
    lea s_pop_r11(%rip),%rsi; call emits; jmp 2f
1:  lea s_add8_rsp(%rip),%rsi; call emits
2:  lea s_pop_r10(%rip),%rsi; call emits
9:  ret
# step46: fn sig interned kind23: a0k=n, a0aux=kinds packed base64
# (p0+p1*64+p2*4096+ret*262144), a1k=p0aux, a1aux=p1aux,
# x1=p2aux, x2=retaux. Inputs in sig_in_* globals.
sig_encode: # sig_in_* -> rax aux
    lea sig_in_kinds(%rip),%rax
    mov (%rax),%rcx; mov 8(%rax),%rdx; shl $6,%rdx; add %rdx,%rcx
    mov 16(%rax),%rdx; shl $12,%rdx; add %rdx,%rcx
    mov sig_in_ret(%rip),%rdx; shl $18,%rdx; add %rdx,%rcx
    lea sig_in_auxes(%rip),%rax
    mov 16(%rax),%rdx; mov %rdx,intern_x1(%rip)
    mov sig_in_retaux(%rip),%rdx; mov %rdx,intern_x2(%rip)
    mov $23,%rdi; mov sig_in_n(%rip),%rsi; mov %rcx,%rdx
    mov (%rax),%rcx; mov 8(%rax),%r8; jmp intern_type
sig_pool: # rdi aux -> rax pool entry
    lea typepool(%rip),%rax; dec %rdi; shl $6,%rdi; add %rdi,%rax; ret
sig_n: # rdi aux -> rax n
    call sig_pool; mov 8(%rax),%rax; ret
sig_param: # rdi aux, rsi i -> rax kind
    call sig_pool; mov 16(%rax),%rax
    mov %rsi,%rcx; imul $6,%rcx; shr %cl,%rax; and $63,%rax; ret
sig_paux: # rdi aux, rsi i -> rax aux
    call sig_pool
    cmp $0,%rsi; je 1f; cmp $1,%rsi; je 2f
    mov 40(%rax),%rax; ret
1:  mov 24(%rax),%rax; ret
2:  mov 32(%rax),%rax; ret
sig_ret: # rdi aux -> rax kind
    call sig_pool; mov 16(%rax),%rax; shr $18,%rax; and $63,%rax; ret
sig_retaux: # rdi aux -> rax aux
    call sig_pool; mov 48(%rax),%rax; ret
sig_kind_ok: # rax kind -> rax 1/0 (scalar or reference)
    cmp $1,%rax; je 1f; cmp $2,%rax; je 1f; cmp $28,%rax; je 1f
    cmp $4,%rax; je 1f; cmp $5,%rax; je 1f
    cmp $26,%rax; je 1f; cmp $27,%rax; je 1f
    cmp $29,%rax; je 1f; cmp $30,%rax; je 1f
    cmp $11,%rax; je 1f; cmp $12,%rax; je 1f
    cmp $31,%rax; je 1f; cmp $32,%rax; je 1f
    cmp $51,%rax; je 1f; cmp $52,%rax; je 1f
    xor %eax,%eax; ret
1:  mov $1,%rax; ret
accept_for_lt: # for<'a,..> prefix -> rax 1/0; appends to lt_decl_*
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov pos(%rip),%rax; mov %rax,-8(%rbp)
    mov $42,%rdi; call acceptkw; test %rax,%rax; jz 9f
    mov $60,%rdi; call acceptc; test %rax,%rax; jnz 1f
    mov -8(%rbp),%rax; mov %rax,pos(%rip); xor %eax,%eax; jmp 99f
1:  cmpq $2,lt_decl_count(%rip); jae die_borrow
    mov $39,%rdi; call expectc
    call peekident; test %rdx,%rdx; jz die_borrow
    mov %rax,-16(%rbp); mov %rdx,-24(%rbp)
    xor %rbx,%rbx
2:  cmp lt_decl_count(%rip),%rbx; jae 3f
    lea lt_decl_lens(%rip),%rax; mov (%rax,%rbx,8),%rax
    cmp -24(%rbp),%rax; jne 21f
    lea lt_decl_ptrs(%rip),%rsi; mov (%rsi,%rbx,8),%rsi
    mov -16(%rbp),%rdi; xor %rdx,%rdx
22: cmp -24(%rbp),%rdx; jae die_borrow
    mov (%rdi,%rdx),%al; cmp %al,(%rsi,%rdx); jne 21f
    inc %rdx; jmp 22b
21: inc %rbx; jmp 2b
3:  mov lt_decl_count(%rip),%rcx
    lea lt_decl_ptrs(%rip),%rsi; mov -16(%rbp),%rax; mov %rax,(%rsi,%rcx,8)
    lea lt_decl_lens(%rip),%rsi; mov -24(%rbp),%rax; mov %rax,(%rsi,%rcx,8)
    add %rax,pos(%rip); incq lt_decl_count(%rip)
    mov $44,%rdi; call acceptc; test %rax,%rax; jnz 1b
    mov $62,%rdi; call expectc
    call skip; mov $1,%rax; jmp 99f
9:  xor %eax,%eax
99: pop %rbx; leave; ret
gen_putn: # rdi ptr, rsi len -> append to genbuf
    push %rbx; push %r12
    mov genlen(%rip),%rbx; lea (%rbx,%rsi),%rax
    cmp $2097152,%rax; ja die
    lea genbuf(%rip),%rcx; add %rbx,%rcx; xor %rdx,%rdx
1:  cmp %rsi,%rdx; jae 2f
    mov (%rdi,%rdx),%al; mov %al,(%rcx,%rdx); inc %rdx; jmp 1b
2:  add %rsi,genlen(%rip)
    pop %r12; pop %rbx; ret
gen_puts: # rdi cstr
    xor %rsi,%rsi
1:  cmpb $0,(%rdi,%rsi); je gen_putn; inc %rsi; jmp 1b
gen_putnum: # rdi unsigned
    push %rbx; sub $32,%rsp
    mov %rdi,%rax; lea 32(%rsp),%rbx; mov $10,%rcx
1:  xor %rdx,%rdx; div %rcx; add $48,%dl; dec %rbx; mov %dl,(%rbx)
    test %rax,%rax; jnz 1b
    mov %rbx,%rdi; lea 32(%rsp),%rsi; sub %rbx,%rsi; call gen_putn
    add $32,%rsp; pop %rbx; ret
gen_process: # parse queued synthesized closure fns (may queue more)
    push %rbx
1:  mov genpos(%rip),%rax; cmp genlen(%rip),%rax; jae 9f
    lea genbuf(%rip),%rax; mov %rax,srcbase(%rip)
    add genpos(%rip),%rax; mov %rax,pos(%rip)
    lea genbuf(%rip),%rax; add genlen(%rip),%rax; mov %rax,endp(%rip)
    call skip
    mov pos(%rip),%rax; cmp endp(%rip),%rax; jae 9f
    call parse_fn
    mov pos(%rip),%rax; lea genbuf(%rip),%rcx; sub %rcx,%rax
    cmp genpos(%rip),%rax; jbe die
    mov %rax,genpos(%rip); jmp 1b
9:  pop %rbx; ret
make_gen_name: # rdi id -> rax ptr, rdx len ("__pir_cl_N" in gen_name_buf)
    push %rbx; push %r12
    lea gen_name_buf(%rip),%rbx; lea g_cl_prefix(%rip),%rsi; xor %rcx,%rcx
1:  cmpb $0,(%rsi,%rcx); je 2f
    mov (%rsi,%rcx),%al; mov %al,(%rbx,%rcx); inc %rcx; jmp 1b
2:  mov %rcx,%r12; mov %rdi,%rax; sub $32,%rsp; lea 32(%rsp),%rcx
    mov $10,%r8
3:  xor %rdx,%rdx; div %r8; add $48,%dl; dec %rcx; mov %dl,(%rcx)
    test %rax,%rax; jnz 3b
4:  lea 32(%rsp),%rax; cmp %rax,%rcx; jae 5f
    mov (%rcx),%al; mov %al,(%rbx,%r12); inc %rcx; inc %r12; jmp 4b
5:  add $32,%rsp; mov %rbx,%rax; mov %r12,%rdx
    pop %r12; pop %rbx; ret
name_in_list: # rdi ptr rsi len rdx ptrs rcx lens r8 count -> rax 1/0
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp); mov %r8,-40(%rbp); xor %rbx,%rbx
1:  cmp -40(%rbp),%rbx; jae 9f
    mov -24(%rbp),%rax; mov (%rax,%rbx,8),%rdi
    mov -32(%rbp),%rax; mov (%rax,%rbx,8),%rsi
    mov -8(%rbp),%rdx; mov -16(%rbp),%rcx
    push %rbx; call tr_name_eq; pop %rbx
    test %rax,%rax; jnz 8f; inc %rbx; jmp 1b
8:  mov $1,%rax; jmp 10f
9:  xor %eax,%eax
10: pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx; leave; ret
# cap_scan: rdi body start, rsi body end. Collect scalar enclosing vars
# used in body (by-copy captures); non-scalar use -> die_type. Names
# declared inside (let/for) or closure params are not captures.
cap_scan:
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    push %rbx; push %r12; push %r13; push %r14
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    movq $0,cap_count(%rip); movq $0,decl_count29(%rip)
    mov -8(%rbp),%rbx
cap_p1:
    cmp -16(%rbp),%rbx; jae cap_p2_init
    movzbq (%rbx),%rax
    cmp $34,%rax; je cap_p1_str
    cmp $47,%rax; jne cap_p1_id
    lea 1(%rbx),%rcx; cmp -16(%rbp),%rcx; jae cap_p1_inc
    cmpb $47,1(%rbx); jne cap_p1_id
cap_p1_com:
    cmp -16(%rbp),%rbx; jae cap_p2_init
    cmpb $10,(%rbx); je cap_p1; inc %rbx; jmp cap_p1_com
cap_p1_str:
    inc %rbx
cap_p1_str1:
    cmp -16(%rbp),%rbx; jae cap_p2_init
    movzbq (%rbx),%rax; inc %rbx
    cmp $92,%rax; jne cap_p1_str2; inc %rbx; jmp cap_p1_str1
cap_p1_str2:
    cmp $34,%rax; jne cap_p1_str1; jmp cap_p1
cap_p1_inc:
    inc %rbx; jmp cap_p1
cap_p1_id:
    mov %al,%r8b; call isident; jnc cap_p1_inc
    mov %rbx,%r12
cap_p1_id1:
    cmp -16(%rbp),%rbx; jae cap_p1_id2
    mov (%rbx),%r8b; call isident; jnc cap_p1_id2
    inc %rbx; jmp cap_p1_id1
cap_p1_id2:
    mov %rbx,%r13; sub %r12,%r13
    mov %r12,%rax; mov %r13,%rdx; call kwid
    cmp $2,%rax; je cap_decl; cmp $42,%rax; je cap_decl
    jmp cap_p1
cap_decl:
    call scan_skip
    call scan_ident_at; test %rdx,%rdx; jz cap_p1
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    cmp $9,%rax; jne cap_decl_rec
    add %rdx,%rbx; call scan_skip
    call scan_ident_at; test %rdx,%rdx; jz cap_p1
    mov %rax,%rcx
cap_decl_rec:
    mov %rcx,%r12; mov %rdx,%r13; add %rdx,%rbx
    cmpq $64,decl_count29(%rip); jae cap_p1
    mov %r12,%rdi; mov %r13,%rsi
    lea decl_ptrs29(%rip),%rdx; lea decl_lens29(%rip),%rcx
    mov decl_count29(%rip),%r8; call name_in_list
    test %rax,%rax; jnz cap_p1
    mov decl_count29(%rip),%rcx
    lea decl_ptrs29(%rip),%rax; mov %r12,(%rax,%rcx,8)
    lea decl_lens29(%rip),%rax; mov %r13,(%rax,%rcx,8)
    incq decl_count29(%rip); jmp cap_p1
cap_p2_init:
    mov -8(%rbp),%rbx
cap_p2:
    cmp -16(%rbp),%rbx; jae cap_done
    movzbq (%rbx),%rax
    cmp $34,%rax; je cap_p2_str
    cmp $47,%rax; jne cap_p2_id
    lea 1(%rbx),%rcx; cmp -16(%rbp),%rcx; jae cap_p2_inc
    cmpb $47,1(%rbx); jne cap_p2_id
cap_p2_com:
    cmp -16(%rbp),%rbx; jae cap_done
    cmpb $10,(%rbx); je cap_p2; inc %rbx; jmp cap_p2_com
cap_p2_str:
    inc %rbx
cap_p2_str1:
    cmp -16(%rbp),%rbx; jae cap_done
    movzbq (%rbx),%rax; inc %rbx
    cmp $92,%rax; jne cap_p2_str2; inc %rbx; jmp cap_p2_str1
cap_p2_str2:
    cmp $34,%rax; jne cap_p2_str1; jmp cap_p2
cap_p2_inc:
    inc %rbx; jmp cap_p2
cap_p2_id:
    mov %al,%r8b; call isident; jnc cap_p2_inc
    mov %rbx,%r12
cap_p2_id1:
    cmp -16(%rbp),%rbx; jae cap_p2_id2
    mov (%rbx),%r8b; call isident; jnc cap_p2_id2
    inc %rbx; jmp cap_p2_id1
cap_p2_id2:
    mov %rbx,%r13; sub %r12,%r13
    mov %r12,%rax; mov %r13,%rdx; call kwid
    test %rax,%rax; jnz cap_p2
    # previous non-ws char '.' = field/method (but '..' range is not)
    mov %r12,%rcx
cap_prev:
    cmp -8(%rbp),%rcx; jbe cap_next
    dec %rcx; cmpb $32,(%rcx); je cap_prev
    cmpb $9,(%rcx); je cap_prev; cmpb $10,(%rcx); je cap_prev
    cmpb $13,(%rcx); je cap_prev
    cmpb $46,(%rcx); jne cap_next
    cmp -8(%rbp),%rcx; jbe cap_p2
    cmpb $46,-1(%rcx); jne cap_p2
cap_next:
    mov %rbx,%rcx
cap_next1:
    cmp -16(%rbp),%rcx; jae cap_check
    cmpb $32,(%rcx); je cap_next2; cmpb $9,(%rcx); je cap_next2
    cmpb $10,(%rcx); je cap_next2; cmpb $13,(%rcx); jne cap_next3
cap_next2:
    inc %rcx; jmp cap_next1
cap_next3:
    cmpb $58,(%rcx); jne cap_check
    lea 1(%rcx),%rax; cmp -16(%rbp),%rax; jae cap_p2
    cmpb $58,1(%rcx); jne cap_p2
cap_check:
    mov %r12,%rdi; mov %r13,%rsi
    lea cl_param_ptrs(%rip),%rdx; lea cl_param_lens(%rip),%rcx
    mov cl_nparams(%rip),%r8; call name_in_list
    test %rax,%rax; jnz cap_p2
    mov %r12,%rdi; mov %r13,%rsi
    lea decl_ptrs29(%rip),%rdx; lea decl_lens29(%rip),%rcx
    mov decl_count29(%rip),%r8; call name_in_list
    test %rax,%rax; jnz cap_p2
    mov %r12,%rdi; mov %r13,%rsi
    lea cap_ptrs(%rip),%rdx; lea cap_lens(%rip),%rcx
    mov cap_count(%rip),%r8; call name_in_list
    test %rax,%rax; jnz cap_p2
    mov %r12,%rax; mov %r13,%rdx; call findvaridx
    cmp $0,%rax; jl cap_p2
    mov %rax,%r14; call varentry
    cmpq $2,24(%rax); jbe 1f; cmpq $28,24(%rax); jne die_type
1:  cmpq $32,cap_count(%rip); jae die
    mov cap_count(%rip),%rcx
    lea cap_ptrs(%rip),%rdx; mov %r12,(%rdx,%rcx,8)
    lea cap_lens(%rip),%rdx; mov %r13,(%rdx,%rcx,8)
    lea cap_idxs(%rip),%rdx; mov %r14,(%rdx,%rcx,8)
    mov 24(%rax),%rdx; lea cap_types(%rip),%rax; mov %rdx,(%rax,%rcx,8)
    incq cap_count(%rip); jmp cap_p2
cap_done:
    pop %r14; pop %r13; pop %r12; pop %rbx; leave; ret
# closure literal: |x: i64| -> i64 { body } / || -> i64 { body }
do_closure_literal:
    push %rbp; mov %rsp,%rbp; sub $96,%rsp
    push %rbx; push %r12; push %r13
    movq $1,loop_dirty(%rip); movq $0,cl_nparams(%rip)
    mov $124,%rdi; call expectc
    mov $124,%rdi; call acceptc; test %rax,%rax; jnz cl_ret_parse
cl_param:
    cmpq $3,cl_nparams(%rip); jae die_type
    call peekident; test %rdx,%rdx; jz die
    push %rax; push %rdx; call kwid; test %rax,%rax; jnz die
    pop %rdx; pop %rax
    mov cl_nparams(%rip),%rcx
    lea cl_param_ptrs(%rip),%rsi; mov %rax,(%rsi,%rcx,8)
    lea cl_param_lens(%rip),%rsi; mov %rdx,(%rsi,%rcx,8)
    add %rdx,pos(%rip)
    mov $58,%rdi; call expectc; call parse_scalar_type
    mov cl_nparams(%rip),%rcx
    lea cl_param_types(%rip),%rsi; mov %rax,(%rsi,%rcx,8)
    incq cl_nparams(%rip)
    mov $44,%rdi; call acceptc; test %rax,%rax; jz cl_params_done
    call peekc; cmp $124,%rax; jne cl_param
    incq pos(%rip); jmp cl_ret_parse
cl_params_done:
    mov $124,%rdi; call expectc
cl_ret_parse:
    mov $45,%rdi; call expectc; mov $62,%rdi; call expectc
    call parse_scalar_type; mov %rax,cl_ret(%rip)
    call peekc; cmp $123,%rax; jne die
    mov pos(%rip),%rbx; mov %rbx,-8(%rbp)
    xor %r12,%r12; xor %r13,%r13
cl_scan:
    cmp endp(%rip),%rbx; jae die
    movzbq (%rbx),%rax
    test %r13,%r13; jnz cl_scan_str
    cmp $34,%rax; jne cl_scan_c
    mov $1,%r13; inc %rbx; jmp cl_scan
cl_scan_str:
    cmp $92,%rax; jne cl_scan_str1; add $2,%rbx; jmp cl_scan
cl_scan_str1:
    cmp $34,%rax; jne cl_scan_inc; xor %r13,%r13; jmp cl_scan_inc
cl_scan_c:
    cmp $47,%rax; jne cl_scan_b
    lea 1(%rbx),%rcx; cmp endp(%rip),%rcx; jae cl_scan_inc
    cmpb $47,1(%rbx); jne cl_scan_b
cl_scan_com:
    cmp endp(%rip),%rbx; jae die
    cmpb $10,(%rbx); je cl_scan; inc %rbx; jmp cl_scan_com
cl_scan_b:
    cmp $123,%rax; jne cl_scan_e
    inc %r12; jmp cl_scan_inc
cl_scan_e:
    cmp $125,%rax; jne cl_scan_inc
    dec %r12; inc %rbx; test %r12,%r12; jnz cl_scan
    jmp cl_body_done
cl_scan_inc:
    inc %rbx; jmp cl_scan
cl_body_done:
    mov %rbx,pos(%rip)
    mov -8(%rbp),%rax; inc %rax; mov %rax,-16(%rbp)
    lea -1(%rbx),%rax; mov %rax,-24(%rbp)
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; call cap_scan
    mov genctr(%rip),%rax; mov %rax,-32(%rbp); incq genctr(%rip)
    cmpq $8192,gen_org_count(%rip); jae die
    mov pos(%rip),%rdi; call origin_at
    lea gen_org_tab(%rip),%rcx; mov gen_org_count(%rip),%rdx; shl $4,%rdx; add %rdx,%rcx
    mov genlen(%rip),%rdx; mov %rdx,(%rcx); mov %rax,8(%rcx); incq gen_org_count(%rip)
    lea g_unsafe_fn(%rip),%rdi; call gen_puts
    mov -32(%rbp),%rdi; call gen_putnum
    lea g_env_param(%rip),%rdi; call gen_puts
    xor %rbx,%rbx
cl_gen_param:
    cmp cl_nparams(%rip),%rbx; jae cl_gen_ret
    lea g_comma_sp(%rip),%rdi; call gen_puts
    lea cl_param_ptrs(%rip),%rax; mov (%rax,%rbx,8),%rdi
    lea cl_param_lens(%rip),%rax; mov (%rax,%rbx,8),%rsi; call gen_putn
    lea g_colon_sp(%rip),%rdi; call gen_puts
    lea cl_param_types(%rip),%rax; cmpq $2,(%rax,%rbx,8); je cl_gen_bool
    cmpq $28,(%rax,%rbx,8); je cl_gen_f64
    lea g_i64(%rip),%rdi; jmp cl_gen_ty
cl_gen_bool:
    lea g_bool(%rip),%rdi; jmp cl_gen_ty
cl_gen_f64:
    lea g_f64(%rip),%rdi
cl_gen_ty:
    call gen_puts; inc %rbx; jmp cl_gen_param
cl_gen_ret:
    lea g_arrow(%rip),%rdi; call gen_puts
    cmpq $2,cl_ret(%rip); je cl_gen_rbool
    cmpq $28,cl_ret(%rip); je cl_gen_rf64
    lea g_i64(%rip),%rdi; jmp cl_gen_rty
cl_gen_rbool:
    lea g_bool(%rip),%rdi; jmp cl_gen_rty
cl_gen_rf64:
    lea g_f64(%rip),%rdi
cl_gen_rty:
    call gen_puts
    lea g_open(%rip),%rdi; call gen_puts
    xor %rbx,%rbx
cl_gen_cap:
    cmp cap_count(%rip),%rbx; jae cl_gen_body
    lea g_let(%rip),%rdi; call gen_puts
    lea cap_ptrs(%rip),%rax; mov (%rax,%rbx,8),%rdi
    lea cap_lens(%rip),%rax; mov (%rax,%rbx,8),%rsi; call gen_putn
    lea g_colon_sp(%rip),%rdi; call gen_puts
    lea cap_types(%rip),%rax; cmpq $2,(%rax,%rbx,8); je cl_gen_cbool
    cmpq $28,(%rax,%rbx,8); je cl_gen_cf64
    lea g_i64(%rip),%rdi; jmp cl_gen_cty
cl_gen_cbool:
    lea g_bool(%rip),%rdi; jmp cl_gen_cty
cl_gen_cf64:
    lea g_f64(%rip),%rdi
cl_gen_cty:
    call gen_puts
    lea cap_types(%rip),%rax; cmpq $28,(%rax,%rbx,8); je cl_gen_cbits
    lea g_eq_load(%rip),%rdi; call gen_puts; jmp cl_gen_cnum
cl_gen_cbits:
    lea g_bits_pre(%rip),%rdi; call gen_puts
cl_gen_cnum:
    mov %rbx,%rdi; call gen_putnum
    lea cap_types(%rip),%rax; cmpq $2,(%rax,%rbx,8); je cl_gen_cendb
    cmpq $28,(%rax,%rbx,8); je cl_gen_cendf
    lea g_load_end(%rip),%rdi; jmp cl_gen_cend
cl_gen_cendb:
    lea g_load_end_bool(%rip),%rdi; jmp cl_gen_cend
cl_gen_cendf:
    lea g_bits_end(%rip),%rdi
cl_gen_cend:
    call gen_puts; inc %rbx; jmp cl_gen_cap
cl_gen_body:
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; sub %rdi,%rsi; call gen_putn
    lea g_close(%rip),%rdi; call gen_puts
    # emit creation: snapshot captures into heap env
    cmpq $0,cap_count(%rip); je cl_nocap
    call emit_preserve29
    xor %rbx,%rbx
cl_cap_push:
    cmp cap_count(%rip),%rbx; jae cl_alloc
    lea cap_idxs(%rip),%rax; mov (%rax,%rbx,8),%rax; call varentry
    mov 16(%rax),%rax; call emit_var_load
    lea s_push(%rip),%rsi; call emits
    inc %rbx; jmp cl_cap_push
cl_alloc:
    lea s_movimm(%rip),%rsi; call emits
    mov cap_count(%rip),%rax; imul $8,%rax; call emitnum
    lea s_immend_rdi(%rip),%rsi; call emits
    lea s_call(%rip),%rsi; call emits
    lea l_pir_alloc(%rip),%rsi; call emits
    lea s_nl(%rip),%rsi; call emits
    lea s_mov_rax_rcx2(%rip),%rsi; call emits
    mov cap_count(%rip),%rbx
cl_cap_store:
    test %rbx,%rbx; jz cl_lea
    dec %rbx
    lea s_pop_rdx(%rip),%rsi; call emits
    lea s_mov_rdx_off_rcx(%rip),%rsi; call emits
    mov %rbx,%rax; imul $8,%rax; call emitnum
    lea s_off_rcx_nl(%rip),%rsi; call emits
    jmp cl_cap_store
cl_lea:
    lea s_lea_str(%rip),%rsi; call emits
    mov -32(%rbp),%rdi; call make_gen_name; call emitfnlabel
    lea s_rip_rax(%rip),%rsi; call emits
    lea s_mov_rcx_rdx(%rip),%rsi; call emits
    call emit_restore29
    jmp cl_done
cl_nocap:
    lea s_lea_str(%rip),%rsi; call emits
    mov -32(%rbp),%rdi; call make_gen_name; call emitfnlabel
    lea s_rip_rax(%rip),%rsi; call emits
    lea s_xor_edx(%rip),%rsi; call emits
cl_done:
    mov cl_nparams(%rip),%rax; mov %rax,sig_in_n(%rip)
    xor %rbx,%rbx
1:  cmp $3,%rbx; jae 2f
    lea sig_in_kinds(%rip),%rcx; movq $0,(%rcx,%rbx,8)
    lea sig_in_auxes(%rip),%rcx; movq $0,(%rcx,%rbx,8)
    cmp cl_nparams(%rip),%rbx; jae 11f
    lea cl_param_types(%rip),%rax; mov (%rax,%rbx,8),%rdx
    lea sig_in_kinds(%rip),%rcx; mov %rdx,(%rcx,%rbx,8)
11: inc %rbx; jmp 1b
2:  mov cl_ret(%rip),%rax; mov %rax,sig_in_ret(%rip)
    movq $0,sig_in_retaux(%rip); call sig_encode
    mov %rax,expr_aux(%rip); movq $23,expr_type(%rip)
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    movq $0,expr_pending(%rip); movq $0,hint_kind(%rip)
    movq $-1,last_bare_idx(%rip)
    call clear_const
    pop %r13; pop %r12; pop %rbx; leave; ret
# shared arg loop tail for closure/postfix/async calls is open-coded
# in each (scalar args pushed, then popped into arg regs).
do_closure_call: # name on stack, '(' consumed; var holds fn value
    call fdest_push_clear
    push %rbp; mov %rsp,%rbp; sub $96,%rsp; push %rbx
    movq $1,loop_dirty(%rip)
    mov 16(%rbp),%rax; mov 8(%rbp),%rdx; call findvaridx
    cmp $0,%rax; jl die_unknown
    mov %rax,-8(%rbp); call check_not_moved
    call varentry; cmpq $23,24(%rax); jne die_type
    mov 40(%rax),%rax; mov %rax,-16(%rbp)
    mov %rax,%rdi; call sig_n; mov %rax,-24(%rbp)
    mov -16(%rbp),%rax
    mov %rax,%rdi; call sig_ret; mov %rax,-32(%rbp)
    mov -16(%rbp),%rdi; call sig_retaux; mov %rax,-64(%rbp)
    mov borrow_mode(%rip),%rax; mov %rax,-48(%rbp); movq $1,borrow_mode(%rip)
    call emit_preserve29
    xor %rbx,%rbx
cc_arg:
    mov $41,%rdi; call acceptc; test %rax,%rax; jnz cc_args_done
    cmp -24(%rbp),%rbx; jae die_type
    mov -16(%rbp),%rdi; mov %rbx,%rsi; call sig_param
    mov %rax,hint_kind(%rip)
    mov -16(%rbp),%rdi; mov %rbx,%rsi; push %rbx; call sig_paux; pop %rbx; mov %rax,hint_aux(%rip)
    push %rbx; call parse_expr; pop %rbx
    mov -16(%rbp),%rdi; mov %rbx,%rsi; push %rbx; call sig_param; pop %rbx
    mov %rax,-56(%rbp)
    mov -16(%rbp),%rdi; mov %rbx,%rsi; push %rbx; call sig_paux; pop %rbx; mov %rax,%rsi; mov -56(%rbp),%rdi; push %rbx; call check_expr_typed; pop %rbx
    cmpq $1,-24(%rbp); je cc_direct
    lea s_push(%rip),%rsi; call emits; jmp cc_next
cc_direct: lea s_mov_rax_rsi(%rip),%rsi; call emits
cc_next: inc %rbx; mov $44,%rdi; call acceptc; jmp cc_arg
cc_args_done:
    cmp -24(%rbp),%rbx; jne die_type
    mov -8(%rbp),%rax; call varentry; mov 16(%rax),%rax; mov %rax,-40(%rbp)
    lea s_mov(%rip),%rsi; call emits
    mov -40(%rbp),%rax; call emit_slot_stack
    lea s_comma(%rip),%rsi; call emits
    lea r_rdi(%rip),%rsi; call emits; lea s_nl(%rip),%rsi; call emits
    lea s_mov(%rip),%rsi; call emits
    mov -40(%rbp),%rax; inc %rax; call emit_slot_stack
    lea s_comma_rax(%rip),%rsi; call emits
    cmpq $1,-24(%rbp); je cc_call
    mov -24(%rbp),%rbx
cc_pop:
    test %rbx,%rbx; jz cc_call
    dec %rbx
    lea s_pop_pre(%rip),%rsi; call emits
    lea argregs(%rip),%rsi; lea 1(%rbx),%rcx; mov (%rsi,%rcx,8),%rsi
    call emits; lea s_nl(%rip),%rsi; call emits
    jmp cc_pop
cc_call:
    call emit_xmm_spill; lea s_call_rax(%rip),%rsi; call emits; call emit_xmm_restore
    call emit_restore29
    mov -48(%rbp),%rax; mov %rax,borrow_mode(%rip)
    mov -32(%rbp),%rax; mov %rax,expr_type(%rip); mov -64(%rbp),%rax; mov %rax,expr_aux(%rip)
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    movq $0,expr_pending(%rip); movq $-1,last_bare_idx(%rip)
    call chk_invalidate; call clear_const
    pop %rbx; leave; call fdest_pop_restore; add $16,%rsp; ret
do_postfix_call: # fn value in %rax/%rdx, aux expr_aux, '(' consumed
    call fdest_push_clear
    push %rbp; mov %rsp,%rbp; sub $96,%rsp; push %rbx
    movq $1,loop_dirty(%rip)
    mov expr_aux(%rip),%rax; mov %rax,-8(%rbp)
    mov %rax,%rdi; call sig_n; mov %rax,-16(%rbp)
    mov -8(%rbp),%rax
    mov %rax,%rdi; call sig_ret; mov %rax,-24(%rbp)
    mov -8(%rbp),%rdi; call sig_retaux; mov %rax,-64(%rbp)
    mov borrow_mode(%rip),%rax; mov %rax,-32(%rbp); movq $1,borrow_mode(%rip)
    call emit_preserve29
    lea s_push(%rip),%rsi; call emits
    lea s_push_rdx(%rip),%rsi; call emits
    xor %rbx,%rbx
pc_arg:
    mov $41,%rdi; call acceptc; test %rax,%rax; jnz pc_args_done
    cmp -16(%rbp),%rbx; jae die_type
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call sig_param
    mov %rax,hint_kind(%rip)
    mov -8(%rbp),%rdi; mov %rbx,%rsi; push %rbx; call sig_paux; pop %rbx; mov %rax,hint_aux(%rip)
    push %rbx; call parse_expr; pop %rbx
    mov -8(%rbp),%rdi; mov %rbx,%rsi; push %rbx; call sig_param; pop %rbx
    mov %rax,-56(%rbp)
    mov -8(%rbp),%rdi; mov %rbx,%rsi; push %rbx; call sig_paux; pop %rbx; mov %rax,%rsi; mov -56(%rbp),%rdi; push %rbx; call check_expr_typed; pop %rbx
    lea s_push(%rip),%rsi; call emits
    inc %rbx; mov $44,%rdi; call acceptc; jmp pc_arg
pc_args_done:
    cmp -16(%rbp),%rbx; jne die_type
    mov -16(%rbp),%rbx
pc_pop:
    test %rbx,%rbx; jz pc_call
    dec %rbx
    lea s_pop_pre(%rip),%rsi; call emits
    lea argregs(%rip),%rsi; lea 1(%rbx),%rcx; mov (%rsi,%rcx,8),%rsi
    call emits; lea s_nl(%rip),%rsi; call emits
    jmp pc_pop
pc_call:
    lea s_pop_pre(%rip),%rsi; call emits
    lea r_rdi(%rip),%rsi; call emits; lea s_nl(%rip),%rsi; call emits
    lea s_pop_rax(%rip),%rsi; call emits
    call emit_xmm_spill; lea s_call_rax(%rip),%rsi; call emits; call emit_xmm_restore
    call emit_restore29
    mov -32(%rbp),%rax; mov %rax,borrow_mode(%rip)
    mov -24(%rbp),%rax; mov %rax,expr_type(%rip); mov -64(%rbp),%rax; mov %rax,expr_aux(%rip)
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    movq $0,expr_pending(%rip); movq $-1,last_bare_idx(%rip)
    call chk_invalidate; call clear_const
    pop %rbx; leave; jmp fdest_pop_restore
do_async_call: # name on stack, '(' consumed; lazy Future creation
    call fdest_push_clear
    push %rbp; mov %rsp,%rbp; sub $96,%rsp; push %rbx
    movq $1,loop_dirty(%rip)
    mov 16(%rbp),%rax; mov %rax,-32(%rbp)
    mov 8(%rbp),%rax; mov %rax,-40(%rbp)
    mov -32(%rbp),%rax; mov -40(%rbp),%rdx; call find_fn
    cmp $0,%rax; jl die_unknown
    imul $384,%rax; lea fns(%rip),%rcx; add %rcx,%rax; mov %rax,-8(%rbp)
    mov 24(%rax),%rax; mov %rax,-16(%rbp)
    mov -8(%rbp),%rax; mov 16(%rax),%rax; mov %rax,-24(%rbp)
    mov borrow_mode(%rip),%rax; mov %rax,-48(%rbp); movq $1,borrow_mode(%rip)
    call emit_preserve29
    xor %rbx,%rbx
ac_arg:
    mov $41,%rdi; call acceptc; test %rax,%rax; jnz ac_args_done
    cmp -16(%rbp),%rbx; jae die_type
    mov -8(%rbp),%rax; mov 32(%rax,%rbx,8),%rcx; mov %rcx,hint_kind(%rip)
    movq $0,hint_aux(%rip)
    push %rbx; call parse_expr; pop %rbx
    mov -8(%rbp),%rax; mov 32(%rax,%rbx,8),%rdi; xor %rsi,%rsi
    push %rbx; call check_expr_typed; pop %rbx
    lea s_push(%rip),%rsi; call emits
    inc %rbx; mov $44,%rdi; call acceptc; jmp ac_arg
ac_args_done:
    cmp -16(%rbp),%rbx; jne die_type
    lea s_movimm(%rip),%rsi; call emits
    mov $8512,%rax; call emitnum
    lea s_immend_rdi(%rip),%rsi; call emits
    lea s_call(%rip),%rsi; call emits
    lea l_pir_alloc(%rip),%rsi; call emits
    lea s_nl(%rip),%rsi; call emits
    lea s_mov_rax_rcx2(%rip),%rsi; call emits
    lea s_a_env0(%rip),%rsi; call emits
    mov -16(%rbp),%rbx
ac_store:
    test %rbx,%rbx; jz ac_lea
    dec %rbx
    lea s_pop_rdx(%rip),%rsi; call emits
    lea s_mov_rdx_off_rcx(%rip),%rsi; call emits
    mov %rbx,%rax; imul $8,%rax; add $64,%rax; call emitnum
    lea s_off_rcx_nl(%rip),%rsi; call emits
    jmp ac_store
ac_lea:
    lea s_lea_str(%rip),%rsi; call emits
    mov -32(%rbp),%rax; mov -40(%rbp),%rdx; call emitfnlabel
    lea s_rip_rax(%rip),%rsi; call emits
    lea s_mov_rcx_rdx(%rip),%rsi; call emits
    call emit_restore29
    mov -48(%rbp),%rax; mov %rax,borrow_mode(%rip)
    movq $24,expr_type(%rip)
    mov -24(%rbp),%rax; mov %rax,expr_aux(%rip)
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    movq $0,expr_pending(%rip); movq $-1,last_bare_idx(%rip)
    movq $0,hint_kind(%rip)
    call chk_invalidate; call clear_const
    pop %rbx; leave; call fdest_pop_restore; add $16,%rsp; ret
emit_a_label: # rsi prefix cstr, rdi k -> "<prefix><async_fn_id>_<k>"
    push %rdi; call emits
    mov async_fn_id(%rip),%rax; call emitnum
    lea s_underscore(%rip),%rsi; call emits
    pop %rax; jmp emitnum
emit_a_save_regs: # env in %rcx at runtime
    push %rbx
    lea s_a_save1(%rip),%rsi; call emits
    xor %rbx,%rbx
1:  cmp $16,%rbx; jae 9f
    lea s_a_movsd(%rip),%rsi; call emits
    lea s_a_xmm(%rip),%rsi; call emits
    mov %rbx,%rax; call emitnum
    lea s_a_comma_off(%rip),%rsi; call emits
    mov %rbx,%rax; imul $8,%rax; add $8384,%rax; call emitnum
    lea s_a_off_rcx(%rip),%rsi; call emits
    inc %rbx; jmp 1b
9:  pop %rbx; ret
emit_await_run: # Future/Task pair in %rax/%rdx -> T in %rax (consumes)
    cmpq $0,cur_async(%rip); je die_type
    push %rbx; push %r12; mov expr_aux(%rip),%rbx
    cmpq $0,last_bare_idx(%rip); jl 1f
    mov last_bare_idx(%rip),%rdi; call move_or_copy
1:  # live borrow across await: frame address changes between polls
    xor %r12,%r12
2:  cmp varcount(%rip),%r12; jae 3f
    mov %r12,%rax; call varentry
    cmpq $0,48(%rax); jne die_type
    cmpq $0,56(%rax); jne die_type
    inc %r12; jmp 2b
3:  incq async_await_count(%rip); mov async_await_count(%rip),%r12
    lea s_a_state_rcx(%rip),%rsi; call emits
    lea s_a_child(%rip),%rsi; call emits
    mov %r12,%rax; call emitnum
    lea s_a_child2(%rip),%rsi; call emits
    call emit_a_save_regs
    lea s_a_resume(%rip),%rsi; mov %r12,%rdi; call emit_a_label
    lea s_a_colon_nl(%rip),%rsi; call emits
    lea s_a_state_rcx(%rip),%rsi; call emits
    lea s_a_poll(%rip),%rsi; call emits
    lea s_a_ready(%rip),%rsi; mov %r12,%rdi; call emit_a_label
    lea s_nl(%rip),%rsi; call emits
    lea s_a_pend1(%rip),%rsi; call emits
    lea s_a_spill(%rip),%rsi; mov %r12,%rdi; call emit_a_label
    lea s_a_pend2(%rip),%rsi; call emits
    lea s_a_spilled(%rip),%rsi; mov %r12,%rdi; call emit_a_label
    lea s_a_pend3(%rip),%rsi; call emits
    lea s_a_spill(%rip),%rsi; mov %r12,%rdi; call emit_a_label
    lea s_nl(%rip),%rsi; call emits
    lea s_a_spilled(%rip),%rsi; mov %r12,%rdi; call emit_a_label
    lea s_a_pend4(%rip),%rsi; call emits
    mov ret_label(%rip),%rax; lea s_Lret(%rip),%rsi; call emitlabel
    lea s_nl(%rip),%rsi; call emits
    lea s_a_ready(%rip),%rsi; mov %r12,%rdi; call emit_a_label
    lea s_a_ready1(%rip),%rsi; call emits
    call emit_a_restore_regs2
    mov %rbx,expr_type(%rip); movq $0,expr_aux(%rip)
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    movq $0,expr_pending(%rip); movq $-1,last_bare_idx(%rip)
    movq $0,hint_kind(%rip); movq $1,loop_dirty(%rip)
    call chk_invalidate; call clear_const
    pop %r12; pop %rbx; ret
emit_a_restore_regs2: # env in %rcx, %rax kept: r10/r11/r15 + xmm0-15
    push %rbx
    lea s_a_rest1(%rip),%rsi; call emits
    xor %rbx,%rbx
1:  cmp $16,%rbx; jae 9f
    lea s_a_movsd(%rip),%rsi; call emits
    mov %rbx,%rax; imul $8,%rax; add $8384,%rax; call emitnum
    lea s_a_off_rcx_xmm(%rip),%rsi; call emits
    mov %rbx,%rax; call emitnum
    lea s_nl(%rip),%rsi; call emits
    inc %rbx; jmp 1b
9:  pop %rbx; ret
do_await_prefix: # name on stack; await <expr>
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov 8(%rbp),%rax; add %rax,pos(%rip)
    cmpq $0,cur_async(%rip); je die_type
    movq $0,hint_kind(%rip)
    call parse_unary
    cmpq $24,expr_type(%rip); je 1f
    cmpq $25,expr_type(%rip); jne die_type
1:  call emit_await_run
    leave; add $16,%rsp; ret
do_async_builtin: # rax kwid 66..70, name on stack
    push %rax; call fdest_push_clear; pop %rax
    push %rbp; mov %rsp,%rbp; sub $96,%rsp; push %rbx
    mov %rax,-8(%rbp); movq $1,loop_dirty(%rip)
    mov 8(%rbp),%rax; add %rax,pos(%rip)
    mov $40,%rdi; call expectc
    cmpq $70,-8(%rbp); je bi29_yield
    cmpq $68,-8(%rbp); je bi29_ready
    cmpq $69,-8(%rbp); je bi29_sleep
    # block_on / spawn_task: Future<T> argument, consumed
    mov $41,%rdi; call bare_var_ahead; cmp $0,%rax; jge bi29_bare
    call paren_bare_ahead
bi29_bare: mov %rax,-16(%rbp)
    movq $0,hint_kind(%rip)
    call parse_expr
    cmpq $67,-8(%rbp); je bi29_spawn_chk
    cmpq $24,expr_type(%rip); je bi29_fut_ok
    cmpq $25,expr_type(%rip); jne die_type
    jmp bi29_fut_ok
bi29_spawn_chk:
    cmpq $24,expr_type(%rip); jne die_type
bi29_fut_ok:
    mov expr_aux(%rip),%rax; mov %rax,-24(%rbp)
    mov $41,%rdi; call expectc
    mov -16(%rbp),%rdi; call move_or_copy
    call emit_preserve29
    cmpq $67,-8(%rbp); je bi29_spawn
    cmpq $25,expr_type(%rip); je bi29_block_task
    lea s_mov_rax_rdi(%rip),%rsi; call emits
    lea s_mov_rdx_rsi(%rip),%rsi; call emits
    call emit_xmm_spill
    lea s_call(%rip),%rsi; call emits
    lea l_pir_block_on(%rip),%rsi; call emits
    lea s_nl(%rip),%rsi; call emits
    call emit_xmm_restore
    call emit_restore29
    mov -24(%rbp),%rax; mov %rax,expr_type(%rip); jmp bi29_done
bi29_block_task:
    lea s_mov_rdx_rdi(%rip),%rsi; call emits
    call emit_xmm_spill
    lea s_call(%rip),%rsi; call emits
    lea l_pir_block_task(%rip),%rsi; call emits
    lea s_nl(%rip),%rsi; call emits
    call emit_xmm_restore
    call emit_restore29
    mov -24(%rbp),%rax; mov %rax,expr_type(%rip); jmp bi29_done
bi29_spawn:
    lea s_mov_rax_rdi(%rip),%rsi; call emits
    lea s_mov_rdx_rsi(%rip),%rsi; call emits
    lea s_call(%rip),%rsi; call emits
    lea l_pir_spawn(%rip),%rsi; call emits
    lea s_nl(%rip),%rsi; call emits
    lea s_mov_rax_rdx(%rip),%rsi; call emits
    lea s_lea_str(%rip),%rsi; call emits
    lea l_pir_join(%rip),%rsi; call emits
    lea s_rip_rax(%rip),%rsi; call emits
    call emit_restore29
    movq $25,expr_type(%rip)
    mov -24(%rbp),%rax; mov %rax,expr_aux(%rip); jmp bi29_done2
bi29_ready:
    movq $0,hint_kind(%rip); call parse_expr
    cmpq $2,expr_type(%rip); ja die_type
    cmpq $1,expr_type(%rip); jb die_type
    mov expr_type(%rip),%rax; mov %rax,-24(%rbp)
    mov $41,%rdi; call expectc
    call emit_preserve29
    lea s_a_alloc16(%rip),%rsi; call emits
    lea s_lea_str(%rip),%rsi; call emits
    lea l_pir_ready(%rip),%rsi; call emits
    lea s_rip_rax(%rip),%rsi; call emits
    call emit_restore29
    movq $24,expr_type(%rip)
    mov -24(%rbp),%rax; mov %rax,expr_aux(%rip); jmp bi29_done2
bi29_sleep:
    movq $0,hint_kind(%rip); call parse_expr; call check_i64_expr
    mov $41,%rdi; call expectc
    call emit_preserve29
    lea s_a_sleep_state(%rip),%rsi; call emits
    lea s_lea_str(%rip),%rsi; call emits
    lea l_pir_sleep(%rip),%rsi; call emits
    lea s_rip_rax(%rip),%rsi; call emits
    call emit_restore29
    movq $24,expr_type(%rip); movq $1,expr_aux(%rip); jmp bi29_done2
bi29_yield:
    mov $41,%rdi; call expectc
    call emit_preserve29
    lea s_a_yield_state(%rip),%rsi; call emits
    lea s_lea_str(%rip),%rsi; call emits
    lea l_pir_yield(%rip),%rsi; call emits
    lea s_rip_rax(%rip),%rsi; call emits
    call emit_restore29
    movq $24,expr_type(%rip); movq $1,expr_aux(%rip)
bi29_done2:
    jmp bi29_fin
bi29_done:
    movq $0,expr_aux(%rip)
bi29_fin:
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    movq $0,expr_pending(%rip); movq $-1,last_bare_idx(%rip)
    movq $0,hint_kind(%rip)
    call chk_invalidate; call clear_const
    pop %rbx; leave; call fdest_pop_restore; add $16,%rsp; ret
fn_value: # rdi name ptr, rsi len -> fn fat value (named fn as value)
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    mov %rdi,%rax; mov %rsi,%rdx; call kwid; cmp $10,%rax; je die_type
    mov -8(%rbp),%rax; mov -16(%rbp),%rdx; call find_fn
    cmp $0,%rax; jl die_unknown
    mov %rax,%rbx
    lea fn_async_arr(%rip),%rcx; cmpq $0,(%rcx,%rbx,8); jne die_type
    imul $384,%rax; lea fns(%rip),%rcx; add %rcx,%rax; mov %rax,-24(%rbp)
    cmpq $0,280(%rax); jne die_type
    cmpq $0,272(%rax); jne die_unsafe
    cmpq $3,24(%rax); ja die_type
    mov 16(%rax),%rax; call sig_kind_ok; test %rax,%rax; jz die_type
    xor %rbx,%rbx
1:  mov -24(%rbp),%rax; cmp 24(%rax),%rbx; jae 2f
    mov 32(%rax,%rbx,8),%rax; push %rbx; call sig_kind_ok; pop %rbx
    test %rax,%rax; jz die_type
    inc %rbx; jmp 1b
2:  lea s_lea_str(%rip),%rsi; call emits
    lea l_pir_tramp(%rip),%rsi; call emits
    mov -24(%rbp),%rax; mov 24(%rax),%rax; call emitnum
    lea s_rip_rax(%rip),%rsi; call emits
    lea s_lea_str(%rip),%rsi; call emits
    mov -8(%rbp),%rax; mov -16(%rbp),%rdx; call emitfnlabel
    lea s_rip_rdx(%rip),%rsi; call emits
    mov -24(%rbp),%rax; mov 24(%rax),%rax; mov %rax,sig_in_n(%rip)
    xor %rbx,%rbx
3:  cmp $3,%rbx; jae 4f
    mov -24(%rbp),%rax
    lea sig_in_kinds(%rip),%rcx; movq $0,(%rcx,%rbx,8)
    lea sig_in_auxes(%rip),%rcx; movq $0,(%rcx,%rbx,8)
    cmp 24(%rax),%rbx; jae 31f
    mov 32(%rax,%rbx,8),%rdx
    lea sig_in_kinds(%rip),%rcx; mov %rdx,(%rcx,%rbx,8)
    mov -24(%rbp),%rax; mov 88(%rax,%rbx,8),%rdx
    lea sig_in_auxes(%rip),%rcx; mov %rdx,(%rcx,%rbx,8)
31: inc %rbx; jmp 3b
4:  mov -24(%rbp),%rax; mov 16(%rax),%rax; mov %rax,sig_in_ret(%rip)
    mov -24(%rbp),%rax; mov 80(%rax),%rax; mov %rax,sig_in_retaux(%rip)
    call sig_encode
    mov %rax,expr_aux(%rip); movq $23,expr_type(%rip)
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    movq $0,expr_pending(%rip); movq $-1,last_bare_idx(%rip)
    movq $0,hint_kind(%rip)
    call clear_const
    pop %rbx; leave; ret

# ---- step47 FFI C interop (mirror stage1) ----
ffi_type_ok: # rax kind -> rax 1/0
    cmp $1,%rax; je 8f; cmp $2,%rax; je 8f; cmp $8,%rax; je 8f
    cmp $28,%rax; je 8f; cmp $36,%rax; je 8f; cmp $37,%rax; je 8f
    cmp $4,%rax; je 8f; cmp $5,%rax; je 8f; cmp $11,%rax; je 8f
    cmp $12,%rax; je 8f; cmp $26,%rax; je 8f; cmp $27,%rax; je 8f
    cmp $29,%rax; je 8f; cmp $30,%rax; je 8f
    cmp $38,%rax; jb 9f; cmp $48,%rax; ja 9f
8:  mov $1,%rax; ret
9:  xor %eax,%eax; ret
ffi_name_check: # ffi_name_ptr/len set; die_ffi unless C identifier, non-kw
    mov ffi_name_ptr(%rip),%rax; mov ffi_name_len(%rip),%rdx
    test %rdx,%rdx; jz die_ffi
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    test %rax,%rax; jnz die_ffi
    xor %rcx,%rcx
1:  cmp ffi_name_len(%rip),%rcx; jae 9f
    mov ffi_name_ptr(%rip),%rax; movzbq (%rax,%rcx),%rax
    cmp $95,%rax; je 8f
    cmp $65,%rax; jb 2f; cmp $90,%rax; jbe 8f
    cmp $97,%rax; jb 2f; cmp $122,%rax; jbe 8f
2:  test %rcx,%rcx; jz die_ffi
    cmp $48,%rax; jb die_ffi; cmp $57,%rax; ja die_ffi
8:  inc %rcx; jmp 1b
9:  ret
ffi_extend_rax: # rax kind; emit narrow/bool extension of %rax
    cmp $2,%rax; je 41f; cmp $38,%rax; je 38f; cmp $39,%rax; je 39f
    cmp $40,%rax; je 40f; cmp $41,%rax; je 41f; cmp $42,%rax; je 42f
    cmp $43,%rax; je 43f; cmp $47,%rax; je 43f; ret
38: lea s46s_tr38(%rip),%rsi; jmp emits
39: lea s46s_tr39(%rip),%rsi; jmp emits
40: lea s46s_tr40(%rip),%rsi; jmp emits
41: lea s46s_tr41(%rip),%rsi; jmp emits
42: lea s46s_tr42(%rip),%rsi; jmp emits
43: lea s46s_tr43(%rip),%rsi; jmp emits
ffi_extend_reg: # rax kind, rdi argreg idx; emit in-place extension
    cmp $2,%rax; je 1f; cmp $38,%rax; je 38f; cmp $39,%rax; je 39f
    cmp $40,%rax; je 40f; cmp $41,%rax; je 1f; cmp $42,%rax; je 2f
    cmp $43,%rax; je 43f; cmp $47,%rax; je 43f; ret
1:  lea s_ffi_and1(%rip),%rsi; jmp ffi_ext_reg_go
2:  lea s_ffi_and65535(%rip),%rsi; jmp ffi_ext_reg_go
43: lea s_ffi_sh32(%rip),%rsi; call emits
    lea argregs(%rip),%rcx; mov (%rcx,%rdi,8),%rsi; call emits
    lea s_ffi_shr32(%rip),%rsi; call emits
    lea argregs(%rip),%rcx; mov (%rcx,%rdi,8),%rsi; call emits
    lea s_nl(%rip),%rsi; jmp emits
38: lea s_ffi_sh56(%rip),%rsi; call emits
    lea argregs(%rip),%rcx; mov (%rcx,%rdi,8),%rsi; call emits
    lea s_ffi_sar56(%rip),%rsi; call emits
    lea argregs(%rip),%rcx; mov (%rcx,%rdi,8),%rsi; call emits
    lea s_nl(%rip),%rsi; jmp emits
39: lea s_ffi_sh48(%rip),%rsi; call emits
    lea argregs(%rip),%rcx; mov (%rcx,%rdi,8),%rsi; call emits
    lea s_ffi_sar48(%rip),%rsi; call emits
    lea argregs(%rip),%rcx; mov (%rcx,%rdi,8),%rsi; call emits
    lea s_nl(%rip),%rsi; jmp emits
40: lea s_ffi_sh32(%rip),%rsi; call emits
    lea argregs(%rip),%rcx; mov (%rcx,%rdi,8),%rsi; call emits
    lea s_ffi_sar32(%rip),%rsi; call emits
    lea argregs(%rip),%rcx; mov (%rcx,%rdi,8),%rsi; call emits
    lea s_nl(%rip),%rsi; jmp emits
ffi_ext_reg_go:
    push %rdi; call emits; pop %rdi
    lea argregs(%rip),%rcx; mov (%rcx,%rdi,8),%rsi; call emits
    lea s_nl(%rip),%rsi; jmp emits
ffi_validate_sig: # rdi entry; die_ffi on bad type/words
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rdi,-8(%rbp); movq $0,-16(%rbp); xor %rbx,%rbx
1:  mov -8(%rbp),%rax; cmp 24(%rax),%rbx; jae 2f
    mov 32(%rax,%rbx,8),%rax; push %rbx; call ffi_type_ok; pop %rbx
    test %rax,%rax; jz die_ffi
    incq -16(%rbp)
    mov -8(%rbp),%rax; cmpq $8,32(%rax,%rbx,8); jne 11f; incq -16(%rbp)
11: cmpq $6,-16(%rbp); ja die_ffi
    inc %rbx; jmp 1b
2:  mov -8(%rbp),%rax; mov 16(%rax),%rax; call ffi_type_ok
    test %rax,%rax; jz die_ffi
    pop %rbx; leave; ret
ffi_emit_thunk: # rdi dir 0 import 1 export; ffi_name_* set, fn registered
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx; push %r12
    mov %rdi,-16(%rbp)
    mov ffi_name_ptr(%rip),%rax; mov ffi_name_len(%rip),%rdx; call find_fn
    cmp $0,%rax; jl die_ffi
    imul $384,%rax; lea fns(%rip),%rcx; add %rcx,%rax; mov %rax,-8(%rbp)
    mov %rax,%rdi; call ffi_validate_sig
    cmpq $0,-16(%rbp); jne ffi_th_export
    lea s_align(%rip),%rsi; call emits
    mov ffi_name_ptr(%rip),%rax; mov ffi_name_len(%rip),%rdx
    call emitfnlabel; lea s_colon(%rip),%rsi; call emits
    lea s_ffi_pushall(%rip),%rsi; call emits
    lea s_ffi_sub8(%rip),%rsi; call emits
    movq $0,-24(%rbp); movq $0,-32(%rbp); movq $0,-40(%rbp); xor %rbx,%rbx
ffi_th_imp_loop:
    mov -8(%rbp),%rax; cmp 24(%rax),%rbx; jae ffi_th_imp_call
    mov 32(%rax,%rbx,8),%rax; mov %rax,-48(%rbp)
    cmp $28,%rax; je ffi_th_imp_float; cmp $48,%rax; je ffi_th_imp_float
    cmp $8,%rax; je ffi_th_imp_str
    call ffi_th_imp_int; jmp ffi_th_imp_next
ffi_th_imp_str:
    call ffi_th_imp_int; call ffi_th_imp_int; jmp ffi_th_imp_next
ffi_th_imp_float:
    lea s_ffi_movq(%rip),%rsi; call emits
    mov $5,%rax; sub -24(%rbp),%rax; imul $8,%rax; add $8,%rax; call emitnum
    lea s_ffi_rsp_xmm(%rip),%rsi; call emits
    mov -40(%rbp),%rax; call emitnum; lea s_nl(%rip),%rsi; call emits
    incq -24(%rbp); incq -40(%rbp)
ffi_th_imp_next:
    inc %rbx; jmp ffi_th_imp_loop
ffi_th_imp_int: # one int word: saved internal -> SysV int reg
    lea s_ffi_mov(%rip),%rsi; call emits
    mov $5,%rax; sub -24(%rbp),%rax; imul $8,%rax; add $8,%rax; call emitnum
    lea s_ffi_rsp_comma(%rip),%rsi; call emits
    mov -32(%rbp),%rcx; lea argregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi
    call emits; lea s_nl(%rip),%rsi; call emits
    incq -24(%rbp); incq -32(%rbp); ret
ffi_th_imp_call:
    lea s_ffi_xor_call(%rip),%rsi; call emits
    mov ffi_name_ptr(%rip),%rsi; mov ffi_name_len(%rip),%rdx; call emit
    lea s_nl(%rip),%rsi; call emits
    mov -8(%rbp),%rax; mov 16(%rax),%rax
    cmp $28,%rax; je ffi_th_imp_retf; cmp $48,%rax; je ffi_th_imp_retf
    cmp $8,%rax; je ffi_th_imp_rets
    call ffi_extend_rax; jmp ffi_th_imp_epilog
ffi_th_imp_retf:
    lea s_ffi_ret_xmm(%rip),%rsi; call emits; jmp ffi_th_imp_epilog
ffi_th_imp_rets:
    lea s_ffi_save_rdx(%rip),%rsi; call emits
ffi_th_imp_epilog:
    lea s_ffi_add8_popall(%rip),%rsi; call emits
    mov -8(%rbp),%rax; cmpq $8,16(%rax); jne ffi_th_ret
    lea s_ffi_rest_rdx(%rip),%rsi; call emits
    jmp ffi_th_ret
ffi_th_export:
    lea s_ffi_globl(%rip),%rsi; call emits
    mov ffi_name_ptr(%rip),%rsi; mov ffi_name_len(%rip),%rdx; call emit
    lea s_nl(%rip),%rsi; call emits
    mov ffi_name_ptr(%rip),%rsi; mov ffi_name_len(%rip),%rdx; call emit
    lea s_colon(%rip),%rsi; call emits
    lea s_ffi_pushall(%rip),%rsi; call emits
    lea s_ffi_sub56(%rip),%rsi; call emits
    movq $0,-24(%rbp); movq $0,-32(%rbp); movq $0,-40(%rbp); xor %rbx,%rbx
ffi_th_exp_loop:
    mov -8(%rbp),%rax; cmp 24(%rax),%rbx; jae ffi_th_exp_call
    mov 32(%rax,%rbx,8),%rax; mov %rax,-48(%rbp)
    cmp $28,%rax; je ffi_th_exp_float; cmp $48,%rax; je ffi_th_exp_float
    cmp $8,%rax; je ffi_th_exp_str
    call ffi_th_exp_int
    mov -48(%rbp),%rax; mov -24(%rbp),%rdi; dec %rdi; call ffi_extend_reg
    jmp ffi_th_exp_next
ffi_th_exp_str:
    call ffi_th_exp_int; call ffi_th_exp_int; jmp ffi_th_exp_next
ffi_th_exp_float:
    lea s_ffi_movq(%rip),%rsi; call emits
    mov -40(%rbp),%rax; imul $8,%rax; add $8,%rax; call emitnum
    lea s_ffi_rsp_comma(%rip),%rsi; call emits
    mov -24(%rbp),%rcx; lea argregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi
    call emits; lea s_nl(%rip),%rsi; call emits
    incq -24(%rbp); incq -40(%rbp)
ffi_th_exp_next:
    inc %rbx; jmp ffi_th_exp_loop
ffi_th_exp_int: # one int word: saved SysV int -> internal word reg
    lea s_ffi_mov(%rip),%rsi; call emits
    mov $5,%rax; sub -32(%rbp),%rax; imul $8,%rax; add $56,%rax; call emitnum
    lea s_ffi_rsp_comma(%rip),%rsi; call emits
    mov -24(%rbp),%rcx; lea argregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi
    call emits; lea s_nl(%rip),%rsi; call emits
    incq -24(%rbp); incq -32(%rbp); ret
ffi_th_exp_call:
    lea s_call(%rip),%rsi; call emits
    mov ffi_name_ptr(%rip),%rax; mov ffi_name_len(%rip),%rdx
    call emitfnlabel; lea s_nl(%rip),%rsi; call emits
    mov -8(%rbp),%rax; mov 16(%rax),%rax
    cmp $28,%rax; je ffi_th_exp_retf; cmp $48,%rax; je ffi_th_exp_retf
    cmp $8,%rax; jne ffi_th_exp_epilog
    lea s_ffi_save_rdx(%rip),%rsi; call emits; jmp ffi_th_exp_epilog
ffi_th_exp_retf:
    lea s_ffi_ret_rax_xmm(%rip),%rsi; call emits
ffi_th_exp_epilog:
    lea s_ffi_add56_popall(%rip),%rsi; call emits
    mov -8(%rbp),%rax; cmpq $8,16(%rax); jne ffi_th_ret
    lea s_ffi_rest_rdx(%rip),%rsi; call emits
ffi_th_ret:
    lea s_ffi_ret(%rip),%rsi; call emits
    pop %r12; pop %rbx; leave; ret
parse_extern_decl: # [unsafe] fn name(params) [-> T] ;
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx
    movq $0,fn_inline_mark(%rip); movq $0,gen_nparams(%rip)
    movq $0,fn_sret_size(%rip); movq $0,fn_async_pending(%rip)
    movq $-1,ret_ref_param(%rip); movq $0,lt_decl_count(%rip)
    mov $33,%rdi; call acceptkw
    mov $1,%rdi; call acceptkw; test %rax,%rax; jz die_ffi
    call peekident; test %rdx,%rdx; jz die_ffi
    mov %rax,ffi_name_ptr(%rip); mov %rdx,ffi_name_len(%rip)
    add %rdx,pos(%rip); call ffi_name_check
    mov ffi_name_ptr(%rip),%rax; mov ffi_name_len(%rip),%rdx; call find_fn
    cmp $0,%rax; jge die_ffi
    mov $40,%rdi; call expectc; xor %rbx,%rbx; movq $0,-8(%rbp)
1:  mov $41,%rdi; call acceptc; test %rax,%rax; jnz 3f
    cmp $6,%rbx; jae die_ffi
    call peekc; cmp $46,%rax; je die_ffi
    mov $9,%rdi; call acceptkw; mov %rax,-16(%rbp)
    call peekident; test %rdx,%rdx; jz die_ffi
    lea param_name_ptrs(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea param_name_lens(%rip),%rcx; mov %rdx,(%rcx,%rbx,8)
    add %rdx,pos(%rip)
    mov $58,%rdi; call expectc; push %rbx; call parse_type; pop %rbx
    mov %rax,-24(%rbp); call ffi_type_ok; test %rax,%rax; jz die_ffi
    incq -8(%rbp); cmpq $8,-24(%rbp); jne 11f; incq -8(%rbp)
11: cmpq $6,-8(%rbp); ja die_ffi
    lea param_types(%rip),%rcx; mov -24(%rbp),%rax; mov %rax,(%rcx,%rbx,8)
    lea param_auxs(%rip),%rcx; mov parsed_aux(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    lea param_lt_ids(%rip),%rcx; movq $0,(%rcx,%rbx,8)
    inc %rbx; mov $44,%rdi; call acceptc; jmp 1b
3:  mov %rbx,param_count(%rip)
    movq $1,fn_ret_type(%rip); movq $0,fn_ret_aux(%rip)
    call peekc; cmp $45,%rax; jne 4f
    incq pos(%rip); mov $62,%rdi; call expectc; call parse_type
    mov %rax,fn_ret_type(%rip); mov parsed_aux(%rip),%rax
    mov %rax,fn_ret_aux(%rip)
    mov fn_ret_type(%rip),%rax; call ffi_type_ok; test %rax,%rax; jz die_ffi
4:  mov $59,%rdi; call expectc
    movq $1,fn_unsafe(%rip); movq $0,inline_elig(%rip)
    movq $0,inline_body_ptr(%rip); movq $0,inline_body_len(%rip)
    movq $1,fn_is_decl(%rip)
    mov ffi_name_ptr(%rip),%rax; mov ffi_name_len(%rip),%rdx
    call register_fn
    movq $0,fn_is_decl(%rip)
    mov ffi_name_ptr(%rip),%rax; mov ffi_name_len(%rip),%rdx; call find_fn
    lea ffi_kind_arr(%rip),%rcx; movq $1,(%rcx,%rax,8)
    xor %rdi,%rdi; call ffi_emit_thunk
    pop %rbx; leave; ret
parse_extern:
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov $102,%rdi; call acceptkw; test %rax,%rax; jz die_ffi
    call peekc; cmp $34,%rax; jne die_ffi
    mov pos(%rip),%rax
    cmpb $67,1(%rax); jne die_ffi; cmpb $34,2(%rax); jne die_ffi
    addq $3,pos(%rip)
    call peekc; cmp $123,%rax; jne parse_extern_one
    incq pos(%rip)
1:  call peekc; cmp $125,%rax; je 2f
    test %rax,%rax; jz die_ffi
    call parse_extern_decl; jmp 1b
2:  incq pos(%rip); pop %rbx; leave; ret
parse_extern_one: # decl (;) or export definition ({...})
    mov pos(%rip),%rax; mov %rax,-8(%rbp)
    # scan for first ; or { at paren depth 0
    mov %rax,%rbx; xor %rcx,%rcx
1:  cmp endp(%rip),%rbx; jae die_ffi
    movzbq (%rbx),%rax
    cmp $40,%rax; jne 11f; inc %rcx; jmp 19f
11: cmp $41,%rax; jne 12f; dec %rcx; jmp 19f
12: test %rcx,%rcx; jnz 19f
    cmp $59,%rax; je parse_extern_decl_go
    cmp $123,%rax; je parse_extern_def
19: inc %rbx; jmp 1b
parse_extern_decl_go:
    call parse_extern_decl; pop %rbx; leave; ret
parse_extern_def:
    # validate name first: [unsafe] fn name, no generics
    mov $33,%rdi; call acceptkw
    mov $1,%rdi; call acceptkw; test %rax,%rax; jz die_ffi
    call peekident; test %rdx,%rdx; jz die_ffi
    mov %rax,ffi_name_ptr(%rip); mov %rdx,ffi_name_len(%rip)
    call ffi_name_check
    mov -8(%rbp),%rax; mov %rax,pos(%rip)
    call parse_fn
    mov ffi_name_ptr(%rip),%rax; mov ffi_name_len(%rip),%rdx; call find_fn
    cmp $0,%rax; jl die_ffi
    lea ffi_kind_arr(%rip),%rcx; cmpq $0,(%rcx,%rax,8); jne die_ffi
    movq $2,(%rcx,%rax,8)
    mov $1,%rdi; call ffi_emit_thunk
    pop %rbx; leave; ret
parse_program:
    call init_drop_traits
1:  call peekc; test %rax,%rax; jz 9f
    call peekident; test %rdx,%rdx; jz die
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    cmp $13,%rax; je 2f; cmp $14,%rax; je 2f
    cmp $40,%rax; je 4f; cmp $41,%rax; je 5f
    cmp $32,%rax; je 3f; cmp $102,%rax; je 6f; call parse_fn; jmp 1b
6:  call parse_extern; jmp 1b
4:  call parse_trait; jmp 1b
5:  call parse_impl; jmp 1b
2:  mov %rax,%rdi; call parse_decl; jmp 1b
3:  call parse_fn_decl; jmp 1b
9:  ret
parse_fn_decl: # decl fn name(params) -> type ;
    movq $0,fn_inline_mark(%rip)
    movq $0,param_words(%rip)
    movq $0,gen_nparams(%rip); movq $0,fn_sret_size(%rip); movq $0,hint_kind(%rip)
    movq $0,lt_decl_count(%rip); movq $-1,ret_ref_param(%rip)
    movq $0,s46_lt_edge_count(%rip); movq $0,s46_recv_kind(%rip)
    movq $-2,s46_cur_origin(%rip); movq $0,s46_ret_lt_len(%rip)
    mov $32,%rdi; call acceptkw; test %rax,%rax; jz die
    movq $0,fn_async_pending(%rip)
    mov $62,%rdi; call acceptkw; mov %rax,fn_async_pending(%rip)
    mov $33,%rdi; call acceptkw; mov %rax,fn_unsafe(%rip)
    cmpq $0,fn_async_pending(%rip); jne pfd_fn
    mov $62,%rdi; call acceptkw; mov %rax,fn_async_pending(%rip)
pfd_fn:
    mov $1,%rdi; call acceptkw; test %rax,%rax; jz die
    call peekident; test %rdx,%rdx; jz die
    mov %rax,cur_fn_name_ptr(%rip); mov %rdx,cur_fn_name_len(%rip)
    push %rax; push %rdx; add %rdx,pos(%rip)
    call peekc; cmp $60,%rax; jne 71f
    cmpq $0,fn_async_pending(%rip); jne die_type
    call parse_lt_decl
71: mov $40,%rdi; call expectc; xor %rbx,%rbx
1:  mov $41,%rdi; call acceptc; test %rax,%rax; jnz 3f
    cmp $6,%rbx; jae die
    mov $9,%rdi; call acceptkw
    call peekident; test %rdx,%rdx; jz die; add %rdx,pos(%rip)
    mov $58,%rdi; call expectc; push %rbx; call parse_type; pop %rbx
    cmp $3,%rax; je die_type; cmp $8,%rax; je 31f
    cmp $6,%rax; jb 31f; cmp $10,%rax; jbe die_type
31: cmpq $0,fn_async_pending(%rip); je pfd_pw
    cmp $2,%rax; jbe pfd_pw; cmp $28,%rax; jne die_type
pfd_pw:
    call count_param_word
    lea param_types(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea param_auxs(%rip),%rcx; mov parsed_aux(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    push %rbx; call lt_id_of_parsed; pop %rbx
    lea param_lt_ids(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; mov $44,%rdi; call acceptc; jmp 1b
3:  mov %rbx,param_count(%rip)
    cmpq $0,fn_async_pending(%rip); je pfd_cnt
    cmp $3,%rbx; ja die_type
pfd_cnt:
    movq $1,fn_ret_type(%rip); movq $0,fn_ret_aux(%rip)
    movq $0,parsed_lt_len(%rip)
    call peekc; cmp $45,%rax; jne pfd_where; incq pos(%rip); mov $62,%rdi; call expectc
    call parse_type
    cmp $3,%rax; je die_type
    mov %rax,fn_ret_type(%rip); mov parsed_aux(%rip),%rax; mov %rax,fn_ret_aux(%rip)
pfd_where:
    mov $-1,%rdi; call s46_parse_where
    call resolve_ret_ref
6:  cmpq $0,fn_async_pending(%rip); je pfd_ret
    cmpq $2,fn_ret_type(%rip); jbe pfd_ret; cmpq $28,fn_ret_type(%rip); jne die_type
pfd_ret:
    cmpq $6,fn_ret_type(%rip); jne pfd_sret
    mov cur_fn_name_ptr(%rip),%rax; mov cur_fn_name_len(%rip),%rdx
    call kwid; cmp $10,%rax; je die_type
    mov $6,%rax; mov fn_ret_aux(%rip),%rdi; call type_size
    test %rax,%rax; jnz 64f; mov $1,%rax
64: mov %rax,fn_sret_size(%rip); jmp 62f
pfd_sret:
    cmpq $7,fn_ret_type(%rip); je 61f; cmpq $9,fn_ret_type(%rip); je 61f
    cmpq $10,fn_ret_type(%rip); jne 62f
61: mov fn_ret_type(%rip),%rax; mov fn_ret_aux(%rip),%rdi; call type_size
    cmp $2,%rax; jbe 62f; dec %rax; mov %rax,fn_sret_size(%rip)
62: mov $59,%rdi; call expectc
    movq $0,inline_elig(%rip); movq $0,inline_body_ptr(%rip); movq $0,inline_body_len(%rip)
    movq $1,fn_is_decl(%rip)
    pop %rdx; pop %rax; call register_fn
    cmpq $0,fn_async_pending(%rip); je pfd_done
    mov cur_fn_name_ptr(%rip),%rax; mov cur_fn_name_len(%rip),%rdx
    call find_fn; lea fn_async_arr(%rip),%rcx; movq $1,(%rcx,%rax,8)
pfd_done:
    movq $0,fn_is_decl(%rip); ret
parse_fn:
    mov async_depth(%rip),%rax; cmp $16,%rax; jae die
    imul $24,%rax; lea async_save_tab(%rip),%rcx; add %rcx,%rax
    mov cur_async(%rip),%rcx; mov %rcx,(%rax)
    mov async_await_count(%rip),%rcx; mov %rcx,8(%rax)
    mov async_fn_id(%rip),%rcx; mov %rcx,16(%rax)
    incq async_depth(%rip)
    mov $37,%rdi; call acceptkw; mov %rax,fn_inline_mark(%rip)
    movq $0,fn_async_pending(%rip); movq $0,cur_async(%rip)
    movq $0,param_words(%rip)
    movq $0,lt_decl_count(%rip); movq $-1,ret_ref_param(%rip)
    movq $0,s46_lt_edge_count(%rip); movq $0,s46_recv_kind(%rip)
    movq $-2,s46_cur_origin(%rip); movq $0,s46_ret_lt_len(%rip)
    movq $0,gen_nparams(%rip); movq $0,fn_sret_size(%rip)
    movq $0,cur_sret_size(%rip); movq $0,hint_kind(%rip); movq $0,gp_n(%rip)
    mov $62,%rdi; call acceptkw; mov %rax,fn_async_pending(%rip)
    mov $33,%rdi; call acceptkw; mov %rax,fn_unsafe(%rip)
    cmpq $0,fn_async_pending(%rip); jne pf_fn
    mov $62,%rdi; call acceptkw; mov %rax,fn_async_pending(%rip)
pf_fn:
    cmpq $0,fn_async_pending(%rip); je pf_ok
    cmpq $0,fn_inline_mark(%rip); jne die_type
    cmpq $0,tr_ctx_kind(%rip); jne die_type
pf_ok:
    mov $1,%rdi; call acceptkw; test %rax,%rax; jz die
    call peekident; test %rdx,%rdx; jz die
    mov %rax,cur_fn_name_ptr(%rip); mov %rdx,cur_fn_name_len(%rip)
    push %rax; push %rdx; add %rdx,pos(%rip)
    cmpq $0,tr_ctx_kind(%rip); je 80f
    call peekc; cmp $60,%rax; jne 801f
    mov pos(%rip),%rax; inc %rax
802: movzbq (%rax),%rcx
    cmp $32,%rcx; je 803f; cmp $9,%rcx; je 803f
    cmp $10,%rcx; je 803f; cmp $13,%rcx; jne 804f
803: inc %rax; jmp 802b
804: cmp $39,%rcx; jne die_trait
801: mov 8(%rsp),%rdi; mov (%rsp),%rsi; call tr_mangle
    mov %rax,8(%rsp); mov %rdx,(%rsp)
80: call peekc; cmp $60,%rax; jne 81f
    cmpq $0,fn_async_pending(%rip); jne die_type
    mov pos(%rip),%rax; inc %rax
82: movzbq (%rax),%rcx
    cmp $32,%rcx; je 83f; cmp $9,%rcx; je 83f
    cmp $10,%rcx; je 83f; cmp $13,%rcx; jne 84f
83: inc %rax; jmp 82b
84: cmp $39,%rcx; jne parse_generic_fn
    call parse_lt_decl; test %rax,%rax; jnz 81f
    movq $1,s46_angle_open(%rip); jmp parse_generic_fn
81: pop %rdx; pop %rax; push %rax; push %rdx
    push %rax; push %rdx; lea s_align(%rip),%rsi; call emits; pop %rdx; pop %rax; call emitfnlabel
    lea s_colon(%rip),%rsi; call emits
    incq curfnid(%rip); mov curfnid(%rip),%rax; mov %rax,ret_label(%rip); lea s_Lret(%rip),%rax; mov %rax,ret_prefix(%rip); movq $0,temp_used(%rip)
    mov outpos(%rip),%rax; mov %rax,prolog_pos(%rip)
    mov flushctr(%rip),%rax; mov %rax,prolog_flush(%rip)
    lea s_prolog(%rip),%rsi; call emits
    mov outpos(%rip),%rax; sub prolog_pos(%rip),%rax; mov %rax,prolog_len(%rip)
    movq $0,varcount(%rip); movq $1,nextslot(%rip); movq $0,maxslot(%rip)
    movq $0,regcount(%rip); movq $0,maxregcount(%rip); movq $0,force_frame(%rip); movq $0,borrowed_bitmap(%rip)
    cmpq $0,fn_async_pending(%rip); je pf_noasync
    movq $13,nextslot(%rip); movq $12,maxslot(%rip); movq $1,force_frame(%rip)
    mov curfnid(%rip),%rax; mov %rax,async_fn_id(%rip)
    movq $0,async_await_count(%rip)
pf_noasync:
    movq $0,xmmcount(%rip); movq $0,fdest(%rip); movq $0,fdest_done(%rip); movq $0,fscratch_mask(%rip)
    movq $0,fborrow_count(%rip); movq $0,fborrow_overflow(%rip)
    movq $-1,loop_idx(%rip); movq $0,loop_dirty(%rip); movq $0,while_depth(%rip); movq $0,if_depth(%rip); movq $0,chk_idx(%rip)
    movq $0,loop_id(%rip); movq $0,loop_rotate(%rip); movq $0,loop_defer_base(%rip); movq $0,loop_cont_used(%rip)
    movq $0,block_depth(%rip); movq $0,cfg_depth(%rip); movq $0,pin_count(%rip)
    movq $0,loop_cfg_depth(%rip); movq $0,pm_count(%rip); call clear_expr_targ
    movq $0,inline_budget(%rip); movq $0,cond_positive(%rip); movq $0,cmov_active(%rip)
    movq $0,s46_lb_count(%rip); movq $0,s46_lb_overflow(%rip)
    call fborrow_scan_fn
    mov $40,%rdi; call expectc
    xor %rbx,%rbx
1:  mov $41,%rdi; call acceptc; test %rax,%rax; jnz 3f
    cmp $6,%rbx; jae die
    cmpq $0,tr_ctx_kind(%rip); je 101f; test %rbx,%rbx; jnz 101f
    movq $0,parsed_lt_len(%rip); movq $0,parsed_lt_ptr(%rip)
    call peekc; cmp $38,%rax; jne 102f
    incq pos(%rip)
    mov $39,%rdi; call acceptc; test %rax,%rax; jz 1025f
    call peekident; test %rdx,%rdx; jz die_lifetime
    mov %rax,parsed_lt_ptr(%rip); mov %rdx,parsed_lt_len(%rip)
    add %rdx,pos(%rip)
1025: mov $9,%rdi; call acceptkw; mov %rax,tr_recv_mut(%rip)
    mov $39,%rdi; call acceptc; test %rax,%rax; jz 106f
    call peekident; test %rdx,%rdx; jz die_trait
    cmpq $0,parsed_lt_len(%rip); jne 105f
    mov %rax,parsed_lt_ptr(%rip); mov %rdx,parsed_lt_len(%rip)
105: add %rdx,pos(%rip)
    cmpq $0,tr_recv_mut(%rip); jne 106f
    mov $9,%rdi; call acceptkw; mov %rax,tr_recv_mut(%rip)
106: call peekident; test %rdx,%rdx; jz die_trait
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    cmp $44,%rax; jne die_trait
    lea param_name_ptrs(%rip),%rax; mov %rcx,(%rax)
    lea param_name_lens(%rip),%rax; mov %rdx,(%rax)
    add %rdx,pos(%rip)
    movq $1,tr_ctx_recv(%rip); cmpq $0,tr_recv_mut(%rip); je 103f
    movq $2,tr_ctx_recv(%rip)
103: mov tr_ctx_recv(%rip),%rax; mov %rax,s46_recv_kind(%rip)
    mov tr_ctx_recv(%rip),%rdi; call tr_recv_type; jmp 104f
102: call peekident; test %rdx,%rdx; jz 101f
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    cmp $44,%rax; jne 101f
    mov pos(%rip),%rax; add %rdx,%rax
1021: cmp endp(%rip),%rax; jae 101f; movzbq (%rax),%r8
    cmp $32,%r8; je 1022f; cmp $9,%r8; je 1022f
    cmp $10,%r8; je 1022f; cmp $13,%r8; jne 1023f
1022: inc %rax; jmp 1021b
1023: cmp $44,%r8; je 1024f; cmp $41,%r8; jne 101f
1024: lea param_name_ptrs(%rip),%rax; mov %rcx,(%rax)
    lea param_name_lens(%rip),%rax; mov %rdx,(%rax)
    add %rdx,pos(%rip)
    movq $3,tr_ctx_recv(%rip)
    cmpq $6,tr_ctx_kind(%rip); je die_trait
    cmpq $7,tr_ctx_kind(%rip); je die_trait
    mov tr_ctx_kind(%rip),%rax; mov tr_ctx_aux(%rip),%rcx
    mov %rcx,tr_aux_out(%rip)
104: mov %rax,new_type(%rip)
    mov tr_aux_out(%rip),%rax; mov %rax,new_arrlen(%rip)
    movq $0,new_mut(%rip); movq $1,new_size(%rip)
    mov new_type(%rip),%rax; call count_param_word
    lea param_types(%rip),%rcx; mov new_type(%rip),%rax; mov %rax,(%rcx)
    lea param_auxs(%rip),%rcx; mov new_arrlen(%rip),%rax; mov %rax,(%rcx)
    call lt_id_of_parsed
    lea param_lt_ids(%rip),%rcx; mov %rax,(%rcx)
    lea param_name_ptrs(%rip),%rax; mov (%rax),%rax
    lea param_name_lens(%rip),%rdx; mov (%rdx),%rdx
    push %rbx; call addvar; pop %rbx
    mov lastvar(%rip),%rdi; mov parsed_lt_ptr(%rip),%rsi
    mov parsed_lt_len(%rip),%rdx; call s46_var_lt_set
    inc %rbx; mov $44,%rdi; call acceptc; jmp 1b
101: mov $9,%rdi; call acceptkw; mov %rax,new_mut(%rip)
    call peekident; test %rdx,%rdx; jz die
    lea param_name_ptrs(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea param_name_lens(%rip),%rcx; mov %rdx,(%rcx,%rbx,8)
    push %rbx; push %rax; push %rdx; add %rdx,pos(%rip)
    mov $58,%rdi; call expectc; call parse_type
    cmp $3,%rax; je die_type; cmp $8,%rax; je 31f
    cmp $6,%rax; jne pf_param_chk
    push %rax; mov $6,%rdi; mov parsed_aux(%rip),%rsi; call s46_cat
    test %rax,%rax; pop %rax; jz die_type; jmp 31f
pf_param_chk:
    cmp $6,%rax; jb 31f; cmp $10,%rax; jbe die_type
31: cmpq $0,fn_async_pending(%rip); je pf_pw
    cmp $2,%rax; jbe pf_pw; cmp $28,%rax; jne die_type
pf_pw:
    call count_param_word
    mov %rax,new_type(%rip); mov parsed_aux(%rip),%rax; mov %rax,new_arrlen(%rip)
    movq $1,new_size(%rip); cmpq $8,new_type(%rip); je 321f
    cmpq $21,new_type(%rip); je 321f; cmpq $22,new_type(%rip); je 321f
    cmpq $23,new_type(%rip); je 321f; cmpq $24,new_type(%rip); je 321f
    cmpq $25,new_type(%rip); je 321f
    cmpq $6,new_type(%rip); jne 32f
    mov $6,%rax; mov new_arrlen(%rip),%rdi; call type_size
    mov %rax,new_size(%rip); jmp 32f
321: movq $2,new_size(%rip)
32:
    lea param_types(%rip),%rcx; mov 16(%rsp),%rdx; mov new_type(%rip),%rax; mov %rax,(%rcx,%rdx,8)
    lea param_auxs(%rip),%rcx; mov parsed_aux(%rip),%rax; mov %rax,(%rcx,%rdx,8)
    call lt_id_of_parsed
    lea param_lt_ids(%rip),%rcx; mov 16(%rsp),%rdx; mov %rax,(%rcx,%rdx,8)
    pop %rdx; pop %rax; call addvar; pop %rbx
    mov lastvar(%rip),%rdi; mov parsed_lt_ptr(%rip),%rsi
    mov parsed_lt_len(%rip),%rdx; push %rbx; call s46_var_lt_set; pop %rbx
    inc %rbx; mov $44,%rdi; call acceptc; jmp 1b
3:  cmpq $0,fn_async_pending(%rip); je pf_cnt
    cmp $6,%rbx; ja die_type
pf_cnt:
    # parse return type + spill sret %r10 BEFORE param spill: a scalar
    # param may occupy %r10 (varregs[4]) and would clobber the sret ptr.
    mov %rbx,param_count(%rip)
    pop %rdx; pop %rax; push %rax; push %rdx; push %rbx; jmp 5f
pf_spill:
    # spill params: rcx=param idx, r12=arg word idx (&str takes 2 words:
    # ptr -> base+1 slot, len -> base slot; scalars -> allocated operand)
    cmpq $0,fn_async_pending(%rip); je pf_spill_go
    lea s_a_prolog(%rip),%rsi; call emits
pf_spill_go:
    pop %rbx; xor %rcx,%rcx; xor %r12,%r12
4:  cmp %rbx,%rcx; jae 62f
    lea param_types(%rip),%rax; cmpq $6,(%rax,%rcx,8); je pf_spill_synth
    cmpq $8,(%rax,%rcx,8); je 41f
    cmpq $21,(%rax,%rcx,8); je 41f; cmpq $22,(%rax,%rcx,8); je 41f
    cmpq $23,(%rax,%rcx,8); je 41f; cmpq $24,(%rax,%rcx,8); je 41f
    cmpq $25,(%rax,%rcx,8); je 41f
    push %rcx; push %rbx; push %r12
    mov 16(%rsp),%rax; call varentry; mov 16(%rax),%rax
    cmp $5000,%rax; jb 401f; cmp $5007,%rax; ja 401f
    cmpq $0,fn_async_pending(%rip); jne 403f
    lea s_movq(%rip),%rsi; jmp 402f
403: lea s_a_movsd_sp(%rip),%rsi; jmp 402f
401: lea s_mov(%rip),%rsi
402: call emits
    cmpq $0,fn_async_pending(%rip); jne 404f
    mov (%rsp),%rcx; lea argregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi; call emits
    jmp 405f
404: mov 16(%rsp),%rax; imul $8,%rax; add $64,%rax; call emitnum
    lea s_a_off_rdi_comma(%rip),%rsi; call emits
    mov 16(%rsp),%rax; call varentry; mov 16(%rax),%rax; call emit_var_operand
    lea s_nl(%rip),%rsi; call emits
    pop %r12; pop %rbx; pop %rcx; inc %rcx; inc %r12; jmp 4b
405: lea s_comma(%rip),%rsi; call emits
    mov 16(%rsp),%rax; call varentry; mov 16(%rax),%rax; call emit_var_operand
    lea s_nl(%rip),%rsi; call emits
    pop %r12; pop %rbx; pop %rcx; inc %rcx; inc %r12; jmp 4b
pf_spill_synth: # rcx param, r12 word, rbx count: ptr arg -> copy words
    push %rcx; push %rbx; push %r12
    lea s_mov(%rip),%rsi; call emits
    mov (%rsp),%rcx; lea argregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi; call emits
    lea s46s_comma_rax(%rip),%rsi; call emits
    mov 16(%rsp),%rcx; lea param_auxs(%rip),%rax; mov (%rax,%rcx,8),%rdi
    mov $6,%rax; call type_size; push %rax # size
    xor %rbx,%rbx # j
pf_ss_loop:
    cmp (%rsp),%rbx; jae pf_ss_done
    lea s_mov(%rip),%rsi; call emits
    mov %rbx,%rax; imul $8,%rax; call emitnum
    lea s46s_off_rax_rcx(%rip),%rsi; call emits
    lea s_mov(%rip),%rsi; call emits
    lea s46s_rcx_comma(%rip),%rsi; call emits
    mov 24(%rsp),%rax; call varentry; mov 16(%rax),%rax
    add (%rsp),%rax; dec %rax; sub %rbx,%rax
    push %rbx; call emit_var_operand; pop %rbx
    lea s_nl(%rip),%rsi; call emits
    inc %rbx; jmp pf_ss_loop
pf_ss_done:
    pop %rax; pop %r12; pop %rbx; pop %rcx
    inc %rcx; inc %r12; jmp 4b
41: push %rcx; push %rbx; push %r12
    lea s_mov(%rip),%rsi; call emits
    mov (%rsp),%rcx; lea argregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi; call emits
    lea s_comma(%rip),%rsi; call emits
    mov 16(%rsp),%rax; call varentry; mov 16(%rax),%rax; inc %rax
    call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
    lea s_mov(%rip),%rsi; call emits
    mov (%rsp),%rcx; inc %rcx; lea argregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi; call emits
    lea s_comma(%rip),%rsi; call emits
    mov 16(%rsp),%rax; call varentry; mov 16(%rax),%rax
    call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
    pop %r12; pop %rbx; pop %rcx; inc %rcx; add $2,%r12; jmp 4b
5:  movq $1,fn_ret_type(%rip); movq $0,fn_ret_aux(%rip)
    movq $0,parsed_lt_len(%rip)
    call peekc; cmp $45,%rax; jne pf_where; incq pos(%rip); mov $62,%rdi; call expectc
    call parse_type
    cmp $3,%rax; je die_type
    mov %rax,fn_ret_type(%rip); mov parsed_aux(%rip),%rax; mov %rax,fn_ret_aux(%rip)
pf_where:
    mov $-1,%rdi; call s46_parse_where
    call resolve_ret_ref
6:  cmpq $0,fn_async_pending(%rip); je pf_ret
    cmpq $2,fn_ret_type(%rip); jbe pf_ret; cmpq $28,fn_ret_type(%rip); jne die_type
pf_ret:
    # step46 main: -> i64 | Option<i64> | Result<i64,E>, no params
    cmpq $0,tr_ctx_kind(%rip); jne pf_ret2
    mov cur_fn_name_ptr(%rip),%rax; mov cur_fn_name_len(%rip),%rdx
    call kwid; cmp $10,%rax; jne pf_ret2
    cmpq $0,param_count(%rip); jne die_type
    cmpq $0,fn_async_pending(%rip); jne die_type
    cmpq $1,fn_ret_type(%rip); je pf_ret2
    cmpq $9,fn_ret_type(%rip); je pf_main_opt
    cmpq $10,fn_ret_type(%rip); jne die_type
    mov fn_ret_aux(%rip),%rdi; mov $1,%rsi; call pool_arg
    mov %rdx,%rdi; call type_size
    cmp $1,%rax; jne die_type
pf_main_opt:
    mov fn_ret_aux(%rip),%rdi; xor %rsi,%rsi; call pool_arg
    cmp $1,%rax; jne die_type
pf_ret2:
    mov ret_ref_param(%rip),%rax; mov %rax,cur_ret_ref(%rip)
    mov param_count(%rip),%rax; mov %rax,cur_param_count(%rip)
    movq $0,defer_count(%rip); movq $0,defer_base(%rip)
    cmpq $6,fn_ret_type(%rip); je 63f
    cmpq $7,fn_ret_type(%rip); je 61f; cmpq $9,fn_ret_type(%rip); je 61f
    cmpq $10,fn_ret_type(%rip); jne pf_spill
61: mov fn_ret_type(%rip),%rax; mov fn_ret_aux(%rip),%rdi; call type_size
    cmp $2,%rax; jbe pf_spill; dec %rax; jmp 64f
63: cmpq $0,tr_ctx_kind(%rip); jne 631f
    mov cur_fn_name_ptr(%rip),%rax; mov cur_fn_name_len(%rip),%rdx
    call kwid; cmp $10,%rax; je die_type
631: mov $6,%rax; mov fn_ret_aux(%rip),%rdi; call type_size
    test %rax,%rax; jnz 64f; mov $1,%rax
64: mov %rax,fn_sret_size(%rip); mov %rax,cur_sret_size(%rip)
    mov $1,%rdi; call alloc_temp; mov %rax,cur_sret_slot(%rip)
    lea s_mov_r10_slot(%rip),%rsi; call emits
    mov cur_sret_slot(%rip),%rax; call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
    jmp pf_spill
62: call scan_inline_body
    mov inline_body_ptr(%rip),%rax; mov %rax,lv_body_start(%rip)
    add inline_body_len(%rip),%rax
    mov %rax,fn_body_end(%rip)
    pop %rdx; pop %rax; push %rax; push %rdx; call register_fn
    pop %rdx; pop %rax; call find_fn; mov %rax,s46_cur_fn_idx(%rip)
    mov fn_async_pending(%rip),%rax; mov %rax,cur_async(%rip)
    cmpq $0,fn_async_pending(%rip); je pf_reg
    mov cur_fn_name_ptr(%rip),%rax; mov cur_fn_name_len(%rip),%rdx
    call find_fn; lea fn_async_arr(%rip),%rcx; movq $1,(%rcx,%rax,8)
    imul $384,%rax; lea fns(%rip),%rcx; add %rcx,%rax; movq $0,208(%rax)
pf_reg:
    mov fn_unsafe(%rip),%rax; mov %rax,unsafe_depth(%rip)
    cmpq $0,cur_async(%rip); je pf_body
    lea s_a_jmp(%rip),%rsi; call emits
    lea s_a_disp(%rip),%rsi; xor %rdi,%rdi; call emit_a_label
    lea s_nl(%rip),%rsi; call emits
    lea s_a_init(%rip),%rsi; xor %rdi,%rdi; call emit_a_label
    lea s_a_colon_nl(%rip),%rsi; call emits
pf_body:
    call parse_block
    cmpq $0,s46_cur_origin(%rip); jl pf_origin_done
    cmpq $0,s46_cur_fn_idx(%rip); jl pf_origin_done
    mov s46_cur_fn_idx(%rip),%rax; imul $384,%rax
    lea fns(%rip),%rcx; add %rcx,%rax
    mov s46_cur_origin(%rip),%rcx; mov %rcx,328(%rax)
pf_origin_done:
    cmpq $0,cur_async(%rip); je pf_after_body
    push async_await_count(%rip)
    movq $0,cur_async(%rip); movq $0,fn_async_pending(%rip)
    movq $0,unsafe_depth(%rip)
    call truncate_ret_jmp; test %rax,%rax; jnz pf_a_ret
    lea s_xor_eax(%rip),%rsi; call emits
    lea s_a_mov1_rdx(%rip),%rsi; call emits
pf_a_ret:
    mov curfnid(%rip),%rax; lea s_Lret(%rip),%rsi; call emitlabel; lea s_colon(%rip),%rsi; call emits
    call can_patch; test %rax,%rax; jz pf_a_restore_all
    call emit_restore; jmp pf_a_leave
pf_a_restore_all:
    lea s_restore_all(%rip),%rsi; call emits
    jmp pf_a_dispatch
pf_a_leave:
    lea s_leave_ret(%rip),%rsi; call emits
pf_a_dispatch:
    pop %rbx
    lea s_a_disp(%rip),%rsi; xor %rdi,%rdi; call emit_a_label
    lea s_a_disp_body(%rip),%rsi; call emits
    lea s_a_init(%rip),%rsi; xor %rdi,%rdi; call emit_a_label
    lea s_a_disp2(%rip),%rsi; call emits
    lea s_a_restore(%rip),%rsi; xor %rdi,%rdi; call emit_a_label
    lea s_a_disp3(%rip),%rsi; call emits
    lea s_a_rested(%rip),%rsi; xor %rdi,%rdi; call emit_a_label
    lea s_a_disp4(%rip),%rsi; call emits
    lea s_a_restore(%rip),%rsi; xor %rdi,%rdi; call emit_a_label
    lea s_nl(%rip),%rsi; call emits
    lea s_a_rested(%rip),%rsi; xor %rdi,%rdi; call emit_a_label
    lea s_a_disp5(%rip),%rsi; call emits
    call emit_a_restore_regs2
    lea s_a_disp6(%rip),%rsi; call emits
    xor %r12,%r12
pf_a_cmp:
    cmp %rbx,%r12; jae pf_a_cmp_done
    inc %r12
    lea s_a_cmp(%rip),%rsi; call emits
    mov %r12,%rax; call emitnum
    lea s_a_cmp2(%rip),%rsi; call emits
    lea s_a_resume(%rip),%rsi; mov %r12,%rdi; call emit_a_label
    lea s_nl(%rip),%rsi; call emits
    jmp pf_a_cmp
pf_a_cmp_done:
    lea s_a_trap(%rip),%rsi; call emits
    jmp pf_restore_async
pf_after_body:
    movq $0,cur_async(%rip); movq $0,fn_async_pending(%rip)
    movq $0,unsafe_depth(%rip)
    call truncate_ret_jmp; test %rax,%rax; jnz 61f
    cmpq $0,cur_sret_size(%rip); je 605f; call emit_sret_zero; jmp 61f
605: lea s_xor_eax(%rip),%rsi; call emits
    cmpq $9,fn_ret_type(%rip); je 606f
    cmpq $10,fn_ret_type(%rip); jne 61f
606: lea s_a_mov1_rdx(%rip),%rsi; call emits
61: mov curfnid(%rip),%rax; lea s_Lret(%rip),%rsi; call emitlabel; lea s_colon(%rip),%rsi; call emits
    # step46 main Option/Result exit conversion
    cmpq $0,tr_ctx_kind(%rip); jne pf_noconv
    mov cur_fn_name_ptr(%rip),%rax; mov cur_fn_name_len(%rip),%rdx
    call kwid; cmp $10,%rax; jne pf_noconv
    cmpq $9,fn_ret_type(%rip); je pf_conv
    cmpq $10,fn_ret_type(%rip); jne pf_noconv
    mov fn_ret_aux(%rip),%rdi; mov $1,%rsi; call pool_arg
    cmp $1,%rax; je pf_noconv
pf_conv:
    lea s_mainconv(%rip),%rsi; call emits
pf_noconv:
    call can_patch; test %rax,%rax; jz 7f
    call frame_needed; test %rax,%rax; jnz 6f
    call emit_frameless_epilog; jmp pf_restore_async
6:  call emit_restore; jmp 8f
7:  lea s_restore_all(%rip),%rsi; call emits
8:  lea s_leave_ret(%rip),%rsi; call emits
pf_restore_async:
    decq async_depth(%rip)
    mov async_depth(%rip),%rax; imul $24,%rax
    lea async_save_tab(%rip),%rcx; add %rcx,%rax
    mov (%rax),%rcx; mov %rcx,cur_async(%rip)
    mov 8(%rax),%rcx; mov %rcx,async_await_count(%rip)
    mov 16(%rax),%rcx; mov %rcx,async_fn_id(%rip)
    jmp backpatch_prolog


parse_generic_fn: # name ptr/len on stack, '<' next; template, inlined per call
    movq $0,param_words(%rip)
    movq $-1,ret_ref_param(%rip)
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx
    mov 16(%rbp),%rax; mov 8(%rbp),%rdx; call kwid; cmp $10,%rax; je die
    xor %rdi,%rdi; call parse_gen_params
    mov gp_tmp_n(%rip),%rax; mov %rax,gen_nparams(%rip)
    mov gp_tmp_cmask(%rip),%rax; mov %rax,gen_cmask(%rip)
    xor %rcx,%rcx
pgf_names: cmp $2,%rcx; jae pgf_names_done
    lea gp_tmp_ptrs(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea gen_name_ptrs(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea gp_tmp_lens(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea gen_name_lens(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    inc %rcx; jmp pgf_names
pgf_names_done:
    mov $40,%rdi; call expectc; xor %rbx,%rbx
2:  mov $41,%rdi; call acceptc; test %rax,%rax; jnz 3f
    cmp $6,%rbx; jae die
    mov $9,%rdi; call acceptkw
    call peekident; test %rdx,%rdx; jz die
    lea param_name_ptrs(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea param_name_lens(%rip),%rcx; mov %rdx,(%rcx,%rbx,8)
    add %rdx,pos(%rip)
    mov $58,%rdi; call expectc; push %rbx; call parse_type; pop %rbx
    cmp $3,%rax; je die_type; cmp $8,%rax; je 21f
    cmp $16,%rax; je 21f; cmp $17,%rax; je 21f
    cmp $6,%rax; jne pgf_param_chk
    push %rax; push %rbx; mov $6,%rdi; mov parsed_aux(%rip),%rsi
    call s46_cat; pop %rbx; test %rax,%rax; pop %rax; jz die_type; jmp 21f
pgf_param_chk:
    cmp $6,%rax; jb 21f; cmp $10,%rax; jbe die_type
21: call count_param_word
    lea param_types(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea param_auxs(%rip),%rcx; mov parsed_aux(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    push %rbx; call lt_id_of_parsed; pop %rbx
    lea param_lt_ids(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; mov $44,%rdi; call acceptc; jmp 2b
3:  mov %rbx,param_count(%rip)
    movq $1,fn_ret_type(%rip); movq $0,fn_ret_aux(%rip)
    movq $0,parsed_lt_len(%rip)
    call peekc; cmp $45,%rax; jne pgf_where; incq pos(%rip); mov $62,%rdi; call expectc
    call parse_type
    cmp $3,%rax; je die_type; cmp $4,%rax; je die_type; cmp $5,%rax; je die_type
    cmp $11,%rax; je die_type; cmp $12,%rax; je die_type
    cmp $21,%rax; je die_type; cmp $22,%rax; je die_type
    cmp $26,%rax; je die_type; cmp $27,%rax; je die_type
    cmp $29,%rax; je die_type; cmp $30,%rax; je die_type
    cmp $31,%rax; je die_type; cmp $32,%rax; je die_type
    cmp $34,%rax; je die_type; cmp $35,%rax; je die_type
    mov %rax,fn_ret_type(%rip); mov parsed_aux(%rip),%rax; mov %rax,fn_ret_aux(%rip)
    cmpq $7,fn_ret_type(%rip); je 61f; cmpq $9,fn_ret_type(%rip); je 61f
    cmpq $10,fn_ret_type(%rip); jne pgf_where
61: mov fn_ret_type(%rip),%rax; mov fn_ret_aux(%rip),%rdi; call type_size
    cmp $2,%rax; ja die_type
pgf_where:
    xor %rdi,%rdi; call s46_parse_where
    call resolve_ret_ref
6:  call scan_inline_body
    mov inline_body_ptr(%rip),%rax; add inline_body_len(%rip),%rax; mov %rax,pos(%rip)
    movq $0,fn_sret_size(%rip)
    movq $0,fn_is_decl(%rip)
    mov 16(%rbp),%rax; mov 8(%rbp),%rdx; call register_fn
    mov 16(%rbp),%rax; mov 8(%rbp),%rdx; call find_fn
    mov %rax,-8(%rbp)
    lea gp_tmp_bounds(%rip),%rax; mov %rax,bound_src_bounds(%rip)
    lea gp_tmp_assoc_np(%rip),%rax; mov %rax,bound_src_anp(%rip)
    lea gp_tmp_assoc_nl(%rip),%rax; mov %rax,bound_src_anl(%rip)
    lea gp_tmp_assoc_ek(%rip),%rax; mov %rax,bound_src_aek(%rip)
    lea gp_tmp_assoc_ea(%rip),%rax; mov %rax,bound_src_aea(%rip)
    mov -8(%rbp),%rdi; xor %rsi,%rsi; mov gen_nparams(%rip),%rdx
    call copy_bounds_to_fn
    mov -8(%rbp),%rax; imul $384,%rax; lea fns(%rip),%rcx; add %rcx,%rax
    mov gen_cmask(%rip),%rdx; mov %rdx,376(%rax)
    lea fn_srcbase(%rip),%rax; mov -8(%rbp),%rcx
    mov srcbase(%rip),%rdx; mov %rdx,(%rax,%rcx,8)
    lea fn_endp(%rip),%rax; mov endp(%rip),%rdx; mov %rdx,(%rax,%rcx,8)
    lea fn_origin(%rip),%rax; mov arena_origin(%rip),%rdx
    mov %rdx,(%rax,%rcx,8)
    lea fn_ctx_kind(%rip),%rax; movq $0,(%rax,%rcx,8)
    lea fn_ctx_trait(%rip),%rax; movq $-1,(%rax,%rcx,8)
    movq $0,gp_n(%rip); movq $0,gen_nparams(%rip); movq $0,hint_kind(%rip)
    decq async_depth(%rip)
    mov async_depth(%rip),%rax; imul $24,%rax
    lea async_save_tab(%rip),%rcx; add %rcx,%rax
    mov (%rax),%rcx; mov %rcx,cur_async(%rip)
    mov 8(%rax),%rcx; mov %rcx,async_await_count(%rip)
    mov 16(%rax),%rcx; mov %rcx,async_fn_id(%rip)
    pop %rbx; leave; add $16,%rsp; ret

parse_block:
    incq parse_depth(%rip); cmpq $256,parse_depth(%rip); ja die_depth
    mov $123,%rdi; call expectc
    incq block_depth(%rip)
    push chk_idx(%rip); push chk_limit(%rip); push chk_gen(%rip)
    push assign_gen(%rip); incq assign_gen(%rip)
    push defer_count(%rip)
    push varcount(%rip)
    sub $6144,%rsp
    lea rng_lo(%rip),%rsi; mov %rsp,%rdi; mov $768,%rcx; cld; rep movsq
1:  mov $125,%rdi; call acceptc; test %rax,%rax; jnz 9f
    call peekc; test %rax,%rax; jz die; call parse_stmt; jmp 1b
9:  mov 6152(%rsp),%rdi; call emit_defers
    push %rbx; push %r12
    mov 6168(%rsp),%rbx
pb_poison: cmp defer_count(%rip),%rbx; jae pb_poison_done
    lea defer_kinds(%rip),%rcx; cmpq $0,(%rcx,%rbx,8); je pb_poison_next
    lea defer_vars(%rip),%rcx; mov (%rcx,%rbx,8),%rcx
    lea moved_flags(%rip),%rax; movq $1,(%rax,%rcx,8)
pb_poison_next: inc %rbx; jmp pb_poison
pb_poison_done:
    # step37: holders declared in this block release borrow counts
    mov 6160(%rsp),%rbx
pb_rel: cmp varcount(%rip),%rbx; jae pb_rel_done
    mov %rbx,%rax; call varentry
    mov 40(%rax),%rsi; mov 24(%rax),%rdi; push %rdi; push %rsi
    mov %rdi,%rax; call is_ref_type; pop %rsi; pop %rdi
    test %rax,%rax; jnz pb_rel_go
    call s46_holder; test %rax,%rax; jz pb_rel_next
pb_rel_go:
    mov %rbx,%rax; call release_holder
pb_rel_next: inc %rbx; jmp pb_rel
pb_rel_done: pop %r12; pop %rbx
    mov 6152(%rsp),%rax; mov %rax,defer_count(%rip)
    mov %rsp,%rsi; lea rng_lo(%rip),%rdi; mov $768,%rcx; cld; rep movsq
    add $6144,%rsp
    pop %rax
    pop %rax
    pop %rdx; mov %rdx,assign_gen(%rip)
    decq block_depth(%rip)
    xor %rcx,%rcx
92: cmp $256,%rcx; jae 93f
    lea rng_stamp(%rip),%rax; cmp %rdx,(%rax,%rcx,8); jbe 94f
    lea rng_flags(%rip),%rax; movq $0,(%rax,%rcx,8)
94: inc %rcx; jmp 92b
93: pop %rax; cmp chk_gen(%rip),%rax; je 91f
    movq $0,chk_idx(%rip); add $16,%rsp; decq parse_depth(%rip); ret
91: pop %rax; mov %rax,chk_limit(%rip); pop %rax; mov %rax,chk_idx(%rip); decq parse_depth(%rip); ret

dead_let_scan: # rax name ptr rdx len -> rax 1 if name never occurs pos..fn_body_end
    push %rbx; push %r12; push %r13; push %r14
    mov %rax,%r12; mov %rdx,%r13; mov pos(%rip),%rbx
    mov fn_body_end(%rip),%r14; test %r14,%r14; jnz 1f; mov endp(%rip),%r14
1:  cmp %r14,%rbx; jae 8f
    movzbq (%rbx),%rcx; call idir_isident; test %rax,%rax; jz 7f
    mov %rbx,%rcx
2:  cmp %r14,%rcx; jae 3f
    push %rcx; movzbq (%rcx),%rcx; call idir_isident; pop %rcx
    test %rax,%rax; jz 3f; inc %rcx; jmp 2b
3:  mov %rcx,%rax; sub %rbx,%rax; cmp %r13,%rax; jne 6f
    xor %rdx,%rdx
4:  cmp %r13,%rdx; jae 9f
    mov (%r12,%rdx),%al; cmp %al,(%rbx,%rdx); jne 6f
    inc %rdx; jmp 4b
6:  mov %rcx,%rbx; jmp 1b
7:  inc %rbx; jmp 1b
8:  mov $1,%rax; jmp 10f
9:  xor %eax,%eax
10: pop %r14; pop %r13; pop %r12; pop %rbx; ret
parse_stmt:
    movq $0,hint_kind(%rip)
    call peekident; test %rdx,%rdx; jz 991f
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    cmp $3,%rax; je 992f
    cmp $33,%rax; je 992f
    cmp $71,%rax; je 992f
    cmp $72,%rax; je 992f
991: movq $0,expr_unused(%rip)
992:
    mov $33,%rdi; call acceptkw; test %rax,%rax; jnz do_unsafe_block
    mov $2,%rdi; call acceptkw; test %rax,%rax; jnz do_let
    mov $3,%rdi; call acceptkw; test %rax,%rax; jnz do_return
    mov $4,%rdi; call acceptkw; test %rax,%rax; jnz do_if
    mov $6,%rdi; call acceptkw; test %rax,%rax; jnz do_while
    mov $15,%rdi; call acceptkw; test %rax,%rax; jnz do_match
    mov $34,%rdi; call acceptkw; test %rax,%rax; jnz do_defer
    mov $71,%rdi; call acceptkw; test %rax,%rax; jnz do_break
    mov $72,%rdi; call acceptkw; test %rax,%rax; jnz do_continue
    # *r = expr ;
    mov $42,%rdi; call acceptc; test %rax,%rax; jnz do_deref_assign
    mov pos(%rip),%rax; push %rax
    call peekident; test %rdx,%rdx; jz expr_stmt_pop
    push %rax; push %rdx; add %rdx,pos(%rip); call peekc
    cmp $91,%rax; je do_index_assign
    cmp $46,%rax; je do_field_assign
    cmp $61,%rax; jne expr_stmt_restore
    mov pos(%rip),%rax; cmpb $61,1(%rax); je expr_stmt_restore
    # ident = expr : check mut/type/borrow before expr
    mov 8(%rsp),%rax; mov (%rsp),%rdx; call findvaridx; cmp $0,%rax; jl die_unknown
    mov %rax,cur_assign_idx(%rip); call mark_dirty_idx
    mov cur_assign_idx(%rip),%rax; call rng_mark
    call varentry; push %rax
    cmpq $0,32(%rax); je die_mut
    cmpq $3,24(%rax); je die_type
    mov cur_assign_idx(%rip),%rax; call nll_release
    mov (%rsp),%rax
    cmpq $0,48(%rax); jne die_borrow; cmpq $0,56(%rax); jne die_borrow
    incq pos(%rip); movq $0,borrow_mode(%rip)
    # induction/accumulator fast path: x = x + term (+/- term)*  (i64 only)
    mov (%rsp),%rax; cmpq $1,24(%rax); jne 60f
    push pos(%rip)
    call peekident; test %rdx,%rdx; jz 61f
    cmp 16(%rsp),%rdx; jne 61f
    xor %rcx,%rcx; mov 24(%rsp),%rsi
62: cmp %rdx,%rcx; jae 63f; mov (%rax,%rcx),%dil; cmp %dil,(%rsi,%rcx); jne 61f
    inc %rcx; jmp 62b
63: add %rdx,pos(%rip); call peekc
    cmp $43,%rax; je 64f; cmp $45,%rax; jne 61f
64: add $8,%rsp
    mov cur_assign_idx(%rip),%rax; call check_not_moved # x = x +/- .. reads x
    movq $1,acc_first(%rip)
65: call peekc; push %rax; incq pos(%rip)
    cmp $45,%rax; jne 651f
    mov cur_assign_idx(%rip),%rcx; lea nonneg(%rip),%rsi; movq $0,(%rsi,%rcx,8)
651:
    push outpos(%rip); push flushctr(%rip)
    call parse_mul; call check_i64_expr
    mov expr_lo(%rip),%rax; mov %rax,acc_term_lo(%rip)
    mov expr_hi(%rip),%rax; mov %rax,acc_term_hi(%rip)
    mov expr_flags(%rip),%rax; mov %rax,acc_term_flags(%rip)
    mov cur_assign_idx(%rip),%rcx
    lea rng_lo(%rip),%rax; mov (%rax,%rcx,8),%rsi
    lea rng_hi(%rip),%rax; mov (%rax,%rcx,8),%rdx
    lea rng_flags(%rip),%rax; mov (%rax,%rcx,8),%rcx
    mov 16(%rsp),%rdi; call rng_combine; mov %rax,acc_proven_flag(%rip)
    cmpq $0,acc_proven_flag(%rip); jne 652f
    mov 16(%rsp),%rdi; call acc_proven; mov %rax,acc_proven_flag(%rip)
652: movq $0,acc_first(%rip)
    mov cur_assign_idx(%rip),%rax; call rng_set_var_expr
    pop %rcx; pop %rdx
    cmpq $0,const_valid(%rip); je 66f
    cmp flushctr(%rip),%rcx; jne 66f
    call imm_fits; test %rax,%rax; jz 66f
    mov %rdx,outpos(%rip)
    cmpq $43,(%rsp); je 67f; lea s_subqimm(%rip),%rsi; jmp 68f
67: lea s_addqimm(%rip),%rsi
68: call emits; mov const_val(%rip),%rax; call emit_snum
    lea s_comma(%rip),%rsi; call emits
    mov 8(%rsp),%rax; mov 16(%rax),%rax; call emit_var_operand
    mov acc_proven_flag(%rip),%rax; call emit_jo; jmp 69f
66: cmpq $43,(%rsp); je 661f; lea s_sub_rax_pre(%rip),%rsi; jmp 662f
661: lea s_add_rax_pre(%rip),%rsi
662: call emits; mov 8(%rsp),%rax; mov 16(%rax),%rax; call emit_var_operand
    mov acc_proven_flag(%rip),%rax; call emit_jo
69: pop %rax; call peekc
    cmp $43,%rax; je 65b; cmp $45,%rax; je 65b
    mov (%rsp),%rax; mov 16(%rax),%rax; cmp $6,%rax; ja 691f
    mov %rax,%rcx; mov borrowed_bitmap(%rip),%rdx; bt %rcx,%rdx; jnc 691f
    push %rax; lea s_mov(%rip),%rsi; call emits; pop %rax
    push %rax; call emit_var_operand; lea s_comma_minus(%rip),%rsi; call emits
    pop %rax; add $6,%rax; imul $8,%rax; call emitnum
    lea s_rbp_nl(%rip),%rsi; call emits
691: add $32,%rsp; mov cur_assign_idx(%rip),%rcx
    lea moved_flags(%rip),%rax; movq $0,(%rax,%rcx,8)
    mov cur_assign_idx(%rip),%rax; call chk_kill_idx; mov $59,%rdi; call expectc; ret
61: pop %rax; mov %rax,pos(%rip)
60: mov (%rsp),%rax; mov 24(%rax),%rcx; mov %rcx,hint_kind(%rip)
    mov 40(%rax),%rcx; mov %rcx,hint_aux(%rip)
    mov $59,%rdi; call bare_var_ahead; mov %rax,bare_src(%rip)
    call dj_scan; mov %rax,%rdi; call dj_push
    movq $0,expr_pending(%rip); movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    call clear_expr_targ
    mov $59,%rdi; xor %rsi,%rsi; call check_partial_move
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    mov (%rsp),%rax; cmpq $28,24(%rax); jne 603f
    mov 16(%rax),%rax; cmp $5000,%rax; jb 604f; cmp $5007,%rax; ja 604f
    mov (%rsp),%rax; mov (%rax),%rdi; mov 8(%rax),%rsi; call fassign_safe
    test %rax,%rax; jz 604f
    mov (%rsp),%rax; mov 16(%rax),%rax; sub $4991,%rax; mov %rax,fdest(%rip); jmp 603f
604: call falloc_scratch; cmp $0,%rax; jl 603f
    inc %rax; mov %rax,fdest(%rip)
603: mov cur_assign_idx(%rip),%rdi
    lea var_depth(%rip),%rax; mov (%rax,%rdi,8),%rsi
    mov (%rsp),%rax; mov 24(%rax),%rdx; mov 40(%rax),%rcx
    call s46_dc_begin
    call parse_expr
    call s46_dc_end
    cmpq $0,bare_src(%rip); jl 6031f
    mov (%rsp),%rax; mov 24(%rax),%rdi; mov 40(%rax),%rsi
    lea s46_var_lt_ptr(%rip),%rcx; mov cur_assign_idx(%rip),%rax
    mov (%rcx,%rax,8),%rdx
    lea s46_var_lt_len(%rip),%rcx; mov (%rcx,%rax,8),%rcx
    mov bare_src(%rip),%r8; call s46_check_assign_lt
6031:
    mov cur_assign_idx(%rip),%rcx; lea nonneg(%rip),%rsi; movq $0,(%rsi,%rcx,8)
    cmpq $0,const_valid(%rip); je 601f; cmpq $0,const_val(%rip); jl 601f
    movq $1,(%rsi,%rcx,8)
601: mov cur_assign_idx(%rip),%rax; call rng_set_var_expr
    pop %rax; push %rax; mov 24(%rax),%rdi; mov 40(%rax),%rsi; call check_expr_typed
    call apply_partial_move
    mov (%rsp),%rax; mov 24(%rax),%rax; call is_ref_type
    test %rax,%rax; jz assign_nodangle
    lea var_depth(%rip),%rax; mov cur_assign_idx(%rip),%rcx
    mov (%rax,%rcx,8),%rdi; call check_dangling
assign_nodangle:
    mov bare_src(%rip),%rax; cmp cur_assign_idx(%rip),%rax; je 602f
    mov cur_assign_idx(%rip),%rax; call release_holder
    mov bare_src(%rip),%rdi; call move_or_copy
    mov cur_assign_idx(%rip),%rdi; call emit_drop_var
602: mov cur_assign_idx(%rip),%rcx
    lea moved_flags(%rip),%rax; movq $0,(%rax,%rcx,8)
    lea field_mask(%rip),%rax; movq $0,(%rax,%rcx,8)
    mov (%rsp),%rax; mov 24(%rax),%rax; call is_ref_type
    test %rax,%rax; jz assign_notarget
    mov cur_assign_idx(%rip),%rdi; call set_var_targets_expr
    jmp assign_target_done
assign_notarget:
    mov cur_assign_idx(%rip),%rdi; call clear_var_targets
assign_target_done:
    call dj_pop; lea holder_field(%rip),%rcx; mov cur_assign_idx(%rip),%rdx; mov %rax,(%rcx,%rdx,8)
    mov bare_src(%rip),%rax; cmp $0,%rax; jl assign_dj_done
    cmp cur_assign_idx(%rip),%rax; je assign_dj_done
    lea holder_field(%rip),%rcx; mov (%rcx,%rax,8),%rax; mov %rax,(%rcx,%rdx,8)
assign_dj_done:
    movq $0,fskip_store(%rip)
    pop %rax; push %rax
    cmpq $28,24(%rax); jne 605f; cmpq $0,fdest(%rip); je 605f
    cmpq $0,fdest_done(%rip); je 606f
    mov (%rsp),%rax; mov 16(%rax),%rax; cmp $5000,%rax; jb 607f
    cmp $5007,%rax; ja 607f; sub $4991,%rax; cmp fdest(%rip),%rax; jne 607f
    movq $1,fskip_store(%rip); jmp 606f
607: call emit_fdest_to_rax
606: call fdest_reg; mov %rax,%rdi; call ffree_scratch
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
605: pop %rax; cmpq $0,fskip_store(%rip); jne 608f
    mov 24(%rax),%rcx; push %rcx; mov 40(%rax),%rcx; push %rcx
    mov 16(%rax),%rax; pop %rdi; pop %rcx; call emit_store_typed
608:
    mov cur_assign_idx(%rip),%rdi; mov $1,%rsi; call drop_flag_emit
    add $24,%rsp; mov cur_assign_idx(%rip),%rax; call chk_kill_idx
    mov $59,%rdi; call expectc; ret

do_break: # break/thamo/থামো ; -> defers of exited scopes, jmp .Lend<id>
    cmpq $0,loop_id(%rip); je die_loop
    xor %rdi,%rdi; call cfg_record_exit
    mov loop_defer_base(%rip),%rdi; call emit_defers
    lea s_jmp(%rip),%rsi; call emits
    mov loop_id(%rip),%rax; lea s_Lend(%rip),%rsi; call emitlabel
    lea s_nl(%rip),%rsi; call emits
    mov $59,%rdi; jmp expectc
do_continue: # continue/choluk/চলুক ; -> defers, jmp .Lcont (rotated) / .Lloop
    cmpq $0,loop_id(%rip); je die_loop
    mov $1,%rdi; call cfg_record_exit
    mov loop_defer_base(%rip),%rdi; call emit_defers
    lea s_jmp(%rip),%rsi; call emits
    cmpq $0,loop_rotate(%rip); je 1f
    movq $1,loop_cont_used(%rip)
    mov loop_id(%rip),%rax; lea s_Lcont(%rip),%rsi; call emitlabel; jmp 2f
1:  mov loop_id(%rip),%rax; lea s_Lloop(%rip),%rsi; call emitlabel
2:  lea s_nl(%rip),%rsi; call emits
    mov $59,%rdi; jmp expectc
do_unsafe_block:
    incq unsafe_depth(%rip); call parse_block; decq unsafe_depth(%rip); ret
do_field_assign: # stack: savedpos, ptr, len ; '.' next. Chain a.b.c = expr;
    push %rbp; mov %rsp,%rbp; sub $144,%rsp
    movq $0,-112(%rbp); movq $0,-120(%rbp); movq $-1,-128(%rbp)
    mov 16(%rbp),%rax; mov 8(%rbp),%rdx; call findvaridx; cmp $0,%rax; jl die_unknown
    mov %rax,-80(%rbp); call check_not_moved
    push %rax; call rng_mark; pop %rax; push %rax; call rng_kill_var; pop %rax
    call varentry; mov %rax,-8(%rbp)
    mov 16(%rax),%rcx; mov %rcx,-48(%rbp)
    cmpq $6,24(%rax); je 1f
    cmpq $12,24(%rax); je 2f; cmpq $11,24(%rax); je die_mut
    cmpq $36,24(%rax); je fa_const; cmpq $37,24(%rax); je fa_ptr
    jmp die_type
fa_const:
    cmpq $0,unsafe_depth(%rip); je die_unsafe; jmp die_mut
fa_ptr:
    cmpq $0,unsafe_depth(%rip); je die_unsafe
    mov -8(%rbp),%rax; mov 40(%rax),%rdi; xor %rsi,%rsi; call pool_arg
    cmp $6,%rax; jne die_type; mov %rdx,-128(%rbp)
    movq $1,-40(%rbp); jmp 3f
1:  cmpq $0,32(%rax); je die_mut
    movq $0,-40(%rbp); jmp 3f
2:  movq $1,-40(%rbp)
3:  movq $6,-16(%rbp)
    cmpq $0,-128(%rbp); jl fa_decl_var
    mov -128(%rbp),%rax; mov %rax,-24(%rbp); jmp fa_decl_done
fa_decl_var:
    mov -8(%rbp),%rax; mov 40(%rax),%rax; mov %rax,-24(%rbp)
fa_decl_done:
    movq $0,-32(%rbp)
    mov $6,%rax; mov -24(%rbp),%rdi; call type_size; mov %rax,-56(%rbp)
4:  mov $46,%rdi; call expectc
    cmpq $6,-16(%rbp); jne die_type
    mov $6,%rdi; mov -24(%rbp),%rsi; call s46_cat
    test %rax,%rax; jz fa_ident
    cmp $2,%rax; je die_mut; cmp $3,%rax; je die_mut
    call s46_digit_at; cmp $0,%rax; jl die
    add %rdx,pos(%rip)
    mov -24(%rbp),%rcx; push %rax
    mov %rcx,%rax; call struct_entry
    mov 16(%rax),%rcx; cmp %rcx,(%rsp); jae die_type
    mov -24(%rbp),%rax; call struct_entry
    mov %rax,%rdi; mov (%rsp),%rsi; call member_info
    pop %rax
    cmpq $0,-120(%rbp); jne fa_lane1; mov %rax,-112(%rbp)
fa_lane1: incq -120(%rbp)
    mov member_off(%rip),%rax; add %rax,-32(%rbp)
    mov member_type(%rip),%rax; mov %rax,-16(%rbp)
    mov member_aux(%rip),%rax; mov %rax,-24(%rbp)
    call peekc; cmp $46,%rax; je 4b
    jmp fa_chain2
fa_ident:
    call peekident; test %rdx,%rdx; jz die
    mov %rax,-64(%rbp); mov %rdx,-72(%rbp); add %rdx,pos(%rip)
    mov -24(%rbp),%rax; call struct_entry
    mov -64(%rbp),%rsi; mov -72(%rbp),%rdx; call find_member; cmp $0,%rax; jl die_unknown
    cmpq $0,-120(%rbp); jne fa_chain1; mov %rax,-112(%rbp)
fa_chain1: incq -120(%rbp)
    mov member_off(%rip),%rax; add %rax,-32(%rbp)
    mov member_type(%rip),%rax; mov %rax,-16(%rbp)
    mov member_aux(%rip),%rax; mov %rax,-24(%rbp)
    call peekc; cmp $46,%rax; je 4b
    cmpq $1,-120(%rbp); jbe fa_chain2
    cmpq $0,-128(%rbp); jge fa_chain2
    mov -80(%rbp),%rdi; mov -112(%rbp),%rsi; call check_field_not_moved
fa_chain2:
    cmpq $0,-40(%rbp); jne fa_chain3
    mov -80(%rbp),%rax; call nll_release
    mov -80(%rbp),%rdi; mov -112(%rbp),%rsi; mov $1,%rdx; call dj_conflict
fa_chain3:
    mov $61,%rdi; call expectc
    mov -16(%rbp),%rax; mov %rax,hint_kind(%rip)
    mov -24(%rbp),%rax; mov %rax,hint_aux(%rip)
    # inc/dec peephole: v.f = v.f +/- const -> addq $c,off(%reg); jo
    cmpq $1,-40(%rbp); jne fa_rhs
    cmpq $1,-16(%rbp); jne fa_rhs
    cmpq $1,-48(%rbp); jb fa_rhs; cmpq $6,-48(%rbp); ja fa_rhs
    mov pos(%rip),%rax; mov %rax,-88(%rbp)
    mov $0,%rdi; xor %rsi,%rsi; call rhs_var; test %rax,%rax; jz fa_restore
    mov -48(%rbp),%rcx; imul $100,%rcx; add -32(%rbp),%rcx; add $10000,%rcx
    cmp %rcx,%rax; jne fa_restore
    call peekc; cmp $43,%rax; je fa_op; cmp $45,%rax; jne fa_restore
fa_op: mov %rax,-96(%rbp); incq pos(%rip); call skip; call scan_number
    test %rdx,%rdx; jz fa_restore
    push %rax; call peekc; cmp $59,%rax; pop %rax; jne fa_restore
    cmpq $43,-96(%rbp); je fa_add
    lea s_subqimm(%rip),%rsi; jmp fa_emit
fa_add: lea s_addqimm(%rip),%rsi
fa_emit: push %rax; call emits; pop %rax; call emit_snum
    lea s_comma(%rip),%rsi; call emits
    mov -48(%rbp),%rax; imul $100,%rax; add -32(%rbp),%rax; add $10000,%rax
    call emit_var_operand; xor %eax,%eax; call emit_jo; jmp 7f
fa_restore: mov -88(%rbp),%rax; mov %rax,pos(%rip)
fa_rhs:
    mov $59,%rdi; xor %rsi,%rsi; call check_partial_move
    mov $59,%rdi; call bare_var_ahead; mov %rax,-104(%rbp)
5:  cmpq $0,-40(%rbp); je 5f
    mov -8(%rbp),%rax; mov 16(%rax),%rax; call emit_var_load
    lea s_push(%rip),%rsi; call emits
5:  movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    cmpq $28,-16(%rbp); jne 51f; call fdest_begin_scratch
51: mov -80(%rbp),%rdi
    lea var_depth(%rip),%rax; mov (%rax,%rdi,8),%rsi
    mov $6,%rdx; mov -8(%rbp),%rax; mov 40(%rax),%rcx
    call s46_dc_begin
    call parse_expr
    call s46_dc_end
    cmpq $28,-16(%rbp); jne 52f; call fdest_finish_rax
52:
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; call check_expr_typed
    mov -104(%rbp),%rdi; call move_bare
    call apply_partial_move
    mov -16(%rbp),%rax; call is_ref_type; test %rax,%rax; jz fa_nodangle
    lea var_depth(%rip),%rax; mov -80(%rbp),%rcx
    mov (%rax,%rcx,8),%rdi; call check_dangling
fa_nodangle:
    cmpq $1,-120(%rbp); jne fa_norevive
    cmpq $0,-128(%rbp); jge fa_norevive
    mov -80(%rbp),%rdi; mov -112(%rbp),%rsi; call clear_field_moved
fa_norevive:
    cmpq $6,-16(%rbp); jne fa_store
    mov -24(%rbp),%rdi; call droppable_aux; test %rax,%rax; jz fa_store
    cmpq $0,-40(%rbp); jne fa_drop_ptr
    mov -48(%rbp),%rdi; add -56(%rbp),%rdi; dec %rdi; sub -32(%rbp),%rdi
    mov -24(%rbp),%rsi; call emit_drop_at_slot; jmp fa_store
fa_drop_ptr:
    mov -32(%rbp),%rdi; mov -24(%rbp),%rsi; call emit_drop_at_ptr
fa_store:
    cmpq $0,-40(%rbp); jne 6f
    mov -48(%rbp),%rdi; add -56(%rbp),%rdi; dec %rdi; sub -32(%rbp),%rdi
    mov -16(%rbp),%rsi; mov -24(%rbp),%rdx; call emit_store_typed_word0
    jmp 7f
6:  lea s_pop_rcx(%rip),%rsi; call emits
    mov -32(%rbp),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    call emit_store_typed_ptr
7:  mov $59,%rdi; call expectc
    leave; add $24,%rsp; ret
match_guard_end: # pos at guard expr -> rax ptr at top-level =>
    mov pos(%rip),%rax; xor %rcx,%rcx
1:  cmp endp(%rip),%rax; jae die
    movzbq (%rax),%rdx
    cmp $34,%rdx; je 5f
    cmp $47,%rdx; je 6f
    test %rcx,%rcx; jnz 2f
    cmp $61,%rdx; jne 2f
    lea 1(%rax),%rsi; cmp endp(%rip),%rsi; jae 2f
    cmpb $62,1(%rax); je 9f
2:  cmp $40,%rdx; je 3f; cmp $91,%rdx; je 3f; cmp $123,%rdx; jne 4f
3:  inc %rcx; jmp 8f
4:  cmp $41,%rdx; je 41f; cmp $93,%rdx; je 41f; cmp $125,%rdx; jne 8f
41: dec %rcx; jmp 8f
5:  inc %rax
51: cmp endp(%rip),%rax; jae die
    movzbq (%rax),%rdx; inc %rax
    cmp $92,%rdx; jne 52f; inc %rax; jmp 51b
52: cmp $34,%rdx; jne 51b; jmp 1b
6:  lea 1(%rax),%rsi; cmp endp(%rip),%rsi; jae 8f
    cmpb $47,1(%rax); je 61f; cmpb $42,1(%rax); jne 8f
    add $2,%rax
62: lea 1(%rax),%rsi; cmp endp(%rip),%rsi; jae die
    cmpb $42,(%rax); jne 63f; cmpb $47,1(%rax); jne 63f
    add $2,%rax; jmp 1b
63: inc %rax; jmp 62b
61: cmp endp(%rip),%rax; jae 1b
    cmpb $10,(%rax); je 1b; inc %rax; jmp 61b
8:  inc %rax; jmp 1b
9:  ret
do_match: # scrutinee: var or struct field chain ending enum/Option/Result
    # step46: or-patterns A | B (shared binding) + guard Pat if cond =>
    # (guarded arm not exhaustive, may repeat a tag). Locals -240
    # armmask, -248 nalt, -256 anywild, -264 boff, -272 bln, -280
    # payload, -288 paux, -296 guard ptr (-1 none), -304 iswild.
    push %rbp; mov %rsp,%rbp; sub $352,%rsp; push %rbx
    movq $0,-184(%rbp); movq $0,-192(%rbp); movq $1,-200(%rbp)
    movq $-1,-208(%rbp); movq $0,-216(%rbp); movq $0,-224(%rbp)
    movq $-1,-232(%rbp)
    movq $0,hint_kind(%rip)
    call peekident; test %rdx,%rdx; jz die
    mov %rax,-80(%rbp); mov %rdx,-88(%rbp); add %rdx,pos(%rip)
    mov -80(%rbp),%rax; mov -88(%rbp),%rdx; call findvaridx; cmp $0,%rax; jl die_unknown
    mov %rax,-208(%rbp)
    call check_not_moved
    call varentry; mov %rax,-8(%rbp)
    mov 24(%rax),%rcx; mov %rcx,-16(%rbp); mov 40(%rax),%rcx; mov %rcx,-24(%rbp)
    mov 16(%rax),%rcx; mov %rcx,-120(%rbp)
    movq $0,-128(%rbp); movq $0,-112(%rbp)
    cmpq $11,-16(%rbp); je 101f; cmpq $12,-16(%rbp); je 101f
    cmpq $31,-16(%rbp); je 1011f; cmpq $32,-16(%rbp); jne 102f
1011: movq $1,-112(%rbp); movq $7,-16(%rbp); jmp 102f
101: movq $1,-112(%rbp); movq $6,-16(%rbp)
102: call peekc; cmp $46,%rax; jne 103f
    cmpq $6,-16(%rbp); jne die_type
    incq pos(%rip)
    call peekident; test %rdx,%rdx; jz die
    mov %rax,-80(%rbp); mov %rdx,-88(%rbp); add %rdx,pos(%rip)
    mov -24(%rbp),%rax; call struct_entry
    mov -80(%rbp),%rsi; mov -88(%rbp),%rdx; call find_member; cmp $0,%rax; jl die_unknown
    cmpq $0,-224(%rbp); jne 1021f; mov %rax,-216(%rbp)
1021: incq -224(%rbp)
    mov member_off(%rip),%rax; add %rax,-128(%rbp)
    mov member_type(%rip),%rax; mov %rax,-16(%rbp)
    mov member_aux(%rip),%rax; mov %rax,-24(%rbp)
    jmp 102b
103: cmpq $7,-16(%rbp); je 106f; cmpq $9,-16(%rbp); je 106f; cmpq $10,-16(%rbp); jne die_type
106: cmpq $0,-224(%rbp); je 107f
    # field scrutinee: partial move of top field (enum/Option/Result)
    mov -208(%rbp),%rdi; mov -216(%rbp),%rsi; call check_field_not_moved
    mov -208(%rbp),%rdi; mov -216(%rbp),%rsi; call mark_field_moved
    jmp 1f
107: cmpq $0,-112(%rbp); jne 1f
    mov -208(%rbp),%rdi; call check_whole_not_partial
    mov -16(%rbp),%rcx; mov %rcx,expr_type(%rip)
    movq $-1,expr_target(%rip); movq $0,expr_pending(%rip)
    call clear_expr_targ
    mov -208(%rbp),%rdi; call move_or_copy
1:  mov -16(%rbp),%rax; mov -24(%rbp),%rdi; call type_size; mov %rax,-136(%rbp)
    cmpq $0,-112(%rbp); jne 104f
    mov -8(%rbp),%rax; mov 24(%rax),%rax; mov -8(%rbp),%rcx; mov 40(%rcx),%rdi
    call type_size; mov %rax,-144(%rbp); jmp 105f
104: mov -8(%rbp),%rax; mov 16(%rax),%rax; call emit_var_load
    mov $1,%rdi; call alloc_temp; mov %rax,-120(%rbp)
    lea s_movstore2(%rip),%rsi; call emits
    mov -120(%rbp),%rax; call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
105: cmpq $7,-16(%rbp); jne 11f
    mov -24(%rbp),%rax; call enum_entry; mov 16(%rax),%rax; mov %rax,-32(%rbp); jmp 12f
11: movq $2,-32(%rbp)
12: incq labelctr(%rip); mov labelctr(%rip),%rax; mov %rax,-40(%rbp)
    movq $0,-48(%rbp); movq $0,-56(%rbp)
    call cfg_acquire; mov %rax,-184(%rbp)
    mov varcount(%rip),%rax; mov %rax,-192(%rbp)
    mov -184(%rbp),%rdi; mov -192(%rbp),%rsi; call cfg_snapshot
    mov $123,%rdi; call expectc
2:  mov $125,%rdi; call acceptc; test %rax,%rax; jnz 90f
    movq $0,-240(%rbp); movq $0,-248(%rbp); movq $0,-256(%rbp)
    movq $0,-264(%rbp); movq $0,-272(%rbp); movq $0,-280(%rbp)
    movq $0,-288(%rbp); movq $-1,-296(%rbp)
    incq labelctr(%rip); mov labelctr(%rip),%rax; mov %rax,-96(%rbp)
m46_alt:
    movq $0,-304(%rbp)
    call peekident; test %rdx,%rdx; jz die
    cmp $1,%rdx; jne 3f; cmpb $95,(%rax); jne 3f
    add %rdx,pos(%rip); movq $1,-256(%rbp); movq $1,-304(%rbp); movq $-1,-64(%rbp)
    movq $0,-72(%rbp); movq $0,-104(%rbp); jmp 6f
3:  mov %rax,-80(%rbp); mov %rdx,-88(%rbp); call kwid
    cmpq $9,-16(%rbp); je 31f; cmpq $10,-16(%rbp); je 32f
    mov -80(%rbp),%rcx; mov -88(%rbp),%rdx; lea (%rcx,%rdx),%rax
35: cmpb $32,(%rax); je 36f; cmpb $9,(%rax); je 36f; cmpb $10,(%rax); jne 37f
36: inc %rax; jmp 35b
37: cmpb $58,(%rax); jne 33f
    mov -80(%rbp),%rax; mov -88(%rbp),%rdx; call find_enum
    cmp -24(%rbp),%rax; je 371f
    mov %rax,-152(%rbp); mov -24(%rbp),%rax; call enum_entry
    mov 288(%rax),%rax; cmp -152(%rbp),%rax; jne die_type
371: mov -88(%rbp),%rax; add %rax,pos(%rip)
    call peekc; incq pos(%rip); mov $58,%rdi; call expectc
    call peekident; test %rdx,%rdx; jz die
    mov %rax,-80(%rbp); mov %rdx,-88(%rbp)
33: mov -88(%rbp),%rax; add %rax,pos(%rip)
    mov -24(%rbp),%rax; call enum_entry
    mov -80(%rbp),%rsi; mov -88(%rbp),%rdx; call find_member
    cmp $0,%rax; jl die_unknown; mov %rax,-64(%rbp)
    mov member_type(%rip),%rax; mov %rax,-72(%rbp)
    mov member_aux(%rip),%rax; mov %rax,-104(%rbp); jmp 4f
31: cmp $18,%rax; je 311f; cmp $19,%rax; jne die_type
    movq $1,-64(%rbp); movq $0,-72(%rbp); movq $0,-104(%rbp); jmp 34f
311: movq $0,-64(%rbp)
    mov -24(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-72(%rbp); mov %rdx,-104(%rbp); jmp 34f
32: cmp $21,%rax; je 321f; cmp $22,%rax; jne die_type
    movq $1,-64(%rbp)
    mov -24(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rax,-72(%rbp); mov %rdx,-104(%rbp); jmp 34f
321: movq $0,-64(%rbp)
    mov -24(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-72(%rbp); mov %rdx,-104(%rbp)
34: mov -88(%rbp),%rax; add %rax,pos(%rip)
    cmpq $0,-72(%rbp); jne 4f; movq $1,-72(%rbp); movq $0,-104(%rbp)
4:  mov $1,%rax; mov -64(%rbp),%rcx; shl %cl,%rax
    test -240(%rbp),%rax; jnz die_type; or %rax,-240(%rbp)
6:  movq $0,-80(%rbp); movq $0,-88(%rbp); movq $-1,-168(%rbp)
    mov $40,%rdi; call acceptc; test %rax,%rax; jz 61f
    cmpq $0,-72(%rbp); je die_type
    cmpq $13,-72(%rbp); je die_type
    call peekident; test %rdx,%rdx; jz die
    cmp $1,%rdx; jne 601f; cmpb $95,(%rax); je 60f
601: mov %rax,-80(%rbp); mov %rdx,-88(%rbp)
60: add %rdx,pos(%rip); mov $41,%rdi; call expectc
61: # step46: record/check shared binding, emit tag test to .Lbody
    cmpq $0,-248(%rbp); jne m46_chk
    mov -80(%rbp),%rax; mov %rax,-264(%rbp)
    mov -88(%rbp),%rax; mov %rax,-272(%rbp)
    mov -72(%rbp),%rax; mov %rax,-280(%rbp)
    mov -104(%rbp),%rax; mov %rax,-288(%rbp); jmp m46_rec
m46_chk:
    mov -88(%rbp),%rax; cmp -272(%rbp),%rax; jne die_type
    cmpq $0,-88(%rbp); je m46_rec
    mov -72(%rbp),%rax; cmp -280(%rbp),%rax; jne die_type
    mov -104(%rbp),%rax; cmp -288(%rbp),%rax; jne die_type
    xor %rcx,%rcx
m46_nm: cmp -88(%rbp),%rcx; jae m46_rec
    mov -80(%rbp),%rax; movzbq (%rax,%rcx),%rax
    mov -264(%rbp),%rdx; cmp %al,(%rdx,%rcx); jne die_type
    inc %rcx; jmp m46_nm
m46_rec:
    incq -248(%rbp)
    cmpq $0,-304(%rbp); je m46_tag
    lea s_jmp(%rip),%rsi; call emits; mov -96(%rbp),%rax
    lea s_Lbody(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
    jmp m46_or
m46_tag:
    cmpq $0,-112(%rbp); jne 611f
    lea s_cmpimm(%rip),%rsi; call emits; mov -64(%rbp),%rax; call emitnum
    lea s_comma(%rip),%rsi; call emits
    mov -120(%rbp),%rax; add -144(%rbp),%rax; dec %rax
    sub -128(%rbp),%rax; sub -136(%rbp),%rax; inc %rax
    call emit_slot_stack; lea s_nl(%rip),%rsi; call emits; jmp 612f
611: lea s_mov(%rip),%rsi; call emits
    mov -120(%rbp),%rax; call emit_slot_stack; lea s_comma_rcx(%rip),%rsi; call emits
    lea s_cmpimm_rcx(%rip),%rsi; call emits; mov -64(%rbp),%rax; call emitnum
    lea s_comma(%rip),%rsi; call emits
    mov -128(%rbp),%rax; add -136(%rbp),%rax; dec %rax; imul $8,%rax; call emitnum
    lea s_rcx_end(%rip),%rsi; call emits
612: lea s_je(%rip),%rsi; call emits; mov -96(%rbp),%rax; lea s_Lbody(%rip),%rsi; call emitlabel
    lea s_nl(%rip),%rsi; call emits
m46_or:
    call peekc; cmp $124,%rax; jne m46_guard
    mov pos(%rip),%rax; lea 1(%rax),%rcx; cmp endp(%rip),%rcx; jae m46_guard
    cmpb $124,1(%rax); je m46_guard
    incq pos(%rip); jmp m46_alt
m46_guard:
    mov $4,%rdi; call acceptkw; test %rax,%rax; jz m46_arrow
    mov pos(%rip),%rax; mov %rax,-296(%rbp)
    call match_guard_end; mov %rax,pos(%rip)
m46_arrow:
    mov $61,%rdi; call expectc; mov $62,%rdi; call expectc
    cmpq $0,-296(%rbp); jge m46_body
    mov -240(%rbp),%rax; test -48(%rbp),%rax; jnz die_type
    or %rax,-48(%rbp)
    cmpq $0,-256(%rbp); je m46_body; movq $1,-56(%rbp)
m46_body:
    lea s_jmp(%rip),%rsi; call emits; mov -96(%rbp),%rax
    lea s_Larm(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
    mov -96(%rbp),%rax; lea s_Lbody(%rip),%rsi; call emitlabel
    lea s_colon(%rip),%rsi; call emits
    mov -264(%rbp),%rax; mov %rax,-80(%rbp)
    mov -272(%rbp),%rax; mov %rax,-88(%rbp)
    mov -280(%rbp),%rax; mov %rax,-72(%rbp)
    mov -288(%rbp),%rax; mov %rax,-104(%rbp)
62: mov -184(%rbp),%rdi; mov -192(%rbp),%rsi; call cfg_restore
    movq $-1,-232(%rbp)
    push varcount(%rip); push nextslot(%rip); push regcount(%rip); push xmmcount(%rip)
    cmpq $0,-80(%rbp); je 63f
    mov -72(%rbp),%rax; mov %rax,new_type(%rip); movq $0,new_mut(%rip)
    mov -104(%rbp),%rax; mov %rax,new_arrlen(%rip)
    mov -72(%rbp),%rax; mov -104(%rbp),%rdi; call type_size; mov %rax,new_size(%rip)
    mov %rax,-152(%rbp)
    mov -80(%rbp),%rax; mov -88(%rbp),%rdx; call addvar; mov %rax,-160(%rbp)
    mov lastvar(%rip),%rax; mov %rax,-232(%rbp)
    mov %rax,%rcx; lea var_depth(%rip),%rax
    mov block_depth(%rip),%rdx; inc %rdx; mov %rdx,(%rax,%rcx,8)
    cmpq $0,-112(%rbp); jne 621f
    xor %rbx,%rbx
622: cmp -152(%rbp),%rbx; jae 63f
    lea s_mov(%rip),%rsi; call emits
    mov -120(%rbp),%rax; add -144(%rbp),%rax; dec %rax
    sub -128(%rbp),%rax; sub %rbx,%rax; call emit_slot_stack
    lea s_comma_rax(%rip),%rsi; call emits
    cmpq $1,-152(%rbp); jne 623f
    mov -160(%rbp),%rax; call emit_var_store; jmp 624f
623: lea s_movstore2(%rip),%rsi; call emits
    mov -160(%rbp),%rax; add -152(%rbp),%rax; dec %rax; sub %rbx,%rax
    call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
624: inc %rbx; jmp 622b
621: lea s_mov(%rip),%rsi; call emits
    mov -120(%rbp),%rax; call emit_slot_stack; lea s_comma_rcx(%rip),%rsi; call emits
    xor %rbx,%rbx
625: cmp -152(%rbp),%rbx; jae 63f
    lea s_mov(%rip),%rsi; call emits
    mov -128(%rbp),%rax; add %rbx,%rax; imul $8,%rax; call emitnum
    lea s_rcx_no_nl(%rip),%rsi; call emits
    lea s_comma_rax(%rip),%rsi; call emits
    cmpq $1,-152(%rbp); jne 626f
    push %rbx; mov -160(%rbp),%rax; call emit_var_store; pop %rbx; jmp 627f
626: lea s_movstore2(%rip),%rsi; call emits
    mov -160(%rbp),%rax; add -152(%rbp),%rax; dec %rax; sub %rbx,%rax
    call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
627: inc %rbx; jmp 625b
63: cmpq $0,-80(%rbp); je 631f
    cmpq $6,-72(%rbp); jne 631f
    mov -104(%rbp),%rdi; call droppable_aux; test %rax,%rax; jz 631f
    mov lastvar(%rip),%rax; mov %rax,-176(%rbp)
    mov defer_count(%rip),%rax; mov %rax,-168(%rbp)
    mov -176(%rbp),%rdi; mov -104(%rbp),%rsi; call register_drop
631: cmpq $0,-296(%rbp); jl m46_blk
    push pos(%rip); mov -296(%rbp),%rax; mov %rax,pos(%rip)
    call parse_expr; cmpq $2,expr_type(%rip); jne die_type
    pop %rax; mov %rax,pos(%rip)
    lea s_testje(%rip),%rsi; call emits; mov -96(%rbp),%rax
    lea s_Larm(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
m46_blk: call parse_block
    cmpq $0,-168(%rbp); jl 632f
    mov -176(%rbp),%rdi; call emit_drop_var
    mov -176(%rbp),%rcx; lea moved_flags(%rip),%rax; movq $1,(%rax,%rcx,8)
    mov -168(%rbp),%rax; mov %rax,defer_count(%rip)
632: cmpq $0,-232(%rbp); jl 633f
    mov -232(%rbp),%rax; call varentry; mov 24(%rax),%rax; call is_ref_type
    test %rax,%rax; jz 633f
    mov -232(%rbp),%rax; call release_holder
633: mov -184(%rbp),%rdi; add $49152,%rdi; mov -192(%rbp),%rsi
    call cfg_snapshot
    cmpq $0,-200(%rbp); je 634f
    movq $0,-200(%rbp)
    mov -184(%rbp),%rdi; add $16384,%rdi
    mov -184(%rbp),%rsi; add $49152,%rsi; mov -192(%rbp),%rdx
    call cfg_copy_buf; jmp 635f
634: mov -184(%rbp),%rdi; add $16384,%rdi
    mov -184(%rbp),%rsi; add $49152,%rsi; mov -192(%rbp),%rdx
    call cfg_join_buf
635: pop %rax; mov %rax,xmmcount(%rip)
    pop %rax; mov %rax,regcount(%rip); pop %rax; mov %rax,nextslot(%rip)
    pop %rax; mov %rax,varcount(%rip)
    lea s_jmp(%rip),%rsi; call emits; mov -40(%rbp),%rax; lea s_Lend(%rip),%rsi; call emitlabel
    lea s_nl(%rip),%rsi; call emits
    mov -96(%rbp),%rax; lea s_Larm(%rip),%rsi; call emitlabel; lea s_colon(%rip),%rsi; call emits
    mov $44,%rdi; call acceptc; jmp 2b
90: cmpq $0,-56(%rbp); jne 901f
    mov $1,%rax; mov -32(%rbp),%rcx; shl %cl,%rax; dec %rax
    cmp -48(%rbp),%rax; jne die_type
901: mov -184(%rbp),%rdi; add $16384,%rdi; mov -192(%rbp),%rsi
    call cfg_restore
    call cfg_release
91: mov -40(%rbp),%rax; lea s_Lend(%rip),%rsi; call emitlabel; lea s_colon(%rip),%rsi; call emits
    pop %rbx; leave; ret
s46_parse_elem_value: # arr_idx set: parse value expr typed as elem
    mov arr_idx(%rip),%rax; call s46_arr_elem; mov %rax,hint_kind(%rip)
    mov arr_idx(%rip),%rax; call s46_arr_elem_aux; mov %rax,hint_aux(%rip)
    push hint_kind(%rip); push hint_aux(%rip); call parse_expr
    pop %rsi; pop %rdi; jmp check_expr_typed
do_slice_index_assign: # stack savedpos,ptr,len; varentry pushed by caller? no:
# entry rax=varentry, arr_idx set, stack: savedpos,ptr,len
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov %rax,-8(%rbp)
    mov $6,%rdi; mov 40(%rax),%rsi; call s46_holder
    cmp $2,%rax; jne die_mut
    mov -8(%rbp),%rax; mov 40(%rax),%rax; call struct_entry
    mov 472(%rax),%rcx; mov %rcx,-16(%rbp)
    mov 480(%rax),%rcx; mov %rcx,-24(%rbp)
    mov $91,%rdi; call expectc
    call parse_expr
    cmpq $1,expr_type(%rip); je 1f
    cmpq $45,expr_type(%rip); jne die_type
1:  lea s_push(%rip),%rsi; call emits
    mov $93,%rdi; call expectc
    mov $61,%rdi; call expectc
    mov -16(%rbp),%rax; mov %rax,hint_kind(%rip)
    mov -24(%rbp),%rax; mov %rax,hint_aux(%rip)
    call parse_expr
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; call check_expr_typed
    lea s_mov(%rip),%rsi; call emits; lea s46s_rax_comma(%rip),%rsi; call emits
    lea s46s_rdx_nl(%rip),%rsi; call emits
    lea s_mov(%rip),%rsi; call emits
    mov -8(%rbp),%rax; mov 16(%rax),%rax; inc %rax; call emit_var_operand
    lea s46s_comma_rcx(%rip),%rsi; call emits
    lea s_mov(%rip),%rsi; call emits
    mov -8(%rbp),%rax; mov 16(%rax),%rax; call emit_var_operand
    lea s46s_comma_r8(%rip),%rsi; call emits
    lea s46s_slice_store(%rip),%rsi; call emits
    mov $59,%rdi; call expectc
    leave; add $24,%rsp; ret
do_index_assign: # stack: savedpos, ptr, len (top len)
    mov 8(%rsp),%rax; mov (%rsp),%rdx; call findvaridx; cmp $0,%rax; jl die_unknown
    call check_not_moved
    mov %rax,arr_idx(%rip); push %rax; call rng_mark; pop %rax
    call varentry; cmpq $6,24(%rax); je do_slice_index_assign
    push %rax
    cmpq $3,24(%rax); jne die_type
    cmpq $0,32(%rax); je die_mut
    mov 16(%rax),%rax; mov %rax,arr_base(%rip)
    mov (%rsp),%rax; mov 40(%rax),%rax; mov %rax,arr_len(%rip)
    mov $91,%rdi; call expectc
    mov arr_idx(%rip),%rax; call s46_arr_elem; cmp $1,%rax; jne 60f
    call peek_index_pattern; test %rax,%rax; jz 60f
    # value expr must not contain a call (index var could change): scan to ';'
    mov pat_end(%rip),%rax
61: cmp endp(%rip),%rax; jae 60f; movzbq (%rax),%rcx
    cmp $59,%rcx; je 62f; cmp $40,%rcx; je 60f; inc %rax; jmp 61b
62: mov pat_end(%rip),%rax; mov %rax,pos(%rip)
    mov $61,%rdi; call expectc
    push pat_kind(%rip); push pat_idx(%rip); push pat_slot(%rip)
    push pat_const(%rip); push arr_base(%rip); push arr_len(%rip); push arr_idx(%rip)
    call parse_expr; call check_i64_expr
    pop %rax; mov %rax,arr_idx(%rip); push %rax; call rng_join_elem; pop %rax
    pop %rcx; mov %rcx,arr_len(%rip); pop %rcx; mov %rcx,arr_base(%rip)
    pop %rcx; mov %rcx,pat_const(%rip); pop %rcx; mov %rcx,pat_slot(%rip)
    pop %rcx; mov %rcx,pat_idx(%rip); pop %rcx; mov %rcx,pat_kind(%rip)
    call emit_pat_store
    add $32,%rsp; mov $59,%rdi; call expectc; ret
60: push arr_idx(%rip); call parse_expr
    cmpq $1,expr_type(%rip); je di_idx_ok
    cmpq $45,expr_type(%rip); jne die_type
di_idx_ok:
    pop %rax; mov %rax,arr_idx(%rip)
    cmpq $0,const_valid(%rip); je 1f
    mov const_val(%rip),%rax; mov (%rsp),%rcx
    cmp 40(%rcx),%rax; jae die_bounds
    # const index assign: direct store, no bounds check needed
    push const_val(%rip); push arr_idx(%rip)
    mov $93,%rdi; call expectc
    mov $61,%rdi; call expectc
    call s46_parse_elem_value
    pop %rax; mov %rax,arr_idx(%rip); call rng_join_elem
    lea s_movstore2(%rip),%rsi; call emits
    mov 8(%rsp),%rcx; mov 16(%rcx),%rax; add 40(%rcx),%rax; sub (%rsp),%rax
    imul $8,%rax; push %rax; lea s_minus(%rip),%rsi; call emits; pop %rax; call emitnum
    lea s_rbp_nl(%rip),%rsi; call emits
    add $40,%rsp; mov $59,%rdi; call expectc; ret
1:  lea s_push(%rip),%rsi; call emits
    mov $93,%rdi; call expectc
    mov $61,%rdi; call expectc
    push arr_idx(%rip); call s46_parse_elem_value
    pop %rax; mov %rax,arr_idx(%rip); call rng_join_elem
    lea s_pop_rcx(%rip),%rsi; call emits
    # bounds trap + store: rcx=index rax=value, entry on stack
    incq labelctr(%rip); mov labelctr(%rip),%rbx
    lea s_cmpimm_rcx(%rip),%rsi; call emits
    mov (%rsp),%rcx; mov 40(%rcx),%rax; call emitnum
    lea s_comma_rcx_nl(%rip),%rsi; call emits
    lea s_jae_trap(%rip),%rsi; call emits
    lea s_movstore2(%rip),%rsi; call emits
    mov (%rsp),%rcx; mov 16(%rcx),%rax; add 40(%rcx),%rax; imul $8,%rax
    push %rax; lea s_minus(%rip),%rsi; call emits; pop %rax; call emitnum
    lea s_rbp_rcx8(%rip),%rsi; call emits
    add $32,%rsp
    mov $59,%rdi; call expectc; ret
do_deref_assign:
    movq $1,loop_dirty(%rip); call rng_kill_all
    call peekident; test %rdx,%rdx; jz die
    push %rax; push %rdx; add %rdx,pos(%rip)
    pop %rdx; pop %rax; call findvaridx; cmp $0,%rax; jl die_unknown
    call varentry; cmpq $36,24(%rax); je dda_const; cmpq $37,24(%rax); je dda_ptr
    cmpq $5,24(%rax); je 1f; cmpq $27,24(%rax); je 1f; cmpq $30,24(%rax); jne die_borrow
    jmp 1f
dda_const:
    cmpq $0,unsafe_depth(%rip); je die_unsafe; jmp die_mut
dda_ptr:
    cmpq $0,unsafe_depth(%rip); je die_unsafe
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov %rax,-8(%rbp)
    mov 40(%rax),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-16(%rbp); mov %rdx,-24(%rbp)
    mov -16(%rbp),%rax; mov %rax,hint_kind(%rip)
    mov -24(%rbp),%rax; mov %rax,hint_aux(%rip)
    mov -8(%rbp),%rax; mov 16(%rax),%rax; call emit_var_load
    lea s_push(%rip),%rsi; call emits
    mov $61,%rdi; call expectc
    mov $59,%rdi; xor %rsi,%rsi; call check_partial_move
    mov $59,%rdi; call bare_var_ahead; mov %rax,-32(%rbp)
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    cmpq $28,-16(%rbp); jne dda_rhs; call fdest_begin_scratch
dda_rhs:
    call parse_expr
    cmpq $28,-16(%rbp); jne dda_chk; call fdest_finish_rax
dda_chk:
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; call check_expr_typed
    mov -32(%rbp),%rdi; call move_bare
    call apply_partial_move
    cmpq $6,-16(%rbp); jne dda_store
    mov -24(%rbp),%rdi; call droppable_aux; test %rax,%rax; jz dda_store
    xor %rdi,%rdi; mov -24(%rbp),%rsi; call emit_drop_at_ptr
dda_store:
    lea s_pop_rcx(%rip),%rsi; call emits
    xor %rdi,%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    call emit_store_typed_ptr
    call chk_invalidate
    mov $59,%rdi; call expectc; leave; ret
1:  push %rax; mov 16(%rax),%rax; call emit_var_load
    lea s_push(%rip),%rsi; call emits; pop %rax
    push 24(%rax)
    mov $61,%rdi; call expectc
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    cmpq $30,(%rsp); jne 11f; call fdest_begin_scratch
11: call parse_expr
    cmpq $30,(%rsp); jne 12f; call fdest_finish_rax
12: pop %rax; cmp $27,%rax; je 2f; cmp $30,%rax; je 21f; call check_i64_expr; jmp 3f
2:  cmpq $2,expr_type(%rip); jne die_type; jmp 3f
21: cmpq $28,expr_type(%rip); jne die_type
3:
    lea s_pop_rcx(%rip),%rsi; call emits
    lea s_mov_rax_rcxmem(%rip),%rsi; call emits
    call chk_invalidate
    mov $59,%rdi; call expectc; ret
expr_stmt_restore:
    pop %rdx; pop %rax
expr_stmt_pop:
    pop %rax; mov %rax,pos(%rip)
    movq $1,expr_unused(%rip)
    call parse_expr; movq $0,expr_unused(%rip)
    mov $59,%rdi; call expectc; ret
do_let_tuple: # rbx mut, pos at '('
    push %rbp; mov %rsp,%rbp; sub $256,%rsp; push %rbx
    mov %rbx,-8(%rbp); movq $0,-16(%rbp); movq $0,-24(%rbp)
    incq pos(%rip); xor %rbx,%rbx
1:  mov $41,%rdi; call acceptc; test %rax,%rax; jnz 2f
    cmp $8,%rbx; jae die
    call peekident; test %rdx,%rdx; jz die
    lea -144(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -208(%rbp),%rcx; mov %rdx,(%rcx,%rbx,8)
    add %rdx,pos(%rip); inc %rbx
    mov $44,%rdi; call acceptc; jmp 1b
2:  mov %rbx,-32(%rbp)
    mov $58,%rdi; call acceptc; test %rax,%rax; jz 3f
    call parse_type; mov %rax,-16(%rbp)
    mov parsed_aux(%rip),%rax; mov %rax,-24(%rbp)
    cmpq $6,-16(%rbp); jne die_type
    mov $6,%rdi; mov -24(%rbp),%rsi; call s46_cat
    cmp $1,%rax; jne die_type
3:  mov $61,%rdi; call expectc
    mov -16(%rbp),%rax; mov %rax,hint_kind(%rip)
    mov -24(%rbp),%rax; mov %rax,hint_aux(%rip)
    movq $0,borrow_mode(%rip)
    mov $59,%rdi; call bare_var_ahead; mov %rax,bare_src(%rip)
    movq $0,expr_pending(%rip); movq $-1,expr_target(%rip)
    movq $0,expr_origin(%rip); call clear_expr_targ
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    call parse_expr
    cmpq $0,-16(%rbp); je 4f
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; call check_expr_typed
    jmp 5f
4:  cmpq $6,expr_type(%rip); jne die_type
    mov $6,%rdi; mov expr_aux(%rip),%rsi; call s46_cat
    cmp $1,%rax; jne die_type
    mov expr_aux(%rip),%rax; mov %rax,-24(%rbp)
5:  mov -24(%rbp),%rax; call struct_entry
    mov 16(%rax),%rax; cmp -32(%rbp),%rax; jne die_type
    mov bare_src(%rip),%rdi; call move_or_copy
    lea s_push(%rip),%rsi; call emits
    xor %rbx,%rbx
6:  cmp -32(%rbp),%rbx; jae 7f
    mov -24(%rbp),%rax; call struct_entry
    mov %rax,%rdi; mov %rbx,%rsi; push %rbx; call member_info; pop %rbx
    mov member_type(%rip),%rax; mov %rax,-40(%rbp)
    mov member_aux(%rip),%rax; mov %rax,-48(%rbp)
    mov member_off(%rip),%rax; mov %rax,-56(%rbp)
    lea s46s_mov_rsp_rax(%rip),%rsi; call emits
    mov -56(%rbp),%rdi; mov -40(%rbp),%rsi; mov -48(%rbp),%rdx
    push %rbx; call emit_field_from_ptr; pop %rbx
    mov -40(%rbp),%rax; mov %rax,new_type(%rip)
    mov -8(%rbp),%rax; mov %rax,new_mut(%rip)
    mov -48(%rbp),%rax; mov %rax,new_arrlen(%rip)
    mov -40(%rbp),%rax; mov -48(%rbp),%rdi; push %rbx
    call type_size; pop %rbx; mov %rax,new_size(%rip)
    lea -144(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    lea -208(%rbp),%rcx; mov (%rcx,%rbx,8),%rdx
    push %rbx; call addvar; pop %rbx
    mov -40(%rbp),%rcx; mov -48(%rbp),%rdi
    push %rbx; call emit_store_typed; pop %rbx
    inc %rbx; jmp 6b
7:  lea s46s_pop_rax(%rip),%rsi; call emits
    mov $59,%rdi; call expectc
    pop %rbx; leave; ret
else_diverges: # pos at '{' -> rax 1 if top-level return/break/continue
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx; push %r12; push %r13
    call peekc; cmp $123,%rax; jne die
    mov pos(%rip),%rdi; mov endp(%rip),%rsi; call lv_match_brace
    cmp $0,%rax; jl die; mov %rax,-8(%rbp)
    mov pos(%rip),%rbx; inc %rbx
    movq $1,-16(%rbp); movq $1,-24(%rbp)
1:  cmp -8(%rbp),%rbx; jae 9f
    movzbq (%rbx),%rax
    cmp $34,%rax; je 5f
    cmp $47,%rax; je 6f
    mov (%rbx),%r8b; push %rax; call isident; pop %rax; jnc 3f
    mov %rbx,%r12; xor %r13,%r13
2:  lea (%r12,%r13),%rax; cmp -8(%rbp),%rax; jae 21f
    mov (%rax),%r8b; push %rax; call isident; pop %rax; jnc 21f
    inc %r13; jmp 2b
21: cmpq $1,-16(%rbp); jne 22f
    cmpq $0,-24(%rbp); je 22f
    mov %r12,%rax; mov %r13,%rdx; call kwid
    cmp $3,%rax; je 8f; cmp $71,%rax; je 8f; cmp $72,%rax; je 8f
22: movq $0,-24(%rbp); lea (%r12,%r13),%rbx; jmp 1b
3:  cmp $123,%rax; jne 31f; incq -16(%rbp); movq $1,-24(%rbp); jmp 4f
31: cmp $125,%rax; jne 32f; decq -16(%rbp)
    cmpq $1,-16(%rbp); jne 4f; movq $1,-24(%rbp); jmp 4f
32: cmp $59,%rax; jne 33f
    cmpq $1,-16(%rbp); jne 4f; movq $1,-24(%rbp); jmp 4f
33: cmp $32,%rax; je 4f; cmp $9,%rax; je 4f; cmp $10,%rax; je 4f
    cmp $13,%rax; je 4f; movq $0,-24(%rbp)
4:  inc %rbx; jmp 1b
5:  inc %rbx
51: cmp -8(%rbp),%rbx; jae 9f
    movzbq (%rbx),%rax; inc %rbx
    cmp $92,%rax; jne 52f; inc %rbx; jmp 51b
52: cmp $34,%rax; jne 51b; movq $0,-24(%rbp); jmp 1b
6:  lea 1(%rbx),%rax; cmp -8(%rbp),%rax; jae 3f
    cmpb $47,1(%rbx); jne 3f
61: cmp -8(%rbp),%rbx; jae 1b
    cmpb $10,(%rbx); je 1b; inc %rbx; jmp 61b
8:  mov $1,%rax; jmp 10f
9:  xor %eax,%eax
10: pop %r13; pop %r12; pop %rbx; leave; ret
# step46 let-else (asm): let Pat(v) = expr else { diverge };
# or-patterns share one binding; binding not in scope in else block.
do_let_else: # rbx mut, pos at pattern
    push %rbp; mov %rsp,%rbp; sub $512,%rsp; push %rbx; push %r12; push %r13
    mov %rbx,-8(%rbp)
    movq $0,-16(%rbp); movq $0,-24(%rbp); movq $0,-32(%rbp)
    movq $0,-40(%rbp); movq $0,-104(%rbp); movq $-1,-112(%rbp)
le_alt:
    cmpq $8,-16(%rbp); jae die
    call peekident; test %rdx,%rdx; jz die
    mov %rax,%r12; mov %rdx,%r13; add %rdx,pos(%rip)
    mov -16(%rbp),%rcx; lea -400(%rbp),%rax; movq $0,(%rax,%rcx,8)
    call peekc; cmp $58,%rax; jne le_name
    mov -16(%rbp),%rcx; lea -336(%rbp),%rax; mov %r12,(%rax,%rcx,8)
    lea -400(%rbp),%rax; mov %r13,(%rax,%rcx,8)
    incq pos(%rip); mov $58,%rdi; call expectc
    call peekident; test %rdx,%rdx; jz die
    mov %rax,%r12; mov %rdx,%r13; add %rdx,pos(%rip)
le_name:
    mov -16(%rbp),%rcx; lea -208(%rbp),%rax; mov %r12,(%rax,%rcx,8)
    lea -272(%rbp),%rax; mov %r13,(%rax,%rcx,8)
    movq $0,-472(%rbp); movq $0,-480(%rbp); movq $0,-488(%rbp)
    mov $40,%rdi; call acceptc; test %rax,%rax; jz le_bind
    movq $1,-488(%rbp)
    call peekident; test %rdx,%rdx; jz die
    cmp $1,%rdx; jne le_bname; cmpb $95,(%rax); je le_bskip
le_bname: mov %rax,-472(%rbp); mov %rdx,-480(%rbp)
le_bskip: add %rdx,pos(%rip); mov $41,%rdi; call expectc
le_bind:
    cmpq $0,-16(%rbp); jne le_chk
    mov -472(%rbp),%rax; mov %rax,-24(%rbp)
    mov -480(%rbp),%rax; mov %rax,-32(%rbp)
    mov -488(%rbp),%rax; mov %rax,-40(%rbp); jmp le_rec
le_chk:
    mov -488(%rbp),%rax; cmp -40(%rbp),%rax; jne die_type
    mov -480(%rbp),%rax; cmp -32(%rbp),%rax; jne die_type
    xor %rcx,%rcx
le_nm: cmp -480(%rbp),%rcx; jae le_rec
    mov -472(%rbp),%rax; movzbq (%rax,%rcx),%rax
    mov -24(%rbp),%rdx; cmp %al,(%rdx,%rcx); jne die_type
    inc %rcx; jmp le_nm
le_rec:
    incq -16(%rbp)
    call peekc; cmp $124,%rax; jne le_eq
    mov pos(%rip),%rax; lea 1(%rax),%rcx; cmp endp(%rip),%rcx; jae le_eq
    cmpb $124,1(%rax); je le_eq
    incq pos(%rip); jmp le_alt
le_eq:
    mov $61,%rdi; call expectc
    call peekc; cmp $61,%rax; je die
    # bare-var scrutinee followed by else kw -> move
    call peekident; test %rdx,%rdx; jz le_expr
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    test %rax,%rax; jnz le_expr
    mov %rcx,%r12; mov %rdx,%r13
    mov %rcx,%rax; call findvaridx; cmp $0,%rax; jl le_expr
    mov %rax,-112(%rbp)
    lea (%r12,%r13),%rax
le_ws: cmp endp(%rip),%rax; jae le_nobare
    movzbq (%rax),%rcx
    cmp $32,%rcx; je le_ws1; cmp $9,%rcx; je le_ws1
    cmp $10,%rcx; je le_ws1; cmp $13,%rcx; jne le_ws2
le_ws1: inc %rax; jmp le_ws
le_ws2: mov %rax,%r12; xor %r13,%r13
le_id: lea (%r12,%r13),%rax; cmp endp(%rip),%rax; jae le_id2
    mov (%rax),%r8b; push %rax; call isident; pop %rax; jnc le_id2
    inc %r13; jmp le_id
le_id2: test %r13,%r13; jz le_nobare
    mov %r12,%rax; mov %r13,%rdx; call kwid; cmp $5,%rax; je le_expr
le_nobare: movq $-1,-112(%rbp)
le_expr:
    movq $0,hint_kind(%rip); movq $0,borrow_mode(%rip)
    movq $0,expr_pending(%rip); movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    call clear_expr_targ
    cmpq $0,-112(%rbp); jl le_expr2
    # bare var scrutinee: load directly (expr parser chokes on
    # enum var followed by else kw)
    call peekident; add %rdx,pos(%rip)
    mov -112(%rbp),%rax; call check_not_moved
    mov -112(%rbp),%rax; call varentry
    mov 24(%rax),%rcx; mov %rcx,expr_type(%rip)
    mov 40(%rax),%rcx; mov %rcx,expr_aux(%rip)
    call emit_load_var_typed
    jmp le_moved
le_expr2:
    call parse_expr
le_moved:
    mov -112(%rbp),%rdi; call move_or_copy
    mov expr_type(%rip),%rax; mov %rax,-48(%rbp)
    mov expr_aux(%rip),%rax; mov %rax,-56(%rbp)
    cmpq $7,-48(%rbp); je le_res
    cmpq $9,-48(%rbp); je le_res
    cmpq $10,-48(%rbp); jne die_type
le_res:
    xor %r12,%r12
le_rloop:
    cmp -16(%rbp),%r12; jae le_else
    lea -400(%rbp),%rax; cmpq $0,(%rax,%r12,8); je le_rname
    cmpq $7,-48(%rbp); jne die_type
    lea -336(%rbp),%rax; mov (%rax,%r12,8),%rax
    lea -400(%rbp),%rcx; mov (%rcx,%r12,8),%rdx; call find_enum
    cmp -56(%rbp),%rax; je le_rname
    mov %rax,-472(%rbp); mov -56(%rbp),%rax; call enum_entry
    mov 288(%rax),%rax; cmp -472(%rbp),%rax; jne die_type
le_rname:
    lea -208(%rbp),%rax; mov (%rax,%r12,8),%rax
    lea -272(%rbp),%rcx; mov (%rcx,%r12,8),%rdx
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    mov %rax,-472(%rbp)
    cmpq $9,-48(%rbp); je le_opt
    cmpq $10,-48(%rbp); je le_res2
    mov %rcx,%rsi
    mov -56(%rbp),%rax; call enum_entry
    call find_member; cmp $0,%rax; jl die_unknown
    mov %rax,-480(%rbp)
    mov member_type(%rip),%rax; mov %rax,-488(%rbp)
    mov member_aux(%rip),%rax; mov %rax,-496(%rbp); jmp le_rchk
le_opt:
    cmpq $18,-472(%rbp); je le_some
    cmpq $19,-472(%rbp); jne die_type
    movq $1,-480(%rbp); movq $0,-488(%rbp); movq $0,-496(%rbp); jmp le_rchk
le_some:
    movq $0,-480(%rbp)
    mov -56(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-488(%rbp); mov %rdx,-496(%rbp); jmp le_rchk
le_res2:
    cmpq $21,-472(%rbp); je le_ok
    cmpq $22,-472(%rbp); jne die_type
    movq $1,-480(%rbp)
    mov -56(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rax,-488(%rbp); mov %rdx,-496(%rbp); jmp le_rchk
le_ok:
    movq $0,-480(%rbp)
    mov -56(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-488(%rbp); mov %rdx,-496(%rbp)
le_rchk:
    cmpq $0,-488(%rbp); jne le_rchk2
    cmpq $0,-40(%rbp); jne die_type; jmp le_rchk3
le_rchk2:
    cmpq $0,-40(%rbp); je die_type
le_rchk3:
    test %r12,%r12; jnz le_rchk4
    mov -488(%rbp),%rax; mov %rax,-64(%rbp)
    mov -496(%rbp),%rax; mov %rax,-72(%rbp); jmp le_tag
le_rchk4:
    cmpq $0,-32(%rbp); je le_tag
    mov -488(%rbp),%rax; cmp -64(%rbp),%rax; jne die_type
    mov -496(%rbp),%rax; cmp -72(%rbp),%rax; jne die_type
le_tag:
    mov $1,%rax; mov -480(%rbp),%rcx; shl %cl,%rax
    test -104(%rbp),%rax; jnz die_type; or %rax,-104(%rbp)
    lea -464(%rbp),%rcx; mov -480(%rbp),%rax; mov %rax,(%rcx,%r12,8)
    inc %r12; jmp le_rloop
le_else:
    mov $5,%rdi; call acceptkw; test %rax,%rax; jz die
    call else_diverges; test %rax,%rax; jz die_type
    mov -48(%rbp),%rax; mov -56(%rbp),%rdi; call type_size; mov %rax,-88(%rbp)
    mov %rax,%rdi; call alloc_temp; mov %rax,-80(%rbp)
    mov -48(%rbp),%rcx; mov -56(%rbp),%rdi; call emit_store_typed
    incq labelctr(%rip); mov labelctr(%rip),%rax; mov %rax,-96(%rbp)
    xor %r12,%r12
le_cmp:
    cmp -16(%rbp),%r12; jae le_block
    lea s_cmpimm(%rip),%rsi; call emits
    lea -464(%rbp),%rax; mov (%rax,%r12,8),%rax; call emitnum
    lea s_comma(%rip),%rsi; call emits
    mov -80(%rbp),%rax; call emit_slot_stack
    lea s_nl(%rip),%rsi; call emits
    lea s_je(%rip),%rsi; call emits; mov -96(%rbp),%rax
    lea s_Lok(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
    inc %r12; jmp le_cmp
le_block:
    call cfg_acquire; mov %rax,-136(%rbp)
    mov varcount(%rip),%rax; mov %rax,-144(%rbp)
    mov -136(%rbp),%rdi; mov -144(%rbp),%rsi; call cfg_snapshot
    call parse_block
    mov -136(%rbp),%rdi; mov -144(%rbp),%rsi; call cfg_restore
    call cfg_release
    lea s_jmp(%rip),%rsi; call emits; mov -96(%rbp),%rax
    lea s_Lok(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
    mov -96(%rbp),%rax; lea s_Lok(%rip),%rsi; call emitlabel
    lea s_colon(%rip),%rsi; call emits
    cmpq $0,-32(%rbp); je le_semi
    mov -64(%rbp),%rax; mov %rax,new_type(%rip)
    mov -8(%rbp),%rax; mov %rax,new_mut(%rip)
    mov -72(%rbp),%rax; mov %rax,new_arrlen(%rip)
    mov -64(%rbp),%rax; mov -72(%rbp),%rdi; call type_size
    mov %rax,new_size(%rip); mov %rax,-128(%rbp)
    mov -24(%rbp),%rax; mov -32(%rbp),%rdx; call addvar; mov %rax,-120(%rbp)
    mov lastvar(%rip),%rcx; lea var_depth(%rip),%rax
    mov block_depth(%rip),%rdx; inc %rdx; mov %rdx,(%rax,%rcx,8)
    xor %r12,%r12
le_copy:
    cmp -128(%rbp),%r12; jae le_drop
    lea s_mov(%rip),%rsi; call emits
    mov -80(%rbp),%rax; add -88(%rbp),%rax; dec %rax
    sub %r12,%rax; call emit_slot_stack
    lea s_comma_rax(%rip),%rsi; call emits
    cmpq $1,-128(%rbp); jne le_copy2
    mov -120(%rbp),%rax; call emit_var_store; jmp le_copy3
le_copy2:
    lea s_movstore2(%rip),%rsi; call emits
    mov -120(%rbp),%rax; add -128(%rbp),%rax; dec %rax; sub %r12,%rax
    call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
le_copy3:
    inc %r12; jmp le_copy
le_drop:
    cmpq $6,-64(%rbp); jne le_semi
    mov lastvar(%rip),%rdi; mov -72(%rbp),%rsi; call register_drop
le_semi:
    mov $59,%rdi; call expectc
    pop %r13; pop %r12; pop %rbx; leave; ret
do_let:
    mov $9,%rdi; call acceptkw; mov %rax,%rbx
    call peekc; cmp $40,%rax; je do_let_tuple
    # step46 let-else detection: constructor kw or Variant( / Enum::
    call peekident; test %rdx,%rdx; jz die
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    cmp $18,%rax; je do_let_else
    cmp $19,%rax; je do_let_else
    cmp $21,%rax; je do_let_else
    cmp $22,%rax; je do_let_else
    lea (%rcx,%rdx),%rax
le_det_ws:
    cmp endp(%rip),%rax; jae le_det_no
    movzbq (%rax),%rdx
    cmp $32,%rdx; je le_det_inc; cmp $9,%rdx; je le_det_inc
    cmp $10,%rdx; je le_det_inc; cmp $13,%rdx; jne le_det_ch
le_det_inc: inc %rax; jmp le_det_ws
le_det_ch:
    cmp $40,%rdx; je do_let_else
    cmp $58,%rdx; jne le_det_no
    lea 1(%rax),%rcx; cmp endp(%rip),%rcx; jae le_det_no
    cmpb $58,1(%rax); je do_let_else
le_det_no:
    call peekident; test %rdx,%rdx; jz die
    push %rbx; push %rax; push %rdx; add %rdx,pos(%rip)
    mov $58,%rdi; call acceptc; test %rax,%rax; jz 1f
    call parse_type; mov %rax,let_type(%rip)
    mov parsed_arrlen(%rip),%rax; mov %rax,let_arrlen(%rip)
    mov parsed_aux(%rip),%rax; mov %rax,let_aux(%rip)
    mov parsed_lt_ptr(%rip),%rax; mov %rax,s46_ann_lt_ptr(%rip)
    mov parsed_lt_len(%rip),%rax; mov %rax,s46_ann_lt_len(%rip); jmp 2f
1:  movq $0,let_type(%rip); movq $0,let_arrlen(%rip); movq $0,let_aux(%rip)
    movq $0,s46_ann_lt_len(%rip); movq $0,s46_ann_lt_ptr(%rip)
2:  mov $61,%rdi; call expectc
    cmpq $3,let_type(%rip); je do_let_array
    mov let_type(%rip),%rax; mov %rax,hint_kind(%rip)
    mov let_aux(%rip),%rax; mov %rax,hint_aux(%rip)
    movq $0,borrow_mode(%rip)
    mov $59,%rdi; call bare_var_ahead; mov %rax,bare_src(%rip)
    call dj_scan; mov %rax,%rdi; call dj_push
    movq $0,expr_pending(%rip); movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    call clear_expr_targ
    mov 8(%rsp),%rax; mov (%rsp),%rdx; call dead_let_scan
    mov %rax,expr_unused(%rip)
    mov $59,%rdi; xor %rsi,%rsi; call check_partial_move
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    cmpq $28,let_type(%rip); jne 21f; call fdest_begin_scratch
21: mov varcount(%rip),%rdi; mov block_depth(%rip),%rsi
    mov let_type(%rip),%rdx; mov let_aux(%rip),%rcx; call s46_dc_begin
    call parse_expr; movq $0,expr_unused(%rip)
    call s46_dc_end
    cmpq $0,let_type(%rip); je 211f
    cmpq $0,bare_src(%rip); jl 211f
    mov let_type(%rip),%rdi; mov let_aux(%rip),%rsi
    mov s46_ann_lt_ptr(%rip),%rdx; mov s46_ann_lt_len(%rip),%rcx
    mov bare_src(%rip),%r8; call s46_check_assign_lt
211:
    cmpq $0,let_type(%rip); je 3f
    mov let_type(%rip),%rdi; mov let_aux(%rip),%rsi; call check_expr_typed
    jmp 4f
3:  mov expr_type(%rip),%rax; mov %rax,let_type(%rip)
    mov expr_aux(%rip),%rax; mov %rax,let_aux(%rip)
    cmpq $3,let_type(%rip); je die_type
4:  mov let_type(%rip),%rax; call is_ref_type; test %rax,%rax; jnz let_dangle
    mov let_type(%rip),%rdi; mov let_aux(%rip),%rsi; call s46_holder
    test %rax,%rax; jz let_nodangle
let_dangle:
    mov block_depth(%rip),%rdi; call check_dangling
let_nodangle:
    mov bare_src(%rip),%rdi; call move_or_copy
    call apply_partial_move
    pop %rdx; pop %rax; pop %rbx
    mov let_type(%rip),%rcx; mov %rcx,new_type(%rip)
    mov %rbx,new_mut(%rip); movq $0,new_arrlen(%rip)
    cmpq $4,let_type(%rip); je 41f; cmpq $5,let_type(%rip); je 41f; cmpq $26,let_type(%rip); je 41f; cmpq $27,let_type(%rip); jne 42f
41: mov expr_target(%rip),%rcx; inc %rcx; mov %rcx,new_arrlen(%rip); jmp 5f
42: mov let_aux(%rip),%rcx; mov %rcx,new_arrlen(%rip)
5:  push %rax; push %rdx
    mov let_type(%rip),%rax; mov let_aux(%rip),%rdi; call type_size
    mov %rax,new_size(%rip); pop %rdx; pop %rax
    call addvar; push %rax
    mov lastvar(%rip),%rdi; mov s46_ann_lt_ptr(%rip),%rsi
    mov s46_ann_lt_len(%rip),%rdx; call s46_var_lt_set
    mov let_type(%rip),%rax; call is_ref_type; test %rax,%rax; jnz let_target
    mov let_type(%rip),%rdi; mov let_aux(%rip),%rsi; call s46_holder
    test %rax,%rax; jz let_notarget
let_target:
    mov lastvar(%rip),%rdi; call set_var_targets_expr
let_notarget:
    call dj_pop; lea holder_field(%rip),%rcx; mov lastvar(%rip),%rdx; mov %rax,(%rcx,%rdx,8)
    mov bare_src(%rip),%rax; cmp $0,%rax; jl let_dj_done
    lea holder_field(%rip),%rcx; mov (%rcx,%rax,8),%rax; mov %rax,(%rcx,%rdx,8)
let_dj_done:
    mov lastvar(%rip),%rax; call rng_set_var_expr
    cmpq $0,const_valid(%rip); je 51f; cmpq $0,const_val(%rip); jl 51f
    mov lastvar(%rip),%rcx; lea declok(%rip),%rsi; cmpq $0,(%rsi,%rcx,8); je 51f
    lea nonneg(%rip),%rsi; movq $1,(%rsi,%rcx,8)
51: pop %rax; push %rax
    cmpq $28,let_type(%rip); jne 511f; cmpq $0,fdest(%rip); je 511f
    cmpq $0,fdest_done(%rip); je 512f
    mov (%rsp),%rax; cmp $5000,%rax; jb 513f; cmp $5007,%rax; ja 513f
    sub $4992,%rax; mov %rax,%rsi; call fdest_reg; mov %rax,%rdi
    call emit_movsd_rr; jmp 512f
513: call emit_fdest_to_rax
    mov (%rsp),%rax; mov let_type(%rip),%rcx; mov let_aux(%rip),%rdi
    call emit_store_typed; jmp 512f
511: mov (%rsp),%rax; mov let_type(%rip),%rcx; mov let_aux(%rip),%rdi
    call emit_store_typed
512: cmpq $28,let_type(%rip); jne 514f
    call fdest_reg; mov %rax,%rdi; call ffree_scratch
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
514: pop %rax
    cmpq $6,let_type(%rip); jne 52f
    mov lastvar(%rip),%rdi; mov let_aux(%rip),%rsi; call register_drop
52: mov $59,%rdi; call expectc; ret
do_let_array: # stack: mut, ptr, len
    mov let_type(%rip),%rax; mov %rax,new_type(%rip)
    mov 16(%rsp),%rax; mov %rax,new_mut(%rip)
    mov let_arrlen(%rip),%rax; mov %rax,new_arrlen(%rip)
    mov 8(%rsp),%rax; mov (%rsp),%rdx; call addvar
    push %rax # base slot
    mov let_aux(%rip),%rdi; xor %rsi,%rsi; call pool_arg
    lea var_elem(%rip),%rcx; mov lastvar(%rip),%r8; mov %rax,(%rcx,%r8,8)
    lea var_elem_aux(%rip),%rcx; mov %rdx,(%rcx,%r8,8)
    mov $91,%rdi; call expectc; xor %rbx,%rbx
1:  cmp let_arrlen(%rip),%rbx; jae 3f
    mov let_aux(%rip),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,hint_kind(%rip); mov %rdx,hint_aux(%rip)
    push %rbx; call parse_expr
    mov let_aux(%rip),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call check_expr_typed
    pop %rbx
    push %rbx; mov lastvar(%rip),%rax; call rng_join_elem; pop %rbx
    push %rbx; lea s_movstore2(%rip),%rsi; call emits; pop %rbx
    push %rbx; mov 8(%rsp),%rax; add let_arrlen(%rip),%rax; sub %rbx,%rax; imul $8,%rax
    push %rax; lea s_minus(%rip),%rsi; call emits; pop %rax; call emitnum
    lea s_rbp_nl(%rip),%rsi; call emits; pop %rbx
    inc %rbx; mov $44,%rdi; call acceptc; jmp 1b
3:  mov $93,%rdi; call expectc
    add $32,%rsp
    mov $59,%rdi; call expectc; ret
do_return:
    mov fn_ret_type(%rip),%rax; mov %rax,hint_kind(%rip)
    mov fn_ret_aux(%rip),%rax; mov %rax,hint_aux(%rip)
    mov $59,%rdi; call bare_var_ahead; mov %rax,bare_src(%rip)
    movq $0,expr_pending(%rip); movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    call clear_expr_targ
    mov $59,%rdi; xor %rsi,%rsi; call check_partial_move
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    cmpq $28,fn_ret_type(%rip); jne 21f; call fdest_begin_scratch
21: cmpq $6,fn_ret_type(%rip); je 211f
    cmpq $7,fn_ret_type(%rip); je 211f
    cmpq $9,fn_ret_type(%rip); je 211f
    cmpq $10,fn_ret_type(%rip); jne 212f
211: mov $9999,%rdi; xor %rsi,%rsi
    mov fn_ret_type(%rip),%rdx; mov fn_ret_aux(%rip),%rcx
    call s46_dc_begin
    call parse_expr
    call s46_dc_end
    jmp 213f
212: call parse_expr
213:
    cmpq $28,fn_ret_type(%rip); jne 22f; call fdest_finish_rax
22: mov fn_ret_type(%rip),%rdi; mov fn_ret_aux(%rip),%rsi; call check_expr_typed
    mov fn_ret_type(%rip),%rax
    cmp $4,%rax; je 1f; cmp $5,%rax; je 1f
    cmp $11,%rax; je 1f; cmp $12,%rax; je 1f
    cmp $21,%rax; je 1f; cmp $22,%rax; je 1f; cmp $26,%rax; je 1f; cmp $27,%rax; je 1f
    cmp $16,%rax; je 1f; cmp $17,%rax; je 1f
    cmp $29,%rax; je 1f; cmp $30,%rax; je 1f
    cmp $31,%rax; je 1f; cmp $32,%rax; je 1f
    cmp $6,%rax; jne 2f
    mov $6,%rdi; mov fn_ret_aux(%rip),%rsi; call s46_holder
    test %rax,%rax; jz 2f
1:  cmpq $0,expr_origin(%rip); je die_borrow
    call s46_check_return_origin
2:  mov bare_src(%rip),%rdi; call move_or_copy
    call apply_partial_move
    call emit_sret_copy
    mov defer_base(%rip),%rdi; call emit_defers
    cmpq $0,cur_async(%rip); je do_ret_go
    lea s_a_mov1_rdx(%rip),%rsi; call emits
do_ret_go:
    mov outpos(%rip),%rax; mov %rax,ret_jmp_start(%rip)
    mov flushctr(%rip),%rax; mov %rax,ret_jmp_flush(%rip)
    lea s_jmp(%rip),%rsi; call emits
    mov ret_label(%rip),%rax; mov ret_prefix(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
    mov outpos(%rip),%rax; mov %rax,ret_jmp_end(%rip)
    mov $59,%rdi; call expectc; ret
# if last emitted insn is jmp to current ret label, truncate: fallthrough
truncate_ret_jmp: # -> rax 1 if truncated (skip xor default)
    mov flushctr(%rip),%rax; cmp ret_jmp_flush(%rip),%rax; jne 1f
    mov outpos(%rip),%rax; cmp ret_jmp_end(%rip),%rax; jne 1f
    cmp ret_jmp_start(%rip),%rax; jbe 1f
    mov ret_jmp_start(%rip),%rax; mov %rax,outpos(%rip)
    mov $1,%rax; ret
1:  xor %eax,%eax; ret

# if-conversion: if <cond> { x = const|var; } (no else) -> cond cmp + cmov.
# scan_cmov_if: pos at cond; on match cmov_* set, pos restored, rax=1.
scan_cmov_if:
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    push %rbx; push %r12; push %r13
    mov pos(%rip),%rax; mov %rax,-8(%rbp); mov %rax,%rbx
    xor %r12,%r12; xor %r13,%r13
1:  cmp endp(%rip),%rbx; jae 90f; movzbq (%rbx),%rcx
    test %r13,%r13; jnz 5f
    cmp $34,%rcx; jne 2f; mov $1,%r13; inc %rbx; jmp 1b
2:  cmp $47,%rcx; jne 3f; cmpb $47,1(%rbx); jne 3f
21: cmp endp(%rip),%rbx; jae 90f; cmpb $10,(%rbx); je 1b; inc %rbx; jmp 21b
3:  cmp $40,%rcx; je 31f; cmp $91,%rcx; je 31f
    cmp $41,%rcx; je 32f; cmp $93,%rcx; je 32f
    test %r12,%r12; jnz 33f
    cmp $123,%rcx; je 4f
    cmp $59,%rcx; je 90f; cmp $125,%rcx; je 90f
33: inc %rbx; jmp 1b
31: inc %r12; inc %rbx; jmp 1b
32: dec %r12; inc %rbx; jmp 1b
5:  cmp $92,%rcx; jne 51f; add $2,%rbx; jmp 1b
51: cmp $34,%rcx; jne 52f; xor %r13,%r13
52: inc %rbx; jmp 1b
4:  lea 1(%rbx),%rax; mov %rax,pos(%rip)
    call peekident; test %rdx,%rdx; jz 90f
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    test %rax,%rax; jnz 90f
    mov %rcx,%rax; push %rdx; call findvaridx; pop %rdx
    cmp $0,%rax; jl 90f; mov %rax,-16(%rbp)
    push %rdx; call varentry; pop %rdx
    cmpq $1,24(%rax); jne 90f
    cmpq $0,32(%rax); je 90f
    cmpq $0,48(%rax); jne 90f; cmpq $0,56(%rax); jne 90f
    mov 16(%rax),%rcx; cmp $6,%rcx; ja 90f; mov %rcx,-24(%rbp)
    mov borrowed_bitmap(%rip),%rax; bt %rcx,%rax; jc 90f
    add %rdx,pos(%rip)
    call peekc; cmp $61,%rax; jne 90f
    mov pos(%rip),%rax; cmpb $61,1(%rax); je 90f
    incq pos(%rip)
    movq $-1,-48(%rbp)
    call peekc
    cmp $48,%rax; jb 60f; cmp $57,%rax; ja 60f
    call scan_number; test %rdx,%rdx; jz 90f
    movq $1,-32(%rbp); mov %rax,-40(%rbp); jmp 70f
60: cmp $45,%rax; jne 61f
    incq pos(%rip); call scan_number; test %rdx,%rdx; jz 90f
    neg %rax; movq $1,-32(%rbp); mov %rax,-40(%rbp); jmp 70f
61: call peekident; test %rdx,%rdx; jz 90f
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    test %rax,%rax; jnz 90f
    mov %rcx,%rax; push %rdx; call findvaridx; pop %rdx
    cmp $0,%rax; jl 90f; mov %rax,-48(%rbp)
    lea moved_flags(%rip),%rcx; cmpq $0,(%rcx,%rax,8); jne 90f
    push %rdx; call varentry; pop %rdx
    cmpq $1,24(%rax); jne 90f
    mov 16(%rax),%rcx; mov %rcx,-40(%rbp); movq $2,-32(%rbp)
    cmp $6,%rcx; ja 62f
    mov borrowed_bitmap(%rip),%rax; bt %rcx,%rax; jc 90f
62: mov -40(%rbp),%rax; push %rdx; call var_is_i64_slot; pop %rdx
    test %rax,%rax; jz 90f
    add %rdx,pos(%rip)
70: call peekc; cmp $59,%rax; jne 90f; incq pos(%rip)
    call peekc; cmp $125,%rax; jne 90f; incq pos(%rip)
    mov pos(%rip),%rax; mov %rax,cmov_end(%rip)
    call peekident; test %rdx,%rdx; jz 80f
    call kwid; cmp $5,%rax; je 90f
80: mov -24(%rbp),%rax; mov %rax,cmov_dst(%rip)
    mov -32(%rbp),%rax; mov %rax,cmov_kind(%rip)
    mov -40(%rbp),%rax; mov %rax,cmov_val(%rip)
    mov -16(%rbp),%rax; mov %rax,cmov_idx(%rip)
    mov -48(%rbp),%rax; mov %rax,cmov_rhs_idx(%rip)
    mov -8(%rbp),%rax; mov %rax,pos(%rip)
    mov $1,%rax; jmp 99f
90: mov -8(%rbp),%rax; mov %rax,pos(%rip); xor %eax,%eax
99: pop %r13; pop %r12; pop %rbx; leave; ret
do_if_cmov:
    movq $1,cmov_active(%rip)
    movq $1,cond_armed(%rip); movq $0,cond_done(%rip)
    call parse_expr; movq $0,cond_armed(%rip)
    cmpq $2,expr_type(%rip); jne die_type
    cmpq $0,cond_done(%rip); jne 8f
    lea s_test_rax(%rip),%rsi; call emits; call emit_cmov_ne
8:  movq $0,cmov_active(%rip)
    mov cmov_idx(%rip),%rax; call mark_dirty_idx
    # nonneg survives only if dst was nonneg and source is nonneg
    mov cmov_idx(%rip),%rcx; lea nonneg(%rip),%rsi
    cmpq $0,(%rsi,%rcx,8); je 9f
    cmpq $1,cmov_kind(%rip); jne 81f
    cmpq $0,cmov_val(%rip); jge 9f
    movq $0,(%rsi,%rcx,8); jmp 9f
81: mov cmov_rhs_idx(%rip),%rcx; cmpq $0,(%rsi,%rcx,8); jne 9f
    mov cmov_idx(%rip),%rcx; movq $0,(%rsi,%rcx,8)
9:  mov cmov_idx(%rip),%rax; call rng_mark
    cmpq $1,cmov_kind(%rip); jne 91f
    mov cmov_val(%rip),%rax; mov %rax,expr_lo(%rip); mov %rax,expr_hi(%rip); movq $3,expr_flags(%rip); jmp 92f
91: mov cmov_rhs_idx(%rip),%rax; call rng_expr_from_var
92: cmpq $3,expr_flags(%rip); jne 93f
    mov cmov_idx(%rip),%rcx; lea rng_flags(%rip),%rax; cmpq $3,(%rax,%rcx,8); jne 93f
    lea rng_lo(%rip),%rax; mov expr_lo(%rip),%rdx; cmp (%rax,%rcx,8),%rdx; jge 94f; mov %rdx,(%rax,%rcx,8)
94: lea rng_hi(%rip),%rax; mov expr_hi(%rip),%rdx; cmp (%rax,%rcx,8),%rdx; jle 95f; mov %rdx,(%rax,%rcx,8)
95: jmp 96f
93: mov cmov_idx(%rip),%rax; call rng_kill_var
96: mov cmov_end(%rip),%rax; mov %rax,pos(%rip); ret
do_if:
    call scan_cmov_if; test %rax,%rax; jnz do_if_cmov
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx
    incq labelctr(%rip); mov labelctr(%rip),%rax; mov %rax,-8(%rbp)
    mov %rax,cond_label(%rip); lea s_Lelse(%rip),%rax; mov %rax,cond_prefix(%rip)
    movq $1,cond_armed(%rip); movq $0,cond_done(%rip)
    call parse_expr; movq $0,cond_armed(%rip); cmpq $2,expr_type(%rip); jne die_type
    cmpq $0,cond_done(%rip); jne 8f
    lea s_testje(%rip),%rsi; call emits; mov -8(%rbp),%rax; lea s_Lelse(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
8:  call cfg_acquire; mov %rax,-16(%rbp)
    mov varcount(%rip),%rax; mov %rax,-24(%rbp)
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; call cfg_snapshot
    incq if_depth(%rip); call parse_block; decq if_depth(%rip)
    push outpos(%rip); push flushctr(%rip)
    lea s_jmp(%rip),%rsi; call emits; mov -8(%rbp),%rax; lea s_Lend(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
    mov -8(%rbp),%rax; lea s_Lelse(%rip),%rsi; call emitlabel; lea s_colon(%rip),%rsi; call emits
    mov $5,%rdi; call acceptkw; test %rax,%rax; jnz 2f
    # no else: jmp .Lend over nothing is dead; truncate it and .Lelse
    pop %rax; cmp flushctr(%rip),%rax; je 3f
    add $8,%rsp; jmp 4f
3:  pop %rax; mov %rax,outpos(%rip)
    mov -8(%rbp),%rax; lea s_Lelse(%rip),%rsi; call emitlabel; lea s_colon(%rip),%rsi; call emits
4:  # join(then, snapshot)
    mov -16(%rbp),%rdi; add $16384,%rdi; mov -24(%rbp),%rsi; call cfg_snapshot
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; call cfg_restore
    mov -16(%rbp),%rdi; add $16384,%rdi; mov -24(%rbp),%rsi; call cfg_join_cur_buf
    jmp 1f
2:  add $16,%rsp
    mov -16(%rbp),%rdi; add $16384,%rdi; mov -24(%rbp),%rsi; call cfg_snapshot
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; call cfg_restore
    incq if_depth(%rip); call parse_block; decq if_depth(%rip)
    mov -16(%rbp),%rdi; add $49152,%rdi; mov -24(%rbp),%rsi; call cfg_snapshot
    mov -16(%rbp),%rdi; add $16384,%rdi; mov -24(%rbp),%rsi; call cfg_restore
    mov -16(%rbp),%rdi; add $49152,%rdi; mov -24(%rbp),%rsi; call cfg_join_cur_buf
1:  call cfg_release
    mov -8(%rbp),%rax; lea s_Lend(%rip),%rsi; call emitlabel; lea s_colon(%rip),%rsi; call emits
    pop %rbx; leave; ret
# loop rotation eligibility: short cond, no call/paren/string/borrow/?
# (cond code is emitted twice: entry guard + bottom jump-if-true)
scan_cond_rotate: # pos at cond -> rax 1/0, pos unchanged
    push %rbx; push %r12; push %r13
    mov pos(%rip),%rbx; xor %r12,%r12; xor %r13,%r13
1:  cmp endp(%rip),%rbx; jae 90f; movzbq (%rbx),%rcx
    cmp $47,%rcx; jne 3f; cmpb $47,1(%rbx); jne 3f
21: cmp endp(%rip),%rbx; jae 90f; cmpb $10,(%rbx); je 1b; inc %rbx; jmp 21b
3:  cmp $34,%rcx; je 90f; cmp $40,%rcx; je 90f
    cmp $38,%rcx; je 90f; cmp $63,%rcx; je 90f
    cmp $91,%rcx; je 31f; cmp $93,%rcx; je 32f
    test %r12,%r12; jnz 33f
    cmp $123,%rcx; je 4f
    cmp $59,%rcx; je 90f; cmp $125,%rcx; je 90f
33: inc %rbx; jmp 1b
31: inc %r12; inc %rbx; jmp 1b
32: dec %r12; inc %rbx; jmp 1b
4:  mov %rbx,%rax; sub pos(%rip),%rax; cmp $96,%rax; ja 90f
    mov $1,%rax; jmp 99f
90: xor %eax,%eax
99: pop %r13; pop %r12; pop %rbx; ret
# ---- body prescan for interval analysis ----
scan_name_eq: # rsi p1 rdx l1 rcx p2 r8 l2 -> rax
    cmp %r8,%rdx; jne 9f; xor %rax,%rax
1:  cmp %rdx,%rax; jae 8f; mov (%rsi,%rax),%r9b; cmp %r9b,(%rcx,%rax); jne 9f
    inc %rax; jmp 1b
8:  mov $1,%rax; ret
9:  xor %eax,%eax; ret
scan_add_name: # rdi list(0 assign,1 let) rsi ptr rdx len
    cmp $0,%rdi; jne 1f
    mov scan_assign_count(%rip),%rcx; cmp $64,%rcx; jae 8f
    lea scan_assign_ptrs(%rip),%rax; mov %rsi,(%rax,%rcx,8)
    lea scan_assign_lens(%rip),%rax; mov %rdx,(%rax,%rcx,8)
    incq scan_assign_count(%rip); ret
1:  mov scan_let_count(%rip),%rcx; cmp $64,%rcx; jae 8f
    lea scan_let_ptrs(%rip),%rax; mov %rsi,(%rax,%rcx,8)
    lea scan_let_lens(%rip),%rax; mov %rdx,(%rax,%rcx,8)
    incq scan_let_count(%rip); ret
8:  movq $1,scan_overflow(%rip); ret
scan_skip: # rbx cursor -> rbx past ws/comments (clobbers rax,rcx)
1:  cmp endp(%rip),%rbx; jae 9f; movzbq (%rbx),%rcx
    cmp $32,%rcx; je 8f; cmp $9,%rcx; je 8f; cmp $10,%rcx; je 8f; cmp $13,%rcx; je 8f
    cmp $47,%rcx; jne 9f; cmpb $47,1(%rbx); jne 9f
2:  cmp endp(%rip),%rbx; jae 9f; cmpb $10,(%rbx); je 1b; inc %rbx; jmp 2b
8:  inc %rbx; jmp 1b
9:  ret
scan_ident_at: # rbx cursor -> rax ptr rdx len (0 if none), rbx unchanged
    mov %rbx,%rax; xor %rdx,%rdx
1:  lea (%rax,%rdx),%rcx; cmp endp(%rip),%rcx; jae 9f; mov (%rcx),%r8b
    push %rax; push %rdx; call isident; pop %rdx; pop %rax; jnc 9f
    inc %rdx; jmp 1b
9:  ret
scan_num_at: # rbx cursor -> rax value rdx 1 ok, rbx past number if ok
    push %r12; xor %r12,%r12; xor %rdx,%rdx
1:  cmp endp(%rip),%rbx; jae 9f; movzbq (%rbx),%rcx
    cmp $48,%rcx; jb 2f; cmp $57,%rcx; ja 2f
    sub $48,%rcx; movabs $922337203685477580,%rax; cmp %rax,%r12; ja die_literal; jb 71f; cmp $7,%rcx; ja die_literal; 71: imul $10,%r12; add %rcx,%r12; inc %rbx; mov $1,%rdx; jmp 1b
2:  cmp $224,%rcx; jne 9f; cmpb $167,1(%rbx); jne 9f
    movzbq 2(%rbx),%rcx; cmp $166,%rcx; jb 9f; cmp $175,%rcx; ja 9f
    sub $166,%rcx; movabs $922337203685477580,%rax; cmp %rax,%r12; ja die_literal; jb 71f; cmp $7,%rcx; ja die_literal; 71: imul $10,%r12; add %rcx,%r12; add $3,%rbx; mov $1,%rdx; jmp 1b
9:  mov %r12,%rax; pop %r12; ret
# scan_rhs_form: rbx after '=', name in scan_cur_ptr/len
# -> rax form 0 other 1 inc 2 dec 3 acc, rdx amount (inc/dec)
scan_rhs_form:
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    push %r12; push %r13; push %r14
    mov %rbx,%r12; call scan_skip
    call scan_ident_at; test %rdx,%rdx; jz 90f
    mov %rax,%rsi; mov scan_cur_ptr(%rip),%rcx; mov scan_cur_len(%rip),%r8
    push %rdx; call scan_name_eq; pop %rdx; test %rax,%rax; jz 90f
    add %rdx,%rbx; call scan_skip
    cmp endp(%rip),%rbx; jae 90f; movzbq (%rbx),%rax
    cmp $43,%rax; je 1f; cmp $45,%rax; jne 90f
1:  mov %rax,-8(%rbp); inc %rbx; xor %r13,%r13; mov $1,%r14
    cmpq $45,-8(%rbp); jne 2f; mov $-1,%r14
2:  call scan_skip; call scan_num_at; test %rdx,%rdx; jz 30f
    imul %r14,%rax; add %rax,%r13; call scan_skip
    cmp endp(%rip),%rbx; jae 90f; movzbq (%rbx),%rax
    cmp $59,%rax; je 20f
    cmp $43,%rax; je 21f; cmp $45,%rax; jne 90f
21: mov $1,%r14; cmp $45,%rax; jne 22f; mov $-1,%r14
22: inc %rbx; jmp 2b
20: cmp $0,%r13; jg 23f; jl 24f; jmp 90f
23: mov $1,%rax; mov %r13,%rdx; jmp 99f
24: mov $2,%rax; mov %r13,%rdx; neg %rdx; jmp 99f
30: cmpq $43,-8(%rbp); jne 90f
    mov $3,%rax; xor %edx,%edx; jmp 99f
90: xor %eax,%eax; xor %edx,%edx
99: mov %r12,%rbx; pop %r14; pop %r13; pop %r12; leave; ret
# scan_body: rdi ptr to '{' ; target in scan_target_ptr/len
scan_body:
    push %rbp; mov %rsp,%rbp; sub $96,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,%rbx; mov %rdi,scan_body_start(%rip)
    movq $0,scan_assign_count(%rip); movq $0,scan_let_count(%rip)
    movq $0,scan_has_call(%rip); movq $0,scan_has_borrow(%rip)
    movq $0,scan_has_arrwrite(%rip); movq $0,scan_has_deref(%rip)
    movq $0,scan_has_unsafe(%rip); movq $0,scan_overflow(%rip)
    movq $0,scan_has_breakcont(%rip)
    movq $0,scan_target_count(%rip); movq $0,scan_target_inc(%rip)
    movq $0,scan_target_dec(%rip); movq $0,scan_target_other(%rip)
    movq $0,scan_target_nested(%rip); movq $0,scan_target_acc(%rip)
    xor %r12,%r12; xor %r13,%r13; xor %r14,%r14
1:  call scan_skip; cmp endp(%rip),%rbx; jae 90f
    movzbq (%rbx),%rcx
    cmp $34,%rcx; je 80f
    cmp $123,%rcx; je 81f
    cmp $125,%rcx; je 82f
    cmp $38,%rcx; je 83f
    cmp $42,%rcx; je 84f
    mov %rcx,%r8; call isident; jnc 85f
    cmp $48,%rcx; jb 10f; cmp $57,%rcx; jbe 85f
10: # ident token
    call scan_ident_at; mov %rax,-8(%rbp); mov %rdx,-16(%rbp)
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx; mov %rax,-24(%rbp)
    lea (%rbx,%rdx),%rax; mov %rax,-32(%rbp)
    cmpq $71,-24(%rbp); je 1011f; cmpq $72,-24(%rbp); jne 1013f
1011: movq $1,scan_has_breakcont(%rip)
1013: cmpq $33,-24(%rbp); jne 1012f
    movq $1,scan_has_unsafe(%rip)
1012: cmpq $2,-24(%rbp); jne 11f
    # let: collect declared name (skip mut kw)
    mov -32(%rbp),%rbx; call scan_skip; call scan_ident_at
    test %rdx,%rdx; jz 11f
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    cmp $9,%rax; jne 101f
    lea (%rbx,%rdx),%rbx; call scan_skip; call scan_ident_at; test %rdx,%rdx; jz 11f
    mov %rax,%rcx
101: mov $1,%rdi; mov %rcx,%rsi; call scan_add_name
    mov -32(%rbp),%rbx
11: # lookahead char after ident
    mov -32(%rbp),%rbx; call scan_skip
    cmp endp(%rip),%rbx; jae 90f; movzbq (%rbx),%rcx
    cmp $40,%rcx; je 20f
    cmpq $0,-24(%rbp); jne 70f
    cmp $91,%rcx; je 21f
    cmp $61,%rcx; je 22f
    jmp 70f
20: cmpq $0,-24(%rbp); je 201f
    cmpq $38,-24(%rbp); je 202f # memcpy writes
    cmpq $24,-24(%rbp); jb 70f; cmpq $31,-24(%rbp); ja 70f
    cmpq $24,-24(%rbp); je 202f; cmpq $26,-24(%rbp); je 202f
    cmpq $28,-24(%rbp); jne 201f
202: movq $1,scan_has_unsafe(%rip)
201: movq $1,scan_has_call(%rip); jmp 70f
21: # ident [ ... ] = ?
    xor %r15,%r15
211: cmp endp(%rip),%rbx; jae 90f; movzbq (%rbx),%rcx
    cmp $34,%rcx; je 212f
    cmp $91,%rcx; jne 213f; inc %r15; jmp 214f
213: cmp $93,%rcx; jne 214f; dec %r15; test %r15,%r15; jnz 214f
    inc %rbx; call scan_skip
    cmp endp(%rip),%rbx; jae 90f; cmpb $61,(%rbx); jne 70f
    cmpb $61,1(%rbx); je 70f
    movq $1,scan_has_arrwrite(%rip)
    xor %rdi,%rdi; mov -8(%rbp),%rsi; mov -16(%rbp),%rdx; call scan_add_name
    mov -8(%rbp),%rsi; mov -16(%rbp),%rdx
    mov scan_target_ptr(%rip),%rcx; mov scan_target_len(%rip),%r8
    test %r8,%r8; jz 70f; call scan_name_eq; test %rax,%rax; jz 70f
    movq $1,scan_target_other(%rip); jmp 70f
212: inc %rbx
2121: cmp endp(%rip),%rbx; jae 90f; movzbq (%rbx),%rcx; inc %rbx
    cmp $92,%rcx; jne 2122f; inc %rbx; jmp 2121b
2122: cmp $34,%rcx; jne 2121b; jmp 211b
214: inc %rbx; jmp 211b
22: cmpb $61,1(%rbx); je 70f
    # assignment to ident
    xor %rdi,%rdi; mov -8(%rbp),%rsi; mov -16(%rbp),%rdx; call scan_add_name
    mov -8(%rbp),%rsi; mov -16(%rbp),%rdx
    mov scan_target_ptr(%rip),%rcx; mov scan_target_len(%rip),%r8
    test %r8,%r8; jz 70f; call scan_name_eq; test %rax,%rax; jz 70f
    incq scan_target_count(%rip)
    cmp $1,%r12; je 221f; movq $1,scan_target_nested(%rip)
221: mov -8(%rbp),%rax; mov %rax,scan_cur_ptr(%rip)
    mov -16(%rbp),%rax; mov %rax,scan_cur_len(%rip)
    lea 1(%rbx),%rbx; call scan_rhs_form
    cmp $1,%rax; je 222f; cmp $2,%rax; je 223f; cmp $3,%rax; je 224f
    movq $1,scan_target_other(%rip); jmp 70f
222: cmp $1,%r12; jne 70f; add %rdx,scan_target_inc(%rip); jmp 70f
223: cmp $1,%r12; jne 70f; add %rdx,scan_target_dec(%rip); jmp 70f
224: incq scan_target_acc(%rip); movq $1,scan_target_other(%rip); jmp 70f
70: mov -24(%rbp),%r13; mov -32(%rbp),%rbx; xor %r14,%r14; jmp 1b
80: # string
    inc %rbx
801: cmp endp(%rip),%rbx; jae 90f; movzbq (%rbx),%rcx; inc %rbx
    cmp $92,%rcx; jne 802f; inc %rbx; jmp 801b
802: cmp $34,%rcx; jne 801b
    xor %r13,%r13; jmp 1b
81: # {
    inc %r12
    lea scan_block_kind(%rip),%rax; movq $0,(%rax,%r12,8)
    cmp $1,%r12; je 811f
    cmp $4,%r13; je 812f; cmp $5,%r13; je 812f
    cmp $6,%r13; je 812f; cmp $15,%r13; jne 811f
812: lea scan_block_kind(%rip),%rax; movq $1,(%rax,%r12,8)
811: inc %rbx; xor %r13,%r13; mov $123,%r14; jmp 1b
82: dec %r12; inc %rbx; test %r12,%r12; jz 90f
    xor %r13,%r13; mov $125,%r14; jmp 1b
83: # & borrow
    movq $1,scan_has_borrow(%rip); inc %rbx; call scan_skip
    call scan_ident_at; test %rdx,%rdx; jz 1b
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    cmp $9,%rax; jne 831f
    lea (%rbx,%rdx),%rbx; call scan_skip; call scan_ident_at; test %rdx,%rdx; jz 1b
    mov %rax,%rcx
831: xor %rdi,%rdi; mov %rcx,%rsi; push %rcx; push %rdx; call scan_add_name; pop %rdx; pop %rcx
    mov %rcx,%rsi; mov scan_target_ptr(%rip),%rcx; mov scan_target_len(%rip),%r8
    test %r8,%r8; jz 1b; call scan_name_eq; test %rax,%rax; jz 1b
    movq $1,scan_target_other(%rip); jmp 1b
84: # * ident = deref assign?
    lea 1(%rbx),%rbx; call scan_skip; call scan_ident_at; test %rdx,%rdx; jz 85f
    lea (%rbx,%rdx),%rbx; call scan_skip
    cmp endp(%rip),%rbx; jae 90f; cmpb $61,(%rbx); jne 1b
    cmpb $61,1(%rbx); je 1b
    movq $1,scan_has_deref(%rip); jmp 1b
85: inc %rbx; xor %r13,%r13; jmp 1b
90: mov %rbx,scan_body_end(%rip)
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx; leave; ret
# while_peek: pos at cond, pos restored. Sets wp_* + legacy_idx/bound.
# wp_kind 1: x+k < bound(excl)  2: x > bound(excl lo) ; wp_idx -1 if none
while_peek:
    push %rbp; mov %rsp,%rbp; sub $96,%rsp
    push %rbx; push %r12; push %r13
    mov pos(%rip),%rax; mov %rax,-8(%rbp)
    movq $-1,wp_idx(%rip); movq $0,wp_kind(%rip); movq $0,wp_k(%rip)
    movq $-1,wp_y_idx(%rip); movq $0,wp_trip(%rip); movq $0,wp_flags(%rip)
    movq $0,wp_proven_add(%rip); movq $-1,legacy_idx(%rip); movq $0,legacy_bound(%rip)
    movq $0,wp_body_ptr(%rip)
    call peekident; test %rdx,%rdx; jz 90f
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    test %rax,%rax; jnz 90f
    mov %rcx,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,%rax; push %rdx; call findvaridx; pop %rdx
    cmp $0,%rax; jl 90f; mov %rax,-32(%rbp)
    lea moved_flags(%rip),%rcx; cmpq $0,(%rcx,%rax,8); jne 90f
    push %rdx; call varentry; pop %rdx
    cmpq $1,24(%rax); jne 90f
    add %rdx,pos(%rip)
    # optional + const
    call peekc; cmp $43,%rax; jne 10f
    incq pos(%rip); call scan_number; test %rdx,%rdx; jz 90f
    mov %rax,wp_k(%rip)
10: call peekc; mov %rax,-40(%rbp)
    cmp $60,%rax; je 11f; cmp $62,%rax; je 11f; jmp 90f
11: incq pos(%rip); xor %rbx,%rbx
    call peekc; cmp $61,%rax; jne 12f; incq pos(%rip); mov $1,%rbx
12: mov %rbx,-48(%rbp)
    # RHS const or ident
    call peekc; cmp $48,%rax; jb 20f; cmp $57,%rax; ja 20f
    call scan_number; test %rdx,%rdx; jz 90f; mov %rax,-56(%rbp)
    movq $-1,-64(%rbp); jmp 30f
20: cmp $45,%rax; jne 21f
    incq pos(%rip); call scan_number; test %rdx,%rdx; jz 90f
    neg %rax; mov %rax,-56(%rbp); movq $-1,-64(%rbp); jmp 30f
21: call peekident; test %rdx,%rdx; jz 90f
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    test %rax,%rax; jnz 90f
    mov %rcx,%rax; push %rdx; call findvaridx; pop %rdx
    cmp $0,%rax; jl 90f; mov %rax,-64(%rbp)
    lea moved_flags(%rip),%rcx; cmpq $0,(%rcx,%rax,8); jne 90f
    push %rdx; call varentry; pop %rdx
    cmpq $1,24(%rax); jne 90f
    add %rdx,pos(%rip)
    # rhs bound value from y interval (side depends on op)
    mov -64(%rbp),%rcx
    cmpq $60,-40(%rbp); jne 22f
    lea rng_flags(%rip),%rax; testq $2,(%rax,%rcx,8); jz 90f
    lea rng_hi(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,-56(%rbp); jmp 30f
22: lea rng_flags(%rip),%rax; testq $1,(%rax,%rcx,8); jz 90f
    lea rng_lo(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,-56(%rbp)
30: call peekc; cmp $123,%rax; jne 90f
    mov pos(%rip),%rax; mov %rax,wp_body_ptr(%rip)
    mov -32(%rbp),%rax; mov %rax,wp_idx(%rip)
    mov -64(%rbp),%rax; mov %rax,wp_y_idx(%rip)
    cmpq $60,-40(%rbp); jne 40f
    movq $1,wp_kind(%rip)
    mov -56(%rbp),%rax; sub wp_k(%rip),%rax; add -48(%rbp),%rax
    mov %rax,wp_bound(%rip); jmp 50f
40: cmpq $0,wp_k(%rip); jne 90f
    movq $2,wp_kind(%rip)
    mov -56(%rbp),%rax; sub -48(%rbp),%rax; mov %rax,wp_bound(%rip)
50: # legacy loop_idx pattern: ident < const, nonneg, decldepth
    cmpq $0,wp_k(%rip); jne 90f
    cmpq $60,-40(%rbp); jne 90f
    cmpq $0,-64(%rbp); jge 90f
    mov -32(%rbp),%rax
    lea nonneg(%rip),%rsi; cmpq $0,(%rsi,%rax,8); je 90f
    lea decldepth(%rip),%rsi; mov (%rsi,%rax,8),%rax
    mov while_depth(%rip),%rcx; cmp %rcx,%rax; jae 51f
    lea -1(%rcx),%rcx; cmp %rcx,%rax; jne 90f
51: mov wp_bound(%rip),%rax; test %rax,%rax; jz 90f
    mov -32(%rbp),%rax; mov %rax,legacy_idx(%rip)
    mov wp_bound(%rip),%rax; mov %rax,legacy_bound(%rip)
90: # locate body brace if not found (scan cond to '{' depth0)
    cmpq $0,wp_body_ptr(%rip); jne 99f
    mov -8(%rbp),%rbx; xor %r12,%r12
91: cmp endp(%rip),%rbx; jae 99f; movzbq (%rbx),%rcx
    cmp $34,%rcx; je 92f
    cmp $40,%rcx; je 93f; cmp $91,%rcx; je 93f
    cmp $41,%rcx; je 94f; cmp $93,%rcx; je 94f
    test %r12,%r12; jnz 95f
    cmp $123,%rcx; je 96f
    cmp $59,%rcx; je 99f; cmp $125,%rcx; je 99f
95: inc %rbx; jmp 91b
93: inc %r12; inc %rbx; jmp 91b
94: dec %r12; inc %rbx; jmp 91b
92: inc %rbx
921: cmp endp(%rip),%rbx; jae 99f; movzbq (%rbx),%rcx; inc %rbx
    cmp $92,%rcx; jne 922f; inc %rbx; jmp 921b
922: cmp $34,%rcx; jne 921b; jmp 91b
96: mov %rbx,wp_body_ptr(%rip)
99: mov -8(%rbp),%rax; mov %rax,pos(%rip)
    pop %r13; pop %r12; pop %rbx; leave; ret
# while_prepare: after while_peek, before cond parse.
# prescan body, compute body interval/trip/proven_add, push frame.
while_prepare:
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    push %rbx; push %r12
    # pre interval of wp var
    movq $0,wp_pre_flags(%rip)
    cmpq $0,wp_idx(%rip); jl 1f
    mov wp_idx(%rip),%rcx
    lea rng_lo(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,wp_pre_lo(%rip)
    lea rng_hi(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,wp_pre_hi(%rip)
    lea rng_flags(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,wp_pre_flags(%rip)
    mov wp_idx(%rip),%rax; call varentry
    mov (%rax),%rcx; mov %rcx,scan_target_ptr(%rip)
    mov 8(%rax),%rcx; mov %rcx,scan_target_len(%rip)
    jmp 2f
1:  movq $0,scan_target_ptr(%rip); movq $0,scan_target_len(%rip)
2:  cmpq $0,wp_body_ptr(%rip); je 3f
    mov wp_body_ptr(%rip),%rdi; call scan_body; jmp 4f
3:  movq $1,scan_overflow(%rip)
4:  # y assigned in body -> pattern invalid (bound not invariant)
    cmpq $0,wp_y_idx(%rip); jl 5f
    mov wp_y_idx(%rip),%rax; call varentry
    mov (%rax),%rsi; mov 8(%rax),%rdx
    xor %rbx,%rbx
41: cmp scan_assign_count(%rip),%rbx; jae 5f
    lea scan_assign_ptrs(%rip),%rax; mov (%rax,%rbx,8),%rcx
    lea scan_assign_lens(%rip),%rax; mov (%rax,%rbx,8),%r8
    push %rbx; push %rsi; push %rdx; call scan_name_eq
    pop %rdx; pop %rsi; pop %rbx; test %rax,%rax; jnz 42f
    inc %rbx; jmp 41b
42: movq $0,wp_kind(%rip); movq $-1,wp_idx(%rip)
5:  movq $0,wp_flags(%rip); movq $0,wp_trip(%rip); movq $0,wp_proven_add(%rip)
    cmpq $1,wp_kind(%rip); je 10f
    cmpq $2,wp_kind(%rip); je 20f
    jmp 30f
10: # x+k < bound: body hi=bound-1, lo=pre lo if only inc/none
    mov wp_bound(%rip),%rax; dec %rax; mov %rax,wp_hi(%rip); orq $2,wp_flags(%rip)
    cmpq $0,scan_target_other(%rip); jne 11f
    cmpq $0,scan_has_deref(%rip); jne 11f
    cmpq $0,scan_has_unsafe(%rip); jne 11f
    cmpq $0,scan_target_dec(%rip); jne 11f
    testq $1,wp_pre_flags(%rip); jz 11f
    mov wp_pre_lo(%rip),%rax; mov %rax,wp_lo(%rip); orq $1,wp_flags(%rip)
11: # trip: init lo, top inc>=1, no other/dec, no break/continue
    cmpq $0,scan_has_breakcont(%rip); jne 30f
    cmpq $0,scan_has_deref(%rip); jne 30f
    cmpq $0,scan_has_unsafe(%rip); jne 30f
    cmpq $0,scan_has_borrow(%rip); jne 30f
    cmpq $0,scan_target_other(%rip); jne 30f
    cmpq $0,scan_target_dec(%rip); jne 30f
    cmpq $0,scan_target_inc(%rip); je 30f
    testq $1,wp_pre_flags(%rip); jz 30f
    mov wp_bound(%rip),%rax; sub wp_pre_lo(%rip),%rax; jle 30f
    mov $2147483648,%rcx; cmp %rcx,%rax; ja 30f
    add scan_target_inc(%rip),%rax; dec %rax
    xor %edx,%edx; divq scan_target_inc(%rip); mov %rax,wp_trip(%rip)
    # proven add for cond x+k
    cmpq $0,wp_k(%rip); je 30f
    cmpq $0,scan_target_nested(%rip); jne 30f
    testq $2,wp_pre_flags(%rip); jz 30f
    mov wp_pre_hi(%rip),%rax; add wp_k(%rip),%rax
    movabs $4611686018427387904,%rcx; cmp %rcx,%rax; jg 30f
    mov wp_bound(%rip),%rax; dec %rax; add scan_target_inc(%rip),%rax; add wp_k(%rip),%rax
    cmp %rcx,%rax; jg 30f
    movq $1,wp_proven_add(%rip); jmp 30f
20: # x > bound: body lo=bound+1, hi=pre hi if only dec/none
    mov wp_bound(%rip),%rax; inc %rax; mov %rax,wp_lo(%rip); orq $1,wp_flags(%rip)
    cmpq $0,scan_target_other(%rip); jne 21f
    cmpq $0,scan_has_deref(%rip); jne 21f
    cmpq $0,scan_has_unsafe(%rip); jne 21f
    cmpq $0,scan_target_inc(%rip); jne 21f
    testq $2,wp_pre_flags(%rip); jz 21f
    mov wp_pre_hi(%rip),%rax; mov %rax,wp_hi(%rip); orq $2,wp_flags(%rip)
21: cmpq $0,scan_has_breakcont(%rip); jne 30f
    cmpq $0,scan_has_deref(%rip); jne 30f
    cmpq $0,scan_has_unsafe(%rip); jne 30f
    cmpq $0,scan_has_borrow(%rip); jne 30f
    cmpq $0,scan_target_other(%rip); jne 30f
    cmpq $0,scan_target_inc(%rip); jne 30f
    cmpq $0,scan_target_dec(%rip); je 30f
    testq $2,wp_pre_flags(%rip); jz 30f
    mov wp_pre_hi(%rip),%rax; sub wp_bound(%rip),%rax; jle 30f
    mov $2147483648,%rcx; cmp %rcx,%rax; ja 30f
    add scan_target_dec(%rip),%rax; dec %rax
    xor %edx,%edx; divq scan_target_dec(%rip); mov %rax,wp_trip(%rip)
30: # push frame at while_depth
    mov while_depth(%rip),%rbx; cmp $16,%rbx; jae 39f
    lea frame_trip(%rip),%rax; mov wp_trip(%rip),%rcx; mov %rcx,(%rax,%rbx,8)
    lea frame_body_start(%rip),%rax; mov scan_body_start(%rip),%rcx; mov %rcx,(%rax,%rbx,8)
    lea frame_body_end(%rip),%rax; mov scan_body_end(%rip),%rcx; mov %rcx,(%rax,%rbx,8)
    lea frame_cond_idx(%rip),%rax; mov wp_idx(%rip),%rcx; mov %rcx,(%rax,%rbx,8)
    lea frame_rng(%rip),%rdi; mov %rbx,%rax; imul $6144,%rax; add %rax,%rdi
    lea rng_lo(%rip),%rsi; mov $768,%rcx; cld; rep movsq
39: pop %r12; pop %rbx; leave; ret
# while_enter_body: after cond parse, before parse_block.
# kill assigned vars except wp var, set wp body interval.
while_enter_body:
    push %rbx; push %r12; push %r13
    cmpq $0,scan_overflow(%rip); jne 50f
    cmpq $0,scan_has_deref(%rip); jne 50f
    cmpq $0,scan_has_unsafe(%rip); jne 50f
    xor %rbx,%rbx
1:  cmp varcount(%rip),%rbx; jae 60f
    cmp wp_idx(%rip),%rbx; je 19f
    mov %rbx,%rax; call varentry; mov (%rax),%r12; mov 8(%rax),%r13
    xor %rcx,%rcx
11: cmp scan_assign_count(%rip),%rcx; jae 19f
    lea scan_assign_ptrs(%rip),%rax; mov (%rax,%rcx,8),%rsi
    lea scan_assign_lens(%rip),%rax; mov (%rax,%rcx,8),%rdx
    push %rcx; mov %r12,%rcx; mov %r13,%r8; call scan_name_eq; pop %rcx
    test %rax,%rax; jnz 12f; inc %rcx; jmp 11b
12: mov %rbx,%rax; call rng_kill_var
19: inc %rbx; jmp 1b
50: call rng_kill_all
60: cmpq $0,wp_idx(%rip); jl 69f
    mov wp_idx(%rip),%rcx
    lea rng_lo(%rip),%rax; mov wp_lo(%rip),%rdx; mov %rdx,(%rax,%rcx,8)
    lea rng_hi(%rip),%rax; mov wp_hi(%rip),%rdx; mov %rdx,(%rax,%rcx,8)
    lea rng_flags(%rip),%rax; mov wp_flags(%rip),%rdx; mov %rdx,(%rax,%rcx,8)
69: pop %r13; pop %r12; pop %rbx; ret
do_while:
    incq labelctr(%rip); mov labelctr(%rip),%rax; push %rax
    push loop_idx(%rip); push loop_bound(%rip); push loop_dirty(%rip)
    call while_peek; call while_prepare
    push legacy_idx(%rip); push legacy_bound(%rip); push wp_idx(%rip)
    push wp_proven_add(%rip); push wp_k(%rip)
    push wp_lo(%rip); push wp_hi(%rip); push wp_flags(%rip); push wp_body_ptr(%rip)
    push pos(%rip)
    call scan_cond_rotate; push %rax
    # stack: 0 rotate 8 cond 16 body 24 wpflags 32 wphi 40 wplo 48 wpk
    # 56 proven 64 wpidx 72 legbound 80 legidx 88 dirty 96 bound 104 idx 112 id
    cmpq $0,(%rsp); jne 74f
    mov 112(%rsp),%rax; lea s_Lloop(%rip),%rsi; call emitlabel; lea s_colon(%rip),%rsi; call emits
74: mov 112(%rsp),%rax; mov %rax,cond_label(%rip); lea s_Lend(%rip),%rax; mov %rax,cond_prefix(%rip)
    movq $0,cond_positive(%rip)
    cmpq $0,56(%rsp); je 741f
    mov 64(%rsp),%rax; inc %rax; mov %rax,cond_proven_idx(%rip)
    mov 48(%rsp),%rax; mov %rax,cond_proven_const(%rip)
741: movq $1,cond_armed(%rip); movq $0,cond_done(%rip)
    call parse_expr; movq $0,cond_armed(%rip); movq $0,cond_proven_idx(%rip)
    cmpq $2,expr_type(%rip); jne die_type
    cmpq $0,cond_done(%rip); jne 8f
    lea s_testje(%rip),%rsi; call emits; mov 112(%rsp),%rax; lea s_Lend(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
8:  cmpq $0,(%rsp); je 75f
    mov 112(%rsp),%rax; lea s_Lloop(%rip),%rsi; call emitlabel; lea s_colon(%rip),%rsi; call emits
75: mov 80(%rsp),%rax; mov %rax,loop_idx(%rip)
    mov 72(%rsp),%rax; mov %rax,loop_bound(%rip); movq $0,loop_dirty(%rip)
    # re-prescan body (cond inline calls may clobber scan/wp globals)
    mov 64(%rsp),%rax; mov %rax,wp_idx(%rip)
    mov 40(%rsp),%rax; mov %rax,wp_lo(%rip)
    mov 32(%rsp),%rax; mov %rax,wp_hi(%rip)
    mov 24(%rsp),%rax; mov %rax,wp_flags(%rip)
    cmpq $0,wp_idx(%rip); jl 751f
    mov wp_idx(%rip),%rax; call varentry
    mov (%rax),%rcx; mov %rcx,scan_target_ptr(%rip)
    mov 8(%rax),%rcx; mov %rcx,scan_target_len(%rip); jmp 752f
751: movq $0,scan_target_ptr(%rip); movq $0,scan_target_len(%rip)
752: cmpq $0,16(%rsp); je 753f
    mov 16(%rsp),%rdi; call scan_body; jmp 754f
753: movq $1,scan_overflow(%rip)
754: call while_enter_body
    push loop_id(%rip); push loop_rotate(%rip)
    push loop_defer_base(%rip); push loop_cont_used(%rip)
    mov 144(%rsp),%rax; mov %rax,loop_id(%rip)
    mov 32(%rsp),%rax; mov %rax,loop_rotate(%rip)
    mov defer_count(%rip),%rax; mov %rax,loop_defer_base(%rip)
    movq $0,loop_cont_used(%rip)
    call cfg_loop_push
    incq while_depth(%rip); call parse_block; decq while_depth(%rip)
    mov loop_cont_used(%rip),%rax; mov %rax,loop_cont_pending(%rip)
    pop loop_cont_used(%rip); pop loop_defer_base(%rip)
    pop loop_rotate(%rip); pop loop_id(%rip)
    call cfg_loop_finish
    mov 64(%rsp),%rax; call rng_kill_var
    cmpq $0,(%rsp); je 76f
    cmpq $0,loop_cont_pending(%rip); je 762f
    mov 112(%rsp),%rax; lea s_Lcont(%rip),%rsi; call emitlabel; lea s_colon(%rip),%rsi; call emits
762: push pos(%rip)
    mov 96(%rsp),%rax; mov %rax,loop_dirty(%rip)
    mov 104(%rsp),%rax; mov %rax,loop_bound(%rip)
    mov 112(%rsp),%rax; mov %rax,loop_idx(%rip)
    mov 16(%rsp),%rax; mov %rax,pos(%rip)
    mov 120(%rsp),%rax; mov %rax,cond_label(%rip)
    lea s_Lloop(%rip),%rax; mov %rax,cond_prefix(%rip)
    movq $1,cond_positive(%rip)
    cmpq $0,64(%rsp); je 761f
    mov 72(%rsp),%rax; inc %rax; mov %rax,cond_proven_idx(%rip)
    mov 56(%rsp),%rax; mov %rax,cond_proven_const(%rip)
761: movq $1,cond_armed(%rip); movq $0,cond_done(%rip)
    call parse_expr; movq $0,cond_armed(%rip); movq $0,cond_positive(%rip)
    movq $0,cond_proven_idx(%rip)
    cmpq $0,cond_done(%rip); jne 77f
    lea s_testjne(%rip),%rsi; call emits
    mov 120(%rsp),%rax; lea s_Lloop(%rip),%rsi; call emitlabel
    lea s_nl(%rip),%rsi; call emits
77: pop %rax; mov %rax,pos(%rip); jmp 78f
76: lea s_jmp(%rip),%rsi; call emits; mov 112(%rsp),%rax; lea s_Lloop(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
78: add $72,%rsp
    pop %rax; pop %rax
    pop %rax; mov %rax,loop_dirty(%rip)
    pop %rax; mov %rax,loop_bound(%rip)
    pop %rax; mov %rax,loop_idx(%rip)
    cmpq $0,loop_idx(%rip); jl 81f; movq $1,loop_dirty(%rip)
81: pop %rax; lea s_Lend(%rip),%rsi; call emitlabel; lea s_colon(%rip),%rsi; call emits; ret
varentry2_idx: # idx at 16(%rsp) in caller peek (after push rdx: 24) -> entry
    mov 32(%rsp),%rax; jmp varentry

# expressions: result rax. const_valid/const_val track compile-time constants
# for folding; r15 is the reserved expression temp (temp_depth guards nesting).
clear_const:
    movq $0,const_valid(%rip); movq $0,expr_flags(%rip)
    movq $0,s46_lit(%rip); ret
set_const: # rax=value
    mov %rax,const_val(%rip); movq $1,const_valid(%rip)
    movq $1,s46_lit(%rip); mov %rax,s46_litval(%rip)
    mov %rax,expr_lo(%rip); mov %rax,expr_hi(%rip); movq $3,expr_flags(%rip); ret
imm_fits: # const_val fits imm32? -> rax
    mov const_val(%rip),%rax; cltq; cmp const_val(%rip),%rax; sete %al; movzbq %al,%rax; ret
emit_snum: # rax signed
    test %rax,%rax; jns emitnum
    push %rax; lea s_minus(%rip),%rsi; call emits; pop %rax; neg %rax; jmp emitnum
emit_fold_mov: # rax=value -> mov $v,%rax ; sets const
    push %rax; lea s_movimm(%rip),%rsi; call emits; pop %rax; push %rax
    call emit_snum; lea s_immend(%rip),%rsi; call emits; pop %rax; jmp set_const
rhs_var: # rdi=mode(0 add,1 mul,2 cmp) rsi=op_len -> rax slot or 0 (pos restored on fail)
    push %rbx; push %r12; push %r13; push %r14
    mov %rdi,%rbx; mov pos(%rip),%r12; add %rsi,pos(%rip)
    call peekident; test %rdx,%rdx; jz 9f
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    test %rax,%rax; jnz 9f
    mov %rcx,%rax; push %rdx; push %rcx; call findvaridx; mov %rax,rhs_idx(%rip); pop %rax; pop %rdx
    cmpq $0,rhs_idx(%rip); jl 9f
    mov rhs_idx(%rip),%rcx; lea moved_flags(%rip),%rsi
    cmpq $0,(%rsi,%rcx,8); jne 9f
    push %rax; push %rdx; mov rhs_idx(%rip),%rax; call varentry; mov %rax,%r13; pop %rdx; pop %rax
    cmpq $11,24(%r13); je 20f; cmpq $12,24(%r13); je 20f
    push %rdx; call findvar; pop %rdx
    test %rax,%rax; jz 9f; mov %rax,%r14
    push %rdx; call var_is_i64_slot; pop %rdx; test %rax,%rax; jz 9f
    add %rdx,pos(%rip)
    call peekc; cmp $40,%rax; je 9f
    cmp $0,%rbx; jne 1f
    cmp $42,%rax; je 9f; cmp $47,%rax; je 9f; cmp $37,%rax; je 9f; jmp 8f
1:  cmp $2,%rbx; jne 8f
    cmp $43,%rax; je 9f; cmp $45,%rax; je 9f; cmp $42,%rax; je 9f
    cmp $47,%rax; je 9f; cmp $37,%rax; je 9f
8:  mov %r14,%rax; jmp 10f
20: # field of &Struct var in register: v.field i64
    mov 16(%r13),%r14; cmp $1,%r14; jb 9f; cmp $6,%r14; ja 9f
    mov rhs_idx(%rip),%rax; lea moved_flags(%rip),%rcx
    cmpq $0,(%rcx,%rax,8); jne 9f
    add %rdx,pos(%rip)
    call peekc; cmp $46,%rax; jne 9f
    incq pos(%rip)
    call peekident; test %rdx,%rdx; jz 9f
    push %rax; push %rdx
    mov 40(%r13),%rax; call struct_entry
    pop %rdx; pop %rsi; call find_member; cmp $0,%rax; jl 9f
    cmpq $1,member_type(%rip); jne 9f
    mov pos(%rip),%rax; add %rdx,%rax; mov %rax,pos(%rip)
    call peekc; cmp $40,%rax; je 9f
    cmp $0,%rbx; jne 21f
    cmp $42,%rax; je 9f; cmp $47,%rax; je 9f; cmp $37,%rax; je 9f; jmp 28f
21: cmp $2,%rbx; jne 28f
    cmp $43,%rax; je 9f; cmp $45,%rax; je 9f; cmp $42,%rax; je 9f
    cmp $47,%rax; je 9f; cmp $37,%rax; je 9f
28: movq $-1,rhs_idx(%rip)
    mov %r14,%rax; imul $100,%rax; add member_off(%rip),%rax; add $10000,%rax
    jmp 10f
9:  mov %r12,pos(%rip); xor %eax,%eax
10: pop %r14; pop %r13; pop %r12; pop %rbx; ret
rhs_call: # rsi=op_len -> rax 1 if RHS is a call (pos restored)
    push %r12; mov pos(%rip),%r12; add %rsi,pos(%rip)
    call peekident; test %rdx,%rdx; jz 9f
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    test %rax,%rax; jz 1f; cmp $10,%rax; jne 9f
1:  add %rdx,pos(%rip); call peekc; cmp $40,%rax; je 2f; cmp $91,%rax; jne 9f
2:  mov $1,%rax; jmp 10f
9:  xor %eax,%eax
10: mov %r12,pos(%rip); pop %r12; ret
peek_cmp_op: # -> rax 1 if a comparison operator follows
    call skip; mov pos(%rip),%rax; cmp endp(%rip),%rax; jae 9f
    movzbq (%rax),%rcx
    cmp $60,%rcx; je 8f; cmp $62,%rcx; je 8f
    cmp $61,%rcx; je 1f; cmp $33,%rcx; jne 9f
1:  cmpb $61,1(%rax); jne 9f
8:  mov $1,%rax; ret
9:  xor %eax,%eax; ret
emit_cmov_src: # cmov_kind 1 const in rcx (mov preserves flags) / 2 var slot
    cmpq $1,cmov_kind(%rip); jne 1f
    lea s_movimm_rcx(%rip),%rsi; call emits
    mov cmov_val(%rip),%rax; call emit_snum
    lea s_immend_rcx(%rip),%rsi; jmp emits
1:  ret
emit_cmov_tail: # after cmov<cc> string: src operand, dst operand
    cmpq $1,cmov_kind(%rip); jne 1f
    lea s_rcx_only(%rip),%rsi; call emits; jmp 2f
1:  mov cmov_val(%rip),%rax; call emit_var_operand
2:  lea s_comma(%rip),%rsi; call emits
    mov cmov_dst(%rip),%rax; call emit_var_operand
    lea s_nl(%rip),%rsi; jmp emits
emit_cmov_cc: # rdi op, rsi has_eq: cmov on true condition
    push %rdi; push %rsi; call emit_cmov_src; pop %rsi; pop %rdi
    cmp $61,%rdi; je 20f; cmp $33,%rdi; je 21f; cmp $60,%rdi; je 22f
    test %rsi,%rsi; jnz 24f; lea s_cmovg(%rip),%rsi; jmp 30f
24: lea s_cmovge(%rip),%rsi; jmp 30f
20: lea s_cmove(%rip),%rsi; jmp 30f
21: lea s_cmovne(%rip),%rsi; jmp 30f
22: test %rsi,%rsi; jnz 23f; lea s_cmovl(%rip),%rsi; jmp 30f
23: lea s_cmovle(%rip),%rsi
30: call emits; jmp emit_cmov_tail
emit_cmov_ne: # test %rax already emitted: cmovne src,dst
    call emit_cmov_src
    lea s_cmovne(%rip),%rsi; call emits; jmp emit_cmov_tail
emit_cmov_always: # unconditional mov src,dst (const-true cond)
    cmpq $1,cmov_kind(%rip); jne 1f
    lea s_movimm(%rip),%rsi; call emits
    mov cmov_val(%rip),%rax; call emit_snum
    lea s_comma(%rip),%rsi; call emits; jmp 2f
1:  lea s_mov(%rip),%rsi; call emits
    mov cmov_val(%rip),%rax; call emit_var_operand
    lea s_comma(%rip),%rsi; call emits
2:  mov cmov_dst(%rip),%rax; call emit_var_operand
    lea s_nl(%rip),%rsi; jmp emits
cond_proven: # rdi op, rsi has_eq; cp_* intervals -> rax 0 unknown 1 true 2 false
    cmpq $3,cp_lf(%rip); jne 90f
    cmpq $3,cp_rf(%rip); jne 90f
    cmp $60,%rdi; je 10f
    cmp $62,%rdi; je 20f
    cmp $61,%rdi; je 30f
    cmp $33,%rdi; je 40f
    jmp 90f
10: test %rsi,%rsi; jnz 11f # l < r
    mov cp_lhi(%rip),%rax; cmp cp_rlo(%rip),%rax; jl 91f
    mov cp_llo(%rip),%rax; cmp cp_rhi(%rip),%rax; jge 92f
    jmp 90f
11: mov cp_lhi(%rip),%rax; cmp cp_rlo(%rip),%rax; jle 91f # l <= r
    mov cp_llo(%rip),%rax; cmp cp_rhi(%rip),%rax; jg 92f
    jmp 90f
20: test %rsi,%rsi; jnz 21f # l > r
    mov cp_llo(%rip),%rax; cmp cp_rhi(%rip),%rax; jg 91f
    mov cp_lhi(%rip),%rax; cmp cp_rlo(%rip),%rax; jle 92f
    jmp 90f
21: mov cp_llo(%rip),%rax; cmp cp_rhi(%rip),%rax; jge 91f # l >= r
    mov cp_lhi(%rip),%rax; cmp cp_rlo(%rip),%rax; jl 92f
    jmp 90f
30: mov cp_lhi(%rip),%rax; cmp cp_rlo(%rip),%rax; jl 92f # l == r
    mov cp_rhi(%rip),%rax; cmp cp_llo(%rip),%rax; jl 92f
    mov cp_llo(%rip),%rax; cmp cp_lhi(%rip),%rax; jne 90f
    mov cp_rlo(%rip),%rax; cmp cp_rhi(%rip),%rax; jne 90f
    cmp cp_llo(%rip),%rax; je 91f
    jmp 90f
40: mov cp_lhi(%rip),%rax; cmp cp_rlo(%rip),%rax; jl 91f # l != r
    mov cp_rhi(%rip),%rax; cmp cp_llo(%rip),%rax; jl 91f
    mov cp_llo(%rip),%rax; cmp cp_lhi(%rip),%rax; jne 90f
    mov cp_rlo(%rip),%rax; cmp cp_rhi(%rip),%rax; jne 90f
    cmp cp_llo(%rip),%rax; je 92f
90: xor %eax,%eax; ret
91: mov $1,%rax; ret
92: mov $2,%rax; ret
try_cond_fold: # rdi op, rsi has_eq, cp_* set -> rax proven 0/1/2
    # step21 hot only; caller checked cond armed, no cmov, simple LHS,
    # no chained comparison. On proven: truncate LHS emit, emit jmp
    # to cond label iff branch direction requires it, set cond_done.
    cmpq $0,hot_depth(%rip); je 90f
    call cond_proven; test %rax,%rax; jz 90f
    push %rax
    mov cp_trunc_flush(%rip),%rax; cmp flushctr(%rip),%rax; jne 1f
    mov cp_trunc_out(%rip),%rax; mov %rax,outpos(%rip)
1:  movq $1,cond_done(%rip)
    pop %rax; push %rax
    cmpq $0,cond_positive(%rip); je 2f
    cmp $1,%rax; je 3f; jmp 4f
2:  cmp $2,%rax; jne 4f
3:  lea s_jmp(%rip),%rsi; call emits
    mov cond_label(%rip),%rax; mov cond_prefix(%rip),%rsi; call emitlabel
    lea s_nl(%rip),%rsi; call emits
4:  pop %rax; ret
90: xor %eax,%eax; ret
emit_cond_jump: # jump for cmp op in rdi, has_eq rsi, to cond label
    cmpq $0,cmov_active(%rip); jne emit_cmov_cc
    cmpq $0,cond_positive(%rip); je 10f
    cmp $61,%rdi; je 50f; cmp $33,%rdi; je 51f; cmp $60,%rdi; je 52f
    test %rsi,%rsi; jnz 54f; lea s_jg(%rip),%rsi; jmp 30f
54: lea s_jge(%rip),%rsi; jmp 30f
50: lea s_je(%rip),%rsi; jmp 30f
51: lea s_jne(%rip),%rsi; jmp 30f
52: test %rsi,%rsi; jnz 53f; lea s_jl(%rip),%rsi; jmp 30f
53: lea s_jle(%rip),%rsi; jmp 30f
10: cmp $61,%rdi; je 20f; cmp $33,%rdi; je 21f; cmp $60,%rdi; je 22f
    test %rsi,%rsi; jnz 24f; lea s_jle(%rip),%rsi; jmp 30f
24: lea s_jl(%rip),%rsi; jmp 30f
20: lea s_jne(%rip),%rsi; jmp 30f
21: lea s_je(%rip),%rsi; jmp 30f
22: test %rsi,%rsi; jnz 23f; lea s_jge(%rip),%rsi; jmp 30f
23: lea s_jg(%rip),%rsi
30: call emits; mov cond_label(%rip),%rax; mov cond_prefix(%rip),%rsi
    call emitlabel; lea s_nl(%rip),%rsi; jmp emits
emit_setcc: # rdi op, rsi has_eq
    cmp $61,%rdi; je 20f; cmp $33,%rdi; je 21f; cmp $60,%rdi; je 22f
    test %rsi,%rsi; jnz 24f; lea s_setg(%rip),%rsi; jmp 30f
24: lea s_setge(%rip),%rsi; jmp 30f
20: lea s_sete(%rip),%rsi; jmp 30f
21: lea s_setne(%rip),%rsi; jmp 30f
22: test %rsi,%rsi; jnz 23f; lea s_setl(%rip),%rsi; jmp 30f
23: lea s_setle(%rip),%rsi
30: call emits; lea s_movzb(%rip),%rsi; jmp emits
emit_usetcc: # rdi op, rsi has_eq; unsigned (raw ptr compare)
    cmp $61,%rdi; je 20f; cmp $33,%rdi; je 21f; cmp $60,%rdi; je 22f
    test %rsi,%rsi; jnz 24f; lea s_seta(%rip),%rsi; jmp 30f
24: lea s_setae(%rip),%rsi; jmp 30f
20: lea s_sete(%rip),%rsi; jmp 30f
21: lea s_setne(%rip),%rsi; jmp 30f
22: test %rsi,%rsi; jnz 23f; lea s_setb(%rip),%rsi; jmp 30f
23: lea s_setbe(%rip),%rsi
30: call emits; lea s_movzb(%rip),%rsi; jmp emits
emit_ucmov_cc: # rdi op, rsi has_eq: unsigned cmov on true condition
    push %rdi; push %rsi; call emit_cmov_src; pop %rsi; pop %rdi
    cmp $61,%rdi; je 20f; cmp $33,%rdi; je 21f; cmp $60,%rdi; je 22f
    test %rsi,%rsi; jnz 24f; lea s_cmova(%rip),%rsi; jmp 30f
24: lea s_cmovae(%rip),%rsi; jmp 30f
20: lea s_cmove(%rip),%rsi; jmp 30f
21: lea s_cmovne(%rip),%rsi; jmp 30f
22: test %rsi,%rsi; jnz 23f; lea s_cmovb(%rip),%rsi; jmp 30f
23: lea s_cmovbe(%rip),%rsi
30: call emits; jmp emit_cmov_tail
emit_ucond_jump: # unsigned jump for cmp op in rdi, has_eq rsi
    cmpq $0,cmov_active(%rip); jne emit_ucmov_cc
    cmpq $0,cond_positive(%rip); je 10f
    cmp $61,%rdi; je 50f; cmp $33,%rdi; je 51f; cmp $60,%rdi; je 52f
    test %rsi,%rsi; jnz 54f; lea s_ja(%rip),%rsi; jmp 30f
54: lea s_jae(%rip),%rsi; jmp 30f
50: lea s_je(%rip),%rsi; jmp 30f
51: lea s_jne(%rip),%rsi; jmp 30f
52: test %rsi,%rsi; jnz 53f; lea s_jb(%rip),%rsi; jmp 30f
53: lea s_jbe(%rip),%rsi; jmp 30f
10: cmp $61,%rdi; je 20f; cmp $33,%rdi; je 21f; cmp $60,%rdi; je 22f
    test %rsi,%rsi; jnz 24f; lea s_jbe(%rip),%rsi; jmp 30f
24: lea s_jb(%rip),%rsi; jmp 30f
20: lea s_jne(%rip),%rsi; jmp 30f
21: lea s_je(%rip),%rsi; jmp 30f
22: test %rsi,%rsi; jnz 23f; lea s_jae(%rip),%rsi; jmp 30f
23: lea s_ja(%rip),%rsi
30: call emits; mov cond_label(%rip),%rax; mov cond_prefix(%rip),%rsi
    call emitlabel; lea s_nl(%rip),%rsi; jmp emits
emit_fsetcc: # rdi op, rsi has_eq; ucomisd flags set, NaN unordered
    cmp $61,%rdi; je 20f; cmp $33,%rdi; je 21f; cmp $60,%rdi; je 22f
    test %rsi,%rsi; jnz 24f; lea s_fseta(%rip),%rsi; jmp 30f
24: lea s_fsetae(%rip),%rsi; jmp 30f
20: lea s_fsete(%rip),%rsi; jmp 30f
21: lea s_fsetne(%rip),%rsi; jmp 30f
22: test %rsi,%rsi; jnz 23f; lea s_fsetb(%rip),%rsi; jmp 30f
23: lea s_fsetbe(%rip),%rsi
30: jmp emits

pow2_k: # const_val -> rax k if const_val == 2^k, k in 1..31, else -1
    mov const_val(%rip),%rax; cmp $2,%rax; jl 9f
    bsr %rax,%rcx; cmp $31,%rcx; ja 9f
    mov $1,%rdx; shl %cl,%rdx; cmp %rax,%rdx; jne 9f
    mov %rcx,%rax; ret
9:  mov $-1,%rax; ret
peek_lhs_var: # rdi mode -> rax slot if LHS is exactly a var followed by this level's op
    push %rbx; push %r12; push %r13; push %r14
    mov %rdi,%rbx; mov pos(%rip),%r12
    call peekident; test %rdx,%rdx; jz 9f
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    test %rax,%rax; jnz 9f
    mov %rcx,%rax; push %rdx; push %rcx; call findvaridx; mov %rax,lhs_idx(%rip); pop %rax; pop %rdx
    cmpq $0,lhs_idx(%rip); jl 9f
    mov lhs_idx(%rip),%rcx; lea moved_flags(%rip),%rsi
    cmpq $0,(%rsi,%rcx,8); jne 9f
    cmp $2,%rbx; jne 20f
    push %rax; push %rdx; mov lhs_idx(%rip),%rax; call varentry; mov %rax,%r14; pop %rdx; pop %rax
    cmpq $11,24(%r14); je 21f; cmpq $12,24(%r14); jne 20f
21: mov 16(%r14),%r13; cmp $1,%r13; jb 9f; cmp $6,%r13; ja 9f
    mov lhs_idx(%rip),%rax; lea moved_flags(%rip),%rcx
    cmpq $0,(%rcx,%rax,8); jne 9f
    add %rdx,pos(%rip)
    call peekc; cmp $46,%rax; jne 9f
    incq pos(%rip)
    call peekident; test %rdx,%rdx; jz 9f
    push %rax; push %rdx
    mov 40(%r14),%rax; call struct_entry
    pop %rdx; pop %rsi; call find_member; cmp $0,%rax; jl 9f
    cmpq $1,member_type(%rip); jne 9f
    add %rdx,pos(%rip)
    call peek_cmp_op; test %rax,%rax; jz 9f
    movq $-1,lhs_idx(%rip)
    mov %r13,%rax; imul $100,%rax; add member_off(%rip),%rax; add $10000,%rax
    jmp 10f
20: push %rdx; call findvar; pop %rdx
    test %rax,%rax; jz 9f; mov %rax,%r13
    push %rdx; call var_is_i64_slot; pop %rdx; test %rax,%rax; jz 9f
    add %rdx,pos(%rip)
    cmp $2,%rbx; je 5f
    call peekc
    cmp $0,%rbx; jne 1f
    cmp $43,%rax; je 8f; cmp $45,%rax; je 8f; jmp 9f
1:  cmp $42,%rax; je 8f; cmp $47,%rax; je 8f; cmp $37,%rax; je 8f; jmp 9f
5:  call peek_cmp_op; test %rax,%rax; jz 9f
8:  mov %r13,%rax; jmp 10f
9:  xor %eax,%eax
10: mov %r12,pos(%rip); pop %r14; pop %r13; pop %r12; pop %rbx; ret
emit_mod_fast: # step21 hot x%var: rcx=divisor rax=x, pow2 fast path
    incq labelctr(%rip); push labelctr(%rip)
    lea s_modfast1(%rip),%rsi; call emits
    mov (%rsp),%rax; lea s_Lmod(%rip),%rsi; call emitlabel
    lea s_modfast2(%rip),%rsi; call emits
    mov (%rsp),%rax; lea s_Lmod(%rip),%rsi; call emitlabel
    lea s_modfast3(%rip),%rsi; call emits
    mov (%rsp),%rax; lea s_Lmodend(%rip),%rsi; call emitlabel
    lea s_nl(%rip),%rsi; call emits
    mov (%rsp),%rax; lea s_Lmod(%rip),%rsi; call emitlabel
    lea s_colon_nl(%rip),%rsi; call emits
    lea s_mod(%rip),%rsi; call emits
    pop %rax; lea s_Lmodend(%rip),%rsi; call emitlabel
    lea s_colon_nl(%rip),%rsi; jmp emits
parse_expr:
    incq parse_depth(%rip); cmpq $256,parse_depth(%rip); ja die_depth
    call parse_cmp; decq parse_depth(%rip); ret
parse_cmp:
    push %rbp; mov %rsp,%rbp; sub $176,%rsp
    mov $2,%rdi; call peek_lhs_var; mov %rax,-80(%rbp); movq $1,-88(%rbp)
    mov cond_armed(%rip),%rax; mov %rax,-8(%rbp); movq $0,cond_armed(%rip)
    mov outpos(%rip),%rax; mov %rax,-16(%rbp)
    mov flushctr(%rip),%rax; mov %rax,-24(%rbp)
    mov fdest(%rip),%rax; mov %rax,-128(%rbp); movq $-1,-136(%rbp)
    movq $0,-168(%rbp)
    cmpq $0,-128(%rbp); je 4011f
    mov -128(%rbp),%rax; dec %rax; mov %rax,-136(%rbp)
    mov -128(%rbp),%rax; mov %rax,fdest(%rip); movq $0,fdest_done(%rip)
    jmp 4010f
4011: mov $2,%rdi; call peek_f64_xmm_var; cmp $0,%rax; jl 4012f
    mov %rax,-136(%rbp); inc %rax; mov %rax,fdest(%rip); movq $0,fdest_done(%rip)
    jmp 4010f
4012: movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    call falloc_scratch; mov %rax,-136(%rbp); cmp $0,%rax; jl 4010f
    movq $1,-168(%rbp)
    inc %rax; mov %rax,fdest(%rip)
4010: call parse_add
    mov fdest_done(%rip),%rax; mov %rax,-144(%rbp)
    mov expr_type(%rip),%rax; mov %rax,-96(%rbp)
    mov expr_aux(%rip),%rax; mov %rax,-176(%rbp)
    mov const_valid(%rip),%rax; mov %rax,-32(%rbp)
    mov const_val(%rip),%rax; mov %rax,-40(%rbp)
    mov expr_lo(%rip),%rax; mov %rax,-104(%rbp)
    mov expr_hi(%rip),%rax; mov %rax,-112(%rbp)
    mov expr_flags(%rip),%rax; mov %rax,-120(%rbp)
pc_loop:
1:  call skip; mov pos(%rip),%rax; cmp endp(%rip),%rax; jae 90f
    movzbq (%rax),%rcx; xor %rdx,%rdx
    cmp $61,%rcx; je 2f; cmp $33,%rcx; je 2f; cmp $60,%rcx; je 3f; cmp $62,%rcx; je 3f; jmp 90f
2:  cmpb $61,1(%rax); jne 90f; mov $2,%rdx; jmp 4f
3:  cmpb $61,1(%rax); jne 4f; mov $1,%rdx
4:  mov %rcx,-48(%rbp); mov %rdx,-56(%rbp)
    cmpq $38,-96(%rbp); jb pc_no_s46; cmpq $48,-96(%rbp); jbe pc_s46
pc_no_s46:
    cmpq $36,-96(%rbp); je pc_ptr
    cmpq $37,-96(%rbp); je pc_ptr
    cmpq $28,-96(%rbp); je 403f
    cmpq $6,-96(%rbp); jae die_type
    cmp $60,%rcx; je 401f; cmp $62,%rcx; jne 402f
401: cmpq $1,-96(%rbp); jne die_type
402: jmp 404f
403: cmpq $0,-136(%rbp); jl 4030f
    cmpq $0,-144(%rbp); jne 4033f
    mov -136(%rbp),%rdi; call emit_movq_rax_xmm; jmp 4033f
4030: lea s_push(%rip),%rsi; call emits
4033: mov -56(%rbp),%rax; test %rax,%rax; jz 4031f; addq $2,pos(%rip); jmp 4032f
4031: incq pos(%rip)
4032: movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    call falloc_scratch; mov %rax,-152(%rbp); cmp $0,%rax; jl 4034f
    inc %rax; mov %rax,fdest(%rip)
4034: call parse_add
    mov fdest_done(%rip),%rax; mov %rax,-160(%rbp)
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    cmpq $28,expr_type(%rip); jne die_type
    cmpq $0,-152(%rbp); jl 4035f; cmpq $0,-160(%rbp); jne 4035f
    mov -152(%rbp),%rdi; call emit_movq_rax_xmm
4035: cmpq $0,-136(%rbp); jl 4040f
    cmpq $0,-152(%rbp); jl 4041f
    lea s_ucomisd(%rip),%rsi; call emits
    mov -152(%rbp),%rax; call emit_xmm_reg; lea s_comma(%rip),%rsi; call emits
    mov -136(%rbp),%rax; call emit_xmm_reg; lea s_nl(%rip),%rsi; call emits
    jmp 4042f
4041: lea s_push(%rip),%rsi; call emits
    lea s_ucomisd(%rip),%rsi; call emits
    lea s_rsp_mem_comma(%rip),%rsi; call emits
    mov -136(%rbp),%rax; call emit_xmm_reg; lea s_nl(%rip),%rsi; call emits
    lea s_lea8_rsp(%rip),%rsi; call emits; jmp 4042f
4040: lea s_fcmp(%rip),%rsi; call emits
4042: cmpq $0,-8(%rbp); je 4043f; cmpq $0,cmov_active(%rip); jne 4043f
    call peek_cmp_op; test %rax,%rax; jnz 4043f
    movq $0,-8(%rbp); movq $1,cond_done(%rip)
    mov -48(%rbp),%rdi; mov -56(%rbp),%rsi; call emit_fcond_jump; jmp 4044f
4043: mov -48(%rbp),%rdi; mov -56(%rbp),%rsi; call emit_fsetcc
4044: cmpq $0,-168(%rbp); je 4045f
    mov -136(%rbp),%rdi; call ffree_scratch
4045: movq $-1,-136(%rbp); movq $0,-168(%rbp)
    mov -152(%rbp),%rdi; call ffree_scratch
    movq $2,expr_type(%rip); movq $2,-96(%rbp)
    movq $0,-32(%rbp); call clear_const
    movq $0,-8(%rbp); movq $0,-88(%rbp); movq $0,-80(%rbp)
    jmp 1b
pc_s46: # new scalar compare; lhs %rax -96 kind -48 op -56 eqflag
    push fdest(%rip); push fdest_done(%rip)
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    lea s_push(%rip),%rsi; call emits
    mov -56(%rbp),%rax; test %rax,%rax; jz pc_s46_op1
    addq $2,pos(%rip); jmp pc_s46_rhs
pc_s46_op1:
    incq pos(%rip)
pc_s46_rhs:
    call parse_add
    mov -96(%rbp),%rdi; call s46_rhs_ok
    lea s46s_mov_rax_rcx(%rip),%rsi; call emits
    lea s46s_pop_rax(%rip),%rsi; call emits
    xor %rsi,%rsi
    cmpq $61,-48(%rbp); je pc_s46_emit
    mov $1,%rsi; cmpq $33,-48(%rbp); je pc_s46_emit
    mov $2,%rsi; cmpq $60,-48(%rbp); jne pc_s46_gt
    cmpq $0,-56(%rbp); je pc_s46_emit; mov $3,%rsi; jmp pc_s46_emit
pc_s46_gt:
    mov $4,%rsi; cmpq $0,-56(%rbp); je pc_s46_emit; mov $5,%rsi
pc_s46_emit:
    mov -96(%rbp),%rdi; call s46_emit_cmp
    pop %rax; mov %rax,fdest_done(%rip)
    pop %rax; mov %rax,fdest(%rip)
    movq $2,expr_type(%rip); movq $2,-96(%rbp); movq $0,expr_aux(%rip)
    movq $0,-32(%rbp); call clear_const
    movq $0,-88(%rbp); movq $0,-80(%rbp)
    jmp pc_loop
pc_ptr: # raw ptr compare: same kind+aux, safe, unsigned
    lea s_push(%rip),%rsi; call emits
    mov -56(%rbp),%rax; test %rax,%rax; jz pc_ptr_op1
    addq $2,pos(%rip); jmp pc_ptr_rhs
pc_ptr_op1:
    incq pos(%rip)
pc_ptr_rhs:
    call parse_add
    mov expr_type(%rip),%rax; cmp -96(%rbp),%rax; jne die_type
    mov expr_aux(%rip),%rax; cmp -176(%rbp),%rax; jne die_type
    lea s_cmp(%rip),%rsi; call emits
    movq $2,expr_type(%rip); movq $2,-96(%rbp); movq $0,expr_aux(%rip)
    movq $0,-32(%rbp); call clear_const
    cmpq $0,-8(%rbp); je pc_ptr_setcc
    call peek_cmp_op; test %rax,%rax; jnz pc_ptr_setcc
    movq $0,-8(%rbp); movq $1,cond_done(%rip)
    mov -48(%rbp),%rdi; mov -56(%rbp),%rsi; call emit_ucond_jump
    jmp pc_ptr_done
pc_ptr_setcc:
    mov -48(%rbp),%rdi; mov -56(%rbp),%rsi; call emit_usetcc
pc_ptr_done:
    movq $0,-88(%rbp); movq $0,-80(%rbp)
    jmp pc_loop
404:
    cmpq $0,-88(%rbp); jne 40f; movq $0,-80(%rbp)
40: movq $0,-88(%rbp)
    # op_len in rsi
    test %rdx,%rdx; jz 41f; mov $2,%rsi; jmp 42f
41: mov $1,%rsi
42: mov $2,%rdi; call rhs_var; test %rax,%rax; jnz 50f
    cmpq $0,temp_depth(%rip); jne 43f
    mov -56(%rbp),%rax; test %rax,%rax; jz 44f; mov $2,%rsi; jmp 45f
44: mov $1,%rsi
45: call rhs_call; test %rax,%rax; jnz 60f
43: # normal: push lhs, parse rhs
    mov outpos(%rip),%rax; mov %rax,-64(%rbp)
    mov flushctr(%rip),%rax; mov %rax,-72(%rbp)
    lea s_push(%rip),%rsi; call emits
    mov -56(%rbp),%rax; test %rax,%rax; jz 46f; addq $2,pos(%rip); jmp 47f
46: incq pos(%rip)
47: call parse_add
    cmpq $0,const_valid(%rip); je 48f
    # const RHS: fold or immediate cmp (truncate push+rhs)
    mov -72(%rbp),%rax; cmp flushctr(%rip),%rax; jne 48f
    mov -64(%rbp),%rax; mov %rax,outpos(%rip)
    jmp 70f
48: mov expr_type(%rip),%rax; cmp -96(%rbp),%rax; jne die_type
    lea s_cmp(%rip),%rsi; call emits; jmp 80f
50: cmpq $1,-96(%rbp); jne die_type
    # step21 hot: interval-proven comparison folds (simple LHS only)
    cmpq $0,hot_depth(%rip); je 510f
    cmpq $0,-8(%rbp); je 510f
    cmpq $0,cmov_active(%rip); jne 510f
    cmpq $0,-80(%rbp); je 510f
    push %rax; call peek_cmp_op; test %rax,%rax; pop %rax; jnz 510f
    push %rax
    mov -104(%rbp),%rax; mov %rax,cp_llo(%rip)
    mov -112(%rbp),%rax; mov %rax,cp_lhi(%rip)
    mov -120(%rbp),%rax; mov %rax,cp_lf(%rip)
    movq $0,cp_rf(%rip)
    cmpq $0,rhs_idx(%rip); jl 511f
    mov rhs_idx(%rip),%rcx
    lea rng_lo(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,cp_rlo(%rip)
    lea rng_hi(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,cp_rhi(%rip)
    lea rng_flags(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,cp_rf(%rip)
511: mov -16(%rbp),%rax; mov %rax,cp_trunc_out(%rip)
    mov -24(%rbp),%rax; mov %rax,cp_trunc_flush(%rip)
    mov -48(%rbp),%rdi; mov -56(%rbp),%rsi; call try_cond_fold
    test %rax,%rax; pop %rax; jz 510f
    movq $0,-8(%rbp); movq $2,expr_type(%rip); movq $2,-96(%rbp)
    call clear_const; jmp 1b
510: # var RHS: cmp operand,%rax (or directly against lhs var)
    cmpq $0,-80(%rbp); je 501f
    cmp $10000,%rax; jb 505f
    cmpq $6,-80(%rbp); ja 501f
505: cmpq $6,-80(%rbp); jbe 502f; cmp $6,%rax; ja 501f
502: push %rax
    mov -24(%rbp),%rax; cmp flushctr(%rip),%rax; jne 503f
    mov -16(%rbp),%rax; mov %rax,outpos(%rip)
503: lea s_cmppre(%rip),%rsi; call emits; pop %rax
    call emit_var_operand; lea s_comma(%rip),%rsi; call emits
    mov -80(%rbp),%rax; call emit_var_operand; lea s_nl(%rip),%rsi; call emits; jmp 80f
501: push %rax; lea s_cmppre(%rip),%rsi; call emits; pop %rax
    call emit_var_operand; lea s_comma_rax(%rip),%rsi; call emits; jmp 80f
60: # call RHS: lhs in r15
    movq $1,temp_used(%rip); incq temp_depth(%rip)
    lea s_mov_r15(%rip),%rsi; call emits
    mov -56(%rbp),%rax; test %rax,%rax; jz 61f; addq $2,pos(%rip); jmp 62f
61: incq pos(%rip)
62: call parse_add; decq temp_depth(%rip)
    mov expr_type(%rip),%rax; cmp -96(%rbp),%rax; jne die_type
    lea s_cmp_r15(%rip),%rsi; call emits; jmp 80f
70: mov expr_type(%rip),%rax; cmp -96(%rbp),%rax; jne die_type
    # const RHS in const_val; fold if lhs const too
    cmpq $0,-32(%rbp); je 71f
    mov -24(%rbp),%rax; cmp flushctr(%rip),%rax; jne 71f
    mov -16(%rbp),%rax; mov %rax,outpos(%rip)
    # compute bool: lhs ? rhs (dispatch first: cmp op would clobber
    # the value-comparison flags, making == always fold true)
    mov -48(%rbp),%rdi; mov -56(%rbp),%rsi
    cmp $61,%rdi; je 720f; cmp $33,%rdi; je 721f; cmp $60,%rdi; je 722f
    test %rsi,%rsi; jnz 724f
    mov -40(%rbp),%rax; cmp const_val(%rip),%rax; setg %al; jmp 730f
724: mov -40(%rbp),%rax; cmp const_val(%rip),%rax; setge %al; jmp 730f
720: mov -40(%rbp),%rax; cmp const_val(%rip),%rax; sete %al; jmp 730f
721: mov -40(%rbp),%rax; cmp const_val(%rip),%rax; setne %al; jmp 730f
722: test %rsi,%rsi; jnz 723f
    mov -40(%rbp),%rax; cmp const_val(%rip),%rax; setl %al; jmp 730f
723: mov -40(%rbp),%rax; cmp const_val(%rip),%rax; setle %al
730: movzbq %al,%rax; mov %rax,-40(%rbp); movq $1,-32(%rbp)
    # fused branch on constant?
    cmpq $0,-8(%rbp); je 731f
    call peek_cmp_op; test %rax,%rax; jnz 731f
    movq $0,-8(%rbp); movq $1,cond_done(%rip); call clear_const; movq $2,expr_type(%rip); movq $2,-96(%rbp)
    cmpq $0,cmov_active(%rip); je 734f
    cmpq $0,-40(%rbp); je 1b
    call emit_cmov_always; jmp 1b
734: cmpq $0,cond_positive(%rip); je 735f
    cmpq $0,-40(%rbp); je 1b
    jmp 736f
735: cmpq $0,-40(%rbp); jne 1b
736: lea s_jmp(%rip),%rsi; call emits
    mov cond_label(%rip),%rax; mov cond_prefix(%rip),%rsi; call emitlabel
    lea s_nl(%rip),%rsi; call emits; jmp 1b
731: movq $2,expr_type(%rip); movq $2,-96(%rbp); mov -40(%rbp),%rax; call emit_fold_mov; movq $2,expr_type(%rip); jmp 1b
71: # step21 hot: interval-proven comparison vs const folds
    cmpq $0,hot_depth(%rip); je 712f
    cmpq $0,-8(%rbp); je 712f
    cmpq $0,cmov_active(%rip); jne 712f
    cmpq $0,-80(%rbp); jne 713f
    cmpq $0,-32(%rbp); je 712f
713: push %rax; call peek_cmp_op; test %rax,%rax; pop %rax; jnz 712f
    mov -104(%rbp),%rax; mov %rax,cp_llo(%rip)
    mov -112(%rbp),%rax; mov %rax,cp_lhi(%rip)
    mov -120(%rbp),%rax; mov %rax,cp_lf(%rip)
    mov const_val(%rip),%rax; mov %rax,cp_rlo(%rip); mov %rax,cp_rhi(%rip)
    movq $3,cp_rf(%rip)
    mov -16(%rbp),%rax; mov %rax,cp_trunc_out(%rip)
    mov -24(%rbp),%rax; mov %rax,cp_trunc_flush(%rip)
    mov -48(%rbp),%rdi; mov -56(%rbp),%rsi; call try_cond_fold
    test %rax,%rax; jz 712f
    movq $0,-8(%rbp); movq $2,expr_type(%rip); movq $2,-96(%rbp)
    call clear_const; jmp 1b
712: # immediate cmp if fits, else reload const as rhs via rcx
    call imm_fits; test %rax,%rax; jz 72f
    lea s_cmpimm(%rip),%rsi; call emits; mov const_val(%rip),%rax; call emit_snum
    cmpq $0,-80(%rbp); je 711f
    mov -24(%rbp),%rax; cmp flushctr(%rip),%rax; jne 711f
    # truncate lhs load, re-emit cmp $imm,lhs_operand
    mov -16(%rbp),%rax; mov %rax,outpos(%rip)
    lea s_cmpimm(%rip),%rsi; call emits; mov const_val(%rip),%rax; call emit_snum
    lea s_comma(%rip),%rsi; call emits; mov -80(%rbp),%rax; call emit_var_operand
    lea s_nl(%rip),%rsi; call emits; jmp 80f
711: lea s_comma_rax(%rip),%rsi; call emits; jmp 80f
72: lea s_movimm_rcx(%rip),%rsi; call emits; mov const_val(%rip),%rax; call emit_snum
    lea s_immend_rcx(%rip),%rsi; call emits; lea s_cmp_rcx(%rip),%rsi; call emits
80: # cmp emitted: fused inverse jump or setcc
    movq $2,expr_type(%rip); movq $2,-96(%rbp)
    movq $0,-32(%rbp); call clear_const
    cmpq $0,-8(%rbp); je 81f
    call peek_cmp_op; test %rax,%rax; jnz 81f
    movq $0,-8(%rbp); movq $1,cond_done(%rip)
    mov -48(%rbp),%rdi; mov -56(%rbp),%rsi; call emit_cond_jump; jmp 1b
81: mov -48(%rbp),%rdi; mov -56(%rbp),%rsi; call emit_setcc; jmp 1b
90: cmpq $28,-96(%rbp); jne 901f; cmpq $0,-136(%rbp); jl 901f
    cmpq $0,-144(%rbp); je 902f
    cmpq $0,-128(%rbp); je 903f
    mov -136(%rbp),%rdi; mov -128(%rbp),%rsi; dec %rsi; call emit_movsd_rr
    mov -128(%rbp),%rax; mov %rax,fdest(%rip); movq $1,fdest_done(%rip)
    jmp 904f
903: mov -136(%rbp),%rdi; call emit_movq_xmm_rax
    movq $0,fdest(%rip); movq $0,fdest_done(%rip); jmp 904f
902: mov -128(%rbp),%rax; mov %rax,fdest(%rip); movq $0,fdest_done(%rip)
    jmp 904f
901: mov -128(%rbp),%rax; mov %rax,fdest(%rip); movq $0,fdest_done(%rip)
904: cmpq $0,-168(%rbp); je 905f
    mov -136(%rbp),%rdi; call ffree_scratch
905: leave; ret

parse_add:
    push %rbp; mov %rsp,%rbp; sub $176,%rsp
    movq $-1,lhs_idx(%rip); mov $0,%rdi; call peek_lhs_var; mov %rax,-64(%rbp); movq $1,-72(%rbp)
    mov lhs_idx(%rip),%rax; mov %rax,-128(%rbp)
    mov outpos(%rip),%rax; mov %rax,-8(%rbp)
    mov flushctr(%rip),%rax; mov %rax,-16(%rbp)
    call parse_mul
    mov expr_type(%rip),%rax; mov %rax,-80(%rbp)
    mov expr_aux(%rip),%rax; mov %rax,-88(%rbp)
    cmpq $28,-80(%rbp); jne 101f; call emit_fdest_from_rax
101: mov const_valid(%rip),%rax; mov %rax,-24(%rbp)
    mov const_val(%rip),%rax; mov %rax,-32(%rbp)
    mov expr_lo(%rip),%rax; mov %rax,-104(%rbp)
    mov expr_hi(%rip),%rax; mov %rax,-112(%rbp)
    mov expr_flags(%rip),%rax; mov %rax,-120(%rbp)
pa_loop:
1:  call peekc; cmp $43,%rax; je 2f; cmp $45,%rax; je 2f; leave; ret
2:  mov %rax,-40(%rbp)
    cmpq $38,-80(%rbp); jb pa_no_s46; cmpq $48,-80(%rbp); jbe pa_s46
pa_no_s46:
    cmpq $6,-80(%rbp); jne pa_no_simd
    mov $6,%rdi; mov -88(%rbp),%rsi; call s46_cat
    cmp $4,%rax; je pa_s46; cmp $5,%rax; je pa_s46
pa_no_simd:
    cmpq $28,-80(%rbp); je 201f
    cmpq $36,-80(%rbp); je pa_ptr
    cmpq $37,-80(%rbp); je pa_ptr
    cmpq $1,-80(%rbp); jne die_type
    cmpq $0,-72(%rbp); jne 20f; movq $0,-64(%rbp); movq $-1,-128(%rbp)
20: movq $0,-72(%rbp)
    mov $0,%rdi; mov $1,%rsi; call rhs_var; test %rax,%rax; jnz 50f
    jmp 202f
201: cmpq $0,fdest(%rip); jne 2013f
    lea s_push(%rip),%rsi; call emits; incq pos(%rip); call parse_mul
    cmpq $28,expr_type(%rip); jne die_type
    lea s_poprcx(%rip),%rsi; call emits
    cmpq $43,-40(%rbp); je 2011f; lea s_fsub(%rip),%rsi; jmp 2012f
2011: lea s_fadd(%rip),%rsi
2012: call emits; jmp 2019f
2013: mov fdest(%rip),%rax; mov %rax,-144(%rbp)
    incq pos(%rip); xor %rdi,%rdi; call peek_f64_xmm_var
    cmp $0,%rax; jl 20131f
    mov %rax,-152(%rbp); mov fpeek_len(%rip),%rax; add %rax,pos(%rip)
    mov fpeek_idx(%rip),%rax; call check_not_moved
    mov -40(%rbp),%rdi; mov -152(%rbp),%rsi
    mov -144(%rbp),%rdx; dec %rdx; call emit_fop_rr
    movq $1,fdest_done(%rip); jmp 2019f
20131: call falloc_scratch; mov %rax,-152(%rbp); cmp $0,%rax; jl 2016f
    inc %rax; mov %rax,fdest(%rip); movq $0,fdest_done(%rip)
    call parse_mul
    mov fdest_done(%rip),%rax; mov %rax,-160(%rbp)
    mov -144(%rbp),%rax; mov %rax,fdest(%rip); movq $1,fdest_done(%rip)
    cmpq $28,expr_type(%rip); jne die_type
    cmpq $0,-160(%rbp); jne 2014f
    mov -152(%rbp),%rdi; call emit_movq_rax_xmm
2014: mov -40(%rbp),%rdi; mov -152(%rbp),%rsi
    mov -144(%rbp),%rdx; dec %rdx; call emit_fop_rr
    mov -152(%rbp),%rdi; call ffree_scratch; jmp 2019f
2016: call fdest_reg; mov %rax,%rdi; call emit_movq_xmm_rax
    lea s_push(%rip),%rsi; call emits
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    call parse_mul
    cmpq $28,expr_type(%rip); jne die_type
    lea s_pop_rcx(%rip),%rsi; call emits
    lea s_movq_rcx_pre(%rip),%rsi; call emits
    mov -144(%rbp),%rax; dec %rax; call emit_xmm_reg
    lea s_nl(%rip),%rsi; call emits
    lea s_push(%rip),%rsi; call emits
    mov -40(%rbp),%rdi; mov -144(%rbp),%rsi; dec %rsi
    call emit_fop_mem_rsp
    lea s_add8_rsp(%rip),%rsi; call emits
    mov -144(%rbp),%rax; mov %rax,fdest(%rip); movq $1,fdest_done(%rip)
2019: movq $28,expr_type(%rip); movq $28,-80(%rbp)
    movq $0,-24(%rbp); movq $0,const_valid(%rip); movq $0,expr_flags(%rip)
    movq $0,-72(%rbp); movq $0,-64(%rbp); movq $-1,-128(%rbp)
    jmp 1b
202:
    cmpq $0,temp_depth(%rip); jne 43f
    mov $1,%rsi; call rhs_call; test %rax,%rax; jnz 60f
43: mov outpos(%rip),%rax; mov %rax,-48(%rbp)
    mov flushctr(%rip),%rax; mov %rax,-56(%rbp)
    lea s_push(%rip),%rsi; call emits; incq pos(%rip); call parse_mul
    cmpq $0,const_valid(%rip); je 48f
    mov -56(%rbp),%rax; cmp flushctr(%rip),%rax; jne 48f
    mov -48(%rbp),%rax; mov %rax,outpos(%rip); jmp 70f
48: call check_i64_expr
    mov -40(%rbp),%rdi; mov -104(%rbp),%rsi; mov -112(%rbp),%rdx; mov -120(%rbp),%rcx
    call rng_combine; push %rax
    lea s_poprcx(%rip),%rsi; call emits
    cmpq $43,-40(%rbp); je 481f
    cmpq $0,(%rsp); je 483f; lea s_sub_nojo(%rip),%rsi; jmp 482f
483: lea s_sub(%rip),%rsi; jmp 482f
481: cmpq $0,(%rsp); je 484f; lea s_add_nojo(%rip),%rsi; jmp 482f
484: lea s_add(%rip),%rsi
482: call emits; pop %rax; movq $1,expr_type(%rip); movq $1,-80(%rbp); movq $0,-24(%rbp); movq $0,const_valid(%rip)
    mov expr_lo(%rip),%rax; mov %rax,-104(%rbp); mov expr_hi(%rip),%rax; mov %rax,-112(%rbp)
    mov expr_flags(%rip),%rax; mov %rax,-120(%rbp); jmp 1b
50: push %rax; cmpq $0,rhs_idx(%rip); jl 503f
    mov rhs_idx(%rip),%rax; call rng_expr_from_var; jmp 504f
503: movq $0,expr_lo(%rip); movq $0,expr_hi(%rip); movq $0,expr_flags(%rip)
504: mov -40(%rbp),%rdi; mov -104(%rbp),%rsi; mov -112(%rbp),%rdx; mov -120(%rbp),%rcx
    call rng_combine; push %rax
    cmpq $43,-40(%rbp); je 501f; lea s_subpre(%rip),%rsi; jmp 502f
501: lea s_addpre(%rip),%rsi
502: call emits; mov 8(%rsp),%rax; call emit_var_operand
    pop %rax; call emit_comma_rax_jo; pop %rax
    movq $1,expr_type(%rip); movq $1,-80(%rbp); movq $0,-24(%rbp); movq $0,const_valid(%rip)
    mov expr_lo(%rip),%rax; mov %rax,-104(%rbp); mov expr_hi(%rip),%rax; mov %rax,-112(%rbp)
    mov expr_flags(%rip),%rax; mov %rax,-120(%rbp); jmp 1b
60: movq $1,temp_used(%rip); incq temp_depth(%rip)
    lea s_mov_r15(%rip),%rsi; call emits; incq pos(%rip); call parse_mul
    decq temp_depth(%rip); call check_i64_expr
    mov -40(%rbp),%rdi; mov -104(%rbp),%rsi; mov -112(%rbp),%rdx; mov -120(%rbp),%rcx
    call rng_combine; push %rax
    cmpq $43,-40(%rbp); je 601f
    cmpq $0,(%rsp); je 603f; lea s_sub_r15_nojo(%rip),%rsi; jmp 602f
603: lea s_sub_r15(%rip),%rsi; jmp 602f
601: cmpq $0,(%rsp); je 604f; lea s_add_r15_nojo(%rip),%rsi; jmp 602f
604: lea s_add_r15(%rip),%rsi
602: call emits; pop %rax; movq $1,expr_type(%rip); movq $1,-80(%rbp); movq $0,-24(%rbp); movq $0,const_valid(%rip)
    mov expr_lo(%rip),%rax; mov %rax,-104(%rbp); mov expr_hi(%rip),%rax; mov %rax,-112(%rbp)
    mov expr_flags(%rip),%rax; mov %rax,-120(%rbp); jmp 1b
70: cmpq $0,-24(%rbp); je 71f
    mov -16(%rbp),%rax; cmp flushctr(%rip),%rax; jne 71f
    mov -32(%rbp),%rax
    cmpq $43,-40(%rbp); je 701f; sub const_val(%rip),%rax; jo 71f; jmp 702f
701: add const_val(%rip),%rax; jo 71f
702: push %rax; mov -8(%rbp),%rax; mov %rax,outpos(%rip); pop %rax
    mov %rax,-32(%rbp); call emit_fold_mov; movq $1,expr_type(%rip); movq $1,-80(%rbp)
    mov expr_lo(%rip),%rax; mov %rax,-104(%rbp); mov expr_hi(%rip),%rax; mov %rax,-112(%rbp)
    mov expr_flags(%rip),%rax; mov %rax,-120(%rbp); jmp 1b
71: mov -40(%rbp),%rdi; mov -104(%rbp),%rsi; mov -112(%rbp),%rdx; mov -120(%rbp),%rcx
    call rng_combine; mov %rax,-136(%rbp)
    cmpq $43,-40(%rbp); jne 710f
    mov cond_proven_idx(%rip),%rax; test %rax,%rax; jz 710f; dec %rax
    cmp -128(%rbp),%rax; jne 710f
    mov const_val(%rip),%rax; cmp cond_proven_const(%rip),%rax; jne 710f
    movq $1,-136(%rbp)
710: call imm_fits; test %rax,%rax; jz 72f
    # lea disp(lhs_reg),%rax when lhs is a register var
    cmpq $0,-64(%rbp); je 713f; cmpq $6,-64(%rbp); ja 713f
    mov -16(%rbp),%rax; cmp flushctr(%rip),%rax; jne 713f
    mov const_val(%rip),%rax; cmpq $43,-40(%rbp); je 714f; neg %rax
714: push %rax; mov -8(%rbp),%rax; mov %rax,outpos(%rip)
    lea s_mov(%rip),%rsi; call emits; mov -64(%rbp),%rax; call emit_var_operand
    lea s_comma_rax(%rip),%rsi; call emits
    cmpq $0,(%rsp); jl 715f; lea s_addimm(%rip),%rsi; jmp 716f
715: lea s_subimm(%rip),%rsi
716: call emits; pop %rax; test %rax,%rax; jns 717f; neg %rax
717: call emit_snum; mov -136(%rbp),%rax; call emit_comma_rax_jo
    movq $1,expr_type(%rip); movq $1,-80(%rbp); movq $0,-24(%rbp); movq $0,const_valid(%rip)
    mov expr_lo(%rip),%rax; mov %rax,-104(%rbp); mov expr_hi(%rip),%rax; mov %rax,-112(%rbp)
    mov expr_flags(%rip),%rax; mov %rax,-120(%rbp); jmp 1b
713: cmpq $43,-40(%rbp); je 711f; lea s_subimm(%rip),%rsi; jmp 712f
711: lea s_addimm(%rip),%rsi
712: call emits; mov const_val(%rip),%rax; call emit_snum
    mov -136(%rbp),%rax; call emit_comma_rax_jo
    movq $1,expr_type(%rip); movq $1,-80(%rbp); movq $0,-24(%rbp); movq $0,const_valid(%rip)
    mov expr_lo(%rip),%rax; mov %rax,-104(%rbp); mov expr_hi(%rip),%rax; mov %rax,-112(%rbp)
    mov expr_flags(%rip),%rax; mov %rax,-120(%rbp); jmp 1b
72: lea s_movimm_rcx(%rip),%rsi; call emits; mov const_val(%rip),%rax; call emit_snum
    lea s_immend_rcx(%rip),%rsi; call emits
    cmpq $43,-40(%rbp); je 721f
    cmpq $0,-136(%rbp); je 723f; lea s_sub_rcx_nojo(%rip),%rsi; jmp 722f
723: lea s_sub_rcx(%rip),%rsi; jmp 722f
721: cmpq $0,-136(%rbp); je 724f; lea s_add_rcx_nojo(%rip),%rsi; jmp 722f
724: lea s_add_rcx(%rip),%rsi
722: call emits; movq $1,expr_type(%rip); movq $1,-80(%rbp); movq $0,-24(%rbp); movq $0,const_valid(%rip)
    mov expr_lo(%rip),%rax; mov %rax,-104(%rbp); mov expr_hi(%rip),%rax; mov %rax,-112(%rbp)
    mov expr_flags(%rip),%rax; mov %rax,-120(%rbp); jmp 1b

pa_s46: # new scalar / SIMD add-sub; lhs %rax, -80 kind -88 aux -40 op
    push fdest(%rip); push fdest_done(%rip)
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    lea s_push(%rip),%rsi; call emits; incq pos(%rip); call parse_mul
    cmpq $6,-80(%rbp); je pa_s46_simd_chk
    mov -80(%rbp),%rdi; call s46_rhs_ok; jmp pa_s46_go
pa_s46_simd_chk:
    cmpq $6,expr_type(%rip); jne die_type
    mov expr_aux(%rip),%rax; cmp -88(%rbp),%rax; jne die_type
pa_s46_go:
    lea s46s_mov_rax_rcx(%rip),%rsi; call emits
    lea s46s_pop_rax(%rip),%rsi; call emits
    cmpq $6,-80(%rbp); je pa_s46_simd
    mov -80(%rbp),%rdi; mov -40(%rbp),%rsi; call s46_emit_arith
    jmp pa_s46_done
pa_s46_simd:
    mov $6,%rdi; mov -88(%rbp),%rsi; call s46_cat
    mov %rax,%rdi; mov -40(%rbp),%rsi; call s46_emit_simd
pa_s46_done:
    pop %rax; mov %rax,fdest_done(%rip)
    pop %rax; mov %rax,fdest(%rip)
    mov -80(%rbp),%rax; mov %rax,expr_type(%rip)
    mov -88(%rbp),%rax; mov %rax,expr_aux(%rip)
    movq $0,-24(%rbp); call clear_const
    movq $0,-72(%rbp); movq $0,-64(%rbp); movq $-1,-128(%rbp)
    jmp pa_loop
pa_ptr: # raw ptr arith: p+n / p-n scaled, p-p element diff; unsafe
    cmpq $0,unsafe_depth(%rip); je die_unsafe
    lea s_push(%rip),%rsi; call emits; incq pos(%rip); call parse_mul
    mov -88(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rdx,%rdi; call type_size; imul $8,%rax; mov %rax,-96(%rbp)
    cmpq $1,expr_type(%rip); je pa_ptr_i64
    cmpq $45,-40(%rbp); jne die_type
    mov expr_type(%rip),%rax; cmp -80(%rbp),%rax; jne die_type
    mov expr_aux(%rip),%rax; cmp -88(%rbp),%rax; jne die_type
    lea s_pop_rcx(%rip),%rsi; call emits
    lea s_ptr_diff1(%rip),%rsi; call emits
    mov -96(%rbp),%rax; call emitnum
    lea s_ptr_diff2(%rip),%rsi; call emits
    movq $1,expr_type(%rip); movq $1,-80(%rbp); movq $0,expr_aux(%rip)
    movq $0,-88(%rbp); jmp pa_ptr_done
pa_ptr_i64:
    lea s_imulimm(%rip),%rsi; call emits
    mov -96(%rbp),%rax; call emitnum
    xor %eax,%eax; call emit_comma_rax_jo
    lea s_pop_rcx(%rip),%rsi; call emits
    cmpq $43,-40(%rbp); je pa_ptr_add
    lea s_ptr_sub(%rip),%rsi; call emits; jmp pa_ptr_res
pa_ptr_add:
    lea s_add_rcx(%rip),%rsi; call emits
pa_ptr_res:
    mov -80(%rbp),%rax; mov %rax,expr_type(%rip)
    mov -88(%rbp),%rax; mov %rax,expr_aux(%rip)
pa_ptr_done:
    movq $0,-24(%rbp); call clear_const
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    call clear_expr_targ
    movq $0,-72(%rbp); movq $0,-64(%rbp); movq $-1,-128(%rbp)
    movq $0,expr_lo(%rip); movq $0,expr_hi(%rip)
    mov expr_lo(%rip),%rax; mov %rax,-104(%rbp)
    mov expr_hi(%rip),%rax; mov %rax,-112(%rbp)
    mov expr_flags(%rip),%rax; mov %rax,-120(%rbp)
    jmp pa_loop
parse_mul:
    push %rbp; mov %rsp,%rbp; sub $184,%rsp; mov %rbx,-144(%rbp)
    movq $-1,lhs_idx(%rip); mov $1,%rdi; call peek_lhs_var; mov %rax,-64(%rbp); movq $1,-72(%rbp)
    mov lhs_idx(%rip),%rax; mov %rax,-128(%rbp)
    mov outpos(%rip),%rax; mov %rax,-8(%rbp)
    mov flushctr(%rip),%rax; mov %rax,-16(%rbp)
    call parse_unary
    mov expr_type(%rip),%rax; mov %rax,-80(%rbp)
    mov expr_aux(%rip),%rax; mov %rax,-88(%rbp)
    cmpq $28,-80(%rbp); jne 101f; call emit_fdest_from_rax
101: mov const_valid(%rip),%rax; mov %rax,-24(%rbp)
    mov const_val(%rip),%rax; mov %rax,-32(%rbp)
    mov expr_lo(%rip),%rax; mov %rax,-104(%rbp)
    mov expr_hi(%rip),%rax; mov %rax,-112(%rbp)
    mov expr_flags(%rip),%rax; mov %rax,-120(%rbp)
pm_loop:
1:  call peekc; cmp $42,%rax; je 2f; cmp $47,%rax; je 2f; cmp $37,%rax; je 2f; mov -144(%rbp),%rbx; leave; ret
2:  mov %rax,-40(%rbp)
    cmpq $38,-80(%rbp); jb pm_no_s46; cmpq $48,-80(%rbp); jbe pm_s46
pm_no_s46:
    cmpq $6,-80(%rbp); jne pm_no_simd
    mov $6,%rdi; mov -88(%rbp),%rsi; call s46_cat
    cmp $4,%rax; je pm_s46; cmp $5,%rax; je pm_s46
pm_no_simd:
    cmpq $28,-80(%rbp); je 201f
    cmpq $1,-80(%rbp); jne die_type
    cmpq $0,-72(%rbp); jne 20f; movq $0,-64(%rbp); movq $-1,-128(%rbp)
20: movq $0,-72(%rbp)
    mov $1,%rdi; mov $1,%rsi; call rhs_var; test %rax,%rax; jnz 50f
    jmp 202f
201: cmpq $37,-40(%rbp); je die_type
    cmpq $0,fdest(%rip); jne 2013f
    lea s_push(%rip),%rsi; call emits; incq pos(%rip); call parse_unary
    cmpq $28,expr_type(%rip); jne die_type
    lea s_poprcx(%rip),%rsi; call emits
    cmpq $42,-40(%rbp); je 2011f; lea s_fdiv(%rip),%rsi; jmp 2012f
2011: lea s_fmul(%rip),%rsi
2012: call emits; jmp 2019f
2013: mov fdest(%rip),%rax; mov %rax,-152(%rbp)
    incq pos(%rip); mov $1,%rdi; call peek_f64_xmm_var
    cmp $0,%rax; jl 20131f
    mov %rax,-160(%rbp); mov fpeek_len(%rip),%rax; add %rax,pos(%rip)
    mov fpeek_idx(%rip),%rax; call check_not_moved
    mov -40(%rbp),%rdi; mov -160(%rbp),%rsi
    mov -152(%rbp),%rdx; dec %rdx; call emit_fop_rr
    movq $1,fdest_done(%rip); jmp 2019f
20131: call falloc_scratch; mov %rax,-160(%rbp); cmp $0,%rax; jl 2016f
    inc %rax; mov %rax,fdest(%rip); movq $0,fdest_done(%rip)
    call parse_unary
    mov fdest_done(%rip),%rax; mov %rax,-168(%rbp)
    mov -152(%rbp),%rax; mov %rax,fdest(%rip); movq $1,fdest_done(%rip)
    cmpq $28,expr_type(%rip); jne die_type
    cmpq $0,-168(%rbp); jne 2014f
    mov -160(%rbp),%rdi; call emit_movq_rax_xmm
2014: mov -40(%rbp),%rdi; mov -160(%rbp),%rsi
    mov -152(%rbp),%rdx; dec %rdx; call emit_fop_rr
    mov -160(%rbp),%rdi; call ffree_scratch; jmp 2019f
2016: call fdest_reg; mov %rax,%rdi; call emit_movq_xmm_rax
    lea s_push(%rip),%rsi; call emits
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    call parse_unary
    cmpq $28,expr_type(%rip); jne die_type
    lea s_pop_rcx(%rip),%rsi; call emits
    lea s_movq_rcx_pre(%rip),%rsi; call emits
    mov -152(%rbp),%rax; dec %rax; call emit_xmm_reg
    lea s_nl(%rip),%rsi; call emits
    lea s_push(%rip),%rsi; call emits
    mov -40(%rbp),%rdi; mov -152(%rbp),%rsi; dec %rsi
    call emit_fop_mem_rsp
    lea s_add8_rsp(%rip),%rsi; call emits
    mov -152(%rbp),%rax; mov %rax,fdest(%rip); movq $1,fdest_done(%rip)
2019: movq $28,expr_type(%rip); movq $28,-80(%rbp)
    movq $0,-24(%rbp); movq $0,const_valid(%rip); movq $0,expr_flags(%rip)
    movq $0,-72(%rbp); movq $0,-64(%rbp); movq $-1,-128(%rbp)
    jmp 1b
202:
    cmpq $0,temp_depth(%rip); jne 43f
    mov $1,%rsi; call rhs_call; test %rax,%rax; jnz 60f
43: mov outpos(%rip),%rax; mov %rax,-48(%rbp)
    mov flushctr(%rip),%rax; mov %rax,-56(%rbp)
    lea s_push(%rip),%rsi; call emits; incq pos(%rip); call parse_unary
    cmpq $0,const_valid(%rip); je 48f
    mov -56(%rbp),%rax; cmp flushctr(%rip),%rax; jne 48f
    mov -48(%rbp),%rax; mov %rax,outpos(%rip); jmp 70f
48: call check_i64_expr
    cmpq $42,-40(%rbp); jne 480f
    mov $42,%rdi; mov -104(%rbp),%rsi; mov -112(%rbp),%rdx; mov -120(%rbp),%rcx
    call rng_combine; push %rax; jmp 485f
480: movq $0,expr_flags(%rip); pushq $0
485: lea s_poprcx(%rip),%rsi; call emits
    cmpq $42,-40(%rbp); je 481f; cmpq $47,-40(%rbp); je 483f
    cmpq $0,hot_depth(%rip); je 486f
    call emit_mod_fast; jmp 487f
486: lea s_mod(%rip),%rsi; call emits
487: pop %rax; movq $1,expr_type(%rip); movq $1,-80(%rbp); movq $0,-24(%rbp); movq $0,const_valid(%rip)
    mov expr_lo(%rip),%rax; mov %rax,-104(%rbp); mov expr_hi(%rip),%rax; mov %rax,-112(%rbp)
    mov expr_flags(%rip),%rax; mov %rax,-120(%rbp); jmp 1b
481: cmpq $0,(%rsp); je 484f; lea s_imul_nojo(%rip),%rsi; jmp 482f
484: lea s_imul(%rip),%rsi; jmp 482f
483: lea s_div(%rip),%rsi
482: call emits; pop %rax; movq $1,expr_type(%rip); movq $1,-80(%rbp); movq $0,-24(%rbp); movq $0,const_valid(%rip)
    mov expr_lo(%rip),%rax; mov %rax,-104(%rbp); mov expr_hi(%rip),%rax; mov %rax,-112(%rbp)
    mov expr_flags(%rip),%rax; mov %rax,-120(%rbp); jmp 1b
50: # var RHS: imul operand / mov operand,%rcx + idiv
    cmpq $42,-40(%rbp); jne 51f
    push %rax; cmpq $0,rhs_idx(%rip); jl 503f
    mov rhs_idx(%rip),%rax; call rng_expr_from_var; jmp 504f
503: movq $0,expr_lo(%rip); movq $0,expr_hi(%rip); movq $0,expr_flags(%rip)
504: mov $42,%rdi; mov -104(%rbp),%rsi; mov -112(%rbp),%rdx; mov -120(%rbp),%rcx
    call rng_combine; push %rax
    lea s_imulpre(%rip),%rsi; call emits; mov 8(%rsp),%rax
    call emit_var_operand; pop %rax; call emit_comma_rax_jo; pop %rax; jmp 59f
51: movq $0,expr_flags(%rip); push %rax; lea s_mov(%rip),%rsi; call emits; pop %rax
    call emit_var_operand; lea s_comma_rcx(%rip),%rsi; call emits
    cmpq $47,-40(%rbp); je 52f
    cmpq $0,hot_depth(%rip); je 53f
    call emit_mod_fast; jmp 59f
52: lea s_div(%rip),%rsi; jmp 54f
53: lea s_mod(%rip),%rsi
54: call emits
59: movq $1,expr_type(%rip); movq $1,-80(%rbp); movq $0,-24(%rbp); movq $0,const_valid(%rip)
    mov expr_lo(%rip),%rax; mov %rax,-104(%rbp); mov expr_hi(%rip),%rax; mov %rax,-112(%rbp)
    mov expr_flags(%rip),%rax; mov %rax,-120(%rbp); jmp 1b
60: movq $1,temp_used(%rip); incq temp_depth(%rip)
    lea s_mov_r15(%rip),%rsi; call emits; incq pos(%rip); call parse_unary
    decq temp_depth(%rip); call check_i64_expr
    cmpq $42,-40(%rbp); jne 600f
    mov $42,%rdi; mov -104(%rbp),%rsi; mov -112(%rbp),%rdx; mov -120(%rbp),%rcx
    call rng_combine; push %rax; jmp 605f
600: movq $0,expr_flags(%rip); pushq $0
605: cmpq $42,-40(%rbp); je 601f; cmpq $47,-40(%rbp); je 603f
    lea s_mod_r15(%rip),%rsi; jmp 602f
601: cmpq $0,(%rsp); je 604f; lea s_imul_r15_nojo(%rip),%rsi; jmp 602f
604: lea s_imul_r15(%rip),%rsi; jmp 602f
603: lea s_div_r15(%rip),%rsi
602: call emits; pop %rax; movq $1,expr_type(%rip); movq $1,-80(%rbp); movq $0,-24(%rbp); movq $0,const_valid(%rip)
    mov expr_lo(%rip),%rax; mov %rax,-104(%rbp); mov expr_hi(%rip),%rax; mov %rax,-112(%rbp)
    mov expr_flags(%rip),%rax; mov %rax,-120(%rbp); jmp 1b
70: cmpq $0,-24(%rbp); je 71f
    # fold, except div/mod by zero or INT_MIN/-1 (runtime traps)
    cmpq $42,-40(%rbp); je 74f
    cmpq $0,const_val(%rip); je 71f
    cmpq $-1,const_val(%rip); jne 74f
    movabs $-9223372036854775808,%rax; cmp %rax,-32(%rbp); je 71f
74: mov -16(%rbp),%rax; cmp flushctr(%rip),%rax; jne 71f
    mov -32(%rbp),%rax
    cmpq $42,-40(%rbp); je 741f
    cqo; idivq const_val(%rip)
    cmpq $47,-40(%rbp); je 742f; mov %rdx,%rax; jmp 742f
741: imul const_val(%rip),%rax; jo 71f
742: push %rax; mov -8(%rbp),%rax; mov %rax,outpos(%rip); pop %rax
    mov %rax,-32(%rbp); call emit_fold_mov; movq $1,expr_type(%rip); movq $1,-80(%rbp)
    mov expr_lo(%rip),%rax; mov %rax,-104(%rbp); mov expr_hi(%rip),%rax; mov %rax,-112(%rbp)
    mov expr_flags(%rip),%rax; mov %rax,-120(%rbp); jmp 1b
71: cmpq $42,-40(%rbp); jne 75f
    mov $42,%rdi; mov -104(%rbp),%rsi; mov -112(%rbp),%rdx; mov -120(%rbp),%rcx
    call rng_combine; mov %rax,-136(%rbp)
    cmpq $0,const_val(%rip); jne 710f
    movq $0,expr_lo(%rip); movq $0,expr_hi(%rip); movq $3,expr_flags(%rip)
    lea s_zero(%rip),%rsi; call emits; jmp 79f
710: cmpq $1,const_val(%rip); jne 714f
    mov -104(%rbp),%rax; mov %rax,expr_lo(%rip)
    mov -112(%rbp),%rax; mov %rax,expr_hi(%rip)
    mov -120(%rbp),%rax; mov %rax,expr_flags(%rip); jmp 79f
714: cmpq $-1,const_val(%rip); jne 712f
    cmpq $0,-136(%rbp); je 715f; lea s_neg_nojo(%rip),%rsi; jmp 716f
715: lea s_neg(%rip),%rsi
716: call emits; jmp 79f
712: jmp 711f
713: call imm_fits; test %rax,%rax; jz 72f
    cmpq $0,-64(%rbp); je 711f; cmpq $6,-64(%rbp); ja 711f
    mov -16(%rbp),%rax; cmp flushctr(%rip),%rax; jne 711f
    mov -8(%rbp),%rax; mov %rax,outpos(%rip)
    lea s_imulimm(%rip),%rsi; call emits; mov const_val(%rip),%rax; call emit_snum
    lea s_comma(%rip),%rsi; call emits; mov -64(%rbp),%rax; call emit_var_operand
    mov -136(%rbp),%rax; call emit_comma_rax_jo; jmp 79f
711: lea s_imulimm(%rip),%rsi; call emits; mov const_val(%rip),%rax; call emit_snum
    mov -136(%rbp),%rax; call emit_comma_rax_jo; jmp 79f
75: movq $0,expr_flags(%rip)
    # step21 hot: div/mod-by-const result interval (nonneg LHS)
    cmpq $0,hot_depth(%rip); je 759f
    cmpq $0,const_val(%rip); jle 759f
    cmpq $3,-120(%rbp); jne 759f
    cmpq $0,-104(%rbp); jl 759f
    cmpq $47,-40(%rbp); jne 757f
    mov -104(%rbp),%rax; cqo; idivq const_val(%rip); mov %rax,expr_lo(%rip)
    mov -112(%rbp),%rax; cqo; idivq const_val(%rip); mov %rax,expr_hi(%rip)
    movq $3,expr_flags(%rip); jmp 759f
757: movq $0,expr_lo(%rip)
    mov const_val(%rip),%rax; dec %rax; mov %rax,expr_hi(%rip)
    mov -112(%rbp),%rax; cmp expr_hi(%rip),%rax; jge 758f
    mov %rax,expr_hi(%rip)
758: mov -112(%rbp),%rax; cmp const_val(%rip),%rax; jge 7591f
    mov -104(%rbp),%rax; mov %rax,expr_lo(%rip)
7591: movq $3,expr_flags(%rip)
759: cmpq $1,const_val(%rip); jne 750f
    cmpq $47,-40(%rbp); je 79f
    lea s_zero(%rip),%rsi; call emits; jmp 79f
750: call pow2_k; cmp $0,%rax; jl 751f
    push %rax
    cmpq $47,-40(%rbp); je 752f
    # signed mod 2^k: mask, then fix sign (C truncation semantics)
    incq labelctr(%rip)
    lea s_modpow_pre(%rip),%rsi; call emits
    mov const_val(%rip),%rax; dec %rax; call emitnum
    lea s_modpow_mid(%rip),%rsi; call emits
    mov labelctr(%rip),%rax; lea s_Lok(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
    lea s_test_rax_je(%rip),%rsi; call emits
    mov labelctr(%rip),%rax; lea s_Lok(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
    lea s_subimm(%rip),%rsi; call emits; mov const_val(%rip),%rax; call emitnum
    lea s_comma_rax(%rip),%rsi; call emits
    mov labelctr(%rip),%rax; lea s_Lok(%rip),%rsi; call emitlabel; lea s_colon(%rip),%rsi; call emits
    pop %rax; jmp 79f
752: # signed div 2^k: bias negative values, arithmetic shift
    lea s_divpow_pre(%rip),%rsi; call emits
    mov const_val(%rip),%rax; dec %rax; call emitnum
    lea s_divpow_mid(%rip),%rsi; call emits
    pop %rax; call emitnum; lea s_comma_rax(%rip),%rsi; call emits; jmp 79f
751: # magic div/mod: lhs proven [0,2^31), const d in 3..2^31-1 non-pow2
    cmpq $3,-120(%rbp); jne 7510f
    cmpq $0,-104(%rbp); jl 7510f
    cmpq $2147483647,-112(%rbp); jg 7510f
    cmpq $3,const_val(%rip); jl 7510f
    cmpq $2147483647,const_val(%rip); jg 7510f
    xor %rbx,%rbx # s
7511: mov $1,%rax; mov %rbx,%rcx; add $32,%rcx; shl %cl,%rax
    xor %rdx,%rdx; divq const_val(%rip)
    test %rdx,%rdx; jz 7512f; inc %rax
7512: movabs $2147483648,%rcx; cmp %rcx,%rax; jae 7513f; inc %rbx; jmp 7511b
7513: mov %rax,-136(%rbp) # M
    cmpq $47,-40(%rbp); je 7514f
    lea s_mov_rax_rdx(%rip),%rsi; call emits
7514: lea s_movabs_rcx(%rip),%rsi; call emits
    mov -136(%rbp),%rax; call emitnum
    lea s_immend_rcx(%rip),%rsi; call emits
    lea s_imul_rcx_nojo(%rip),%rsi; call emits
    lea s_shr_imm(%rip),%rsi; call emits
    lea 32(%rbx),%rax; call emitnum
    lea s_comma_rax(%rip),%rsi; call emits
    cmpq $47,-40(%rbp); je 79f
    lea s_imulimm(%rip),%rsi; call emits
    mov const_val(%rip),%rax; call emitnum
    lea s_comma_rax(%rip),%rsi; call emits
    lea s_sub_rax_rdx(%rip),%rsi; call emits
    lea s_mov_rdx_rax(%rip),%rsi; call emits
    jmp 79f
7510: lea s_movimm_rcx(%rip),%rsi; call emits; mov const_val(%rip),%rax; call emit_snum
    lea s_immend_rcx(%rip),%rsi; call emits
    cmpq $47,-40(%rbp); je 76f; lea s_mod(%rip),%rsi; jmp 77f
76: lea s_div(%rip),%rsi
77: call emits; jmp 79f
72: lea s_movimm_rcx(%rip),%rsi; call emits; mov const_val(%rip),%rax; call emit_snum
    lea s_immend_rcx(%rip),%rsi; call emits
    cmpq $0,-136(%rbp); je 721f; lea s_imul_rcx_nojo(%rip),%rsi; jmp 722f
721: lea s_imul_rcx(%rip),%rsi
722: call emits
79: movq $1,expr_type(%rip); movq $1,-80(%rbp); movq $0,-24(%rbp); movq $0,const_valid(%rip)
    mov expr_lo(%rip),%rax; mov %rax,-104(%rbp); mov expr_hi(%rip),%rax; mov %rax,-112(%rbp)
    mov expr_flags(%rip),%rax; mov %rax,-120(%rbp); jmp 1b


pm_s46: # new scalar / SIMD mul-div-mod; lhs %rax -80 kind -88 aux -40 op
    push fdest(%rip); push fdest_done(%rip)
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    lea s_push(%rip),%rsi; call emits; incq pos(%rip); call parse_unary
    cmpq $6,-80(%rbp); je pm_s46_simd_chk
    mov -80(%rbp),%rdi; call s46_rhs_ok; jmp pm_s46_go
pm_s46_simd_chk:
    cmpq $6,expr_type(%rip); jne die_type
    mov expr_aux(%rip),%rax; cmp -88(%rbp),%rax; jne die_type
pm_s46_go:
    lea s46s_mov_rax_rcx(%rip),%rsi; call emits
    lea s46s_pop_rax(%rip),%rsi; call emits
    cmpq $6,-80(%rbp); je pm_s46_simd
    mov -80(%rbp),%rdi; mov -40(%rbp),%rsi; call s46_emit_arith
    jmp pm_s46_done
pm_s46_simd:
    mov $6,%rdi; mov -88(%rbp),%rsi; call s46_cat
    mov %rax,%rdi; mov -40(%rbp),%rsi; call s46_emit_simd
pm_s46_done:
    pop %rax; mov %rax,fdest_done(%rip)
    pop %rax; mov %rax,fdest(%rip)
    mov -80(%rbp),%rax; mov %rax,expr_type(%rip)
    mov -88(%rbp),%rax; mov %rax,expr_aux(%rip)
    movq $0,-24(%rbp); call clear_const
    movq $0,-72(%rbp); movq $0,-64(%rbp); movq $-1,-128(%rbp)
    jmp pm_loop
emit_sret_copy: # if cur_sret_size: copy payload words %rax->sret ptr, %rax=ptr
    cmpq $0,cur_sret_size(%rip); je 9f
    push %rbx
    lea s_mov(%rip),%rsi; call emits
    mov cur_sret_slot(%rip),%rax; call emit_slot_stack; lea s_comma_rcx(%rip),%rsi; call emits
    xor %rbx,%rbx
2:  cmp cur_sret_size(%rip),%rbx; jae 3f
    lea s_mov_off_rax(%rip),%rsi; call emits
    mov %rbx,%rax; imul $8,%rax; call emitnum; lea s_rax_r8_end(%rip),%rsi; call emits
    lea s_mov_r8(%rip),%rsi; call emits
    mov %rbx,%rax; imul $8,%rax; call emitnum; lea s_rcx_end(%rip),%rsi; call emits
    inc %rbx; jmp 2b
3:  lea s_mov_rcx_rax(%rip),%rsi; call emits; pop %rbx
9:  ret
emit_sret_zero: # fallthrough of sret fn: zero-fill temp, %rax = sret ptr
    push %rbx
    lea s_mov(%rip),%rsi; call emits
    mov cur_sret_slot(%rip),%rax; call emit_slot_stack; lea s_comma_rcx(%rip),%rsi; call emits
    xor %rbx,%rbx
2:  cmp cur_sret_size(%rip),%rbx; jae 3f
    lea s_movq0(%rip),%rsi; call emits
    mov %rbx,%rax; imul $8,%rax; call emitnum; lea s_rcx_end(%rip),%rsi; call emits
    inc %rbx; jmp 2b
3:  lea s_mov_rcx_rax(%rip),%rsi; call emits; pop %rbx; ret
parse_unary:
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov $45,%rdi; call acceptc; test %rax,%rax; jnz 1f
    mov $33,%rdi; call acceptc; test %rax,%rax; jnz 2f
    call parse_atom
postfix_loop:
    mov $63,%rdi; call acceptc; test %rax,%rax; jz pf_dot
    cmpq $9,expr_type(%rip); je pf_q; cmpq $10,expr_type(%rip); jne die_type
pf_q: # step46: payload type may differ from fn return payload;
    # only Result error type must match. Composite payloads wired.
    mov fn_ret_type(%rip),%rax; cmp expr_type(%rip),%rax; jne die_type
    cmpq $10,expr_type(%rip); jne pf_qgo
    mov fn_ret_aux(%rip),%rdi; mov $1,%rsi; call pool_arg
    push %rax; push %rdx
    mov expr_aux(%rip),%rdi; mov $1,%rsi; call pool_arg
    mov %rdx,%rcx; mov %rax,%rdx
    pop %rsi; pop %rdi
    call types_compat; test %rax,%rax; jz die_type
pf_qgo:
    mov expr_aux(%rip),%rdi; xor %rsi,%rsi; call pool_arg
    test %rax,%rax; jz die_type
    push %rax; push %rdx
    incq labelctr(%rip); push labelctr(%rip)
    lea s_test_rdx(%rip),%rsi; call emits
    lea s_je(%rip),%rsi; call emits; mov (%rsp),%rax; lea s_Lok(%rip),%rsi; call emitlabel
    lea s_nl(%rip),%rsi; call emits
    call emit_sret_copy
    mov defer_base(%rip),%rdi; call emit_defers
    lea s_jmp(%rip),%rsi; call emits; mov ret_label(%rip),%rax; mov ret_prefix(%rip),%rsi; call emitlabel
    lea s_nl(%rip),%rsi; call emits
    pop %rax; lea s_Lok(%rip),%rsi; call emitlabel; lea s_colon(%rip),%rsi; call emits
    pop %rdx; pop %rax; mov %rax,expr_type(%rip); mov %rdx,expr_aux(%rip)
    mov expr_type(%rip),%rax; mov expr_aux(%rip),%rdi; call type_size
    cmpq $6,expr_type(%rip); je pf_qstruct
    cmp $2,%rax; je pf_qpair
    cmp $2,%rax; jbe pf_qdone
    push %rax
    lea s_mov_off_rax(%rip),%rsi; call emits
    pop %rax; dec %rax; imul $8,%rax; call emitnum
    lea s_rax_rdx_end(%rip),%rsi; call emits
    jmp pf_qdone
pf_qpair:
    lea s_mov_8rax_rdx(%rip),%rsi; call emits
    lea s_mov_raxmem_rax(%rip),%rsi; call emits
    jmp pf_qdone
pf_qstruct:
    cmp $1,%rax; jne pf_qdone
    mov $1,%rdi; call alloc_temp
    push %rax
    lea s_movstore2(%rip),%rsi; call emits
    mov (%rsp),%rax; call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
    pop %rax; call emit_lea_slot
pf_qdone:
    movq $0,fdest_done(%rip); call clear_const; jmp postfix_loop
pf_dot: call peekc; cmp $40,%rax; jne pf_dot2
    cmpq $23,expr_type(%rip); jne pf_done
    incq pos(%rip); call do_postfix_call; jmp postfix_loop
pf_dot2:
    call peekc; cmp $91,%rax; je pf_slice_idx
    cmp $46,%rax; jne pf_done
    # .await postfix on Future/Task
    cmpq $24,expr_type(%rip); je pf_await_chk
    cmpq $25,expr_type(%rip); jne pf_dot3
pf_await_chk:
    push pos(%rip); incq pos(%rip)
    call peekident; test %rdx,%rdx; jz pf_await_no
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    cmp $63,%rax; jne pf_await_no
    add $8,%rsp; add %rdx,pos(%rip)
    call emit_await_run; movq $0,fdest_done(%rip); jmp postfix_loop
pf_await_no:
    pop %rax; mov %rax,pos(%rip)
pf_dot3:
    cmpq $8,expr_type(%rip); je pf_len
    cmpq $6,expr_type(%rip); je pf_field
    cmpq $11,expr_type(%rip); je pf_field
    cmpq $12,expr_type(%rip); je pf_field
    cmpq $36,expr_type(%rip); je pf_field
    cmpq $37,expr_type(%rip); je pf_field
    jmp pf_done
pf_slice_idx:
    cmpq $6,expr_type(%rip); jne pf_done
    mov $6,%rdi; mov expr_aux(%rip),%rsi; call s46_holder
    test %rax,%rax; jz pf_done
    incq pos(%rip)
    mov expr_aux(%rip),%rax; call struct_entry
    push 472(%rax); push 480(%rax)
    lea s_push(%rip),%rsi; call emits
    call parse_expr
    cmpq $1,expr_type(%rip); je pf_si_ok
    cmpq $45,expr_type(%rip); jne die_type
pf_si_ok:
    mov $93,%rdi; call expectc
    lea s46s_slice_idx_expr(%rip),%rsi; call emits
    pop %rax; mov %rax,expr_aux(%rip)
    pop %rax; mov %rax,expr_type(%rip)
    movq $0,fdest_done(%rip); call clear_const; jmp postfix_loop
pf_len: incq pos(%rip); mov $23,%rdi; call acceptkw; test %rax,%rax; jz die
    mov $40,%rdi; call expectc; mov $41,%rdi; call expectc
    lea s_mov_rdx_rax(%rip),%rsi; call emits
    movq $1,expr_type(%rip)
    push expr_lo(%rip); push expr_hi(%rip); push expr_flags(%rip)
    call clear_const
    pop %rax; mov %rax,expr_flags(%rip)
    pop %rax; mov %rax,expr_hi(%rip)
    pop %rax; mov %rax,expr_lo(%rip)
    jmp postfix_loop
pf_field: incq pos(%rip)
    cmpq $6,expr_type(%rip); jne pf_ident
    mov $6,%rdi; mov expr_aux(%rip),%rsi; call s46_cat
    test %rax,%rax; jz pf_ident
    push %rax
    call s46_digit_at; cmp $0,%rax; jl pf_synth_len
    cmpq $1,(%rsp); je pf_lane; cmpq $4,(%rsp); je pf_lane
    cmpq $5,(%rsp); jne die_type
pf_lane:
    add %rdx,pos(%rip); push %rax
    mov expr_aux(%rip),%rax; call struct_entry
    mov 16(%rax),%rcx; cmp %rcx,(%rsp); jae die_type
    mov expr_aux(%rip),%rax; call struct_entry
    mov %rax,%rdi; mov (%rsp),%rsi; call member_info
    add $16,%rsp
    mov member_off(%rip),%rdi; mov member_type(%rip),%rsi
    mov member_aux(%rip),%rdx
    push %rsi; push %rdx; call emit_field_from_ptr
    pop %rdx; pop %rsi
    mov %rsi,expr_type(%rip); mov %rdx,expr_aux(%rip)
    movq $0,fdest_done(%rip); call clear_const; jmp postfix_loop
pf_synth_len:
    cmpq $2,(%rsp); je pf_len_ok; cmpq $3,(%rsp); jne die_type
pf_len_ok:
    add $8,%rsp
    mov $23,%rdi; call acceptkw; test %rax,%rax; jz die
    mov $40,%rdi; call expectc; mov $41,%rdi; call expectc
    lea s46s_slice_len(%rip),%rsi; call emits
    movq $1,expr_type(%rip); movq $0,expr_aux(%rip)
    movq $0,fdest_done(%rip); call clear_const; jmp postfix_loop
pf_ident:
    call peekident; test %rdx,%rdx; jz die
    push %rax; push %rdx; add %rdx,pos(%rip)
    call peekc; cmp $40,%rax; jne pf_field_go
    mov 8(%rsp),%rdi; mov (%rsp),%rsi; call is_drop_method_name
    test %rax,%rax; jz pf_field_go
    cmpq $36,expr_type(%rip); je pf_field_go
    cmpq $37,expr_type(%rip); je pf_field_go
    mov expr_aux(%rip),%rdi; call has_drop_impl; test %rax,%rax; jnz die_drop
pf_field_go:
    cmpq $36,expr_type(%rip); je pf_ptr
    cmpq $37,expr_type(%rip); jne pf_decl
pf_ptr:
    cmpq $0,unsafe_depth(%rip); je die_unsafe
    mov expr_aux(%rip),%rdi; xor %rsi,%rsi; call pool_arg
    cmp $6,%rax; jne die_type; mov %rdx,%rax; jmp pf_decl2
pf_decl:
    mov expr_aux(%rip),%rax
pf_decl2:
    call struct_entry
    pop %rdx; pop %rsi; call find_member; cmp $0,%rax; jl die_unknown
    push member_type(%rip); push member_aux(%rip); push member_off(%rip)
    mov (%rsp),%rdi; mov 16(%rsp),%rsi; mov 8(%rsp),%rdx
    call emit_field_from_ptr
    pop %rax; pop %rax; mov %rax,expr_aux(%rip)
    pop %rax; mov %rax,expr_type(%rip)
    movq $0,expr_flags(%rip); movq $0,fdest_done(%rip); call clear_const
    jmp postfix_loop
pf_done: leave; ret
1:  movq $45,-8(%rbp); jmp 3f
2:  movq $33,-8(%rbp)
3:  mov outpos(%rip),%rax; mov %rax,-16(%rbp)
    mov flushctr(%rip),%rax; mov %rax,-24(%rbp)
    call parse_unary
    cmpq $45,-8(%rbp); je 31f; cmpq $2,expr_type(%rip); jne die_type; jmp 32f
31: cmpq $28,expr_type(%rip); je 311f
    cmpq $38,expr_type(%rip); jb pu_no_s46
    cmpq $48,expr_type(%rip); ja pu_no_s46
    cmpq $48,expr_type(%rip); je pu_f32
    cmpq $41,expr_type(%rip); jae pu_chk46
    jmp pu_neg
pu_chk46:
    cmpq $46,expr_type(%rip); jne die_type
pu_neg:
    lea s_neg_nojo(%rip),%rsi; call emits
    mov expr_type(%rip),%rdi; push %rdi; call s46_emit_range; pop %rdi
    cmp $46,%rdi; jne pu_done
    lea s46s_jo(%rip),%rsi; call emits; jmp pu_done
pu_f32:
    lea s46s_f32_neg(%rip),%rsi; call emits
pu_done:
    call clear_const; leave; ret
pu_no_s46:
    cmpq $1,expr_type(%rip); jne die_type; jmp 32f
311: cmpq $0,fdest(%rip); je 312f; cmpq $0,fdest_done(%rip); je 313f
    call emit_fdest_to_rax
    lea s_fneg(%rip),%rsi; call emits
    movq $0,fdest_done(%rip); call emit_fdest_from_rax; jmp 314f
313: lea s_fneg(%rip),%rsi; call emits; call emit_fdest_from_rax; jmp 314f
312: lea s_fneg(%rip),%rsi; call emits
314: mov s46_lit(%rip),%rax; push %rax; call clear_const
    pop %rax; mov %rax,s46_lit(%rip)
    movq $28,expr_type(%rip); leave; ret
32: cmpq $0,const_valid(%rip); je 5f
    mov const_val(%rip),%rax
    cmpq $45,-8(%rbp); je 4f
    test %rax,%rax; sete %al; movzbq %al,%rax; jmp 41f
4:  neg %rax; mov %rax,s46_litval(%rip)
41: push %rax
    mov -24(%rbp),%rax; cmp flushctr(%rip),%rax; jne 42f
    mov -16(%rbp),%rax; mov %rax,outpos(%rip)
    pop %rax; call emit_fold_mov; cmpq $45,-8(%rbp); je 411f; movq $2,expr_type(%rip); leave; ret
411: movq $1,expr_type(%rip); leave; ret
42: pop %rax; push %rax
    cmpq $45,-8(%rbp); je 43f; lea s_not(%rip),%rsi; jmp 44f
43: lea s_neg(%rip),%rsi
44: call emits; pop %rax; call set_const; cmpq $45,-8(%rbp); je 441f; movq $2,expr_type(%rip); leave; ret
441: movq $1,expr_type(%rip); leave; ret
5:  cmpq $45,-8(%rbp); je 51f; lea s_not(%rip),%rsi; call emits
    call clear_const; movq $2,expr_type(%rip); leave; ret
51: cmpq $3,expr_flags(%rip); jne 53f
    movabs $-9223372036854775808,%rax; cmp %rax,expr_lo(%rip); je 53f
    mov expr_lo(%rip),%rax; neg %rax; mov expr_hi(%rip),%rcx; neg %rcx
    mov %rax,expr_hi(%rip); mov %rcx,expr_lo(%rip)
    lea s_neg_nojo(%rip),%rsi; call emits
    movq $0,const_valid(%rip); movq $1,expr_type(%rip); leave; ret
53: lea s_neg(%rip),%rsi; call emits; call clear_const; movq $1,expr_type(%rip); leave; ret
s46_tuple_ahead: # pos at '(' -> rax 1 if tuple literal
    push %rbx; push %r12; push %r13
    mov pos(%rip),%rbx; inc %rbx; xor %r12,%r12; xor %r13,%r13
1:  cmp endp(%rip),%rbx; jae 9f
    movzbq (%rbx),%rcx
    cmp $32,%rcx; je 11f; cmp $9,%rcx; je 11f
    cmp $10,%rcx; je 11f; cmp $13,%rcx; jne 12f
11: inc %rbx; jmp 1b
12: cmp $41,%rcx; je 8f
    jmp 2f
2:  cmp endp(%rip),%rbx; jae 9f
    movzbq (%rbx),%rcx
    cmp $34,%rcx; je 3f
    cmp $39,%rcx; je 4f
    cmp $40,%rcx; je 21f; cmp $91,%rcx; je 21f; cmp $123,%rcx; je 21f
    cmp $41,%rcx; je 22f; cmp $93,%rcx; je 22f; cmp $125,%rcx; je 22f
    cmp $44,%rcx; jne 23f
    test %r12,%r12; jz 8f
23: inc %rbx; jmp 2b
21: inc %r12; inc %rbx; jmp 2b
22: test %r12,%r12; jz 9f; dec %r12; inc %rbx; jmp 2b
3:  inc %rbx
31: cmp endp(%rip),%rbx; jae 9f
    movzbq (%rbx),%rcx; inc %rbx
    cmp $92,%rcx; jne 32f; inc %rbx; jmp 31b
32: cmp $34,%rcx; jne 31b; jmp 2b
4:  mov %rbx,%rdi; mov endp(%rip),%rsi; push %rbx
    call s46_scan_char; pop %rbx
    cmp $0,%rax; jl 41f; add %rdx,%rbx; jmp 2b
41: inc %rbx; jmp 2b
8:  mov $1,%rax; jmp 99f
9:  xor %eax,%eax
99: pop %r13; pop %r12; pop %rbx; ret
do_tuple_lit: # pos at '('
    push %rbp; mov %rsp,%rbp; sub $96,%rsp; push %rbx
    movq $-1,-8(%rbp); movq $0,-16(%rbp)
    cmpq $6,hint_kind(%rip); jne 1f
    mov $6,%rdi; mov hint_aux(%rip),%rsi; call s46_cat
    cmp $1,%rax; jne 1f
    mov hint_aux(%rip),%rax; mov %rax,-8(%rbp)
1:  movq $1,s46_syn_cat(%rip); movq $0,s46_syn_ek(%rip); movq $0,s46_syn_ea(%rip)
    mov $32,%rdi; call alloc_temp; mov %rax,-24(%rbp)
    incq pos(%rip)
    mov $41,%rdi; call acceptc; test %rax,%rax; jz 2f
    cmpq $0,-8(%rbp); jl 11f
    mov -8(%rbp),%rax; call struct_entry
    cmpq $0,16(%rax); jne die_type
11: lea s_zero(%rip),%rsi; call emits
    lea s_movstore2(%rip),%rsi; call emits
    mov -24(%rbp),%rax; call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
    movq $0,s46_syn_n(%rip); call s46_synth
    mov %rax,expr_aux(%rip); movq $6,expr_type(%rip)
    mov -24(%rbp),%rax; call emit_lea_slot
    call clear_const; pop %rbx; leave; ret
2:  xor %rbx,%rbx
21: cmp $8,%rbx; jae die_type
    movq $0,-32(%rbp); movq $0,-40(%rbp); movq $-1,-48(%rbp)
    cmpq $0,-8(%rbp); jl 22f
    mov -8(%rbp),%rax; call struct_entry
    cmp %rbx,16(%rax); jbe die_type
    mov %rax,%rdi; mov %rbx,%rsi; push %rbx; call member_info; pop %rbx
    mov member_type(%rip),%rax; mov %rax,-32(%rbp)
    mov member_aux(%rip),%rax; mov %rax,-40(%rbp)
    mov member_off(%rip),%rax; mov %rax,-48(%rbp)
22: mov -32(%rbp),%rax; mov %rax,hint_kind(%rip)
    mov -40(%rbp),%rax; mov %rax,hint_aux(%rip)
    push %rbx; call parse_expr; pop %rbx
    mov expr_type(%rip),%rax; mov %rax,-56(%rbp)
    mov expr_aux(%rip),%rax; mov %rax,-64(%rbp)
    cmpq $13,-56(%rbp); je die_type; cmpq $3,-56(%rbp); je die_type
    cmpq $0,-32(%rbp); je 23f
    mov -32(%rbp),%rdi; mov -40(%rbp),%rsi; push %rbx
    call check_expr_typed; pop %rbx
    mov -32(%rbp),%rax; mov %rax,-56(%rbp)
    mov -40(%rbp),%rax; mov %rax,-64(%rbp)
23: lea s46_syn_t(%rip),%rcx; mov -56(%rbp),%rax; mov %rax,(%rcx,%rbx,8)
    lea s46_syn_a(%rip),%rcx; mov -64(%rbp),%rax; mov %rax,(%rcx,%rbx,8)
    mov -56(%rbp),%rax; mov -64(%rbp),%rdi; push %rbx
    call type_size; pop %rbx; mov %rax,-72(%rbp)
    cmpq $0,-48(%rbp); jge 24f
    mov -16(%rbp),%rax; mov %rax,-48(%rbp)
24: mov -48(%rbp),%rax; add -72(%rbp),%rax; cmp $32,%rax; ja die_type
    cmp -16(%rbp),%rax; jbe 25f; mov %rax,-16(%rbp)
25: mov -24(%rbp),%rdi; add $31,%rdi; sub -48(%rbp),%rdi
    mov -56(%rbp),%rsi; mov -64(%rbp),%rdx; push %rbx
    call emit_store_typed_word0; pop %rbx
    inc %rbx
    mov $44,%rdi; call acceptc; test %rax,%rax; jz 3f
    mov $41,%rdi; call acceptc; test %rax,%rax; jnz 4f
    jmp 21b
3:  mov $41,%rdi; call expectc
4:  cmpq $0,-8(%rbp); jl 5f
    mov -8(%rbp),%rax; call struct_entry
    cmp %rbx,16(%rax); jne die_type
    mov -8(%rbp),%rax; mov %rax,expr_aux(%rip); jmp 6f
5:  mov %rbx,s46_syn_n(%rip); call s46_synth
    mov %rax,expr_aux(%rip)
6:  movq $6,expr_type(%rip)
    mov -24(%rbp),%rax; add $31,%rax; call emit_lea_slot
    call clear_const; pop %rbx; leave; ret
do_char_lit: # pos at '
    mov pos(%rip),%rdi; mov endp(%rip),%rsi; call s46_scan_char
    cmp $0,%rax; jl die
    add %rdx,pos(%rip)
    push %rax; lea s_movimm(%rip),%rsi; call emits; pop %rax
    push %rax; call emitnum; lea s_immend(%rip),%rsi; call emits
    pop %rax; mov %rax,s46_litval(%rip); movq $1,s46_lit(%rip)
    movq $47,expr_type(%rip); movq $0,expr_aux(%rip)
    movq $0,const_valid(%rip); movq $0,expr_flags(%rip)
    ret
parse_atom:
    movq $-1,last_bare_idx(%rip)
    movq $0,s46_lit(%rip)
    call peekc
    cmp $124,%rax; je do_closure_literal
    cmp $34,%rax; je parse_string
    cmp $38,%rax; je parse_borrow
    cmp $42,%rax; je parse_deref
    cmp $39,%rax; je do_char_lit
    cmp $40,%rax; jne 1f
    call s46_tuple_ahead; test %rax,%rax; jnz do_tuple_lit
    incq pos(%rip); call parse_expr; mov $41,%rdi; call expectc; ret
1:  cmp $48,%rax; jb 2f; cmp $57,%rax; ja 2f; jmp parse_number
2:  cmp $224,%rax; jne 3f
    mov pos(%rip),%rax; cmpb $167,1(%rax); jne 3f; jmp parse_number_bn
3:  call peekident; test %rdx,%rdx; jz die
    push %rax; push %rdx; call kwid
    cmp $7,%rax; je atom_true; cmp $8,%rax; je atom_false
    cmp $18,%rax; je ctor_some; cmp $19,%rax; je ctor_none
    cmp $21,%rax; je ctor_ok; cmp $22,%rax; je ctor_err
    cmp $38,%rax; je do_builtin
    cmp $39,%rax; je do_builtin
    cmp $57,%rax; je do_spawn
    cmp $59,%rax; je do_builtin25; cmp $60,%rax; je do_builtin25
    cmp $61,%rax; je do_builtin25
    cmp $76,%rax; je do_builtin25; cmp $77,%rax; je do_builtin25
    cmp $91,%rax; je do_simd_ctor; cmp $92,%rax; je do_simd_ctor
    cmp $93,%rax; jb pa_no_s46b; cmp $99,%rax; jbe do_s46_builtin
pa_no_s46b:
    cmp $63,%rax; je do_await_prefix
    cmp $74,%rax; je do_forget
    cmp $100,%rax; je do_panic
    cmp $101,%rax; je do_catch
    cmp $66,%rax; jb pa_kw2; cmp $70,%rax; jbe do_async_builtin
pa_kw2:
    cmp $62,%rax; je die_type; cmp $64,%rax; je die_type
    cmp $65,%rax; je die_type
    cmp $45,%rax; jb 30f; cmp $56,%rax; jbe do_builtin
30: cmp $24,%rax; jb 31f; cmp $31,%rax; jbe do_builtin
31:
    pop %rdx; pop %rax; push %rax; push %rdx; add %rdx,pos(%rip)
    call clear_const
    call peekc; cmp $58,%rax; jne 32f
    mov pos(%rip),%rax; cmpb $58,1(%rax); jne do_enum_ctor
    cmpb $60,2(%rax); je do_generic_explicit
    mov 8(%rsp),%rdi; mov (%rsp),%rsi; call tr_maybe_assoc
    test %rax,%rax; jz do_enum_ctor
    add $16,%rsp; ret
32:
    cmp $123,%rax; jne atom_call_check
    mov 8(%rsp),%rax; mov (%rsp),%rdx; call findvaridx; cmp $0,%rax; jge atom_var_path
    mov 8(%rsp),%rax; mov (%rsp),%rdx; call find_struct; cmp $0,%rax; jl atom_var_path
    jmp do_struct_lit
atom_call_check:
    mov $40,%rdi; call acceptc; test %rax,%rax; jnz do_call
    mov $91,%rdi; call acceptc; test %rax,%rax; jnz do_index
    call peekc; cmp $46,%rax; jne atom_var_path
    mov 8(%rsp),%rdi; mov (%rsp),%rsi; call tr_maybe_method
    test %rax,%rax; jz do_field_access
    add $16,%rsp; ret
atom_var_path:
    pop %rdx; pop %rax
    mov %rax,cur_fn_name_ptr(%rip); mov %rdx,cur_fn_name_len(%rip)
    call findvaridx; cmp $0,%rax; jge av_var
    xor %rcx,%rcx
cg_id1: cmp gp_n(%rip),%rcx; jae cg_id9
    lea subst_kind(%rip),%rax; cmpq $50,(%rax,%rcx,8); jne cg_id8
    lea gp_lens(%rip),%rax; mov (%rax,%rcx,8),%rax; cmp cur_fn_name_len(%rip),%rax; jne cg_id8
    lea gp_ptrs(%rip),%rax; mov (%rax,%rcx,8),%rsi; xor %rdx,%rdx
cg_id2: cmp cur_fn_name_len(%rip),%rdx; jae cg_id7
    mov cur_fn_name_ptr(%rip),%rax; mov (%rax,%rdx),%al; cmp %al,(%rsi,%rdx); jne cg_id8; inc %rdx; jmp cg_id2
cg_id7: lea subst_aux(%rip),%rax; mov (%rax,%rcx,8),%rax
    push %rax; lea s_movimm(%rip),%rsi; call emits; pop %rax; call emitnum
    lea s_comma_rax(%rip),%rsi; call emits
    movq $1,expr_type(%rip); movq $0,expr_aux(%rip); call clear_const; ret
cg_id8: inc %rcx; jmp cg_id1
cg_id9:
    mov cur_fn_name_ptr(%rip),%rdi; mov cur_fn_name_len(%rip),%rsi
    jmp fn_value
av_var:
    mov %rax,last_bare_idx(%rip)
    call check_not_moved
    push %rax; mov %rax,%rdi; call check_whole_not_partial; pop %rax
    push %rax; mov %rax,%rdi; call copy_var_targets_expr; pop %rax
    movq $0,expr_origin(%rip)
    cmp cur_param_count(%rip),%rax; jb 341f
    cmpq $0,inline_active(%rip); je 34f
    lea s46_inline_param(%rip),%rcx; cmpq $0,(%rcx,%rax,8); je 34f
341: push %rax; call varentry; mov 40(%rax),%rdx; mov 24(%rax),%rcx; pop %rax
    cmp $4,%rcx; je 35f; cmp $5,%rcx; je 35f
    cmp $11,%rcx; je 35f; cmp $12,%rcx; je 35f
    cmp $16,%rcx; je 35f; cmp $17,%rcx; je 35f
    cmp $21,%rcx; je 35f; cmp $22,%rcx; je 35f; cmp $26,%rcx; je 35f; cmp $27,%rcx; je 35f
    cmp $29,%rcx; je 35f; cmp $30,%rcx; je 35f
    cmp $31,%rcx; je 35f; cmp $32,%rcx; je 35f
    push %rax; mov %rcx,%rdi; mov %rdx,%rsi; call s46_holder
    test %rax,%rax; pop %rax; jz 34f
35: movq $1,expr_origin(%rip)
34: push %rax; call rng_expr_from_var; pop %rax
    push %rax; call varentry; cmpq $1,24(%rax); pop %rax; je 33f
    push %rax; call varentry; cmpq $8,24(%rax); pop %rax; je 33f
    movq $0,expr_flags(%rip)
33: call varentry; push %rax
    mov 24(%rax),%rcx; mov %rcx,expr_type(%rip)
    mov 40(%rax),%rcx; mov %rcx,expr_aux(%rip)
    movq $0,const_valid(%rip)
    cmpq $28,expr_type(%rip); jne 331f; cmpq $0,fdest(%rip); je 331f
    mov (%rsp),%rax; mov 16(%rax),%rax; cmp $5000,%rax; jb 332f
    cmp $5007,%rax; ja 332f; sub $4992,%rax; mov %rax,%rdi
    call fdest_reg; mov %rax,%rsi; call emit_movsd_rr; jmp 333f
332: lea s_movq(%rip),%rsi; call emits
    mov (%rsp),%rax; mov 16(%rax),%rax; cmp $6,%rax; ja 334f
    mov %rax,%rcx; mov borrowed_bitmap(%rip),%rdx; bt %rcx,%rdx; jnc 334f
    push %rax; lea s_minus(%rip),%rsi; call emits; pop %rax
    add $6,%rax; imul $8,%rax; call emitnum; lea s_rbp(%rip),%rsi; call emits
    jmp 335f
334: mov (%rsp),%rax; mov 16(%rax),%rax; call emit_var_operand
335: lea s_comma(%rip),%rsi; call emits
    call fdest_reg; call emit_xmm_reg; lea s_nl(%rip),%rsi; call emits
333: movq $1,fdest_done(%rip); pop %rax; ret
331: pop %rax; jmp emit_load_var_typed
ctor_some: pop %rdx; pop %rax; add %rdx,pos(%rip); movq $9,ctor_type(%rip); movq $0,ctor_tag(%rip); jmp ctor_payload
ctor_ok: pop %rdx; pop %rax; add %rdx,pos(%rip); movq $10,ctor_type(%rip); movq $0,ctor_tag(%rip); jmp ctor_payload
ctor_err: pop %rdx; pop %rax; add %rdx,pos(%rip); movq $10,ctor_type(%rip); movq $1,ctor_tag(%rip); jmp ctor_payload
ctor_none: pop %rdx; pop %rax; add %rdx,pos(%rip)
    movq $9,expr_type(%rip); movq $0,expr_aux(%rip)
    cmpq $9,hint_kind(%rip); jne 1f
    mov hint_aux(%rip),%rax; mov %rax,expr_aux(%rip)
    mov $9,%rax; mov hint_aux(%rip),%rdi; call type_size; cmp $2,%rax; jbe 1f
    dec %rax; push %rax; mov %rax,%rdi; call alloc_temp
    pop %rcx; add %rcx,%rax; dec %rax; call emit_lea_slot
    lea s_movimm_rdx(%rip),%rsi; call emits; mov $1,%rax; call emitnum
    lea s_rdx_nl(%rip),%rsi; call emits; jmp 2f
1:  lea s_zero_rdx1(%rip),%rsi; call emits
2:  movq $0,hint_kind(%rip); jmp clear_const
ctor_payload: # Some/Ok/Err(payload), hint may give full Option/Result type
    call fdest_push_clear
    push %rbp; mov %rsp,%rbp; sub $80,%rsp
    mov ctor_type(%rip),%rax; mov %rax,-8(%rbp)
    mov ctor_tag(%rip),%rax; mov %rax,-16(%rbp)
    movq $0,-24(%rbp); movq $0,-32(%rbp); movq $0,-40(%rbp)
    mov hint_kind(%rip),%rax; cmp -8(%rbp),%rax; jne 1f
    mov hint_aux(%rip),%rax; mov %rax,-24(%rbp)
    mov %rax,%rdi; xor %rsi,%rsi; cmpq $10,-8(%rbp); jne 11f
    mov -16(%rbp),%rsi
11: call pool_arg; mov %rax,-32(%rbp); mov %rdx,-40(%rbp)
1:  mov -32(%rbp),%rax; mov %rax,hint_kind(%rip)
    mov -40(%rbp),%rax; mov %rax,hint_aux(%rip)
    mov $40,%rdi; call expectc
    mov $41,%rdi; xor %rsi,%rsi; call check_partial_move
    mov $41,%rdi; call bare_var_ahead; mov %rax,-64(%rbp)
    call s46_dc_owner; mov %rax,%rdi
    call s46_dc_odepth; mov %rax,%rsi
    mov -8(%rbp),%rdx; xor %rcx,%rcx; call s46_dc_begin
    call parse_expr
    call s46_dc_end
    mov expr_type(%rip),%rax; mov %rax,-48(%rbp)
    mov expr_aux(%rip),%rax; mov %rax,-56(%rbp)
    mov -48(%rbp),%rax; call valid_member_kind; test %rax,%rax; jz die_type
    cmpq $0,-32(%rbp); je 2f
    mov -32(%rbp),%rdi; mov -40(%rbp),%rsi; call check_expr_typed
2:  mov $41,%rdi; call expectc
    mov -64(%rbp),%rdi; call move_bare
    call apply_partial_move
    mov -48(%rbp),%rax; call is_ref_type; test %rax,%rax; jz cp_nodangle
    mov block_depth(%rip),%rdi; call check_dangling
cp_nodangle:
    cmpq $6,-48(%rbp); jne cp_mat
    mov $6,%rax; mov -56(%rbp),%rdi; call type_size; cmp $1,%rax; jne cp_mat
    lea s_deref_rax(%rip),%rsi; call emits # size-1 struct payload: word, not ptr
cp_mat: mov -48(%rbp),%rdi; mov -56(%rbp),%rsi; call materialize_pair
    lea s_movimm_rdx(%rip),%rsi; call emits; mov -16(%rbp),%rax; call emitnum
    lea s_rdx_nl(%rip),%rsi; call emits
    mov -8(%rbp),%rax; mov %rax,expr_type(%rip)
    cmpq $0,-24(%rbp); je 3f
    mov -24(%rbp),%rax; mov %rax,expr_aux(%rip); jmp 9f
3:  cmpq $9,-8(%rbp); jne 4f
    mov $9,%rdi; mov -48(%rbp),%rsi; mov -56(%rbp),%rdx
    xor %rcx,%rcx; xor %r8,%r8; call intern_type
    mov %rax,expr_aux(%rip); jmp 9f
4:  cmpq $0,-16(%rbp); jne 5f
    mov $10,%rdi; mov -48(%rbp),%rsi; mov -56(%rbp),%rdx
    xor %rcx,%rcx; xor %r8,%r8; call intern_type
    mov %rax,expr_aux(%rip); jmp 9f
5:  mov $10,%rdi; xor %rsi,%rsi; xor %rdx,%rdx
    mov -48(%rbp),%rcx; mov -56(%rbp),%r8; call intern_type
    mov %rax,expr_aux(%rip)
9:  call clear_const; leave; jmp fdest_pop_restore
do_enum_ctor: # name ptr/len on stack, ':' next (Enum::Variant[(payload)])
    call fdest_push_clear
    push %rbp; mov %rsp,%rbp; sub $208,%rsp; push %rbx
    mov 16(%rbp),%rax; mov 8(%rbp),%rdx; call find_enum; cmp $0,%rax; jl die_unknown
    mov %rax,-8(%rbp) # decl (template or concrete)
    mov %rax,-48(%rbp) # concrete decl or template wildcard
    movq $0,-56(%rbp) # concrete known flag
    cmpq $7,hint_kind(%rip); jne 1f
    mov hint_aux(%rip),%rax; cmp -8(%rbp),%rax; je 11f
    call enum_entry; mov 288(%rax),%rax; cmp -8(%rbp),%rax; jne 1f
11: mov hint_aux(%rip),%rax; mov %rax,-48(%rbp); movq $1,-56(%rbp)
1:  movq $0,hint_kind(%rip)
    mov -8(%rbp),%rax; call enum_entry; cmpq $1,296(%rax); je 12f
    movq $1,-56(%rbp)
12: incq pos(%rip); mov $58,%rdi; call expectc
    call peekident; test %rdx,%rdx; jz die
    mov %rax,-16(%rbp); mov %rdx,-24(%rbp); add %rdx,pos(%rip)
    mov -48(%rbp),%rax; call enum_entry
    mov -16(%rbp),%rsi; mov -24(%rbp),%rdx; call find_member; cmp $0,%rax; jl die_unknown
    mov %rax,-32(%rbp)
    mov member_type(%rip),%rax; mov %rax,-40(%rbp)
    mov member_aux(%rip),%rax; mov %rax,-64(%rbp)
    cmpq $0,-40(%rbp); jne 2f
    mov -48(%rbp),%rax; call enum_entry; mov 312(%rax),%rax
    cmp $1,%rax; jbe 21f
    push %rax; mov %rax,%rdi; call alloc_temp
    pop %rcx; add %rcx,%rax; dec %rax; call emit_lea_slot; jmp 8f
21: lea s_zero(%rip),%rsi; call emits; jmp 8f
2:  # save subst context; init unify slots if template without hint
    mov subst_n(%rip),%rax; mov %rax,-72(%rbp); xor %rbx,%rbx
21: cmp $4,%rbx; jae 22f
    lea subst_kind(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    lea -112(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    lea subst_aux(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    lea -144(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; jmp 21b
22: cmpq $0,-56(%rbp); jne 23f
    mov -8(%rbp),%rax; call enum_entry; mov 280(%rax),%rax; mov %rax,subst_n(%rip)
    xor %rbx,%rbx
221: cmp $4,%rbx; jae 23f
    lea subst_kind(%rip),%rcx; movq $0,(%rcx,%rbx,8)
    lea subst_aux(%rip),%rcx; movq $0,(%rcx,%rbx,8)
    inc %rbx; jmp 221b
23: cmpq $0,-56(%rbp); je 231f
    mov -40(%rbp),%rax; mov %rax,hint_kind(%rip)
    mov -64(%rbp),%rax; mov %rax,hint_aux(%rip); jmp 232f
231: movq $0,hint_kind(%rip)
232: mov $40,%rdi; call expectc
    mov $41,%rdi; xor %rsi,%rsi; call check_partial_move
    mov $41,%rdi; call bare_var_ahead; mov %rax,-200(%rbp)
    call s46_dc_owner; mov %rax,%rdi
    call s46_dc_odepth; mov %rax,%rsi
    mov $7,%rdx; mov -48(%rbp),%rcx; call s46_dc_begin
    call parse_expr
    call s46_dc_end
    mov expr_type(%rip),%rax; mov %rax,-80(%rbp)
    mov expr_aux(%rip),%rax; mov %rax,-88(%rbp)
    mov $41,%rdi; call expectc
    cmpq $0,-56(%rbp); je 24f
    mov -40(%rbp),%rdi; mov -64(%rbp),%rsi; call check_expr_typed; jmp 25f
24: mov -40(%rbp),%rdi; mov -64(%rbp),%rsi
    mov -80(%rbp),%rdx; mov -88(%rbp),%rcx; call unify_type
    test %rax,%rax; jz die_type
    xor %rbx,%rbx
241: cmp subst_n(%rip),%rbx; jae 242f
    lea subst_kind(%rip),%rcx; cmpq $0,(%rcx,%rbx,8); je 25f
    inc %rbx; jmp 241b
242: xor %rbx,%rbx
243: cmp subst_n(%rip),%rbx; jae 244f
    lea subst_kind(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    lea inst_kind(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea subst_aux(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    lea inst_aux(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; jmp 243b
244: mov subst_n(%rip),%rax; mov %rax,inst_n(%rip)
    mov $1,%rdi; mov -8(%rbp),%rsi; call instantiate; mov %rax,-48(%rbp)
25: mov -200(%rbp),%rdi; call move_bare
    call apply_partial_move
    mov -80(%rbp),%rax; call is_ref_type; test %rax,%rax; jz ec_nodangle
    mov block_depth(%rip),%rdi; call check_dangling
ec_nodangle:
    cmpq $6,-80(%rbp); jne ec_mat
    mov $6,%rax; mov -88(%rbp),%rdi; call type_size; cmp $1,%rax; jne ec_mat
    lea s_deref_rax(%rip),%rsi; call emits # size-1 struct payload: word, not ptr
ec_mat: mov -80(%rbp),%rdi; mov -88(%rbp),%rsi; call materialize_pair
    # restore subst
    mov -72(%rbp),%rax; mov %rax,subst_n(%rip); xor %rbx,%rbx
251: cmp $4,%rbx; jae 8f
    lea -112(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    lea subst_kind(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -144(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    lea subst_aux(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; jmp 251b
8:  lea s_movimm_rdx(%rip),%rsi; call emits; mov -32(%rbp),%rax; call emitnum
    lea s_rdx_nl(%rip),%rsi; call emits
    mov -48(%rbp),%rax; mov %rax,expr_aux(%rip); movq $7,expr_type(%rip)
    call clear_const; pop %rbx; leave; call fdest_pop_restore; add $16,%rsp; ret
do_struct_lit: # name ptr/len on stack, '{' next
    call fdest_push_clear
    push %rbp; mov %rsp,%rbp; sub $320,%rsp; push %rbx
    mov 16(%rbp),%rax; mov 8(%rbp),%rdx; call find_struct; cmp $0,%rax; jl die_unknown
    mov %rax,-8(%rbp) # decl
    mov %rax,-48(%rbp); movq $0,-56(%rbp) # concrete known flag
    cmpq $6,hint_kind(%rip); jne 1f
    mov hint_aux(%rip),%rax; cmp -8(%rbp),%rax; je 11f
    call struct_entry; mov 288(%rax),%rax; cmp -8(%rbp),%rax; jne 1f
11: mov hint_aux(%rip),%rax; mov %rax,-48(%rbp); movq $1,-56(%rbp)
1:  movq $0,hint_kind(%rip)
    mov -8(%rbp),%rax; call struct_entry
    mov 16(%rax),%rcx; mov %rcx,-16(%rbp)
    cmpq $1,296(%rax); je 12f; movq $1,-56(%rbp)
12: cmpq $0,-56(%rbp); je 13f
    mov $6,%rax; mov -48(%rbp),%rdi; call type_size; mov %rax,-64(%rbp)
    mov %rax,%rdi; call alloc_temp; mov %rax,-24(%rbp); jmp 14f
13: mov -16(%rbp),%rdi; shl $4,%rdi; call alloc_temp; mov %rax,-24(%rbp)
    # save+init subst for inference
    mov subst_n(%rip),%rax; mov %rax,-72(%rbp); xor %rbx,%rbx
131: cmp $4,%rbx; jae 132f
    lea subst_kind(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    lea -128(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    lea subst_aux(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    lea -160(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; jmp 131b
132: mov -8(%rbp),%rax; call struct_entry; mov 280(%rax),%rax; mov %rax,subst_n(%rip)
    xor %rbx,%rbx
133: cmp $4,%rbx; jae 14f
    lea subst_kind(%rip),%rcx; movq $0,(%rcx,%rbx,8)
    lea subst_aux(%rip),%rcx; movq $0,(%rcx,%rbx,8)
    inc %rbx; jmp 133b
14: movq $0,-32(%rbp)
    call s46_dc_owner; mov %rax,%rdi
    call s46_dc_odepth; mov %rax,%rsi
    mov $6,%rdx; mov -48(%rbp),%rcx; call s46_dc_begin
    mov $123,%rdi; call expectc
2:  mov $125,%rdi; call acceptc; test %rax,%rax; jnz 9f
    call peekident; test %rdx,%rdx; jz die
    mov %rax,-80(%rbp); mov %rdx,-88(%rbp); add %rdx,pos(%rip)
    mov -48(%rbp),%rax; call struct_entry
    mov -80(%rbp),%rsi; mov -88(%rbp),%rdx; call find_member; cmp $0,%rax; jl die_unknown
    mov %rax,-40(%rbp)
    mov member_type(%rip),%rax; mov %rax,-96(%rbp)
    mov member_aux(%rip),%rax; mov %rax,-104(%rbp)
    mov member_off(%rip),%rax; mov %rax,-112(%rbp)
    mov $1,%rax; mov -40(%rbp),%rcx; shl %cl,%rax
    test -32(%rbp),%rax; jnz die_type; or %rax,-32(%rbp)
    mov $58,%rdi; call expectc
    cmpq $0,-56(%rbp); je 21f
    mov -96(%rbp),%rax; mov %rax,hint_kind(%rip)
    mov -104(%rbp),%rax; mov %rax,hint_aux(%rip); jmp 22f
21: movq $0,hint_kind(%rip)
22: mov $44,%rdi; mov $125,%rsi; call check_partial_move
    mov $44,%rdi; call bare_var_ahead; mov %rax,-192(%rbp)
    cmpq $0,-192(%rbp); jge sl_field_go
    mov $125,%rdi; call bare_var_ahead; mov %rax,-192(%rbp)
    cmpq $3,-96(%rbp); jne sl_field_go
    call peekc; cmp $91,%rax; jne sl_field_go
    incq pos(%rip); xor %rbx,%rbx
sl_arr1: mov $93,%rdi; call acceptc; test %rax,%rax; jnz sl_arr9
    cmp $64,%rbx; jae die_bounds
    push %rbx; call parse_expr; pop %rbx
    mov -104(%rbp),%rdi; xor %rsi,%rsi; push %rbx; call pool_arg; pop %rbx
    cmp $13,%rax; je sl_arr2; cmp expr_type(%rip),%rax; jne die_type
sl_arr2: lea s_push(%rip),%rsi; call emits; inc %rbx
    mov $44,%rdi; call acceptc; jmp sl_arr1
sl_arr9: test %rbx,%rbx; jz die_bounds; mov %rbx,-200(%rbp)
    mov -104(%rbp),%rdi; mov $1,%rsi; call pool_arg; mov %rax,-208(%rbp)
    cmpq $0,-56(%rbp); je sl_arr_t
    cmp -200(%rbp),%rax; jne die_type; jmp sl_arr_store
sl_arr_t: mov -104(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-216(%rbp); mov %rdx,-224(%rbp)
    cmpq $13,-216(%rbp); jne sl_arr_t2
    lea subst_kind(%rip),%rcx; mov -224(%rbp),%rax; cmpq $0,(%rcx,%rax,8); jne sl_arr_t2
    movq $1,(%rcx,%rax,8); lea subst_aux(%rip),%rcx; movq $0,(%rcx,%rax,8)
sl_arr_t2: mov $3,%rdi; mov -216(%rbp),%rsi; mov -224(%rbp),%rdx; mov -200(%rbp),%rcx; xor %r8,%r8; call intern_type
    mov %rax,-176(%rbp); movq $3,-168(%rbp)
    mov -96(%rbp),%rdi; mov -104(%rbp),%rsi; mov -168(%rbp),%rdx; mov -176(%rbp),%rcx; call unify_type
    test %rax,%rax; jz die_type
    lea -256(%rbp),%rcx; mov -40(%rbp),%rdx; mov -200(%rbp),%rax; mov %rax,(%rcx,%rdx,8)
sl_arr_store: xor %rbx,%rbx
sl_arr_s1: cmp -200(%rbp),%rbx; jae sl_arr_done
    lea s_pop_rax(%rip),%rsi; call emits
    cmpq $0,-56(%rbp); je sl_arr_st
    mov -24(%rbp),%rdi; add -64(%rbp),%rdi; dec %rdi; sub -112(%rbp),%rdi; jmp sl_arr_sw
sl_arr_st: mov -24(%rbp),%rdi; mov -16(%rbp),%rax; shl $4,%rax; add %rax,%rdi; dec %rdi
    mov -40(%rbp),%rax; shl $4,%rax; sub %rax,%rdi
sl_arr_sw: mov -200(%rbp),%rax; dec %rax; sub %rbx,%rax; sub %rax,%rdi
    mov %rdi,%rax; push %rbx; call emit_var_store; pop %rbx; inc %rbx; jmp sl_arr_s1
sl_arr_done: mov $44,%rdi; call acceptc; jmp 2b
sl_field_go: call parse_expr
    mov expr_type(%rip),%rax; mov %rax,-168(%rbp)
    mov expr_aux(%rip),%rax; mov %rax,-176(%rbp)
    cmpq $13,-168(%rbp); je die_type
    cmpq $0,-56(%rbp); je 23f
    mov -96(%rbp),%rdi; mov -104(%rbp),%rsi; call check_expr_typed; jmp 24f
23: mov -96(%rbp),%rdi; mov -104(%rbp),%rsi
    mov -168(%rbp),%rdx; mov -176(%rbp),%rcx; call unify_type
    test %rax,%rax; jz die_type
    mov -168(%rbp),%rax; mov -176(%rbp),%rdi; call type_size
    lea -256(%rbp),%rcx; mov -40(%rbp),%rdx; mov %rax,(%rcx,%rdx,8)
24: mov -192(%rbp),%rdi; call move_bare
    call apply_partial_move
    mov -96(%rbp),%rax; call is_ref_type; test %rax,%rax; jz sl_nodangle
    mov block_depth(%rip),%rdi; call check_dangling
sl_nodangle:
    cmpq $0,-56(%rbp); je 25f
    mov -24(%rbp),%rdi; add -64(%rbp),%rdi; dec %rdi; sub -112(%rbp),%rdi
    jmp 26f
25: mov -24(%rbp),%rdi; mov -16(%rbp),%rax; shl $4,%rax; add %rax,%rdi; dec %rdi
    mov -40(%rbp),%rax; shl $4,%rax; sub %rax,%rdi
26: mov -168(%rbp),%rsi; mov -176(%rbp),%rdx
    call emit_store_typed_word0
    mov $44,%rdi; call acceptc; jmp 2b
9:  call s46_dc_end
    mov $1,%rax; mov -16(%rbp),%rcx; shl %cl,%rax; dec %rax
    cmp -32(%rbp),%rax; jne die_type
    cmpq $0,-56(%rbp); jne 95f
    xor %rbx,%rbx
91: cmp subst_n(%rip),%rbx; jae 92f
    lea subst_kind(%rip),%rcx; cmpq $0,(%rcx,%rbx,8); je die_type
    inc %rbx; jmp 91b
92: xor %rbx,%rbx
921: cmp subst_n(%rip),%rbx; jae 922f
    lea subst_kind(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    lea inst_kind(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea subst_aux(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    lea inst_aux(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; jmp 921b
922: mov subst_n(%rip),%rax; mov %rax,inst_n(%rip)
    xor %rdi,%rdi; mov -8(%rbp),%rsi; call instantiate; mov %rax,-48(%rbp)
    mov $6,%rax; mov -48(%rbp),%rdi; call type_size; mov %rax,-64(%rbp)
    mov %rax,%rdi; call alloc_temp; mov %rax,-184(%rbp)
    xor %rbx,%rbx
93: cmp -16(%rbp),%rbx; jae 94f
    mov -48(%rbp),%rax; call struct_entry
    mov %rax,%rdi; mov %rbx,%rsi; push %rbx; call member_info; pop %rbx
    lea -256(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; cmp member_size(%rip),%rax; jne die_type
    mov -24(%rbp),%rax; mov -16(%rbp),%rcx; shl $4,%rcx; add %rcx,%rax; dec %rax
    mov %rbx,%rcx; shl $4,%rcx; sub %rcx,%rax
    push %rbx; call emit_lea_slot; pop %rbx
    mov -184(%rbp),%rdi; add -64(%rbp),%rdi; dec %rdi; sub member_off(%rip),%rdi
    mov member_size(%rip),%rsi; push %rbx; call emit_copy_words_slots; pop %rbx
    inc %rbx; jmp 93b
94: mov -184(%rbp),%rax; mov %rax,-24(%rbp)
    mov -72(%rbp),%rax; mov %rax,subst_n(%rip); xor %rbx,%rbx
941: cmp $4,%rbx; jae 95f
    lea -128(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    lea subst_kind(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -160(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    lea subst_aux(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; jmp 941b
95: mov -24(%rbp),%rax; add -64(%rbp),%rax; dec %rax; call emit_lea_slot
    mov -48(%rbp),%rax; mov %rax,expr_aux(%rip); movq $6,expr_type(%rip)
    call clear_const; pop %rbx; leave; call fdest_pop_restore; add $16,%rsp; ret
s46_digit_at: # pos -> rax digit/-1, rdx bytes (ascii or Bangla digit)
    mov pos(%rip),%rax; cmp endp(%rip),%rax; jae 9f
    movzbq (%rax),%rcx
    cmp $48,%rcx; jb 1f; cmp $57,%rcx; ja 1f
    lea -48(%rcx),%rax; mov $1,%rdx; ret
1:  cmp $224,%rcx; jne 9f
    lea 2(%rax),%rcx; cmp endp(%rip),%rcx; ja 9f
    cmpb $167,1(%rax); jne 9f
    movzbq 2(%rax),%rcx; cmp $166,%rcx; jb 9f; cmp $175,%rcx; ja 9f
    lea -166(%rcx),%rax; mov $3,%rdx; ret
9:  mov $-1,%rax; xor %rdx,%rdx; ret
do_field_access: # name ptr/len on stack, '.' next (first segment)
    call fdest_push_clear
    push %rbp; mov %rsp,%rbp; sub $96,%rsp
    movq $-1,-80(%rbp); movq $0,-88(%rbp)
    mov 16(%rbp),%rax; mov 8(%rbp),%rdx; call findvaridx; cmp $0,%rax; jl die_unknown
    mov %rax,-56(%rbp)
    call check_not_moved
    call varentry; mov %rax,-8(%rbp)
    cmpq $8,24(%rax); je 8f
    cmpq $6,24(%rax); je 1f; cmpq $11,24(%rax); je 2f; cmpq $12,24(%rax); je 2f
    cmpq $36,24(%rax); je dfa_ptr; cmpq $37,24(%rax); je dfa_ptr
    jmp die_type
dfa_ptr:
    cmpq $0,unsafe_depth(%rip); je die_unsafe
    mov -8(%rbp),%rax; mov 40(%rax),%rdi; xor %rsi,%rsi; call pool_arg
    cmp $6,%rax; jne die_type; mov %rdx,-80(%rbp)
    movq $1,-88(%rbp); movq $1,-64(%rbp); jmp 3f
8:  movq $8,expr_type(%rip); movq $0,expr_aux(%rip)
    mov 16(%rbp),%rax; mov 8(%rbp),%rdx; call findvaridx; mov %rax,-16(%rbp)
    call clear_const
    mov -16(%rbp),%rax; call rng_expr_from_var
    mov -8(%rbp),%rax; mov 16(%rax),%rax; call emit_load2
    leave; call fdest_pop_restore; add $16,%rsp; ret
1:  movq $0,-64(%rbp); jmp 3f
2:  movq $1,-64(%rbp)
3:  incq pos(%rip)
    cmpq $6,-80(%rbp); jge dfa_ident
    mov -8(%rbp),%rax; cmpq $6,24(%rax); jne dfa_ident
    mov $6,%rdi; mov 40(%rax),%rsi; call s46_cat
    test %rax,%rax; jz dfa_ident
    mov %rax,-88(%rbp)
    call s46_digit_at; cmp $0,%rax; jl dfa_synth_len
    cmpq $1,-88(%rbp); je dfa_lane; cmpq $4,-88(%rbp); je dfa_lane
    cmpq $5,-88(%rbp); jne die_type
dfa_lane:
    mov %rax,-72(%rbp); add %rdx,pos(%rip)
    mov -8(%rbp),%rax; mov 40(%rax),%rax; call struct_entry
    mov 16(%rax),%rcx; cmp %rcx,-72(%rbp); jae die_type
    mov -8(%rbp),%rax; mov 40(%rax),%rax; call struct_entry
    mov %rax,%rdi; mov -72(%rbp),%rsi; call member_info
    mov member_type(%rip),%rax; mov %rax,-32(%rbp)
    mov member_aux(%rip),%rax; mov %rax,-40(%rbp)
    mov member_off(%rip),%rax; mov %rax,-48(%rbp)
    mov $6,%rax; mov -8(%rbp),%rcx; mov 40(%rcx),%rdi; call type_size
    mov %rax,%rsi; mov -8(%rbp),%rax; mov 16(%rax),%rdi
    mov -48(%rbp),%rdx; mov -32(%rbp),%rcx; mov -40(%rbp),%r8
    call emit_field_from_slot
    mov -32(%rbp),%rax; mov %rax,expr_type(%rip)
    mov -40(%rbp),%rax; mov %rax,expr_aux(%rip)
    movq $-1,expr_target(%rip); call clear_expr_targ
    movq $0,expr_flags(%rip); call clear_const
    leave; call fdest_pop_restore; add $16,%rsp; ret
dfa_synth_len:
    cmpq $2,-88(%rbp); je dfa_len_ok; cmpq $3,-88(%rbp); jne die_type
dfa_len_ok:
    call peekident; test %rdx,%rdx; jz die
    mov %rax,%rdi; mov %rdx,%rsi; add %rdx,pos(%rip)
    push %rdi; push %rsi; call kwid; pop %rsi; pop %rdi
    cmp $23,%rax; jne die_unknown
    mov $40,%rdi; call expectc; mov $41,%rdi; call expectc
    mov -8(%rbp),%rax; mov 16(%rax),%rax; call emit_var_load
    movq $1,expr_type(%rip); movq $0,expr_aux(%rip)
    movq $-1,expr_target(%rip); call clear_expr_targ
    movq $0,expr_flags(%rip); call clear_const
    leave; call fdest_pop_restore; add $16,%rsp; ret
dfa_ident:
    call peekident; test %rdx,%rdx; jz die
    mov %rax,-16(%rbp); mov %rdx,-24(%rbp); add %rdx,pos(%rip)
    cmpq $0,-80(%rbp); jl dfa_decl_var
    mov -80(%rbp),%rax; jmp dfa_decl
dfa_decl_var:
    mov -8(%rbp),%rax; mov 40(%rax),%rax
dfa_decl:
    call struct_entry
    mov -16(%rbp),%rsi; mov -24(%rbp),%rdx; call find_member; cmp $0,%rax; jl die_unknown
    mov %rax,-72(%rbp)
    cmpq $0,-88(%rbp); jne dfa_nochk
    mov -56(%rbp),%rdi; mov %rax,%rsi; call check_field_not_moved
dfa_nochk:
    mov member_type(%rip),%rax; mov %rax,-32(%rbp)
    mov member_aux(%rip),%rax; mov %rax,-40(%rbp)
    mov member_off(%rip),%rax; mov %rax,-48(%rbp)
    cmpq $3,-32(%rbp); je dfa_arr
    cmpq $0,-64(%rbp); jne 4f
    mov $6,%rax; mov -8(%rbp),%rcx; mov 40(%rcx),%rdi; call type_size
    mov %rax,%rsi; mov -8(%rbp),%rax; mov 16(%rax),%rdi
    mov -48(%rbp),%rdx; mov -32(%rbp),%rcx; mov -40(%rbp),%r8
    call emit_field_from_slot; jmp 9f
4:  mov -8(%rbp),%rax; mov 16(%rax),%rax
    cmp $6,%rax; ja 41f
    cmpq $1,-32(%rbp); je 42f; cmpq $2,-32(%rbp); je 42f; cmpq $28,-32(%rbp); jne 41f
42: push %rax; lea s_mov(%rip),%rsi; call emits
    mov -48(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_lparen(%rip),%rsi; call emits; pop %rax
    call emit_var_operand; lea s_rparen_rax(%rip),%rsi; call emits; jmp 9f
41: call emit_var_load
    mov -48(%rbp),%rdi; mov -32(%rbp),%rsi; mov -40(%rbp),%rdx
    call emit_field_from_ptr
9:  mov -32(%rbp),%rax; mov %rax,expr_type(%rip)
    mov -40(%rbp),%rax; mov %rax,expr_aux(%rip)
    movq $-1,expr_target(%rip); call clear_expr_targ
    movq $0,expr_origin(%rip)
    mov -8(%rbp),%rax
    cmpq $11,24(%rax); je 91f; cmpq $12,24(%rax); jne 92f
91: mov -56(%rbp),%rax; cmp cur_param_count(%rip),%rax; jb 93f
    cmpq $0,inline_active(%rip); je 92f
    lea s46_inline_param(%rip),%rcx; cmpq $0,(%rcx,%rax,8); je 92f
93: movq $1,expr_origin(%rip)
92: movq $0,expr_flags(%rip); call clear_const
    leave; call fdest_pop_restore; add $16,%rsp; ret
dfa_arr:
    mov -40(%rbp),%rax; mov %rax,-96(%rbp)
    mov $91,%rdi; call expectc
    mov -40(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-32(%rbp); mov %rdx,-40(%rbp)
    push -32(%rbp); push -40(%rbp); push -48(%rbp); push -64(%rbp)
    call parse_expr; call check_i64_expr
    pop %rax; mov %rax,-64(%rbp); pop %rax; mov %rax,-48(%rbp)
    pop %rax; mov %rax,-40(%rbp); pop %rax; mov %rax,-32(%rbp)
    mov $93,%rdi; call expectc
    lea s_push(%rip),%rsi; call emits
    cmpq $0,-64(%rbp); jne dfa_arr_ref
    mov $6,%rax; mov -8(%rbp),%rcx; mov 40(%rcx),%rdi; call type_size
    mov -8(%rbp),%rcx; add 16(%rcx),%rax; dec %rax; sub -48(%rbp),%rax; call emit_lea_slot; jmp dfa_arr_ld
dfa_arr_ref: mov -8(%rbp),%rax; mov 16(%rax),%rax; call emit_var_load
    cmpq $0,-48(%rbp); je dfa_arr_ld
    lea s_addimm(%rip),%rsi; call emits; mov -48(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_comma_rax(%rip),%rsi; call emits
dfa_arr_ld: lea s_pop_rcx(%rip),%rsi; call emits
    mov -96(%rbp),%rdi; mov $1,%rsi; call pool_arg; mov %rax,arr_len(%rip)
    lea s_cmpimm_rcx(%rip),%rsi; call emits; mov arr_len(%rip),%rax; call emitnum
    lea s_comma_rcx_nl(%rip),%rsi; call emits; lea s_jae_trap(%rip),%rsi; call emits
    lea s_mov_rcx_rax8(%rip),%rsi; call emits; jmp 9b
parse_string:
    incq pos(%rip); incq strctr(%rip)
    lea s_section_ro(%rip),%rsi; call emits
    mov strctr(%rip),%rax; lea s_Lstr(%rip),%rsi; call emitlabel
    lea s_byte(%rip),%rsi; call emits
    xor %rbx,%rbx
1:  mov pos(%rip),%rax; cmp endp(%rip),%rax; jae die
    movzbq (%rax),%rcx; cmp $34,%rcx; je 9f; cmp $10,%rcx; je die
    incq pos(%rip)
    cmp $92,%rcx; jne 2f
    mov pos(%rip),%rax; cmp endp(%rip),%rax; jae die; movzbq (%rax),%rcx; incq pos(%rip)
    cmp $110,%rcx; jne 11f; mov $10,%rcx; jmp 2f
11: cmp $116,%rcx; jne 12f; mov $9,%rcx; jmp 2f
12: cmp $48,%rcx; jne 2f; xor %rcx,%rcx
2:  test %rbx,%rbx; jz 21f; push %rcx; lea s_comma(%rip),%rsi; call emits; pop %rcx
21: mov %rcx,%rax; call emitnum; inc %rbx; jmp 1b
9:  incq pos(%rip)
    test %rbx,%rbx; jnz 91f; lea s_zero_byte(%rip),%rsi; call emits; jmp 92f
91: lea s_comma_zero(%rip),%rsi; call emits
92: lea s_section_text(%rip),%rsi; call emits
    lea s_lea_str(%rip),%rsi; call emits
    mov strctr(%rip),%rax; lea s_Lstr(%rip),%rsi; call emitlabel
    lea s_rip_rax(%rip),%rsi; call emits
    lea s_movimm_rdx(%rip),%rsi; call emits; mov %rbx,%rax; call emitnum
    lea s_rdx_nl(%rip),%rsi; call emits
    movq $8,expr_type(%rip); movq $0,expr_aux(%rip); call clear_const
    mov %rbx,expr_lo(%rip); mov %rbx,expr_hi(%rip); movq $3,expr_flags(%rip); ret
atom_true: pop %rdx; pop %rax; add %rdx,pos(%rip); lea s_one(%rip),%rsi; call emits
    movq $2,expr_type(%rip); mov $1,%rax; jmp set_const
atom_false: pop %rdx; pop %rax; add %rdx,pos(%rip); lea s_zero(%rip),%rsi; call emits
    movq $2,expr_type(%rip); xor %eax,%eax; jmp set_const
# ---- index patterns + loop-range bounds hoisting ----
# pat_kind 1 var, 2 var+const, 3 var-const, 4 const-var; arr_len set by caller.
# peek_index_pattern: pos at index expr; on success rax=kind, pos restored,
# pat_end = pos after ']'. On fail rax=0, pos restored.
peek_index_pattern:
    push %rbx; push %r12; push %r13; push %r14
    mov pos(%rip),%r12; movq $0,pat_kind(%rip); movq $0,pat_const(%rip)
    call peekc; cmp $48,%rax; jb 10f; cmp $57,%rax; ja 10f
    call scan_number; test %rdx,%rdx; jz 90f; mov %rax,%r13
    mov $45,%rdi; call acceptc; test %rax,%rax; jz 90f
    call peekident; test %rdx,%rdx; jz 90f
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    test %rax,%rax; jnz 90f
    mov %rcx,%rax; push %rdx; call findvaridx; pop %rdx
    cmp $0,%rax; jl 90f; mov %rax,pat_idx(%rip)
    lea moved_flags(%rip),%rcx; cmpq $0,(%rcx,%rax,8); jne 90f
    push %rdx; call varentry; pop %rdx
    cmpq $1,24(%rax); jne 90f; mov 16(%rax),%rax; mov %rax,pat_slot(%rip)
    cmpq $6,pat_slot(%rip); ja 90f
    add %rdx,pos(%rip); movq $4,pat_kind(%rip); mov %r13,pat_const(%rip)
    jmp 50f
10: call peekident; test %rdx,%rdx; jz 90f
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    test %rax,%rax; jnz 90f
    mov %rcx,%rax; push %rdx; call findvaridx; pop %rdx
    cmp $0,%rax; jl 90f; mov %rax,pat_idx(%rip)
    lea moved_flags(%rip),%rcx; cmpq $0,(%rcx,%rax,8); jne 90f
    push %rdx; call varentry; pop %rdx
    cmpq $1,24(%rax); jne 90f; mov 16(%rax),%rax; mov %rax,pat_slot(%rip)
    cmp $6,%rax; ja 11f
    mov %rax,%rcx; mov borrowed_bitmap(%rip),%rdx; bt %rcx,%rdx; jc 90f
11: mov pat_idx(%rip),%rax; call varentry
    cmpq $0,48(%rax); jne 90f; cmpq $0,56(%rax); jne 90f
    # consume ident: pos currently at ident (peekident does not consume);
    # recompute len from entry
    mov 8(%rax),%rax; add %rax,pos(%rip)
    movq $1,pat_kind(%rip)
    call peekc; cmp $43,%rax; je 20f; cmp $45,%rax; je 21f; jmp 50f
20: incq pos(%rip); call scan_number; test %rdx,%rdx; jz 90f
    cmp arr_len(%rip),%rax; jae 90f
    mov %rax,pat_const(%rip); movq $2,pat_kind(%rip); jmp 50f
21: incq pos(%rip); call scan_number; test %rdx,%rdx; jz 90f
    cmpq $6,pat_slot(%rip); ja 90f
    mov %rax,pat_const(%rip); movq $3,pat_kind(%rip)
50: call peekc; cmp $93,%rax; jne 90f; incq pos(%rip)
    mov pos(%rip),%rax; mov %rax,pat_end(%rip)
    mov %r12,pos(%rip); mov pat_kind(%rip),%rax; jmp 99f
90: mov %r12,pos(%rip); xor %eax,%eax
99: pop %r14; pop %r13; pop %r12; pop %rbx; ret
pat_proven: # -> rax 1 if loop range proves index in bounds
    cmpq $0,loop_dirty(%rip); jne 9f
    mov pat_idx(%rip),%rax; cmp loop_idx(%rip),%rax; jne 9f
    mov loop_bound(%rip),%rax; cmp arr_len(%rip),%rax; ja 9f
    cmpq $1,pat_kind(%rip); je 8f
    cmpq $2,pat_kind(%rip); jne 1f
    mov loop_bound(%rip),%rax; add pat_const(%rip),%rax
    cmp arr_len(%rip),%rax; ja 9f; jmp 8f
1:  cmpq $4,pat_kind(%rip); jne 9f
    mov arr_len(%rip),%rax; dec %rax; cmp pat_const(%rip),%rax; jne 9f
8:  mov $1,%rax; ret
9:  xor %eax,%eax; ret
emit_arr_disp: # rax extra const offset: emit -(arr_base+arr_len)*8+rax*8
    push %rax; lea s_minus(%rip),%rsi; call emits; pop %rax
    mov arr_base(%rip),%rcx; add arr_len(%rip),%rcx; imul $8,%rcx
    imul $8,%rax; sub %rax,%rcx; mov %rcx,%rax; call emitnum; ret
emit_pat_load: # pat_* + arr_* set, ']' consumed by caller via pat_end
    call pat_proven; test %rax,%rax; jnz 1f
    cmpq $3,pat_kind(%rip); jae 1f
    call chk_redundant; test %rax,%rax; jnz 1f
    call chk_record; xor %eax,%eax
1:  push %rax
    cmpq $3,pat_kind(%rip); je 30f
    cmpq $4,pat_kind(%rip); je 40f
    cmpq $0,(%rsp); jne 12f
    lea s_cmpimm(%rip),%rsi; call emits
    mov arr_len(%rip),%rax; sub pat_const(%rip),%rax; call emitnum
    lea s_comma(%rip),%rsi; call emits
    mov pat_slot(%rip),%rax; call emit_var_operand; lea s_nl(%rip),%rsi; call emits
    lea s_jae_trap(%rip),%rsi; call emits
12: cmpq $6,pat_slot(%rip); ja 13f
    lea s_mov(%rip),%rsi; call emits
    mov pat_const(%rip),%rax; call emit_arr_disp
    lea s_lparen_rbp(%rip),%rsi; call emits
    mov pat_slot(%rip),%rax; call emit_var_operand
    lea s_rparen8_rax(%rip),%rsi; call emits; jmp 99f
13: mov pat_slot(%rip),%rax; call emit_var_load
    lea s_mov(%rip),%rsi; call emits
    mov pat_const(%rip),%rax; call emit_arr_disp
    lea s_rbp_rax8(%rip),%rsi; call emits; jmp 99f
30: lea s_lea(%rip),%rsi; call emits
    lea s_minus(%rip),%rsi; call emits; mov pat_const(%rip),%rax; call emitnum
    lea s_lparen(%rip),%rsi; call emits
    mov pat_slot(%rip),%rax; call emit_var_operand
    lea s_rparen_rax(%rip),%rsi; call emits
    lea s_cmpimm(%rip),%rsi; call emits; mov arr_len(%rip),%rax; call emitnum
    lea s_comma_rax(%rip),%rsi; call emits
    lea s_jae_trap(%rip),%rsi; call emits
    lea s_mov(%rip),%rsi; call emits; xor %eax,%eax; call emit_arr_disp
    lea s_rbp_rax8(%rip),%rsi; call emits; jmp 99f
40: lea s_movimm(%rip),%rsi; call emits; mov pat_const(%rip),%rax; call emitnum
    lea s_immend(%rip),%rsi; call emits
    lea s_subpre(%rip),%rsi; call emits
    mov pat_slot(%rip),%rax; call emit_var_operand; lea s_comma_rax(%rip),%rsi; call emits
    cmpq $0,(%rsp); jne 41f
    lea s_cmpimm(%rip),%rsi; call emits; mov arr_len(%rip),%rax; call emitnum
    lea s_comma_rax(%rip),%rsi; call emits
    lea s_jae_trap(%rip),%rsi; call emits
41: lea s_mov(%rip),%rsi; call emits; xor %eax,%eax; call emit_arr_disp
    lea s_rbp_rax8(%rip),%rsi; call emits
99: pop %rax; call clear_const; movq $1,expr_type(%rip); ret
emit_pat_store: # value in rax; pat_* + arr_* set
    push %rbx; push %rax; call pat_proven; mov %rax,%rbx
    test %rbx,%rbx; jnz 1f; cmpq $3,pat_kind(%rip); jae 1f
    call chk_redundant; mov %rax,%rbx; test %rbx,%rbx; jnz 1f
    call chk_record
1:  pop %rax
    cmpq $3,pat_kind(%rip); je 30f
    cmpq $4,pat_kind(%rip); je 40f
    cmpq $6,pat_slot(%rip); ja 13f
    test %rbx,%rbx; jnz 12f
    push %rax; lea s_cmpimm(%rip),%rsi; call emits
    mov arr_len(%rip),%rax; sub pat_const(%rip),%rax; call emitnum
    lea s_comma(%rip),%rsi; call emits
    mov pat_slot(%rip),%rax; call emit_var_operand; lea s_nl(%rip),%rsi; call emits
    lea s_jae_trap(%rip),%rsi; call emits; pop %rax
12: push %rax; lea s_movstore2(%rip),%rsi; call emits
    mov pat_const(%rip),%rax; call emit_arr_disp
    lea s_lparen_rbp(%rip),%rsi; call emits
    mov pat_slot(%rip),%rax; call emit_var_operand
    lea s_rparen8_nl(%rip),%rsi; call emits; pop %rax; jmp 99f
13: lea s_mov_rax_rcx2(%rip),%rsi; call emits
    mov pat_slot(%rip),%rax; call emit_var_load
    test %rbx,%rbx; jnz 14f
    lea s_cmpimm(%rip),%rsi; call emits
    mov arr_len(%rip),%rax; sub pat_const(%rip),%rax; call emitnum
    lea s_comma_rax(%rip),%rsi; call emits
    lea s_jae_trap(%rip),%rsi; call emits
14: lea s_mov_rcx(%rip),%rsi; call emits
    mov pat_const(%rip),%rax; call emit_arr_disp
    lea s_rbp_rax8_store(%rip),%rsi; call emits; jmp 99f
30: lea s_mov_rax_rcx2(%rip),%rsi; call emits
    lea s_lea(%rip),%rsi; call emits
    lea s_minus(%rip),%rsi; call emits; mov pat_const(%rip),%rax; call emitnum
    lea s_lparen(%rip),%rsi; call emits
    mov pat_slot(%rip),%rax; call emit_var_operand
    lea s_rparen_rcx(%rip),%rsi; call emits
    lea s_cmpimm_rcx(%rip),%rsi; call emits; mov arr_len(%rip),%rax; call emitnum
    lea s_comma_rcx_nl(%rip),%rsi; call emits
    lea s_jae_trap(%rip),%rsi; call emits
    lea s_mov_rcx(%rip),%rsi; call emits; xor %eax,%eax; call emit_arr_disp
    lea s_rbp_rcx8(%rip),%rsi; call emits; jmp 99f
40: lea s_mov_rax_rcx2(%rip),%rsi; call emits
    lea s_movimm_rcx(%rip),%rsi; call emits; mov pat_const(%rip),%rax; call emitnum
    lea s_immend_rcx(%rip),%rsi; call emits
    lea s_subpre(%rip),%rsi; call emits
    mov pat_slot(%rip),%rax; call emit_var_operand; lea s_comma_rcx_nl(%rip),%rsi; call emits
    test %rbx,%rbx; jnz 41f
    lea s_cmpimm_rcx(%rip),%rsi; call emits; mov arr_len(%rip),%rax; call emitnum
    lea s_comma_rcx_nl(%rip),%rsi; call emits
    lea s_jae_trap(%rip),%rsi; call emits
41: lea s_mov_rcx(%rip),%rsi; call emits; xor %eax,%eax; call emit_arr_disp
    lea s_rbp_rcx8(%rip),%rsi; call emits
99: pop %rbx; ret
mark_dirty_idx: # rax idx
    cmp loop_idx(%rip),%rax; jne 8f; movq $1,loop_dirty(%rip)
8:  lea 1(%rax),%rcx; cmp chk_idx(%rip),%rcx; jne 9f; jmp chk_invalidate
9:  ret
chk_invalidate:
    movq $0,chk_idx(%rip); incq chk_gen(%rip); ret
chk_kill_idx: # rax idx: invalidate redundant-bounds state if it tracks rax
    lea 1(%rax),%rcx; cmp chk_idx(%rip),%rcx; jne 9f; jmp chk_invalidate
9:  ret
chk_redundant: # -> rax 1 if earlier dominating check proves pat index
    mov pat_idx(%rip),%rax; inc %rax; cmp chk_idx(%rip),%rax; jne 9f
    mov arr_len(%rip),%rax; sub pat_const(%rip),%rax
    cmp %rax,chk_limit(%rip); ja 9f; mov $1,%rax; ret
9:  xor %eax,%eax; ret
chk_record: # dominating bounds check for pat index is being emitted
    mov pat_idx(%rip),%rax; inc %rax; mov %rax,chk_idx(%rip)
    mov arr_len(%rip),%rax; sub pat_const(%rip),%rax; mov %rax,chk_limit(%rip); ret
s46_arr_elem: # rax var idx -> rax elem kind
    lea var_elem(%rip),%rcx; mov (%rcx,%rax,8),%rax
    test %rax,%rax; jnz 1f; mov $1,%rax
1:  ret
s46_arr_elem_aux: # rax var idx -> rax elem aux
    lea var_elem_aux(%rip),%rcx; mov (%rcx,%rax,8),%rax; ret
do_slice_index: # rax varentry, name on stack, '[' consumed
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov %rax,-8(%rbp)
    mov $6,%rdi; mov 40(%rax),%rsi; call s46_holder
    test %rax,%rax; jz die_type
    mov -8(%rbp),%rax; mov 40(%rax),%rax; call struct_entry
    mov 472(%rax),%rcx; mov %rcx,-16(%rbp)
    mov 480(%rax),%rcx; mov %rcx,-24(%rbp)
    call parse_expr
    cmpq $1,expr_type(%rip); je 1f
    cmpq $45,expr_type(%rip); jne die_type
1:  mov $93,%rdi; call expectc
    lea s_push(%rip),%rsi; call emits
    lea s_mov(%rip),%rsi; call emits
    mov -8(%rbp),%rax; mov 16(%rax),%rax; inc %rax; call emit_var_operand
    lea s46s_comma_rcx(%rip),%rsi; call emits
    lea s_mov(%rip),%rsi; call emits
    mov -8(%rbp),%rax; mov 16(%rax),%rax; call emit_var_operand
    lea s46s_comma_rdx(%rip),%rsi; call emits
    lea s46s_slice_idx(%rip),%rsi; call emits
    mov -16(%rbp),%rax; mov %rax,expr_type(%rip)
    mov -24(%rbp),%rax; mov %rax,expr_aux(%rip)
    call clear_const; leave; add $16,%rsp; jmp fdest_pop_restore
do_index: # '[' consumed, name ptr/len on stack
    call fdest_push_clear
    mov 8(%rsp),%rax; mov (%rsp),%rdx; call findvaridx; cmp $0,%rax; jl die_unknown
    push %rax; call varentry; cmpq $51,24(%rax); je do_index_ref
    cmpq $52,24(%rax); je do_index_ref; pop %rax
    mov 8(%rsp),%rax; mov (%rsp),%rdx; call findvaridx; cmp $0,%rax; jl die_unknown
    mov %rax,arr_idx(%rip)
    call varentry; cmpq $6,24(%rax); je do_slice_index
    cmpq $3,24(%rax); jne die_type; push %rax
    mov 16(%rax),%rax; mov %rax,arr_base(%rip)
    mov (%rsp),%rax; mov 40(%rax),%rax; mov %rax,arr_len(%rip)
    mov arr_idx(%rip),%rax; call s46_arr_elem; cmp $1,%rax; jne 60f
    call peek_index_pattern; test %rax,%rax; jz 60f
    mov pat_end(%rip),%rax; mov %rax,pos(%rip)
    call emit_pat_load; mov arr_idx(%rip),%rax; call rng_expr_from_elem
    movq $0,const_valid(%rip); add $24,%rsp; jmp fdest_pop_restore
60: push arr_idx(%rip); call parse_expr
    cmpq $1,expr_type(%rip); je di2_idx_ok
    cmpq $45,expr_type(%rip); jne die_type
di2_idx_ok:
    pop %rax; mov %rax,arr_idx(%rip)
    cmpq $0,const_valid(%rip); je 1f
    mov const_val(%rip),%rax; mov (%rsp),%rcx; cmp 40(%rcx),%rax; jae die_bounds
    # const index: bounds proven at compile time, direct load
    mov $93,%rdi; call expectc
    lea s_mov_minus(%rip),%rsi; call emits
    mov (%rsp),%rcx; mov 16(%rcx),%rax; add 40(%rcx),%rax; sub const_val(%rip),%rax
    imul $8,%rax; call emitnum; lea s_rbp_rax(%rip),%rsi; call emits
    add $24,%rsp; call clear_const
    mov arr_idx(%rip),%rax; call s46_arr_elem; mov %rax,expr_type(%rip)
    mov arr_idx(%rip),%rax; call s46_arr_elem_aux; mov %rax,expr_aux(%rip)
    mov arr_idx(%rip),%rax; call rng_expr_from_elem; jmp fdest_pop_restore
1:  mov $93,%rdi; call expectc
    incq labelctr(%rip); mov labelctr(%rip),%rbx
    lea s_cmpimm(%rip),%rsi; call emits
    mov (%rsp),%rcx; mov 40(%rcx),%rax; call emitnum; lea s_comma_rax(%rip),%rsi; call emits
    lea s_jae_trap(%rip),%rsi; call emits
    lea s_mov_minus(%rip),%rsi; call emits
    mov (%rsp),%rcx; mov 16(%rcx),%rax; add 40(%rcx),%rax; imul $8,%rax; call emitnum
    lea s_rbp_rax8(%rip),%rsi; call emits
    add $24,%rsp; call clear_const
    mov arr_idx(%rip),%rax; call s46_arr_elem; mov %rax,expr_type(%rip)
    mov arr_idx(%rip),%rax; call s46_arr_elem_aux; mov %rax,expr_aux(%rip)
    mov arr_idx(%rip),%rax; call rng_expr_from_elem; jmp fdest_pop_restore
do_index_ref:
    mov 40(%rax),%rax; mov %rax,arr_len(%rip)
    mov arr_len(%rip),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,expr_type(%rip); mov %rdx,expr_aux(%rip)
    mov arr_len(%rip),%rdi; mov $1,%rsi; call pool_arg; mov %rax,arr_len(%rip)
    cmpq $1,arr_len(%rip); jl die_bounds
    push expr_type(%rip); push expr_aux(%rip); push arr_len(%rip)
    call parse_expr; call check_i64_expr
    pop %rax; mov %rax,arr_len(%rip); pop %rax; mov %rax,expr_aux(%rip); pop %rax; mov %rax,expr_type(%rip)
    mov $93,%rdi; call expectc
    lea s_push(%rip),%rsi; call emits
    push expr_type(%rip); push expr_aux(%rip)
    mov 16(%rsp),%rax; call varentry; call emit_load_var_typed
    pop %rax; mov %rax,expr_aux(%rip); pop %rax; mov %rax,expr_type(%rip)
    lea s_pop_rcx(%rip),%rsi; call emits
    lea s_cmpimm_rcx(%rip),%rsi; call emits; mov arr_len(%rip),%rax; call emitnum
    lea s_comma_rcx_nl(%rip),%rsi; call emits; lea s_jae_trap(%rip),%rsi; call emits
    lea s_mov_rcx_rax8(%rip),%rsi; call emits
    pop %rax; add $16,%rsp; movq $0,const_valid(%rip); jmp fdest_pop_restore
parse_borrow: # & [mut] ident
    incq pos(%rip)
    mov $9,%rdi; call acceptkw; mov %rax,%rbx
    call peekident; test %rdx,%rdx; jz die
    push %rbx; push %rax; push %rdx; add %rdx,pos(%rip)
    pop %rdx; pop %rax; call findvaridx; cmp $0,%rax; jl die_unknown
    call check_not_moved
    push %rax; mov %rax,%rdi; call s46_dc_borrow; pop %rax
    push %rax; call mark_dirty_idx; pop %rax
    mov %rax,%r12; lea 1(%rax),%rcx; mov %rcx,borrow_target(%rip)
    mov %rax,%rdi; call set_expr_targ_single; movq $0,expr_origin(%rip)
    push %rbx; mov %r12,%rax; call nll_release; pop %rbx
    mov %r12,%rax; call varentry; mov %rax,%r13; pop %rbx
    call peekc; cmp $46,%rax; je borrow_field
    mov %r12,%rdi; call check_whole_not_partial
    cmpq $3,24(%r13); je borrow_array
    cmpq $6,24(%r13); je borrow_struct
    cmpq $3,24(%r13); je borrow_array
    cmpq $7,24(%r13); je borrow_enum
    cmpq $1,24(%r13); je 5f; cmpq $2,24(%r13); je 5f; cmpq $28,24(%r13); jne die_type
5:  test %rbx,%rbx; jz 1f
    cmpq $0,32(%r13); je die_mut
    cmpq $0,48(%r13); jne die_borrow; cmpq $0,56(%r13); jne die_borrow
    movq $1,56(%r13); cmpq $2,24(%r13); je 6f; cmpq $28,24(%r13); je 61f; movq $5,expr_type(%rip); jmp 2f
6:  movq $27,expr_type(%rip); jmp 2f
61: movq $30,expr_type(%rip); jmp 2f
1:  cmpq $0,56(%r13); jne die_borrow
    incq 48(%r13); cmpq $2,24(%r13); je 7f; cmpq $28,24(%r13); je 71f; movq $4,expr_type(%rip); jmp 2f
7:  movq $26,expr_type(%rip); jmp 2f
71: movq $29,expr_type(%rip)
2:  cmpq $0,borrow_mode(%rip); je 3f
    mov callborrow_count(%rip),%rcx; cmp $64,%rcx; jae die
    lea callborrows(%rip),%rax; mov %r12,(%rax,%rcx,8)
    lea callborrow_mut(%rip),%rax; mov %rbx,(%rax,%rcx,8)
    incq callborrow_count(%rip)
3:  movq $1,force_frame(%rip); call clear_const
    mov expr_type(%rip),%rcx; push %rcx
    mov 16(%r13),%rax; cmp $5000,%rax; jb 33f; cmp $5007,%rax; ja 33f
    # xmm var missed by prescan: demote to shadow stack slot
    mov nextslot(%rip),%rcx; cmp $7,%rcx; jae 331f; mov $7,%rcx
331: mov %rcx,16(%r13); lea 1(%rcx),%rdx; mov %rdx,nextslot(%rip)
    cmp maxslot(%rip),%rcx; jbe 332f; mov %rcx,maxslot(%rip)
332: push %rcx; push %rax; lea s_movq(%rip),%rsi; call emits
    pop %rax; sub $4992,%rax; call emit_xmm_reg
    lea s_comma_minus(%rip),%rsi; call emits
    pop %rax; inc %rax; imul $8,%rax; call emitnum; lea s_rbp_nl(%rip),%rsi; call emits
    mov 16(%r13),%rax; jmp 4f
33: cmp $6,%rax; ja 4f
    # reg var: demote to fresh stack slot (shadow authoritative after borrow)
    mov %rax,%rcx; mov borrowed_bitmap(%rip),%rdx
    bts %rcx,%rdx; mov %rdx,borrowed_bitmap(%rip)
    mov nextslot(%rip),%rcx; cmp $7,%rcx; jae 31f; mov $7,%rcx
31: mov %rcx,16(%r13); lea 1(%rcx),%rdx; mov %rdx,nextslot(%rip)
    cmp maxslot(%rip),%rcx; jbe 32f; mov %rcx,maxslot(%rip)
32: push %rcx; push %rax; lea s_mov(%rip),%rsi; call emits
    pop %rax; call emit_var_operand
    lea s_comma_minus(%rip),%rsi; call emits
    pop %rax; inc %rax; imul $8,%rax; call emitnum; lea s_rbp_nl(%rip),%rsi; call emits
    mov 16(%r13),%rax
4:  push %rax; lea s_lea_minus(%rip),%rsi; call emits; pop %rax
    inc %rax; imul $8,%rax; call emitnum; lea s_rbp_rax(%rip),%rsi; call emits
    pop %rcx; mov %rcx,expr_type(%rip); ret
borrow_array: # &arr: hint &[T;N] (51/52) => thin ref, else &[T] slice fat ptr
    test %rbx,%rbx; jz 1f
    cmpq $0,32(%r13); je die_mut
    cmpq $0,48(%r13); jne die_borrow; cmpq $0,56(%r13); jne die_borrow
    movq $1,56(%r13); movq $3,s46_syn_cat(%rip); jmp 2f
1:  cmpq $0,56(%r13); jne die_borrow
    incq 48(%r13); movq $2,s46_syn_cat(%rip)
2:  cmpq $51,hint_kind(%rip); je ba_ref
    cmpq $52,hint_kind(%rip); je ba_ref
    mov %r12,%rax; call s46_arr_elem; mov %rax,s46_syn_ek(%rip)
    mov %r12,%rax; call s46_arr_elem_aux; mov %rax,s46_syn_ea(%rip)
    movq $2,s46_syn_n(%rip)
    lea s46_syn_t(%rip),%rax; movq $1,(%rax); movq $1,8(%rax)
    lea s46_syn_a(%rip),%rax; movq $0,(%rax); movq $0,8(%rax)
    push %rbx; call s46_synth; pop %rbx
    mov %rax,expr_aux(%rip); movq $6,expr_type(%rip); jmp ba_common
ba_ref: mov %r12,%rax; call s46_arr_elem; mov %rax,%rsi
    mov %r12,%rax; call s46_arr_elem_aux; mov %rax,%rdx
    mov 40(%r13),%rcx; xor %r8,%r8
    mov $51,%rdi; test %rbx,%rbx; jz ba_ref2; mov $52,%rdi
ba_ref2: call intern_type; mov %rax,expr_aux(%rip)
    mov $51,%rax; test %rbx,%rbx; jz ba_ref3; mov $52,%rax
ba_ref3: mov %rax,expr_type(%rip)
ba_common:
    cmpq $0,borrow_mode(%rip); je 3f
    mov callborrow_count(%rip),%rcx; cmp $64,%rcx; jae die
    lea callborrows(%rip),%rax; mov %r12,(%rax,%rcx,8)
    lea callborrow_mut(%rip),%rax; mov %rbx,(%rax,%rcx,8)
    incq callborrow_count(%rip)
3:  movq $1,force_frame(%rip); call clear_const
    cmpq $6,expr_type(%rip); je ba_emit_slice
    lea s_lea_minus(%rip),%rsi; call emits
    mov 16(%r13),%rax; add 40(%r13),%rax; imul $8,%rax; call emitnum
    lea s_rbp_rax(%rip),%rsi; jmp emits
ba_emit_slice:
    push expr_aux(%rip)
    mov $2,%rdi; call alloc_temp; push %rax
    lea s_lea_minus(%rip),%rsi; call emits
    mov 16(%r13),%rax; add 40(%r13),%rax; imul $8,%rax
    call emitnum; lea s46s_rbp_rcx(%rip),%rsi; call emits
    lea s_mov(%rip),%rsi; call emits; lea s46s_rcx_comma(%rip),%rsi; call emits
    mov (%rsp),%rax; inc %rax; call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
    lea s_movimm(%rip),%rsi; call emits; mov 40(%r13),%rax; call emitnum
    lea s46s_comma_rcx(%rip),%rsi; call emits
    lea s_mov(%rip),%rsi; call emits; lea s46s_rcx_comma(%rip),%rsi; call emits
    mov (%rsp),%rax; call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
    pop %rax; inc %rax; call emit_lea_slot
    pop %rax; mov %rax,expr_aux(%rip)
    movq $6,expr_type(%rip); ret
borrow_struct: # r13 entry, rbx mut, r12 idx
    test %rbx,%rbx; jz 1f
    cmpq $0,32(%r13); je die_mut
    cmpq $0,48(%r13); jne die_borrow; cmpq $0,56(%r13); jne die_borrow
    movq $1,56(%r13); movq $12,expr_type(%rip); jmp 2f
1:  cmpq $0,56(%r13); jne die_borrow
    incq 48(%r13); movq $11,expr_type(%rip)
2:  mov 40(%r13),%rax; mov %rax,expr_aux(%rip)
    cmpq $0,borrow_mode(%rip); je 3f
    mov callborrow_count(%rip),%rcx; cmp $64,%rcx; jae die
    lea callborrows(%rip),%rax; mov %r12,(%rax,%rcx,8)
    lea callborrow_mut(%rip),%rax; mov %rbx,(%rax,%rcx,8)
    incq callborrow_count(%rip)
3:  movq $1,force_frame(%rip); call clear_const
    lea s_lea_minus(%rip),%rsi; call emits
    mov 40(%r13),%rdi; mov 16(%r13),%rax; xor %rsi,%rsi; call struct_field_slot
    inc %rax; imul $8,%rax; call emitnum
    lea s_rbp_rax(%rip),%rsi; jmp emits
borrow_enum: # r13 entry, rbx mut, r12 idx
    test %rbx,%rbx; jz 1f
    cmpq $0,32(%r13); je die_mut
    cmpq $0,48(%r13); jne die_borrow; cmpq $0,56(%r13); jne die_borrow
    movq $1,56(%r13); movq $32,expr_type(%rip); jmp 2f
1:  cmpq $0,56(%r13); jne die_borrow
    incq 48(%r13); movq $31,expr_type(%rip)
2:  mov 40(%r13),%rax; mov %rax,expr_aux(%rip)
    cmpq $0,borrow_mode(%rip); je 3f
    mov callborrow_count(%rip),%rcx; cmp $64,%rcx; jae die
    lea callborrows(%rip),%rax; mov %r12,(%rax,%rcx,8)
    lea callborrow_mut(%rip),%rax; mov %rbx,(%rax,%rcx,8)
    incq callborrow_count(%rip)
3:  movq $1,force_frame(%rip); call clear_const
    mov $7,%rax; mov 40(%r13),%rdi; call type_size
    add 16(%r13),%rax; dec %rax; call emit_lea_slot
    ret
borrow_field: # r13 entry, rbx mut, r12 idx; chain .a.b to i64/struct field
    cmpq $6,24(%r13); je bf_ok
    cmpq $11,24(%r13); je bf_ok
    cmpq $12,24(%r13); jne die_type
bf_ok:
    push %rbp; mov %rsp,%rbp; sub $80,%rsp
    movq $0,-56(%rbp); movq $0,-64(%rbp)
    mov 24(%r13),%rax; mov %rax,-72(%rbp)
    movq $6,-8(%rbp); mov 40(%r13),%rax; mov %rax,-16(%rbp)
    movq $0,-24(%rbp)
    mov $6,%rax; mov -16(%rbp),%rdi; call type_size; mov %rax,-32(%rbp)
1:  incq pos(%rip)
    call peekident; test %rdx,%rdx; jz die
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp); add %rdx,pos(%rip)
    mov -16(%rbp),%rax; call struct_entry
    mov -40(%rbp),%rsi; mov -48(%rbp),%rdx; call find_member; cmp $0,%rax; jl die_unknown
    cmpq $0,-64(%rbp); jne bf_chain1; mov %rax,-56(%rbp)
bf_chain1: incq -64(%rbp)
    mov member_off(%rip),%rax; add %rax,-24(%rbp)
    mov member_type(%rip),%rax; mov %rax,-8(%rbp)
    mov member_aux(%rip),%rax; mov %rax,-16(%rbp)
    call peekc; cmp $46,%rax; jne 2f
    cmpq $6,-8(%rbp); jne die_type; jmp 1b
2:  cmpq $1,-8(%rbp); je 21f; cmpq $2,-8(%rbp); je 21f; cmpq $28,-8(%rbp); je 21f; cmpq $6,-8(%rbp); jne die_type
    mov %r12,%rdi; mov -56(%rbp),%rsi; call check_field_not_moved
21: test %rbx,%rbx; jz 3f
    cmpq $11,-72(%rbp); je die_mut
    cmpq $12,-72(%rbp); je 211f
    cmpq $0,32(%r13); je die_mut
211:
    mov %r12,%rdi; mov -56(%rbp),%rsi; mov $1,%rdx; call dj_conflict
    incq 56(%r13)
    cmpq $6,-8(%rbp); je 22f; cmpq $2,-8(%rbp); je 23f; cmpq $28,-8(%rbp); je 231f; movq $5,expr_type(%rip); jmp 4f
23: movq $27,expr_type(%rip); jmp 4f
231: movq $30,expr_type(%rip); jmp 4f
22: movq $12,expr_type(%rip); jmp 4f
3:  mov %r12,%rdi; mov -56(%rbp),%rsi; xor %rdx,%rdx; call dj_conflict
    incq 48(%r13)
    cmpq $6,-8(%rbp); je 31f; cmpq $2,-8(%rbp); je 32f; cmpq $28,-8(%rbp); je 321f; movq $4,expr_type(%rip); jmp 4f
32: movq $26,expr_type(%rip); jmp 4f
321: movq $29,expr_type(%rip); jmp 4f
31: movq $11,expr_type(%rip)
4:  cmpq $6,-8(%rbp); je 41f; movq $0,expr_aux(%rip); jmp 42f
41: mov -16(%rbp),%rax; mov %rax,expr_aux(%rip)
42: cmpq $0,borrow_mode(%rip); je 5f
    mov callborrow_count(%rip),%rcx; cmp $64,%rcx; jae die
    lea callborrows(%rip),%rax; mov %r12,(%rax,%rcx,8)
    lea callborrow_mut(%rip),%rax; mov %rbx,(%rax,%rcx,8)
    incq callborrow_count(%rip)
5:  movq $1,force_frame(%rip); call clear_const
    cmpq $6,-72(%rbp); je 51f
    cmp cur_param_count(%rip),%r12; jae 52f
    movq $1,expr_origin(%rip)
52: mov 16(%r13),%rax; call emit_var_load
    lea s_lea(%rip),%rsi; call emits
    mov -24(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_raxmem_rax_end(%rip),%rsi; call emits
    leave; ret
51: mov 16(%r13),%rax; add -32(%rbp),%rax; dec %rax; sub -24(%rbp),%rax
    call emit_lea_slot
    leave; ret
parse_deref: # * ident [.field] ; step46: *pin dies, *s.r derefs stored ref
    incq pos(%rip)
    call peekident; test %rdx,%rdx; jz die
    push %rax; push %rdx; add %rdx,pos(%rip)
    pop %rdx; pop %rax; call findvaridx; cmp $0,%rax; jl die_unknown
    call check_not_moved
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    mov %rax,-8(%rbp)
    call varentry; mov %rax,-16(%rbp)
    mov 24(%rax),%rdi; mov 40(%rax),%rsi; call s46_is_pin
    test %rax,%rax; jnz die_pin
    call peekc; cmp $46,%rax; je pd_field
    mov -16(%rbp),%rax
    cmpq $36,24(%rax); je pd_ptr; cmpq $37,24(%rax); je pd_ptr
    cmpq $4,24(%rax); je 1f; cmpq $5,24(%rax); je 1f
    cmpq $29,24(%rax); je 3f; cmpq $30,24(%rax); je 3f
    cmpq $26,24(%rax); je 2f; cmpq $27,24(%rax); jne die_type
    jmp 2f
pd_field:
    mov -16(%rbp),%rax
    cmpq $6,24(%rax); je pdf_ok
    cmpq $11,24(%rax); je pdf_ok
    cmpq $12,24(%rax); jne die_type
pdf_ok:
    incq pos(%rip)
    call peekident; test %rdx,%rdx; jz die
    mov %rax,-24(%rbp); mov %rdx,-32(%rbp); add %rdx,pos(%rip)
    mov -16(%rbp),%rax; mov 40(%rax),%rax; call struct_entry
    mov -24(%rbp),%rsi; mov -32(%rbp),%rdx; call find_member
    cmp $0,%rax; jl die_unknown
    mov member_type(%rip),%rax; mov %rax,-40(%rbp)
    mov member_aux(%rip),%rax; mov %rax,-48(%rbp)
    mov member_off(%rip),%rax; mov %rax,-56(%rbp)
    mov -16(%rbp),%rax; cmpq $6,24(%rax); jne pdf_ptr
    mov $6,%rax; mov -16(%rbp),%rcx; mov 40(%rcx),%rdi; call type_size
    mov %rax,%rsi; mov -16(%rbp),%rax; mov 16(%rax),%rdi
    mov -56(%rbp),%rdx; mov -40(%rbp),%rcx; mov -48(%rbp),%r8
    call emit_field_from_slot; jmp pdf_deref
pdf_ptr:
    mov -16(%rbp),%rax; mov 16(%rax),%rax; call emit_var_load
    mov -56(%rbp),%rdi; mov -40(%rbp),%rsi; mov -48(%rbp),%rdx
    call emit_field_from_ptr
pdf_deref:
    cmpq $11,-40(%rbp); je pdf_struct
    cmpq $12,-40(%rbp); je pdf_struct
    cmpq $4,-40(%rbp); je pdf_i64; cmpq $5,-40(%rbp); je pdf_i64
    cmpq $26,-40(%rbp); je pdf_bool; cmpq $27,-40(%rbp); je pdf_bool
    cmpq $29,-40(%rbp); je pdf_f64; cmpq $30,-40(%rbp); jne die_type
pdf_f64:
    lea s_mov_raxmem_rax(%rip),%rsi; call emits
    movq $28,expr_type(%rip); jmp pdf_done
pdf_bool:
    lea s_mov_raxmem_rax(%rip),%rsi; call emits
    movq $2,expr_type(%rip); jmp pdf_done
pdf_i64:
    lea s_mov_raxmem_rax(%rip),%rsi; call emits
    movq $1,expr_type(%rip); jmp pdf_done
pdf_struct:
    movq $6,expr_type(%rip)
    mov -48(%rbp),%rax; mov %rax,expr_aux(%rip); jmp pdf_done2
pdf_done:
    movq $0,expr_aux(%rip)
pdf_done2:
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    call clear_expr_targ; call clear_const; leave; ret
pd_ptr:
    cmpq $0,unsafe_depth(%rip); je die_unsafe
    mov -16(%rbp),%rax; push %rax
    mov 40(%rax),%rdi; xor %rsi,%rsi; call pool_arg
    push %rax; push %rdx
    mov 16(%rsp),%rax; mov 16(%rax),%rax; call emit_var_load
    cmpq $6,8(%rsp); je pd_done
    xor %rdi,%rdi; mov 8(%rsp),%rsi; mov (%rsp),%rdx
    call emit_field_from_ptr
pd_done:
    pop %rdx; pop %rax; add $8,%rsp
    mov %rax,expr_type(%rip); mov %rdx,expr_aux(%rip)
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    call clear_expr_targ; call clear_const; leave; ret
2:  mov -16(%rbp),%rax; mov 16(%rax),%rax; call emit_var_load
    lea s_mov_raxmem_rax(%rip),%rsi; call emits
    call clear_const; movq $2,expr_type(%rip); movq $0,expr_aux(%rip); movq $-1,expr_target(%rip); movq $0,expr_origin(%rip); leave; ret
1:  mov -16(%rbp),%rax; mov 16(%rax),%rax; call emit_var_load
    lea s_mov_raxmem_rax(%rip),%rsi; call emits
    call clear_const; movq $1,expr_type(%rip); movq $0,expr_aux(%rip); movq $-1,expr_target(%rip); movq $0,expr_origin(%rip); leave; ret
3:  mov -16(%rbp),%rax; mov 16(%rax),%rax; call emit_var_load
    lea s_mov_raxmem_rax(%rip),%rsi; call emits
    call clear_const; movq $28,expr_type(%rip); movq $0,expr_aux(%rip); movq $-1,expr_target(%rip); movq $0,expr_origin(%rip); leave; ret
scan_number: # pos at digits (ascii/Bangla) -> rax value, rdx 1 ok / 0
    call skip; push %rbx; xor %rbx,%rbx; xor %rdx,%rdx
1:  mov pos(%rip),%rax; cmp endp(%rip),%rax; jae 9f; movzbq (%rax),%rcx
    cmp $48,%rcx; jb 2f; cmp $57,%rcx; ja 2f
    sub $48,%rcx; movabs $922337203685477580,%rax; cmp %rax,%rbx; ja die_literal; jb 71f; cmp $7,%rcx; ja die_literal; 71: imul $10,%rbx; add %rcx,%rbx; incq pos(%rip); mov $1,%rdx; jmp 1b
2:  cmp $224,%rcx; jne 9f; cmpb $167,1(%rax); jne 9f
    movzbq 2(%rax),%rcx; cmp $166,%rcx; jb 9f; cmp $175,%rcx; ja 9f
    sub $166,%rcx; movabs $922337203685477580,%rax; cmp %rax,%rbx; ja die_literal; jb 71f; cmp $7,%rcx; ja die_literal; 71: imul $10,%rbx; add %rcx,%rbx; addq $3,pos(%rip); mov $1,%rdx; jmp 1b
9:  mov %rbx,%rax; pop %rbx; ret
try_simple_arg: # rdi=arg index; last-arg simple form -> emit direct to argreg, rax 1
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,%rbx; mov pos(%rip),%r12; xor %r13,%r13; xor %r14,%r14; xor %r15,%r15
    # r13=kind 1 var 2 const 3 lea ; r14=slot/value ; r15=disp
    call peekc; cmp $48,%rax; jb 1f; cmp $57,%rax; ja 1f
    call scan_number; test %rdx,%rdx; jz 9f; mov %rax,%r14; mov $2,%r13; jmp 5f
1:  cmp $224,%rax; jne 2f
    mov pos(%rip),%rax; cmpb $167,1(%rax); jne 2f
    call scan_number; test %rdx,%rdx; jz 9f; mov %rax,%r14; mov $2,%r13; jmp 5f
2:  call peekident; test %rdx,%rdx; jz 9f
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    test %rax,%rax; jnz 9f
    mov %rcx,%rax; push %rdx; push %rcx; call findvaridx; pop %rcx; pop %rdx
    cmp $0,%rax; jl 9f
    lea moved_flags(%rip),%rsi; cmpq $0,(%rsi,%rax,8); jne 9f
    push %rdx; call varentry; mov 16(%rax),%rax; pop %rdx
    test %rax,%rax; jz 9f; mov %rax,%r14
    push %rdx; call var_is_i64_slot; pop %rdx; test %rax,%rax; jz 9f
    add %rdx,pos(%rip); mov $1,%r13
    call peekc; cmp $43,%rax; je 3f; cmp $45,%rax; je 3f; jmp 5f
21: add %rdx,pos(%rip); movq $1,%r14; mov $2,%r13; jmp 5f
22: add %rdx,pos(%rip); xor %r14,%r14; mov $2,%r13; jmp 5f
3:  cmpq $6,%r14; ja 9f
    push %rax; incq pos(%rip); call skip; call scan_number
    pop %rcx; test %rdx,%rdx; jz 9f
    cmp $45,%rcx; jne 31f; neg %rax
31: mov %rax,%r15; mov $3,%r13
5:  call peekc; cmp $41,%rax; jne 9f
    cmpq $0,simple_scan_only(%rip); je 51f
    mov %r13,simple_kind(%rip); mov %r14,simple_val(%rip); mov %r15,simple_disp(%rip)
    mov $1,%rax; jmp 10f
51: # emit
    cmp $2,%r13; je 52f; cmp $3,%r13; je 53f
    lea s_mov(%rip),%rsi; call emits; mov %r14,%rax; call emit_var_operand; jmp 54f
52: lea s_movimm(%rip),%rsi; call emits; mov %r14,%rax; call emit_snum; jmp 54f
53: lea s_lea(%rip),%rsi; call emits; mov %r15,%rax; call emit_snum
    lea s_lparen(%rip),%rsi; call emits; mov %r14,%rax; call emit_var_operand
    lea s_rparen(%rip),%rsi; call emits; jmp 55f
54: lea s_comma(%rip),%rsi; call emits
55: lea argregs(%rip),%rsi; mov (%rsi,%rbx,8),%rsi; call emits
    lea s_nl(%rip),%rsi; call emits; call clear_const
    mov $1,%rax; jmp 10f
9:  mov %r12,pos(%rip); xor %eax,%eax
10: pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx; ret

emit_simple_to_slot: # rax=dst slot, simple_kind/val/disp set
    push %rbx; mov %rax,%rbx
    cmpq $2,simple_kind(%rip); je 2f
    cmpq $3,simple_kind(%rip); je 3f
    lea s_mov(%rip),%rsi; call emits
    mov simple_val(%rip),%rax; call emit_var_operand
    lea s_comma(%rip),%rsi; call emits; jmp 9f
2:  lea s_movimm(%rip),%rsi; call emits
    mov simple_val(%rip),%rax; call emit_snum
    lea s_comma(%rip),%rsi; call emits; jmp 9f
3:  lea s_lea(%rip),%rsi; call emits
    mov simple_disp(%rip),%rax; call emit_snum
    lea s_lparen(%rip),%rsi; call emits
    mov simple_val(%rip),%rax; call emit_var_operand
    lea s_rparen(%rip),%rsi; call emits
9:  mov %rbx,%rax; call emit_var_operand
    lea s_nl(%rip),%rsi; call emits; pop %rbx; ret
# ---- inlining: small fns (body <=96B, <=3 scalar params, scalar ret,
# no borrow/array/field/? in body). Depth 2 general, depth 3 only for
# small (<=80B) self-recursive fns; per-fn expansion budget 8192B.
scan_inline_body: # pos before '{' -> inline_body_ptr/len/elig globals
    push %rbx; push %r12; push %r13; push %r14
    call skip; mov pos(%rip),%rbx; mov %rbx,inline_body_ptr(%rip)
    xor %r12,%r12; xor %r13,%r13; mov $1,%r14
1:  cmp endp(%rip),%rbx; jae die; movzbq (%rbx),%rcx
    test %r13,%r13; jnz 5f
    cmp $34,%rcx; jne 2f; mov $1,%r13; inc %rbx; jmp 1b
2:  cmp $47,%rcx; jne 3f; cmpb $47,1(%rbx); jne 3f
21: cmp endp(%rip),%rbx; jae die; cmpb $10,(%rbx); je 1b; inc %rbx; jmp 21b
3:  cmp $38,%rcx; je 31f; cmp $91,%rcx; je 31f
    cmp $46,%rcx; jne 32f; cmpq $0,fn_inline_mark(%rip); jne 4f; jmp 31f
32: cmp $63,%rcx; jne 4f
31: xor %r14,%r14
4:  cmp $123,%rcx; jne 41f; inc %r12; inc %rbx; jmp 1b
41: cmp $125,%rcx; jne 42f; dec %r12; inc %rbx; test %r12,%r12; jnz 1b; jmp 9f
42: inc %rbx; jmp 1b
5:  cmp $92,%rcx; jne 51f; add $2,%rbx; jmp 1b
51: cmp $34,%rcx; jne 52f; xor %r13,%r13
52: inc %rbx; jmp 1b
9:  mov %rbx,%rax; sub inline_body_ptr(%rip),%rax; mov %rax,inline_body_len(%rip)
    cmpq $0,fn_inline_mark(%rip); je 92f; cmp $1024,%rax; jbe 91f; xor %r14,%r14; jmp 91f
92: cmp $96,%rax; jbe 91f; xor %r14,%r14
91: mov %r14,inline_elig(%rip)
    pop %r14; pop %r13; pop %r12; pop %rbx; ret
add_inline_param: # rbx=index, entry at -8(%rbp) of caller -> rax slot
    push %rbx
    mov -8(%rbp),%rcx; mov 32(%rcx,%rbx,8),%rdi; mov 88(%rcx,%rbx,8),%rsi
    cmpq $0,280(%rcx); je 1f; call subst_type; mov %rax,%rdi; mov %rdx,%rsi
1:  mov %rdi,new_type(%rip); mov %rsi,new_arrlen(%rip)
    movq $1,new_mut(%rip); movq $1,new_size(%rip)
    cmpq $8,new_type(%rip); je 111f; cmpq $21,new_type(%rip); je 111f
    cmpq $22,new_type(%rip); je 111f; cmpq $23,new_type(%rip); je 111f
    cmpq $24,new_type(%rip); je 111f; cmpq $25,new_type(%rip); jne 11f
111: movq $2,new_size(%rip)
11:
    mov -8(%rbp),%rcx; mov (%rsp),%rbx
    cmp $3,%rbx; jae 2f
    mov 216(%rcx,%rbx,8),%rax; mov 240(%rcx,%rbx,8),%rdx; jmp 3f
2:  lea -3(%rbx),%rdx; mov 136(%rcx,%rdx,8),%rax; mov 160(%rcx,%rdx,8),%rdx
3:  call addvar; push %rax
    mov lastvar(%rip),%rcx; lea s46_inline_param(%rip),%rax
    movq $1,(%rax,%rcx,8)
    mov lastvar(%rip),%rcx; lea var_depth(%rip),%rax
    mov block_depth(%rip),%rdx; inc %rdx; mov %rdx,(%rax,%rcx,8)
    pop %rax; pop %rbx; ret
inline_param_is_str: # rbx=index, entry at -8(%rbp) of caller -> rax 1 if resolved &str
    push %rbx
    mov -8(%rbp),%rcx; mov 32(%rcx,%rbx,8),%rdi; mov 88(%rcx,%rbx,8),%rsi
    cmpq $0,280(%rcx); je 1f; call subst_type; mov %rax,%rdi
1:  xor %eax,%eax; cmp $8,%rdi; je 11f; cmp $21,%rdi; je 11f
    cmp $22,%rdi; je 11f; cmp $23,%rdi; je 11f; cmp $24,%rdi; je 11f
    cmp $25,%rdi; jne 2f
11: mov $1,%rax
2:  pop %rbx; ret
inline_arg_hint: # rbx=index, entry at -8(%rbp) of caller; set hint_*
    mov -8(%rbp),%rcx; mov 32(%rcx,%rbx,8),%rax
    cmp $13,%rax; jne 1f
    mov 88(%rcx,%rbx,8),%rcx
    lea subst_kind(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,hint_kind(%rip)
    lea subst_aux(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,hint_aux(%rip); ret
1:  mov %rax,hint_kind(%rip)
    mov -8(%rbp),%rcx; mov 88(%rcx,%rbx,8),%rax; mov %rax,hint_aux(%rip); ret
inline_arg_check: # rbx=index, entry at -8(%rbp) of caller; expr_* is arg
    push %rbx
    mov -8(%rbp),%rcx; cmpq $0,280(%rcx); je 1f
    mov 32(%rcx,%rbx,8),%rdi; mov 88(%rcx,%rbx,8),%rsi
    mov expr_type(%rip),%rdx; mov expr_aux(%rip),%rcx
    call unify_type; test %rax,%rax; jz die_type
    pop %rbx; ret
1:  mov -8(%rbp),%rcx; mov (%rsp),%rbx
    mov 32(%rcx,%rbx,8),%rdi; mov 88(%rcx,%rbx,8),%rsi
    call check_expr_typed; pop %rbx; ret

# multi-arg inline direct: borrow/simple/const/general(no call) args
# assigned straight to param slots. Frame arrays at -600..-720 of caller.
idir_try:
    xor %rcx,%rcx
idir_sv: cmp $4,%rcx; jae idir_svd
    lea subst_kind(%rip),%rax; mov (%rax,%rcx,8),%rax; lea idir_sv_kind(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea subst_aux(%rip),%rax; mov (%rax,%rcx,8),%rax; lea idir_sv_aux(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    inc %rcx; jmp idir_sv
idir_svd:
    mov -8(%rbp),%rax; mov 24(%rax),%rax; mov %rax,-720(%rbp)
    cmp $3,%rax; ja idir_normal
    mov pos(%rip),%rax; mov %rax,-704(%rbp)
    # split args: starts -600 ends -624 (lea base, idx*8)
    xor %rbx,%rbx; mov pos(%rip),%r12; xor %r13,%r13; xor %r14,%r14
idir_split:
    cmp endp(%rip),%r12; jae idir_fail
    movzbq (%r12),%rcx
    test %r14,%r14; jnz idir_str
    cmp $34,%rcx; jne idir_ns; mov $1,%r14; inc %r12; jmp idir_split
idir_str:
    cmp $92,%rcx; jne idir_str2; add $2,%r12; jmp idir_split
idir_str2:
    cmp $34,%rcx; jne idir_sinc; xor %r14,%r14
idir_sinc: inc %r12; jmp idir_split
idir_ns:
    cmp $40,%rcx; je idir_dep; cmp $91,%rcx; je idir_dep; cmp $123,%rcx; je idir_dep
    cmp $41,%rcx; je idir_close; cmp $93,%rcx; je idir_dec; cmp $125,%rcx; je idir_dec
    cmp $44,%rcx; jne idir_sinc
    test %r13,%r13; jnz idir_sinc
    cmp -720(%rbp),%rbx; jae idir_fail
    lea -624(%rbp),%rcx; mov %r12,(%rcx,%rbx,8); inc %rbx
    lea 1(%r12),%rax; lea -600(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %r12; jmp idir_split
idir_dep: inc %r13; inc %r12; jmp idir_split
idir_dec: dec %r13; inc %r12; jmp idir_split
idir_close:
    test %r13,%r13; jnz idir_sinc
    lea -624(%rbp),%rcx; mov %r12,(%rcx,%rbx,8)
    mov %r12,-712(%rbp); inc %rbx
    cmp -720(%rbp),%rbx; jne idir_fail
    mov -704(%rbp),%rax; lea -600(%rbp),%rcx; mov %rax,(%rcx)
    # classify each arg
    xor %rbx,%rbx
idir_cls:
    cmp -720(%rbp),%rbx; jae idir_unify
    lea -864(%rbp),%rcx; movq $0,(%rcx,%rbx,8) # arg interval flags
    lea -912(%rbp),%rcx; movq $-1,(%rcx,%rbx,8) # arg var idx
    lea -936(%rbp),%rcx; movq $0,(%rcx,%rbx,8) # param aliased flag
    lea -600(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; mov %rax,pos(%rip)
    call skip; call peekc
    cmp $38,%rax; je idir_borrow
    cmp $48,%rax; jb idir_simple; cmp $57,%rax; ja idir_simple
    call scan_number; test %rdx,%rdx; jz idir_general
    push %rax; call skip; pop %rax
    lea -624(%rbp),%rcx; cmp (%rcx,%rbx,8),%rax; push %rax
    mov pos(%rip),%rax; lea -624(%rbp),%rcx; cmp (%rcx,%rbx,8),%rax; pop %rax
    jne idir_general
    mov -8(%rbp),%rcx; cmpq $1,32(%rcx,%rbx,8); je idir_const_ok
    cmpq $13,32(%rcx,%rbx,8); jne idir_general
idir_const_ok:
    lea -648(%rbp),%rcx; movq $3,(%rcx,%rbx,8)
    lea -672(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -768(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -816(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -864(%rbp),%rcx; movq $3,(%rcx,%rbx,8); jmp idir_next
idir_simple:
    mov -8(%rbp),%rcx; cmpq $2,32(%rcx,%rbx,8); jbe idir_simple_i64
    cmpq $13,32(%rcx,%rbx,8); je idir_simple_i64
    call peekident; test %rdx,%rdx; jz idir_general
    push %rax; push %rdx; add %rdx,pos(%rip); pop %rdx; pop %rax
    push %rbx; call findvaridx; pop %rbx; cmp $0,%rax; jl idir_general
    lea moved_flags(%rip),%rcx; cmpq $0,(%rcx,%rax,8); jne idir_general
    mov %rax,rhs_idx(%rip); push %rbx; call varentry; pop %rbx; mov %rax,%r12
    mov 16(%r12),%r14
    push %r14; call skip; mov pos(%rip),%rax
    lea -624(%rbp),%rcx; cmp (%rcx,%rbx,8),%rax; pop %r14; jne idir_general
    mov -8(%rbp),%rcx; mov 24(%r12),%rax; cmp 32(%rcx,%rbx,8),%rax; jne idir_general
    cmpq $0,280(%rcx); jne idir_simple_refok
    mov 88(%rcx,%rbx,8),%rax; cmp 40(%r12),%rax; jne idir_general
idir_simple_refok:
    mov %r14,%rax; jmp idir_simple_ok
idir_simple_i64:
    mov $1,%rdi; xor %rsi,%rsi; push %rbx; call rhs_var; pop %rbx
    test %rax,%rax; jz idir_general
    push %rax; call skip; mov pos(%rip),%rax
    lea -624(%rbp),%rcx; cmp (%rcx,%rbx,8),%rax; pop %rax; jne idir_general
    mov -8(%rbp),%rcx; cmpq $1,32(%rcx,%rbx,8); je idir_simple_ok
    cmpq $13,32(%rcx,%rbx,8); je idir_simple_ok
    cmpq $0,rhs_idx(%rip); jl idir_general
    mov rhs_idx(%rip),%rax; push %rbx; call varentry; pop %rbx; mov %rax,%r12
    mov -8(%rbp),%rcx; mov 24(%r12),%rax; cmp 32(%rcx,%rbx,8),%rax; jne idir_general
    cmpq $0,280(%rcx); jne idir_simple_ok
    mov 88(%rcx,%rbx,8),%rax; cmp 40(%r12),%rax; jne idir_general
idir_simple_ok:
    lea -648(%rbp),%rcx; movq $2,(%rcx,%rbx,8)
    lea -672(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -912(%rbp),%rcx; mov rhs_idx(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    cmpq $0,rhs_idx(%rip); jl idir_next
    mov rhs_idx(%rip),%rcx
    lea rng_lo(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea -768(%rbp),%rdx; mov %rax,(%rdx,%rbx,8)
    lea rng_hi(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea -816(%rbp),%rdx; mov %rax,(%rdx,%rbx,8)
    lea rng_flags(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea -864(%rbp),%rdx; mov %rax,(%rdx,%rbx,8); jmp idir_next
idir_borrow:
    incq pos(%rip); mov $9,%rdi; push %rbx; call acceptkw; pop %rbx
    lea -696(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    call peekident; test %rdx,%rdx; jz idir_fail
    push %rax; push %rdx; add %rdx,pos(%rip)
    pop %rdx; pop %rax; push %rbx; call findvaridx; pop %rbx
    cmp $0,%rax; jl idir_fail
    lea moved_flags(%rip),%rcx; cmpq $0,(%rcx,%rax,8); jne idir_fail
    lea -672(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    push %rbx; call varentry; pop %rbx; mov %rax,%r12
    call skip; mov pos(%rip),%rax
    lea -624(%rbp),%rcx; cmp (%rcx,%rbx,8),%rax; jne idir_fail
    lea -696(%rbp),%rcx; mov (%rcx,%rbx,8),%rdx
    cmpq $6,24(%r12); je idir_bstruct
    cmpq $1,24(%r12); jne idir_fail
    lea 4(%rdx),%rax; jmp idir_bchk
idir_bstruct:
    lea 11(%rdx),%rax
    mov -8(%rbp),%rcx; cmpq $0,280(%rcx); jne idir_bchk
    mov 88(%rcx,%rbx,8),%rcx; cmp 40(%r12),%rcx; jne idir_fail
idir_bchk:
    mov -8(%rbp),%rcx; cmp 32(%rcx,%rbx,8),%rax; je idir_bok
    cmpq $0,280(%rcx); je idir_fail
    cmpq $16,32(%rcx,%rbx,8); je idir_bok
    cmpq $17,32(%rcx,%rbx,8); jne idir_fail
idir_bok:
    lea -648(%rbp),%rcx; movq $1,(%rcx,%rbx,8); jmp idir_next
idir_general:
    mov -8(%rbp),%rcx; cmpq $2,32(%rcx,%rbx,8); jbe idir_gchk
    cmpq $13,32(%rcx,%rbx,8); jne idir_gref
    mov 88(%rcx,%rbx,8),%rax; lea subst_kind(%rip),%rdx
    cmpq $0,(%rdx,%rax,8); je idir_fail; jmp idir_gchk
idir_gref:
    cmpq $16,32(%rcx,%rbx,8); je idir_gref2
    cmpq $17,32(%rcx,%rbx,8); jne idir_fail
idir_gref2:
    mov 88(%rcx,%rbx,8),%rax; lea subst_kind(%rip),%rdx
    cmpq $0,(%rdx,%rax,8); je idir_fail
idir_gchk:
    lea -600(%rbp),%rcx; mov (%rcx,%rbx,8),%r12
    lea -624(%rbp),%rcx; mov (%rcx,%rbx,8),%r13
idir_gscan:
    cmp %r13,%r12; jae idir_gok
    movzbq (%r12),%rcx
    cmp $40,%rcx; je idir_fail; cmp $91,%rcx; je idir_fail; cmp $34,%rcx; je idir_fail
    inc %r12; jmp idir_gscan
idir_gok:
    lea -648(%rbp),%rcx; movq $4,(%rcx,%rbx,8)
idir_next: inc %rbx; jmp idir_cls
idir_unify:
    mov -8(%rbp),%rax; cmpq $0,280(%rax); je idir_shadow
    xor %rbx,%rbx
idir_uloop:
    cmp -720(%rbp),%rbx; jae idir_shadow
    lea -648(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    cmp $4,%rax; je idir_unext
    cmp $3,%rax; je idir_uconst
    cmp $2,%rax; je idir_usimple
    lea -672(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; call varentry; mov %rax,%r12
    lea -696(%rbp),%rcx; mov (%rcx,%rbx,8),%rdx
    cmpq $6,24(%r12); je idir_ubstruct
    lea 4(%rdx),%rdx; xor %rcx,%rcx; jmp idir_ucall
idir_ubstruct:
    lea 11(%rdx),%rdx; mov 40(%r12),%rcx; jmp idir_ucall
idir_uconst:
    mov $1,%rdx; xor %rcx,%rcx; jmp idir_ucall
idir_usimple:
    lea -912(%rbp),%rcx; cmpq $0,(%rcx,%rbx,8); jl idir_uconst
    mov (%rcx,%rbx,8),%rax; call varentry; mov 24(%rax),%rdx; mov 40(%rax),%rcx
idir_ucall:
    mov -8(%rbp),%rax; mov 32(%rax,%rbx,8),%rdi; mov 88(%rax,%rbx,8),%rsi
    push %rbx; call unify_type; pop %rbx; test %rax,%rax; jz idir_fail
idir_unext: inc %rbx; jmp idir_uloop
idir_shadow:
    # general arg must not mention any param name (params added first)
    xor %rbx,%rbx
idir_sh1:
    cmp -720(%rbp),%rbx; jae idir_emit
    lea -648(%rbp),%rcx; cmpq $4,(%rcx,%rbx,8); jne idir_shn
    lea -600(%rbp),%rcx; mov (%rcx,%rbx,8),%r12
    lea -624(%rbp),%rcx; mov (%rcx,%rbx,8),%r13
idir_sh2:
    cmp %r13,%r12; jae idir_shn
    movzbq (%r12),%rcx; call idir_isident; test %rax,%rax; jz idir_shinc
    mov %r12,%r14
idir_sh3:
    cmp %r13,%r14; jae idir_sh4
    movzbq (%r14),%rcx; call idir_isident; test %rax,%rax; jz idir_sh4
    inc %r14; jmp idir_sh3
idir_sh4:
    xor %r15,%r15
idir_sh5:
    cmp -720(%rbp),%r15; jae idir_sh6
    mov -8(%rbp),%rcx; mov 240(%rcx,%r15,8),%rax
    mov %r14,%rdx; sub %r12,%rdx; cmp %rax,%rdx; jne idir_sh7
    mov 216(%rcx,%r15,8),%rsi; xor %rdx,%rdx
idir_sh8:
    cmp %rax,%rdx; jae idir_fail
    movzbq (%rsi,%rdx),%rcx; cmpb %cl,(%r12,%rdx); jne idir_sh7
    inc %rdx; jmp idir_sh8
idir_sh7: inc %r15; jmp idir_sh5
idir_sh6: mov %r14,%r12; jmp idir_sh2
idir_shinc: inc %r12; jmp idir_sh2
idir_shn: inc %rbx; jmp idir_sh1
idir_isident: # rcx byte -> rax
    cmp $128,%rcx; jae idir_ii1
    cmp $95,%rcx; je idir_ii1
    cmp $48,%rcx; jb idir_ii0; cmp $57,%rcx; jbe idir_ii1
    cmp $65,%rcx; jb idir_ii0; cmp $90,%rcx; jbe idir_ii1
    cmp $97,%rcx; jb idir_ii0; cmp $122,%rcx; jbe idir_ii1
idir_ii0: xor %eax,%eax; ret
idir_ii1: mov $1,%rax; ret
idir_fail:
    xor %rcx,%rcx
idir_rs: cmp $4,%rcx; jae idir_rsd
    lea idir_sv_kind(%rip),%rax; mov (%rax,%rcx,8),%rax; lea subst_kind(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea idir_sv_aux(%rip),%rax; mov (%rax,%rcx,8),%rax; lea subst_aux(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    inc %rcx; jmp idir_rs
idir_rsd:
    mov -704(%rbp),%rax; mov %rax,pos(%rip); jmp idir_normal
idir_emit:
    xor %rbx,%rbx
idir_addp:
    cmp -720(%rbp),%rbx; jae idir_alias
    call add_inline_param; lea -1024(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; jmp idir_addp
idir_alias: # step21 hot: read-only i64 param aliases simple var arg
    xor %rbx,%rbx
idir_al_loop:
    cmp -720(%rbp),%rbx; jae idir_assign
    cmpq $0,hot_depth(%rip); je idir_al_next
    lea -648(%rbp),%rcx; cmpq $2,(%rcx,%rbx,8); jne idir_al_next
    lea -912(%rbp),%rcx; cmpq $0,(%rcx,%rbx,8); jl idir_al_next
    mov -8(%rbp),%rcx; cmpq $1,32(%rcx,%rbx,8); jne idir_al_next
    # no borrow arg of same var in this call
    xor %rcx,%rcx
idir_al_bchk:
    cmp -720(%rbp),%rcx; jae idir_al_scan
    lea -648(%rbp),%rdx; cmpq $1,(%rdx,%rcx,8); jne idir_al_bnext
    lea -672(%rbp),%rdx; mov (%rdx,%rcx,8),%rax
    lea -912(%rbp),%rdx; cmp (%rdx,%rbx,8),%rax; je idir_al_next
idir_al_bnext: inc %rcx; jmp idir_al_bchk
idir_al_scan:
    mov -8(%rbp),%rcx
    mov 216(%rcx,%rbx,8),%rax; mov %rax,scan_target_ptr(%rip)
    mov 240(%rcx,%rbx,8),%rax; mov %rax,scan_target_len(%rip)
    push %rbx; push pos(%rip)
    mov -8(%rbp),%rax; mov 192(%rax),%rdi; call scan_body
    pop %rax; mov %rax,pos(%rip); pop %rbx
    cmpq $0,scan_overflow(%rip); jne idir_al_next
    cmpq $0,scan_has_borrow(%rip); jne idir_al_next
    cmpq $0,scan_has_unsafe(%rip); jne idir_al_next
    cmpq $0,scan_has_deref(%rip); jne idir_al_next
    cmpq $0,scan_target_other(%rip); jne idir_al_next
    cmpq $0,scan_target_inc(%rip); jne idir_al_next
    cmpq $0,scan_target_dec(%rip); jne idir_al_next
    cmpq $0,scan_target_acc(%rip); jne idir_al_next
    # alias: param var slot = arg slot, skip assign emit
    mov -16(%rbp),%rax; add %rbx,%rax; push %rbx; call varentry; pop %rbx
    lea -672(%rbp),%rcx; mov (%rcx,%rbx,8),%rdx; mov %rdx,16(%rax)
    lea -1024(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    cmp $6,%rax; ja idir_al_set
    cmp regcount(%rip),%rax; jne idir_al_set
    decq regcount(%rip) # reclaim last allocated reg
idir_al_set:
    lea -936(%rbp),%rcx; movq $1,(%rcx,%rbx,8)
    lea -1024(%rbp),%rcx; lea -672(%rbp),%rdx
    mov (%rdx,%rbx,8),%rax; mov %rax,(%rcx,%rbx,8)
idir_al_next: inc %rbx; jmp idir_al_loop
idir_assign:
    xor %rbx,%rbx
idir_rng: # step21 hot: param interval = arg interval (simple/const)
    cmp -720(%rbp),%rbx; jae idir_rng_done
    lea -648(%rbp),%rcx; cmpq $2,(%rcx,%rbx,8); je idir_rng_set
    cmpq $3,(%rcx,%rbx,8); jne idir_rng_next
idir_rng_set:
    mov -16(%rbp),%rdi; add %rbx,%rdi
    lea -768(%rbp),%rcx; mov (%rcx,%rbx,8),%rsi
    lea -816(%rbp),%rcx; mov (%rcx,%rbx,8),%rdx
    lea -864(%rbp),%rcx; mov (%rcx,%rbx,8),%rcx
    call hot_set_param_rng
idir_rng_next: inc %rbx; jmp idir_rng
idir_rng_done:
    xor %rbx,%rbx
idir_al:
    cmp -720(%rbp),%rbx; jae idir_done
    lea -648(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    cmp $1,%rax; je idir_ab; cmp $2,%rax; je idir_as
    cmp $3,%rax; je idir_ac; jmp idir_ag
idir_as:
    lea -936(%rbp),%rcx; cmpq $0,(%rcx,%rbx,8); jne idir_an
    lea -672(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    cmp $5000,%rax; jb idir_as_gpr; cmp $5007,%rax; ja idir_as_gpr
    # src xmm: dst xmm movsd, else movq to rax then store
    lea -1024(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    cmp $5000,%rax; jb idir_as_x2g; cmp $5007,%rax; ja idir_as_x2g
    lea s_movsd(%rip),%rsi; call emits
    lea -672(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; sub $4992,%rax; call emit_xmm_reg
    lea s_comma(%rip),%rsi; call emits
    lea -1024(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; sub $4992,%rax; call emit_xmm_reg
    lea s_nl(%rip),%rsi; call emits; jmp idir_an
idir_as_x2g:
    lea -672(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; sub $4992,%rax
    push %rbx; call emit_movq_xmm_rax; pop %rbx
    lea -1024(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    push %rbx; call emit_var_store; pop %rbx; jmp idir_an
idir_as_gpr:
    lea -1024(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    cmp $5000,%rax; jb idir_as_plain; cmp $5007,%rax; ja idir_as_plain
    lea s_movq(%rip),%rsi; call emits
    lea -672(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; call emit_var_operand
    lea s_comma(%rip),%rsi; call emits
    lea -1024(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; sub $4992,%rax; call emit_xmm_reg
    lea s_nl(%rip),%rsi; call emits; jmp idir_an
idir_as_plain:
    lea s_mov(%rip),%rsi; call emits
    lea -672(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; call emit_var_operand
    lea -1024(%rbp),%rcx; cmpq $6,(%rcx,%rbx,8); ja idir_as2
    lea s_comma(%rip),%rsi; call emits
    lea -1024(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; call emit_var_operand
    lea s_nl(%rip),%rsi; call emits; jmp idir_an
idir_as2:
    lea s_comma_rax(%rip),%rsi; call emits
    lea -1024(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    push %rbx; call emit_var_store; pop %rbx; jmp idir_an
idir_ac:
    lea -672(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    mov %rax,%rcx; cltq; cmp %rcx,%rax; je idir_ac2
    lea -1024(%rbp),%rcx; cmpq $6,(%rcx,%rbx,8); ja idir_ac3
    lea s_movabs_pre(%rip),%rsi; call emits; jmp idir_ac4
idir_ac3:
    lea s_movimm_rcx(%rip),%rsi; call emits
    lea -672(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; call emit_snum
    lea s_immend_rcx(%rip),%rsi; call emits
    lea s_mov_rcx_pre(%rip),%rsi; call emits; jmp idir_ac5
idir_ac2:
    lea -1024(%rbp),%rcx; cmpq $6,(%rcx,%rbx,8); ja idir_ac6
    lea s_movimm(%rip),%rsi; call emits; jmp idir_ac4
idir_ac6:
    lea s_movqimm(%rip),%rsi; call emits
idir_ac4:
    lea -672(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; call emit_snum
    lea s_comma(%rip),%rsi; call emits
idir_ac5:
    lea -1024(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; call emit_var_operand
    lea s_nl(%rip),%rsi; call emits; jmp idir_an
idir_ag:
    lea -600(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; mov %rax,pos(%rip)
    call inline_arg_hint
    push %rbx; call parse_expr; pop %rbx
    mov -16(%rbp),%rdi; add %rbx,%rdi
    mov expr_lo(%rip),%rsi; mov expr_hi(%rip),%rdx; mov expr_flags(%rip),%rcx
    call hot_set_param_rng
    call inline_arg_check
    cmpq $5,expr_type(%rip); je idir_agk; cmpq $12,expr_type(%rip); jne idir_ags
idir_agk:
    lea -1072(%rbp),%rcx; mov expr_target(%rip),%rax; mov %rax,(%rcx,%rbx,8)
idir_ags:
    lea -1024(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    push %rbx; call emit_var_store; pop %rbx; jmp idir_an
idir_ab:
    lea -672(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    push %rbx; call check_not_moved; pop %rbx
    lea -672(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    push %rbx; call mark_dirty_idx; pop %rbx
    lea -672(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    push %rbx; call nll_release; pop %rbx
    lea -672(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    push %rbx; call varentry; pop %rbx; mov %rax,%r12
    lea -696(%rbp),%rcx; mov (%rcx,%rbx,8),%rdx
    test %rdx,%rdx; jz idir_absh
    cmpq $0,32(%r12); je die_mut
    cmpq $0,48(%r12); jne die_borrow; cmpq $0,56(%r12); jne die_borrow
    movq $1,56(%r12)
    lea -1072(%rbp),%rcx; lea -672(%rbp),%rax; mov (%rax,%rbx,8),%rax
    mov %rax,(%rcx,%rbx,8); jmp idir_abreg
idir_absh:
    cmpq $0,56(%r12); jne die_borrow; incq 48(%r12)
idir_abreg:
    mov callborrow_count(%rip),%rcx; cmp $64,%rcx; jae die
    lea callborrows(%rip),%rax; lea -672(%rbp),%rdx; mov (%rdx,%rbx,8),%rdx
    mov %rdx,(%rax,%rcx,8)
    lea callborrow_mut(%rip),%rax; lea -696(%rbp),%rdx; mov (%rdx,%rbx,8),%rdx
    mov %rdx,(%rax,%rcx,8); incq callborrow_count(%rip)
    movq $1,force_frame(%rip); call clear_const
    cmpq $6,24(%r12); je idir_abst
    mov 16(%r12),%rax; cmp $5000,%rax; jb idir_abg; cmp $5007,%rax; ja idir_abg
    mov nextslot(%rip),%rcx; cmp $7,%rcx; jae idir_abx1; mov $7,%rcx
idir_abx1:
    mov %rcx,16(%r12); lea 1(%rcx),%rdx; mov %rdx,nextslot(%rip)
    cmp maxslot(%rip),%rcx; jbe idir_abx2; mov %rcx,maxslot(%rip)
idir_abx2:
    push %rcx; push %rax; lea s_movq(%rip),%rsi; call emits
    pop %rax; sub $4992,%rax; call emit_xmm_reg
    lea s_comma_minus(%rip),%rsi; call emits
    pop %rax; inc %rax; imul $8,%rax; call emitnum
    lea s_rbp_nl(%rip),%rsi; call emits
    mov 16(%r12),%rax; jmp idir_ablea
idir_abg: cmp $6,%rax; ja idir_ablea
    mov %rax,%rcx; mov borrowed_bitmap(%rip),%rdx
    bt %rcx,%rdx; jc idir_ablea2
    bts %rcx,%rdx; mov %rdx,borrowed_bitmap(%rip)
    mov nextslot(%rip),%rcx; cmp $7,%rcx; jae idir_abd1; mov $7,%rcx
idir_abd1:
    mov %rcx,16(%r12); lea 1(%rcx),%rdx; mov %rdx,nextslot(%rip)
    cmp maxslot(%rip),%rcx; jbe idir_abd2; mov %rcx,maxslot(%rip)
idir_abd2:
    push %rcx; push %rax; lea s_mov(%rip),%rsi; call emits
    pop %rax; call emit_var_operand
    lea s_comma_minus(%rip),%rsi; call emits
    pop %rax; inc %rax; imul $8,%rax; call emitnum
    lea s_rbp_nl(%rip),%rsi; call emits
    mov 16(%r12),%rax; jmp idir_ablea
idir_ablea2:
    mov 16(%r12),%rax; jmp idir_ablea
idir_abst:
    mov 40(%r12),%rdi; mov 16(%r12),%rax; xor %rsi,%rsi
    push %rbx; call struct_field_slot; pop %rbx
idir_ablea:
    push %rax; lea s_lea_minus(%rip),%rsi; call emits; pop %rax
    inc %rax; imul $8,%rax; call emitnum
    lea -1024(%rbp),%rcx; cmpq $6,(%rcx,%rbx,8); ja idir_ablea3
    lea s_rbp_comma(%rip),%rsi; call emits
    lea -1024(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; call emit_var_operand
    lea s_nl(%rip),%rsi; call emits; jmp idir_an
idir_ablea3:
    lea s_rbp_rax(%rip),%rsi; call emits
    lea -1024(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    push %rbx; call emit_var_store; pop %rbx
idir_an:
    lea -648(%rbp),%rcx; cmpq $2,(%rcx,%rbx,8); jne idir_an2
    lea -912(%rbp),%rcx; mov (%rcx,%rbx,8),%rdi; call pin_push
idir_an2: inc %rbx; jmp idir_al
idir_done:
    mov -712(%rbp),%rax; inc %rax; mov %rax,pos(%rip); jmp 20f
do_inline_call: # name ptr/len on stack, '(' consumed
    call fdest_push_clear
    push %rbp; mov %rsp,%rbp; sub $1240,%rsp; push %rbx
    push pin_count(%rip)
    mov 16(%rbp),%rax; mov 8(%rbp),%rdx; call find_fn
    mov %rax,-1088(%rbp)
    imul $384,%rax; lea fns(%rip),%rcx; add %rcx,%rax; mov %rax,-8(%rbp)
    mov srcbase(%rip),%rax; mov %rax,-1096(%rbp)
    mov endp(%rip),%rax; mov %rax,-1104(%rbp)
    mov arena_origin(%rip),%rax; mov %rax,-1112(%rbp)
    mov tr_ctx_kind(%rip),%rax; mov %rax,-1120(%rbp)
    mov tr_ctx_aux(%rip),%rax; mov %rax,-1128(%rbp)
    mov tr_ctx_trait(%rip),%rax; mov %rax,-1136(%rbp)
    mov subst_self_kind(%rip),%rax; mov %rax,-1144(%rbp)
    mov subst_self_aux(%rip),%rax; mov %rax,-1152(%rbp)
    mov s46_dc_depth(%rip),%rax; mov %rax,-1160(%rbp)
    mov varcount(%rip),%rax; mov %rax,-16(%rbp)
    mov xmmcount(%rip),%rax; mov %rax,-1160(%rbp)
    mov fborrow_count(%rip),%rax; mov %rax,-1168(%rbp)
    mov fborrow_overflow(%rip),%rax; mov %rax,-1176(%rbp)
    # append callee borrowed/method names so inline f64 params/locals demote
    mov pos(%rip),%rax; mov %rax,-1184(%rbp)
    mov srcbase(%rip),%rax; mov %rax,-1192(%rbp)
    mov endp(%rip),%rax; mov %rax,-1200(%rbp)
    mov arena_origin(%rip),%rax; mov %rax,-1208(%rbp)
    lea fn_srcbase(%rip),%rax; mov -1088(%rbp),%rcx
    mov (%rax,%rcx,8),%rax; test %rax,%rax; jz 9681f
    mov %rax,srcbase(%rip)
    lea fn_endp(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,endp(%rip)
    lea fn_origin(%rip),%rax; mov (%rax,%rcx,8),%rax
    mov %rax,arena_origin(%rip)
9681: mov -8(%rbp),%rax; mov 192(%rax),%rax; mov %rax,pos(%rip)
    call fborrow_scan_fn
    mov -1184(%rbp),%rax; mov %rax,pos(%rip)
    mov -1192(%rbp),%rax; mov %rax,srcbase(%rip)
    mov -1200(%rbp),%rax; mov %rax,endp(%rip)
    mov -1208(%rbp),%rax; mov %rax,arena_origin(%rip)
    mov regcount(%rip),%rax; mov %rax,-184(%rbp)
    mov nextslot(%rip),%rax; mov %rax,-192(%rbp)
    mov ret_label(%rip),%rax; mov %rax,-24(%rbp)
    mov ret_prefix(%rip),%rax; mov %rax,-152(%rbp)
    mov fn_ret_type(%rip),%rax; mov %rax,-32(%rbp)
    mov fn_ret_aux(%rip),%rax; mov %rax,-40(%rbp)
    mov cond_label(%rip),%rax; mov %rax,-64(%rbp)
    mov cond_prefix(%rip),%rax; mov %rax,-72(%rbp)
    mov cond_armed(%rip),%rax; mov %rax,-80(%rbp)
    mov cond_done(%rip),%rax; mov %rax,-88(%rbp)
    mov temp_depth(%rip),%rax; mov %rax,-96(%rbp)
    mov borrow_mode(%rip),%rax; mov %rax,-104(%rbp)
    mov callborrow_count(%rip),%rax; mov %rax,-512(%rbp)
    movq $-1,-1072(%rbp); movq $-1,-1064(%rbp); movq $-1,-1056(%rbp)
    movq $-1,-1048(%rbp); movq $-1,-1040(%rbp); movq $-1,-1032(%rbp)
    movq $1,borrow_mode(%rip)
    mov let_type(%rip),%rax; mov %rax,-112(%rbp)
    mov let_arrlen(%rip),%rax; mov %rax,-120(%rbp)
    mov let_aux(%rip),%rax; mov %rax,-128(%rbp)
    mov ctor_type(%rip),%rax; mov %rax,-136(%rbp)
    mov ctor_tag(%rip),%rax; mov %rax,-144(%rbp)
    mov cond_positive(%rip),%rax; mov %rax,-200(%rbp)
    mov cmov_active(%rip),%rax; mov %rax,-208(%rbp)
    mov cmov_dst(%rip),%rax; mov %rax,-216(%rbp)
    mov cmov_kind(%rip),%rax; mov %rax,-224(%rbp)
    mov cmov_val(%rip),%rax; mov %rax,-232(%rbp)
    mov cmov_end(%rip),%rax; mov %rax,-240(%rbp)
    mov cmov_idx(%rip),%rax; mov %rax,-248(%rbp)
    mov cmov_rhs_idx(%rip),%rax; mov %rax,-256(%rbp)
    mov unsafe_depth(%rip),%rax; mov %rax,-264(%rbp)
    mov hint_kind(%rip),%rax; mov %rax,-272(%rbp)
    mov hint_aux(%rip),%rax; mov %rax,-280(%rbp)
    mov cur_sret_size(%rip),%rax; mov %rax,-288(%rbp)
    mov cur_sret_slot(%rip),%rax; mov %rax,-296(%rbp)
    mov gp_n(%rip),%rax; mov %rax,-304(%rbp)
    mov gp_concrete(%rip),%rax; mov %rax,-312(%rbp)
    mov subst_n(%rip),%rax; mov %rax,-384(%rbp)
    mov defer_count(%rip),%rax; mov %rax,-480(%rbp)
    mov defer_base(%rip),%rax; mov %rax,-488(%rbp)
    mov loop_id(%rip),%rax; mov %rax,-552(%rbp)
    mov loop_rotate(%rip),%rax; mov %rax,-560(%rbp)
    mov loop_defer_base(%rip),%rax; mov %rax,-568(%rbp)
    mov loop_cont_used(%rip),%rax; mov %rax,-576(%rbp)
    mov fn_body_end(%rip),%rax; mov %rax,-496(%rbp)
    mov cur_param_count(%rip),%rax; mov %rax,-504(%rbp)
    mov hot_depth(%rip),%rax; mov %rax,-544(%rbp)
    mov -8(%rbp),%rax; cmpq $2,208(%rax); jne 968f
    incq hot_depth(%rip)
968:
    xor %rbx,%rbx
971: cmp $4,%rbx; jae 972f
    lea gp_ptrs(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    lea -344(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    lea gp_lens(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    lea -376(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    lea subst_kind(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    lea -416(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    lea subst_aux(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    lea -448(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; jmp 971b
972: mov -8(%rbp),%rax; cmpq $0,280(%rax); je 973f
    cmpq $0,gen_explicit(%rip); je 974f
    mov 280(%rax),%rax; mov %rax,subst_n(%rip)
    sub exp_offset(%rip),%rax; cmp exp_n(%rip),%rax; jne die_type
    xor %rbx,%rbx
978: cmp $4,%rbx; jae 979f
    lea subst_kind(%rip),%rcx; movq $0,(%rcx,%rbx,8)
    lea subst_aux(%rip),%rcx; movq $0,(%rcx,%rbx,8)
    inc %rbx; jmp 978b
979: xor %rbx,%rbx
975: cmp exp_n(%rip),%rbx; jae 973f
    lea exp_kind(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    cmp $1,%rax; je 976f; cmp $2,%rax; je 976f; cmp $8,%rax; je 976f
    cmp $28,%rax; je 976f; cmp $6,%rax; je 976f; cmp $7,%rax; je 976f
    cmp $33,%rax; je 976f; cmp $36,%rax; je 976f; cmp $37,%rax; je 976f
    cmp $50,%rax; je 976f
    push %rax; call is_ref_type; test %rax,%rax; pop %rax; jz die_type
976: mov %rbx,%rcx; add exp_offset(%rip),%rcx
    lea subst_kind(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea exp_aux(%rip),%rdx; mov (%rdx,%rbx,8),%rax
    lea subst_aux(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    inc %rbx; jmp 975b
974: mov -8(%rbp),%rax; mov 280(%rax),%rax; mov %rax,subst_n(%rip)
    xor %rbx,%rbx
977: cmp $4,%rbx; jae 973f
    lea subst_kind(%rip),%rcx; movq $0,(%rcx,%rbx,8)
    lea subst_aux(%rip),%rcx; movq $0,(%rcx,%rbx,8)
    inc %rbx; jmp 977b
973: movq $0,gen_explicit(%rip); movq $0,exp_offset(%rip)
    movq $0,cond_positive(%rip); movq $0,cmov_active(%rip)
    # r15 holds a live LHS only when temp_depth>0; else skip push/pop
    cmpq $0,temp_depth(%rip); je 97f
    lea s_push_r15(%rip),%rsi; call emits
97:
    movq $1,temp_used(%rip); movq $0,temp_depth(%rip)
    mov -8(%rbp),%rax; cmpq $0,24(%rax); je 10f
    cmpq $1,24(%rax); je 11f
    jmp idir_try
idir_normal:
    xor %rbx,%rbx
1:  mov -8(%rbp),%rax; cmp 24(%rax),%rbx; jae 2f
    call inline_arg_hint
    push %rbx; mov $44,%rdi; call bare_var_ahead; pop %rbx
    cmp $0,%rax; jge idir_bare
    push %rbx; mov $41,%rdi; call bare_var_ahead; pop %rbx
    cmp $0,%rax; jge idir_bare
    push %rbx; call paren_bare_ahead; pop %rbx
idir_bare:
    lea -920(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    push %rbx; call parse_expr; pop %rbx
    lea -920(%rbp),%rcx; mov (%rcx,%rbx,8),%rdi; call pin_push
    lea -768(%rbp),%rcx; mov expr_lo(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    lea -816(%rbp),%rcx; mov expr_hi(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    lea -864(%rbp),%rcx; mov expr_flags(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    call inline_arg_check
    cmpq $5,expr_type(%rip); je 13f; cmpq $12,expr_type(%rip); jne 14f
13: lea -1072(%rbp),%rcx; mov expr_target(%rip),%rax; mov %rax,(%rcx,%rbx,8)
14: lea s_push(%rip),%rsi; call emits
    call inline_param_is_str; test %rax,%rax; jz 12f
    lea s_push_rdx(%rip),%rsi; call emits
12: inc %rbx; mov -8(%rbp),%rax; cmp 24(%rax),%rbx; jae 1b
    push %rbx; mov $44,%rdi; call expectc; pop %rbx; jmp 1b
2:  mov $41,%rdi; call expectc; xor %rbx,%rbx
3:  mov -8(%rbp),%rax; cmp 24(%rax),%rbx; jae 4f
    call add_inline_param; lea -1024(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; jmp 3b
4:  xor %rbx,%rbx
411: mov -8(%rbp),%rax; cmp 24(%rax),%rbx; jae 412f
    mov -16(%rbp),%rdi; add %rbx,%rdi
    lea -768(%rbp),%rcx; mov (%rcx,%rbx,8),%rsi
    lea -816(%rbp),%rcx; mov (%rcx,%rbx,8),%rdx
    lea -864(%rbp),%rcx; mov (%rcx,%rbx,8),%rcx
    call hot_set_param_rng; inc %rbx; jmp 411b
412: mov -8(%rbp),%rax; mov 24(%rax),%rbx
41: test %rbx,%rbx; jz 20f; dec %rbx
    call inline_param_is_str; test %rax,%rax; jnz 42f
    lea -1024(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    cmp $6,%rax; ja 43f
    push %rax; lea s_pop_pre(%rip),%rsi; call emits; pop %rax
    call emit_var_operand; lea s_nl(%rip),%rsi; call emits; jmp 41b
43: lea s_pop_rax(%rip),%rsi; call emits
    lea -1024(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; push %rbx; call emit_var_store; pop %rbx
    jmp 41b
42: # &str inline param: pop len, pop ptr, store both words
    lea s_pop_rdx(%rip),%rsi; call emits
    lea s_pop_rax(%rip),%rsi; call emits
    lea -1024(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    push %rbx; mov $8,%rcx; xor %rdi,%rdi; call emit_store_typed; pop %rbx
    jmp 41b
10: mov $41,%rdi; call expectc; jmp 20f
11: mov -8(%rbp),%rax; cmpq $0,280(%rax); je 110f
    cmpq $1,subst_kind(%rip); jne 111f
    cmpq $13,32(%rax); je 110f; cmpq $1,32(%rax); jne 111f
110: mov -8(%rbp),%rax; cmpq $1,32(%rax); je 1120f
    cmpq $13,32(%rax); jne 111f
1120:
    push pos(%rip)
    movq $1,simple_scan_only(%rip); xor %rdi,%rdi; call try_simple_arg
    movq $0,simple_scan_only(%rip); test %rax,%rax; jz 112f
    cmpq $6,regcount(%rip); jb 113f
    cmpq $1,simple_kind(%rip); jne 114f
    cmpq $6,simple_val(%rip); ja 112f
114: cmpq $3,simple_kind(%rip); je 112f
    cmpq $2,simple_kind(%rip); jne 113f
    mov simple_val(%rip),%rax; cltq; cmp simple_val(%rip),%rax; jne 112f
113: add $8,%rsp
    xor %rbx,%rbx; call add_inline_param; call emit_simple_to_slot
    cmpq $2,simple_kind(%rip); jne 1141f
    mov -16(%rbp),%rdi; mov simple_val(%rip),%rsi; mov %rsi,%rdx; mov $3,%rcx
    call hot_set_param_rng; jmp 118f
1141: mov simple_val(%rip),%rax; call idx_of_i64_slot
    cmp $0,%rax; jl 118f
    mov %rax,%rcx
    lea rng_lo(%rip),%rax; mov (%rax,%rcx,8),%rsi
    lea rng_hi(%rip),%rax; mov (%rax,%rcx,8),%rdx
    lea rng_flags(%rip),%rax; mov (%rax,%rcx,8),%rcx
    cmpq $3,simple_kind(%rip); jne 1142f
    add simple_disp(%rip),%rsi; add simple_disp(%rip),%rdx
1142: mov -16(%rbp),%rdi; call hot_set_param_rng
118:
    mov $41,%rdi; call expectc; jmp 20f
112: pop %rax; mov %rax,pos(%rip)
111: xor %rbx,%rbx; call inline_arg_hint; call parse_expr
    mov -16(%rbp),%rdi
    mov expr_lo(%rip),%rsi; mov expr_hi(%rip),%rdx; mov expr_flags(%rip),%rcx
    call hot_set_param_rng
    xor %rbx,%rbx; call inline_arg_check
    cmpq $5,expr_type(%rip); je 116f; cmpq $12,expr_type(%rip); jne 117f
116: mov expr_target(%rip),%rax; mov %rax,-520(%rbp)
117: mov $41,%rdi; call expectc; xor %rbx,%rbx
    call add_inline_param
    push %rax; xor %rbx,%rbx; call inline_param_is_str
    test %rax,%rax; pop %rax; jnz 115f
    call emit_var_store; jmp 20f
115: mov $8,%rcx; xor %rdi,%rdi; call emit_store_typed
20: mov pos(%rip),%rax; mov %rax,-48(%rbp)
    mov -8(%rbp),%rax; cmpq $0,280(%rax); je 201f
    xor %rbx,%rbx
202: cmp subst_n(%rip),%rbx; jae 203f
    lea subst_kind(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    cmp $1,%rax; je 204f; cmp $2,%rax; je 204f; cmp $8,%rax; je 204f
    cmp $28,%rax; je 204f; cmp $33,%rax; je 204f; cmp $13,%rax; je 204f
    cmp $36,%rax; je 204f; cmp $37,%rax; je 204f
    cmp $50,%rax; je 204f
    cmp $6,%rax; je 2020f; cmp $7,%rax; je 2020f
    push %rax; call is_ref_type; test %rax,%rax; pop %rax; jnz 204f
    jmp die_type
2020:
    xor %rcx,%rcx
2021: mov -8(%rbp),%rax; cmp 24(%rax),%rcx; jae 204f
    cmpq $13,32(%rax,%rcx,8); jne 2022f
    cmp %rbx,88(%rax,%rcx,8); je die_type
2022: inc %rcx; jmp 2021b
204: inc %rbx; jmp 202b
203: mov -8(%rbp),%rax; mov %rax,tr_bound_entry(%rip); call tr_check_bounds
    mov -8(%rbp),%rax; mov (%rax),%rdi; mov 8(%rax),%rsi
    lea s46_n_pingetmut(%rip),%rdx; call s46_name3
    test %rax,%rax; jz 2031f
    mov subst_kind(%rip),%rdi; mov subst_aux(%rip),%rsi
    mov $3,%rdx; xor %rcx,%rcx; call s46_type_auto
    test %rax,%rax; jz die_pin
2031: mov -8(%rbp),%rax; mov 16(%rax),%rdi; mov 80(%rax),%rsi
    call subst_type; mov %rax,-464(%rbp); mov %rdx,-472(%rbp); jmp 205f
201: mov -8(%rbp),%rax; mov 16(%rax),%rax; mov %rax,-464(%rbp)
    mov -8(%rbp),%rax; mov 80(%rax),%rax; mov %rax,-472(%rbp)
205: incq labelctr(%rip); mov labelctr(%rip),%rax; mov %rax,-56(%rbp)
    mov %rax,ret_label(%rip); lea s_Liret(%rip),%rax; mov %rax,ret_prefix(%rip)
    mov -464(%rbp),%rax; mov %rax,fn_ret_type(%rip)
    mov -472(%rbp),%rax; mov %rax,fn_ret_aux(%rip); incq inline_active(%rip)
    movq $0,hint_kind(%rip); movq $0,cur_sret_size(%rip)
    mov -8(%rbp),%rax; cmpq $0,280(%rax); je 206f
    mov 280(%rax),%rax; mov %rax,gp_n(%rip); movq $1,gp_concrete(%rip)
    mov -8(%rbp),%rax; mov 288(%rax),%rcx; lea gp_ptrs(%rip),%rdx; mov %rcx,(%rdx)
    mov 296(%rax),%rcx; lea gp_lens(%rip),%rdx; mov %rcx,(%rdx)
    mov 304(%rax),%rcx; lea gp_ptrs(%rip),%rdx; mov %rcx,8(%rdx)
    mov 312(%rax),%rcx; lea gp_lens(%rip),%rdx; mov %rcx,8(%rdx); jmp 207f
206: movq $0,gp_n(%rip); movq $0,gp_concrete(%rip)
207:
    lea fn_ctx_kind(%rip),%rax; mov -1088(%rbp),%rcx
    mov (%rax,%rcx,8),%rax; mov %rax,tr_ctx_kind(%rip)
    lea fn_ctx_aux(%rip),%rax; mov (%rax,%rcx,8),%rax
    mov %rax,tr_ctx_aux(%rip)
    lea fn_ctx_trait(%rip),%rax; mov (%rax,%rcx,8),%rax
    mov %rax,tr_ctx_trait(%rip)
    mov tr_ctx_kind(%rip),%rax; mov %rax,subst_self_kind(%rip)
    mov tr_ctx_aux(%rip),%rax; mov %rax,subst_self_aux(%rip)
    lea fn_srcbase(%rip),%rax; mov -1088(%rbp),%rcx
    mov (%rax,%rcx,8),%rax; test %rax,%rax; jz 2071f
    mov %rax,srcbase(%rip)
    lea fn_endp(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,endp(%rip)
    lea fn_origin(%rip),%rax; mov (%rax,%rcx,8),%rax
    mov %rax,arena_origin(%rip)
2071:
    mov -8(%rbp),%rax; mov 272(%rax),%rax; mov %rax,unsafe_depth(%rip)
    mov defer_count(%rip),%rax; mov %rax,defer_base(%rip)
    movq $0,loop_id(%rip)
    mov -8(%rbp),%rax; mov 24(%rax),%rax; mov %rax,cur_param_count(%rip)
    mov -8(%rbp),%rax; mov 192(%rax),%rcx; add 200(%rax),%rcx
    mov %rcx,fn_body_end(%rip)
    mov -8(%rbp),%rax; mov 192(%rax),%rax; mov %rax,pos(%rip)
    call parse_block
    mov -1096(%rbp),%rax; mov %rax,srcbase(%rip)
    mov -1104(%rbp),%rax; mov %rax,endp(%rip)
    mov -1112(%rbp),%rax; mov %rax,arena_origin(%rip)
    mov -1120(%rbp),%rax; mov %rax,tr_ctx_kind(%rip)
    mov -1128(%rbp),%rax; mov %rax,tr_ctx_aux(%rip)
    mov -1136(%rbp),%rax; mov %rax,tr_ctx_trait(%rip)
    mov -1144(%rbp),%rax; mov %rax,subst_self_kind(%rip)
    mov -1152(%rbp),%rax; mov %rax,subst_self_aux(%rip)
    mov -480(%rbp),%rax; mov %rax,defer_count(%rip)
    mov -488(%rbp),%rax; mov %rax,defer_base(%rip)
    mov -552(%rbp),%rax; mov %rax,loop_id(%rip)
    mov -560(%rbp),%rax; mov %rax,loop_rotate(%rip)
    mov -568(%rbp),%rax; mov %rax,loop_defer_base(%rip)
    mov -576(%rbp),%rax; mov %rax,loop_cont_used(%rip)
    mov -496(%rbp),%rax; mov %rax,fn_body_end(%rip)
    mov -504(%rbp),%rax; mov %rax,cur_param_count(%rip)
    mov -1160(%rbp),%rax; mov %rax,s46_dc_depth(%rip)
    mov -264(%rbp),%rax; mov %rax,unsafe_depth(%rip)
    mov -48(%rbp),%rax; mov %rax,pos(%rip); decq inline_active(%rip)
    mov -24(%rbp),%rax; mov %rax,ret_label(%rip)
    mov -152(%rbp),%rax; mov %rax,ret_prefix(%rip)
    mov -32(%rbp),%rax; mov %rax,fn_ret_type(%rip)
    mov -40(%rbp),%rax; mov %rax,fn_ret_aux(%rip)
    mov -64(%rbp),%rax; mov %rax,cond_label(%rip)
    mov -72(%rbp),%rax; mov %rax,cond_prefix(%rip)
    mov -80(%rbp),%rax; mov %rax,cond_armed(%rip)
    mov -88(%rbp),%rax; mov %rax,cond_done(%rip)
    mov -96(%rbp),%rax; mov %rax,temp_depth(%rip)
    mov -104(%rbp),%rax; mov %rax,borrow_mode(%rip)
    mov -112(%rbp),%rax; mov %rax,let_type(%rip)
    mov -120(%rbp),%rax; mov %rax,let_arrlen(%rip)
    mov -128(%rbp),%rax; mov %rax,let_aux(%rip)
    mov -136(%rbp),%rax; mov %rax,ctor_type(%rip)
    mov -144(%rbp),%rax; mov %rax,ctor_tag(%rip)
    mov -200(%rbp),%rax; mov %rax,cond_positive(%rip)
    mov -208(%rbp),%rax; mov %rax,cmov_active(%rip)
    mov -216(%rbp),%rax; mov %rax,cmov_dst(%rip)
    mov -224(%rbp),%rax; mov %rax,cmov_kind(%rip)
    mov -232(%rbp),%rax; mov %rax,cmov_val(%rip)
    mov -240(%rbp),%rax; mov %rax,cmov_end(%rip)
    mov -248(%rbp),%rax; mov %rax,cmov_idx(%rip)
    mov -256(%rbp),%rax; mov %rax,cmov_rhs_idx(%rip)
    mov -272(%rbp),%rax; mov %rax,hint_kind(%rip)
    mov -280(%rbp),%rax; mov %rax,hint_aux(%rip)
    mov -288(%rbp),%rax; mov %rax,cur_sret_size(%rip)
    mov -296(%rbp),%rax; mov %rax,cur_sret_slot(%rip)
    mov -304(%rbp),%rax; mov %rax,gp_n(%rip)
    mov -312(%rbp),%rax; mov %rax,gp_concrete(%rip)
    mov -384(%rbp),%rax; mov %rax,subst_n(%rip)
    xor %rbx,%rbx
981: cmp $4,%rbx; jae 982f
    lea -344(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    lea gp_ptrs(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -376(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    lea gp_lens(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -416(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    lea subst_kind(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -448(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    lea subst_aux(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; jmp 981b
982: call truncate_ret_jmp; test %rax,%rax; jnz 61f
    lea s_xor_eax(%rip),%rsi; call emits
61: mov -56(%rbp),%rax; lea s_Liret(%rip),%rsi; call emitlabel
    lea s_colon(%rip),%rsi; call emits
    cmpq $0,temp_depth(%rip); je 98f
    lea s_pop_r15(%rip),%rsi; call emits
98: # release temporary borrows from args/body, kill mut-arg intervals
    mov -512(%rbp),%rcx
inl_rel: cmp callborrow_count(%rip),%rcx; jae inl_rel_done
    lea callborrows(%rip),%rax; mov (%rax,%rcx,8),%rax; push %rcx; call varentry
    pop %rcx; lea callborrow_mut(%rip),%rdx; cmpq $0,(%rdx,%rcx,8); je inl_rel_shared
    cmpq $0,56(%rax); jle 98f; decq 56(%rax)
98:
    push %rcx; lea callborrows(%rip),%rax; mov (%rax,%rcx,8),%rax
    push %rax; call rng_mark; pop %rax; call rng_kill_var
    lea elem_flags(%rip),%rcx; movq $0,(%rcx,%rax,8); pop %rcx; jmp inl_rel_next
inl_rel_shared: decq 48(%rax)
inl_rel_next: inc %rcx; jmp inl_rel
inl_rel_done:
    mov -512(%rbp),%rax; mov %rax,callborrow_count(%rip)
    xor %rbx,%rbx
inl_kill: cmp $3,%rbx; jae inl_kill_done
    lea -1072(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; cmp $0,%rax; jl inl_kill_next
    push %rbx; push %rax; call rng_mark; pop %rax; call rng_kill_var
    lea elem_flags(%rip),%rcx; movq $0,(%rcx,%rax,8); pop %rbx
inl_kill_next: inc %rbx; jmp inl_kill
inl_kill_done:
    mov -544(%rbp),%rax; mov %rax,hot_depth(%rip)
    mov -16(%rbp),%rax; mov %rax,varcount(%rip)
    mov -1160(%rbp),%rax; mov %rax,xmmcount(%rip)
    mov -1168(%rbp),%rax; mov %rax,fborrow_count(%rip)
    mov -1176(%rbp),%rax; mov %rax,fborrow_overflow(%rip)
    mov -184(%rbp),%rax; mov %rax,regcount(%rip)
    mov -192(%rbp),%rax; mov %rax,nextslot(%rip)
    mov -464(%rbp),%rax; mov %rax,expr_type(%rip)
    mov -472(%rbp),%rax; mov %rax,expr_aux(%rip)
    call chk_invalidate
    call clear_const
    pop %rax; mov %rax,pin_count(%rip)
    pop %rbx; leave; call fdest_pop_restore; add $16,%rsp; ret


do_forget: # kw74 forget/bhule_jao/ভুলে_যাও(x); name on stack, safe context.
    # x must be a bare local var (self/ami/আমি allowed); anything else
    # (literal, field, call, expr, unknown) is die_forget. Marks x moved
    # unconditionally (Copy too): scope-exit Drop skipped via
    # emit_drop_var, later use die_move. Borrow-checked like a move;
    # a borrow held by x itself is released. Value: i64 0. Already
    # moved x: no-op (idempotent, stage1 parity, see header).
    call fdest_push_clear
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov 8(%rbp),%rax; add %rax,pos(%rip)
    movq $0,hint_kind(%rip)
    mov $40,%rdi; call expectc
    call peekident; test %rdx,%rdx; jz die_forget
    mov %rax,-16(%rbp); mov %rdx,-24(%rbp); call kwid
    cmp $0,%rax; je 1f; cmp $44,%rax; jne die_forget
1:  mov -16(%rbp),%rax; mov -24(%rbp),%rdx; call findvaridx
    cmp $0,%rax; jl die_forget; mov %rax,-8(%rbp)
    mov -24(%rbp),%rax; add %rax,pos(%rip)
    call peekc; cmp $41,%rax; jne die_forget; incq pos(%rip)
    mov -8(%rbp),%rcx; lea moved_flags(%rip),%rax
    cmpq $0,(%rax,%rcx,8); jne 2f # already moved: idempotent no-op
    mov -8(%rbp),%rax; call nll_release
    mov -8(%rbp),%rax; call varentry
    cmpq $0,48(%rax); jne die_borrow; cmpq $0,56(%rax); jne die_borrow
    mov -8(%rbp),%rax; call release_holder
    mov -8(%rbp),%rcx; lea moved_flags(%rip),%rax; movq $1,(%rax,%rcx,8)
    lea nonneg(%rip),%rax; movq $0,(%rax,%rcx,8)
    mov -8(%rbp),%rax; call rng_kill_var
    mov -8(%rbp),%rax; call mark_dirty_idx
2:  mov -8(%rbp),%rdi; xor %rsi,%rsi; call drop_flag_emit
    lea s_zero(%rip),%rsi; call emits
    movq $1,expr_type(%rip); movq $0,expr_aux(%rip)
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    movq $0,expr_pending(%rip); movq $-1,last_bare_idx(%rip)
    xor %eax,%eax; call set_const
    leave; call fdest_pop_restore; add $16,%rsp; ret
s46_name_is: # rdi ptr rsi len rdx cstr -> rax 1/0
    xor %rcx,%rcx
1:  cmp %rsi,%rcx; jae 2f
    mov (%rdi,%rcx),%al; cmp %al,(%rdx,%rcx); jne 9f
    inc %rcx; jmp 1b
2:  cmpb $0,(%rdx,%rcx); jne 9f; mov $1,%rax; ret
9:  xor %eax,%eax; ret
do_simd_ctor: # rax kw 91 i64x4 / 92 f64x2, name on stack
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx
    mov %rax,-8(%rbp)
    mov 8(%rbp),%rax; add %rax,pos(%rip)
    cmpq $91,-8(%rbp); je 91f
    movq $5,s46_syn_cat(%rip); movq $2,s46_syn_n(%rip); movq $28,-16(%rbp)
    lea s46_syn_t(%rip),%rax; movq $28,(%rax); movq $28,8(%rax)
    jmp 92f
91: movq $4,s46_syn_cat(%rip); movq $4,s46_syn_n(%rip); movq $1,-16(%rbp)
    lea s46_syn_t(%rip),%rax
    movq $1,(%rax); movq $1,8(%rax); movq $1,16(%rax); movq $1,24(%rax)
92: movq $0,s46_syn_ek(%rip); movq $0,s46_syn_ea(%rip)
    lea s46_syn_a(%rip),%rax
    movq $0,(%rax); movq $0,8(%rax); movq $0,16(%rax); movq $0,24(%rax)
    call s46_synth; mov %rax,-24(%rbp)
    mov s46_syn_n(%rip),%rdi; call alloc_temp; mov %rax,-32(%rbp)
    mov $40,%rdi; call expectc; xor %rbx,%rbx
1:  cmp s46_syn_n(%rip),%rbx; jae 2f
    mov -16(%rbp),%rax; mov %rax,hint_kind(%rip); movq $0,hint_aux(%rip)
    push %rbx; call parse_expr; pop %rbx
    mov -16(%rbp),%rdi; xor %rsi,%rsi; push %rbx
    call check_expr_typed; pop %rbx
    lea s_movstore2(%rip),%rsi; call emits
    mov -32(%rbp),%rax; add s46_syn_n(%rip),%rax; dec %rax; sub %rbx,%rax
    call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
    inc %rbx
    cmp s46_syn_n(%rip),%rbx; jae 1b
    mov $44,%rdi; call expectc; jmp 1b
2:  mov $41,%rdi; call expectc
    mov -32(%rbp),%rax; add s46_syn_n(%rip),%rax; dec %rax
    call emit_lea_slot
    movq $6,expr_type(%rip); mov -24(%rbp),%rax; mov %rax,expr_aux(%rip)
    call clear_const; pop %rbx; leave; add $16,%rsp; ret
do_s46_builtin: # rax kw 93..99, name on stack
    push %rbp; mov %rsp,%rbp; sub $80,%rsp
    mov %rax,-8(%rbp)
    mov fdest(%rip),%rax; mov %rax,-48(%rbp)
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    mov 8(%rbp),%rax; add %rax,pos(%rip)
    movq $0,hint_kind(%rip)
    cmpq $93,-8(%rbp); jne 1f; movq $47,hint_kind(%rip)
1:  cmpq $98,-8(%rbp); jne 2f; movq $48,hint_kind(%rip)
2:  mov $40,%rdi; call expectc; call parse_expr
    mov expr_type(%rip),%rax; mov %rax,-16(%rbp)
    mov expr_aux(%rip),%rax; mov %rax,-24(%rbp)
    mov $41,%rdi; call expectc
    cmpq $93,-8(%rbp); je 93f; cmpq $94,-8(%rbp); je 94f
    cmpq $95,-8(%rbp); je 95f; cmpq $96,-8(%rbp); je 96f
    cmpq $97,-8(%rbp); je 97f; cmpq $98,-8(%rbp); je 98f
    # 99 bits_f32(i64) -> f32
    cmpq $1,-16(%rbp); jne die_type
    mov $43,%rdi; call s46_emit_trunc
    movq $48,expr_type(%rip); jmp 90f
93: cmpq $47,-16(%rbp); je 931f
    cmpq $1,-16(%rbp); jne die_type
    cmpq $1,s46_lit(%rip); jne die_type
    mov $47,%rdi; mov s46_litval(%rip),%rsi; call s46_lit_ok
    test %rax,%rax; jz die_type
931: movq $1,expr_type(%rip); jmp 90f
94: cmpq $1,-16(%rbp); jne die_type
    mov $47,%rdi; call s46_emit_range
    movq $47,expr_type(%rip); jmp 90f
95: cmpq $1,-16(%rbp); jne die_type
    lea s46s_char_from(%rip),%rsi; call emits
    incq labelctr(%rip); mov labelctr(%rip),%rax
    lea s_Lok(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
    lea s46s_char_from2(%rip),%rsi; call emits
    mov labelctr(%rip),%rax; lea s_Lok(%rip),%rsi; call emitlabel
    lea s_colon(%rip),%rsi; call emits
    mov $9,%rdi; mov $47,%rsi; xor %rdx,%rdx; xor %rcx,%rcx; xor %r8,%r8
    call intern_type; mov %rax,expr_aux(%rip)
    movq $9,expr_type(%rip); jmp 90f
98: cmpq $48,-16(%rbp); je 981f
    cmpq $28,-16(%rbp); jne die_type
    cmpq $2,s46_lit(%rip); jne die_type
    mov $48,%rdi; call s46_emit_trunc
981: movq $1,expr_type(%rip); jmp 90f
96: cmpq $11,-16(%rbp); jne die_type; movq $2,-32(%rbp); jmp 99f
97: cmpq $12,-16(%rbp); jne die_type; movq $3,-32(%rbp)
99: # vec_slice: decl must be Vec instantiation
    mov -24(%rbp),%rax; call struct_entry; mov %rax,-40(%rbp)
    cmpq $2,296(%rax); jne die_type
    mov 288(%rax),%rax; call struct_entry
    mov (%rax),%rdi; mov 8(%rax),%rsi; lea s46s_vec0(%rip),%rdx
    call s46_name_is; test %rax,%rax; jnz 991f
    mov -40(%rbp),%rax; mov 288(%rax),%rax; call struct_entry
    mov (%rax),%rdi; mov 8(%rax),%rsi; lea s46s_vec1(%rip),%rdx
    call s46_name_is; test %rax,%rax; jnz 991f
    mov -40(%rbp),%rax; mov 288(%rax),%rax; call struct_entry
    mov (%rax),%rdi; mov 8(%rax),%rsi; lea s46s_vec2(%rip),%rdx
    call s46_name_is; test %rax,%rax; jz die_type
991: mov -40(%rbp),%rax
    mov 384(%rax),%rcx; mov %rcx,s46_syn_ek(%rip)
    mov 392(%rax),%rcx; mov %rcx,s46_syn_ea(%rip)
    mov -32(%rbp),%rax; mov %rax,s46_syn_cat(%rip)
    movq $2,s46_syn_n(%rip)
    lea s46_syn_t(%rip),%rax; movq $1,(%rax); movq $1,8(%rax)
    lea s46_syn_a(%rip),%rax; movq $0,(%rax); movq $0,8(%rax)
    call s46_synth; mov %rax,-56(%rbp)
    mov $2,%rdi; call alloc_temp; mov %rax,-64(%rbp)
    lea s46s_vec_slice_emit(%rip),%rsi; call emits
    mov -64(%rbp),%rax; inc %rax; call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
    lea s46s_vec_slice_emit2(%rip),%rsi; call emits
    mov -64(%rbp),%rax; call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
    mov -64(%rbp),%rax; inc %rax; call emit_lea_slot
    movq $6,expr_type(%rip); mov -56(%rbp),%rax; mov %rax,expr_aux(%rip)
    mov -48(%rbp),%rax; mov %rax,fdest(%rip); movq $0,fdest_done(%rip)
    call clear_const; leave; add $16,%rsp; ret
90: movq $0,expr_aux(%rip)
    mov -48(%rbp),%rax; mov %rax,fdest(%rip); movq $0,fdest_done(%rip)
    call clear_const; leave; add $16,%rsp; ret
do_panic: # kw100 panic (renumbered in step46 merge; kw80-99 = step46b types)/panik/প্যানিক[(v)] / panic![(v)]; name on stack
    call fdest_push_clear
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov 8(%rbp),%rax; add %rax,pos(%rip)
    movq $0,hint_kind(%rip); movq $1,loop_dirty(%rip)
    mov $33,%rdi; call acceptc
    mov $40,%rdi; call expectc
    mov $41,%rdi; call acceptc; test %rax,%rax; jz 1f
    lea s_pn_zero_rax(%rip),%rsi; call emits; jmp 2f
1:  call parse_expr; call check_i64_expr
    mov $41,%rdi; call expectc
2:  lea s_pn_panic_call(%rip),%rsi; call emits
    movq $1,expr_type(%rip); movq $0,expr_aux(%rip)
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    movq $0,expr_pending(%rip); movq $-1,last_bare_idx(%rip)
    call chk_invalidate; call clear_const
    leave; call fdest_pop_restore; add $16,%rsp; ret
do_catch: # kw101 catch_unwind/panik_dhoro/প্যানিক_ধরো(f); name on stack
    # f: fn() -> i64 closure/named fn/fn value (consumed).
    # Result<i64,i64>: Ok(value) / Err(panic value).
    call fdest_push_clear
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx
    mov 8(%rbp),%rax; add %rax,pos(%rip)
    movq $0,hint_kind(%rip); movq $1,loop_dirty(%rip)
    mov $40,%rdi; call expectc
    mov $41,%rdi; call bare_var_ahead; cmp $0,%rax; jge 1f
    call paren_bare_ahead
1:  mov %rax,-8(%rbp)
    call emit_xmm_spill
    call emit_preserve29
    call parse_expr
    cmpq $23,expr_type(%rip); jne die_type
    mov expr_aux(%rip),%rax; and $3,%rax; jnz die_type
    mov expr_aux(%rip),%rdi; call sig_ret; cmp $1,%rax; jne die_type
    mov $41,%rdi; call expectc
    mov -8(%rbp),%rdi; call move_or_copy
    incq labelctr(%rip); mov labelctr(%rip),%rbx
    lea s_pn_catch_call(%rip),%rsi; call emits
    mov %rbx,%rax; lea s_pn_Lcatch(%rip),%rsi; call emitlabel
    lea s_pn_rip_rdx_call(%rip),%rsi; call emits
    call emit_xmm_restore
    call emit_restore29
    lea s_pn_jmp(%rip),%rsi; call emits
    mov %rbx,%rax; lea s_pn_Lcatchdone(%rip),%rsi; call emitlabel
    lea s_nl(%rip),%rsi; call emits
    mov %rbx,%rax; lea s_pn_Lcatch(%rip),%rsi; call emitlabel
    lea s_pn_colon_nl(%rip),%rsi; call emits
    call emit_xmm_restore
    call emit_restore29
    mov %rbx,%rax; lea s_pn_Lcatchdone(%rip),%rsi; call emitlabel
    lea s_pn_colon_nl(%rip),%rsi; call emits
    mov $10,%rdi; mov $1,%rsi; xor %rdx,%rdx; mov $1,%rcx; xor %r8,%r8
    call intern_type; mov %rax,expr_aux(%rip)
    movq $10,expr_type(%rip)
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    movq $0,expr_pending(%rip); movq $-1,last_bare_idx(%rip)
    call chk_invalidate; call clear_const
    pop %rbx; leave; call fdest_pop_restore; add $16,%rsp; ret
do_builtin25: # rax kwid 59 type_words / 60 ref_addr / 61 cast; name on stack
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    mov %rax,-8(%rbp)
    mov fdest(%rip),%rax; mov %rax,-48(%rbp)
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    mov 8(%rbp),%rax; add %rax,pos(%rip)
    cmpq $60,-8(%rbp); je 60f
    cmpq $76,-8(%rbp); je 76f; cmpq $77,-8(%rbp); je 76f
    mov $58,%rdi; call expectc; mov $58,%rdi; call expectc
    mov $60,%rdi; call expectc; call parse_type
    mov %rax,-16(%rbp); mov parsed_aux(%rip),%rax; mov %rax,-24(%rbp)
    mov $62,%rdi; call expectc
    cmpq $59,-8(%rbp); jne 61f
    mov $40,%rdi; call expectc; mov $41,%rdi; call expectc
    mov -16(%rbp),%rax; mov -24(%rbp),%rdi; call type_size
    call emit_fold_mov
    movq $1,expr_type(%rip); movq $0,expr_aux(%rip)
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    mov -48(%rbp),%rax; mov %rax,fdest(%rip); movq $0,fdest_done(%rip)
    leave; add $16,%rsp; ret
61: cmpq $1,-16(%rbp); je 62f; cmpq $2,-16(%rbp); je 62f; cmpq $28,-16(%rbp); je 62f
    cmpq $36,-16(%rbp); je 62f; cmpq $37,-16(%rbp); je 62f
    cmpq $38,-16(%rbp); jb die_type; cmpq $48,-16(%rbp); ja die_type
62: movq $0,hint_kind(%rip)
    mov $40,%rdi; call expectc; call parse_expr
    mov expr_type(%rip),%rax; mov %rax,-40(%rbp)
    mov expr_aux(%rip),%rax; mov %rax,-56(%rbp)
    mov $41,%rdi; call expectc
    cmpq $36,-16(%rbp); je cast_ptr
    cmpq $37,-16(%rbp); je cast_ptr
    cmpq $36,-40(%rbp); je cast_ptr
    cmpq $37,-40(%rbp); je cast_ptr
    cmpq $1,-40(%rbp); je 63f; cmpq $2,-40(%rbp); je 63f; cmpq $28,-40(%rbp); je 63f
    cmpq $38,-40(%rbp); jb die_type; cmpq $48,-40(%rbp); ja die_type
63: # f32 source widens to f64 (except identity)
    cmpq $48,-40(%rbp); jne cast_no_widen
    cmpq $48,-16(%rbp); je 64f
    lea s46s_widen32(%rip),%rsi; call emits; movq $28,-40(%rbp)
cast_no_widen:
    cmpq $48,-16(%rbp); je cast_f32
    cmpq $28,-16(%rbp); je 65f
    cmpq $28,-40(%rbp); je 66f
    cmpq $2,-16(%rbp); jne cast_int_tgt
    lea s_cast_bool(%rip),%rsi; call emits; jmp 64f
cast_int_tgt:
    cmpq $1,-16(%rbp); je 64f
    mov -16(%rbp),%rdi; call s46_emit_trunc; jmp 64f
cast_f32:
    cmpq $28,-40(%rbp); jne cast_f32_int
    mov $48,%rdi; call s46_emit_trunc; jmp 64f
cast_f32_int:
    cmpq $44,-40(%rbp); je cast_f32_u64; cmpq $45,-40(%rbp); jne cast_f32_cv
cast_f32_u64:
    lea s46s_u64_f64(%rip),%rsi; call emits
    mov $48,%rdi; call s46_emit_trunc; jmp 64f
cast_f32_cv:
    lea s46s_cvtsi2ss(%rip),%rsi; call emits; jmp 64f
65: cmpq $44,-40(%rbp); je cast_u64_f64
    cmpq $45,-40(%rbp); jne cast_f64_go
cast_u64_f64:
    lea s46s_u64_f64(%rip),%rsi; call emits
    cmpq $0,-48(%rbp); je 64f
    mov -48(%rbp),%rax; mov %rax,fdest(%rip)
    call emit_fdest_from_rax; jmp 64f
cast_f64_go:
    cmpq $0,-48(%rbp); je 651f
    mov -48(%rbp),%rax; mov %rax,fdest(%rip)
    cmpq $28,-40(%rbp); je 652f
    lea s_cvtsi2sd(%rip),%rsi; call emits
    call fdest_reg; call emit_xmm_reg; lea s_nl(%rip),%rsi; call emits
    movq $1,fdest_done(%rip); jmp 64f
652: call emit_fdest_from_rax; jmp 64f
651: cmpq $28,-40(%rbp); je 64f
    lea s_cast_to_f64(%rip),%rsi; call emits; jmp 64f
66: cmpq $2,-16(%rbp); je 67f
    cmpq $44,-16(%rbp); je cast_f64_u64
    cmpq $45,-16(%rbp); jne cast_f64_i64
cast_f64_u64:
    lea s46s_f64_u64(%rip),%rsi; call emits; jmp 64f
cast_f64_i64:
    lea s_cast_f64_i64(%rip),%rsi; call emits
    cmpq $1,-16(%rbp); je 64f
    mov -16(%rbp),%rdi; call s46_emit_trunc; jmp 64f
67: lea s_cast_f64_bool(%rip),%rsi; call emits; jmp 64f
cast_ptr: # ptr-involved cast: unsafe, identity codegen
    cmpq $0,unsafe_depth(%rip); je die_unsafe
    movq $0,-64(%rbp)
    cmpq $36,-16(%rbp); je cast_tptr
    cmpq $37,-16(%rbp); jne cast_ti64
cast_tptr:
    cmpq $1,-40(%rbp); je cast_ok
    cmpq $45,-40(%rbp); je cast_ok
    cmpq $36,-40(%rbp); je cast_ok
    cmpq $37,-40(%rbp); je cast_ok
    mov -24(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    push %rax; push %rdx
    cmpq $36,-16(%rbp); je cast_t36
    cmpq $5,-40(%rbp); jne cast_t37_bool
    cmpq $1,8(%rsp); je cast_ok_pop
cast_t37_bool:
    cmpq $27,-40(%rbp); jne cast_t37_f64
    cmpq $2,8(%rsp); je cast_ok_pop
cast_t37_f64:
    cmpq $30,-40(%rbp); jne cast_t37_struct
    cmpq $28,8(%rsp); je cast_ok_pop
cast_t37_struct:
    cmpq $12,-40(%rbp); jne cast_t37_enum
    cmpq $6,8(%rsp); jne cast_bad_pop
    mov -56(%rbp),%rax; cmp (%rsp),%rax; je cast_ok_pop; jmp cast_bad_pop
cast_t37_enum:
    cmpq $32,-40(%rbp); jne cast_bad_pop
    cmpq $7,8(%rsp); jne cast_bad_pop
    mov -56(%rbp),%rax; cmp (%rsp),%rax; je cast_ok_pop; jmp cast_bad_pop
cast_t36:
    cmpq $4,-40(%rbp); je cast_t36_i64
    cmpq $5,-40(%rbp); jne cast_t36_bool
cast_t36_i64:
    cmpq $1,8(%rsp); je cast_ok_pop; jmp cast_bad_pop
cast_t36_bool:
    cmpq $26,-40(%rbp); je cast_t36_bool2
    cmpq $27,-40(%rbp); jne cast_t36_f64
cast_t36_bool2:
    cmpq $2,8(%rsp); je cast_ok_pop; jmp cast_bad_pop
cast_t36_f64:
    cmpq $29,-40(%rbp); je cast_t36_f642
    cmpq $30,-40(%rbp); jne cast_t36_struct
cast_t36_f642:
    cmpq $28,8(%rsp); je cast_ok_pop; jmp cast_bad_pop
cast_t36_struct:
    cmpq $11,-40(%rbp); je cast_t36_struct2
    cmpq $12,-40(%rbp); jne cast_t36_enum
cast_t36_struct2:
    cmpq $6,8(%rsp); jne cast_bad_pop
    mov -56(%rbp),%rax; cmp (%rsp),%rax; je cast_ok_pop; jmp cast_bad_pop
cast_t36_enum:
    cmpq $31,-40(%rbp); je cast_t36_enum2
    cmpq $32,-40(%rbp); jne cast_bad_pop
cast_t36_enum2:
    cmpq $7,8(%rsp); jne cast_bad_pop
    mov -56(%rbp),%rax; cmp (%rsp),%rax; je cast_ok_pop
cast_bad_pop:
    add $16,%rsp; jmp die_type
cast_ok_pop:
    add $16,%rsp
cast_ok:
    movq $1,-64(%rbp); jmp cast_done
cast_ti64:
    cmpq $1,-16(%rbp); je cast_ti64_go
    cmpq $45,-16(%rbp); jne die_type
cast_ti64_go:
    cmpq $36,-40(%rbp); je cast_done
    cmpq $37,-40(%rbp); jne die_type
cast_done:
    mov -16(%rbp),%rax; mov %rax,expr_type(%rip)
    movq $0,expr_aux(%rip)
    cmpq $36,-16(%rbp); je cast_aux
    cmpq $37,-16(%rbp); jne cast_clear
cast_aux:
    mov -24(%rbp),%rax; mov %rax,expr_aux(%rip)
cast_clear:
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    call clear_expr_targ; call clear_const
    mov -48(%rbp),%rax; mov %rax,fdest(%rip); movq $0,fdest_done(%rip)
    leave; add $16,%rsp; ret
64: mov -16(%rbp),%rax; mov %rax,expr_type(%rip); movq $0,expr_aux(%rip)
    cmpq $28,-16(%rbp); je 641f
    mov -48(%rbp),%rax; mov %rax,fdest(%rip); movq $0,fdest_done(%rip)
641: call clear_const; leave; add $16,%rsp; ret
76: movq $0,hint_kind(%rip)
    mov $40,%rdi; call expectc; call parse_expr
    cmpq $76,-8(%rbp); je 761f
    cmpq $1,expr_type(%rip); jne die_type
    mov $41,%rdi; call expectc
    movq $28,expr_type(%rip); movq $0,expr_aux(%rip)
    mov -48(%rbp),%rax; mov %rax,fdest(%rip); movq $0,fdest_done(%rip)
    call emit_fdest_from_rax
    call clear_const; leave; add $16,%rsp; ret
761: cmpq $28,expr_type(%rip); jne die_type
    mov $41,%rdi; call expectc
    movq $1,expr_type(%rip); movq $0,expr_aux(%rip)
    mov -48(%rbp),%rax; mov %rax,fdest(%rip); movq $0,fdest_done(%rip)
    call clear_const; leave; add $16,%rsp; ret
60: cmpq $0,unsafe_depth(%rip); je die_unsafe
    movq $0,hint_kind(%rip)
    mov $40,%rdi; call expectc; call parse_expr
    cmpq $4,expr_type(%rip); je 65f; cmpq $5,expr_type(%rip); je 65f
    cmpq $11,expr_type(%rip); je 65f; cmpq $12,expr_type(%rip); je 65f
    cmpq $21,expr_type(%rip); je 65f; cmpq $22,expr_type(%rip); je 65f
    cmpq $26,expr_type(%rip); je 65f; cmpq $27,expr_type(%rip); je 65f
    cmpq $29,expr_type(%rip); je 65f; cmpq $30,expr_type(%rip); jne die_type
65: mov $41,%rdi; call expectc
    movq $1,expr_type(%rip); movq $0,expr_aux(%rip); call clear_const
    mov -48(%rbp),%rax; mov %rax,fdest(%rip); movq $0,fdest_done(%rip)
    leave; add $16,%rsp; ret
parse_turbofish_types: # pos at '::<' -> exp_*, gen_explicit=1, pos after '>'
    addq $3,pos(%rip); movq $0,exp_n(%rip)
1:  cmpq $2,exp_n(%rip); jae die
    mov cg_turbo_cmask(%rip),%rax; mov exp_n(%rip),%rcx; shr %cl,%rax; test $1,%rax; jz 11f
    call cg_const_arg; mov exp_n(%rip),%rcx
    lea exp_kind(%rip),%rdx; movq $50,(%rdx,%rcx,8)
    lea exp_aux(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    incq exp_n(%rip); mov $44,%rdi; call acceptc; test %rax,%rax; jnz 1b
    mov $62,%rdi; call expectc; movq $1,gen_explicit(%rip); ret
11:
    call parse_type; cmp $1,%rax; je 2f; cmp $2,%rax; je 2f
    cmp $8,%rax; je 2f; cmp $28,%rax; je 2f
    cmp $6,%rax; je 2f; cmp $7,%rax; je 2f; cmp $33,%rax; je 2f
    cmp $36,%rax; je 2f; cmp $37,%rax; je 2f
    push %rax; call is_ref_type; test %rax,%rax; pop %rax; jz die_type
2:  mov exp_n(%rip),%rcx
    lea exp_kind(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea exp_aux(%rip),%rdx; mov parsed_aux(%rip),%rax; mov %rax,(%rdx,%rcx,8)
    incq exp_n(%rip)
    mov $44,%rdi; call acceptc; test %rax,%rax; jnz 1b
    mov $62,%rdi; call expectc
    movq $1,gen_explicit(%rip); ret
do_generic_explicit: # name on stack, pos at '::<'
    mov 8(%rsp),%rax; mov (%rsp),%rdx; call find_fn; cmp $0,%rax; jl 1f
    imul $384,%rax; lea fns(%rip),%rcx; add %rcx,%rax; mov 376(%rax),%rax
    mov %rax,cg_turbo_cmask(%rip); jmp 2f
1:  movq $0,cg_turbo_cmask(%rip)
2:
    movq $0,exp_offset(%rip)
    call parse_turbofish_types
    mov $40,%rdi; call expectc; jmp do_call
do_call: # name on stack ptr,len ; '(' consumed. Frame locals:
    movq $1,loop_dirty(%rip)
    mov 8(%rsp),%rax; mov (%rsp),%rdx; call findvaridx
    cmp $0,%rax; jl dc_fn
    call varentry; cmpq $23,24(%rax); je do_closure_call
dc_fn:
    mov 8(%rsp),%rax; mov (%rsp),%rdx; call find_fn; cmp $0,%rax; jl 1f
    lea fn_async_arr(%rip),%rcx; cmpq $0,(%rcx,%rax,8); jne do_async_call
    imul $384,%rax; lea fns(%rip),%rcx; add %rcx,%rax
    cmpq $0,280(%rax); je 90f
    cmpq $8,inline_active(%rip); jae die_type
    cmpq $0,272(%rax); je 91f; cmpq $0,unsafe_depth(%rip); je die_unsafe
91: mov inline_budget(%rip),%rcx; add 200(%rax),%rcx
    cmp $65536,%rcx; ja die_type; mov %rcx,inline_budget(%rip)
    jmp do_inline_call
90: cmpq $0,gen_explicit(%rip); jne die_type
    cmpq $5,inline_active(%rip); jae 1f
    cmpq $0,208(%rax); je 1f
    cmpq $0,272(%rax); je 95f; cmpq $0,unsafe_depth(%rip); je die_unsafe
95: # depth 3-5 only for small self-recursive fns (fib); depth<=2 general
    cmpq $2,inline_active(%rip); jb 95f
    cmpq $0,264(%rax); je 1f
    cmpq $80,200(%rax); ja 1f
95: # per-function inline expansion budget bounds asm/self-compile blowup
    mov inline_budget(%rip),%rcx; add 200(%rax),%rcx
    cmp $8192,%rcx; ja 1f
    mov %rcx,inline_budget(%rip)
    jmp do_inline_call
1:  call fdest_push_clear
    push %rbp; mov %rsp,%rbp; sub $224,%rsp; push %rbx
    mov 16(%rbp),%rax; mov 8(%rbp),%rdx; call find_fn
    cmp $0,%rax; jl die_unknown
    imul $384,%rax; lea fns(%rip),%rcx; add %rcx,%rax; mov %rax,-8(%rbp)
    cmpq $0,272(%rax); je 97f; cmpq $0,unsafe_depth(%rip); je die_unsafe
97: cmpq $0,280(%rax); jne die_type
    mov 320(%rax),%rax; mov %rax,-40(%rbp); movq $0,-32(%rbp)
    cmpq $0,-40(%rbp); je 971f
    mov -40(%rbp),%rdi; call alloc_temp; mov %rax,-32(%rbp)
971: mov callborrow_count(%rip),%rax; mov %rax,-16(%rbp)
    mov borrow_mode(%rip),%rax; mov %rax,-24(%rbp); movq $1,borrow_mode(%rip)
    mov pin_count(%rip),%rax; mov %rax,-64(%rbp)
    xor %rcx,%rcx
972: cmp $6,%rcx; jae 973f
    lea -112(%rbp),%rax; movq $-1,(%rax,%rcx,8)
    lea -160(%rbp),%rax; movq $-1,(%rax,%rcx,8)
    inc %rcx; jmp 972b
973:
    # r10/r11 var regs are caller-saved: preserve across the call
    cmpq $4,regcount(%rip); jbe 90f
    lea s_push_r10(%rip),%rsi; call emits
    cmpq $5,regcount(%rip); jbe 91f
    lea s_push_r11(%rip),%rsi; call emits; jmp 90f
91: lea s_sub8_rsp(%rip),%rsi; call emits
90: xor %rbx,%rbx; movq $0,-48(%rbp) # -48 = arg words before current arg
1:  mov $41,%rdi; call acceptc; test %rax,%rax; jnz 3f
    mov -8(%rbp),%rax; cmp 24(%rax),%rbx; jae die_type
    # simple arg only for i64 params (direct to its arg-word register)
    mov -8(%rbp),%rax; cmpq $1,32(%rax,%rbx,8); jne 11f
    mov -48(%rbp),%rdi; call try_simple_arg; test %rax,%rax; jz 11f
    inc %rbx; mov $41,%rdi; call expectc; jmp 3f
11: mov -8(%rbp),%rax; mov 32(%rax,%rbx,8),%rcx; mov %rcx,hint_kind(%rip)
    mov 88(%rax,%rbx,8),%rcx; mov %rcx,hint_aux(%rip)
    movq $-1,expr_target(%rip); call clear_expr_targ
    push %rbx; mov $44,%rdi; call bare_var_ahead; pop %rbx
    cmp $0,%rax; jge dc_bare
    push %rbx; mov $41,%rdi; call bare_var_ahead; pop %rbx
    cmp $0,%rax; jge dc_bare
    push %rbx; call paren_bare_ahead; pop %rbx
dc_bare:
    mov %rax,-56(%rbp)
    lea -112(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    push %rbx; call parse_expr; pop %rbx
    lea arg_targets(%rip),%rcx; mov expr_target(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    lea -160(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    mov -56(%rbp),%rdi; call pin_push
    mov -8(%rbp),%rax; mov 32(%rax,%rbx,8),%rdi; mov 88(%rax,%rbx,8),%rsi; call check_expr_typed
    mov -8(%rbp),%rax; cmpq $23,32(%rax,%rbx,8); jb dc_nomove
    cmpq $25,32(%rax,%rbx,8); ja dc_nomove
    cmpq $0,-56(%rbp); jl dc_nomove
    mov -56(%rbp),%rdi; push %rbx; call move_or_copy; pop %rbx
dc_nomove:
    push %rbx; call peekc; pop %rbx; cmp $41,%rax; je 2f
    # non-last arg: push ptr, then len for &str (popped len-first into
    # the higher arg reg, then ptr into the lower: see pop loop)
    lea s_push(%rip),%rsi; call emits
    mov -8(%rbp),%rax; cmpq $8,32(%rax,%rbx,8); je 121f
    cmpq $21,32(%rax,%rbx,8); je 121f; cmpq $22,32(%rax,%rbx,8); je 121f
    cmpq $23,32(%rax,%rbx,8); je 121f; cmpq $24,32(%rax,%rbx,8); je 121f
    cmpq $25,32(%rax,%rbx,8); jne 12f
121: lea s_push_rdx(%rip),%rsi; call emits; incq -48(%rbp)
12: incq -48(%rbp); inc %rbx
    mov $44,%rdi; call acceptc; jmp 1b
2:  # last arg straight into its arg reg(s); len first, ptr dest may be %rdx
    mov -8(%rbp),%rax; cmpq $8,32(%rax,%rbx,8); je 211f
    cmpq $21,32(%rax,%rbx,8); je 211f; cmpq $22,32(%rax,%rbx,8); je 211f
    cmpq $23,32(%rax,%rbx,8); je 211f; cmpq $24,32(%rax,%rbx,8); je 211f
    cmpq $25,32(%rax,%rbx,8); jne 21f
211: lea s_mov_rdx(%rip),%rsi; call emits
    mov -48(%rbp),%rcx; inc %rcx; lea argregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi; call emits
    lea s_nl(%rip),%rsi; call emits
21: lea s_movstore2(%rip),%rsi; call emits
    mov -48(%rbp),%rcx; lea argregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi; call emits
    lea s_nl(%rip),%rsi; call emits; inc %rbx
    mov $41,%rdi; call expectc
3:  mov -64(%rbp),%rax; mov %rax,pin_count(%rip)
    mov -8(%rbp),%rax; cmp 24(%rax),%rbx; jne die_type
    mov -48(%rbp),%rcx
4:  test %rcx,%rcx; jle 5f; dec %rcx; push %rcx; push %rbx
    lea s_pop(%rip),%rsi; call emits
    pop %rbx; pop %rcx; push %rcx; push %rbx
    lea argregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi; call emits; lea s_nl(%rip),%rsi; call emits
    pop %rbx; pop %rcx; jmp 4b
5:  cmpq $0,-40(%rbp); je 51f
    lea s_lea_minus(%rip),%rsi; call emits
    mov -32(%rbp),%rax; add -40(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_rbp_r10(%rip),%rsi; call emits
51: call emit_xmm_spill; lea s_call(%rip),%rsi; call emits
    mov 16(%rbp),%rax; mov 8(%rbp),%rdx; call emitfnlabel; lea s_nl(%rip),%rsi; call emits
    call emit_xmm_restore
    cmpq $4,regcount(%rip); jbe 92f
    cmpq $5,regcount(%rip); jbe 93f
    lea s_pop_r11(%rip),%rsi; call emits; jmp 94f
93: lea s_add8_rsp(%rip),%rsi; call emits
94: lea s_pop_r10(%rip),%rsi; call emits
92:
    # release temporary borrows created for this call's args
    mov -16(%rbp),%rcx
6:  cmp callborrow_count(%rip),%rcx; jae 7f
    lea callborrows(%rip),%rax; mov (%rax,%rcx,8),%rax; push %rcx; call varentry
    pop %rcx; lea callborrow_mut(%rip),%rdx; cmpq $0,(%rdx,%rcx,8); je 61f
    cmpq $0,56(%rax); jle 98f; decq 56(%rax)
98:
    push %rcx; lea callborrows(%rip),%rax; mov (%rax,%rcx,8),%rax
    push %rax; call rng_mark; pop %rax; call rng_kill_var
    lea elem_flags(%rip),%rcx; movq $0,(%rcx,%rax,8); pop %rcx; jmp 62f
61: decq 48(%rax)
62: inc %rcx; jmp 6b
7:  call chk_invalidate
    mov -16(%rbp),%rax; mov %rax,callborrow_count(%rip)
    mov -24(%rbp),%rax; mov %rax,borrow_mode(%rip)
    push %rdx
    mov -8(%rbp),%rax; mov 16(%rax),%rcx; mov 80(%rax),%rdx
    mov %rdx,expr_aux(%rip)
    movq $0,expr_origin(%rip); movq $0,expr_pending(%rip); movq $-1,expr_target(%rip)
    call clear_expr_targ
    mov -8(%rbp),%rax; mov 328(%rax),%rax; cmp $0,%rax; jl 71f
    mov %rax,-56(%rbp)
    # &mut return from bare &mut holder arg: transfer (holder moved)
    mov -8(%rbp),%rax; mov 16(%rax),%rax; call is_mut_ref_type
    test %rax,%rax; jz dc_ret_pending
    lea -112(%rbp),%rcx; mov -56(%rbp),%rax; mov (%rcx,%rax,8),%rax
    cmp $0,%rax; jl dc_ret_pending
    mov %rax,-48(%rbp)
    call varentry; mov 24(%rax),%rax; call is_mut_ref_type
    test %rax,%rax; jz dc_ret_pending
    mov -48(%rbp),%rdi; call copy_var_targets_expr
    mov -48(%rbp),%rcx; lea moved_flags(%rip),%rax; movq $1,(%rax,%rcx,8)
    mov -48(%rbp),%rdi; call clear_var_targets
    movq $2,expr_origin(%rip); movq $0,expr_pending(%rip)
    jmp 71f
dc_ret_pending:
    lea -160(%rbp),%rcx; mov -56(%rbp),%rax; mov (%rcx,%rax,8),%rdi
    call set_expr_targ_single
    movq $2,expr_origin(%rip); movq $1,expr_pending(%rip)
71: mov -8(%rbp),%rax; mov 16(%rax),%rcx
    call clear_const; mov %rcx,expr_type(%rip); pop %rdx
    pop %rbx; leave; call fdest_pop_restore; add $16,%rsp; ret
# step23: Sync struct names (Atomic/Mutex/Channel trilingual)
sync_name: # rax ptr rdx len -> rax 1/0
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rax,-8(%rbp); mov %rdx,-16(%rbp); xor %rbx,%rbx
1:  cmp $9,%rbx; jae 9f
    lea sync_tab(%rip),%rax; mov (%rax,%rbx,8),%rdi
    xor %rcx,%rcx
2:  cmpb $0,(%rdi,%rcx); je 3f; inc %rcx; jmp 2b
3:  cmp -16(%rbp),%rcx; jne 8f
    mov -8(%rbp),%rsi; xor %rcx,%rcx
4:  cmp -16(%rbp),%rcx; jae 7f
    mov (%rsi,%rcx),%al; cmp %al,(%rdi,%rcx); jne 8f; inc %rcx; jmp 4b
7:  mov $1,%rax; jmp 10f
8:  inc %rbx; jmp 1b
9:  xor %eax,%eax
10: pop %rbx; leave; ret
# thread_spawn(worker, arg): safe form, Send/Sync checked (step23).
# Worker: safe fn(i64|bool|&SyncStruct) -> i64, defined before use.
# Emits call to std thread_spawn_raw(fn_addr, arg) -> ctl i64.
do_spawn: # name ptr/len on stack
    call fdest_push_clear
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx
    mov 16(%rbp),%rax; mov 8(%rbp),%rdx; add %rdx,pos(%rip)
    mov $40,%rdi; call expectc
    call peekident; test %rdx,%rdx; jz die_thread
    mov %rax,-8(%rbp); mov %rdx,-16(%rbp); add %rdx,pos(%rip)
    call find_fn; cmp $0,%rax; jl die_thread
    imul $384,%rax; lea fns(%rip),%rcx; add %rcx,%rax; mov %rax,-24(%rbp)
    cmpq $1,24(%rax); jne die_thread
    cmpq $1,16(%rax); jne die_thread
    cmpq $0,272(%rax); jne die_thread
    cmpq $0,280(%rax); jne die_thread
    mov 32(%rax),%rcx; mov %rcx,-32(%rbp)
    mov 88(%rax),%rcx; mov %rcx,-40(%rbp)
    cmpq $1,-32(%rbp); je 1f; cmpq $2,-32(%rbp); je 1f
    cmpq $28,-32(%rbp); je 1f
    cmpq $4,-32(%rbp); je 1f; cmpq $26,-32(%rbp); je 1f
    cmpq $29,-32(%rbp); je 1f
    cmpq $5,-32(%rbp); je die_sendsync; cmpq $12,-32(%rbp); je die_sendsync
    cmpq $27,-32(%rbp); je die_sendsync; cmpq $30,-32(%rbp); je die_sendsync
    cmpq $32,-32(%rbp); je die_sendsync
    cmpq $36,-32(%rbp); je die_sendsync; cmpq $37,-32(%rbp); je die_sendsync
    cmpq $11,-32(%rbp); je 11f
    cmpq $31,-32(%rbp); jne die_thread
    mov $7,%rdi; mov -40(%rbp),%rsi; mov $2,%rdx; xor %rcx,%rcx
    call s46_type_auto; test %rax,%rax; jz die_sendsync; jmp 1f
11: mov $6,%rdi; mov -40(%rbp),%rsi; mov $2,%rdx; xor %rcx,%rcx
    call s46_type_auto; test %rax,%rax; jz die_sendsync
1:  mov $44,%rdi; call expectc
    call parse_expr
    mov expr_type(%rip),%rax; cmp -32(%rbp),%rax; jne die_thread
    cmpq $11,-32(%rbp); je 12f
    cmpq $31,-32(%rbp); jne 2f
12: mov expr_aux(%rip),%rax; cmp -40(%rbp),%rax; jne die_thread
2:  mov $41,%rdi; call expectc
    lea s_raw_spawn(%rip),%rax; mov $16,%rdx; call find_fn; cmp $0,%rax; jl die_thread
    imul $384,%rax; lea fns(%rip),%rcx; add %rcx,%rax; mov %rax,-48(%rbp)
    cmpq $4,regcount(%rip); jbe 3f
    lea s_push_r10(%rip),%rsi; call emits
3:  cmpq $5,regcount(%rip); jbe 4f
    lea s_push_r11(%rip),%rsi; call emits
4:  lea s_push(%rip),%rsi; call emits
    lea s_lea_str(%rip),%rsi; call emits
    mov -8(%rbp),%rax; mov -16(%rbp),%rdx; call emitfnlabel
    lea s_rip_rdi(%rip),%rsi; call emits
    lea s_pop_rsi(%rip),%rsi; call emits
    call emit_xmm_spill; lea s_call(%rip),%rsi; call emits
    mov -48(%rbp),%rax; mov (%rax),%rax; mov -48(%rbp),%rcx; mov 8(%rcx),%rdx; call emitfnlabel
    lea s_nl(%rip),%rsi; call emits; call emit_xmm_restore
    cmpq $5,regcount(%rip); jbe 5f
    lea s_pop_r11(%rip),%rsi; call emits
5:  cmpq $4,regcount(%rip); jbe 6f
    lea s_pop_r10(%rip),%rsi; call emits
6:  call rng_kill_all; call chk_invalidate; call clear_const
    movq $1,expr_type(%rip); movq $0,expr_aux(%rip)
    pop %rbx; leave; call fdest_pop_restore; add $16,%rsp; ret
# builtins (unsafe primitives, trilingual): syscall(n,a,b,c) load8/store8
# load64/store64 (qword index) arg(i) argc() str_ptr(&str)
emit_memcpy_const: # rax=k 0..16, rcx=len rsi=src rdi=dst; byte copy
    push %rbx; push %r12; mov %rax,%r12; xor %rbx,%rbx
    lea s_mov_rcx_rax(%rip),%rsi; call emits
1:  cmp %r12,%rbx; jae 9f
    lea s_movb_pre(%rip),%rsi; call emits; mov %rbx,%rax; call emitnum
    lea s_movb_mid(%rip),%rsi; call emits; mov %rbx,%rax; call emitnum
    lea s_movb_post(%rip),%rsi; call emits; inc %rbx; jmp 1b
9:  pop %r12; pop %rbx; ret
do_builtin: # rax kw id 24..31, name ptr/len on stack
    cmpq $0,unsafe_depth(%rip); je die_unsafe
    push %rax; call fdest_push_clear; pop %rax
    movq $1,loop_dirty(%rip)
    push %rbp; mov %rsp,%rbp; sub $112,%rsp; mov %rbx,-80(%rbp)
    mov %rax,-8(%rbp); movq $0,-104(%rbp)
    mov 16(%rbp),%rax; mov 8(%rbp),%rdx; add %rdx,pos(%rip)
    mov $40,%rdi; call expectc
    cmpq $24,-8(%rbp); jne 20f; cmpq $5,regcount(%rip); jbe 20f
    lea s_push_r11(%rip),%rsi; call emits
20: cmpq $51,-8(%rbp); je bi_fnaddr
    cmpq $53,-8(%rbp); je bi_pause
    cmpq $54,-8(%rbp); je bi_fence
    cmpq $45,-8(%rbp); je bi_preserve
    cmpq $52,-8(%rbp); je bi_preserve
    cmpq $56,-8(%rbp); jne 201f
bi_preserve:
    cmpq $4,regcount(%rip); jbe 202f
    lea s_push_r10(%rip),%rsi; call emits
202: cmpq $5,regcount(%rip); jbe 201f
    lea s_push_r11(%rip),%rsi; call emits
201: cmpq $39,-8(%rbp); je bi_trap
    cmpq $30,-8(%rbp); je bi_argc
    cmpq $31,-8(%rbp); je bi_strptr
    cmpq $29,-8(%rbp); je bi_arg
    # arg count: syscall 4, load 2, store 3
    movq $2,-16(%rbp)
    cmpq $24,-8(%rbp); jne 1f; movq $4,-16(%rbp); jmp 2f
1:  cmpq $45,-8(%rbp); jne 12f; movq $7,-16(%rbp); jmp 2f
12: cmpq $49,-8(%rbp); jne 13f; movq $4,-16(%rbp); jmp 2f
13: cmpq $55,-8(%rbp); jne 14f; movq $1,-16(%rbp); jmp 2f
14: cmpq $47,-8(%rbp); je 11f; cmpq $48,-8(%rbp); je 11f
    cmpq $50,-8(%rbp); je 11f; cmpq $56,-8(%rbp); je 11f
    cmpq $46,-8(%rbp); je bi_direct; cmpq $52,-8(%rbp); je 2f
15: cmpq $38,-8(%rbp); je 11f
    cmpq $26,-8(%rbp); je 11f; cmpq $28,-8(%rbp); jne bi_direct
11: movq $3,-16(%rbp)
    cmpq $47,-8(%rbp); je bi_direct
    cmpq $48,-8(%rbp); je bi_direct
    cmpq $50,-8(%rbp); je bi_direct
    cmpq $45,-8(%rbp); jae 2f
bi_direct:
    # direct simple args: var/field/const -> target regs, no push/pop
    mov pos(%rip),%rax; mov %rax,-24(%rbp); xor %rbx,%rbx
bi_scan: cmp -16(%rbp),%rbx; jb bi_arg1
    call peekc; cmp $41,%rax; jne bi_fail; jmp bi_emit
bi_arg1:
    call skip; movq $0,bi_cast_close(%rip)
    call peekident; test %rdx,%rdx; jz bi_arg2
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    cmp $61,%rax; jne bi_arg2
    add %rdx,pos(%rip); call skip; call peekc; cmp $58,%rax; jne bi_fail
    incq pos(%rip); call peekc; cmp $58,%rax; jne bi_fail
    incq pos(%rip); call peekc; cmp $60,%rax; jne bi_fail
    incq pos(%rip); call skip; call peekident; test %rdx,%rdx; jz bi_fail
    add %rdx,pos(%rip); call skip; call peekc; cmp $62,%rax; jne bi_fail
    incq pos(%rip); call skip; call peekc; cmp $40,%rax; jne bi_fail
    incq pos(%rip); movq $1,bi_cast_close(%rip)
bi_arg2:
    call skip; call peekc
    cmp $48,%rax; jb bi_sv; cmp $57,%rax; ja bi_sv
    call scan_number; test %rdx,%rdx; jz bi_fail
    lea -72(%rbp),%rcx; movq $2,(%rcx,%rbx,8)
    lea -48(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    cmp $2,%rbx; jne bi_sep
    mov %rax,-88(%rbp); mov %rax,-96(%rbp); movq $3,-104(%rbp); jmp bi_sep
bi_sv: mov $1,%rdi; xor %rsi,%rsi; push %rbx; call rhs_var; pop %rbx
    test %rax,%rax; jz bi_fail
    lea -72(%rbp),%rcx; movq $1,(%rcx,%rbx,8)
    lea -48(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    cmp $2,%rbx; jne bi_sep
    cmpq $0,rhs_idx(%rip); jl bi_sep
    mov rhs_idx(%rip),%rcx
    lea rng_lo(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,-88(%rbp)
    lea rng_hi(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,-96(%rbp)
    lea rng_flags(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,-104(%rbp)
bi_sep:
    cmpq $0,bi_cast_close(%rip); je bi_sep2
    call skip; call peekc; cmp $41,%rax; jne bi_fail
    incq pos(%rip); movq $0,bi_cast_close(%rip)
bi_sep2: inc %rbx; cmp -16(%rbp),%rbx; jae bi_scan
    push %rbx; mov $44,%rdi; call acceptc; pop %rbx
    test %rax,%rax; jz bi_fail; jmp bi_scan
bi_fail: mov -24(%rbp),%rax; mov %rax,pos(%rip); jmp 2f
bi_emit: mov $41,%rdi; call expectc; xor %rbx,%rbx
bi_el: cmp -16(%rbp),%rbx; jae bi_tail
    cmp $1,%rbx; jne bi_el2
    lea -72(%rbp),%rcx; cmpq $2,(%rcx,%rbx,8); jne bi_el2
    cmpq $28,-8(%rbp); jbe bi_elskip
    cmpq $46,-8(%rbp); jb bi_el2
    cmpq $50,-8(%rbp); ja bi_el2
bi_elskip: inc %rbx; jmp bi_el
bi_el2:
    lea -72(%rbp),%rcx; cmpq $2,(%rcx,%rbx,8); je bi_ec
    lea s_mov(%rip),%rsi; call emits
    lea -48(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; call emit_var_operand
    lea s_comma(%rip),%rsi; call emits; jmp bi_er
bi_ec: lea -48(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    mov %rax,%rcx; cltq; cmp %rcx,%rax; je bi_ec2
    lea s_movabs_pre(%rip),%rsi; call emits
    lea -48(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; call emit_snum
    lea s_comma(%rip),%rsi; call emits; jmp bi_er
bi_ec2: lea s_movimm(%rip),%rsi; call emits
    lea -48(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; call emit_snum
    lea s_comma(%rip),%rsi; call emits
bi_er: cmpq $38,-8(%rbp); je bi_em
    lea bi_regs(%rip),%rsi; mov (%rsi,%rbx,8),%rsi; call emits; jmp bi_en
bi_em: lea bi_mregs(%rip),%rsi; mov (%rsi,%rbx,8),%rsi; call emits
bi_en: lea s_nl(%rip),%rsi; call emits; inc %rbx; jmp bi_el
bi_tail:
    lea -72(%rbp),%rcx; cmpq $2,8(%rcx); jne bi_tail_idx
    cmpq $28,-8(%rbp); jbe bi_td_ok
    cmpq $46,-8(%rbp); jb bi_tail_idx
    cmpq $50,-8(%rbp); ja bi_tail_idx
bi_td_ok:
    cmpq $46,-8(%rbp); je bi_td_load64
    cmpq $47,-8(%rbp); je bi_td_xchg; cmpq $50,-8(%rbp); je bi_td_xchg
    cmpq $48,-8(%rbp); je bi_td_xadd
    cmpq $25,-8(%rbp); je bi_td_load8
    cmpq $26,-8(%rbp); je bi_td_store8
    cmpq $27,-8(%rbp); je bi_td_load64
    lea s_bi_store64p(%rip),%rsi; call emits; jmp bi_td_disp64r
bi_td_load64: lea s_bi_load64p(%rip),%rsi; call emits
    lea -48(%rbp),%rcx; mov 8(%rcx),%rax; shl $3,%rax; call emit_snum
    lea s_bi_disp64s(%rip),%rsi; call emits; jmp 9f
bi_td_xchg: lea s_bi_xchgp(%rip),%rsi; call emits; jmp bi_td_disp64r
bi_td_xadd:
    cmpq $0,expr_unused(%rip); je bi_td_xadd2
    cmpq $3,-104(%rbp); jne bi_td_xadd2
    mov -88(%rbp),%rax; cmp -96(%rbp),%rax; jne bi_td_xadd2
    movq $0,expr_unused(%rip)
    lea s_bi_addp(%rip),%rsi; call emits
    mov -88(%rbp),%rax; call emit_snum
    lea s_comma(%rip),%rsi; call emits
    lea -48(%rbp),%rcx; mov 8(%rcx),%rax; shl $3,%rax; call emit_snum
    lea s_bi_disp8s(%rip),%rsi; call emits; jmp 9f
bi_td_xadd2: lea s_bi_xaddp(%rip),%rsi; call emits; jmp bi_td_disp64r
bi_td_load8: lea s_bi_load8p(%rip),%rsi; call emits
    lea -48(%rbp),%rcx; mov 8(%rcx),%rax; call emit_snum
    lea s_bi_disp64s(%rip),%rsi; call emits; jmp 9f
bi_td_store8: lea s_bi_store8p(%rip),%rsi; call emits
    lea -48(%rbp),%rcx; mov 8(%rcx),%rax; call emit_snum
    lea s_bi_disp8sr(%rip),%rsi; call emits; jmp 9f
bi_td_disp64r:
    lea -48(%rbp),%rcx; mov 8(%rcx),%rax; shl $3,%rax; call emit_snum
    lea s_bi_disp8sr(%rip),%rsi; call emits; jmp 9f
bi_tail_idx:
    cmpq $46,-8(%rbp); jne 41f; lea s_bi_load64d(%rip),%rsi; call emits; jmp 9f
41: cmpq $47,-8(%rbp); je 42f; cmpq $50,-8(%rbp); jne 43f
42: lea s_bi_xchgd(%rip),%rsi; call emits; jmp 9f
43: cmpq $48,-8(%rbp); jne 44f
    cmpq $0,expr_unused(%rip); je 431f
    cmpq $3,-104(%rbp); jne 431f
    mov -88(%rbp),%rax; cmp -96(%rbp),%rax; jne 431f
    movq $0,expr_unused(%rip)
    lea s_bi_addp(%rip),%rsi; call emits
    mov -88(%rbp),%rax; call emit_snum
    lea s_bi_addidx(%rip),%rsi; call emits; jmp 9f
431: lea s_bi_xaddd(%rip),%rsi; call emits; jmp 9f
44: cmpq $25,-8(%rbp); jne 5f; lea s_bi_load8d(%rip),%rsi; call emits; jmp 9f
5:  cmpq $26,-8(%rbp); jne 6f; lea s_bi_store8d(%rip),%rsi; call emits; jmp 9f
6:  cmpq $27,-8(%rbp); jne 7f; lea s_bi_load64d(%rip),%rsi; call emits; jmp 9f
7:  cmpq $38,-8(%rbp); jne 71f
    cmpq $0,hot_depth(%rip); je 72f
    cmpq $3,-104(%rbp); jne 72f
    mov -88(%rbp),%rax; cmp -96(%rbp),%rax; jne 72f
    cmp $0,%rax; jl 72f; cmp $16,%rax; ja 72f
    call emit_memcpy_const; jmp 9f
72: lea s_bi_memcpyd(%rip),%rsi; call emits; jmp 9f
71: lea s_bi_store64d(%rip),%rsi; call emits; jmp 9f
2:  xor %rbx,%rbx
21: cmp -16(%rbp),%rbx; jae 3f
    push %rbx; call parse_expr; pop %rbx
    cmp $2,%rbx; jne 211f
    mov expr_lo(%rip),%rax; mov %rax,-88(%rbp)
    mov expr_hi(%rip),%rax; mov %rax,-96(%rbp)
    mov expr_flags(%rip),%rax; mov %rax,-104(%rbp)
211: push %rbx; call check_i64_expr; pop %rbx
    push %rbx; lea s_push(%rip),%rsi; call emits; pop %rbx
    inc %rbx; mov $44,%rdi; call acceptc; jmp 21b
3:  mov $41,%rdi; call expectc
    cmpq $24,-8(%rbp); jne 4f
    lea s_bi_syscall(%rip),%rsi; call emits
    cmpq $5,regcount(%rip); jbe 9f
    lea s_pop_r11(%rip),%rsi; call emits; jmp 9f
4:  cmpq $25,-8(%rbp); jne 5f; lea s_bi_load8(%rip),%rsi; call emits; jmp 9f
5:  cmpq $26,-8(%rbp); jne 6f; lea s_bi_store8(%rip),%rsi; call emits; jmp 9f
6:  cmpq $27,-8(%rbp); jne 7f; lea s_bi_load64(%rip),%rsi; call emits; jmp 9f
7:  cmpq $45,-8(%rbp); jne 73f; lea s_bi_syscall6(%rip),%rsi; call emits; jmp bi_restore
73: cmpq $46,-8(%rbp); jne 74f; lea s_bi_atomic_load(%rip),%rsi; call emits; jmp 9f
74: cmpq $47,-8(%rbp); je 75f; cmpq $50,-8(%rbp); jne 76f
75: lea s_bi_atomic_store(%rip),%rsi; call emits; jmp 9f
76: cmpq $48,-8(%rbp); jne 77f; lea s_bi_atomic_add(%rip),%rsi; call emits; jmp 9f
77: cmpq $49,-8(%rbp); jne 78f; lea s_bi_atomic_cas(%rip),%rsi; call emits; jmp 9f
78: cmpq $52,-8(%rbp); jne 79f
    lea s_bi_call_ptr_pops(%rip),%rsi; call emits
    call emit_xmm_spill; lea s_call_rcx(%rip),%rsi; call emits; call emit_xmm_restore
    jmp bi_restore
79: cmpq $55,-8(%rbp); jne 80f
    lea s_pop_rcx(%rip),%rsi; call emits; lea s_mov_rcx_rax(%rip),%rsi; call emits
    lea s_bi_runtime_cell(%rip),%rsi; call emits; jmp 9f
80: cmpq $56,-8(%rbp); jne 81f; lea s_bi_clone(%rip),%rsi; call emits; jmp bi_restore
81: cmpq $38,-8(%rbp); jne 71f
    cmpq $0,hot_depth(%rip); je 72f
    cmpq $3,-104(%rbp); jne 72f
    mov -88(%rbp),%rax; cmp -96(%rbp),%rax; jne 72f
    cmp $0,%rax; jl 72f; cmp $16,%rax; ja 72f
    push %rax; lea s_bi_memcpy_pops(%rip),%rsi; call emits; pop %rax
    call emit_memcpy_const; jmp 9f
72: lea s_bi_memcpy(%rip),%rsi; call emits; jmp 9f
71: lea s_bi_store64(%rip),%rsi; call emits; jmp 9f
bi_restore:
    cmpq $5,regcount(%rip); jbe 82f
    lea s_pop_r11(%rip),%rsi; call emits
82: cmpq $4,regcount(%rip); jbe 9f
    lea s_pop_r10(%rip),%rsi; call emits; jmp 9f
bi_pause:
    mov $41,%rdi; call expectc
    lea s_bi_pause(%rip),%rsi; call emits; jmp 9f
bi_fence:
    mov $41,%rdi; call expectc
    lea s_bi_fence(%rip),%rsi; call emits; jmp 9f
bi_fnaddr:
    call peekident; test %rdx,%rdx; jz die_thread
    push %rax; push %rdx; add %rdx,pos(%rip)
    mov 8(%rsp),%rax; mov (%rsp),%rdx; call find_fn; cmp $0,%rax; jl die_thread
    mov $41,%rdi; call expectc
    lea s_lea_str(%rip),%rsi; call emits
    pop %rdx; pop %rax; call emitfnlabel
    lea s_rip_rax(%rip),%rsi; call emits; jmp 9f
bi_trap:
    mov $41,%rdi; call expectc
    lea s_jmp_trap(%rip),%rsi; call emits; jmp 9f
bi_argc:
    mov $41,%rdi; call expectc
    lea s_bi_argc(%rip),%rsi; call emits; jmp 9f
bi_arg:
    call parse_expr; call check_i64_expr
    mov $41,%rdi; call expectc
    lea s_bi_arg(%rip),%rsi; call emits; jmp 9f
bi_strptr:
    call parse_expr; cmpq $8,expr_type(%rip); jne die_type
    mov $41,%rdi; call expectc
9:  cmpq $38,-8(%rbp); je 91f
    cmpq $45,-8(%rbp); jae 91f
    cmpq $24,-8(%rbp); je 91f; cmpq $26,-8(%rbp); je 91f; cmpq $28,-8(%rbp); jne 92f
91: call rng_kill_all
92: call chk_invalidate; call clear_const; movq $1,expr_type(%rip); movq $0,expr_aux(%rip)
    mov -80(%rbp),%rbx; leave; call fdest_pop_restore; add $16,%rsp; ret
num_digit: # -> rax digit or -1, rcx adv len (pos unchanged)
    mov pos(%rip),%rax; cmp endp(%rip),%rax; jae 9f; movzbq (%rax),%rcx
    cmp $48,%rcx; jb 2f; cmp $57,%rcx; ja 2f
    mov %rcx,%rax; sub $48,%rax; mov $1,%rcx; ret
2:  cmp $224,%rcx; jne 9f
    lea 2(%rax),%rcx; cmp endp(%rip),%rcx; jae 9f
    cmpb $167,1(%rax); jne 9f
    movzbq 2(%rax),%rcx; cmp $166,%rcx; jb 9f; cmp $175,%rcx; ja 9f
    mov %rcx,%rax; sub $166,%rax; mov $3,%rcx; ret
9:  mov $-1,%rax; xor %ecx,%ecx; ret
parse_number:
parse_number_bn: # step38 unified: int / float literal, ascii+Bangla digits
    push %rbx; push %r12; push %r13; push %r14; push %r15
    xor %rbx,%rbx; xor %r12,%r12; xor %r13,%r13; xor %r14,%r14
1:  call num_digit; cmp $0,%rax; jl 2f
    add %rcx,pos(%rip)
    movabs $922337203685477580,%rcx; cmp %rcx,%rbx; ja 11f; jb 12f
    cmp $7,%rax; ja 11f
12: imul $10,%rbx; add %rax,%rbx; jmp 1b
11: mov $1,%r14; inc %r12; jmp 1b
2:  mov pos(%rip),%rax; cmp endp(%rip),%rax; jae 4f
    cmpb $46,(%rax); jne 4f
    incq pos(%rip); call num_digit; cmp $0,%rax; jl 21f
    mov $1,%r13
3:  call num_digit; cmp $0,%rax; jl 4f
    add %rcx,pos(%rip)
    movabs $922337203685477580,%rcx; cmp %rcx,%rbx; ja 3b; jb 31f
    cmp $7,%rax; ja 3b
31: imul $10,%rbx; add %rax,%rbx; dec %r12; jmp 3b
21: decq pos(%rip)
4:  mov pos(%rip),%rax; cmp endp(%rip),%rax; jae 6f
    movzbq (%rax),%rcx; cmp $101,%rcx; je 41f; cmp $69,%rcx; jne 6f
41: mov %rax,%r15; incq pos(%rip); xor %r14,%r14
    mov pos(%rip),%rax; cmp endp(%rip),%rax; jae 42f
    cmpb $45,(%rax); jne 411f; mov $1,%r14; incq pos(%rip); jmp 42f
411: cmpb $43,(%rax); jne 42f; incq pos(%rip)
42: call num_digit; cmp $0,%rax; jge 43f
    mov %r15,pos(%rip); jmp 6f
43: mov $1,%r13; xor %r15,%r15
44: call num_digit; cmp $0,%rax; jl 45f
    add %rcx,pos(%rip)
    cmp $10000,%r15; jae 44b
    imul $10,%r15; add %rax,%r15; jmp 44b
45: test %r14,%r14; jz 46f; sub %r15,%r12; jmp 6f
46: add %r15,%r12
6:  test %r13,%r13; jnz 7f
    test %r14,%r14; jnz die_literal
    test %r12,%r12; jnz die_literal
    movq $1,expr_type(%rip); mov %rbx,const_val(%rip); movq $1,const_valid(%rip)
    movq $1,s46_lit(%rip); mov %rbx,s46_litval(%rip)
    mov %rbx,expr_lo(%rip); mov %rbx,expr_hi(%rip); movq $3,expr_flags(%rip)
    lea s_movimm(%rip),%rsi; call emits; mov %rbx,%rax; call emitnum
    lea s_immend(%rip),%rsi; call emits
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx; ret
7:  cmp $400,%r12; jle 71f; mov $400,%r12
71: cmp $-400,%r12; jge 72f; mov $-400,%r12
72: mov %rbx,%rax; cvtsi2sd %rax,%xmm0
    xor %r14,%r14; mov %r12,%rax; test %rax,%rax; jns 73f
    mov $1,%r14; neg %rax
73: cmp $22,%rax; jb 74f
    movabs $4936209963552724370,%rcx; movq %rcx,%xmm1
    test %r14,%r14; jz 731f; divsd %xmm1,%xmm0; jmp 732f
731: mulsd %xmm1,%xmm0
732: sub $22,%rax; jmp 73b
74: cmp $16,%rax; jb 75f
    movabs $4846369599423283200,%rcx; movq %rcx,%xmm1
    test %r14,%r14; jz 741f; divsd %xmm1,%xmm0; jmp 742f
741: mulsd %xmm1,%xmm0
742: sub $16,%rax
75: cmp $8,%rax; jb 76f
    movabs $4726483295884279808,%rcx; movq %rcx,%xmm1
    test %r14,%r14; jz 751f; divsd %xmm1,%xmm0; jmp 752f
751: mulsd %xmm1,%xmm0
752: sub $8,%rax
76: cmp $4,%rax; jb 77f
    movabs $4666723172467343360,%rcx; movq %rcx,%xmm1
    test %r14,%r14; jz 761f; divsd %xmm1,%xmm0; jmp 762f
761: mulsd %xmm1,%xmm0
762: sub $4,%rax
77: cmp $2,%rax; jb 78f
    movabs $4636737291354636288,%rcx; movq %rcx,%xmm1
    test %r14,%r14; jz 771f; divsd %xmm1,%xmm0; jmp 772f
771: mulsd %xmm1,%xmm0
772: sub $2,%rax
78: cmp $1,%rax; jb 79f
    movabs $4621819117588971520,%rcx; movq %rcx,%xmm1
    test %r14,%r14; jz 781f; divsd %xmm1,%xmm0; jmp 79f
781: mulsd %xmm1,%xmm0
79: movq %xmm0,%rbx
    movq $28,expr_type(%rip); movq $0,expr_aux(%rip)
    movq $0,const_valid(%rip); movq $0,expr_flags(%rip)
    movq $2,s46_lit(%rip)
    movq $0,expr_lo(%rip); movq $0,expr_hi(%rip)
    lea s_movabs_pre(%rip),%rsi; call emits; mov %rbx,%rax; call emitnum
    lea s_immend(%rip),%rsi; call emits
    cmpq $0,fdest(%rip); je 791f; call emit_fdest_from_rax
791: pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx; ret

    .section .rodata
s_errat: .asciz "error at "
s_colon2: .asciz ":"
s_en: .asciz "EN: "
s_bn: .asciz "BN: "
s_bl: .asciz "Banglish: "
m_syn_en: .asciz "syntax error"
m_syn_bn: .asciz "বাক্য গঠনে ভুল"
m_syn_bl: .asciz "bakko gothone bhul"
m_typ_en: .asciz "type mismatch"
m_typ_bn: .asciz "টাইপ মিলছে না"
m_typ_bl: .asciz "type milche na"
m_mut_en: .asciz "cannot assign to immutable variable"
m_mut_bn: .asciz "অপরিবর্তনীয় চলকে মান দেওয়া যাবে না"
m_mut_bl: .asciz "oporibortoniyo choloke man deoya jabe na"
m_bor_en: .asciz "borrow conflict: shared XOR mutable"
m_bor_bn: .asciz "ধার নেওয়ার সংঘাত: ভাগ করা অথবা পরিবর্তনীয়, দুটো একসাথে নয়"
m_bor_bl: .asciz "dhar neoyar songhat: bhag kora othoba poribortoniyo, duto eksathe noy"
m_mov_en: .asciz "use of moved value"
m_mov_bn: .asciz "সরিয়ে নেওয়া মান ব্যবহার করা যাবে না"
m_mov_bl: .asciz "soriye neoya man bebohar kora jabe na"
m_unk_en: .asciz "unknown name"
m_unk_bn: .asciz "অজানা নাম"
m_unk_bl: .asciz "ojana nam"
m_bnd_en: .asciz "array index out of bounds"
m_bnd_bn: .asciz "অ্যারের সীমার বাইরে সূচক"
m_bnd_bl: .asciz "array-er shimar baire suchok"
m_ffi_en: .asciz "FFI error: extern \"C\" needs a C identifier name and scalar/pointer/&str types (no struct-by-value, varargs, generics or other ABI)"
m_ffi_bn: .asciz "FFI ভুল: বাহির \"C\"-তে C নাম ও স্কেলার/পয়েন্টার/&লেখা টাইপ লাগবে (কাঠামো-মান, varargs, জেনেরিক বা অন্য ABI নয়)"
m_ffi_bl: .asciz "FFI bhul: bahir \"C\"-te C nam o scalar/pointer/&lekha type lagbe (kathamo-man, varargs, generic ba onno ABI noy)"
s_ffi_pushall: .asciz " push %rdi\n push %rsi\n push %rdx\n push %rcx\n push %r8\n push %r9\n"
s_ffi_sub8: .asciz " sub $8,%rsp\n"
s_ffi_add8_popall: .asciz " add $8,%rsp\n pop %r9\n pop %r8\n pop %rcx\n pop %rdx\n pop %rsi\n pop %rdi\n"
s_ffi_sub56: .asciz " sub $56,%rsp\n movq %xmm0,8(%rsp)\n movq %xmm1,16(%rsp)\n movq %xmm2,24(%rsp)\n movq %xmm3,32(%rsp)\n movq %xmm4,40(%rsp)\n movq %xmm5,48(%rsp)\n"
s_ffi_add56_popall: .asciz " add $56,%rsp\n pop %r9\n pop %r8\n pop %rcx\n pop %rdx\n pop %rsi\n pop %rdi\n"
s_ffi_mov: .asciz " mov "
s_ffi_movq: .asciz " movq "
s_ffi_rsp_comma: .asciz "(%rsp),"
s_ffi_rsp_xmm: .asciz "(%rsp),%xmm"
s_ffi_xor_call: .asciz " xor %eax,%eax\n call "
s_ffi_ret_xmm: .asciz " movq %xmm0,%rax\n"
s_ffi_ret_rax_xmm: .asciz " movq %rax,%xmm0\n"
s_ffi_save_rdx: .asciz " mov %rdx,%r10\n"
s_ffi_rest_rdx: .asciz " mov %r10,%rdx\n"
s_ffi_globl: .asciz ".globl "
s_ffi_ret: .asciz " ret\n"
s_ffi_and1: .asciz " and $1,"
s_ffi_and65535: .asciz " and $65535,"
s_ffi_shr32: .asciz "\n shr $32,"
s_ffi_sh56: .asciz " shl $56,"; s_ffi_sar56: .asciz "\n sar $56,"
s_ffi_sh48: .asciz " shl $48,"; s_ffi_sar48: .asciz "\n sar $48,"
s_ffi_sh32: .asciz " shl $32,"; s_ffi_sar32: .asciz "\n sar $32,"
m_uns_en: .asciz "unsafe operation outside unsafe context"
m_uns_bn: .asciz "অনিরাপদ প্রসঙ্গের বাইরে অনিরাপদ কাজ"
m_uns_bl: .asciz "onirapod prosonger baire onirapod kaj"
m_tr_en: .asciz "trait/impl/method error"
m_tr_bn: .asciz "গুণ/বাস্তবায়ন/পদ্ধতিতে ভুল"
m_tr_bl: .asciz "gun/bastobayon/poddhoti-te bhul"
m_thr_en: .asciz "thread Send/Sync error: worker must be safe fn(i64|bool|&Atomic|&Mutex|&Channel) -> i64"
m_thr_bn: .asciz "সুতা Send/Sync ভুল: কাজটি নিরাপদ fn(সংখ্যা|বুল|&পরমাণু|&তালা|&চ্যানেল) -> সংখ্যা হতে হবে"
m_thr_bl: .asciz "suta Send/Sync bhul: kajti nirapod fn(songkhya|bul|&paromanu|&tala|&channel) -> songkhya hote hobe"
m_dep_en: .asciz "nesting too deep (limit 256)"
m_dep_bn: .asciz "বাসা বাঁধা খুব গভীর (সীমা ২৫৬)"
m_dep_bl: .asciz "basa bandha khub gobhir (shima 256)"
m_lit_en: .asciz "integer literal out of range for i64"
m_lit_bn: .asciz "পূর্ণসংখ্যা আক্ষরিক সংখ্যার সীমার বাইরে"
m_lit_bl: .asciz "purnosongkhya akkhorik songkhyar shimar baire"
m_loop_en: .asciz "break/continue outside a loop"
m_loop_bn: .asciz "লুপের বাইরে থামো/চলুক ব্যবহার করা যাবে না"
m_loop_bl: .asciz "loop-er baire thamo/choluk bebohar kora jabe na"
m_priv_en: .asciz "private field: only the defining file may access it"
m_priv_bn: .asciz "গোপন ফিল্ড: শুধু সংজ্ঞা দেওয়া ফাইলই এটি ব্যবহার করতে পারে"
m_priv_bl: .asciz "gopon field: shudhu songya deoya file-i eti bebohar korte pare"
m_drop_en: .asciz "Drop error: impl Drop needs a struct type, exact fn drop(&mut self) -> i64, no duplicate, no explicit drop call, no partial move"
m_drop_bn: .asciz "ফেলেদাও ভুল: বাস্তবায়ন ফেলেদাও-তে কাঠামো টাইপ, ঠিক কাজ ফেলে_দাও(&বদলানো আমি) -> সংখ্যা, দ্বিতীয় বাস্তবায়ন নয়, সরাসরি ফেলে_দাও ডাকা নয়, আংশিক সরানো নয়"
m_drop_bl: .asciz "FeleDao bhul: bastobayon FeleDao-te kathamo type, thik kaj fele_dao(&bodlano ami) -> songkhya, ditiyo bastobayon noy, sorasori fele_dao daka noy, angshik sorano noy"
m_forget_en: .asciz "forget error: forget(x) needs a bare local variable name"
m_forget_bn: .asciz "ভুলে_যাও ভুল: ভুলে_যাও(x)-তে শুধু স্থানীয় চলকের নাম লাগবে"
m_forget_bl: .asciz "bhule_jao bhul: bhule_jao(x)-te shudhu sthaniyo choloker nam lagbe"
# step46 slice A preprocessor strings
m_pp_mac_en: .asciz "macro error: unknown macro, wrong argument count, bad definition or expansion too deep"
m_pp_mac_bn: .asciz "ম্যাক্রো ভুল: অজানা ম্যাক্রো, ভুল আর্গুমেন্ট সংখ্যা, খারাপ সংজ্ঞা অথবা বিস্তার খুব গভীর"
m_pp_mac_bl: .asciz "makro bhul: ojana makro, bhul argument songkhya, kharap songya othoba bistar khub gobhir"
m_pp_attr_en: .asciz "attribute/cfg error: unknown attribute, bad cfg condition or misplaced attribute"
m_pp_attr_bn: .asciz "অ্যাট্রিবিউট/শর্ত ভুল: অজানা অ্যাট্রিবিউট, খারাপ শর্ত অথবা ভুল জায়গায় অ্যাট্রিবিউট"
m_pp_attr_bl: .asciz "attribute/shorto bhul: ojana attribute, kharap shorto othoba bhul jaygay attribute"
m_pp_const_en: .asciz "const error: non-const expression, type mismatch, overflow or duplicate const"
m_pp_const_bn: .asciz "স্থির ভুল: অ-স্থির রাশি, টাইপ মিলছে না, উপচে পড়া অথবা দ্বৈত স্থির"
m_pp_const_bl: .asciz "sthir bhul: o-sthir rashi, type milche na, upche pora othoba doito sthir"
m_pp_vis_en: .asciz "visibility/use error: bad pub/priv placement or bad use rename"
m_pp_vis_bn: .asciz "দৃশ্যমানতা/ব্যবহার ভুল: খারাপ প্রকাশ্য/গোপন অবস্থান অথবা খারাপ নাম বদল"
m_pp_vis_bl: .asciz "drishyomanota/byabohar bhul: kharap prokashyo/gopon obosthan othoba kharap nam bodol"
m_pp_der_en: .asciz "derive error: derive needs a non-generic struct with derivable fields"
m_pp_der_bn: .asciz "উদ্ভূত ভুল: উদ্ভূতের জন্য অ-জেনেরিক কাঠামো ও উদ্ভবযোগ্য ফিল্ড দরকার"
m_pp_der_bl: .asciz "udbhuto bhul: udbhuter jonno o-generic kathamo o udbhob-joggo field dorkar"
m_pp_big_en: .asciz "preprocessor output too large"
m_pp_big_bn: .asciz "প্রিপ্রসেসর আউটপুট খুব বড়"
m_pp_big_bl: .asciz "preprocessor output khub boro"
pp_s_intmin: .asciz "0-9223372036854775807-1"
pp_s_privpre: .asciz "__priv"
pp_s_inline_sp: .asciz "inline "
pp_s_struct_sp: .asciz "struct "
pp_s_impl_sp: .asciz "impl "
pp_s_open_nl: .asciz " {\n"
pp_s_open_sp: .asciz " { "
pp_s_close_nl: .asciz "}\n"
pp_s_colon_self: .asciz ": self."
pp_s_dot_clone: .asciz ".clone()"
pp_s_comma_sp: .asciz ", "
pp_s_clone0: .asciz "fn clone(&self) -> Self { return "
pp_s_clone1: .asciz "fn klon(&self) -> Self { return "
pp_s_clone2: .asciz "fn ক্লোন(&self) -> Self { return "
pp_s_clone_post: .asciz "}; }\n"
pp_s_eq0: .asciz "fn eq(&self, other: &"
pp_s_eq1: .asciz "fn soman(&self, other: &"
pp_s_eq2: .asciz "fn সমান(&self, other: &"
pp_s_eq_mid: .asciz ") -> bool { "
pp_s_if_self: .asciz "if self."
pp_s_ne_other: .asciz " != other."
pp_s_ret_false: .asciz " { return false; } "
pp_s_dot_eq_other: .asciz ".eq(&other."
pp_s_ret_false2: .asciz ") == false { return false; } "
pp_s_eq_str1: .asciz ".len() != other."
pp_s_eq_str2: .asciz ".len() { return false; } let mut __pp_i: i64 = 0; while __pp_i < self."
pp_s_eq_str3: .asciz ".len() { unsafe { if load8(str_ptr(self."
pp_s_eq_str4: .asciz "), __pp_i) != load8(str_ptr(other."
pp_s_eq_str5: .asciz "), __pp_i) { return false; } } __pp_i = __pp_i + 1; } "
pp_s_eq_post: .asciz "return true; }\n"
pp_s_dbg0: .asciz "fn debug(&self) -> i64 { unsafe { let w: i64 = syscall(1, 1, str_ptr(\""
pp_s_dbg1: .asciz "fn dibag(&self) -> i64 { unsafe { let w: i64 = syscall(1, 1, str_ptr(\""
pp_s_dbg2: .asciz "fn ডিবাগ(&self) -> i64 { unsafe { let w: i64 = syscall(1, 1, str_ptr(\""
pp_s_dbg_open: .asciz " { \"), "
pp_s_dbg_semi2: .asciz "); } "
pp_s_dbg_sep: .asciz "unsafe { let w: i64 = syscall(1, 1, str_ptr(\", \"), 2); } "
pp_s_dbg_fpre: .asciz "unsafe { let w: i64 = syscall(1, 1, str_ptr(\""
pp_s_dbg_colon: .asciz ": \"), "
pp_s_dbg_i64_pre: .asciz "let r: i64 = __pp_debug_i64(self."
pp_s_dbg_f64_pre: .asciz "let r: i64 = __pp_debug_f64(self."
pp_s_dbg_semi: .asciz "); "
pp_s_dbg_bool_pre: .asciz "if self."
pp_s_dbg_bool_post: .asciz " { unsafe { let w: i64 = syscall(1, 1, str_ptr(\"true\"), 4); } } else { unsafe { let w: i64 = syscall(1, 1, str_ptr(\"false\"), 5); } } "
pp_s_dbg_str_pre: .asciz "unsafe { let w: i64 = syscall(1, 1, str_ptr(\"\\\"\"), 1); let w2: i64 = syscall(1, 1, str_ptr(self."
pp_s_dbg_str_mid: .asciz "), self."
pp_s_dbg_str_post: .asciz ".len()); let w3: i64 = syscall(1, 1, str_ptr(\"\\\"\"), 1); } "
pp_s_dbg_ptr_pre: .asciz "unsafe { let r: i64 = __pp_debug_i64(cast::<i64>(self."
pp_s_dbg_ptr_post: .asciz ")); } "
pp_s_dbg_nested_pre: .asciz "let r: i64 = self."
pp_s_dbg_nested_post: .asciz ".debug(); "
pp_s_dbg_post: .asciz "unsafe { let w: i64 = syscall(1, 1, str_ptr(\" }\"), 2); } return 0; }\n"
pp_s_dbg_helpers: .asciz "fn __pp_debug_i64(mut n: i64) -> i64 { unsafe { if n < 0 { let w: i64 = syscall(1, 1, str_ptr(\"-\"), 1); n = 0 - n; } if n >= 10 { let r: i64 = __pp_debug_i64(n / 10); } let mut d: i64 = 48 + n % 10; let w2: i64 = syscall(1, 1, ref_addr(&d), 1); } return 0; }\nfn __pp_debug_f64(mut x: f64) -> i64 { if x < 0.0 { unsafe { let w: i64 = syscall(1, 1, str_ptr(\"-\"), 1); } x = 0.0 - x; } let ip: i64 = cast::<i64>(x); let r: i64 = __pp_debug_i64(ip); unsafe { let w2: i64 = syscall(1, 1, str_ptr(\".\"), 1); } let mut frac: f64 = x - cast::<f64>(ip); let mut k: i64 = 0; while k < 6 { frac = frac * 10.0; let dig: i64 = cast::<i64>(frac); let r2: i64 = __pp_debug_i64(dig); frac = frac - cast::<f64>(dig); k = k + 1; } return 0; }\n"
    .macro PPKWS name, en, bl, bn
pp_k_\name: .asciz "\en"
pp_k_\name\()_bl: .asciz "\bl"
pp_k_\name\()_bn: .asciz "\bn"
    .endm
    PPKWS fn, "fn", "kaj", "কাজ"
    PPKWS let, "let", "dhoro", "ধরো"
    PPKWS struct, "struct", "kathamo", "কাঠামো"
    PPKWS enum, "enum", "talika", "তালিকা"
    PPKWS trait, "trait", "gun", "গুণ"
    PPKWS impl, "impl", "bastobayon", "বাস্তবায়ন"
    PPKWS const, "const", "sthir", "স্থির"
    PPKWS pub, "pub", "prokashyo", "প্রকাশ্য"
    PPKWS priv, "priv", "gopon", "গোপন"
    PPKWS macro, "macro", "makro", "ম্যাক্রো"
    PPKWS macro_rules, "macro_rules", "makro_niom", "ম্যাক্রো_নিয়ম"
    PPKWS cfg, "cfg", "shorto", "শর্ত"
    PPKWS as, "as", "hisebe", "হিসেবে"
    PPKWS i64, "i64", "songkhya", "সংখ্যা"
    PPKWS bool, "bool", "bul", "বুল"
    PPKWS f64, "f64", "doshomik64", "দশমিক৬৪"
    PPKWS str, "str", "lekha", "লেখা"
    PPKWS true, "true", "sotto", "সত্য"
    PPKWS false, "false", "mittha", "মিথ্যা"
    PPKWS mut, "mut", "bodlano", "বদলানো"
    PPKWS return, "return", "ferot", "ফেরত"
    PPKWS if, "if", "jodi", "যদি"
    PPKWS else, "else", "nahole", "নাহলে"
    PPKWS while, "while", "jotokkhon", "যতক্ষণ"
    PPKWS break, "break", "thamo", "থামো"
    PPKWS continue, "continue", "choluk", "চলুক"
    PPKWS derive, "derive", "udbhuto", "উদ্ভূত"
    PPKWS clone_t, "Clone", "Klon", "ক্লোন"
    PPKWS partialeq, "PartialEq", "AngshikSoman", "আংশিকসমান"
    PPKWS debug_t, "Debug", "Dibag", "ডিবাগ"
    PPKWS inline, "inline", "shorashori", "সরাসরি"
    PPKWS allow, "allow", "anumoti", "অনুমতি"
    PPKWS async, "async", "ekshathe", "একসাথে"
    PPKWS unsafe, "unsafe", "onirapod", "অনিরাপদ"
    PPKWS decl, "decl", "ghoshona", "ঘোষণা"
    PPKWS extern, "extern", "bahir", "বাহির"
    PPKWS main, "main", "mul", "মূল"
    PPKWS mod, "mod", "module", "মডিউল"
    PPKWS use, "use", "byabohar", "ব্যবহার"
    PPKWS not, "not", "na", "না"
    PPKWS all, "all", "shob", "সব"
    PPKWS any, "any", "jekono", "যেকোনো"
    PPKWS target_os, "target_os", "lokkho_os", "লক্ষ্য_ওএস"
    PPKWS target_arch, "target_arch", "lokkho_sthapotto", "লক্ষ্য_স্থাপত্য"
    PPKWS target_family, "target_family", "lokkho_poribar", "লক্ষ্য_পরিবার"
    PPKWS debug_assertions, "debug_assertions", "truti_jachai", "ত্রুটি_যাচাই"
    PPKWS test, "test", "porikkha", "পরীক্ষা"
    PPKWS feature, "feature", "baisishtya", "বৈশিষ্ট্য"
    PPKWS panic, "panic", "panik", "প্যানিক"
    PPKWS catch_unwind, "catch_unwind", "panik_dhoro", "প্যানিক_ধরো"
pp_k_linux: .asciz "linux"
pp_k_windows: .asciz "windows"
pp_k_macos: .asciz "macos"
pp_k_x86_64: .asciz "x86_64"
pp_k_arm64: .asciz "arm64"
pp_k_wasm32: .asciz "wasm32"
pp_k_unix: .asciz "unix"
m_lt_en: .asciz "lifetime error: outlives bound or variance does not allow this borrow"
m_lt_bn: .asciz "আয়ু ভুল: আউটলিভস বাঁধন বা ভ্যারিয়ান্স এই ধার অনুমোদন করে না"
m_lt_bl: .asciz "ayu bhul: outlives bandhon ba variance ei dhar onumodon kore na"
m_ss_en: .asciz "Send/Sync error: type is not Send/Sync for this thread or bound"
m_ss_bn: .asciz "Send/Sync ভুল: এই সুতা বা বাঁধনের জন্য টাইপটি Send/Sync নয়"
m_ss_bl: .asciz "Send/Sync bhul: ei suta ba bandhoner jonno type-ti Send/Sync noy"
m_pin_en: .asciz "Pin error: cannot move out of Pin or get_mut a non-Unpin value"
m_pin_bn: .asciz "পিন ভুল: Pin থেকে মান সরানো বা non-Unpin মানের get_mut করা যাবে না"
m_pin_bl: .asciz "pin bhul: Pin theke man sorano ba non-Unpin maner get_mut kora jabe na"
m_dc_en: .asciz "drop-check error: borrow stored in a droppable value may outlive its referent"
m_dc_bn: .asciz "ড্রপ-চেক ভুল: ফেলেদাও মানের ভেতরের ধার তার লক্ষ্যের চেয়ে বেশি বাঁচতে পারে"
m_dc_bl: .asciz "drop-check bhul: feledao maner bhitorer dhar tar lokkher cheye beshi banchte pare"
s46_n_pin: .asciz "Pin"; .asciz "pin"; .asciz "পিন"
s46_n_pdata: .asciz "PhantomData"; .asciz "chhaya_data"; .asciz "ছায়াডেটা"
s46_n_ppin: .asciz "PhantomPinned"; .asciz "chhaya_pin"; .asciz "ছায়াপিন"
s46_n_cell: .asciz "Cell"; .asciz "ghor"; .asciz "ঘর"
s46_n_atomic: .asciz "Atomic"; .asciz "paromanu"; .asciz "পরমাণু"
s46_n_mutex: .asciz "Mutex"; .asciz "tala"; .asciz "তালা"
s46_n_channel: .asciz "Channel"; .asciz "channel"; .asciz "চ্যানেল"
s46_n_vec: .asciz "Vec"; .asciz "vektor"; .asciz "ভেক্টর"
s46_n_map: .asciz "Map"; .asciz "manchitro"; .asciz "মানচিত্র"
s46_n_box: .asciz "Box"; .asciz "baksho"; .asciz "বাক্স"
s46_n_string: .asciz "String"; .asciz "nijlekha"; .asciz "নিজলেখা"
s46_n_thread: .asciz "Thread"; .asciz "suta"; .asciz "সুতা"
s46_n_tcpl: .asciz "TcpListener"; .asciz "tcp_shrota"; .asciz "টিসিপি_শ্রোতা"
s46_n_tcps: .asciz "TcpStream"; .asciz "tcp_dhara"; .asciz "টিসিপি_ধারা"
s46_n_pfn: .asciz "PhantomFn"; .asciz "chhaya_kaj"; .asciz "ছায়াকাজ"
s46_decl_tab: .quad s46_n_pin,s46_n_pdata,s46_n_ppin,s46_n_cell,s46_n_atomic,s46_n_mutex,s46_n_channel,s46_n_vec,s46_n_map,s46_n_box,s46_n_string,s46_n_thread,s46_n_tcpl,s46_n_tcps,s46_n_pfn
s46_n_send: .asciz "Send"; .asciz "pathano"; .asciz "পাঠানো"
s46_n_sync: .asciz "Sync"; .asciz "miliye"; .asciz "মিলিয়ে"
s46_n_unpin: .asciz "Unpin"; .asciz "pin_khola"; .asciz "পিন_খোলা"
s46_bound_tab: .quad s46_n_send,s46_n_sync,s46_n_unpin
s46_n_where: .asciz "where"; .asciz "jekhane"; .asciz "যেখানে"
s46_n_pingetmut: .asciz "pin_get_mut"; .asciz "pin_bodlano"; .asciz "পিন_বদলানো"
s_drop_t0: .asciz "Drop"; s_drop_t1: .asciz "FeleDao"; s_drop_t2: .asciz "ফেলেদাও"
s_drop_m0: .asciz "drop"; s_drop_m1: .asciz "fele_dao"; s_drop_m2: .asciz "ফেলে_দাও"
s_rbp_rdi: .asciz "(%rbp),%rdi\n"
s_mov_sp: .asciz " mov "
s_rsp_rdi: .asciz "(%rsp),%rdi\n"
s_rdi_rdi: .asciz "(%rdi),%rdi\n"
s_deref_rax: .asciz " mov (%rax),%rax\n"
.section .data
drop_trait_names: .quad s_drop_t0,s_drop_t1,s_drop_t2
drop_trait_lens: .quad 4,7,21
drop_method_names: .quad s_drop_m0,s_drop_m1,s_drop_m2
drop_method_lens: .quad 4,8,22
.section .rodata
s_sync0: .asciz "Atomic"; s_sync1: .asciz "paromanu"; s_sync2: .asciz "পরমাণু"
s_sync3: .asciz "Mutex"; s_sync4: .asciz "tala"; s_sync5: .asciz "তালা"
s_sync6: .asciz "Channel"; s_sync7: .asciz "channel"; s_sync8: .asciz "চ্যানেল"
s_raw_spawn: .asciz "thread_spawn_raw"
s_pop_rsi: .asciz " pop %rsi\n"
.section .data
sync_tab: .quad s_sync0,s_sync1,s_sync2,s_sync3,s_sync4,s_sync5,s_sync6,s_sync7,s_sync8
.section .rodata
s_rip_rdi: .asciz "(%rip),%rdi\n"
s_bi_syscall6: .asciz " pop %r9\n pop %r8\n pop %r10\n pop %rdx\n pop %rsi\n pop %rdi\n pop %rax\n syscall\n"
s_bi_atomic_load: .asciz " pop %rcx\n pop %rax\n mov (%rax,%rcx,8),%rax\n"
s_bi_atomic_store: .asciz " pop %rdx\n pop %rcx\n pop %rax\n xchg %rdx,(%rax,%rcx,8)\n mov %rdx,%rax\n"
s_bi_atomic_add: .asciz " pop %rdx\n pop %rcx\n pop %rax\n lock xadd %rdx,(%rax,%rcx,8)\n mov %rdx,%rax\n"
s_bi_atomic_cas: .asciz " pop %r8\n pop %rax\n pop %rcx\n pop %rsi\n lock cmpxchg %r8,(%rsi,%rcx,8)\n"
s_bi_call_ptr: .asciz " pop %rdi\n pop %rcx\n call *%rcx\n"
s_bi_call_ptr_pops: .asciz " pop %rdi\n pop %rcx\n"
s_call_rcx: .asciz " call *%rcx\n"
s_bi_runtime_cell: .asciz " lea __runtime_cells(%rip),%rcx\n lea (%rcx,%rax,8),%rax\n"
s_bi_clone: .asciz " pop %r9\n pop %rsi\n pop %r8\n mov $2952960,%rdi\n lea 56(%r8),%r10\n xor %rdx,%rdx\n mov $56,%rax\n syscall\n test %rax,%rax\n jne 1f\n mov %r8,%rdi\n call *%r9\n mov $60,%rax\n xor %rdi,%rdi\n syscall\n1:\n"
s_bi_pause: .asciz " pause\n"
s_bi_fence: .asciz " mfence\n"
s_tr_i64: .asciz "i64"
s_tr_f64: .asciz "f64"
s_tr_bool: .asciz "bool"
s_tr_us: .asciz "__"
s_tr_fn: .asciz "fn "
s_amp: .asciz "&"
s_amp_mut: .asciz "&mut "
s_comma_ch: .asciz ","
s_rparen_ch: .asciz ")"
m_mod_en: .asciz "module not found"
m_mod_bn: .asciz "মডিউল পাওয়া যায়নি"
m_mod_bl: .asciz "module paoa jayni"
m_big_en: .asciz "module too large or nested too deep"
m_big_bn: .asciz "মডিউল খুব বড় অথবা বেশি গভীরে বাসা বেঁধেছে"
m_big_bl: .asciz "module khub boro othoba beshi gobhire basha bedheche"
s_slash: .asciz "/"
s_std_slash: .asciz "std/"
s_dotdot_std: .asciz "../std/"
s_dot_prr: .asciz ".prr"
s_vendor_slash: .asciz "vendor/"
s_dotdot_vendor: .asciz "../../vendor/"
s_src_lib: .asciz "/src/lib.prr"
s_lib: .asciz "/lib.prr"
s_mov_rcx_rax8: .asciz " mov (%rax,%rcx,8),%rax\n"
s_cmpimm_rcx: .asciz " cmpq $"
s_comma_rcx_nl: .asciz ",%rcx\n"
s_jae: .asciz " jae "
s_jb: .asciz " jb "
s_add_rax_pre: .asciz " add %rax,"; s_sub_rax_pre: .asciz " sub %rax,"
s_shl: .asciz " shl $"
s_divpow_pre: .asciz " mov %rax,%rcx\n sar $63,%rcx\n and $"
s_divpow_mid: .asciz ",%rcx\n add %rcx,%rax\n sar $"
s_modpow_pre: .asciz " mov %rax,%rcx\n and $"
s_modpow_mid: .asciz ",%rax\n test %rcx,%rcx\n jns "
s_test_rax_je: .asciz " test %rax,%rax\n je "
s_neg_rcx: .asciz " neg %rcx\n"
s_pop_rcx: .asciz " pop %rcx\n"
s_rbp_rcx8: .asciz "(%rbp,%rcx,8)\n"
s_rbp_rax8: .asciz "(%rbp,%rax,8),%rax\n"
s_Ltrap: .asciz ".Ltrap"; s_Lok: .asciz ".Lok"
s_jae_trap: .asciz " jae .Ltrap101\n"
s_lparen_rbp: .asciz "(%rbp,"; s_rparen8_rax: .asciz ",8),%rax\n"
s_rparen8_nl: .asciz ",8)\n"; s_mov_rax_rcx2: .asciz " mov %rax,%rcx\n"
s_rbp_rax8_store: .asciz "(%rbp,%rax,8)\n"; s_rparen_rcx: .asciz "),%rcx\n"
s_trap_exit: .asciz " mov $101,%rdi\n mov $60,%rax\n syscall\n"
s_mov_rax_rcxmem: .asciz " mov %rax,(%rcx)\n"
s_mov_rdx: .asciz " mov %rdx,"
s_comma_rdx: .asciz ",%rdx\n"
s_mov_off_rax_rcx: .asciz " mov "
s_rax_rcx_end: .asciz "(%rax),%rcx\n"
s_mov_rcx: .asciz " mov %rcx,"
s_mov_rax_off_rcx: .asciz " mov %rax,"
s_rcx_end: .asciz "(%rcx)\n"
s_mov_off_rax: .asciz " mov "
s_raxmem_rax_end: .asciz "(%rax),%rax\n"
s_test_rdx: .asciz " test %rdx,%rdx\n"
s_mov_rdx_rax: .asciz " mov %rdx,%rax\n"
s_zero_rdx1: .asciz " xor %eax,%eax\n mov $1,%rdx\n"
s_movimm_rdx: .asciz " mov $"
s_rdx_nl: .asciz ",%rdx\n"
s_section_ro: .asciz "\n.section .rodata\n"
s_Lstr: .asciz ".Lstr"
s_byte: .asciz ": .byte "
s_zero_byte: .asciz "0"
s_comma_zero: .asciz ",0"
s_bi_syscall: .asciz " pop %rdx\n pop %rsi\n pop %rdi\n pop %rax\n syscall\n"
s_bi_load8: .asciz " pop %rcx\n pop %rax\n movzbq (%rax,%rcx),%rax\n"
s_bi_store8: .asciz " pop %rdx\n pop %rcx\n pop %rax\n mov %dl,(%rax,%rcx)\n mov %rdx,%rax\n"
s_bi_load64: .asciz " pop %rcx\n pop %rax\n mov (%rax,%rcx,8),%rax\n"
s_bi_store64: .asciz " pop %rdx\n pop %rcx\n pop %rax\n mov %rdx,(%rax,%rcx,8)\n mov %rdx,%rax\n"
s_bi_memcpy: .asciz " pop %rcx\n pop %rsi\n pop %rdi\n mov %rcx,%rax\n rep movsb\n"
s_bi_memcpy_pops: .asciz " pop %rcx\n pop %rsi\n pop %rdi\n"
s_movb_pre: .asciz " movzbq "; s_movb_mid: .asciz "(%rsi),%rdx\n mov %dl,"; s_movb_post: .asciz "(%rdi)\n"
s_bi_load8d: .asciz " movzbq (%rax,%rcx),%rax\n"
s_bi_store8d: .asciz " mov %dl,(%rax,%rcx)\n mov %rdx,%rax\n"
s_bi_load64d: .asciz " mov (%rax,%rcx,8),%rax\n"
s_bi_store64d: .asciz " mov %rdx,(%rax,%rcx,8)\n mov %rdx,%rax\n"
s_bi_memcpyd: .asciz " mov %rcx,%rax\n rep movsb\n"
s_bi_xchgd: .asciz " xchg %rdx,(%rax,%rcx,8)\n mov %rdx,%rax\n"
s_bi_xaddd: .asciz " lock xadd %rdx,(%rax,%rcx,8)\n mov %rdx,%rax\n"
s_bi_load8p: .asciz " movzbq "; s_bi_store8p: .asciz " mov %dl,"
s_bi_load64p: .asciz " mov "; s_bi_store64p: .asciz " mov %rdx,"
s_bi_xchgp: .asciz " xchg %rdx,"; s_bi_xaddp: .asciz " lock xadd %rdx,"
s_bi_addp: .asciz " lock addq $"; s_bi_addidx: .asciz ",(%rax,%rcx,8)\n"
s_bi_disp8s: .asciz "(%rax)\n"; s_bi_disp8sr: .asciz "(%rax)\n mov %rdx,%rax\n"
s_bi_disp64s: .asciz "(%rax),%rax\n"
s_jmp_trap: .asciz " jmp .Ltrap101\n"
s_movabs_pre: .asciz " movabs $"; s_mov_rcx_pre: .asciz " mov %rcx,"; s_movqimm: .asciz " movq $"
bi_r0: .asciz "%rax"; bi_r1: .asciz "%rcx"; bi_r2: .asciz "%rdx"
bi_m0: .asciz "%rdi"; bi_m1: .asciz "%rsi"
.section .data
bi_regs: .quad bi_r0,bi_r1,bi_r2
bi_mregs: .quad bi_m0,bi_m1,bi_r1
.section .rodata
s_bi_arg: .asciz " mov __argv(%rip),%rcx\n mov (%rcx,%rax,8),%rax\n"
s_bi_argc: .asciz " mov __argc(%rip),%rax\n"
s_section_text: .asciz "\n.text\n"
s_lea_str: .asciz " lea "
s_rip_rax: .asciz "(%rip),%rax\n"
s_rip_rdx: .asciz "(%rip),%rdx\n"
s_lea_vt: .asciz " lea .Lvt_"
s_vt_label: .asciz ".Lvt_"
s_us: .asciz "_"
s_quad_sp: .asciz " .quad "
s_cast_bool: .asciz " cmp $0,%rax\n setne %al\n movzbq %al,%rax\n"
s_cast_to_f64: .asciz " cvtsi2sd %rax,%xmm0\n movq %xmm0,%rax\n"
s_cast_f64_bool: .asciz " movq %rax,%xmm0\n xor %ecx,%ecx\n movq %rcx,%xmm1\n ucomisd %xmm1,%xmm0\n setne %al\n setp %dl\n or %dl,%al\n movzbq %al,%rax\n"
s_cast_f64_i64: .asciz " movq %rax,%xmm0\n ucomisd %xmm0,%xmm0\n jp 9f\n movabs $4890909195324358656,%rcx\n movq %rcx,%xmm1\n ucomisd %xmm1,%xmm0\n jae 8f\n movabs $-4332462841530417152,%rcx\n movq %rcx,%xmm1\n ucomisd %xmm0,%xmm1\n ja 7f\n cvttsd2si %xmm0,%rax\n jmp 6f\n9: xor %eax,%eax\n jmp 6f\n8: movabs $9223372036854775807,%rax\n jmp 6f\n7: movabs $-9223372036854775808,%rax\n6:\n"
s_mov_slot_r10_pre: .asciz " mov -"
s_rbp_r10_nl: .asciz "(%rbp),%r10\n"
s_mov_vt_r10_pre: .asciz " mov "
s_vt_r10_post: .asciz "(%r10),%r10\n call *%r10\n"
s_comma_r10: .asciz ",%r10\n"; s_comma_r11: .asciz ",%r11\n"
s_vt_r11_post: .asciz "(%r11),%r11\n call *%r11\n"
s_Larm: .asciz ".Larm"; s_Lbody: .asciz ".Lbody"
s_mov_raxmem_rax: .asciz " mov (%rax),%rax\n"
s_comma_minus: .asciz ",-"
s_movq_dollar: .asciz " movq $"
s_cmpq0_minus: .asciz " cmpq $0,-"
s_rbp_je: .asciz "(%rbp)\n je "
s_Ldf: .asciz ".Ldf"
s_pn_lea_dropthunk: .asciz " lea .Ldropthunk"
s_pn_lea_deferthunk: .asciz " lea .Ldeferthunk"
s_pn_rip_rdi: .asciz "(%rip),%rdi\n"
s_pn_rbp_rsi: .asciz "(%rbp),%rsi\n"
s_pn_rbp_rdx: .asciz "(%rbp),%rdx\n"
s_pn_mov_rbp_rsi: .asciz " mov %rbp,%rsi\n xor %edx,%edx\n"
s_pn_call_push: .asciz " call __pir_cleanup_push\n mov %rax,-"
s_pn_call_remove: .asciz "(%rbp),%rdi\n call __pir_cleanup_remove\n"
s_pn_mov_minus: .asciz " mov -"
s_pn_Ldropthunk: .asciz ".Ldropthunk"
s_pn_Ldeferthunk: .asciz ".Ldeferthunk"
s_pn_Ldeferdone: .asciz ".Ldeferdone"
s_pn_Lcatch: .asciz ".Lcatch"
s_pn_Lcatchdone: .asciz ".Lcatchdone"
s_pn_jmp: .asciz " jmp "
s_pn_colon_nl: .asciz ":\n"
s_pn_thunk_pro: .asciz ":\n push %rbp\n mov %rdi,%rbp\n"
s_pn_thunk_epi: .asciz " pop %rbp\n ret\n"
s_pn_ret: .asciz " ret\n"
s_pn_push_rdi: .asciz " push %rdi\n"
s_pn_pop_rcx: .asciz " pop %rcx\n"
s_pn_panic_call: .asciz " mov %rax,%rdi\n call __pir_panic\n jmp .Ltrap101\n"
s_pn_zero_rax: .asciz " xor %eax,%eax\n"
s_pn_catch_call: .asciz " mov %rax,%rdi\n mov %rdx,%rsi\n lea "
s_pn_rip_rdx_call: .asciz "(%rip),%rdx\n call __pir_catch\n"
s_lea_minus: .asciz " lea -"
s_call_rax: .asciz " call *%rax\n"
s_mov_rax_rsi: .asciz " mov %rax,%rsi\n"
s_mov_rdx_rdi: .asciz " mov %rdx,%rdi\n"
s_mov_rax_rdi: .asciz " mov %rax,%rdi\n"
s_mov_rdx_rsi: .asciz " mov %rdx,%rsi\n"
s_mov_rcx_rdx: .asciz " mov %rcx,%rdx\n"
s_xor_edx: .asciz " xor %edx,%edx\n"
s_immend_rdi: .asciz ",%rdi\n"
s_mov_rdx_off_rcx: .asciz " mov %rdx,"
s_off_rcx_nl: .asciz "(%rcx)\n"
l_pir_alloc: .asciz "__pir_alloc"
l_pir_spawn: .asciz "__pir_spawn_task"
l_pir_join: .asciz "__pir_task_poll"
l_pir_ready: .asciz "__pir_ready_poll"
l_pir_sleep: .asciz "__pir_sleep_poll"
l_pir_yield: .asciz "__pir_yield_poll"
l_pir_tramp: .asciz "__pir_tramp"
l_pir_block_on: .asciz "__pir_block_on"
l_pir_block_task: .asciz "__pir_block_task"
s_a_state_rcx: .asciz " mov -104(%rbp),%rcx\n"
s_a_child: .asciz " mov %rax,8(%rcx)\n mov %rdx,16(%rcx)\n movq $"
s_a_child2: .asciz ",(%rcx)\n"
s_a_save1: .asciz " mov %r10,8352(%rcx)\n mov %r11,8360(%rcx)\n mov %r15,8368(%rcx)\n"
s_a_rest1: .asciz " mov 8352(%rcx),%r10\n mov 8360(%rcx),%r11\n mov 8368(%rcx),%r15\n"
s_a_movsd: .asciz " movsd "
s_a_xmm: .asciz "%xmm"
s_a_comma_off: .asciz ","
s_a_off_rcx: .asciz "(%rcx)\n"
s_a_resume: .asciz ".Laresume_"
s_a_ready: .asciz ".Laready_"
s_a_spill: .asciz ".Laspill_"
s_a_spilled: .asciz ".Laspilled_"
s_a_disp: .asciz ".Ladisp_"
s_a_init: .asciz ".Lainit_"
s_a_restore: .asciz ".Larestore_"
s_a_rested: .asciz ".Larested_"
s_a_poll: .asciz " mov 8(%rcx),%rax\n mov 16(%rcx),%rdi\n mov 24(%rcx),%rsi\n call *%rax\n test %rdx,%rdx\n jne "
s_a_pend1: .asciz " mov -104(%rbp),%rcx\n mov %rbx,8320(%rcx)\n mov %r12,8328(%rcx)\n mov %r13,8336(%rcx)\n mov %r14,8344(%rcx)\n lea -40(%rbp),%rdx\n sub %rsp,%rdx\n cmp $8192,%rdx\n ja .Ltrap101\n mov %rdx,32(%rcx)\n mov %rsp,%rsi\n lea 128(%rcx),%rdi\n mov %rdx,%r8\n shr $3,%r8\n"
s_a_pend2: .asciz ":\n test %r8,%r8\n je "
s_a_pend3: .asciz "\n mov (%rsi),%rax\n mov %rax,(%rdi)\n add $8,%rsi\n add $8,%rdi\n dec %r8\n jmp "
s_a_pend4: .asciz ":\n xor %eax,%eax\n xor %edx,%edx\n jmp "
s_a_colon_nl: .asciz ":\n"
s_a_jmp: .asciz " jmp "
s_a_disp_body: .asciz ":\n mov (%rdi),%rax\n test %rax,%rax\n je "
s_a_disp2: .asciz "\n mov %rdi,%r8\n mov 32(%r8),%rdx\n lea -40(%rbp),%rcx\n sub %rdx,%rcx\n mov %rcx,%rsp\n lea 128(%r8),%rsi\n mov %rcx,%rdi\n shr $3,%rdx\n"
s_a_disp3: .asciz ":\n test %rdx,%rdx\n je "
s_a_disp4: .asciz "\n mov (%rsi),%rax\n mov %rax,(%rdi)\n add $8,%rsi\n add $8,%rdi\n dec %rdx\n jmp "
s_a_disp5: .asciz ":\n mov 8320(%r8),%rbx\n mov 8328(%r8),%r12\n mov 8336(%r8),%r13\n mov 8344(%r8),%r14\n mov %r8,%rcx\n"
s_a_disp6: .asciz " mov (%r8),%rax\n"
s_a_cmp: .asciz " cmp $"
s_a_cmp2: .asciz ",%rax\n je "
s_a_trap: .asciz " jmp .Ltrap101\n"
s_a_prolog: .asciz " mov %rdi,-104(%rbp)\n mov %rsi,24(%rdi)\n"
s_a_env0: .asciz " movq $0,(%rcx)\n movq $0,8(%rcx)\n movq $0,16(%rcx)\n movq $0,24(%rcx)\n movq $0,32(%rcx)\n"
s_a_ready1: .asciz ":\n mov -104(%rbp),%rcx\n"
s_a_mov1_rdx: .asciz " mov $1,%rdx\n"
s_a_alloc16: .asciz " push %rax\n mov $16,%rdi\n call __pir_alloc\n pop %rcx\n mov %rcx,(%rax)\n mov %rax,%rdx\n"
s_a_sleep_state: .asciz " push %rax\n mov $48,%rdi\n call __pir_alloc\n pop %rcx\n movq $0,(%rax)\n mov %rcx,8(%rax)\n movq $0,16(%rax)\n movq $0,24(%rax)\n movq $0,32(%rax)\n mov %rax,%rdx\n"
s_a_yield_state: .asciz " mov $16,%rdi\n call __pir_alloc\n movq $0,(%rax)\n mov %rax,%rdx\n"
s_a_off_rdi_comma: .asciz "(%rdi),"
s_a_movsd_sp: .asciz " movsd "
s_underscore: .asciz "_"
s_a_off_rcx_xmm: .asciz "(%rcx),%xmm"

g_unsafe_fn: .asciz "unsafe fn __pir_cl_"
g_env_param: .asciz "(__pir_env: i64"
g_comma_sp: .asciz ", "
g_colon_sp: .asciz ": "
g_arrow: .asciz ") -> "
g_open: .asciz " {\n"
g_let: .asciz "let "
g_eq_load: .asciz " = load64(__pir_env, "
g_load_end: .asciz ");\n"
g_load_end_bool: .asciz ") != 0;\n"
g_close: .asciz "\n}\n"
g_i64: .asciz "i64"
g_bool: .asciz "bool"
g_f64: .asciz "f64"
g_bits_pre: .asciz " = bits_f64(load64(__pir_env, "
g_bits_end: .asciz "));\n"
g_cl_prefix: .asciz "__pir_cl_"
s_header: .asciz ".text\n.globl _start\n_start:\n mov (%rsp),%rax\n mov %rax,__argc(%rip)\n lea 8(%rsp),%rax\n mov %rax,__argv(%rip)\n call main\n mov %rax,%rdi\n mov $231,%rax\n syscall\n.section .bss\n__argc: .quad 0\n__argv: .quad 0\n__pir_cur: .quad 0\n__pir_end: .quad 0\n__pir_lock: .quad 0\n__pir_ready_head: .quad 0\n__pir_ready_tail: .quad 0\n__pir_ready_len: .quad 0\n__pir_timer_head: .quad 0\n__pir_exec_lock: .quad 0\n__pir_cleanup_head: .quad 0\n__pir_cleanup_lock: .quad 0\n__pir_handler_head: .quad 0\n__pir_handler_lock: .quad 0\n__pir_node_freelist: .quad 0\n__pir_node_cur: .quad 0\n__pir_node_end: .quad 0\n__runtime_cells: .quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.quad 0\n.text\n.Ltrap101:\n mov $101,%rdi\n mov $231,%rax\n syscall\n__pir_alloc:\n push %rbx\n push %r12\n mov %rdi,%rbx\n lea __pir_lock(%rip),%rdi\n mov $6,%rsi\n xor %rdx,%rdx\n xor %r10,%r10\n mov $202,%rax\n syscall\n mov __pir_cur(%rip),%r12\n mov __pir_end(%rip),%rax\n sub %r12,%rax\n cmp %rbx,%rax\n jae __pir_alloc_have\n xor %rdi,%rdi\n mov $12,%rax\n syscall\n mov %rax,%r12\n mov %r12,%rdi\n add %rbx,%rdi\n add $1048576,%rdi\n mov $12,%rax\n syscall\n cmp %rdi,%rax\n jb .Ltrap101\n mov %rax,__pir_end(%rip)\n__pir_alloc_have:\n mov %r12,%rax\n add %rbx,%r12\n mov %r12,__pir_cur(%rip)\n push %rax\n lea __pir_lock(%rip),%rdi\n mov $7,%rsi\n xor %rdx,%rdx\n xor %r10,%r10\n mov $202,%rax\n syscall\n pop %rax\n pop %r12\n pop %rbx\n ret\n__pir_lock_acq:\n mov $1,%rax\n lock xchg %rax,__pir_exec_lock(%rip)\n test %rax,%rax\n je .Lcllk1\n pause\n jmp __pir_lock_acq\n.Lcllk1:\n ret\n__pir_lock_rel:\n xor %eax,%eax\n mov %rax,__pir_exec_lock(%rip)\n ret\n__pir_wake:\n test %rdi,%rdi\n je .Lclw9\n push %rbx\n mov %rdi,%rbx\n call __pir_lock_acq\n cmpq $0,24(%rbx)\n jne .Lclw8\n cmpq $0,32(%rbx)\n jne .Lclw8\n movq $1,32(%rbx)\n movq $0,40(%rbx)\n mov __pir_ready_tail(%rip),%rax\n test %rax,%rax\n je .Lclw1\n mov %rbx,40(%rax)\n jmp .Lclw2\n.Lclw1:\n mov %rbx,__pir_ready_head(%rip)\n.Lclw2:\n mov %rbx,__pir_ready_tail(%rip)\n mov __pir_ready_len(%rip),%rax\n add $1,%rax\n mov %rax,__pir_ready_len(%rip)\n.Lclw8:\n call __pir_lock_rel\n pop %rbx\n.Lclw9:\n ret\n__pir_ready_poll:\n mov (%rdi),%rax\n mov $1,%rdx\n ret\n__pir_yield_poll:\n cmpq $0,(%rdi)\n jne .Lcly1\n movq $1,(%rdi)\n mov %rsi,%rdi\n call __pir_wake\n xor %eax,%eax\n xor %edx,%edx\n ret\n.Lcly1:\n xor %eax,%eax\n mov $1,%rdx\n ret\n__pir_now_ms:\n push %rbx\n sub $32,%rsp\n mov $1,%rdi\n mov %rsp,%rsi\n mov $228,%rax\n syscall\n mov (%rsp),%rbx\n imul $1000,%rbx\n mov 8(%rsp),%rax\n cqo\n mov $1000000,%rcx\n idiv %rcx\n add %rbx,%rax\n add $32,%rsp\n pop %rbx\n ret\n__pir_sleep_poll:\n push %rbx\n push %r12\n mov %rdi,%rbx\n mov %rsi,%r12\n cmpq $0,(%rbx)\n jne .Lclsl1\n call __pir_now_ms\n add 8(%rbx),%rax\n mov %rax,(%rbx)\n.Lclsl1:\n call __pir_now_ms\n cmp (%rbx),%rax\n jge .Lclsl9\n mov %r12,16(%rbx)\n cmpq $0,32(%rbx)\n jne .Lclsl8\n call __pir_lock_acq\n cmpq $0,32(%rbx)\n jne .Lclsl7\n mov __pir_timer_head(%rip),%rax\n mov %rax,24(%rbx)\n mov %rbx,__pir_timer_head(%rip)\n movq $1,32(%rbx)\n.Lclsl7:\n call __pir_lock_rel\n.Lclsl8:\n xor %eax,%eax\n xor %edx,%edx\n pop %r12\n pop %rbx\n ret\n.Lclsl9:\n mov 8(%rbx),%rax\n mov $1,%rdx\n pop %r12\n pop %rbx\n ret\n__pir_task_poll:\n cmpq $0,24(%rdi)\n je .Lcltp1\n mov 16(%rdi),%rax\n mov $1,%rdx\n ret\n.Lcltp1:\n push %rbx\n push %r12\n mov %rdi,%rbx\n mov %rsi,%r12\n call __pir_lock_acq\n cmpq $0,24(%rbx)\n jne .Lcltp9\n mov 56(%rbx),%rax\n.Lcltp2:\n test %rax,%rax\n je .Lcltp3\n cmp %r12,%rax\n je .Lcltp8\n mov 64(%rax),%rax\n jmp .Lcltp2\n.Lcltp3:\n mov 56(%rbx),%rax\n mov %rax,64(%r12)\n mov %r12,56(%rbx)\n.Lcltp8:\n call __pir_lock_rel\n xor %eax,%eax\n xor %edx,%edx\n pop %r12\n pop %rbx\n ret\n.Lcltp9:\n call __pir_lock_rel\n mov 16(%rbx),%rax\n mov $1,%rdx\n pop %r12\n pop %rbx\n ret\n__pir_spawn_task:\n push %rbx\n push %r12\n push %r13\n mov %rdi,%rbx\n mov %rsi,%r12\n mov $80,%rdi\n call __pir_alloc\n mov %rax,%r13\n mov %rbx,(%r13)\n mov %r12,8(%r13)\n movq $0,16(%r13)\n movq $0,24(%r13)\n movq $0,32(%r13)\n movq $0,40(%r13)\n movq $0,48(%r13)\n movq $0,56(%r13)\n movq $0,64(%r13)\n movq $0,72(%r13)\n mov %r13,%rdi\n call __pir_wake\n mov %r13,%rax\n pop %r13\n pop %r12\n pop %rbx\n ret\n__pir_exec_step:\n push %rbx\n push %r12\n push %r13\n call __pir_lock_acq\n mov __pir_ready_len(%rip),%r12\n.Lcles1:\n test %r12,%r12\n je .Lcles8\n mov __pir_ready_head(%rip),%rbx\n test %rbx,%rbx\n je .Lcles8\n mov 40(%rbx),%rax\n mov %rax,__pir_ready_head(%rip)\n test %rax,%rax\n jne .Lcles2\n mov %rax,__pir_ready_tail(%rip)\n.Lcles2:\n mov __pir_ready_len(%rip),%rax\n sub $1,%rax\n mov %rax,__pir_ready_len(%rip)\n movq $0,40(%rbx)\n cmpq $0,24(%rbx)\n jne .Lcles3\n cmpq $0,48(%rbx)\n jne .Lcles4\n jmp .Lcles5\n.Lcles3:\n movq $0,32(%rbx)\n sub $1,%r12\n jmp .Lcles1\n.Lcles4:\n mov __pir_ready_tail(%rip),%rax\n test %rax,%rax\n je .Lcles41\n mov %rbx,40(%rax)\n jmp .Lcles42\n.Lcles41:\n mov %rbx,__pir_ready_head(%rip)\n.Lcles42:\n mov %rbx,__pir_ready_tail(%rip)\n mov __pir_ready_len(%rip),%rax\n add $1,%rax\n mov %rax,__pir_ready_len(%rip)\n sub $1,%r12\n jmp .Lcles1\n.Lcles5:\n movq $0,32(%rbx)\n movq $1,48(%rbx)\n call __pir_lock_rel\n mov 8(%rbx),%rdi\n mov %rbx,%rsi\n mov (%rbx),%rax\n call *%rax\n movq $0,48(%rbx)\n test %rdx,%rdx\n je .Lcles9\n mov %rax,16(%rbx)\n movq $1,24(%rbx)\n call __pir_lock_acq\n mov 56(%rbx),%r13\n movq $0,56(%rbx)\n call __pir_lock_rel\n.Lcles6:\n test %r13,%r13\n je .Lcles9\n mov 64(%r13),%r12\n movq $0,64(%r13)\n mov %r13,%rdi\n call __pir_wake\n mov %r12,%r13\n jmp .Lcles6\n.Lcles8:\n call __pir_lock_rel\n xor %eax,%eax\n pop %r13\n pop %r12\n pop %rbx\n ret\n.Lcles9:\n mov $1,%rax\n pop %r13\n pop %r12\n pop %rbx\n ret\n__pir_timers_wake:\n push %rbx\n push %r12\n push %r13\n push %r14\n push %r15\n call __pir_now_ms\n mov %rax,%r12\n xor %r13,%r13\n mov $-1,%r14\n call __pir_lock_acq\n lea __pir_timer_head(%rip),%rbx\n.Lcltw1:\n mov (%rbx),%r15\n test %r15,%r15\n je .Lcltw5\n mov (%r15),%rax\n cmp %rax,%r12\n jge .Lcltw2\n cmp $-1,%r14\n je .Lcltw3\n cmp %rax,%r14\n jle .Lcltw4\n.Lcltw3:\n mov %rax,%r14\n.Lcltw4:\n lea 24(%r15),%rbx\n jmp .Lcltw1\n.Lcltw2:\n mov 24(%r15),%rax\n mov %rax,(%rbx)\n movq $0,32(%r15)\n mov %r13,24(%r15)\n mov %r15,%r13\n jmp .Lcltw1\n.Lcltw5:\n call __pir_lock_rel\n test %r13,%r13\n je .Lcltw6\n.Lcltw7:\n test %r13,%r13\n je .Lcltw9\n mov 24(%r13),%r15\n mov 16(%r13),%rdi\n call __pir_wake\n mov %r15,%r13\n jmp .Lcltw7\n.Lcltw6:\n cmp $-1,%r14\n je .Lcltw8\n mov %r14,%rax\n sub %r12,%rax\n cmp $0,%rax\n jle .Lcltw9\n sub $32,%rsp\n cqo\n mov $1000,%rcx\n idiv %rcx\n mov %rax,(%rsp)\n mov %rdx,%rax\n imul $1000000,%rax\n mov %rax,8(%rsp)\n mov %rsp,%rdi\n mov $0,%rsi\n mov $35,%rax\n syscall\n add $32,%rsp\n.Lcltw9:\n mov $1,%rax\n pop %r15\n pop %r14\n pop %r13\n pop %r12\n pop %rbx\n ret\n.Lcltw8:\n xor %eax,%eax\n pop %r15\n pop %r14\n pop %r13\n pop %r12\n pop %rbx\n ret\n__pir_block_task:\n push %rbx\n mov %rdi,%rbx\n.Lclbt1:\n cmpq $0,24(%rbx)\n jne .Lclbt9\n call __pir_exec_step\n test %rax,%rax\n jne .Lclbt1\n call __pir_timers_wake\n test %rax,%rax\n jne .Lclbt1\n jmp .Ltrap101\n.Lclbt9:\n mov 16(%rbx),%rax\n pop %rbx\n ret\n__pir_block_on:\n call __pir_spawn_task\n mov %rax,%rdi\n jmp __pir_block_task\n__pir_tramp0:\n mov %rdi,%rax\n jmp *%rax\n__pir_tramp1:\n mov %rdi,%rax\n mov %rsi,%rdi\n jmp *%rax\n__pir_tramp2:\n mov %rdi,%rax\n mov %rsi,%rdi\n mov %rdx,%rsi\n jmp *%rax\n__pir_tramp3:\n mov %rdi,%rax\n mov %rsi,%rdi\n mov %rdx,%rsi\n mov %rcx,%rdx\n jmp *%rax\n"
s_panic_runtime: .asciz "__pir_cl_acq:\n mov $1,%rax\n lock xchg %rax,__pir_cleanup_lock(%rip)\n test %rax,%rax\n je .Lpncl1\n pause\n jmp __pir_cl_acq\n.Lpncl1:\n ret\n__pir_cl_rel:\n xor %eax,%eax\n mov %rax,__pir_cleanup_lock(%rip)\n ret\n__pir_hl_acq:\n mov $1,%rax\n lock xchg %rax,__pir_handler_lock(%rip)\n test %rax,%rax\n je .Lpnhl1\n pause\n jmp __pir_hl_acq\n.Lpnhl1:\n ret\n__pir_hl_rel:\n xor %eax,%eax\n mov %rax,__pir_handler_lock(%rip)\n ret\n__pir_gettid:\n mov $186,%rax\n syscall\n ret\n__pir_node_alloc:\n mov __pir_node_freelist(%rip),%rax\n test %rax,%rax\n je .Lpnna1\n mov (%rax),%rcx\n mov %rcx,__pir_node_freelist(%rip)\n ret\n.Lpnna1:\n mov __pir_node_cur(%rip),%rax\n mov __pir_node_end(%rip),%rcx\n cmp %rcx,%rax\n jae .Lpnna3\n lea 48(%rax),%rcx\n mov %rcx,__pir_node_cur(%rip)\n ret\n.Lpnna3:\n push %rbx\n xor %edi,%edi\n mov $16777216,%rsi\n mov $3,%rdx\n mov $34,%r10\n mov $-1,%r8\n xor %r9,%r9\n mov $9,%rax\n syscall\n cmp $0,%rax\n jl .Lpnna9\n mov %rax,%rbx\n lea 48(%rax),%rcx\n mov %rcx,__pir_node_cur(%rip)\n lea 16777216(%rax),%rcx\n mov %rcx,__pir_node_end(%rip)\n mov %rbx,%rax\n pop %rbx\n ret\n.Lpnna9:\n jmp .Ltrap101\n__pir_node_free:\n mov __pir_node_freelist(%rip),%rax\n mov %rax,(%rdi)\n mov %rdi,__pir_node_freelist(%rip)\n ret\n__pir_cleanup_push:\n push %rbx\n push %r12\n push %r13\n push %r14\n mov %rdi,%r12\n mov %rsi,%r13\n mov %rdx,%r14\n call __pir_gettid\n mov %rax,%rbx\n call __pir_cl_acq\n push %rbx\n call __pir_node_alloc\n pop %rbx\n mov %rax,%rcx\n mov %rbx,32(%rcx)\n mov %r12,8(%rcx)\n mov %r13,16(%rcx)\n mov %r14,24(%rcx)\n xor %eax,%eax\n test %r14,%r14\n je .Lpnpush1\n mov $1,%rax\n.Lpnpush1:\n mov %rax,40(%rcx)\n mov __pir_cleanup_head(%rip),%rax\n mov %rax,(%rcx)\n mov %rcx,__pir_cleanup_head(%rip)\n mov %rcx,%rbx\n call __pir_cl_rel\n mov %rbx,%rax\n pop %r14\n pop %r13\n pop %r12\n pop %rbx\n ret\n__pir_cleanup_marker:\n push %rbx\n call __pir_gettid\n mov %rax,%rbx\n call __pir_cl_acq\n push %rbx\n call __pir_node_alloc\n pop %rbx\n mov %rax,%rcx\n mov %rbx,32(%rcx)\n movq $0,8(%rcx)\n movq $0,16(%rcx)\n movq $0,24(%rcx)\n movq $2,40(%rcx)\n mov __pir_cleanup_head(%rip),%rax\n mov %rax,(%rcx)\n mov %rcx,__pir_cleanup_head(%rip)\n mov %rcx,%rbx\n call __pir_cl_rel\n mov %rbx,%rax\n pop %rbx\n ret\n__pir_cleanup_remove:\n push %rbx\n push %r12\n mov %rdi,%rbx\n call __pir_cl_acq\n lea __pir_cleanup_head(%rip),%r12\n.Lpnrm1:\n mov (%r12),%rax\n test %rax,%rax\n je .Lpnrm9\n cmp %rbx,%rax\n je .Lpnrm2\n mov %rax,%r12\n jmp .Lpnrm1\n.Lpnrm2:\n mov (%rbx),%rax\n mov %rax,(%r12)\n mov %rbx,%rdi\n call __pir_node_free\n.Lpnrm9:\n call __pir_cl_rel\n pop %r12\n pop %rbx\n ret\n__pir_handler_remove:\n push %rbx\n push %r12\n mov %rdi,%rbx\n call __pir_hl_acq\n lea __pir_handler_head(%rip),%r12\n.Lpnhr1:\n mov (%r12),%rax\n test %rax,%rax\n je .Lpnhr9\n cmp %rbx,%rax\n je .Lpnhr2\n mov %rax,%r12\n jmp .Lpnhr1\n.Lpnhr2:\n mov (%rbx),%rax\n mov %rax,(%r12)\n.Lpnhr9:\n call __pir_hl_rel\n pop %r12\n pop %rbx\n ret\n__pir_catch:\n push %rbp\n mov %rsp,%rbp\n push %rbx\n push %r12\n push %r13\n push %r14\n push %r15\n sub $160,%rsp\n lea 64(%rsp),%rbx\n mov %rdi,%r12\n mov %rsi,%r13\n mov %rdx,72(%rbx)\n lea 16(%rbp),%rax\n mov %rax,16(%rbx)\n mov (%rbp),%rax\n mov %rax,24(%rbx)\n mov -8(%rbp),%rax\n mov %rax,32(%rbx)\n mov -16(%rbp),%rax\n mov %rax,40(%rbx)\n mov -24(%rbp),%rax\n mov %rax,48(%rbx)\n mov -32(%rbp),%rax\n mov %rax,56(%rbx)\n mov -40(%rbp),%rax\n mov %rax,64(%rbx)\n movq $0,80(%rbx)\n call __pir_gettid\n mov %rax,8(%rbx)\n call __pir_hl_acq\n mov __pir_handler_head(%rip),%rax\n mov %rax,(%rbx)\n mov %rbx,__pir_handler_head(%rip)\n call __pir_hl_rel\n call __pir_cleanup_marker\n mov %rax,(%rsp)\n mov %r13,%rdi\n call *%r12\n mov %rax,%r12\n mov (%rsp),%rdi\n call __pir_cleanup_remove\n mov %rbx,%rdi\n call __pir_handler_remove\n mov %r12,%rax\n xor %edx,%edx\n add $160,%rsp\n pop %r15\n pop %r14\n pop %r13\n pop %r12\n pop %rbx\n pop %rbp\n ret\n__pir_panic_write:\n mov $1,%rax\n mov $2,%rdi\n syscall\n ret\n__pir_panic_print:\n push %rbx\n push %r12\n sub $64,%rsp\n mov %rdi,%rbx\n lea .Lpnmsg_en(%rip),%rsi\n mov $11,%rdx\n call __pir_panic_write\n mov %rbx,%rdi\n call __pir_panic_num\n lea .Lpnmsg_bn(%rip),%rsi\n mov $28,%rdx\n call __pir_panic_write\n mov %rbx,%rdi\n call __pir_panic_num\n lea .Lpnmsg_bl(%rip),%rsi\n mov $18,%rdx\n call __pir_panic_write\n mov %rbx,%rdi\n call __pir_panic_num\n lea .Lpnmsg_nl(%rip),%rsi\n mov $1,%rdx\n call __pir_panic_write\n add $64,%rsp\n pop %r12\n pop %rbx\n ret\n__pir_panic_num:\n push %rbx\n sub $48,%rsp\n mov %rdi,%rax\n lea 48(%rsp),%rbx\n test %rax,%rax\n jns .Lpnn1\n neg %rax\n.Lpnn1:\n mov $10,%rcx\n.Lpnn2:\n xor %edx,%edx\n div %rcx\n add $48,%rdx\n dec %rbx\n mov %dl,(%rbx)\n test %rax,%rax\n jne .Lpnn2\n cmpq $0,%rdi\n jge .Lpnn3\n dec %rbx\n mov $45,%dl\n mov %dl,(%rbx)\n.Lpnn3:\n lea 48(%rsp),%rdx\n sub %rbx,%rdx\n mov %rbx,%rsi\n call __pir_panic_write\n add $48,%rsp\n pop %rbx\n ret\n__pir_panic:\n sub $128,%rsp\n mov %rdi,96(%rsp)\n call __pir_panic_print\n call __pir_gettid\n mov %rax,104(%rsp)\n call __pir_hl_acq\n mov __pir_handler_head(%rip),%rax\n.Lpnpf1:\n test %rax,%rax\n je .Lpnpf9\n mov 104(%rsp),%rcx\n cmp %rcx,8(%rax)\n je .Lpnpf2\n mov (%rax),%rax\n jmp .Lpnpf1\n.Lpnpf2:\n cmpq $0,80(%rax)\n jne .Lpnpabort\n movq $1,80(%rax)\n mov %rax,112(%rsp)\n call __pir_hl_rel\n jmp .Lpnpunwind\n.Lpnpf9:\n call __pir_hl_rel\n movq $0,(%rsp)\n mov 104(%rsp),%rax\n mov %rax,8(%rsp)\n movq $1,80(%rsp)\n movq $0,112(%rsp)\n call __pir_hl_acq\n mov __pir_handler_head(%rip),%rcx\n mov %rcx,(%rsp)\n mov %rsp,%rcx\n mov %rcx,__pir_handler_head(%rip)\n call __pir_hl_rel\n.Lpnpunwind:\n.Lpnpu1:\n call __pir_cl_acq\n lea __pir_cleanup_head(%rip),%rcx\n.Lpnpu2:\n mov (%rcx),%rax\n test %rax,%rax\n je .Lpnpudone\n mov 104(%rsp),%rdx\n cmp %rdx,32(%rax)\n jne .Lpnpunext\n mov (%rax),%rdx\n mov %rdx,(%rcx)\n mov %rax,120(%rsp)\n call __pir_cl_rel\n mov 120(%rsp),%rax\n cmpq $2,40(%rax)\n je .Lpnpumarker\n cmpq $1,40(%rax)\n je .Lpnpudrop\n mov 16(%rax),%rdi\n mov 8(%rax),%rax\n call *%rax\n jmp .Lpnpufree\n.Lpnpudrop:\n mov 120(%rsp),%rax\n mov 24(%rax),%rcx\n cmpq $0,(%rcx)\n je .Lpnpufree\n movq $0,(%rcx)\n mov 16(%rax),%rdi\n mov 8(%rax),%rax\n call *%rax\n.Lpnpufree:\n call __pir_cl_acq\n mov 120(%rsp),%rdi\n call __pir_node_free\n call __pir_cl_rel\n jmp .Lpnpu1\n.Lpnpunext:\n mov %rax,%rcx\n jmp .Lpnpu2\n.Lpnpumarker:\n call __pir_cl_acq\n mov 120(%rsp),%rdi\n call __pir_node_free\n call __pir_cl_rel\n cmpq $0,112(%rsp)\n je .Lpnpu1\n jmp .Lpnpudone2\n.Lpnpudone:\n call __pir_cl_rel\n.Lpnpudone2:\n cmpq $0,112(%rsp)\n je .Lpnpuexit\n mov 112(%rsp),%rdi\n call __pir_handler_remove\n mov 112(%rsp),%rcx\n mov 96(%rsp),%rax\n mov 72(%rcx),%r8\n mov 16(%rcx),%rdx\n mov 24(%rcx),%rbp\n mov 40(%rcx),%r12\n mov 48(%rcx),%r13\n mov 56(%rcx),%r14\n mov 64(%rcx),%r15\n mov 32(%rcx),%rbx\n mov %rdx,%rsp\n mov $1,%rdx\n jmp *%r8\n.Lpnpuexit:\n mov $101,%rdi\n mov $231,%rax\n syscall\n.Lpnpabort:\n call __pir_hl_rel\n mov $101,%rdi\n mov $231,%rax\n syscall\n.section .rodata\n.Lpnmsg_en:\n .byte 69,78,58,32,112,97,110,105,99,58,32\n.Lpnmsg_bn:\n .byte 10,66,78,58,32,224,166,170,224,167,141,224,166,175,224,166,190,224,166,168,224,166,191,224,166,149,58,32\n.Lpnmsg_bl:\n .byte 10,66,97,110,103,108,105,115,104,58,32,112,97,110,105,107,58,32\n.Lpnmsg_nl:\n .byte 10\n.text\n"
s_colon: .asciz ":\n"
s_align: .asciz ".p2align 4\n"
s_nl: .asciz "\n"
s_nl_jo: .asciz "\n jo .Ltrap101\n"
s_fn: .asciz "fn_"
s_main: .asciz "main"
s_prolog: .asciz " push %rbp\n mov %rsp,%rbp\n push %rbx\n push %r12\n push %r13\n push %r14\n push %r15\n sub $4088,%rsp\n# frame pad pad pad pad pad pad pad pad\n"
s_rax_rdx_end: .asciz "(%rax),%rdx\n"
s_rax_r8_end: .asciz "(%rax),%r8\n"; s_mov_r8: .asciz " mov %r8,"
s_mov_r10_slot: .asciz " mov %r10,"
s_lea_slot_rax: .asciz " lea -"
s_cmpimm_rcx_disp: .asciz " cmpq $"
s_rcx_disp_nl: .asciz "(%rcx)\n"; s_comma_rcx_disp: .asciz ","
s_rcx_no_nl: .asciz "(%rcx)"
s_mov_rcx_slot: .asciz " mov %rcx,"
s_mov_slot_rcx: .asciz " mov -"
s_mov_rcx_rax: .asciz " mov %rcx,%rax\n"
s_mov_8rax_rdx: .asciz " mov 8(%rax),%rdx\n"
s_rbp_r10: .asciz "(%rbp),%r10\n"
s_restore_all: .asciz " mov -8(%rbp),%rbx\n mov -16(%rbp),%r12\n mov -24(%rbp),%r13\n mov -32(%rbp),%r14\n mov -40(%rbp),%r15\n leave\n ret\n"
s_ret: .asciz " mov -8(%rbp),%rbx\n mov -16(%rbp),%r12\n mov -24(%rbp),%r13\n mov -32(%rbp),%r14\n mov -40(%rbp),%r15\n leave\n ret\n"
s_mov: .asciz " mov "
s_minus: .asciz "-"
s_rbp: .asciz "(%rbp)"
s_comma: .asciz ","
s_comma_rax: .asciz ",%rax\n"
s_comma_rax_jo: .asciz ",%rax\n jo .Ltrap101\n"
s_movstore2: .asciz " mov %rax,"
s_comma_slot: .asciz ",-"
s_rbp_nl: .asciz "(%rbp)\n"
s_rbp_rax: .asciz "(%rbp),%rax\n"
s_movstore: .asciz " mov %rax,-"
s_movload: .asciz " mov -"
s_push: .asciz " push %rax\n"
s_push_rdx: .asciz " push %rdx\n"
s_pop_rdx: .asciz " pop %rdx\n"
s_pop_rax: .asciz " pop %rax\n"; s_pop_pre: .asciz " pop "
s_pop: .asciz " pop "
s_poprcx: .asciz " mov %rax,%rcx\n pop %rax\n"
s_add: .asciz " add %rcx,%rax\n jo .Ltrap101\n"
s_sub: .asciz " sub %rcx,%rax\n jo .Ltrap101\n"
s_imul: .asciz " imul %rcx,%rax\n jo .Ltrap101\n"
s_add_nojo: .asciz " add %rcx,%rax\n"
s_sub_nojo: .asciz " sub %rcx,%rax\n"
s_imul_nojo: .asciz " imul %rcx,%rax\n"
s_div: .asciz "test %rcx,%rcx;je .Ltrap101;cmp $-1,%rcx;jne 9f;movabs $-9223372036854775808,%rdx;cmp %rdx,%rax;je .Ltrap101;9:movslq %eax,%rdx;cmp %rdx,%rax;jne 2f;movslq %ecx,%rdx;cmp %rdx,%rcx;jne 2f;cltd;idiv %ecx;movslq %eax,%rax;jmp 3f;2:cqo;idiv %rcx;3:\n"
s_mod: .asciz "test %rcx,%rcx;je .Ltrap101;cmp $-1,%rcx;jne 9f;movabs $-9223372036854775808,%rdx;cmp %rdx,%rax;je .Ltrap101;9:movslq %eax,%rdx;cmp %rdx,%rax;jne 2f;movslq %ecx,%rdx;cmp %rdx,%rcx;jne 2f;cltd;idiv %ecx;movslq %edx,%rax;jmp 3f;2:cqo;idiv %rcx;mov %rdx,%rax;3:\n"
s_cmp: .asciz " mov %rax,%rcx\n pop %rax\n cmp %rcx,%rax\n"
s_fcmp: .asciz " mov %rax,%rcx\n pop %rax\n movq %rax,%xmm0\n movq %rcx,%xmm1\n ucomisd %xmm1,%xmm0\n"
s_fadd: .asciz " movq %rax,%xmm0\n movq %rcx,%xmm1\n addsd %xmm1,%xmm0\n movq %xmm0,%rax\n"
s_fsub: .asciz " movq %rax,%xmm0\n movq %rcx,%xmm1\n subsd %xmm1,%xmm0\n movq %xmm0,%rax\n"
s_fmul: .asciz " movq %rax,%xmm0\n movq %rcx,%xmm1\n mulsd %xmm1,%xmm0\n movq %xmm0,%rax\n"
s_fdiv: .asciz " movq %rax,%xmm0\n movq %rcx,%xmm1\n divsd %xmm1,%xmm0\n movq %xmm0,%rax\n"
s_fneg: .asciz " movabs $-9223372036854775808,%rcx\n xor %rcx,%rax\n"
s_xmm: .asciz "%xmm"; s_movsd: .asciz " movsd "; s_movq: .asciz " movq "
s_addsd: .asciz " addsd "; s_subsd: .asciz " subsd "
s_mulsd: .asciz " mulsd "; s_divsd: .asciz " divsd "
s_ucomisd: .asciz " ucomisd "; s_xorpd: .asciz " xorpd "
s_cvtsi2sd: .asciz " cvtsi2sd %rax,"
s_sub_rsp: .asciz " sub $"; s_add_rsp: .asciz " add $"
s_rsp_nl2: .asciz ",%rsp\n"; s_rsp_mem_nl: .asciz "(%rsp)\n"
s_rax_comma: .asciz "%rax,"; s_rsp_mem_comma: .asciz "(%rsp),"
s_jp: .asciz " jp "; s_jnp: .asciz " jnp "
s_ja: .asciz " ja "; s_jbe: .asciz " jbe "
s_Lfskip: .asciz ".Lfskip"
s_lea8_rsp: .asciz " lea 8(%rsp),%rsp\n"
s_movq_rcx_pre: .asciz " movq %rcx,"
s_fsete: .asciz " sete %al\n setnp %dl\n and %dl,%al\n movzbq %al,%rax\n"
s_fsetne: .asciz " setne %al\n setp %dl\n or %dl,%al\n movzbq %al,%rax\n"
s_fsetb: .asciz " setb %al\n setnp %dl\n and %dl,%al\n movzbq %al,%rax\n"
s_fsetbe: .asciz " setbe %al\n setnp %dl\n and %dl,%al\n movzbq %al,%rax\n"
s_fseta: .asciz " seta %al\n movzbq %al,%rax\n"
s_fsetae: .asciz " setae %al\n movzbq %al,%rax\n"
s_setb: .asciz " setb %al\n"; s_setbe: .asciz " setbe %al\n"
s_seta: .asciz " seta %al\n"; s_setae: .asciz " setae %al\n"
s_ptr_sub: .asciz " sub %rax,%rcx\n jo .Ltrap101\n mov %rcx,%rax\n"
s_ptr_diff1: .asciz " sub %rax,%rcx\n jo .Ltrap101\n mov %rcx,%rax\n cqo\n mov $"
s_ptr_diff2: .asciz ",%rcx\n idiv %rcx\n"
s_sete: .asciz " sete %al\n"; s_setne: .asciz " setne %al\n"
s_setl: .asciz " setl %al\n"; s_setle: .asciz " setle %al\n"
s_setg: .asciz " setg %al\n"; s_setge: .asciz " setge %al\n"
s_movzb: .asciz " movzbq %al,%rax\n"
s_addpre: .asciz " add "; s_subpre: .asciz " sub "; s_imulpre: .asciz " imul "; s_cmppre: .asciz " cmp "
s_addimm: .asciz " add $"; s_subimm: .asciz " sub $"
s_addqimm: .asciz " addq $"; s_subqimm: .asciz " subq $"; s_imulimm: .asciz " imul $"; s_cmpimm: .asciz " cmpq $"
s_comma_rcx: .asciz ",%rcx\n"
s_movimm_rcx: .asciz " mov $"; s_immend_rcx: .asciz ",%rcx\n"
s_movabs_rcx: .asciz " movabs $"
s_mov_rax_rdx: .asciz " mov %rax,%rdx\n"
s_Lmod: .asciz ".Lmod"; s_Lmodend: .asciz ".Lmodend"
s_modfast1: .asciz " lea -1(%rcx),%rdx\n test %rdx,%rcx\n jne "
s_modfast2: .asciz "\n test %rax,%rax\n js "
s_modfast3: .asciz "\n and %rdx,%rax\n jmp "
s_colon_nl: .asciz ":\n"
s_shr_imm: .asciz " shr $"
s_sub_rax_rdx: .asciz " sub %rax,%rdx\n"
s_add_rcx: .asciz " add %rcx,%rax\n jo .Ltrap101\n"; s_sub_rcx: .asciz " sub %rcx,%rax\n jo .Ltrap101\n"
s_imul_rcx: .asciz " imul %rcx,%rax\n jo .Ltrap101\n"; s_cmp_rcx: .asciz " cmp %rcx,%rax\n"
s_add_rcx_nojo: .asciz " add %rcx,%rax\n"; s_sub_rcx_nojo: .asciz " sub %rcx,%rax\n"
s_imul_rcx_nojo: .asciz " imul %rcx,%rax\n"
s_rcx_only: .asciz "%rcx"
s_mov_r15: .asciz " mov %rax,%r15\n"
s_add_r15: .asciz " add %r15,%rax\n jo .Ltrap101\n"
s_sub_r15: .asciz " sub %rax,%r15\n jo .Ltrap101\n mov %r15,%rax\n"
s_imul_r15: .asciz " imul %r15,%rax\n jo .Ltrap101\n"
s_add_r15_nojo: .asciz " add %r15,%rax\n"
s_sub_r15_nojo: .asciz " sub %rax,%r15\n mov %r15,%rax\n"
s_imul_r15_nojo: .asciz " imul %r15,%rax\n"
s_div_r15: .asciz " mov %rax,%rcx\n mov %r15,%rax\ntest %rcx,%rcx;je .Ltrap101;cmp $-1,%rcx;jne 9f;movabs $-9223372036854775808,%rdx;cmp %rdx,%rax;je .Ltrap101;9:movslq %eax,%rdx;cmp %rdx,%rax;jne 2f;movslq %ecx,%rdx;cmp %rdx,%rcx;jne 2f;cltd;idiv %ecx;movslq %eax,%rax;jmp 3f;2:cqo;idiv %rcx;3:\n"
s_mod_r15: .asciz " mov %rax,%rcx\n mov %r15,%rax\ntest %rcx,%rcx;je .Ltrap101;cmp $-1,%rcx;jne 9f;movabs $-9223372036854775808,%rdx;cmp %rdx,%rax;je .Ltrap101;9:movslq %eax,%rdx;cmp %rdx,%rax;jne 2f;movslq %ecx,%rdx;cmp %rdx,%rcx;jne 2f;cltd;idiv %ecx;movslq %edx,%rax;jmp 3f;2:cqo;idiv %rcx;mov %rdx,%rax;3:\n"
s_cmp_r15: .asciz " cmp %rax,%r15\n"
s_lea: .asciz " lea "; s_lparen: .asciz "("; s_rparen_rax: .asciz "),%rax\n"; s_rparen: .asciz "),"; s_rparen_only: .asciz ")"
s_add8_rsp: .asciz " add $8,%rsp\n"; s_sub8_rsp: .asciz " sub $8,%rsp\n"
s_pop_r15: .asciz " pop %r15\n"; s_popsp: .asciz " pop "; s_ret_only: .asciz " ret\n"
s_push_r10: .asciz " push %r10\n"; s_push_r11: .asciz " push %r11\n"
s_pop_r10: .asciz " pop %r10\n"; s_pop_r11: .asciz " pop %r11\n"
s_je: .asciz " je "; s_jne: .asciz " jne "; s_jl: .asciz " jl "
s_cmovb: .asciz " cmovb "; s_cmovbe: .asciz " cmovbe "
s_cmova: .asciz " cmova "; s_cmovae: .asciz " cmovae "
s_cmove: .asciz " cmove "; s_cmovne: .asciz " cmovne "; s_cmovl: .asciz " cmovl "
s_cmovle: .asciz " cmovle "; s_cmovg: .asciz " cmovg "; s_cmovge: .asciz " cmovge "
s_testjne: .asciz " test %rax,%rax\n jne "
s_test_rax: .asciz " test %rax,%rax\n"
s_jle: .asciz " jle "; s_jg: .asciz " jg "; s_jge: .asciz " jge "
s_neg: .asciz " neg %rax\n jo .Ltrap101\n"
s_neg_nojo: .asciz " neg %rax\n"
s_not: .asciz " test %rax,%rax\n sete %al\n movzbq %al,%rax\n"
s_one: .asciz " mov $1,%rax\n"; s_zero: .asciz " xor %eax,%eax\n"
s_movimm: .asciz " mov $"
s_immend: .asciz ",%rax\n"
s_call: .asciz " call "
s_testje: .asciz " test %rax,%rax\n je "
s_jmp: .asciz " jmp "
s_Lelse: .asciz ".Lelse"; s_Lend: .asciz ".Lend"; s_Lloop: .asciz ".Lloop"; s_Lret: .asciz ".Lret"; s_Liret: .asciz ".Liret"; s_Lcont: .asciz ".Lcont"
s_prolog_head: .asciz " push %rbp\n mov %rsp,%rbp\n"
s_pushsp: .asciz " push "
s_push_r15: .asciz " push %r15\n"
s_subframe: .asciz " sub $"
s_rsp_nl: .asciz ",%rsp\n"
s_hash: .asciz "#"; s_space: .asciz " "
s_xor_eax: .asciz " xor %eax,%eax\n"
s_mainconv: .asciz " test %rdx,%rdx\n je 9f\n mov $101,%rax\n9:\n"
s_movq0: .asciz " movq $0,"
s_mov_minus: .asciz " mov -"
s_rbp_comma: .asciz "(%rbp),"
s_rbp_r15: .asciz "(%rbp),%r15\n"
s_leave_ret: .asciz " leave\n ret\n"
r_rdi: .asciz "%rdi"; r_rsi: .asciz "%rsi"; r_rdx: .asciz "%rdx"
r_rcx: .asciz "%rcx"; r_r8: .asciz "%r8"; r_r9: .asciz "%r9"
argregs: .quad r_rdi,r_rsi,r_rdx,r_rcx,r_r8,r_r9
v_rbx: .asciz "%rbx"; v_r12: .asciz "%r12"; v_r13: .asciz "%r13"; v_r14: .asciz "%r14"
v_r10: .asciz "%r10"; v_r11: .asciz "%r11"
varregs: .quad v_rbx,v_r12,v_r13,v_r14,v_r10,v_r11
s46_lo_tab: .quad -128,-32768,-2147483648,0,0,0,0,0,-9223372036854775808,0
s46_hi_tab: .quad 127,32767,2147483647,255,65535,4294967295,0,0,9223372036854775807,1114111
s46s_movabs_rcx: .asciz " movabs $"
s46s_range_cmp: .asciz ",%rcx\n cmp %rcx,%rax\n ja .Ltrap101\n"
s46s_char_surr: .asciz " mov %rax,%rcx\n sub $55296,%rcx\n cmp $2047,%rcx\n jbe .Ltrap101\n"
s46s_tr38: .asciz " movsbq %al,%rax\n"
s46s_tr39: .asciz " movswq %ax,%rax\n"
s46s_tr40: .asciz " movslq %eax,%rax\n"
s46s_tr41: .asciz " movzbq %al,%rax\n"
s46s_tr42: .asciz " movzwq %ax,%rax\n"
s46s_tr43: .asciz " mov %eax,%eax\n"
s46s_tr48: .asciz " movq %rax,%xmm0\n cvtsd2ss %xmm0,%xmm0\n movd %xmm0,%eax\n"
s46s_add: .asciz " add %rcx,%rax\n"
s46s_sub: .asciz " sub %rcx,%rax\n"
s46s_imul: .asciz " imul %rcx,%rax\n jo .Ltrap101\n"
s46s_umul: .asciz " mul %rcx\n test %rdx,%rdx\n jne .Ltrap101\n"
s46s_jc: .asciz " jc .Ltrap101\n"
s46s_jo: .asciz " jo .Ltrap101\n"
s46s_test_rcx: .asciz " test %rcx,%rcx\n je .Ltrap101\n"
s46s_sdiv_pre: .asciz " cmp $-1,%rcx\n jne 8f\n movabs $-9223372036854775808,%r8\n cmp %r8,%rax\n je .Ltrap101\n8: cqo\n"
s46s_idiv: .asciz " idiv %rcx\n"
s46s_idiv_mod: .asciz " idiv %rcx\n mov %rdx,%rax\n"
s46s_udiv_pre: .asciz " xor %edx,%edx\n"
s46s_udiv: .asciz " div %rcx\n"
s46s_udiv_mod: .asciz " div %rcx\n mov %rdx,%rax\n"
s46s_f32_pre: .asciz " movq %rax,%xmm0\n movq %rcx,%xmm1\n"
s46s_addss: .asciz " addss %xmm1,%xmm0\n"
s46s_subss: .asciz " subss %xmm1,%xmm0\n"
s46s_mulss: .asciz " mulss %xmm1,%xmm0\n"
s46s_divss: .asciz " divss %xmm1,%xmm0\n"
s46s_f32_post: .asciz " movd %xmm0,%eax\n"
s46s_cmp: .asciz " cmp %rcx,%rax\n"
s46s_sete: .asciz " sete %al\n"
s46s_setne: .asciz " setne %al\n"
s46s_setl: .asciz " setl %al\n"
s46s_setle: .asciz " setle %al\n"
s46s_setg: .asciz " setg %al\n"
s46s_setge: .asciz " setge %al\n"
s46s_setb: .asciz " setb %al\n"
s46s_setbe: .asciz " setbe %al\n"
s46s_seta: .asciz " seta %al\n"
s46s_setae: .asciz " setae %al\n"
s46s_movzb: .asciz " movzbq %al,%rax\n"
s46s_f32_cmp_pre: .asciz " movq %rax,%xmm0\n movq %rcx,%xmm1\n ucomiss %xmm1,%xmm0\n"
s46s_f32_eq: .asciz " sete %al\n setnp %cl\n and %cl,%al\n"
s46s_f32_ne: .asciz " setne %al\n setp %cl\n or %cl,%al\n"
s46s_f32_lt: .asciz " setb %al\n setnp %cl\n and %cl,%al\n"
s46s_f32_le: .asciz " setbe %al\n setnp %cl\n and %cl,%al\n"
s46s_push_rax: .asciz " push %rax\n"
s46s_pop_rax: .asciz " pop %rax\n"
s46s_lea_slot_pre: .asciz " lea "
s46s_comma_rdx: .asciz ",%rdx\n"
s46s_movdqu_rax: .asciz " movdqu (%rax),%xmm0\n"
s46s_movdqu_rax16: .asciz " movdqu 16(%rax),%xmm0\n"
s46s_movdqu_rcx1: .asciz " movdqu (%rcx),%xmm1\n"
s46s_movdqu_rcx1_16: .asciz " movdqu 16(%rcx),%xmm1\n"
s46s_movdqu_store: .asciz " movdqu %xmm0,(%rdx)\n"
s46s_movdqu_store16: .asciz " movdqu %xmm0,16(%rdx)\n"
s46s_addpd: .asciz " addpd %xmm1,%xmm0\n"
s46s_subpd: .asciz " subpd %xmm1,%xmm0\n"
s46s_mulpd: .asciz " mulpd %xmm1,%xmm0\n"
s46s_divpd: .asciz " divpd %xmm1,%xmm0\n"
s46s_paddq: .asciz " paddq %xmm1,%xmm0\n"
s46s_psubq: .asciz " psubq %xmm1,%xmm0\n"
s46s_mov_off_rax_r8: .asciz " mov "
s46s_rax_r8_end: .asciz "(%rax),%r8\n"
s46s_imul_off_rcx_r8: .asciz " imul "
s46s_rcx_r8_jo: .asciz "(%rcx),%r8\n jo .Ltrap101\n"
s46s_mov_r8_off_rdx: .asciz " mov %r8,"
s46s_rdx_end: .asciz "(%rdx)\n"
s46s_f32_neg: .asciz " mov $-2147483648,%ecx\n xor %ecx,%eax\n"
s46s_widen32: .asciz " movq %rax,%xmm0\n cvtss2sd %xmm0,%xmm0\n movq %xmm0,%rax\n"
s46s_cvtsi2ss: .asciz " cvtsi2ss %rax,%xmm0\n movd %xmm0,%eax\n"
s46s_u64_f64: .asciz " mov %rax,%rcx\n shr $1,%rax\n and $1,%ecx\n or %rcx,%rax\n cvtsi2sd %rax,%xmm0\n addsd %xmm0,%xmm0\n movq %xmm0,%rax\n"
s46s_f64_u64: .asciz " movq %rax,%xmm0\n ucomisd %xmm0,%xmm0\n jp 9f\n movabs $4895412794951729152,%rcx\n movq %rcx,%xmm1\n ucomisd %xmm1,%xmm0\n jae 7f\n movabs $4890909195324358656,%rcx\n movq %rcx,%xmm1\n ucomisd %xmm1,%xmm0\n jae 8f\n xor %ecx,%ecx\n movq %rcx,%xmm1\n ucomisd %xmm1,%xmm0\n jbe 9f\n cvttsd2si %xmm0,%rax\n jmp 6f\n8: subsd %xmm1,%xmm0\n cvttsd2si %xmm0,%rax\n movabs $-9223372036854775808,%rcx\n xor %rcx,%rax\n jmp 6f\n7: mov $-1,%rax\n jmp 6f\n9: xor %eax,%eax\n6:\n"
s46s_mov_8rax_rax: .asciz " mov 8(%rax),%rax\n"
s46s_mov_rax_rcx: .asciz " mov %rax,%rcx\n"
s46s_pop_rcx: .asciz " pop %rcx\n"
s46s_cmp_rcx_rax: .asciz " cmp %rcx,%rax\n jae .Ltrap101\n"
s46s_char_of: .asciz "char_of("
s46s_rparen: .asciz ")"
s46s_vec0: .asciz "Vec"
s46s_vec1: .asciz "vektor"
s46s_vec2: .asciz "ভেক্টর"
s46s_char_from: .asciz " mov %rax,%rdx\n cmp $1114111,%rax\n ja 8f\n mov %rax,%rcx\n sub $55296,%rcx\n cmp $2047,%rcx\n jbe 8f\n xor %edx,%edx\n jmp "
s46s_char_from2: .asciz "8: xor %eax,%eax\n mov $1,%rdx\n"
s46s_vec_slice_emit: .asciz " mov (%rax),%rcx\n mov %rcx,"
s46s_vec_slice_emit2: .asciz " mov 8(%rax),%rcx\n mov %rcx,"
s46s_comma_rcx: .asciz ",%rcx\n"
s46s_slice_idx: .asciz " pop %rax\n cmp %rdx,%rax\n jae 8f\n mov (%rcx,%rax,8),%rax\n jmp 9f\n8: mov $101,%rdi\n mov $231,%rax\n syscall\n9:\n"
s46s_slice_idx_expr: .asciz " mov %rax,%rdx\n pop %rcx\n cmp 8(%rcx),%rdx\n jae 8f\n mov (%rcx),%rcx\n mov (%rcx,%rdx,8),%rax\n jmp 9f\n8: mov $101,%rdi\n mov $231,%rax\n syscall\n9:\n"
s46s_comma_rax: .asciz ",%rax\n"
s46s_off_rax_rcx: .asciz "(%rax),%rcx\n"
s46s_rcx_comma: .asciz "%rcx,"
s46s_slice_len: .asciz " mov 8(%rax),%rax\n"
s46s_rbp_rcx: .asciz "(%rbp),%rcx\n"
s46s_mov_rsp_rax: .asciz " mov (%rsp),%rax\n"
s46s_rax_comma: .asciz "%rax,"
s46s_rdx_nl: .asciz "%rdx\n"
s46s_comma_r8: .asciz ",%r8\n"
s46s_slice_store: .asciz " pop %rax\n cmp %r8,%rax\n jae 8f\n mov %rdx,(%rcx,%rax,8)\n jmp 9f\n8: mov $101,%rdi\n mov $231,%rax\n syscall\n9:\n"
kw1_0: .byte 102,110
kw1_1: .byte 107,97,106
kw1_2: .byte 224,166,149,224,166,190,224,166,156
kw2_0: .byte 108,101,116
kw2_1: .byte 100,104,111,114,111
kw2_2: .byte 224,166,167,224,166,176,224,167,139
kw3_0: .byte 114,101,116,117,114,110
kw3_1: .byte 102,101,114,111,116
kw3_2: .byte 224,166,171,224,167,135,224,166,176,224,166,164
kw4_0: .byte 105,102
kw4_1: .byte 106,111,100,105
kw4_2: .byte 224,166,175,224,166,166,224,166,191
kw5_0: .byte 101,108,115,101
kw5_1: .byte 110,97,104,111,108,101
kw5_2: .byte 224,166,168,224,166,190,224,166,185,224,166,178,224,167,135
kw6_0: .byte 119,104,105,108,101
kw6_1: .byte 106,111,116,111,107,107,104,111,110
kw6_2: .byte 224,166,175,224,166,164,224,166,149,224,167,141,224,166,183,224,166,163
kw7_0: .byte 116,114,117,101
kw7_1: .byte 115,111,116,116,111
kw7_2: .byte 224,166,184,224,166,164,224,167,141,224,166,175
kw8_0: .byte 102,97,108,115,101
kw8_1: .byte 109,105,116,116,104,97
kw8_2: .byte 224,166,174,224,166,191,224,166,165,224,167,141,224,166,175,224,166,190
kw9_0: .byte 109,117,116
kw9_1: .byte 98,111,100,108,97,110,111
kw9_2: .byte 224,166,172,224,166,166,224,166,178,224,166,190,224,166,168,224,167,139
kw10_0: .byte 109,97,105,110
kw10_1: .byte 109,117,108
kw10_2: .byte 224,166,174,224,167,130,224,166,178
kw11_0: .byte 105,54,52
kw11_1: .byte 115,111,110,103,107,104,121,97
kw11_2: .byte 224,166,184,224,166,130,224,166,150,224,167,141,224,166,175,224,166,190
kw12_0: .byte 98,111,111,108
kw12_1: .byte 98,117,108
kw12_2: .byte 224,166,172,224,167,129,224,166,178
kw13_0: .byte 115,116,114,117,99,116
kw13_1: .byte 107,97,116,104,97,109,111
kw13_2: .byte 224,166,149,224,166,190,224,166,160,224,166,190,224,166,174,224,167,139
kw14_0: .byte 101,110,117,109
kw14_1: .byte 116,97,108,105,107,97
kw14_2: .byte 224,166,164,224,166,190,224,166,178,224,166,191,224,166,149,224,166,190
kw15_0: .byte 109,97,116,99,104
kw15_1: .byte 109,105,108,97,111
kw15_2: .byte 224,166,174,224,167,135,224,166,178,224,166,190,224,166,147
kw16_0: .byte 115,116,114
kw16_1: .byte 108,101,107,104,97
kw16_2: .byte 224,166,178,224,167,135,224,166,150,224,166,190
kw17_0: .byte 79,112,116,105,111,110
kw17_1: .byte 98,105,107,111,108,112,111
kw17_2: .byte 224,166,172,224,166,191,224,166,149,224,166,178,224,167,141,224,166,170
kw18_0: .byte 83,111,109,101
kw18_1: .byte 107,105,99,104,117
kw18_2: .byte 224,166,149,224,166,191,224,166,155,224,167,129
kw19_0: .byte 78,111,110,101
kw19_1: .byte 110,101,105
kw19_2: .byte 224,166,168,224,167,135,224,166,135
kw20_0: .byte 82,101,115,117,108,116
kw20_1: .byte 102,111,108,97,102,111,108
kw20_2: .byte 224,166,171,224,166,178,224,166,190,224,166,171,224,166,178
kw21_0: .byte 79,107
kw21_1: .byte 116,104,105,107
kw21_2: .byte 224,166,160,224,166,191,224,166,149
kw22_0: .byte 69,114,114
kw22_1: .byte 98,104,117,108
kw22_2: .byte 224,166,173,224,167,129,224,166,178
kw23_0: .byte 108,101,110
kw23_1: .byte 100,111,105,114,103,104,111
kw23_2: .byte 224,166,166,224,167,136,224,166,176,224,167,141,224,166,152,224,167,141,224,166,175
kw24_0: .byte 115,121,115,99,97,108,108
kw24_1: .byte 115,121,115,116,101,109,99,97,108,108
kw24_2: .byte 224,166,184,224,166,191,224,166,184,224,167,141,224,166,159,224,167,135,224,166,174,224,166,149,224,166,178
kw25_0: .byte 108,111,97,100,56
kw25_1: .byte 112,111,114,111,56
kw25_2: .byte 224,166,170,224,166,161,224,166,188,224,167,139,224,167,174
kw26_0: .byte 115,116,111,114,101,56
kw26_1: .byte 108,101,107,104,111,56
kw26_2: .byte 224,166,178,224,167,135,224,166,150,224,167,139,224,167,174
kw27_0: .byte 108,111,97,100,54,52
kw27_1: .byte 112,111,114,111,54,52
kw27_2: .byte 224,166,170,224,166,161,224,166,188,224,167,139,224,167,172,224,167,170
kw28_0: .byte 115,116,111,114,101,54,52
kw28_1: .byte 108,101,107,104,111,54,52
kw28_2: .byte 224,166,178,224,167,135,224,166,150,224,167,139,224,167,172,224,167,170
kw29_0: .byte 97,114,103
kw29_1: .byte 106,117,107,116,105
kw29_2: .byte 224,166,175,224,167,129,224,166,149,224,167,141,224,166,164,224,166,191
kw30_0: .byte 97,114,103,99
kw30_1: .byte 106,117,107,116,105,95,103,111,110,97
kw30_2: .byte 224,166,175,224,167,129,224,166,149,224,167,141,224,166,164,224,166,191,224,166,151,224,166,163,224,166,168,224,166,190
kw31_0: .byte 115,116,114,95,112,116,114
kw31_1: .byte 108,101,107,104,97,95,116,104,105,107,97,110,97
kw31_2: .byte 224,166,178,224,167,135,224,166,150,224,166,190,224,166,160,224,166,191,224,166,149,224,166,190,224,166,168,224,166,190
kw32_0: .byte 100,101,99,108
kw32_1: .byte 103,104,111,115,104,111,110,97
kw32_2: .byte 224,166,152,224,167,139,224,166,183,224,166,163,224,166,190
kw33_0: .byte 117,110,115,97,102,101
kw33_1: .byte 111,110,105,114,97,112,111,100
kw33_2: .byte 224,166,133,224,166,168,224,166,191,224,166,176,224,166,190,224,166,170,224,166,166
kw34_0: .byte 100,101,102,101,114
kw34_1: .byte 115,104,101,115,104,101,95,107,111,114,111
kw34_2: .byte 224,166,182,224,167,135,224,166,183,224,167,135,95,224,166,149,224,166,176,224,167,139
kw35_0: .byte 109,111,100
kw35_1: .byte 109,111,100,117,108,101
kw35_2: .byte 224,166,174,224,166,161,224,166,191,224,166,137,224,166,178
kw36_0: .byte 117,115,101
kw36_1: .byte 98,121,97,98,111,104,97,114
kw36_2: .byte 224,166,172,224,167,141,224,166,175,224,166,172,224,166,185,224,166,190,224,166,176
kw37_0: .byte 105,110,108,105,110,101
kw37_1: .byte 115,104,111,114,97,115,104,111,114,105
kw37_2: .byte 224,166,184,224,166,176,224,166,190,224,166,184,224,166,176,224,166,191
kw38_0: .byte 109,101,109,99,112,121
kw38_1: .byte 109,101,109,107,111,112,105
kw38_2: .byte 224,166,174,224,167,135,224,166,174,224,166,149,224,166,170,224,166,191
kw39_0: .byte 116,114,97,112
kw39_1: .byte 112,104,97,110,100
kw39_2: .byte 224,166,171,224,166,190,224,166,129,224,166,166
kw40_0: .byte 116,114,97,105,116
kw40_1: .byte 103,117,110
kw40_2: .byte 224,166,151,224,167,129,224,166,163
kw41_0: .byte 105,109,112,108
kw41_1: .byte 98,97,115,116,111,98,97,121,111,110
kw41_2: .byte 224,166,172,224,166,190,224,166,184,224,167,141,224,166,164,224,166,172,224,166,190,224,166,175,224,166,188,224,166,168
kw42_0: .byte 102,111,114
kw42_1: .byte 106,111,110,110,111
kw42_2: .byte 224,166,156,224,166,168,224,167,141,224,166,175
kw43_0: .byte 83,101,108,102
kw43_1: .byte 110,105,106,101
kw43_2: .byte 224,166,168,224,166,191,224,166,156,224,167,135
kw44_0: .byte 115,101,108,102
kw44_1: .byte 97,109,105
kw44_2: .byte 224,166,134,224,166,174,224,166,191
kw45_0: .byte 115,121,115,99,97,108,108,54
kw45_1: .byte 115,121,115,116,101,109,99,97,108,108,54
kw45_2: .byte 224,166,184,224,166,191,224,166,184,224,167,141,224,166,159,224,167,135,224,166,174,224,166,149,224,166,178,224,167,172
kw46_0: .byte 97,116,111,109,105,99,95,108,111,97,100
kw46_1: .byte 112,97,114,111,109,97,110,117,95,112,111,114,111
kw46_2: .byte 224,166,170,224,166,176,224,166,174,224,166,190,224,166,163,224,167,129,95,224,166,170,224,166,161,224,166,188,224,167,139
kw47_0: .byte 97,116,111,109,105,99,95,115,116,111,114,101
kw47_1: .byte 112,97,114,111,109,97,110,117,95,108,101,107,104,111
kw47_2: .byte 224,166,170,224,166,176,224,166,174,224,166,190,224,166,163,224,167,129,95,224,166,178,224,167,135,224,166,150,224,167,139
kw48_0: .byte 97,116,111,109,105,99,95,97,100,100
kw48_1: .byte 112,97,114,111,109,97,110,117,95,106,111,103
kw48_2: .byte 224,166,170,224,166,176,224,166,174,224,166,190,224,166,163,224,167,129,95,224,166,175,224,167,139,224,166,151
kw49_0: .byte 97,116,111,109,105,99,95,99,97,115
kw49_1: .byte 112,97,114,111,109,97,110,117,95,98,111,100,111,108
kw49_2: .byte 224,166,170,224,166,176,224,166,174,224,166,190,224,166,163,224,167,129,95,224,166,172,224,166,166,224,166,178
kw50_0: .byte 97,116,111,109,105,99,95,115,119,97,112
kw50_1: .byte 112,97,114,111,109,97,110,117,95,98,111,100,108,97,98,111,100,108,105
kw50_2: .byte 224,166,170,224,166,176,224,166,174,224,166,190,224,166,163,224,167,129,95,224,166,133,224,166,166,224,166,178,224,166,172,224,166,166,224,166,178
kw51_0: .byte 102,110,95,97,100,100,114
kw51_1: .byte 107,97,106,95,116,104,105,107,97,110,97
kw51_2: .byte 224,166,149,224,166,190,224,166,156,224,167,135,224,166,176,95,224,166,160,224,166,191,224,166,149,224,166,190,224,166,168,224,166,190
kw52_0: .byte 99,97,108,108,95,112,116,114
kw52_1: .byte 116,104,105,107,97,110,97,95,100,97,107,111
kw52_2: .byte 224,166,160,224,166,191,224,166,149,224,166,190,224,166,168,224,166,190,95,224,166,161,224,166,190,224,166,149,224,167,139
kw53_0: .byte 99,112,117,95,112,97,117,115,101
kw53_1: .byte 99,112,117,95,98,105,115,104,114,97,109
kw53_2: .byte 224,166,184,224,166,191,224,166,170,224,166,191,224,166,135,224,166,137,95,224,166,172,224,166,191,224,166,182,224,167,141,224,166,176,224,166,190,224,166,174
kw54_0: .byte 102,101,110,99,101
kw54_1: .byte 98,101,114,97
kw54_2: .byte 224,166,172,224,167,135,224,166,161,224,166,188,224,166,190
kw55_0: .byte 114,117,110,116,105,109,101,95,99,101,108,108
kw55_1: .byte 114,117,110,116,105,109,101,95,103,104,111,114
kw55_2: .byte 224,166,176,224,166,190,224,166,168,224,166,159,224,166,190,224,166,135,224,166,174,95,224,166,152,224,166,176
kw56_0: .byte 99,108,111,110,101,95,116,104,114,101,97,100
kw56_1: .byte 115,117,116,97,95,110,111,107,111,108
kw56_2: .byte 224,166,184,224,167,129,224,166,164,224,166,190,95,224,166,168,224,166,149,224,166,178
kw57_0: .byte 116,104,114,101,97,100,95,115,112,97,119,110
kw57_1: .byte 115,117,116,97,95,99,104,97,108,117
kw57_2: .byte 224,166,184,224,167,129,224,166,164,224,166,190,95,224,166,154,224,166,190,224,166,178,224,167,129
kw58_0: .byte 100,121,110
kw58_1: .byte 99,104,111,108,111,109,97,110
kw58_2: .byte 224,166,154,224,166,178,224,166,174,224,166,190,224,166,168
kw59_0: .byte 116,121,112,101,95,119,111,114,100,115
kw59_1: .byte 112,114,111,107,97,114,95,115,104,111,98,100,111
kw59_2: .byte 224,166,170,224,167,141,224,166,176,224,166,149,224,166,190,224,166,176,95,224,166,182,224,166,172,224,167,141,224,166,166
kw60_0: .byte 114,101,102,95,97,100,100,114
kw60_1: .byte 100,104,97,114,95,116,104,105,107,97,110,97
kw60_2: .byte 224,166,167,224,166,190,224,166,176,224,167,135,224,166,176,95,224,166,160,224,166,191,224,166,149,224,166,190,224,166,168,224,166,190
kw61_0: .byte 99,97,115,116
kw61_1: .byte 114,117,112,97,110,116,111,114
kw61_2: .byte 224,166,176,224,167,130,224,166,170,224,166,190,224,166,168,224,167,141,224,166,164,224,166,176
kw62_0: .byte 97,115,121,110,99
kw62_1: .byte 101,107,115,104,97,116,104,101
kw62_2: .byte 224,166,143,224,166,149,224,166,184,224,166,190,224,166,165,224,167,135
kw63_0: .byte 97,119,97,105,116
kw63_1: .byte 111,112,101,107,107,104,97
kw63_2: .byte 224,166,133,224,166,170,224,167,135,224,166,149,224,167,141,224,166,183,224,166,190
kw64_0: .byte 70,117,116,117,114,101
kw64_1: .byte 66,104,97,98,105,115,104,121,97,116
kw64_2: .byte 224,166,173,224,166,172,224,166,191,224,166,183,224,167,141,224,166,175,224,167,142
kw65_0: .byte 84,97,115,107
kw65_1: .byte 75,97,106,68,111,108
kw65_2: .byte 224,166,149,224,166,190,224,166,156,224,166,166,224,166,178
kw66_0: .byte 98,108,111,99,107,95,111,110
kw66_1: .byte 99,104,97,108,105,121,101,95,100,97,111
kw66_2: .byte 224,166,154,224,166,190,224,166,178,224,166,191,224,166,175,224,166,188,224,167,135,95,224,166,166,224,166,190,224,166,147
kw67_0: .byte 115,112,97,119,110,95,116,97,115,107
kw67_1: .byte 100,111,108,95,99,104,97,108,117
kw67_2: .byte 224,166,166,224,166,178,95,224,166,154,224,166,190,224,166,178,224,167,129
kw68_0: .byte 114,101,97,100,121,95,116,97,115,107
kw68_1: .byte 112,114,111,115,116,117,116
kw68_2: .byte 224,166,170,224,167,141,224,166,176,224,166,184,224,167,141,224,166,164,224,167,129,224,166,164
kw69_0: .byte 115,108,101,101,112,95,116,97,115,107
kw69_1: .byte 103,104,117,109,111
kw69_2: .byte 224,166,152,224,167,129,224,166,174,224,167,139
kw70_0: .byte 121,105,101,108,100,95,116,97,115,107
kw70_1: .byte 99,104,104,97,114,111
kw70_2: .byte 224,166,155,224,166,190,224,166,161,224,166,188,224,167,139
kw71_0: .byte 98,114,101,97,107
kw71_1: .byte 116,104,97,109,111
kw71_2: .byte 224,166,165,224,166,190,224,166,174,224,167,139
kw72_0: .byte 99,111,110,116,105,110,117,101
kw72_1: .byte 99,104,111,108,117,107
kw72_2: .byte 224,166,154,224,166,178,224,167,129,224,166,149
kw73_0: .byte 112,114,105,118
kw73_1: .byte 103,111,112,111,110
kw73_2: .byte 224,166,151,224,167,139,224,166,170,224,166,168
kw74_0: .byte 102,111,114,103,101,116
kw74_1: .byte 98,104,117,108,101,95,106,97,111
kw74_2: .byte 224,166,173,224,167,129,224,166,178,224,167,135,95,224,166,175,224,166,190,224,166,147
kw75_0: .byte 102,54,52
kw75_1: .byte 100,111,115,104,111,109,105,107,54,52
kw75_2: .byte 224,166,166,224,166,182,224,166,174,224,166,191,224,166,149,224,167,172,224,167,170
kw76_0: .byte 102,54,52,95,98,105,116,115
kw76_1: .byte 100,111,115,104,111,109,105,107,54,52,95,98,105,116
kw76_2: .byte 224,166,166,224,166,182,224,166,174,224,166,191,224,166,149,224,167,172,224,167,170,95,224,166,172,224,166,191,224,166,159
kw77_0: .byte 98,105,116,115,95,102,54,52
kw77_1: .byte 98,105,116,95,100,111,115,104,111,109,105,107,54,52
kw77_2: .byte 224,166,172,224,166,191,224,166,159,95,224,166,166,224,166,182,224,166,174,224,166,191,224,166,149,224,167,172,224,167,170
kw78_0: .byte 116,121,112,101
kw78_1: .byte 112,114,111,107,97,114
kw78_2: .byte 224,166,170,224,167,141,224,166,176,224,166,149,224,166,190,224,166,176
kw79_0: .byte 99,111,110,115,116
kw79_1: .byte 115,116,104,105,114
kw79_2: .byte 224,166,184,224,167,141,224,166,165,224,166,191,224,166,176
kw80_0: .byte 105,56
kw80_1: .byte 115,111,110,103,107,104,121,97,56
kw80_2: .byte 224,166,184,224,166,130,224,166,150,224,167,141,224,166,175,224,166,190,224,167,174
kw81_0: .byte 105,49,54
kw81_1: .byte 115,111,110,103,107,104,121,97,49,54
kw81_2: .byte 224,166,184,224,166,130,224,166,150,224,167,141,224,166,175,224,166,190,224,167,167,224,167,172
kw82_0: .byte 105,51,50
kw82_1: .byte 115,111,110,103,107,104,121,97,51,50
kw82_2: .byte 224,166,184,224,166,130,224,166,150,224,167,141,224,166,175,224,166,190,224,167,169,224,167,168
kw83_0: .byte 117,56
kw83_1: .byte 111,115,111,110,103,107,104,121,97,56
kw83_2: .byte 224,166,133,224,166,184,224,166,130,224,166,150,224,167,141,224,166,175,224,166,190,224,167,174
kw84_0: .byte 117,49,54
kw84_1: .byte 111,115,111,110,103,107,104,121,97,49,54
kw84_2: .byte 224,166,133,224,166,184,224,166,130,224,166,150,224,167,141,224,166,175,224,166,190,224,167,167,224,167,172
kw85_0: .byte 117,51,50
kw85_1: .byte 111,115,111,110,103,107,104,121,97,51,50
kw85_2: .byte 224,166,133,224,166,184,224,166,130,224,166,150,224,167,141,224,166,175,224,166,190,224,167,169,224,167,168
kw86_0: .byte 117,54,52
kw86_1: .byte 111,115,111,110,103,107,104,121,97,54,52
kw86_2: .byte 224,166,133,224,166,184,224,166,130,224,166,150,224,167,141,224,166,175,224,166,190,224,167,172,224,167,170
kw87_0: .byte 117,115,105,122,101
kw87_1: .byte 97,107,97,114,115,111,110,103,107,104,121,97
kw87_2: .byte 224,166,134,224,166,149,224,166,190,224,166,176,224,166,184,224,166,130,224,166,150,224,167,141,224,166,175,224,166,190
kw88_0: .byte 105,115,105,122,101
kw88_1: .byte 99,104,105,110,104,111,97,107,97,114,115,111,110,103,107,104,121,97
kw88_2: .byte 224,166,154,224,166,191,224,166,185,224,167,141,224,166,168,224,166,134,224,166,149,224,166,190,224,166,176,224,166,184,224,166,130,224,166,150,224,167,141,224,166,175,224,166,190
kw89_0: .byte 99,104,97,114
kw89_1: .byte 97,107,107,104,111,114
kw89_2: .byte 224,166,133,224,166,149,224,167,141,224,166,183,224,166,176
kw90_0: .byte 102,51,50
kw90_1: .byte 100,111,115,104,111,109,105,107,51,50
kw90_2: .byte 224,166,166,224,166,182,224,166,174,224,166,191,224,166,149,224,167,169,224,167,168
kw91_0: .byte 105,54,52,120,52
kw91_1: .byte 115,111,110,103,107,104,121,97,54,52,120,52
kw91_2: .byte 224,166,184,224,166,130,224,166,150,224,167,141,224,166,175,224,166,190,224,167,172,224,167,170,120,224,167,170
kw92_0: .byte 102,54,52,120,50
kw92_1: .byte 100,111,115,104,111,109,105,107,54,52,120,50
kw92_2: .byte 224,166,166,224,166,182,224,166,174,224,166,191,224,166,149,224,167,172,224,167,170,120,224,167,168
kw93_0: .byte 99,104,97,114,95,99,111,100,101
kw93_1: .byte 97,107,107,104,111,114,95,99,111,100,101
kw93_2: .byte 224,166,133,224,166,149,224,167,141,224,166,183,224,166,176,95,224,166,149,224,167,139,224,166,161
kw94_0: .byte 99,104,97,114,95,111,102
kw94_1: .byte 97,107,107,104,111,114,95,104,111,116,101
kw94_2: .byte 224,166,133,224,166,149,224,167,141,224,166,183,224,166,176,95,224,166,185,224,166,164,224,167,135
kw95_0: .byte 99,104,97,114,95,102,114,111,109,95,99,111,100,101
kw95_1: .byte 97,107,107,104,111,114,95,99,111,100,101,95,104,111,116,101
kw95_2: .byte 224,166,133,224,166,149,224,167,141,224,166,183,224,166,176,95,224,166,149,224,167,139,224,166,161,95,224,166,185,224,166,164,224,167,135
kw96_0: .byte 118,101,99,95,115,108,105,99,101
kw96_1: .byte 118,101,99,95,116,117,107,114,111
kw96_2: .byte 224,166,173,224,167,135,224,166,149,224,167,141,224,166,159,224,166,176,95,224,166,159,224,167,129,224,166,149,224,166,176,224,167,139
kw97_0: .byte 118,101,99,95,115,108,105,99,101,95,109,117,116
kw97_1: .byte 118,101,99,95,116,117,107,114,111,95,98,111,100,108,97,110,111
kw97_2: .byte 224,166,173,224,167,135,224,166,149,224,167,141,224,166,159,224,166,176,95,224,166,159,224,167,129,224,166,149,224,166,176,224,167,139,95,224,166,172,224,166,166,224,166,178,224,166,190,224,166,168,224,167,139
kw98_0: .byte 102,51,50,95,98,105,116,115
kw98_1: .byte 100,111,115,104,111,109,105,107,51,50,95,98,105,116
kw98_2: .byte 224,166,166,224,166,182,224,166,174,224,166,191,224,166,149,224,167,169,224,167,168,95,224,166,172,224,166,191,224,166,159
kw99_0: .byte 98,105,116,115,95,102,51,50
kw99_1: .byte 98,105,116,95,100,111,115,104,111,109,105,107,51,50
kw99_2: .byte 224,166,172,224,166,191,224,166,159,95,224,166,166,224,166,182,224,166,174,224,166,191,224,166,149,224,167,169,224,167,168
kw100_0: .byte 112,97,110,105,99
kw100_1: .byte 112,97,110,105,107
kw100_2: .byte 224,166,170,224,167,141,224,166,175,224,166,190,224,166,168,224,166,191,224,166,149
kw101_0: .byte 99,97,116,99,104,95,117,110,119,105,110,100
kw101_1: .byte 112,97,110,105,107,95,100,104,111,114,111
kw101_2: .byte 224,166,170,224,167,141,224,166,175,224,166,190,224,166,168,224,166,191,224,166,149,95,224,166,167,224,166,176,224,167,139
kw102_0: .byte 101,120,116,101,114,110
kw102_1: .byte 98,97,104,105,114
kw102_2: .byte 224,166,172,224,166,190,224,166,185,224,166,191,224,166,176
kwtab:
 .quad kw1_0,2,1
 .quad kw1_1,3,1
 .quad kw1_2,9,1
 .quad kw2_0,3,2
 .quad kw2_1,5,2
 .quad kw2_2,9,2
 .quad kw3_0,6,3
 .quad kw3_1,5,3
 .quad kw3_2,12,3
 .quad kw4_0,2,4
 .quad kw4_1,4,4
 .quad kw4_2,9,4
 .quad kw5_0,4,5
 .quad kw5_1,6,5
 .quad kw5_2,15,5
 .quad kw6_0,5,6
 .quad kw6_1,9,6
 .quad kw6_2,18,6
 .quad kw7_0,4,7
 .quad kw7_1,5,7
 .quad kw7_2,12,7
 .quad kw8_0,5,8
 .quad kw8_1,6,8
 .quad kw8_2,18,8
 .quad kw9_0,3,9
 .quad kw9_1,7,9
 .quad kw9_2,18,9
 .quad kw10_0,4,10
 .quad kw10_1,3,10
 .quad kw10_2,9,10
 .quad kw11_0,3,11
 .quad kw11_1,8,11
 .quad kw11_2,18,11
 .quad kw12_0,4,12
 .quad kw12_1,3,12
 .quad kw12_2,9,12
 .quad kw13_0,6,13
 .quad kw13_1,7,13
 .quad kw13_2,18,13
 .quad kw14_0,4,14
 .quad kw14_1,6,14
 .quad kw14_2,18,14
 .quad kw15_0,5,15
 .quad kw15_1,5,15
 .quad kw15_2,15,15
 .quad kw16_0,3,16
 .quad kw16_1,5,16
 .quad kw16_2,12,16
 .quad kw17_0,6,17
 .quad kw17_1,7,17
 .quad kw17_2,18,17
 .quad kw18_0,4,18
 .quad kw18_1,5,18
 .quad kw18_2,12,18
 .quad kw19_0,4,19
 .quad kw19_1,3,19
 .quad kw19_2,9,19
 .quad kw20_0,6,20
 .quad kw20_1,7,20
 .quad kw20_2,15,20
 .quad kw21_0,2,21
 .quad kw21_1,4,21
 .quad kw21_2,9,21
 .quad kw22_0,3,22
 .quad kw22_1,4,22
 .quad kw22_2,9,22
 .quad kw23_0,3,23
 .quad kw23_1,7,23
 .quad kw23_2,21,23
 .quad kw24_0,7,24
 .quad kw24_1,10,24
 .quad kw24_2,27,24
 .quad kw25_0,5,25
 .quad kw25_1,5,25
 .quad kw25_2,15,25
 .quad kw26_0,6,26
 .quad kw26_1,6,26
 .quad kw26_2,15,26
 .quad kw27_0,6,27
 .quad kw27_1,6,27
 .quad kw27_2,18,27
 .quad kw28_0,7,28
 .quad kw28_1,7,28
 .quad kw28_2,18,28
 .quad kw29_0,3,29
 .quad kw29_1,5,29
 .quad kw29_2,18,29
 .quad kw30_0,4,30
 .quad kw30_1,10,30
 .quad kw30_2,30,30
 .quad kw31_0,7,31
 .quad kw31_1,13,31
 .quad kw31_2,30,31
 .quad kw32_0,4,32
 .quad kw32_1,8,32
 .quad kw32_2,15,32
 .quad kw33_0,6,33
 .quad kw33_1,8,33
 .quad kw33_2,21,33
 .quad kw34_0,5,34
 .quad kw34_1,11,34
 .quad kw34_2,22,34
 .quad kw35_0,3,35
 .quad kw35_1,6,35
 .quad kw35_2,15,35
 .quad kw36_0,3,36
 .quad kw36_1,8,36
 .quad kw36_2,21,36
 .quad kw37_0,6,37
 .quad kw37_1,10,37
 .quad kw37_2,18,37
 .quad kw38_0,6,38
 .quad kw38_1,7,38
 .quad kw38_2,18,38
 .quad kw39_0,4,39
 .quad kw39_1,5,39
 .quad kw39_2,12,39
 .quad kw40_0,5,40
 .quad kw40_1,3,40
 .quad kw40_2,9,40
 .quad kw41_0,4,41
 .quad kw41_1,10,41
 .quad kw41_2,30,41
 .quad kw42_0,3,42
 .quad kw42_1,5,42
 .quad kw42_2,12,42
 .quad kw43_0,4,43
 .quad kw43_1,4,43
 .quad kw43_2,12,43
 .quad kw44_0,4,44
 .quad kw44_1,3,44
 .quad kw44_2,9,44
 .quad kw45_0,8,45
 .quad kw45_1,11,45
 .quad kw45_2,30,45
 .quad kw46_0,11,46
 .quad kw46_1,13,46
 .quad kw46_2,31,46
 .quad kw47_0,12,47
 .quad kw47_1,14,47
 .quad kw47_2,31,47
 .quad kw48_0,10,48
 .quad kw48_1,12,48
 .quad kw48_2,28,48
 .quad kw49_0,10,49
 .quad kw49_1,14,49
 .quad kw49_2,28,49
 .quad kw50_0,11,50
 .quad kw50_1,19,50
 .quad kw50_2,37,50
 .quad kw51_0,7,51
 .quad kw51_1,11,51
 .quad kw51_2,34,51
 .quad kw52_0,8,52
 .quad kw52_1,12,52
 .quad kw52_2,31,52
 .quad kw53_0,9,53
 .quad kw53_1,11,53
 .quad kw53_2,40,53
 .quad kw54_0,5,54
 .quad kw54_1,4,54
 .quad kw54_2,15,54
 .quad kw55_0,12,55
 .quad kw55_1,12,55
 .quad kw55_2,28,55
 .quad kw56_0,12,56
 .quad kw56_1,10,56
 .quad kw56_2,22,56
 .quad kw57_0,12,57
 .quad kw57_1,10,57
 .quad kw57_2,25,57
 .quad kw58_0,3,58
 .quad kw58_1,8,58
 .quad kw58_2,15,58
 .quad kw59_0,10,59
 .quad kw59_1,13,59
 .quad kw59_2,31,59
 .quad kw60_0,8,60
 .quad kw60_1,12,60
 .quad kw60_2,34,60
 .quad kw61_0,4,61
 .quad kw61_1,8,61
 .quad kw61_2,24,61
 .quad kw62_0,5,62
 .quad kw62_1,8,62
 .quad kw62_2,18,62
 .quad kw63_0,5,63
 .quad kw63_1,7,63
 .quad kw63_2,21,63
 .quad kw64_0,6,64
 .quad kw64_1,10,64
 .quad kw64_2,21,64
 .quad kw65_0,4,65
 .quad kw65_1,6,65
 .quad kw65_2,15,65
 .quad kw66_0,8,66
 .quad kw66_1,11,66
 .quad kw66_2,31,66
 .quad kw67_0,10,67
 .quad kw67_1,9,67
 .quad kw67_2,19,67
 .quad kw68_0,10,68
 .quad kw68_1,7,68
 .quad kw68_2,24,68
 .quad kw69_0,10,69
 .quad kw69_1,5,69
 .quad kw69_2,12,69
 .quad kw70_0,10,70
 .quad kw70_1,6,70
 .quad kw70_2,15,70
 .quad kw71_0,5,71
 .quad kw71_1,5,71
 .quad kw71_2,12,71
 .quad kw72_0,8,72
 .quad kw72_1,6,72
 .quad kw72_2,12,72
 .quad kw73_0,4,73
 .quad kw73_1,5,73
 .quad kw73_2,12,73
 .quad kw74_0,6,74
 .quad kw74_1,9,74
 .quad kw74_2,22,74
 .quad kw75_0,3,75
 .quad kw75_1,10,75
 .quad kw75_2,21,75
 .quad kw76_0,8,76
 .quad kw76_1,14,76
 .quad kw76_2,31,76
 .quad kw77_0,8,77
 .quad kw77_1,14,77
 .quad kw77_2,31,77
 .quad kw78_0,4,78
 .quad kw78_1,6,78
 .quad kw78_2,18,78
 .quad kw79_0,5,79
 .quad kw79_1,5,79
 .quad kw79_2,15,79
 .quad kw80_0,2,80
 .quad kw80_1,9,80
 .quad kw80_2,21,80
 .quad kw81_0,3,81
 .quad kw81_1,10,81
 .quad kw81_2,24,81
 .quad kw82_0,3,82
 .quad kw82_1,10,82
 .quad kw82_2,24,82
 .quad kw83_0,2,83
 .quad kw83_1,10,83
 .quad kw83_2,24,83
 .quad kw84_0,3,84
 .quad kw84_1,11,84
 .quad kw84_2,27,84
 .quad kw85_0,3,85
 .quad kw85_1,11,85
 .quad kw85_2,27,85
 .quad kw86_0,3,86
 .quad kw86_1,11,86
 .quad kw86_2,27,86
 .quad kw87_0,5,87
 .quad kw87_1,12,87
 .quad kw87_2,30,87
 .quad kw88_0,5,88
 .quad kw88_1,18,88
 .quad kw88_2,45,88
 .quad kw89_0,4,89
 .quad kw89_1,6,89
 .quad kw89_2,15,89
 .quad kw90_0,3,90
 .quad kw90_1,10,90
 .quad kw90_2,21,90
 .quad kw91_0,5,91
 .quad kw91_1,12,91
 .quad kw91_2,28,91
 .quad kw92_0,5,92
 .quad kw92_1,12,92
 .quad kw92_2,25,92
 .quad kw93_0,9,93
 .quad kw93_1,11,93
 .quad kw93_2,25,93
 .quad kw94_0,7,94
 .quad kw94_1,11,94
 .quad kw94_2,25,94
 .quad kw95_0,14,95
 .quad kw95_1,16,95
 .quad kw95_2,35,95
 .quad kw96_0,9,96
 .quad kw96_1,9,96
 .quad kw96_2,34,96
 .quad kw97_0,13,97
 .quad kw97_1,17,97
 .quad kw97_2,53,97
 .quad kw98_0,8,98
 .quad kw98_1,14,98
 .quad kw98_2,31,98
 .quad kw99_0,8,99
 .quad kw99_1,14,99
 .quad kw99_2,31,99
 .quad kw100_0,5,100
 .quad kw100_1,5,100
 .quad kw100_2,21,100
 .quad kw101_0,12,101
 .quad kw101_1,11,101
 .quad kw101_2,31,101
 .quad kw102_0,6,102
 .quad kw102_1,5,102
 .quad kw102_2,15,102
kwtab_end:
    .bss
pos: .quad 0; endp: .quad 0; outfd: .quad 0; outpos: .quad 0
varcount: .quad 0; labelctr: .quad 0
curfnid: .quad 0; temp_used: .quad 0; flushctr: .quad 0
prolog_pos: .quad 0; prolog_flush: .quad 0; prolog_len: .quad 0
const_valid: .quad 0; const_val: .quad 0; temp_depth: .quad 0
cond_armed: .quad 0; cond_done: .quad 0; cond_label: .quad 0; cond_prefix: .quad 0
cond_positive: .quad 0; cmov_active: .quad 0; cmov_dst: .quad 0
cmov_kind: .quad 0; cmov_val: .quad 0; cmov_end: .quad 0; cmov_idx: .quad 0; cmov_rhs_idx: .quad 0
inline_budget: .quad 0
simple_scan_only: .quad 0; simple_kind: .quad 0; simple_val: .quad 0; simple_disp: .quad 0
err_en: .quad 0; err_bn: .quad 0; err_bl: .quad 0
s46_lit: .quad 0; s46_litval: .quad 0
s46_syn_cat: .quad 0; s46_syn_n: .quad 0; s46_syn_ek: .quad 0; s46_syn_ea: .quad 0
s46_syn_t: .skip 64; s46_syn_a: .skip 64; var_elem: .skip 8000; var_elem_aux: .skip 8000
expr_type: .quad 0; new_type: .quad 0; new_mut: .quad 0; new_arrlen: .quad 0
nextslot: .quad 0; maxslot: .quad 0; regcount: .quad 0; maxregcount: .quad 0; force_frame: .quad 0
borrowed_bitmap: .quad 0; lastvar: .quad 0; parsed_arrlen: .quad 0
# step40 float xmm state: f64 vars xmm8-15 (slot 5000-5007), dest-directed exprs
fpeek_len: .quad 0; fpeek_idx: .quad 0
xmmcount: .quad 0; fdest: .quad 0; fdest_done: .quad 0; fscratch_mask: .quad 0; fskip_store: .quad 0
fborrow_count: .quad 0; fborrow_overflow: .quad 0
fborrow_ptrs: .skip 64*8; fborrow_lens: .skip 64*8
fdest_depth: .quad 0; fdest_stack: .skip 64*8
let_type: .quad 0; let_arrlen: .quad 0; fn_ret_type: .quad 0
param_count: .quad 0; param_types: .skip 6*8; fncount: .quad 0; param_words: .quad 0
unsafe_depth: .quad 0; fn_unsafe: .quad 0; fn_inline_mark: .quad 0; borrow_mode: .quad 0; borrow_target: .quad 0; callborrow_count: .quad 0
callborrows: .skip 64*8; callborrow_mut: .skip 64*8
expr_aux: .quad 0; parsed_aux: .quad 0; let_aux: .quad 0; fn_ret_aux: .quad 0
param_auxs: .skip 6*8; new_size: .quad 0; decl_base: .quad 0; decl_count: .quad 0
structcount: .quad 0; enumcount: .quad 0; member_type: .quad 0; strctr: .quad 0
member_aux: .quad 0; member_off: .quad 0; member_size: .quad 0
ctor_type: .quad 0; ctor_tag: .quad 0
structs: .skip 128*512; enums: .skip 128*512
poolcount: .quad 0; typepool: .skip 512*64
intern_x1: .quad 0; intern_x2: .quad 0; for_lt_depth: .quad 0
sig_in_n: .quad 0; sig_in_kinds: .skip 3*8; sig_in_auxes: .skip 3*8
sig_in_ret: .quad 0; sig_in_retaux: .quad 0
subst_n: .quad 0; subst_kind: .skip 4*8; subst_aux: .skip 4*8
idir_sv_kind: .skip 4*8; idir_sv_aux: .skip 4*8; bi_cast_close: .quad 0; expr_unused: .quad 0
gp_n: .quad 0; gp_ptrs: .skip 4*8; gp_lens: .skip 4*8; gp_concrete: .quad 0
inst_n: .quad 0; inst_kind: .skip 4*8; inst_aux: .skip 4*8
hint_kind: .quad 0; hint_aux: .quad 0
gen_nparams: .quad 0; gen_name_ptrs: .skip 2*8; gen_name_lens: .skip 2*8
gen_explicit: .quad 0
exp_n: .quad 0; exp_kind: .skip 2*8; exp_aux: .skip 2*8
cur_sret_slot: .quad 0; cur_sret_size: .quad 0; fn_sret_size: .quad 0
size_depth: .quad 0
fn_is_decl: .quad 0
ffi_name_ptr: .quad 0; ffi_name_len: .quad 0
ffi_kind_arr: .skip 8192
ret_label: .quad 0; ret_prefix: .quad 0; inline_active: .quad 0
hot_depth: .quad 0 # step21: >0 inside inline-marked expansion
cp_llo: .quad 0; cp_lhi: .quad 0; cp_lf: .quad 0
cp_rlo: .quad 0; cp_rhi: .quad 0; cp_rf: .quad 0
cp_trunc_out: .quad 0; cp_trunc_flush: .quad 0
ret_jmp_start: .quad 0; ret_jmp_end: .quad 0; ret_jmp_flush: .quad 0
inline_body_ptr: .quad 0; inline_body_len: .quad 0; inline_elig: .quad 0
param_name_ptrs: .skip 6*8; param_name_lens: .skip 6*8
fns: .skip 1024*384
vars: .skip 256*64
loop_idx: .quad 0; loop_bound: .quad 0; loop_dirty: .quad 0
parse_depth: .quad 0
chk_idx: .quad 0; chk_limit: .quad 0; chk_gen: .quad 0 # chk_idx=pat_idx+1, 0=none
while_depth: .quad 0; if_depth: .quad 0
pat_kind: .quad 0; pat_idx: .quad 0; pat_slot: .quad 0; pat_const: .quad 0; pat_end: .quad 0
arr_base: .quad 0; arr_len: .quad 0; cur_assign_idx: .quad 0
nonneg: .skip 256*8; decldepth: .skip 256*8; declok: .skip 256*8
# interval analysis: rng_lo/hi/flags contiguous (snapshot copy), flags bit0 lo bit1 hi
rng_lo: .skip 256*8; rng_hi: .skip 256*8; rng_flags: .skip 256*8
elem_lo: .skip 256*8; elem_hi: .skip 256*8; elem_flags: .skip 256*8
rng_stamp: .skip 256*8; assign_gen: .quad 0
expr_lo: .quad 0; expr_hi: .quad 0; expr_flags: .quad 0
rhs_idx: .quad 0; lhs_idx: .quad 0; arr_idx: .quad 0
acc_first: .quad 0; acc_term_lo: .quad 0; acc_term_hi: .quad 0; acc_term_flags: .quad 0; acc_proven_flag: .quad 0
cond_proven_idx: .quad 0; cond_proven_const: .quad 0 # idx+1, 0=none
scan_assign_ptrs: .skip 64*8; scan_assign_lens: .skip 64*8; scan_assign_count: .quad 0
scan_let_ptrs: .skip 64*8; scan_let_lens: .skip 64*8; scan_let_count: .quad 0
scan_has_call: .quad 0; scan_has_borrow: .quad 0; scan_has_arrwrite: .quad 0
scan_has_deref: .quad 0; scan_has_unsafe: .quad 0; scan_overflow: .quad 0
scan_has_breakcont: .quad 0
loop_id: .quad 0; loop_rotate: .quad 0; loop_defer_base: .quad 0
loop_cont_used: .quad 0; loop_cont_pending: .quad 0
scan_target_ptr: .quad 0; scan_target_len: .quad 0; scan_target_count: .quad 0
scan_target_inc: .quad 0; scan_target_dec: .quad 0; scan_target_other: .quad 0
scan_target_nested: .quad 0; scan_target_acc: .quad 0; scan_body_start: .quad 0; scan_body_end: .quad 0
scan_cur_ptr: .quad 0; scan_cur_len: .quad 0; scan_block_kind: .skip 64*8
wp_idx: .quad 0; wp_kind: .quad 0; wp_bound: .quad 0; wp_k: .quad 0; wp_y_idx: .quad 0
wp_body_ptr: .quad 0; wp_trip: .quad 0; wp_lo: .quad 0; wp_hi: .quad 0; wp_flags: .quad 0
wp_proven_add: .quad 0; wp_pre_lo: .quad 0; wp_pre_hi: .quad 0; wp_pre_flags: .quad 0
legacy_idx: .quad 0; legacy_bound: .quad 0
frame_trip: .skip 16*8; frame_body_start: .skip 16*8; frame_body_end: .skip 16*8
frame_cond_idx: .skip 16*8; frame_rng: .skip 16*768*8
moved_flags: .skip 256*8
var_target: .skip 256*8; var_targ2: .skip 256*8; var_targ3: .skip 256*8; var_targ4: .skip 256*8
block_depth: .quad 0; field_mask: .skip 256*8; var_depth: .skip 256*8
expr_targ: .skip 4*8
pin_count: .quad 0; pin_idx: .skip 64*8
pm_count: .quad 0; pm_idx: .skip 64*8; pm_field: .skip 64*8; pm_type: .skip 64*8
cfg_depth: .quad 0; cfg_pool: .skip 128*65536
loop_cfg_depth: .quad 0; loop_cfg_stack: .skip 64*8; loop_cfg_n: .skip 64*8
loop_cfg_bflag: .skip 64*8; loop_cfg_cflag: .skip 64*8
defer_starts: .skip 256*8; defer_ends: .skip 256*8
defer_kinds: .skip 256*8; defer_vars: .skip 256*8; defer_auxs: .skip 256*8
defer_count: .quad 0; defer_base: .quad 0
# step46 panic unwind state
panic_used: .quad 0; defer_thunk_ctr: .quad 0
defer_node_slots: .skip 256*8; defer_thunk_ids: .skip 256*8; defer_thunk_done: .skip 256*8
dropthunk_auxs: .skip 512*8; dropthunk_count: .quad 0; dropthunk_emitted: .quad 0
drop_depth: .quad 0; drop_stack_off: .quad 0
fn_body_end: .quad 0; lv_body_start: .quad 0; lv_name_ptr: .quad 0; lv_name_len: .quad 0; lv_used: .quad 0; lv_fallback: .quad 0; lv_nframes: .quad 0; lv_depth: .quad 0; lv_defer_emit: .quad 0
lv_frames: .skip 64*64
holder_field: .skip 1024*8; dj_stack: .skip 256*8; dj_depth: .quad 0; dropflag_slot: .skip 1024*8; dropflag_cand: .skip 1024*8
cur_param_count: .quad 0
expr_target: .quad 0; expr_origin: .quad 0; expr_pending: .quad 0
bare_src: .quad 0; ret_ref_param: .quad 0; cur_ret_ref: .quad 0
parsed_lt_ptr: .quad 0; parsed_lt_len: .quad 0
lt_decl_ptrs: .skip 2*8; lt_decl_lens: .skip 2*8; lt_decl_count: .quad 0
param_lt_ids: .skip 6*8; arg_targets: .skip 6*8
inpath: .quad 0; srclen: .quad 0; srcbase: .quad 0; explen: .quad 0
sp_buf: .quad 0; sp_off: .quad 0; sp_dir: .quad 0; sp_dirlen: .quad 0
dedup_count: .quad 0; dedup_pairs: .skip 256*16; statbuf: .skip 144
tr_trait_count: .quad 0; tr_impl_count: .quad 0; tr_method_count: .quad 0
tr_ctx_kind: .quad 0; tr_ctx_aux: .quad 0; tr_ctx_trait: .quad 0; tr_ctx_recv: .quad 0
tr_sig_mode: .quad 0; tr_aux_out: .quad 0; tr_recv_mut: .quad 0
tr_call_fidx: .quad 0; tr_call_first: .quad 0; tr_call_words0: .quad 0
tr_recv_idx: .quad 0; tr_recv_kind: .quad 0; tr_bound_entry: .quad 0
tr_arena_next: .quad 0
vt_count: .quad 0; vt_table: .skip 64*32
dyn_mptr: .quad 0; dyn_mlen: .quad 0
gen_bound_tmp: .skip 4*8
gen_bounds: .skip 512*32
# step39 state
subst_self_kind: .quad 0; subst_self_aux: .quad 0; exp_offset: .quad 0
cur_trait_idx: .quad 0; assoc_out_kind: .quad 0; assoc_out_aux: .quad 0
assoc_owner: .quad 0; assoc_exp_kind: .quad 0; assoc_exp_aux: .quad 0
tr_super_n: .skip 32*8; tr_supers: .skip 32*4*8
tr_assoc_n: .skip 32*8; tr_assoc_ptrs: .skip 32*4*8; tr_assoc_lens: .skip 32*4*8
tr_assoc_pkind: .skip 32*4*8; tr_assoc_pptr: .skip 32*4*8; tr_assoc_plen: .skip 32*4*8
gat_arg_kind: .quad 0; gat_arg_aux: .quad 0; gat_pkind: .quad 0; gat_slot: .quad 0
gat_name_ptr: .quad 0; gat_name_len: .quad 0
tr_assoc_bounds: .skip 32*4*2*8
tr_assoc_impl_count: .quad 0; tr_assoc_impls: .skip 128*64
impl_gen_n: .quad 0; impl_gen_ptrs: .skip 2*8; impl_gen_lens: .skip 2*8
impl_gen_bounds: .skip 4*8
impl_bound_assoc_np: .skip 4*8; impl_bound_assoc_nl: .skip 4*8
impl_bound_assoc_ek: .skip 4*8; impl_bound_assoc_ea: .skip 4*8
meth_gen_n: .quad 0; meth_gen_ptrs: .skip 2*8; meth_gen_lens: .skip 2*8
meth_gen_bounds: .skip 4*8
meth_bound_assoc_np: .skip 4*8; meth_bound_assoc_nl: .skip 4*8
meth_bound_assoc_ek: .skip 4*8; meth_bound_assoc_ea: .skip 4*8
gp_tmp_n: .quad 0; gp_tmp_ptrs: .skip 2*8; gp_tmp_lens: .skip 2*8
gp_tmp_cmask: .quad 0; cg_isconst: .quad 0
gen_cmask: .quad 0; cg_turbo_cmask: .quad 0
gp_tmp_bounds: .skip 4*8
gp_tmp_assoc_np: .skip 4*8; gp_tmp_assoc_nl: .skip 4*8
gp_tmp_assoc_ek: .skip 4*8; gp_tmp_assoc_ea: .skip 4*8
fn_bound_assoc_np: .skip 512*4*8; fn_bound_assoc_nl: .skip 512*4*8
fn_bound_assoc_ek: .skip 512*4*8; fn_bound_assoc_ea: .skip 512*4*8
tr_meth_assoc_np: .skip 32*8*4*8; tr_meth_assoc_nl: .skip 32*8*4*8
tr_meth_assoc_ek: .skip 32*8*4*8; tr_meth_assoc_ea: .skip 32*8*4*8
fn_srcbase: .skip 512*8; fn_endp: .skip 512*8; fn_origin: .skip 512*8
fn_ctx_kind: .skip 512*8; fn_ctx_aux: .skip 512*8; fn_ctx_trait: .skip 512*8
bound_src_bounds: .quad 0; bound_src_anp: .quad 0; bound_src_anl: .quad 0
bound_src_aek: .quad 0; bound_src_aea: .quad 0
dyn_found_entry: .quad 0; dyn_found_trait: .quad 0; dyn_flat_idx: .quad 0
tmpl_impl_n: .quad 0; tmpl_meth_n: .quad 0; tmpl_recv_idx: .quad 0
tr_traits: .skip 32*2048
tr_impls: .skip 64*128
tr_methods: .skip 256*128
tr_arena: .skip 500000
srcbuf: .skip 3145728
expbuf: .skip 4000000
modbufs: .skip 16000000
pathbufs: .skip 139264
outbuf: .skip 1048576
# step29 closures+async state
cur_async: .quad 0; fn_async_pending: .quad 0; last_bare_idx: .quad 0
async_await_count: .quad 0; async_fn_id: .quad 0; async_depth: .quad 0
async_save_tab: .skip 16*24
cur_fn_name_ptr: .quad 0; cur_fn_name_len: .quad 0
fn_async_arr: .skip 512*8
genlen: .quad 0; genpos: .quad 0; genctr: .quad 0
cl_nparams: .quad 0; cl_ret: .quad 0
cl_param_ptrs: .skip 3*8; cl_param_lens: .skip 3*8; cl_param_types: .skip 3*8
cap_count: .quad 0; cap_ptrs: .skip 32*8; cap_lens: .skip 32*8
cap_types: .skip 32*8; cap_idxs: .skip 32*8
decl_count29: .quad 0; decl_ptrs29: .skip 64*8; decl_lens29: .skip 64*8
gen_name_buf: .skip 64
genbuf: .skip 2097152
# step35 private-field origin state
seg_count: .quad 0; seg_tab: .skip 8192*24
# step46 slice A preprocessor state
ppbuf: .skip 4000000
pp_region: .skip 3604480
pp_outlen: .quad 0; pp_macro_n: .quad 0; pp_arm_n: .quad 0
pp_const_n: .quad 0; pp_cfn_n: .quad 0; pp_rename_n: .quad 0
pp_struct_n: .quad 0; pp_arena_len: .quad 0; pp_macro_depth: .quad 0
pp_fileid: .quad 0; pp_buf: .quad 0; pp_i: .quad 0; pp_brace: .quad 0
pp_prev: .quad 0; pp_angle: .quad 0; pp_pend_derive: .quad 0; pp_pend_cfg: .quad 0
pp_pend_inline: .quad 0; pp_pend_pub: .quad 0; pp_pend_priv: .quad 0
pp_seg_base: .quad 0; pp_validate: .quad 0
pp_ce_buf: .quad 0; pp_ce_pos: .quad 0; pp_ce_end: .quad 0
pp_env_n: .quad 0; pp_ce_steps: .quad 0; pp_cfn_depth: .quad 0
pp_dbg_emitted: .quad 0; pp_target: .quad 0
pp_exec_sig: .quad 0; pp_exec_val: .quad 0; pp_exec_type: .quad 0
pp_ce_type: .quad 0; pp_cfg_pos: .quad 0; pp_saw_return: .quad 0
pp_ce_depth: .quad 0; pp_tmp: .quad 0
pp_reg_tbuf: .quad 0; pp_reg_toff: .quad 0; pp_reg_tlen: .quad 0
pp_try: .quad 0; pp_si_handled: .quad 0
pp_find_tab: .quad 0; pp_find_stride: .quad 0
pp_find_count: .quad 0; pp_find_fidoff: .quad 0
pp_mangle_buf: .skip 512
cur_file: .quad 0; arena_origin: .quad 0 # origin+1, 0=none
gen_org_count: .quad 0; gen_org_tab: .skip 8192*16
# step46 safety state
s46_var_lt_ptr: .skip 256*8; s46_var_lt_len: .skip 256*8
s46_decl_lt_tab: .skip 2*128*8
s46_decl_lt_ptr: .skip 2*128*2*8; s46_decl_lt_len: .skip 2*128*2*8
s46_member_lt_ptr: .skip 2*128*8*8; s46_member_lt_len: .skip 2*128*8*8
s46_lt_edge_count: .quad 0; s46_lt_edges: .skip 32*4*8
s46_dc_depth: .quad 0; s46_dc_stack: .skip 64*4*8
s46_lb_count: .quad 0; s46_lb_overflow: .quad 0
s46_lb_ptrs: .skip 128*8; s46_lb_lens: .skip 128*8
s46_ann_lt_ptr: .quad 0; s46_ann_lt_len: .quad 0
s46_ret_lt_ptr: .quad 0; s46_ret_lt_len: .quad 0
s46_cur_origin: .quad 0; s46_cur_fn_idx: .quad 0
s46_recv_kind: .quad 0
s46_angle_open: .quad 0
s46_bound_tmp: .quad 0
s46_inline_param: .fill 256,8,0
