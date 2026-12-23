# Pirbaba seed compiler module: closures (included by compiler/seed/main.s, in order).
# ---- closures + async ----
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
# fn sig interned kind23: a0k=n, a0aux=kinds packed base64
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
    cmp $13,%rax; je 1f; cmp $14,%rax; je 1f; cmp $33,%rax; je 1f; cmp $34,%rax; je 1f; cmp $35,%rax; je 1f
    cmp $45,%rax; jb 2f; cmp $55,%rax; jbe 1f
2:  cmp $1,%rax; je 1f; cmp $2,%rax; je 1f; cmp $28,%rax; je 1f
    cmp $4,%rax; je 1f; cmp $5,%rax; je 1f
    cmp $26,%rax; je 1f; cmp $27,%rax; je 1f
    cmp $29,%rax; je 1f; cmp $30,%rax; je 1f
    cmp $11,%rax; je 1f; cmp $12,%rax; je 1f
    cmp $31,%rax; je 1f; cmp $32,%rax; je 1f
    cmp $51,%rax; je 1f; cmp $52,%rax; je 1f
    cmp $8,%rax; je 1f # CL13 &str fn param/ret
    xor %eax,%eax; ret
1:  mov $1,%rax; ret
sig_param_check: # rax kind -> ret, or die_cl5 composite / die_type other
    cmp $6,%rax; je die_cl5; cmp $7,%rax; je die_cl5
    cmp $9,%rax; je die_cl5; cmp $10,%rax; je die_cl5
    call sig_kind_ok; test %rax,%rax; jz die_type; ret
sig_ret_check: # rax kind, rdi aux -> ret, or die_hb15 / die_type
    # HB15: Option/Result return with a one-word payload (tagged
    # size 2, %rax payload / %rdx tag) is supported; larger
    # tagged and struct/enum/array/fn returns name the limit.
    cmp $9,%rax; je 1f; cmp $10,%rax; jne 2f
1:  call type_size; cmp $2,%rax; ja die_hb15; ret
2:  cmp $3,%rax; je die_hb15; cmp $6,%rax; je die_hb15
    cmp $7,%rax; je die_hb15; cmp $23,%rax; je die_hb15
    cmp $24,%rax; je die_hb15; cmp $25,%rax; je die_hb15
    call sig_kind_ok; test %rax,%rax; jz die_type; ret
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
    movq $1,gen_active(%rip); call parse_fn; movq $0,gen_active(%rip)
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
# ---- closure capture helpers (stage0 mirror of stage1 cl_*) ----
cap_is_shared_ref: # rax kind -> rax 1/0
    cmp $4,%rax; je 1f; cmp $11,%rax; je 1f; cmp $21,%rax; je 1f
    cmp $26,%rax; je 1f; cmp $29,%rax; je 1f; cmp $31,%rax; je 1f
    cmp $51,%rax; je 1f
    xor %eax,%eax; ret
1:  mov $1,%rax; ret
cap_is_mut_ref: # rax kind -> rax 1/0
    cmp $5,%rax; je 1f; cmp $12,%rax; je 1f; cmp $22,%rax; je 1f
    cmp $27,%rax; je 1f; cmp $30,%rax; je 1f; cmp $32,%rax; je 1f
    cmp $52,%rax; je 1f
    xor %eax,%eax; ret
1:  mov $1,%rax; ret
cap_is_newfat: # rax kind -> rax 1/0 (fn/Future/Task)
    cmp $23,%rax; je 1f; cmp $24,%rax; je 1f; cmp $25,%rax; je 1f
    xor %eax,%eax; ret
1:  mov $1,%rax; ret
cap_tgt_idx: # rax signed target -> rax idx or -1
    cmp $0,%rax; jge 9f
    cmp $-1002,%rax; jle 1f
    cmp $-2,%rax; jle 2f
    mov $-1,%rax; ret
1:  neg %rax; sub $1002,%rax; ret
2:  neg %rax; sub $2,%rax; ret
9:  ret
# cap_droppable: rdi kind rsi aux rdx depth -> rax 1/0 (transitive)
cap_droppable:
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    cmp $16,%rdx; ja 90f
    cmpq $6,-8(%rbp); jne 1f
    mov -16(%rbp),%rdi; call droppable_aux; jmp 99f
1:  cmpq $7,-8(%rbp); jne 2f
    mov -16(%rbp),%rax; call enum_entry; mov %rax,-32(%rbp); xor %rbx,%rbx
11: mov -32(%rbp),%rax; cmp 16(%rax),%rbx; jae 90f
    lea 24(%rax),%rcx; mov %rbx,%rax; shl $5,%rax; add %rax,%rcx; cmp $8,%rbx; jb .Lcl26m106; add $232,%rcx; .Lcl26m106:
    cmpq $0,16(%rcx); je 12f
    mov 16(%rcx),%rdi; mov 24(%rcx),%rsi; mov -24(%rbp),%rdx; inc %rdx
    push %rbx; call cap_droppable; pop %rbx
    test %rax,%rax; jnz 91f
12: inc %rbx; jmp 11b
2:  cmpq $9,-8(%rbp); jne 3f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx; inc %rdx
    call cap_droppable; jmp 99f
3:  cmpq $10,-8(%rbp); jne 4f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx; inc %rdx
    call cap_droppable; test %rax,%rax; jnz 91f
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx; inc %rdx
    call cap_droppable; jmp 99f
4:  cmpq $3,-8(%rbp); jne 90f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx; inc %rdx
    call cap_droppable; jmp 99f
90: xor %eax,%eax; jmp 99f
91: mov $1,%rax
99: pop %rbx; leave; ret
gen_puts_if: # rdi cstr, rsi put flag
    test %rsi,%rsi; jz 9f; jmp gen_puts
9:  ret
# gen_type: rdi kind rsi aux rdx put rcx depth -> rax 1 renderable / 0
gen_type:
    push %rbp; mov %rsp,%rbp; sub $96,%rsp
    push %rbx; push %r12
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    cmp $16,%rcx; ja gt_no
    # scalars
    lea gt_scalar_tab(%rip),%rbx; xor %r12,%r12
gt_sc: cmp $14,%r12; jae gt_nonscalar
    mov (%rbx,%r12,8),%rax; cmp -8(%rbp),%rax; jne gt_sc_next
    cmpq $0,-24(%rbp); je gt_yes
    lea gt_scalar_names(%rip),%rax; mov (%rax,%r12,8),%rdi
    call gen_puts; jmp gt_yes
