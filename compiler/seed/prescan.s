# Pirbaba seed compiler module: prescan (included by compiler/seed/main.s, in order).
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
    cmp $47,%rcx; jne 9f; lea 1(%rbx),%rcx; cmp endp(%rip),%rcx; jae 9f
    cmpb $47,1(%rbx); je 2f; cmpb $42,1(%rbx); jne 9f
    add $2,%rbx
3:  lea 1(%rbx),%rcx; cmp endp(%rip),%rcx; jae 9f
    cmpb $42,(%rbx); jne 4f; cmpb $47,1(%rbx); je 5f
4:  inc %rbx; jmp 3b
5:  add $2,%rbx; jmp 1b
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
    lea s_align(%rip),%rsi; call emits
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
    lea s_align(%rip),%rsi; call emits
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
    movq $0,lang_lit(%rip); ret
set_const: # rax=value
    mov %rax,const_val(%rip); movq $1,const_valid(%rip)
    movq $1,lang_lit(%rip); mov %rax,lang_litval(%rip)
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
    cmp $60,%rcx; je 7f; cmp $62,%rcx; je 7f
    jmp 6f
7:  cmpb %cl,1(%rax); je 9f; jmp 8f
6:
    cmp $61,%rcx; je 1f; cmp $33,%rcx; jne 9f
1:  cmpb $61,1(%rax); jne 9f
8:  mov $1,%rax; ret
9:  xor %eax,%eax; ret
peek_logic_op: # -> rax 1 if && or || follows (cond fusion must bail:
    # the comparison result has to materialize in %rax for the
    # short-circuit test in parse_and/parse_or)
    call skip; mov pos(%rip),%rax; cmp endp(%rip),%rax; jae 9f
    movzbq (%rax),%rcx
    cmp $38,%rcx; je 1f; cmp $124,%rcx; jne 9f
1:  cmpb %cl,1(%rax); jne 9f
    mov $1,%rax; ret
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
    # movq: dst may be a stack slot; bare mov $imm,mem is a
    # 32-bit store and leaves garbage in the upper half
    lea s_movqimm(%rip),%rsi; call emits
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
    # hot only; caller checked cond armed, no cmov, simple LHS,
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
emit_mod_fast: # hot x%var: rcx=divisor rax=x, pow2 fast path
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
    call parse_or; decq parse_depth(%rip); ret
parse_or:
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    call parse_and
parse_or_loop:
    call skip; mov pos(%rip),%rax; cmp endp(%rip),%rax; jae parse_or_done
    cmpb $124,(%rax); jne parse_or_done; cmpb $124,1(%rax); jne parse_or_done
    cmpq $2,expr_type(%rip); jne die_logic
    addq $2,pos(%rip)
    incq labelctr(%rip); mov labelctr(%rip),%rax; mov %rax,-8(%rbp)
    lea s_logic_or(%rip),%rsi; call emits
    mov -8(%rbp),%rax; lea s_Llogic(%rip),%rsi; call emitlabel
    lea s_nl(%rip),%rsi; call emits
    call parse_and
    cmpq $2,expr_type(%rip); jne die_logic
    lea s_and1_nl(%rip),%rsi; call emits
    mov -8(%rbp),%rax; lea s_Llogic(%rip),%rsi; call emitlabel
    lea s_colon_nl(%rip),%rsi; call emits
    movq $2,expr_type(%rip); movq $0,expr_aux(%rip); call clear_const
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    jmp parse_or_loop
parse_or_done:
    leave; ret
parse_and:
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    call parse_cmp
parse_and_loop:
    call skip; mov pos(%rip),%rax; cmp endp(%rip),%rax; jae parse_and_done
    cmpb $38,(%rax); jne parse_and_done; cmpb $38,1(%rax); jne parse_and_done
    cmpq $2,expr_type(%rip); jne die_logic
    addq $2,pos(%rip)
    incq labelctr(%rip); mov labelctr(%rip),%rax; mov %rax,-8(%rbp)
    lea s_logic_and(%rip),%rsi; call emits
    mov -8(%rbp),%rax; lea s_Llogic(%rip),%rsi; call emitlabel
    lea s_nl(%rip),%rsi; call emits
    call parse_cmp
    cmpq $2,expr_type(%rip); jne die_logic
    lea s_and1_nl(%rip),%rsi; call emits
    mov -8(%rbp),%rax; lea s_Llogic(%rip),%rsi; call emitlabel
    lea s_colon_nl(%rip),%rsi; call emits
    movq $2,expr_type(%rip); movq $0,expr_aux(%rip); call clear_const
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    jmp parse_and_loop
parse_and_done:
    leave; ret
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
4010: call parse_bitor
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
    cmpq $38,-96(%rbp); jb pc_no_lang; cmpq $48,-96(%rbp); jbe pc_lang
pc_no_lang:
    cmpq $8,-96(%rbp); je pc_str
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
4034: mov -136(%rbp),%rdi; call emit_fspill_lhs
    call parse_bitor
    mov fdest_done(%rip),%rax; mov %rax,-160(%rbp)
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    cmpq $28,expr_type(%rip); jne die_type
    cmpq $0,-152(%rbp); jl 4035f; cmpq $0,-160(%rbp); jne 4035f
    mov -152(%rbp),%rdi; call emit_movq_rax_xmm
4035: mov -136(%rbp),%rdi; call emit_frestore_lhs
    cmpq $0,-136(%rbp); jl 4040f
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
    call peek_logic_op; test %rax,%rax; jnz 4043f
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
pc_lang: # new scalar compare; lhs %rax -96 kind -48 op -56 eqflag
    push fdest(%rip); push fdest_done(%rip)
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    lea s_push(%rip),%rsi; call emits
    mov -56(%rbp),%rax; test %rax,%rax; jz pc_lang_op1
    addq $2,pos(%rip); jmp pc_lang_rhs
pc_lang_op1:
    incq pos(%rip)
pc_lang_rhs:
    call parse_bitor
    mov -96(%rbp),%rdi; call lang_rhs_ok
    lea s46s_mov_rax_rcx(%rip),%rsi; call emits
    lea s46s_pop_rax(%rip),%rsi; call emits
    xor %rsi,%rsi
    cmpq $61,-48(%rbp); je pc_lang_emit
    mov $1,%rsi; cmpq $33,-48(%rbp); je pc_lang_emit
    mov $2,%rsi; cmpq $60,-48(%rbp); jne pc_lang_gt
    cmpq $0,-56(%rbp); je pc_lang_emit; mov $3,%rsi; jmp pc_lang_emit
pc_lang_gt:
    mov $4,%rsi; cmpq $0,-56(%rbp); je pc_lang_emit; mov $5,%rsi
pc_lang_emit:
    mov -96(%rbp),%rdi; call lang_emit_cmp
    pop %rax; mov %rax,fdest_done(%rip)
    pop %rax; mov %rax,fdest(%rip)
    movq $2,expr_type(%rip); movq $2,-96(%rbp); movq $0,expr_aux(%rip)
    movq $0,-32(%rbp); call clear_const
    movq $0,-88(%rbp); movq $0,-80(%rbp)
    jmp pc_loop
