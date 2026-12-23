# Pirbaba seed compiler module: lexer (included by compiler/seed/main.s, in order).
# ---- lexer helpers ----
skip:
    mov pos(%rip),%rax; mov endp(%rip),%rcx
1:  cmp %rcx,%rax; jae 9f; movzbq (%rax),%rdx
    cmp $32,%rdx; je 8f; cmp $9,%rdx; je 8f; cmp $10,%rdx; je 8f; cmp $13,%rdx; je 8f
    cmp $47,%rdx; jne 9f; lea 1(%rax),%rdx; cmp %rcx,%rdx; jae 9f
    cmpb $47,1(%rax); je 2f; cmpb $42,1(%rax); jne 9f
    add $2,%rax
3:  lea 1(%rax),%rdx; cmp %rcx,%rdx; jae 9f
    cmpb $42,(%rax); jne 4f; cmpb $47,1(%rax); je 5f
4:  inc %rax; jmp 3b
5:  add $2,%rax; jmp 1b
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
kw_name_ok: # rax kwid -> rax kwid if hard-reserved name, else 0
    cmp $1,%rax; je 9f; cmp $14,%rax; je 9f; cmp $16,%rax; je 9f
    cmp $18,%rax; je 9f; cmp $19,%rax; je 9f; cmp $21,%rax; je 9f
    cmp $22,%rax; je 9f; cmp $37,%rax; je 9f; cmp $40,%rax; je 9f
    cmp $58,%rax; je 9f; cmp $63,%rax; je 9f; cmp $78,%rax; je 9f
    cmp $104,%rax; je 9f
    cmp $24,%rax; jb 8f; cmp $31,%rax; jbe 9f
    cmp $38,%rax; je 9f; cmp $39,%rax; je 9f
    cmp $45,%rax; jb 8f; cmp $56,%rax; jbe 9f
    cmp $59,%rax; jb 8f; cmp $61,%rax; jbe 9f
    cmp $66,%rax; jb 8f; cmp $70,%rax; jbe 9f
    cmp $74,%rax; je 9f; cmp $76,%rax; je 9f; cmp $77,%rax; je 9f
    cmp $91,%rax; jb 8f; cmp $99,%rax; jbe 9f
    cmp $100,%rax; jb 8f; cmp $103,%rax; jbe 9f
    cmp $106,%rax; jb 8f; cmp $114,%rax; jbe 9f
    cmp $140,%rax; je 9f
    cmp $125,%rax; jb 8f; cmp $133,%rax; jbe 9f
8:  ret
9:  xor %eax,%eax; ret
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

