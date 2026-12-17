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
    movq $0,outpos(%rip)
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
# fix stack order above: pops must mirror pushes rbx,r12,r13
skiptype: # consume until , ) { = ; at depth0 (identifiers, <>,[],&,*,digits)
1:  call peekc; test %rax,%rax; jz 9f
    cmp $44,%rax; je 9f; cmp $41,%rax; je 9f; cmp $123,%rax; je 9f; cmp $61,%rax; je 9f; cmp $59,%rax; je 9f
    incq pos(%rip); jmp 1b
9:  ret

parse_program:
1:  call peekc; test %rax,%rax; jz 9f; call parse_fn; jmp 1b
9:  ret
parse_fn:
    mov $1,%rdi; call acceptkw; test %rax,%rax; jz die
    call peekident; test %rdx,%rdx; jz die
    push %rax; push %rdx; add %rdx,pos(%rip)
    pop %rdx; pop %rax; push %rax; push %rdx; call emitfnlabel
    lea s_colon(%rip),%rsi; call emits
    lea s_prolog(%rip),%rsi; call emits
    movq $0,varcount(%rip)
    mov $40,%rdi; call expectc
    xor %rbx,%rbx
1:  mov $41,%rdi; call acceptc; test %rax,%rax; jnz 3f
    call peekident; test %rdx,%rdx; jz die; add %rdx,pos(%rip); call addvar
    push %rbx; mov $58,%rdi; call acceptc; call skiptype; pop %rbx
    inc %rbx; mov $44,%rdi; call acceptc; jmp 1b
3:  # spill params rbx count
    xor %rcx,%rcx
4:  cmp %rbx,%rcx; jae 5f; push %rcx; push %rbx
    lea s_movspill(%rip),%rsi; call emits
    pop %rbx; pop %rcx; push %rcx; push %rbx
    lea argregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi; call emits
    lea s_comma_slot(%rip),%rsi; call emits
    pop %rbx; pop %rcx; push %rcx; push %rbx
    lea 1(%rcx),%rax; imul $8,%rax; call emitnum
    lea s_rbp_nl(%rip),%rsi; call emits
    pop %rbx; pop %rcx; inc %rcx; jmp 4b
5:  pop %rdx; pop %rax
    # optional -> type
    call peekc; cmp $45,%rax; jne 6f; incq pos(%rip); mov $62,%rdi; call expectc; call skiptype
6:  call parse_block
    lea s_epilog(%rip),%rsi; call emits; ret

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
    push %rax; lea s_movstore(%rip),%rsi; call emits; pop %rax; imul $8,%rax; call emitnum
    lea s_rbp_nl(%rip),%rsi; call emits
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
    pop %rdx; pop %rax; call addvar; push %rax
    lea s_movstore(%rip),%rsi; call emits; pop %rax; imul $8,%rax; call emitnum
    lea s_rbp_nl(%rip),%rsi; call emits
    mov $59,%rdi; call expectc; ret
do_return:
    call parse_expr; lea s_ret(%rip),%rsi; call emits
    mov $59,%rdi; call expectc; ret
