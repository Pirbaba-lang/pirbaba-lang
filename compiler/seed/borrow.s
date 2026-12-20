# Pirbaba seed compiler module: borrow (included by compiler/seed/main.s, in order).
# ---- NLL borrow, move semantics, defer, lifetime elision ----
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
set_var_targets_expr: # rdi var idx <- expr_targ (dedup, signed )
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx; push %r12
    mov %rdi,-8(%rbp); call clear_var_targets
    xor %rbx,%rbx; xor %r12,%r12
1:  cmp $4,%rbx; jae 9f
    lea expr_targ(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    cmp $-1,%rax; je 8f
    cmp $-1002,%rax; jg 81f; neg %rax; sub $1000,%rax
81:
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
holder_has_target: # rdi holder rsi target -> rax 1/0 (signed forms)
    lea var_target(%rip),%rcx; xor %rax,%rax
1:  cmp $4,%rax; jae 9f
    mov %rax,%rdx; shl $11,%rdx; add %rcx,%rdx
    mov (%rdx,%rdi,8),%rdx
    cmp %rsi,%rdx; je 8f
    mov %rsi,%r8; neg %r8; sub $2,%r8; cmp %r8,%rdx; je 8f
    mov %rsi,%r8; neg %r8; sub $1002,%r8; cmp %r8,%rdx; je 8f
    inc %rax; jmp 1b
8:  mov $1,%rax; ret
9:  xor %eax,%eax; ret
holder_target_mut: # rdi holder rsi target -> rax 1 if mut form held
    lea var_target(%rip),%rcx; xor %rax,%rax
1:  cmp $4,%rax; jae 9f
    mov %rax,%rdx; shl $11,%rdx; add %rcx,%rdx
    mov (%rdx,%rdi,8),%rdx
    mov %rsi,%r8; neg %r8; sub $2,%r8; cmp %r8,%rdx; je 8f
    mov %rsi,%r8; neg %r8; sub $1002,%r8; cmp %r8,%rdx; je 8f
    inc %rax; jmp 1b
8:  mov $1,%rax; ret
9:  xor %eax,%eax; ret
check_dangling: # rdi holder depth; expr_targ target deeper -> die_borrow
    xor %rcx,%rcx
1:  cmp $4,%rcx; jae 9f
    lea expr_targ(%rip),%rax; mov (%rax,%rcx,8),%rax
    cmp $-1,%rax; je 8f
    push %rcx; push %rdi; call cap_tgt_idx; pop %rdi; pop %rcx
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
    cmp $23,%rax; je 81f
    call is_ref_type; test %rax,%rax; jz 82f
81: pop %rdi; jmp 83f
82: pop %rdi; jmp 9f
83:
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
# ---- disjoint-field borrows (mirror stage1 dj_*) ----
# holder_field[idx]: 0 whole, else top field ordinal+1.
dj_conflict: # rdi tidx, rsi field (-1 whole), rdx ismut -> die_borrow
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    push %rbx; push %r12; push %r13
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    movq $0,-32(%rbp); movq $0,-40(%rbp); xor %rbx,%rbx
    cmpq $0,bc_flag(%rip); je dj_bc_done
    movq $0,bc_ev_n(%rip); movq $0,-56(%rbp)
dj_bc_loop:
    mov -56(%rbp),%rax; cmp varcount(%rip),%rax; jae dj_bc_flush
    mov -56(%rbp),%rdi; mov -8(%rbp),%rsi; call holder_has_target
    test %rax,%rax; jz dj_bc_next
    mov -56(%rbp),%rdi; mov -8(%rbp),%rsi; mov $1,%rdx; mov $1,%rcx
    call bc_collect
dj_bc_next:
    incq -56(%rbp); jmp dj_bc_loop
dj_bc_flush:
    mov $1,%rdi; cmpq $0,-24(%rbp); je dj_bc_act; mov $2,%rdi
dj_bc_act:
    mov -16(%rbp),%rsi; mov -8(%rbp),%rdx; mov $1,%rcx
    call bc_flush_event
dj_bc_done:
1:  cmp varcount(%rip),%rbx; jae 5f
    mov %rbx,%rax; call varentry; mov 24(%rax),%rax; mov %rax,-48(%rbp)
    cmpq $23,-48(%rbp); je 41f
    call is_ref_type; test %rax,%rax; jz 4f
41:
    mov %rbx,%rdi; mov -8(%rbp),%rsi; call holder_has_target
    test %rax,%rax; jz 4f
    lea holder_field(%rip),%rcx; mov (%rcx,%rbx,8),%r12
    xor %r13,%r13
    test %r12,%r12; jz 2f
    cmpq $0,-16(%rbp); jl 2f
    mov -16(%rbp),%rax; inc %rax; cmp %rax,%r12; jne 3f
2:  mov $1,%r13
3:  cmpq $23,-48(%rbp); jne 32f
    mov %rbx,%rdi; mov -8(%rbp),%rsi; call holder_target_mut
    test %rax,%rax; jnz 31f; jmp 33f
32: mov -48(%rbp),%rax; call is_mut_ref_type; test %rax,%rax; jnz 31f
33:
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
    cmpq $23,-16(%rbp); je rh_go
    call is_ref_type; test %rax,%rax; jnz rh_go
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; call lang_holder
    test %rax,%rax; jz 9f
rh_go:
    xor %rbx,%rbx
1:  cmp $4,%rbx; jae 9f
    lea var_target(%rip),%rcx; mov %rbx,%rdx; shl $11,%rdx; add %rdx,%rcx
    mov -8(%rbp),%rax; mov (%rcx,%rax,8),%r12
    cmp $-1,%r12; je 8f
    cmpq $23,-16(%rbp); jne rh_ref
    mov %r12,%rax; call cap_tgt_idx; mov %rax,%r13
    cmp $-2,%r12; jle 2f
    mov %r13,%rax; call varentry
    cmpq $0,48(%rax); jle 8f; decq 48(%rax); jmp 8f
2:  mov %r13,%rax; call varentry; cmpq $0,56(%rax); jle 8f; decq 56(%rax)
    jmp 8f
rh_ref:
    cmp $0,%r12; jl 8f
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; call lang_holder
    cmp $2,%rax; je 2f
    mov -16(%rbp),%rax; call is_mut_ref_type; test %rax,%rax; jnz 2f
    mov %r12,%rax; call varentry
    cmpq $0,48(%rax); jle 8f; decq 48(%rax); jmp 8f
2:  mov %r12,%rax; call varentry; cmpq $0,56(%rax); jle 8f; decq 56(%rax)
8:  inc %rbx; jmp 1b
9:  mov -8(%rbp),%rdi; call clear_var_targets
    pop %r13; pop %r12; pop %rbx; leave; ret
# ---- Polonius-style CFG loan liveness (stage0 asm) ----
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
6:  mov %rbx,%rdi; mov %r12,%rsi; call lv_one_stmt_end; jmp 9f
7:  mov -8(%rbp),%rax; inc %rax; jmp 9f
8:  mov $-1,%rax
9:  pop %r12; pop %rbx; leave; ret
lv_one_stmt_end: # rdi i, rsi end -> rax ptr after one statement or -1
    # block / if / while / match / unsafe-block structurally, else
    # up to and including the terminating ';' (or the enclosing '}'
    # / end when there is none).
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    push %rbx; push %r12
    mov %rsi,%r12
    call lv_skip; mov %rax,%rbx
    cmp %r12,%rbx; jae 8f
    cmpb $123,(%rbx); jne 1f
    mov %rbx,%rdi; mov %r12,%rsi; call lv_match_brace
    cmp $0,%rax; jl 8f; inc %rax; jmp 9f
1:  mov %rbx,%rdi; mov %r12,%rsi; call lv_ident_len
    test %rax,%rax; jz 5f
    mov %rax,-8(%rbp); mov %rax,%rdx; mov %rbx,%rax; call kwid
    cmp $4,%rax; jne 2f
    mov %rbx,%rdi; add -8(%rbp),%rdi; mov %r12,%rsi; call lv_if_after
    jmp 9f
2:  cmp $6,%rax; je 3f; cmp $15,%rax; jne 4f
3:  mov %rbx,%rdi; add -8(%rbp),%rdi; mov %r12,%rsi
    call lv_find_brace; cmp $0,%rax; jl 8f
    mov %rax,%rdi; mov %r12,%rsi; call lv_match_brace
    cmp $0,%rax; jl 8f; inc %rax; jmp 9f
4:  cmp $33,%rax; jne 5f
    mov %rbx,%rdi; add -8(%rbp),%rdi; mov %r12,%rsi; call lv_skip
    cmp %r12,%rax; jae 8f; cmpb $123,(%rax); jne 8f
    mov %rax,%rdi; mov %r12,%rsi; call lv_match_brace
    cmp $0,%rax; jl 8f; inc %rax; jmp 9f
5:  mov %rbx,%rdi; mov %r12,%rsi; call lv_stmt_end
    cmp %r12,%rax; jae 9f; cmpb $59,(%rax); jne 9f; inc %rax; jmp 9f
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
    # else-if: scan the nested if structurally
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
28: # else + single statement (else z = 42;): scan it structurally
    mov -104(%rbp),%rdi; mov -16(%rbp),%rsi; call lv_one_stmt_end
    cmp $0,%rax; jge 281f
    movq $1,lv_fallback(%rip); jmp 29f
281: mov %rax,-96(%rbp)
    mov -104(%rbp),%rdi; mov %rax,%rsi; mov -24(%rbp),%rdx; call lv_seq
    mov %rax,-88(%rbp)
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
    cmpb $123,(%rax); jne 261f
    mov %rax,-72(%rbp)
    mov %rax,%rdi; mov -16(%rbp),%rsi; call lv_match_brace
    mov %rax,-80(%rbp)
    cmp $0,%rax; jl 29f; inc %rax; mov %rax,-88(%rbp); jmp 29f
261: # else + single statement: like else-if, -96 = stmt start,
    # -72 = stmt start, -80 = after-1, -88 = after the statement
    mov -104(%rbp),%rdi; mov -16(%rbp),%rsi; call lv_one_stmt_end
    cmp $0,%rax; jge 262f
    movq $1,lv_fallback(%rip); jmp 29f
262: mov %rax,-88(%rbp); dec %rax; mov %rax,-80(%rbp)
    mov -104(%rbp),%rax; mov %rax,-72(%rbp); mov %rax,-96(%rbp)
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
    # no while_depth blanket guard; CFG liveness handles loops.
    cmpq $0,inline_active(%rip); jne 99f
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    push %rbx; push %r12; push %r13
    mov %rax,-8(%rbp); xor %rbx,%rbx
    cmpq $0,bc_flag(%rip); je nll_bc_start
    movq $0,bc_ev_n(%rip)
nll_bc_start:
1:  cmp varcount(%rip),%rbx; jae 9f
    mov %rbx,%rdi; call is_pinned; test %rax,%rax; jz nll_bc_unpinned
    # pinned holder is not released: live=1 for the certificate
    cmpq $0,bc_flag(%rip); je 8f
    mov %rbx,%rdi; mov -8(%rbp),%rsi; call holder_has_target
    test %rax,%rax; jz 8f
    mov %rbx,%rdi; mov -8(%rbp),%rsi; mov $1,%rdx; xor %rcx,%rcx; call bc_collect
    jmp 8f
nll_bc_unpinned:
    mov %rbx,%rdi; mov -8(%rbp),%rsi; call holder_has_target
    test %rax,%rax; jz 8f
    # demotion gate removed; loop-borrowed vars pre-demoted
11: mov %rbx,%rax; call varentry
    mov 40(%rax),%rsi; mov 24(%rax),%rdi; push %rdi; push %rsi
    cmp $23,%rdi; je nll_holder_ok_pop
    mov %rdi,%rax; call is_ref_type; pop %rsi; pop %rdi
    test %rax,%rax; jnz nll_holder_ok
    call lang_holder; test %rax,%rax; jz 8f
    jmp nll_holder_ok
nll_holder_ok_pop:
    pop %rsi; pop %rdi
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
    call lv_loan_live; test %rax,%rax; jnz nll_bc_live; jmp 26f
21: mov -16(%rbp),%rdi; mov -24(%rbp),%rsi
    mov pos(%rip),%rdx; mov fn_body_end(%rip),%rcx
    call name_used_in; test %rax,%rax; jnz nll_bc_live
26: mov defer_base(%rip),%r12
3:  cmp defer_count(%rip),%r12; jae 4f
    mov %rbx,%rax; call varentry; mov (%rax),%rdi; mov 8(%rax),%rsi
    lea defer_starts(%rip),%rcx; mov (%rcx,%r12,8),%rdx
    lea defer_ends(%rip),%rcx; mov (%rcx,%r12,8),%rcx
    call name_used_in; test %rax,%rax; jnz nll_bc_live
    inc %r12; jmp 3b
4:  cmpq $0,bc_flag(%rip); je nll_bc_rel
    mov %rbx,%rdi; mov -8(%rbp),%rsi; xor %rdx,%rdx; xor %rcx,%rcx; call bc_collect
nll_bc_rel:
    mov %rbx,%rax; call release_holder
8:  inc %rbx; jmp 1b
9:  cmpq $0,bc_flag(%rip); je nll_bc_done
    mov bc_action(%rip),%rdi; mov $-1,%rsi; mov -8(%rbp),%rdx
    xor %rcx,%rcx; call bc_flush_event
nll_bc_done:
    pop %r13; pop %r12; pop %rbx; leave
99: ret
nll_bc_live: # holder stays live: certificate fact, then next var
    cmpq $0,bc_flag(%rip); je 8b
    mov %rbx,%rdi; mov -8(%rbp),%rsi; mov $1,%rdx; xor %rcx,%rcx; call bc_collect
    jmp 8b
# ---- borrow certificate extraction (--borrow-cert) ----
# Facts are buffered in bc_buf (data.s) and written to the sidecar
# <output>.borrow-cert by bc_write_cert after a successful compile.
# Flag absent: every hook below is a no-op, asm output unchanged.
# Format (seqs are 0-based per kind):
#   pirbaba-borrow-cert 1 / compiler stage0
#   loan <seq> holder <hhash> target <thash> kind <0|1> field <f>
#   contains <hhash> <seq>          (on first sight of a loan)
#   outlives <hhash> <thash>        (on first sight of a loan)
#   invalidate <seq> target <thash> action <0|1|2> field <f>
#   live <loanseq> <invseq> <0|1>
#   join <seq> a <moved> <shared> <mut> <mask> b ... r ...
#   [truncated 1]
#   end loans <n> invalidations <m> joins <j> digest <d>
# Hash/digest: d=5381; d=(d*31+byte)%2147483647 per byte (digest
# over every byte before the end line). Hooks: nll_release is an
# invalidate with per-holder liveness as decided there, action
# from bc_action (borrow-creation callers tag 1 shared / 2 mut
# around the call and reset to 0; default 0 write/move), held
# pending and superseded by an immediately following dj_conflict
# on the same target (see bc_flush_event); dj_conflict is action
# 1 (shared) / 2 (mut), holders live=1, emitted at once;
# cfg joins emit per var whose a/b tuples differ (cap 4096).
# Caps match the checker: 8192 loans/invalidations, 65536 live.
# Buffer overflow rolls the partial line back and sets truncated.
    .section .rodata
bc_s_flag1: .asciz "--borrow-cert"
bc_s_flag2: .asciz "--dhar-shakkhor"
bc_s_flag3: .asciz "--ধার-স্বাক্ষর"
bc_s_suffix: .asciz ".borrow-cert"
bc_s_header: .asciz "pirbaba-borrow-cert 1\ncompiler stage0\n"
bc_s_loan: .asciz "loan "
bc_s_holder: .asciz " holder "
bc_s_target: .asciz " target "
bc_s_kind: .asciz " kind "
bc_s_field: .asciz " field "
bc_s_contains: .asciz "contains "
bc_s_outlives: .asciz "outlives "
bc_s_invalidate: .asciz "invalidate "
bc_s_action: .asciz " action "
bc_s_live: .asciz "live "
bc_s_join: .asciz "join "
bc_s_a: .asciz " a "
bc_s_b: .asciz " b "
bc_s_r: .asciz " r "
bc_s_sp: .asciz " "
bc_s_nl: .asciz "\n"
bc_s_trunc: .asciz "truncated 1\n"
bc_s_end: .asciz "end loans "
bc_s_invs: .asciz " invalidations "
bc_s_joins: .asciz " joins "
bc_s_digest: .asciz " digest "
    .text
bc_streq: # rdi, rsi cstr -> rax 1/0
    xor %rcx,%rcx
1:  movzbq (%rdi,%rcx),%rax; movzbq (%rsi,%rcx),%rdx
    cmp %rdx,%rax; jne 8f; test %rax,%rax; jz 7f; inc %rcx; jmp 1b
7:  mov $1,%rax; ret
8:  xor %eax,%eax; ret
bc_arg_is_flag: # rdi cstr -> rax 1/0
    push %rbx; mov %rdi,%rbx
    lea bc_s_flag1(%rip),%rsi; call bc_streq; test %rax,%rax; jnz 9f
    mov %rbx,%rdi; lea bc_s_flag2(%rip),%rsi; call bc_streq
    test %rax,%rax; jnz 9f
    mov %rbx,%rdi; lea bc_s_flag3(%rip),%rsi; call bc_streq
9:  pop %rbx; ret
bc_scan_argv: # rdi argc, rsi &argv[0]; sets bc_flag/inpath/outpath
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    push %rbx; push %r12
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    movq $0,bc_flag(%rip); movq $0,bc_action(%rip)
    movq $0,inpath(%rip); movq $0,outpath(%rip)
    mov $1,%rbx
1:  cmp -8(%rbp),%rbx; jae 2f
    mov -16(%rbp),%rax; mov (%rax,%rbx,8),%rdi; call bc_arg_is_flag
    test %rax,%rax; jz 11f; movq $1,bc_flag(%rip)
11: inc %rbx; jmp 1b
2:  cmpq $0,bc_flag(%rip); jne 3f
    # flag absent: exact historical argv handling
    mov -16(%rbp),%rax; mov 8(%rax),%rax; mov %rax,inpath(%rip)
    cmpq $3,-8(%rbp); jl 9f
    mov -16(%rbp),%rax; mov 16(%rax),%rax; mov %rax,outpath(%rip)
    jmp 9f
3:  movq $0,-24(%rbp); mov $1,%rbx
31: cmp -8(%rbp),%rbx; jae 4f
    mov -16(%rbp),%rax; mov (%rax,%rbx,8),%r12
    mov %r12,%rdi; call bc_arg_is_flag; test %rax,%rax; jnz 32f
    cmpq $0,-24(%rbp); jne 33f; mov %r12,inpath(%rip); jmp 34f
33: cmpq $1,-24(%rbp); jne 34f; mov %r12,outpath(%rip)
34: incq -24(%rbp)
32: inc %rbx; jmp 31b
4:  cmpq $0,inpath(%rip); je die
    lea bc_s_header(%rip),%rsi; call bc_rputs
9:  pop %r12; pop %rbx; leave; ret
bc_putc: # dil char; fact region cap leaves room for trunc/end
    mov bc_len(%rip),%rax; cmp $1048064,%rax; jae 8f
    lea bc_buf(%rip),%rcx; mov %dil,(%rcx,%rax); incq bc_len(%rip); ret
8:  movq $1,bc_line_over(%rip); ret
bc_rputc: # dil char; raw append (header/truncated/end lines)
    mov bc_len(%rip),%rax; cmp $1048576,%rax; jae 9f
    lea bc_buf(%rip),%rcx; mov %dil,(%rcx,%rax); incq bc_len(%rip)
9:  ret
bc_puts: # rsi cstr
1:  movzbq (%rsi),%rdi; test %rdi,%rdi; jz 9f
    push %rsi; call bc_putc; pop %rsi; inc %rsi; jmp 1b
9:  ret
bc_rputs: # rsi cstr
1:  movzbq (%rsi),%rdi; test %rdi,%rdi; jz 9f
    push %rsi; call bc_rputc; pop %rsi; inc %rsi; jmp 1b
9:  ret
bc_putnum: # rax unsigned
    sub $32,%rsp; lea 32(%rsp),%rcx; mov $10,%r8
1:  xor %rdx,%rdx; div %r8; add $48,%dl; dec %rcx; mov %dl,(%rcx)
    test %rax,%rax; jnz 1b
2:  lea 32(%rsp),%rax; cmp %rax,%rcx; jae 3f
    movzbq (%rcx),%rdi; push %rcx; call bc_putc; pop %rcx
    inc %rcx; jmp 2b
3:  add $32,%rsp; ret
bc_rputnum: # rax unsigned
    sub $32,%rsp; lea 32(%rsp),%rcx; mov $10,%r8
1:  xor %rdx,%rdx; div %r8; add $48,%dl; dec %rcx; mov %dl,(%rcx)
    test %rax,%rax; jnz 1b
2:  lea 32(%rsp),%rax; cmp %rax,%rcx; jae 3f
    movzbq (%rcx),%rdi; push %rcx; call bc_rputc; pop %rcx
    inc %rcx; jmp 2b
3:  add $32,%rsp; ret
bc_putsnum: # rax signed (field ordinals, -1 = whole)
    test %rax,%rax; jns bc_putnum
    push %rax; mov $45,%rdi; call bc_putc; pop %rax; neg %rax
    jmp bc_putnum
bc_line_begin:
    mov bc_len(%rip),%rax; mov %rax,bc_line_start(%rip)
    movq $0,bc_line_over(%rip); ret
bc_line_end: # -> rax 1 emitted / 0 rolled back (truncated)
    cmpq $0,bc_line_over(%rip); je 7f
    mov bc_line_start(%rip),%rax; mov %rax,bc_len(%rip)
    movq $1,bc_trunc(%rip); xor %eax,%eax; ret
7:  mov $1,%rax; ret
bc_hash: # rdi ptr, rsi len -> rax polynomial hash
    mov $5381,%rax; xor %rcx,%rcx
1:  cmp %rsi,%rcx; jae 9f
    imul $31,%rax; movzbq (%rdi,%rcx),%rdx; add %rdx,%rax
    xor %rdx,%rdx; mov $2147483647,%r8; div %r8; mov %rdx,%rax
    inc %rcx; jmp 1b
9:  ret
bc_var_hash: # rdi var idx -> rax name hash
    mov %rdi,%rax; call varentry
    mov 8(%rax),%rsi; mov (%rax),%rdi; jmp bc_hash
bc_holder_kind: # rdi holder, rsi target, rcx dj-mode (exclude
    # lang/slice holders, mirroring dj_conflict) -> rax 0/1/-1
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rcx,-40(%rbp)
    mov %rdi,%rax; call varentry
    mov 24(%rax),%rcx; mov %rcx,-24(%rbp)
    mov 40(%rax),%rcx; mov %rcx,-32(%rbp)
    cmpq $23,-24(%rbp); jne 1f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call holder_target_mut
    jmp 9f
1:  mov -24(%rbp),%rax; call is_ref_type; test %rax,%rax; jz 2f
    mov -24(%rbp),%rax; call is_mut_ref_type; jmp 9f
2:  cmpq $0,-40(%rbp); jne 23f
    mov -24(%rbp),%rdi; mov -32(%rbp),%rsi; call lang_holder
    cmp $2,%rax; je 21f; cmp $1,%rax; je 22f
    mov $-1,%rax; jmp 9f
21: mov $1,%rax; jmp 9f
22: xor %eax,%eax; jmp 9f
23: mov $-1,%rax
9:  leave; ret
bc_collect: # rdi holder, rsi target, rdx live, rcx dj-mode
    cmpq $0,bc_flag(%rip); je 99f
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-40(%rbp)
    mov -40(%rbp),%rcx; call bc_holder_kind
    cmp $0,%rax; jl 9f; mov %rax,-32(%rbp)
    cmpq $256,bc_ev_n(%rip); jb 1f; movq $1,bc_trunc(%rip); jmp 9f
1:  mov bc_ev_n(%rip),%rbx; shl $6,%rbx
    lea bc_ev(%rip),%rcx; add %rcx,%rbx
    mov -8(%rbp),%rax; mov %rax,(%rbx)
    mov -16(%rbp),%rax; mov %rax,8(%rbx)
    mov -32(%rbp),%rax; mov %rax,16(%rbx)
    lea holder_field(%rip),%rcx; mov -8(%rbp),%rax
    mov (%rcx,%rax,8),%rax; dec %rax; mov %rax,24(%rbx)
    mov -8(%rbp),%rdi; call bc_var_hash; mov %rax,32(%rbx)
    mov -16(%rbp),%rdi; call bc_var_hash; mov %rax,40(%rbx)
    mov -24(%rbp),%rax; mov %rax,48(%rbx); movq $-1,56(%rbx)
    incq bc_ev_n(%rip)
9:  pop %rbx; leave
99: ret
bc_loan_for: # rdi bc_ev entry -> rax loan seq or -1 (dedup+emit)
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    push %rbx; push %r12; push %r13
    mov %rdi,%rbx
    mov (%rbx),%rax; imul $1000003,%rax
    mov 8(%rbx),%rcx; imul $9176,%rcx; xor %rcx,%rax
    mov 16(%rbx),%rcx; imul $131,%rcx; xor %rcx,%rax
    mov 24(%rbx),%rcx; inc %rcx; imul $17,%rcx; xor %rcx,%rax
    xor 32(%rbx),%rax; and $16383,%rax; mov %rax,-8(%rbp)
    movq $0,-16(%rbp)
1:  mov -8(%rbp),%r12; shl $6,%r12
    lea bc_dedup(%rip),%rcx; add %rcx,%r12
    cmpq $0,56(%r12); je 2f
    mov (%rbx),%rax; cmp %rax,(%r12); jne 11f
    mov 8(%rbx),%rax; cmp %rax,8(%r12); jne 11f
    mov 16(%rbx),%rax; cmp %rax,16(%r12); jne 11f
    mov 24(%rbx),%rax; cmp %rax,24(%r12); jne 11f
    mov 32(%rbx),%rax; cmp %rax,32(%r12); jne 11f
    mov 48(%r12),%rax; jmp 9f
11: incq -8(%rbp); andq $16383,-8(%rbp); incq -16(%rbp)
    cmpq $16384,-16(%rbp); jb 1b
    movq $1,bc_trunc(%rip); mov $-1,%rax; jmp 9f
2:  cmpq $8192,bc_loans(%rip); jb 21f
    movq $1,bc_trunc(%rip); mov $-1,%rax; jmp 9f
21: call bc_line_begin
    lea bc_s_loan(%rip),%rsi; call bc_puts
    mov bc_loans(%rip),%rax; call bc_putnum
    lea bc_s_holder(%rip),%rsi; call bc_puts
    mov 32(%rbx),%rax; call bc_putnum
    lea bc_s_target(%rip),%rsi; call bc_puts
    mov 40(%rbx),%rax; call bc_putnum
    lea bc_s_kind(%rip),%rsi; call bc_puts
    mov 16(%rbx),%rax; call bc_putnum
    lea bc_s_field(%rip),%rsi; call bc_puts
    mov 24(%rbx),%rax; call bc_putsnum
    lea bc_s_nl(%rip),%rsi; call bc_puts
    call bc_line_end; test %rax,%rax; jnz 22f
    mov $-1,%rax; jmp 9f
22: mov (%rbx),%rax; mov %rax,(%r12)
    mov 8(%rbx),%rax; mov %rax,8(%r12)
    mov 16(%rbx),%rax; mov %rax,16(%r12)
    mov 24(%rbx),%rax; mov %rax,24(%r12)
    mov 32(%rbx),%rax; mov %rax,32(%r12)
    mov 40(%rbx),%rax; mov %rax,40(%r12)
    mov bc_loans(%rip),%r13; mov %r13,48(%r12); movq $1,56(%r12)
    incq bc_loans(%rip)
    call bc_line_begin
    lea bc_s_contains(%rip),%rsi; call bc_puts
    mov 32(%rbx),%rax; call bc_putnum
    lea bc_s_sp(%rip),%rsi; call bc_puts
    mov %r13,%rax; call bc_putnum
    lea bc_s_nl(%rip),%rsi; call bc_puts
    call bc_line_end
    call bc_line_begin
    lea bc_s_outlives(%rip),%rsi; call bc_puts
    mov 32(%rbx),%rax; call bc_putnum
    lea bc_s_sp(%rip),%rsi; call bc_puts
    mov 40(%rbx),%rax; call bc_putnum
    lea bc_s_nl(%rip),%rsi; call bc_puts
    call bc_line_end
    mov %r13,%rax
9:  pop %r13; pop %r12; pop %rbx; leave; ret
bc_emit_event: # rdi action, rsi field, rdx target, rcx ev, r8 n
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    push %rbx; push %r12; push %r13
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp); mov %r8,-40(%rbp)
    xor %rbx,%rbx