pc_str: # REF-6 &str == / != contents
    cmpq $61,-48(%rbp); je pc_str_go; cmpq $33,-48(%rbp); jne die_type
pc_str_go: lea s_push(%rip),%rsi; call emits
    lea s_push_rdx(%rip),%rsi; call emits
    addq $2,pos(%rip)
    call parse_bitor
    cmpq $8,expr_type(%rip); jne die_type
    incq labelctr(%rip); mov labelctr(%rip),%rax; mov %rax,-152(%rbp)
    lea s_pop_rcx(%rip),%rsi; call emits
    lea s_pop_rsi(%rip),%rsi; call emits
    lea s_strcmp1(%rip),%rsi; call emits
    mov -152(%rbp),%rax; lea s_Lstrneq(%rip),%rsi; call emitlabel
    lea s_strcmp2(%rip),%rsi; call emits
    mov -152(%rbp),%rax; lea s_Lstrlp(%rip),%rsi; call emitlabel
    lea s_strcmp3(%rip),%rsi; call emits
    mov -152(%rbp),%rax; lea s_Lstreq(%rip),%rsi; call emitlabel
    lea s_strcmp4(%rip),%rsi; call emits
    mov -152(%rbp),%rax; lea s_Lstrneq(%rip),%rsi; call emitlabel
    lea s_strcmp5(%rip),%rsi; call emits
    mov -152(%rbp),%rax; lea s_Lstrlp(%rip),%rsi; call emitlabel
    lea s_nl(%rip),%rsi; call emits
    mov -152(%rbp),%rax; lea s_Lstreq(%rip),%rsi; call emitlabel
    lea s_strcmp6(%rip),%rsi; call emits
    mov -152(%rbp),%rax; lea s_Lstrend(%rip),%rsi; call emitlabel
    lea s_nl(%rip),%rsi; call emits
    mov -152(%rbp),%rax; lea s_Lstrneq(%rip),%rsi; call emitlabel
    lea s_strcmp7(%rip),%rsi; call emits
    mov -152(%rbp),%rax; lea s_Lstrend(%rip),%rsi; call emitlabel
    lea s_colon_nl2(%rip),%rsi; call emits
    cmpq $33,-48(%rbp); jne pc_str_done
    lea s_xor1(%rip),%rsi; call emits
pc_str_done: movq $2,expr_type(%rip); movq $2,-96(%rbp); movq $0,expr_aux(%rip)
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
    call parse_bitor
    mov expr_type(%rip),%rax; cmp -96(%rbp),%rax; jne die_type
    mov expr_aux(%rip),%rax; cmp -176(%rbp),%rax; jne die_type
    lea s_cmp(%rip),%rsi; call emits
    movq $2,expr_type(%rip); movq $2,-96(%rbp); movq $0,expr_aux(%rip)
    movq $0,-32(%rbp); call clear_const
    cmpq $0,-8(%rbp); je pc_ptr_setcc
    call peek_cmp_op; test %rax,%rax; jnz pc_ptr_setcc
    call peek_logic_op; test %rax,%rax; jnz pc_ptr_setcc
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
47: call parse_bitor
    cmpq $0,const_valid(%rip); je 48f
    # const RHS: fold or immediate cmp (truncate push+rhs)
    mov -72(%rbp),%rax; cmp flushctr(%rip),%rax; jne 48f
    mov -64(%rbp),%rax; mov %rax,outpos(%rip)
    jmp 70f
48: mov expr_type(%rip),%rax; cmp -96(%rbp),%rax; jne die_type
    lea s_cmp(%rip),%rsi; call emits; jmp 80f
50: cmpq $1,-96(%rbp); jne die_type
    # hot: interval-proven comparison folds (simple LHS only)
    cmpq $0,hot_depth(%rip); je 510f
    cmpq $0,-8(%rbp); je 510f
    cmpq $0,cmov_active(%rip); jne 510f
    cmpq $0,-80(%rbp); je 510f
    push %rax; call peek_cmp_op; test %rax,%rax; pop %rax; jnz 510f
    push %rax; call peek_logic_op; test %rax,%rax; pop %rax; jnz 510f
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
62: call parse_bitor; decq temp_depth(%rip)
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
    call peek_logic_op; test %rax,%rax; jnz 731f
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
71: # hot: interval-proven comparison vs const folds
    cmpq $0,hot_depth(%rip); je 712f
    cmpq $0,-8(%rbp); je 712f
    cmpq $0,cmov_active(%rip); jne 712f
    cmpq $0,-80(%rbp); jne 713f
    cmpq $0,-32(%rbp); je 712f
713: push %rax; call peek_cmp_op; test %rax,%rax; pop %rax; jnz 712f
    push %rax; call peek_logic_op; test %rax,%rax; pop %rax; jnz 712f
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
    call peek_logic_op; test %rax,%rax; jnz 81f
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


parse_bitor:
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    call parse_bitxor
    mov expr_type(%rip),%rax; mov %rax,-8(%rbp)
    mov expr_aux(%rip),%rax; mov %rax,-16(%rbp)
parse_bitor_loop:
    call peekc; cmp $124,%rax; jne parse_bitor_done
    mov %rax,-24(%rbp)
    mov pos(%rip),%rax; cmp endp(%rip),%rax; jae parse_bitor_done
    movzbq 1(%rax),%rax; cmp $124,%rax; je parse_bitor_done
    # validate LHS kind: 1 i64, 2 bool (not shift), 38..46 sized int
    cmpq $1,-8(%rbp); je parse_bitor_ok
    cmpq $2,-8(%rbp); je parse_bitor_bool
    cmpq $38,-8(%rbp); jb die_type
    cmpq $46,-8(%rbp); ja die_type
    jmp parse_bitor_ok
parse_bitor_bool:
    cmpq $60,-24(%rbp); je die_type
    cmpq $62,-24(%rbp); je die_type
parse_bitor_ok:
    push fdest(%rip); push fdest_done(%rip)
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    lea s_push(%rip),%rsi; call emits
    addq $1,pos(%rip)
    call parse_bitxor
    cmpq $38,-8(%rbp); jb parse_bitor_rhs_plain
    mov -8(%rbp),%rdi; call lang_rhs_ok; jmp parse_bitor_emit
parse_bitor_rhs_plain:
    mov expr_type(%rip),%rax; cmp -8(%rbp),%rax; jne die_type
parse_bitor_emit:
    lea s46s_mov_rax_rcx(%rip),%rsi; call emits
    lea s46s_pop_rax(%rip),%rsi; call emits
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; call lang_emit_bitop
    pop %rax; mov %rax,fdest_done(%rip)
    pop %rax; mov %rax,fdest(%rip)
    mov -8(%rbp),%rax; mov %rax,expr_type(%rip)
    mov -16(%rbp),%rax; mov %rax,expr_aux(%rip)
    call clear_const
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    jmp parse_bitor_loop
parse_bitor_done:
    leave; ret

