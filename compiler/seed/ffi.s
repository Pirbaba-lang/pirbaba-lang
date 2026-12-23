# Pirbaba seed compiler module: ffi (included by compiler/seed/main.s, in order).
# ---- FFI C interop (mirror stage1) ----
ffi_type_ok: # rax kind -> rax 1/0
    cmp $1,%rax; je 8f; cmp $2,%rax; je 8f; cmp $8,%rax; je 8f
    cmp $28,%rax; je 8f; cmp $36,%rax; je 8f; cmp $37,%rax; je 8f
    cmp $4,%rax; je 8f; cmp $5,%rax; je 8f; cmp $11,%rax; je 8f
    cmp $12,%rax; je 8f; cmp $26,%rax; je 8f; cmp $27,%rax; je 8f
    cmp $29,%rax; je 8f; cmp $30,%rax; je 8f
    cmp $38,%rax; jb 9f; cmp $48,%rax; ja 9f
8:  mov $1,%rax; ret
9:  xor %eax,%eax; ret
ffi_is_unit: # rax kind, rdx aux -> rax 1/0 (tuple synth n=0)
    cmp $6,%rax; jne 9f
    push %rbx; mov %rdx,%rax; call struct_entry; mov %rax,%rbx
    cmpq $3,296(%rbx); jne 8f
    cmpq $1,464(%rbx); jne 8f
    cmpq $0,16(%rbx); jne 8f
    pop %rbx; mov $1,%rax; ret
8:  pop %rbx
9:  xor %eax,%eax; ret
ffi_param_ok: # rax kind -> rax 1/0 (LC5 fn kind 23 allowed)
    cmp $23,%rax; je 8f
    jmp ffi_type_ok
8:  mov $1,%rax; ret
ffi_return_ok: # rax kind, rdx aux -> rax 1/0 (LC2 unit, LC5 fn)
    cmp $23,%rax; je 8f
    push %rax; push %rdx; call ffi_is_unit
    test %rax,%rax; pop %rdx; pop %rax; jnz 8f
    jmp ffi_type_ok
8:  mov $1,%rax; ret
ffi_parse_link_attr: # at pos; if #[link_name = "sym"] consume, set pending
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx
    movq $0,ffi_link_ptr(%rip); movq $0,ffi_link_len(%rip)
    call peekc; cmp $35,%rax; jne 9f
    incq pos(%rip); mov $91,%rdi; call expectc
    call peekident; test %rdx,%rdx; jz die_ffi
    mov %rax,-8(%rbp); mov %rdx,-16(%rbp); add %rdx,pos(%rip)
    mov -8(%rbp),%rdi; xor %rsi,%rsi; mov -16(%rbp),%rdx
    lea pp_k_link_name(%rip),%rcx; lea pp_k_link_name_bl(%rip),%r8
    lea pp_k_link_name_bn(%rip),%r9; call pp_kw3
    test %rax,%rax; jz die_ffi
    mov $61,%rdi; call expectc
    call peekc; cmp $34,%rax; jne die_ffi
    incq pos(%rip)
    mov pos(%rip),%rax; mov %rax,ffi_link_ptr(%rip); xor %rbx,%rbx
1:  mov pos(%rip),%rax; cmp endp(%rip),%rax; jae die_ffi
    cmpb $34,(%rax); je 2f
    cmpb $10,(%rax); je die_ffi
    incq pos(%rip); inc %rbx; jmp 1b
2:  mov %rbx,ffi_link_len(%rip); incq pos(%rip)
    mov $93,%rdi; call expectc
    # validate symbol as C identifier (swap ffi_name_*)
    mov ffi_name_ptr(%rip),%rax; mov %rax,-24(%rbp)
    mov ffi_name_len(%rip),%rax; mov %rax,-32(%rbp)
    mov ffi_link_ptr(%rip),%rax; mov %rax,ffi_name_ptr(%rip)
    mov ffi_link_len(%rip),%rax; mov %rax,ffi_name_len(%rip)
    cmpq $200,ffi_name_len(%rip); ja die_ffi
    call ffi_name_check
    mov -24(%rbp),%rax; mov %rax,ffi_name_ptr(%rip)
    mov -32(%rbp),%rax; mov %rax,ffi_name_len(%rip)
9:  pop %rbx; leave; ret
ffi_emit_symbol: # emit link symbol or ffi_name (no newline)
    call ffi_fn_index; lea ffi_link_len_arr(%rip),%rcx
    cmpq $0,(%rcx,%rax,8); je 1f
    mov (%rcx,%rax,8),%rdx; lea ffi_link_ptr_arr(%rip),%rcx
    mov (%rcx,%rax,8),%rsi; jmp emit
1:  mov ffi_name_ptr(%rip),%rsi; mov ffi_name_len(%rip),%rdx; jmp emit
ffi_fn_index: # -> rax index of ffi_name fn
    mov ffi_name_ptr(%rip),%rax; mov ffi_name_len(%rip),%rdx
    call find_fn; ret
ffi_name_check: # ffi_name_ptr/len set; die_ffi unless C identifier, non-kw
    mov ffi_name_ptr(%rip),%rax; mov ffi_name_len(%rip),%rdx
    test %rdx,%rdx; jz die_ffi
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    call kw_name_ok; test %rax,%rax; jnz die_ffi
    xor %rcx,%rcx
1:  cmp ffi_name_len(%rip),%rcx; jae 9f
    mov ffi_name_ptr(%rip),%rax; movzbq (%rax,%rcx),%rax
    cmp $95,%rax; je 8f
    cmp $65,%rax; jb 2f; cmp $90,%rax; jbe 8f
    cmp $97,%rax; jb 2f; cmp $122,%rax; jbe 8f
2:  test %rcx,%rcx; jz die_ffi
    cmp $48,%rax; jb die_ffi; cmp $57,%rax; ja die_ffi
8:  inc %rcx; jmp 1b
9:  ret
ffi_extend_rax: # rax kind; emit narrow/bool extension of %rax
    cmp $2,%rax; je 41f; cmp $38,%rax; je 38f; cmp $39,%rax; je 39f
    cmp $40,%rax; je 40f; cmp $41,%rax; je 41f; cmp $42,%rax; je 42f
    cmp $43,%rax; je 43f; cmp $47,%rax; je 43f; ret
38: lea s46s_tr38(%rip),%rsi; jmp emits
39: lea s46s_tr39(%rip),%rsi; jmp emits
40: lea s46s_tr40(%rip),%rsi; jmp emits
41: lea s46s_tr41(%rip),%rsi; jmp emits
42: lea s46s_tr42(%rip),%rsi; jmp emits
43: lea s46s_tr43(%rip),%rsi; jmp emits
ffi_extend_reg: # rax kind, rdi argreg idx; emit in-place extension
    cmp $2,%rax; je 1f; cmp $38,%rax; je 38f; cmp $39,%rax; je 39f
    cmp $40,%rax; je 40f; cmp $41,%rax; je 1f; cmp $42,%rax; je 2f
    cmp $43,%rax; je 43f; cmp $47,%rax; je 43f; ret
1:  lea s_ffi_and1(%rip),%rsi; jmp ffi_ext_reg_go
2:  lea s_ffi_and65535(%rip),%rsi; jmp ffi_ext_reg_go
43: lea s_ffi_sh32(%rip),%rsi; call emits
    lea argregs(%rip),%rcx; mov (%rcx,%rdi,8),%rsi; call emits
    lea s_ffi_shr32(%rip),%rsi; call emits
    lea argregs(%rip),%rcx; mov (%rcx,%rdi,8),%rsi; call emits
    lea s_nl(%rip),%rsi; jmp emits
38: lea s_ffi_sh56(%rip),%rsi; call emits
    lea argregs(%rip),%rcx; mov (%rcx,%rdi,8),%rsi; call emits
    lea s_ffi_sar56(%rip),%rsi; call emits
    lea argregs(%rip),%rcx; mov (%rcx,%rdi,8),%rsi; call emits
    lea s_nl(%rip),%rsi; jmp emits
39: lea s_ffi_sh48(%rip),%rsi; call emits
    lea argregs(%rip),%rcx; mov (%rcx,%rdi,8),%rsi; call emits
    lea s_ffi_sar48(%rip),%rsi; call emits
    lea argregs(%rip),%rcx; mov (%rcx,%rdi,8),%rsi; call emits
    lea s_nl(%rip),%rsi; jmp emits
40: lea s_ffi_sh32(%rip),%rsi; call emits
    lea argregs(%rip),%rcx; mov (%rcx,%rdi,8),%rsi; call emits
    lea s_ffi_sar32(%rip),%rsi; call emits
    lea argregs(%rip),%rcx; mov (%rcx,%rdi,8),%rsi; call emits
    lea s_nl(%rip),%rsi; jmp emits
ffi_ext_reg_go:
    push %rdi; call emits; pop %rdi
    lea argregs(%rip),%rcx; mov (%rcx,%rdi,8),%rsi; call emits
    lea s_nl(%rip),%rsi; jmp emits
fn_xptr: # rdi entry, rsi param idx>=6 -> rax fn_param_x record ptr
    lea fns(%rip),%rcx; mov %rdi,%rax; sub %rcx,%rax
    xor %rdx,%rdx; mov $384,%rcx; div %rcx
    imul $6,%rax; mov %rsi,%rcx; sub $6,%rcx; add %rcx,%rax
    imul $40,%rax; lea fn_param_x(%rip),%rcx; add %rcx,%rax; ret
ffi_ptype: # rdi entry, rsi param idx -> rax type (CL14 overflow first)
    cmp $6,%rsi; jae 1f; mov 32(%rdi,%rsi,8),%rax; ret
1:  push %rdi; push %rsi; call fn_xptr; pop %rsi; pop %rdi
    mov (%rax),%rax; test %rax,%rax; jnz 3f
    lea fns(%rip),%rcx; mov %rdi,%rax; sub %rcx,%rax
    xor %rdx,%rdx; mov $384,%rcx; div %rcx
    lea ffi_wide_arr(%rip),%rcx; mov (%rcx,%rax,8),%rax
    cmp $6,%rsi; je 2f; shr $8,%rax
2:  and $255,%rax
3:  ret
ffi_paux: # rdi entry, rsi param idx -> rax aux (CL14 overflow first)
    cmp $6,%rsi; jae 1f; mov 88(%rdi,%rsi,8),%rax; ret
1:  push %rdi; push %rsi; call fn_xptr; pop %rsi; pop %rdi
    cmpq $0,(%rax); je 4f; mov 8(%rax),%rax; ret
4:  lea fns(%rip),%rcx; mov %rdi,%rax; sub %rcx,%rax
    xor %rdx,%rdx; mov $384,%rcx; div %rcx
    lea ffi_wide_arr(%rip),%rcx; mov (%rcx,%rax,8),%rax
    cmp $6,%rsi; je 2f; shr $8,%rax
2:  shr $16,%rax; and $255,%rax; ret
fn_pname: # rdi entry, rsi idx -> rax ptr, rdx len
    cmp $6,%rsi; jae 1f
    cmp $3,%rsi; jae 2f
    mov 216(%rdi,%rsi,8),%rax; mov 240(%rdi,%rsi,8),%rdx; ret
2:  sub $3,%rsi; mov 136(%rdi,%rsi,8),%rax; mov 160(%rdi,%rsi,8),%rdx; ret
1:  call fn_xptr; mov 24(%rax),%rdx; mov 16(%rax),%rax; ret
fn_plt: # rdi entry, rsi idx -> rax lt id
    cmp $6,%rsi; jae 1f; mov 336(%rdi,%rsi,8),%rax; ret
1:  call fn_xptr; mov 32(%rax),%rax; ret
fn_words: # rdi entry -> rax total argument words
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rdi,-8(%rbp); movq $0,-16(%rbp); xor %rbx,%rbx
1:  mov -8(%rbp),%rax; cmp 24(%rax),%rbx; jae 9f
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call ffi_ptype
    incq -16(%rbp)
    cmp $8,%rax; je 2f; cmp $21,%rax; je 2f; cmp $22,%rax; je 2f
    cmp $23,%rax; je 2f; cmp $24,%rax; je 2f; cmp $25,%rax; jne 3f
2:  incq -16(%rbp)
3:  inc %rbx; jmp 1b
9:  mov -16(%rbp),%rax; pop %rbx; leave; ret
ffi_fn_word_ok: # rax kind -> rax 1/0 (one SysV int word, no float/str/fn)
    cmp $1,%rax; je 8f; cmp $2,%rax; je 8f
    cmp $4,%rax; je 8f; cmp $5,%rax; je 8f
    cmp $11,%rax; je 8f; cmp $12,%rax; je 8f
    cmp $26,%rax; je 8f; cmp $27,%rax; je 8f
    cmp $29,%rax; je 8f; cmp $30,%rax; je 8f
    cmp $31,%rax; je 8f; cmp $32,%rax; je 8f
    cmp $36,%rax; je 8f; cmp $37,%rax; je 8f
    cmp $38,%rax; jb 9f; cmp $47,%rax; ja 9f
8:  mov $1,%rax; ret
9:  xor %eax,%eax; ret
ffi_check_fn_sig: # rdi aux; die_ffi unless arity<=3 word params/ret
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rdi,-8(%rbp); call sig_n; mov %rax,-16(%rbp)
    cmp $3,%rax; ja die_ffi
    xor %rbx,%rbx
1:  cmp -16(%rbp),%rbx; jae 2f
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call sig_param
    call ffi_fn_word_ok; test %rax,%rax; jz die_ffi
    inc %rbx; jmp 1b
2:  mov -8(%rbp),%rdi; call sig_ret
    cmp $6,%rax; je 9f
    call ffi_fn_word_ok; test %rax,%rax; jz die_ffi
9:  pop %rbx; leave; ret
ffi_validate_sig: # rdi entry, rsi dir; die_ffi on bad type/words
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rdi,-8(%rbp); mov %rsi,-24(%rbp); movq $0,-16(%rbp); xor %rbx,%rbx
1:  mov -8(%rbp),%rax; cmp 24(%rax),%rbx; jae 2f
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call ffi_ptype
    push %rbx; call ffi_param_ok; pop %rbx
    test %rax,%rax; jz die_ffi
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call ffi_ptype; cmp $23,%rax; jne 14f
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call ffi_paux; mov %rax,%rdi; call ffi_check_fn_sig
14:
    incq -16(%rbp)
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call ffi_ptype
    cmp $8,%rax; je 10f; cmp $23,%rax; jne 11f
10: incq -16(%rbp)
11: cmpq $0,-24(%rbp); jne 12f
    cmpq $8,-16(%rbp); ja die_ffi; jmp 13f
12: cmpq $6,-16(%rbp); ja die_ffi
13: inc %rbx; jmp 1b
2:  cmpq $0,-24(%rbp); je 21f
    call ffi_fn_index; lea ffi_varargs_arr(%rip),%rcx
    cmpq $0,(%rcx,%rax,8); jne die_ffi
21: mov -8(%rbp),%rax; mov 80(%rax),%rdx; mov 16(%rax),%rax
    call ffi_return_ok
    test %rax,%rax; jz die_ffi
    mov -8(%rbp),%rax; cmpq $23,16(%rax); jne 22f
    mov 80(%rax),%rdi; call ffi_check_fn_sig
22:
    pop %rbx; leave; ret
ffi_emit_tramp_body: # rdi arity
    push %rbx; mov %rdi,%rbx
    lea s_tramp0(%rip),%rsi; call emits
    cmp $3,%rbx; jb 1f; lea s_tramp3(%rip),%rsi; call emits
1:  cmp $2,%rbx; jb 2f; lea s_tramp2(%rip),%rsi; call emits
2:  cmp $1,%rbx; jb 3f; lea s_tramp1(%rip),%rsi; call emits
3:  lea s_tramp_jmp(%rip),%rsi; call emits
    pop %rbx; ret
ffi_emit_stubgen: # rdi arity; code %rax env %rdx -> stub %rax
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov %rdi,-8(%rbp); movq $0,-16(%rbp)
    lea s_stub_pre(%rip),%rsi; call emits
    cmpq $3,-8(%rbp); jb 1f
    mov -16(%rbp),%rdi; mov $72,%rsi; call ffi_stub_byte
    mov -16(%rbp),%rdi; inc %rdi; mov $137,%rsi; call ffi_stub_byte
    mov -16(%rbp),%rdi; add $2,%rdi; mov $209,%rsi; call ffi_stub_byte
    addq $3,-16(%rbp)
1:  cmpq $2,-8(%rbp); jb 2f
    mov -16(%rbp),%rdi; mov $72,%rsi; call ffi_stub_byte
    mov -16(%rbp),%rdi; inc %rdi; mov $137,%rsi; call ffi_stub_byte
    mov -16(%rbp),%rdi; add $2,%rdi; mov $242,%rsi; call ffi_stub_byte
    addq $3,-16(%rbp)
2:  cmpq $1,-8(%rbp); jb 3f
    mov -16(%rbp),%rdi; mov $72,%rsi; call ffi_stub_byte
    mov -16(%rbp),%rdi; inc %rdi; mov $137,%rsi; call ffi_stub_byte
    mov -16(%rbp),%rdi; add $2,%rdi; mov $254,%rsi; call ffi_stub_byte
    addq $3,-16(%rbp)
3:  mov -16(%rbp),%rdi; mov $72,%rsi; call ffi_stub_byte
    mov -16(%rbp),%rdi; inc %rdi; mov $191,%rsi; call ffi_stub_byte
    lea s_stub_pop(%rip),%rsi; call emits
    mov -16(%rbp),%rax; add $2,%rax; call emitnum
    lea s_stub_r10(%rip),%rsi; call emits
    mov -16(%rbp),%rdi; add $10,%rdi; mov $72,%rsi; call ffi_stub_byte
    mov -16(%rbp),%rdi; add $11,%rdi; mov $184,%rsi; call ffi_stub_byte
    lea s_stub_pop(%rip),%rsi; call emits
    mov -16(%rbp),%rax; add $12,%rax; call emitnum
    lea s_stub_r10(%rip),%rsi; call emits
    mov -16(%rbp),%rdi; add $20,%rdi; mov $255,%rsi; call ffi_stub_byte
    mov -16(%rbp),%rdi; add $21,%rdi; mov $224,%rsi; call ffi_stub_byte
    lea s_stub_post(%rip),%rsi; call emits
    pop %rbx; leave; ret
ffi_stub_byte: # rdi off rsi byte
    push %rdi; push %rsi; lea s_stub_movb(%rip),%rsi; call emits
    pop %rax; call emitnum; lea s_stub_comma(%rip),%rsi; call emits
    pop %rax; call emitnum; lea s_stub_r10(%rip),%rsi; jmp emits
ffi_va_label: # rsi suffix cstr; emit .Lva<fidx><suffix>
    push %rsi; lea s_va_pre(%rip),%rsi; call emits
    call ffi_fn_index; call emitnum
    pop %rsi; jmp emits
ffi_va_labeldef: # rsi suffix; newline + label
    push %rsi; lea s_nl(%rip),%rsi; call emits; pop %rsi; jmp ffi_va_label
ffi_va_scr: # rax scr offset add; emit <scr+rax>(%rsp)  [scr in -8]
    add -8(%rbp),%rax; call emitnum
    lea s_va_rsp(%rip),%rsi; jmp emits
ffi_emit_varargs: # rdi dwords rsi intidx rdx xmmidx rcx stackidx r8 cstack
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx; push %r12
    mov %rdi,-16(%rbp); mov %rsi,-24(%rbp); mov %rdx,-32(%rbp)
    mov %rcx,-40(%rbp); mov %r8,%rax
    add $11,%rax; imul $8,%rax; add $48,%rax; add $15,%rax; and $-16,%rax
    sub $48,%rax; mov %rax,-8(%rbp)
    lea s_va_1(%rip),%rsi; call emits
    mov $32,%rax; call ffi_va_scr
    lea s_va_2(%rip),%rsi; call emits
    mov $40,%rax; call ffi_va_scr
    lea s_va_3(%rip),%rsi; call emits
    xor %eax,%eax; call ffi_va_scr
    lea s_va_4(%rip),%rsi; call emits
    mov $8,%rax; call ffi_va_scr
    lea s_va_5(%rip),%rsi; call emits
    mov -24(%rbp),%rax; call emitnum
    lea s_va_comma(%rip),%rsi; call emits
    mov $16,%rax; call ffi_va_scr
    lea s_va_5(%rip),%rsi; call emits
    mov -40(%rbp),%rax; call emitnum
    lea s_va_comma(%rip),%rsi; call emits
    mov $24,%rax; call ffi_va_scr
    lea s_va_loop(%rip),%rsi; call ffi_va_labeldef
    lea s_va_cmp(%rip),%rsi; call emits
    xor %eax,%eax; call ffi_va_scr
    lea s_va_jae(%rip),%rsi; call emits
    lea s_va_done(%rip),%rsi; call ffi_va_label
    lea s_va_mov(%rip),%rsi; call emits
    xor %eax,%eax; call ffi_va_scr
    lea s_va_add(%rip),%rsi; call emits
    mov -16(%rbp),%rax; call emitnum
    lea s_va_cmp6(%rip),%rsi; call emits
    lea s_va_stk(%rip),%rsi; call ffi_va_label
    lea s_va_lea48(%rip),%rsi; call emits
    lea s_va_val(%rip),%rsi; call ffi_va_label
    lea s_va_stk2(%rip),%rsi; call ffi_va_labeldef
    lea s_va_lea24(%rip),%rsi; call emits
    lea s_va_val2(%rip),%rsi; call ffi_va_labeldef
    lea s_va_movval(%rip),%rsi; call emits
    xor %eax,%eax; call ffi_va_scr
    lea s_va_bt(%rip),%rsi; call emits
    mov $32,%rax; call ffi_va_scr
    lea s_va_jnc(%rip),%rsi; call emits
    lea s_va_int(%rip),%rsi; call ffi_va_label
    lea s_va_mov(%rip),%rsi; call emits
    mov $8,%rax; call ffi_va_scr
    lea s_va_add2(%rip),%rsi; call emits
    mov -32(%rbp),%rax; call emitnum
    lea s_va_cmp8(%rip),%rsi; call emits
    lea s_va_fdone(%rip),%rsi; call ffi_va_label
    lea s_va_mov(%rip),%rsi; call emits
    xor %eax,%eax; call ffi_va_scr
    lea s_va_bt(%rip),%rsi; call emits
    mov $40,%rax; call ffi_va_scr
    lea s_va_jnc(%rip),%rsi; call emits
    lea s_va_fstk(%rip),%rsi; call ffi_va_label
    lea s_va_promote(%rip),%rsi; call emits
    lea s_va_fstk2(%rip),%rsi; call ffi_va_label
    lea s_va_mov(%rip),%rsi; call emits
    mov $24,%rax; call ffi_va_scr
    lea s_va_store(%rip),%rsi; call emits
    mov $24,%rax; call ffi_va_scr
    lea s_va_fdone2(%rip),%rsi; call ffi_va_labeldef
    lea s_va_incq(%rip),%rsi; call emits
    mov $8,%rax; call ffi_va_scr
    lea s_va_jmp(%rip),%rsi; call emits
    lea s_va_next(%rip),%rsi; call ffi_va_label
    lea s_va_int2(%rip),%rsi; call ffi_va_labeldef
    lea s_va_cmpq6(%rip),%rsi; call emits
    mov $16,%rax; call ffi_va_scr
    lea s_va_jae(%rip),%rsi; call emits
    lea s_va_istk(%rip),%rsi; call ffi_va_label
    xor %rbx,%rbx
1:  cmp $6,%rbx; jae 2f
    lea s_va_cmpq(%rip),%rsi; call emits
    mov %rbx,%rax; call emitnum
    lea s_va_comma(%rip),%rsi; call emits
    mov $16,%rax; call ffi_va_scr
    lea s_va_jne(%rip),%rsi; call emits
    lea s_va_i(%rip),%rsi; call ffi_va_label
    lea 1(%rbx),%rax; call emitnum
    lea s_va_movrax(%rip),%rsi; call emits
    lea argregs(%rip),%rcx; mov (%rcx,%rbx,8),%rsi; call emits
    lea s_va_jmp(%rip),%rsi; call emits
    lea s_va_idone(%rip),%rsi; call ffi_va_label
    lea s_va_i2(%rip),%rsi; call ffi_va_labeldef
    lea 1(%rbx),%rax; call emitnum
    lea s_va_colon(%rip),%rsi; call emits
    inc %rbx; jmp 1b
2:  lea s_va_istk2(%rip),%rsi; call ffi_va_labeldef
    lea s_va_mov(%rip),%rsi; call emits
    mov $24,%rax; call ffi_va_scr
    lea s_va_store(%rip),%rsi; call emits
    mov $24,%rax; call ffi_va_scr
    lea s_va_idone2(%rip),%rsi; call ffi_va_labeldef
    lea s_va_incq(%rip),%rsi; call emits
    mov $16,%rax; call ffi_va_scr
    lea s_va_next2(%rip),%rsi; call ffi_va_labeldef
    lea s_va_incq(%rip),%rsi; call emits
    xor %eax,%eax; call ffi_va_scr
    lea s_va_jmp(%rip),%rsi; call emits
    lea s_va_loop2(%rip),%rsi; call ffi_va_label
    lea s_va_done2(%rip),%rsi; call ffi_va_labeldef
    lea s_va_mov(%rip),%rsi; call emits
    mov $8,%rax; call ffi_va_scr
    lea s_va_add2(%rip),%rsi; call emits
    mov -32(%rbp),%rax; call emitnum
    lea s_va_al(%rip),%rsi; call emits
    lea s_va_al2(%rip),%rsi; call ffi_va_label
    lea s_va_al3(%rip),%rsi; call emits
    lea s_va_al4(%rip),%rsi; call ffi_va_labeldef
    lea s_va_colon(%rip),%rsi; call emits
    pop %r12; pop %rbx; leave; ret
ffi_emit_tramps: # rdi entry; emit .Lffitramp<fidx>_<i>/_r bodies
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx
    mov %rdi,-8(%rbp); xor %rbx,%rbx
