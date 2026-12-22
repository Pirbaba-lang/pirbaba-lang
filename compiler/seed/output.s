# Pirbaba seed compiler module: output (included by compiler/seed/main.s, in order).
# ---- output ----
flush:
    mov outpos(%rip),%rdx; test %rdx,%rdx; jz 1f
    mov $1,%rax; mov outfd(%rip),%rdi; lea outbuf(%rip),%rsi; syscall
    movq $0,outpos(%rip); incq flushctr(%rip)
1:  ret
emit: # rsi=ptr rdx=len
    cmpq $0,emit_suppress(%rip); jne 9f
    push %rbx; push %r12; push %r13
    mov %rsi,%r12; mov %rdx,%r13
    mov outpos(%rip),%rbx
    lea outbuf(%rip),%rdi; add %rbx,%rdi
    mov %rdx,%rcx; cld; rep movsb
    mov %r12,%rsi
    add %r13,%rbx; mov %rbx,outpos(%rip)
    cmp $900000,%rbx; jb 3f; call flush
3:  pop %r13; pop %r12; pop %rbx; ret
9:  ret # SY2 decl-mode: signature only, emit nothing
emits: # rsi=cstr; peephole: adjacent push/pop -> mov/nothing,
    cmpq $0,emit_suppress(%rip); jne .Lpeep_suppress
    # mov %A,%B after identical or mov %B,%A -> skip (tail in outbuf)
    cmpb $32,(%rsi); jne .Lpeep_norm
    cmpb $112,1(%rsi); je .Lpeep_pop
    cmpb $109,1(%rsi); je .Lpeep_mov
    jmp .Lpeep_norm
.Lpeep_tail: # -> rax=outpos rcx=tail line start rdi=outbuf; carry via rax=0 fail
    mov outpos(%rip),%rax; cmp $8,%rax; jb .Lpeep_fail
    lea outbuf(%rip),%rdi
    cmpb $10,-1(%rdi,%rax); jne .Lpeep_fail
    lea -1(%rax),%rcx
.Lpeep_tl:
    test %rcx,%rcx; jz .Lpeep_tok
    cmpb $10,-1(%rdi,%rcx); je .Lpeep_tok
    dec %rcx
    mov %rax,%rdx; sub %rcx,%rdx; cmp $40,%rdx; ja .Lpeep_fail
    jmp .Lpeep_tl
.Lpeep_tok:
    ret
.Lpeep_fail:
    xor %rax,%rax; ret
.Lpeep_pop:
    cmpb $111,2(%rsi); jne .Lpeep_norm
    cmpb $112,3(%rsi); jne .Lpeep_norm
    cmpb $32,4(%rsi); jne .Lpeep_norm
    cmpb $37,5(%rsi); jne .Lpeep_norm
    mov $6,%rdx
.Lpeep_pr:
    cmpb $10,(%rsi,%rdx); je .Lpeep_pr2
    cmpb $0,(%rsi,%rdx); je .Lpeep_norm
    inc %rdx; cmp $12,%rdx; ja .Lpeep_norm; jmp .Lpeep_pr
.Lpeep_pr2:
    cmpb $0,1(%rsi,%rdx); jne .Lpeep_norm
    push %rsi; push %rdx; call .Lpeep_tail; pop %rdx; pop %rsi
    test %rax,%rax; jz .Lpeep_norm
    # tail " push %REG2"
    mov %rax,%r8; dec %r8; sub %rcx,%r8; cmp $8,%r8; jb .Lpeep_norm
    cmpb $32,(%rdi,%rcx); jne .Lpeep_norm
    cmpb $112,1(%rdi,%rcx); jne .Lpeep_norm
    cmpb $117,2(%rdi,%rcx); jne .Lpeep_norm
    cmpb $115,3(%rdi,%rcx); jne .Lpeep_norm
    cmpb $104,4(%rdi,%rcx); jne .Lpeep_norm
    cmpb $32,5(%rdi,%rcx); jne .Lpeep_norm
    cmpb $37,6(%rdi,%rcx); jne .Lpeep_norm
    # reg len rdx-6 vs reg2 len rax-1-(rcx+7)
    mov %rdx,%r9; sub $6,%r9
    mov %rax,%r10; dec %r10; lea 7(%rcx),%r11; sub %r11,%r10
    cmp %r10,%r9; jne .Lpeep_rewrite
    xor %r8,%r8
