# Pirbaba stage0 compiler, hand-written x86-64 assembly, syscalls only, no libc.
# Usage: pirbabac input.prr [output.s]   (default output: stdout)
# Trilingual 1:1:1 keywords EN/Bangla/Banglish. Emits AT&T asm; assemble+link with as/ld.
    .text
    .globl _start
_start:
    mov (%rsp),%rax
    cmp $2,%rax
    jl die
    mov 16(%rsp),%rdi
    mov $2,%rax; xor %rsi,%rsi; xor %rdx,%rdx; syscall
    test %rax,%rax; js die
    mov %rax,%r12
    lea srcbuf(%rip),%r13; xor %r14,%r14
1:  mov $0,%rax; mov %r12,%rdi; lea (%r13,%r14),%rsi; mov $65536,%rdx; syscall
    test %rax,%rax; js die; jz 2f; add %rax,%r14; jmp 1b
2:  lea srcbuf(%rip),%rax; mov %rax,pos(%rip); add %r14,%rax; mov %rax,endp(%rip)
    movq $1,outfd(%rip)
    mov (%rsp),%rax; cmp $3,%rax; jl 3f
    mov 24(%rsp),%rdi; mov $2,%rax; mov $577,%rsi; mov $420,%rdx; syscall
    test %rax,%rax; js die; mov %rax,outfd(%rip)
3:  lea s_header(%rip),%rsi; call emits
    call parse_program
    call flush
    mov $60,%rax; xor %rdi,%rdi; syscall
die:
    mov $1,%rax; mov $2,%rdi; lea s_err(%rip),%rsi; mov $6,%rdx; syscall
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
    xor %rcx,%rcx
1:  cmp %r13,%rcx; jae 2f; mov (%r12,%rcx),%al; mov %al,(%rdi,%rcx); inc %rcx; jmp 1b
2:  add %r13,%rbx; mov %rbx,outpos(%rip)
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
1:  lea (%rax,%rdx),%rsi; cmp %rcx,%rsi; jae 2f; mov (%rsi),%r8b
    push %rax; push %rdx; push %rcx; call isident; pop %rcx; pop %rdx; pop %rax; jnc 2f
    inc %rdx; jmp 1b
2:  ret
kwid: # rax ptr rdx len -> rax id or 0
    push %rbx; push %r12; push %r13; push %r14
    mov %rax,%r12; mov %rdx,%r13; lea kwtab(%rip),%rbx
1:  lea kwtab_end(%rip),%rax; cmp %rax,%rbx; jae 9f
    cmp 8(%rbx),%r13; jne 8f; mov (%rbx),%rsi; xor %rcx,%rcx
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

# vars: 128 entries ptr,len,slot
addvar: # rax ptr rdx len -> rax slot
    mov varcount(%rip),%rcx; cmp $120,%rcx; jae die
    lea vars(%rip),%rsi; mov %rcx,%rdi; imul $24,%rdi; add %rdi,%rsi
    mov %rax,(%rsi); mov %rdx,8(%rsi); lea 1(%rcx),%rax; mov %rax,16(%rsi)
    incq varcount(%rip); ret
findvar: # rax ptr rdx len -> rax slot or 0
    push %rbx; push %r12; push %r13; mov %rax,%r12; mov %rdx,%r13; xor %rbx,%rbx
1:  cmp varcount(%rip),%rbx; jae 9f
    lea vars(%rip),%rsi; mov %rbx,%rax; imul $24,%rax; add %rax,%rsi
    cmp 8(%rsi),%r13; jne 8f; mov (%rsi),%rdi; xor %rcx,%rcx
2:  cmp %r13,%rcx; jae 7f; mov (%r12,%rcx),%al; cmp %al,(%rdi,%rcx); jne 8f; inc %rcx; jmp 2b
7:  mov 16(%rsi),%rax; jmp 10f
8:  inc %rbx; jmp 1b
9:  xor %eax,%eax
10: pop %r13; pop %r12; pop %rbx; ret
# register allocation: vars 1-4 in callee-saved rbx,r12,r13,r14; r15 = expr temp.
# stack vars slot>=5 at -(slot+1)*8(%rbp) (saved regs occupy -8..-40).
emit_var_operand: # rax=slot
    cmp $4,%rax; ja 1f
    dec %rax; lea varregs(%rip),%rsi; mov (%rsi,%rax,8),%rsi; jmp emits
1:  push %rax; lea s_minus(%rip),%rsi; call emits; pop %rax
    inc %rax; imul $8,%rax; call emitnum; lea s_rbp(%rip),%rsi; jmp emits
emit_var_load: # rax=slot -> mov operand,%rax
    push %rax; lea s_mov(%rip),%rsi; call emits; pop %rax
    call emit_var_operand; lea s_comma_rax(%rip),%rsi; jmp emits
emit_var_store: # rax=slot -> mov %rax,operand
    push %rax; lea s_movstore2(%rip),%rsi; call emits; pop %rax
    call emit_var_operand; lea s_nl(%rip),%rsi; jmp emits
skiptype: # consume until , ) { = ; at depth0 (identifiers, <>,[],&,*,digits)
1:  call peekc; test %rax,%rax; jz 9f
    cmp $44,%rax; je 9f; cmp $41,%rax; je 9f; cmp $123,%rax; je 9f; cmp $61,%rax; je 9f; cmp $59,%rax; je 9f
    incq pos(%rip); jmp 1b
9:  ret

# --- prolog/epilog with backpatch: save only regs actually used ---
# needed: rbx/r12/r13/r14 if varcount>0/1/2/3, r15 if temp_used.
can_patch: # -> rax 1 if prolog still in outbuf with headroom
    mov flushctr(%rip),%rax; cmp prolog_flush(%rip),%rax; jne 9f
    cmpq $800000,outpos(%rip); ja 9f; mov $1,%rax; ret