1:  mov -8(%rbp),%rax; cmp 24(%rax),%rbx; jae 2f
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call ffi_ptype
    cmp $23,%rax; jne 11f
    lea s_tramp_pre(%rip),%rsi; call emits
    call ffi_fn_index; call emitnum
    lea s_va_us(%rip),%rsi; call emits
    mov %rbx,%rax; call emitnum
    lea s_va_colon(%rip),%rsi; call emits
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call ffi_paux
    mov %rax,%rdi; call sig_n; mov %rax,%rdi; call ffi_emit_tramp_body
11: inc %rbx; jmp 1b
2:  mov -8(%rbp),%rax; cmpq $23,16(%rax); jne 9f
    lea s_tramp_pre(%rip),%rsi; call emits
    call ffi_fn_index; call emitnum
    lea s_tramp_r(%rip),%rsi; call emits
    mov -8(%rbp),%rax; mov 80(%rax),%rdi; call sig_n; mov %rax,%rdi; call ffi_emit_tramp_body
9:  pop %rbx; leave; ret
ffi_emit_thunk: # rdi dir 0 import 1 export; ffi_name_* set, fn registered
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx; push %r12
    mov %rdi,-16(%rbp)
    mov ffi_name_ptr(%rip),%rax; mov ffi_name_len(%rip),%rdx; call find_fn
    cmp $0,%rax; jl die_ffi
    imul $384,%rax; lea fns(%rip),%rcx; add %rcx,%rax; mov %rax,-8(%rbp)
    mov %rax,%rdi; mov -16(%rbp),%rsi; call ffi_validate_sig
    cmpq $0,-16(%rbp); jne ffi_th_export
    lea s_align(%rip),%rsi; call emits
    mov ffi_name_ptr(%rip),%rax; mov ffi_name_len(%rip),%rdx
    call emitfnlabel; lea s_colon(%rip),%rsi; call emits
    call ffi_fn_index; lea ffi_varargs_arr(%rip),%rcx; cmpq $0,(%rcx,%rax,8); je 1f
    lea s_push_r10_ffi(%rip),%rsi; call emits
1:  lea s_ffi_pushall(%rip),%rsi; call emits
    # count SysV stack slots: int words past 6, float past 8 xmm
    movq $0,-32(%rbp); movq $0,-40(%rbp); movq $0,-56(%rbp); xor %rbx,%rbx
ffi_th_count_loop:
    mov -8(%rbp),%rax; cmp 24(%rax),%rbx; jae ffi_th_count_done
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call ffi_ptype; mov %rax,-48(%rbp)
    cmp $28,%rax; je ffi_th_count_float; cmp $48,%rax; je ffi_th_count_float
    cmp $8,%rax; je ffi_th_count_str
    cmp $23,%rax; je ffi_th_count_fn
    call ffi_th_count_int; jmp ffi_th_count_next
ffi_th_count_fn:
    call ffi_th_count_int; jmp ffi_th_count_next
ffi_th_count_str:
    call ffi_th_count_int; call ffi_th_count_int; jmp ffi_th_count_next
ffi_th_count_float:
    cmpq $8,-40(%rbp); jb 1f; incq -56(%rbp)
1:  incq -40(%rbp)
ffi_th_count_next:
    inc %rbx; jmp ffi_th_count_loop
ffi_th_count_int:
    cmpq $6,-32(%rbp); jb 1f; incq -56(%rbp)
1:  incq -32(%rbp); ret
ffi_th_count_done:
    lea s_ffi_align(%rip),%rsi; call emits
    call ffi_fn_index; lea ffi_varargs_arr(%rip),%rcx; cmpq $0,(%rcx,%rax,8); jne ffi_th_va_alloc
    cmpq $0,-56(%rbp); je ffi_th_imp_setup
    lea s_ffi_sub(%rip),%rsi; call emits
    mov -56(%rbp),%rax; imul $8,%rax; add $15,%rax; and $-16,%rax; call emitnum
    lea s_ffi_rsp_nl(%rip),%rsi; call emits; jmp ffi_th_imp_setup
ffi_th_va_alloc:
    lea s_ffi_sub(%rip),%rsi; call emits
    mov -56(%rbp),%rax; add $11,%rax; imul $8,%rax; add $48,%rax; add $15,%rax; and $-16,%rax; call emitnum
    lea s_ffi_rsp_nl(%rip),%rsi; call emits
ffi_th_imp_setup:
    mov -56(%rbp),%rax; mov %rax,-64(%rbp)
    movq $0,-24(%rbp); movq $0,-32(%rbp); movq $0,-40(%rbp); movq $0,-56(%rbp); xor %rbx,%rbx
ffi_th_stub_loop:
    mov -8(%rbp),%rax; cmp 24(%rax),%rbx; jae ffi_th_stub_done
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call ffi_ptype; mov %rax,-48(%rbp)
    cmp $23,%rax; jne ffi_th_stub_adv
    lea s_ffi_mov(%rip),%rsi; call emits
    call ffi_th_src_off; call emitnum
    lea s_ffi_rbp_rax(%rip),%rsi; call emits
    lea s_ffi_mov(%rip),%rsi; call emits
    incq -24(%rbp); call ffi_th_src_off; call emitnum; decq -24(%rbp)
    lea s_ffi_rbp_rdx(%rip),%rsi; call emits
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call ffi_paux
    mov %rax,%rdi; call sig_n; mov %rax,%rdi; call ffi_emit_stubgen
    lea s_ffi_mov_rax_comma(%rip),%rsi; call emits
    call ffi_th_src_off; call emitnum
    lea s_ffi_rbp_nl(%rip),%rsi; call emits
ffi_th_stub_adv:
    incq -24(%rbp)
    cmpq $8,-48(%rbp); je 1f; cmpq $23,-48(%rbp); jne 2f
1:  incq -24(%rbp)
2:  inc %rbx; jmp ffi_th_stub_loop
ffi_th_stub_done:
    movq $0,-24(%rbp); xor %rbx,%rbx
ffi_th_imp_loop:
    mov -8(%rbp),%rax; cmp 24(%rax),%rbx; jae ffi_th_imp_call
    mov -8(%rbp),%rdi; mov %rbx,%rsi; call ffi_ptype; mov %rax,-48(%rbp)
    cmp $28,%rax; je ffi_th_imp_float; cmp $48,%rax; je ffi_th_imp_float
    cmp $8,%rax; je ffi_th_imp_str
    cmp $23,%rax; je ffi_th_imp_fn
    call ffi_th_imp_int; jmp ffi_th_imp_next
ffi_th_imp_fn:
    call ffi_th_imp_int; incq -24(%rbp); jmp ffi_th_imp_next
ffi_th_imp_str:
    call ffi_th_imp_int; call ffi_th_imp_int; jmp ffi_th_imp_next
ffi_th_imp_float:
    cmpq $8,-40(%rbp); jae ffi_th_imp_float_stack
    lea s_ffi_movq(%rip),%rsi; call emits
    call ffi_th_src_off; call emitnum
    lea s_ffi_rbp_xmm(%rip),%rsi; call emits
    mov -40(%rbp),%rax; call emitnum; lea s_nl(%rip),%rsi; call emits
    jmp ffi_th_imp_float_done