.Lpeep_cmp:
    cmp %r9,%r8; jae .Lpeep_same
    movzbq 6(%rsi,%r8),%rdx
    lea 7(%rcx,%r8),%r11; cmpb %dl,(%rdi,%r11); jne .Lpeep_rewrite
    inc %r8; jmp .Lpeep_cmp
.Lpeep_same:
    mov %rcx,outpos(%rip); ret
.Lpeep_rewrite: # write " mov %REG2,%REG\n" at rcx (dst<src while copying reg2); r9=reg len r10=reg2 len
    lea (%rdi,%rcx),%r11
    movl $0x766f6d20,(%r11); movw $0x2520,4(%r11); add $6,%r11
    lea 7(%rdi,%rcx),%rdx; xor %r8,%r8
.Lpeep_cp2:
    cmp %r10,%r8; jae .Lpeep_cp2d
    movzbq (%rdx,%r8),%rax; mov %al,(%r11,%r8); inc %r8; jmp .Lpeep_cp2
.Lpeep_cp2d:
    add %r10,%r11; movw $0x252c,(%r11); add $2,%r11
    xor %r8,%r8
.Lpeep_cp1:
    cmp %r9,%r8; jae .Lpeep_cp1d
    movzbq 6(%rsi,%r8),%rax; mov %al,(%r11,%r8); inc %r8; jmp .Lpeep_cp1
.Lpeep_cp1d:
    add %r9,%r11; movb $10,(%r11); inc %r11
    sub %rdi,%r11; mov %r11,outpos(%rip); ret
.Lpeep_mov:
    cmpb $111,2(%rsi); jne .Lpeep_norm
    cmpb $118,3(%rsi); jne .Lpeep_norm
    cmpb $32,4(%rsi); jne .Lpeep_norm
    cmpb $37,5(%rsi); jne .Lpeep_norm
    mov $6,%rdx
.Lpeep_ma:
    cmpb $44,(%rsi,%rdx); je .Lpeep_ma2
    cmpb $0,(%rsi,%rdx); je .Lpeep_norm
    cmpb $10,(%rsi,%rdx); je .Lpeep_norm
    inc %rdx; cmp $12,%rdx; ja .Lpeep_norm; jmp .Lpeep_ma
.Lpeep_ma2: # rdx=ae
    cmpb $37,1(%rsi,%rdx); jne .Lpeep_norm
    lea 2(%rdx),%r8
.Lpeep_mb:
    cmpb $10,(%rsi,%r8); je .Lpeep_mb2
    cmpb $0,(%rsi,%r8); je .Lpeep_norm
    inc %r8; cmp $20,%r8; ja .Lpeep_norm; jmp .Lpeep_mb
.Lpeep_mb2: # r8=be rdx=ae
    cmpb $0,1(%rsi,%r8); jne .Lpeep_norm
    push %rsi; push %rdx; push %r8; call .Lpeep_tail; pop %r8; pop %rdx; pop %rsi
    test %rax,%rax; jz .Lpeep_norm
    mov %rax,%r9; dec %r9; sub %rcx,%r9; cmp %r8,%r9; jne .Lpeep_norm
    xor %r10,%r10; mov $1,%r11
.Lpeep_id:
    cmp %r8,%r10; jae .Lpeep_idd
    movzbq (%rsi,%r10),%rax; lea (%rcx,%r10),%r9; cmpb %al,(%rdi,%r9); je .Lpeep_idn
    xor %r11,%r11
.Lpeep_idn:
    inc %r10; jmp .Lpeep_id
.Lpeep_idd:
    test %r11,%r11; jnz .Lpeep_skip
    # reverse: alen=rdx-6 blen=r8-rdx-2
    mov %rdx,%r9; sub $6,%r9
    mov %r8,%r10; sub %rdx,%r10; sub $2,%r10
    cmpb $109,1(%rdi,%rcx); jne .Lpeep_norm
    cmpb $111,2(%rdi,%rcx); jne .Lpeep_norm
    cmpb $118,3(%rdi,%rcx); jne .Lpeep_norm
    cmpb $32,4(%rdi,%rcx); jne .Lpeep_norm
    cmpb $37,5(%rdi,%rcx); jne .Lpeep_norm
    lea 6(%rcx,%r10),%rax; cmpb $44,(%rdi,%rax); jne .Lpeep_norm
    lea 7(%rcx,%r10),%rax; cmpb $37,(%rdi,%rax); jne .Lpeep_norm
    xor %r11,%r11