parse_bitxor:
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    call parse_bitand
    mov expr_type(%rip),%rax; mov %rax,-8(%rbp)
    mov expr_aux(%rip),%rax; mov %rax,-16(%rbp)
parse_bitxor_loop:
    call peekc; cmp $94,%rax; jne parse_bitxor_done
    mov %rax,-24(%rbp)
    mov pos(%rip),%rax; cmp endp(%rip),%rax; jae parse_bitxor_done
    movzbq 1(%rax),%rax; cmp $94,%rax; je parse_bitxor_done
    # validate LHS kind: 1 i64, 2 bool (not shift), 38..46 sized int
    cmpq $1,-8(%rbp); je parse_bitxor_ok
    cmpq $2,-8(%rbp); je parse_bitxor_bool
    cmpq $38,-8(%rbp); jb die_type
    cmpq $46,-8(%rbp); ja die_type
    jmp parse_bitxor_ok
parse_bitxor_bool:
    cmpq $60,-24(%rbp); je die_type
    cmpq $62,-24(%rbp); je die_type
parse_bitxor_ok:
    push fdest(%rip); push fdest_done(%rip)
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    lea s_push(%rip),%rsi; call emits
    addq $1,pos(%rip)
    call parse_bitand
    cmpq $38,-8(%rbp); jb parse_bitxor_rhs_plain
    mov -8(%rbp),%rdi; call lang_rhs_ok; jmp parse_bitxor_emit
parse_bitxor_rhs_plain:
    mov expr_type(%rip),%rax; cmp -8(%rbp),%rax; jne die_type
parse_bitxor_emit:
    lea s46s_mov_rax_rcx(%rip),%rsi; call emits
    lea s46s_pop_rax(%rip),%rsi; call emits
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; call lang_emit_bitop
    pop %rax; mov %rax,fdest_done(%rip)
    pop %rax; mov %rax,fdest(%rip)
    mov -8(%rbp),%rax; mov %rax,expr_type(%rip)
    mov -16(%rbp),%rax; mov %rax,expr_aux(%rip)
    call clear_const
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    jmp parse_bitxor_loop
parse_bitxor_done:
    leave; ret

parse_bitand:
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    call parse_shift
    mov expr_type(%rip),%rax; mov %rax,-8(%rbp)
    mov expr_aux(%rip),%rax; mov %rax,-16(%rbp)
parse_bitand_loop:
    call peekc; cmp $38,%rax; jne parse_bitand_done
    mov %rax,-24(%rbp)
    mov pos(%rip),%rax; cmp endp(%rip),%rax; jae parse_bitand_done
    movzbq 1(%rax),%rax; cmp $38,%rax; je parse_bitand_done
    # validate LHS kind: 1 i64, 2 bool (not shift), 38..46 sized int
    cmpq $1,-8(%rbp); je parse_bitand_ok
    cmpq $2,-8(%rbp); je parse_bitand_bool
    cmpq $38,-8(%rbp); jb die_type
    cmpq $46,-8(%rbp); ja die_type
    jmp parse_bitand_ok
parse_bitand_bool:
    cmpq $60,-24(%rbp); je die_type
    cmpq $62,-24(%rbp); je die_type
parse_bitand_ok:
    push fdest(%rip); push fdest_done(%rip)
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    lea s_push(%rip),%rsi; call emits
    addq $1,pos(%rip)
    call parse_shift
    cmpq $38,-8(%rbp); jb parse_bitand_rhs_plain
    mov -8(%rbp),%rdi; call lang_rhs_ok; jmp parse_bitand_emit
parse_bitand_rhs_plain:
    mov expr_type(%rip),%rax; cmp -8(%rbp),%rax; jne die_type
parse_bitand_emit:
    lea s46s_mov_rax_rcx(%rip),%rsi; call emits
    lea s46s_pop_rax(%rip),%rsi; call emits
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; call lang_emit_bitop
    pop %rax; mov %rax,fdest_done(%rip)
    pop %rax; mov %rax,fdest(%rip)
    mov -8(%rbp),%rax; mov %rax,expr_type(%rip)
    mov -16(%rbp),%rax; mov %rax,expr_aux(%rip)
    call clear_const
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    jmp parse_bitand_loop
parse_bitand_done:
    leave; ret

parse_shift:
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    call parse_add
    mov expr_type(%rip),%rax; mov %rax,-8(%rbp)
    mov expr_aux(%rip),%rax; mov %rax,-16(%rbp)
parse_shift_loop:
    call peekc; cmp $60,%rax; je parse_shift_chk
    cmp $62,%rax; jne parse_shift_done
parse_shift_chk:
    mov %rax,-24(%rbp)
    mov pos(%rip),%rax; cmp endp(%rip),%rax; jae parse_shift_done
    movzbq 1(%rax),%rax; cmp -24(%rbp),%rax; jne parse_shift_done
    cmpq $1,-8(%rbp); je parse_shift_ok
    cmpq $38,-8(%rbp); jb die_type
    cmpq $46,-8(%rbp); ja die_type
parse_shift_ok:
    push fdest(%rip); push fdest_done(%rip)
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    lea s_push(%rip),%rsi; call emits
    addq $2,pos(%rip)
    call parse_add
    cmpq $38,-8(%rbp); jb parse_shift_rhs_plain
    mov -8(%rbp),%rdi; call lang_rhs_ok; jmp parse_shift_emit
parse_shift_rhs_plain:
    mov expr_type(%rip),%rax; cmp -8(%rbp),%rax; jne die_type
parse_shift_emit:
    lea s46s_mov_rax_rcx(%rip),%rsi; call emits
    lea s46s_pop_rax(%rip),%rsi; call emits
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; call lang_emit_bitop
    pop %rax; mov %rax,fdest_done(%rip)
    pop %rax; mov %rax,fdest(%rip)
    mov -8(%rbp),%rax; mov %rax,expr_type(%rip)
    mov -16(%rbp),%rax; mov %rax,expr_aux(%rip)
    call clear_const
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    jmp parse_shift_loop
parse_shift_done:
    leave; ret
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
    cmpq $38,-80(%rbp); jb pa_no_lang; cmpq $48,-80(%rbp); jbe pa_lang
pa_no_lang:
    cmpq $6,-80(%rbp); jne pa_no_simd
    mov $6,%rdi; mov -88(%rbp),%rsi; call lang_cat
    cmp $4,%rax; je pa_lang; cmp $5,%rax; je pa_lang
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
    mov -144(%rbp),%rdi; dec %rdi; call emit_fspill_lhs
    call parse_mul
    mov fdest_done(%rip),%rax; mov %rax,-160(%rbp)
    mov -144(%rbp),%rax; mov %rax,fdest(%rip); movq $1,fdest_done(%rip)
    cmpq $28,expr_type(%rip); jne die_type
    cmpq $0,-160(%rbp); jne 2014f
    mov -152(%rbp),%rdi; call emit_movq_rax_xmm
