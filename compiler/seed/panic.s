# Pirbaba seed compiler module: panic (included by compiler/seed/main.s, in order).
# ---- panic unwind ----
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
    cmpq $999999,%rbx; jne 21f
    lea s_a_thunk_fat(%rip),%rsi; call emits; jmp 22f
21: xor %rdi,%rdi; mov %rbx,%rsi; call emit_drop_at_ptr
22:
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
register_fat_drop: # rdi var idx; Future/Task let local, kind 3 (2=cap-nodrop skip)
    # Scope exit deep-cancels if ownership flag still set; move-out
    # and forget clear it (forget = detach). Panic thunk aux 999999.
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx
    mov %rdi,-8(%rbp)
    cmpq $256,defer_count(%rip); jae die
    mov defer_count(%rip),%rcx; mov %rcx,-32(%rbp)
    lea defer_kinds(%rip),%rax; movq $3,(%rax,%rcx,8)
    lea defer_vars(%rip),%rax; mov -8(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea defer_auxs(%rip),%rax; movq $999999,(%rax,%rcx,8)
    lea defer_starts(%rip),%rax; movq $0,(%rax,%rcx,8)
    lea defer_ends(%rip),%rax; movq $0,(%rax,%rcx,8)
    incq defer_count(%rip)
    mov -8(%rbp),%rax; call varentry; mov 16(%rax),%rax; mov %rax,-24(%rbp)
    add $3,%rax
    cmp nextslot(%rip),%rax; jae 6f; mov nextslot(%rip),%rax; inc %rax
6:  cmp maxslot(%rip),%rax; ja 7f; mov maxslot(%rip),%rax; inc %rax
7:  cmp $7,%rax; jae 71f; mov $7,%rax
71: lea dropflag_slot(%rip),%rcx
    mov -8(%rbp),%rdx; mov %rax,(%rcx,%rdx,8); mov %rax,-40(%rbp)
    mov %rax,maxslot(%rip); inc %rax
    cmp nextslot(%rip),%rax; jbe 8f; mov %rax,nextslot(%rip)
8:  mov -8(%rbp),%rdi; mov $1,%rsi; call drop_flag_emit
    cmpq $1,panic_used(%rip); jne 9f
    mov -24(%rbp),%rcx; inc %rcx
    mov -32(%rbp),%rdi; mov $1,%rsi; mov $999999,%rdx; mov -40(%rbp),%r8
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

emit_drop_elems: # rdi mode(0 slot,1 ptr) rsi arg rdx aux; CL25 Vec/Map elems
    push %rbp; mov %rsp,%rbp; sub $96,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    xor %edi,%edi; mov -24(%rbp),%rsi; call lang_decl_kind
    mov %rax,-32(%rbp); cmp $8,%rax; je 1f; cmp $9,%rax; jne 99f
1:  xor %edx,%edx; cmpq $9,-32(%rbp); jne 2f; mov $1,%rdx
2:  mov -24(%rbp),%rdi; xor %esi,%esi; call lang_decl_arg
    mov %rdx,-40(%rbp); cmp $6,%rax; jne 99f
    mov -40(%rbp),%rdi; call droppable_aux; test %rax,%rax; jz 99f
    mov $6,%rax; mov -40(%rbp),%rdi; call type_size; imul $8,%rax
    mov %rax,-48(%rbp)
    incq labelctr(%rip); mov labelctr(%rip),%rax; mov %rax,-56(%rbp)
    movq $1,temp_used(%rip)
    cmpq $9,-32(%rbp); je 10f
    lea s_cl25_vec_push(%rip),%rsi; call emits; jmp 11f
10: lea s_cl25_map_push(%rip),%rsi; call emits
11: cmpq $0,-8(%rbp); jne 12f
    lea s_cl25_lea_minus_rcx(%rip),%rsi; call emits
    mov -16(%rbp),%rax; inc %rax; imul $8,%rax; call emitnum
    lea s_cl25_rbp_rcx(%rip),%rsi; call emits; jmp 13f
12: lea s_cl25_mov_sp_rcx(%rip),%rsi; call emits
    mov drop_stack_off(%rip),%rax
    cmpq $9,-32(%rbp); je 121f; add $32,%rax; jmp 122f
121: add $48,%rax
122: call emitnum
    lea s_cl25_rsp_rcx(%rip),%rsi; call emits
    cmpq $0,-16(%rbp); je 13f
    lea s_cl25_lea_rcx(%rip),%rsi; call emits
    mov -16(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_cl25_rcx_rcx(%rip),%rsi; call emits
13: cmpq $9,-32(%rbp); je 14f
    lea s_cl25_vec_load(%rip),%rsi; call emits; jmp 15f
14: lea s_cl25_map_load(%rip),%rsi; call emits
15: mov -56(%rbp),%rax; lea s_cl25_L(%rip),%rsi; call emitlabel
    lea s_cl25_colon(%rip),%rsi; call emits
    cmpq $9,-32(%rbp); je 16f
    lea s_cl25_vec_cmp(%rip),%rsi; call emits; jmp 17f
16: lea s_cl25_map_cmp(%rip),%rsi; call emits
17: mov -56(%rbp),%rax; call emitnum
    lea s_cl25_nl(%rip),%rsi; call emits
    cmpq $9,-32(%rbp); jne 18f
    lea s_cl25_map_state(%rip),%rsi; call emits
    mov -56(%rbp),%rax; call emitnum
    lea s_cl25_nl(%rip),%rsi; call emits
18: cmpq $9,-32(%rbp); je 19f
    lea s_cl25_vec_idx(%rip),%rsi; call emits; jmp 20f
19: lea s_cl25_map_idx(%rip),%rsi; call emits
20: mov -48(%rbp),%rax; call emitnum
    cmpq $9,-32(%rbp); je 21f
    lea s_cl25_rcx_rdi(%rip),%rsi; call emits; jmp 22f
21: lea s_cl25_rcx_rdi_map(%rip),%rsi; call emits
22: lea s_cl25_push_rdi(%rip),%rsi; call emits
    mov drop_stack_off(%rip),%rax; mov %rax,-64(%rbp)
    movq $0,drop_stack_off(%rip)
    xor %edi,%edi; mov -40(%rbp),%rsi; call emit_drop_rec_ptr
    mov -64(%rbp),%rax; mov %rax,drop_stack_off(%rip)
    lea s_cl25_pop_rcx(%rip),%rsi; call emits
    cmpq $9,-32(%rbp); je 23f
    lea s_cl25_vec_next(%rip),%rsi; call emits
    mov -56(%rbp),%rax; call emitnum
    lea s_cl25_nl(%rip),%rsi; call emits; jmp 24f
23: lea s_cl25_map_next_label(%rip),%rsi; call emits
    mov -56(%rbp),%rax; call emitnum
    lea s_cl25_colon(%rip),%rsi; call emits
    lea s_cl25_map_next(%rip),%rsi; call emits
    mov -56(%rbp),%rax; call emitnum
    lea s_cl25_nl(%rip),%rsi; call emits
24: lea s_cl25_end_label(%rip),%rsi; call emits
    mov -56(%rbp),%rax; call emitnum
    lea s_cl25_colon(%rip),%rsi; call emits
    cmpq $9,-32(%rbp); je 25f
    lea s_cl25_vec_pop(%rip),%rsi; call emits; jmp 99f
25: lea s_cl25_map_pop(%rip),%rsi; call emits
99: leave; ret
emit_drop_rec_slot: # rdi word0 slot rsi aux; elems, own drop, then fields
    push %rbp; mov %rsp,%rbp; sub $96,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    xor %edi,%edi; mov -8(%rbp),%rsi; mov -16(%rbp),%rdx; call emit_drop_elems
    mov -16(%rbp),%rdi; call find_drop_method; cmp $0,%rax; jl 1f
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
    mov $1,%rdi; mov -8(%rbp),%rsi; mov -16(%rbp),%rdx; call emit_drop_elems
    mov -16(%rbp),%rdi; call find_drop_method; cmp $0,%rax; jl 1f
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
    cmpq $24,24(%rax); je emit_drop_fat
    cmpq $25,24(%rax); je emit_drop_fat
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
emit_drop_fat: # entered from emit_drop_var frame: -8 idx -16 entry -32 label -40 flag
    cmpq $0,-40(%rbp); jle 2f
    incq labelctr(%rip); mov labelctr(%rip),%rax; mov %rax,-32(%rbp)
    lea s_cmpq0_minus(%rip),%rsi; call emits
    mov -40(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_rbp_je(%rip),%rsi; call emits
    mov -32(%rbp),%rax; lea s_Ldf(%rip),%rsi; call emitlabel
    lea s_nl(%rip),%rsi; call emits
    mov -8(%rbp),%rdi; xor %rsi,%rsi; call drop_flag_emit
2:  call emit_drop_preserve
    lea s_mov(%rip),%rsi; call emits
    mov -16(%rbp),%rax; mov 16(%rax),%rax; inc %rax; call emit_slot_stack
    lea s_a_fatdrop1(%rip),%rsi; call emits
    mov -16(%rbp),%rax; mov 16(%rax),%rax; call emit_slot_stack
    lea s_a_fatdrop2(%rip),%rsi; call emits
    call emit_xmm_spill
    lea s_call(%rip),%rsi; call emits
    lea l_pir_deep(%rip),%rsi; call emits
    lea s_nl(%rip),%rsi; call emits
    call emit_xmm_restore
    call emit_drop_restore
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
    lea defer_kinds(%rip),%rcx; cmpq $2,(%rcx,%rbx,8); je 1b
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
    call lang_lt_add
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
# lang_param_lt_outlives: rdi param idx, rsi ret lt id -> rax 1/0
lang_param_lt_outlives:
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
    call lang_lt_outlives; leave; ret
8:  mov $1,%rax; ret
9:  xor %eax,%eax; ret
resolve_ret_ref: # fn_ret_type/param_types/param_lt_ids/param_count -> ret_ref_param
    # &self elision, outlives matching (first match wins)
    movq $-1,ret_ref_param(%rip)
    mov parsed_lt_ptr(%rip),%rax; mov %rax,lang_ret_lt_ptr(%rip)
    mov parsed_lt_len(%rip),%rax; mov %rax,lang_ret_lt_len(%rip)
    mov fn_ret_type(%rip),%rax
    cmp $8,%rax; je 8f
    cmp $4,%rax; je 1f; cmp $5,%rax; je 1f
    cmp $11,%rax; je 1f; cmp $12,%rax; je 1f
    cmp $16,%rax; je 1f; cmp $17,%rax; je 1f
    cmp $21,%rax; je 1f; cmp $22,%rax; je 1f; cmp $26,%rax; je 1f; cmp $27,%rax; je 1f
    cmp $29,%rax; je 1f; cmp $30,%rax; je 1f
    cmp $31,%rax; je 1f; cmp $32,%rax; je 1f
    cmp $6,%rax; jne 99f
    mov $6,%rdi; mov fn_ret_aux(%rip),%rsi; call lang_holder
    test %rax,%rax; jz 99f; jmp 1f
8:  # &str return: no elision gate (fat ptr copy); an explicit lifetime
    # must be declared and match exactly one param lifetime.
    push %rbx; push %r12; push %r13
    call lt_id_of_parsed; mov %rax,%r13; test %rax,%rax; jz 82f
    xor %rbx,%rbx; xor %r12,%r12
81: cmp param_count(%rip),%rbx; jae 83f
    mov %rbx,%rdi; mov %r13,%rsi; push %rbx
    call lang_param_lt_outlives; pop %rbx
    test %rax,%rax; jz 84f
    test %r12,%r12; jnz 85f; mov %rbx,ret_ref_param(%rip)
85: inc %r12
84: inc %rbx; jmp 81b
83: cmp $1,%r12; jb die_lifetime
82: pop %r13; pop %r12; pop %rbx; ret
1:  push %rbx; push %r12; push %r13
    call lt_id_of_parsed; mov %rax,%r13
    test %rax,%rax; jnz 10f
    cmpq $1,lang_recv_kind(%rip); je 11f
    cmpq $2,lang_recv_kind(%rip); jne 10f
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
    call lang_holder; test %rax,%rax; jz 22f
21: test %r13,%r13; jnz 23f
    inc %r12; mov %rbx,ret_ref_param(%rip); jmp 22f
23: mov %rbx,%rdi; mov %r13,%rsi; push %rbx
    call lang_param_lt_outlives; pop %rbx
    test %rax,%rax; jz 22f
    test %r12,%r12; jnz 24f; mov %rbx,ret_ref_param(%rip)
24: inc %r12
22: inc %rbx; jmp 2b
3:  test %r13,%r13; jnz 31f
    cmp $1,%r12; jne die_lifetime; jmp 32f
31: cmp $1,%r12; jb die_lifetime
32: pop %r13; pop %r12; pop %rbx
99: ret
count_param_word: # rax param type, parsed_aux aux -> param_words += words
    incq param_words(%rip)
    cmp $8,%rax; je 2f; cmp $21,%rax; je 2f; cmp $22,%rax; je 2f
    cmp $23,%rax; je 2f; cmp $24,%rax; je 2f; cmp $25,%rax; je 2f
    cmp $6,%rax; jne 1f
    push %rax; mov $6,%rdi; mov parsed_aux(%rip),%rsi; call lang_cat
    cmp $2,%rax; je 3f; cmp $3,%rax; jne 4f
3:  incq param_words(%rip)
4:  pop %rax; jmp 1f
2:  incq param_words(%rip)
1:  cmpq $12,param_words(%rip); ja die_params; ret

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