9:  xor %eax,%eax; ret
emit_saved_pushes: # push needed regs, -> rax count k
    xor %rbx,%rbx; xor %rcx,%rcx
1:  cmp $4,%rcx; jae 2f; cmp varcount(%rip),%rcx; jae 2f
    push %rcx; push %rbx; lea s_pushsp(%rip),%rsi; call emits
    pop %rbx; pop %rcx; push %rcx; push %rbx
    lea varregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi; call emits; lea s_nl(%rip),%rsi; call emits
    pop %rbx; pop %rcx; inc %rbx; inc %rcx; jmp 1b
2:  cmpq $0,temp_used(%rip); je 3f
    push %rbx; lea s_push_r15(%rip),%rsi; call emits; pop %rbx; inc %rbx
3:  mov %rbx,%rax; ret
emit_restore: # restore needed regs (dynamic offsets)
    mov $8,%rbx; xor %rcx,%rcx
1:  cmp $4,%rcx; jae 2f; cmp varcount(%rip),%rcx; jae 2f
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
    mov varcount(%rip),%rax; cmp $4,%rax; jbe 1f; mov $4,%rax
1:  add temp_used(%rip),%rax; ret
emit_frameless_epilog: # add $8 if k even; pop saved reverse; ret
    call saved_count; test $1,%rax; jnz 1f
    lea s_add8_rsp(%rip),%rsi; call emits
1:  cmpq $0,temp_used(%rip); je 2f
    lea s_pop_r15(%rip),%rsi; call emits
2:  mov varcount(%rip),%rcx; cmp $4,%rcx; jbe 3f; mov $4,%rcx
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
    cmpq $4,varcount(%rip); ja 5f
    # frameless: pushes only (+sub $8 if k even for call alignment)
    call emit_saved_pushes
    test $1,%rax; jnz 6f
    lea s_sub8_rsp(%rip),%rsi; call emits; jmp 6f
5:  lea s_prolog_head(%rip),%rsi; call emits
    call emit_saved_pushes # rax=k
    push %rax; lea s_subframe(%rip),%rsi; call emits; pop %rax
    test $1,%rax; jz 1f; mov $1016,%rax; jmp 2f
1:  mov $1024,%rax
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

parse_program:
1:  call peekc; test %rax,%rax; jz 9f; call parse_fn; jmp 1b
9:  ret
parse_fn:
    mov $1,%rdi; call acceptkw; test %rax,%rax; jz die
    call peekident; test %rdx,%rdx; jz die
    push %rax; push %rdx; add %rdx,pos(%rip)
    pop %rdx; pop %rax; push %rax; push %rdx
    push %rax; push %rdx; lea s_align(%rip),%rsi; call emits; pop %rdx; pop %rax; call emitfnlabel
    lea s_colon(%rip),%rsi; call emits
    incq curfnid(%rip); movq $0,temp_used(%rip)
    mov outpos(%rip),%rax; mov %rax,prolog_pos(%rip)
    mov flushctr(%rip),%rax; mov %rax,prolog_flush(%rip)
    lea s_prolog(%rip),%rsi; call emits
    mov outpos(%rip),%rax; sub prolog_pos(%rip),%rax; mov %rax,prolog_len(%rip)
    movq $0,varcount(%rip)
    mov $40,%rdi; call expectc
    xor %rbx,%rbx
1:  mov $41,%rdi; call acceptc; test %rax,%rax; jnz 3f
    call peekident; test %rdx,%rdx; jz die; add %rdx,pos(%rip); call addvar
    push %rbx; mov $58,%rdi; call acceptc; call skiptype; pop %rbx
    inc %rbx; mov $44,%rdi; call acceptc; jmp 1b
3:  # spill params rbx count into allocated regs/stack slots
    xor %rcx,%rcx
4:  cmp %rbx,%rcx; jae 5f
    push %rcx; push %rbx
    lea s_mov(%rip),%rsi; call emits
    mov 8(%rsp),%rcx; lea argregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi; call emits
    lea s_comma(%rip),%rsi; call emits
    mov 8(%rsp),%rax; inc %rax; call emit_var_operand
    lea s_nl(%rip),%rsi; call emits
    pop %rbx; pop %rcx; inc %rcx; jmp 4b
5:  pop %rdx; pop %rax
    # optional -> type
    call peekc; cmp $45,%rax; jne 6f; incq pos(%rip); mov $62,%rdi; call expectc; call skiptype
6:  call parse_block
    lea s_xor_eax(%rip),%rsi; call emits
    mov curfnid(%rip),%rax; lea s_Lret(%rip),%rsi; call emitlabel; lea s_colon(%rip),%rsi; call emits
    call can_patch; test %rax,%rax; jz 7f
    cmpq $4,varcount(%rip); ja 6f
    call emit_frameless_epilog; jmp backpatch_prolog
6:  call emit_restore; jmp 8f
7:  lea s_restore_all(%rip),%rsi; call emits
8:  lea s_leave_ret(%rip),%rsi; call emits
    jmp backpatch_prolog

parse_block:
    mov $123,%rdi; call expectc
1:  mov $125,%rdi; call acceptc; test %rax,%rax; jnz 9f
    call peekc; test %rax,%rax; jz die; call parse_stmt; jmp 1b
9:  ret

parse_stmt:
    mov $2,%rdi; call acceptkw; test %rax,%rax; jnz do_let
    mov $3,%rdi; call acceptkw; test %rax,%rax; jnz do_return
    mov $4,%rdi; call acceptkw; test %rax,%rax; jnz do_if
    mov $6,%rdi; call acceptkw; test %rax,%rax; jnz do_while
    # assignment lookahead
    mov pos(%rip),%rax; push %rax
    call peekident; test %rdx,%rdx; jz expr_stmt_pop
    push %rax; push %rdx; add %rdx,pos(%rip); call peekc
    cmp $61,%rax; jne expr_stmt_restore
    mov pos(%rip),%rax; cmpb $61,1(%rax); je expr_stmt_restore
    incq pos(%rip); call parse_expr
    pop %rdx; pop %rax; add $8,%rsp; call findvar; test %rax,%rax; jz die
    call emit_var_store
    mov $59,%rdi; call expectc; ret
