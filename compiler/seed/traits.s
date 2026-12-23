# Pirbaba seed compiler module: traits (included by compiler/seed/main.s, in order).
# ---- traits/impl/methods (mirror stage1) ----
# Trait entry 2048B: name ptr/len, nmethods; method i at +24+i*256:
# name ptr/len, recv, nparams, param kinds x6, param auxs x6, ret kind,
# ret aux, has_default, sig_start, sig_end, body_start, body_end (ptrs).
# Impl entry 128B: trait, type kind, type aux. Method entry 128B:
# type kind, type aux, name ptr/len, trait, recv, fn idx.
die_trait:
    lea m_tr_en(%rip),%rax; mov %rax,err_en(%rip)
    lea m_tr_bn(%rip),%rax; mov %rax,err_bn(%rip)
    lea m_tr_bl(%rip),%rax; mov %rax,err_bl(%rip); jmp diag
trm_xptr: # rdi trait-method entry, rsi param idx>=6 -> rax record
    lea tr_traits(%rip),%rcx; mov %rdi,%rax; sub %rcx,%rax
    xor %rdx,%rdx; mov $2048,%rcx; div %rcx # rax tidx, rdx off
    imul $8,%rax; mov %rdx,%rcx; sub $24,%rcx; shr $8,%rcx; add %rcx,%rax
    imul $6,%rax; mov %rsi,%rcx; sub $6,%rcx; add %rcx,%rax
    shl $4,%rax; lea trm_param_x(%rip),%rcx; add %rcx,%rax; ret
trm_ptype: # rdi entry rsi idx -> rax type
    cmp $6,%rsi; jae 1f; mov 32(%rdi,%rsi,8),%rax; ret
1:  call trm_xptr; mov (%rax),%rax; ret
trm_paux: # rdi entry rsi idx -> rax aux
    cmp $6,%rsi; jae 1f; mov 80(%rdi,%rsi,8),%rax; ret
1:  call trm_xptr; mov 8(%rax),%rax; ret
trm_pset: # rdi entry rsi idx rdx type rcx aux
    cmp $6,%rsi; jae 1f
    mov %rdx,32(%rdi,%rsi,8); mov %rcx,80(%rdi,%rsi,8); ret
1:  push %rdx; push %rcx; call trm_xptr; pop %rcx; pop %rdx
    mov %rdx,(%rax); mov %rcx,8(%rax); ret
tr_name_eq: # rdi p1 rsi l1 rdx p2 rcx l2 -> rax 1/0
    cmp %rcx,%rsi; jne 9f; xor %rax,%rax
1:  cmp %rsi,%rax; jae 8f; mov (%rdi,%rax),%r8b; cmp %r8b,(%rdx,%rax); jne 9f
    inc %rax; jmp 1b
8:  mov $1,%rax; ret
9:  xor %eax,%eax; ret
tr_arena_put: # rdi ptr rsi len -> rax ptr
    mov tr_arena_next(%rip),%rax; test %rax,%rax; jnz 1f
    lea tr_arena(%rip),%rax; mov %rax,tr_arena_next(%rip)
1:  lea tr_arena(%rip),%rcx; add $500000,%rcx
    mov %rax,%rdx; add %rsi,%rdx; cmp %rcx,%rdx; ja die
    xor %rcx,%rcx
2:  cmp %rsi,%rcx; jae 3f; mov (%rdi,%rcx),%r8b; mov %r8b,(%rax,%rcx)
    inc %rcx; jmp 2b
3:  add %rsi,tr_arena_next(%rip); ret
tr_arena_puts: # rdi cstr -> rax ptr, tr_aux_out len
    xor %rsi,%rsi
1:  cmpb $0,(%rdi,%rsi); je 2f; inc %rsi; jmp 1b
2:  mov %rsi,tr_aux_out(%rip); jmp tr_arena_put
tr_type_name: # rdi tk rsi taux -> rax ptr, tr_aux_out len
    cmp $1,%rdi; jne 1f; lea s_tr_i64(%rip),%rdi; jmp tr_arena_puts
1:  cmp $2,%rdi; jne 11f; lea s_tr_bool(%rip),%rdi; jmp tr_arena_puts
11: cmp $28,%rdi; jne 2f; lea s_tr_f64(%rip),%rdi; jmp tr_arena_puts
2:  mov %rsi,%rax; cmp $7,%rdi; je 21f; call struct_entry; jmp 22f
21: call enum_entry
22:
    mov 8(%rax),%rcx; mov %rcx,tr_aux_out(%rip)
    mov (%rax),%rdi; mov %rcx,%rsi; jmp tr_arena_put
tr_mangle: # rdi mptr rsi mlen (ctx globals) -> rax ptr rdx len
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    mov tr_arena_next(%rip),%rax; test %rax,%rax; jnz 1f
    lea tr_arena(%rip),%rax; mov %rax,tr_arena_next(%rip)
1:  mov %rax,-24(%rbp)
    mov tr_ctx_kind(%rip),%rdi; mov tr_ctx_aux(%rip),%rsi; call tr_type_name
    lea s_tr_us(%rip),%rdi; call tr_arena_puts
    cmpq $0,tr_ctx_trait(%rip); jl 2f
    lea tr_traits(%rip),%rax; mov tr_ctx_trait(%rip),%rcx; shl $11,%rcx
    add %rcx,%rax; mov (%rax),%rdi; mov 8(%rax),%rsi; call tr_arena_put
    lea s_tr_us(%rip),%rdi; call tr_arena_puts
2:  mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call tr_arena_put
    cmpq $0,tr_ctx_trait(%rip); jge 21f # CL12 inherent overload suffix
    lea s_ov_us(%rip),%rdi; call tr_arena_puts
    mov tr_ov_hash(%rip),%rdi; call tr_arena_putnum
21: cmpq $6,tr_ctx_kind(%rip); je 3f; cmpq $7,tr_ctx_kind(%rip); jne 9f
3:  mov tr_ctx_kind(%rip),%rdi; mov tr_ctx_aux(%rip),%rsi
    call decl_entry_for; cmpq $2,296(%rax); jne 9f
    mov %rax,-32(%rbp); movq $0,-40(%rbp)
4:  mov -32(%rbp),%rax; mov -40(%rbp),%rcx; cmp 280(%rax),%rcx; jae 9f
    lea s_tr_us(%rip),%rdi; call tr_arena_puts
    mov -32(%rbp),%rax; lea 384(%rax),%rcx; mov -40(%rbp),%rdx
    shl $4,%rdx; add %rdx,%rcx; mov (%rcx),%rdi; call tr_arena_putnum
    lea s_tr_us(%rip),%rdi; call tr_arena_puts
    mov -32(%rbp),%rax; lea 384(%rax),%rcx; mov -40(%rbp),%rdx
    shl $4,%rdx; add %rdx,%rcx; mov 8(%rcx),%rdi; call tr_arena_putnum
    incq -40(%rbp); jmp 4b
9:  mov -24(%rbp),%rax; mov tr_arena_next(%rip),%rdx; sub %rax,%rdx
    leave; ret
tr_find_trait: # rdi ptr rsi len -> rax idx or -1
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); xor %rbx,%rbx
1:  cmp tr_trait_count(%rip),%rbx; jae 9f
    lea tr_traits(%rip),%rax; mov %rbx,%rcx; shl $11,%rcx; add %rcx,%rax
    mov (%rax),%rdi; mov 8(%rax),%rsi; mov -8(%rbp),%rdx; mov -16(%rbp),%rcx
    call tr_name_eq; test %rax,%rax; jnz 8f; inc %rbx; jmp 1b
8:  mov %rbx,%rax; pop %rbx; leave; ret
9:  mov $-1,%rax; pop %rbx; leave; ret
# ---- helpers: supertraits, assoc types, generic params ----
tr_trait_entry: # rdi idx -> rax entry
    lea tr_traits(%rip),%rax; mov %rdi,%rcx; shl $11,%rcx; add %rcx,%rax; ret
tr_ref_kind: # rdi base kind rsi mut -> rax ref kind or 0
    cmp $1,%rdi; je 1f; cmp $2,%rdi; je 2f; cmp $28,%rdi; je 3f
    cmp $6,%rdi; je 4f; cmp $7,%rdi; je 5f; cmp $13,%rdi; je 6f
    cmp $18,%rdi; je 7f; cmp $33,%rdi; je 8f; xor %eax,%eax; ret
1:  mov $4,%rax; test %rsi,%rsi; jz 9f; mov $5,%rax; ret
2:  mov $26,%rax; test %rsi,%rsi; jz 9f; mov $27,%rax; ret
3:  mov $29,%rax; test %rsi,%rsi; jz 9f; mov $30,%rax; ret
4:  mov $11,%rax; test %rsi,%rsi; jz 9f; mov $12,%rax; ret
5:  mov $31,%rax; test %rsi,%rsi; jz 9f; mov $32,%rax; ret
6:  mov $16,%rax; test %rsi,%rsi; jz 9f; mov $17,%rax; ret
7:  mov $19,%rax; test %rsi,%rsi; jz 9f; mov $20,%rax; ret
8:  mov $34,%rax; test %rsi,%rsi; jz 9f; mov $35,%rax; ret
9:  ret
tr_deref_kind: # rdi ref kind -> rax base kind or 0
    cmp $4,%rdi; je 1f; cmp $5,%rdi; je 1f
    cmp $26,%rdi; je 2f; cmp $27,%rdi; je 2f
    cmp $29,%rdi; je 3f; cmp $30,%rdi; je 3f
    cmp $11,%rdi; je 4f; cmp $12,%rdi; je 4f
    cmp $31,%rdi; je 5f; cmp $32,%rdi; je 5f
    cmp $16,%rdi; je 6f; cmp $17,%rdi; je 6f
    cmp $19,%rdi; je 7f; cmp $20,%rdi; je 7f
    cmp $34,%rdi; je 8f; cmp $35,%rdi; je 8f
    xor %eax,%eax; ret
1:  mov $1,%rax; ret
2:  mov $2,%rax; ret
3:  mov $28,%rax; ret
4:  mov $6,%rax; ret
5:  mov $7,%rax; ret
6:  mov $13,%rax; ret
7:  mov $18,%rax; ret
8:  mov $33,%rax; ret
tr_base_cat: # rdi kind -> rax category kind
    cmp $11,%rdi; je 1f; cmp $12,%rdi; je 1f
    cmp $31,%rdi; je 2f; cmp $32,%rdi; je 2f
    mov %rdi,%rax; ret
1:  mov $6,%rax; ret
2:  mov $7,%rax; ret
tr_decl_base: # rdi kind rsi aux -> rax base decl idx, rdx decl kind296
    push %rbp; mov %rsp,%rbp; sub $16,%rsp
    mov %rsi,-8(%rbp); call decl_entry_for
    mov 296(%rax),%rdx; cmp $2,%rdx; jne 1f
    mov 288(%rax),%rax; leave; ret
1:  mov -8(%rbp),%rax; leave; ret
tr_type_covers: # rdi entry k rsi entry aux rdx query k rcx query aux -> 1/0
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    call tr_base_cat; mov %rax,-40(%rbp)
    mov -24(%rbp),%rdi; call tr_base_cat; cmp -40(%rbp),%rax; jne 9f
    cmpq $6,-40(%rbp); je 1f; cmpq $7,-40(%rbp); je 1f
    mov $1,%rax; leave; ret
1:  mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call tr_decl_base
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp)
    mov -24(%rbp),%rdi; mov -32(%rbp),%rsi; call tr_decl_base
    cmp -40(%rbp),%rax; jne 9f
    mov -16(%rbp),%rax; cmp -32(%rbp),%rax; je 8f
    cmpq $1,-48(%rbp); je 8f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call type_has_param
    test %rax,%rax; jz 9f
    mov -24(%rbp),%rdi; mov -32(%rbp),%rsi; call type_has_param
    test %rax,%rax; jnz 9f
8:  mov $1,%rax; leave; ret
9:  xor %eax,%eax; leave; ret
tr_type_overlap: # rdi ak rsi aaux rdx bk rcx baux -> 1/0
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    call tr_type_covers; test %rax,%rax; jnz 8f
    mov -24(%rbp),%rdi; mov -32(%rbp),%rsi; mov -8(%rbp),%rdx; mov -16(%rbp),%rcx
    call tr_type_covers; leave; ret
8:  mov $1,%rax; leave; ret
tr_is_super: # rdi sub rsi super -> 1 if super reachable via supertraits
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); xor %rbx,%rbx
1:  lea tr_super_n(%rip),%rax; mov -8(%rbp),%rcx
    cmp (%rax,%rcx,8),%rbx; jae 9f
    lea tr_supers(%rip),%rax; mov -8(%rbp),%rcx; shl $2,%rcx; add %rbx,%rcx
    mov (%rax,%rcx,8),%rax; cmp -16(%rbp),%rax; je 8f
    mov %rax,%rdi; mov -16(%rbp),%rsi; push %rbx; call tr_is_super; pop %rbx
    test %rax,%rax; jnz 8f; inc %rbx; jmp 1b
8:  mov $1,%rax; pop %rbx; leave; ret
9:  xor %eax,%eax; pop %rbx; leave; ret
tr_trait_has: # rdi sub rsi target -> 1 if sub==target or target is super
    cmp %rsi,%rdi; je 1f; jmp tr_is_super
1:  mov $1,%rax; ret
# GAT helpers. Param kind 0 none, 1 lifetime, 2 type.
gat_parse_decl_param: # pos after assoc name -> rax pkind, gat_name_*
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    movq $0,gat_name_ptr(%rip); movq $0,gat_name_len(%rip)
    mov $60,%rdi; call acceptc; test %rax,%rax; jz 9f
    movq $2,-8(%rbp)
    mov $39,%rdi; call acceptc; test %rax,%rax; jz 1f
    movq $1,-8(%rbp)
1:  call peekident; test %rdx,%rdx; jz die_trait
    mov %rax,gat_name_ptr(%rip); mov %rdx,gat_name_len(%rip)
    add %rdx,pos(%rip)
    mov $62,%rdi; call expectc
    mov -8(%rbp),%rax; leave; ret
9:  xor %eax,%eax; leave; ret
gat_pkind_of: # rdi nameptr rsi namelen -> rax pkind or -1 (any trait)
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx; push %r12
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); xor %rbx,%rbx
1:  cmp tr_trait_count(%rip),%rbx; jae 9f
    xor %r12,%r12
2:  lea tr_assoc_n(%rip),%rax; cmp (%rax,%rbx,8),%r12; jae 3f
    lea tr_assoc_ptrs(%rip),%rax; mov %rbx,%rcx; shl $2,%rcx; add %r12,%rcx
    mov (%rax,%rcx,8),%rdi
    lea tr_assoc_lens(%rip),%rax; mov %rbx,%rcx; shl $2,%rcx; add %r12,%rcx
    mov (%rax,%rcx,8),%rsi; mov -8(%rbp),%rdx; mov -16(%rbp),%rcx
    push %rbx; push %r12; call tr_name_eq; pop %r12; pop %rbx
    test %rax,%rax; jz 21f
    lea tr_assoc_pkind(%rip),%rax; mov %rbx,%rcx; shl $2,%rcx; add %r12,%rcx
    mov (%rax,%rcx,8),%rax; pop %r12; pop %rbx; leave; ret
21: inc %r12; jmp 2b
3:  inc %rbx; jmp 1b
9:  mov $-1,%rax; pop %r12; pop %rbx; leave; ret
gat_subst_binding: # rdi bk rsi baux rdx slot rcx argk r8 argaux
    # -> rax kind rdx aux; substitute arg for param slot in binding
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp); mov %r8,-40(%rbp)
    mov subst_n(%rip),%rax; mov %rax,-48(%rbp)
    lea subst_kind(%rip),%rax; mov -24(%rbp),%rcx; mov (%rax,%rcx,8),%rax
    mov %rax,-56(%rbp)
    lea subst_aux(%rip),%rax; mov -24(%rbp),%rcx; mov (%rax,%rcx,8),%rax
    mov %rax,-64(%rbp)
    mov -24(%rbp),%rax; inc %rax; cmp subst_n(%rip),%rax; jbe 1f
    mov %rax,subst_n(%rip)
