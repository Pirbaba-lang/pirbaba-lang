# Pirbaba seed compiler module: codegen (included by compiler/seed/main.s, in order).
# ---- inlining: small fns (body <=96B, <=3 scalar params, scalar ret,
# no borrow/array/field/? in body). Depth 2 general, depth 3 only for
# small (<=80B) self-recursive fns; per-fn expansion budget 8192B.
scan_inline_body: # pos before '{' -> inline_body_ptr/len/elig globals
    push %rbx; push %r12; push %r13; push %r14
    call skip; mov pos(%rip),%rbx; mov %rbx,inline_body_ptr(%rip)
    xor %r12,%r12; xor %r13,%r13; mov $1,%r14
1:  cmp endp(%rip),%rbx; jae die; movzbq (%rbx),%rcx
    test %r13,%r13; jnz 5f
    cmp $34,%rcx; jne 2f; mov $1,%r13; inc %rbx; jmp 1b
2:  cmp $47,%rcx; jne 3f; cmpb $47,1(%rbx); jne 3f
21: cmp endp(%rip),%rbx; jae die; cmpb $10,(%rbx); je 1b; inc %rbx; jmp 21b
3:  cmp $38,%rcx; je 31f; cmp $91,%rcx; je 31f
    cmp $46,%rcx; jne 32f; cmpq $0,fn_inline_mark(%rip); jne 4f; jmp 31f
32: cmp $63,%rcx; jne 4f
31: xor %r14,%r14
4:  cmp $123,%rcx; jne 41f; inc %r12; inc %rbx; jmp 1b
41: cmp $125,%rcx; jne 42f; dec %r12; inc %rbx; test %r12,%r12; jnz 1b; jmp 9f
42: inc %rbx; jmp 1b
5:  cmp $92,%rcx; jne 51f; add $2,%rbx; jmp 1b
51: cmp $34,%rcx; jne 52f; xor %r13,%r13
52: inc %rbx; jmp 1b
9:  mov %rbx,%rax; sub inline_body_ptr(%rip),%rax; mov %rax,inline_body_len(%rip)
    cmpq $0,fn_inline_mark(%rip); je 92f; cmp $1024,%rax; jbe 91f; xor %r14,%r14; jmp 91f
92: cmp $96,%rax; jbe 91f; xor %r14,%r14
91: mov %r14,inline_elig(%rip)
    pop %r14; pop %r13; pop %r12; pop %rbx; ret
add_inline_param: # rbx=index, entry at -8(%rbp) of caller -> rax slot
    push %rbx
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call ffi_paux; push %rax
    mov -8(%rbp),%rdi; mov (%rsp),%rax; mov 8(%rsp),%rsi; push %rax
    call ffi_ptype; mov %rax,%rdi; pop %rax; pop %rsi
    mov -8(%rbp),%rcx
    cmpq $0,280(%rcx); je 1f; call subst_type; mov %rax,%rdi; mov %rdx,%rsi
1:  mov %rdi,new_type(%rip); mov %rsi,new_arrlen(%rip)
    movq $1,new_mut(%rip); movq $1,new_size(%rip)
    cmpq $8,new_type(%rip); je 111f; cmpq $21,new_type(%rip); je 111f
    cmpq $22,new_type(%rip); je 111f; cmpq $23,new_type(%rip); je 111f
    cmpq $24,new_type(%rip); je 111f; cmpq $25,new_type(%rip); jne 11f
111: movq $2,new_size(%rip)
11: mov -8(%rbp),%rdi; mov (%rsp),%rsi; call fn_pname
3:  movq $1,inline_param_pending(%rip); call addvar; push %rax
    movq $0,inline_param_pending(%rip)
    mov lastvar(%rip),%rcx; lea lang_inline_param(%rip),%rax
    movq $1,(%rax,%rcx,8)
    mov lastvar(%rip),%rcx; lea var_depth(%rip),%rax
    mov block_depth(%rip),%rdx; inc %rdx; mov %rdx,(%rax,%rcx,8)
    pop %rax; pop %rbx; ret
inline_param_is_str: # rbx=index, entry at -8(%rbp) of caller -> rax 1 if resolved &str
    push %rbx
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call ffi_paux; push %rax
    mov -8(%rbp),%rdi; mov 8(%rsp),%rsi; call ffi_ptype; mov %rax,%rdi; pop %rsi
    mov -8(%rbp),%rcx
    cmpq $0,280(%rcx); je 1f; call subst_type; mov %rax,%rdi
1:  xor %eax,%eax; cmp $8,%rdi; je 11f; cmp $21,%rdi; je 11f
    cmp $22,%rdi; je 11f; cmp $23,%rdi; je 11f; cmp $24,%rdi; je 11f
    cmp $25,%rdi; jne 2f