1:  cmp -40(%rbp),%rbx; jae 2f
    mov %rbx,%r12; shl $6,%r12; add -32(%rbp),%r12
    mov %r12,%rdi; call bc_loan_for; mov %rax,56(%r12)
    inc %rbx; jmp 1b
2:  cmpq $8192,bc_invs(%rip); jb 21f
    movq $1,bc_trunc(%rip); jmp 8f
21: call bc_line_begin
    lea bc_s_invalidate(%rip),%rsi; call bc_puts
    mov bc_invs(%rip),%rax; call bc_putnum
    lea bc_s_target(%rip),%rsi; call bc_puts
    mov -24(%rbp),%rdi; call bc_var_hash; call bc_putnum
    lea bc_s_action(%rip),%rsi; call bc_puts
    mov -8(%rbp),%rax; call bc_putnum
    lea bc_s_field(%rip),%rsi; call bc_puts
    mov -16(%rbp),%rax; call bc_putsnum
    lea bc_s_nl(%rip),%rsi; call bc_puts
    call bc_line_end; test %rax,%rax; jz 8f
    mov bc_invs(%rip),%r13; incq bc_invs(%rip)
    xor %rbx,%rbx
3:  cmp -40(%rbp),%rbx; jae 8f
    mov %rbx,%r12; shl $6,%r12; add -32(%rbp),%r12
    cmpq $0,56(%r12); jl 4f
    cmpq $65536,bc_lives(%rip); jb 31f
    movq $1,bc_trunc(%rip); jmp 4f