expr_stmt_restore:
    pop %rdx; pop %rax
expr_stmt_pop:
    pop %rax; mov %rax,pos(%rip)
    call parse_expr; mov $59,%rdi; call expectc; ret
do_let:
    mov $9,%rdi; call acceptkw
    call peekident; test %rdx,%rdx; jz die; push %rax; push %rdx; add %rdx,pos(%rip)
    mov $58,%rdi; call acceptc; test %rax,%rax; jz 1f; call skiptype
1:  mov $61,%rdi; call expectc; call parse_expr
    pop %rdx; pop %rax; call addvar; call emit_var_store
    mov $59,%rdi; call expectc; ret
do_return:
    call parse_expr; lea s_jmp(%rip),%rsi; call emits
    mov curfnid(%rip),%rax; lea s_Lret(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
    mov $59,%rdi; call expectc; ret
do_if:
    incq labelctr(%rip); mov labelctr(%rip),%rbx; push %rbx
    mov %rbx,cond_label(%rip); lea s_Lelse(%rip),%rax; mov %rax,cond_prefix(%rip)
    movq $1,cond_armed(%rip); movq $0,cond_done(%rip)
    call parse_expr; movq $0,cond_armed(%rip)
    cmpq $0,cond_done(%rip); jne 8f
    lea s_testje(%rip),%rsi; call emits; mov (%rsp),%rax; lea s_Lelse(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
8:
    call parse_block
    lea s_jmp(%rip),%rsi; call emits; mov (%rsp),%rax; lea s_Lend(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
    mov (%rsp),%rax; lea s_Lelse(%rip),%rsi; call emitlabel; lea s_colon(%rip),%rsi; call emits
    mov $5,%rdi; call acceptkw; test %rax,%rax; jz 1f; call parse_block
1:  pop %rax; lea s_Lend(%rip),%rsi; call emitlabel; lea s_colon(%rip),%rsi; call emits; ret
do_while:
    incq labelctr(%rip); mov labelctr(%rip),%rax; push %rax
    lea s_Lloop(%rip),%rsi; call emitlabel; lea s_colon(%rip),%rsi; call emits
    mov (%rsp),%rax; mov %rax,cond_label(%rip); lea s_Lend(%rip),%rax; mov %rax,cond_prefix(%rip)
    movq $1,cond_armed(%rip); movq $0,cond_done(%rip)
    call parse_expr; movq $0,cond_armed(%rip)
    cmpq $0,cond_done(%rip); jne 8f
    lea s_testje(%rip),%rsi; call emits; mov (%rsp),%rax; lea s_Lend(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
8:
    call parse_block
    lea s_jmp(%rip),%rsi; call emits; mov (%rsp),%rax; lea s_Lloop(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
    pop %rax; lea s_Lend(%rip),%rsi; call emitlabel; lea s_colon(%rip),%rsi; call emits; ret

# expressions: result rax. const_valid/const_val track compile-time constants
# for folding; r15 is the reserved expression temp (temp_depth guards nesting).
clear_const:
    movq $0,const_valid(%rip); ret
set_const: # rax=value
    mov %rax,const_val(%rip); movq $1,const_valid(%rip); ret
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
    mov %rcx,%rax; push %rdx; call findvar; pop %rdx
    test %rax,%rax; jz 9f; mov %rax,%r14; add %rdx,pos(%rip)
    call peekc; cmp $40,%rax; je 9f
    cmp $0,%rbx; jne 1f
    cmp $42,%rax; je 9f; cmp $47,%rax; je 9f; cmp $37,%rax; je 9f; jmp 8f
1:  cmp $2,%rbx; jne 8f
    cmp $43,%rax; je 9f; cmp $45,%rax; je 9f; cmp $42,%rax; je 9f
    cmp $47,%rax; je 9f; cmp $37,%rax; je 9f
8:  mov %r14,%rax; jmp 10f
9:  mov %r12,pos(%rip); xor %eax,%eax
10: pop %r14; pop %r13; pop %r12; pop %rbx; ret
rhs_call: # rsi=op_len -> rax 1 if RHS is a call (pos restored)
    push %r12; mov pos(%rip),%r12; add %rsi,pos(%rip)
    call peekident; test %rdx,%rdx; jz 9f
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    test %rax,%rax; jz 1f; cmp $10,%rax; jne 9f
1:  add %rdx,pos(%rip); call peekc; cmp $40,%rax; jne 9f
    mov $1,%rax; jmp 10f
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
emit_cond_jump: # inverse jump for cmp op in rdi, has_eq rsi, to cond label
    cmp $61,%rdi; je 20f; cmp $33,%rdi; je 21f; cmp $60,%rdi; je 22f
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

peek_lhs_var: # rdi mode -> rax slot if LHS is exactly a var followed by this level's op
    push %rbx; push %r12; push %r13
    mov %rdi,%rbx; mov pos(%rip),%r12
    call peekident; test %rdx,%rdx; jz 9f
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    test %rax,%rax; jnz 9f
    mov %rcx,%rax; push %rdx; call findvar; pop %rdx
    test %rax,%rax; jz 9f; mov %rax,%r13; add %rdx,pos(%rip)
    cmp $2,%rbx; je 5f
    call peekc
    cmp $0,%rbx; jne 1f
    cmp $43,%rax; je 8f; cmp $45,%rax; je 8f; jmp 9f
1:  cmp $42,%rax; je 8f; cmp $47,%rax; je 8f; cmp $37,%rax; je 8f; jmp 9f
5:  call peek_cmp_op; test %rax,%rax; jz 9f
8:  mov %r13,%rax; jmp 10f
9:  xor %eax,%eax
10: mov %r12,pos(%rip); pop %r13; pop %r12; pop %rbx; ret
parse_expr: jmp parse_cmp
parse_cmp:
    push %rbp; mov %rsp,%rbp; sub $96,%rsp
    mov $2,%rdi; call peek_lhs_var; mov %rax,-80(%rbp); movq $1,-88(%rbp)
    mov cond_armed(%rip),%rax; mov %rax,-8(%rbp); movq $0,cond_armed(%rip)
    mov outpos(%rip),%rax; mov %rax,-16(%rbp)
    mov flushctr(%rip),%rax; mov %rax,-24(%rbp)
    call parse_add
    mov const_valid(%rip),%rax; mov %rax,-32(%rbp)
    mov const_val(%rip),%rax; mov %rax,-40(%rbp)
1:  call skip; mov pos(%rip),%rax; cmp endp(%rip),%rax; jae 90f
    movzbq (%rax),%rcx; xor %rdx,%rdx
    cmp $61,%rcx; je 2f; cmp $33,%rcx; je 2f; cmp $60,%rcx; je 3f; cmp $62,%rcx; je 3f; jmp 90f
2:  cmpb $61,1(%rax); jne 90f; mov $2,%rdx; jmp 4f
3:  cmpb $61,1(%rax); jne 4f; mov $1,%rdx
4:  mov %rcx,-48(%rbp); mov %rdx,-56(%rbp)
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
48: lea s_cmp(%rip),%rsi; call emits; jmp 80f
50: # var RHS: cmp operand,%rax (or directly against lhs var)
    cmpq $0,-80(%rbp); je 501f
    cmpq $4,-80(%rbp); jbe 502f; cmp $4,%rax; ja 501f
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
    lea s_cmp_r15(%rip),%rsi; call emits; jmp 80f
70: # const RHS in const_val; fold if lhs const too
    cmpq $0,-32(%rbp); je 71f
    mov -24(%rbp),%rax; cmp flushctr(%rip),%rax; jne 71f
    mov -16(%rbp),%rax; mov %rax,outpos(%rip)
    # compute bool: lhs ? rhs
    mov -40(%rbp),%rax; cmp const_val(%rip),%rax
    mov -48(%rbp),%rdi; mov -56(%rbp),%rsi
    cmp $61,%rdi; je 720f; cmp $33,%rdi; je 721f; cmp $60,%rdi; je 722f
    test %rsi,%rsi; jnz 724f; setg %al; jmp 730f
724: setge %al; jmp 730f
720: sete %al; jmp 730f
721: setne %al; jmp 730f
722: test %rsi,%rsi; jnz 723f; setl %al; jmp 730f
723: setle %al
730: movzbq %al,%rax; mov %rax,-40(%rbp); movq $1,-32(%rbp)
    # fused branch on constant?
    cmpq $0,-8(%rbp); je 731f
    call peek_cmp_op; test %rax,%rax; jnz 731f
    movq $0,-8(%rbp); movq $1,cond_done(%rip); call clear_const
    cmpq $0,-40(%rbp); jne 1b
    lea s_jmp(%rip),%rsi; call emits
    mov cond_label(%rip),%rax; mov cond_prefix(%rip),%rsi; call emitlabel
    lea s_nl(%rip),%rsi; call emits; jmp 1b
731: mov -40(%rbp),%rax; call emit_fold_mov; jmp 1b
71: # immediate cmp if fits, else reload const as rhs via rcx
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
    movq $0,-32(%rbp); call clear_const
    cmpq $0,-8(%rbp); je 81f
    call peek_cmp_op; test %rax,%rax; jnz 81f
    movq $0,-8(%rbp); movq $1,cond_done(%rip)
    mov -48(%rbp),%rdi; mov -56(%rbp),%rsi; call emit_cond_jump; jmp 1b
81: mov -48(%rbp),%rdi; mov -56(%rbp),%rsi; call emit_setcc; jmp 1b
90: leave; ret

parse_add:
    push %rbp; mov %rsp,%rbp; sub $80,%rsp
    mov $0,%rdi; call peek_lhs_var; mov %rax,-64(%rbp); movq $1,-72(%rbp)
    mov outpos(%rip),%rax; mov %rax,-8(%rbp)
    mov flushctr(%rip),%rax; mov %rax,-16(%rbp)
    call parse_mul
    mov const_valid(%rip),%rax; mov %rax,-24(%rbp)
    mov const_val(%rip),%rax; mov %rax,-32(%rbp)
1:  call peekc; cmp $43,%rax; je 2f; cmp $45,%rax; je 2f; leave; ret
2:  mov %rax,-40(%rbp)
    cmpq $0,-72(%rbp); jne 20f; movq $0,-64(%rbp)
20: movq $0,-72(%rbp)
    mov $0,%rdi; mov $1,%rsi; call rhs_var; test %rax,%rax; jnz 50f
    cmpq $0,temp_depth(%rip); jne 43f
    mov $1,%rsi; call rhs_call; test %rax,%rax; jnz 60f
43: mov outpos(%rip),%rax; mov %rax,-48(%rbp)
    mov flushctr(%rip),%rax; mov %rax,-56(%rbp)
    lea s_push(%rip),%rsi; call emits; incq pos(%rip); call parse_mul
    cmpq $0,const_valid(%rip); je 48f
    mov -56(%rbp),%rax; cmp flushctr(%rip),%rax; jne 48f
    mov -48(%rbp),%rax; mov %rax,outpos(%rip); jmp 70f
48: lea s_poprcx(%rip),%rsi; call emits
    cmpq $43,-40(%rbp); je 481f; lea s_sub(%rip),%rsi; jmp 482f
481: lea s_add(%rip),%rsi
482: call emits; movq $0,-24(%rbp); call clear_const; jmp 1b
50: push %rax
    cmpq $43,-40(%rbp); je 501f; lea s_subpre(%rip),%rsi; jmp 502f
501: lea s_addpre(%rip),%rsi
502: call emits; pop %rax; call emit_var_operand
    lea s_comma_rax(%rip),%rsi; call emits
    movq $0,-24(%rbp); call clear_const; jmp 1b
60: movq $1,temp_used(%rip); incq temp_depth(%rip)
    lea s_mov_r15(%rip),%rsi; call emits; incq pos(%rip); call parse_mul
    decq temp_depth(%rip)
    cmpq $43,-40(%rbp); je 601f; lea s_sub_r15(%rip),%rsi; jmp 602f
601: lea s_add_r15(%rip),%rsi
602: call emits; movq $0,-24(%rbp); call clear_const; jmp 1b
70: cmpq $0,-24(%rbp); je 71f
    mov -16(%rbp),%rax; cmp flushctr(%rip),%rax; jne 71f
    mov -8(%rbp),%rax; mov %rax,outpos(%rip)
    mov -32(%rbp),%rax
    cmpq $43,-40(%rbp); je 701f; sub const_val(%rip),%rax; jmp 702f
701: add const_val(%rip),%rax
702: mov %rax,-32(%rbp); call emit_fold_mov; jmp 1b
71: call imm_fits; test %rax,%rax; jz 72f
    # lea disp(lhs_reg),%rax when lhs is a register var
    cmpq $0,-64(%rbp); je 713f; cmpq $4,-64(%rbp); ja 713f
    mov -16(%rbp),%rax; cmp flushctr(%rip),%rax; jne 713f
    mov const_val(%rip),%rax; cmpq $43,-40(%rbp); je 714f; neg %rax
714: push %rax; mov -8(%rbp),%rax; mov %rax,outpos(%rip)
    lea s_lea(%rip),%rsi; call emits; pop %rax; call emit_snum
    lea s_lparen(%rip),%rsi; call emits; mov -64(%rbp),%rax; call emit_var_operand
    lea s_rparen_rax(%rip),%rsi; call emits
    movq $0,-24(%rbp); call clear_const; jmp 1b
713: cmpq $43,-40(%rbp); je 711f; lea s_subimm(%rip),%rsi; jmp 712f
711: lea s_addimm(%rip),%rsi
712: call emits; mov const_val(%rip),%rax; call emit_snum
    lea s_comma_rax(%rip),%rsi; call emits
    movq $0,-24(%rbp); call clear_const; jmp 1b
72: lea s_movimm_rcx(%rip),%rsi; call emits; mov const_val(%rip),%rax; call emit_snum
    lea s_immend_rcx(%rip),%rsi; call emits
    cmpq $43,-40(%rbp); je 721f; lea s_sub_rcx(%rip),%rsi; jmp 722f
721: lea s_add_rcx(%rip),%rsi
722: call emits; movq $0,-24(%rbp); call clear_const; jmp 1b

parse_mul:
    push %rbp; mov %rsp,%rbp; sub $80,%rsp
    mov $1,%rdi; call peek_lhs_var; mov %rax,-64(%rbp); movq $1,-72(%rbp)
    mov outpos(%rip),%rax; mov %rax,-8(%rbp)
    mov flushctr(%rip),%rax; mov %rax,-16(%rbp)
    call parse_unary
    mov const_valid(%rip),%rax; mov %rax,-24(%rbp)
    mov const_val(%rip),%rax; mov %rax,-32(%rbp)
1:  call peekc; cmp $42,%rax; je 2f; cmp $47,%rax; je 2f; cmp $37,%rax; je 2f; leave; ret
2:  mov %rax,-40(%rbp)
    cmpq $0,-72(%rbp); jne 20f; movq $0,-64(%rbp)
20: movq $0,-72(%rbp)
    mov $1,%rdi; mov $1,%rsi; call rhs_var; test %rax,%rax; jnz 50f
    cmpq $0,temp_depth(%rip); jne 43f
    mov $1,%rsi; call rhs_call; test %rax,%rax; jnz 60f
43: mov outpos(%rip),%rax; mov %rax,-48(%rbp)
    mov flushctr(%rip),%rax; mov %rax,-56(%rbp)
    lea s_push(%rip),%rsi; call emits; incq pos(%rip); call parse_unary
    cmpq $0,const_valid(%rip); je 48f
    mov -56(%rbp),%rax; cmp flushctr(%rip),%rax; jne 48f
    mov -48(%rbp),%rax; mov %rax,outpos(%rip); jmp 70f
48: lea s_poprcx(%rip),%rsi; call emits
    cmpq $42,-40(%rbp); je 481f; cmpq $47,-40(%rbp); je 483f
    lea s_mod(%rip),%rsi; jmp 482f
481: lea s_imul(%rip),%rsi; jmp 482f
483: lea s_div(%rip),%rsi
482: call emits; movq $0,-24(%rbp); call clear_const; jmp 1b
50: # var RHS: imul operand / mov operand,%rcx + idiv
    cmpq $42,-40(%rbp); jne 51f
    push %rax; lea s_imulpre(%rip),%rsi; call emits; pop %rax
    call emit_var_operand; lea s_comma_rax(%rip),%rsi; call emits; jmp 59f
51: push %rax; lea s_mov(%rip),%rsi; call emits; pop %rax
    call emit_var_operand; lea s_comma_rcx(%rip),%rsi; call emits
    cmpq $47,-40(%rbp); je 52f; lea s_mod(%rip),%rsi; jmp 53f
52: lea s_div(%rip),%rsi
53: call emits
59: movq $0,-24(%rbp); call clear_const; jmp 1b
60: movq $1,temp_used(%rip); incq temp_depth(%rip)
    lea s_mov_r15(%rip),%rsi; call emits; incq pos(%rip); call parse_unary
    decq temp_depth(%rip)
    cmpq $42,-40(%rbp); je 601f; cmpq $47,-40(%rbp); je 603f
    lea s_mod_r15(%rip),%rsi; jmp 602f
601: lea s_imul_r15(%rip),%rsi; jmp 602f
603: lea s_div_r15(%rip),%rsi
602: call emits; movq $0,-24(%rbp); call clear_const; jmp 1b
70: cmpq $0,-24(%rbp); je 71f
    # fold, except div/mod by zero or INT_MIN/-1 (runtime traps)
    cmpq $42,-40(%rbp); je 74f
    cmpq $0,const_val(%rip); je 71f
    cmpq $-1,const_val(%rip); jne 74f
    movabs $-9223372036854775808,%rax; cmp %rax,-32(%rbp); je 71f
74: mov -16(%rbp),%rax; cmp flushctr(%rip),%rax; jne 71f
    mov -8(%rbp),%rax; mov %rax,outpos(%rip)
    mov -32(%rbp),%rax
    cmpq $42,-40(%rbp); je 741f
    cqo; idivq const_val(%rip)
    cmpq $47,-40(%rbp); je 742f; mov %rdx,%rax; jmp 742f
741: imul const_val(%rip),%rax
742: mov %rax,-32(%rbp); call emit_fold_mov; jmp 1b
71: cmpq $42,-40(%rbp); jne 75f
    call imm_fits; test %rax,%rax; jz 72f
    cmpq $0,-64(%rbp); je 711f; cmpq $4,-64(%rbp); ja 711f
    mov -16(%rbp),%rax; cmp flushctr(%rip),%rax; jne 711f
    mov -8(%rbp),%rax; mov %rax,outpos(%rip)
    lea s_imulimm(%rip),%rsi; call emits; mov const_val(%rip),%rax; call emit_snum
    lea s_comma(%rip),%rsi; call emits; mov -64(%rbp),%rax; call emit_var_operand
    lea s_comma_rax(%rip),%rsi; call emits; jmp 79f
711: lea s_imulimm(%rip),%rsi; call emits; mov const_val(%rip),%rax; call emit_snum
    lea s_comma_rax(%rip),%rsi; call emits; jmp 79f
75: lea s_movimm_rcx(%rip),%rsi; call emits; mov const_val(%rip),%rax; call emit_snum
    lea s_immend_rcx(%rip),%rsi; call emits
    cmpq $47,-40(%rbp); je 76f; lea s_mod(%rip),%rsi; jmp 77f
76: lea s_div(%rip),%rsi
77: call emits; jmp 79f
72: lea s_movimm_rcx(%rip),%rsi; call emits; mov const_val(%rip),%rax; call emit_snum
    lea s_immend_rcx(%rip),%rsi; call emits; lea s_imul_rcx(%rip),%rsi; call emits
79: movq $0,-24(%rbp); call clear_const; jmp 1b

parse_unary:
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov $45,%rdi; call acceptc; test %rax,%rax; jnz 1f
    mov $33,%rdi; call acceptc; test %rax,%rax; jnz 2f
    leave; jmp parse_atom
1:  movq $45,-8(%rbp); jmp 3f
2:  movq $33,-8(%rbp)
3:  mov outpos(%rip),%rax; mov %rax,-16(%rbp)
    mov flushctr(%rip),%rax; mov %rax,-24(%rbp)
    call parse_unary
    cmpq $0,const_valid(%rip); je 5f
    mov const_val(%rip),%rax
    cmpq $45,-8(%rbp); je 4f
    test %rax,%rax; sete %al; movzbq %al,%rax; jmp 41f
4:  neg %rax
41: push %rax
    mov -24(%rbp),%rax; cmp flushctr(%rip),%rax; jne 42f
    mov -16(%rbp),%rax; mov %rax,outpos(%rip)
    pop %rax; call emit_fold_mov; leave; ret
42: pop %rax; push %rax
    cmpq $45,-8(%rbp); je 43f; lea s_not(%rip),%rsi; jmp 44f
43: lea s_neg(%rip),%rsi
44: call emits; pop %rax; call set_const; leave; ret
5:  cmpq $45,-8(%rbp); je 51f; lea s_not(%rip),%rsi; jmp 52f
51: lea s_neg(%rip),%rsi
52: call emits; call clear_const; leave; ret
parse_atom:
    call peekc
    cmp $40,%rax; jne 1f; incq pos(%rip); call parse_expr; mov $41,%rdi; call expectc; ret
1:  cmp $48,%rax; jb 2f; cmp $57,%rax; ja 2f; jmp parse_number
2:  cmp $224,%rax; jne 3f
    mov pos(%rip),%rax; cmpb $167,1(%rax); jne 3f; jmp parse_number_bn
3:  call peekident; test %rdx,%rdx; jz die
    push %rax; push %rdx; call kwid
    cmp $7,%rax; je 20f; cmp $8,%rax; je 21f
    pop %rdx; pop %rax; push %rax; push %rdx; add %rdx,pos(%rip)
    call clear_const
    mov $40,%rdi; call acceptc; test %rax,%rax; jnz do_call
    pop %rdx; pop %rax; call findvar; test %rax,%rax; jz die
    jmp emit_var_load
20: pop %rdx; pop %rax; add %rdx,pos(%rip); lea s_one(%rip),%rsi; call emits
    mov $1,%rax; jmp set_const
21: pop %rdx; pop %rax; add %rdx,pos(%rip); lea s_zero(%rip),%rsi; call emits
    xor %eax,%eax; jmp set_const
scan_number: # pos at digits (ascii/Bangla) -> rax value, rdx 1 ok / 0
    push %rbx; xor %rbx,%rbx; xor %rdx,%rdx
1:  mov pos(%rip),%rax; cmp endp(%rip),%rax; jae 9f; movzbq (%rax),%rcx
    cmp $48,%rcx; jb 2f; cmp $57,%rcx; ja 2f
    imul $10,%rbx; sub $48,%rcx; add %rcx,%rbx; incq pos(%rip); mov $1,%rdx; jmp 1b
2:  cmp $224,%rcx; jne 9f; cmpb $167,1(%rax); jne 9f
    movzbq 2(%rax),%rcx; cmp $166,%rcx; jb 9f; cmp $175,%rcx; ja 9f
    imul $10,%rbx; sub $166,%rcx; add %rcx,%rbx; addq $3,pos(%rip); mov $1,%rdx; jmp 1b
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
    cmp $7,%rax; je 21f; cmp $8,%rax; je 22f; test %rax,%rax; jnz 9f
    mov %rcx,%rax; push %rdx; call findvar; pop %rdx
    test %rax,%rax; jz 9f; mov %rax,%r14; add %rdx,pos(%rip); mov $1,%r13
    call peekc; cmp $43,%rax; je 3f; cmp $45,%rax; je 3f; jmp 5f
21: add %rdx,pos(%rip); movq $1,%r14; mov $2,%r13; jmp 5f
22: add %rdx,pos(%rip); xor %r14,%r14; mov $2,%r13; jmp 5f
3:  cmpq $4,%r14; ja 9f
    push %rax; incq pos(%rip); call skip; call scan_number
    pop %rcx; test %rdx,%rdx; jz 9f
    cmp $45,%rcx; jne 31f; neg %rax
31: mov %rax,%r15; mov $3,%r13
5:  call peekc; cmp $41,%rax; jne 9f
    # emit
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
do_call: # name on stack ptr,len ; '(' consumed
    xor %rbx,%rbx
1:  mov $41,%rdi; call acceptc; test %rax,%rax; jnz 3f
    mov %rbx,%rdi; call try_simple_arg; test %rax,%rax; jz 11f
    inc %rbx; mov $41,%rdi; call expectc; jmp 3f
11: push %rbx; call parse_expr; pop %rbx
    # if next is ')' this is last arg: mov %rax,argreg directly (no push/pop)
    push %rbx; call peekc; pop %rbx; cmp $41,%rax; je 2f
    push %rbx; lea s_push(%rip),%rsi; call emits; pop %rbx; inc %rbx
    mov $44,%rdi; call acceptc; jmp 1b
2:  push %rbx; lea s_movstore2(%rip),%rsi; call emits
    pop %rbx; push %rbx; lea argregs(%rip),%rsi; mov (%rsi,%rbx,8),%rsi; call emits
    lea s_nl(%rip),%rsi; call emits; pop %rbx; inc %rbx
    mov $41,%rdi; call expectc
3:  # pop earlier args (rbx-1 of them) reverse into regs; last already in place
    lea -1(%rbx),%rcx
4:  test %rcx,%rcx; jle 5f; dec %rcx; push %rcx; push %rbx
    lea s_pop(%rip),%rsi; call emits
    pop %rbx; pop %rcx; push %rcx; push %rbx
    lea argregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi; call emits; lea s_nl(%rip),%rsi; call emits
    pop %rbx; pop %rcx; jmp 4b
5:  lea s_call(%rip),%rsi; call emits
    pop %rdx; pop %rax; call emitfnlabel; lea s_nl(%rip),%rsi; call emits
    jmp clear_const
parse_number:
    xor %rbx,%rbx
1:  mov pos(%rip),%rax; cmp endp(%rip),%rax; jae 9f; movzbq (%rax),%rcx
    cmp $48,%rcx; jb 9f; cmp $57,%rcx; ja 9f
    imul $10,%rbx; sub $48,%rcx; add %rcx,%rbx; incq pos(%rip); jmp 1b
9:  mov %rbx,const_val(%rip); movq $1,const_valid(%rip)
    lea s_movimm(%rip),%rsi; call emits; mov %rbx,%rax; call emitnum; lea s_immend(%rip),%rsi; jmp emits
parse_number_bn: # Bangla digits U+09E6..U+09EF = E0 A7 A6..AF, mixed with ASCII
    xor %rbx,%rbx
1:  mov pos(%rip),%rax; cmp endp(%rip),%rax; jae 9f; movzbq (%rax),%rcx
    cmp $48,%rcx; jb 2f; cmp $57,%rcx; ja 2f
    imul $10,%rbx; sub $48,%rcx; add %rcx,%rbx; incq pos(%rip); jmp 1b
2:  cmp $224,%rcx; jne 9f; cmpb $167,1(%rax); jne 9f
    movzbq 2(%rax),%rcx; cmp $166,%rcx; jb 9f; cmp $175,%rcx; ja 9f
    imul $10,%rbx; sub $166,%rcx; add %rcx,%rbx; addq $3,pos(%rip); jmp 1b
9:  mov %rbx,const_val(%rip); movq $1,const_valid(%rip)
    lea s_movimm(%rip),%rsi; call emits; mov %rbx,%rax; call emitnum; lea s_immend(%rip),%rsi; jmp emits

    .section .rodata
s_err: .ascii "error\n"
s_header: .asciz ".text\n.globl _start\n_start:\n call main\n mov %rax,%rdi\n mov $60,%rax\n syscall\n"
s_colon: .asciz ":\n"
s_align: .asciz ".p2align 4\n"
s_nl: .asciz "\n"
s_fn: .asciz "fn_"
s_main: .asciz "main"
s_prolog: .asciz " push %rbp\n mov %rsp,%rbp\n push %rbx\n push %r12\n push %r13\n push %r14\n push %r15\n sub $1016,%rsp\n"
s_restore_all: .asciz " xor %eax,%eax\n mov -8(%rbp),%rbx\n mov -16(%rbp),%r12\n mov -24(%rbp),%r13\n mov -32(%rbp),%r14\n mov -40(%rbp),%r15\n leave\n ret\n"
s_ret: .asciz " mov -8(%rbp),%rbx\n mov -16(%rbp),%r12\n mov -24(%rbp),%r13\n mov -32(%rbp),%r14\n mov -40(%rbp),%r15\n leave\n ret\n"
s_mov: .asciz " mov "
s_minus: .asciz "-"
s_rbp: .asciz "(%rbp)"
s_comma: .asciz ","
s_comma_rax: .asciz ",%rax\n"
s_movstore2: .asciz " mov %rax,"
s_comma_slot: .asciz ",-"
s_rbp_nl: .asciz "(%rbp)\n"
s_rbp_rax: .asciz "(%rbp),%rax\n"
s_movstore: .asciz " mov %rax,-"
s_movload: .asciz " mov -"
s_push: .asciz " push %rax\n"
s_pop: .asciz " pop "
s_poprcx: .asciz " mov %rax,%rcx\n pop %rax\n"
s_add: .asciz " add %rcx,%rax\n"
s_sub: .asciz " sub %rcx,%rax\n"
s_imul: .asciz " imul %rcx,%rax\n"
s_div: .asciz " cqo\n idiv %rcx\n"
# careful: div semantics fixed below via s_div2 usage? see note
s_mod: .asciz " cqo\n idiv %rcx\n mov %rdx,%rax\n"
s_cmp: .asciz " mov %rax,%rcx\n pop %rax\n cmp %rcx,%rax\n"
s_sete: .asciz " sete %al\n"; s_setne: .asciz " setne %al\n"
s_setl: .asciz " setl %al\n"; s_setle: .asciz " setle %al\n"
s_setg: .asciz " setg %al\n"; s_setge: .asciz " setge %al\n"
s_movzb: .asciz " movzbq %al,%rax\n"
s_addpre: .asciz " add "; s_subpre: .asciz " sub "; s_imulpre: .asciz " imul "; s_cmppre: .asciz " cmp "
s_addimm: .asciz " add $"; s_subimm: .asciz " sub $"; s_imulimm: .asciz " imul $"; s_cmpimm: .asciz " cmpq $"
s_comma_rcx: .asciz ",%rcx\n"
s_movimm_rcx: .asciz " mov $"; s_immend_rcx: .asciz ",%rcx\n"
s_add_rcx: .asciz " add %rcx,%rax\n"; s_sub_rcx: .asciz " sub %rcx,%rax\n"
s_imul_rcx: .asciz " imul %rcx,%rax\n"; s_cmp_rcx: .asciz " cmp %rcx,%rax\n"
s_mov_r15: .asciz " mov %rax,%r15\n"
s_add_r15: .asciz " add %r15,%rax\n"
s_sub_r15: .asciz " sub %rax,%r15\n mov %r15,%rax\n"
s_imul_r15: .asciz " imul %r15,%rax\n"
s_div_r15: .asciz " mov %rax,%rcx\n mov %r15,%rax\n cqo\n idiv %rcx\n"
s_mod_r15: .asciz " mov %rax,%rcx\n mov %r15,%rax\n cqo\n idiv %rcx\n mov %rdx,%rax\n"
s_cmp_r15: .asciz " cmp %rax,%r15\n"
s_lea: .asciz " lea "; s_lparen: .asciz "("; s_rparen_rax: .asciz "),%rax\n"; s_rparen: .asciz "),"
s_add8_rsp: .asciz " add $8,%rsp\n"; s_sub8_rsp: .asciz " sub $8,%rsp\n"
s_pop_r15: .asciz " pop %r15\n"; s_popsp: .asciz " pop "; s_ret_only: .asciz " ret\n"
s_je: .asciz " je "; s_jne: .asciz " jne "; s_jl: .asciz " jl "
s_jle: .asciz " jle "; s_jg: .asciz " jg "; s_jge: .asciz " jge "
s_neg: .asciz " neg %rax\n"
s_not: .asciz " test %rax,%rax\n sete %al\n movzbq %al,%rax\n"
s_one: .asciz " mov $1,%rax\n"; s_zero: .asciz " xor %eax,%eax\n"
s_movimm: .asciz " mov $"
s_immend: .asciz ",%rax\n"
s_call: .asciz " call "
s_testje: .asciz " test %rax,%rax\n je "
s_jmp: .asciz " jmp "
s_Lelse: .asciz ".Lelse"; s_Lend: .asciz ".Lend"; s_Lloop: .asciz ".Lloop"; s_Lret: .asciz ".Lret"
s_prolog_head: .asciz " push %rbp\n mov %rsp,%rbp\n"
s_pushsp: .asciz " push "
s_push_r15: .asciz " push %r15\n"
s_subframe: .asciz " sub $"
s_rsp_nl: .asciz ",%rsp\n"
s_hash: .asciz "#"; s_space: .asciz " "
s_xor_eax: .asciz " xor %eax,%eax\n"
s_mov_minus: .asciz " mov -"
s_rbp_comma: .asciz "(%rbp),"
s_rbp_r15: .asciz "(%rbp),%r15\n"
s_leave_ret: .asciz " leave\n ret\n"
r_rdi: .asciz "%rdi"; r_rsi: .asciz "%rsi"; r_rdx: .asciz "%rdx"
r_rcx: .asciz "%rcx"; r_r8: .asciz "%r8"; r_r9: .asciz "%r9"
argregs: .quad r_rdi,r_rsi,r_rdx,r_rcx,r_r8,r_r9
v_rbx: .asciz "%rbx"; v_r12: .asciz "%r12"; v_r13: .asciz "%r13"; v_r14: .asciz "%r14"
varregs: .quad v_rbx,v_r12,v_r13,v_r14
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
kwtab_end:
    .bss
pos: .quad 0; endp: .quad 0; outfd: .quad 0; outpos: .quad 0
varcount: .quad 0; labelctr: .quad 0
curfnid: .quad 0; temp_used: .quad 0; flushctr: .quad 0
prolog_pos: .quad 0; prolog_flush: .quad 0; prolog_len: .quad 0
const_valid: .quad 0; const_val: .quad 0; temp_depth: .quad 0
cond_armed: .quad 0; cond_done: .quad 0; cond_label: .quad 0; cond_prefix: .quad 0
vars: .skip 128*24
srcbuf: .skip 1048576
outbuf: .skip 1048576