.Lpeep_rb:
    cmp %r10,%r11; jae .Lpeep_rbd
    lea 2(%rdx,%r11),%rax; movzbq (%rsi,%rax),%rax
    lea 6(%rcx,%r11),%r8; cmpb %al,(%rdi,%r8); jne .Lpeep_norm
    inc %r11; jmp .Lpeep_rb
.Lpeep_rbd:
    xor %r11,%r11
.Lpeep_ra:
    cmp %r9,%r11; jae .Lpeep_skip
    movzbq 6(%rsi,%r11),%rax
    lea 8(%rcx,%r10),%r8; add %r11,%r8; cmpb %al,(%rdi,%r8); jne .Lpeep_norm
    inc %r11; jmp .Lpeep_ra
.Lpeep_skip:
    ret
.Lpeep_suppress: ret
.Lpeep_norm:
    xor %rdx,%rdx
1:  cmpb $0,(%rsi,%rdx); je 2f; inc %rdx; jmp 1b
2:  call emit
    # fallthrough: line peephole (rewrites only last line)
peep_line:
    call peep_trap
    mov outpos(%rip),%rax; cmp $30,%rax; jb .Lpl_ret
    lea outbuf(%rip),%rdi
    cmpb $10,-1(%rdi,%rax); jne .Lpl_ret
    lea -1(%rax),%rcx
.Lpl_ls:
    test %rcx,%rcx; jz .Lpl_ret
    cmpb $10,-1(%rdi,%rcx); je .Lpl_lsd
    dec %rcx; mov %rax,%rdx; sub %rcx,%rdx; cmp $32,%rdx; ja .Lpl_ret; jmp .Lpl_ls
.Lpl_lsd: # rcx=last start, rax=pos
    cmp $15,%rcx; jb .Lpl_ret
    lea -1(%rcx),%r8
.Lpl_ps:
    test %r8,%r8; jz .Lpl_psd
    cmpb $10,-1(%rdi,%r8); je .Lpl_psd
    dec %r8; mov %rcx,%rdx; sub %r8,%rdx; cmp $32,%rdx; ja .Lpl_ret; jmp .Lpl_ps
.Lpl_psd: # r8=prev start; prev end rcx-1, last end rax-1
    # both lines start " mov "
    cmpb $32,(%rdi,%rcx); jne .Lpl_ret
    cmpb $109,1(%rdi,%rcx); jne .Lpl_ret
    cmpb $111,2(%rdi,%rcx); jne .Lpl_ret
    cmpb $118,3(%rdi,%rcx); jne .Lpl_ret
    cmpb $32,4(%rdi,%rcx); jne .Lpl_ret
    cmpb $32,(%rdi,%r8); jne .Lpl_ret
    cmpb $109,1(%rdi,%r8); jne .Lpl_ret
    cmpb $111,2(%rdi,%r8); jne .Lpl_ret
    cmpb $118,3(%rdi,%r8); jne .Lpl_ret
    cmpb $32,4(%rdi,%r8); jne .Lpl_ret
    cmpb $37,5(%rdi,%rcx); je .Lpl_pat2
    # pattern1: prev " mov %A,SLOT", last " mov SLOT,%B"
    cmpb $37,5(%rdi,%r8); jne .Lpl_ret
    lea 5(%rcx),%r9
.Lpl_f1:
    lea -1(%rax),%rdx; cmp %rdx,%r9; jae .Lpl_ret
    cmpb $44,(%rdi,%r9); je .Lpl_f1d
    inc %r9; jmp .Lpl_f1