31: call bc_line_begin
    lea bc_s_live(%rip),%rsi; call bc_puts
    mov 56(%r12),%rax; call bc_putnum
    lea bc_s_sp(%rip),%rsi; call bc_puts
    mov %r13,%rax; call bc_putnum
    lea bc_s_sp(%rip),%rsi; call bc_puts
    mov 48(%r12),%rax; call bc_putnum
    lea bc_s_nl(%rip),%rsi; call bc_puts
    call bc_line_end; test %rax,%rax; jz 4f
    incq bc_lives(%rip)
4:  inc %rbx; jmp 3b
8:  pop %r13; pop %r12; pop %rbx; leave; ret
bc_flush_pending: # emit a staged nll_release event, if any
    cmpq $0,bc_pend_n(%rip); je 9f
    mov bc_pend_action(%rip),%rdi; mov $-1,%rsi
    mov bc_pend_target(%rip),%rdx
    lea bc_pend_ev(%rip),%rcx; mov bc_pend_n(%rip),%r8
    movq $0,bc_pend_n(%rip)
    jmp bc_emit_event
9:  ret
bc_flush_event: # rdi action, rsi field, rdx target, rcx is_dj
    # An nll_release event (is_dj 0, action tagged by the caller
    # in bc_action) is held pending: when the next event is a
    # dj_conflict (is_dj 1) on the same target (field assign /
    # borrow creation, where nll_release was only the liveness
    # release attempt preceding the real place invalidation),
    # the dj event supersedes it and the pending event is
    # dropped, so disjoint-field holders are not reported as
    # live at a whole-place write/borrow. Otherwise the pending
    # event is emitted first, in order, with its tagged action.
    cmpq $0,bc_flag(%rip); je 99f
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp)
    cmpq $0,bc_pend_n(%rip); je 1f
    cmpq $0,-32(%rbp); je 2f
    mov -24(%rbp),%rax; cmp bc_pend_target(%rip),%rax; jne 2f
    movq $0,bc_pend_n(%rip); jmp 1f