do_if:
    incq labelctr(%rip); mov labelctr(%rip),%rbx; push %rbx
    call parse_expr
    lea s_testje(%rip),%rsi; call emits; pop %rax; push %rax; lea s_Lelse(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
    call parse_block
    lea s_jmp(%rip),%rsi; call emits; mov (%rsp),%rax; lea s_Lend(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
    mov (%rsp),%rax; lea s_Lelse(%rip),%rsi; call emitlabel; lea s_colon(%rip),%rsi; call emits
    mov $5,%rdi; call acceptkw; test %rax,%rax; jz 1f; call parse_block
1:  pop %rax; lea s_Lend(%rip),%rsi; call emitlabel; lea s_colon(%rip),%rsi; call emits; ret
do_while:
    incq labelctr(%rip); mov labelctr(%rip),%rax; push %rax
    lea s_Lloop(%rip),%rsi; call emitlabel; lea s_colon(%rip),%rsi; call emits
    call parse_expr
    lea s_testje(%rip),%rsi; call emits; mov (%rsp),%rax; lea s_Lend(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
    call parse_block
    lea s_jmp(%rip),%rsi; call emits; mov (%rsp),%rax; lea s_Lloop(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
    pop %rax; lea s_Lend(%rip),%rsi; call emitlabel; lea s_colon(%rip),%rsi; call emits; ret

# expressions: result rax
parse_expr: jmp parse_cmp
parse_cmp:
    call parse_add
1:  call skip; mov pos(%rip),%rax; cmp endp(%rip),%rax; jae 9f
    movzbq (%rax),%rcx; xor %rdx,%rdx
    cmp $61,%rcx; je 2f; cmp $33,%rcx; je 2f; cmp $60,%rcx; je 3f; cmp $62,%rcx; je 3f; jmp 9f
2:  cmpb $61,1(%rax); jne 9f; mov $2,%rdx; jmp 4f
3:  cmpb $61,1(%rax); jne 4f; mov $1,%rdx
4:  # rcx op, rdx has_eq(2 for ==/!= len2,1 for <=/>=,0 plain)
    push %rcx; push %rdx
    lea s_push(%rip),%rsi; call emits
    pop %rdx; pop %rcx; push %rcx; push %rdx
    test %rdx,%rdx; jz 5f; addq $2,pos(%rip); jmp 6f
5:  incq pos(%rip)
6:  call parse_add
    lea s_cmp(%rip),%rsi; call emits
    pop %rdx; pop %rcx
    cmp $61,%rcx; je 20f; cmp $33,%rcx; je 21f; cmp $60,%rcx; je 22f
    test %rdx,%rdx; jnz 24f; lea s_setg(%rip),%rsi; jmp 30f
24: lea s_setge(%rip),%rsi; jmp 30f
20: lea s_sete(%rip),%rsi; jmp 30f
21: lea s_setne(%rip),%rsi; jmp 30f
22: test %rdx,%rdx; jnz 23f; lea s_setl(%rip),%rsi; jmp 30f
23: lea s_setle(%rip),%rsi
30: call emits; lea s_movzb(%rip),%rsi; call emits; jmp 1b
9:  ret
parse_add:
    call parse_mul
1:  call peekc; cmp $43,%rax; je 2f; cmp $45,%rax; je 2f; ret
2:  push %rax; lea s_push(%rip),%rsi; call emits; incq pos(%rip); call parse_mul
    lea s_poprcx(%rip),%rsi; call emits; pop %rax
    cmp $43,%rax; je 3f; lea s_sub(%rip),%rsi; jmp 4f
3:  lea s_add(%rip),%rsi
4:  call emits; jmp 1b
parse_mul:
    call parse_unary
1:  call peekc; cmp $42,%rax; je 2f; cmp $47,%rax; je 2f; cmp $37,%rax; je 2f; ret
2:  push %rax; lea s_push(%rip),%rsi; call emits; incq pos(%rip); call parse_unary
    lea s_poprcx(%rip),%rsi; call emits; pop %rax
    cmp $42,%rax; je 3f; cmp $47,%rax; je 4f; lea s_mod(%rip),%rsi; jmp 5f
3:  lea s_imul(%rip),%rsi; jmp 5f
4:  lea s_div(%rip),%rsi
5:  call emits; jmp 1b
parse_unary:
    mov $45,%rdi; call acceptc; test %rax,%rax; jz 1f
    call parse_unary; lea s_neg(%rip),%rsi; call emits; ret
1:  mov $33,%rdi; call acceptc; test %rax,%rax; jz parse_atom
    call parse_unary; lea s_not(%rip),%rsi; call emits; ret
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
    mov $40,%rdi; call acceptc; test %rax,%rax; jnz do_call
    pop %rdx; pop %rax; call findvar; test %rax,%rax; jz die
    push %rax; lea s_movload(%rip),%rsi; call emits; pop %rax; imul $8,%rax; call emitnum
    lea s_rbp_rax(%rip),%rsi; call emits; ret
20: pop %rdx; pop %rax; add %rdx,pos(%rip); lea s_one(%rip),%rsi; jmp emits
21: pop %rdx; pop %rax; add %rdx,pos(%rip); lea s_zero(%rip),%rsi; jmp emits
do_call: # name on stack ptr,len ; '(' consumed
    xor %rbx,%rbx
1:  mov $41,%rdi; call acceptc; test %rax,%rax; jnz 3f
    push %rbx; call parse_expr; pop %rbx
    push %rbx; lea s_push(%rip),%rsi; call emits; pop %rbx; inc %rbx
    mov $44,%rdi; call acceptc; jmp 1b
3:  # pop args reverse into regs
    mov %rbx,%rcx
4:  test %rcx,%rcx; jz 5f; dec %rcx; push %rcx; push %rbx
    lea s_pop(%rip),%rsi; call emits
    pop %rbx; pop %rcx; push %rcx; push %rbx
    lea argregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi; call emits; lea s_nl(%rip),%rsi; call emits
    pop %rbx; pop %rcx; jmp 4b
5:  lea s_call(%rip),%rsi; call emits
    pop %rdx; pop %rax; call emitfnlabel; lea s_nl(%rip),%rsi; call emits; ret
parse_number:
    xor %rbx,%rbx
1:  mov pos(%rip),%rax; cmp endp(%rip),%rax; jae 9f; movzbq (%rax),%rcx
    cmp $48,%rcx; jb 9f; cmp $57,%rcx; ja 9f
    imul $10,%rbx; sub $48,%rcx; add %rcx,%rbx; incq pos(%rip); jmp 1b
9:  lea s_movimm(%rip),%rsi; call emits; mov %rbx,%rax; call emitnum; lea s_immend(%rip),%rsi; jmp emits
parse_number_bn: # Bangla digits U+09E6..U+09EF = E0 A7 A6..AF, mixed with ASCII
    xor %rbx,%rbx
1:  mov pos(%rip),%rax; cmp endp(%rip),%rax; jae 9f; movzbq (%rax),%rcx
    cmp $48,%rcx; jb 2f; cmp $57,%rcx; ja 2f
    imul $10,%rbx; sub $48,%rcx; add %rcx,%rbx; incq pos(%rip); jmp 1b
2:  cmp $224,%rcx; jne 9f; cmpb $167,1(%rax); jne 9f
    movzbq 2(%rax),%rcx; cmp $166,%rcx; jb 9f; cmp $175,%rcx; ja 9f
    imul $10,%rbx; sub $166,%rcx; add %rcx,%rbx; addq $3,pos(%rip); jmp 1b
9:  lea s_movimm(%rip),%rsi; call emits; mov %rbx,%rax; call emitnum; lea s_immend(%rip),%rsi; jmp emits

    .section .rodata
s_err: .ascii "error\n"
s_header: .asciz ".text\n.globl _start\n_start:\n call main\n mov %rax,%rdi\n mov $60,%rax\n syscall\n"
s_colon: .asciz ":\n"
s_nl: .asciz "\n"
s_fn: .asciz "fn_"
s_main: .asciz "main"
s_prolog: .asciz " push %rbp\n mov %rsp,%rbp\n sub $1024,%rsp\n"
s_epilog: .asciz " xor %eax,%eax\n leave\n ret\n"
s_ret: .asciz " leave\n ret\n"
s_movspill: .asciz " mov "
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
s_neg: .asciz " neg %rax\n"
s_not: .asciz " test %rax,%rax\n sete %al\n movzbq %al,%rax\n"
s_one: .asciz " mov $1,%rax\n"; s_zero: .asciz " xor %eax,%eax\n"
s_movimm: .asciz " mov $"
s_immend: .asciz ",%rax\n"
s_call: .asciz " call "
s_testje: .asciz " test %rax,%rax\n je "
s_jmp: .asciz " jmp "
s_Lelse: .asciz ".Lelse"; s_Lend: .asciz ".Lend"; s_Lloop: .asciz ".Lloop"
r_rdi: .asciz "%rdi"; r_rsi: .asciz "%rsi"; r_rdx: .asciz "%rdx"
r_rcx: .asciz "%rcx"; r_r8: .asciz "%r8"; r_r9: .asciz "%r9"
argregs: .quad r_rdi,r_rsi,r_rdx,r_rcx,r_r8,r_r9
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
vars: .skip 128*24
srcbuf: .skip 1048576
outbuf: .skip 1048576
