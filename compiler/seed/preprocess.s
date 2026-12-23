# Pirbaba seed compiler module: preprocess (included by compiler/seed/main.s, in order).
# ---- slice A preprocessor (stage0 mirror of stage1 pp) ----
# Macros, attributes/derive, cfg, pub/priv items, use-rename, const
# fn/items: textual desugar over module-spliced source, segment by
# segment (origin file ids preserved), tables persist across segments.
# Table region pp_region offsets match stage1: arena 8192 (1MiB),
# macro 1056768 (256x64B), arm 1073152 (1024x96B), const 3801088
# (4096x48B, LC14 tail relocation; old 1171456 slot is a hole),
# cfn 1196032 (256x192B), rename 1245184 (512x48B),
# struct 1269760 (512x32B), env 1286144 (512x32B), fields 1302528
# (64x48B), temp 1310720 (32x64KiB), newseg 3407872.
pp_die: # rdi kind 15 macro 16 attr/cfg 17 const 18 vis/use 19 derive
# 20 output too large (sized) 22 static 23 alias 24 arena (sized)
# 25 table limit exceeded (CL52: was all folded into 20)
    cmp $15,%rdi; je pp_die15
    cmp $16,%rdi; je pp_die16
    cmp $17,%rdi; je pp_die17
    cmp $18,%rdi; je pp_die18
    cmp $19,%rdi; je pp_die19
    cmp $22,%rdi; je pp_die22
    cmp $23,%rdi; je pp_die23
    cmp $24,%rdi; je pp_die24
    cmp $25,%rdi; je pp_die25
    # kind 20: compose size+limit (msg_sized, modules.s)
    movq $0,mod_err_pathlen(%rip)
    mov pp_outlen(%rip),%rax; mov %rax,mod_err_size(%rip)
    movq $16000000,mod_err_limit(%rip)
    lea cl52_msg_en(%rip),%rdi; lea m_pp_big_en1(%rip),%rsi
    lea m_space(%rip),%rdx; lea m_big_en3(%rip),%rcx
    lea m_big_en4(%rip),%r8; call msg_sized
    lea cl52_msg_bn(%rip),%rdi; lea m_pp_big_bn1(%rip),%rsi
    lea m_space(%rip),%rdx; lea m_big_bn3(%rip),%rcx
    lea m_big_bn4(%rip),%r8; call msg_sized
    lea cl52_msg_bl(%rip),%rdi; lea m_pp_big_bl1(%rip),%rsi
    lea m_space(%rip),%rdx; lea m_big_bl3(%rip),%rcx
    lea m_big_bl4(%rip),%r8; call msg_sized
    jmp pp_die_sized_go
pp_die24:
    movq $0,mod_err_pathlen(%rip)
    mov pp_arena_len(%rip),%rax; mov %rax,mod_err_size(%rip)
    movq $1048576,mod_err_limit(%rip)
    lea cl52_msg_en(%rip),%rdi; lea m_pp_arena_en1(%rip),%rsi
    lea m_space(%rip),%rdx; lea m_big_en3(%rip),%rcx
    lea m_big_en4(%rip),%r8; call msg_sized
    lea cl52_msg_bn(%rip),%rdi; lea m_pp_arena_bn1(%rip),%rsi
    lea m_space(%rip),%rdx; lea m_big_bn3(%rip),%rcx
    lea m_big_bn4(%rip),%r8; call msg_sized
    lea cl52_msg_bl(%rip),%rdi; lea m_pp_arena_bl1(%rip),%rsi
    lea m_space(%rip),%rdx; lea m_big_bl3(%rip),%rcx
    lea m_big_bl4(%rip),%r8; call msg_sized
pp_die_sized_go:
    lea cl52_msg_en(%rip),%rax; mov %rax,err_en(%rip)
    lea cl52_msg_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea cl52_msg_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp pp_die_go
pp_die25:
    lea m_pp_lim_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_pp_lim_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_pp_lim_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp pp_die_go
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
    lea m_pp_der_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp pp_die_go
pp_die22:
    lea m_pp_static_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_pp_static_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_pp_static_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp pp_die_go
pp_die23:
    lea m_pp_alias_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_pp_alias_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_pp_alias_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp pp_die_go
pp_die_go:
    mov pp_buf(%rip),%rax; add pp_seg_base(%rip),%rax; mov %rax,srcbase(%rip)
    mov pp_buf(%rip),%rax; add pp_i(%rip),%rax; mov %rax,pos(%rip); jmp diag
# LC14: pp_die_cap rdi what rsi count rdx limit; builds the three
# named-cap messages (mirror stage1 pp_die kind 24), never returns.
pp_die_cap:
    mov %rdi,pp_cap_what(%rip); mov %rsi,pp_cap_count(%rip)
    mov %rdx,pp_cap_limit(%rip)
    lea pp_cap_en(%rip),%rdi; lea pp_cap_pre_en(%rip),%rsi
    lea pp_cap_names_en(%rip),%rdx; lea pp_cap_suf_en(%rip),%rcx
    call pp_cap_build
    lea pp_cap_bn(%rip),%rdi; lea pp_cap_pre_bn(%rip),%rsi
    lea pp_cap_names_bn(%rip),%rdx; lea pp_cap_suf_bn(%rip),%rcx
    call pp_cap_build
    lea pp_cap_bl(%rip),%rdi; lea pp_cap_pre_bl(%rip),%rsi
    lea pp_cap_names_bl(%rip),%rdx; lea pp_cap_suf_bl(%rip),%rcx
    call pp_cap_build
    lea pp_cap_en(%rip),%rax; mov %rax,err_en(%rip)
    lea pp_cap_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea pp_cap_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp pp_die_go
pp_cap_build: # rdi buf rsi pre rdx names rcx suf
    push %rbx; push %r12; push %r13
    mov %rdi,%rbx; mov %rdx,%r12; mov %rcx,%r13
    call pp_cap_append
    mov pp_cap_what(%rip),%rax; dec %rax
    mov (%r12,%rax,8),%rsi; call pp_cap_append
    lea pp_cap_sp(%rip),%rsi; call pp_cap_append
    mov pp_cap_count(%rip),%rsi; call pp_cap_num
    lea pp_cap_gt(%rip),%rsi; call pp_cap_append
    mov pp_cap_limit(%rip),%rsi; call pp_cap_num
    mov %r13,%rsi; call pp_cap_append
    movb $0,(%rbx)
    pop %r13; pop %r12; pop %rbx; ret
pp_cap_append: # rsi cstr, rbx cursor in/out
1:  mov (%rsi),%al; test %al,%al; jz 2f
    mov %al,(%rbx); inc %rbx; inc %rsi; jmp 1b
2:  ret
pp_cap_num: # rsi unsigned, rbx cursor in/out
    push %r12
    mov %rsi,%rax; lea pp_cap_bl+480(%rip),%r12
    movb $0,(%r12)
1:  xor %rdx,%rdx; mov $10,%rcx; div %rcx
    add $48,%rdx; dec %r12; mov %dl,(%r12)
    test %rax,%rax; jnz 1b
    mov %r12,%rsi; call pp_cap_append
    pop %r12; ret
pp_cap_const:
    mov $1,%rdi; mov pp_const_n(%rip),%rsi; inc %rsi
    mov $4096,%rdx; jmp pp_die_cap
pp_cap_rename:
    mov $2,%rdi; mov pp_rename_n(%rip),%rsi; inc %rsi
    mov $512,%rdx; jmp pp_die_cap
pp_cap_struct:
    mov $3,%rdi; mov pp_struct_n(%rip),%rsi; inc %rsi
    mov $512,%rdx; jmp pp_die_cap
pp_cap_cfn:
    mov $4,%rdi; mov pp_cfn_n(%rip),%rsi; inc %rsi
    mov $256,%rdx; jmp pp_die_cap
pp_cap_macro:
    mov $5,%rdi; mov pp_macro_n(%rip),%rsi; inc %rsi
    mov $256,%rdx; jmp pp_die_cap
pp_cap_arm:
    mov $6,%rdi; mov pp_arm_n(%rip),%rsi; inc %rsi
    mov $1024,%rdx; jmp pp_die_cap
pp_cap_env:
    mov $7,%rdi; mov pp_env_n(%rip),%rsi; inc %rsi
    mov $512,%rdx; jmp pp_die_cap
pp_cap_static:
    mov $10,%rdi; mov pp_static_n(%rip),%rsi; inc %rsi
    mov $512,%rdx; jmp pp_die_cap
pp_cap_hygname:
    mov $11,%rdi; mov pp_hyg_cnt(%rip),%rsi; inc %rsi
    mov $384,%rdx; jmp pp_die_cap
pp_cap_hygbody: # -16(%rbp) body bytes in pp_hygiene frame
    mov $12,%rdi; mov -16(%rbp),%rsi
    mov $98304,%rdx; jmp pp_die_cap
pp_out_c: # dil
    cmpq $15999990,pp_outlen(%rip); jae pp_out_big
    lea ppbuf(%rip),%rax; add pp_outlen(%rip),%rax; mov %dil,(%rax)
    incq pp_outlen(%rip); ret
pp_out_big:
    mov $8,%rdi; mov pp_outlen(%rip),%rsi; inc %rsi
    mov $15999990,%rdx; jmp pp_die_cap
pp_arena_big: # rax attempted arena bytes
    mov %rax,%rsi; mov $9,%rdi; mov $1048576,%rdx; jmp pp_die_cap
pp_out_n: # rdi buf rsi off rdx len
    push %rbx; push %r12; push %r13
    mov %rsi,%r12
    mov pp_outlen(%rip),%rax; add %rdx,%rax
    cmp $15999990,%rax; ja pp_out_big
    lea (%rdi,%rsi),%rsi
    lea ppbuf(%rip),%rdi; add pp_outlen(%rip),%rdi
    mov %rdx,%rcx; cld; rep movsb
    mov %rax,pp_outlen(%rip); mov %r12,%rsi
    pop %r13; pop %r12; pop %rbx; ret
pp_out_s: # rdi cstr
    push %rbx; push %r12
    mov %rdi,%rbx; mov pp_outlen(%rip),%r12
1:  mov (%rbx),%dil; test %dil,%dil; jz 2f
    cmp $15999990,%r12; jae 3f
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
    mov pp_arena_len(%rip),%rax; add %rdx,%rax; cmp $1048576,%rax; ja pp_arena_big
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
    PPAK const; PPAK pub; PPAK priv; PPAK priv_pkg; PPAK macro; PPAK macro_rules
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
    mov -8(%rbp),%rcx; cmp %rcx,(%rax); je 4f
    cmpq $100,40(%rax); jae 4f
    cmpq $100,-40(%rbp); jb 3f
4:  mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; mov -32(%rbp),%rdx
    mov 8(%rax),%rcx; mov 16(%rax),%r8; call pp_name_eq
    test %rax,%rax; jz 3f
    mov $18,%rdi; call pp_die
3:  inc %rbx; jmp 1b
2:  cmpq $512,pp_rename_n(%rip); jae pp_cap_rename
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
pp_find_rename: # rdi buf rsi off rdx len -> idx/-1 (pub alias any file)
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    push %rbx; push %r12; push %r13; push %r14
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    xor %rbx,%rbx
1:  cmp pp_rename_n(%rip),%rbx; jae 2f
    lea pp_region+1245184(%rip),%r14; mov %rbx,%rcx; imul $48,%rcx; add %rcx,%r14
    mov pp_fileid(%rip),%rcx; cmp %rcx,(%r14); jne 3f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    mov 8(%r14),%rcx; mov 16(%r14),%r8; call pp_name_eq
    test %rax,%rax; jnz 8f
3:  inc %rbx; jmp 1b
2:  xor %rbx,%rbx
4:  cmp pp_rename_n(%rip),%rbx; jae 9f
    lea pp_region+1245184(%rip),%r14; mov %rbx,%rcx; imul $48,%rcx; add %rcx,%r14
    cmpq $100,40(%r14); jb 5f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    mov 8(%r14),%rcx; mov 16(%r14),%r8; call pp_name_eq
    test %rax,%rax; jnz 8f
5:  inc %rbx; jmp 4b
8:  mov %rbx,%rax; jmp 10f
9:  mov $-1,%rax
10: pop %r14; pop %r13; pop %r12; pop %rbx; leave; ret
pp_find_const:
    lea pp_region+3801088(%rip),%rax; mov %rax,pp_find_tab(%rip)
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
1:  cmpq $512,pp_struct_n(%rip); jae pp_cap_struct
    lea pp_region+1269760(%rip),%rbx
    mov pp_struct_n(%rip),%rax; imul $32,%rax; add %rax,%rbx
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    call pp_arena_put; mov %rax,(%rbx)
    mov -24(%rbp),%rax; mov %rax,8(%rbx)
    mov -40(%rbp),%rax; mov %rax,16(%rbx)
    mov -32(%rbp),%rax; mov %rax,24(%rbx)
    incq pp_struct_n(%rip)
9:  pop %rbx; leave; ret
# ---- CL1/CL4 helpers (mirror of stage1 preprocess.prr) ----
m_pp_alias_en: .asciz "type alias error: bad, duplicate, shadowing, generic or cyclic type alias (generic aliases are not supported yet)"
m_pp_alias_bn: .asciz "প্রকার উপনাম ভুল: খারাপ, দ্বৈত, ছায়াকারী, জেনেরিক অথবা চক্রীয় প্রকার উপনাম (জেনেরিক উপনাম এখনো সমর্থিত নয়)"
m_pp_alias_bl: .asciz "prokar uponam bhul: kharap, doito, chhayakari, generic othoba chokriyo prokar uponam (generic uponam ekhono somorthito noy)"
pp_s_decl_sp: .asciz "decl "
pp_s_async_sp: .asciz "async "
pp_s_unsafe_sp: .asciz "unsafe "
pp_s_fn_sp: .asciz "fn "
pp_s_semi_sp: .asciz "; "
pp_arena_alloc: # rdi n -> rax ptr (zeroed: arena grows into fresh region)
    mov %rdi,%rax; and $7,%rax; jz 1f
    mov $8,%rcx; sub %rax,%rcx; add %rcx,%rdi
1:  mov pp_arena_len(%rip),%rax; add %rdi,%rax
    cmp $1048576,%rax; ja pp_arena_big
    lea pp_region+8192(%rip),%rax; add pp_arena_len(%rip),%rax
    add %rdi,pp_arena_len(%rip); ret
# user-decl name table (region tail +3737600, 2048 slots x 3q)
pp_name_hash: # rdi buf rsi off rdx len -> rax slot
    mov $5381,%rax; xor %rcx,%rcx
1:  cmp %rdx,%rcx; jae 2f
    imul $33,%rax; movzbq (%rdi,%rsi),%r8; add %r8,%rax
    xor %r8,%r8; push %rdx; push %rcx
    mov $1000003,%rcx; xor %rdx,%rdx; div %rcx; mov %rdx,%rax
    pop %rcx; pop %rdx
    inc %rsi; inc %rcx; jmp 1b
2:  xor %rdx,%rdx; mov $2048,%rcx; div %rcx; mov %rdx,%rax; ret
pp_name_tab_add: # rdi buf rsi off rdx len rcx flag
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    push %rbx; push %r12; push %r13; push %r14
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp)
    call pp_name_hash; mov %rax,%rbx
    xor %r12,%r12
1:  cmp $2048,%r12; jae 9f
    lea pp_region+3737600(%rip),%r14; mov %rbx,%rcx; imul $24,%rcx
    add %rcx,%r14
    cmpq $0,(%r14); jne 2f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    call pp_arena_put; mov %rax,(%r14)
    mov -24(%rbp),%rax; mov %rax,8(%r14)
    mov -32(%rbp),%rax; mov %rax,16(%r14); jmp 9f
2:  mov 8(%r14),%rax; cmp -24(%rbp),%rax; jne 3f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    mov (%r14),%rcx; mov 8(%r14),%r8; call pp_name_eq
    test %rax,%rax; jz 3f
    mov 16(%r14),%rax; mov -32(%rbp),%rcx
    test $1,%rcx; jz 21f; test $1,%rax; jnz 21f; inc %rax
21: test $2,%rcx; jz 22f; test $2,%rax; jnz 22f; add $2,%rax
22: mov %rax,16(%r14); jmp 9f
3:  inc %rbx; cmp $2048,%rbx; jb 4f; xor %rbx,%rbx
4:  inc %r12; jmp 1b
9:  pop %r14; pop %r13; pop %r12; pop %rbx; leave; ret
pp_name_tab_has: # rdi buf rsi off rdx len rcx flag -> rax 1/0
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    push %rbx; push %r12; push %r13; push %r14
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp)
    call pp_name_hash; mov %rax,%rbx
    xor %r12,%r12
1:  cmp $2048,%r12; jae 9f
    lea pp_region+3737600(%rip),%r14; mov %rbx,%rcx; imul $24,%rcx
    add %rcx,%r14
    cmpq $0,(%r14); je 9f
    mov 8(%r14),%rax; cmp -24(%rbp),%rax; jne 3f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    mov (%r14),%rcx; mov 8(%r14),%r8; call pp_name_eq
    test %rax,%rax; jz 3f
    mov 16(%r14),%rax
    cmpq $1,-32(%rbp); jne 2f; test $1,%rax; jnz 8f; jmp 9f
2:  cmpq $2,-32(%rbp); jne 9f; test $2,%rax; jnz 8f; jmp 9f
3:  inc %rbx; cmp $2048,%rbx; jb 4f; xor %rbx,%rbx
4:  inc %r12; jmp 1b
8:  mov $1,%rax; jmp 10f
9:  xor %eax,%eax
10: pop %r14; pop %r13; pop %r12; pop %rbx; leave; ret
pp_register_priv_once: # rdi buf rsi ns rdx ne
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    push %rbx; push %r12; push %r13; push %r14
    mov %rdi,-8(%rbp); mov %rsi,%r13; mov %rdx,%r14
    xor %rbx,%rbx
1:  cmp pp_rename_n(%rip),%rbx; jae 2f
    lea pp_region+1245184(%rip),%r12; mov %rbx,%rcx; imul $48,%rcx
    add %rcx,%r12
    mov pp_fileid(%rip),%rcx; cmp %rcx,(%r12); jne 3f
    cmpq $2,40(%r12); jne 3f
    mov -8(%rbp),%rdi; mov %r13,%rsi; mov %r14,%rdx; sub %r13,%rdx
    mov 8(%r12),%rcx; mov 16(%r12),%r8; call pp_name_eq
    test %rax,%rax; jnz 9f
3:  inc %rbx; jmp 1b
2:  call pp_build_mangle_target
    mov pp_fileid(%rip),%rdi; mov -8(%rbp),%rsi; mov %r13,%rdx
    mov %r14,%rcx; sub %r13,%rcx; mov $2,%r8; call pp_register_rename
9:  pop %r14; pop %r13; pop %r12; pop %rbx; leave; ret
pp_alias_die: # rdi buf rsi pos
    mov %rdi,pp_buf(%rip); mov %rsi,pp_i(%rip)
    mov pp_seg_override(%rip),%rax
    test %rax,%rax; jz 1f; dec %rax
1:  mov %rax,pp_seg_base(%rip)
    mov $23,%rdi; jmp pp_die
# CL1: type Name = Target; at i0 (type kw), rcx is_pub -> rax past ';'
pp_alias_register: # rdi buf rsi i0 rdx end rcx is_pub
    push %rbp; mov %rsp,%rbp; sub $160,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp)
    mov -24(%rbp),%rsi; mov -16(%rbp),%rdx; call pp_ident_end
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %rax,%rdx
    call pp_skip_ws; mov %rax,%rbx
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %rbx,%rdx
    call pp_ident_end; mov %rax,%r12
    cmp %rbx,%r12; jne 1f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call pp_alias_die
1:  mov %rbx,-40(%rbp); mov %r12,-48(%rbp)
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_is_reserved; test %rax,%rax; jz 2f
    mov -8(%rbp),%rdi; mov -40(%rbp),%rsi
    mov -48(%rbp),%rdx; sub -40(%rbp),%rdx; call pp_reserved_die
2:  .macro PPAK2 name
    mov -8(%rbp),%rdi; mov -40(%rbp),%rsi
    mov -48(%rbp),%rdx; sub -40(%rbp),%rdx
    PPKW3 \name; test %rax,%rax; jz 1f
    mov -8(%rbp),%rdi; mov -40(%rbp),%rsi; call pp_alias_die
1:
    .endm
    mov -8(%rbp),%rdi; mov -40(%rbp),%rsi
    mov -48(%rbp),%rdx; sub -40(%rbp),%rdx
    call pp_is_any_kw; test %rax,%rax; jz 3f
    mov -8(%rbp),%rdi; mov -40(%rbp),%rsi; call pp_alias_die
3:  PPAK2 type; PPAK2 dyn; PPAK2 extern; PPAK2 decl
    PPAK2 async; PPAK2 unsafe; PPAK2 inline
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov -48(%rbp),%rdx
    call pp_skip_ws; mov %rax,%rbx
    cmp -24(%rbp),%rbx; jae pp_alias_bad_ns
    mov -8(%rbp),%rdi; cmpb $60,(%rdi,%rbx); je pp_alias_bad_i
    cmpb $61,(%rdi,%rbx); jne pp_alias_bad_i
    lea 1(%rbx),%rax; cmp -24(%rbp),%rax; jae 4f
    cmpb $61,(%rdi,%rax); je pp_alias_bad_i
4:  lea 1(%rbx),%rax; mov %rax,-56(%rbp); mov %rax,%rbx
    movq $0,-64(%rbp)
pp_alias_semi_loop:
    cmp -24(%rbp),%rbx; jae pp_alias_bad_ns
    mov -8(%rbp),%rdi; movzbq (%rdi,%rbx),%rcx
    cmp $34,%rcx; je pp_alias_str
    cmp $47,%rcx; je pp_alias_comment
    cmp $40,%rcx; jne 1f; incq -64(%rbp)
1:  cmp $91,%rcx; jne 2f; incq -64(%rbp)
2:  cmp $123,%rcx; jne 3f; incq -64(%rbp)
3:  cmp $41,%rcx; jne 4f; decq -64(%rbp)
4:  cmp $93,%rcx; jne 5f; decq -64(%rbp)
5:  cmp $125,%rcx; jne 6f; decq -64(%rbp)
6:  cmpq $0,-64(%rbp); jl pp_alias_bad_ns
    cmp $59,%rcx; jne 7f
    cmpq $0,-64(%rbp); je pp_alias_semi_done
7:  inc %rbx; jmp pp_alias_semi_loop
pp_alias_str:
    inc %rbx
1:  cmp -24(%rbp),%rbx; jae pp_alias_semi_loop
    mov -8(%rbp),%rdi; movzbq (%rdi,%rbx),%rcx; inc %rbx
    cmp $92,%rcx; jne 2f; inc %rbx; jmp 1b
2:  cmp $34,%rcx; jne 1b; jmp pp_alias_semi_loop
pp_alias_comment:
    lea 1(%rbx),%rax; cmp -24(%rbp),%rax; jae pp_alias_next
    mov -8(%rbp),%rdi
    cmpb $47,(%rdi,%rax); je pp_alias_line
    cmpb $42,(%rdi,%rax); jne pp_alias_next
    add $2,%rbx
1:  lea 1(%rbx),%rax; cmp -24(%rbp),%rax; jae pp_alias_cend
    mov -8(%rbp),%rdi
    cmpb $42,(%rdi,%rbx); jne 2f
    cmpb $47,(%rdi,%rax); je 3f
2:  inc %rbx; jmp 1b
3:  add $2,%rbx; jmp pp_alias_semi_loop
pp_alias_cend:
    mov -24(%rbp),%rbx; jmp pp_alias_semi_loop
pp_alias_line:
    cmp -24(%rbp),%rbx; jae pp_alias_semi_loop
    mov -8(%rbp),%rdi; cmpb $10,(%rdi,%rbx); je pp_alias_semi_loop
    inc %rbx; jmp pp_alias_line
pp_alias_next:
    inc %rbx; jmp pp_alias_semi_loop
pp_alias_bad_i:
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call pp_alias_die
pp_alias_bad_ns:
    mov -8(%rbp),%rdi; mov -40(%rbp),%rsi; call pp_alias_die
pp_alias_semi_done:
    mov %rbx,-72(%rbp)
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov -56(%rbp),%rdx
    call pp_skip_ws; mov %rax,-80(%rbp)
    mov -72(%rbp),%rbx
1:  cmp -80(%rbp),%rbx; jbe 2f
    mov -8(%rbp),%rdi; movzbq -1(%rdi,%rbx),%rcx
    cmp $32,%rcx; je 11f; cmp $9,%rcx; je 11f
    cmp $10,%rcx; je 11f; cmp $13,%rcx; je 11f; jmp 2f