2:  call bc_flush_pending
1:  cmpq $0,bc_ev_n(%rip); je 9f
    cmpq $0,-32(%rbp); jne 3f
    lea bc_ev(%rip),%rsi; lea bc_pend_ev(%rip),%rdi
    mov bc_ev_n(%rip),%rcx; shl $3,%rcx; cld; rep movsq
    mov bc_ev_n(%rip),%rax; mov %rax,bc_pend_n(%rip)
    mov -24(%rbp),%rax; mov %rax,bc_pend_target(%rip)
    mov -8(%rbp),%rax; mov %rax,bc_pend_action(%rip)
    movq $0,bc_ev_n(%rip); jmp 9f
3:  mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    lea bc_ev(%rip),%rcx; mov bc_ev_n(%rip),%r8
    movq $0,bc_ev_n(%rip)
    call bc_emit_event
9:  leave
99: ret
bc_put_tuple: # rdi ptr to moved,shared,mut,mask
    push %rbp; mov %rsp,%rbp; sub $16,%rsp; push %rbx
    mov %rdi,%rbx
    mov (%rbx),%rax; call bc_putnum
    lea bc_s_sp(%rip),%rsi; call bc_puts
    mov 8(%rbx),%rax; call bc_putnum
    lea bc_s_sp(%rip),%rsi; call bc_puts
    mov 16(%rbx),%rax; call bc_putnum
    lea bc_s_sp(%rip),%rsi; call bc_puts
    mov 24(%rbx),%rax; call bc_putnum
    pop %rbx; leave; ret
bc_join_emit: # bc_join_a/b filled; emit if tuples differ
    cmpq $0,bc_flag(%rip); je 99f
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    lea bc_join_a(%rip),%rax; lea bc_join_b(%rip),%rcx
    xor %rdx,%rdx; movq $0,-8(%rbp)
1:  cmp $4,%rdx; jae 2f
    mov (%rax,%rdx,8),%rsi; cmp (%rcx,%rdx,8),%rsi; je 11f
    movq $1,-8(%rbp)
11: inc %rdx; jmp 1b
2:  cmpq $0,-8(%rbp); je 9f
    cmpq $4096,bc_joins(%rip); jb 3f
    movq $1,bc_join_trunc(%rip); jmp 9f
3:  lea bc_join_a(%rip),%rax; lea bc_join_b(%rip),%rcx
    mov (%rax),%rdx; or (%rcx),%rdx; mov %rdx,-40(%rbp)
    mov 8(%rax),%rdx; cmp 8(%rcx),%rdx; jge 31f; mov 8(%rcx),%rdx
31: mov %rdx,-32(%rbp)
    mov 16(%rax),%rdx; cmp 16(%rcx),%rdx; jge 32f; mov 16(%rcx),%rdx
32: mov %rdx,-24(%rbp)
    mov 24(%rax),%rdx; or 24(%rcx),%rdx; mov %rdx,-16(%rbp)
    call bc_line_begin
    lea bc_s_join(%rip),%rsi; call bc_puts
    mov bc_joins(%rip),%rax; call bc_putnum
    lea bc_s_a(%rip),%rsi; call bc_puts
    lea bc_join_a(%rip),%rdi; call bc_put_tuple
    lea bc_s_b(%rip),%rsi; call bc_puts
    lea bc_join_b(%rip),%rdi; call bc_put_tuple
    lea bc_s_r(%rip),%rsi; call bc_puts
    lea -40(%rbp),%rdi; call bc_put_tuple
    lea bc_s_nl(%rip),%rsi; call bc_puts
    call bc_line_end; test %rax,%rax; jz 9f
    incq bc_joins(%rip)