2014: mov -144(%rbp),%rdi; dec %rdi; call emit_frestore_lhs
    mov -40(%rbp),%rdi; mov -152(%rbp),%rsi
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

pa_lang: # new scalar / SIMD add-sub; lhs %rax, -80 kind -88 aux -40 op
    push fdest(%rip); push fdest_done(%rip)
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    lea s_push(%rip),%rsi; call emits; incq pos(%rip); call parse_mul
    cmpq $6,-80(%rbp); je pa_lang_simd_chk
    mov -80(%rbp),%rdi; call lang_rhs_ok; jmp pa_lang_go
pa_lang_simd_chk:
    cmpq $6,expr_type(%rip); jne die_type
    mov expr_aux(%rip),%rax; cmp -88(%rbp),%rax; jne die_type
pa_lang_go:
    lea s46s_mov_rax_rcx(%rip),%rsi; call emits
    lea s46s_pop_rax(%rip),%rsi; call emits
    cmpq $6,-80(%rbp); je pa_lang_simd
    mov -80(%rbp),%rdi; mov -40(%rbp),%rsi; call lang_emit_arith
    jmp pa_lang_done
pa_lang_simd:
    mov $6,%rdi; mov -88(%rbp),%rsi; call lang_cat
    mov %rax,%rdi; mov -40(%rbp),%rsi; call lang_emit_simd
pa_lang_done:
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
    cmpq $38,-80(%rbp); jb pm_no_lang; cmpq $48,-80(%rbp); jbe pm_lang
pm_no_lang:
    cmpq $6,-80(%rbp); jne pm_no_simd
    mov $6,%rdi; mov -88(%rbp),%rsi; call lang_cat
    cmp $4,%rax; je pm_lang; cmp $5,%rax; je pm_lang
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
    mov -152(%rbp),%rdi; dec %rdi; call emit_fspill_lhs
    call parse_unary
    mov fdest_done(%rip),%rax; mov %rax,-168(%rbp)
    mov -152(%rbp),%rax; mov %rax,fdest(%rip); movq $1,fdest_done(%rip)
    cmpq $28,expr_type(%rip); jne die_type
    cmpq $0,-168(%rbp); jne 2014f
    mov -160(%rbp),%rdi; call emit_movq_rax_xmm
2014: mov -152(%rbp),%rdi; dec %rdi; call emit_frestore_lhs
    mov -40(%rbp),%rdi; mov -160(%rbp),%rsi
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
    # 0 * const identity (LHS interval proven [0,0], mirrors stage1)
    cmpq $3,-120(%rbp); jne 709f
    cmpq $0,-104(%rbp); jne 709f
    cmpq $0,-112(%rbp); jne 709f
    movq $0,expr_lo(%rip); movq $0,expr_hi(%rip); movq $3,expr_flags(%rip)
    lea s_zero(%rip),%rsi; call emits; jmp 79f
709: mov $42,%rdi; mov -104(%rbp),%rsi; mov -112(%rbp),%rdx; mov -120(%rbp),%rcx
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
711: # mul by small const via lea when overflow elided (mirrors stage1)
    cmpq $0,-136(%rbp); je 7110f
    cmpq $2,const_val(%rip); jne 7112f; lea s_lea_mul2(%rip),%rsi; call emits; jmp 79f
7112: cmpq $3,const_val(%rip); jne 7113f; lea s_lea_mul3(%rip),%rsi; call emits; jmp 79f
7113: cmpq $4,const_val(%rip); jne 7114f; lea s_lea_mul4(%rip),%rsi; call emits; jmp 79f
7114: cmpq $5,const_val(%rip); jne 7115f; lea s_lea_mul5(%rip),%rsi; call emits; jmp 79f
7115: cmpq $8,const_val(%rip); jne 7116f; lea s_lea_mul8(%rip),%rsi; call emits; jmp 79f
7116: cmpq $9,const_val(%rip); jne 7110f; lea s_lea_mul9(%rip),%rsi; call emits; jmp 79f
7110: lea s_imulimm(%rip),%rsi; call emits; mov const_val(%rip),%rax; call emit_snum
    mov -136(%rbp),%rax; call emit_comma_rax_jo; jmp 79f
75: movq $0,expr_flags(%rip)
    # hot: div/mod-by-const result interval (nonneg LHS)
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
759: # |lhs| < const divisor proven -> mod identity, div zero
    cmpq $1,const_val(%rip); jle 750f
    cmpq $3,-120(%rbp); jne 750f
    cmpq $0,-104(%rbp); jl 7592f
    mov -112(%rbp),%rax; cmp const_val(%rip),%rax; jl 7593f; jmp 750f
7592: cmpq $0,-112(%rbp); jg 750f
    mov const_val(%rip),%rax; neg %rax; cmp %rax,-104(%rbp); jle 750f
7593: cmpq $47,-40(%rbp); je 7594f
    mov -104(%rbp),%rax; mov %rax,expr_lo(%rip)
    mov -112(%rbp),%rax; mov %rax,expr_hi(%rip)
    movq $3,expr_flags(%rip); jmp 79f
7594: lea s_zero(%rip),%rsi; call emits
    movq $0,expr_lo(%rip); movq $0,expr_hi(%rip); movq $3,expr_flags(%rip)
    jmp 79f
750: cmpq $1,const_val(%rip); jne 7501f
    cmpq $47,-40(%rbp); je 79f
    lea s_zero(%rip),%rsi; call emits; jmp 79f
7501: call pow2_k; cmp $0,%rax; jl 751f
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
7510: # general signed magic (mirrors stage1 emit_magic_general)
    cmpq $3,const_val(%rip); jl 7519f
    cmpq $2147483647,const_val(%rip); jg 7519f
    mov $1,%rax; xor %rbx,%rbx # pw, k=ceil(log2 d)
75101: cmp const_val(%rip),%rax; jae 75102f; add %rax,%rax; inc %rbx; jmp 75101b
75102: cmp const_val(%rip),%rax; je 7519f # pow2 (handled above; safety)
    sub const_val(%rip),%rax; shl $32,%rax # a=e*2^32
    xor %rdx,%rdx; divq const_val(%rip) # rax=q1 rdx=r1
    mov %rax,-136(%rbp); mov %rdx,%rax; shl $32,%rax # b=r1*2^32
    xor %rdx,%rdx; divq const_val(%rip) # rax=q2 rdx=rem
    test %rdx,%rdx; jz 75103f; inc %rax
75103: mov -136(%rbp),%rcx; shl $32,%rcx; add %rcx,%rax; mov %rax,-136(%rbp) # mp bits
    movabs $-9223372036854775808,%rcx; cmp %rcx,%rax; je 7519f # Mp=2^63: stage1 en cannot print INT_MIN
    incq labelctr(%rip); mov labelctr(%rip),%rax; mov %rax,-176(%rbp)
    lea s_mg_pre(%rip),%rsi; call emits
    mov -176(%rbp),%rax; lea s_Lmg(%rip),%rsi; call emitlabel
    lea s_mg_mid1(%rip),%rsi; call emits
    mov -176(%rbp),%rax; lea s_Lmg(%rip),%rsi; call emitlabel
    lea s_mg_push(%rip),%rsi; call emits
    mov -136(%rbp),%rax; call emit_snum
    lea s_mg_mul(%rip),%rsi; call emits
    cmpq $47,-40(%rbp); jne 75104f
    lea s_mg_poprax(%rip),%rsi; call emits; jmp 75105f