.Lpl_f1d: # r9=comma in last; slot=[rcx+5,r9), B=[r9+2,rax-1)
    cmpb $37,1(%rdi,%r9); jne .Lpl_ret
    cmpb $40,-6(%rdi,%r9); jne .Lpl_ret
    cmpb $37,-5(%rdi,%r9); jne .Lpl_ret
    cmpb $114,-4(%rdi,%r9); jne .Lpl_ret
    cmpb $98,-3(%rdi,%r9); jne .Lpl_ret
    cmpb $112,-2(%rdi,%r9); jne .Lpl_ret
    cmpb $41,-1(%rdi,%r9); jne .Lpl_ret
    lea 6(%r8),%r10
.Lpl_f2:
    lea -1(%rcx),%rdx; cmp %rdx,%r10; jae .Lpl_ret
    cmpb $44,(%rdi,%r10); je .Lpl_f2d
    inc %r10; jmp .Lpl_f2
.Lpl_f2d: # r10=comma in prev; A=[r8+6,r10), prev slot=[r10+1,rcx-1)
    mov %r9,%rdx; sub %rcx,%rdx; sub $5,%rdx
    mov %rcx,%r11; dec %r11; sub %r10,%r11; dec %r11
    cmp %r11,%rdx; jne .Lpl_ret
    xor %r11,%r11
.Lpl_c1:
    cmp %rdx,%r11; jae .Lpl_c1d
    lea 5(%rcx,%r11),%rsi; movzbq (%rdi,%rsi),%rsi
    lea 1(%r10,%r11),%rdx; cmpb %sil,(%rdi,%rdx); jne .Lpl_ret
    mov %r9,%rdx; sub %rcx,%rdx; sub $5,%rdx
    inc %r11; jmp .Lpl_c1
.Lpl_c1d:
    # A len r10-r8-6, B len rax-1-r9-2; same reg -> drop last
    mov %r10,%rdx; sub %r8,%rdx; sub $6,%rdx
    mov %rax,%r11; dec %r11; sub %r9,%r11; sub $2,%r11
    cmp %r11,%rdx; jne .Lpl_rw
    xor %r11,%r11
.Lpl_c2:
    cmp %rdx,%r11; jae .Lpl_drop
    lea 6(%r8,%r11),%rsi; movzbq (%rdi,%rsi),%rsi
    lea 2(%r9,%r11),%rdx; cmpb %sil,(%rdi,%rdx); jne .Lpl_rw
    mov %r10,%rdx; sub %r8,%rdx; sub $6,%rdx
    inc %r11; jmp .Lpl_c2
.Lpl_drop:
    mov %rcx,outpos(%rip); ret
.Lpl_rw: # rewrite last as " mov %A,%B\n"
    lea (%rdi,%rcx),%rsi
    movl $0x766f6d20,(%rsi); movw $0x2520,4(%rsi); add $6,%rsi
    mov %r10,%rdx; sub %r8,%rdx; sub $6,%rdx; xor %r11,%r11
.Lpl_cpA:
    cmp %rdx,%r11; jae .Lpl_cpAd
    lea 6(%r8,%r11),%rax; movzbq (%rdi,%rax),%rax; mov %al,(%rsi,%r11)
    inc %r11; jmp .Lpl_cpA
.Lpl_cpAd:
    add %rdx,%rsi; movw $0x252c,(%rsi); add $2,%rsi
    mov outpos(%rip),%rax; mov %rax,%rdx; dec %rdx; sub %r9,%rdx; sub $2,%rdx
    xor %r11,%r11
.Lpl_cpB:
    cmp %rdx,%r11; jae .Lpl_cpBd
    lea 2(%r9,%r11),%rax; movzbq (%rdi,%rax),%rax; mov %al,(%rsi,%r11)
    inc %r11; jmp .Lpl_cpB
.Lpl_cpBd:
    add %rdx,%rsi; movb $10,(%rsi); inc %rsi
    sub %rdi,%rsi; mov %rsi,outpos(%rip); ret
.Lpl_pat2: # last " mov %A,SLOT", prev " mov SLOT,%A" -> drop last
    cmpb $37,5(%rdi,%r8); je .Lpl_ret
    lea 6(%rcx),%r9
.Lpl_g1:
    lea -1(%rax),%rdx; cmp %rdx,%r9; jae .Lpl_ret
    cmpb $44,(%rdi,%r9); je .Lpl_g1d
    inc %r9; jmp .Lpl_g1