9:  leave
99: ret
bc_join_rec: # rdi cfg record, rsi tuple out
    mov (%rdi),%rax; mov %rax,(%rsi)
    mov 8(%rdi),%rax; mov %rax,8(%rsi)
    mov 16(%rdi),%rax; mov %rax,16(%rsi)
    mov 56(%rdi),%rax; mov %rax,24(%rsi); ret
bc_join_buf_hook: # rdi dst record, rsi src record (pre-join)
    cmpq $0,bc_flag(%rip); je 99f
    push %rsi; lea bc_join_a(%rip),%rsi; call bc_join_rec
    pop %rdi; lea bc_join_b(%rip),%rsi; call bc_join_rec
    jmp bc_join_emit
99: ret
bc_join_cur_hook: # rdi var idx, rsi buf record (pre-join)
    cmpq $0,bc_flag(%rip); je 99f
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    lea moved_flags(%rip),%rdx; mov -8(%rbp),%rax
    mov (%rdx,%rax,8),%rax; lea bc_join_a(%rip),%rcx; mov %rax,(%rcx)
    mov -8(%rbp),%rax; call varentry
    lea bc_join_a(%rip),%rcx
    mov 48(%rax),%rdx; mov %rdx,8(%rcx)
    mov 56(%rax),%rdx; mov %rdx,16(%rcx)
    lea field_mask(%rip),%rdx; mov -8(%rbp),%rax
    mov (%rdx,%rax,8),%rax; mov %rax,24(%rcx)
    mov -16(%rbp),%rdi; lea bc_join_b(%rip),%rsi; call bc_join_rec
    call bc_join_emit
    leave
99: ret
bc_cert_path: # bc_pathbuf = (outpath or inpath) + ".borrow-cert"
    push %rbx; push %r12
    mov outpath(%rip),%rbx; test %rbx,%rbx; jnz 1f
    mov inpath(%rip),%rbx
1:  lea bc_pathbuf(%rip),%r12; xor %rcx,%rcx
2:  movzbq (%rbx,%rcx),%rax; test %rax,%rax; jz 3f
    cmp $4000,%rcx; jae die
    mov %al,(%r12,%rcx); inc %rcx; jmp 2b
3:  lea bc_s_suffix(%rip),%rbx; xor %rdx,%rdx
4:  movzbq (%rbx,%rdx),%rax; mov %al,(%r12,%rcx)
    inc %rcx; inc %rdx; test %rax,%rax; jnz 4b
    pop %r12; pop %rbx; ret
bc_unlink_cert: # drop any stale sidecar before compiling
    cmpq $0,bc_flag(%rip); je 9f
    call bc_cert_path
    mov $87,%rax; lea bc_pathbuf(%rip),%rdi; syscall
9:  ret
bc_write_cert: # after successful compile only
    cmpq $0,bc_flag(%rip); je 99f
    call bc_flush_pending
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    push %rbx; push %r12; push %r13
    cmpq $0,bc_trunc(%rip); jne 1f
    cmpq $0,bc_join_trunc(%rip); je 2f
1:  lea bc_s_trunc(%rip),%rsi; call bc_rputs
2:  mov $5381,%rbx; xor %r12,%r12; lea bc_buf(%rip),%r13
3:  cmp bc_len(%rip),%r12; jae 4f
    imul $31,%rbx; movzbq (%r13,%r12),%rax; add %rax,%rbx
    mov %rbx,%rax; xor %rdx,%rdx; mov $2147483647,%rcx; div %rcx
    mov %rdx,%rbx; inc %r12; jmp 3b
4:  lea bc_s_end(%rip),%rsi; call bc_rputs
    mov bc_loans(%rip),%rax; call bc_rputnum
    lea bc_s_invs(%rip),%rsi; call bc_rputs
    mov bc_invs(%rip),%rax; call bc_rputnum
    lea bc_s_joins(%rip),%rsi; call bc_rputs
    mov bc_joins(%rip),%rax; call bc_rputnum
    lea bc_s_digest(%rip),%rsi; call bc_rputs
    mov %rbx,%rax; call bc_rputnum
    lea bc_s_nl(%rip),%rsi; call bc_rputs
    call bc_cert_path
    mov $2,%rax; lea bc_pathbuf(%rip),%rdi
    mov $577,%rsi; mov $420,%rdx; syscall
    test %rax,%rax; js die; mov %rax,%rbx
    xor %r12,%r12
5:  cmp bc_len(%rip),%r12; jae 6f
    mov $1,%rax; mov %rbx,%rdi; lea bc_buf(%rip),%rsi
    add %r12,%rsi; mov bc_len(%rip),%rdx; sub %r12,%rdx; syscall
    test %rax,%rax; jle die; add %rax,%r12; jmp 5b
6:  mov $3,%rax; mov %rbx,%rdi; syscall
    pop %r13; pop %r12; pop %rbx; leave
99: ret
# ---- CFG snapshot/join ----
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
    mov %r13,%rdi; mov %r14,%rsi; call bc_join_buf_hook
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
    mov %rbx,%rdi; mov %r13,%rsi; call bc_join_cur_hook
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
    cmp $-1,%r12; je 18f
    cmpq $23,expr_type(%rip); jne moc_ref
    cmp $-1002,%r12; jle 18f
    mov %r12,%rax; call cap_tgt_idx; mov %rax,%r12
    cmpq $-2,(%rcx,%rbx,8); jle moc_mut
    mov %r12,%rax; call varentry; incq 48(%rax); jmp 18f
moc_mut:
    mov %r12,%rax; call varentry
    cmpq $0,48(%rax); jne die_borrow; cmpq $0,56(%rax); jne die_borrow
    movq $1,56(%rax); jmp 18f
moc_ref:
    cmp $0,%r12; jl 18f
    mov expr_type(%rip),%rdi; mov expr_aux(%rip),%rsi; call lang_holder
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
    cmpq $23,expr_type(%rip); jne 19b
    mov -8(%rbp),%rdi; call clear_var_targets
    jmp 19b

# ---- Drop helpers ----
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
    lea 24(%rax),%rcx; mov %rbx,%rdx; shl $5,%rdx; add %rdx,%rcx; cmp $8,%rbx; jb .Lcl26m101; add $232,%rcx; .Lcl26m101:
    cmpq $6,16(%rcx); jne 2f
    mov 24(%rcx),%rdi; push %rbx; call droppable_aux; pop %rbx
    test %rax,%rax; jnz 8f
2:  inc %rbx; jmp 1b
8:  decq drop_depth(%rip); mov $1,%rax; pop %rbx; leave; ret
9:  decq drop_depth(%rip); xor %eax,%eax; pop %rbx; leave; ret
90: xor %eax,%eax; pop %rbx; leave; ret
# ---- safety: Send/Sync/Unpin, variance, outlives, drop-check ----
# Mirror of stage1 lang_* (asm type codes). Decl kinds: 1 Pin 2 PhantomData
# 3 PhantomPinned 4 Cell 5 Atomic 6 Mutex 7 Channel 8 Vec 9 Map 10 Box
# 11 String 12 Thread 13 TcpListener 14 TcpStream 15 PhantomFn.
lang_name3: # rdi ptr rsi len rdx first of 3 consecutive cstrs -> rax 1/0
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
lang_decl_kind: # rdi which rsi idx -> rax kind (struct only)
    test %rdi,%rdi; jnz 9f
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rsi,%rax; call struct_entry
    mov (%rax),%rcx; mov %rcx,-8(%rbp)
    mov 8(%rax),%rcx; mov %rcx,-16(%rbp)
    xor %rbx,%rbx
1:  cmp $15,%rbx; jae 90f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi
    lea lang_decl_tab(%rip),%rdx; mov (%rdx,%rbx,8),%rdx
    push %rbx; call lang_name3; pop %rbx
    test %rax,%rax; jnz 8f
    inc %rbx; jmp 1b
8:  lea 1(%rbx),%rax; pop %rbx; leave; ret
90: xor %eax,%eax; pop %rbx; leave; ret
9:  xor %eax,%eax; ret
lang_bound_kind: # rdi ptr rsi len -> rax 1 Send 2 Sync 3 Unpin 0
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); xor %rbx,%rbx
1:  cmp $3,%rbx; jae 9f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi
    lea lang_bound_tab(%rip),%rdx; mov (%rdx,%rbx,8),%rdx
    push %rbx; call lang_name3; pop %rbx
    test %rax,%rax; jnz 8f
    inc %rbx; jmp 1b
8:  lea 1(%rbx),%rax; pop %rbx; leave; ret
9:  xor %eax,%eax; pop %rbx; leave; ret
lang_decl_arg: # rdi idx rsi which rdx k -> rax kind, rdx aux (0,0 if not inst)
    push %rbx; mov %rdx,%rbx
    mov %rdi,%rax; test %rsi,%rsi; jnz 1f; call struct_entry; jmp 2f