gt_sc_next: inc %r12; jmp gt_sc
gt_nonscalar:
    cmpq $8,-8(%rbp); jne gt_not_str
    lea g_ty_str(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if; jmp gt_yes
gt_not_str:
    # simple refs 4/5/26/27/29/30
    mov -8(%rbp),%rax
    cmp $4,%rax; je gt_ref_i64; cmp $5,%rax; je gt_refmut_i64
    cmp $26,%rax; je gt_ref_bool; cmp $27,%rax; je gt_refmut_bool
    cmp $29,%rax; je gt_ref_f64; cmp $30,%rax; je gt_refmut_f64
    cmp $11,%rax; je gt_ref_decl; cmp $12,%rax; je gt_refmut_decl
    cmp $31,%rax; je gt_ref_decl; cmp $32,%rax; je gt_refmut_decl
    cmp $21,%rax; je gt_dyn; cmp $22,%rax; je gt_dynmut
    cmp $36,%rax; je gt_ptrconst; cmp $37,%rax; je gt_ptrmut
    cmp $51,%rax; je gt_arrref; cmp $52,%rax; je gt_arrrefmut
    cmp $3,%rax; je gt_array
    cmp $9,%rax; je gt_option; cmp $10,%rax; je gt_result
    cmp $23,%rax; je gt_fn; cmp $24,%rax; je gt_future
    cmp $25,%rax; je gt_task
    cmp $6,%rax; je gt_decl; cmp $7,%rax; je gt_decl
    jmp gt_no
gt_ref_i64:
    lea g_ty_amp(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
    lea g_i64(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if; jmp gt_yes
gt_refmut_i64:
    lea g_ty_ampmut(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
    lea g_i64(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if; jmp gt_yes
gt_ref_bool:
    lea g_ty_amp(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
    lea g_bool(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if; jmp gt_yes
gt_refmut_bool:
    lea g_ty_ampmut(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
    lea g_bool(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if; jmp gt_yes
gt_ref_f64:
    lea g_ty_amp(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
    lea g_f64(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if; jmp gt_yes
gt_refmut_f64:
    lea g_ty_ampmut(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
    lea g_f64(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if; jmp gt_yes
gt_ref_decl:
    lea g_ty_amp(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
    jmp gt_decl_inner
gt_refmut_decl:
    lea g_ty_ampmut(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
    jmp gt_decl_inner
gt_dyn:
    lea g_ty_ampdyn(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
    jmp gt_dyn_name
gt_dynmut:
    lea g_ty_ampmutdyn(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
gt_dyn_name:
    cmpq $64,-16(%rbp); jae gt_no
    cmpq $0,-24(%rbp); je gt_yes
    lea tr_traits(%rip),%rax; mov -16(%rbp),%rcx; shl $11,%rcx; add %rcx,%rax
    mov 8(%rax),%rsi; mov (%rax),%rdi; call gen_putn; jmp gt_yes
gt_ptrconst:
    lea g_ty_ptrconst(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
    jmp gt_pool0
gt_ptrmut:
    lea g_ty_ptrmut(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
    jmp gt_pool0
gt_option:
    lea g_ty_option(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call gen_type
    test %rax,%rax; jz gt_no
    lea g_ty_gt(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if; jmp gt_yes
gt_result:
    lea g_ty_result(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call gen_type
    test %rax,%rax; jz gt_no
    lea g_comma_sp(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call gen_type
    test %rax,%rax; jz gt_no
    lea g_ty_gt(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if; jmp gt_yes
gt_pool0:
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call gen_type; jmp gt_ret
gt_arrref:
    lea g_ty_amp(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
    jmp gt_array
gt_arrrefmut:
    lea g_ty_ampmut(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
gt_array:
    lea g_ty_lb(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call gen_type
    test %rax,%rax; jz gt_no
    lea g_ty_semi(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
    cmpq $0,-24(%rbp); je gt_arr_len_done
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rax,%rdi; call gen_putnum
gt_arr_len_done:
    lea g_ty_rb(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if; jmp gt_yes
gt_future:
    lea g_ty_future(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
    jmp gt_fut_inner
gt_task:
    lea g_ty_task(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
gt_fut_inner:
    mov -16(%rbp),%rdi; xor %rsi,%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call gen_type
    test %rax,%rax; jz gt_no
    lea g_ty_gt(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if; jmp gt_yes
gt_fn:
    lea g_ty_fn(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
    mov -16(%rbp),%rdi; call sig_n; mov %rax,-40(%rbp)
    xor %rbx,%rbx
gt_fn_loop:
    cmp -40(%rbp),%rbx; jae gt_fn_ret
    test %rbx,%rbx; jz gt_fn_p
    lea g_comma_sp(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
gt_fn_p:
    mov -16(%rbp),%rdi; mov %rbx,%rsi; call sig_param; mov %rax,-48(%rbp)
    mov -16(%rbp),%rdi; mov %rbx,%rsi; call sig_paux; mov %rax,%rsi
    mov -48(%rbp),%rdi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx
    push %rbx; call gen_type; pop %rbx
    test %rax,%rax; jz gt_no
    inc %rbx; jmp gt_fn_loop
gt_fn_ret:
    lea g_arrow(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
    mov -16(%rbp),%rdi; call sig_ret; mov %rax,-48(%rbp)
    mov -16(%rbp),%rdi; call sig_retaux; mov %rax,%rsi
    mov -48(%rbp),%rdi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx; call gen_type; jmp gt_ret
gt_decl:
gt_decl_inner:
    # decl kind from -8: 6/11/12 struct, 7/31/32 enum
    mov -16(%rbp),%rax
    cmpq $7,-8(%rbp); je gt_decl_enum
    cmpq $31,-8(%rbp); je gt_decl_enum
    cmpq $32,-8(%rbp); je gt_decl_enum
    call struct_entry; jmp gt_decl_have
gt_decl_enum:
    call enum_entry
gt_decl_have:
    mov %rax,-40(%rbp)
    cmpq $1,296(%rax); je gt_no
    cmpq $3,296(%rax); je gt_synth
    cmpq $0,-24(%rbp); je gt_decl_args
    mov -40(%rbp),%rax; mov 8(%rax),%rsi; mov (%rax),%rdi; call gen_putn
gt_decl_args:
    mov -40(%rbp),%rax; cmpq $2,296(%rax); jne gt_yes
    cmpq $0,280(%rax); je gt_yes
    lea g_ty_lt(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
    xor %rbx,%rbx; movq $0,-48(%rbp)
gt_arg_loop:
    mov -40(%rbp),%rax; cmp 280(%rax),%rbx; jae gt_arg_done
    lea 384(%rax),%rcx; mov %rbx,%rax; shl $4,%rax; add %rax,%rcx
    cmpq $0,(%rcx); je gt_arg_next
    cmpq $0,-48(%rbp); je gt_arg_put
    lea g_comma_sp(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
gt_arg_put:
    movq $1,-48(%rbp)
    mov -40(%rbp),%rax; lea 384(%rax),%rcx
    mov %rbx,%rax; shl $4,%rax; add %rax,%rcx
    mov (%rcx),%rdi; mov 8(%rcx),%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx
    push %rbx; call gen_type; pop %rbx
    test %rax,%rax; jz gt_no
gt_arg_next:
    inc %rbx; jmp gt_arg_loop
gt_arg_done:
    lea g_ty_gt(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if; jmp gt_yes
gt_synth:
    mov -40(%rbp),%rax; mov 464(%rax),%rax
    cmp $1,%rax; je gt_tuple
    cmp $2,%rax; je gt_slice
    cmp $3,%rax; je gt_slicemut
    cmp $4,%rax; je gt_simd4
    cmp $5,%rax; je gt_simd2
    jmp gt_no
gt_simd4:
    lea g_ty_i64x4(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if; jmp gt_yes
gt_simd2:
    lea g_ty_f64x2(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if; jmp gt_yes
gt_slice:
    lea g_ty_ampslice(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
    jmp gt_slice_elem
gt_slicemut:
    lea g_ty_ampmutslice(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
gt_slice_elem:
    mov -40(%rbp),%rax; mov 472(%rax),%rdi; mov 480(%rax),%rsi
    mov -24(%rbp),%rdx; mov -32(%rbp),%rcx; inc %rcx; call gen_type
    test %rax,%rax; jz gt_no
    lea g_ty_rb(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if; jmp gt_yes
gt_tuple:
    lea g_ty_lp(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
    xor %rbx,%rbx
gt_tup_loop:
    mov -40(%rbp),%rax; cmp 16(%rax),%rbx; jae gt_tup_done
    test %rbx,%rbx; jz gt_tup_put
    lea g_comma_sp(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
gt_tup_put:
    mov -40(%rbp),%rax; lea 24(%rax),%rcx
    mov %rbx,%rax; shl $5,%rax; add %rax,%rcx; cmp $8,%rbx; jb .Lcl26m107; add $232,%rcx; .Lcl26m107:
    mov 16(%rcx),%rdi; mov 24(%rcx),%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; inc %rcx
    push %rbx; call gen_type; pop %rbx
    test %rax,%rax; jz gt_no
    inc %rbx; jmp gt_tup_loop
gt_tup_done:
    mov -40(%rbp),%rax; cmpq $1,16(%rax); jne gt_tup_close
    lea g_ty_comma(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if
gt_tup_close:
    lea g_ty_rp(%rip),%rdi; mov -24(%rbp),%rsi; call gen_puts_if; jmp gt_yes
gt_yes:
    mov $1,%rax; jmp gt_ret
gt_no:
    xor %eax,%eax
gt_ret:
    pop %r12; pop %rbx; leave; ret
# cap_mutuse: rdi name ptr, rsi name end, rdx body start, rcx body end
# -> rax 0 read-only, 1 assign/compound/field/index assign, 2 &mut name.
cap_mutuse:
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    push %rbx; push %r12; push %r13
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    # backward: & mut <name>
    mov -8(%rbp),%rbx
1:  cmp -24(%rbp),%rbx; jbe 5f
    dec %rbx; movzbq (%rbx),%rax
    cmp $32,%rax; je 1b; cmp $9,%rax; je 1b
    cmp $10,%rax; je 1b; cmp $13,%rax; je 1b
    mov %al,%r8b; call isident; jnc 5f
    lea 1(%rbx),%r12
2:  cmp -24(%rbp),%rbx; jbe 3f
    dec %rbx; mov (%rbx),%r8b; call isident; jc 2b
    inc %rbx
3:  mov %r12,%rdx; sub %rbx,%rdx; mov %rbx,%rax; call kwid
    cmp $9,%rax; jne 5f
4:  cmp -24(%rbp),%rbx; jbe 5f
    dec %rbx; movzbq (%rbx),%rax
    cmp $32,%rax; je 4b; cmp $9,%rax; je 4b
    cmp $10,%rax; je 4b; cmp $13,%rax; je 4b
    cmp $38,%rax; jne 5f
    mov $2,%rax; jmp 99f
5:  # forward chain: (.field | .0 | [..])* then assign op
    mov -16(%rbp),%rbx
51: cmp -32(%rbp),%rbx; jae 90f
    movzbq (%rbx),%rax
    cmp $32,%rax; je 52f; cmp $9,%rax; je 52f
    cmp $10,%rax; je 52f; cmp $13,%rax; jne 53f
52: inc %rbx; jmp 51b
53: cmp $46,%rax; je 54f
    cmp $91,%rax; je 60f
    jmp 70f
54: inc %rbx
55: cmp -32(%rbp),%rbx; jae 90f
    movzbq (%rbx),%rax
    cmp $32,%rax; je 56f; cmp $9,%rax; je 56f
    cmp $10,%rax; je 56f; cmp $13,%rax; jne 57f
56: inc %rbx; jmp 55b
57: mov %al,%r8b; call isident; jnc 90f
58: cmp -32(%rbp),%rbx; jae 51b
    mov (%rbx),%r8b; call isident; jnc 51b
    inc %rbx; jmp 58b
60: xor %r12,%r12
61: cmp -32(%rbp),%rbx; jae 90f
    movzbq (%rbx),%rax; inc %rbx
    cmp $34,%rax; jne 62f
611: cmp -32(%rbp),%rbx; jae 90f
    movzbq (%rbx),%rax; inc %rbx
    cmp $92,%rax; jne 612f; inc %rbx; jmp 611b
612: cmp $34,%rax; jne 611b; jmp 61b
62: cmp $91,%rax; jne 63f; inc %r12; jmp 61b
63: cmp $93,%rax; jne 61b
    dec %r12; test %r12,%r12; jnz 61b; jmp 51b
70: cmp $61,%rax; jne 71f
    lea 1(%rbx),%rcx; cmp -32(%rbp),%rcx; jae 80f
    cmpb $61,1(%rbx); je 90f
    cmpb $62,1(%rbx); je 90f
    jmp 80f
71: cmp $43,%rax; je 72f; cmp $45,%rax; je 72f
    cmp $42,%rax; je 72f; cmp $47,%rax; je 72f
    cmp $37,%rax; jne 90f
72: lea 1(%rbx),%rcx; cmp -32(%rbp),%rcx; jae 90f
    cmpb $61,1(%rbx); jne 90f
80: mov $1,%rax; jmp 99f
90: xor %eax,%eax
99: pop %r13; pop %r12; pop %rbx; leave; ret
# cap_scan: rdi body start, rsi body end. Collect enclosing vars used
# in body with mut-use flags (capture modes decided later).
# Names declared inside (let/for) or closure params are not captures.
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
    # existing capture? update mutuse for this occurrence
    xor %r14,%r14
cap_exist:
    cmp cap_count(%rip),%r14; jae cap_new
    lea cap_lens(%rip),%rax; cmp %r13,(%rax,%r14,8); jne cap_exist_next
    lea cap_ptrs(%rip),%rax; mov (%rax,%r14,8),%rsi; xor %rcx,%rcx
cap_exist_cmp:
    cmp %r13,%rcx; jae cap_exist_hit
    mov (%r12,%rcx),%al; cmp %al,(%rsi,%rcx); jne cap_exist_next
    inc %rcx; jmp cap_exist_cmp
cap_exist_next:
    inc %r14; jmp cap_exist
cap_exist_hit:
    mov %r12,%rdi; mov %rbx,%rsi; mov -8(%rbp),%rdx; mov -16(%rbp),%rcx
    push %r14; call cap_mutuse; pop %r14
    lea cap_mut(%rip),%rcx; cmp %rax,(%rcx,%r14,8); jae cap_p2
    mov %rax,(%rcx,%r14,8); jmp cap_p2
cap_new:
    mov %r12,%rax; mov %r13,%rdx; call findvaridx
    cmp $0,%rax; jl cap_p2
    mov %rax,%r14; call varentry
    cmpq $32,cap_count(%rip); jae die_closure
    mov cap_count(%rip),%rcx
    lea cap_ptrs(%rip),%rdx; mov %r12,(%rdx,%rcx,8)
    lea cap_lens(%rip),%rdx; mov %r13,(%rdx,%rcx,8)
    lea cap_idxs(%rip),%rdx; mov %r14,(%rdx,%rcx,8)
    mov 24(%rax),%rdx; lea cap_types(%rip),%rsi; mov %rdx,(%rsi,%rcx,8)
    mov 40(%rax),%rdx; lea cap_auxes(%rip),%rsi; mov %rdx,(%rsi,%rcx,8)
    lea cap_modes(%rip),%rsi; movq $0,(%rsi,%rcx,8)
    lea cap_words(%rip),%rsi; movq $1,(%rsi,%rcx,8)
    lea cap_offs(%rip),%rsi; movq $0,(%rsi,%rcx,8)
    lea cap_tgts(%rip),%rsi; movq $-1,(%rsi,%rcx,8)
    push %rcx
    mov %r12,%rdi; mov %rbx,%rsi; mov -8(%rbp),%rdx; mov -16(%rbp),%rcx
    call cap_mutuse; pop %rcx
    lea cap_mut(%rip),%rsi; mov %rax,(%rsi,%rcx,8)
    incq cap_count(%rip); jmp cap_p2
cap_done:
    pop %r14; pop %r13; pop %r12; pop %rbx; leave; ret
# closure literal: |x: i64| -> i64 { body } / || -> i64 { body }
cap_words_of: # rdi kind rsi aux -> rax words
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    cmp $3,%rdi; jne 1f
    mov %rsi,%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi
    mov %rdi,%rax; mov %rsi,%rdi; call type_size; mov %rax,-24(%rbp)
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg
    imul -24(%rbp),%rax; cmp $1,%rax; jae 9f; mov $1,%rax; jmp 9f
1:  mov -8(%rbp),%rax; mov -16(%rbp),%rdi; call type_size
9:  leave; ret
# cap_determine: modes/words/offs/tgts from cap_* + cl_move.
# Modes: 0 copy, 1 own(move), 2 shared, 3 &mut, 4 ref copy/move.
cap_determine:
    push %rbp; mov %rsp,%rbp; sub $96,%rsp
    push %rbx; push %r12; push %r13
    movq $0,cap_envwords(%rip); xor %rbx,%rbx
cd_loop:
    cmp cap_count(%rip),%rbx; jae cd_conflicts
    lea cap_idxs(%rip),%rax; mov (%rax,%rbx,8),%rax; mov %rax,-8(%rbp)
    lea cap_types(%rip),%rax; mov (%rax,%rbx,8),%rax; mov %rax,-16(%rbp)
    lea cap_auxes(%rip),%rax; mov (%rax,%rbx,8),%rax; mov %rax,-24(%rbp)
    lea cap_mut(%rip),%rax; mov (%rax,%rbx,8),%rax; mov %rax,-32(%rbp)
    cmpq $3,-16(%rbp); jne cd_aux_done
    lea var_elem(%rip),%rcx; mov -8(%rbp),%rax; mov (%rcx,%rax,8),%rsi
    lea var_elem_aux(%rip),%rcx; mov (%rcx,%rax,8),%rdx
    mov -24(%rbp),%rcx; mov $3,%rdi; xor %r8,%r8
    push %rbx; call intern_type; pop %rbx
    mov %rax,-24(%rbp)
    lea cap_auxes(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
cd_aux_done:
    lea moved_flags(%rip),%rcx; mov -8(%rbp),%rax
    cmpq $0,(%rcx,%rax,8); jne die_move
    lea field_mask(%rip),%rcx; cmpq $0,(%rcx,%rax,8); jne die_move
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; xor %rdx,%rdx; xor %rcx,%rcx
    push %rbx; call gen_type; pop %rbx
    test %rax,%rax; jz die_closure
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; push %rbx; call cap_words_of; pop %rbx
    mov %rax,-40(%rbp)
    cmp $1,%rax; jb die_closure; cmp $256,%rax; ja die_closure
    lea cap_words(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea cap_offs(%rip),%rcx; mov cap_envwords(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    lea cap_tgts(%rip),%rcx; movq $-1,(%rcx,%rbx,8)
    movq $-1,-48(%rbp) # mode
    # shared ref / slice cat2
    mov -16(%rbp),%rax; call cap_is_shared_ref; test %rax,%rax; jnz cd_sharedref
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; call lang_cat
    cmp $2,%rax; je cd_sharedref
    jmp cd_not_sharedref
cd_sharedref:
    movq $4,-48(%rbp)
    lea var_target(%rip),%rcx; mov -8(%rbp),%rax; mov (%rcx,%rax,8),%rax
    cmp $0,%rax; jge 1f; mov -8(%rbp),%rax
1:  mov %rax,-56(%rbp)
    movq $1,bc_action(%rip)
    push %rbx; call nll_release; pop %rbx
    movq $0,bc_action(%rip)
    mov -56(%rbp),%rax; call varentry
    cmpq $0,56(%rax); jne die_borrow
    lea cap_tgts(%rip),%rcx; mov -56(%rbp),%rax; mov %rax,(%rcx,%rbx,8)
    jmp cd_store_mode
cd_not_sharedref:
    mov -16(%rbp),%rax; call cap_is_mut_ref; test %rax,%rax; jnz cd_mutref
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; call lang_cat
    cmp $3,%rax; je cd_mutref
    jmp cd_not_mutref
cd_mutref:
    movq $4,-48(%rbp)
    lea var_target(%rip),%rcx; mov -8(%rbp),%rax; mov (%rcx,%rax,8),%rax
    cmp $0,%rax; jge 1f; mov -8(%rbp),%rax
1:  neg %rax; sub $1002,%rax
    lea cap_tgts(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    jmp cd_store_mode
cd_not_mutref:
    mov -16(%rbp),%rax; call is_copy_type; test %rax,%rax; jz cd_composite
    cmpq $0,-32(%rbp); je cd_copy
    cmpq $0,cl_move(%rip); jne cd_own
    cmpq $8,-16(%rbp); je die_mut
    cmpq $36,-16(%rbp); je die_mut
    cmpq $37,-16(%rbp); je die_mut
    mov -8(%rbp),%rax; call varentry; cmpq $0,32(%rax); je die_mut
    movq $2,bc_action(%rip)
    mov -8(%rbp),%rax; push %rbx; call nll_release; pop %rbx
    movq $0,bc_action(%rip)
    mov -8(%rbp),%rax; call varentry
    cmpq $0,48(%rax); jne die_borrow; cmpq $0,56(%rax); jne die_borrow
    movq $3,-48(%rbp)
    mov -8(%rbp),%rax; neg %rax; sub $2,%rax
    lea cap_tgts(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea cap_words(%rip),%rcx; movq $1,(%rcx,%rbx,8)
    jmp cd_store_mode
cd_copy:
    movq $0,-48(%rbp); jmp cd_store_mode
cd_own:
    movq $1,-48(%rbp); jmp cd_own_check
cd_composite:
    movq $0,-64(%rbp)
    cmpq $6,-16(%rbp); je cd_comp_ok
    cmpq $7,-16(%rbp); je cd_comp_ok
    cmpq $9,-16(%rbp); je cd_comp_ok
    cmpq $10,-16(%rbp); je cd_comp_ok
    cmpq $3,-16(%rbp); je cd_comp_ok
    mov -16(%rbp),%rax; call cap_is_newfat; test %rax,%rax; jz die_closure
cd_comp_ok:
    cmpq $0,cl_move(%rip); je cd_comp_default
    movq $1,-48(%rbp); jmp cd_own_check
cd_comp_default:
    mov -16(%rbp),%rax; call cap_is_newfat; test %rax,%rax; jnz die_closure
    cmpq $0,-32(%rbp); je cd_shared
    mov -8(%rbp),%rax; call varentry; cmpq $0,32(%rax); je die_mut
    movq $2,bc_action(%rip)
    mov -8(%rbp),%rax; push %rbx; call nll_release; pop %rbx
    movq $0,bc_action(%rip)
    mov -8(%rbp),%rax; call varentry
    cmpq $0,48(%rax); jne die_borrow; cmpq $0,56(%rax); jne die_borrow
    movq $3,-48(%rbp)
    mov -8(%rbp),%rax; neg %rax; sub $2,%rax
    lea cap_tgts(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea cap_words(%rip),%rcx; movq $1,(%rcx,%rbx,8)
    jmp cd_store_mode
cd_shared:
    movq $1,bc_action(%rip)
    mov -8(%rbp),%rax; push %rbx; call nll_release; pop %rbx
    movq $0,bc_action(%rip)
    mov -8(%rbp),%rax; call varentry
    cmpq $0,56(%rax); jne die_borrow
    movq $2,-48(%rbp)
    lea cap_tgts(%rip),%rcx; mov -8(%rbp),%rax; mov %rax,(%rcx,%rbx,8)
    jmp cd_store_mode
cd_own_check:
    mov -8(%rbp),%rax; push %rbx; call nll_release; pop %rbx
    mov -8(%rbp),%rax; call varentry
    cmpq $0,48(%rax); jne die_borrow; cmpq $0,56(%rax); jne die_borrow
cd_store_mode:
    lea cap_modes(%rip),%rcx; mov -48(%rbp),%rax; mov %rax,(%rcx,%rbx,8)
    lea cap_words(%rip),%rcx; mov (%rcx,%rbx,8),%rax; add %rax,cap_envwords(%rip)
    inc %rbx; jmp cd_loop
cd_conflicts:
    xor %rbx,%rbx
cd_c1: cmp cap_count(%rip),%rbx; jae cd_count_tgts
    lea 1(%rbx),%r12
cd_c2: cmp cap_count(%rip),%r12; jae cd_cnext
    lea cap_tgts(%rip),%rcx; mov (%rcx,%rbx,8),%rax; mov %rax,-8(%rbp)
    mov (%rcx,%r12,8),%rax; mov %rax,-16(%rbp)
    cmpq $-1,-8(%rbp); je cd_c2next
    cmpq $-1,-16(%rbp); je cd_c2next
    mov -8(%rbp),%rax; call cap_tgt_idx; mov %rax,-24(%rbp)
    mov -16(%rbp),%rax; call cap_tgt_idx; cmp -24(%rbp),%rax; jne cd_c2next
    cmpq $-2,-8(%rbp); jle die_borrow
    cmpq $-2,-16(%rbp); jle die_borrow
cd_c2next: inc %r12; jmp cd_c2
cd_cnext: inc %rbx; jmp cd_c1
cd_count_tgts:
    xor %rbx,%rbx; xor %r12,%r12
1:  cmp cap_count(%rip),%rbx; jae 2f
    lea cap_tgts(%rip),%rcx; cmpq $-1,(%rcx,%rbx,8); je 11f; inc %r12
11: inc %rbx; jmp 1b
2:  cmp $4,%r12; ja die_closure
    pop %r13; pop %r12; pop %rbx; leave; ret
# cap_gen_prologue: rdi capture index; append let/nodrop/defer to genbuf
cap_gen_prologue:
    push %rbp; mov %rsp,%rbp; sub $96,%rsp
    push %rbx; push %r12; push %r13
    mov %rdi,%rbx
    lea cap_types(%rip),%rax; mov (%rax,%rbx,8),%rax; mov %rax,-8(%rbp)
    lea cap_auxes(%rip),%rax; mov (%rax,%rbx,8),%rax; mov %rax,-16(%rbp)
    lea cap_modes(%rip),%rax; mov (%rax,%rbx,8),%rax; mov %rax,-24(%rbp)
    lea cap_words(%rip),%rax; mov (%rax,%rbx,8),%rax; mov %rax,-32(%rbp)
    lea cap_offs(%rip),%rax; mov (%rax,%rbx,8),%rax; mov %rax,-40(%rbp)
    lea cap_mut(%rip),%rax; mov (%rax,%rbx,8),%rax; mov %rax,-48(%rbp)
    movq $0,-56(%rbp) # local mut
    cmpq $3,-24(%rbp); jne 1f; movq $1,-56(%rbp)
1:  cmpq $1,-24(%rbp); jne 2f
    cmpq $0,-48(%rbp); je 11f; movq $1,-56(%rbp)
11: lea cap_idxs(%rip),%rax; mov (%rax,%rbx,8),%rax; call varentry
    cmpq $0,32(%rax); je 2f; movq $1,-56(%rbp)
2:  lea g_let(%rip),%rdi; call gen_puts
    cmpq $0,-56(%rbp); je 21f
    lea g_ty_mut(%rip),%rdi; call gen_puts
21: lea cap_ptrs(%rip),%rax; mov (%rax,%rbx,8),%rdi
    lea cap_lens(%rip),%rax; mov (%rax,%rbx,8),%rsi; call gen_putn
    lea g_colon_sp(%rip),%rdi; call gen_puts
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov $1,%rdx; xor %rcx,%rcx
    push %rbx; call gen_type; pop %rbx
    lea g_ty_eq(%rip),%rdi; call gen_puts
    cmpq $3,-8(%rbp); je cgp_array
    cmpq $28,-8(%rbp); jne 3f
    lea g_ty_bits(%rip),%rdi; call gen_puts
3:  lea g_cap2_pre(%rip),%rdi; call gen_puts
    cmpq $3,-24(%rbp); jne 31f
    lea g_cap_ptr_pre(%rip),%rdi; call gen_puts
    mov -40(%rbp),%rdi; call gen_putnum
    lea g_cap_ptr_post(%rip),%rdi; call gen_puts
    jmp 32f
31: lea g_cap_env(%rip),%rdi; call gen_puts
    mov -40(%rbp),%rdi; call gen_putnum
    lea g_ty_comma_sp(%rip),%rdi; call gen_puts
32: mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; push %rbx; call cap_words_of; pop %rbx
    mov %rax,%rdi; call gen_putnum
    lea g_ty_comma_sp(%rip),%rdi; call gen_puts
    mov -8(%rbp),%rdi; call gen_putnum
    lea g_ty_comma_sp(%rip),%rdi; call gen_puts
    mov -16(%rbp),%rdi; call gen_putnum
    lea g_ty_rp(%rip),%rdi; call gen_puts
    cmpq $28,-8(%rbp); jne 33f
    lea g_ty_rp(%rip),%rdi; call gen_puts
33: lea g_ty_semi_nl(%rip),%rdi; call gen_puts
    jmp cgp_guard
cgp_array:
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-64(%rbp); mov %rdx,-72(%rbp)
    mov %rax,%rdi; mov %rdx,%rsi; push %rbx; call cap_words_of; pop %rbx
    mov %rax,-80(%rbp)
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg; mov %rax,-88(%rbp)
    lea g_ty_lb(%rip),%rdi; call gen_puts
    xor %r12,%r12
cgp_arr_loop:
    cmp -88(%rbp),%r12; jae cgp_arr_done
    test %r12,%r12; jz 1f
    lea g_comma_sp(%rip),%rdi; call gen_puts
1:  cmpq $28,-64(%rbp); jne 2f
    lea g_ty_bits(%rip),%rdi; call gen_puts
2:  cmpq $3,-24(%rbp); jne 3f
    lea g_cap_load2_pre(%rip),%rdi; call gen_puts
    mov -40(%rbp),%rdi; call gen_putnum
    lea g_ty_comma_sp(%rip),%rdi; call gen_puts
    mov %r12,%rax; imul -80(%rbp),%rax; mov %rax,%rdi; call gen_putnum
    lea g_ty_rp(%rip),%rdi; call gen_puts
    jmp 4f
3:  lea g_cap_envword_pre(%rip),%rdi; call gen_puts
    mov %r12,%rax; imul -80(%rbp),%rax; add -40(%rbp),%rax
    mov %rax,%rdi; call gen_putnum
    lea g_ty_rp(%rip),%rdi; call gen_puts
4:  cmpq $2,-64(%rbp); jne 5f
    lea g_ty_ne0(%rip),%rdi; call gen_puts
5:  cmpq $28,-64(%rbp); jne 6f
    lea g_ty_rp(%rip),%rdi; call gen_puts
6:  inc %r12; jmp cgp_arr_loop
cgp_arr_done:
    lea g_ty_rb_semi(%rip),%rdi; call gen_puts
cgp_guard:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; xor %rdx,%rdx
    push %rbx; call cap_droppable; pop %rbx
    mov %rax,-64(%rbp)
    test %rax,%rax; jz cgp_defer
    lea g_cap_nodrop_pre(%rip),%rdi; call gen_puts
    lea cap_ptrs(%rip),%rax; mov (%rax,%rbx,8),%rdi
    lea cap_lens(%rip),%rax; mov (%rax,%rbx,8),%rsi; call gen_putn
    lea g_ty_rp_semi(%rip),%rdi; call gen_puts
cgp_defer:
    cmpq $1,-24(%rbp); je cgp_own
    cmpq $3,-24(%rbp); je cgp_mut
    cmpq $2,-24(%rbp); jne cgp_done
    cmpq $0,-64(%rbp); je cgp_done
    lea g_cap_guard_pre(%rip),%rdi; call gen_puts
    lea cap_ptrs(%rip),%rax; mov (%rax,%rbx,8),%rdi
    lea cap_lens(%rip),%rax; mov (%rax,%rbx,8),%rsi; call gen_putn
    lea g_ty_rp_semi(%rip),%rdi; call gen_puts
    jmp cgp_done
cgp_own:
    mov -8(%rbp),%rax; call is_copy_type; test %rax,%rax; jz cgp_own_wb
    cmpq $0,-48(%rbp); je cgp_done
    lea g_cap_storeenv_pre(%rip),%rdi; call gen_puts
    mov -40(%rbp),%rdi; call gen_putnum
    lea g_ty_comma_sp(%rip),%rdi; call gen_puts
    jmp cgp_scalar_val
cgp_mut:
    mov -8(%rbp),%rax; call is_copy_type; test %rax,%rax; jz cgp_mut_wb
    lea g_cap_store2_pre(%rip),%rdi; call gen_puts
    mov -40(%rbp),%rdi; call gen_putnum
    lea g_ty_comma_sp(%rip),%rdi; call gen_puts
cgp_scalar_val:
    cmpq $28,-8(%rbp); jne 1f
    lea g_ty_f64bits(%rip),%rdi; call gen_puts
1:  cmpq $2,-8(%rbp); jne 11f
    lea g_ty_cast_i64(%rip),%rdi; call gen_puts
11: lea cap_ptrs(%rip),%rax; mov (%rax,%rbx,8),%rdi
    lea cap_lens(%rip),%rax; mov (%rax,%rbx,8),%rsi; call gen_putn
    cmpq $28,-8(%rbp); jne 2f
    lea g_ty_rp(%rip),%rdi; call gen_puts
2:  cmpq $2,-8(%rbp); jne 3f
    lea g_ty_rp(%rip),%rdi; call gen_puts
3:  lea g_ty_rp_semi(%rip),%rdi; call gen_puts
    jmp cgp_done
cgp_own_wb:
    lea g_cap_wb_pre(%rip),%rdi; call gen_puts
    lea g_cap_envplus(%rip),%rdi; call gen_puts
    mov -40(%rbp),%rax; imul $8,%rax; mov %rax,%rdi; call gen_putnum
    jmp cgp_wb_addr
cgp_mut_wb:
    lea g_cap_wb_pre(%rip),%rdi; call gen_puts
    lea g_cap_ptr_pre(%rip),%rdi; call gen_puts
    mov -40(%rbp),%rdi; call gen_putnum
    lea g_ty_rp(%rip),%rdi; call gen_puts
cgp_wb_addr:
    lea g_ty_comma_sp(%rip),%rdi; call gen_puts
    lea g_cap_addr_pre(%rip),%rdi; call gen_puts
    lea cap_ptrs(%rip),%rax; mov (%rax,%rbx,8),%rdi
    lea cap_lens(%rip),%rax; mov (%rax,%rbx,8),%rsi; call gen_putn
    lea g_ty_comma_sp(%rip),%rdi; call gen_puts
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; push %rbx; call cap_words_of; pop %rbx
    mov %rax,-72(%rbp); mov %rax,%rdi; call gen_putnum
    lea g_ty_comma_sp(%rip),%rdi; call gen_puts
    mov -64(%rbp),%rdi; call gen_putnum
    lea g_ty_rp_comma(%rip),%rdi; call gen_puts
    mov -72(%rbp),%rdi; call gen_putnum
    lea g_ty_rp_semi(%rip),%rdi; call gen_puts
cgp_done:
    pop %r13; pop %r12; pop %rbx; leave; ret
# cap_demote: rdi var idx; reg/xmm scalar -> stack slot (emit store)
cap_demote:
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx
    mov %rdi,%rbx; mov %rdi,%rax; call varentry; mov %rax,-8(%rbp)
    mov 16(%rax),%rax; mov %rax,-16(%rbp)
    cmp $5000,%rax; jb cdm_reg; cmp $5007,%rax; ja cdm_reg
    mov nextslot(%rip),%rcx; cmp $7,%rcx; jae 1f; mov $7,%rcx
1:  mov -8(%rbp),%rdx; mov %rcx,16(%rdx); mov %rcx,-24(%rbp)
    lea 1(%rcx),%rdx; mov %rdx,nextslot(%rip)
    cmp maxslot(%rip),%rcx; jbe 2f; mov %rcx,maxslot(%rip)
2:  lea s_movq(%rip),%rsi; call emits
    mov -16(%rbp),%rax; sub $4992,%rax; call emit_xmm_reg
    lea s_comma_minus(%rip),%rsi; call emits
    mov -24(%rbp),%rax; inc %rax; imul $8,%rax; call emitnum
    lea s_rbp_nl(%rip),%rsi; call emits
    movq $1,force_frame(%rip); jmp cdm_done
cdm_reg:
    cmp $1,%rax; jb cdm_done; cmp $6,%rax; ja cdm_done
    mov %rax,%rcx; mov borrowed_bitmap(%rip),%rdx
    bts %rcx,%rdx; mov %rdx,borrowed_bitmap(%rip)
    mov nextslot(%rip),%rcx; cmp $7,%rcx; jae 1f; mov $7,%rcx
1:  mov -8(%rbp),%rdx; mov %rcx,16(%rdx); mov %rcx,-24(%rbp)
    lea 1(%rcx),%rdx; mov %rdx,nextslot(%rip)
    cmp maxslot(%rip),%rcx; jbe 2f; mov %rcx,maxslot(%rip)
2:  lea s_mov(%rip),%rsi; call emits
    mov -16(%rbp),%rax; call emit_var_operand
    lea s_comma_minus(%rip),%rsi; call emits
    mov -24(%rbp),%rax; inc %rax; imul $8,%rax; call emitnum
    lea s_rbp_nl(%rip),%rsi; call emits
    movq $1,force_frame(%rip)
cdm_done:
    pop %rbx; leave; ret
# cap_emit_env: rdi gen id; emit alloc + stores + fat value
cap_emit_env:
    push %rbp; mov %rsp,%rbp; sub $96,%rsp
    push %rbx; push %r12; push %r13
    mov %rdi,-8(%rbp)
    cmpq $0,cap_envwords(%rip); je cee_nocap
    call emit_preserve29
    lea s_movimm(%rip),%rsi; call emits
    mov cap_envwords(%rip),%rax; imul $8,%rax
    cmp $8,%rax; jae 1f; mov $8,%rax
1:  call emitnum
    lea s_immend_rdi(%rip),%rsi; call emits
    lea s_call(%rip),%rsi; call emits
    lea l_pir_alloc(%rip),%rsi; call emits
    lea s_nl(%rip),%rsi; call emits
    lea s_mov_rax_rcx2(%rip),%rsi; call emits
    xor %rbx,%rbx
cee_loop:
    cmp cap_count(%rip),%rbx; jae cee_lea
    lea cap_idxs(%rip),%rax; mov (%rax,%rbx,8),%rax; mov %rax,-16(%rbp)
    lea cap_types(%rip),%rax; mov (%rax,%rbx,8),%rax; mov %rax,-24(%rbp)
    lea cap_auxes(%rip),%rax; mov (%rax,%rbx,8),%rax; mov %rax,-32(%rbp)
    lea cap_modes(%rip),%rax; mov (%rax,%rbx,8),%rax; mov %rax,-40(%rbp)
    lea cap_words(%rip),%rax; mov (%rax,%rbx,8),%rax; mov %rax,-48(%rbp)
    lea cap_offs(%rip),%rax; mov (%rax,%rbx,8),%rax; mov %rax,-56(%rbp)
    cmpq $3,-40(%rbp); je cee_mut
    cmpq $1,-48(%rbp); je cee_one
    # multiword from stack slots
    mov -16(%rbp),%rax; call varentry; mov 16(%rax),%rax; mov %rax,-64(%rbp)
    xor %r12,%r12
cee_words:
    cmp -48(%rbp),%r12; jae cee_next
    lea s_mov_minus(%rip),%rsi; call emits
    mov -64(%rbp),%rax; add -48(%rbp),%rax; dec %rax; sub %r12,%rax
    inc %rax; imul $8,%rax; call emitnum
    lea s_rbp_rax(%rip),%rsi; call emits
    lea s_mov_rax_off_rcx(%rip),%rsi; call emits
    mov -56(%rbp),%rax; add %r12,%rax; imul $8,%rax; call emitnum
    lea s_off_rcx_nl(%rip),%rsi; call emits
    inc %r12; jmp cee_words
cee_one:
    mov -16(%rbp),%rax; call varentry; mov 16(%rax),%rax
    push %rbx; call emit_var_load; pop %rbx
    lea s_mov_rax_off_rcx(%rip),%rsi; call emits
    mov -56(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_off_rcx_nl(%rip),%rsi; call emits
    jmp cee_next
cee_mut:
    mov -16(%rbp),%rdi; push %rbx; call cap_demote; pop %rbx
    mov -24(%rbp),%rdi; mov -32(%rbp),%rsi; push %rbx; call cap_words_of; pop %rbx
    mov %rax,-64(%rbp)
    mov -16(%rbp),%rax; call varentry; mov 16(%rax),%rax
    add -64(%rbp),%rax; dec %rax; push %rbx; call emit_lea_slot; pop %rbx
    lea s_mov_rax_off_rcx(%rip),%rsi; call emits
    mov -56(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_off_rcx_nl(%rip),%rsi; call emits
cee_next:
    inc %rbx; jmp cee_loop
cee_lea:
    lea s_lea_str(%rip),%rsi; call emits
    mov -8(%rbp),%rdi; call make_gen_name; call emitfnlabel
    lea s_rip_rax(%rip),%rsi; call emits
    lea s_mov_rcx_rdx(%rip),%rsi; call emits
    call emit_restore29
    jmp cee_done
cee_nocap:
    lea s_lea_str(%rip),%rsi; call emits
    mov -8(%rbp),%rdi; call make_gen_name; call emitfnlabel
    lea s_rip_rax(%rip),%rsi; call emits
    lea s_xor_edx(%rip),%rsi; call emits
cee_done:
    pop %r13; pop %r12; pop %rbx; leave; ret
# cap_finish: mark moved sources; expr state (type23, sig, targets)
cap_finish:
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    push %rbx; push %r12
    xor %rbx,%rbx
cf_loop:
    cmp cap_count(%rip),%rbx; jae cf_expr
    lea cap_modes(%rip),%rax; mov (%rax,%rbx,8),%rax; mov %rax,-8(%rbp)
    lea cap_types(%rip),%rax; mov (%rax,%rbx,8),%rax; mov %rax,-16(%rbp)
    lea cap_idxs(%rip),%rax; mov (%rax,%rbx,8),%rax; mov %rax,-24(%rbp)
    cmpq $1,-8(%rbp); jne cf_not_own
    mov -16(%rbp),%rax; call is_copy_type; test %rax,%rax; jnz cf_next
    lea moved_flags(%rip),%rcx; mov -24(%rbp),%rax; movq $1,(%rcx,%rax,8)
    mov -24(%rbp),%rdi; xor %rsi,%rsi; push %rbx; call drop_flag_emit; pop %rbx
    jmp cf_next
cf_not_own:
    cmpq $4,-8(%rbp); jne cf_next
    mov -16(%rbp),%rax; call cap_is_mut_ref; test %rax,%rax; jnz cf_mutref
    mov -16(%rbp),%rdi; lea cap_auxes(%rip),%rax; mov (%rax,%rbx,8),%rsi
    call lang_cat; cmp $3,%rax; jne cf_next
cf_mutref:
    lea moved_flags(%rip),%rcx; mov -24(%rbp),%rax; movq $1,(%rcx,%rax,8)
    mov -24(%rbp),%rdi; push %rbx; call clear_var_targets; pop %rbx
cf_next:
    inc %rbx; jmp cf_loop
cf_expr:
    mov cl_nparams(%rip),%rax; mov %rax,sig_in_n(%rip)
    xor %rbx,%rbx
1:  cmp $3,%rbx; jae 2f
    lea sig_in_kinds(%rip),%rcx; movq $0,(%rcx,%rbx,8)
    lea sig_in_auxes(%rip),%rcx; movq $0,(%rcx,%rbx,8)
    cmp cl_nparams(%rip),%rbx; jae 11f
    lea cl_param_types(%rip),%rax; mov (%rax,%rbx,8),%rdx
    lea sig_in_kinds(%rip),%rcx; mov %rdx,(%rcx,%rbx,8)
    lea cl_param_auxes(%rip),%rax; mov (%rax,%rbx,8),%rdx
    lea sig_in_auxes(%rip),%rcx; mov %rdx,(%rcx,%rbx,8)
11: inc %rbx; jmp 1b
2:  mov cl_ret(%rip),%rax; mov %rax,sig_in_ret(%rip)
    mov cl_ret_aux(%rip),%rax; mov %rax,sig_in_retaux(%rip)
    call sig_encode
    mov %rax,expr_aux(%rip); movq $23,expr_type(%rip)
    call clear_expr_targ
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    movq $0,expr_pending(%rip); movq $0,hint_kind(%rip)
    xor %rbx,%rbx; xor %r12,%r12
3:  cmp cap_count(%rip),%rbx; jae 4f
    lea cap_tgts(%rip),%rax; mov (%rax,%rbx,8),%rax
    cmp $-1,%rax; je 31f
    lea expr_targ(%rip),%rcx; mov %rax,(%rcx,%r12,8)
    test %r12,%r12; jnz 32f; mov %rax,expr_target(%rip)
32: inc %r12
31: inc %rbx; jmp 3b
4:  test %r12,%r12; jz 5f; movq $1,expr_pending(%rip)
5:  movq $-1,last_bare_idx(%rip)
    call clear_const
    pop %r12; pop %rbx; leave; ret
# ---- generated-only capture builtins __pirbaba_cap* ----
cap_name_eq: # rdi ptr rsi len rdx cstr -> rax 1/0
    xor %rcx,%rcx
1:  cmp %rsi,%rcx; jae 2f
    mov (%rdi,%rcx),%al; cmp %al,(%rdx,%rcx); jne 9f
    inc %rcx; jmp 1b
2:  cmpb $0,(%rdx,%rcx); jne 9f; mov $1,%rax; ret
9:  xor %eax,%eax; ret
cap_arg_lit: # -> rax nonnegative decimal literal
    call skip; mov pos(%rip),%rcx; xor %rax,%rax; xor %rdx,%rdx
1:  cmp endp(%rip),%rcx; jae 2f
    movzbq (%rcx),%rsi; cmp $48,%rsi; jb 2f; cmp $57,%rsi; ja 2f
    imul $10,%rax; lea -48(%rsi),%rsi; add %rsi,%rax
    inc %rcx; mov $1,%rdx; jmp 1b
2:  test %rdx,%rdx; jz die_closure
    mov %rcx,pos(%rip); ret
cap_arg_bare: # -> rax var idx
    call peekident; test %rdx,%rdx; jz die_closure
    push %rax; push %rdx; call findvaridx
    pop %rdx; pop %rcx
    cmp $0,%rax; jl die_closure
    add %rdx,pos(%rip); ret
cap_set_expr: # rdi kind rsi aux
    mov %rdi,expr_type(%rip); mov %rsi,expr_aux(%rip)
    movq $-1,expr_target(%rip); movq $0,expr_pending(%rip)
    movq $0,expr_origin(%rip); movq $-1,last_bare_idx(%rip)
    call clear_expr_targ; jmp clear_const
do_cap_builtin: # rax name ptr rdx len, not consumed
    push %rbp; mov %rsp,%rbp; sub $96,%rsp
    push %rbx; push %r12; push %r13
    mov %rax,-8(%rbp); mov %rdx,-16(%rbp)
    cmpq $0,gen_active(%rip); je die_closure
    lea cap_bn_tab(%rip),%rbx; xor %r12,%r12
dcb_find:
    cmp $10,%r12; jae die_closure
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi
    mov (%rbx,%r12,8),%rdx; push %rbx; push %r12; call cap_name_eq
    pop %r12; pop %rbx
    test %rax,%rax; jnz dcb_found
    inc %r12; jmp dcb_find
dcb_found:
    lea 1(%r12),%rax; mov %rax,-24(%rbp)
    mov -16(%rbp),%rax; add %rax,pos(%rip)
    mov $40,%rdi; call expectc
    cmpq $1,-24(%rbp); je dcb_cap2
    cmpq $2,-24(%rbp); je dcb_nodrop
    cmpq $3,-24(%rbp); je dcb_wb
    cmpq $4,-24(%rbp); je dcb_addr
    cmpq $5,-24(%rbp); je dcb_guard
    cmpq $6,-24(%rbp); je dcb_store2
    cmpq $7,-24(%rbp); je dcb_load2
    cmpq $8,-24(%rbp); je dcb_store_env
    cmpq $9,-24(%rbp); je dcb_ptr
    # 10 env: env, off -> env[off]
    call parse_expr; lea s_push(%rip),%rsi; call emits
    mov $44,%rdi; call expectc; call cap_arg_lit; mov %rax,-32(%rbp)
    mov $41,%rdi; call expectc
    lea s_pop_rcx(%rip),%rsi; call emits
    lea s_cap_mov_off_rcx_rax(%rip),%rsi; call emits
    mov -32(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_cap_off_rcx_rax_nl(%rip),%rsi; call emits
    mov $1,%rdi; xor %rsi,%rsi; call cap_set_expr; jmp dcb_done
dcb_ptr: # env, eoff -> env[eoff]
    call parse_expr; lea s_push(%rip),%rsi; call emits
    mov $44,%rdi; call expectc; call cap_arg_lit; mov %rax,-32(%rbp)
    mov $41,%rdi; call expectc
    lea s_pop_rcx(%rip),%rsi; call emits
    lea s_cap_mov_off_rcx_rax(%rip),%rsi; call emits
    mov -32(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_cap_off_rcx_rax_nl(%rip),%rsi; call emits
    mov $1,%rdi; xor %rsi,%rsi; call cap_set_expr; jmp dcb_done
dcb_load2: # env, eoff, idx -> env[eoff][idx]
    call parse_expr; lea s_push(%rip),%rsi; call emits
    mov $44,%rdi; call expectc; call cap_arg_lit; mov %rax,-32(%rbp)
    mov $44,%rdi; call expectc; call cap_arg_lit; mov %rax,-40(%rbp)
    mov $41,%rdi; call expectc
    lea s_pop_rcx(%rip),%rsi; call emits
    lea s_cap_mov_off_rcx_rax(%rip),%rsi; call emits
    mov -32(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_cap_off_rcx_rax_nl(%rip),%rsi; call emits
    lea s_cap_mov_off_rax_rax(%rip),%rsi; call emits
    mov -40(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_cap_off_rax_rax_nl(%rip),%rsi; call emits
    mov $1,%rdi; xor %rsi,%rsi; call cap_set_expr; jmp dcb_done
dcb_store2: # env, eoff, val -> *env[eoff] = val
    call parse_expr; lea s_push(%rip),%rsi; call emits
    mov $44,%rdi; call expectc; call cap_arg_lit; mov %rax,-32(%rbp)
    mov $44,%rdi; call expectc; call parse_expr
    mov $41,%rdi; call expectc
    lea s_cap_mov_rax_rdx(%rip),%rsi; call emits
    lea s_pop_rcx(%rip),%rsi; call emits
    lea s_cap_mov_off_rcx_rcx(%rip),%rsi; call emits
    mov -32(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_cap_off_rcx_rcx_nl(%rip),%rsi; call emits
    lea s_cap_mov_rdx_rcxmem(%rip),%rsi; call emits
    mov $1,%rdi; xor %rsi,%rsi; call cap_set_expr; jmp dcb_done
dcb_store_env: # env, eoff, val -> env[eoff] = val
    call parse_expr; lea s_push(%rip),%rsi; call emits
    mov $44,%rdi; call expectc; call cap_arg_lit; mov %rax,-32(%rbp)
    mov $44,%rdi; call expectc; call parse_expr
    mov $41,%rdi; call expectc
    lea s_cap_mov_rax_rdx(%rip),%rsi; call emits
    lea s_pop_rcx(%rip),%rsi; call emits
    lea s_cap_mov_rdx_off_rcx(%rip),%rsi; call emits
    mov -32(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_off_rcx_nl(%rip),%rsi; call emits
    mov $1,%rdi; xor %rsi,%rsi; call cap_set_expr; jmp dcb_done
dcb_wb: # dst, src, words -> copy words
    call parse_expr; lea s_push(%rip),%rsi; call emits
    mov $44,%rdi; call expectc; call parse_expr; lea s_push(%rip),%rsi; call emits
    mov $44,%rdi; call expectc; call cap_arg_lit; mov %rax,-32(%rbp)
    mov $41,%rdi; call expectc
    lea s_pop_rsi(%rip),%rsi; call emits
    lea s_pop_rdi(%rip),%rsi; call emits
    xor %rbx,%rbx
dcb_wb_loop:
    cmp -32(%rbp),%rbx; jae dcb_wb_done
    lea s_cap_mov_off_rsi_rax(%rip),%rsi; call emits
    mov %rbx,%rax; imul $8,%rax; call emitnum
    lea s_cap_off_rsi_rax_nl(%rip),%rsi; call emits
    lea s_cap_mov_rax_off_rdi(%rip),%rsi; call emits
    mov %rbx,%rax; imul $8,%rax; call emitnum
    lea s_cap_off_rdi_nl(%rip),%rsi; call emits
    inc %rbx; jmp dcb_wb_loop
dcb_wb_done:
    mov $1,%rdi; xor %rsi,%rsi; call cap_set_expr; jmp dcb_done
dcb_addr: # name, words, guard -> lea var words; die if moved+guard
    call cap_arg_bare; mov %rax,-32(%rbp)
    mov $44,%rdi; call expectc; call cap_arg_lit; mov %rax,-40(%rbp)
    mov $44,%rdi; call expectc; call cap_arg_lit; mov %rax,-48(%rbp)
    mov $41,%rdi; call expectc
    cmpq $0,-48(%rbp); je dcb_addr_emit
    lea moved_flags(%rip),%rcx; mov -32(%rbp),%rax
    cmpq $0,(%rcx,%rax,8); jne die_closure
dcb_addr_emit:
    mov -32(%rbp),%rax; call varentry; mov 16(%rax),%rax
    add -40(%rbp),%rax; dec %rax; call emit_lea_slot
    mov $1,%rdi; xor %rsi,%rsi; call cap_set_expr; jmp dcb_done
dcb_guard: # name -> die if moved
    call cap_arg_bare; mov %rax,-32(%rbp)
    mov $41,%rdi; call expectc
    lea moved_flags(%rip),%rcx; mov -32(%rbp),%rax
    cmpq $0,(%rcx,%rax,8); jne die_closure
    lea s_xor_eax(%rip),%rsi; call emits
    mov $1,%rdi; xor %rsi,%rsi; call cap_set_expr; jmp dcb_done
dcb_nodrop: # name -> neutralize drop entry
    call cap_arg_bare; mov %rax,-32(%rbp)
    mov $41,%rdi; call expectc
    xor %rbx,%rbx
dcb_nd_loop:
    cmp defer_count(%rip),%rbx; jae dcb_nd_done
    lea defer_kinds(%rip),%rcx; cmpq $1,(%rcx,%rbx,8); jne dcb_nd_next
    lea defer_vars(%rip),%rcx; mov -32(%rbp),%rax
    cmp %rax,(%rcx,%rbx,8); jne dcb_nd_next
    lea defer_kinds(%rip),%rcx; movq $2,(%rcx,%rbx,8)
    cmpq $0,panic_used(%rip); je dcb_nd_next
    lea defer_node_slots(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    test %rax,%rax; jz dcb_nd_next; mov %rax,-40(%rbp)
    lea s_cap_mov_minus(%rip),%rsi; call emits
    mov -40(%rbp),%rax; inc %rax; imul $8,%rax; call emitnum
    lea s_pn_call_remove(%rip),%rsi; call emits
dcb_nd_next:
    inc %rbx; jmp dcb_nd_loop
dcb_nd_done:
    mov -32(%rbp),%rdi; xor %rsi,%rsi; call drop_flag_emit
    lea s_xor_eax(%rip),%rsi; call emits
    mov $1,%rdi; xor %rsi,%rsi; call cap_set_expr; jmp dcb_done
dcb_cap2: # base, off, words, kind, aux
    call parse_expr; lea s_push(%rip),%rsi; call emits
    mov $44,%rdi; call expectc; call cap_arg_lit; mov %rax,-32(%rbp)
    mov $44,%rdi; call expectc; call cap_arg_lit; mov %rax,-40(%rbp)
    mov $44,%rdi; call expectc; call cap_arg_lit; mov %rax,-48(%rbp)
    mov $44,%rdi; call expectc; call cap_arg_lit; mov %rax,-56(%rbp)
    mov $41,%rdi; call expectc
    lea s_pop_rcx(%rip),%rsi; call emits
    mov -48(%rbp),%rax
    cmp $8,%rax; je dcb_fat
    cmp $21,%rax; je dcb_fat; cmp $22,%rax; je dcb_fat
    cmp $23,%rax; je dcb_fat; cmp $24,%rax; je dcb_fat
    cmp $25,%rax; je dcb_fat
    cmp $7,%rax; je dcb_tagged
    cmp $9,%rax; je dcb_tagged; cmp $10,%rax; je dcb_tagged
    cmp $6,%rax; je dcb_struct
    # scalar load
    lea s_cap_mov_off_rcx_rax(%rip),%rsi; call emits
    mov -32(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_cap_off_rcx_rax_nl(%rip),%rsi; call emits
    cmpq $2,-48(%rbp); jne dcb_scalar_trunc
    lea s_cap_bool_norm(%rip),%rsi; call emits
    jmp dcb_cap2_done
dcb_scalar_trunc:
    cmpq $38,-48(%rbp); jb dcb_cap2_done
    cmpq $48,-48(%rbp); ja dcb_cap2_done
    mov -48(%rbp),%rdi; call lang_emit_trunc
    jmp dcb_cap2_done
dcb_fat:
    lea s_cap_mov_off_rcx_rax(%rip),%rsi; call emits
    mov -32(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_cap_off_rcx_rax_nl(%rip),%rsi; call emits
    lea s_cap_mov_off_rcx_rdx(%rip),%rsi; call emits
    mov -32(%rbp),%rax; inc %rax; imul $8,%rax; call emitnum
    lea s_cap_off_rcx_rdx_nl(%rip),%rsi; call emits
    jmp dcb_cap2_done
dcb_tagged: # asm memory: payload words first, tag last word
    lea s_cap_mov_off_rcx_rdx(%rip),%rsi; call emits
    mov -32(%rbp),%rax; add -40(%rbp),%rax; dec %rax; imul $8,%rax; call emitnum
    lea s_cap_off_rcx_rdx_nl(%rip),%rsi; call emits
    cmpq $2,-40(%rbp); je dcb_tag2
    ja dcb_tag3
    lea s_xor_eax(%rip),%rsi; call emits; jmp dcb_cap2_done
dcb_tag2:
    lea s_cap_mov_off_rcx_rax(%rip),%rsi; call emits
    mov -32(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_cap_off_rcx_rax_nl(%rip),%rsi; call emits
    jmp dcb_cap2_done
dcb_tag3:
    cmpq $0,-32(%rbp); je dcb_struct0
    lea s_cap_lea_off_rcx_rax(%rip),%rsi; call emits
    mov -32(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_cap_off_rcx_rax_nl(%rip),%rsi; call emits
    jmp dcb_cap2_done
dcb_struct:
    cmpq $0,-32(%rbp); je dcb_struct0
    lea s_cap_lea_off_rcx_rax(%rip),%rsi; call emits
    mov -32(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_cap_off_rcx_rax_nl(%rip),%rsi; call emits
    jmp dcb_cap2_done
dcb_struct0:
    lea s_cap_mov_rcx_rax(%rip),%rsi; call emits
dcb_cap2_done:
    mov -48(%rbp),%rdi; mov -56(%rbp),%rsi
    cmpq $28,-48(%rbp); jne 1f; mov $1,%rdi
1:  call cap_set_expr
dcb_done:
    pop %r13; pop %r12; pop %rbx; leave; ret
cap_return_check: # fn ret kind23: targets must be ref-param pointees
    cmpq $23,fn_ret_type(%rip); jne 9f
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx; push %r12
    xor %rbx,%rbx
1:  cmp $4,%rbx; jae 8f
    cmpq $0,bare_src(%rip); jl 2f
    lea var_target(%rip),%rcx; mov %rbx,%rdx; shl $11,%rdx; add %rdx,%rcx
    mov bare_src(%rip),%rax; mov (%rcx,%rax,8),%rax; jmp 3f
2:  lea expr_targ(%rip),%rcx; mov (%rcx,%rbx,8),%rax
3:  cmp $-1,%rax; je 7f
    push %rbx; call cap_tgt_idx; pop %rbx; mov %rax,%r12
    cmp cur_param_count(%rip),%r12; jae die_borrow
    mov %r12,%rax; call varentry
    mov 40(%rax),%rsi; mov 24(%rax),%rdi
    push %rdi; push %rsi; mov %rdi,%rax; call is_ref_type
    pop %rsi; pop %rdi; test %rax,%rax; jnz 7f
    call lang_holder; test %rax,%rax; jz die_borrow
7:  inc %rbx; jmp 1b
8:  pop %r12; pop %rbx; leave
9:  ret
do_move_closure: # name on stack; move/sorano/সরানো |...| -> T { }
    pop %rdx; pop %rax; add %rdx,pos(%rip)
    movq $1,cl_move(%rip); jmp do_closure_literal
do_closure_literal:
    push %rbp; mov %rsp,%rbp; sub $96,%rsp
    push %rbx; push %r12; push %r13
    movq $1,loop_dirty(%rip); movq $0,cl_nparams(%rip)
    mov $124,%rdi; call expectc
    mov $124,%rdi; call acceptc; test %rax,%rax; jnz cl_ret_parse
cl_param:
    cmpq $3,cl_nparams(%rip); jae die_type
    call peekident; test %rdx,%rdx; jz die
    push %rax; push %rdx; call kwid; call kw_name_ok; test %rax,%rax; jnz die
    pop %rdx; pop %rax
    mov cl_nparams(%rip),%rcx
    lea cl_param_ptrs(%rip),%rsi; mov %rax,(%rsi,%rcx,8)
    lea cl_param_lens(%rip),%rsi; mov %rdx,(%rsi,%rcx,8)
    add %rdx,pos(%rip)
    mov $58,%rdi; call expectc; call parse_type
    push %rax; call sig_param_check; pop %rax
    mov cl_nparams(%rip),%rcx
    lea cl_param_types(%rip),%rsi; mov %rax,(%rsi,%rcx,8)
    lea cl_param_auxes(%rip),%rsi; mov parsed_aux(%rip),%rax; mov %rax,(%rsi,%rcx,8)
    lea cl_param_types(%rip),%rax; mov (%rax,%rcx,8),%rdi
    lea cl_param_auxes(%rip),%rax; mov (%rax,%rcx,8),%rsi
    xor %rdx,%rdx; xor %rcx,%rcx; call gen_type
    test %rax,%rax; jz die_closure
    incq cl_nparams(%rip)
    mov $44,%rdi; call acceptc; test %rax,%rax; jz cl_params_done
    call peekc; cmp $124,%rax; jne cl_param
    incq pos(%rip); jmp cl_ret_parse
cl_params_done:
    mov $124,%rdi; call expectc
cl_ret_parse:
    mov $45,%rdi; call expectc; mov $62,%rdi; call expectc
    call parse_type; mov %rax,cl_ret(%rip)
    mov parsed_aux(%rip),%rax; mov %rax,cl_ret_aux(%rip)
    mov cl_ret(%rip),%rax; mov cl_ret_aux(%rip),%rdi; call sig_ret_check
    mov cl_ret(%rip),%rdi; mov cl_ret_aux(%rip),%rsi
    xor %rdx,%rdx; xor %rcx,%rcx; call gen_type
    test %rax,%rax; jz die_closure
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
    call cap_determine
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
    lea cl_param_types(%rip),%rax; mov (%rax,%rbx,8),%rdi
    lea cl_param_auxes(%rip),%rax; mov (%rax,%rbx,8),%rsi
    mov $1,%rdx; xor %rcx,%rcx; push %rbx; call gen_type; pop %rbx
    inc %rbx; jmp cl_gen_param
cl_gen_ret:
    lea g_arrow(%rip),%rdi; call gen_puts
    mov cl_ret(%rip),%rdi; mov cl_ret_aux(%rip),%rsi
    mov $1,%rdx; xor %rcx,%rcx; call gen_type
    lea g_open(%rip),%rdi; call gen_puts
    xor %rbx,%rbx
cl_gen_cap:
    cmp cap_count(%rip),%rbx; jae cl_gen_body
    mov %rbx,%rdi; push %rbx; call cap_gen_prologue; pop %rbx
    inc %rbx; jmp cl_gen_cap
cl_gen_body:
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; sub %rdi,%rsi; call gen_putn
    lea g_close(%rip),%rdi; call gen_puts
    mov -32(%rbp),%rdi; call cap_emit_env
    call cap_finish
    pop %r13; pop %r12; pop %rbx; leave; ret
# shared arg loop tail for closure/postfix/async calls is open-coded
# in each (scalar args pushed, then popped into arg regs).
do_closure_call: # name on stack, '(' consumed; var holds fn value
    call fdest_push_clear
    push %rbp; mov %rsp,%rbp; sub $128,%rsp; push %rbx
    movq $1,loop_dirty(%rip)
    mov 16(%rbp),%rax; mov 8(%rbp),%rdx; call findvaridx
    cmp $0,%rax; jl die_unknown
    mov %rax,-8(%rbp); call check_not_moved
    call varentry; cmpq $23,24(%rax); jne die_type
    mov 40(%rax),%rax; mov %rax,-16(%rbp)
    mov %rax,%rdi; call sig_n; mov %rax,-24(%rbp)
    mov -16(%rbp),%rdi; call sig_ret; mov %rax,-32(%rbp)
    mov -16(%rbp),%rdi; call sig_retaux; mov %rax,-64(%rbp)
    mov borrow_mode(%rip),%rax; mov %rax,-48(%rbp); movq $1,borrow_mode(%rip)
    mov -8(%rbp),%rax; call varentry; mov 16(%rax),%rax; mov %rax,-40(%rbp)
    call emit_preserve29
    # CL13: env is word0, then arg words (fat params push both)
    lea s_mov(%rip),%rsi; call emits
    mov -40(%rbp),%rax; call emit_slot_stack
    lea s_comma_rax(%rip),%rsi; call emits
    lea s_push(%rip),%rsi; call emits
    movq $1,-72(%rbp)
    xor %rbx,%rbx
cc_arg:
    mov $41,%rdi; call acceptc; test %rax,%rax; jnz cc_args_done
    cmp -24(%rbp),%rbx; jae die_type
    mov -16(%rbp),%rdi; mov %rbx,%rsi; call sig_param
    mov %rax,hint_kind(%rip); mov %rax,-56(%rbp)
    mov -16(%rbp),%rdi; mov %rbx,%rsi; push %rbx; call sig_paux; pop %rbx; mov %rax,hint_aux(%rip)
    push %rbx; call parse_expr; pop %rbx
    mov -16(%rbp),%rdi; mov %rbx,%rsi; push %rbx; call sig_paux; pop %rbx; mov %rax,%rsi; mov -56(%rbp),%rdi; push %rbx; call check_expr_typed; pop %rbx
    lea s_push(%rip),%rsi; call emits; incq -72(%rbp)
    cmpq $8,-56(%rbp); je cc_fat
    cmpq $21,-56(%rbp); je cc_fat; cmpq $22,-56(%rbp); je cc_fat
    cmpq $23,-56(%rbp); je cc_fat; cmpq $24,-56(%rbp); je cc_fat
    cmpq $25,-56(%rbp); jne cc_next
cc_fat: lea s_push_rdx(%rip),%rsi; call emits; incq -72(%rbp)
cc_next: inc %rbx; mov $44,%rdi; call acceptc; jmp cc_arg
cc_args_done:
    cmp -24(%rbp),%rbx; jne die_type
    mov -72(%rbp),%rdi; mov $1,%rsi; call emit_call_setup; mov %rax,-80(%rbp)
    lea s_mov(%rip),%rsi; call emits
    mov -40(%rbp),%rax; inc %rax; call emit_slot_stack
    lea s_comma_rax(%rip),%rsi; call emits
    cmpq $0,-80(%rbp); jne cc_call; call emit_xmm_spill
cc_call:
    lea s_call_rax(%rip),%rsi; call emits
    cmpq $0,-80(%rbp); jne cc_td; call emit_xmm_restore; jmp cc_done
cc_td: mov -80(%rbp),%rdi; mov $1,%rsi; call emit_call_teardown
cc_done:
    call emit_restore29
    mov -48(%rbp),%rax; mov %rax,borrow_mode(%rip)
    mov -32(%rbp),%rax; mov %rax,expr_type(%rip); mov -64(%rbp),%rax; mov %rax,expr_aux(%rip)
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    movq $0,expr_pending(%rip); movq $-1,last_bare_idx(%rip)
    call chk_invalidate; call clear_const
    pop %rbx; leave; call fdest_pop_restore; add $16,%rsp; ret
do_postfix_call: # fn value in %rax/%rdx, aux expr_aux, '(' consumed
    call fdest_push_clear
    push %rbp; mov %rsp,%rbp; sub $128,%rsp; push %rbx
    movq $1,loop_dirty(%rip)
    mov expr_aux(%rip),%rax; mov %rax,-8(%rbp)
    mov %rax,%rdi; call sig_n; mov %rax,-16(%rbp)
    mov -8(%rbp),%rdi; call sig_ret; mov %rax,-24(%rbp)
    mov -8(%rbp),%rdi; call sig_retaux; mov %rax,-64(%rbp)
    mov borrow_mode(%rip),%rax; mov %rax,-32(%rbp); movq $1,borrow_mode(%rip)
    # CL13: park code in temp slot, env pushed as word0
    mov $1,%rdi; call alloc_temp; mov %rax,-40(%rbp)
    lea s_movstore2(%rip),%rsi; call emits
    mov -40(%rbp),%rax; call emit_slot_stack
    lea s_nl(%rip),%rsi; call emits
    call emit_preserve29
    lea s_push_rdx(%rip),%rsi; call emits
    movq $1,-72(%rbp)
    xor %rbx,%rbx
pc_arg:
    mov $41,%rdi; call acceptc; test %rax,%rax; jnz pc_args_done
    cmp -16(%rbp),%rbx; jae die_type
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call sig_param
    mov %rax,hint_kind(%rip); mov %rax,-56(%rbp)
    mov -8(%rbp),%rdi; mov %rbx,%rsi; push %rbx; call sig_paux; pop %rbx; mov %rax,hint_aux(%rip)
    push %rbx; call parse_expr; pop %rbx
    mov -8(%rbp),%rdi; mov %rbx,%rsi; push %rbx; call sig_paux; pop %rbx; mov %rax,%rsi; mov -56(%rbp),%rdi; push %rbx; call check_expr_typed; pop %rbx
    lea s_push(%rip),%rsi; call emits; incq -72(%rbp)
    cmpq $8,-56(%rbp); je pc_fat
    cmpq $21,-56(%rbp); je pc_fat; cmpq $22,-56(%rbp); je pc_fat
    cmpq $23,-56(%rbp); je pc_fat; cmpq $24,-56(%rbp); je pc_fat
    cmpq $25,-56(%rbp); jne pc_next
pc_fat: lea s_push_rdx(%rip),%rsi; call emits; incq -72(%rbp)
pc_next: inc %rbx; mov $44,%rdi; call acceptc; jmp pc_arg
pc_args_done:
    cmp -16(%rbp),%rbx; jne die_type
    mov -72(%rbp),%rdi; mov $1,%rsi; call emit_call_setup; mov %rax,-80(%rbp)
    lea s_mov(%rip),%rsi; call emits
    mov -40(%rbp),%rax; call emit_slot_stack
    lea s_comma_rax(%rip),%rsi; call emits
    cmpq $0,-80(%rbp); jne pc_call; call emit_xmm_spill
pc_call:
    lea s_call_rax(%rip),%rsi; call emits
    cmpq $0,-80(%rbp); jne pc_td; call emit_xmm_restore; jmp pc_done
pc_td: mov -80(%rbp),%rdi; mov $1,%rsi; call emit_call_teardown
pc_done:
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
do_async_cancel_builtin: # rax kwid 102 cancel_task / 103 select2 / 106 select3 / 107 select4
    # cancel_task(task) -> i64: 1 newly cancelled, 0 already done/
    # cancelled. Does NOT consume the Task: block_on/await after
    # cancel yields the -1 sentinel; deep: awaited spawned
    # child / select arms cancelled too. selectN(a,...) ->
    # Future<T>: arms Future<T>|Task<T> consumed, first Ready in
    # poll order wins, losers deep-cancelled.
    push %rax; call fdest_push_clear; pop %rax
    push %rbp; mov %rsp,%rbp; sub $96,%rsp; push %rbx
    mov %rax,-8(%rbp); movq $1,loop_dirty(%rip)
    mov 8(%rbp),%rax; add %rax,pos(%rip)
    mov $40,%rdi; call expectc
    cmpq $102,-8(%rbp); jne bi_cancel_select
    movq $0,hint_kind(%rip)
    call parse_expr
    cmpq $25,expr_type(%rip); jne die_type
    mov $41,%rdi; call expectc
    call emit_preserve29
    lea s_a_cancel_args(%rip),%rsi; call emits
    call emit_xmm_spill
    lea s_call(%rip),%rsi; call emits
    lea l_pir_cancel(%rip),%rsi; call emits
    lea s_nl(%rip),%rsi; call emits
    call emit_xmm_restore
    call emit_restore29
    movq $1,expr_type(%rip); movq $0,expr_aux(%rip); jmp bi_cancel_fin
bi_cancel_select:
    movq $2,-40(%rbp)
    cmpq $106,-8(%rbp); jne bi_cancel_n1
    movq $3,-40(%rbp); jmp bi_cancel_n2
bi_cancel_n1:
    cmpq $107,-8(%rbp); jne bi_cancel_n2
    movq $4,-40(%rbp)
bi_cancel_n2:
    call emit_preserve29
    movq $0,-48(%rbp)
bi_cancel_arm:
    mov -48(%rbp),%rax; cmp -40(%rbp),%rax; jae bi_cancel_state
    cmpq $0,-48(%rbp); je bi_cancel_nocomma
    mov $44,%rdi; call expectc
bi_cancel_nocomma:
    mov -48(%rbp),%rax; inc %rax; cmp -40(%rbp),%rax; jae bi_cancel_last
    mov $44,%rdi; jmp bi_cancel_bare
bi_cancel_last:
    mov $41,%rdi
bi_cancel_bare:
    call bare_var_ahead; cmp $0,%rax; jge bi_cancel_bareok
    call paren_bare_ahead
bi_cancel_bareok:
    mov %rax,-16(%rbp)
    movq $0,hint_kind(%rip)
    call parse_expr
    cmpq $24,expr_type(%rip); je bi_cancel_armok
    cmpq $25,expr_type(%rip); jne die_type
bi_cancel_armok:
    cmpq $0,-48(%rbp); jne bi_cancel_auxcmp
    mov expr_aux(%rip),%rax; mov %rax,-24(%rbp); jmp bi_cancel_move
bi_cancel_auxcmp:
    mov expr_aux(%rip),%rax; cmp -24(%rbp),%rax; jne die_type
bi_cancel_move:
    mov -16(%rbp),%rdi; call move_or_copy
    lea s_a_push_pair(%rip),%rsi; call emits
    incq -48(%rbp); jmp bi_cancel_arm
bi_cancel_state:
    mov $41,%rdi; call expectc
    lea s_a_mov_dollar(%rip),%rsi; call emits
    mov -40(%rbp),%rax; imul $16,%rax; add $24,%rax; call emitnum
    lea s_a_sel_alloc2(%rip),%rsi; call emits
    mov -40(%rbp),%rax; mov %rax,-56(%rbp)
bi_cancel_pop:
    cmpq $0,-56(%rbp); je bi_cancel_tail
    decq -56(%rbp)
    lea s_a_pop_rcx_mov(%rip),%rsi; call emits
    mov -56(%rbp),%rax; imul $16,%rax; add $32,%rax; call emitnum
    lea s_a_off_rax_nl(%rip),%rsi; call emits
    lea s_a_pop_rcx_mov(%rip),%rsi; call emits
    mov -56(%rbp),%rax; imul $16,%rax; add $24,%rax; call emitnum
    lea s_a_off_rax_nl(%rip),%rsi; call emits
    jmp bi_cancel_pop
bi_cancel_tail:
    lea s_movq_dollar(%rip),%rsi; call emits
    mov -40(%rbp),%rax; call emitnum
    lea s_a_sel_tail(%rip),%rsi; call emits
    lea s_lea_str(%rip),%rsi; call emits
    lea l_pir_select(%rip),%rsi; call emits
    lea s_rip_rax(%rip),%rsi; call emits
    call emit_restore29
    movq $24,expr_type(%rip)
    mov -24(%rbp),%rax; mov %rax,expr_aux(%rip)
bi_cancel_fin:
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
    mov 80(%rax),%rdi; mov 16(%rax),%rax; call sig_ret_check
    xor %rbx,%rbx
1:  mov -24(%rbp),%rax; cmp 24(%rax),%rbx; jae 2f
    mov 32(%rax,%rbx,8),%rax; push %rbx; call sig_kind_ok; pop %rbx
    test %rax,%rax; jz die_type
    inc %rbx; jmp 1b
2:  # CL13: trampoline shifts argument WORDS (fat &str = 2)
    movq $0,-32(%rbp); xor %rbx,%rbx
21: mov -24(%rbp),%rax; cmp 24(%rax),%rbx; jae 22f
    incq -32(%rbp); cmpq $8,32(%rax,%rbx,8); jne 23f; incq -32(%rbp)
23: inc %rbx; jmp 21b
22: lea s_lea_str(%rip),%rsi; call emits
    lea l_pir_tramp(%rip),%rsi; call emits
    mov -32(%rbp),%rax; call emitnum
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