75104: lea s_mg_peek(%rip),%rsi; call emits
75105: lea s_mg_mid(%rip),%rsi; call emits
    lea -1(%rbx),%rax; call emitnum
    lea s_mg_comma(%rip),%rsi; call emits
    cmpq $47,-40(%rbp); je 75106f
    lea s_mg_imul(%rip),%rsi; call emits
    mov const_val(%rip),%rax; call emitnum
    lea s_mg_modtail(%rip),%rsi; call emits
75106: lea s_mg_tail(%rip),%rsi; call emits
    mov -176(%rbp),%rax; lea s_Lmgend(%rip),%rsi; call emitlabel
    lea s_mg_tail2(%rip),%rsi; call emits
    mov -176(%rbp),%rax; lea s_Lmgend(%rip),%rsi; call emitlabel
    lea s_mg_end(%rip),%rsi; call emits; jmp 79f
7519: lea s_movimm_rcx(%rip),%rsi; call emits; mov const_val(%rip),%rax; call emit_snum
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


pm_lang: # new scalar / SIMD mul-div-mod; lhs %rax -80 kind -88 aux -40 op
    push fdest(%rip); push fdest_done(%rip)
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    lea s_push(%rip),%rsi; call emits; incq pos(%rip); call parse_unary
    cmpq $6,-80(%rbp); je pm_lang_simd_chk
    mov -80(%rbp),%rdi; call lang_rhs_ok; jmp pm_lang_go
pm_lang_simd_chk:
    cmpq $6,expr_type(%rip); jne die_type
    mov expr_aux(%rip),%rax; cmp -88(%rbp),%rax; jne die_type
pm_lang_go:
    lea s46s_mov_rax_rcx(%rip),%rsi; call emits
    lea s46s_pop_rax(%rip),%rsi; call emits
    cmpq $6,-80(%rbp); je pm_lang_simd
    mov -80(%rbp),%rdi; mov -40(%rbp),%rsi; call lang_emit_arith
    jmp pm_lang_done
pm_lang_simd:
    mov $6,%rdi; mov -88(%rbp),%rsi; call lang_cat
    mov %rax,%rdi; mov -40(%rbp),%rsi; call lang_emit_simd
pm_lang_done:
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
pf_q: # payload type may differ from fn return payload;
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
    mov $6,%rdi; mov expr_aux(%rip),%rsi; call lang_holder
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
    mov $6,%rdi; mov expr_aux(%rip),%rsi; call lang_cat
    test %rax,%rax; jz pf_ident
    push %rax
    call lang_digit_at; cmp $0,%rax; jl pf_synth_len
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
    # temporary receiver: struct expr .method(args) materializes
    # a hidden mutable temp var named "." and calls on it.
    cmpq $6,expr_type(%rip); jne pf_field_go2
    movq $0,pf_tmp_turbo(%rip)
    call peekc; cmp $40,%rax; je pf_temp_meth
    cmp $58,%rax; jne pf_field_go2
    mov pos(%rip),%rax; cmpb $58,1(%rax); jne pf_field_go2
    cmpb $60,2(%rax); jne pf_field_go2
    movq $1,pf_tmp_turbo(%rip)
pf_temp_meth:
    mov expr_aux(%rip),%rax; mov %rax,pf_tmp_aux(%rip)
    mov $6,%rdi; mov pf_tmp_aux(%rip),%rsi
    mov 8(%rsp),%rdx; mov (%rsp),%rcx; xor %r8,%r8
    call tr_find_method
    cmp $-2,%rax; je die_trait
    cmp $0,%rax; jl pf_temp_ov_chk
    mov %rax,pf_tmp_midx(%rip); jmp pf_temp_have
pf_temp_ov_chk: cmp $-4,%rax; jne pf_field_go2
    mov %rax,pf_tmp_midx(%rip)
    mov 8(%rsp),%rax; mov %rax,tr_ov_mptr(%rip)
    mov (%rsp),%rax; mov %rax,tr_ov_mlen(%rip)
pf_temp_have:
    mov 8(%rsp),%rdi; mov (%rsp),%rsi; call is_drop_method_name
    test %rax,%rax; jz pf_temp_go
    mov pf_tmp_aux(%rip),%rdi; call has_drop_impl; test %rax,%rax; jnz die_drop
pf_temp_go:
    movq $6,new_type(%rip); movq $1,new_mut(%rip)
    mov pf_tmp_aux(%rip),%rax; mov %rax,new_arrlen(%rip)
    mov $6,%rax; mov pf_tmp_aux(%rip),%rdi; call type_size
    mov %rax,new_size(%rip); mov %rax,pf_tmp_size(%rip)
    lea s_temp_recv_name(%rip),%rax; mov $15,%rdx; call addvar
    mov %rax,pf_tmp_slot(%rip)
    lea dropflag_cand(%rip),%rcx; mov lastvar(%rip),%rax
    movq $0,(%rcx,%rax,8)
    mov pf_tmp_slot(%rip),%rdi; add pf_tmp_size(%rip),%rdi; dec %rdi
    mov $6,%rsi; mov pf_tmp_aux(%rip),%rdx
    call emit_store_typed_word0
    mov lastvar(%rip),%rax; mov %rax,tr_recv_idx(%rip)
    cmpq $0,pf_tmp_midx(%rip); jl pf_temp_ov_go
    lea tr_methods(%rip),%rcx; mov pf_tmp_midx(%rip),%rax; shl $7,%rax; add %rax,%rcx
    mov 48(%rcx),%rax; mov %rax,tr_call_fidx(%rip)
    mov 40(%rcx),%rax; mov %rax,tr_recv_kind(%rip)
    mov 56(%rcx),%rax; mov %rax,tmpl_impl_n(%rip)
    mov 64(%rcx),%rax; mov %rax,tmpl_meth_n(%rip)
    add $16,%rsp
    lea fns(%rip),%rax; mov tr_call_fidx(%rip),%rcx; imul $384,%rcx
    add %rcx,%rax; cmpq $0,280(%rax); je pf_temp_concrete
    call fdest_push_clear; call tr_template_method_call; call fdest_pop_restore
    jmp postfix_loop
pf_temp_concrete:
    cmpq $0,pf_tmp_turbo(%rip); jne die_trait
    call fdest_push_clear; call tr_method_call; call fdest_pop_restore
    jmp postfix_loop
pf_temp_ov_go:
    add $16,%rsp
    cmpq $0,pf_tmp_turbo(%rip); jne die_trait
    movq $6,tr_ov_tk(%rip)
    mov pf_tmp_aux(%rip),%rax; mov %rax,tr_ov_taux(%rip)
    movq $0,tr_ov_assoc(%rip)
    call fdest_push_clear; call tr_overload_call; call fdest_pop_restore
    jmp postfix_loop