1:  call enum_entry
2:  cmpq $2,296(%rax); jne 9f
    lea 384(%rax),%rcx; mov %rbx,%rdx; shl $4,%rdx; add %rdx,%rcx
    mov 8(%rcx),%rdx; mov (%rcx),%rax; pop %rbx; ret
9:  xor %eax,%eax; xor %edx,%edx; pop %rbx; ret
lang_is_shared: # rax kind -> rax 1/0 (shared ref, excl dyn)
    cmp $4,%rax; je 1f; cmp $11,%rax; je 1f; cmp $26,%rax; je 1f
    cmp $29,%rax; je 1f; cmp $31,%rax; je 1f; cmp $16,%rax; je 1f
    cmp $51,%rax; je 1f
    xor %eax,%eax; ret
1:  mov $1,%rax; ret
lang_is_mut: # rax kind -> rax 1/0 (mut ref, excl dyn)
    cmp $5,%rax; je 1f; cmp $12,%rax; je 1f; cmp $27,%rax; je 1f
    cmp $30,%rax; je 1f; cmp $32,%rax; je 1f; cmp $17,%rax; je 1f
    cmp $52,%rax; je 1f
    xor %eax,%eax; ret
1:  mov $1,%rax; ret
# lang_type_auto: rdi kind rsi aux rdx which(1 Send 2 Sync 3 Unpin) rcx depth
lang_type_auto:
    push %rbp; mov %rsp,%rbp; sub $80,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    cmp $32,%rcx; ja 90f
    cmp $1,%rdi; je 91f; cmp $2,%rdi; je 91f; cmp $28,%rdi; je 91f
    cmp $3,%rdi; je 91f; cmp $8,%rdi; je 91f; cmp $23,%rdi; je 91f
    cmp $38,%rdi; jb 351f; cmp $48,%rdi; jbe 91f
351:
    cmp $36,%rdi; je 36f; cmp $37,%rdi; jne 37f
36: cmpq $3,-24(%rbp); je 91f; jmp 90f
37: mov -8(%rbp),%rax; call lang_is_shared; test %rax,%rax; jz 40f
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
    mov -32(%rbp),%rcx; inc %rcx; call lang_type_auto; jmp 99f
40: mov -8(%rbp),%rax; call lang_is_mut; test %rax,%rax; jz 50f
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
    mov -32(%rbp),%rcx; inc %rcx; call lang_type_auto; jmp 99f
50: cmpq $9,-8(%rbp); jne 51f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call lang_type_auto; jmp 99f
51: cmpq $10,-8(%rbp); jne 60f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call lang_type_auto
    test %rax,%rax; jz 99f
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call lang_type_auto; jmp 99f
60: cmpq $6,-8(%rbp); jne 70f
    xor %rdi,%rdi; mov -16(%rbp),%rsi; call lang_decl_kind; mov %rax,-40(%rbp)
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
    mov -16(%rbp),%rdi; xor %rsi,%rsi; xor %rdx,%rdx; call lang_decl_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call lang_type_auto
    test %rax,%rax; jz 99f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; mov $1,%rdx; call lang_decl_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call lang_type_auto; jmp 99f
61: mov -16(%rbp),%rdi; xor %rsi,%rsi; xor %rdx,%rdx; call lang_decl_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call lang_type_auto; jmp 99f
62: mov -16(%rbp),%rax; call struct_entry; mov %rax,-48(%rbp); xor %rbx,%rbx
621: mov -48(%rbp),%rax; cmp 16(%rax),%rbx; jae 91f
    lea 24(%rax),%rcx; mov %rbx,%rdx; shl $5,%rdx; add %rdx,%rcx; cmp $8,%rbx; jb .Lcl26m102; add $232,%rcx; .Lcl26m102:
    cmpq $0,16(%rcx); je 622f
    mov 16(%rcx),%rdi; mov 24(%rcx),%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx
    push %rbx; call lang_type_auto; pop %rbx
    test %rax,%rax; jz 99f
622: inc %rbx; jmp 621b
70: cmpq $7,-8(%rbp); jne 90f
    mov -16(%rbp),%rax; call enum_entry; mov %rax,-48(%rbp); xor %rbx,%rbx
701: mov -48(%rbp),%rax; cmp 16(%rax),%rbx; jae 91f
    lea 24(%rax),%rcx; mov %rbx,%rdx; shl $5,%rdx; add %rdx,%rcx; cmp $8,%rbx; jb .Lcl26m103; add $232,%rcx; .Lcl26m103:
    cmpq $0,16(%rcx); je 702f
    mov 16(%rcx),%rdi; mov 24(%rcx),%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx
    push %rbx; call lang_type_auto; pop %rbx
    test %rax,%rax; jz 99f
702: inc %rbx; jmp 701b
90: xor %eax,%eax; jmp 99f
91: mov $1,%rax
99: pop %rbx; leave; ret
lang_var_combine: # rdi a rsi b -> rax
    test %rdi,%rdi; jnz 1f; mov %rsi,%rax; ret
1:  test %rsi,%rsi; jnz 2f; mov %rdi,%rax; ret
2:  cmp $3,%rdi; je 3f; cmp $3,%rsi; je 3f
    cmp %rsi,%rdi; je 4f
3:  mov $3,%rax; ret
4:  mov %rdi,%rax; ret
lang_var_flip: # rdi v -> rax
    cmp $1,%rdi; je 2f; cmp $2,%rdi; je 1f; mov %rdi,%rax; ret
1:  mov $2,%rax; ret
2:  mov $1,%rax; ret
lang_var_through: # rdi outer rsi inner -> rax
    test %rdi,%rdi; jz 9f; test %rsi,%rsi; jz 9f
    cmp $3,%rdi; je 3f; cmp $3,%rsi; je 3f
    cmp $2,%rdi; jne 4f; mov %rsi,%rdi; jmp lang_var_flip
3:  mov $3,%rax; ret
4:  mov %rsi,%rax; ret
9:  xor %eax,%eax; ret
# lang_decl_variance: rdi which rsi idx rdx mode rcx depth -> rax
lang_decl_variance:
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    cmp $32,%rcx; ja 93f
    mov %rsi,%rax; test %rdi,%rdi; jnz 1f; call struct_entry; jmp 2f
1:  call enum_entry
2:  mov %rax,-40(%rbp)
    cmpq $2,296(%rax); jne 3f
    mov -8(%rbp),%rdi; mov 288(%rax),%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call lang_decl_variance; jmp 99f
3:  cmpq $0,-8(%rbp); jne 4f
    xor %rdi,%rdi; mov -16(%rbp),%rsi; call lang_decl_kind; mov %rax,-48(%rbp)
    cmpq $0,-24(%rbp); jne 31f
    cmp $2,%rax; je 91f; cmp $15,%rax; je 92f; cmp $4,%rax; je 93f
    cmp $1,%rax; je 91f; cmp $8,%rax; je 91f; cmp $9,%rax; je 91f
    jmp 4f
31: cmpq $1,-24(%rbp); jne 4f
    cmpq $9,-48(%rbp); je 91f
4:  movq $0,-56(%rbp); xor %rbx,%rbx
41: mov -40(%rbp),%rax; cmp 16(%rax),%rbx; jae 42f
    lea 24(%rax),%rcx; mov %rbx,%rdx; shl $5,%rdx; add %rdx,%rcx; cmp $8,%rbx; jb .Lcl26m104; add $232,%rcx; .Lcl26m104:
    cmpq $0,16(%rcx); je 411f
    mov 16(%rcx),%rdi; mov 24(%rcx),%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx
    push %rbx; call lang_type_variance; pop %rbx
    mov %rax,%rsi; mov -56(%rbp),%rdi; call lang_var_combine
    mov %rax,-56(%rbp)
411: inc %rbx; jmp 41b
42: mov -56(%rbp),%rax; jmp 99f
91: mov $1,%rax; jmp 99f
92: mov $2,%rax; jmp 99f
93: mov $3,%rax
99: pop %rbx; leave; ret
# lang_type_variance: rdi kind rsi aux rdx mode rcx depth -> rax
lang_type_variance:
    push %rbp; mov %rsp,%rbp; sub $96,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    cmp $32,%rcx; ja 93f
    cmpq $13,-8(%rbp); jne 1f
    cmp -24(%rbp),%rsi; je 91f; jmp 90f
1:  cmpq $2,-24(%rbp); jne 2f
    mov -8(%rbp),%rax; call lang_is_shared; test %rax,%rax; jnz 91f
    mov -8(%rbp),%rax; call lang_is_mut; test %rax,%rax; jnz 93f
2:  mov -8(%rbp),%rax; call lang_is_shared; test %rax,%rax; jz 3f
    cmpq $11,-8(%rbp); jne 21f
    xor %rdi,%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call lang_decl_variance; jmp 99f
21: cmpq $31,-8(%rbp); jne 90f
    mov $1,%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call lang_decl_variance; jmp 99f