ffi_th_imp_float_stack:
    lea s_ffi_mov(%rip),%rsi; call emits
    call ffi_th_src_off; call emitnum
    lea s_ffi_rbp_r10(%rip),%rsi; call emits
    mov -56(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_ffi_rsp_store(%rip),%rsi; call emits
    incq -56(%rbp)
ffi_th_imp_float_done:
    incq -24(%rbp); incq -40(%rbp)
ffi_th_imp_next:
    inc %rbx; jmp ffi_th_imp_loop
ffi_th_src_off: # internal word -24 -> rax rbp offset in thunk frame
    cmpq $6,-24(%rbp); jae 1f
    mov $48,%rax; mov -24(%rbp),%rcx; imul $8,%rcx; sub %rcx,%rax; ret
1:  mov -24(%rbp),%rax; sub $6,%rax; imul $8,%rax; add $64,%rax
    push %rax; call ffi_fn_index; lea ffi_varargs_arr(%rip),%rcx
    cmpq $0,(%rcx,%rax,8); pop %rax; je 2f; add $8,%rax
2:  ret
ffi_th_imp_int: # one int word: saved internal -> SysV int reg or stack slot
    cmpq $6,-32(%rbp); jae ffi_th_imp_int_stack
    lea s_ffi_mov(%rip),%rsi; call emits
    call ffi_th_src_off; call emitnum
    lea s_ffi_rbp_comma(%rip),%rsi; call emits
    mov -32(%rbp),%rcx; lea argregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi
    call emits; lea s_nl(%rip),%rsi; call emits
    jmp ffi_th_imp_int_done
ffi_th_imp_int_stack:
    lea s_ffi_mov(%rip),%rsi; call emits
    call ffi_th_src_off; call emitnum
    lea s_ffi_rbp_r10(%rip),%rsi; call emits
    mov -56(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_ffi_rsp_store(%rip),%rsi; call emits
    incq -56(%rbp)
ffi_th_imp_int_done:
    incq -24(%rbp); incq -32(%rbp); ret
ffi_th_imp_call:
    call ffi_fn_index; lea ffi_varargs_arr(%rip),%rcx
    cmpq $0,(%rcx,%rax,8); je ffi_th_imp_al
    mov -24(%rbp),%rdi; mov -32(%rbp),%rsi; mov -40(%rbp),%rdx
    mov -56(%rbp),%rcx; mov -64(%rbp),%r8; call ffi_emit_varargs
    lea s_ffi_call_sp(%rip),%rsi; call emits
    call ffi_emit_symbol; lea s_nl(%rip),%rsi; call emits
    jmp ffi_th_imp_retconv
ffi_th_imp_al:
    lea s_ffi_mov_eax(%rip),%rsi; call emits
    mov -40(%rbp),%rax; cmp $8,%rax; jbe 1f; mov $8,%rax
1:  call emitnum
    lea s_ffi_eax_call(%rip),%rsi; call emits
    call ffi_emit_symbol
    lea s_nl(%rip),%rsi; call emits
ffi_th_imp_retconv:
    mov -8(%rbp),%rax; mov 16(%rax),%rax
    cmp $28,%rax; je ffi_th_imp_retf; cmp $48,%rax; je ffi_th_imp_retf32
    cmp $8,%rax; je ffi_th_imp_rets
    call ffi_extend_rax; jmp ffi_th_imp_epilog
ffi_th_imp_retf:
    lea s_ffi_ret_xmm(%rip),%rsi; call emits; jmp ffi_th_imp_epilog
ffi_th_imp_retf32: # LC21: zero upper half
    lea s_ffi_ret_xmm32(%rip),%rsi; call emits; jmp ffi_th_imp_epilog
ffi_th_imp_rets:
    lea s_ffi_save_rdx(%rip),%rsi; call emits
ffi_th_imp_epilog:
    lea s_ffi_add8_popall(%rip),%rsi; call emits
    mov -8(%rbp),%rax; cmpq $8,16(%rax); jne 1f
    lea s_ffi_rest_rdx(%rip),%rsi; call emits
1:  mov -8(%rbp),%rax; cmpq $23,16(%rax); jne 2f
    lea s_mov_rax_rdx(%rip),%rsi; call emits
    lea s_lea_tramp(%rip),%rsi; call emits
    call ffi_fn_index; call emitnum
    lea s_tramp_r_rip(%rip),%rsi; call emits
2:  call ffi_fn_index; lea ffi_varargs_arr(%rip),%rcx
    cmpq $0,(%rcx,%rax,8); je ffi_th_ret
    lea s_pop_r10_ffi(%rip),%rsi; call emits
    jmp ffi_th_ret
ffi_th_export:
    lea s_ffi_globl(%rip),%rsi; call emits
    call ffi_emit_symbol
    lea s_nl(%rip),%rsi; call emits
    call ffi_emit_symbol
    lea s_colon(%rip),%rsi; call emits
    lea s_ffi_pushall(%rip),%rsi; call emits
    lea s_ffi_sub56(%rip),%rsi; call emits
    movq $0,-24(%rbp); movq $0,-32(%rbp); movq $0,-40(%rbp); xor %rbx,%rbx
ffi_th_exp_loop:
    mov -8(%rbp),%rax; cmp 24(%rax),%rbx; jae ffi_th_exp_call
    mov 32(%rax,%rbx,8),%rax; mov %rax,-48(%rbp)
    cmp $28,%rax; je ffi_th_exp_float; cmp $48,%rax; je ffi_th_exp_float
    cmp $8,%rax; je ffi_th_exp_str
    cmp $23,%rax; je ffi_th_exp_fn
    call ffi_th_exp_int
    mov -48(%rbp),%rax; mov -24(%rbp),%rdi; dec %rdi; call ffi_extend_reg
    jmp ffi_th_exp_next
ffi_th_exp_fn:
    call ffi_th_exp_int
    lea s_ffi_mov(%rip),%rsi; call emits
    mov -24(%rbp),%rcx; dec %rcx; lea argregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi; call emits
    lea s_va_comma(%rip),%rsi; call emits
    mov -24(%rbp),%rcx; lea argregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi; call emits
    lea s_nl(%rip),%rsi; call emits
    lea s_lea_tramp(%rip),%rsi; call emits
    call ffi_fn_index; call emitnum
    lea s_va_us(%rip),%rsi; call emits
    mov %rbx,%rax; call emitnum
    lea s_tramp_rip_comma(%rip),%rsi; call emits
    mov -24(%rbp),%rcx; dec %rcx; lea argregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi; call emits
    lea s_nl(%rip),%rsi; call emits
    incq -24(%rbp); jmp ffi_th_exp_next
ffi_th_exp_str:
    call ffi_th_exp_int; call ffi_th_exp_int; jmp ffi_th_exp_next
ffi_th_exp_float:
    lea s_ffi_movq(%rip),%rsi; call emits
    mov -40(%rbp),%rax; imul $8,%rax; add $8,%rax; call emitnum
    lea s_ffi_rsp_comma(%rip),%rsi; call emits
    mov -24(%rbp),%rcx; lea argregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi
    call emits; lea s_nl(%rip),%rsi; call emits
    cmpq $48,-48(%rbp); jne 1f # LC21: zero upper half of f32
    lea s_ffi_sh32(%rip),%rsi; call emits
    mov -24(%rbp),%rcx; lea argregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi
    call emits
    lea s_ffi_shr32(%rip),%rsi; call emits
    mov -24(%rbp),%rcx; lea argregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi
    call emits; lea s_nl(%rip),%rsi; call emits
1:  incq -24(%rbp); incq -40(%rbp)
ffi_th_exp_next:
    inc %rbx; jmp ffi_th_exp_loop
ffi_th_exp_int: # one int word: saved SysV int -> internal word reg
    lea s_ffi_mov(%rip),%rsi; call emits
    mov $5,%rax; sub -32(%rbp),%rax; imul $8,%rax; add $56,%rax; call emitnum
    lea s_ffi_rsp_comma(%rip),%rsi; call emits
    mov -24(%rbp),%rcx; lea argregs(%rip),%rsi; mov (%rsi,%rcx,8),%rsi
    call emits; lea s_nl(%rip),%rsi; call emits
    incq -24(%rbp); incq -32(%rbp); ret
ffi_th_exp_call:
    lea s_call(%rip),%rsi; call emits
    mov ffi_name_ptr(%rip),%rax; mov ffi_name_len(%rip),%rdx
    call emitfnlabel; lea s_nl(%rip),%rsi; call emits
    mov -8(%rbp),%rax; mov 16(%rax),%rax
    cmp $28,%rax; je ffi_th_exp_retf; cmp $48,%rax; je ffi_th_exp_retf32
    cmp $23,%rax; je ffi_th_exp_retfn
    cmp $8,%rax; jne ffi_th_exp_epilog
    lea s_ffi_save_rdx(%rip),%rsi; call emits; jmp ffi_th_exp_epilog
ffi_th_exp_retfn:
    mov -8(%rbp),%rax; mov 80(%rax),%rdi; call sig_n; mov %rax,%rdi; call ffi_emit_stubgen; jmp ffi_th_exp_epilog
ffi_th_exp_retf:
    lea s_ffi_ret_rax_xmm(%rip),%rsi; call emits; jmp ffi_th_exp_epilog
ffi_th_exp_retf32:
    lea s_ffi_ret_eax_xmm(%rip),%rsi; call emits
ffi_th_exp_epilog:
    lea s_ffi_add56_popall(%rip),%rsi; call emits
    mov -8(%rbp),%rax; cmpq $8,16(%rax); jne ffi_th_ret
    lea s_ffi_rest_rdx(%rip),%rsi; call emits
ffi_th_ret:
    lea s_ffi_ret(%rip),%rsi; call emits
    mov -8(%rbp),%rdi; call ffi_emit_tramps
    pop %r12; pop %rbx; leave; ret
parse_extern_decl: # [link attr] [unsafe] fn name(params[, ...]) [-> T] ;
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx
    movq $0,ffi_varargs_pend(%rip); call ffi_parse_link_attr
    movq $0,fn_inline_mark(%rip); movq $0,gen_nparams(%rip)
    movq $0,fn_sret_size(%rip); movq $0,fn_async_pending(%rip)
    movq $-1,ret_ref_param(%rip); movq $0,lt_decl_count(%rip)
    mov $33,%rdi; call acceptkw
    mov $1,%rdi; call acceptkw; test %rax,%rax; jz die_ffi
    call peekident; test %rdx,%rdx; jz die_ffi
    mov %rax,ffi_name_ptr(%rip); mov %rdx,ffi_name_len(%rip)
    add %rdx,pos(%rip); call ffi_name_check
    mov ffi_name_ptr(%rip),%rax; mov ffi_name_len(%rip),%rdx; call find_fn
    cmp $0,%rax; jge die_ffi
    mov $40,%rdi; call expectc; xor %rbx,%rbx; movq $0,-8(%rbp)
1:  mov $41,%rdi; call acceptc; test %rax,%rax; jnz 3f
    cmp $8,%rbx; jae die_ffi
    call peekc; cmp $46,%rax; je ffi_decl_varargs
    mov $9,%rdi; call acceptkw; mov %rax,-16(%rbp)
    call peekident; test %rdx,%rdx; jz die_ffi
    lea param_name_ptrs(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea param_name_lens(%rip),%rcx; mov %rdx,(%rcx,%rbx,8)
    add %rdx,pos(%rip)
    mov $58,%rdi; call expectc; push %rbx; call parse_type; pop %rbx
    mov %rax,-24(%rbp); call ffi_param_ok; test %rax,%rax; jz die_ffi
    incq -8(%rbp); cmpq $8,-24(%rbp); je 10f; cmpq $23,-24(%rbp); jne 11f
10: incq -8(%rbp)
11: cmpq $8,-8(%rbp); ja die_ffi
    lea param_types(%rip),%rcx; mov -24(%rbp),%rax; mov %rax,(%rcx,%rbx,8)
    lea param_auxs(%rip),%rcx; mov parsed_aux(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    lea param_lt_ids(%rip),%rcx; movq $0,(%rcx,%rbx,8)
    inc %rbx; mov $44,%rdi; call acceptc; jmp 1b
ffi_decl_varargs:
    test %rbx,%rbx; jz die_ffi
    movq $1,ffi_varargs_pend(%rip)
    addq $3,pos(%rip); mov $41,%rdi; call expectc
3:  mov %rbx,param_count(%rip)
    movq $1,fn_ret_type(%rip); movq $0,fn_ret_aux(%rip)
    call peekc; cmp $45,%rax; jne 4f
    incq pos(%rip); mov $62,%rdi; call expectc; call parse_type
    mov %rax,fn_ret_type(%rip); mov parsed_aux(%rip),%rax
    mov %rax,fn_ret_aux(%rip)
    mov fn_ret_aux(%rip),%rdx; mov fn_ret_type(%rip),%rax; call ffi_return_ok; test %rax,%rax; jz die_ffi
4:  mov $59,%rdi; call expectc
    movq $1,fn_unsafe(%rip); movq $0,inline_elig(%rip)
    movq $0,inline_body_ptr(%rip); movq $0,inline_body_len(%rip)
    movq $1,fn_is_decl(%rip)
    mov ffi_name_ptr(%rip),%rax; mov ffi_name_len(%rip),%rdx
    call register_fn
    movq $0,fn_is_decl(%rip)
    mov ffi_name_ptr(%rip),%rax; mov ffi_name_len(%rip),%rdx; call find_fn
    lea ffi_kind_arr(%rip),%rcx; movq $1,(%rcx,%rax,8)
    lea ffi_varargs_arr(%rip),%rcx; mov ffi_varargs_pend(%rip),%rdx; mov %rdx,(%rcx,%rax,8)
    lea ffi_link_ptr_arr(%rip),%rcx; mov ffi_link_ptr(%rip),%rdx; mov %rdx,(%rcx,%rax,8)
    lea ffi_link_len_arr(%rip),%rcx; mov ffi_link_len(%rip),%rdx; mov %rdx,(%rcx,%rax,8)
    lea param_types(%rip),%rcx; mov 48(%rcx),%rdx; mov 56(%rcx),%rsi
    imul $256,%rsi; add %rsi,%rdx
    lea param_auxs(%rip),%rcx; mov 48(%rcx),%rsi; and $255,%rsi
    imul $65536,%rsi; add %rsi,%rdx
    mov 56(%rcx),%rsi; and $255,%rsi; imul $16777216,%rsi; add %rsi,%rdx
    lea ffi_wide_arr(%rip),%rcx; mov %rdx,(%rcx,%rax,8)
    xor %rdi,%rdi; call ffi_emit_thunk
    pop %rbx; leave; ret
parse_extern:
    push %rbp; mov %rsp,%rbp; sub $32,%rsp; push %rbx
    mov $104,%rdi; call acceptkw; test %rax,%rax; jz die_ffi
    call peekc; cmp $34,%rax; jne die_ffi
    mov pos(%rip),%rax
    cmpb $67,1(%rax); jne die_ffi; cmpb $34,2(%rax); jne die_ffi
    addq $3,pos(%rip)
    call peekc; cmp $123,%rax; jne parse_extern_one
    incq pos(%rip)
1:  call peekc; cmp $125,%rax; je 2f
    test %rax,%rax; jz die_ffi
    call parse_extern_decl; jmp 1b
2:  incq pos(%rip); pop %rbx; leave; ret
parse_extern_one: # decl (;) or export definition ({...})
    mov pos(%rip),%rax; mov %rax,-8(%rbp)
    # scan for first ; or { at paren depth 0
    mov %rax,%rbx; xor %rcx,%rcx
1:  cmp endp(%rip),%rbx; jae die_ffi
    movzbq (%rbx),%rax
    cmp $40,%rax; jne 11f; inc %rcx; jmp 19f
11: cmp $41,%rax; jne 12f; dec %rcx; jmp 19f
12: test %rcx,%rcx; jnz 19f
    cmp $59,%rax; je parse_extern_decl_go
    cmp $123,%rax; je parse_extern_def
19: inc %rbx; jmp 1b
parse_extern_decl_go:
    call parse_extern_decl; pop %rbx; leave; ret
parse_extern_def:
    call ffi_parse_link_attr
    mov ffi_link_ptr(%rip),%rax; mov %rax,-16(%rbp)
    mov ffi_link_len(%rip),%rax; mov %rax,-24(%rbp)
    mov pos(%rip),%rax; mov %rax,-8(%rbp)
    # validate name first: [unsafe] fn name, no generics
    mov $33,%rdi; call acceptkw
    mov $1,%rdi; call acceptkw; test %rax,%rax; jz die_ffi
    call peekident; test %rdx,%rdx; jz die_ffi
    mov %rax,ffi_name_ptr(%rip); mov %rdx,ffi_name_len(%rip)
    call ffi_name_check
    mov -8(%rbp),%rax; mov %rax,pos(%rip)
    call parse_fn
    mov ffi_name_ptr(%rip),%rax; mov ffi_name_len(%rip),%rdx; call find_fn
    cmp $0,%rax; jl die_ffi
    lea ffi_kind_arr(%rip),%rcx; cmpq $0,(%rcx,%rax,8); jne die_ffi
    movq $2,(%rcx,%rax,8)
    lea ffi_link_ptr_arr(%rip),%rcx; mov -16(%rbp),%rdx; mov %rdx,(%rcx,%rax,8)
    lea ffi_link_len_arr(%rip),%rcx; mov -24(%rbp),%rdx; mov %rdx,(%rcx,%rax,8)
    mov -16(%rbp),%rax; mov %rax,ffi_link_ptr(%rip)
    mov -24(%rbp),%rax; mov %rax,ffi_link_len(%rip)
    mov $1,%rdi; call ffi_emit_thunk
    pop %rbx; leave; ret
parse_program:
    call init_drop_traits
1:  call peekc; test %rax,%rax; jz 9f
    call peekident; test %rdx,%rdx; jz die
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    cmp $13,%rax; je 2f; cmp $14,%rax; je 2f
    cmp $40,%rax; je 4f; cmp $41,%rax; je 5f
    cmp $32,%rax; je 3f; cmp $104,%rax; je 6f
    call tr_prescan_impls; call parse_fn; jmp 1b
6:  call parse_extern; jmp 1b
4:  call parse_trait; jmp 1b
5:  call tr_prescan_impls; call parse_impl; jmp 1b
2:  mov %rax,%rdi; call parse_decl; jmp 1b
3:  call parse_fn_decl; jmp 1b
9:  ret
parse_fn_decl: # decl fn name(params) -> type ;
    movq $0,fn_inline_mark(%rip)
    movq $0,param_words(%rip)
    movq $0,gen_nparams(%rip); movq $0,fn_sret_size(%rip); movq $0,hint_kind(%rip)
    movq $0,lt_decl_count(%rip); movq $-1,ret_ref_param(%rip)
    movq $0,lang_lt_edge_count(%rip); movq $0,lang_recv_kind(%rip)
    movq $-2,lang_cur_origin(%rip); movq $0,lang_ret_lt_len(%rip)
    mov $32,%rdi; call acceptkw; test %rax,%rax; jz die
    movq $0,fn_async_pending(%rip)
    mov $62,%rdi; call acceptkw; mov %rax,fn_async_pending(%rip)
    mov $33,%rdi; call acceptkw; mov %rax,fn_unsafe(%rip)
    cmpq $0,fn_async_pending(%rip); jne pfd_fn
    mov $62,%rdi; call acceptkw; mov %rax,fn_async_pending(%rip)
pfd_fn:
    mov $1,%rdi; call acceptkw; test %rax,%rax; jz die
    call peekident; test %rdx,%rdx; jz die
    mov %rax,cur_fn_name_ptr(%rip); mov %rdx,cur_fn_name_len(%rip)
    push %rax; push %rdx; add %rdx,pos(%rip)
    call peekc; cmp $60,%rax; jne 71f
    cmpq $0,fn_async_pending(%rip); jne die_type
    call parse_lt_decl
71: mov $40,%rdi; call expectc; xor %rbx,%rbx
1:  mov $41,%rdi; call acceptc; test %rax,%rax; jnz 3f
    cmp $12,%rbx; jae die_params
    mov $9,%rdi; call acceptkw
    call peekident; test %rdx,%rdx; jz die; add %rdx,pos(%rip)
    mov $58,%rdi; call expectc; push %rbx; call parse_type; pop %rbx
    cmp $3,%rax; je die_type
    # HB3/CL5: do not reject composite parameters in a decl.
    # Generated decls are prepended text, so dying here pointed
    # at the expanded decl line; the definition's parse_fn
    # rejects with die_cl5 at the real parameter.
31: cmpq $0,fn_async_pending(%rip); je pfd_pw
    cmp $2,%rax; jbe pfd_pw; cmp $28,%rax; jne die_type
pfd_pw:
    call count_param_word
    lea param_types(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea param_auxs(%rip),%rcx; mov parsed_aux(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    push %rbx; call lt_id_of_parsed; pop %rbx
    lea param_lt_ids(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; mov $44,%rdi; call acceptc; jmp 1b
3:  mov %rbx,param_count(%rip)
    cmpq $0,fn_async_pending(%rip); je pfd_cnt
    cmp $3,%rbx; ja die_type
pfd_cnt:
    movq $1,fn_ret_type(%rip); movq $0,fn_ret_aux(%rip)
    movq $0,parsed_lt_len(%rip)
    call peekc; cmp $45,%rax; jne pfd_where; incq pos(%rip); mov $62,%rdi; call expectc
    call parse_type
    cmp $3,%rax; je die_type
    mov %rax,fn_ret_type(%rip); mov parsed_aux(%rip),%rax; mov %rax,fn_ret_aux(%rip)
pfd_where:
    mov $-1,%rdi; call lang_parse_where
    call resolve_ret_ref
6:  cmpq $0,fn_async_pending(%rip); je pfd_ret
    cmpq $2,fn_ret_type(%rip); jbe pfd_ret; cmpq $28,fn_ret_type(%rip); jne die_type
pfd_ret:
    cmpq $6,fn_ret_type(%rip); jne pfd_sret
    mov cur_fn_name_ptr(%rip),%rax; mov cur_fn_name_len(%rip),%rdx
    call kwid; cmp $10,%rax; je die_type
    mov $6,%rax; mov fn_ret_aux(%rip),%rdx; call ffi_is_unit
    test %rax,%rax; jnz 62f
    mov $6,%rax; mov fn_ret_aux(%rip),%rdi; call type_size
    test %rax,%rax; jnz 64f; mov $1,%rax
64: mov %rax,fn_sret_size(%rip); jmp 62f
pfd_sret:
    cmpq $7,fn_ret_type(%rip); je 61f; cmpq $9,fn_ret_type(%rip); je 61f
    cmpq $10,fn_ret_type(%rip); jne 62f
61: mov fn_ret_type(%rip),%rax; mov fn_ret_aux(%rip),%rdi; call type_size
    cmp $2,%rax; jbe 62f; dec %rax; mov %rax,fn_sret_size(%rip)
62: mov $59,%rdi; call expectc
    movq $0,inline_elig(%rip); movq $0,inline_body_ptr(%rip); movq $0,inline_body_len(%rip)
    movq $1,fn_is_decl(%rip)
    pop %rdx; pop %rax; call register_fn
    cmpq $0,fn_async_pending(%rip); je pfd_done
    mov cur_fn_name_ptr(%rip),%rax; mov cur_fn_name_len(%rip),%rdx
    call find_fn; lea fn_async_arr(%rip),%rcx; movq $1,(%rcx,%rax,8)
pfd_done:
    movq $0,fn_is_decl(%rip); ret
parse_fn:
    # SY2 decl-mode: register signature only, skip body, emit
    # nothing. Captured+cleared so nested instance parses (which
    # only happen from bodies) never inherit it.
    mov tr_decl_mode(%rip),%rax; mov %rax,pf_decl_mode(%rip)
    mov %rax,emit_suppress(%rip); movq $0,tr_decl_mode(%rip)
    mov async_depth(%rip),%rax; cmp $16,%rax; jae die
    imul $24,%rax; lea async_save_tab(%rip),%rcx; add %rcx,%rax
    mov cur_async(%rip),%rcx; mov %rcx,(%rax)
    mov async_await_count(%rip),%rcx; mov %rcx,8(%rax)
    mov async_fn_id(%rip),%rcx; mov %rcx,16(%rax)
    incq async_depth(%rip)
    mov $37,%rdi; call acceptkw; mov %rax,fn_inline_mark(%rip)
    movq $0,fn_async_pending(%rip); movq $0,cur_async(%rip)
    movq $0,param_words(%rip)
    movq $0,lt_decl_count(%rip); movq $-1,ret_ref_param(%rip)
    movq $0,lang_lt_edge_count(%rip); movq $0,lang_recv_kind(%rip)
    movq $-2,lang_cur_origin(%rip); movq $0,lang_ret_lt_len(%rip)
    movq $0,gen_nparams(%rip); movq $0,fn_sret_size(%rip)
    movq $0,cur_sret_size(%rip); movq $0,hint_kind(%rip); movq $0,gp_n(%rip)
    mov $62,%rdi; call acceptkw; mov %rax,fn_async_pending(%rip)
    mov $33,%rdi; call acceptkw; mov %rax,fn_unsafe(%rip)
    cmpq $0,fn_async_pending(%rip); jne pf_fn
    mov $62,%rdi; call acceptkw; mov %rax,fn_async_pending(%rip)
pf_fn:
    cmpq $0,fn_async_pending(%rip); je pf_ok
    cmpq $0,fn_inline_mark(%rip); jne die_type
    cmpq $0,tr_ctx_kind(%rip); jne die_type
pf_ok:
    mov $1,%rdi; call acceptkw; test %rax,%rax; jz die
    call peekident; test %rdx,%rdx; jz die
    mov %rax,cur_fn_name_ptr(%rip); mov %rdx,cur_fn_name_len(%rip)
    push %rax; push %rdx; add %rdx,pos(%rip)
    cmpq $0,tr_ctx_kind(%rip); je 80f
    call peekc; cmp $60,%rax; jne 801f
    mov pos(%rip),%rax; inc %rax
802: movzbq (%rax),%rcx
    cmp $32,%rcx; je 803f; cmp $9,%rcx; je 803f
    cmp $10,%rcx; je 803f; cmp $13,%rcx; jne 804f
803: inc %rax; jmp 802b
804: cmp $39,%rcx; jne die_trait
801: mov 8(%rsp),%rdi; mov (%rsp),%rsi; call tr_mangle
    mov %rax,8(%rsp); mov %rdx,(%rsp)
80: call peekc; cmp $60,%rax; jne 81f
    cmpq $0,fn_async_pending(%rip); jne die_type
    mov pos(%rip),%rax; inc %rax
82: movzbq (%rax),%rcx
    cmp $32,%rcx; je 83f; cmp $9,%rcx; je 83f
    cmp $10,%rcx; je 83f; cmp $13,%rcx; jne 84f
83: inc %rax; jmp 82b
84: cmp $39,%rcx; jne parse_generic_fn
    call parse_lt_decl; test %rax,%rax; jnz 81f
    movq $1,lang_angle_open(%rip); jmp parse_generic_fn
81: pop %rdx; pop %rax; push %rax; push %rdx
    push %rax; push %rdx; lea s_align(%rip),%rsi; call emits; pop %rdx; pop %rax; call emitfnlabel
    lea s_colon(%rip),%rsi; call emits
    incq curfnid(%rip); mov curfnid(%rip),%rax; mov %rax,ret_label(%rip); lea s_Lret(%rip),%rax; mov %rax,ret_prefix(%rip); movq $0,temp_used(%rip)
    call flush # prologue must stay in outbuf for backpatch (see .prr parse_fn)
    mov outpos(%rip),%rax; mov %rax,prolog_pos(%rip)
    mov flushctr(%rip),%rax; mov %rax,prolog_flush(%rip)
    lea s_prolog(%rip),%rsi; call emits
    mov outpos(%rip),%rax; sub prolog_pos(%rip),%rax; mov %rax,prolog_len(%rip)
    movq $0,varcount(%rip); movq $1,nextslot(%rip); movq $0,maxslot(%rip)
    movq $0,regcount(%rip); movq $0,maxregcount(%rip); movq $0,force_frame(%rip); movq $0,borrowed_bitmap(%rip)
    cmpq $0,fn_async_pending(%rip); je pf_noasync
    movq $13,nextslot(%rip); movq $12,maxslot(%rip); movq $1,force_frame(%rip)
    mov curfnid(%rip),%rax; mov %rax,async_fn_id(%rip)
    movq $0,async_await_count(%rip)
pf_noasync:
    movq $0,xmmcount(%rip); movq $0,fdest(%rip); movq $0,fdest_done(%rip); movq $0,fscratch_mask(%rip)
    movq $0,fborrow_count(%rip); movq $0,fborrow_overflow(%rip)
    movq $-1,loop_idx(%rip); movq $0,loop_dirty(%rip); movq $0,while_depth(%rip); movq $0,if_depth(%rip); movq $0,chk_idx(%rip)
    movq $0,loop_id(%rip); movq $0,loop_rotate(%rip); movq $0,loop_defer_base(%rip); movq $0,loop_cont_used(%rip)
    movq $0,block_depth(%rip); movq $0,cfg_depth(%rip); movq $0,pin_count(%rip)
    movq $0,loop_cfg_depth(%rip); movq $0,pm_count(%rip); call clear_expr_targ
    movq $0,inline_budget(%rip); movq $0,cond_positive(%rip); movq $0,cmov_active(%rip)
    movq $0,lang_lb_count(%rip); movq $0,lang_lb_overflow(%rip)
    call fborrow_scan_fn
    mov $40,%rdi; call expectc
    xor %rbx,%rbx
1:  mov $41,%rdi; call acceptc; test %rax,%rax; jnz 3f
    cmp $12,%rbx; jae die_params
    cmpq $0,tr_ctx_kind(%rip); je 101f; test %rbx,%rbx; jnz 101f
    movq $0,parsed_lt_len(%rip); movq $0,parsed_lt_ptr(%rip)
    call peekc; cmp $38,%rax; jne 102f
    incq pos(%rip)
    mov $39,%rdi; call acceptc; test %rax,%rax; jz 1025f
    call peekident; test %rdx,%rdx; jz die_lifetime
    mov %rax,parsed_lt_ptr(%rip); mov %rdx,parsed_lt_len(%rip)
    add %rdx,pos(%rip)
1025: mov $9,%rdi; call acceptkw; mov %rax,tr_recv_mut(%rip)
    mov $39,%rdi; call acceptc; test %rax,%rax; jz 106f
    call peekident; test %rdx,%rdx; jz die_trait
    cmpq $0,parsed_lt_len(%rip); jne 105f
    mov %rax,parsed_lt_ptr(%rip); mov %rdx,parsed_lt_len(%rip)
105: add %rdx,pos(%rip)
    cmpq $0,tr_recv_mut(%rip); jne 106f
    mov $9,%rdi; call acceptkw; mov %rax,tr_recv_mut(%rip)
106: call peekident; test %rdx,%rdx; jz die_trait
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    cmp $44,%rax; jne die_trait
    lea param_name_ptrs(%rip),%rax; mov %rcx,(%rax)
    lea param_name_lens(%rip),%rax; mov %rdx,(%rax)
    add %rdx,pos(%rip)
    movq $1,tr_ctx_recv(%rip); cmpq $0,tr_recv_mut(%rip); je 103f
    movq $2,tr_ctx_recv(%rip)
103: mov tr_ctx_recv(%rip),%rax; mov %rax,lang_recv_kind(%rip)
    mov tr_ctx_recv(%rip),%rdi; call tr_recv_type; jmp 104f
102: call peekident; test %rdx,%rdx; jz 101f
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    cmp $44,%rax; jne 101f
    mov pos(%rip),%rax; add %rdx,%rax
1021: cmp endp(%rip),%rax; jae 101f; movzbq (%rax),%r8
    cmp $32,%r8; je 1022f; cmp $9,%r8; je 1022f
    cmp $10,%r8; je 1022f; cmp $13,%r8; jne 1023f
1022: inc %rax; jmp 1021b
1023: cmp $44,%r8; je 1024f; cmp $41,%r8; jne 101f
1024: lea param_name_ptrs(%rip),%rax; mov %rcx,(%rax)
    lea param_name_lens(%rip),%rax; mov %rdx,(%rax)
    add %rdx,pos(%rip)
    movq $3,tr_ctx_recv(%rip)
    cmpq $6,tr_ctx_kind(%rip); je die_trait
    cmpq $7,tr_ctx_kind(%rip); je die_trait
    mov tr_ctx_kind(%rip),%rax; mov tr_ctx_aux(%rip),%rcx
    mov %rcx,tr_aux_out(%rip)
104: mov %rax,new_type(%rip)
    mov tr_aux_out(%rip),%rax; mov %rax,new_arrlen(%rip)
    movq $0,new_mut(%rip); movq $1,new_size(%rip)
    mov new_type(%rip),%rax; call count_param_word
    lea param_types(%rip),%rcx; mov new_type(%rip),%rax; mov %rax,(%rcx)
    lea param_auxs(%rip),%rcx; mov new_arrlen(%rip),%rax; mov %rax,(%rcx)
    call lt_id_of_parsed
    lea param_lt_ids(%rip),%rcx; mov %rax,(%rcx)
    lea param_name_ptrs(%rip),%rax; mov (%rax),%rax
    lea param_name_lens(%rip),%rdx; mov (%rdx),%rdx
    push %rbx; call addvar; pop %rbx
    mov lastvar(%rip),%rdi; mov parsed_lt_ptr(%rip),%rsi
    mov parsed_lt_len(%rip),%rdx; call lang_var_lt_set
    inc %rbx; mov $44,%rdi; call acceptc; jmp 1b
101: mov $9,%rdi; call acceptkw; mov %rax,new_mut(%rip)
    call peekident; test %rdx,%rdx; jz die
    lea param_name_ptrs(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea param_name_lens(%rip),%rcx; mov %rdx,(%rcx,%rbx,8)
    push %rbx; push %rax; push %rdx; add %rdx,pos(%rip)
    mov $58,%rdi; call expectc; call parse_type
    cmp $3,%rax; je die_type; cmp $8,%rax; je 31f
    cmp $61,%rax; jb pf_param_chk0; cmp $64,%rax; jbe pf_cl5
pf_param_chk0:
    cmp $6,%rax; jne pf_param_chk
    push %rax; mov $6,%rdi; mov parsed_aux(%rip),%rsi; call lang_cat
    test %rax,%rax; pop %rax; jz pf_cl5; jmp 31f
pf_param_chk:
    cmp $6,%rax; jb 31f; cmp $10,%rax; ja 31f
pf_cl5: # HB3/CL5 named limit at the parameter name (8(%rsp))
    mov 8(%rsp),%rax; mov %rax,pos(%rip); jmp die_cl5
31: cmpq $0,fn_async_pending(%rip); je pf_pw
    cmp $2,%rax; jbe pf_pw; cmp $28,%rax; jne die_type
pf_pw:
    call count_param_word
    mov %rax,new_type(%rip); mov parsed_aux(%rip),%rax; mov %rax,new_arrlen(%rip)
    movq $1,new_size(%rip); cmpq $8,new_type(%rip); je 321f
    cmpq $21,new_type(%rip); je 321f; cmpq $22,new_type(%rip); je 321f
    cmpq $23,new_type(%rip); je 321f; cmpq $24,new_type(%rip); je 321f
    cmpq $25,new_type(%rip); je 321f
    cmpq $6,new_type(%rip); jne 32f
    mov $6,%rax; mov new_arrlen(%rip),%rdi; call type_size
    mov %rax,new_size(%rip); jmp 32f
321: movq $2,new_size(%rip)
32:
    lea param_types(%rip),%rcx; mov 16(%rsp),%rdx; mov new_type(%rip),%rax; mov %rax,(%rcx,%rdx,8)
    lea param_auxs(%rip),%rcx; mov parsed_aux(%rip),%rax; mov %rax,(%rcx,%rdx,8)
    call lt_id_of_parsed
    lea param_lt_ids(%rip),%rcx; mov 16(%rsp),%rdx; mov %rax,(%rcx,%rdx,8)
    pop %rdx; pop %rax; call addvar; pop %rbx
    mov lastvar(%rip),%rdi; mov parsed_lt_ptr(%rip),%rsi
    mov parsed_lt_len(%rip),%rdx; push %rbx; call lang_var_lt_set; pop %rbx
    inc %rbx; mov $44,%rdi; call acceptc; jmp 1b
3:  cmpq $0,fn_async_pending(%rip); je pf_cnt
    cmp $6,%rbx; ja die_type
pf_cnt:
    cmpq $6,param_words(%rip); jbe pf_cnt2
    movq $1,force_frame(%rip)
pf_cnt2:
    # parse return type + spill sret %r10 BEFORE param spill: a scalar
    # param may occupy %r10 (varregs[4]) and would clobber the sret ptr.
    mov %rbx,param_count(%rip)
    pop %rdx; pop %rax; push %rax; push %rdx; push %rbx; jmp 5f
pf_spill:
    # spill params: rcx=param idx, r12=arg word idx (&str takes 2 words:
    # ptr -> base+1 slot, len -> base slot; scalars -> allocated operand)
    cmpq $0,fn_async_pending(%rip); je pf_spill_go
    lea s_a_prolog(%rip),%rsi; call emits
pf_spill_go:
    pop %rbx; xor %rcx,%rcx; xor %r12,%r12
4:  cmp %rbx,%rcx; jae 62f
    lea param_types(%rip),%rax; cmpq $6,(%rax,%rcx,8); je pf_spill_synth
    cmpq $8,(%rax,%rcx,8); je 41f
    cmpq $21,(%rax,%rcx,8); je 41f; cmpq $22,(%rax,%rcx,8); je 41f
    cmpq $23,(%rax,%rcx,8); je 41f; cmpq $24,(%rax,%rcx,8); je 41f
    cmpq $25,(%rax,%rcx,8); je 41f
    push %rcx; push %rbx; push %r12
    cmpq $0,fn_async_pending(%rip); jne pf_spill_async
    cmpq $6,(%rsp); jb pf_spill_direct
    mov 16(%rsp),%rax; call varentry; mov 16(%rax),%rax
    cmp $5000,%rax; jb pf_spill_chkdest
    cmp $5007,%rax; jbe pf_spill_direct
pf_spill_chkdest:
    cmp $6,%rax; jbe pf_spill_direct
    cmp $10000,%rax; jae pf_spill_direct
    # stack word -> slot: via %rax
    lea s_mov(%rip),%rsi; call emits
    mov (%rsp),%rdi; call emit_arg_src
    lea s_cs_comma_rax_nl(%rip),%rsi; call emits
    lea s_movstore2(%rip),%rsi; call emits
    mov 16(%rsp),%rax; call varentry; mov 16(%rax),%rax; call emit_var_operand
    lea s_nl(%rip),%rsi; call emits
    pop %r12; pop %rbx; pop %rcx; inc %rcx; inc %r12; jmp 4b
pf_spill_direct:
pf_spill_async:
    mov 16(%rsp),%rax; call varentry; mov 16(%rax),%rax
    cmp $5000,%rax; jb 401f; cmp $5007,%rax; ja 401f
    cmpq $0,fn_async_pending(%rip); jne 403f
    lea s_movq(%rip),%rsi; jmp 402f
403: lea s_a_movsd_sp(%rip),%rsi; jmp 402f
401: lea s_mov(%rip),%rsi
402: call emits
    cmpq $0,fn_async_pending(%rip); jne 404f
    mov (%rsp),%rdi; call emit_arg_src
    jmp 405f
404: mov 16(%rsp),%rax; imul $8,%rax; add $64,%rax; call emitnum
    lea s_a_off_rdi_comma(%rip),%rsi; call emits
    mov 16(%rsp),%rax; call varentry; mov 16(%rax),%rax; call emit_var_operand
    lea s_nl(%rip),%rsi; call emits
    pop %r12; pop %rbx; pop %rcx; inc %rcx; inc %r12; jmp 4b
405: lea s_comma(%rip),%rsi; call emits
    mov 16(%rsp),%rax; call varentry; mov 16(%rax),%rax; call emit_var_operand
    lea s_nl(%rip),%rsi; call emits
    pop %r12; pop %rbx; pop %rcx; inc %rcx; inc %r12; jmp 4b
pf_spill_synth: # rcx param, r12 word, rbx count: ptr arg -> copy words
    push %rcx; push %rbx; push %r12
    lea s_mov(%rip),%rsi; call emits
    mov (%rsp),%rdi; call emit_arg_src
    lea s46s_comma_rax(%rip),%rsi; call emits
    mov 16(%rsp),%rcx; lea param_auxs(%rip),%rax; mov (%rax,%rcx,8),%rdi
    mov $6,%rax; call type_size; push %rax # size
    xor %rbx,%rbx # j
pf_ss_loop:
    cmp (%rsp),%rbx; jae pf_ss_done
    lea s_mov(%rip),%rsi; call emits
    mov %rbx,%rax; imul $8,%rax; call emitnum
    lea s46s_off_rax_rcx(%rip),%rsi; call emits
    lea s_mov(%rip),%rsi; call emits
    lea s46s_rcx_comma(%rip),%rsi; call emits
    mov 24(%rsp),%rax; call varentry; mov 16(%rax),%rax
    add (%rsp),%rax; dec %rax; sub %rbx,%rax
    push %rbx; call emit_var_operand; pop %rbx
    lea s_nl(%rip),%rsi; call emits
    inc %rbx; jmp pf_ss_loop
pf_ss_done:
    pop %rax; pop %r12; pop %rbx; pop %rcx
    inc %rcx; inc %r12; jmp 4b
41: push %rcx; push %rbx; push %r12
    cmpq $6,(%rsp); jae pf_fat_stack1
    lea s_mov(%rip),%rsi; call emits
    mov (%rsp),%rdi; call emit_arg_src
    lea s_comma(%rip),%rsi; call emits
    mov 16(%rsp),%rax; call varentry; mov 16(%rax),%rax; inc %rax
    call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
    jmp pf_fat_second
pf_fat_stack1:
    lea s_mov(%rip),%rsi; call emits
    mov (%rsp),%rdi; call emit_arg_src
    lea s_cs_comma_rax_nl(%rip),%rsi; call emits
    lea s_movstore2(%rip),%rsi; call emits
    mov 16(%rsp),%rax; call varentry; mov 16(%rax),%rax; inc %rax
    call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
pf_fat_second:
    mov (%rsp),%rax; inc %rax; cmp $6,%rax; jae pf_fat_stack2
    lea s_mov(%rip),%rsi; call emits
    mov (%rsp),%rdi; inc %rdi; call emit_arg_src
    lea s_comma(%rip),%rsi; call emits
    mov 16(%rsp),%rax; call varentry; mov 16(%rax),%rax
    call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
    jmp pf_fat_done
pf_fat_stack2:
    lea s_mov(%rip),%rsi; call emits
    mov (%rsp),%rdi; inc %rdi; call emit_arg_src
    lea s_cs_comma_rax_nl(%rip),%rsi; call emits
    lea s_movstore2(%rip),%rsi; call emits
    mov 16(%rsp),%rax; call varentry; mov 16(%rax),%rax
    call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
pf_fat_done:
    pop %r12; pop %rbx; pop %rcx; inc %rcx; add $2,%r12; jmp 4b
5:  movq $1,fn_ret_type(%rip); movq $0,fn_ret_aux(%rip)
    movq $0,parsed_lt_len(%rip)
    call peekc; cmp $45,%rax; jne pf_where; incq pos(%rip); mov $62,%rdi; call expectc
    call parse_type
    cmp $3,%rax; je die_type
    mov %rax,fn_ret_type(%rip); mov parsed_aux(%rip),%rax; mov %rax,fn_ret_aux(%rip)
pf_where:
    mov $-1,%rdi; call lang_parse_where
    call resolve_ret_ref
6:  cmpq $0,fn_async_pending(%rip); je pf_ret
    cmpq $2,fn_ret_type(%rip); jbe pf_ret; cmpq $28,fn_ret_type(%rip); jne die_type
pf_ret:
    # main: -> i64 | Option<i64> | Result<i64,E>, no params
    cmpq $0,tr_ctx_kind(%rip); jne pf_ret2
    mov cur_fn_name_ptr(%rip),%rax; mov cur_fn_name_len(%rip),%rdx
    call kwid; cmp $10,%rax; jne pf_ret2
    cmpq $0,param_count(%rip); jne die_type
    cmpq $0,fn_async_pending(%rip); jne die_type
    cmpq $1,fn_ret_type(%rip); je pf_ret2
    cmpq $9,fn_ret_type(%rip); je pf_main_opt
    cmpq $10,fn_ret_type(%rip); jne die_type
    mov fn_ret_aux(%rip),%rdi; mov $1,%rsi; call pool_arg
    mov %rdx,%rdi; call type_size
    cmp $1,%rax; jne die_type
pf_main_opt:
    mov fn_ret_aux(%rip),%rdi; xor %rsi,%rsi; call pool_arg
    cmp $1,%rax; jne die_type
pf_ret2:
    mov ret_ref_param(%rip),%rax; mov %rax,cur_ret_ref(%rip)
    mov param_count(%rip),%rax; mov %rax,cur_param_count(%rip)
    movq $0,defer_count(%rip); movq $0,defer_base(%rip)
    cmpq $6,fn_ret_type(%rip); je 63f
    cmpq $7,fn_ret_type(%rip); je 61f; cmpq $9,fn_ret_type(%rip); je 61f
    cmpq $10,fn_ret_type(%rip); jne pf_spill
61: mov fn_ret_type(%rip),%rax; mov fn_ret_aux(%rip),%rdi; call type_size
    cmp $2,%rax; jbe pf_spill; dec %rax; jmp 64f
63: cmpq $0,tr_ctx_kind(%rip); jne 631f
    mov cur_fn_name_ptr(%rip),%rax; mov cur_fn_name_len(%rip),%rdx
    call kwid; cmp $10,%rax; je die_type
631: mov $6,%rax; mov fn_ret_aux(%rip),%rdx; call ffi_is_unit
    test %rax,%rax; jnz pf_spill
    mov $6,%rax; mov fn_ret_aux(%rip),%rdi; call type_size
    test %rax,%rax; jnz 64f; mov $1,%rax
64: mov %rax,fn_sret_size(%rip); mov %rax,cur_sret_size(%rip)
    mov $1,%rdi; call alloc_temp; mov %rax,cur_sret_slot(%rip)
    lea s_mov_r10_slot(%rip),%rsi; call emits
    mov cur_sret_slot(%rip),%rax; call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
    jmp pf_spill
62: call scan_inline_body
    mov inline_body_ptr(%rip),%rax; mov %rax,lv_body_start(%rip)
    add inline_body_len(%rip),%rax
    mov %rax,fn_body_end(%rip)
    cmpq $0,pf_decl_mode(%rip); je 621f; movq $1,fn_is_decl(%rip)
621: pop %rdx; pop %rax; push %rax; push %rdx; call register_fn
    pop %rdx; pop %rax; call find_fn; mov %rax,lang_cur_fn_idx(%rip)
    cmpq $0,pf_decl_mode(%rip); je 622f
    # SY2 decl exit: skip body text, restore async state, no
    # prologue backpatch (nothing was emitted).
    movq $0,fn_is_decl(%rip); movq $0,pf_decl_mode(%rip)
    movq $0,emit_suppress(%rip)
    mov inline_body_ptr(%rip),%rax; add inline_body_len(%rip),%rax
    mov %rax,pos(%rip)
    decq async_depth(%rip)
    mov async_depth(%rip),%rax; imul $24,%rax
    lea async_save_tab(%rip),%rcx; add %rcx,%rax
    mov (%rax),%rcx; mov %rcx,cur_async(%rip)
    mov 8(%rax),%rcx; mov %rcx,async_await_count(%rip)
    mov 16(%rax),%rcx; mov %rcx,async_fn_id(%rip)
    ret
622:
    mov fn_async_pending(%rip),%rax; mov %rax,cur_async(%rip)
    cmpq $0,fn_async_pending(%rip); je pf_reg
    mov cur_fn_name_ptr(%rip),%rax; mov cur_fn_name_len(%rip),%rdx
    call find_fn; lea fn_async_arr(%rip),%rcx; movq $1,(%rcx,%rax,8)
    imul $384,%rax; lea fns(%rip),%rcx; add %rcx,%rax; movq $0,208(%rax)
pf_reg:
    mov fn_unsafe(%rip),%rax; mov %rax,unsafe_depth(%rip)
    cmpq $0,cur_async(%rip); je pf_body
    lea s_a_jmp(%rip),%rsi; call emits
    lea s_a_disp(%rip),%rsi; xor %rdi,%rdi; call emit_a_label
    lea s_nl(%rip),%rsi; call emits
    lea s_a_init(%rip),%rsi; xor %rdi,%rdi; call emit_a_label
    lea s_a_colon_nl(%rip),%rsi; call emits
pf_body:
    call parse_block
    cmpq $0,lang_cur_origin(%rip); jl pf_origin_done
    cmpq $0,lang_cur_fn_idx(%rip); jl pf_origin_done
    mov lang_cur_fn_idx(%rip),%rax; imul $384,%rax
    lea fns(%rip),%rcx; add %rcx,%rax
    mov lang_cur_origin(%rip),%rcx; mov %rcx,328(%rax)
pf_origin_done:
    cmpq $0,cur_async(%rip); je pf_after_body
    push async_await_count(%rip)
    movq $0,cur_async(%rip); movq $0,fn_async_pending(%rip)
    movq $0,unsafe_depth(%rip)
    call truncate_ret_jmp; test %rax,%rax; jnz pf_a_ret
    lea s_xor_eax(%rip),%rsi; call emits
    lea s_a_mov1_rdx(%rip),%rsi; call emits
pf_a_ret:
    mov curfnid(%rip),%rax; lea s_Lret(%rip),%rsi; call emitlabel; lea s_colon(%rip),%rsi; call emits
    call can_patch; test %rax,%rax; jz pf_a_restore_all
    call emit_restore; jmp pf_a_leave
pf_a_restore_all:
    lea s_restore_all(%rip),%rsi; call emits
    jmp pf_a_dispatch
pf_a_leave:
    lea s_leave_ret(%rip),%rsi; call emits
pf_a_dispatch:
    pop %rbx
    lea s_a_disp(%rip),%rsi; xor %rdi,%rdi; call emit_a_label
    lea s_a_disp_body(%rip),%rsi; call emits
    lea s_a_init(%rip),%rsi; xor %rdi,%rdi; call emit_a_label
    lea s_a_disp2(%rip),%rsi; call emits
    lea s_a_restore(%rip),%rsi; xor %rdi,%rdi; call emit_a_label
    lea s_a_disp3(%rip),%rsi; call emits
    lea s_a_rested(%rip),%rsi; xor %rdi,%rdi; call emit_a_label
    lea s_a_disp4(%rip),%rsi; call emits
    lea s_a_restore(%rip),%rsi; xor %rdi,%rdi; call emit_a_label
    lea s_nl(%rip),%rsi; call emits
    lea s_a_rested(%rip),%rsi; xor %rdi,%rdi; call emit_a_label
    lea s_a_disp5(%rip),%rsi; call emits
    call emit_a_restore_regs2
    lea s_a_disp6(%rip),%rsi; call emits
    xor %r12,%r12
pf_a_cmp:
    cmp %rbx,%r12; jae pf_a_cmp_done
    inc %r12
    lea s_a_cmp(%rip),%rsi; call emits
    mov %r12,%rax; call emitnum
    lea s_a_cmp2(%rip),%rsi; call emits
    lea s_a_resume(%rip),%rsi; mov %r12,%rdi; call emit_a_label
    lea s_nl(%rip),%rsi; call emits
    jmp pf_a_cmp
pf_a_cmp_done:
    lea s_a_trap(%rip),%rsi; call emits
    jmp pf_restore_async
pf_after_body:
    movq $0,cur_async(%rip); movq $0,fn_async_pending(%rip)
    movq $0,unsafe_depth(%rip)
    call truncate_ret_jmp; test %rax,%rax; jnz 61f
    cmpq $0,cur_sret_size(%rip); je 605f; call emit_sret_zero
    cmpq $9,fn_ret_type(%rip); je 606f
    cmpq $10,fn_ret_type(%rip); je 606f
    cmpq $7,fn_ret_type(%rip); jne 61f
    lea s_xor_edx(%rip),%rsi; call emits; jmp 61f
605: lea s_xor_eax(%rip),%rsi; call emits
    cmpq $9,fn_ret_type(%rip); je 606f
    cmpq $10,fn_ret_type(%rip); je 606f
    cmpq $7,fn_ret_type(%rip); jne 61f
    lea s_xor_edx(%rip),%rsi; call emits; jmp 61f
606: lea s_a_mov1_rdx(%rip),%rsi; call emits
61: mov curfnid(%rip),%rax; lea s_Lret(%rip),%rsi; call emitlabel; lea s_colon(%rip),%rsi; call emits
    # main Option/Result exit conversion
    cmpq $0,tr_ctx_kind(%rip); jne pf_noconv
    mov cur_fn_name_ptr(%rip),%rax; mov cur_fn_name_len(%rip),%rdx
    call kwid; cmp $10,%rax; jne pf_noconv
    cmpq $9,fn_ret_type(%rip); je pf_conv
    cmpq $10,fn_ret_type(%rip); jne pf_noconv
    mov fn_ret_aux(%rip),%rdi; mov $1,%rsi; call pool_arg
    cmp $1,%rax; je pf_noconv
pf_conv:
    lea s_mainconv(%rip),%rsi; call emits
pf_noconv:
    call can_patch; test %rax,%rax; jz 7f
    call frame_needed; test %rax,%rax; jnz 6f
    call emit_frameless_epilog; jmp pf_restore_async
6:  call emit_restore; jmp 8f
7:  lea s_restore_all(%rip),%rsi; call emits
8:  lea s_leave_ret(%rip),%rsi; call emits
pf_restore_async:
    decq async_depth(%rip)
    mov async_depth(%rip),%rax; imul $24,%rax
    lea async_save_tab(%rip),%rcx; add %rcx,%rax
    mov (%rax),%rcx; mov %rcx,cur_async(%rip)
    mov 8(%rax),%rcx; mov %rcx,async_await_count(%rip)
    mov 16(%rax),%rcx; mov %rcx,async_fn_id(%rip)
    jmp backpatch_prolog


parse_generic_fn: # name ptr/len on stack, '<' next; template, inlined per call
    movq $0,param_words(%rip)
    movq $-1,ret_ref_param(%rip)
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx
    mov 16(%rbp),%rax; mov 8(%rbp),%rdx; call kwid; cmp $10,%rax; je die
    xor %rdi,%rdi; call parse_gen_params
    mov gp_tmp_n(%rip),%rax; mov %rax,gen_nparams(%rip)
    mov gp_tmp_cmask(%rip),%rax; mov %rax,gen_cmask(%rip)
    xor %rcx,%rcx
pgf_names: cmp $2,%rcx; jae pgf_names_done
    lea gp_tmp_ptrs(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea gen_name_ptrs(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    lea gp_tmp_lens(%rip),%rax; mov (%rax,%rcx,8),%rax
    lea gen_name_lens(%rip),%rdx; mov %rax,(%rdx,%rcx,8)
    inc %rcx; jmp pgf_names
pgf_names_done:
    mov $40,%rdi; call expectc; xor %rbx,%rbx
2:  mov $41,%rdi; call acceptc; test %rax,%rax; jnz 3f
    cmp $12,%rbx; jae die_params
    mov $9,%rdi; call acceptkw
    call peekident; test %rdx,%rdx; jz die
    lea param_name_ptrs(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea param_name_lens(%rip),%rcx; mov %rdx,(%rcx,%rbx,8)
    add %rdx,pos(%rip)
    mov $58,%rdi; call expectc; push %rbx; call parse_type; pop %rbx
    cmp $3,%rax; je die_type; cmp $8,%rax; je 21f
    cmp $16,%rax; je 21f; cmp $17,%rax; je 21f
    cmp $61,%rax; jb pgf_param_chk0; cmp $64,%rax; jbe pgf_cl5
pgf_param_chk0:
    cmp $6,%rax; jne pgf_param_chk
    push %rax; push %rbx; mov $6,%rdi; mov parsed_aux(%rip),%rsi
    call lang_cat; pop %rbx; test %rax,%rax; pop %rax; jz pgf_cl5; jmp 21f
pgf_param_chk:
    cmp $6,%rax; jb 21f; cmp $10,%rax; ja 21f
pgf_cl5: # HB3/CL5 named limit at the parameter name
    lea param_name_ptrs(%rip),%rcx; mov (%rcx,%rbx,8),%rax
    mov %rax,pos(%rip); jmp die_cl5
21: call count_param_word
    lea param_types(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    lea param_auxs(%rip),%rcx; mov parsed_aux(%rip),%rax; mov %rax,(%rcx,%rbx,8)
    push %rbx; call lt_id_of_parsed; pop %rbx
    lea param_lt_ids(%rip),%rcx; mov %rax,(%rcx,%rbx,8)
    inc %rbx; mov $44,%rdi; call acceptc; jmp 2b
3:  mov %rbx,param_count(%rip)
    movq $1,fn_ret_type(%rip); movq $0,fn_ret_aux(%rip)
    movq $0,parsed_lt_len(%rip)
    call peekc; cmp $45,%rax; jne pgf_where; incq pos(%rip); mov $62,%rdi; call expectc
    call parse_type
    cmp $3,%rax; je die_type; cmp $4,%rax; je die_type; cmp $5,%rax; je die_type
    cmp $11,%rax; je die_type; cmp $12,%rax; je die_type
    cmp $21,%rax; je die_type; cmp $22,%rax; je die_type
    cmp $26,%rax; je die_type; cmp $27,%rax; je die_type
    cmp $29,%rax; je die_type; cmp $30,%rax; je die_type
    cmp $31,%rax; je die_type; cmp $32,%rax; je die_type
    cmp $34,%rax; je die_type; cmp $35,%rax; je die_type
    mov %rax,fn_ret_type(%rip); mov parsed_aux(%rip),%rax; mov %rax,fn_ret_aux(%rip)
    # tagged size>2 template return (CL3): instance parse_fn
    # computes the sret size from the concrete return type.
pgf_where:
    xor %rdi,%rdi; call lang_parse_where
    call resolve_ret_ref
6:  call scan_inline_body
    mov inline_body_ptr(%rip),%rax; add inline_body_len(%rip),%rax; mov %rax,pos(%rip)
    movq $0,fn_sret_size(%rip)
    movq $0,fn_is_decl(%rip)
    mov 16(%rbp),%rax; mov 8(%rbp),%rdx; call register_fn
    mov 16(%rbp),%rax; mov 8(%rbp),%rdx; call find_fn
    mov %rax,-8(%rbp)
    lea gp_tmp_bounds(%rip),%rax; mov %rax,bound_src_bounds(%rip)
    lea gp_tmp_assoc_np(%rip),%rax; mov %rax,bound_src_anp(%rip)
    lea gp_tmp_assoc_nl(%rip),%rax; mov %rax,bound_src_anl(%rip)
    lea gp_tmp_assoc_ek(%rip),%rax; mov %rax,bound_src_aek(%rip)
    lea gp_tmp_assoc_ea(%rip),%rax; mov %rax,bound_src_aea(%rip)
    mov -8(%rbp),%rdi; xor %rsi,%rsi; mov gen_nparams(%rip),%rdx
    call copy_bounds_to_fn
    mov -8(%rbp),%rax; imul $384,%rax; lea fns(%rip),%rcx; add %rcx,%rax
    mov gen_cmask(%rip),%rdx; mov %rdx,376(%rax)
    lea fn_srcbase(%rip),%rax; mov -8(%rbp),%rcx
    mov srcbase(%rip),%rdx; mov %rdx,(%rax,%rcx,8)
    lea fn_endp(%rip),%rax; mov endp(%rip),%rdx; mov %rdx,(%rax,%rcx,8)
    lea fn_origin(%rip),%rax; mov arena_origin(%rip),%rdx
    mov %rdx,(%rax,%rcx,8)
    lea fn_ctx_kind(%rip),%rax; movq $0,(%rax,%rcx,8)
    lea fn_ctx_trait(%rip),%rax; movq $-1,(%rax,%rcx,8)
    movq $0,gp_n(%rip); movq $0,gen_nparams(%rip); movq $0,hint_kind(%rip)
    decq async_depth(%rip)
    mov async_depth(%rip),%rax; imul $24,%rax
    lea async_save_tab(%rip),%rcx; add %rcx,%rax
    mov (%rax),%rcx; mov %rcx,cur_async(%rip)
    mov 8(%rax),%rcx; mov %rcx,async_await_count(%rip)
    mov 16(%rax),%rcx; mov %rcx,async_fn_id(%rip)
    pop %rbx; leave; add $16,%rsp; ret

parse_block:
    incq parse_depth(%rip); cmpq $256,parse_depth(%rip); ja die_depth
    mov $123,%rdi; call expectc
    incq block_depth(%rip)
    push chk_idx(%rip); push chk_limit(%rip); push chk_gen(%rip)
    push assign_gen(%rip); incq assign_gen(%rip)
    push defer_count(%rip)
    push varcount(%rip)
    sub $6144,%rsp
    lea rng_lo(%rip),%rsi; mov %rsp,%rdi; mov $768,%rcx; cld; rep movsq
1:  mov $125,%rdi; call acceptc; test %rax,%rax; jnz 9f
    call peekc; test %rax,%rax; jz die; call parse_stmt; jmp 1b
9:  mov 6152(%rsp),%rdi; call emit_defers
    push %rbx; push %r12
    mov 6168(%rsp),%rbx
pb_poison: cmp defer_count(%rip),%rbx; jae pb_poison_done
    lea defer_kinds(%rip),%rcx; cmpq $0,(%rcx,%rbx,8); je pb_poison_next
    lea defer_vars(%rip),%rcx; mov (%rcx,%rbx,8),%rcx
    lea moved_flags(%rip),%rax; movq $1,(%rax,%rcx,8)
pb_poison_next: inc %rbx; jmp pb_poison
pb_poison_done:
    # holders declared in this block release borrow counts
    mov 6160(%rsp),%rbx
pb_rel: cmp varcount(%rip),%rbx; jae pb_rel_done
    mov %rbx,%rax; call varentry
    mov 40(%rax),%rsi; mov 24(%rax),%rdi; push %rdi; push %rsi
    cmp $23,%rdi; je pb_rel_pop
    mov %rdi,%rax; call is_ref_type; pop %rsi; pop %rdi
    test %rax,%rax; jnz pb_rel_go
    jmp pb_rel_slice
pb_rel_pop: pop %rsi; pop %rdi; jmp pb_rel_go
pb_rel_slice:
    call lang_holder; test %rax,%rax; jz pb_rel_next
pb_rel_go:
    mov %rbx,%rax; call release_holder
pb_rel_next: inc %rbx; jmp pb_rel
pb_rel_done: pop %r12; pop %rbx
    mov 6152(%rsp),%rax; mov %rax,defer_count(%rip)
    mov %rsp,%rsi; lea rng_lo(%rip),%rdi; mov $768,%rcx; cld; rep movsq
    add $6144,%rsp
    pop %rax
    pop %rax
    pop %rdx; mov %rdx,assign_gen(%rip)
    decq block_depth(%rip)
    xor %rcx,%rcx
92: cmp $256,%rcx; jae 93f
    lea rng_stamp(%rip),%rax; cmp %rdx,(%rax,%rcx,8); jbe 94f
    lea rng_flags(%rip),%rax; movq $0,(%rax,%rcx,8)
94: inc %rcx; jmp 92b
93: pop %rax; cmp chk_gen(%rip),%rax; je 91f
    movq $0,chk_idx(%rip); add $16,%rsp; decq parse_depth(%rip); ret
91: pop %rax; mov %rax,chk_limit(%rip); pop %rax; mov %rax,chk_idx(%rip); decq parse_depth(%rip); ret

dead_let_scan: # rax name ptr rdx len -> rax 1 if name never occurs pos..fn_body_end
    push %rbx; push %r12; push %r13; push %r14
    mov %rax,%r12; mov %rdx,%r13; mov pos(%rip),%rbx
    mov fn_body_end(%rip),%r14; test %r14,%r14; jnz 1f; mov endp(%rip),%r14
1:  cmp %r14,%rbx; jae 8f
    movzbq (%rbx),%rcx; call idir_isident; test %rax,%rax; jz 7f
    mov %rbx,%rcx
2:  cmp %r14,%rcx; jae 3f
    push %rcx; movzbq (%rcx),%rcx; call idir_isident; pop %rcx
    test %rax,%rax; jz 3f; inc %rcx; jmp 2b
3:  mov %rcx,%rax; sub %rbx,%rax; cmp %r13,%rax; jne 6f
    xor %rdx,%rdx
4:  cmp %r13,%rdx; jae 9f
    mov (%r12,%rdx),%al; cmp %al,(%rbx,%rdx); jne 6f
    inc %rdx; jmp 4b
6:  mov %rcx,%rbx; jmp 1b
7:  inc %rbx; jmp 1b
8:  mov $1,%rax; jmp 10f
9:  xor %eax,%eax
10: pop %r14; pop %r13; pop %r12; pop %rbx; ret
parse_stmt:
    movq $0,hint_kind(%rip)
    call peekident; test %rdx,%rdx; jz 991f
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    cmp $3,%rax; je 992f
    cmp $33,%rax; je 992f
    cmp $71,%rax; je 992f
    cmp $72,%rax; je 992f
991: movq $0,expr_unused(%rip)
992:
    mov $33,%rdi; call acceptkw; test %rax,%rax; jnz do_unsafe_block
    mov $2,%rdi; call acceptkw; test %rax,%rax; jnz do_let
    mov $3,%rdi; call acceptkw; test %rax,%rax; jnz do_return
    mov $4,%rdi; call acceptkw; test %rax,%rax; jnz do_if
    mov $6,%rdi; call acceptkw; test %rax,%rax; jnz do_while
    mov $15,%rdi; call acceptkw; test %rax,%rax; jnz do_match
    mov $34,%rdi; call acceptkw; test %rax,%rax; jnz do_defer
    mov $71,%rdi; call acceptkw; test %rax,%rax; jnz do_break
    mov $72,%rdi; call acceptkw; test %rax,%rax; jnz do_continue
    # *r = expr ;
    mov $42,%rdi; call acceptc; test %rax,%rax; jnz do_deref_assign
    mov pos(%rip),%rax; push %rax
    call peekident; test %rdx,%rdx; jz expr_stmt_pop
    push %rax; push %rdx; add %rdx,pos(%rip); call peekc
    cmp $91,%rax; je do_index_assign
    cmp $46,%rax; je do_field_assign
    cmp $61,%rax; jne expr_stmt_restore
    mov pos(%rip),%rax; cmpb $61,1(%rax); je expr_stmt_restore
    # ident = expr : check mut/type/borrow before expr
    mov 8(%rsp),%rax; mov (%rsp),%rdx; call findvaridx; cmp $0,%rax; jl die_unknown
    mov %rax,cur_assign_idx(%rip); call mark_dirty_idx
    mov cur_assign_idx(%rip),%rax; call rng_mark
    call varentry; push %rax
    cmpq $5,24(%rax); je do_bare_out_assign
    cmpq $27,24(%rax); je do_bare_out_assign
    cmpq $30,24(%rax); je do_bare_out_assign
    cmpq $0,32(%rax); je die_mut
    cmpq $3,24(%rax); je die_type
    mov cur_assign_idx(%rip),%rax; call nll_release
    mov (%rsp),%rax
    cmpq $0,48(%rax); jne die_borrow; cmpq $0,56(%rax); jne die_borrow
    incq pos(%rip); movq $0,borrow_mode(%rip)
    # induction/accumulator fast path: x = x + term (+/- term)*  (i64 only)
    mov (%rsp),%rax; cmpq $1,24(%rax); jne 60f
    push pos(%rip)
    call peekident; test %rdx,%rdx; jz 61f
    cmp 16(%rsp),%rdx; jne 61f
    xor %rcx,%rcx; mov 24(%rsp),%rsi
62: cmp %rdx,%rcx; jae 63f; mov (%rax,%rcx),%dil; cmp %dil,(%rsi,%rcx); jne 61f
    inc %rcx; jmp 62b
63: add %rdx,pos(%rip); call peekc
    cmp $43,%rax; je 64f; cmp $45,%rax; jne 61f
64: add $8,%rsp
    mov cur_assign_idx(%rip),%rax; call check_not_moved # x = x +/- .. reads x
    movq $1,acc_first(%rip)
65: call peekc; push %rax; incq pos(%rip)
    cmp $45,%rax; jne 651f
    mov cur_assign_idx(%rip),%rcx; lea nonneg(%rip),%rsi; movq $0,(%rsi,%rcx,8)
651:
    push outpos(%rip); push flushctr(%rip)
    call parse_mul; call check_i64_expr
    mov expr_lo(%rip),%rax; mov %rax,acc_term_lo(%rip)
    mov expr_hi(%rip),%rax; mov %rax,acc_term_hi(%rip)
    mov expr_flags(%rip),%rax; mov %rax,acc_term_flags(%rip)
    mov cur_assign_idx(%rip),%rcx
    lea rng_lo(%rip),%rax; mov (%rax,%rcx,8),%rsi
    lea rng_hi(%rip),%rax; mov (%rax,%rcx,8),%rdx
    lea rng_flags(%rip),%rax; mov (%rax,%rcx,8),%rcx
    mov 16(%rsp),%rdi; call rng_combine; mov %rax,acc_proven_flag(%rip)
    cmpq $0,acc_proven_flag(%rip); jne 652f
    mov 16(%rsp),%rdi; call acc_proven; mov %rax,acc_proven_flag(%rip)
652: movq $0,acc_first(%rip)
    mov cur_assign_idx(%rip),%rax; call rng_set_var_expr
    pop %rcx; pop %rdx
    cmpq $0,const_valid(%rip); je 66f
    cmp flushctr(%rip),%rcx; jne 66f
    call imm_fits; test %rax,%rax; jz 66f
    mov %rdx,outpos(%rip)
    cmpq $43,(%rsp); je 67f; lea s_subqimm(%rip),%rsi; jmp 68f
67: lea s_addqimm(%rip),%rsi
68: call emits; mov const_val(%rip),%rax; call emit_snum
    lea s_comma(%rip),%rsi; call emits
    mov 8(%rsp),%rax; mov 16(%rax),%rax; call emit_var_operand
    mov acc_proven_flag(%rip),%rax; call emit_jo; jmp 69f
66: cmpq $43,(%rsp); je 661f; lea s_sub_rax_pre(%rip),%rsi; jmp 662f
661: lea s_add_rax_pre(%rip),%rsi
662: call emits; mov 8(%rsp),%rax; mov 16(%rax),%rax; call emit_var_operand
    mov acc_proven_flag(%rip),%rax; call emit_jo
69: pop %rax; call peekc
    cmp $43,%rax; je 65b; cmp $45,%rax; je 65b
    mov (%rsp),%rax; mov 16(%rax),%rax; cmp $6,%rax; ja 691f
    mov %rax,%rcx; mov borrowed_bitmap(%rip),%rdx; bt %rcx,%rdx; jnc 691f
    push %rax; lea s_mov(%rip),%rsi; call emits; pop %rax
    push %rax; call emit_var_operand; lea s_comma_minus(%rip),%rsi; call emits
    pop %rax; add $6,%rax; imul $8,%rax; call emitnum
    lea s_rbp_nl(%rip),%rsi; call emits
691: add $32,%rsp; mov cur_assign_idx(%rip),%rcx
    lea moved_flags(%rip),%rax; movq $0,(%rax,%rcx,8)
    mov cur_assign_idx(%rip),%rax; call chk_kill_idx; mov $59,%rdi; call expectc; ret
61: pop %rax; mov %rax,pos(%rip)
60: mov (%rsp),%rax; mov 24(%rax),%rcx; mov %rcx,hint_kind(%rip)
    mov 40(%rax),%rcx; mov %rcx,hint_aux(%rip)
    mov $59,%rdi; call bare_var_ahead; mov %rax,bare_src(%rip)
    call dj_scan; mov %rax,%rdi; call dj_push
    movq $0,expr_pending(%rip); movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    call clear_expr_targ
    mov $59,%rdi; xor %rsi,%rsi; call check_partial_move
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    mov (%rsp),%rax; cmpq $28,24(%rax); jne 603f
    mov 16(%rax),%rax; cmp $5000,%rax; jb 604f; cmp $5007,%rax; ja 604f
    mov (%rsp),%rax; mov (%rax),%rdi; mov 8(%rax),%rsi; call fassign_safe
    test %rax,%rax; jz 604f
    mov (%rsp),%rax; mov 16(%rax),%rax; sub $4991,%rax; mov %rax,fdest(%rip); jmp 603f
604: call falloc_scratch; cmp $0,%rax; jl 603f
    inc %rax; mov %rax,fdest(%rip)
603: mov cur_assign_idx(%rip),%rdi
    lea var_depth(%rip),%rax; mov (%rax,%rdi,8),%rsi
    mov (%rsp),%rax; mov 24(%rax),%rdx; mov 40(%rax),%rcx
    call lang_dc_begin
    call parse_expr
    call lang_dc_end
    cmpq $0,bare_src(%rip); jl 6031f
    mov (%rsp),%rax; mov 24(%rax),%rdi; mov 40(%rax),%rsi
    lea lang_var_lt_ptr(%rip),%rcx; mov cur_assign_idx(%rip),%rax
    mov (%rcx,%rax,8),%rdx
    lea lang_var_lt_len(%rip),%rcx; mov (%rcx,%rax,8),%rcx
    mov bare_src(%rip),%r8; call lang_check_assign_lt
6031:
    mov cur_assign_idx(%rip),%rcx; lea nonneg(%rip),%rsi; movq $0,(%rsi,%rcx,8)
    cmpq $0,const_valid(%rip); je 601f; cmpq $0,const_val(%rip); jl 601f
    movq $1,(%rsi,%rcx,8)
601: mov cur_assign_idx(%rip),%rax; call rng_set_var_expr
    pop %rax; push %rax; mov 24(%rax),%rdi; mov 40(%rax),%rsi; call check_expr_typed
    call apply_partial_move
    mov (%rsp),%rax; cmpq $23,24(%rax); je assign_dangle
    mov 24(%rax),%rax; call is_ref_type
    test %rax,%rax; jz assign_nodangle
assign_dangle:
    lea var_depth(%rip),%rax; mov cur_assign_idx(%rip),%rcx
    mov (%rax,%rcx,8),%rdi; call check_dangling
assign_nodangle:
    mov bare_src(%rip),%rax; cmp cur_assign_idx(%rip),%rax; je 602f
    mov cur_assign_idx(%rip),%rax; call release_holder
    mov bare_src(%rip),%rdi; call move_or_copy
    mov cur_assign_idx(%rip),%rdi; call emit_drop_var
602: mov cur_assign_idx(%rip),%rcx
    lea moved_flags(%rip),%rax; movq $0,(%rax,%rcx,8)
    lea field_mask(%rip),%rax; movq $0,(%rax,%rcx,8)
    mov (%rsp),%rax; cmpq $23,24(%rax); je assign_target
    mov 24(%rax),%rax; call is_ref_type
    test %rax,%rax; jz assign_notarget
assign_target:
    mov cur_assign_idx(%rip),%rdi; call set_var_targets_expr
    jmp assign_target_done
assign_notarget:
    mov cur_assign_idx(%rip),%rdi; call clear_var_targets
assign_target_done:
    call dj_pop; lea holder_field(%rip),%rcx; mov cur_assign_idx(%rip),%rdx; mov %rax,(%rcx,%rdx,8)
    mov bare_src(%rip),%rax; cmp $0,%rax; jl assign_dj_done
    cmp cur_assign_idx(%rip),%rax; je assign_dj_done
    lea holder_field(%rip),%rcx; mov (%rcx,%rax,8),%rax; mov %rax,(%rcx,%rdx,8)
assign_dj_done:
    movq $0,fskip_store(%rip)
    pop %rax; push %rax
    cmpq $28,24(%rax); jne 605f; cmpq $0,fdest(%rip); je 605f
    cmpq $0,fdest_done(%rip); je 606f
    mov (%rsp),%rax; mov 16(%rax),%rax; cmp $5000,%rax; jb 607f
    cmp $5007,%rax; ja 607f; sub $4991,%rax; cmp fdest(%rip),%rax; jne 607f
    movq $1,fskip_store(%rip); jmp 606f
607: call emit_fdest_to_rax
606: call fdest_reg; mov %rax,%rdi; call ffree_scratch
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
605: pop %rax; cmpq $0,fskip_store(%rip); jne 608f
    mov 24(%rax),%rcx; push %rcx; mov 40(%rax),%rcx; push %rcx
    mov 16(%rax),%rax; pop %rdi; pop %rcx; call emit_store_typed
608:
    mov cur_assign_idx(%rip),%rdi; mov $1,%rsi; call drop_flag_emit
    add $24,%rsp; mov cur_assign_idx(%rip),%rax; call chk_kill_idx
    mov $59,%rdi; call expectc; ret


do_bare_out_assign: # CL27 stack: varentry,len,ptr,pos; out = v write-through
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov 8(%rbp),%rax; mov %rax,-8(%rbp)
    mov 24(%rax),%rax; mov %rax,-16(%rbp)
    mov -8(%rbp),%rax; mov 32(%rax),%rax; mov %rax,-24(%rbp)
    movq $1,loop_dirty(%rip); call rng_kill_all
    mov -8(%rbp),%rax; mov 16(%rax),%rax; call emit_var_load
    lea s_push(%rip),%rsi; call emits
    mov $61,%rdi; call expectc
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    cmpq $30,-16(%rbp); jne 1f; call fdest_begin_scratch
1:  call parse_expr
    cmpq $30,-16(%rbp); jne 2f; call fdest_finish_rax
2:  mov $1,%rax; cmpq $27,-16(%rbp); jne 3f; mov $2,%rax
3:  cmpq $30,-16(%rbp); jne 4f; mov $28,%rax
4:  cmp expr_type(%rip),%rax; je 8f
    mov -16(%rbp),%rax; cmp expr_type(%rip),%rax; jne die_type
    cmpq $0,-24(%rbp); je die_mut
    lea s_pop_rcx(%rip),%rsi; call emits
    mov -8(%rbp),%rax; mov 24(%rax),%rcx; push %rcx
    mov 40(%rax),%rcx; push %rcx; mov 16(%rax),%rax
    pop %rdi; pop %rcx; call emit_store_typed
    jmp 9f
8:  lea s_pop_rcx(%rip),%rsi; call emits
    lea s_mov_rax_rcxmem(%rip),%rsi; call emits
9:  call chk_invalidate
    mov $59,%rdi; call expectc
    leave; add $32,%rsp; ret

do_break: # break/thamo/থামো ; -> defers of exited scopes, jmp .Lend<id>
    cmpq $0,loop_id(%rip); je die_loop
    xor %rdi,%rdi; call cfg_record_exit
    mov loop_defer_base(%rip),%rdi; call emit_defers
    lea s_jmp(%rip),%rsi; call emits
    mov loop_id(%rip),%rax; lea s_Lend(%rip),%rsi; call emitlabel
    lea s_nl(%rip),%rsi; call emits
    mov $59,%rdi; jmp expectc
do_continue: # continue/choluk/চলুক ; -> defers, jmp .Lcont (rotated) / .Lloop
    cmpq $0,loop_id(%rip); je die_loop
    mov $1,%rdi; call cfg_record_exit
    mov loop_defer_base(%rip),%rdi; call emit_defers
    lea s_jmp(%rip),%rsi; call emits
    cmpq $0,loop_rotate(%rip); je 1f
    movq $1,loop_cont_used(%rip)
    mov loop_id(%rip),%rax; lea s_Lcont(%rip),%rsi; call emitlabel; jmp 2f
1:  mov loop_id(%rip),%rax; lea s_Lloop(%rip),%rsi; call emitlabel
2:  lea s_nl(%rip),%rsi; call emits
    mov $59,%rdi; jmp expectc
do_unsafe_block:
    incq unsafe_depth(%rip); call parse_block; decq unsafe_depth(%rip); ret
do_field_assign: # stack: savedpos, ptr, len ; '.' next. Chain a.b.c = expr;
    push %rbp; mov %rsp,%rbp; sub $176,%rsp
    movq $0,-112(%rbp); movq $0,-120(%rbp); movq $-1,-128(%rbp)
    mov 16(%rbp),%rax; mov 8(%rbp),%rdx; call findvaridx; cmp $0,%rax; jl die_unknown
    mov %rax,-80(%rbp); call check_not_moved
    push %rax; call rng_mark; pop %rax; push %rax; call rng_kill_var; pop %rax
    call varentry; mov %rax,-8(%rbp)
    mov 16(%rax),%rcx; mov %rcx,-48(%rbp)
    cmpq $6,24(%rax); je 1f
    cmpq $12,24(%rax); je 2f; cmpq $11,24(%rax); je die_mut
    cmpq $36,24(%rax); je fa_const; cmpq $37,24(%rax); je fa_ptr
    jmp die_type
fa_const:
    cmpq $0,unsafe_depth(%rip); je die_unsafe; jmp die_mut
fa_ptr:
    cmpq $0,unsafe_depth(%rip); je die_unsafe
    mov -8(%rbp),%rax; mov 40(%rax),%rdi; xor %rsi,%rsi; call pool_arg
    cmp $6,%rax; jne die_type; mov %rdx,-128(%rbp)
    movq $1,-40(%rbp); jmp 3f
1:  cmpq $0,32(%rax); je die_mut
    movq $0,-40(%rbp); jmp 3f
2:  movq $1,-40(%rbp)
3:  movq $6,-16(%rbp)
    cmpq $0,-128(%rbp); jl fa_decl_var
    mov -128(%rbp),%rax; mov %rax,-24(%rbp); jmp fa_decl_done
fa_decl_var:
    mov -8(%rbp),%rax; mov 40(%rax),%rax; mov %rax,-24(%rbp)
fa_decl_done:
    movq $0,-32(%rbp)
    mov $6,%rax; mov -24(%rbp),%rdi; call type_size; mov %rax,-56(%rbp)
4:  mov $46,%rdi; call expectc
    cmpq $6,-16(%rbp); jne die_type
    mov $6,%rdi; mov -24(%rbp),%rsi; call lang_cat
    test %rax,%rax; jz fa_ident
    cmp $2,%rax; je die_mut; cmp $3,%rax; je die_mut
    call lang_digit_at; cmp $0,%rax; jl die
    add %rdx,pos(%rip)
    mov -24(%rbp),%rcx; push %rax
    mov %rcx,%rax; call struct_entry
    mov 16(%rax),%rcx; cmp %rcx,(%rsp); jae die_type
    mov -24(%rbp),%rax; call struct_entry
    mov %rax,%rdi; mov (%rsp),%rsi; call member_info
    pop %rax
    cmpq $0,-120(%rbp); jne fa_lane1; mov %rax,-112(%rbp)
fa_lane1: incq -120(%rbp)
    mov member_off(%rip),%rax; add %rax,-32(%rbp)
    mov member_type(%rip),%rax; mov %rax,-16(%rbp)
    mov member_aux(%rip),%rax; mov %rax,-24(%rbp)
    call peekc; cmp $46,%rax; je 4b
    jmp fa_chain2
fa_ident:
    call peekident; test %rdx,%rdx; jz die
    mov %rax,-64(%rbp); mov %rdx,-72(%rbp); add %rdx,pos(%rip)
    mov -24(%rbp),%rax; call struct_entry
    mov -64(%rbp),%rsi; mov -72(%rbp),%rdx; call find_member; cmp $0,%rax; jl die_unknown
    cmpq $0,-120(%rbp); jne fa_chain1; mov %rax,-112(%rbp)
fa_chain1: incq -120(%rbp)
    mov member_off(%rip),%rax; add %rax,-32(%rbp)
    mov member_type(%rip),%rax; mov %rax,-16(%rbp)
    mov member_aux(%rip),%rax; mov %rax,-24(%rbp)
    call peekc; cmp $46,%rax; je 4b
    cmpq $1,-120(%rbp); jbe fa_chain2
    cmpq $0,-128(%rbp); jge fa_chain2
    mov -80(%rbp),%rdi; mov -112(%rbp),%rsi; call check_field_not_moved
fa_chain2:
    cmpq $0,-40(%rbp); jne fa_chain3
    mov -80(%rbp),%rax; call nll_release
    mov -80(%rbp),%rdi; mov -112(%rbp),%rsi; mov $1,%rdx; call dj_conflict
fa_chain3:
    mov $61,%rdi; call expectc
    mov -16(%rbp),%rax; mov %rax,hint_kind(%rip)
    mov -24(%rbp),%rax; mov %rax,hint_aux(%rip)
    # inc/dec peephole: v.f = v.f +/- const -> addq $c,off(%reg); jo
    cmpq $1,-40(%rbp); jne fa_rhs
    cmpq $1,-16(%rbp); jne fa_rhs
    cmpq $1,-48(%rbp); jb fa_rhs; cmpq $6,-48(%rbp); ja fa_rhs
    mov pos(%rip),%rax; mov %rax,-88(%rbp)
    mov $0,%rdi; xor %rsi,%rsi; call rhs_var; test %rax,%rax; jz fa_restore
    mov -48(%rbp),%rcx; imul $100,%rcx; add -32(%rbp),%rcx; add $10000,%rcx
    cmp %rcx,%rax; jne fa_restore
    call peekc; cmp $43,%rax; je fa_op; cmp $45,%rax; jne fa_restore
fa_op: mov %rax,-96(%rbp); incq pos(%rip); call skip; call scan_number
    test %rdx,%rdx; jz fa_restore
    push %rax; call peekc; cmp $59,%rax; pop %rax; jne fa_restore
    cmpq $43,-96(%rbp); je fa_add
    lea s_subqimm(%rip),%rsi; jmp fa_emit
fa_add: lea s_addqimm(%rip),%rsi
fa_emit: push %rax; call emits; pop %rax; call emit_snum
    lea s_comma(%rip),%rsi; call emits
    mov -48(%rbp),%rax; imul $100,%rax; add -32(%rbp),%rax; add $10000,%rax
    call emit_var_operand; xor %eax,%eax; call emit_jo; jmp 7f
fa_restore: mov -88(%rbp),%rax; mov %rax,pos(%rip)
fa_rhs:
    # v.f = simple i64 var/field/const direct store, no push/pop
    cmpq $1,-40(%rbp); jne fa_rhs_gen
    cmpq $1,-16(%rbp); jne fa_rhs_gen
    mov pos(%rip),%rax; mov %rax,-136(%rbp)
    mov $0,%rdi; xor %rsi,%rsi; call rhs_var; test %rax,%rax; jz fa_simple_const
    mov %rax,-144(%rbp); movq $0,-152(%rbp)
    call peekc; cmp $59,%rax; jne fa_simple_restore
    jmp fa_simple_emit
fa_simple_const:
    mov -136(%rbp),%rax; mov %rax,pos(%rip)
    call skip; call peekc; cmp $48,%rax; jb fa_rhs_gen
    cmp $57,%rax; ja fa_rhs_gen
    call scan_number; test %rdx,%rdx; jz fa_simple_restore
    mov %rax,-144(%rbp); movq $1,-152(%rbp)
    mov %rax,%rcx; movslq %ecx,%rcx; cmp %rcx,%rax; jne fa_simple_restore
    call peekc; cmp $59,%rax; jne fa_simple_restore
    jmp fa_simple_emit
fa_simple_restore:
    mov -136(%rbp),%rax; mov %rax,pos(%rip); jmp fa_rhs_gen
fa_simple_emit:
    cmpq $1,-48(%rbp); jb fa_se_preload
    cmpq $6,-48(%rbp); jbe fa_se_src
fa_se_preload:
    lea s_mov_sp(%rip),%rsi; call emits
    mov -48(%rbp),%rax; call emit_var_operand
    lea s_comma_rcx_nl(%rip),%rsi; call emits
fa_se_src:
    cmpq $1,-152(%rbp); je fa_se_const
    cmpq $1,-144(%rbp); jb fa_se_mem
    cmpq $6,-144(%rbp); ja fa_se_mem
    lea s_mov_sp(%rip),%rsi; call emits
    mov -144(%rbp),%rax; call emit_var_operand
    jmp fa_se_dest
fa_se_mem:
    lea s_mov_sp(%rip),%rsi; call emits
    mov -144(%rbp),%rax; call emit_var_operand
    lea s_comma_rax_nl(%rip),%rsi; call emits
    lea s_mov_rax_off_rcx(%rip),%rsi; call emits
    jmp fa_se_off
fa_se_const:
    lea s_movqimm(%rip),%rsi; call emits
    mov -144(%rbp),%rax; call emit_snum
fa_se_dest:
    lea s_comma(%rip),%rsi; call emits
fa_se_off:
    mov -32(%rbp),%rax; imul $8,%rax; call emitnum
    lea s_lparen_c(%rip),%rsi; call emits
    cmpq $1,-48(%rbp); jb fa_se_base_slot
    cmpq $6,-48(%rbp); ja fa_se_base_slot
    mov -48(%rbp),%rax; call emit_var_operand
    lea s_rp_c(%rip),%rsi; call emits
    lea s_nl(%rip),%rsi; call emits; jmp 7f
fa_se_base_slot:
    lea s_rcx_only(%rip),%rsi; call emits
    lea s_rp_c(%rip),%rsi; call emits
    lea s_nl(%rip),%rsi; call emits; jmp 7f
fa_rhs_gen:
    mov $59,%rdi; xor %rsi,%rsi; call check_partial_move
    mov $59,%rdi; call bare_var_ahead; mov %rax,-104(%rbp)
5:  cmpq $0,-40(%rbp); je 5f
    mov -8(%rbp),%rax; mov 16(%rax),%rax; call emit_var_load
    lea s_push(%rip),%rsi; call emits
5:  movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    cmpq $28,-16(%rbp); jne 51f; call fdest_begin_scratch
51: mov -80(%rbp),%rdi
    lea var_depth(%rip),%rax; mov (%rax,%rdi,8),%rsi
    mov $6,%rdx; mov -8(%rbp),%rax; mov 40(%rax),%rcx
    call lang_dc_begin
    call parse_expr
    call lang_dc_end
    cmpq $28,-16(%rbp); jne 52f; call fdest_finish_rax
52:
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; call check_expr_typed
    mov -104(%rbp),%rdi; call move_bare
    call apply_partial_move
    mov -16(%rbp),%rax; call is_ref_type; test %rax,%rax; jz fa_nodangle
    lea var_depth(%rip),%rax; mov -80(%rbp),%rcx
    mov (%rax,%rcx,8),%rdi; call check_dangling
fa_nodangle:
    cmpq $1,-120(%rbp); jne fa_norevive
    cmpq $0,-128(%rbp); jge fa_norevive
    mov -80(%rbp),%rdi; mov -112(%rbp),%rsi; call clear_field_moved
fa_norevive:
    cmpq $6,-16(%rbp); jne fa_store
    mov -24(%rbp),%rdi; call droppable_aux; test %rax,%rax; jz fa_store
    cmpq $0,-40(%rbp); jne fa_drop_ptr
    mov -48(%rbp),%rdi; add -56(%rbp),%rdi; dec %rdi; sub -32(%rbp),%rdi
    mov -24(%rbp),%rsi; call emit_drop_at_slot; jmp fa_store
fa_drop_ptr:
    mov -32(%rbp),%rdi; mov -24(%rbp),%rsi; call emit_drop_at_ptr
fa_store:
    cmpq $0,-40(%rbp); jne 6f
    mov -48(%rbp),%rdi; add -56(%rbp),%rdi; dec %rdi; sub -32(%rbp),%rdi
    mov -16(%rbp),%rsi; mov -24(%rbp),%rdx; call emit_store_typed_word0
    jmp 7f
6:  lea s_pop_rcx(%rip),%rsi; call emits
    mov -32(%rbp),%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    call emit_store_typed_ptr
7:  mov $59,%rdi; call expectc
    leave; add $24,%rsp; ret
match_guard_end: # pos at guard expr -> rax ptr at top-level =>
    mov pos(%rip),%rax; xor %rcx,%rcx
1:  cmp endp(%rip),%rax; jae die
    movzbq (%rax),%rdx
    cmp $34,%rdx; je 5f
    cmp $47,%rdx; je 6f
    test %rcx,%rcx; jnz 2f
    cmp $61,%rdx; jne 2f
    lea 1(%rax),%rsi; cmp endp(%rip),%rsi; jae 2f
    cmpb $62,1(%rax); je 9f
2:  cmp $40,%rdx; je 3f; cmp $91,%rdx; je 3f; cmp $123,%rdx; jne 4f
3:  inc %rcx; jmp 8f
4:  cmp $41,%rdx; je 41f; cmp $93,%rdx; je 41f; cmp $125,%rdx; jne 8f
41: dec %rcx; jmp 8f
5:  inc %rax
51: cmp endp(%rip),%rax; jae die
    movzbq (%rax),%rdx; inc %rax
    cmp $92,%rdx; jne 52f; inc %rax; jmp 51b
52: cmp $34,%rdx; jne 51b; jmp 1b
6:  lea 1(%rax),%rsi; cmp endp(%rip),%rsi; jae 8f
    cmpb $47,1(%rax); je 61f; cmpb $42,1(%rax); jne 8f
    add $2,%rax
62: lea 1(%rax),%rsi; cmp endp(%rip),%rsi; jae die
    cmpb $42,(%rax); jne 63f; cmpb $47,1(%rax); jne 63f
    add $2,%rax; jmp 1b
63: inc %rax; jmp 62b
61: cmp endp(%rip),%rax; jae 1b
    cmpb $10,(%rax); je 1b; inc %rax; jmp 61b
8:  inc %rax; jmp 1b
9:  ret
do_match: # scrutinee: var, struct field chain, or expr (call/ctor/?)
    # ending enum/Option/Result
    # or-patterns A | B (shared binding) + guard Pat if cond =>
    # (guarded arm not exhaustive, may repeat a tag). Locals -240
    # armmask, -248 nalt, -256 anywild, -264 boff, -272 bln, -280
    # payload, -288 paux, -296 guard ptr (-1 none), -304 iswild.
    push %rbp; mov %rsp,%rbp; sub $352,%rsp; push %rbx
    mov match_value_mode(%rip),%rax; mov %rax,-312(%rbp)
    movq $0,match_value_mode(%rip); movq $0,-320(%rbp); movq $0,-328(%rbp)
    cmpq $0,-312(%rbp); je m46_mv_done
    mov $1,%rdi; call alloc_temp; mov %rax,-320(%rbp)
m46_mv_done:
    movq $0,-184(%rbp); movq $0,-192(%rbp); movq $1,-200(%rbp)
    movq $-1,-208(%rbp); movq $0,-216(%rbp); movq $0,-224(%rbp)
    movq $-1,-232(%rbp)
    movq $0,hint_kind(%rip)
    # Scrutinee dispatch (CL3): bare var / field chain ending at
    # '{' keeps the var path (move/partial-move checks); anything
    # else (call, ctor, paren, ?, &enum) is an expr scrutinee
    # materialized into a temp slot with the same layout.
    mov pos(%rip),%rax; mov %rax,-152(%rbp)
    call peekident; test %rdx,%rdx; jz m46_expr
    mov %rax,-80(%rbp); mov %rdx,-88(%rbp)
    call findvaridx; cmp $0,%rax; jl m46_expr
    mov %rax,-208(%rbp)
    mov -88(%rbp),%rax; add %rax,pos(%rip)
    call peekc; cmp $123,%rax; je m46_varpath
    cmp $46,%rax; jne m46_expr
    mov pos(%rip),%rax; mov %rax,-160(%rbp)
m46_scan:
    incq pos(%rip)
    call peekident; test %rdx,%rdx; jz m46_expr
    add %rdx,pos(%rip)
    call peekc; cmp $46,%rax; je m46_scan
    cmp $123,%rax; jne m46_expr
    mov -160(%rbp),%rax; mov %rax,pos(%rip)
    jmp m46_varpath
m46_expr:
    mov -152(%rbp),%rax; mov %rax,pos(%rip)
    call parse_expr
    mov expr_type(%rip),%rax; mov %rax,-16(%rbp)
    mov expr_aux(%rip),%rax; mov %rax,-24(%rbp)
    cmpq $31,-16(%rbp); je m46_expr_ref
    cmpq $32,-16(%rbp); je m46_expr_ref
    cmpq $7,-16(%rbp); je m46_expr_val
    cmpq $9,-16(%rbp); je m46_expr_val
    cmpq $10,-16(%rbp); jne die_type
m46_expr_val:
    mov -16(%rbp),%rax; mov -24(%rbp),%rdi; call type_size
    mov %rax,-136(%rbp); mov %rax,-144(%rbp)
    mov %rax,%rdi; call alloc_temp; mov %rax,-120(%rbp)
    mov -16(%rbp),%rcx; mov -24(%rbp),%rdi; call emit_store_typed
    movq $0,-128(%rbp); movq $0,-112(%rbp)
    movq $-1,-208(%rbp); movq $0,-224(%rbp)
    jmp 105f
m46_expr_ref:
    movq $7,-16(%rbp)
    mov $7,%rax; mov -24(%rbp),%rdi; call type_size
    mov %rax,-136(%rbp); mov %rax,-144(%rbp)
    mov $1,%rdi; call alloc_temp; mov %rax,-120(%rbp)
    lea s_movstore2(%rip),%rsi; call emits
    mov -120(%rbp),%rax; call emit_slot_stack
    lea s_nl(%rip),%rsi; call emits
    movq $0,-128(%rbp); movq $1,-112(%rbp)
    movq $-1,-208(%rbp); movq $0,-224(%rbp)
    jmp 105f
m46_varpath:
    mov -208(%rbp),%rax; call check_not_moved
    call varentry; mov %rax,-8(%rbp)
    mov 24(%rax),%rcx; mov %rcx,-16(%rbp); mov 40(%rax),%rcx; mov %rcx,-24(%rbp)
    mov 16(%rax),%rcx; mov %rcx,-120(%rbp)
    movq $0,-128(%rbp); movq $0,-112(%rbp)
    cmpq $11,-16(%rbp); je 101f; cmpq $12,-16(%rbp); je 101f
    cmpq $31,-16(%rbp); je 1011f; cmpq $32,-16(%rbp); jne 102f
1011: movq $1,-112(%rbp); movq $7,-16(%rbp); jmp 102f
101: movq $1,-112(%rbp); movq $6,-16(%rbp)
102: call peekc; cmp $46,%rax; jne 103f
    cmpq $6,-16(%rbp); jne die_type
    incq pos(%rip)
    call peekident; test %rdx,%rdx; jz die
    mov %rax,-80(%rbp); mov %rdx,-88(%rbp); add %rdx,pos(%rip)
    mov -24(%rbp),%rax; call struct_entry
    mov -80(%rbp),%rsi; mov -88(%rbp),%rdx; call find_member; cmp $0,%rax; jl die_unknown
    cmpq $0,-224(%rbp); jne 1021f; mov %rax,-216(%rbp)
1021: incq -224(%rbp)
    mov member_off(%rip),%rax; add %rax,-128(%rbp)
    mov member_type(%rip),%rax; mov %rax,-16(%rbp)
    mov member_aux(%rip),%rax; mov %rax,-24(%rbp)
    jmp 102b
103: cmpq $7,-16(%rbp); je 106f; cmpq $9,-16(%rbp); je 106f; cmpq $10,-16(%rbp); jne die_type
106: cmpq $0,-224(%rbp); je 107f
    # field scrutinee: partial move of top field (enum/Option/Result)
    mov -208(%rbp),%rdi; mov -216(%rbp),%rsi; call check_field_not_moved
    mov -208(%rbp),%rdi; mov -216(%rbp),%rsi; call mark_field_moved
    jmp 1f
107: cmpq $0,-112(%rbp); jne 1f
    mov -208(%rbp),%rdi; call check_whole_not_partial
    mov -16(%rbp),%rcx; mov %rcx,expr_type(%rip)
    movq $-1,expr_target(%rip); movq $0,expr_pending(%rip)
    call clear_expr_targ
    mov -208(%rbp),%rdi; call move_or_copy
1:  mov -16(%rbp),%rax; mov -24(%rbp),%rdi; call type_size; mov %rax,-136(%rbp)
    cmpq $0,-112(%rbp); jne 104f
    mov -8(%rbp),%rax; mov 24(%rax),%rax; mov -8(%rbp),%rcx; mov 40(%rcx),%rdi
    call type_size; mov %rax,-144(%rbp); jmp 105f
104: mov -8(%rbp),%rax; mov 16(%rax),%rax; call emit_var_load
    mov $1,%rdi; call alloc_temp; mov %rax,-120(%rbp)
    lea s_movstore2(%rip),%rsi; call emits
    mov -120(%rbp),%rax; call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
105: cmpq $7,-16(%rbp); jne 11f
    mov -24(%rbp),%rax; call enum_entry; mov 16(%rax),%rax; mov %rax,-32(%rbp); jmp 12f
11: movq $2,-32(%rbp)
12: incq labelctr(%rip); mov labelctr(%rip),%rax; mov %rax,-40(%rbp)
    movq $0,-48(%rbp); movq $0,-56(%rbp)
    call cfg_acquire; mov %rax,-184(%rbp)
    mov varcount(%rip),%rax; mov %rax,-192(%rbp)
    mov -184(%rbp),%rdi; mov -192(%rbp),%rsi; call cfg_snapshot
    mov $123,%rdi; call expectc
2:  mov $125,%rdi; call acceptc; test %rax,%rax; jnz 90f
    movq $0,-240(%rbp); movq $0,-248(%rbp); movq $0,-256(%rbp)
    movq $0,-264(%rbp); movq $0,-272(%rbp); movq $0,-280(%rbp)
    movq $0,-288(%rbp); movq $-1,-296(%rbp)
    incq labelctr(%rip); mov labelctr(%rip),%rax; mov %rax,-96(%rbp)
m46_alt:
    movq $0,-304(%rbp)
    call peekident; test %rdx,%rdx; jz die
    cmp $1,%rdx; jne 3f; cmpb $95,(%rax); jne 3f
    add %rdx,pos(%rip); movq $1,-256(%rbp); movq $1,-304(%rbp); movq $-1,-64(%rbp)
    movq $0,-72(%rbp); movq $0,-104(%rbp); jmp 6f
3:  mov %rax,-80(%rbp); mov %rdx,-88(%rbp); call kwid
    cmpq $9,-16(%rbp); je 31f; cmpq $10,-16(%rbp); je 32f
    mov -80(%rbp),%rcx; mov -88(%rbp),%rdx; lea (%rcx,%rdx),%rax
35: cmpb $32,(%rax); je 36f; cmpb $9,(%rax); je 36f; cmpb $10,(%rax); jne 37f
36: inc %rax; jmp 35b
37: cmpb $58,(%rax); jne 33f
    mov -80(%rbp),%rax; mov -88(%rbp),%rdx; call find_enum
    cmp -24(%rbp),%rax; je 371f
    mov %rax,-152(%rbp); mov -24(%rbp),%rax; call enum_entry
    mov 288(%rax),%rax; cmp -152(%rbp),%rax; jne die_type
371: mov -88(%rbp),%rax; add %rax,pos(%rip)
    call peekc; incq pos(%rip); mov $58,%rdi; call expectc
    call peekident; test %rdx,%rdx; jz die
    mov %rax,-80(%rbp); mov %rdx,-88(%rbp)
33: mov -88(%rbp),%rax; add %rax,pos(%rip)
    mov -24(%rbp),%rax; call enum_entry
    mov -80(%rbp),%rsi; mov -88(%rbp),%rdx; call find_member
    cmp $0,%rax; jl die_unknown; mov %rax,-64(%rbp)
    mov member_type(%rip),%rax; mov %rax,-72(%rbp)
    mov member_aux(%rip),%rax; mov %rax,-104(%rbp); jmp 4f
31: cmp $18,%rax; je 311f; cmp $19,%rax; jne die_type
    movq $1,-64(%rbp); movq $0,-72(%rbp); movq $0,-104(%rbp); jmp 34f
311: movq $0,-64(%rbp)
    mov -24(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-72(%rbp); mov %rdx,-104(%rbp); jmp 34f
32: cmp $21,%rax; je 321f; cmp $22,%rax; jne die_type
    movq $1,-64(%rbp)
    mov -24(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rax,-72(%rbp); mov %rdx,-104(%rbp); jmp 34f
321: movq $0,-64(%rbp)
    mov -24(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-72(%rbp); mov %rdx,-104(%rbp)
34: mov -88(%rbp),%rax; add %rax,pos(%rip)
    cmpq $0,-72(%rbp); jne 4f; movq $1,-72(%rbp); movq $0,-104(%rbp)
4:  mov $1,%rax; mov -64(%rbp),%rcx; shl %cl,%rax
    test -240(%rbp),%rax; jnz die_type; or %rax,-240(%rbp)
6:  movq $0,-80(%rbp); movq $0,-88(%rbp); movq $-1,-168(%rbp)
    mov $40,%rdi; call acceptc; test %rax,%rax; jz 61f
    cmpq $0,-72(%rbp); je die_type
    cmpq $13,-72(%rbp); je die_type
    call peekident; test %rdx,%rdx; jz die
    cmp $1,%rdx; jne 601f; cmpb $95,(%rax); je 60f
601: mov %rax,-80(%rbp); mov %rdx,-88(%rbp)
60: add %rdx,pos(%rip); mov $41,%rdi; call expectc
61: # record/check shared binding, emit tag test to .Lbody
    cmpq $0,-248(%rbp); jne m46_chk
    mov -80(%rbp),%rax; mov %rax,-264(%rbp)
    mov -88(%rbp),%rax; mov %rax,-272(%rbp)
    mov -72(%rbp),%rax; mov %rax,-280(%rbp)
    mov -104(%rbp),%rax; mov %rax,-288(%rbp); jmp m46_rec
m46_chk:
    mov -88(%rbp),%rax; cmp -272(%rbp),%rax; jne die_type
    cmpq $0,-88(%rbp); je m46_rec
    mov -72(%rbp),%rax; cmp -280(%rbp),%rax; jne die_type
    mov -104(%rbp),%rax; cmp -288(%rbp),%rax; jne die_type
    xor %rcx,%rcx
m46_nm: cmp -88(%rbp),%rcx; jae m46_rec
    mov -80(%rbp),%rax; movzbq (%rax,%rcx),%rax
    mov -264(%rbp),%rdx; cmp %al,(%rdx,%rcx); jne die_type
    inc %rcx; jmp m46_nm
m46_rec:
    incq -248(%rbp)
    cmpq $0,-304(%rbp); je m46_tag
    lea s_jmp(%rip),%rsi; call emits; mov -96(%rbp),%rax
    lea s_Lbody(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
    jmp m46_or
m46_tag:
    cmpq $0,-112(%rbp); jne 611f
    lea s_cmpimm(%rip),%rsi; call emits; mov -64(%rbp),%rax; call emitnum
    lea s_comma(%rip),%rsi; call emits
    mov -120(%rbp),%rax; add -144(%rbp),%rax; dec %rax
    sub -128(%rbp),%rax; sub -136(%rbp),%rax; inc %rax
    call emit_slot_stack; lea s_nl(%rip),%rsi; call emits; jmp 612f
611: lea s_mov(%rip),%rsi; call emits
    mov -120(%rbp),%rax; call emit_slot_stack; lea s_comma_rcx(%rip),%rsi; call emits
    lea s_cmpimm_rcx(%rip),%rsi; call emits; mov -64(%rbp),%rax; call emitnum
    lea s_comma(%rip),%rsi; call emits
    mov -128(%rbp),%rax; add -136(%rbp),%rax; dec %rax; imul $8,%rax; call emitnum
    lea s_rcx_end(%rip),%rsi; call emits
612: lea s_je(%rip),%rsi; call emits; mov -96(%rbp),%rax; lea s_Lbody(%rip),%rsi; call emitlabel
    lea s_nl(%rip),%rsi; call emits
m46_or:
    call peekc; cmp $124,%rax; jne m46_guard
    mov pos(%rip),%rax; lea 1(%rax),%rcx; cmp endp(%rip),%rcx; jae m46_guard
    cmpb $124,1(%rax); je m46_guard
    incq pos(%rip); jmp m46_alt
m46_guard:
    mov $4,%rdi; call acceptkw; test %rax,%rax; jz m46_arrow
    mov pos(%rip),%rax; mov %rax,-296(%rbp)
    call match_guard_end; mov %rax,pos(%rip)
m46_arrow:
    mov $61,%rdi; call expectc; mov $62,%rdi; call expectc
    cmpq $0,-296(%rbp); jge m46_body
    mov -240(%rbp),%rax; test -48(%rbp),%rax; jnz die_type
    or %rax,-48(%rbp)
    cmpq $0,-256(%rbp); je m46_body; movq $1,-56(%rbp)
m46_body:
    lea s_jmp(%rip),%rsi; call emits; mov -96(%rbp),%rax
    lea s_Larm(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
    mov -96(%rbp),%rax; lea s_Lbody(%rip),%rsi; call emitlabel
    lea s_colon(%rip),%rsi; call emits
    mov -264(%rbp),%rax; mov %rax,-80(%rbp)
    mov -272(%rbp),%rax; mov %rax,-88(%rbp)
    mov -280(%rbp),%rax; mov %rax,-72(%rbp)
    mov -288(%rbp),%rax; mov %rax,-104(%rbp)
62: mov -184(%rbp),%rdi; mov -192(%rbp),%rsi; call cfg_restore
    movq $-1,-232(%rbp)
    push varcount(%rip); push nextslot(%rip); push regcount(%rip); push xmmcount(%rip)
    cmpq $0,-80(%rbp); je 63f
    mov -72(%rbp),%rax; mov %rax,new_type(%rip); movq $0,new_mut(%rip)
    mov -104(%rbp),%rax; mov %rax,new_arrlen(%rip)
    mov -72(%rbp),%rax; mov -104(%rbp),%rdi; call type_size; mov %rax,new_size(%rip)
    mov %rax,-152(%rbp)
    mov -80(%rbp),%rax; mov -88(%rbp),%rdx; call addvar; mov %rax,-160(%rbp)
    mov lastvar(%rip),%rax; mov %rax,-232(%rbp)
    mov %rax,%rcx; lea var_depth(%rip),%rax
    mov block_depth(%rip),%rdx; inc %rdx; mov %rdx,(%rax,%rcx,8)
    cmpq $0,-112(%rbp); jne 621f
    xor %rbx,%rbx
622: cmp -152(%rbp),%rbx; jae 63f
    lea s_mov(%rip),%rsi; call emits
    mov -120(%rbp),%rax; add -144(%rbp),%rax; dec %rax
    sub -128(%rbp),%rax; sub %rbx,%rax; call emit_slot_stack
    lea s_comma_rax(%rip),%rsi; call emits
    cmpq $1,-152(%rbp); jne 623f
    mov -160(%rbp),%rax; call emit_var_store; jmp 624f
623: lea s_movstore2(%rip),%rsi; call emits
    mov -160(%rbp),%rax; add -152(%rbp),%rax; dec %rax; sub %rbx,%rax
    call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
624: inc %rbx; jmp 622b
621: lea s_mov(%rip),%rsi; call emits
    mov -120(%rbp),%rax; call emit_slot_stack; lea s_comma_rcx(%rip),%rsi; call emits
    xor %rbx,%rbx
625: cmp -152(%rbp),%rbx; jae 63f
    lea s_mov(%rip),%rsi; call emits
    mov -128(%rbp),%rax; add %rbx,%rax; imul $8,%rax; call emitnum
    lea s_rcx_no_nl(%rip),%rsi; call emits
    lea s_comma_rax(%rip),%rsi; call emits
    cmpq $1,-152(%rbp); jne 626f
    push %rbx; mov -160(%rbp),%rax; call emit_var_store; pop %rbx; jmp 627f
626: lea s_movstore2(%rip),%rsi; call emits
    mov -160(%rbp),%rax; add -152(%rbp),%rax; dec %rax; sub %rbx,%rax
    call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
627: inc %rbx; jmp 625b
63: cmpq $0,-80(%rbp); je 631f
    cmpq $6,-72(%rbp); jne 631f
    mov -104(%rbp),%rdi; call droppable_aux; test %rax,%rax; jz 631f
    mov lastvar(%rip),%rax; mov %rax,-176(%rbp)
    mov defer_count(%rip),%rax; mov %rax,-168(%rbp)
    mov -176(%rbp),%rdi; mov -104(%rbp),%rsi; call register_drop
631: cmpq $0,-296(%rbp); jl m46_blk
    push pos(%rip); mov -296(%rbp),%rax; mov %rax,pos(%rip)
    call parse_expr; cmpq $2,expr_type(%rip); jne die_type
    pop %rax; mov %rax,pos(%rip)
    lea s_testje(%rip),%rsi; call emits; mov -96(%rbp),%rax
    lea s_Larm(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
m46_blk: cmpq $0,-312(%rbp); je m46_blk_stmt
    call peekc; cmp $123,%rax; je m46_blk_stmt
    call parse_expr
    cmpq $2,expr_type(%rip); jbe m46_mv_ok
    cmpq $28,expr_type(%rip); jne die_type
m46_mv_ok:
    cmpq $0,-328(%rbp); jne m46_mv_chk
    mov expr_type(%rip),%rax; mov %rax,-328(%rbp); jmp m46_mv_store
m46_mv_chk:
    mov expr_type(%rip),%rax; cmp -328(%rbp),%rax; jne die_type
m46_mv_store:
    lea s_movstore2(%rip),%rsi; call emits
    mov -320(%rbp),%rax; call emit_slot_stack
    lea s_nl(%rip),%rsi; call emits
    jmp m46_blk_done
m46_blk_stmt: call parse_block
m46_blk_done:
    cmpq $0,-168(%rbp); jl 632f
    mov -176(%rbp),%rdi; call emit_drop_var
    mov -176(%rbp),%rcx; lea moved_flags(%rip),%rax; movq $1,(%rax,%rcx,8)
    mov -168(%rbp),%rax; mov %rax,defer_count(%rip)
632: cmpq $0,-232(%rbp); jl 633f
    mov -232(%rbp),%rax; call varentry; mov 24(%rax),%rax; call is_ref_type
    test %rax,%rax; jz 633f
    mov -232(%rbp),%rax; call release_holder
633: mov -184(%rbp),%rdi; add $49152,%rdi; mov -192(%rbp),%rsi
    call cfg_snapshot
    cmpq $0,-200(%rbp); je 634f
    movq $0,-200(%rbp)
    mov -184(%rbp),%rdi; add $16384,%rdi
    mov -184(%rbp),%rsi; add $49152,%rsi; mov -192(%rbp),%rdx
    call cfg_copy_buf; jmp 635f
634: mov -184(%rbp),%rdi; add $16384,%rdi
    mov -184(%rbp),%rsi; add $49152,%rsi; mov -192(%rbp),%rdx
    call cfg_join_buf
635: pop %rax; mov %rax,xmmcount(%rip)
    pop %rax; mov %rax,regcount(%rip); pop %rax; mov %rax,nextslot(%rip)
    pop %rax; mov %rax,varcount(%rip)
    lea s_jmp(%rip),%rsi; call emits; mov -40(%rbp),%rax; lea s_Lend(%rip),%rsi; call emitlabel
    lea s_nl(%rip),%rsi; call emits
    mov -96(%rbp),%rax; lea s_Larm(%rip),%rsi; call emitlabel; lea s_colon(%rip),%rsi; call emits
    mov $44,%rdi; call acceptc; jmp 2b
90: cmpq $0,-56(%rbp); jne 901f
    mov $1,%rax; mov -32(%rbp),%rcx; shl %cl,%rax; dec %rax
    cmp -48(%rbp),%rax; jne die_type
901: mov -184(%rbp),%rdi; add $16384,%rdi; mov -192(%rbp),%rsi
    call cfg_restore
    call cfg_release
91: mov -40(%rbp),%rax; lea s_Lend(%rip),%rsi; call emitlabel; lea s_colon(%rip),%rsi; call emits
    cmpq $0,-312(%rbp); je m46_mv_ret
    cmpq $0,-328(%rbp); je die_type
    lea s_movload(%rip),%rsi; call emits
    mov -320(%rbp),%rax; inc %rax; imul $8,%rax; call emitnum
    lea s_rbp_rax(%rip),%rsi; call emits
    mov -328(%rbp),%rax; mov %rax,expr_type(%rip); movq $0,expr_aux(%rip)
    call clear_const
m46_mv_ret:
    pop %rbx; leave; ret
lang_parse_elem_value: # arr_idx set: parse value expr typed as elem
    mov arr_idx(%rip),%rax; call lang_arr_elem; mov %rax,hint_kind(%rip)
    mov arr_idx(%rip),%rax; call lang_arr_elem_aux; mov %rax,hint_aux(%rip)
    push hint_kind(%rip); push hint_aux(%rip); call parse_expr
    pop %rsi; pop %rdi; jmp check_expr_typed
do_slice_index_assign: # stack savedpos,ptr,len; varentry pushed by caller? no:
# entry rax=varentry, arr_idx set, stack: savedpos,ptr,len
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov %rax,-8(%rbp)
    mov $6,%rdi; mov 40(%rax),%rsi; call lang_holder
    cmp $2,%rax; jne die_mut
    mov -8(%rbp),%rax; mov 40(%rax),%rax; call struct_entry
    mov 472(%rax),%rcx; mov %rcx,-16(%rbp)
    mov 480(%rax),%rcx; mov %rcx,-24(%rbp)
    mov $91,%rdi; call expectc
    call parse_expr
    cmpq $1,expr_type(%rip); je 1f
    cmpq $45,expr_type(%rip); jne die_type
1:  lea s_push(%rip),%rsi; call emits
    mov $93,%rdi; call expectc
    mov $61,%rdi; call expectc
    mov -16(%rbp),%rax; mov %rax,hint_kind(%rip)
    mov -24(%rbp),%rax; mov %rax,hint_aux(%rip)
    call parse_expr
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; call check_expr_typed
    lea s_mov(%rip),%rsi; call emits; lea s46s_rax_comma(%rip),%rsi; call emits
    lea s46s_rdx_nl(%rip),%rsi; call emits
    lea s_mov(%rip),%rsi; call emits
    mov -8(%rbp),%rax; mov 16(%rax),%rax; inc %rax; call emit_var_operand
    lea s46s_comma_rcx(%rip),%rsi; call emits
    lea s_mov(%rip),%rsi; call emits
    mov -8(%rbp),%rax; mov 16(%rax),%rax; call emit_var_operand
    lea s46s_comma_r8(%rip),%rsi; call emits
    lea s46s_slice_store(%rip),%rsi; call emits
    mov $59,%rdi; call expectc
    leave; add $24,%rsp; ret
do_index_assign: # stack: savedpos, ptr, len (top len)
    mov 8(%rsp),%rax; mov (%rsp),%rdx; call findvaridx; cmp $0,%rax; jl die_unknown
    call check_not_moved
    mov %rax,arr_idx(%rip); push %rax; call rng_mark; pop %rax
    call varentry; cmpq $6,24(%rax); je do_slice_index_assign
    push %rax
    cmpq $3,24(%rax); jne die_type
    cmpq $0,32(%rax); je die_mut
    mov 16(%rax),%rax; mov %rax,arr_base(%rip)
    mov (%rsp),%rax; mov 40(%rax),%rax; mov %rax,arr_len(%rip)
    mov $91,%rdi; call expectc
    mov arr_idx(%rip),%rax; call lang_arr_elem; cmp $1,%rax; jne 60f
    call peek_index_pattern; test %rax,%rax; jz 60f
    # value expr must not contain a call (index var could change): scan to ';'
    mov pat_end(%rip),%rax
61: cmp endp(%rip),%rax; jae 60f; movzbq (%rax),%rcx
    cmp $59,%rcx; je 62f; cmp $40,%rcx; je 60f; inc %rax; jmp 61b
62: mov pat_end(%rip),%rax; mov %rax,pos(%rip)
    mov $61,%rdi; call expectc
    push pat_kind(%rip); push pat_idx(%rip); push pat_slot(%rip)
    push pat_const(%rip); push arr_base(%rip); push arr_len(%rip); push arr_idx(%rip)
    call parse_expr; call check_i64_expr
    pop %rax; mov %rax,arr_idx(%rip); push %rax; call rng_join_elem; pop %rax
    pop %rcx; mov %rcx,arr_len(%rip); pop %rcx; mov %rcx,arr_base(%rip)
    pop %rcx; mov %rcx,pat_const(%rip); pop %rcx; mov %rcx,pat_slot(%rip)
    pop %rcx; mov %rcx,pat_idx(%rip); pop %rcx; mov %rcx,pat_kind(%rip)
    call emit_pat_store
    add $32,%rsp; mov $59,%rdi; call expectc; ret
60: push arr_idx(%rip); call parse_expr
    cmpq $1,expr_type(%rip); je di_idx_ok
    cmpq $45,expr_type(%rip); jne die_type
di_idx_ok:
    pop %rax; mov %rax,arr_idx(%rip)
    cmpq $0,const_valid(%rip); je 1f
    mov const_val(%rip),%rax; mov (%rsp),%rcx
    cmp 40(%rcx),%rax; jae die_bounds
    # const index assign: direct store, no bounds check needed
    push const_val(%rip); push arr_idx(%rip)
    mov $93,%rdi; call expectc
    mov $61,%rdi; call expectc
    call lang_parse_elem_value
    pop %rax; mov %rax,arr_idx(%rip); call rng_join_elem
    lea s_movstore2(%rip),%rsi; call emits
    mov 8(%rsp),%rcx; mov 16(%rcx),%rax; add 40(%rcx),%rax; sub (%rsp),%rax
    imul $8,%rax; push %rax; lea s_minus(%rip),%rsi; call emits; pop %rax; call emitnum
    lea s_rbp_nl(%rip),%rsi; call emits
    add $40,%rsp; mov $59,%rdi; call expectc; ret
1:  lea s_push(%rip),%rsi; call emits
    mov $93,%rdi; call expectc
    mov $61,%rdi; call expectc
    push arr_idx(%rip); call lang_parse_elem_value
    pop %rax; mov %rax,arr_idx(%rip); call rng_join_elem
    lea s_pop_rcx(%rip),%rsi; call emits
    # bounds trap + store: rcx=index rax=value, entry on stack
    incq labelctr(%rip); mov labelctr(%rip),%rbx
    lea s_cmpimm_rcx(%rip),%rsi; call emits
    mov (%rsp),%rcx; mov 40(%rcx),%rax; call emitnum
    lea s_comma_rcx_nl(%rip),%rsi; call emits
    lea s_jae_trap(%rip),%rsi; call emits
    lea s_movstore2(%rip),%rsi; call emits
    mov (%rsp),%rcx; mov 16(%rcx),%rax; add 40(%rcx),%rax; imul $8,%rax
    push %rax; lea s_minus(%rip),%rsi; call emits; pop %rax; call emitnum
    lea s_rbp_rcx8(%rip),%rsi; call emits
    add $32,%rsp
    mov $59,%rdi; call expectc; ret
do_deref_assign:
    movq $1,loop_dirty(%rip); call rng_kill_all
    call peekident; test %rdx,%rdx; jz die
    push %rax; push %rdx; add %rdx,pos(%rip)
    pop %rdx; pop %rax; call findvaridx; cmp $0,%rax; jl die_unknown
    call varentry; cmpq $36,24(%rax); je dda_const; cmpq $37,24(%rax); je dda_ptr
    cmpq $5,24(%rax); je 1f; cmpq $27,24(%rax); je 1f; cmpq $30,24(%rax); jne die_borrow
    jmp 1f
dda_const:
    cmpq $0,unsafe_depth(%rip); je die_unsafe; jmp die_mut
dda_ptr:
    cmpq $0,unsafe_depth(%rip); je die_unsafe
    push %rbp; mov %rsp,%rbp; sub $48,%rsp
    mov %rax,-8(%rbp)
    mov 40(%rax),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-16(%rbp); mov %rdx,-24(%rbp)
    mov -16(%rbp),%rax; mov %rax,hint_kind(%rip)
    mov -24(%rbp),%rax; mov %rax,hint_aux(%rip)
    mov -8(%rbp),%rax; mov 16(%rax),%rax; call emit_var_load
    lea s_push(%rip),%rsi; call emits
    mov $61,%rdi; call expectc
    mov $59,%rdi; xor %rsi,%rsi; call check_partial_move
    mov $59,%rdi; call bare_var_ahead; mov %rax,-32(%rbp)
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    cmpq $28,-16(%rbp); jne dda_rhs; call fdest_begin_scratch
dda_rhs:
    call parse_expr
    cmpq $28,-16(%rbp); jne dda_chk; call fdest_finish_rax
dda_chk:
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; call check_expr_typed
    mov -32(%rbp),%rdi; call move_bare
    call apply_partial_move
    cmpq $6,-16(%rbp); jne dda_store
    mov -24(%rbp),%rdi; call droppable_aux; test %rax,%rax; jz dda_store
    xor %rdi,%rdi; mov -24(%rbp),%rsi; call emit_drop_at_ptr
dda_store:
    lea s_pop_rcx(%rip),%rsi; call emits
    xor %rdi,%rdi; mov -16(%rbp),%rsi; mov -24(%rbp),%rdx
    call emit_store_typed_ptr
    call chk_invalidate
    mov $59,%rdi; call expectc; leave; ret
1:  push %rax; mov 16(%rax),%rax; call emit_var_load
    lea s_push(%rip),%rsi; call emits; pop %rax
    push 24(%rax)
    mov $61,%rdi; call expectc
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    cmpq $30,(%rsp); jne 11f; call fdest_begin_scratch
11: call parse_expr
    cmpq $30,(%rsp); jne 12f; call fdest_finish_rax
12: pop %rax; cmp $27,%rax; je 2f; cmp $30,%rax; je 21f; call check_i64_expr; jmp 3f
2:  cmpq $2,expr_type(%rip); jne die_type; jmp 3f
21: cmpq $28,expr_type(%rip); jne die_type
3:
    lea s_pop_rcx(%rip),%rsi; call emits
    lea s_mov_rax_rcxmem(%rip),%rsi; call emits
    call chk_invalidate
    mov $59,%rdi; call expectc; ret
expr_stmt_restore:
    pop %rdx; pop %rax
expr_stmt_pop:
    pop %rax; mov %rax,pos(%rip)
    movq $1,expr_unused(%rip)
    call parse_expr; movq $0,expr_unused(%rip)
    mov $59,%rdi; call expectc; ret
do_let_tuple: # rbx mut, pos at '('
    push %rbp; mov %rsp,%rbp; sub $256,%rsp; push %rbx
    mov %rbx,-8(%rbp); movq $0,-16(%rbp); movq $0,-24(%rbp)
    incq pos(%rip); xor %rbx,%rbx
1:  mov $41,%rdi; call acceptc; test %rax,%rax; jnz 2f
    cmp $8,%rbx; jae die
    call peekident; test %rdx,%rdx; jz die
    lea -144(%rbp),%rcx; mov %rax,(%rcx,%rbx,8)
    lea -208(%rbp),%rcx; mov %rdx,(%rcx,%rbx,8)
    add %rdx,pos(%rip); inc %rbx
    mov $44,%rdi; call acceptc; jmp 1b
2:  mov %rbx,-32(%rbp)
    mov $58,%rdi; call acceptc; test %rax,%rax; jz 3f
    call parse_type; mov %rax,-16(%rbp)
    mov parsed_aux(%rip),%rax; mov %rax,-24(%rbp)
    cmpq $6,-16(%rbp); jne die_type
    mov $6,%rdi; mov -24(%rbp),%rsi; call lang_cat
    cmp $1,%rax; jne die_type
3:  mov $61,%rdi; call expectc
    mov -16(%rbp),%rax; mov %rax,hint_kind(%rip)
    mov -24(%rbp),%rax; mov %rax,hint_aux(%rip)
    movq $0,borrow_mode(%rip)
    mov $59,%rdi; call bare_var_ahead; mov %rax,bare_src(%rip)
    movq $0,expr_pending(%rip); movq $-1,expr_target(%rip)
    movq $0,expr_origin(%rip); call clear_expr_targ
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    call parse_expr
    cmpq $0,-16(%rbp); je 4f
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; call check_expr_typed
    jmp 5f
4:  cmpq $6,expr_type(%rip); jne die_type
    mov $6,%rdi; mov expr_aux(%rip),%rsi; call lang_cat
    cmp $1,%rax; jne die_type
    mov expr_aux(%rip),%rax; mov %rax,-24(%rbp)
5:  mov -24(%rbp),%rax; call struct_entry
    mov 16(%rax),%rax; cmp -32(%rbp),%rax; jne die_type
    mov bare_src(%rip),%rdi; call move_or_copy
    lea s_push(%rip),%rsi; call emits
    xor %rbx,%rbx
6:  cmp -32(%rbp),%rbx; jae 7f
    mov -24(%rbp),%rax; call struct_entry
    mov %rax,%rdi; mov %rbx,%rsi; push %rbx; call member_info; pop %rbx
    mov member_type(%rip),%rax; mov %rax,-40(%rbp)
    mov member_aux(%rip),%rax; mov %rax,-48(%rbp)
    mov member_off(%rip),%rax; mov %rax,-56(%rbp)
    lea s46s_mov_rsp_rax(%rip),%rsi; call emits
    mov -56(%rbp),%rdi; mov -40(%rbp),%rsi; mov -48(%rbp),%rdx
    push %rbx; call emit_field_from_ptr; pop %rbx
    mov -40(%rbp),%rax; mov %rax,new_type(%rip)
    mov -8(%rbp),%rax; mov %rax,new_mut(%rip)
    mov -48(%rbp),%rax; mov %rax,new_arrlen(%rip)
    mov -40(%rbp),%rax; mov -48(%rbp),%rdi; push %rbx
    call type_size; pop %rbx; mov %rax,new_size(%rip)
    lea -144(%rbp),%rcx; mov (%rcx,%rbx,8),%rax
    lea -208(%rbp),%rcx; mov (%rcx,%rbx,8),%rdx
    push %rbx; call addvar; pop %rbx
    mov -40(%rbp),%rcx; mov -48(%rbp),%rdi
    push %rbx; call emit_store_typed; pop %rbx
    inc %rbx; jmp 6b
7:  lea s46s_pop_rax(%rip),%rsi; call emits
    mov $59,%rdi; call expectc
    pop %rbx; leave; ret
else_diverges: # pos at '{' -> rax 1 if top-level return/break/continue
    push %rbp; mov %rsp,%rbp; sub $64,%rsp; push %rbx; push %r12; push %r13
    call peekc; cmp $123,%rax; jne die
    mov pos(%rip),%rdi; mov endp(%rip),%rsi; call lv_match_brace
    cmp $0,%rax; jl die; mov %rax,-8(%rbp)
    mov pos(%rip),%rbx; inc %rbx
    movq $1,-16(%rbp); movq $1,-24(%rbp)
1:  cmp -8(%rbp),%rbx; jae 9f
    movzbq (%rbx),%rax
    cmp $34,%rax; je 5f
    cmp $47,%rax; je 6f
    mov (%rbx),%r8b; push %rax; call isident; pop %rax; jnc 3f
    mov %rbx,%r12; xor %r13,%r13
2:  lea (%r12,%r13),%rax; cmp -8(%rbp),%rax; jae 21f
    mov (%rax),%r8b; push %rax; call isident; pop %rax; jnc 21f
    inc %r13; jmp 2b
21: cmpq $1,-16(%rbp); jne 22f
    cmpq $0,-24(%rbp); je 22f
    mov %r12,%rax; mov %r13,%rdx; call kwid
    cmp $3,%rax; je 8f; cmp $71,%rax; je 8f; cmp $72,%rax; je 8f
22: movq $0,-24(%rbp); lea (%r12,%r13),%rbx; jmp 1b
3:  cmp $123,%rax; jne 31f; incq -16(%rbp); movq $1,-24(%rbp); jmp 4f
31: cmp $125,%rax; jne 32f; decq -16(%rbp)
    cmpq $1,-16(%rbp); jne 4f; movq $1,-24(%rbp); jmp 4f
32: cmp $59,%rax; jne 33f
    cmpq $1,-16(%rbp); jne 4f; movq $1,-24(%rbp); jmp 4f
33: cmp $32,%rax; je 4f; cmp $9,%rax; je 4f; cmp $10,%rax; je 4f
    cmp $13,%rax; je 4f; movq $0,-24(%rbp)
4:  inc %rbx; jmp 1b
5:  inc %rbx
51: cmp -8(%rbp),%rbx; jae 9f
    movzbq (%rbx),%rax; inc %rbx
    cmp $92,%rax; jne 52f; inc %rbx; jmp 51b
52: cmp $34,%rax; jne 51b; movq $0,-24(%rbp); jmp 1b
6:  lea 1(%rbx),%rax; cmp -8(%rbp),%rax; jae 3f
    cmpb $47,1(%rbx); jne 3f
61: cmp -8(%rbp),%rbx; jae 1b
    cmpb $10,(%rbx); je 1b; inc %rbx; jmp 61b
8:  mov $1,%rax; jmp 10f
9:  xor %eax,%eax
10: pop %r13; pop %r12; pop %rbx; leave; ret
# let-else (asm): let Pat(v) = expr else { diverge };
# or-patterns share one binding; binding not in scope in else block.
do_let_else: # rbx mut, pos at pattern
    push %rbp; mov %rsp,%rbp; sub $512,%rsp; push %rbx; push %r12; push %r13
    mov %rbx,-8(%rbp)
    movq $0,-16(%rbp); movq $0,-24(%rbp); movq $0,-32(%rbp)
    movq $0,-40(%rbp); movq $0,-104(%rbp); movq $-1,-112(%rbp)
le_alt:
    cmpq $8,-16(%rbp); jae die
    call peekident; test %rdx,%rdx; jz die
    mov %rax,%r12; mov %rdx,%r13; add %rdx,pos(%rip)
    mov -16(%rbp),%rcx; lea -400(%rbp),%rax; movq $0,(%rax,%rcx,8)
    call peekc; cmp $58,%rax; jne le_name
    mov -16(%rbp),%rcx; lea -336(%rbp),%rax; mov %r12,(%rax,%rcx,8)
    lea -400(%rbp),%rax; mov %r13,(%rax,%rcx,8)
    incq pos(%rip); mov $58,%rdi; call expectc
    call peekident; test %rdx,%rdx; jz die
    mov %rax,%r12; mov %rdx,%r13; add %rdx,pos(%rip)
le_name:
    mov -16(%rbp),%rcx; lea -208(%rbp),%rax; mov %r12,(%rax,%rcx,8)
    lea -272(%rbp),%rax; mov %r13,(%rax,%rcx,8)
    movq $0,-472(%rbp); movq $0,-480(%rbp); movq $0,-488(%rbp)
    mov $40,%rdi; call acceptc; test %rax,%rax; jz le_bind
    movq $1,-488(%rbp)
    call peekident; test %rdx,%rdx; jz die
    cmp $1,%rdx; jne le_bname; cmpb $95,(%rax); je le_bskip
le_bname: mov %rax,-472(%rbp); mov %rdx,-480(%rbp)
le_bskip: add %rdx,pos(%rip); mov $41,%rdi; call expectc
le_bind:
    cmpq $0,-16(%rbp); jne le_chk
    mov -472(%rbp),%rax; mov %rax,-24(%rbp)
    mov -480(%rbp),%rax; mov %rax,-32(%rbp)
    mov -488(%rbp),%rax; mov %rax,-40(%rbp); jmp le_rec
le_chk:
    mov -488(%rbp),%rax; cmp -40(%rbp),%rax; jne die_type
    mov -480(%rbp),%rax; cmp -32(%rbp),%rax; jne die_type
    xor %rcx,%rcx
le_nm: cmp -480(%rbp),%rcx; jae le_rec
    mov -472(%rbp),%rax; movzbq (%rax,%rcx),%rax
    mov -24(%rbp),%rdx; cmp %al,(%rdx,%rcx); jne die_type
    inc %rcx; jmp le_nm
le_rec:
    incq -16(%rbp)
    call peekc; cmp $124,%rax; jne le_eq
    mov pos(%rip),%rax; lea 1(%rax),%rcx; cmp endp(%rip),%rcx; jae le_eq
    cmpb $124,1(%rax); je le_eq
    incq pos(%rip); jmp le_alt
le_eq:
    mov $61,%rdi; call expectc
    call peekc; cmp $61,%rax; je die
    # bare-var scrutinee followed by else kw -> move
    call peekident; test %rdx,%rdx; jz le_expr
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    test %rax,%rax; jnz le_expr
    mov %rcx,%r12; mov %rdx,%r13
    mov %rcx,%rax; call findvaridx; cmp $0,%rax; jl le_expr
    mov %rax,-112(%rbp)
    lea (%r12,%r13),%rax
le_ws: cmp endp(%rip),%rax; jae le_nobare
    movzbq (%rax),%rcx
    cmp $32,%rcx; je le_ws1; cmp $9,%rcx; je le_ws1
    cmp $10,%rcx; je le_ws1; cmp $13,%rcx; jne le_ws2
le_ws1: inc %rax; jmp le_ws
le_ws2: mov %rax,%r12; xor %r13,%r13
le_id: lea (%r12,%r13),%rax; cmp endp(%rip),%rax; jae le_id2
    mov (%rax),%r8b; push %rax; call isident; pop %rax; jnc le_id2
    inc %r13; jmp le_id
le_id2: test %r13,%r13; jz le_nobare
    mov %r12,%rax; mov %r13,%rdx; call kwid; cmp $5,%rax; je le_expr
le_nobare: movq $-1,-112(%rbp)
le_expr:
    movq $0,hint_kind(%rip); movq $0,borrow_mode(%rip)
    movq $0,expr_pending(%rip); movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    call clear_expr_targ
    cmpq $0,-112(%rbp); jl le_expr2
    # bare var scrutinee: load directly (expr parser chokes on
    # enum var followed by else kw)
    call peekident; add %rdx,pos(%rip)
    mov -112(%rbp),%rax; call check_not_moved
    mov -112(%rbp),%rax; call varentry
    mov 24(%rax),%rcx; mov %rcx,expr_type(%rip)
    mov 40(%rax),%rcx; mov %rcx,expr_aux(%rip)
    call emit_load_var_typed
    jmp le_moved
le_expr2:
    call parse_expr
le_moved:
    mov -112(%rbp),%rdi; call move_or_copy
    mov expr_type(%rip),%rax; mov %rax,-48(%rbp)
    mov expr_aux(%rip),%rax; mov %rax,-56(%rbp)
    cmpq $7,-48(%rbp); je le_res
    cmpq $9,-48(%rbp); je le_res
    cmpq $10,-48(%rbp); jne die_type
le_res:
    xor %r12,%r12
le_rloop:
    cmp -16(%rbp),%r12; jae le_else
    lea -400(%rbp),%rax; cmpq $0,(%rax,%r12,8); je le_rname
    cmpq $7,-48(%rbp); jne die_type
    lea -336(%rbp),%rax; mov (%rax,%r12,8),%rax
    lea -400(%rbp),%rcx; mov (%rcx,%r12,8),%rdx; call find_enum
    cmp -56(%rbp),%rax; je le_rname
    mov %rax,-472(%rbp); mov -56(%rbp),%rax; call enum_entry
    mov 288(%rax),%rax; cmp -472(%rbp),%rax; jne die_type
le_rname:
    lea -208(%rbp),%rax; mov (%rax,%r12,8),%rax
    lea -272(%rbp),%rcx; mov (%rcx,%r12,8),%rdx
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    mov %rax,-472(%rbp)
    cmpq $9,-48(%rbp); je le_opt
    cmpq $10,-48(%rbp); je le_res2
    mov %rcx,%rsi
    mov -56(%rbp),%rax; call enum_entry
    call find_member; cmp $0,%rax; jl die_unknown
    mov %rax,-480(%rbp)
    mov member_type(%rip),%rax; mov %rax,-488(%rbp)
    mov member_aux(%rip),%rax; mov %rax,-496(%rbp); jmp le_rchk
le_opt:
    cmpq $18,-472(%rbp); je le_some
    cmpq $19,-472(%rbp); jne die_type
    movq $1,-480(%rbp); movq $0,-488(%rbp); movq $0,-496(%rbp); jmp le_rchk
le_some:
    movq $0,-480(%rbp)
    mov -56(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-488(%rbp); mov %rdx,-496(%rbp); jmp le_rchk
le_res2:
    cmpq $21,-472(%rbp); je le_ok
    cmpq $22,-472(%rbp); jne die_type
    movq $1,-480(%rbp)
    mov -56(%rbp),%rdi; mov $1,%rsi; call pool_arg
    mov %rax,-488(%rbp); mov %rdx,-496(%rbp); jmp le_rchk
le_ok:
    movq $0,-480(%rbp)
    mov -56(%rbp),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,-488(%rbp); mov %rdx,-496(%rbp)
le_rchk:
    cmpq $0,-488(%rbp); jne le_rchk2
    cmpq $0,-40(%rbp); jne die_type; jmp le_rchk3
le_rchk2:
    cmpq $0,-40(%rbp); je die_type
le_rchk3:
    test %r12,%r12; jnz le_rchk4
    mov -488(%rbp),%rax; mov %rax,-64(%rbp)
    mov -496(%rbp),%rax; mov %rax,-72(%rbp); jmp le_tag
le_rchk4:
    cmpq $0,-32(%rbp); je le_tag
    mov -488(%rbp),%rax; cmp -64(%rbp),%rax; jne die_type
    mov -496(%rbp),%rax; cmp -72(%rbp),%rax; jne die_type
le_tag:
    mov $1,%rax; mov -480(%rbp),%rcx; shl %cl,%rax
    test -104(%rbp),%rax; jnz die_type; or %rax,-104(%rbp)
    lea -464(%rbp),%rcx; mov -480(%rbp),%rax; mov %rax,(%rcx,%r12,8)
    inc %r12; jmp le_rloop
le_else:
    mov $5,%rdi; call acceptkw; test %rax,%rax; jz die
    call else_diverges; test %rax,%rax; jz die_type
    mov -48(%rbp),%rax; mov -56(%rbp),%rdi; call type_size; mov %rax,-88(%rbp)
    mov %rax,%rdi; call alloc_temp; mov %rax,-80(%rbp)
    mov -48(%rbp),%rcx; mov -56(%rbp),%rdi; call emit_store_typed
    incq labelctr(%rip); mov labelctr(%rip),%rax; mov %rax,-96(%rbp)
    xor %r12,%r12
le_cmp:
    cmp -16(%rbp),%r12; jae le_block
    lea s_cmpimm(%rip),%rsi; call emits
    lea -464(%rbp),%rax; mov (%rax,%r12,8),%rax; call emitnum
    lea s_comma(%rip),%rsi; call emits
    mov -80(%rbp),%rax; call emit_slot_stack
    lea s_nl(%rip),%rsi; call emits
    lea s_je(%rip),%rsi; call emits; mov -96(%rbp),%rax
    lea s_Lok(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
    inc %r12; jmp le_cmp
le_block:
    call cfg_acquire; mov %rax,-136(%rbp)
    mov varcount(%rip),%rax; mov %rax,-144(%rbp)
    mov -136(%rbp),%rdi; mov -144(%rbp),%rsi; call cfg_snapshot
    call parse_block
    mov -136(%rbp),%rdi; mov -144(%rbp),%rsi; call cfg_restore
    call cfg_release
    lea s_jmp(%rip),%rsi; call emits; mov -96(%rbp),%rax
    lea s_Lok(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
    mov -96(%rbp),%rax; lea s_Lok(%rip),%rsi; call emitlabel
    lea s_colon(%rip),%rsi; call emits
    cmpq $0,-32(%rbp); je le_semi
    mov -64(%rbp),%rax; mov %rax,new_type(%rip)
    mov -8(%rbp),%rax; mov %rax,new_mut(%rip)
    mov -72(%rbp),%rax; mov %rax,new_arrlen(%rip)
    mov -64(%rbp),%rax; mov -72(%rbp),%rdi; call type_size
    mov %rax,new_size(%rip); mov %rax,-128(%rbp)
    mov -24(%rbp),%rax; mov -32(%rbp),%rdx; call addvar; mov %rax,-120(%rbp)
    mov lastvar(%rip),%rcx; lea var_depth(%rip),%rax
    mov block_depth(%rip),%rdx; inc %rdx; mov %rdx,(%rax,%rcx,8)
    xor %r12,%r12
le_copy:
    cmp -128(%rbp),%r12; jae le_drop
    lea s_mov(%rip),%rsi; call emits
    mov -80(%rbp),%rax; add -88(%rbp),%rax; dec %rax
    sub %r12,%rax; call emit_slot_stack
    lea s_comma_rax(%rip),%rsi; call emits
    cmpq $1,-128(%rbp); jne le_copy2
    mov -120(%rbp),%rax; call emit_var_store; jmp le_copy3
le_copy2:
    lea s_movstore2(%rip),%rsi; call emits
    mov -120(%rbp),%rax; add -128(%rbp),%rax; dec %rax; sub %r12,%rax
    call emit_slot_stack; lea s_nl(%rip),%rsi; call emits
le_copy3:
    inc %r12; jmp le_copy
le_drop:
    cmpq $6,-64(%rbp); jne le_semi
    mov lastvar(%rip),%rdi; mov -72(%rbp),%rsi; call register_drop
le_semi:
    mov $59,%rdi; call expectc
    pop %r13; pop %r12; pop %rbx; leave; ret
do_let:
    mov $9,%rdi; call acceptkw; mov %rax,%rbx
    call peekc; cmp $40,%rax; je do_let_tuple
    # let-else detection: constructor kw or Variant( / Enum::
    call peekident; test %rdx,%rdx; jz die
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    # R23: let bhul: i64 / let bhul = .. binds; pattern needs '('
    cmp $19,%rax; je le_none_det
    lea (%rcx,%rdx),%rax
le_det_ws:
    cmp endp(%rip),%rax; jae le_det_no
    movzbq (%rax),%rdx
    cmp $32,%rdx; je le_det_inc; cmp $9,%rdx; je le_det_inc
    cmp $10,%rdx; je le_det_inc; cmp $13,%rdx; jne le_det_ch
le_det_inc: inc %rax; jmp le_det_ws
le_det_ch:
    cmp $40,%rdx; je do_let_else
    cmp $58,%rdx; jne le_det_no
    lea 1(%rax),%rcx; cmp endp(%rip),%rcx; jae le_det_no
    cmpb $58,1(%rax); je do_let_else
    jmp le_det_no
le_none_det:
    lea (%rcx,%rdx),%rax
le_none_ws:
    cmp endp(%rip),%rax; jae le_det_no
    movzbq (%rax),%rdx
    cmp $32,%rdx; je le_none_inc; cmp $9,%rdx; je le_none_inc
    cmp $10,%rdx; je le_none_inc; cmp $13,%rdx; jne le_none_ch
le_none_inc: inc %rax; jmp le_none_ws
le_none_ch:
    cmp $61,%rdx; jne le_det_no
    lea 1(%rax),%rcx; cmp endp(%rip),%rcx; jae do_let_else
    cmpb $61,1(%rax); je le_det_no
    jmp do_let_else
le_det_no:
    call peekident; test %rdx,%rdx; jz die
    push %rbx; push %rax; push %rdx; add %rdx,pos(%rip)
    mov $58,%rdi; call acceptc; test %rax,%rax; jz 1f
    call parse_type; mov %rax,let_type(%rip)
    mov parsed_arrlen(%rip),%rax; mov %rax,let_arrlen(%rip)
    mov parsed_aux(%rip),%rax; mov %rax,let_aux(%rip)
    mov parsed_lt_ptr(%rip),%rax; mov %rax,lang_ann_lt_ptr(%rip)
    mov parsed_lt_len(%rip),%rax; mov %rax,lang_ann_lt_len(%rip); jmp 2f
1:  movq $0,let_type(%rip); movq $0,let_arrlen(%rip); movq $0,let_aux(%rip)
    movq $0,lang_ann_lt_len(%rip); movq $0,lang_ann_lt_ptr(%rip)
2:  mov $61,%rdi; call expectc
    cmpq $3,let_type(%rip); je do_let_array
    mov let_type(%rip),%rax; mov %rax,hint_kind(%rip)
    mov let_aux(%rip),%rax; mov %rax,hint_aux(%rip)
    movq $0,borrow_mode(%rip)
    mov $59,%rdi; call bare_var_ahead; mov %rax,bare_src(%rip)
    call dj_scan; mov %rax,%rdi; call dj_push
    movq $0,expr_pending(%rip); movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    call clear_expr_targ
    mov 8(%rsp),%rax; mov (%rsp),%rdx; call dead_let_scan
    mov %rax,expr_unused(%rip); push %rax # dead-let flag
    mov $59,%rdi; xor %rsi,%rsi; call check_partial_move
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    cmpq $28,let_type(%rip); jne 21f; call fdest_begin_scratch
21: mov varcount(%rip),%rdi; mov block_depth(%rip),%rsi
    mov let_type(%rip),%rdx; mov let_aux(%rip),%rcx; call lang_dc_begin
    call parse_expr; movq $0,expr_unused(%rip)
    call lang_dc_end
    cmpq $0,let_type(%rip); je 211f
    cmpq $0,bare_src(%rip); jl 211f
    mov let_type(%rip),%rdi; mov let_aux(%rip),%rsi
    mov lang_ann_lt_ptr(%rip),%rdx; mov lang_ann_lt_len(%rip),%rcx
    mov bare_src(%rip),%r8; call lang_check_assign_lt
211:
    cmpq $0,let_type(%rip); je 3f
    mov let_type(%rip),%rdi; mov let_aux(%rip),%rsi; call check_expr_typed
    jmp 4f
3:  mov expr_type(%rip),%rax; mov %rax,let_type(%rip)
    mov expr_aux(%rip),%rax; mov %rax,let_aux(%rip)
    cmpq $3,let_type(%rip); je die_type
4:  cmpq $23,let_type(%rip); je let_dangle
    mov let_type(%rip),%rax; call is_ref_type; test %rax,%rax; jnz let_dangle
    mov let_type(%rip),%rdi; mov let_aux(%rip),%rsi; call lang_holder
    test %rax,%rax; jz let_nodangle
let_dangle:
    mov block_depth(%rip),%rdi; call check_dangling
let_nodangle:
    mov bare_src(%rip),%rdi; call move_or_copy
    call apply_partial_move
    pop %rcx; mov %rcx,dead_let_cur(%rip)
    pop %rdx; pop %rax; pop %rbx
    mov let_type(%rip),%rcx; mov %rcx,new_type(%rip)
    mov %rbx,new_mut(%rip); movq $0,new_arrlen(%rip)
    cmpq $4,let_type(%rip); je 41f; cmpq $5,let_type(%rip); je 41f; cmpq $26,let_type(%rip); je 41f; cmpq $27,let_type(%rip); jne 42f
41: mov expr_target(%rip),%rcx; inc %rcx; mov %rcx,new_arrlen(%rip); jmp 5f
42: mov let_aux(%rip),%rcx; mov %rcx,new_arrlen(%rip)
5:  push %rax; push %rdx
    mov let_type(%rip),%rax; mov let_aux(%rip),%rdi; call type_size
    mov %rax,new_size(%rip); pop %rdx; pop %rax
    call addvar; push %rax
    # dead scalar/ref let: reclaim last reg, skip store below
    cmpq $0,dead_let_cur(%rip); je let_dead_done
    cmpq $1,let_type(%rip); je let_dead_chk
    cmpq $2,let_type(%rip); je let_dead_chk
    cmpq $4,let_type(%rip); je let_dead_chk
    cmpq $5,let_type(%rip); je let_dead_chk
    cmpq $11,let_type(%rip); je let_dead_chk
    cmpq $12,let_type(%rip); jne let_dead_done
let_dead_chk:
    mov (%rsp),%rax; cmp $1,%rax; jb let_dead_done; cmp $6,%rax; ja let_dead_done
    cmp regcount(%rip),%rax; jne let_dead_done
    decq regcount(%rip)
    mov nextslot(%rip),%rcx; cmp $7,%rcx; jae let_dead_slot; mov $7,%rcx
let_dead_slot:
    mov %rcx,(%rsp); lea 1(%rcx),%rdx; mov %rdx,nextslot(%rip)
    cmp maxslot(%rip),%rcx; jbe let_dead_var; mov %rcx,maxslot(%rip)
let_dead_var:
    push %rcx; mov lastvar(%rip),%rax; call varentry; pop %rcx
    mov %rcx,16(%rax)
let_dead_done:
    mov lastvar(%rip),%rdi; mov lang_ann_lt_ptr(%rip),%rsi
    mov lang_ann_lt_len(%rip),%rdx; call lang_var_lt_set
    cmpq $23,let_type(%rip); je let_target
    mov let_type(%rip),%rax; call is_ref_type; test %rax,%rax; jnz let_target
    mov let_type(%rip),%rdi; mov let_aux(%rip),%rsi; call lang_holder
    test %rax,%rax; jz let_notarget
let_target:
    mov lastvar(%rip),%rdi; call set_var_targets_expr
let_notarget:
    call dj_pop; lea holder_field(%rip),%rcx; mov lastvar(%rip),%rdx; mov %rax,(%rcx,%rdx,8)
    mov bare_src(%rip),%rax; cmp $0,%rax; jl let_dj_done
    lea holder_field(%rip),%rcx; mov (%rcx,%rax,8),%rax; mov %rax,(%rcx,%rdx,8)
let_dj_done:
    mov lastvar(%rip),%rax; call rng_set_var_expr
    cmpq $0,const_valid(%rip); je 51f; cmpq $0,const_val(%rip); jl 51f
    mov lastvar(%rip),%rcx; lea declok(%rip),%rsi; cmpq $0,(%rsi,%rcx,8); je 51f
    lea nonneg(%rip),%rsi; movq $1,(%rsi,%rcx,8)
51: pop %rax; push %rax
    cmpq $28,let_type(%rip); jne 511f; cmpq $0,fdest(%rip); je 511f
    cmpq $0,fdest_done(%rip); je 512f
    mov (%rsp),%rax; cmp $5000,%rax; jb 513f; cmp $5007,%rax; ja 513f
    sub $4992,%rax; mov %rax,%rsi; call fdest_reg; mov %rax,%rdi
    call emit_movsd_rr; jmp 512f
513: call emit_fdest_to_rax
    mov (%rsp),%rax; mov let_type(%rip),%rcx; mov let_aux(%rip),%rdi
    call emit_store_typed; jmp 512f
511: cmpq $0,dead_let_cur(%rip); je 5111f
    cmpq $1,let_type(%rip); je 512f; cmpq $2,let_type(%rip); je 512f
    cmpq $4,let_type(%rip); je 512f; cmpq $5,let_type(%rip); je 512f
    cmpq $11,let_type(%rip); je 512f; cmpq $12,let_type(%rip); je 512f
5111: mov (%rsp),%rax; mov let_type(%rip),%rcx; mov let_aux(%rip),%rdi
    call emit_store_typed
512: cmpq $28,let_type(%rip); jne 514f
    call fdest_reg; mov %rax,%rdi; call ffree_scratch
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
514: pop %rax
    cmpq $6,let_type(%rip); jne 521f
    mov lastvar(%rip),%rdi; mov let_aux(%rip),%rsi; call register_drop
    jmp 52f
521: cmpq $24,let_type(%rip); je 522f
    cmpq $25,let_type(%rip); jne 52f
522: mov lastvar(%rip),%rdi; call register_fat_drop
52: mov $59,%rdi; call expectc; ret
do_let_array: # stack: mut, ptr, len
    mov let_type(%rip),%rax; mov %rax,new_type(%rip)
    mov 16(%rsp),%rax; mov %rax,new_mut(%rip)
    mov let_arrlen(%rip),%rax; mov %rax,new_arrlen(%rip)
    mov 8(%rsp),%rax; mov (%rsp),%rdx; call addvar
    push %rax # base slot
    mov let_aux(%rip),%rdi; xor %rsi,%rsi; call pool_arg
    lea var_elem(%rip),%rcx; mov lastvar(%rip),%r8; mov %rax,(%rcx,%r8,8)
    lea var_elem_aux(%rip),%rcx; mov %rdx,(%rcx,%r8,8)
    mov $91,%rdi; call expectc; xor %rbx,%rbx
1:  cmp let_arrlen(%rip),%rbx; jae 3f
    mov let_aux(%rip),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,hint_kind(%rip); mov %rdx,hint_aux(%rip)
    push %rbx; call parse_expr
    mov let_aux(%rip),%rdi; xor %rsi,%rsi; call pool_arg
    mov %rax,%rdi; mov %rdx,%rsi; call check_expr_typed
    pop %rbx
    push %rbx; mov lastvar(%rip),%rax; call rng_join_elem; pop %rbx
    push %rbx; lea s_movstore2(%rip),%rsi; call emits; pop %rbx
    push %rbx; mov 8(%rsp),%rax; add let_arrlen(%rip),%rax; sub %rbx,%rax; imul $8,%rax
    push %rax; lea s_minus(%rip),%rsi; call emits; pop %rax; call emitnum
    lea s_rbp_nl(%rip),%rsi; call emits; pop %rbx
    inc %rbx
    cmp $1,%rbx; jne 4f
    mov $59,%rdi; call acceptc; test %rax,%rax; jz 4f
    # REF-3 repeat literal [v; N]: count must equal annotated len
    push %rbx; call parse_expr; pop %rbx
    mov expr_lo(%rip),%rax; cmp let_arrlen(%rip),%rax; jne die_type
    mov expr_hi(%rip),%rax; cmp let_arrlen(%rip),%rax; jne die_type
5:  cmp let_arrlen(%rip),%rbx; jae 3f
    push %rbx; lea s_movload(%rip),%rsi; call emits; pop %rbx
    push %rbx; mov 8(%rsp),%rax; add let_arrlen(%rip),%rax; imul $8,%rax; call emitnum
    lea s_rbp_rcx(%rip),%rsi; call emits; pop %rbx
    push %rbx; lea s_movstore_rcx(%rip),%rsi; call emits; pop %rbx
    push %rbx; mov 8(%rsp),%rax; add let_arrlen(%rip),%rax; sub %rbx,%rax; imul $8,%rax; call emitnum
    lea s_rbp_nl(%rip),%rsi; call emits; pop %rbx
    inc %rbx; jmp 5b
4:  mov $44,%rdi; call acceptc; jmp 1b
3:  mov $93,%rdi; call expectc
    add $32,%rsp
    mov $59,%rdi; call expectc; ret
do_return:
    mov fn_ret_type(%rip),%rax; mov %rax,hint_kind(%rip)
    mov fn_ret_aux(%rip),%rax; mov %rax,hint_aux(%rip)
    mov $59,%rdi; call bare_var_ahead; mov %rax,bare_src(%rip)
    movq $0,expr_pending(%rip); movq $-1,expr_target(%rip); movq $0,expr_origin(%rip)
    call clear_expr_targ
    mov $59,%rdi; xor %rsi,%rsi; call check_partial_move
    movq $0,fdest(%rip); movq $0,fdest_done(%rip)
    cmpq $28,fn_ret_type(%rip); jne 21f; call fdest_begin_scratch
21: cmpq $6,fn_ret_type(%rip); je 211f
    cmpq $7,fn_ret_type(%rip); je 211f
    cmpq $9,fn_ret_type(%rip); je 211f
    cmpq $10,fn_ret_type(%rip); jne 212f
211: mov $9999,%rdi; xor %rsi,%rsi
    mov fn_ret_type(%rip),%rdx; mov fn_ret_aux(%rip),%rcx
    call lang_dc_begin
    call parse_expr
    call lang_dc_end
    jmp 213f
212: call parse_expr
213:
    cmpq $28,fn_ret_type(%rip); jne 22f; call fdest_finish_rax
22: mov fn_ret_type(%rip),%rdi; mov fn_ret_aux(%rip),%rsi; call check_expr_typed
    mov fn_ret_type(%rip),%rax
    cmp $4,%rax; je 1f; cmp $5,%rax; je 1f
    cmp $11,%rax; je 1f; cmp $12,%rax; je 1f
    cmp $21,%rax; je 1f; cmp $22,%rax; je 1f; cmp $26,%rax; je 1f; cmp $27,%rax; je 1f
    cmp $16,%rax; je 1f; cmp $17,%rax; je 1f
    cmp $29,%rax; je 1f; cmp $30,%rax; je 1f
    cmp $31,%rax; je 1f; cmp $32,%rax; je 1f
    cmp $6,%rax; jne 2f
    mov $6,%rdi; mov fn_ret_aux(%rip),%rsi; call lang_holder
    test %rax,%rax; jz 2f
1:  cmpq $0,expr_origin(%rip); je die_borrow
    call lang_check_return_origin
2:  call cap_return_check
    mov bare_src(%rip),%rdi; call move_or_copy
    call apply_partial_move
    call emit_sret_copy
    mov defer_base(%rip),%rdi; call emit_defers
    cmpq $0,cur_async(%rip); je do_ret_go
    lea s_a_mov1_rdx(%rip),%rsi; call emits
do_ret_go:
    mov outpos(%rip),%rax; mov %rax,ret_jmp_start(%rip)
    mov flushctr(%rip),%rax; mov %rax,ret_jmp_flush(%rip)
    lea s_jmp(%rip),%rsi; call emits
    mov ret_label(%rip),%rax; mov ret_prefix(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
    mov outpos(%rip),%rax; mov %rax,ret_jmp_end(%rip)
    mov $59,%rdi; call expectc; ret
# if last emitted insn is jmp to current ret label, truncate: fallthrough
truncate_ret_jmp: # -> rax 1 if truncated (skip xor default)
    mov flushctr(%rip),%rax; cmp ret_jmp_flush(%rip),%rax; jne 1f
    mov outpos(%rip),%rax; cmp ret_jmp_end(%rip),%rax; jne 1f
    cmp ret_jmp_start(%rip),%rax; jbe 1f
    mov ret_jmp_start(%rip),%rax; mov %rax,outpos(%rip)
    mov $1,%rax; ret
1:  xor %eax,%eax; ret

# if-conversion: if <cond> { x = const|var; } (no else) -> cond cmp + cmov.
# scan_cmov_if: pos at cond; on match cmov_* set, pos restored, rax=1.
scan_cmov_if:
    push %rbp; mov %rsp,%rbp; sub $64,%rsp
    push %rbx; push %r12; push %r13
    mov pos(%rip),%rax; mov %rax,-8(%rbp); mov %rax,%rbx
    xor %r12,%r12; xor %r13,%r13
1:  cmp endp(%rip),%rbx; jae 90f; movzbq (%rbx),%rcx
    test %r13,%r13; jnz 5f
    cmp $34,%rcx; jne 2f; mov $1,%r13; inc %rbx; jmp 1b
2:  cmp $47,%rcx; jne 3f; cmpb $47,1(%rbx); jne 3f
21: cmp endp(%rip),%rbx; jae 90f; cmpb $10,(%rbx); je 1b; inc %rbx; jmp 21b
3:  cmp $40,%rcx; je 31f; cmp $91,%rcx; je 31f
    cmp $41,%rcx; je 32f; cmp $93,%rcx; je 32f
    test %r12,%r12; jnz 33f
    cmp $123,%rcx; je 4f
    cmp $59,%rcx; je 90f; cmp $125,%rcx; je 90f
33: inc %rbx; jmp 1b
31: inc %r12; inc %rbx; jmp 1b
32: dec %r12; inc %rbx; jmp 1b
5:  cmp $92,%rcx; jne 51f; add $2,%rbx; jmp 1b
51: cmp $34,%rcx; jne 52f; xor %r13,%r13
52: inc %rbx; jmp 1b
4:  lea 1(%rbx),%rax; mov %rax,pos(%rip)
    call peekident; test %rdx,%rdx; jz 90f
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    test %rax,%rax; jnz 90f
    mov %rcx,%rax; push %rdx; call findvaridx; pop %rdx
    cmp $0,%rax; jl 90f; mov %rax,-16(%rbp)
    push %rdx; call varentry; pop %rdx
    cmpq $1,24(%rax); jne 90f
    cmpq $0,32(%rax); je 90f
    cmpq $0,48(%rax); jne 90f; cmpq $0,56(%rax); jne 90f
    mov 16(%rax),%rcx; cmp $6,%rcx; ja 90f; mov %rcx,-24(%rbp)
    mov borrowed_bitmap(%rip),%rax; bt %rcx,%rax; jc 90f
    add %rdx,pos(%rip)
    call peekc; cmp $61,%rax; jne 90f
    mov pos(%rip),%rax; cmpb $61,1(%rax); je 90f
    incq pos(%rip)
    movq $-1,-48(%rbp)
    call peekc
    cmp $48,%rax; jb 60f; cmp $57,%rax; ja 60f
    call scan_number; test %rdx,%rdx; jz 90f
    movq $1,-32(%rbp); mov %rax,-40(%rbp); jmp 70f
60: cmp $45,%rax; jne 61f
    incq pos(%rip); call scan_number; test %rdx,%rdx; jz 90f
    neg %rax; movq $1,-32(%rbp); mov %rax,-40(%rbp); jmp 70f
61: call peekident; test %rdx,%rdx; jz 90f
    push %rax; push %rdx; call kwid; pop %rdx; pop %rcx
    test %rax,%rax; jnz 90f
    mov %rcx,%rax; push %rdx; call findvaridx; pop %rdx
    cmp $0,%rax; jl 90f; mov %rax,-48(%rbp)
    lea moved_flags(%rip),%rcx; cmpq $0,(%rcx,%rax,8); jne 90f
    push %rdx; call varentry; pop %rdx
    cmpq $1,24(%rax); jne 90f
    mov 16(%rax),%rcx; mov %rcx,-40(%rbp); movq $2,-32(%rbp)
    cmp $6,%rcx; ja 62f
    mov borrowed_bitmap(%rip),%rax; bt %rcx,%rax; jc 90f
62: mov -40(%rbp),%rax; push %rdx; call var_is_i64_slot; pop %rdx
    test %rax,%rax; jz 90f
    add %rdx,pos(%rip)
70: call peekc; cmp $59,%rax; jne 90f; incq pos(%rip)
    call peekc; cmp $125,%rax; jne 90f; incq pos(%rip)
    mov pos(%rip),%rax; mov %rax,cmov_end(%rip)
    call peekident; test %rdx,%rdx; jz 80f
    call kwid; cmp $5,%rax; je 90f
80: mov -24(%rbp),%rax; mov %rax,cmov_dst(%rip)
    mov -32(%rbp),%rax; mov %rax,cmov_kind(%rip)
    mov -40(%rbp),%rax; mov %rax,cmov_val(%rip)
    mov -16(%rbp),%rax; mov %rax,cmov_idx(%rip)
    mov -48(%rbp),%rax; mov %rax,cmov_rhs_idx(%rip)
    mov -8(%rbp),%rax; mov %rax,pos(%rip)
    mov $1,%rax; jmp 99f
90: mov -8(%rbp),%rax; mov %rax,pos(%rip); xor %eax,%eax
99: pop %r13; pop %r12; pop %rbx; leave; ret
do_if_cmov:
    movq $1,cmov_active(%rip)
    movq $1,cond_armed(%rip); movq $0,cond_done(%rip)
    call parse_expr; movq $0,cond_armed(%rip)
    cmpq $2,expr_type(%rip); jne die_type
    cmpq $0,cond_done(%rip); jne 8f
    lea s_test_rax(%rip),%rsi; call emits; call emit_cmov_ne
8:  movq $0,cmov_active(%rip)
    mov cmov_idx(%rip),%rax; call mark_dirty_idx
    # nonneg survives only if dst was nonneg and source is nonneg
    mov cmov_idx(%rip),%rcx; lea nonneg(%rip),%rsi
    cmpq $0,(%rsi,%rcx,8); je 9f
    cmpq $1,cmov_kind(%rip); jne 81f
    cmpq $0,cmov_val(%rip); jge 9f
    movq $0,(%rsi,%rcx,8); jmp 9f
81: mov cmov_rhs_idx(%rip),%rcx; cmpq $0,(%rsi,%rcx,8); jne 9f
    mov cmov_idx(%rip),%rcx; movq $0,(%rsi,%rcx,8)
9:  mov cmov_idx(%rip),%rax; call rng_mark
    cmpq $1,cmov_kind(%rip); jne 91f
    mov cmov_val(%rip),%rax; mov %rax,expr_lo(%rip); mov %rax,expr_hi(%rip); movq $3,expr_flags(%rip); jmp 92f
91: mov cmov_rhs_idx(%rip),%rax; call rng_expr_from_var
92: cmpq $3,expr_flags(%rip); jne 93f
    mov cmov_idx(%rip),%rcx; lea rng_flags(%rip),%rax; cmpq $3,(%rax,%rcx,8); jne 93f
    lea rng_lo(%rip),%rax; mov expr_lo(%rip),%rdx; cmp (%rax,%rcx,8),%rdx; jge 94f; mov %rdx,(%rax,%rcx,8)
94: lea rng_hi(%rip),%rax; mov expr_hi(%rip),%rdx; cmp (%rax,%rcx,8),%rdx; jle 95f; mov %rdx,(%rax,%rcx,8)
95: jmp 96f
93: mov cmov_idx(%rip),%rax; call rng_kill_var
96: mov cmov_end(%rip),%rax; mov %rax,pos(%rip); ret
do_if:
    call scan_cmov_if; test %rax,%rax; jnz do_if_cmov
    push %rbp; mov %rsp,%rbp; sub $48,%rsp; push %rbx
    incq labelctr(%rip); mov labelctr(%rip),%rax; mov %rax,-8(%rbp)
    mov %rax,cond_label(%rip); lea s_Lelse(%rip),%rax; mov %rax,cond_prefix(%rip)
    movq $1,cond_armed(%rip); movq $0,cond_done(%rip)
    call parse_expr; movq $0,cond_armed(%rip); cmpq $2,expr_type(%rip); jne die_type
    cmpq $0,cond_done(%rip); jne 8f
    lea s_testje(%rip),%rsi; call emits; mov -8(%rbp),%rax; lea s_Lelse(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
8:  call cfg_acquire; mov %rax,-16(%rbp)
    mov varcount(%rip),%rax; mov %rax,-24(%rbp)
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; call cfg_snapshot
    incq if_depth(%rip); call parse_block; decq if_depth(%rip)
    push outpos(%rip); push flushctr(%rip)
    lea s_jmp(%rip),%rsi; call emits; mov -8(%rbp),%rax; lea s_Lend(%rip),%rsi; call emitlabel; lea s_nl(%rip),%rsi; call emits
    mov -8(%rbp),%rax; lea s_Lelse(%rip),%rsi; call emitlabel; lea s_colon(%rip),%rsi; call emits
    mov $5,%rdi; call acceptkw; test %rax,%rax; jnz 2f
    # no else: jmp .Lend over nothing is dead; truncate it and .Lelse
    pop %rax; cmp flushctr(%rip),%rax; je 3f
    add $8,%rsp; jmp 4f
3:  pop %rax; mov %rax,outpos(%rip)
    mov -8(%rbp),%rax; lea s_Lelse(%rip),%rsi; call emitlabel; lea s_colon(%rip),%rsi; call emits
4:  # join(then, snapshot)
    mov -16(%rbp),%rdi; add $16384,%rdi; mov -24(%rbp),%rsi; call cfg_snapshot
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; call cfg_restore
    mov -16(%rbp),%rdi; add $16384,%rdi; mov -24(%rbp),%rsi; call cfg_join_cur_buf
    jmp 1f
2:  add $16,%rsp
    mov -16(%rbp),%rdi; add $16384,%rdi; mov -24(%rbp),%rsi; call cfg_snapshot
    mov -16(%rbp),%rdi; mov -24(%rbp),%rsi; call cfg_restore
    # else: block (if_depth bumped, as then) or single statement
    # (else-if / else z = 42;), mirroring stage1: no if_depth bump
    # for the single-statement form.
    call peekc; cmp $123,%rax; jne 21f
    incq if_depth(%rip); call parse_block; decq if_depth(%rip); jmp 22f
21: call parse_stmt
22:
    mov -16(%rbp),%rdi; add $49152,%rdi; mov -24(%rbp),%rsi; call cfg_snapshot
    mov -16(%rbp),%rdi; add $16384,%rdi; mov -24(%rbp),%rsi; call cfg_restore
    mov -16(%rbp),%rdi; add $49152,%rdi; mov -24(%rbp),%rsi; call cfg_join_cur_buf
1:  call cfg_release
    mov -8(%rbp),%rax; lea s_Lend(%rip),%rsi; call emitlabel; lea s_colon(%rip),%rsi; call emits
    pop %rbx; leave; ret
# loop rotation eligibility: short cond, no call/paren/string/borrow/?
# (cond code is emitted twice: entry guard + bottom jump-if-true)
scan_cond_rotate: # pos at cond -> rax 1/0, pos unchanged
    push %rbx; push %r12; push %r13
    mov pos(%rip),%rbx; xor %r12,%r12; xor %r13,%r13
1:  cmp endp(%rip),%rbx; jae 90f; movzbq (%rbx),%rcx
    cmp $47,%rcx; jne 3f; cmpb $47,1(%rbx); jne 3f
21: cmp endp(%rip),%rbx; jae 90f; cmpb $10,(%rbx); je 1b; inc %rbx; jmp 21b
3:  cmp $34,%rcx; je 90f; cmp $40,%rcx; je 90f
    cmp $38,%rcx; je 90f; cmp $63,%rcx; je 90f
    cmp $91,%rcx; je 31f; cmp $93,%rcx; je 32f
    test %r12,%r12; jnz 33f
    cmp $123,%rcx; je 4f
    cmp $59,%rcx; je 90f; cmp $125,%rcx; je 90f
33: inc %rbx; jmp 1b
31: inc %r12; inc %rbx; jmp 1b
32: dec %r12; inc %rbx; jmp 1b
4:  mov %rbx,%rax; sub pos(%rip),%rax; cmp $96,%rax; ja 90f
    mov $1,%rax; jmp 99f
90: xor %eax,%eax
99: pop %r13; pop %r12; pop %rbx; ret