pf_field_go2:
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
    cmpq $38,expr_type(%rip); jb pu_no_lang
    cmpq $48,expr_type(%rip); ja pu_no_lang
    cmpq $48,expr_type(%rip); je pu_f32
    cmpq $41,expr_type(%rip); jae pu_chk46
    jmp pu_neg
pu_chk46:
    cmpq $44,expr_type(%rip); je pu_neg
    cmpq $45,expr_type(%rip); je pu_neg
    cmpq $46,expr_type(%rip); jne die_type
pu_neg:
    lea s_neg_nojo(%rip),%rsi; call emits
    mov expr_type(%rip),%rdi; push %rdi; call lang_emit_range; pop %rdi
    cmp $46,%rdi; jne pu_done
    lea s46s_jo(%rip),%rsi; call emits; jmp pu_done
pu_f32:
    lea s46s_f32_neg(%rip),%rsi; call emits
pu_done:
    call clear_const; leave; ret
pu_no_lang:
    cmpq $1,expr_type(%rip); jne die_type; jmp 32f
311: cmpq $0,fdest(%rip); je 312f; cmpq $0,fdest_done(%rip); je 313f
    call emit_fdest_to_rax
    lea s_fneg(%rip),%rsi; call emits
    movq $0,fdest_done(%rip); call emit_fdest_from_rax; jmp 314f
313: lea s_fneg(%rip),%rsi; call emits; call emit_fdest_from_rax; jmp 314f
312: lea s_fneg(%rip),%rsi; call emits
314: mov lang_lit(%rip),%rax; push %rax; call clear_const
    pop %rax; mov %rax,lang_lit(%rip)
    movq $28,expr_type(%rip); leave; ret
32: cmpq $0,const_valid(%rip); je 5f
    mov const_val(%rip),%rax
    cmpq $45,-8(%rbp); je 4f
    test %rax,%rax; sete %al; movzbq %al,%rax; jmp 41f
4:  neg %rax; mov %rax,lang_litval(%rip)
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
lang_tuple_ahead: # pos at '(' -> rax 1 if tuple literal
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
    call lang_scan_char; pop %rbx
    cmp $0,%rax; jl 41f; add %rdx,%rbx; jmp 2b
41: inc %rbx; jmp 2b
8:  mov $1,%rax; jmp 99f
9:  xor %eax,%eax
99: pop %r13; pop %r12; pop %rbx; ret
do_tuple_lit: # pos at '('
    push %rbp; mov %rsp,%rbp; sub $96,%rsp; push %rbx
    movq $-1,-8(%rbp); movq $0,-16(%rbp)
    cmpq $6,hint_kind(%rip); jne 1f
    mov $6,%rdi; mov hint_aux(%rip),%rsi; call lang_cat
    cmp $1,%rax; jne 1f
    mov hint_aux(%rip),%rax; mov %rax,-8(%rbp)
1:  movq $1,lang_syn_cat(%rip); movq $0,lang_syn_ek(%rip); movq $0,lang_syn_ea(%rip)
    mov $32,%rdi; call alloc_temp; mov %rax,-24(%rbp)
    incq pos(%rip)
    mov $41,%rdi; call acceptc; test %rax,%rax; jz 2f
    cmpq $0,-8(%rbp); jl 11f
    mov -8(%rbp),%rax; call struct_entry
    cmpq $0,16(%rax); jne die_type
11: lea s_zero(%rip),%rsi; call emits
    lea s_movstore2(%rip),%rsi; call emits
    mov -24(%rbp),%rax; call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
    movq $0,lang_syn_n(%rip); call lang_synth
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
23: lea lang_syn_t(%rip),%rcx; mov -56(%rbp),%rax; mov %rax,(%rcx,%rbx,8)
    lea lang_syn_a(%rip),%rcx; mov -64(%rbp),%rax; mov %rax,(%rcx,%rbx,8)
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
5:  mov %rbx,lang_syn_n(%rip); call lang_synth
    mov %rax,expr_aux(%rip)
6:  movq $6,expr_type(%rip)
    mov -24(%rbp),%rax; add $31,%rax; call emit_lea_slot
    call clear_const; pop %rbx; leave; ret
do_char_lit: # pos at '
    mov pos(%rip),%rdi; mov endp(%rip),%rsi; call lang_scan_char
    cmp $0,%rax; jl die
    add %rdx,pos(%rip)
    push %rax; lea s_movimm(%rip),%rsi; call emits; pop %rax
    push %rax; call emitnum; lea s_immend(%rip),%rsi; call emits
    pop %rax; mov %rax,lang_litval(%rip); movq $1,lang_lit(%rip)
    movq $47,expr_type(%rip); movq $0,expr_aux(%rip)
    movq $0,const_valid(%rip); movq $0,expr_flags(%rip)
    ret
parse_atom:
    movq $-1,last_bare_idx(%rip)
    movq $0,lang_lit(%rip)
    call peekc
    cmp $124,%rax; jne 100f; movq $0,cl_move(%rip); jmp do_closure_literal
100:
    cmp $34,%rax; je parse_string
    cmp $38,%rax; je parse_borrow
    cmp $42,%rax; je parse_deref
    cmp $39,%rax; je do_char_lit
    cmp $40,%rax; jne 1f
    call lang_tuple_ahead; test %rax,%rax; jnz do_tuple_lit
    push cond_armed(%rip); push cmov_active(%rip)
    movq $0,cond_armed(%rip); movq $0,cmov_active(%rip)
    incq pos(%rip); call parse_expr
    pop cmov_active(%rip); pop cond_armed(%rip)
    mov $41,%rdi; call expectc; ret
1:  cmp $48,%rax; jb 2f; cmp $57,%rax; ja 2f; jmp parse_number
2:  cmp $224,%rax; jne 3f
    mov pos(%rip),%rax; cmpb $167,1(%rax); jne 3f; jmp parse_number_bn
3:  call peekident; test %rdx,%rdx; jz die
    cmp $13,%rdx; jb 31f
    cmpb $95,(%rax); jne 31f; cmpb $95,1(%rax); jne 31f
    cmpb $112,2(%rax); jne 31f; cmpb $105,3(%rax); jne 31f
    cmpb $114,4(%rax); jne 31f; cmpb $98,5(%rax); jne 31f
    cmpb $97,6(%rax); jne 31f; cmpb $98,7(%rax); jne 31f
    cmpb $97,8(%rax); jne 31f; cmpb $95,9(%rax); jne 31f
    cmpb $99,10(%rax); jne 31f; cmpb $97,11(%rax); jne 31f
    cmpb $112,12(%rax); jne 31f
    jmp do_cap_builtin