3:  mov -8(%rbp),%rax; call lang_is_mut; test %rax,%rax; jz 4f
    movq $0,-40(%rbp)
    cmpq $12,-8(%rbp); jne 31f
    xor %rdi,%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call lang_decl_variance; mov %rax,-40(%rbp)
31: cmpq $32,-8(%rbp); jne 32f
    mov $1,%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call lang_decl_variance; mov %rax,-40(%rbp)
32: cmpq $0,-40(%rbp); jne 93f; jmp 90f
4:  cmpq $16,-8(%rbp); jne 41f
    mov -16(%rbp),%rax; cmp -24(%rbp),%rax; je 91f; jmp 90f
41: cmpq $17,-8(%rbp); jne 5f
    mov -16(%rbp),%rax; cmp -24(%rbp),%rax; je 93f; jmp 90f
5:  cmpq $36,-8(%rbp); jne 51f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call lang_type_variance; jmp 99f
51: cmpq $37,-8(%rbp); jne 52f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call lang_type_variance
    test %rax,%rax; jnz 93f; jmp 90f
52: cmpq $9,-8(%rbp); jne 53f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call lang_type_variance; jmp 99f
53: cmpq $10,-8(%rbp); jne 60f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call lang_type_variance; mov %rax,-40(%rbp)
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call lang_type_variance
    mov %rax,%rsi; mov -40(%rbp),%rdi; call lang_var_combine; jmp 99f
60: cmpq $6,-8(%rbp); jne 70f
    xor %rdi,%rdi; mov -16(%rbp),%rsi; call lang_decl_kind; mov %rax,-40(%rbp)
    cmp $15,%rax; jne 601f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; xor %rdx,%rdx; call lang_decl_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call lang_type_variance
    mov %rax,%rdi; call lang_var_flip; jmp 99f
601: cmp $4,%rax; jne 602f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; xor %rdx,%rdx; call lang_decl_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call lang_type_variance
    test %rax,%rax; jnz 93f; jmp 90f
602: mov -16(%rbp),%rax; call struct_entry; mov %rax,-48(%rbp)
    cmpq $2,296(%rax); jne 61f
    mov 288(%rax),%rax; mov %rax,-56(%rbp)
    mov -16(%rbp),%rdi; xor %rsi,%rsi; xor %rdx,%rdx; call lang_decl_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call lang_type_variance; mov %rax,-64(%rbp)
    mov -16(%rbp),%rdi; xor %rsi,%rsi; mov $1,%rdx; call lang_decl_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call lang_type_variance; mov %rax,-72(%rbp)
    xor %rdi,%rdi; mov -56(%rbp),%rsi; xor %rdx,%rdx
    mov -32(%rbp),%rcx; inc %rcx; call lang_decl_variance
    mov %rax,%rdi; mov -64(%rbp),%rsi; call lang_var_through; mov %rax,-64(%rbp)
    xor %rdi,%rdi; mov -56(%rbp),%rsi; mov $1,%rdx
    mov -32(%rbp),%rcx; inc %rcx; call lang_decl_variance
    mov %rax,%rdi; mov -72(%rbp),%rsi; call lang_var_through
    mov %rax,%rsi; mov -64(%rbp),%rdi; call lang_var_combine; jmp 99f
61: xor %rdi,%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call lang_decl_variance; jmp 99f
70: cmpq $7,-8(%rbp); jne 90f
    mov -16(%rbp),%rax; call enum_entry; mov %rax,-48(%rbp)
    cmpq $2,296(%rax); jne 71f
    mov 288(%rax),%rax; mov %rax,-56(%rbp)
    mov -16(%rbp),%rdi; mov $1,%rsi; xor %rdx,%rdx; call lang_decl_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call lang_type_variance; mov %rax,-64(%rbp)
    mov -16(%rbp),%rdi; mov $1,%rsi; mov $1,%rdx; call lang_decl_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call lang_type_variance; mov %rax,-72(%rbp)
    mov $1,%rdi; mov -56(%rbp),%rsi; xor %rdx,%rdx
    mov -32(%rbp),%rcx; inc %rcx; call lang_decl_variance
    mov %rax,%rdi; mov -64(%rbp),%rsi; call lang_var_through; mov %rax,-64(%rbp)
    mov $1,%rdi; mov -56(%rbp),%rsi; mov $1,%rdx
    mov -32(%rbp),%rcx; inc %rcx; call lang_decl_variance
    mov %rax,%rdi; mov -72(%rbp),%rsi; call lang_var_through
    mov %rax,%rsi; mov -64(%rbp),%rdi; call lang_var_combine; jmp 99f
71: mov $1,%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call lang_decl_variance; jmp 99f
90: xor %eax,%eax; jmp 99f
91: mov $1,%rax; jmp 99f
93: mov $3,%rax
99: pop %rbx; leave; ret
lang_lt_add: # rdi aptr rsi alen rdx bptr rcx blen
    mov lang_lt_edge_count(%rip),%rax; cmp $32,%rax; jae die_lifetime
    lea lang_lt_edges(%rip),%r8; shl $5,%rax; add %rax,%r8
    mov %rdi,(%r8); mov %rsi,8(%r8); mov %rdx,16(%r8); mov %rcx,24(%r8)
    incq lang_lt_edge_count(%rip); ret
# lang_lt_outlives_d: rdi aptr rsi alen rdx bptr rcx blen r8 depth -> rax
lang_lt_outlives_d:
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp); mov %r8,-40(%rbp)
    cmpq $0,-16(%rbp); je 90f; cmpq $0,-32(%rbp); je 90f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx; mov -32(%rbp),%rcx
    call tr_name_eq; test %rax,%rax; jnz 91f
    cmpq $32,-40(%rbp); ja 90f
    xor %rbx,%rbx
1:  cmp lang_lt_edge_count(%rip),%rbx; jae 90f
    lea lang_lt_edges(%rip),%rax; mov %rbx,%rcx; shl $5,%rcx; add %rcx,%rax
    mov (%rax),%rdi; mov 8(%rax),%rsi; mov -8(%rbp),%rdx; mov -16(%rbp),%rcx
    push %rbx; call tr_name_eq; pop %rbx
    test %rax,%rax; jz 2f
    lea lang_lt_edges(%rip),%rax; mov %rbx,%rcx; shl $5,%rcx; add %rcx,%rax
    mov 16(%rax),%rdi; mov 24(%rax),%rsi; mov -24(%rbp),%rdx; mov -32(%rbp),%rcx
    mov -40(%rbp),%r8; inc %r8
    push %rbx; call lang_lt_outlives_d; pop %rbx
    test %rax,%rax; jnz 91f
2:  inc %rbx; jmp 1b
90: xor %eax,%eax; jmp 99f
91: mov $1,%rax
99: pop %rbx; leave; ret
lang_lt_outlives: # rdi aptr rsi alen rdx bptr rcx blen -> rax
    xor %r8,%r8; jmp lang_lt_outlives_d
lang_var_lt_set: # rdi idx rsi ptr rdx len
    cmp $0,%rdi; jl 9f; cmp $256,%rdi; jae 9f
    lea lang_var_lt_ptr(%rip),%rcx; mov %rsi,(%rcx,%rdi,8)
    lea lang_var_lt_len(%rip),%rcx; mov %rdx,(%rcx,%rdi,8)
9:  ret
lang_decl_lt_count: # rdi which rsi idx -> rax
    push %rbx; mov %rdi,%rbx
    mov %rsi,%rax; test %rdi,%rdi; jnz 1f; call struct_entry; jmp 2f
1:  call enum_entry
2:  cmpq $2,296(%rax); jne 3f; mov 288(%rax),%rsi
3:  lea lang_decl_lt_tab(%rip),%rcx
    mov %rbx,%rax; shl $7,%rax; add %rsi,%rax
    mov (%rcx,%rax,8),%rax; pop %rbx; ret
# lang_check_assign_lt: rdi dt rsi daux rdx dptr rcx dlen r8 src idx
lang_check_assign_lt:
    push %rbp; mov %rsp,%rbp; sub $80,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp); mov %r8,-40(%rbp)
    cmpq $0,-32(%rbp); je 99f
    cmpq $0,-40(%rbp); jl 99f; cmpq $256,-40(%rbp); jae 99f
    lea lang_var_lt_ptr(%rip),%rcx; mov -40(%rbp),%rax
    mov (%rcx,%rax,8),%rcx; mov %rcx,-48(%rbp)
    lea lang_var_lt_len(%rip),%rcx; mov -40(%rbp),%rax
    mov (%rcx,%rax,8),%rcx; mov %rcx,-56(%rbp)
    cmpq $0,-56(%rbp); je 99f
    mov -48(%rbp),%rdi; mov -56(%rbp),%rsi; mov -24(%rbp),%rdx; mov -32(%rbp),%rcx
    call tr_name_eq; test %rax,%rax; jnz 99f
    movq $3,-64(%rbp)
    mov -8(%rbp),%rax; call lang_is_shared; test %rax,%rax; jz 1f
    movq $1,-64(%rbp)
1:  mov -8(%rbp),%rax; call lang_is_mut; test %rax,%rax; jz 2f
    movq $3,-64(%rbp)