.Lpl_g1d: # r9=comma last; A=[rcx+6,r9), slot=[r9+1,rax-1)
    lea -1(%rax),%rdx
    cmpb $41,-1(%rdi,%rdx); jne .Lpl_ret
    cmpb $112,-2(%rdi,%rdx); jne .Lpl_ret
    cmpb $98,-3(%rdi,%rdx); jne .Lpl_ret
    cmpb $114,-4(%rdi,%rdx); jne .Lpl_ret
    cmpb $37,-5(%rdi,%rdx); jne .Lpl_ret
    cmpb $40,-6(%rdi,%rdx); jne .Lpl_ret
    lea 5(%r8),%r10
.Lpl_g2:
    lea -1(%rcx),%rdx; cmp %rdx,%r10; jae .Lpl_ret
    cmpb $44,(%rdi,%r10); je .Lpl_g2d
    inc %r10; jmp .Lpl_g2
.Lpl_g2d: # r10=comma prev; prev slot=[r8+5,r10), prev reg=[r10+2,rcx-1)
    cmpb $37,1(%rdi,%r10); jne .Lpl_ret
    mov %rax,%rdx; dec %rdx; sub %r9,%rdx; dec %rdx
    mov %r10,%r11; sub %r8,%r11; sub $5,%r11
    cmp %r11,%rdx; jne .Lpl_ret
    xor %r11,%r11
.Lpl_c3:
    cmp %rdx,%r11; jae .Lpl_c3d
    lea 1(%r9,%r11),%rsi; movzbq (%rdi,%rsi),%rsi
    lea 5(%r8,%r11),%rdx; cmpb %sil,(%rdi,%rdx); jne .Lpl_ret
    mov %rax,%rdx; dec %rdx; sub %r9,%rdx; dec %rdx
    inc %r11; jmp .Lpl_c3
.Lpl_c3d:
    mov %r9,%rdx; sub %rcx,%rdx; sub $6,%rdx
    mov %rcx,%r11; dec %r11; sub %r10,%r11; sub $2,%r11
    cmp %r11,%rdx; jne .Lpl_ret
    xor %r11,%r11
.Lpl_c4:
    cmp %rdx,%r11; jae .Lpl_drop
    lea 6(%rcx,%r11),%rsi; movzbq (%rdi,%rsi),%rsi
    lea 2(%r10,%r11),%rdx; cmpb %sil,(%rdi,%rdx); jne .Lpl_ret
    mov %r9,%rdx; sub %rcx,%rdx; sub $6,%rdx
    inc %r11; jmp .Lpl_c4
.Lpl_ret:
    ret
# trap-if peephole: jcc .LelseN / jmp .Ltrap101 / [mov %rax,X] /
# .LelseN:  ->  j<inv> .Ltrap101 / .LelseN:   (jmp form -> label only)
peep_prev_start: # rdi=buf rax=end(after \n) -> rax=start or -1
    lea -1(%rax),%rcx
1:  test %rcx,%rcx; jz 9f
    cmpb $10,-1(%rdi,%rcx); je 8f
    dec %rcx; mov %rax,%rdx; sub %rcx,%rdx; cmp $64,%rdx; ja 9f; jmp 1b