31: push %rax; push %rdx; call kwid
    # R23: local/user-fn named Some/None/Ok/Err/await/arg/argc
    # (kwid 18/19/21/22/63/29/30) shadows keyword/builtin
    cmp $18,%rax; je pa_shadow; cmp $19,%rax; je pa_shadow
    cmp $21,%rax; je pa_shadow; cmp $22,%rax; je pa_shadow
    cmp $63,%rax; je pa_shadow; cmp $29,%rax; je pa_shadow
    cmp $30,%rax; je pa_shadow
    cmp $125,%rax; jb pa_noshadow; cmp $133,%rax; jbe pa_shadow
    jmp pa_noshadow
pa_shadow:
    mov 8(%rsp),%rax; mov (%rsp),%rdx; call findvaridx
    cmp $0,%rax; jge pa_shadowed
    mov 8(%rsp),%rax; mov (%rsp),%rdx; call find_fn
    cmp $0,%rax; jge pa_shadowed
    mov 8(%rsp),%rax; mov (%rsp),%rdx; call kwid; jmp pa_noshadow
pa_shadowed:
    mov $0,%rax; jmp 31f
pa_noshadow:
    cmp $15,%rax; je atom_match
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
    cmp $114,%rax; je do_string_slice
    cmp $115,%rax; jb pa_no_wide; cmp $124,%rax; jbe do_builtin
pa_no_wide:
    cmp $125,%rax; jb pa_no_wrap; cmp $128,%rax; jbe do_wrapping
pa_no_wrap:
    cmp $129,%rax; je do_drop_in_place
    cmp $130,%rax; je do_memchr_simd
    cmp $131,%rax; je do_tzcnt
    cmp $132,%rax; je do_popcnt
    cmp $133,%rax; je do_builtin
    cmp $134,%rax; je do_builtin
    cmp $139,%rax; je do_builtin
    cmp $135,%rax; je do_spawn_sized
    cmp $136,%rax; je do_wrapping
    cmp $137,%rax; je do_wrapping
    cmp $93,%rax; jb pa_no_langb; cmp $99,%rax; jbe do_lang_builtin
pa_no_langb:
    cmp $63,%rax; je do_await_prefix
    cmp $74,%rax; je do_forget
    cmp $105,%rax; je do_move_closure
    cmp $100,%rax; je do_panic
    cmp $101,%rax; je do_catch
    cmp $102,%rax; je do_async_cancel_builtin
    cmp $103,%rax; je do_async_cancel_builtin
    cmp $106,%rax; je do_async_cancel_builtin
    cmp $107,%rax; je do_async_cancel_builtin
    cmp $108,%rax; je do_builtin
    cmp $112,%rax; je do_builtin; cmp $113,%rax; je do_builtin
    cmp $111,%rax; je do_builtin
    cmp $109,%rax; je do_builtin
    cmp $110,%rax; je do_builtin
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
    lea lang_inline_param(%rip),%rcx; cmpq $0,(%rcx,%rax,8); je 34f
341: push %rax; call varentry; mov 40(%rax),%rdx; mov 24(%rax),%rcx; pop %rax
    cmp $4,%rcx; je 35f; cmp $5,%rcx; je 35f
    cmp $11,%rcx; je 35f; cmp $12,%rcx; je 35f
    cmp $16,%rcx; je 35f; cmp $17,%rcx; je 35f
    cmp $21,%rcx; je 35f; cmp $22,%rcx; je 35f; cmp $26,%rcx; je 35f; cmp $27,%rcx; je 35f
    cmp $29,%rcx; je 35f; cmp $30,%rcx; je 35f
    cmp $31,%rcx; je 35f; cmp $32,%rcx; je 35f
    push %rax; mov %rcx,%rdi; mov %rdx,%rsi; call lang_holder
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
    call lang_dc_owner; mov %rax,%rdi
    call lang_dc_odepth; mov %rax,%rsi
    mov -8(%rbp),%rdx; xor %rcx,%rcx; call lang_dc_begin
    call parse_expr
    call lang_dc_end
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
    mov -48(%rbp),%rdi; mov -56(%rbp),%rsi; call materialize_tagged_full
    cmpq $0,-24(%rbp); je cp_tag
    mov -8(%rbp),%rax; mov -24(%rbp),%rdi; call type_size; dec %rax; push %rax
    mov -48(%rbp),%rax; mov -56(%rbp),%rdi; call type_size
    mov %rax,%rsi; pop %rdi; call ctor_pad_payload
cp_tag: lea s_movimm_rdx(%rip),%rsi; call emits; mov -16(%rbp),%rax; call emitnum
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
    call lang_dc_owner; mov %rax,%rdi
    call lang_dc_odepth; mov %rax,%rsi
    mov $7,%rdx; mov -48(%rbp),%rcx; call lang_dc_begin
    call parse_expr
    call lang_dc_end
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
    mov -80(%rbp),%rdi; mov -88(%rbp),%rsi; call materialize_tagged_full
    mov -48(%rbp),%rax; call enum_entry; mov 312(%rax),%rax; push %rax
    mov -80(%rbp),%rax; mov -88(%rbp),%rdi; call type_size
    mov %rax,%rsi; pop %rdi; call ctor_pad_payload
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
13: mov $256,%rdi; call alloc_temp; mov -16(%rbp),%rcx; shl $4,%rcx; sub %rcx,%rax; add $256,%rax; mov %rax,-24(%rbp) # reserve 256w: array field up to 256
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
    call lang_dc_owner; mov %rax,%rdi
    call lang_dc_odepth; mov %rax,%rsi
    mov $6,%rdx; mov -48(%rbp),%rcx; call lang_dc_begin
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
    mov -96(%rbp),%rdi; mov -104(%rbp),%rsi; call subst_type
    mov %rax,-96(%rbp); mov %rdx,-104(%rbp)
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
    cmp $8192,%rbx; jae die_arrbig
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
9:  call lang_dc_end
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
lang_digit_at: # pos -> rax digit/-1, rdx bytes (ascii or Bangla digit)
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
    mov $6,%rdi; mov 40(%rax),%rsi; call lang_cat
    test %rax,%rax; jz dfa_ident
    mov %rax,-88(%rbp)
    call lang_digit_at; cmp $0,%rax; jl dfa_synth_len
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
    lea lang_inline_param(%rip),%rcx; cmpq $0,(%rcx,%rax,8); je 92f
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
str_emit_byte: # rcx byte, rbx count -> rbx+1 (R29 escapes)
    test %rbx,%rbx; jz 1f; push %rcx; lea s_comma(%rip),%rsi; call emits; pop %rcx
1:  mov %rcx,%rax; call emitnum; inc %rbx; ret
str_hex_digit: # -> rax 0..15, advances pos, die on non-hex
    mov pos(%rip),%rax; cmp endp(%rip),%rax; jae die; movzbq (%rax),%rax
    cmp $48,%rax; jb 2f; cmp $57,%rax; ja 2f; sub $48,%rax; jmp 9f
