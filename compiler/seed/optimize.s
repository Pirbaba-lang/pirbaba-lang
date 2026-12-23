# Pirbaba seed compiler module: optimize (included by compiler/seed/main.s, in order).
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
# ---- float xmm helpers ----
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
# RT5: scratch xmm0..7 are caller-saved; spill an f64 LHS held in
# one across RHS evaluation (a call in the RHS clobbered it).
# rdi reg; no-op for var regs xmm8..15 (caller-spilled already).
emit_fspill_lhs:
    cmp $8,%rdi; jae 9f
    push %rdi
    lea s_sub_rsp(%rip),%rsi; call emits
    mov $16,%rax; call emitnum
    lea s_rsp_nl2(%rip),%rsi; call emits
    lea s_movsd(%rip),%rsi; call emits
    pop %rax; call emit_xmm_reg
    lea s_comma(%rip),%rsi; call emits
    lea s_rsp_mem_nl(%rip),%rsi; jmp emits
9:  ret
emit_frestore_lhs: # rdi reg
    cmp $8,%rdi; jae 9f
    push %rdi
    lea s_movsd(%rip),%rsi; call emits
    lea s_rsp_mem_comma(%rip),%rsi; call emits
    pop %rax; call emit_xmm_reg
    lea s_nl(%rip),%rsi; call emits
    lea s_add_rsp(%rip),%rsi; call emits
    mov $16,%rax; call emitnum
    lea s_rsp_nl2(%rip),%rsi; jmp emits
9:  ret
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
# CL14 stack-arg ABI helpers. Internal calls: words 0..5 in
# rdi,rsi,rdx,rcx,r8,r9; words 6..11 on the stack at (%rsp),
# 8(%rsp), ... with %rsp 16-aligned at the call instruction.
# Callee reads word w>=6 at 16+(w-6)*8(%rbp).
emit_arg_src: # rdi word idx -> emit source operand text
    cmp $6,%rdi; jae 1f
    lea argregs(%rip),%rsi; mov (%rsi,%rdi,8),%rsi; jmp emits
1:  push %rdi; mov %rdi,%rax; sub $6,%rax; imul $8,%rax; add $16,%rax
    call emitnum; lea s_rbp(%rip),%rsi; call emits; pop %rdi; ret
emit_call_setup: # rdi words (all pushed L-to-R), rsi xmm-in-wide flag
    # -> rax wide (words-6 or 0). Pops reg words into arg regs.
    # Wide: parks stack words in temp slots, optional xmm spill,
    # then aligned stack-arg area; caller emits sret lea + call,
    # then emit_call_teardown. %r10/%r11 scratch: live var regs
    # must already be preserved by the caller.
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx; push %r12
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    cmp $6,%rdi; ja ecs_wide
    mov %rdi,%rbx
ecs_popreg:
    test %rbx,%rbx; jz ecs_done0
    dec %rbx
    lea s_pop(%rip),%rsi; call emits
    lea argregs(%rip),%rsi; mov (%rsi,%rbx,8),%rsi; call emits
    lea s_nl(%rip),%rsi; call emits; jmp ecs_popreg
ecs_done0:
    xor %eax,%eax; pop %r12; pop %rbx; leave; ret
ecs_wide:
    mov -8(%rbp),%rax; sub $6,%rax; mov %rax,-24(%rbp) # wide
    mov %rax,%rdi; call alloc_temp; mov %rax,-32(%rbp) # base slot
    mov -24(%rbp),%rbx # park: top of stack is last word
ecs_park:
    test %rbx,%rbx; jz ecs_regs
    dec %rbx
    lea s_pop_rax(%rip),%rsi; call emits
    lea s_movstore2(%rip),%rsi; call emits
    mov -32(%rbp),%rax; add -24(%rbp),%rax; dec %rax; sub %rbx,%rax
    call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
    jmp ecs_park
ecs_regs:
    mov $6,%rbx
ecs_reg_loop:
    test %rbx,%rbx; jz ecs_xmm
    dec %rbx
    lea s_pop(%rip),%rsi; call emits
    lea argregs(%rip),%rsi; mov (%rsi,%rbx,8),%rsi; call emits
    lea s_nl(%rip),%rsi; call emits; jmp ecs_reg_loop
ecs_xmm:
    cmpq $0,-16(%rbp); je ecs_alloc
    call emit_xmm_spill
ecs_alloc:
    mov -24(%rbp),%rax; inc %rax; imul $8,%rax; add $15,%rax
    and $-16,%rax; mov %rax,-40(%rbp) # alloc bytes
    lea s_cs_mov_rsp_r10(%rip),%rsi; call emits
    lea s_sub_rsp(%rip),%rsi; call emits
    mov -40(%rbp),%rax; call emitnum
    lea s_rsp_nl2(%rip),%rsi; call emits
    lea s_cs_mov_r10_off(%rip),%rsi; call emits
    mov -40(%rbp),%rax; sub $8,%rax; call emitnum
    lea s_cs_rsp_mem_nl(%rip),%rsi; call emits
    xor %rbx,%rbx
ecs_copy:
    cmp -24(%rbp),%rbx; jae ecs_done
    lea s_mov(%rip),%rsi; call emits
    mov -32(%rbp),%rax; add -24(%rbp),%rax; dec %rax; sub %rbx,%rax
    call emit_slot_stack
    lea s_cs_comma_rax_nl(%rip),%rsi; call emits
    lea s_cs_mov_rax_comma(%rip),%rsi; call emits
    test %rbx,%rbx; jz ecs_copy0
    mov %rbx,%rax; imul $8,%rax; call emitnum
ecs_copy0:
    lea s_cs_rsp_mem_nl(%rip),%rsi; call emits
    inc %rbx; jmp ecs_copy
ecs_done:
    mov -24(%rbp),%rax; pop %r12; pop %rbx; leave; ret
emit_call_teardown: # rdi wide, rsi xmm flag; after call
    test %rdi,%rdi; jz 9f
    push %rbx; push %r12; mov %rsi,%rbx; mov %rdi,%r12
    lea s_mov(%rip),%rsi; call emits
    mov %r12,%rax; inc %rax; imul $8,%rax; add $15,%rax; and $-16,%rax
    sub $8,%rax; call emitnum
    lea s_cs_mov_off_rsp_rsp(%rip),%rsi; call emits
    test %rbx,%rbx; jz 8f; call emit_xmm_restore
8:  pop %r12; pop %rbx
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
    # also collect names borrowed inside loop bodies (lang_lb_*)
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
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call lang_lb_add; jmp 1b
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