8:  mov %rcx,%rax; ret
9:  mov $-1,%rax; ret
peep_trap:
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov outpos(%rip),%rbx; cmp $30,%rbx; jb .Lpt_ret
    lea outbuf(%rip),%rdi
    cmpb $10,-1(%rdi,%rbx); jne .Lpt_ret
    mov %rbx,%rax; call peep_prev_start; cmp $0,%rax; jl .Lpt_ret
    mov %rax,%r12 # label start
    cmpb $46,(%rdi,%r12); jne .Lpt_ret
    cmpb $76,1(%rdi,%r12); jne .Lpt_ret
    cmpb $101,2(%rdi,%r12); jne .Lpt_ret
    cmpb $108,3(%rdi,%r12); jne .Lpt_ret
    cmpb $115,4(%rdi,%r12); jne .Lpt_ret
    cmpb $101,5(%rdi,%r12); jne .Lpt_ret
    cmpb $58,-2(%rdi,%rbx); jne .Lpt_ret
    mov %r12,%rax; call peep_prev_start; cmp $0,%rax; jl .Lpt_ret
    mov %rax,%r13 # prev start
    # prev == " jmp .Ltrap101\n" (15) ?
    mov %r12,%rax; sub %r13,%rax; cmp $15,%rax; je .Lpt_jmpchk
    # optional " mov %rax,...\n"
    cmpb $32,(%rdi,%r13); jne .Lpt_ret
    cmpb $109,1(%rdi,%r13); jne .Lpt_ret
    cmpb $111,2(%rdi,%r13); jne .Lpt_ret
    cmpb $118,3(%rdi,%r13); jne .Lpt_ret
    cmpb $32,4(%rdi,%r13); jne .Lpt_ret
    cmpb $37,5(%rdi,%r13); jne .Lpt_ret
    cmpb $97,6(%rdi,%r13); jne .Lpt_ret
    cmpb $120,7(%rdi,%r13); jne .Lpt_ret
    cmpb $44,8(%rdi,%r13); jne .Lpt_ret
    mov %r13,%rax; call peep_prev_start; cmp $0,%rax; jl .Lpt_ret
    mov %rax,%r13
    mov %r12,%rax; sub %r13,%rax; cmp $15,%rax; jb .Lpt_ret
    # jmp line is first 15 of [r13, movstart) ; verify below via bytes
.Lpt_jmpchk:
    lea s_jmp_trap(%rip),%rsi; xor %rcx,%rcx
.Lpt_jc1:
    cmp $15,%rcx; jae .Lpt_jcok
    movzbq (%rsi,%rcx),%rax; lea (%r13,%rcx),%rdx
    cmpb %al,(%rdi,%rdx); jne .Lpt_ret
    inc %rcx; jmp .Lpt_jc1
.Lpt_jcok:
    # if mov form, jmp line must end exactly at mov start: r13+15 is
    # either r12 (no mov) or start of mov line; both fine since bytes
    # matched and next line checked separately. But ensure char at
    # r13+14 is \n (in s_jmp_trap) - done.
    mov %r13,%rax; call peep_prev_start; cmp $0,%rax; jl .Lpt_ret
    mov %rax,%r14 # jcc start
    cmpb $32,(%rdi,%r14); jne .Lpt_ret
    cmpb $106,1(%rdi,%r14); jne .Lpt_ret
    # find space after cc
    lea 2(%r14),%r15
.Lpt_sp:
    cmp %r13,%r15; jae .Lpt_ret
    cmpb $32,(%rdi,%r15); je .Lpt_spok
    inc %r15; jmp .Lpt_sp
.Lpt_spok: # cc = [r14+2, r15), target = [r15+1, r13-1)
    mov %r13,%rax; dec %rax; sub %r15,%rax; dec %rax # target len
    mov %rbx,%rcx; sub %r12,%rcx; sub $2,%rcx # label len minus :\n
    cmp %rcx,%rax; jne .Lpt_ret
    xor %rcx,%rcx
.Lpt_tc:
    cmp %rax,%rcx; jae .Lpt_tok
    lea 1(%r15,%rcx),%rdx; movzbq (%rdi,%rdx),%rdx
    lea (%r12,%rcx),%rsi; cmpb %dl,(%rdi,%rsi); jne .Lpt_ret
    inc %rcx; jmp .Lpt_tc
.Lpt_tok:
    mov %r15,%rax; sub %r14,%rax; sub $2,%rax # cc len in rax
    cmp $2,%rax; je .Lpt_cc2
    cmp $1,%rax; jne .Lpt_ret
    movzbq 2(%rdi,%r14),%rcx
    cmp $108,%rcx; je .Lpt_inv_ge
    cmp $103,%rcx; je .Lpt_inv_le
    cmp $101,%rcx; je .Lpt_inv_ne
    cmp $98,%rcx; je .Lpt_inv_ae
    cmp $97,%rcx; je .Lpt_inv_be
    jmp .Lpt_ret
.Lpt_cc2:
    movzbq 2(%rdi,%r14),%rcx; movzbq 3(%rdi,%r14),%rdx
    cmp $109,%rcx; jne .Lpt_cc2a
    cmp $112,%rdx; je .Lpt_uncond
    jmp .Lpt_ret
.Lpt_cc2a:
    cmp $108,%rcx; jne .Lpt_cc2b
    cmp $101,%rdx; je .Lpt_inv_g; jmp .Lpt_ret