2:  cmp $97,%rax; jb 3f; cmp $102,%rax; ja 3f; sub $87,%rax; jmp 9f
3:  cmp $65,%rax; jb die; cmp $70,%rax; ja die; sub $55,%rax
9:  incq pos(%rip); ret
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
12: cmp $114,%rcx; jne 13f; mov $13,%rcx; jmp 2f
13: cmp $48,%rcx; jne 14f; xor %rcx,%rcx; jmp 2f
14: cmp $101,%rcx; jne 15f; mov $27,%rcx; jmp 2f
15: cmp $92,%rcx; je 2f; cmp $34,%rcx; je 2f; cmp $39,%rcx; je 2f
    cmp $120,%rcx; je 30f; cmp $117,%rcx; je 40f; jmp die
30: call str_hex_digit; shl $4,%rax; push %rax; call str_hex_digit; pop %rcx; add %rax,%rcx; jmp 2f
40: mov pos(%rip),%rax; cmp endp(%rip),%rax; jae die; cmpb $123,(%rax); jne die; incq pos(%rip)
    push %r12; push %r13; xor %r12,%r12; xor %r13,%r13
41: mov pos(%rip),%rax; cmp endp(%rip),%rax; jae die; cmpb $125,(%rax); je 42f
    call str_hex_digit; shl $4,%r12; add %rax,%r12; cmp $1114111,%r12; ja die; mov $1,%r13; jmp 41b
42: incq pos(%rip); test %r13,%r13; jz die
    cmp $55296,%r12; jb 43f; cmp $57343,%r12; jbe die
43: cmp $128,%r12; jae 44f; mov %r12,%rcx; call str_emit_byte; jmp 49f
44: cmp $2048,%r12; jae 45f
    mov %r12,%rcx; shr $6,%rcx; add $192,%rcx; call str_emit_byte
    mov %r12,%rcx; and $63,%rcx; add $128,%rcx; call str_emit_byte; jmp 49f
45: cmp $65536,%r12; jae 46f
    mov %r12,%rcx; shr $12,%rcx; add $224,%rcx; call str_emit_byte
    mov %r12,%rcx; shr $6,%rcx; and $63,%rcx; add $128,%rcx; call str_emit_byte
    mov %r12,%rcx; and $63,%rcx; add $128,%rcx; call str_emit_byte; jmp 49f
46: mov %r12,%rcx; shr $18,%rcx; add $240,%rcx; call str_emit_byte
    mov %r12,%rcx; shr $12,%rcx; and $63,%rcx; add $128,%rcx; call str_emit_byte
    mov %r12,%rcx; shr $6,%rcx; and $63,%rcx; add $128,%rcx; call str_emit_byte
    mov %r12,%rcx; and $63,%rcx; add $128,%rcx; call str_emit_byte
49: pop %r13; pop %r12; jmp 1b
2:  call str_emit_byte; jmp 1b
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
atom_match: pop %rdx; pop %rax; add %rdx,pos(%rip)
    movq $1,match_value_mode(%rip); jmp do_match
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
lang_arr_elem: # rax var idx -> rax elem kind
    lea var_elem(%rip),%rcx; mov (%rcx,%rax,8),%rax
    test %rax,%rax; jnz 1f; mov $1,%rax
1:  ret
lang_arr_elem_aux: # rax var idx -> rax elem aux
    lea var_elem_aux(%rip),%rcx; mov (%rcx,%rax,8),%rax; ret
do_slice_index: # rax varentry, name on stack, '[' consumed
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov %rax,-8(%rbp)
    mov $6,%rdi; mov 40(%rax),%rsi; call lang_holder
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
    mov arr_idx(%rip),%rax; call lang_arr_elem; cmp $1,%rax; jne 60f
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
    mov arr_idx(%rip),%rax; call lang_arr_elem; mov %rax,expr_type(%rip)
    mov arr_idx(%rip),%rax; call lang_arr_elem_aux; mov %rax,expr_aux(%rip)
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
    mov arr_idx(%rip),%rax; call lang_arr_elem; mov %rax,expr_type(%rip)
    mov arr_idx(%rip),%rax; call lang_arr_elem_aux; mov %rax,expr_aux(%rip)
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
    push %rax; mov %rax,%rdi; call lang_dc_borrow; pop %rax
    push %rax; call mark_dirty_idx; pop %rax
    mov %rax,%r12; lea 1(%rax),%rcx; mov %rcx,borrow_target(%rip)
    mov %rax,%rdi; call set_expr_targ_single; movq $0,expr_origin(%rip)
    mov %rbx,%rcx; and $1,%rcx; inc %rcx; mov %rcx,bc_action(%rip)
    push %rbx; mov %r12,%rax; call nll_release; pop %rbx
    movq $0,bc_action(%rip)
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
    movq $1,56(%r13); movq $3,lang_syn_cat(%rip); jmp 2f
1:  cmpq $0,56(%r13); jne die_borrow
    incq 48(%r13); movq $2,lang_syn_cat(%rip)
2:  cmpq $51,hint_kind(%rip); je ba_ref
    cmpq $52,hint_kind(%rip); je ba_ref
    mov %r12,%rax; call lang_arr_elem; mov %rax,lang_syn_ek(%rip)
    mov %r12,%rax; call lang_arr_elem_aux; mov %rax,lang_syn_ea(%rip)
    movq $2,lang_syn_n(%rip)
    lea lang_syn_t(%rip),%rax; movq $1,(%rax); movq $1,8(%rax)
    lea lang_syn_a(%rip),%rax; movq $0,(%rax); movq $0,8(%rax)
    push %rbx; call lang_synth; pop %rbx
    mov %rax,expr_aux(%rip); movq $6,expr_type(%rip); jmp ba_common
ba_ref: mov %r12,%rax; call lang_arr_elem; mov %rax,%rsi
    mov %r12,%rax; call lang_arr_elem_aux; mov %rax,%rdx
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
parse_deref: # * ident [.field]; *pin dies, *s.r derefs stored ref
    incq pos(%rip)
    call peekident; test %rdx,%rdx; jz die
    push %rax; push %rdx; add %rdx,pos(%rip)
    pop %rdx; pop %rax; call findvaridx; cmp $0,%rax; jl die_unknown
    call check_not_moved
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    mov %rax,-8(%rbp)
    call varentry; mov %rax,-16(%rbp)
    mov 24(%rax),%rdi; mov 40(%rax),%rsi; call lang_is_pin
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
2:  # movq: dst is a slot operand; bare mov $imm,mem is a
    # 32-bit store and leaves garbage in the upper half
    lea s_movqimm(%rip),%rsi; call emits
    mov simple_val(%rip),%rax; call emit_snum
    lea s_comma(%rip),%rsi; call emits; jmp 9f
3:  lea s_lea(%rip),%rsi; call emits
    mov simple_disp(%rip),%rax; call emit_snum
    lea s_lparen(%rip),%rsi; call emits
    mov simple_val(%rip),%rax; call emit_var_operand
    lea s_rparen(%rip),%rsi; call emits
9:  mov %rbx,%rax; call emit_var_operand
    lea s_nl(%rip),%rsi; call emits; pop %rbx; ret