11: dec %rbx; jmp 1b
2:  mov %rbx,-88(%rbp)
    cmp -80(%rbp),%rbx; jbe pp_alias_bad_ns
    .macro PPASHADOW fn
    mov -8(%rbp),%rdi; mov -40(%rbp),%rsi
    mov -48(%rbp),%rdx; sub -40(%rbp),%rdx
    call \fn; cmp $0,%rax; jl 1f
    mov -8(%rbp),%rdi; mov -40(%rbp),%rsi; call pp_alias_die
1:
    .endm
    PPASHADOW pp_find_struct; PPASHADOW pp_find_const
    PPASHADOW pp_find_cfn; PPASHADOW pp_find_macro
    PPASHADOW pp_find_static
    mov -8(%rbp),%rdi; mov -40(%rbp),%rsi
    mov -48(%rbp),%rdx; sub -40(%rbp),%rdx; mov $2,%rcx
    call pp_name_tab_has; test %rax,%rax; jz 3f
    mov -8(%rbp),%rdi; mov -40(%rbp),%rsi; call pp_alias_die
3:  xor %rbx,%rbx
pp_alias_collide_loop:
    cmp pp_rename_n(%rip),%rbx; jae pp_alias_cycle_check
    lea pp_region+1245184(%rip),%r14; mov %rbx,%rcx; imul $48,%rcx
    add %rcx,%r14
    mov pp_fileid(%rip),%rcx; cmp %rcx,(%r14); je 1f
    cmpq $100,40(%r14); jae 1f
    cmpq $0,-32(%rbp); jne 1f
    jmp 2f
1:  mov -8(%rbp),%rdi; mov -40(%rbp),%rsi
    mov -48(%rbp),%rdx; sub -40(%rbp),%rdx
    mov 8(%r14),%rcx; mov 16(%r14),%r8; call pp_name_eq
    test %rax,%rax; jz 2f
    mov -8(%rbp),%rdi; mov -40(%rbp),%rsi; call pp_alias_die
2:  inc %rbx; jmp pp_alias_collide_loop
pp_alias_cycle_check:
    mov -8(%rbp),%rdi; mov -88(%rbp),%rsi; mov -80(%rbp),%rdx
    call pp_ident_end; cmp -88(%rbp),%rax; jne pp_alias_register_go
    mov -8(%rbp),%rdi; mov -80(%rbp),%rsi
    mov -88(%rbp),%rdx; sub -80(%rbp),%rdx
    mov -8(%rbp),%rcx; add -40(%rbp),%rcx
    mov -48(%rbp),%r8; sub -40(%rbp),%r8; call pp_name_eq
    test %rax,%rax; jz 1f
    mov -8(%rbp),%rdi; mov -40(%rbp),%rsi; call pp_alias_die
1:  mov -8(%rbp),%rax; mov %rax,-96(%rbp)
    mov -80(%rbp),%rax; mov %rax,-104(%rbp)
    mov -88(%rbp),%rax; mov %rax,-112(%rbp)
    movq $0,-120(%rbp)
pp_alias_hop_loop:
    cmpq $64,-120(%rbp); jae pp_alias_register_go
    mov -96(%rbp),%rdi; mov -104(%rbp),%rsi
    mov -112(%rbp),%rdx; sub -104(%rbp),%rdx
    call pp_find_rename; cmp $0,%rax; jl pp_alias_register_go
    lea pp_region+1245184(%rip),%r14; imul $48,%rax; add %rax,%r14
    cmpq $3,40(%r14); je 1f; cmpq $100,40(%r14); jae 1f
    jmp pp_alias_register_go
1:  mov 24(%r14),%rax; mov %rax,-128(%rbp)
    mov 32(%r14),%rax; mov %rax,-136(%rbp)
    mov -128(%rbp),%rdi; mov -136(%rbp),%rsi; xor %rdx,%rdx
    call pp_skip_ws; mov %rax,-144(%rbp)
    mov -128(%rbp),%rdi; mov -136(%rbp),%rsi; mov -144(%rbp),%rdx
    call pp_ident_end; mov %rax,-152(%rbp)
    cmp -136(%rbp),%rax; jne pp_alias_register_go
    mov -128(%rbp),%rdi; mov -144(%rbp),%rsi
    mov -152(%rbp),%rdx; sub -144(%rbp),%rdx
    mov -8(%rbp),%rcx; add -40(%rbp),%rcx
    mov -48(%rbp),%r8; sub -40(%rbp),%r8; call pp_name_eq
    test %rax,%rax; jz 2f
    mov -8(%rbp),%rdi; mov -40(%rbp),%rsi; call pp_alias_die
2:  mov -128(%rbp),%rax; mov %rax,-96(%rbp)
    mov -144(%rbp),%rax; mov %rax,-104(%rbp)
    mov -152(%rbp),%rax; mov %rax,-112(%rbp)
    incq -120(%rbp); jmp pp_alias_hop_loop
pp_alias_register_go:
    mov -8(%rbp),%rax; mov %rax,pp_reg_tbuf(%rip)
    mov -80(%rbp),%rax; mov %rax,pp_reg_toff(%rip)
    mov -88(%rbp),%rax; sub -80(%rbp),%rax; mov %rax,pp_reg_tlen(%rip)
    mov $3,%r8
    cmpq $0,-32(%rbp); je 1f
    mov pp_fileid(%rip),%r8; add $100,%r8
1:  mov pp_fileid(%rip),%rdi; mov -8(%rbp),%rsi; mov -40(%rbp),%rdx
    mov -48(%rbp),%rcx; sub -40(%rbp),%rcx
    call pp_register_rename
    mov -72(%rbp),%rax; inc %rax
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx
    leave; ret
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
    cmpq $512,pp_env_n(%rip); jae pp_cap_env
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
ce_op_prec: # rdi op -> rax (|| && cmp | ^ & shift add mul, R7)
    cmp $13,%rdi; jne 1f; mov $1,%rax; ret
1:  cmp $12,%rdi; jne 2f; mov $2,%rax; ret
2:  cmp $6,%rdi; je 6f; cmp $7,%rdi; je 6f
    cmp $8,%rdi; jb 3f; cmp $11,%rdi; ja 3f
6:  mov $3,%rax; ret
3:  cmp $15,%rdi; jne 4f; mov $4,%rax; ret
4:  cmp $16,%rdi; jne 5f; mov $5,%rax; ret
5:  cmp $14,%rdi; jne 7f; mov $6,%rax; ret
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
    # LC19: radix literal in const-eval
    mov pp_ce_buf(%rip),%rdi; xor %r13,%r13
    cmpb $48,(%rdi,%rbx); jne 1f; mov $1,%r13; jmp 2f
1:  cmpb $224,(%rdi,%rbx); jne ce_atom_num
    lea 2(%rbx),%rax; cmp %r12,%rax; jae ce_atom_num
    cmpb $167,1(%rdi,%rbx); jne ce_atom_num
    cmpb $166,2(%rdi,%rbx); jne ce_atom_num
    mov $3,%r13
2:  lea (%rbx,%r13),%rax; cmp %r12,%rax; jae ce_atom_num
    movzbq (%rdi,%rax),%rax; xor %r14,%r14
    cmp $120,%rax; je 3f; cmp $88,%rax; jne 4f
3:  mov $16,%r14; jmp 7f
4:  cmp $98,%rax; je 5f; cmp $66,%rax; jne 6f
5:  mov $2,%r14; jmp 7f
6:  cmp $111,%rax; je 61f; cmp $79,%rax; jne ce_atom_num
61: mov $8,%r14
7:  lea 1(%rbx,%r13),%r13; xor %r15,%r15; movq $0,-8(%rbp)
ce_radix_loop:
    cmp %r12,%r13; jae ce_radix_done
    mov pp_ce_buf(%rip),%rdi; movzbq (%rdi,%r13),%rax
    cmp $95,%rax; jne 1f; inc %r13; jmp ce_radix_loop
1:  mov $-1,%rcx
    cmp $48,%rax; jb 2f; cmp $57,%rax; ja 2f
    lea -48(%rax),%rcx; inc %r13; jmp 5f
2:  cmp $97,%rax; jb 3f; cmp $102,%rax; ja 3f
    lea -87(%rax),%rcx; inc %r13; jmp 5f
3:  cmp $65,%rax; jb 4f; cmp $70,%rax; ja 4f
    lea -55(%rax),%rcx; inc %r13; jmp 5f
4:  cmp $224,%rax; jne ce_die
    lea 2(%r13),%rax; cmp %r12,%rax; jae ce_die
    cmpb $167,1(%rdi,%r13); jne ce_die
    movzbq 2(%rdi,%r13),%rax
    cmp $166,%rax; jb ce_die; cmp $175,%rax; ja ce_die
    lea -166(%rax),%rcx; add $3,%r13
5:  cmp %r14,%rcx; jae ce_die
    incq -8(%rbp)
    cmp $16,%r14; je 6f; cmp $2,%r14; je 7f
    movabs $2305843009213693951,%rdx; jmp 8f
6:  movabs $1152921504606846975,%rdx; jmp 8f
7:  movabs $9223372036854775807,%rdx
8:  cmp %rdx,%r15; ja ce_die
    imul %r14,%r15; add %rcx,%r15
    jmp ce_radix_loop
ce_radix_done:
    cmpq $0,-8(%rbp); je ce_die
    mov %r12,pp_ce_pos(%rip)
    movq $1,pp_ce_type(%rip); mov %r15,%rax; jmp ce_atom_ret
ce_atom_num:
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
    lea pp_region+3801088(%rip),%rcx; imul $48,%rax; add %rax,%rcx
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
    cmpq $256,pp_macro_n(%rip); jae pp_cap_macro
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
    cmpq $1024,pp_arm_n(%rip); jae pp_cap_arm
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
# ---- macro hygiene: gensym-rename macro-introduced locals ----
# Mirror of compiler/preprocess.prr pp_hygiene. Table pp_region+3604480
# (384 x 7q: nameoff namelen gensym decl pstop active send), out +32768.
pp_hyg_kw: # rdi buf rsi off rdx len -> rax 1/0
    push %rbx; push %r12; push %r13
    mov %rdi,%rbx; mov %rsi,%r12; mov %rdx,%r13
    call pp_is_any_kw; test %rax,%rax; jnz pp_hyg_kw_yes
    .macro PPAKH name
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 \name
    test %rax,%rax; jnz pp_hyg_kw_yes
    .endm
    PPAKH mut; PPAKH match; PPAKH if; PPAKH else; PPAKH while
    PPAKH return; PPAKH true; PPAKH false; PPAKH some; PPAKH none
    PPAKH ok; PPAKH err; PPAKH self_kw; PPAKH self_t; PPAKH move
    PPAKH unsafe; PPAKH for; PPAKH in
    xor %eax,%eax; jmp pp_hyg_kw_ret
pp_hyg_kw_yes:
    mov $1,%rax
pp_hyg_kw_ret:
    pop %r13; pop %r12; pop %rbx; ret
pp_hyg_prev: # rdi buf rsi i -> rax prev nonspace idx or -1
    lea -1(%rsi),%rax
1:  cmp $0,%rax; jl 9f
    movzbq (%rdi,%rax),%rcx
    cmp $32,%rcx; je 2f; cmp $9,%rcx; je 2f
    cmp $10,%rcx; je 2f; cmp $13,%rcx; je 2f
    ret
2:  dec %rax; jmp 1b
9:  mov $-1,%rax; ret
pp_hyg_skip_str: # rdi buf rsi end rdx i -> rax past string
    lea 1(%rdx),%rax
1:  cmp %rsi,%rax; jae 9f
    movzbq (%rdi,%rax),%rcx; inc %rax
    cmp $92,%rcx; jne 2f; inc %rax; jmp 1b
2:  cmp $34,%rcx; jne 1b
9:  ret
pp_hyg_add: # rdi off rsi len; globals decl/pstop/active/send/body/cnt
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    push %rbx; push %r12; push %r13
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    xor %rbx,%rbx
pp_hyg_add_loop:
    cmp pp_hyg_cnt(%rip),%rbx; jae pp_hyg_add_new
    lea pp_region+3604480(%rip),%rax
    mov %rbx,%rcx; imul $56,%rcx; add %rcx,%rax; mov %rax,-24(%rbp)
    mov 24(%rax),%rcx; cmp pp_hyg_decl(%rip),%rcx; jne pp_hyg_add_next
    mov 8(%rax),%rcx; cmp -16(%rbp),%rcx; jne pp_hyg_add_next
    xor %r12,%r12; movq $1,-32(%rbp)
1:  cmp -16(%rbp),%r12; jae 2f
    mov -24(%rbp),%rax; mov (%rax),%rcx; add %r12,%rcx
    mov pp_hyg_body(%rip),%rdi; movzbq (%rdi,%rcx),%rcx
    mov -8(%rbp),%rdx; add %r12,%rdx
    mov pp_hyg_body(%rip),%rdi; movzbq (%rdi,%rdx),%rdx
    cmp %rdx,%rcx; je 3f; movq $0,-32(%rbp)
3:  inc %r12; jmp 1b
2:  cmpq $1,-32(%rbp); je pp_hyg_add_ret
pp_hyg_add_next:
    inc %rbx; jmp pp_hyg_add_loop
pp_hyg_add_new:
    cmpq $384,pp_hyg_cnt(%rip); jae pp_cap_hygname
    lea pp_region+3604480(%rip),%rax
    mov pp_hyg_cnt(%rip),%rcx; imul $56,%rcx; add %rcx,%rax
    mov -8(%rbp),%rcx; mov %rcx,(%rax)
    mov -16(%rbp),%rcx; mov %rcx,8(%rax)
    incq pp_hyg_n(%rip); mov pp_hyg_n(%rip),%rcx; mov %rcx,16(%rax)
    mov pp_hyg_decl(%rip),%rcx; mov %rcx,24(%rax)
    mov pp_hyg_pstop(%rip),%rcx; mov %rcx,32(%rax)
    mov pp_hyg_active(%rip),%rcx; mov %rcx,40(%rax)
    mov pp_hyg_send(%rip),%rcx; mov %rcx,48(%rax)
    incq pp_hyg_cnt(%rip)
pp_hyg_add_ret:
    pop %r13; pop %r12; pop %rbx; leave; ret
pp_hyg_die20: # expansion olen -40(%rbp) vs cap -32(%rbp)
    mov $12,%rdi; mov -40(%rbp),%rsi; inc %rsi
    mov -32(%rbp),%rdx; jmp pp_die_cap
pp_hyg_pattern: # rdi buf rsi start rdx stop; globals decl/active/send
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    push %rbx; push %r12; push %r13; push %r14
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rdx,pp_hyg_pstop(%rip)
    mov %rsi,%rbx
pp_hyg_pat_loop:
    cmp -24(%rbp),%rbx; jae pp_hyg_pat_ret
    mov -8(%rbp),%rdi; movzbq (%rdi,%rbx),%rcx
    cmp $34,%rcx; jne 1f
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %rbx,%rdx
    call pp_hyg_skip_str; mov %rax,%rbx; jmp pp_hyg_pat_loop
1:  cmp $36,%rcx; jne 2f
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; lea 1(%rbx),%rdx
    call pp_ident_end; mov %rax,%rbx; jmp pp_hyg_pat_loop
2:  mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %rbx,%rdx
    call pp_ident_end; mov %rax,%r12
    cmp %rbx,%r12; je pp_hyg_pat_adv
    movq $1,-32(%rbp)
    mov -8(%rbp),%rdi; movzbq (%rdi,%rbx),%rcx
    cmp $48,%rcx; jb 20f; cmp $57,%rcx; ja 20f; movq $0,-32(%rbp)
20: cmp $224,%rcx; jne 21f
    lea 2(%rbx),%rax; cmp -24(%rbp),%rax; jae 21f
    mov -8(%rbp),%rdi; lea 1(%rbx),%rax; cmpb $167,(%rdi,%rax); jne 21f
    mov -8(%rbp),%rdi; lea 2(%rbx),%rax; movzbq (%rdi,%rax),%rcx
    cmp $166,%rcx; jb 21f; cmp $175,%rcx; ja 21f; movq $0,-32(%rbp)
21: mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_hyg_kw; test %rax,%rax; jz 3f; movq $0,-32(%rbp)
3:  mov -8(%rbp),%rdi; movzbq (%rdi,%rbx),%rcx
    cmp $65,%rcx; jb 4f; cmp $90,%rcx; ja 4f; movq $0,-32(%rbp)
4:  mov -8(%rbp),%rdi; mov %rbx,%rsi; call pp_hyg_prev; mov %rax,%r13
    cmp -16(%rbp),%r13; jl 5f
    mov -8(%rbp),%rdi; movzbq (%rdi,%r13),%rcx
    cmp $46,%rcx; je 41f; cmp $58,%rcx; je 41f; cmp $36,%rcx; jne 5f
41: movq $0,-32(%rbp)
5:  mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%r14
    cmp -24(%rbp),%r14; jae 6f
    mov -8(%rbp),%rdi; movzbq (%rdi,%r14),%rcx
    cmp $40,%rcx; je 51f; cmp $33,%rcx; je 51f
    cmp $58,%rcx; jne 6f
    lea 1(%r14),%rax; cmp -24(%rbp),%rax; jae 6f
51: movq $0,-32(%rbp)
6:  cmpq $1,-32(%rbp); jne 7f
    mov %rbx,%rdi; mov %r12,%rsi; sub %rbx,%rsi; call pp_hyg_add
7:  mov %r12,%rbx; jmp pp_hyg_pat_loop
pp_hyg_pat_adv:
    inc %rbx; jmp pp_hyg_pat_loop
pp_hyg_pat_ret:
    pop %r14; pop %r13; pop %r12; pop %rbx; leave; ret
pp_hyg_scope_end: # rdi buf rsi blen rdx start rcx brace -> rax end
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    push %rbx; push %r12
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rcx,-24(%rbp)
    mov %rcx,-32(%rbp); mov %rdx,%rbx
1:  cmp -16(%rbp),%rbx; jae 9f
    mov -8(%rbp),%rdi; movzbq (%rdi,%rbx),%rcx
    cmp $34,%rcx; jne 2f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rbx,%rdx
    call pp_hyg_skip_str; mov %rax,%rbx; jmp 1b
2:  cmp $123,%rcx; jne 3f; incq -32(%rbp)
3:  cmp $125,%rcx; jne 4f
    decq -32(%rbp); mov -32(%rbp),%rax; cmp -24(%rbp),%rax; jl 8f
4:  inc %rbx; jmp 1b
8:  mov %rbx,%rax; jmp 10f
9:  mov -16(%rbp),%rax
10: pop %r12; pop %rbx; leave; ret
pp_hyg_let_active: # rdi buf rsi blen rdx start -> rax active
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    movq $0,-24(%rbp); movq $0,-32(%rbp); movq $0,-40(%rbp)
    mov %rdx,%rbx
1:  cmp -16(%rbp),%rbx; jae 9f
    mov -8(%rbp),%rdi; movzbq (%rdi,%rbx),%rcx
    cmp $34,%rcx; jne 2f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rbx,%rdx
    call pp_hyg_skip_str; mov %rax,%rbx; jmp 1b
2:  cmp $123,%rcx; jne 21f; incq -24(%rbp)
21: cmp $125,%rcx; jne 22f
    cmpq $0,-24(%rbp); je 8f; decq -24(%rbp)
22: cmp $40,%rcx; jne 23f; incq -32(%rbp)
23: cmp $41,%rcx; jne 24f; decq -32(%rbp)
24: cmp $91,%rcx; jne 25f; incq -40(%rbp)
25: cmp $93,%rcx; jne 26f; decq -40(%rbp)
26: cmp $59,%rcx; jne 27f
    cmpq $0,-24(%rbp); jne 27f
    cmpq $0,-32(%rbp); jne 27f
    cmpq $0,-40(%rbp); jne 27f
    lea 1(%rbx),%rax; jmp 10f
27: inc %rbx; jmp 1b
8:  mov %rbx,%rax; jmp 10f
9:  mov -16(%rbp),%rax
10: pop %rbx; leave; ret
pp_hyg_collect: # rdi buf rsi blen
    push %rbp; mov %rsp,%rbp; sub $320,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    movq $0,pp_hyg_cnt(%rip)
    movq $0,-24(%rbp)
    xor %rbx,%rbx
pp_hyg_col_loop:
    cmp -16(%rbp),%rbx; jae pp_hyg_col_ret
    mov -8(%rbp),%rdi; movzbq (%rdi,%rbx),%rcx
    cmp $34,%rcx; jne pp_hyg_col_nostr
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rbx,%rdx
    call pp_hyg_skip_str; mov %rax,%rbx; jmp pp_hyg_col_loop
pp_hyg_col_nostr:
    cmp $47,%rcx; jne pp_hyg_col_nocom
    lea 1(%rbx),%rax; cmp -16(%rbp),%rax; jae pp_hyg_col_nocom
    mov -8(%rbp),%rdi; cmpb $47,(%rdi,%rax); jne pp_hyg_col_nocom
1:  cmp -16(%rbp),%rbx; jae pp_hyg_col_loop
    mov -8(%rbp),%rdi; cmpb $10,(%rdi,%rbx); je pp_hyg_col_loop
    inc %rbx; jmp 1b
pp_hyg_col_nocom:
    cmp $123,%rcx; jne 1f; incq -24(%rbp); inc %rbx; jmp pp_hyg_col_loop
1:  cmp $125,%rcx; jne pp_hyg_col_ident
    decq -24(%rbp); inc %rbx; jmp pp_hyg_col_loop