2:  mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call lang_holder
    cmp $1,%rax; jne 20f; movq $1,-64(%rbp); jmp 3f
20: cmp $2,%rax; jne 201f; movq $3,-64(%rbp); jmp 3f
201: cmpq $11,-8(%rbp); jne 21f
    mov $6,%rdi; mov -16(%rbp),%rsi; mov $2,%rdx; xor %rcx,%rcx
    call lang_type_variance; mov %rax,-64(%rbp)
    cmpq $0,-64(%rbp); jne 3f; movq $1,-64(%rbp); jmp 3f
21: cmpq $31,-8(%rbp); jne 22f
    mov $7,%rdi; mov -16(%rbp),%rsi; mov $2,%rdx; xor %rcx,%rcx
    call lang_type_variance; mov %rax,-64(%rbp)
    cmpq $0,-64(%rbp); jne 3f; movq $1,-64(%rbp); jmp 3f
22: cmpq $6,-8(%rbp); jne 23f
    xor %rdi,%rdi; mov -16(%rbp),%rsi; call lang_decl_lt_count
    test %rax,%rax; jz 221f
    xor %rdi,%rdi; mov -16(%rbp),%rsi; mov $2,%rdx; xor %rcx,%rcx
    call lang_decl_variance; mov %rax,-64(%rbp); jmp 3f
221: mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov $2,%rdx; xor %rcx,%rcx
    call lang_type_variance; mov %rax,-64(%rbp); jmp 3f
23: cmpq $7,-8(%rbp); jne 3f
    mov $1,%rdi; mov -16(%rbp),%rsi; call lang_decl_lt_count
    test %rax,%rax; jz 231f
    mov $1,%rdi; mov -16(%rbp),%rsi; mov $2,%rdx; xor %rcx,%rcx
    call lang_decl_variance; mov %rax,-64(%rbp); jmp 3f
231: mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov $2,%rdx; xor %rcx,%rcx
    call lang_type_variance; mov %rax,-64(%rbp)
3:  cmpq $1,-64(%rbp); jne 31f
    mov -48(%rbp),%rdi; mov -56(%rbp),%rsi; mov -24(%rbp),%rdx; mov -32(%rbp),%rcx
    call lang_lt_outlives; test %rax,%rax; jnz 99f
31: cmpq $2,-64(%rbp); jne 32f
    mov -24(%rbp),%rdi; mov -32(%rbp),%rsi; mov -48(%rbp),%rdx; mov -56(%rbp),%rcx
    call lang_lt_outlives; test %rax,%rax; jnz 99f
32: jmp die_lifetime
99: leave; ret
# lang_dc_begin: rdi owner rsi odepth rdx ot rcx oaux
lang_dc_begin:
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    cmpq $64,lang_dc_depth(%rip); jae die
    movq $0,-40(%rbp)
    cmpq $6,-24(%rbp); jne 1f
    mov -32(%rbp),%rdi; call droppable_aux; mov %rax,-40(%rbp); jmp 3f
1:  cmpq $7,-24(%rbp); jne 3f
    mov -32(%rbp),%rax; call enum_entry; mov %rax,-48(%rbp); xor %rbx,%rbx
11: mov -48(%rbp),%rax; cmp 16(%rax),%rbx; jae 3f
    lea 24(%rax),%rcx; mov %rbx,%rdx; shl $5,%rdx; add %rdx,%rcx; cmp $8,%rbx; jb .Lcl26m105; add $232,%rcx; .Lcl26m105:
    cmpq $6,16(%rcx); jne 12f
    mov 24(%rcx),%rdi; push %rbx; call droppable_aux; pop %rbx
    test %rax,%rax; jz 12f; movq $1,-40(%rbp)
12: inc %rbx; jmp 11b
3:  lea lang_dc_stack(%rip),%rax; mov lang_dc_depth(%rip),%rcx
    shl $5,%rcx; add %rcx,%rax
    mov -8(%rbp),%rcx; mov %rcx,(%rax)
    mov -16(%rbp),%rcx; mov %rcx,8(%rax)
    mov -40(%rbp),%rcx; mov %rcx,16(%rax)
    mov -24(%rbp),%rcx; mov %rcx,24(%rax)
    incq lang_dc_depth(%rip)
    pop %rbx; leave; ret
lang_dc_end:
    cmpq $0,lang_dc_depth(%rip); je 9f; decq lang_dc_depth(%rip)
9:  ret
lang_dc_owner: # -> rax owner or varcount
    cmpq $0,lang_dc_depth(%rip); jne 1f
    mov varcount(%rip),%rax; ret
1:  lea lang_dc_stack(%rip),%rax; mov lang_dc_depth(%rip),%rcx
    dec %rcx; shl $5,%rcx; add %rcx,%rax; mov (%rax),%rax; ret
lang_dc_odepth: # -> rax odepth or block_depth
    cmpq $0,lang_dc_depth(%rip); jne 1f
    mov block_depth(%rip),%rax; ret
1:  lea lang_dc_stack(%rip),%rax; mov lang_dc_depth(%rip),%rcx
    dec %rcx; shl $5,%rcx; add %rcx,%rax; mov 8(%rax),%rax; ret
lang_dc_borrow: # rdi tidx; inline/generic bodies: caller dc does not apply
    cmpq $0,inline_active(%rip); jne 9f
    cmpq $0,lang_dc_depth(%rip); je 9f
    cmp $0,%rdi; jl 9f
    push %rbx; push %r12; mov %rdi,%r12; xor %rbx,%rbx
1:  cmp lang_dc_depth(%rip),%rbx; jae 8f
    lea lang_dc_stack(%rip),%rax; mov %rbx,%rcx; shl $5,%rcx; add %rcx,%rax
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
lang_is_pin: # rdi kind rsi aux -> rax
    cmp $6,%rdi; jne 9f
    xor %rdi,%rdi; call lang_decl_kind
    cmp $1,%rax; je 8f
9:  xor %eax,%eax; ret
8:  mov $1,%rax; ret
lang_lb_has: # rax ptr rdx len -> rax 1/0
    cmpq $0,lang_lb_overflow(%rip); jne 8f
    push %rbx; push %r12; push %r13
    mov %rax,%r12; mov %rdx,%r13; xor %rbx,%rbx
1:  cmp lang_lb_count(%rip),%rbx; jae 9f
    lea lang_lb_lens(%rip),%rax; cmp %r13,(%rax,%rbx,8); jne 2f
    lea lang_lb_ptrs(%rip),%rax; mov (%rax,%rbx,8),%rdi
    mov %r13,%rsi; mov %r12,%rdx; mov %r13,%rcx
    push %rbx; call tr_name_eq; pop %rbx
    test %rax,%rax; jnz 7f
2:  inc %rbx; jmp 1b
7:  mov $1,%rax; jmp 10f
9:  xor %eax,%eax
10: pop %r13; pop %r12; pop %rbx; ret
8:  mov $1,%rax; ret
lang_lb_add: # rdi ptr rsi len
    push %rdi; push %rsi; mov %rdi,%rax; mov %rsi,%rdx
    call lang_lb_has; pop %rsi; pop %rdi
    test %rax,%rax; jnz 9f
    cmpq $128,lang_lb_count(%rip); jae 8f
    mov lang_lb_count(%rip),%rcx
    lea lang_lb_ptrs(%rip),%rax; mov %rdi,(%rax,%rcx,8)
    lea lang_lb_lens(%rip),%rax; mov %rsi,(%rax,%rcx,8)
    incq lang_lb_count(%rip); ret
8:  movq $1,lang_lb_overflow(%rip)
9:  ret
# lang_parse_where: rdi tidx (-1 = non-generic, lifetime bounds only;
# >=0 generic template, T bounds go to gp_tmp_bounds). pos after ret type.
lang_parse_where:
    push %rbp; mov %rsp,%rbp; sub $80,%rsp; push %rbx
    mov %rdi,-8(%rbp)
    call peekident; test %rdx,%rdx; jz 99f
    mov %rax,%rdi; mov %rdx,%rsi; lea lang_n_where(%rip),%rdx
    push %rsi; call lang_name3; pop %rsi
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
    call lang_lt_add; jmp 8f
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
    call lang_bound_kind; test %rax,%rax; jz die_lifetime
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
lang_check_return_origin: # validate/record actual returned origin param
    cmpq $0,inline_active(%rip); jne 99f
    cmpq $0,lang_ret_lt_len(%rip); je 99f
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
    mov lang_ret_lt_ptr(%rip),%rdx; mov lang_ret_lt_len(%rip),%rcx
    call lang_lt_outlives; test %rax,%rax; jz die_lifetime
    cmpq $-2,lang_cur_origin(%rip); jne 2f
    mov -8(%rbp),%rax; mov %rax,lang_cur_origin(%rip); jmp 98f
2:  mov -8(%rbp),%rax; cmp lang_cur_origin(%rip),%rax; jne die_lifetime
98: leave
99: ret
# ---- conditional-move drop flag (mirror stage1) ----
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