1:  lea subst_kind(%rip),%rax; mov -24(%rbp),%rcx
    mov -32(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea subst_aux(%rip),%rax; mov -24(%rbp),%rcx
    mov -40(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call subst_type
    mov %rax,-8(%rbp); mov %rdx,-16(%rbp)
    mov -48(%rbp),%rax; mov %rax,subst_n(%rip)
    lea subst_kind(%rip),%rax; mov -24(%rbp),%rcx
    mov -56(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea subst_aux(%rip),%rax; mov -24(%rbp),%rcx
    mov -64(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    mov -8(%rbp),%rax; mov -16(%rbp),%rdx; leave; ret
gat_param_mask: # rdi kind rsi aux -> rax bitmask of param slots mentioned
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); movq $0,-24(%rbp)
    cmp $13,%rdi; je 13f; cmp $16,%rdi; je 13f; cmp $17,%rdi; je 13f
    cmp $9,%rdi; je 9f; cmp $10,%rdi; je 10f
    cmp $6,%rdi; je 6f; cmp $7,%rdi; je 6f
    cmp $49,%rdi; je 38f
    cmp $36,%rdi; je 36f; cmp $37,%rdi; je 36f
    xor %eax,%eax; pop %rbx; leave; ret
13: mov $1,%rax; mov -16(%rbp),%rcx; cmp $8,%rcx; jae 131f
    shl %cl,%rax; pop %rbx; leave; ret
131: mov $255,%rax; pop %rbx; leave; ret
9:  cmpq $0,-16(%rbp); je 91f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call gat_param_mask
    pop %rbx; leave; ret
91: xor %eax,%eax; pop %rbx; leave; ret
10: cmpq $0,-16(%rbp); je 91b
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call gat_param_mask; mov %rax,-24(%rbp)
    mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call gat_param_mask
    or -24(%rbp),%rax; pop %rbx; leave; ret
39: mov -16(%rbp),%rdi; mov $1,%rsi; call pool_arg; cmp $0,%rax; jl 8f
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call type_has_param; jmp 99f
38: mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call gat_param_mask; mov %rax,-24(%rbp)
    lea typepool(%rip),%rax; mov -16(%rbp),%rcx; dec %rcx; shl $6,%rcx
    add %rcx,%rax; mov 40(%rax),%rdi; mov 48(%rax),%rsi
    call gat_param_mask
    or -24(%rbp),%rax; pop %rbx; leave; ret
36: cmpq $0,-16(%rbp); je 91b
    mov -16(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call gat_param_mask
    pop %rbx; leave; ret
6:  mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call decl_entry_for
    cmpq $2,296(%rax); jne 91b
    mov %rax,-32(%rbp); xor %rbx,%rbx
61: mov -32(%rbp),%rax; cmp 280(%rax),%rbx; jae 62f
    lea 384(%rax),%rcx; mov %rbx,%rdx; shl $4,%rdx; add %rdx,%rcx
    mov (%rcx),%rdi; mov 8(%rcx),%rsi; push %rbx
    call gat_param_mask; pop %rbx; or %rax,-24(%rbp)
    inc %rbx; jmp 61b
62: mov -24(%rbp),%rax; pop %rbx; leave; ret
tr_assoc_decl: # rdi tidx rsi nameptr rdx namelen -> rax 1/0, assoc_owner
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); xor %rbx,%rbx
1:  lea tr_assoc_n(%rip),%rax; mov -8(%rbp),%rcx
    cmp (%rax,%rcx,8),%rbx; jae 2f
    lea tr_assoc_ptrs(%rip),%rax; mov -8(%rbp),%rcx; shl $2,%rcx; add %rbx,%rcx
    mov (%rax,%rcx,8),%rdi
    lea tr_assoc_lens(%rip),%rax; mov -8(%rbp),%rcx; shl $2,%rcx; add %rbx,%rcx
    mov (%rax,%rcx,8),%rsi; mov -16(%rbp),%rdx; mov -24(%rbp),%rcx
    push %rbx; call tr_name_eq; pop %rbx
    test %rax,%rax; jz 11f
    mov -8(%rbp),%rax; mov %rax,assoc_owner(%rip)
    mov $1,%rax; pop %rbx; leave; ret
11: inc %rbx; jmp 1b
2:  xor %rbx,%rbx
21: lea tr_super_n(%rip),%rax; mov -8(%rbp),%rcx
    cmp (%rax,%rcx,8),%rbx; jae 9f
    lea tr_supers(%rip),%rax; mov -8(%rbp),%rcx; shl $2,%rcx; add %rbx,%rcx
    mov (%rax,%rcx,8),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    push %rbx; call tr_assoc_decl; pop %rbx
    test %rax,%rax; jnz 8f; inc %rbx; jmp 21b
8:  mov $1,%rax; pop %rbx; leave; ret
9:  xor %eax,%eax; pop %rbx; leave; ret
tr_assoc_lookup: # rdi hint(-1 any) rsi tk rdx taux rcx name r8 namelen
    # -> rax 0 none 1 resolved 2 unresolved; assoc_out_kind/aux
    push %rbp; mov %rsp,%rbp; sub $288,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp); mov %r8,-40(%rbp)
    movq $0,-48(%rbp); movq $0,-56(%rbp); movq $0,-64(%rbp); movq $0,-72(%rbp)
    xor %rbx,%rbx
1:  cmp tr_assoc_impl_count(%rip),%rbx; jae 9f
    lea tr_assoc_impls(%rip),%rax; mov %rbx,%rcx; shl $6,%rcx; add %rcx,%rax
    mov %rax,-80(%rbp)
    mov 24(%rax),%rdi; mov 32(%rax),%rsi; mov -32(%rbp),%rdx; mov -40(%rbp),%rcx
    push %rbx; call tr_name_eq; pop %rbx; test %rax,%rax; jz 7f
    cmpq $0,-8(%rbp); jl 2f
    mov -8(%rbp),%rdi; mov -80(%rbp),%rax; mov (%rax),%rsi
    push %rbx; call tr_trait_has; pop %rbx; test %rax,%rax; jz 7f
2:  mov -80(%rbp),%rax; mov 8(%rax),%rdi; mov 16(%rax),%rsi
    mov -16(%rbp),%rdx; mov -24(%rbp),%rcx
    push %rbx; call tr_type_covers; pop %rbx; test %rax,%rax; jz 7f
    mov -80(%rbp),%rax; mov 56(%rax),%rcx
    mov %rcx,%rdx; and $3,%rdx; mov %rdx,gat_pkind(%rip)
    shr $2,%rcx; mov %rcx,gat_slot(%rip)
    mov -80(%rbp),%rax; mov 40(%rax),%rcx; mov %rcx,-88(%rbp)
    mov 48(%rax),%rcx; mov %rcx,-96(%rbp)
    # resolve binding if it mentions params and query is instantiation
    cmpq $13,-88(%rbp); je 3f; cmpq $16,-88(%rbp); je 3f
    cmpq $17,-88(%rbp); je 3f; cmpq $33,-88(%rbp); je 3f
    cmpq $34,-88(%rbp); je 3f; cmpq $35,-88(%rbp); je 3f
    mov -88(%rbp),%rdi; mov -96(%rbp),%rsi
    push %rbx; call type_has_param; pop %rbx; test %rax,%rax; jz 5f
3:  cmpq $6,-16(%rbp); je 31f; cmpq $7,-16(%rbp); je 31f
    cmpq $11,-16(%rbp); je 31f; cmpq $12,-16(%rbp); je 31f
    cmpq $31,-16(%rbp); je 31f; cmpq $32,-16(%rbp); je 31f; jmp 5f
31: mov -16(%rbp),%rdi; mov -24(%rbp),%rsi
    push %rbx; call decl_entry_for; pop %rbx
    cmpq $2,296(%rax); jne 5f; mov %rax,-104(%rbp)
    # save subst context at -112..-200
    mov subst_n(%rip),%rax; mov %rax,-112(%rbp)
    mov subst_self_kind(%rip),%rax; mov %rax,-120(%rbp)
    mov subst_self_aux(%rip),%rax; mov %rax,-128(%rbp)
    xor %rcx,%rcx
32: cmp $4,%rcx; jae 33f
    lea subst_kind(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea -168(%rbp),%rdx; mov %rax,(%rdx,%rcx,8)
    lea subst_aux(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea -200(%rbp),%rdx; mov %rax,(%rdx,%rcx,8)
    inc %rcx; jmp 32b
33: mov -104(%rbp),%rax; mov 280(%rax),%rax; mov %rax,subst_n(%rip)
    mov -16(%rbp),%rax; mov %rax,subst_self_kind(%rip)
    mov -24(%rbp),%rax; mov %rax,subst_self_aux(%rip)
    xor %rcx,%rcx
34: cmp subst_n(%rip),%rcx; jae 35f
    mov -104(%rbp),%rax; lea 384(%rax),%rdx; mov %rcx,%r8; shl $4,%r8; add %r8,%rdx
    mov (%rdx),%rax; lea subst_kind(%rip),%r8; mov %rax,(%r8,%rcx,8)
    mov 8(%rdx),%rax; lea subst_aux(%rip),%r8; mov %rax,(%r8,%rcx,8)
    inc %rcx; jmp 34b
35: mov -88(%rbp),%rdi; mov -96(%rbp),%rsi
    push %rbx; call subst_type; pop %rbx
    mov %rax,-88(%rbp); mov %rdx,-96(%rbp)
    mov -112(%rbp),%rax; mov %rax,subst_n(%rip)
    mov -120(%rbp),%rax; mov %rax,subst_self_kind(%rip)
    mov -128(%rbp),%rax; mov %rax,subst_self_aux(%rip)
    xor %rcx,%rcx
36: cmp $4,%rcx; jae 5f
    lea -168(%rbp),%rdx; mov (%rdx,%rcx,8),%rax
    lea subst_kind(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea -200(%rbp),%rdx; mov (%rdx,%rcx,8),%rax
    lea subst_aux(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    inc %rcx; jmp 36b
5:  # unresolved?
    movq $0,-72(%rbp)
    cmpq $33,-88(%rbp); je 51f; cmpq $34,-88(%rbp); je 51f
    cmpq $35,-88(%rbp); je 51f; cmpq $49,-88(%rbp); je 51f
    mov -88(%rbp),%rdi; mov -96(%rbp),%rsi
    push %rbx; call gat_param_mask; pop %rbx
    cmpq $2,gat_pkind(%rip); jne 501f
    mov $1,%rcx; push %rax; mov gat_slot(%rip),%rax
    mov %rax,%rcx; pop %rax
    mov $1,%rdx; shl %cl,%rdx; not %rdx; and %rdx,%rax
501: test %rax,%rax; jz 52f
51: movq $1,-72(%rbp)
52: cmpq $0,-48(%rbp); jne 6f
    movq $1,-48(%rbp); mov -88(%rbp),%rax; mov %rax,-56(%rbp)
    mov -96(%rbp),%rax; mov %rax,-64(%rbp)
    mov -72(%rbp),%rax; mov %rax,-208(%rbp); jmp 7f
6:  mov -88(%rbp),%rdi; mov -96(%rbp),%rsi; mov -56(%rbp),%rdx; mov -64(%rbp),%rcx
    push %rbx; call types_compat; pop %rbx; test %rax,%rax; jz die_trait
    mov -56(%rbp),%rdi; mov -64(%rbp),%rsi; mov -88(%rbp),%rdx; mov -96(%rbp),%rcx
    push %rbx; call types_compat; pop %rbx; test %rax,%rax; jz die_trait
7:  inc %rbx; jmp 1b
9:  cmpq $0,-48(%rbp); je 91f
    mov -56(%rbp),%rax; mov %rax,assoc_out_kind(%rip)
    mov -64(%rbp),%rax; mov %rax,assoc_out_aux(%rip)
    cmpq $0,-208(%rbp); jne 92f; mov $1,%rax; pop %rbx; leave; ret
92: mov $2,%rax; pop %rbx; leave; ret
91: xor %eax,%eax; pop %rbx; leave; ret
tr_resolve_projection: # rdi basek rsi baseaux rdx name rcx namelen
    # -> rax kind, tr_aux_out aux; die_trait unknown
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    cmp $18,%rdi; je 18f; cmp $13,%rdi; je 13f
    cmp $33,%rdi; je die_trait; cmp $34,%rdi; je die_trait
    cmp $35,%rdi; je die_trait
    mov $-1,%rdi; mov -8(%rbp),%rsi; mov -16(%rbp),%rdx
    mov -24(%rbp),%rcx; mov -32(%rbp),%r8; call tr_assoc_lookup
    test %rax,%rax; jz die_trait; cmp $2,%rax; je 1f
    cmpq $2,gat_pkind(%rip); jne 11f
    mov assoc_out_kind(%rip),%rdi; mov assoc_out_aux(%rip),%rsi
    mov gat_slot(%rip),%rdx; mov gat_arg_kind(%rip),%rcx
    mov gat_arg_aux(%rip),%r8; call gat_subst_binding
    mov %rdx,tr_aux_out(%rip); leave; ret
11: mov assoc_out_aux(%rip),%rax; mov %rax,tr_aux_out(%rip)
    mov assoc_out_kind(%rip),%rax; leave; ret
1:  cmpq $2,gat_pkind(%rip); jne 12f
    mov gat_arg_kind(%rip),%rax; mov %rax,intern_x1(%rip)
    mov gat_arg_aux(%rip),%rax; mov %rax,intern_x2(%rip)
    mov $49,%rdi; jmp 13f
12: mov $33,%rdi
13: mov -8(%rbp),%rsi; mov -16(%rbp),%rdx
    mov -24(%rbp),%rcx; mov -32(%rbp),%r8; call intern_type
    mov %rax,tr_aux_out(%rip)
    cmpq $2,gat_pkind(%rip); je 14f; mov $33,%rax; leave; ret
14: mov $49,%rax; leave; ret
18: cmpq $0,tr_sig_mode(%rip); je 181f
    cmpq $0,cur_trait_idx(%rip); jl die_trait
    mov cur_trait_idx(%rip),%rdi; mov -24(%rbp),%rsi; mov -32(%rbp),%rdx
    call tr_assoc_decl; test %rax,%rax; jz die_trait
    cmpq $2,gat_pkind(%rip); jne 180f
    mov gat_arg_kind(%rip),%rax; mov %rax,intern_x1(%rip)
    mov gat_arg_aux(%rip),%rax; mov %rax,intern_x2(%rip)
    mov $49,%rdi; jmp 1801f
180: mov $33,%rdi
1801: mov $18,%rsi; xor %rdx,%rdx
    mov -24(%rbp),%rcx; mov -32(%rbp),%r8; call intern_type
    mov %rax,tr_aux_out(%rip)
    cmpq $2,gat_pkind(%rip); je 1802f; mov $33,%rax; leave; ret
1802: mov $49,%rax; leave; ret
181: cmpq $0,tr_ctx_kind(%rip); je die_trait
    mov tr_ctx_trait(%rip),%rdi; mov tr_ctx_kind(%rip),%rsi
    mov tr_ctx_aux(%rip),%rdx; mov -24(%rbp),%rcx; mov -32(%rbp),%r8
    call tr_assoc_lookup
    test %rax,%rax; jz die_trait; cmp $2,%rax; je 182f
    cmpq $2,gat_pkind(%rip); jne 1811f
    mov assoc_out_kind(%rip),%rdi; mov assoc_out_aux(%rip),%rsi
    mov gat_slot(%rip),%rdx; mov gat_arg_kind(%rip),%rcx
    mov gat_arg_aux(%rip),%r8; call gat_subst_binding
    mov %rdx,tr_aux_out(%rip); leave; ret
1811: mov assoc_out_aux(%rip),%rax; mov %rax,tr_aux_out(%rip)
    mov assoc_out_kind(%rip),%rax; leave; ret
182: cmpq $2,gat_pkind(%rip); jne 1820f
    mov gat_arg_kind(%rip),%rax; mov %rax,intern_x1(%rip)
    mov gat_arg_aux(%rip),%rax; mov %rax,intern_x2(%rip)
    mov $49,%rdi; jmp 1821f
1820: mov $33,%rdi
1821: mov tr_ctx_kind(%rip),%rsi; mov tr_ctx_aux(%rip),%rdx
    mov -24(%rbp),%rcx; mov -32(%rbp),%r8; call intern_type
    mov %rax,tr_aux_out(%rip)
    cmpq $2,gat_pkind(%rip); je 1822f; mov $33,%rax; leave; ret
1822: mov $49,%rax; leave; ret
13: cmpq $0,gp_concrete(%rip); je 131f
    mov -16(%rbp),%rcx; cmp $4,%rcx; jae 131f
    lea subst_kind(%rip),%rax; mov (%rax,%rcx,8),%rax; test %rax,%rax; jz 131f
    cmp $13,%rax; je 132f
    mov %rax,-40(%rbp)
    lea subst_aux(%rip),%rax; mov -16(%rbp),%rcx; mov (%rax,%rcx,8),%rax
    mov %rax,-48(%rbp)
    mov -40(%rbp),%rdi; mov -48(%rbp),%rsi; mov -24(%rbp),%rdx; mov -32(%rbp),%rcx
    call tr_resolve_projection; leave; ret
132: lea subst_aux(%rip),%rax; mov -16(%rbp),%rcx; mov (%rax,%rcx,8),%rdx
    cmpq $2,gat_pkind(%rip); jne 1320f
    push %rdx
    mov gat_arg_kind(%rip),%rax; mov %rax,intern_x1(%rip)
    mov gat_arg_aux(%rip),%rax; mov %rax,intern_x2(%rip)
    pop %rdx; mov $49,%rdi; jmp 1321f
1320: mov $33,%rdi
1321: mov $13,%rsi; mov -24(%rbp),%rcx; mov -32(%rbp),%r8
    call intern_type; mov %rax,tr_aux_out(%rip)
    cmpq $2,gat_pkind(%rip); je 1322f; mov $33,%rax; leave; ret
1322: mov $49,%rax; leave; ret
131: cmpq $2,gat_pkind(%rip); jne 1310f
    mov gat_arg_kind(%rip),%rax; mov %rax,intern_x1(%rip)
    mov gat_arg_aux(%rip),%rax; mov %rax,intern_x2(%rip)
    mov $49,%rdi; jmp 1311f
1310: mov $33,%rdi
1311: mov $13,%rsi; mov -16(%rbp),%rdx
    mov -24(%rbp),%rcx; mov -32(%rbp),%r8; call intern_type
    mov %rax,tr_aux_out(%rip)
    cmpq $2,gat_pkind(%rip); je 1312f; mov $33,%rax; leave; ret
1312: mov $49,%rax; leave; ret
tr_object_safe: # rdi tidx; die_trait if generic method/assoc in hierarchy
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rdi,-8(%rbp)
    lea tr_assoc_n(%rip),%rax; cmpq $0,(%rax,%rdi,8); jne die_trait
    call tr_trait_entry; mov %rax,-16(%rbp); xor %rbx,%rbx
1:  mov -16(%rbp),%rax; cmp 16(%rax),%rbx; jae 2f
    lea 24(%rax),%rcx; mov %rbx,%rdx; shl $8,%rdx; add %rdx,%rcx
    cmpq $0,184(%rcx); jne die_trait; inc %rbx; jmp 1b
2:  xor %rbx,%rbx
21: lea tr_super_n(%rip),%rax; mov -8(%rbp),%rcx
    cmp (%rax,%rcx,8),%rbx; jae 9f
    lea tr_supers(%rip),%rax; mov -8(%rbp),%rcx; shl $2,%rcx; add %rbx,%rcx
    mov (%rax,%rcx,8),%rdi; push %rbx; call tr_object_safe; pop %rbx
    inc %rbx; jmp 21b
9:  pop %rbx; leave; ret
cg_const_arg: # -> rax value 1..8192 (CL38)
    call scan_number; test %rdx,%rdx; jz die_type
    test %rax,%rax; jz die_bounds; cmp $8192,%rax; ja die_arrbig; ret
parse_gen_params: # rdi base_n, pos at '<'; gp_ptrs[0..base) preset by caller
    # -> gp_tmp_* ; gp_n=base+tmp_n, gp_concrete=0
    push %rbp; mov %rsp,%rbp; sub $80,%rsp; push %rbx; push %r12
    mov %rdi,-8(%rbp); movq $0,gp_tmp_n(%rip); movq $0,gp_concrete(%rip); movq $0,gp_tmp_cmask(%rip)
    xor %rcx,%rcx
1:  cmp $4,%rcx; jae 2f
    lea gp_tmp_bounds(%rip),%rax; movq $-1,(%rax,%rcx,8)
    lea gp_tmp_assoc_np(%rip),%rax; movq $0,(%rax,%rcx,8)
    lea gp_tmp_assoc_nl(%rip),%rax; movq $0,(%rax,%rcx,8)
    lea gp_tmp_assoc_ek(%rip),%rax; movq $0,(%rax,%rcx,8)
    lea gp_tmp_assoc_ea(%rip),%rax; movq $0,(%rax,%rcx,8)
    inc %rcx; jmp 1b
2:  cmpq $0,lang_angle_open(%rip); jne 21f
    mov $60,%rdi; call expectc; jmp 3f
21: movq $0,lang_angle_open(%rip)
3:  call peekc; cmp $39,%rax; jne 30f
    cmpq $2,lt_decl_count(%rip); jae die_lifetime
    incq pos(%rip)
    call peekident; test %rdx,%rdx; jz die_lifetime
    mov %rax,-64(%rbp); mov %rdx,-72(%rbp)
    mov lt_decl_count(%rip),%rcx
    lea lt_decl_ptrs(%rip),%rsi; mov %rax,(%rsi,%rcx,8)
    lea lt_decl_lens(%rip),%rsi; mov %rdx,(%rsi,%rcx,8)
    add %rdx,pos(%rip); incq lt_decl_count(%rip)
    mov $58,%rdi; call acceptc; test %rax,%rax; jz 22f
    mov $39,%rdi; call expectc
    call peekident; test %rdx,%rdx; jz die_lifetime
    mov %rdx,%rcx; mov %rax,%rdx
    mov -64(%rbp),%rdi; mov -72(%rbp),%rsi
    mov %rax,%rdx; add %rcx,pos(%rip)
    call lang_lt_add
22: mov $44,%rdi; call acceptc; test %rax,%rax; jnz 3b
    mov $62,%rdi; call expectc
    pop %r12; pop %rbx; leave; ret
30: cmpq $2,gp_tmp_n(%rip); jae die_trait
    mov $79,%rdi; call acceptkw; mov %rax,cg_isconst(%rip)
    mov -8(%rbp),%rax; add gp_tmp_n(%rip),%rax; cmp $2,%rax; ja die_trait
    call peekident; test %rdx,%rdx; jz die_trait
    mov %rax,-16(%rbp); mov %rdx,-24(%rbp)
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    call kw_name_ok; test %rax,%rax; jnz die_trait
    mov -24(%rbp),%rax; add %rax,pos(%rip)
    xor %rbx,%rbx
31: mov -8(%rbp),%rax; add gp_tmp_n(%rip),%rax; cmp %rax,%rbx; jae 32f
    lea gp_ptrs(%rip),%rax; mov (%rax,%rbx,8),%rdi
    lea gp_lens(%rip),%rax; mov (%rax,%rbx,8),%rsi
    mov -16(%rbp),%rdx; mov -24(%rbp),%rcx
    push %rbx; call tr_name_eq; pop %rbx; test %rax,%rax; jnz die_trait
    inc %rbx; jmp 31b
32: mov gp_tmp_n(%rip),%rcx
    lea gp_tmp_ptrs(%rip),%rax; mov -16(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea gp_tmp_lens(%rip),%rax; mov -24(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    mov -8(%rbp),%rcx; add gp_tmp_n(%rip),%rcx
    lea gp_ptrs(%rip),%rax; mov -16(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea gp_lens(%rip),%rax; mov -24(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    incq gp_tmp_n(%rip)
    mov -8(%rbp),%rax; add gp_tmp_n(%rip),%rax; mov %rax,gp_n(%rip)
    movq $0,-32(%rbp) # bound slots used for this param
    cmpq $0,cg_isconst(%rip); je 302f
    mov $58,%rdi; call expectc; call parse_type; cmp $1,%rax; jne die_type
    mov gp_tmp_n(%rip),%rcx; dec %rcx; mov $1,%rax; shl %cl,%rax; or %rax,gp_tmp_cmask(%rip)
    mov -8(%rbp),%rcx; add gp_tmp_n(%rip),%rcx; dec %rcx; lea subst_kind(%rip),%rax; movq $50,(%rax,%rcx,8)
    lea subst_aux(%rip),%rax; movq $0,(%rax,%rcx,8); jmp 6f
302:
    mov $58,%rdi; call acceptc; test %rax,%rax; jz 6f
4:  call accept_for_lt
4:  call peekident; test %rdx,%rdx; jz die_trait
    mov %rax,-48(%rbp); mov %rdx,-56(%rbp)
    mov %rax,%rdi; mov %rdx,%rsi; call lang_bound_kind
    test %rax,%rax; jz 40f
    neg %rax; sub $2,%rax; mov %rax,-40(%rbp)
    mov -56(%rbp),%rax; add %rax,pos(%rip)
    jmp 5f
40: mov -48(%rbp),%rdi; mov -56(%rbp),%rsi
    mov -56(%rbp),%rax; add %rax,pos(%rip); call tr_find_trait
    cmp $0,%rax; jl die_trait; mov %rax,-40(%rbp)
    call peekc; cmp $60,%rax; jne 5f
    incq pos(%rip)
41: call peekident; test %rdx,%rdx; jz die_trait
    mov %rax,-48(%rbp); mov %rdx,-56(%rbp); add %rdx,pos(%rip)
    mov -40(%rbp),%rdi; mov -48(%rbp),%rsi; mov -56(%rbp),%rdx; call tr_assoc_decl
    test %rax,%rax; jz die_trait
    mov $61,%rdi; call expectc
    call parse_type; mov %rax,-64(%rbp)
    mov parsed_aux(%rip),%rax; mov %rax,-72(%rbp)
    cmpq $2,-32(%rbp); jae die_trait
    mov gp_tmp_n(%rip),%rcx; dec %rcx; shl $1,%rcx; add -32(%rbp),%rcx
    lea gp_tmp_bounds(%rip),%rax; mov -40(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea gp_tmp_assoc_np(%rip),%rax; mov -48(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea gp_tmp_assoc_nl(%rip),%rax; mov -56(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea gp_tmp_assoc_ek(%rip),%rax; mov -64(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea gp_tmp_assoc_ea(%rip),%rax; mov -72(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    incq -32(%rbp)
    mov $44,%rdi; call acceptc; test %rax,%rax; jnz 41b
    mov $62,%rdi; call expectc; jmp 51f
5:  cmpq $2,-32(%rbp); jae die_trait
    mov gp_tmp_n(%rip),%rcx; dec %rcx; shl $1,%rcx; add -32(%rbp),%rcx
    lea gp_tmp_bounds(%rip),%rax; mov -40(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    incq -32(%rbp)
51: mov $43,%rdi; call acceptc; test %rax,%rax; jnz 4b
6:  mov $44,%rdi; call acceptc; test %rax,%rax; jnz 3b
    mov $62,%rdi; call expectc
    pop %r12; pop %rbx; leave; ret
copy_bounds_to_fn: # rdi fidx rsi param offset rdx nparams; bound_src_* set
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rsi,%rbx; shl $1,%rbx
1:  cmp $4,%rbx; jae 9f
    mov %rbx,%rcx; mov -16(%rbp),%rax; shl $1,%rax; sub %rax,%rcx
    mov %rcx,-32(%rbp)
    mov -8(%rbp),%rax; shl $2,%rax; add %rbx,%rax; mov %rax,-40(%rbp)
    mov -24(%rbp),%rax; shl $1,%rax; cmp %rax,%rcx; jae 2f
    mov bound_src_bounds(%rip),%rax; mov -32(%rbp),%rcx
    mov (%rax,%rcx,8),%rdx; jmp 3f
2:  mov $-1,%rdx
3:  lea gen_bounds(%rip),%rax; mov -8(%rbp),%rcx; shl $5,%rcx
    add %rcx,%rax; mov %rdx,(%rax,%rbx,8)
    mov -24(%rbp),%rax; shl $1,%rax; cmp %rax,-32(%rbp); jae 4f
    mov bound_src_anp(%rip),%rax; mov -32(%rbp),%rcx
    mov (%rax,%rcx,8),%rdx; jmp 5f
4:  xor %edx,%edx
5:  lea fn_bound_assoc_np(%rip),%rax; mov -40(%rbp),%rcx
    mov %rdx,(%rax,%rcx,8)
    mov -24(%rbp),%rax; shl $1,%rax; cmp %rax,-32(%rbp); jae 6f
    mov bound_src_anl(%rip),%rax; mov -32(%rbp),%rcx
    mov (%rax,%rcx,8),%rdx
    lea fn_bound_assoc_nl(%rip),%rax; mov -40(%rbp),%rcx
    mov %rdx,(%rax,%rcx,8)
    mov bound_src_aek(%rip),%rax; mov -32(%rbp),%rcx
    mov (%rax,%rcx,8),%rdx
    lea fn_bound_assoc_ek(%rip),%rax; mov -40(%rbp),%rcx
    mov %rdx,(%rax,%rcx,8)
    mov bound_src_aea(%rip),%rax; mov -32(%rbp),%rcx
    mov (%rax,%rcx,8),%rdx
    lea fn_bound_assoc_ea(%rip),%rax; mov -40(%rbp),%rcx
    mov %rdx,(%rax,%rcx,8)
6:  inc %rbx; jmp 1b
9:  pop %rbx; leave; ret
tr_check_assoc_bound: # rdi tidx rsi tk rdx taux rcx name r8 namelen
    # assoc_exp_kind/aux = expected (may mention params); subst_* current
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp); mov %r8,-40(%rbp)
    mov assoc_exp_kind(%rip),%rdi; mov assoc_exp_aux(%rip),%rsi
    call subst_type; mov %rax,-48(%rbp); mov %rdx,assoc_exp_aux(%rip)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; mov -40(%rbp),%r8; call tr_assoc_lookup
    cmp $1,%rax; jne die_trait
    mov -48(%rbp),%rax; cmp assoc_out_kind(%rip),%rax; jne 1f
    mov assoc_exp_aux(%rip),%rax; cmp assoc_out_aux(%rip),%rax; je 9f
1:  mov -48(%rbp),%rdi; mov assoc_exp_aux(%rip),%rsi
    mov assoc_out_kind(%rip),%rdx; mov assoc_out_aux(%rip),%rcx
    call types_compat; test %rax,%rax; jz die_trait
    mov assoc_out_kind(%rip),%rdi; mov assoc_out_aux(%rip),%rsi
    mov -48(%rbp),%rdx; mov assoc_exp_aux(%rip),%rcx
    call types_compat; test %rax,%rax; jz die_trait
9:  leave; ret
tr_impl_exists: # rdi tidx rsi tk rdx taux -> rax 1/0 (generic impl covers)
    cmp $3,%rdi; jae 1f
    cmp $6,%rsi; jne 9f
    mov %rdx,%rdi; jmp has_drop_impl
1:  push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); xor %rbx,%rbx
2:  cmp tr_impl_count(%rip),%rbx; jae 9f
    lea tr_impls(%rip),%rax; mov %rbx,%rcx; shl $7,%rcx; add %rcx,%rax
    mov -8(%rbp),%rcx; cmp %rcx,(%rax); jne 3f
    mov 8(%rax),%rdi; mov 16(%rax),%rsi; mov -16(%rbp),%rdx; mov -24(%rbp),%rcx
    push %rbx; call tr_type_covers; pop %rbx; test %rax,%rax; jnz 8f
3:  inc %rbx; jmp 2b
8:  mov $1,%rax; pop %rbx; leave; ret
9:  xor %eax,%eax; pop %rbx; leave; ret
tr_impl_overlap: # rdi tidx rsi tk rdx taux -> 1 if overlapping impl exists
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); xor %rbx,%rbx
1:  cmp tr_impl_count(%rip),%rbx; jae 9f
    lea tr_impls(%rip),%rax; mov %rbx,%rcx; shl $7,%rcx; add %rcx,%rax
    mov -8(%rbp),%rcx; cmp %rcx,(%rax); jne 2f
    mov 8(%rax),%rdi; mov 16(%rax),%rsi; mov -16(%rbp),%rdx; mov -24(%rbp),%rcx
    push %rbx; call tr_type_overlap; pop %rbx; test %rax,%rax; jnz 8f
2:  inc %rbx; jmp 1b
8:  mov $1,%rax; pop %rbx; leave; ret
9:  xor %eax,%eax; pop %rbx; leave; ret
tr_find_method: # rdi tk rsi taux rdx mptr rcx mlen r8 assoc -> idx/-1/-2/-4 overload
    push %rbp; mov %rsp,%rbp; sub $96,%rsp; push %rbx; push %r12
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp); mov %r8,-40(%rbp); movq $-1,-48(%rbp); movq $0,-56(%rbp)
    movq $0,-72(%rbp)
    xor %r12,%r12
1:  cmp $2,%r12; jae 9f; xor %rbx,%rbx
2:  cmp tr_method_count(%rip),%rbx; jae 3f
    lea tr_methods(%rip),%rax; mov %rbx,%rcx; shl $7,%rcx; add %rcx,%rax
    mov %rax,-64(%rbp)
    cmpq $0,-40(%rbp); je 21f; cmpq $0,40(%rax); jne 4f; jmp 22f
21: cmpq $0,40(%rax); je 4f
22: test %r12,%r12; jnz 23f; cmpq $0,32(%rax); jge 4f; jmp 24f
23: cmpq $0,32(%rax); jl 4f
24: mov (%rax),%rdi; mov 8(%rax),%rsi; mov -8(%rbp),%rdx; mov -16(%rbp),%rcx
    push %rbx; push %r12; call tr_type_covers; pop %r12; pop %rbx
    test %rax,%rax; jz 4f
    mov -64(%rbp),%rax; mov 16(%rax),%rdi; mov 24(%rax),%rsi
    mov -24(%rbp),%rdx; mov -32(%rbp),%rcx
    push %rbx; push %r12; call tr_name_eq; pop %r12; pop %rbx
    test %rax,%rax; jz 4f
    test %r12,%r12; jnz 25f
    cmpq $0,tr_ov_suppress(%rip); je 27f; mov %rbx,%rax; jmp 99f
27: cmpq $0,-72(%rbp); jne 28f; mov %rbx,-48(%rbp)
28: incq -72(%rbp); jmp 4f
25: cmpq $0,-48(%rbp); jl 26f; movq $1,-56(%rbp)
26: mov %rbx,-48(%rbp)
4:  inc %rbx; jmp 2b
3:  test %r12,%r12; jnz 31f
    cmpq $1,-72(%rbp); ja 32f
    cmpq $1,-72(%rbp); je 33f
    inc %r12; jmp 1b
32: mov $-4,%rax; jmp 99f
33: mov -48(%rbp),%rax; jmp 99f
31: inc %r12; jmp 1b
9:  cmpq $0,-56(%rbp); je 91f; mov $-2,%rax; jmp 99f
91: mov -48(%rbp),%rax
99: pop %r12; pop %rbx; leave; ret
tr_recv_type: # rdi recv, ctx kind/aux -> rax kind, tr_aux_out aux
    mov tr_ctx_aux(%rip),%rax; mov %rax,tr_aux_out(%rip)
    cmp $3,%rdi; jne 1f
    cmpq $6,tr_ctx_kind(%rip); je die_trait
    cmpq $7,tr_ctx_kind(%rip); je die_trait
    mov tr_ctx_kind(%rip),%rax; ret
1:  xor %rsi,%rsi; cmp $2,%rdi; jne 2f; mov $1,%rsi
2:  mov tr_ctx_kind(%rip),%rdi; jmp tr_ref_kind
tr_resolve_sig: # rdi k rsi aux rdx tk rcx taux -> rax kind, tr_aux_out
    # normalize trait sig type against impl type tk/taux (Self, Self::Assoc)
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    mov subst_n(%rip),%rax; push %rax; movq $0,subst_n(%rip)
    mov subst_self_kind(%rip),%rax; mov %rax,-40(%rbp)
    mov subst_self_aux(%rip),%rax; mov %rax,-48(%rbp)
    mov -24(%rbp),%rax; mov %rax,subst_self_kind(%rip)
    mov -32(%rbp),%rax; mov %rax,subst_self_aux(%rip)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call subst_type
    mov %rax,-8(%rbp); mov %rdx,-16(%rbp)
    mov -40(%rbp),%rax; mov %rax,subst_self_kind(%rip)
    mov -48(%rbp),%rax; mov %rax,subst_self_aux(%rip)
    pop %rax; mov %rax,subst_n(%rip)
    mov -16(%rbp),%rax; mov %rax,tr_aux_out(%rip)
    mov -8(%rbp),%rax; leave; ret
tr_skip_body: # pos at '{' -> pos after matching '}'
    mov $123,%rdi; call expectc; mov $1,%rcx; xor %rdx,%rdx
1:  test %rcx,%rcx; jz 9f
    mov pos(%rip),%rax; cmp endp(%rip),%rax; jae die
    movzbq (%rax),%r8; incq pos(%rip)
    test %rdx,%rdx; jz 2f
    cmp $92,%r8; jne 11f; incq pos(%rip); jmp 1b
11: cmp $34,%r8; jne 1b; xor %rdx,%rdx; jmp 1b
2:  cmp $34,%r8; jne 21f; mov $1,%rdx; jmp 1b
21: cmp $123,%r8; jne 22f; inc %rcx; jmp 1b
22: cmp $125,%r8; jne 1b; dec %rcx; jmp 1b
9:  ret
tr_skip_method_text: # SY2: skip signature + body textually
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx; push %r12
    call skip; mov pos(%rip),%rbx; xor %r12,%r12; xor %rcx,%rcx
1:  cmp endp(%rip),%rbx; jae die_trait
    movzbq (%rbx),%rax; inc %rbx
    test %rcx,%rcx; jz 2f
    cmp $92,%rax; jne 11f; inc %rbx; jmp 1b
11: cmp $34,%rax; jne 1b; xor %rcx,%rcx; jmp 1b
2:  cmp $34,%rax; jne 21f; mov $1,%rcx; jmp 1b
21: cmp $40,%rax; je 22f; cmp $91,%rax; jne 23f
22: inc %r12; jmp 1b
23: cmp $41,%rax; je 24f; cmp $93,%rax; jne 25f
24: dec %r12; jmp 1b
25: cmp $123,%rax; jne 1b; test %r12,%r12; jnz 1b
    dec %rbx; mov %rbx,pos(%rip); call tr_skip_body
    pop %r12; pop %rbx; leave; ret
tr_skip_assoc_text: # SY2: skip `type X = T;` textually
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx; push %r12
    mov pos(%rip),%rbx; xor %r12,%r12; xor %rcx,%rcx
1:  cmp endp(%rip),%rbx; jae die_trait
    movzbq (%rbx),%rax; inc %rbx
    test %rcx,%rcx; jz 2f
    cmp $92,%rax; jne 11f; inc %rbx; jmp 1b
11: cmp $34,%rax; jne 1b; xor %rcx,%rcx; jmp 1b
2:  cmp $34,%rax; jne 21f; mov $1,%rcx; jmp 1b
21: cmp $123,%rax; jne 22f; inc %r12; jmp 1b
22: cmp $125,%rax; jne 23f; dec %r12; jmp 1b
23: cmp $59,%rax; jne 1b; test %r12,%r12; jnz 1b
    mov %rbx,pos(%rip); pop %r12; pop %rbx; leave; ret

# SY2 scan-ahead: pre-register methods of one later impl block
# (pos at impl keyword). Skips generic/Drop impls, unresolved
# trait/type, and blocks with associated-type items (their own
# two-pass parse_impl still covers within-block order).
tr_prereg_impl_at:
    push %rbp; mov %rsp,%rbp; sub $96,%rsp; push %rbx; push %r12
    mov $41,%rdi; call acceptkw; test %rax,%rax; jz tpr_ret
    call peekc; cmp $60,%rax; je tpr_ret
    call peekident; test %rdx,%rdx; jz tpr_ret
    mov %rax,-32(%rbp); mov %rdx,-40(%rbp); add %rdx,pos(%rip)
    movq $-1,-8(%rbp)
    mov -32(%rbp),%rax; mov %rax,-48(%rbp)
    mov -40(%rbp),%rax; mov %rax,-56(%rbp)
    mov $42,%rdi; call acceptkw; test %rax,%rax; jz tpr_known
    mov -32(%rbp),%rdi; mov -40(%rbp),%rsi; call tr_find_trait
    cmp $3,%rax; jl tpr_ret
    mov %rax,-8(%rbp)
    call peekident; test %rdx,%rdx; jz tpr_ret
    mov %rax,-48(%rbp); mov %rdx,-56(%rbp); add %rdx,pos(%rip)
tpr_known:
    mov -48(%rbp),%rax; mov -56(%rbp),%rdx; call kwid
    cmp $11,%rax; je tpr_known_ok
    cmp $12,%rax; je tpr_known_ok
    cmp $75,%rax; je tpr_known_ok
    mov -48(%rbp),%rax; mov -56(%rbp),%rdx; call find_struct
    cmp $0,%rax; jge tpr_known_ok
    mov -48(%rbp),%rax; mov -56(%rbp),%rdx; call find_enum
    cmp $0,%rax; jl tpr_ret
tpr_known_ok:
    mov -48(%rbp),%rdi; mov -56(%rbp),%rsi; call tr_parse_impl_type
    mov %rax,-16(%rbp); mov tr_aux_out(%rip),%rax; mov %rax,-24(%rbp)
    mov $123,%rdi; call acceptc; test %rax,%rax; jz tpr_ret
    mov pos(%rip),%rax; mov %rax,-64(%rbp)
    mov impl_gen_n(%rip),%rax; mov %rax,-80(%rbp)
    movq $0,impl_gen_n(%rip)
tpr_assoc_chk:
    mov $125,%rdi; call acceptc; test %rax,%rax; jnz tpr_methods
    call skip
    mov $78,%rdi; call acceptkw; test %rax,%rax; jnz tpr_restore
    call tr_skip_method_text; jmp tpr_assoc_chk
tpr_methods:
    mov -64(%rbp),%rax; mov %rax,pos(%rip)
tpr_method_loop:
    mov $125,%rdi; call acceptc; test %rax,%rax; jnz tpr_restore
    call skip; mov pos(%rip),%rax; mov %rax,-72(%rbp)
    movq $1,tr_method_mode(%rip)
    mov -72(%rbp),%rax; mov %rax,pos(%rip)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    call tr_parse_one_method
    movq $0,tr_method_mode(%rip); jmp tpr_method_loop
tpr_restore:
    mov -80(%rbp),%rax; mov %rax,impl_gen_n(%rip)
tpr_ret:
    pop %r12; pop %rbx; leave; ret
# SY2: once per segment, before the first fn/impl item (segment
# struct/enum/trait items already parsed), pre-register every
# resolvable impl block in the segment. Preserves pos.
tr_prescan_impls:
    push %rbp; mov %rsp,%rbp; sub $96,%rsp; push %rbx; push %r12
    mov pos(%rip),%rax; mov %rax,-8(%rbp); mov %rax,-32(%rbp)
    lea ppbuf(%rip),%rcx; sub %rcx,%rax
    movq $-1,-16(%rbp); movq $-1,-24(%rbp); xor %rbx,%rbx
tps_seg: cmp seg_count(%rip),%rbx; jae tps_seg_done
    lea seg_tab(%rip),%rdx; mov %rbx,%rcx; imul $24,%rcx; add %rcx,%rdx
    cmp %rax,(%rdx); ja tps_seg_next
    cmp %rax,8(%rdx); jbe tps_seg_next
    mov (%rdx),%rcx; mov %rcx,-16(%rbp)
    mov 8(%rdx),%rcx; mov %rcx,-24(%rbp)
tps_seg_next: inc %rbx; jmp tps_seg
tps_seg_done:
    cmpq $0,-16(%rbp); jl tps_ret
    mov -16(%rbp),%rax; cmp tr_scan_start(%rip),%rax; jne tps_go
    mov -24(%rbp),%rax; cmp tr_scan_end(%rip),%rax; je tps_ret
tps_go:
    mov -16(%rbp),%rax; mov %rax,tr_scan_start(%rip)
    mov -24(%rbp),%rax; mov %rax,tr_scan_end(%rip)
    lea ppbuf(%rip),%rax; add -24(%rbp),%rax; mov %rax,-40(%rbp)
    movq $0,-48(%rbp); movq $0,-56(%rbp)
tps_loop:
    mov -32(%rbp),%rbx; cmp -40(%rbp),%rbx; jae tps_done
    movzbq (%rbx),%rax
    cmpq $0,-56(%rbp); je tps_nostr
    incq -32(%rbp)
    cmp $92,%rax; jne tps_str1; incq -32(%rbp); jmp tps_loop
tps_str1: cmp $34,%rax; jne tps_loop; movq $0,-56(%rbp); jmp tps_loop
tps_nostr:
    cmp $34,%rax; jne tps_nc; movq $1,-56(%rbp)
    incq -32(%rbp); jmp tps_loop
tps_nc: cmp $47,%rax; jne tps_nb
    lea 1(%rbx),%rcx; cmp -40(%rbp),%rcx; jae tps_nb
    cmpb $47,1(%rbx); je tps_line_comment
    cmpb $42,1(%rbx); jne tps_nb
    addq $2,-32(%rbp)
tps_block_comment:
    mov -32(%rbp),%rbx; lea 1(%rbx),%rcx
    cmp -40(%rbp),%rcx; jae tps_done
    cmpb $42,(%rbx); jne tps_bc_next
    cmpb $47,1(%rbx); je tps_bc_done
tps_bc_next: incq -32(%rbp); jmp tps_block_comment
tps_bc_done: addq $2,-32(%rbp); jmp tps_loop
tps_line_comment:
    mov -32(%rbp),%rbx; cmp -40(%rbp),%rbx; jae tps_done
    cmpb $10,(%rbx); je tps_loop
    incq -32(%rbp); jmp tps_line_comment
tps_nb: cmp $123,%rax; jne tps_ncb
    incq -48(%rbp); incq -32(%rbp); jmp tps_loop
tps_ncb: cmp $125,%rax; jne tps_ident
    decq -48(%rbp); incq -32(%rbp); jmp tps_loop
tps_ident:
    mov %rax,%r8; call isident; jnc tps_other
    mov -32(%rbp),%rax; mov %rax,-64(%rbp)
tps_tok:
    mov -32(%rbp),%rbx; cmp -40(%rbp),%rbx; jae tps_tok_done
    movzbq (%rbx),%r8; call isident; jnc tps_tok_done
    incq -32(%rbp); jmp tps_tok
tps_tok_done:
    cmpq $0,-48(%rbp); jne tps_loop
    mov -64(%rbp),%rax; mov -32(%rbp),%rdx; sub %rax,%rdx
    call kwid; cmp $41,%rax; jne tps_loop
    mov -64(%rbp),%rax; mov %rax,pos(%rip)
    call tr_prereg_impl_at; jmp tps_loop
tps_other: incq -32(%rbp); jmp tps_loop
tps_done:
    mov -8(%rbp),%rax; mov %rax,pos(%rip)
tps_ret:
    pop %r12; pop %rbx; leave; ret
# ---- prescan / sig check / supertrait check ----
tr_arena_putnum: # rdi unsigned -> append decimal to tr_arena
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov %rdi,%rax; lea -1(%rbp),%rcx; movb $0,(%rcx)
1:  xor %rdx,%rdx; mov $10,%r8; div %r8; add $48,%rdx
    dec %rcx; mov %dl,(%rcx); test %rax,%rax; jnz 1b
    mov %rcx,%rdi; call tr_arena_puts; leave; ret
copy_tmp_to_impl:
    mov gp_tmp_n(%rip),%rax; mov %rax,impl_gen_n(%rip)
    xor %rcx,%rcx
1:  cmp $2,%rcx; jae 2f
    lea gp_tmp_ptrs(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea impl_gen_ptrs(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea gp_tmp_lens(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea impl_gen_lens(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    inc %rcx; jmp 1b
2:  xor %rcx,%rcx
3:  cmp $4,%rcx; jae 9f
    lea gp_tmp_bounds(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea impl_gen_bounds(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea gp_tmp_assoc_np(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea impl_bound_assoc_np(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea gp_tmp_assoc_nl(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea impl_bound_assoc_nl(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea gp_tmp_assoc_ek(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea impl_bound_assoc_ek(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea gp_tmp_assoc_ea(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea impl_bound_assoc_ea(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    inc %rcx; jmp 3b
9:  ret
copy_tmp_to_meth:
    mov gp_tmp_n(%rip),%rax; mov %rax,meth_gen_n(%rip)
    xor %rcx,%rcx
1:  cmp $2,%rcx; jae 2f
    lea gp_tmp_ptrs(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea meth_gen_ptrs(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea gp_tmp_lens(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea meth_gen_lens(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    inc %rcx; jmp 1b
2:  xor %rcx,%rcx
3:  cmp $4,%rcx; jae 9f
    lea gp_tmp_bounds(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea meth_gen_bounds(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea gp_tmp_assoc_np(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea meth_bound_assoc_np(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea gp_tmp_assoc_nl(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea meth_bound_assoc_nl(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea gp_tmp_assoc_ek(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea meth_bound_assoc_ek(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea gp_tmp_assoc_ea(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea meth_bound_assoc_ea(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    inc %rcx; jmp 3b
9:  ret
tr_prescan_trait_assoc: # rdi tidx, pos after '{' -> registers assoc decls
    push %rbp; mov %rsp,%rbp; sub $96,%rsp; push %rbx; push %r12; push %r13
    mov %rdi,-8(%rbp); mov pos(%rip),%rax; mov %rax,-40(%rbp)
    mov %rax,%rbx; mov $1,%r12; xor %r13,%r13
pta_loop:
    cmp endp(%rip),%rbx; jae die
    movzbq (%rbx),%rcx
    test %r13,%r13; jz pta_nostr
    cmp $92,%rcx; jne pta_str1; add $2,%rbx; jmp pta_loop
pta_str1: cmp $34,%rcx; jne pta_str2; xor %r13,%r13
pta_str2: inc %rbx; jmp pta_loop
pta_nostr:
    cmp $34,%rcx; jne pta_nc; mov $1,%r13; inc %rbx; jmp pta_loop
pta_nc: cmp $47,%rcx; jne pta_nb; cmpb $47,1(%rbx); jne pta_nb
pta_comment: cmp endp(%rip),%rbx; jae die
    cmpb $10,(%rbx); je pta_loop; inc %rbx; jmp pta_comment
pta_nb: cmp $123,%rcx; jne pta_ncb; inc %r12; inc %rbx; jmp pta_loop
pta_ncb: cmp $125,%rcx; jne pta_ident
    dec %r12; inc %rbx; test %r12,%r12; jnz pta_loop; jmp pta_done
pta_ident:
    mov %rcx,%r8; push %rcx; call isident; pop %rcx; jnc pta_other
    mov %rbx,-16(%rbp)
pta_tok: cmp endp(%rip),%rbx; jae pta_tokend
    movzbq (%rbx),%r8; push %rbx; call isident; pop %rbx; jnc pta_tokend
    inc %rbx; jmp pta_tok
pta_tokend:
    cmp $1,%r12; jne pta_loop
    mov -16(%rbp),%rax; mov %rbx,%rdx; sub %rax,%rdx
    push %rbx; call kwid; pop %rbx; cmp $78,%rax; jne pta_loop
    mov %rbx,pos(%rip)
    call peekident; test %rdx,%rdx; jz die_trait
    mov %rax,-48(%rbp); mov %rdx,-56(%rbp)
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    call kw_name_ok; test %rax,%rax; jnz die_trait
    mov -56(%rbp),%rax; add %rax,pos(%rip)
    lea tr_assoc_n(%rip),%rax; mov -8(%rbp),%rcx; mov (%rax,%rcx,8),%rax
    cmp $4,%rax; jae die_trait; mov %rax,-64(%rbp)
    xor %rcx,%rcx
pta_dup: cmp -64(%rbp),%rcx; jae pta_reg
    lea tr_assoc_ptrs(%rip),%rax; mov -8(%rbp),%rdx; shl $2,%rdx
    add %rcx,%rdx; mov (%rax,%rdx,8),%rdi
    lea tr_assoc_lens(%rip),%rax; mov -8(%rbp),%rdx; shl $2,%rdx
    add %rcx,%rdx; mov (%rax,%rdx,8),%rsi
    mov -48(%rbp),%rdx; push %rcx; mov -56(%rbp),%rcx; call tr_name_eq
    pop %rcx; test %rax,%rax; jnz die_trait; inc %rcx; jmp pta_dup
pta_reg:
    lea tr_assoc_ptrs(%rip),%rax; mov -8(%rbp),%rcx; shl $2,%rcx
    add -64(%rbp),%rcx; mov -48(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea tr_assoc_lens(%rip),%rax; mov -8(%rbp),%rcx; shl $2,%rcx
    add -64(%rbp),%rcx; mov -56(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea tr_assoc_bounds(%rip),%rax; mov -8(%rbp),%rcx; shl $3,%rcx
    mov -64(%rbp),%rdx; shl $1,%rdx; add %rdx,%rcx
    movq $-1,(%rax,%rcx,8); movq $-1,8(%rax,%rcx,8)
    lea tr_assoc_n(%rip),%rax; mov -8(%rbp),%rcx; incq (%rax,%rcx,8)
    call gat_parse_decl_param
    lea tr_assoc_pkind(%rip),%rcx; mov -8(%rbp),%rdx; shl $2,%rdx
    add -64(%rbp),%rdx; mov %rax,(%rcx,%rdx,8)
    lea tr_assoc_pptr(%rip),%rcx; mov -8(%rbp),%rdx; shl $2,%rdx
    add -64(%rbp),%rdx; mov gat_name_ptr(%rip),%rax; mov %rax,(%rcx,%rdx,8)
    lea tr_assoc_plen(%rip),%rcx; mov -8(%rbp),%rdx; shl $2,%rdx
    add -64(%rbp),%rdx; mov gat_name_len(%rip),%rax; mov %rax,(%rcx,%rdx,8)
    movq $0,-72(%rbp)
    mov $58,%rdi; call acceptc; test %rax,%rax; jz pta_semi
pta_bound:
    call peekident; test %rdx,%rdx; jz die_trait
    mov %rax,%rdi; mov %rdx,%rsi; add %rdx,pos(%rip)
    call tr_find_trait; cmp $3,%rax; jl die_trait
    cmpq $2,-72(%rbp); jae die_trait
    lea tr_assoc_bounds(%rip),%rcx; mov -8(%rbp),%rdx; shl $3,%rdx
    mov -64(%rbp),%r8; shl $1,%r8; add %r8,%rdx; add -72(%rbp),%rdx
    mov %rax,(%rcx,%rdx,8); incq -72(%rbp)
    mov $43,%rdi; call acceptc; test %rax,%rax; jnz pta_bound
pta_semi:
    mov $59,%rdi; call expectc
    mov pos(%rip),%rbx; jmp pta_loop
pta_other: inc %rbx; jmp pta_loop
pta_done:
    mov -40(%rbp),%rax; mov %rax,pos(%rip)
    pop %r13; pop %r12; pop %rbx; leave; ret
tr_assoc_binding_exists: # rdi tidx rsi tk rdx taux rcx name r8 namelen
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp); mov %r8,-40(%rbp); xor %rbx,%rbx
1:  cmp tr_assoc_impl_count(%rip),%rbx; jae 9f
    lea tr_assoc_impls(%rip),%rax; mov %rbx,%rcx; shl $6,%rcx; add %rcx,%rax
    mov %rax,-48(%rbp)
    mov -8(%rbp),%rcx; cmp %rcx,(%rax); jne 2f
    mov 24(%rax),%rdi; mov 32(%rax),%rsi; mov -32(%rbp),%rdx; mov -40(%rbp),%rcx
    push %rbx; call tr_name_eq; pop %rbx; test %rax,%rax; jz 2f
    mov -48(%rbp),%rax; mov 8(%rax),%rdi; mov 16(%rax),%rsi
    mov -16(%rbp),%rdx; mov -24(%rbp),%rcx
    push %rbx; call tr_type_overlap; pop %rbx; test %rax,%rax; jnz 8f
2:  inc %rbx; jmp 1b
8:  mov $1,%rax; pop %rbx; leave; ret
9:  xor %eax,%eax; pop %rbx; leave; ret
tr_prescan_impl_assoc: # rdi tidx rsi tk rdx taux, pos after '{', gp/ctx set
    push %rbp; mov %rsp,%rbp; sub $128,%rsp; push %rbx; push %r12; push %r13
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov pos(%rip),%rax; mov %rax,-40(%rbp)
    mov %rax,%rbx; mov $1,%r12; xor %r13,%r13
pia_loop:
    cmp endp(%rip),%rbx; jae die
    movzbq (%rbx),%rcx
    test %r13,%r13; jz pia_nostr
    cmp $92,%rcx; jne pia_str1; add $2,%rbx; jmp pia_loop
pia_str1: cmp $34,%rcx; jne pia_str2; xor %r13,%r13
pia_str2: inc %rbx; jmp pia_loop
pia_nostr:
    cmp $34,%rcx; jne pia_nc; mov $1,%r13; inc %rbx; jmp pia_loop
pia_nc: cmp $47,%rcx; jne pia_nb; cmpb $47,1(%rbx); jne pia_nb
pia_comment: cmp endp(%rip),%rbx; jae die
    cmpb $10,(%rbx); je pia_loop; inc %rbx; jmp pia_comment
pia_nb: cmp $123,%rcx; jne pia_ncb; inc %r12; inc %rbx; jmp pia_loop
pia_ncb: cmp $125,%rcx; jne pia_ident
    dec %r12; inc %rbx; test %r12,%r12; jnz pia_loop; jmp pia_done
pia_ident:
    mov %rcx,%r8; push %rcx; call isident; pop %rcx; jnc pia_other
    mov %rbx,-32(%rbp)
pia_tok: cmp endp(%rip),%rbx; jae pia_tokend
    movzbq (%rbx),%r8; push %rbx; call isident; pop %rbx; jnc pia_tokend
    inc %rbx; jmp pia_tok
pia_tokend:
    cmp $1,%r12; jne pia_loop
    mov -32(%rbp),%rax; mov %rbx,%rdx; sub %rax,%rdx
    push %rbx; call kwid; pop %rbx; cmp $78,%rax; jne pia_loop
    cmpq $0,-8(%rbp); jl die_trait
    mov %rbx,pos(%rip)
    call peekident; test %rdx,%rdx; jz die_trait
    mov %rax,-48(%rbp); mov %rdx,-56(%rbp)
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    call kw_name_ok; test %rax,%rax; jnz die_trait
    mov -56(%rbp),%rax; add %rax,pos(%rip)
    call gat_parse_decl_param; mov %rax,-120(%rbp)
    # validate param kind against trait decl
    mov -48(%rbp),%rdi; mov -56(%rbp),%rsi; call gat_pkind_of
    cmp -120(%rbp),%rax; jne die_trait
    mov $61,%rdi; call expectc
    cmpq $2,-120(%rbp); jne pia_nogat
    cmpq $2,impl_gen_n(%rip); jae die_trait
    mov impl_gen_n(%rip),%rcx
    lea gp_ptrs(%rip),%rax; mov gat_name_ptr(%rip),%rdx; mov %rdx,(%rax,%rcx,8)
    lea gp_lens(%rip),%rax; mov gat_name_len(%rip),%rdx; mov %rdx,(%rax,%rcx,8)
    mov impl_gen_n(%rip),%rax; inc %rax; mov %rax,gp_n(%rip)
pia_nogat:
    call parse_type; mov %rax,-64(%rbp)
    mov parsed_aux(%rip),%rax; mov %rax,-72(%rbp)
    mov impl_gen_n(%rip),%rax; mov %rax,gp_n(%rip)
    mov $59,%rdi; call expectc
    cmpq $3,-64(%rbp); je die_trait
    cmpq $23,-64(%rbp); je die_trait; cmpq $24,-64(%rbp); je die_trait
    cmpq $25,-64(%rbp); je die_trait
    mov -8(%rbp),%rdi; mov -48(%rbp),%rsi; mov -56(%rbp),%rdx
    call tr_assoc_decl; test %rax,%rax; jz die_trait
    mov assoc_owner(%rip),%rax; cmp -8(%rbp),%rax; jne die_trait
    # own assoc index for bounds
    movq $-1,-80(%rbp); xor %rcx,%rcx
pia_idx: lea tr_assoc_n(%rip),%rax; mov -8(%rbp),%rdx
    cmp (%rax,%rdx,8),%rcx; jae pia_dup
    lea tr_assoc_ptrs(%rip),%rax; mov -8(%rbp),%rdx; shl $2,%rdx
    add %rcx,%rdx; mov (%rax,%rdx,8),%rdi
    lea tr_assoc_lens(%rip),%rax; mov -8(%rbp),%rdx; shl $2,%rdx
    add %rcx,%rdx; mov (%rax,%rdx,8),%rsi
    mov -48(%rbp),%rdx; push %rcx; mov -56(%rbp),%rcx; call tr_name_eq
    pop %rcx; test %rax,%rax; jz pia_idx1; mov %rcx,-80(%rbp)
pia_idx1: inc %rcx; jmp pia_idx
pia_dup:
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    mov -48(%rbp),%rcx; mov -56(%rbp),%r8; call tr_assoc_binding_exists
    test %rax,%rax; jnz die_trait
    mov tr_assoc_impl_count(%rip),%rcx; cmp $128,%rcx; jae die
    incq tr_assoc_impl_count(%rip)
    lea tr_assoc_impls(%rip),%rax; shl $6,%rcx; add %rcx,%rax
    mov -8(%rbp),%rcx; mov %rcx,(%rax)
    mov -16(%rbp),%rcx; mov %rcx,8(%rax)
    mov -24(%rbp),%rcx; mov %rcx,16(%rax)
    mov -48(%rbp),%rcx; mov %rcx,24(%rax)
    mov -56(%rbp),%rcx; mov %rcx,32(%rax)
    mov -64(%rbp),%rcx; mov %rcx,40(%rax)
    mov -72(%rbp),%rcx; mov %rcx,48(%rax)
    mov impl_gen_n(%rip),%rcx; shl $2,%rcx; add -120(%rbp),%rcx
    mov %rcx,56(%rax)
    # assoc bound check
    movq $0,-88(%rbp)
pia_bnd: cmpq $2,-88(%rbp); jae pia_next
    lea tr_assoc_bounds(%rip),%rax; mov -8(%rbp),%rcx; shl $3,%rcx
    mov -80(%rbp),%rdx; shl $1,%rdx; add %rdx,%rcx; add -88(%rbp),%rcx
    mov (%rax,%rcx,8),%rax; mov %rax,-96(%rbp)
    cmp $0,%rax; jl pia_bnd1
    cmpq $13,-64(%rbp); je pia_bnd_param
    cmpq $16,-64(%rbp); je pia_bnd1; cmpq $17,-64(%rbp); je pia_bnd1
    cmpq $33,-64(%rbp); je pia_bnd1; cmpq $34,-64(%rbp); je pia_bnd1
    cmpq $35,-64(%rbp); je pia_bnd1
    mov -64(%rbp),%rdi; mov -72(%rbp),%rsi; call type_has_param
    test %rax,%rax; jnz pia_bnd1
    mov -64(%rbp),%rdi; call tr_deref_kind
    test %rax,%rax; jnz pia_bnd_q; mov -64(%rbp),%rax
pia_bnd_q: mov %rax,%rdi; call tr_base_cat; mov %rax,%rsi
    mov -96(%rbp),%rdi; mov -72(%rbp),%rdx; call tr_impl_exists
    test %rax,%rax; jz die_trait; jmp pia_bnd1
pia_bnd_param:
    movq $0,-104(%rbp); movq $0,-112(%rbp)
pia_bp: cmpq $2,-112(%rbp); jae pia_bp_done
    mov -72(%rbp),%rcx; shl $1,%rcx; add -112(%rbp),%rcx
    lea impl_gen_bounds(%rip),%rax; mov (%rax,%rcx,8),%rdi
    cmp $0,%rdi; jl pia_bp1
    mov -96(%rbp),%rsi; call tr_trait_has
    test %rax,%rax; jz pia_bp1; movq $1,-104(%rbp)
pia_bp1: incq -112(%rbp); jmp pia_bp
pia_bp_done: cmpq $0,-104(%rbp); je die_trait
pia_bnd1: incq -88(%rbp); jmp pia_bnd
pia_next:
    mov pos(%rip),%rbx; jmp pia_loop
pia_other: inc %rbx; jmp pia_loop
pia_done:
    mov -40(%rbp),%rax; mov %rax,pos(%rip)
    pop %r13; pop %r12; pop %rbx; leave; ret
tr_check_super_rec: # rdi tidx rsi tk rdx taux rcx srcpos
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp); xor %rbx,%rbx
1:  lea tr_super_n(%rip),%rax; mov -8(%rbp),%rcx
    cmp (%rax,%rcx,8),%rbx; jae 9f
    lea tr_supers(%rip),%rax; mov -8(%rbp),%rcx; shl $2,%rcx; add %rbx,%rcx
    mov (%rax,%rcx,8),%rax; mov %rax,-40(%rbp)
    mov %rax,%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    push %rbx; call tr_impl_exists; pop %rbx
    test %rax,%rax; jnz 2f
    mov -32(%rbp),%rax; mov %rax,pos(%rip); jmp die_trait
2:  mov -40(%rbp),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; push %rbx; call tr_check_super_rec; pop %rbx
    inc %rbx; jmp 1b
9:  pop %rbx; leave; ret
tr_check_supertraits:
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    xor %rbx,%rbx
1:  cmp tr_impl_count(%rip),%rbx; jae 9f
    lea tr_impls(%rip),%rax; mov %rbx,%rcx; shl $7,%rcx; add %rcx,%rax
    cmpq $3,(%rax); jb 2f
    mov (%rax),%rdi; mov 8(%rax),%rsi; mov 16(%rax),%rdx; mov 24(%rax),%rcx
    push %rbx; call tr_check_super_rec; pop %rbx
2:  inc %rbx; jmp 1b
9:  pop %rbx; leave; ret
tr_check_sig_template: # rdi tidx rsi mptr rdx mlen rcx fidx; ctx/meth_gen set
    push %rbp; mov %rsp,%rbp; sub $160,%rsp; push %rbx; push %r12
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    mov %rdi,%rax; call tr_trait_entry; mov %rax,-40(%rbp)
    movq $-1,-48(%rbp); xor %rbx,%rbx
tcst_find: mov -40(%rbp),%rax; cmp 16(%rax),%rbx; jae tcst_found
    lea 24(%rax),%rax; mov %rbx,%rcx; shl $8,%rcx; add %rcx,%rax
    mov (%rax),%rdi; mov 8(%rax),%rsi; mov -16(%rbp),%rdx; mov -24(%rbp),%rcx
    push %rbx; call tr_name_eq; pop %rbx; test %rax,%rax; jz tcst_f1
    mov %rbx,-48(%rbp)
tcst_f1: inc %rbx; jmp tcst_find
tcst_found: cmpq $0,-48(%rbp); jl die_trait
    mov -40(%rbp),%rax; lea 24(%rax),%rax
    mov -48(%rbp),%rcx; shl $8,%rcx; add %rcx,%rax; mov %rax,-56(%rbp)
    lea fns(%rip),%rax; mov -32(%rbp),%rcx; imul $384,%rcx; add %rcx,%rax
    mov %rax,-64(%rbp)
    mov tr_ctx_recv(%rip),%rcx; mov -56(%rbp),%rax
    cmp 16(%rax),%rcx; jne die_trait
    mov -64(%rbp),%rax; mov 24(%rax),%rcx
    mov -56(%rbp),%rax; cmp 24(%rax),%rcx; jne die_trait
    mov -56(%rbp),%rax; mov 184(%rax),%rax
    cmp meth_gen_n(%rip),%rax; jne die_trait
    # subst setup: trait param i -> 13/(impl_n+i), Self -> ctx
    mov subst_n(%rip),%rax; mov %rax,-72(%rbp)
    mov subst_self_kind(%rip),%rax; mov %rax,-80(%rbp)
    mov subst_self_aux(%rip),%rax; mov %rax,-88(%rbp)
    movq $2,subst_n(%rip)
    lea subst_kind(%rip),%rax; movq $13,(%rax); movq $13,8(%rax)
    lea subst_aux(%rip),%rax; mov impl_gen_n(%rip),%rcx
    mov %rcx,(%rax); inc %rcx; mov %rcx,8(%rax)
    mov tr_ctx_kind(%rip),%rax; mov %rax,subst_self_kind(%rip)
    mov tr_ctx_aux(%rip),%rax; mov %rax,subst_self_aux(%rip)
    # bounds compare
    xor %rbx,%rbx
tcst_bnd: cmp $4,%rbx; jae tcst_params
    mov -56(%rbp),%rax; mov 224(%rax,%rbx,8),%rax
    lea meth_gen_bounds(%rip),%rcx; cmp (%rcx,%rbx,8),%rax; jne die_trait
    mov -8(%rbp),%rax; shl $5,%rax; mov -48(%rbp),%rcx; shl $2,%rcx
    add %rcx,%rax; add %rbx,%rax; mov %rax,-96(%rbp)
    lea tr_meth_assoc_np(%rip),%rcx; mov (%rcx,%rax,8),%rax
    lea meth_bound_assoc_np(%rip),%rcx; mov (%rcx,%rbx,8),%rcx
    test %rax,%rax; jnz tcst_bnd_assoc
    test %rcx,%rcx; jnz die_trait; jmp tcst_bnd_next
tcst_bnd_assoc:
    test %rcx,%rcx; jz die_trait
    mov %rax,-104(%rbp); mov %rcx,-112(%rbp)
    lea tr_meth_assoc_nl(%rip),%rcx; mov -96(%rbp),%rax
    mov (%rcx,%rax,8),%rsi; mov -104(%rbp),%rdi
    lea meth_bound_assoc_nl(%rip),%rcx; mov (%rcx,%rbx,8),%rcx
    mov -112(%rbp),%rdx; push %rbx; call tr_name_eq; pop %rbx
    test %rax,%rax; jz die_trait
    lea tr_meth_assoc_ek(%rip),%rcx; mov -96(%rbp),%rax
    mov (%rcx,%rax,8),%rdi
    lea tr_meth_assoc_ea(%rip),%rcx; mov -96(%rbp),%rax
    mov (%rcx,%rax,8),%rsi; push %rbx; call subst_type; pop %rbx
    mov %rax,-104(%rbp); mov %rdx,-112(%rbp)
    lea meth_bound_assoc_ek(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    cmp -104(%rbp),%rax; jne tcst_bnd_compat
    lea meth_bound_assoc_ea(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    cmp -112(%rbp),%rax; je tcst_bnd_next
tcst_bnd_compat:
    mov -104(%rbp),%rdi; mov -112(%rbp),%rsi
    lea meth_bound_assoc_ek(%rip),%rcx; mov (%rcx,%rbx,8),%rdx
    lea meth_bound_assoc_ea(%rip),%rcx; mov (%rcx,%rbx,8),%rcx
    push %rbx; call types_compat; pop %rbx; test %rax,%rax; jz die_trait
tcst_bnd_next: inc %rbx; jmp tcst_bnd
tcst_params:
    xor %rbx,%rbx
tcst_p: mov -56(%rbp),%rax; cmp 24(%rax),%rbx; jae tcst_ret
    mov -56(%rbp),%rdi; mov %rbx,%rsi; call trm_ptype; mov %rax,-104(%rbp)
    mov -56(%rbp),%rdi; mov %rbx,%rsi; call trm_paux; mov %rax,%rsi
    mov -104(%rbp),%rdi; push %rbx; call subst_type; pop %rbx
    mov %rax,-104(%rbp); mov %rdx,-112(%rbp)
    mov -64(%rbp),%rdi; mov %rbx,%rsi; call ffi_ptype; mov %rax,-120(%rbp)
    mov -64(%rbp),%rdi; mov %rbx,%rsi; call ffi_paux; mov %rax,-128(%rbp)
    mov -104(%rbp),%rax; cmp -120(%rbp),%rax; jne tcst_p_compat
    mov -112(%rbp),%rax; cmp -128(%rbp),%rax; je tcst_p_next
tcst_p_compat:
    mov -104(%rbp),%rdi; mov -112(%rbp),%rsi
    mov -120(%rbp),%rdx; mov -128(%rbp),%rcx
    push %rbx; call types_compat; pop %rbx; test %rax,%rax; jz die_trait
    mov -120(%rbp),%rdi; mov -128(%rbp),%rsi
    mov -104(%rbp),%rdx; mov -112(%rbp),%rcx
    push %rbx; call types_compat; pop %rbx; test %rax,%rax; jz die_trait
tcst_p_next: inc %rbx; jmp tcst_p
tcst_ret:
    mov -56(%rbp),%rax; mov 128(%rax),%rdi; mov 136(%rax),%rsi
    call subst_type; mov %rax,-104(%rbp); mov %rdx,-112(%rbp)
    mov -64(%rbp),%rax; mov 16(%rax),%rax; mov %rax,-120(%rbp)
    mov -64(%rbp),%rax; mov 80(%rax),%rax; mov %rax,-128(%rbp)
    mov -104(%rbp),%rax; cmp -120(%rbp),%rax; jne tcst_r_compat
    mov -112(%rbp),%rax; cmp -128(%rbp),%rax; je tcst_done
tcst_r_compat:
    mov -104(%rbp),%rdi; mov -112(%rbp),%rsi
    mov -120(%rbp),%rdx; mov -128(%rbp),%rcx
    call types_compat; test %rax,%rax; jz die_trait
    mov -120(%rbp),%rdi; mov -128(%rbp),%rsi
    mov -104(%rbp),%rdx; mov -112(%rbp),%rcx
    call types_compat; test %rax,%rax; jz die_trait
tcst_done:
    mov -72(%rbp),%rax; mov %rax,subst_n(%rip)
    mov -80(%rbp),%rax; mov %rax,subst_self_kind(%rip)
    mov -88(%rbp),%rax; mov %rax,subst_self_aux(%rip)
    pop %r12; pop %rbx; leave; ret
parse_trait: # pos at trait kw
    push %rbp; mov %rsp,%rbp; sub $128,%rsp; push %rbx; push %r12
    mov $40,%rdi; call acceptkw; test %rax,%rax; jz die
    call peekident; test %rdx,%rdx; jz die_trait
    mov %rax,-8(%rbp); mov %rdx,-16(%rbp)
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx; test %rax,%rax; jnz die_trait
    mov -16(%rbp),%rax; add %rax,pos(%rip)
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call lang_bound_kind
    test %rax,%rax; jnz die_sendsync
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call tr_find_trait
    cmp $0,%rax; jl pt_new; cmp $3,%rax; jb die_drop; jmp die_trait
pt_new: mov tr_trait_count(%rip),%rbx; cmp $64,%rbx; jae die
    incq tr_trait_count(%rip)
    lea tr_traits(%rip),%rax; mov %rbx,%rcx; shl $11,%rcx; add %rcx,%rax
    mov %rax,-24(%rbp)
    xor %rcx,%rcx
1:  cmp $256,%rcx; jae 2f; movq $0,(%rax,%rcx,8); inc %rcx; jmp 1b
2:  mov -24(%rbp),%rax; mov -8(%rbp),%rcx; mov %rcx,(%rax)
    mov -16(%rbp),%rcx; mov %rcx,8(%rax)
    mov %rbx,-104(%rbp); mov %rbx,cur_trait_idx(%rip)
    lea tr_super_n(%rip),%rax; movq $0,(%rax,%rbx,8)
    lea tr_assoc_n(%rip),%rax; movq $0,(%rax,%rbx,8)
    mov $58,%rdi; call acceptc; test %rax,%rax; jz pt_brace
pt_super:
    call peekident; test %rdx,%rdx; jz die_trait
    mov %rax,-32(%rbp); mov %rdx,-40(%rbp)
    mov %rax,%rdi; mov %rdx,%rsi; mov -8(%rbp),%rdx; mov -16(%rbp),%rcx
    call tr_name_eq; test %rax,%rax; jnz die_trait
    mov -32(%rbp),%rdi; mov -40(%rbp),%rsi
    mov -40(%rbp),%rax; add %rax,pos(%rip)
    call tr_find_trait; cmp $3,%rax; jl die_trait
    mov %rax,-112(%rbp)
    lea tr_super_n(%rip),%rcx; mov -104(%rbp),%rdx
    cmpq $4,(%rcx,%rdx,8); jae die_trait
    xor %rcx,%rcx
pt_super_dup:
    lea tr_super_n(%rip),%rax; mov -104(%rbp),%rdx
    cmp (%rax,%rdx,8),%rcx; jae pt_super_add
    lea tr_supers(%rip),%rax; mov -104(%rbp),%rdx; shl $2,%rdx
    add %rcx,%rdx; mov (%rax,%rdx,8),%rax; cmp -112(%rbp),%rax
    je die_trait; inc %rcx; jmp pt_super_dup
pt_super_add:
    lea tr_supers(%rip),%rax; mov -104(%rbp),%rcx; shl $2,%rcx
    lea tr_super_n(%rip),%rdx; mov -104(%rbp),%r8
    add (%rdx,%r8,8),%rcx; mov -112(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea tr_super_n(%rip),%rax; mov -104(%rbp),%rcx; incq (%rax,%rcx,8)
    mov $43,%rdi; call acceptc; test %rax,%rax; jnz pt_super
pt_brace:
    mov $123,%rdi; call expectc; xor %r12,%r12
    mov -104(%rbp),%rdi; call tr_prescan_trait_assoc
3:  mov $125,%rdi; call acceptc; test %rax,%rax; jnz 99f
    mov $78,%rdi; call acceptkw; test %rax,%rax; jz pt_method
    call peekident; test %rdx,%rdx; jz die_trait; add %rdx,pos(%rip)
    call gat_parse_decl_param
    mov $58,%rdi; call acceptc; test %rax,%rax; jz pt_assoc_semi
pt_assoc_bound:
    call peekident; test %rdx,%rdx; jz die_trait; add %rdx,pos(%rip)
    mov $43,%rdi; call acceptc; test %rax,%rax; jnz pt_assoc_bound
pt_assoc_semi:
    mov $59,%rdi; call expectc; jmp 3b
pt_method:
    cmp $8,%r12; jae die
    mov $33,%rdi; call acceptkw
    mov $1,%rdi; call acceptkw; test %rax,%rax; jz die_trait
    call peekident; test %rdx,%rdx; jz die_trait
    mov %rax,-32(%rbp); mov %rdx,-40(%rbp)
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx; test %rax,%rax; jnz die_trait
    mov -40(%rbp),%rax; add %rax,pos(%rip)
    xor %rbx,%rbx
31: cmp %r12,%rbx; jae 32f
    mov -24(%rbp),%rax; lea 24(%rax),%rax; mov %rbx,%rcx; shl $8,%rcx; add %rcx,%rax
    mov (%rax),%rdi; mov 8(%rax),%rsi; mov -32(%rbp),%rdx; mov -40(%rbp),%rcx
    push %rbx; call tr_name_eq; pop %rbx; test %rax,%rax; jnz die_trait
    inc %rbx; jmp 31b
32: mov -24(%rbp),%rax; lea 24(%rax),%rax; mov %r12,%rcx; shl $8,%rcx; add %rcx,%rax
    mov %rax,-48(%rbp)
    mov -32(%rbp),%rcx; mov %rcx,(%rax); mov -40(%rbp),%rcx; mov %rcx,8(%rax)
    call skip; mov pos(%rip),%rax; mov -48(%rbp),%rcx; mov %rax,152(%rcx)
    movq $0,gp_n(%rip); movq $0,gp_concrete(%rip); movq $0,lt_decl_count(%rip)
    call peekc; cmp $60,%rax; jne pt_no_gen
    xor %rdi,%rdi; call parse_gen_params
    mov -48(%rbp),%rax; mov gp_tmp_n(%rip),%rcx; mov %rcx,184(%rax)
    lea gp_tmp_ptrs(%rip),%rcx; mov (%rcx),%rdx; mov %rdx,192(%rax)
    lea gp_tmp_lens(%rip),%rcx; mov (%rcx),%rdx; mov %rdx,200(%rax)
    lea gp_tmp_ptrs(%rip),%rcx; mov 8(%rcx),%rdx; mov %rdx,208(%rax)
    lea gp_tmp_lens(%rip),%rcx; mov 8(%rcx),%rdx; mov %rdx,216(%rax)
    xor %rcx,%rcx
pt_gen_bnd: cmp $4,%rcx; jae pt_gen_done
    lea gp_tmp_bounds(%rip),%rax; mov (%rax,%rcx,8),%rdx
    mov -48(%rbp),%rax; mov %rdx,224(%rax,%rcx,8)
    mov -104(%rbp),%rax; shl $5,%rax; mov %r12,%rdx; shl $2,%rdx
    add %rdx,%rax; add %rcx,%rax; mov %rax,-112(%rbp)
    lea gp_tmp_assoc_np(%rip),%rax; mov (%rax,%rcx,8),%rdx
    lea tr_meth_assoc_np(%rip),%rax; mov -112(%rbp),%r8; mov %rdx,(%rax,%r8,8)
    lea gp_tmp_assoc_nl(%rip),%rax; mov (%rax,%rcx,8),%rdx
    lea tr_meth_assoc_nl(%rip),%rax; mov -112(%rbp),%r8; mov %rdx,(%rax,%r8,8)
    lea gp_tmp_assoc_ek(%rip),%rax; mov (%rax,%rcx,8),%rdx
    lea tr_meth_assoc_ek(%rip),%rax; mov -112(%rbp),%r8; mov %rdx,(%rax,%r8,8)
    lea gp_tmp_assoc_ea(%rip),%rax; mov (%rax,%rcx,8),%rdx
    lea tr_meth_assoc_ea(%rip),%rax; mov -112(%rbp),%r8; mov %rdx,(%rax,%r8,8)
    inc %rcx; jmp pt_gen_bnd
pt_gen_done:
    mov gp_tmp_n(%rip),%rax; mov %rax,gp_n(%rip)
    jmp pt_params
pt_no_gen:
    mov -48(%rbp),%rax; movq $0,184(%rax)
    movq $-1,224(%rax); movq $-1,232(%rax)
    movq $-1,240(%rax); movq $-1,248(%rax)
pt_params:
    mov $40,%rdi; call expectc
    movq $1,tr_sig_mode(%rip); movq $0,-56(%rbp); movq $0,-64(%rbp)
    mov $41,%rdi; call acceptc; test %rax,%rax; jnz 5f
4:  cmpq $12,-64(%rbp); jae die_params
    movq $0,-72(%rbp)
    cmpq $0,-64(%rbp); jne 44f
    call peekc; cmp $38,%rax; jne 41f
    incq pos(%rip)
    mov $39,%rdi; call acceptc; test %rax,%rax; jz 401f
    call peekident; test %rdx,%rdx; jz die_trait; add %rdx,pos(%rip)
401: mov $9,%rdi; call acceptkw; mov %rax,-80(%rbp)
    mov $39,%rdi; call acceptc; test %rax,%rax; jz 402f
    call peekident; test %rdx,%rdx; jz die_trait; add %rdx,pos(%rip)
    cmpq $0,-80(%rbp); jne 402f
    mov $9,%rdi; call acceptkw; mov %rax,-80(%rbp)
402: call peekident; test %rdx,%rdx; jz die_trait
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    cmp $44,%rax; jne die_trait; add %rdx,pos(%rip)
    movq $1,-56(%rbp); cmpq $0,-80(%rbp); je 40f; movq $2,-56(%rbp)
40: mov -48(%rbp),%rax; mov -56(%rbp),%rcx; add $18,%rcx; mov %rcx,32(%rax)
    movq $0,80(%rax); movq $1,-72(%rbp); jmp 48f
41: call peekident; test %rdx,%rdx; jz 44f
    mov %rax,-88(%rbp); mov %rdx,-96(%rbp)
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    cmp $44,%rax; jne 44f
    mov pos(%rip),%rax; add %rdx,%rax
42: cmp endp(%rip),%rax; jae 44f; movzbq (%rax),%rcx
    cmp $32,%rcx; je 43f; cmp $9,%rcx; je 43f
    cmp $10,%rcx; je 43f; cmp $13,%rcx; jne 421f
43: inc %rax; jmp 42b
421: cmp $44,%rcx; je 422f; cmp $41,%rcx; jne 44f
422: mov -96(%rbp),%rax; add %rax,pos(%rip)
    movq $3,-56(%rbp)
    mov -48(%rbp),%rax; movq $18,32(%rax); movq $0,80(%rax)
    movq $1,-72(%rbp); jmp 48f
44: mov $9,%rdi; call acceptkw
    call peekident; test %rdx,%rdx; jz die_trait; add %rdx,pos(%rip)
    mov $58,%rdi; call expectc; call parse_type
    mov -48(%rbp),%rdi; mov -64(%rbp),%rsi; mov %rax,%rdx
    mov parsed_aux(%rip),%rcx; call trm_pset
48: incq -64(%rbp)
    mov $44,%rdi; call acceptc; test %rax,%rax; jnz 4b
    mov $41,%rdi; call expectc
5:  mov -48(%rbp),%rax; mov -56(%rbp),%rcx; mov %rcx,16(%rax)
    mov -64(%rbp),%rcx; mov %rcx,24(%rax)
    movq $1,128(%rax); movq $0,136(%rax)
    call peekc; cmp $45,%rax; jne 6f
    incq pos(%rip); mov $62,%rdi; call expectc; call parse_type
    mov -48(%rbp),%rcx; mov %rax,128(%rcx)
    mov parsed_aux(%rip),%rax; mov %rax,136(%rcx)
6:  movq $0,tr_sig_mode(%rip); movq $0,gp_n(%rip); movq $0,gp_concrete(%rip)
    call skip; mov pos(%rip),%rax; mov -48(%rbp),%rcx; mov %rax,160(%rcx)
    mov $59,%rdi; call acceptc; test %rax,%rax; jnz 7f
    call peekc; cmp $123,%rax; jne die_trait
    mov -48(%rbp),%rax; movq $1,144(%rax)
    mov pos(%rip),%rax; mov -48(%rbp),%rcx; mov %rax,168(%rcx)
    call tr_skip_body
    mov pos(%rip),%rax; mov -48(%rbp),%rcx; mov %rax,176(%rcx)
7:  inc %r12; mov -24(%rbp),%rax; mov %r12,16(%rax); jmp 3b
99: test %r12,%r12; jnz pt_done
    lea tr_assoc_n(%rip),%rax; mov -104(%rbp),%rcx
    cmpq $0,(%rax,%rcx,8); je die_trait
pt_done:
    movq $-1,cur_trait_idx(%rip); movq $0,gp_n(%rip)
    pop %r12; pop %rbx; leave; ret
tr_parse_impl_type: # rdi ptr rsi len -> rax tk, tr_aux_out taux
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); movq $0,tr_aux_out(%rip)
    mov %rdi,%rax; mov %rsi,%rdx; call kwid
    cmp $11,%rax; jne 1f; mov $1,%rax; leave; ret
1:  cmp $12,%rax; jne 11f; mov $2,%rax; leave; ret
11: cmp $75,%rax; jne 2f; mov $28,%rax; leave; ret
2:  mov -8(%rbp),%rax; mov -16(%rbp),%rdx; call find_struct
    cmp $0,%rax; jl 3f; mov %rax,-24(%rbp)
    xor %rdi,%rdi; mov %rax,%rsi; call parse_decl_type
    cmp $6,%rax; jne die_trait
    mov parsed_aux(%rip),%rax; mov %rax,tr_aux_out(%rip); mov $6,%rax
    leave; ret
3:  mov -8(%rbp),%rax; mov -16(%rbp),%rdx; call find_enum
    cmp $0,%rax; jl die_trait; mov %rax,-24(%rbp)
    mov $1,%rdi; mov %rax,%rsi; call parse_decl_type
    cmp $7,%rax; jne die_trait
    mov parsed_aux(%rip),%rax; mov %rax,tr_aux_out(%rip); mov $7,%rax
    leave; ret
tr_register_method: # rdi mptr rsi mlen rdx fidx (ctx globals)
    mov tr_method_count(%rip),%rcx; cmp $4096,%rcx; jae die_implcap
    incq tr_method_count(%rip)
    lea tr_methods(%rip),%rax; shl $7,%rcx; add %rcx,%rax
    mov tr_ctx_kind(%rip),%rcx; mov %rcx,(%rax)
    mov tr_ctx_aux(%rip),%rcx; mov %rcx,8(%rax)
    mov %rdi,16(%rax); mov %rsi,24(%rax)
    mov tr_ctx_trait(%rip),%rcx; mov %rcx,32(%rax)
    mov tr_ctx_recv(%rip),%rcx; mov %rcx,40(%rax)
    mov %rdx,48(%rax); movq $0,72(%rax); movq $0,80(%rax); ret
tr_check_sig: # rdi tidx rsi mptr rdx mlen rcx fidx (ctx kind/aux set)
    push %rbp; mov %rsp,%rbp; sub $96,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    lea tr_traits(%rip),%rax; shl $11,%rdi; add %rdi,%rax; mov %rax,-40(%rbp)
    movq $-1,-48(%rbp); xor %rbx,%rbx
1:  cmp 16(%rax),%rbx; jae 2f
    lea 24(%rax),%rax; mov %rbx,%rcx; shl $8,%rcx; add %rcx,%rax
    mov (%rax),%rdi; mov 8(%rax),%rsi; mov -16(%rbp),%rdx; mov -24(%rbp),%rcx
    push %rbx; call tr_name_eq; pop %rbx; test %rax,%rax; jz 11f
    mov %rbx,-48(%rbp)
11: inc %rbx; mov -40(%rbp),%rax; jmp 1b
2:  cmpq $0,-48(%rbp); jl tcs_die
    mov -40(%rbp),%rax; lea 24(%rax),%rax
    mov -48(%rbp),%rcx; shl $8,%rcx; add %rcx,%rax; mov %rax,-56(%rbp)
    lea fns(%rip),%rax; mov -32(%rbp),%rcx; imul $384,%rcx; add %rcx,%rax
    mov %rax,-64(%rbp)
    mov -56(%rbp),%rax; cmpq $0,184(%rax); jne tcs_die
    mov tr_ctx_recv(%rip),%rcx
    mov -56(%rbp),%rax; cmp 16(%rax),%rcx; jne tcs_die
    mov -64(%rbp),%rax; mov 24(%rax),%rcx
    mov -56(%rbp),%rax; cmp 24(%rax),%rcx; jne tcs_die
    xor %rbx,%rbx
3:  mov -56(%rbp),%rax; cmp 24(%rax),%rbx; jae 4f
    mov -56(%rbp),%rdi; mov %rbx,%rsi; call trm_ptype; mov %rax,-72(%rbp)
    mov -56(%rbp),%rdi; mov %rbx,%rsi; call trm_paux; mov %rax,%rsi
    mov -72(%rbp),%rdi
    mov tr_ctx_kind(%rip),%rdx; mov tr_ctx_aux(%rip),%rcx
    push %rbx; call tr_resolve_sig; pop %rbx
    mov %rax,%rdi; mov tr_aux_out(%rip),%rsi
    mov %rdi,-72(%rbp); mov %rsi,-80(%rbp)
    mov -64(%rbp),%rdi; mov %rbx,%rsi; call ffi_ptype; mov %rax,%rdx
    mov -64(%rbp),%rdi; mov %rbx,%rsi; push %rdx; call ffi_paux; mov %rax,%rcx; pop %rdx
    mov -72(%rbp),%rdi; mov -80(%rbp),%rsi
    push %rbx; call types_compat; pop %rbx; test %rax,%rax; jz tcs_die
    inc %rbx; jmp 3b
4:  mov -56(%rbp),%rax; mov 128(%rax),%rdi; mov 136(%rax),%rsi
    mov tr_ctx_kind(%rip),%rdx; mov tr_ctx_aux(%rip),%rcx; call tr_resolve_sig
    mov %rax,%rdi; mov tr_aux_out(%rip),%rsi
    mov -64(%rbp),%rax; mov 16(%rax),%rdx; mov 80(%rax),%rcx
    call types_compat; test %rax,%rax; jz tcs_die
    mov -48(%rbp),%rax; pop %rbx; leave; ret
tcs_die: cmpq $3,-8(%rbp); jb die_drop; jmp die_trait
tr_ov_exact_dup: # rdi tk rsi taux rdx mptr rcx mlen r8 new fidx -> rax 1/0
    push %rbp; mov %rsp,%rbp; sub $96,%rsp; push %rbx; push %r12
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp); mov %r8,-40(%rbp); xor %rbx,%rbx
1:  cmp tr_method_count(%rip),%rbx; jae 9f
    lea tr_methods(%rip),%rax; mov %rbx,%rcx; shl $7,%rcx; add %rcx,%rax
    mov %rax,-48(%rbp)
    cmpq $0,32(%rax); jge 8f
    mov 48(%rax),%rax; cmp -40(%rbp),%rax; je 8f
    mov -48(%rbp),%rax; mov tr_ctx_recv(%rip),%rcx; cmp %rcx,40(%rax); jne 8f
    mov 16(%rax),%rdi; mov 24(%rax),%rsi; mov -24(%rbp),%rdx; mov -32(%rbp),%rcx
    push %rbx; call tr_name_eq; pop %rbx; test %rax,%rax; jz 8f
    mov -48(%rbp),%rax; mov (%rax),%rdi; mov 8(%rax),%rsi
    mov -8(%rbp),%rdx; mov -16(%rbp),%rcx
    push %rbx; call tr_type_overlap; pop %rbx; test %rax,%rax; jz 8f
    lea fns(%rip),%rax; mov -48(%rbp),%rcx; mov 48(%rcx),%rcx
    imul $384,%rcx; add %rcx,%rax; mov %rax,-56(%rbp)
    lea fns(%rip),%rax; mov -40(%rbp),%rcx; imul $384,%rcx; add %rcx,%rax
    mov %rax,-64(%rbp)
    mov 24(%rax),%rcx; mov -56(%rbp),%rax; cmp %rcx,24(%rax); jne 8f
    xor %r12,%r12
2:  mov -64(%rbp),%rax; cmp 24(%rax),%r12; jae 7f
    mov -56(%rbp),%rdi; mov %r12,%rsi; push %rbx; push %r12; call ffi_ptype
    pop %r12; pop %rbx; mov %rax,-72(%rbp)
    mov -64(%rbp),%rdi; mov %r12,%rsi; push %rbx; push %r12; call ffi_ptype
    pop %r12; pop %rbx; cmp -72(%rbp),%rax; jne 8f
    mov -56(%rbp),%rdi; mov %r12,%rsi; push %rbx; push %r12; call ffi_paux
    pop %r12; pop %rbx; mov %rax,-72(%rbp)
    mov -64(%rbp),%rdi; mov %r12,%rsi; push %rbx; push %r12; call ffi_paux
    pop %r12; pop %rbx; cmp -72(%rbp),%rax; jne 8f
    inc %r12; jmp 2b
7:  mov $1,%rax; pop %r12; pop %rbx; leave; ret
8:  inc %rbx; jmp 1b
9:  xor %eax,%eax; pop %r12; pop %rbx; leave; ret
tr_parse_one_method: # rdi tidx rsi tk rdx taux; tr_method_mode
    # 1 = SY2 pre-register signature only, 0 = definition (reuses
    # a pending pre-registration with matching source start)
    push %rbp; mov %rsp,%rbp; sub $160,%rsp; push %rbx; push %r12
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    movq $0,-128(%rbp); movq $-1,-136(%rbp)
    mov tr_method_mode(%rip),%rax; mov %rax,-144(%rbp)
    call skip
    mov pos(%rip),%rax; mov %rax,-32(%rbp)
    xor %rbx,%rbx
tpm_pend: cmp tr_method_count(%rip),%rbx; jae tpm_pend_done
    lea tr_methods(%rip),%rax; mov %rbx,%rcx; shl $7,%rcx; add %rcx,%rax
    cmpq $1,72(%rax); jne tpm_pend_next
    mov -32(%rbp),%rcx; cmp %rcx,80(%rax); jne tpm_pend_next
    mov %rbx,-136(%rbp)
tpm_pend_next: inc %rbx; jmp tpm_pend
tpm_pend_done:
    cmpq $0,-136(%rbp); jl tpm_pend_go
    cmpq $0,-144(%rbp); je tpm_pend_def
    mov -32(%rbp),%rax; mov %rax,pos(%rip)
    call tr_skip_method_text; jmp tpm_ret
tpm_pend_def:
    lea tr_methods(%rip),%rax; mov -136(%rbp),%rcx; shl $7,%rcx
    add %rcx,%rax; cmpq $0,56(%rax); jne tpm_pend_tmpl
    cmpq $0,64(%rax); je tpm_pend_go
tpm_pend_tmpl: # generic method: template registration complete
    movq $0,72(%rax)
    mov -32(%rbp),%rax; mov %rax,pos(%rip)
    call tr_skip_method_text; jmp tpm_ret
tpm_pend_go:
    mov $37,%rdi; call acceptkw; mov %rax,-80(%rbp)
    mov $33,%rdi; call acceptkw; mov %rax,-88(%rbp)
    test %rax,%rax; jz tpm_fn
    cmpq $0,-8(%rbp); jl tpm_fn; cmpq $3,-8(%rbp); jb die_drop
tpm_fn:
    mov $1,%rdi; call acceptkw; test %rax,%rax; jz tpm_die
    call peekident; test %rdx,%rdx; jz tpm_die
    mov %rax,-40(%rbp); mov %rdx,-48(%rbp); add %rdx,pos(%rip)
    xor %rbx,%rbx
tpm_dup: cmp tr_method_count(%rip),%rbx; jae tpm_dup_done
    cmp -136(%rbp),%rbx; je tpm_dup_next
    lea tr_methods(%rip),%rax; mov %rbx,%rcx; shl $7,%rcx; add %rcx,%rax
    mov %rax,-56(%rbp)
    mov -8(%rbp),%rcx; cmp %rcx,32(%rax); jne tpm_dup_next
    mov 16(%rax),%rdi; mov 24(%rax),%rsi; mov -40(%rbp),%rdx; mov -48(%rbp),%rcx
    push %rbx; call tr_name_eq; pop %rbx; test %rax,%rax; jz tpm_dup_next
    mov -56(%rbp),%rax; mov (%rax),%rdi; mov 8(%rax),%rsi
    mov -16(%rbp),%rdx; mov -24(%rbp),%rcx
    push %rbx; call tr_type_overlap; pop %rbx; test %rax,%rax; jz tpm_dup_next
    cmpq $0,-8(%rbp); jge tpm_die # trait/Drop: single
    mov -56(%rbp),%rax; cmpq $0,56(%rax); jne die_overload
    cmpq $0,64(%rax); jne die_overload
    movq $1,-128(%rbp) # CL12 inherent overload candidate
tpm_dup_next: inc %rbx; jmp tpm_dup
tpm_dup_done:
    # CL12: hash parameter-list text for __ov<hash> mangling
    mov pos(%rip),%rbx; movq $5381,tr_ov_hash(%rip)
tpm_ov_find: cmp endp(%rip),%rbx; jae tpm_ov_done
    movzbq (%rbx),%rcx; cmp $40,%rcx; je tpm_ov_start
    cmp $123,%rcx; je tpm_ov_done; cmp $59,%rcx; je tpm_ov_done
    inc %rbx; jmp tpm_ov_find
tpm_ov_start: inc %rbx; mov $1,%r12
tpm_ov_loop: cmp endp(%rip),%rbx; jae tpm_ov_done
    movzbq (%rbx),%rcx; inc %rbx
    cmp $32,%rcx; je tpm_ov_loop; cmp $9,%rcx; je tpm_ov_loop
    cmp $10,%rcx; je tpm_ov_loop; cmp $13,%rcx; je tpm_ov_loop
    cmp $40,%rcx; jne tpm_ov_h; inc %r12
tpm_ov_h: cmp $41,%rcx; jne tpm_ov_hash
    dec %r12; test %r12,%r12; jz tpm_ov_done
tpm_ov_hash:
    mov tr_ov_hash(%rip),%rax; imul $31,%rax; add %rcx,%rax
    xor %rdx,%rdx; mov $1000003,%r8; div %r8; mov %rdx,tr_ov_hash(%rip)
    jmp tpm_ov_loop
tpm_ov_done:
    cmpq $0,-8(%rbp); jl tpm_gen
    mov -8(%rbp),%rdi; call tr_trait_entry; mov %rax,-56(%rbp)
    movq $0,-64(%rbp); xor %rbx,%rbx
tpm_exist: mov -56(%rbp),%rax; cmp 16(%rax),%rbx; jae tpm_exist_done
    lea 24(%rax),%rax; mov %rbx,%rcx; shl $8,%rcx; add %rcx,%rax
    mov (%rax),%rdi; mov 8(%rax),%rsi; mov -40(%rbp),%rdx; mov -48(%rbp),%rcx
    push %rbx; call tr_name_eq; pop %rbx; test %rax,%rax; jz tpm_exist_next
    movq $1,-64(%rbp)
tpm_exist_next: inc %rbx; jmp tpm_exist
tpm_exist_done: cmpq $0,-64(%rbp); je tpm_die
tpm_gen:
    movq $0,meth_gen_n(%rip)
    xor %rcx,%rcx
tpm_meth_init: cmp $4,%rcx; jae tpm_meth_init_done
    lea meth_gen_bounds(%rip),%rax; movq $-1,(%rax,%rcx,8)
    lea meth_bound_assoc_np(%rip),%rax; movq $0,(%rax,%rcx,8)
    inc %rcx; jmp tpm_meth_init
tpm_meth_init_done:
    call peekc; cmp $60,%rax; jne tpm_template_check
    xor %rcx,%rcx
tpm_gp_preset: cmp impl_gen_n(%rip),%rcx; jae tpm_gp_preset_done
    lea impl_gen_ptrs(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea gp_ptrs(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea impl_gen_lens(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea gp_lens(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    inc %rcx; jmp tpm_gp_preset
tpm_gp_preset_done:
    mov impl_gen_n(%rip),%rdi; call parse_gen_params
    call copy_tmp_to_meth
tpm_template_check:
    cmpq $0,-128(%rbp); je tpm_tc_go
    cmpq $0,impl_gen_n(%rip); jne die_overload
    cmpq $0,meth_gen_n(%rip); jne die_overload
tpm_tc_go:
    cmpq $0,impl_gen_n(%rip); jne tpm_template
    cmpq $0,meth_gen_n(%rip); jne tpm_template
    # concrete path
    mov -32(%rbp),%rax; mov %rax,pos(%rip)
    mov -16(%rbp),%rax; mov %rax,tr_ctx_kind(%rip)
    mov -24(%rbp),%rax; mov %rax,tr_ctx_aux(%rip)
    mov -8(%rbp),%rax; mov %rax,tr_ctx_trait(%rip)
    movq $0,tr_ctx_recv(%rip); movq $0,gp_n(%rip)
    mov fncount(%rip),%rax; mov %rax,-72(%rbp)
    mov -144(%rbp),%rax; mov %rax,tr_decl_mode(%rip)
    call parse_fn
    movq $0,tr_decl_mode(%rip)
    cmpq $0,-136(%rbp); jl tpm_fncount_chk
    lea tr_methods(%rip),%rax; mov -136(%rbp),%rcx; shl $7,%rcx
    add %rcx,%rax; mov 48(%rax),%rax; mov %rax,-72(%rbp)
    jmp tpm_no_dupchk_pre
tpm_fncount_chk:
    mov fncount(%rip),%rax; cmp -72(%rbp),%rax; je tpm_die
tpm_no_dupchk_pre:
    cmpq $0,-128(%rbp); je tpm_no_dupchk
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; mov -40(%rbp),%rdx
    mov -48(%rbp),%rcx; mov -72(%rbp),%r8; call tr_ov_exact_dup
    test %rax,%rax; jnz die_overload
tpm_no_dupchk:
    cmpq $0,-8(%rbp); jl tpm_concrete_reg
    mov -8(%rbp),%rdi; mov -40(%rbp),%rsi; mov -48(%rbp),%rdx
    mov -72(%rbp),%rcx; call tr_check_sig
tpm_concrete_reg:
    cmpq $0,-136(%rbp); jl tpm_concrete_new
    lea tr_methods(%rip),%rax; mov -136(%rbp),%rcx; shl $7,%rcx
    add %rcx,%rax
    mov tr_ctx_recv(%rip),%rcx; mov %rcx,40(%rax)
    mov -72(%rbp),%rcx; mov %rcx,48(%rax); movq $0,72(%rax)
    jmp tpm_ret_ctx
tpm_concrete_new:
    mov -40(%rbp),%rdi; mov -48(%rbp),%rsi; mov -72(%rbp),%rdx
    call tr_register_method
    movq $0,56(%rax); movq $0,64(%rax)
    mov -144(%rbp),%rcx; mov %rcx,72(%rax)
    mov -32(%rbp),%rcx; mov %rcx,80(%rax)
tpm_ret_ctx:
    movq $0,tr_ctx_kind(%rip)
tpm_ret:
    pop %r12; pop %rbx; leave; ret
tpm_template:
    movq $0,param_words(%rip); movq $0,hint_kind(%rip)
    mov impl_gen_n(%rip),%rax; add meth_gen_n(%rip),%rax
    cmp $2,%rax; ja die_trait; mov %rax,-96(%rbp)
    mov -16(%rbp),%rax; mov %rax,tr_ctx_kind(%rip)
    mov -24(%rbp),%rax; mov %rax,tr_ctx_aux(%rip)
    mov -8(%rbp),%rax; mov %rax,tr_ctx_trait(%rip)
    movq $0,tr_ctx_recv(%rip)
    xor %rcx,%rcx
tpm_gp_all: cmp -96(%rbp),%rcx; jae tpm_gp_all_done
    cmp impl_gen_n(%rip),%rcx; jae tpm_gp_meth
    lea impl_gen_ptrs(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea gp_ptrs(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea impl_gen_lens(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea gp_lens(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    inc %rcx; jmp tpm_gp_all
tpm_gp_meth:
    mov %rcx,%rdx; sub impl_gen_n(%rip),%rdx
    lea meth_gen_ptrs(%rip),%rax; mov (%rax,%rdx,8),%rax
    lea gp_ptrs(%rip),%r8; mov %rax,(%r8,%rcx,8)
    lea meth_gen_lens(%rip),%rax; mov (%rax,%rdx,8),%rax
    lea gp_lens(%rip),%r8; mov %rax,(%r8,%rcx,8)
    inc %rcx; jmp tpm_gp_all
tpm_gp_all_done:
    mov -96(%rbp),%rax; mov %rax,gp_n(%rip); movq $0,gp_concrete(%rip)
    mov $40,%rdi; call expectc; xor %rbx,%rbx
tpm_param_loop:
    mov $41,%rdi; call acceptc; test %rax,%rax; jnz tpm_params_done
    cmp $12,%rbx; jae die_params
    test %rbx,%rbx; jnz tpm_param_normal
    call peekc; cmp $38,%rax; jne tpm_param_byval
    incq pos(%rip)
    mov $39,%rdi; call acceptc; test %rax,%rax; jz tpm_recv1
    call peekident; test %rdx,%rdx; jz die_trait; add %rdx,pos(%rip)
tpm_recv1: mov $9,%rdi; call acceptkw; mov %rax,-104(%rbp)
    mov $39,%rdi; call acceptc; test %rax,%rax; jz tpm_recv2
    call peekident; test %rdx,%rdx; jz die_trait; add %rdx,pos(%rip)
    cmpq $0,-104(%rbp); jne tpm_recv2
    mov $9,%rdi; call acceptkw; mov %rax,-104(%rbp)
tpm_recv2:
    call peekident; test %rdx,%rdx; jz die_trait
    mov %rax,-112(%rbp); mov %rdx,-120(%rbp)
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    cmp $44,%rax; jne die_trait
    mov -120(%rbp),%rax; add %rax,pos(%rip)
    movq $1,tr_ctx_recv(%rip); cmpq $0,-104(%rbp); je tpm_recv_type
    movq $2,tr_ctx_recv(%rip)
tpm_recv_type:
    mov tr_ctx_recv(%rip),%rdi; call tr_recv_type
    test %rax,%rax; jz die_trait
    lea param_types(%rip),%rcx; mov %rax,(%rcx)
    lea param_auxs(%rip),%rcx; mov tr_aux_out(%rip),%rax; mov %rax,(%rcx)
    lea param_name_ptrs(%rip),%rcx; mov -112(%rbp),%rax; mov %rax,(%rcx)
    lea param_name_lens(%rip),%rcx; mov -120(%rbp),%rax; mov %rax,(%rcx)
    lea param_lt_ids(%rip),%rcx; movq $0,(%rcx)
    inc %rbx; mov $44,%rdi; call acceptc; jmp tpm_param_loop
tpm_param_byval:
    call peekident; test %rdx,%rdx; jz tpm_param_normal
    mov %rax,-112(%rbp); mov %rdx,-120(%rbp)
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    cmp $44,%rax; jne tpm_param_normal
    mov pos(%rip),%rax; add -120(%rbp),%rax
tpm_byval_ws: cmp endp(%rip),%rax; jae tpm_param_normal
    movzbq (%rax),%rcx
    cmp $32,%rcx; je tpm_byval_ws1; cmp $9,%rcx; je tpm_byval_ws1
    cmp $10,%rcx; je tpm_byval_ws1; cmp $13,%rcx; jne tpm_byval_chk
tpm_byval_ws1: inc %rax; jmp tpm_byval_ws
tpm_byval_chk: cmp $44,%rcx; je tpm_byval_ok
    cmp $41,%rcx; jne tpm_param_normal
tpm_byval_ok:
    mov -120(%rbp),%rax; add %rax,pos(%rip)
    movq $3,tr_ctx_recv(%rip)
    cmpq $6,tr_ctx_kind(%rip); je die_trait
    cmpq $7,tr_ctx_kind(%rip); je die_trait
    lea param_types(%rip),%rcx; mov tr_ctx_kind(%rip),%rax; mov %rax,(%rcx)
    lea param_auxs(%rip),%rcx; mov tr_ctx_aux(%rip),%rax; mov %rax,(%rcx)
    lea param_name_ptrs(%rip),%rcx; mov -112(%rbp),%rax; mov %rax,(%rcx)
    lea param_name_lens(%rip),%rcx; mov -120(%rbp),%rax; mov %rax,(%rcx)
    lea param_lt_ids(%rip),%rcx; movq $0,(%rcx)
    inc %rbx; mov $44,%rdi; call acceptc; jmp tpm_param_loop
tpm_param_normal:
    mov $9,%rdi; call acceptkw
    call peekident; test %rdx,%rdx; jz die_trait
    lea param_name_ptrs(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea param_name_lens(%rip),%rcx; mov %rdx,(%rcx,%rbx,8)
    add %rdx,pos(%rip)
    mov $58,%rdi; call expectc
    push %rbx; call parse_type; pop %rbx
    cmp $3,%rax; je die_type
    cmp $6,%rax; jne tpm_param_chk
    push %rax; push %rbx; mov $6,%rdi; mov parsed_aux(%rip),%rsi
    call lang_cat; pop %rbx; cmp $2,%rax; je tpm_param_slice
    cmp $3,%rax; je tpm_param_slice; pop %rax; jmp tpm_param_cl5
tpm_param_slice:
    pop %rax; jmp tpm_param_store
tpm_param_chk:
    cmp $6,%rax; jb tpm_param_self; cmp $10,%rax; ja tpm_param_self
tpm_param_cl5: # HB8/CL5 named limit at the parameter name
    lea param_name_ptrs(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    mov %rax,pos(%rip); jmp die_cl5
tpm_param_self:
    cmp $18,%rax; jne tpm_param_store
    cmpq $6,tr_ctx_kind(%rip); je die_type
    cmpq $7,tr_ctx_kind(%rip); je die_type
    mov tr_ctx_kind(%rip),%rax
    mov tr_ctx_aux(%rip),%rcx; mov %rcx,parsed_aux(%rip)
tpm_param_store:
    lea param_types(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea param_auxs(%rip),%rcx; mov parsed_aux(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    lea param_lt_ids(%rip),%rcx; movq $0,(%rcx,%rbx,8)
    inc %rbx; mov $44,%rdi; call acceptc; jmp tpm_param_loop
tpm_params_done:
    mov %rbx,param_count(%rip)
    movq $1,fn_ret_type(%rip); movq $0,fn_ret_aux(%rip)
    movq $-1,ret_ref_param(%rip)
    call peekc; cmp $45,%rax; jne tpm_ret_done
    incq pos(%rip); mov $62,%rdi; call expectc
    call parse_type
    cmp $3,%rax; je die_type
    mov %rax,fn_ret_type(%rip)
    mov parsed_aux(%rip),%rax; mov %rax,fn_ret_aux(%rip)
    cmpq $18,fn_ret_type(%rip); jne tpm_ret_size
    cmpq $6,tr_ctx_kind(%rip); je die_type
    cmpq $7,tr_ctx_kind(%rip); je die_type
    mov tr_ctx_kind(%rip),%rax; mov %rax,fn_ret_type(%rip)
    mov tr_ctx_aux(%rip),%rax; mov %rax,fn_ret_aux(%rip)
tpm_ret_size:
    # tagged size>2 template return (CL3): instance parse_fn
    # computes the sret size from the concrete return type.
tpm_ret_done:
    call resolve_ret_ref
    call peekc; cmp $123,%rax; jne die_trait
    mov -88(%rbp),%rax; mov %rax,fn_unsafe(%rip)
    mov -80(%rbp),%rax; mov %rax,fn_inline_mark(%rip)
    call scan_inline_body
    mov inline_body_ptr(%rip),%rax; add inline_body_len(%rip),%rax
    mov %rax,pos(%rip)
    movq $0,fn_sret_size(%rip); movq $0,fn_is_decl(%rip)
    mov -96(%rbp),%rax; mov %rax,gen_nparams(%rip)
    xor %rcx,%rcx
tpm_gen_names: cmp $2,%rcx; jae tpm_gen_names_done
    lea gp_ptrs(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea gen_name_ptrs(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea gp_lens(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea gen_name_lens(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    inc %rcx; jmp tpm_gen_names
tpm_gen_names_done:
    mov -40(%rbp),%rdi; mov -48(%rbp),%rsi; call tr_mangle
    mov %rax,-112(%rbp); mov %rdx,-120(%rbp)
    mov fncount(%rip),%rax; mov %rax,-72(%rbp)
    mov -112(%rbp),%rax; mov -120(%rbp),%rdx; call register_fn
    mov fncount(%rip),%rax; cmp -72(%rbp),%rax; je tpm_die
    # bounds: impl then meth
    lea impl_gen_bounds(%rip),%rax; mov %rax,bound_src_bounds(%rip)
    lea impl_bound_assoc_np(%rip),%rax; mov %rax,bound_src_anp(%rip)
    lea impl_bound_assoc_nl(%rip),%rax; mov %rax,bound_src_anl(%rip)
    lea impl_bound_assoc_ek(%rip),%rax; mov %rax,bound_src_aek(%rip)
    lea impl_bound_assoc_ea(%rip),%rax; mov %rax,bound_src_aea(%rip)
    mov -72(%rbp),%rdi; xor %rsi,%rsi; mov impl_gen_n(%rip),%rdx
    call copy_bounds_to_fn
    lea meth_gen_bounds(%rip),%rax; mov %rax,bound_src_bounds(%rip)
    lea meth_bound_assoc_np(%rip),%rax; mov %rax,bound_src_anp(%rip)
    lea meth_bound_assoc_nl(%rip),%rax; mov %rax,bound_src_anl(%rip)
    lea meth_bound_assoc_ek(%rip),%rax; mov %rax,bound_src_aek(%rip)
    lea meth_bound_assoc_ea(%rip),%rax; mov %rax,bound_src_aea(%rip)
    mov -72(%rbp),%rdi; mov impl_gen_n(%rip),%rsi; mov meth_gen_n(%rip),%rdx
    call copy_bounds_to_fn
    lea fn_srcbase(%rip),%rax; mov -72(%rbp),%rcx
    mov srcbase(%rip),%rdx; mov %rdx,(%rax,%rcx,8)
    lea fn_endp(%rip),%rax; mov endp(%rip),%rdx; mov %rdx,(%rax,%rcx,8)
    lea fn_origin(%rip),%rax; mov arena_origin(%rip),%rdx
    mov %rdx,(%rax,%rcx,8)
    lea fn_ctx_kind(%rip),%rax; mov -16(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea fn_ctx_aux(%rip),%rax; mov -24(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    lea fn_ctx_trait(%rip),%rax; mov -8(%rbp),%rdx; mov %rdx,(%rax,%rcx,8)
    cmpq $0,-8(%rbp); jl tpm_template_reg
    mov -8(%rbp),%rdi; mov -40(%rbp),%rsi; mov -48(%rbp),%rdx
    mov -72(%rbp),%rcx; call tr_check_sig_template
tpm_template_reg:
    mov -40(%rbp),%rdi; mov -48(%rbp),%rsi; mov -72(%rbp),%rdx
    call tr_register_method
    mov impl_gen_n(%rip),%rcx; mov %rcx,56(%rax)
    mov meth_gen_n(%rip),%rcx; mov %rcx,64(%rax)
    mov -144(%rbp),%rcx; mov %rcx,72(%rax)
    mov -32(%rbp),%rcx; mov %rcx,80(%rax)
    movq $0,tr_ctx_kind(%rip); movq $0,gp_n(%rip)
    movq $0,gen_nparams(%rip); movq $0,fn_inline_mark(%rip)
    pop %r12; pop %rbx; leave; ret
tpm_die: cmpq $0,-8(%rbp); jl die_trait; cmpq $3,-8(%rbp); jb die_drop
    jmp die_trait
tr_gen_default: # rdi tidx rsi tk rdx taux rcx mi
    push %rbp; mov %rsp,%rbp; sub $96,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp); mov %rcx,-32(%rbp)
    lea tr_traits(%rip),%rax; shl $11,%rdi; add %rdi,%rax
    lea 24(%rax),%rax; shl $8,%rcx; add %rcx,%rax; mov %rax,-40(%rbp)
    mov tr_arena_next(%rip),%rax; test %rax,%rax; jnz 1f
    lea tr_arena(%rip),%rax; mov %rax,tr_arena_next(%rip)
1:  mov %rax,-48(%rbp)
    lea s_tr_fn(%rip),%rdi; call tr_arena_puts
    mov -40(%rbp),%rax; mov (%rax),%rdi; mov 8(%rax),%rsi; call tr_arena_put
    mov -40(%rbp),%rax; mov 152(%rax),%rdi
    mov 160(%rax),%rsi; sub %rdi,%rsi; call tr_arena_put
    mov -40(%rbp),%rax; mov 168(%rax),%rdi
    mov 176(%rax),%rsi; sub %rdi,%rsi; call tr_arena_put
    mov pos(%rip),%rax; mov %rax,-56(%rbp)
    mov endp(%rip),%rax; mov %rax,-64(%rbp)
    mov srcbase(%rip),%rax; mov %rax,-72(%rbp)
    mov -40(%rbp),%rax; mov 168(%rax),%rdi; call origin_at; inc %rax; mov %rax,arena_origin(%rip)
    mov -48(%rbp),%rax; mov %rax,pos(%rip); mov %rax,srcbase(%rip)
    mov tr_arena_next(%rip),%rax; mov %rax,endp(%rip)
    mov -40(%rbp),%rax; cmpq $0,184(%rax); jne tgd_template
    cmpq $0,impl_gen_n(%rip); jne tgd_template
    mov -16(%rbp),%rax; mov %rax,tr_ctx_kind(%rip)
    mov -24(%rbp),%rax; mov %rax,tr_ctx_aux(%rip)
    mov -8(%rbp),%rax; mov %rax,tr_ctx_trait(%rip)
    movq $0,tr_ctx_recv(%rip)
    mov fncount(%rip),%rax; mov %rax,-80(%rbp)
    call parse_fn
    movq $0,arena_origin(%rip)
    mov -56(%rbp),%rax; mov %rax,pos(%rip)
    mov -64(%rbp),%rax; mov %rax,endp(%rip)
    mov -72(%rbp),%rax; mov %rax,srcbase(%rip)
    mov fncount(%rip),%rax; cmp -80(%rbp),%rax; je die_trait
    mov -8(%rbp),%rdi; mov -40(%rbp),%rax; mov (%rax),%rsi
    mov 8(%rax),%rdx; mov -80(%rbp),%rcx; call tr_check_sig
    mov -40(%rbp),%rax; mov (%rax),%rdi; mov 8(%rax),%rsi
    mov -80(%rbp),%rdx; call tr_register_method
    movq $0,56(%rax); movq $0,64(%rax)
    movq $0,tr_ctx_kind(%rip)
    leave; ret
tgd_template:
    # synthesized text is "fn name<sig><body>"; skip "fn " prefix by
    # parsing as one method: pos at arena start, one_method expects fn kw
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    call tr_parse_one_method
    movq $0,arena_origin(%rip)
    mov -56(%rbp),%rax; mov %rax,pos(%rip)
    mov -64(%rbp),%rax; mov %rax,endp(%rip)
    mov -72(%rbp),%rax; mov %rax,srcbase(%rip)
    leave; ret
parse_impl: # pos at impl kw
    push %rbp; mov %rsp,%rbp; sub $160,%rsp; push %rbx; push %r12
    mov pos(%rip),%rax; mov %rax,-96(%rbp)
    movq $0,impl_gen_n(%rip); movq $0,gp_n(%rip)
    mov $41,%rdi; call acceptkw; test %rax,%rax; jz die
    call peekc; cmp $60,%rax; jne pi_no_gen
    xor %rdi,%rdi; call parse_gen_params
    call copy_tmp_to_impl
pi_no_gen:
    call peekident; test %rdx,%rdx; jz die_trait
    mov %rax,-8(%rbp); mov %rdx,-16(%rbp); add %rdx,pos(%rip)
    movq $-1,-24(%rbp)
    mov $42,%rdi; call acceptkw; test %rax,%rax; jz 2f
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call tr_find_trait
    cmp $0,%rax; jl die_trait; mov %rax,-24(%rbp)
    call peekident; test %rdx,%rdx; jz die_trait
    mov %rax,-32(%rbp); mov %rdx,-40(%rbp); add %rdx,pos(%rip)
    cmpq $3,-24(%rbp); jb pi_drop_type
    mov -32(%rbp),%rdi; mov -40(%rbp),%rsi; call tr_parse_impl_type
    mov %rax,-48(%rbp); mov tr_aux_out(%rip),%rax; mov %rax,-56(%rbp)
    mov -24(%rbp),%rdi; mov -48(%rbp),%rsi; mov -56(%rbp),%rdx
    call tr_impl_overlap; test %rax,%rax; jnz die_trait
    jmp pi_register
pi_drop_type: # impl Drop for T: struct / instantiation / template name
    cmpq $0,impl_gen_n(%rip); jne die_drop
    mov -32(%rbp),%rax; mov -40(%rbp),%rdx; call kwid
    test %rax,%rax; jnz die_drop
    mov -32(%rbp),%rax; mov -40(%rbp),%rdx; call find_struct
    cmp $0,%rax; jl die_drop; mov %rax,-88(%rbp)
    call struct_entry; cmpq $1,296(%rax); jne pi_drop_concrete
    call peekc; cmp $60,%rax; je pi_drop_inst
    movq $6,-48(%rbp); mov -88(%rbp),%rax; mov %rax,-56(%rbp)
    jmp pi_drop_overlap
pi_drop_inst:
    xor %rdi,%rdi; mov -88(%rbp),%rsi; call parse_decl_type
    movq $6,-48(%rbp); mov parsed_aux(%rip),%rax; mov %rax,-56(%rbp)
    jmp pi_drop_overlap
pi_drop_concrete:
    call peekc; cmp $60,%rax; je die_drop
    xor %rdi,%rdi; mov -88(%rbp),%rsi; call parse_decl_type
    movq $6,-48(%rbp); mov parsed_aux(%rip),%rax; mov %rax,-56(%rbp)
pi_drop_overlap: # duplicate exact or template-overlapping, any spelling
    xor %rbx,%rbx
pi_ov_loop: cmp tr_impl_count(%rip),%rbx; jae pi_register
    lea tr_impls(%rip),%rax; mov %rbx,%rcx; shl $7,%rcx; add %rcx,%rax
    cmpq $3,(%rax); jae pi_ov_next
    cmpq $6,8(%rax); jne pi_ov_next
    mov 16(%rax),%rax; mov %rax,-64(%rbp)
    cmp -56(%rbp),%rax; je die_drop
    mov -64(%rbp),%rax; call struct_entry; cmpq $1,296(%rax); jne pi_ov_newtmpl
    mov -56(%rbp),%rax; call struct_entry; cmpq $2,296(%rax); jne pi_ov_next
    mov 288(%rax),%rax; cmp -64(%rbp),%rax; je die_drop; jmp pi_ov_next
pi_ov_newtmpl:
    mov -56(%rbp),%rax; call struct_entry; cmpq $1,296(%rax); jne pi_ov_next
    mov -64(%rbp),%rax; call struct_entry; cmpq $2,296(%rax); jne pi_ov_next
    mov 288(%rax),%rax; cmp -56(%rbp),%rax; je die_drop
pi_ov_next: inc %rbx; jmp pi_ov_loop
pi_register:
    mov tr_impl_count(%rip),%rcx; cmp $512,%rcx; jae die_implcap
    incq tr_impl_count(%rip)
    lea tr_impls(%rip),%rax; shl $7,%rcx; add %rcx,%rax
    mov -24(%rbp),%rcx; mov %rcx,(%rax)
    mov -48(%rbp),%rcx; mov %rcx,8(%rax)
    mov -56(%rbp),%rcx; mov %rcx,16(%rax)
    mov -96(%rbp),%rcx; mov %rcx,24(%rax)
    jmp 3f
2:  mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; call tr_parse_impl_type
    mov %rax,-48(%rbp); mov tr_aux_out(%rip),%rax; mov %rax,-56(%rbp)
3:  mov $123,%rdi; call expectc
    mov -48(%rbp),%rax; mov %rax,tr_ctx_kind(%rip)
    mov -56(%rbp),%rax; mov %rax,tr_ctx_aux(%rip)
    mov -24(%rbp),%rax; mov %rax,tr_ctx_trait(%rip)
    xor %rcx,%rcx
pi_gp: cmp impl_gen_n(%rip),%rcx; jae pi_gp_done
    lea impl_gen_ptrs(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea gp_ptrs(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea impl_gen_lens(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea gp_lens(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    inc %rcx; jmp pi_gp
pi_gp_done:
    mov impl_gen_n(%rip),%rax; mov %rax,gp_n(%rip)
    movq $0,gp_concrete(%rip)
    mov -24(%rbp),%rdi; mov -48(%rbp),%rsi; mov -56(%rbp),%rdx
    call tr_prescan_impl_assoc
    movq $0,tr_ctx_kind(%rip)
    cmpq $3,-24(%rbp); jb pi_items
    xor %r12,%r12
pi_assoc_missing:
    lea tr_assoc_n(%rip),%rax; mov -24(%rbp),%rcx
    cmp (%rax,%rcx,8),%r12; jae pi_items
    lea tr_assoc_ptrs(%rip),%rax; mov -24(%rbp),%rcx; shl $2,%rcx
    add %r12,%rcx; mov (%rax,%rcx,8),%rcx
    lea tr_assoc_lens(%rip),%rax; mov -24(%rbp),%rdx; shl $2,%rdx
    add %r12,%rdx; mov (%rax,%rdx,8),%r8
    mov -24(%rbp),%rdi; mov -48(%rbp),%rsi; mov -56(%rbp),%rdx
    push %r12; call tr_assoc_binding_exists; pop %r12
    test %rax,%rax; jz die_trait
    inc %r12; jmp pi_assoc_missing
pi_items:
    # SY2 two-pass (non-generic impl): pass 0 pre-registers every
    # method signature, pass 1 parses bodies. Assoc bindings were
    # prescanned above. Generic impls: single template pass.
    mov pos(%rip),%rax; mov %rax,-128(%rbp)
    movq $0,-136(%rbp)
    cmpq $0,impl_gen_n(%rip); je pi_pass_loop
    movq $1,-136(%rbp)
pi_pass_loop:
    mov -128(%rbp),%rax; mov %rax,pos(%rip)
31: mov $125,%rdi; call acceptc; test %rax,%rax; jnz pi_items_done
    call skip; mov pos(%rip),%rax; mov %rax,-144(%rbp)
    mov $78,%rdi; call acceptkw; test %rax,%rax; jz pi_method
    cmpq $0,-136(%rbp); jne pi_assoc_go
    mov -144(%rbp),%rax; mov %rax,pos(%rip)
    call tr_skip_assoc_text; jmp 31b
pi_assoc_go:
    call peekident; test %rdx,%rdx; jz die_trait; add %rdx,pos(%rip)
    call gat_parse_decl_param; mov %rax,-120(%rbp)
    mov $61,%rdi; call expectc
    mov -48(%rbp),%rax; mov %rax,tr_ctx_kind(%rip)
    mov -56(%rbp),%rax; mov %rax,tr_ctx_aux(%rip)
    mov -24(%rbp),%rax; mov %rax,tr_ctx_trait(%rip)
    xor %rcx,%rcx
pi_gp2: cmp impl_gen_n(%rip),%rcx; jae pi_gp2_done
    lea impl_gen_ptrs(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea gp_ptrs(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea impl_gen_lens(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea gp_lens(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    inc %rcx; jmp pi_gp2
pi_gp2_done:
    mov impl_gen_n(%rip),%rax; mov %rax,gp_n(%rip)
    cmpq $2,-120(%rbp); jne pi_nogat
    mov impl_gen_n(%rip),%rcx
    lea gp_ptrs(%rip),%rax; mov gat_name_ptr(%rip),%rdx; mov %rdx,(%rax,%rcx,8)
    lea gp_lens(%rip),%rax; mov gat_name_len(%rip),%rdx; mov %rdx,(%rax,%rcx,8)
    incq gp_n(%rip)
pi_nogat:
    movq $0,gp_concrete(%rip)
    call parse_type
    mov $59,%rdi; call expectc
    movq $0,tr_ctx_kind(%rip); jmp 31b
pi_method:
    movq $1,tr_method_mode(%rip)
    cmpq $0,-136(%rbp); je pi_method_go
    movq $0,tr_method_mode(%rip)
pi_method_go:
    mov -144(%rbp),%rax; mov %rax,pos(%rip)
    mov -24(%rbp),%rdi; mov -48(%rbp),%rsi; mov -56(%rbp),%rdx
    call tr_parse_one_method
    movq $0,tr_method_mode(%rip); jmp 31b
pi_items_done:
    cmpq $0,-136(%rbp); jne 4f
    movq $1,-136(%rbp); jmp pi_pass_loop
4:  cmpq $0,-24(%rbp); jl 99f
    lea tr_traits(%rip),%rax; mov -24(%rbp),%rcx; shl $11,%rcx; add %rcx,%rax
    mov %rax,-64(%rbp); movq $0,-104(%rbp)
pi_pass: xor %r12,%r12
41: mov -64(%rbp),%rax; cmp 16(%rax),%r12; jae pi_pass_done
    lea 24(%rax),%rax; mov %r12,%rcx; shl $8,%rcx; add %rcx,%rax
    mov %rax,-72(%rbp); movq $0,-80(%rbp); xor %rbx,%rbx
42: cmp tr_method_count(%rip),%rbx; jae 43f
    lea tr_methods(%rip),%rax; mov %rbx,%rcx; shl $7,%rcx; add %rcx,%rax
    mov %rax,-112(%rbp)
    mov -24(%rbp),%rcx; cmp %rcx,32(%rax); jne 421f
    mov (%rax),%rdi; mov 8(%rax),%rsi; mov -48(%rbp),%rdx; mov -56(%rbp),%rcx
    push %rbx; call tr_type_overlap; pop %rbx; test %rax,%rax; jz 421f
    mov -112(%rbp),%rax
    mov 16(%rax),%rdi; mov 24(%rax),%rsi
    mov -72(%rbp),%rax; mov (%rax),%rdx; mov 8(%rax),%rcx
    push %rbx; call tr_name_eq; pop %rbx; test %rax,%rax; jz 421f
    movq $1,-80(%rbp)
421: inc %rbx; jmp 42b
43: cmpq $0,-80(%rbp); jne 44f
    mov -72(%rbp),%rax; cmpq $0,144(%rax); jne 431f
    cmpq $3,-24(%rbp); jb die_drop; jmp die_trait
431: # default: template defaults in pass0, concrete in pass1
    mov -72(%rbp),%rax; cmpq $0,184(%rax); jne pi_def_tmpl
    cmpq $0,impl_gen_n(%rip); jne pi_def_tmpl
    cmpq $0,-104(%rbp); je 44f; jmp pi_def_gen
pi_def_tmpl:
    cmpq $0,-104(%rbp); jne 44f
pi_def_gen:
    mov -24(%rbp),%rdi; mov -48(%rbp),%rsi; mov -56(%rbp),%rdx
    mov %r12,%rcx; call tr_gen_default
44: inc %r12; jmp 41b
pi_pass_done:
    incq -104(%rbp); cmpq $2,-104(%rbp); jb pi_pass
99: movq $0,impl_gen_n(%rip); movq $0,gp_n(%rip)
    movq $0,tr_ctx_kind(%rip)
    pop %r12; pop %rbx; leave; ret
tr_check_bounds: # tr_bound_entry = fn entry; subst_* concrete
    push %rbp; mov %rsp,%rbp; sub $80,%rsp; push %rbx; push %r12
    mov tr_bound_entry(%rip),%rax; lea fns(%rip),%rcx; sub %rcx,%rax
    xor %rdx,%rdx; mov $384,%rcx; div %rcx; mov %rax,-8(%rbp)
    xor %rbx,%rbx
tcb_param: cmp $2,%rbx; jae tcb_done
    xor %r12,%r12
tcb_slot: cmp $2,%r12; jae tcb_param_next
    mov -8(%rbp),%rax; shl $5,%rax; lea gen_bounds(%rip),%rcx; add %rcx,%rax
    mov %rbx,%rcx; shl $4,%rcx; add %rcx,%rax
    mov (%rax,%r12,8),%rax; mov %rax,-16(%rbp)
    cmp $-3,%rax; je tcb_auto; cmp $-4,%rax; je tcb_auto
    cmp $-5,%rax; je tcb_auto
    cmp $0,%rax; jl tcb_slot_next
    jmp tcb_trait
tcb_auto:
    lea subst_kind(%rip),%rax; mov (%rax,%rbx,8),%rdi
    lea subst_aux(%rip),%rax; mov (%rax,%rbx,8),%rsi
    mov -16(%rbp),%rdx; neg %rdx; sub $2,%rdx
    xor %rcx,%rcx
    push %rbx; push %r12; call lang_type_auto; pop %r12; pop %rbx
    test %rax,%rax; jz die_sendsync
    jmp tcb_slot_next
tcb_trait:
    lea subst_kind(%rip),%rax; mov (%rax,%rbx,8),%rax; mov %rax,-24(%rbp)
    lea subst_aux(%rip),%rax; mov (%rax,%rbx,8),%rax; mov %rax,-32(%rbp)
    cmpq $0,-24(%rbp); je die_trait
    mov -24(%rbp),%rdi; call tr_deref_kind
    test %rax,%rax; jz tcb_query
    mov %rax,-24(%rbp)
    cmp $6,%rax; je tcb_query; cmp $7,%rax; je tcb_query
    movq $0,-32(%rbp)
tcb_query:
    mov -24(%rbp),%rdi; call tr_base_cat; mov %rax,-24(%rbp)
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; mov -32(%rbp),%rdx
    push %rbx; push %r12; call tr_impl_exists; pop %r12; pop %rbx
    test %rax,%rax; jz die_trait
    mov -8(%rbp),%rax; shl $2,%rax; mov %rbx,%rcx; shl $1,%rcx
    add %rcx,%rax; add %r12,%rax; mov %rax,-40(%rbp)
    lea fn_bound_assoc_np(%rip),%rcx; mov (%rcx,%rax,8),%rax
    test %rax,%rax; jz tcb_slot_next
    mov %rax,-48(%rbp)
    lea fn_bound_assoc_nl(%rip),%rcx; mov -40(%rbp),%rax
    mov (%rcx,%rax,8),%rax; mov %rax,-56(%rbp)
    lea fn_bound_assoc_ek(%rip),%rcx; mov -40(%rbp),%rax
    mov (%rcx,%rax,8),%rax; mov %rax,assoc_exp_kind(%rip)
    lea fn_bound_assoc_ea(%rip),%rcx; mov -40(%rbp),%rax
    mov (%rcx,%rax,8),%rax; mov %rax,assoc_exp_aux(%rip)
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; mov -32(%rbp),%rdx
    mov -48(%rbp),%rcx; mov -56(%rbp),%r8
    push %rbx; push %r12; call tr_check_assoc_bound; pop %r12; pop %rbx
tcb_slot_next: inc %r12; jmp tcb_slot
tcb_param_next: inc %rbx; jmp tcb_param
tcb_done: pop %r12; pop %rbx; leave; ret
tr_call_common: # tr_call_fidx/first/words0 globals; pos at '('
    push %rbp; mov %rsp,%rbp; sub $384,%rsp; push %rbx
    lea fns(%rip),%rax; mov tr_call_fidx(%rip),%rcx; imul $384,%rcx
    add %rcx,%rax; mov %rax,-8(%rbp)
    cmpq $0,272(%rax); je 1f; cmpq $0,unsafe_depth(%rip); je die_unsafe
1:  mov -8(%rbp),%rax; mov 320(%rax),%rax; mov %rax,-40(%rbp); movq $0,-48(%rbp)
    test %rax,%rax; jz 11f; mov %rax,%rdi; call alloc_temp; mov %rax,-48(%rbp)
11: mov $40,%rdi; call expectc
    mov callborrow_count(%rip),%rax; mov %rax,-16(%rbp)
    mov borrow_mode(%rip),%rax; mov %rax,-24(%rbp); movq $1,borrow_mode(%rip)
    mov pin_count(%rip),%rax; mov %rax,-56(%rbp)
    xor %rcx,%rcx
111: cmp $12,%rcx; jae 112f
    lea -176(%rbp),%rax; movq $-1,(%rax,%rcx,8)
    lea -272(%rbp),%rax; movq $-1,(%rax,%rcx,8)
    inc %rcx; jmp 111b
112:
    mov tr_call_first(%rip),%rbx; mov tr_call_words0(%rip),%rax; mov %rax,-32(%rbp)
2:  mov $41,%rdi; call acceptc; test %rax,%rax; jnz 3f
    mov -8(%rbp),%rax; cmp 24(%rax),%rbx; jae die_type
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call ffi_ptype
    mov %rax,hint_kind(%rip); mov %rax,-288(%rbp)
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call ffi_paux; mov %rax,hint_aux(%rip)
    movq $-1,expr_target(%rip); call clear_expr_targ
    push %rbx; mov $44,%rdi; call bare_var_ahead; pop %rbx
    cmp $0,%rax; jge tr_bare
    push %rbx; mov $41,%rdi; call bare_var_ahead; pop %rbx
    cmp $0,%rax; jge tr_bare
    push %rbx; call paren_bare_ahead; pop %rbx
tr_bare:
    lea -176(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    push %rbx; call parse_expr; pop %rbx
    lea arg_targets(%rip),%rcx; mov expr_target(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    lea -272(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -176(%rbp),%rcx; mov (%rcx,%rbx,8),%rdi; call pin_push
    mov -288(%rbp),%rdi
    mov -8(%rbp),%rax; push %rbx; mov %rbx,%rsi; mov -8(%rbp),%rdi
    call ffi_paux; mov %rax,%rsi; mov -288(%rbp),%rdi
    call check_expr_typed; pop %rbx
    lea s_push(%rip),%rsi; call emits; incq -32(%rbp)
    cmpq $8,-288(%rbp); je 211f
    cmpq $21,-288(%rbp); je 211f; cmpq $22,-288(%rbp); je 211f
    cmpq $23,-288(%rbp); je 211f; cmpq $24,-288(%rbp); je 211f
    cmpq $25,-288(%rbp); jne 21f
211: lea s_push_rdx(%rip),%rsi; call emits; incq -32(%rbp)
21: inc %rbx
    mov $44,%rdi; call acceptc; jmp 2b
3:  mov -56(%rbp),%rax; mov %rax,pin_count(%rip)
    mov -8(%rbp),%rax; cmp 24(%rax),%rbx; jne die_type
    mov -32(%rbp),%rdi; mov $1,%rsi; call emit_call_setup
    mov %rax,-280(%rbp)
32: cmpq $0,-40(%rbp); je 321f
    lea s_lea_minus(%rip),%rsi; call emits
    mov -48(%rbp),%rax; add -40(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_rbp_r10(%rip),%rsi; call emits
321: cmpq $0,-280(%rbp); jne 322f; call emit_xmm_spill
322: lea s_call(%rip),%rsi; call emits
    mov -8(%rbp),%rax; mov 8(%rax),%rdx; mov (%rax),%rax; call emitfnlabel
    lea s_nl(%rip),%rsi; call emits
    cmpq $0,-280(%rbp); jne 323f; call emit_xmm_restore; jmp 324f
323: mov -280(%rbp),%rdi; mov $1,%rsi; call emit_call_teardown
324:
    mov -16(%rbp),%rcx
4:  cmp callborrow_count(%rip),%rcx; jae 5f
    lea callborrows(%rip),%rax; mov (%rax,%rcx,8),%rax; push %rcx; call varentry
    pop %rcx; lea callborrow_mut(%rip),%rdx; cmpq $0,(%rdx,%rcx,8); je 41f
    cmpq $0,56(%rax); jle 98f; decq 56(%rax)
98:
    push %rcx; lea callborrows(%rip),%rax; mov (%rax,%rcx,8),%rax
    push %rax; call rng_mark; pop %rax; call rng_kill_var
    lea elem_flags(%rip),%rcx; movq $0,(%rcx,%rax,8); pop %rcx; jmp 42f
41: decq 48(%rax)
42: inc %rcx; jmp 4b
5:  call chk_invalidate
    mov -16(%rbp),%rax; mov %rax,callborrow_count(%rip)
    mov -24(%rbp),%rax; mov %rax,borrow_mode(%rip)
    mov -8(%rbp),%rax; mov 80(%rax),%rcx; mov %rcx,expr_aux(%rip)
    movq $0,expr_origin(%rip); movq $0,expr_pending(%rip); movq $-1,expr_target(%rip)
    call clear_expr_targ
    mov -8(%rbp),%rax; mov 328(%rax),%rax; cmp $0,%rax; jl 51f
    mov %rax,-64(%rbp)
    mov -8(%rbp),%rax; mov 16(%rax),%rax; call is_mut_ref_type
    test %rax,%rax; jz tr_ret_pending
    lea -176(%rbp),%rcx; mov -64(%rbp),%rax; mov (%rcx,%rax,8),%rax
    cmp $0,%rax; jl tr_ret_pending
    mov %rax,-72(%rbp)
    call varentry; mov 24(%rax),%rax; call is_mut_ref_type
    test %rax,%rax; jz tr_ret_pending
    mov -72(%rbp),%rdi; call copy_var_targets_expr
    mov -72(%rbp),%rcx; lea moved_flags(%rip),%rax; movq $1,(%rax,%rcx,8)
    mov -72(%rbp),%rdi; call clear_var_targets
    movq $2,expr_origin(%rip); movq $0,expr_pending(%rip)
    jmp 51f
tr_ret_pending:
    lea -272(%rbp),%rcx; mov -64(%rbp),%rax; mov (%rcx,%rax,8),%rdi
    call set_expr_targ_single
    movq $2,expr_origin(%rip); movq $1,expr_pending(%rip)
51: call clear_const
    mov -8(%rbp),%rax; mov 16(%rax),%rax; mov %rax,expr_type(%rip)
    pop %rbx; leave; ret
tr_preserve_regs:
    cmpq $4,regcount(%rip); jbe 9f
    lea s_push_r10(%rip),%rsi; call emits
    cmpq $5,regcount(%rip); jbe 1f
    lea s_push_r11(%rip),%rsi; call emits; ret
1:  lea s_sub8_rsp(%rip),%rsi; call emits
9:  ret
tr_restore_regs:
    cmpq $4,regcount(%rip); jbe 9f
    cmpq $5,regcount(%rip); jbe 1f
    lea s_pop_r11(%rip),%rsi; call emits; jmp 2f
1:  lea s_add8_rsp(%rip),%rsi; call emits
2:  lea s_pop_r10(%rip),%rsi; call emits
9:  ret
tr_push_receiver: # tr_recv_idx/tr_recv_kind globals; pushes receiver word
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    mov tr_recv_idx(%rip),%rax; call varentry; mov %rax,-8(%rbp)
    movq $0,-16(%rbp)
    cmpq $6,24(%rax); jne 2f
    cmpq $3,tr_recv_kind(%rip); je die_trait
    cmpq $2,tr_recv_kind(%rip); jne 11f
    cmpq $0,32(%rax); je die_mut
    movq $2,bc_action(%rip)
    mov tr_recv_idx(%rip),%rax; call nll_release
    movq $0,bc_action(%rip)
    mov -8(%rbp),%rax; cmpq $0,48(%rax); jne die_borrow
    cmpq $0,56(%rax); jne die_borrow; movq $1,56(%rax); movq $2,-16(%rbp)
    jmp 12f
11: movq $1,bc_action(%rip)
    mov tr_recv_idx(%rip),%rax; call nll_release
    movq $0,bc_action(%rip)
    mov -8(%rbp),%rax; cmpq $0,56(%rax); jne die_borrow
    incq 48(%rax); movq $1,-16(%rbp)
12: movq $1,force_frame(%rip)
    mov $6,%rax; mov -8(%rbp),%rcx; mov 40(%rcx),%rdi; call type_size
    mov -8(%rbp),%rcx; add 16(%rcx),%rax; dec %rax; call emit_lea_slot
    lea s_push(%rip),%rsi; call emits; jmp 9f
2:  cmpq $11,24(%rax); jne 3f
    cmpq $1,tr_recv_kind(%rip); jne die_borrow
    mov 16(%rax),%rax; call emit_var_load
    lea s_push(%rip),%rsi; call emits; jmp 9f
3:  cmpq $12,24(%rax); jne 4f
    cmpq $3,tr_recv_kind(%rip); je die_trait
    mov 16(%rax),%rax; call emit_var_load
    lea s_push(%rip),%rsi; call emits; jmp 9f
4:  cmpq $1,24(%rax); je 41f; cmpq $2,24(%rax); je 41f
    cmpq $28,24(%rax); jne 5f
41:
    cmpq $3,tr_recv_kind(%rip); jne 411f
    mov 16(%rax),%rax; call emit_var_load
    lea s_push(%rip),%rsi; call emits; jmp 9f
411: cmpq $2,tr_recv_kind(%rip); jne 42f
    cmpq $0,32(%rax); je die_mut
    movq $2,bc_action(%rip)
    mov tr_recv_idx(%rip),%rax; call nll_release
    movq $0,bc_action(%rip)
    mov -8(%rbp),%rax; cmpq $0,48(%rax); jne die_borrow
    cmpq $0,56(%rax); jne die_borrow; movq $1,56(%rax); movq $2,-16(%rbp)
    jmp 43f
42: movq $1,bc_action(%rip)
    mov tr_recv_idx(%rip),%rax; call nll_release
    movq $0,bc_action(%rip)
    mov -8(%rbp),%rax; cmpq $0,56(%rax); jne die_borrow
    incq 48(%rax); movq $1,-16(%rbp)
43: movq $1,force_frame(%rip)
    mov -8(%rbp),%rax; mov 16(%rax),%rax
    cmp $5000,%rax; jb 433f; cmp $5007,%rax; ja 433f
    mov nextslot(%rip),%rcx; cmp $7,%rcx; jae 434f; mov $7,%rcx
434: mov -8(%rbp),%rdx; mov %rcx,16(%rdx)
    lea 1(%rcx),%rdx; mov %rdx,nextslot(%rip)
    cmp maxslot(%rip),%rcx; jbe 435f; mov %rcx,maxslot(%rip)
435: push %rcx; push %rax; lea s_movq(%rip),%rsi; call emits
    pop %rax; sub $4992,%rax; call emit_xmm_reg
    lea s_comma_minus(%rip),%rsi; call emits
    pop %rax; inc %rax; imul $8,%rax; call emitnum; lea s_rbp_nl(%rip),%rsi; call emits
    mov -8(%rbp),%rax; mov 16(%rax),%rax; jmp 44f
433: cmp $6,%rax; ja 44f
    mov %rax,%rcx; mov borrowed_bitmap(%rip),%rdx
    bts %rcx,%rdx; mov %rdx,borrowed_bitmap(%rip)
    mov nextslot(%rip),%rcx; cmp $7,%rcx; jae 431f; mov $7,%rcx
431: mov -8(%rbp),%rdx; mov %rcx,16(%rdx)
    lea 1(%rcx),%rdx; mov %rdx,nextslot(%rip)
    cmp maxslot(%rip),%rcx; jbe 432f; mov %rcx,maxslot(%rip)
432: push %rcx; push %rax; lea s_mov(%rip),%rsi; call emits
    pop %rax; call emit_var_operand
    lea s_comma_minus(%rip),%rsi; call emits
    pop %rax; inc %rax; imul $8,%rax; call emitnum; lea s_rbp_nl(%rip),%rsi; call emits
    mov -8(%rbp),%rax; mov 16(%rax),%rax
44: call emit_lea_slot
    lea s_push(%rip),%rsi; call emits; jmp 9f
5:  cmpq $7,24(%rax); jne 6f
    cmpq $3,tr_recv_kind(%rip); je die_trait
    cmpq $2,tr_recv_kind(%rip); jne 51f
    cmpq $0,32(%rax); je die_mut
    movq $2,bc_action(%rip)
    mov tr_recv_idx(%rip),%rax; call nll_release
    movq $0,bc_action(%rip)
    mov -8(%rbp),%rax; cmpq $0,48(%rax); jne die_borrow
    cmpq $0,56(%rax); jne die_borrow; movq $1,56(%rax); movq $2,-16(%rbp)
    jmp 52f
51: movq $1,bc_action(%rip)
    mov tr_recv_idx(%rip),%rax; call nll_release
    movq $0,bc_action(%rip)
    mov -8(%rbp),%rax; cmpq $0,56(%rax); jne die_borrow
    incq 48(%rax); movq $1,-16(%rbp)
52: movq $1,force_frame(%rip)
    mov $7,%rax; mov -8(%rbp),%rcx; mov 40(%rcx),%rdi; call type_size
    mov -8(%rbp),%rcx; add 16(%rcx),%rax; dec %rax; call emit_lea_slot
    lea s_push(%rip),%rsi; call emits; jmp 9f
6:  cmpq $4,24(%rax); je 61f; cmpq $26,24(%rax); je 61f
    cmpq $29,24(%rax); je 61f; cmpq $11,24(%rax); je 61f
    cmpq $31,24(%rax); jne 7f
61: cmpq $1,tr_recv_kind(%rip); jne die_borrow
    mov -8(%rbp),%rax; mov 16(%rax),%rax; call emit_var_load
    lea s_push(%rip),%rsi; call emits; jmp 9f
7:  cmpq $5,24(%rax); je 71f; cmpq $27,24(%rax); je 71f
    cmpq $30,24(%rax); je 71f; cmpq $12,24(%rax); je 71f
    cmpq $32,24(%rax); jne die_trait
71: cmpq $3,tr_recv_kind(%rip); je die_trait
    mov -8(%rbp),%rax; mov 16(%rax),%rax; call emit_var_load
    lea s_push(%rip),%rsi; call emits
9:  mov -16(%rbp),%rax; mov %rax,tr_recv_borrow(%rip)
    leave; ret
tr_method_call: # tr_recv_idx/tr_call_fidx/tr_recv_kind globals; pos at '('
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    movq $1,loop_dirty(%rip)
    mov tr_recv_idx(%rip),%rax; call check_not_moved
    mov tr_recv_idx(%rip),%rax; call mark_dirty_idx
    call tr_preserve_regs
    call tr_push_receiver
9:  movq $1,tr_call_first(%rip); movq $1,tr_call_words0(%rip)
    mov pin_count(%rip),%rax; mov %rax,-24(%rbp)
    mov tr_recv_idx(%rip),%rdi; call pin_push
    call tr_call_common
    mov -24(%rbp),%rax; mov %rax,pin_count(%rip)
    call tr_restore_regs
    cmpq $1,tr_recv_borrow(%rip); jne 91f
    mov tr_recv_idx(%rip),%rax; call varentry; decq 48(%rax)
91: cmpq $2,tr_recv_borrow(%rip); jne 92f
    mov tr_recv_idx(%rip),%rax; call varentry; movq $0,56(%rax)
    mov tr_recv_idx(%rip),%rax; push %rax; call rng_mark
    pop %rax; call rng_kill_var
    mov tr_recv_idx(%rip),%rax; lea elem_flags(%rip),%rcx; movq $0,(%rcx,%rax,8)
92: lea fns(%rip),%rax; mov tr_call_fidx(%rip),%rcx; imul $384,%rcx; add %rcx,%rax
    cmpq $0,328(%rax); jne 99f
    mov 16(%rax),%rax; call is_mut_ref_type; test %rax,%rax; jz 93f
    mov tr_recv_idx(%rip),%rax; call varentry; mov 24(%rax),%rax
    call is_mut_ref_type; test %rax,%rax; jz 93f
    mov tr_recv_idx(%rip),%rdi; call copy_var_targets_expr
    mov tr_recv_idx(%rip),%rcx; lea moved_flags(%rip),%rax
    movq $1,(%rax,%rcx,8)
    mov tr_recv_idx(%rip),%rdi; call clear_var_targets
    movq $2,expr_origin(%rip); movq $0,expr_pending(%rip); jmp 99f
93: mov tr_recv_idx(%rip),%rdi; call set_expr_targ_single
    movq $2,expr_origin(%rip); movq $1,expr_pending(%rip)
99: leave; ret
tr_overload_call: # CL12 tr_ov_* globals, tr_recv_idx; pos at '('
    push %rbp; mov %rsp,%rbp; sub $768,%rsp; push %rbx; push %r12; push %r13
    movq $1,loop_dirty(%rip)
    mov tr_ov_tk(%rip),%rax; mov %rax,-8(%rbp)
    mov tr_ov_taux(%rip),%rax; mov %rax,-16(%rbp)
    mov tr_ov_mptr(%rip),%rax; mov %rax,-24(%rbp)
    mov tr_ov_mlen(%rip),%rax; mov %rax,-32(%rbp)
    mov tr_ov_assoc(%rip),%rax; mov %rax,-40(%rbp)
    movq $0,-48(%rbp); movq $-1,-64(%rbp); movq $-1,-72(%rbp); movq $0,-80(%rbp)
    movq $0,-136(%rbp); movq $0,-160(%rbp); movq $0,tr_recv_borrow(%rip)
    cmpq $0,-40(%rbp); jne ov_assoc_init
    movq $1,-128(%rbp); movq $1,-56(%rbp)
    mov tr_recv_idx(%rip),%rax; call check_not_moved
    mov tr_recv_idx(%rip),%rax; call mark_dirty_idx
    mov tr_recv_idx(%rip),%rax; call varentry; mov 24(%rax),%rax; mov %rax,-136(%rbp)
    # tentative receiver kind: prefer &mut if any candidate and receiver allows
    xor %rbx,%rbx
ov_tent: cmp tr_method_count(%rip),%rbx; jae ov_tent_done
    lea tr_methods(%rip),%rax; mov %rbx,%rcx; shl $7,%rcx; add %rcx,%rax
    mov %rax,-168(%rbp)
    cmpq $0,32(%rax); jge ov_tent_next
    cmpq $0,40(%rax); je ov_tent_next
    mov 16(%rax),%rdi; mov 24(%rax),%rsi; mov -24(%rbp),%rdx; mov -32(%rbp),%rcx
    push %rbx; call tr_name_eq; pop %rbx; test %rax,%rax; jz ov_tent_next
    mov -168(%rbp),%rax; mov (%rax),%rdi; mov 8(%rax),%rsi
    mov -8(%rbp),%rdx; mov -16(%rbp),%rcx
    push %rbx; call tr_type_covers; pop %rbx; test %rax,%rax; jz ov_tent_next
    mov -168(%rbp),%rax; cmpq $2,40(%rax); jne ov_tent1
    cmpq $12,-136(%rbp); je ov_tent2; cmpq $32,-136(%rbp); je ov_tent2
    cmpq $5,-136(%rbp); je ov_tent2; cmpq $27,-136(%rbp); je ov_tent2
    cmpq $30,-136(%rbp); je ov_tent2
    mov tr_recv_idx(%rip),%rax; call varentry; cmpq $0,32(%rax); je ov_tent_next
ov_tent2: movq $2,-160(%rbp); jmp ov_tent_next
ov_tent1: cmpq $1,40(%rax); jne ov_tent3
    cmpq $0,-160(%rbp); jne ov_tent_next; movq $1,-160(%rbp); jmp ov_tent_next
ov_tent3: cmpq $0,-160(%rbp); jne ov_tent_next; movq $3,-160(%rbp)
ov_tent_next: inc %rbx; jmp ov_tent
ov_tent_done:
    cmpq $0,-160(%rbp); je die_overload
    mov -160(%rbp),%rax; mov %rax,tr_recv_kind(%rip)
    call tr_preserve_regs
    call tr_push_receiver
    jmp ov_args_init
ov_assoc_init:
    movq $0,-128(%rbp); movq $0,-56(%rbp)
    call tr_preserve_regs
ov_args_init:
    mov pin_count(%rip),%rax; mov %rax,-104(%rbp)
    cmpq $0,-40(%rbp); jne ov_no_pin
    mov tr_recv_idx(%rip),%rdi; call pin_push
ov_no_pin:
    mov $40,%rdi; call expectc
    mov callborrow_count(%rip),%rax; mov %rax,-88(%rbp)
    mov borrow_mode(%rip),%rax; mov %rax,-96(%rbp); movq $1,borrow_mode(%rip)
    xor %rbx,%rbx
ov_arg: mov $41,%rdi; call acceptc; test %rax,%rax; jnz ov_args_done
    cmp $12,%rbx; jae die_overload
    movq $0,hint_kind(%rip); movq $0,hint_aux(%rip)
    movq $-1,expr_target(%rip); call clear_expr_targ
    push %rbx; mov $44,%rdi; call bare_var_ahead; pop %rbx
    cmp $0,%rax; jge ov_bare
    push %rbx; mov $41,%rdi; call bare_var_ahead; pop %rbx
    cmp $0,%rax; jge ov_bare
    push %rbx; call paren_bare_ahead; pop %rbx
ov_bare:
    lea -528(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    push %rbx; call parse_expr; pop %rbx
    lea -336(%rbp),%rcx; mov expr_type(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    lea -432(%rbp),%rcx; mov expr_aux(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    lea -624(%rbp),%rcx; mov expr_target(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    lea -720(%rbp),%rcx; mov const_valid(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    lea arg_targets(%rip),%rcx; mov -128(%rbp),%rax; add %rbx,%rax
    mov expr_target(%rip),%rdx; mov %rdx,(%rcx,%rax,8)
    lea -528(%rbp),%rcx; mov (%rcx,%rbx,8),%rdi; call pin_push
    cmpq $23,expr_type(%rip); jb ov_push
    cmpq $25,expr_type(%rip); ja ov_push
    lea -528(%rbp),%rcx; mov (%rcx,%rbx,8),%rdi; cmp $0,%rdi; jl ov_push
    push %rbx; call move_or_copy; pop %rbx
ov_push:
    lea s_push(%rip),%rsi; call emits; incq -56(%rbp)
    lea -336(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    cmp $8,%rax; je ov_fat; cmp $21,%rax; je ov_fat; cmp $22,%rax; je ov_fat
    cmp $23,%rax; je ov_fat; cmp $24,%rax; je ov_fat; cmp $25,%rax; jne ov_next
ov_fat: lea s_push_rdx(%rip),%rsi; call emits; incq -56(%rbp)
ov_next: inc %rbx; mov $44,%rdi; call acceptc; jmp ov_arg
ov_args_done:
    mov %rbx,-48(%rbp)
    # score candidates
    xor %rbx,%rbx
ov_cand: cmp tr_method_count(%rip),%rbx; jae ov_pick
    lea tr_methods(%rip),%rax; mov %rbx,%rcx; shl $7,%rcx; add %rcx,%rax
    mov %rax,-168(%rbp)
    cmpq $0,32(%rax); jge ov_cand_next
    cmpq $0,-40(%rbp); je ov_cand_recv
    cmpq $0,40(%rax); jne ov_cand_next; jmp ov_cand_name
ov_cand_recv: cmpq $0,40(%rax); je ov_cand_next
ov_cand_name:
    mov 16(%rax),%rdi; mov 24(%rax),%rsi; mov -24(%rbp),%rdx; mov -32(%rbp),%rcx
    push %rbx; call tr_name_eq; pop %rbx; test %rax,%rax; jz ov_cand_next
    mov -168(%rbp),%rax; mov (%rax),%rdi; mov 8(%rax),%rsi
    mov -8(%rbp),%rdx; mov -16(%rbp),%rcx
    push %rbx; call tr_type_covers; pop %rbx; test %rax,%rax; jz ov_cand_next
    lea fns(%rip),%rax; mov -168(%rbp),%rcx; mov 48(%rcx),%rcx
    imul $384,%rcx; add %rcx,%rax; mov %rax,-216(%rbp)
    cmpq $0,280(%rax); jne ov_cand_next
    mov -128(%rbp),%rcx; add -48(%rbp),%rcx; cmp %rcx,24(%rax); jne ov_cand_next
    cmpq $0,-40(%rbp); jne ov_score_init
    mov -168(%rbp),%rax; mov 40(%rax),%rax; mov %rax,-152(%rbp)
    cmpq $11,-136(%rbp); je ov_vt_shared; cmpq $31,-136(%rbp); je ov_vt_shared
    cmpq $4,-136(%rbp); je ov_vt_shared; cmpq $26,-136(%rbp); je ov_vt_shared
    cmpq $29,-136(%rbp); je ov_vt_shared
    cmpq $12,-136(%rbp); je ov_vt_mut; cmpq $32,-136(%rbp); je ov_vt_mut
    cmpq $5,-136(%rbp); je ov_vt_mut; cmpq $27,-136(%rbp); je ov_vt_mut
    cmpq $30,-136(%rbp); je ov_vt_mut
    cmpq $3,-152(%rbp); jne ov_vt_val
    cmpq $1,-136(%rbp); je ov_score_init; cmpq $2,-136(%rbp); je ov_score_init
    cmpq $28,-136(%rbp); je ov_score_init; jmp ov_cand_next
ov_vt_val: cmpq $2,-152(%rbp); jne ov_score_init
    mov tr_recv_idx(%rip),%rax; call varentry; cmpq $0,32(%rax); je ov_cand_next
    jmp ov_score_init
ov_vt_shared: cmpq $1,-152(%rbp); jne ov_cand_next; jmp ov_score_init
ov_vt_mut: cmpq $3,-152(%rbp); je ov_cand_next
ov_score_init:
    movq $0,-176(%rbp)
    cmpq $0,-40(%rbp); jne ov_args_score
    mov -168(%rbp),%rax; cmpq $2,40(%rax); jne ov_args_score
    cmpq $12,-136(%rbp); je ov_bonus; cmpq $32,-136(%rbp); je ov_bonus
    cmpq $5,-136(%rbp); je ov_bonus; cmpq $27,-136(%rbp); je ov_bonus
    cmpq $30,-136(%rbp); jne ov_args_score
ov_bonus: incq -176(%rbp)
ov_args_score:
    xor %r12,%r12
ov_as: cmp -48(%rbp),%r12; jae ov_cand_score
    mov -216(%rbp),%rdi; mov -128(%rbp),%rsi; add %r12,%rsi
    push %rbx; push %r12; call ffi_ptype; pop %r12; pop %rbx; mov %rax,-192(%rbp)
    mov -216(%rbp),%rdi; mov -128(%rbp),%rsi; add %r12,%rsi
    push %rbx; push %r12; call ffi_paux; pop %r12; pop %rbx; mov %rax,-200(%rbp)
    lea -336(%rbp),%rcx; mov (%rcx,%r12,8),%rax
    cmp -192(%rbp),%rax; jne ov_coerce
    cmpq $1,-192(%rbp); je ov_exact; cmpq $2,-192(%rbp); je ov_exact
    cmpq $8,-192(%rbp); je ov_exact; cmpq $28,-192(%rbp); je ov_exact
    lea -432(%rbp),%rcx; mov (%rcx,%r12,8),%rax; cmp -200(%rbp),%rax; jne ov_cand_next
ov_exact: addq $2,-176(%rbp); jmp ov_as_next
ov_coerce:
    lea -432(%rbp),%rcx; mov (%rcx,%r12,8),%rax; cmp -200(%rbp),%rax; jne ov_lit
    lea -336(%rbp),%rcx; mov (%rcx,%r12,8),%rax
    cmpq $11,-192(%rbp); jne ov_c2; cmp $12,%rax; je ov_coerce_ok; jmp ov_lit
ov_c2: cmpq $31,-192(%rbp); jne ov_c3; cmp $32,%rax; je ov_coerce_ok; jmp ov_lit
ov_c3: cmpq $4,-192(%rbp); jne ov_c4; cmp $5,%rax; je ov_coerce_ok; jmp ov_lit
ov_c4: cmpq $26,-192(%rbp); jne ov_c5; cmp $27,%rax; je ov_coerce_ok; jmp ov_lit
ov_c5: cmpq $29,-192(%rbp); jne ov_c6; cmp $30,%rax; je ov_coerce_ok; jmp ov_lit
ov_c6: cmpq $21,-192(%rbp); jne ov_lit; cmp $22,%rax; jne ov_lit
ov_coerce_ok: incq -176(%rbp); jmp ov_as_next
ov_lit:
    lea -336(%rbp),%rcx; cmpq $1,(%rcx,%r12,8); jne ov_cand_next
    lea -720(%rbp),%rcx; cmpq $0,(%rcx,%r12,8); je ov_cand_next
    cmpq $38,-192(%rbp); jb ov_cand_next; cmpq $48,-192(%rbp); ja ov_cand_next
    incq -176(%rbp)
ov_as_next: inc %r12; jmp ov_as
ov_cand_score:
    mov -176(%rbp),%rax; cmp -72(%rbp),%rax; jg ov_best
    je ov_tie; jmp ov_cand_next
ov_tie: movq $1,-80(%rbp); jmp ov_cand_next
ov_best: mov %rax,-72(%rbp); mov %rbx,-64(%rbp); movq $0,-80(%rbp)
ov_cand_next: inc %rbx; jmp ov_cand
ov_pick:
    cmpq $0,-64(%rbp); jl die_overload
    cmpq $0,-80(%rbp); jne die_overload
    lea tr_methods(%rip),%rax; mov -64(%rbp),%rcx; shl $7,%rcx; add %rcx,%rax
    mov 48(%rax),%rcx; mov %rcx,-144(%rbp); mov %rcx,tr_call_fidx(%rip)
    mov 40(%rax),%rcx; mov %rcx,-152(%rbp); mov %rcx,tr_recv_kind(%rip)
    lea fns(%rip),%rax; mov -144(%rbp),%rcx; imul $384,%rcx; add %rcx,%rax
    mov %rax,-216(%rbp)
    cmpq $0,272(%rax); je ov_unsafe_ok; cmpq $0,unsafe_depth(%rip); je die_unsafe
ov_unsafe_ok:
    cmpq $0,-40(%rbp); jne ov_sret
    cmpq $2,-160(%rbp); jne ov_sret; cmpq $1,-152(%rbp); jne ov_sret
    mov tr_recv_idx(%rip),%rax; call varentry
    movq $0,56(%rax); incq 48(%rax); movq $1,tr_recv_borrow(%rip)
ov_sret:
    mov -216(%rbp),%rax; mov 320(%rax),%rax; mov %rax,-208(%rbp); movq $0,-112(%rbp)
    test %rax,%rax; jz ov_setup
    mov %rax,%rdi; call alloc_temp; mov %rax,-112(%rbp)
ov_setup:
    mov -56(%rbp),%rdi; mov $1,%rsi; call emit_call_setup; mov %rax,-120(%rbp)
    cmpq $0,-208(%rbp); je ov_xmm
    lea s_lea_minus(%rip),%rsi; call emits
    mov -112(%rbp),%rax; add -208(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_rbp_r10(%rip),%rsi; call emits
ov_xmm: cmpq $0,-120(%rbp); jne ov_call; call emit_xmm_spill
ov_call:
    lea s_call(%rip),%rsi; call emits
    mov -216(%rbp),%rax; mov 8(%rax),%rdx; mov (%rax),%rax; call emitfnlabel
    lea s_nl(%rip),%rsi; call emits
    cmpq $0,-120(%rbp); jne ov_td; call emit_xmm_restore; jmp ov_after
ov_td: mov -120(%rbp),%rdi; mov $1,%rsi; call emit_call_teardown
ov_after:
    mov -104(%rbp),%rax; mov %rax,pin_count(%rip)
    call tr_restore_regs
    mov -88(%rbp),%rcx
ov_rel: cmp callborrow_count(%rip),%rcx; jae ov_rel_done
    lea callborrows(%rip),%rax; mov (%rax,%rcx,8),%rax; push %rcx; call varentry
    pop %rcx; lea callborrow_mut(%rip),%rdx; cmpq $0,(%rdx,%rcx,8); je ov_rel_sh
    cmpq $0,56(%rax); jle ov_rel_kill; decq 56(%rax)
ov_rel_kill:
    push %rcx; lea callborrows(%rip),%rax; mov (%rax,%rcx,8),%rax
    push %rax; call rng_mark; pop %rax; call rng_kill_var
    lea elem_flags(%rip),%rcx; movq $0,(%rcx,%rax,8); pop %rcx; jmp ov_rel_next
ov_rel_sh: decq 48(%rax)
ov_rel_next: inc %rcx; jmp ov_rel
ov_rel_done:
    call chk_invalidate
    mov -88(%rbp),%rax; mov %rax,callborrow_count(%rip)
    mov -96(%rbp),%rax; mov %rax,borrow_mode(%rip)
    mov -216(%rbp),%rax; mov 80(%rax),%rcx; mov %rcx,expr_aux(%rip)
    movq $0,expr_origin(%rip); movq $0,expr_pending(%rip); movq $-1,expr_target(%rip)
    call clear_expr_targ
    mov -216(%rbp),%rax; mov 328(%rax),%rax; cmp $0,%rax; jl ov_recv_rel
    cmp -128(%rbp),%rax; jl ov_recv_rel
    sub -128(%rbp),%rax; mov %rax,-184(%rbp)
    mov -216(%rbp),%rax; mov 16(%rax),%rax; call is_mut_ref_type
    test %rax,%rax; jz ov_ret_pending
    lea -528(%rbp),%rcx; mov -184(%rbp),%rax; mov (%rcx,%rax,8),%rax
    cmp $0,%rax; jl ov_ret_pending
    mov %rax,-192(%rbp); call varentry; mov 24(%rax),%rax; call is_mut_ref_type
    test %rax,%rax; jz ov_ret_pending
    mov -192(%rbp),%rdi; call copy_var_targets_expr
    mov -192(%rbp),%rcx; lea moved_flags(%rip),%rax; movq $1,(%rax,%rcx,8)
    mov -192(%rbp),%rdi; call clear_var_targets
    movq $2,expr_origin(%rip); movq $0,expr_pending(%rip); jmp ov_recv_rel
ov_ret_pending:
    lea -624(%rbp),%rcx; mov -184(%rbp),%rax; mov (%rcx,%rax,8),%rdi
    call set_expr_targ_single
    movq $2,expr_origin(%rip); movq $1,expr_pending(%rip)
ov_recv_rel:
    cmpq $0,-40(%rbp); jne ov_expr_type
    cmpq $1,tr_recv_borrow(%rip); jne ov_rel2
    mov tr_recv_idx(%rip),%rax; call varentry; decq 48(%rax)
ov_rel2: cmpq $2,tr_recv_borrow(%rip); jne ov_origin
    mov tr_recv_idx(%rip),%rax; call varentry; movq $0,56(%rax)
    mov tr_recv_idx(%rip),%rax; push %rax; call rng_mark
    pop %rax; call rng_kill_var
    mov tr_recv_idx(%rip),%rax; lea elem_flags(%rip),%rcx; movq $0,(%rcx,%rax,8)
ov_origin:
    mov -216(%rbp),%rax; cmpq $0,328(%rax); jne ov_expr_type
    mov 16(%rax),%rax; call is_mut_ref_type; test %rax,%rax; jz ov_origin_sh
    mov tr_recv_idx(%rip),%rax; call varentry; mov 24(%rax),%rax
    call is_mut_ref_type; test %rax,%rax; jz ov_origin_sh
    mov tr_recv_idx(%rip),%rdi; call copy_var_targets_expr
    mov tr_recv_idx(%rip),%rcx; lea moved_flags(%rip),%rax; movq $1,(%rax,%rcx,8)
    mov tr_recv_idx(%rip),%rdi; call clear_var_targets
    movq $2,expr_origin(%rip); movq $0,expr_pending(%rip); jmp ov_expr_type
ov_origin_sh:
    mov tr_recv_idx(%rip),%rdi; call set_expr_targ_single
    movq $2,expr_origin(%rip); movq $1,expr_pending(%rip)
ov_expr_type:
    call clear_const
    mov -216(%rbp),%rax; mov 16(%rax),%rax; mov %rax,expr_type(%rip)
    pop %r13; pop %r12; pop %rbx; leave; ret
tr_assoc_call: # tr_call_fidx global; pos at '('
    movq $1,loop_dirty(%rip)
    call tr_preserve_regs
    movq $0,tr_call_first(%rip); movq $0,tr_call_words0(%rip)
    call tr_call_common
    jmp tr_restore_regs

# ---- dyn flatten + template method call ----
dyn_flat_count: # rdi tidx -> rax flattened method count (own + supers)
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rdi,-8(%rbp); call tr_trait_entry
    mov 16(%rax),%rax; mov %rax,-16(%rbp); xor %rbx,%rbx
1:  lea tr_super_n(%rip),%rax; mov -8(%rbp),%rcx
    cmp (%rax,%rcx,8),%rbx; jae 9f
    lea tr_supers(%rip),%rax; mov -8(%rbp),%rcx; shl $2,%rcx; add %rbx,%rcx
    mov (%rax,%rcx,8),%rdi; push %rbx; call dyn_flat_count; pop %rbx
    add %rax,-16(%rbp); inc %rbx; jmp 1b
9:  mov -16(%rbp),%rax; pop %rbx; leave; ret
dyn_find_rec: # rdi tidx rsi name rdx namelen rcx start -> rax idx or -1
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    mov %rcx,-32(%rbp)
    call tr_trait_entry; mov %rax,-40(%rbp); xor %rbx,%rbx
1:  mov -40(%rbp),%rax; cmp 16(%rax),%rbx; jae 2f
    lea 24(%rax),%rax; mov %rbx,%rcx; shl $8,%rcx; add %rcx,%rax
    mov %rax,-48(%rbp)
    mov (%rax),%rdi; mov 8(%rax),%rsi; mov -16(%rbp),%rdx; mov -24(%rbp),%rcx
    push %rbx; call tr_name_eq; pop %rbx; test %rax,%rax; jz 11f
    mov -48(%rbp),%rax; mov %rax,dyn_found_entry(%rip)
    mov -8(%rbp),%rax; mov %rax,dyn_found_trait(%rip)
    mov -32(%rbp),%rax; add %rbx,%rax; pop %rbx; leave; ret
11: inc %rbx; jmp 1b
2:  mov -40(%rbp),%rax; mov 16(%rax),%rax; add -32(%rbp),%rax
    mov %rax,-32(%rbp); xor %rbx,%rbx
21: lea tr_super_n(%rip),%rax; mov -8(%rbp),%rcx
    cmp (%rax,%rcx,8),%rbx; jae 9f
    lea tr_supers(%rip),%rax; mov -8(%rbp),%rcx; shl $2,%rcx; add %rbx,%rcx
    mov (%rax,%rcx,8),%rax; mov %rax,-56(%rbp)
    mov %rax,%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    mov -32(%rbp),%rcx; push %rbx; call dyn_find_rec; pop %rbx
    cmp $0,%rax; jge 8f
    mov -56(%rbp),%rdi; push %rbx; call dyn_flat_count; pop %rbx
    add %rax,-32(%rbp); inc %rbx; jmp 21b
8:  pop %rbx; leave; ret
9:  mov $-1,%rax; pop %rbx; leave; ret
dyn_emit_rec: # rdi tidx rsi tk rdx taux; emit flattened vtable slots
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx; push %r12
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp); mov %rdx,-24(%rbp)
    call tr_trait_entry; mov %rax,-32(%rbp); xor %r12,%r12
1:  mov -32(%rbp),%rax; cmp 16(%rax),%r12; jae 2f
    lea 24(%rax),%rax; mov %r12,%rcx; shl $8,%rcx; add %rcx,%rax
    mov %rax,-40(%rbp)
    cmpq $1,16(%rax); je 11f; cmpq $2,16(%rax); jne 6f
11: mov -16(%rbp),%rdi; mov -24(%rbp),%rsi
    mov -40(%rbp),%rax; mov (%rax),%rdx; mov 8(%rax),%rcx
    xor %r8,%r8; movq $1,tr_ov_suppress(%rip)
    push %r12; call tr_find_method; pop %r12; movq $0,tr_ov_suppress(%rip)
    cmp $0,%rax; jl 6f
    lea tr_methods(%rip),%rcx; shl $7,%rax; add %rax,%rcx
    mov 48(%rcx),%rax; imul $384,%rax; lea fns(%rip),%rcx; add %rcx,%rax
    mov %rax,-48(%rbp)
    lea s_quad_sp(%rip),%rsi; call emits
    mov -48(%rbp),%rax; mov 8(%rax),%rdx; mov (%rax),%rax; call emitfnlabel
    lea s_nl(%rip),%rsi; call emits; jmp 61f
6:  lea s_quad_sp(%rip),%rsi; call emits
    xor %eax,%eax; call emitnum; lea s_nl(%rip),%rsi; call emits
61: inc %r12; jmp 1b
2:  xor %rbx,%rbx
21: lea tr_super_n(%rip),%rax; mov -8(%rbp),%rcx
    cmp (%rax,%rcx,8),%rbx; jae 9f
    lea tr_supers(%rip),%rax; mov -8(%rbp),%rcx; shl $2,%rcx; add %rbx,%rcx
    mov (%rax,%rcx,8),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    push %rbx; call dyn_emit_rec; pop %rbx
    inc %rbx; jmp 21b
9:  pop %r12; pop %rbx; leave; ret
tmpl_check_inline: # tr_call_fidx set; depth/unsafe/budget like generic fn
    lea fns(%rip),%rax; mov tr_call_fidx(%rip),%rcx; imul $384,%rcx
    add %rcx,%rax
    cmpq $8,inline_active(%rip); jae die_type
    cmpq $0,272(%rax); je 1f; cmpq $0,unsafe_depth(%rip); je die_unsafe
1:  mov inline_budget(%rip),%rcx; add 200(%rax),%rcx
    cmp $65536,%rcx; ja die_type; mov %rcx,inline_budget(%rip)
    ret
tr_template_assoc_call: # tr_call_fidx/tmpl_impl_n/tmpl_meth_n; pos '(' or '::<'
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    movq $1,loop_dirty(%rip)
    call skip; mov pos(%rip),%rax
    cmpb $58,(%rax); jne tta_paren
    cmpb $58,1(%rax); jne tta_paren
    cmpb $60,2(%rax); jne tta_paren
    cmpq $0,tmpl_meth_n(%rip); je tta_off0
    mov tmpl_impl_n(%rip),%rax; mov %rax,exp_offset(%rip); jmp tta_turbo
tta_off0: movq $0,exp_offset(%rip)
tta_turbo: call parse_turbofish_types
tta_paren:
    mov $40,%rdi; call expectc
    call tmpl_check_inline
    lea fns(%rip),%rax; mov tr_call_fidx(%rip),%rcx; imul $384,%rcx
    add %rcx,%rax; mov (%rax),%rcx; mov 8(%rax),%rdx
    lea tta_after(%rip),%rax; push %rax; push %rcx; push %rdx
    jmp do_inline_call
tta_after:
    leave; ret
tr_template_method_call: # tr_recv_idx/fidx/recv_kind, tmpl_*; pos '(' or '::<'
    push %rbp; mov %rsp,%rbp; sub $160,%rsp; push %rbx; push %r12; push %r13
    movq $1,loop_dirty(%rip)
    mov pos(%rip),%rax; mov %rax,-8(%rbp)
    mov endp(%rip),%rax; mov %rax,-16(%rbp)
    mov srcbase(%rip),%rax; mov %rax,-24(%rbp)
    mov arena_origin(%rip),%rax; mov %rax,-32(%rbp)
    call skip; mov pos(%rip),%rax
    cmpb $58,(%rax); jne ttm_paren
    cmpb $58,1(%rax); jne ttm_paren
    cmpb $60,2(%rax); jne ttm_paren
    cmpq $0,tmpl_meth_n(%rip); je ttm_off0
    mov tmpl_impl_n(%rip),%rax; mov %rax,exp_offset(%rip); jmp ttm_turbo
ttm_off0: movq $0,exp_offset(%rip)
ttm_turbo: call parse_turbofish_types
ttm_paren:
    call peekc; cmp $40,%rax; jne die_trait
    mov pos(%rip),%rax; mov %rax,-40(%rbp) # '(' pos
    # scan matching ')'
    mov %rax,%rbx; xor %r12,%r12; xor %r13,%r13
ttm_scan:
    cmp endp(%rip),%rbx; jae die
    movzbq (%rbx),%rcx
    test %r13,%r13; jz ttm_nostr
    cmp $92,%rcx; jne ttm_str1; add $2,%rbx; jmp ttm_scan
ttm_str1: cmp $34,%rcx; jne ttm_str2; xor %r13,%r13
ttm_str2: inc %rbx; jmp ttm_scan
ttm_nostr:
    cmp $34,%rcx; jne ttm_nc; mov $1,%r13; inc %rbx; jmp ttm_scan
ttm_nc: cmp $47,%rcx; jne ttm_nb; cmpb $47,1(%rbx); jne ttm_nb
ttm_comment: cmp endp(%rip),%rbx; jae die
    cmpb $10,(%rbx); je ttm_scan; inc %rbx; jmp ttm_comment
ttm_nb: cmp $40,%rcx; je ttm_open; cmp $91,%rcx; je ttm_open
    cmp $123,%rcx; jne ttm_close
ttm_open: inc %r12; inc %rbx; jmp ttm_scan
ttm_close: cmp $41,%rcx; je ttm_close1; cmp $93,%rcx; je ttm_close1
    cmp $125,%rcx; jne ttm_other
ttm_close1: dec %r12; inc %rbx; test %r12,%r12; jnz ttm_scan
    jmp ttm_scanned
ttm_other: inc %rbx; jmp ttm_scan
ttm_scanned:
    mov %rbx,-48(%rbp) # after ')'
    mov -40(%rbp),%rax; inc %rax; mov %rax,-56(%rbp) # arg text start
    mov %rbx,%rax; dec %rax; mov %rax,-64(%rbp) # arg text end
    # receiver var info
    mov tr_recv_idx(%rip),%rax; call varentry; mov %rax,-72(%rbp)
    mov 24(%rax),%rax; mov %rax,-80(%rbp)
    # build synthesized arg list in tr_arena
    mov tr_arena_next(%rip),%rax; test %rax,%rax; jnz ttm_arena
    lea tr_arena(%rip),%rax; mov %rax,tr_arena_next(%rip)
ttm_arena: mov %rax,-88(%rbp)
    mov -80(%rbp),%rax; call is_ref_type; test %rax,%rax; jnz ttm_recv_name
    cmpq $3,tr_recv_kind(%rip); je ttm_recv_name
    cmpq $2,tr_recv_kind(%rip); jne ttm_recv_shared
    lea s_amp_mut(%rip),%rdi; call tr_arena_puts; jmp ttm_recv_name
ttm_recv_shared:
    lea s_amp(%rip),%rdi; call tr_arena_puts
ttm_recv_name:
    mov -72(%rbp),%rax; mov (%rax),%rdi; mov 8(%rax),%rsi
    call tr_arena_put
    # comma if arg text has non-ws
    mov -56(%rbp),%rbx
ttm_arg_ws: cmp -64(%rbp),%rbx; jae ttm_no_args
    movzbq (%rbx),%rcx
    cmp $32,%rcx; je ttm_arg_ws1; cmp $9,%rcx; je ttm_arg_ws1
    cmp $10,%rcx; je ttm_arg_ws1; cmp $13,%rcx; jne ttm_has_args
ttm_arg_ws1: inc %rbx; jmp ttm_arg_ws
ttm_has_args:
    lea s_comma_ch(%rip),%rdi; call tr_arena_puts
    mov -56(%rbp),%rdi; mov -64(%rbp),%rsi; sub %rdi,%rsi
    call tr_arena_put
ttm_no_args:
    lea s_rparen_ch(%rip),%rdi; call tr_arena_puts
    call tmpl_check_inline
    cmpq $0,-32(%rbp); jne ttm_origin_done
    mov -8(%rbp),%rdi; call origin_at; inc %rax
    mov %rax,arena_origin(%rip)
ttm_origin_done:
    mov -88(%rbp),%rax; mov %rax,pos(%rip); mov %rax,srcbase(%rip)
    mov tr_arena_next(%rip),%rax; mov %rax,endp(%rip)
    lea fns(%rip),%rax; mov tr_call_fidx(%rip),%rcx; imul $384,%rcx
    add %rcx,%rax; mov (%rax),%rcx; mov 8(%rax),%rdx
    lea ttm_after(%rip),%rax; push %rax; push %rcx; push %rdx
    jmp do_inline_call
ttm_after:
    mov -48(%rbp),%rax; mov %rax,pos(%rip)
    mov -16(%rbp),%rax; mov %rax,endp(%rip)
    mov -24(%rbp),%rax; mov %rax,srcbase(%rip)
    mov -32(%rbp),%rax; mov %rax,arena_origin(%rip)
    lea fns(%rip),%rax; mov tr_call_fidx(%rip),%rcx; imul $384,%rcx
    add %rcx,%rax; cmpq $0,328(%rax); jne ttm_done
    mov expr_type(%rip),%rax; call is_ref_type; test %rax,%rax; jz ttm_done
    mov tr_recv_idx(%rip),%rdi; call set_expr_targ_single
    movq $2,expr_origin(%rip); movq $1,expr_pending(%rip)
ttm_done:
    pop %r13; pop %r12; pop %rbx; leave; ret
tr_dyn_call: # tr_recv_idx/dyn_mptr/dyn_mlen globals; pos at '('
    push %rbp; mov %rsp,%rbp; sub $160,%rsp; push %rbx
    movq $1,loop_dirty(%rip)
    mov tr_recv_idx(%rip),%rax; mov %rax,-8(%rbp)
    call varentry; mov 24(%rax),%rcx; mov %rcx,-24(%rbp)
    mov 40(%rax),%rcx; mov %rcx,-16(%rbp)
    mov 16(%rax),%rcx; mov %rcx,-64(%rbp)
    mov -16(%rbp),%rdi; mov dyn_mptr(%rip),%rsi
    mov dyn_mlen(%rip),%rdx; xor %rcx,%rcx; call dyn_find_rec
    cmp $0,%rax; jl die_trait; mov %rax,%rbx
    mov dyn_found_entry(%rip),%rax; mov %rax,-40(%rbp)
2:  mov %rbx,-32(%rbp)
    mov -40(%rbp),%rax; mov 16(%rax),%rcx; mov %rcx,-48(%rbp)
    cmp $1,%rcx; je 21f; cmp $2,%rcx; jne die_trait
    cmpq $21,-24(%rbp); je die_borrow
21: mov -40(%rbp),%rax; mov 128(%rax),%rcx; mov %rcx,-56(%rbp)
    cmp $18,%rcx; je die_trait; cmp $19,%rcx; je die_trait
    cmp $20,%rcx; je die_trait
    # sret size/base at -144/-152: the arg loop below reuses
    # -104/-112 for param kind/aux (CL3 dyn-with-args clobber).
    movq $0,-144(%rbp); movq $0,-152(%rbp)
    cmp $6,%rcx; je 211f; cmp $7,%rcx; je 212f
    cmp $9,%rcx; je 212f; cmp $10,%rcx; jne 213f
212: mov -56(%rbp),%rax; mov -40(%rbp),%rcx; mov 136(%rcx),%rdi
    call type_size; cmp $2,%rax; jbe 213f; dec %rax; jmp 214f
211: mov $6,%rax; mov -40(%rbp),%rcx; mov 136(%rcx),%rdi
    call type_size; test %rax,%rax; jnz 214f; mov $1,%rax
214: mov %rax,-144(%rbp); mov %rax,%rdi; call alloc_temp; mov %rax,-152(%rbp)
213:
    mov -8(%rbp),%rax; call check_not_moved
    mov -8(%rbp),%rax; call mark_dirty_idx
    call tr_preserve_regs
    movq $1,force_frame(%rip)
    lea s_mov(%rip),%rsi; call emits
    mov -64(%rbp),%rax; inc %rax; call emit_slot_stack
    lea s_comma_rax(%rip),%rsi; call emits
    lea s_push(%rip),%rsi; call emits
    movq $1,-72(%rbp)
    mov $40,%rdi; call expectc
    mov callborrow_count(%rip),%rax; mov %rax,-80(%rbp)
    mov borrow_mode(%rip),%rax; mov %rax,-88(%rbp); movq $1,borrow_mode(%rip)
    mov pin_count(%rip),%rax; mov %rax,-128(%rbp)
    mov -8(%rbp),%rdi; call pin_push
    movq $1,-96(%rbp)
3:  mov $41,%rdi; call acceptc; test %rax,%rax; jnz 4f
    mov -40(%rbp),%rax; mov -96(%rbp),%rcx; cmp 24(%rax),%rcx; jae die_type
    mov -40(%rbp),%rdi; mov -96(%rbp),%rsi; call trm_ptype; mov %rax,-104(%rbp)
    mov -40(%rbp),%rdi; mov -96(%rbp),%rsi; call trm_paux; mov %rax,-112(%rbp)
    cmpq $18,-104(%rbp); je die_trait
    cmpq $19,-104(%rbp); jne 31f
    movq $21,-104(%rbp); mov -16(%rbp),%rax; mov %rax,-112(%rbp); jmp 33f
31: cmpq $20,-104(%rbp); jne 33f
    movq $22,-104(%rbp); mov -16(%rbp),%rax; mov %rax,-112(%rbp)
33: mov -104(%rbp),%rax; mov %rax,hint_kind(%rip)
    mov -112(%rbp),%rax; mov %rax,hint_aux(%rip)
    movq $-1,expr_target(%rip); call clear_expr_targ
    mov $44,%rdi; call bare_var_ahead; cmp $0,%rax; jge dyn_bare
    mov $41,%rdi; call bare_var_ahead; cmp $0,%rax; jge dyn_bare
    call paren_bare_ahead
dyn_bare: mov %rax,-136(%rbp)
    call parse_expr
    lea arg_targets(%rip),%rcx; mov -96(%rbp),%rdx
    mov expr_target(%rip),%rax; mov %rax,(%rcx,%rdx,8)
    mov -136(%rbp),%rdi; call pin_push
    mov -104(%rbp),%rdi; mov -112(%rbp),%rsi; call check_expr_typed
    lea s_push(%rip),%rsi; call emits; incq -72(%rbp)
    cmpq $8,-104(%rbp); je 34f; cmpq $21,-104(%rbp); je 34f
    cmpq $22,-104(%rbp); je 34f; cmpq $23,-104(%rbp); je 34f
    cmpq $24,-104(%rbp); je 34f; cmpq $25,-104(%rbp); jne 35f
34: lea s_push_rdx(%rip),%rsi; call emits; incq -72(%rbp)
35: incq -96(%rbp)
    mov $44,%rdi; call acceptc; jmp 3b
4:  mov -128(%rbp),%rax; mov %rax,pin_count(%rip)
    mov -40(%rbp),%rax; mov -96(%rbp),%rcx; cmp 24(%rax),%rcx; jne die_type
    mov -72(%rbp),%rdi; mov $1,%rsi; call emit_call_setup
    mov %rax,-160(%rbp)
42: cmpq $0,-144(%rbp); je 421f
    lea s_lea_minus(%rip),%rsi; call emits
    mov -152(%rbp),%rax; add -144(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_rbp_r10(%rip),%rsi; call emits
421: cmpq $0,-160(%rbp); jne 422f; call emit_xmm_spill
422: lea s_mov(%rip),%rsi; call emits
    mov -64(%rbp),%rax; call emit_slot_stack
    lea s_comma_r11(%rip),%rsi; call emits
    lea s_mov_vt_r10_pre(%rip),%rsi; call emits
    mov -32(%rbp),%rax; shl $3,%rax; call emitnum
    lea s_vt_r11_post(%rip),%rsi; call emits
    cmpq $0,-160(%rbp); jne 423f; call emit_xmm_restore; jmp 424f
423: mov -160(%rbp),%rdi; mov $1,%rsi; call emit_call_teardown
424: call tr_restore_regs
    mov -80(%rbp),%rcx
5:  cmp callborrow_count(%rip),%rcx; jae 6f
    lea callborrows(%rip),%rax; mov (%rax,%rcx,8),%rax; push %rcx; call varentry
    pop %rcx; lea callborrow_mut(%rip),%rdx; cmpq $0,(%rdx,%rcx,8); je 51f
    cmpq $0,56(%rax); jle 98f; decq 56(%rax)
98:
    push %rcx; lea callborrows(%rip),%rax; mov (%rax,%rcx,8),%rax
    push %rax; call rng_mark; pop %rax; call rng_kill_var
    lea elem_flags(%rip),%rcx; movq $0,(%rcx,%rax,8); pop %rcx; jmp 52f
51: decq 48(%rax)
52: inc %rcx; jmp 5b
6:  call chk_invalidate
    mov -80(%rbp),%rax; mov %rax,callborrow_count(%rip)
    mov -88(%rbp),%rax; mov %rax,borrow_mode(%rip)
    mov -40(%rbp),%rax; mov 136(%rax),%rcx; mov %rcx,expr_aux(%rip)
    movq $0,expr_origin(%rip); movq $0,expr_pending(%rip); movq $-1,expr_target(%rip)
    call clear_const
    mov -56(%rbp),%rax; mov %rax,expr_type(%rip)
    pop %rbx; leave; ret
tr_emit_vtables: # after parse_program; .rodata vtable per registered pair
    push %rbp; mov %rsp,%rbp; sub $96,%rsp; push %rbx; push %r12
    cmpq $0,vt_count(%rip); je 99f
    lea s_section_ro(%rip),%rsi; call emits
    xor %rbx,%rbx
1:  cmp vt_count(%rip),%rbx; jae 8f
    lea vt_table(%rip),%rax; mov %rbx,%rcx; shl $5,%rcx; add %rcx,%rax
    mov (%rax),%rcx; mov %rcx,-8(%rbp)
    mov 8(%rax),%rcx; mov %rcx,-16(%rbp)
    mov 16(%rax),%rcx; mov %rcx,-24(%rbp)
    lea s_vt_label(%rip),%rsi; call emits
    mov -8(%rbp),%rax; call emitnum
    lea s_us(%rip),%rsi; call emits
    mov -16(%rbp),%rax; call emitnum
    lea s_us(%rip),%rsi; call emits
    mov -24(%rbp),%rax; call emitnum
    lea s_colon(%rip),%rsi; call emits
    mov -8(%rbp),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    push %rbx; call dyn_emit_rec; pop %rbx
    inc %rbx; jmp 1b
8:  lea s_section_text(%rip),%rsi; call emits
99: pop %r12; pop %rbx; leave; ret
tr_maybe_method: # rdi name ptr rsi len, pos after name at '.' -> rax 1/0
    push %rbp; mov %rsp,%rbp; sub $160,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    mov %rdi,%rax; mov %rsi,%rdx; call findvaridx
    cmp $0,%rax; jl 90f; mov %rax,-24(%rbp); call varentry
    mov 24(%rax),%rcx; mov %rcx,-32(%rbp)
    mov 40(%rax),%rcx; mov %rcx,-40(%rbp)
    movq $0,-48(%rbp); movq $0,-56(%rbp)
    cmpq $6,-32(%rbp); jne tmm_no_synth
    mov $6,%rdi; mov -40(%rbp),%rsi; call lang_cat
    test %rax,%rax; jnz 90f
tmm_no_synth:
    cmpq $6,-32(%rbp); je 1f; cmpq $11,-32(%rbp); je 1f
    cmpq $12,-32(%rbp); jne 2f
1:  movq $6,-48(%rbp); mov -40(%rbp),%rax; mov %rax,-56(%rbp); jmp 3f
2:  cmpq $7,-32(%rbp); je 21f; cmpq $31,-32(%rbp); je 21f
    cmpq $32,-32(%rbp); jne 22f
21: movq $7,-48(%rbp); mov -40(%rbp),%rax; mov %rax,-56(%rbp); jmp 3f
22: cmpq $1,-32(%rbp); je 23f; cmpq $4,-32(%rbp); je 23f
    cmpq $5,-32(%rbp); jne 24f
23: movq $1,-48(%rbp); jmp 3f
24: cmpq $2,-32(%rbp); je 25f; cmpq $26,-32(%rbp); je 25f
    cmpq $27,-32(%rbp); jne 26f
25: movq $2,-48(%rbp); jmp 3f
26: cmpq $28,-32(%rbp); je 27f; cmpq $29,-32(%rbp); je 27f
    cmpq $30,-32(%rbp); jne 28f
27: movq $28,-48(%rbp); jmp 3f
28: cmpq $21,-32(%rbp); je 29f; cmpq $22,-32(%rbp); jne 90f
29: movq $21,-48(%rbp); mov -40(%rbp),%rax; mov %rax,-56(%rbp)
3:  mov pos(%rip),%rax; mov %rax,-64(%rbp)
    incq pos(%rip)
    call peekident; test %rdx,%rdx; jz 91f
    mov %rax,-72(%rbp); mov %rdx,-80(%rbp); add %rdx,pos(%rip)
    movq $0,-112(%rbp)
    call peekc; cmp $40,%rax; je tmm_call
    cmp $58,%rax; jne 91f
    mov pos(%rip),%rax
    cmpb $58,1(%rax); jne 91f; cmpb $60,2(%rax); jne 91f
    movq $1,-112(%rbp)
tmm_call:
    mov -72(%rbp),%rdi; mov -80(%rbp),%rsi; call is_drop_method_name
    test %rax,%rax; jz 30f
    cmpq $21,-48(%rbp); jne 301f
    cmpq $3,-56(%rbp); jb die_drop; jmp 30f
301: cmpq $6,-48(%rbp); jne 30f
    mov $79,%rdi; call acceptkw; mov %rax,cg_isconst(%rip)
    mov -56(%rbp),%rdi; call has_drop_impl; test %rax,%rax; jnz die_drop
30: cmpq $21,-48(%rbp); jne 31f
    cmpq $0,-112(%rbp); jne die_trait
    mov -24(%rbp),%rax; mov %rax,tr_recv_idx(%rip)
    mov -72(%rbp),%rax; mov %rax,dyn_mptr(%rip)
    mov -80(%rbp),%rax; mov %rax,dyn_mlen(%rip)
    call fdest_push_clear; call tr_dyn_call; call fdest_pop_restore
    mov $1,%rax; leave; ret
31: mov -48(%rbp),%rdi; mov -56(%rbp),%rsi; mov -72(%rbp),%rdx
    mov -80(%rbp),%rcx; xor %r8,%r8; call tr_find_method
    cmp $-2,%rax; je die_trait
    cmp $-4,%rax; jne tmm_not_ov
    cmpq $0,-112(%rbp); jne die_trait
    mov -48(%rbp),%rax; mov %rax,tr_ov_tk(%rip)
    mov -56(%rbp),%rax; mov %rax,tr_ov_taux(%rip)
    mov -72(%rbp),%rax; mov %rax,tr_ov_mptr(%rip)
    mov -80(%rbp),%rax; mov %rax,tr_ov_mlen(%rip)
    movq $0,tr_ov_assoc(%rip)
    mov -24(%rbp),%rax; mov %rax,tr_recv_idx(%rip)
    call fdest_push_clear; call tr_overload_call; call fdest_pop_restore
    mov $1,%rax; leave; ret
tmm_not_ov: cmp $0,%rax; jl 4f
    lea tr_methods(%rip),%rcx; shl $7,%rax; add %rax,%rcx
    mov %rcx,-96(%rbp)
    mov 48(%rcx),%rax; mov %rax,tr_call_fidx(%rip)
    mov 40(%rcx),%rax; mov %rax,tr_recv_kind(%rip)
    mov 56(%rcx),%rax; mov %rax,tmpl_impl_n(%rip)
    mov 64(%rcx),%rax; mov %rax,tmpl_meth_n(%rip)
    mov -24(%rbp),%rax; mov %rax,tr_recv_idx(%rip)
    lea fns(%rip),%rax; mov tr_call_fidx(%rip),%rcx; imul $384,%rcx
    add %rcx,%rax; cmpq $0,280(%rax); je tmm_concrete
    cmpq $2,tr_recv_kind(%rip); jne tmm_template
    cmpq $11,-32(%rbp); je die_borrow; cmpq $31,-32(%rbp); je die_borrow
    cmpq $4,-32(%rbp); je die_borrow; cmpq $26,-32(%rbp); je die_borrow
    cmpq $29,-32(%rbp); je die_borrow
tmm_template:
    call fdest_push_clear; call tr_template_method_call; call fdest_pop_restore
    mov $1,%rax; leave; ret
tmm_concrete:
    cmpq $0,-112(%rbp); jne die_trait
    call fdest_push_clear; call tr_method_call; call fdest_pop_restore
    mov $1,%rax; leave; ret
4:  cmpq $0,-112(%rbp); jne die_trait
    cmpq $6,-48(%rbp); jne die_trait
    mov -56(%rbp),%rax; call struct_entry
    mov -72(%rbp),%rsi; mov -80(%rbp),%rdx; call find_member
    cmp $0,%rax; jge 91f; jmp die_trait
91: mov -64(%rbp),%rax; mov %rax,pos(%rip)
90: xor %eax,%eax; leave; ret
tr_maybe_assoc: # rdi name ptr rsi len, pos at '::' -> rax 1/0
    push %rbp; mov %rsp,%rbp; sub $128,%rsp
    mov %rdi,-8(%rbp); mov %rsi,-16(%rbp)
    mov %rdi,%rax; mov %rsi,%rdx; call kwid
    cmp $11,%rax; jne 1f; movq $1,-24(%rbp); movq $0,-32(%rbp); jmp 3f
1:  cmp $12,%rax; jne 11f; movq $2,-24(%rbp); movq $0,-32(%rbp); jmp 3f
11: cmp $75,%rax; jne 2f; movq $28,-24(%rbp); movq $0,-32(%rbp); jmp 3f
2:  cmp $43,%rax; jne 21f
    cmpq $0,tr_ctx_kind(%rip); je die_trait
    mov tr_ctx_kind(%rip),%rax; mov %rax,-24(%rbp)
    mov tr_ctx_aux(%rip),%rax; mov %rax,-32(%rbp); jmp 3f
21: mov -8(%rbp),%rax; mov -16(%rbp),%rdx; call find_struct
    cmp $0,%rax; jl 22f; movq $6,-24(%rbp); mov %rax,-32(%rbp); jmp 3f
22: mov -8(%rbp),%rax; mov -16(%rbp),%rdx; call find_enum
    cmp $0,%rax; jl 90f; movq $7,-24(%rbp); mov %rax,-32(%rbp)
3:  mov pos(%rip),%rax; mov %rax,-40(%rbp)
    addq $2,pos(%rip)
    call peekident; test %rdx,%rdx; jz 91f
    mov %rax,-48(%rbp); mov %rdx,-56(%rbp); add %rdx,pos(%rip)
    movq $0,-72(%rbp)
    call peekc; cmp $40,%rax; je tma_call
    cmp $58,%rax; jne 91f
    mov pos(%rip),%rax
    cmpb $58,1(%rax); jne 91f; cmpb $60,2(%rax); jne 91f
    movq $1,-72(%rbp)
tma_call:
    mov -48(%rbp),%rdi; mov -56(%rbp),%rsi; call is_drop_method_name
    test %rax,%rax; jz 30f
    cmpq $6,-24(%rbp); jne 30f
    mov -32(%rbp),%rdi; call has_drop_impl; test %rax,%rax; jnz die_drop
30: mov -24(%rbp),%rdi; mov -32(%rbp),%rsi; mov -48(%rbp),%rdx
    mov -56(%rbp),%rcx; mov $1,%r8; call tr_find_method
    cmp $-2,%rax; je die_trait
    cmp $-4,%rax; jne tma_not_ov
    cmpq $0,-72(%rbp); jne die_trait
    mov -24(%rbp),%rax; mov %rax,tr_ov_tk(%rip)
    mov -32(%rbp),%rax; mov %rax,tr_ov_taux(%rip)
    mov -48(%rbp),%rax; mov %rax,tr_ov_mptr(%rip)
    mov -56(%rbp),%rax; mov %rax,tr_ov_mlen(%rip)
    movq $1,tr_ov_assoc(%rip)
    call fdest_push_clear; call tr_overload_call; call fdest_pop_restore
    mov $1,%rax; leave; ret
tma_not_ov: cmp $0,%rax; jge 31f
    cmpq $7,-24(%rbp); je 91f
    jmp die_trait
31: lea tr_methods(%rip),%rcx; shl $7,%rax; add %rax,%rcx
    mov 48(%rcx),%rax; mov %rax,tr_call_fidx(%rip)
    mov 56(%rcx),%rax; mov %rax,tmpl_impl_n(%rip)
    mov 64(%rcx),%rax; mov %rax,tmpl_meth_n(%rip)
    lea fns(%rip),%rax; mov tr_call_fidx(%rip),%rcx; imul $384,%rcx
    add %rcx,%rax; cmpq $0,280(%rax); je tma_concrete
    call fdest_push_clear; call tr_template_assoc_call; call fdest_pop_restore
    mov $1,%rax; leave; ret
tma_concrete:
    cmpq $0,-72(%rbp); jne die_trait
    call fdest_push_clear; call tr_assoc_call; call fdest_pop_restore
    mov $1,%rax; leave; ret
91: mov -40(%rbp),%rax; mov %rax,pos(%rip)
90: xor %eax,%eax; leave; ret