pp_hyg_col_ident:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rbx,%rdx
    call pp_ident_end; mov %rax,%r12
    cmp %rbx,%r12; je pp_hyg_col_pipe
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 let; test %rax,%rax; jz pp_hyg_col_match
    # let: pattern start ps=-32
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,-32(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -32(%rbp),%rdx
    call pp_ident_end; mov %rax,-40(%rbp)
    mov -8(%rbp),%rdi; mov -32(%rbp),%rsi
    mov -40(%rbp),%rdx; sub -32(%rbp),%rdx
    PPKW3 mut; test %rax,%rax; jz 2f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -40(%rbp),%rdx
    call pp_skip_ws; mov %rax,-32(%rbp)
2:  mov -32(%rbp),%rax; mov %rax,-48(%rbp)
    movq $0,-56(%rbp); movq $0,-64(%rbp); movq $0,-72(%rbp)
pp_hyg_let_stop:
    mov -48(%rbp),%rax; cmp -16(%rbp),%rax; jae pp_hyg_let_done
    mov -8(%rbp),%rdi; movzbq (%rdi,%rax),%rcx
    cmp $34,%rcx; jne 3f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -48(%rbp),%rdx
    call pp_hyg_skip_str; mov %rax,-48(%rbp); jmp pp_hyg_let_stop
3:  cmpq $0,-56(%rbp); jne pp_hyg_let_depth
    cmpq $0,-64(%rbp); jne pp_hyg_let_depth
    cmpq $0,-72(%rbp); jne pp_hyg_let_depth
    cmp $61,%rcx; jne 31f
    mov -48(%rbp),%rax; lea 1(%rax),%rax; cmp -16(%rbp),%rax; jae pp_hyg_let_done
    mov -8(%rbp),%rdi; movzbq (%rdi,%rax),%rdx
    cmp $61,%rdx; je pp_hyg_let_depth
    cmp $62,%rdx; je pp_hyg_let_depth
    jmp pp_hyg_let_done
31: cmp $58,%rcx; jne 32f
    mov -48(%rbp),%rax; lea 1(%rax),%rax; cmp -16(%rbp),%rax; jae pp_hyg_let_done
    mov -8(%rbp),%rdi; cmpb $58,(%rdi,%rax); je pp_hyg_let_depth
    jmp pp_hyg_let_done
32: cmp $59,%rcx; je pp_hyg_let_done
pp_hyg_let_depth:
    cmp $123,%rcx; jne 33f; incq -56(%rbp)
33: cmp $125,%rcx; jne 34f; decq -56(%rbp)
34: cmp $40,%rcx; jne 35f; incq -64(%rbp)
35: cmp $41,%rcx; jne 36f; decq -64(%rbp)
36: cmp $91,%rcx; jne 37f; incq -72(%rbp)
37: cmp $93,%rcx; jne 38f; decq -72(%rbp)
38: incq -48(%rbp); jmp pp_hyg_let_stop
pp_hyg_let_done:
    mov -32(%rbp),%rax; mov %rax,pp_hyg_decl(%rip)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -32(%rbp),%rdx
    call pp_hyg_let_active; mov %rax,pp_hyg_active(%rip)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rbx,%rdx; mov -24(%rbp),%rcx
    call pp_hyg_scope_end; mov %rax,pp_hyg_send(%rip)
    mov -8(%rbp),%rdi; mov -32(%rbp),%rsi; mov -48(%rbp),%rdx
    call pp_hyg_pattern
    mov %r12,%rbx; jmp pp_hyg_col_loop
pp_hyg_col_match:
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 match; test %rax,%rax; jz pp_hyg_col_adv
    mov %r12,-80(%rbp); movq $0,-88(%rbp); movq $0,-96(%rbp)
    movq $-1,-104(%rbp)
pp_hyg_mbrace:
    mov -80(%rbp),%rax; cmp -16(%rbp),%rax; jae pp_hyg_mbrace_done
    cmpq $0,-104(%rbp); jge pp_hyg_mbrace_done
    mov -8(%rbp),%rdi; movzbq (%rdi,%rax),%rcx
    cmp $34,%rcx; jne 1f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -80(%rbp),%rdx
    call pp_hyg_skip_str; mov %rax,-80(%rbp); jmp pp_hyg_mbrace
1:  cmp $40,%rcx; jne 11f; incq -88(%rbp)
11: cmp $41,%rcx; jne 12f; decq -88(%rbp)
12: cmp $91,%rcx; jne 13f; incq -96(%rbp)
13: cmp $93,%rcx; jne 14f; decq -96(%rbp)
14: cmp $123,%rcx; jne 15f
    cmpq $0,-88(%rbp); jne 15f
    cmpq $0,-96(%rbp); jne 15f
    mov -80(%rbp),%rax; mov %rax,-104(%rbp)
15: incq -80(%rbp); jmp pp_hyg_mbrace
pp_hyg_mbrace_done:
    cmpq $0,-104(%rbp); jl pp_hyg_col_adv
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -104(%rbp),%rdx
    mov $123,%rcx; mov $15,%r8; call pp_balanced; mov %rax,-112(%rbp)
    mov -8(%rbp),%rdi; mov -112(%rbp),%rsi; mov -104(%rbp),%rdx; inc %rdx
    call pp_skip_ws; mov %rax,-120(%rbp)
pp_hyg_arm_loop:
    mov -112(%rbp),%rax; dec %rax; cmp %rax,-120(%rbp); jae pp_hyg_col_adv
    mov -120(%rbp),%rax; mov %rax,-128(%rbp)
    movq $1,-136(%rbp); movq $0,-144(%rbp); movq $0,-152(%rbp)
    movq $0,-160(%rbp)
pp_hyg_arrow:
    mov -128(%rbp),%rax; cmp -112(%rbp),%rax; jae pp_hyg_arrow_done
    cmpq $1,-160(%rbp); je pp_hyg_arrow_done
    mov -8(%rbp),%rdi; movzbq (%rdi,%rax),%rcx
    cmp $34,%rcx; jne 1f
    mov -8(%rbp),%rdi; mov -112(%rbp),%rsi; mov -128(%rbp),%rdx
    call pp_hyg_skip_str; mov %rax,-128(%rbp); jmp pp_hyg_arrow
1:  cmp $61,%rcx; jne pp_hyg_arrow_depth
    cmpq $1,-136(%rbp); jne pp_hyg_arrow_depth
    cmpq $0,-144(%rbp); jne pp_hyg_arrow_depth
    cmpq $0,-152(%rbp); jne pp_hyg_arrow_depth
    mov -128(%rbp),%rax; lea 1(%rax),%rax; cmp -112(%rbp),%rax; jae pp_hyg_arrow_depth
    mov -8(%rbp),%rdi; cmpb $62,(%rdi,%rax); jne pp_hyg_arrow_depth
    movq $1,-160(%rbp); jmp pp_hyg_arrow
pp_hyg_arrow_depth:
    cmp $123,%rcx; jne 11f; incq -136(%rbp)
11: cmp $125,%rcx; jne 12f; decq -136(%rbp)
12: cmp $40,%rcx; jne 13f; incq -144(%rbp)
13: cmp $41,%rcx; jne 14f; decq -144(%rbp)
14: cmp $91,%rcx; jne 15f; incq -152(%rbp)
15: cmp $93,%rcx; jne 16f; decq -152(%rbp)
16: incq -128(%rbp); jmp pp_hyg_arrow
pp_hyg_arrow_done:
    cmpq $0,-160(%rbp); je pp_hyg_col_adv
    mov -128(%rbp),%rax; mov %rax,-168(%rbp)
    mov -120(%rbp),%rax; mov %rax,-176(%rbp)
    movq $1,-184(%rbp); movq $0,-192(%rbp)
pp_hyg_guard:
    mov -176(%rbp),%rax; cmp -128(%rbp),%rax; jae pp_hyg_guard_done
    mov -8(%rbp),%rdi; movzbq (%rdi,%rax),%rcx
    cmp $34,%rcx; jne 1f
    mov -8(%rbp),%rdi; mov -128(%rbp),%rsi; mov -176(%rbp),%rdx
    call pp_hyg_skip_str; mov %rax,-176(%rbp); jmp pp_hyg_guard
1:  mov -8(%rbp),%rdi; mov -128(%rbp),%rsi; mov -176(%rbp),%rdx
    call pp_ident_end; mov %rax,-200(%rbp)
    cmp -176(%rbp),%rax; je pp_hyg_guard_char
    cmpq $1,-184(%rbp); jne 2f
    cmpq $0,-192(%rbp); jne 2f
    mov -8(%rbp),%rdi; mov -176(%rbp),%rsi
    mov -200(%rbp),%rdx; sub -176(%rbp),%rdx
    PPKW3 if; test %rax,%rax; jz 2f
    mov -128(%rbp),%rax; cmp %rax,-168(%rbp); jne 2f
    mov -176(%rbp),%rax; mov %rax,-168(%rbp)
2:  mov -200(%rbp),%rax; mov %rax,-176(%rbp); jmp pp_hyg_guard
pp_hyg_guard_char:
    cmp $123,%rcx; jne 11f; incq -184(%rbp)
11: cmp $125,%rcx; jne 12f; decq -184(%rbp)
12: cmp $40,%rcx; jne 13f; incq -192(%rbp)
13: cmp $41,%rcx; jne 14f; decq -192(%rbp)
14: incq -176(%rbp); jmp pp_hyg_guard
pp_hyg_guard_done:
    mov -8(%rbp),%rdi; mov -112(%rbp),%rsi; mov -128(%rbp),%rdx; add $2,%rdx
    call pp_skip_ws; mov %rax,-208(%rbp)
    cmp -112(%rbp),%rax; jae pp_hyg_arm_pat
    mov -8(%rbp),%rdi; cmpb $123,(%rdi,%rax); jne pp_hyg_arm_expr
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -208(%rbp),%rdx
    mov $123,%rcx; mov $15,%r8; call pp_balanced; mov %rax,-208(%rbp)
    jmp pp_hyg_arm_pat
pp_hyg_arm_expr:
    movq $1,-216(%rbp); movq $0,-224(%rbp)
1:  mov -208(%rbp),%rax; cmp -112(%rbp),%rax; jae pp_hyg_arm_pat
    mov -8(%rbp),%rdi; movzbq (%rdi,%rax),%rcx
    cmp $44,%rcx; jne 2f
    cmpq $1,-216(%rbp); jne 2f
    cmpq $0,-224(%rbp); je pp_hyg_arm_pat
2:  cmp $123,%rcx; jne 21f; incq -216(%rbp)
21: cmp $125,%rcx; jne 22f; decq -216(%rbp)
22: cmp $40,%rcx; jne 23f; incq -224(%rbp)
23: cmp $41,%rcx; jne 24f; decq -224(%rbp)
24: incq -208(%rbp); jmp 1b
pp_hyg_arm_pat:
    mov -120(%rbp),%rax; mov %rax,pp_hyg_decl(%rip)
    mov %rax,pp_hyg_active(%rip)
    mov -208(%rbp),%rax; mov %rax,pp_hyg_send(%rip)
    mov -8(%rbp),%rdi; mov -120(%rbp),%rsi; mov -168(%rbp),%rdx
    call pp_hyg_pattern
    mov -8(%rbp),%rdi; mov -112(%rbp),%rsi; mov -208(%rbp),%rdx
    call pp_skip_ws; mov %rax,-120(%rbp)
    mov -120(%rbp),%rax; cmp -112(%rbp),%rax; jae pp_hyg_arm_loop
    mov -8(%rbp),%rdi; cmpb $44,(%rdi,%rax); jne pp_hyg_arm_loop
    mov -8(%rbp),%rdi; mov -112(%rbp),%rsi; mov -120(%rbp),%rdx; inc %rdx
    call pp_skip_ws; mov %rax,-120(%rbp); jmp pp_hyg_arm_loop
pp_hyg_col_adv:
    mov %r12,%rbx; jmp pp_hyg_col_loop
pp_hyg_col_pipe:
    mov -8(%rbp),%rdi; movzbq (%rdi,%rbx),%rcx
    cmp $124,%rcx; jne pp_hyg_col_adv1
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call pp_hyg_prev; mov %rax,-232(%rbp)
    movq $0,-240(%rbp)
    cmpq $0,-232(%rbp); jge 1f; movq $1,-240(%rbp)
1:  cmpq $0,-232(%rbp); jl 2f
    mov -8(%rbp),%rdi; mov -232(%rbp),%rax; movzbq (%rdi,%rax),%rcx
    cmp $40,%rcx; je 11f; cmp $44,%rcx; je 11f; cmp $61,%rcx; je 11f
    cmp $59,%rcx; je 11f; cmp $58,%rcx; je 11f; cmp $33,%rcx; je 11f
    cmp $91,%rcx; je 11f; cmp $123,%rcx; je 11f; cmp $62,%rcx; jne 2f
11: movq $1,-240(%rbp)
2:  lea 1(%rbx),%rax; cmp -16(%rbp),%rax; jae 3f
    mov -8(%rbp),%rdi; movzbq (%rdi,%rax),%rcx
    cmp $124,%rcx; je 21f; cmp $61,%rcx; jne 3f
21: movq $0,-240(%rbp)
3:  cmpq $1,-240(%rbp); jne pp_hyg_col_adv1
    lea 1(%rbx),%rax; mov %rax,-248(%rbp); movq $-1,-256(%rbp)
pp_hyg_cl_close:
    mov -248(%rbp),%rax; cmp -16(%rbp),%rax; jae pp_hyg_cl_close_done
    cmpq $0,-256(%rbp); jge pp_hyg_cl_close_done
    mov -8(%rbp),%rdi; movzbq (%rdi,%rax),%rcx
    cmp $124,%rcx; jne 1f; mov %rax,-256(%rbp)
1:  cmp $123,%rcx; je pp_hyg_cl_close_done
    cmp $59,%rcx; je pp_hyg_cl_close_done
    cmpq $0,-256(%rbp); jge pp_hyg_cl_close
    incq -248(%rbp); jmp pp_hyg_cl_close
pp_hyg_cl_close_done:
    cmp %rbx,-256(%rbp); jle pp_hyg_col_adv1
    lea 1(%rbx),%rax; cmp -256(%rbp),%rax; je pp_hyg_col_adv1
    mov -256(%rbp),%rax; inc %rax; mov %rax,-248(%rbp)
    movq $-1,-264(%rbp)
pp_hyg_cl_brace:
    mov -248(%rbp),%rax; cmp -16(%rbp),%rax; jae pp_hyg_cl_brace_done
    cmpq $0,-264(%rbp); jge pp_hyg_cl_brace_done
    mov -8(%rbp),%rdi; movzbq (%rdi,%rax),%rcx
    cmp $123,%rcx; jne 1f; mov %rax,-264(%rbp)
1:  cmp $59,%rcx; je pp_hyg_cl_brace_done
    cmpq $0,-264(%rbp); jge pp_hyg_cl_brace
    incq -248(%rbp); jmp pp_hyg_cl_brace
pp_hyg_cl_brace_done:
    cmpq $0,-264(%rbp); jl pp_hyg_col_adv1
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -264(%rbp),%rdx
    mov $123,%rcx; mov $15,%r8; call pp_balanced; mov %rax,-272(%rbp)
    lea 1(%rbx),%rax; mov %rax,pp_hyg_decl(%rip)
    mov -256(%rbp),%rax; mov %rax,pp_hyg_pstop(%rip)
    mov -264(%rbp),%rax; mov %rax,pp_hyg_active(%rip)
    mov -272(%rbp),%rax; mov %rax,pp_hyg_send(%rip)
    movq $0,-280(%rbp)
    lea 1(%rbx),%rax; mov %rax,-288(%rbp)
pp_hyg_cl_param:
    mov -288(%rbp),%rax; cmp -256(%rbp),%rax; jae pp_hyg_col_adv1
    mov -8(%rbp),%rdi; movzbq (%rdi,%rax),%rcx
    cmp $44,%rcx; jne 1f; movq $0,-280(%rbp); incq -288(%rbp); jmp pp_hyg_cl_param
1:  cmp $58,%rcx; jne 2f; movq $1,-280(%rbp); incq -288(%rbp); jmp pp_hyg_cl_param
2:  mov -8(%rbp),%rdi; mov -256(%rbp),%rsi; mov -288(%rbp),%rdx
    call pp_ident_end; mov %rax,-296(%rbp)
    cmp -288(%rbp),%rax; je pp_hyg_cl_param_adv
    cmpq $0,-280(%rbp); jne pp_hyg_cl_param_next
    mov -8(%rbp),%rdi; mov -288(%rbp),%rsi
    mov -296(%rbp),%rdx; sub -288(%rbp),%rdx
    call pp_hyg_kw; test %rax,%rax; jnz pp_hyg_cl_param_next
    mov -8(%rbp),%rdi; mov -288(%rbp),%rax; movzbq (%rdi,%rax),%rcx
    cmp $65,%rcx; jb 3f; cmp $90,%rcx; jbe pp_hyg_cl_param_next
3:  mov -288(%rbp),%rdi; mov -296(%rbp),%rsi; sub -288(%rbp),%rsi
    call pp_hyg_add
pp_hyg_cl_param_next:
    mov -296(%rbp),%rax; mov %rax,-288(%rbp); jmp pp_hyg_cl_param
pp_hyg_cl_param_adv:
    incq -288(%rbp); jmp pp_hyg_cl_param
pp_hyg_col_adv1:
    inc %rbx; jmp pp_hyg_col_loop
pp_hyg_col_ret:
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx; leave; ret
pp_hygiene: # rdi buf rsi blen rdx out rcx cap -> rax olen
    push %rbp; mov %rsp,%rbp; sub $192,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    cmpq $98304,-16(%rbp); ja pp_cap_hygbody
    mov %rdi,pp_hyg_body(%rip)
    call pp_hyg_collect
    movq $0,-40(%rbp)
    xor %rbx,%rbx
pp_hyg_emit_loop:
    cmp -16(%rbp),%rbx; jae pp_hyg_emit_ret
    mov -8(%rbp),%rdi; movzbq (%rdi,%rbx),%rcx
    cmp $34,%rcx; jne pp_hyg_emit_dollar
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rbx,%rdx
    call pp_hyg_skip_str; mov %rax,-48(%rbp)
    mov %rbx,%r12
1:  cmp -48(%rbp),%r12; jae 2f
    mov -40(%rbp),%rax; cmp -32(%rbp),%rax; jae pp_hyg_die20
    mov -8(%rbp),%rdi; movzbq (%rdi,%r12),%rcx
    mov -24(%rbp),%rax; add -40(%rbp),%rax; mov %cl,(%rax)
    incq -40(%rbp); inc %r12; jmp 1b
2:  mov -48(%rbp),%rbx; jmp pp_hyg_emit_loop
pp_hyg_emit_dollar:
    cmp $36,%rcx; jne pp_hyg_emit_ident
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; lea 1(%rbx),%rdx
    call pp_ident_end; mov %rax,-48(%rbp)
    lea 1(%rbx),%rax; cmp -48(%rbp),%rax; jne 1f
    mov -40(%rbp),%rax; cmp -32(%rbp),%rax; jae pp_hyg_die20
    mov -24(%rbp),%rax; add -40(%rbp),%rax; movb $36,(%rax)
    incq -40(%rbp); inc %rbx; jmp pp_hyg_emit_loop
1:  mov %rbx,%r12
2:  cmp -48(%rbp),%r12; jae 3f
    mov -40(%rbp),%rax; cmp -32(%rbp),%rax; jae pp_hyg_die20
    mov -8(%rbp),%rdi; movzbq (%rdi,%r12),%rcx
    mov -24(%rbp),%rax; add -40(%rbp),%rax; mov %cl,(%rax)
    incq -40(%rbp); inc %r12; jmp 2b
3:  mov -48(%rbp),%rbx; jmp pp_hyg_emit_loop
pp_hyg_emit_ident:
    cmp $48,%rcx; jb 2f; cmp $57,%rcx; jbe pp_hyg_emit_copy1
2:  cmp $224,%rcx; jne 1f
    lea 2(%rbx),%rax; cmp -16(%rbp),%rax; jae 1f
    mov -8(%rbp),%rdi; lea 1(%rbx),%rax; cmpb $167,(%rdi,%rax); jne 1f
    mov -8(%rbp),%rdi; lea 2(%rbx),%rax; movzbq (%rdi,%rax),%rcx
    cmp $166,%rcx; jb 1f; cmp $175,%rcx; jbe pp_hyg_emit_copy1
1:  mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rbx,%rdx
    call pp_ident_end; mov %rax,%r12
    cmp %rbx,%r12; je pp_hyg_emit_copy1
    movq $-1,-56(%rbp); movq $0,-64(%rbp)
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call pp_hyg_prev; mov %rax,-72(%rbp)
    cmpq $0,-72(%rbp); jl pp_hyg_emit_next
    mov -8(%rbp),%rdi; mov -72(%rbp),%rax; movzbq (%rdi,%rax),%rcx
    cmp $46,%rcx; je pp_hyg_emit_skip
    cmp $58,%rcx; jne pp_hyg_emit_next
    cmpq $1,-72(%rbp); jl pp_hyg_emit_next
    mov -8(%rbp),%rdi; mov -72(%rbp),%rax; dec %rax; cmpb $58,(%rdi,%rax)
    jne pp_hyg_emit_next
pp_hyg_emit_skip:
    movq $1,-64(%rbp)
pp_hyg_emit_next:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,-80(%rbp)
    cmp -16(%rbp),%rax; jae pp_hyg_emit_find
    mov -8(%rbp),%rdi; movzbq (%rdi,%rax),%rcx
    cmp $33,%rcx; jne 1f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -80(%rbp),%rdx; inc %rdx
    call pp_skip_ws
    cmp -16(%rbp),%rax; jae 1f
    mov -8(%rbp),%rdi; cmpb $40,(%rdi,%rax); jne 1f
    movq $1,-64(%rbp)
1:  mov -80(%rbp),%rax; cmp -16(%rbp),%rax; jae pp_hyg_emit_find
    mov -8(%rbp),%rdi; cmpb $58,(%rdi,%rax); jne pp_hyg_emit_find
    lea 1(%rax),%rax; cmp -16(%rbp),%rax; jae pp_hyg_emit_find
    mov -8(%rbp),%rdi; cmpb $58,(%rdi,%rax); jne 2f
    movq $1,-64(%rbp); jmp pp_hyg_emit_find
2:  cmpq $0,-72(%rbp); jl pp_hyg_emit_find
    mov -8(%rbp),%rdi; mov -72(%rbp),%rax; movzbq (%rdi,%rax),%rcx
    cmp $123,%rcx; je 21f; cmp $44,%rcx; jne pp_hyg_emit_find
21: movq $1,-64(%rbp)
pp_hyg_emit_find:
    cmpq $1,-64(%rbp); je pp_hyg_emit_name
    xor %r13,%r13
pp_hyg_find_loop:
    cmp pp_hyg_cnt(%rip),%r13; jae pp_hyg_emit_name
    lea pp_region+3604480(%rip),%rax
    mov %r13,%rcx; imul $56,%rcx; add %rcx,%rax; mov %rax,-88(%rbp)
    mov 8(%rax),%rcx; mov %r12,%rdx; sub %rbx,%rdx; cmp %rdx,%rcx
    jne pp_hyg_find_next
    xor %r14,%r14; movq $1,-96(%rbp)
1:  mov %r12,%rax; sub %rbx,%rax; cmp %rax,%r14; jae 2f
    mov -88(%rbp),%rax; mov (%rax),%rcx; add %r14,%rcx
    mov -8(%rbp),%rdi; movzbq (%rdi,%rcx),%rcx
    mov %rbx,%rdx; add %r14,%rdx
    mov -8(%rbp),%rdi; movzbq (%rdi,%rdx),%rdx
    cmp %rdx,%rcx; je 3f; movq $0,-96(%rbp)
3:  inc %r14; jmp 1b
2:  cmpq $1,-96(%rbp); jne pp_hyg_find_next
    movq $0,-104(%rbp)
    mov -88(%rbp),%rax; cmp 24(%rax),%rbx; jl 4f
    cmp 32(%rax),%rbx; jae 4f; movq $1,-104(%rbp)
4:  mov -88(%rbp),%rax; cmp 40(%rax),%rbx; jl 5f
    cmp 48(%rax),%rbx; jae 5f; movq $1,-104(%rbp)
5:  cmpq $1,-104(%rbp); jne pp_hyg_find_next
    cmpq $0,-56(%rbp); jge 6f; mov %r13,-56(%rbp); jmp pp_hyg_find_next
6:  lea pp_region+3604480(%rip),%rax
    mov -56(%rbp),%rcx; imul $56,%rcx; add %rcx,%rax; mov %rax,-112(%rbp)
    mov -88(%rbp),%rax; mov 24(%rax),%rcx
    mov -112(%rbp),%rax; cmp 24(%rax),%rcx; jle 7f
    mov %r13,-56(%rbp); jmp pp_hyg_find_next
7:  mov -88(%rbp),%rax; mov 24(%rax),%rcx
    mov -112(%rbp),%rax; cmp 24(%rax),%rcx; jne pp_hyg_find_next
    mov -88(%rbp),%rax; mov 48(%rax),%rcx
    mov -112(%rbp),%rax; cmp 48(%rax),%rcx; jae pp_hyg_find_next
    mov %r13,-56(%rbp)
pp_hyg_find_next:
    inc %r13; jmp pp_hyg_find_loop
pp_hyg_emit_name:
    cmpq $0,-56(%rbp); jl pp_hyg_emit_plain
    lea pp_s_hyg_pre(%rip),%r14; xor %r15,%r15
1:  movzbq (%r14,%r15),%rcx; test %rcx,%rcx; jz 2f
    mov -40(%rbp),%rax; cmp -32(%rbp),%rax; jae pp_hyg_die20
    mov -24(%rbp),%rax; add -40(%rbp),%rax; mov %cl,(%rax)
    incq -40(%rbp); inc %r15; jmp 1b
2:  lea pp_region+3604480(%rip),%rax
    mov -56(%rbp),%rcx; imul $56,%rcx; add %rcx,%rax
    mov 16(%rax),%rax; mov %rax,-120(%rbp)
    movq $0,-128(%rbp); mov %rax,%rcx
3:  cmp $10,%rcx; jl 4f; mov %rcx,%rax; xor %edx,%edx; mov $10,%r8; div %r8
    mov %rax,%rcx; incq -128(%rbp); jmp 3b
4:  movq $1,-136(%rbp); xor %rcx,%rcx
5:  cmp -128(%rbp),%rcx; jae 6f
    mov -136(%rbp),%rax; imul $10,%rax; mov %rax,-136(%rbp); inc %rcx; jmp 5b
6:  cmpq $1,-136(%rbp); jl 7f
    mov -40(%rbp),%rax; cmp -32(%rbp),%rax; jae pp_hyg_die20
    mov -120(%rbp),%rax; xor %edx,%edx; divq -136(%rbp)
    xor %edx,%edx; mov $10,%r8; div %r8
    add $48,%rdx
    mov -24(%rbp),%rax; add -40(%rbp),%rax; mov %dl,(%rax)
    incq -40(%rbp)
    mov -136(%rbp),%rax; xor %edx,%edx; mov $10,%r8; div %r8
    mov %rax,-136(%rbp); jmp 6b
7:  mov -40(%rbp),%rax; cmp -32(%rbp),%rax; jae pp_hyg_die20
    mov -24(%rbp),%rax; add -40(%rbp),%rax; movb $95,(%rax)
    incq -40(%rbp)
pp_hyg_emit_plain:
    mov %rbx,%r14
1:  cmp %r12,%r14; jae 2f
    mov -40(%rbp),%rax; cmp -32(%rbp),%rax; jae pp_hyg_die20
    mov -8(%rbp),%rdi; movzbq (%rdi,%r14),%rcx
    mov -24(%rbp),%rax; add -40(%rbp),%rax; mov %cl,(%rax)
    incq -40(%rbp); inc %r14; jmp 1b
2:  mov %r12,%rbx; jmp pp_hyg_emit_loop
pp_hyg_emit_copy1:
    mov -40(%rbp),%rax; cmp -32(%rbp),%rax; jae pp_hyg_die20
    mov -8(%rbp),%rdi; movzbq (%rdi,%rbx),%rcx
    mov -24(%rbp),%rax; add -40(%rbp),%rax; mov %cl,(%rax)
    incq -40(%rbp); inc %rbx; jmp pp_hyg_emit_loop
pp_hyg_emit_ret:
    mov -40(%rbp),%rax
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx; leave; ret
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
    mov (%r13),%rdi; mov 8(%r13),%rsi
    lea pp_region+3637248(%rip),%rdx; mov $98304,%rcx
    call pp_hygiene
    lea pp_region+3637248(%rip),%rcx; mov %rcx,(%r13); mov %rax,8(%r13)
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
    cmpq $4096,pp_const_n(%rip); jae pp_cap_const
    lea pp_region+3801088(%rip),%r13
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
    cmpq $256,pp_cfn_n(%rip); jae pp_cap_cfn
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
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx
    call pp_register_priv_once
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
    PPKW3 priv; test %rax,%rax; jnz pp_der_field_vis
    mov -8(%rbp),%rdi; mov %r15,%rsi; mov -40(%rbp),%rdx; sub %r15,%rdx
    PPKW3 priv_pkg; test %rax,%rax; jz pp_der_field_name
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
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx
    call pp_register_priv_once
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
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 link_name; test %rax,%rax; jnz pp_attr_link
    jmp pp_attr_die
pp_attr_link: # LC3: #[link_name = "sym"] pass through normalized
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%r13
    cmp -24(%rbp),%r13; jae pp_attr_die
    mov -8(%rbp),%rdi; cmpb $61,(%rdi,%r13); jne pp_attr_die
    lea 1(%r13),%rdx; mov -8(%rbp),%rdi; mov -24(%rbp),%rsi
    call pp_skip_ws; mov %rax,%r13
    cmp -24(%rbp),%r13; jae pp_attr_die
    mov -8(%rbp),%rdi; cmpb $34,(%rdi,%r13); jne pp_attr_die
    mov %r13,%r14; inc %r13
1:  cmp -24(%rbp),%r13; jae pp_attr_die
    mov -8(%rbp),%rdi; movzbq (%rdi,%r13),%rax; inc %r13
    cmp $10,%rax; je pp_attr_die
    cmp $34,%rax; jne 1b
    mov %r13,%r15
    lea pp_s_link_attr(%rip),%rdi; call pp_out_s
    mov -8(%rbp),%rdi; mov %r14,%rsi; mov %r15,%rdx; sub %r14,%rdx
    call pp_out_n
    lea pp_s_link_close(%rip),%rdi; call pp_out_s
    mov %r15,%r13; jmp pp_attr_close
pp_is_link_attr: # rdi buf rsi i rdx end -> rax 1/0
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    push %rbx; push %r12; push %r13
    mov %rdi,-8(%rbp); mov %rdx,-16(%rbp)
    lea 1(%rsi),%rdx; call pp_skip_ws; mov %rax,%rbx
    cmp -16(%rbp),%rbx; jae 9f
    mov -8(%rbp),%rdi; cmpb $91,(%rdi,%rbx); jne 9f
    lea 1(%rbx),%rdx; mov -8(%rbp),%rdi; mov -16(%rbp),%rsi
    call pp_skip_ws; mov %rax,%rbx
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rbx,%rdx
    call pp_ident_end; mov %rax,%r12
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 link_name
    pop %r13; pop %r12; pop %rbx; leave; ret
9:  xor %eax,%eax
    pop %r13; pop %r12; pop %rbx; leave; ret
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
# R10/R23: hard-reserved names cannot be binding names; contextual
# keywords + arg/argc stay usable as names (see LANGUAGE.md).
pp_is_reserved: # rdi buf rsi off rdx len -> rax 1/0
    push %rbx; push %r12; push %r13
    mov %rdi,%rbx; mov %rsi,%r12; mov %rdx,%r13
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 let; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 return; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 if; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 else; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 while; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 true; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 false; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 mut; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 struct; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 match; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 impl; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 for; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 unsafe; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 const; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 break; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 continue; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 async; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 pub; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 priv_pkg; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 macro_rules; test %rax,%rax; jnz pp_res_yes

    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 use; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 mod; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 static; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 i64; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 bool; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 f64; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 f32; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 char; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 option; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 result; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 future; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 task; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 self_t; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 panic; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 catch_unwind; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 block_on; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 spawn_task; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 ready_task; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 sleep_task; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 yield_task; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 cancel_task; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 select2; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 select3; test %rax,%rax; jnz pp_res_yes
    mov %rbx,%rdi; mov %r12,%rsi; mov %r13,%rdx; PPKW3 select4; test %rax,%rax; jnz pp_res_yes
    xor %rax,%rax; jmp pp_res_ret
pp_res_yes: mov $1,%rax
pp_res_ret: pop %r13; pop %r12; pop %rbx; ret
pp_res_s0: .asciz "i8"
pp_res_s0_bl: .asciz "songkhya8"
pp_res_s0_bn: .asciz "সংখ্যা৮"
pp_res_s1: .asciz "i16"
pp_res_s1_bl: .asciz "songkhya16"
pp_res_s1_bn: .asciz "সংখ্যা১৬"
pp_res_s2: .asciz "i32"
pp_res_s2_bl: .asciz "songkhya32"
pp_res_s2_bn: .asciz "সংখ্যা৩২"
pp_res_s3: .asciz "u8"
pp_res_s3_bl: .asciz "osongkhya8"
pp_res_s3_bn: .asciz "অসংখ্যা৮"
pp_res_s4: .asciz "u16"
pp_res_s4_bl: .asciz "osongkhya16"
pp_res_s4_bn: .asciz "অসংখ্যা১৬"
pp_res_s5: .asciz "u32"
pp_res_s5_bl: .asciz "osongkhya32"
pp_res_s5_bn: .asciz "অসংখ্যা৩২"
pp_res_s6: .asciz "u64"
pp_res_s6_bl: .asciz "osongkhya64"
pp_res_s6_bn: .asciz "অসংখ্যা৬৪"
pp_res_s7: .asciz "usize"
pp_res_s7_bl: .asciz "akarsongkhya"
pp_res_s7_bn: .asciz "আকারসংখ্যা"
pp_res_s8: .asciz "isize"
pp_res_s8_bl: .asciz "chinhoakarsongkhya"
pp_res_s8_bn: .asciz "চিহ্নআকারসংখ্যা"
pp_res_s9: .asciz "i64x4"
pp_res_s9_bl: .asciz "i64x4"
pp_res_s9_bn: .asciz "i64x4"
pp_res_s10: .asciz "f64x2"
pp_res_s10_bl: .asciz "f64x2"
pp_res_s10_bn: .asciz "f64x2"
pp_prev_word: # rdi buf rsi i -> rax start, pp_pw_end=end
    mov %rsi,%rax
1:  test %rax,%rax; jz 2f
    movzbq -1(%rdi,%rax),%rcx
    cmp $32,%rcx; je 11f; cmp $9,%rcx; je 11f
    cmp $10,%rcx; je 11f; cmp $13,%rcx; je 11f; jmp 2f
11: dec %rax; jmp 1b
2:  mov %rax,pp_pw_end(%rip)
3:  test %rax,%rax; jz 9f
    movzbq -1(%rdi,%rax),%rcx
    cmp $128,%rcx; jae 31f
    cmp $65,%rcx; jb 32f; cmp $90,%rcx; jbe 31f
32: cmp $97,%rcx; jb 33f; cmp $122,%rcx; jbe 31f
33: cmp $48,%rcx; jb 34f; cmp $57,%rcx; jbe 31f
34: cmp $95,%rcx; jne 9f
31: dec %rax; jmp 3b
9:  ret
pp_reserved_die: # rdi buf rsi off rdx len; prints and exits 1
    mov %rsi,pp_res_off(%rip); mov %rdx,pp_res_len(%rip)
    mov %rdi,pp_buf(%rip); mov %rsi,pp_i(%rip)
    lea s_errat(%rip),%rsi; call wr2
    movq $-1,diag_fid(%rip); movq $0,diag_segstart(%rip)
    mov $1,%rbx; mov $1,%r12
    mov pp_i(%rip),%rax; xor %rcx,%rcx
61: cmp seg_count(%rip),%rcx; jae 69f
    lea seg_tab(%rip),%rdx; mov %rcx,%r8; imul $24,%r8; add %r8,%rdx
    cmp %rax,(%rdx); ja 62f
    cmp %rax,8(%rdx); jbe 62f
    mov 16(%rdx),%r8; mov %r8,diag_fid(%rip)
    mov (%rdx),%r8; mov %r8,diag_segstart(%rip)
    lea seg_line_tab(%rip),%rdx; mov %rcx,%r8; shl $4,%r8; add %r8,%rdx
    mov (%rdx),%rbx; mov 8(%rdx),%r12
    jmp 69f
62: inc %rcx; jmp 61b
69: mov pp_buf(%rip),%rsi; add diag_segstart(%rip),%rsi
    cmpq $0,diag_fid(%rip); jge 1f
    mov pp_buf(%rip),%rsi; add pp_seg_base(%rip),%rsi
1:  mov pp_buf(%rip),%rcx; add pp_i(%rip),%rcx
2:  cmp %rcx,%rsi; jae 4f; movzbq (%rsi),%rax
    cmp $10,%rax; jne 3f; inc %rbx; mov $1,%r12; inc %rsi; jmp 2b
3:  mov %rax,%rdx; and $192,%rdx; cmp $128,%rdx; je 31f; inc %r12
31: inc %rsi; jmp 2b
4:  cmpq $0,diag_fid(%rip); jl 5f
    cmpq $256,diag_fid(%rip); jae 5f
    lea file_path_tab(%rip),%rax; mov diag_fid(%rip),%rcx; shl $4,%rcx; add %rcx,%rax
    cmpq $0,8(%rax); je 5f
    lea file_path_arena(%rip),%rsi; add (%rax),%rsi
    mov 8(%rax),%rdx; mov $1,%rax; mov $2,%rdi; syscall
    lea s_colon2(%rip),%rsi; call wr2
5:  mov %rbx,%rax; call wr2num; lea s_colon2(%rip),%rsi; call wr2
    mov %r12,%rax; call wr2num; lea s_nl(%rip),%rsi; call wr2
    lea s_en(%rip),%rsi; call wr2
    lea m_pp_res_en_pre(%rip),%rsi; call wr2; call pp_res_name
    lea m_pp_res_en_post(%rip),%rsi; call wr2; lea s_nl(%rip),%rsi; call wr2
    lea s_bn(%rip),%rsi; call wr2
    lea m_pp_res_bn_pre(%rip),%rsi; call wr2; call pp_res_name
    lea m_pp_res_bn_post(%rip),%rsi; call wr2; lea s_nl(%rip),%rsi; call wr2
    lea s_bl(%rip),%rsi; call wr2
    lea m_pp_res_bl_pre(%rip),%rsi; call wr2; call pp_res_name
    lea m_pp_res_bl_post(%rip),%rsi; call wr2; lea s_nl(%rip),%rsi; call wr2
    mov $60,%rax; mov $1,%rdi; syscall
pp_res_name:
    mov pp_buf(%rip),%rsi; add pp_res_off(%rip),%rsi
    mov pp_res_len(%rip),%rdx; mov $1,%rax; mov $2,%rdi; syscall; ret
# pp_reserved_check rdi buf rsi i rdx e rcx end
pp_reserved_check:
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,-8(%rbp); mov %rsi,%rbx; mov %rdx,%r12; mov %rcx,-16(%rbp)
    mov %rdi,%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_is_reserved; test %rax,%rax; jz pp_rc_field
    cmpq $4,pp_prev(%rip); jne pp_rc_colon
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call pp_prev_word
    mov %rax,%r13; mov pp_pw_end(%rip),%r14; sub %r13,%r14
    movq $0,-24(%rbp)
    .macro PPRCBIND name
    mov -8(%rbp),%rdi; mov %r13,%rsi; mov %r14,%rdx
    PPKW3 \name; test %rax,%rax; jz 1f; movq $1,-24(%rbp)
1:
    .endm
    PPRCBIND let; PPRCBIND fn; PPRCBIND struct; PPRCBIND enum
    PPRCBIND trait; PPRCBIND macro; PPRCBIND macro_rules; PPRCBIND type
    mov -8(%rbp),%rdi; mov %r13,%rsi; mov %r14,%rdx
    PPKW3 mut; test %rax,%rax; jz pp_rc_bind_done
    mov -8(%rbp),%rdi; mov %r13,%rsi; call pp_prev_word
    mov %rax,%r13; mov pp_pw_end(%rip),%r14; sub %r13,%r14
    mov -8(%rbp),%rdi; mov %r13,%rsi; mov %r14,%rdx
    PPKW3 let; test %rax,%rax; jz pp_rc_bind_done
    movq $1,-24(%rbp)
pp_rc_bind_done:
    cmpq $0,-24(%rbp); je pp_rc_colon
    .macro PPRCCONS name
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 \name; test %rax,%rax; jnz pp_rc_colon
    .endm
    PPRCCONS some; PPRCCONS none
    .macro PPRCCONS2 name
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 \name; test %rax,%rax; jz 1f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; cmp -16(%rbp),%rax; jae 1f
    mov -8(%rbp),%rdi; cmpb $40,(%rdi,%rax); je pp_rc_colon
1:
    .endm
    PPRCCONS2 ok; PPRCCONS2 err
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 mut; test %rax,%rax; jz pp_rc_die
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; cmp -16(%rbp),%rax; jae pp_rc_die
    mov -8(%rbp),%rdi; movzbq (%rdi,%rax),%rcx
    cmp $128,%rcx; jae pp_rc_colon
    cmp $65,%rcx; jb 1f; cmp $90,%rcx; jbe pp_rc_colon
1:  cmp $97,%rcx; jb 2f; cmp $122,%rcx; jbe pp_rc_colon
2:  cmp $95,%rcx; je pp_rc_colon
    jmp pp_rc_die
pp_rc_colon:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%r13
    cmp -16(%rbp),%r13; jae pp_rc_field
    mov -8(%rbp),%rdi; cmpb $58,(%rdi,%r13); jne pp_rc_field
    lea 1(%r13),%rax; cmp -16(%rbp),%rax; jae 1f
    cmpb $58,(%rdi,%rax); je pp_rc_field
1:  mov %rbx,%r14
2:  test %r14,%r14; jz pp_rc_field
    mov -8(%rbp),%rdi; movzbq -1(%rdi,%r14),%rcx
    cmp $32,%rcx; je 21f; cmp $9,%rcx; je 21f
    cmp $10,%rcx; je 21f; cmp $13,%rcx; je 21f; jmp 3f
21: dec %r14; jmp 2b
3:  test %r14,%r14; jz pp_rc_field
    mov -8(%rbp),%rdi; movzbq -1(%rdi,%r14),%rcx
    cmp $40,%rcx; je pp_rc_die
    cmp $44,%rcx; je pp_rc_die
    cmp $123,%rcx; je pp_rc_die
    cmp $124,%rcx; je pp_rc_die
    cmp $60,%rcx; je pp_rc_die
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call pp_prev_word
    mov %rax,%r13; mov pp_pw_end(%rip),%r14; sub %r13,%r14
    mov -8(%rbp),%rdi; mov %r13,%rsi; mov %r14,%rdx
    PPKW3 mut; test %rax,%rax; jnz pp_rc_die
    jmp pp_rc_field
pp_rc_die:
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_reserved_die
pp_rc_field:
    cmpq $0,pp_paren(%rip); jne pp_rc_ret
    movq $0,-24(%rbp)
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 self_kw; test %rax,%rax; jz 1f; movq $1,-24(%rbp)
1:  mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 len; test %rax,%rax; jz 2f; movq $1,-24(%rbp)
2:  cmpq $0,-24(%rbp); je pp_rc_ret
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%r13
    cmp -16(%rbp),%r13; jae pp_rc_ret
    mov -8(%rbp),%rdi; cmpb $58,(%rdi,%r13); jne pp_rc_ret
    lea 1(%r13),%rax; cmp -16(%rbp),%rax; jae 3f
    cmpb $58,(%rdi,%rax); je pp_rc_ret
3:  mov %rbx,%r14
4:  test %r14,%r14; jz pp_rc_ret
    mov -8(%rbp),%rdi; movzbq -1(%rdi,%r14),%rcx
    cmp $32,%rcx; je 41f; cmp $9,%rcx; je 41f
    cmp $10,%rcx; je 41f; cmp $13,%rcx; je 41f; jmp 5f
41: dec %r14; jmp 4b
5:  test %r14,%r14; jz pp_rc_ret
    mov -8(%rbp),%rdi; movzbq -1(%rdi,%r14),%rcx
    cmp $123,%rcx; je pp_rc_die
    cmp $44,%rcx; je pp_rc_die
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call pp_prev_word
    mov %rax,%r13; mov pp_pw_end(%rip),%r14; sub %r13,%r14
    mov -8(%rbp),%rdi; mov %r13,%rsi; mov %r14,%rdx
    PPKW3 pub; test %rax,%rax; jnz pp_rc_die
    mov -8(%rbp),%rdi; mov %r13,%rsi; mov %r14,%rdx
    PPKW3 priv; test %rax,%rax; jnz pp_rc_die
    mov -8(%rbp),%rdi; mov %r13,%rsi; mov %r14,%rdx
    PPKW3 priv_pkg; test %rax,%rax; jnz pp_rc_die
pp_rc_ret:
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx
    leave; ret

# R6 static mut: table pp_region+3735552, 512 x 32B (name,len,type,val)
pp_find_static: # rdi buf rsi off rdx len -> rax idx or -1
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,%rbx; mov %rsi,%r12; mov %rdx,%r13; xor %r14,%r14
1:  cmp pp_static_n(%rip),%r14; jae 9f
    lea pp_region+3735552(%rip),%r15; mov %r14,%rax; shl $5,%rax; add %rax,%r15
    cmp %r13,8(%r15); jne 3f
    xor %rcx,%rcx
2:  cmp %r13,%rcx; jae 8f
    mov (%r15),%rax; movzbq (%rax,%rcx),%rax
    lea (%rbx,%r12),%rdx; movzbq (%rdx,%rcx),%rdx
    cmp %rdx,%rax; jne 3f
    inc %rcx; jmp 2b
8:  mov %r14,%rax; jmp pp_fs_ret
3:  inc %r14; jmp 1b
9:  mov $-1,%rax
pp_fs_ret:
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx; ret
pp_static_item: # rdi buf rsi i(after static kw) rdx end -> rax ni
    push %rbp; mov %rsp,%rbp; sub $96,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rdi,pp_buf(%rip); mov %rsi,pp_i(%rip); movq $0,pp_seg_base(%rip)
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov -16(%rbp),%rdx
    call pp_skip_ws; mov %rax,%rbx
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %rbx,%rdx
    call pp_ident_end; mov %rax,%r12
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 mut; test %rax,%rax; jz pp_static_die
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%rbx
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %rbx,%rdx
    call pp_ident_end; mov %rax,%r12
    cmp %rbx,%r12; je pp_static_die
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_is_reserved; test %rax,%rax; jz 1f
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_reserved_die
1:  mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_find_static; cmp $0,%rax; jge pp_static_die
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_find_const; cmp $0,%rax; jge pp_static_die
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%r13
    cmp -24(%rbp),%r13; jae pp_static_die
    mov -8(%rbp),%rdi; cmpb $58,(%rdi,%r13); jne pp_static_die
    lea 1(%r13),%rdx; mov -8(%rbp),%rdi; mov -24(%rbp),%rsi
    call pp_skip_ws; mov %rax,%r13
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r13,%rdx
    call pp_ident_end; mov %rax,%r14
    mov -8(%rbp),%rdi; mov %r13,%rsi; mov %r14,%rdx; sub %r13,%rdx
    call pp_scalar_type; mov %rax,-32(%rbp)
    cmp $0,%rax; je pp_static_die; cmp $3,%rax; je pp_static_die
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r14,%rdx
    call pp_skip_ws; mov %rax,%r13
    cmp -24(%rbp),%r13; jae pp_static_die
    mov -8(%rbp),%rdi; cmpb $61,(%rdi,%r13); jne pp_static_die
    lea 1(%r13),%rax; mov %rax,pp_ce_pos(%rip)
    mov -8(%rbp),%rax; mov %rax,pp_ce_buf(%rip)
    mov -24(%rbp),%rax; mov %rax,pp_ce_end(%rip)
    movq $0,pp_validate(%rip)
    mov $1,%rdi; call ce_expr; mov %rax,%r15
    mov -32(%rbp),%rax; cmp pp_ce_type(%rip),%rax; jne pp_static_die
    call ce_peek; cmp $59,%rax; jne pp_static_die
    incq pp_ce_pos(%rip)
    cmpq $512,pp_static_n(%rip); jae pp_cap_static
    mov pp_static_n(%rip),%rax; mov %rax,-40(%rbp)
    lea pp_region+3735552(%rip),%r13; shl $5,%rax; add %rax,%r13
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_arena_put; mov %rax,(%r13)
    mov %r12,%rax; sub %rbx,%rax; mov %rax,8(%r13)
    mov -32(%rbp),%rax; mov %rax,16(%r13)
    mov %r15,24(%r13)
    incq pp_static_n(%rip)
    lea pp_s_static_pre(%rip),%rdi; call pp_out_s
    mov -40(%rbp),%rdi; call pp_out_num
    lea pp_s_static_ptr1(%rip),%rdi; call pp_out_s
    mov -40(%rbp),%rdi; add $16,%rdi; call pp_out_num
    lea pp_s_static_ptr2(%rip),%rdi; call pp_out_s
    mov %r15,%rdi; call pp_out_num
    lea pp_s_static_ptr3(%rip),%rdi; call pp_out_s
    lea pp_s_static_pre(%rip),%rdi; call pp_out_s
    mov -40(%rbp),%rdi; call pp_out_num
    cmpq $2,-32(%rbp); je 2f
    lea pp_s_static_get1(%rip),%rdi; call pp_out_s; jmp 3f
2:  lea pp_s_static_getb(%rip),%rdi; call pp_out_s
3:  mov -40(%rbp),%rdi; call pp_out_num
    cmpq $2,-32(%rbp); je 4f
    lea pp_s_static_get2(%rip),%rdi; call pp_out_s; jmp 5f
4:  lea pp_s_static_get2b(%rip),%rdi; call pp_out_s
5:  lea pp_s_static_pre(%rip),%rdi; call pp_out_s
    mov -40(%rbp),%rdi; call pp_out_num
    cmpq $2,-32(%rbp); je 6f
    lea pp_s_static_set1(%rip),%rdi; call pp_out_s
    mov -40(%rbp),%rdi; call pp_out_num
    lea pp_s_static_set2(%rip),%rdi; call pp_out_s; jmp 7f
6:  lea pp_s_static_setb1(%rip),%rdi; call pp_out_s
    mov -40(%rbp),%rdi; call pp_out_num
    lea pp_s_static_setb2(%rip),%rdi; call pp_out_s
    mov -40(%rbp),%rdi; call pp_out_num
    lea pp_s_static_setb3(%rip),%rdi; call pp_out_s
7:  mov pp_ce_pos(%rip),%rax; jmp pp_static_ret
pp_static_die:
    mov -8(%rbp),%rax; mov %rax,pp_buf(%rip)
    mov -16(%rbp),%rax; mov %rax,pp_i(%rip); movq $0,pp_seg_base(%rip)
    mov $22,%rdi; call pp_die
pp_static_ret:
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx
    leave; ret
# LC9 extern statics (seed mirror of stage1 pp_extern_item)
pp_ext_type_class: # rdi buf rsi ts rdx te -> rax class/0
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    cmp %rdx,%rsi; jae 1f
    cmpb $42,(%rdi,%rsi); jne 1f; mov $1,%rax; leave; ret
1:  .macro PPEXT name, cls
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi
    mov -24(%rbp),%rdx; sub -16(%rbp),%rdx
    PPKW3 \name; test %rax,%rax; jz 1f; mov $\cls,%rax; leave; ret
1:
    .endm
    PPEXT i64, 1
    PPEXT u64, 1
    PPEXT usize, 1
    PPEXT isize, 1
    PPEXT bool, 2
    PPEXT f64, 3
    PPEXT f32, 4
    PPEXT i8, 5
    PPEXT c_char, 5
    PPEXT u8, 6
    PPEXT i16, 7
    PPEXT u16, 8
    PPEXT i32, 9
    PPEXT u32, 10
    PPEXT char, 10
    xor %eax,%eax; leave; ret
pp_ext_bytes: # rdi class -> rax
    cmp $5,%rdi; je 1f; cmp $6,%rdi; je 1f
    cmp $7,%rdi; je 2f; cmp $8,%rdi; je 2f
    cmp $9,%rdi; je 4f; cmp $10,%rdi; je 4f; cmp $4,%rdi; je 4f
    mov $8,%rax; ret
1:  mov $1,%rax; ret
2:  mov $2,%rax; ret
4:  mov $4,%rax; ret
pp_ext_combine: # rdi idx rsi nbytes; emit (load8(..)+..)
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx; push %r12
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    mov $40,%rdi; call pp_out_c
    xor %rbx,%rbx; movq $1,-24(%rbp)
1:  cmp -16(%rbp),%rbx; jae 2f
    test %rbx,%rbx; jz 11f
    lea pp_ext_s_plus(%rip),%rdi; call pp_out_s
11: lea pp_ext_s_load8(%rip),%rdi; call pp_out_s
    mov -8(%rbp),%rdi; call pp_out_num
    lea pp_ext_s_ptr_comma(%rip),%rdi; call pp_out_s
    mov %rbx,%rdi; call pp_out_num
    mov $41,%rdi; call pp_out_c
    cmpq $1,-24(%rbp); jbe 12f
    lea pp_ext_s_mul(%rip),%rdi; call pp_out_s
    mov -24(%rbp),%rdi; call pp_out_num
12: mov -24(%rbp),%rax; imul $256,%rax; mov %rax,-24(%rbp)
    inc %rbx; jmp 1b
2:  mov $41,%rdi; call pp_out_c
    pop %r12; pop %rbx; leave; ret
pp_ext_store_bytes: # rdi idx rsi nbytes; store8 per byte of x
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    xor %rbx,%rbx; movq $1,-24(%rbp)
1:  cmp -16(%rbp),%rbx; jae 2f
    lea pp_ext_s_store8(%rip),%rdi; call pp_out_s
    mov -8(%rbp),%rdi; call pp_out_num
    lea pp_ext_s_ptr_comma(%rip),%rdi; call pp_out_s
    mov %rbx,%rdi; call pp_out_num
    cmpq $1,-24(%rbp); jne 11f
    lea pp_ext_s_xmod(%rip),%rdi; call pp_out_s; jmp 12f
11: lea pp_ext_s_xdiv(%rip),%rdi; call pp_out_s
    mov -24(%rbp),%rdi; call pp_out_num
    lea pp_ext_s_modclose(%rip),%rdi; call pp_out_s
12: mov -24(%rbp),%rax; imul $256,%rax; mov %rax,-24(%rbp)
    inc %rbx; jmp 1b
2:  pop %rbx; leave; ret
pp_ext_die22:
    mov $22,%rdi; jmp pp_die
pp_ext_static_decl: # rdi buf rsi ds rdx de rcx sym_s r8 sym_e
    push %rbp; mov %rsp,%rbp; sub $160,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp); mov %r8,-40(%rbp)
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov -16(%rbp),%rdx
    call pp_skip_ws; mov %rax,%rbx
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %rbx,%rdx
    call pp_ident_end; mov %rax,%r12
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 static; test %rax,%rax; jz pp_ext_die22
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%rbx
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %rbx,%rdx
    call pp_ident_end; mov %rax,%r12
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 mut; test %rax,%rax; jz 1f
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%rbx
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %rbx,%rdx
    call pp_ident_end; mov %rax,%r12