.Lpt_cc2b:
    cmp $103,%rcx; jne .Lpt_cc2c
    cmp $101,%rdx; je .Lpt_inv_l; jmp .Lpt_ret
.Lpt_cc2c:
    cmp $110,%rcx; jne .Lpt_cc2d
    cmp $101,%rdx; je .Lpt_inv_e; jmp .Lpt_ret
.Lpt_cc2d:
    cmp $98,%rcx; jne .Lpt_cc2e
    cmp $101,%rdx; je .Lpt_inv_a; jmp .Lpt_ret
.Lpt_cc2e:
    cmp $97,%rcx; jne .Lpt_ret
    cmp $101,%rdx; je .Lpt_inv_b; jmp .Lpt_ret
.Lpt_inv_ge: lea .Lpt_s_ge(%rip),%rsi; jmp .Lpt_write
.Lpt_inv_le: lea .Lpt_s_le(%rip),%rsi; jmp .Lpt_write
.Lpt_inv_ne: lea .Lpt_s_ne(%rip),%rsi; jmp .Lpt_write
.Lpt_inv_ae: lea .Lpt_s_ae(%rip),%rsi; jmp .Lpt_write
.Lpt_inv_be: lea .Lpt_s_be(%rip),%rsi; jmp .Lpt_write
.Lpt_inv_g: lea .Lpt_s_g(%rip),%rsi; jmp .Lpt_write
.Lpt_inv_l: lea .Lpt_s_l(%rip),%rsi; jmp .Lpt_write
.Lpt_inv_e: lea .Lpt_s_e(%rip),%rsi; jmp .Lpt_write
.Lpt_inv_a: lea .Lpt_s_a(%rip),%rsi; jmp .Lpt_write
.Lpt_inv_b: lea .Lpt_s_b(%rip),%rsi; jmp .Lpt_write
.Lpt_s_ge: .asciz " jge .Ltrap101\n"
.Lpt_s_le: .asciz " jle .Ltrap101\n"
.Lpt_s_ne: .asciz " jne .Ltrap101\n"
.Lpt_s_ae: .asciz " jae .Ltrap101\n"
.Lpt_s_be: .asciz " jbe .Ltrap101\n"
.Lpt_s_g: .asciz " jg .Ltrap101\n"
.Lpt_s_l: .asciz " jl .Ltrap101\n"
.Lpt_s_e: .asciz " je .Ltrap101\n"
.Lpt_s_a: .asciz " ja .Ltrap101\n"
.Lpt_s_b: .asciz " jb .Ltrap101\n"
.Lpt_write: # rsi = jump line cstr; write at r14, then label
    lea (%rdi,%r14),%rdx; xor %rcx,%rcx
.Lpt_w1:
    movzbq (%rsi,%rcx),%rax; test %rax,%rax; jz .Lpt_w2
    mov %al,(%rdx,%rcx); inc %rcx; jmp .Lpt_w1
.Lpt_w2:
    add %rcx,%rdx; jmp .Lpt_label
.Lpt_uncond:
    lea (%rdi,%r14),%rdx
.Lpt_label: # copy label [r12,rbx) to rdx
    xor %rcx,%rcx
.Lpt_w3:
    lea (%r12,%rcx),%rax; cmp %rbx,%rax; jae .Lpt_done
    movzbq (%rdi,%rax),%rax; mov %al,(%rdx,%rcx); inc %rcx; jmp .Lpt_w3
.Lpt_done:
    add %rcx,%rdx; sub %rdi,%rdx; mov %rdx,outpos(%rip)
.Lpt_ret:
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx; ret
emitnum: # rax unsigned
    push %rbx; sub $32,%rsp; lea 32(%rsp),%rbx; mov $10,%rcx
1:  xor %rdx,%rdx; div %rcx; add $48,%dl; dec %rbx; mov %dl,(%rbx); test %rax,%rax; jnz 1b
    mov %rbx,%rsi; lea 32(%rsp),%rdx; sub %rbx,%rdx; call emit
    add $32,%rsp; pop %rbx; ret
emitlabel: # rax=id, prefix in rsi cstr e.g. ".L"
    push %rax; call emits; pop %rax; jmp emitnum