11: mov $1,%rax
2:  pop %rbx; ret
inline_arg_hint: # rbx=index, entry at -8(%rbp) of caller; set hint_*
    push %rbx
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call ffi_ptype; pop %rbx
    cmp $13,%rax; jne 1f
    push %rax; mov -8(%rbp),%rdi; mov %rbx,%rsi; call ffi_paux; mov %rax,%rcx; pop %rax
    lea subst_kind(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,hint_kind(%rip)
    lea subst_aux(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,hint_aux(%rip); ret
1:  mov %rax,hint_kind(%rip)
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call ffi_paux; mov %rax,hint_aux(%rip); ret
inline_arg_check: # rbx=index, entry at -8(%rbp) of caller; expr_* is arg
    push %rbx
    mov -8(%rbp),%rcx; cmpq $0,280(%rcx); je 1f
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call ffi_paux; push %rax
    mov -8(%rbp),%rdi; mov 8(%rsp),%rsi; call ffi_ptype; mov %rax,%rdi; pop %rsi
    mov expr_type(%rip),%rdx; mov expr_aux(%rip),%rcx
    call unify_type; test %rax,%rax; jz die_type
    pop %rbx; ret
1:  mov -8(%rbp),%rdi; mov (%rsp),%rsi; call ffi_paux; push %rax
    mov -8(%rbp),%rdi; mov 8(%rsp),%rsi; call ffi_ptype; mov %rax,%rdi; pop %rsi
    call check_expr_typed; pop %rbx; ret

# multi-arg inline direct: borrow/simple/const/general(no call) args
# assigned straight to param slots. Frame arrays at -600..-720 of caller.
idir_try:
    xor %rcx,%rcx
idir_sv: cmp $4,%rcx; jae idir_svd
    lea subst_kind(%rip),%rax; mov (%rax,%rcx,8),%rax; lea idir_sv_kind(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea subst_aux(%rip),%rax; mov (%rax,%rcx,8),%rax; lea idir_sv_aux(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    inc %rcx; jmp idir_sv
idir_svd:
    mov -8(%rbp),%rax; mov 24(%rax),%rax; mov %rax,-720(%rbp)
    cmp $3,%rax; ja idir_normal
    mov pos(%rip),%rax; mov %rax,-704(%rbp)
    # split args: starts -600 ends -624 (lea base, idx*8)
    xor %rbx,%rbx; mov pos(%rip),%r12; xor %r13,%r13; xor %r14,%r14
idir_split:
    cmp endp(%rip),%r12; jae idir_fail
    movzbq (%r12),%rcx
    test %r14,%r14; jnz idir_str
    cmp $34,%rcx; jne idir_ns; mov $1,%r14; inc %r12; jmp idir_split
idir_str:
    cmp $92,%rcx; jne idir_str2; add $2,%r12; jmp idir_split
idir_str2:
    cmp $34,%rcx; jne idir_sinc; xor %r14,%r14
idir_sinc: inc %r12; jmp idir_split
idir_ns:
    cmp $40,%rcx; je idir_dep; cmp $91,%rcx; je idir_dep; cmp $123,%rcx; je idir_dep
    cmp $41,%rcx; je idir_close; cmp $93,%rcx; je idir_dec; cmp $125,%rcx; je idir_dec
    cmp $44,%rcx; jne idir_sinc
    test %r13,%r13; jnz idir_sinc
    cmp -720(%rbp),%rbx; jae idir_fail
    lea -624(%rbp),%rcx; mov %r12,(%rcx,%rbx,8); inc %rbx
    lea 1(%r12),%rax; lea -600(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %r12; jmp idir_split
idir_dep: inc %r13; inc %r12; jmp idir_split
idir_dec: dec %r13; inc %r12; jmp idir_split
idir_close:
    test %r13,%r13; jnz idir_sinc
    lea -624(%rbp),%rcx; mov %r12,(%rcx,%rbx,8)
    mov %r12,-712(%rbp); inc %rbx
    cmp -720(%rbp),%rbx; jne idir_fail
    mov -704(%rbp),%rax; lea -600(%rbp),%rcx; mov %rax,(%rcx)
    # classify each arg
    xor %rbx,%rbx
idir_cls:
    cmp -720(%rbp),%rbx; jae idir_unify
    lea -1592(%rbp),%rcx; movq $0,(%rcx,%rbx,8) # arg interval flags
    lea -912(%rbp),%rcx; movq $-1,(%rcx,%rbx,8) # arg var idx
    lea -936(%rbp),%rcx; movq $0,(%rcx,%rbx,8) # param aliased flag
    lea -600(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; mov %rax,pos(%rip)
    call skip; call peekc
    cmp $34,%rax; je idir_strlit
    cmp $38,%rax; je idir_borrow
    cmp $48,%rax; jb idir_simple; cmp $57,%rax; ja idir_simple
    call scan_number; test %rdx,%rdx; jz idir_general
    push %rax; call skip; pop %rax
    lea -624(%rbp),%rcx; cmp (%rcx,%rbx,8),%rax; push %rax
    mov pos(%rip),%rax; lea -624(%rbp),%rcx; cmp (%rcx,%rbx,8),%rax; pop %rax
    jne idir_general
    mov -8(%rbp),%rcx; cmpq $1,32(%rcx,%rbx,8); je idir_const_ok
    cmpq $13,32(%rcx,%rbx,8); jne idir_general
idir_const_ok:
    lea -648(%rbp),%rcx; movq $3,(%rcx,%rbx,8)
    lea -672(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -1400(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -1496(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -1592(%rbp),%rcx; movq $3,(%rcx,%rbx,8); jmp idir_next
idir_strlit:
    mov -8(%rbp),%rcx; cmpq $8,32(%rcx,%rbx,8); jne idir_fail
    incq pos(%rip)
idir_strscan:
    mov pos(%rip),%rax; lea -624(%rbp),%rcx; cmp (%rcx,%rbx,8),%rax; jae idir_fail
    movzbq (%rax),%rcx; incq pos(%rip)
    cmp $92,%rcx; jne idir_strscan2; incq pos(%rip); jmp idir_strscan
idir_strscan2:
    cmp $34,%rcx; jne idir_strscan
    call skip; mov pos(%rip),%rax
    lea -624(%rbp),%rcx; cmp (%rcx,%rbx,8),%rax; jne idir_fail
    lea -648(%rbp),%rcx; movq $5,(%rcx,%rbx,8); jmp idir_next
idir_simple:
    mov -8(%rbp),%rcx; cmpq $8,32(%rcx,%rbx,8); je idir_simple_str
    cmpq $2,32(%rcx,%rbx,8); jbe idir_simple_i64
    cmpq $13,32(%rcx,%rbx,8); je idir_simple_i64
    call peekident; test %rdx,%rdx; jz idir_general
    push %rax; push %rdx; add %rdx,pos(%rip); pop %rdx; pop %rax
    push %rbx; call findvaridx; pop %rbx; cmp $0,%rax; jl idir_general
    lea moved_flags(%rip),%rcx; cmpq $0,(%rcx,%rax,8); jne idir_general
    mov %rax,rhs_idx(%rip); push %rbx; call varentry; pop %rbx; mov %rax,%r12
    mov 16(%r12),%r14
    push %r14; call skip; mov pos(%rip),%rax
    lea -624(%rbp),%rcx; cmp (%rcx,%rbx,8),%rax; pop %r14; jne idir_general
    mov -8(%rbp),%rcx; mov 24(%r12),%rax; cmp 32(%rcx,%rbx,8),%rax; jne idir_general
    cmpq $0,280(%rcx); jne idir_simple_refok
    mov 88(%rcx,%rbx,8),%rax; cmp 40(%r12),%rax; jne idir_general
idir_simple_refok:
    mov %r14,%rax
    mov -8(%rbp),%rcx; cmpq $8,32(%rcx,%rbx,8); jne idir_simple_ok
    lea -648(%rbp),%rcx; movq $6,(%rcx,%rbx,8)
    lea -672(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -912(%rbp),%rcx; mov rhs_idx(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    jmp idir_next
idir_simple_str:
    call peekident; test %rdx,%rdx; jz idir_fail
    push %rax; push %rdx; add %rdx,pos(%rip); pop %rdx; pop %rax
    push %rbx; call findvaridx; pop %rbx; cmp $0,%rax; jl idir_fail
    lea moved_flags(%rip),%rcx; cmpq $0,(%rcx,%rax,8); jne idir_fail
    mov %rax,rhs_idx(%rip); push %rbx; call varentry; pop %rbx; mov %rax,%r12
    cmpq $8,24(%r12); jne idir_fail
    mov 16(%r12),%r14
    push %r14; call skip; mov pos(%rip),%rax
    lea -624(%rbp),%rcx; cmp (%rcx,%rbx,8),%rax; pop %r14; jne idir_fail
    jmp idir_simple_refok
idir_simple_i64:
    mov $1,%rdi; xor %rsi,%rsi; push %rbx; call rhs_var; pop %rbx
    test %rax,%rax; jz idir_general
    push %rax; call skip; mov pos(%rip),%rax
    lea -624(%rbp),%rcx; cmp (%rcx,%rbx,8),%rax; pop %rax; jne idir_general
    mov -8(%rbp),%rcx; cmpq $1,32(%rcx,%rbx,8); je idir_simple_ok
    cmpq $13,32(%rcx,%rbx,8); je idir_simple_ok
    cmpq $0,rhs_idx(%rip); jl idir_general
    mov rhs_idx(%rip),%rax; push %rbx; call varentry; pop %rbx; mov %rax,%r12
    mov -8(%rbp),%rcx; mov 24(%r12),%rax; cmp 32(%rcx,%rbx,8),%rax; jne idir_general
    cmpq $0,280(%rcx); jne idir_simple_ok
    mov 88(%rcx,%rbx,8),%rax; cmp 40(%r12),%rax; jne idir_general
idir_simple_ok:
    lea -648(%rbp),%rcx; movq $2,(%rcx,%rbx,8)
    lea -672(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -912(%rbp),%rcx; mov rhs_idx(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    cmpq $0,rhs_idx(%rip); jl idir_next
    mov rhs_idx(%rip),%rcx
    lea rng_lo(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea -1400(%rbp),%rdx; mov %rax,(%rdx,%rbx,8)
    lea rng_hi(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea -1496(%rbp),%rdx; mov %rax,(%rdx,%rbx,8)
    lea rng_flags(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea -1592(%rbp),%rdx; mov %rax,(%rdx,%rbx,8); jmp idir_next
idir_borrow:
    incq pos(%rip); mov $9,%rdi; push %rbx; call acceptkw; pop %rbx
    lea -696(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    call peekident; test %rdx,%rdx; jz idir_fail
    push %rax; push %rdx; add %rdx,pos(%rip)
    pop %rdx; pop %rax; push %rbx; call findvaridx; pop %rbx
    cmp $0,%rax; jl idir_fail
    lea moved_flags(%rip),%rcx; cmpq $0,(%rcx,%rax,8); jne idir_fail
    lea -672(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    push %rbx; call varentry; pop %rbx; mov %rax,%r12
    call skip; mov pos(%rip),%rax
    lea -624(%rbp),%rcx; cmp (%rcx,%rbx,8),%rax; jne idir_fail
    lea -696(%rbp),%rcx; mov (%rcx,%rbx,8),%rdx
    cmpq $6,24(%r12); je idir_bstruct
    cmpq $1,24(%r12); jne idir_fail
    lea 4(%rdx),%rax; jmp idir_bchk
idir_bstruct:
    lea 11(%rdx),%rax
    mov -8(%rbp),%rcx; cmpq $0,280(%rcx); jne idir_bchk
    mov 88(%rcx,%rbx,8),%rcx; cmp 40(%r12),%rcx; jne idir_fail
idir_bchk:
    mov -8(%rbp),%rcx; cmp 32(%rcx,%rbx,8),%rax; je idir_bok
    cmpq $0,280(%rcx); je idir_fail
    cmpq $16,32(%rcx,%rbx,8); je idir_bok
    cmpq $17,32(%rcx,%rbx,8); jne idir_fail
idir_bok:
    lea -648(%rbp),%rcx; movq $1,(%rcx,%rbx,8); jmp idir_next
idir_general:
    mov -8(%rbp),%rcx; cmpq $2,32(%rcx,%rbx,8); jbe idir_gchk
    cmpq $13,32(%rcx,%rbx,8); jne idir_gref
    jmp idir_gchk # unify at assign binds/checks
idir_gref:
    cmpq $16,32(%rcx,%rbx,8); je idir_gref2
    cmpq $17,32(%rcx,%rbx,8); jne idir_fail
idir_gref2:
    jmp idir_gchk # unify at assign binds/checks
idir_gchk:
    lea -600(%rbp),%rcx; mov (%rcx,%rbx,8),%r12
    lea -624(%rbp),%rcx; mov (%rcx,%rbx,8),%r13
idir_gscan:
    cmp %r13,%r12; jae idir_gok
    movzbq (%r12),%rcx
    cmp $40,%rcx; je idir_fail; cmp $91,%rcx; je idir_fail; cmp $34,%rcx; je idir_fail
    inc %r12; jmp idir_gscan
idir_gok:
    lea -648(%rbp),%rcx; movq $4,(%rcx,%rbx,8)
idir_next: inc %rbx; jmp idir_cls
idir_unify:
    mov -8(%rbp),%rax; cmpq $0,280(%rax); je idir_shadow
    xor %rbx,%rbx
idir_uloop:
    cmp -720(%rbp),%rbx; jae idir_shadow
    lea -648(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    cmp $4,%rax; je idir_unext
    cmp $5,%rax; je idir_ustr
    cmp $6,%rax; je idir_ustr
    cmp $3,%rax; je idir_uconst
    cmp $2,%rax; je idir_usimple
    lea -672(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; call varentry; mov %rax,%r12
    lea -696(%rbp),%rcx; mov (%rcx,%rbx,8),%rdx
    cmpq $6,24(%r12); je idir_ubstruct
    lea 4(%rdx),%rdx; xor %rcx,%rcx; jmp idir_ucall
idir_ubstruct:
    lea 11(%rdx),%rdx; mov 40(%r12),%rcx; jmp idir_ucall
idir_ustr:
    mov $8,%rdx; xor %rcx,%rcx; jmp idir_ucall
idir_uconst:
    mov $1,%rdx; xor %rcx,%rcx; jmp idir_ucall
idir_usimple:
    lea -912(%rbp),%rcx; cmpq $0,(%rcx,%rbx,8); jl idir_uconst
    mov (%rcx,%rbx,8),%rax; call varentry; mov 24(%rax),%rdx; mov 40(%rax),%rcx
idir_ucall:
    mov -8(%rbp),%rax; mov 32(%rax,%rbx,8),%rdi; mov 88(%rax,%rbx,8),%rsi
    push %rbx; call unify_type; pop %rbx; test %rax,%rax; jz idir_fail
idir_unext: inc %rbx; jmp idir_uloop
idir_shadow:
    # general arg must not mention any param name (params added first)
    xor %rbx,%rbx
idir_sh1:
    cmp -720(%rbp),%rbx; jae idir_emit
    lea -648(%rbp),%rcx; cmpq $4,(%rcx,%rbx,8); jne idir_shn
    lea -600(%rbp),%rcx; mov (%rcx,%rbx,8),%r12
    lea -624(%rbp),%rcx; mov (%rcx,%rbx,8),%r13
idir_sh2:
    cmp %r13,%r12; jae idir_shn
    movzbq (%r12),%rcx; call idir_isident; test %rax,%rax; jz idir_shinc
    mov %r12,%r14
idir_sh3:
    cmp %r13,%r14; jae idir_sh4
    movzbq (%r14),%rcx; call idir_isident; test %rax,%rax; jz idir_sh4
    inc %r14; jmp idir_sh3
idir_sh4:
    xor %r15,%r15
idir_sh5:
    cmp -720(%rbp),%r15; jae idir_sh6
    mov -8(%rbp),%rcx; mov 240(%rcx,%r15,8),%rax
    mov %r14,%rdx; sub %r12,%rdx; cmp %rax,%rdx; jne idir_sh7
    mov 216(%rcx,%r15,8),%rsi; xor %rdx,%rdx
idir_sh8:
    cmp %rax,%rdx; jae idir_fail
    movzbq (%rsi,%rdx),%rcx; cmpb %cl,(%r12,%rdx); jne idir_sh7
    inc %rdx; jmp idir_sh8
idir_sh7: inc %r15; jmp idir_sh5
idir_sh6: mov %r14,%r12; jmp idir_sh2
idir_shinc: inc %r12; jmp idir_sh2
idir_shn: inc %rbx; jmp idir_sh1
idir_isident: # rcx byte -> rax
    cmp $128,%rcx; jae idir_ii1
    cmp $95,%rcx; je idir_ii1
    cmp $48,%rcx; jb idir_ii0; cmp $57,%rcx; jbe idir_ii1
    cmp $65,%rcx; jb idir_ii0; cmp $90,%rcx; jbe idir_ii1
    cmp $97,%rcx; jb idir_ii0; cmp $122,%rcx; jbe idir_ii1
idir_ii0: xor %eax,%eax; ret
idir_ii1: mov $1,%rax; ret
idir_fail:
    xor %rcx,%rcx
idir_rs: cmp $4,%rcx; jae idir_rsd
    lea idir_sv_kind(%rip),%rax; mov (%rax,%rcx,8),%rax; lea subst_kind(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea idir_sv_aux(%rip),%rax; mov (%rax,%rcx,8),%rax; lea subst_aux(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    inc %rcx; jmp idir_rs
idir_rsd:
    mov -704(%rbp),%rax; mov %rax,pos(%rip); jmp idir_normal
idir_emit:
    xor %rbx,%rbx
idir_addp:
    cmp -720(%rbp),%rbx; jae idir_alias
    call add_inline_param; lea -1784(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; jmp idir_addp
idir_alias: # hot: read-only i64 param aliases simple var arg
    xor %rbx,%rbx
idir_al_loop:
    cmp -720(%rbp),%rbx; jae idir_assign
    cmpq $0,hot_depth(%rip); je idir_al_next
    lea -648(%rbp),%rcx; cmpq $2,(%rcx,%rbx,8); jne idir_al_next
    lea -912(%rbp),%rcx; cmpq $0,(%rcx,%rbx,8); jl idir_al_next
    mov -8(%rbp),%rcx; cmpq $1,32(%rcx,%rbx,8); je idir_al_ptok
    cmpq $4,32(%rcx,%rbx,8); je idir_al_ptok
    cmpq $5,32(%rcx,%rbx,8); je idir_al_ptok
    cmpq $11,32(%rcx,%rbx,8); je idir_al_ptok
    cmpq $12,32(%rcx,%rbx,8); jne idir_al_next
idir_al_ptok:
    # no borrow arg of same var in this call
    xor %rcx,%rcx
idir_al_bchk:
    cmp -720(%rbp),%rcx; jae idir_al_scan
    lea -648(%rbp),%rdx; cmpq $1,(%rdx,%rcx,8); jne idir_al_bnext
    lea -672(%rbp),%rdx; mov (%rdx,%rcx,8),%rax
    lea -912(%rbp),%rdx; cmp (%rdx,%rbx,8),%rax; je idir_al_next
idir_al_bnext: inc %rcx; jmp idir_al_bchk
idir_al_scan:
    mov -8(%rbp),%rcx
    mov 216(%rcx,%rbx,8),%rax; mov %rax,scan_target_ptr(%rip)
    mov 240(%rcx,%rbx,8),%rax; mov %rax,scan_target_len(%rip)
    push %rbx; push pos(%rip)
    mov -8(%rbp),%rax; mov 192(%rax),%rdi; call scan_body
    pop %rax; mov %rax,pos(%rip); pop %rbx
    cmpq $0,scan_overflow(%rip); jne idir_al_next
    cmpq $0,scan_has_borrow(%rip); jne idir_al_next
    mov -8(%rbp),%rcx; cmpq $1,32(%rcx,%rbx,8); jne idir_al_refok
    cmpq $0,scan_has_unsafe(%rip); jne idir_al_next
    cmpq $0,scan_has_deref(%rip); jne idir_al_next
idir_al_refok:
    cmpq $0,scan_target_other(%rip); jne idir_al_next
    cmpq $0,scan_target_inc(%rip); jne idir_al_next
    cmpq $0,scan_target_dec(%rip); jne idir_al_next
    cmpq $0,scan_target_acc(%rip); jne idir_al_next
    # alias: param var slot = arg slot, skip assign emit
    mov -16(%rbp),%rax; add %rbx,%rax; push %rbx; call varentry; pop %rbx
    lea -672(%rbp),%rcx; mov (%rcx,%rbx,8),%rdx; mov %rdx,16(%rax)
    lea -1784(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    cmp $6,%rax; ja idir_al_set
    cmp regcount(%rip),%rax; jne idir_al_set
    decq regcount(%rip) # reclaim last allocated reg
idir_al_set:
    lea -936(%rbp),%rcx; movq $1,(%rcx,%rbx,8)
    lea -1784(%rbp),%rcx; lea -672(%rbp),%rdx
    mov (%rdx,%rbx,8),%rax; mov %rax,(%rcx,%rbx,8)
idir_al_next: inc %rbx; jmp idir_al_loop
idir_assign:
    xor %rbx,%rbx
idir_rng: # hot: param interval = arg interval (simple/const)
    cmp -720(%rbp),%rbx; jae idir_rng_done
    lea -648(%rbp),%rcx; cmpq $2,(%rcx,%rbx,8); je idir_rng_set
    cmpq $3,(%rcx,%rbx,8); jne idir_rng_next
idir_rng_set:
    mov -16(%rbp),%rdi; add %rbx,%rdi
    lea -1400(%rbp),%rcx; mov (%rcx,%rbx,8),%rsi
    lea -1496(%rbp),%rcx; mov (%rcx,%rbx,8),%rdx
    lea -1592(%rbp),%rcx; mov (%rcx,%rbx,8),%rcx
    call hot_set_param_rng
idir_rng_next: inc %rbx; jmp idir_rng
idir_rng_done:
    xor %rbx,%rbx
idir_al:
    cmp -720(%rbp),%rbx; jae idir_done
    lea -648(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    cmp $1,%rax; je idir_ab; cmp $2,%rax; je idir_as
    cmp $3,%rax; je idir_ac; cmp $5,%rax; je idir_astr
    cmp $6,%rax; je idir_astrvar; jmp idir_ag
idir_astr:
    lea -600(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; mov %rax,pos(%rip)
    call skip; push %rbx; call parse_string; pop %rbx
    mov -16(%rbp),%rdi; add %rbx,%rdi
    mov expr_lo(%rip),%rsi; mov expr_hi(%rip),%rdx; mov expr_flags(%rip),%rcx
    push %rbx; call hot_set_param_rng; pop %rbx
    lea -1784(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    mov $8,%rcx; xor %rdi,%rdi; push %rbx; call emit_store_typed; pop %rbx
    jmp idir_an
idir_astrvar:
    lea -672(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    push %rbx; call emit_load2; pop %rbx
    lea -1784(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    mov $8,%rcx; xor %rdi,%rdi; push %rbx; call emit_store_typed; pop %rbx
    jmp idir_an
idir_as:
    lea -936(%rbp),%rcx; cmpq $0,(%rcx,%rbx,8); jne idir_an
    lea -672(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    cmp $5000,%rax; jb idir_as_gpr; cmp $5007,%rax; ja idir_as_gpr
    # src xmm: dst xmm movsd, else movq to rax then store
    lea -1784(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    cmp $5000,%rax; jb idir_as_x2g; cmp $5007,%rax; ja idir_as_x2g
    lea s_movsd(%rip),%rsi; call emits
    lea -672(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; sub $4992,%rax; call emit_xmm_reg
    lea s_comma(%rip),%rsi; call emits
    lea -1784(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; sub $4992,%rax; call emit_xmm_reg
    lea s_nl(%rip),%rsi; call emits; jmp idir_an
idir_as_x2g:
    lea -672(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; sub $4992,%rax
    push %rbx; call emit_movq_xmm_rax; pop %rbx
    lea -1784(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    push %rbx; call emit_var_store; pop %rbx; jmp idir_an
idir_as_gpr:
    lea -1784(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    cmp $5000,%rax; jb idir_as_plain; cmp $5007,%rax; ja idir_as_plain
    lea s_movq(%rip),%rsi; call emits
    lea -672(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; call emit_var_operand
    lea s_comma(%rip),%rsi; call emits
    lea -1784(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; sub $4992,%rax; call emit_xmm_reg
    lea s_nl(%rip),%rsi; call emits; jmp idir_an
idir_as_plain:
    mov -8(%rbp),%rcx; cmpq $23,32(%rcx,%rbx,8); jne idir_as_plain1
    lea -672(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    push %rbx; call emit_load2; pop %rbx
    lea -1784(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    mov $23,%rcx; mov -8(%rbp),%rdx; mov 88(%rdx,%rbx,8),%rdi
    push %rbx; call emit_store_typed; pop %rbx; jmp idir_an
idir_as_plain1:
    lea s_mov(%rip),%rsi; call emits
    lea -672(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; call emit_var_operand
    lea -1784(%rbp),%rcx; cmpq $6,(%rcx,%rbx,8); ja idir_as2
    lea s_comma(%rip),%rsi; call emits
    lea -1784(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; call emit_var_operand
    lea s_nl(%rip),%rsi; call emits; jmp idir_an
idir_as2:
    lea s_comma_rax(%rip),%rsi; call emits
    lea -1784(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    push %rbx; call emit_var_store; pop %rbx; jmp idir_an
idir_ac:
    lea -672(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    mov %rax,%rcx; cltq; cmp %rcx,%rax; je idir_ac2
    lea -1784(%rbp),%rcx; cmpq $6,(%rcx,%rbx,8); ja idir_ac3
    lea s_movabs_pre(%rip),%rsi; call emits; jmp idir_ac4
idir_ac3:
    lea s_movimm_rcx(%rip),%rsi; call emits
    lea -672(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; call emit_snum
    lea s_immend_rcx(%rip),%rsi; call emits
    lea s_mov_rcx_pre(%rip),%rsi; call emits; jmp idir_ac5
idir_ac2:
    lea -1784(%rbp),%rcx; cmpq $6,(%rcx,%rbx,8); ja idir_ac6
    lea s_movimm(%rip),%rsi; call emits; jmp idir_ac4
idir_ac6:
    lea s_movqimm(%rip),%rsi; call emits
idir_ac4:
    lea -672(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; call emit_snum
    lea s_comma(%rip),%rsi; call emits
idir_ac5:
    lea -1784(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; call emit_var_operand
    lea s_nl(%rip),%rsi; call emits; jmp idir_an
idir_ag:
    lea -600(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; mov %rax,pos(%rip)
    call inline_arg_hint
    push %rbx; call parse_expr; pop %rbx
    mov -16(%rbp),%rdi; add %rbx,%rdi
    mov expr_lo(%rip),%rsi; mov expr_hi(%rip),%rdx; mov expr_flags(%rip),%rcx
    call hot_set_param_rng
    call inline_arg_check
    # param added before generic unify; refresh var type/aux
    mov -8(%rbp),%rcx; cmpq $0,280(%rcx); je idir_agk0
    mov 32(%rcx,%rbx,8),%rdi; mov 88(%rcx,%rbx,8),%rsi
    push %rbx; call subst_type; pop %rbx
    push %rax; push %rdx
    mov -16(%rbp),%rax; add %rbx,%rax; push %rbx; call varentry; pop %rbx
    pop %rdx; mov %rdx,40(%rax); pop %rdx; mov %rdx,24(%rax)
idir_agk0:
    cmpq $5,expr_type(%rip); je idir_agk; cmpq $12,expr_type(%rip); jne idir_ags
idir_agk:
    lea -1880(%rbp),%rcx; mov expr_target(%rip),%rax; mov %rax,(%rcx,%rbx,8)
idir_ags:
    lea -1784(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    push %rbx; call emit_var_store; pop %rbx; jmp idir_an
idir_ab:
    lea -672(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    push %rbx; call check_not_moved; pop %rbx
    lea -672(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    push %rbx; call mark_dirty_idx; pop %rbx
    lea -696(%rbp),%rcx; mov (%rcx,%rbx,8),%rcx
    and $1,%rcx; inc %rcx; mov %rcx,bc_action(%rip)
    lea -672(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    push %rbx; call nll_release; pop %rbx
    movq $0,bc_action(%rip)
    lea -672(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    push %rbx; call varentry; pop %rbx; mov %rax,%r12
    lea -696(%rbp),%rcx; mov (%rcx,%rbx,8),%rdx
    test %rdx,%rdx; jz idir_absh
    cmpq $0,32(%r12); je die_mut
    cmpq $0,48(%r12); jne die_borrow; cmpq $0,56(%r12); jne die_borrow
    movq $1,56(%r12)
    lea -1880(%rbp),%rcx; lea -672(%rbp),%rax; mov (%rax,%rbx,8),%rax
    mov %rax,(%rcx,%rbx,8); jmp idir_abreg
idir_absh:
    cmpq $0,56(%r12); jne die_borrow; incq 48(%r12)
idir_abreg:
    mov callborrow_count(%rip),%rcx; cmp $64,%rcx; jae die
    lea callborrows(%rip),%rax; lea -672(%rbp),%rdx; mov (%rdx,%rbx,8),%rdx
    mov %rdx,(%rax,%rcx,8)
    lea callborrow_mut(%rip),%rax; lea -696(%rbp),%rdx; mov (%rdx,%rbx,8),%rdx
    mov %rdx,(%rax,%rcx,8); incq callborrow_count(%rip)
    movq $1,force_frame(%rip); call clear_const
    cmpq $6,24(%r12); je idir_abst
    mov 16(%r12),%rax; cmp $5000,%rax; jb idir_abg; cmp $5007,%rax; ja idir_abg
    mov nextslot(%rip),%rcx; cmp $7,%rcx; jae idir_abx1; mov $7,%rcx
idir_abx1:
    mov %rcx,16(%r12); lea 1(%rcx),%rdx; mov %rdx,nextslot(%rip)
    cmp maxslot(%rip),%rcx; jbe idir_abx2; mov %rcx,maxslot(%rip)
idir_abx2:
    push %rcx; push %rax; lea s_movq(%rip),%rsi; call emits
    pop %rax; sub $4992,%rax; call emit_xmm_reg
    lea s_comma_minus(%rip),%rsi; call emits
    pop %rax; inc %rax; imul $8,%rax; call emitnum
    lea s_rbp_nl(%rip),%rsi; call emits
    mov 16(%r12),%rax; jmp idir_ablea
idir_abg: cmp $6,%rax; ja idir_ablea
    mov %rax,%rcx; mov borrowed_bitmap(%rip),%rdx
    bt %rcx,%rdx; jc idir_ablea2
    bts %rcx,%rdx; mov %rdx,borrowed_bitmap(%rip)
    mov nextslot(%rip),%rcx; cmp $7,%rcx; jae idir_abd1; mov $7,%rcx
idir_abd1:
    mov %rcx,16(%r12); lea 1(%rcx),%rdx; mov %rdx,nextslot(%rip)
    cmp maxslot(%rip),%rcx; jbe idir_abd2; mov %rcx,maxslot(%rip)
idir_abd2:
    push %rcx; push %rax; lea s_mov(%rip),%rsi; call emits
    pop %rax; call emit_var_operand
    lea s_comma_minus(%rip),%rsi; call emits
    pop %rax; inc %rax; imul $8,%rax; call emitnum
    lea s_rbp_nl(%rip),%rsi; call emits
    mov 16(%r12),%rax; jmp idir_ablea
idir_ablea2:
    mov 16(%r12),%rax; jmp idir_ablea
idir_abst:
    mov 40(%r12),%rdi; mov 16(%r12),%rax; xor %rsi,%rsi
    push %rbx; call struct_field_slot; pop %rbx
idir_ablea:
    push %rax; lea s_lea_minus(%rip),%rsi; call emits; pop %rax
    inc %rax; imul $8,%rax; call emitnum
    lea -1784(%rbp),%rcx; cmpq $6,(%rcx,%rbx,8); ja idir_ablea3
    lea s_rbp_comma(%rip),%rsi; call emits
    lea -1784(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; call emit_var_operand
    lea s_nl(%rip),%rsi; call emits; jmp idir_an
idir_ablea3:
    lea s_rbp_rax(%rip),%rsi; call emits
    lea -1784(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    push %rbx; call emit_var_store; pop %rbx
idir_an:
    lea -648(%rbp),%rcx; cmpq $2,(%rcx,%rbx,8); jne idir_an2
    lea -912(%rbp),%rcx; mov (%rcx,%rbx,8),%rdi; call pin_push
idir_an2: inc %rbx; jmp idir_al
idir_done:
    mov -712(%rbp),%rax; inc %rax; mov %rax,pos(%rip); jmp 20f
do_inline_call: # name ptr/len on stack, '(' consumed
    call fdest_push_clear
    push %rbp; mov %rsp,%rbp; sub $2200,%rsp; push %rbx
    push pin_count(%rip)
    mov 16(%rbp),%rax; mov 8(%rbp),%rdx; call find_fn
    mov %rax,-1088(%rbp)
    imul $384,%rax; lea fns(%rip),%rcx; add %rcx,%rax; mov %rax,-8(%rbp)
    mov srcbase(%rip),%rax; mov %rax,-1096(%rbp)
    mov endp(%rip),%rax; mov %rax,-1104(%rbp)
    mov arena_origin(%rip),%rax; mov %rax,-1112(%rbp)
    mov tr_ctx_kind(%rip),%rax; mov %rax,-1120(%rbp)
    mov tr_ctx_aux(%rip),%rax; mov %rax,-1128(%rbp)
    mov tr_ctx_trait(%rip),%rax; mov %rax,-1136(%rbp)
    mov subst_self_kind(%rip),%rax; mov %rax,-1144(%rbp)
    mov subst_self_aux(%rip),%rax; mov %rax,-1152(%rbp)
    mov lang_dc_depth(%rip),%rax; mov %rax,-1160(%rbp)
    mov varcount(%rip),%rax; mov %rax,-16(%rbp)
    mov xmmcount(%rip),%rax; mov %rax,-1160(%rbp)
    mov fborrow_count(%rip),%rax; mov %rax,-1168(%rbp)
    mov fborrow_overflow(%rip),%rax; mov %rax,-1176(%rbp)
    # append callee borrowed/method names so inline f64 params/locals demote
    mov pos(%rip),%rax; mov %rax,-1184(%rbp)
    mov srcbase(%rip),%rax; mov %rax,-1192(%rbp)
    mov endp(%rip),%rax; mov %rax,-1200(%rbp)
    mov arena_origin(%rip),%rax; mov %rax,-1208(%rbp)
    lea fn_srcbase(%rip),%rax; mov -1088(%rbp),%rcx
    mov (%rax,%rcx,8),%rax; test %rax,%rax; jz 9681f
    mov %rax,srcbase(%rip)
    lea fn_endp(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,endp(%rip)
    lea fn_origin(%rip),%rax; mov (%rax,%rcx,8),%rax
    mov %rax,arena_origin(%rip)
9681: mov -8(%rbp),%rax; mov 192(%rax),%rax; mov %rax,pos(%rip)
    call fborrow_scan_fn
    mov -1184(%rbp),%rax; mov %rax,pos(%rip)
    mov -1192(%rbp),%rax; mov %rax,srcbase(%rip)
    mov -1200(%rbp),%rax; mov %rax,endp(%rip)
    mov -1208(%rbp),%rax; mov %rax,arena_origin(%rip)
    mov regcount(%rip),%rax; mov %rax,-184(%rbp)
    mov nextslot(%rip),%rax; mov %rax,-192(%rbp)
    mov ret_label(%rip),%rax; mov %rax,-24(%rbp)
    mov ret_prefix(%rip),%rax; mov %rax,-152(%rbp)
    mov fn_ret_type(%rip),%rax; mov %rax,-32(%rbp)
    mov fn_ret_aux(%rip),%rax; mov %rax,-40(%rbp)
    mov cond_label(%rip),%rax; mov %rax,-64(%rbp)
    mov cond_prefix(%rip),%rax; mov %rax,-72(%rbp)
    mov cond_armed(%rip),%rax; mov %rax,-80(%rbp)
    mov cond_done(%rip),%rax; mov %rax,-88(%rbp)
    mov temp_depth(%rip),%rax; mov %rax,-96(%rbp)
    mov borrow_mode(%rip),%rax; mov %rax,-104(%rbp)
    mov callborrow_count(%rip),%rax; mov %rax,-512(%rbp)
    xor %rcx,%rcx
9682: cmp $12,%rcx; jae 9683f
    lea -1880(%rbp),%rax; movq $-1,(%rax,%rcx,8); inc %rcx; jmp 9682b
9683:
    movq $1,borrow_mode(%rip)
    mov let_type(%rip),%rax; mov %rax,-112(%rbp)
    mov let_arrlen(%rip),%rax; mov %rax,-120(%rbp)
    mov let_aux(%rip),%rax; mov %rax,-128(%rbp)
    mov ctor_type(%rip),%rax; mov %rax,-136(%rbp)
    mov ctor_tag(%rip),%rax; mov %rax,-144(%rbp)
    mov cond_positive(%rip),%rax; mov %rax,-200(%rbp)
    mov cmov_active(%rip),%rax; mov %rax,-208(%rbp)
    mov cmov_dst(%rip),%rax; mov %rax,-216(%rbp)
    mov cmov_kind(%rip),%rax; mov %rax,-224(%rbp)
    mov cmov_val(%rip),%rax; mov %rax,-232(%rbp)
    mov cmov_end(%rip),%rax; mov %rax,-240(%rbp)
    mov cmov_idx(%rip),%rax; mov %rax,-248(%rbp)
    mov cmov_rhs_idx(%rip),%rax; mov %rax,-256(%rbp)
    mov unsafe_depth(%rip),%rax; mov %rax,-264(%rbp)
    mov hint_kind(%rip),%rax; mov %rax,-272(%rbp)
    mov hint_aux(%rip),%rax; mov %rax,-280(%rbp)
    # HB1: resolve the expected-type hint in the caller's subst
    # context (e.g. Bag<K> inside generic bag_new<K> instantiated
    # at i64) before callee subst slots replace it; label 20
    # unifies the callee return pattern against it.
    mov -8(%rbp),%rax; cmpq $0,280(%rax); je hb1_hint_done
    cmpq $0,-272(%rbp); je hb1_hint_done
    mov -272(%rbp),%rdi; mov -280(%rbp),%rsi; call subst_type
    mov %rax,-272(%rbp); mov %rdx,-280(%rbp)
hb1_hint_done:
    mov cur_sret_size(%rip),%rax; mov %rax,-288(%rbp)
    mov cur_sret_slot(%rip),%rax; mov %rax,-296(%rbp)
    mov gp_n(%rip),%rax; mov %rax,-304(%rbp)
    mov gp_concrete(%rip),%rax; mov %rax,-312(%rbp)
    mov subst_n(%rip),%rax; mov %rax,-384(%rbp)
    mov defer_count(%rip),%rax; mov %rax,-480(%rbp)
    mov defer_base(%rip),%rax; mov %rax,-488(%rbp)
    mov loop_id(%rip),%rax; mov %rax,-552(%rbp)
    mov loop_rotate(%rip),%rax; mov %rax,-560(%rbp)
    mov loop_defer_base(%rip),%rax; mov %rax,-568(%rbp)
    mov loop_cont_used(%rip),%rax; mov %rax,-576(%rbp)
    mov fn_body_end(%rip),%rax; mov %rax,-496(%rbp)
    mov cur_param_count(%rip),%rax; mov %rax,-504(%rbp)
    mov hot_depth(%rip),%rax; mov %rax,-544(%rbp)
    mov -8(%rbp),%rax; cmpq $2,208(%rax); jne 968f
    incq hot_depth(%rip)
968:
    xor %rbx,%rbx
971: cmp $4,%rbx; jae 972f
    lea gp_ptrs(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    lea -344(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    lea gp_lens(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    lea -376(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    lea subst_kind(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    lea -416(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    lea subst_aux(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    lea -448(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; jmp 971b
972: mov -8(%rbp),%rax; cmpq $0,280(%rax); je 973f
    cmpq $0,gen_explicit(%rip); je 974f
    mov 280(%rax),%rax; mov %rax,subst_n(%rip)
    sub exp_offset(%rip),%rax; cmp exp_n(%rip),%rax; jne die_type
    xor %rbx,%rbx
exp_subst_loop: cmp exp_n(%rip),%rbx; jae exp_subst_done
    lea exp_kind(%rip),%rcx; mov (%rcx,%rbx,8),%rdi
    lea exp_aux(%rip),%rcx; mov (%rcx,%rbx,8),%rsi
    push %rbx; call subst_type; pop %rbx
    lea exp_kind(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea exp_aux(%rip),%rcx; mov %rdx,(%rcx,%rbx,8)
    inc %rbx; jmp exp_subst_loop
exp_subst_done:
    xor %rbx,%rbx
978: cmp $4,%rbx; jae 979f
    lea subst_kind(%rip),%rcx; movq $0,(%rcx,%rbx,8)
    lea subst_aux(%rip),%rcx; movq $0,(%rcx,%rbx,8)
    inc %rbx; jmp 978b
979: xor %rbx,%rbx
975: cmp exp_n(%rip),%rbx; jae 973f
    lea exp_kind(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    cmp $1,%rax; je 976f; cmp $2,%rax; je 976f; cmp $8,%rax; je 976f
    cmp $28,%rax; je 976f; cmp $6,%rax; je 976f; cmp $7,%rax; je 976f
    cmp $33,%rax; je 976f; cmp $36,%rax; je 976f; cmp $37,%rax; je 976f
    cmp $50,%rax; je 976f
    push %rax; call is_ref_type; test %rax,%rax; pop %rax; jz die_type
976: mov %rbx,%rcx; add exp_offset(%rip),%rcx
    lea subst_kind(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea exp_aux(%rip),%rdx; mov (%rdx,%rbx,8),%rax
    lea subst_aux(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    inc %rbx; jmp 975b
974: mov -8(%rbp),%rax; mov 280(%rax),%rax; mov %rax,subst_n(%rip)
    xor %rbx,%rbx
977: cmp $4,%rbx; jae 973f
    lea subst_kind(%rip),%rcx; movq $0,(%rcx,%rbx,8)
    lea subst_aux(%rip),%rcx; movq $0,(%rcx,%rbx,8)
    inc %rbx; jmp 977b
973: movq $0,gen_explicit(%rip); movq $0,exp_offset(%rip)
    movq $0,cond_positive(%rip); movq $0,cmov_active(%rip)
    # r15 holds a live LHS only when temp_depth>0; else skip push/pop
    cmpq $0,temp_depth(%rip); je 97f
    lea s_push_r15(%rip),%rsi; call emits
97:
    movq $1,temp_used(%rip); movq $0,temp_depth(%rip)
    mov -8(%rbp),%rax; cmpq $0,24(%rax); je 10f
    cmpq $1,24(%rax); je 11f
    jmp idir_try
idir_normal:
    xor %rbx,%rbx
1:  mov -8(%rbp),%rax; cmp 24(%rax),%rbx; jae 2f
    call inline_arg_hint
    push %rbx; mov $44,%rdi; call bare_var_ahead; pop %rbx
    cmp $0,%rax; jge idir_bare
    push %rbx; mov $41,%rdi; call bare_var_ahead; pop %rbx
    cmp $0,%rax; jge idir_bare
    push %rbx; call paren_bare_ahead; pop %rbx
idir_bare:
    lea -1688(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    push %rbx; call parse_expr; pop %rbx
    lea -1688(%rbp),%rcx; mov (%rcx,%rbx,8),%rdi; call pin_push
    lea -1400(%rbp),%rcx; mov expr_lo(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    lea -1496(%rbp),%rcx; mov expr_hi(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    lea -1592(%rbp),%rcx; mov expr_flags(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    call inline_arg_check
    cmpq $5,expr_type(%rip); je 13f; cmpq $12,expr_type(%rip); jne 14f
13: lea -1880(%rbp),%rcx; mov expr_target(%rip),%rax; mov %rax,(%rcx,%rbx,8)
14: lea s_push(%rip),%rsi; call emits
    call inline_param_is_str; test %rax,%rax; jz 12f
    lea s_push_rdx(%rip),%rsi; call emits
12: inc %rbx; mov -8(%rbp),%rax; cmp 24(%rax),%rbx; jae 1b
    push %rbx; mov $44,%rdi; call expectc; pop %rbx; jmp 1b
2:  mov $41,%rdi; call expectc; xor %rbx,%rbx
3:  mov -8(%rbp),%rax; cmp 24(%rax),%rbx; jae 4f
    call add_inline_param; lea -1784(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; jmp 3b
4:  xor %rbx,%rbx
411: mov -8(%rbp),%rax; cmp 24(%rax),%rbx; jae 412f
    mov -16(%rbp),%rdi; add %rbx,%rdi
    lea -1400(%rbp),%rcx; mov (%rcx,%rbx,8),%rsi
    lea -1496(%rbp),%rcx; mov (%rcx,%rbx,8),%rdx
    lea -1592(%rbp),%rcx; mov (%rcx,%rbx,8),%rcx
    call hot_set_param_rng; inc %rbx; jmp 411b
412: mov -8(%rbp),%rax; mov 24(%rax),%rbx
41: test %rbx,%rbx; jz 20f; dec %rbx
    call inline_param_is_str; test %rax,%rax; jnz 42f
    lea -1784(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    cmp $6,%rax; ja 43f
    push %rax; lea s_pop_pre(%rip),%rsi; call emits; pop %rax
    call emit_var_operand; lea s_nl(%rip),%rsi; call emits; jmp 41b
43: lea s_pop_rax(%rip),%rsi; call emits
    lea -1784(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; push %rbx; call emit_var_store; pop %rbx
    jmp 41b
42: # &str inline param: pop len, pop ptr, store both words
    lea s_pop_rdx(%rip),%rsi; call emits
    lea s_pop_rax(%rip),%rsi; call emits
    lea -1784(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    push %rbx; mov $8,%rcx; xor %rdi,%rdi; call emit_store_typed; pop %rbx
    jmp 41b
10: mov $41,%rdi; call expectc; jmp 20f
11: mov -8(%rbp),%rax; cmpq $0,280(%rax); je 110f
    cmpq $1,subst_kind(%rip); jne 111f
    cmpq $13,32(%rax); je 110f; cmpq $1,32(%rax); jne 111f
110: mov -8(%rbp),%rax; cmpq $1,32(%rax); je 1120f
    cmpq $13,32(%rax); jne 111f
1120:
    push pos(%rip)
    movq $1,simple_scan_only(%rip); xor %rdi,%rdi; call try_simple_arg
    movq $0,simple_scan_only(%rip); test %rax,%rax; jz 112f
    cmpq $6,regcount(%rip); jb 113f
    cmpq $1,simple_kind(%rip); jne 114f
    cmpq $6,simple_val(%rip); ja 112f
114: cmpq $3,simple_kind(%rip); je 112f
    cmpq $2,simple_kind(%rip); jne 113f
    mov simple_val(%rip),%rax; cltq; cmp simple_val(%rip),%rax; jne 112f
113: add $8,%rsp
    xor %rbx,%rbx; call add_inline_param; call emit_simple_to_slot
    cmpq $2,simple_kind(%rip); jne 1141f
    mov -16(%rbp),%rdi; mov simple_val(%rip),%rsi; mov %rsi,%rdx; mov $3,%rcx
    call hot_set_param_rng; jmp 118f
1141: mov simple_val(%rip),%rax; call idx_of_i64_slot
    cmp $0,%rax; jl 118f
    mov %rax,%rcx
    lea rng_lo(%rip),%rax; mov (%rax,%rcx,8),%rsi
    lea rng_hi(%rip),%rax; mov (%rax,%rcx,8),%rdx
    lea rng_flags(%rip),%rax; mov (%rax,%rcx,8),%rcx
    cmpq $3,simple_kind(%rip); jne 1142f
    add simple_disp(%rip),%rsi; add simple_disp(%rip),%rdx
1142: mov -16(%rbp),%rdi; call hot_set_param_rng
118:
    mov $41,%rdi; call expectc; jmp 20f
112: pop %rax; mov %rax,pos(%rip)
111: xor %rbx,%rbx; call inline_arg_hint; call parse_expr
    mov -16(%rbp),%rdi
    mov expr_lo(%rip),%rsi; mov expr_hi(%rip),%rdx; mov expr_flags(%rip),%rcx
    call hot_set_param_rng
    xor %rbx,%rbx; call inline_arg_check
    cmpq $5,expr_type(%rip); je 116f; cmpq $12,expr_type(%rip); jne 117f
116: mov expr_target(%rip),%rax; mov %rax,-520(%rbp)
117: mov $41,%rdi; call expectc; xor %rbx,%rbx
    call add_inline_param
    push %rax; xor %rbx,%rbx; call inline_param_is_str
    test %rax,%rax; pop %rax; jnz 115f
    call emit_var_store; jmp 20f
115: mov $8,%rcx; xor %rdi,%rdi; call emit_store_typed
20: mov pos(%rip),%rax; mov %rax,-48(%rbp)
    mov -8(%rbp),%rax; cmpq $0,280(%rax); je 201f
    # HB1: return-position inference. Unify the return-type
    # pattern with the expected type (let annotation / enclosing
    # return type) to fill subst slots the arguments did not.
    # Failure is ignored here: a conflicting argument inference
    # is reported by the ordinary type check at the use site,
    # and a still-empty slot dies die_infer below.
    cmpq $0,-272(%rbp); je hb1_unify_done
    mov -8(%rbp),%rax; mov 16(%rax),%rdi; mov 80(%rax),%rsi
    mov -272(%rbp),%rdx; mov -280(%rbp),%rcx; call unify_type
hb1_unify_done:
    xor %rbx,%rbx
202: cmp subst_n(%rip),%rbx; jae 203f
    lea subst_kind(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    cmp $0,%rax; je die_infer
    cmp $1,%rax; je 204f; cmp $2,%rax; je 204f; cmp $8,%rax; je 204f
    cmp $28,%rax; je 204f; cmp $33,%rax; je 204f; cmp $13,%rax; je 204f
    cmp $36,%rax; je 204f; cmp $37,%rax; je 204f
    cmp $50,%rax; je 204f
    cmp $6,%rax; je 2020f; cmp $7,%rax; je 2020f
    push %rax; call is_ref_type; test %rax,%rax; pop %rax; jnz 204f
    jmp die_type
2020:
    xor %rcx,%rcx
2021: mov -8(%rbp),%rax; cmp 24(%rax),%rcx; jae 204f
    push %rcx; push %rbx; mov -8(%rbp),%rdi; mov %rcx,%rsi; call ffi_ptype
    pop %rbx; pop %rcx; cmp $13,%rax; jne 2022f
    push %rcx; push %rbx; mov -8(%rbp),%rdi; mov %rcx,%rsi; call ffi_paux
    pop %rbx; pop %rcx; cmp %rbx,%rax; je die_type
2022: inc %rcx; jmp 2021b
204: inc %rbx; jmp 202b
203: mov -8(%rbp),%rax; mov %rax,tr_bound_entry(%rip); call tr_check_bounds
    mov -8(%rbp),%rax; mov (%rax),%rdi; mov 8(%rax),%rsi
    lea lang_n_pingetmut(%rip),%rdx; call lang_name3
    test %rax,%rax; jz 2031f
    mov subst_kind(%rip),%rdi; mov subst_aux(%rip),%rsi
    mov $3,%rdx; xor %rcx,%rcx; call lang_type_auto
    test %rax,%rax; jz die_pin
2031: mov -8(%rbp),%rax; mov 16(%rax),%rdi; mov 80(%rax),%rsi
    call subst_type; mov %rax,-464(%rbp); mov %rdx,-472(%rbp); jmp 205f
201: mov -8(%rbp),%rax; mov 16(%rax),%rax; mov %rax,-464(%rbp)
    mov -8(%rbp),%rax; mov 80(%rax),%rax; mov %rax,-472(%rbp)
205: incq labelctr(%rip); mov labelctr(%rip),%rax; mov %rax,-56(%rbp)
    mov %rax,ret_label(%rip); lea s_Liret(%rip),%rax; mov %rax,ret_prefix(%rip)
    mov -464(%rbp),%rax; mov %rax,fn_ret_type(%rip)
    mov -472(%rbp),%rax; mov %rax,fn_ret_aux(%rip); incq inline_active(%rip)
    movq $0,hint_kind(%rip); movq $0,cur_sret_size(%rip)
    mov -8(%rbp),%rax; cmpq $0,280(%rax); je 206f
    mov 280(%rax),%rax; mov %rax,gp_n(%rip); movq $1,gp_concrete(%rip)
    mov -8(%rbp),%rax; mov 288(%rax),%rcx; lea gp_ptrs(%rip),%rdx; mov %rcx,(%rdx)
    mov 296(%rax),%rcx; lea gp_lens(%rip),%rdx; mov %rcx,(%rdx)
    mov 304(%rax),%rcx; lea gp_ptrs(%rip),%rdx; mov %rcx,8(%rdx)
    mov 312(%rax),%rcx; lea gp_lens(%rip),%rdx; mov %rcx,8(%rdx); jmp 207f
206: movq $0,gp_n(%rip); movq $0,gp_concrete(%rip)
207:
    lea fn_ctx_kind(%rip),%rax; mov -1088(%rbp),%rcx
    mov (%rax,%rcx,8),%rax; mov %rax,tr_ctx_kind(%rip)
    lea fn_ctx_aux(%rip),%rax; mov (%rax,%rcx,8),%rax
    mov %rax,tr_ctx_aux(%rip)
    lea fn_ctx_trait(%rip),%rax; mov (%rax,%rcx,8),%rax
    mov %rax,tr_ctx_trait(%rip)
    mov tr_ctx_kind(%rip),%rax; mov %rax,subst_self_kind(%rip)
    mov tr_ctx_aux(%rip),%rax; mov %rax,subst_self_aux(%rip)
    lea fn_srcbase(%rip),%rax; mov -1088(%rbp),%rcx
    mov (%rax,%rcx,8),%rax; test %rax,%rax; jz 2071f
    mov %rax,srcbase(%rip)
    lea fn_endp(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,endp(%rip)
    lea fn_origin(%rip),%rax; mov (%rax,%rcx,8),%rax
    mov %rax,arena_origin(%rip)
2071:
    mov -8(%rbp),%rax; mov 272(%rax),%rax; mov %rax,unsafe_depth(%rip)
    mov defer_count(%rip),%rax; mov %rax,defer_base(%rip)
    movq $0,loop_id(%rip)
    mov -8(%rbp),%rax; mov 24(%rax),%rax; mov %rax,cur_param_count(%rip)
    mov -8(%rbp),%rax; mov 192(%rax),%rcx; add 200(%rax),%rcx
    mov %rcx,fn_body_end(%rip)
    mov -8(%rbp),%rax; mov 192(%rax),%rax; mov %rax,pos(%rip)
    call parse_block
    mov -1096(%rbp),%rax; mov %rax,srcbase(%rip)
    mov -1104(%rbp),%rax; mov %rax,endp(%rip)
    mov -1112(%rbp),%rax; mov %rax,arena_origin(%rip)
    mov -1120(%rbp),%rax; mov %rax,tr_ctx_kind(%rip)
    mov -1128(%rbp),%rax; mov %rax,tr_ctx_aux(%rip)
    mov -1136(%rbp),%rax; mov %rax,tr_ctx_trait(%rip)
    mov -1144(%rbp),%rax; mov %rax,subst_self_kind(%rip)
    mov -1152(%rbp),%rax; mov %rax,subst_self_aux(%rip)
    mov -480(%rbp),%rax; mov %rax,defer_count(%rip)
    mov -488(%rbp),%rax; mov %rax,defer_base(%rip)
    mov -552(%rbp),%rax; mov %rax,loop_id(%rip)
    mov -560(%rbp),%rax; mov %rax,loop_rotate(%rip)
    mov -568(%rbp),%rax; mov %rax,loop_defer_base(%rip)
    mov -576(%rbp),%rax; mov %rax,loop_cont_used(%rip)
    mov -496(%rbp),%rax; mov %rax,fn_body_end(%rip)
    mov -504(%rbp),%rax; mov %rax,cur_param_count(%rip)
    mov -1160(%rbp),%rax; mov %rax,lang_dc_depth(%rip)
    mov -264(%rbp),%rax; mov %rax,unsafe_depth(%rip)
    mov -48(%rbp),%rax; mov %rax,pos(%rip); decq inline_active(%rip)
    mov -24(%rbp),%rax; mov %rax,ret_label(%rip)
    mov -152(%rbp),%rax; mov %rax,ret_prefix(%rip)
    mov -32(%rbp),%rax; mov %rax,fn_ret_type(%rip)
    mov -40(%rbp),%rax; mov %rax,fn_ret_aux(%rip)
    mov -64(%rbp),%rax; mov %rax,cond_label(%rip)
    mov -72(%rbp),%rax; mov %rax,cond_prefix(%rip)
    mov -80(%rbp),%rax; mov %rax,cond_armed(%rip)
    mov -88(%rbp),%rax; mov %rax,cond_done(%rip)
    mov -96(%rbp),%rax; mov %rax,temp_depth(%rip)
    mov -104(%rbp),%rax; mov %rax,borrow_mode(%rip)
    mov -112(%rbp),%rax; mov %rax,let_type(%rip)
    mov -120(%rbp),%rax; mov %rax,let_arrlen(%rip)
    mov -128(%rbp),%rax; mov %rax,let_aux(%rip)
    mov -136(%rbp),%rax; mov %rax,ctor_type(%rip)
    mov -144(%rbp),%rax; mov %rax,ctor_tag(%rip)
    mov -200(%rbp),%rax; mov %rax,cond_positive(%rip)
    mov -208(%rbp),%rax; mov %rax,cmov_active(%rip)
    mov -216(%rbp),%rax; mov %rax,cmov_dst(%rip)
    mov -224(%rbp),%rax; mov %rax,cmov_kind(%rip)
    mov -232(%rbp),%rax; mov %rax,cmov_val(%rip)
    mov -240(%rbp),%rax; mov %rax,cmov_end(%rip)
    mov -248(%rbp),%rax; mov %rax,cmov_idx(%rip)
    mov -256(%rbp),%rax; mov %rax,cmov_rhs_idx(%rip)
    mov -272(%rbp),%rax; mov %rax,hint_kind(%rip)
    mov -280(%rbp),%rax; mov %rax,hint_aux(%rip)
    mov -288(%rbp),%rax; mov %rax,cur_sret_size(%rip)
    mov -296(%rbp),%rax; mov %rax,cur_sret_slot(%rip)
    mov -304(%rbp),%rax; mov %rax,gp_n(%rip)
    mov -312(%rbp),%rax; mov %rax,gp_concrete(%rip)
    mov -384(%rbp),%rax; mov %rax,subst_n(%rip)
    xor %rbx,%rbx
981: cmp $4,%rbx; jae 982f
    lea -344(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    lea gp_ptrs(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -376(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    lea gp_lens(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -416(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    lea subst_kind(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -448(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    lea subst_aux(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; jmp 981b
982: call truncate_ret_jmp; test %rax,%rax; jnz 61f
    lea s_xor_eax(%rip),%rsi; call emits
    cmpq $9,-464(%rbp); je 983f
    cmpq $10,-464(%rbp); je 983f
    cmpq $7,-464(%rbp); jne 61f
    lea s_xor_edx(%rip),%rsi; call emits; jmp 984f
983: lea s_a_mov1_rdx(%rip),%rsi; call emits
984: # tagged size>2 fallthrough: %rax must be a zero payload ptr
    mov -464(%rbp),%rax; mov -472(%rbp),%rdi; call type_size
    cmp $2,%rax; jbe 61f; dec %rax; push %rax
    mov %rax,%rdi; call alloc_temp; pop %rcx
    add %rcx,%rax; dec %rax; push %rax; push %rcx
985: test %rcx,%rcx; jz 986f; dec %rcx
    lea s_movq0(%rip),%rsi; call emits
    mov 8(%rsp),%rax; sub %rcx,%rax; push %rcx; call emit_slot_stack; pop %rcx
    lea s_nl(%rip),%rsi; call emits; jmp 985b
986: pop %rcx; pop %rax; call emit_lea_slot
61: mov -56(%rbp),%rax; lea s_Liret(%rip),%rsi; call emitlabel
    lea s_colon(%rip),%rsi; call emits
    cmpq $0,temp_depth(%rip); je 98f
    lea s_pop_r15(%rip),%rsi; call emits
98: # release temporary borrows from args/body, kill mut-arg intervals
    mov -512(%rbp),%rcx
inl_rel: cmp callborrow_count(%rip),%rcx; jae inl_rel_done
    lea callborrows(%rip),%rax; mov (%rax,%rcx,8),%rax; push %rcx; call varentry
    pop %rcx; lea callborrow_mut(%rip),%rdx; cmpq $0,(%rdx,%rcx,8); je inl_rel_shared
    cmpq $0,56(%rax); jle 98f; decq 56(%rax)
98:
    push %rcx; lea callborrows(%rip),%rax; mov (%rax,%rcx,8),%rax
    push %rax; call rng_mark; pop %rax; call rng_kill_var
    lea elem_flags(%rip),%rcx; movq $0,(%rcx,%rax,8); pop %rcx; jmp inl_rel_next
inl_rel_shared: decq 48(%rax)
inl_rel_next: inc %rcx; jmp inl_rel
inl_rel_done:
    mov -512(%rbp),%rax; mov %rax,callborrow_count(%rip)
    xor %rbx,%rbx
inl_kill: cmp $12,%rbx; jae inl_kill_done
    lea -1880(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; cmp $0,%rax; jl inl_kill_next
    push %rbx; push %rax; call rng_mark; pop %rax; call rng_kill_var
    lea elem_flags(%rip),%rcx; movq $0,(%rcx,%rax,8); pop %rbx
inl_kill_next: inc %rbx; jmp inl_kill
inl_kill_done:
    mov -544(%rbp),%rax; mov %rax,hot_depth(%rip)
    mov -16(%rbp),%rax; mov %rax,varcount(%rip)
    mov -1160(%rbp),%rax; mov %rax,xmmcount(%rip)
    mov -1168(%rbp),%rax; mov %rax,fborrow_count(%rip)
    mov -1176(%rbp),%rax; mov %rax,fborrow_overflow(%rip)
    mov -184(%rbp),%rax; mov %rax,regcount(%rip)
    mov -192(%rbp),%rax; mov %rax,nextslot(%rip)
    mov -464(%rbp),%rax; mov %rax,expr_type(%rip)
    mov -472(%rbp),%rax; mov %rax,expr_aux(%rip)
    call chk_invalidate
    call clear_const
    pop %rax; mov %rax,pin_count(%rip)
    pop %rbx; leave; call fdest_pop_restore; add $16,%rsp; ret


do_forget: # kw74 forget/bhule_jao/ভুলে_যাও(x); name on stack, safe context.
    # x must be a bare local var (self/ami/আমি allowed); anything else
    # (literal, field, call, expr, unknown) is die_forget. Marks x moved
    # unconditionally (Copy too): scope-exit Drop skipped via
    # emit_drop_var, later use die_move. Borrow-checked like a move;
    # a borrow held by x itself is released. Value: i64 0. Already
    # moved x: no-op (idempotent, stage1 parity, see header).
    call fdest_push_clear
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov 8(%rbp),%rax; add %rax,pos(%rip)
    movq $0,hint_kind(%rip)
    mov $40,%rdi; call expectc
    call peekident; test %rdx,%rdx; jz die_forget
    mov %rax,-16(%rbp); mov %rdx,-24(%rbp); call kwid
    cmp $0,%rax; je 1f; cmp $44,%rax; jne die_forget
1:  mov -16(%rbp),%rax; mov -24(%rbp),%rdx; call findvaridx
    cmp $0,%rax; jl die_forget; mov %rax,-8(%rbp)
    mov -24(%rbp),%rax; add %rax,pos(%rip)
    call peekc; cmp $41,%rax; jne die_forget; incq pos(%rip)
    mov -8(%rbp),%rcx; lea moved_flags(%rip),%rax
    cmpq $0,(%rax,%rcx,8); jne 2f # already moved: idempotent no-op
    mov -8(%rbp),%rax; call nll_release
    mov -8(%rbp),%rax; call varentry
    cmpq $0,48(%rax); jne die_borrow; cmpq $0,56(%rax); jne die_borrow
    mov -8(%rbp),%rax; call release_holder
    mov -8(%rbp),%rcx; lea moved_flags(%rip),%rax; movq $1,(%rax,%rcx,8)
    lea nonneg(%rip),%rax; movq $0,(%rax,%rcx,8)
    mov -8(%rbp),%rax; call rng_kill_var
    mov -8(%rbp),%rax; call mark_dirty_idx
2:  mov -8(%rbp),%rdi; xor %rsi,%rsi; call drop_flag_emit
    lea s_zero(%rip),%rsi; call emits
    movq $1,expr_type(%rip); movq $0,expr_aux(%rip)
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    movq $0,expr_pending(%rip); movq $-1,last_bare_idx(%rip)
    xor %eax,%eax; call set_const
    leave; call fdest_pop_restore; add $16,%rsp; ret
lang_name_is: # rdi ptr rsi len rdx cstr -> rax 1/0
    xor %rcx,%rcx
1:  cmp %rsi,%rcx; jae 2f
    mov (%rdi,%rcx),%al; cmp %al,(%rdx,%rcx); jne 9f
    inc %rcx; jmp 1b
2:  cmpb $0,(%rdx,%rcx); jne 9f; mov $1,%rax; ret
9:  xor %eax,%eax; ret
do_simd_ctor: # rax kw 91 i64x4 / 92 f64x2, name on stack
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx
    mov %rax,-8(%rbp)
    mov 8(%rbp),%rax; add %rax,pos(%rip)
    cmpq $91,-8(%rbp); je 91f
    movq $5,lang_syn_cat(%rip); movq $2,lang_syn_n(%rip); movq $28,-16(%rbp)
    lea lang_syn_t(%rip),%rax; movq $28,(%rax); movq $28,8(%rax)
    jmp 92f
91: movq $4,lang_syn_cat(%rip); movq $4,lang_syn_n(%rip); movq $1,-16(%rbp)
    lea lang_syn_t(%rip),%rax
    movq $1,(%rax); movq $1,8(%rax); movq $1,16(%rax); movq $1,24(%rax)
92: movq $0,lang_syn_ek(%rip); movq $0,lang_syn_ea(%rip)
    lea lang_syn_a(%rip),%rax
    movq $0,(%rax); movq $0,8(%rax); movq $0,16(%rax); movq $0,24(%rax)
    call lang_synth; mov %rax,-24(%rbp)
    mov lang_syn_n(%rip),%rdi; call alloc_temp; mov %rax,-32(%rbp)
    mov $40,%rdi; call expectc; xor %rbx,%rbx
1:  cmp lang_syn_n(%rip),%rbx; jae 2f
    mov -16(%rbp),%rax; mov %rax,hint_kind(%rip); movq $0,hint_aux(%rip)
    push %rbx; call parse_expr; pop %rbx
    mov -16(%rbp),%rdi; xor %rsi,%rsi; push %rbx
    call check_expr_typed; pop %rbx
    lea s_movstore2(%rip),%rsi; call emits
    mov -32(%rbp),%rax; add lang_syn_n(%rip),%rax; dec %rax; sub %rbx,%rax
    call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
    inc %rbx
    cmp lang_syn_n(%rip),%rbx; jae 1b
    mov $44,%rdi; call expectc; jmp 1b
2:  mov $41,%rdi; call expectc
    mov -32(%rbp),%rax; add lang_syn_n(%rip),%rax; dec %rax
    call emit_lea_slot
    movq $6,expr_type(%rip); mov -24(%rbp),%rax; mov %rax,expr_aux(%rip)
    call clear_const; pop %rbx; leave; add $16,%rsp; ret
do_lang_builtin: # rax kw 93..99, name on stack
    push %rbp; mov %rsp,%rbp; sub $80,%rsp
    mov %rax,-8(%rbp)
    mov fdest(%rip),%rax; mov %rax,-48(%rbp)
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    mov 8(%rbp),%rax; add %rax,pos(%rip)
    movq $0,hint_kind(%rip)
    cmpq $93,-8(%rbp); jne 1f; movq $47,hint_kind(%rip)
1:  cmpq $98,-8(%rbp); jne 2f; movq $48,hint_kind(%rip)
2:  mov $40,%rdi; call expectc; call parse_expr
    mov expr_type(%rip),%rax; mov %rax,-16(%rbp)
    mov expr_aux(%rip),%rax; mov %rax,-24(%rbp)
    mov $41,%rdi; call expectc
    cmpq $93,-8(%rbp); je 93f; cmpq $94,-8(%rbp); je 94f
    cmpq $95,-8(%rbp); je 95f; cmpq $96,-8(%rbp); je 96f
    cmpq $97,-8(%rbp); je 97f; cmpq $98,-8(%rbp); je 98f
    # 99 bits_f32(i64) -> f32
    cmpq $1,-16(%rbp); jne die_type
    mov $43,%rdi; call lang_emit_trunc
    movq $48,expr_type(%rip); jmp 90f
93: cmpq $47,-16(%rbp); je 931f
    cmpq $1,-16(%rbp); jne die_type
    cmpq $1,lang_lit(%rip); jne die_type
    mov $47,%rdi; mov lang_litval(%rip),%rsi; call lang_lit_ok
    test %rax,%rax; jz die_type
931: movq $1,expr_type(%rip); jmp 90f
94: cmpq $1,-16(%rbp); jne die_type
    mov $47,%rdi; call lang_emit_range
    movq $47,expr_type(%rip); jmp 90f
95: cmpq $1,-16(%rbp); jne die_type
    lea s46s_char_from(%rip),%rsi; call emits
    incq labelctr(%rip); mov labelctr(%rip),%rax
    lea s_Lok(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
    lea s46s_char_from2(%rip),%rsi; call emits
    mov labelctr(%rip),%rax; lea s_Lok(%rip),%rsi; call emitlabel
    lea s_colon(%rip),%rsi; call emits
    mov $9,%rdi; mov $47,%rsi; xor %rdx,%rdx; xor %rcx,%rcx; xor %r8,%r8
    call intern_type; mov %rax,expr_aux(%rip)
    movq $9,expr_type(%rip); jmp 90f
98: cmpq $48,-16(%rbp); je 981f
    cmpq $28,-16(%rbp); jne die_type
    cmpq $2,lang_lit(%rip); jne die_type
    mov $48,%rdi; call lang_emit_trunc
981: lea s46s_tr43(%rip),%rsi; call emits # LC21 materialize binary32
    movq $1,expr_type(%rip); jmp 90f
96: cmpq $11,-16(%rbp); jne die_type; movq $2,-32(%rbp); jmp 99f
97: cmpq $12,-16(%rbp); jne die_type; movq $3,-32(%rbp)
99: # vec_slice: decl must be Vec instantiation
    mov -24(%rbp),%rax; call struct_entry; mov %rax,-40(%rbp)
    cmpq $2,296(%rax); jne die_type
    mov 288(%rax),%rax; call struct_entry
    mov (%rax),%rdi; mov 8(%rax),%rsi; lea s46s_vec0(%rip),%rdx
    call lang_name_is; test %rax,%rax; jnz 991f
    mov -40(%rbp),%rax; mov 288(%rax),%rax; call struct_entry
    mov (%rax),%rdi; mov 8(%rax),%rsi; lea s46s_vec1(%rip),%rdx
    call lang_name_is; test %rax,%rax; jnz 991f
    mov -40(%rbp),%rax; mov 288(%rax),%rax; call struct_entry
    mov (%rax),%rdi; mov 8(%rax),%rsi; lea s46s_vec2(%rip),%rdx
    call lang_name_is; test %rax,%rax; jz die_type
991: mov -40(%rbp),%rax
    mov 384(%rax),%rcx; mov %rcx,lang_syn_ek(%rip)
    mov 392(%rax),%rcx; mov %rcx,lang_syn_ea(%rip)
    mov -32(%rbp),%rax; mov %rax,lang_syn_cat(%rip)
    movq $2,lang_syn_n(%rip)
    lea lang_syn_t(%rip),%rax; movq $1,(%rax); movq $1,8(%rax)
    lea lang_syn_a(%rip),%rax; movq $0,(%rax); movq $0,8(%rax)
    call lang_synth; mov %rax,-56(%rbp)
    mov $2,%rdi; call alloc_temp; mov %rax,-64(%rbp)
    lea s46s_vec_slice_emit(%rip),%rsi; call emits
    mov -64(%rbp),%rax; inc %rax; call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
    lea s46s_vec_slice_emit2(%rip),%rsi; call emits
    mov -64(%rbp),%rax; call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
    mov -64(%rbp),%rax; inc %rax; call emit_lea_slot
    movq $6,expr_type(%rip); mov -56(%rbp),%rax; mov %rax,expr_aux(%rip)
    mov -48(%rbp),%rax; mov %rax,fdest(%rip); movq $0,fdest_done(%rip)
    call clear_const; leave; add $16,%rsp; ret
90: movq $0,expr_aux(%rip)
    mov -48(%rbp),%rax; mov %rax,fdest(%rip); movq $0,fdest_done(%rip)
    call clear_const; leave; add $16,%rsp; ret
do_wrapping: # CL19 kw125..128 wrapping_add/sub/mul/neg(i64): two's-
    # complement wrap, no overflow trap; safe builtin; name on stack
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov %rax,-8(%rbp)
    mov fdest(%rip),%rax; mov %rax,-48(%rbp)
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    mov 8(%rbp),%rax; add %rax,pos(%rip)
    movq $0,hint_kind(%rip)
    mov $40,%rdi; call expectc; call parse_expr
    cmpq $1,expr_type(%rip); jne die_type
    cmpq $128,-8(%rbp); je wrap_neg
    lea s_wrap_push(%rip),%rsi; call emits
    mov $44,%rdi; call expectc; call parse_expr
    cmpq $1,expr_type(%rip); jne die_type
    mov $41,%rdi; call expectc
    cmpq $125,-8(%rbp); jne 1f; lea s_wrap_add(%rip),%rsi; call emits; jmp 9f
1:  cmpq $126,-8(%rbp); jne 2f; lea s_wrap_sub(%rip),%rsi; call emits; jmp 9f
2:  cmpq $127,-8(%rbp); jne 3f; lea s_wrap_mul(%rip),%rsi; call emits; jmp 9f
3:  cmpq $136,-8(%rbp); jne 4f; lea s_wrap_shl(%rip),%rsi; call emits; jmp 9f
4:  lea s_wrap_shr(%rip),%rsi; call emits; jmp 9f
wrap_neg:
    mov $41,%rdi; call expectc
    lea s_wrap_neg(%rip),%rsi; call emits
9:  movq $1,expr_type(%rip); movq $0,expr_aux(%rip)
    movq $0,expr_flags(%rip); movq $0,lang_lit(%rip)
    mov -48(%rbp),%rax; mov %rax,fdest(%rip); movq $0,fdest_done(%rip)
    call clear_const; leave; add $16,%rsp; ret

do_tzcnt: # kw131 tzcnt(x)->i64; name on stack
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov fdest(%rip),%rax; mov %rax,-48(%rbp)
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    mov 8(%rbp),%rax; add %rax,pos(%rip)
    movq $0,hint_kind(%rip)
    mov $40,%rdi; call expectc; call parse_expr
    cmpq $1,expr_type(%rip); jne die_type
    mov $41,%rdi; call expectc
    lea s_tzcnt(%rip),%rsi; call emits
    movq $1,expr_type(%rip); movq $0,expr_aux(%rip)
    movq $0,expr_flags(%rip); movq $0,lang_lit(%rip)
    mov -48(%rbp),%rax; mov %rax,fdest(%rip); movq $0,fdest_done(%rip)
    call clear_const; leave; add $16,%rsp; ret
do_popcnt: # kw132 popcnt(x)->i64; name on stack
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov fdest(%rip),%rax; mov %rax,-48(%rbp)
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    mov 8(%rbp),%rax; add %rax,pos(%rip)
    movq $0,hint_kind(%rip)
    mov $40,%rdi; call expectc; call parse_expr
    cmpq $1,expr_type(%rip); jne die_type
    mov $41,%rdi; call expectc
    lea s_popcnt(%rip),%rsi; call emits
    movq $1,expr_type(%rip); movq $0,expr_aux(%rip)
    movq $0,expr_flags(%rip); movq $0,lang_lit(%rip)
    mov -48(%rbp),%rax; mov %rax,fdest(%rip); movq $0,fdest_done(%rip)
    call clear_const; leave; add $16,%rsp; ret

do_memchr_simd: # kw130 memchr_simd(ptr,len,byte,from)->i64 unsafe SSE2; name on stack
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    cmpq $0,unsafe_depth(%rip); je die_unsafe
    mov fdest(%rip),%rax; mov %rax,-48(%rbp)
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    mov 8(%rbp),%rax; add %rax,pos(%rip)
    movq $0,hint_kind(%rip)
    mov $40,%rdi; call expectc; call parse_expr
    cmpq $1,expr_type(%rip); jne die_type
    lea s_wrap_push(%rip),%rsi; call emits
    mov $44,%rdi; call expectc; call parse_expr
    cmpq $1,expr_type(%rip); jne die_type
    lea s_wrap_push(%rip),%rsi; call emits
    mov $44,%rdi; call expectc; call parse_expr
    cmpq $1,expr_type(%rip); jne die_type
    lea s_wrap_push(%rip),%rsi; call emits
    mov $44,%rdi; call expectc; call parse_expr
    cmpq $1,expr_type(%rip); jne die_type
    lea s_wrap_push(%rip),%rsi; call emits
    mov $41,%rdi; call expectc
    lea s_memchr_simd(%rip),%rsi; call emits
    movq $1,expr_type(%rip); movq $0,expr_aux(%rip)
    movq $0,expr_flags(%rip); movq $0,lang_lit(%rip)
    mov -48(%rbp),%rax; mov %rax,fdest(%rip); movq $0,fdest_done(%rip)
    call chk_invalidate; call clear_const
    leave; add $16,%rsp; ret
do_drop_in_place: # kw129 drop_in_place::<T>(ptr:i64)->i64 unsafe; name on stack
    push %rbp; mov %rsp,%rbp; sub $80,%rsp
    cmpq $0,unsafe_depth(%rip); je die_unsafe
    mov fdest(%rip),%rax; mov %rax,-48(%rbp)
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    mov 8(%rbp),%rax; add %rax,pos(%rip)
    movq $0,hint_kind(%rip)
    mov $58,%rdi; call expectc; mov $58,%rdi; call expectc
    mov $60,%rdi; call expectc; call parse_type
    mov %rax,-16(%rbp); mov parsed_aux(%rip),%rax; mov %rax,-24(%rbp)
    mov $62,%rdi; call expectc
    cmpq $13,-16(%rbp); jne 1f
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; call subst_type
    mov %rax,-16(%rbp); mov %rdx,-24(%rbp)
1:  mov $40,%rdi; call expectc; call parse_expr
    cmpq $1,expr_type(%rip); jne die_type
    mov $41,%rdi; call expectc
    cmpq $6,-16(%rbp); jne 8f
    mov -24(%rbp),%rdi; call droppable_aux; test %rax,%rax; jz 8f
    lea s_push(%rip),%rsi; call emits
    xor %edi,%edi; mov -24(%rbp),%rsi; call emit_drop_at_ptr
    lea s_pn_pop_rcx(%rip),%rsi; call emits
8:  lea s_pn_zero_rax(%rip),%rsi; call emits
    movq $1,expr_type(%rip); movq $0,expr_aux(%rip)
    movq $0,expr_flags(%rip); movq $0,lang_lit(%rip)
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    movq $0,expr_pending(%rip); movq $-1,last_bare_idx(%rip)
    mov -48(%rbp),%rax; mov %rax,fdest(%rip); movq $0,fdest_done(%rip)
    call chk_invalidate; call clear_const
    leave; add $16,%rsp; ret
do_string_slice: # kw114 string_slice(&String) -> &str; name on stack
    push %rbp; mov %rsp,%rbp; sub $80,%rsp
    mov fdest(%rip),%rax; mov %rax,-48(%rbp)
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    mov 8(%rbp),%rax; add %rax,pos(%rip)
    mov $40,%rdi; call expectc; call parse_expr
    mov expr_type(%rip),%rax; mov %rax,-16(%rbp)
    mov expr_aux(%rip),%rax; mov %rax,-24(%rbp)
    mov $41,%rdi; call expectc
    cmpq $11,-16(%rbp); je 1f
    cmpq $12,-16(%rbp); jne die_type
1:  mov -24(%rbp),%rax; call struct_entry; mov %rax,-40(%rbp)
    cmpq $3,16(%rax); jne die_type
    mov (%rax),%rdi; mov 8(%rax),%rsi; lea s46s_str0(%rip),%rdx
    call lang_name_is; test %rax,%rax; jnz 2f
    mov -40(%rbp),%rax; mov (%rax),%rdi; mov 8(%rax),%rsi
    lea s46s_str1(%rip),%rdx; call lang_name_is; test %rax,%rax; jnz 2f
    mov -40(%rbp),%rax; mov (%rax),%rdi; mov 8(%rax),%rsi
    lea s46s_str2(%rip),%rdx; call lang_name_is; test %rax,%rax; jz die_type
2:  lea s46s_string_slice_emit(%rip),%rsi; call emits
    movq $8,expr_type(%rip); movq $0,expr_aux(%rip)
    mov -48(%rbp),%rax; mov %rax,fdest(%rip); movq $0,fdest_done(%rip)
    call clear_const; leave; add $16,%rsp; ret
do_panic: # kw100 panic (renumbered in merge; kw80-99 = types)/panik/প্যানিক[(v)] / panic![(v)]; name on stack
    call fdest_push_clear
    push %rbp; mov %rsp,%rbp; sub $32,%rsp
    mov 8(%rbp),%rax; add %rax,pos(%rip)
    movq $0,hint_kind(%rip); movq $1,loop_dirty(%rip)
    mov $33,%rdi; call acceptc
    mov $40,%rdi; call expectc
    mov $41,%rdi; call acceptc; test %rax,%rax; jz 1f
    lea s_pn_zero_rax(%rip),%rsi; call emits; jmp 2f
1:  call parse_expr; call check_i64_expr
    mov $41,%rdi; call expectc
2:  lea s_pn_panic_call(%rip),%rsi; call emits
    movq $1,expr_type(%rip); movq $0,expr_aux(%rip)
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    movq $0,expr_pending(%rip); movq $-1,last_bare_idx(%rip)
    call chk_invalidate; call clear_const
    leave; call fdest_pop_restore; add $16,%rsp; ret
do_catch: # kw101 catch_unwind/panik_dhoro/প্যানিক_ধরো(f); name on stack
    # f: fn() -> i64 closure/named fn/fn value (consumed).
    # Result<i64,i64>: Ok(value) / Err(panic value).
    call fdest_push_clear
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx
    mov 8(%rbp),%rax; add %rax,pos(%rip)
    movq $0,hint_kind(%rip); movq $1,loop_dirty(%rip)
    mov $40,%rdi; call expectc
    mov $41,%rdi; call bare_var_ahead; cmp $0,%rax; jge 1f
    call paren_bare_ahead
1:  mov %rax,-8(%rbp)
    call emit_xmm_spill
    call emit_preserve29
    call parse_expr
    cmpq $23,expr_type(%rip); jne die_type
    mov expr_aux(%rip),%rdi; call sig_n; test %rax,%rax; jnz die_type
    mov expr_aux(%rip),%rdi; call sig_ret; cmp $1,%rax; jne die_type
    mov $41,%rdi; call expectc
    mov -8(%rbp),%rdi; call move_or_copy
    incq labelctr(%rip); mov labelctr(%rip),%rbx
    lea s_pn_catch_call(%rip),%rsi; call emits
    mov %rbx,%rax; lea s_pn_Lcatch(%rip),%rsi; call emitlabel
    lea s_pn_rip_rdx_call(%rip),%rsi; call emits
    call emit_xmm_restore
    call emit_restore29
    lea s_pn_jmp(%rip),%rsi; call emits
    mov %rbx,%rax; lea s_pn_Lcatchdone(%rip),%rsi; call emitlabel
    lea s_nl(%rip),%rsi; call emits
    mov %rbx,%rax; lea s_pn_Lcatch(%rip),%rsi; call emitlabel
    lea s_pn_colon_nl(%rip),%rsi; call emits
    call emit_xmm_restore
    call emit_restore29
    mov %rbx,%rax; lea s_pn_Lcatchdone(%rip),%rsi; call emitlabel
    lea s_pn_colon_nl(%rip),%rsi; call emits
    mov $10,%rdi; mov $1,%rsi; xor %rdx,%rdx; mov $1,%rcx; xor %r8,%r8
    call intern_type; mov %rax,expr_aux(%rip)
    movq $10,expr_type(%rip)
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    movq $0,expr_pending(%rip); movq $-1,last_bare_idx(%rip)
    call chk_invalidate; call clear_const
    pop %rbx; leave; call fdest_pop_restore; add $16,%rsp; ret
do_symbol_addr: # LC9 symbol_addr(name) unsafe GOT address
    cmpq $0,unsafe_depth(%rip); je die_unsafe
    mov $40,%rdi; call expectc
    call peekident; test %rdx,%rdx; jz die_type
    mov %rax,ffi_name_ptr(%rip); mov %rdx,ffi_name_len(%rip)
    add %rdx,pos(%rip); call ffi_name_check
    mov $41,%rdi; call expectc
    lea s_got_mov(%rip),%rsi; call emits
    mov ffi_name_ptr(%rip),%rsi; mov ffi_name_len(%rip),%rdx; call emit
    lea s_got_suf(%rip),%rsi; call emits
    movq $1,expr_type(%rip); movq $0,expr_aux(%rip)
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    movq $0,expr_pending(%rip); call clear_expr_targ; call clear_const
    mov -48(%rbp),%rax; mov %rax,fdest(%rip); movq $0,fdest_done(%rip)
    leave; add $16,%rsp; ret
do_size_offset: # LC4 size_of::<T>() / offset_of::<T>(field)
    mov $58,%rdi; call expectc; mov $58,%rdi; call expectc
    mov $60,%rdi; call expectc; call parse_type
    mov %rax,-16(%rbp); mov parsed_aux(%rip),%rax; mov %rax,-24(%rbp)
    mov $62,%rdi; call expectc
    cmpq $141,-8(%rbp); je do_offset_of
    mov $40,%rdi; call expectc; mov $41,%rdi; call expectc
    mov -16(%rbp),%rax; mov -24(%rbp),%rdx; call ffi_is_unit
    test %rax,%rax; jnz do_size_zero
    mov -16(%rbp),%rax
    cmp $2,%rax; je do_size_1; cmp $38,%rax; je do_size_1; cmp $41,%rax; je do_size_1
    cmp $39,%rax; je do_size_2; cmp $42,%rax; je do_size_2
    cmp $40,%rax; je do_size_4; cmp $43,%rax; je do_size_4
    cmp $47,%rax; je do_size_4; cmp $48,%rax; je do_size_4
    mov -16(%rbp),%rax; mov -24(%rbp),%rdi; call type_size
    imul $8,%rax; jmp do_size_emit
do_size_zero: xor %eax,%eax; jmp do_size_emit
do_size_1: mov $1,%rax; jmp do_size_emit
do_size_2: mov $2,%rax; jmp do_size_emit
do_size_4: mov $4,%rax
do_size_emit:
    call emit_fold_mov
    movq $1,expr_type(%rip); movq $0,expr_aux(%rip)
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    movq $0,expr_pending(%rip); call clear_expr_targ
    mov -48(%rbp),%rax; mov %rax,fdest(%rip); movq $0,fdest_done(%rip)
    leave; add $16,%rsp; ret
do_offset_of:
    cmpq $6,-16(%rbp); jne die_type
    mov $40,%rdi; call expectc
    call peekident; test %rdx,%rdx; jz die_type
    mov %rax,-32(%rbp); mov %rdx,-40(%rbp); add %rdx,pos(%rip)
    mov $41,%rdi; call expectc
    mov -24(%rbp),%rax; call struct_entry
    mov -32(%rbp),%rsi; mov -40(%rbp),%rdx; call find_member
    cmp $0,%rax; jl die_unknown
    mov member_off(%rip),%rax; imul $8,%rax; jmp do_size_emit
do_builtin25: # rax kwid 59 type_words / 60 ref_addr / 61 cast; name on stack
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    mov %rax,-8(%rbp)
    mov fdest(%rip),%rax; mov %rax,-48(%rbp)
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    mov 8(%rbp),%rax; add %rax,pos(%rip)
    cmpq $60,-8(%rbp); je 60f
    cmpq $142,-8(%rbp); je do_symbol_addr
    cmpq $140,-8(%rbp); je do_size_offset
    cmpq $141,-8(%rbp); je do_size_offset
    cmpq $76,-8(%rbp); je 76f; cmpq $77,-8(%rbp); je 76f
    mov $58,%rdi; call expectc; mov $58,%rdi; call expectc
    mov $60,%rdi; call expectc; call parse_type
    mov %rax,-16(%rbp); mov parsed_aux(%rip),%rax; mov %rax,-24(%rbp)
    mov $62,%rdi; call expectc
    cmpq $59,-8(%rbp); jne 61f
    mov $40,%rdi; call expectc; mov $41,%rdi; call expectc
    mov -16(%rbp),%rax; mov -24(%rbp),%rdi; call type_size
    call emit_fold_mov
    movq $1,expr_type(%rip); movq $0,expr_aux(%rip)
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    mov -48(%rbp),%rax; mov %rax,fdest(%rip); movq $0,fdest_done(%rip)
    leave; add $16,%rsp; ret
61: cmpq $13,-16(%rbp); jne 611f
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; call subst_type
    mov %rax,-16(%rbp); mov %rdx,-24(%rbp)
611: cmpq $1,-16(%rbp); je 62f; cmpq $2,-16(%rbp); je 62f; cmpq $28,-16(%rbp); je 62f
    cmpq $36,-16(%rbp); je 62f; cmpq $37,-16(%rbp); je 62f
    cmpq $38,-16(%rbp); jb die_type; cmpq $48,-16(%rbp); ja die_type
62: movq $0,hint_kind(%rip)
    mov $40,%rdi; call expectc; call parse_expr
    mov expr_type(%rip),%rax; mov %rax,-40(%rbp)
    mov expr_aux(%rip),%rax; mov %rax,-56(%rbp)
    mov $41,%rdi; call expectc
    cmpq $33,-40(%rbp); je cast_proj
    cmpq $34,-40(%rbp); je cast_proj
    cmpq $35,-40(%rbp); jne cast_noproj
cast_proj: # projection source: resolve to concrete kind
    mov -40(%rbp),%rdi; mov -56(%rbp),%rsi; call subst_type
    mov %rax,-40(%rbp); mov %rdx,-56(%rbp)
cast_noproj:
    cmpq $36,-16(%rbp); je cast_ptr
    cmpq $37,-16(%rbp); je cast_ptr
    cmpq $36,-40(%rbp); je cast_ptr
    cmpq $37,-40(%rbp); je cast_ptr
    cmpq $1,-40(%rbp); je 63f; cmpq $2,-40(%rbp); je 63f; cmpq $28,-40(%rbp); je 63f
    cmpq $38,-40(%rbp); jb die_type; cmpq $48,-40(%rbp); ja die_type
63: # f32 source widens to f64 (except identity)
    cmpq $48,-40(%rbp); jne cast_no_widen
    cmpq $48,-16(%rbp); je 64f
    lea s46s_widen32(%rip),%rsi; call emits; movq $28,-40(%rbp)
cast_no_widen:
    cmpq $48,-16(%rbp); je cast_f32
    cmpq $28,-16(%rbp); je 65f
    cmpq $28,-40(%rbp); je 66f
    cmpq $2,-16(%rbp); jne cast_int_tgt
    lea s_cast_bool(%rip),%rsi; call emits; jmp 64f
cast_int_tgt:
    cmpq $1,-16(%rbp); je 64f
    mov -16(%rbp),%rdi; call lang_emit_trunc; jmp 64f
cast_f32:
    cmpq $28,-40(%rbp); jne cast_f32_int
    mov $48,%rdi; call lang_emit_trunc; jmp 64f
cast_f32_int:
    cmpq $44,-40(%rbp); je cast_f32_u64; cmpq $45,-40(%rbp); jne cast_f32_cv
cast_f32_u64:
    lea s46s_u64_f64(%rip),%rsi; call emits
    mov $48,%rdi; call lang_emit_trunc; jmp 64f
cast_f32_cv:
    lea s46s_cvtsi2ss(%rip),%rsi; call emits; jmp 64f
65: cmpq $44,-40(%rbp); je cast_u64_f64
    cmpq $45,-40(%rbp); jne cast_f64_go
cast_u64_f64:
    lea s46s_u64_f64(%rip),%rsi; call emits
    cmpq $0,-48(%rbp); je 64f
    mov -48(%rbp),%rax; mov %rax,fdest(%rip)
    call emit_fdest_from_rax; jmp 64f
cast_f64_go:
    cmpq $0,-48(%rbp); je 651f
    mov -48(%rbp),%rax; mov %rax,fdest(%rip)
    cmpq $28,-40(%rbp); je 652f
    lea s_cvtsi2sd(%rip),%rsi; call emits
    call fdest_reg; call emit_xmm_reg; lea s_nl(%rip),%rsi; call emits
    movq $1,fdest_done(%rip); jmp 64f
652: call emit_fdest_from_rax; jmp 64f
651: cmpq $28,-40(%rbp); je 64f
    lea s_cast_to_f64(%rip),%rsi; call emits; jmp 64f
66: cmpq $2,-16(%rbp); je 67f
    cmpq $44,-16(%rbp); je cast_f64_u64
    cmpq $45,-16(%rbp); jne cast_f64_i64
cast_f64_u64:
    lea s46s_f64_u64(%rip),%rsi; call emits; jmp 64f
cast_f64_i64:
    lea s_cast_f64_i64(%rip),%rsi; call emits
    cmpq $1,-16(%rbp); je 64f
    mov -16(%rbp),%rdi; call lang_emit_trunc; jmp 64f
67: lea s_cast_f64_bool(%rip),%rsi; call emits; jmp 64f
cast_ptr: # ptr-involved cast: unsafe, identity codegen
    cmpq $0,unsafe_depth(%rip); je die_unsafe
    movq $0,-64(%rbp)
    cmpq $36,-16(%rbp); je cast_tptr
    cmpq $37,-16(%rbp); jne cast_ti64
cast_tptr:
    cmpq $1,-40(%rbp); je cast_ok
    cmpq $45,-40(%rbp); je cast_ok
    cmpq $36,-40(%rbp); je cast_ok
    cmpq $37,-40(%rbp); je cast_ok
    mov -24(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    push %rax; push %rdx
    cmpq $36,-16(%rbp); je cast_t36
    cmpq $5,-40(%rbp); jne cast_t37_bool
    cmpq $1,8(%rsp); je cast_ok_pop
cast_t37_bool:
    cmpq $27,-40(%rbp); jne cast_t37_f64
    cmpq $2,8(%rsp); je cast_ok_pop
cast_t37_f64:
    cmpq $30,-40(%rbp); jne cast_t37_struct
    cmpq $28,8(%rsp); je cast_ok_pop
cast_t37_struct:
    cmpq $12,-40(%rbp); jne cast_t37_enum
    cmpq $6,8(%rsp); jne cast_bad_pop
    mov -56(%rbp),%rax; cmp (%rsp),%rax; je cast_ok_pop; jmp cast_bad_pop
cast_t37_enum:
    cmpq $32,-40(%rbp); jne cast_bad_pop
    cmpq $7,8(%rsp); jne cast_bad_pop
    mov -56(%rbp),%rax; cmp (%rsp),%rax; je cast_ok_pop; jmp cast_bad_pop
cast_t36:
    cmpq $4,-40(%rbp); je cast_t36_i64
    cmpq $5,-40(%rbp); jne cast_t36_bool
cast_t36_i64:
    cmpq $1,8(%rsp); je cast_ok_pop; jmp cast_bad_pop
cast_t36_bool:
    cmpq $26,-40(%rbp); je cast_t36_bool2
    cmpq $27,-40(%rbp); jne cast_t36_f64
cast_t36_bool2:
    cmpq $2,8(%rsp); je cast_ok_pop; jmp cast_bad_pop
cast_t36_f64:
    cmpq $29,-40(%rbp); je cast_t36_f642
    cmpq $30,-40(%rbp); jne cast_t36_struct
cast_t36_f642:
    cmpq $28,8(%rsp); je cast_ok_pop; jmp cast_bad_pop
cast_t36_struct:
    cmpq $11,-40(%rbp); je cast_t36_struct2
    cmpq $12,-40(%rbp); jne cast_t36_enum
cast_t36_struct2:
    cmpq $6,8(%rsp); jne cast_bad_pop
    mov -56(%rbp),%rax; cmp (%rsp),%rax; je cast_ok_pop; jmp cast_bad_pop
cast_t36_enum:
    cmpq $31,-40(%rbp); je cast_t36_enum2
    cmpq $32,-40(%rbp); jne cast_bad_pop
cast_t36_enum2:
    cmpq $7,8(%rsp); jne cast_bad_pop
    mov -56(%rbp),%rax; cmp (%rsp),%rax; je cast_ok_pop
cast_bad_pop:
    add $16,%rsp; jmp die_type
cast_ok_pop:
    add $16,%rsp
cast_ok:
    movq $1,-64(%rbp); jmp cast_done
cast_ti64:
    cmpq $1,-16(%rbp); je cast_ti64_go
    cmpq $45,-16(%rbp); jne die_type
cast_ti64_go:
    cmpq $36,-40(%rbp); je cast_done
    cmpq $37,-40(%rbp); jne die_type
cast_done:
    mov -16(%rbp),%rax; mov %rax,expr_type(%rip)
    movq $0,expr_aux(%rip)
    cmpq $36,-16(%rbp); je cast_aux
    cmpq $37,-16(%rbp); jne cast_clear
cast_aux:
    mov -24(%rbp),%rax; mov %rax,expr_aux(%rip)
cast_clear:
    movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    call clear_expr_targ; call clear_const
    mov -48(%rbp),%rax; mov %rax,fdest(%rip); movq $0,fdest_done(%rip)
    leave; add $16,%rsp; ret
64: mov -16(%rbp),%rax; mov %rax,expr_type(%rip); movq $0,expr_aux(%rip)
    cmpq $28,-16(%rbp); je 641f
    mov -48(%rbp),%rax; mov %rax,fdest(%rip); movq $0,fdest_done(%rip)
641: call clear_const; leave; add $16,%rsp; ret
76: movq $0,hint_kind(%rip)
    mov $40,%rdi; call expectc; call parse_expr
    cmpq $76,-8(%rbp); je 761f
    cmpq $1,expr_type(%rip); jne die_type
    mov $41,%rdi; call expectc
    movq $28,expr_type(%rip); movq $0,expr_aux(%rip)
    mov -48(%rbp),%rax; mov %rax,fdest(%rip); movq $0,fdest_done(%rip)
    call emit_fdest_from_rax
    call clear_const; leave; add $16,%rsp; ret
761: cmpq $28,expr_type(%rip); jne die_type
    mov $41,%rdi; call expectc
    movq $1,expr_type(%rip); movq $0,expr_aux(%rip)
    mov -48(%rbp),%rax; mov %rax,fdest(%rip); movq $0,fdest_done(%rip)
    call clear_const; leave; add $16,%rsp; ret
60: cmpq $0,unsafe_depth(%rip); je die_unsafe
    movq $51,hint_kind(%rip)
    mov $40,%rdi; call expectc; call parse_expr
    movq $0,hint_kind(%rip)
    cmpq $51,expr_type(%rip); je 65f; cmpq $52,expr_type(%rip); je 65f
    cmpq $4,expr_type(%rip); je 65f; cmpq $5,expr_type(%rip); je 65f
    cmpq $11,expr_type(%rip); je 65f; cmpq $12,expr_type(%rip); je 65f
    cmpq $21,expr_type(%rip); je 65f; cmpq $22,expr_type(%rip); je 65f
    cmpq $26,expr_type(%rip); je 65f; cmpq $27,expr_type(%rip); je 65f
    cmpq $29,expr_type(%rip); je 65f; cmpq $30,expr_type(%rip); je 65f
    cmpq $31,expr_type(%rip); je 65f; cmpq $32,expr_type(%rip); jne die_type
65: mov $41,%rdi; call expectc
    # LC11: the raw address escapes to unsafe; the borrow ends
    # here. Undo the creation counts and clear pending/targets
    # so no holder registers it.
    movq $0,-32(%rbp)
651: cmpq $4,-32(%rbp); jae 652f
    lea expr_targ(%rip),%rcx; mov -32(%rbp),%rax
    mov (%rcx,%rax,8),%rax; cmp $0,%rax; jl 653f
    mov %rax,-40(%rbp)
    mov expr_type(%rip),%rax; call is_mut_ref_type
    mov %rax,-56(%rbp)
    mov -40(%rbp),%rax; call varentry
    cmpq $0,-56(%rbp); jne 654f
    cmpq $0,48(%rax); jle 653f; decq 48(%rax); jmp 653f
654: cmpq $0,56(%rax); jle 653f; decq 56(%rax)
653: incq -32(%rbp); jmp 651b
652: movq $0,expr_pending(%rip); call clear_expr_targ
    movq $1,expr_type(%rip); movq $0,expr_aux(%rip); call clear_const
    mov -48(%rbp),%rax; mov %rax,fdest(%rip); movq $0,fdest_done(%rip)
    leave; add $16,%rsp; ret
parse_turbofish_types: # pos at '::<' -> exp_*, gen_explicit=1, pos after '>'
    addq $3,pos(%rip); movq $0,exp_n(%rip)
1:  cmpq $2,exp_n(%rip); jae die
    mov cg_turbo_cmask(%rip),%rax; mov exp_n(%rip),%rcx; shr %cl,%rax; test $1,%rax; jz 11f
    call cg_const_arg; mov exp_n(%rip),%rcx
    lea exp_kind(%rip),%rdx; movq $50,(%rdx,%rcx,8)
    lea exp_aux(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    incq exp_n(%rip); mov $44,%rdi; call acceptc; test %rax,%rax; jnz 1b
    mov $62,%rdi; call expectc; movq $1,gen_explicit(%rip); ret
11:
    call parse_type; cmp $1,%rax; je 2f; cmp $2,%rax; je 2f
    cmp $8,%rax; je 2f; cmp $28,%rax; je 2f
    cmp $6,%rax; je 2f; cmp $7,%rax; je 2f; cmp $33,%rax; je 2f
    cmp $36,%rax; je 2f; cmp $37,%rax; je 2f
    cmp $13,%rax; je 2f; cmp $14,%rax; je 2f
    push %rax; call is_ref_type; test %rax,%rax; pop %rax; jz die_type
2:  mov exp_n(%rip),%rcx
    lea exp_kind(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea exp_aux(%rip),%rdx; mov parsed_aux(%rip),%rax; mov %rax,(%rdx,%rcx,8)
    incq exp_n(%rip)
    mov $44,%rdi; call acceptc; test %rax,%rax; jnz 1b
    mov $62,%rdi; call expectc
    movq $1,gen_explicit(%rip); ret
do_generic_explicit: # name on stack, pos at '::<'
    mov 8(%rsp),%rax; mov (%rsp),%rdx; call find_fn; cmp $0,%rax; jl 1f
    imul $384,%rax; lea fns(%rip),%rcx; add %rcx,%rax; mov 376(%rax),%rax
    mov %rax,cg_turbo_cmask(%rip); jmp 2f
1:  movq $0,cg_turbo_cmask(%rip)
2:
    movq $0,exp_offset(%rip)
    call parse_turbofish_types
    mov $40,%rdi; call expectc; jmp do_call
do_call: # name on stack ptr,len ; '(' consumed. Frame locals:
    movq $1,loop_dirty(%rip)
    mov 8(%rsp),%rax; mov (%rsp),%rdx; call findvaridx
    cmp $0,%rax; jl dc_fn
    call varentry; cmpq $23,24(%rax); je do_closure_call
dc_fn:
    mov 8(%rsp),%rax; mov (%rsp),%rdx; call find_fn; cmp $0,%rax; jl 1f
    lea fn_async_arr(%rip),%rcx; cmpq $0,(%rcx,%rax,8); jne do_async_call
    imul $384,%rax; lea fns(%rip),%rcx; add %rcx,%rax
    cmpq $0,280(%rax); je 90f
    cmpq $8,inline_active(%rip); jae die_type
    cmpq $0,272(%rax); je 91f; cmpq $0,unsafe_depth(%rip); je die_unsafe
91: mov inline_budget(%rip),%rcx; add 200(%rax),%rcx
    cmp $65536,%rcx; ja die_type; mov %rcx,inline_budget(%rip)
    jmp do_inline_call
90: cmpq $0,gen_explicit(%rip); jne die_type
    cmpq $5,inline_active(%rip); jae 1f
    cmpq $0,208(%rax); je 1f
    cmpq $0,272(%rax); je 95f; cmpq $0,unsafe_depth(%rip); je die_unsafe
95: # depth 3-5 only for small self-recursive fns (fib); depth<=2 general
    cmpq $2,inline_active(%rip); jb 95f
    cmpq $0,264(%rax); je 1f
    cmpq $80,200(%rax); ja 1f
95: # per-function inline expansion budget bounds asm/self-compile blowup
    mov inline_budget(%rip),%rcx; add 200(%rax),%rcx
    cmp $8192,%rcx; ja 1f
    mov %rcx,inline_budget(%rip)
    jmp do_inline_call
1:  call fdest_push_clear
    push %rbp; mov %rsp,%rbp; sub $384,%rsp; push %rbx
    mov 16(%rbp),%rax; mov 8(%rbp),%rdx; call find_fn
    cmp $0,%rax; jl die_unknown
    mov %rax,-312(%rbp)
    lea ffi_varargs_arr(%rip),%rcx; mov (%rcx,%rax,8),%rax; mov %rax,-288(%rbp)
    lea ffi_kind_arr(%rip),%rcx; mov -312(%rbp),%rax; mov (%rcx,%rax,8),%rax; mov %rax,-320(%rbp)
    movq $0,-296(%rbp); movq $0,-304(%rbp)
    mov -312(%rbp),%rax; imul $384,%rax; lea fns(%rip),%rcx; add %rcx,%rax; mov %rax,-8(%rbp)
    cmpq $0,272(%rax); je 97f; cmpq $0,unsafe_depth(%rip); je die_unsafe
97: cmpq $0,280(%rax); jne die_type
    mov 320(%rax),%rax; mov %rax,-40(%rbp); movq $0,-32(%rbp)
    cmpq $0,-40(%rbp); je 971f
    mov -40(%rbp),%rdi; call alloc_temp; mov %rax,-32(%rbp)
971: mov callborrow_count(%rip),%rax; mov %rax,-16(%rbp)
    mov borrow_mode(%rip),%rax; mov %rax,-24(%rbp); movq $1,borrow_mode(%rip)
    mov pin_count(%rip),%rax; mov %rax,-64(%rbp)
    xor %rcx,%rcx
972: cmp $12,%rcx; jae 973f
    lea -160(%rbp),%rax; movq $-1,(%rax,%rcx,8)
    lea -256(%rbp),%rax; movq $-1,(%rax,%rcx,8)
    inc %rcx; jmp 972b
973:
    # r10/r11 var regs are caller-saved: preserve across the call
    cmpq $4,regcount(%rip); jbe 90f
    lea s_push_r10(%rip),%rsi; call emits
    cmpq $5,regcount(%rip); jbe 91f
    lea s_push_r11(%rip),%rsi; call emits; jmp 90f
91: lea s_sub8_rsp(%rip),%rsi; call emits
90: xor %rbx,%rbx; movq $0,-48(%rbp); movq $0,-264(%rbp); movq $0,-272(%rbp) # -48 words before arg, -72 total, -80 wide
    xor %rcx,%rcx
dc_decl_loop:
    mov -8(%rbp),%rax; cmp 24(%rax),%rcx; jae dc_decl_done
    push %rcx; mov -8(%rbp),%rdi; mov %rcx,%rsi; call ffi_ptype; pop %rcx
    incq -296(%rbp)
    cmp $8,%rax; je dc_decl_fat; cmp $23,%rax; jne dc_decl_x
dc_decl_fat: incq -296(%rbp)
dc_decl_x:
    cmp $28,%rax; je dc_decl_xmm; cmp $48,%rax; jne dc_decl_next
dc_decl_xmm: incq -304(%rbp)
dc_decl_next: inc %rcx; jmp dc_decl_loop
dc_decl_done:
    cmpq $0,-288(%rbp); je dc_args
    mov va_depth(%rip),%rax; cmp $128,%rax; jae die_type
    mov %rax,-328(%rbp); incq va_depth(%rip)
    lea va_masks(%rip),%rcx; mov -328(%rbp),%rax; shl $1,%rax
    movq $0,(%rcx,%rax,8); movq $0,8(%rcx,%rax,8)
dc_args:
1:  mov $41,%rdi; call acceptc; test %rax,%rax; jnz 3f
    mov -8(%rbp),%rax; cmp 24(%rax),%rbx; jae dc_extra_check
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call ffi_ptype; mov %rax,-280(%rbp)
    # simple arg only for i64 params (direct to its arg-word register)
    cmpq $0,-288(%rbp); jne 11f
    cmpq $1,-280(%rbp); jne 11f
    cmpq $6,-48(%rbp); jae 11f
    mov -48(%rbp),%rdi; call try_simple_arg; test %rax,%rax; jz 11f
    mov -48(%rbp),%rax; inc %rax; mov %rax,-264(%rbp)
    inc %rbx; mov $41,%rdi; call expectc; jmp 3f
11: mov -280(%rbp),%rcx; mov %rcx,hint_kind(%rip)
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call ffi_paux; mov %rax,hint_aux(%rip)
    movq $-1,expr_target(%rip); call clear_expr_targ
    push %rbx; mov $44,%rdi; call bare_var_ahead; pop %rbx
    cmp $0,%rax; jge dc_bare
    push %rbx; mov $41,%rdi; call bare_var_ahead; pop %rbx
    cmp $0,%rax; jge dc_bare
    push %rbx; call paren_bare_ahead; pop %rbx
dc_bare:
    mov %rax,-56(%rbp)
    lea -160(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    push %rbx; call parse_expr; pop %rbx
    lea arg_targets(%rip),%rcx; mov expr_target(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    lea -256(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    mov -56(%rbp),%rdi; call pin_push
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call ffi_paux; mov %rax,%rsi
    mov -280(%rbp),%rdi; call check_expr_typed
    cmpq $23,-280(%rbp); jb dc_nomove
    cmpq $25,-280(%rbp); ja dc_nomove
    cmpq $0,-56(%rbp); jl dc_nomove
    mov -56(%rbp),%rdi; push %rbx; call move_or_copy; pop %rbx
dc_nomove:
    push %rbx; call peekc; pop %rbx; cmp $41,%rax; je 2f
    # non-last arg: push ptr, then len for &str (popped len-first into
    # the higher arg reg, then ptr into the lower: see pop loop)
    lea s_push(%rip),%rsi; call emits
    cmpq $8,-280(%rbp); je 121f
    cmpq $21,-280(%rbp); je 121f; cmpq $22,-280(%rbp); je 121f
    cmpq $23,-280(%rbp); je 121f; cmpq $24,-280(%rbp); je 121f
    cmpq $25,-280(%rbp); jne 12f
121: lea s_push_rdx(%rip),%rsi; call emits; incq -48(%rbp)
12: incq -48(%rbp); inc %rbx
    mov $44,%rdi; call acceptc; jmp 1b
2:  cmpq $0,-288(%rbp); jne dc_push_last
    # last arg: wide word (>=6) pushes like the rest; else straight
    # into its arg reg(s); len first, ptr dest may be %rdx
    cmpq $6,-48(%rbp); jae dc_push_last
    cmpq $5,-48(%rbp); jne 23f
    cmpq $8,-280(%rbp); je dc_push_last
    cmpq $21,-280(%rbp); je dc_push_last; cmpq $22,-280(%rbp); je dc_push_last
    cmpq $23,-280(%rbp); je dc_push_last; cmpq $24,-280(%rbp); je dc_push_last
    cmpq $25,-280(%rbp); je dc_push_last
23: mov -48(%rbp),%rax; inc %rax; mov %rax,-264(%rbp)
    cmpq $8,-280(%rbp); je 211f
    cmpq $21,-280(%rbp); je 211f; cmpq $22,-280(%rbp); je 211f
    cmpq $23,-280(%rbp); je 211f; cmpq $24,-280(%rbp); je 211f
    cmpq $25,-280(%rbp); jne 21f
211: incq -264(%rbp)
    lea s_mov_rdx(%rip),%rsi; call emits
    mov -48(%rbp),%rcx; inc %rcx; lea argregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi; call emits
    lea s_nl(%rip),%rsi; call emits
21: lea s_movstore2(%rip),%rsi; call emits
    mov -48(%rbp),%rcx; lea argregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi; call emits
    lea s_nl(%rip),%rsi; call emits; inc %rbx
    mov $41,%rdi; call expectc; jmp 3f
dc_extra_check:
    cmpq $0,-288(%rbp); je die_type
    cmp $12,%rbx; jae die_type
    movq $0,hint_kind(%rip); movq $0,hint_aux(%rip)
    movq $-1,expr_target(%rip); call clear_expr_targ
    push %rbx; mov $44,%rdi; call bare_var_ahead; pop %rbx
    cmp $0,%rax; jge dc_extra_bare
    push %rbx; mov $41,%rdi; call bare_var_ahead; pop %rbx
    cmp $0,%rax; jge dc_extra_bare
    push %rbx; call paren_bare_ahead; pop %rbx
dc_extra_bare:
    mov %rax,-56(%rbp)
    lea -160(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    push %rbx; call parse_expr; pop %rbx
    lea arg_targets(%rip),%rcx; mov expr_target(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    lea -256(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    mov -56(%rbp),%rdi; call pin_push
    mov expr_type(%rip),%rax; mov %rax,-280(%rbp)
    call dc_va_word_ok; test %rax,%rax; jz die_ffi
    mov -8(%rbp),%rax; mov %rbx,%rcx; sub 24(%rax),%rcx
    mov -328(%rbp),%rax; shl $4,%rax; add %rcx,%rax
    lea va_types(%rip),%rcx; mov -280(%rbp),%rdx; mov %rdx,(%rcx,%rax,8)
    jmp dc_nomove
dc_va_word_ok: # rax kind -> rax 1/0 one-word vararg extra
    cmp $1,%rax; je 8f; cmp $2,%rax; je 8f
    cmp $28,%rax; je 8f; cmp $48,%rax; je 8f
    cmp $4,%rax; je 8f; cmp $5,%rax; je 8f
    cmp $11,%rax; je 8f; cmp $12,%rax; je 8f
    cmp $26,%rax; je 8f; cmp $27,%rax; je 8f
    cmp $29,%rax; je 8f; cmp $30,%rax; je 8f
    cmp $31,%rax; je 8f; cmp $32,%rax; je 8f
    cmp $36,%rax; je 8f; cmp $37,%rax; je 8f
    cmp $38,%rax; jb 9f; cmp $47,%rax; ja 9f
8:  mov $1,%rax; ret
9:  xor %eax,%eax; ret
dc_push_last:
    lea s_push(%rip),%rsi; call emits
    cmpq $8,-280(%rbp); je 221f
    cmpq $21,-280(%rbp); je 221f; cmpq $22,-280(%rbp); je 221f
    cmpq $23,-280(%rbp); je 221f; cmpq $24,-280(%rbp); je 221f
    cmpq $25,-280(%rbp); jne 22f
221: lea s_push_rdx(%rip),%rsi; call emits; incq -48(%rbp)
22: incq -48(%rbp); mov -48(%rbp),%rax; mov %rax,-264(%rbp); inc %rbx
    mov $41,%rdi; call expectc
3:  mov -64(%rbp),%rax; mov %rax,pin_count(%rip)
    cmpq $0,-288(%rbp); jne dc_va_count
    mov -8(%rbp),%rax; cmp 24(%rax),%rbx; jne die_type; jmp dc_count_ok
dc_va_count:
    mov -8(%rbp),%rax; cmp 24(%rax),%rbx; jb die_type
    cmpq $12,-264(%rbp); ja die_type
dc_count_ok:
    # CL14: pushed words = -48 (non-last) ; total -200 includes
    # a last arg placed straight into regs when words<=6.
    movq $0,-272(%rbp)
    cmpq $6,-264(%rbp); ja dc_wide_setup
    mov -48(%rbp),%rdi; xor %rsi,%rsi; call emit_call_setup
    jmp 5f
dc_wide_setup:
    mov -264(%rbp),%rdi; mov $1,%rsi; call emit_call_setup
    mov %rax,-272(%rbp)
5:  cmpq $1,-320(%rbp); je 51f
    cmpq $0,-40(%rbp); je 51f
    lea s_lea_minus(%rip),%rsi; call emits
    mov -32(%rbp),%rax; add -40(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_rbp_r10(%rip),%rsi; call emits
51: cmpq $0,-272(%rbp); jne 53f; call emit_xmm_spill
53: cmpq $0,-288(%rbp); je dc_va_done
    movq $0,-336(%rbp); mov -304(%rbp),%rax; mov %rax,-344(%rbp)
    movq $1,-352(%rbp)
dc_va_loop:
    mov -8(%rbp),%rax; mov %rbx,%rcx; sub 24(%rax),%rcx
    cmp %rcx,-336(%rbp); jae dc_va_r10
    mov -328(%rbp),%rax; shl $4,%rax; add -336(%rbp),%rax
    lea va_types(%rip),%rcx; mov (%rcx,%rax,8),%rax; mov %rax,-360(%rbp)
    cmp $28,%rax; je dc_va_float; cmp $48,%rax; je dc_va_float
    jmp dc_va_next
dc_va_float:
    lea va_masks(%rip),%rcx; mov -328(%rbp),%rax; shl $1,%rax
    mov -352(%rbp),%rdx; add %rdx,(%rcx,%rax,8)
    cmpq $48,-360(%rbp); jne dc_va_pre
    mov -352(%rbp),%rdx; add %rdx,8(%rcx,%rax,8)
dc_va_pre:
    cmpq $8,-344(%rbp); jae dc_va_xnext
    cmpq $48,-360(%rbp); je dc_va_movd
    lea s_va_movq_sp(%rip),%rsi; call emits; jmp dc_va_src
dc_va_movd:
    lea s_va_movd_sp(%rip),%rsi; call emits
dc_va_src:
    mov -296(%rbp),%rax; add -336(%rbp),%rax; mov %rax,-368(%rbp)
    cmp $6,%rax; jae dc_va_stack
    lea argregs(%rip),%rcx; mov (%rcx,%rax,8),%rsi; call emits
    lea s_va_comma_xmm(%rip),%rsi; call emits
    jmp dc_va_xnum
dc_va_stack:
    sub $6,%rax; imul $8,%rax; call emitnum
    lea s_va_rsp_comma(%rip),%rsi; call emits
dc_va_xnum:
    mov -344(%rbp),%rax; call emitnum
    cmpq $48,-360(%rbp); jne dc_va_nl
    lea s_va_cvt(%rip),%rsi; call emits
    mov -344(%rbp),%rax; call emitnum
    lea s_va_comma_xmm2(%rip),%rsi; call emits
    mov -344(%rbp),%rax; call emitnum
dc_va_nl:
    lea s_nl(%rip),%rsi; call emits
dc_va_xnext:
    incq -344(%rbp)
dc_va_next:
    shlq -352(%rbp); incq -336(%rbp); jmp dc_va_loop
dc_va_r10:
    lea s_va_mov_imm(%rip),%rsi; call emits
    mov -8(%rbp),%rax; mov %rbx,%rcx; sub 24(%rax),%rcx; mov %rcx,%rax
    lea va_masks(%rip),%rcx; mov -328(%rbp),%rdx; shl $1,%rdx
    mov (%rcx,%rdx,8),%rsi; imul $256,%rsi; add %rsi,%rax
    mov 8(%rcx,%rdx,8),%rsi; imul $16777216,%rsi; add %rsi,%rax
    call emitnum
    lea s_va_r10_nl(%rip),%rsi; call emits
    mov -328(%rbp),%rax; mov %rax,va_depth(%rip)
dc_va_done:
    lea s_call(%rip),%rsi; call emits
    mov 16(%rbp),%rax; mov 8(%rbp),%rdx; call emitfnlabel; lea s_nl(%rip),%rsi; call emits
    cmpq $0,-272(%rbp); jne 54f; call emit_xmm_restore; jmp 55f
54: mov -272(%rbp),%rdi; mov $1,%rsi; call emit_call_teardown
55:
    cmpq $4,regcount(%rip); jbe 92f
    cmpq $5,regcount(%rip); jbe 93f
    lea s_pop_r11(%rip),%rsi; call emits; jmp 94f
93: lea s_add8_rsp(%rip),%rsi; call emits
94: lea s_pop_r10(%rip),%rsi; call emits
92:
    # release temporary borrows created for this call's args
    mov -16(%rbp),%rcx
6:  cmp callborrow_count(%rip),%rcx; jae 7f
    lea callborrows(%rip),%rax; mov (%rax,%rcx,8),%rax; push %rcx; call varentry
    pop %rcx; lea callborrow_mut(%rip),%rdx; cmpq $0,(%rdx,%rcx,8); je 61f
    cmpq $0,56(%rax); jle 98f; decq 56(%rax)
98:
    push %rcx; lea callborrows(%rip),%rax; mov (%rax,%rcx,8),%rax
    push %rax; call rng_mark; pop %rax; call rng_kill_var
    lea elem_flags(%rip),%rcx; movq $0,(%rcx,%rax,8); pop %rcx; jmp 62f
61: decq 48(%rax)
62: inc %rcx; jmp 6b
7:  call chk_invalidate
    mov -16(%rbp),%rax; mov %rax,callborrow_count(%rip)
    mov -24(%rbp),%rax; mov %rax,borrow_mode(%rip)
    push %rdx
    mov -8(%rbp),%rax; mov 16(%rax),%rcx; mov 80(%rax),%rdx
    mov %rdx,expr_aux(%rip)
    movq $0,expr_origin(%rip); movq $0,expr_pending(%rip); movq $-1,expr_target(%rip)
    call clear_expr_targ
    mov -8(%rbp),%rax; mov 328(%rax),%rax; cmp $0,%rax; jl 71f
    mov %rax,-56(%rbp)
    # &mut return from bare &mut holder arg: transfer (holder moved)
    mov -8(%rbp),%rax; mov 16(%rax),%rax; call is_mut_ref_type
    test %rax,%rax; jz dc_ret_pending
    lea -160(%rbp),%rcx; mov -56(%rbp),%rax; mov (%rcx,%rax,8),%rax
    cmp $0,%rax; jl dc_ret_pending
    mov %rax,-48(%rbp)
    call varentry; mov 24(%rax),%rax; call is_mut_ref_type
    test %rax,%rax; jz dc_ret_pending
    mov -48(%rbp),%rdi; call copy_var_targets_expr
    mov -48(%rbp),%rcx; lea moved_flags(%rip),%rax; movq $1,(%rax,%rcx,8)
    mov -48(%rbp),%rdi; call clear_var_targets
    movq $2,expr_origin(%rip); movq $0,expr_pending(%rip)
    jmp 71f
dc_ret_pending:
    lea -256(%rbp),%rcx; mov -56(%rbp),%rax; mov (%rcx,%rax,8),%rdi
    call set_expr_targ_single
    movq $2,expr_origin(%rip); movq $1,expr_pending(%rip)
71: mov -8(%rbp),%rax; mov 16(%rax),%rcx
    call clear_const; mov %rcx,expr_type(%rip); pop %rdx
    pop %rbx; leave; call fdest_pop_restore; add $16,%rsp; ret
# Sync struct names (Atomic/Mutex/Channel trilingual)
sync_name: # rax ptr rdx len -> rax 1/0
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rax,-8(%rbp); mov %rdx,-16(%rbp); xor %rbx,%rbx
1:  cmp $9,%rbx; jae 9f
    lea sync_tab(%rip),%rax; mov (%rax,%rbx,8),%rdi
    xor %rcx,%rcx
2:  cmpb $0,(%rdi,%rcx); je 3f; inc %rcx; jmp 2b
3:  cmp -16(%rbp),%rcx; jne 8f
    mov -8(%rbp),%rsi; xor %rcx,%rcx
4:  cmp -16(%rbp),%rcx; jae 7f
    mov (%rsi,%rcx),%al; cmp %al,(%rdi,%rcx); jne 8f; inc %rcx; jmp 4b
7:  mov $1,%rax; jmp 10f
8:  inc %rbx; jmp 1b
9:  xor %eax,%eax
10: pop %rbx; leave; ret
# thread_spawn(worker, arg): safe form, Send/Sync checked .
# Worker: safe fn(i64|bool|&SyncStruct) -> i64, defined before use.
# Emits call to std thread_spawn_raw(fn_addr, arg) -> ctl i64.
do_spawn_sized: # name ptr/len on stack
    movq $1,spawn_sized(%rip); jmp do_spawn
do_spawn: # name ptr/len on stack
    call fdest_push_clear
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx
    mov 16(%rbp),%rax; mov 8(%rbp),%rdx; add %rdx,pos(%rip)
    mov $40,%rdi; call expectc
    call peekident; test %rdx,%rdx; jz die_thread
    mov %rax,-8(%rbp); mov %rdx,-16(%rbp); add %rdx,pos(%rip)
    call find_fn; cmp $0,%rax; jl die_thread
    imul $384,%rax; lea fns(%rip),%rcx; add %rcx,%rax; mov %rax,-24(%rbp)
    cmpq $1,24(%rax); jne die_thread
    cmpq $1,16(%rax); jne die_thread
    cmpq $0,272(%rax); jne die_thread
    cmpq $0,280(%rax); jne die_thread
    mov 32(%rax),%rcx; mov %rcx,-32(%rbp)
    mov 88(%rax),%rcx; mov %rcx,-40(%rbp)
    cmpq $1,-32(%rbp); je 1f; cmpq $2,-32(%rbp); je 1f
    cmpq $28,-32(%rbp); je 1f
    cmpq $4,-32(%rbp); je 1f; cmpq $26,-32(%rbp); je 1f
    cmpq $29,-32(%rbp); je 1f
    cmpq $5,-32(%rbp); je die_sendsync; cmpq $12,-32(%rbp); je die_sendsync
    cmpq $27,-32(%rbp); je die_sendsync; cmpq $30,-32(%rbp); je die_sendsync
    cmpq $32,-32(%rbp); je die_sendsync
    cmpq $36,-32(%rbp); je die_sendsync; cmpq $37,-32(%rbp); je die_sendsync
    cmpq $11,-32(%rbp); je 11f
    cmpq $31,-32(%rbp); jne die_thread
    mov $7,%rdi; mov -40(%rbp),%rsi; mov $2,%rdx; xor %rcx,%rcx
    call lang_type_auto; test %rax,%rax; jz die_sendsync; jmp 1f
11: mov $6,%rdi; mov -40(%rbp),%rsi; mov $2,%rdx; xor %rcx,%rcx
    call lang_type_auto; test %rax,%rax; jz die_sendsync
1:  mov $44,%rdi; call expectc
    call parse_expr
    mov expr_type(%rip),%rax; cmp -32(%rbp),%rax; jne die_thread
    cmpq $11,-32(%rbp); je 12f
    cmpq $31,-32(%rbp); jne 13f
12: mov expr_aux(%rip),%rax; cmp -40(%rbp),%rax; jne die_thread
13: cmpq $0,spawn_sized(%rip); je 2f
    lea s_push(%rip),%rsi; call emits
    mov $44,%rdi; call expectc
    call parse_expr
    cmpq $1,expr_type(%rip); jne die_thread
    lea s_push(%rip),%rsi; call emits
2:  mov $41,%rdi; call expectc
    cmpq $0,spawn_sized(%rip); jne 14f
    lea s_raw_spawn(%rip),%rax; mov $16,%rdx; jmp 15f
14: lea s_raw_spawn_sized(%rip),%rax; mov $22,%rdx
15: call find_fn; cmp $0,%rax; jl die_thread
    imul $384,%rax; lea fns(%rip),%rcx; add %rcx,%rax; mov %rax,-48(%rbp)
    cmpq $4,regcount(%rip); jbe 3f
    lea s_push_r10(%rip),%rsi; call emits
3:  cmpq $5,regcount(%rip); jbe 4f
    lea s_push_r11(%rip),%rsi; call emits
4:  cmpq $0,spawn_sized(%rip); jne 16f
    lea s_push(%rip),%rsi; call emits
16: lea s_lea_str(%rip),%rsi; call emits
    mov -8(%rbp),%rax; mov -16(%rbp),%rdx; call emitfnlabel
    cmpq $0,spawn_sized(%rip); jne 17f
    lea s_rip_rdi(%rip),%rsi; call emits
    lea s_pop_rsi(%rip),%rsi; call emits; jmp 18f
17: lea s_pop_rdx_rsi(%rip),%rsi; call emits
18: movq $0,spawn_sized(%rip)
    call emit_xmm_spill; lea s_call(%rip),%rsi; call emits
    mov -48(%rbp),%rax; mov (%rax),%rax; mov -48(%rbp),%rcx; mov 8(%rcx),%rdx; call emitfnlabel
    lea s_nl(%rip),%rsi; call emits; call emit_xmm_restore
    cmpq $5,regcount(%rip); jbe 5f
    lea s_pop_r11(%rip),%rsi; call emits
5:  cmpq $4,regcount(%rip); jbe 6f
    lea s_pop_r10(%rip),%rsi; call emits
6:  call rng_kill_all; call chk_invalidate; call clear_const
    movq $1,expr_type(%rip); movq $0,expr_aux(%rip)
    pop %rbx; leave; call fdest_pop_restore; add $16,%rsp; ret
# builtins (unsafe primitives, trilingual): syscall(n,a,b,c) load8/store8
# load64/store64 (qword index) arg(i) argc() str_ptr(&str)
emit_memcpy_const: # rax=k 0..16, rcx=len rsi=src rdi=dst; head/tail chunk copy (loads before stores, mirrors stage1)
    push %rbx; push %r12; mov %rax,%r12
    lea s_mov_rcx_rax(%rip),%rsi; call emits
    cmpq $0,%r12; je 9f
    cmpq $1,%r12; jne 1f
    lea s_mc1(%rip),%rsi; call emits; jmp 9f
1:  mov $2,%rbx
    cmpq $4,%r12; jb 2f; mov $4,%rbx
2:  cmpq $8,%r12; jb 3f; mov $8,%rbx
3:  cmpq $8,%rbx; jne 4f; lea s_mc8a(%rip),%rsi; jmp 6f
4:  cmpq $4,%rbx; jne 5f; lea s_mc4a(%rip),%rsi; jmp 6f
5:  lea s_mc2a(%rip),%rsi
6:  call emits; mov %r12,%rax; sub %rbx,%rax; call emitnum
    cmpq $8,%rbx; jne 4f; lea s_mc8b(%rip),%rsi; jmp 6f
4:  cmpq $4,%rbx; jne 5f; lea s_mc4b(%rip),%rsi; jmp 6f
5:  lea s_mc2b(%rip),%rsi
6:  call emits; mov %r12,%rax; sub %rbx,%rax; call emitnum
    lea s_mc_post(%rip),%rsi; call emits
9:  pop %r12; pop %rbx; ret
do_builtin: # rax kw id 24..31, name ptr/len on stack
    cmpq $0,unsafe_depth(%rip); je die_unsafe
    push %rax; call fdest_push_clear; pop %rax
    movq $1,loop_dirty(%rip)
    push %rbp; mov %rsp,%rbp; sub $160,%rsp; mov %rbx,-80(%rbp)
    mov %rax,-8(%rbp); movq $0,-104(%rbp); movq $1,-112(%rbp); movq $0,-120(%rbp)
    mov 16(%rbp),%rax; mov 8(%rbp),%rdx; add %rdx,pos(%rip)
    mov $40,%rdi; call expectc
    cmpq $24,-8(%rbp); jne 20f; cmpq $5,regcount(%rip); jbe 20f
    lea s_push_r11(%rip),%rsi; call emits
20: cmpq $109,-8(%rbp); je bi_fnword
    cmpq $110,-8(%rbp); je bi_fnword
    cmpq $51,-8(%rbp); je bi_fnaddr
    cmpq $53,-8(%rbp); je bi_pause
    cmpq $134,-8(%rbp); je bi_tls
    cmpq $139,-8(%rbp); je bi_hostsyms
    cmpq $54,-8(%rbp); je bi_fence
    cmpq $45,-8(%rbp); je bi_preserve
    cmpq $52,-8(%rbp); je bi_preserve
    cmpq $133,-8(%rbp); je bi_preserve
    cmpq $108,-8(%rbp); je bi_preserve
    cmpq $111,-8(%rbp); je bi_preserve
    cmpq $115,-8(%rbp); jb 203f; cmpq $124,-8(%rbp); jbe bi_preserve
203: cmpq $56,-8(%rbp); jne 201f
bi_preserve:
    cmpq $4,regcount(%rip); jbe 202f
    lea s_push_r10(%rip),%rsi; call emits
202: cmpq $5,regcount(%rip); jbe 201f
    lea s_push_r11(%rip),%rsi; call emits
201: cmpq $39,-8(%rbp); je bi_trap
    cmpq $30,-8(%rbp); je bi_argc
    cmpq $31,-8(%rbp); je bi_strptr
    cmpq $29,-8(%rbp); je bi_arg
    # arg count: syscall 4, load 2, store 3
    movq $2,-16(%rbp)
    cmpq $115,-8(%rbp); jb 204f; cmpq $124,-8(%rbp); ja 204f
    # R28 wide call_ptr4..8 / dl_call4..8: sym + arity words
    mov -8(%rbp),%rax
    cmp $119,%rax; ja 205f; sub $110,%rax; jmp 206f
205: cmp $122,%rax; ja 207f; sub $113,%rax; jmp 206f
207: sub $118,%rax
206: mov %rax,-16(%rbp); jmp 2f
204:
    cmpq $24,-8(%rbp); jne 1f; movq $4,-16(%rbp); jmp 2f
1:  cmpq $45,-8(%rbp); jne 12f; movq $7,-16(%rbp); jmp 2f
12: cmpq $49,-8(%rbp); jne 13f; movq $4,-16(%rbp); jmp 2f
13: cmpq $55,-8(%rbp); jne 14f; movq $1,-16(%rbp); jmp 2f
14: cmpq $47,-8(%rbp); je 11f; cmpq $48,-8(%rbp); je 11f
    cmpq $50,-8(%rbp); je 11f; cmpq $56,-8(%rbp); je 11f
    cmpq $111,-8(%rbp); jne 141f; movq $4,-16(%rbp); jmp 2f
141: cmpq $133,-8(%rbp); jne 142f; movq $1,-16(%rbp); jmp 2f
142: cmpq $46,-8(%rbp); je bi_direct; cmpq $52,-8(%rbp); je 2f; cmpq $108,-8(%rbp); je 11f
    cmpq $112,-8(%rbp); je 2f
    cmpq $113,-8(%rbp); jne 15f; movq $3,-16(%rbp); jmp 2f
15: cmpq $38,-8(%rbp); je 11f
    cmpq $26,-8(%rbp); je 11f; cmpq $28,-8(%rbp); jne bi_direct
11: movq $3,-16(%rbp)
    cmpq $47,-8(%rbp); je bi_direct
    cmpq $48,-8(%rbp); je bi_direct
    cmpq $50,-8(%rbp); je bi_direct
    cmpq $45,-8(%rbp); jae 2f
bi_direct:
    # direct simple args: var/field/const -> target regs, no push/pop
    mov pos(%rip),%rax; mov %rax,-24(%rbp); xor %rbx,%rbx
bi_scan: cmp -16(%rbp),%rbx; jb bi_arg1
    call peekc; cmp $41,%rax; jne bi_fail; jmp bi_emit
bi_arg1:
    call skip; movq $0,bi_cast_close(%rip)
    call peekident; test %rdx,%rdx; jz bi_arg2
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    cmp $61,%rax; jne bi_arg2
    add %rdx,pos(%rip); call skip; call peekc; cmp $58,%rax; jne bi_fail
    incq pos(%rip); call peekc; cmp $58,%rax; jne bi_fail
    incq pos(%rip); call peekc; cmp $60,%rax; jne bi_fail
    incq pos(%rip); call skip; call peekident; test %rdx,%rdx; jz bi_fail
    add %rdx,pos(%rip); call skip; call peekc; cmp $62,%rax; jne bi_fail
    incq pos(%rip); call skip; call peekc; cmp $40,%rax; jne bi_fail
    incq pos(%rip); movq $1,bi_cast_close(%rip)
bi_arg2:
    cmp $1,%rbx; jne bi_arg2o
    cmpq $25,-8(%rbp); jb bi_arg2o; cmpq $28,-8(%rbp); ja bi_arg2o
    cmpq $0,bi_cast_close(%rip); jne bi_arg2o
    # index pattern var[*2|*4][+/-const] (mirrors stage1): kind 3
    call skip; mov pos(%rip),%rax; mov %rax,-144(%rbp)
    mov $1,%rdi; xor %rsi,%rsi; push %rbx; call rhs_var; pop %rbx
    test %rax,%rax; jz bi_pat_fail
    mov %rax,-136(%rbp); movq $1,-112(%rbp); movq $0,-120(%rbp)
    call peekc; cmp $42,%rax; je bi_pat_mul
    cmp $43,%rax; je bi_pat_add; cmp $45,%rax; je bi_pat_sub
    jmp bi_pat_end
bi_pat_mul:
    incq pos(%rip); call scan_number; test %rdx,%rdx; jz bi_pat_fail
    cmp $2,%rax; je bi_pat_mok; cmp $4,%rax; jne bi_pat_fail
bi_pat_mok: mov %rax,-112(%rbp)
    call peekc; cmp $43,%rax; je bi_pat_add; cmp $45,%rax; je bi_pat_sub
    jmp bi_pat_end
bi_pat_add: movq $1,-128(%rbp); jmp bi_pat_num
bi_pat_sub: movq $-1,-128(%rbp)
bi_pat_num:
    incq pos(%rip); call scan_number; test %rdx,%rdx; jz bi_pat_fail
    cmp $1000000,%rax; ja bi_pat_fail
    imul -128(%rbp),%rax; mov %rax,-120(%rbp)
bi_pat_end:
    call peekc; cmp $44,%rax; je bi_pat_ok; cmp $41,%rax; jne bi_pat_fail
bi_pat_ok:
    lea -72(%rbp),%rcx; movq $3,8(%rcx)
    lea -48(%rbp),%rcx; mov -136(%rbp),%rax; mov %rax,8(%rcx)
    jmp bi_sep
bi_pat_fail:
    mov -144(%rbp),%rax; mov %rax,pos(%rip)
bi_arg2o:
    call skip; call peekc
    cmp $48,%rax; jb bi_sv; cmp $57,%rax; ja bi_sv
    call scan_number; test %rdx,%rdx; jz bi_fail
    lea -72(%rbp),%rcx; movq $2,(%rcx,%rbx,8)
    lea -48(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    cmp $2,%rbx; jne bi_sep
    mov %rax,-88(%rbp); mov %rax,-96(%rbp); movq $3,-104(%rbp); jmp bi_sep
bi_sv: mov $1,%rdi; xor %rsi,%rsi; push %rbx; call rhs_var; pop %rbx
    test %rax,%rax; jz bi_fail
    lea -72(%rbp),%rcx; movq $1,(%rcx,%rbx,8)
    lea -48(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    cmp $2,%rbx; jne bi_sep
    cmpq $0,rhs_idx(%rip); jl bi_sep
    mov rhs_idx(%rip),%rcx
    lea rng_lo(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,-88(%rbp)
    lea rng_hi(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,-96(%rbp)
    lea rng_flags(%rip),%rax; mov (%rax,%rcx,8),%rax; mov %rax,-104(%rbp)
bi_sep:
    cmpq $0,bi_cast_close(%rip); je bi_sep2
    call skip; call peekc; cmp $41,%rax; jne bi_fail
    incq pos(%rip); movq $0,bi_cast_close(%rip)
bi_sep2: inc %rbx; cmp -16(%rbp),%rbx; jae bi_scan
    push %rbx; mov $44,%rdi; call acceptc; pop %rbx
    test %rax,%rax; jz bi_fail; jmp bi_scan
bi_fail: mov -24(%rbp),%rax; mov %rax,pos(%rip); jmp 2f
bi_emit: mov $41,%rdi; call expectc; xor %rbx,%rbx
    # direct addressing load8/store8/load64/store64: base/index
    # reg, stack or field; index pattern var[*2|*4][+/-const]
    cmpq $25,-8(%rbp); jb bi_el; cmpq $28,-8(%rbp); ja bi_el
    lea -72(%rbp),%rcx; cmpq $1,(%rcx); jne bi_el
    lea -72(%rbp),%rcx; cmpq $3,8(%rcx); ja bi_el
    cmpq $0,8(%rcx); je bi_el
bi_dir_idxok:
    # store src validated before any prelim emit (bi_el fallback)
    cmpq $25,-8(%rbp); je bi_dir_pre
    cmpq $27,-8(%rbp); je bi_dir_pre
    lea -72(%rbp),%rcx; cmpq $1,16(%rcx); je bi_dir_pre
    cmpq $2,16(%rcx); jne bi_el
    lea -48(%rbp),%rcx; mov 16(%rcx),%rax; mov %rax,%rcx
    movslq %ecx,%rcx; cmp %rcx,%rax; jne bi_el
bi_dir_pre:
    lea -48(%rbp),%rcx; cmpq $1,(%rcx); jb bi_dir_pbase
    cmpq $6,(%rcx); jbe bi_dir_pidx
bi_dir_pbase:
    lea s_mov_sp(%rip),%rsi; call emits
    lea -48(%rbp),%rcx; mov (%rcx),%rax; call emit_var_operand
    lea s_comma_rax_nl(%rip),%rsi; call emits
bi_dir_pidx:
    lea -72(%rbp),%rcx; cmpq $2,8(%rcx); je bi_dir_pdone
    cmpq $1,-112(%rbp); jne bi_dir_pmov
    lea -48(%rbp),%rcx; cmpq $1,8(%rcx); jb bi_dir_pmov
    cmpq $6,8(%rcx); jbe bi_dir_pdone
bi_dir_pmov:
    lea s_mov_sp(%rip),%rsi; call emits
    lea -48(%rbp),%rcx; mov 8(%rcx),%rax; call emit_var_operand
    lea s_comma_rcx_nl(%rip),%rsi; call emits
    cmpq $1,-112(%rbp); je bi_dir_pdone
    lea s_shl(%rip),%rsi; call emits
    mov $1,%rax; cmpq $4,-112(%rbp); jne bi_dir_psh
    mov $2,%rax
bi_dir_psh:
    cmpq $27,-8(%rbp); jb bi_dir_psh2; add $3,%rax
bi_dir_psh2:
    call emitnum; lea s_comma_rcx_nl(%rip),%rsi; call emits
bi_dir_pdone:
    cmpq $25,-8(%rbp); je bi_dir_load
    cmpq $27,-8(%rbp); je bi_dir_load
bi_dir_src:
    lea -72(%rbp),%rcx; cmpq $2,16(%rcx); je bi_dir_sconst
    lea -48(%rbp),%rcx; cmpq $1,16(%rcx); jb bi_dir_smem
    cmpq $6,16(%rcx); ja bi_dir_smem
    cmpq $26,-8(%rbp); je bi_dir_sbyte
    lea s_mov_sp(%rip),%rsi; call emits
    lea -48(%rbp),%rcx; mov 16(%rcx),%rax; call emit_var_operand
    jmp bi_dir_dest
bi_dir_sbyte:
    lea s_mov_sp(%rip),%rsi; call emits
    lea -48(%rbp),%rcx; mov 16(%rcx),%rax; dec %rax
    lea varbregs(%rip),%rsi; mov (%rsi,%rax,8),%rsi; call emits
    jmp bi_dir_dest
bi_dir_smem:
    lea s_mov_sp(%rip),%rsi; call emits
    lea -48(%rbp),%rcx; mov 16(%rcx),%rax; call emit_var_operand
    lea s_comma_rdx(%rip),%rsi; call emits
    cmpq $26,-8(%rbp); je bi_dir_sdl
    lea s_mov_rdx(%rip),%rsi; call emits; jmp bi_dir_addr2
bi_dir_sdl:
    lea s_bi_store8p(%rip),%rsi; call emits; jmp bi_dir_addr2
bi_dir_sconst:
    cmpq $26,-8(%rbp); je bi_dir_scb
    lea s_movqimm(%rip),%rsi; call emits
    lea -48(%rbp),%rcx; mov 16(%rcx),%rax; call emit_snum
    jmp bi_dir_dest
bi_dir_scb:
    lea s_movb_imm(%rip),%rsi; call emits
    lea -48(%rbp),%rcx; mov 16(%rcx),%rax; and $255,%rax; call emitnum
bi_dir_dest:
    lea s_comma(%rip),%rsi; call emits
bi_dir_addr2:
    call bi_dir_addr
    lea s_nl(%rip),%rsi; call emits
    cmpq $0,expr_unused(%rip); je bi_dir_res
    movq $0,expr_unused(%rip); jmp 9f
bi_dir_res:
    lea -72(%rbp),%rcx; cmpq $2,16(%rcx); je bi_dir_rconst
    lea -48(%rbp),%rcx; cmpq $1,16(%rcx); jb bi_dir_rmem
    cmpq $6,16(%rcx); ja bi_dir_rmem
    lea s_mov_sp(%rip),%rsi; call emits
    lea -48(%rbp),%rcx; mov 16(%rcx),%rax; call emit_var_operand
    lea s_comma_rax_nl(%rip),%rsi; call emits; jmp 9f
bi_dir_rmem:
    lea s_mov_rdx_rax(%rip),%rsi; call emits; jmp 9f
bi_dir_rconst:
    lea s_movimm(%rip),%rsi; call emits
    lea -48(%rbp),%rcx; mov 16(%rcx),%rax; call emit_snum
    lea s_comma_rax_nl(%rip),%rsi; call emits; jmp 9f
bi_dir_load:
    cmpq $25,-8(%rbp); je bi_dir_l8
    lea s_mov_sp(%rip),%rsi; call emits; jmp bi_dir_laddr
bi_dir_l8:
    lea s_movzbq_sp(%rip),%rsi; call emits
bi_dir_laddr:
    call bi_dir_addr
    lea s_comma_rax_nl(%rip),%rsi; call emits; jmp 9f
bi_dir_addr: # disp(base[,index[,8]]) no newline; caller frame -48/-72
    push %rbx
    lea -72(%rbp),%rcx; cmpq $2,8(%rcx); je bi_da_const
    cmpq $3,8(%rcx); jne bi_da_disp0
    mov -120(%rbp),%rax; jmp bi_da_disp
bi_da_const:
    lea -48(%rbp),%rcx; mov 8(%rcx),%rax
bi_da_disp:
    cmpq $25,-8(%rbp); je bi_da_d1
    cmpq $26,-8(%rbp); je bi_da_d1
    shl $3,%rax
bi_da_d1: call emit_snum
bi_da_disp0:
    lea s_lparen_c(%rip),%rsi; call emits
    lea -48(%rbp),%rcx; cmpq $1,(%rcx); jb bi_da_brax
    cmpq $6,(%rcx); ja bi_da_brax
    mov (%rcx),%rax; call emit_var_operand; jmp bi_da_idx
bi_da_brax:
    lea s_rax_only(%rip),%rsi; call emits
bi_da_idx:
    lea -72(%rbp),%rcx; cmpq $2,8(%rcx); je bi_da_rp
    lea s_comma(%rip),%rsi; call emits
    cmpq $1,-112(%rbp); jne bi_da_rcx
    lea -48(%rbp),%rcx; cmpq $1,8(%rcx); jb bi_da_rcx
    cmpq $6,8(%rcx); ja bi_da_rcx
    mov 8(%rcx),%rax; call emit_var_operand; jmp bi_da_scale
bi_da_rcx:
    lea s_rcx_only(%rip),%rsi; call emits
bi_da_scale:
    cmpq $1,-112(%rbp); jne bi_da_rp
    cmpq $25,-8(%rbp); je bi_da_rp
    cmpq $26,-8(%rbp); je bi_da_rp
    lea s_comma8_rp(%rip),%rsi; call emits; pop %rbx; ret
bi_da_rp:
    lea s_rp_c(%rip),%rsi; call emits; pop %rbx; ret
bi_el: cmp -16(%rbp),%rbx; jae bi_tail
    cmp $2,%rbx; jne bi_el0
    cmpq $48,-8(%rbp); jne bi_el0
    cmpq $0,expr_unused(%rip); je bi_el0
    cmpq $3,-104(%rbp); jne bi_el0
    mov -88(%rbp),%rax; cmp -96(%rbp),%rax; jne bi_el0
    inc %rbx; jmp bi_el
bi_el0:
    cmp $1,%rbx; jne bi_el2
    lea -72(%rbp),%rcx; cmpq $2,(%rcx,%rbx,8); jne bi_el2
    cmpq $28,-8(%rbp); jbe bi_elskip
    cmpq $46,-8(%rbp); jb bi_el2
    cmpq $50,-8(%rbp); ja bi_el2
bi_elskip: inc %rbx; jmp bi_el
bi_el2:
    lea -72(%rbp),%rcx; cmpq $2,(%rcx,%rbx,8); je bi_ec
    lea s_mov(%rip),%rsi; call emits
    lea -48(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; call emit_var_operand
    lea s_comma(%rip),%rsi; call emits; jmp bi_er
bi_ec: lea -48(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    mov %rax,%rcx; cltq; cmp %rcx,%rax; je bi_ec2
    lea s_movabs_pre(%rip),%rsi; call emits
    lea -48(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; call emit_snum
    lea s_comma(%rip),%rsi; call emits; jmp bi_er
bi_ec2: lea s_movimm(%rip),%rsi; call emits
    lea -48(%rbp),%rcx; mov (%rcx,%rbx,8),%rax; call emit_snum
    lea s_comma(%rip),%rsi; call emits
bi_er: cmpq $38,-8(%rbp); je bi_em
    lea bi_regs(%rip),%rsi; mov (%rsi,%rbx,8),%rsi; call emits; jmp bi_en
bi_em: lea bi_mregs(%rip),%rsi; mov (%rsi,%rbx,8),%rsi; call emits
bi_en: lea s_nl(%rip),%rsi; call emits; inc %rbx; jmp bi_el
bi_tail:
    lea -72(%rbp),%rcx; cmpq $2,8(%rcx); jne bi_tail_idx
    cmpq $28,-8(%rbp); jbe bi_td_ok
    cmpq $46,-8(%rbp); jb bi_tail_idx
    cmpq $50,-8(%rbp); ja bi_tail_idx
bi_td_ok:
    cmpq $46,-8(%rbp); je bi_td_load64
    cmpq $47,-8(%rbp); je bi_td_xchg; cmpq $50,-8(%rbp); je bi_td_xchg
    cmpq $48,-8(%rbp); je bi_td_xadd
    cmpq $25,-8(%rbp); je bi_td_load8
    cmpq $26,-8(%rbp); je bi_td_store8
    cmpq $27,-8(%rbp); je bi_td_load64
    lea s_bi_store64p(%rip),%rsi; call emits; jmp bi_td_disp64r
bi_td_load64: lea s_bi_load64p(%rip),%rsi; call emits
    lea -48(%rbp),%rcx; mov 8(%rcx),%rax; shl $3,%rax; call emit_snum
    lea s_bi_disp64s(%rip),%rsi; call emits; jmp 9f
bi_td_xchg: lea s_bi_xchgp(%rip),%rsi; call emits; jmp bi_td_disp64r
bi_td_xadd:
    cmpq $0,expr_unused(%rip); je bi_td_xadd2
    cmpq $3,-104(%rbp); jne bi_td_xadd2
    mov -88(%rbp),%rax; cmp -96(%rbp),%rax; jne bi_td_xadd2
    movq $0,expr_unused(%rip)
    lea s_bi_addp(%rip),%rsi; call emits
    mov -88(%rbp),%rax; call emit_snum
    lea s_comma(%rip),%rsi; call emits
    lea -48(%rbp),%rcx; mov 8(%rcx),%rax; shl $3,%rax; call emit_snum
    lea s_bi_disp8s(%rip),%rsi; call emits; jmp 9f
bi_td_xadd2: lea s_bi_xaddp(%rip),%rsi; call emits; jmp bi_td_disp64r
bi_td_load8: lea s_bi_load8p(%rip),%rsi; call emits
    lea -48(%rbp),%rcx; mov 8(%rcx),%rax; call emit_snum
    lea s_bi_disp64s(%rip),%rsi; call emits; jmp 9f
bi_td_store8: lea s_bi_store8p(%rip),%rsi; call emits
    lea -48(%rbp),%rcx; mov 8(%rcx),%rax; call emit_snum
    lea s_bi_disp8sr(%rip),%rsi; call emits; jmp 9f
bi_td_disp64r:
    lea -48(%rbp),%rcx; mov 8(%rcx),%rax; shl $3,%rax; call emit_snum
    lea s_bi_disp8sr(%rip),%rsi; call emits; jmp 9f
bi_tail_idx:
    cmpq $46,-8(%rbp); jne 41f; lea s_bi_load64d(%rip),%rsi; call emits; jmp 9f
41: cmpq $47,-8(%rbp); je 42f; cmpq $50,-8(%rbp); jne 43f
42: lea s_bi_xchgd(%rip),%rsi; call emits; jmp 9f
43: cmpq $48,-8(%rbp); jne 44f
    cmpq $0,expr_unused(%rip); je 431f
    cmpq $3,-104(%rbp); jne 431f
    mov -88(%rbp),%rax; cmp -96(%rbp),%rax; jne 431f
    movq $0,expr_unused(%rip)
    lea s_bi_addp(%rip),%rsi; call emits
    mov -88(%rbp),%rax; call emit_snum
    lea s_bi_addidx(%rip),%rsi; call emits; jmp 9f
431: lea s_bi_xaddd(%rip),%rsi; call emits; jmp 9f
44: cmpq $25,-8(%rbp); jne 5f; lea s_bi_load8d(%rip),%rsi; call emits; jmp 9f
5:  cmpq $26,-8(%rbp); jne 6f; lea s_bi_store8d(%rip),%rsi; call emits; jmp 9f
6:  cmpq $27,-8(%rbp); jne 7f; lea s_bi_load64d(%rip),%rsi; call emits; jmp 9f
7:  cmpq $38,-8(%rbp); jne 71f
    cmpq $0,hot_depth(%rip); je 72f
    cmpq $3,-104(%rbp); jne 72f
    mov -88(%rbp),%rax; cmp -96(%rbp),%rax; jne 72f
    cmp $0,%rax; jl 72f; cmp $16,%rax; ja 72f
    call emit_memcpy_const; jmp 9f
72: lea s_bi_memcpyd(%rip),%rsi; call emits; jmp 9f
71: lea s_bi_store64d(%rip),%rsi; call emits; jmp 9f
2:  xor %rbx,%rbx
21: cmp -16(%rbp),%rbx; jae 3f
    push %rbx; call parse_expr; pop %rbx
    cmp $2,%rbx; jne 211f
    mov expr_lo(%rip),%rax; mov %rax,-88(%rbp)
    mov expr_hi(%rip),%rax; mov %rax,-96(%rbp)
    mov expr_flags(%rip),%rax; mov %rax,-104(%rbp)
211: push %rbx; call check_i64_expr; pop %rbx
    push %rbx; lea s_push(%rip),%rsi; call emits; pop %rbx
    inc %rbx; mov $44,%rdi; call acceptc; jmp 21b
3:  mov $41,%rdi; call expectc
    cmpq $24,-8(%rbp); jne 4f
    lea s_bi_syscall(%rip),%rsi; call emits
    cmpq $5,regcount(%rip); jbe 9f
    lea s_pop_r11(%rip),%rsi; call emits; jmp 9f
4:  cmpq $25,-8(%rbp); jne 5f; lea s_bi_load8(%rip),%rsi; call emits; jmp 9f
5:  cmpq $26,-8(%rbp); jne 6f; lea s_bi_store8(%rip),%rsi; call emits; jmp 9f
6:  cmpq $27,-8(%rbp); jne 7f; lea s_bi_load64(%rip),%rsi; call emits; jmp 9f
7:  cmpq $45,-8(%rbp); jne 73f; lea s_bi_syscall6(%rip),%rsi; call emits; jmp bi_restore
73: cmpq $46,-8(%rbp); jne 74f; lea s_bi_atomic_load(%rip),%rsi; call emits; jmp 9f
74: cmpq $47,-8(%rbp); je 75f; cmpq $50,-8(%rbp); jne 76f
75: lea s_bi_atomic_store(%rip),%rsi; call emits; jmp 9f
76: cmpq $48,-8(%rbp); jne 77f; lea s_bi_atomic_add(%rip),%rsi; call emits; jmp 9f
77: cmpq $49,-8(%rbp); jne 78f; lea s_bi_atomic_cas(%rip),%rsi; call emits; jmp 9f
78: cmpq $133,-8(%rbp); jne 781f
    lea s_bi_call_ptr0_pops(%rip),%rsi; call emits
    call emit_xmm_spill; lea s_call_rcx(%rip),%rsi; call emits; call emit_xmm_restore
    jmp bi_restore
781: cmpq $52,-8(%rbp); jne 79f
    lea s_bi_call_ptr_pops(%rip),%rsi; call emits
    call emit_xmm_spill; lea s_call_rcx(%rip),%rsi; call emits; call emit_xmm_restore
    jmp bi_restore
79: cmpq $108,-8(%rbp); jne 792f
    lea s_bi_call_ptr2_pops(%rip),%rsi; call emits
    call emit_xmm_spill; lea s_call_rcx(%rip),%rsi; call emits; call emit_xmm_restore
    jmp bi_restore
792: cmpq $111,-8(%rbp); jne 791f
    lea s_bi_call_ptr3_pops(%rip),%rsi; call emits
    call emit_xmm_spill; lea s_call_rcx(%rip),%rsi; call emits; call emit_xmm_restore
    jmp bi_restore
791: cmpq $115,-8(%rbp); jb 793f; cmpq $124,-8(%rbp); ja 793f
    cmpq $9,-16(%rbp); jne 794f; lea s_bi_wide_r11(%rip),%rsi; call emits
794: cmpq $8,-16(%rbp); jb 795f; lea s_bi_wide_r10(%rip),%rsi; call emits
795: cmpq $7,-16(%rbp); jb 796f; lea s_bi_wide_r9(%rip),%rsi; call emits
796: cmpq $6,-16(%rbp); jb 797f; lea s_bi_wide_r8(%rip),%rsi; call emits
797: lea s_bi_wide_base(%rip),%rsi; call emits
    call emit_xmm_spill; lea s_bi_wide_pre(%rip),%rsi; call emits
    cmpq $8,-16(%rbp); jb 798f; lea s_bi_wide_stack(%rip),%rsi; call emits
    cmpq $9,-16(%rbp); jne 798f; lea s_bi_wide_stack8(%rip),%rsi; call emits
798: lea s_bi_wide_call(%rip),%rsi; call emits; call emit_xmm_restore
    jmp bi_restore
793: cmpq $55,-8(%rbp); jne 80f
    lea s_pop_rcx(%rip),%rsi; call emits; lea s_mov_rcx_rax(%rip),%rsi; call emits
    lea s_bi_runtime_cell(%rip),%rsi; call emits; jmp 9f
80: cmpq $56,-8(%rbp); jne 81f; lea s_bi_clone(%rip),%rsi; call emits; jmp bi_restore
81: cmpq $38,-8(%rbp); jne 71f
    cmpq $0,hot_depth(%rip); je 72f
    cmpq $3,-104(%rbp); jne 72f
    mov -88(%rbp),%rax; cmp -96(%rbp),%rax; jne 72f
    cmp $0,%rax; jl 72f; cmp $16,%rax; ja 72f
    push %rax; lea s_bi_memcpy_pops(%rip),%rsi; call emits; pop %rax
    call emit_memcpy_const; jmp 9f
72: lea s_bi_memcpy(%rip),%rsi; call emits; jmp 9f
71: cmpq $112,-8(%rbp); jne 711f; lea s_bi_load64_byte(%rip),%rsi; call emits; jmp 9f
711: cmpq $113,-8(%rbp); jne 712f; lea s_bi_store64_byte(%rip),%rsi; call emits; jmp 9f
712: lea s_bi_store64(%rip),%rsi; call emits; jmp 9f
bi_restore:
    cmpq $5,regcount(%rip); jbe 82f
    lea s_pop_r11(%rip),%rsi; call emits
82: cmpq $4,regcount(%rip); jbe 9f
    lea s_pop_r10(%rip),%rsi; call emits; jmp 9f
bi_fnword: # fn_code(f) / fn_env(f): fat fn value words
    call parse_expr; cmpq $23,expr_type(%rip); jne die_type
    mov $41,%rdi; call expectc
    cmpq $110,-8(%rbp); jne 9f
    lea s_mov_rdx_rax(%rip),%rsi; call emits; jmp 9f
bi_tls:
    mov $41,%rdi; call expectc
    lea s_bi_tls(%rip),%rsi; call emits; jmp 9f
bi_hostsyms: # R35 host_thread_syms(): pthread sym table addr
    mov $41,%rdi; call expectc
    lea s_bi_hostsyms(%rip),%rsi; call emits; jmp 9f
bi_pause:
    mov $41,%rdi; call expectc
    lea s_bi_pause(%rip),%rsi; call emits; jmp 9f
bi_fence:
    mov $41,%rdi; call expectc
    lea s_bi_fence(%rip),%rsi; call emits; jmp 9f
bi_fnaddr:
    call peekident; test %rdx,%rdx; jz die_thread
    push %rax; push %rdx; add %rdx,pos(%rip)
    mov 8(%rsp),%rax; mov (%rsp),%rdx; call find_fn; cmp $0,%rax; jl die_thread
    mov $41,%rdi; call expectc
    lea s_lea_str(%rip),%rsi; call emits
    pop %rdx; pop %rax; call emitfnlabel
    lea s_rip_rax(%rip),%rsi; call emits; jmp 9f
bi_trap:
    mov $41,%rdi; call expectc
    lea s_jmp_trap(%rip),%rsi; call emits; jmp 9f
bi_argc:
    mov $41,%rdi; call expectc
    lea s_bi_argc(%rip),%rsi; call emits; jmp 9f
bi_arg:
    call parse_expr; call check_i64_expr
    mov $41,%rdi; call expectc
    lea s_bi_arg(%rip),%rsi; call emits; jmp 9f
bi_strptr:
    call parse_expr; cmpq $8,expr_type(%rip); jne die_type
    mov $41,%rdi; call expectc
9:  cmpq $38,-8(%rbp); je 91f
    cmpq $45,-8(%rbp); jae 91f
    cmpq $24,-8(%rbp); je 91f; cmpq $26,-8(%rbp); je 91f; cmpq $28,-8(%rbp); jne 92f
91: call rng_kill_all
92: call chk_invalidate; call clear_const; movq $1,expr_type(%rip); movq $0,expr_aux(%rip)
    mov -80(%rbp),%rbx; leave; call fdest_pop_restore; add $16,%rsp; ret
num_digit: # -> rax digit or -1, rcx adv len (pos unchanged)
    mov pos(%rip),%rax; cmp endp(%rip),%rax; jae 9f; movzbq (%rax),%rcx
    cmp $48,%rcx; jb 2f; cmp $57,%rcx; ja 2f
    mov %rcx,%rax; sub $48,%rax; mov $1,%rcx; ret
2:  cmp $224,%rcx; jne 9f
    lea 2(%rax),%rcx; cmp endp(%rip),%rcx; jae 9f
    cmpb $167,1(%rax); jne 9f
    movzbq 2(%rax),%rcx; cmp $166,%rcx; jb 9f; cmp $175,%rcx; ja 9f
    mov %rcx,%rax; sub $166,%rax; mov $3,%rcx; ret
9:  mov $-1,%rax; xor %ecx,%ecx; ret
parse_number:
parse_number_bn: # unified: int / float literal, ascii+Bangla digits
    push %rbx; push %r12; push %r13; push %r14; push %r15
    xor %rbx,%rbx; xor %r12,%r12; xor %r13,%r13; xor %r14,%r14
    movq $0,num_ubits(%rip); movq $0,num_uover(%rip)
    # LC19: radix literals 0x/0b/0o (Bangla zero too), modulo 2^64
    mov pos(%rip),%rax; cmp endp(%rip),%rax; jae radix_no
    xor %r15,%r15
    cmpb $48,(%rax); jne 1f; mov $1,%r15; jmp 2f
1:  cmpb $224,(%rax); jne radix_no
    lea 2(%rax),%rcx; cmp endp(%rip),%rcx; jae radix_no
    cmpb $167,1(%rax); jne radix_no
    cmpb $166,2(%rax); jne radix_no
    mov $3,%r15
2:  lea (%rax,%r15),%rcx; cmp endp(%rip),%rcx; jae radix_no
    movzbq (%rcx),%rcx
    xor %r13,%r13
    cmp $120,%rcx; je 3f; cmp $88,%rcx; jne 4f
3:  mov $16,%r13; jmp 7f
4:  cmp $98,%rcx; je 5f; cmp $66,%rcx; jne 6f
5:  mov $2,%r13; jmp 7f
6:  cmp $111,%rcx; je 61f; cmp $79,%rcx; jne radix_no
61: mov $8,%r13
7:  lea 1(%r15),%rax; add %rax,pos(%rip)
    xor %r12,%r12
radix_loop:
    mov pos(%rip),%rax; cmp endp(%rip),%rax; jae radix_done
    cmpb $95,(%rax); jne radix_digit
    test %r12,%r12; jz radix_done
    incq pos(%rip); jmp radix_loop
radix_digit:
    call num_digit; cmp $0,%rax; jl radix_letter
    add %rcx,pos(%rip); jmp radix_acc
radix_letter:
    mov pos(%rip),%rax; cmp endp(%rip),%rax; jae radix_done
    movzbq (%rax),%rax
    cmp $97,%rax; jb 1f; cmp $102,%rax; ja radix_done
    sub $87,%rax; jmp 2f
1:  cmp $65,%rax; jb radix_done; cmp $70,%rax; ja radix_done
    sub $55,%rax
2:  incq pos(%rip)
radix_acc:
    cmp %r13,%rax; jae die_literal
    inc %r12
    mov num_ubits(%rip),%rcx
    cmp $16,%r13; je radix_lim16
    cmp $2,%r13; je radix_lim2
    movabs $2305843009213693951,%rdx; jmp radix_lim
radix_lim16:
    movabs $1152921504606846975,%rdx; jmp radix_lim
radix_lim2:
    movabs $9223372036854775807,%rdx
radix_lim:
    cmp %rdx,%rcx; jbe radix_ok
    movq $1,num_uover(%rip)
radix_ok:
    imul %r13,%rcx; add %rax,%rcx; mov %rcx,num_ubits(%rip)
    jmp radix_loop
radix_done_back:
    decq pos(%rip)
radix_done:
    test %r12,%r12; jz die_literal
    cmpq $0,num_uover(%rip); jne die_literal
    mov num_ubits(%rip),%rbx
    test %rbx,%rbx; js radix_bits
    movq $1,expr_type(%rip); mov %rbx,const_val(%rip); movq $1,const_valid(%rip)
    movq $1,lang_lit(%rip); mov %rbx,lang_litval(%rip)
    mov %rbx,expr_lo(%rip); mov %rbx,expr_hi(%rip); movq $3,expr_flags(%rip)
    jmp radix_emit
radix_bits:
    movq $1,expr_type(%rip)
    cmpq $44,hint_kind(%rip); je 1f
    cmpq $45,hint_kind(%rip); jne 2f
1:  mov hint_kind(%rip),%rax; mov %rax,expr_type(%rip)
2:  movq $0,expr_aux(%rip); movq $0,const_valid(%rip)
    movq $0,lang_lit(%rip); movq $0,expr_flags(%rip)
    movq $0,expr_lo(%rip); movq $0,expr_hi(%rip)
radix_emit:
    lea s_movabs_pre(%rip),%rsi; call emits
    mov %rbx,%rax; call emitnum
    lea s_immend(%rip),%rsi; call emits
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx; ret
radix_no:
1:  call num_digit; cmp $0,%rax; jl 2f
    add %rcx,pos(%rip)
    # CL19: ubits = ubits*10+d (wrapping); uover if past u64 max:
    # prev > 1844674407370955161, or == and digit > 5 (unsigned cmp)
    mov num_ubits(%rip),%rcx; movabs $1844674407370955161,%rdx
    cmp %rdx,%rcx; ja 13f; jb 14f; cmp $5,%rax; jbe 14f
13: movq $1,num_uover(%rip)
14: imul $10,%rcx; add %rax,%rcx; mov %rcx,num_ubits(%rip)
    movabs $922337203685477580,%rcx; cmp %rcx,%rbx; ja 11f; jb 12f
    cmp $7,%rax; ja 11f
12: imul $10,%rbx; add %rax,%rbx; jmp 1b
11: mov $1,%r14; inc %r12; jmp 1b
2:  mov pos(%rip),%rax; cmp endp(%rip),%rax; jae 4f
    cmpb $46,(%rax); jne 4f
    incq pos(%rip); call num_digit; cmp $0,%rax; jl 21f
    mov $1,%r13
3:  call num_digit; cmp $0,%rax; jl 4f
    add %rcx,pos(%rip)
    movabs $922337203685477580,%rcx; cmp %rcx,%rbx; ja 3b; jb 31f
    cmp $7,%rax; ja 3b
31: imul $10,%rbx; add %rax,%rbx; dec %r12; jmp 3b
21: decq pos(%rip)
4:  mov pos(%rip),%rax; cmp endp(%rip),%rax; jae 6f
    movzbq (%rax),%rcx; cmp $101,%rcx; je 41f; cmp $69,%rcx; jne 6f
41: mov %rax,%r15; incq pos(%rip); xor %r14,%r14
    mov pos(%rip),%rax; cmp endp(%rip),%rax; jae 42f
    cmpb $45,(%rax); jne 411f; mov $1,%r14; incq pos(%rip); jmp 42f
411: cmpb $43,(%rax); jne 42f; incq pos(%rip)
42: call num_digit; cmp $0,%rax; jge 43f
    mov %r15,pos(%rip); jmp 6f
43: mov $1,%r13; xor %r15,%r15
44: call num_digit; cmp $0,%rax; jl 45f
    add %rcx,pos(%rip)
    cmp $10000,%r15; jae 44b
    imul $10,%r15; add %rax,%r15; jmp 44b
45: test %r14,%r14; jz 46f; sub %r15,%r12; jmp 6f
46: add %r15,%r12
6:  test %r13,%r13; jnz 7f
    test %r14,%r14; jz 61f
    # CL19: over i64 max but within u64 max in u64(44)/usize(45)
    # position: emit bit pattern typed as the hint, not a literal
    cmpq $0,num_uover(%rip); jne die_literal
    cmpq $44,hint_kind(%rip); je 62f
    cmpq $45,hint_kind(%rip); jne die_literal
62: mov hint_kind(%rip),%rax; mov %rax,expr_type(%rip)
    movq $0,expr_aux(%rip); movq $0,const_valid(%rip)
    movq $0,lang_lit(%rip); movq $0,expr_flags(%rip)
    movq $0,expr_lo(%rip); movq $0,expr_hi(%rip)
    lea s_movabs_pre(%rip),%rsi; call emits
    mov num_ubits(%rip),%rax; call emitnum
    lea s_immend(%rip),%rsi; call emits
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx; ret
61: test %r12,%r12; jnz die_literal
    movq $1,expr_type(%rip); mov %rbx,const_val(%rip); movq $1,const_valid(%rip)
    movq $1,lang_lit(%rip); mov %rbx,lang_litval(%rip)
    mov %rbx,expr_lo(%rip); mov %rbx,expr_hi(%rip); movq $3,expr_flags(%rip)
    lea s_movimm(%rip),%rsi; call emits; mov %rbx,%rax; call emitnum
    lea s_immend(%rip),%rsi; call emits
    pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx; ret
7:  cmp $400,%r12; jle 71f; mov $400,%r12
71: cmp $-400,%r12; jge 72f; mov $-400,%r12
72: mov %rbx,%rax; cvtsi2sd %rax,%xmm0
    xor %r14,%r14; mov %r12,%rax; test %rax,%rax; jns 73f
    mov $1,%r14; neg %rax
73: cmp $22,%rax; jb 74f
    movabs $4936209963552724370,%rcx; movq %rcx,%xmm1
    test %r14,%r14; jz 731f; divsd %xmm1,%xmm0; jmp 732f
731: mulsd %xmm1,%xmm0
732: sub $22,%rax; jmp 73b
74: cmp $16,%rax; jb 75f
    movabs $4846369599423283200,%rcx; movq %rcx,%xmm1
    test %r14,%r14; jz 741f; divsd %xmm1,%xmm0; jmp 742f
741: mulsd %xmm1,%xmm0
742: sub $16,%rax
75: cmp $8,%rax; jb 76f
    movabs $4726483295884279808,%rcx; movq %rcx,%xmm1
    test %r14,%r14; jz 751f; divsd %xmm1,%xmm0; jmp 752f
751: mulsd %xmm1,%xmm0
752: sub $8,%rax
76: cmp $4,%rax; jb 77f
    movabs $4666723172467343360,%rcx; movq %rcx,%xmm1
    test %r14,%r14; jz 761f; divsd %xmm1,%xmm0; jmp 762f
761: mulsd %xmm1,%xmm0
762: sub $4,%rax
77: cmp $2,%rax; jb 78f
    movabs $4636737291354636288,%rcx; movq %rcx,%xmm1
    test %r14,%r14; jz 771f; divsd %xmm1,%xmm0; jmp 772f
771: mulsd %xmm1,%xmm0
772: sub $2,%rax
78: cmp $1,%rax; jb 79f
    movabs $4621819117588971520,%rcx; movq %rcx,%xmm1
    test %r14,%r14; jz 781f; divsd %xmm1,%xmm0; jmp 79f
781: mulsd %xmm1,%xmm0
79: movq %xmm0,%rbx
    movq $28,expr_type(%rip); movq $0,expr_aux(%rip)
    movq $0,const_valid(%rip); movq $0,expr_flags(%rip)
    movq $2,lang_lit(%rip)
    movq $0,expr_lo(%rip); movq $0,expr_hi(%rip)
    lea s_movabs_pre(%rip),%rsi; call emits; mov %rbx,%rax; call emitnum
    lea s_immend(%rip),%rsi; call emits
    cmpq $0,fdest(%rip); je 791f; call emit_fdest_from_rax
791: pop %r15; pop %r14; pop %r13; pop %r12; pop %rbx; ret

    .section .rodata
s_errat: .asciz "error at "
diag_two_spaces: .asciz "  "
diag_space: .asciz " "
diag_tab: .asciz "\t"
diag_caret: .asciz "^"
s_colon2: .asciz ":"
s_en: .asciz "EN: "
s_bn: .asciz "BN: "
s_bl: .asciz "Banglish: "
m_syn_en: .asciz "syntax error"
m_syn_bn: .asciz "বাক্য গঠনে ভুল"
m_syn_bl: .asciz "bakko gothone bhul"
m_clo_en: .asciz "closure/async error: bad capture, await outside async fn, or unsupported closure/async form"
m_clo_bn: .asciz "বন্ধনী/একসাথে ভুল: খারাপ ধরা, একসাথে কাজের বাইরে অপেক্ষা, অথবা অসমর্থিত বন্ধনী/একসাথে রূপ"
m_clo_bl: .asciz "bondhoni/ekshathe bhul: kharap dhora, ekshathe kajer baire opekkha, othoba osomorthito bondhoni/ekshathe rup"
m_logic_en: .asciz "logical operator error: && and || need bool operands on both sides"
m_logic_bn: .asciz "যুক্তি অপারেটর ভুল: && ও ||-এর দুই পাশেই বুল মান লাগবে"
m_logic_bl: .asciz "jukti operator bhul: && o ||-er dui pashei bul man lagbe"
m_limit_en: .asciz "program too large: implementation limit exceeded (at most 16384 functions including generic instances, extern and synthesized fns; split the program or reduce generated code)"
m_fields_en: .asciz "too many fields/variants: at most 32 per struct/enum"
m_fields_bn: .asciz "অনেক বেশি ফিল্ড/ভ্যারিয়ান্ট: প্রতি কাঠামো/এনামে সর্বোচ্চ ৩২টি"
m_fields_bl: .asciz "onek beshi field/variant: proti kathamo/enum-e sorbochcho 32-ti"
m_limit_bn: .asciz "প্রোগ্রাম খুব বড়: বাস্তবায়নের সীমা ছাড়িয়ে গেছে (জেনেরিক ইনস্ট্যান্স, বাহির ও তৈরি কাজসহ সর্বোচ্চ ১৬৩৮৪টি কাজ; প্রোগ্রাম ভাগ করুন বা তৈরি কোড কমান)"
m_limit_bl: .asciz "program khub boro: bastobayoner shima chhariye geche (generic instance, bahir o toiri kaj shoho sorbochcho 16384-ti kaj; program bhag korun ba toiri code koman)"
m_typ_en: .asciz "type mismatch"
m_par_en: .asciz "too many parameters: at most 12 argument words (fat types like &str, slice, dyn count as 2); pack extras into a struct or array"
m_par_bn: .asciz "অনেক বেশি প্যারামিটার: সর্বোচ্চ ১২টি আর্গুমেন্ট শব্দ (&লেখা, স্লাইস, চলমান-এর মতো মোটা টাইপ ২টি করে গণনা হয়); বাড়তিগুলো কাঠামো বা অ্যারেতে রাখুন"
m_par_bl: .asciz "onek beshi parameter: sorbochcho 12-ti argument shobdo (&lekha, slice, choloman-er moto mota type 2-ti kore gonona hoy); bartigulo kathamo ba array-te rakhun"
m_ovl_en: .asciz "method overload error: no exact match, ambiguous call, or duplicate signature (overloads differ by parameter types)"
m_ovl_bn: .asciz "পদ্ধতি ওভারলোড ভুল: হুবহু মিল নেই, অস্পষ্ট ডাক, অথবা একই স্বাক্ষর দুবার (ওভারলোড প্যারামিটার টাইপে আলাদা হয়)"
m_ovl_bl: .asciz "poddhoti overload bhul: hubuhu mil nei, osposhto dak, othoba eki signature dubar (overload parameter type-e alada hoy)"
m_typ_bn: .asciz "টাইপ মিলছে না"
m_typ_bl: .asciz "type milche na"
m_infer_en: .asciz "cannot infer generic type arguments from the arguments or the expected type; add turbofish, e.g. name::<i64>(...) or Type::<i64>::assoc(...)"
m_infer_bn: .asciz "যুক্তি বা প্রত্যাশিত টাইপ থেকে জেনেরিক টাইপ যুক্তি অনুমান করা যাচ্ছে না; টার্বোফিশ যোগ করুন, যেমন name::<i64>(...) বা Type::<i64>::assoc(...)"
m_infer_bl: .asciz "jukti ba prottashito type theke generic type jukti onuman kora jacche na; turbofish jog korun, jemon name::<i64>(...) ba Type::<i64>::assoc(...)"
m_cl5_en: .asciz "composite parameter limit (CL5): struct/enum/Option/Result by-value parameters and &Option/&Result parameters are not yet supported; pass &Struct/&Enum, match in the caller, or pass has/value parts"
m_cl5_bn: .asciz "যৌগিক প্যারামিটারের সীমা (CL5): কাঠামো/এনাম/বিকল্প/ফলাফল মান-হিসেবে প্যারামিটার ও &বিকল্প/&ফলাফল প্যারামিটার এখনো সমর্থিত নয়; &কাঠামো/&এনাম পাঠান, ডাকার জায়গায় মেলান, বা আছে/মান আলাদা করে পাঠান"
m_cl5_bl: .asciz "jougik parameter-er shima (CL5): kathamo/enum/bikolpo/folafol man-hisebe parameter o &bikolpo/&folafol parameter ekhono somorthito noy; &kathamo/&enum pathan, dakar jaygay melao, ba ache/man alada kore pathan"
m_mut_en: .asciz "cannot assign to immutable variable"
m_mut_bn: .asciz "অপরিবর্তনীয় চলকে মান দেওয়া যাবে না"
m_mut_bl: .asciz "oporibortoniyo choloke man deoya jabe na"
m_bor_en: .asciz "borrow conflict: shared XOR mutable"
m_bor_bn: .asciz "ধার নেওয়ার সংঘাত: ভাগ করা অথবা পরিবর্তনীয়, দুটো একসাথে নয়"
m_bor_bl: .asciz "dhar neoyar songhat: bhag kora othoba poribortoniyo, duto eksathe noy"
m_mov_en: .asciz "use of moved value"
m_mov_bn: .asciz "সরিয়ে নেওয়া মান ব্যবহার করা যাবে না"
m_mov_bl: .asciz "soriye neoya man bebohar kora jabe na"
m_unk_en: .asciz "unknown name"
m_unk_bn: .asciz "অজানা নাম"
m_unk_bl: .asciz "ojana nam"
m_bnd_en: .asciz "array index out of bounds"
m_bnd_bn: .asciz "অ্যারের সীমার বাইরে সূচক"
m_bnd_bl: .asciz "array-er shimar baire suchok"
m_arrbig_en: .asciz "array too large: at most 8192 elements in an array type, literal or const-generic argument; split the table or load it from a file"
m_arrbig_bn: .asciz "অ্যারে খুব বড়: অ্যারে টাইপ, লিটারাল বা ধ্রুব-জেনেরিক যুক্তিতে সর্বোচ্চ ৮১৯২টি উপাদান; টেবিল ভাগ করুন বা ফাইল থেকে পড়ুন"
m_arrbig_bl: .asciz "array khub boro: array type, literal ba const-generic juktite sorbochcho 8192-ti upadan; table bhag korun ba file theke porun"
m_implcap_en: .asciz "too many impls/methods: at most 512 impl blocks and 4096 impl methods including std; split the program or reduce generated impls"
m_implcap_bn: .asciz "অনেক বেশি ইমপ্ল/পদ্ধতি: std-সহ সর্বোচ্চ ৫১২টি ইমপ্ল ব্লক ও ৪০৯৬টি ইমপ্ল পদ্ধতি; প্রোগ্রাম ভাগ করুন বা তৈরি ইমপ্ল কমান"
m_implcap_bl: .asciz "onek beshi impl/method: std-shoho sorbochcho 512-ti impl block o 4096-ti impl method; program bhag korun ba toiri impl koman"
m_ffi_en: .asciz "FFI error: extern \"C\" needs a C identifier name and scalar/pointer/&str/fn-pointer/void types, import varargs with at least one declared parameter (no struct-by-value, generics or other ABI); a name colliding with a builtin/std/struct name can bind under another Pirbaba name with #[link_name = \"sym\"]"
m_ffi_bn: .asciz "FFI ভুল: বাহির \"C\"-তে C নাম ও স্কেলার/পয়েন্টার/&লেখা/কাজ-পয়েন্টার/শূন্য টাইপ লাগবে, আমদানি varargs-এ অন্তত একটি ঘোষিত প্যারামিটার (কাঠামো-মান, জেনেরিক বা অন্য ABI নয়); বিল্টইন/std/কাঠামোর নামের সঙ্গে ধাক্কা লাগলে #[লিংক_নাম = \"sym\"] দিয়ে অন্য পিরবাবা নামে বাঁধুন"
m_ffi_bl: .asciz "FFI bhul: bahir \"C\"-te C nam o scalar/pointer/&lekha/kaj-pointer/shunno type lagbe, amdani varargs-e ontoto ekti ghoshito parameter (kathamo-man, generic ba onno ABI noy); builtin/std/kathamo namer shonge dhakka lagle #[linko_nam = \"sym\"] diye onno Pirbaba name bandhun"
s_tramp0: .asciz " mov %rdi,%rax\n"
s_tramp3: .asciz " mov %rcx,%rdx\n"
s_tramp2: .asciz " mov %rdx,%rsi\n"
s_tramp1: .asciz " mov %rsi,%rdi\n"
s_tramp_jmp: .asciz " jmp *%rax\n"
s_stub_pre: .asciz " push %rax\n push %rdx\n xor %edi,%edi\n mov $4096,%rsi\n mov $3,%rdx\n mov $34,%r10\n mov $-1,%r8\n xor %r9,%r9\n mov $9,%rax\n syscall\n cmp $-4096,%rax\n ja .Ltrap101\n mov %rax,%r10\n"
s_stub_movb: .asciz " movb $"
s_stub_comma: .asciz ","
s_stub_r10: .asciz "(%r10)\n"
s_stub_pop: .asciz " pop %rax\n mov %rax,"
s_stub_post: .asciz " mov %r10,%rdi\n mov $4096,%rsi\n mov $5,%rdx\n mov $10,%rax\n syscall\n test %rax,%rax\n jne .Ltrap101\n mov %r10,%rax\n"
s_push_r10_ffi: .asciz " push %r10\n"
s_pop_r10_ffi: .asciz " pop %r10\n"
s_va_pre: .asciz ".Lva"
s_va_rsp: .asciz "(%rsp)"
s_va_1: .asciz " mov 56(%rbp),%r11\n mov %r11,%rax\n shr $8,%rax\n mov %rax,"
s_va_2: .asciz "\n mov %r11,%rax\n shr $24,%rax\n mov %rax,"
s_va_3: .asciz "\n and $255,%r11\n movq $0,"
s_va_4: .asciz "\n movq $0,"
s_va_5: .asciz "\n movq $"
s_va_comma: .asciz ","
s_va_loop: .asciz "_loop:\n"
s_va_cmp: .asciz "\n cmp %r11,"
s_va_jae: .asciz "\n jae "
s_va_done: .asciz "_done\n"
s_va_mov: .asciz "\n mov "
s_va_add: .asciz ",%rax\n add $"
s_va_cmp6: .asciz ",%rax\n cmp $6,%rax\n jae "
s_va_stk: .asciz "_stk\n"
s_va_lea48: .asciz " lea 48(%rbp),%r10\n shl $3,%rax\n sub %rax,%r10\n jmp "
s_va_val: .asciz "_val\n"
s_va_stk2: .asciz "_stk:\n"
s_va_lea24: .asciz " lea 24(%rbp),%r10\n shl $3,%rax\n add %rax,%r10\n"
s_va_val2: .asciz "_val:\n"
s_va_movval: .asciz " mov (%r10),%rax\n mov "
s_va_bt: .asciz ",%r10\n bt %r10,"
s_va_jnc: .asciz "\n jnc "
s_va_int: .asciz "_int\n"
s_va_add2: .asciz ",%r10\n add $"
s_va_cmp8: .asciz ",%r10\n cmp $8,%r10\n jb "
s_va_fdone: .asciz "_fdone\n"
s_va_fstk: .asciz "_fstk\n"
s_va_promote: .asciz " movd %eax,%xmm15\n cvtss2sd %xmm15,%xmm15\n movq %xmm15,%rax\n"
s_va_fstk2: .asciz "_fstk:\n"
s_va_store: .asciz ",%r10\n shl $3,%r10\n mov %rax,(%rsp,%r10)\n incq "
s_va_fdone2: .asciz "_fdone:\n"
s_va_incq: .asciz "\n incq "
s_va_jmp: .asciz "\n jmp "
s_va_next: .asciz "_next\n"
s_va_int2: .asciz "_int:\n"
s_va_cmpq6: .asciz "\n cmpq $6,"
s_va_istk: .asciz "_istk\n"
s_va_cmpq: .asciz "\n cmpq $"
s_va_jne: .asciz "\n jne "
s_va_i: .asciz "_i"
s_va_movrax: .asciz "\n mov %rax,"
s_va_idone: .asciz "_idone\n"
s_va_i2: .asciz "_i"
s_va_colon: .asciz ":\n"
s_va_istk2: .asciz "_istk:\n"
s_va_idone2: .asciz "_idone:\n"
s_va_next2: .asciz "_next:\n"
s_va_loop2: .asciz "_loop\n"
s_va_done2: .asciz "_done:\n"
s_va_al: .asciz ",%rax\n cmp $8,%rax\n jbe "
s_va_al2: .asciz "_al\n"
s_va_al3: .asciz " mov $8,%rax\n"
s_va_al4: .asciz "_al"
s_va_us: .asciz "_"
s_tramp_pre: .asciz ".Lffitramp"
s_tramp_r: .asciz "_r:\n"
s_ffi_rbp_rax: .asciz "(%rbp),%rax\n"
s_ffi_rbp_rdx: .asciz "(%rbp),%rdx\n"
s_ffi_mov_rax_comma: .asciz " mov %rax,"
s_ffi_rbp_nl: .asciz "(%rbp)\n"
s_lea_tramp: .asciz " lea .Lffitramp"
s_tramp_r_rip: .asciz "_r(%rip),%rax\n"
s_tramp_rip_comma: .asciz "(%rip),"
s_ffi_call_sp: .asciz " call "
s_va_movq_sp: .asciz " movq "
s_va_movd_sp: .asciz " movd "
s_va_rsp_comma: .asciz "(%rsp),%xmm"
s_va_comma_xmm: .asciz ",%xmm"
s_va_cvt: .asciz "\n cvtss2sd %xmm"
s_va_comma_xmm2: .asciz ",%xmm"
s_va_mov_imm: .asciz " mov $"
s_va_r10_nl: .asciz ",%r10\n"
s_got_mov: .asciz " mov "
s_got_suf: .asciz "@GOTPCREL(%rip),%rax\n"
s_ffi_pushall: .asciz " push %rdi\n push %rsi\n push %rdx\n push %rcx\n push %r8\n push %r9\n"
s_ffi_sub8: .asciz "" # import thunk aligns at call site instead
s_ffi_add8_popall: .asciz " mov %rbp,%rsp\n pop %rbp\n pop %r9\n pop %r8\n pop %rcx\n pop %rdx\n pop %rsi\n pop %rdi\n"
s_ffi_sub56: .asciz " sub $56,%rsp\n movq %xmm0,8(%rsp)\n movq %xmm1,16(%rsp)\n movq %xmm2,24(%rsp)\n movq %xmm3,32(%rsp)\n movq %xmm4,40(%rsp)\n movq %xmm5,48(%rsp)\n"
s_ffi_add56_popall: .asciz " add $56,%rsp\n pop %r9\n pop %r8\n pop %rcx\n pop %rdx\n pop %rsi\n pop %rdi\n"
s_ffi_mov: .asciz " mov "
s_ffi_movq: .asciz " movq "
s_ffi_rsp_comma: .asciz "(%rsp),"
s_ffi_rsp_xmm: .asciz "(%rsp),%xmm"
s_ffi_xor_call: .asciz " push %rbp\n mov %rsp,%rbp\n and $-16,%rsp\n xor %eax,%eax\n call "
s_ffi_align: .asciz " push %rbp\n mov %rsp,%rbp\n and $-16,%rsp\n"
s_ffi_sub: .asciz " sub $"
s_ffi_rsp_nl: .asciz ",%rsp\n"
s_ffi_rbp_comma: .asciz "(%rbp),"
s_ffi_rbp_xmm: .asciz "(%rbp),%xmm"
s_ffi_rbp_r10: .asciz "(%rbp),%r10\n mov %r10,"
s_ffi_rsp_store: .asciz "(%rsp)\n"
s_ffi_mov_eax: .asciz " mov $"
s_ffi_eax_call: .asciz ",%eax\n call "
s_ffi_ret_xmm: .asciz " movq %xmm0,%rax\n"
s_ffi_ret_xmm32: .asciz " movd %xmm0,%eax\n"
s_ffi_ret_rax_xmm: .asciz " movq %rax,%xmm0\n"
s_ffi_ret_eax_xmm: .asciz " movd %eax,%xmm0\n"
s_ffi_save_rdx: .asciz " mov %rdx,%r10\n"
s_ffi_rest_rdx: .asciz " mov %r10,%rdx\n"
s_ffi_globl: .asciz ".globl "
s_ffi_ret: .asciz " ret\n"
s_ffi_and1: .asciz " and $1,"
s_ffi_and65535: .asciz " and $65535,"
s_ffi_shr32: .asciz "\n shr $32,"
s_ffi_sh56: .asciz " shl $56,"; s_ffi_sar56: .asciz "\n sar $56,"
s_ffi_sh48: .asciz " shl $48,"; s_ffi_sar48: .asciz "\n sar $48,"
s_ffi_sh32: .asciz " shl $32,"; s_ffi_sar32: .asciz "\n sar $32,"
m_uns_en: .asciz "unsafe operation outside unsafe context"
m_uns_bn: .asciz "অনিরাপদ প্রসঙ্গের বাইরে অনিরাপদ কাজ"
m_uns_bl: .asciz "onirapod prosonger baire onirapod kaj"
m_tr_en: .asciz "trait/impl/method error"
m_tr_bn: .asciz "গুণ/বাস্তবায়ন/পদ্ধতিতে ভুল"
m_tr_bl: .asciz "gun/bastobayon/poddhoti-te bhul"
m_thr_en: .asciz "thread Send/Sync error: worker must be safe fn(i64|bool|&Atomic|&Mutex|&Channel) -> i64"
m_thr_bn: .asciz "সুতা Send/Sync ভুল: কাজটি নিরাপদ fn(সংখ্যা|বুল|&পরমাণু|&তালা|&চ্যানেল) -> সংখ্যা হতে হবে"
m_thr_bl: .asciz "suta Send/Sync bhul: kajti nirapod fn(songkhya|bul|&paromanu|&tala|&channel) -> songkhya hote hobe"
m_dep_en: .asciz "nesting too deep (limit 256)"
m_dep_bn: .asciz "বাসা বাঁধা খুব গভীর (সীমা ২৫৬)"
m_dep_bl: .asciz "basa bandha khub gobhir (shima 256)"
m_lit_en: .asciz "integer literal out of range for i64"
m_lit_bn: .asciz "পূর্ণসংখ্যা আক্ষরিক সংখ্যার সীমার বাইরে"
m_lit_bl: .asciz "purnosongkhya akkhorik songkhyar shimar baire"
m_loop_en: .asciz "break/continue outside a loop"
m_loop_bn: .asciz "লুপের বাইরে থামো/চলুক ব্যবহার করা যাবে না"
m_loop_bl: .asciz "loop-er baire thamo/choluk bebohar kora jabe na"
m_priv_en: .asciz "private field: only the defining file may access it"
m_priv_bn: .asciz "গোপন ফিল্ড: শুধু সংজ্ঞা দেওয়া ফাইলই এটি ব্যবহার করতে পারে"
m_priv_bl: .asciz "gopon field: shudhu songya deoya file-i eti bebohar korte pare"
m_priv_pkg_en: .asciz "package-private field: only the defining package may access it"
m_priv_pkg_bn: .asciz "প্যাকেজ_গোপন ফিল্ড: শুধু সংজ্ঞা দেওয়া প্যাকেজই এটি ব্যবহার করতে পারে"
m_priv_pkg_bl: .asciz "package_gopon field: shudhu songya deoya package-i eti bebohar korte pare"
m_drop_en: .asciz "Drop error: impl Drop needs a struct type, exact fn drop(&mut self) -> i64, no duplicate, no explicit drop call, no partial move"
m_drop_bn: .asciz "ফেলেদাও ভুল: বাস্তবায়ন ফেলেদাও-তে কাঠামো টাইপ, ঠিক কাজ ফেলে_দাও(&বদলানো আমি) -> সংখ্যা, দ্বিতীয় বাস্তবায়ন নয়, সরাসরি ফেলে_দাও ডাকা নয়, আংশিক সরানো নয়"
m_drop_bl: .asciz "FeleDao bhul: bastobayon FeleDao-te kathamo type, thik kaj fele_dao(&bodlano ami) -> songkhya, ditiyo bastobayon noy, sorasori fele_dao daka noy, angshik sorano noy"
m_forget_en: .asciz "forget error: forget(x) needs a bare local variable name"
m_forget_bn: .asciz "ভুলে_যাও ভুল: ভুলে_যাও(x)-তে শুধু স্থানীয় চলকের নাম লাগবে"
m_forget_bl: .asciz "bhule_jao bhul: bhule_jao(x)-te shudhu sthaniyo choloker nam lagbe"
# slice A preprocessor strings
m_pp_mac_en: .asciz "macro error: unknown macro, wrong argument count, bad definition or expansion too deep"
m_pp_mac_bn: .asciz "ম্যাক্রো ভুল: অজানা ম্যাক্রো, ভুল আর্গুমেন্ট সংখ্যা, খারাপ সংজ্ঞা অথবা বিস্তার খুব গভীর"
m_pp_mac_bl: .asciz "makro bhul: ojana makro, bhul argument songkhya, kharap songya othoba bistar khub gobhir"
m_pp_attr_en: .asciz "attribute/cfg error: unknown attribute, bad cfg condition or misplaced attribute"
m_pp_attr_bn: .asciz "অ্যাট্রিবিউট/শর্ত ভুল: অজানা অ্যাট্রিবিউট, খারাপ শর্ত অথবা ভুল জায়গায় অ্যাট্রিবিউট"
m_pp_attr_bl: .asciz "attribute/shorto bhul: ojana attribute, kharap shorto othoba bhul jaygay attribute"
m_pp_const_en: .asciz "const error: non-const expression, type mismatch, overflow or duplicate const"
m_pp_const_bn: .asciz "স্থির ভুল: অ-স্থির রাশি, টাইপ মিলছে না, উপচে পড়া অথবা দ্বৈত স্থির"
m_pp_const_bl: .asciz "sthir bhul: o-sthir rashi, type milche na, upche pora othoba doito sthir"
m_pp_vis_en: .asciz "visibility/use error: bad pub/priv placement or bad use rename"
m_pp_vis_bn: .asciz "দৃশ্যমানতা/ব্যবহার ভুল: খারাপ প্রকাশ্য/গোপন অবস্থান অথবা খারাপ নাম বদল"
m_pp_vis_bl: .asciz "drishyomanota/byabohar bhul: kharap prokashyo/gopon obosthan othoba kharap nam bodol"
m_pp_der_en: .asciz "derive error: derive needs a non-generic struct with derivable fields"
m_pp_der_bn: .asciz "উদ্ভূত ভুল: উদ্ভূতের জন্য অ-জেনেরিক কাঠামো ও উদ্ভবযোগ্য ফিল্ড দরকার"
m_pp_der_bl: .asciz "udbhuto bhul: udbhuter jonno o-generic kathamo o udbhob-joggo field dorkar"
m_pp_big_en1: .asciz "preprocessor output too large: "
m_pp_big_bn1: .asciz "প্রিপ্রসেসর আউটপুট খুব বড়: "
m_pp_big_bl1: .asciz "preprocessor output khub boro: "
m_pp_arena_en1: .asciz "preprocessor name/macro arena too large: "
m_pp_arena_bn1: .asciz "প্রিপ্রসেসর খুব বড়: "
m_pp_arena_bl1: .asciz "preprocessor khub boro: "
m_pp_lim_en: .asciz "preprocessor limit exceeded"
m_pp_lim_bn: .asciz "প্রিপ্রসেসর খুব বড়"
m_pp_lim_bl: .asciz "preprocessor khub boro"
m_pp_big_en: .asciz "preprocessor output too large"
m_pp_big_bn: .asciz "প্রিপ্রসেসর আউটপুট খুব বড়"
m_pp_big_bl: .asciz "preprocessor output khub boro"
# LC14 named cap diagnostics (mirror stage1 pp_cap_name)
pp_cap_pre_en: .asciz "preprocessor limit exceeded: "
pp_cap_pre_bn: .asciz "প্রিপ্রসেসর সীমা ছাড়িয়ে গেছে: "
pp_cap_pre_bl: .asciz "preprocessor shima chhariye geche: "
pp_cap_suf_en: .asciz " (program-wide cap; split the program or trim this table)"
pp_cap_suf_bn: .asciz " (পুরো প্রোগ্রামের সীমা; প্রোগ্রাম ভাগ করুন বা এই টেবিল কমান)"
pp_cap_suf_bl: .asciz " (puro program-er shima; program bhag korun ba ei table koman)"
pp_cap_sp: .asciz " "
pp_cap_gt: .asciz " > "
pp_cap_n1_en: .asciz "consts"; pp_cap_n2_en: .asciz "renames"
pp_cap_n3_en: .asciz "registered structs"; pp_cap_n4_en: .asciz "const fns"
pp_cap_n5_en: .asciz "macros"; pp_cap_n6_en: .asciz "macro arms"
pp_cap_n7_en: .asciz "const-eval env entries"; pp_cap_n8_en: .asciz "preprocessor output bytes"
pp_cap_n9_en: .asciz "preprocessor arena bytes"; pp_cap_n10_en: .asciz "statics"
pp_cap_n11_en: .asciz "macro hygiene names"; pp_cap_n12_en: .asciz "macro expansion bytes"
pp_cap_n1_bn: .asciz "স্থির"; pp_cap_n2_bn: .asciz "নাম বদল"
pp_cap_n3_bn: .asciz "নিবন্ধিত কাঠামো"; pp_cap_n4_bn: .asciz "স্থির কাজ"
pp_cap_n5_bn: .asciz "ম্যাক্রো"; pp_cap_n6_bn: .asciz "ম্যাক্রো শাখা"
pp_cap_n7_bn: .asciz "স্থির-মূল্যায়ন পরিবেশ"; pp_cap_n8_bn: .asciz "প্রিপ্রসেসর আউটপুট বাইট"
pp_cap_n9_bn: .asciz "প্রিপ্রসেসর অ্যারেনা বাইট"; pp_cap_n10_bn: .asciz "স্থায়ী"
pp_cap_n11_bn: .asciz "ম্যাক্রো স্বাস্থ্য নাম"; pp_cap_n12_bn: .asciz "ম্যাক্রো বিস্তার বাইট"
pp_cap_n1_bl: .asciz "sthir"; pp_cap_n2_bl: .asciz "nam bodol"
pp_cap_n3_bl: .asciz "nibondhito kathamo"; pp_cap_n4_bl: .asciz "sthir kaj"
pp_cap_n5_bl: .asciz "makro"; pp_cap_n6_bl: .asciz "makro shakha"
pp_cap_n7_bl: .asciz "sthir-mulyayon poribesh"; pp_cap_n8_bl: .asciz "preprocessor output byte"
pp_cap_n9_bl: .asciz "preprocessor arena byte"; pp_cap_n10_bl: .asciz "sthayi"
pp_cap_n11_bl: .asciz "makro shastho nam"; pp_cap_n12_bl: .asciz "makro bistar byte"
pp_cap_names_en: .quad pp_cap_n1_en,pp_cap_n2_en,pp_cap_n3_en,pp_cap_n4_en,pp_cap_n5_en,pp_cap_n6_en,pp_cap_n7_en,pp_cap_n8_en,pp_cap_n9_en,pp_cap_n10_en,pp_cap_n11_en,pp_cap_n12_en
pp_cap_names_bn: .quad pp_cap_n1_bn,pp_cap_n2_bn,pp_cap_n3_bn,pp_cap_n4_bn,pp_cap_n5_bn,pp_cap_n6_bn,pp_cap_n7_bn,pp_cap_n8_bn,pp_cap_n9_bn,pp_cap_n10_bn,pp_cap_n11_bn,pp_cap_n12_bn
pp_cap_names_bl: .quad pp_cap_n1_bl,pp_cap_n2_bl,pp_cap_n3_bl,pp_cap_n4_bl,pp_cap_n5_bl,pp_cap_n6_bl,pp_cap_n7_bl,pp_cap_n8_bl,pp_cap_n9_bl,pp_cap_n10_bl,pp_cap_n11_bl,pp_cap_n12_bl
pp_s_intmin: .asciz "0-9223372036854775807-1"
pp_s_privpre: .asciz "__priv"
pp_s_inline_sp: .asciz "inline "
pp_s_struct_sp: .asciz "struct "
pp_s_impl_sp: .asciz "impl "
pp_s_open_nl: .asciz " {\n"
pp_s_open_sp: .asciz " { "
pp_s_close_nl: .asciz "}\n"
pp_s_colon_self: .asciz ": self."
pp_s_dot_clone: .asciz ".clone()"
pp_s_comma_sp: .asciz ", "
pp_s_clone0: .asciz "fn clone(&self) -> Self { return "
pp_s_clone1: .asciz "fn klon(&self) -> Self { return "
pp_s_clone2: .asciz "fn ক্লোন(&self) -> Self { return "
pp_s_clone_post: .asciz "}; }\n"
pp_s_eq0: .asciz "fn eq(&self, other: &"
pp_s_eq1: .asciz "fn soman(&self, other: &"
pp_s_eq2: .asciz "fn সমান(&self, other: &"
pp_s_eq_mid: .asciz ") -> bool { "
pp_s_if_self: .asciz "if self."
pp_s_ne_other: .asciz " != other."
pp_s_ret_false: .asciz " { return false; } "
pp_s_dot_eq_other: .asciz ".eq(&other."
pp_s_ret_false2: .asciz ") == false { return false; } "
pp_s_eq_str1: .asciz ".len() != other."
pp_s_eq_str2: .asciz ".len() { return false; } let mut __pp_i: i64 = 0; while __pp_i < self."
pp_s_eq_str3: .asciz ".len() { unsafe { if load8(str_ptr(self."
pp_s_eq_str4: .asciz "), __pp_i) != load8(str_ptr(other."
pp_s_eq_str5: .asciz "), __pp_i) { return false; } } __pp_i = __pp_i + 1; } "
pp_s_eq_post: .asciz "return true; }\n"
pp_s_dbg0: .asciz "fn debug(&self) -> i64 { unsafe { let w: i64 = syscall(1, 1, str_ptr(\""
pp_s_dbg1: .asciz "fn dibag(&self) -> i64 { unsafe { let w: i64 = syscall(1, 1, str_ptr(\""
pp_s_dbg2: .asciz "fn ডিবাগ(&self) -> i64 { unsafe { let w: i64 = syscall(1, 1, str_ptr(\""
pp_s_dbg_open: .asciz " { \"), "
pp_s_dbg_semi2: .asciz "); } "
pp_s_dbg_sep: .asciz "unsafe { let w: i64 = syscall(1, 1, str_ptr(\", \"), 2); } "
pp_s_dbg_fpre: .asciz "unsafe { let w: i64 = syscall(1, 1, str_ptr(\""
pp_s_dbg_colon: .asciz ": \"), "
pp_s_dbg_i64_pre: .asciz "let r: i64 = __pp_debug_i64(self."
pp_s_dbg_f64_pre: .asciz "let r: i64 = __pp_debug_f64(self."
pp_s_dbg_semi: .asciz "); "
pp_s_dbg_bool_pre: .asciz "if self."
pp_s_dbg_bool_post: .asciz " { unsafe { let w: i64 = syscall(1, 1, str_ptr(\"true\"), 4); } } else { unsafe { let w: i64 = syscall(1, 1, str_ptr(\"false\"), 5); } } "
pp_s_dbg_str_pre: .asciz "unsafe { let w: i64 = syscall(1, 1, str_ptr(\"\\\"\"), 1); let w2: i64 = syscall(1, 1, str_ptr(self."
pp_s_dbg_str_mid: .asciz "), self."
pp_s_dbg_str_post: .asciz ".len()); let w3: i64 = syscall(1, 1, str_ptr(\"\\\"\"), 1); } "
pp_s_dbg_ptr_pre: .asciz "unsafe { let r: i64 = __pp_debug_i64(cast::<i64>(self."
pp_s_dbg_ptr_post: .asciz ")); } "
pp_s_dbg_nested_pre: .asciz "let r: i64 = self."
pp_s_dbg_nested_post: .asciz ".debug(); "
pp_s_dbg_post: .asciz "unsafe { let w: i64 = syscall(1, 1, str_ptr(\" }\"), 2); } return 0; }\n"
pp_s_dbg_helpers: .asciz "fn __pp_debug_i64(mut n: i64) -> i64 { unsafe { if n < 0 { let w: i64 = syscall(1, 1, str_ptr(\"-\"), 1); n = 0 - n; } if n >= 10 { let r: i64 = __pp_debug_i64(n / 10); } let mut d: i64 = 48 + n % 10; let w2: i64 = syscall(1, 1, ref_addr(&d), 1); } return 0; }\nfn __pp_debug_f64(mut x: f64) -> i64 { if x < 0.0 { unsafe { let w: i64 = syscall(1, 1, str_ptr(\"-\"), 1); } x = 0.0 - x; } let ip: i64 = cast::<i64>(x); let r: i64 = __pp_debug_i64(ip); unsafe { let w2: i64 = syscall(1, 1, str_ptr(\".\"), 1); } let mut frac: f64 = x - cast::<f64>(ip); let mut k: i64 = 0; while k < 6 { frac = frac * 10.0; let dig: i64 = cast::<i64>(frac); let r2: i64 = __pp_debug_i64(dig); frac = frac - cast::<f64>(dig); k = k + 1; } return 0; }\n"
    .macro PPKWS name, en, bl, bn
pp_k_\name: .asciz "\en"
pp_k_\name\()_bl: .asciz "\bl"
pp_k_\name\()_bn: .asciz "\bn"
    .endm
    PPKWS fn, "fn", "kaj", "কাজ"
    PPKWS let, "let", "dhoro", "ধরো"
    PPKWS struct, "struct", "kathamo", "কাঠামো"
    PPKWS enum, "enum", "talika", "তালিকা"
    PPKWS trait, "trait", "gun", "গুণ"
    PPKWS impl, "impl", "bastobayon", "বাস্তবায়ন"
    PPKWS const, "const", "sthir", "স্থির"
    PPKWS pub, "pub", "prokashyo", "প্রকাশ্য"
    PPKWS priv, "priv", "gopon", "গোপন"
    PPKWS priv_pkg, "priv_pkg", "package_gopon", "প্যাকেজ_গোপন"
    PPKWS macro, "macro", "makro", "ম্যাক্রো"
    PPKWS macro_rules, "macro_rules", "makro_niom", "ম্যাক্রো_নিয়ম"
    PPKWS cfg, "cfg", "shorto", "শর্ত"
    PPKWS as, "as", "hisebe", "হিসেবে"
    PPKWS i64, "i64", "songkhya", "সংখ্যা"
    PPKWS bool, "bool", "bul", "বুল"
    PPKWS f64, "f64", "doshomik64", "দশমিক৬৪"
    PPKWS str, "str", "lekha", "লেখা"
    PPKWS true, "true", "sotto", "সত্য"
    PPKWS false, "false", "mittha", "মিথ্যা"
    PPKWS mut, "mut", "bodlano", "বদলানো"
    PPKWS return, "return", "ferot", "ফেরত"
    PPKWS if, "if", "jodi", "যদি"
    PPKWS else, "else", "nahole", "নাহলে"
    PPKWS while, "while", "jotokkhon", "যতক্ষণ"
    PPKWS break, "break", "thamo", "থামো"
    PPKWS continue, "continue", "choluk", "চলুক"
    PPKWS derive, "derive", "udbhuto", "উদ্ভূত"
    PPKWS clone_t, "Clone", "Klon", "ক্লোন"
    PPKWS partialeq, "PartialEq", "AngshikSoman", "আংশিকসমান"
    PPKWS debug_t, "Debug", "Dibag", "ডিবাগ"
    PPKWS inline, "inline", "shorashori", "সরাসরি"
    PPKWS allow, "allow", "anumoti", "অনুমতি"
    PPKWS link_name, "link_name", "linko_nam", "লিংক_নাম"
    PPKWS async, "async", "ekshathe", "একসাথে"
    PPKWS unsafe, "unsafe", "onirapod", "অনিরাপদ"
    PPKWS decl, "decl", "ghoshona", "ঘোষণা"
    PPKWS extern, "extern", "bahir", "বাহির"
    PPKWS main, "main", "mul", "মূল"
    PPKWS mod, "mod", "module", "মডিউল"
    PPKWS use, "use", "byabohar", "ব্যবহার"
    PPKWS not, "not", "na", "না"
    PPKWS all, "all", "shob", "সব"
    PPKWS any, "any", "jekono", "যেকোনো"
    PPKWS target_os, "target_os", "lokkho_os", "লক্ষ্য_ওএস"
    PPKWS target_arch, "target_arch", "lokkho_sthapotto", "লক্ষ্য_স্থাপত্য"
    PPKWS target_family, "target_family", "lokkho_poribar", "লক্ষ্য_পরিবার"
    PPKWS debug_assertions, "debug_assertions", "truti_jachai", "ত্রুটি_যাচাই"
    PPKWS test, "test", "porikkha", "পরীক্ষা"
    PPKWS feature, "feature", "baisishtya", "বৈশিষ্ট্য"
    PPKWS panic, "panic", "panik", "প্যানিক"
    PPKWS catch_unwind, "catch_unwind", "panik_dhoro", "প্যানিক_ধরো"
    PPKWS match, "match", "milao", "মেলাও"
    PPKWS some, "Some", "kichu", "কিছু"
    PPKWS none, "None", "nei", "নেই"
    PPKWS ok, "Ok", "thik", "ঠিক"
    PPKWS err, "Err", "bhul", "ভুল"
    PPKWS self_kw, "self", "ami", "আমি"
    PPKWS self_t, "Self", "nije", "নিজে"
    PPKWS move, "move", "sorano", "সরানো"
    PPKWS for, "for", "jonno", "জন্য"
    PPKWS in, "in", "moddhe", "মধ্যে"
    PPKWS type, "type", "prokar", "প্রকার"
    PPKWS dyn, "dyn", "choloman", "চলমান"
    PPKWS await, "await", "opekkha", "অপেক্ষা"
    PPKWS f32, "f32", "doshomik32", "দশমিক৩২"
    PPKWS char, "char", "akkhor", "অক্ষর"
    PPKWS option, "Option", "bikolpo", "বিকল্প"
    PPKWS result, "Result", "folafol", "ফলাফল"
    PPKWS future, "Future", "Bhabishyat", "ভবিষ্যৎ"
    PPKWS task, "Task", "KajDol", "কাজদল"
    PPKWS arg, "arg", "jukti", "যুক্তি"
    PPKWS argc, "argc", "jukti_gona", "যুক্তিগণনা"
    PPKWS len, "len", "doirgho", "দৈর্ঘ্য"
    PPKWS block_on, "block_on", "chaliye_dao", "চালিয়ে_দাও"
    PPKWS spawn_task, "spawn_task", "dol_chalu", "দল_চালু"
    PPKWS ready_task, "ready_task", "prostut", "প্রস্তুত"
    PPKWS sleep_task, "sleep_task", "ghumo", "ঘুমো"
    PPKWS yield_task, "yield_task", "chharo", "ছাড়ো"
    PPKWS cancel_task, "cancel_task", "kaj_batil", "কাজ_বাতিল"
    PPKWS select2, "select2", "bachai2", "বাছাই২"
    PPKWS select3, "select3", "bachai3", "বাছাই৩"
    PPKWS select4, "select4", "bachai4", "বাছাই৪"
    PPKWS static, "static", "sthayi", "স্থায়ী"
    PPKWS u64, "u64", "osongkhya64", "অসংখ্যা৬৪"
    PPKWS usize, "usize", "akarsongkhya", "আকারসংখ্যা"
    PPKWS isize, "isize", "chinhoakarsongkhya", "চিহ্নআকারসংখ্যা"
    PPKWS i8, "i8", "songkhya8", "সংখ্যা৮"
    PPKWS c_char, "c_char", "c_akkhor", "সি_অক্ষর"
    PPKWS u8, "u8", "osongkhya8", "অসংখ্যা৮"
    PPKWS i16, "i16", "songkhya16", "সংখ্যা১৬"
    PPKWS u16, "u16", "osongkhya16", "অসংখ্যা১৬"
    PPKWS i32, "i32", "songkhya32", "সংখ্যা৩২"
    PPKWS u32, "u32", "osongkhya32", "অসংখ্যা৩২"
    PPKWS symbol_addr, "symbol_addr", "chinho_thikana", "চিহ্ন_ঠিকানা"
m_pp_res_en_pre: .asciz "reserved word: '"
m_pp_res_en_post: .asciz "' is a keyword/builtin and cannot be used as a name; rename it"
m_pp_res_bn_pre: .asciz "সংরক্ষিত শব্দ: '"
m_pp_res_bn_post: .asciz "' একটি কীওয়ার্ড/বিল্টইন, নাম হিসেবে ব্যবহার করা যাবে না; নাম বদলান"
m_pp_res_bl_pre: .asciz "reserved shobdo: '"
m_pp_res_bl_post: .asciz "' ekta keyword/builtin, nam hisebe byabohar kora jabe na; nam bodlan"
m_pp_static_en: .asciz "static error: static mut needs i64/bool, const initializer, unique name; access is unsafe-only and the name cannot be shadowed"
m_pp_static_bn: .asciz "স্থায়ী ভুল: স্থায়ী বদলানো-তে সংখ্যা/বুল, স্থির প্রাথমিক মান, অনন্য নাম দরকার; ব্যবহার অনিরাপদেই এবং নাম ছায়া করা যাবে না"
m_pp_static_bl: .asciz "sthayi bhul: sthayi bodlano-te songkhya/bul, sthir prathomik man, ononno nam dorkar; byabohar onirapod-ei ebong nam chhaya kora jabe na"
pp_ext_s_plus: .asciz " + "
pp_ext_s_load8: .asciz "load8(__pir_static_"
pp_ext_s_ptr_comma: .asciz "_ptr(), "
pp_ext_s_mul: .asciz " * "
pp_ext_s_store8: .asciz "store8(__pir_static_"
pp_ext_s_xmod: .asciz ", x % 256); "
pp_ext_s_xdiv: .asciz ", (x / "
pp_ext_s_modclose: .asciz ") % 256); "
pp_ext_s_ptrfn: .asciz "_ptr() -> i64 { return symbol_addr("
pp_ext_s_close_nl: .asciz "); }\n"
pp_ext_s_block_close: .asciz "}\n"
pp_ext_s_getfn: .asciz "_get() -> "
pp_ext_s_ret: .asciz " { return "
pp_ext_s_cast: .asciz "cast::<"
pp_ext_s_castopen: .asciz ">("
pp_ext_s_load64: .asciz ">(load64(__pir_static_"
pp_ext_s_ptr0close: .asciz "_ptr(), 0))"
pp_ext_s_ptr0ne: .asciz "_ptr(), 0) != 0"
pp_ext_s_bits64: .asciz "bits_f64(load64(__pir_static_"
pp_ext_s_bits32: .asciz "bits_f32("
pp_ext_s_semi_close: .asciz "; }\n"
pp_ext_s_setfn: .asciz "_set(v: "
pp_ext_s_setbody: .asciz ") -> i64 { "
pp_ext_s_setcast: .asciz "let mut x: i64 = cast::<i64>(v); if x < 0 { x = x + "
pp_ext_s_setadj: .asciz "; } "
pp_ext_s_store64: .asciz "store64(__pir_static_"
pp_ext_s_set1tail: .asciz "_ptr(), 0, cast::<i64>(v)); "
pp_ext_s_setbool1: .asciz "if v { store8(__pir_static_"
pp_ext_s_setbool2: .asciz "_ptr(), 0, 1); } else { store8(__pir_static_"
pp_ext_s_setbool3: .asciz "_ptr(), 0, 0); } "
pp_ext_s_set3tail: .asciz "_ptr(), 0, f64_bits(v)); "
pp_ext_s_setf32: .asciz "let mut x: i64 = f32_bits(v); if x < 0 { x = x + 4294967296; } "
pp_ext_s_ret0: .asciz "return 0; }\n"
pp_ext_s_extern_open: .asciz "extern \"C\" {\n"
pp_ext_s_semi_nl: .asciz ";\n"
pp_ext_s_ptr_call: .asciz "_ptr()"
pp_ext_s_static_pre2: .asciz "__pir_static_"
pp_s_static_pre: .asciz "unsafe fn __pir_static_"
pp_s_static_ptr1: .asciz "_ptr() -> i64 { let c: i64 = runtime_cell("
pp_s_static_ptr2: .asciz "); let p: i64 = load64(c, 0); if p != 0 { return p; } let q: i64 = syscall6(9, 0, 4096, 3, 34, 0 - 1, 0); store64(q, 0, "
pp_s_static_ptr3: .asciz "); let old: i64 = atomic_cas(c, 0, 0, q); if old != 0 { return old; } return q; }\n"
pp_s_static_get1: .asciz "_get() -> i64 { return load64(__pir_static_"
pp_s_static_getb: .asciz "_get() -> bool { return load64(__pir_static_"
pp_s_static_get2: .asciz "_ptr(), 0); }\n"
pp_s_static_get2b: .asciz "_ptr(), 0) != 0; }\n"
pp_s_static_set1: .asciz "_set(v: i64) -> i64 { store64(__pir_static_"
pp_s_static_set2: .asciz "_ptr(), 0, v); return 0; }\n"
pp_s_static_setb1: .asciz "_set(v: bool) -> i64 { if v { store64(__pir_static_"
pp_s_static_setb2: .asciz "_ptr(), 0, 1); } else { store64(__pir_static_"
pp_s_static_setb3: .asciz "_ptr(), 0, 0); } return 0; }\n"
pp_s_static_getcall: .asciz "_get()"
pp_s_static_setcall: .asciz "_set("
pp_s_static_close: .asciz ");"
pp_s_link_attr: .asciz "#[link_name = "
pp_s_link_close: .asciz "] "
pp_s_hyg_pre: .asciz "__hyg"
pp_k_linux: .asciz "linux"
pp_k_windows: .asciz "windows"
pp_k_macos: .asciz "macos"
pp_k_x86_64: .asciz "x86_64"
pp_k_arm64: .asciz "arm64"
pp_k_wasm32: .asciz "wasm32"
pp_k_unix: .asciz "unix"
m_lt_en: .asciz "lifetime error: outlives bound or variance does not allow this borrow"
m_lt_bn: .asciz "আয়ু ভুল: আউটলিভস বাঁধন বা ভ্যারিয়ান্স এই ধার অনুমোদন করে না"
m_lt_bl: .asciz "ayu bhul: outlives bandhon ba variance ei dhar onumodon kore na"
m_ss_en: .asciz "Send/Sync error: type is not Send/Sync for this thread or bound"
m_ss_bn: .asciz "Send/Sync ভুল: এই সুতা বা বাঁধনের জন্য টাইপটি Send/Sync নয়"
m_ss_bl: .asciz "Send/Sync bhul: ei suta ba bandhoner jonno type-ti Send/Sync noy"
m_pin_en: .asciz "Pin error: cannot move out of Pin or get_mut a non-Unpin value"
m_pin_bn: .asciz "পিন ভুল: Pin থেকে মান সরানো বা non-Unpin মানের get_mut করা যাবে না"
m_pin_bl: .asciz "pin bhul: Pin theke man sorano ba non-Unpin maner get_mut kora jabe na"
m_dc_en: .asciz "drop-check error: borrow stored in a droppable value may outlive its referent"
m_dc_bn: .asciz "ড্রপ-চেক ভুল: ফেলেদাও মানের ভেতরের ধার তার লক্ষ্যের চেয়ে বেশি বাঁচতে পারে"
m_dc_bl: .asciz "drop-check bhul: feledao maner bhitorer dhar tar lokkher cheye beshi banchte pare"
lang_n_pin: .asciz "Pin"; .asciz "pin"; .asciz "পিন"
lang_n_pdata: .asciz "PhantomData"; .asciz "chhaya_data"; .asciz "ছায়াডেটা"
lang_n_ppin: .asciz "PhantomPinned"; .asciz "chhaya_pin"; .asciz "ছায়াপিন"
lang_n_cell: .asciz "Cell"; .asciz "ghor"; .asciz "ঘর"
lang_n_atomic: .asciz "Atomic"; .asciz "paromanu"; .asciz "পরমাণু"
lang_n_mutex: .asciz "Mutex"; .asciz "tala"; .asciz "তালা"
lang_n_channel: .asciz "Channel"; .asciz "channel"; .asciz "চ্যানেল"
lang_n_vec: .asciz "Vec"; .asciz "vektor"; .asciz "ভেক্টর"
lang_n_map: .asciz "Map"; .asciz "manchitro"; .asciz "মানচিত্র"
lang_n_box: .asciz "Box"; .asciz "baksho"; .asciz "বাক্স"
lang_n_string: .asciz "String"; .asciz "nijlekha"; .asciz "নিজলেখা"
lang_n_thread: .asciz "Thread"; .asciz "suta"; .asciz "সুতা"
lang_n_tcpl: .asciz "TcpListener"; .asciz "tcp_shrota"; .asciz "টিসিপি_শ্রোতা"
lang_n_tcps: .asciz "TcpStream"; .asciz "tcp_dhara"; .asciz "টিসিপি_ধারা"
lang_n_pfn: .asciz "PhantomFn"; .asciz "chhaya_kaj"; .asciz "ছায়াকাজ"
lang_decl_tab: .quad lang_n_pin,lang_n_pdata,lang_n_ppin,lang_n_cell,lang_n_atomic,lang_n_mutex,lang_n_channel,lang_n_vec,lang_n_map,lang_n_box,lang_n_string,lang_n_thread,lang_n_tcpl,lang_n_tcps,lang_n_pfn
lang_n_send: .asciz "Send"; .asciz "pathano"; .asciz "পাঠানো"
lang_n_sync: .asciz "Sync"; .asciz "miliye"; .asciz "মিলিয়ে"
lang_n_unpin: .asciz "Unpin"; .asciz "pin_khola"; .asciz "পিন_খোলা"
lang_bound_tab: .quad lang_n_send,lang_n_sync,lang_n_unpin
lang_n_where: .asciz "where"; .asciz "jekhane"; .asciz "যেখানে"
lang_n_pingetmut: .asciz "pin_get_mut"; .asciz "pin_bodlano"; .asciz "পিন_বদলানো"
s_drop_t0: .asciz "Drop"; s_drop_t1: .asciz "FeleDao"; s_drop_t2: .asciz "ফেলেদাও"
s_drop_m0: .asciz "drop"; s_drop_m1: .asciz "fele_dao"; s_drop_m2: .asciz "ফেলে_দাও"
s_rbp_rdi: .asciz "(%rbp),%rdi\n"
s_mov_sp: .asciz " mov "
s_rsp_rdi: .asciz "(%rsp),%rdi\n"
s_rdi_rdi: .asciz "(%rdi),%rdi\n"
s_deref_rax: .asciz " mov (%rax),%rax\n"