1:  cmp %rbx,%r12; je pp_ext_die22
    mov %rbx,-48(%rbp); mov %r12,-56(%rbp)
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_is_reserved; test %rax,%rax; jz 2f
    mov -8(%rbp),%rdi; mov -48(%rbp),%rsi
    mov -56(%rbp),%rdx; sub -48(%rbp),%rdx; call pp_reserved_die
2:  mov -8(%rbp),%rdi; mov -48(%rbp),%rsi
    mov -56(%rbp),%rdx; sub -48(%rbp),%rdx
    call pp_find_static; cmp $0,%rax; jge pp_ext_die22
    mov -8(%rbp),%rdi; mov -48(%rbp),%rsi
    mov -56(%rbp),%rdx; sub -48(%rbp),%rdx
    call pp_find_const; cmp $0,%rax; jge pp_ext_die22
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov -56(%rbp),%rdx
    call pp_skip_ws; mov %rax,%r13
    cmp -24(%rbp),%r13; jae pp_ext_die22
    mov -8(%rbp),%rdi; cmpb $58,(%rdi,%r13); jne pp_ext_die22
    lea 1(%r13),%rdx; mov -8(%rbp),%rdi; mov -24(%rbp),%rsi
    call pp_skip_ws; mov %rax,-64(%rbp)
    mov -24(%rbp),%rax; mov %rax,-72(%rbp)
3:  cmp -64(%rbp),%rax; jbe 4f
    mov -8(%rbp),%rdi; movzbq -1(%rdi,%rax),%rcx
    cmp $32,%rcx; je 31f; cmp $9,%rcx; je 31f
    cmp $10,%rcx; je 31f; cmp $13,%rcx; jne 4f
31: dec %rax; mov %rax,-72(%rbp); jmp 3b
4:  mov -72(%rbp),%rax; cmp -64(%rbp),%rax; jbe pp_ext_die22
    mov -8(%rbp),%rdi; mov -64(%rbp),%rsi; mov -72(%rbp),%rdx
    call pp_ext_type_class; mov %rax,-80(%rbp)
    test %rax,%rax; jz pp_ext_die22
    cmpq $512,pp_static_n(%rip); jae pp_cap_static
    mov pp_static_n(%rip),%rax; mov %rax,-88(%rbp)
    lea pp_region+3735552(%rip),%r13; shl $5,%rax; add %rax,%r13
    mov -8(%rbp),%rdi; mov -48(%rbp),%rsi
    mov -56(%rbp),%rdx; sub -48(%rbp),%rdx
    call pp_arena_put; mov %rax,(%r13)
    mov -56(%rbp),%rax; sub -48(%rbp),%rax; mov %rax,8(%r13)
    movq $1,16(%r13); cmpq $2,-80(%rbp); jne 5f; movq $2,16(%r13)
5:  movq $0,24(%r13)
    incq pp_static_n(%rip)
    # _ptr
    lea pp_s_static_pre(%rip),%rdi; call pp_out_s
    mov -88(%rbp),%rdi; call pp_out_num
    lea pp_ext_s_ptrfn(%rip),%rdi; call pp_out_s
    cmpq $0,-32(%rbp); jl 6f
    mov -8(%rbp),%rdi; mov -32(%rbp),%rsi
    mov -40(%rbp),%rdx; sub -32(%rbp),%rdx; call pp_out_n; jmp 7f
6:  mov -8(%rbp),%rdi; mov -48(%rbp),%rsi
    mov -56(%rbp),%rdx; sub -48(%rbp),%rdx; call pp_out_n
7:  lea pp_ext_s_close_nl(%rip),%rdi; call pp_out_s
    # _get
    lea pp_s_static_pre(%rip),%rdi; call pp_out_s
    mov -88(%rbp),%rdi; call pp_out_num
    lea pp_ext_s_getfn(%rip),%rdi; call pp_out_s
    mov -8(%rbp),%rdi; mov -64(%rbp),%rsi
    mov -72(%rbp),%rdx; sub -64(%rbp),%rdx; call pp_out_n
    lea pp_ext_s_ret(%rip),%rdi; call pp_out_s
    cmpq $1,-80(%rbp); je pp_ext_get1
    cmpq $2,-80(%rbp); je pp_ext_get2
    cmpq $3,-80(%rbp); je pp_ext_get3
    cmpq $4,-80(%rbp); je pp_ext_get4
    lea pp_ext_s_cast(%rip),%rdi; call pp_out_s
    mov -8(%rbp),%rdi; mov -64(%rbp),%rsi
    mov -72(%rbp),%rdx; sub -64(%rbp),%rdx; call pp_out_n
    lea pp_ext_s_castopen(%rip),%rdi; call pp_out_s
    mov -80(%rbp),%rdi; call pp_ext_bytes; mov %rax,%rsi
    mov -88(%rbp),%rdi; call pp_ext_combine
    mov $41,%rdi; call pp_out_c; jmp pp_ext_get_done
pp_ext_get1:
    lea pp_ext_s_cast(%rip),%rdi; call pp_out_s
    mov -8(%rbp),%rdi; mov -64(%rbp),%rsi
    mov -72(%rbp),%rdx; sub -64(%rbp),%rdx; call pp_out_n
    lea pp_ext_s_load64(%rip),%rdi; call pp_out_s
    mov -88(%rbp),%rdi; call pp_out_num
    lea pp_ext_s_ptr0close(%rip),%rdi; call pp_out_s
    jmp pp_ext_get_done
pp_ext_get2:
    lea pp_ext_s_load8(%rip),%rdi; call pp_out_s
    mov -88(%rbp),%rdi; call pp_out_num
    lea pp_ext_s_ptr0ne(%rip),%rdi; call pp_out_s
    jmp pp_ext_get_done
pp_ext_get3:
    lea pp_ext_s_bits64(%rip),%rdi; call pp_out_s
    mov -88(%rbp),%rdi; call pp_out_num
    lea pp_ext_s_ptr0close(%rip),%rdi; call pp_out_s
    jmp pp_ext_get_done
pp_ext_get4:
    lea pp_ext_s_bits32(%rip),%rdi; call pp_out_s
    mov -88(%rbp),%rdi; mov $4,%rsi; call pp_ext_combine
    mov $41,%rdi; call pp_out_c
pp_ext_get_done:
    lea pp_ext_s_semi_close(%rip),%rdi; call pp_out_s
    # _set
    lea pp_s_static_pre(%rip),%rdi; call pp_out_s
    mov -88(%rbp),%rdi; call pp_out_num
    lea pp_ext_s_setfn(%rip),%rdi; call pp_out_s
    mov -8(%rbp),%rdi; mov -64(%rbp),%rsi
    mov -72(%rbp),%rdx; sub -64(%rbp),%rdx; call pp_out_n
    lea pp_ext_s_setbody(%rip),%rdi; call pp_out_s
    cmpq $1,-80(%rbp); je pp_ext_set1
    cmpq $2,-80(%rbp); je pp_ext_set2
    cmpq $3,-80(%rbp); je pp_ext_set3
    cmpq $4,-80(%rbp); je pp_ext_set4
    lea pp_ext_s_setcast(%rip),%rdi; call pp_out_s
    mov -80(%rbp),%rdi; call pp_ext_bytes
    mov %rax,%rcx; mov $1,%rax
8:  test %rcx,%rcx; jz 81f; imul $256,%rax; dec %rcx; jmp 8b
81: mov %rax,%rdi; call pp_out_num
    lea pp_ext_s_setadj(%rip),%rdi; call pp_out_s
    mov -80(%rbp),%rdi; call pp_ext_bytes; mov %rax,%rsi
    mov -88(%rbp),%rdi; call pp_ext_store_bytes
    jmp pp_ext_set_done
pp_ext_set1:
    lea pp_ext_s_store64(%rip),%rdi; call pp_out_s
    mov -88(%rbp),%rdi; call pp_out_num
    lea pp_ext_s_set1tail(%rip),%rdi; call pp_out_s
    jmp pp_ext_set_done
pp_ext_set2:
    lea pp_ext_s_setbool1(%rip),%rdi; call pp_out_s
    mov -88(%rbp),%rdi; call pp_out_num
    lea pp_ext_s_setbool2(%rip),%rdi; call pp_out_s
    mov -88(%rbp),%rdi; call pp_out_num
    lea pp_ext_s_setbool3(%rip),%rdi; call pp_out_s
    jmp pp_ext_set_done
pp_ext_set3:
    lea pp_ext_s_store64(%rip),%rdi; call pp_out_s
    mov -88(%rbp),%rdi; call pp_out_num
    lea pp_ext_s_set3tail(%rip),%rdi; call pp_out_s
    jmp pp_ext_set_done
pp_ext_set4:
    lea pp_ext_s_setf32(%rip),%rdi; call pp_out_s
    mov -88(%rbp),%rdi; mov $4,%rsi; call pp_ext_store_bytes
pp_ext_set_done:
    lea pp_ext_s_ret0(%rip),%rdi; call pp_out_s
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx
    leave; ret
pp_ext_link_attr: # rdi buf rsi i rdx end -> rax after or i; sym globals
    push %rbp; mov %rsp,%rbp; sub $80,%rsp
    push %rbx; push %r12; push %r13
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    movq $-1,pp_ext_sym_s(%rip); movq $-1,pp_ext_sym_e(%rip)
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov -16(%rbp),%rdx
    call pp_skip_ws; mov %rax,%rbx
    lea 1(%rbx),%rax; cmp -24(%rbp),%rax; jae pp_ext_la_no
    mov -8(%rbp),%rdi; cmpb $35,(%rdi,%rbx); jne pp_ext_la_no
    cmpb $91,1(%rdi,%rbx); jne pp_ext_la_no
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov -24(%rbp),%rdx
    call pp_is_link_attr; test %rax,%rax; jz pp_ext_la_no
    lea 2(%rbx),%rdx; mov -8(%rbp),%rdi; mov -24(%rbp),%rsi
    call pp_skip_ws; mov %rax,%rbx
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %rbx,%rdx
    call pp_ident_end; mov %rax,%rbx
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %rbx,%rdx
    call pp_skip_ws; mov %rax,%rbx
    cmp -24(%rbp),%rbx; jae pp_ext_die22
    mov -8(%rbp),%rdi; cmpb $61,(%rdi,%rbx); jne pp_ext_die22
    lea 1(%rbx),%rdx; mov -8(%rbp),%rdi; mov -24(%rbp),%rsi
    call pp_skip_ws; mov %rax,%rbx
    cmp -24(%rbp),%rbx; jae pp_ext_die22
    mov -8(%rbp),%rdi; cmpb $34,(%rdi,%rbx); jne pp_ext_die22
    lea 1(%rbx),%rax; mov %rax,pp_ext_sym_s(%rip); mov %rax,%rbx
1:  cmp -24(%rbp),%rbx; jae pp_ext_die22
    mov -8(%rbp),%rdi; cmpb $34,(%rdi,%rbx); je 2f
    inc %rbx; jmp 1b
2:  mov %rbx,pp_ext_sym_e(%rip); inc %rbx
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov %rbx,%rdx
    call pp_skip_ws; mov %rax,%rbx
    cmp -24(%rbp),%rbx; jae pp_ext_die22
    mov -8(%rbp),%rdi; cmpb $93,(%rdi,%rbx); jne pp_ext_die22
    lea 1(%rbx),%rax; jmp pp_ext_la_ret
pp_ext_la_no:
    mov -16(%rbp),%rax
pp_ext_la_ret:
    pop %r13; pop %r12; pop %rbx; leave; ret
pp_decl_is_static: # rdi buf rsi ds rdx de -> rax 1/0
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx; push %r12
    mov %rdi,-8(%rbp); mov %rdx,-16(%rbp)
    call pp_ext_link_attr; mov %rax,%rbx
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rbx,%rdx
    call pp_skip_ws; mov %rax,%rbx
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rbx,%rdx
    call pp_ident_end; mov %rax,%r12
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 static
    pop %r12; pop %rbx; leave; ret
pp_ext_semi: # rdi buf rsi i rdx end -> rax semi/-1
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx; push %r12
    mov %rdi,-8(%rbp); mov %rdx,-16(%rbp); mov %rsi,%rbx
    xor %r12,%r12
1:  cmp -16(%rbp),%rbx; jae 9f
    mov -8(%rbp),%rdi; movzbq (%rdi,%rbx),%rcx
    cmp $34,%rcx; je 2f
    cmp $47,%rcx; je 3f
    cmp $40,%rcx; je 4f; cmp $91,%rcx; je 4f; cmp $123,%rcx; je 4f
    cmp $41,%rcx; je 5f; cmp $93,%rcx; je 5f; cmp $125,%rcx; je 5f
    cmp $59,%rcx; jne 6f
    test %r12,%r12; jnz 6f
    mov %rbx,%rax; jmp 10f
4:  inc %r12; jmp 6f
5:  dec %r12
6:  inc %rbx; jmp 1b
2:  inc %rbx
21: cmp -16(%rbp),%rbx; jae 9f
    mov -8(%rbp),%rdi; movzbq (%rdi,%rbx),%rcx; inc %rbx
    cmp $92,%rcx; jne 22f; inc %rbx; jmp 21b
22: cmp $34,%rcx; jne 21b
    jmp 1b
3:  lea 1(%rbx),%rax; cmp -16(%rbp),%rax; jae 6b
    mov -8(%rbp),%rdi; cmpb $47,1(%rdi,%rbx); jne 6b
31: cmp -16(%rbp),%rbx; jae 9f
    mov -8(%rbp),%rdi; cmpb $10,(%rdi,%rbx); je 1b
    inc %rbx; jmp 31b
9:  mov $-1,%rax
10: pop %r12; pop %rbx; leave; ret
pp_extern_item: # rdi buf rsi i rdx e(after extern) rcx end -> rax after/-1
    push %rbp; mov %rsp,%rbp; sub $160,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,-8(%rbp); mov %rcx,-16(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rdx,%rdx
    call pp_skip_ws; mov %rax,%rbx
    lea 2(%rbx),%rax; cmp -16(%rbp),%rax; jae pp_ext_no
    mov -8(%rbp),%rdi
    cmpb $34,(%rdi,%rbx); jne pp_ext_no
    cmpb $67,1(%rdi,%rbx); jne pp_ext_no
    cmpb $34,2(%rdi,%rbx); jne pp_ext_no
    lea 3(%rbx),%rdx; mov -8(%rbp),%rdi; mov -16(%rbp),%rsi
    call pp_skip_ws; mov %rax,%rbx
    cmp -16(%rbp),%rbx; jae pp_ext_no
    mov -8(%rbp),%rdi; cmpb $123,(%rdi,%rbx); jne pp_ext_single
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rbx,%rdx
    mov $123,%rcx; call pp_balanced_soft; cmp $0,%rax; jl pp_ext_no
    mov %rax,-24(%rbp); dec %rax; mov %rax,-32(%rbp)
    movq $0,-40(%rbp)
    lea 1(%rbx),%rax; mov %rax,-48(%rbp)
pp_ext_scan1:
    mov -8(%rbp),%rdi; mov -32(%rbp),%rsi; mov -48(%rbp),%rdx
    call pp_skip_ws; mov %rax,-56(%rbp)
    cmp -32(%rbp),%rax; jae pp_ext_scan1_done
    mov -8(%rbp),%rdi; mov %rax,%rsi; mov -32(%rbp),%rdx
    call pp_ext_semi; cmp $0,%rax; jl pp_ext_no
    mov %rax,-64(%rbp)
    mov -8(%rbp),%rdi; mov -56(%rbp),%rsi; mov %rax,%rdx
    call pp_decl_is_static; test %rax,%rax; jz 1f
    movq $1,-40(%rbp)
1:  mov -64(%rbp),%rax; inc %rax; mov %rax,-48(%rbp)
    jmp pp_ext_scan1
pp_ext_scan1_done:
    cmpq $0,-40(%rbp); je pp_ext_no
    lea 1(%rbx),%rax; mov %rax,-48(%rbp); movq $0,-72(%rbp)
pp_ext_emit_loop:
    mov -8(%rbp),%rdi; mov -32(%rbp),%rsi; mov -48(%rbp),%rdx
    call pp_skip_ws; mov %rax,-56(%rbp)
    cmp -32(%rbp),%rax; jae pp_ext_emit_done
    mov -8(%rbp),%rdi; mov %rax,%rsi; mov -32(%rbp),%rdx
    call pp_ext_semi; mov %rax,-64(%rbp)
    mov -8(%rbp),%rdi; mov -56(%rbp),%rsi; mov %rax,%rdx
    call pp_decl_is_static; test %rax,%rax; jz pp_ext_emit_fn
    cmpq $0,-72(%rbp); je 1f
    lea pp_ext_s_block_close(%rip),%rdi; call pp_out_s
    movq $0,-72(%rbp)
1:  mov pp_ext_sym_s(%rip),%rax; mov %rax,-80(%rbp)
    mov pp_ext_sym_e(%rip),%rax; mov %rax,-88(%rbp)
    mov -8(%rbp),%rdi; mov -56(%rbp),%rsi; mov -64(%rbp),%rdx
    call pp_ext_link_attr; mov %rax,-96(%rbp)
    mov -8(%rbp),%rdi; mov %rax,%rsi; mov -64(%rbp),%rdx
    mov -80(%rbp),%rcx; mov -88(%rbp),%r8
    call pp_ext_static_decl
    jmp pp_ext_emit_next
pp_ext_emit_fn:
    cmpq $0,-72(%rbp); jne 1f
    lea pp_ext_s_extern_open(%rip),%rdi; call pp_out_s
    movq $1,-72(%rbp)
1:  mov -8(%rbp),%rdi; mov -56(%rbp),%rsi
    mov -64(%rbp),%rdx; sub -56(%rbp),%rdx; call pp_out_n
    lea pp_ext_s_semi_nl(%rip),%rdi; call pp_out_s
pp_ext_emit_next:
    mov -64(%rbp),%rax; inc %rax; mov %rax,-48(%rbp)
    jmp pp_ext_emit_loop
pp_ext_emit_done:
    cmpq $0,-72(%rbp); je 1f
    lea pp_ext_s_block_close(%rip),%rdi; call pp_out_s
1:  mov -24(%rbp),%rax; jmp pp_ext_ret
pp_ext_single:
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov -16(%rbp),%rdx
    call pp_ext_link_attr; mov %rax,%r12
    mov pp_ext_sym_s(%rip),%rax; mov %rax,-80(%rbp)
    mov pp_ext_sym_e(%rip),%rax; mov %rax,-88(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%r12
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r12,%rdx
    call pp_ident_end; mov %rax,%r13
    mov -8(%rbp),%rdi; mov %r12,%rsi; mov %r13,%rdx; sub %r12,%rdx
    PPKW3 static; test %rax,%rax; jz pp_ext_no
    mov -8(%rbp),%rdi; mov %r12,%rsi; mov -16(%rbp),%rdx
    call pp_ext_semi; cmp $0,%rax; jl pp_ext_die22
    mov %rax,-64(%rbp)
    mov -8(%rbp),%rdi; mov %r12,%rsi; mov %rax,%rdx
    mov -80(%rbp),%rcx; mov -88(%rbp),%r8
    call pp_ext_static_decl
    mov -64(%rbp),%rax; inc %rax; jmp pp_ext_ret
pp_ext_no:
    mov $-1,%rax
pp_ext_ret:
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx
    leave; ret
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
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; mov -16(%rbp),%rcx
    call pp_reserved_check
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
    PPSIPUB type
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
    mov -8(%rbp),%rdi; mov %r13,%rsi; mov %r14,%rdx; sub %r13,%rdx
    PPKW3 priv_pkg; test %rax,%rax; jnz pp_si_vis_die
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
    PPKW3 priv; test %rax,%rax; jz pp_si_priv_pkg_check
    cmpq $0,pp_brace(%rip); jne pp_si_alias_check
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
    PPSIPRIV async; PPSIPRIV unsafe; PPSIPRIV type
    cmpq $0,-24(%rbp); je pp_si_vis_die
    cmpq $0,pp_pend_pub(%rip); jne pp_si_vis_die
    cmpq $0,pp_pend_priv(%rip); jne pp_si_vis_die
    movq $1,pp_pend_priv(%rip)
    movq $4,pp_prev(%rip)
    mov %r12,%rax; jmp pp_si_ret
pp_si_priv_pkg_check:
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 priv_pkg; test %rax,%rax; jz pp_si_alias_check
    cmpq $0,pp_brace(%rip); je pp_si_vis_die
    jmp pp_si_alias_check
pp_si_alias_check:
    cmpq $0,pp_brace(%rip); jne pp_si_macro_check
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 type; test %rax,%rax; jz pp_si_macro_check
    cmpq $4,pp_prev(%rip); jne 1f
    cmpq $0,pp_pend_pub(%rip); jne 1f
    cmpq $0,pp_pend_priv(%rip); je pp_si_macro_check
1:
    cmpq $2,pp_prev(%rip); je pp_si_macro_check
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%r13
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r13,%rdx
    call pp_ident_end; cmp %r13,%rax; je pp_si_macro_check
    cmpq $0,pp_pend_derive(%rip); jne pp_si_der_die
    cmpq $0,pp_pend_inline(%rip); jne pp_si_attr_die
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov -16(%rbp),%rdx
    mov pp_pend_pub(%rip),%rcx; call pp_alias_register; mov %rax,%r13
    mov %rbx,%r14
1:  cmp %r13,%r14; jae 2f
    mov -8(%rbp),%rdi; cmpb $10,(%rdi,%r14); jne 11f
    mov $10,%rdi; call pp_out_c
11: inc %r14; jmp 1b
2:  call pp_clear_pending
    movq $3,pp_prev(%rip)
    mov %r13,%rax; jmp pp_si_ret
pp_si_macro_check:
    movq $0,-24(%rbp)
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 macro; test %rax,%rax; jz 1f; movq $1,-24(%rbp)
1:  mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 macro_rules; test %rax,%rax; jz 2f; movq $2,-24(%rbp)
2:  cmpq $0,-24(%rbp); je pp_si_static_check
    # R23: macro/makro as ordinary name unless item-position def
    cmpq $0,pp_brace(%rip); jne pp_si_static_check
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%r13
    mov -8(%rbp),%rax; cmpb $33,(%rax,%r13); jne 21f; inc %r13
21: mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r13,%rdx
    call pp_skip_ws; mov %rax,%r13
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r13,%rdx
    call pp_ident_end; cmp %r13,%rax; je pp_si_static_check
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rax,%rdx
    call pp_skip_ws; mov -8(%rbp),%rcx; cmpb $123,(%rcx,%rax)
    jne pp_si_static_check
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
pp_si_static_check:
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 static; test %rax,%rax; jz pp_si_const_check
    cmpq $0,pp_brace(%rip); jne pp_si_static_die
    cmpq $0,pp_pend_derive(%rip); jne pp_si_der_die
    cmpq $0,pp_pend_inline(%rip); jne pp_si_attr_die
    cmpq $0,pp_pend_priv(%rip); jne pp_si_static_die
    mov -8(%rbp),%rdi; mov %r12,%rsi; mov -16(%rbp),%rdx
    call pp_static_item; mov %rax,%r13
    call pp_clear_pending
    movq $3,pp_prev(%rip)
    mov $10,%rdi; call pp_out_c
    mov %r13,%rax; jmp pp_si_ret
pp_si_static_die:
    mov $22,%rdi; call pp_die_at_rbx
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
    mov -8(%rbp),%rdi; mov %r13,%rsi; mov %r14,%rdx
    call pp_register_priv_once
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
    mov -8(%rbp),%rdi; mov %r13,%rsi; mov %r14,%rdx
    call pp_register_priv_once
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
    mov -8(%rbp),%rdi; mov %r13,%rsi; mov %r14,%rdx
    call pp_register_priv_once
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
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 extern; test %rax,%rax; jz pp_si_item_plain
    cmpq $0,pp_pend_derive(%rip); jne pp_si_item_plain
    cmpq $0,pp_pend_inline(%rip); jne pp_si_item_plain
    cmpq $0,pp_pend_cfg(%rip); je pp_si_item_plain
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; mov -16(%rbp),%rcx
    call pp_extern_item; cmp $0,%rax; jl pp_si_item_plain
    mov %rax,%r13
    call pp_clear_pending
    movq $3,pp_prev(%rip)
    mov $10,%rdi; call pp_out_c
    mov %r13,%rax; jmp pp_si_ret
pp_si_item_plain:
    cmpq $0,pp_pend_derive(%rip); jne pp_si_der_die
    cmpq $0,pp_pend_inline(%rip); jne pp_si_attr_die
    cmpq $0,pp_pend_priv(%rip); jne pp_si_vis_die
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 decl; test %rax,%rax; jz pp_si_item_emit
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%r13
pp_si_decl_name_loop:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r13,%rdx
    call pp_ident_end; mov %rax,%r14
    movq $0,-24(%rbp)
    .macro PPSIDN name
    mov -8(%rbp),%rdi; mov %r13,%rsi; mov %r14,%rdx; sub %r13,%rdx
    PPKW3 \name; test %rax,%rax; jz 1f; movq $1,-24(%rbp)
1:
    .endm
    PPSIDN unsafe; PPSIDN async; PPSIDN fn
    cmpq $0,-24(%rbp); je pp_si_decl_name_done
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r14,%rdx
    call pp_skip_ws; mov %rax,%r13; jmp pp_si_decl_name_loop
pp_si_decl_name_done:
    cmp %r13,%r14; je pp_si_item_emit
    mov -8(%rbp),%rdi; mov %r13,%rsi; mov %r14,%rdx; sub %r13,%rdx
    mov $1,%rcx; call pp_name_tab_add
pp_si_item_emit:
    call pp_clear_pending
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_out_n
    movq $5,pp_prev(%rip)
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    PPKW3 trait; test %rax,%rax; jz 1f; movq $4,pp_prev(%rip)
1:  mov %r12,%rax; jmp pp_si_ret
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
    cmpq $0,-24(%rbp); je pp_si_static_guard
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
    cmpq $3,40(%r14); jae pp_si_rename_alias
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_emit_mangled
    movq $1,pp_prev(%rip)
    mov %r12,%rax; jmp pp_si_ret
pp_si_rename_alias:
    cmpq $32,pp_alias_depth(%rip); jb 1f
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call pp_alias_die
1:  mov pp_fileid(%rip),%rax; mov %rax,-24(%rbp)
    cmpq $100,40(%r14); jb 2f
    mov 40(%r14),%rax; sub $100,%rax; mov %rax,pp_fileid(%rip)
2:  incq pp_alias_depth(%rip)
    mov 24(%r14),%rdi; xor %rsi,%rsi; mov 32(%r14),%rdx
    call pp_scan_range
    decq pp_alias_depth(%rip)
    mov -24(%rbp),%rax; mov %rax,pp_fileid(%rip)
    movq $1,pp_prev(%rip)
    mov %r12,%rax; jmp pp_si_ret
pp_si_const_sub:
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_find_const; cmp $0,%rax; jl pp_si_static_sub
    cmpq $4,pp_prev(%rip); je pp_si_const_die
    lea pp_region+3801088(%rip),%r14; imul $48,%rax; add %rax,%r14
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

pp_si_static_guard:
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_find_static; cmp $0,%rax; jl pp_si_verbatim
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%r13
    cmp -16(%rbp),%r13; jae pp_si_verbatim
    mov -8(%rbp),%rdi; cmpb $58,(%rdi,%r13); je pp_si_static_die
    jmp pp_si_verbatim
pp_si_static_sub:
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_find_static; cmp $0,%rax; jl pp_si_verbatim
    mov %rax,%r14
    cmpq $4,pp_prev(%rip); je pp_si_static_die
    # LC9 symbol_addr(name) verbatim / &name -> _ptr()
    mov pp_outlen(%rip),%rax; mov %rax,-24(%rbp)
pp_si_lb_trim:
    cmpq $0,-24(%rbp); je pp_si_lb_amp
    lea ppbuf(%rip),%rcx; mov -24(%rbp),%rax
    movzbq -1(%rcx,%rax),%rcx
    cmp $32,%rcx; je pp_si_lb_dec
    cmp $9,%rcx; jne pp_si_lb_paren
pp_si_lb_dec: decq -24(%rbp); jmp pp_si_lb_trim
pp_si_lb_paren:
    cmpq $1,-24(%rbp); jb pp_si_lb_amp
    lea ppbuf(%rip),%rcx; mov -24(%rbp),%rax
    cmpb $40,-1(%rcx,%rax); jne pp_si_lb_amp
    mov -24(%rbp),%rax; dec %rax; mov %rax,-32(%rbp)
pp_si_lb_word:
    cmpq $0,-32(%rbp); je pp_si_lb_symcheck
    lea ppbuf(%rip),%rcx; mov -32(%rbp),%rax
    movzbq -1(%rcx,%rax),%rcx
    cmp $128,%rcx; jae pp_si_lb_wdec
    cmp $97,%rcx; jb pp_si_lb_us
    cmp $122,%rcx; jbe pp_si_lb_wdec
pp_si_lb_us:
    cmp $95,%rcx; jne pp_si_lb_symcheck
pp_si_lb_wdec: decq -32(%rbp); jmp pp_si_lb_word
pp_si_lb_symcheck:
    lea ppbuf(%rip),%rdi; mov -32(%rbp),%rsi
    mov -24(%rbp),%rdx; dec %rdx; sub -32(%rbp),%rdx
    PPKW3 symbol_addr; test %rax,%rax; jz pp_si_lb_amp
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_out_n
    movq $1,pp_prev(%rip)
    mov %r12,%rax; jmp pp_si_ret
pp_si_lb_amp:
    movq $-1,-24(%rbp)
    cmpq $1,pp_outlen(%rip); jb pp_si_lb_mut
    lea ppbuf(%rip),%rcx; mov pp_outlen(%rip),%rax
    cmpb $38,-1(%rcx,%rax); jne pp_si_lb_mut
    dec %rax; mov %rax,-24(%rbp); jmp pp_si_lb_have
pp_si_lb_mut:
    mov pp_outlen(%rip),%rax; mov %rax,-32(%rbp)
pp_si_lb_mtrim:
    cmpq $0,-32(%rbp); je pp_si_lb_mword0
    lea ppbuf(%rip),%rcx; mov -32(%rbp),%rax
    movzbq -1(%rcx,%rax),%rcx
    cmp $32,%rcx; je pp_si_lb_mdec
    cmp $9,%rcx; jne pp_si_lb_mword0
pp_si_lb_mdec: decq -32(%rbp); jmp pp_si_lb_mtrim
pp_si_lb_mword0:
    mov -32(%rbp),%rax; mov %rax,-40(%rbp)
pp_si_lb_mword:
    cmpq $0,-40(%rbp); je pp_si_lb_mcheck
    lea ppbuf(%rip),%rcx; mov -40(%rbp),%rax
    movzbq -1(%rcx,%rax),%rcx
    cmp $128,%rcx; jae pp_si_lb_mwdec
    cmp $97,%rcx; jb pp_si_lb_mus
    cmp $122,%rcx; jbe pp_si_lb_mwdec
pp_si_lb_mus:
    cmp $95,%rcx; jne pp_si_lb_mcheck
pp_si_lb_mwdec: decq -40(%rbp); jmp pp_si_lb_mword
pp_si_lb_mcheck:
    mov -40(%rbp),%rax; cmp -32(%rbp),%rax; jae pp_si_lb_have
    lea ppbuf(%rip),%rdi; mov -40(%rbp),%rsi
    mov -32(%rbp),%rdx; sub -40(%rbp),%rdx
    PPKW3 mut; test %rax,%rax; jz pp_si_lb_have
    cmpq $1,-40(%rbp); jb pp_si_lb_have
    lea ppbuf(%rip),%rcx; mov -40(%rbp),%rax
    cmpb $38,-1(%rcx,%rax); jne pp_si_lb_have
    dec %rax; mov %rax,-24(%rbp)
pp_si_lb_have:
    cmpq $0,-24(%rbp); jl pp_si_static_assign
    mov -24(%rbp),%rax; mov %rax,pp_outlen(%rip)
    lea pp_ext_s_static_pre2(%rip),%rdi; call pp_out_s
    mov %r14,%rdi; call pp_out_num
    lea pp_ext_s_ptr_call(%rip),%rdi; call pp_out_s
    movq $1,pp_prev(%rip)
    mov %r12,%rax; jmp pp_si_ret
pp_si_static_assign:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %r12,%rdx
    call pp_skip_ws; mov %rax,%r13
    cmp -16(%rbp),%r13; jae pp_si_static_get
    mov -8(%rbp),%rdi; cmpb $61,(%rdi,%r13); jne pp_si_static_get
    lea 1(%r13),%rax; cmp -16(%rbp),%rax; jae 1f
    cmpb $61,(%rdi,%rax); je pp_si_static_get
1:  cmpq $0,pp_set_pending(%rip); jne pp_si_static_die
    lea pp_s_static_pre(%rip),%rdi
    # emit __pir_static_N_set( without the unsafe fn prefix: reuse tail
    lea pp_s_static_pre+10(%rip),%rdi; call pp_out_s
    mov %r14,%rdi; call pp_out_num
    lea pp_s_static_setcall(%rip),%rdi; call pp_out_s
    movq $1,pp_set_pending(%rip)
    mov pp_brace(%rip),%rax; mov %rax,pp_set_brace(%rip)
    mov pp_paren(%rip),%rax; mov %rax,pp_set_paren(%rip)
    movq $3,pp_prev(%rip)
    lea 1(%r13),%rax; jmp pp_si_ret
pp_si_static_get:
    lea pp_s_static_pre+10(%rip),%rdi; call pp_out_s
    mov %r14,%rdi; call pp_out_num
    lea pp_s_static_getcall(%rip),%rdi; call pp_out_s
    movq $1,pp_prev(%rip)
    mov %r12,%rax; jmp pp_si_ret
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
    mov pp_paren(%rip),%rax; mov %rax,-88(%rbp)
    movq $0,pp_brace(%rip); movq $0,pp_prev(%rip); movq $0,pp_angle(%rip); movq $0,pp_paren(%rip)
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
    cmp $59,%rcx; jne pp_scan_char_go
    cmpq $0,pp_set_pending(%rip); je pp_scan_char_go
    mov pp_brace(%rip),%rax; cmp pp_set_brace(%rip),%rax; jne pp_scan_char_go
    mov pp_paren(%rip),%rax; cmp pp_set_paren(%rip),%rax; jne pp_scan_char_go
    lea pp_s_static_close(%rip),%rdi; call pp_out_s
    movq $0,pp_set_pending(%rip)
    movq $3,pp_prev(%rip)
    inc %rbx; jmp pp_scan_loop
pp_scan_char_go:
    mov -8(%rbp),%rdi; movzbq (%rdi,%rbx),%rcx
    cmp $123,%rcx; jne 1f; incq pp_brace(%rip)
1:  cmp $125,%rcx; jne 2f; decq pp_brace(%rip)
2:  cmp $60,%rcx; jne 21f; incq pp_angle(%rip)
21: cmp $62,%rcx; jne 22f; cmpq $0,pp_angle(%rip); je 22f; decq pp_angle(%rip)
22: cmp $40,%rcx; jne 23f; incq pp_paren(%rip)
23: cmp $41,%rcx; jne 24f; cmpq $0,pp_paren(%rip); je 24f; decq pp_paren(%rip)
24: mov %rcx,%rdi; call pp_out_c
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
    cmpq $0,pp_brace(%rip); je 1f
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov -16(%rbp),%rdx
    call pp_is_link_attr; test %rax,%rax; jz pp_scan_hash_die
1:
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
    mov -88(%rbp),%rax; mov %rax,pp_paren(%rip)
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
# ---- CL4 segment item collector (mirror of stage1) ----
# pp_it fields: 0 cat 8 start 16 end 24 cfg 32 ns 40 ne 48 flags
# 56 fnkw 64 sigend 72 genparam 80 kwpos
pp_skip_literal: # rdi buf rsi end rdx i -> rax ni or -1 (not str/comment)
    movzbq (%rdi,%rdx),%rcx
    cmp $34,%rcx; je pp_sl_str
    cmp $47,%rcx; jne pp_sl_no
    lea 1(%rdx),%rax; cmp %rsi,%rax; jae pp_sl_no
    cmpb $47,(%rdi,%rax); je pp_sl_line
    cmpb $42,(%rdi,%rax); je pp_sl_block
pp_sl_no:
    mov $-1,%rax; ret
pp_sl_str:
    lea 1(%rdx),%rax
1:  cmp %rsi,%rax; jae 9f
    movzbq (%rdi,%rax),%rcx; inc %rax
    cmp $92,%rcx; jne 2f; inc %rax; jmp 1b
2:  cmp $34,%rcx; jne 1b
9:  ret
pp_sl_line:
    mov %rdx,%rax
1:  cmp %rsi,%rax; jae 9f
    cmpb $10,(%rdi,%rax); je 9f
    inc %rax; jmp 1b
9:  ret
pp_sl_block:
    lea 2(%rdx),%rax
1:  lea 1(%rax),%rcx; cmp %rsi,%rcx; jae 8f
    cmpb $42,(%rdi,%rax); jne 2f
    cmpb $47,(%rdi,%rcx); jne 2f
    add $2,%rax; ret
2:  inc %rax; jmp 1b
8:  mov %rsi,%rax; ret
pp_balanced_soft: # rdi buf rsi end rdx i rcx open -> rax past close/-1
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    push %rbx; push %r12; push %r13
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rcx,-24(%rbp)
    movq $41,-32(%rbp)
    cmp $123,%rcx; jne 1f; movq $125,-32(%rbp)
1:  cmp $91,%rcx; jne 2f; movq $93,-32(%rbp)
2:  movq $0,-40(%rbp); mov %rdx,%rbx
pp_bs_loop:
    cmp -16(%rbp),%rbx; jae pp_bs_no
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rbx,%rdx
    call pp_skip_literal; cmp $0,%rax; jl 1f; mov %rax,%rbx
    jmp pp_bs_loop
1:  mov -8(%rbp),%rdi; movzbq (%rdi,%rbx),%rcx
    cmp -24(%rbp),%rcx; jne 2f; incq -40(%rbp)
2:  cmp -32(%rbp),%rcx; jne 3f
    decq -40(%rbp); cmpq $0,-40(%rbp); jne 3f
    lea 1(%rbx),%rax; jmp pp_bs_ret
3:  inc %rbx; jmp pp_bs_loop
pp_bs_no:
    mov $-1,%rax
pp_bs_ret:
    pop %r13; pop %r12; pop %rbx; leave; ret
pp_span_semi: # rdi buf rsi i rdx end -> rax past ';'/-1
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    push %rbx
    mov %rdi,-8(%rbp); mov %rdx,-16(%rbp); movq $0,-24(%rbp)
    mov %rsi,%rbx
pp_ss_loop:
    cmp -16(%rbp),%rbx; jae pp_ss_no
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rbx,%rdx
    call pp_skip_literal; cmp $0,%rax; jl 1f; mov %rax,%rbx
    jmp pp_ss_loop
1:  mov -8(%rbp),%rdi; movzbq (%rdi,%rbx),%rcx
    cmp $40,%rcx; je pp_ss_inc; cmp $91,%rcx; je pp_ss_inc
    cmp $123,%rcx; jne 2f
pp_ss_inc:
    incq -24(%rbp); jmp 5f
2:  cmp $41,%rcx; je pp_ss_dec; cmp $93,%rcx; je pp_ss_dec
    cmp $125,%rcx; jne 3f
pp_ss_dec:
    decq -24(%rbp)
3:  cmpq $0,-24(%rbp); jl pp_ss_no
    cmp $59,%rcx; jne 5f
    cmpq $0,-24(%rbp); jne 5f
    lea 1(%rbx),%rax; jmp pp_ss_ret
5:  inc %rbx; jmp pp_ss_loop
pp_ss_no:
    mov $-1,%rax
pp_ss_ret:
    pop %rbx; leave; ret
pp_span_body: # rdi buf rsi i rdx end -> rax past body/-1; pp_it+64=brace
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    push %rbx
    mov %rdi,-8(%rbp); mov %rdx,-16(%rbp); movq $0,-24(%rbp)
    mov %rsi,%rbx
pp_sb_loop:
    cmp -16(%rbp),%rbx; jae pp_sb_no
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rbx,%rdx
    call pp_skip_literal; cmp $0,%rax; jl 1f; mov %rax,%rbx
    jmp pp_sb_loop
1:  mov -8(%rbp),%rdi; movzbq (%rdi,%rbx),%rcx
    cmp $40,%rcx; je pp_sb_inc; cmp $91,%rcx; jne 2f
pp_sb_inc:
    incq -24(%rbp); jmp 6f
2:  cmp $41,%rcx; je pp_sb_dec; cmp $93,%rcx; jne 3f
pp_sb_dec:
    decq -24(%rbp)
3:  cmpq $0,-24(%rbp); jl pp_sb_no
    cmpq $0,-24(%rbp); jne 6f
    cmp $59,%rcx; je pp_sb_no
    cmp $123,%rcx; jne 6f
    lea pp_it(%rip),%rax; mov %rbx,64(%rax)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rbx,%rdx
    mov $123,%rcx; call pp_balanced_soft; jmp pp_sb_ret
6:  inc %rbx; jmp pp_sb_loop
pp_sb_no:
    mov $-1,%rax
pp_sb_ret:
    pop %rbx; leave; ret
pp_generic_scan: # rdi buf rsi i rdx end -> rax past '>'/-1; pp_it+72
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    push %rbx
    mov %rdi,-8(%rbp); mov %rdx,-16(%rbp)
    movq $0,-24(%rbp); movq $1,-32(%rbp)
    lea pp_it(%rip),%rax; movq $0,72(%rax)
    mov %rsi,%rbx
pp_gs_loop:
    cmp -16(%rbp),%rbx; jae pp_gs_no
    mov -8(%rbp),%rdi; movzbq (%rdi,%rbx),%rcx
    cmp $34,%rcx; je pp_gs_lit
    cmp $47,%rcx; jne 1f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rbx,%rdx
    call pp_skip_literal; cmp $0,%rax; jl 1f; mov %rax,%rbx
    jmp pp_gs_loop
pp_gs_lit:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rbx,%rdx
    call pp_skip_literal; mov %rax,%rbx; movq $0,-32(%rbp)
    jmp pp_gs_loop
1:  mov -8(%rbp),%rdi; movzbq (%rdi,%rbx),%rcx
    cmp $45,%rcx; jne 2f
    lea 1(%rbx),%rax; cmp -16(%rbp),%rax; jae 2f
    cmpb $62,(%rdi,%rax); jne 2f
    add $2,%rbx; movq $0,-32(%rbp); jmp pp_gs_loop
2:  cmp $60,%rcx; jne 3f
    incq -24(%rbp); inc %rbx; jmp pp_gs_loop
3:  cmp $62,%rcx; jne 4f
    decq -24(%rbp); inc %rbx
    cmpq $0,-24(%rbp); je pp_gs_done
    cmpq $0,-24(%rbp); jl pp_gs_no
    jmp pp_gs_loop
4:  cmpq $1,-24(%rbp); jne 7f
    cmp $44,%rcx; jne 5f; movq $1,-32(%rbp); jmp 7f
5:  cmp $32,%rcx; je 7f; cmp $9,%rcx; je 7f
    cmp $10,%rcx; je 7f; cmp $13,%rcx; je 7f
    cmpq $0,-32(%rbp); je 7f
    cmp $39,%rcx; je 6f
    lea pp_it(%rip),%rax; movq $1,72(%rax)
6:  movq $0,-32(%rbp)
7:  inc %rbx; jmp pp_gs_loop
pp_gs_done:
    mov %rbx,%rax; jmp pp_gs_ret
pp_gs_no:
    mov $-1,%rax
pp_gs_ret:
    pop %rbx; leave; ret
pp_next_item: # rdi buf rsi pos rdx end -> rax ni/-1/-2; fills pp_it
    push %rbp; mov %rsp,%rbp; sub $160,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,-8(%rbp); mov %rdx,-16(%rbp); mov %rsi,-24(%rbp)
pp_ni_lead:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    call pp_skip_ws; mov %rax,-24(%rbp)
    cmp -16(%rbp),%rax; jae pp_ni_none
    mov -8(%rbp),%rdi; cmpb $59,(%rdi,%rax); jne pp_ni_init
    incq -24(%rbp); jmp pp_ni_lead
pp_ni_none:
    mov $-2,%rax; jmp pp_ni_ret
pp_ni_no:
    mov $-1,%rax; jmp pp_ni_ret
pp_ni_init:
    lea pp_it(%rip),%rax
    movq $3,(%rax)
    mov -24(%rbp),%rcx; mov %rcx,8(%rax); mov %rcx,16(%rax)
    movq $1,24(%rax); movq $0,32(%rax); movq $0,40(%rax)
    movq $0,48(%rax); movq $0,56(%rax); movq $0,64(%rax)
    movq $0,72(%rax); mov %rcx,80(%rax)
    # attributes
pp_ni_attr_loop:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    call pp_skip_ws; mov %rax,-24(%rbp)
    cmp -16(%rbp),%rax; jae pp_ni_prefix
    mov -8(%rbp),%rdi; cmpb $35,(%rdi,%rax); jne pp_ni_prefix
    lea 1(%rax),%rdx; mov -8(%rbp),%rdi; mov -16(%rbp),%rsi
    call pp_skip_ws; mov %rax,-48(%rbp)
    cmp -16(%rbp),%rax; jae pp_ni_no
    mov -8(%rbp),%rdi; cmpb $91,(%rdi,%rax); jne pp_ni_no
    lea 1(%rax),%rdx; mov -8(%rbp),%rdi; mov -16(%rbp),%rsi
    call pp_skip_ws; mov %rax,-56(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rax,%rdx
    call pp_ident_end; mov %rax,-64(%rbp)
    cmp -56(%rbp),%rax; je pp_ni_no
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rax,%rdx
    call pp_skip_ws; mov %rax,-48(%rbp)
    movq $0,-72(%rbp); movq $0,-80(%rbp); movq $0,-88(%rbp)
    cmp -16(%rbp),%rax; jae pp_ni_attr_close
    mov -8(%rbp),%rdi; cmpb $40,(%rdi,%rax); jne pp_ni_attr_close
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -48(%rbp),%rdx
    mov $40,%rcx; call pp_balanced_soft; cmp $0,%rax; jl pp_ni_no
    mov -48(%rbp),%rcx; inc %rcx; mov %rcx,-72(%rbp)
    lea -1(%rax),%rcx; mov %rcx,-80(%rbp); movq $1,-88(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rax,%rdx
    call pp_skip_ws; mov %rax,-48(%rbp)
pp_ni_attr_close:
    cmp -16(%rbp),%rax; jae pp_ni_no
    mov -8(%rbp),%rdi; cmpb $93,(%rdi,%rax); jne pp_ni_no
    inc %rax; mov %rax,-48(%rbp)
    movq $0,-96(%rbp)
    .macro PPATKW name
    mov -8(%rbp),%rdi; mov -56(%rbp),%rsi
    mov -64(%rbp),%rdx; sub -56(%rbp),%rdx
    PPKW3 \name; test %rax,%rax; jz 1f; movq $1,-96(%rbp)
1:
    .endm
    PPATKW derive
    mov -8(%rbp),%rdi; mov -56(%rbp),%rsi
    mov -64(%rbp),%rdx; sub -56(%rbp),%rdx
    PPKW3 inline; test %rax,%rax; jz 1f
    movq $1,-96(%rbp)
    lea pp_it(%rip),%rax; testq $4,48(%rax); jnz 1f; addq $4,48(%rax)
1:  PPATKW allow
    mov -8(%rbp),%rdi; mov -56(%rbp),%rsi
    mov -64(%rbp),%rdx; sub -56(%rbp),%rdx
    PPKW3 cfg; test %rax,%rax; jz pp_ni_attr_known
    movq $1,-96(%rbp)
    cmpq $0,-88(%rbp); je pp_ni_no
    mov -8(%rbp),%rdi; mov -72(%rbp),%rsi; mov -80(%rbp),%rdx
    call pp_cfg_eval; mov %rax,-104(%rbp)
    mov -8(%rbp),%rdi; mov -80(%rbp),%rsi; mov pp_cfg_pos(%rip),%rdx
    call pp_skip_ws; cmp -80(%rbp),%rax; jne pp_ni_no
    cmpq $0,-104(%rbp); jne pp_ni_attr_known
    lea pp_it(%rip),%rax; movq $0,24(%rax)
pp_ni_attr_known:
    cmpq $0,-96(%rbp); je pp_ni_no
    mov -48(%rbp),%rax; mov %rax,-24(%rbp)
    jmp pp_ni_attr_loop
pp_ni_prefix:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    call pp_skip_ws; mov %rax,-24(%rbp)
    cmp -16(%rbp),%rax; jae pp_ni_no
pp_ni_prefix_loop:
    mov -24(%rbp),%rax; mov %rax,-32(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rax,%rdx
    call pp_ident_end; mov %rax,-40(%rbp)
    cmp -32(%rbp),%rax; je pp_ni_kw
    movq $0,-96(%rbp)
    .macro PPPFX name, bit
    mov -8(%rbp),%rdi; mov -32(%rbp),%rsi
    mov -40(%rbp),%rdx; sub -32(%rbp),%rdx
    PPKW3 \name; test %rax,%rax; jz 1f; movq $\bit,-96(%rbp)
1:
    .endm
    PPPFX pub, 1; PPPFX priv, 2; PPPFX inline, 4
    PPPFX async, 8; PPPFX unsafe, 16
    cmpq $0,-96(%rbp); je pp_ni_kw
    lea pp_it(%rip),%rax; mov 48(%rax),%rcx
    mov -96(%rbp),%rdx; test %rdx,%rcx; jnz 1f
    add %rdx,%rcx; mov %rcx,48(%rax)
1:  mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -40(%rbp),%rdx
    call pp_skip_ws; mov %rax,-24(%rbp)
    jmp pp_ni_prefix_loop
pp_ni_kw:
    mov -24(%rbp),%rax; cmp -16(%rbp),%rax; jae pp_ni_no
    mov -24(%rbp),%rax; mov %rax,-32(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rax,%rdx
    call pp_ident_end; mov %rax,-40(%rbp)
    cmp -32(%rbp),%rax; je pp_ni_no
    lea pp_it(%rip),%rax; mov -32(%rbp),%rcx; mov %rcx,80(%rax)
    .macro PPKW name
    mov -8(%rbp),%rdi; mov -32(%rbp),%rsi
    mov -40(%rbp),%rdx; sub -32(%rbp),%rdx
    PPKW3 \name
    .endm
    # fn
    PPKW fn; test %rax,%rax; jz pp_ni_b_check
    lea pp_it(%rip),%rax; movq $5,(%rax)
    mov -32(%rbp),%rcx; mov %rcx,56(%rax)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -40(%rbp),%rdx
    call pp_skip_ws; mov %rax,-56(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rax,%rdx
    call pp_ident_end; mov %rax,-64(%rbp)
    cmp -56(%rbp),%rax; je pp_ni_no
    lea pp_it(%rip),%rax
    mov -56(%rbp),%rcx; mov %rcx,32(%rax)
    mov -64(%rbp),%rcx; mov %rcx,40(%rax)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -64(%rbp),%rdx
    call pp_skip_ws; mov %rax,-48(%rbp)
    cmp -16(%rbp),%rax; jae pp_ni_fn_body
    mov -8(%rbp),%rdi; cmpb $60,(%rdi,%rax); jne pp_ni_fn_body
    mov -8(%rbp),%rdi; mov -48(%rbp),%rsi; mov -16(%rbp),%rdx
    call pp_generic_scan; cmp $0,%rax; jl pp_ni_no
    mov %rax,-48(%rbp)
pp_ni_fn_body:
    mov -8(%rbp),%rdi; mov -48(%rbp),%rsi; mov -16(%rbp),%rdx
    call pp_span_body; cmp $0,%rax; jl pp_ni_no
    lea pp_it(%rip),%rcx; mov %rax,16(%rcx); jmp pp_ni_ret
pp_ni_b_check:
    movq $0,-96(%rbp)
    .macro PPBKW name
    PPKW \name; test %rax,%rax; jz 1f; movq $1,-96(%rbp)
1:
    .endm
    PPBKW struct; PPBKW enum; PPBKW trait
    cmpq $0,-96(%rbp); je pp_ni_impl_check
    lea pp_it(%rip),%rax; movq $2,(%rax)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -40(%rbp),%rdx
    call pp_skip_ws; mov %rax,-56(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rax,%rdx
    call pp_ident_end; mov %rax,-64(%rbp)
    cmp -56(%rbp),%rax; je pp_ni_no
    lea pp_it(%rip),%rax
    mov -56(%rbp),%rcx; mov %rcx,32(%rax)
    mov -64(%rbp),%rcx; mov %rcx,40(%rax)
    mov -8(%rbp),%rdi; mov -64(%rbp),%rsi; mov -16(%rbp),%rdx
    call pp_span_body; cmp $0,%rax; jl pp_ni_no
    lea pp_it(%rip),%rcx; mov %rax,16(%rcx); jmp pp_ni_ret
pp_ni_impl_check:
    PPKW impl; test %rax,%rax; jz pp_ni_type_check
    lea pp_it(%rip),%rax; movq $3,(%rax)
    mov -8(%rbp),%rdi; mov -40(%rbp),%rsi; mov -16(%rbp),%rdx
    call pp_span_body; cmp $0,%rax; jl pp_ni_no
    lea pp_it(%rip),%rcx; mov %rax,16(%rcx); jmp pp_ni_ret
pp_ni_type_check:
    PPKW type; test %rax,%rax; jz pp_ni_const_check
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -40(%rbp),%rdx
    call pp_skip_ws; mov %rax,-56(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rax,%rdx
    call pp_ident_end; mov %rax,-64(%rbp)
    cmp -56(%rbp),%rax; je pp_ni_no
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -64(%rbp),%rdx
    call pp_skip_ws; mov %rax,-48(%rbp)
    cmp -16(%rbp),%rax; jae pp_ni_no
    mov -8(%rbp),%rdi; cmpb $61,(%rdi,%rax); je 1f
    cmpb $60,(%rdi,%rax); jne pp_ni_no
1:  lea pp_it(%rip),%rax; movq $4,(%rax)
    mov -56(%rbp),%rcx; mov %rcx,32(%rax)
    mov -64(%rbp),%rcx; mov %rcx,40(%rax)
    mov -8(%rbp),%rdi; mov -40(%rbp),%rsi; mov -16(%rbp),%rdx
    call pp_span_semi; cmp $0,%rax; jl pp_ni_no
    lea pp_it(%rip),%rcx; mov %rax,16(%rcx); jmp pp_ni_ret
pp_ni_const_check:
    PPKW const; test %rax,%rax; jz pp_ni_static_check
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -40(%rbp),%rdx
    call pp_skip_ws; mov %rax,-56(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rax,%rdx
    call pp_ident_end; mov %rax,-64(%rbp)
    cmp -56(%rbp),%rax; je pp_ni_no
    mov -8(%rbp),%rdi; mov -56(%rbp),%rsi
    mov -64(%rbp),%rdx; sub -56(%rbp),%rdx
    PPKW3 fn; test %rax,%rax; jz pp_ni_const_item
    lea pp_it(%rip),%rax; movq $1,(%rax)
    mov -56(%rbp),%rcx; mov %rcx,56(%rax)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -64(%rbp),%rdx
    call pp_skip_ws; mov %rax,-56(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rax,%rdx
    call pp_ident_end; mov %rax,-64(%rbp)
    cmp -56(%rbp),%rax; je pp_ni_no
    lea pp_it(%rip),%rax
    mov -56(%rbp),%rcx; mov %rcx,32(%rax)
    mov -64(%rbp),%rcx; mov %rcx,40(%rax)
    mov -8(%rbp),%rdi; mov -64(%rbp),%rsi; mov -16(%rbp),%rdx
    call pp_span_body; cmp $0,%rax; jl pp_ni_no
    lea pp_it(%rip),%rcx; mov %rax,16(%rcx); jmp pp_ni_ret
pp_ni_const_item:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -64(%rbp),%rdx
    call pp_skip_ws; mov %rax,-48(%rbp)
    cmp -16(%rbp),%rax; jae pp_ni_no
    mov -8(%rbp),%rdi; cmpb $58,(%rdi,%rax); jne pp_ni_no
    lea pp_it(%rip),%rax; movq $1,(%rax)
    mov -56(%rbp),%rcx; mov %rcx,32(%rax)
    mov -64(%rbp),%rcx; mov %rcx,40(%rax)
    mov -8(%rbp),%rdi; mov -40(%rbp),%rsi; mov -16(%rbp),%rdx
    call pp_span_semi; cmp $0,%rax; jl pp_ni_no
    lea pp_it(%rip),%rcx; mov %rax,16(%rcx); jmp pp_ni_ret
pp_ni_static_check:
    PPKW static; test %rax,%rax; jz pp_ni_macro_check
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -40(%rbp),%rdx
    call pp_skip_ws; mov %rax,-56(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rax,%rdx
    call pp_ident_end; mov %rax,-64(%rbp)
    mov -8(%rbp),%rdi; mov -56(%rbp),%rsi
    mov -64(%rbp),%rdx; sub -56(%rbp),%rdx
    PPKW3 mut; test %rax,%rax; jz pp_ni_no
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -64(%rbp),%rdx
    call pp_skip_ws; mov %rax,-56(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rax,%rdx
    call pp_ident_end; mov %rax,-64(%rbp)
    cmp -56(%rbp),%rax; je pp_ni_no
    lea pp_it(%rip),%rax; movq $1,(%rax)
    mov -56(%rbp),%rcx; mov %rcx,32(%rax)
    mov -64(%rbp),%rcx; mov %rcx,40(%rax)
    mov -8(%rbp),%rdi; mov -40(%rbp),%rsi; mov -16(%rbp),%rdx
    call pp_span_semi; cmp $0,%rax; jl pp_ni_no
    lea pp_it(%rip),%rcx; mov %rax,16(%rcx); jmp pp_ni_ret
pp_ni_macro_check:
    movq $0,-96(%rbp)
    PPKW macro; test %rax,%rax; jz 1f; movq $1,-96(%rbp)
1:  PPKW macro_rules; test %rax,%rax; jz 2f; movq $2,-96(%rbp)
2:  cmpq $0,-96(%rbp); je pp_ni_decl_check
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -40(%rbp),%rdx
    call pp_skip_ws; mov %rax,-48(%rbp)
    cmpq $2,-96(%rbp); jne 3f
    cmp -16(%rbp),%rax; jae 3f
    mov -8(%rbp),%rdi; cmpb $33,(%rdi,%rax); jne 3f
    lea 1(%rax),%rdx; mov -8(%rbp),%rdi; mov -16(%rbp),%rsi
    call pp_skip_ws; mov %rax,-48(%rbp)
3:  mov -48(%rbp),%rax; mov %rax,-56(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rax,%rdx
    call pp_ident_end; mov %rax,-64(%rbp)
    cmp -56(%rbp),%rax; je pp_ni_no
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -64(%rbp),%rdx
    call pp_skip_ws; mov %rax,-48(%rbp)
    cmp -16(%rbp),%rax; jae pp_ni_no
    mov -8(%rbp),%rdi; cmpb $123,(%rdi,%rax); jne pp_ni_no
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -48(%rbp),%rdx
    mov $123,%rcx; call pp_balanced_soft; cmp $0,%rax; jl pp_ni_no
    lea pp_it(%rip),%rcx; movq $1,(%rcx)
    mov -56(%rbp),%rdx; mov %rdx,32(%rcx)
    mov -64(%rbp),%rdx; mov %rdx,40(%rcx)
    mov %rax,16(%rcx); jmp pp_ni_ret
pp_ni_decl_check:
    PPKW decl; test %rax,%rax; jz pp_ni_extern_check
    lea pp_it(%rip),%rax; movq $3,(%rax)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -40(%rbp),%rdx
    call pp_skip_ws; mov %rax,-48(%rbp)
pp_ni_decl_loop:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -48(%rbp),%rdx
    call pp_ident_end; mov %rax,-64(%rbp)
    movq $0,-96(%rbp)
    .macro PPDECLKW name
    mov -8(%rbp),%rdi; mov -48(%rbp),%rsi
    mov -64(%rbp),%rdx; sub -48(%rbp),%rdx
    PPKW3 \name; test %rax,%rax; jz 1f; movq $1,-96(%rbp)
1:
    .endm
    PPDECLKW unsafe; PPDECLKW async; PPDECLKW fn
    cmpq $0,-96(%rbp); je pp_ni_decl_name
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -64(%rbp),%rdx
    call pp_skip_ws; mov %rax,-48(%rbp); jmp pp_ni_decl_loop
pp_ni_decl_name:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -48(%rbp),%rdx
    call pp_ident_end; mov %rax,-64(%rbp)
    cmp -48(%rbp),%rax; je pp_ni_decl_span
    lea pp_it(%rip),%rax
    mov -48(%rbp),%rcx; mov %rcx,32(%rax)
    mov -64(%rbp),%rcx; mov %rcx,40(%rax)
pp_ni_decl_span:
    mov -8(%rbp),%rdi; mov -40(%rbp),%rsi; mov -16(%rbp),%rdx
    call pp_span_semi; cmp $0,%rax; jl pp_ni_no
    lea pp_it(%rip),%rcx; mov %rax,16(%rcx); jmp pp_ni_ret
pp_ni_extern_check:
    PPKW extern; test %rax,%rax; jz pp_ni_use_check
    lea pp_it(%rip),%rax; movq $3,(%rax)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -40(%rbp),%rdx
    call pp_skip_ws; mov %rax,-48(%rbp)
    cmp -16(%rbp),%rax; jae pp_ni_extern_fn
    mov -8(%rbp),%rdi; cmpb $34,(%rdi,%rax); jne pp_ni_extern_fn
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -48(%rbp),%rdx
    call pp_skip_literal; mov %rax,-48(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -48(%rbp),%rdx
    call pp_skip_ws; mov %rax,-48(%rbp)
pp_ni_extern_fn:
    cmp -16(%rbp),%rax; jae pp_ni_no
    mov -8(%rbp),%rdi; cmpb $123,(%rdi,%rax); jne pp_ni_extern_named
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -48(%rbp),%rdx
    mov $123,%rcx; call pp_balanced_soft; cmp $0,%rax; jl pp_ni_no
    mov %rax,-104(%rbp)
    # LC9: block with a static decl is phase A (cat 1)
    mov -48(%rbp),%rax; inc %rax; mov %rax,-112(%rbp)
pp_ni_ext_scan:
    mov -8(%rbp),%rdi; mov -104(%rbp),%rsi; dec %rsi
    mov -112(%rbp),%rdx; call pp_skip_ws; mov %rax,-120(%rbp)
    mov -104(%rbp),%rax; dec %rax; cmp %rax,-120(%rbp); jae pp_ni_ext_done
    mov -8(%rbp),%rdi; mov -120(%rbp),%rsi
    mov -104(%rbp),%rdx; dec %rdx; call pp_ext_semi
    cmp $0,%rax; jl pp_ni_ext_done
    mov %rax,-128(%rbp)
    mov -8(%rbp),%rdi; mov -120(%rbp),%rsi; mov %rax,%rdx
    call pp_decl_is_static; test %rax,%rax; jz 1f
    lea pp_it(%rip),%rax; movq $1,(%rax)
1:  mov -128(%rbp),%rax; inc %rax; mov %rax,-112(%rbp)
    jmp pp_ni_ext_scan
pp_ni_ext_done:
    lea pp_it(%rip),%rcx; mov -104(%rbp),%rax; mov %rax,16(%rcx)
    jmp pp_ni_ret
pp_ni_extern_named:
    mov -8(%rbp),%rdi; mov -48(%rbp),%rsi; mov -16(%rbp),%rdx
    call pp_ext_link_attr; mov %rax,-48(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rax,%rdx
    call pp_skip_ws; mov %rax,-48(%rbp)
    mov -48(%rbp),%rax; mov %rax,-56(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rax,%rdx
    call pp_ident_end; mov %rax,-64(%rbp)
    mov -8(%rbp),%rdi; mov -56(%rbp),%rsi
    mov -64(%rbp),%rdx; sub -56(%rbp),%rdx
    PPKW3 static; test %rax,%rax; jz pp_ni_extern_fnkw
    lea pp_it(%rip),%rax; movq $1,(%rax)
    mov -8(%rbp),%rdi; mov -56(%rbp),%rsi; mov -16(%rbp),%rdx
    call pp_ext_semi; cmp $0,%rax; jl pp_ni_no
    inc %rax; lea pp_it(%rip),%rcx; mov %rax,16(%rcx); jmp pp_ni_ret
pp_ni_extern_fnkw:
    mov -8(%rbp),%rdi; mov -56(%rbp),%rsi
    mov -64(%rbp),%rdx; sub -56(%rbp),%rdx
    PPKW3 fn; test %rax,%rax; jz pp_ni_no
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -64(%rbp),%rdx
    call pp_skip_ws; mov %rax,-56(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rax,%rdx
    call pp_ident_end; mov %rax,-64(%rbp)
    cmp -56(%rbp),%rax; je pp_ni_extern_span
    lea pp_it(%rip),%rax
    mov -56(%rbp),%rcx; mov %rcx,32(%rax)
    mov -64(%rbp),%rcx; mov %rcx,40(%rax)
pp_ni_extern_span:
    mov -8(%rbp),%rdi; mov -64(%rbp),%rsi; mov -16(%rbp),%rdx
    call pp_span_body; cmp $0,%rax; jl pp_ni_no
    lea pp_it(%rip),%rcx; mov %rax,16(%rcx); jmp pp_ni_ret
pp_ni_use_check:
    movq $0,-96(%rbp)
    PPBKW mod; PPBKW use
    cmpq $0,-96(%rbp); je pp_ni_invoke_check
    lea pp_it(%rip),%rax; movq $3,(%rax)
    mov -8(%rbp),%rdi; mov -40(%rbp),%rsi; mov -16(%rbp),%rdx
    call pp_span_semi; cmp $0,%rax; jl pp_ni_no
    lea pp_it(%rip),%rcx; mov %rax,16(%rcx); jmp pp_ni_ret
pp_ni_invoke_check:
    mov -40(%rbp),%rax; cmp -16(%rbp),%rax; jae pp_ni_no
    mov -8(%rbp),%rdi; cmpb $33,(%rdi,%rax); jne pp_ni_no
    lea 1(%rax),%rcx; cmp -16(%rbp),%rcx; jae pp_ni_no
    movzbq (%rdi,%rcx),%rcx; mov %rcx,-96(%rbp)
    cmp $40,%rcx; je 1f; cmp $123,%rcx; je 1f
    cmp $91,%rcx; jne pp_ni_no
1:  mov -40(%rbp),%rdx; inc %rdx
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -96(%rbp),%rcx
    call pp_balanced_soft; cmp $0,%rax; jl pp_ni_no
    mov %rax,-104(%rbp)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rax,%rdx
    call pp_skip_ws
    cmp -16(%rbp),%rax; jae pp_ni_invoke_done
    mov -8(%rbp),%rdi; cmpb $59,(%rdi,%rax); jne pp_ni_invoke_done
    lea 1(%rax),%rax; mov %rax,-104(%rbp)
pp_ni_invoke_done:
    lea pp_it(%rip),%rcx; movq $3,(%rcx)
    mov -104(%rbp),%rax; mov %rax,16(%rcx)
pp_ni_ret:
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx
    leave; ret
pp_compress_out: # rdi from; newlines->spaces outside strings, blank // comments
    push %rbx; push %r12
    mov %rdi,%rbx; xor %r12,%r12
pp_co_loop:
    cmp pp_outlen(%rip),%rbx; jae pp_co_done
    lea ppbuf(%rip),%rax; movzbq (%rax,%rbx),%rcx
    cmp $1,%r12; je pp_co_str
    cmp $2,%r12; je pp_co_line
    cmp $3,%r12; je pp_co_block
    cmp $34,%rcx; jne 1f; mov $1,%r12; jmp pp_co_next
1:  cmp $10,%rcx; jne 2f
    lea ppbuf(%rip),%rax; movb $32,(%rax,%rbx); jmp pp_co_next
2:  cmp $47,%rcx; jne pp_co_next
    lea 1(%rbx),%rax; cmp pp_outlen(%rip),%rax; jae pp_co_next
    lea ppbuf(%rip),%rdx; cmpb $47,(%rdx,%rax); je pp_co_line_start
    cmpb $42,(%rdx,%rax); jne pp_co_next
    mov $3,%r12; inc %rbx; jmp pp_co_next
pp_co_line_start:
    lea ppbuf(%rip),%rdx; movb $32,(%rdx,%rbx); movb $32,(%rdx,%rax)
    inc %rbx; mov $2,%r12; jmp pp_co_next
pp_co_str:
    cmp $92,%rcx; jne 1f; inc %rbx; jmp pp_co_next
1:  cmp $34,%rcx; jne pp_co_next; xor %r12,%r12; jmp pp_co_next
pp_co_line:
    lea ppbuf(%rip),%rax; movb $32,(%rax,%rbx)
    cmp $10,%rcx; jne pp_co_next; xor %r12,%r12; jmp pp_co_next
pp_co_block:
    cmp $10,%rcx; jne 1f
    lea ppbuf(%rip),%rax; movb $32,(%rax,%rbx)
1:  cmp $42,%rcx; jne pp_co_next
    lea 1(%rbx),%rax; cmp pp_outlen(%rip),%rax; jae pp_co_next
    lea ppbuf(%rip),%rdx; cmpb $47,(%rdx,%rax); jne pp_co_next
    inc %rbx; xor %r12,%r12
pp_co_next:
    inc %rbx; jmp pp_co_loop
pp_co_done:
    pop %r12; pop %rbx; ret
# shared scan for sig/refs readiness: rdi buf rsi s rdx e rcx depth
# r8 mode 0=sig (any B name blocks, depth>8 blocks)
#        1=refs (unemitted non-self B name blocks, depth>8 ready)
pp_ready_scan:
    push %rbp; mov %rsp,%rbp; sub $96,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,-8(%rbp); mov %rdx,-16(%rbp); mov %rcx,-24(%rbp)
    mov %r8,-32(%rbp); mov %rsi,%rbx
    cmpq $8,-24(%rbp); jbe pp_rs_loop
    cmpq $0,-32(%rbp); je pp_rs_no
    jmp pp_rs_yes
pp_rs_loop:
    cmp -16(%rbp),%rbx; jae pp_rs_yes
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rbx,%rdx
    call pp_skip_literal; cmp $0,%rax; jl 1f; mov %rax,%rbx
    jmp pp_rs_loop
1:  mov -8(%rbp),%rdi; movzbq (%rdi,%rbx),%r8
    call isident; jnc pp_rs_next
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov %rbx,%rdx
    call pp_ident_end; mov %rax,%r12
    xor %r13,%r13
pp_rs_b_loop:
    cmp pp_bcount(%rip),%r13; jae pp_rs_alias
    cmpq $0,-32(%rbp); je pp_rs_b_cmp
    cmp pp_refs_self(%rip),%r13; je pp_rs_b_next
    mov pp_refs_bflags(%rip),%rax; cmpb $0,(%rax,%r13); jne pp_rs_b_next
pp_rs_b_cmp:
    mov pp_btab(%rip),%rax; mov %r13,%rcx; shl $4,%rcx; add %rcx,%rax
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    mov (%rax),%rcx; mov 8(%rax),%r8; call pp_name_eq
    test %rax,%rax; jnz pp_rs_no
pp_rs_b_next:
    inc %r13; jmp pp_rs_b_loop
pp_rs_alias:
    mov -8(%rbp),%rdi; mov %rbx,%rsi; mov %r12,%rdx; sub %rbx,%rdx
    call pp_find_rename; cmp $0,%rax; jl pp_rs_ident_done
    lea pp_region+1245184(%rip),%r14; imul $48,%rax; add %rax,%r14
    cmpq $3,40(%r14); jb pp_rs_ident_done
    mov 24(%r14),%rdi; xor %rsi,%rsi; mov 32(%r14),%rdx
    mov -24(%rbp),%rcx; inc %rcx; mov -32(%rbp),%r8
    call pp_ready_scan; test %rax,%rax; jz pp_rs_no
pp_rs_ident_done:
    mov %r12,%rbx; jmp pp_rs_loop
pp_rs_next:
    inc %rbx; jmp pp_rs_loop
pp_rs_yes:
    mov $1,%rax; jmp pp_rs_ret
pp_rs_no:
    xor %eax,%eax
pp_rs_ret:
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx
    leave; ret
pp_sig_ready: # rdi buf rsi s rdx e rcx depth
    xor %r8,%r8; jmp pp_ready_scan
pp_refs_ready: # rdi buf rsi s rdx e rcx depth
    mov $1,%r8; jmp pp_ready_scan
pp_emit_decl: # rdi buf rsi end; current pp_it fn item
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    push %rbx; push %r12; push %r13
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    lea pp_it(%rip),%rax; cmpq $0,72(%rax); jne pp_ed_ret
    mov 32(%rax),%rcx; mov %rcx,-24(%rbp)
    mov 40(%rax),%rcx; mov %rcx,-32(%rbp)
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi
    mov -32(%rbp),%rdx; sub -24(%rbp),%rdx; mov $1,%rcx
    call pp_name_tab_has; test %rax,%rax; jnz pp_ed_ret
    mov pp_outlen(%rip),%rbx
    lea pp_s_decl_sp(%rip),%rdi; call pp_out_s
    lea pp_it(%rip),%rax; testq $8,48(%rax); jz 1f
    lea pp_s_async_sp(%rip),%rdi; call pp_out_s
1:  lea pp_it(%rip),%rax; testq $16,48(%rax); jz 2f
    lea pp_s_unsafe_sp(%rip),%rdi; call pp_out_s
2:  lea pp_it(%rip),%rax; testq $2,48(%rax); jz pp_ed_plain
    lea pp_s_fn_sp(%rip),%rdi; call pp_out_s
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi
    mov -32(%rbp),%rdx; sub -24(%rbp),%rdx; call pp_emit_mangled
    lea pp_it(%rip),%rax; mov 64(%rax),%rdx
    mov -8(%rbp),%rdi; mov -32(%rbp),%rsi; call pp_scan_range
    jmp pp_ed_done
pp_ed_plain:
    lea pp_it(%rip),%rax; mov 56(%rax),%rsi; mov 64(%rax),%rdx
    mov -8(%rbp),%rdi; call pp_scan_range
pp_ed_done:
    lea pp_s_semi_sp(%rip),%rdi; call pp_out_s
    mov %rbx,%rdi; call pp_compress_out
pp_ed_ret:
    pop %r13; pop %r12; pop %rbx; leave; ret
# CL4 segment phases (mirror of stage1 pp_segment)
pp_segment: # rdi buf rsi start rdx end
    push %rbp; mov %rsp,%rbp; sub $256,%rsp
    push %rbx; push %r12; push %r13; push %r14; push %r15
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    lea 1(%rsi),%rax; mov %rax,pp_seg_override(%rip)
    movq $0,-32(%rbp); movq $0,-40(%rbp); movq $0,-48(%rbp)
    mov -16(%rbp),%rax; mov %rax,-56(%rbp)
pp_seg_pass0:
    mov -8(%rbp),%rdi; mov -56(%rbp),%rsi; mov -24(%rbp),%rdx
    call pp_next_item
    cmp $-1,%rax; je pp_seg_fallback
    cmp $-2,%rax; je pp_seg_alloc
    incq -32(%rbp)
    lea pp_it(%rip),%rcx; cmpq $0,24(%rcx); je 1f
    cmpq $2,(%rcx); jne 2f; incq -40(%rbp)
2:  cmpq $4,(%rcx); jne 1f; incq -48(%rbp)
1:  mov %rax,-56(%rbp); jmp pp_seg_pass0
pp_seg_fallback:
    movq $0,pp_seg_override(%rip)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    call pp_scan_range; jmp pp_seg_ret
pp_seg_alloc:
    mov -40(%rbp),%rdi; shl $4,%rdi; add $16,%rdi
    call pp_arena_alloc; mov %rax,-64(%rbp); mov %rax,pp_btab(%rip)
    mov -40(%rbp),%rax; mov %rax,pp_bcount(%rip)
    mov -48(%rbp),%rdi; shl $5,%rdi; add $32,%rdi
    call pp_arena_alloc; mov %rax,-72(%rbp)
    movq $0,-80(%rbp); movq $0,-88(%rbp); movq $0,-96(%rbp)
    mov -16(%rbp),%rax; mov %rax,-56(%rbp)
pp_seg_pass1:
    mov -8(%rbp),%rdi; mov -56(%rbp),%rsi; mov -24(%rbp),%rdx
    call pp_next_item; cmp $0,%rax; jl pp_seg_alias_collide
    mov %rax,-104(%rbp)
    lea pp_it(%rip),%rcx; cmpq $0,24(%rcx); je pp_seg_pass1_next
    cmpq $2,(%rcx); jne pp_seg_p1_alias
    mov -64(%rbp),%rax; mov -80(%rbp),%rcx; shl $4,%rcx; add %rcx,%rax
    lea pp_it(%rip),%rcx; mov -8(%rbp),%rdx; add 32(%rcx),%rdx
    mov %rdx,(%rax)
    mov 40(%rcx),%rdx; sub 32(%rcx),%rdx; mov %rdx,8(%rax)
    incq -80(%rbp)
pp_seg_p1_alias:
    lea pp_it(%rip),%rcx; cmpq $4,(%rcx); jne pp_seg_p1_priv
    mov -72(%rbp),%rax; mov -88(%rbp),%rcx; shl $5,%rcx; add %rcx,%rax
    lea pp_it(%rip),%rcx
    mov 32(%rcx),%rdx; mov %rdx,(%rax)
    mov 40(%rcx),%rdx; mov %rdx,8(%rax)
    mov -96(%rbp),%rdx; mov %rdx,16(%rax)
    mov 80(%rcx),%rdx; mov %rdx,24(%rax)
    incq -88(%rbp)
pp_seg_p1_priv:
    lea pp_it(%rip),%rcx; testq $2,48(%rcx); jz pp_seg_p1_decl
    movq $0,-112(%rbp)
    cmpq $5,(%rcx); jne 1f; movq $1,-112(%rbp)
1:  cmpq $2,(%rcx); jne 2f; movq $1,-112(%rbp)
2:  cmpq $1,(%rcx); jne 3f
    cmpq $0,56(%rcx); je 3f; movq $1,-112(%rbp)
3:  cmpq $0,-112(%rbp); je pp_seg_p1_decl
    lea pp_it(%rip),%rcx; mov 40(%rcx),%rax; cmp 32(%rcx),%rax
    jbe pp_seg_p1_decl
    mov -8(%rbp),%rdi; mov 32(%rcx),%rsi; mov 40(%rcx),%rdx
    call pp_register_priv_once
pp_seg_p1_decl:
    lea pp_it(%rip),%rcx; cmpq $3,(%rcx); jne pp_seg_pass1_next
    mov 40(%rcx),%rax; cmp 32(%rcx),%rax; jbe pp_seg_pass1_next
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; mov 80(%rcx),%rdx
    call pp_ident_end; mov %rax,-112(%rbp)
    lea pp_it(%rip),%rcx
    mov -8(%rbp),%rdi; mov 80(%rcx),%rsi
    mov -112(%rbp),%rdx; sub 80(%rcx),%rdx
    PPKW3 decl; test %rax,%rax; jz pp_seg_pass1_next
    lea pp_it(%rip),%rcx
    mov -8(%rbp),%rdi; mov 32(%rcx),%rsi
    mov 40(%rcx),%rdx; sub 32(%rcx),%rdx; mov $1,%rcx
    call pp_name_tab_add
pp_seg_pass1_next:
    incq -96(%rbp)
    mov -104(%rbp),%rax; mov %rax,-56(%rbp); jmp pp_seg_pass1
pp_seg_alias_collide:
    cmpq $0,-48(%rbp); je pp_seg_phase_a
    movq $0,-96(%rbp)
    mov -16(%rbp),%rax; mov %rax,-56(%rbp)
pp_seg_ac_loop:
    mov -8(%rbp),%rdi; mov -56(%rbp),%rsi; mov -24(%rbp),%rdx
    call pp_next_item; cmp $0,%rax; jl pp_seg_alias_reg
    mov %rax,-104(%rbp)
    lea pp_it(%rip),%rcx; cmpq $0,24(%rcx); je pp_seg_ac_next
    mov 40(%rcx),%rax; cmp 32(%rcx),%rax; jbe pp_seg_ac_next
    movq $0,-112(%rbp)
pp_seg_ac_inner:
    mov -112(%rbp),%rax; cmp -48(%rbp),%rax; jae pp_seg_ac_next
    mov -72(%rbp),%rax; mov -112(%rbp),%rcx; shl $5,%rcx; add %rcx,%rax
    mov 16(%rax),%rcx; cmp -96(%rbp),%rcx; je pp_seg_ac_inner_next
    mov %rax,-120(%rbp)
    lea pp_it(%rip),%rcx
    mov -8(%rbp),%rdi; mov 32(%rcx),%rsi
    mov 40(%rcx),%rdx; sub 32(%rcx),%rdx
    mov -120(%rbp),%rax; mov -8(%rbp),%rcx; add (%rax),%rcx
    mov 8(%rax),%r8; sub (%rax),%r8; call pp_name_eq
    test %rax,%rax; jz pp_seg_ac_inner_next
    mov -120(%rbp),%rax; mov (%rax),%rsi
    mov -8(%rbp),%rdi; call pp_alias_die
pp_seg_ac_inner_next:
    incq -112(%rbp); jmp pp_seg_ac_inner
pp_seg_ac_next:
    incq -96(%rbp)
    mov -104(%rbp),%rax; mov %rax,-56(%rbp); jmp pp_seg_ac_loop
pp_seg_alias_reg:
    mov -16(%rbp),%rax; mov %rax,-56(%rbp)
pp_seg_ar_loop:
    mov -8(%rbp),%rdi; mov -56(%rbp),%rsi; mov -24(%rbp),%rdx
    call pp_next_item; cmp $0,%rax; jl pp_seg_phase_a
    mov %rax,-104(%rbp)
    lea pp_it(%rip),%rcx; cmpq $0,24(%rcx); je pp_seg_ar_next
    cmpq $4,(%rcx); jne pp_seg_ar_next
    mov 48(%rcx),%rcx; and $1,%rcx
    lea pp_it(%rip),%rax; mov 80(%rax),%rsi
    mov -8(%rbp),%rdi; mov -24(%rbp),%rdx
    call pp_alias_register
pp_seg_ar_next:
    mov -104(%rbp),%rax; mov %rax,-56(%rbp); jmp pp_seg_ar_loop
pp_seg_phase_a:
    mov -16(%rbp),%rax; mov %rax,-56(%rbp)
pp_seg_a_loop:
    mov -8(%rbp),%rdi; mov -56(%rbp),%rsi; mov -24(%rbp),%rdx
    call pp_next_item; cmp $0,%rax; jl pp_seg_decl1
    mov %rax,-104(%rbp)
    lea pp_it(%rip),%rcx; cmpq $0,24(%rcx); je pp_seg_a_next
    cmpq $1,(%rcx); jne pp_seg_a_next
    mov pp_outlen(%rip),%rax; mov %rax,-112(%rbp)
    lea pp_it(%rip),%rcx; mov 8(%rcx),%rsi; mov 16(%rcx),%rdx
    mov -8(%rbp),%rdi; call pp_scan_range
    mov -112(%rbp),%rdi; call pp_compress_out
    mov $32,%rdi; call pp_out_c
pp_seg_a_next:
    mov -104(%rbp),%rax; mov %rax,-56(%rbp); jmp pp_seg_a_loop
pp_seg_decl1:
    mov -32(%rbp),%rdi; add $8,%rdi; call pp_arena_alloc
    mov %rax,-128(%rbp)
    cmpq $0,-40(%rbp); je pp_seg_phase_b
    movq $0,-96(%rbp)
    mov -16(%rbp),%rax; mov %rax,-56(%rbp)
pp_seg_d1_loop:
    mov -8(%rbp),%rdi; mov -56(%rbp),%rsi; mov -24(%rbp),%rdx
    call pp_next_item; cmp $0,%rax; jl pp_seg_phase_b
    mov %rax,-104(%rbp)
    lea pp_it(%rip),%rcx; cmpq $0,24(%rcx); je pp_seg_d1_next
    cmpq $5,(%rcx); jne pp_seg_d1_next
    cmpq $0,72(%rcx); jne pp_seg_d1_next
    mov -8(%rbp),%rdi; mov 56(%rcx),%rsi; mov 64(%rcx),%rdx
    xor %rcx,%rcx; call pp_sig_ready; test %rax,%rax; jz pp_seg_d1_next
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; call pp_emit_decl
    mov -128(%rbp),%rax; mov -96(%rbp),%rcx; movb $1,(%rax,%rcx)
pp_seg_d1_next:
    incq -96(%rbp)
    mov -104(%rbp),%rax; mov %rax,-56(%rbp); jmp pp_seg_d1_loop
pp_seg_phase_b:
    mov -40(%rbp),%rdi; add $8,%rdi; call pp_arena_alloc
    mov %rax,-136(%rbp)
    movq $0,-144(%rbp); movq $0,-152(%rbp)
pp_seg_b_outer:
    mov -144(%rbp),%rax; cmp -40(%rbp),%rax; jae pp_seg_decl2
    movq $0,-160(%rbp); movq $0,-168(%rbp)
    mov -16(%rbp),%rax; mov %rax,-56(%rbp)
pp_seg_b_loop:
    mov -8(%rbp),%rdi; mov -56(%rbp),%rsi; mov -24(%rbp),%rdx
    call pp_next_item; cmp $0,%rax; jl pp_seg_b_pass_done
    mov %rax,-104(%rbp)
    lea pp_it(%rip),%rcx; cmpq $0,24(%rcx); je pp_seg_b_next
    cmpq $2,(%rcx); jne pp_seg_b_next
    mov -136(%rbp),%rax; mov -168(%rbp),%rcx
    cmpb $0,(%rax,%rcx); jne pp_seg_b_count
    movq $1,-176(%rbp)
    cmpq $64,-40(%rbp); ja pp_seg_b_ready
    cmpq $0,-152(%rbp); jne pp_seg_b_ready
    mov -168(%rbp),%rax; mov %rax,pp_refs_self(%rip)
    mov -136(%rbp),%rax; mov %rax,pp_refs_bflags(%rip)
    lea pp_it(%rip),%rcx
    mov -8(%rbp),%rdi; mov 8(%rcx),%rsi; mov 16(%rcx),%rdx
    xor %rcx,%rcx; call pp_refs_ready; mov %rax,-176(%rbp)
pp_seg_b_ready:
    cmpq $0,-176(%rbp); je pp_seg_b_count
    mov pp_outlen(%rip),%rax; mov %rax,-112(%rbp)
    lea pp_it(%rip),%rcx; mov 8(%rcx),%rsi; mov 16(%rcx),%rdx
    mov -8(%rbp),%rdi; call pp_scan_range
    mov -112(%rbp),%rdi; call pp_compress_out
    mov $32,%rdi; call pp_out_c
    mov -136(%rbp),%rax; mov -168(%rbp),%rcx; movb $1,(%rax,%rcx)
    incq -144(%rbp); movq $1,-160(%rbp)
pp_seg_b_count:
    incq -168(%rbp)
pp_seg_b_next:
    mov -104(%rbp),%rax; mov %rax,-56(%rbp); jmp pp_seg_b_loop
pp_seg_b_pass_done:
    cmpq $0,-160(%rbp); jne pp_seg_b_outer
    movq $1,-152(%rbp); jmp pp_seg_b_outer
pp_seg_decl2:
    movq $0,-96(%rbp)
    mov -16(%rbp),%rax; mov %rax,-56(%rbp)
pp_seg_d2_loop:
    mov -8(%rbp),%rdi; mov -56(%rbp),%rsi; mov -24(%rbp),%rdx
    call pp_next_item; cmp $0,%rax; jl pp_seg_phase_c
    mov %rax,-104(%rbp)
    lea pp_it(%rip),%rcx; cmpq $0,24(%rcx); je pp_seg_d2_next
    cmpq $5,(%rcx); jne pp_seg_d2_next
    mov -128(%rbp),%rax; mov -96(%rbp),%rcx
    cmpb $0,(%rax,%rcx); jne pp_seg_d2_next
    mov -8(%rbp),%rdi; mov -24(%rbp),%rsi; call pp_emit_decl
pp_seg_d2_next:
    incq -96(%rbp)
    mov -104(%rbp),%rax; mov %rax,-56(%rbp); jmp pp_seg_d2_loop
pp_seg_phase_c:
    mov -16(%rbp),%rax; mov %rax,-184(%rbp); mov %rax,-56(%rbp)
pp_seg_c_loop:
    mov -8(%rbp),%rdi; mov -56(%rbp),%rsi; mov -24(%rbp),%rdx
    call pp_next_item; cmp $0,%rax; jl pp_seg_c_tail
    mov %rax,-104(%rbp)
    lea pp_it(%rip),%rcx; mov 8(%rcx),%rax; cmp -184(%rbp),%rax
    jbe pp_seg_c_item
    mov -8(%rbp),%rdi; mov -184(%rbp),%rsi; mov %rax,%rdx
    call pp_scan_range
pp_seg_c_item:
    movq $0,-176(%rbp)
    lea pp_it(%rip),%rcx; cmpq $0,24(%rcx); je pp_seg_c_emit
    cmpq $3,(%rcx); je pp_seg_c_yes
    cmpq $5,(%rcx); jne pp_seg_c_emit
pp_seg_c_yes:
    movq $1,-176(%rbp)
pp_seg_c_emit:
    cmpq $0,-176(%rbp); je pp_seg_c_newlines
    lea pp_it(%rip),%rcx; mov 8(%rcx),%rsi; mov 16(%rcx),%rdx
    mov -8(%rbp),%rdi; call pp_scan_range
    jmp pp_seg_c_done_item
pp_seg_c_newlines:
    lea pp_it(%rip),%rcx; mov 8(%rcx),%rbx
pp_seg_c_nl_loop:
    lea pp_it(%rip),%rcx; cmp 16(%rcx),%rbx; jae pp_seg_c_done_item
    mov -8(%rbp),%rdi; cmpb $10,(%rdi,%rbx); jne 1f
    mov $10,%rdi; call pp_out_c
1:  inc %rbx; jmp pp_seg_c_nl_loop
pp_seg_c_done_item:
    lea pp_it(%rip),%rcx; mov 16(%rcx),%rax; mov %rax,-184(%rbp)
    mov -104(%rbp),%rax; mov %rax,-56(%rbp); jmp pp_seg_c_loop
pp_seg_c_tail:
    mov -24(%rbp),%rax; cmp -184(%rbp),%rax; jbe pp_seg_finish
    mov -8(%rbp),%rdi; mov -184(%rbp),%rsi; mov -24(%rbp),%rdx
    call pp_scan_range
pp_seg_finish:
    movq $0,pp_seg_override(%rip)
pp_seg_ret:
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx
    leave; ret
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
    call pp_segment
    cmp pp_outlen(%rip),%r15; jae pp_run_next
    lea pp_region+3407872(%rip),%rax
    mov -16(%rbp),%rcx; imul $24,%rcx; add %rcx,%rax
    mov %r15,(%rax)
    mov pp_outlen(%rip),%rcx; mov %rcx,8(%rax)
    mov %r14,16(%rax)
    lea seg_line_tab(%rip),%rax; mov -8(%rbp),%rcx; shl $4,%rcx; add %rcx,%rax
    lea pp_region+3606528(%rip),%rdx; mov -16(%rbp),%rcx; shl $4,%rcx; add %rcx,%rdx
    mov (%rax),%rcx; mov %rcx,(%rdx)
    mov 8(%rax),%rcx; mov %rcx,8(%rdx)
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
    lea pp_region+3606528(%rip),%rax; mov %rbx,%rcx; shl $4,%rcx; add %rcx,%rax
    lea seg_line_tab(%rip),%rdx; add %rcx,%rdx
    mov (%rax),%rcx; mov %rcx,(%rdx)
    mov 8(%rax),%rcx; mov %rcx,8(%rdx)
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
    lea lang_inline_param(%rip),%r8; movq $0,(%r8,%rcx,8)
    lea lang_var_lt_len(%rip),%r8; movq $0,(%r8,%rcx,8)
    lea lang_var_lt_ptr(%rip),%r8; movq $0,(%r8,%rcx,8)
    lea dropflag_slot(%rip),%r8; movq $0,(%r8,%rcx,8)
    lea dropflag_cand(%rip),%r8; movq $0,(%r8,%rcx,8)
    # f64 vars take xmm8-15 (slot 5000-5007) unless borrowed/method
    # receiver name was pre-scanned (needs a memory home) or pool full.
    cmpq $28,new_type(%rip); jne 14f
    mov (%rsi),%rax; mov 8(%rsi),%rdx; push %rsi; call fborrow_has; pop %rsi
    test %rax,%rax; jnz 11f
    mov (%rsi),%rax; mov 8(%rsi),%rdx; push %rsi; call lang_lb_has; pop %rsi
    test %rax,%rax; jnz 11f
    cmpq $8,xmmcount(%rip); jae 14f
    mov xmmcount(%rip),%rax; add $5000,%rax; mov %rax,16(%rsi)
    incq xmmcount(%rip); incq varcount(%rip); ret
14:
    # speed2: inline ref param takes register even if caller var
    # of same name is loop-borrowed (no &&T: param slot never borrowed)
    cmpq $0,inline_param_pending(%rip); je 141f
    movq $0,inline_param_pending(%rip)
    cmpq $4,new_type(%rip); je 142f; cmpq $5,new_type(%rip); je 142f
    cmpq $11,new_type(%rip); je 142f; cmpq $12,new_type(%rip); je 142f
    # CL48: inline scalar param too (inline body contains no borrow
    # of it; caller fborrow list names a different var)
    cmpq $1,new_type(%rip); je 142f; cmpq $2,new_type(%rip); jne 141f
142: jmp 10f
141:
    # loop-borrowed vars pre-demoted to shadow slot
    mov (%rsi),%rax; mov 8(%rsi),%rdx; push %rsi; call lang_lb_has; pop %rsi
    test %rax,%rax; jnz 11f
    # CL48: borrowed scalar var pre-demoted (conditional-borrow
    # reg->slot sync may not run, later accesses read the shadow slot)
    cmpq $1,new_type(%rip); je 143f; cmpq $2,new_type(%rip); jne 144f
143: cmpq $0,fborrow_overflow(%rip); jne 11f
    mov (%rsi),%rax; mov 8(%rsi),%rdx; push %rsi; call fborrow_has; pop %rsi
    test %rax,%rax; jnz 11f
144:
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

